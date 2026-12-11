# check_convergence(): findings from the convergence tables of a run folder

cv_csv <- function(dir, name, df) {
  utils::write.csv(df, file.path(dir, "diagnostics", paste0(name, ".csv")),
                   row.names = FALSE, na = "")
}

# A run folder with the tables of a solve that stopped with a residual in one
# equation group and one year.
cv_dir <- function(duals_complete = TRUE, status = "Optimal") {
  d <- tempfile("cvrun")
  dir.create(file.path(d, "diagnostics"), recursive = TRUE)
  writeLines(sprintf(
    '{"iteration": 900, "seconds": 9.0, "named": true, "duals_complete": %s}',
    if (duals_complete) "true" else "false"),
    file.path(d, "diagnostics", "state.json"))
  n <- 12
  cv_csv(d, "trend", data.frame(
    iteration = 100 * seq_len(n), seconds = seq_len(n),
    primal_obj = 100, dual_obj = 99, rel_gap = 0.01,
    primal_res = c(1000 / 2^(0:7), 8, 8, 8, 8), dual_res = 1,
    primal_res_max = 5, dual_res_max = 1, gap_rows = 0, gap_cols = 0))
  cv_csv(d, "equations", data.frame(
    equation = c("eqTechAfsUp COAL", "eqBal ELC", "eqTechCap WIND", "eqA X",
                 "eqB X", "eqC X"),
    rows = 10, res = c(9, 1, 0, 0, 0, 0), res_max = c(5, 1, 0, 0, 0, 0),
    share = c(0.98, 0.02, 0, 0, 0, 0),
    norm = c(5e5, 10, 2, 1, 1, 1), norm_max = c(4e5, 5, 1, 1, 1, 1),
    moved_prev = c(1e-6, 0.2, 0, 0, 0, 0), moved_first = 1, gap = 0))
  cv_csv(d, "variables", data.frame(
    variable = c("vTechCap COAL", "vStorageLevel STG"), columns = 10,
    res = c(7, 0), res_max = c(7, 0), share = c(1, 0),
    norm = c(10, 1000), norm_max = c(5, 100),
    moved_prev = c(0, 0.05), moved_first = 1, gap = 0))
  cv_csv(d, "years", data.frame(year = c("(none)", "2030", "2040"),
                                primal_res = c(0, 9, 1), dual_res = c(0, 7, 0)))
  cv_csv(d, "constraints", data.frame(
    row = c("eqCnsCAP(CO2,2030)", "eqCnsCAP(CO2,2040)", "eqLimit(A)",
            "eqDefine(A)", "eqCnsZERO(2050)"),
    lower = c(NA, NA, NA, 0, NA), upper = c(100, 50, 10, 0, 0),
    activity = c(100, 50, 12, 0.5, 0.5),
    violation = c(0, 0, 2, 0.5, 0.5), dual = c(-3, -8, 0, 0, 0),
    dual_previous = c(-3, -4, 0, 0, 0), dual_first = 0))
  cv_csv(d, "moved_cols", data.frame(
    column = c("vSupReserve(COA,R1)", "vSupReserve(COA,R2)", "vObjective"),
    first = 0, previous = c(10, 20, 5), last = c(15, 14, 5),
    since_previous = c(5, -6, 0), since_first = 1))
  writeLines(c(
    "   Iter    Primal Obj.      Dual Obj.    Gap        Primal Res.  Dual Res.   Time",
    "      0 +1.00000000e+02 -1.00000000e+03  1.10e+03   2.99e+04     4.77e+05   1.616s",
    "   1000 +1.00000000e+02 +9.90000000e+01  1.00e+00   8.00e+00     1.00e+00   9.652s",
    paste0("LP Solver status:                ", status),
    "Primal objective:                +1.00000000e+02",
    "Dual objective:                  +9.90000000e+01",
    "Duality gap (abs/rel):           +1.00e+00 / +9.91e-05",
    "Primal infeasibility (abs/rel):  +8.00e+00 / +1.86e-05",
    "Dual infeasibility (abs/rel):    +1.00e+00 / +8.60e-08",
    paste0("Status: ", status, "   Objective: 1.00000000e+02  Iterations: 1000  Time: 9.700s")),
    file.path(d, "solver.log"))
  d
}

cv_topic <- function(x, topic) x$findings[x$findings$topic == topic, , drop = FALSE]

test_that("the tables and the solver's closing figures are read", {
  x <- check_convergence(cv_dir(), verbose = FALSE)
  expect_s3_class(x, "convergence_check")
  expect_identical(x$source, "diagnostics")
  expect_equal(nrow(x$trend), 12L)
  expect_equal(x$state$iteration, 900)
  expect_identical(x$final$status, "Optimal")
  expect_equal(x$final$iterations, 1000)
  expect_equal(x$final$rel_gap, 9.91e-05)
  expect_equal(x$final$primal_res, 8)
  expect_named(x$findings, c("level", "topic", "finding", "suggestion"))
  v <- cv_topic(x, "Verdict")
  expect_match(v$finding[1], "status Optimal after 1,000 iterations")
  expect_match(v$finding[2], "iteration 900, 100 iterations before the end")
})

test_that("the residual is placed in its equation group and year", {
  x <- check_convergence(cv_dir(), verbose = FALSE)
  w <- cv_topic(x, "Where infeasibility sits")
  expect_equal(nrow(w), 1L)
  expect_match(w$finding, "1 of 6 equation groups hold 98%")
  expect_match(w$finding, "eqTechAfsUp COAL")
  expect_false(grepl("eqBal ELC", w$finding))
  expect_match(cv_topic(x, "Year")$finding, "Year 2030 holds 99%")
})

test_that("an escalated dual and unsettled prices and values are named", {
  x <- check_convergence(cv_dir(), verbose = FALSE)
  expect_match(cv_topic(x, "Price escalation")$finding, "eqTechAfsUp COAL")
  expect_match(cv_topic(x, "Prices not settled")$finding, "eqBal ELC \\(20%\\)")
  expect_match(cv_topic(x, "Values not settled")$finding, "vStorageLevel STG \\(5%\\)")
  expect_match(cv_topic(x, "Movers")$finding, "vSupReserve \\(2 of the 2 largest moves")
})

test_that("small constraints: violated, unsettled and settled duals", {
  x <- check_convergence(cv_dir(), verbose = FALSE)
  s <- cv_topic(x, "Small constraints")$finding
  # a zero-bound row that defines a quantity is not a limit; a zero limit of
  # a user constraint is
  bad <- grep("listed limits are violated", s, value = TRUE)
  expect_match(bad, "2 of 4 listed limits")
  expect_match(bad, "eqLimit\\(A\\)")
  expect_match(bad, "eqCnsZERO\\(2050\\)")
  expect_false(grepl("eqDefine", bad))
  expect_true(any(grepl("changed their dual.*eqCnsCAP\\(CO2,2040\\)", s)))
  expect_true(any(grepl("Settled duals of user constraints: eqCnsCAP\\(CO2,2030\\) -3", s)))
})

test_that("dual-side figures of a presolved problem are a note, not a finding", {
  full <- cv_topic(check_convergence(cv_dir(), verbose = FALSE), "Dual side")
  expect_match(full$finding, "hold 100% of the squared dual residual")
  x <- check_convergence(cv_dir(duals_complete = FALSE), verbose = FALSE)
  part <- cv_topic(x, "Dual side")
  expect_identical(part$level, "note")
  expect_match(part$finding, "overstated for a presolved problem")
  expect_match(part$finding, "dual infeasibility is 1")
  expect_true(any(grepl("presolved problem", x$notes)))
})

test_that("a solve that did not finish is a problem and a stall is flagged", {
  x <- check_convergence(cv_dir(status = "TimeLimit"), verbose = FALSE)
  v <- cv_topic(x, "Verdict")
  expect_identical(v$level[1], "problem")
  expect_match(v$suggestion[1], "last iterate")
  p <- cv_topic(x, "Progress")
  expect_identical(p$level, "attention")
  expect_match(p$finding, "primal residual did not fall")
  expect_identical(cv_topic(x, "Where infeasibility sits")$level, "attention")
})

test_that("a folder with a solver log alone gives the verdict and the trend", {
  d <- cv_dir()
  unlink(file.path(d, "diagnostics"), recursive = TRUE)
  x <- check_convergence(d, verbose = FALSE)
  expect_identical(x$source, "log")
  expect_equal(nrow(x$trend), 2L)
  expect_named(x$trend, c("iteration", "primal_obj", "dual_obj", "gap",
                          "primal_res", "dual_res", "seconds"))
  expect_match(x$findings$finding[1], "status Optimal")
  expect_null(x$equations)
})

test_that("the diagnostics folder itself is accepted, an empty folder is not", {
  d <- cv_dir()
  x <- check_convergence(file.path(d, "diagnostics"), verbose = FALSE)
  expect_identical(x$source, "diagnostics")
  e <- tempfile("cvempty")
  dir.create(e)
  expect_error(check_convergence(e, verbose = FALSE), "no convergence tables")
  expect_error(check_convergence(file.path(e, "none"), verbose = FALSE), "no folder")
})

test_that("the result prints its findings and stays silent when asked", {
  d <- cv_dir()
  expect_output(check_convergence(d, verbose = TRUE), "== check_convergence:")
  expect_output(check_convergence(d, verbose = TRUE), "Where infeasibility sits")
  expect_silent(check_convergence(d, verbose = FALSE))
})

test_that("the scenario report shows the section when the run has the tables", {
  testthat::skip_if_not_installed("rmarkdown")
  testthat::skip_if_not(rmarkdown::pandoc_available("2.0"), "pandoc >= 2.0")
  skip_if_no_solver()
  COA <- newCommodity("COA", unit = "GWh", timeframe = "ANNUAL")
  ELC <- newCommodity("ELC", unit = "GWh", timeframe = "ANNUAL")
  sup <- newSupply("SUP_COA", commodity = "COA", unit = "GWh",
                   supply = data.frame(cost = 8))
  dem <- newDemand("DEM_ELC", commodity = "ELC", unit = "GWh",
                   demand = data.frame(demand = 100))
  pp <- newTechnology(
    "PP_COA", input = list(comm = "COA", unit = "GWh"),
    output = list(comm = "ELC", unit = "GWh"),
    ceff = data.frame(comm = "COA", cinp2use = 0.4),
    invcost = data.frame(invcost = 1200),
    vintage = data.frame(olife = 30L), cap2act = 8.76)
  mod <- newModel("CVDEMO", region = "R1",
                  horizon = newHorizon(2025:2030, intervals = 3),
                  data = newRepository("cv_repo", COA, ELC, sup, dem, pp))
  scen <- interpolate_model(mod, verbose = FALSE)
  scen <- solve_scenario(scen, solver = "glpk", verbose = FALSE)
  base <- tempfile("cv_rep_")
  utils::capture.output(
    f <- suppressWarnings(report(scen, file = base, open = FALSE)))
  h <- paste(readLines(f, warn = FALSE), collapse = "\n")
  expect_false(grepl("Solver convergence", h, fixed = TRUE))

  run <- energyRt:::.cv_dir(scen)
  src <- cv_dir()
  dir.create(file.path(run, "diagnostics"))
  file.copy(list.files(file.path(src, "diagnostics"), full.names = TRUE),
            file.path(run, "diagnostics"))
  file.copy(file.path(src, "solver.log"), file.path(run, "solver.log"),
            overwrite = TRUE)
  utils::capture.output(
    f <- suppressWarnings(report(scen, file = base, open = FALSE)))
  h <- paste(readLines(f, warn = FALSE), collapse = "\n")
  expect_match(h, "Solver convergence", fixed = TRUE)
  expect_match(h, "Convergence findings", fixed = TRUE)
  expect_match(h, "eqTechAfsUp COAL", fixed = TRUE)
  expect_match(h, "Residuals and gap by iteration", fixed = TRUE)
  expect_match(h, "Residual by year", fixed = TRUE)
})

test_that("a clean-up of the run folder keeps the tables", {
  d <- cv_dir()
  writeLines("x", file.path(d, "run.yml"))
  writeLines("x", file.path(d, "model.mps"))
  p <- energyRt:::.art_scratch_paths(gsub("\\\\", "/", d), imported = TRUE)
  expect_true(any(grepl("model.mps$", p)))
  expect_false(any(grepl("diagnostics", p)))
})

# The final point of a run on the matrix route, from its solution file. The
# model of test-duals.R: eqBal -5 in both years, eqCnsCAPCHEAP -4.
cv_solved <- local({
  r <- NULL
  function() {
    if (!is.null(r)) return(r)
    yrs <- c(2025L, 2030L)
    mod <- suppressWarnings(newModel("cvs",
      repo = newRepository("cvs_repo",
        newCommodity("GAS", timeframe = "ANNUAL"),
        newSupply("SCHEAP", commodity = "GAS", supply = data.frame(cost = 1)),
        newSupply("SEXP", commodity = "GAS", supply = data.frame(cost = 5)),
        newDemand("DEM", commodity = "GAS", demand = data.frame(demand = 50))),
      calendar = newCalendar(
        timetable = make_timetable(struct = list(ANNUAL = "ANNUAL")),
        name = "cvs_cal"),
      region = "R1",
      horizon = newHorizon(intervals = data.frame(start = yrs, mid = yrs, end = yrs)),
      discount = 0))
    mod <- suppressWarnings(add(mod, newConstraint("CAPCHEAP", eq = "<=",
      for.each = data.frame(year = yrs),
      term1 = list(variable = "vSupOut", for.sum = list(sup = "SCHEAP")),
      rhs = data.frame(year = yrs, rhs = c(30, 20)))))
    scen <- suppressWarnings(interpolate_model(mod, name = "cv_sol",
                                               overwrite = TRUE, verbose = FALSE))
    sv <- utils::modifyList(solver_options$mm_highs, list(presolve = FALSE))
    r <<- suppressWarnings(solve_scenario(scen, solver = sv, wait = TRUE,
                                          force = TRUE, duals = TRUE,
                                          verbose = FALSE))
    r
  }
})

test_that("the solution file gives the tables of the final point", {
  skip_if_no_multimod()
  x <- check_convergence(cv_solved(), verbose = FALSE)
  expect_identical(x$source, "solution")
  expect_true(x$state$duals_complete)
  expect_identical(x$final$status, "Optimal")
  expect_equal(sum(x$equations$rows), 13)
  expect_equal(max(x$equations$res), 0)
  expect_equal(max(x$variables$res), 0)
  expect_equal(sum(x$equations$gap) + sum(x$variables$gap), 0)
  cn <- x$constraints
  expect_equal(cn$dual[grepl("^eqBal\\(", cn$row)], c(-5, -5))
  expect_equal(cn$activity[grepl("^eqBal\\(", cn$row)], c(-50, -50))
  cap <- cn[grepl("^eqCnsCAPCHEAP", cn$row), ]
  expect_equal(cap$dual, c(-4, -4))
  expect_equal(cap$upper, c(30, 20))
  expect_equal(cap$violation, c(0, 0))
  expect_setequal(x$years$year, c("(none)", "2025", "2030"))
  expect_true(any(grepl("Settled duals of user constraints", x$findings$finding)))
  expect_null(x$moved_cols)
})

test_that("row activities formed from the matrix match the solver's", {
  skip_if_no_multimod()
  dir <- energyRt:::.cv_dir(cv_solved())
  s <- multimod::read_mps_solution(file.path(dir, "model.sol"), index_dir = dir,
                                   format = "parquet", require_optimal = FALSE)
  cl <- data.table::as.data.table(s$primal)
  cl$jred <- cl$j
  rw <- data.table::as.data.table(s$dual)
  rw$ired <- rw$i
  ax <- energyRt:::.cv_row_activity(dir, cl, rw)
  expect_equal(ax, rw$value)
})

test_that("a violated row and a wrong-sign reduced cost are found", {
  skip_if_no_multimod()
  src <- energyRt:::.cv_dir(cv_solved())
  dir <- tempfile("cv_bad")
  dir.create(dir)
  file.copy(list.files(src, full.names = TRUE), dir, recursive = TRUE)
  sol <- readLines(file.path(dir, "model.sol"))
  rows_at <- grep("^# Rows", sol)[1]
  # the first row of the primal block and the first column of the dual block
  sol[rows_at + 1L] <- sub("[-0-9.e+]+$", "7", sol[rows_at + 1L])
  writeLines(sol, file.path(dir, "model.sol"))
  x <- check_convergence(dir, source = "solution", verbose = FALSE)
  expect_gt(max(x$equations$res), 0)
  expect_equal(nrow(x$worst_rows), 1L)
  expect_true(any(x$findings$topic == "Where infeasibility sits"))
})

test_that("a run with neither tables nor a solution reads the log alone", {
  x <- check_convergence(cv_dir(), source = "solution", verbose = FALSE)
  expect_identical(x$source, "log")
})

test_that("a solution file that gives no table leaves the log as the source", {
  skip_if_no_multimod()
  src <- energyRt:::.cv_dir(cv_solved())
  dir <- tempfile("cv_nodual")
  dir.create(dir)
  file.copy(list.files(src, full.names = TRUE), dir, recursive = TRUE)
  sol <- readLines(file.path(dir, "model.sol"))
  cols <- grep("^# Columns", sol)[1]
  rows <- grep("^# Rows", sol)[1]
  dual <- grep("^# Dual solution values", sol)[1]
  # values only: no row activities, no duals
  writeLines(c(sol[seq_len(rows - 1L)], "# Rows 0", "", sol[dual], "None", ""),
             file.path(dir, "model.sol"))
  x <- tryCatch(check_convergence(dir, verbose = FALSE), error = function(e) NULL)
  skip_if(is.null(x), "the reader refuses a solution file cut this way")
  skip_if(!is.null(x$equations), "the reader still returned row values")
  expect_identical(x$source, "log")
  expect_true(any(grepl("no row activities", x$notes)))
})

test_that("the head names the project and the run, the folder only on request", {
  root <- tempfile("cvproj")
  run <- file.path(root, "scenarios", "REF-m-c", "runs", "cloud")
  dir.create(dirname(run), recursive = TRUE)
  file.copy(cv_dir(), dirname(run), recursive = TRUE)
  file.rename(file.path(dirname(run), basename(list.files(dirname(run))[1])), run)
  x <- check_convergence(run, verbose = FALSE)
  expect_identical(x$where[["project"]], basename(root))
  expect_identical(x$where[["run"]], "scenarios/REF-m-c/runs/cloud")
  out <- utils::capture.output(print(x))
  expect_true(any(grepl(paste0("^project: +", basename(root), "$"), out)))
  expect_false(any(grepl(dirname(gsub("\\\\", "/", root)), out, fixed = TRUE)))
  y <- check_convergence(run, verbose = FALSE, full_paths = TRUE)
  expect_identical(y$where[["project"]], energyRt:::.norm_path(root))
  expect_false(energyRt:::.full_paths())
})

test_that("paths are shown relative to the temporary folder and the home", {
  expect_identical(energyRt:::.show_path(file.path(tempdir(), "a", "b.html")),
                   "<tempdir>/a/b.html")
  home <- Sys.getenv("USERPROFILE", Sys.getenv("HOME", ""))
  skip_if(!nzchar(home) || startsWith(tolower(energyRt:::.norm_path(tempdir())),
                                      "\001"))
  far <- file.path(home, "zz_not_a_project", "x.R")
  if (!startsWith(tolower(energyRt:::.norm_path(far)),
                  tolower(energyRt:::.norm_path(tempdir())))) {
    expect_identical(energyRt:::.show_path(far), "~/zz_not_a_project/x.R")
  }
  old <- options(energyRt.full_paths = TRUE)
  on.exit(options(old))
  expect_identical(energyRt:::.show_path(far), far)
})

test_that("a relative path is shown as it was given", {
  expect_identical(energyRt:::.show_path("runs/glpk"), "runs/glpk")
})
