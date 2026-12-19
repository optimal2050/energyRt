# =========================================================================== #
# check_feasibility(): contradictions that need no solver.
#
# The function's value is entirely in what it does NOT report -- a check that
# cries wolf is worse than none -- so the suppression cases (a backstop
# exists, no ceiling is declared) matter as much as the detections.
# =========================================================================== #

# A one-region model whose only hard coupling is land per unit of standing
# capacity. `land` is how much the supply offers; `per_gw` how much a GW of
# the exogenous fleet consumes.
.cf_model <- function(land = 100, per_gw = 20, stock = 1, import = FALSE,
                      region = "R1", ret = NA_real_, opt_ret = FALSE,
                      year = 2025, horizon = NULL) {
  objs <- list(
    newCommodity("ELC", timeframe = "ANNUAL"),
    newCommodity("LAND", timeframe = "ANNUAL"),
    newSupply("RES_LAND", commodity = "LAND", unit = "km2", region = region,
              supply = data.frame(region = region, cost = 0, ava.up = land)),
    newTechnology("EWIN",
      output = list(comm = "ELC", unit = "GWh"),
      aux = data.frame(acomm = "LAND", unit = "km2"),
      aeff = data.frame(acomm = "LAND", cap2ainp = per_gw),
      cap2act = 8760,
      vintage = data.frame(start = 2015L, olife = 50L),
      optimizeRetirement = opt_ret,
      capacity = if (is.na(ret)) {
        data.frame(region = region, year = year, stock = stock)
      } else {
        data.frame(region = region, year = year, stock = stock, ret.up = ret)
      }))
  if (import) {
    objs <- c(objs, list(newImport("IMP_LAND", commodity = "LAND",
                                   unit = "km2", region = region,
                                   import = data.frame(region = region,
                                                       price = 1))))
  }
  if (is.null(horizon)) {
    return(newModel("CF", region = region, optimizeRetirement = opt_ret,
                    data = newRepository("cf", objs)))
  }
  newModel("CF", region = region, optimizeRetirement = opt_ret,
           horizon = horizon, data = newRepository("cf", objs))
}

test_that("a forced aux draw above a hard ceiling is reported", {
  f <- check_feasibility(.cf_model(land = 10, per_gw = 20, stock = 1),
                         verbose = FALSE)
  expect_equal(nrow(f), 1L)
  expect_equal(f$check, "aux-from-stock")
  expect_equal(f$commodity, "LAND")
  expect_equal(f$required, 20)
  expect_equal(f$available, 10)
  expect_equal(f$shortfall, 10)
  expect_equal(f$forced_by, "EWIN")
})

test_that("a requirement the ceiling covers is not reported", {
  f <- check_feasibility(.cf_model(land = 100, per_gw = 20), verbose = FALSE)
  expect_equal(nrow(f), 0L)
})

test_that("an import makes the local ceiling non-binding, so nothing fires", {
  # the arithmetic still fails locally; the commodity can simply be bought
  f <- check_feasibility(.cf_model(land = 10, per_gw = 20, import = TRUE),
                         verbose = FALSE)
  expect_equal(nrow(f), 0L)
})

test_that("a commodity with no bounded supply has no ceiling to contradict", {
  m <- .cf_model(land = 10, per_gw = 20)
  # drop the bound, keep the supply
  sup <- newSupply("RES_LAND", commodity = "LAND", unit = "km2",
                   region = "R1", supply = data.frame(region = "R1", cost = 0))
  m <- add(m, sup, overwrite = TRUE)
  expect_equal(nrow(check_feasibility(m, verbose = FALSE)), 0L)
})

test_that("`years` narrows the report", {
  m <- .cf_model(land = 10, per_gw = 20)
  expect_equal(nrow(check_feasibility(m, years = 2025, verbose = FALSE)), 1L)
  expect_equal(nrow(check_feasibility(m, years = 2050, verbose = FALSE)), 0L)
})

test_that("a declared demand above a bounded supply is reported", {
  m <- newModel("CFD", region = "R1", data = newRepository("cfd", list(
    newCommodity("GAS", timeframe = "ANNUAL"),
    newSupply("SUP_GAS", commodity = "GAS", unit = "PJ", region = "R1",
              supply = data.frame(region = "R1", cost = 1, ava.up = 10)),
    newDemand("DEM_GAS", commodity = "GAS", unit = "PJ",
              demand = data.frame(region = "R1", year = 2025, demand = 40)))))
  f <- check_feasibility(m, verbose = FALSE)
  expect_equal(nrow(f), 1L)
  expect_equal(f$check, "demand-vs-supply")
  expect_equal(f$required, 40)
  expect_equal(f$available, 10)
})

test_that("a demand naming no year is checked, not dropped", {
  # `year` is NA in every row, and stats::aggregate() drops NA groups: the
  # requirement vanished and the contradiction was reported as clean.
  m <- newModel("CFN", region = c("R1", "R2"), data = newRepository("cfn", list(
    newCommodity("ELC", timeframe = "ANNUAL"),
    newSupply("SUP_ELC", commodity = "ELC", unit = "GWh",
              supply = data.frame(region = c("R1", "R2"), ava.up = c(5, 100))),
    newDemand("DEM_BY", commodity = "ELC", unit = "GWh",
              demand = data.frame(region = c("R1", "R2"),
                                  timeslice = "ANNUAL", demand = c(10, 20))))))
  f <- check_feasibility(m, verbose = FALSE)
  expect_equal(nrow(f), 1L)
  expect_equal(f$region, "R1")
  expect_equal(f$required, 10)
  expect_equal(f$available, 5)
  expect_true(is.na(f$year))
  # a requirement for no particular year holds in every year, so naming one
  # must not filter it out
  expect_equal(nrow(check_feasibility(m, years = 2030, verbose = FALSE)), 1L)
})

test_that("a clean result is reported as no contradiction, not as feasible", {
  expect_output(check_feasibility(.cf_model()),
                 "a solve can still be infeasible")
})

test_that("the report names which side was checked", {
  expect_output(check_feasibility(.cf_model(land = 10, per_gw = 20)),
                 "\\[declared\\]")
})

test_that("tiers are not pooled: LO land cannot serve an HI process", {
  # both tiers together would cover the draw; the HI tier alone cannot
  objs <- list(
    newCommodity("ELC", timeframe = "ANNUAL"),
    newCommodity("LAND", timeframe = "ANNUAL",
                 cluster = data.frame(cluster = c("HI", "LO"), order = 1:2)),
    newSupply("RES_LAND", commodity = "LAND", unit = "km2", region = "R1",
              cluster = data.frame(cluster = c("HI", "LO"), order = 1:2),
              supply = data.frame(region = "R1", cluster = c("HI", "LO"),
                                  cost = 0, ava.up = c(10, 500))),
    newTechnology("EWIN",
      output = list(comm = "ELC", unit = "GWh"),
      cluster = data.frame(cluster = c("HI", "LO"), order = 1:2),
      aux = data.frame(acomm = "LAND", unit = "km2"),
      aeff = data.frame(cluster = c("HI", "LO"), acomm = "LAND",
                        cap2ainp = c(20, 5)),
      cap2act = 8760,
      vintage = data.frame(olife = 50L),
      capacity = data.frame(region = "R1", cluster = "HI", year = 2025,
                            stock = 1)))
  f <- check_feasibility(newModel("CFT", region = "R1",
                                  data = newRepository("cft", objs)),
                         verbose = FALSE)
  expect_equal(nrow(f), 1L)
  expect_equal(f$required, 20)
  expect_equal(f$available, 10)   # the HI tier, not HI + LO
})


# --------------------------------------------------------------------------- #
# Economic retirement. A requirement that follows from standing capacity is
# forced only while that capacity must stand, so the report carries both
# settings and names the one the model actually has.
#
# The gate is `optimizeRetirement`, on the model AND on the process -- not the
# `ret.*` bounds, which are inert without it.
# --------------------------------------------------------------------------- #

test_that("with retirement off there is one setting, named as the live one", {
  f <- check_feasibility(.cf_model(land = 10, per_gw = 20, stock = 1),
                         verbose = FALSE)
  expect_equal(nrow(f), 1L)
  expect_equal(f$retirement, "off")
  expect_equal(attr(f, "retirement_actual"), "off")
})

test_that("a ret.up bound WITHOUT the gate is inert, not retirement", {
  # `pTechRet` gets rows but no retirement variable is built, so the stock
  # still has to stand: reporting this as retirement would be wrong
  f <- check_feasibility(.cf_model(land = 10, per_gw = 20, stock = 1,
                                   ret = 1),
                         verbose = FALSE)
  expect_equal(attr(f, "retirement_actual"), "off")
  expect_equal(f$retirement, "off")
  expect_equal(f$required, 20)
})

test_that("the gate with no bound makes the whole draw avoidable", {
  f <- check_feasibility(.cf_model(land = 10, per_gw = 20, stock = 1,
                                   opt_ret = TRUE),
                         verbose = FALSE)
  expect_equal(attr(f, "retirement_actual"), "on")
  expect_equal(f$retirement, "off")          # the counterfactual still fires
  expect_equal(nrow(f), 1L)                  # the live setting does not
  expect_equal(f$required, 20)
})

test_that("a partly retirable stock is reported under both settings", {
  # 1 GW standing, 0.25 may go: 20 forced with retirement off, 15 with it on,
  # and the ceiling is 10 either way
  f <- check_feasibility(.cf_model(land = 10, per_gw = 20, stock = 1,
                                   ret = 0.25, opt_ret = TRUE),
                         verbose = FALSE)
  expect_setequal(f$retirement, c("off", "on"))
  expect_equal(f$required[f$retirement == "off"], 20)
  expect_equal(f$required[f$retirement == "on"], 15)
  expect_equal(unique(f$available), 10)
  expect_equal(attr(f, "retirement_actual"), "on")
})

test_that("the model gate alone is not enough without the process gate", {
  m <- .cf_model(land = 10, per_gw = 20, stock = 1)
  m@config@optimizeRetirement <- TRUE       # process slot still FALSE
  f <- check_feasibility(m, verbose = FALSE)
  expect_equal(attr(f, "retirement_actual"), "off")
})

test_that("a retirement bound is a yearly rate over the years up to the milestone", {
  # the 1 GW stands from 2030, whose period is five years: 0.1 a year may
  # retire 0.5 of it, so 0.5 x 20 is still forced
  h <- newHorizon(intervals = data.frame(start = c(2025, 2026),
                                         mid = c(2025, 2030),
                                         end = c(2025, 2030)))
  m <- .cf_model(land = 5, per_gw = 20, stock = 1, ret = 0.1, opt_ret = TRUE,
                 year = 2030, horizon = h)
  f <- check_feasibility(m, verbose = FALSE)
  expect_equal(f$required[f$retirement == "off"], 20)
  expect_equal(f$required[f$retirement == "on"], 10)
  # the interpolated tables give the same answer for that year
  scen <- suppressMessages(suppressWarnings(
    interpolate_model(m, name = "CF_RATE", overwrite = TRUE)))
  g <- suppressWarnings(check_feasibility(scen, verbose = FALSE))
  g <- g[g$year == 2030, , drop = FALSE]
  expect_equal(g$required[g$retirement == "on"], 10)
})

test_that("a legacy stock above the capacity ceiling is reported", {
  # 1 GW standing under a ceiling of 0.4: the capacity equation would need a
  # negative build
  h <- newHorizon(intervals = data.frame(start = c(2025, 2026),
                                         mid = c(2025, 2030),
                                         end = c(2025, 2030)))
  m <- .cf_model(land = 100, per_gw = 20, stock = 1, horizon = h)
  m <- add(m, newTechnology("ECAP",
    output = list(comm = "ELC", unit = "GWh"), cap2act = 8760,
    vintage = data.frame(start = 2015L, olife = 50L),
    capacity = data.frame(region = "R1", year = 2025, stock = 1, cap.up = 0.4)))
  scen <- suppressMessages(suppressWarnings(
    interpolate_model(m, name = "CF_CAP", overwrite = TRUE)))
  f <- suppressWarnings(check_feasibility(scen, verbose = FALSE))
  f <- f[f$check == "stock-above-cap", , drop = FALSE]
  expect_equal(nrow(f), 1L)
  expect_identical(f$forced_by, "ECAP")
  expect_equal(f$required, 1)
  expect_equal(f$available, 0.4)
  expect_equal(f$shortfall, 0.6)
  # a ceiling at or above the stock is no finding
  m2 <- add(.cf_model(land = 100, per_gw = 20, stock = 1, horizon = h),
            newTechnology("ECAP",
    output = list(comm = "ELC", unit = "GWh"), cap2act = 8760,
    vintage = data.frame(start = 2015L, olife = 50L),
    capacity = data.frame(region = "R1", year = 2025, stock = 1, cap.up = 1)))
  scen2 <- suppressMessages(suppressWarnings(
    interpolate_model(m2, name = "CF_CAP2", overwrite = TRUE)))
  f2 <- suppressWarnings(check_feasibility(scen2, verbose = FALSE))
  expect_false(any(f2$check == "stock-above-cap"))
})

test_that("a capacity ceiling given for no particular year applies to every year", {
  # `pTechCap` can arrive carrying only undated rows: a ceiling declared
  # against a region but no year, which is how an HVDC converter's `cap.up`
  # reaches the base-year problem. Such a bound holds in every year, so it is
  # spread over the years the stock stands in. Grouped with the dated rows
  # instead it would hand stats::aggregate() an all-NA key, which returns `cap` as a
  # list and errors on a non-numeric argument -- so the check used to die on
  # the models that carry one rather than report anything.
  ns <- asNamespace("energyRt")
  f <- get(".feas_stock_above_cap", envir = ns)
  cb <- NULL
  old <- get(".feas_par", envir = ns)
  utils::assignInNamespace(".feas_par", function(mi, k) if (k == "pTechCap") cb,
                    ns = ns)
  on.exit(utils::assignInNamespace(".feas_par", old, ns = ns), add = TRUE)

  stock <- data.frame(tech = "ECONV", region = "R1",
                      year = c(2025L, 2030L, 2040L), value = 1)

  # every ceiling undated and none contradicted
  cb <- data.frame(tech = "ECONV", region = "R1", year = NA_integer_,
                   type = "up", value = 2)
  expect_equal(nrow(f(NULL, stock)), 0L)

  # every ceiling undated and contradicted: reported once per year the stock
  # stands in, which is what the undated bound means
  cb$value <- 0.4
  r <- f(NULL, stock)
  expect_equal(nrow(r), 3L)
  expect_equal(sort(r$year), c(2025L, 2030L, 2040L))
  expect_true(all(r$available == 0.4))
  expect_true(all(r$shortfall == 0.6))
  expect_true(all(r$forced_by == "ECONV"))

  # a dated and an undated ceiling together: the tighter one governs
  cb <- data.frame(tech = "ECONV", region = "R1",
                   year = c(NA, 2030L), type = "up", value = c(2, 0.4))
  r2 <- f(NULL, stock)
  expect_equal(nrow(r2), 1L)
  expect_equal(r2$year, 2030L)
  expect_equal(r2$available, 0.4)
})

test_that("the report names the live retirement setting", {
  expect_output(check_feasibility(.cf_model(land = 100, per_gw = 20)),
                 "retirement is off")
  expect_output(
    check_feasibility(.cf_model(land = 100, per_gw = 20, opt_ret = TRUE)),
    "retirement is on")
})

# --------------------------------------------------------------------------- #
# Tables the scenario keeps on disk. `save_scenario()` empties `@data` for any
# table above `energyRt.ondisk_min_rows`, so a check that read the slot alone
# saw no demand at all and reported "no contradiction" -- silently, on exactly
# the large models where it matters.
# --------------------------------------------------------------------------- #

test_that("a demand kept on disk is still checked", {
  pr_local_model()
  withr::local_options(list(energyRt.ondisk_min_rows = 1L))
  cal <- newCalendar(timetable = make_timetable(
    struct = list(ANNUAL = "ANNUAL", SL = pr_slices)), name = "odc")
  m <- newModel("ODSK", region = "R1", discount = 0, calendar = cal,
                horizon = newHorizon(2025),
                repo = newRepository("odsk", list(
                  newCommodity("GAS", timeframe = "ANNUAL"),
                  newSupply("SUP_GAS", commodity = "GAS", unit = "PJ",
                            region = "R1",
                            supply = data.frame(region = "R1", cost = 1,
                                                ava.up = 10)),
                  newDemand("DEM_GAS", commodity = "GAS", unit = "PJ",
                            demand = data.frame(region = "R1", year = 2025,
                                                demand = 40)))))
  scen <- suppressMessages(interpolate_model(m, name = "ODSK",
                                             verbose = FALSE))
  scen <- suppressMessages(save_scenario(scen, verbose = FALSE))
  scen <- suppressMessages(load_scenario(scen@path, env = NULL,
                                         verbose = FALSE))
  # the slot is empty once the table is in the store; the check must still
  # find the contradiction, which is what the slot-only read missed
  expect_equal(nrow(as.data.frame(scen@modInp@parameters[["pDemand"]]@data)),
               0L)
  f <- check_feasibility(scen, verbose = FALSE)
  expect_true(any(f$check == "demand-vs-supply"))
  expect_equal(f$required[f$check == "demand-vs-supply"][1], 40)
})

test_that("interpolate_model(check=) stops only on the live setting", {
  pr_local_model()
  cal <- newCalendar(timetable = make_timetable(
    struct = list(ANNUAL = "ANNUAL", SL = pr_slices)), name = "rtc")
  mk <- function(ret) {
    newModel("RETC", region = "R1", discount = 0, calendar = cal,
             horizon = newHorizon(2025), optimizeRetirement = ret,
             repo = newRepository("retc", list(
               newCommodity("ELC", timeframe = "ANNUAL"),
               newCommodity("LAND", timeframe = "ANNUAL"),
               newSupply("RES_LAND", commodity = "LAND", unit = "km2",
                         region = "R1",
                         supply = data.frame(region = "R1", cost = 0,
                                             ava.up = 10)),
               newTechnology("EWIN",
                 output = list(comm = "ELC", unit = "GWh"),
                 aux = data.frame(acomm = "LAND", unit = "km2"),
                 aeff = data.frame(acomm = "LAND", cap2ainp = 20),
                 cap2act = 8760,
                 vintage = data.frame(start = 2015L, olife = 50L),
                 optimizeRetirement = ret,
                 capacity = data.frame(region = "R1", year = 2025,
                                       stock = 1)))))
  }
  # retirement off: the contradiction is live and must stop the build
  expect_error(
    suppressMessages(interpolate_model(mk(FALSE), name = "RETC_OFF",
                                       check = TRUE, verbose = FALSE)),
    "contradicts itself")
  # retirement on and able to shed the whole stock: the only finding is the
  # counterfactual, so the build must proceed
  expect_s4_class(
    suppressMessages(interpolate_model(mk(TRUE), name = "RETC_ON",
                                       check = TRUE, verbose = FALSE)),
    "scenario")
})

# A row declared with no region applies to every region -- the usual way to
# write a one-region model. stats::aggregate() drops NA keys, so such rows were
# dropped (a supply ceiling silently vanished) or crashed the demand check.
.cf_noregion <- function(ava = 6, dem = 10, import = FALSE,
                         regions = c("R1", "R2")) {
  objs <- list(
    newCommodity("ELC", timeframe = "ANNUAL"),
    newSupply("SUPELC", commodity = "ELC",
              supply = data.frame(cost = 1, ava.up = ava)),
    newDemand("DEM", commodity = "ELC", demand = data.frame(demand = dem)))
  if (import) {
    objs <- c(objs, list(newImport("IMPELC", commodity = "ELC",
                                   import = data.frame(price = 1))))
  }
  newModel("CFNR", region = regions, data = newRepository("cfnr", objs))
}

test_that("a demand and a supply declared for no region are checked in every region", {
  f <- check_feasibility(.cf_noregion(ava = 6, dem = 10), verbose = FALSE)
  expect_equal(nrow(f), 2L)
  expect_setequal(f$region, c("R1", "R2"))
  expect_equal(unique(f$check), "demand-vs-supply")
  expect_equal(unique(f$shortfall), 4)
})

test_that("a no-region requirement within the no-region ceiling is not reported", {
  f <- check_feasibility(.cf_noregion(ava = 12, dem = 10), verbose = FALSE)
  expect_equal(nrow(f), 0L)
})

test_that("an import declared for no region protects every region", {
  f <- check_feasibility(.cf_noregion(ava = 6, dem = 10, import = TRUE),
                         verbose = FALSE)
  expect_equal(nrow(f), 0L)
})

test_that("a declared region on the object bounds the no-region rows", {
  m <- newModel("CFOR", region = c("R1", "R2"), data = newRepository("cfor", list(
    newCommodity("ELC", timeframe = "ANNUAL"),
    newSupply("SUPELC", commodity = "ELC", region = "R1",
              supply = data.frame(cost = 1, ava.up = 6)),
    newDemand("DEM", commodity = "ELC", region = "R1",
              demand = data.frame(demand = 10)))))
  f <- check_feasibility(m, verbose = FALSE)
  expect_equal(nrow(f), 1L)
  expect_equal(f$region, "R1")
})

# --------------------------------------------------------------------------- #
# forced-supply-no-sink: the mirror of demand-vs-supply.
#
# The case this exists for is invisible in the declarations: a supply declared
# at two milestones is interpolated across the years between them, and it is
# those filled years that can have no consumer. So the fixture is built with a
# consumer whose vintage starts after the supply does, and checked on an
# interpolated scenario at annual resolution.
# --------------------------------------------------------------------------- #

# A commodity that must be disposed of, arising from `arise_from` onward, and
# one plant able to take it from `tech_from`.
.cf_waste <- function(arise_from = 2026L, tech_from = 2030L,
                      limtype = "FX", years = 2025:2032) {
  WST <- newCommodity("WST", timeframe = "ANNUAL", limtype = limtype)
  ELC <- newCommodity("ELC", timeframe = "ANNUAL")
  sup <- data.frame(
    year = c(2025L, arise_from, max(years)),
    ava.fx = c(0, if (arise_from == 2025L) 10 else 0, 10),
    cost = 0)
  sup$ava.fx[sup$year == arise_from] <- 10
  SUP <- newSupply("SUP_WST", commodity = "WST",
                   units = data.frame(activity = "PJ", costs = "MUSD"),
                   supply = sup)
  BURN <- newTechnology(
    "BURN",
    input = data.frame(comm = "WST", unit = "PJ"),
    output = data.frame(comm = "ELC", unit = "PJ"),
    ceff = data.frame(comm = "WST", cinp2use = 1),
    units = data.frame(capacity = "GW", activity = "PJ", costs = "MUSD"),
    cap2act = 1, invcost = 1,
    vintage = data.frame(start = tech_from, olife = 30L))
  m <- newModel("CFW", region = "R1", discount = 0.05,
                calendar = newCalendar(timeframe = "ANNUAL"),
                horizon = newHorizon(years),
                data = newRepository("cfw", WST, ELC, SUP, BURN))
  suppressMessages(suppressWarnings(interpolate_model(m, name = "CFW")))
}

test_that("a forced arising with no consumer that year is a contradiction", {
  f <- check_feasibility(.cf_waste(), verbose = FALSE)
  g <- f[f$check == "forced-supply-no-sink", , drop = FALSE]
  expect_gt(nrow(g), 0L)
  expect_equal(unique(g$commodity), "WST")
  # only the years between the arising and the plant, not after it
  expect_true(all(g$year >= 2026L & g$year < 2030L))
  expect_true(all(g$shortfall > 0))
})

test_that("the same model with the plant available from the start is clean", {
  f <- check_feasibility(.cf_waste(tech_from = 2025L), verbose = FALSE)
  expect_equal(sum(f$check == "forced-supply-no-sink"), 0L)
})

test_that("a surplus is only contradicted when the balance is an equality", {
  # Under the default "LO" the excess may go nowhere, so nothing is forced.
  f <- check_feasibility(.cf_waste(limtype = "LO"), verbose = FALSE)
  expect_equal(sum(f$check == "forced-supply-no-sink"), 0L)
})

test_that("a folded demand is checked like the unfolded one", {
  # `fold = TRUE` stores a demand that is the same in every region, year and
  # timeslice as one row with NA keys; the check must read it over its domain.
  sl <- paste0("s", 1:4)
  mod <- newModel("cf_fold",
    repo = newRepository("r",
      newCommodity("ELC", timeframe = "SL"),
      newSupply("SUP", commodity = "ELC",
                supply = data.frame(cost = 1, ava.up = 5)),
      newDemand("DEM", commodity = "ELC", demand = data.frame(demand = 20))),
    calendar = newCalendar(
      timetable = make_timetable(struct = list(ANNUAL = "ANNUAL", SL = sl)),
      name = "cf_cal"),
    region = c("R1", "R2"), horizon = newHorizon(2025:2027), discount = 0)
  rows <- function(fold) {
    scen <- suppressMessages(suppressWarnings(interpolate_model(
      mod, name = paste0("cf_fold_", fold), overwrite = TRUE, fold = fold)))
    f <- as.data.frame(check_feasibility(scen, verbose = FALSE))
    f <- f[f$check == "demand-vs-supply",
           c("commodity", "region", "year", "required", "available")]
    f <- f[order(f$region, f$year), ]
    rownames(f) <- NULL
    list(scen = scen, found = f)
  }
  plain <- rows(FALSE)
  folded <- rows(TRUE)
  pd <- as.data.frame(get_data_slot(folded$scen@modInp@parameters$pDemand,
                                    optional = TRUE))
  expect_true(all(is.na(pd$year)))          # the demand really is folded
  expect_equal(nrow(plain$found), 24L)      # two regions, three years, four slices
  expect_equal(folded$found, plain$found)
})
