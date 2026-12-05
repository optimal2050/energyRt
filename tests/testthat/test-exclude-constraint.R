# exclude = "<constraint name>": a custom constraint left out of the written
# model, and its violation reported after the solve.
#
# Mini-model, 1 region, ANNUAL, two one-year milestones, discount 0:
#   SCHEAP at cost 1, SEXP at cost 5, DEM 50 a year.
#   unconstrained: all cheap, 50 a year, objective 100
#   CAPCHEAP  cheap <= 30 (2025), 20 (2030): 130 + 170 = 300
#   SHARE     expensive - 0.2 * (cheap + expensive) >= 0: 2 * (40 + 50) = 180
#   WCAP      2 * cheap <= 60, the 2 from a table: 2 * (30 + 100) = 260

xc_build <- function(...) {
  yrs <- c(2025L, 2030L)
  mod <- newModel("xc",
    repo = newRepository("xc_repo",
      newCommodity("GAS", timeframe = "ANNUAL"),
      newSupply("SCHEAP", commodity = "GAS", supply = data.frame(cost = 1)),
      newSupply("SEXP", commodity = "GAS", supply = data.frame(cost = 5)),
      newDemand("DEM", commodity = "GAS", demand = data.frame(demand = 50))),
    calendar = newCalendar(
      timetable = make_timetable(struct = list(ANNUAL = "ANNUAL")),
      name = "xc_cal"),
    region = "R1",
    horizon = newHorizon(intervals = data.frame(start = yrs, mid = yrs, end = yrs)),
    discount = 0)
  for (cn in list(...)) mod <- add(mod, cn)
  mod
}

xc_cap <- function() {
  newConstraint("CAPCHEAP", eq = "<=",
    for.each = data.frame(year = c(2025L, 2030L)),
    term1 = list(variable = "vSupOut", for.sum = list(sup = "SCHEAP")),
    rhs = data.frame(year = c(2025L, 2030L), rhs = c(30, 20)))
}

xc_share <- function() {
  newConstraint("SHARE", eq = ">=",
    for.each = data.frame(year = c(2025L, 2030L)),
    term1 = list(variable = "vSupOut", for.sum = list(sup = "SEXP")),
    term2 = list(variable = "vSupOut", mult = -0.2),
    defVal = 0)
}

xc_wcap <- function() {
  newConstraint("WCAP", eq = "<=",
    for.each = data.frame(year = c(2025L, 2030L)),
    term1 = list(variable = "vSupOut", for.sum = list(sup = "SCHEAP"),
                 mult = data.frame(sup = "SCHEAP", value = 2)),
    defVal = 60)
}

xc_interp <- function(name, ...) {
  suppressMessages(suppressWarnings(interpolate_model(
    xc_build(...), name = name, overwrite = TRUE)))
}

xc_solve <- function(scen, exclude = NULL, solver = solver_options$glpk) {
  suppressMessages(suppressWarnings(
    solve_scenario(scen, solver = solver, tmp.del = TRUE, force = TRUE,
                   wait = TRUE, exclude = exclude)))
}

xc_rows <- function(d) {
  d <- as.data.frame(d)
  d[order(d$year), , drop = FALSE]
}

test_that("the left-hand side rebuilt from a solution is the one the solver held", {
  skip_if_no_solver()
  scen <- xc_solve(xc_interp("xc_in", xc_cap(), xc_share(), xc_wcap()))
  expect_true(isTRUE(scen@status$optimal))
  cap <- xc_rows(energyRt:::.exclude_compare_constraint(scen, "CAPCHEAP"))
  expect_equal(cap$limit, c(30, 20))
  expect_true(all(cap$value <= cap$limit + 1e-6))
  expect_equal(cap$excess, c(0, 0), tolerance = 1e-6)
  expect_identical(unique(cap$side), "up")
  sh <- xc_rows(energyRt:::.exclude_compare_constraint(scen, "SHARE"))
  expect_true(all(sh$value >= -1e-6))
  expect_equal(sh$excess, c(0, 0), tolerance = 1e-6)
  expect_identical(unique(sh$side), "lo")
  w <- xc_rows(energyRt:::.exclude_compare_constraint(scen, "WCAP"))
  so <- as.data.frame(ff_solution_sum(scen, "vSupOut", by = c("sup", "year")))
  cheap <- so$value[so$sup == "SCHEAP"][order(so$year[so$sup == "SCHEAP"])]
  expect_equal(w$value, cheap * 2, tolerance = 1e-6)
  expect_equal(w$excess, c(0, 0), tolerance = 1e-6)
})

test_that("a constraint excluded by name is left out, reported, and kept in the scenario", {
  skip_if_no_solver()
  scen <- xc_interp("xc_one", xc_cap())
  expect_equal(.fork_objective(xc_solve(scen)), 300, tolerance = 1e-6)
  par_before <- names(scen@modInp@parameters)
  ex <- xc_solve(scen, exclude = "CAPCHEAP")
  # the only constraint of the model: the write and the solve still go through
  expect_equal(.fork_objective(ex), 100, tolerance = 1e-6)
  expect_identical(names(ex@modInp@parameters), par_before)
  expect_true("CAPCHEAP" %in% names(ex@modInp@user_constraints))
  expect_identical(energyRt:::.excluded_of(ex), "CAPCHEAP")
  vs <- verify_solution(ex)
  expect_true(vs$ok)
  rp <- xc_rows(vs$checks$excluded_limits$report)
  expect_identical(unique(rp$equation), "CAPCHEAP")
  expect_equal(rp$limit, c(30, 20), tolerance = 1e-6)
  expect_equal(rp$value, c(50, 50), tolerance = 1e-6)
  expect_equal(rp$excess, c(20, 30), tolerance = 1e-6)
  expect_match(utils::capture.output(methods::show(ex)),
               "^Excluded: +CAPCHEAP [(]2 limits, 2 exceeded[)]", all = FALSE)
})

test_that("one constraint of several is excluded and the others still hold", {
  skip_if_no_solver()
  scen <- xc_interp("xc_two", xc_share(), xc_wcap())
  ex <- xc_solve(scen, exclude = "SHARE")
  # WCAP alone: 30 cheap + 20 expensive in each year
  expect_equal(.fork_objective(ex), 260, tolerance = 1e-6)
  rp <- verify_solution(ex)$checks$excluded_limits$report
  # 20 expensive of 50 in each year: the share holds without being asked
  expect_null(rp)
  cmp <- xc_rows(energyRt:::.exclude_compare(ex))
  expect_equal(cmp$value, c(10, 10), tolerance = 1e-6)
  expect_equal(cmp$excess, c(0, 0), tolerance = 1e-6)
  both <- xc_solve(scen, exclude = c("SHARE", "WCAP"))
  expect_equal(.fork_objective(both), 100, tolerance = 1e-6)
  expect_setequal(energyRt:::.excluded_of(both), c("SHARE", "WCAP"))
  rp <- xc_rows(verify_solution(both)$checks$excluded_limits$report)
  expect_equal(rp$excess[rp$equation == "SHARE"], c(10, 10), tolerance = 1e-6)
  expect_equal(rp$excess[rp$equation == "WCAP"], c(40, 40), tolerance = 1e-6)
  expect_identical(unique(rp$side[rp$equation == "SHARE"]), "lo")
})

test_that("exclude = names what it accepts", {
  scen <- xc_interp("xc_nm", xc_cap())
  expect_identical(energyRt:::.exclude_resolve("CAPCHEAP", scen), "CAPCHEAP")
  expect_identical(
    energyRt:::.exclude_resolve(c("CAPCHEAP", "eqSupReserveUp"), scen),
    c("eqSupReserveUp", "eqSupReserveFx", "CAPCHEAP"))
  expect_error(energyRt:::.exclude_resolve("NOPE", scen),
               "unknown 'NOPE'.*constraint of the scenario [(]CAPCHEAP[)]")
  expect_error(energyRt:::.exclude_resolve("CAPCHEAP"), "unknown 'CAPCHEAP'")
})

# @covers depth=S backends=mm_highs
test_that("on the matrix route an excluded constraint writes no row", {
  skip_if_no_multimod()
  scen <- xc_interp("xc_mm", xc_cap(), xc_wcap())
  full <- xc_solve(scen, solver = solver_options$mm_highs)
  expect_equal(.fork_objective(full), 300, tolerance = 1e-6)
  ex <- xc_solve(scen, exclude = "CAPCHEAP", solver = solver_options$mm_highs)
  expect_equal(.fork_objective(ex), 260, tolerance = 1e-6)
  rp <- xc_rows(verify_solution(ex)$checks$excluded_limits$report)
  expect_identical(unique(rp$equation), "CAPCHEAP")
  expect_equal(rp$year, 2030)
  expect_equal(rp$excess, 10, tolerance = 1e-6)
})
