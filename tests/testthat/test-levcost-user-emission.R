# User costs (newCosts()) and the price of an emission in levcost().

ue_coa <- function() newCommodity("COA", timeframe = "ANNUAL",
                                  emis = data.frame(comm = "CO2", emis = 0.1))
# 0.01 of coal per unit of output, 0.001 of CO2
ue_tech <- function(name = "ECOA", vintage = data.frame(olife = 10), ...)
  newTechnology(name, input = data.frame(comm = "COA", combustion = 1),
                output = list(comm = "ELC"),
                ceff = data.frame(comm = "COA", cinp2use = 100), cap2act = 8.76,
                invcost = data.frame(invcost = 1), vintage = vintage, ...)
ue_cost <- function(x, ...) .quiet(suppressWarnings(
  levcost(x, price = c(COA = 3), cache = FALSE, verbose = FALSE, ...)))
ue_part <- function(lc, k) {
  d <- lc$cost_breakdown_npv
  v <- d$value[d$component == k]
  if (length(v)) v else 0
}

test_that("the price of an emission costs what a tax of the same rate does", {
  skip_if_no_solver()
  base <- ue_cost(ue_tech())
  tax <- ue_cost(ue_tech(), repo = list(ue_coa(), newTax(
    "T", comm = "CO2", tax = data.frame(bal = 50))))
  lc <- ue_cost(ue_tech(), repo = list(ue_coa()), tax = c(CO2 = 50))
  expect_equal(ue_part(lc, "CO2"), 0.05, tolerance = 1e-6)
  expect_equal(lc$levcost_npv, tax$levcost_npv, tolerance = 1e-6)
  expect_equal(sum(lc$cost_breakdown_npv$value), unname(lc$levcost_npv),
               tolerance = 1e-6)
  expect_equal(unname(lc$levcost_npv - base$levcost_npv), 0.05, tolerance = 1e-6)
  # on top of a tax, which `levies = FALSE` alone removes
  both <- list(ue_coa(), newTax("T", comm = "CO2", tax = data.frame(bal = 20)))
  lc <- ue_cost(ue_tech(), repo = both, tax = c(CO2 = 50))
  expect_equal(ue_part(lc, "CO2"), 0.02 + 0.05, tolerance = 1e-6)
  lc <- ue_cost(ue_tech(), repo = both, tax = c(CO2 = 50), levies = FALSE)
  expect_equal(ue_part(lc, "CO2"), 0.05, tolerance = 1e-6)
  # through an aggregate
  lc <- ue_cost(ue_tech(), tax = c(GHG = 50), repo = list(
    ue_coa(), newCommodity("GHG", agg = data.frame(comm = "CO2", agg = 2))))
  expect_equal(ue_part(lc, "GHG"), 0.1, tolerance = 1e-6)
})

test_that("a price that data is missing for is refused, not taken as zero", {
  expect_error(ue_cost(ue_tech(), tax = c(CO2 = 50)), "burns COA")
  expect_error(ue_cost(ue_tech(), repo = list(ue_coa()), tax = c(CO = 50)),
               "CO in `tax` is not a commodity")
  expect_error(ue_cost(ue_tech(), repo = list(ue_coa()), tax = 50),
               "rate per commodity")
})

test_that("a user cost is a component of the cost", {
  skip_if_no_solver()
  base <- ue_cost(ue_tech())
  uc <- function(...) list(newCosts("UC", ...))
  lc <- ue_cost(ue_tech(), repo = uc(variable = "vTechOut", mult = 0.02))
  expect_equal(ue_part(lc, "user"), 0.02, tolerance = 1e-6)
  expect_equal(unname(lc$levcost_npv - base$levcost_npv), 0.02, tolerance = 1e-6)
  # `levies = FALSE` keeps it
  lc <- ue_cost(ue_tech(), repo = uc(variable = "vTechOut", mult = 0.02), levies = FALSE)
  expect_equal(ue_part(lc, "user"), 0.02, tolerance = 1e-6)
  # by process and region, with rates between years interpolated
  lc <- ue_cost(ue_tech(), region = "R1", horizon = newHorizon(2025:2034), repo = uc(
    variable = "vTechAct", mult = data.frame(
      tech = c("ECOA", "ECOA", "ECOA", "EGAS"), region = c("R1", "R1", "R2", "R1"),
      year = c(2020, 2030, 2030, 2030), value = c(0, 0.1, 9, 9))))
  expect_equal(lc$cost_yearly$user, c(5:10, rep(10, 4)) / 100, tolerance = 1e-6)
  # on another process, or for a subset that is not here
  lc <- ue_cost(ue_tech(), repo = uc(variable = "vTechAct", mult = 1,
                                     subset = list(tech = "EGAS")))
  expect_equal(ue_part(lc, "user"), 0)
  # on nothing that names a process
  expect_output(suppressMessages(levcost(
    ue_tech(), repo = uc(variable = "vOutTot", mult = 1), price = c(COA = 3),
    cache = FALSE)), "names no process")
})

test_that("a user cost reaches the variants of its base", {
  skip_if_no_solver()
  tech <- ue_tech(vintage = data.frame(vintage = c("a", "b"), olife = 10))
  uc <- newCosts("UC", variable = "vTechOut", mult = data.frame(
    tech = c("ECOA", "ECOA_VINb"), value = c(0.02, 0.01)))
  one <- newCosts("UC", variable = "vTechOut", mult = 0.02,
                  subset = list(tech = "ECOA_VINb"))
  all <- newCosts("UC", variable = "vTechOut", mult = 0.02, subset = list(tech = "ECOA"))
  user <- function(x, ...) vapply(ue_cost(tech, repo = list(x), ...), ue_part, 0, "user")
  expect_equal(unname(user(one)), c(0, 0.02), tolerance = 1e-6)
  expect_equal(unname(user(all)), c(0.02, 0.02), tolerance = 1e-6)
  expect_equal(unname(user(one, run = "sequential")), c(0, 0.02), tolerance = 1e-6)
})

test_that("a storage and a trade pay for their emissions, a storage its user costs", {
  stg <- newStorage("STG", commodity = "ELC", storage = list(comm = "ELC"),
    duration = 1, vintage = data.frame(olife = 10L),
    invcost = data.frame(stg.invcost = 100), aux = data.frame(acomm = "CO2"),
    aeff = data.frame(acomm = "CO2", cout2aout = 0.002))
  f <- function(x, ...) .quiet(levcost(x, cache = FALSE, verbose = FALSE,
                                       discount = 0.05, ...))
  a <- f(stg)
  b <- f(stg, tax = c(CO2 = 50))
  expect_equal(ue_part(b, "CO2"), 0.1, tolerance = 1e-9)
  expect_equal(unname(b$levcost_npv - a$levcost_npv), 0.1, tolerance = 1e-9)
  expect_error(f(stg, tax = c(CH4 = 50)), "not a commodity")
  g <- f(stg, tax = c(GHG = 50), repo = list(
    newCommodity("GHG", agg = data.frame(comm = "CO2", agg = 2))))
  expect_equal(ue_part(g, "GHG"), 0.2, tolerance = 1e-9)
  u <- f(stg, repo = list(
    newCosts("U1", variable = "vStorageOut", mult = 0.03),
    newCosts("U2", variable = "vStorageStgCap", mult = 2, subset = list(stg = "STG")),
    newCosts("U3", variable = "vStorageOut", mult = 9, subset = list(stg = "OTHER"))))
  expect_equal(ue_part(u, "user"), 0.03 + 2 / 365, tolerance = 1e-9)

  line <- newTrade("TR", commodity = "ELC", routes = data.frame(src = "R1", dst = "R2"),
    trade = data.frame(teff = 0.8), cap2act = 1, vintage = data.frame(olife = 5L),
    invcost = data.frame(region = "R1", invcost = 1),
    aux = data.frame(acomm = "CO2"), aeff = data.frame(acomm = "CO2", csrc2aout = 0.002))
  expect_equal(ue_part(f(line, tax = c(CO2 = 50)), "CO2"), 0.1 / 0.8,
               tolerance = 1e-9)
})

ue_model <- function(...) {
  rr <- c("R1", "R2")
  newModel("ue", region = rr, calendar = en_calendars[["s4"]],
    horizon = newHorizon(2025:2026), discount = 0.05,
    repo = newRepository("r", ue_coa(), newCommodity("CO2", timeframe = "ANNUAL"),
      newCommodity("ELC", timeframe = "SEASON"),
      newSupply("SUP", commodity = "COA", supply = data.frame(cost = 3)),
      ue_tech(region = "R1"),
      ue_tech("EVIN", region = "R1",
              capacity = data.frame(vintage = "a", cap.fx = 0.002),
              vintage = data.frame(vintage = c("a", "b"), start = c(2025, 2026),
                                   olife = 10)),
      newTechnology("EWIN", output = list(comm = "ELC"), region = "R1", cap2act = 8.76,
                    capacity = data.frame(cap.fx = 0.001), olife = 10,
                    invcost = data.frame(invcost = 2)),
      newTrade("TR", commodity = "ELC", routes = data.frame(src = "R1", dst = "R2"),
               trade = data.frame(teff = 0.9), olife = 10, cap2act = 8.76,
               invcost = data.frame(region = rr, invcost = 1),
               aux = data.frame(acomm = "CO2"),
               aeff = data.frame(acomm = "CO2", csrc2aout = 0.002)),
      newDemand("D", commodity = "ELC", region = rr,
                demand = data.frame(region = rr, demand = 0.02)), ...))
}

test_that("a solved scenario gives both for each process", {
  skip_if_no_solver()
  mod <- ue_model(newTax("T", comm = "CO2", tax = data.frame(bal = 50)),
    newCosts("U1", variable = "vTechOut", mult = 0.02),
    newCosts("U2", variable = "vTechNewCap", mult = data.frame(
      tech = c("ECOA", "EVIN_VINa"), value = c(3, 4))))
  scen <- .quiet(suppressWarnings(solve_scenario(
    interpolate_model(mod, name = "ue"), solver = solver_options$glpk,
    solver.dir = withr::local_tempdir(), wait = TRUE)))
  f <- function(n, ...) .quiet(levcost(scen, name = n, cache = FALSE, verbose = FALSE, ...))
  nms <- c("ECOA", "EVIN_VINa", "EVIN_VINb", "EWIN", "TR")
  res <- Filter(Negate(is.null), lapply(nms, f, levies = FALSE, tax = c(CO2 = 50)))
  expect_gte(length(res), 4)
  part <- function(k) sum(unlist(lapply(res, function(l) l$cost_yearly[[k]])))
  total <- function(v) sum(getData(scen, v, merge = TRUE)$value)
  expect_equal(part("CO2"), total("vTaxCost"), tolerance = 1e-6)
  expect_equal(part("user"), total("vUserCosts"), tolerance = 1e-6)
  expect_false("tax" %in% names(res[[1]]$cost_yearly))
  l <- f("ECOA", tax = c(CO2 = 50))
  # the rate and the model's tax of the same rate, in one component
  expect_equal(l$cost_yearly$CO2, 2 * res[[1]]$cost_yearly$CO2, tolerance = 1e-9)
  expect_equal(sum(l$cost_breakdown_npv$value), unname(l$levcost_npv))
  expect_null(f("EWIN", tax = c(CO2 = 50))$cost_yearly$CO2)
  expect_error(f("ECOA", tax = c(XX = 50)), "not a commodity")
})

test_that("a model prices every process with both", {
  skip_if_no_solver()
  mod <- ue_model(newCosts("U1", variable = "vTechOut", mult = 0.02),
                  newCosts("U2", variable = "vOutTot", mult = 0.02))
  r <- .quiet(suppressWarnings(levcost(mod, tax = c(CO2 = 50), cache = FALSE)))
  expect_setequal(names(r), c("ECOA", "EVIN", "EWIN", "TR"))
  expect_equal(ue_part(r$ECOA, "CO2"), 0.05, tolerance = 1e-6)
  expect_output(print(r), "EVIN_VINa: 0")
  expect_equal(ue_part(r$EWIN, "CO2"), 0)
  expect_equal(ue_part(r$TR, "CO2"), 0.1 / 0.9, tolerance = 1e-6)
  expect_equal(ue_part(r$EWIN, "user"), 0.02, tolerance = 1e-6)
  expect_output(suppressMessages(levcost(mod, name = "EWIN", cache = FALSE)),
                "'U2' is on vOutTot")
})

test_that("a technology that takes an emission in earns its price", {
  skip_if_no_solver()
  cost <- function(x, ...) .quiet(suppressWarnings(
    levcost(x, cache = FALSE, verbose = FALSE, ...)))
  # 70 of CO2 per unit of activity, as an auxiliary input
  aux <- newTechnology("FT", input = list(comm = "H2"), output = list(comm = "SYN"),
    aux = data.frame(acomm = "CO2"), aeff = data.frame(acomm = "CO2", act2ainp = 70),
    ceff = data.frame(comm = "H2", cinp2use = 0.7), cap2act = 1,
    invcost = data.frame(invcost = 1), vintage = data.frame(olife = 10))
  lc <- cost(aux, price = c(H2 = 20), tax = c(CO2 = 0.05))
  expect_equal(ue_part(lc, "CO2"), -3.5, tolerance = 1e-6)
  # bought and credited: the two do not cancel
  lc <- cost(aux, price = c(H2 = 20, CO2 = 0.08), tax = c(CO2 = 0.05))
  base <- cost(aux, price = c(H2 = 20))
  expect_equal(unname(lc$levcost_npv - base$levcost_npv), 70 * (0.08 - 0.05),
               tolerance = 1e-6)
  # 2 of CO2 per unit of output, as the main input
  main <- newTechnology("DAC2X", input = list(comm = "CO2"), output = list(comm = "X"),
    ceff = data.frame(comm = "CO2", cinp2use = 0.5), cap2act = 1,
    invcost = data.frame(invcost = 1), vintage = data.frame(olife = 10))
  lc <- cost(main, price = c(CO2 = 0), tax = c(CO2 = 1))
  expect_equal(ue_part(lc, "CO2"), -2, tolerance = 1e-6)
})

test_that("a subsidy rate pays for what the process makes", {
  skip_if_no_solver()
  base <- ue_cost(ue_tech())
  lc <- ue_cost(ue_tech(), subsidy = c(ELC = 0.02))
  expect_equal(ue_part(lc, "ELC"), -0.02, tolerance = 1e-6)
  expect_equal(unname(lc$levcost_npv - base$levcost_npv), -0.02, tolerance = 1e-6)
  # as a subsidy object on the output does
  obj <- ue_cost(ue_tech(), repo = list(newCommodity("ELC"), newSubsidy(
    "S", comm = "ELC", subsidy = data.frame(out = 0.02))))
  expect_equal(lc$levcost_npv, obj$levcost_npv, tolerance = 1e-6)
  # it stays when the levies of `repo` are left out
  lc <- ue_cost(ue_tech(), subsidy = c(ELC = 0.02), levies = FALSE)
  expect_equal(ue_part(lc, "ELC"), -0.02, tolerance = 1e-6)
  expect_error(ue_cost(ue_tech(), subsidy = c(HEA = 1)), "not made by")
  expect_error(ue_cost(ue_tech(), subsidy = 1), "rate per commodity")
})

test_that("`emis_costs` is taken as `tax`, with a message", {
  skip_if_no_solver()
  f <- function(...) suppressWarnings(levcost(
    ue_tech(), price = c(COA = 3), repo = list(ue_coa()), cache = FALSE,
    verbose = FALSE, ...))
  expect_message(old <- f(emis_costs = c(CO2 = 50)), "is now `tax`")
  new <- .quiet(f(tax = c(CO2 = 50)))
  expect_equal(old$levcost_npv, new$levcost_npv)
  expect_error(f(tax = c(CO2 = 50), emis_costs = c(CO2 = 50)), "give `tax` alone")
})
