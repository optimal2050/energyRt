# Attach a run's already-imported `modOut/` store, so a run stays readable
# after its solver scratch has been cleaned up. `drop_solver_outputs()`
# removes `output/` precisely BECAUSE the run was imported; without this the
# store it was cleared against could not be read back.
#
# Returns the scenario with `@modOut` pointing at the store, or NULL when the
# run has none.
# Build a `modOut` by SCANNING a store directory rather than from the saved scenario's
# bookkeeping. The class supplies the schema: each directory name is looked up
# in the baked variable spec, and a name the spec does not know is accepted
# untyped rather than dropped.
#
# `sets` is problem-level and belongs to no store, so the caller carries it in;
# `stage` comes from whichever manifest describes the store -- `run.yml` for a
# run, `modOut.yml` for a promoted one.
.modout_from_store <- function(store_dir, sets = list(), stage = "solved") {
  vdir <- fp(store_dir, "variables")
  if (!dir.exists(vdir)) return(NULL)
  nms <- basename(list.dirs(vdir, recursive = FALSE))
  nms <- nms[dir.exists(fp(vdir, nms, "data"))]
  if (!length(nms)) return(NULL)
  mo <- new("modOut")
  for (nm in nms) {
    v <- mo@variables[[nm]]
    if (is.null(v)) v <- newVariable(nm, origin = "solver", declared = FALSE)
    v <- set_ondisk_slots(v)
    v <- setObjPath(v, path = fp(vdir, nm))
    v <- mark_ondisk(v)
    mo@variables[[nm]] <- v
  }
  mo@duals <- .duals_from_store(store_dir)
  mo@sets <- sets
  mo@stage <- as.character(stage %||% "solved")
  mo <- set_ondisk_slots(mo)
  mo <- setObjPath(mo, path = store_dir)
  mark_ondisk(mo)
}

.modout_attach <- function(scen, solver_dir) {
  run_dir <- tryCatch(
    .run_dir(scen, .run_variant(scen), scen@misc$run %||% ""),
    error = function(e) NULL)
  if (is.null(run_dir) || !nzchar(scen@misc$run %||% "")) return(NULL)
  # only the run actually being read: `solver.dir=` can point anywhere
  same <- tryCatch(identical(
    normalizePath(.run_solver_dir(run_dir), winslash = "/", mustWork = FALSE),
    normalizePath(solver_dir, winslash = "/", mustWork = FALSE)),
    error = function(e) FALSE)
  if (!same) return(NULL)

  rec <- tryCatch(yaml::read_yaml(fp(run_dir, "run.yml")),
                  error = function(e) NULL)
  mo <- .modout_from_store(
    fp(run_dir, "modOut"),
    sets = tryCatch(scen@modOut@sets, error = function(e) list()),
    stage = rec$stage %||% "solved")
  if (is.null(mo)) return(NULL)
  scen@modOut <- mo
  if (identical(mo@stage, "solved")) {
    scen@status$optimal <- TRUE
    scen@status$solved <- TRUE
  }
  scen
}

# The solve's own metadata (solver codes and command). Written as `solver.csv`
# since the run folder was flattened; scenarios solved under layout 3 carry it
# as a file simply called `solver`.
#' @noRd
.solver_meta_path <- function(solver_dir) {
  for (nm in c("solver.csv", "solver")) {
    f <- fp(solver_dir, nm)
    if (file.exists(f) && !dir.exists(f)) return(f)
  }
  NA_character_
}

#' @noRd
.read_solver_meta <- function(solver_dir) {
  f <- .solver_meta_path(solver_dir)
  if (is.na(f)) {
    stop("no solver metadata (`solver.csv`) in '", solver_dir, "'.",
         call. = FALSE)
  }
  utils::read.csv(f, stringsAsFactors = FALSE)
}

# Did the solver reach a DEFINITE conclusion that there is no solution?
#
# Distinguishes "the model is infeasible/unbounded" -- a legitimate answer a
# caller may want to act on -- from "the files are missing for reasons unknown",
# which is a broken toolchain and must stay loud. Two sources, because the
# backends differ:
#
#   * `output/log.csv` -- the structured route. Julia writes a "termination
#     status" and a "no primal solution" row; Pyomo and GAMS write a numeric
#     "solution status". GLPK cannot: MathProg aborts on a failed `solve`, so no
#     post-solve statement ever runs.
#   * `solver.log` -- the solver's own log, which every backend is now asked to
#     write beside the run record (`log =`, see `.solver_log_name()`); glpsol
#     wrote it one level down in `output/`, so both places are read. Its verdict
#     lines are the only evidence GLPK leaves, and it exits 0 either way, so the
#     exit code cannot be used.
#
# Returns a one-line verdict, or NULL when nothing definite was found.
#' @noRd
.solver_verdict <- function(solver.dir) {
  if (is.null(solver.dir) || !nzchar(solver.dir)) return(NULL)
  odir <- file.path(solver.dir, "output")

  lf <- file.path(odir, "log.csv")
  if (file.exists(lf)) {
    lg <- tryCatch(utils::read.csv(lf, stringsAsFactors = FALSE),
                   error = function(e) NULL)
    if (!is.null(lg) && all(c("parameter", "value") %in% names(lg))) {
      ts <- lg$value[lg$parameter == "termination status"]
      if (any(lg$parameter == "no primal solution") || length(ts) > 0)
        return(paste0("the solver returned no primal solution",
                      if (length(ts) > 0)
                        paste0(" (termination status: ", ts[1], ")") else ""))
      ss <- lg$value[lg$parameter == "solution status"]
      if (length(ss) > 0 && !identical(as.character(ss[1]), "1"))
        return(paste0("the solver reported solution status ", ss[1],
                      " (1 == optimal)"))
    }
  }

  # The matrix route: a solve that ends without values writes only its status
  # to `model.sol` -- HiGHS as `Model status` and the status on the next line,
  # cuOpt as `# Status: <status>` -- and no `output/` at all.
  sol <- file.path(solver.dir, "model.sol")
  if (file.exists(sol)) {
    top <- tryCatch(readLines(sol, n = 3L, warn = FALSE),
                    error = function(e) character())
    st <- if (length(top) >= 2L && identical(trimws(top[1]), "Model status")) {
      trimws(top[2])
    } else if (length(top) && grepl("^#\\s*Status\\s*:", top[1])) {
      trimws(sub("^#\\s*Status\\s*:", "", top[1]))
    } else NA_character_
    if (!is.na(st) && nzchar(st) && !grepl("optimal", st, ignore.case = TRUE)) {
      return(paste0("the solver reported ", st))
    }
  }

  # GAMS's own listing, as a SECOND source beside `log.csv`. The csv's
  # "solution status" is written by a template `put energyRt.Modelstat`, i.e. by
  # the model; the listing is the solver's. A GAMS run that ends non-optimal
  # still exports an all-zero solution, which reads back as a complete answer
  # at objective 0, so a missed verdict here is a silent wrong result.
  lst <- c(Sys.glob(file.path(solver.dir, "*.lst")),
           Sys.glob(file.path(solver.dir, "_neos_unzip", "*.lst")))
  for (f in lst) {
    txt <- tryCatch(readLines(f, warn = FALSE), error = function(e) character())
    ms <- grep("^[*]{4}[[:space:]]+MODEL STATUS", txt, value = TRUE)
    if (length(ms) == 0) next
    tail_txt <- sub(".*MODEL STATUS", "", ms[1])
    code <- suppressWarnings(as.integer(
      regmatches(tail_txt, regexpr("[0-9]+", tail_txt))))
    # 1 optimal, 2 locally optimal, 7 feasible, 8 integer solution
    if (length(code) == 1 && !is.na(code) && !code %in% c(1L, 2L, 7L, 8L)) {
      return(paste0("GAMS reported ", trimws(sub("^[*]+", "", ms[1])),
                    " (listing: ", basename(f), ")"))
    }
  }

  # `<run>/solver.log` is where every backend writes now; `output/solver.log`
  # is where glpsol used to, so a run already on disk still parses.
  sl <- c(file.path(solver.dir, "solver.log"), file.path(odir, "solver.log"))
  sl <- sl[file.exists(sl)]
  if (length(sl)) {
    txt <- tryCatch(unlist(lapply(sl, readLines, warn = FALSE)),
                    error = function(e) character())
    pat <- c("NO PRIMAL FEASIBLE SOLUTION" = "the model is INFEASIBLE",
             "UNBOUNDED SOLUTION"          = "the model is UNBOUNDED",
             "NO DUAL FEASIBLE SOLUTION"   = "the model has no dual feasible solution")
    for (k in names(pat))
      if (any(grepl(k, txt, fixed = TRUE)))
        return(paste0(pat[[k]], " (glpsol: ",
                      trimws(grep(k, txt, fixed = TRUE, value = TRUE)[1]), ")"))
  }
  NULL
}

#' Read a solved run's solution into a scenario
#'
#' @description
#' Reads the variables a solver wrote for one run and returns the scenario with
#' its `@modOut` populated. This is the import step: `solve_scenario()` leaves
#' the raw output on disk, and nothing else reads it.
#'
#' @details
#' Without `run`, it reads the active run — or, for a freshly loaded scenario,
#' the `default:` run named in `scenario.yml`. Naming a variant run switches
#' the whole in-memory *problem*, settings and parameters together, so
#' [getData()] stays consistent with the run you are looking at.
#'
#' Reading alone does not persist anything: [save_scenario()] writes the
#' `modOut/` store, and [import_solution()] does both in one call.
#' [scenario_solutions()] lists what each run holds before you choose.
#'
#' @section Why the imported store, and not just `output/`:
#' The two are different things, and `modOut/` is not a compressed copy of
#' `output/`. The solver's dump is untyped text in the backend's own naming;
#' the import normalises the backend away (GDX, CSV, Arrow and Parquet all
#' land in one store), synthesises the set aliases no solver writes (`src`,
#' `dst`, `regionp`, `yearp`, `acomm`, `commp`, `timeslicep`), types every
#' dimension against its declared set members rather than the values that
#' happen to occur, keeps an empty typed skeleton for variables the solver
#' skipped so their columns stay known, and computes two variables no solver
#' ever wrote — `vTechEmsFuel` (emission factors against `vTechInp`) and
#' `vUserCosts` (each cost object against the variable it is defined on).
#'
#' Re-deriving that on demand would also need `@modInp`, since the set members
#' come from the problem — and a variant swap may have replaced it.
#'
#' @param object scenario object.
#' @param run character, optional run to read: `"<solve>"` for a base-problem
#'   run or `"<variant>/<solve>"` — see [scenario_runs()]. The scenario's
#'   active run switches to it. Default `NULL` reads the active run (or, for
#'   a freshly loaded scenario, the manifest's `default:` run).
#' @param dir deprecated: the former spelling of `solver.dir`, still accepted
#'   with a message.
#' @param wait `FALSE` (default) reads what is there now. `TRUE` blocks until
#'   the run's `output/` is complete, which is what a detached solve
#'   (`wait = FALSE` on the solve) needs; a number waits that many seconds and
#'   then gives up. It waits on `run`, or `solver.dir`, or else the scenario's
#'   active run -- the one a detached `solve_scenario()` returned.
#' @param save logical. `TRUE` persists the solution with [save_scenario()],
#'   so it survives the session -- this is what [import_solution()] did. A read
#'   that produced no variables refuses to save rather than writing an empty
#'   store over a run whose `output/` is the only copy.
#' @param restore_solver logical. Copy the solver identity recorded in the
#'   run's `solver.csv` onto the scenario. `NULL` (default) means "when
#'   saving", which is what makes an imported run reproducible.
#' @param promote logical, make the read run the scenario's active solution
#'   ([promote_solution()]). Requires the store on disk, so it implies `save`.
#' @param cleanup logical, drop the solver's raw `output/` afterwards
#'   ([drop_solver_outputs()]). A clean-up failure warns and does not undo the
#'   import.
#' @param ... optional `solver.dir`: a run's working folder outside the
#'   scenario, read instead of resolving a recorded run -- a solve that ran
#'   outside R, on a cluster or a rented GPU. It is the same argument as in
#'   [solve_scenario()] and [write_model()]; a recorded run is chosen with
#'   `run = ` instead. `tmp.dir` is a deprecated alias.
#' @param ondisk logical. `TRUE` writes each variable into the run's
#'   `modOut/` store as it is read, instead of returning the whole solution in
#'   memory; the returned `@modOut` is then an on-disk object read lazily.
#'   Defaults to `!isInMemory(obj)`. Needs a run folder, so an external
#'   `solver.dir` falls back to memory. The saved scenario still has to be
#'   saved: [save_scenario()] records the store, and skips rewriting it.
#'
#' @section The solver's `output/` is never modified:
#' Reading a solution only ever reads `output/`, whatever `ondisk` is. It is
#' the solver's raw dump and, until the solution has been imported, the only
#' copy of it — [drop_solver_outputs()] is the one verb that removes it, it
#' refuses while the run is not imported, and it is dry-run by default.
#'
#' @return
#' The function returns the scenario object with populated modOut slot
#' from the solved model directory.
#' @export
#' @seealso `save = TRUE` keeps the solution ([import_solution()] is the
#'   deprecated spelling of that);
#'   [scenario_solutions()] to see what each run holds; [solve_scenario()],
#'   [save_scenario()].
#'
#' @rdname read
#' @examples
#' \dontrun{
#' scen <- read_solution(scen)                    # the active run
#' scen <- read_solution(scen, run = "low/glpk")  # a variant's run
#' }
#' @family solving

read_solution <- function(object, run = NULL, dir = NULL, wait = FALSE,
                          save = FALSE, restore_solver = NULL,
                          promote = FALSE, cleanup = FALSE, ...,
                          ondisk = !isInMemory(object)) {
  scen <- object
  ## arguments
  # scen
  # readOutputFunction = read.csv (may use data.table::fread)
  # solver.dir - dir to read results from; default: the active run's solver/
  # verbose = TRUE - print working data
  arg <- .solver_dir_aliases(list(...))
  arg <- .resolve_verbose_arg(arg)
  if (is.null(arg$readOutputFunction)) {
    arg$readOutputFunction <- data.table::fread
  }
  if (!is.null(dir)) {
    .say("read_solution(): `dir` is deprecated; use `solver.dir = `.")
    if (is.null(arg$solver.dir)) arg$solver.dir <- dir
  }
  # A detached solve returns before the solver has written anything, and a
  # solve that ran outside R may not have started yet. Waiting happens BEFORE
  # the busy guard below, which a finished output/ then satisfies.
  if (!identical(wait, FALSE)) {
    .read_wait_for_output(scen, run, arg$solver.dir, wait)
  }
  if (isTRUE(promote)) save <- TRUE   # promotion reads the saved store

  if (!is.null(run)) {
    # switch the active run: read this run's solver/output and remember it
    # A run still being written has no solution to read: output/ is partial,
    # and the fallbacks below would otherwise serve an earlier solve's modOut
    # as if it were this one's.
    .run_busy_guard(scen, run, "Cannot read this run",
                    force = isTRUE(arg$force))
    id <- .parse_run_id(run, scen)
    run_solver <- .run_solver_dir(.run_dir(scen, id$variant, id$solve))
    if (!dir.exists(run_solver)) {
      stop("Run '", .run_id(id$variant, id$solve), "' has no solver ",
           "directory under '", scen@path, "'.\n  Available runs:\n",
           .run_list_hint(scen))
    }
    # crossing a problem boundary (base <-> variant, or between variants)
    # swaps the in-memory problem — settings + modInp — from the target's
    # saved swap data before the solution is read. A variant DIR without a
    # variant.yml is not an own problem — it is a legacy/interim wrapper
    # (e.g. the retired runs/default/) around the SAME problem: no swap.
    if (!identical(id$variant, .run_variant(scen))) {
      own_problem <- !nzchar(id$variant) ||
        file.exists(fp(scen@path, "runs", id$variant, "variant.yml"))
      if (own_problem) {
        scen <- .variant_swap(scen, id$variant)
      }
    }
    arg$solver.dir <- run_solver
    scen@misc$variant <- if (nzchar(id$variant)) id$variant else NULL
    scen@misc$run <- id$solve
    scen@misc$tmp.dir <- NULL
    scen@misc$solver.dir <- NULL
  }
  if (is.null(arg$solver.dir)) {
    if (nzchar(scen@misc$run %||% "")) {
      # recorded run: the directory is derived, never stored
      arg$solver.dir <- .run_solver_dir(
        .run_dir(scen, .run_variant(scen), scen@misc$run))
    } else if (!is.null(scen@misc$solver.dir %||% scen@misc$tmp.dir)) {
      # external solve, or an object saved by an older version
      arg$solver.dir <- scen@misc$solver.dir %||% scen@misc$tmp.dir
    } else {
      # fall back to the manifest's default run
      id <- .scenario_default_run(scen)
      if (!is.null(id)) {
        arg$solver.dir <- .run_solver_dir(
          .run_dir(scen, id$variant, id$solve))
        scen@misc$variant <- id$variant
        scen@misc$run <- id$solve
      }
    }
    if (is.null(arg$solver.dir)) {
      stop("No solver directory to read from: the scenario has no active or ",
           "default run. Pass run= (see scenario_runs()) or solver.dir=.")
    }
  }
  # the solve step announces the read itself
  .announce <- !identical(arg$.announce, FALSE)
  arg$.announce <- NULL
  .t0 <- if (.announce) {
    .act("Reading the solution of scenario '", scen@name, "'")
  }
  # Read basic variable list (vrb_list) and additional if user need (vrb_list2)
  var_file <- paste(arg$solver.dir, "/output/variable_list.csv", sep = "")
  vrb_list <- try({
    arg$readOutputFunction(
      var_file,
      stringsAsFactors = FALSE
      )$value
  }, silent = TRUE)
  if (inherits(vrb_list, "try-error")) {
    msg <- paste0("Solution files not found\n", var_file)
    # A solver that reaches a definite "there is no solution" conclusion --
    # infeasible, unbounded, a time limit -- writes no variable files. That is
    # an ANSWER, not a broken toolchain, so it is reported and the scenario
    # comes back with an empty `modOut` (callers read the objective as NA).
    # Missing files with NO verdict still stop: that is a solver that never ran.
    verdict <- .solver_verdict(arg$solver.dir)
    if (!is.null(verdict)) {
      warning("Scenario '", scen@name, "': ", verdict,
              ". No solution was written to ", arg$solver.dir,
              .baseyear_infeasible_hint(scen, verdict), call. = FALSE)
      if (isTRUE(save) || isTRUE(cleanup)) {
        .read_no_import_stop(run, arg$solver.dir)
      }
      return(invisible(object))
    }
    # The run's own imported store, if it has one. A FALLBACK, never a
    # preference: `solve_scenario()` overwrites a run's `output/` in place
    # while the previous save's `modOut/` is still sitting there, so
    # preferring the store would quietly serve the older solve's numbers.
    att <- .modout_attach(scen, arg$solver.dir)
    if (!is.null(att)) {
      if (arg$verbose) {
        .say("Run '", scen@misc$run %||% "?", "': no readable solver ",
                "output; reading its imported modOut/ store instead.")
      }
      return(invisible(att))
    }
    # Never hand back the ORIGINAL object here. It is still positioned on
    # whatever run was active before, so a failed switch used to return
    # another run's solution with no error at all.
    if (nzchar(scen@misc$run %||% "")) {
      # a run still being written, or one whose process is gone, is said as
      # such: neither is a missing file
      pending <- .read_run_pending(scen)
      msg <- pending %||% paste0(msg, "
  Run '", scen@misc$run,
                    "' has neither readable output/ nor an imported modOut/ ",
                    "store, so its solution cannot be read. ",
                    "scenario_solutions() lists what each run holds.")
    }
    if (is.null(arg$stop_on_error) || !identical(arg$stop_on_error, FALSE)) {
      stop(msg, call. = FALSE)
    }
    .say(msg)
    if (isTRUE(save) || isTRUE(cleanup)) {
      .read_no_import_stop(run, arg$solver.dir)
    }
    return(invisible(object))
  }
  if (file.exists(paste(arg$solver.dir, "/output/variable_list2.csv", sep = ""))) {
    vrb_list2 <- arg$readOutputFunction(
      paste(arg$solver.dir, "/output/variable_list2.csv", sep = ""),
      stringsAsFactors = FALSE
    )$value
  } else {
    vrb_list2 <- character()
  }
  rr <- list(
    variables = list(),
    set = arg$readOutputFunction(
      paste(arg$solver.dir, "/output/raw_data_set.csv", sep = ""),
      stringsAsFactors = FALSE
    )
  )
  # Read set and alias
  ss <- list()
  for (k in unique(rr$set$set)) {
    ss[[k]] <- rr$set$value[rr$set$set == k]
  }
  # add alias
  ss$src <- ss$region
  ss$dst <- ss$region
  ss$regionp <- ss$region
  ss$yearp <- ss$year
  ss$acomm <- ss$comm
  ss$commp <- ss$comm
  ss$timeslicep <- ss$timeslice
  rr$set_vec <- ss
  # Every writer records the format it produced (the JuMP/Pyomo pair through
  # .resolve_exchange_formats(), GAMS in .write_model_GAMS). A scenario object
  # can still arrive without one: a run whose read phase never happened (an MPS
  # exported and solved elsewhere) leaves `settings@solver` empty. The run's
  # own `solver.csv` records what the write phase actually used, so consult it
  # before assuming CSV -- otherwise an Arrow run matches no files and reports
  # itself unsolved. Backends that record nothing at all (GLPK) still get CSV.
  if (is.null(scen@settings@solver$import_format) ||
      !nzchar(scen@settings@solver$import_format)) {
    .meta <- tryCatch(.read_solver_meta(arg$solver.dir),
                      error = function(e) NULL)
    .v <- if (is.null(.meta)) NULL else
      .meta$value[.meta$name == "import_format"]
    scen@settings@solver$import_format <-
      if (length(.v) && nzchar(.v[1])) .v[1] else "csv"
  }
  # The solution is converted and written variable by variable, inside the read
  # loops below: accumulating every raw table first and typing them afterwards
  # held the whole solution twice and set the memory peak before any of it
  # could be written. `@variables` starts pre-populated with one empty, typed
  # `variable` per declared variable (modOut's initialize); a variable the
  # solver skipped keeps that skeleton, so its column names stay known.
  .mo <- new("modOut")
  # Streaming needs a run label: an external `solver.dir` or a transient solve
  # has no run folder to write into.
  #
  # Written to a STAGING directory and swapped in only once the read has
  # finished. Streaming opened a window between "the variables are on disk"
  # and "the import is complete": an error in between -- a missing
  # `solver.csv`, an unreadable `log.csv`, a failure computing vTechEmsFuel --
  # left a store that `imported` could not tell from a finished one, with the
  # computed variables missing and `output/`, the only remaining copy, now
  # offered for deletion. Staging also protects a PREVIOUS good store: a
  # re-read that fails leaves it untouched.
  .stream_path <- NULL
  .stream_final <- NULL
  .stream_ok <- FALSE
  if (isTRUE(ondisk)) {
    .rl <- scen@misc$run %||% ""
    if (nzchar(.rl)) {
      .stream_final <- tryCatch(
        fp(.run_dir(scen, .run_variant(scen), .rl), "modOut"),
        error = function(e) NULL)
    }
    if (is.null(.stream_final)) {
      .say("read_solution(ondisk = TRUE): no run folder to stream into ",
              "(external or transient solve); reading into memory instead.")
    } else {
      .stream_path <- paste0(.stream_final, ".incoming")
      unlink(.stream_path, recursive = TRUE, force = TRUE) # stale attempt
    }
  }
  on.exit({
    if (!is.null(.stream_path) && !isTRUE(.stream_ok)) {
      unlink(.stream_path, recursive = TRUE, force = TRUE)
    }
  }, add = TRUE)
  .fill_var <- function(nm, dat) {
    v <- .mo@variables[[nm]]
    if (is.null(v)) {
      # `variable_list2.csv` can name variables the specification does not
      # know. Accept them rather than dropping the solve, but say so.
      warning("Solver returned an undeclared variable '", nm,
              "'; add it to data-raw/variables.yml. Stored untyped.")
      v <- newVariable(
        nm, dimSets = intersect(setdiff(colnames(dat), "value"), .dimSets),
        origin = "solver", declared = FALSE)
    }
    # A variable the solved template indexes by weather year while the
    # catalogue does not: the scenario holds one weather year, so the column
    # carries nothing and is dropped.
    if ("wyear" %in% colnames(dat) && !"wyear" %in% v@dimSets) {
      if (length(unique(dat$wyear)) > 1L) {
        stop("Variable '", nm, "' was solved over several weather years; ",
             "reading them is not available yet.", call. = FALSE)
      }
      dat$wyear <- NULL
    }
    v <- d2v(v, dat)
    if (!is.null(.stream_path)) {
      v <- obj2disk(v, path = fp(.stream_path, "variables", nm),
                    format = get_storage_format(), verbose = FALSE)
    }
    .mo@variables[[nm]] <<- v
    invisible(NULL)
  }
  if (grepl("^gdx$", scen@settings@solver$import_format, ignore.case = TRUE)) {
    .load_gdxlib()
    # Read variables gdx. `execute_unload` writes the whole GAMS workspace, so a
    # model variable arrives as a GAMS Variable -- dimensions plus
    # level/marginal/lower/upper/scale -- and the LEVEL is the value. A
    # Parameter already carries `value`. Either way what the loop below wants is
    # the dimensions followed by one `value` column.
    .gdx_container <- .gt("Container")$new(
      fp(arg$solver.dir, "output", "output.gdx"))
    .gdx_syms <- .gdx_container$listSymbols()
    .gdx_records <- function(nm) {
      if (!nm %in% .gdx_syms) return(NULL)
      sym <- .gdx_container[nm]
      r <- as.data.frame(sym$records)
      if (is.null(r) || !nrow(r)) return(NULL)
      att <- c("level", "marginal", "lower", "upper", "scale")
      if ("level" %in% names(r)) {
        r <- r[, c(setdiff(names(r), att), "level"), drop = FALSE]
        names(r)[ncol(r)] <- "value"
      }
      # Name the dimension columns from the symbol's DOMAIN, not from the record
      # frame. GAMS Transfer disambiguates a repeated domain with a positional
      # suffix -- `vTradeIr(trade,comm,region,region,year,timeslice)` arrives as
      # `trade_1, comm_2, region_3, region_4, ...` -- which matches no set name,
      # so the column's factor levels came back NULL and the dimension was lost
      # (6 declared, 5 "returned"). `make.unique(sep = ".")` restores the
      # `region` / `region.1` form the caller already normalises, and the domain
      # is the authority on both the names and their order.
      dom <- vapply(sym$domain,
                    function(x) if (is.character(x)) x else x$name, character(1))
      nd <- sum(names(r) != "value")
      if (length(dom) == nd && !any(dom == "*")) {
        names(r)[seq_len(nd)] <- make.unique(dom, sep = ".")
      }
      # dimensions come back as factors; the joins downstream key on character
      for (j in setdiff(names(r), "value")) {
        if (is.factor(r[[j]])) r[[j]] <- as.character(r[[j]])
      }
      r
    }
    .prg <- .progressor(along = c(vrb_list, vrb_list2))
    for (i in c(vrb_list, vrb_list2)) {
      .prg_tick(.prg, message = i)
      vr <- try(.gdx_records(i))
      if (inherits(vr, "try-error")) {
        .say(paste0("Error reading ", i, " from output.gdx"))
        next
      }
      if (is.null(vr)) next
      # The two-`region` -> `src`/`dst` rename used to be special-cased here and
      # nowhere else, so the GDX and CSV branches disagreed on the column names
      # of every duplicate-dimension variable. `d2v()` now renames positionally
      # onto the variable's declared `@colNames`, for both branches alike.
      if (ncol(vr) == 1) {
        .fill_var(i, data.frame(value = vr[1, 1]))
      } else {
        for (j in seq_len(ncol(vr))[colnames(vr) != "value"]) {
          # Remove [.][:digit:] if any
          if (all(colnames(vr)[j] != names(rr$set_vec))) {
            colnames(vr)[j] <- gsub("[.].*", "", colnames(vr)[j])
          }
          sname <- colnames(vr)[j] # set name
          # Save as.factor with existing levels
          if (sname != "year") {
            if (!is.null(scen@modInp@parameters[[sname]])) {
              set_levels <- get_data_slot(scen@modInp@parameters[[sname]])[[sname]]
            } else {
              set_levels <- sort(rr$set_vec[[sname]])
            }
            vr[[j]] <- factor(vr[[j]], levels = set_levels)
          } else {
            vr[[j]] <- as.integer(vr[[j]])
          }
        }
        .fill_var(i, vr)
      }
    }
  } else {
    # Read variables from CSV or Arrow (feather/parquet) per import_format. The
    # solver writes one file per variable to `output/`; the per-variable post-
    # processing (column de-suffixing + factor levels) is shared across formats.
    # Resolved above (from the scenario, else the run's solver.csv, else csv);
    # `%||% ""` only guards against an unset field reaching `==` as a
    # zero-length condition.
    .imf <- tolower(scen@settings@solver$import_format %||% "")
    .arrow_imp <- .imf %in% c("feather", "ipc", "arrow", "parquet")
    .ext <- if (.imf == "parquet") ".parquet" else if (.arrow_imp) ".arrow" else ".csv"
    # Count what was actually read. A per-variable miss is legitimate (a
    # variable with no non-zero values writes no file), but a TOTAL miss is
    # not: it means the solver wrote a format this reader is not looking for,
    # and skipping every file silently yields a scenario of zeros reported
    # OPTIMAL -- the shape of the bug that went undiagnosed for a day.
    .n_found <- 0L
    .prg <- .progressor(along = c(vrb_list, vrb_list2))
    for (i in c(vrb_list, vrb_list2)) {
      .prg_tick(.prg, message = i)
      vfile <- paste(arg$solver.dir, "/output/", i, .ext, sep = "")
      if (.arrow_imp) {
        if (!file.exists(vfile)) next # variable with no non-zero values
        vr <- .read_exchange_table(vfile)
      } else {
        vr <- arg$readOutputFunction(vfile, stringsAsFactors = FALSE)
      }
      if (ncol(vr) == 1) {
        .fill_var(i, data.frame(value = vr[1, 1]))
        .n_found <- .n_found + 1L
      } else {
        for (j in seq_len(ncol(vr))[colnames(vr) != "value"]) {
          # Remove [.][:digit:] if any
          if (all(colnames(vr)[j] != names(rr$set_vec))) {
            colnames(vr)[j] <- gsub("[.].*", "", colnames(vr)[j])
          }
          # Save all data with all levels
          if (colnames(vr)[j] != "year") {
            vr[[j]] <- factor(vr[[j]],
              levels = sort(rr$set_vec[[colnames(vr)[j]]])
            )
          }
        }
        .fill_var(i, vr)
        .n_found <- .n_found + 1L
      }
    }
    if (.n_found == 0L && length(c(vrb_list, vrb_list2)) > 0L) {
      stop("read_solution(): none of the ",
           length(c(vrb_list, vrb_list2)),
           " declared variables produced an output file.\n",
           "  Looked for '*", .ext, "' in: ", arg$solver.dir, "/output/\n",
           "  The solver reported a solution, so it wrote its results in ",
           "another format.\n  Check `import_format` on the solver ",
           "options (currently '", scen@settings@solver$import_format,
           "'): the MathProg/GLPK backend writes CSV only.", call. = FALSE)
    }
  }
  # duals, when the solve wrote them; a GAMS run unloads them with everything
  # else into its GDX
  .du <- .read_duals_output(arg$solver.dir)
  if (is.null(.du) &&
      grepl("^gdx$", scen@settings@solver$import_format, ignore.case = TRUE)) {
    .asked <- .duals_asked(scen, arg$solver.dir)
    if (!is.null(.asked)) {
      .du <- tryCatch(
        .read_duals_gdx(fp(arg$solver.dir, "output", "output.gdx"),
                        want = .asked, variables = c(vrb_list, vrb_list2)),
        error = function(e) {
          warning("The duals could not be read from output.gdx: ",
                  conditionMessage(e), call. = FALSE)
          NULL
        })
    }
  }
  if (!is.null(.du)) {
    .mo@duals <- list(variables = .du$variables, constraints = .du$constraints)
    .mo@misc$dual_list <- .du$list
    .mo@misc$dual_info <- .duals_info(.du$list, scen@settings@solver)
    tryCatch(.run_record_duals(arg$solver.dir, .mo@misc$dual_info),
             error = function(e) NULL)
    .say(.duals_line(.du$list, scen@misc$duals))
    if (!is.null(.stream_path)) {
      .mo@duals <- .duals_to_disk(.mo@duals, .stream_path)
    }
  }
  scen@modOut <- .mo
  # Read solution status
  scen@modOut@solutionLogs <- read.csv(paste(arg$solver.dir, "/output/log.csv",
    sep = ""
  ))
  # Only the FILE NAMES are kept: the model text itself already lives in the
  # run's solver directory, and importing it here used to bloat
  # every solved scenario by the full model source (again, on top of
  # settings@sourceCode). Nothing in the package consumed `solver$code1..n`.
  #
  # Wrapped, like the import_format lookup above: this is provenance, and a
  # run that arrived without its `solver.csv` -- a cloud solve, an unpacked
  # archive -- must not fail HERE, after the whole solution has been read,
  # for a field nothing consumes.
  solver_data <- tryCatch(.read_solver_meta(arg$solver.dir),
                          error = function(e) NULL)
  if (!is.null(solver_data)) {
    codes <- solver_data[grep("^code", solver_data$name), ]
    scen@settings@solver$code_files <- codes$value
  }
  if (all(scen@modOut@solutionLogs$parameter != "solution status")) {
    scen@modOut@stage <- "Scenario is not solved"
  } else if (all(scen@modOut@solutionLogs[
    scen@modOut@solutionLogs$parameter == "solution status", "value"
  ] != 1)) {
    scen@modOut@stage <- paste0(
      "The solution status is not optimal (",
      scen@modOut@solutionLogs[
        scen@modOut@solutionLogs$parameter == "solution status", "value"
      ], ")"
    )
  } else if (all(scen@modOut@solutionLogs$parameter != "done")) {
    scen@modOut@stage <- "Unexpected termination"
  } else {
    scen@modOut@stage <- "solved"
  }

  if (scen@modOut@stage != "solved") {
    warning(scen@modOut@stage,
            ". Any exported (incumbent) solution is still read; getData() ",
            "returns it with a warning.")
  }

  scen@modOut@sets <- rr$set_vec
  if (scen@modOut@stage == "solved") {
    # `vDummyImportCost` / `vDummyExportCost` are SOLVER variables: the model
    # declares them and `eqDummyImportCost` computes them weighted over timeslices
    # (glpk/energyRt.mod), and `read_solution` has already stored those values.
    # An R recomputation used to overwrite them here with an unweighted,
    # timeslice-resolved version whose shape did not even match the declaration --
    # removed. The solver's own value is correct and is what the objective used.
    tmp <- .get_data_slot(scen@modInp@parameters$pEmissionFactor)
    tmp$comm2 <- tmp$commp
    tmp$commp <- tmp$comm
    tmp$comm <- tmp$comm2
    tmp$comm2 <- NULL
    pTechEmisComm <- .get_data_slot(scen@modInp@parameters$pTechEmisComm)
    vTechEmsFuel <-
      merge0(
        merge0(pTechEmisComm, get_variable(scen, "vTechInp"),
          by = c("tech", "comm")
        ),
        tmp,
        by = "comm"
      )
    vTechEmsFuel$comm <- vTechEmsFuel$commp
    if (nrow(vTechEmsFuel) > 0) {
      vTechEmsFuel <- aggregate(
        vTechEmsFuel$value.x * vTechEmsFuel$value.y * vTechEmsFuel$value,
        vTechEmsFuel[, c("tech", "comm", "region", "year", "timeslice")], sum
      )
      vTechEmsFuel$value <- vTechEmsFuel$x
      vTechEmsFuel$x <- NULL
      scen@modOut@variables$vTechEmsFuel <-
        d2v(scen@modOut@variables$vTechEmsFuel, vTechEmsFuel)
    }
    # else: the empty branch used to build a 4-column frame (no `timeslice`) against
    # this variable's 5-column declaration. The pre-populated typed skeleton is
    # already empty and correctly shaped, so there is nothing to do.

    # Estimate Costs
    if (length(getNames(scen, "costs")) != 0) {
      cst <- getObjects(scen, "costs")
      costs_tot <- data.frame(
        costs = character(), region = character(), year = integer(),
        value = numeric(), stringsAsFactors = FALSE
      )
      for (tmp in cst) {
        in_dat <- get_variable(scen, tmp@variable)
        if (anyDuplicated(.variable_set[[tmp@variable]])) {
          # The `mCosts<name>` map this is merged against was built with the
          # "2"-suffix convention, so keep using it here rather than the
          # variable's own `@colNames` (src/dst), or the merge becomes a cross
          # join. `.dedup2()` is the shared spelling of that convention.
          colnames(in_dat) <- c(.dedup2(.variable_set[[tmp@variable]]), "value")
        }
        if (nrow(in_dat) != 0 &&
          !is.null(scen@modInp@parameters[[paste0("mCosts", tmp@name)]])) {
          in_dat <- merge0(
            in_dat,
            .get_data_slot(
              scen@modInp@parameters[[paste0("mCosts", tmp@name)]]
            )
          )
        }
        if (nrow(in_dat) != 0 &&
          !is.null(scen@modInp@parameters[[paste0("pCosts", tmp@name)]])) {
          prm <- .get_data_slot(
            scen@modInp@parameters[[paste0("pCosts", tmp@name)]]
          )
          if (ncol(prm) == 1) {
            in_dat$value <- in_dat$value * prm$value
          } else {
            colnames(prm)[ncol(prm)] <- "par"
            in_dat <- merge0(in_dat, prm)
            in_dat$value <- in_dat$value * in_dat$par
            in_dat$par <- NULL
          }
        } else if (nrow(in_dat) != 0 && length(tmp@defVal) == 1 &&
                   is.finite(tmp@defVal)) {
          # scalar multiplier: no pCosts* parameter is written, the constant
          # lives in the cost object's @defVal (same as the model equation)
          in_dat$value <- in_dat$value * tmp@defVal
        }
        # Mirror of the generated equation: a per-timeslice variable is a rate,
        # so it is weighted to the year before the annual aggregation. The
        # equation carries the same factor (R/class-costs.R).
        if (nrow(in_dat) != 0 && "timeslice" %in% colnames(in_dat)) {
          wp <- scen@modInp@parameters[["pTimesliceWeight"]]
          if (!is.null(wp)) {
            wd <- .get_data_slot(wp)
            if (!is.null(wd) && nrow(wd) > 0) {
              colnames(wd)[ncol(wd)] <- "wgt"
              in_dat <- merge0(in_dat, wd)
              in_dat$value <- in_dat$value * in_dat$wgt
              in_dat$wgt <- NULL
            }
          }
        }
        if (nrow(in_dat) != 0) {
          in_dat <- aggregate(
            in_dat[, "value", drop = FALSE],
            in_dat[, c("region", "year"), drop = FALSE], sum
          )
          in_dat$costs <- tmp@name
          costs_tot <- rbind(
            costs_tot,
            in_dat[, c("costs", "region", "year", "value"),
              drop = FALSE
            ]
          )
        }
      }
      scen@modOut@variables$vUserCosts <-
        d2v(scen@modOut@variables$vUserCosts, costs_tot)
    }
  }
  if (.announce) {
    .n_var <- length(c(vrb_list, vrb_list2))
    .say_done(
      "Solution", "read from", arg$solver.dir, t0 = .t0,
      note = c(paste0(.n_var, " variable", if (.n_var != 1L) "s"),
               if (identical(scen@modOut@stage, "solved")) "optimal",
               if (is.null(.stream_path)) "in memory" else "on disk"))
  }
  # `solved` had no writer at all (initialised FALSE at interpolation and never
  # updated), so it read FALSE even after an optimal solve. It now records that
  # the solve produced a readable optimal solution, alongside `optimal`.
  # The two computed variables (above) are written last, then the container
  # itself is marked -- `get_ondisk_slots()` must be non-empty or every later
  # rebase is a silent no-op and the store reads back as zero rows.
  if (!is.null(.stream_path)) {
    for (.nm in c("vTechEmsFuel", "vUserCosts")) {
      .v <- scen@modOut@variables[[.nm]]
      if (!is.null(.v) && !isOnDisk(.v) && nrow(get_data_slot(.v)) > 0) {
        scen@modOut@variables[[.nm]] <- obj2disk(
          .v, path = fp(.stream_path, "variables", .nm),
          format = get_storage_format(), verbose = FALSE)
      }
    }
    # The read finished, so the staged store is complete: swap it in. The
    # previous store is moved aside first and removed only once the new one
    # is in place, so an interrupted swap leaves one of the two, never
    # neither.
    .prev <- paste0(.stream_final, ".prev")
    unlink(.prev, recursive = TRUE, force = TRUE)
    if (dir.exists(.stream_final) && !file.rename(.stream_final, .prev)) {
      stop("Could not replace the solution store at '", .stream_final,
           "': the read is complete and staged at '", .stream_path,
           "'. Something else is holding the folder open.", call. = FALSE)
    }
    if (!file.rename(.stream_path, .stream_final)) {
      if (dir.exists(.prev)) file.rename(.prev, .stream_final) # put it back
      stop("Could not move the staged solution into '", .stream_final, "'.",
           call. = FALSE)
    }
    unlink(.prev, recursive = TRUE, force = TRUE)
    .stream_ok <- TRUE

    # Every variable recorded its path under the staging name; repoint them,
    # or the next read goes looking for a directory that no longer exists.
    for (.nm in names(scen@modOut@variables)) {
      .v <- scen@modOut@variables[[.nm]]
      if (isS4(.v) && length(get_ondisk_slots(.v))) {
        scen@modOut@variables[[.nm]] <- setObjPath(
          .v, path = fp(.stream_final, "variables", .nm))
      }
    }
    scen@modOut@duals <- .duals_to_disk(scen@modOut@duals, .stream_final)
    scen@modOut <- set_ondisk_slots(scen@modOut)
    scen@modOut <- setObjPath(scen@modOut, path = .stream_final)
    scen@modOut <- mark_ondisk(scen@modOut)
    if (arg$verbose) .say_written("Solution", .stream_final)
  }
  if (scen@modOut@stage == "solved") {
    scen@status$optimal <- TRUE
    scen@status$solved <- TRUE
    # ... and on disk: the run record is written by `solve_scenario()`, so a
    # run read afterwards kept `status: not-optimal` while the object said
    # solved. See `.run_record_read()` for why it is not a full record write.
    .run_record_read(scen, arg$solver.dir)
  } else {
    # The status describes THIS solution. Left as it was, an earlier `TRUE`
    # (an earlier solve, or a base the scenario was derived from) called a
    # time-limited iterate optimal, and solve_scenario() recorded it as solved.
    scen@status$optimal <- FALSE
  }

  # Keeping the solution is available on BOTH branches -- a recorded run and an
  # external `dir` -- so a solve that ran outside R is read back and kept in
  # one call.
  # Restoring the solver identity does NOT depend on saving: it is what makes a
  # read run reproducible, and a caller may want that without persisting
  # anything -- which is what import_solution(restore_solver = TRUE,
  # save = FALSE) meant. `NULL` means "when saving".
  if (isTRUE(restore_solver %||% isTRUE(save))) {
    sid <- tryCatch(.solver_identity(arg$solver.dir), error = function(e) NULL)
    if (!is.null(sid)) {
      for (k in names(sid)) scen@settings@solver[[k]] <- sid[[k]]
      # regenerated by every backend; never carried between machines
      scen@settings@solver$cmdline <- NULL
    }
  }

  if (isTRUE(save) || isTRUE(cleanup)) {
    # The guard. The early returns above hand back the ORIGINAL object when the
    # dump cannot be read, so "no variables" is the signal that nothing was
    # imported -- and saving then would write an empty store over a run whose
    # `output/` is still the only copy.
    nfilled <- sum(vapply(scen@modOut@variables, function(v) {
      d <- tryCatch(get_data_slot(v), error = function(e) NULL)
      !is.null(d) && nrow(d) > 0
    }, logical(1)))
    if (nfilled == 0L) .read_no_import_stop(run, arg$solver.dir)
    if (isTRUE(save)) scen <- save_scenario(scen, verbose = arg$verbose)
    lbl <- run %||% scen@misc$run
    if (isTRUE(promote) && nzchar(lbl %||% "")) {
      scen <- promote_solution(scen, run = lbl, save = TRUE,
                               verbose = isTRUE(arg$verbose))
    }
    if (isTRUE(cleanup) && nzchar(lbl %||% "")) {
      tryCatch(drop_solver_outputs(scen, runs = lbl, dry_run = FALSE,
                                   verbose = isTRUE(arg$verbose)),
               error = function(e) {
                 warning("Read and saved, but the clean-up failed: ",
                         conditionMessage(e), call. = FALSE)
               })
    }
  }
  # On disk: the folder records the read of the scenario's own run. Not a read
  # of another run (`run =`), which only looks, and not under the solve step,
  # which records itself.
  if (.announce && !isTRUE(save) && is.null(run) && !is.null(.stream_path)) {
    scen <- .persist_stage(scen)
  }
  # `ondisk = "auto"`: with its solution read in, a scenario that has outgrown
  # its allowance moves to disk. Not for a read of another run, which only
  # looks.
  if (is.null(run)) scen <- .mem_guard(scen)
  invisible(scen)
}

# Why the active run of `scen` has no solution to read yet, as one message:
# it is still running, or its process is gone and nothing was written. NULL
# for a run that closed its record, which is then a case of missing files.
#' @noRd
.read_run_pending <- function(scen) {
  run <- scen@misc$run %||% ""
  if (!nzchar(run)) return(NULL)
  run_dir <- tryCatch(.run_dir(scen, .run_variant(scen), run),
                      error = function(e) NULL)
  if (is.null(run_dir)) return(NULL)
  ry <- fp(run_dir, "run.yml")
  if (!file.exists(ry)) return(NULL)
  rec <- tryCatch(yaml::read_yaml(ry), error = function(e) NULL)
  if (is.null(rec) ||
      !identical(as.character(rec$status %||% ""), "running")) {
    return(NULL)
  }
  st <- .get_run_state(rec, has_solution = FALSE, run_dir = run_dir)
  head <- paste0("Scenario '", scen@name, "': run '", run, "' ")
  if (identical(st, "crashed")) {
    return(paste0(head, "stopped without writing a solution: its record ",
                  "says `running`, but the process is gone. clear_run() ",
                  "releases the run so it can be solved again."))
  }
  el <- .run_elapsed(rec)
  # the matrix route: the solver has reported, the tables are being written
  res <- tryCatch(readRDS(fp(.run_solver_dir(run_dir), "solve_result.rds")),
                  error = function(e) NULL, warning = function(w) NULL)
  stage <- if (is.list(res) && length(res$status_message)) {
    paste0("The solver has finished (", res$status_message[1],
           ") and the results are being written. ")
  } else {
    "The solver has not finished. "
  }
  paste0(head, "is still running", if (nzchar(el)) paste0(" (", el, ")"),
         ", so there is no solution to read yet. ", stage,
         "Read it again when the run is done; scenario_solutions() shows ",
         "its state.")
}

# `save`/`cleanup` asked for a solution to be KEPT, and there is none.
# Refusing is the point: saving here would write an empty store over a run
# whose `output/` is still the only copy. This is the rationale
# import_solution() carried, applied on every path that produces no variables
# -- including a solver verdict (infeasible, unbounded, a time limit), which is
# an answer rather than a failure but is still nothing to save.
.read_no_import_stop <- function(run, dir) {
  stop("Nothing was read from ",
       if (!is.null(run)) paste0("run '", run, "'") else paste0("'", dir, "'"),
       ": no variables were produced, so the scenario was left untouched.
",
       "  scenario_solutions() shows what each run holds; the solver's ",
       "output/ has not been modified.", call. = FALSE)
}

# Block until a run's solver has finished writing. `wait` is TRUE (no limit) or
# a number of seconds. The probe is the reader's own completeness test, so a
# detached solve and a solve that ran outside R are waited for identically.
.read_wait_for_output <- function(scen, run, dir, wait) {
  secs <- if (isTRUE(wait)) Inf else suppressWarnings(as.numeric(wait)[1])
  if (is.na(secs) || secs <= 0) return(invisible(FALSE))
  d <- if (!is.null(dir) && nzchar(dir[1])) {
    dir[1]
  } else if (!is.null(run)) {
    id <- tryCatch(.parse_run_id(run, scen), error = function(e) NULL)
    if (is.null(id)) NULL else .run_dir(scen, id$variant, id$solve)
  } else if (nzchar(scen@misc$run %||% "")) {
    # the scenario's active run: what `solve_scenario(wait = FALSE)` returned
    tryCatch(.run_dir(scen, .run_variant(scen), scen@misc$run),
             error = function(e) NULL)
  } else {
    NULL
  }
  if (is.null(d)) {
    stop("`wait` needs to know what to wait for: name the `run`, or the ",
         "`solver.dir` a solve is writing into; this scenario has no ",
         "active run.", call. = FALSE)
  }
  t0 <- Sys.time()
  repeat {
    if (.run_output_complete(d)) return(invisible(TRUE))
    el <- as.numeric(difftime(Sys.time(), t0, units = "secs"))
    if (el >= secs) {
      stop("Waited ", round(el), "s for the solver output in '", d,
           "' and it is still incomplete (no output/variable_list.csv).",
           call. = FALSE)
    }
    Sys.sleep(2)
  }
}
#' @rdname read
#' @method read scenario
#' @aliases read
#' @export
setMethod("read", "scenario", read_solution)


# `.paste_base_result2new()` (myopic / rolling-horizon result stitching) was
# retired: it reads `scen@misc$data.before`, which is assigned nowhere in the
# package, so its call site never fired.

#
