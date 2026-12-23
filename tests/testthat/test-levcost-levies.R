# Taxes and subsidies in levcost(): the levies of `repo` or of the container
# that reach the technology enter its cost as `tax` and `subsidy`.

ll_coa <- function(emis = 0.1) newCommodity("COA", timeframe = "ANNUAL",
  emis = data.frame(comm = "CO2", emis = emis))
ll_tech <- function(name = "ECOA", combustion = 1, region = character(),
                    vintage = data.frame(olife = 10)) {
  newTechnology(name, input = data.frame(comm = "COA", combustion = combustion),
                output = list(comm = "ELC"),
                ceff = data.frame(comm = "COA", cinp2use = 100),
                cap2act = 8.76, invcost = data.frame(invcost = 1),
                vintage = vintage, region = region)
}
ll_cost <- function(x, ...) suppressWarnings(suppressMessages(
  levcost(x, fuel_costs = c(COA = 3), cache = FALSE, verbose = FALSE, ...)))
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
  expect_equal(ll_part(lc, "tax"), 0.05, tolerance = 1e-6)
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
  expect_equal(ll_part(lc, "tax"), 0.1, tolerance = 1e-6)
})

test_that("a removed emission and a subsidy are credits", {
  skip_if_no_solver()
  lc <- ll_cost(ll_tech(combustion = -0.9), repo = list(
    ll_coa(), newTax("TCO2", comm = "CO2", tax = data.frame(bal = 50))))
  expect_equal(ll_part(lc, "tax"), -0.045, tolerance = 1e-6)
  lc <- ll_cost(ll_tech(), repo = list(newSubsidy(
    "S", process = "ECOA", comm = "ELC", subsidy = data.frame(out = 0.01))))
  expect_equal(ll_part(lc, "subsidy"), -0.01, tolerance = 1e-6)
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
  expect_equal(ll_part(price(name = "ECOA", region = "R1"), "tax"), 0.05,
               tolerance = 1e-6)
  expect_equal(ll_part(price(name = "ECOA", region = "R2"), "tax"), 0.1,
               tolerance = 1e-6)
  for (run in c("single", "sequential")) {
    v <- price(name = "EVIN", run = run)
    expect_equal(vapply(v, ll_part, numeric(1), "tax", USE.NAMES = FALSE),
                 c(0.06, 0.05), tolerance = 1e-6, info = run)
  }
})

test_that("a storage says which levies its cost leaves out", {
  expect_warning(
    levcost(ll_model(), name = "STG", fuel_costs = c(ELC = 0.05), cache = FALSE,
            verbose = FALSE), "leaves out T3")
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
