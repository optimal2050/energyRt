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

test_that("a scenario derived from a base goes on disk when asked", {
  withr::local_options(energyRt.ondisk_min_rows = 0)
  stm_project()
  mod <- stm_model()
  ref <- interpolate_model(mod, name = "REF", ondisk = FALSE, verbose = FALSE)
  tax <- newTax("TX", comm = "ELC", tax = data.frame(out = 10))
  mem <- suppressMessages(interpolate_model(mod, tax, name = "DERM",
                                            base = ref, ondisk = FALSE,
                                            verbose = FALSE))
  dsk <- suppressMessages(interpolate_model(mod, tax, name = "DERD",
                                            base = ref, ondisk = TRUE,
                                            verbose = FALSE))
  expect_false(is.null(mem@misc$base))            # the derived route was taken
  expect_true(isInMemory(mem))
  expect_true(isOnDisk(dsk))
  expect_equal(stm_tables(dsk), stm_tables(mem))
  expect_true(stm_loads(dsk))
})

test_that("solve_model() builds a bare scenario with the settings it carries", {
  skip_if_not(has_glpsol(), "glpsol not available")
  stm_project()
  mod <- stm_model()
  ref <- interpolate_model(mod, name = "REFS", ondisk = FALSE, verbose = FALSE)
  st <- ref@settings
  st@horizon <- newHorizon(intervals = as.data.frame(
    st@horizon@intervals)[1:2, c("start", "mid", "end")])
  bare <- newScenario("BARE", model = mod, settings = st)
  sol <- suppressMessages(solve_model(bare, ondisk = FALSE, verbose = FALSE))
  expect_true(isTRUE(sol@status$optimal))
  expect_length(sol@modInp@sets$year, 2L)
  # a scenario given none is built on the model's own
  sol0 <- suppressMessages(solve_model(newScenario("BARE0", model = mod),
                                       ondisk = FALSE, verbose = FALSE))
  expect_length(sol0@modInp@sets$year, length(ref@modInp@sets$year))
})

test_that("a build under `auto` that outgrows its allowance continues on disk", {
  withr::local_options(energyRt.ondisk_min_rows = 0)
  stm_project()
  mod <- stm_model()
  mem <- interpolate_model(mod, name = "dynm", ondisk = FALSE, verbose = FALSE)
  # the estimate says it fits; the build then reports a gigabyte of growth
  calls <- 0L
  testthat::local_mocked_bindings(
    .scenario_ram_estimate = function(object) 0,
    .ondisk_ram_limit = function(avail) 1e6,
    .mem_used = function() {
      calls <<- calls + 1L
      if (calls == 1L) 0 else 2^30
    })
  said <- character()
  dyn <- withCallingHandlers(
    interpolate_model(mod, name = "dyn", ondisk = "auto", verbose = 1),
    message = function(m) {
      said <<- c(said, conditionMessage(m))
      invokeRestart("muffleMessage")
    })
  expect_true(any(grepl("continuing on disk", said)))
  expect_true(isOnDisk(dyn))
  expect_true(isOnDisk(dyn@modInp))
  expect_equal(stm_tables(dyn), stm_tables(mem))
  expect_true(stm_loads(dyn))
  # a folder that exists is not taken over without `overwrite`
  calls <- 0L
  expect_message(interpolate_model(mod, name = "dyn", ondisk = "auto",
                                   verbose = 1),
                 "stays in memory because")
})

test_that("a scenario left in memory under `auto` moves once it has outgrown it", {
  skip_if_not(has_glpsol(), "glpsol not available")
  withr::local_options(energyRt.ondisk_min_rows = 0)
  stm_project()
  sc <- interpolate_model(stm_model(), name = "grow", ondisk = "auto",
                          verbose = FALSE)
  skip_if(is.null(sc@misc$ondisk_auto), "available RAM cannot be read")
  expect_true(isInMemory(sc))
  # an explicit FALSE carries no allowance and is never moved
  expect_null(interpolate_model(stm_model(), name = "stay", ondisk = FALSE,
                                verbose = FALSE)@misc$ondisk_auto)
  sc@misc$ondisk_auto <- 1          # one byte: outgrown
  expect_message(sol <- solve_scenario(sc, verbose = 1), "moving it to disk")
  expect_true(isOnDisk(sol))
  expect_equal(stm_objective(sol), 300)
  expect_true(stm_loads(sol))
})

test_that("runs of earlier inputs are marked stale, or removed with overwrite", {
  skip_if_not(has_glpsol(), "glpsol not available")
  stm_project()
  a <- stm_model()
  b <- sp_tech(c(100, 120, 140), optret = FALSE, name = "stm")
  build <- function(m, ..., verbose = FALSE) {
    interpolate_model(m, name = "stale", ondisk = FALSE, verbose = verbose,
                      ...)
  }
  s1 <- build(a)
  # the same inputs built twice are the same inputs
  expect_identical(.inputs_id(build(a)), .inputs_id(s1))
  s1 <- solve_scenario(s1, run = "first", verbose = FALSE)
  s1 <- save_scenario(s1, verbose = FALSE)
  expect_identical(scenario_runs(s1)$stale, FALSE)

  s2 <- build(b)
  expect_false(identical(.inputs_id(s2), .inputs_id(s1)))
  s2 <- solve_scenario(s2, run = "second", verbose = FALSE)
  expect_message(s2 <- save_scenario(s2, verbose = 1),
                 "1 run of earlier inputs kept and marked stale .*: first")
  rr <- scenario_runs(s2)
  expect_identical(rr$stale[match(c("first", "second"), rr$run)],
                   c(TRUE, FALSE))
  # the mark survives a reload
  ld <- load_scenario(s2@path, env = NULL, verbose = FALSE)
  rl <- scenario_runs(ld)
  expect_identical(rl$stale[match(c("first", "second"), rl$run)],
                   c(TRUE, FALSE))

  # overwrite = TRUE starts the folder afresh, in memory too
  expect_message(s3 <- build(a, overwrite = TRUE, verbose = 1),
                 "2 runs removed: first, second")
  expect_false(dir.exists(s2@path))
  # a folder given as `path` is the caller's
  p <- stm_root("own-folder")
  o1 <- save_scenario(interpolate_model(a, name = "own", path = p,
                                        ondisk = FALSE, verbose = FALSE),
                      verbose = FALSE)
  interpolate_model(a, name = "own", path = p, ondisk = FALSE,
                    overwrite = TRUE, verbose = FALSE)
  expect_true(file.exists(.scen_file_path(p)))
})

test_that("a second scenario of the same name is kept under a numbered key", {
  stm_project()
  mk <- function(dir) {
    save_scenario(interpolate_model(stm_model(), name = "DUP",
                                    path = stm_root(dir), ondisk = FALSE,
                                    verbose = FALSE), verbose = FALSE)
  }
  x <- mk("one")
  y <- mk("two")
  bank <- new.env()
  load_scenario(x@path, env = bank, verbose = FALSE)
  expect_message(load_scenario(y@path, env = bank, verbose = TRUE),
                 "is kept as 'DUP_2'")
  expect_setequal(ls(bank), c("DUP", "DUP_2"))
  # the same folder again is the old refusal, and `name = ` picks the key
  expect_error(load_scenario(x@path, env = bank, verbose = FALSE),
               "already exists")
  load_scenario(y@path, name = "OTHER", env = bank, verbose = FALSE)
  expect_true(exists("OTHER", envir = bank, inherits = FALSE))
})

test_that("read_solution(dir = ) is the deprecated spelling of solver.dir", {
  skip_if_not(has_glpsol(), "glpsol not available")
  stm_project()
  sc <- solve_scenario(interpolate_model(stm_model(), name = "rd",
                                         ondisk = FALSE, verbose = FALSE),
                       verbose = FALSE)
  d <- fp(sc@path, "runs", sc@misc$run)
  expect_message(a <- read_solution(sc, dir = d, verbose = 1),
                 "`dir` is deprecated; use `solver.dir = `", fixed = TRUE)
  b <- read_solution(sc, solver.dir = d, verbose = FALSE)
  expect_equal(stm_objective(a), stm_objective(b))
})

test_that("a rebuild of the same inputs resumes the run already written", {
  skip_if_not(has_glpsol(), "glpsol not available")
  stm_project()
  build <- function() {
    interpolate_model(stm_model(), name = "resume", ondisk = FALSE,
                      verbose = FALSE)
  }
  s1 <- build()
  s2 <- build()
  # two builds of one model are one problem to the solver
  expect_identical(.problem_fingerprint(s1), .problem_fingerprint(s2))
  s1 <- write_model(s1, solver = solver_options$glpk, verbose = FALSE)
  s2@settings@solver <- s1@settings@solver
  expect_message(sol <- solve_scenario(s2, solver = solver_options$glpk,
                                       verbose = 1),
                 "Reusing the model already written")
  expect_equal(stm_objective(sol), 300)
  # and a different problem is written again
  other <- interpolate_model(sp_tech(c(100, 120, 140), optret = FALSE,
                                     name = "stm"),
                             name = "resume", ondisk = FALSE, verbose = FALSE)
  expect_false(identical(.problem_fingerprint(other),
                         .problem_fingerprint(s1)))
})
