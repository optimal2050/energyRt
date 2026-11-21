# @covers write_model .run_record_claim .run_record_start depth=I

# The run directory is claimed BEFORE the write phase. It used to be claimed
# after, so both of the claim's refusals arrived with the solver files already
# on disk:
#
#   * sealed outputs: the write was "refused" and energyRt.mod / energyRt.dat /
#     solver.csv were there, with no run.yml -- the unaddressable-run state
#     test-written-run.R exists to prevent;
#   * a live run: worse, because the files written over are another process's.
#     solve_scenario() passes write = "auto", .run_resumable() sees
#     `status: running` (not `written`) and so does not resume, the write phase
#     overwrites the matrix in place, and only then does the guard refuse --
#     leaving the other session's run.yml describing a model that is no longer
#     on disk, and its solver.csv (what .restore_write_settings() and
#     read_solution(restore_solver = TRUE) trust) belonging to this call.

wc_scen <- function(tag) {
  path <- file.path(tempdir(), paste0("wclaim-", tag), tag)
  unlink(dirname(path), recursive = TRUE)
  sc <- suppressWarnings(suppressMessages(
    interpolate_model(sp_tech(c(100, 100, 100), optret = FALSE, name = tag),
                      name = tag, path = path)))
  suppressMessages(save_scenario(sc, verbose = FALSE))
}

test_that("a write refused by the outputs seal leaves nothing behind", {
  sc <- wc_scen("WCS")
  on.exit(unlink(dirname(sc@path), recursive = TRUE), add = TRUE)

  # outputs can only be sealed on top of sealed inputs
  seal_scenario(sc, verbose = FALSE)
  seal_scenario(sc, inputs = FALSE, outputs = TRUE, verbose = FALSE)

  # A FRESH label: writing into one this scenario already has could not tell
  # "refused before the write" from "refused after it".
  run_dir <- file.path(sc@path, "runs", "sealed_probe")
  expect_false(dir.exists(run_dir))

  expect_error(
    suppressWarnings(suppressMessages(
      write_model(sc, solver = solver_options$glpk, run = "sealed_probe"))),
    "unseal_scenario")

  # the check that failed before the claim was hoisted
  expect_false(dir.exists(run_dir))
  expect_false(dir.exists(file.path(sc@path, "runs", "sealed_probe", "solver")))

  # and the scenario still lists only what it had
  expect_false("sealed_probe" %in% scenario_runs(sc)$solve)
})

test_that("a write refused by a live run does not touch that run's files", {
  sc <- wc_scen("WCL")
  on.exit(unlink(dirname(sc@path), recursive = TRUE), add = TRUE)

  w <- suppressWarnings(suppressMessages(
    write_model(sc, solver = solver_options$glpk, run = "busy")))
  run_dir <- file.path(w@path, "runs", "busy")
  # The observable is a GMPL comment appended to the written model, as
  # test-solve-resume.R uses: harmless to the solver, and gone if the write
  # re-ran. md5 cannot see this clobber -- the writers are deterministic, so
  # rewriting the same scenario reproduces the same bytes.
  mod_f <- file.path(run_dir, "energyRt.mod")
  expect_true(file.exists(mod_f))
  cat("
# claim-probe-WCL
", file = mod_f, append = TRUE)
  marked <- function() any(grepl("claim-probe-WCL",
                                 readLines(mod_f, warn = FALSE), fixed = TRUE))
  expect_true(marked())

  # Make the record look like a solve this very process is running: same host,
  # same pid, matching start stamp -> .get_pid_state() says "alive". Without
  # the `ps` package it says "unknown", which refuses as well.
  ry <- file.path(run_dir, "run.yml")
  rec <- yaml::read_yaml(ry)
  stamp <- energyRt:::.run_proc_stamp()
  rec$status <- "running"
  rec$detached <- FALSE
  rec$hostname <- energyRt:::.run_host()
  rec$pid <- stamp$pid
  rec$pid_started <- stamp$pid_started
  yaml::write_yaml(rec, ry)

  expect_error(
    suppressWarnings(suppressMessages(
      solve_scenario(w, solver = solver_options$glpk, run = "busy"))),
    "still running")

  # the check that fails before the claim was hoisted: the model, its data and
  # solver.csv were rewritten on the way to refusing
  expect_true(marked())

  # the live record itself is untouched, so the other session can still finish
  expect_identical(yaml::read_yaml(ry)$pid, stamp$pid)
})

test_that("claiming early does not disturb the ordinary paths", {
  skip_if_no_solver()
  sc <- wc_scen("WCO")
  on.exit(unlink(dirname(sc@path), recursive = TRUE), add = TRUE)

  # write, then resume it: the claim fires on both, and a `written` record is
  # not a live one
  w <- suppressWarnings(suppressMessages(
    write_model(sc, solver = solver_options$glpk, run = "ok")))
  expect_identical(scenario_run_info(w, "ok")$status, "written")

  s <- suppressWarnings(suppressMessages(
    solve_scenario(w, solver = solver_options$glpk, run = "ok")))
  expect_true(isTRUE(s@status$optimal))
  expect_identical(scenario_run_info(s, "ok")$status, "solved")

  # a stale `running` record still warns, and is still overwritten -- only now
  # the warning arrives before the files it describes are replaced. Re-solving
  # `w` rather than `s`: solve_scenario() returns early on a scenario already
  # solved to optimal unless force = TRUE, so `s` would never reach the claim.
  ry <- file.path(s@path, "runs", "ok", "run.yml")
  rec <- yaml::read_yaml(ry)
  rec$status <- "running"
  rec$detached <- FALSE
  rec$hostname <- energyRt:::.run_host()
  rec$pid <- 2L               # init: exists, but not this solve
  rec$pid_started <- "1999-01-01T00:00:00Z"
  rec$started <- format(Sys.time() - 60, "%Y-%m-%dT%H:%M:%S")
  yaml::write_yaml(rec, ry)

  expect_warning(
    suppressMessages(solve_scenario(w, solver = solver_options$glpk,
                                    run = "ok")),
    "whose process is gone")
  expect_identical(scenario_run_info(s, "ok")$status, "solved")
})
