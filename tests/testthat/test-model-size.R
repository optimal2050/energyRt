# size(scenario) reports parameter rows, a variable/constraint estimate from the
# gating maps, and the rows saved by the fold step.

test_that("size(scenario) reports rows, estimates and fold saving", {
  tm_file <- NULL
  for (cand in c(testthat::test_path("fixtures", "testing-models.R"),
                 "data-raw/testing-models.R",
                 file.path("..", "..", "data-raw", "testing-models.R"))) {
    if (file.exists(cand)) { tm_file <- cand; break }
  }
  skip_if(is.null(tm_file), "fixtures/testing-models.R not available")
  source(tm_file, local = TRUE)
  mod <- tm_weather()

  folded <- suppressWarnings(suppressMessages(
    interpolate_model(mod, name = "ms_fold", ondisk = FALSE,
               fold = c("region", "timeslice", "year"), sparse = TRUE)))
  ms <- size(folded)

  expect_s3_class(ms, "energyRt_size")
  # total rows == sum of value-parameter rows
  vp <- Filter(function(p) as.character(p@type) %in% c("numpar", "bounds"),
               folded@modInp@parameters)
  expect_equal(ms$param_rows,
               sum(vapply(vp, function(p) nrow(as.data.frame(get_data_slot(p))), 0L)))
  # fold step recorded a positive saving and the variable/constraint estimate is set
  expect_true(!is.na(ms$rows_saved) && ms$rows_saved >= 0)
  expect_true(ms$before_fold >= ms$param_rows)
  expect_gt(ms$n_var_est, 0)
  expect_gt(ms$n_con_est, 0)

  # an unfolded build reports no fold step
  unfolded <- suppressWarnings(suppressMessages(
    interpolate_model(mod, name = "ms_unfold", ondisk = FALSE, fold = FALSE)))
  expect_true(is.na(size(unfolded)$before_fold))

  expect_output(print(ms), "size: scenario")
})

# @covers size .ms_rows depth=I
test_that("size(scenario) cannot tell the storage modes apart", {
  tm_file <- NULL
  for (cand in c(testthat::test_path("fixtures", "testing-models.R"),
                 "data-raw/testing-models.R",
                 file.path("..", "..", "data-raw", "testing-models.R"))) {
    if (file.exists(cand)) { tm_file <- cand; break }
  }
  skip_if(is.null(tm_file), "fixtures/testing-models.R not available")
  source(tm_file, local = TRUE)
  mod <- tm_weather()

  # `.ms_rows()` reads an on-disk parameter's row count from the stamp recorded
  # at save time rather than from the data. Two ways that went wrong, both
  # measured here on this fixture: a write-back pass (`.interp_write_param()`,
  # `.fold_write_back()`) rewrote the store and left the stamp behind, so the
  # count was the one from some earlier pass -- 151 rows reported against 320;
  # and a parameter emptied and un-marked after being stamped kept the stamp,
  # which an ungated read believed although the store was gone.
  build <- function(nm, ...) suppressWarnings(suppressMessages(
    interpolate_model(mod, name = nm, verbose = FALSE, ...)))
  for (fold in c(FALSE, TRUE)) {
    mem <- build(paste0("msi_mem_", fold), ondisk = FALSE, fold = fold)
    dsk <- build(paste0("msi_dsk_", fold), ondisk = TRUE, fold = fold)
    a <- size(mem); b <- size(dsk)
    info <- paste0("fold = ", fold)
    expect_equal(b$param_rows, a$param_rows, info = info)
    expect_equal(b$n_var_est, a$n_var_est, info = info)
    expect_equal(b$n_con_est, a$n_con_est, info = info)
    # and not merely equal to each other: the on-disk figure is the store's own
    # total, so the pair cannot agree by being wrong together
    vp <- Filter(function(p) as.character(p@type) %in% c("numpar", "bounds"),
                 dsk@modInp@parameters)
    expect_equal(b$param_rows,
                 sum(vapply(vp, function(p)
                   NROW(get_data_slot(p, optional = TRUE)), 0L)), info = info)
  }
})

# --------------------------------------------------------------------------- #
# audit_coefficients(): the written GLPK model re-emitted by glpsol as free
# MPS, summarised per equation family. The fold fixture (cap2act 8760 on an
# annual calendar) pins the numbers: eqTechAfUp carries 8760 on vTechCap
# against 1 on vTechAct, eqTechAfsUp 4380 (afs.up 0.5).

test_that("the free-MPS reader takes one- and two-pair COLUMNS lines", {
  f <- withr::local_tempfile(fileext = ".mps")
  writeLines(c(
    "* comment", "NAME test", "ROWS", " N obj", " L r1[a]", " E r2[b]",
    "COLUMNS",
    " x[1] obj 1 r1[a] 2.5",
    " x[1] r2[b] -0.001",
    " y[2] r1[a] 8760",
    "RHS", " RHS r1[a] 3", "ENDATA"), f)
  m <- energyRt:::.read_free_mps(f)
  expect_equal(m$rows$type, c("N", "L", "E"))
  expect_equal(nrow(m$entries), 4L)
  expect_setequal(m$entries$value[m$entries$row == "r1[a]"], c(2.5, 8760))
  au <- audit_coefficients(f)
  expect_s3_class(au, "coefficient_audit")
  expect_equal(au$summary$nnz, 4L)
  expect_equal(au$families$equation[1], "r1")
  expect_equal(au$families$ratio_max[1], 8760 / 2.5)
  expect_true("objective" %in% au$families$equation)
})

test_that("a scenario audits to the coefficients GLPK writes", {
  skip_if_no_solver()
  scen <- interpolate_model(fold_model(), name = "au_fx", verbose = FALSE)
  au <- audit_coefficients(scen)
  expect_s3_class(au, "coefficient_audit")
  expect_true(file.exists(au$source))
  f <- au$families
  expect_equal(f$max_abs[f$equation == "eqTechAfUp"], 8760)
  expect_equal(f$ratio_max[f$equation == "eqTechAfUp"], 8760)
  expect_equal(f$max_abs[f$equation == "eqTechAfsUp"], 4380)
  expect_equal(f$widest_max[f$equation == "eqTechAfUp"], "vTechCap = 8760")
  expect_equal(f$widest_min[f$equation == "eqTechAfUp"], "vTechAct = 1")
  expect_equal(sum(au$decades$n), au$summary$nnz)
  expect_equal(au$summary$rows_wide, 0L)
  expect_output(print(au), "coefficient audit")
  # a run directory audits the same
  d <- dirname(au$source)
  au2 <- audit_coefficients(d)
  expect_equal(au2$summary$nnz, au$summary$nnz)
})

test_that("size() measures models, repositories and declared objects", {
  k <- topia$modules$electricity
  r <- size(k$repo)
  expect_s3_class(r, "energyRt_size")
  expect_equal(r$dims[["objects"]], length(k$repo@data))
  expect_equal(sum(r$tables$objects), length(k$repo@data))

  w <- size(k$repo@data$WWIN)
  expect_equal(w$tables$rows[w$tables$slot == "weather"],
               nrow(k$repo@data$WWIN@weather))
  expect_true(is.na(w$disk))

  cal <- size(topia$modules$calendars$d365_h24)
  expect_equal(cal$dims[["timeslices"]], 8760L)
  hor <- size(topia$modules$horizons$BY2025_50_by10)
  expect_equal(hor$dims[["milestone_years"]], 4L)

  mod <- newModel("SZ", data = k$repo,
                  calendar = topia$modules$calendars$d365_h24,
                  region = k$regions,
                  horizon = topia$modules$horizons$BY2025_50_by10)
  m <- size(mod)
  expect_equal(m$dims[["regions"]], 12L)
  expect_equal(m$dims[["timeslices"]], 8760L)
  expect_equal(m$dims[["rows"]], r$dims[["rows"]])
  expect_output(print(m), "size: model 'SZ'")

  # a saved model keeps its tables on disk: the rows are read from the stamp
  withr::local_options(energyRt.verbose = FALSE)
  proj <- withr::local_tempdir()
  create_project(proj)
  saved <- suppressMessages(save_model(mod))
  skip_if(isInMemory(saved), "the model stayed in memory")
  d <- size(saved)
  expect_equal(d$tables, m$tables)
  expect_gt(d$disk, 0)
  expect_lt(d$memory, m$memory)
})

test_that("size() keeps the footprint of other objects and refuses a bare scenario", {
  expect_type(size(1), "character")
  expect_named(size(list(a = 1, b = 1:10), level1 = TRUE), c("a", "b"))
  expect_equal(size(1:10, asNumeric = TRUE), as.numeric(utils::object.size(1:10)))
  expect_error(size(new("scenario")), "not interpolated")
  mod <- newModel("SZ2", data = topia$modules$electricity$repo)
  expect_error(suppressWarnings(model_size(mod)), NA)
})
