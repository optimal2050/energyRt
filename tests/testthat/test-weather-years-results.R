# =========================================================================== #
# Reading the results of a scenario operated in several weather years.
#
# `getData()` keeps the weather years apart in the `wyear` column. The readers
# that total a year (mixes, maps, reports, levelised costs) read the mean over
# the weather years, weighted as the scenario weighs them; a profile over
# timeslices is one weather year's; `verify_solution()` checks each weather
# year on its own.
#
# @covers getData getMix verify_solution depth=S backends=glpk
# =========================================================================== #

wr_cal <- function() {
  newCalendar(timetable = make_timetable(
    struct = list(ANNUAL = "ANNUAL", SEASON = c("WIN", "SUM"))), name = "wrcal")
}

# wind limited by the weather year, imports for the rest, demand 3 a season
wr_model <- function(name = "wr", wyear = NULL) {
  w <- newWeather(
    name = "WWIN", timeframe = "SEASON",
    weather = data.frame(wyear = rep(c(2019L, 2020L), each = 2), region = "R1",
                         timeslice = rep(c("WIN", "SUM"), 2),
                         wval = c(0.9, 0.6, 0.45, 0.3)))
  newModel(name, calendar = wr_cal(), region = "R1",
           horizon = newHorizon(2025), discount = 0,
           repo = newRepository("r",
             newCommodity("ELC", timeframe = "SEASON"),
             newDemand("DE", commodity = "ELC",
                       demand = data.frame(timeslice = c("WIN", "SUM"),
                                           demand = 3)),
             newImport("IMP", commodity = "ELC",
                       import = data.frame(price = 100)),
             newTechnology(
               "EWIN", output = list(comm = "ELC"),
               # built to its limit; a small running cost keeps the wind at what
               # the demand takes
               capacity = data.frame(cap.up = 10),
               invcost = data.frame(invcost = 1),
               varom = data.frame(varom = 0.01),
               weather = data.frame(weather = "WWIN", waf.up = 1),
               af = data.frame(af.up = 1),
               vintage = data.frame(olife = 30L), cap2act = 1),
             w))
}

wr_solve <- function(wyear, name = "wr") {
  mod <- wr_model(name)
  # named values are weights, declared on the model
  if (!is.null(names(wyear))) {
    mod@config <- update(mod@config, wyear = wyear)
    wyear <- NULL
  }
  scen <- suppressMessages(suppressWarnings(interpolate_model(
    mod, name = paste0(name, "_i"), ondisk = FALSE, wyear = wyear)))
  suppressMessages(suppressWarnings(solve_scenario(
    scen, solver = solver_options$glpk, force = TRUE)))
}

wr_cache <- new.env()
wr_get <- function(key, wyear) {
  if (is.null(wr_cache[[key]])) wr_cache[[key]] <- wr_solve(wyear, key)
  wr_cache[[key]]
}
wr_two <- function() wr_get("wr2", 2019:2020)
wr_w13 <- function() wr_get("wr13", c(`2019` = 1, `2020` = 3))

wr_annual <- function(s, name, ...) {
  as.data.frame(getData(s, name, merge = TRUE, timeframe = "lowest", ...))
}

test_that("getData keeps the weather years apart by default", {
  skip_if_no_solver()
  a <- wr_annual(wr_two(), "vTechAct")
  expect_setequal(as.character(a$wyear), c("2019", "2020"))
  expect_equal(nrow(a), 2L)
})

test_that("getData reads one weather year when it is named", {
  skip_if_no_solver()
  a <- wr_annual(wr_two(), "vTechAct")
  one <- wr_annual(wr_two(), "vTechAct", wyear = 2020)
  expect_equal(nrow(one), 1L)
  expect_equal(one$value, a$value[a$wyear == "2020"])
})

test_that("getData gives the weighted mean over the weather years", {
  skip_if_no_solver()
  a <- wr_annual(wr_two(), "vTechAct")
  m <- wr_annual(wr_two(), "vTechAct", wyear = "mean")
  expect_false("wyear" %in% names(m))
  expect_equal(m$value, mean(a$value))
  # declared weights, 1 to 3
  b <- wr_annual(wr_w13(), "vTechAct")
  mw <- wr_annual(wr_w13(), "vTechAct", wyear = "mean")
  expect_equal(mw$value, 0.25 * b$value[b$wyear == "2019"] +
                 0.75 * b$value[b$wyear == "2020"])
})

test_that("a weather year with no row counts as zero in the mean", {
  skip_if_no_solver()
  # imports are needed in 2020 only
  imp <- wr_annual(wr_two(), "vImportRow")
  expect_identical(as.character(imp$wyear), "2020")
  m <- wr_annual(wr_two(), "vImportRow", wyear = "mean")
  expect_equal(m$value, imp$value / 2)
})

test_that("the mean leaves a variable with no weather year as it is", {
  skip_if_no_solver()
  cap <- as.data.frame(getData(wr_two(), "vTechCap", merge = TRUE))
  capm <- as.data.frame(getData(wr_two(), "vTechCap", merge = TRUE,
                                wyear = "mean"))
  expect_equal(capm$value, cap$value)
})

test_that("an annual mix is the mean year, not the sum of the weather years", {
  skip_if_no_solver()
  mx <- suppressWarnings(getMix(wr_two(), "generation"))
  val <- function(f) sum(mx$value[mx$flow == f])
  # demand is 6 in each weather year
  expect_equal(val("demand"), 6)
  expect_equal(val("generation") + val("import"), 6)
  one <- suppressWarnings(getMix(wr_two(), "generation", wyear = 2019))
  expect_equal(sum(one$value[one$flow == "generation"]), 6)
  expect_equal(sum(one$value[one$flow == "import"]), 0)
})

test_that("a profile over timeslices is one weather year's", {
  skip_if_no_solver()
  first <- suppressWarnings(getMix(wr_two(), "generation", timeslice = "WIN"))
  expect_equal(first$value[first$flow == "demand"], 3)
  expect_equal(first$value[first$flow == "generation"], 3)       # 2019
  second <- suppressWarnings(getMix(wr_two(), "generation", timeslice = "WIN",
                                    wyear = 2020))
  expect_equal(second$value[second$flow == "generation"], 2.25)
  expect_equal(second$value[second$flow == "import"], 0.75)
  expect_error(getMix(wr_two(), "generation", timeslice = "WIN",
                      wyear = "mean"), "one weather year")
})

test_that("a scenario of one weather year reads as before", {
  skip_if_no_solver()
  s <- wr_get("wr1", 2020)
  a <- wr_annual(s, "vTechAct")
  m <- wr_annual(s, "vTechAct", wyear = "mean")
  expect_equal(m$value, a$value)
  mx <- suppressWarnings(getMix(s, "generation"))
  expect_equal(sum(mx$value[mx$flow == "demand"]), 6)
})

test_that("the scenario plot draws several weather years", {
  skip_if_no_solver()
  skip_if_not_installed("ggplot2")
  expect_s3_class(suppressWarnings(ggplot2::autoplot(wr_two())), "ggplot")
  expect_s3_class(suppressWarnings(ggplot2::autoplot(wr_two(), wyear = 2020)),
                  "ggplot")
})

test_that("the solution is verified in each weather year", {
  skip_if_no_solver()
  v <- suppressMessages(suppressWarnings(verify_solution(wr_two())))
  expect_true(v$ok)
  st <- vapply(v$checks, function(x) x$status %||% "skipped", "")
  expect_identical(unname(st[c("balance", "out_tot", "inp_tot")]),
                   rep("ok", 3))
})
