# Project markers, close_project(), list_project_users(), delete_project() and
# the busy guard on scenario-folder deletes.

pj_restore <- function(old) {
  set_project_root(old$project_root)
  set_registry_file(old$registry_file)
  set_scenarios_path(old$scenarios_path)
  set_models_path(old$models_path)
  set_repositories_path(old$repositories_path)
  set_datasets_path(old$datasets_path)
  set_reports_path(old$reports_path)
  set_levcost_cache_path(old$levcost_cache_path)
}

pj_local <- function(env = parent.frame()) {
  root <- file.path(withr::local_tempdir(.local_envir = env), "proj")
  old <- create_project(root, verbose = FALSE)
  withr::defer({
    .project_unregister()
    pj_restore(old)
  }, envir = env)
  normalizePath(root, winslash = "/")
}

pj_markers <- function(root) {
  list.files(file.path(root, ".sessions"), pattern = "[.]yml$")
}

# a session marker of a process that is not this one
pj_foreign_marker <- function(root, host = "elsewhere", pid = 4242L,
                              started = "2026-01-01T00:00:00Z") {
  d <- file.path(root, ".sessions")
  dir.create(d, showWarnings = FALSE)
  f <- file.path(d, paste0(host, "-", pid, ".yml"))
  yaml::write_yaml(list(pid = pid, pid_started = started, hostname = host,
                        user = "someone", opened = "2026-01-01T00:00:00Z",
                        status = "running"), f)
  f
}

# a run record that reads as still being written
pj_live_run <- function(root, scenario = "S1", run = "r1") {
  d <- file.path(root, "scenarios", scenario, "runs", run)
  dir.create(d, recursive = TRUE)
  yaml::write_yaml(list(label = run, status = "running", pid = 4242L,
                        pid_started = "2026-01-01T00:00:00Z",
                        hostname = "elsewhere", user = "someone",
                        started = "2026-01-01T00:00:00Z"),
                   file.path(d, "run.yml"))
  yaml::write_yaml(list(name = scenario),
                   file.path(root, "scenarios", scenario, "scenario.yml"))
  file.path(root, "scenarios", scenario)
}

test_that("opening a project records the session, closing removes the record", {
  root <- pj_local()
  expect_length(pj_markers(root), 1L)
  u <- list_project_users(root)
  expect_equal(nrow(u), 1L)
  expect_identical(u$kind, "session")
  expect_identical(u$pid, Sys.getpid())
  expect_true(u$self)

  old <- close_project(verbose = FALSE)
  expect_length(pj_markers(root), 0L)
  expect_identical(.registry_path_key(old$project_root),
                   .registry_path_key(root))
  expect_false(identical(.registry_path_key(get_project_root()),
                         .registry_path_key(root)))
  expect_identical(nrow(list_project_users(root)), 0L)
})

test_that("opening another project moves the record", {
  a <- pj_local()
  b <- pj_local()
  expect_length(pj_markers(a), 0L)
  expect_length(pj_markers(b), 1L)
  open_project(a, verbose = FALSE)
  expect_length(pj_markers(a), 1L)
  expect_length(pj_markers(b), 0L)
})

test_that("a record of a process that is gone is ignored and removed", {
  skip_if_not_installed("ps")
  root <- pj_local()
  f <- pj_foreign_marker(root, host = .run_host(), pid = 999999L)
  u <- list_project_users(root)
  expect_identical(u$self, TRUE)
  expect_false(file.exists(f))
})

test_that("a record that cannot be checked counts as a user", {
  root <- pj_local()
  pj_foreign_marker(root)
  u <- list_project_users(root)
  other <- u[!u$self, ]
  expect_identical(other$state, "unknown")
  expect_identical(other$hostname, "elsewhere")
  expect_error(delete_project(root, verbose = FALSE), "In use by")
  expect_true(dir.exists(root))
  expect_true(delete_project(root, force = TRUE, verbose = FALSE))
  expect_false(dir.exists(root))
})

test_that("a run in flight is listed and refuses the deletion", {
  root <- pj_local()
  pj_live_run(root)
  u <- list_project_users(root)
  r <- u[u$kind == "run", ]
  expect_identical(r$scenario, "S1")
  expect_identical(r$run, "r1")
  expect_error(delete_project(root, verbose = FALSE),
               "run 'r1' of scenario 'S1'")
  expect_true(dir.exists(root))
})

test_that("sealed entries refuse the deletion", {
  root <- pj_local()
  d <- file.path(root, "scenarios", "S1")
  dir.create(d)
  yaml::write_yaml(list(name = "S1", sealed = TRUE),
                   file.path(d, "scenario.yml"))
  expect_error(delete_project(root, verbose = FALSE), "Sealed entries")
  expect_true(delete_project(root, force = TRUE, verbose = FALSE))
})

test_that("delete_project() removes its own open project and closes it", {
  root <- pj_local()
  expect_true(delete_project(root, verbose = FALSE))
  expect_false(dir.exists(root))
  expect_false(dir.exists(paste0(root, ".deleting-", Sys.getpid())))
  expect_false(identical(.registry_path_key(get_project_root()),
                         .registry_path_key(root)))
})

test_that("delete_project() refuses what is not a project", {
  d <- withr::local_tempdir()
  writeLines("x", file.path(d, "keep.txt"))
  expect_error(delete_project(d, force = TRUE, verbose = FALSE),
               "holds no energyRt project")
  expect_true(file.exists(file.path(d, "keep.txt")))
  expect_false(delete_project(file.path(d, "absent"), verbose = FALSE))
  expect_error(delete_project(), "no default")
})

test_that("delete_project() refuses a project that holds the working directory", {
  root <- pj_local()
  withr::local_dir(file.path(root, "scenarios"))
  expect_error(delete_project(root, force = TRUE, verbose = FALSE),
               "working directory")
  expect_true(dir.exists(root))
})

test_that("a file held open leaves the project whole", {
  skip_on_os(c("mac", "linux", "solaris"))
  root <- pj_local()
  con <- file(file.path(root, "scenarios", "held.txt"), open = "w")
  on.exit(try(close(con), silent = TRUE), add = TRUE)
  # the scan of every process is slow: here it is limited to this session
  scan <- .project_holders
  testthat::local_mocked_bindings(
    .project_holders = function(root, ...) scan(root, pids = Sys.getpid()))
  skip_if_not_installed("ps")
  err <- tryCatch(delete_project(root, force = TRUE, verbose = FALSE),
                  error = function(e) conditionMessage(e))
  expect_match(err, "Nothing was removed")
  expect_match(err, paste0("pid ", Sys.getpid(), " .*this session.*open file"))
  expect_match(err, "held.txt", fixed = TRUE)
  expect_true(file.exists(file.path(root, "energyRt_registry.csv")))
  expect_identical(.registry_path_key(get_project_root()),
                   .registry_path_key(root))
  close(con)
  expect_true(delete_project(root, verbose = FALSE))
})

test_that("a scenario folder is not replaced while a run is being written", {
  root <- pj_local()
  sp <- pj_live_run(root)
  expect_true(.run_dir_live(file.path(sp, "runs", "r1")))
  expect_error(.scenario_busy_guard(sp, "overwrite = TRUE"),
               "still running: r1")
  expect_error(.replace_scenario_folder(sp, "S1"), "still running")
  expect_true(dir.exists(sp))
  expect_false(.scenario_busy_guard(sp, "x", force = TRUE))
})

test_that("delete_marked() skips a scenario with a run in flight", {
  root <- pj_local()
  sp <- pj_live_run(root)
  yaml::write_yaml(list(name = "S1", marked_delete = TRUE,
                        delete_importance = 0),
                   file.path(sp, "scenario.yml"))
  out <- delete_marked(types = "scenario", dry_run = FALSE, verbose = FALSE)
  expect_identical(out$action[out$name == "S1"], "skipped_running")
  expect_true(dir.exists(sp))
})

# Covers the R API: open_project(), create_project()
test_that("the root of an R package is refused as a project", {
  pkg <- withr::local_tempdir()
  writeLines(c("Package: somepkg", "Version: 0.1"), file.path(pkg, "DESCRIPTION"))
  expect_error(create_project(pkg, verbose = FALSE), "root of an R package")
  expect_false(file.exists(file.path(pkg, "energyRt_registry.csv")))
  expect_false(dir.exists(file.path(pkg, "scenarios")))
  expect_error(open_project(pkg, verbose = FALSE), "root of an R package")

  # a folder inside the package is a folder of its own
  old <- create_project(file.path(pkg, "work"), verbose = FALSE)
  withr::defer({
    .project_unregister()
    pj_restore(old)
  })
  expect_true(file.exists(file.path(pkg, "work", "energyRt_registry.csv")))

  # a file of that name that is not a package description does not count
  plain <- withr::local_tempdir()
  writeLines("notes", file.path(plain, "DESCRIPTION"))
  expect_no_error(.refuse_package_root(plain, "open_project"))
})

# @covers create_project close_project delete_project
test_that("the project messages name a short path", {
  d <- file.path(tempdir(), "short_path_project")
  before <- create_project(d, verbose = FALSE)
  withr::defer(pj_restore(before))
  close_project(verbose = FALSE)
  delete_project(d, verbose = FALSE)
  said <- function(full) {
    withr::local_options(energyRt.full_paths = full)
    out <- utils::capture.output({
      create_project(d, verbose = 1)
      close_project(verbose = 1)
      delete_project(d, verbose = 1)
    })
    gsub("[\\\\/]+", "/", grep("project (created|closed|deleted)", out, value = TRUE))
  }
  short <- said(FALSE)
  expect_length(short, 3L)
  expect_true(all(grepl("<tempdir>/short_path_project", short, fixed = TRUE)))
  expect_true(all(grepl(.norm_path(tempdir()), said(TRUE), fixed = TRUE)))
})
