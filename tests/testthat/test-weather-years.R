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
  expect_equal(s19@settings@weatherYear$wyear, 2019L)
  expect_equal(s19@settings@weatherYear$weight, 1)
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
  expect_equal(nrow(with_col@settings@weatherYear), 0L)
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
  expect_error(wy_interp(mod, wyear = c(2019, 2019)), "more than once")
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
  expect_equal(nrow(mod@config@weatherYear), 0L)
  mod@config <- update(mod@config, wyear = 2019:2020)
  expect_identical(mod@config@weatherYear$wyear, 2019:2020)
  expect_true(all(is.na(mod@config@weatherYear$year)))
  expect_null(mod@config@misc[["wyear"]])
  # kept by an update that does not name it
  mod@config <- update(mod@config, optimizeRetirement = FALSE)
  expect_identical(.wyear(mod), 2019:2020)
  expect_error(update(mod@config, wyear = c(2019, 2019)), "more than once")
  expect_error(update(mod@config, wyear = 2019.5), "whole numbers")

  one <- newModel("wy1", calendar = wy_cal(), region = "R1",
                  horizon = newHorizon(2025), wyear = 2020)
  expect_identical(.wyear(one), 2020L)
})

test_that("a build takes the weather year from the model's declaration", {
  mod <- wy_model(two_years())
  mod@config <- update(mod@config, wyear = 2020)
  scen <- wy_interp(mod)
  expect_equal(wy_values(scen), c(0.3, 0.45))
  expect_equal(.wyear(scen), 2020L)

  mod@config <- update(mod@config, wyear = 2019:2020)
  expect_setequal(as.character(wy_interp(mod)@modInp@sets$wyear), c("2019", "2020"))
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
  expect_match(eq, "pWyearWeight(wyear, year) * vTechAct(tech, region, year, timeslice, wyear)",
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

# --------------------------------------------------------------------------- #
# several weather years in one scenario

test_that("a scenario reads several weather years", {
  scen <- wy_interp(wy_model(two_years()), wyear = 2019:2020)
  expect_identical(.wyear(scen), 2019:2020)
  expect_equal(scen@settings@weatherYear$weight, c(0.5, 0.5))
  expect_setequal(as.character(scen@modInp@sets$wyear), c("2019", "2020"))
  w <- as.data.frame(get_data_slot(scen@modInp@parameters$pWyearWeight))
  expect_equal(w$value[order(w$wyear)], c(0.5, 0.5))
  pw <- as.data.frame(get_data_slot(scen@modInp@parameters$pWeather))
  expect_equal(sort(pw$value[pw$wyear == "2019"]), c(0.6, 0.9))
  expect_equal(sort(pw$value[pw$wyear == "2020"]), c(0.3, 0.45))
})

test_that("a row naming no weather year is read in each of them", {
  rows <- rbind(
    data.frame(wyear = c(2019L, 2020L), region = "R1", timeslice = "WIN",
               wval = c(0.9, 0.45)),
    data.frame(wyear = NA_integer_, region = "R1", timeslice = "SUM",
               wval = 0.5))
  scen <- wy_interp(wy_model(wy_weather(rows)), wyear = 2019:2020)
  pw <- as.data.frame(get_data_slot(scen@modInp@parameters$pWeather))
  expect_equal(nrow(pw), 4L)
  expect_equal(pw$value[pw$timeslice == "SUM"], c(0.5, 0.5))
})

test_that("declared weights reach the model, over the years read", {
  mod <- wy_model(two_years())
  mod@config <- update(mod@config, wyear = c(`2019` = 1, `2020` = 3))
  expect_identical(.wyear(mod), 2019:2020)
  expect_equal(mod@config@weatherYear$weight, c(0.25, 0.75))
  w <- as.data.frame(get_data_slot(wy_interp(mod)@modInp@parameters$pWyearWeight))
  expect_equal(w$value[order(w$wyear)], c(0.25, 0.75))
  one <- as.data.frame(get_data_slot(
    wy_interp(mod, wyear = 2020)@modInp@parameters$pWyearWeight))
  expect_equal(one$value, 1)
  expect_error(update(mod@config, wyear = c(`2019` = 1, `2020` = -1)), "positive")
})

wy_solve <- function(scen, engine = "glpk") {
  suppressMessages(suppressWarnings(solve_scenario(
    scen, solver = solver_options[[engine]], force = TRUE)))
}
wy_obj <- function(s) getData(s, "vObjective", merge = TRUE)$value[1]

test_that("two weather years cost the mean of each solved alone", {
  skip_if_no_solver()
  mod <- wy_model(two_years(), name = "wy2")
  s19 <- wy_solve(wy_interp(mod, wyear = 2019))
  s20 <- wy_solve(wy_interp(mod, wyear = 2020))
  both <- wy_solve(wy_interp(mod, wyear = 2019:2020))
  # the wind is built to its limit in either year, so the capacity is shared
  # and only the operating cost differs
  expect_equal(wy_obj(both), mean(c(wy_obj(s19), wy_obj(s20))), tolerance = 1e-8)
  act <- getData(both, "vTechAct", merge = TRUE)
  expect_setequal(as.character(act$wyear), c("2019", "2020"))
  alone <- function(s) sum(getData(s, "vTechAct", merge = TRUE)$value)
  by_wy <- tapply(act$value, as.character(act$wyear), sum)
  expect_equal(unname(by_wy[["2020"]]), alone(s20), tolerance = 1e-8)
  # capacity has no weather year
  expect_false("wyear" %in% names(getData(both, "vTechCap", merge = TRUE)))
})

test_that("two identical weather years cost what one does", {
  skip_if_no_solver()
  same <- wy_weather(rbind(wy_rows(2019L, 0.9, 0.6), wy_rows(2021L, 0.9, 0.6)))
  mod <- wy_model(same, name = "wysame")
  expect_equal(wy_obj(wy_solve(wy_interp(mod, wyear = c(2019, 2021)))),
               wy_obj(wy_solve(wy_interp(mod, wyear = 2019))), tolerance = 1e-8)
})

test_that("the weights decide the mean", {
  skip_if_no_solver()
  mod <- wy_model(two_years(), name = "wyw")
  o19 <- wy_obj(wy_solve(wy_interp(mod, wyear = 2019)))
  o20 <- wy_obj(wy_solve(wy_interp(mod, wyear = 2020)))
  mod@config <- update(mod@config, wyear = c(`2019` = 1, `2020` = 3))
  expect_equal(wy_obj(wy_solve(wy_interp(mod))), 0.25 * o19 + 0.75 * o20,
               tolerance = 1e-8)
})

test_that("the back-ends agree on two weather years", {
  skip_if_tier_below("cross")
  skip_if_no_solver()
  scen <- wy_interp(wy_model(two_years(), name = "wy2x"), wyear = 2019:2020)
  engines <- c("glpk",
               if (backend_usable("julia")) "julia_highs",
               if (backend_usable("pyomo")) "pyomo_glpk",
               if (has_multimod()) "mm_highs")
  got <- vapply(engines, function(e) {
    r <- try(wy_solve(scen, e), silent = TRUE)
    if (inherits(r, "try-error")) NA_real_ else wy_obj(r)
  }, numeric(1))
  expect_gt(length(engines), 1L)
  expect_equal(unname(got), rep(got[[1]], length(engines)), tolerance = 1e-6,
               info = toString(engines))
})

# A windy year (all of it in WIN) and a calm one, fixed capacities, a store
# large enough to carry WIN into SUM. With the capacities given, the weather
# years are independent, so anything carried from one into the other would
# show as a cost below the mean.
wy_store_model <- function(name, afs = data.frame()) {
  w <- wy_weather(rbind(wy_rows(2019L, 1, 0), wy_rows(2020L, 0, 0)))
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
               capacity = data.frame(stock = 12, cap.up = 12),
               weather = data.frame(weather = "WWIN", waf.up = 1),
               af = data.frame(af.up = 1), afs = afs, cap2act = 1),
             newStorage("STG", commodity = "ELC",
                        capacity = data.frame(stg.stock = 100)),
             w))
}
wy_by <- function(s, variable) {
  d <- getData(s, variable, merge = TRUE)
  if (!nrow(d)) return(numeric())
  x <- tapply(d$value, as.character(d$wyear), sum)
  stats::setNames(as.numeric(x), names(x))
}

test_that("a store closes its cycle inside each weather year", {
  skip_if_no_solver()
  mod <- wy_store_model("wystg")
  o19 <- wy_obj(wy_solve(wy_interp(mod, wyear = 2019)))
  o20 <- wy_obj(wy_solve(wy_interp(mod, wyear = 2020)))
  both <- wy_solve(wy_interp(mod, wyear = 2019:2020))
  expect_equal(c(o19, o20), c(0, 600), tolerance = 1e-8)
  expect_equal(wy_obj(both), 300, tolerance = 1e-8)
  # the store works in the windy year only, the import in the calm one only
  expect_equal(names(wy_by(both, "vStorageLevel")), "2019")
  imp <- wy_by(both, "vImportRow")
  expect_equal(names(imp), "2020")
  expect_equal(unname(imp), 6, tolerance = 1e-8)
})

test_that("an annual availability bound holds in each weather year", {
  skip_if_no_solver()
  # 12 of capacity at 0.3 of the year: 3.6 of wind a year at most, where the
  # windy year offers 6, so 2.4 is imported there. On the mean of
  # the two years (3 of wind) the ceiling would not bind at all.
  mod <- wy_store_model("wyafs",
                        afs = data.frame(timeslice = "ANNUAL", afs.up = 0.3))
  free <- wy_solve(wy_interp(wy_store_model("wyfree"), wyear = 2019))
  s19 <- wy_solve(wy_interp(mod, wyear = 2019))
  s20 <- wy_solve(wy_interp(mod, wyear = 2020))
  both <- wy_solve(wy_interp(mod, wyear = 2019:2020))
  expect_gt(wy_obj(s19), wy_obj(free))
  expect_equal(unname(wy_by(s19, "vImportRow")[["2019"]]), 2.4, tolerance = 1e-8)
  imp <- wy_by(both, "vImportRow")
  expect_equal(unname(imp[["2019"]]), unname(wy_by(s19, "vImportRow")[["2019"]]),
               tolerance = 1e-8)
  expect_equal(unname(imp[["2020"]]), 6, tolerance = 1e-8)
  expect_equal(wy_obj(both), mean(c(wy_obj(s19), wy_obj(s20))), tolerance = 1e-8)
})

# --------------------------------------------------------------------------- #
# weather years by milestone

# The store model on two milestones. Capacities are given and nothing links
# the milestones, so the objective is the sum of what each milestone costs.
wy_two_milestones <- function(name) {
  mod <- wy_store_model(name)
  yrs <- c(2025L, 2030L)
  mod@config@horizon <- suppressWarnings(newHorizon(
    intervals = data.frame(start = yrs, mid = yrs, end = yrs)))
  mod
}

test_that("a milestone can be operated in weather years of its own", {
  mod <- wy_two_milestones("wypm")
  scen <- wy_interp(mod, wyear = list(2019:2020, `2025` = 2020))
  expect_identical(.wyear(scen), 2019:2020)
  st <- scen@settings@weatherYear
  expect_setequal(paste(st$year, st$wyear, st$weight),
                  c("2025 2020 1", "2030 2019 0.5", "2030 2020 0.5"))
  # the same assignment declared on the model, as a list or as the table
  for (decl in list(list(2019:2020, `2025` = 2020),
                    data.frame(year = c(NA, NA, 2025L),
                               wyear = c(2019L, 2020L, 2020L)))) {
    m2 <- mod
    m2@config <- update(m2@config, wyear = decl)
    expect_equal(wy_interp(m2)@settings@weatherYear, st)
  }
  # a configuration saved when the declaration was kept in `misc`
  old <- mod
  old@config@misc$wyear <- 2019:2020
  old@config@misc$wyear_weight <- c(`2019` = 0.25, `2020` = 0.75)
  expect_identical(.wyear(old), 2019:2020)
  w <- wy_interp(old)@settings@weatherYear
  expect_equal(w$weight[w$year == 2025], c(0.25, 0.75))

  pairs <- as.data.frame(get_data_slot(scen@modInp@parameters$mWyearYear))
  expect_setequal(paste(pairs$year, pairs$wyear),
                  c("2025 2020", "2030 2019", "2030 2020"))
  w <- as.data.frame(get_data_slot(scen@modInp@parameters$pWyearWeight))
  expect_equal(w$value[w$year == 2025], 1)
  expect_equal(sort(w$value[w$year == 2030]), c(0.5, 0.5))
  expect_error(wy_interp(mod, wyear = list(2019:2020, `2040` = 2020)),
               "not in the model horizon")
})

# four milestones: 2025 alone, 2030 (2026-2034), 2040 (2035-2044), 2050
wy_four <- function(name, ...) {
  mod <- wy_model(two_years(), name)
  mod@config@horizon <- newHorizon(intervals = data.frame(
    start = c(2025L, 2026L, 2035L, 2045L), mid = c(2025L, 2030L, 2040L, 2050L),
    end = c(2025L, 2034L, 2044L, 2055L)))
  mod@config <- update(mod@config, ...)
  mod
}
wy_by_year <- function(scen) {
  d <- scen@settings@weatherYear
  vapply(split(d$wyear, d$year), paste, character(1), collapse = " ")
}

test_that("weather years hold until the next ones named", {
  mod <- wy_four("wycf")
  want <- c(`2025` = "2020", `2030` = "2020", `2040` = "2019 2020",
            `2050` = "2019 2020")
  by <- list(`2025` = 2020, `2040` = 2019:2020)
  expect_equal(wy_by_year(wy_interp(mod, wyear = by)), want)
  # the same on the model, and with a year inside the period of 2040
  expect_equal(wy_by_year(wy_interp(wy_four("wycf2", wyear = by))), want)
  expect_equal(wy_by_year(wy_interp(mod, wyear = list(`2025` = 2020, `2037` = 2019:2020))),
               want)
  # a year before the horizon holds from its first milestone
  expect_equal(wy_by_year(wy_interp(mod, wyear = list(`2019` = 2020, `2040` = 2019:2020))),
               want)
  expect_identical(.wyear_label(list(`2025` = 2025L, `2030` = 2025L, `2040` = 2019:2020,
                                     `2050` = 2019:2022)),
                   "2025-2030: 2025; 2040: 2019, 2020; 2050: 2019:2022")
  out <- utils::capture.output(suppressWarnings(
    interpolate_model(mod, name = "wycfp", ondisk = FALSE, wyear = by,
                      verbose = TRUE)))
  if (isVerbose(1)) {
    expect_true(any(grepl("2025-2030: 2020; 2040-2050: 2019, 2020", out, fixed = TRUE)))
  }
})

test_that("weather years are not carried back or named twice for a period", {
  mod <- wy_four("wycb")
  expect_error(wy_interp(mod, wyear = list(`2035` = 2019:2020)),
               "no weather years to 2025, 2030")
  expect_error(wy_interp(mod, wyear = list(`2025` = 2019, `2036` = 2019, `2041` = 2020)),
               "2036, 2041 for one milestone, 2040")
  expect_error(wy_interp(mod, wyear = list(`2025` = 2019, `2060` = 2020)),
               "not in the model horizon")
})

test_that("nothing is carried where the others have weather years", {
  want <- c(`2025` = "2019 2020", `2030` = "2020", `2040` = "2019 2020",
            `2050` = "2019 2020")
  # an unnamed element, and a declaration of the model
  expect_equal(wy_by_year(wy_interp(wy_four("wyno"),
                                    wyear = list(2019:2020, `2030` = 2020))), want)
  decl <- wy_four("wyno2", wyear = 2019:2020)
  expect_equal(wy_by_year(wy_interp(decl, wyear = list(`2030` = 2020))), want)
  # the milestones the model names keep their own, weights included
  own <- wy_four("wyno3", wyear = data.frame(
    year = c(2025L, 2040L, 2040L), wyear = c(2019L, 2019L, 2020L),
    weight = c(1, 1, 3)))
  s <- wy_interp(own, wyear = list(`2030` = 2020))
  expect_equal(wy_by_year(s), c(`2025` = "2019", `2030` = "2020", `2040` = "2020",
                                `2050` = "2020"))
  d <- wy_interp(own)@settings@weatherYear
  expect_equal(d$weight[d$year == 2050], c(0.25, 0.75))
})

# --------------------------------------------------------------------------- #
# model years

test_that("a weather uses `year` or `wyear`", {
  both <- data.frame(year = 2025L, wyear = 2019L, region = "R1",
                     timeslice = c("WIN", "SUM"), wval = 0.5)
  expect_error(wy_weather(both), "both `year` and `wyear`")
  expect_error(update(two_years(), weather = both), "both `year` and `wyear`")
  old <- two_years()
  old@weather$year <- 2025L
  expect_error(wy_interp(wy_model(old, "wyold"), wyear = 2019),
               "both `year` and `wyear`")
})

test_that("a value by model year holds until the next one given", {
  win <- function(...) {
    w <- newWeather("WWIN", timeframe = "SEASON",
                    weather = data.frame(year = rep(c(2025L, 2050L), each = 2),
                                         region = "R1", timeslice = c("WIN", "SUM"),
                                         wval = rep(c(0.2, 0.6), each = 2)), ...)
    mod <- wy_model(w, "wyrule")
    mod@config@horizon <- wy_four("wyrule")@config@horizon
    d <- as.data.frame(getData(wy_interp(mod, fold = FALSE), "pWeather", merge = TRUE))
    d <- d[d$timeslice == "WIN", ]
    round(d$value[order(d$year)], 4)
  }
  expect_equal(win(), c(0.2, 0.2, 0.2, 0.6))
  expect_equal(win(interpolation = list(wval = "back.next.forw")), c(0.2, 0.6, 0.6, 0.6))
  linear <- c(0.2, 0.28, 0.44, 0.6)
  expect_equal(win(interpolation = list(wval = "back.inter.forw")), linear)
  expect_equal(win(interpolation = data.frame(wval = "back.inter.forw")), linear)
  expect_error(win(interpolation = list(wval = "back.forw")),
               'no value for 2030, 2040 .*timeslice .*"back.forw"')
})

test_that("a model year the rule leaves empty is an error", {
  one <- function(years, rule) {
    w <- newWeather("WWIN", timeframe = "SEASON", interpolation = list(wval = rule),
                    weather = expand.grid(timeslice = c("WIN", "SUM"), year = years,
                                          wval = 0.5, stringsAsFactors = FALSE))
    mod <- wy_model(w, "wygap")
    mod@config@horizon <- wy_four("wygap")@config@horizon
    wy_interp(mod)
  }
  # given years around every milestone, and none in between
  expect_error(one(c(2020L, 2060L), "back.forw"), "no value for 2025, 2030, 2040, 2050")
  expect_error(one(2030L, "forw"), "no value for 2025")
  expect_error(one(2030L, "back"), "no value for 2040, 2050")
  expect_s4_class(one(2030L, "back.forw"), "scenario")
  expect_s4_class(one(c(2025L, 2030L, 2040L, 2050L), "forw"), "scenario")
})

test_that("`defVal` and `interpolation` take a list in any class", {
  s <- newSupply("S", commodity = "COA", defVal = list(ava.up = 5),
                 interpolation = list(ava.up = "back.forw", cost = "forth"))
  expect_equal(s@defVal, data.frame(ava.up = 5))
  expect_equal(s@interpolation, data.frame(ava.up = "back.forw", cost = "forth"))
  s <- update(s, interpolation = list(cost = "inter"))
  ov <- .object_overrides(s)
  expect_equal(paste(ov$key, ov$defVal, ov$interpolation), c("ava.up 5 NA", "cost NA inter"))
  expect_error(newSupply("S", commodity = "COA",
                         interpolation = list(cost = c("back", "forw"))),
               "one value per parameter")
  expect_error(newSupply("S", commodity = "COA", interpolation = list("forw")),
               "one value per parameter")
})

test_that("each milestone costs what its own weather years cost", {
  skip_if_no_solver()
  mod <- wy_two_milestones("wypm2")
  calm <- wy_obj(wy_solve(wy_interp(mod, wyear = 2020)))
  both <- wy_obj(wy_solve(wy_interp(mod, wyear = 2019:2020)))
  mixed <- wy_solve(wy_interp(mod, wyear = list(2019:2020, `2025` = 2020)))
  # 2025 as in the calm scenario, 2030 as in the two-year one
  expect_equal(wy_obj(mixed), (calm + both) / 2, tolerance = 1e-8)
  imp <- getData(mixed, "vImportRow", merge = TRUE)
  expect_setequal(as.character(imp$wyear[imp$year == 2025]), "2020")
  act <- getData(mixed, "vTechAct", merge = TRUE)
  expect_false(any(act$year == 2025 & as.character(act$wyear) == "2019"))
})

test_that("a constraint follows the weather years of its milestone", {
  mod <- wy_two_milestones("wypm3")
  by_year <- newConstraint("ACT", eq = "<=", defVal = 100,
                           for.each = data.frame(year = c(2025L, 2030L)),
                           act = list(variable = "vTechAct"))
  scen <- wy_interp(add(mod, by_year), wyear = list(2019:2020, `2025` = 2020))
  fe <- as.data.frame(get_data_slot(scen@modInp@parameters$mCnsForEachACT))
  expect_setequal(paste(fe$year, fe$wyear),
                  c("2025 2020", "2030 2019", "2030 2020"))
  over_years <- newConstraint("ACTALL", eq = "<=", defVal = 100,
                              act = list(variable = "vTechAct"))
  expect_error(wy_interp(add(mod, over_years),
                         wyear = list(2019:2020, `2025` = 2020)),
               "different weather years")
})

test_that("the back-ends agree on milestones in different weather years", {
  skip_if_tier_below("cross")
  skip_if_no_solver()
  mod <- wy_two_milestones("wypmx")
  by_year <- newConstraint("ACT", eq = "<=", defVal = 5,
                           for.each = data.frame(year = c(2025L, 2030L)),
                           act = list(variable = "vTechAct"))
  scen <- wy_interp(add(mod, by_year), wyear = list(2019:2020, `2025` = 2020))
  engines <- c("glpk",
               if (backend_usable("julia")) "julia_highs",
               if (backend_usable("pyomo")) "pyomo_glpk",
               if (has_multimod()) "mm_highs")
  got <- vapply(engines, function(e) {
    r <- try(wy_solve(scen, e), silent = TRUE)
    if (inherits(r, "try-error")) NA_real_ else wy_obj(r)
  }, numeric(1))
  expect_gt(length(engines), 1L)
  expect_false(anyNA(got))
  expect_equal(unname(got), rep(got[[1]], length(engines)), tolerance = 1e-6,
               info = toString(engines))
})

test_that("an object saved as `wyear` keeps its weather years", {
  cfg <- new("config")
  attr(cfg, "weatherYear") <- NULL
  attr(cfg, "wyear") <- data.frame(year = NA_integer_, wyear = 2019:2020,
                                   weight = NA_real_)
  expect_identical(energyRt:::.wyear_tbl(cfg)$wyear, 2019:2020)
  stt <- energyRt:::.config_to_settings(cfg)
  expect_identical(stt@weatherYear$wyear, 2019:2020)
})

test_that("`weatherYear =` and its short name `wyear =` are one argument", {
  a <- newModel("wya", calendar = wy_cal(), region = "R1",
                horizon = newHorizon(2025), weatherYear = 2020)
  b <- newModel("wyb", calendar = wy_cal(), region = "R1",
                horizon = newHorizon(2025), wyear = 2020)
  expect_identical(a@config@weatherYear, b@config@weatherYear)
  expect_identical(.wyear(update(a@config, weatherYear = 2019:2020)), 2019:2020)
  expect_error(update(a@config, weatherYear = 2019, wyear = 2020), "disagree")
  expect_error(energyRt:::.weather_year_arg(2019, 2020), "disagree")
  expect_identical(energyRt:::.weather_year_arg(NULL, 2020), 2020)

  mod <- wy_model(two_years())
  expect_equal(wy_values(wy_interp(mod, weatherYear = 2020)),
               wy_values(wy_interp(mod, wyear = 2020)))
})
