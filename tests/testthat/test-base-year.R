# The base year: a milestone that is given rather than decided.
#
# Three groups of years, not two: history (before the mark) enters no LP at
# all, the base year is solved on its own, and the projection is what the
# solver optimises. Every year that leaves still anchors interpolation.

.baseyear_cal <- function() {
  newCalendar(timetable = make_timetable(
    struct = list(ANNUAL = "ANNUAL", SL = sprintf("s%02d", 1:4))),
    name = "bycal")
}

# 2020 history, 2025 base year, 2030/2040 projection
.baseyear_iv <- function() {
  data.frame(start = c(2020, 2025, 2026, 2036),
             mid   = c(2020, 2025, 2030, 2040),
             end   = c(2020, 2025, 2035, 2045))
}

.baseyear_model <- function(horizon, olife = 30, name = "BY_mod") {
  newModel(name, region = "R1", discount = 0.05, calendar = .baseyear_cal(),
           horizon = horizon,
           repo = newRepository("byrepo",
             newCommodity("ELC", timeframe = "SL"),
             newCommodity("GAS", timeframe = "ANNUAL"),
             newSupply("SUP", commodity = "GAS",
                       supply = data.frame(region = "R1", cost = 15)),
             newTechnology("OLD", input = list(comm = "GAS"),
                           output = list(comm = "ELC"),
                           ceff = data.frame(comm = "GAS", cinp2use = 1),
                           capacity = data.frame(
                             region = "R1",
                             year = c(2020L, 2025L, 2030L, 2040L),
                             stock = c(40, 30, 20, 5), ncap.up = 0),
                           invcost = list(invcost = 1000),
                           olife = list(olife = 30), cap2act = 1,
                           optimizeRetirement = TRUE),
             newTechnology("NEW", input = list(comm = "GAS"),
                           output = list(comm = "ELC"),
                           ceff = data.frame(comm = "GAS", cinp2use = 1),
                           invcost = list(invcost = 900),
                           olife = list(olife = olife), cap2act = 1),
             newDemand("DEM", commodity = "ELC",
                       demand = data.frame(
                         region = "R1",
                         year = c(2020L, 2025L, 2030L, 2040L),
                         demand = c(35, 40, 60, 80)))))
}

# The base year of a marked horizon, solved on its own and saved. Capacity is
# left free: these tests are about what the base year DECIDES and what crosses
# from it, and the default pins total capacity at stock, leaving nothing to
# decide or carry.
.baseyear_solved <- function(mod, name) {
  s <- suppressMessages(interpolate_model(
    mod, name = name, horizon_segment = "base_year",
    base_year_capacity = "free", verbose = FALSE))
  s <- suppressMessages(solve_scenario(s, solver = solver_options$glpk,
                                       verbose = FALSE))
  if (isTRUE(s@status$optimal)) {
    s <- suppressMessages(save_scenario(s, verbose = FALSE))
  }
  s
}


test_that("the mark is a single year, or nothing", {
  iv <- .baseyear_iv()
  h <- newHorizon(intervals = iv, base_year = 2025, name = "h25")
  expect_identical(h@base_year, 2025L)
  # the horizon's own geometry is untouched by the mark
  expect_identical(as.integer(h@intervals$mid), c(2020L, 2025L, 2030L, 2040L))

  expect_identical(newHorizon(intervals = iv)@base_year, integer(0))

  expect_error(newHorizon(intervals = iv, base_year = c(2020, 2025)),
               "single year")
  expect_error(newHorizon(intervals = iv, base_year = TRUE),
               "not a flag")
  expect_error(newHorizon(intervals = iv, base_year = 2027),
               "not a milestone")
  # the last milestone leaves nothing to project
  expect_error(newHorizon(intervals = iv, base_year = 2040),
               "nothing to project")
})


test_that("the split is three-way and keeps the original period", {
  h <- newHorizon(intervals = .baseyear_iv(), base_year = 2025, name = "h25")
  expect_output(energyRt:::.baseyear_split(h), "2020")
  hh <- suppressMessages(energyRt:::.baseyear_split(h))

  # both halves keep EVERY milestone, so a saved scenario can describe the
  # whole span; which of them the LP contains is `energyRt:::.lp_years()`
  all_mids <- as.integer(h@intervals$mid)
  expect_identical(as.integer(hh$baseyear@intervals$mid), all_mids)
  expect_identical(as.integer(hh$main@intervals$mid), all_mids)
  expect_identical(energyRt:::.lp_years(hh$baseyear), 2025L)
  expect_identical(energyRt:::.lp_years(hh$main), c(2030L, 2040L))
  expect_identical(hh$history, 2020L)

  # the mark is kept -- energyRt:::.lp_years() needs it -- and the part marker is
  # what makes splitting idempotent
  expect_identical(energyRt:::.base_year(hh$main), 2025L)
  expect_null(energyRt:::.baseyear_split(hh$main))
  # deliberately not a horizon: nothing should be able to solve it
  expect_true(is.integer(hh$history))

  # `@period` is the WHOLE horizon's on both halves: the bounds path
  # interpolates across range(period), so trimming it would clamp every
  # bound's extrapolation to the slice's first milestone
  expect_identical(range(hh$baseyear@period), range(h@period))
  expect_identical(range(hh$main@period), range(h@period))
  expect_identical(min(hh$main@period), 2020L)

  # intervals are carried over untouched, not rebuilt: every milestone keeps
  # the start/end it had, so period lengths and cost weights are unchanged
  m <- as.data.frame(hh$main@intervals)
  r30 <- m[as.integer(m$mid) == 2030L, ]
  expect_identical(as.integer(r30$start), 2026L)
  expect_identical(as.integer(r30$end), 2035L)
  expect_identical(as.data.frame(hh$main@intervals),
                   as.data.frame(h@intervals))

  # the halves keep the horizon's name; the folder name tells them apart
  expect_identical(hh$baseyear@name, hh$main@name)
  expect_false(identical(energyRt:::.horizon_dir_part(hh$baseyear),
                         energyRt:::.horizon_dir_part(hh$main)))

  expect_null(energyRt:::.baseyear_split(newHorizon(intervals = .baseyear_iv())))
})


test_that("a horizon with no history splits silently", {
  iv <- .baseyear_iv()[-1, , drop = FALSE]
  h <- newHorizon(intervals = iv, base_year = 2025, name = "h25b")
  expect_silent(hh <- energyRt:::.baseyear_split(h))
  expect_identical(hh$history, integer(0))
})


test_that("a horizon serialized before the slot still reads", {
  h <- newHorizon(intervals = .baseyear_iv())
  attributes(h)$base_year <- NULL
  f <- withr::local_tempfile(fileext = ".rds")
  saveRDS(h, f)
  back <- readRDS(f)
  expect_null(energyRt:::.base_year(back))
  expect_null(energyRt:::.baseyear_split(back))
})


test_that("the mark takes the base year and its history out of the LP", {
  # Asking for the projection is what splits the horizon. Without that, and
  # without a base-year source, the base year is solved HERE, with the
  # projection -- covered by its own test below.
  s <- suppressMessages(interpolate_model(
    .baseyear_model(newHorizon(intervals = .baseyear_iv(), base_year = 2025, name = "h25")),
    name = "BY_prj", horizon_segment = "projection"))

  expect_identical(sort(as.integer(s@modInp@sets$year)), c(2030L, 2040L))
  expect_identical(
    sort(as.integer(s@modInp@parameters[["year"]]@data$year)),
    c(2030L, 2040L))
  # the stock initial condition is read at mMilestoneFirst, which must name a
  # year the LP actually contains
  expect_identical(
    as.integer(s@modInp@parameters[["mMilestoneFirst"]]@data$year), 2030L)

  expect_identical(s@misc$base_year$year, 2025L)
  expect_identical(s@misc$base_year$history, 2020L)
  # no source was given, so nothing was carried
  expect_null(s@misc$base_year$hash)
})


test_that("the years that left still anchor interpolation", {
  marked <- suppressMessages(interpolate_model(
    .baseyear_model(newHorizon(intervals = .baseyear_iv(), base_year = 2025, name = "h25")),
    name = "BY_prj"))
  full <- suppressMessages(interpolate_model(
    .baseyear_model(newHorizon(intervals = .baseyear_iv(), name = "hfull")), name = "BY_full"))

  pick <- function(x) {
    d <- as.data.frame(x@modInp@parameters[["pDemand"]]@data)
    d <- d[d$year %in% c(2030L, 2040L), ]
    d[order(d$year, d$slice %||% d$timeslice), "value"]
  }
  expect_equal(pick(marked), pick(full))

  # and the unmarked model is untouched
  expect_null(full@misc$base_year)
  expect_identical(sort(as.integer(full@modInp@sets$year)),
                   c(2020L, 2025L, 2030L, 2040L))
})


test_that("the base-year solve is the base year alone, with retirement off", {
  skip_if_no_solver()
  mod <- .baseyear_model(newHorizon(intervals = .baseyear_iv(), base_year = 2025,
                              name = "h25"))
  scen_BY <- .baseyear_solved(mod, "BY_solve")

  expect_identical(sort(as.integer(scen_BY@modInp@sets$year)), 2025L)
  expect_true(isTRUE(scen_BY@status$optimal))
  expect_identical(scen_BY@misc$base_year$year, 2025L)
  expect_s3_class(solution_ledger(scen_BY, years = 2025L), "carry_ledger")

  # observed retirements are data, not decisions: left on, the ledger consumes
  # them FIFO against the oldest carried vintages and mis-dates the carry
  frozen <- energyRt:::.baseyear_freeze_retirement(mod)
  ret <- vapply(frozen@data$byrepo@data, function(o)
    if (methods::.hasSlot(o, "optimizeRetirement")) isTRUE(o@optimizeRetirement)
    else NA, logical(1))
  expect_false(any(ret, na.rm = TRUE))

  expect_error(
    suppressMessages(interpolate_model(
      .baseyear_model(newHorizon(intervals = .baseyear_iv())), name = "BY_nomark",
      horizon_segment = "base_year")),
    "mark a base")
})


test_that("the carry writes only what the base year decided", {
  skip_if_no_solver()
  mk <- function() .baseyear_model(newHorizon(intervals = .baseyear_iv(),
                                        base_year = 2025, name = "h25"))
  scen_BY <- .baseyear_solved(mk(), "BY_solve")
  built <- as.data.frame(solution_ledger(scen_BY, years = 2025L)$newcap)
  expect_true(nrow(built) >= 1L)
  expect_true("NEW" %in% built$proc)

  s <- suppressMessages(interpolate_model(mk(), name = "BY_prjc",
                                          base_year_scenario = scen_BY))

  # OLD was not built in the base year, so its declared stock -- where
  # observed history lives, with its vintages -- is untouched
  expect_identical(mk()@data$byrepo@data$OLD@capacity,
                   s@model@data$byrepo@data$OLD@capacity)

  # NEW was built, so it crosses as stock at the projection milestones
  cap <- s@model@data$byrepo@data$NEW@capacity
  expect_setequal(as.integer(cap$year[!is.na(cap$stock)]), c(2030L, 2040L))
  expect_true(all(cap$stock[!is.na(cap$stock)] <=
                    max(built$cap[built$proc == "NEW"]) + 1e-9))

  # and it reaches the LP
  stk <- as.data.frame(s@modInp@parameters[["pTechStock"]]@data)
  expect_true("NEW" %in% stk$tech)

  expect_identical(s@misc$base_year$scenario, "BY_solve")
  expect_true(nzchar(s@misc$base_year$hash))
})


test_that("the carry respects the operating life", {
  skip_if_no_solver()
  # olife 10 from a 2025 vintage: alive at 2030, gone by 2040
  mk <- function() .baseyear_model(newHorizon(intervals = .baseyear_iv(),
                                        base_year = 2025, name = "h25"),
                             olife = 10)
  scen_BY <- .baseyear_solved(mk(), "BY_solvel")
  skip_if(!nrow(as.data.frame(solution_ledger(scen_BY, years = 2025L)$newcap)))

  s <- suppressMessages(interpolate_model(mk(), name = "BY_prjl",
                                          base_year_scenario = scen_BY))
  cap <- s@model@data$byrepo@data$NEW@capacity
  alive <- as.integer(cap$year[!is.na(cap$stock) & cap$stock > 0])
  expect_true(2030L %in% alive)
  expect_false(2040L %in% alive)
})


test_that("a marked horizon with no source is solved with the projection", {
  mk <- function() .baseyear_model(newHorizon(intervals = .baseyear_iv(),
                                        base_year = 2025, name = "h25"))
  expect_output(
    s <- interpolate_model(mk(), name = "BY_prjn"),
    "base year: 2025, included, fixed capacity")

  # No split at all: every milestone the horizon declares is in this LP,
  # history included, each carrying its own period weight -- so observed
  # dispatch is priced rather than arbitrary, and nothing feeds the first
  # projection year from an unpriced state.
  expect_identical(sort(as.integer(s@modInp@sets$year)),
                   c(2020L, 2025L, 2030L, 2040L))
  expect_identical(energyRt:::.lp_years(getHorizon(s)),
                   c(2020L, 2025L, 2030L, 2040L))
  expect_identical(s@misc$base_year$mode, "together")
  expect_identical(s@misc$base_year$capacity, "fixed")

  # Those years are OBSERVED, so their total capacity is data, not a
  # decision: nothing is built in any year up to the mark. That is what keeps
  # a past year from building its way out of the fleet being calibrated --
  # the price of leaving history in the LP.
  #
  # The pin is a CONSTRAINT over those years, not `ncap.up = 0` in the
  # capacity tables: a bound there is a series, and `pTechNewCap`'s upper
  # bound carries forward, which turned the pin into a permanent ban.
  pinned <- as.integer(s@misc$base_year$pin$years)
  expect_true(all(c(2020L, 2025L) %in% pinned))
  expect_false(any(c(2030L, 2040L) %in% pinned))
  # and the capacity tables are untouched
  up <- s@model@data$byrepo@data$NEW@capacity
  expect_false(any(!is.na(up$ncap.up) & up$ncap.up == 0))
})


test_that("the base year may be left free with the projection", {
  mk <- function() .baseyear_model(newHorizon(intervals = .baseyear_iv(),
                                        base_year = 2025, name = "h25"))
  expect_output(
    s <- interpolate_model(mk(), name = "BY_prjf",
                           base_year_capacity = "free"),
    "base year: 2025, included, capacity not fixed")
  expect_identical(s@misc$base_year$capacity, "free")
  # untouched: the caller owns the consequence
  expect_identical(mk()@data$byrepo@data$NEW@capacity,
                   s@model@data$byrepo@data$NEW@capacity)
})


test_that("a named process is left free despite the pin", {
  mk <- function() .baseyear_model(newHorizon(intervals = .baseyear_iv(),
                                        base_year = 2025, name = "h25"))
  s <- suppressMessages(interpolate_model(mk(), name = "BY_prjr",
                                          base_year_relax = "NEW"))
  expect_identical(s@misc$base_year$relax, "NEW")
  # NEW keeps its freedom, OLD does not
  expect_identical(mk()@data$byrepo@data$NEW@capacity,
                   s@model@data$byrepo@data$NEW@capacity)
  old <- s@model@data$byrepo@data$OLD@capacity
  expect_true(all(old$ncap.up[as.integer(old$year) == 2025L] == 0))
})


test_that("a source that holds no base-year solution is refused", {
  mk <- function() .baseyear_model(newHorizon(intervals = .baseyear_iv(),
                                        base_year = 2025, name = "h25"))
  unsolved <- suppressMessages(interpolate_model(
    .baseyear_model(newHorizon(intervals = .baseyear_iv(), name = "hfull")), name = "BY_full"))
  expect_error(
    suppressMessages(interpolate_model(mk(), name = "BY_prju",
                                       base_year_scenario = unsolved)),
    "no base-year solution")

  expect_error(
    suppressMessages(interpolate_model(mk(), name = "BY_prjb",
                                       base_year_scenario = 42)),
    "must be a scenario")
})


test_that("the link survives a save and names a stale source", {
  skip_if_no_solver()
  mk <- function() .baseyear_model(newHorizon(intervals = .baseyear_iv(),
                                        base_year = 2025, name = "h25"))
  scen_BY <- .baseyear_solved(mk(), "BY_solves")
  s <- suppressMessages(interpolate_model(mk(), name = "BY_prjs",
                                          base_year_scenario = scen_BY))
  s <- suppressMessages(save_scenario(s, verbose = FALSE))

  mf <- yaml::read_yaml(fp(s@path, "scenario.yml"))
  expect_identical(as.integer(mf$base_year$year), 2025L)
  expect_identical(as.integer(mf$base_year$history), 2020L)
  expect_identical(mf$base_year$scenario, "BY_solves")
  expect_true(nzchar(mf$base_year$hash))

  link <- energyRt:::.baseyear_link_of(s)
  expect_identical(link$year, 2025L)
  expect_false(energyRt:::.baseyear_link_stale(link, s))

  # a link whose recorded answer is not the one the source now holds
  link$hash <- "not-the-hash"
  expect_true(energyRt:::.baseyear_link_stale(link, s))
})


test_that("getData(base_year = TRUE) labels its source and shows vObjective", {
  skip_if_no_solver()
  mk <- function() .baseyear_model(newHorizon(intervals = .baseyear_iv(),
                                        base_year = 2025, name = "h25"))
  scen_BY <- .baseyear_solved(mk(), "BY_solveg")
  s <- suppressMessages(interpolate_model(mk(), name = "BY_prjg",
                                          base_year_scenario = scen_BY))
  s <- suppressMessages(save_scenario(s, verbose = FALSE))
  s <- suppressMessages(solve_scenario(s, solver = solver_options$glpk,
                                       verbose = FALSE))

  own <- getData(s, "vTechCap", merge = TRUE)
  expect_false("source" %in% names(own))
  expect_false(any(as.integer(own$year) == 2025L))

  both <- suppressWarnings(getData(s, "vTechCap", merge = TRUE,
                                   base_year = TRUE))
  expect_true("source" %in% names(both))
  expect_setequal(unique(both$source), c("solved", "base"))
  expect_true(any(as.integer(both$year) == 2025L &
                    both$source == "base"))
  expect_true(all(both$source[as.integer(both$year) > 2025L] == "solved"))

  # Asking for the base year is asking to see its cost, so both objectives
  # come back -- but they are separate optimisations, one undiscounted year
  # against a discounted multi-period total, so the warning says they must
  # not be summed and `source` is what keeps them apart.
  expect_warning(
    obj <- getData(s, "vObjective", merge = TRUE, base_year = TRUE),
    "do not sum into a system cost")
  expect_setequal(unique(obj$source), c("solved", "base"))

  # a scenario recording no base year says so rather than inventing one
  plain <- suppressMessages(save_scenario(suppressMessages(interpolate_model(
    .baseyear_model(newHorizon(intervals = .baseyear_iv(), name = "hfull")),
    name = "BY_fullg")), verbose = FALSE))
  expect_warning(getData(plain, "pDemand", merge = TRUE, base_year = TRUE),
                 "records no base year")
})

# --------------------------------------------------------------------------- #
# A period year that belongs to no interval is modelled by nothing, which is a
# legitimate snapshot horizon and also what a mistyped interval table looks
# like. It is reported, not refused.
# --------------------------------------------------------------------------- #

test_that("newHorizon() warns about period years no interval covers", {
  expect_warning(
    h <- newHorizon(intervals = data.frame(
      start = c(2025, 2030, 2040, 2050),
      mid   = c(2025, 2030, 2040, 2050),
      end   = c(2025, 2030, 2040, 2050))),
    "belong to no interval")
  # built anyway, and the runs are named rather than every year listed
  expect_equal(nrow(h@intervals), 4L)
  w <- tryCatch(newHorizon(intervals = data.frame(
      start = c(2025, 2030, 2040, 2050),
      mid   = c(2025, 2030, 2040, 2050),
      end   = c(2025, 2030, 2040, 2050))),
    warning = function(e) conditionMessage(e))
  expect_match(w, "2026-2029")
  expect_match(w, "22 of 26")
})

test_that("a horizon whose intervals cover the period is silent", {
  expect_silent(newHorizon(2025:2050))
  expect_silent(newHorizon(2020:2030, c(1, 2, 5, 10)))
  expect_silent(newHorizon(intervals = data.frame(
    start = c(2025, 2026, 2036),
    mid   = c(2025, 2030, 2040),
    end   = c(2025, 2035, 2045))))
})

# A ledger is solved against the model it came from. Carried into a SUBSET of
# that model it still holds the regions the cut removed, and writing their
# capacity back used to surface much later as "references undeclared
# region(s)" -- the right error from the wrong place.
test_that("a carried ledger is narrowed to the model's regions", {
  testthat::skip_if_not_installed("geoscales")
  gs <- geoscales::geoscale_from_leaftable(
    data.frame(nation = "NAT", grp = "G1", region = c("R1", "R2"),
               km2 = c(1, 1)),
    geoframes = c("nation", "grp", "region"), key = "region", name = "bl")
  cal <- newCalendar(timetable = make_timetable(
    struct = list(ANNUAL = "ANNUAL", SEASON = c("WIN", "SUM"))),
    name = "bl_cal")
  mod <- setGeoscale(newModel("bl", calendar = cal, region = "R1",
    horizon = newHorizon(c(2025, 2030), intervals = 5), discount = 0,
    repo = newRepository("bl_repo",
      newCommodity("ELC", timeframe = "SEASON"),
      newTechnology("ECOA", output = list(comm = "ELC"),
        capacity = data.frame(region = "R1", stock = 10),
        invcost = data.frame(invcost = 1000),
        olife = data.frame(olife = 30), cap2act = 1))),
    geoscales::filter_geoscale(gs, "region", "R1"))
  led <- structure(list(
    newcap = tibble::tibble(family = "tech", proc = "ECOA",
      region = c("R1", "R2"), vintage = 2025L, cap = c(7, 9), olife = 30),
    retnew = tibble::tibble(family = character(), proc = character(),
      region = character(), vintage = integer(), cap = numeric(),
      ret_year = integer()),
    retstock = tibble::tibble(family = character(), proc = character(),
      region = character(), amount = numeric(), ret_year = integer()),
    sup_use = tibble::tibble()), class = "carry_ledger")
  out <- .baseyear_carry_newcap(mod, led, newHorizon(c(2025, 2030), intervals = 5),
                          verbose = FALSE)
  cap <- getObject(out, class = "technology")[["ECOA"]]@capacity
  # only the kept region is written, and it gained the carried capacity
  expect_setequal(as.character(cap$region), "R1")
  expect_true(all(cap$stock == 17))
  # the rows left out are named when the call is verbose
  expect_output(.baseyear_carry_newcap(mod, led,
    newHorizon(c(2025, 2030), intervals = 5), verbose = TRUE),
    "does not declare")
})

# --------------------------------------------------------------------------- #
# A bound binds only the variants its key names. A vintaged or clustered
# process whose `ncap.up` row names one vintage leaves every other vintage
# free to be built -- which is how an observed year built 980 GW of capacity
# while reporting that 72 processes had been pinned.

.baseyear_vin_model <- function() {
  newModel("BY_vin", region = "R1", discount = 0.05, calendar = .baseyear_cal(),
    horizon = newHorizon(intervals = .baseyear_iv(), base_year = 2025, name = "hv"),
    repo = newRepository("vrepo",
      newCommodity("ELC", timeframe = "SL"),
      newCommodity("GAS", timeframe = "ANNUAL"),
      newSupply("SUP", commodity = "GAS",
                supply = data.frame(region = "R1", cost = 15)),
      newTechnology("TV", input = list(comm = "GAS"),
        output = list(comm = "ELC"),
        ceff = data.frame(comm = "GAS", cinp2use = 1),
        # the shipped shape: one bound, scoped to a single vintage
        capacity = data.frame(vintage = "2020", year = 2025L,
                              stock = 40, ncap.up = 0),
        vintage = data.frame(vintage = c("2020", "2025"),
                             start = c(2020L, 2025L), olife = c(30L, 30L)),
        invcost = list(invcost = 900), cap2act = 1),
      newDemand("DEM", commodity = "ELC",
        demand = data.frame(region = "R1",
                            year = c(2025L, 2030L, 2040L),
                            demand = c(35, 60, 80)))))
}

# the map is the evidence: a bound exists only where the parameter is
# populated, so a missing entry is an unbounded column, not a loose one
.baseyear_ncap_up_map <- function(scen) {
  m <- scen@modInp@parameters[["mTechNewCapUp"]]
  if (is.null(m)) return(data.frame())
  as.data.frame(energyRt:::get_lazy_data(m, slot = "data"))
}

test_that("the pin covers every variant, not the one a row names", {
  mod <- .baseyear_vin_model()
  pin <- suppressMessages(interpolate_model(mod, name = "BY_vin_pin"))
  # The constraint names the objects it sums, so a vintage-keyed row cannot
  # leave its siblings free the way a vintage-keyed BOUND did.
  expect_true(all(c("TV_VIN2020", "TV_VIN2025") %in%
                    pin@misc$base_year$pin$objects))
})


test_that("the pin leaves a narrower declared bound alone", {
  mod <- .baseyear_vin_model()
  # a declared ceiling that would otherwise allow a build
  cp <- mod@data$vrepo@data$TV@capacity
  cp$ncap.up <- 999
  mod@data$vrepo@data$TV@capacity <- cp

  pin <- suppressMessages(interpolate_model(mod, name = "BY_vin_ovr"))
  # The pin writes no bound, so the author's own ceiling survives -- the data
  # route wrote a blank-key zero, which is the BROADER row and overrode it.
  v <- as.data.frame(energyRt:::get_lazy_data(
    pin@modInp@parameters[["pTechNewCap"]], slot = "data"))
  # the shared base takes no build of its own
  pv <- pin@modInp@sets$variant
  v <- v[as.integer(v$year) == 2025L & v$type == "up" &
           !v$tech %in% pv$name[pv$role %in% "base"], ]
  expect_true(all(v$value == 999))
  # and the object is still pinned, by the constraint
  expect_true(any(grepl("^TV", pin@misc$base_year$pin$objects)))
})


test_that("a forced build in an observed year is kept, not deleted", {
  mod <- .baseyear_vin_model()
  # `ncap.fx` at the base year is a calibration statement -- this much was
  # built -- so the pin steps aside for it. The data route set it to NA.
  cp <- mod@data$vrepo@data$TV@capacity
  # the fixture ships `ncap.up = 0` on this row; a forced build replaces it,
  # and keeping both would be a contradiction the bounds check refuses
  cp$ncap.up <- NA_real_
  cp$ncap.fx <- 3
  mod@data$vrepo@data$TV@capacity <- cp

  pin <- suppressMessages(interpolate_model(mod, name = "BY_vin_force"))
  p <- pin@misc$base_year$pin
  # The pin runs on the EXPANDED variants, and the forced row is keyed to the
  # 2020 vintage -- so that one is excused and its sibling stays pinned. A
  # forced build on one vintage does not free the others.
  expect_true("TV_VIN2020" %in% p$forced)
  expect_false("TV_VIN2020" %in% p$objects)
  expect_true("TV_VIN2025" %in% p$objects)
  # the declaration reaches the LP
  v <- as.data.frame(energyRt:::get_lazy_data(
    pin@modInp@parameters[["pTechNewCap"]], slot = "data"))
  expect_true(any(v$value == 3))
})


# The pin gives way to a constraint that asks for a build in a pinned year,
# however the constraint names the object, and to no other.
.baseyear_cns_model <- function() {
  mod <- .baseyear_model(newHorizon(intervals = .baseyear_iv(),
                                    base_year = 2025, name = "h25"))
  d <- mod@data$byrepo@data$DEM@demand
  d$demand[d$year <= 2025] <- 5   # the declared stock serves these years
  mod@data$byrepo@data$DEM@demand <- d
  mod
}

.baseyear_cns <- function(..., eq = ">=", rhs = 12,
                          for.each = data.frame(year = 2025L), mult = 1,
                          variable = "vTechNewCap") {
  newConstraint("ASK", eq = eq, rhs = rhs, for.each = for.each,
                x = list(variable = variable, mult = mult, ...))
}

test_that("a build that a constraint asks for in a pinned year is left to it", {
  mod <- .baseyear_cns_model()
  pin <- function(cn, ...) suppressMessages(interpolate_model(
    mod, cn, ..., name = "BY_ask", verbose = FALSE))@misc$base_year$pin
  new <- list(tech = "NEW")
  asks <- list(
    name = .baseyear_cns(for.sum = new),
    regex = .baseyear_cns(process_ = "^NE"),
    each = .baseyear_cns(for.each = data.frame(year = 2025L, tech = "NEW")),
    minus = .baseyear_cns(for.sum = new, mult = -1, eq = "<=", rhs = -12),
    sum = .baseyear_cns(for.sum = list(tech = "NEW", year = 2025L),
                        for.each = data.frame(region = "R1")))
  for (k in names(asks)) {
    p <- pin(asks[[k]])
    expect_identical(p$claimed, "NEW", info = k)
    expect_identical(p$objects, "OLD", info = k)
  }
  p <- pin(.baseyear_cns(proframe = list(flow = "ElectricityPlants")))
  expect_setequal(p$claimed, c("NEW", "OLD"))

  # zero satisfies these, or they say nothing about the pinned years
  quiet <- list(
    cap = .baseyear_cns(for.sum = new, eq = "<=", rhs = 500),
    later = .baseyear_cns(for.sum = new, for.each = data.frame(year = 2030L)),
    all_years = .baseyear_cns(for.sum = new,
                              for.each = data.frame(region = "R1")),
    other = .baseyear_cns(variable = "vTechAct", eq = "<=", rhs = 500,
                          for.each = data.frame(year = 2040L, tech = "NEW")))
  for (k in names(quiet)) {
    p <- pin(quiet[[k]])
    expect_length(p$claimed, 0L)
    expect_setequal(p$objects, c("NEW", "OLD"))
  }
})

test_that("a scenario on a base gives way to the constraint too", {
  skip_if_no_solver()
  mod <- .baseyear_cns_model()
  base <- suppressMessages(interpolate_model(mod, name = "BY_askb",
                                             verbose = FALSE))
  run <- function(...) suppressMessages(interpolate_model(
    mod, ..., name = "BY_askd", verbose = FALSE))
  ask <- .baseyear_cns(for.sum = list(tech = "NEW"))
  on_base <- run(ask, base = base)
  expect_identical(on_base@misc$base_year$pin$claimed, "NEW")
  expect_identical(on_base@misc$base_year$mode, "together")
  solve <- function(s) suppressWarnings(suppressMessages(solve_scenario(
    s, solver = solver_options$glpk, verbose = FALSE)))
  s <- solve(on_base)
  expect_true(s@status$optimal)
  d <- as.data.frame(getData(s, "vTechNewCap", merge = TRUE, year = 2025))
  expect_equal(sum(d$value), 12)
  expect_equal(getData(s, "vObjective", merge = TRUE)$value,
               getData(solve(run(ask)), "vObjective", merge = TRUE)$value)
})


test_that("together mode freezes retirement as well as investment", {
  # total capacity, not investment alone: with retirement endogenous the LP
  # can shrink an observed fleet instead of growing it
  mod <- .baseyear_model(newHorizon(intervals = .baseyear_iv(), base_year = 2025,
                              name = "h25"))
  s <- suppressMessages(interpolate_model(mod, name = "BY_tog_ret"))
  expect_false(any(grepl("^vTechRetCap$", names(s@modInp@parameters))))
  ret <- s@modInp@parameters[["mTechRetireNewCap"]] %||%
    s@modInp@parameters[["mvTechRetiredNewCap"]]
  if (!is.null(ret)) {
    d <- as.data.frame(energyRt:::get_lazy_data(ret, slot = "data"))
    expect_true(!nrow(d) || !any(as.integer(d$year) == 2025L))
  }
})

# --------------------------------------------------------------------------- #
# A derived scenario re-enters interpolate_model() through
# .interpolate_on_base(), where `base` is no longer in scope. Without the
# base's recorded treatment being carried over, `base_year_scenario` defaults
# to NULL there and the derived scenario solves the base year WITH the
# projection -- splitting one way for REF and the other for everything built
# on it.

test_that("a derived scenario inherits its base's base-year mode", {
  mk <- function() .baseyear_model(newHorizon(intervals = .baseyear_iv(),
                                        base_year = 2025, name = "h25"))
  ref <- suppressMessages(interpolate_model(mk(), name = "BY_dref",
                                            horizon_segment = "projection"))
  expect_identical(ref@misc$base_year$mode, "separate")

  # a SAMPLED calendar is what routes this through the re-entering path
  cal2 <- newCalendar(timetable = make_timetable(
    struct = list(ANNUAL = "ANNUAL", SL = sprintf("s%02d", 1:2))),
    name = "bycal2")
  sub <- suppressMessages(interpolate_model(
    mk(), name = "BY_dsub", base = ref, calendar = cal2))

  expect_identical(sub@misc$base_year$mode, "separate")
  expect_identical(solved_years_of <- energyRt:::.lp_years(getHorizon(sub)),
                   c(2030L, 2040L))
  expect_false(any(as.integer(sub@modInp@sets$year) == 2025L))
})


test_that("the split is idempotent for a horizon that arrives split", {
  # a derived call that inherits its base's settings gets the projection half
  # already; splitting it again returns NULL and must not be treated as a
  # failure to split
  h <- newHorizon(intervals = .baseyear_iv(), base_year = 2025, name = "hidem")
  hh <- suppressMessages(energyRt:::.baseyear_split(h))
  expect_null(energyRt:::.baseyear_split(hh$main))
  expect_identical(energyRt:::.lp_years(hh$main), c(2030L, 2040L))
})


# --- segment: which part of a marked horizon becomes the LP ----------------- #
# `segment` replaces inferring the treatment from whether a base-year source
# was passed. It maps onto .lp_years()'s three branches: "base_year" ->
# solve_part "by", "projection" -> "main", "full" -> unset. Unset, it is
# inferred exactly as before, so `base = ` keeps its meaning.

test_that("segment selects the LP's years and records the mode", {
  mod <- .baseyear_model(newHorizon(intervals = .baseyear_iv(), base_year = 2025,
                              name = "h25"))

  scen_BY <- suppressMessages(interpolate_model(mod, name = "seg_BY",
                                             segment = "base_year"))
  expect_identical(sort(as.integer(scen_BY@modInp@sets$year)), 2025L)
  expect_identical(scen_BY@misc$base_year$mode, "base")
  # the horizon still describes every milestone it is about
  expect_identical(sort(as.integer(scen_BY@settings@horizon@intervals$mid)),
                   c(2020L, 2025L, 2030L, 2040L))
  expect_identical(energyRt:::.solve_part(scen_BY@settings@horizon), "by")
  expect_identical(scen_BY@misc$base_year$history, 2020L)

  s_prj <- suppressMessages(interpolate_model(mod, name = "seg_prj",
                                              segment = "projection"))
  expect_identical(sort(as.integer(s_prj@modInp@sets$year)), c(2030L, 2040L))
  expect_identical(s_prj@misc$base_year$mode, "separate")

  s_full <- suppressMessages(interpolate_model(mod, name = "seg_full",
                                               segment = "full"))
  expect_identical(sort(as.integer(s_full@modInp@sets$year)),
                   c(2020L, 2025L, 2030L, 2040L))
  expect_identical(s_full@misc$base_year$mode, "together")
})

test_that("an unset segment is inferred from base_year_scenario, as before", {
  mod <- .baseyear_model(newHorizon(intervals = .baseyear_iv(), base_year = 2025,
                              name = "h25"))
  # no source -> the whole horizon in one LP
  s <- suppressMessages(interpolate_model(mod, name = "seg_inf_full"))
  expect_identical(s@misc$base_year$mode, "together")

  # a source -> this LP is the projection. The source is only resolved for
  # the carry, so a ledger carrying no capacity still exercises the branch.
  s2 <- suppressMessages(interpolate_model(
    mod, name = "seg_inf_prj",
    base_year_scenario = structure(list(newcap = NULL),
                                   class = "carry_ledger")))
  expect_identical(s2@misc$base_year$mode, "separate")
  expect_identical(sort(as.integer(s2@modInp@sets$year)), c(2030L, 2040L))
})

test_that("segment and a base-year source may not contradict each other", {
  mod <- .baseyear_model(newHorizon(intervals = .baseyear_iv(), base_year = 2025,
                              name = "h25"))
  expect_error(
    suppressMessages(interpolate_model(mod, name = "seg_x", segment = "full",
                                       base_year_scenario = "somewhere")),
    "contradict")
  expect_error(
    suppressMessages(interpolate_model(mod, name = "seg_x2",
                                       segment = "base_year",
                                       base_year_scenario = "somewhere")),
    "contradict")
})

test_that("horizon_segment is the spelling, segment still works", {
  mod <- .baseyear_model(newHorizon(intervals = .baseyear_iv(), base_year = 2025,
                              name = "h25"))
  a <- suppressMessages(interpolate_model(mod, name = "hs_a",
                                          segment = "base_year"))
  b <- suppressMessages(interpolate_model(mod, name = "hs_b",
                                          horizon_segment = "base_year"))
  expect_identical(b@modInp@sets$year, a@modInp@sets$year)
  expect_identical(b@misc$base_year$mode, a@misc$base_year$mode)

  # both named is no error while they agree; disagreeing is refused rather
  # than resolved, since either could be the one meant
  expect_s4_class(suppressMessages(interpolate_model(
    mod, name = "hs_both", segment = "base_year",
    horizon_segment = "base_year")), "scenario")
  expect_error(
    suppressMessages(interpolate_model(mod, name = "hs_x", segment = "full",
                                       horizon_segment = "base_year")),
    "disagree")
})

test_that("a segment needs the horizon to mark a base year", {
  mod <- .baseyear_model(newHorizon(intervals = .baseyear_iv(), name = "nomark"))
  expect_error(
    suppressMessages(interpolate_model(mod, name = "seg_nomark",
                                       segment = "base_year")),
    "mark a base year")
  # an unmarked horizon is unaffected when nothing is asked for
  expect_s4_class(suppressMessages(
    interpolate_model(mod, name = "seg_nomark_ok")), "scenario")
})

# A base year solved by the staged route, kept, and handed to a projection:
# as the object, as the loaded object, by name, by name and run, by folder.
.baseyear_presolved_project <- function(env = parent.frame()) {
  root <- gsub("[\\/]+", "/", file.path(tempdir(), "by-presolved"))
  unlink(root, recursive = TRUE)
  old <- suppressMessages(create_project(root, verbose = FALSE))
  expr <- bquote({
    old <- .(old)
    set_registry_file(old$registry_file)
    set_scenarios_path(old$scenarios_path)
    set_models_path(old$models_path)
    set_repositories_path(old$repositories_path)
    set_datasets_path(old$datasets_path)
    set_reports_path(old$reports_path)
    set_levcost_cache_path(old$levcost_cache_path)
    set_project_root(old$project_root)
    options::opt_set("ondisk", old$ondisk, env = "energyRt")
  })
  do.call(on.exit, list(expr, add = TRUE), envir = env)
  invisible(root)
}

test_that("a pre-solved base year is carried however it is handed over", {
  skip_if_no_solver()
  .baseyear_presolved_project()
  mk <- function() .baseyear_model(newHorizon(intervals = .baseyear_iv(),
                                        base_year = 2025, name = "h25"))
  scen_BY <- suppressMessages(interpolate_model(
    mk(), name = "BY_staged", horizon_segment = "base_year",
    base_year_capacity = "free", ondisk = FALSE, verbose = FALSE))
  scen_BY <- suppressMessages(solve_scenario(scen_BY, solver = solver_options$glpk,
                                        verbose = FALSE))
  expect_true(isTRUE(scen_BY@status$optimal))
  scen_BY <- suppressMessages(save_scenario(scen_BY, verbose = FALSE))

  carried <- function(src, nm) {
    s <- suppressMessages(interpolate_model(mk(), name = nm, ondisk = FALSE,
                                            base_year_scenario = src,
                                            verbose = FALSE))
    cap <- as.data.frame(s@model@data$byrepo@data$NEW@capacity)
    cap <- cap[!is.na(cap$stock), c("year", "stock"), drop = FALSE]
    cap <- cap[order(cap$year), , drop = FALSE]
    rownames(cap) <- NULL
    list(cap = cap, link = s@misc$base_year)
  }
  ref <- carried(scen_BY, "pj_obj")
  expect_true(nrow(ref$cap) >= 1L)
  expect_true(nzchar(ref$link$hash))

  loaded <- suppressMessages(load_scenario(scen_BY@path, env = NULL,
                                           verbose = FALSE))
  for (case in list(
    list(loaded, "pj_loaded"),
    list("BY_staged", "pj_name"),
    list(paste0("BY_staged/", scen_BY@misc$run), "pj_run"),
    list(scen_BY@path, "pj_path"))) {
    got <- carried(case[[1]], case[[2]])
    expect_equal(got$cap, ref$cap, info = case[[2]])
    expect_identical(got$link$hash, ref$link$hash, info = case[[2]])
  }

  # one line says where the base year comes from and what it brings
  said <- utils::capture.output(interpolate_model(
    mk(), name = "pj_said", ondisk = FALSE, base_year_scenario = "BY_staged",
    verbose = TRUE))
  about <- grep("^base year:.*presolved", said, value = TRUE)
  expect_length(about, 1L)
  expect_false(any(grepl("not optimised|carried into|carried forward", said)))
  expect_match(about, "base year: 2025, presolved (BY_staged), excluded", fixed = TRUE)
})

test_that("a source named without a solution in it is an error", {
  .baseyear_presolved_project()
  mk <- function() .baseyear_model(newHorizon(intervals = .baseyear_iv(),
                                        base_year = 2025, name = "h25"))
  unsolved <- suppressMessages(interpolate_model(
    mk(), name = "BY_unsolved", horizon_segment = "base_year",
    ondisk = FALSE, verbose = FALSE))
  expect_error(
    suppressMessages(interpolate_model(mk(), name = "pj_none", ondisk = FALSE,
                                       base_year_scenario = unsolved,
                                       verbose = FALSE)),
    "no base-year solution")
  # the projection alone, from the declared stock, is still there to ask for
  expect_output(
    interpolate_model(mk(), name = "pj_stock", ondisk = FALSE,
                      horizon_segment = "projection", verbose = TRUE),
    "base year: 2025, excluded, not presolved, declared stock used")
})

test_that("a solved projection is not a base-year source", {
  skip_if_no_solver()
  .baseyear_presolved_project()
  mk <- function() suppressWarnings(.baseyear_model(
    newHorizon(intervals = .baseyear_iv(), base_year = 2025, name = "h25")))
  pj <- suppressMessages(interpolate_model(
    mk(), name = "pj_src", horizon_segment = "projection", ondisk = FALSE,
    verbose = FALSE))
  pj <- suppressMessages(solve_scenario(pj, solver = solver_options$glpk,
                                        verbose = FALSE))
  expect_true(isTRUE(pj@status$optimal))
  expect_error(
    suppressMessages(interpolate_model(mk(), name = "pj_on_pj", ondisk = FALSE,
                                       base_year_scenario = pj,
                                       verbose = FALSE)),
    "no base-year solution")
})

test_that("the folder name marks the segment a scenario solves", {
  h <- suppressWarnings(newHorizon(intervals = .baseyear_iv(), base_year = 2025,
                                   name = "h25"))
  hh <- suppressWarnings(energyRt:::.baseyear_split(h))
  # the halves keep the horizon's own name: the mark is in the folder name
  expect_identical(as.character(hh$baseyear@name), "h25")
  expect_identical(as.character(hh$main@name), "h25")
  part <- energyRt:::.horizon_dir_part
  expect_identical(part(hh$baseyear), "BY2025")
  expect_identical(part(hh$main), c("h25", "plan"))
  expect_identical(part(h), "h25")
  # a horizon not split yet is named from the segment asked for
  expect_identical(part(h, "base_year"), "BY2025")
  expect_identical(part(h, "projection"), c("h25", "plan"))
  expect_identical(part(h, "full"), "h25")
  dn <- energyRt:::.scenario_dir_name
  expect_identical(dn("S_BY", "M", "cal", part(hh$baseyear)), "S_BY-M-cal-BY2025")
  expect_identical(dn("BY2025", "M", "cal", part(hh$baseyear)), "BY2025-M-cal")
  expect_identical(dn("REF", "M", "cal", part(hh$main)), "REF-M-cal-h25-plan")
  # no base year marked: the horizon name alone, whatever is asked
  h0 <- suppressWarnings(newHorizon(intervals = .baseyear_iv(), name = "h0"))
  expect_identical(part(h0, "projection"), "h0")
})

test_that("an infeasible verdict names a pinned base year", {
  hint <- energyRt:::.baseyear_infeasible_hint
  s <- new("scenario")
  expect_identical(hint(s, "the solver reported Infeasible"), "")
  s@misc$base_year <- list(capacity = "fixed", pin = list(years = 2025L),
                           relax = character())
  h <- hint(s, "the solver reported Infeasible")
  expect_match(h, "capacity of 2025 is fixed at the declared stock")
  expect_match(h, "base_year_relax")
  # another verdict, a free base year, or no pinned year: nothing to add
  expect_identical(hint(s, "the model is UNBOUNDED"), "")
  s@misc$base_year$capacity <- "free"
  expect_identical(hint(s, "the model is INFEASIBLE"), "")
  s@misc$base_year <- list(capacity = "fixed", pin = NULL)
  expect_identical(hint(s, "the model is INFEASIBLE"), "")
})
