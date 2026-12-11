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

# Convergence of a solve -------------------------------------------------------

#' Check how a solve converged
#'
#' Reads the convergence tables of a run and turns them into findings: whether
#' the solver finished, where the remaining infeasibility sits, which prices
#' and values had not settled, and what to look at next.
#'
#' The tables are in the `diagnostics` folder of the run. A solve on the
#' queue service writes them when the solver options ask for diagnostics (the
#' default of that preset). The final figures and the iteration trend are also
#' read from `solver.log` when the solver writes an iteration table there.
#'
#' A run on the matrix route (`lang = "mm"`) without that folder gets the
#' same tables for its final point from the stored solution file and the
#' index files of the matrix (`source = "solution"`): the residual of each
#' row and column by equation, variable and year, the worst rows and columns,
#' and the small constraints with their duals. There is no history there, so
#' nothing on what moved between iterations. The dual side needs a solve
#' with `duals = TRUE` on a solver that returns them. A solver that writes no
#' row activities (cuOpt) gives
#' the primal side only with `matrix = TRUE`, which reads the matrix once
#' and holds it in memory.
#'
#' Residuals in the tables are absolute, in the units of the model, while a
#' solver stops on relative ones: a run can be optimal for the solver and
#' still show rows that are met only within a few units.
#'
#' When the tables come from a presolved problem (`state$duals_complete` is
#' `FALSE`) their dual-side figures are overstated, and the findings say so
#' instead of naming columns.
#'
#' @param object a scenario, or the folder of a run.
#' @param run the run to read when the scenario has several; the run the
#'   scenario holds by default.
#' @param source `"diagnostics"` reads the tables of the run, `"solution"`
#'   rebuilds them from the solution file; `"auto"` takes the tables when the
#'   run has them and the solution otherwise.
#' @param matrix `TRUE` reads the matrix of the run to form the row
#'   activities a solution file lacks. Only with the solution as the source.
#' @param top the number of groups named in a finding.
#' @param full_paths `TRUE` prints the folder of the run in full; `FALSE`
#'   names the project and the run inside it. `options(energyRt.full_paths = )`
#'   by default.
#' @param verbose `FALSE` returns the result without printing it.
#'
#' @return an object of class `convergence_check`, invisibly: `findings` (a
#'   data frame with `level`, `topic`, `finding`, `suggestion`), `final` (the
#'   solver's closing figures), `state`, `notes`, and the tables (`trend`,
#'   `equations`, `variables`, `years`, `worst_rows`, `worst_cols`,
#'   `constraints`, `moved_rows`, `moved_cols`), and `log_trend`, the
#'   iteration table of the solver log. `NULL` tables were not available for
#'   the run.
#' @seealso [check_matrix()], [verify_solution()], [check_feasibility()]
#' @family solving
#' @export
#' @examples
#' \dontrun{
#' chk <- check_convergence(scen)
#' chk$findings
#' chk$equations
#' # a run folder, without loading the scenario
#' check_convergence("projects/demo/scenarios/REF/runs/mmcloud")
#' }
check_convergence <- function(object, run = NULL,
                              source = c("auto", "diagnostics", "solution"),
                              matrix = FALSE, top = 10,
                              full_paths = NULL, verbose = isVerbose()) {
  .full_paths_set(full_paths)
  source <- match.arg(source)
  dir <- .cv_dir(object, run)
  res <- if (source != "solution") .cv_read_diagnostics(dir)
  if (is.null(res) && source != "diagnostics") {
    res <- .cv_from_solution(dir, matrix = matrix)
  }
  log <- .cv_read_log(fp(dir, "solver.log"))
  if (is.null(res) && is.null(log)) {
    stop("check_convergence(): '", dir, "' has no convergence tables ",
         "(diagnostics/), no solution file with the index files of a matrix, ",
         "and no iteration table in solver.log.", call. = FALSE)
  }
  res <- res %||% list(source = "log", state = NULL, notes = character())
  # a solution file that gave no table leaves the log as the source
  if (identical(res$source, "solution") && is.null(res$equations)) {
    res$source <- "log"
  }
  res$dir <- dir
  res$where <- .cv_where(dir)
  res$run <- .cv_run_facts(dir, object)
  res$final <- log$final
  res$log_trend <- log$trend
  if (is.null(res$trend)) res$trend <- log$trend
  res$matrix_check <- .cv_matrix_check(dir)
  res$findings <- .cv_findings(res, top = max(1L, as.integer(top)))
  res$matrix_check <- NULL
  class(res) <- "convergence_check"
  if (.verbose_level(verbose) >= 1) print(res)
  invisible(res)
}

.CV_TABLES <- c("trend", "equations", "variables", "years", "worst_rows",
                "worst_cols", "constraints", "moved_rows", "moved_cols")

# Thresholds of the findings: the share of the squared residual that names a
# group, the relative move between two snapshots that counts as not settled,
# the ratio to the median dual that counts as an escalated price, the
# relative violation of a small constraint, and the fall of a residual over
# the last third of the trend below which the solve counts as stalled.
# `zero` is the residual below which a table holds rounding only.
.CV <- list(share = 0.10, moved = 0.01, price = 1e3, violated = 1e-4,
            stall = 2, swing = 100, zero = 1e-8)

# The run folder: a path as given (the folder itself, or its `diagnostics`
# subfolder), or the scenario's run.
#' @noRd
.cv_dir <- function(object, run = NULL) {
  if (is.character(object)) {
    stopifnot(length(object) == 1L)
    d <- gsub("[\\/]+", "/", object)
    if (!dir.exists(d)) {
      stop("check_convergence(): no folder '", d, "'.", call. = FALSE)
    }
    if (identical(basename(d), "diagnostics")) d <- dirname(d)
    return(.run_solver_dir(d))
  }
  stopifnot(is(object, "scenario"))
  d <- .run_dirs(object)
  if (!nrow(d)) {
    stop("check_convergence(): scenario '", object@name, "' has no runs.",
         call. = FALSE)
  }
  id <- vapply(seq_len(nrow(d)), function(k) .run_id(d$variant[k], d$solve[k]),
               character(1))
  want <- run %||% object@misc$run %||% ""
  k <- if (nzchar(want)) which(id == want | d$solve == want) else seq_along(id)
  if (length(k) != 1L) {
    stop("check_convergence(): ",
         if (nzchar(want)) paste0("no single run '", want, "'") else "several runs",
         "; give `run = ` as one of: ", paste(id, collapse = ", "), ".",
         call. = FALSE)
  }
  .run_solver_dir(d$dir[k])
}

# Where the run is, for the head of the printed result: the project and the
# run inside it. A run of a project that is not the open one is placed by the
# `scenarios` folder in its path.
#' @noRd
.cv_where <- function(dir) {
  it <- .path_items(dir, "run")
  if ("project" %in% names(it)) return(it)
  p <- .norm_path(dir)
  k <- regexpr("/scenarios/[^/]+/runs/", p)
  if (k < 2L) return(it)
  c(project = .project_label(substring(p, 1L, k - 1L)),
    run = substring(p, k + 1L))
}

#' @noRd
.cv_run_facts <- function(dir, object = NULL) {
  ry <- NULL
  for (f in unique(c(fp(dir, "run.yml"), fp(dirname(dir), "run.yml")))) {
    if (file.exists(f)) {
      ry <- tryCatch(yaml::read_yaml(f), error = function(e) NULL)
      break
    }
  }
  sy <- if (file.exists(fp(dir, "solve.yml"))) {
    tryCatch(yaml::read_yaml(fp(dir, "solve.yml")), error = function(e) NULL)
  }
  list(
    scenario = ry$scenario %||% if (is(object, "scenario")) object@name else NA_character_,
    run = ry$label %||% basename(dir),
    solver = ry$solver_name %||% NA_character_,
    status = ry$status %||% NA_character_,
    objective = suppressWarnings(as.numeric(ry$objective %||% NA)),
    rows = suppressWarnings(as.numeric(sy$size$n_rows %||% NA)),
    columns = suppressWarnings(as.numeric(sy$size$n_cols %||% NA))
  )
}

# The tables of `<run>/diagnostics`, or NULL when the folder has none.
#' @noRd
.cv_read_diagnostics <- function(dir) {
  dd <- fp(dir, "diagnostics")
  files <- fp(dd, paste0(.CV_TABLES, ".csv"))
  have <- file.exists(files)
  if (!any(have)) return(NULL)
  res <- list(source = "diagnostics", state = NULL, notes = character())
  sj <- fp(dd, "state.json")
  if (file.exists(sj)) {
    res$state <- tryCatch(
      yaml::yaml.load(paste(readLines(sj, warn = FALSE), collapse = "\n")),
      error = function(e) NULL)
  }
  for (k in which(have)) {
    tb <- tryCatch(
      utils::read.csv(files[k], check.names = FALSE, stringsAsFactors = FALSE,
                      na.strings = c("", "NA", "nan")),
      error = function(e) NULL
    )
    if (is.null(tb)) {
      res$notes <- c(res$notes, paste0(basename(files[k]), " could not be read."))
      next
    }
    res[[.CV_TABLES[k]]] <- tb
  }
  if (isFALSE(res$state$duals_complete)) {
    res$notes <- c(res$notes, paste0(
      "The tables describe a presolved problem: rows the presolve removed ",
      "come back with a zero dual, so dual residuals and gap parts read too ",
      "large. Primal figures are exact."))
  }
  if (isFALSE(res$state$named)) {
    res$notes <- c(res$notes, paste0(
      "The tables were built without the index files: groups are constraint ",
      "senses and bound types, not equations and variables."))
  }
  res
}

# The iteration table and the closing figures a first-order solver writes to
# its log: `trend` (iteration, primal_obj, dual_obj, gap, primal_res,
# dual_res, seconds) and `final`. NULL when the log has neither.
#' @noRd
.cv_read_log <- function(file) {
  if (!file.exists(file)) return(NULL)
  ln <- tryCatch(readLines(file, warn = FALSE), error = function(e) character())
  if (!length(ln)) return(NULL)
  num <- "[-+]?[0-9.]+(?:[eE][-+]?[0-9]+)?"
  it <- grep(paste0("^\\s*[0-9]+\\s+", num, "\\s+", num, "\\s+", num, "\\s+",
                    num, "\\s+", num, "\\s+", num, "s\\s*$"), ln, perl = TRUE,
             value = TRUE)
  trend <- NULL
  if (length(it)) {
    m <- do.call(rbind, strsplit(trimws(sub("s\\s*$", "", it)), "\\s+"))
    trend <- as.data.frame(matrix(as.numeric(m), ncol = 7L))
    names(trend) <- c("iteration", "primal_obj", "dual_obj", "gap",
                      "primal_res", "dual_res", "seconds")
  }
  pair <- function(label) {
    x <- grep(paste0("^", label), ln, value = TRUE)
    if (!length(x)) return(c(NA_real_, NA_real_))
    val <- sub("^[^:]*:", "", x[length(x)])
    v <- regmatches(val, gregexpr(num, val, perl = TRUE))[[1]]
    c(suppressWarnings(as.numeric(v)), NA_real_, NA_real_)[1:2]
  }
  one <- function(pattern) {
    x <- grep(pattern, ln, value = TRUE)
    if (!length(x)) return(NA_character_)
    trimws(sub("^[^:]*:", "", x[length(x)]))
  }
  status <- one("^LP Solver status:")
  final <- NULL
  if (!is.na(status)) {
    st <- grep("^Status:.*Iterations:", ln, value = TRUE)
    st <- if (length(st)) st[length(st)] else ""
    grab <- function(key) {
      suppressWarnings(as.numeric(sub(paste0(".*", key, ":\\s*(", num, ").*"),
                                      "\\1", st, perl = TRUE)))
    }
    gap <- pair("Duality gap")
    pri <- pair("Primal infeasibility")
    dua <- pair("Dual infeasibility")
    final <- list(
      status = status,
      primal_obj = suppressWarnings(as.numeric(one("^Primal objective:"))),
      dual_obj = suppressWarnings(as.numeric(one("^Dual objective:"))),
      gap = gap[1], rel_gap = gap[2],
      primal_res = pri[1], primal_rel = pri[2],
      dual_res = dua[1], dual_rel = dua[2],
      iterations = if (nzchar(st)) grab("Iterations") else NA_real_,
      seconds = if (nzchar(st)) grab("Time") else NA_real_
    )
  }
  if (is.null(final) && !is.na(hs <- one("^Model status\\s*:"))) {
    final <- list(
      status = hs,
      primal_obj = suppressWarnings(as.numeric(one("^Objective value\\s*:"))),
      dual_obj = NA_real_, gap = NA_real_,
      rel_gap = suppressWarnings(as.numeric(one("^P-D objective error\\s*:"))),
      primal_res = NA_real_, primal_rel = NA_real_,
      dual_res = NA_real_, dual_rel = NA_real_,
      iterations = NA_real_,
      seconds = suppressWarnings(as.numeric(one("^HiGHS run time\\s*:"))))
  }
  if (is.null(trend) && is.null(final)) return(NULL)
  list(trend = trend, final = final)
}

# The equations `check_matrix()` listed among the extreme coefficients.
#' @noRd
.cv_matrix_check <- function(dir) {
  f <- fp(dir, "matrix_check.yml")
  if (!file.exists(f)) return(NULL)
  mc <- tryCatch(yaml::read_yaml(f), error = function(e) NULL)
  if (is.null(mc)) return(NULL)
  list(
    orders = suppressWarnings(as.numeric(mc$coef_orders %||% NA)),
    equations = unique(c(as.character(unlist(mc$tables$smallest$equation)),
                         as.character(unlist(mc$tables$largest$equation))))
  )
}

# "eqTechCap(ENGCC_VIN2040,RJ,2050)" and "eqTechCap ENGCC" -> "eqTechCap"
#' @noRd
.cv_symbol <- function(x) sub("[ (].*$", "", as.character(x))

#' @noRd
.cv_num <- function(x, digits = 3L) {
  x <- suppressWarnings(as.numeric(x))
  out <- ifelse(is.na(x), "NA", ifelse(
    x != 0 & (abs(x) >= 1e6 | abs(x) < 1e-3),
    formatC(x, format = "e", digits = digits - 1L),
    formatC(signif(x, digits), format = "fg", big.mark = ",")))
  trimws(out)
}

#' @noRd
.cv_int <- function(x) {
  trimws(formatC(suppressWarnings(as.numeric(x)), format = "f", digits = 0,
                 big.mark = ","))
}

#' @noRd
.cv_pct <- function(x) {
  x <- 100 * suppressWarnings(as.numeric(x))
  paste0(ifelse(abs(x) >= 10, round(x), signif(x, 2)), "%")
}

#' @noRd
.cv_time <- function(sec) {
  if (is.null(sec) || is.na(sec)) return("")
  if (sec >= 3600) return(paste0(round(sec / 3600, 1), " h"))
  if (sec >= 60) return(paste0(round(sec / 60, 1), " min"))
  paste0(round(sec, 1), " s")
}

#' @noRd
.cv_findings <- function(res, top = 10L) {
  out <- list()
  add <- function(level, topic, finding, suggestion = "") {
    out[[length(out) + 1L]] <<- data.frame(
      level = level, topic = topic, finding = finding, suggestion = suggestion,
      stringsAsFactors = FALSE)
  }
  fin <- res$final
  optimal <- !is.null(fin) && grepl("optimal", fin$status, ignore.case = TRUE)
  finished <- optimal || identical(res$run$status, "solved")
  complete <- !isFALSE(res$state$duals_complete)

  # the solver's own closing figures
  if (!is.null(fin)) {
    add(if (optimal) "note" else "problem", "Verdict", paste0(
      "The solver stopped with status ", fin$status,
      if (!is.na(fin$iterations)) paste0(" after ", .cv_int(fin$iterations),
                                         " iterations"),
      if (!is.na(fin$seconds)) paste0(" (", .cv_time(fin$seconds), ")"),
      paste0(c(
        if (!is.na(fin$rel_gap)) paste0(": relative gap ", .cv_num(fin$rel_gap)),
        if (!is.na(fin$primal_res)) paste0(
          "primal infeasibility ", .cv_num(fin$primal_res),
          " (relative ", .cv_num(fin$primal_rel), ")"),
        if (!is.na(fin$dual_res)) paste0(
          "dual infeasibility ", .cv_num(fin$dual_res),
          " (relative ", .cv_num(fin$dual_rel), ")")), collapse = ", "),
      "."),
      if (optimal) "" else paste0(
        "The solution is the last iterate, not an optimum: read the findings ",
        "below before using it."))
  } else if (!is.na(res$run$status %||% NA)) {
    add(if (finished) "note" else "problem", "Verdict",
        paste0("The run record says '", res$run$status,
               "'; the solver log has no closing figures."))
  }
  it <- res$state$iteration
  if (!is.null(it) && !is.null(fin) && !is.na(fin$iterations) &&
      fin$iterations > it) {
    add("note", "Verdict", paste0(
      "The tables describe iteration ", .cv_int(it), ", ",
      .cv_int(fin$iterations - it), " iterations before the end."))
  }

  # the last third of the trend
  tr <- res$trend
  if (!is.null(tr) && nrow(tr) >= 9L) {
    w <- tr[seq(nrow(tr) - nrow(tr) %/% 3L + 1L, nrow(tr)), , drop = FALSE]
    h <- nrow(w) %/% 2L
    fall <- function(v) {
      v <- abs(v)
      a <- stats::median(v[seq_len(h)], na.rm = TRUE)
      b <- stats::median(v[seq(nrow(w) - h + 1L, nrow(w))], na.rm = TRUE)
      if (is.na(a) || is.na(b) || b <= 0) NA_real_ else a / b
    }
    fp_ <- fall(w$primal_res)
    gapv <- if (!is.null(w$gap)) abs(w$gap) else abs(w$primal_obj - w$dual_obj)
    fg <- fall(gapv)
    stalled <- isTRUE(fp_ < .CV$stall) && isTRUE(fg < .CV$stall)
    swing <- suppressWarnings(max(gapv, na.rm = TRUE) / min(gapv[gapv > 0], na.rm = TRUE))
    txt <- paste0(
      "Over the last third of the iterations the primal residual ",
      if (isTRUE(fp_ >= .CV$stall)) paste0("fell ", .cv_num(fp_, 2L), "-fold")
      else "did not fall",
      " and the gap ",
      if (isTRUE(fg >= .CV$stall)) paste0("fell ", .cv_num(fg, 2L), "-fold")
      else "did not fall",
      if (isTRUE(swing >= .CV$swing)) paste0(
        "; the gap swings ", .cv_num(swing, 2L),
        "-fold between records, so the dual objective is not steady"),
      ".")
    add(if (stalled && !optimal) "attention" else "note", "Progress", txt,
        if (optimal) "" else if (stalled) paste0(
          "More time alone is unlikely to help: look at where the ",
          "infeasibility sits.")
        else "The solve was still improving: a longer time limit or another round may finish it.")
  }

  # where the primal residual sits
  eq <- res$equations
  if (!is.null(eq) && nrow(eq) && any(eq$res_max > .CV$zero, na.rm = TRUE)) {
    eq <- eq[order(-eq$share), , drop = FALSE]
    big <- utils::head(eq[eq$share >= .CV$share, , drop = FALSE], top)
    if (nrow(big)) {
      txt <- paste0(
        nrow(big), " of ", nrow(eq), " equation groups hold ",
        .cv_pct(sum(big$share)), " of the squared primal residual: ",
        paste0(big$equation, " (", .cv_pct(big$share), ", largest ",
               .cv_num(big$res_max), ")", collapse = "; "), ".")
      sug <- paste0(
        "These rows are met only within the figure shown, in model units. ",
        "Compare it with the size of the quantities in the row; if it ",
        "matters, check the bounds of these processes (check_feasibility()) ",
        "and tighten the solver tolerance.")
      mc <- res$matrix_check
      hit <- intersect(.cv_symbol(big$equation), mc$equations)
      if (length(hit)) {
        sug <- paste0(sug, " The matrix check lists ", paste(hit, collapse = ", "),
                      " among the extreme coefficients: other units for ",
                      "these parameters would help a first-order solver.")
      }
      add(if (optimal) "note" else "attention", "Where infeasibility sits",
          txt, sug)
    }
    # duals far above the rest on rows that are not met or not settled
    pos <- eq$norm_max[is.finite(eq$norm_max) & eq$norm_max > 0]
    if (length(pos) >= 5L) {
      md <- stats::median(pos)
      esc <- eq[is.finite(eq$norm_max) & eq$norm_max >= .CV$price * md &
                  (eq$share >= 1e-3 | (is.finite(eq$moved_prev) &
                                         eq$moved_prev >= .CV$moved)), , drop = FALSE]
      esc <- utils::head(esc[order(-esc$norm_max), , drop = FALSE], top)
      if (nrow(esc)) {
        add("attention", "Price escalation", paste0(
          "Duals more than ", .cv_num(.CV$price, 1L), " times the median (",
          .cv_num(md), ") on rows that are not met or not settled: ",
          paste0(esc$equation, " (", .cv_num(esc$norm_max), ")", collapse = "; "),
          "."),
          paste0("A price that keeps rising marks a row that is hard to meet: ",
                 "conflicting bounds, or no backstop for the commodity."))
      }
    }
  }

  # the year holding the primal residual
  yr <- res$years
  if (!is.null(yr) && nrow(yr) > 1L) {
    y <- yr[!grepl("none", yr$year), , drop = FALSE]
    s <- y$primal_res^2
    if (nrow(y) > 1L && max(y$primal_res) > .CV$zero && max(s) / sum(s) >= 0.5) {
      k <- which.max(s)
      add("note", "Year", paste0(
        "Year ", y$year[k], " holds ", .cv_pct(s[k] / sum(s)),
        " of the squared primal residual (", .cv_num(y$primal_res[k]), ")."),
        "Look at that year's bounds, stock and retirement first.")
    }
  }

  # the dual side
  vr <- res$variables
  if (!is.null(vr) && nrow(vr) && any(vr$res_max > .CV$zero, na.rm = TRUE)) {
    vr <- vr[order(-vr$share), , drop = FALSE]
    big <- utils::head(vr[vr$share >= .CV$share, , drop = FALSE], top)
    if (nrow(big)) {
      lst <- paste0(big$variable, " (", .cv_pct(big$share), ", largest ",
                    .cv_num(big$res_max), ")", collapse = "; ")
      if (complete) {
        add(if (optimal) "note" else "attention", "Dual side", paste0(
          nrow(big), " variable groups hold ", .cv_pct(sum(big$share)),
          " of the squared dual residual (reduced cost of the wrong sign): ",
          lst, "."),
          paste0("The prices do not yet support these values: their level ",
                 "may still change. Check their bounds and costs."))
      } else {
        add("note", "Dual side", paste0(
          "The tables put the dual residual in ", lst,
          ", but they are overstated for a presolved problem",
          if (!is.null(fin)) paste0("; the solver's own dual infeasibility is ",
                                    .cv_num(fin$dual_res)),
          "."),
          "Read the dual side from the solver's figures, not from these tables.")
      }
    }
  }

  # price times slack, which an optimum brings to zero
  if (identical(res$source, "solution") && !is.null(res$equations)) {
    g <- rbind(
      data.frame(group = res$equations$equation, gap = res$equations$gap),
      data.frame(group = res$variables$variable, gap = res$variables$gap))
    g <- g[is.finite(g$gap) & g$gap > 0, , drop = FALSE]
    scale <- max(abs(c(fin$primal_obj, res$run$objective, 1)), na.rm = TRUE)
    if (nrow(g) && sum(g$gap) > 1e-6 * scale) {
      g <- utils::head(g[order(-g$gap), , drop = FALSE], top)
      add(if (sum(g$gap) > 1e-3 * scale) "attention" else "note",
          "Complementarity", paste0(
            "Price times slack sums to ", .cv_num(sum(g$gap)), ", ",
            .cv_num(sum(g$gap) / scale), " of the objective. Largest parts: ",
            paste0(g$group, " (", .cv_num(g$gap), ")", collapse = "; "), "."),
          paste0("Rows and columns that carry a price while they are not at ",
                 "a bound: their prices and levels are not yet consistent."))
    }
  }

  # values and prices that still move between two snapshots
  moving <- function(tb, key) {
    if (is.null(tb) || !nrow(tb)) return(NULL)
    tb <- tb[is.finite(tb$moved_prev) & tb$moved_prev >= .CV$moved &
               is.finite(tb$norm) & tb$norm > 0, , drop = FALSE]
    if (!nrow(tb)) return(NULL)
    tb$step <- tb$moved_prev * tb$norm
    tb <- tb[order(-tb$step), , drop = FALSE]
    tb <- utils::head(tb[tb$step >= 1e-3 * tb$step[1], , drop = FALSE], top)
    paste0(tb[[key]], " (", .cv_pct(tb$moved_prev), ")", collapse = "; ")
  }
  mv <- moving(res$variables, "variable")
  if (!is.null(mv)) {
    add("attention", "Values not settled", paste0(
      "Values that moved by more than ", .cv_pct(.CV$moved),
      " of their norm between the last two snapshots: ", mv, "."),
      paste0(
        "Either the solve had not reached them, or the optimum leaves them ",
        "free (equal-cost alternatives). Do not read them at this level of ",
        "detail; a small cost on one of the alternatives, or a fixed value, ",
        "removes the freedom."))
  }
  mp <- moving(res$equations, "equation")
  if (!is.null(mp)) {
    add("attention", "Prices not settled", paste0(
      "Duals that moved by more than ", .cv_pct(.CV$moved),
      " of their norm between the last two snapshots: ", mp, "."),
      "Do not use the prices of these rows; they need a tighter solve or a vertex solution.")
  }

  # the small constraints, one line each in the tables
  cn <- res$constraints
  if (!is.null(cn) && nrow(cn)) {
    cn$symbol <- .cv_symbol(cn$row)
    cn <- cn[cn$symbol != "eqObjective", , drop = FALSE]
    # a limit is a row with a bound other than zero, or a user constraint: a
    # row that defines a quantity (bound zero) is counted with its equation
    # group above. A zero limit of a user constraint is measured against the
    # largest limit of that constraint.
    bound <- pmax(abs(cn$lower), abs(cn$upper), 0, na.rm = TRUE)
    user <- grepl("^eqCns", cn$symbol)
    ref <- stats::ave(bound, cn$symbol, FUN = max)
    size <- ifelse(bound > 0, bound, ifelse(user, pmax(ref, 1), Inf))
    bad <- cn[is.finite(cn$violation) & abs(cn$violation) > .CV$violated * size,
              , drop = FALSE]
    if (nrow(bad)) {
      bad <- bad[order(-abs(bad$violation)), , drop = FALSE]
      add(if (optimal) "note" else "attention", "Small constraints", paste0(
        nrow(bad), " of ", sum(is.finite(size)), " listed limits are violated beyond ",
        .cv_num(.CV$violated, 1L), " of their bound: ",
        paste0(utils::head(bad$row, top), " (", .cv_num(utils::head(bad$violation, top)),
               ")", collapse = "; "),
        if (nrow(bad) > top) paste0("; and ", nrow(bad) - top, " more"), "."),
        "A limit that is not met changes what the scenario says: tighten the solve.")
    }
    dd <- abs(cn$dual - cn$dual_previous)
    loose <- cn[is.finite(dd) & dd > .CV$moved * pmax(abs(cn$dual), 1e-12), , drop = FALSE]
    if (nrow(loose)) {
      add("attention", "Small constraints", paste0(
        nrow(loose), " listed constraints changed their dual by more than ",
        .cv_pct(.CV$moved), " since the previous snapshot: ",
        paste(utils::head(loose$row, top), collapse = "; "),
        if (nrow(loose) > top) paste0("; and ", nrow(loose) - top, " more"), "."),
        "Their prices are not settled.")
    }
    pol <- cn[grepl("^eqCns", cn$symbol) & is.finite(cn$dual) & cn$dual != 0, , drop = FALSE]
    pol <- pol[!pol$row %in% loose$row & !pol$row %in% bad$row, , drop = FALSE]
    if (nrow(pol)) {
      add("note", "Small constraints", paste0(
        "Settled duals of user constraints: ",
        paste0(utils::head(pol$row, top), " ", .cv_num(utils::head(pol$dual, top), 4L),
               collapse = "; "),
        if (nrow(pol) > top) paste0("; and ", nrow(pol) - top, " more"), "."))
    }
  }

  # what moved most, by symbol
  mc <- res$moved_cols
  if (!is.null(mc) && nrow(mc)) {
    mc$symbol <- .cv_symbol(mc$column)
    mc <- mc[mc$symbol != "vObjective", , drop = FALSE]
    if (nrow(mc)) {
      n <- sort(table(mc$symbol), decreasing = TRUE)
      lead <- utils::head(n, 3L)
      big <- vapply(names(lead), function(s) {
        m <- mc[mc$symbol == s, , drop = FALSE]
        k <- which.max(abs(m$since_previous))
        paste0(s, " (", lead[[s]], " of the ", nrow(mc), " largest moves; ",
               m$column[k], " by ", .cv_num(m$since_previous[k]), " to ",
               .cv_num(m$last[k]), ")")
      }, character(1))
      add("note", "Movers", paste0(
        "Largest moves between the last two snapshots: ",
        paste(big, collapse = "; "), "."),
        paste0("Variables that keep trading against each other late in a ",
               "solve usually cost the same: see 'Values not settled'."))
    }
  }

  if (!length(out)) {
    return(data.frame(level = character(), topic = character(),
                      finding = character(), suggestion = character(),
                      stringsAsFactors = FALSE))
  }
  do.call(rbind, out)
}

#' @exportS3Method print convergence_check
print.convergence_check <- function(x, ...) {
  r <- x$run
  cat(.rule_line(paste0("check_convergence: ",
                        paste(stats::na.omit(c(r$scenario, r$run)), collapse = " / "))),
      "\n", sep = "")
  src <- switch(x$source,
    diagnostics = paste0(
      "diagnostics tables",
      if (!is.null(x$state$iteration)) paste0(", iteration ", .cv_int(x$state$iteration))),
    solution = "solution file, final point",
    log = "solver log only",
    x$source)
  key <- function(k, v) cat(formatC(paste0(k, ":"), width = -.SETTING_KEY_WIDTH), " ", v, "\n", sep = "")
  key("source", src)
  if (!is.na(r$solver %||% NA)) key("solver", r$solver)
  if (!is.na(r$rows %||% NA)) {
    key("size", paste0(.cv_int(r$rows), " rows, ", .cv_int(r$columns), " columns"))
  }
  for (k in names(x$where)) key(k, x$where[[k]])
  wrap <- function(txt, indent) {
    cat(strwrap(txt, width = max(40L, min(.RULE_WIDTH, getOption("width", 80L))),
                indent = indent, exdent = indent), sep = "\n")
  }
  f <- x$findings
  if (NROW(f)) {
    last <- ""
    for (k in seq_len(nrow(f))) {
      if (!identical(f$topic[k], last)) {
        cat(.rule_line(), "\n", sep = "")
        cat(f$topic[k], "\n", sep = "")
        last <- f$topic[k]
      }
      wrap(paste0(if (f$level[k] != "note") paste0("[", f$level[k], "] "), f$finding[k]), 2L)
      if (nzchar(f$suggestion[k])) wrap(paste0("-> ", f$suggestion[k]), 5L)
    }
  }
  if (length(x$notes)) {
    cat(.rule_line(), "\n", sep = "")
    for (n in x$notes) wrap(n, 0L)
  }
  cat(.rule_line(), "\n", sep = "")
  tb <- intersect(.CV_TABLES, names(x))
  tb <- tb[vapply(tb, function(k) NROW(x[[k]]) > 0L, logical(1))]
  if (length(tb)) {
    wrap(paste0("tables: ", paste0("$", tb, " (", vapply(tb, function(k) NROW(x[[k]]), integer(1)),
                                   ")", collapse = ", ")), 0L)
  }
  invisible(x)
}

# The parts a scenario report shows: the findings, the trend figure, the
# equation groups holding the primal residual, the residual by year, and one
# line on the source.
#' @noRd
.cv_report_parts <- function(x, top = 10L) {
  f <- x$findings
  findings <- if (NROW(f)) {
    data.frame(finding = paste0(f$topic, ifelse(f$level == "note", "",
                                               paste0(" [", f$level, "]")),
                                ": ", f$finding),
               suggestion = f$suggestion, stringsAsFactors = FALSE)
  }
  groups <- NULL
  if (!is.null(x$equations) && any(x$equations$res_max > .CV$zero, na.rm = TRUE)) {
    e <- x$equations[order(-x$equations$share), , drop = FALSE]
    e <- utils::head(e[which(e$res_max > .CV$zero), , drop = FALSE], top)
    groups <- data.frame(
      `equation group` = e$equation, rows = e$rows, residual = e$res,
      largest = e$res_max, `share, %` = round(100 * e$share, 1),
      check.names = FALSE, stringsAsFactors = FALSE)
  }
  years <- NULL
  if (!is.null(x$years) && nrow(x$years) > 1L) {
    years <- data.frame(year = x$years$year,
                        `primal residual` = x$years$primal_res,
                        check.names = FALSE, stringsAsFactors = FALSE)
    if (!isFALSE(x$state$duals_complete)) {
      years[["dual residual"]] <- x$years$dual_res
    }
  }
  note <- paste0(
    "Source: ",
    switch(x$source,
           diagnostics = paste0(
             "the diagnostics tables of the run",
             if (!is.null(x$state$iteration))
               paste0(" (iteration ", .cv_int(x$state$iteration), ")")),
           solution = "the solution file of the run (final point)",
           log = "the solver log", x$source),
    ". Residuals are absolute, in model units. ",
    paste(x$notes, collapse = " "),
    " `check_convergence()` returns every table.")
  list(findings = findings, plot = .cv_trend_plot(x), groups = groups,
       years = years, note = trimws(note))
}

# Residuals and gap against iteration, on a log scale. The solver's own
# figures when its log has them, the tables' otherwise.
#' @noRd
.cv_trend_plot <- function(x) {
  tr <- x$log_trend %||% x$trend
  if (is.null(tr) || nrow(tr) < 2L) return(NULL)
  gap <- if (!is.null(tr$gap)) abs(tr$gap) else abs(tr$primal_obj - tr$dual_obj)
  d <- rbind(
    data.frame(iteration = tr$iteration, series = "Primal residual", value = tr$primal_res),
    data.frame(iteration = tr$iteration, series = "Dual residual", value = tr$dual_res),
    data.frame(iteration = tr$iteration, series = "Gap", value = gap))
  d <- d[is.finite(d$value) & d$value > 0, , drop = FALSE]
  if (!nrow(d)) return(NULL)
  d$series <- factor(d$series, c("Primal residual", "Dual residual", "Gap"))
  ggplot2::ggplot(d, ggplot2::aes(.data$iteration, .data$value,
                                  colour = .data$series)) +
    ggplot2::geom_line(linewidth = 0.4) +
    ggplot2::scale_y_log10() +
    ggplot2::scale_x_continuous(labels = function(v) format(v, big.mark = ",",
                                                            scientific = FALSE)) +
    ggplot2::scale_colour_manual(values = c("Primal residual" = "#1F497D",
                                            "Dual residual" = "#C0504D",
                                            "Gap" = "#7F7F7F")) +
    ggplot2::labs(x = "iteration", y = NULL, colour = NULL) +
    theme_energyRt() +
    ggplot2::theme(legend.position = "bottom")
}

# The source a report reads: the solution file is decoded only when the run
# is small enough for that to take seconds.
#' @noRd
.cv_report_source <- function(scen, run = NULL, max_mb = 64) {
  dir <- tryCatch(.cv_dir(scen, run), error = function(e) NULL)
  if (is.null(dir)) return("diagnostics")
  mb <- file.size(fp(dir, "model_row_index.parquet")) / 2^20
  if (isTRUE(mb <= max_mb)) "auto" else "diagnostics"
}

# What a report render is keyed on: the files the section is read from.
#' @noRd
.cv_key <- function(scen, run = NULL) {
  dir <- tryCatch(.cv_dir(scen, run), error = function(e) NULL)
  if (is.null(dir)) return(list(convergence = ""))
  f <- c(fp(dir, "diagnostics", "state.json"), fp(dir, "solver.log"),
         fp(dir, c("model.sol", "model.sol.gz")))
  i <- file.info(f[file.exists(f)])
  list(convergence = paste(basename(rownames(i)), i$size,
                           format(i$mtime, "%Y%m%d%H%M%S"), collapse = "|"))
}

# The same tables from the solution file of a run on the matrix route --------

# Equations with at most this many rows are listed row by row.
.CV_SMALL_ROWS <- 64L

# The stored solution of a run folder, or NULL when the folder has none.
#' @noRd
.cv_solution_file <- function(dir) {
  f <- fp(dir, c("model.sol", "model.sol.gz"))
  f <- f[file.exists(f)]
  idx <- fp(dir, c("model_row_index.parquet", "model_col_index.parquet",
                   "model_codes.csv"))
  if (!length(f) || !all(file.exists(idx))) return(NULL)
  f[1]
}

# Residuals of the final point, from the solver's own solution file and the
# index files of the matrix: no iterate history, so nothing on what moved.
#
# Primal residual of a row: its activity outside its bounds. Dual residual of
# a column: the part of its reduced cost that its bounds do not allow (the
# model is a minimisation). `gap`: |price| times the distance to the nearest
# bound, which is zero at an optimum, for rows and for columns.
#
# A solver that writes no row activity gives the primal side only with
# `matrix = TRUE`, which reads the matrix once and forms A x.
#' @noRd
.cv_from_solution <- function(dir, matrix = FALSE, top = 30L) {
  sol <- .cv_solution_file(dir)
  if (is.null(sol)) return(NULL)
  if (!requireNamespace("multimod", quietly = TRUE)) {
    stop("check_convergence(source = \"solution\") needs the multimod package.",
         call. = FALSE)
  }
  args <- list(sol, index_dir = dir, format = "parquet", require_optimal = FALSE)
  if ("substituted" %in% names(formals(multimod::read_mps_solution))) {
    args$substituted <- "defer"
  }
  s <- do.call(multimod::read_mps_solution, args)
  codes <- attr(s$primal, "codes") %||% attr(s$dual, "codes")
  dims <- attr(s$primal, "dim_names")
  ipos <- paste0("i", 1:6)
  res <- list(source = "solution", notes = character(),
              state = list(named = TRUE))

  # columns of the matrix
  cl <- data.table::as.data.table(s$primal)
  ci <- data.table::as.data.table(s$col_index)
  # an index without `jred` / `ired` is of a matrix written with every
  # column and row
  cl[, jred := if ("jred" %in% names(ci)) ci$jred[match(cl$j, ci$j)] else cl$j]
  cl <- cl[!is.na(jred)]
  has_rc <- any(is.finite(cl$reduced_cost))

  # rows of the matrix, and rows written as a bound on one column
  rw <- data.table::as.data.table(s$dual)
  ri <- data.table::as.data.table(s$row_index)
  k <- match(rw$i, ri$i)
  rw[, ired := if ("ired" %in% names(ri)) ri$ired[k] else rw$i]
  rw[, bcol := if ("bcol" %in% names(ri)) ri$bcol[k] else NA_integer_]
  rw <- rw[!is.na(ired) | !is.na(bcol)]
  rm(s, ci, ri)

  if (isTRUE(matrix) && !all(is.finite(rw$value[!is.na(rw$ired)]))) {
    ax <- .cv_row_activity(dir, cl, rw)
    if (is.null(ax)) {
      res$notes <- c(res$notes, paste0(
        "`matrix = TRUE`: the run folder has no model.mps or model.mps.gz, ",
        "so row activities could not be formed."))
    } else {
      rw[!is.na(ired), value := ax]
    }
  }
  has_act <- any(is.finite(rw$value))
  has_dual <- any(is.finite(rw$marginal))
  res$state$duals_complete <- has_rc && has_dual
  if (!has_act) {
    res$notes <- c(res$notes, paste0(
      "The solution file has no row activities (this solver does not write ",
      "them): the primal side needs `matrix = TRUE`."))
  }
  if (!has_rc || !has_dual) {
    res$notes <- c(res$notes, paste0(
      "The solution file has no duals or reduced costs: the dual side needs ",
      "a solve with `duals = TRUE` on a solver that returns them."))
  }
  if (!has_act && !has_rc) return(res)

  label <- function(d) {
    lab <- if (is.null(d$i1)) "" else {
      ifelse(is.na(d$i1), "", sub("_.*$", "", codes[d$i1]))
    }
    trimws(paste(d$symbol, lab))
  }
  full_name <- function(d) {
    m <- vapply(intersect(ipos, names(d)), function(p) codes[d[[p]]],
                character(nrow(d)))
    m <- matrix(m, nrow = nrow(d))
    mem <- apply(m, 1L, function(z) paste(z[!is.na(z)], collapse = ","))
    ifelse(nzchar(mem), paste0(d$symbol, "(", mem, ")"), as.character(d$symbol))
  }
  near <- function(v, lo, up) {
    d <- pmin(ifelse(is.finite(lo), abs(v - lo), Inf),
              ifelse(is.finite(up), abs(v - up), Inf))
    ifelse(is.finite(d), d, 0)
  }
  nz <- function(x) ifelse(is.finite(x), x, 0)

  # rows
  rw[, `:=`(lower = ifelse(sense == "<=", -Inf, rhs),
            upper = ifelse(sense == ">=", Inf, rhs))]
  rw[, pres := nz(value - pmin(pmax(value, lower), upper))]
  rw[, gapv := nz(abs(marginal) * near(value, lower, upper))]
  rw[, group := label(rw)]
  eq <- rw[, .(rows = .N, res = sqrt(sum(pres^2)), res_max = max(abs(pres)),
               norm = sqrt(sum(nz(marginal)^2)), norm_max = max(abs(nz(marginal))),
               gap = sum(gapv)), by = .(equation = group)]
  tot <- sum(eq$res^2)
  eq[, share := if (tot > 0) res^2 / tot else 0]
  eq[, `:=`(moved_prev = NA_real_, moved_first = NA_real_)]
  res$equations <- as.data.frame(eq[order(-res), .(
    equation, rows, res, res_max, share, norm, norm_max, moved_prev,
    moved_first, gap)])

  # columns
  cl[, dres := nz(data.table::fifelse(
    is.finite(lo) & is.finite(up), 0,
    data.table::fifelse(is.finite(lo), pmin(reduced_cost, 0),
                        data.table::fifelse(is.finite(up), pmax(reduced_cost, 0),
                                            reduced_cost))))]
  cl[, gapv := nz(abs(reduced_cost) * near(value, lo, up))]
  cl[, group := label(cl)]
  va <- cl[, .(columns = .N, res = sqrt(sum(dres^2)), res_max = max(abs(dres)),
               norm = sqrt(sum(nz(value)^2)), norm_max = max(abs(nz(value))),
               gap = sum(gapv)), by = .(variable = group)]
  tot <- sum(va$res^2)
  va[, share := if (tot > 0) res^2 / tot else 0]
  va[, `:=`(moved_prev = NA_real_, moved_first = NA_real_)]
  res$variables <- as.data.frame(va[order(-res), .(
    variable, columns, res, res_max, share, norm, norm_max, moved_prev,
    moved_first, gap)])

  # years: the declared position for a variable; for an equation, the one
  # position whose members are all years
  ypos <- vapply(dims, function(z) match("year", z), integer(1))
  cl[, ycode := NA_integer_]
  for (sy in intersect(names(ypos)[!is.na(ypos)], unique(cl$symbol))) {
    p <- ipos[ypos[[sy]]]
    if (p %in% names(cl)) cl[symbol == sy, ycode := .SD[[p]]]
  }
  ycodes <- unique(stats::na.omit(cl$ycode))
  rw[, ycode := NA_integer_]
  for (sy in unique(rw$symbol)) {
    d <- rw[symbol == sy, intersect(ipos, names(rw)), with = FALSE]
    hit <- vapply(d, function(z) {
      z <- z[!is.na(z)]
      length(z) > 0L && all(z %in% ycodes)
    }, logical(1))
    if (sum(hit) == 1L) rw[symbol == sy, ycode := .SD[[names(d)[which(hit)]]]]
  }
  yr <- merge(
    rw[, .(primal_res = sqrt(sum(pres^2))), by = .(ycode)],
    cl[, .(dual_res = sqrt(sum(dres^2))), by = .(ycode)],
    by = "ycode", all = TRUE)
  yr[, year := ifelse(is.na(ycode), "(none)", codes[ycode])]
  res$years <- as.data.frame(yr[order(is.na(ycode) == FALSE, year), .(
    year, primal_res = nz(primal_res), dual_res = nz(dual_res))])

  # the worst rows and columns, and the small equations row by row
  wr <- utils::head(rw[pres != 0][order(-abs(pres))], top)
  if (nrow(wr)) {
    res$worst_rows <- data.frame(
      row = full_name(wr), primal_res = wr$pres, activity = wr$value,
      lower = ifelse(is.finite(wr$lower), wr$lower, NA_real_),
      upper = ifelse(is.finite(wr$upper), wr$upper, NA_real_),
      dual = wr$marginal, stringsAsFactors = FALSE)
  }
  wc <- utils::head(cl[dres != 0][order(-abs(dres))], top)
  if (nrow(wc)) {
    res$worst_cols <- data.frame(
      column = full_name(wc), dual_res = wc$dres, value = wc$value,
      lower = ifelse(is.finite(wc$lo), wc$lo, NA_real_),
      upper = ifelse(is.finite(wc$up), wc$up, NA_real_),
      reduced_cost = wc$reduced_cost, stringsAsFactors = FALSE)
  }
  n_sym <- rw[, .N, by = .(symbol)]
  sm <- rw[symbol %in% n_sym$symbol[n_sym$N <= .CV_SMALL_ROWS]]
  sm <- utils::head(sm, 2000L)
  if (nrow(sm)) {
    res$constraints <- data.frame(
      row = full_name(sm),
      lower = ifelse(is.finite(sm$lower), sm$lower, NA_real_),
      upper = ifelse(is.finite(sm$upper), sm$upper, NA_real_),
      activity = sm$value, violation = sm$pres, dual = sm$marginal,
      dual_previous = NA_real_, dual_first = NA_real_,
      stringsAsFactors = FALSE)
  }
  if (!has_act) res$equations$res <- res$equations$res_max <- NA_real_
  res
}

# A x for the rows of the matrix, in the order of `rw[!is.na(ired)]`. The
# matrix numbers its rows and columns in the order of `ired` and `jred`.
# NULL when the run folder holds no matrix.
#' @noRd
.cv_row_activity <- function(dir, cl, rw) {
  f <- fp(dir, c("model.mps", "model.mps.gz"))
  f <- f[file.exists(f)]
  if (!length(f)) return(NULL)
  f <- f[1]
  if (grepl("\\.gz$", f)) {
    tmp <- tempfile("cv_mps_", fileext = ".mps")
    on.exit(unlink(tmp), add = TRUE)
    inp <- gzfile(f, "rb")
    out <- file(tmp, "wb")
    repeat {
      b <- readBin(inp, "raw", 2^24)
      if (!length(b)) break
      writeBin(b, out)
    }
    close(inp)
    close(out)
    f <- tmp
  }
  sec <- .mps_sections(f)
  rows <- .mps_section(f, sec, "ROWS")
  obj_name <- rows$V2[rows$V1 == "N"][1]
  a <- .mps_columns(f, sec, obj_name)
  a <- a[!a$obj & !is.na(a$i) & !is.na(a$j)]
  x <- cl$value[order(cl$jred)]
  x[!is.finite(x)] <- 0
  m <- sum(!is.na(rw$ired))
  ax <- numeric(m)
  s <- a[, .(v = sum(val * x[j + 1L])), by = .(i)]
  ax[s$i + 1L] <- s$v
  ax[rank(rw$ired[!is.na(rw$ired)], ties.method = "first")]
}

utils::globalVariables(c(
  "jred", "ired", "bcol", "value", "marginal", "sense", "rhs", "lower",
  "upper", "pres", "dres", "gapv", "group", "equation", "variable", "share",
  "moved_prev", "moved_first", "gap", "norm", "norm_max", "res_max", "lo",
  "up", "reduced_cost", "ycode", "symbol", "year", "primal_res", "dual_res",
  "val", "j", "i", "v", "columns", "rows"))
