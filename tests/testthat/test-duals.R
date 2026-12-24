# `duals = `: the duals of the model's rows and the reduced costs of its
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

# every row written: the matrix writer's own reduction removes rows, and a row
# it removed returns no dual
du_full <- function() {
  utils::modifyList(solver_options$mm_highs, list(presolve = FALSE))
}

du_solve <- function(scen, duals = NULL, solver = du_full()) {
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
  r <- du_solve(du_interp("du_none"), duals = FALSE)
  expect_false(energyRt:::.has_duals(r))
  expect_error(getData(r, "vSupOut", duals = TRUE), "holds duals")
})

# @covers depth=S backends=mm_highs
test_that("the duals of the rows are the known prices", {
  skip_if_no_dual_writer()
  scen <- du_interp("du_all")
  r <- du_solve(scen, duals = TRUE)
  expect_equal(.fork_objective(r), 300, tolerance = 1e-6)
  expect_true(energyRt:::.has_duals(r))
  bal <- du_rows(getData(r, "eqBal", merge = TRUE))
  expect_identical(names(bal),
                   c("comm", "region", "year", "timeslice", "wyear", "value",
                     "dual",
                     "decoded"))
  expect_false(any(bal$decoded))
  expect_equal(bal$dual, c(-5, -5), tolerance = 1e-6)
  expect_equal(bal$value, c(-50, -50), tolerance = 1e-6)
  cap <- du_rows(getData(r, "eqCnsCAPCHEAP", merge = TRUE))
  expect_identical(names(cap), c("year", "wyear", "value", "dual", "decoded"))
  expect_equal(cap$dual, c(-4, -4), tolerance = 1e-6)
  expect_equal(cap$value, c(30, 20), tolerance = 1e-6)
  # a row with slack holds no dual: only binding rows are kept
  for (nm in names(energyRt:::.mo_duals(r@modOut)$constraints)) {
    expect_true(all(getData(r, nm, merge = TRUE)$dual != 0), info = nm)
  }
  # the run records the request
  rec <- yaml::read_yaml(file.path(energyRt:::.run_dirs(scen)$dir[1], "run.yml"))
  expect_identical(rec$duals, "all")
})

test_that("with the writer's reduction on, what came back is reported", {
  skip_if_no_dual_writer()
  scen <- du_interp("du_pre")
  msg <- utils::capture.output(
    r <- suppressWarnings(solve_scenario(scen, solver = solver_options$mm_highs,
                                         wait = TRUE, force = TRUE, duals = TRUE)))
  expect_equal(.fork_objective(r), 300, tolerance = 1e-6)
  # the rows that stayed in the matrix hold their duals
  expect_equal(du_rows(getData(r, "eqBal", merge = TRUE))$dual, c(-5, -5),
               tolerance = 1e-6)
  # the cap is a single-entry row, written as a bound: its dual is decoded
  # from the reduced cost of the variable it bounds, and marked
  cap <- du_rows(getData(r, "eqCnsCAPCHEAP", merge = TRUE))
  expect_equal(cap$dual, c(-4, -4), tolerance = 1e-6)
  expect_equal(cap$value, c(30, 20), tolerance = 1e-6)
  expect_true(all(cap$decoded))
  lst <- r@modOut@misc$dual_list
  expect_equal(lst$decoded[lst$name == "eqCnsCAPCHEAP"], 2)
  expect_match(energyRt:::.duals_line(lst), "[0-9]+ row[(]s[)] decoded from column bounds")
  expect_true(any(grepl("Duals: [0-9]+ constraint", msg)))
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
  m <- as.data.frame(getData(b, "vSupOut", duals = TRUE, merge = TRUE))
  expect_true(all(c("value", "dual") %in% names(m)))
  # the process column and its selection are those of any other result
  one <- as.character(m$process[1])
  o <- as.data.frame(getData(b, "vSupOut", duals = TRUE, merge = TRUE,
                             process = one))
  expect_true(nrow(o) > 0 && nrow(o) < nrow(m) && all(o$process == one))
  expect_true("sup" %in% names(getData(b, "vSupOut", duals = TRUE, merge = TRUE,
                                       process = FALSE)))
  # complementary slackness: a variable off its bound has no reduced cost
  expect_true(all(m$dual[m$value > 0] == 0))
})

test_that("a constraint named in duals = is the only one kept", {
  skip_if_no_dual_writer()
  r <- du_solve(du_interp("du_one"), duals = "CAPCHEAP")
  du <- energyRt:::.mo_duals(r@modOut)
  expect_identical(names(du$constraints), "eqCnsCAPCHEAP")
  expect_equal(du_rows(getData(r, "eqCnsCAPCHEAP", merge = TRUE))$dual,
               c(-4, -4), tolerance = 1e-6)
})

test_that("a dual carries the period length of its year", {
  skip_if_no_dual_writer()
  # two five-year periods, same model: the raw duals are five times those
  # of one-year periods
  mod <- du_model(newHorizon(2021:2030, intervals = c(5, 5),
                             force_BY_interval_to_1_year = FALSE))
  r <- du_solve(du_interp("du_plen", mod), duals = TRUE)
  expect_equal(.fork_objective(r), 5 * 300, tolerance = 1e-6)
  expect_equal(du_rows(getData(r, "eqBal", merge = TRUE))$dual,
               c(-25, -25), tolerance = 1e-6)
  expect_equal(du_rows(getData(r, "eqCnsCAPCHEAP", merge = TRUE))$dual,
               c(-20, -20), tolerance = 1e-6)
})

test_that("duals survive the store: saved, loaded, read", {
  skip_if_no_dual_writer()
  r <- du_solve(du_interp("du_disk"), duals = TRUE)
  mem <- du_rows(getData(r, "eqBal", merge = TRUE))
  s <- suppressMessages(save_scenario(r, verbose = FALSE))
  l <- suppressMessages(load_scenario(s@path, env = NULL, verbose = FALSE))
  expect_true(energyRt:::.has_duals(l))
  expect_equal(du_rows(getData(l, "eqBal", merge = TRUE))$dual,
               mem$dual, tolerance = 1e-9)
  expect_true(dir.exists(file.path(
    energyRt:::.run_dirs(l)$dir[1], "modOut", "duals", "constraints", "eqBal")))
  # read again from the run's solver output
  rr <- suppressMessages(read_solution(l))
  expect_equal(du_rows(getData(rr, "eqCnsCAPCHEAP", merge = TRUE))$dual,
               c(-4, -4), tolerance = 1e-6)
})

test_that("dual_price() divides out the period length and turns the sign", {
  skip_if_no_dual_writer()
  # one-year periods: the price is the cost of the marginal unit
  r1 <- du_solve(du_interp("du_p1"), duals = "eqBal")
  p1 <- du_rows(dual_price(r1))
  expect_equal(p1$price, c(5, 5), tolerance = 1e-6)
  expect_equal(p1$period_length, c(1, 1))
  # five-year periods: the same price from a dual five times larger
  r5 <- du_solve(du_interp("du_p5", du_model(newHorizon(
    2021:2030, intervals = c(5, 5), force_BY_interval_to_1_year = FALSE))),
    duals = TRUE)
  p5 <- du_rows(dual_price(r5, commodity = "GAS"))
  expect_equal(p5$dual, c(-25, -25), tolerance = 1e-6)
  expect_equal(p5$period_length, c(5, 5))
  expect_equal(p5$price, c(5, 5), tolerance = 1e-6)
  expect_equal(nrow(dual_price(r5, commodity = "NONE")), 0L)
  # the record and the printed scenario say what the duals are
  rec <- yaml::read_yaml(file.path(energyRt:::.run_dirs(r5)$dir[1], "run.yml"))
  expect_identical(rec$duals_returned$basis, "vertex")
  expect_true(rec$duals_returned$constraints >= 1)
  expect_match(utils::capture.output(methods::show(r5)),
               "^Duals: +[0-9]+ constraint[(]s[)], [0-9]+ variable[(]s[)].*vertex",
               all = FALSE)
  # no balance duals, no prices
  expect_error(dual_price(du_solve(du_interp("du_p0"), duals = "CAPCHEAP")),
               "holds no duals of the commodity balance")
  expect_identical(energyRt:::.duals_basis(solver_options$mm_highs_barrier), "interior")
  expect_identical(energyRt:::.duals_basis(solver_options$mm_cuopt_wsl), "first-order")
  expect_identical(energyRt:::.duals_basis(solver_options$mm_cuopt_wsl_crossover), "vertex")
})

# One supply at cost 5 for a seasonal GAS, on the seasons kept, with a weather
# object that only carries two weather years: every price is 5.
du_seasons <- c("WIN", "SPR", "SUM", "AUT")
du_season_model <- function(name, keep = du_seasons) {
  tt <- make_timetable(struct = list(ANNUAL = "ANNUAL", SEASON = du_seasons))
  tt <- tt[tt$SEASON %in% keep, ]
  newModel(name,
    repo = newRepository(paste0(name, "_repo"),
      newCommodity("GAS", timeframe = "SEASON"),
      newSupply("SEXP", commodity = "GAS", supply = data.frame(cost = 5)),
      newDemand("DEM", commodity = "GAS",
        demand = data.frame(timeslice = keep, demand = 10)),
      newWeather(name = "WDUM", timeframe = "SEASON",
        weather = data.frame(wyear = rep(c(2019L, 2020L), each = 4),
                             region = "R1", timeslice = rep(du_seasons, 2),
                             wval = 1))),
    calendar = newCalendar(timetable = tt, name = paste0(name, "_cal"),
                           year_fraction = sum(tt$share)),
    region = "R1", horizon = newHorizon(2025), discount = 0)
}

du_season_prices <- function(name, keep = du_seasons, wyear = 2019L) {
  mod <- du_season_model(name, keep)
  # named values are weights, declared on the model
  if (!is.null(names(wyear))) {
    mod@config <- update(mod@config, wyear = wyear)
    wyear <- NULL
  }
  scen <- suppressMessages(suppressWarnings(
    interpolate_model(mod, name = name, overwrite = TRUE, wyear = wyear)))
  as.data.frame(dual_price(du_solve(scen, duals = "eqBal")))
}

test_that("dual_price() divides out the timeslice and weather-year weights", {
  skip_if_no_dual_writer()
  # two of four seasons: each stands for two, and its dual carries the 2
  s <- du_season_prices("du_samp", keep = c("WIN", "SUM"))
  expect_setequal(s$timeslice, c("WIN", "SUM"))
  expect_equal(s$timeslice_weight, c(2, 2))
  expect_equal(s$dual, c(-10, -10), tolerance = 1e-6)
  expect_equal(s$price, c(5, 5), tolerance = 1e-6)
  # two weather years weighed 1 to 3: each dual carries its year's share
  w <- du_season_prices("du_wy13", wyear = c(`2019` = 1, `2020` = 3))
  w <- w[order(w$timeslice, w$wyear), ]
  expect_equal(nrow(w), 8L)
  expect_setequal(as.character(w$wyear), c("2019", "2020"))
  expect_equal(w$wyear_weight[w$wyear == "2019"], rep(0.25, 4))
  expect_equal(w$wyear_weight[w$wyear == "2020"], rep(0.75, 4))
  expect_equal(w$dual[w$wyear == "2019"], rep(-1.25, 4), tolerance = 1e-6)
  expect_equal(w$price, rep(5, 8), tolerance = 1e-6)
})

test_that("the matrix carries the objective's weights beside it", {
  skip_if_no_dual_writer()
  r <- du_solve(du_interp("du_w5", du_model(newHorizon(
    2021:2030, intervals = c(5, 5), force_BY_interval_to_1_year = FALSE))))
  f <- list.files(energyRt:::.run_dirs(r)$dir[1], "^model_weights[.]csv$",
                  recursive = TRUE, full.names = TRUE)
  expect_length(f, 1L)
  w <- utils::read.csv(f, colClasses = "character")
  expect_named(w, c("parameter", "region", "year", "timeslice", "wyear", "value"))
  expect_setequal(unique(w$parameter), c("pPeriodLen", "pDiscountFactor",
                                         "pObjWeight", "pTimesliceWeight",
                                         "pWyearWeight"))
  plen <- w[w$parameter == "pPeriodLen" & nzchar(w$year), ]
  expect_equal(as.numeric(plen$value[order(plen$year)]), c(5, 5))
  # a row with no keys is the parameter's default
  tsw <- w[w$parameter == "pTimesliceWeight" & !nzchar(w$year), ]
  expect_equal(as.numeric(tsw$value), 1)
})

# @covers depth=S backends=glpk
test_that("the GLPK route returns the same duals", {
  skip_if_no_solver()
  scen <- du_interp("du_glpk")
  r <- du_solve(scen, duals = TRUE, solver = solver_options$glpk)
  expect_equal(.fork_objective(r), 300, tolerance = 1e-6)
  expect_equal(du_rows(getData(r, "eqBal", merge = TRUE))$dual, c(-5, -5),
               tolerance = 1e-6)
  cap <- du_rows(getData(r, "eqCnsCAPCHEAP", merge = TRUE))
  expect_identical(names(cap), c("year", "wyear", "value", "dual", "decoded"))
  expect_equal(cap$dual, c(-4, -4), tolerance = 1e-6)
  expect_equal(cap$value, c(30, 20), tolerance = 1e-6)
  expect_false(any(cap$decoded))
  expect_equal(du_rows(dual_price(r))$price, c(5, 5), tolerance = 1e-6)
  # only the constraints asked for
  one <- du_solve(scen, duals = "CAPCHEAP", solver = solver_options$glpk)
  expect_identical(names(energyRt:::.mo_duals(one@modOut)$constraints),
                   "eqCnsCAPCHEAP")
  # none asked, none written
  none <- du_solve(scen, duals = FALSE, solver = solver_options$glpk)
  expect_false(energyRt:::.has_duals(none))
})

# @covers depth=S backends=julia_highs,pyomo_glpk
test_that("the JuMP and Pyomo routes return the same duals", {
  routes <- list(julia_highs = skip_if_no_julia_highs, pyomo_glpk = skip_if_no_pyomo)
  ran <- 0L
  for (pv in names(routes)) {
    ok <- tryCatch({ routes[[pv]](); TRUE }, skip = function(e) FALSE)
    if (!ok) next
    r <- du_solve(du_interp(paste0("du_", pv)), duals = TRUE,
                  solver = solver_options[[pv]])
    expect_equal(.fork_objective(r), 300, tolerance = 1e-6, info = pv)
    expect_equal(du_rows(getData(r, "eqBal", merge = TRUE))$dual, c(-5, -5),
                 tolerance = 1e-6, info = pv)
    cap <- du_rows(getData(r, "eqCnsCAPCHEAP", merge = TRUE))
    expect_identical(names(cap), c("year", "wyear", "value", "dual", "decoded"), info = pv)
    expect_equal(cap$dual, c(-4, -4), tolerance = 1e-6, info = pv)
    expect_equal(cap$value, c(30, 20), tolerance = 1e-6, info = pv)
    expect_equal(du_rows(dual_price(r))$price, c(5, 5), tolerance = 1e-6, info = pv)
    ran <- ran + 1L
  }
  if (!ran) testthat::skip("neither Julia nor Pyomo is available")
})


test_that("duals are read from a GDX: equations and variables with marginals", {
  skip_if_not_installed("gamstransfer")
  gt <- function(fn) getExportedValue("gamstransfer", fn)
  m <- gt("Container")$new()
  yr <- m$addSet("year", records = c("2025", "2030"))
  rg <- m$addSet("region", records = "R1")
  m$addEquation("eqCost", "eq", domain = list(rg, yr),
    records = data.frame(region = "R1", year = c("2025", "2030"),
                         level = c(0, 0), marginal = c(1, 0)))
  m$addEquation("eqOther", "leq", domain = yr,
    records = data.frame(year = c("2025", "2030"), level = c(30, 20),
                         marginal = c(-4, -4)))
  m$addVariable("vTotalCost", "free", domain = list(rg, yr),
    records = data.frame(region = "R1", year = c("2025", "2030"),
                         level = c(130, 0), marginal = c(0, 2.5)))
  f <- tempfile(fileext = ".gdx")
  ok <- tryCatch({ m$write(f); TRUE }, error = function(e) FALSE)
  skip_if(!ok, "gamstransfer cannot write a GDX here")

  du <- energyRt:::.read_duals_gdx(f, want = TRUE, variables = "vTotalCost")
  expect_setequal(names(du$constraints), c("eqCost", "eqOther"))
  ec <- as.data.frame(get_data_slot(du$constraints$eqCost))
  expect_identical(names(ec), c("region", "year", "value", "dual", "decoded"))
  expect_equal(nrow(ec), 1L)             # the zero marginal is not kept
  expect_equal(ec$dual, 1)
  eo <- as.data.frame(get_data_slot(du$constraints$eqOther))
  expect_equal(eo$dual, c(-4, -4))
  expect_equal(eo$value, c(30, 20))
  rc <- as.data.frame(get_data_slot(du$variables$vTotalCost))
  expect_identical(names(rc), c("region", "year", "dual"))
  expect_equal(rc$dual, 2.5)
  expect_equal(du$list$written[du$list$name == "eqCost"], 1)
  # by name
  one <- energyRt:::.read_duals_gdx(f, want = "eqOther", variables = character())
  expect_identical(names(one$constraints), "eqOther")
  expect_length(one$variables, 0)
})
