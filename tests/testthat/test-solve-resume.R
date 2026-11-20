# @covers solve_scenario .run_resumable .problem_fingerprint depth=S

# solve() resumes: a scenario already written to a run is run from those files
# instead of being written again. The guard is a fingerprint recorded in
# run.yml -- model_hash() plus the shape interpolation produced -- and it fails
# SAFE: a mismatch, or a run written before fingerprints were kept, rewrites.
# The cost of not knowing is a wasted write, never a solve of a model the
# caller has since changed.
#
# The observable is a GMPL comment appended to the written model: harmless to
# the solver, and gone if the write re-ran.

MARK <- "# RESUME_MARKER"

sr_write <- function(tag, stock = c(100, 100, 100)) {
  path <- file.path(tempdir(), paste0("sr-", tag), toupper(tag))
  unlink(dirname(path), recursive = TRUE)
  sc <- suppressWarnings(suppressMessages(
    interpolate_model(sp_tech(stock, optret = FALSE, name = toupper(tag)),
                      name = toupper(tag), path = path)))
  w <- suppressWarnings(suppressMessages(
    write_script(sc, solver = solver_options$glpk)))
  list(scen = sc, written = w, run_dir = file.path(w@path, "runs", w@misc$run))
}
sr_mark <- function(run_dir) {
  f <- file.path(run_dir, "energyRt.mod")
  stopifnot(file.exists(f))
  cat("\n", MARK, "\n", sep = "", file = f, append = TRUE)
  f
}
sr_marked <- function(run_dir) {
  f <- file.path(run_dir, "energyRt.mod")
  file.exists(f) && any(grepl(MARK, readLines(f, warn = FALSE), fixed = TRUE))
}

test_that("solve() reuses a written run whose fingerprint matches", {
  skip_if_no_solver()
  x <- sr_write("keep")
  on.exit(unlink(dirname(x$scen@path), recursive = TRUE), add = TRUE)
  expect_identical(scenario_run_info(x$written, x$written@misc$run)$status,
                   "written")
  sr_mark(x$run_dir)
  expect_true(sr_marked(x$run_dir))

  sol <- suppressWarnings(suppressMessages(
    solve_scenario(x$scen, solver = solver_options$glpk)))

  expect_true(sr_marked(x$run_dir))          # the write did NOT re-run
  expect_true(isTRUE(sol@status$optimal))
  expect_identical(scenario_run_info(sol, sol@misc$run)$status, "solved")
})

test_that("a run with no fingerprint is rewritten, not trusted", {
  skip_if_no_solver()
  x <- sr_write("nofp")
  on.exit(unlink(dirname(x$scen@path), recursive = TRUE), add = TRUE)
  sr_mark(x$run_dir)

  ry <- file.path(x$run_dir, "run.yml")
  rec <- yaml::read_yaml(ry)
  expect_true(nzchar(rec$fingerprint %||% ""))   # it was recorded
  rec$fingerprint <- NULL                        # a pre-fingerprint run
  yaml::write_yaml(rec, ry)

  sol <- suppressWarnings(suppressMessages(
    solve_scenario(x$scen, solver = solver_options$glpk)))

  expect_false(sr_marked(x$run_dir))         # rewritten
  expect_true(isTRUE(sol@status$optimal))
})

test_that("a changed problem is rewritten, not resumed", {
  skip_if_no_solver()
  x <- sr_write("chg")
  on.exit(unlink(dirname(x$scen@path), recursive = TRUE), add = TRUE)
  sr_mark(x$run_dir)

  # the same scenario name and path, a different model: the fingerprint moves
  sc2 <- suppressWarnings(suppressMessages(
    interpolate_model(sp_tech(c(10, 10, 10), optret = FALSE, name = "CHG"),
                      name = "CHG", path = x$scen@path, overwrite = TRUE)))
  expect_false(identical(.problem_fingerprint(x$scen),
                         .problem_fingerprint(sc2)))

  sol <- suppressWarnings(suppressMessages(
    solve_scenario(sc2, solver = solver_options$glpk)))

  expect_false(sr_marked(x$run_dir))         # rewritten
  expect_true(isTRUE(sol@status$optimal))
})
