# Levelized cost of transmission.
#
# Same parity contract as storage and technology, plus the two things that are
# specific to `trade` and that a plausible-looking implementation gets wrong:
# both endpoints pay the full capital charge, and `@varom` is inert in every
# backend and so must not be priced.

.lct_tol <- 5e-5

.lct_line <- function(...) {
  args <- list(
    name = "TRD_ELC", commodity = "ELC",
    routes = data.frame(src = c("R1", "R2"), dst = c("R2", "R1")),
    trade = data.frame(src = c("R1", "R2"), dst = c("R2", "R1"),
                       teff = 0.95, af.up = 0.6),
    invcost = data.frame(invcost = 800),
    fixom = data.frame(fixom = 12),
    vintage = data.frame(olife = 40L), cap2act = 8760)
  ov <- list(...)
  for (nm in names(ov)) args[[nm]] <- ov[[nm]]
  do.call(newTrade, args)
}

test_that("analytic equals solve on a lossy corridor, per year and NPV", {
  skip_if_no_solver()
  h <- newHorizon(period = 2020:2024)
  a <- levcost(.lct_line(), discount = 0.05, horizon = h, method = "analytic",
               verbose = FALSE)
  s <- suppressMessages(suppressWarnings(
    levcost(.lct_line(), discount = 0.05, horizon = h, method = "solve",
            verbose = FALSE)))
  expect_equal(unname(a$levcost_npv), unname(s$levcost_npv),
               tolerance = .lct_tol)
  expect_equal(a$levcost$levcost, s$levcost$levcost, tolerance = .lct_tol)
  m <- merge(a$cost_breakdown_npv, s$cost_breakdown_npv, by = "component")
  expect_setequal(m$component, c("eac", "fixom", "varom"))
  expect_equal(m$value.x, m$value.y, tolerance = .lct_tol)
})

test_that("LCOT matches the closed form computed by hand", {
  h <- newHorizon(period = 2020L)
  lc <- levcost(.lct_line(), discount = 0.05, horizon = h,
                method = "analytic", verbose = FALSE)
  crf <- energyRt:::.crf(0.05, 40)
  # BOTH endpoints pay, and the denominator is what one unit of capacity
  # actually delivers
  expect_equal(lc$levcost$levcost[1],
               2 * (800 * crf + 12) / (8760 * 0.6 * 0.95),
               tolerance = 1e-10)
})

test_that("both endpoints pay: splitting the rate between them changes nothing", {
  # An unregioned rate applies at EVERY endpoint, so 50 twice is the same
  # corridor as 60 and 40. Picking one endpoint would halve the answer.
  h <- newHorizon(period = 2020L)
  flat  <- .lct_line(invcost = data.frame(invcost = 50),
                     fixom = data.frame(fixom = 6))
  split <- .lct_line(invcost = data.frame(region = c("R1", "R2"),
                                          invcost = c(60, 40)),
                     fixom = data.frame(region = c("R1", "R2"),
                                        fixom = c(8, 4)))
  l1 <- levcost(flat,  discount = 0.05, horizon = h, method = "analytic",
                verbose = FALSE)
  l2 <- levcost(split, discount = 0.05, horizon = h, method = "analytic",
                verbose = FALSE)
  expect_equal(unname(l1$levcost_npv), unname(l2$levcost_npv),
               tolerance = 1e-10)
  # and it really is the sum, not one endpoint
  one <- levcost(.lct_line(invcost = data.frame(invcost = 25),
                           fixom = data.frame(fixom = 3)),
                 discount = 0.05, horizon = h, method = "analytic",
                 verbose = FALSE)
  expect_equal(unname(l1$levcost_npv), 2 * unname(one$levcost_npv),
               tolerance = 1e-10)
})

test_that("utilisation defaults to af.up and can be overridden", {
  h <- newHorizon(period = 2020L)
  from_slot <- levcost(.lct_line(), discount = 0.05, horizon = h,
                       method = "analytic", verbose = FALSE)
  explicit <- levcost(.lct_line(trade = data.frame(src = c("R1", "R2"),
                                                   dst = c("R2", "R1"),
                                                   teff = 0.95)),
                      utilisation = 0.6, discount = 0.05, horizon = h,
                      method = "analytic", verbose = FALSE)
  expect_equal(unname(from_slot$levcost_npv), unname(explicit$levcost_npv),
               tolerance = 1e-10)

  # halving utilisation doubles the cost per unit delivered
  half <- levcost(.lct_line(), utilisation = 0.3, discount = 0.05, horizon = h,
                  method = "analytic", verbose = FALSE)
  expect_equal(unname(half$levcost_npv), 2 * unname(from_slot$levcost_npv),
               tolerance = 1e-10)
  expect_error(levcost(.lct_line(), utilisation = 1.5, verbose = FALSE),
               "utilisation")
})

test_that("losses shrink the delivered denominator", {
  h <- newHorizon(period = 2020L)
  lossy <- levcost(.lct_line(), discount = 0.05, horizon = h,
                   method = "analytic", verbose = FALSE)
  clean <- levcost(.lct_line(trade = data.frame(src = c("R1", "R2"),
                                                dst = c("R2", "R1"),
                                                teff = 1, af.up = 0.6)),
                   discount = 0.05, horizon = h, method = "analytic",
                   verbose = FALSE)
  expect_equal(unname(lossy$levcost_npv), unname(clean$levcost_npv) / 0.95,
               tolerance = 1e-10)
})

test_that("@varom is priced, and charged on what is SENT", {
  # It becomes `pTradeIrVarom`, which `eqExportIrCost` charges at `src`;
  # `pTradeIrEff` is applied only on arrival. So the rate is paid on `sent` and
  # the LCOT divides by `delivered` -- the contribution is exactly varom/teff,
  # independent of cap2act and utilisation, which cancel.
  h <- newHorizon(period = 2020L)
  with_vo <- .lct_line(varom = data.frame(src = "R1", dst = "R2", varom = 5))
  lv <- levcost(with_vo, discount = 0.05, horizon = h, method = "analytic",
                verbose = FALSE)
  plain <- levcost(.lct_line(), discount = 0.05, horizon = h,
                   method = "analytic", verbose = FALSE)

  expect_equal(lv$levcost$levcost[1] - plain$levcost$levcost[1],
               5 / 0.95, tolerance = 1e-10)
  vc <- lv$cost_breakdown_npv
  expect_equal(vc$value[vc$component == "varom"], 5 / 0.95, tolerance = 1e-10)
})

test_that("analytic equals solve with @varom set", {
  # The regression: the closed form charged no varom at all and the solve path
  # read only vTradeEac/vTradeFixom, so BOTH engines dropped a cost the
  # mini-model's objective actually paid.
  skip_if_no_solver()
  h  <- newHorizon(period = 2020:2024)
  tr <- .lct_line(varom = data.frame(src = "R1", dst = "R2", varom = 5))
  a <- levcost(tr, discount = 0.05, horizon = h, method = "analytic",
               verbose = FALSE)
  s <- suppressMessages(suppressWarnings(
    levcost(tr, discount = 0.05, horizon = h, method = "solve",
            verbose = FALSE)))

  expect_equal(unname(a$levcost_npv), unname(s$levcost_npv),
               tolerance = .lct_tol)
  m <- merge(a$cost_breakdown_npv, s$cost_breakdown_npv, by = "component")
  expect_equal(m$value.x, m$value.y, tolerance = .lct_tol)
  # and the varom term is actually non-zero on both sides
  expect_gt(m$value.x[m$component == "varom"], 0)
  expect_gt(m$value.y[m$component == "varom"], 0)
})

test_that("@markup is a transfer and does not enter the levelized cost", {
  # the importer pays it and the exporter receives it, so it cancels between
  # `eqImportIrCost` and `eqExportIrCost` and leaves the objective unchanged
  h <- newHorizon(period = 2020L)
  only_vo <- .lct_line(varom = data.frame(src = "R1", dst = "R2", varom = 5))
  with_mk <- .lct_line(varom = data.frame(src = "R1", dst = "R2",
                                          varom = 5, markup = 3))
  a <- levcost(only_vo, discount = 0.05, horizon = h, method = "analytic",
               verbose = FALSE)
  b <- suppressMessages(levcost(with_mk, discount = 0.05, horizon = h,
                                method = "analytic", verbose = FALSE))
  expect_equal(unname(a$levcost_npv), unname(b$levcost_npv),
               tolerance = 1e-12)
})

test_that("a timeslice-keyed @varom is refused by the closed form", {
  # one rate per year is all the annual closed form can represent; `auto` must
  # fall back to the solver rather than average a sub-annual rate silently
  h <- newHorizon(period = 2020L)
  tv <- .lct_line(varom = data.frame(src = "R1", dst = "R2",
                                     timeslice = "ANNUAL", varom = 5))
  expect_error(levcost(tv, discount = 0.05, horizon = h, method = "analytic",
                       verbose = FALSE),
               "timeslice-keyed")
})

# the auxiliary flows of a line: electricity at both ends of the flow, steel
# when it is built, scrap handling when it ends
.lct_aux_line <- function(...) {
  .lct_line(
    routes = data.frame(src = "R1", dst = "R2"),
    trade = data.frame(teff = 0.95, af.up = 0.6),
    aux = data.frame(acomm = c("PUMP", "STEEL", "SCRAP")),
    aeff = data.frame(acomm = c("PUMP", "STEEL", "SCRAP"),
                      region = c(NA, "R1", "R2"),
                      csrc2ainp = c(0.01, NA, NA), cdst2ainp = c(0.02, NA, NA),
                      ncap2ainp = c(NA, 5, NA), pho2ainp = c(NA, NA, 3)),
    ...)
}
.lct_input <- function(x) {
  d <- x$cost_breakdown_npv
  d$value[d$component == "input"]
}

test_that("the commodity sent is priced by `price` or `fuel_costs`", {
  h <- newHorizon(period = 2020L)
  f <- function(...) levcost(.lct_line(), discount = 0.05, horizon = h,
                             method = "analytic", verbose = FALSE, ...)
  plain <- f()
  expect_false("input" %in% plain$cost_breakdown_npv$component)
  a <- f(price = 8)
  expect_equal(unname(a$levcost_npv - plain$levcost_npv), 8 / 0.95,
               tolerance = 1e-10)
  expect_equal(.lct_input(a), 8 / 0.95, tolerance = 1e-10)
  expect_equal(f(fuel_costs = c(ELC = 8))$levcost_npv, a$levcost_npv)
  # another commodity's price changes nothing
  expect_equal(f(fuel_costs = c(GAS = 8))$levcost_npv, plain$levcost_npv)
  expect_error(f(price = c(1, 2)), "one per year")
})

test_that("auxiliary inputs of a trade are priced", {
  h <- newHorizon(period = 2020L)
  f <- function(...) levcost(.lct_aux_line(), discount = 0.05, horizon = h,
                             method = "analytic", verbose = FALSE, ...)
  # flow links are per unit sent
  expect_equal(.lct_input(f(fuel_costs = c(PUMP = 20))), 0.03 * 20 / 0.95,
               tolerance = 1e-10)
  # the capacity link is paid once, in the region of its row only
  expect_equal(.lct_input(f(fuel_costs = c(STEEL = 7))),
               5 * 7 / (8760 * 0.6 * 0.95), tolerance = 1e-10)
  # a supply gives the price of its region; `fuel_costs` goes first
  sup <- newSupply("S_PUMP", commodity = "PUMP",
                   supply = data.frame(region = c("R1", "R2"), cost = c(10, 30)))
  expect_equal(.lct_input(f(repo = list(sup))),
               (0.01 * 10 + 0.02 * 30) / 0.95, tolerance = 1e-10)
  expect_equal(.lct_input(f(repo = list(sup), fuel_costs = c(PUMP = 20))),
               0.03 * 20 / 0.95, tolerance = 1e-10)
})

test_that("a trade keeps the annuity of the year it was built", {
  inv <- data.frame(region = rep(c("R1", "R2"), each = 2),
                    year = rep(c(2020, 2024), 2), invcost = c(100, 60, 80, 20))
  f <- function(m, life) suppressMessages(suppressWarnings(levcost(
    .lct_line(invcost = inv, vintage = data.frame(olife = life)),
    discount = 0.05, horizon = newHorizon(period = 2020:2024), method = m,
    verbose = FALSE)))$cost_yearly$eac
  # both ends pay, at their cost in 2020, 2022 and 2024
  expect_equal(f("analytic", 2L),
               c(180, 180, 130, 130, 80) * 0.05 / (1 - 1.05^-2),
               tolerance = 1e-10)
  skip_if_no_solver()
  for (life in c(2L, 10L))
    expect_equal(f("analytic", life), f("solve", life), tolerance = .lct_tol,
                 info = as.character(life))
})

test_that("an auxiliary output of a trade with a price is a credit", {
  line <- function(...) .lct_line(
    routes = data.frame(src = "R1", dst = "R2"),
    trade = data.frame(teff = 0.95, af.up = 0.6),
    aux = data.frame(acomm = c("HEAT", "SCRAP")),
    aeff = data.frame(acomm = c("HEAT", "SCRAP"), region = c(NA, "R2"),
                      cdst2aout = c(0.02, NA), pho2aout = c(NA, 3)),
    vintage = data.frame(olife = 2L))
  f <- function(fc, m = "analytic", h = 2020:2023) suppressMessages(
    suppressWarnings(levcost(line(), discount = 0.05, fuel_costs = fc,
                             horizon = newHorizon(period = h), method = m,
                             verbose = FALSE)))
  cr <- function(x) {
    d <- x$cost_breakdown
    d$value[d$component == "export"]
  }
  expect_equal(cr(f(c(HEAT = 20))), rep(-0.02 * 20 / 0.95, 4),
               tolerance = 1e-10)
  expect_equal(cr(f(c(SCRAP = 400))),
               -3 * 400 / (8760 * 0.6 * 0.95) * c(0, 0, 1, 1 / 1.05),
               tolerance = 1e-10)
  expect_length(cr(f(c(ELC = 8))), 0L)
  skip_if_no_solver()
  fc <- c(ELC = 8, HEAT = 20, SCRAP = 400)
  a <- f(fc)
  s <- f(fc, "solve")
  m <- merge(a$cost_breakdown, s$cost_breakdown, by = c("component", "year"))
  expect_equal(nrow(m), 20L)
  expect_equal(m$value.x, m$value.y, tolerance = .lct_tol)
})

test_that("analytic equals solve with a price and auxiliary inputs", {
  skip_if_no_solver()
  h <- newHorizon(period = 2020:2024)
  # a life of 2 years: rebuilt and phased out within the horizon
  tr <- .lct_aux_line(vintage = data.frame(olife = 2L))
  fc <- c(ELC = 8, PUMP = 20, STEEL = 700, SCRAP = 400)
  a <- levcost(tr, fuel_costs = fc, discount = 0.05, horizon = h,
               method = "analytic", verbose = FALSE)
  s <- suppressMessages(suppressWarnings(
    levcost(tr, fuel_costs = fc, discount = 0.05, horizon = h,
            method = "solve", verbose = FALSE)))
  expect_equal(a$levcost$levcost, s$levcost$levcost, tolerance = .lct_tol)
  m <- merge(a$cost_breakdown, s$cost_breakdown, by = c("component", "year"))
  expect_equal(nrow(m), 20L)
  expect_equal(m$value.x, m$value.y, tolerance = .lct_tol)
})

test_that("analytic equals solve on one route of a trade with three regions", {
  skip_if_no_solver()
  h <- newHorizon(period = 2020:2021)
  tr <- newTrade("PIPE", commodity = "GAS",
    routes = data.frame(src = c("R1", "R2"), dst = c("R2", "R3")),
    trade = data.frame(src = c("R1", "R2"), dst = c("R2", "R3"),
                       teff = c(0.98, 0.97)),
    invcost = data.frame(region = c("R1", "R2", "R3"),
                         invcost = c(100, 200, 100)),
    fixom = data.frame(fixom = 2),
    varom = data.frame(src = c("R1", "R2"), dst = c("R2", "R3"),
                       varom = c(0.1, 0.4)),
    vintage = data.frame(olife = 40L), cap2act = 31.536)
  f <- function(m) suppressMessages(suppressWarnings(
    levcost(tr, route = c("R2", "R3"), price = 8, discount = 0.05, horizon = h,
            method = m, verbose = FALSE)))
  expect_equal(f("analytic")$levcost_npv, f("solve")$levcost_npv,
               tolerance = .lct_tol)
})

test_that("each loss tranche carries the price of what it loses", {
  h <- newHorizon(period = 2020L)
  lt <- lossTranches(shares = c(0.5, 0.5), loss = 0.04)
  tr <- newDCLink("LINK", commodity = "ELC", from = "R1", to = "R2",
                  cluster = lt$cluster, trade = lt$trade,
                  invcost = data.frame(invcost = 10),
                  vintage = data.frame(olife = 40L))
  f <- function(p) attr(levcost(tr, price = p, discount = 0.05, horizon = h,
                                method = "analytic", verbose = FALSE),
                        "by_variant")
  d <- f(8)$levcost - f(0)$levcost
  expect_equal(d, 8 / lt$trade$teff, tolerance = 1e-10)
})

test_that("the priced direction is selectable and validated", {
  h <- newHorizon(period = 2020L)
  fwd <- levcost(.lct_line(), route = c("R1", "R2"), discount = 0.05,
                 horizon = h, method = "analytic", verbose = FALSE)
  expect_equal(fwd$levcost$region[1], "R1->R2")
  rev <- levcost(.lct_line(), route = c("R2", "R1"), discount = 0.05,
                 horizon = h, method = "analytic", verbose = FALSE)
  expect_equal(rev$levcost$region[1], "R2->R1")
  # symmetric corridor: same cost either way
  expect_equal(unname(fwd$levcost_npv), unname(rev$levcost_npv),
               tolerance = 1e-10)
  expect_error(levcost(.lct_line(), route = c("R1", "R9"), verbose = FALSE),
               "not among")
})

test_that("an asymmetric corridor is priced per direction", {
  h <- newHorizon(period = 2020L)
  asym <- .lct_line(trade = data.frame(src = c("R1", "R2"),
                                       dst = c("R2", "R1"),
                                       teff = c(0.95, 0.80),
                                       af.up = c(0.6, 0.6)))
  fwd <- levcost(asym, route = c("R1", "R2"), discount = 0.05, horizon = h,
                 method = "analytic", verbose = FALSE)
  rev <- levcost(asym, route = c("R2", "R1"), discount = 0.05, horizon = h,
                 method = "analytic", verbose = FALSE)
  expect_equal(unname(rev$levcost_npv), unname(fwd$levcost_npv) * 0.95 / 0.80,
               tolerance = 1e-10)
})

test_that("a container prices a trade across both endpoints, not one", {
  ELC <- newCommodity("ELC", timeframe = "ANNUAL")
  repo <- newRepository("REPO", ELC, .lct_line())
  h <- newHorizon(period = 2020L)
  from_repo <- levcost(repo, name = "TRD_ELC", discount = 0.05, horizon = h,
                       verbose = FALSE)
  direct <- levcost(.lct_line(), discount = 0.05, horizon = h,
                    method = "analytic", verbose = FALSE)
  # the container must NOT have region-subset the trade on its way in
  expect_equal(unname(from_repo$levcost_npv), unname(direct$levcost_npv),
               tolerance = 1e-10)
})

test_that("a container prices every class, and `classes` narrows it", {
  ELC <- newCommodity("ELC", timeframe = "ANNUAL")
  PP <- newTechnology(
    "PP", region = "R1", input = list(comm = "ELC"),
    output = list(comm = "HEAT"),
    ceff = data.frame(comm = c("ELC", "HEAT"), cinp2use = c(0.9, NA),
                      cact2cout = c(NA, 1)),
    invcost = data.frame(invcost = 100), af = data.frame(af.up = 0.9),
    vintage = data.frame(olife = 20L), cap2act = 1)
  repo <- newRepository("REPO", ELC, newCommodity("HEAT", timeframe = "ANNUAL"),
                        PP, .lct_line())
  h <- newHorizon(period = 2020L)

  all <- suppressMessages(suppressWarnings(
    levcost(repo, horizon = h, discount = 0.05, autocomplete = TRUE,
            verbose = FALSE)))
  expect_s3_class(all, "levcost_list")
  expect_setequal(names(all), c("PP", "TRD_ELC"))

  only <- levcost(repo, classes = "trade", horizon = h, discount = 0.05,
                  verbose = FALSE)
  expect_equal(names(only), "TRD_ELC")
  expect_equal(unname(only$TRD_ELC$levcost_npv),
               unname(all$TRD_ELC$levcost_npv), tolerance = 1e-10)

  expect_error(levcost(repo, classes = "supply"), "cannot price")
})

# ── vintage / cluster variants ───────────────────────────────────────────────

.lct_vintaged <- function() {
  newTrade(
    "TRD_ELC", commodity = "ELC",
    routes = data.frame(src = c("R1", "R2"), dst = c("R2", "R1")),
    trade = data.frame(src = c("R1", "R2"), dst = c("R2", "R1"),
                       teff = 0.95, af.up = 0.6),
    invcost = data.frame(vintage = c("v2020", "v2030"),
                         invcost = c(800, 500)),
    fixom = data.frame(fixom = 12),
    vintage = data.frame(vintage = c("v2020", "v2030"),
                         start = c(2020L, 2030L), end = c(2029L, 2040L),
                         olife = 40L),
    cap2act = 8760)
}

test_that("a vintaged corridor fans out to one levcost per cell", {
  # a trade has NO `region` slot, so `.levcost_devintage()` must not try to pin
  # one -- this is the case that guard exists for
  x <- levcost(.lct_vintaged(), discount = 0.05,
               horizon = newHorizon(period = 2020:2024),
               method = "analytic", verbose = FALSE)
  expect_s3_class(x, "levcost_variants")
  expect_length(x, 2L)
  npv <- levcost(x, by_variant = "npv")
  expect_setequal(npv$vintage, c("v2020", "v2030"))
  expect_lt(npv$levcost_npv[npv$vintage == "v2030"],
            npv$levcost_npv[npv$vintage == "v2020"])
})

test_that("each corridor cell equals pricing that cell on its own", {
  trd <- .lct_vintaged()
  h <- newHorizon(period = 2020:2024)
  x <- levcost(trd, discount = 0.05, horizon = h, method = "analytic",
               verbose = FALSE)
  for (o in energyRt:::.tech_variants(trd)$objects) {
    cell <- energyRt:::.levcost_unwindow(
      energyRt:::.levcost_devintage(o, "R1"))
    direct <- levcost(cell, discount = 0.05, horizon = h, method = "analytic",
                      verbose = FALSE)
    expect_equal(unname(x[[cell@name]]$levcost_npv),
                 unname(direct$levcost_npv), tolerance = 1e-12,
                 info = cell@name)
  }
})

test_that("both engines agree on every corridor cell", {
  skip_if_no_solver()
  trd <- .lct_vintaged()
  h <- newHorizon(period = 2020:2024)
  a <- levcost(trd, discount = 0.05, horizon = h, method = "analytic",
               verbose = FALSE)
  s <- suppressMessages(suppressWarnings(
    levcost(trd, discount = 0.05, horizon = h, method = "solve",
            verbose = FALSE)))
  expect_setequal(names(s), names(a))
  for (nm in names(a))
    expect_equal(unname(a[[nm]]$levcost_npv), unname(s[[nm]]$levcost_npv),
                 tolerance = .lct_tol, info = nm)
})

test_that("a vintage window outside the horizon is still priced", {
  # `.levcost_unwindow()`: the closed form never reads `start`/`end`, so a cell
  # whose window falls outside the priced horizon used to return a number from
  # one engine and INFEASIBLE from the other. Both must answer, and agree.
  skip_if_no_solver()
  h <- newHorizon(period = 2020:2024)          # excludes v2030 entirely
  a <- levcost(.lct_vintaged(), discount = 0.05, horizon = h,
               method = "analytic", verbose = FALSE)
  s <- suppressMessages(suppressWarnings(
    levcost(.lct_vintaged(), discount = 0.05, horizon = h, method = "solve",
            verbose = FALSE)))
  late <- "TRD_ELC_VINv2030"
  expect_true(is.finite(unname(a[[late]]$levcost_npv)))
  expect_equal(unname(a[[late]]$levcost_npv), unname(s[[late]]$levcost_npv),
               tolerance = .lct_tol)
})

test_that("an un-vintaged corridor still returns a plain levcost", {
  x <- levcost(.lct_line(), discount = 0.05,
               horizon = newHorizon(period = 2020L), method = "analytic",
               verbose = FALSE)
  expect_s3_class(x, "levcost")
  expect_false(inherits(x, "levcost_variants"))
})

test_that("a container sweep says what it could not price", {
  # the per-process refusal is a verbose-gated message, so a sweep returned a
  # shorter list and a caller running quietly had no way to know a process was
  # missing rather than free
  ELC <- newCommodity("ELC", timeframe = "ANNUAL")
  PP <- newTechnology(
    "PP", region = "R1", input = list(comm = "ELC"),
    output = list(comm = "HEAT"),
    ceff = data.frame(comm = c("ELC", "HEAT"), cinp2use = c(0.9, NA),
                      cact2cout = c(NA, 1)),
    invcost = data.frame(invcost = 100), af = data.frame(af.up = 0.9),
    vintage = data.frame(olife = 20L), cap2act = 1)
  repo <- newRepository("REPO", ELC, newCommodity("HEAT", timeframe = "ANNUAL"),
                        PP, .lct_line())
  h <- newHorizon(period = 2020L)
  # no `autocomplete`: PP's ELC input has no supply, so PP cannot be priced
  expect_warning(
    res <- suppressMessages(levcost(repo, horizon = h, discount = 0.05,
                                    verbose = FALSE)),
    "could not be priced")
  expect_equal(names(res), "TRD_ELC")
  up <- attr(res, "unpriced")
  expect_s3_class(up, "data.frame")
  expect_equal(up$process, "PP")
  expect_equal(up$class, "technology")
  expect_match(up$reason, "no supply")
  expect_match(up$reason, "ELC")
})

test_that("a trade result carries the traded commodity's unit", {
  # PJ-priced fuel corridors sat in one table beside GWh-priced ones with
  # nothing to tell them apart. A trade declares no unit of its own, so it
  # comes from the commodity in the container -- and is NA without one.
  repo <- newRepository("REPO", newCommodity("ELC", timeframe = "ANNUAL",
                                             unit = "GWh"), .lct_line())
  h <- newHorizon(period = 2020L)
  withu <- levcost(repo, name = "TRD_ELC", discount = 0.05, horizon = h,
                   verbose = FALSE)
  expect_equal(withu$units$unit, "GWh")
  expect_equal(withu$units$comm, "ELC")
  # a bare object has no container to ask, and says so rather than guessing
  bare <- levcost(.lct_line(), discount = 0.05, horizon = h,
                  method = "analytic", verbose = FALSE)
  expect_true(is.na(bare$units$unit))
})
