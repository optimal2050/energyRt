# =========================================================================== #
# What completes a weather series: a 0, a coarser value, or `defVal`, the value
# of the timeslices and regions the series gives no row for.
#
# @covers pWeather mWeatherRegionAt depth=S backends=glpk
# =========================================================================== #

for (rd in names(wg_reader)) {
  local({
    rd <- rd
    test_that(paste0(rd, ": a 0 and a coarser series are complete"), {
      zero <- wg_rows()
      zero$wval[zero$timeslice == "SUM"] <- 0
      expect_s4_class(wg_interp(wg_model(rd, zero)), "scenario")
      expect_s4_class(wg_interp(wg_model(rd, wg_rows("ANNUAL"), "ANNUAL")), "scenario")
    })
    test_that(paste0(rd, ": defVal fills timeslices and regions"), {
      s <- wg_series(wg_interp(wg_model(rd, wg_rows("WIN", "R2"), defVal = 0.5)))
      expect_equal(s$value[s$region == "R1"], c(0.5, 0.5))
      expect_equal(s$value[s$region == "R2"], c(0.5, 1))
    })
  })
}

test_that("defVal = 0 is a declared value", {
  s <- wg_series(wg_interp(wg_model("supply", wg_rows("WIN"), defVal = 0)))
  expect_equal(s$value[s$timeslice == "WIN"], c(1, 1))
  expect_true(all(s$value[s$timeslice == "SUM"] == 0))
})

test_that("defVal does not turn a finer series into a coarser one", {
  expect_error(wg_interp(wg_model("supply", wg_fine(), "PART", defVal = 0)), "series is finer")
})

test_that("defVal fills one weather year", {
  w <- rbind(cbind(wg_rows(), wyear = 2019L), cbind(wg_rows("WIN"), wyear = 2020L))
  s <- wg_interp(wg_model("supply", w, defVal = 0.5), wyear = 2019:2020)
  d <- as.data.frame(get_data_slot(s@modInp@parameters$pWeather))
  expect_setequal(paste(d$wyear, d$region, d$timeslice)[d$value == 0.5],
                  c("2020 R1 SUM", "2020 R2 SUM"))
})

test_that("a series with a region slot does not reach other regions", {
  expect_error(wg_interp(wg_model("supply", wg_rows(region = "R1"), region = "R1", defVal = 0)),
               "cannot be resolved")
})

test_that("config@defVal$pWeather holds for the series without their own", {
  m <- wg_model("supply", wg_rows("WIN"))
  m@config@defVal <- data.frame(pWeather = 0.5)
  s <- wg_interp(m)
  expect_equal(wg_series(s)$value, c(0.5, 1, 0.5, 1))
  expect_equal(unname(s@modInp@parameters$pWeather@defVal[1]), 0)
  m <- wg_model("supply", wg_rows("WIN"), defVal = 0.25)
  m@config@defVal <- data.frame(pWeather = 0.5)
  expect_equal(wg_series(wg_interp(m))$value, c(0.25, 1, 0.25, 1))
})

test_that("defVal = 0 under an efficiency that divides is an error", {
  m <- wg_model("supply", wg_rows("WIN"), defVal = 0)
  tec <- newTechnology("DIV", input = list(comm = "GAS"), output = list(comm = "ELC"),
                       ceff = data.frame(comm = c("GAS", "ELC"), cinp2use = c(1, NA), cact2cout = c(NA, 1)),
                       cap2act = 1, weather = wg_link(comm = "ELC", wcact2cout = 1))
  expect_error(wg_interp(add(m, tec)), "0 value .* divides")
})

test_that("levcost counts the gaps at their default", {
  w <- newWeather("W", timeframe = "SEASON", defVal = 0,
                  weather = data.frame(timeslice = "WIN", wval = 1))
  f <- energyRt:::.levcost_fill_weather(w, list(ANNUAL = "ANNUAL", SEASON = wg_ss))
  expect_equal(f@weather$wval, c(1, 0))
  expect_equal(f@weather$timeslice, wg_ss)
  w@defVal <- data.frame()
  expect_equal(nrow(energyRt:::.levcost_fill_weather(w, list(SEASON = wg_ss))@weather), 1L)
})

test_that("the filled series solves as the written one", {
  skip_if_no_solver()
  full <- wg_rows()
  full$wval[full$timeslice == "SUM"] <- 0.5
  obj <- function(m, eng) {
    s <- suppressMessages(suppressWarnings(solve_scenario(
      wg_interp(m), solver = solver_options[[eng]], force = TRUE)))
    sum(as.data.frame(getData(s, "vObjective", merge = TRUE))$value)
  }
  a <- obj(wg_model("supply", full), "glpk")
  # 2 regions x 2 seasons x 10, of which 4 or 2 at the price of 1
  expect_equal(a, 2 * ((6 * 100 + 4) + (8 * 100 + 2)))
  expect_equal(obj(wg_model("supply", wg_rows("WIN"), defVal = 0.5), "glpk"), a)
  # a coarser value covers the timeslice: nothing is added to it
  expect_equal(obj(wg_model("supply", wg_rows("ANNUAL"), "ANNUAL", defVal = 0.5), "glpk"),
               2 * 2 * (6 * 100 + 4))
})
