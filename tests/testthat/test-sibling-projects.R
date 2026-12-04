# Projects side by side under one parent folder: listing them, and reading a
# scenario of one from another by "project::scenario" or `project =`.

.sp_restore <- function(old) {
  set_project_root(old$project_root)
  set_registry_file(old$registry_file)
  set_scenarios_path(old$scenarios_path)
  set_models_path(old$models_path)
  set_repositories_path(old$repositories_path)
  set_datasets_path(old$datasets_path)
  set_reports_path(old$reports_path)
  set_levcost_cache_path(old$levcost_cache_path)
  options::opt_set("ondisk", old$ondisk, env = "energyRt")
}

# two projects, `alpha` and `beta`, and a folder that is not one; `alpha` open
.sp_projects <- function(env = parent.frame()) {
  parent <- normalizePath(withr::local_tempdir(.local_envir = env),
                          winslash = "/")
  a <- file.path(parent, "alpha")
  b <- file.path(parent, "beta")
  old <- create_project(a, ondisk = FALSE, verbose = FALSE)
  create_project(b, ondisk = FALSE, verbose = FALSE)
  dir.create(file.path(parent, "notes"))
  open_project(a, verbose = FALSE)
  withr::defer({
    .project_unregister()
    .sp_restore(old)
  }, envir = env)
  list(parent = parent, alpha = a, beta = b)
}

.sp_iv <- function() {
  data.frame(start = c(2025, 2026, 2036),
             mid   = c(2025, 2030, 2040),
             end   = c(2025, 2035, 2045))
}

.sp_model <- function(horizon) {
  cal <- newCalendar(timetable = make_timetable(
    struct = list(ANNUAL = "ANNUAL", SL = sprintf("s%02d", 1:4))),
    name = "spcal")
  newModel("sp_mod", region = "R1", discount = 0.05, calendar = cal,
           horizon = horizon,
           repo = newRepository("sprepo",
             newCommodity("ELC", timeframe = "SL"),
             newCommodity("GAS", timeframe = "ANNUAL"),
             newSupply("SUP", commodity = "GAS",
                       supply = data.frame(region = "R1", cost = 15)),
             newTechnology("NEW", input = list(comm = "GAS"),
                           output = list(comm = "ELC"),
                           ceff = data.frame(comm = "GAS", cinp2use = 1),
                           invcost = list(invcost = 900),
                           olife = list(olife = 30), cap2act = 1),
             newDemand("DEM", commodity = "ELC",
                       demand = data.frame(
                         region = "R1", year = c(2025L, 2030L, 2040L),
                         demand = c(40, 60, 80)))))
}

test_that("the projects next to the open one are listed", {
  pj <- .sp_projects()
  lp <- list_projects()
  expect_identical(lp$project, c("alpha", "beta"))
  expect_identical(lp$open, c(TRUE, FALSE))
  expect_identical(lp$scenarios, c(0L, 0L))
  expect_identical(lp$path, c(pj$alpha, pj$beta))
  expect_identical(list_projects(pj$parent)$project, c("alpha", "beta"))

  expect_identical(project_path("beta"), pj$beta)
  expect_identical(project_path("alpha"), pj$alpha)
  expect_error(project_path("gamma"), "No project 'gamma'.*alpha, beta")
  expect_error(project_path("notes"), "No project 'notes'")
})

test_that("a project is named by a prefix, by `project =`, or by both", {
  pj <- .sp_projects()
  spec <- energyRt:::.project_spec
  expect_identical(spec("S1"), list(project = NULL, name = "S1", root = NULL))
  expect_identical(spec("beta::S1"),
                   list(project = "beta", name = "S1", root = pj$beta))
  expect_identical(spec("S1", "beta"), spec("beta::S1"))
  expect_identical(spec("beta::S1", "beta"), spec("beta::S1"))
  # the open project's own name is the open project
  expect_null(spec("alpha::S1")$root)
  expect_error(spec("beta::S1", "alpha"),
               "Two projects are named for one scenario")
  expect_error(spec("::S1"), "project::scenario")
  expect_error(spec("beta::"), "project::scenario")
  expect_error(spec("gamma::S1"), "No project 'gamma'")
})

test_that("a scenario of a sibling project is read by name", {
  pj <- .sp_projects()
  s <- suppressMessages(suppressWarnings(interpolate_model(
    .sp_model(newHorizon(intervals = .sp_iv(), name = "h")), name = "S1",
    ondisk = FALSE, verbose = FALSE)))
  s <- suppressMessages(save_scenario(s, verbose = FALSE))
  at <- normalizePath(s@path, winslash = "/")

  open_project(pj$beta, verbose = FALSE)
  expect_identical(list_projects()$scenarios, c(1L, 0L))
  expect_error(getScenario("S1"), "was not found")

  expect_identical(normalizePath(scenario_path("alpha::S1"), winslash = "/"),
                   at)
  expect_identical(scenario_path("S1", project = "alpha"),
                   scenario_path("alpha::S1"))
  g1 <- suppressMessages(getScenario("alpha::S1"))
  expect_s4_class(g1, "scenario")
  expect_identical(g1@name, "S1")
  expect_identical(normalizePath(g1@path, winslash = "/"), at)
  g2 <- suppressMessages(getScenario("S1", project = "alpha"))
  expect_identical(g2@name, "S1")
  l1 <- suppressMessages(load_scenario("alpha::S1", verbose = FALSE))
  expect_identical(l1@name, "S1")
  l2 <- suppressMessages(load_scenario("S1", project = "alpha",
                                       verbose = FALSE))
  expect_identical(l2@name, "S1")

  expect_error(getScenario("alpha::S1", project = "beta"),
               "Two projects are named")
  expect_error(getScenario("alpha::nope"),
               "'nope' was not found in project 'alpha'")
  expect_error(load_scenario("alpha::nope"),
               "'nope' was not found in project 'alpha'")
  expect_error(scenario_path("alpha::nope"), "project 'alpha'")
  expect_error(load_scenario(at, project = "alpha"), "goes with a scenario name")
  # nothing was registered in the project that only read
  expect_identical(nrow(find_in_registry(load_registry(), type = "scenario")),
                   0L)
})

test_that("a base year solved in a sibling project is carried and linked", {
  skip_if_no_solver()
  pj <- .sp_projects()
  mk <- function() .sp_model(newHorizon(intervals = .sp_iv(),
                                        base_year = 2025, name = "h25"))
  scen_BY <- suppressMessages(interpolate_model(
    mk(), name = "BY2025", horizon_segment = "base_year",
    base_year_capacity = "free", ondisk = FALSE, verbose = FALSE))
  scen_BY <- suppressMessages(solve_scenario(
    scen_BY, solver = solver_options$glpk, verbose = FALSE))
  expect_true(isTRUE(scen_BY@status$optimal))
  scen_BY <- suppressMessages(save_scenario(scen_BY, verbose = FALSE))

  open_project(pj$beta, verbose = FALSE)
  said <- character()
  ref <- withCallingHandlers(
    interpolate_model(mk(), name = "REF", ondisk = FALSE,
                      base_year_scenario = "alpha::BY2025", verbose = TRUE),
    message = function(m) {
      said <<- c(said, conditionMessage(m))
      invokeRestart("muffleMessage")
    })
  expect_match(grep("taken from", said, value = TRUE),
               "Base year 2025 is taken from 'alpha::BY2025'")
  link <- ref@misc$base_year
  expect_identical(link$scenario, "BY2025")
  expect_identical(link$project, "alpha")
  expect_true(nzchar(link$hash))
  expect_identical(energyRt:::.baseyear_link_spec(link, run = FALSE),
                   "alpha::BY2025")

  # the same carry as from the object itself
  obj <- suppressMessages(interpolate_model(
    mk(), name = "REF_obj", ondisk = FALSE, base_year_scenario = scen_BY,
    verbose = FALSE))
  expect_identical(obj@misc$base_year$hash, link$hash)
  expect_identical(obj@misc$base_year$project, "alpha")

  # the link is written, and reopens from either project
  ref <- suppressMessages(save_scenario(ref, verbose = FALSE))
  mf <- yaml::read_yaml(file.path(ref@path, "scenario.yml"))
  expect_identical(mf$base_year$project, "alpha")
  back <- suppressMessages(load_scenario("REF", verbose = FALSE))
  lk <- energyRt:::.baseyear_link_of(back)
  expect_identical(lk$project, "alpha")
  expect_s4_class(energyRt:::.baseyear_link_open(lk), "scenario")
  open_project(pj$alpha, verbose = FALSE)
  expect_s4_class(energyRt:::.baseyear_link_open(lk), "scenario")
})
