# levcost() of several products as one: one cost per unit of their sum.

# A plant that burns coal at 80%: per unit of output 1.25 of coal at 3, an
# investment of 10 over 10 years at 5%, an upkeep of 1. `heat` is what a unit of
# output makes of HEA, 1 when both are in the same unit.
chp <- function(power = 1, share_up = NULL, unit = c("GWh", "GWh"), life = 10,
                inv = data.frame(invcost = 10)) {
  ceff <- data.frame(comm = c("COA", "ELC", "HEA"),
                     cinp2use = c(0.8, NA, NA), cact2cout = c(NA, power, 1))
  if (!is.null(share_up)) ceff$grp.share.up <- c(NA, share_up, NA)
  newTechnology("ECHP",
    input = data.frame(comm = "COA"),
    output = data.frame(comm = c("ELC", "HEA"), unit = unit, group = "o"),
    group = data.frame(group = "o"), ceff = ceff,
    invcost = inv, fixom = list(fixom = 1), cap2act = 1,
    vintage = if (is.data.frame(life)) life else data.frame(olife = life))
}
price <- function(x, ..., method = "auto") .quiet(suppressWarnings(levcost(
  x, fuel_costs = c(COA = 3), base_year = 2025, method = method, cache = FALSE, ...)))
unit_cost <- 3 / 0.8 + 10 * 0.05 / (1 - 1.05^-10) + 1

test_that("a set of products in one unit costs the total over their sum", {
  a <- price(chp(), comm = c("ELC", "HEA"), method = "analytic")
  expect_equal(unname(a$levcost_npv), unit_cost, tolerance = 1e-6)
  expect_equal(sum(a$cost_breakdown_npv$value), unit_cost, tolerance = 1e-6)
  expect_equal(a$levcost$levcost, rep(unit_cost, 10), tolerance = 1e-6)
  expect_identical(unique(a$levcost$comm), "ELC+HEA")
  expect_equal(a$mix, c(ELC = 0.5, HEA = 0.5), tolerance = 1e-6)
  expect_identical(a$units$activity, "GWh")
})

test_that("products in two units are added in the unit of the first", {
  skip_if_no_solver()
  # one unit of activity makes 277.8 GWh or 1 PJ
  k <- convert(1, "PJ", "GWh")
  tech <- chp(power = k, unit = c("GWh", "PJ"))
  for (m in c("analytic", "solve")) {
    a <- price(tech, comm = c("ELC", "HEA"), method = m)
    expect_equal(unname(a$levcost_npv), unit_cost / k, tolerance = 1e-5, info = m)
    expect_equal(a$mix, c(ELC = 0.5, HEA = 0.5), tolerance = 1e-5, info = m)
    expect_equal(a$cost_yearly$out_ELC, a$cost_yearly$out_HEA * k,
                 tolerance = 1e-5, info = m)
    # ... and in the unit of the other when that comes first
    b <- price(tech, comm = c("HEA", "ELC"), method = m)
    expect_equal(unname(b$levcost_npv), unit_cost, tolerance = 1e-5, info = m)
    expect_identical(b$units$activity, "PJ")
  }
  expect_error(price(chp(unit = c("GWh", "kt")), comm = c("ELC", "HEA")),
               "different kinds")
})

test_that("the mix is given, or moved into the band of the group", {
  skip_if_no_solver()
  expect_equal(price(chp(), comm = c("ELC", "HEA"), mix = c(HEA = 3, ELC = 1))$mix,
               c(ELC = 0.25, HEA = 0.75), tolerance = 1e-6)
  tech <- chp(share_up = 0.3)
  for (m in c("analytic", "solve")) {
    a <- price(tech, comm = c("ELC", "HEA"), method = m)
    expect_equal(a$mix, c(ELC = 0.3, HEA = 0.7), tolerance = 1e-6, info = m)
  }
  expect_error(price(tech, comm = c("ELC", "HEA"), mix = c(ELC = 0.5, HEA = 0.5)),
               "cannot make the `mix`")
  expect_error(price(tech, comm = c("ELC", "HEA"), mix = c(ELC = 1)), "share for each")
})

test_that("the closest feasible mix fills the output", {
  fit <- energyRt:::.levcost_share_fit
  expect_equal(fit(c(.5, .5, 0), c(0, 0, .2), c(1, 1, 1)), c(.4, .4, .2))
  expect_equal(fit(c(.5, .5, 0), c(0, 0, 0), c(.3, .4, 1)), c(.3, .4, .3))
  expect_equal(fit(c(.9, .1), c(0, .3), c(1, 1)), c(.7, .3))
  expect_equal(fit(c(.2, .8), c(.2, .8), c(.2, .8)), c(.2, .8))
})

test_that("a part of a group is priced with the rest at its least", {
  skip_if_no_solver()
  tech <- newTechnology("ETRI", input = data.frame(comm = "COA"),
    output = data.frame(comm = c("ELC", "HEA", "COL"), group = "o"),
    group = data.frame(group = "o"),
    ceff = data.frame(comm = c("COA", "ELC", "HEA", "COL"),
                      cinp2use = c(0.8, NA, NA, NA),
                      grp.share.lo = c(NA, NA, NA, 0.2)),
    invcost = list(invcost = 10), fixom = list(fixom = 1), olife = 10, cap2act = 1)
  a <- price(tech, comm = c("ELC", "HEA"))
  expect_equal(unname(a$levcost_npv), unit_cost / 0.8, tolerance = 1e-5)
})

test_that("without a set the cost is per unit of activity, as before", {
  a <- price(chp(), method = "analytic")
  expect_identical(unique(a$levcost$comm), "activity")
  expect_null(a$mix)
  b <- price(chp(), comm = "ELC", method = "auto")
  expect_identical(unique(b$levcost$comm), "activity")
})

test_that("joint products keep the ratio the technology makes them in", {
  skip_if_no_solver()
  tech <- newTechnology("EJNT", input = data.frame(comm = "COA"),
    output = data.frame(comm = c("ELC", "HEA"), unit = "GWh"),
    ceff = data.frame(comm = c("COA", "ELC", "HEA"), cinp2use = c(0.8, NA, NA),
                      cact2cout = c(NA, 1, 0.5)),
    invcost = list(invcost = 10), fixom = list(fixom = 1), olife = 10, cap2act = 1)
  a <- price(tech, comm = c("ELC", "HEA"), method = "solve")
  expect_equal(unname(a$levcost_npv), unit_cost / 1.5, tolerance = 1e-5)
  expect_equal(a$mix, c(ELC = 2, HEA = 1) / 3, tolerance = 1e-5)
  expect_warning(.quiet(levcost(tech, comm = c("ELC", "HEA"), mix = c(ELC = 1, HEA = 1),
    fuel_costs = c(COA = 3), method = "solve", cache = FALSE)), "without it")
})

test_that("each variant is priced on the set", {
  skip_if_no_solver()
  tech <- chp(life = data.frame(vintage = c("a", "b"), olife = 10),
              inv = data.frame(vintage = c("a", "b"), invcost = c(10, 5)))
  for (m in c("analytic", "solve")) {
    a <- price(tech, comm = c("ELC", "HEA"), method = m)
    expect_s3_class(a, "levcost_variants")
    expect_equal(unname(a[[1]]$levcost_npv), unit_cost, tolerance = 1e-5, info = m)
    expect_true(all(vapply(a, function(x) unique(x$levcost$comm), "") == "ELC+HEA"))
  }
})

group_repo <- function() newRepository("r",
  newCommodity("COA", timeframe = "ANNUAL", unit = "PJ"),
  newCommodity("ELC", timeframe = "ANNUAL", unit = "GWh"),
  newCommodity("HEA", timeframe = "ANNUAL", unit = "PJ"),
  newCommodity("H2", timeframe = "ANNUAL", unit = "PJ"),
  newSupply("SUP", commodity = "COA", supply = data.frame(cost = 3)),
  chp(power = convert(1, "PJ", "GWh"), unit = c("GWh", "PJ")),
  newTechnology("EBOI", input = data.frame(comm = "COA"),
    output = data.frame(comm = "HEA"), ceff = data.frame(comm = "COA", cinp2use = 0.8),
    olife = 10, cap2act = 1),
  newTechnology("EH2", input = data.frame(comm = "COA"),
    output = data.frame(comm = "H2"), olife = 10, cap2act = 1),
  newStorage("STG", commodity = "ELC", storage = list(comm = "ELC"),
             duration = 1, vintage = data.frame(olife = 10),
             invcost = data.frame(stg.invcost = 1)))

test_that("a repository prices each process on the products it makes", {
  skip_if_no_solver()
  k <- convert(1, "PJ", "GWh")
  r <- .quiet(levcost(group_repo(), comm = c("ELC", "HEA"), base_year = 2025,
                      fuel_costs = c(ELC = 0), cache = FALSE))
  expect_setequal(names(r), c("ECHP", "EBOI", "STG"))
  expect_equal(unname(r$ECHP$levcost_npv), unit_cost / k, tolerance = 1e-5)
  # the heat of the boiler is counted in the unit of the set too
  expect_equal(unname(r$EBOI$levcost_npv), 3 / 0.8 / k, tolerance = 1e-5)
  expect_identical(r$EBOI$units$activity, "GWh")
  up <- attr(r, "unpriced")
  expect_identical(up$process, "EH2")
  expect_match(up$reason, "does not make ELC or HEA")
  expect_error(.quiet(levcost(group_repo(), comm = "XXX", cache = FALSE)), "no process")
})

test_that("a storage and a trade are priced on what they deliver", {
  s <- newStorage("STG", commodity = "ELC", storage = list(comm = "ELC"),
             duration = 1, vintage = data.frame(olife = 10),
             invcost = data.frame(stg.invcost = 1))
  expect_error(.quiet(levcost(s, comm = "HEA", cache = FALSE)), "delivers ELC")
  a <- .quiet(levcost(s, comm = c("ELC", "HEA"), cache = FALSE))
  expect_identical(unique(a$levcost$comm), "ELC")
})
