# =========================================================================== #
# `wyear` as a fold dimension. A fold is whole-column: `pWeather` folds its
# weather year only where EVERY series is the same in every weather year; one
# series that differs keeps the column explicit. Folding never changes the
# solution.
# =========================================================================== #

fw_hrs <- c("d1_h00", "d1_h01", "d2_h00", "d2_h01")

fw_model <- function(name, vary = TRUE) {
  cal <- newCalendar(timetable = make_timetable(struct = list(ANNUAL = "ANNUAL", DAY = c("d1", "d2"),
                                                              DAYHOUR = sprintf("h%02d", 0:1))),
                     name = paste0("cal_", name))
  # WD differs by weather year; WE has no weather year, so every year reads it
  wd <- newWeather("WD", timeframe = "DAYHOUR", region = "R1",
                   weather = data.frame(wyear = rep(c(2019L, 2020L), each = 4), region = "R1",
                                        timeslice = rep(fw_hrs, 2),
                                        wval = if (vary) c(0.9, 1.1, 1.0, 0.8, 1.2, 0.7, 1.0, 1.1) else
                                          rep(c(0.9, 1.1, 1.0, 0.8), 2)))
  we <- newWeather("WE", timeframe = "DAYHOUR", region = "R1",
                   weather = data.frame(region = "R1", timeslice = fw_hrs, wval = c(0.8, 1.0, 0.9, 0.95)))
  newModel(name = name, calendar = cal, region = "R1", horizon = newHorizon(2025), discount = 0,
           repo = newRepository(paste0("repo_", name),
             newCommodity("ELC", timeframe = "DAYHOUR"), newCommodity("GAS"), wd, we,
             newSupply("SUP_GAS", commodity = "GAS", region = "R1", supply = data.frame(cost = 1)),
             newTechnology("EGAS", input = list(comm = "GAS"), output = list(comm = "ELC"),
                           region = "R1", cap2act = 1,
                           ceff = data.frame(comm = "GAS", cinp2use = 0.5),
                           weather = data.frame(weather = "WE", comm = "GAS", wcinp2use = 1),
                           capacity = data.frame(region = "R1", stock = 100)),
             newDemand("DEM", commodity = "ELC", region = "R1",
                       demand = data.frame(region = "R1", timeslice = fw_hrs, demand = 10),
                       weather = data.frame(weather = "WD", wdem = 1))))
}

fw_interp <- function(name, fold, vary = TRUE) {
  suppressMessages(suppressWarnings(
    interpolate_model(fw_model(name, vary), name = name, overwrite = TRUE, fold = fold,
                      wyear = c(2019, 2020))))
}

# @covers pWeather depth=I
test_that("pWeather folds wyear only when every series is the same in every weather year", {
  key <- function(d) sort(paste(d$weather, d$wyear, d$timeslice, d$value))
  # every series uniform: one row per series and timeslice, wildcard weather year
  flat <- fw_interp("fw_flat", FALSE, vary = FALSE)
  fold <- fw_interp("fw_fold", c("year", "wyear"), vary = FALSE)
  pf <- as.data.frame(.gds(fold, "pWeather"))
  expect_true(all(is.na(pf$wyear)))
  expect_equal(nrow(pf), 8L)
  uf <- as.data.frame(unfold_scenario_parameter(fold, fold@modInp@parameters$pWeather))
  expect_equal(key(uf), key(as.data.frame(.gds(flat, "pWeather"))))
  # one series differs: the column stays explicit
  mixed <- fw_interp("fw_mixed", c("year", "wyear"))
  expect_false(anyNA(as.data.frame(.gds(mixed, "pWeather"))$wyear))
})

# @covers pWeather depth=S backends=glpk,mm
test_that("folding wyear does not change the solution", {
  skip_if_no_solver()
  for (so in c("glpk", "mm_highs")) for (vary in c(FALSE, TRUE)) {
    tag <- paste0(so, "_", vary)
    a <- .fork_objective(.fork_solve(fw_interp(paste0("fw_a_", tag), FALSE, vary), solver_options[[so]]))
    b <- .fork_objective(.fork_solve(fw_interp(paste0("fw_b_", tag), c("year", "wyear"), vary),
                                     solver_options[[so]]))
    expect_false(is.na(a), label = tag)
    expect_equal(a, b, tolerance = 1e-8, label = tag)
  }
})
