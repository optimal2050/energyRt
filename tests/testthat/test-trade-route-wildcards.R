# =========================================================================== #
# A trade row with an empty `src` or `dst` holds for every route that matches
# the end it does name; a more specific row wins.
#
# @covers pTradeIrEff pTradeWeatherAf pTradeWeatherAfs mTradeWeatherAfUp depth=S backends=glpk
# =========================================================================== #

tw_routes <- data.frame(src = c("R1", "R2", "R1"), dst = c("R2", "R1", "R3"))

tw_model <- function(trade, link = data.frame(), series = 0.5) {
  cal <- newCalendar(timetable = make_timetable(
    struct = list(ANNUAL = "ANNUAL", SEASON = c("WIN", "SUM"))), name = "twcal")
  rg <- c("R1", "R2", "R3")
  newModel("tw", calendar = cal, region = rg, discount = 0,
           horizon = suppressWarnings(newHorizon(
             intervals = data.frame(start = 2025L, mid = 2025L, end = 2025L))),
           repo = newRepository(
             "r", newCommodity("ELC", timeframe = "SEASON"),
             newDemand("DE", commodity = "ELC", region = "R2", demand = data.frame(demand = 10)),
             newImport("CHEAP", commodity = "ELC", region = "R1", import = data.frame(price = 1)),
             newImport("DEAR", commodity = "ELC", region = rg, import = data.frame(price = 100)),
             newTrade("LINE", commodity = "ELC", routes = tw_routes, trade = trade, cap2act = 1,
                      capacity = data.frame(stock = 8, ncap.up = 0), weather = link),
             newWeather("W", timeframe = "ANNUAL",
                        weather = data.frame(timeslice = "ANNUAL", wval = series))))
}

tw_interp <- function(...) suppressMessages(suppressWarnings(
  interpolate_model(tw_model(...), name = "tw", ondisk = FALSE)))

tw_par <- function(scen, name) {
  d <- as.data.frame(get_data_slot(scen@modInp@parameters[[name]]))
  stats::setNames(d$value, paste(d$src, d$dst))[c("R1 R2", "R1 R3", "R2 R1")]
}

tw_flow <- function(scen) {
  s <- suppressMessages(suppressWarnings(
    solve_scenario(scen, solver = solver_options$glpk, force = TRUE)))
  d <- as.data.frame(getData(s, "vTradeIr", merge = TRUE))
  sum(d$value[d$src == "R1" & d$dst == "R2"])
}

test_that("a row naming one end holds for the routes with that end", {
  e <- tw_par(tw_interp(data.frame(src = c("R1", NA), dst = NA_character_, teff = c(0.9, 0.8))),
              "pTradeIrEff")
  expect_equal(unname(e), c(0.9, 0.9, 0.8))
  e <- tw_par(tw_interp(data.frame(src = c("R1", NA, NA), dst = c("R2", "R1", NA),
                                   teff = c(0.95, 0.9, 0.8))), "pTradeIrEff")
  expect_equal(unname(e), c(0.95, 0.8, 0.9))
})

test_that("a weather link holds for the routes it matches", {
  lk <- function(...) data.frame(weather = "W", ...)
  af <- data.frame(af.up = 1)
  all <- tw_par(tw_interp(af, lk(waf.up = 1)), "pTradeWeatherAf")
  expect_equal(unname(all), c(1, 1, 1))
  one <- tw_par(tw_interp(af, lk(src = "R1", waf.up = 0.7)), "pTradeWeatherAf")
  expect_equal(unname(one), c(0.7, 0.7, NA))
  mix <- tw_par(tw_interp(af, lk(src = c(NA, "R1", "R1"), dst = c(NA, NA, "R2"),
                                 waf.up = c(1, 0.7, 0.5))), "pTradeWeatherAf")
  expect_equal(unname(mix), c(0.5, 0.7, 1))
})

test_that("a link without a route limits the flow as one that names it", {
  skip_if_no_solver()
  lk <- function(...) data.frame(weather = "W", ...)
  # 8 of capacity over the year; the series halves it
  expect_equal(tw_flow(tw_interp(data.frame(af.up = 1))), 8)
  expect_equal(tw_flow(tw_interp(data.frame(af.up = 1), lk(src = "R1", dst = "R2", waf.up = 1))), 4)
  expect_equal(tw_flow(tw_interp(data.frame(af.up = 1), lk(waf.up = 1))), 4)
  expect_equal(tw_flow(tw_interp(data.frame(af.up = 1), lk(src = "R2", waf.up = 1))), 8)
  afs <- data.frame(timeslice = c("WIN", "SUM"), afs.up = 1)
  expect_equal(tw_flow(tw_interp(afs, lk(wafs.up = 1))), 4)
})
