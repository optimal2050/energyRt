# =========================================================================== #
# A weather factor on demand: `demand@weather` links a weather series, and the
# demand of each timeslice is multiplied by `wdem` times the series, in each
# weather year. The demand table holds the level; `wyear` lives in the weather
# object only.
#
# @covers pDemWeather depth=X backends=glpk,julia,pyomo,mm
# =========================================================================== #

dw_cal <- function() {
  newCalendar(timetable = make_timetable(
    struct = list(ANNUAL = "ANNUAL", SEASON = c("WIN", "SUM"))), name = "dwcal")
}

dw_rows <- function(wyear, win, sum) {
  data.frame(wyear = wyear, region = "R1", timeslice = c("WIN", "SUM"),
             wval = c(win, sum))
}

dw_load <- function(rows, ...) {
  newWeather(name = "WLOAD", timeframe = "SEASON", weather = rows, ...)
}

# demand 3 per season, served by imports alone, so the objective is
# proportional to the demand
dw_model <- function(w = NULL, link = data.frame(), name = "dw",
                     years = 2025L) {
  objs <- list(
    newCommodity("ELC", timeframe = "SEASON"),
    newDemand("DE", commodity = "ELC", unit = "GWh",
              demand = data.frame(timeslice = c("WIN", "SUM"), demand = 3),
              weather = link),
    newImport("IMP", commodity = "ELC", import = data.frame(price = 100)))
  if (!is.null(w)) objs <- c(objs, list(w))
  newModel(name, calendar = dw_cal(), region = "R1",
           horizon = suppressWarnings(newHorizon(
             intervals = data.frame(start = years, mid = years, end = years))),
           discount = 0,
           repo = do.call(newRepository, c(list("r"), objs)))
}

dw_link <- function(...) data.frame(weather = "WLOAD", wdem = 1, ...)

dw_interp <- function(mod, ...) {
  suppressMessages(suppressWarnings(
    interpolate_model(mod, name = "dw_i", ondisk = FALSE, ...)))
}

dw_solve <- function(scen, engine = "glpk") {
  suppressMessages(suppressWarnings(solve_scenario(
    scen, solver = solver_options[[engine]], force = TRUE)))
}

dw_obj <- function(s) getData(s, "vObjective", merge = TRUE)$value[1]

dw_par <- function(scen, name) {
  as.data.frame(get_data_slot(scen@modInp@parameters[[name]]))
}

two_loads <- function() {
  dw_load(rbind(dw_rows(2019L, 1, 1), dw_rows(2020L, 1.5, 2)))
}

# --------------------------------------------------------------------------- #

test_that("a demand carries a weather link", {
  d <- newDemand("DE", commodity = "ELC", weather = dw_link())
  expect_identical(d@weather$weather, "WLOAD")
  expect_equal(d@weather$wdem, 1)
  expect_equal(nrow(newDemand("DE", commodity = "ELC")@weather), 0L)
})

test_that("the link reaches the model as a parameter and a map", {
  scen <- dw_interp(dw_model(two_loads(), dw_link()), wyear = 2019:2020)
  pw <- dw_par(scen, "pDemWeather")
  expect_identical(as.character(pw$weather), "WLOAD")
  expect_identical(as.character(pw$dem), "DE")
  expect_equal(pw$value, 1)
  expect_equal(nrow(dw_par(scen, "mDemWeather")), 1L)
  # the demand itself has no weather year: stored once
  pd <- dw_par(scen, "pDemand")
  expect_false("wyear" %in% names(pd))
  expect_equal(nrow(pd), 2L)
})

test_that("a demand with no link has no factor", {
  scen <- dw_interp(dw_model())
  pw <- scen@modInp@parameters$pDemWeather
  expect_true(is.null(get_data_slot(pw)) || nrow(get_data_slot(pw)) == 0L)
})

test_that("a factor of 1 is no factor", {
  skip_if_no_solver()
  ones <- dw_load(dw_rows(NA_integer_, 1, 1))
  expect_equal(dw_obj(dw_solve(dw_interp(dw_model(ones, dw_link())))),
               dw_obj(dw_solve(dw_interp(dw_model()))), tolerance = 1e-8)
})

test_that("demand follows the weather year", {
  skip_if_no_solver()
  mod <- dw_model(two_loads(), dw_link(), name = "dw2")
  s19 <- dw_solve(dw_interp(mod, wyear = 2019))
  s20 <- dw_solve(dw_interp(mod, wyear = 2020))
  both <- dw_solve(dw_interp(mod, wyear = 2019:2020))
  dem <- getData(both, "vDemInp", merge = TRUE)
  val <- function(wy, sl) dem$value[as.character(dem$wyear) == wy &
                                      as.character(dem$timeslice) == sl]
  expect_equal(val("2019", "WIN"), 3)
  expect_equal(val("2019", "SUM"), 3)
  expect_equal(val("2020", "WIN"), 4.5)
  expect_equal(val("2020", "SUM"), 6)
  expect_equal(dw_obj(both), mean(c(dw_obj(s19), dw_obj(s20))),
               tolerance = 1e-8)
  expect_gt(dw_obj(s20), dw_obj(s19))
})

test_that("the readers of demand apply the factor", {
  scen <- dw_interp(dw_model(two_loads(), dw_link()), wyear = 2019:2020)
  d <- .demand_by_wyear(scen@modInp)
  val <- function(wy, sl) d$value[d$wyear == wy & d$timeslice == sl]
  expect_equal(val("2019", "WIN"), 3)
  expect_equal(val("2020", "WIN"), 4.5)
  expect_equal(val("2020", "SUM"), 6)
  # what the capacities must serve, and the mean year
  expect_equal(sort(.demand_over_wyears(scen@modInp, "max")$value), c(4.5, 6))
  expect_equal(sort(.demand_over_wyears(scen@modInp, "mean")$value),
               c(3.75, 4.5))
  # no link: the table as it is
  plain <- dw_interp(dw_model())
  expect_equal(.demand_over_wyears(plain@modInp, "max")$value, c(3, 3))
})

test_that("`wdem` multiplies the series", {
  skip_if_no_solver()
  mod <- dw_model(two_loads(), data.frame(weather = "WLOAD", wdem = 2),
                  name = "dwm")
  dem <- getData(dw_solve(dw_interp(mod, wyear = 2020)), "vDemInp",
                 merge = TRUE)
  expect_equal(sort(dem$value), c(9, 12))
})

test_that("one year of demand serves many weather years", {
  skip_if_no_solver()
  # no link on the demand: wind differs by weather year, demand does not
  wind <- newWeather(name = "WWIN", timeframe = "SEASON",
                     weather = rbind(dw_rows(2019L, 0.9, 0.6),
                                     dw_rows(2020L, 0.45, 0.3)))
  mod <- dw_model(wind, name = "dw1")
  mod <- add(mod, newTechnology(
    "EWIN", output = list(comm = "ELC"),
    capacity = data.frame(stock = 2),
    weather = data.frame(weather = "WWIN", waf.up = 1),
    af = data.frame(af.up = 1), cap2act = 1))
  scen <- dw_interp(mod, wyear = 2019:2020)
  expect_equal(nrow(dw_par(scen, "pDemand")), 2L)
  dem <- getData(dw_solve(scen), "vDemInp", merge = TRUE)
  expect_equal(dem$value, rep(3, 4))
})

test_that("a transform on the link is the transformed series", {
  skip_if_no_solver()
  raw <- dw_load(rbind(dw_rows(2019L, 2, 2), dw_rows(2020L, 3, 4)))
  raw@misc$transform <- list(HALF = function(weather, ...) weather / 2)
  by_fun <- dw_model(raw, dw_link(transform = "HALF"), name = "dwt")
  by_hand <- dw_model(two_loads(), dw_link(), name = "dwh")
  expect_equal(dw_obj(dw_solve(dw_interp(by_fun, wyear = 2019:2020))),
               dw_obj(dw_solve(dw_interp(by_hand, wyear = 2019:2020))),
               tolerance = 1e-8)
})

test_that("a series with no value at a slice of the demand is refused", {
  half <- dw_load(data.frame(region = "R1", timeslice = "WIN", wval = 1))
  expect_error(dw_interp(dw_model(half, dw_link())), "wdem")
})

test_that("a factor of zero is a value, not a gap", {
  skip_if_no_solver()
  zero <- dw_load(dw_rows(NA_integer_, 1, 0))
  dem <- getData(dw_solve(dw_interp(dw_model(zero, dw_link()))), "vDemInp",
                 merge = TRUE)
  expect_equal(sum(dem$value), 3)
})

test_that("a coarser series covers the slices under it", {
  skip_if_no_solver()
  ann <- newWeather(name = "WLOAD", timeframe = "ANNUAL",
                    weather = data.frame(region = "R1", timeslice = "ANNUAL",
                                         wval = 2))
  dem <- getData(dw_solve(dw_interp(dw_model(ann, dw_link()))), "vDemInp",
                 merge = TRUE)
  expect_equal(dem$value, c(6, 6))
})

test_that("an unknown weather on a demand is refused", {
  expect_error(dw_interp(dw_model(link = dw_link())), "WLOAD")
})

test_that("demand follows the weather years of its milestone", {
  skip_if_no_solver()
  mod <- dw_model(two_loads(), dw_link(), name = "dwp",
                  years = c(2025L, 2030L))
  s <- dw_solve(dw_interp(mod, wyear = list(2019:2020, `2025` = 2020)))
  dem <- getData(s, "vDemInp", merge = TRUE)
  expect_setequal(unique(paste(dem$year, dem$wyear)),
                  c("2025 2020", "2030 2019", "2030 2020"))
  expect_equal(sum(dem$value[dem$year == 2025]), 10.5)
  expect_equal(sum(dem$value[dem$year == 2030]), 16.5)
})

test_that("the back-ends agree on a weather factor on demand", {
  skip_if_tier_below("cross")
  skip_if_no_solver()
  scen <- dw_interp(dw_model(two_loads(), dw_link(), name = "dwx"),
                    wyear = 2019:2020)
  engines <- c("glpk",
               if (backend_usable("julia")) "julia_highs",
               if (backend_usable("pyomo")) "pyomo_glpk",
               if (has_multimod()) "mm_highs")
  got <- vapply(engines, function(e) {
    r <- try(dw_solve(scen, e), silent = TRUE)
    if (inherits(r, "try-error")) NA_real_ else dw_obj(r)
  }, numeric(1))
  expect_gt(length(engines), 1L)
  expect_false(anyNA(got))
  expect_equal(unname(got), rep(got[[1]], length(engines)), tolerance = 1e-6,
               info = toString(engines))
})

# --------------------------------------------------------------------------- #
# Units and sanity checks
# --------------------------------------------------------------------------- #

test_that("a demand of several pieces and no unit gives a warning", {
  expect_warning(
    newDemand("DE", commodity = "ELC", demand = data.frame(demand = 1),
              scale = data.frame(year = 2030, scale = 55)),
    "no unit")
  expect_warning(
    newDemand("DE", commodity = "ELC", demand = data.frame(demand = 55),
              weather = dw_link()),
    "no unit")
  # a unit on either side settles it
  expect_no_warning(
    newDemand("DE", commodity = "ELC", unit = "GWh",
              demand = data.frame(demand = 55), weather = dw_link()))
  expect_no_warning(
    newDemand("DE", commodity = "ELC", scale_unit = "GWh",
              demand = data.frame(demand = 1),
              scale = data.frame(year = 2030, scale = 55)))
  # a plain demand claims nothing and is not warned about
  expect_no_warning(
    newDemand("DE", commodity = "ELC", demand = data.frame(demand = 55)))
})

test_that("a unit on both the table and the scale is refused", {
  expect_error(
    newDemand("DE", commodity = "ELC", unit = "GWh", scale_unit = "GWh",
              demand = data.frame(demand = 55),
              scale = data.frame(year = 2030, scale = 1.1)),
    "both")
})

test_that("a weather series with a unit needs a transform", {
  expect_warning(
    newDemand("DE", commodity = "ELC", unit = "GWh",
              demand = data.frame(demand = 55),
              weather = dw_link(unit = "degC")),
    "transform")
  expect_no_warning(
    newDemand("DE", commodity = "ELC", unit = "GWh",
              demand = data.frame(demand = 55),
              weather = dw_link(unit = "degC", transform = "HDD")))
})

test_that("the build reports the mean weather factor by weather year", {
  scen <- dw_interp(dw_model(two_loads(), dw_link()), wyear = 2019:2020)
  fm <- .demand_factor_means(scen@modInp)
  expect_equal(fm$mean[fm$wyear == "2019"], 1)
  expect_equal(fm$mean[fm$wyear == "2020"], 1.75)   # (4.5 + 6) / (3 + 3)
  expect_null(.demand_factor_means(dw_interp(dw_model())@modInp))
})

test_that("a build warns about a demand with no unit and a factor of zero", {
  no_unit <- newModel(
    "dwnu", calendar = dw_cal(), region = "R1",
    horizon = suppressWarnings(newHorizon(2025)), discount = 0,
    repo = newRepository(
      "r", newCommodity("ELC", timeframe = "SEASON"),
      suppressWarnings(newDemand(
        "DE", commodity = "ELC",
        demand = data.frame(timeslice = c("WIN", "SUM"), demand = 3),
        weather = dw_link())),
      newImport("IMP", commodity = "ELC", import = data.frame(price = 100)),
      dw_load(dw_rows(NA_integer_, 1, 1))))
  expect_warning(
    suppressMessages(interpolate_model(no_unit, name = "nu", ondisk = FALSE)),
    "no unit")
  zero <- dw_model(dw_load(dw_rows(NA_integer_, 0, 0)), dw_link(), name = "dwz")
  expect_warning(
    suppressMessages(interpolate_model(zero, name = "z", ondisk = FALSE)),
    "removes the demand")
})
