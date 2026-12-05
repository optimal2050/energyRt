# `duals = `: the marginals of the model's rows and the reduced costs of its
# variables, kept in `modOut@duals`.
#
# Mini-model, 1 region, ANNUAL, two one-year milestones, discount 0:
#   SCHEAP at cost 1, SEXP at cost 5, DEM 50 a year, cheap capped at 30 / 20
#   by the custom constraint CAPCHEAP. The marginal unit is the expensive one:
#     eqBal          -5 in both years (the balance is written with -demand)
#     eqCnsCAPCHEAP  -4: one more cheap unit saves 5 - 1
# Values are the solver's own, so a five-year period carries a factor 5.

du_model <- function(horizon = NULL) {
  yrs <- c(2025L, 2030L)
  if (is.null(horizon)) {
    horizon <- newHorizon(intervals = data.frame(start = yrs, mid = yrs, end = yrs))
  }
  yrs <- as.integer(horizon@intervals$mid)
  mod <- newModel("du",
    repo = newRepository("du_repo",
      newCommodity("GAS", timeframe = "ANNUAL"),
      newSupply("SCHEAP", commodity = "GAS", supply = data.frame(cost = 1)),
      newSupply("SEXP", commodity = "GAS", supply = data.frame(cost = 5)),
      newDemand("DEM", commodity = "GAS", demand = data.frame(demand = 50))),
    calendar = newCalendar(
      timetable = make_timetable(struct = list(ANNUAL = "ANNUAL")),
      name = "du_cal"),
    region = "R1",
    horizon = horizon,
    discount = 0)
  add(mod, newConstraint("CAPCHEAP", eq = "<=",
    for.each = data.frame(year = yrs),
    term1 = list(variable = "vSupOut", for.sum = list(sup = "SCHEAP")),
    rhs = data.frame(year = yrs, rhs = c(30, 20))))
}

du_interp <- function(name, mod = du_model()) {
  suppressMessages(suppressWarnings(
    interpolate_model(mod, name = name, overwrite = TRUE)))
}

du_solve <- function(scen, duals = NULL, solver = solver_options$mm_highs) {
  suppressMessages(suppressWarnings(
    solve_scenario(scen, solver = solver, wait = TRUE, force = TRUE,
                   duals = duals)))
}

skip_if_no_dual_writer <- function() {
  skip_if_no_multimod()
  if (!"duals" %in% names(formals(multimod::write_energyrt_output))) {
    testthat::skip("installed multimod does not write duals")
  }
}

du_rows <- function(d) {
  d <- as.data.frame(d)
  d[order(d$year), , drop = FALSE]
}

test_that("duals = names what it accepts", {
  scen <- du_interp("du_nm")
  expect_null(energyRt:::.duals_resolve(NULL, scen))
  expect_null(energyRt:::.duals_resolve(FALSE, scen))
  expect_true(energyRt:::.duals_resolve(TRUE, scen))
  expect_identical(energyRt:::.duals_resolve(c("eqBal", "CAPCHEAP"), scen),
                   c("eqBal", "eqCnsCAPCHEAP"))
  expect_identical(energyRt:::.duals_resolve("eqCnsCAPCHEAP", scen),
                   "eqCnsCAPCHEAP")
  expect_error(energyRt:::.duals_resolve("NOPE", scen),
               "unknown constraint 'NOPE'.*custom constraint [(]CAPCHEAP[)]")
  expect_error(energyRt:::.duals_resolve(1, scen), "takes TRUE, FALSE")
})

test_that("a solve without duals holds none", {
  skip_if_no_dual_writer()
  r <- du_solve(du_interp("du_none"))
  expect_false(energyRt:::.has_duals(r))
  expect_error(getData(r, "vSupOut", marginal = TRUE), "holds duals")
})

# @covers depth=S backends=mm_highs
test_that("the marginals of the rows are the known prices", {
  skip_if_no_dual_writer()
  scen <- du_interp("du_all")
  r <- du_solve(scen, duals = TRUE)
  expect_equal(.fork_objective(r), 300, tolerance = 1e-6)
  expect_true(energyRt:::.has_duals(r))
  bal <- du_rows(getData(r, "eqBal", merge = TRUE))
  expect_identical(names(bal),
                   c("comm", "region", "year", "timeslice", "value", "marginal"))
  expect_equal(bal$marginal, c(-5, -5), tolerance = 1e-6)
  expect_equal(bal$value, c(-50, -50), tolerance = 1e-6)
  cap <- du_rows(getData(r, "eqCnsCAPCHEAP", merge = TRUE))
  expect_identical(names(cap), c("year", "value", "marginal"))
  expect_equal(cap$marginal, c(-4, -4), tolerance = 1e-6)
  expect_equal(cap$value, c(30, 20), tolerance = 1e-6)
  # a row with slack holds no marginal: only binding rows are kept
  for (nm in names(energyRt:::.mo_duals(r@modOut)$constraints)) {
    expect_true(all(getData(r, nm, merge = TRUE)$marginal != 0), info = nm)
  }
  # the run records the request
  rec <- yaml::read_yaml(file.path(energyRt:::.run_dirs(scen)$dir[1], "run.yml"))
  expect_identical(rec$duals, "all")
})

test_that("levels read the same with and without duals", {
  skip_if_no_dual_writer()
  scen <- du_interp("du_inv")
  a <- du_solve(scen)
  b <- du_solve(scen, duals = TRUE)
  for (v in c("vSupOut", "vBalance", "vTotalCost", "vObjective")) {
    x <- as.data.frame(getData(a, v, merge = TRUE))
    y <- as.data.frame(getData(b, v, merge = TRUE))
    expect_identical(names(x), names(y), info = v)
    expect_equal(nrow(x), nrow(y), info = v)
    expect_equal(sort(x$value), sort(y$value), tolerance = 1e-6, info = v)
  }
  expect_true(verify_solution(b)$ok)
  m <- as.data.frame(getData(b, "vSupOut", marginal = TRUE, merge = TRUE))
  expect_true(all(c("value", "marginal") %in% names(m)))
  # complementary slackness: a variable off its bound has no reduced cost
  expect_true(all(m$marginal[m$value > 0] == 0))
})

test_that("a constraint named in duals = is the only one kept", {
  skip_if_no_dual_writer()
  r <- du_solve(du_interp("du_one"), duals = "CAPCHEAP")
  du <- energyRt:::.mo_duals(r@modOut)
  expect_identical(names(du$constraints), "eqCnsCAPCHEAP")
  expect_equal(du_rows(getData(r, "eqCnsCAPCHEAP", merge = TRUE))$marginal,
               c(-4, -4), tolerance = 1e-6)
})

test_that("a marginal carries the period length of its year", {
  skip_if_no_dual_writer()
  # two five-year periods, same model: the raw marginals are five times those
  # of one-year periods
  mod <- du_model(newHorizon(2021:2030, intervals = c(5, 5),
                             force_BY_interval_to_1_year = FALSE))
  r <- du_solve(du_interp("du_plen", mod), duals = TRUE)
  expect_equal(.fork_objective(r), 5 * 300, tolerance = 1e-6)
  expect_equal(du_rows(getData(r, "eqBal", merge = TRUE))$marginal,
               c(-25, -25), tolerance = 1e-6)
  expect_equal(du_rows(getData(r, "eqCnsCAPCHEAP", merge = TRUE))$marginal,
               c(-20, -20), tolerance = 1e-6)
})

test_that("duals survive the store: saved, loaded, read", {
  skip_if_no_dual_writer()
  r <- du_solve(du_interp("du_disk"), duals = TRUE)
  mem <- du_rows(getData(r, "eqBal", merge = TRUE))
  s <- suppressMessages(save_scenario(r, verbose = FALSE))
  l <- suppressMessages(load_scenario(s@path, env = NULL, verbose = FALSE))
  expect_true(energyRt:::.has_duals(l))
  expect_equal(du_rows(getData(l, "eqBal", merge = TRUE))$marginal,
               mem$marginal, tolerance = 1e-9)
  expect_true(dir.exists(file.path(
    energyRt:::.run_dirs(l)$dir[1], "modOut", "duals", "constraints", "eqBal")))
  # read again from the run's solver output
  rr <- suppressMessages(read_solution(l))
  expect_equal(du_rows(getData(rr, "eqCnsCAPCHEAP", merge = TRUE))$marginal,
               c(-4, -4), tolerance = 1e-6)
})
