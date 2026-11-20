# @covers write_script get_data_slot .sm_to_glpk depth=I

# An on-disk scenario's `@data` slots are empty by design (measured: 62 rows
# across 6 parameters, against 1484 across 206 in memory) -- the tables live in
# the parameter store. Every writer therefore reads through `get_data_slot()`
# rather than `@data`: `.sm_to_glpk()` (R/write_glpk.R), and the GAMS, Pyomo and
# JuMP equivalents, all open with `obj@data <- get_data_slot(obj)`, while the
# `mm` route hands multimod the store to read as it streams the matrix. This
# pins that: the written model must not depend on the storage mode.
#
# It is a standing guard, not a bug fix. The accessor discipline arrived with
# 43bfa331 ("Timeslice maps as rules: tables dropped after interpolation"), and
# it is easy to reintroduce `@data` in a writer without noticing, because an
# in-memory build would still be correct.

.wod_models <- function() {
  tm_file <- NULL
  for (cand in c(testthat::test_path("fixtures", "testing-models.R"),
                 "data-raw/testing-models.R",
                 file.path("..", "..", "data-raw", "testing-models.R"))) {
    if (file.exists(cand)) { tm_file <- cand; break }
  }
  skip_if(is.null(tm_file), "fixtures/testing-models.R not available")
  source(tm_file, local = TRUE)
  tm_weather()
}

test_that("the write stage emits a full model for an on-disk scenario", {
  mod <- .wod_models()

  mem <- suppressWarnings(suppressMessages(
    interpolate_model(mod, name = "wod_mem", ondisk = FALSE, sparse = TRUE)))

  store <- file.path(tempdir(), "wod_store")
  unlink(store, recursive = TRUE)
  on.exit(unlink(store, recursive = TRUE), add = TRUE)
  disk <- suppressWarnings(suppressMessages(
    interpolate_model(mod, name = "wod_disk", ondisk = TRUE, path = store,
                      sparse = TRUE, overwrite = TRUE)))

  expect_false(isOnDisk(mem@modInp))
  expect_true(isOnDisk(disk@modInp))

  d_mem  <- file.path(tempdir(), "wod_w_mem")
  d_disk <- file.path(tempdir(), "wod_w_disk")
  unlink(c(d_mem, d_disk), recursive = TRUE)
  on.exit(unlink(c(d_mem, d_disk), recursive = TRUE), add = TRUE)

  suppressWarnings(suppressMessages(
    write_script(mem, solver.dir = d_mem, solver = solver_options$glpk)))
  suppressWarnings(suppressMessages(
    write_script(disk, solver.dir = d_disk, solver = solver_options$glpk)))

  f_mem  <- file.path(d_mem, "energyRt.dat")
  f_disk <- file.path(d_disk, "energyRt.dat")
  expect_true(file.exists(f_mem))
  expect_true(file.exists(f_disk))

  # the data file carries the parameter tables: an empty model is orders of
  # magnitude smaller, so size alone separates the two cases decisively
  expect_gt(file.size(f_mem), 1000)
  expect_equal(file.size(f_disk), file.size(f_mem))
})
