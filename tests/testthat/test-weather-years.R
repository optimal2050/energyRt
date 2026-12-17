# =========================================================================== #
# `wyear` -- several weather years in one weather object.
#
# A weather table may hold one series per weather year in the integer column
# `wyear`. A build reads one of them: `interpolate_model(wyear = )` names it,
# the rows of the other years are dropped before any other pass, and the rows
# naming no weather year belong to every one.
#
# @covers pWeather depth=I backends=glpk
# =========================================================================== #

wy_cal <- function() {
  newCalendar(timetable = make_timetable(
    struct = list(ANNUAL = "ANNUAL", SEASON = c("WIN", "SUM"))), name = "wycal")
}

wy_rows <- function(wyear, win, sum) {
  data.frame(wyear = wyear, region = "R1", timeslice = c("WIN", "SUM"),
             wval = c(win, sum))
}

wy_weather <- function(rows) {
  newWeather(name = "WWIN", timeframe = "SEASON", weather = rows)
}

wy_model <- function(w, name = "wy") {
  newModel(name, calendar = wy_cal(), region = "R1",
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
               capacity = data.frame(cap.up = 10),
               invcost = data.frame(invcost = 1),
               weather = data.frame(weather = "WWIN", waf.up = 1),
               af = data.frame(af.up = 1),
               vintage = data.frame(olife = 30L), cap2act = 1),
             w))
}

wy_interp <- function(mod, ...) {
  suppressMessages(suppressWarnings(
    interpolate_model(mod, name = "wy_i", ondisk = FALSE, ...)))
}

wy_values <- function(scen) {
  pw <- as.data.frame(get_data_slot(scen@modInp@parameters$pWeather))
  sort(pw$value[pw$weather == "WWIN"])
}

two_years <- function() {
  wy_weather(rbind(wy_rows(2019L, 0.9, 0.6), wy_rows(2020L, 0.45, 0.3)))
}

# --------------------------------------------------------------------------- #

test_that("the weather table carries an integer wyear column", {
  w <- two_years()
  expect_true("wyear" %in% colnames(w@weather))
  expect_type(w@weather$wyear, "integer")
  expect_equal(sort(unique(w@weather$wyear)), c(2019L, 2020L))
  plain <- newWeather(name = "W", timeframe = "SEASON",
                      weather = data.frame(timeslice = c("WIN", "SUM"),
                                           wval = c(0.5, 0.4)))
  expect_true(all(is.na(plain@weather$wyear)))
})

test_that("a build reads the weather year it is given", {
  mod <- wy_model(two_years())
  s19 <- wy_interp(mod, wyear = 2019)
  expect_equal(wy_values(s19), c(0.6, 0.9))
  expect_equal(s19@misc$wyear, 2019L)
  s20 <- wy_interp(mod, wyear = 2020)
  expect_equal(wy_values(s20), c(0.3, 0.45))
})

test_that("one stored weather year reads as a table without the column", {
  with_col <- wy_interp(wy_model(wy_weather(wy_rows(2019L, 0.9, 0.6))))
  without <- wy_interp(wy_model(wy_weather(
    wy_rows(2019L, 0.9, 0.6)[, c("region", "timeslice", "wval")])))
  expect_equal(wy_values(with_col), c(0.6, 0.9))
  expect_equal(
    as.data.frame(get_data_slot(with_col@modInp@parameters$pWeather)),
    as.data.frame(get_data_slot(without@modInp@parameters$pWeather)))
  expect_null(with_col@misc$wyear)
})

test_that("rows naming no weather year belong to every one", {
  rows <- rbind(
    data.frame(wyear = c(2019L, 2020L), region = "R1", timeslice = "WIN",
               wval = c(0.9, 0.45)),
    data.frame(wyear = NA_integer_, region = "R1", timeslice = "SUM",
               wval = 0.5))
  mod <- wy_model(wy_weather(rows))
  expect_equal(wy_values(wy_interp(mod, wyear = 2019)), c(0.5, 0.9))
  expect_equal(wy_values(wy_interp(mod, wyear = 2020)), c(0.45, 0.5))
})

test_that("several stored weather years need the year named", {
  mod <- wy_model(two_years())
  expect_error(wy_interp(mod), "holds 2 weather years")
  expect_error(wy_interp(mod, wyear = 2021), "no rows for weather year 2021")
  expect_error(wy_interp(mod, wyear = 2019:2020), "not available yet")
  expect_error(wy_interp(mod, wyear = "2019"), "whole number")
})

test_that("the model the build was given keeps every weather year", {
  mod <- wy_model(two_years())
  scen <- wy_interp(mod, wyear = 2019)
  w <- scen@model@data[[1]]@data$WWIN
  expect_equal(sort(unique(w@weather$wyear)), c(2019L, 2020L))
})

test_that("a model declares its weather years", {
  mod <- wy_model(two_years())
  expect_null(mod@config@misc$wyear)
  mod@config <- update(mod@config, wyear = 2019:2020)
  expect_identical(mod@config@misc$wyear, 2019:2020)
  # kept by an update that does not name it
  mod@config <- update(mod@config, optimizeRetirement = FALSE)
  expect_identical(mod@config@misc$wyear, 2019:2020)
  expect_error(update(mod@config, wyear = c(2019, 2019)), "more than once")
  expect_error(update(mod@config, wyear = 2019.5), "whole numbers")

  one <- newModel("wy1", calendar = wy_cal(), region = "R1",
                  horizon = newHorizon(2025), wyear = 2020)
  expect_identical(one@config@misc$wyear, 2020L)
})

test_that("a build takes the weather year from the model's declaration", {
  mod <- wy_model(two_years())
  mod@config <- update(mod@config, wyear = 2020)
  scen <- wy_interp(mod)
  expect_equal(wy_values(scen), c(0.3, 0.45))
  expect_equal(scen@misc$wyear, 2020L)

  mod@config <- update(mod@config, wyear = 2019:2020)
  expect_error(wy_interp(mod), "declares 2 weather years")
  expect_equal(wy_values(wy_interp(mod, wyear = 2019)), c(0.6, 0.9))
  expect_error(wy_interp(mod, wyear = 2021), "not one the model declares")
})

test_that("a scenario carries one weather year as a set with weight 1", {
  wy_weight <- function(scen) {
    as.data.frame(get_data_slot(scen@modInp@parameters$pWyearWeight))
  }
  mod <- wy_model(two_years())
  s19 <- wy_interp(mod, wyear = 2019)
  expect_identical(as.character(s19@modInp@sets$wyear), "2019")
  expect_equal(wy_weight(s19)$wyear, "2019")
  expect_equal(wy_weight(s19)$value, 1)
  # no weather year named: the member is "0"
  plain <- wy_interp(wy_model(wy_weather(
    wy_rows(2019L, 0.9, 0.6)[, c("region", "timeslice", "wval")])))
  expect_identical(as.character(plain@modInp@sets$wyear), "0")
  expect_equal(wy_weight(plain)$value, 1)
})

test_that("the weather year read decides the optimum", {
  skip_if_no_solver()
  solve1 <- function(wyear) {
    s <- suppressMessages(suppressWarnings(solve_model(
      wy_model(two_years(), name = paste0("wy", wyear)), name = "s",
      wyear = wyear, ondisk = FALSE, overwrite = TRUE, verbose = FALSE)))
    getData(s, "vObjective", merge = TRUE)$value[1]
  }
  # wind 10 at cap.up, demand 3 per season at slice weight 1/2:
  # the better year covers more of it, imports at 100 fill the rest
  o19 <- solve1(2019)
  o20 <- solve1(2020)
  expect_true(is.finite(o19) && is.finite(o20))
  expect_lt(o19, o20)
})

test_that("the weather factor carries the weather year", {
  s19 <- wy_interp(wy_model(two_years()), wyear = 2019)
  pw <- as.data.frame(get_data_slot(s19@modInp@parameters$pWeather))
  expect_true("wyear" %in% names(pw))
  expect_identical(unique(pw$wyear), "2019")
})

test_that("the back-ends agree on a weather year", {
  skip_if_tier_below("cross")
  skip_if_no_solver()
  scen <- wy_interp(wy_model(two_years(), name = "wyx"), wyear = 2020)
  engines <- c("glpk",
               if (backend_usable("julia")) "julia_highs",
               if (backend_usable("pyomo")) "pyomo_glpk",
               if (has_multimod()) "mm_highs")
  got <- vapply(engines, function(e) {
    r <- try(suppressMessages(solve_scenario(scen, solver = solver_options[[e]],
                                             force = TRUE)),
             silent = TRUE)
    if (inherits(r, "try-error")) NA_real_
    else getData(r, "vObjective", merge = TRUE)$value[1]
  }, numeric(1))
  expect_gt(length(engines), 1L)
  expect_equal(unname(got), rep(got[[1]], length(engines)), tolerance = 1e-6,
               info = toString(engines))
})

wy_cap_act <- function(mean) {
  newConstraint("CAPACT", eq = "<=", defVal = 4, wyear_mean = mean,
                for.each = data.frame(year = 2025L),
                act = list(variable = "vTechAct", for.sum = list(tech = "EWIN")))
}

test_that("a constraint over hourly variables holds in each weather year", {
  mod <- add(wy_model(two_years(), name = "wyce"), wy_cap_act(FALSE))
  scen <- wy_interp(mod, wyear = 2019)
  eq <- scen@modInp@user_constraints$CAPACT$equation
  # the row carries the weather year, and the summand reads it there
  expect_match(eq, "^eqCnsCAPACT\\([a-z, ]*wyear[a-z, ]*\\)")
  expect_match(eq, "vTechAct(tech, region, year, timeslice, wyear)", fixed = TRUE)
  expect_false(grepl("pWyearWeight", eq, fixed = TRUE))
  # the map of the variable keeps its own dimensions
  expect_match(eq, "$mvTechAct(tech, region, year, timeslice)", fixed = TRUE)
})

test_that("`wyear_mean` writes one row over the weighted mean", {
  mod <- add(wy_model(two_years(), name = "wycm"), wy_cap_act(TRUE))
  scen <- wy_interp(mod, wyear = 2019)
  eq <- scen@modInp@user_constraints$CAPACT$equation
  expect_match(eq, "^eqCnsCAPACT\\(year\\)")
  expect_match(eq, "pWyearWeight(wyear) * vTechAct(tech, region, year, timeslice, wyear)",
               fixed = TRUE)
  expect_error(newConstraint("X", defVal = 1, wyear_mean = NA), "TRUE or FALSE")
})

test_that("the back-ends agree on both readings of a constraint", {
  skip_if_tier_below("cross")
  skip_if_no_solver()
  engines <- c("glpk",
               if (backend_usable("julia")) "julia_highs",
               if (backend_usable("pyomo")) "pyomo_glpk",
               if (has_multimod()) "mm_highs")
  for (mean in c(FALSE, TRUE)) {
    mod <- add(wy_model(two_years(), name = paste0("wycx", mean)), wy_cap_act(mean))
    scen <- wy_interp(mod, wyear = 2019)
    got <- vapply(engines, function(e) {
      r <- try(suppressMessages(solve_scenario(scen, solver = solver_options[[e]],
                                               force = TRUE)),
               silent = TRUE)
      if (inherits(r, "try-error")) NA_real_
      else getData(r, "vObjective", merge = TRUE)$value[1]
    }, numeric(1))
    # activity capped at 4 where 6 was free: the cap binds
    expect_equal(unname(got), rep(got[[1]], length(engines)), tolerance = 1e-6,
                 info = paste(mean, toString(engines)))
    expect_false(anyNA(got))
  }
})
