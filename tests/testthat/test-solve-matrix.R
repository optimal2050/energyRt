# =============================================================================
# backend = "mm": the model solved through an MPS matrix by multimod::solve_mps()
# =============================================================================
#
# The preset is mapped to solve_mps()'s solver, place and options by a pure
# function (tested without a solver). Running the solvers is multimod's and is
# tested there; here the small model goes through the routes this machine can
# reach.

test_that("each matrix preset maps to its solver and place", {
  m <- function(n) .mm_solve_args(solver_options[[n]], "C:/r", "s")[c("solver", "where")]
  expect_identical(m("mm_highs"), list(solver = "highs", where = "local"))
  expect_identical(m("mm_julia_highs_barrier"), list(solver = "julia_highs", where = "local"))
  expect_identical(m("mm_cuopt_wsl"), list(solver = "cuopt", where = "wsl"))
  expect_identical(.mm_solve_args(solver_options$mmcloud, "C:/r", "s")$service,
                   "default")
})

test_that("cuOpt options and the WSL install come from the preset, then ENERGYRT_*", {
  withr::local_envvar(ENERGYRT_WSL_USER = NA, ENERGYRT_CUOPT_CLI = NA)
  a <- .mm_solve_args(solver_options$mm_cuopt_wsl_crossover, "C:/r")
  expect_identical(a$control, list(method = 1L, time_limit = 7200,
                                   options = "--crossover 1"))
  expect_identical(a$sol_file, file.path("C:/r", "model.sol"))
  withr::local_envvar(ENERGYRT_WSL_USER = "envuser", ENERGYRT_CUOPT_CLI = "/env/cuopt_cli")
  a <- .mm_solve_args(solver_options$mm_cuopt_wsl, "C:/r")
  expect_identical(a$control$wsl_user, "envuser")
  expect_identical(a$control$cuopt_cli, "/env/cuopt_cli")
  s <- solver_options$mm_cuopt_wsl
  s$wsl_user <- "me"
  expect_identical(.mm_solve_args(s, "C:/r")$control$wsl_user, "me")
})

test_that("the Python-interface WSL preset passes the interface and the warm-start files", {
  withr::local_envvar(ENERGYRT_WSL_USER = NA, ENERGYRT_CUOPT_CLI = NA)
  a <- .mm_solve_args(solver_options$mm_cuopt_wsl_py, "C:/r")
  expect_identical(a[c("solver", "where")], list(solver = "cuopt", where = "wsl"))
  expect_identical(a$control, list(method = 1L, time_limit = 7200, api = "python"))
  s <- solver_options$mm_cuopt_wsl_py
  s$gpu_save_warm_start <- TRUE
  s$gpu_warm_start <- "C:/old/warm_start.pkl"
  a <- .mm_solve_args(s, "C:/r")$control
  expect_true(a$save_warm_start)
  expect_identical(a$warm_start, "C:/old/warm_start.pkl")
})

# The queue's transport belongs to mmcloud: what the preset decides here is the
# solver, the service and the queue's own settings, which travel to solve.yml.
test_that("the queue preset carries the service, its settings and the label", {
  withr::local_envvar(ENERGYRT_WSL_USER = NA, ENERGYRT_CUOPT_CLI = NA)
  s <- solver_options$mmcloud
  s$service_urgency <- "high"
  a <- .mm_solve_args(s, "C:/r", "BY25")
  # "auto": the service chooses, so nothing is set unless the preset sets it
  expect_identical(a$solver, "auto")
  expect_identical(a[c("service", "service_urgency", "label")],
                   list(service = "default", service_urgency = "high", label = "BY25"))
  expect_length(a$control, 0)
  # fine settings on the preset travel as for a local cuOpt solve
  s$gpu_method <- 2L
  s$gpu_time_limit <- 600
  s$gpu_solver_options <- "--crossover 1"
  expect_identical(.mm_solve_args(s, "C:/r")$control,
                   list(method = 2L, time_limit = 600, options = "--crossover 1"))
  expect_null(.mm_solve_args(solver_options$mm_cuopt_wsl, "C:/r")$service)
  # "auto" without a service has nothing to choose for it
  expect_error(.mm_solve_args(list(name = "x", lang = "mm", backend = "mm",
                                   mm_solver = "auto"), "C:/r"),
               "needs a solve service")
})

test_that("the solution is decoded in the format of the solver that ran", {
  expect_identical(.mm_sol_format(list(solver = "auto"), list(solver = "cuopt")), "cuopt")
  expect_identical(.mm_sol_format(list(solver = "cuopt"), list()), "cuopt")
  expect_identical(.mm_sol_format(list(solver = "highs"), list()), "highs")
})

test_that("cuOpt settings travel to the queue in its parameter names", {
  p <- .service_params(list(method = 1L, time_limit = 600, presolve = 0,
                            options = "--crossover 1 --pdlp-solver-mode 1",
                            wsl_user = "os", cuopt_cli = "/x", api = "python"))
  expect_identical(p, list(method = 1L, presolve = 0L, crossover = 1, pdlp_solver_mode = 1))
  # nothing set, nothing sent: the service chooses
  expect_identical(.service_params(list()), list())
  expect_error(.service_params(list(options = "--crossover")), "pairs")
})

test_that("the service's watchdog is switched off from the preset", {
  sent <- function(s) .service_params(.mm_solve_args(s, "C:/r")$control)$infeasibility_watchdog
  s <- solver_options$mmcloud
  expect_identical(s$watchdog, "infeasibility")
  expect_null(sent(s))                    # on: the service's default, nothing sent
  s$watchdog <- character()
  expect_identical(sent(s), FALSE)
  s$watchdog <- NULL                      # an earlier preset without the field
  expect_null(sent(s))
  s$watchdog <- c("infeasibility", "stall")
  expect_error(.mm_solve_args(s, "C:/r"), "unknown watchdog 'stall'")
  # a local cuOpt never sees the service's check
  l <- solver_options$mm_cuopt_wsl
  l$watchdog <- character()
  expect_null(.mm_solve_args(l, "C:/r")$control$infeasibility_watchdog)
})

test_that("settings stored by earlier versions map to the same solver and place", {
  # the rented-GPU route is gone: a stored spec says so and names the queue preset
  old_cloud <- list(name = "mmcloud", lang = "mm", backend = "mmcloud", gpu_method = 1L)
  expect_error(.mm_solve_args(old_cloud, "C:/r"), "solver_options\\$mmcloud")
  old_remote <- list(name = "mm_cuopt_cloud", lang = "mm", backend = "mm",
                     mm_solver = "cuopt", where = "remote")
  expect_error(.mm_solve_args(old_remote, "C:/r"), "'remote' route is gone")
  old_wsl <- list(name = "mm_cuopt_wsl", lang = "mm", backend = "mm", mm_engine = "cuopt_wsl")
  expect_identical(.mm_solve_args(old_wsl, "C:/r")[c("solver", "where")],
                   list(solver = "cuopt", where = "wsl"))
  old_julia <- list(name = "x", lang = "mm", backend = "mm", mm_engine = "julia")
  expect_identical(.mm_solve_args(old_julia, "C:/r")$solver, "julia_highs")
})

test_that("hf_* fields are refused with their new names", {
  expect_error(.reject_legacy_solver_fields(list(hf_flavor = "h200")),
               "hf_flavor -> cloud_flavor")
})

test_that("the output templates give every variable's dimensions in order", {
  d <- .template_dim_names(.modelCode[["PYOMOConcreteOutput"]])
  expect_identical(d$dim[d$symbol == "vTechCap"], c("tech", "region", "year"))
  expect_identical(d$dim[d$symbol == "vTradeIr"],
                   c("trade", "comm", "src", "dst", "year", "timeslice",
                     "wyear"))
  expect_false("vObjective" %in% d$symbol)   # a scalar: no dimensions
  expect_true(all(tapply(d$position, d$symbol, function(p) identical(p, seq_along(p)))))
  expect_error(.template_dim_names(c('f = open("output/vX.csv", "w")', 'g()')),
               "Unexpected output template")
  # the JuMP template gives the same dimensions
  j <- .template_dim_names(.modelCode[["JuMPOutput"]])
  common <- intersect(unique(d$symbol), unique(j$symbol))
  expect_gt(length(common), 80)
  key <- function(x) paste(x$symbol, x$position, x$dim)
  expect_setequal(key(d[d$symbol %in% common, ]), key(j[j$symbol %in% common, ]))
})

test_that("each script writer leaves its matrix and index files", {
  expect_identical(.matrix_writer(list(lang = "JuMP")), "julia")
  expect_identical(.matrix_writer(list(lang = "PYOMO")), "pyomo")
  expect_identical(.matrix_writer_files("julia"),
                   c("model.mps", "model_col_index.arrow", "model_row_index.arrow"))
  expect_match(solver_options$julia_mps$inc3, 'write_to_file(model, "model.mps")', fixed = TRUE)
})

test_that("the Pyomo matrix preset writes the index tables beside the matrix", {
  hook <- solver_options$pyomo_mps$inc4
  expect_match(hook, "model_col_index.parquet", fixed = TRUE)
  expect_match(hook, "model_row_index.parquet", fixed = TRUE)
  expect_match(hook, "'c_e_' + _lab + '_'", fixed = TRUE)
})

test_that("the definitions substituted at build time come from the preset", {
  skip_if_not("substitute" %in% names(formals(multimod::write_mps)))
  m <- list(equations = list(eqTechActSng = 1, eqTechAfUp = 1, eqBal = 1))
  expect_identical(.mm_substitute(list(), m), "eqTechActSng")
  m$equations$eqTechAfFx <- 1
  m$equations$eqDemInp <- 1
  expect_identical(.mm_substitute(list(), m), c("eqTechAfFx", "eqTechActSng", "eqDemInp"))
  expect_identical(.mm_substitute(list(substitute = character()), m), character())
  expect_identical(.mm_substitute(list(substitute = "eqTechAfFx"), m), "eqTechAfFx")
  # the commodity totals come last, after the totals they sum, and only with
  # a multimod that composes roll-ups
  m$equations$eqOutTot <- 1
  m$equations$eqInpTot <- 1
  m$equations$eqTechOutTot <- 1
  d <- .mm_substitute(list(), m)
  if (.mm_substitutes_rollups()) {
    expect_identical(d, c("eqTechAfFx", "eqTechActSng", "eqTechOutTot", "eqDemInp", "eqOutTot", "eqInpTot"))
  } else {
    expect_false(any(c("eqOutTot", "eqInpTot") %in% d))
  }
})

test_that("highs_options must be a named list", {
  s <- solver_options$mm_highs
  s$highs_options <- list("ipm")
  expect_error(.mm_solve_args(s, "C:/r"), "named list of HiGHS options")
})

# DEM 100 met by a supply at 2 and an import at 3 capped at 40:
# supply 100 x 2 = 200 (the import is dearer and never used)
small_model <- function() {
  cal <- newCalendar(timetable = make_timetable(struct = list(ANNUAL = "ANNUAL")), name = "sm_cal")
  newModel("sm",
    repo = newRepository("sm_repo",
      newCommodity("ELC", timeframe = "ANNUAL"),
      newDemand("DEM", commodity = "ELC", demand = data.frame(demand = 100)),
      newSupply("SUP", commodity = "ELC", supply = data.frame(cost = 2)),
      newImport("IMP", commodity = "ELC", import = data.frame(price = 3, imp.up = 40))),
    calendar = cal, region = "R1", horizon = newHorizon(2025), discount = 0)
}

test_that("the small model solves to the same objective through HiGHS", {
  skip_on_cran()
  skip_if_not_installed("multimod")
  skip_if_not_installed("highs")
  scen <- suppressMessages(suppressWarnings(interpolate_model(small_model(), name = "sm")))
  scen <- .fork_solve(scen, solver_options$mm_highs)
  expect_equal(.fork_objective(scen), 200, tolerance = 1e-6)
})

test_that("after the decode the matrix stays gzipped, and plain with keep_mps", {
  skip_on_cran()
  skip_if_not_installed("multimod")
  skip_if_not_installed("highs")
  scen <- suppressMessages(suppressWarnings(interpolate_model(small_model(), name = "sm")))
  for (keep in c(FALSE, TRUE)) {
    d <- withr::local_tempdir()
    s <- solver_options$mm_highs
    s$keep_mps <- keep
    out <- suppressMessages(suppressWarnings(
      solve_scenario(scen, solver = s, solver.dir = d, transient = FALSE, force = TRUE)))
    expect_equal(.fork_objective(out), 200, tolerance = 1e-6)
    expect_identical(file.exists(file.path(d, "model.mps")), keep)
    expect_true(file.exists(file.path(d, "model_col_index.parquet")))
    if (!keep) {
      # the archive is the matrix: mm_run() solves the run again from it
      gz <- file.path(d, "model.mps.gz")
      expect_true(file.exists(gz))
      expect_match(readLines(gzfile(gz), n = 1), "^NAME")
      expect_false(file.exists(paste0(gz, ".part")))
    }
  }
})

test_that("gzip in blocks gives back the same bytes", {
  f <- withr::local_tempfile(fileext = ".mps")
  set.seed(3)
  writeBin(as.raw(sample(0:255, 300000, replace = TRUE)), f)
  gz <- paste0(f, ".gz")
  .gzip_file(f, gz, block = 65536L)
  con <- gzfile(gz, "rb")
  back <- readBin(con, "raw", 1e6)
  close(con)
  expect_identical(back, readBin(f, "raw", 1e6))
})

skip_if_no_cuopt_wsl <- function() {
  skip_on_cran()
  skip_if_not_installed("multimod")
  if (.Platform$OS.type != "windows") skip("WSL route: Windows only")
  a <- .mm_solve_args(solver_options$mm_cuopt_wsl, tempdir())$control
  user <- if (is.null(a$wsl_user)) character(0) else c("-u", a$wsl_user)
  ok <- tryCatch(suppressWarnings(system2("wsl", c(user, "-e", a$cuopt_cli %||% "cuopt_cli",
                                                   "--version"),
                                          stdout = FALSE, stderr = FALSE)) == 0,
                 error = function(e) FALSE)
  if (!isTRUE(ok)) skip("cuopt_cli not reachable through WSL")
}

test_that("cuOpt through WSL solves the small model to the HiGHS objective", {
  skip_if_no_cuopt_wsl()
  scen <- suppressMessages(suppressWarnings(interpolate_model(small_model(), name = "sm")))
  scen <- .fork_solve(scen, solver_options$mm_cuopt_wsl)
  expect_equal(.fork_objective(scen), 200, tolerance = 1e-3)
  sup <- as.data.frame(getData(scen, "vSupOut", merge = TRUE))
  expect_equal(sum(sup$value), 100, tolerance = 1e-3)
})
