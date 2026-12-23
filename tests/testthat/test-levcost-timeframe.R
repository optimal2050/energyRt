# =========================================================================== #
# levcost() pricing timeframe: when the ANNUAL collapse is sound, when it is
# not, and what happens in each case.
#
# `levcost()` prices on an ANNUAL timeframe by default: weather is collapsed to
# one annual capacity factor and the calendar becomes a single ANNUAL slice.
# Two things make that collapse invalid rather than approximate -- more than one
# weather factor on a process (the annual mean of a product is not the product
# of the annual means), and parameter rows pinned to a named sub-annual
# timeslice (the slice stops existing). `timeframe = "auto"` detects both and
# prices natively instead; an explicit `"ANNUAL"` declines.
#
# Added 2026-10-03 with the collapse fix: the collapse rewrote the weather data
# and the commodity timeframe but left the PROCESS declaring its sub-annual
# timeframe, so `get_process_timeframe()` kept building an hourly timeslice
# domain and the model died on `pTechAfLo[...,HOUR] out of domain`. That hit any
# sub-annual technology on the solve path, with or without variants.
# =========================================================================== #

tf_hours <- function() sprintf("d%03d_h%02d", rep(1:365, each = 24),
                               rep(0:23, times = 365))

tf_weather <- function(name, level) {
  set.seed(1)
  newWeather(name, timeframe = "HOUR", region = "R1",
             weather = data.frame(region = "R1", timeslice = tf_hours(),
                                  wval = pmin(pmax(level + 0.1 *
                                                   stats::runif(8760), 0), 1)))
}

# An hourly wind-like technology: sub-annual @timeframe, weather-driven, no fuel.
tf_tech <- function(weathers = "W_A", subannual = FALSE) {
  a <- list(name = "WND", output = data.frame(comm = "ELC", unit = "MWh"),
            cap2act = 8760, region = "R1", timeframe = "HOUR",
            invcost = list(invcost = 1000, wacc = 0.07),
            fixom = list(fixom = 12))
  a$weather <- data.frame(weather = weathers, waf.fx = 1)
  if (subannual) a$varom <- data.frame(timeslice = "d001_h00", varom = 5)
  do.call(newTechnology, a)
}

tf_run <- function(tech, ...) {
  suppressWarnings(suppressMessages(levcost(tech, comm = "ELC",
                           weather = list(tf_weather("W_A", 0.25),
                                          tf_weather("W_B", 0.35)),
                           region = "R1", horizon = newHorizon(2020:2049),
                           discount = 0.07, cache = FALSE, verbose = FALSE,
                           ...)))
}

# Covers the R API: levcost()
test_that("a sub-annual technology annualizes and prices on both engines", {
  skip_if_no_solver()
  # The regression: the collapse left @timeframe = "HOUR" while installing a
  # single-slice ANNUAL calendar, so the solver got an out-of-domain af index.
  a <- tf_run(tf_tech(), method = "analytic")
  s <- tf_run(tf_tech(), method = "solve")

  expect_true(is.finite(a$levcost_npv))
  expect_true(is.finite(s$levcost_npv))
  expect_equal(unname(a$levcost_npv), unname(s$levcost_npv), tolerance = 5e-5)
})

# Covers the R API: levcost()
test_that("two weather factors decline annualization", {
  # One af row per @weather row, all at timeslice = NA: they collide, and no
  # single annual factor represents the pair once the series covary.
  expect_error(tf_run(tf_tech(c("W_A", "W_B")), timeframe = "ANNUAL"),
               "more than one @weather factor")
})

# Covers the R API: levcost()
test_that("a sub-annual parameter row declines annualization, and is named", {
  expect_error(tf_run(tf_tech(subannual = TRUE), timeframe = "ANNUAL"),
               "sub-annual parameter rows")
  # the reason has to name the slot, or it is not actionable
  expect_error(tf_run(tf_tech(subannual = TRUE), timeframe = "ANNUAL"),
               "@varom")
})

# Covers the R API: levcost()
test_that("auto falls back to the native timeframe instead of annualizing", {
  # and native then insists on a calendar rather than guessing one
  expect_error(tf_run(tf_tech(c("W_A", "W_B"))), "needs a `calendar")
  expect_output(
    try(levcost(tf_tech(c("W_A", "W_B")), comm = "ELC",
                weather = list(tf_weather("W_A", 0.25), tf_weather("W_B", 0.35)),
                region = "R1", horizon = newHorizon(2020:2049), discount = 0.07,
                cache = FALSE, verbose = TRUE), silent = TRUE),
    "native timeframe")
})

# Covers the R API: levcost()
test_that("native never guesses a sub-annual calendar", {
  expect_error(tf_run(tf_tech(), timeframe = "native"), "needs a `calendar")
})

# Covers the R API: levcost()
test_that("an annual technology needs no calendar from the caller", {
  # The guard must fire only for a process whose timeslices an annual calendar
  # cannot hold. Routed through the solver because the analytic engine declines
  # `timeframe = "native"` unconditionally, for reasons of its own.
  skip_if_no_solver()
  flat <- newTechnology(name = "GAS", output = data.frame(comm = "ELC", unit = "PJ"),
                        cap2act = 1, region = "R1",
                        invcost = list(invcost = 1000, wacc = 0.07))
  r <- suppressWarnings(suppressMessages(
    levcost(flat, comm = "ELC", region = "R1", horizon = newHorizon(2020:2049),
            discount = 0.07, method = "solve", timeframe = "native",
            cache = FALSE, verbose = FALSE)))
  expect_s3_class(r, "levcost")
  expect_true(is.finite(r$levcost_npv))
})

test_that(".levcost_annual_blockers() reports each reason and nothing else", {
  f <- utils::getFromNamespace(".levcost_annual_blockers", "energyRt")

  expect_length(f(tf_tech()), 0L)
  expect_match(f(tf_tech(c("W_A", "W_B"))), "@weather factor", all = FALSE)
  expect_match(f(tf_tech(subannual = TRUE)), "sub-annual", all = FALSE)
  # both at once are reported together, not the first only
  expect_length(f(tf_tech(c("W_A", "W_B"), subannual = TRUE)), 2L)
  # an ANNUAL timeslice label is not sub-annual
  ok <- tf_tech()
  ok@varom <- data.frame(timeslice = "ANNUAL", varom = 5)
  expect_length(f(ok), 0L)
})

# Covers the R API: levcost()
test_that("a weather factor scales the declared availability, as in the model", {
  skip_if_no_solver()
  W <- newWeather("W", timeframe = "ANNUAL", weather = data.frame(wval = 0.5))
  run <- function(af, waf, ...) suppressWarnings(suppressMessages(levcost(
    newTechnology("PP", input = list(comm = "COA"), output = list(comm = "ELC"),
                  ceff = list(comm = "COA", cinp2use = 0.4), af = af,
                  weather = c(list(weather = "W"), waf),
                  invcost = list(invcost = 100), olife = 30),
    fuel_costs = c(COA = 3), weather = W, cache = FALSE, verbose = FALSE, ...)))$levcost_npv
  cases <- list(list(list(af.up = 0.8), list(waf.up = 1)),
                list(list(af.fx = 0.8), list(waf.fx = 1)),
                list(list(af.lo = 0.2, af.up = 0.8), list(waf.fx = 1)),
                list(list(af.fx = 0.8), list(waf.lo = 1)))
  for (k in cases) {
    native <- run(k[[1]], k[[2]], timeframe = "native", calendar = newCalendar())
    expect_equal(run(k[[1]], k[[2]], method = "solve"), native, tolerance = 5e-5)
  }
  expect_equal(run(cases[[1]][[1]], cases[[1]][[2]], method = "analytic"),
               run(cases[[1]][[1]], cases[[1]][[2]], method = "solve"), tolerance = 5e-5)
})

test_that(".levcost_scale_af() keeps keys, years and unrelated rows", {
  af <- function(...) {
    d <- list(...)
    base <- new("technology")@af[rep(NA_integer_, length(d[[1]])), ]
    base[names(d)] <- d
    rownames(base) <- NULL
    base
  }
  cf <- function(cf, region = "R1", year = NA_integer_, cluster = NA_character_)
    data.frame(region = region, year = year, cluster = cluster, cf = cf)
  up <- c(lo = NA, up = 1)
  # a ramp row and another region stay as they are
  o <- .levcost_scale_af(af(region = c("R1", "R2", NA), af.up = c(0.8, 0.9, NA),
                            rampup = c(NA, NA, 3)), cf(0.5), up)
  expect_equal(o$af.up, c(0.4, 0.9, NA))
  expect_equal(o$rampup[3], 3)
  # one row per grade; a grade with nothing declared takes the factor itself
  o <- .levcost_scale_af(af(cluster = "a", af.up = 0.8), cf(c(0.5, 0.3), cluster = c("a", "b")), up)
  expect_equal(o$af.up[match(c("a", "b"), o$cluster)], c(0.4, 0.3))
  # years on both sides: the bound is read between its own years
  o <- .levcost_scale_af(af(year = c(2020L, 2040L), af.up = c(0.6, 0.8)),
                         cf(c(0.5, 1), year = c(2030L, 2040L)), up)
  expect_equal(o$af.up[match(c(2020, 2030, 2040), o$year)], c(0.3, 0.35, 0.8))
  # an expanded cell carries its own region label
  o <- .levcost_scale_af(af(region = "R1_v1", af.up = 0.8), cf(0.5), up, regions = "R1_v1")
  expect_equal(o$af.up, 0.4)
  expect_equal(o$region, "R1_v1")
})

# Covers the R API: levcost()
test_that("a weather factor on an efficiency is not taken for an availability", {
  skip_if_no_solver()
  W <- newWeather("W", timeframe = "ANNUAL", weather = data.frame(wval = 0.5))
  mk <- function(...) newTechnology("PP", input = list(comm = "COA"),
    output = list(comm = "ELC"), ceff = list(comm = "COA", cinp2use = 0.4),
    invcost = list(invcost = 100), olife = 30, ...)
  run <- function(tech, ...) suppressWarnings(suppressMessages(levcost(
    tech, fuel_costs = c(COA = 3), weather = W, cache = FALSE, verbose = FALSE, ...)))
  eff <- mk(weather = list(weather = "W", comm = "COA", wcinp2use = 1))
  cost <- function(r) {
    d <- r$cost_breakdown_npv
    stats::setNames(d$value, d$component)[c("eac", "input")]
  }
  plain <- cost(run(mk()))
  weath <- cost(run(eff, calendar = newCalendar()))
  # half the efficiency: the same plant, twice the fuel
  expect_equal(weath, plain * c(1, 2), tolerance = 5e-5)
  expect_error(run(eff), "wcinp2use")
  expect_error(run(eff, timeframe = "ANNUAL"), "wcinp2use")
  f <- .levcost_annual_blockers
  expect_match(f(mk(weather = list(weather = "W", wafs.up = 1), afs = list(timeslice = "ANNUAL", afs.up = 1))),
               "wafs.up", all = FALSE)
})
