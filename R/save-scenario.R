# =============================================================================#
# runs.R — per-run folders and provenance (storage layout 3).
#
# A scenario's solve artifacts live under `runs/`:
#   runs/<solve>/            base-problem run: solved on the scenario-level
#                            modInp; the folder name is the solve label
#                            (solver dir name like "glpk"/"julia_highs", or a
#                            user label). Owns `run.yml` (provenance),
#                            `solver/` (the solver working directory, with the
#                            solver's own `solver/output/` untouched), and
#                            `modOut/` (the curated parquet solution store).
#   runs/<variant>/<solve>/  own-problem variant (stage S5): the variant
#                            folder carries `variant.yml` + its own modInp
#                            store, its children are its solves.
# Folder kind is self-describing: a dir with `run.yml` is a solve, a dir
# holding solve dirs (and, from S5, a `variant.yml`) is a variant. There is no
# "default" folder — the scenario manifest's `default:` field names the
# default run, and the user may change it.
# The run identifier is `"<solve>"` (base) or `"<variant>/<solve>"`.
# =============================================================================#

# active variant of the in-memory scenario; "" = base problem
.run_variant <- function(scen) {
  v <- scen@misc$variant
  if (is.character(v) && length(v) == 1L && nzchar(v)) v else ""
}

# run identifier from its parts: "glpk" or "cal-d24/glpk"
.run_id <- function(variant, solve) {
  if (nzchar(variant %||% "")) fp(variant, solve) else solve
}

.run_dir <- function(scen, variant, solve) {
  d <- if (nzchar(variant %||% "")) {
    fp(scen@path, "runs", variant, solve)
  } else {
    fp(scen@path, "runs", solve)
  }
  gsub("[\\/]+", "/", d)
}

# The solver working directory of a run.
#
# New runs write it FLAT -- straight into the run folder, beside `run.yml` --
# because `runs/<solve>/solver/` restated the solve name for seven characters,
# and the exchange writes one file per symbol under it. On Windows those paths
# reach the 260-character limit, and the solver's own name is part of the run
# folder, so the same model wrote fine under `julia_highs` and failed under
# `julia_highs_barrier`.
#
# Older layouts are still read: `solver/` (layout 3) and the interim S2/S3
# `script/`. An existing scenario therefore opens unchanged.
.run_solver_dir <- function(run_dir) {
  for (sub in c("solver", "script")) {
    d <- fp(run_dir, sub)
    if (dir.exists(d)) return(gsub("[\\/]+", "/", d))
  }
  gsub("[\\/]+", "/", run_dir)
}

# "glpk" -> (base, "glpk"); "cal-d24/glpk" -> ("cal-d24", "glpk")
.parse_run_id <- function(run, scen) {
  stopifnot(is.character(run), length(run) == 1L, nzchar(run))
  parts <- strsplit(run, "/", fixed = TRUE)[[1]]
  parts <- parts[nzchar(parts)]
  if (length(parts) == 1L) {
    list(variant = "", solve = parts[1])
  } else if (length(parts) == 2L) {
    list(variant = parts[1], solve = parts[2])
  } else {
    stop("Invalid run identifier '", run,
         "': use '<solve>' or '<variant>/<solve>'")
  }
}

# on-disk run directories: tibble(variant, solve, dir, has_record).
# A first-level dir with a run.yml is a base solve; one without (but with
# children carrying run.yml) is a variant — this also reads interim trees
# that still have the retired `default/` wrapper as a variant of that name.
.run_dirs <- function(scen) {
  root <- fp(scen@path, "runs")
  out <- tibble(variant = character(0), solve = character(0),
                dir = character(0), has_record = logical(0))
  if (!dir.exists(root)) return(out)
  for (d1 in list.dirs(root, recursive = FALSE)) {
    if (file.exists(fp(d1, "run.yml"))) {
      out <- bind_rows(out, tibble(
        variant = "", solve = basename(d1),
        dir = gsub("[\\/]+", "/", d1), has_record = TRUE
      ))
      next
    }
    children <- list.dirs(d1, recursive = FALSE)
    child_rec <- file.exists(fp(children, "run.yml"))
    if (any(child_rec) || file.exists(fp(d1, "variant.yml"))) {
      for (sd in children[child_rec]) {
        out <- bind_rows(out, tibble(
          variant = basename(d1), solve = basename(sd),
          dir = gsub("[\\/]+", "/", sd), has_record = TRUE
        ))
      }
    } else if (dir.exists(.run_solver_dir(d1)) &&
               !any(dir.exists(fp(children, "runs")))) {
      # a solve dir whose run.yml is missing (crash before the record):
      # still list it so the user can see and drop it
      out <- bind_rows(out, tibble(
        variant = "", solve = basename(d1),
        dir = gsub("[\\/]+", "/", d1), has_record = FALSE
      ))
    }
  }
  out
}

# Write the run record at solve start. Warns (does not lock) when a fresh
# `running` record from another session is found in the same run dir.
#
# `status` is "running" for a solve and "written" for a write-only stage: the
# files are in place and no solver was launched, which is the state solve()
# resumes from. Without a record such a directory reported `status = "unknown"`
# in scenario_runs() while scenario_run_info() errored on the very label it had
# just listed.
.run_record_start <- function(scen, arg, status = c("running", "written"),
                              prev = NULL) {
  status <- match.arg(status)
  run_dir <- arg$run.dir
  if (is_empty(run_dir)) return(invisible(NULL))
  ry <- fp(run_dir, "run.yml")
  # Claimed before the write phase by .executeScenario(); claim here too for
  # any caller that writes a record without having written files first.
  if (!isTRUE(attr(prev, "claimed"))) prev <- .run_record_claim(scen, arg)
  .run_record_write(scen, arg, status, run_dir, ry, prev)
}

# May this run directory be claimed? Hoisted out of .run_record_start() so
# .executeScenario() can ask BEFORE the write phase: both refusals below used
# to arrive with the solver files already on disk, and the live-run one wrote
# its matrix over another process's on the way to refusing it.
#
# Returns the `run.yml` it read (NULL when there is none), carrying
# `attr(, "claimed")` so .run_record_start() does not parse it twice.
.run_record_claim <- function(scen, arg) {
  run_dir <- arg$run.dir
  if (is_empty(run_dir)) return(structure(list(), claimed = TRUE))
  # sealed outputs accept no new recorded runs (see ?seal_scenario)
  .scenario_seal_guard(scen, "outputs")
  ry <- fp(run_dir, "run.yml")
  prev <- NULL
  if (file.exists(ry)) {
    prev <- tryCatch(yaml::read_yaml(ry), error = function(e) NULL)
    if (!is.null(prev) && identical(prev$status, "running")) {
      started <- tryCatch(
        as.POSIXct(prev$started, format = "%Y-%m-%dT%H:%M:%S", tz = "UTC"),
        error = function(e) NA)
      # A live run is not a stale record to warn about and overwrite: the
      # other process is still writing this directory, and whichever of the
      # two finished last would leave a record describing the other's files.
      # `unknown` refuses too -- see .get_pid_state().
      live <- .get_pid_state(prev)
      # `force = TRUE` overrides a record that cannot be VERIFIED -- a detached
      # run whose solver this session cannot see, one recorded on another
      # machine, one written before pids were kept. It does not override a
      # process known to be alive: that one is still writing this directory,
      # and whichever of the two finished last would leave a record describing
      # the other's files.
      forced <- identical(live, "unknown") && isTRUE(arg$force)
      if (forced) {
        warning("Run '", basename(run_dir), "' has a 'running' record from ",
                prev$hostname %||% "?", "/", prev$user %||% "?", " started ",
                prev$started %||% "?", " that this session cannot verify; ",
                "`force = TRUE` overwrites it.", call. = FALSE)
        live <- "dead"
      }
      if (live %in% c("alive", "unknown")) {
        why <- if (identical(live, "unknown")) {
          paste0("; ", .run_unknown_reason(prev))
        } else {
          ""
        }
        how <- if (identical(live, "unknown")) {
          paste0("
  Solve into another run (`run = \"<label>\"`), wait for it, ",
                 "pass `force = TRUE` to overwrite it, or clear_run() if you ",
                 "know it is gone.")
        } else {
          paste0("
  Its process is alive on this host (pid ", prev$pid %||% "?",
                 "), so `force = TRUE` will not overwrite it. Solve into ",
                 "another run (`run = \"<label>\"`) or wait for it.")
        }
        stop("Run '", basename(run_dir), "' is still running on ",
             prev$hostname %||% "?", "/", prev$user %||% "?", ", started ",
             prev$started %||% "?", " (", .run_elapsed(prev), " ago)", why,
             ".", how, call. = FALSE)
      }
      fresh <- !is.na(started) &&
        difftime(Sys.time(), started, units = "hours") < 24
      # `force` has just said the same thing, with the reason it applied
      if (fresh && !forced) {
        warning("Run '", basename(run_dir), "' has a 'running' record from ",
                prev$hostname %||% "?", "/", prev$user %||% "?",
                " started ", prev$started,
                " whose process is gone; it is overwritten.",
                call. = FALSE)
      }
    }
  }
  # `list()` rather than NULL: attributes cannot be set on NULL, and every
  # read of `prev` below goes through `%||%`.
  structure(prev %||% list(), claimed = TRUE)
}

# Write the record itself. Split from the claim above so the two can happen on
# either side of the write phase.
.run_record_write <- function(scen, arg, status, run_dir, ry, prev) {
  dir.create(run_dir, recursive = TRUE, showWarnings = FALSE)
  solver <- scen@settings@solver
  stamp <- .run_proc_stamp()
  rec <- list(
    label = arg$run.label %||% basename(run_dir),
    variant = arg$run.variant %||% "",
    scenario = scen@name,
    solver_name = solver$name %||% "",
    lang = solver$lang %||% "",
    solver = solver$solver %||% "",
    cmdline = paste(solver$cmdline %||% "", collapse = " "),
    started = .registry_now(),
    status = status,
    # what problem these files were written from, so solve() can tell a run it
    # may resume from one whose model has moved on (see .run_resumable())
    fingerprint = tryCatch(.problem_fingerprint(scen), error = function(e) ""),
    # the inputs alone, whatever solved them: a run of earlier inputs is told
    # from a run of the scenario's present ones (scenario_runs()$stale)
    inputs = .inputs_id(scen),
    modinp = if (nzchar(arg$run.variant %||% "")) "own" else "shared",
    energyRt_version = as.character(utils::packageVersion("energyRt")),
    hostname = .run_host(),
    user = unname(Sys.info()["user"]),
    # the process, so a record that stops being written can be told from one
    # whose writer is still alive (see R/run_state.R)
    pid = stamp$pid,
    pid_started = stamp$pid_started,
    # a detached launch keeps no handle on the solver, so the pid above is the
    # LAUNCHER's: recorded as provenance, not as evidence the solver runs.
    # A write-only stage launched nothing, so it is never detached.
    detached = !isTRUE(arg$wait) && identical(status, "running"),
    saved = prev$saved %||% .registry_now(),
    updated = .registry_now()
  )
  # the limits left out of the written model (`exclude = `)
  ex <- as.character(scen@misc$excluded %||% character())
  if (length(ex)) rec$excluded <- as.list(ex)
  # the duals asked of the solve (`duals = `): `all` or the constraint names
  du <- scen@misc$duals
  if (!is.null(du)) rec$duals <- if (isTRUE(du)) "all" else as.list(du)
  yaml::write_yaml(rec, ry)
  invisible(ry)
}

# The objective a run record should carry, and why it is missing when it is.
# Both writers that can record `solved` read it through here, so the record's
# invariant -- `solved` only with a number to show for it -- is decided once.
#
# `why` is what makes a demoted record diagnosable: the readings that come back
# empty are different faults (a solution holding no `vObjective` at all, one
# holding it empty, a store that cannot be read), and a bare NA names none of
# them.
#' @noRd
.rec_objective <- function(scen) {
  tryCatch({
    v <- get_variable(scen, "vObjective", data = TRUE)
    if (is.null(v)) {
      list(value = NA_real_,
           why = "the solution carries no `vObjective` variable")
    } else if (!is.data.frame(v) || !nrow(v) || !("value" %in% names(v))) {
      list(value = NA_real_, why = "`vObjective` came back empty")
    } else {
      val <- suppressWarnings(as.numeric(v$value[1]))
      if (is.finite(val)) {
        list(value = val, why = "")
      } else {
        list(value = NA_real_, why = "`vObjective` holds no finite value")
      }
    }
  }, error = function(e) list(
    value = NA_real_,
    why = paste0("reading `vObjective` failed (", conditionMessage(e), ")")))
}

# Apply that invariant to a record about to be written.
#
# A known objective is NEVER replaced by NA: the matrix route closes its own
# record with the objective the solver reported (`.run_record_close()`), and an
# unconditional overwrite here erased it.
#
# With no number -- neither freshly read nor already in the record -- `solved`
# becomes `unknown`. Not `finished`: that means the solver ran and the solution
# was deliberately not read, which is a choice, while this is ignorance. The
# caller warns if it writes a demoted record, so a no-op rewrite does not
# re-warn.
#' @noRd
.rec_claim_solved <- function(rec, status, obj) {
  if (is.finite(obj$value)) {
    rec$objective <- obj$value
  } else if (!is.finite(suppressWarnings(as.numeric(rec$objective %||%
                                                      NA_real_)))) {
    rec$objective <- NA_real_
  }
  demoted <- identical(status, "solved") &&
    !is.finite(suppressWarnings(as.numeric(rec$objective %||% NA_real_)))
  if (demoted) status <- "unknown"
  list(rec = rec, status = status, demoted = demoted)
}

#' @noRd
.rec_demoted_warning <- function(scen_name, run_label, why) {
  warning("Run '", run_label, "' of scenario '", scen_name,
          "' is optimal but no objective came back: ", why,
          ".\n  Recorded as `status: unknown`, not `solved`: a solved run ",
          "must be able to show its objective.", call. = FALSE)
}

# Finalize the run record after the solve (or on failure/interrupt).
.run_record_finish <- function(scen, arg, status, reason = NULL) {
  run_dir <- arg$run.dir
  if (is_empty(run_dir)) return(invisible(NULL))
  ry <- fp(run_dir, "run.yml")
  rec <- if (file.exists(ry)) {
    tryCatch(yaml::read_yaml(ry), error = function(e) list())
  } else {
    list()
  }
  # why a run failed, in the solver's own words; a run that ends otherwise
  # carries none, so an earlier failure's reason does not outlive it
  rec$reason <- .run_reason(reason)
  rec$finished <- .registry_now()
  started <- tryCatch(
    as.POSIXct(rec$started, format = "%Y-%m-%dT%H:%M:%S", tz = "UTC"),
    error = function(e) NA)
  if (!is.na(started)) {
    rec$duration_sec <- round(as.numeric(
      difftime(Sys.time(), started, units = "secs")), 1)
  }
  rec$status <- status
  rec$stage <- tryCatch(
    if (length(scen@modOut@stage)) scen@modOut@stage[1] else "",
    error = function(e) "")
  # `stage` stays whatever the solution said, so a demoted record reads
  # `status: unknown` / `stage: solved`: the solver's verdict beside the fact
  # that its value was not captured.
  obj <- .rec_objective(scen)
  cl <- .rec_claim_solved(rec, status, obj)
  rec <- cl$rec
  rec$status <- cl$status
  # resource footprint of the solve (R-heap now + high-water mark; see
  # .en_mem in R/log.R) and record bookkeeping
  m <- .en_mem()
  rec$mem_mb <- m$mem_mb
  rec$peak_mb <- m$peak_mb
  rec$updated <- .registry_now()
  yaml::write_yaml(rec, ry)
  # after the write, deliberately: a caller that catches warnings would
  # otherwise unwind this function and leave the run unrecorded.
  if (isTRUE(cl$demoted)) {
    .rec_demoted_warning(scen@name, rec$label %||% basename(run_dir), obj$why)
  }
  invisible(ry)
}

# The reason a run failed, as one line short enough for a record: the first
# line of the error, without a path to a log. NULL when there is none.
#' @noRd
.run_reason <- function(x) {
  if (inherits(x, "condition")) x <- conditionMessage(x)
  if (is.null(x) || !length(x)) return(NULL)
  x <- strsplit(as.character(x)[1], "\n", fixed = TRUE)[[1]]
  x <- trimws(x[nzchar(trimws(x))])
  if (!length(x)) return(NULL)
  x <- sub("[.]? *Log: .*$", "", x[1])
  if (nchar(x) > 200L) x <- paste0(substr(x, 1L, 197L), "...")
  x
}

# What a solver error means for the scenario, added to the error a failed
# solve stops with. Empty when the error says nothing about the model.
#' @noRd
.solve_error_hint <- function(msg) {
  if (!grepl("stopped by the watchdog: objective beyond", msg, fixed = TRUE)) {
    return("")
  }
  paste0("\nThe problem is probably infeasible or unbounded. ",
         "check_feasibility() looks for contradictory bounds in the scenario.")
}

# Claim a run record for the process that is about to solve it. The launcher
# recorded its OWN pid, which says nothing about a detached solver, so the
# child stamps its own and marks the pid as the solver's: `.get_pid_state()`
# then tests it like any other, and a child that is killed reads as `dead`
# rather than blocking the run until someone clears it.
#' @noRd
.run_record_own <- function(dir) {
  ry <- fp(dir, "run.yml")
  if (!file.exists(ry)) ry <- fp(dirname(dir), "run.yml")
  if (!file.exists(ry)) return(invisible(NULL))
  rec <- tryCatch(yaml::read_yaml(ry), error = function(e) NULL)
  if (is.null(rec)) return(invisible(NULL))
  stamp <- .run_proc_stamp()
  rec$pid <- stamp$pid
  rec$pid_started <- stamp$pid_started
  rec$pid_owner <- "solver"
  rec$hostname <- .run_host()
  rec$updated <- .registry_now()
  yaml::write_yaml(rec, ry)
  invisible(ry)
}

# Close the record of a run solved in ANOTHER process. `.run_record_finish()`
# needs the scenario and the solve arguments, which a detached child does not
# have: the status and the objective come from the solver instead, and the rest
# of the record from disk. `status` follows the same vocabulary -- `finished`
# for a solver that ran without the solution being read back, `not-optimal` for
# a verdict that produced no values.
#
# The memory figures are the CHILD's, which is the footprint the solve actually
# had -- the reason for solving in a process of its own.
#' @noRd
.run_record_close <- function(dir, status, objective = NA_real_,
                              reason = NULL) {
  ry <- fp(dir, "run.yml")
  # layout 3 keeps the matrix and the record in one directory; an older layout
  # puts the solver files in a subdirectory of the run
  if (!file.exists(ry)) ry <- fp(dirname(dir), "run.yml")
  if (!file.exists(ry)) return(invisible(NULL))
  rec <- tryCatch(yaml::read_yaml(ry), error = function(e) NULL)
  if (is.null(rec)) return(invisible(NULL))
  rec$reason <- .run_reason(reason)
  rec$finished <- .registry_now()
  started <- tryCatch(
    as.POSIXct(rec$started, format = "%Y-%m-%dT%H:%M:%S", tz = "UTC"),
    error = function(e) NA)
  if (!is.na(started)) {
    rec$duration_sec <- round(as.numeric(
      difftime(Sys.time(), started, units = "secs")), 1)
  }
  rec$status <- status
  if (length(objective) == 1L && is.finite(objective)) {
    rec$objective <- as.numeric(objective)
  }
  m <- .en_mem()
  rec$mem_mb <- m$mem_mb
  rec$peak_mb <- m$peak_mb
  rec$updated <- .registry_now()
  yaml::write_yaml(rec, ry)
  invisible(ry)
}

# Reconcile a run's record after `read_solution()` has read an optimal solution
# for it. `solve_scenario()` writes the record through `.run_record_finish()`,
# but a solution read later -- a re-read of an earlier run, or one solved
# outside energyRt and unpacked into its `output/` -- otherwise leaves the
# record saying `not-optimal` while the returned object says solved.
#
# Deliberately narrower than `.run_record_finish()`: only `status`, `stage` and
# `objective` are written. `duration_sec`, `mem_mb` and `peak_mb` describe the
# run that produced the solution, and recomputing them from the reading session
# would replace real measurements with meaningless ones.
.run_record_read <- function(scen, solver_dir) {
  if (!nzchar(scen@misc$run %||% "")) return(invisible(NULL))
  run_dir <- tryCatch(
    .run_dir(scen, .run_variant(scen), scen@misc$run),
    error = function(e) NULL)
  if (is.null(run_dir) || !dir.exists(run_dir)) return(invisible(NULL))
  # Only the run actually read from: `solver.dir=` can point anywhere, while
  # `scen@misc$run` may still name an unrelated run from an earlier read.
  same <- tryCatch(identical(
    normalizePath(.run_solver_dir(run_dir), winslash = "/", mustWork = FALSE),
    normalizePath(solver_dir, winslash = "/", mustWork = FALSE)),
    error = function(e) FALSE)
  if (!same) return(invisible(NULL))
  ry <- fp(run_dir, "run.yml")
  if (!file.exists(ry)) return(invisible(NULL))
  rec <- tryCatch(yaml::read_yaml(ry), error = function(e) NULL)
  if (is.null(rec)) return(invisible(NULL))
  obj <- .rec_objective(scen)
  cl <- .rec_claim_solved(rec, "solved", obj)
  # Already current, in whichever reading applies; do not churn `updated` and
  # do not warn a second time about the same demotion.
  if (identical(rec$status, cl$status) &&
      isTRUE(all.equal(rec$objective %||% NA_real_,
                       cl$rec$objective %||% NA_real_))) {
    return(invisible(NULL))
  }
  rec <- cl$rec
  rec$status <- cl$status
  rec$stage <- "solved"
  rec$updated <- .registry_now()
  yaml::write_yaml(rec, ry)
  if (isTRUE(cl$demoted)) {   # after the write, as in `.run_record_finish()`
    .rec_demoted_warning(scen@name, rec$label %||% basename(run_dir), obj$why)
  }
  invisible(ry)
}

#' List, inspect, and drop a scenario's runs
#'
#' @description
#' A solved scenario's runs live under `<scenario>/runs/` — base-problem runs
#' directly (`runs/glpk/`), own-problem variants as named folders holding
#' their solves (`runs/cal-d24/glpk/`) — each with a `run.yml` provenance
#' record (see `solve_scenario()`). The scenario manifest's `default:` field
#' names the default run.
#'
#' * `scenario_runs()` lists them as a tibble — one row per run, including
#'   legacy `script/<solver>/` directories from older layouts
#'   (`status = "legacy"`).
#' * `scenario_run_info()` returns one run's full `run.yml` record as a list.
#' * `drop_scenario_run()` deletes a run directory. The active run (the one
#'   currently loaded in the scenario object) is refused unless `force = TRUE`.
#'
#' `status` is what the run last recorded: `written`, `running`, `solved`,
#' `finished` (the solver ran and the solution was not read back),
#' `not-optimal`, `failed`, `interrupted`, `abandoned`. `solved` always carries
#' an objective; a run that was optimal but whose objective did not come back
#' is recorded `unknown` instead. `unknown` is also what a run *directory*
#' with no readable `run.yml` reports — those rows carry no `started`,
#' `duration_sec` or `updated`, which is how the two are told apart.
#'
#' @param object a scenario object with a non-empty `@path`.
#' @param run character, run identifier: `"<solve>"` for a base-problem run
#'   or `"<variant>/<solve>"`.
#' @param force logical, allow dropping the active run.
#'
#' @return `scenario_runs()` a tibble (run, variant, solve, status,
#'   solver_name, lang, started, duration_sec, peak_mb, updated,
#'   objective, modinp, active, stale). `stale` is `TRUE` for a run written
#'   from inputs other than the scenario's present ones -- the scenario was
#'   interpolated again and saved over the folder -- and `NA` where that
#'   cannot be told;
#'   `scenario_run_info()` a named list; `drop_scenario_run()` the dropped
#'   directory, invisibly.
#'
#' @rdname scenario_runs
#' @export
#' @examples
#' \donttest{
#' topia_elc <- topia$modules$electricity
#' mod  <- newModel("TOPIA", data = topia_elc$repo,
#'                  calendar = topia$modules$calendars$d365_h24_1dps,
#'                  region = topia_elc$regions,
#'                  horizon = topia$modules$horizons$BY2025_50_by10,
#'                  discount = 0.05)
#' mod <- setGeoscale(mod, topia_elc$geoscale)
#' scen <- interpolate_model(mod, name = "EX")
#'
#' # a freshly interpolated scenario has no runs yet; each solve adds one
#' scenario_runs(scen)
#' }
scenario_runs <- function(object) {
  stopifnot(is(object, "scenario"))
  active_variant <- .run_variant(object)
  active_solve <- object@misc$run %||% ""
  rows <- list()
  inputs_now <- .inputs_id(object)

  rd <- .run_dirs(object)
  for (i in seq_len(nrow(rd))) {
    rec <- if (rd$has_record[i]) {
      tryCatch(yaml::read_yaml(fp(rd$dir[i], "run.yml")),
               error = function(e) list())
    } else {
      list()
    }
    rows[[length(rows) + 1L]] <- tibble(
      run = .run_id(rd$variant[i], rd$solve[i]),
      variant = rd$variant[i],
      solve = rd$solve[i],
      # DERIVED, not the record's own field: a detached run's record stays
      # `running` until something reads it, and a crash never closes one at
      # all (R/run_state.R).
      status = .get_run_state(rec,
                              has_solution = .run_has_solution(rec, rd$dir[i]),
                              run_dir = rd$dir[i]),
      solver_name = rec$solver_name %||% "",
      lang = rec$lang %||% "",
      started = rec$started %||% "",
      duration_sec = as.numeric(rec$duration_sec %||% NA_real_),
      peak_mb = as.numeric(rec$peak_mb %||% NA_real_),
      updated = rec$updated %||% "",
      objective = as.numeric(rec$objective %||% NA_real_),
      modinp = rec$modinp %||% "shared",
      active = rd$variant[i] == active_variant && rd$solve[i] == active_solve,
      stale = .run_is_stale(rec, inputs_now)
    )
  }

  # legacy layout: <object>/script/<solver>/ (a `solver` csv marks a real run;
  # timestamp dirs from transient runs are listed too, fields empty)
  legacy_root <- fp(object@path, "script")
  if (dir.exists(legacy_root)) {
    active_dir <- gsub("[\\/]+", "/",
                       object@misc$solver.dir %||% object@misc$tmp.dir %||% "")
    for (sd in list.dirs(legacy_root, recursive = FALSE)) {
      solver_name <- ""
      sf <- fp(sd, "solver")
      if (file.exists(sf)) {
        sv <- tryCatch(utils::read.csv(sf, stringsAsFactors = FALSE),
                       error = function(e) NULL)
        if (!is.null(sv) && all(c("name", "value") %in% names(sv))) {
          solver_name <- sv$value[sv$name == "name"][1] %||% ""
        }
      }
      rows[[length(rows) + 1L]] <- tibble(
        run = basename(sd), variant = "", solve = basename(sd),
        status = "legacy",
        solver_name = solver_name %||% "", lang = "", started = "",
        duration_sec = NA_real_, peak_mb = NA_real_, updated = "",
        objective = NA_real_, modinp = "shared",
        active = identical(gsub("[\\/]+", "/", sd), active_dir),
        stale = NA
      )
    }
  }

  if (!length(rows)) {
    return(tibble(
      run = character(0), variant = character(0), solve = character(0),
      status = character(0), solver_name = character(0), lang = character(0),
      started = character(0), duration_sec = numeric(0),
      peak_mb = numeric(0), updated = character(0),
      objective = numeric(0), modinp = character(0), active = logical(0),
      stale = logical(0)
    ))
  }
  bind_rows(rows)
}

# A run of the scenario's shared problem is stale when it was written from
# inputs other than the scenario's present ones. NA where either side kept no
# identity (a run or a scenario from before it was recorded), and for a
# variant that owns its problem.
#' @noRd
.run_is_stale <- function(rec, inputs_now) {
  was <- as.character(rec$inputs %||% "")[1]
  if (!nzchar(was) || !nzchar(inputs_now) ||
      identical(rec$modinp %||% "shared", "own")) {
    return(NA)
  }
  !identical(was, inputs_now)
}

# Names the runs of earlier inputs that a save leaves in the folder.
#' @noRd
.say_stale_runs <- function(scen) {
  rr <- tryCatch(scenario_runs(scen), error = function(e) NULL)
  if (is.null(rr) || !nrow(rr)) return(invisible(character()))
  st <- as.character(rr$run[rr$stale %in% TRUE])
  if (length(st)) {
    .say("Scenario '", scen@name, "': ", length(st), " run",
         if (length(st) > 1L) "s", " of earlier inputs kept and marked ",
         "stale (scenario_runs()$stale): ", .brief_list(st),
         ". drop_scenario_run() removes one; interpolate_model(overwrite = ",
         "TRUE) starts the folder afresh.")
  }
  invisible(st)
}

#' @rdname scenario_runs
#' @export
scenario_run_info <- function(object, run) {
  stopifnot(is(object, "scenario"))
  id <- .parse_run_id(run, object)
  ry <- fp(.run_dir(object, id$variant, id$solve), "run.yml")
  if (!file.exists(ry)) {
    stop("No run record at '", ry, "'.\n  Available runs:\n",
         .run_list_hint(object))
  }
  yaml::read_yaml(ry)
}

#' @rdname scenario_runs
#' @export
drop_scenario_run <- function(object, run, force = FALSE) {
  stopifnot(is(object, "scenario"))
  # sealed outputs keep their runs (see ?seal_scenario)
  .scenario_seal_guard(object, "outputs")
  # a run still being written is not a run to remove
  .run_busy_guard(object, run, "Cannot drop this run", force = force)
  id <- .parse_run_id(run, object)
  run_dir <- .run_dir(object, id$variant, id$solve)
  if (!dir.exists(run_dir)) {
    stop("Run directory '", run_dir, "' does not exist.\n  Available runs:\n",
         .run_list_hint(object))
  }
  is_active <- identical(id$variant, .run_variant(object)) &&
    identical(id$solve, object@misc$run %||% "")
  if (is_active && !force) {
    msg <- paste0("Run '", .run_id(id$variant, id$solve),
                  "' is the scenario's active run. ")
    # The dangerous case, worth saying out loud: the file points at this
    # run's store, so dropping it leaves every read failing with "On-disk
    # data expected but not found". Promotion is what makes a run droppable.
    if (dir.exists(fp(run_dir, "modOut", "variables")) &&
        !.modout_is_promoted(fp(object@path, "modOut"))) {
      msg <- paste0(
        msg, "It holds the only copy of the scenario's solution: dropping it ",
        "would leave the scenario pointing at a store that is gone. ",
        "promote_solution(scen) copies it to <scenario>/modOut first, after ",
        "which the run is scratch. ")
    }
    stop(msg, "Use force = TRUE to drop it anyway.")
  }
  if (unlink(run_dir, recursive = TRUE, force = TRUE) != 0) {
    stop("Could not delete '", run_dir, "'")
  }
  .say("Dropped run '", .run_id(id$variant, id$solve), "'")
  invisible(run_dir)
}

.run_list_hint <- function(scen) {
  rd <- .run_dirs(scen)
  if (!nrow(rd)) return("    (none)")
  paste0("    ", mapply(.run_id, rd$variant, rd$solve), collapse = "\n")
}

# ---- own-problem variants (S5) ----------------------------------------------#
# An own-problem variant carries its own interpolated problem:
#   runs/<variant>/variant.yml    manifest (type, calendar, horizon, ...)
#   runs/<variant>/modInp/        its parameter store (written once, shared by
#                                 every solve of the variant)
#   runs/<variant>/variant.RData  swap data: the thinned modInp skeleton + the
#                                 settings snapshot
# The BASE problem gets the symmetric swap file <scen>/problem.RData at save
# time, so read_solution(run=) can switch the in-memory problem in both
# directions without re-loading the saved scenario.

# Drop settings@sourceCode blocks identical to the package templates (the
# save_scenario dedup, reused for swap snapshots). Returns the thinned
# settings + the dropped keys.
.settings_thin <- function(settings) {
  sc <- settings@sourceCode
  dropped <- character(0)
  if (length(sc)) {
    same <- vapply(names(sc),
                   function(k) identical(sc[[k]], .modelCode[[k]]),
                   logical(1))
    dropped <- names(sc)[same]
    if (length(dropped)) settings@sourceCode[dropped] <- NULL
  }
  list(settings = settings, dropped = dropped)
}

.settings_restore <- function(settings, dropped) {
  for (k in dropped) {
    if (is.null(settings@sourceCode[[k]])) {
      settings@sourceCode[[k]] <- .modelCode[[k]]
    }
  }
  settings
}

# Rebase a thinned modInp (parameter store paths) onto its store root.
# `<mi_root>/parameters/<name>` is the store convention; stores written by
# interpolate_model(ondisk = TRUE) before the `fmp()` path fix hold (some)
# tables flat at `<mi_root>/<name>` -- keep those readable by falling back to
# the flat location when the canonical one is absent.
.modinp_rebase <- function(mi, mi_root) {
  mi_root <- gsub("[\\/]+", "/", mi_root)
  if (length(get_ondisk_slots(mi))) mi@misc$path <- mi_root
  for (nm in names(mi@parameters)) {
    p <- mi@parameters[[nm]]
    if (isS4(p) && length(get_ondisk_slots(p))) {
      canonical <- fp(mi_root, "parameters", nm)
      p@misc$path <- if (!dir.exists(canonical) &&
                         dir.exists(fp(mi_root, nm))) {
        fp(mi_root, nm)
      } else {
        canonical
      }
      mi@parameters[[nm]] <- p
    }
  }
  mi
}

# The modInp store root of the ACTIVE problem: the variant's own store for an
# own-problem variant, the scenario-level store for the base problem.
.problem_modinp_root <- function(scen, root = scen@path) {
  v <- .run_variant(scen)
  if (nzchar(v)) fp(root, "runs", v, "modInp") else fp(root, "modInp")
}

# variant.yml, written by save_scenario() for an own-problem variant. Extra
# fields written by drivers (type, sequence, step, sample) are preserved.
# The `params:` block of a driver's variant.yml: the call arguments that say
# HOW the method was configured, as opposed to the flat keys, which say WHICH
# unit of work the variant is (step 2, sample s01, region R1_R2).
#
# NULLs are dropped: an argument that was not given and one recorded as null
# are different claims, and yaml writes the latter as an empty key.
.variant_params <- function(...) {
  p <- list(...)
  p <- p[!vapply(p, is.null, logical(1))]
  lapply(p, function(v) {
    if (is.factor(v)) as.character(v)
    else if (isS4(v)) tryCatch(v@name, error = function(e) NULL)
    else v
  })
}

# Which recorded parameters differ, formatted for the refusal below.
# all.equal() rather than identical(): a yaml round-trip turns 1L into 1, and
# refusing over that would make the guard useless.
.params_fmt <- function(v) {
  if (is.null(v) || !length(v)) return("<unset>")
  paste(format(unlist(v)), collapse = ",")
}

.params_diff <- function(old, new) {
  out <- character(0)
  for (k in union(names(old), names(new))) {
    same <- tryCatch(isTRUE(all.equal(old[[k]], new[[k]],
                                      check.attributes = FALSE)),
                     error = function(e) FALSE)
    if (!same) {
      out <- c(out, paste0(k, " (", .params_fmt(old[[k]]), " vs ",
                           .params_fmt(new[[k]]), ")"))
    }
  }
  out
}

# Refuse to write over a variant that a DIFFERENT configuration produced.
#
# Variant labels are unit-derived -- s01, R1_R2, s02-2030 -- so a second run of
# the same driver with another seed, grouping or window writes straight over
# the first sequence's variants, and nothing about the folder says so. The same
# method with the same `params:` is a legitimate redo and passes.
.variant_guard <- function(path, vlab, type, params, overwrite = FALSE) {
  if (isTRUE(overwrite)) return(invisible(TRUE))
  vy <- fp(path, "runs", vlab, "variant.yml")
  if (!file.exists(vy)) return(invisible(TRUE))
  mf <- tryCatch(yaml::read_yaml(vy), error = function(e) NULL)
  if (is.null(mf)) return(invisible(TRUE))
  otype <- as.character(mf$type %||% "")
  d <- .params_diff(mf$params %||% list(), params %||% list())
  if (identical(otype, as.character(type)) && !length(d)) {
    return(invisible(TRUE))
  }
  stop("Variant '", vlab, "' already exists in '", path, "'",
       if (nzchar(mf$sequence %||% "")) {
         paste0(", from sequence '", mf$sequence, "'")
       } else "",
       " (", if (nzchar(otype)) otype else "unknown type", ")",
       if (!identical(otype, as.character(type))) {
         paste0(" -- a different method than ", type)
       } else "",
       if (length(d)) {
         paste0(", with different settings: ",
                paste(utils::head(d, 4), collapse = "; "),
                if (length(d) > 4) ", ..." else "")
       } else "",
       ".
  Solving would replace that sequence's results. Give this run a ",
       "different `name = `, or overwrite = TRUE to replace it.",
       call. = FALSE)
}

.write_variant_manifest <- function(scen, vdir) {
  mf_path <- fp(vdir, "variant.yml")
  prev <- if (file.exists(mf_path)) {
    tryCatch(yaml::read_yaml(mf_path), error = function(e) NULL)
  } else {
    NULL
  }
  now <- .registry_now()
  mf <- list(
    layout = .SCENARIO_LAYOUT,
    class = "variant",
    name = .run_variant(scen),
    scenario = scen@name,
    type = prev$type %||% "custom",
    calendar = tryCatch(scen@settings@calendar@name, error = function(e) ""),
    horizon = tryCatch(scen@settings@horizon@name, error = function(e) ""),
    created = prev$created %||% now,
    updated = now,
    energyRt_version = as.character(utils::packageVersion("energyRt")),
    modinp = "own"
  )
  for (k in setdiff(names(prev), names(mf))) mf[[k]] <- prev[[k]]
  yaml::write_yaml(mf, mf_path)
  invisible(mf_path)
}

# Swap the in-memory problem (settings + modInp) to `variant` ("" = base).
# Variants read their runs/<v>/variant.RData cartridge; the BASE problem
# lives in scen.RData itself (its one home — problem.RData is retired; a
# legacy problem.RData is still honored as fallback). Errors when the
# target problem was never saved.
# The spatial sample belonging to the problem being switched to.
#
# Cartridges written before `spatial` was stored carry none, and the saved scenario's
# copy is the LAST unit of work's -- so falling back to it would restore one
# variant's regions onto another. `settings@region` is per-problem and was
# always correct, so a strict subset of the model's regions is reconstructed
# from it instead. `boundary_prices` cannot be recovered that way: the stubs it
# mints are part of the solved problem, so say so rather than rebuild a model
# that is quietly missing them.
.swap_spatial <- function(scen, vdata, variant) {
  if (!is.null(vdata$spatial)) return(vdata$spatial)
  r_p <- as.character(scen@settings@region %||% character(0))
  r_m <- tryCatch(as.character(get_region(scen@model)),
                  error = function(e) character(0))
  if (!length(r_p) || !length(r_m) ||
      !(all(r_p %in% r_m) && length(r_p) < length(r_m))) {
    return(NULL)
  }
  if (nzchar(variant)) {
    warning("Variant '", variant, "' of scenario '", scen@name, "' predates ",
            "the stored spatial sample; its regions were recovered from the ",
            "problem's own settings, but any boundary_prices stubs were not. ",
            "Re-save the variant to record them.", call. = FALSE)
  }
  list(regions = r_p, boundary_prices = NULL)
}

.variant_swap <- function(scen, variant) {
  if (identical(variant, .run_variant(scen))) return(scen)
  vdata <- NULL
  if (nzchar(variant)) {
    swap_file <- fp(scen@path, "runs", variant, "variant.RData")
    if (file.exists(swap_file)) {
      e <- new.env(parent = emptyenv())
      nm <- load(swap_file, envir = e)
      vdata <- get(nm[1], envir = e)
    }
  } else {
    scen_file <- .scen_file_find(scen@path)
    if (file.exists(scen_file)) {
      sh <- .scen_file_read(scen_file)
      # a LEGACY file saved while a variant was active (old semantics)
      # carries that variant's problem, not the base's — skip to the
      # problem.RData fallback in that case
      sh_variant <- sh@misc[["variant"]] %||% ""
      if (is(sh, "scenario") && !isFALSE(sh@misc$has_base) &&
          !nzchar(sh_variant) &&
          length(sh@modInp@parameters)) {
        vdata <- list(settings = sh@settings,
                      sourceCode_default =
                        sh@misc$sourceCode_default %||% character(0),
                      modInp = sh@modInp,
                      spatial = sh@misc$spatial)
      }
    }
    if (is.null(vdata)) {
      # pre-rework folders kept the base cartridge in problem.RData
      legacy <- fp(scen@path, "problem.RData")
      if (file.exists(legacy)) {
        e <- new.env(parent = emptyenv())
        nm <- load(legacy, envir = e)
        vdata <- get(nm[1], envir = e)
      }
    }
  }
  if (is.null(vdata)) {
    stop("The ", if (nzchar(variant)) paste0("variant '", variant, "'") else
           "base problem", " of scenario '", scen@name, "' has no saved ",
         "problem data.\n",
         "  Save the scenario while that problem is active ",
         "(save_scenario()), then switch.")
  }
  stopifnot(is.list(vdata), !is.null(vdata$modInp), !is.null(vdata$settings))
  # the stored settings may carry dataset refs (thinned geoscale) — a live
  # object never holds a stub
  # (a typical-day calendar of the earlier form stays as the stored
  # parameters were built from it)
  scen@settings <- .upgrade_calendars(.resolve_dataset_refs(
    .settings_restore(vdata$settings,
                      vdata$sourceCode_default %||% character(0)),
    verbose = FALSE), typical = FALSE)
  scen@misc$variant <- if (nzchar(variant)) variant else NULL
  # NULL clears the key, which is correct switching from a spatial sample back
  # to the full-territory base.
  scen@misc$spatial <- .swap_spatial(scen, vdata, variant)
  scen@modInp <- .upgrade_modInp(
    .modinp_rebase(vdata$modInp, .problem_modinp_root(scen)))
  r <- .resolve_param_refs(scen, ignore_errors = TRUE, verbose = FALSE)
  if (!isFALSE(r)) scen <- r
  scen
}

# Write the ACTIVE problem's cartridge — VARIANTS only (called by
# save_scenario after the modInp store is on disk; `mi` is the thinned
# modInp). The base problem needs no cartridge: scen.RData is its home.
.write_problem_swap <- function(scen, mi) {
  v <- .run_variant(scen)
  if (!nzchar(v)) return(invisible(NULL))
  thin <- .settings_thin(scen@settings)
  # save_scenario may already have thinned the sourceCode before this runs —
  # the swap must remember EVERY dropped block to restore on switch
  dropped <- union(thin$dropped,
                   scen@misc$sourceCode_default %||% character(0))
  # `spatial` describes the PROBLEM but lives in `@misc`, which the saved scenario owns,
  # and a driver saves the scenario once per unit of work -- so without it here the
  # folder keeps only the last variant's region set and a switch back re-cuts
  # the model with the wrong regions.
  vdata <- list(settings = thin$settings,
                sourceCode_default = dropped,
                modInp = mi,
                spatial = scen@misc$spatial)
  vdir <- fp(scen@path, "runs", v)
  dir.create(vdir, recursive = TRUE, showWarnings = FALSE)
  save(vdata, file = fp(vdir, "variant.RData"))
  .write_variant_manifest(scen, vdir)
  invisible(NULL)
}

# ---- scenario manifest (scenario.yml) + registry hook -----------------------#

# Written by save_scenario(). Minimal, stable field set. `default:` names the
# scenario's default run (a run id, user-changeable in the file); a save sets
# it to the active run. `model` is the manifest's model block:
# list(name, hash, source = "embedded"|"ref" [, path]), built by
# save_scenario().
.write_scenario_manifest <- function(scen, format, model = NULL,
                                     datasets = NULL, tables = NULL) {
  mf_path <- fp(scen@path, "scenario.yml")
  prev <- if (file.exists(mf_path)) {
    tryCatch(yaml::read_yaml(mf_path), error = function(e) NULL)
  } else {
    NULL
  }
  now <- .registry_now()
  active <- if (nzchar(scen@misc$run %||% "")) {
    .run_id(.run_variant(scen), scen@misc$run)
  } else {
    ""
  }
  mf <- list(
    layout = .SCENARIO_LAYOUT,
    class = "scenario",
    name = scen@name,
    created = prev$created %||% now,
    updated = now,
    energyRt_version = as.character(utils::packageVersion("energyRt")),
    format = format,
    calendar = tryCatch(scen@settings@calendar@name, error = function(e) ""),
    horizon = tryCatch(scen@settings@horizon@name, error = function(e) ""),
    default = if (nzchar(active)) active else prev$default %||% "",
    # where the scenario keeps its tables, for readers that do not load it
    ondisk = isTRUE(tryCatch(isOnDisk(scen), error = function(e) FALSE))
  )
  mf$model <- model %||% prev$model
  mf$datasets <- datasets %||% prev$datasets
  # hash and rows of each large table in the scenario's own store: what a
  # scenario built on this one is matched against
  mf$tables <- tables %||% prev$tables
  # a derived scenario names the base it was built on (interpolate_model(base =))
  b <- scen@misc$base
  mf$base <- if (is.null(b)) prev$base else list(
    name = b$name,
    # a base in a project next to this one is named by project and scenario
    project = .project_of_path(b$path %||% ""),
    path = if (nzchar(b$path %||% "")) .registry_rel_path(b$path) else "")
  # a marked base year: the year itself, the milestones it sent to history and
  # -- when a base-year solution was carried -- where that came from. `hash` is
  # over the carried ledger, so re-solving the base year to a different answer
  # makes this link detectably stale.
  baseyear <- scen@misc$base_year
  mf$base_year <- if (is.null(baseyear)) prev$base_year else list(
    year = as.integer(baseyear$year),
    history = as.integer(baseyear$history %||% integer(0)),
    scenario = as.character(baseyear$scenario %||% ""),
    project = as.character(baseyear$project %||% ""),
    run = as.character(baseyear$run %||% ""),
    hash = as.character(baseyear$hash %||% ""))
  # lifecycle state (seal/mark, R/save-objects.R) survives re-saves
  for (k in c("sealed", "sealed_at", "sealed_hash", "outputs_sealed",
              "marked_delete", "delete_importance", "marked_at")) {
    if (!is.null(prev[[k]])) mf[[k]] <- prev[[k]]
  }
  yaml::write_yaml(mf, mf_path)
  invisible(mf_path)
}

# A scenario with sealed inputs and open outputs: only the active run is
# written -- its solution store and, for an own-problem variant not stored
# yet, its problem -- and the manifest's default run. The saved scenario, the
# parameter store and the table hashes stay as they are.
.save_scenario_outputs <- function(object, format, verbose = TRUE) {
  run <- object@misc$run %||% ""
  if (!nzchar(run)) {
    stop("scenario '", object@name, "' has its inputs sealed (read-only): only a run can ",
         "be saved, and the object carries none. Solve it with solve_scenario().",
         call. = FALSE)
  }
  variant <- .run_variant(object)
  if (nzchar(variant) && !dir.exists(fp(object@path, "runs", variant, "modInp"))) {
    object@modInp <- obj2disk(object@modInp,
                              path = fp(object@path, "runs", variant, "modInp"),
                              format = format, verbose = verbose)
    .write_problem_swap(object, object@modInp)
  }
  mo <- object@modOut
  mo_path <- fp(.run_dir(object, variant, run), "modOut")
  norm <- function(x) gsub("[\\\\/]+", "/", x %||% "")
  stored <- !is.null(mo) && isOnDisk(mo) &&
    identical(norm(getObjPath(mo)), norm(mo_path))
  if (!is.null(mo) && !stored && length(mo@variables)) {
    object@modOut <- obj2disk(mo, path = mo_path, format = format, verbose = verbose)
  }
  .entry_manifest_update("scenario", object@path,
                         list(default = .run_id(variant, run),
                              updated = .registry_now()))
  if (isTRUE(verbose)) {
    cat("Scenario '", object@name, "': inputs sealed; run '",
        .run_id(variant, run), "' saved in '", .run_dir(object, variant, run),
        "'
", sep = "")
  }
  object
}

# The manifest's default run id, parsed; NULL when absent/empty.
.scenario_default_run <- function(scen) {
  mf_path <- fp(scen@path, "scenario.yml")
  if (!file.exists(mf_path)) return(NULL)
  mf <- tryCatch(yaml::read_yaml(mf_path), error = function(e) NULL)
  d <- mf$default %||% ""
  if (!nzchar(d)) return(NULL)
  tryCatch(.parse_run_id(d, scen), error = function(e) NULL)
}

# Add/refresh this scenario's registry rows (scenario + its recorded runs).
# Registry trouble must never fail a save: warn and continue.
.registry_record_scenario <- function(scen) {
  tryCatch({
    reg <- .registry_open()
    rel <- .registry_rel_path(scen@path)
    # The model identifies a scenario whose name repeats, so it has to be
    # recorded by the save and not only by a later refresh_registry() -- a
    # pass that has just written 48 same-named scenarios is exactly when it
    # is needed.
    #
    # Read back from the manifest that save_scenario() wrote moments earlier
    # (arrow.R:372) rather than rebuilt from the slots: that is the same source
    # refresh_registry() reads, so a saved row and a refreshed one cannot
    # disagree.
    mb <- tryCatch(yaml::read_yaml(fp(scen@path, "scenario.yml"))$model,
                   error = function(e) NULL)
    reg <- add_to_registry(reg, "scenario", scen@name, path = rel,
                        model = as.character(mb$name %||% "")[1],
                        model_hash = as.character(mb$hash %||% "")[1])
    rd <- .run_dirs(scen)
    for (i in which(rd$has_record)) {
      # plain solve label in `name`, the problem in `variant` — the
      # addressing id "<variant>/<solve>" is assembled by .run_id(), never
      # stored as a compound name
      reg <- add_to_registry(reg, "run", rd$solve[i],
                          path = fp(rel, "runs",
                                    .run_id(rd$variant[i], rd$solve[i])),
                          parent = scen@name, variant = rd$variant[i])
    }
    save_registry(reg)
  }, error = function(e) {
    warning("Could not update the project registry (",
            conditionMessage(e), ")", call. = FALSE)
  })
  invisible(NULL)
}


# ---------------------------------------------------------------------------
# (was R/import_solution.R, merged 2026-09-20)
# ---------------------------------------------------------------------------

# =============================================================================#
# import_solution.R -- choosing a solver attempt and making it stick.
#
# `read_solution()` populates `@modOut` and `save_scenario()` writes it; with
# neither called, a solved run leaves `output/` behind and no `modOut/`. With
# several attempts there is no table to choose from either: `run.yml`'s
# `objective` is computed from the IN-MEMORY solution at finish time
# (`.run_record_finish()`), so it is NA for exactly the runs that were never
# imported.
#
# It is recoverable without importing anything: `output/log.csv` carries the
# solution status, and the objective is one small `output/vObjective.<ext>`
# file whose extension comes from that run's own `solver.csv`. Peeking is what
# makes an informed choice possible -- nothing here ranks or auto-selects.
#
# Nothing in this file writes to `output/`.
# =============================================================================#

#' @include read.R
NULL

# Status and objective of one run, read from its `output/` without importing.
# Never errors: a corrupt or half-written dump degrades the row to NA.
.peek_run_solution <- function(run_dir) {
  out <- list(solver_status = NA_character_, objective = NA_real_,
              has_output = FALSE, output_mb = 0)
  solver_dir <- tryCatch(.run_solver_dir(run_dir), error = function(e) NULL)
  if (is.null(solver_dir)) return(out)
  odir <- .art_output_dir(solver_dir, run_dir)
  if (!dir.exists(odir)) return(out)
  out$has_output <- TRUE
  out$output_mb <- round(dir_size(odir, missing = "zero") / 1024^2, 3)

  # solution status: `log.csv` records it as a numeric code, 1 == optimal --
  # the same reading `read_solution()` makes when it sets `@stage`, through the
  # one parser in R/run_state.R.
  v <- .run_log_status(run_dir)$status
  out$solver_status <- if (all(is.na(v))) {
    "no status"
  } else if (identical(as.character(v[1]), "1")) {
    "optimal"
  } else {
    paste0("not optimal (", v[1], ")")
  }

  # objective: one tiny file, whose extension follows the run's own
  # import_format -- not the scenario's, which may differ or be empty.
  imf <- tolower(tryCatch({
    m <- .read_solver_meta(solver_dir)
    x <- m$value[m$name == "import_format"]
    if (length(x)) as.character(x[1]) else ""
  }, error = function(e) ""))
  ext <- if (imf == "parquet") ".parquet" else
    if (imf %in% c("feather", "ipc", "arrow")) ".arrow" else ".csv"
  f <- fp(odir, paste0("vObjective", ext))
  if (file.exists(f)) {
    d <- tryCatch(
      if (identical(ext, ".csv")) {
        utils::read.csv(f, stringsAsFactors = FALSE)
      } else {
        as.data.frame(.read_exchange_table(f))
      }, error = function(e) NULL)
    if (!is.null(d) && nrow(d)) {
      col <- if ("value" %in% names(d)) "value" else names(d)[ncol(d)]
      out$objective <- suppressWarnings(as.numeric(d[[col]][1]))
    }
  }
  out
}

#' What solutions does this scenario have, and which is worth importing?
#'
#' @description
#' One row per run, joining what the run record holds with what can be read
#' back from a run's raw `output/` without importing it. Read-only: it writes
#' nothing, not even the objectives it recovers.
#'
#' @details
#' `run.yml`'s `objective` is computed from the in-memory solution when the
#' solve finishes, so it is `NA` for any run whose solution was never imported
#' — which is exactly the set you need to compare after several attempts.
#' This recovers it per run from the single `vObjective` file in `output/`,
#' and `objective_src` says which reading you are looking at: `"record"` from
#' `run.yml`, `"output"` peeked from the dump, `NA` when neither is available.
#'
#' `solver_status` likewise comes from the run's `output/log.csv` and is the
#' solver's own verdict, independent of `status`, which is what the driver
#' recorded. The two disagree exactly when a solve finished but was never read
#' back.
#'
#' Nothing here ranks the runs or picks one. Objectives are comparable only
#' within one problem: a `"<variant>/<solve>"` run solves a *different* problem
#' (its own `modInp`), so compare within a `variant`, not across.
#'
#' @param object a scenario object.
#' @param peek logical; `FALSE` skips reading `output/` and leaves
#'   `solver_status` / peeked objectives as `NA`. Faster on a scenario with
#'   many large runs.
#'
#' @return a tibble: `run`, `variant`, `solve`, `status`, `solver_status`,
#'   `objective`, `objective_src`, `solver_name`, `lang`, `solver`,
#'   `duration_sec`, `imported`, `has_output`, `output_mb`, `active`.
#' @seealso [import_solution()], [scenario_runs()], [scenario_artifacts()]
#' @examples
#' \dontrun{
#' scenario_solutions(scen)                      # what is there
#' import_solution(scen, "julia_highs_barrier")  # make one of them stick
#' }
#' @export
scenario_solutions <- function(object, peek = TRUE) {
  stopifnot(is(object, "scenario"))
  empty <- tibble(
    run = character(0), variant = character(0), solve = character(0),
    status = character(0), solver_status = character(0),
    objective = numeric(0), objective_src = character(0),
    solver_name = character(0), lang = character(0), solver = character(0),
    duration_sec = numeric(0), imported = logical(0), has_output = logical(0),
    output_mb = numeric(0), active = logical(0))

  rd <- .run_dirs(object)
  if (!nrow(rd)) return(empty)
  act_v <- .run_variant(object)
  act_s <- object@misc$run %||% ""

  rows <- lapply(seq_len(nrow(rd)), function(i) {
    dir <- rd$dir[i]
    rec <- if (isTRUE(rd$has_record[i])) {
      tryCatch(yaml::read_yaml(fp(dir, "run.yml")), error = function(e) NULL)
    } else {
      NULL
    }
    pk <- if (isTRUE(peek)) .peek_run_solution(dir) else
      list(solver_status = NA_character_, objective = NA_real_,
           has_output = dir.exists(.art_output_dir(.run_solver_dir(dir), dir)),
           output_mb = NA_real_)

    obj <- suppressWarnings(as.numeric(rec$objective %||% NA_real_))
    src <- if (!is.na(obj)) "record" else if (!is.na(pk$objective)) "output" else
      NA_character_
    if (is.na(obj)) obj <- pk$objective

    tibble(
      run = .run_id(rd$variant[i], rd$solve[i]),
      variant = rd$variant[i], solve = rd$solve[i],
      status = if (isTRUE(rd$has_record[i])) {
        .get_run_state(rec, has_solution = .run_has_solution(rec, dir),
                       run_dir = dir)
      } else {
        "no-record"
      },
      solver_status = pk$solver_status,
      objective = obj, objective_src = src,
      solver_name = as.character(rec$solver_name %||% NA_character_),
      lang = as.character(rec$lang %||% NA_character_),
      solver = as.character(rec$solver %||% NA_character_),
      duration_sec = suppressWarnings(as.numeric(rec$duration_sec %||% NA_real_)),
      imported = dir.exists(fp(dir, "modOut", "variables")),
      has_output = pk$has_output,
      output_mb = pk$output_mb,
      active = identical(rd$variant[i], act_v) &&
        identical(rd$solve[i], act_s))
  })
  bind_rows(c(list(empty), rows))
}

# The run's own solver identity, from the `solver.csv` it was solved with.
# `cmdline` is deliberately excluded: it is an absolute, machine-local path
# that every backend regenerates when empty, and `strip_user_info()` clears it
# on purpose. Restoring it would put a username back into a saved object.
.solver_identity <- function(solver_dir) {
  m <- tryCatch(.read_solver_meta(solver_dir), error = function(e) NULL)
  if (is.null(m) || !all(c("name", "value") %in% names(m))) return(NULL)
  # `backend` is part of the identity: it is what `.call_solver()` dispatches
  # on, so a run restored without it falls through to the local
  # `system(cmdline)` path -- with an empty `cmdline` for the matrix routes.
  keep <- c("name", "lang", "solver", "method", "backend", "import_format",
            "export_format")
  out <- list()
  for (k in keep) {
    v <- m$value[m$name == k]
    if (length(v) && nzchar(as.character(v[1]))) out[[k]] <- as.character(v[1])
  }
  if (!length(out)) NULL else out
}

#' Import a run's solution and make it stick
#'
#' @description
#' Reads the solution of one run into `modOut` and saves it, so the scenario
#' keeps it after the session ends. This is the step between a finished solve
#' and a scenario that still has its results tomorrow: `solve_scenario()` never
#' saves, and `read_solution()` alone leaves the solution in memory.
#'
#' @details
#' Pick the run with [scenario_solutions()], which shows each attempt's status,
#' objective, solver and backend. Nothing is chosen for you.
#'
#' The solver's `output/` is left alone. Importing makes it *removable* — it is
#' no longer the only copy — but removing it is [drop_solver_outputs()]'s job,
#' and `cleanup = FALSE` here means this function never does it.
#'
#' **Why this is a verb rather than two calls.** When `read_solution()` cannot
#' read `output/variable_list.csv` it returns the scenario *unchanged*,
#' discarding the run switch. Saving that would write an empty `modOut/`, which
#' flips the run to "imported" and would let the solution's only copy be
#' cleaned up. This refuses to save a read that produced no variables.
#'
#' @param object a scenario object.
#' @param run character, the run to import (`"<solve>"` or
#'   `"<variant>/<solve>"`).
#' @param ... passed to [read_solution()].
#' @param restore_solver logical; take the run's solver identity (name, lang,
#'   solver, method, formats) from its `solver.csv`. Never the command line.
#' @param save logical; write the result with [save_scenario()]. `FALSE`
#'   returns the scenario with the solution in memory only — which is the
#'   situation this function exists to end, so it is on by default.
#' @param promote logical; after importing, make this the scenario's own
#'   solution with [promote_solution()] — copied to `<scenario>/modOut/` with
#'   its provenance, after which the run tree is scratch. Off by default,
#'   since which attempt is final is a choice.
#' @param cleanup logical; remove the run's regenerable solver files
#'   afterwards. Off by default.
#' @param verbose logical.
#'
#' @return the scenario, invisibly, with `modOut` populated and `run` active.
#' @seealso [scenario_solutions()], [read_solution()], [drop_solver_outputs()]
#' @export
#' @examples
#' \dontrun{
#' open_project("~/projects/mymodel")
#' scen <- getScenario("REF")
#'
#' # read a solve that ran elsewhere (a cluster or cloud run) back in
#' scenario_runs(scen)
#' scen <- import_solution(scen, run = "glpk")
#'
#' # `promote = TRUE` makes it the scenario's active solution
#' scen <- import_solution(scen, run = "highs", promote = TRUE)
#' }
import_solution <- function(object, run, ..., restore_solver = TRUE,
                            save = TRUE, promote = FALSE, cleanup = FALSE,
                            verbose = isVerbose()) {
  .en_deprecate_once("import_solution", paste0(
    "`import_solution()` is deprecated: use ",
    "`read_solution(object, run =, save = TRUE)`, which reads an external ",
    "directory too (`solver.dir =`). The old name will be removed before 1.0."))
  stopifnot(is(object, "scenario"))
  # kept here rather than left to read_solution(): naming the available runs is
  # the more useful message when the caller simply forgot the argument
  if (missing(run) || !length(run) || !nzchar(run[1])) {
    stop("`run` is required: name the run to import.
  Available runs:
",
         .run_list_hint(object), call. = FALSE)
  }
  read_solution(object, run = as.character(run[1]),
                save = save, restore_solver = restore_solver,
                promote = promote, cleanup = cleanup,
                verbose = verbose, ...)
}


# ---------------------------------------------------------------------------
# (was R/promote_solution.R, merged 2026-09-20)
# ---------------------------------------------------------------------------

# =============================================================================#
# promote_solution.R -- the scenario's chosen solution, stored beside modInp.
#
# A solution lives in the run that produced it,
# `runs/[<variant>/]<solve>/modOut/`, and the saved scenario's `@modOut` points there.
# Deleting `runs/` therefore BRICKS the scenario: the paths survive the rebase
# and every read fails with "On-disk data expected but not found".
#
# Promoting copies the chosen run's store to `<scenario>/modOut/`, a sibling of
# `modInp/`, and clears the active run so the rebase resolves there. After
# that the run tree is scratch and can be dropped.
#
# `modOut.yml` travels with the store because `run.yml` is the ONLY home of the
# solve's provenance -- solver, timings, host, the version that produced it --
# and dies with the run folder. It is written LAST, so its presence is also
# what distinguishes a complete store from a half-written one.
# =============================================================================#

#' @include read.R
NULL

.MODOUT_MANIFEST <- "modOut.yml"

.modout_manifest_path <- function(store_dir) fp(store_dir, .MODOUT_MANIFEST)

.modout_manifest_read <- function(store_dir) {
  f <- .modout_manifest_path(store_dir)
  if (!file.exists(f)) return(NULL)
  tryCatch(yaml::read_yaml(f), error = function(e) NULL)
}

# A promoted store is one carrying the manifest. That is the discriminator
# `upgrade_scenario_layout()` needs: a top-level `modOut/` WITHOUT it is the
# layout-2 artifact the upgrader migrates into a run, and one WITH it is a
# deliberate promotion that must be left alone.
.modout_is_promoted <- function(store_dir) {
  !is.null(.modout_manifest_read(store_dir))
}

# Written last, once the payload is in place.
.modout_manifest_write <- function(store_dir, run_id = "", rec = NULL,
                                   stage = "solved", objective = NA_real_,
                                   format = get_storage_format()) {
  vdir <- fp(store_dir, "variables")
  nms <- if (dir.exists(vdir)) {
    sort(basename(list.dirs(vdir, recursive = FALSE)))
  } else {
    character(0)
  }
  mf <- list(
    class = "modOut",
    format = format,
    from_run = as.character(run_id %||% ""),
    promoted = .registry_now(),
    stage = as.character(stage %||% ""),
    objective = if (is.na(objective)) NULL else as.numeric(objective),
    variables = as.list(nms),
    energyRt_version = as.character(utils::packageVersion("energyRt"))
  )
  # Provenance of the SOLVE, copied from the run record before it can be
  # deleted. Row counts are deliberately not recorded: reading every variable
  # to count them would cost as much as the promotion itself, and the
  # manifest-written-last rule already carries completeness.
  if (!is.null(rec)) {
    mf$solver <- list(name = rec$solver_name %||% "", lang = rec$lang %||% "",
                      solver = rec$solver %||% "")
    mf$solved <- list(
      started = rec$started %||% "", finished = rec$finished %||% "",
      duration_sec = rec$duration_sec %||% "",
      mem_mb = rec$mem_mb %||% "", peak_mb = rec$peak_mb %||% "")
    mf$solved_with_version <- rec$energyRt_version %||% ""
    mf$hostname <- rec$hostname %||% ""
    mf$user <- rec$user %||% ""
  }
  mf <- mf[!vapply(mf, is.null, logical(1))]
  yaml::write_yaml(mf, .modout_manifest_path(store_dir))
  invisible(mf)
}

# Move a staged store into place. The previous one is set aside first and
# removed only once the new one has landed, so an interrupted swap leaves one
# of the two, never neither.
.store_swap_in <- function(staging, final) {
  prev <- paste0(final, ".prev")
  unlink(prev, recursive = TRUE, force = TRUE)
  if (dir.exists(final) && !file.rename(final, prev)) {
    stop("Could not replace the store at '", final,
         "': something is holding the folder open. The new one is staged at '",
         staging, "'.", call. = FALSE)
  }
  if (!file.rename(staging, final)) {
    if (dir.exists(prev)) file.rename(prev, final)
    stop("Could not move the staged store into '", final, "'.", call. = FALSE)
  }
  unlink(prev, recursive = TRUE, force = TRUE)
  invisible(TRUE)
}

#' Make a run's solution the scenario's own
#'
#' @description
#' Copies an imported run's solution to `<scenario>/modOut/`, beside `modInp/`,
#' and clears the active run so the scenario reads from there. After this the
#' `runs/` tree is scratch: it can be dropped without losing the solution.
#'
#' @details
#' Until a solution is promoted it lives only inside the run that produced it,
#' and deleting that run leaves the scenario pointing at a store that is no
#' longer there — every read then fails. Promotion is what makes the run tree
#' disposable.
#'
#' The solve's provenance travels with the store in `modOut.yml` — solver,
#' objective, stage and timings — because `run.yml` is its only other home and
#' goes with the run folder. The manifest is written last, so its presence
#' also marks the store as complete.
#'
#' Runs are untouched: promoting copies, it does not move. Use
#' [drop_scenario_run()] or [drop_solver_outputs()] afterwards to reclaim the
#' space, and [scenario_solutions()] to choose which run to promote.
#'
#' @section Variants cannot be promoted:
#' An own-problem variant carries its own `modInp`, settings and manifest
#' inside `runs/<variant>/`. Its results belong to a different problem from
#' the scenario's, so lifting only the solution would pair variant results
#' with base-problem parameters. Promote a base-problem run, or keep the
#' variant's run folder.
#'
#' @param object a scenario object.
#' @param run character, the run to promote (`"<solve>"`). `NULL` (default)
#'   takes the scenario's active run.
#' @param save logical; write the saved scenario afterwards, so a reload
#'   resolves to the promoted store. On by default — without it the store
#'   exists and nothing points at it.
#' @param verbose logical.
#'
#' @return the scenario, invisibly, reading from `<scenario>/modOut/`.
#' @seealso [import_solution()], [scenario_solutions()], [drop_scenario_run()]
#' @examples
#' \dontrun{
#' scen <- import_solution(scen, "glpk", promote = TRUE)
#' drop_scenario_run(scen, "glpk", force = TRUE)   # the run is now scratch
#' }
#' @export
promote_solution <- function(object, run = NULL, save = TRUE, verbose = isVerbose()) {
  stopifnot(is(object, "scenario"))
  # `@misc$run` is the SOLVE label only; the variant lives beside it, so
  # defaulting from the active run has to rejoin the two or a variant-active
  # scenario resolves to a base run that does not exist.
  run <- as.character(
    run %||% .run_id(.run_variant(object), object@misc$run %||% ""))
  if (!nzchar(run)) {
    stop("No run to promote: the scenario has no active run and none was ",
         "named.\n  scenario_solutions() lists what it has.", call. = FALSE)
  }
  id <- .parse_run_id(run, object)
  if (nzchar(id$variant %||% "")) {
    stop("Run '", run, "' belongs to variant '", id$variant,
         "', an own problem: its modInp, settings and manifest live in ",
         "runs/", id$variant, "/, and its results are not comparable with ",
         "the scenario's own problem.\n  Promote a base-problem run, or keep ",
         "that variant's run folder.", call. = FALSE)
  }
  run_dir <- tryCatch(.run_dir(object, "", id$solve), error = function(e) NULL)
  if (is.null(run_dir) || !dir.exists(run_dir)) {
    stop("No run '", run, "' in scenario '", object@name, "'.\n",
         "  Available runs:\n", .run_list_hint(object), call. = FALSE)
  }
  src <- fp(run_dir, "modOut")
  if (!dir.exists(fp(src, "variables"))) {
    stop("Run '", run, "' has no imported solution to promote.\n",
         "  read_solution(scen, \"", run, "\", save = TRUE) reads it from ",
         "the solver's output/ first.", call. = FALSE)
  }

  final <- fp(object@path, "modOut")
  staging <- paste0(final, ".incoming")
  unlink(staging, recursive = TRUE, force = TRUE)
  on.exit(unlink(staging, recursive = TRUE, force = TRUE), add = TRUE)
  .sui_copy_tree(src, staging)
  # a stale manifest copied from the source would claim the wrong provenance
  unlink(.modout_manifest_path(staging), force = TRUE)

  rec <- tryCatch(yaml::read_yaml(fp(run_dir, "run.yml")),
                  error = function(e) NULL)
  obj <- tryCatch(as.numeric(rec$objective %||% NA_real_),
                  error = function(e) NA_real_)
  .modout_manifest_write(staging, run_id = run, rec = rec,
                         stage = rec$stage %||% "solved", objective = obj)
  .store_swap_in(staging, final)

  # Point the object at the promoted store and clear the active run, which is
  # what makes the load-time rebase resolve to `<scenario>/modOut`.
  mo <- .modout_from_store(
    final,
    sets = tryCatch(object@modOut@sets, error = function(e) list()),
    stage = rec$stage %||% "solved")
  if (!is.null(mo)) object@modOut <- mo
  object@misc$run <- ""
  object@misc$variant <- NULL

  if (isTRUE(save)) object <- save_scenario(object, verbose = FALSE)
  if (isTRUE(verbose)) {
    .say("Promoted run '", run, "' to '", final, "'. The runs/ tree is now ",
            "scratch: drop_scenario_run() or drop_solver_outputs() reclaim it.")
  }
  invisible(object)
}


# ---------------------------------------------------------------------------
# (was R/paths_rebase.R, merged 2026-09-20)
# ---------------------------------------------------------------------------

# =============================================================================#
# paths_rebase.R — path rebasing on load + the layout upgrade tool
# (storage layout 3, stage S4b).
#
# Saved objects record where their parquet stores were AT SAVE TIME, relative
# to the then-working directory. Instead of trusting those strings,
# load_scenario() rebuilds every stored path deterministically from the
# folder actually being loaded — so a moved or renamed scenario folder, or a
# different getwd(), just works.
# =============================================================================#

# Rebuild every stored path of a loaded scenario from `root` (the directory
# the scenario was loaded from). Layout-aware: the solution store lives under
# the active run (layout 3) or at the top level (layout 2 / pre-run saves).
.scenario_rebase_paths <- function(scen, root) {
  root <- gsub("[\\/]+", "/", root)
  old_root <- gsub("[\\/]+", "/", scen@path %||% "")
  scen@path <- root

  # modInp + each parameter (an own-problem variant's store lives under its
  # variant dir, the base problem's at the scenario level)
  scen@modInp <- .modinp_rebase(scen@modInp, .problem_modinp_root(scen, root))

  # modOut + each variable (NULL until the first solve)
  if (isS4(scen@modOut)) {
    mo_root <- if (nzchar(scen@misc$run %||% "")) {
      fp(.run_dir(scen, .run_variant(scen), scen@misc$run), "modOut")
    } else {
      fp(root, "modOut")
    }
    if (length(get_ondisk_slots(scen@modOut))) {
      scen@modOut@misc$path <- mo_root
    }
    for (nm in names(scen@modOut@variables)) {
      v <- scen@modOut@variables[[nm]]
      if (isS4(v) && length(get_ondisk_slots(v))) {
        v@misc$path <- fp(mo_root, "variables", nm)
        scen@modOut@variables[[nm]] <- v
      }
    }
    du <- .mo_duals(scen@modOut)
    if (length(du$variables) + length(du$constraints)) {
      for (k in .DUAL_KINDS) {
        for (nm in names(du[[k]])) {
          v <- du[[k]][[nm]]
          if (isS4(v) && length(get_ondisk_slots(v))) {
            v@misc$path <- fp(mo_root, "duals", k, nm)
            du[[k]][[nm]] <- v
          }
        }
      }
      scen@modOut@duals <- du
    }
  }

  # embedded model (a model-store reference is resolved by load_scenario and
  # rebased by load_model)
  if (is.null(scen@model@misc$model_ref)) {
    scen@model <- .model_rebase(scen@model, fp(root, "model"))
  }

  # legacy external/working dirs recorded inside the old scenario folder
  # (layout-2 `script/<solver>` or an old misc$tmp.dir): re-prefix when they
  # pointed inside the folder that moved; leave truly external dirs alone
  for (key in c("solver.dir", "tmp.dir")) {
    d <- scen@misc[[key]]
    if (is.character(d) && length(d) == 1L && nzchar(d) &&
        nzchar(old_root) && !identical(old_root, root)) {
      d <- gsub("[\\/]+", "/", d)
      if (startsWith(d, paste0(old_root, "/"))) {
        scen@misc[[key]] <- fp(root, substring(d, nchar(old_root) + 2L))
      }
    }
  }
  scen
}

#' Upgrade a scenario folder to the current on-disk layout
#'
#' @description
#' Migrates a scenario directory in place to layout 3 with the current run
#' structure. Idempotent — running it on an up-to-date folder changes
#' nothing. It handles, in one pass:
#'
#' * layout 2: each `script/<solver>/` directory (recognized by its `solver`
#'   csv) becomes `runs/<solver>/solver/` with a backfilled `run.yml`
#'   (`status: "legacy"`, solver identity from the csv, timestamps from file
#'   modification times); the top-level `modOut/` store moves under the
#'   active run. Transient timestamp directories are left where they are.
#' * interim layout 3 (early builds): the `runs/default/<solve>/` wrapper is
#'   flattened to `runs/<solve>/`, and each run's `script/` working dir is
#'   renamed to `solver/`.
#'
#' The scenario object is re-saved with rebased paths, `scenario.yml` (with
#' its `default:` run) and the `layout` marker are written, and the project
#' registry is updated.
#'
#' @param path character, the scenario directory.
#' @param verbose logical.
#' @return the upgraded scenario object, invisibly.
#' @export
#' @examples
#' \dontrun{
#' # migrate a scenario folder written by an older energyRt to the current
#' # runs/<variant>/<solve>/ layout
#' upgrade_scenario_layout("scenarios/REF-TOPIA-s4_h24-BY2025_50_by10")
#' }
upgrade_scenario_layout <- function(path, verbose = isVerbose()) {
  path <- gsub("[\\/]+", "/", path)
  if (!dir.exists(path) || !file.exists(.scen_file_find(path))) {
    stop("'", path, "' is not a saved scenario directory")
  }
  say <- function(...) if (verbose) message(...)

  scen <- load_scenario(path, env = NULL, verbose = FALSE)

  .mv <- function(from, to) {
    # rename with a copy fallback (cross-volume moves)
    dir.create(dirname(to), recursive = TRUE, showWarnings = FALSE)
    if (suppressWarnings(file.rename(from, to))) return(invisible(TRUE))
    dir.create(to, recursive = TRUE, showWarnings = FALSE)
    ff <- list.files(from, recursive = TRUE, all.files = TRUE,
                     full.names = FALSE, include.dirs = TRUE)
    for (f in ff) {
      src <- fp(from, f)
      dst <- fp(to, f)
      if (dir.exists(src)) {
        dir.create(dst, recursive = TRUE, showWarnings = FALSE)
      } else {
        dir.create(dirname(dst), recursive = TRUE, showWarnings = FALSE)
        file.copy(src, dst, overwrite = TRUE, copy.date = TRUE)
      }
    }
    unlink(from, recursive = TRUE, force = TRUE)
    invisible(TRUE)
  }

  # -- interim layout 3: flatten runs/default/<solve>/ -> runs/<solve>/ ------
  interim_root <- fp(path, "runs", "default")
  if (dir.exists(interim_root) &&
      !file.exists(fp(interim_root, "run.yml")) &&
      !file.exists(fp(interim_root, "variant.yml"))) {
    for (sd in list.dirs(interim_root, recursive = FALSE)) {
      target <- fp(path, "runs", basename(sd))
      if (dir.exists(target)) {
        say("Keeping '", basename(sd), "' under runs/default/ (a run of ",
            "that name already exists at the base level)")
        next
      }
      say("Flattening runs/default/", basename(sd), " -> runs/",
          basename(sd))
      .mv(sd, target)
      # fix the record's variant field
      ry <- fp(target, "run.yml")
      if (file.exists(ry)) {
        rec <- tryCatch(yaml::read_yaml(ry), error = function(e) NULL)
        if (!is.null(rec)) {
          rec$variant <- ""
          yaml::write_yaml(rec, ry)
        }
      }
    }
    if (length(list.files(interim_root)) == 0) unlink(interim_root,
                                                      recursive = TRUE)
    if (identical(scen@misc$variant, "default")) scen@misc$variant <- ""
  }

  # -- rename each run's script/ working dir to solver/ ----------------------
  rd <- .run_dirs(scen)
  for (i in seq_len(nrow(rd))) {
    old_sd <- fp(rd$dir[i], "script")
    new_sd <- fp(rd$dir[i], "solver")
    if (dir.exists(old_sd) && !dir.exists(new_sd)) {
      say("Renaming ", .run_id(rd$variant[i], rd$solve[i]),
          "/script -> solver")
      .mv(old_sd, new_sd)
    }
  }

  # -- layout 2: script/<solver>/ -> runs/<solver>/solver/ + run.yml ---------
  legacy_root <- fp(path, "script")
  migrated_active <- NULL
  if (dir.exists(legacy_root)) {
    old_active <- gsub("[\\/]+", "/",
                       scen@misc$solver.dir %||% scen@misc$tmp.dir %||% "")
    for (sd in list.dirs(legacy_root, recursive = FALSE)) {
      # The solve's metadata marks a real run directory. It is `solver.csv`
      # since the run folder was flattened and `solver` before that, so both
      # names identify one -- a folder written either side of the change still
      # migrates.
      sf <- .solver_meta_path(sd)
      if (is.na(sf)) next # transient/unknown dir: leave in place
      lbl <- basename(sd)
      run_dir <- .run_dir(scen, "", lbl)
      if (file.exists(fp(run_dir, "run.yml"))) next # already migrated
      say("Migrating script/", lbl, " -> runs/", lbl, "/solver")
      .mv(sd, fp(run_dir, "solver"))
      sv <- tryCatch(utils::read.csv(.solver_meta_path(fp(run_dir, "solver")),
                                     stringsAsFactors = FALSE),
                     error = function(e) NULL)
      getv <- function(k) {
        if (is.null(sv)) return("")
        v <- sv$value[sv$name == k]
        if (length(v)) v[1] else ""
      }
      out_log <- fp(run_dir, "solver", "output", "log.csv")
      mt <- file.info(fp(run_dir, "solver"))$mtime
      rec <- list(
        label = lbl, variant = "", scenario = scen@name,
        solver_name = getv("name"), lang = getv("lang"),
        solver = getv("solver"), cmdline = getv("cmdline"),
        started = format(mt, "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
        status = if (file.exists(out_log)) "legacy" else "legacy-unsolved",
        modinp = "shared",
        energyRt_version = as.character(utils::packageVersion("energyRt"))
      )
      yaml::write_yaml(rec, fp(run_dir, "run.yml"))
      if (identical(gsub("[\\/]+", "/", fp(path, "script", lbl)),
                    old_active) || is.null(migrated_active)) {
        migrated_active <- lbl
      }
    }
    if (length(list.files(legacy_root)) == 0) unlink(legacy_root,
                                                     recursive = TRUE)
  }

  # -- top-level modOut/ moves under the active run --------------------------
  #
  # Unless it is a PROMOTED store. `promote_solution()` writes the scenario's
  # chosen solution here deliberately and clears the active run, which is the
  # same shape a layout-2 scenario has -- `modOut.yml` is what tells them
  # apart. Migrating a promoted store into a run would silently undo the
  # promotion and make runs/ load-bearing again.
  top_modout <- fp(path, "modOut")
  if (.modout_is_promoted(top_modout)) {
    say("Keeping the promoted modOut/ (modOut.yml present)")
  } else
  if (is.null(scen@misc$run %||% NULL) || !nzchar(scen@misc$run %||% "")) {
    if (!is.null(migrated_active)) {
      scen@misc$variant <- ""
      scen@misc$run <- migrated_active
      scen@misc$tmp.dir <- NULL
      scen@misc$solver.dir <- NULL
    }
  }
  if (dir.exists(top_modout) && nzchar(scen@misc$run %||% "") &&
      !.modout_is_promoted(top_modout)) {
    target <- fp(.run_dir(scen, .run_variant(scen), scen@misc$run), "modOut")
    if (!dir.exists(target)) {
      say("Moving modOut/ under runs/",
          .run_id(.run_variant(scen), scen@misc$run))
      .mv(top_modout, target)
    }
  }

  # -- finalize: rebase paths, then re-save it through save_scenario()
  # (which re-applies the sourceCode dedup and model-ref logic that loading
  # undid, and writes layout marker + manifest + registry rows)
  scen <- .scenario_rebase_paths(scen, path)
  scen <- suppressMessages(save_scenario(scen, path = path, verbose = FALSE))

  # -- fold a legacy problem.RData into the scenario file (its one home now)
  legacy <- fp(path, "problem.RData")
  if (file.exists(legacy)) {
    say("Folding problem.RData into ", basename(.scen_file_path(path)))
    e <- new.env(parent = emptyenv())
    vdata <- get(load(legacy, envir = e)[1], envir = e)
    sh <- .scen_file_read(.scen_file_find(path))
    sh@settings <- vdata$settings
    sh@misc$sourceCode_default <- vdata$sourceCode_default %||% character(0)
    sh@modInp <- vdata$modInp
    sh@misc$variant <- NULL
    sh@misc$run <- NULL
    sh@misc$has_base <- TRUE
    saveRDS(sh, .scen_file_path(path))
    unlink(legacy)
  }

  # -- scen.RData -> scen.rds. Read until 0.95, rewritten on first upgrade.
  old_file <- .scen_file_legacy(path)
  if (file.exists(old_file)) {
    obj <- .scen_file_read(old_file)
    if (!is.null(obj)) {
      saveRDS(obj, .scen_file_path(path))
      unlink(old_file)
      say("scen.RData -> ", basename(.scen_file_path(path)))
    }
  }

  say("Scenario '", scen@name, "' upgraded to layout ", .SCENARIO_LAYOUT)
  invisible(scen)
}


# ---------------------------------------------------------------------------
# (was R/store_deps.R, merged 2026-09-20)
# ---------------------------------------------------------------------------

# =============================================================================#
# store_deps.R — the reference graph over the four stores.
#
# `save_scenario(embed_model = NULL)` stores the model and records
# `{name, hash, source}` rather than embedding a copy, so referencing is the
# normal state and removing a store entry can break entries that point at it.
# The edges are already written by the save paths; this reads them back the
# other way round (`prepare_for_sharing()` reads the same fields outbound).
#
#   scenario.yml     model:        {name, hash, source}
#                    datasets:     [{name, hash, source}, ...]
#   model.yml        repositories: [...]
#                    datasets:     [...]
#   repository.yml   datasets:     [...]
#
# Read from MANIFESTS, not the registry: the registry is a derived index that
# can be stale, and refreshing it writes. A delete guard cannot depend on that.
#
# `source == "embedded"` carries its own copy and is never a dependency — that
# distinction is the whole point of the guard.
# =============================================================================#

.dep_cols <- function() {
  tibble(type = character(0), name = character(0), path = character(0),
         via = character(0), target = character(0), hash = character(0))
}

# Outgoing references of one manifest, as list(via, target, hash) entries.
.dep_edges <- function(type, mf) {
  out <- list()
  add <- function(via, e) {
    if (!is.list(e) || !identical(as.character(e$source %||% ""), "ref")) {
      return(invisible(NULL))
    }
    nm <- as.character(e$name %||% "")
    if (!nzchar(nm)) return(invisible(NULL))
    out[[length(out) + 1L]] <<-
      list(via = via, target = nm, hash = as.character(e$hash %||% ""))
    invisible(NULL)
  }
  if (identical(type, "scenario")) add("model", mf$model)
  # tables referenced in a base scenario
  for (e in mf$datasets %||% list()) {
    if (identical(as.character(e$source %||% ""), "scenario") && nzchar(e$scenario %||% "")) {
      out[[length(out) + 1L]] <- list(via = "scenario", target = as.character(e$scenario),
                                      hash = "")
    }
  }
  if (identical(type, "model")) {
    for (e in mf$repositories %||% list()) add("repository", e)
  }
  # datasets hang off scenarios, models and repositories alike
  for (e in mf$datasets %||% list()) add("dataset", e)
  out[!duplicated(vapply(out, function(e) paste(e$via, e$target, e$hash), ""))]
}

# Every reference in the project, one row per edge. One first-level pass over
# the four store roots — the same walk delete_marked() and refresh_registry()
# already make.
.store_dep_index <- function() {
  kinds <- .entry_kinds()
  rows <- list()
  for (tp in names(kinds)) {
    root <- kinds[[tp]]$root()
    if (!dir.exists(root)) next
    for (d in list.dirs(root, recursive = FALSE)) {
      mf <- tryCatch(yaml::read_yaml(fp(d, kinds[[tp]]$manifest)),
                     error = function(e) NULL)
      if (is.null(mf)) next
      edges <- .dep_edges(tp, mf)
      if (!length(edges)) next
      nm <- as.character(mf$name %||% basename(d))
      for (e in edges) {
        rows[[length(rows) + 1L]] <- tibble(
          type = tp, name = nm, path = gsub("[\\/]+", "/", d),
          via = e$via, target = e$target, hash = e$hash)
      }
    }
  }
  if (length(rows)) bind_rows(rows) else .dep_cols()
}

# Rows of an index that point at one entry, with the version check applied.
# `current` is NA when the dependent recorded no hash to check against.
.dep_of <- function(idx, type, name, current_hash = "") {
  out <- idx[idx$via == type & idx$target == name, , drop = FALSE]
  out$target <- NULL
  out$current <- if (nrow(out)) {
    ifelse(!nzchar(out$hash), NA,
           nzchar(current_hash) & startsWith(current_hash, out$hash))
  } else {
    logical(0)
  }
  out[order(out$type, out$name), , drop = FALSE]
}

# The interactive half of the delete guard. Never reached in a non-interactive
# session: menu() would read EOF and abort a scripted sweep, which is why the
# guard refuses first and asks second.
.dep_prompt <- function(type, name, deps) {
  if (!interactive()) return(FALSE)
  who <- paste0(deps$type, " '", deps$name, "'")
  shown <- utils::head(who, 3)
  .say(type, " '", name, "' is referenced by ", nrow(deps), " entr",
          if (nrow(deps) == 1L) "y" else "ies", ":\n  ",
          paste(shown, collapse = ", "),
          if (nrow(deps) > 3L) {
            paste0(" ... (", nrow(deps) - 3L, " more)")
          } else "")
  ans <- tryCatch(
    utils::menu(c("Keep it", "Delete it anyway"),
                title = paste0("Delete ", type, " '", name, "'?")),
    error = function(e) 0L)
  identical(as.integer(ans), 2L)
}


# ---------------------------------------------------------------------------
# model references of saved scenarios: open with a chosen model, relink, check
# ---------------------------------------------------------------------------
#
# A scenario saved by reference holds `{name, hash, source, path}` of a sealed
# model version in two places that have to agree: the stub model inside the
# scenario file (`misc$model_ref`, what load_scenario() resolves) and the
# manifest's `model:` block (what the dependency graph and the registry read).
# The sealed version lists the scenario among its `dependents`.

# A `model` argument as an object: the object itself, or the stored model a
# name ("name", "name@hash8") or a model store directory addresses. The hash
# of "name@hash8" is passed on explicitly, so that version's payload is read.
.model_arg_load <- function(model) {
  if (is(model, "model")) return(model)
  if (!is.character(model) || length(model) != 1L || is.na(model) ||
      !nzchar(model)) {
    stop("`model` must be a model object or the name of a model in the ",
         "model store.", call. = FALSE)
  }
  nm <- model
  hash <- NULL
  if (!dir.exists(model) && grepl("@", model, fixed = TRUE)) {
    parts <- strsplit(model, "@", fixed = TRUE)[[1]]
    nm <- parts[1]
    hash <- parts[2]
  }
  load_model(nm, hash = hash, verbose = FALSE)
}

# Attach `model` to a scenario read from disk, in place of the model it
# records. The scenario's own repositories (saved with it) are carried over.
# One message when the identity differs from the recorded one.
.scenario_attach_model <- function(scen, model) {
  mod <- .model_arg_load(model)
  ref <- scen@model@misc$model_ref
  if (!is.null(ref)) {
    rec <- list(name = as.character(ref$name %||% ""),
                hash = as.character(ref$hash %||% ""), how = "referenced")
    own <- scen@model@data
  } else {
    mb <- tryCatch(yaml::read_yaml(fp(scen@path, "scenario.yml"))$model,
                   error = function(e) NULL)
    rec <- list(name = as.character(scen@model@name %||% ""),
                hash = as.character(mb$hash %||% ""), how = "embedded")
    added <- as.character(scen@misc$added %||% character())
    own <- scen@model@data[intersect(added, names(scen@model@data))]
  }
  new_hash <- tryCatch(.model_identity(mod), error = function(e) "")
  same <- identical(rec$name, mod@name) && nzchar(rec$hash) &&
    nzchar(new_hash) && startsWith(new_hash, rec$hash)
  if (!same) {
    at <- function(h) if (nzchar(h)) paste0(" @", substr(h, 1, 8)) else ""
    .say("Scenario '", scen@name, "' is opened with model '", mod@name, "'",
         at(new_hash), " in place of the ", rec$how, " '", rec$name, "'",
         at(rec$hash), ". The saved scenario is unchanged",
         if (identical(rec$how, "referenced")) {
           "; relink_scenario() rewrites its reference."
         } else {
           "."
         })
  }
  for (r in own) {
    if (is(r, "repository")) mod <- add(mod, r, overwrite = TRUE)
  }
  scen@model <- mod
  # the identity a later save_scenario() references the model by
  if (nzchar(new_hash)) {
    scen@misc$model_id <- list(name = mod@name, hash = new_hash)
  }
  scen
}

# The sealed model version a reference can point at: list(name, hash, path),
# `path` being the entry's folder. An object has to be in the store with its
# exact content; a name addresses the entry's current version, "name@hash8"
# one of its versions. Only a sealed version is referenced, as in
# save_scenario(): an unsealed entry is rewritten by the next save_model().
.relink_target <- function(model) {
  if (is(model, "model")) {
    nm <- model@name
    hash <- .model_identity(model)
    path <- tryCatch(.model_store_resolve(nm, hash), error = function(e) NULL)
    mf <- if (!is.null(path)) .entry_manifest("model", path)
    held <- !is.null(mf) &&
      hash %in% c(as.character(mf$hash %||% ""), names(mf$versions %||% list()))
    if (!held) {
      stop("Model '", nm, "' (", substr(hash, 1, 8), ") is not in the model ",
           "store ('", get_models_path(), "'), so a reference to it would ",
           "not resolve. save_model() it first, then seal_model(\"", nm,
           "\") the version to be referenced.", call. = FALSE)
    }
  } else {
    if (!is.character(model) || length(model) != 1L || is.na(model) ||
        !nzchar(model)) {
      stop("`model` must be a model object or the name of a model in the ",
           "model store.", call. = FALSE)
    }
    nm <- model
    pin <- NULL
    if (dir.exists(model) && file.exists(fp(model, "model.yml"))) {
      path <- normalizePath(model, winslash = "/")
    } else {
      if (grepl("@", model, fixed = TRUE)) {
        parts <- strsplit(model, "@", fixed = TRUE)[[1]]
        nm <- parts[1]
        pin <- parts[2]
      }
      path <- .model_store_resolve(nm, pin)
    }
    mf <- if (!is.null(path)) .entry_manifest("model", path)
    if (is.null(mf)) {
      stop("Model '", model, "' was not found in the model store ('",
           get_models_path(), "'). save_model() and seal_model() it first, ",
           "or run refresh_registry() to rescan.", call. = FALSE)
    }
    nm <- as.character(mf$name %||% nm)[1]
    hash <- as.character(mf$hash %||% "")[1]
    if (!is.null(pin)) {
      all_h <- unique(c(names(mf$versions %||% list()), hash))
      hit <- all_h[startsWith(all_h, pin)]
      if (length(hit) != 1L) {
        stop("Model '", nm, "' has ", length(hit), " versions matching @", pin,
             "; list_versions(\"", nm, "\", type = \"model\") lists them.",
             call. = FALSE)
      }
      hash <- hit
    }
  }
  sealed <- hash %in% names(mf$versions %||% list()) ||
    (isTRUE(mf$sealed) && identical(as.character(mf$hash %||% ""), hash))
  if (!sealed) {
    stop("Model '", nm, "' @", substr(hash, 1, 8), " is in the model store ",
         "but not as a sealed version, and only a sealed version is ",
         "referenced (an unsealed entry is rewritten by the next ",
         "save_model()). seal_model(\"", nm, "\") first.", call. = FALSE)
  }
  if (is.null(.store_payload_dir(path, mf, "mod.RData", hash))) {
    stop("Model '", nm, "' @", substr(hash, 1, 8), " is recorded in '", path,
         "' but its files are missing.", call. = FALSE)
  }
  list(name = nm, hash = hash, path = gsub("[\\/]+", "/", path))
}

# Remove the record of `dep` (matched on type and path) from the dependents of
# an entry's sealed versions: of the version `hash` names, or of every version
# when `hash` is empty.
.dependents_drop <- function(type, entry_path, hash, dep) {
  mf_path <- fp(entry_path, .entry_kinds()[[type]]$manifest)
  mf <- tryCatch(yaml::read_yaml(mf_path), error = function(e) NULL)
  if (is.null(mf)) return(invisible(FALSE))
  key <- .registry_path_key(.abs_store_path(dep$path))
  hash <- as.character(hash %||% "")[1]
  changed <- FALSE
  for (h in names(mf$versions %||% list())) {
    if (nzchar(hash) && !startsWith(h, hash)) next
    deps <- mf$versions[[h]]$dependents %||% list()
    same <- vapply(deps, function(d) {
      identical(as.character(d$type), as.character(dep$type)) &&
        identical(.registry_path_key(.abs_store_path(d$path)), key)
    }, logical(1))
    if (any(same)) {
      mf$versions[[h]]$dependents <- if (all(same)) NULL else deps[!same]
      changed <- TRUE
    }
  }
  if (changed) yaml::write_yaml(mf, mf_path)
  invisible(changed)
}

# Scenario sets and the class of model object each one lists.
.relink_set_classes <- c(comm = "commodity", tech = "technology",
                         stg = "storage", sup = "supply", dem = "demand",
                         expp = "export", imp = "import", trade = "trade",
                         weather = "weather")

# What a saved scenario was computed on, read from its stub alone.
.relink_scenario_print <- function(stub) {
  st <- stub@settings
  sets <- tryCatch(stub@modInp@sets, error = function(e) list())
  years <- tryCatch(as.integer(st@horizon@intervals$mid),
                    error = function(e) integer())
  if (!length(years)) years <- as.integer(sets$year %||% integer())
  objects <- lapply(names(.relink_set_classes), function(s) {
    if (is.null(sets[[s]])) NULL else as.character(sets[[s]])
  })
  names(objects) <- unname(.relink_set_classes)
  list(region = as.character(st@region),
       year = years,
       timeframe = as.character(names(st@calendar@timeframes)),
       timeslice = unique(as.character(unlist(st@calendar@timeframes))),
       objects = objects)
}

# The same of a model, with `own` the repositories a scenario adds to it.
.relink_model_print <- function(mod, own = list()) {
  objs <- list()
  for (repo in c(mod@data, own)) {
    if (!is(repo, "repository")) next
    for (o in repo@data) {
      if (!isS4(o) || !.hasSlot(o, "name")) next
      cl <- class(o)[1]
      objs[[cl]] <- c(objs[[cl]], as.character(o@name))
    }
  }
  cf <- mod@config
  list(region = as.character(cf@region),
       year = tryCatch(as.integer(cf@horizon@intervals$mid),
                       error = function(e) integer()),
       timeframe = as.character(names(cf@calendar@timeframes)),
       timeslice = unique(as.character(unlist(cf@calendar@timeframes))),
       objects = objs)
}

# How a saved scenario differs from a model, one string per axis.
#
# Regions, milestone years, timeframes and timeslices: what the scenario uses
# and the model lacks. A scenario may be interpolated on a sample of its
# model's calendar, regions or horizon, so what the model has beyond the
# scenario is not a difference.
# Commodities and processes, by class, both ways. Interpolation derives
# objects from the declared ones under names that start with the declared
# name (vintages, clusters, tiers), so a name matches the name it starts with.
# A scenario on a spatial sample drops the objects of the regions left out:
# what only the model has is then not reported.
.relink_differences <- function(stub, mod) {
  s <- .relink_scenario_print(stub)
  m <- .relink_model_print(mod, own = stub@model@data)
  out <- character()
  note <- function(label, lacking = character(), extra = character()) {
    parts <- c(
      if (length(lacking)) paste0("not in the model: ", .preview_chr(lacking)),
      if (length(extra)) paste0("only in the model: ", .preview_chr(extra)))
    if (length(parts)) {
      out <<- c(out, paste0(label, " (", paste(parts, collapse = "; "), ")"))
    }
  }
  axes <- c(region = "regions", year = "milestone years",
            timeframe = "timeframes", timeslice = "timeslices")
  for (a in names(axes)) {
    if (!length(s[[a]]) || !length(m[[a]])) next
    note(axes[[a]], lacking = setdiff(s[[a]], m[[a]]))
  }
  # does each of `x` start with one of `stems`
  starts <- function(x, stems) {
    vapply(x, function(v) any(startsWith(v, stems)), logical(1),
           USE.NAMES = FALSE)
  }
  sampled <- !is.null(stub@misc$spatial)
  for (cl in unname(.relink_set_classes)) {
    sn <- s$objects[[cl]]
    if (is.null(sn)) next
    mn <- as.character(m$objects[[cl]] %||% character())
    lacking <- sn[!starts(sn, mn)]
    extra <- if (sampled) {
      character()
    } else {
      mn[!vapply(mn, function(v) any(startsWith(sn, v)), logical(1),
                 USE.NAMES = FALSE)]
    }
    note(cl, lacking = lacking, extra = extra)
  }
  out
}

#' Point a saved scenario at another model in the model store
#'
#' @description
#' A scenario saved by reference records the name, hash and path of a sealed
#' model version instead of a copy of the model (see [save_scenario()]).
#' `relink_scenario()` rewrites that reference in the saved scenario, without
#' reading its parameters or its solution: the repair for a reference that no
#' longer resolves (the model was renamed, moved or deleted), and the way to
#' adopt another version of the model.
#'
#' The saved scenario is first compared with the target model, as far as its
#' stored description goes: the regions, milestone years, timeframes and
#' timeslices the scenario uses have to exist in the model, and the names of
#' its commodities and processes are compared with the model's objects (a
#' derived name -- a vintage, a cluster, a tier -- counts as the object it
#' starts with). Parameter values are not compared. The differences are
#' listed in one warning, or in an error with `strict = TRUE`. A target that
#' is the recorded version itself, by name and hash, is not compared.
#'
#' @details
#' Rewritten: the `model:` entry of `scenario.yml`, the model reference and
#' the recorded model identity inside the scenario file, the list of
#' dependents of the two model versions (the scenario leaves the old one and
#' joins the new one, see [list_dependents()]), and the scenario's registry
#' row. Nothing else in the scenario folder is touched.
#'
#' Refused: a scenario whose inputs are sealed ([unseal_scenario()] first); a
#' scenario that embeds its model, which has no reference to rewrite
#' (`load_scenario(model = )` opens it with another model); a model that is
#' not in the model store, or is there but not as a sealed version --
#' [save_model()] and [seal_model()] it first.
#'
#' @param scenario the saved scenario: its registered name, the path of its
#'   folder, or the scenario object -- the forms [load_scenario()] and
#'   [seal_scenario()] take.
#' @param model the model to reference: the name of a model in the model
#'   store (`"name"` for its current version, `"name@hash8"` for one of its
#'   versions), a model store directory, or a model object whose exact
#'   content is in the store.
#' @param strict logical; `TRUE` makes differences between the scenario and
#'   the model an error, and nothing is rewritten.
#' @param dry_run logical; `TRUE` reports what would change and writes
#'   nothing.
#' @param verbose logical.
#' @return invisibly, a list: `scenario` (name) and `path`, the `old` and the
#'   `new` reference (each `name`, `hash`, `source`, `path`), `differences`
#'   (character, empty when none were found), `written` (the files rewritten,
#'   or that would be with `dry_run`) and `dry_run`.
#' @seealso [check_scenario_models()] lists the references that need repair;
#'   `load_scenario(model = )` opens a scenario with a chosen model and
#'   changes nothing on disk.
#' @export
#' @examples
#' \dontrun{
#' open_project(tempdir())
#'
#' repo <- newRepository("repo",
#'   newCommodity("ELC", timeframe = "ANNUAL"),
#'   newSupply("SUP", commodity = "ELC", supply = data.frame(cost = 1)),
#'   newDemand("DEM", commodity = "ELC", demand = data.frame(demand = 1)))
#' mod <- newModel("MOD_A", region = "R1", horizon = newHorizon(2030),
#'                 repo = repo)
#' save_model(mod)
#' seal_model("MOD_A")
#' scen <- interpolate_model(mod, name = "REF")
#' scen <- save_scenario(scen)          # references MOD_A
#'
#' # the same model, stored under another name
#' mod@name <- "MOD_B"
#' save_model(mod)
#' seal_model("MOD_B")
#'
#' relink_scenario("REF", "MOD_B", dry_run = TRUE)   # what would change
#' relink_scenario("REF", "MOD_B")
#' list_dependents("MOD_B", type = "model")
#' }
relink_scenario <- function(scenario, model, strict = FALSE, dry_run = FALSE,
                            verbose = isVerbose()) {
  e <- .entry_resolve("scenario", scenario)
  mf <- .entry_manifest("scenario", e$path)
  name <- as.character(mf$name %||% e$name)[1]
  scen_file <- .scen_file_find(e$path)
  stub <- .scen_file_read(scen_file)
  if (is.null(stub) || !is(stub, "scenario")) {
    stop("Scenario file '", scen_file, "' could not be read.", call. = FALSE)
  }
  old <- stub@model@misc$model_ref
  if (is.null(old)) {
    stop("scenario '", name, "' embeds its model: there is no reference to ",
         "relink. load_scenario(model = ) opens it with another model.",
         call. = FALSE)
  }
  st <- .scenario_seal_state(mf)
  if (isTRUE(st$inputs)) {
    stop("scenario '", name, "' has its inputs sealed, read-only (since ", st$at,
         "); unseal_scenario(\"", name, "\") to relink it.", call. = FALSE)
  }
  tg <- .relink_target(model)
  new <- list(name = tg$name, hash = tg$hash, source = "ref",
              path = .registry_rel_path(tg$path))
  # the scenario's own repositories stay its own
  if (length(old$added)) new$added <- old$added
  old_hash <- as.character(old$hash %||% "")[1]
  old_dir <- .abs_store_path(old$path)
  if (!nzchar(old_dir) || !file.exists(fp(old_dir, "model.yml"))) {
    old_dir <- tryCatch(.model_store_resolve(old$name, NULL),
                        error = function(e) NULL) %||% ""
  }
  same_version <- identical(as.character(old$name), new$name) &&
    nzchar(old_hash) && startsWith(new$hash, old_hash)
  same_place <- identical(.registry_path_key(.abs_store_path(old$path)),
                          .registry_path_key(tg$path))
  h8 <- function(h) substr(as.character(h %||% "")[1], 1, 8)
  ref_fields <- function(r) {
    out <- lapply(c("name", "hash", "source", "path"),
                  function(k) as.character(r[[k]] %||% "")[1])
    names(out) <- c("name", "hash", "source", "path")
    out
  }
  res <- list(scenario = name, path = e$path, old = ref_fields(old),
              new = ref_fields(new), differences = character(),
              written = character(), dry_run = isTRUE(dry_run))
  agree <- identical(ref_fields(mf$model %||% list()), ref_fields(new))
  if (same_version && same_place && agree) {
    if (isTRUE(verbose)) {
      .say("scenario '", name, "' already references model '", new$name,
           "' @", h8(new$hash), " at '", new$path, "'; nothing to relink.")
    }
    return(invisible(res))
  }
  if (!same_version) {
    mod <- load_model(tg$name, hash = tg$hash, path = tg$path, verbose = FALSE)
    res$differences <- .relink_differences(stub, mod)
    if (length(res$differences)) {
      msg <- paste0("scenario '", name, "': results were computed on a model ",
                    "that differs from '", new$name, "' @", h8(new$hash),
                    " in: ", paste(res$differences, collapse = "; "), ".")
      if (isTRUE(strict)) {
        stop(msg, " Nothing was rewritten (strict = TRUE).", call. = FALSE)
      }
      warning(msg, call. = FALSE)
    } else if (isTRUE(verbose)) {
      .say("scenario '", name, "': no difference from model '", new$name,
           "' @", h8(new$hash), " in regions, years, timeslices or object ",
           "names (parameter values are not compared).")
    }
  }
  dep <- list(type = "scenario", name = name,
              path = .registry_rel_path(e$path), hash = "")
  # the scenario leaves the old version's dependents unless the reference
  # stays on that version of that entry
  moves <- !(same_version && identical(.registry_path_key(old_dir),
                                       .registry_path_key(tg$path)))
  reg_file <- get_registry_file()
  res$written <- c(
    scen_file, fp(e$path, "scenario.yml"), fp(tg$path, "model.yml"),
    if (moves && nzchar(old_dir)) fp(old_dir, "model.yml"),
    if (file.exists(reg_file)) reg_file)
  res$written <- unique(gsub("[\\/]+", "/", res$written))
  what <- paste0("scenario '", name, "': model '", old$name, "' @",
                 h8(old_hash), " -> '", new$name, "' @", h8(new$hash),
                 " ('", new$path, "')")
  if (isTRUE(dry_run)) {
    if (isTRUE(verbose)) {
      .say("Dry run -- nothing written. ", what, " would rewrite:\n  ",
           paste(res$written, collapse = "\n  "))
    }
    return(invisible(res))
  }
  # the scenario file first: it is what load_scenario() resolves
  stub@model@misc$model_ref <- new
  stub@model@name <- new$name
  if (!is.null(stub@misc$model_id)) {
    stub@misc$model_id <- list(name = new$name, hash = new$hash)
  }
  if (grepl("[.]rds$", scen_file, ignore.case = TRUE)) {
    saveRDS(stub, scen_file)
  } else {
    object <- stub
    save(object, file = scen_file)
  }
  .entry_manifest_update("scenario", e$path,
                         list(model = new, updated = .registry_now()))
  if (moves && nzchar(old_dir)) {
    .dependents_drop("model", old_dir, old_hash, dep)
  }
  .dependents_add("model", tg$path, new$hash, dep)
  .registry_sync_entry("scenario", e$path, name)
  if (isTRUE(verbose)) .say("Relinked ", what)
  invisible(res)
}

# The entries of the model store: name, folder and manifest of each.
.model_store_entries <- function(root = get_models_path()) {
  out <- list()
  if (!dir.exists(root)) return(out)
  for (d in list.dirs(root, recursive = FALSE)) {
    mf <- .entry_manifest("model", d)
    if (is.null(mf)) next
    out[[length(out) + 1L]] <- list(
      name = as.character(mf$name %||% sub("@.*$", "", basename(d)))[1],
      path = gsub("[\\/]+", "/", d), mf = mf)
  }
  out
}

#' Check the model references of saved scenarios
#'
#' @description
#' Reads the manifest of every saved scenario and looks up the model it
#' references in the model store: one row per scenario, with the state of its
#' reference. No scenario and no model is loaded, and nothing is written
#' (the registry is not refreshed).
#'
#' Status: `ok` -- the recorded version is where the reference says;
#' `moved` -- that version is in the store at another path (the scenario
#' loads; [relink_scenario()] updates the path); `name_only` -- the store has
#' a model of that name but not the recorded version, so [load_scenario()]
#' loads the current one with a warning; `missing` -- no model of that name,
#' so the scenario does not load; `embedded` -- the scenario carries its own
#' copy of the model and references nothing.
#'
#' @param path the scenarios store to scan (default [get_scenarios_path()]),
#'   or the folders of the scenarios to check. A folder holding a
#'   `scenario.yml` is a scenario; any other is scanned one level down.
#' @param verbose logical; `TRUE` prints a summary of the statuses.
#' @return a tibble: `scenario` (name), `path` (its folder), `model` and
#'   `hash` (the recorded model name and 8 characters of its hash), `status`,
#'   `current` (for `name_only`: 8 characters of the hash the store holds
#'   under that name), `found` (for `moved`: where the version is) and
#'   `candidates` (for `name_only` and `missing`: the stored versions to
#'   relink to, as `name@hash8`, `"; "`-separated).
#' @seealso [relink_scenario()], `load_scenario(model = )`,
#'   [list_dependents()] for the same references read from the model's side.
#' @export
#' @examples
#' \dontrun{
#' open_project(tempdir())
#'
#' chk <- check_scenario_models()
#' chk[chk$status %in% c("name_only", "missing"), ]
#' }
check_scenario_models <- function(path = get_scenarios_path(),
                                  verbose = isVerbose()) {
  cols <- tibble(scenario = character(0), path = character(0),
                 model = character(0), hash = character(0),
                 status = character(0), current = character(0),
                 found = character(0), candidates = character(0))
  dirs <- character()
  for (p in as.character(path)) {
    if (!dir.exists(p)) next
    if (file.exists(fp(p, "scenario.yml"))) {
      dirs <- c(dirs, p)
    } else {
      dd <- list.dirs(p, recursive = FALSE)
      dd <- dd[!startsWith(basename(dd), ".")]
      dirs <- c(dirs, dd[file.exists(fp(dd, "scenario.yml"))])
    }
  }
  dirs <- unique(gsub("[\\/]+", "/", dirs))
  entries <- .model_store_entries()
  holds <- function(en, hash) {
    !is.null(.store_payload_dir(en$path, en$mf, "mod.RData", hash))
  }
  # the versions of an entry whose files are there, as "name@hash8"
  versions_of <- function(en) {
    hs <- unique(c(as.character(en$mf$hash %||% ""),
                   names(en$mf$versions %||% list())))
    hs <- hs[nzchar(hs)]
    hs <- hs[vapply(hs, function(h) holds(en, h), logical(1))]
    if (length(hs)) paste0(en$name, "@", substr(hs, 1, 8)) else character()
  }
  rows <- list()
  for (d in dirs) {
    mf <- .entry_manifest("scenario", d)
    if (is.null(mf)) next
    mb <- mf$model
    row <- list(scenario = as.character(mf$name %||% basename(d))[1], path = d,
                model = as.character(mb$name %||% "")[1],
                hash = substr(as.character(mb$hash %||% "")[1], 1, 8),
                status = "embedded", current = NA_character_,
                found = NA_character_, candidates = NA_character_)
    if (is.list(mb) && identical(as.character(mb$source %||% ""), "ref")) {
      nm <- row$model
      full <- as.character(mb$hash %||% "")[1]
      rec <- .abs_store_path(mb$path)
      rec_mf <- if (nzchar(rec) && file.exists(fp(rec, "model.yml"))) {
        .entry_manifest("model", rec)
      }
      at_rec <- !is.null(rec_mf) &&
        identical(as.character(rec_mf$name %||% nm)[1], nm) &&
        holds(list(path = rec, mf = rec_mf), full)
      named <- Filter(function(en) identical(en$name, nm), entries)
      having <- Filter(function(en) holds(en, full), named)
      if (at_rec) {
        row$status <- "ok"
      } else if (length(having)) {
        row$status <- "moved"
        row$found <- having[[1]]$path
      } else if (length(named)) {
        row$status <- "name_only"
        row$current <- substr(as.character(named[[1]]$mf$hash %||% "")[1], 1, 8)
        row$candidates <- paste(unlist(lapply(named, versions_of)),
                                collapse = "; ")
      } else {
        row$status <- "missing"
        # the same name in another case, or the recorded content under
        # another name
        near <- Filter(function(en) {
          identical(tolower(en$name), tolower(nm)) ||
            (nzchar(full) && full %in% c(as.character(en$mf$hash %||% ""),
                                         names(en$mf$versions %||% list())))
        }, entries)
        cand <- unlist(lapply(near, versions_of))
        if (length(cand)) row$candidates <- paste(cand, collapse = "; ")
      }
    }
    rows[[length(rows) + 1L]] <- as_tibble(row)
  }
  out <- if (length(rows)) bind_rows(rows) else cols
  if (isTRUE(verbose)) {
    tb <- table(factor(out$status, levels = c("ok", "moved", "name_only",
                                              "missing", "embedded")))
    .say(nrow(out), " scenario", if (nrow(out) == 1L) "" else "s", ": ",
         paste(unname(tb), names(tb), collapse = ", "), ".")
    broken <- sum(out$status %in% c("name_only", "missing"))
    if (broken > 0L) {
      .say("  ", broken, " reference", if (broken == 1L) "" else "s",
           " no longer resolve", if (broken == 1L) "s" else "",
           " to the recorded version: relink_scenario() repairs one, ",
           "load_scenario(model = ) opens a scenario with a chosen model.")
    }
  }
  out
}
