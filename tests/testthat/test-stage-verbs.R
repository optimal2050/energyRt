# @covers write interpolate read solve .solve_model_method depth=I

# Each of the four stages has a long `verb_class()` name and a short bare verb.
# The short verbs are the names an object-first binding (R6, Python) uses with
# the receiver on the left, so they are the cross-language spelling rather than
# sugar. Three already existed as S4 generics (`interpolate`, `read`, `solve`);
# `write` is base::write() promoted, with base behaviour preserved.

test_that("write() is base::write() for everything that is not a scenario", {
  expect_true(isGeneric("write"))
  f <- tempfile(); on.exit(unlink(f), add = TRUE)
  write(1:3, file = f)
  expect_identical(readLines(f), "1 2 3")
  f2 <- tempfile(); on.exit(unlink(f2), add = TRUE)
  write(c("a", "b"), f2)                  # `file` positional, as base takes it
  expect_identical(readLines(f2), c("a", "b"))
})

test_that("write() on a scenario is the write stage, and takes no file", {
  sc <- suppressWarnings(suppressMessages(
    interpolate_model(sp_tech(c(100, 100, 100), optret = FALSE, name = "SV"),
                      name = "SV")))
  d <- file.path(tempdir(), "sv-write"); unlink(d, recursive = TRUE)
  on.exit(unlink(d, recursive = TRUE), add = TRUE)

  out <- suppressWarnings(suppressMessages(
    write(sc, solver.dir = d, solver = solver_options$glpk)))
  expect_s4_class(out, "scenario")
  expect_true(isTRUE(out@status$script))
  expect_true(file.exists(file.path(d, "energyRt.mod")))

  # a scenario's destination is a run or a directory, never a `file`
  expect_error(write(sc, file = "nope"), "takes no `file`")
})

test_that("interpolate() is the interpolate stage", {
  mod <- sp_tech(c(100, 100, 100), optret = FALSE, name = "SV2")
  sc <- suppressWarnings(suppressMessages(interpolate(mod, name = "SV2_SHORT")))
  expect_s4_class(sc, "scenario")
  expect_identical(sc@name, "SV2_SHORT")
  expect_true(isTRUE(sc@status$interpolated))
})

test_that("solve(model, name) honours the name instead of discarding it", {
  skip_if_no_solver()
  mod <- sp_tech(c(100, 100, 100), optret = FALSE, name = "SV3")
  # the `b = "character"` signature exists for the name; both methods used to
  # drop it, so the scenario came back called after the model
  out <- suppressWarnings(suppressMessages(
    solve(mod, "SV3_NAMED", solver = solver_options$glpk)))
  expect_identical(out@name, "SV3_NAMED")
  expect_true(isTRUE(out@status$optimal))
})

test_that("a logical `run` is deprecated in favour of the label", {
  skip_if_no_solver()
  path <- file.path(tempdir(), "sv-runlog", "SV4")
  unlink(dirname(path), recursive = TRUE)
  on.exit(unlink(dirname(path), recursive = TRUE), add = TRUE)
  sc <- suppressWarnings(suppressMessages(
    interpolate_model(sp_tech(c(100, 100, 100), optret = FALSE, name = "SV4"),
                      name = "SV4", path = path)))

  energyRt:::.en_deprecate_reset()
  expect_warning(
    suppressMessages(solve_scenario(sc, solver = solver_options$glpk,
                                    run = TRUE)),
    "label")
  # a character run is the supported spelling: no deprecation warning.
  # (not expect_silent -- the solver itself prints to stdout)
  energyRt:::.en_deprecate_reset()
  seen <- character()
  withCallingHandlers(
    suppressMessages(solve_scenario(sc, solver = solver_options$glpk,
                                    run = "named_run")),
    warning = function(cnd) {
      seen <<- c(seen, conditionMessage(cnd))
      invokeRestart("muffleWarning")
    })
  expect_false(any(grepl("is the run's LABEL", seen, fixed = TRUE)))
})
