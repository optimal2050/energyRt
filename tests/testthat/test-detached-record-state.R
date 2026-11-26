# @covers .get_run_state .run_output_verdict .run_log_status .run_has_solution .run_out_dir scenario_runs scenario_solutions depth=S

# A detached run records the pid of the session that LAUNCHED it, not the
# solver's, so `.get_pid_state()` cannot judge it and answers `unknown`.
# `.get_run_state()` used to map `unknown` straight to `running`, ignoring the
# `has_solution` it was handed -- so a script-backend run launched with
# `wait = FALSE` was reported as running for ever, whatever its output said,
# while `.run_busy_guard()` was already calling the same run collectable off
# `.run_output_complete()`. The state is now derived from the files for that
# branch too, and the solver's own verdict downgrades a failed run.

# A run directory carrying a `running`, detached record, with as much output as
# asked for: none, a complete output with an optimal log, or a complete output
# whose log reports a non-optimal status.
.drs_run <- function(dir, output = c("none", "optimal", "failed", "nostatus")) {
  output <- match.arg(output)
  dir.create(dir, recursive = TRUE, showWarnings = FALSE)
  yaml::write_yaml(list(
    label = basename(dir), variant = "", scenario = "DRS",
    solver_name = "julia_highs", lang = "JuMP", solver = "HiGHS",
    started = "2026-11-25T23:28:41Z", status = "running",
    hostname = unname(Sys.info()["nodename"]), user = "tester",
    pid = 18080L, pid_started = "2026-11-25T23:24:51Z", detached = TRUE
  ), file.path(dir, "run.yml"))
  if (identical(output, "none")) return(invisible(dir))
  od <- file.path(dir, "output")
  dir.create(od, recursive = TRUE, showWarnings = FALSE)
  writeLines("vObjective", file.path(od, "variable_list.csv"))
  lg <- switch(output,
    optimal  = data.frame(parameter = c("model language", "solution status", "done"),
                          value = c("JULIA", "1", "")),
    failed   = data.frame(parameter = c("model language", "termination status",
                                        "solution status", "done"),
                          value = c("JULIA", "OTHER_ERROR", "-100", "")),
    nostatus = data.frame(parameter = c("model language", "load data"),
                          value = c("JULIA", "")))
  utils::write.csv(lg, file.path(od, "log.csv"), row.names = FALSE)
  invisible(dir)
}

.drs_rec <- function(dir) yaml::read_yaml(file.path(dir, "run.yml"))

test_that("the solver's verdict is read from log.csv alone", {
  root <- file.path(tempdir(), "drs-verdict")
  unlink(root, recursive = TRUE)
  on.exit(unlink(root, recursive = TRUE), add = TRUE)

  expect_identical(.run_output_verdict(.drs_run(file.path(root, "ok"), "optimal")),
                   "solved")
  expect_identical(.run_output_verdict(.drs_run(file.path(root, "bad"), "failed")),
                   "failed")
  # no status row, and no log at all: nothing is claimed either way
  expect_true(is.na(.run_output_verdict(.drs_run(file.path(root, "ns"), "nostatus"))))
  expect_true(is.na(.run_output_verdict(.drs_run(file.path(root, "none"), "none"))))

  # the status code travels as written, so a reader can quote it
  expect_identical(.run_log_status(file.path(root, "bad"))$status, "-100")
  expect_true(.run_log_status(file.path(root, "bad"))$done)
  expect_false(.run_log_status(file.path(root, "none"))$done)
})

test_that("a detached run whose solver has stopped is not reported as running", {
  root <- file.path(tempdir(), "drs-state")
  unlink(root, recursive = TRUE)
  on.exit(unlink(root, recursive = TRUE), add = TRUE)

  inflight <- .drs_run(file.path(root, "inflight"), "none")
  ok       <- .drs_run(file.path(root, "ok"), "optimal")
  bad      <- .drs_run(file.path(root, "bad"), "failed")

  # the pid state is `unknown` for all three: the record is detached
  expect_identical(.get_pid_state(.drs_rec(ok)), "unknown")

  # nothing written yet -- the solver may well still be going
  expect_identical(
    .get_run_state(.drs_rec(inflight),
                   has_solution = .run_has_solution(.drs_rec(inflight), inflight),
                   run_dir = inflight),
    "running")

  # the solver finished and nothing read it back: `finished`, not `running`
  expect_identical(
    .get_run_state(.drs_rec(ok),
                   has_solution = .run_has_solution(.drs_rec(ok), ok),
                   run_dir = ok),
    "finished")

  # it finished without a usable solution: `failed`, not `finished`
  expect_identical(
    .get_run_state(.drs_rec(bad),
                   has_solution = .run_has_solution(.drs_rec(bad), bad),
                   run_dir = bad),
    "failed")

  # the verdict only ever downgrades: without the run directory the state is
  # the one the completion gate alone gives
  expect_identical(
    .get_run_state(.drs_rec(bad), has_solution = TRUE), "finished")
})

test_that("a terminal record is taken at face value and the busy guard is unmoved", {
  root <- file.path(tempdir(), "drs-terminal")
  unlink(root, recursive = TRUE)
  on.exit(unlink(root, recursive = TRUE), add = TRUE)
  d <- .drs_run(file.path(root, "r"), "failed")
  rec <- .drs_rec(d)

  # the derivation is only ever applied to a `running` record
  for (st in c("solved", "finished", "written", "abandoned", "not-optimal")) {
    rec$status <- st
    expect_identical(.get_run_state(rec, has_solution = TRUE, run_dir = d), st)
  }
  # and the pid state, which the busy guard reads, is untouched
  expect_identical(.get_pid_state(.drs_rec(d)), "unknown")
})

test_that("scenario_runs() and get_status() report the derived state", {
  path <- file.path(tempdir(), "drs-scen", "DRSSC")
  unlink(dirname(path), recursive = TRUE)
  on.exit(unlink(dirname(path), recursive = TRUE), add = TRUE)

  sc <- suppressWarnings(suppressMessages(
    interpolate_model(sp_tech(c(100, 100, 100), optret = FALSE, name = "drssc"),
                      name = "DRSSC", path = path)))

  .drs_run(file.path(sc@path, "runs", "jl_ok"), "optimal")
  .drs_run(file.path(sc@path, "runs", "jl_bad"), "failed")
  .drs_run(file.path(sc@path, "runs", "jl_live"), "none")

  r <- scenario_runs(sc)
  st <- setNames(r$status, r$solve)
  expect_identical(st[["jl_ok"]], "finished")
  expect_identical(st[["jl_bad"]], "failed")
  expect_identical(st[["jl_live"]], "running")

  s <- scenario_solutions(sc, peek = TRUE)
  ss <- setNames(s$status, s$solve)
  expect_identical(ss[["jl_ok"]], "finished")
  expect_identical(ss[["jl_bad"]], "failed")
  # the one parser: the peek quotes the code the log carried
  expect_identical(s$solver_status[s$solve == "jl_bad"], "not optimal (-100)")

  # only the run with nothing written counts as live
  cnt <- .status_runs_at(sc@path)
  expect_identical(unname(cnt[["running"]]), 1L)
  expect_identical(unname(cnt[["crashed"]]), 0L)
  expect_identical(unname(cnt[["runs"]]), 3L)
})

# Deriving the state keeps every reader honest, but the record on disk still
# says `running` for ever: a detached run's record is closed by the R session,
# not by the solver, so a session that exited or a solve that failed leaves it
# open. `.run_record_settle()` writes the truth into it -- called from the busy
# guard, which runs immediately before an operation that is about to mutate the
# run and has just established that the solver is done. A query never writes.

test_that("a record the solver left open is settled, once", {
  root <- file.path(tempdir(), "drs-settle")
  unlink(root, recursive = TRUE)
  on.exit(unlink(root, recursive = TRUE), add = TRUE)

  ok  <- .drs_run(file.path(root, "ok"), "optimal")
  bad <- .drs_run(file.path(root, "bad"), "failed")
  liv <- .drs_run(file.path(root, "live"), "none")

  # the solver finished and nothing read it: the record closes as `finished`
  expect_true(.run_record_settle(.drs_rec(ok), ok))
  r <- .drs_rec(ok)
  expect_identical(as.character(r$status), "finished")
  expect_true(nzchar(as.character(r$finished %||% "")))
  # idempotent: a terminal record is not rewritten
  expect_false(.run_record_settle(.drs_rec(ok), ok))

  # it finished without a usable solution
  expect_true(.run_record_settle(.drs_rec(bad), bad))
  expect_identical(as.character(.drs_rec(bad)$status), "failed")

  # nothing written yet -- the solver may still be going, so leave it alone
  expect_false(.run_record_settle(.drs_rec(liv), liv))
  expect_identical(as.character(.drs_rec(liv)$status), "running")
})

test_that("the busy guard settles before letting an operation through", {
  path <- file.path(tempdir(), "drs-guard", "DRSGD")
  unlink(dirname(path), recursive = TRUE)
  on.exit(unlink(dirname(path), recursive = TRUE), add = TRUE)

  sc <- suppressWarnings(suppressMessages(
    interpolate_model(sp_tech(c(100, 100, 100), optret = FALSE, name = "drsgd"),
                      name = "DRSGD", path = path)))
  d <- .drs_run(file.path(sc@path, "runs", "jl_bad"), "failed")
  expect_identical(as.character(.drs_rec(d)$status), "running")

  # the guard must NOT refuse -- the solver is done -- and must close the record
  expect_false(.run_busy_guard(sc, "jl_bad", "reading"))
  expect_identical(as.character(.drs_rec(d)$status), "failed")

  # a query, by contrast, reports the derived state and writes nothing
  d2 <- .drs_run(file.path(sc@path, "runs", "jl_ok"), "optimal")
  expect_identical(scenario_runs(sc)$status[scenario_runs(sc)$solve == "jl_ok"],
                   "finished")
  expect_identical(as.character(.drs_rec(d2)$status), "running")
})
