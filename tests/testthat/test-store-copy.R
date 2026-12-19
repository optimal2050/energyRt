# Copying and moving stored entries between projects, and projects as a whole.

sc_restore <- function(old) {
  set_project_root(old$project_root)
  set_registry_file(old$registry_file)
  set_scenarios_path(old$scenarios_path)
  set_models_path(old$models_path)
  set_repositories_path(old$repositories_path)
  set_datasets_path(old$datasets_path)
  set_reports_path(old$reports_path)
  set_levcost_cache_path(old$levcost_cache_path)
}

# two empty projects side by side; the first one is left open
sc_projects <- function(env = parent.frame()) {
  base <- withr::local_tempdir(.local_envir = env)
  a <- file.path(base, "a")
  b <- file.path(base, "b")
  old <- create_project(a, verbose = FALSE)
  create_project(b, verbose = FALSE)
  open_project(a, verbose = FALSE)
  withr::defer({
    .project_unregister()
    sc_restore(old)
  }, envir = env)
  list(a = normalizePath(a, winslash = "/"), b = normalizePath(b, winslash = "/"))
}

sc_repo <- function() newRepository("sc_repo",
  newCommodity("ELC", timeframe = "ANNUAL"),
  newSupply("SUP", commodity = "ELC", supply = data.frame(cost = 2)),
  newDemand("DEM", commodity = "ELC", demand = data.frame(demand = 5)))

sc_model <- function(name = "SCM") newModel(
  name, region = "R1", discount = 0,
  calendar = newCalendar(
    timetable = make_timetable(struct = list(ANNUAL = "ANNUAL")),
    name = "sc_cal"),
  horizon = newHorizon(2020, intervals = 1),
  repo = sc_repo())

# the names a project's registry holds; every row must point inside it
sc_names <- function(root, type) {
  reg <- load_registry(file.path(root, "energyRt_registry.csv"))
  hit <- find_in_registry(reg, type = type)
  abs <- grepl("^([A-Za-z]:|/)", hit$path)
  if (any(abs)) stop("registry of ", root, " points outside: ",
                     paste(hit$path[abs], collapse = ", "))
  hit$name
}

sc_quiet <- function(expr) suppressMessages(suppressWarnings(expr))

# --------------------------------------------------------------------------- #

# Covers the R API: copy_scenario(), move_scenario()
test_that("a solved scenario is copied and moved between projects", {
  skip_if_no_solver()
  p <- sc_projects()
  scen <- sc_quiet(solve_model(sc_model(), name = "REF",
                               solver = solver_options$glpk))
  scen <- sc_quiet(save_scenario(scen))
  src <- scen@path
  obj <- getData(scen, "vObjective", merge = TRUE)$value

  dst <- sc_quiet(copy_scenario("REF", to = p$b))
  expect_true(dir.exists(dst))
  expect_true(startsWith(dst, p$b))
  expect_true(dir.exists(src))
  expect_true("REF" %in% sc_names(p$b, "scenario"))
  there <- sc_quiet(load_scenario(dst))
  expect_equal(getData(there, "vObjective", merge = TRUE)$value, obj)

  # a second time it is in the way
  expect_error(copy_scenario("REF", to = p$b), "exists")
  expect_no_error(sc_quiet(copy_scenario("REF", to = p$b, overwrite = TRUE)))

  # under another name, beside the first, in the same project
  twin <- sc_quiet(copy_scenario("REF", to = p$a, name = "REF_trial"))
  expect_true(startsWith(basename(twin), "REF_trial"))
  expect_setequal(sc_names(p$a, "scenario"), c("REF", "REF_trial"))
  t2 <- sc_quiet(load_scenario(twin))
  expect_equal(t2@name, "REF_trial")
  expect_equal(getData(t2, "vObjective", merge = TRUE)$value, obj)
  expect_error(copy_scenario("REF", to = p$a), "already there")

  # a move leaves nothing behind and both registries say so
  moved <- sc_quiet(move_scenario(twin, to = p$b))
  expect_false(dir.exists(twin))
  expect_true(dir.exists(moved))
  expect_equal(sc_names(p$a, "scenario"), "REF")
  expect_setequal(sc_names(p$b, "scenario"), c("REF", "REF_trial"))
})

# Covers the R API: copy_model(), move_model(), copy_repository(), copy_dataset()
test_that("models, repositories and datasets travel the same way", {
  p <- sc_projects()
  sc_quiet(save_model(sc_model()))
  sc_quiet(save_repository(sc_repo()))
  sc_quiet(save_dataset(data.frame(x = 1:3), "sc_data"))

  m <- sc_quiet(copy_model("SCM", to = p$b))
  expect_true(file.exists(file.path(m, "model.yml")))
  expect_equal(sc_names(p$b, "model"), "SCM")
  expect_s4_class(sc_quiet(load_model("SCM", path = m)), "model")

  m2 <- sc_quiet(copy_model("SCM", to = p$b, name = "SCM_B"))
  expect_setequal(sc_names(p$b, "model"), c("SCM", "SCM_B"))
  expect_equal(sc_quiet(load_model("SCM_B", path = m2))@name, "SCM_B")

  r <- sc_quiet(copy_repository("sc_repo", to = p$b))
  expect_equal(sc_names(p$b, "repository"), "sc_repo")
  d <- sc_quiet(copy_dataset("sc_data", to = p$b))
  expect_true("sc_data" %in% sc_names(p$b, "dataset"))
  expect_error(copy_dataset("sc_data", to = p$b, name = "other",
                            overwrite = TRUE), "not renamed")

  sc_quiet(move_model("SCM", to = p$b, overwrite = TRUE))
  expect_length(sc_names(p$a, "model"), 0L)
})

# Covers the R API: move_scenario(), copy_scenario()
test_that("what cannot be copied or moved is refused, and nothing is lost", {
  p <- sc_projects()
  scen <- sc_quiet(interpolate_model(sc_model(), name = "KEEP",
                                     ondisk = FALSE, verbose = FALSE))
  scen <- sc_quiet(save_scenario(scen))
  src <- scen@path

  expect_error(copy_scenario("KEEP", to = file.path(p$a, "nowhere")),
               "not a project")
  expect_error(copy_scenario("KEEP"), "name the folder")
  expect_error(copy_scenario("ABSENT", to = p$b), "not found")

  sc_quiet(seal_scenario("KEEP"))
  expect_error(move_scenario("KEEP", to = p$b), "sealed")
  expect_true(dir.exists(src))
  # a sealed scenario can still be copied
  expect_no_error(sc_quiet(copy_scenario("KEEP", to = p$b)))
})

# Covers the R API: copy_project(), move_project()
test_that("a project is copied and moved as a whole", {
  p <- sc_projects()
  sc_quiet(save_model(sc_model()))
  base <- dirname(p$a)

  cp <- sc_quiet(copy_project(p$a, to = file.path(base, "a_copy")))
  expect_true(file.exists(file.path(cp, "energyRt_registry.csv")))
  expect_equal(sc_names(cp, "model"), "SCM")
  expect_false(dir.exists(file.path(cp, ".sessions")))
  expect_true(dir.exists(p$a))

  expect_error(copy_project(p$a, to = p$b), "not empty")
  expect_error(copy_project(p$a, to = file.path(p$a, "inside")), "inside")
  expect_error(copy_project(file.path(base, "none"), to = file.path(base, "x")),
               "existing project")
  pkg <- file.path(base, "pkg")
  dir.create(pkg)
  writeLines("Package: somepkg", file.path(pkg, "DESCRIPTION"))
  expect_error(copy_project(p$a, to = pkg), "root of an R package")

  # the open project moves, and stays open at its new place
  mv <- sc_quiet(move_project(p$a, to = file.path(base, "a_moved")))
  expect_false(dir.exists(p$a))
  expect_equal(sc_names(mv, "model"), "SCM")
  expect_equal(normalizePath(get_project_root(), winslash = "/"),
               normalizePath(mv, winslash = "/"))
})

# Covers the R API: copy_scenario(model=)
test_that("a copy can rename the model a scenario embeds", {
  p <- sc_projects()
  scen <- sc_quiet(interpolate_model(sc_model(), name = "REF",
                                     ondisk = FALSE, verbose = FALSE))
  scen <- sc_quiet(save_scenario(scen))
  dst <- sc_quiet(copy_scenario("REF", to = p$b, model = "OTHER"))
  expect_true(grepl("OTHER", basename(dst), fixed = TRUE))
  expect_false(grepl("SCM", basename(dst), fixed = TRUE))
  there <- sc_quiet(load_scenario(dst))
  expect_equal(there@model@name, "OTHER")
  expect_equal(there@name, "REF")
  reg <- load_registry(file.path(p$b, "energyRt_registry.csv"))
  expect_equal(find_in_registry(reg, type = "scenario")$model, "OTHER")
  # the source keeps its own
  expect_equal(sc_quiet(load_scenario(scen@path))@model@name, "SCM")
})
