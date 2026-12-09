# Solving the matrix on a solve service (`service = "multimod.cloud"`).
#
# The matrix route as before -- multimod writes the matrix, energyRt decodes the
# solution into `output/` -- with the solve itself sent to the multimod.cloud
# GPU queue instead of `multimod::solve_mps()`. The transport is the 'mmcloud'
# package, which is NOT a declared dependency: it is not public yet, so it is
# looked up at run time and every route that needs it checks first, before any
# work is done (`.check_service_ready()`, called with the preset checks).
#
# Nothing here names mmcloud statically -- no `mmcloud::`, no Suggests entry --
# so R CMD check and an install without it are unaffected; a preset that needs
# it says so when it is chosen, not when the solve is half done.

.SERVICES <- c("multimod.cloud")

# The functions of the not-yet-public transport, looked up by name.
.mmcloud_fun <- function(name) getExportedValue("mmcloud", name)

# Installed, and recent enough to carry the queue and the solver choice: an
# older mmcloud has the package name and none of the functions.
#' @noRd
.mmcloud_available <- function() {
  requireNamespace("mmcloud", quietly = TRUE) &&
    exists("cloud_solve_mps", envir = asNamespace("mmcloud"), inherits = FALSE) &&
    "solver" %in% names(formals(get("cloud_solve_mps", envir = asNamespace("mmcloud"))))
}

#' @noRd
.need_mmcloud <- function(what) {
  if (!.mmcloud_available()) {
    stop(what, " needs the 'mmcloud' package with multimod.cloud support. ",
         "It is not public yet; it comes with a multimod.cloud account that ",
         "has GPU solving granted.", call. = FALSE)
  }
  if (is.null(.mmcloud_fun("get_mmc_token")())) {
    stop(what, " needs a multimod.cloud API token: create one on your account ",
         "page and set MULTIMOD_CLOUD_TOKEN in .Renviron.", call. = FALSE)
  }
  invisible(TRUE)
}

# Called with the preset checks at the start of a solve: a missing transport or
# token stops the run before the model is written, not after.
#' @noRd
.check_service_ready <- function(s) {
  svc <- if (is.list(s)) s$service else NULL
  if (is.null(svc)) return(invisible())
  if (!svc %in% .SERVICES) {
    stop("solver preset '", s$name %||% "?", "': unknown service '", svc,
         "'. Known: ", paste(.SERVICES, collapse = ", "), ".", call. = FALSE)
  }
  .need_mmcloud(paste0("solver preset '", s$name %||% svc, "'"))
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
  for (o in c("infeasibility_detection", "strict_infeasibility")) {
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
# new model, and is sent.
#' @noRd
.mm_service_solve <- function(mps, dir, a, verbose = TRUE) {
  .need_mmcloud(paste0("the ", a$service, " solve"))
  handle <- fp(dir, "cloud_job.yml")
  resume <- file.exists(handle) && file.mtime(handle) >= file.mtime(mps)
  ctl <- a$control %||% list()
  # A job that ends without a solution (cancelled, failed, nothing written) is
  # an outcome, reported like an infeasible solve; only transport errors stop.
  unsolved <- function(e) {
    msg <- conditionMessage(e)
    if (!startsWith(msg, "multimod.cloud returned no solution")) stop(e)
    warning(msg, call. = FALSE)
    list(status_message = paste("not solved:", sub("^[^:]*: ", "", msg)),
         objective = NA_real_, sol_file = NA_character_, run_time = NA_real_)
  }
  r <- tryCatch(if (resume) {
    if (verbose) .cat("  resuming the job recorded in cloud_job.yml\n")
    .mmcloud_fun("cloud_collect")(dir, poll = a$service_poll %||% 15,
                                  max_wait = a$service_max_wait %||% Inf,
                                  echo = verbose)
  } else {
    .mmcloud_fun("cloud_solve_mps")(
      mps, dir = dir, solver = a$solver, params = .service_params(ctl),
      time_limit = ctl$time_limit %||% 3600,
      urgency = a$service_urgency %||% "normal",
      label = a$label %||% basename(dir), sol_name = "model.sol.gz",
      wait = TRUE, poll = a$service_poll %||% 15,
      max_wait = a$service_max_wait %||% Inf, echo = verbose)
  }, error = unsolved)
  # the shape multimod::solve_mps() returns, so the decode that follows is the
  # same for every place a matrix is solved, plus the solver the service ran
  list(status_message = r$status_message, objective = r$objective,
       sol_file = r$sol_file, run_time = r$run_time, solver = r$solver %||% "cuopt")
}
