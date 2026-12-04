# @covers .solver_log_name .glpsol_cmdline .mm_log_default .solver_verdict depth=I

# The solver's own log. Before this, GLPK passed `--log output/solver.log` and
# the matrix route wrote `solver.log`; Pyomo, JuMP, GAMS and CBC kept nothing,
# so a long solve's progress was on a console that `verbose = FALSE` discarded
# and a detached run took with it. Each backend is now asked to log NATIVELY --
# a command-line flag or a line in its generated script -- into one place,
# `<run>/solver.log`, which is what `.solver_verdict()` reads.

.slog_model <- function() {
  tm_file <- NULL
  for (cand in c(testthat::test_path("fixtures", "testing-models.R"),
                 "data-raw/testing-models.R",
                 file.path("..", "..", "data-raw", "testing-models.R"))) {
    if (file.exists(cand)) { tm_file <- cand; break }
  }
  skip_if(is.null(tm_file), "fixtures/testing-models.R not available")
  source(tm_file, local = TRUE)
  tm_core()
}

.slog_scen <- function() {
  suppressWarnings(suppressMessages(
    interpolate_model(.slog_model(), name = "slog")))
}

# write into a bare directory: no run record, nothing to claim
.slog_write <- function(scen, preset, ...) {
  d <- file.path(tempdir(), paste0("slog_", preset, "_",
                                   paste(sample(letters, 6), collapse = "")))
  unlink(d, recursive = TRUE)
  x <- suppressWarnings(suppressMessages(
    write_model(scen, solver.dir = d, solver = solver_options[[preset]], ...)))
  list(dir = d, scen = x, cmdline = x@settings@solver$cmdline)
}

test_that("the log name is TRUE, a string, or off", {
  expect_identical(.solver_log_name(list(log = TRUE)), "solver.log")
  expect_identical(.solver_log_name(list()), "solver.log")
  expect_identical(.solver_log_name(list(log = "my.log")), "my.log")
  expect_null(.solver_log_name(list(log = FALSE)))
  # the bare value is accepted too, for the callers that hold a solver spec
  # rather than the call's arguments
  expect_identical(.solver_log_name(TRUE), "solver.log")
  expect_null(.solver_log_name(FALSE))
})

test_that("glpsol is told to log beside the run record", {
  # it used to be `output/solver.log`, one level down beside the solution
  expect_true(grepl("--log solver.log", .glpsol_cmdline(exe = "glpsol"),
                    fixed = TRUE))
  expect_false(grepl("--log", .glpsol_cmdline(exe = "glpsol", log = NULL),
                     fixed = TRUE))
  expect_true(grepl("--log my.log", .glpsol_cmdline(exe = "glpsol",
                                                    log = "my.log"),
                    fixed = TRUE))
})

test_that("every script backend carries the log through the write stage", {
  scen <- .slog_scen()

  g <- .slog_write(scen, "glpk")
  expect_true(grepl("--log solver.log", g$cmdline, fixed = TRUE))
  g0 <- .slog_write(scen, "glpk", log = FALSE)
  expect_false(grepl("--log", g0$cmdline, fixed = TRUE))

  # GAMS: `lo=4` writes the file AND keeps the console
  gm <- .slog_write(scen, "gams_csv_cplex")
  expect_true(grepl("lo=4 lf=solver.log", gm$cmdline, fixed = TRUE))
  gm0 <- .slog_write(scen, "gams_csv_cplex", log = FALSE)
  expect_false(grepl("lf=", gm0$cmdline, fixed = TRUE))

  # Pyomo: a module-level name the template passes to `opt.solve(logfile = )`
  py <- .slog_write(scen, "pyomo_cbc")
  pyl <- readLines(file.path(py$dir, "energyRt.py"), warn = FALSE)
  expect_true(any(pyl == 'log_file = "solver.log"'))
  py0 <- .slog_write(scen, "pyomo_cbc", log = FALSE)
  pyl0 <- readLines(file.path(py0$dir, "energyRt.py"), warn = FALSE)
  expect_true(any(pyl0 == 'log_file = ""'))

  # JuMP: an optimizer attribute, in the block the script includes
  jl <- .slog_write(scen, "julia_highs")
  jll <- readLines(file.path(jl$dir, "inc3.jl"), warn = FALSE)
  expect_true(any(grepl('"log_file", "solver.log"', jll, fixed = TRUE)))
  jl0 <- .slog_write(scen, "julia_highs", log = FALSE)
  jll0 <- readLines(file.path(jl0$dir, "inc3.jl"), warn = FALSE)
  expect_false(any(grepl("log_file", jll0, fixed = TRUE)))

  # `log_file` is a HiGHS attribute: CPLEX stops on it, so it gets none, and
  # its own block is written as it is
  jc <- .slog_write(scen, "julia_cplex")
  expect_false(any(grepl("log_file",
                         readLines(file.path(jc$dir, "inc3.jl"), warn = FALSE),
                         fixed = TRUE)))
  jcb <- .slog_write(scen, "julia_cplex_barrier")
  jcbl <- readLines(file.path(jcb$dir, "inc3.jl"), warn = FALSE)
  expect_true(any(grepl("CPXPARAM_LPMethod", jcbl, fixed = TRUE)))
  expect_false(any(grepl("log_file", jcbl, fixed = TRUE)))

  unlink(c(g$dir, g0$dir, gm$dir, gm0$dir, py$dir, py0$dir, jl$dir, jl0$dir,
           jc$dir, jcb$dir),
         recursive = TRUE)
})

test_that("a JuMP preset sets only its own solver's attributes", {
  highs_only <- c("log_file", "run_crossover", "user_bound_scale", "presolve",
                  "simplex_max_concurrency", '"solver"')
  jump <- Filter(function(s) identical(s$lang, "JuMP"), solver_options)
  for (s in jump) {
    txt <- paste(s$inc3, collapse = "\n")
    if (!identical(s$solver, "HiGHS")) {
      for (a in highs_only) expect_false(grepl(a, txt, fixed = TRUE), info = s$name)
    }
    if (!identical(s$solver, "CPLEX")) {
      expect_false(grepl("CPXPARAM", txt, fixed = TRUE), info = s$name)
    }
  }
  expect_null(.jump_log_line("solver.log", "CPLEX"))
  expect_null(.jump_log_line("solver.log", "Cbc"))
  expect_match(.jump_log_line("solver.log", "HiGHS"), '"log_file", "solver.log"',
               fixed = TRUE)
  expect_warning(o <- with_solver_log(solver_options$julia_cplex),
                 "no log-file attribute")
  expect_identical(o, solver_options$julia_cplex)
})

test_that("the matrix route takes its log from the solver spec", {
  # `mm_run()` and the detached child never see the call's arguments, so the
  # choice travels on the spec that `.executeScenario()` mirrored it onto.
  a <- .mm_solve_args(solver_options$mm_highs, "D:/run")
  expect_true("log" %in% names(a))
  expect_identical(
    .mm_log_default(a$control, "D:/run", a$solver, a$log)$log_file,
    "D:/run/solver.log")
  expect_null(
    .mm_log_default(a$control, "D:/run", a$solver, FALSE)$log_file)
  expect_identical(
    .mm_log_default(a$control, "D:/run", a$solver, "gpu.log")$log_file,
    "D:/run/gpu.log")
  # cuOpt's output is kept beside the run too, not in a temporary file
  expect_identical(.mm_log_default(list(), "D:/run", "cuopt", TRUE)$log_file,
                   "D:/run/solver.log")
  expect_null(.mm_log_default(list(), "D:/run", "cuopt", FALSE)$log_file)
})

test_that("a failed run records why, and a later close clears it", {
  d <- withr::local_tempdir()
  yaml::write_yaml(list(label = "x", status = "running",
                        started = "2026-01-01T00:00:00Z"), file.path(d, "run.yml"))
  msg <- paste0("cuOpt stopped by the watchdog: objective beyond 1e+20 for 15 ",
                "log lines (primal -6.72e+20, dual 762). Log: C:/tmp/x.log\n",
                "  17000 -6.7e+20")
  .run_record_close(d, "failed", reason = msg)
  rec <- yaml::read_yaml(file.path(d, "run.yml"))
  expect_identical(rec$status, "failed")
  expect_match(rec$reason, "^cuOpt stopped by the watchdog: objective beyond")
  expect_false(grepl("Log:|17000", rec$reason))
  expect_match(.solve_error_hint(msg), "infeasible or unbounded")
  expect_identical(.solve_error_hint("out of memory"), "")
  .run_record_close(d, "finished", objective = 1)
  expect_null(yaml::read_yaml(file.path(d, "run.yml"))$reason)
})

test_that("the verdict is read from either log location", {
  for (where in c(".", "output")) {
    d <- file.path(tempdir(), paste0("slog_v_", nchar(where)))
    unlink(d, recursive = TRUE)
    dir.create(file.path(d, "output"), recursive = TRUE, showWarnings = FALSE)
    writeLines(c("Reading model section...",
                 "PROBLEM HAS NO PRIMAL FEASIBLE SOLUTION"),
               file.path(d, where, "solver.log"))
    v <- .solver_verdict(d)
    expect_match(v %||% "", "INFEASIBLE", info = where)
    unlink(d, recursive = TRUE)
  }
})

test_that("`log` is routed to the write stage, not to interpolation", {
  expect_true("log" %in% .solve_arg_names())
  expect_true("log" %in% names(formals(solve_scenario)))
  expect_true("log" %in% names(formals(write_model)))
})
