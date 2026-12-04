# =========================================================================== #
# Feature family: supply-reserve (cumulative resource limits pSupReserveLo/Up).
#
# Mini-model, 1 region, ANNUAL, one year (2025), discount 0:
#   SCHEAP at cost 1, SEXP at cost 5, DEM 50.
#   res.up 30 on SCHEAP -> 30 cheap + 20 expensive: obj = 30 + 100 = 130
#   res.lo 10 on SEXP   -> 40 cheap + 10 forced expensive: obj = 40 + 50 = 90
#   (single-year horizon: cumulative == annual extraction)
# =========================================================================== #

sr_build <- function(cheap_reserve = data.frame(), exp_reserve = data.frame()) {
  newModel("sr",
    repo = newRepository("sr_repo",
      newCommodity("GAS", timeframe = "ANNUAL"),
      newSupply("SCHEAP", commodity = "GAS",
                supply = data.frame(cost = 1), reserve = cheap_reserve),
      newSupply("SEXP", commodity = "GAS",
                supply = data.frame(cost = 5), reserve = exp_reserve),
      newDemand("DEM", commodity = "GAS", demand = data.frame(demand = 50))),
    calendar = newCalendar(
      timetable = make_timetable(struct = list(ANNUAL = "ANNUAL")),
      name = "sr_cal"),
    region = "R1", horizon = newHorizon(2025), discount = 0)
}

# @covers pSupReserve vSupReserve eqSupReserveUp depth=S backends=glpk
test_that("family supply-reserve: res.up caps the cumulative extraction", {
  skip_if_no_solver()
  scen <- suppressMessages(suppressWarnings(interpolate_model(
    sr_build(cheap_reserve = data.frame(res.up = 30)),
    name = "sr_up", overwrite = TRUE)))
  expect_equal(unique(ff_bound(scen, "pSupReserve", "up")$value), 30)
  scen <- .fork_solve(scen, solver_options$glpk)
  expect_true(verify_solution(scen)$ok)
  so <- as.data.frame(ff_solution_sum(scen, "vSupOut", by = "sup"))
  expect_equal(so$value[so$sup == "SCHEAP"], 30, tolerance = 1e-6)
  expect_equal(so$value[so$sup == "SEXP"], 20, tolerance = 1e-6)
  rsv <- as.data.frame(ff_solution_sum(scen, "vSupReserve", by = "sup"))
  expect_equal(rsv$value[rsv$sup == "SCHEAP"], 30, tolerance = 1e-6)
  expect_equal(.fork_objective(scen), 130, tolerance = 1e-6)
})

# @covers pSupReserve depth=S backends=glpk forks=default
test_that("family supply-reserve: res.lo forces a minimum cumulative extraction", {
  skip_if_no_solver()
  scen <- suppressMessages(suppressWarnings(interpolate_model(
    sr_build(exp_reserve = data.frame(res.lo = 10)),
    name = "sr_lo", overwrite = TRUE)))
  expect_equal(unique(ff_bound(scen, "pSupReserve", "lo")$value), 10)
  scen <- .fork_solve(scen, solver_options$glpk)
  expect_true(verify_solution(scen)$ok)
  so <- as.data.frame(ff_solution_sum(scen, "vSupOut", by = "sup"))
  expect_equal(so$value[so$sup == "SEXP"], 10, tolerance = 1e-6)
  expect_equal(.fork_objective(scen), 90, tolerance = 1e-6)
})

# ---- exclude = : the limits left out of the written model -------------------- #
sr_solve_without <- function(scen, exclude, solver = solver_options$glpk) {
  suppressMessages(suppressWarnings(
    solve_scenario(scen, solver = solver, tmp.del = TRUE, force = TRUE,
                   wait = TRUE, exclude = exclude)))
}

# @covers pSupReserve vSupReserve eqSupReserveUp eqSupReserveLo eqSupReserveFx depth=S backends=glpk
test_that("exclude = leaves a reserve out, reports it, and changes no input", {
  skip_if_no_solver()
  scen <- suppressMessages(suppressWarnings(interpolate_model(
    sr_build(cheap_reserve = data.frame(res.up = 30)),
    name = "sr_ex", overwrite = TRUE)))
  rows_before <- nrow(ff_param(scen, "mSupReserveUp"))
  ex <- sr_solve_without(scen, "cumulative")
  # all of the demand from the cheap supply: the reserve no longer binds
  expect_equal(.fork_objective(ex), 50, tolerance = 1e-6)
  rsv <- as.data.frame(ff_solution_sum(ex, "vSupReserve", by = "sup"))
  expect_equal(rsv$value[rsv$sup == "SCHEAP"], 50, tolerance = 1e-6)
  # the scenario's own maps are as they were
  expect_identical(nrow(ff_param(ex, "mSupReserveUp")), rows_before)
  expect_setequal(energyRt:::.excluded_of(ex),
                  c("eqSupReserveUp", "eqSupReserveLo", "eqSupReserveFx",
                    "eqImportRowResUp", "eqExportRowResUp"))
  # reported, not failed: one limit, exceeded by 20
  vs <- verify_solution(ex)
  expect_true(vs$ok)
  rp <- vs$checks$excluded_limits$report
  expect_equal(nrow(rp), 1L)
  expect_identical(rp$equation, "eqSupReserveUp")
  expect_equal(c(rp$limit, rp$value, rp$excess), c(30, 50, 20), tolerance = 1e-6)
  expect_match(utils::capture.output(methods::show(ex)),
               "^Excluded: +eqSupReserveUp [(]1 limit, 1 exceeded[)]", all = FALSE)
  # the same scenario solved in full afterwards carries no exclusion
  full <- .fork_solve(scen, solver_options$glpk)
  expect_equal(.fork_objective(full), 130, tolerance = 1e-6)
  expect_length(energyRt:::.excluded_of(full), 0)
  expect_identical(verify_solution(full)$checks$excluded_limits$status, "skipped")
})

test_that("excluding one side of a reserve excludes a fixed one too", {
  skip_if_no_solver()
  expect_identical(energyRt:::.exclude_resolve("eqSupReserveUp"),
                   c("eqSupReserveUp", "eqSupReserveFx"))
  expect_identical(energyRt:::.exclude_resolve("eqImportRowResUp"), "eqImportRowResUp")
  expect_length(energyRt:::.exclude_resolve(NULL), 0)
  expect_error(energyRt:::.exclude_resolve("eqBal"), "unknown 'eqBal'")
  scen <- suppressMessages(suppressWarnings(interpolate_model(
    sr_build(exp_reserve = data.frame(res.fx = 10)),
    name = "sr_fx", overwrite = TRUE)))
  expect_equal(.fork_objective(.fork_solve(scen, solver_options$glpk)), 90,
               tolerance = 1e-6)
  ex <- sr_solve_without(scen, "eqSupReserveLo")
  expect_equal(.fork_objective(ex), 50, tolerance = 1e-6)
  rp <- verify_solution(ex)$checks$excluded_limits$report
  expect_true(all(rp$side == "lo"))
  expect_equal(unique(rp$excess), 10, tolerance = 1e-6)
})

test_that("a run records what it excluded and is not resumed as the full problem", {
  skip_if_no_solver()
  scen <- suppressMessages(suppressWarnings(interpolate_model(
    sr_build(cheap_reserve = data.frame(res.up = 30)),
    name = "sr_fp", overwrite = TRUE)))
  f0 <- energyRt:::.problem_fingerprint(scen)
  scen@misc$excluded <- "eqSupReserveUp"
  expect_false(identical(energyRt:::.problem_fingerprint(scen), f0))
  scen@misc$excluded <- NULL
  expect_identical(energyRt:::.problem_fingerprint(scen), f0)
})

# @covers pSupReserve vSupReserve eqSupReserve eqSupReserveUp depth=S backends=mm_highs
test_that("on the matrix route an excluded reserve takes its definition row with it", {
  skip_if_no_multimod()
  kept_rows <- function(s, run) {
    d <- energyRt:::.run_dirs(s)
    ri <- as.data.frame(arrow::read_parquet(
      file.path(d$dir[d$solve == run], "model_row_index.parquet")))
    if ("ired" %in% names(ri)) ri <- ri[!is.na(ri$ired), ]
    unique(as.character(ri$symbol))
  }
  sv <- solver_options$mm_highs
  sv$presolve <- FALSE     # the rows as built, before any is substituted away
  scen <- suppressMessages(suppressWarnings(interpolate_model(
    sr_build(cheap_reserve = data.frame(res.up = 30)),
    name = "sr_mm", overwrite = TRUE)))
  full <- suppressMessages(suppressWarnings(
    solve_scenario(scen, solver = sv, run = "full", force = TRUE)))
  ex <- suppressMessages(suppressWarnings(
    solve_scenario(scen, solver = sv, run = "ex", force = TRUE, exclude = "cumulative")))
  expect_true(all(c("eqSupReserve", "eqSupReserveUp") %in% kept_rows(full, "full")))
  expect_false(any(c("eqSupReserve", "eqSupReserveUp") %in% kept_rows(ex, "ex")))
  expect_equal(.fork_objective(full), 130, tolerance = 1e-6)
  expect_equal(.fork_objective(ex), 50, tolerance = 1e-6)
  # the variable is still returned, from its definition
  rsv <- as.data.frame(ff_solution_sum(ex, "vSupReserve", by = "sup"))
  expect_equal(rsv$value[rsv$sup == "SCHEAP"], 50, tolerance = 1e-6)
  rp <- verify_solution(ex)$checks$excluded_limits$report
  expect_equal(rp$excess, 20, tolerance = 1e-6)
  # one side excluded: the other still reads the variable, so the definition stays
  expect_length(energyRt:::.exclude_definitions("eqImportRowResUp",
                                                list(equations = list(eqSupReserve = 1))), 0)
})

# @covers pSupReserve mSupAva vSupOut depth=S backends=glpk
test_that("a zero reserve leaves the supply without output, and the result unchanged", {
  skip_if_no_solver()
  said <- character()
  scen <- withCallingHandlers(
    suppressWarnings(interpolate_model(
      sr_build(cheap_reserve = data.frame(res.up = 0)),
      name = "sr_zero", overwrite = TRUE, verbose = 1)),
    message = function(m) {
      said <<- c(said, conditionMessage(m))
      invokeRestart("muffleMessage")
    })
  expect_match(said, "zero reserve gets no output there: SCHEAP in 1 region", all = FALSE)
  ava <- ff_param(scen, "mSupAva")
  expect_false("SCHEAP" %in% as.character(ava$sup))
  expect_true("SEXP" %in% as.character(ava$sup))
  scen <- .fork_solve(scen, solver_options$glpk)
  expect_true(verify_solution(scen)$ok)
  # all 50 from the dear supply
  expect_equal(.fork_objective(scen), 250, tolerance = 1e-6)
  # a positive reserve keeps the supply
  pos <- suppressMessages(suppressWarnings(interpolate_model(
    sr_build(cheap_reserve = data.frame(res.up = 30)), name = "sr_pos", overwrite = TRUE)))
  expect_true("SCHEAP" %in% as.character(ff_param(pos, "mSupAva")$sup))
  expect_null(pos@misc$zero_reserve)
  # a zero reserve together with a forced minimum stays as declared (infeasible)
  both <- suppressMessages(suppressWarnings(interpolate_model(
    sr_build(cheap_reserve = data.frame(res.lo = 5, res.up = 0)),
    name = "sr_both", overwrite = TRUE)))
  expect_true("SCHEAP" %in% as.character(ff_param(both, "mSupAva")$sup))
})
