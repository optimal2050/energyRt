# @covers .executeScenario .run_record_finish .run_record_read .rec_objective .rec_claim_solved .run_output_complete depth=S

# The closing run record used to be gated on `wait`:
#     if (record && isTRUE(arg$wait))
# which is right for a solve that genuinely detached -- the solver is a separate
# process and stamping "finished" at launch would be a lie. But `.call_solver()`
# branches to the matrix and NEOS routes BEFORE the `system(wait = arg$wait)`
# call that honours it, so those backends solve inside this session and ignore
# `wait` entirely. Their call blocks for the whole solve and then returned with
# the record still reading `status: running`, `detached: true`, no objective and
# no duration -- for a solve that had finished. The gate is now "did the solve
# complete", which a complete output/ answers.

test_that("the completion gate does not fire on an empty run directory", {
  # the negative half, deterministic: a launched-but-unfinished run has no
  # output/variable_list.csv, so a detached solve is still left `running`
  d <- file.path(tempdir(), "rrc-empty")
  dir.create(d, recursive = TRUE, showWarnings = FALSE)
  on.exit(unlink(d, recursive = TRUE), add = TRUE)
  expect_false(.run_output_complete(d))

  dir.create(file.path(d, "output"), recursive = TRUE, showWarnings = FALSE)
  expect_false(.run_output_complete(d))
  writeLines("x", file.path(d, "output", "variable_list.csv"))
  expect_true(.run_output_complete(d))
})

# This test used to solve the matrix route with `wait = FALSE` and assert that
# the call nonetheless finished and closed its record -- true while the route
# could not detach. It can now: the write phase leaves the solve arguments and
# a driver beside the matrix, so `wait = FALSE` launches a child and returns,
# and the record is closed by that child (pinned in test-mm-detached.R, "mm_run
# closes the run record the parent left open"). What belongs HERE is the gate
# itself: a solve that completed in this session closes its record, whatever
# `wait` was asked for.
test_that("a matrix-route solve closes its record on completion", {
  skip_if_not_installed("multimod")
  skip_if_not_installed("highs")

  path <- file.path(tempdir(), "rrc-mm", "rrcmm")
  unlink(dirname(path), recursive = TRUE)
  on.exit(unlink(dirname(path), recursive = TRUE), add = TRUE)

  sc <- suppressWarnings(suppressMessages(
    interpolate_model(sp_tech(c(100, 100, 100), optret = FALSE, name = "rrcmm"),
                      name = "rrcmm", path = path)))
  sol <- suppressWarnings(suppressMessages(
    solve_scenario(sc, solver = solver_options$mm_highs, verbose = FALSE)))

  lbl <- sol@misc$run
  expect_true(nzchar(lbl))
  run_dir <- file.path(sol@path, "runs", lbl)
  expect_true(.run_output_complete(run_dir))

  rec <- scenario_run_info(sol, lbl)
  expect_false(identical(rec$status, "running"))
  # the solution was read back in this call, so the record can show its value:
  # `solved` and an objective travel together (see the invariant below)
  expect_identical(rec$status, "solved")
  expect_true(is.finite(rec$objective %||% NA_real_))
  expect_true(is.numeric(rec$duration_sec) && !is.na(rec$duration_sec))
})

# --- the objective invariant ------------------------------------------------ #
# `solved` is a claim the record must be able to back, and the objective is the
# value that backs it: a record reading `status: solved` with `objective: NA`
# says a solution was read while being unable to show it, and every reader of
# `status` -- scenario_runs(), get_status(), read_sequence(), the base-year
# source picker -- would carry the claim forward.
#
# The reachable reading is NOT a missing variable: `new("modOut")` ships all
# declared variables, so `vObjective` is normally present and EMPTY when its
# output file was never written, while `@stage` reads "solved" from the run's
# own log.csv (R/read.R). The two facts are independent, which is right;
# nothing asserted the pair, which was not.

rrc_scen <- function(objective = NULL, stage = "solved", name = "RRCINV") {
  s <- new("scenario")
  s@name <- name
  s@modOut <- new("modOut")
  s@modOut@stage <- stage
  if (!is.null(objective)) {
    v <- newVariable("vObjective")
    v@data <- data.frame(value = as.numeric(objective))
    s@modOut@variables$vObjective <- v
  }
  s
}

rrc_rec_dir <- function(key, ...) {
  d <- file.path(tempdir(), paste0("rrc-inv-", key))
  unlink(d, recursive = TRUE)
  dir.create(d, recursive = TRUE, showWarnings = FALSE)
  yaml::write_yaml(
    c(list(label = key, scenario = "RRCINV", status = "running",
           started = .registry_now()), list(...)),
    file.path(d, "run.yml"))
  d
}

rrc_read <- function(d) yaml::read_yaml(file.path(d, "run.yml"))

test_that("optimal with no objective is recorded unknown, not solved", {
  d <- rrc_rec_dir("demote")
  on.exit(unlink(d, recursive = TRUE), add = TRUE)
  expect_warning(.run_record_finish(rrc_scen(), list(run.dir = d), "solved"),
                 "no objective came back")
  rec <- rrc_read(d)
  # `unknown`, not `finished`: finished means the solver ran and the solution
  # was deliberately not read, which is a choice; this is ignorance
  expect_identical(rec$status, "unknown")
  # the solver's own verdict is kept beside it
  expect_identical(rec$stage, "solved")
  expect_true(is.na(rec$objective))
})

test_that("the warning names which reading came back empty", {
  d <- rrc_rec_dir("why")
  on.exit(unlink(d, recursive = TRUE), add = TRUE)
  expect_warning(.run_record_finish(rrc_scen(), list(run.dir = d), "solved"),
                 "came back empty")
  # and the record is written even when the caller catches the warning
  expect_identical(
    tryCatch(.run_record_finish(rrc_scen(), list(run.dir = d), "solved"),
             warning = function(w) "caught"), "caught")
  expect_identical(rrc_read(d)$status, "unknown")
})

test_that("a known objective is never replaced by NA", {
  # the matrix route: the process that solved closed the record with the
  # objective the solver reported (.run_record_close()), and the finish in the
  # parent used to overwrite it unconditionally -- which is how a record came
  # to read `solved` with no number
  d <- rrc_rec_dir("keep", objective = 1234.5)
  on.exit(unlink(d, recursive = TRUE), add = TRUE)
  expect_no_warning(.run_record_finish(rrc_scen(), list(run.dir = d),
                                       "solved"))
  rec <- rrc_read(d)
  expect_identical(rec$status, "solved")
  expect_equal(rec$objective, 1234.5)
})

test_that("a solution carrying its objective is recorded solved", {
  d <- rrc_rec_dir("ok")
  on.exit(unlink(d, recursive = TRUE), add = TRUE)
  expect_no_warning(.run_record_finish(rrc_scen(objective = 42),
                                       list(run.dir = d), "solved"))
  rec <- rrc_read(d)
  expect_identical(rec$status, "solved")
  expect_equal(rec$objective, 42)
})

test_that("a status other than solved is written as it is", {
  for (st in c("finished", "not-optimal", "failed", "interrupted")) {
    d <- rrc_rec_dir(st)
    expect_no_warning(.run_record_finish(rrc_scen(), list(run.dir = d), st))
    expect_identical(rrc_read(d)$status, st)
    unlink(d, recursive = TRUE)
  }
})

test_that(".rec_objective says why the objective is missing", {
  expect_match(.rec_objective(rrc_scen())$why, "came back empty")
  s <- rrc_scen()
  s@modOut@variables$vObjective <- NULL     # not even declared
  expect_match(.rec_objective(s)$why, "no `vObjective` variable")
  got <- .rec_objective(rrc_scen(objective = 7))
  expect_equal(got$value, 7)
  expect_identical(got$why, "")
})
