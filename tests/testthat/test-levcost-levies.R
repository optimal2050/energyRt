# Taxes and subsidies in levcost(): the levies of `repo` or of the container
# that reach the technology enter its cost as a component named after the
# commodity charged, or as `tax` and `subsidy` on its activity and capacity.

ll_coa <- function(emis = 0.1) newCommodity("COA", timeframe = "ANNUAL",
  emis = data.frame(comm = "CO2", emis = emis))
ll_tech <- function(name = "ECOA", combustion = 1, region = character(),
                    vintage = data.frame(olife = 10), ...) {
  newTechnology(name, input = data.frame(comm = "COA", combustion = combustion),
                output = list(comm = "ELC"),
                ceff = data.frame(comm = "COA", cinp2use = 100),
                cap2act = 8.76, invcost = data.frame(invcost = 1),
                vintage = vintage, region = region, ...)
}
ll_cost <- function(x, ...) suppressWarnings(suppressMessages(
  levcost(x, price = c(COA = 3), cache = FALSE, verbose = FALSE, ...)))
ll_part <- function(lc, k) {
  d <- lc$cost_breakdown_npv
  v <- d$value[d$component == k]
  if (length(v)) v else 0
}

test_that("a tax on an emission is a component of the cost", {
  skip_if_no_solver()
  base <- ll_cost(ll_tech())
  tax <- newTax("TCO2", comm = "CO2", tax = data.frame(bal = 50))
  lc <- ll_cost(ll_tech(), repo = list(ll_coa(), tax))
  # 0.01 PJ of coal per GWh x 0.1 kt/PJ x 50
  expect_equal(ll_part(lc, "CO2"), 0.05, tolerance = 1e-6)
  expect_equal(ll_part(lc, "tax"), 0)
  expect_equal(unname(lc$levcost_npv - base$levcost_npv), 0.05, tolerance = 1e-6)
  expect_equal(sum(lc$cost_breakdown_npv$value), unname(lc$levcost_npv),
               tolerance = 1e-6)
  expect_equal(unname(ll_cost(ll_tech(), repo = list(ll_coa(), tax),
                              levies = FALSE)$levcost_npv),
               unname(base$levcost_npv))
})

test_that("a tax reaches an emission through its aggregate", {
  skip_if_no_solver()
  lc <- ll_cost(ll_tech(), repo = list(
    ll_coa(), newCommodity("GHG", agg = data.frame(comm = "CO2", agg = 2)),
    newTax("TGHG", comm = "GHG", tax = data.frame(bal = 50))))
  expect_equal(ll_part(lc, "GHG"), 0.1, tolerance = 1e-6)
})

test_that("a removed emission and a subsidy are credits", {
  skip_if_no_solver()
  lc <- ll_cost(ll_tech(combustion = -0.9), repo = list(
    ll_coa(), newTax("TCO2", comm = "CO2", tax = data.frame(bal = 50))))
  expect_equal(ll_part(lc, "CO2"), -0.045, tolerance = 1e-6)
  lc <- ll_cost(ll_tech(), repo = list(newSubsidy(
    "S", process = "ECOA", comm = "ELC", subsidy = data.frame(out = 0.01))))
  expect_equal(ll_part(lc, "ELC"), -0.01, tolerance = 1e-6)
})

test_that("a levy on another process or commodity is left out", {
  tax <- list(newTax("A", process = "EGAS", tax = data.frame(act = 1)),
              newTax("B", comm = "NOX", tax = data.frame(bal = 1)))
  lc <- ll_cost(ll_tech(), repo = tax)
  expect_identical(lc$method, "analytic")
  expect_equal(ll_part(lc, "tax"), 0)
  out <- capture.output(suppressWarnings(levcost(
    ll_tech(), repo = tax, cache = FALSE, verbose = TRUE)), type = "output")
  msg <- c(out, capture.output(suppressWarnings(levcost(
    ll_tech(), repo = tax, cache = FALSE, verbose = TRUE)), type = "message"))
  expect_true(any(grepl("not charged on 'ECOA'.*A, B", msg)))
})

ll_model <- function() newModel("ll", region = c("R1", "R2"),
  calendar = en_calendars[["d1_h1"]], horizon = newHorizon(2025), discount = 0.05,
  repo = newRepository("r", ll_coa(), newCommodity("CO2", timeframe = "ANNUAL"),
    newCommodity("ELC", timeframe = "ANNUAL"),
    newSupply("SUP", commodity = "COA", supply = data.frame(cost = 3)),
    ll_tech(region = c("R1", "R2")),
    ll_tech("EVIN", region = c("R1", "R2"), vintage = data.frame(
      vintage = c("a", "b"), start = c(2025, 2030), olife = 10)),
    newStorage("STG", commodity = "ELC", region = c("R1", "R2"),
               invcost = data.frame(stg.invcost = 1)),
    newTax("T1", comm = "CO2",
           tax = data.frame(region = c("R1", "R2"), bal = c(50, 100))),
    newTax("T2", process = "EVIN", vintage = "a", tax = data.frame(act = 0.01)),
    newTax("T3", process = "STG", comm = "ELC", tax = data.frame(out = 0.01))))

test_that("a model's taxes are charged by region and by variant", {
  skip_if_no_solver()
  mod <- ll_model()
  price <- function(...) suppressWarnings(suppressMessages(
    levcost(mod, ..., cache = FALSE, verbose = FALSE)))
  expect_equal(ll_part(price(name = "ECOA", region = "R1"), "CO2"), 0.05,
               tolerance = 1e-6)
  expect_equal(ll_part(price(name = "ECOA", region = "R2"), "CO2"), 0.1,
               tolerance = 1e-6)
  for (run in c("single", "sequential")) {
    v <- price(name = "EVIN", run = run)
    # the tax on the activity of the vintage `a`, and the one on CO2
    expect_equal(vapply(v, ll_part, numeric(1), "tax", USE.NAMES = FALSE),
                 c(0.01, 0), tolerance = 1e-6, info = run)
    expect_equal(vapply(v, ll_part, numeric(1), "CO2", USE.NAMES = FALSE),
                 c(0.05, 0.05), tolerance = 1e-6, info = run)
  }
})

test_that("a storage pays the levies on its flows and its parts", {
  stg <- newStorage("STG", commodity = "ELC", region = "R1", olife = 3,
    invcost = data.frame(stg.invcost = 100, inp.invcost = 10, out.invcost = 10),
    seff = data.frame(inp.eff = 0.9, out.eff = 0.9))
  repo <- list(
    newSupply("SUP", commodity = "ELC", supply = data.frame(cost = 0.05)),
    newTax("A", comm = "ELC", tax = data.frame(inp = 0.1, out = 0.01)),
    newSubsidy("B", process = "STG", comm = "ELC", subsidy = data.frame(out = 0.02)))
  price <- function(..., extra = list()) levcost(
    stg, repo = c(repo, extra), horizon = newHorizon(2025:2029), region = "R1",
    cache = FALSE, verbose = FALSE, ...)
  lc <- price(method = "analytic")
  expect_equal(levcost(stg, repo = do.call(newRepository, c(list("r"), repo)),
                       horizon = newHorizon(2025:2029), region = "R1",
                       method = "analytic", cache = FALSE, verbose = FALSE)$levcost_npv,
               lc$levcost_npv)
  # charged per unit delivered, and the levy its supply passes on
  # the tax and the subsidy on ELC, in one component
  expect_equal(ll_part(lc, "ELC"), 0.11 / 0.81 + 0.01 - 0.02, tolerance = 1e-6)
  off <- price(method = "analytic", levies = FALSE)
  expect_equal(unname(lc$levcost_npv - off$levcost_npv), 0.11 / 0.81 - 0.01,
               tolerance = 1e-6)
  # a part pays every year for its capacity, and for a new one when it is replaced
  cap <- list(newTax("C", process = "STG", tax = data.frame(stg.cap = 1, inp.ncap = 5)))
  own <- price(method = "analytic", extra = cap)
  expect_null(lc$cost_yearly$tax)
  yr <- own$cost_yearly$tax
  expect_equal(yr[1], yr[4])
  expect_equal(yr[2], yr[3])
  expect_gt(yr[1], yr[2])
  skip_if_no_solver()
  expect_equal(price(method = "solve", extra = cap)$cost_yearly$tax,
               own$cost_yearly$tax, tolerance = 1e-5)
})

test_that("a trade pays where it leaves, where it arrives and for its capacity", {
  tr <- newTrade("TR", commodity = "ELC", routes = data.frame(src = "R1", dst = "R2"),
    trade = data.frame(teff = 0.9), invcost = data.frame(invcost = 50), olife = 3,
    cap2act = 8.76)
  repo <- list(
    newTax("A", comm = "ELC", tax = data.frame(region = c("R1", "R2"), inp = c(0.1, 9))),
    newTax("B", comm = "ELC", tax = data.frame(region = c("R1", "R2"), out = c(9, 0.01))),
    newTax("C", process = "TR", tax = data.frame(region = c("R1", "R2"), cap = c(1, 2))),
    newTax("D", classes = "trade", tax = data.frame(ncap = 4)))
  lc <- levcost(tr, repo = repo, horizon = newHorizon(2025:2029), method = "analytic",
                cache = FALSE, verbose = FALSE)
  flow <- 8.76 * 0.1 + 8.76 * 0.9 * 0.01
  expect_equal(lc$cost_yearly$ELC, rep(flow, 5), tolerance = 1e-6)
  expect_equal(lc$cost_yearly$tax, 3 + 8 * c(1, 0, 0, 1, 0), tolerance = 1e-6)
  expect_equal(lc$cost_yearly$total,
               lc$cost_yearly$eac + lc$cost_yearly$tax + lc$cost_yearly$ELC)
})

test_that("a variant of a storage or a trade pays its own levies", {
  vin <- data.frame(vintage = c("a", "b"), start = c(2025, 2027), olife = 10)
  stg <- newStorage("STG", commodity = "ELC", region = "R1", vintage = vin,
                    invcost = data.frame(stg.invcost = 100))
  tr <- newTrade("TR", commodity = "ELC", routes = data.frame(src = "R1", dst = "R2"),
                 invcost = data.frame(invcost = 50), vintage = vin)
  repo <- list(
    newTax("A", process = "STG", vintage = "b", comm = "ELC", tax = data.frame(out = 1)),
    newTax("B", process = "TR", vintage = "b", tax = data.frame(cap = 1)))
  tax <- function(o, k = "tax") vapply(
    levcost(o, repo = repo, cache = FALSE, verbose = FALSE),
    ll_part, numeric(1), k, USE.NAMES = FALSE)
  expect_equal(tax(stg, "ELC"), c(0, 1), tolerance = 1e-6)
  # a rate without a region is due at both ends
  expect_equal(tax(tr), c(0, 2), tolerance = 1e-6)
})

test_that("a rate by timeslice is left out of a storage with a warning", {
  stg <- newStorage("STG", commodity = "ELC", region = "R1",
                    invcost = data.frame(stg.invcost = 100), olife = 10)
  expect_warning(lc <- levcost(
    stg, repo = list(newTax("A", comm = "ELC",
                            tax = data.frame(timeslice = "h1", inp = 1))),
    region = "R1", cache = FALSE, verbose = FALSE), "by timeslice")
  expect_equal(ll_part(lc, "tax"), 0)
})

test_that("a tax on consuming the output is the buyer's", {
  price <- function(...) ll_part(suppressWarnings(levcost(
    ll_tech(), repo = list(newTax("A", comm = "ELC", tax = data.frame(...))),
    price = c(COA = 3), cache = FALSE, verbose = FALSE)), "ELC")
  skip_if_no_solver()
  expect_equal(price(inp = 1), 0)
  expect_equal(price(inp = 1, out = 2), 2, tolerance = 1e-6)
})

test_that("the levies of a solved scenario's processes add up to the model's", {
  skip_if_no_solver()
  rr <- c("R1", "R2")
  mod <- newModel("ls", region = c(rr, "R3"), calendar = en_calendars[["s4"]],
    horizon = newHorizon(2025:2026), discount = 0.05,
    repo = newRepository("r", ll_coa(), newCommodity("CO2", timeframe = "ANNUAL"),
      newCommodity("GHG", timeframe = "ANNUAL", agg = data.frame(comm = "CO2", agg = 2)),
      newCommodity("ELC", timeframe = "SEASON"),
      newSupply("SUP", commodity = "COA", supply = data.frame(cost = 3)),
      ll_tech(region = "R1"),
      ll_tech("EVIN", region = "R1", capacity = data.frame(cap.up = 0.002),
              vintage = data.frame(vintage = c("a", "b"), start = c(2025, 2026),
                                   olife = 10)),
      newTrade("TR", commodity = "ELC", routes = data.frame(src = "R1", dst = "R2"),
               trade = data.frame(teff = 0.9), olife = 10, cap2act = 8.76,
               invcost = data.frame(region = rr, invcost = 1)),
      newDemand("D", commodity = "ELC", region = rr,
                demand = data.frame(region = rr, demand = 0.02)),
      newTax("T1", comm = "GHG", tax = data.frame(region = "R1", bal = 5)),
      newTax("T2", process = c("ECOA", "EVIN"),
             tax = data.frame(year = 2025:2026, act = c(0.001, 0.002), cap = 0.1)),
      newTax("T3", process = "TR", tax = data.frame(cap = 0.2, ncap = 0.3)),
      newTax("T4", comm = "COA", tax = data.frame(inp = 0.1)),
      newSubsidy("S1", process = "EVIN", comm = "ELC", vintage = "a",
                 subsidy = data.frame(out = 0.05))))
  scen <- suppressWarnings(suppressMessages(solve_scenario(
    interpolate_model(mod, name = "ls"), solver = solver_options$glpk,
    solver.dir = withr::local_tempdir(), wait = TRUE)))
  nms <- c("ECOA", "EVIN_VINa", "TR")
  res <- lapply(nms, function(n) levcost(scen, name = n, cache = FALSE, verbose = FALSE))
  expect_true(all(vapply(res, inherits, logical(1), "levcost")))
  part <- function(k) sum(unlist(lapply(res, function(l) l$cost_yearly[[k]])))
  model <- function(v) sum(getData(scen, v, merge = TRUE)$value)
  expect_gt(part("tax"), 0)
  # on GHG, on COA and on ELC, and on the activity and the capacity
  expect_equal(part("tax") + part("GHG") + part("COA") + part("ELC"),
               model("vTaxCost") + model("vSubsCost"), tolerance = 1e-6)
  expect_equal(part("ELC"), model("vSubsCost"), tolerance = 1e-6)
  tr <- res[[3]]
  expect_equal(tr$cost_yearly$total, tr$cost_yearly$eac + tr$cost_yearly$tax)
  expect_equal(sum(tr$cost_breakdown_npv$value), unname(tr$levcost_npv))
  off <- levcost(scen, name = "TR", cache = FALSE, verbose = FALSE, levies = FALSE)
  expect_false("tax" %in% off$cost_breakdown$component)
})

# ---- cost_unit ---------------------------------------------------------------

lu_tech <- function(...) newTechnology("ECOA",
  input = list(comm = "COA", unit = "PJ"), output = list(comm = "ELC", unit = "GWh"),
  ceff = list(comm = "COA", cinp2use = 100), cap2act = 8760,
  invcost = list(invcost = 1500), olife = 10, ...)
lu_units <- list(capacity = "GW", activity = "GWh", currency = "MUSD")
lu_height <- function(p) {
  d <- ggplot2::layer_data(p, 1)
  sum(d$ymax - d$ymin)
}

test_that("cost_unit converts the numbers of a result that declares its units", {
  lc <- ll_cost(lu_tech(units = lu_units))
  v <- unname(lc$levcost_npv)
  p <- ggplot2::autoplot(lc, type = "npv", cost_unit = "USD/MWh")
  expect_equal(lu_height(p), v * 1000, tolerance = 1e-6)
  expect_identical(p$labels$y, "USD/MWh")
  # a currency alone keeps the output unit
  p <- ggplot2::autoplot(lc, type = "npv", cost_unit = "USD")
  expect_equal(lu_height(p), v * 1e6, tolerance = 1e-6)
  expect_match(p$labels$y, "USD / GWh", fixed = TRUE)
  # converting twice changes nothing
  x <- .levcost_in_unit(.levcost_in_unit(lc, "USD/MWh"), "USD/MWh")
  expect_equal(unname(x$levcost_npv), v * 1000)
})

test_that("a cost_unit that does not convert leaves the unit and the numbers", {
  lc <- ll_cost(lu_tech(units = lu_units))
  expect_warning(p <- ggplot2::autoplot(lc, type = "npv", cost_unit = "USD/t"),
                 "cannot convert 'MUSD/GWh' to 'USD/t'")
  expect_equal(lu_height(p), unname(lc$levcost_npv), tolerance = 1e-6)
  expect_match(p$labels$y, "MUSD / GWh", fixed = TRUE)
})

test_that("cost_unit names the unit of a result without a currency", {
  lc <- ll_cost(lu_tech())
  expect_no_warning(p <- ggplot2::autoplot(lc, type = "npv", cost_unit = "USD/MWh"))
  expect_equal(lu_height(p), unname(lc$levcost_npv), tolerance = 1e-6)
  expect_identical(p$labels$y, "USD/MWh")
})

test_that("variants convert with their tables", {
  lc <- ll_cost(newTechnology("ECOA",
    input = list(comm = "COA", unit = "PJ"), output = list(comm = "ELC", unit = "GWh"),
    units = lu_units, ceff = list(comm = "COA", cinp2use = 100), cap2act = 8760,
    invcost = list(invcost = 1500),
    vintage = data.frame(vintage = c("a", "b"), start = c(2025, 2030), olife = 10)))
  x <- .levcost_in_unit(lc, "USD/MWh")
  expect_s3_class(x, "levcost_variants")
  expect_equal(levcost(x, by_variant = "npv")$levcost_npv,
               levcost(lc, by_variant = "npv")$levcost_npv * 1000)
  expect_equal(lu_height(ggplot2::autoplot(lc, cost_unit = "USD/MWh")),
               sum(levcost(x, by_variant = "npv")$levcost_npv), tolerance = 1e-6)
})
