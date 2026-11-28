# Tests for the session-options registry, the toolchain path accessors and the
# persisted configuration file (R/options.R, R/config_file.R, R/zzz.R).

# Save every option, run `code`, restore. The registry is global session state,
# so a test that leaks a value changes the behaviour of every test after it.
with_clean_options <- function(code) {
  nms <- .en_option_names()
  saved <- lapply(paste0("energyRt.", nms), function(n) getOption(n))
  names(saved) <- paste0("energyRt.", nms)
  applied <- .en_state$config_applied
  on.exit({
    do.call(options, saved)
    .en_state$config_applied <- applied
  }, add = TRUE)
  force(code)
}

# Option and environment-variable names ---------------------------------------

test_that("every option is read from energyRt.<name>", {
  nms <- .en_option_names()
  expect_gt(length(nms), 10)
  with_clean_options({
    for (n in nms) {
      options(structure(list("SENTINEL"), names = paste0("energyRt.", n)))
      expect_identical(get_option(n), "SENTINEL",
                       info = paste("option name for", n))
    }
  })
})

test_that("every option falls back to ENERGYRT_<NAME>", {
  # `neos_email` is the deliberate exception: `set_neos_email()` exports the
  # bare NEOS_EMAIL so the Pyomo subprocess inherits it.
  nms <- setdiff(.en_option_names(), "neos_email")
  with_clean_options({
    for (n in nms) {
      var <- toupper(paste0("ENERGYRT_", n))
      options(structure(list(NULL), names = paste0("energyRt.", n)))
      old <- Sys.getenv(var, unset = NA)
      do.call(Sys.setenv, structure(list("SENTINEL"), names = var))
      expect_identical(get_option(n), "SENTINEL",
                       info = paste("envvar name for", n))
      if (is.na(old)) Sys.unsetenv(var) else {
        do.call(Sys.setenv, structure(list(old), names = var))
      }
    }
  })
})

test_that("neos_email reads the bare NEOS_EMAIL environment variable", {
  with_clean_options({
    options(energyRt.neos_email = NULL)
    old <- Sys.getenv("NEOS_EMAIL", unset = NA)
    on.exit({
      if (is.na(old)) Sys.unsetenv("NEOS_EMAIL")
      else Sys.setenv(NEOS_EMAIL = old)
    }, add = TRUE)
    Sys.setenv(NEOS_EMAIL = "someone@example.org")
    expect_identical(get_neos_email(), "someone@example.org")
  })
})

test_that(".en_option_names() keeps options whose value is NULL", {
  # `names(options::opts())` drops them, because assigning NULL to a list
  # element removes it. This is what the helper exists to avoid.
  nms <- .en_option_names()
  expect_true(all(c("gams_path", "julia_path", "python_path", "glpk_path",
                    "gdxlib_path", "neos_email") %in% nms))
})

test_that("declared defaults are what the getters return", {
  with_clean_options({
    for (n in .en_option_names()) {
      options(structure(list(NULL), names = paste0("energyRt.", n)))
    }
    # the DECLARED value is relative; the getter roots it at the project, so
    # nothing is written relative to whatever directory the session sits in
    expect_identical(options::opt("scenarios_path", env = "energyRt"),
                     "scenarios/")
    expect_identical(get_scenarios_path(),
                     file.path(get_project_root(), "scenarios"))
    expect_true(startsWith(get_project_root(), .fix_path(tempdir())))
    expect_identical(get_storage_format(), "feather")
    expect_identical(get_storage_compression(), "zstd")
    expect_identical(get_storage_compression_level(), 15L)
    # exchange files live for one solve: cheaper codec by default
    expect_identical(get_exchange_format(), "feather")
    expect_identical(get_exchange_compression(), "lz4")
    expect_identical(get_exchange_compression_level(), 15L)
    expect_identical(get_default_solver(), list(name = "glpk", lang = "GLPK"))
    expect_identical(options::opt("registry_file", env = "energyRt"),
                     "energyRt_registry.csv")
    expect_identical(get_registry_file(),
                     file.path(get_project_root(), "energyRt_registry.csv"))
    expect_identical(options::opt("models_path", env = "energyRt"), "models/")
    expect_identical(get_models_path(),
                     file.path(get_project_root(), "models"))
    # the declared default is level 1: an action reports itself once, and the
    # per-object detail at level 2 stays off
    expect_true(isVerbose())
    expect_false(isVerbose(2))
    expect_false(isDebug())
  })
})

test_that("the default solver matches the solver_options preset it names", {
  # `lang` used to be "glpk" here and "GLPK" in the preset, so the two compared
  # unequal and only a case-insensitive dispatch saved it.
  expect_identical(get_default_solver()$lang, solver_options$glpk$lang)
  expect_identical(get_default_solver()$name, solver_options$glpk$name)
})

# Precedence -------------------------------------------------------------------

test_that("an R option beats an environment variable beats the default", {
  with_clean_options({
    options(energyRt.storage_format = NULL)
    withr_env <- Sys.getenv("ENERGYRT_STORAGE_FORMAT", unset = NA)
    on.exit({
      if (is.na(withr_env)) Sys.unsetenv("ENERGYRT_STORAGE_FORMAT")
      else Sys.setenv(ENERGYRT_STORAGE_FORMAT = withr_env)
    }, add = TRUE)

    Sys.unsetenv("ENERGYRT_STORAGE_FORMAT")
    expect_identical(.en_opt_source("storage_format"), "default")
    expect_identical(get_storage_format(), "feather")

    Sys.setenv(ENERGYRT_STORAGE_FORMAT = "csv")
    expect_identical(.en_opt_source("storage_format"), "envvar")
    expect_identical(get_storage_format(), "csv")

    options(energyRt.storage_format = "parquet")
    expect_identical(.en_opt_source("storage_format"), "option")
    expect_identical(get_storage_format(), "parquet")
  })
})

# Toolchain paths --------------------------------------------------------------

test_that("set_solver_path() and the per-backend wrappers agree", {
  dir <- normalizePath(tempdir(), winslash = "/")
  # `gdxlib` is deprecated and tested on its own below, where the warning is
  # the point.
  pairs <- list(
    gams   = list(set_gams_path,   get_gams_path),
    glpk   = list(set_glpk_path,   get_glpk_path),
    python = list(set_python_path, get_python_path),
    julia  = list(set_julia_path,  get_julia_path)
  )
  with_clean_options({
    for (backend in names(pairs)) {
      set_solver_path(backend, dir)
      expect_identical(pairs[[backend]][[2]](), get_solver_path(backend),
                       info = backend)
      set_solver_path(backend, NULL)
      expect_null(get_solver_path(backend), info = backend)

      pairs[[backend]][[1]](dir)
      expect_identical(get_solver_path(backend), pairs[[backend]][[2]](),
                       info = backend)
      pairs[[backend]][[1]](NULL)
    }
  })
})

test_that("the gdxlib accessors warn once and still round-trip", {
  dir <- normalizePath(tempdir(), winslash = "/")
  with_clean_options({
    .en_deprecate_reset()
    expect_warning(set_gdxlib_path(dir), "not read")
    # Once per session, so the second call is silent -- and the value is still
    # stored and readable, so a script that sets it keeps working.
    expect_silent(set_gdxlib_path(dir))
    expect_identical(get_gdxlib_path(), get_solver_path("gdxlib"))
    set_solver_path("gdxlib", NULL)
    .en_deprecate_reset()
  })
})

test_that("a solver path always ends in a slash and must exist", {
  dir <- sub("/$", "", normalizePath(tempdir(), winslash = "/"))
  with_clean_options({
    set_solver_path("gams", dir)
    expect_match(get_solver_path("gams"), "/$")
    set_solver_path("gams", NULL)
  })
  expect_error(set_solver_path("glpk", file.path(tempdir(), "no-such-dir")),
               "does not exist")
  expect_error(get_solver_path("not-a-backend"))
})

test_that("the un-prefixed path env vars are no longer read", {
  # v0.90 consults only `ENERGYRT_*`. `JULIA_PATH` and friends are names other
  # tools use too, so energyRt ignores them silently rather than erroring on
  # something a user set for another program.
  dir <- normalizePath(tempdir(), winslash = "/")
  with_clean_options({
    options(energyRt.julia_path = NULL)
    Sys.unsetenv("ENERGYRT_JULIA_PATH")
    old <- Sys.getenv("JULIA_PATH", unset = NA)
    on.exit({
      if (is.na(old)) Sys.unsetenv("JULIA_PATH") else Sys.setenv(JULIA_PATH = old)
    }, add = TRUE)

    Sys.setenv(JULIA_PATH = dir)
    expect_silent(res <- get_julia_path())
    expect_false(identical(res, dir))

    # the supported name still works
    Sys.setenv(ENERGYRT_JULIA_PATH = dir)
    on.exit(Sys.unsetenv("ENERGYRT_JULIA_PATH"), add = TRUE)
    expect_identical(get_julia_path(), dir)
  })
})

# Verbosity --------------------------------------------------------------------

test_that("isVerbose()/isDebug() accept levels and logicals", {
  with_clean_options({
    options(energyRt.verbose = 0)
    expect_false(isVerbose())

    options(energyRt.verbose = TRUE)
    expect_true(isVerbose())
    expect_false(isVerbose(2))

    options(energyRt.verbose = 2)
    expect_true(isVerbose())
    expect_true(isVerbose(2))
    expect_false(isVerbose(3))

    options(energyRt.debug = 1)
    expect_true(isDebug())
    expect_false(isDebug(2))
  })
})

test_that("options(en.verbose) is no longer honoured", {
  # The option prefix is the package's own name. `en.` was the prefix in
  # v0.90-0.92 and is ignored in silence, for the same reason as the path env
  # vars: an option left in a user's profile should not start raising errors.
  with_clean_options({
    old_en <- getOption("en.verbose")
    on.exit(options(en.verbose = old_en), add = TRUE)

    # level 2 under the retired prefix, which would be observable if it were
    # honoured; the declared default (level 1) stands instead
    options(energyRt.verbose = NULL, en.verbose = 2)
    expect_silent(res <- isVerbose(2))
    expect_false(res)
    expect_true(isVerbose())

    # and the current name is honoured
    options(energyRt.verbose = 2)
    expect_true(isVerbose(2))
  })
})

# Configuration file -----------------------------------------------------------

test_that("en_config_write()/en_config_read() round-trip", {
  skip_if_not_installed("yaml")
  wd <- file.path(tempdir(), "en-config-test")
  dir.create(wd, showWarnings = FALSE, recursive = TRUE)
  owd <- setwd(wd)
  on.exit({
    setwd(owd)
    unlink(wd, recursive = TRUE)
  }, add = TRUE)

  with_clean_options({
    cfg <- list(storage_format = "parquet", scenarios_path = "scen/")
    expect_silent(suppressMessages(en_config_write(cfg, global = FALSE)))
    expect_true(file.exists(en_config_path(global = FALSE)))
    expect_identical(en_config_read(global = FALSE), cfg)
  })
})

test_that("the config file fills only options the user has not set", {
  skip_if_not_installed("yaml")
  wd <- file.path(tempdir(), "en-config-test2")
  dir.create(wd, showWarnings = FALSE, recursive = TRUE)
  owd <- setwd(wd)
  on.exit({
    setwd(owd)
    unlink(wd, recursive = TRUE)
  }, add = TRUE)

  with_clean_options({
    suppressMessages(en_config_write(
      list(storage_format = "parquet", storage_compression = "lz4"),
      global = FALSE
    ))

    # nothing set -> the config supplies both
    options(energyRt.storage_format = NULL, energyRt.storage_compression = NULL)
    Sys.unsetenv(c("ENERGYRT_STORAGE_FORMAT", "ENERGYRT_STORAGE_COMPRESSION"))
    .en_apply_config()
    expect_identical(get_storage_format(), "parquet")
    expect_identical(get_storage_compression(), "lz4")

    # an env var outranks the config file
    options(energyRt.storage_format = NULL, energyRt.storage_compression = NULL)
    Sys.setenv(ENERGYRT_STORAGE_FORMAT = "csv")
    on.exit(Sys.unsetenv("ENERGYRT_STORAGE_FORMAT"), add = TRUE)
    .en_apply_config()
    expect_identical(get_storage_format(), "csv")
    expect_identical(get_storage_compression(), "lz4")
  })
})

test_that("en_config_write() warns about unknown option names", {
  skip_if_not_installed("yaml")
  wd <- file.path(tempdir(), "en-config-test3")
  dir.create(wd, showWarnings = FALSE, recursive = TRUE)
  owd <- setwd(wd)
  on.exit({
    setwd(owd)
    unlink(wd, recursive = TRUE)
  }, add = TRUE)

  expect_warning(suppressMessages(
    en_config_write(list(not_an_option = 1), global = FALSE)
  ), "Unknown")
})

test_that("a malformed config file does not stop the package loading", {
  wd <- file.path(tempdir(), "en-config-test4")
  dir.create(wd, showWarnings = FALSE, recursive = TRUE)
  owd <- setwd(wd)
  on.exit({
    setwd(owd)
    unlink(wd, recursive = TRUE)
  }, add = TRUE)

  writeLines(c("this: [is", "  not: valid yaml"), ".energyRt.yml")
  expect_no_error(suppressWarnings(.en_apply_config()))
})

test_that("en_config_show() reports the source of every option", {
  with_clean_options({
    options(energyRt.scenarios_path = "elsewhere/")
    res <- suppressMessages(en_config_show())
    expect_true(is.data.frame(res))
    expect_setequal(res$option, .en_option_names())
    expect_identical(res$source[res$option == "scenarios_path"], "option")
    expect_identical(res$source[res$option == "storage_compression_level"],
                     "default")
  })
})
