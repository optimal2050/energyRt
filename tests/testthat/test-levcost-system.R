# levcost(<scenario>) without a process: the cost of the system by component, in
# total and per unit of the commodities it delivers.

sys_scen <- local({
  scen <- NULL
  function() {
    if (!is.null(scen)) return(scen)
    rr <- c("R1", "R2")
    mod <- newModel("ls", region = rr, calendar = en_calendars[["s4"]],
      horizon = newHorizon(2025:2026), discount = 0.05,
      repo = newRepository("r",
        newCommodity("COA", timeframe = "ANNUAL", unit = "PJ",
                     emis = data.frame(comm = "CO2", emis = 0.1)),
        newCommodity("CO2", timeframe = "ANNUAL", unit = "kt"),
        newCommodity("GHG", timeframe = "ANNUAL", unit = "kt",
                     agg = data.frame(comm = "CO2", agg = 2)),
        newCommodity("ELC", timeframe = "SEASON", unit = "GWh"),
        newCommodity("HEA", timeframe = "SEASON", unit = "PJ"),
        newSupply("SUP", commodity = "COA", supply = data.frame(cost = 3)),
        newTechnology("ECHP", region = "R1",
          input = data.frame(comm = "COA", combustion = 1),
          output = data.frame(comm = c("ELC", "HEA"), group = "o"),
          group = data.frame(group = "o"),
          ceff = data.frame(comm = c("COA", "ELC", "HEA"),
                            cinp2use = c(0.8, NA, NA), use2cact = c(NA, 277.8, 1)),
          invcost = list(invcost = 10), fixom = list(fixom = 1), olife = 10,
          cap2act = 1),
        newTechnology("EPUMP", input = data.frame(comm = "ELC"),
          output = data.frame(comm = "HEA"),
          ceff = data.frame(comm = "ELC", cinp2use = 3 / 277.8),
          invcost = list(invcost = 5), olife = 10, cap2act = 1),
        # stands idle and costs its upkeep
        newTechnology("EIDLE", region = "R1",
          input = data.frame(comm = "COA", combustion = 1),
          output = data.frame(comm = "ELC"),
          ceff = data.frame(comm = "COA", cinp2use = 0.2),
          capacity = data.frame(stock = 1), varom = list(varom = 100),
          fixom = list(fixom = 2), olife = 10, cap2act = 1),
        newTrade("TR", commodity = "ELC",
          routes = data.frame(src = "R1", dst = "R2"),
          trade = data.frame(teff = 0.9), olife = 10, cap2act = 8.76,
          invcost = data.frame(region = rr, invcost = 1)),
        newDemand("DE", commodity = "ELC", region = rr,
                  demand = data.frame(region = rr, demand = 2)),
        newDemand("DH", commodity = "HEA", region = rr,
                  demand = data.frame(region = rr, demand = 0.01)),
        newExport("XE", commodity = "ELC", region = "R1",
                  export = data.frame(price = 0.001, exp.fx = 1)),
        newTax("T1", comm = "GHG", tax = data.frame(region = "R1", bal = 5)),
        newTax("T2", process = "ECHP", tax = data.frame(act = 0.01, cap = 0.1)),
        newTax("T3", comm = "COA", tax = data.frame(inp = 0.1)),
        newCosts("UC", variable = "vTechOut", mult = 0.002)))
    s <- suppressWarnings(suppressMessages(solve_scenario(
      interpolate_model(mod, name = "ls"), solver = solver_options$glpk,
      solver.dir = tempfile("ls"), wait = TRUE)))
    scen <<- s
    s
  }
})
sys_cost <- function(...) .quiet(levcost(sys_scen(), ..., cache = FALSE))
sys_var <- function(v, ...) {
  d <- as.data.frame(getData(sys_scen(), v, merge = TRUE))
  if (nrow(d)) as.numeric(tapply(d$value, d$year, sum)) else 0
}
sys_final <- function(cm) vapply(2025:2026, function(y) {
  b <- commodity_balance(sys_scen(), cm, by = "year", year = y, detail = "process")
  -sum(b$value[b$name %in% c("vDemInp", "vExportRow")])
}, numeric(1))

test_that("the components add up to the total cost and to the objective", {
  skip_if_no_solver()
  t <- sys_cost()
  expect_s3_class(t, "levcost_system")
  expect_equal(t$levcost$levcost, sys_var("vTotalCost"), tolerance = 1e-6)
  obj <- getData(sys_scen(), "vObjective", merge = TRUE)$value
  expect_equal(unname(t$levcost_npv), obj, tolerance = 1e-6)
  expect_equal(sum(t$cost_breakdown_npv$value), obj, tolerance = 1e-6)
  # the taxes on GHG and on COA by commodity, the one on a process as `tax`
  expect_equal(t$cost_breakdown_npv$component,
               c("eac", "fixom", "input", "export", "COA", "GHG", "tax", "user"))
  expect_equal(sum(t$by_process$value), sum(sys_var("vTotalCost")), tolerance = 1e-6)
  # every tax and user cost has found its process
  lev <- t$by_process[t$by_process$component %in% c("COA", "GHG", "tax", "user"), ]
  expect_false(anyNA(lev$process))
  expect_output(print(t), "total cost of the system")
})

test_that("the total is given by region", {
  skip_if_no_solver()
  r <- sys_cost(by_region = TRUE)
  expect_named(r, c("R1", "R2"))
  d <- as.data.frame(getData(sys_scen(), "vTotalCost", merge = TRUE))
  expect_equal(r$R2$levcost$levcost, d$value[d$region == "R2"], tolerance = 1e-6)
  expect_equal(unname(r$R1$levcost_npv + r$R2$levcost_npv),
               unname(sys_cost()$levcost_npv), tolerance = 1e-6)
  expect_error(sys_cost(comm = "ELC", by_region = TRUE), "scope")
})

test_that("average costs of supply add up to the cost of the system", {
  skip_if_no_solver()
  e <- sys_cost(comm = "ELC")
  h <- sys_cost(comm = "HEA")
  expect_null(e$unallocated)
  got <- e$levcost$levcost * sys_final("ELC") + h$levcost$levcost * sys_final("HEA")
  # the export revenue is a component of the total, not of the average cost
  expect_equal(got, sys_var("vTotalCost") - sys_var("vExportRowCost"),
               tolerance = 1e-6)
  expect_equal(sum(e$cost_breakdown_npv$value), unname(e$levcost_npv))
  # a fuel costs what its supply costs
  expect_equal(sys_cost(comm = "COA")$levcost$levcost, c(3, 3), tolerance = 1e-6)
  # an idle plant is a cost of the commodity it would make
  expect_true("EIDLE" %in% e$by_process$process)
})

test_that("a set of commodities is one product", {
  skip_if_no_solver()
  s <- sys_cost(comm = c("ELC", "HEA"))
  out <- sys_final("ELC") + sys_final("HEA") * convert(1, "PJ", "GWh")
  expect_equal(s$cost_yearly$output, out, tolerance = 1e-6)
  expect_equal(s$levcost$levcost * out,
               sys_var("vTotalCost") - sys_var("vExportRowCost"), tolerance = 1e-6)
  expect_identical(s$units$activity, "GWh")
  one <- sys_cost(comm = list("ELC", "HEA"))
  expect_named(one, c("ELC", "HEA"))
  expect_equal(one$ELC$levcost_npv, sys_cost(comm = "ELC")$levcost_npv)
  expect_error(sys_cost(comm = c("ELC", "CO2")), "different kinds")
  expect_error(sys_cost(comm = "XXX"), "not a commodity")
})

test_that("the products of one process are added in the unit of the first", {
  skip_if_no_solver()
  a <- sys_cost(name = "ECHP", comm = c("ELC", "HEA"))
  d <- as.data.frame(getData(sys_scen(), "vTechOut", process = "ECHP", merge = TRUE))
  f <- ifelse(d$comm == "HEA", convert(1, "PJ", "GWh"), 1)
  expect_equal(a$cost_yearly$output, as.numeric(tapply(d$value * f, d$year, sum)),
               tolerance = 1e-6)
  expect_identical(a$units$activity, "GWh")
  expect_identical(unique(a$levcost$comm), "ELC+HEA")
  expect_true("user" %in% a$cost_breakdown_npv$component)
  expect_null(sys_cost(name = "ECHP", comm = "COA"))
})

test_that("scope = \"system\" divides the whole cost by the same amount", {
  skip_if_no_solver()
  a <- sys_cost(comm = "ELC")
  b <- sys_cost(comm = "ELC", scope = "system")
  expect_equal(b$cost_yearly$output, a$cost_yearly$output)
  expect_equal(b$levcost$levcost * b$cost_yearly$output, sys_var("vTotalCost"),
               tolerance = 1e-6)
})

test_that("levies = FALSE leaves taxes out, and a chart is drawn", {
  skip_if_no_solver()
  expect_false("tax" %in% sys_cost(levies = FALSE)$cost_breakdown$component)
  p <- ggplot2::autoplot(sys_cost(comm = "ELC"))
  expect_s3_class(p, "ggplot")
  expect_s3_class(ggplot2::autoplot(sys_cost(), type = "npv"), "ggplot")
})

test_that("a list of objects is priced one by one", {
  skip_if_no_solver()
  s <- sys_scen()
  l <- .quiet(levcost(list(A = s, B = s), comm = "ELC", cache = FALSE))
  expect_s3_class(l, "levcost_list")
  expect_named(l, c("A", "B"))
  expect_equal(l$A$levcost_npv, sys_cost(comm = "ELC")$levcost_npv)
  expect_s3_class(ggplot2::autoplot(l), "ggplot")
  te <- newTechnology("A1", input = list(comm = "G"), output = list(comm = "E"),
                      invcost = list(invcost = 1), olife = 10)
  expect_named(levcost(list(te, te), cache = FALSE, verbose = FALSE), c("A1", "A1.1"))
  expect_error(levcost(list(1)), "a list holds")
})

test_that("the cost tables of a report add up to the total cost", {
  skip_if_no_solver()
  v <- .system_cost_vars(sys_scen())
  expect_false(any(c("vTechInv", "vTradeInv", "vUserCosts") %in% v))
  got <- sum(vapply(v, function(k) sum(sys_var(k)), numeric(1)))
  expect_equal(got, sum(sys_var("vTotalCost")), tolerance = 1e-6)
  cmp <- .quiet(compare_scenarios(list(A = sys_scen(), B = sys_scen())))
  p <- ggplot2::autoplot(cmp, type = "cost")
  expect_equal(sum(p$data$value[p$data$scenario == "A"]),
               sum(sys_var("vTotalCost")), tolerance = 1e-6)
  expect_true(all(c("COA", "GHG") %in% p$data$component))
})

test_that("getCosts() gives the costs of a scenario by component", {
  skip_if_no_solver()
  s <- sys_scen()
  d <- getCosts(s)
  expect_named(d, c("scenario", "year", "component", "value"))
  expect_equal(as.numeric(tapply(d$value, d$year, sum)), sys_var("vTotalCost"),
               tolerance = 1e-6)
  expect_equal(unique(d$component),
               c("eac", "fixom", "input", "export", "COA", "GHG", "tax", "user"))
  obj <- getData(s, "vObjective", merge = TRUE)$value
  expect_equal(sum(getCosts(s, by = "component", discount = TRUE)$value), obj,
               tolerance = 1e-6)
  all <- getCosts(s, by = NULL)
  expect_true(all(c("region", "process", "comm") %in% names(all)))
  expect_equal(sum(all$value), sum(d$value), tolerance = 1e-9)
  expect_false("GHG" %in% getCosts(s, levies = FALSE)$component)
  two <- getCosts(list(A = s, B = s), by = "component")
  expect_setequal(two$scenario, c("A", "B"))
  expect_error(getCosts(s, by = "tech"), "`by` takes")
  expect_error(getCosts(1), "a scenario")
})

test_that("a solved process pays what the scenario paid for its fuel", {
  skip_if_no_solver()
  plant <- function(name, fuel) {
    newTechnology(name, input = data.frame(comm = fuel),
      output = data.frame(comm = "ELC"),
      ceff = data.frame(comm = fuel, cinp2use = 0.5),
      invcost = list(invcost = 1), olife = 10, cap2act = 1)
  }
  tier <- function(name, cost, up) {
    newSupply(name, commodity = "BIO",
              supply = data.frame(cost = cost, ava.up = up))
  }
  mod <- newModel("lp", region = "R1", calendar = en_calendars[["s4"]],
    horizon = newHorizon(2025:2026), discount = 0.05,
    repo = newRepository("r",
      newCommodity("GAS", timeframe = "ANNUAL"),
      newCommodity("BIO", timeframe = "ANNUAL"),
      newCommodity("ELC", timeframe = "SEASON"),
      newCommodity("HEA", timeframe = "SEASON"),
      newImport("IG", commodity = "GAS", import = data.frame(price = 9)),
      tier("SB1", 3, 6), tier("SB2", 5, 100),
      plant("EGAS", "GAS"),
      plant("EBIO", "BIO") |>
        update(capacity = data.frame(stock = 1.25)),
      newTechnology("EPUMP", input = data.frame(comm = "ELC"),
        output = data.frame(comm = "HEA"),
        ceff = data.frame(comm = "ELC", cinp2use = 3),
        invcost = list(invcost = 1), olife = 10, cap2act = 1),
      newConstraint("GSHARE", eq = ">=",
        for.each = list(year = 2025:2026),
        variable = list(variable = "vTechOut", for.sum = list(tech = "EGAS")),
        rhs = 4),
      newDemand("DE", commodity = "ELC", demand = data.frame(demand = 2)),
      newDemand("DH", commodity = "HEA", demand = data.frame(demand = 0.3))))
  scen <- suppressWarnings(suppressMessages(solve_scenario(
    interpolate_model(mod, name = "lp"), solver = solver_options$glpk,
    solver.dir = tempfile("lp"), wait = TRUE)))
  fuel <- function(p) {
    .quiet(levcost(scen, name = p, cache = FALSE))$cost_yearly$fuel
  }
  spent <- function(v) {
    d <- as.data.frame(getData(scen, v, merge = TRUE))
    as.numeric(tapply(d$value, d$year, sum))
  }
  # an imported fuel, and one supplied in tiers of different cost
  expect_gt(min(spent("vImportRowCost")), 0)
  expect_equal(fuel("EGAS"), spent("vImportRowCost"), tolerance = 1e-6)
  tiers <- as.data.frame(getData(scen, "vSupCost", merge = TRUE))
  expect_setequal(tiers$process[tiers$value > 0], c("SB1", "SB2"))
  expect_equal(fuel("EBIO"), spent("vSupCost"), tolerance = 1e-6)
  # electricity made in the model has no price
  expect_equal(fuel("EPUMP"), c(0, 0))
})
