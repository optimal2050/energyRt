# =============================================================================
# service = "default": the matrix solved on a solve service through mmcloud
# =============================================================================
#
# mmcloud is not a declared dependency (not public yet), so it is never called
# here: its functions are replaced by stand-ins that record what they were
# given. The route itself is exercised live in mmcloud's own tests.

test_that("a preset without a service needs nothing", {
  expect_silent(.check_service_ready(solver_options$mm_cuopt_wsl))
  expect_silent(.check_service_ready(list(name = "glpk")))
})

test_that("an unknown service is refused in mmcloud's words, with the preset named", {
  local_mocked_bindings(.mmcloud_available = function() TRUE,
                        .mmcloud_fun = function(name) switch(name,
                          cloud_service_ready = function(service) {
                            stop("service must be one of \"svc_a\", \"svc_b\"", call. = FALSE)
                          }))
  expect_error(.check_service_ready(list(name = "x", service = "elsewhere")),
               "solver preset 'x': service must be one of \"svc_a\", \"svc_b\"")
})

test_that("the queue preset stops before any work without mmcloud", {
  local_mocked_bindings(.mmcloud_available = function() FALSE)
  expect_error(.check_service_ready(solver_options$mmcloud),
               "'mmcloud' needs the 'mmcloud' package.*not public yet")
})

test_that("the queue preset stops before any work without a token", {
  local_mocked_bindings(
    .mmcloud_available = function() TRUE,
    .mmcloud_fun = function(name) switch(name,
      cloud_service_ready = function(service) stop("set the API token", call. = FALSE)))
  expect_error(.check_service_ready(solver_options$mmcloud),
               "solver preset 'mmcloud': set the API token")
})

# A condition as mmcloud signals it: classed, so it is told apart from R's own.
classed <- function(cls, msg) {
  structure(class = c(cls, "error", "condition"), list(message = msg, call = NULL))
}

# A stand-in for mmcloud: each function records its arguments.
fake_mmcloud <- function(seen) {
  function(name) {
    switch(name,
      cloud_service_ready = function(service) {
        seen$checked <- service
        invisible(if (identical(service, "default")) "svc_a" else service)
      },
      cloud_solve_mps = function(mps, ...) {
        seen$sent <- list(mps = mps, ...)
        svc <- list(...)$service
        list(status_message = "optimal", objective = 1.5,
             sol_file = file.path(list(...)$dir, "model.sol.gz"), run_time = 2,
             service = if (identical(svc, "default")) "svc_a" else svc)
      },
      cloud_collect = function(x, ...) {
        seen$collected <- x
        list(status_message = "optimal", objective = 1.5,
             sol_file = file.path(x, "model.sol.gz"), run_time = 2)
      },
      cloud_continue = function(x, ...) {
        seen$continued <- list(x = x, ...)
        if (isTRUE(seen$gone)) {
          e <- classed("mmcloud_service_error", "410: the matrix is no longer kept")
          e$status <- 410L
          stop(e)
        }
        list(status_message = "optimal", objective = 1.5,
             sol_file = file.path(x, "model.sol.gz"), run_time = 2)
      })
  }
}

test_that("a matrix is sent with the preset's settings", {
  seen <- new.env()
  local_mocked_bindings(.mmcloud_available = function() TRUE,
                        .mmcloud_fun = fake_mmcloud(seen))
  dir <- withr::local_tempdir()
  mps <- file.path(dir, "model.mps")
  writeLines("NAME x", mps)
  s <- solver_options$mmcloud
  s$service_urgency <- "high"
  a <- .mm_solve_args(s, dir, "CO2CAP")
  r <- .mm_service_solve(mps, dir, a, verbose = FALSE)
  expect_identical(seen$sent$mps, mps)
  # "auto": the service chooses the solver and its settings
  expect_identical(seen$sent$solver, "auto")
  expect_identical(seen$sent$params, list())
  expect_identical(seen$sent$time_limit, 3600)
  expect_identical(seen$sent$urgency, "high")
  expect_identical(seen$sent$label, "CO2CAP")
  expect_identical(seen$sent$sol_name, "model.sol.gz")
  expect_null(seen$collected)
  # the shape multimod::solve_mps() returns
  expect_identical(names(r), c("status_message", "objective", "sol_file", "run_time",
                               "solver", "service"))
  expect_identical(r$solver, "cuopt")
  # settings set on the preset travel
  s$gpu_method <- 1L
  s$gpu_solver_options <- "--crossover 1"
  .mm_service_solve(mps, dir, .mm_solve_args(s, dir, "CO2CAP"), verbose = FALSE)
  expect_identical(seen$sent$params, list(method = 1L, crossover = 1))
  expect_identical(seen$sent$service, "default")
  # a named service: its own settings go through as they are
  s$service <- "svc_b"
  s$service_args <- list(flavor = "big", namespace = "acct")
  .mm_service_solve(mps, dir, .mm_solve_args(s, dir, "CO2CAP"), verbose = FALSE)
  expect_identical(seen$sent$service, "svc_b")
  expect_identical(seen$sent[c("flavor", "namespace")], list(flavor = "big", namespace = "acct"))
})

test_that("the matrix size and the preset's GPU go with the job", {
  seen <- new.env()
  local_mocked_bindings(.mmcloud_available = function() TRUE,
                        .mmcloud_fun = fake_mmcloud(seen))
  dir <- withr::local_tempdir()
  mps <- file.path(dir, "model.mps")
  writeLines("NAME x", mps)
  s <- solver_options$mmcloud
  # unset: the service estimates from the size
  expect_true(is.na(s$min_vram_gb) && is.na(s$gpu_class))
  a <- .mm_solve_args(s, dir, "REF")
  expect_null(a$service_gpu)
  a$size <- list(n_rows = 50627465, n_cols = 27521736, nnz = 220585354)
  .mm_service_solve(mps, dir, a, verbose = FALSE)
  expect_identical(seen$sent[c("nnz", "n_rows", "n_cols")],
                   list(nnz = 220585354, n_rows = 50627465, n_cols = 27521736))
  expect_false(any(c("min_vram_gb", "gpu_class") %in% names(seen$sent)))
  # a written matrix without a size (an older multimod) sends none
  a$size <- NULL
  .mm_service_solve(mps, dir, a, verbose = FALSE)
  expect_false(any(c("nnz", "n_rows", "n_cols") %in% names(seen$sent)))
  # the preset's GPU replaces the estimate; service_args has the last word
  s$min_vram_gb <- 24
  s$gpu_class <- "v3"
  a <- .mm_solve_args(s, dir, "REF")
  expect_identical(a$service_gpu, list(min_vram_gb = 24, gpu_class = "V3"))
  .mm_service_solve(mps, dir, a, verbose = FALSE)
  expect_identical(seen$sent[c("min_vram_gb", "gpu_class")],
                   list(min_vram_gb = 24, gpu_class = "V3"))
  s$service_args <- list(gpu_class = "V2")
  .mm_service_solve(mps, dir, .mm_solve_args(s, dir, "REF"), verbose = FALSE)
  expect_identical(seen$sent$gpu_class, "V2")
  expect_identical(sum(names(seen$sent) == "gpu_class"), 1L)
  # what the service would refuse is refused before the model is sent
  s$gpu_class <- "V9"
  expect_error(.mm_solve_args(s, dir, "REF"), "gpu_class")
  s$gpu_class <- NA
  s$min_vram_gb <- -1
  expect_error(.mm_solve_args(s, dir, "REF"), "min_vram_gb")
})

test_that("a job already sent for this matrix is collected, not sent again", {
  seen <- new.env()
  local_mocked_bindings(.mmcloud_available = function() TRUE,
                        .mmcloud_fun = fake_mmcloud(seen))
  dir <- withr::local_tempdir()
  mps <- file.path(dir, "model.mps")
  writeLines("NAME x", mps)
  Sys.setFileTime(mps, Sys.time() - 60)
  writeLines("id: j1", file.path(dir, "cloud_job.yml"))
  a <- .mm_solve_args(solver_options$mmcloud, dir, "s")
  .mm_service_solve(mps, dir, a, verbose = FALSE)
  expect_identical(seen$collected, dir)
  expect_null(seen$sent)
  # a matrix written after the handle is a new model: sent
  Sys.setFileTime(file.path(dir, "cloud_job.yml"), Sys.time() - 120)
  .mm_service_solve(mps, dir, a, verbose = FALSE)
  expect_identical(seen$sent$mps, mps)
})

test_that("solve.yml carries the service so mm_run() can send or resume", {
  a <- .mm_solve_args(solver_options$mmcloud, "C:/r", "BASE")
  s <- solver_options$mmcloud
  s$service_args <- list(flavor = "big")
  a <- .mm_solve_args(s, "C:/r", "BASE")
  keep <- c("solver", "where", "control", "service", "service_urgency",
            "service_poll", "service_max_wait", "service_args", "label")
  y <- a[intersect(keep, names(a))]
  expect_identical(y$service, "default")
  expect_identical(y$service_args, list(flavor = "big"))
  expect_identical(y$label, "BASE")
})

test_that("a job that ends without a solution is a warning and an unsolved result", {
  local_mocked_bindings(
    .mmcloud_available = function() TRUE,
    .mmcloud_fun = function(name) switch(name,
      cloud_service_ready = function(service) invisible(TRUE),
      cloud_solve_mps = function(...) stop(classed("mmcloud_unsolved",
        "the service returned no solution (job j1): the job was cancelled before it finished"))))
  dir <- withr::local_tempdir()
  mps <- file.path(dir, "model.mps")
  writeLines("NAME x", mps)
  a <- .mm_solve_args(solver_options$mmcloud, dir, "s")
  expect_warning(r <- .mm_service_solve(mps, dir, a, verbose = FALSE), "cancelled before it finished")
  expect_identical(r$status_message, "not solved: the job was cancelled before it finished")
  expect_false(.mm_has_values(r))
})

test_that("a refusal by the service is a warning too; a failure of R still stops", {
  err <- NULL
  local_mocked_bindings(
    .mmcloud_available = function() TRUE,
    .mmcloud_fun = function(name) switch(name,
      cloud_service_ready = function(service) invisible(TRUE),
      cloud_solve_mps = function(...) stop(err)))
  dir <- withr::local_tempdir()
  mps <- file.path(dir, "model.mps")
  writeLines("NAME x", mps)
  a <- .mm_solve_args(solver_options$mmcloud, dir, "s")
  err <- classed("mmcloud_service_error",
                 "POST /api/v1/jobs -> 500: Internal Server Error")
  expect_warning(r <- .mm_service_solve(mps, dir, a, verbose = FALSE), "500")
  expect_identical(r$status_message,
                   "not solved: POST /api/v1/jobs -> 500: Internal Server Error")
  expect_true(file.exists(mps))
  err <- simpleError("cannot open the connection")
  expect_error(.mm_service_solve(mps, dir, a, verbose = FALSE), "cannot open the connection")
})


test_that("continue goes on from the recorded job, on the matrix the service holds", {
  seen <- new.env()
  local_mocked_bindings(.mmcloud_available = function() TRUE,
                        .mmcloud_fun = fake_mmcloud(seen))
  dir <- withr::local_tempdir()
  mps <- file.path(dir, "model.mps")
  writeLines("NAME x", mps)
  Sys.setFileTime(mps, Sys.time() - 60)
  writeLines("id: j1", file.path(dir, "cloud_job.yml"))
  a <- .mm_solve_args(solver_options$mmcloud, dir, "REF")
  a$service_gpu <- list(gpu_class = "V3")
  r <- .mm_service_solve(mps, dir, a, verbose = FALSE, continue = TRUE)
  # a new round, not the old job collected, and nothing uploaded
  expect_identical(seen$continued$x, dir)
  expect_identical(seen$continued$gpu_class, "V3")
  expect_null(seen$collected)
  expect_null(seen$sent)
  expect_identical(r$status_message, "optimal")
  # a matrix the service no longer keeps is sent again, with the GPU asked for
  seen$gone <- TRUE
  .mm_service_solve(mps, dir, a, verbose = FALSE, continue = TRUE)
  expect_identical(seen$sent$mps, mps)
  expect_identical(seen$sent$gpu_class, "V3")
  # no job recorded: the matrix is sent
  seen$sent <- NULL
  seen$continued <- NULL
  unlink(file.path(dir, "cloud_job.yml"))
  .mm_service_solve(mps, dir, a, verbose = FALSE, continue = TRUE)
  expect_identical(seen$sent$mps, mps)
  expect_null(seen$continued)
})

test_that("mm_run() takes continue and a GPU only for a solve service", {
  skip_if_not_installed("multimod")
  dir <- withr::local_tempdir()
  writeLines("NAME x", file.path(dir, "model.mps"))
  yaml::write_yaml(list(solver = "highs", where = "local"), file.path(dir, "solve.yml"))
  expect_error(mm_run(dir, continue = TRUE, verbose = FALSE), "for a solve service")
  expect_error(mm_run(dir, gpu_class = "V3", verbose = FALSE), "for a solve service")
  # a GPU the service would refuse is refused before anything is sent
  yaml::write_yaml(list(solver = "auto", where = "local", service = "default"),
                   file.path(dir, "solve.yml"))
  expect_error(mm_run(dir, gpu_class = "V9", verbose = FALSE), "gpu_class")
})

test_that("rounds and the matrix check's numbers go with the job", {
  seen <- new.env()
  local_mocked_bindings(.mmcloud_available = function() TRUE,
                        .mmcloud_fun = fake_mmcloud(seen))
  dir <- withr::local_tempdir()
  mps <- file.path(dir, "model.mps")
  writeLines("NAME x", mps)
  s <- solver_options$mmcloud
  expect_identical(s$rounds, 1L)
  .mm_service_solve(mps, dir, .mm_solve_args(s, dir, "REF"), verbose = FALSE)
  # one round and no matrix check: nothing extra is sent
  expect_false(any(c("rounds", "client_stats") %in% names(seen$sent)))
  yaml::write_yaml(list(rows = 8L, columns = 9L, nonzeros = 16L, coef_orders = 1.3,
                        single_entry_rows = 0L, hard = list("x"), tables = list(a = 1:2)),
                   file.path(dir, "matrix_check.yml"))
  s$rounds <- 4
  a <- .mm_solve_args(s, dir, "REF")
  expect_identical(a$service_rounds, 4L)
  .mm_service_solve(mps, dir, a, verbose = FALSE)
  expect_identical(seen$sent$rounds, 4L)
  expect_identical(seen$sent$client_stats,
                   list(rows = 8L, columns = 9L, nonzeros = 16L, coef_orders = 1.3,
                        single_entry_rows = 0L))
  s$rounds <- 30
  expect_error(.mm_solve_args(s, dir, "REF"), "rounds")
})

test_that("diagnostics are asked for with the run's index, unless switched off", {
  seen <- new.env()
  local_mocked_bindings(.mmcloud_available = function() TRUE,
                        .mmcloud_fun = fake_mmcloud(seen))
  dir <- withr::local_tempdir()
  mps <- file.path(dir, "model.mps")
  writeLines("NAME x", mps)
  s <- solver_options$mmcloud
  # on by default
  expect_true(s$diagnostics)
  a <- .mm_solve_args(s, dir, "REF")
  expect_true(a$service_diagnostics)
  .mm_service_solve(mps, dir, a, verbose = FALSE)
  expect_true(seen$sent$diagnostics)
  expect_identical(seen$sent$index_dir, dir)
  # a solve.yml written before the setting existed: on as well
  a$service_diagnostics <- NULL
  .mm_service_solve(mps, dir, a, verbose = FALSE)
  expect_true(seen$sent$diagnostics)
  s$diagnostics <- FALSE
  a <- .mm_solve_args(s, dir, "REF")
  expect_false(a$service_diagnostics)
  .mm_service_solve(mps, dir, a, verbose = FALSE)
  expect_false(any(c("diagnostics", "index_dir") %in% names(seen$sent)))
})

test_that("a run that asks for duals asks the service for them", {
  seen <- new.env()
  local_mocked_bindings(.mmcloud_available = function() TRUE,
                        .mmcloud_fun = fake_mmcloud(seen))
  dir <- withr::local_tempdir()
  mps <- file.path(dir, "model.mps")
  writeLines("NAME x", mps)
  a <- .mm_solve_args(solver_options$mmcloud, dir, "REF")
  .mm_service_solve(mps, dir, a, verbose = FALSE)
  expect_null(seen$sent$duals)
  yaml::write_yaml(list(status = "running", duals = "all"), file.path(dir, "run.yml"))
  .mm_service_solve(mps, dir, a, verbose = FALSE)
  expect_true(seen$sent$duals)
  yaml::write_yaml(list(status = "running", duals = list("eqCnsCO2_CAP")), file.path(dir, "run.yml"))
  .mm_service_solve(mps, dir, a, verbose = FALSE)
  expect_true(seen$sent$duals)
})

test_that("\"default\" is passed on as it is, and the name mmcloud reports is shown", {
  seen <- new.env()
  local_mocked_bindings(.mmcloud_available = function() TRUE,
                        .mmcloud_fun = fake_mmcloud(seen))
  expect_identical(solver_options$mmcloud$service, "default")
  # the check returns the name the transport resolves to
  expect_identical(.need_mmcloud("x", "default"), "svc_a")
  expect_identical(seen$checked, "default")
  dir <- withr::local_tempdir()
  mps <- file.path(dir, "model.mps")
  writeLines("NAME x", mps)
  a <- .mm_solve_args(solver_options$mmcloud, dir, "REF")
  r <- .mm_service_solve(mps, dir, a, verbose = FALSE)
  expect_identical(seen$sent$service, "default")
  expect_identical(r$service, "svc_a")
  expect_identical(.service_label("default"), "solve service")
  expect_identical(.service_label("default", r), "svc_a")
  expect_identical(.service_label("svc_b"), "svc_b")
  # a transport that reports no name: the one given stands
  local_mocked_bindings(.mmcloud_fun = function(name) function(service) invisible(TRUE))
  expect_identical(.need_mmcloud("x", "svc_b"), "svc_b")
})

test_that("a preset that keeps the solver state says so to the service", {
  seen <- new.env()
  local_mocked_bindings(.mmcloud_available = function() TRUE,
                        .mmcloud_fun = fake_mmcloud(seen))
  dir <- withr::local_tempdir()
  mps <- file.path(dir, "model.mps")
  writeLines("NAME x", mps)
  s <- solver_options$mmcloud_stable3
  .mm_service_solve(mps, dir, .mm_solve_args(s, dir, "REF"), verbose = FALSE)
  # not asked for: not sent
  expect_false("keep_state" %in% names(seen$sent))
  s$keep_state <- TRUE
  a <- .mm_solve_args(s, dir, "REF")
  expect_true(a$service_keep_state)
  .mm_service_solve(mps, dir, a, verbose = FALSE)
  expect_true(seen$sent$keep_state)
})

test_that("continue = TRUE needs a run with a service job for this problem", {
  root <- tempfile("cont_")
  dir.create(root)
  on.exit(unlink(root, recursive = TRUE), add = TRUE)
  arg <- function(d) list(run.dir = d, run.label = basename(d))
  # no run at all
  expect_error(.run_continuable(NULL, arg(file.path(root, "none"))),
               "does not exist")
  # a run solved on this machine: no job to go on from
  local_run <- file.path(root, "glpk")
  dir.create(local_run)
  expect_error(.run_continuable(NULL, arg(local_run)),
               "no job on a solve service")
  # a service run: the write is skipped
  cloud_run <- file.path(root, "mmcloud")
  dir.create(cloud_run)
  writeLines("id: abc", file.path(cloud_run, "cloud_job.yml"))
  expect_false(.run_continuable(NULL, arg(cloud_run)))
  # ... unless the run was written for another problem
  yaml::write_yaml(list(status = "solved", fingerprint = "was"),
                   file.path(cloud_run, "run.yml"))
  testthat::local_mocked_bindings(.problem_fingerprint = function(scen) "is")
  expect_error(.run_continuable(NULL, arg(cloud_run)), "different problem")
  testthat::local_mocked_bindings(.problem_fingerprint = function(scen) "was")
  expect_false(.run_continuable(NULL, arg(cloud_run)))
})
