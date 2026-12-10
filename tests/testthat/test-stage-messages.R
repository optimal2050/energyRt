# Every stage of the workflow reports itself the same way: nothing at level 0,
# an opening and a closing line at level 1 -- and a numeric `verbose` is a
# level, so `verbose = 1` prints where `isTRUE(1)` used to switch it off.

sm_root <- function(...) {
  gsub("[\\/]+", "/", file.path(tempdir(), "stage-messages", ...))
}

sm_project <- function(env = parent.frame()) {
  unlink(sm_root(), recursive = TRUE)
  dir.create(sm_root(), recursive = TRUE, showWarnings = FALSE)
  old <- suppressMessages(open_project(sm_root(), verbose = FALSE))
  expr <- bquote({
    old <- .(old)
    set_registry_file(old$registry_file)
    set_scenarios_path(old$scenarios_path)
    set_models_path(old$models_path)
    set_repositories_path(old$repositories_path)
    set_datasets_path(old$datasets_path)
    set_reports_path(old$reports_path)
    set_levcost_cache_path(old$levcost_cache_path)
  })
  do.call(on.exit, list(expr, add = TRUE), envir = env)
  invisible(NULL)
}

# everything a call prints, on either stream
sm_said <- function(code) {
  msg <- character()
  out <- utils::capture.output(
    invisible(withCallingHandlers(code, message = function(m) {
      msg <<- c(msg, sub("\n$", "", conditionMessage(m)))
      invokeRestart("muffleMessage")
    })))
  c(out, msg)
}

sm_model <- function() sp_tech(c(100, 100, 100), optret = FALSE, name = "smgen")

test_that("the stages are silent at level 0", {
  sm_project()
  mod <- sm_model()
  expect_length(sm_said(open_project(sm_root(), verbose = 0)), 0)
  expect_length(sm_said(mod <- save_model(mod, verbose = 0)), 0)
  expect_length(sm_said(load_model("smgen", verbose = 0)), 0)
  expect_length(sm_said(sc <- interpolate_model(mod, name = "sm0",
                                                verbose = 0)), 0)
  expect_length(sm_said(sc <- write_model(sc, verbose = 0)), 0)
  expect_length(sm_said(sc <- save_scenario(sc, verbose = 0)), 0)
  expect_length(sm_said(seal_scenario(sc, verbose = 0)), 0)
  expect_length(sm_said(unseal_scenario(sc, verbose = 0)), 0)
  expect_length(sm_said(load_scenario(sc@path, env = NULL, verbose = 0)), 0)
})

test_that("each stage opens and closes with one line at level 1", {
  sm_project()
  mod <- sm_model()
  expect_match(sm_said(open_project(sm_root(), verbose = 1)),
               "energyRt project: ", all = FALSE)

  said <- sm_said(mod <- save_model(mod, verbose = 1))
  expect_match(paste(said, collapse = "\n"),
               "Saving model 'smgen'\n  project: +[^\n]+\n  model: +models/")
  expect_match(said, "^Model 'smgen' .* saved  \\(.*s\\)$", all = FALSE)

  said <- sm_said(load_model("smgen", verbose = 1))
  expect_match(paste(said, collapse = "\n"), "Loading model\n  project: ")
  expect_match(said, "^Model 'smgen' loaded  \\(", all = FALSE)

  said <- sm_said(sc <- interpolate_model(mod, name = "sm1", verbose = 1))
  expect_match(said, "storage: +in memory", all = FALSE)
  expect_false(any(grepl("preparing the model", said)))
  said2 <- sm_said(interpolate_model(mod, name = "sm2", verbose = 2))
  expect_match(said2, "^preparing the model.* \\([0-9.]+s\\)$", all = FALSE)
  expect_match(said, "^Scenario 'sm1' interpolated  \\(in memory, ",
               all = FALSE)

  said <- sm_said(sc <- write_model(sc, verbose = 1))
  expect_match(said, "^Model files written to runs/[^/ ]+  \\(.* files, ",
               all = FALSE)

  said <- sm_said(sc <- save_scenario(sc, verbose = 1))
  expect_match(paste(said, collapse = "\n"),
               "Saving scenario 'sm1'\n  project: +[^\n]+\n  scenario: +scenarios/")
  expect_match(said, "^Scenario 'sm1' saved  \\(", all = FALSE)

  # the printed scenario: where it is, what it is, and its runs
  shown <- utils::capture.output(methods::show(sc))
  expect_match(shown, "^project: +", all = FALSE)
  expect_match(shown, "^scenario: +scenarios/", all = FALSE)
  expect_match(shown, "^Status: +interpolated, .*saved$", all = FALSE)
  expect_match(shown, "^Inputs: +(sparse|dense), ", all = FALSE)
  expect_match(shown, "^Solution: +not read$", all = FALSE)
  expect_match(shown, "^Runs: +[^ ]+ +written$", all = FALSE)

  said <- sm_said(seal_scenario(sc, verbose = 1))
  expect_match(said, "inputs sealed", all = FALSE)
  expect_match(said, "object in memory is unchanged", all = FALSE)
  expect_no_match(sm_said(seal_scenario(sc@name, verbose = 1)),
                  "object in memory")
  expect_match(sm_said(unseal_scenario(sc, verbose = 1)), "unsealed",
               all = FALSE)

  said <- sm_said(load_scenario(sc@path, env = NULL, verbose = 1))
  expect_match(paste(said, collapse = "\n"), "Loading scenario\n  project: ")
  expect_match(said, "^Scenario 'sm1' loaded  \\(", all = FALSE)
})

test_that("a call's level does not outlive the call", {
  sm_project()
  before <- options::opt("verbose", env = "energyRt")
  sm_said(open_project(sm_root(), verbose = 2))
  sm_said(mod <- save_model(sm_model(), verbose = 0))
  expect_identical(options::opt("verbose", env = "energyRt"), before)
})

test_that("solve_model() hands its level to the interpolation it runs", {
  skip_if_not(has_glpsol(), "glpsol not available")
  sm_project()
  said <- sm_said(sc <- solve_model(sm_model(), name = "sm2", verbose = 0))
  # the solver's own console output is not R's to capture
  expect_length(grep("interpolate_model|building maps", said), 0)
  expect_true(isTRUE(sc@status$optimal))

  said <- sm_said(read_solution(sc, verbose = 1))
  expect_match(said, "^Reading the solution of scenario 'sm2'", all = FALSE)
  expect_match(said, "^Solution read from .*optimal, in memory", all = FALSE)
  expect_length(sm_said(read_solution(sc, verbose = 0)), 0)
})

test_that("solve_model() on an interpolated scenario says it only solves", {
  skip_if_not(has_glpsol(), "glpsol not available")
  sm_project()
  sc <- interpolate_model(sm_model(), name = "sm3", ondisk = FALSE,
                          verbose = 0)
  said <- sm_said(sc <- solve_model(sc, verbose = 1))
  expect_match(said, "already interpolated with the same parameters",
               all = FALSE)
  expect_length(grep("interpolate_model:", said), 0)
  expect_true(isTRUE(sc@status$optimal))
  # a build argument that differs is still refused
  expect_error(solve_model(sc, fold = TRUE, sparse = FALSE, verbose = 0),
               "differ")
  # force = TRUE interpolates again, then solves again
  said <- sm_said(sc2 <- solve_model(sc, force = TRUE, verbose = 1))
  expect_match(said, "force = TRUE, interpolating again", all = FALSE)
  expect_match(said, "^Scenario 'sm3' interpolated", all = FALSE)
  expect_true(isTRUE(sc2@status$optimal))
})

test_that("an inner progress bar follows the level, the option and the claim", {
  op <- options(energyRt.verbose = 1)
  on.exit(options(op), add = TRUE)
  expect_true(.prg_on())
  options(energyRt.verbose = 0)
  expect_false(.prg_on())
  expect_null(.progressor(steps = 3))
  options(energyRt.verbose = 1)

  was <- options::opt("progress_bar", env = "energyRt")
  options::opt_set("progress_bar", FALSE, env = "energyRt")
  expect_false(.prg_on())
  options::opt_set("progress_bar", was, env = "energyRt")

  old <- .prg_claim()
  expect_false(.prg_on())
  .prg_release(old)
  expect_true(.prg_on())
  # a NULL progressor ticks to nothing
  expect_null(.prg_tick(NULL, "x"))
})

test_that("`segment` is deprecated in favour of `horizon_segment`", {
  sm_project()
  said <- sm_said(interpolate_model(sm_model(), name = "sg", segment = "full",
                                    ondisk = FALSE, verbose = 1))
  expect_match(said, "`segment` is deprecated; use `horizon_segment = \"full\"`",
               all = FALSE, fixed = TRUE)
  said <- sm_said(interpolate_model(sm_model(), name = "sg2",
                                    horizon_segment = "full", ondisk = FALSE,
                                    verbose = 1))
  expect_length(grep("deprecated", said), 0)
})
