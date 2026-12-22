# =========================================================================== #
# Weather scaling of timeslice parameters at interpolation: a `w` + column in a
# process's @weather (`wvarom`, `stg.wvarom`, `wcost`, ...) multiplies the
# parameter by coefficient x weather series in each timeslice, with one
# weather year.
# =========================================================================== #

wsc_hrs <- c("d1_h00", "d1_h01", "d2_h00", "d2_h01")
wsc_w <- c(0.8, 1.0, 0.9, 0.95)

wsc_model <- function(name, tech, weather = NULL) {
  cal <- newCalendar(timetable = make_timetable(struct = list(ANNUAL = "ANNUAL", DAY = c("d1", "d2"),
                                                              DAYHOUR = sprintf("h%02d", 0:1))),
                     name = paste0("cal_", name))
  weather <- weather %||% newWeather("WT", timeframe = "DAYHOUR", region = "R1",
                                     weather = data.frame(region = "R1", timeslice = wsc_hrs, wval = wsc_w))
  newModel(name = name, calendar = cal, region = "R1", horizon = newHorizon(2025), discount = 0,
           repo = newRepository(paste0("repo_", name),
             newCommodity("ELC", timeframe = "DAYHOUR"), newCommodity("GAS"), weather, tech,
             newSupply("SUP_GAS", commodity = "GAS", region = "R1", supply = data.frame(cost = 1)),
             newDemand("DEM", commodity = "ELC", region = "R1",
                       demand = data.frame(region = "R1", timeslice = wsc_hrs, demand = 10))))
}

wsc_tech <- function(varom = data.frame(varom = 2), weather = NULL) {
  newTechnology("EGAS", input = list(comm = "GAS"), output = list(comm = "ELC"),
                region = "R1", cap2act = 1, varom = varom, weather = weather,
                ceff = data.frame(comm = "GAS", cinp2use = 0.5),
                capacity = data.frame(region = "R1", stock = 100))
}

wsc_interp <- function(name, tech, ...) {
  suppressMessages(suppressWarnings(
    interpolate_model(wsc_model(name, tech, ...), name = name, overwrite = TRUE)))
}

# @covers pTechVarom depth=I
test_that("wvarom multiplies varom by the series in each timeslice", {
  scen <- wsc_interp("wsc_val", wsc_tech(weather = data.frame(weather = "WT", wvarom = 1.5)))
  p <- as.data.frame(.gds(scen, "pTechVarom"))
  p <- p[p$tech == "EGAS", ]
  # given once, without a timeslice: one row per timeslice after scaling
  expect_setequal(as.character(p$timeslice), wsc_hrs)
  v <- setNames(p$value, p$timeslice)[wsc_hrs]
  expect_equal(unname(v), 2 * 1.5 * wsc_w, tolerance = 1e-12)
})

# @covers eqTechVarom pTechVarom depth=S backends=glpk
test_that("wvarom solves as varom scaled by hand", {
  skip_if_no_solver()
  a <- .fork_objective(.fork_solve(
    wsc_interp("wsc_a", wsc_tech(weather = data.frame(weather = "WT", wvarom = 1))),
    solver_options$glpk))
  b <- .fork_objective(.fork_solve(
    wsc_interp("wsc_b", wsc_tech(varom = data.frame(timeslice = wsc_hrs, varom = 2 * wsc_w))),
    solver_options$glpk))
  expect_false(is.na(a))
  expect_equal(a, b, tolerance = 1e-8)
})

# @covers pTechVarom depth=I
test_that("an undeclared parameter, a gap in the series and several weather years are errors", {
  expect_error(wsc_interp("wsc_def", wsc_tech(varom = NULL,
                                              weather = data.frame(weather = "WT", wvarom = 1))),
               "does not declare")
  gap <- newWeather("WT", timeframe = "DAYHOUR", region = "R1",
                    weather = data.frame(region = "R1", timeslice = wsc_hrs[1:2], wval = 0.9))
  expect_error(wsc_interp("wsc_gap", wsc_tech(weather = data.frame(weather = "WT", wvarom = 1)), gap),
               "no value at the timeslices")
  wy <- newWeather("WT", timeframe = "DAYHOUR", region = "R1",
                   weather = data.frame(wyear = rep(c(2019L, 2020L), each = 4), region = "R1",
                                        timeslice = rep(wsc_hrs, 2), wval = rep(wsc_w, 2)))
  expect_error(suppressMessages(suppressWarnings(
    interpolate_model(wsc_model("wsc_wy", wsc_tech(weather = data.frame(weather = "WT", wvarom = 1)), wy),
                      name = "wsc_wy", overwrite = TRUE, wyear = c(2019, 2020)))),
    "reads one weather year")
})

# @covers pTechVarom depth=I
test_that("a scaling column is not passed to a weather transform", {
  wt <- newWeather("WT", timeframe = "DAYHOUR", region = "R1",
                   weather = data.frame(region = "R1", timeslice = wsc_hrs, wval = wsc_w),
                   misc = list(transform = list(half = function(x) x / 2)))
  scen <- wsc_interp("wsc_tr", wsc_tech(weather = data.frame(weather = "WT", transform = "half",
                                                             wvarom = 1)), wt)
  p <- as.data.frame(.gds(scen, "pTechVarom"))
  p <- p[p$tech == "EGAS", ]
  expect_equal(unname(setNames(p$value, p$timeslice)[wsc_hrs]), 2 * wsc_w / 2, tolerance = 1e-12)
})

# @covers pSupCost pTechAct2AOut pStorageCostStore pTradeIrMarkup depth=I
test_that("supply, aux, storage and trade parameters scale by their keys", {
  hrs <- wsc_hrs
  cal <- newCalendar(timetable = make_timetable(struct = list(ANNUAL = "ANNUAL", DAY = c("d1", "d2"),
                                                              DAYHOUR = sprintf("h%02d", 0:1))),
                     name = "cal_wsc_all")
  wt <- newWeather("WT", timeframe = "DAYHOUR", region = c("R1", "R2"),
                   weather = data.frame(region = rep(c("R1", "R2"), each = 4),
                                        timeslice = rep(hrs, 2), wval = c(wsc_w, 2 * wsc_w)))
  mod <- newModel(name = "wsc_all", calendar = cal, region = c("R1", "R2"),
    horizon = newHorizon(2025), discount = 0,
    repo = newRepository("repo_wsc_all",
      newCommodity("ELC", timeframe = "DAYHOUR"), newCommodity("GAS"), newCommodity("CO2"), wt,
      newSupply("SUP_GAS", commodity = "GAS", region = "R1", supply = data.frame(cost = 3),
                weather = data.frame(weather = "WT", wcost = 1)),
      newTechnology("EGAS", input = list(comm = "GAS"), output = list(comm = "ELC"),
                    aux = list(acomm = "CO2"), aeff = data.frame(acomm = "CO2", act2aout = 0.4),
                    region = "R1", cap2act = 1, ceff = data.frame(comm = "GAS", cinp2use = 0.5),
                    weather = data.frame(weather = "WT", acomm = "CO2", wact2aout = 1),
                    capacity = data.frame(region = "R1", stock = 100)),
      newStorage("STG", commodity = "ELC", region = "R1", varom = data.frame(stg.varom = 0.5),
                 weather = data.frame(weather = "WT", stg.wvarom = 1),
                 capacity = data.frame(region = "R1", out.stock = 10, inp.stock = 10, stg.stock = 10)),
      newTrade("TRD", commodity = "ELC", cap2act = 1, routes = data.frame(src = "R1", dst = "R2"),
               varom = data.frame(src = "R1", dst = "R2", markup = 0.1),
               weather = data.frame(weather = "WT", src = "R1", dst = "R2", wmarkup = 1),
               capacity = data.frame(cap.up = 100, stock = 100)),
      newDemand("DEM", commodity = "ELC", region = "R2",
                demand = data.frame(region = "R2", timeslice = hrs, demand = 10))))
  scen <- suppressMessages(suppressWarnings(interpolate_model(mod, name = "wsc_all", overwrite = TRUE)))
  at <- function(pn, base, filt) {
    p <- as.data.frame(.gds(scen, pn))
    p <- p[filt(p), , drop = FALSE]
    expect_setequal(as.character(p$timeslice), hrs)
    expect_equal(unname(setNames(p$value, p$timeslice)[hrs]), base * wsc_w, tolerance = 1e-12,
                 label = pn)
  }
  at("pSupCost", 3, function(p) p$sup == "SUP_GAS")
  at("pTechAct2AOut", 0.4, function(p) p$tech == "EGAS" & p$acomm == "CO2")
  at("pStorageCostStore", 0.5, function(p) p$stg == "STG")
  # a trade reads the series of its source region (R1), not of R2
  at("pTradeIrMarkup", 0.1, function(p) p$trade == "TRD")
})
