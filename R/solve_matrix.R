# Solving the model through an MPS matrix (`backend = "mm"`).
#
# The matrix is a file in the solver directory, written by multimod during the
# write phase (`lang = "mm"`) or by Pyomo's writer here (`lang = "PYOMO"`). It is
# solved by `multimod::solve_mps()` -- HiGHS in this process or through Julia,
# cuOpt on this machine or in WSL -- or sent to a solve service (`service`,
# R/solve_service.R), and the solution is decoded into `<solver.dir>/output/`
# so `read_solution()` is unchanged. Which solver and where come from the
# preset (`mm_solver`, `where`, `service`); running it lives in multimod, the
# transport to a service in mmcloud.

.solve_matrix <- function(arg, scen) {
  .need_multimod("a matrix solver preset (backend = 'mm')")
  s <- scen@settings@solver
  .reject_legacy_solver_fields(s)
  writer <- .matrix_writer(s)
  mps <- switch(writer,
    mm = .mm_matrix_file(arg$solver.dir),
    .write_matrix_script(arg, scen, writer))
  a <- .mm_solve_args(s, arg$solver.dir, scen@name)
  if (isTRUE(arg$continue) && is.null(a$service)) {
    stop("continue = TRUE is for a run solved on a solve service; this ",
         "preset solves on this machine.", call. = FALSE)
  }

  # multimod resolves Julia itself; a path set through energyRt's options is
  # handed over for this call
  jpath <- get_julia_path()
  if (identical(a$solver, "julia_highs") && !is.null(jpath) && nzchar(jpath)) {
    op <- options(multimod.julia_path = fp(jpath, "julia"))
    on.exit(options(op), add = TRUE)
  }

  # a service reports the job (level 1) and the solver's log lines (level 2)
  level <- if (!isTRUE(arg$verbose)) 0L else if (isVerbose(2)) 2L else
    if (isVerbose(1)) 1L else 0L
  t_solve <- Sys.time()
  r <- if (!is.null(a$service)) {
    .mm_service_solve(mps, arg$solver.dir, a, verbose = level,
                      continue = isTRUE(arg$continue))
  } else {
    ctl <- .mm_log_default(a$control, arg$solver.dir, a$solver, a$log)
    if (level >= 1L && !is.null(ctl$log_file)) {
      .cat("  solver log: ", .show_path(ctl$log_file), "\n")
    }
    multimod::solve_mps(mps, sol_file = a$sol_file, control = ctl,
                        require_optimal = FALSE, verbose = isVerbose(2),
                        solver = a$solver, where = a$where)
  }
  if (level >= 1L) {
    .cat("  ", a$solver, " (",
         if (!is.null(a$service)) .service_label(a$service, r) else a$where,
         "): ", r$status_message,
         ", objective ", format(r$objective, digits = 10),
         ", ", .act_secs(t_solve), "\n")
  }
  # every writer leaves index tables beside the matrix: multimod's place the
  # solution by position, Pyomo's and JuMP's carry each label and place it by name
  #
  # A verdict with no values -- infeasible, unbounded -- is an answer, and the
  # solution file then carries a status and no primal section, which the
  # decoder reads as a truncated file. The status is reported with the run.
  has <- .mm_has_values(r)
  if (has) {
    .mm_decode_solution(arg$solver.dir, r$sol_file, solver = .mm_sol_format(a, r),
                        verbose = isTRUE(arg$verbose))
  } else if (isTRUE(arg$verbose)) {
    .cat(paste0("  no solution to decode (", r$status_message, ")\n"))
  }
  # The matrix is the largest file of a run (a full-year model's is several
  # GB) and is not read once the solution is decoded, but it is what solves the
  # run again without writing it again. So it stays, gzipped: ~7 times smaller,
  # and read as it is by mm_run(), the solvers and the cloud upload. A cloud
  # solve has made the archive already. `keep_mps` (or `cloud_reuse_matrix`)
  # keeps the plain file too, and a solve that produced nothing keeps it as it
  # is, to be tried again.
  if (has && !isTRUE(s$keep_mps) && !isTRUE(s$cloud_reuse_matrix) &&
      file.exists(mps)) {
    gz <- paste0(mps, ".gz")
    if (!file.exists(gz) || file.mtime(gz) < file.mtime(mps)) {
      if (isTRUE(arg$verbose)) .cat("  compressing the matrix (model.mps.gz)\n")
      .gzip_file(mps, gz)
    }
    unlink(mps)
  }
  # no values: the caller reports the verdict and does not read a solution
  if (has) 0L else structure(0L, unsolved = as.character(r$status_message %||% "not solved"))
}

# gzip a file in blocks, so a matrix larger than memory is fine. Written to a
# temporary name and renamed when complete: a half-written archive must never
# stand in for the matrix it replaces.
#' @noRd
.gzip_file <- function(src, dest, level = 6L, block = 64L * 1024L^2) {
  tmp <- paste0(dest, ".part")
  on.exit(unlink(tmp), add = TRUE)
  inp <- file(src, "rb")
  on.exit(close(inp), add = TRUE)
  out <- gzfile(tmp, "wb", compression = level)
  repeat {
    b <- readBin(inp, "raw", block)
    if (!length(b)) break
    writeBin(b, out)
  }
  close(out)
  if (!file.rename(tmp, dest)) {
    stop("could not write ", dest, call. = FALSE)
  }
  invisible(dest)
}

# Who wrote the matrix decides how it is produced: multimod writes it in the
# write phase with positional names; Pyomo and JuMP write it by running the
# model script, whose hook names it and writes the index tables.
.matrix_writer <- function(s) {
  lang <- s$lang %||% ""
  if (identical(toupper(lang), "PYOMO")) return("pyomo")
  if (identical(toupper(lang), "JUMP")) return("julia")
  if (any(grepl("^(mm|multimod)$", lang, ignore.case = TRUE))) return("mm")
  stop("A matrix solver preset needs a matrix written by multimod (lang = 'mm'), ",
       "Pyomo (lang = 'PYOMO') or JuMP (lang = 'JuMP'). Got lang = ", lang, ".",
       call. = FALSE)
}

# The files each script writer leaves: the index format is what the language
# writes natively (pyarrow: parquet; Arrow.jl: IPC).
.matrix_writer_files <- function(writer) {
  ext <- c(pyomo = "parquet", julia = "arrow")[[writer]]
  c("model.mps", paste0("model_col_index.", ext), paste0("model_row_index.", ext))
}

# The preset as `multimod::solve_mps()` arguments. Pure, so the mapping can be
# checked without a solver. Settings stored by earlier versions (`mm_engine`,
# `backend = "mmcloud"`) map to the same solver and place.
#' Solve a written matrix in its own process
#'
#' @description
#' Solves the `model.mps` of a run directory and decodes it into `output/`,
#' taking the solver, the machine and the control options from the `solve.yml`
#' that the write phase leaves beside the matrix. This is what
#' `solve_scenario(wait = FALSE)` launches with `Rscript`, and what to run by
#' hand to solve a staged model out of band:
#'
#' ```
#' Rscript --vanilla solve.R        # the driver written beside the matrix
#' ```
#'
#' Nothing is carried over from the session that wrote the matrix -- the
#' directory is the whole input -- so the solve does not sit on top of the
#' build's heap. The process uses the INSTALLED energyRt, which need not be the
#' one that wrote the matrix.
#'
#' @param dir the run directory, holding `model.mps` and `solve.yml`.
#' @param verbose print the stages and the solver's progress.
#' @param stream solve in a process of its own and print the solver's log as it
#'   is written, which is the only live view of a HiGHS solve -- the `highs`
#'   package surfaces none of the solver's own output. `FALSE` solves in this
#'   process, leaving the log to be read afterwards (or followed by hand).
#' @param continue for a solve service: go on from the job already recorded in
#'   the directory (`cloud_job.yml`) instead of collecting its result. A job
#'   that stopped at its time limit runs its next round from where it stopped;
#'   one that finished with its solver state kept (`keep_state` on the preset)
#'   is followed by a job that starts from that solved point; any other is run
#'   once more from the start. The service solves the matrix it holds, so
#'   nothing is uploaded; a matrix it no longer keeps is sent and solved from
#'   the start. `FALSE` (the default) collects the recorded job, or sends the
#'   matrix when no job is recorded for it.
#' @param min_vram_gb,gpu_class for a solve service: the GPU the job needs, in
#'   place of the preset's (see [solver_options]), e.g. `gpu_class = "V3"` after
#'   a job ran out of memory. The service already queues such a job again for a
#'   larger GPU when it has one.
#'
#' @section Solving a written matrix again:
#' Nothing is interpolated or written again: the run directory holds the matrix
#' and the solve settings.
#' ```
#' mm_run(dir, continue = TRUE, gpu_class = "V3")
#' scen <- read_solution(scen, run = "<run>", save = TRUE)
#' ```
#'
#' @returns the solver's status, invisibly.
#' @seealso [write_model()] to produce the directory, [read_solution()] to
#'   collect it.
#' @family solving
#' @export
mm_run <- function(dir = ".", verbose = TRUE, stream = TRUE, continue = FALSE,
                   min_vram_gb = NULL, gpu_class = NULL) {
  .need_multimod("mm_run()")
  verbose <- .verbose_publish(verbose)   # this call's level wins; see verbosity.R
  dir <- normalizePath(dir, winslash = "/", mustWork = TRUE)
  spec <- fp(dir, "solve.yml")
  if (!file.exists(spec)) {
    stop("mm_run(): no 'solve.yml' in ", dir, ". It is written beside the ",
         "matrix by write_model(solver = <a matrix preset>).", call. = FALSE)
  }
  a <- yaml::read_yaml(spec)
  gpu <- list(min_vram_gb = min_vram_gb, gpu_class = gpu_class)
  gpu <- gpu[!vapply(gpu, is.null, logical(1))]
  if ((isTRUE(continue) || length(gpu)) && is.null(a$service)) {
    stop("mm_run(): `continue`, `min_vram_gb` and `gpu_class` are for a solve ",
         "service; this matrix is solved on ", a$where %||% "this machine", ".",
         call. = FALSE)
  }
  if (length(gpu)) {
    a$service_gpu <- .service_gpu(c(list(name = "mm_run"), gpu))
  }
  # Take ownership of the record before solving: the launcher's pid cannot
  # answer whether THIS solve is alive, so a child that dies otherwise leaves
  # the run unverifiable and blocked.
  .run_record_own(dir)
  mps <- fp(dir, "model.mps")
  rule <- function() .cat(paste0(strrep("=", 70), "\n"))
  if (isTRUE(verbose)) {
    # The version is NOT repeated here: the attach message states it once a
    # session and `run.yml` records it per run, so a third copy at the top
    # of every solve was noise. The directory is split into its three parts
    # -- a run path is long enough to wrap a terminal on its own.
    rule()
    .cat(paste0("mm_run | ", a$solver, " (",
                if (!is.null(a$service)) .service_label(a$service) else a$where,
                ")\n"))
    parts <- .run_dir_parts(dir)
    for (k in names(parts)) .cat(sprintf("  %-9s %s\n", k, parts[[k]]))
    rule()
  }
  if (!file.exists(mps) && file.exists(paste0(mps, ".gz"))) {
    mps <- paste0(mps, ".gz")
  }
  if (!file.exists(mps)) {
    stop("mm_run(): no 'model.mps' in ", dir, ".", call. = FALSE)
  }
  ctl <- .mm_log_default(a$control %||% list(), dir, a$solver, a$log)
  if (isTRUE(verbose)) {
    .cat(paste0("Starting ", a$solver, " on ", basename(mps), " ...\n"))
    # HiGHS logs from C++ and the `highs` package does not surface it, so the
    # only live view of a long solve is the file it writes.
    if (!is.null(ctl$log_file)) {
      .cat(paste0("  progress: ", .show_path(ctl$log_file), "  (tail -f to follow)\n"))
    }
  }
  t0 <- Sys.time()
  # Streamed when there is a log to stream and someone to read it; otherwise
  # solved here. multimod reports the same verdict through `message()`, which
  # is suppressed -- its engines send the solver's own output through `cat()`.
  r <- NULL
  # A solve service: sent from here, or collected when a job for this matrix
  # was sent already (cloud_job.yml) -- so running mm_run() again after an
  # interrupted wait resumes instead of solving twice.
  if (!is.null(a$service)) {
    r <- tryCatch(.mm_service_solve(mps, dir, a, verbose = isTRUE(verbose),
                                    continue = isTRUE(continue)),
                  error = function(e) list(error = conditionMessage(e)))
  }
  # cuOpt prints its own log as it runs, so it is not streamed from a file
  if (is.null(r) && isTRUE(stream) && isTRUE(verbose) && !is.null(ctl$log_file) &&
      !identical(a$solver, "cuopt")) {
    r <- .mm_solve_streamed(dir, ctl$log_file)
  }
  if (is.null(r)) {
    r <- tryCatch(
      suppressMessages(
        multimod::solve_mps(mps, sol_file = fp(dir, "model.sol"), control = ctl,
                            require_optimal = FALSE, verbose = isTRUE(verbose),
                            solver = a$solver, where = a$where)),
      error = function(e) list(error = conditionMessage(e)))
  }
  if (!is.null(r$error)) {
    # closed here: the launcher has returned, and an open record of a process
    # that is gone reads as a crash with no reason
    .run_record_close(dir, "failed", reason = r$error)
    stop("mm_run(): the solve failed -- ", r$error, call. = FALSE)
  }
  if (isTRUE(verbose)) {
    rule()
    .cat(paste0("Solved", if (!is.null(r$service)) paste0(" on ", r$service),
                ": ", r$status_message, ", objective ",
                format(r$objective, digits = 10), " in ",
                round(as.numeric(difftime(Sys.time(), t0, units = "secs")), 1),
                " s\n"))
    .cat(paste0("  solution: ", .show_path(r$sol_file), "\n"))
    rule()
  }
  # A verdict with no values -- infeasible, unbounded -- is an answer, and the
  # solution file then carries a status and no primal section, which the
  # decoder reads as a truncated file.
  has <- .mm_has_values(r)
  if (has) {
    .mm_decode_solution(dir, r$sol_file, solver = .mm_sol_format(a, r),
                        verbose = isTRUE(verbose))
    if (isTRUE(verbose)) {
      .cat(paste0("Decoded ",
                  length(list.files(fp(dir, "output"), pattern = "[.]arrow$")),
                  " variables into output/\n"))
      rule()
    }
  } else if (isTRUE(verbose)) {
    .cat(paste0("No solution to decode (", r$status_message, ")\n"))
    rule()
  }
  # The parent returned while this was running, so it cannot close the record:
  # left open, the run reads as `running` for ever and carries no objective.
  .run_record_close(dir, if (has) "finished" else "not-optimal", r$objective)
  invisible(r$status)
}

# HiGHS's own progress, which the `highs` package does not surface to the
# console: sent to a file beside the matrix instead, so a long solve can be
# followed while it runs and read afterwards. Defaulted at SOLVE time, not
# written into `solve.yml`, so a run directory handed to another machine logs
# where it actually is. A declared `log_file` wins. For cuOpt the file is where
# the solver's output is kept; without it none is.
#' @noRd
.mm_log_default <- function(control, dir, solver, log = TRUE) {
  if (is_empty(dir)) return(control)
  nm <- .solver_log_name(log)
  if (is.null(nm)) return(control)
  if (is.null(control$log_file)) control$log_file <- fp(dir, nm)
  control
}

# How a fresh process loads the SAME energyRt this session is running. Without
# it a child silently uses whatever is installed: an installed package has a
# `Meta/` directory, a source tree loaded with `load_all()` does not.
#' @noRd
.mm_load_line <- function() {
  path <- tryCatch(getNamespaceInfo("energyRt", "path"),
                   error = function(e) NULL)
  dev <- !is.null(path) && file.exists(fp(path, "DESCRIPTION")) &&
    !dir.exists(fp(path, "Meta"))
  if (dev) {
    paste0("suppressMessages(pkgload::load_all(\"", path, "\", quiet = TRUE))")
  } else {
    "library(energyRt, warn.conflicts = FALSE)"
  }
}

# The driver written beside the matrix.
#' @noRd
.mm_driver_lines <- function() {
  c("# Written by energyRt: solves this directory's matrix and decodes it",
    "# into output/. Run by hand with:  Rscript --vanilla solve.R",
    .mm_load_line(),
    "energyRt::mm_run(\".\", verbose = TRUE)")
}

# The solve alone, for a process whose only job is to solve: the result goes to
# a file so the caller can read it without capturing the child's output, and
# the pid goes to another so the caller can tell a dead child from a slow one.
#' @noRd
.mm_solve_only <- function(dir) {
  a <- yaml::read_yaml(fp(dir, "solve.yml"))
  writeLines(as.character(Sys.getpid()), fp(dir, "solve.pid"))
  mps <- fp(dir, "model.mps")
  if (!file.exists(mps) && file.exists(paste0(mps, ".gz"))) {
    mps <- paste0(mps, ".gz")
  }
  r <- tryCatch(
    suppressMessages(multimod::solve_mps(
      mps, sol_file = fp(dir, "model.sol"),
      control = .mm_log_default(a$control %||% list(), dir, a$solver, a$log),
      require_optimal = FALSE, verbose = TRUE,
      solver = a$solver, where = a$where)),
    error = function(e) list(error = conditionMessage(e)))
  saveRDS(r, fp(dir, "solve_result.rds"))
  invisible(r)
}

# Solve in a process of its own and print the solver's log as it is written.
#
# HiGHS logs from C++ and the `highs` package surfaces none of it, so the only
# live view of an in-process solve is the file HiGHS writes. Reading it while
# solving needs the solve somewhere else: a child does it, and this process
# tails the log. Returns NULL if the child could not be started, so the caller
# can fall back to solving here.
#' @noRd
.mm_solve_streamed <- function(dir, log_file, poll = 0.5) {
  res <- fp(dir, "solve_result.rds")
  pidf <- fp(dir, "solve.pid")
  unlink(c(res, pidf, log_file))
  scr <- fp(dir, "solve_only.R")
  writeLines(c(.mm_load_line(),
               paste0("energyRt:::.mm_solve_only(", .mm_quote(dir), ")")), scr)
  started <- tryCatch(
    system2(fp(R.home("bin"), "Rscript"), c("--vanilla", shQuote(scr)),
            wait = FALSE, stdout = FALSE, stderr = FALSE),
    error = function(e) NULL)
  if (is.null(started)) return(NULL)
  shown <- 0L
  gone <- function() {
    if (!file.exists(pidf)) return(FALSE)   # not started yet
    pid <- suppressWarnings(as.integer(readLines(pidf, warn = FALSE)[1]))
    if (is.na(pid) || !requireNamespace("ps", quietly = TRUE)) return(FALSE)
    is.null(tryCatch(ps::ps_handle(pid), error = function(e) NULL))
  }
  repeat {
    if (file.exists(log_file)) {
      ln <- tryCatch(readLines(log_file, warn = FALSE), error = function(e) NULL)
      if (length(ln) > shown) {
        .cat(paste0(paste(ln[(shown + 1L):length(ln)], collapse = "\n"), "\n"))
        shown <- length(ln)
      }
    }
    if (file.exists(res)) break
    if (gone()) {
      # the child is gone without a result: let the caller report it
      return(list(error = "the solving process ended without a result"))
    }
    Sys.sleep(poll)
  }
  readRDS(res)
}

# A path as an R literal, without relying on the shell's quoting rules.
#' @noRd
.mm_quote <- function(x) paste0("\"", gsub("\\\\", "/", x), "\"")

# Whether a finished solve produced values to decode. A status naming a verdict
# rather than a solution leaves the solution file without a primal section.
#' @noRd
.mm_has_values <- function(r) {
  st <- paste(r$status_message %||% "", r$status %||% "")
  !grepl("infeasible|unbounded|no solution|not solved|empty", st,
         ignore.case = TRUE)
}

# The format of the solution file: that of the solver that ran -- for a solve
# service the one it reports, since it may have chosen it ("auto").
.mm_sol_format <- function(a, r) {
  if (identical(r$solver %||% a$solver, "cuopt")) "cuopt" else "highs"
}

.mm_solve_args <- function(s, solver.dir, scen_name = "scenario") {
  legacy_remote <- identical(s$backend, "mmcloud")
  solver <- s$mm_solver %||% switch(s$mm_engine %||% "",
    julia = "julia_highs",
    cuopt_wsl = "cuopt",
    if (legacy_remote) "cuopt" else "highs")
  where <- s$where %||% if (identical(s$mm_engine, "cuopt_wsl")) "wsl" else
    if (legacy_remote) "remote" else "local"

  # "auto": a solve service chooses the solver; only settings given on the
  # preset travel, in cuOpt's terms (what "auto" runs today)
  auto <- identical(solver, "auto")
  if (auto && is.null(s$service)) {
    stop("solver preset '", s$name %||% "?", "': mm_solver = 'auto' needs a ",
         "solve service (`service = \"default\"`).", call. = FALSE)
  }
  if (identical(solver, "cuopt") || auto) {
    env <- function(v) { x <- Sys.getenv(v, ""); if (nzchar(x)) x else NULL }
    control <- list(method = s$gpu_method %||% if (!auto) 1L,
                    time_limit = s$gpu_time_limit,
                    presolve = s$gpu_presolve,
                    options = s$gpu_solver_options,
                    # a check of the solve service, not a cuOpt setting
                    infeasibility_watchdog = if (!is.null(s$service))
                      .service_watchdog(s),
                    # cuOpt's Python interface: the solution at any status, and
                    # PDLP warm starts (remote runs)
                    api = s$gpu_api,
                    warm_start = s$gpu_warm_start,
                    save_warm_start = s$gpu_save_warm_start,
                    wsl_user = s$wsl_user %||% env("ENERGYRT_WSL_USER"),
                    cuopt_cli = s$cuopt_cli %||% env("ENERGYRT_CUOPT_CLI"))
    control <- control[!vapply(control, is.null, logical(1))]
  } else {
    # `highs_options`: named HiGHS options, e.g. list(presolve = "off")
    control <- s$highs_options %||% list()
    if (length(control) && (!is.list(control) || is.null(names(control)) ||
                            any(!nzchar(names(control))))) {
      stop("solver `highs_options` must be a named list of HiGHS options",
           call. = FALSE)
    }
  }

  # `where = "remote"` was the rented-GPU route through multimod, which
  # multimod 0.6.0 dropped; a stored spec carrying it (or the older
  # `backend = "mmcloud"`) would otherwise fail inside multimod with a message
  # about its own arguments.
  if (identical(where, "remote") && is.null(s$service)) {
    stop("solver preset '", s$name %||% "?", "': the 'remote' route is gone. ",
         "Send the matrix to the solve service with ",
         "solver_options$mmcloud.", call. = FALSE)
  }

  # `where` is "local" or "wsl": multimod solves on this machine. With
  # `service` the solve is sent to a solve service instead (solve_service.R),
  # and `where` is not used; mmcloud owns the transport and the job handle, so
  # only the service's own settings are carried here. `service_args` goes to
  # the service as it is: its names are the service's, not energyRt's.
  svc <- if (!is.null(s$service)) {
    list(service = s$service,
         service_urgency = s$service_urgency %||% "normal",
         service_poll = s$service_poll, service_max_wait = s$service_max_wait,
         service_gpu = .service_gpu(s), service_rounds = .service_rounds(s),
         service_diagnostics = !isFALSE(s$diagnostics),
         service_keep_state = isTRUE(s$keep_state),
         service_args = s$service_args, label = scen_name)
  }
  c(list(solver = solver, where = where, control = control,
         # `log` is resolved in `.executeScenario()` and mirrored onto the spec,
         # so it reaches `mm_run()` and the detached child, neither of which sees
         # the call's arguments.
         log = s$log %||% TRUE,
         sol_file = fp(solver.dir, "model.sol")),
    svc[!vapply(svc, is.null, logical(1))])
}

# The `hf_*` option names are gone: transport settings are `cloud_*` and solver
# settings are `gpu_*`, because `hf_method` and friends were never platform
# settings at all -- they are solver flags. An unrecognised field on a solver
# spec is SILENTLY IGNORED, and the defaults it falls back to are not benign:
# an unset namespace resolves to the token's personal account (HTTP 402), an
# unset time limit lets cuopt_cli stop after its own 60 s, and the default
# flavor is 24 GB of VRAM against the ~63 GB a full-year case needs. So a stale
# name is refused rather than dropped.
.legacy_solver_fields <- c(
  hf_flavor = "cloud_flavor", hf_timeout = "cloud_timeout",
  hf_namespace = "cloud_namespace", hf_image = "cloud_image",
  hf_poll = "cloud_poll", hf_max_wait = "cloud_max_wait",
  hf_reuse_matrix = "cloud_reuse_matrix", hf_method = "gpu_method",
  hf_time_limit = "gpu_time_limit", hf_solver_options = "gpu_solver_options")

.reject_legacy_solver_fields <- function(s) {
  found <- intersect(names(.legacy_solver_fields), names(s))
  if (!length(found)) return(invisible())
  stop("solver spec carries renamed field(s):\n",
       paste0("  ", found, " -> ", .legacy_solver_fields[found],
              collapse = "\n"),
       "\n`hf_*` became `cloud_*` for transport and `gpu_*` for solver ",
       "options. An unknown field would be ignored and the job would run at ",
       "the defaults, so it is refused instead.", call. = FALSE)
}

# The matrix multimod wrote in the write phase.
.mm_matrix_file <- function(solver.dir) {
  mps <- fp(solver.dir, "model.mps")
  if (!file.exists(mps)) {
    stop("lang = 'mm': no model.mps in ", solver.dir,
         " - was the model written?", call. = FALSE)
  }
  mps
}

# Pyomo or JuMP writes the matrix by running the written model script: the
# preset's hook (Pyomo `inc4`, JuMP `inc3`) serialises the model, writes the
# index tables (label, symbol, index tuple) and exits before solving (see
# solver_options$pyomo_mps, $julia_mps). The dimension names come from
# energyRt's own output template. A matrix already there is reused when
# `cloud_reuse_matrix` is set: re-solving with other options should not pay for
# the build again.
.write_matrix_script <- function(arg, scen, writer) {
  s <- scen@settings@solver
  files <- fp(arg$solver.dir, .matrix_writer_files(writer))
  mps <- files[1]
  idx <- files[-1]
  .write_template_dim_names(scen, arg$solver.dir, writer)
  if (isTRUE(s$cloud_reuse_matrix) && all(file.exists(files))) {
    if (isTRUE(arg$verbose)) {
      cat(sprintf("Reusing the matrix already built (%.2f GB, %s)\n",
                  file.size(mps) / 1e9,
                  format(file.mtime(mps), "%Y-%m-%d %H:%M")))
    }
    return(mps)
  }
  unlink(files)
  if (isTRUE(arg$verbose)) cat("Writing the matrix with", writer, "...\n")
  home <- getwd()
  on.exit(setwd(home), add = TRUE)
  setwd(arg$solver.dir)
  rs <- system(paste(s$cmdline), wait = TRUE, ignore.stdout = !isTRUE(arg$verbose))
  if (!identical(as.integer(rs), 0L)) {
    stop(writer, " could not write the matrix (exit ", rs, ").", call. = FALSE)
  }
  if (!all(file.exists(files))) {
    stop(writer, " wrote no 'model.mps' with its index tables in ", arg$solver.dir,
         ". The preset must carry the hook that writes them (see ",
         "solver_options$pyomo_mps, $julia_mps).", call. = FALSE)
  }
  mps
}

# The dimension names of each variable, in index order, from energyRt's output
# template: each variable's block opens `output/<v>.csv`, writes its header
# (`tech,region,year,value`) and loops over its index in that order. Pyomo:
# `f = open(...)` then `f.write("...\n")`; JuMP: `fvX = open(...);` then
# `println(fvX, "...");`.
.template_dim_names <- function(src) {
  s <- unlist(strsplit(paste(src, collapse = "\n"), "\n", fixed = TRUE))
  open_re <- '^\\s*f[A-Za-z0-9_]* = open\\("output/(v[A-Z][A-Za-z0-9_]*)\\.csv", "w"\\);?\\s*$'
  hdr_re <- '^\\s*(f\\.write\\(|println\\(f[A-Za-z0-9_]*, )"([A-Za-z0-9_,]+)(\\\\n)?"\\);?\\s*$'
  at <- grep(open_re, s)
  out <- lapply(at, function(k) {
    sym <- sub(open_re, "\\1", s[k])
    nxt <- s[(k + 1L):min(k + 3L, length(s))]
    hdr <- nxt[nzchar(trimws(nxt))][1]
    # a Pyomo scalar writes its header and value in one call: no dimensions
    if (grepl('^\\s*f\\.write\\("value\\\\n" \\+', hdr)) return(NULL)
    if (!grepl(hdr_re, hdr)) {
      stop("Unexpected output template after `", trimws(s[k]), "`: ",
           trimws(hdr), call. = FALSE)
    }
    cols <- setdiff(strsplit(sub(hdr_re, "\\2", hdr), ",")[[1]], "value")
    if (!length(cols)) return(NULL)
    data.frame(symbol = sym, position = seq_along(cols), dim = cols)
  })
  do.call(rbind, out)
}

.write_template_dim_names <- function(scen, solver.dir, writer) {
  key <- c(pyomo = "PYOMOConcreteOutput", julia = "JuMPOutput")[[writer]]
  src <- scen@settings@sourceCode[[key]] %||% .modelCode[[key]]
  utils::write.csv(.template_dim_names(src), fp(solver.dir, "model_dim_names.csv"),
                   row.names = FALSE)
}

# Decode a solver's `.sol` against multimod's index files and write the result
# as the `output/` tree `read_solution()` expects. Shared by every solver and
# place, which differ only in who produced the `.sol`.
.mm_decode_solution <- function(solver.dir, sol, solver = c("auto", "highs",
                                                            "cuopt"),
                                verbose = FALSE) {
  solver <- match.arg(solver)
  if (!file.exists(sol)) {
    stop("lang = 'mm': no solution file to decode at ", sol, call. = FALSE)
  }
  .cat2("Decoding solution ...\n")
  # variables substituted at build time are written from their definitions
  # one at a time, never held together with the solved columns
  # a solve stopped at a limit is decoded as it stands; its status is the
  # solver's and is reported with the run, not refused here
  args <- list(sol, index_dir = solver.dir, format = "parquet", solver = solver,
               require_optimal = FALSE)
  if ("substituted" %in% names(formals(multimod::read_mps_solution))) {
    args$substituted <- "defer"
  }
  s <- do.call(multimod::read_mps_solution, args)
  wa <- list(s, fp(solver.dir, "output"), format = "arrow")
  # the duals the run was asked for (`duals = `), as its record holds them
  du <- tryCatch(yaml::read_yaml(fp(solver.dir, "run.yml"))$duals,
                 error = function(e) NULL)
  unlink(fp(solver.dir, "output", "duals"), recursive = TRUE)
  if (length(du)) {
    if (!"duals" %in% names(formals(multimod::write_energyrt_output))) {
      warning("The installed multimod does not write duals; `duals` is ignored.",
              call. = FALSE)
    } else {
      wa$duals <- if (identical(du, "all")) TRUE else as.character(unlist(du))
      dn <- fp(solver.dir, "model_row_dim_names.csv")
      if (file.exists(dn)) {
        dn <- utils::read.csv(dn, stringsAsFactors = FALSE)
        dn <- dn[order(dn$symbol, dn$position), ]
        wa$constraint_dims <- split(dn$dim, dn$symbol)
      }
    }
  }
  do.call(multimod::write_energyrt_output, wa)
  # the decoded columns are released before read_solution() loads output/
  rm(s)
  gc(FALSE)
  invisible(NULL)
}
