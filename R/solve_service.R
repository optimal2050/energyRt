# Solving the matrix on a solve service (`service = "default"`, or any place
# mmcloud can send a matrix; see `mmcloud::cloud_services()`).
#
# The matrix route as before -- multimod writes the matrix, energyRt decodes the
# solution into `output/` -- with the solve itself sent to the service instead
# of `multimod::solve_mps()`. Which services exist, what they need and what
# their settings (`service_args`) mean is mmcloud's business: energyRt passes
# them on and names none of them. The transport is the 'mmcloud'
# package, which is NOT a declared dependency: it is not public yet, so it is
# looked up at run time and every route that needs it checks first, before any
# work is done (`.check_service_ready()`, called with the preset checks).
#
# Nothing here names mmcloud statically -- no `mmcloud::`, no Suggests entry --
# so R CMD check and an install without it are unaffected; a preset that needs
# it says so when it is chosen, not when the solve is half done.

# The functions of the not-yet-public transport, looked up by name.
.mmcloud_fun <- function(name) getExportedValue("mmcloud", name)

# Installed, and recent enough to check a service: an older mmcloud has the
# package name and not these functions.
#' @noRd
.mmcloud_available <- function() {
  requireNamespace("mmcloud", quietly = TRUE) &&
    all(c("cloud_solve_mps", "cloud_service_ready") %in%
          getNamespaceExports("mmcloud"))
}

# mmcloud there, the service one it knows, and its token set -- mmcloud says
# what is missing, in its own words. Returns the name mmcloud resolves the
# service to ("default" is its choice), or the name given when it reports none.
#' @noRd
.need_mmcloud <- function(what, service) {
  if (!.mmcloud_available()) {
    stop(what, " needs the 'mmcloud' package with solve-service support. ",
         "It is not public yet; it comes with an account that has GPU solving ",
         "granted.", call. = FALSE)
  }
  r <- tryCatch(.mmcloud_fun("cloud_service_ready")(service),
                error = function(e) stop(what, ": ", conditionMessage(e), call. = FALSE))
  invisible(if (is.character(r) && length(r) == 1L) r else service)
}

# The service as a run shows it: the name the solve reports, else the one on
# the preset, with "default" (mmcloud's choice, not yet known) spelled out.
#' @noRd
.service_label <- function(service, r = NULL) {
  r$service %||% if (identical(service, "default")) "solve service" else service
}

# Called with the preset checks at the start of a solve: a missing transport or
# token stops the run before the model is written, not after.
#' @noRd
.check_service_ready <- function(s) {
  svc <- if (is.list(s)) s$service else NULL
  if (is.null(svc)) return(invisible())
  .need_mmcloud(paste0("solver preset '", s$name %||% svc, "'"), svc)
}

# The service's checks that stop a solve early, named on the preset as
# `watchdog`: on unless the preset leaves "infeasibility" out, so only the
# switch-off travels (FALSE) and an unset preset sends nothing.
#' @noRd
.service_watchdog <- function(s) {
  if (!"watchdog" %in% names(s)) return(NULL)
  w <- as.character(unlist(s$watchdog))
  bad <- setdiff(w, "infeasibility")
  if (length(bad)) {
    stop("solver preset '", s$name %||% "?", "': unknown watchdog ",
         paste0("'", bad, "'", collapse = ", "), "; known: 'infeasibility'.",
         call. = FALSE)
  }
  if ("infeasibility" %in% w) NULL else FALSE
}

# Rounds a preset asks for: `rounds` time-limited rounds, each continuing the
# last on the GPU that ran it. 1 (or unset) sends nothing.
#' @noRd
.service_rounds <- function(s) {
  r <- s$rounds
  if (!length(r) || all(is.na(r))) return(NULL)
  r <- suppressWarnings(as.integer(r))
  if (length(r) != 1L || is.na(r) || r < 1L || r > 24L) {
    stop("solver preset '", s$name %||% "?", "': `rounds` must be a whole number ",
         "from 1 to 24.", call. = FALSE)
  }
  if (r > 1L) r
}

# Whether the run asked for duals: `solve_scenario(duals = )`, kept in its record.
#' @noRd
.service_wants_duals <- function(dir) {
  du <- tryCatch(yaml::read_yaml(fp(dir, "run.yml"))$duals, error = function(e) NULL)
  length(du) > 0 && !identical(du, FALSE)
}

# The numbers of the run's matrix check (write_model()), for the service's
# solve statistics: scalars only, the names the service keeps.
#' @noRd
.service_client_stats <- function(dir) {
  f <- fp(dir, "matrix_check.yml")
  if (!file.exists(f)) return(NULL)
  x <- tryCatch(yaml::read_yaml(f), error = function(e) NULL)
  if (!is.list(x)) return(NULL)
  x <- x[vapply(x, function(v) is.numeric(v) && length(v) == 1L && is.finite(v), logical(1))]
  if (length(x)) x
}

# The GPU a preset asks for: `min_vram_gb` (GB) and/or `gpu_class` ("V1" any
# card, "V2" above 16 GB, "V3" above 48 GB, ...). Either replaces the service's
# estimate from the matrix size. NA or absent leaves the choice to the service.
#' @noRd
.service_gpu <- function(s) {
  out <- list()
  v <- s$min_vram_gb
  if (length(v) && !all(is.na(v))) {
    v <- suppressWarnings(as.numeric(v))
    if (length(v) != 1L || is.na(v) || v <= 0) {
      stop("solver preset '", s$name %||% "?", "': `min_vram_gb` must be a ",
           "number of GB above 0, or NA to leave it to the service.", call. = FALSE)
    }
    out$min_vram_gb <- v
  }
  g <- s$gpu_class
  if (length(g) && !all(is.na(g))) {
    g <- toupper(as.character(g))
    if (length(g) != 1L || !grepl("^V[1-7]$", g)) {
      stop("solver preset '", s$name %||% "?", "': `gpu_class` must be one of ",
           "\"V1\" (any card) to \"V7\", or NA to leave it to the service.",
           call. = FALSE)
    }
    out$gpu_class <- g
  }
  if (length(out)) out
}

# cuOpt settings in the Python parameter names the service's workers take.
# The same control fields as a local solve; `gpu_solver_options` is read as
# `--name value` pairs, as multimod reads it for the Python interface. Local
# settings (WSL user, CLI path, log file, warm start) do not travel, and the
# time limit is a field of the job, not a parameter. Only what is set is sent:
# the rest is the service's to choose.
#' @noRd
.service_params <- function(control) {
  p <- list()
  if (!is.null(control$method)) p$method <- as.integer(control$method)
  if (!is.null(control$presolve)) p$presolve <- as.integer(control$presolve)
  for (o in c("infeasibility_detection", "strict_infeasibility",
              "infeasibility_watchdog")) {
    if (!is.null(control[[o]])) p[[o]] <- isTRUE(control[[o]])
  }
  if (!is.null(control$options)) {
    tok <- unlist(strsplit(paste(control$options, collapse = " "), "[[:space:]]+"))
    tok <- tok[nzchar(tok)]
    if (length(tok) %% 2L) {
      stop("gpu_solver_options must be `--name value` pairs: ",
           paste(tok, collapse = " "), call. = FALSE)
    }
    for (i in seq(1L, length(tok), by = 2L)) {
      v <- tok[i + 1L]
      num <- suppressWarnings(as.numeric(v))
      p[[gsub("-", "_", sub("^--", "", tok[i]))]] <-
        if (v %in% c("true", "false")) v == "true" else if (!is.na(num)) num else v
    }
  }
  p
}

# Send the matrix and wait for the solution, or -- when this directory already
# holds the handle of a job sent for THIS matrix -- collect that job instead of
# sending it again. That is what makes `mm_run(dir)` a resume: a session that
# ended during the wait loses nothing. A matrix written after the handle is a
# new model, and is sent. `continue` goes on from it: a new round of the recorded
# job from the matrix the service holds, or the matrix sent again when the
# service no longer keeps it; with no job recorded it is simply sent.
#' @noRd
.mm_service_solve <- function(mps, dir, a, verbose = TRUE, continue = FALSE) {
  .need_mmcloud(paste0("the ", .service_label(a$service), " solve"), a$service)
  handle <- fp(dir, "cloud_job.yml")
  recorded <- file.exists(handle) && file.mtime(handle) >= file.mtime(mps)
  ctl <- a$control %||% list()
  poll <- a$service_poll %||% 15
  max_wait <- a$service_max_wait %||% Inf
  # A job that ends without a solution (cancelled, failed, nothing written), or
  # that the service refused or failed, is an outcome: reported like an
  # infeasible solve, the written model kept for sending again. mmcloud classes
  # both; anything else (a failure of R itself) stops.
  unsolved <- function(e) {
    if (!inherits(e, c("mmcloud_unsolved", "mmcloud_service_error"))) stop(e)
    msg <- conditionMessage(e)
    warning(msg, call. = FALSE)
    why <- if (inherits(e, "mmcloud_unsolved")) sub("^[^:]*: ", "", msg) else msg
    list(status_message = paste("not solved:", why),
         objective = NA_real_, sol_file = NA_character_, run_time = NA_real_,
         service = NULL)
  }
  send <- function() {
    args <- list(
      mps, dir = dir, service = a$service, solver = a$solver,
      params = .service_params(ctl), time_limit = ctl$time_limit %||% 3600,
      urgency = a$service_urgency %||% "normal",
      label = a$label %||% basename(dir), sol_name = "model.sol.gz",
      wait = TRUE, poll = poll, max_wait = max_wait, echo = verbose,
      # the size lets the service choose a GPU the matrix fits
      nnz = a$size$nnz, n_rows = a$size$n_rows, n_cols = a$size$n_cols,
      rounds = a$service_rounds, client_stats = .service_client_stats(dir),
      # the duals the run asked for (`duals = `, in its record) come back
      # beside the solution, where the decode reads them
      duals = if (.service_wants_duals(dir)) TRUE,
      # the solver state kept at the end, for a later start from the solved
      # point (`keep_state` on the preset)
      keep_state = if (isTRUE(a$service_keep_state)) TRUE,
      # per-equation diagnostics, named from the matrix index beside it; on
      # unless switched off (a `solve.yml` without the entry asks for them)
      diagnostics = if (!isFALSE(a$service_diagnostics)) TRUE,
      index_dir = if (!isFALSE(a$service_diagnostics)) dir)
    # the preset's GPU, then `service_args`, which is the service's own
    # vocabulary and has the last word
    extra <- c(a$service_gpu, a$service_args)
    args[names(extra)] <- extra
    do.call(.mmcloud_fun("cloud_solve_mps"), args[!vapply(args, is.null, logical(1))])
  }
  # Again: a new round of the recorded job, from the matrix the service holds,
  # so nothing is uploaded; sent again when the service no longer keeps it (410).
  again <- function() {
    if (verbose) .cat("  solving the matrix the service holds again\n")
    tryCatch(
      do.call(.mmcloud_fun("cloud_continue"), c(list(
        dir, wait = TRUE, poll = poll, max_wait = max_wait, echo = verbose),
        a$service_gpu)),
      mmcloud_service_error = function(e) {
        if (!identical(as.integer(e$status), 410L)) stop(e)
        if (verbose) .cat("  the service no longer keeps the matrix: sending it again\n")
        send()
      })
  }
  r <- tryCatch(if (recorded && isTRUE(continue)) {
    again()
  } else if (recorded) {
    if (verbose) .cat("  resuming the job recorded in cloud_job.yml\n")
    .mmcloud_fun("cloud_collect")(dir, poll = poll, max_wait = max_wait, echo = verbose)
  } else {
    send()
  }, error = unsolved)
  # the shape multimod::solve_mps() returns, so the decode that follows is the
  # same for every place a matrix is solved, plus the solver the service ran
  list(status_message = r$status_message, objective = r$objective,
       sol_file = r$sol_file, run_time = r$run_time, solver = r$solver %||% "cuopt",
       service = r$service)
}
