# @covers .executeScenario .run_record_finish .run_output_complete depth=S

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

test_that("a backend that cannot detach still closes its run record", {
  skip_if_not_installed("multimod")
  skip_if_not_installed("highs")

  path <- file.path(tempdir(), "rrc-mm", "rrcmm")
  unlink(dirname(path), recursive = TRUE)
  on.exit(unlink(dirname(path), recursive = TRUE), add = TRUE)

  sc <- suppressWarnings(suppressMessages(
    interpolate_model(sp_tech(c(100, 100, 100), optret = FALSE, name = "rrcmm"),
                      name = "rrcmm", path = path)))
  sol <- suppressWarnings(suppressMessages(
    solve_scenario(sc, solver = solver_options$mm_highs, wait = FALSE)))

  lbl <- sol@misc$run
  expect_true(nzchar(lbl))
  run_dir <- file.path(sol@path, "runs", lbl)

  # the solve really did finish inside this call, despite wait = FALSE
  expect_true(.run_output_complete(run_dir))

  rec <- scenario_run_info(sol, lbl)
  expect_false(identical(rec$status, "running"))
  # read.solution follows `wait`, so the solution was not read back and
  # optimality is unknown -- "finished", not "solved"
  expect_identical(rec$status, "finished")
  expect_true(is.numeric(rec$duration_sec) && !is.na(rec$duration_sec))
})
