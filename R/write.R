# The run states in which the write stage keeps a run of the same problem: its
# files are this problem's model, whether or not it has been solved since.
.write_resume_status <- c("written", "solved", "finished", "not-optimal")

#' Write a scenario's model and data files for a solver
#'
#' @description
#' Emits the model in the backend's own language -- a GAMS, MathProg, Pyomo or
#' JuMP script with its data files, or an MPS matrix for `lang = "mm"` -- and
#' does not solve it. This is the WRITE stage of interpolate -> write -> solve
#' -> read; [write()] is its short form.
#'
#' @details
#' The destination is the scenario's own run directory, named with
#' `run = "<label>"`, or an external directory with `solver.dir`. A run written
#' into the scenario is recorded with `status: "written"`, so [scenario_runs()]
#' lists it and [solve_scenario()] runs it later without writing it again --
#' provided the problem has not changed since. Written again by
#' `write_model()` it is skipped too: a run already written, or solved, from
#' the same problem keeps its files unless `overwrite = TRUE`.
#'
#' The parameter data is read through `get_data_slot()` by each backend's
#' writer, so an on-disk scenario (`interpolate_model(ondisk = TRUE)`) is
#' written from its store and the result does not depend on the storage mode.
#'
#' @param object scenario object, must be interpolated
#' @param solver.dir character, an external directory to write into; default
#'   (`NULL`) writes into the run's directory under the scenario
#'   (`tmp.dir` is the deprecated alias).
#' @param solver list of character with solver specification.
#' @param exclude limits to leave out of the written model: `"cumulative"`
#'   (supply reserves and the cumulative import and export limits),
#'   constraint names among `eqSupReserveUp`, `eqSupReserveLo`,
#'   `eqSupReserveFx`, `eqImportRowResUp`, `eqExportRowResUp`, or the names
#'   of the scenario's custom constraints (see [newConstraint()]). Excluding one
#'   side of a reserve also excludes a fixed reserve. The scenario and its
#'   limits are not changed: the rows are not written, the run records what
#'   was excluded, and [verify_solution()] reports each excluded limit the
#'   solution exceeds (check `excluded_limits`). A solver preset may carry
#'   `exclude` too.
#' @param round clean the values on the way out: `FALSE` (default) writes them
#'   as they are, `TRUE` snaps every value whose magnitude is below
#'   `round_tol` to exactly `0`, and a number additionally rounds to that many
#'   digits. It runs on the scenario the writers are about to read, so a model
#'   already built -- or stored on disk, which [round_scenario()] declines --
#'   is cleaned without rebuilding it. Off by default because it changes
#'   values; `validate_scenario_parameters()` reports a tiny value rather than
#'   editing it.
#' @param round_tol the magnitude below which `round` snaps a value to zero;
#'   `NULL` takes `getOption("energyRt.tiny_value_tol")`, 1e-12.
#' @param log where the solver's own log is kept when the run is solved:
#'   `TRUE` (the default) names `solver.log` beside the run record, a string
#'   names the file instead, `FALSE` asks the backend not to log. The write
#'   stage is where it lands, because every backend but the matrix one is told
#'   to log on its command line or in its generated script.
#' @param overwrite logical. `FALSE` (default) skips the write when the run
#'   already holds this problem, written or solved (its recorded fingerprint
#'   matches); `TRUE` writes it again.
#' @param ... additional solver parameters
#' @return The scenario, with `@status$script` set and `@misc$run` naming the
#'   run that was written.
#' @family write scenario
#' @rdname write_model
#' @seealso [write()], the short form; [solve_scenario()] to run it;
#'   [read_solution()] to read the solution back.
#'
#' @export
#' @examples
#' \dontrun{
#' open_project(tempdir())
#'
#' topia_elc <- topia$modules$electricity
#' mod  <- newModel("TOPIA", data = topia_elc$repo,
#'                  calendar = topia$modules$calendars$d365_h24_1dps,
#'                  region = topia_elc$regions,
#'                  horizon = topia$modules$horizons$BY2025_50_by10,
#'                  discount = 0.05)
#' mod <- setGeoscale(mod, topia_elc$geoscale)
#' scen_REF <- interpolate_model(mod, name = "REF")
#'
#' # write the backend's model and data files without solving, to read them
#' # or to run the solver by hand
#' scen_REF <- write_model(scen_REF, solver = solver_options$glpk,
#'                          run = "glpk")
#'
#' # ... solve it elsewhere, then read it back and keep it
#' scen_REF <- read_solution(scen_REF, run = "glpk", save = TRUE)
#' }
#' @family solving
write_model <- function(object, solver.dir = NULL, solver = NULL,
                        round = FALSE, round_tol = NULL, log = NULL, ...,
                        exclude = NULL, overwrite = FALSE) {
  if (!isTRUE(object@status$interpolated)) {
    stop("Scenario must be interpolated before writing the model.")
  }
  dots <- list(...)
  # `run` names the run to write into, and this stage never solves -- so the
  # label is forwarded as `run.label` while the run switch stays FALSE.
  # Passing the caller's `run` on through `...` left TWO `run` entries in the
  # argument list, of which `arg[["run"]]` takes the first (the FALSE below),
  # so the label was silently dropped and the run was named after the solver.
  if ("run" %in% names(dots)) {
    rl <- dots[["run"]]
    dots[["run"]] <- NULL
    if (!is.character(rl) || length(rl) != 1L || !nzchar(rl)) {
      stop("write_model(run = ) names the run to write into, as a single ",
           "string; it does not solve. Pass `run = \"<label>\"`, or use ",
           "solve_scenario() to run the solver.", call. = FALSE)
    }
    if (is_empty(dots[["run.label"]])) dots[["run.label"]] <- rl
  }
  # deprecated aliases in `...` are mapped by .executeScenario itself
  do.call(.executeScenario,
          c(list(object), dots,
            list(solver.dir = solver.dir, solver = solver,
                 round = round, round_tol = round_tol,
                 exclude = exclude,
                 run = FALSE,
                 # "auto": a run that already holds this problem is kept
                 write = if (isTRUE(overwrite)) TRUE else "auto",
                 resume_status = .write_resume_status),
            if (!is.null(log)) list(log = log)))
}

#' Write a scenario's model, or anything else
#'
#' @description
#' `write()` is [base::write()] promoted to an S4 generic so a scenario can be
#' written with the bare stage verb -- the short form of [write_model()], and
#' the spelling an object-first binding (R6, Python) uses with the receiver on
#' the left. Everything that is not a scenario goes to `base::write()`
#' unchanged.
#'
#' @details
#' The generic carries `...` rather than `base::write()`'s own formals, because
#' a scenario needs `solver` and `run`. A scenario has no `file`: the
#' destination is the run (`run = "<label>"`) or an external directory
#' (`solver.dir =`), so a `file` is refused rather than silently ignored.
#'
#' @param x a scenario, or any object `base::write()` accepts.
#' @param ... for a scenario, arguments passed to [write_model()]; otherwise
#'   passed to [base::write()].
#' @return For a scenario, the scenario with its model written. Otherwise what
#'   `base::write()` returns (invisibly `NULL`).
#' @family write scenario
#' @seealso [write_model()], the long name; [solve()] to run it.
#' @name write
#' @rdname write-generic
#' @export
setGeneric("write", function(x, ...) standardGeneric("write"),
           useAsDefault = function(x, ...) base::write(x, ...))

#' @rdname write-generic
#' @export
setMethod("write", signature(x = "scenario"), function(x, ...) {
  dots <- list(...)
  if ("file" %in% names(dots)) {
    stop("write(<scenario>) takes no `file`: the destination is the run ",
         "(`run = \"<label>\"`) or an external directory (`solver.dir =`).",
         call. = FALSE)
  }
  write_model(x, ...)
})




.write_inc_solver <- function(scen, arg, def_inc_solver, type, templ) {
  if (!is.null(scen@settings@solver$inc_solver) && !is.null(scen@settings@solver$solver)) {
    stop("have to define only one argument from scen@settings@solver$inc_solver & scen@settings@solver$solver")
  }
  if (!is.null(scen@settings@solver$solver)) {
    scen@settings@solver$inc_solver <- gsub(templ, scen@settings@solver$solver, def_inc_solver)
  }
  if (is.null(scen@settings@solver$inc_solver) && is.null(scen@settings@solver$solver)) {
    scen@settings@solver$inc_solver <- def_inc_solver
  }
  fn <- file(file.path(arg$solver.dir, paste0("inc_solver", type)), "w")
  cat(scen@settings@solver$inc_solver, file = fn, sep = "\n")
  close(fn)
}

# writes "include" files to tmp.dir ("inc1" ... "inc5" - see GAMS code)
.write_inc_files <- function(arg, scen, type) { # renamed .add_five_includes
  if (is.null(type)) {
    fl <- c(names(scen@settings@solver$files))
    for (i in 1:5) {
      if (is.null(scen@settings@solver[[paste0("inc", i)]])) {
        fl <- c(fl, paste0("inc", i))
      }
    }
    if (is.null(fl)) {
      tmp <- paste0(
        "There is (are) ", length(fl),
        " files, that not suitable for lang ", scen@settings@solver@lang,
        '. File(s) list: "', paste0(fl, collapse = '", "'), '"'
      )
      stop(tmp)
    }
  }
  for (i in 1:5) {
    fn <- file(file.path(arg$solver.dir, paste0("inc", i, type)), "w")
    cat(scen@settings@solver[[paste0("inc", i)]], sep = "\n", file = fn)
    close(fn)
  }
  for (i in names(scen@settings@solver$files)) {
    fn <- file(file.path(arg$solver.dir, i), "w")
    cat(scen@settings@solver$files[[i]], sep = "\n", file = fn)
    close(fn)
  }
}


# Sets, parameters, + to use in write_* and interpolation functions ####
.set_al <- c("acomm", "stg", "trade", "expp", "imp", "tech", "dem", "sup", "weather", "region", "year", "timeslice", "group", "comm", "cns", "stgp", "tradep", "exppp", "impp", "techp", "demp", "supp", "weatherp", "regionp", "yearp", "timeslicep", "groupp", "commp", "cnsp", "stge", "tradee", "exppe", "impe", "teche", "deme", "supe", "weathere", "regione", "yeare", "timeslicee", "groupe", "comme", "cnse", "stgn", "traden", "exppn", "impn", "techn", "demn", "supn", "weathern", "regionn", "yearn", "timeslicen", "groupn", "commn", "cnsn", "src", "dst", "levy", "tier", "wyear", "progroup", "commgroup")
.alias_set <- c("ca", "st1", "t1", "e", "i", "t", "d", "s1", "wth1", "r", "y", "s", "g", "c", "cn1", "st1p", "t1p", "ep", "ip", "tp", "dp", "s1p", "wth1p", "rp", "yp", "sp", "gp", "cp", "cn1p", "st1e", "t1e", "ee", "ie", "te", "de", "s1e", "wth1e", "re", "ye", "se", "ge", "ce", "cn1e", "st1n", "t1n", "en", "in", "tn", "dn", "s1n", "wth1n", "rn", "yn", "sn", "gn", "cn", "cn1n", "src", "dst", "lv", "tr", "wy", "pg", "cg")
names(.alias_set) <- .set_al

.aliasName <- function(x) {
  if (!all(x %in% .set_al)) {
    cat("Unknown .set_al\n")
    stop("Unknown set")
  }
  .alias_set[x]
}


.fremset <- c("comm", "stg", "trade", "expp", "imp", "tech", "dem", "sup", "weather", "region", "year", "timeslice", "group", "comm", "cns", "stg", "trade", "expp", "imp", "tech", "dem", "sup", "weather", "region", "year", "timeslice", "group", "comm", "cns", "stg", "trade", "expp", "imp", "tech", "dem", "sup", "weather", "region", "year", "timeslice", "group", "comm", "cns", "stg", "trade", "expp", "imp", "tech", "dem", "sup", "weather", "region", "year", "timeslice", "group", "comm", "cns", "region", "region", "levy", "tier", "wyear", "progroup", "commgroup")
names(.fremset) <- .set_al

.removeEndSet <- function(x) {
  .fremset[x]
}
