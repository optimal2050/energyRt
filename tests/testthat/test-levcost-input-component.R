# =========================================================================== #
# `input` is what a process pays for what it CONSUMES, and it is reported
# whenever the process consumes anything -- at zero when nothing prices the
# commodity.
#
# A free input is a price, not a missing number. `cost = 0` equals `pSupCost`'s
# default, so the row is pruned before the maps are built and no `vSupCost`
# cell remains to read back; the analytic engine drops an all-zero component
# through `.la_nz()` for the same reason. Both engines therefore left the
# component out, and `levcost()` on a bare technology read as a complete cost.
#
# The component was named `supply` until 2026-11-18. A process's inputs are
# not necessarily fuels, and the engine cannot tell.
# =========================================================================== #

lci_tech <- function() newTechnology(
  "PP", input = list(comm = "GAS"), output = list(comm = "ELC"),
  ceff = data.frame(comm = c("GAS", "ELC"), cinp2use = c(0.55, NA),
                    cact2cout = c(NA, 1)),
  invcost = data.frame(invcost = 800),
  fixom = data.frame(fixom = 20),
  af = data.frame(af.up = 0.85),
  vintage = data.frame(olife = 25L), cap2act = 1)

lci_npv <- function(x) {
  d <- as.data.frame(x$cost_breakdown_npv)
  stats::setNames(d$value, d$component)
}

test_that("levcost: a free input is reported at zero, not omitted", {
  skip_if_no_solver()
  tech <- lci_tech()
  for (m in c("solve", "analytic")) {
    x <- suppressMessages(suppressWarnings(
      levcost(tech, method = m, discount = 0.06, base_year = 2025,
              verbose = FALSE)))
    cmp <- lci_npv(x)
    expect_true("input" %in% names(cmp), info = m)
    expect_equal(unname(cmp[["input"]]), 0, info = m)
    expect_true("input" %in% names(x$cost_yearly), info = m)
    # the capital term is unaffected: the zero is an addition, not a rescale
    expect_gt(unname(cmp[["eac"]]), 0)
  }
})

test_that("levcost: a priced input lands in the same component", {
  skip_if_no_solver()
  x <- suppressMessages(suppressWarnings(
    levcost(lci_tech(), method = "solve", price = c(GAS = 15),
            discount = 0.06, base_year = 2025, verbose = FALSE)))
  cmp <- lci_npv(x)
  expect_gt(unname(cmp[["input"]]), 0)
  # the old name is gone from every table the result carries
  expect_false("supply" %in% names(cmp))
  expect_false("supply" %in% names(x$cost_yearly))
  expect_false("supply" %in% as.character(x$cost_breakdown$component))
})

# A process whose first vintage opens after a base year: the mini-model has
# nothing to build in the pinned year (the capacity pin has no term), and the
# years before the vintage carry no output to divide a cost by. Both stopped
# the pricing; neither is an error.
test_that("levcost: a process opening after the base year is priced", {
  skip_if_no_solver()
  skip_if_not_installed("geoscales")
  kit <- topia$modules$electricity
  mod <- newModel("lc_late", data = kit$repo,
                  calendar = topia$modules$calendars$d365_h24_1dps,
                  region = kit$regions,
                  horizon = topia$modules$horizons$BY2025_50_by10,
                  discount = 0.05)
  mod <- setGeoscale(mod, kit$geoscale)
  for (nm in c("ENUC", "EBIO")) {
    lc <- suppressWarnings(suppressMessages(
      levcost(mod, name = nm, verbose = FALSE)))
    expect_s3_class(lc, "levcost")
    expect_gt(as.numeric(lc$levcost_npv), 0)
    expect_true("eac" %in% lc$cost_breakdown_npv$component)
  }
})

# A store states its units in `@units`, not on its output row.
test_that("levcost: a storage result carries the units the store declares", {
  skip_if_no_solver()
  skip_if_not_installed("geoscales")
  kit <- topia$modules$electricity
  mod <- newModel("lc_units", data = kit$repo,
                  calendar = topia$modules$calendars$d365_h24_1dps,
                  region = kit$regions,
                  horizon = topia$modules$horizons$BY2025_50_by10,
                  discount = 0.05)
  mod <- setGeoscale(mod, kit$geoscale)
  lc <- suppressWarnings(suppressMessages(
    levcost(mod, name = "STG_H2", autocomplete = TRUE, verbose = FALSE)))
  expect_identical(lc$units$unit, "GWh")
  expect_identical(lc$units$costs, "MUSD")
})

# ---- prices of inputs -----------------------------------------------------

# Gas is only bought, electricity is made here and imported at a penalty price.
lp_repo <- function(...) {
  h <- 2025:2026
  plant <- function(name, inp, out, ...) newTechnology(
    name, input = data.frame(comm = inp), output = data.frame(comm = out),
    ceff = data.frame(comm = inp, cinp2use = 0.5), invcost = list(invcost = 10),
    olife = 10, cap2act = 1, ...)
  add(newRepository("lp",
    newCommodity("GAS", timeframe = "ANNUAL"),
    newCommodity("ELC", timeframe = "ANNUAL"),
    newCommodity("H2", timeframe = "ANNUAL"),
    newImport("IMP_GAS", commodity = "GAS",
              import = data.frame(year = h, price = c(8, 10))),
    newImport("DUMMY", commodity = "GAS", import = data.frame(price = 1000)),
    newImport("VOLL", commodity = "ELC", import = data.frame(price = 500)),
    plant("EGAS", "GAS", "ELC"), plant("ELYZ", "ELC", "H2"),
    newStorage("BAT", commodity = "ELC", olife = 10, cap2act = 1,
               seff = data.frame(inp.eff = 1, out.eff = 0.8),
               invcost = data.frame(stg.invcost = 10)),
    newTrade("PIPE", commodity = "GAS",
             routes = data.frame(src = "R1", dst = "R2"),
             trade = data.frame(teff = 0.5), olife = 10, cap2act = 1,
             invcost = data.frame(region = c("R1", "R2"), invcost = 1))), ...)
}
lp_cost <- function(name, ..., repo = lp_repo(), verbose = FALSE) {
  x <- suppressWarnings(suppressMessages(levcost(
    repo, name = name, horizon = newHorizon(2025:2034), method = "analytic",
    cache = FALSE, verbose = verbose, ...)))
  if (is.null(x)) return(NULL)
  d <- x$cost_breakdown_npv
  sum(d$value[d$component == "input"])
}

test_that("an input that is only bought costs what its cheapest source does", {
  expect_equal(lp_cost("EGAS"), 9 / 0.5, tolerance = 1e-8)
  # half of what a line sends arrives
  expect_equal(lp_cost("PIPE"), 9 / 0.5, tolerance = 1e-8)
  sup <- function(cost) newSupply("SUP_GAS", commodity = "GAS",
                                  supply = data.frame(cost = cost))
  expect_equal(lp_cost("EGAS", repo = lp_repo(sup(5))), 5 / 0.5, tolerance = 1e-8)
  expect_equal(lp_cost("EGAS", repo = lp_repo(sup(50))), 9 / 0.5, tolerance = 1e-8)
  # sources left out
  expect_equal(lp_cost("EGAS", exclude = "IMP_GAS"), 1000 / 0.5, tolerance = 1e-8)
  expect_null(suppressWarnings(lp_cost("EGAS", exclude = c("IMP_GAS", "DUMMY"))))
  expect_output(lp_cost("EGAS", exclude = "NOPE", verbose = TRUE), "NOPE")
  expect_output(lp_cost("EGAS", verbose = TRUE), "GAS ~9 (IMP_GAS)", fixed = TRUE)
})

test_that("an input made in the model counts as free, whatever is imported", {
  expect_equal(lp_cost("ELYZ"), 0)
  expect_equal(lp_cost("BAT"), 0)
  expect_output(lp_cost("BAT", verbose = TRUE), "made in the .*VOLL")
  expect_equal(lp_cost("BAT", price = 4), 4 / 0.8, tolerance = 1e-8)
  expect_equal(lp_cost("ELYZ", price = c(ELC = 4)), 4 / 0.5, tolerance = 1e-8)
  # without its maker electricity is only bought
  expect_equal(lp_cost("BAT", exclude = "EGAS"), 500 / 0.8, tolerance = 1e-8)
  # a sweep says it once
  out <- utils::capture.output(x <- suppressWarnings(suppressMessages(levcost(
    lp_repo(), horizon = newHorizon(2025:2034), cache = FALSE))))
  expect_length(grep("counted as free", out), 1L)
  expect_named(x, c("EGAS", "ELYZ", "BAT", "PIPE"))
})

test_that("`price` goes before every source", {
  sup <- newSupply("SUP_GAS", commodity = "GAS", supply = data.frame(cost = 5))
  gas <- getObject(lp_repo(), name = "EGAS", drop = TRUE)
  run <- function(...) {
    x <- suppressMessages(levcost(gas, horizon = newHorizon(2025:2034), cache = FALSE,
                                  verbose = FALSE, method = "analytic", ...))
    d <- x$cost_breakdown
    d$value[d$component == "input"]
  }
  expect_equal(run(repo = list(sup)), rep(5 / 0.5, 10), tolerance = 1e-8)
  expect_equal(run(repo = list(sup), price = c(GAS = 7)), rep(7 / 0.5, 10),
               tolerance = 1e-8)
  # the only input needs no name; one price for each year
  expect_equal(run(price = 7), rep(7 / 0.5, 10), tolerance = 1e-8)
  expect_equal(run(price = 1:10), 1:10 / 0.5, tolerance = 1e-8)
  expect_error(run(price = 1:3), "one per year")
  expect_error(run(price = c(GAS = NA)), "not a number")
  expect_error(run(fuel_costs = c(GAS = 7)), "is now `price`")
  expect_error(levcost(lp_repo(), fuel_costs = c(GAS = 7)), "is now `price`")
  expect_error(levcost(lp_repo(), price = 7, verbose = FALSE), "needs names")
  two <- newTechnology("ETWO", input = data.frame(comm = c("GAS", "COA")),
                       output = data.frame(comm = "ELC"), olife = 10)
  expect_error(levcost(two, price = 7, verbose = FALSE), "GAS, COA")
})
