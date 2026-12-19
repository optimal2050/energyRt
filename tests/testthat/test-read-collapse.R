# @covers read_solution import_solution .read_wait_for_output depth=S

# read_solution() and import_solution() were split the wrong way: only
# read_solution() could reach a foreign directory (`solver.dir=`), and only
# import_solution() could save -- so "solve outside R and keep the result"
# needed two calls, and the guard that exists to stop an empty read being
# saved sat on the branch that could not reach the external directory.
# One verb now, with `dir =`, `save =` and `wait =`.

rc_scen <- function(tag) {
  path <- file.path(tempdir(), paste0("rc-", tag), toupper(tag))
  unlink(dirname(path), recursive = TRUE)
  suppressWarnings(suppressMessages(
    interpolate_model(sp_tech(c(100, 100, 100), optret = FALSE,
                              name = toupper(tag)),
                      name = toupper(tag), path = path)))
}

test_that("read_solution(save = TRUE) persists a recorded run", {
  skip_if_no_solver()
  sc <- rc_scen("save")
  on.exit(unlink(dirname(sc@path), recursive = TRUE), add = TRUE)
  sol <- suppressWarnings(suppressMessages(
    solve_scenario(sc, solver = solver_options$glpk, read.solution = FALSE)))
  lbl <- sol@misc$run

  kept <- suppressWarnings(suppressMessages(
    read_solution(sol, run = lbl, save = TRUE)))
  expect_true(isTRUE(kept@status$solved))

  # it survives the session: a fresh load sees the solution
  ld <- suppressWarnings(suppressMessages(
    load_scenario(kept@path, env = NULL, verbose = FALSE)))
  obj <- tryCatch(get_variable(ld, "vObjective")$value[1],
                  error = function(e) NA_real_)
  expect_true(is.finite(obj))
})

test_that("a solve outside the run system is read back AND kept in one call", {
  skip_if_no_solver()
  sc <- rc_scen("ext")
  on.exit(unlink(dirname(sc@path), recursive = TRUE), add = TRUE)
  d <- file.path(tempdir(), "rc-ext-dir")
  unlink(d, recursive = TRUE)
  on.exit(unlink(d, recursive = TRUE), add = TRUE)

  # an external directory: no run record is kept for it
  invisible(suppressWarnings(suppressMessages(
    solve_scenario(sc, solver = solver_options$glpk, solver.dir = d))))
  expect_true(file.exists(file.path(d, "output", "variable_list.csv")))

  # impossible before: read_solution() could reach `d` but not save;
  # import_solution() could save but not reach `d`
  kept <- suppressWarnings(suppressMessages(
    read_solution(sc, dir = d, save = TRUE)))
  expect_true(isTRUE(kept@status$solved))
  obj <- tryCatch(get_variable(kept, "vObjective")$value[1],
                  error = function(e) NA_real_)
  expect_true(is.finite(obj))
})

test_that("import_solution() still works, and says it is deprecated", {
  skip_if_no_solver()
  sc <- rc_scen("imp")
  on.exit(unlink(dirname(sc@path), recursive = TRUE), add = TRUE)
  sol <- suppressWarnings(suppressMessages(
    solve_scenario(sc, solver = solver_options$glpk, read.solution = FALSE)))

  energyRt:::.en_deprecate_reset()
  expect_warning(
    out <- suppressMessages(import_solution(sol, run = sol@misc$run,
                                            verbose = FALSE)),
    "deprecated")
  expect_true(isTRUE(out@status$solved))
  # warns once per session
  expect_silent(suppressMessages(
    import_solution(sol, run = sol@misc$run, verbose = FALSE)))
})

test_that("wait returns at once on a complete run and times out otherwise", {
  skip_if_no_solver()
  sc <- rc_scen("wait")
  on.exit(unlink(dirname(sc@path), recursive = TRUE), add = TRUE)
  sol <- suppressWarnings(suppressMessages(
    solve_scenario(sc, solver = solver_options$glpk, read.solution = FALSE)))

  t0 <- Sys.time()
  out <- suppressWarnings(suppressMessages(
    read_solution(sol, run = sol@misc$run, wait = TRUE)))
  expect_lt(as.numeric(difftime(Sys.time(), t0, units = "secs")), 10)
  expect_true(isTRUE(out@status$solved))

  empty <- file.path(tempdir(), "rc-empty-wait")
  dir.create(empty, recursive = TRUE, showWarnings = FALSE)
  on.exit(unlink(empty, recursive = TRUE), add = TRUE)
  expect_error(read_solution(sol, dir = empty, wait = 1),
               "still incomplete")

  # a solved scenario carries its active run, which is what `wait` waits
  # for; one that was never solved has nothing to wait for
  expect_error(read_solution(sc, wait = 1), "needs to know what to wait for")
})

test_that("save refuses when nothing was read", {
  sc <- rc_scen("none")
  on.exit(unlink(dirname(sc@path), recursive = TRUE), add = TRUE)
  empty <- file.path(tempdir(), "rc-none-dir")
  dir.create(empty, recursive = TRUE, showWarnings = FALSE)
  on.exit(unlink(empty, recursive = TRUE), add = TRUE)
  # nothing to import: it must not save an empty store
  expect_error(suppressWarnings(suppressMessages(
    read_solution(sc, dir = empty, save = TRUE))))
})
