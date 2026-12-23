# Levelized cost of storage.
#
# The core guard is the same one test-levcost-analytic.R applies to a
# technology: the closed form and the solver must agree. They reach the answer
# by completely different routes -- one evaluates algebra over the slots, the
# other builds a representative-cycle model and reads the solution back -- so
# agreement to six figures is strong evidence that both are right, and any
# disagreement localises to whichever one the hand-checks below disown.

.lcs_tol <- 5e-5

.lcs_battery <- function(...) {
  args <- list(
    name = "STG_BTR", commodity = "ELC", region = "R1",
    input = list(comm = "ELC", cap2act = 8760),
    storage = list(comm = "ELC"),
    invcost = data.frame(stg.invcost = 100, out.invcost = 50,
                         inp.invcost = 20),
    fixom = data.frame(stg.fixom = 1, out.fixom = 2, inp.fixom = 3),
    varom = data.frame(inp.varom = 0.1, out.varom = 0.2, stg.varom = 0.05),
    seff = data.frame(inp.eff = 0.9, out.eff = 0.95),
    duration = 4, vintage = data.frame(olife = 10L))
  # a plain replace, NOT utils::modifyList(): a data.frame is a list, so utils::modifyList()
  # would MERGE the columns of an override into the default and quietly keep
  # the very costs a test is trying to remove
  ov <- list(...)
  for (nm in names(ov)) args[[nm]] <- ov[[nm]]
  do.call(newStorage, args)
}

.lcs_pair <- function(stg, ...) {
  a <- levcost(stg, ..., method = "analytic", verbose = FALSE)
  s <- suppressMessages(suppressWarnings(
    levcost(stg, ..., method = "solve", verbose = FALSE)))
  list(a = a, s = s)
}

test_that("analytic equals solve on a lossy battery, per year and NPV", {
  skip_if_no_solver()
  p <- .lcs_pair(.lcs_battery(), cycles = 365, price = 10, discount = 0.05,
                 horizon = newHorizon(period = 2020:2029))

  expect_equal(unname(p$a$levcost_npv), unname(p$s$levcost_npv),
               tolerance = .lcs_tol)
  expect_equal(p$a$levcost$year, p$s$levcost$year)
  expect_equal(p$a$levcost$levcost, p$s$levcost$levcost, tolerance = .lcs_tol)

  # every component, not just the total: a compensating pair of errors would
  # pass on the total alone
  m <- merge(p$a$cost_breakdown_npv, p$s$cost_breakdown_npv, by = "component")
  expect_equal(nrow(m), 4L)
  expect_setequal(m$component, c("eac", "fixom", "varom", "input"))
  expect_equal(m$value.x, m$value.y, tolerance = .lcs_tol)
})

# an auxiliary input on every driver, each with its own commodity
.lcs_aux_cols <- c("cinp2ainp", "cout2ainp", "stg2ainp", "inp.cap2ainp",
                   "stg.cap2ainp", "out.cap2ainp", "inp.ncap2ainp",
                   "stg.ncap2ainp", "out.ncap2ainp", "pho2ainp")
.lcs_aux_battery <- function(cols = .lcs_aux_cols, ...) {
  ac <- paste0("AUX", seq_along(cols))
  ae <- data.frame(acomm = ac)
  for (i in seq_along(cols))
    ae[[cols[i]]] <- ifelse(ae$acomm == ac[i], i / 10, NA_real_)
  .lcs_battery(aux = data.frame(acomm = ac), aeff = ae, ...)
}
.lcs_input <- function(x) {
  d <- x$cost_breakdown_npv
  d$value[d$component == "input"]
}

test_that("auxiliary inputs of a storage are priced", {
  h <- newHorizon(period = 2020L)
  f <- function(col, ...) .lcs_input(levcost(
    .lcs_aux_battery(col), cycles = 100, discount = 0.05, horizon = h,
    method = "analytic", verbose = FALSE, ...))
  fc <- c(AUX1 = 20)
  # 0.1 per unit charged, discharged, of new reservoir
  expect_equal(f("cinp2ainp", fuel_costs = fc), 0.1 * 20 / (0.9 * 0.95),
               tolerance = 1e-10)
  expect_equal(f("cout2ainp", fuel_costs = fc), 0.1 * 20, tolerance = 1e-10)
  expect_equal(f("stg.ncap2ainp", fuel_costs = fc), 0.1 * 20 / 0.95 / 100,
               tolerance = 1e-10)
  expect_equal(f("cout2ainp"), 0)
  # the charging commodity adds to them
  expect_equal(f("cout2ainp", fuel_costs = c(fc, ELC = 8)),
               0.1 * 20 + 8 / (0.9 * 0.95), tolerance = 1e-10)
  # a supply gives the price of the region, else its only price
  sup <- function(r, p) newSupply("S_AUX", commodity = "AUX1",
                                  supply = data.frame(region = r, cost = p))
  expect_equal(f("cout2ainp", repo = list(sup(c("R1", "R2"), c(10, 30)))),
               0.1 * 10, tolerance = 1e-10)
  expect_equal(f("cout2ainp", repo = list(sup("R9", 30))), 0.1 * 30,
               tolerance = 1e-10)
})

test_that("a storage pays for its end of life when it is rebuilt", {
  f <- function(col) {
    d <- levcost(.lcs_aux_battery(col, vintage = data.frame(olife = 2L)),
                 cycles = 100, fuel_costs = c(AUX1 = 20), discount = 0.05,
                 horizon = newHorizon(period = 2020:2023), method = "analytic",
                 verbose = FALSE)$cost_breakdown
    d$value[d$component == "input"]
  }
  stg <- 1 / 0.95
  expect_equal(f("out.ncap2ainp"), 0.1 * 20 * stg / 4 / 100 * c(1, 0, 1, 0),
               tolerance = 1e-10)
  # the end of life is counted on the reservoir; the second unit ends with the
  # horizon and is phased out in the year after
  expect_equal(f("pho2ainp"), 0.1 * 20 * stg / 100 * c(0, 0, 1, 1 / 1.05),
               tolerance = 1e-10)
})

test_that("an auxiliary output with a price is a credit", {
  stg <- 1 / 0.95
  f <- function(col, fc = c(AUX1 = 20), h = 2020:2023, ...) levcost(
    .lcs_aux_battery(col, vintage = data.frame(olife = 2L)), cycles = 100,
    fuel_costs = fc, discount = 0.05, horizon = newHorizon(period = h),
    method = "analytic", verbose = FALSE, ...)
  cr <- function(x) {
    d <- x$cost_breakdown
    d$value[d$component == "export"]
  }
  expect_equal(cr(f("cout2aout")), -0.1 * 20 * rep(1, 4), tolerance = 1e-10)
  expect_equal(cr(f("stg.ncap2aout")),
               -0.1 * 20 * stg / 100 * c(1, 0, 1, 0), tolerance = 1e-10)
  a <- f("pho2aout")
  expect_equal(cr(a), -0.1 * 20 * stg / 100 * c(0, 0, 1, 1 / 1.05),
               tolerance = 1e-10)
  # the levelized cost falls by it
  expect_equal(a$levcost$levcost, f("pho2aout", NULL)$levcost$levcost + cr(a),
               tolerance = 1e-10)
  # a unit that outlives the horizon is not scrapped; no price, no credit
  expect_length(cr(f("pho2aout", h = 2020L)), 0L)
  expect_length(cr(f("pho2aout", NULL)), 0L)
})

test_that("analytic equals solve with every auxiliary output priced", {
  skip_if_no_solver()
  cols <- sub("ainp$", "aout", .lcs_aux_cols)
  fc <- stats::setNames(10 * seq_along(cols), paste0("AUX", seq_along(cols)))
  h <- newHorizon(period = 2020:2024)
  p <- .lcs_pair(.lcs_aux_battery(cols, vintage = data.frame(olife = 2L)),
                 cycles = 50, price = 10, fuel_costs = fc, discount = 0.05,
                 horizon = h)
  m <- merge(p$a$cost_breakdown, p$s$cost_breakdown, by = c("component", "year"))
  expect_equal(nrow(m), 25L)
  expect_equal(m$value.x, m$value.y, tolerance = .lcs_tol)
  # the flows of the solved model, at their prices
  d <- as.data.frame(getData(p$s$scenario, name = "vStorageAOut", merge = TRUE,
                             timeframe = "lowest"))
  v <- tapply(d$value * fc[as.character(d$comm)], d$year, sum)
  expect_equal(as.numeric(v), -p$s$cost_yearly$export, tolerance = 1e-4)

  # a commodity taken in and released is paid for and credited in full
  re <- .lcs_battery(vintage = data.frame(olife = 2L),
    aux = data.frame(acomm = "LIT"),
    aeff = data.frame(acomm = "LIT", stg.ncap2ainp = 0.1, pho2aout = 0.09))
  p <- .lcs_pair(re, cycles = 50, fuel_costs = c(LIT = 2000), discount = 0.05,
                 horizon = h)
  m <- merge(p$a$cost_breakdown, p$s$cost_breakdown, by = c("component", "year"))
  expect_equal(nrow(m), 25L)
  expect_equal(m$value.x, m$value.y, tolerance = .lcs_tol)
})

test_that("a storage keeps the annuity of the year it was built", {
  y <- c(2020, 2024)
  f <- function(inv, m = "analytic", life = 2L) suppressMessages(
    suppressWarnings(levcost(
      .lcs_battery(invcost = inv, vintage = data.frame(olife = life)),
      cycles = 100, discount = 0.05, horizon = newHorizon(period = 2020:2024),
      method = m, verbose = FALSE)))
  cases <- list(
    falling = data.frame(year = y, stg.invcost = c(100, 60),
                         out.invcost = c(50, 30), inp.invcost = c(20, 40)),
    eac = data.frame(year = y, stg.eac = c(12, 4), out.eac = c(6, 2)),
    wacc = data.frame(year = y, stg.invcost = 100, out.invcost = 50,
                      stg.wacc = c(0.04, 0.12), out.wacc = c(0.06, 0.1)))
  e <- f(cases$eac)$cost_yearly$eac
  expect_equal(e, e[c(1, 1, 3, 3, 5)], tolerance = 1e-12)
  # of the costs in 2020, 2022 and 2024
  expect_equal(e[c(3, 5)] / e[1], c(8 + 4 / 4, 4 + 2 / 4) / (12 + 6 / 4),
               tolerance = 1e-10)
  expect_equal(stats::sd(f(cases$falling, life = 10L)$cost_yearly$eac), 0)
  skip_if_no_solver()
  for (k in names(cases)) for (life in c(2L, 10L))
    expect_equal(f(cases[[k]], life = life)$cost_yearly$eac,
                 f(cases[[k]], "solve", life)$cost_yearly$eac,
                 tolerance = .lcs_tol, info = paste(k, life))
})

test_that("an auxiliary input without a price is reported", {
  h <- newHorizon(period = 2020L)
  f <- function(...) utils::capture.output(
    lc <- levcost(.lcs_aux_battery("cout2ainp"), horizon = h, method = "analytic",
            cache = FALSE, verbose = TRUE, ...))
  expect_true(any(grepl("no price of 'AUX1'", f())))
  expect_false(any(grepl("no price", f(fuel_costs = c(AUX1 = 1)))))
})

test_that("analytic equals solve with every auxiliary input priced", {
  skip_if_no_solver()
  # a life of 2 years: rebuilt and phased out within the horizon
  fc <- stats::setNames(10 * seq_along(.lcs_aux_cols),
                        paste0("AUX", seq_along(.lcs_aux_cols)))
  p <- .lcs_pair(.lcs_aux_battery(vintage = data.frame(olife = 2L)),
                 cycles = 50, price = c(10, 12, 14, 16, 18), fuel_costs = fc,
                 discount = 0.05, horizon = newHorizon(period = 2020:2024))
  m <- merge(p$a$cost_breakdown, p$s$cost_breakdown, by = c("component", "year"))
  expect_equal(nrow(m), 20L)
  expect_equal(m$value.x, m$value.y, tolerance = .lcs_tol)
})

test_that("analytic equals solve when no ratio links the parts", {
  skip_if_no_solver()
  # no duration: the discharger, like the charger, is sized by its own flow
  p <- .lcs_pair(.lcs_battery(duration = NULL), cycles = 300, price = 10,
                 discount = 0.05, horizon = newHorizon(period = 2020:2024))
  expect_equal(unname(p$a$levcost_npv), unname(p$s$levcost_npv),
               tolerance = .lcs_tol)
  m <- merge(p$a$cost_breakdown_npv, p$s$cost_breakdown_npv, by = "component")
  expect_equal(m$value.x, m$value.y, tolerance = .lcs_tol)
})

test_that("a lossless store's LCOS is annualised capex over cycles", {
  # No efficiency loss, no varom, no charging price, one hour of duration and
  # only the reservoir priced. Then the whole answer is capex / cycles, which
  # is checkable without either engine.
  stg <- newStorage(
    "STG_PLAIN", commodity = "ELC", region = "R1",
    storage = list(comm = "ELC"),
    invcost = data.frame(stg.invcost = 100),
    duration = 1, vintage = data.frame(olife = 10L))
  lc <- levcost(stg, cycles = 365, discount = 0, method = "analytic",
                horizon = newHorizon(period = 2020L), verbose = FALSE)
  # crf(0, 10) = 1/10, one unit of reservoir per delivered unit
  expect_equal(lc$levcost$levcost[1], 100 * 0.1 / 365, tolerance = 1e-12)
  expect_equal(unname(lc$levcost_npv), 100 * 0.1 / 365, tolerance = 1e-12)
})

test_that("cycles divide the capex share and leave the charging term alone", {
  # every part sized by a ratio: a charger sized by its own flow would grow
  # with the cycles
  base <- .lcs_battery(inp2out = data.frame(inp2out = 1))
  h <- newHorizon(period = 2020L)
  a1 <- levcost(base, cycles = 200, price = 10, discount = 0.05, horizon = h,
                method = "analytic", verbose = FALSE)
  a2 <- levcost(base, cycles = 400, price = 10, discount = 0.05, horizon = h,
                method = "analytic", verbose = FALSE)
  cmp <- function(x, nm) x$cost_breakdown$value[x$cost_breakdown$component == nm]

  # capex and fixed O&M are per YEAR, so working the store twice as hard halves
  # them per unit delivered
  expect_equal(cmp(a2, "eac"),   cmp(a1, "eac") / 2,   tolerance = 1e-10)
  expect_equal(cmp(a2, "fixom"), cmp(a1, "fixom") / 2, tolerance = 1e-10)
  # the energy terms are per CYCLE, so they are untouched
  expect_equal(cmp(a2, "input"), cmp(a1, "input"), tolerance = 1e-10)
  expect_equal(cmp(a2, "varom"),  cmp(a1, "varom"),  tolerance = 1e-10)
})

test_that("round-trip efficiency enters twice", {
  h <- newHorizon(period = 2020L)
  eff <- .lcs_battery(seff = data.frame(inp.eff = 0.9, out.eff = 0.95))
  per <- .lcs_battery(seff = data.frame(inp.eff = 1, out.eff = 1))
  a <- levcost(eff, cycles = 365, price = 10, discount = 0, horizon = h,
               method = "analytic", verbose = FALSE)
  b <- levcost(per, cycles = 365, price = 10, discount = 0, horizon = h,
               method = "analytic", verbose = FALSE)
  sup <- function(x) x$cost_breakdown$value[x$cost_breakdown$component == "input"]
  # charging cost per unit delivered is price / (inp.eff * out.eff)
  expect_equal(sup(a), 10 / (0.9 * 0.95), tolerance = 1e-10)
  expect_equal(sup(b), 10, tolerance = 1e-10)
})

test_that("capacity bounds no longer leak into the mini-model", {
  # The technology path matched capacity columns literally, which never hit a
  # storage's `stg.cap.up` / `out.stock`; the bound then survived into the
  # mini-model. Setting one must not move the answer.
  skip_if_no_solver()
  free  <- .lcs_battery()
  bound <- .lcs_battery(capacity = data.frame(stg.cap.up = 0.5,
                                              out.cap.up = 0.1))
  args <- list(cycles = 365, price = 10, discount = 0.05,
               horizon = newHorizon(period = 2020:2024), verbose = FALSE)
  for (m in c("analytic", "solve")) {
    l1 <- suppressMessages(suppressWarnings(
      do.call(levcost, c(list(free),  args, method = m))))
    l2 <- suppressMessages(suppressWarnings(
      do.call(levcost, c(list(bound), args, method = m))))
    expect_equal(unname(l1$levcost_npv), unname(l2$levcost_npv),
                 tolerance = .lcs_tol, info = m)
  }
})

test_that(".levcost_strip_capacity() matches prefixed and bare columns alike", {
  stg <- .lcs_battery(capacity = data.frame(stg.cap.up = 0.5, out.stock = 2,
                                            inp.ncap.fx = 1))
  out <- energyRt:::.levcost_strip_capacity(stg, verbose = FALSE)
  for (cc in c("stg.cap.up", "out.stock", "inp.ncap.fx"))
    expect_true(all(is.na(out@capacity[[cc]])), info = cc)
})

test_that("an unpriced part gets no capacity, and a priced one does", {
  # `inp.invcost` was silently free before the ratio maps became structural:
  # with no explicit `inp2out`, no equation tied vStorageInpCap to anything and
  # it stayed at zero, taking its capital charge with it.
  priced   <- .lcs_battery()
  unpriced <- .lcs_battery(
    invcost = data.frame(stg.invcost = 100, out.invcost = 50),
    fixom   = data.frame(stg.fixom = 1, out.fixom = 2))
  # both declare `inp.eff` and `inp.varom`, so both HAVE a charger: any `inp.`
  # column declares the part (2026-11-18). What differs is whether it is
  # PRICED, which is what the levelised cost is about.
  expect_true(energyRt:::.lcs_has_part(priced, "inp"))
  expect_true(energyRt:::.lcs_has_part(unpriced, "inp"))
  expect_false(energyRt:::.lcs_has_part(
    .lcs_battery(invcost = data.frame(stg.invcost = 100),
                 fixom = data.frame(stg.fixom = 1),
                 varom = data.frame(stg.varom = 0.05),
                 seff = data.frame(stg.eff = 1)), "inp"))

  h <- newHorizon(period = 2020L)
  lp <- levcost(priced, cycles = 365, discount = 0.05, horizon = h,
                method = "analytic", verbose = FALSE)
  lu <- levcost(unpriced, cycles = 365, discount = 0.05, horizon = h,
                method = "analytic", verbose = FALSE)
  expect_gt(unname(lp$levcost_npv), unname(lu$levcost_npv))
})

test_that("a genuine duration range is refused rather than guessed", {
  stg <- .lcs_battery(duration = data.frame(duration.lo = 2, duration.up = 8))
  expect_error(
    levcost(stg, cycles = 365, method = "analytic",
            horizon = newHorizon(period = 2020L), verbose = FALSE),
    "range")
})

test_that("cycles must be one positive number", {
  stg <- .lcs_battery()
  expect_error(levcost(stg, cycles = 0, verbose = FALSE), "positive")
  expect_error(levcost(stg, cycles = c(1, 2), verbose = FALSE), "positive")
})

test_that("a container prices a storage by name and takes its fuel price", {
  ELC <- newCommodity("ELC", timeframe = "ANNUAL")
  SUP <- newSupply("SUP_ELC", commodity = "ELC", region = "R1",
                   supply = data.frame(region = "R1", ava.up = 1e6, cost = 10))
  repo <- newRepository("REPO", ELC, SUP, .lcs_battery())
  h <- newHorizon(period = 2020L)

  from_repo <- levcost(repo, name = "STG_BTR", cycles = 365, horizon = h,
                       discount = 0.05, verbose = FALSE)
  direct <- levcost(.lcs_battery(), cycles = 365, price = 10, horizon = h,
                    discount = 0.05, method = "analytic", verbose = FALSE)
  # the supply's cost is what the container hands the storage as `price`
  expect_equal(unname(from_repo$levcost_npv), unname(direct$levcost_npv),
               tolerance = 1e-10)
})

# ── ex-post: levcost() on a SOLVED scenario ──────────────────────────────────
# One solve, all three classes. This is the path that reads the realised
# operation rather than a mini-model, so its arithmetic is entirely separate
# from everything above and is checked by hand against the solved variables.

.lc_scen <- local({
  cache <- NULL
  function() {
    if (!is.null(cache)) return(cache)
    cal <- newCalendar(timetable = make_timetable(struct = list(
      SEASON = c(WIN = .25, SPR = .25, SUM = .25, AUT = .25))))
    repo <- newRepository(
      "R",
      newCommodity("ELC", timeframe = "SEASON"),
      newCommodity("GAS", timeframe = "ANNUAL"),
      newSupply("SUP_GAS", commodity = "GAS", region = "R1",
                supply = data.frame(region = "R1", ava.up = 1e6, cost = 5)),
      # capped generator: enough ENERGY for the year, nowhere near enough POWER
      # for a demand that all falls in one season, so the store must carry it
      newTechnology(
        "PP", region = "R1", input = list(comm = "GAS"),
        output = list(comm = "ELC"),
        ceff = data.frame(comm = c("GAS", "ELC"), cinp2use = c(0.5, NA),
                          cact2cout = c(NA, 1)),
        invcost = data.frame(invcost = 700), fixom = data.frame(fixom = 20),
        varom = data.frame(varom = 1),
        capacity = data.frame(cap.up = 0.012),
        vintage = data.frame(olife = 25L), cap2act = 8760),
      newStorage(
        "STG_BTR", commodity = "ELC", region = "R1",
        input = list(comm = "ELC", cap2act = 8760),
        storage = list(comm = "ELC"),
        invcost = data.frame(stg.invcost = 0.05, out.invcost = 0.5),
        fixom = data.frame(stg.fixom = 0.001, out.fixom = 0.01),
        varom = data.frame(out.varom = 0.05),
        seff = data.frame(inp.eff = 0.9, out.eff = 0.95),
        duration = 500, vintage = data.frame(olife = 12L)),
      newTrade(
        "TRD_ELC", commodity = "ELC",
        routes = data.frame(src = c("R1", "R2"), dst = c("R2", "R1")),
        trade = data.frame(src = c("R1", "R2"), dst = c("R2", "R1"),
                           teff = 0.95, af.up = 0.9),
        invcost = data.frame(invcost = 300), fixom = data.frame(fixom = 5),
        vintage = data.frame(olife = 40L), cap2act = 8760),
      newDemand("DEM_ELC", commodity = "ELC",
                demand = data.frame(region = c("R1", "R2"), year = 2020,
                                    timeslice = "SUM", demand = c(50, 30))))
    mdl <- newModel("M", region = c("R1", "R2"), calendar = cal,
                    horizon = newHorizon(period = 2020:2024), data = repo)
    cache <<- suppressMessages(suppressWarnings(
      solve(mdl, name = "RUN", solver = solver_options$glpk, verbose = FALSE)))
    cache
  }
})

test_that("a solved scenario prices technology, storage and trade alike", {
  skip_if_no_solver()
  sc <- .lc_scen()
  skip_if_not(isTRUE(sc@status$optimal), "fixture did not solve")

  # the fixture is only meaningful if all three actually operate
  for (v in c("vTechOut", "vStorageOut", "vTradeIr")) {
    d <- getData(sc, v, merge = TRUE, timeframe = "lowest")
    expect_gt(NROW(d), 0)
  }
  for (nm in c("PP", "STG_BTR", "TRD_ELC")) {
    lc <- suppressMessages(levcost(sc, name = nm))
    expect_s3_class(lc, "levcost")
    expect_true(is.finite(unname(lc$levcost_npv)), info = nm)
    expect_gt(unname(lc$levcost_npv), 0)
    # the yearly breakdown is per unit of output: it sums to the levelized
    # cost of the year
    bd <- stats::aggregate(value ~ year, lc$cost_breakdown, sum)
    expect_equal(bd$value[match(lc$levcost$year, bd$year)],
                 lc$levcost$levcost, tolerance = 1e-9, info = nm)
    expect_false(identical(lc$units$costs, "MEUR"), info = nm)
  }
})

test_that("a corridor's ex-post denominator is what ARRIVES, not what is sent", {
  skip_if_no_solver()
  sc <- .lc_scen()
  skip_if_not(isTRUE(sc@status$optimal), "fixture did not solve")
  yr <- function(d, y) sum(d$value[as.integer(d$year) == y])
  ir  <- getData(sc, "vTradeIr",    merge = TRUE, timeframe = "lowest")
  eac <- getData(sc, "vTradeEac",   merge = TRUE, timeframe = "lowest")
  fx  <- getData(sc, "vTradeFixom", merge = TRUE, timeframe = "lowest")
  lc  <- suppressMessages(levcost(sc, name = "TRD_ELC"))
  got <- lc$levcost$levcost[lc$levcost$year == 2020]
  expect_equal(got, (yr(eac, 2020) + yr(fx, 2020)) / (yr(ir, 2020) * 0.95),
               tolerance = 1e-9)
})

test_that("a store's ex-post varom per unit discharged is its out.varom", {
  skip_if_no_solver()
  sc <- .lc_scen()
  skip_if_not(isTRUE(sc@status$optimal), "fixture did not solve")
  lc <- suppressMessages(levcost(sc, name = "STG_BTR"))
  bd <- lc$cost_breakdown_npv
  # tolerance is the GLPK csv write precision, not the arithmetic's
  expect_equal(bd$value[bd$component == "varom"], 0.05, tolerance = 1e-6)
  # ELC has no supply object, so the charging energy is charged at zero here --
  # documented, and the reason this is the store's OWN cost and not its
  # delivered cost
  expect_equal(bd$value[bd$component == "input"], 0, tolerance = 1e-12)
})

test_that("a name that is not a priceable process is reported, not crashed", {
  skip_if_no_solver()
  sc <- .lc_scen()
  skip_if_not(isTRUE(sc@status$optimal), "fixture did not solve")
  expect_output(x <- levcost(sc, name = "SUP_GAS"), "not a technology")
  expect_null(x)
})

# ── vintage / cluster variants ───────────────────────────────────────────────
# A vintaged store fans out to one priced cell per (vintage, cluster), reusing
# the same `levcost_variants` container the technology path returns -- so
# `levcost(by_variant = )` and `autoplot()` work on all three classes alike.

.lcs_vintaged <- function() {
  newStorage(
    "STG_BTR", commodity = "ELC", region = "R1",
    input = list(comm = "ELC", cap2act = 8760),
    storage = list(comm = "ELC"),
    invcost = data.frame(vintage = c("v2020", "v2030"),
                         stg.invcost = c(100, 60), out.invcost = c(50, 40)),
    seff = data.frame(inp.eff = 0.9, out.eff = 0.95),
    duration = 4,
    vintage = data.frame(vintage = c("v2020", "v2030"),
                         start = c(2020L, 2030L), end = c(2029L, 2040L),
                         olife = 10L))
}

test_that("a vintaged storage fans out to one levcost per cell", {
  x <- levcost(.lcs_vintaged(), cycles = 365, price = 10, discount = 0.05,
               horizon = newHorizon(period = 2020:2029),
               method = "analytic", verbose = FALSE)
  expect_s3_class(x, "levcost_variants")
  expect_s3_class(x, "levcost_list")
  expect_length(x, 2L)

  npv <- levcost(x, by_variant = "npv")
  expect_equal(nrow(npv), 2L)
  expect_setequal(npv$vintage, c("v2020", "v2030"))
  expect_equal(unique(npv$tech), "STG_BTR")
  expect_true(all(is.finite(npv$levcost_npv)))
  # the cheaper vintage is cheaper
  expect_lt(npv$levcost_npv[npv$vintage == "v2030"],
            npv$levcost_npv[npv$vintage == "v2020"])

  for (what in c("levcost", "components"))
    expect_true(all(c("tech", "variant", "vintage", "cluster") %in%
                      names(levcost(x, by_variant = what))), info = what)
})

test_that("each cell equals pricing that cell on its own", {
  # the fan-out must be exactly `devintage then price`, with nothing of the
  # other cells leaking in
  stg <- .lcs_vintaged()
  h <- newHorizon(period = 2020:2029)
  x <- levcost(stg, cycles = 365, price = 10, discount = 0.05, horizon = h,
               method = "analytic", verbose = FALSE)
  vf <- energyRt:::.tech_variants(stg)
  for (o in vf$objects) {
    cell <- energyRt:::.levcost_devintage(o, "R1")
    direct <- levcost(cell, cycles = 365, price = 10, discount = 0.05,
                      horizon = h, method = "analytic", verbose = FALSE)
    expect_equal(unname(x[[cell@name]]$levcost_npv),
                 unname(direct$levcost_npv), tolerance = 1e-12,
                 info = cell@name)
  }
})

test_that("the solve engine fans out the same way as the closed form", {
  skip_if_no_solver()
  stg <- .lcs_vintaged()
  h <- newHorizon(period = 2020:2029)
  a <- levcost(stg, cycles = 365, price = 10, discount = 0.05, horizon = h,
               method = "analytic", verbose = FALSE)
  s <- suppressMessages(suppressWarnings(
    levcost(stg, cycles = 365, price = 10, discount = 0.05, horizon = h,
            method = "solve", verbose = FALSE)))
  expect_s3_class(s, "levcost_variants")
  expect_setequal(names(s), names(a))
  for (nm in names(a))
    expect_equal(unname(a[[nm]]$levcost_npv), unname(s[[nm]]$levcost_npv),
                 tolerance = .lcs_tol, info = nm)
})

test_that("an un-vintaged storage still returns a plain levcost", {
  x <- levcost(.lcs_battery(), cycles = 365, price = 10, discount = 0.05,
               horizon = newHorizon(period = 2020L), method = "analytic",
               verbose = FALSE)
  expect_s3_class(x, "levcost")
  expect_false(inherits(x, "levcost_variants"))
  # no variants to stack -- the error says why (levcost_by_variant() is the
  # deprecated spelling of `by_variant =`)
  expect_error(levcost(x, by_variant = TRUE), "vintages or clusters")
})

# ── per-part annuity ─────────────────────────────────────────────────────────
# A battery's inverter and its energy have different lives; each part is
# annualised over its own payback at its own wacc, as the solver's eac.R does.

.lcs_mixed_life <- function() {
  .lcs_battery(
    invcost = data.frame(stg.invcost = 100, out.invcost = 50, inp.invcost = 20,
                         out.wacc = 0.05, inp.wacc = 0.05, stg.wacc = 0.07,
                         out.payback = 10, inp.payback = 10, stg.payback = 30),
    fixom = data.frame(), varom = data.frame(),
    vintage = data.frame(olife = 30L))
}

test_that("each part is annualised over its own payback and wacc", {
  x <- levcost(.lcs_mixed_life(), cycles = 300, price = 0, discount = 0.05,
               horizon = newHorizon(period = 2020L), method = "analytic",
               verbose = FALSE)
  crf <- function(r, n) r / (1 - (1 + r)^-n)
  stg <- 1 / 0.95                     # level drawn per unit delivered
  out <- stg / 4                      # duration 4
  # no inp2out: the charger is sized by its own flow over its half-cycle
  inp <- stg / 0.9 * 300 / (8760 * energyRt:::.lcs_half)
  hand <- (100 * crf(0.07, 30) * stg + 50 * crf(0.05, 10) * out +
             20 * crf(0.05, 10) * inp) / 300
  expect_equal(unname(x$levcost_npv), hand, tolerance = 1e-10)
})

test_that("analytic equals solve when the parts have different paybacks", {
  skip_if_no_solver()
  p <- .lcs_pair(.lcs_mixed_life(), cycles = 300, price = 10, discount = 0.05,
                 horizon = newHorizon(period = 2020:2029))
  expect_equal(unname(p$a$levcost_npv), unname(p$s$levcost_npv),
               tolerance = .lcs_tol)
  m <- merge(p$a$cost_breakdown_npv, p$s$cost_breakdown_npv, by = "component")
  expect_equal(m$value.x, m$value.y, tolerance = .lcs_tol)
})

test_that("a part without its own payback takes the discharger's", {
  base <- .lcs_mixed_life()
  same <- base
  same@invcost$stg.payback <- NA_real_
  same@invcost$stg.wacc <- NA_real_
  ref <- base
  ref@invcost$stg.payback <- 10
  ref@invcost$stg.wacc <- 0.05
  h <- newHorizon(period = 2020L)
  a <- levcost(same, cycles = 300, discount = 0.05, horizon = h,
               method = "analytic", verbose = FALSE)
  b <- levcost(ref, cycles = 300, discount = 0.05, horizon = h,
               method = "analytic", verbose = FALSE)
  expect_equal(unname(a$levcost_npv), unname(b$levcost_npv), tolerance = 1e-12)
})

# ── clusters, and the tables straight from the storage method ────────────────

.lcs_clustered <- function() {
  newStorage(
    "STG_CL", commodity = "ELC", region = "R1",
    input = list(comm = "ELC", cap2act = 8760),
    storage = list(comm = "ELC"),
    cluster = data.frame(cluster = c("short", "long")),
    invcost = data.frame(stg.invcost = 100, out.invcost = 50),
    seff = data.frame(inp.eff = 0.9, out.eff = 0.95),
    duration = data.frame(cluster = c("short", "long"), duration.fx = c(2, 8)),
    vintage = data.frame(olife = 20L))
}

test_that("a clustered storage is priced per cluster, at its own duration", {
  h <- newHorizon(period = 2020L)
  x <- levcost(.lcs_clustered(), cycles = 300, discount = 0.05, horizon = h,
               method = "analytic", verbose = FALSE)
  expect_s3_class(x, "levcost_variants")
  npv <- levcost(x, by_variant = "npv")
  expect_setequal(npv$cluster, c("short", "long"))
  crf <- function(r, n) r / (1 - (1 + r)^-n)
  stg <- 1 / 0.95
  hand <- function(d) (100 * stg + 50 * stg / d) * crf(0.05, 20) / 300
  expect_equal(npv$levcost_npv[npv$cluster == "short"], hand(2), tolerance = 1e-10)
  expect_equal(npv$levcost_npv[npv$cluster == "long"], hand(8), tolerance = 1e-10)
})

test_that("by_variant on the storage itself returns the per-cell tables", {
  h <- newHorizon(period = 2020:2029)
  args <- list(cycles = 365, price = 10, discount = 0.05, horizon = h,
               method = "analytic", verbose = FALSE)
  x <- do.call(levcost, c(list(.lcs_vintaged()), args))
  for (what in c("levcost", "npv", "components")) {
    direct <- do.call(levcost, c(list(.lcs_vintaged()), args,
                                 list(by_variant = what)))
    expect_equal(direct, levcost(x, by_variant = what), info = what)
  }
  cl <- do.call(levcost, c(list(.lcs_clustered()), args,
                           list(by_variant = "npv")))
  expect_true(all(c("vintage", "cluster", "levcost_npv") %in% names(cl)))
})

test_that("by_region prices a storage once per region", {
  stg <- .lcs_battery(region = c("R1", "R2"))
  x <- levcost(stg, cycles = 300, discount = 0.05,
               horizon = newHorizon(period = 2020L), method = "analytic",
               verbose = FALSE, by_region = TRUE)
  expect_s3_class(x, "levcost_list")
  expect_setequal(names(x), c("R1", "R2"))
})
