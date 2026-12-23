# `technology@input$combustion` defaults to 0: an input emits only where it is
# declared. `check_combustion()` lists the inputs with emission factors that do
# not burn, and interpolation prints them.

cb_model <- function(combustion = NA_real_) {
  newModel(
    "cb", region = "R1", calendar = en_calendars[["d1_h1"]],
    horizon = newHorizon(2025), discount = 0,
    repo = newRepository("r",
      newCommodity("COA", timeframe = "ANNUAL",
                   emis = data.frame(comm = "CO2", emis = 1)),
      newCommodity("CO2", timeframe = "ANNUAL"),
      newCommodity("ELC", timeframe = "ANNUAL"),
      newCommodity("WAT", timeframe = "ANNUAL"),
      newSupply("SUP_COA", commodity = "COA",
                supply = data.frame(region = "R1", cost = 1)),
      newSupply("SUP_WAT", commodity = "WAT",
                supply = data.frame(region = "R1", cost = 0)),
      newDemand("DEM_ELC", commodity = "ELC",
                demand = data.frame(region = "R1", demand = 10)),
      newTechnology("ECOA",
        input = data.frame(comm = c("COA", "WAT"),
                           group = c("f", "f"),
                           combustion = c(combustion, NA)),
        output = list(comm = "ELC"),
        group = list(group = "f"),
        geff = list(group = "f", ginp2use = 1),
        cap2act = 1)))
}

test_that("an emitting input without combustion is listed as not declared", {
  cb <- check_combustion(cb_model())
  expect_equal(cb$tech, "ECOA")
  expect_equal(cb$comm, "COA")          # WAT has no emission factors
  expect_true(is.na(cb$combustion))
})

test_that("a declared 0 is listed, a declared share is not", {
  expect_equal(check_combustion(cb_model(0))$combustion, 0)
  expect_equal(nrow(check_combustion(cb_model(1))), 0L)
  expect_equal(nrow(check_combustion(cb_model(0.5))), 0L)
})

test_that("a combustion beyond 1 or -1 is listed and printed", {
  cb <- check_combustion(cb_model(90))
  expect_equal(cb$issue, "beyond 1")
  expect_equal(check_combustion(cb_model(-1.2))$issue, "beyond 1")
  expect_equal(nrow(check_combustion(cb_model(-0.9))), 0L)
  expect_equal(check_combustion(cb_model(0))$issue, "not burnt")
  out <- capture.output(suppressWarnings(interpolate_model(
    cb_model(90), name = "cb_f", ondisk = FALSE, verbose = 1)))
  expect_true(any(grepl("ECOA: COA (90)", out, fixed = TRUE)))
  expect_false(any(grepl("not burnt", out)))
})

test_that("interpolation prints the inputs that are not burnt", {
  out <- capture.output(suppressWarnings(interpolate_model(
    cb_model(), name = "cb_i", ondisk = FALSE, verbose = 1)))
  expect_true(any(grepl("not burnt", out)))
  expect_true(any(grepl("ECOA: COA (not declared)", out, fixed = TRUE)))
})

test_that("the fuel emission map holds only the inputs that burn", {
  skip_if_tier_below("fast")
  off <- suppressWarnings(interpolate_model(cb_model(), name = "cb_off",
                                            ondisk = FALSE, verbose = 0))
  on <- suppressWarnings(interpolate_model(cb_model(1), name = "cb_on",
                                           ondisk = FALSE, verbose = 0))
  rows <- function(s) {
    d <- .gds(s, "mTechEmsFuel")
    if (is.null(d)) 0L else nrow(d)
  }
  expect_equal(rows(off), 0L)
  expect_gt(rows(on), 0L)
})
