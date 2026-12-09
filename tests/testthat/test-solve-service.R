# =============================================================================
# service = "multimod.cloud": the matrix solved on the GPU queue through mmcloud
# =============================================================================
#
# mmcloud is not a declared dependency (not public yet), so it is never called
# here: its functions are replaced by stand-ins that record what they were
# given. The route itself is exercised live in mmcloud's own tests.

test_that("a preset without a service needs nothing", {
  expect_silent(.check_service_ready(solver_options$mm_cuopt_wsl))
  expect_silent(.check_service_ready(list(name = "glpk")))
})

test_that("an unknown service is refused by name", {
  expect_error(.check_service_ready(list(name = "x", service = "elsewhere")),
               "unknown service 'elsewhere'")
})

test_that("the queue preset stops before any work without mmcloud", {
  local_mocked_bindings(.mmcloud_available = function() FALSE)
  expect_error(.check_service_ready(solver_options$mmcloud),
               "'mmcloud' needs the 'mmcloud' package.*not public yet")
})

test_that("the queue preset stops before any work without a token", {
  local_mocked_bindings(
    .mmcloud_available = function() TRUE,
    .mmcloud_fun = function(name) function(...) NULL)
  expect_error(.check_service_ready(solver_options$mmcloud),
               "MULTIMOD_CLOUD_TOKEN")
})

# A stand-in for mmcloud: each function records its arguments.
fake_mmcloud <- function(seen) {
  function(name) {
    switch(name,
      get_mmc_token = function() "mmc_test",
      cloud_solve_mps = function(mps, ...) {
        seen$sent <- list(mps = mps, ...)
        list(status_message = "optimal", objective = 1.5,
             sol_file = file.path(list(...)$dir, "model.sol.gz"), run_time = 2)
      },
      cloud_collect = function(x, ...) {
        seen$collected <- x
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
  expect_identical(names(r), c("status_message", "objective", "sol_file", "run_time", "solver"))
  expect_identical(r$solver, "cuopt")
  # settings set on the preset travel
  s$gpu_method <- 1L
  s$gpu_solver_options <- "--crossover 1"
  .mm_service_solve(mps, dir, .mm_solve_args(s, dir, "CO2CAP"), verbose = FALSE)
  expect_identical(seen$sent$params, list(method = 1L, crossover = 1))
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
  keep <- c("solver", "where", "control", "service", "service_urgency",
            "service_poll", "service_max_wait", "label")
  y <- a[intersect(keep, names(a))]
  expect_identical(y$service, "multimod.cloud")
  expect_identical(y$label, "BASE")
})

test_that("a job that ends without a solution is a warning and an unsolved result", {
  local_mocked_bindings(
    .mmcloud_available = function() TRUE,
    .mmcloud_fun = function(name) switch(name,
      get_mmc_token = function() "mmc_test",
      cloud_solve_mps = function(...) stop(
        "multimod.cloud returned no solution (job j1): the job was cancelled before it finished",
        call. = FALSE)))
  dir <- withr::local_tempdir()
  mps <- file.path(dir, "model.mps")
  writeLines("NAME x", mps)
  a <- .mm_solve_args(solver_options$mmcloud, dir, "s")
  expect_warning(r <- .mm_service_solve(mps, dir, a, verbose = FALSE), "cancelled before it finished")
  expect_identical(r$status_message, "not solved: the job was cancelled before it finished")
  expect_false(.mm_has_values(r))
})

test_that("a transport error still stops the solve", {
  local_mocked_bindings(
    .mmcloud_available = function() TRUE,
    .mmcloud_fun = function(name) switch(name,
      get_mmc_token = function() "mmc_test",
      cloud_solve_mps = function(...) stop("multimod.cloud POST /api/v1/jobs -> 503: down",
                                           call. = FALSE)))
  dir <- withr::local_tempdir()
  mps <- file.path(dir, "model.mps")
  writeLines("NAME x", mps)
  a <- .mm_solve_args(solver_options$mmcloud, dir, "s")
  expect_error(.mm_service_solve(mps, dir, a, verbose = FALSE), "503: down")
})
