# A scenario keeps its tables in memory or on disk, and the mode stays with it:
# in memory nothing reaches the disk before save_scenario(); on disk every
# stage leaves a folder that loads. to_disk() / to_memory() are the only moves.

stm_root <- function(...) {
  gsub("[\\/]+", "/", file.path(tempdir(), "storage-mode", ...))
}

stm_project <- function(env = parent.frame()) {
  unlink(stm_root(), recursive = TRUE)
  old <- suppressMessages(create_project(stm_root(), verbose = FALSE))
  expr <- bquote({
    old <- .(old)
    set_registry_file(old$registry_file)
    set_scenarios_path(old$scenarios_path)
    set_models_path(old$models_path)
    set_repositories_path(old$repositories_path)
    set_datasets_path(old$datasets_path)
    set_reports_path(old$reports_path)
    set_levcost_cache_path(old$levcost_cache_path)
    set_project_root(old$project_root)
    options::opt_set("ondisk", old$ondisk, env = "energyRt")
  })
  do.call(on.exit, list(expr, add = TRUE), envir = env)
  invisible(NULL)
}

stm_model <- function() sp_tech(c(100, 100, 100), optret = FALSE, name = "stm")

# every parameter table, rows sorted, set columns as character
stm_tables <- function(scen) {
  lapply(scen@modInp@parameters, function(p) {
    d <- as.data.frame(get_data_slot(p))
    d[] <- lapply(d, function(x) if (is.factor(x)) as.character(x) else x)
    if (nrow(d)) d <- d[do.call(order, unname(as.list(d))), , drop = FALSE]
    rownames(d) <- NULL
    if (nrow(d)) d else NULL
  })
}

stm_loads <- function(scen) {
  is(tryCatch(load_scenario(scen@path, env = NULL, verbose = FALSE),
              error = function(e) e), "scenario")
}

stm_objective <- function(scen) {
  get_variable(scen, "vObjective", data = TRUE)$value[1]
}

test_that("a scenario in memory touches no disk until it is saved", {
  skip_if_not(has_glpsol(), "glpsol not available")
  stm_project()
  sc <- interpolate_model(stm_model(), name = "mem", ondisk = FALSE,
                          verbose = FALSE)
  expect_true(isInMemory(sc))
  expect_false(dir.exists(sc@path))
  sc <- solve_scenario(sc, verbose = FALSE)
  expect_false(file.exists(.scen_file_path(sc@path)))

  before <- stm_tables(sc)
  saved <- save_scenario(sc, verbose = FALSE)
  # saving writes a copy; the object comes back as it was given
  expect_true(isInMemory(saved))
  expect_equal(stm_tables(saved), before)
  expect_true(stm_loads(saved))
})

test_that("a scenario on disk loads after every stage", {
  skip_if_not(has_glpsol(), "glpsol not available")
  withr::local_options(energyRt.ondisk_min_rows = 0)
  stm_project()
  sc <- interpolate_model(stm_model(), name = "dsk", ondisk = TRUE,
                          verbose = FALSE)
  expect_true(isOnDisk(sc))
  expect_true(stm_loads(sc))
  sc <- write_model(sc, verbose = FALSE)
  expect_true(stm_loads(sc))
  sc <- suppressWarnings(solve_scenario(sc, verbose = FALSE))
  expect_true(isOnDisk(sc))
  back <- load_scenario(sc@path, env = NULL, verbose = FALSE)
  expect_equal(stm_objective(back), 300)
  sc <- read_solution(sc, verbose = FALSE)
  expect_true(stm_loads(sc))
})

test_that("to_disk() and to_memory() move a scenario and keep its tables", {
  skip_if_not(has_glpsol(), "glpsol not available")
  withr::local_options(energyRt.ondisk_min_rows = 0)
  stm_project()
  sc <- interpolate_model(stm_model(), name = "mv", ondisk = FALSE,
                          verbose = FALSE)
  sc <- solve_scenario(sc, verbose = FALSE)
  before <- stm_tables(sc)

  dk <- to_disk(sc, verbose = FALSE)
  expect_true(isOnDisk(dk))
  # the status of the folder says the same without loading it
  expect_true(get_status(dk@path)$ondisk)
  expect_equal(sum(vapply(dk@modInp@parameters,
                          function(p) NROW(p@data), 1)), 0)
  expect_equal(stm_tables(dk), before)
  expect_true(stm_loads(dk))

  mm <- to_memory(dk, verbose = FALSE)
  expect_true(isInMemory(mm))
  expect_true(isInMemory(mm@modInp))
  expect_gt(sum(vapply(mm@modInp@parameters, function(p) NROW(p@data), 1)), 0)
  expect_equal(stm_tables(mm), before)
  expect_equal(stm_objective(mm), 300)

  # a loaded scenario comes into memory the same way
  ld <- load_scenario(dk@path, env = NULL, verbose = FALSE)
  lm <- to_memory(ld, verbose = FALSE)
  expect_true(isInMemory(lm))
  expect_equal(stm_tables(lm), before)
  expect_equal(stm_objective(lm), 300)
})

test_that("the mode comes from the argument, then the project, then the size", {
  stm_project()
  mod <- stm_model()
  # a small model against the available RAM stays in memory
  r <- .resolve_ondisk(NULL, mod)
  expect_false(r$ondisk)
  # an allowance it cannot fit puts it on disk
  withr::local_options(energyRt.ondisk_ram = 1e-9)
  r <- .resolve_ondisk("auto", mod)
  skip_if(is.null(r$why), "available RAM cannot be read")
  expect_true(r$ondisk)
  expect_match(r$why, "^auto: estimated ")
  sc <- interpolate_model(mod, name = "auto", verbose = FALSE)
  expect_true(isOnDisk(sc))
  expect_true(stm_loads(sc))

  withr::local_options(energyRt.ondisk_ram = 0.25)
  open_project(stm_root(), ondisk = TRUE, verbose = FALSE)
  expect_true(isOnDisk(interpolate_model(mod, name = "proj", verbose = FALSE)))
  expect_true(isInMemory(interpolate_model(mod, name = "arg", ondisk = FALSE,
                                           verbose = FALSE)))
  expect_error(interpolate_model(mod, name = "bad", ondisk = "disk",
                                 verbose = FALSE), "ondisk")
  withr::local_options(energyRt.ondisk_ram = -1)
  expect_error(.resolve_ondisk("auto", mod), "ondisk_ram")
})

test_that("a later stage records itself without rewriting the inputs", {
  skip_if_not(has_glpsol(), "glpsol not available")
  withr::local_options(energyRt.ondisk_min_rows = 0)
  stm_project()
  sc <- interpolate_model(stm_model(), name = "rec", ondisk = TRUE,
                          verbose = FALSE)
  # the model's tables sit beside the scenario file, not in it
  expect_true(dir.exists(fp(sc@path, "model")))
  mf0 <- yaml::read_yaml(fp(sc@path, "scenario.yml"))
  stores <- c(list.files(fp(sc@path, "modInp"), recursive = TRUE,
                         full.names = TRUE),
              list.files(fp(sc@path, "model"), recursive = TRUE,
                         full.names = TRUE))
  stamp0 <- file.mtime(stores)
  Sys.sleep(1.1)

  sc <- suppressWarnings(solve_scenario(sc, verbose = FALSE))
  # no input table was written again, and the manifest keeps what the full
  # record put there
  expect_identical(file.mtime(stores), stamp0)
  mf1 <- yaml::read_yaml(fp(sc@path, "scenario.yml"))
  expect_identical(mf1$model, mf0$model)
  expect_identical(mf1$tables, mf0$tables)
  expect_true(nzchar(mf1$default))
  # what the stage changed is in the record
  back <- load_scenario(sc@path, env = NULL, verbose = FALSE)
  expect_true(isTRUE(back@status$optimal))
  expect_identical(back@misc$run, sc@misc$run)
  expect_equal(stm_objective(back), 300)
  expect_equal(stm_tables(back), stm_tables(sc))
  # the input objects come back with the loaded scenario
  expect_true(length(back@model@data) > 0)
})

test_that("overwrite replaces an on-disk scenario and names the runs removed", {
  skip_if_not(has_glpsol(), "glpsol not available")
  stm_project()
  build <- function(...) {
    interpolate_model(stm_model(), name = "ow", ondisk = TRUE, ...)
  }
  sc <- build(verbose = FALSE)
  sc <- suppressWarnings(solve_scenario(sc, verbose = FALSE))
  run <- sc@misc$run
  expect_error(build(verbose = FALSE), "overwrite = TRUE")
  expect_message(sc2 <- build(overwrite = TRUE, verbose = 1),
                 paste0("1 run removed: ", run))
  expect_false(dir.exists(fp(sc2@path, "runs", run)))
  expect_true(stm_loads(sc2))

  # sealed inputs are not replaced
  suppressMessages(seal_scenario(sc2, verbose = FALSE))
  expect_error(build(overwrite = TRUE, verbose = FALSE), "sealed")
  suppressMessages(unseal_scenario(sc2, verbose = FALSE))
  expect_no_error(suppressMessages(build(overwrite = TRUE, verbose = FALSE)))
})

test_that("the pre-solve sign check reads an on-disk scenario quietly", {
  skip_if_not(has_glpsol(), "glpsol not available")
  withr::local_options(energyRt.ondisk_min_rows = 0)
  stm_project()
  sc <- interpolate_model(stm_model(), name = "sgn", ondisk = TRUE,
                          verbose = FALSE)
  # a parameter with no rows comes back from the store with no columns
  expect_no_warning(sc <- solve_scenario(sc, verbose = FALSE))
  expect_true(isTRUE(sc@status$optimal))

  # and it still refuses a negative where none is allowed
  mm <- interpolate_model(stm_model(), name = "neg", ondisk = FALSE,
                          verbose = FALSE)
  mm@modInp@parameters$pDemand@data$value[1] <- -1
  expect_error(solve_scenario(mm, verbose = FALSE), "non-negative parameter")
})
