# Solver progress to a file ----------------------------------------------------
#
# HiGHS writes its iteration log to stdout. A piped stdout is block-buffered, so
# in a non-interactive run the log appears only when the process exits and is not
# retained. Directing the solver at a file makes the log tailable during the
# solve and keeps it in the run directory alongside the generated model.

#' Send the solver's progress log to a file
#'
#' Adds a `log_file` attribute to a JuMP/HiGHS solver option set, so the solver
#' writes its iteration log where it can be watched and kept.
#'
#' @details
#' The log lands in the run's `solver/` directory, alongside the generated
#' model, so it can be followed while the solve runs:
#'
#' ```
#' tail -f <scenario>/runs/<solve>/solver/highs.log
#' ```
#'
#' Without it, HiGHS logs to stdout, which a piped R session buffers -- the
#' output appears only when the process ends, and nothing is retained.
#'
#' @param opts a solver option set, e.g. `solver_options$julia_highs_barrier`.
#' @param file log file name. A bare name is written into the run's `solver/`
#'   directory; an absolute path is used as given.
#'
#' @return `opts` with the attribute appended to its `inc3` block.
#'
#' @examples
#' \dontrun{
#' # barrier, with a followable log
#' opt <- with_solver_log(solver_options$julia_highs_barrier)
#' scen <- write_model(scen, solver = opt)
#' }
#' @seealso `solver_options` (the shipped solver option sets)
#' @family solving
#' @export
with_solver_log <- function(opts, file = "highs.log") {
  if (!is.list(opts) || is.null(opts$lang)) {
    stop("`opts` must be a solver option set, e.g. solver_options$julia_highs",
         call. = FALSE)
  }
  if (!identical(opts$lang, "JuMP")) {
    # Only the JuMP path writes an inc3 block of optimizer attributes. Saying so
    # is better than silently returning something that does nothing.
    warning("solver logging is only wired for JuMP; `", opts$name,
            "` uses ", opts$lang, " and is returned unchanged.", call. = FALSE)
    return(opts)
  }
  if (length(file) != 1L || !nzchar(file)) {
    stop("`file` must be a single non-empty name", call. = FALSE)
  }
  line <- .jump_log_line(file, opts$solver)
  if (is.null(line)) {
    warning("`", opts$name, "`: ", opts$solver %||% "the default solver",
            " has no log-file attribute; returned unchanged.", call. = FALSE)
    return(opts)
  }
  opts$inc3 <- paste0(paste(opts$inc3, collapse = "\n"), line)
  opts$name <- paste0(opts$name, "+log")
  opts
}

# The run-local name of the solver's own log, or NULL when logging is off.
#
# `TRUE` (the default) is `solver.log`, beside `run.yml` and `solver.csv` --
# which is where the matrix route already writes it, and the one place
# `.solver_verdict()` has to look. A string names the file instead. The name is
# relative to the run directory, which is the working directory while the
# solver runs, so the same string serves a command-line flag and a generated
# script.
#' @noRd
.solver_log_name <- function(arg) {
  lg <- if (is.list(arg)) arg$log else arg
  if (is_empty(lg) || isTRUE(lg)) return("solver.log")
  if (isFALSE(lg)) return(NULL)
  if (is.character(lg) && length(lg) == 1L && nzchar(lg)) return(lg)
  NULL
}

# How a Pyomo solver interface is told to write its own log. The interfaces
# that run a solver executable take `logfile=` in `solve()`; the appsi HiGHS
# interface refuses that argument and takes HiGHS's own `log_file` option; an
# interface in neither list logs to the console alone. A log is asked of a
# solver in the way that solver has, never in another's.
#' @noRd
.pyomo_log_arg <- c("glpk", "cbc", "cplex", "gurobi", "scip", "ipopt", "xpress")

#' @noRd
.pyomo_log_option <- c(appsi_highs = "log_file")

# `file` and `option` for the script: "" for `file` means no log, "" for
# `option` means `logfile=`. A preset that writes its own `inc_solver` names no
# solver here and gets no log.
#' @noRd
.pyomo_log <- function(sv, file) {
  none <- list(file = "", option = "")
  if (is.null(file) || !nzchar(file)) return(none)
  solver <- tolower(sv$solver %||% if (is.null(sv$inc_solver)) "cplex" else "")
  if (solver %in% .pyomo_log_arg) return(list(file = file, option = ""))
  opt <- .pyomo_log_option[solver]
  if (length(opt) == 1L && !is.na(opt)) {
    return(list(file = file, option = unname(opt)))
  }
  none
}

# The JuMP attribute that makes the solver write its own log. `inc3` is the
# optimizer-attribute block the generated script includes, so this is the one
# place a JuMP solve can be told to log -- the default write path appends it
# (R/write_jump.R) and `with_solver_log()` appends it to a preset by hand.
# Backslashes become `/` because the string is pasted into Julia source, where
# a backslash escapes.
#
# Attribute names belong to one solver each and an unknown one is an error, so
# the line is written only for a solver listed in `.jump_log_attr`; NULL for
# any other (CPLEX, Cbc, GLPK), which then logs to the console alone.
#' @noRd
.jump_log_attr <- c(highs = "log_file", cuopt = "log_file")

#' @noRd
.jump_log_line <- function(file, solver = "HiGHS") {
  attr <- .jump_log_attr[tolower(solver %||% "")]
  if (length(attr) != 1L || is.na(attr)) return(NULL)
  sprintf('\n# progress log\nset_optimizer_attribute(model, "%s", "%s")\n',
          attr, chartr("\\", "/", file))
}
