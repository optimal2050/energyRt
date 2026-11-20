# @covers write_script .run_record_start .run_busy_guard scenario_run_info depth=I

# The write stage lands its files in runs/<label>/ and sets @misc$run, but used
# to leave no run.yml, because the record was gated on the RUN phase:
#     record <- isTRUE(arg$run.record) && isTRUE(arg[["run"]])
# Measured before the fix: scenario_runs() listed the run with
# `status = "unknown"` and empty solver/started columns, while
# scenario_run_info() errored -- "No run record at .../runs/glpk/run.yml.
# Available runs: glpk" -- naming the very label it had just listed.

test_that("the write stage records a run that is addressable and idle", {
  path <- file.path(tempdir(), "wrr", "WRR")
  unlink(dirname(path), recursive = TRUE)
  on.exit(unlink(dirname(path), recursive = TRUE), add = TRUE)

  sc <- suppressWarnings(suppressMessages(
    interpolate_model(sp_tech(c(100, 100, 100), optret = FALSE, name = "WRR"),
                      name = "WRR", path = path)))
  w <- suppressWarnings(suppressMessages(
    write_script(sc, solver = solver_options$glpk)))

  lbl <- w@misc$run
  expect_true(nzchar(lbl))
  expect_true(isTRUE(w@status$script))
  expect_true(file.exists(file.path(w@path, "runs", lbl, "run.yml")))

  # addressable: this errored before the fix
  rec <- scenario_run_info(w, lbl)
  expect_identical(rec$status, "written")
  expect_identical(rec$scenario, "WRR")
  expect_true(nzchar(rec$started))
  # nothing was launched, so it is not a detached run
  expect_false(isTRUE(rec$detached))

  runs <- scenario_runs(w)
  expect_identical(runs$status, "written")
  expect_identical(runs$run, lbl)

  # Idle, and for a reason that needed no new code: .get_pid_state() returns
  # "dead" for any record whose status is not "running" ("Only a `running`
  # record can be alive; anything else has already closed itself"), and
  # .run_busy_guard() treats dead as idle. So a written run never refuses a
  # later read or re-solve, even though its pid is this live session's.
  expect_identical(.get_pid_state(rec), "dead")
  expect_identical(.get_run_state(rec), "written")
  expect_false(.run_busy_guard(w, lbl, "Cannot read this run"))
})

test_that("solving into a written run replaces its record", {
  skip_if_no_solver()
  path <- file.path(tempdir(), "wrr2", "WRR2")
  unlink(dirname(path), recursive = TRUE)
  on.exit(unlink(dirname(path), recursive = TRUE), add = TRUE)

  sc <- suppressWarnings(suppressMessages(
    interpolate_model(sp_tech(c(100, 100, 100), optret = FALSE, name = "WRR2"),
                      name = "WRR2", path = path)))
  w <- suppressWarnings(suppressMessages(
    write_script(sc, solver = solver_options$glpk)))
  expect_identical(scenario_run_info(w, w@misc$run)$status, "written")

  # a `written` record is not a `running` one, so the solve neither refuses
  # nor warns about overwriting it
  sol <- suppressWarnings(suppressMessages(
    solve_scenario(sc, solver = solver_options$glpk)))
  expect_identical(scenario_run_info(sol, sol@misc$run)$status, "solved")
})
