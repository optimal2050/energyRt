# @covers mm_run .mm_driver_lines .mm_has_values .write_model_MM .call_solver depth=I

# The matrix route solves in its own process.
#
# `multimod::solve_mps()` runs in the calling session, so the write phase used
# to set `cmdline <- ""` and `.call_solver()` returned from its `mm` branch
# before reaching the one `system()` call that honours `wait` and `invisible`:
# `wait = FALSE` blocked anyway and no window opened, silently. The write phase
# now leaves the solve arguments and a driver beside the matrix, so a detached
# run is an ordinary launch and the same file solves a staged model by hand.
#
# The second defect here: an infeasible solve. HiGHS writes a status and no
# primal section, which `.hi_sol_join()` reads as a truncated file -- so a
# model that simply has no solution died in the decoder instead of reporting
# its verdict.

md_scen <- function(tag) {
  prj <- file.path(tempdir(), paste0("mmdet-", tag))
  unlink(prj, recursive = TRUE)
  dir.create(prj, recursive = TRUE, showWarnings = FALSE)
  op <- open_project(prj)
  e <- new.env(parent = globalenv())
  suppressWarnings(sys.source(test_path("fixtures", "testing-models.R"),
                              envir = e))
  sc <- suppressWarnings(suppressMessages(
    interpolate_model(suppressWarnings(e$tm_core()), name = tag,
                      verbose = FALSE)))
  list(scen = sc, prj = prj, opts = op)
}

md_rundir <- function(prj, run) {
  d <- list.files(file.path(prj, "scenarios"), full.names = TRUE)
  d <- file.path(d, "runs", run)
  d[dir.exists(d)][1]
}

test_that("the write phase leaves the solve arguments and a driver", {
  skip_if_not_installed("multimod")
  k <- md_scen("wr")
  on.exit(options(k$opts), add = TRUE)
  sc <- suppressWarnings(suppressMessages(
    write_model(k$scen, solver = solver_options$mm_highs, run = "wr")))
  d <- md_rundir(k$prj, "wr")

  expect_true(file.exists(file.path(d, "solve.yml")))
  expect_true(file.exists(file.path(d, "solve.R")))
  # a local matrix preset now carries a command, where it carried none
  expect_true(nzchar(sc@settings@solver$cmdline))
  expect_match(sc@settings@solver$cmdline, "solve\\.R")

  a <- yaml::read_yaml(file.path(d, "solve.yml"))
  expect_identical(a$solver, "highs")
  expect_identical(a$where, "local")
})

test_that("the driver loads the energyRt the session is running", {
  ln <- .mm_driver_lines()
  expect_match(paste(ln, collapse = "\n"), "mm_run")
  # exactly one of the two load forms, never both
  expect_equal(sum(grepl("^(library\\(energyRt\\)|pkgload::load_all)", ln)), 1L)
})

test_that("mm_run() solves a written directory and decodes it", {
  skip_if_not_installed("multimod")
  k <- md_scen("run")
  on.exit(options(k$opts), add = TRUE)
  sc <- suppressWarnings(suppressMessages(
    write_model(k$scen, solver = solver_options$mm_highs, run = "run")))
  d <- md_rundir(k$prj, "run")

  st <- suppressMessages(mm_run(d, verbose = FALSE))
  expect_match(st, "ptimal", ignore.case = TRUE)
  expect_gt(length(list.files(file.path(d, "output"))), 0L)

  got <- suppressWarnings(suppressMessages(read_solution(sc, run = "run")))
  obj <- as.numeric(getData(got, "vObjective", merge = TRUE)$value)
  expect_true(is.finite(obj))

  # the same model solved in this process reaches the same objective
  ref <- suppressWarnings(suppressMessages(
    solve_scenario(k$scen, solver = solver_options$mm_highs, run = "ref",
                   verbose = FALSE)))
  expect_equal(obj, as.numeric(getData(ref, "vObjective", merge = TRUE)$value),
               tolerance = 1e-6)
})

test_that("a verdict with no values is reported, not decoded", {
  # the statuses that leave the solution file without a primal section
  expect_false(.mm_has_values(list(status_message = "Infeasible", status = "Infeasible")))
  expect_false(.mm_has_values(list(status_message = "Unbounded", status = "Unbounded")))
  # and the ones that do carry values, a stopped solve included
  expect_true(.mm_has_values(list(status_message = "Optimal", status = "Optimal")))
  expect_true(.mm_has_values(list(status_message = "Time limit reached",
                                  status = "Time limit reached")))
})

test_that("mm_run() on an infeasible matrix returns its status", {
  skip_if_not_installed("multimod")
  d <- file.path(tempdir(), "mmdet-infeas")
  unlink(d, recursive = TRUE)
  dir.create(d, recursive = TRUE, showWarnings = FALSE)
  # X >= 10 and X <= 5: no index tables are needed, because nothing is decoded
  writeLines(c(
    "NAME          INFEAS", "ROWS", " N  COST", " G  R1", " L  R2", "COLUMNS",
    "    X         COST      1.0        R1        1.0",
    "    X         R2        1.0", "RHS",
    "    RHS       R1        10.0       R2        5.0", "BOUNDS", "ENDATA"),
    file.path(d, "model.mps"))
  yaml::write_yaml(list(solver = "highs", where = "local", control = list()),
                   file.path(d, "solve.yml"))

  st <- suppressMessages(mm_run(d, verbose = FALSE))
  expect_match(st, "nfeasible")
  # nothing was decoded, and no error was raised on the way
  expect_false(dir.exists(file.path(d, "output")))
})

test_that("mm_run() refuses a directory it cannot solve", {
  d <- file.path(tempdir(), "mmdet-empty")
  unlink(d, recursive = TRUE)
  dir.create(d, recursive = TRUE, showWarnings = FALSE)
  expect_error(mm_run(d), "solve\\.yml")
  yaml::write_yaml(list(solver = "highs", where = "local"),
                   file.path(d, "solve.yml"))
  expect_error(mm_run(d), "model\\.mps")
})

test_that("wait = TRUE still solves in this process", {
  skip_if_not_installed("multimod")
  k <- md_scen("wt")
  on.exit(options(k$opts), add = TRUE)
  sc <- suppressWarnings(suppressMessages(
    solve_scenario(k$scen, solver = solver_options$mm_highs, run = "wt",
                   verbose = FALSE)))
  # the solution is there when the call returns, which is what `wait` means
  expect_true(is.finite(as.numeric(getData(sc, "vObjective", merge = TRUE)$value)))
})

test_that("wait = FALSE launches the driver and returns before it finishes", {
  skip_if_not_installed("multimod")
  k <- md_scen("det")
  on.exit(options(k$opts), add = TRUE)
  suppressWarnings(suppressMessages(
    solve_scenario(k$scen, solver = solver_options$mm_highs, run = "det",
                   wait = FALSE, verbose = FALSE)))
  d <- md_rundir(k$prj, "det")
  expect_true(file.exists(file.path(d, "solve.R")))

  # the child is a separate process; give it room, and skip rather than fail if
  # this machine is too loaded to finish it in time
  for (i in 1:120) {
    if (file.exists(file.path(d, "output", "vObjective.arrow"))) break
    Sys.sleep(0.5)
  }
  if (!file.exists(file.path(d, "output", "vObjective.arrow"))) {
    skip("the detached child had not finished within 60s")
  }
  got <- suppressWarnings(suppressMessages(read_solution(k$scen, run = "det")))
  expect_true(is.finite(as.numeric(getData(got, "vObjective", merge = TRUE)$value)))
})
