# An infinite operational life: kept by the constructors and `update()`, and a
# process that never retires in the model. Five yearly milestones, demand 1 a
# year: capacity of a two-year life is built in 2020, 2022 and 2024, of an
# infinite life in 2020 only.

oi_make <- list(
  technology = function(...) newTechnology("PRC", input = list(comm = "GAS"),
    output = list(comm = "ELC"), invcost = list(invcost = 60), ...),
  storage = function(...) newStorage("PRC", commodity = "ELC", ...),
  trade = function(...) newTrade("PRC", commodity = "GAS",
    routes = data.frame(src = "R1", dst = "R2"),
    invcost = data.frame(region = "R1", invcost = 60), ...)
)

oi_model <- function(cls, olife, name) {
  prc <- oi_make[[cls]](olife = olife)
  tech <- cls == "technology"
  dem <- if (tech) "ELC" else "GAS"
  newModel(
    name = name, region = if (tech) "R1" else c("R1", "R2"), discount = 0.05,
    horizon = newHorizon(2020:2024, intervals = rep(1, 5)),
    repo = newRepository("oi_repo",
      newCommodity("GAS", timeframe = "ANNUAL"),
      newCommodity("ELC", timeframe = "ANNUAL"),
      newSupply("SUP", commodity = "GAS", region = "R1",
                supply = data.frame(cost = 1)),
      prc,
      newDemand("DEM", commodity = dem, demand = data.frame(
        region = if (tech) "R1" else "R2", demand = 1))))
}

oi_built <- function(cls, olife, engine = "glpk") {
  s <- suppressMessages(suppressWarnings(solve_scenario(
    interpolate_model(oi_model(cls, olife, paste0("oi_", cls)),
                      name = paste0("oi_", cls), ondisk = FALSE,
                      verbose = FALSE),
    solver = solver_options[[engine]], force = TRUE)))
  v <- c(technology = "vTechNewCap", trade = "vTradeNewCap")[[cls]]
  d <- as.data.frame(getData(s, v, merge = TRUE, process = FALSE))
  sort(d$year[d$value > 1e-9])
}

test_that("an infinite life is kept in every form", {
  for (cls in names(oi_make)) {
    f <- oi_make[[cls]]
    expect_no_warning({
      forms <- list(f(olife = Inf), f(olife = list(olife = Inf)),
                    f(vintage = data.frame(olife = Inf)),
                    f(vintage = list(olife = Inf)),
                    update(f(olife = 20), olife = Inf))
    })
    for (x in forms) expect_identical(x@vintage$olife, Inf, info = cls)
    # the other bounds: infinite is no bound
    x <- f(start = -Inf, end = Inf, olife = 20)
    expect_identical(x@vintage$olife, 20, info = cls)
    expect_true(is.na(x@vintage$start) && is.na(x@vintage$end), info = cls)
  }
})

test_that("a finite life stays in whole years", {
  for (cls in names(oi_make)) {
    expect_identical(oi_make[[cls]](olife = 20.5)@vintage$olife, 20, info = cls)
    expect_identical(oi_make[[cls]](vintage = data.frame(olife = 20L))@vintage$olife,
                     20, info = cls)
  }
})

test_that("an object saved with an integer life takes an infinite one", {
  for (cls in names(oi_make)) {
    x <- oi_make[[cls]](olife = 20)
    x@vintage$olife <- as.integer(x@vintage$olife)
    expect_identical(update(x, olife = Inf)@vintage$olife, Inf, info = cls)
  }
})

# @covers mTechOlifeInf mTradeOlifeInf depth=S backends=glpk
test_that("a process with an infinite life is built once", {
  skip_if_no_solver()
  for (cls in c("technology", "trade")) {
    expect_equal(oi_built(cls, 2), c(2020, 2022, 2024), info = cls)
    expect_equal(oi_built(cls, Inf), 2020, info = cls)
  }
})

# @covers mTechOlifeInf mTradeOlifeInf depth=S backends=glpk,mm,julia,pyomo
test_that("an infinite life agrees across the backends", {
  skip_if_tier_below("cross")
  skip_if_no_solver()
  for (cls in c("technology", "trade")) {
    for (engine in c("mm_highs", "julia_highs", "pyomo_highs")) {
      expect_equal(oi_built(cls, Inf, engine), 2020, info = paste(cls, engine))
    }
  }
})

test_that("levcost() of an infinite life charges the perpetual annuity", {
  lc <- function(olife) {
    suppressMessages(suppressWarnings(levcost(
      oi_make$technology(olife = olife), fuel_costs = c(GAS = 0),
      discount = 0.05, verbose = FALSE)))$levcost$levcost
  }
  expect_equal(as.numeric(lc(Inf))[1], 60 * 0.05, tolerance = 1e-6)
})
