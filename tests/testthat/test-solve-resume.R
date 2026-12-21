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
    write_model(sc, solver = solver_options$glpk)))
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

# The writers fill the exchange formats a preset leaves empty (the matrix route
# sets both to arrow), and the fingerprint recorded with a written run carries
# the filled values. The fingerprint resolves them the same way, so the bare
# preset of a later session matches the run it wrote.
test_that("the fingerprint resolves the formats a writer fills", {
  ff <- function(...) .fingerprint_formats(list(...))[c("export_format", "import_format")]
  # matrix route: always arrow, whatever the preset or the old run record says
  expect_identical(ff(lang = "mm"), list(export_format = "arrow", import_format = "arrow"))
  expect_identical(ff(lang = "mm"), ff(lang = "mm", export_format = "feather", import_format = "feather"))
  # JuMP / Pyomo: the exchange option fills an empty preset
  old <- set_exchange_format("arrow")
  on.exit(options::opt_set("exchange_format", old, env = "energyRt"), add = TRUE)
  expect_identical(ff(lang = "JuMP"), list(export_format = "arrow", import_format = "arrow"))
  expect_identical(ff(lang = "PYOMO", export_format = "SQLite")$import_format, "csv")
  # GAMS: none named -> gms; a value the writer set resolves to itself
  expect_identical(ff(lang = "GAMS"), list(export_format = "gms", import_format = "gms"))
  expect_identical(ff(lang = "GAMS", export_format = "gms", import_format = "gms")$import_format, "gms")
  expect_identical(ff(lang = "GAMS", import_format = "csv")$import_format, "gdx")
  # GLPK: untouched
  expect_null(ff(lang = "GLPK")$export_format)
  # resolved twice is resolved once
  for (l in c("mm", "JuMP", "PYOMO", "GAMS", "GLPK")) {
    s <- .fingerprint_formats(list(lang = l))
    expect_identical(.fingerprint_formats(s), s)
  }
})

test_that("a matrix-route run written with a bare preset is resumed, not written again", {
  skip_if_not_installed("multimod")
  path <- file.path(tempdir(), "sr-mm", "SRMM")
  unlink(dirname(path), recursive = TRUE)
  on.exit(unlink(dirname(path), recursive = TRUE), add = TRUE)
  sc <- suppressWarnings(suppressMessages(
    interpolate_model(sp_tech(c(100, 100, 100), optret = FALSE, name = "SRMM"),
                      name = "SRMM", path = path)))
  # keep_mps: the matrix is otherwise gzipped away after the decode, and its
  # time stamp is what shows that the write did not run again
  slv <- solver_options$mm_highs
  slv$keep_mps <- TRUE
  w <- suppressWarnings(suppressMessages(write_model(sc, solver = slv)))
  run_dir <- file.path(w@path, "runs", w@misc$run)
  mps <- file.path(run_dir, "model.mps")
  expect_true(file.exists(mps))
  t0 <- file.mtime(mps)
  Sys.sleep(1.1)
  # the scenario as interpolated, with the preset as shipped: nothing copied
  # from the written run
  expect_output(sol <- suppressWarnings(
    solve_scenario(sc, solver = slv, verbose = 1)),
    "Reusing the model already written")
  expect_identical(file.mtime(mps), t0)       # the matrix was not written again
  expect_true(isTRUE(sol@status$optimal))
})

test_that("write_model() keeps a run that already holds the problem", {
  skip_if_no_solver()
  x <- sr_write("wkeep")
  on.exit(unlink(dirname(x$scen@path), recursive = TRUE), add = TRUE)
  sr_mark(x$run_dir)

  # the same problem written again: skipped, and it says so
  expect_output(w2 <- suppressWarnings(
    write_model(x$scen, solver = solver_options$glpk, verbose = 1)),
    "already written")
  expect_true(sr_marked(x$run_dir))
  expect_identical(w2@misc$run, x$written@misc$run)
  expect_identical(scenario_run_info(w2, w2@misc$run)$status, "written")

  # solved since: still the same problem's files, still skipped, still solved
  sol <- suppressWarnings(suppressMessages(
    solve_scenario(x$scen, solver = solver_options$glpk)))
  expect_true(sr_marked(x$run_dir))
  w3 <- suppressWarnings(suppressMessages(
    write_model(x$scen, solver = solver_options$glpk)))
  expect_true(sr_marked(x$run_dir))
  expect_identical(scenario_run_info(w3, w3@misc$run)$status, "solved")

  # overwrite = TRUE writes it again
  w4 <- suppressWarnings(suppressMessages(
    write_model(x$scen, solver = solver_options$glpk, overwrite = TRUE)))
  expect_false(sr_marked(x$run_dir))
  expect_identical(scenario_run_info(w4, w4@misc$run)$status, "written")
})

test_that("write_model() writes again when the problem changed", {
  skip_if_no_solver()
  x <- sr_write("wchg")
  on.exit(unlink(dirname(x$scen@path), recursive = TRUE), add = TRUE)
  sr_mark(x$run_dir)
  sc2 <- suppressWarnings(suppressMessages(
    interpolate_model(sp_tech(c(10, 10, 10), optret = FALSE, name = "WCHG"),
                      name = "WCHG", path = x$scen@path, overwrite = TRUE)))
  suppressWarnings(suppressMessages(write_model(sc2, solver = solver_options$glpk)))
  expect_false(sr_marked(x$run_dir))
})
