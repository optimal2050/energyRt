# =========================================================================== #
# Feature family: trade-aux-caps (capacity links of a trade to an auxiliary
# commodity).
#
# A trade's capacity has no region, so a capacity link names the region where
# the auxiliary commodity is taken (`*2ainp`) or released (`*2aout`):
#   ncap2a*  per unit of NEW capacity, once, at construction
#   pho2a*   per unit of capacity reaching the end of its life
#   ret2a*   per unit of capacity retired early
#
# Corridor R1 -> R2, ELC at 1 in R1 and 100 in R2, demand 10 in R2, WAT at 2.
#   new capacity (one year, invcost 1 per endpoint, olife 50, discount 0):
#     base                       obj = 10 + 2 * 10 / 50        = 10.4
#     ncap2ainp 0.5 in R2: WAT 5 obj = 10.4 + 2 * 5            = 20.4
#     ncap2aout 0.5 in R2: WAT 5 released, nothing to pay      = 10.4
#   end of life (three years, stock 10, 10, 4: six units leave in 2022):
#     base                       obj = 3 * 10                  = 30
#     pho2ainp 0.3 in R1: WAT 1.8 in 2022, obj = 30 + 2 * 1.8  = 33.6
#   early retirement (stock 10, fixom 5 per endpoint, no demand: all retired
#   in 2020):
#     base                       obj                           = 0
#     ret2ainp 0.1 in R1: WAT 1 in 2020,   obj = 2 * 1         = 2
# =========================================================================== #

tc_model <- function(aeff = NULL, name = "tc", years = 2020,
                     capacity = data.frame(),
                     invcost = data.frame(),
                     fixom = data.frame(),
                     retire = FALSE,
                     demand = 10) {
  TRD <- newTrade(
    "TRD", commodity = "ELC", cap2act = 1, routes = TR_ONE_WAY,
    capacity = capacity, invcost = invcost, fixom = fixom,
    vintage = data.frame(olife = 50L),
    optimizeRetirement = retire,
    aux = if (is.null(aeff)) data.frame() else
      data.frame(acomm = "WAT", unit = "kt"),
    aeff = if (is.null(aeff)) data.frame() else aeff)
  newModel(
    name = name, region = c("R1", "R2"), discount = 0, calendar = tr_cal(),
    horizon = newHorizon(years, intervals = rep(1, length(years))),
    optimizeRetirement = retire,
    repo = newRepository("tc_repo",
      newCommodity("ELC", timeframe = "ANNUAL"),
      newCommodity("WAT", timeframe = "ANNUAL"),
      newSupply("SUP", commodity = "ELC",
                supply = data.frame(region = c("R1", "R2"), cost = c(1, 100))),
      newSupply("SUPW", commodity = "WAT", supply = data.frame(cost = 2)),
      TRD,
      newDemand("DEM", commodity = "ELC",
                demand = data.frame(region = "R2", demand = demand))))
}

tc_solve <- function(mod, engine = "glpk") {
  suppressMessages(suppressWarnings(solve_scenario(
    interpolate_model(mod, name = mod@name, ondisk = FALSE, verbose = FALSE),
    solver = solver_options[[engine]], force = TRUE)))
}

tc_obj <- function(s) getData(s, "vObjective", merge = TRUE)$value[1]

tc_aux <- function(s, name = "vTradeIrAInp") {
  d <- as.data.frame(suppressWarnings(getData(s, name, merge = TRUE, process = FALSE)))
  if (!nrow(d)) return(d)
  d[d$value != 0, c("region", "year", "value"), drop = FALSE]
}

TC_BUILD <- data.frame(region = c("R1", "R2"), invcost = 1)

# --------------------------------------------------------------------------- #

# @covers pTradeNCap2AInp depth=S backends=glpk
test_that("new trade capacity takes the auxiliary commodity in the named region", {
  skip_if_no_solver()
  base <- tc_solve(tc_model(invcost = TC_BUILD, name = "tc_n0"))
  expect_equal(tc_obj(base), 10.4)

  s <- tc_solve(tc_model(
    data.frame(acomm = "WAT", region = "R2", ncap2ainp = 0.5),
    invcost = TC_BUILD, name = "tc_n1"))
  a <- tc_aux(s)
  expect_equal(a$region, "R2")
  expect_equal(a$value, 5)
  expect_equal(tc_obj(s), 20.4)
})

# @covers pTradeNCap2AOut depth=S backends=glpk
test_that("new trade capacity releases the auxiliary commodity", {
  skip_if_no_solver()
  s <- tc_solve(tc_model(
    data.frame(acomm = "WAT", region = "R2", ncap2aout = 0.5),
    invcost = TC_BUILD, name = "tc_n2"))
  a <- tc_aux(s, "vTradeIrAOut")
  expect_equal(a$region, "R2")
  expect_equal(a$value, 5)
  expect_equal(tc_obj(s), 10.4)
})

# @covers pTradePho2AInp depth=S backends=glpk
test_that("trade capacity reaching its end of life is charged once", {
  skip_if_no_solver()
  stock <- data.frame(year = 2020:2022, stock = c(10, 10, 4))
  base <- tc_solve(tc_model(years = 2020:2022, capacity = stock,
                            name = "tc_p0"))
  expect_equal(tc_obj(base), 30)

  s <- tc_solve(tc_model(
    data.frame(acomm = "WAT", region = "R1", pho2ainp = 0.3),
    years = 2020:2022, capacity = stock, name = "tc_p1"))
  a <- tc_aux(s)
  expect_equal(a$region, "R1")
  expect_equal(a$year, 2022)
  expect_equal(a$value, 1.8)
  expect_equal(tc_obj(s), 33.6)
})

# @covers pTradeRet2AInp depth=S backends=glpk
test_that("trade capacity retired early is charged in the year it leaves", {
  skip_if_no_solver()
  stock <- data.frame(year = c(2020, 2022), stock = c(10, 10))
  fixom <- data.frame(region = c("R1", "R2"), fixom = 5)
  base <- tc_solve(tc_model(years = 2020:2022, capacity = stock,
                            fixom = fixom, retire = TRUE, demand = 0,
                            name = "tc_r0"))
  expect_equal(tc_obj(base), 0)

  s <- tc_solve(tc_model(
    data.frame(acomm = "WAT", region = "R1", ret2ainp = 0.1),
    years = 2020:2022, capacity = stock, fixom = fixom, retire = TRUE,
    demand = 0, name = "tc_r1"))
  a <- tc_aux(s)
  expect_equal(a$region, "R1")
  expect_equal(a$year, 2020)
  expect_equal(a$value, 1)
  expect_equal(tc_obj(s), 2)
})

test_that("a capacity link with no region is refused", {
  tr <- function(aeff) newTrade("TRD", commodity = "ELC", routes = TR_ONE_WAY,
                                aux = data.frame(acomm = "WAT"), aeff = aeff)
  for (k in c("ncap2ainp", "ncap2aout", "pho2ainp", "pho2aout", "ret2ainp",
              "ret2aout")) {
    ae <- data.frame(acomm = "WAT", x = 0.5)
    names(ae)[2] <- k
    expect_error(tr(ae), paste0("aeff.", k, ".*needs a `region`"))
    # a flow link on the same row does not stand in for the region
    expect_error(tr(cbind(ae, csrc2ainp = 0.1)), "needs a `region`")
    expect_s4_class(tr(cbind(ae, region = "R1")), "trade")
  }
  # flow links need no region
  ok <- tr(data.frame(acomm = "WAT", csrc2ainp = 0.1))
  expect_s4_class(ok, "trade")
  expect_error(update(ok, aeff = data.frame(acomm = "WAT", pho2ainp = 1)),
               "needs a `region`")

  # an object changed through its slot is refused at interpolation
  mod <- tc_model(data.frame(acomm = "WAT", region = "R1", ncap2ainp = 0.5),
                  invcost = TC_BUILD, name = "tc_na")
  mod@data[[1]]@data$TRD@aeff$region <- NA_character_
  expect_error(suppressMessages(suppressWarnings(interpolate_model(
    mod, name = "tc_na", ondisk = FALSE, verbose = FALSE))),
    "needs a `region`")
})

# @covers pTradeNCap2AInp pTradePho2AInp pTradeRet2AInp depth=S backends=glpk,mm,julia,pyomo
test_that("the capacity links agree across the backends", {
  skip_if_tier_below("cross")
  skip_if_no_solver()
  stock3 <- data.frame(year = 2020:2022, stock = c(10, 10, 4))
  stock2 <- data.frame(year = c(2020, 2022), stock = c(10, 10))
  fixom <- data.frame(region = c("R1", "R2"), fixom = 5)
  mods <- list(
    list(20.4, function() tc_model(
      data.frame(acomm = "WAT", region = "R2", ncap2ainp = 0.5),
      invcost = TC_BUILD, name = "tc_xn")),
    list(33.6, function() tc_model(
      data.frame(acomm = "WAT", region = "R1", pho2ainp = 0.3),
      years = 2020:2022, capacity = stock3, name = "tc_xp")),
    list(2, function() tc_model(
      data.frame(acomm = "WAT", region = "R1", ret2ainp = 0.1),
      years = 2020:2022, capacity = stock2, fixom = fixom, retire = TRUE,
      demand = 0, name = "tc_xr")))
  for (engine in c("mm_highs", "julia_highs", "pyomo_highs")) {
    for (m in mods) {
      expect_equal(tc_obj(tc_solve(m[[2]](), engine)), m[[1]],
                   tolerance = 1e-6, label = paste(engine, m[[2]]()@name))
    }
  }
})
