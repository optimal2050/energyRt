# Regression test for user-defined `constraint` objects.
#
# A `constraint` added to the model must be compiled by ob2mi("constraint")
# (run after the mapping pipeline in interp_mod) into the solver-agnostic
# GAMS-string IR (`scen@modInp@user_constraints`) plus its supporting pCns*/mCns*
# parameters, and must translate to each backend. This is solver-independent:
# it exercises the pure-R IR translators, so no Julia/Python/GLPK binary is
# needed (mirrors the catalog-skip pattern of the mapping-engine tests).

test_that("a custom constraint compiles to IR and translates to all backends", {
  skip_if_no_fixtures()
  env <- .mapping_fixture_env()
  mod <- env$tm_core()

  yrs <- sort(unique(as.integer(mod@config@horizon@intervals$mid)))
  # Upper bound on total new technology capacity per year, summed over all
  # technologies and regions. defVal RHS is large => never binding; the point
  # is that it COMPILES and TRANSLATES, not that it changes the solution.
  cns <- newConstraint(
    name = "MAXNEWCAP",
    eq = "<=",
    for.each = data.frame(year = yrs),
    term1 = list(variable = "vTechNewCap"),
    rhs = data.frame(year = yrs, rhs = 1e6),
    defVal = 1e6
  )
  mod <- add(mod, cns)

  scen <- suppressWarnings(suppressMessages(
    interpolate_model(mod, name = "uc", ondisk = FALSE)
  ))

  # IR present and well-formed
  expect_true("MAXNEWCAP" %in% names(scen@modInp@user_constraints))
  eq <- scen@modInp@user_constraints[["MAXNEWCAP"]]$equation
  expect_match(eq, "eqCnsMAXNEWCAP")
  expect_match(eq, "vTechNewCap")
  expect_match(eq, "=l=", fixed = TRUE) # "<=" renders as GAMS =l=

  # supporting for-each membership map built
  expect_true("mCnsForEachMAXNEWCAP" %in% names(scen@modInp@parameters))

  # translates to each backend (pure-R translators; no solver binary needed)
  translators <- list(
    GLPK  = .equation.from.gams.to.glpk,
    JuMP  = .equation.from.gams.to.julia,
    Pyomo = .equation.from.gams.to.pyomo
  )
  for (nm in names(translators)) {
    out <- paste(translators[[nm]](eq), collapse = "\n")
    expect_true(nzchar(out), info = nm)
    # The constraint name appears per-backend either as the equation name
    # (eqCnsMAXNEWCAP, GLPK/Pyomo) or via its for-each map (mCnsForEachMAXNEWCAP,
    # JuMP @constraint), so assert on the constraint name itself.
    expect_match(out, "MAXNEWCAP", info = nm)
    expect_match(out, "vTechNewCap", info = nm)
  }
})

test_that("a constraint with only `defVal` (no rhs data.frame) uses it as a constant RHS", {
  skip_if_no_fixtures()
  env <- .mapping_fixture_env()
  mod <- env$tm_core()

  yrs <- sort(unique(as.integer(mod@config@horizon@intervals$mid)))
  cns <- newConstraint(
    name = "MAXINV2",
    eq = "<=",
    for.each = data.frame(year = yrs),
    term1 = list(variable = "vTechNewCap"),
    defVal = 500 # no `rhs` data.frame -> constant RHS from defVal
  )
  mod <- add(mod, cns)

  scen <- suppressWarnings(suppressMessages(
    interpolate_model(mod, name = "dv", ondisk = FALSE)
  ))
  eq <- scen@modInp@user_constraints[["MAXINV2"]]$equation
  expect_match(eq, "=l= 500", fixed = TRUE) # defVal becomes the literal RHS
  # no pCnsRhs parameter is built for a constant RHS
  expect_false("pCnsRhsMAXINV2" %in% names(scen@modInp@parameters))
})

test_that("a summand `timeframe` restricts the variable to that timeslice level (retires *RY)", {
  skip_if_no_fixtures()
  env <- .mapping_fixture_env()

  build <- function(tf) {
    mod <- env$tm_core() # calendar: ANNUAL + 4 seasons
    yrs <- sort(unique(as.integer(mod@config@horizon@intervals$mid)))
    cns <- newConstraint(
      name = "TFLIM", eq = "<=",
      for.each = data.frame(year = yrs),
      term1 = list(variable = "vOutTot", timeframe = tf),
      defVal = 1e6
    )
    mod <- add(mod, cns)
    suppressWarnings(suppressMessages(interpolate_model(mod, name = "tf", ondisk = FALSE)))
  }
  timeslice_map_values <- function(scen) {
    m <- grep("^mCnsTFLIM_", names(scen@modInp@parameters), value = TRUE)
    expect_length(m, 1)
    sort(unique(unlist(get_data_slot(scen@modInp@parameters[[m]]))))
  }
  seasons <- sort(env$tm_core()@config@calendar@timeframes$SEASON)

  # ANNUAL -> the variable is taken only at the single ANNUAL timeslice
  expect_identical(timeslice_map_values(build("ANNUAL")), "ANNUAL")

  # SEASON -> only the season timeslices (no ANNUAL => no cross-level double count)
  vs <- timeslice_map_values(build("SEASON"))
  expect_false("ANNUAL" %in% vs)
  expect_identical(vs, seasons)

  # an unknown timeframe is reported clearly
  modx <- env$tm_core()
  yrs <- sort(unique(as.integer(modx@config@horizon@intervals$mid)))
  cx <- newConstraint(
    name = "TFBAD", eq = "<=", for.each = data.frame(year = yrs),
    term1 = list(variable = "vOutTot", timeframe = "NOPE"), defVal = 1
  )
  modx <- add(modx, cx)
  expect_error(
    suppressWarnings(suppressMessages(interpolate_model(modx, name = "b", ondisk = FALSE))),
    "unknown timeframe"
  )
})

test_that("a single-value rhs is the constraint's value, not dropped", {
  term <- list(variable = "vTechNewCap", for.sum = list(tech = "T1"))
  # with a differing defVal: the rhs wins, with a warning
  expect_warning(c1 <- newConstraint("C1", eq = "<=", term1 = term, rhs = 100, defVal = 0),
                 "single value")
  expect_equal(c1@defVal, 100)
  expect_equal(nrow(c1@rhs), 0L)
  # without defVal: no advice warning, the rhs is the default
  expect_no_warning(c2 <- newConstraint("C2", eq = "<=", term1 = term, rhs = 5))
  expect_equal(c2@defVal, 5)
  # a one-element list and a one-cell data frame alike
  expect_equal(newConstraint("C3", eq = "<=", term1 = term, rhs = list(rhs = 7))@defVal, 7)
  expect_equal(newConstraint("C4", eq = "<=", term1 = term, rhs = data.frame(rhs = 8))@defVal, 8)
  # equal defVal: silent, and a zero stays a zero. `expect_equal()` would
  # pass against the retired 1e-20 placeholder as well -- 1e-20 is inside the
  # default tolerance of 0 -- so this is identity, which is the claim.
  expect_no_warning(c5 <- newConstraint("C5", eq = "<=", term1 = term, rhs = 0, defVal = 0))
  expect_identical(c5@defVal, 0)
  # a table rhs is untouched
  c6 <- newConstraint("C6", eq = "<=", term1 = term, rhs = data.frame(year = 2030L, rhs = 9), defVal = 0)
  expect_equal(c6@rhs$rhs, 9)
})

test_that("a constraint row no term reaches is dropped when it cannot bind, else refused", {
  # T1 can be built from 2030 only: vTechNewCap has no T1 tuple in 2025
  ELC <- newCommodity("ELC", unit = "MWh"); GAS <- newCommodity("GAS", unit = "MWh")
  SG <- newSupply("SG", commodity = "GAS", supply = data.frame(cost = 10))
  D <- newDemand("D", commodity = "ELC", demand = data.frame(year = c(2025, 2030, 2040), demand = 100))
  T0 <- newTechnology("T0", input = data.frame(comm = "GAS"), output = data.frame(comm = "ELC"),
                      ceff = data.frame(comm = "GAS", cinp2use = 0.5),
                      invcost = data.frame(invcost = 1000, wacc = 0.07), cap2act = 8760)
  T1 <- newTechnology("T1", input = data.frame(comm = "GAS"), output = data.frame(comm = "ELC"),
                      ceff = data.frame(comm = "GAS", cinp2use = 0.5),
                      vintage = data.frame(start = 2030L, olife = 30L),
                      invcost = data.frame(invcost = 900, wacc = 0.07), cap2act = 8760)
  mk <- function(cns) newModel("cns_empty", data = newRepository("r", ELC, GAS, SG, D, T0, T1, cns),
    region = "R1", calendar = en_calendars$annual,
    horizon = newHorizon(intervals = data.frame(start = c(2025, 2026, 2036), mid = c(2025, 2030, 2040),
                                                end = c(2025, 2035, 2045))))
  term <- list(variable = "vTechNewCap", for.sum = list(tech = "T1"))
  yrs <- data.frame(year = c(2025L, 2030L, 2040L))
  # <= 0: the 2025 row is dropped with a message, the others stay
  expect_output(s <- interpolate_model(mk(newConstraint("COFF", eq = "<=", for.each = yrs, term1 = term,
                                                         rhs = 0, defVal = 0)), name = "c1"),
                 "1 row\\(s\\) dropped.*year 2025")
  fe <- as.data.frame(get_data_slot(s@modInp@parameters$mCnsForEachCOFF))
  expect_equal(sort(fe$year), c(2030L, 2040L))
  # >= 5 cannot be met by an empty row: refused
  expect_error(interpolate_model(mk(newConstraint("CMIN", eq = ">=", for.each = yrs, term1 = term,
                                                  rhs = 5, defVal = 5)), name = "c2"),
               "cannot be met by zero")
  # a constraint empty in every row: refused
  expect_error(interpolate_model(mk(newConstraint("CNONE", eq = "<=", for.each = data.frame(year = 2025L),
                                                  term1 = term, rhs = 0, defVal = 0)), name = "c3"),
               "constrains nothing")
})

# ---------------------------------------------------------------------------
# Year-indexed coefficients and lag terms on a horizon with gaps
# (milestones 2025, 2030, 2035; the years between belong to no milestone)
# ---------------------------------------------------------------------------
.ucy_model <- function(...) {
  yrs <- c(2025L, 2030L, 2035L)
  mod <- newModel("ucy",
    repo = newRepository("ucy_repo",
      newCommodity("GAS", timeframe = "ANNUAL"),
      newSupply("SCHEAP", commodity = "GAS", supply = data.frame(cost = 1)),
      newSupply("SEXP", commodity = "GAS", supply = data.frame(cost = 5)),
      newDemand("DEM", commodity = "GAS", demand = data.frame(demand = 50))),
    calendar = newCalendar(
      timetable = make_timetable(struct = list(ANNUAL = "ANNUAL")),
      name = "ucy_cal"),
    region = "R1",
    horizon = newHorizon(intervals = data.frame(start = yrs, mid = yrs, end = yrs)),
    discount = 0)
  for (cn in list(...)) mod <- add(mod, cn)
  mod
}

.ucy_solve <- function(mod, name) {
  scen <- suppressMessages(suppressWarnings(
    interpolate_model(mod, name = name, overwrite = TRUE)))
  list(scen = scen, sol = suppressMessages(suppressWarnings(
    solve_scenario(scen, solver = solver_options$glpk, wait = TRUE,
                   tmp.del = TRUE, force = TRUE))))
}

test_that("a coefficient table by year holds the milestones only", {
  skip_if_no_solver()
  # 2 * cheap <= 60 in every year: 30 cheap + 20 expensive, 130 a year
  yrs <- c(2025L, 2030L, 2035L)
  r <- .ucy_solve(.ucy_model(newConstraint("WY", eq = "<=",
    for.each = data.frame(year = yrs),
    term1 = list(variable = "vSupOut", for.sum = list(sup = "SCHEAP"),
                 mult = data.frame(year = yrs, value = 2)),
    defVal = 60)), "ucy_w")
  m <- as.data.frame(get_data_slot(r$scen@modInp@parameters$pCnsMultWY_1))
  expect_setequal(as.integer(m$year), yrs)
  expect_true(isTRUE(r$sol@status$optimal))
  expect_equal(.fork_objective(r$sol), 3 * 130, tolerance = 1e-6)
})

test_that("a lag term reads the previous milestone", {
  skip_if_no_solver()
  # cheap(y) + cheap(previous milestone) <= 5 in 2030 and 2035, cheap(2025)
  # <= 10: cheap is 5, 0, 5 and the rest is expensive
  r <- .ucy_solve(.ucy_model(
    newConstraint("START", eq = "<=", for.each = data.frame(year = 2025L),
      term1 = list(variable = "vSupOut", for.sum = list(sup = "SCHEAP")),
      defVal = 10),
    newConstraint("PAIR", eq = "<=",
      for.each = data.frame(year = c(2030L, 2035L)),
      term1 = list(variable = "vSupOut", for.sum = list(sup = "SCHEAP")),
      term2 = list(variable = "vSupOut",
                   for.sum = list(sup = "SCHEAP", lag.year = TRUE), mult = 1),
      defVal = 5)), "ucy_l")
  eq <- r$scen@modInp@user_constraints$PAIR$equation
  expect_match(eq, "mMilestoneNext(yearp, year)", fixed = TRUE)
  expect_false(grepl("mMidMilestone", eq, fixed = TRUE))
  expect_true(isTRUE(r$sol@status$optimal))
  so <- as.data.frame(ff_solution_sum(r$sol, "vSupOut", by = c("sup", "year")))
  cheap <- stats::setNames(so$value[so$sup == "SCHEAP"], so$year[so$sup == "SCHEAP"])
  expect_equal(unname(cheap[c("2025", "2035")]), c(5, 5), tolerance = 1e-6)
  expect_true(is.na(cheap["2030"]) || abs(cheap[["2030"]]) < 1e-6)
  expect_equal(.fork_objective(r$sol), 3 * 250 - 4 * 10, tolerance = 1e-6)
})

test_that("a scalar mult on a lag term is applied once", {
  skip_if_no_solver()
  # cheap(y) - cheap(previous milestone) <= 5 from a start of 10: 10, 15, 20
  r <- .ucy_solve(.ucy_model(
    newConstraint("START", eq = "<=", for.each = data.frame(year = 2025L),
      term1 = list(variable = "vSupOut", for.sum = list(sup = "SCHEAP")),
      defVal = 10),
    newConstraint("GROW", eq = "<=",
      for.each = data.frame(year = c(2030L, 2035L)),
      term1 = list(variable = "vSupOut", for.sum = list(sup = "SCHEAP")),
      term2 = list(variable = "vSupOut",
                   for.sum = list(sup = "SCHEAP", lag.year = TRUE), mult = -1),
      defVal = 5)), "ucy_g")
  expect_true(isTRUE(r$sol@status$optimal))
  so <- as.data.frame(ff_solution_sum(r$sol, "vSupOut", by = c("sup", "year")))
  cheap <- so$value[so$sup == "SCHEAP"][order(so$year[so$sup == "SCHEAP"])]
  expect_equal(cheap, c(10, 15, 20), tolerance = 1e-6)
  expect_equal(.fork_objective(r$sol), 3 * 250 - 4 * 45, tolerance = 1e-6)
})
