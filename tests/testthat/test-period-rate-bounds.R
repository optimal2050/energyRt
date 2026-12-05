# `ncap.*` and `ret.*` bound a YEARLY rate: the bound equations carry no
# period length. Two five-year milestones, so a bound multiplied or divided by
# the period length is off by 5 and fixed bounds make every number exact:
#   ncap.fx = 3 a year   -> rate 3, standing 15 then 30
#   ret.fx  = 2 a year   -> rate 2, legacy stock of 100 standing at 90 then 80
# Technology `ncap.up` is covered in test-multiyear-invariance.R.

pr_hor <- function() {
  newHorizon(2021:2030, intervals = c(5, 5), force_BY_interval_to_1_year = FALSE)
}

pr_cal <- function() newCalendar(
  timetable = make_timetable(struct = list(ANNUAL = "ANNUAL",
                                           SLICE = sprintf("t%02d", 1:4))),
  name = "prc")

pr_model <- function(name, ..., region = "R1", optret = FALSE) {
  newModel(
    name = name, region = region, horizon = pr_hor(), discount = 0,
    calendar = pr_cal(), optimizeRetirement = optret,
    repo = newRepository("prr", newCommodity("ELC", timeframe = "SLICE"), ...))
}

pr_tech <- function(name, capacity, optret = FALSE) {
  pr_model(name, optret = optret,
    newTechnology("TECH", output = data.frame(comm = "ELC", unit = "GWh"),
                  cap2act = 1, capacity = capacity,
                  fixom = data.frame(fixom = 1),
                  vintage = data.frame(olife = 50L),
                  optimizeRetirement = optret),
    newSupply("BACK", commodity = "ELC", supply = data.frame(cost = 1000)),
    newDemand("DEM", commodity = "ELC", demand = data.frame(demand = 1)))
}

pr_storage <- function(name, capacity, optret = FALSE) {
  pr_model(name, optret = optret,
    newStorage("STG", commodity = "ELC", capacity = capacity, duration = 4,
               fixom = data.frame(out.fixom = 1),
               vintage = data.frame(olife = 50L),
               optimizeRetirement = optret),
    newSupply("SUP", commodity = "ELC", supply = data.frame(cost = 1)),
    newDemand("DEM", commodity = "ELC", demand = data.frame(demand = 1)))
}

pr_trade <- function(name, capacity, optret = FALSE) {
  pr_model(name, region = c("R1", "R2"), optret = optret,
    newTrade("TRD", commodity = "ELC", cap2act = 1, capacity = capacity,
             routes = data.frame(src = "R1", dst = "R2"),
             fixom = data.frame(fixom = 1),
             vintage = data.frame(olife = 50L),
             optimizeRetirement = optret),
    newSupply("SUP", commodity = "ELC",
              supply = data.frame(region = c("R1", "R2"), cost = c(1, 1000))),
    newDemand("DEM", commodity = "ELC", region = "R2",
              demand = data.frame(demand = 1)))
}

pr_solve <- function(mod) {
  scen <- suppressMessages(suppressWarnings(
    interpolate_model(mod, name = mod@name, overwrite = TRUE)))
  suppressMessages(suppressWarnings(
    solve_scenario(scen, solver = solver_options$glpk, wait = TRUE,
                   tmp.del = TRUE, force = TRUE)))
}

# values of one variable in milestone order
pr_val <- function(sol, name) {
  d <- as.data.frame(suppressMessages(getData(sol, name, merge = TRUE)))
  expect_equal(nrow(d), 2L, info = name)
  d$value[order(d$year)]
}

test_that("a storage ncap bound is the yearly build of each part", {
  skip_if_no_solver()
  sol <- pr_solve(pr_storage("pr_sn", data.frame(
    region = "R1", out.ncap.fx = 3, inp.ncap.fx = 3, stg.ncap.fx = 12)))
  expect_equal(pr_val(sol, "vStorageOutNewCap"), c(3, 3), tolerance = 1e-6)
  expect_equal(pr_val(sol, "vStorageInpNewCap"), c(3, 3), tolerance = 1e-6)
  expect_equal(pr_val(sol, "vStorageStgNewCap"), c(12, 12), tolerance = 1e-6)
  expect_equal(pr_val(sol, "vStorageOutCap"), c(15, 30), tolerance = 1e-6)
  expect_equal(pr_val(sol, "vStorageInpCap"), c(15, 30), tolerance = 1e-6)
  expect_equal(pr_val(sol, "vStorageStgCap"), c(60, 120), tolerance = 1e-6)
})

test_that("a trade ncap bound is the yearly build", {
  skip_if_no_solver()
  sol <- pr_solve(pr_trade("pr_tn", data.frame(ncap.fx = 3)))
  expect_equal(pr_val(sol, "vTradeNewCap"), c(3, 3), tolerance = 1e-6)
  expect_equal(pr_val(sol, "vTradeCap"), c(15, 30), tolerance = 1e-6)
  lo <- pr_solve(pr_trade("pr_tl", data.frame(ncap.lo = 3)))
  expect_equal(pr_val(lo, "vTradeNewCap"), c(3, 3), tolerance = 1e-6)
})

test_that("a technology ret bound is the yearly retirement", {
  skip_if_no_solver()
  sol <- pr_solve(pr_tech("pr_tr", optret = TRUE, data.frame(
    region = "R1", stock = 100, ret.fx = 2)))
  expect_equal(pr_val(sol, "vTechRetiredStock"), c(2, 2), tolerance = 1e-6)
  expect_equal(pr_val(sol, "vTechCap"), c(90, 80), tolerance = 1e-6)
})

test_that("a storage ret bound is the yearly retirement of each part", {
  skip_if_no_solver()
  sol <- pr_solve(pr_storage("pr_sr", optret = TRUE, data.frame(
    region = "R1", out.stock = 100, inp.stock = 100, stg.stock = 400,
    out.ret.fx = 2, inp.ret.fx = 2, stg.ret.fx = 8)))
  expect_equal(pr_val(sol, "vStorageOutRetiredStock"), c(2, 2), tolerance = 1e-6)
  expect_equal(pr_val(sol, "vStorageInpRetiredStock"), c(2, 2), tolerance = 1e-6)
  expect_equal(pr_val(sol, "vStorageStgRetiredStock"), c(8, 8), tolerance = 1e-6)
  expect_equal(pr_val(sol, "vStorageOutCap"), c(90, 80), tolerance = 1e-6)
  expect_equal(pr_val(sol, "vStorageStgCap"), c(360, 320), tolerance = 1e-6)
})

test_that("a trade ret bound is the yearly retirement", {
  skip_if_no_solver()
  sol <- pr_solve(pr_trade("pr_rr", optret = TRUE,
                           data.frame(stock = 100, ret.fx = 2)))
  expect_equal(pr_val(sol, "vTradeRetiredStock"), c(2, 2), tolerance = 1e-6)
  expect_equal(pr_val(sol, "vTradeCap"), c(90, 80), tolerance = 1e-6)
})
