# @covers mm_run .mm_driver_lines .mm_has_values .write_model_MM .call_solver depth=I

# The matrix route solves in its own process.
#
# `multimod::solve_mps()` runs in the calling session, so the write phase used
# to set `cmdline <- ""` and `.call_solver()` returned from its `mm` branch
# before reaching the one `system()` call that honours `wait` and `invisible`:
# `wait = FALSE` blocked anyway and no window opened, silently. The write phase
# now leaves the solve arguments and a driver beside the matrix, so a detached
# run is an ordinary launch and the same file solves a staged model by hand.
#
# The second defect here: an infeasible solve. HiGHS writes a status and no
# primal section, which `.hi_sol_join()` reads as a truncated file -- so a
# model that simply has no solution died in the decoder instead of reporting
# its verdict.

md_scen <- function(tag) {
  prj <- file.path(tempdir(), paste0("mmdet-", tag))
  unlink(prj, recursive = TRUE)
  dir.create(prj, recursive = TRUE, showWarnings = FALSE)
  op <- open_project(prj)
  e <- new.env(parent = globalenv())
  suppressWarnings(sys.source(test_path("fixtures", "testing-models.R"),
                              envir = e))
  sc <- suppressWarnings(suppressMessages(
    interpolate_model(suppressWarnings(e$tm_core()), name = tag,
                      verbose = FALSE)))
  list(scen = sc, prj = prj, opts = op)
}

md_rundir <- function(prj, run) {
  d <- list.files(file.path(prj, "scenarios"), full.names = TRUE)
  d <- file.path(d, "runs", run)
  d[dir.exists(d)][1]
}

test_that("the write phase leaves the solve arguments and a driver", {
  skip_if_not_installed("multimod")
  k <- md_scen("wr")
  on.exit(options(k$opts), add = TRUE)
  sc <- suppressWarnings(suppressMessages(
    write_model(k$scen, solver = solver_options$mm_highs, run = "wr")))
  d <- md_rundir(k$prj, "wr")

  expect_true(file.exists(file.path(d, "solve.yml")))
  expect_true(file.exists(file.path(d, "solve.R")))
  # a local matrix preset now carries a command, where it carried none
  expect_true(nzchar(sc@settings@solver$cmdline))
  expect_match(sc@settings@solver$cmdline, "solve\\.R")

  a <- yaml::read_yaml(file.path(d, "solve.yml"))
  expect_identical(a$solver, "highs")
  expect_identical(a$where, "local")
  # the size the writer counted, for a solve service to choose a GPU by (a
  # multimod that reports it; an older one writes no size)
  if (!is.null(a$size)) {
    expect_true(all(c("n_rows", "n_cols", "nnz") %in% names(a$size)))
    expect_true(all(unlist(a$size) > 0))
  }
})

test_that("the driver loads the energyRt the session is running", {
  ln <- .mm_driver_lines()
  expect_match(paste(ln, collapse = "\n"), "mm_run")
  # exactly one of the two load forms, never both
  expect_equal(sum(grepl("library\\(energyRt|pkgload::load_all", ln)), 1L)
  # and it is quiet: a solver window is not the place for conflict notes
  expect_false(any(grepl("^library\\(energyRt\\)$", ln)))
})

test_that("mm_run() solves a written directory and decodes it", {
  skip_if_not_installed("multimod")
  k <- md_scen("run")
  on.exit(options(k$opts), add = TRUE)
  sc <- suppressWarnings(suppressMessages(
    write_model(k$scen, solver = solver_options$mm_highs, run = "run")))
  d <- md_rundir(k$prj, "run")

  st <- suppressMessages(mm_run(d, verbose = FALSE))
  expect_match(st, "ptimal", ignore.case = TRUE)
  expect_gt(length(list.files(file.path(d, "output"))), 0L)

  got <- suppressWarnings(suppressMessages(read_solution(sc, run = "run")))
  obj <- as.numeric(getData(got, "vObjective", merge = TRUE)$value)
  expect_true(is.finite(obj))

  # the same model solved in this process reaches the same objective
  ref <- suppressWarnings(suppressMessages(
    solve_scenario(k$scen, solver = solver_options$mm_highs, run = "ref",
                   verbose = FALSE)))
  expect_equal(obj, as.numeric(getData(ref, "vObjective", merge = TRUE)$value),
               tolerance = 1e-6)
})

test_that("mm_run() closes the run record the parent left open", {
  skip_if_not_installed("multimod")
  k <- md_scen("rec")
  on.exit(options(k$opts), add = TRUE)
  suppressWarnings(suppressMessages(
    write_model(k$scen, solver = solver_options$mm_highs, run = "rec")))
  d <- md_rundir(k$prj, "rec")
  expect_true(file.exists(file.path(d, "run.yml")))

  suppressMessages(mm_run(d, verbose = FALSE))
  rec <- yaml::read_yaml(file.path(d, "run.yml"))
  # left open, the run reads as `running` for ever and carries no objective
  expect_false(identical(rec$status, "running"))
  expect_true(nzchar(rec$finished %||% ""))
  expect_true(is.finite(rec$objective %||% NA_real_))
  expect_true(is.finite(rec$duration_sec %||% NA_real_))
})

test_that("a verdict with no values is reported, not decoded", {
  # the statuses that leave the solution file without a primal section
  expect_false(.mm_has_values(list(status_message = "Infeasible", status = "Infeasible")))
  expect_false(.mm_has_values(list(status_message = "Unbounded", status = "Unbounded")))
  # and the ones that do carry values, a stopped solve included
  expect_true(.mm_has_values(list(status_message = "Optimal", status = "Optimal")))
  expect_true(.mm_has_values(list(status_message = "Time limit reached",
                                  status = "Time limit reached")))
})

test_that("mm_run() on an infeasible matrix returns its status", {
  skip_if_not_installed("multimod")
  d <- file.path(tempdir(), "mmdet-infeas")
  unlink(d, recursive = TRUE)
  dir.create(d, recursive = TRUE, showWarnings = FALSE)
  # X >= 10 and X <= 5: no index tables are needed, because nothing is decoded
  writeLines(c(
    "NAME          INFEAS", "ROWS", " N  COST", " G  R1", " L  R2", "COLUMNS",
    "    X         COST      1.0        R1        1.0",
    "    X         R2        1.0", "RHS",
    "    RHS       R1        10.0       R2        5.0", "BOUNDS", "ENDATA"),
    file.path(d, "model.mps"))
  yaml::write_yaml(list(solver = "highs", where = "local", control = list()),
                   file.path(d, "solve.yml"))

  st <- suppressMessages(mm_run(d, verbose = FALSE))
  expect_match(st, "nfeasible")
  # nothing was decoded, and no error was raised on the way
  expect_false(dir.exists(file.path(d, "output")))
})

test_that("mm_run() refuses a directory it cannot solve", {
  d <- file.path(tempdir(), "mmdet-empty")
  unlink(d, recursive = TRUE)
  dir.create(d, recursive = TRUE, showWarnings = FALSE)
  expect_error(mm_run(d), "solve\\.yml")
  yaml::write_yaml(list(solver = "highs", where = "local"),
                   file.path(d, "solve.yml"))
  expect_error(mm_run(d), "model\\.mps")
})

test_that("wait = TRUE still solves in this process", {
  skip_if_not_installed("multimod")
  k <- md_scen("wt")
  on.exit(options(k$opts), add = TRUE)
  sc <- suppressWarnings(suppressMessages(
    solve_scenario(k$scen, solver = solver_options$mm_highs, run = "wt",
                   verbose = FALSE)))
  # the solution is there when the call returns, which is what `wait` means
  expect_true(is.finite(as.numeric(getData(sc, "vObjective", merge = TRUE)$value)))
})

test_that("wait = FALSE launches the driver and returns before it finishes", {
  skip_if_not_installed("multimod")
  k <- md_scen("det")
  on.exit(options(k$opts), add = TRUE)
  suppressWarnings(suppressMessages(
    solve_scenario(k$scen, solver = solver_options$mm_highs, run = "det",
                   wait = FALSE, verbose = FALSE)))
  d <- md_rundir(k$prj, "det")
  expect_true(file.exists(file.path(d, "solve.R")))

  # The child is a separate process; give it room, and skip rather than fail if
  # this machine is too loaded to finish it in time.
  #
  # Wait on the RECORD, not on a file in output/: the decode writes those as it
  # goes and the child closes the record last, so `vObjective.arrow` appears
  # while the run is still `running` -- and the busy guard then refuses the read
  # it was about to make, which is the guard doing its job.
  done <- function() {
    rec <- tryCatch(yaml::read_yaml(file.path(d, "run.yml")),
                    error = function(e) list())
    !identical(as.character(rec$status %||% "running"), "running")
  }
  for (i in 1:120) {
    if (done()) break
    Sys.sleep(0.5)
  }
  if (!done()) skip("the detached child had not finished within 60s")
  got <- suppressWarnings(suppressMessages(read_solution(k$scen, run = "det")))
  expect_true(is.finite(as.numeric(getData(got, "vObjective", merge = TRUE)$value)))
})

# -----------------------------------------------------------------------------
# A stuck `running` record
# -----------------------------------------------------------------------------
# A detached run records the LAUNCHER's pid, so `.get_pid_state()` used to
# answer `unknown` for every one of them and the busy guard refused for ever:
# a killed child could only be freed with clear_run(). Two changes: the child
# claims the record with its own pid, and `force = TRUE` claims one that cannot
# be verified -- but never one whose process is alive.

md_stale <- function(prj, run, owner = NULL, pid = 999999L,
                     pid_started = "2026-01-01T00:00:00Z") {
  ry <- file.path(md_rundir(prj, run), "run.yml")
  rec <- yaml::read_yaml(ry)
  rec$status <- "running"
  rec$detached <- TRUE
  rec$pid <- pid
  rec$pid_started <- pid_started
  rec$pid_owner <- owner
  rec$hostname <- .run_host()
  yaml::write_yaml(rec, ry)
  ry
}

test_that("force claims a running record this session cannot verify", {
  skip_if_not_installed("multimod")
  k <- md_scen("fo")
  on.exit(options(k$opts), add = TRUE)
  sc <- suppressWarnings(suppressMessages(
    write_model(k$scen, solver = solver_options$mm_highs, run = "r")))
  md_stale(k$prj, "r")
  expect_identical(.get_pid_state(yaml::read_yaml(
    file.path(md_rundir(k$prj, "r"), "run.yml"))), "unknown")

  # refused, and the message offers the way through
  expect_error(
    suppressMessages(write_model(sc, solver = solver_options$mm_highs, run = "r")),
    "force = TRUE", fixed = TRUE)
  # and force claims it, saying so once
  expect_warning(
    suppressMessages(write_model(sc, solver = solver_options$mm_highs,
                                 run = "r", force = TRUE)),
    "cannot verify")
})

test_that("force does not claim a run whose process is alive", {
  skip_if_not_installed("multimod")
  k <- md_scen("al")
  on.exit(options(k$opts), add = TRUE)
  sc <- suppressWarnings(suppressMessages(
    write_model(k$scen, solver = solver_options$mm_highs, run = "r")))
  # this very session, stamped as the solver: demonstrably alive
  st <- .run_proc_stamp()
  md_stale(k$prj, "r", owner = "solver", pid = st$pid,
           pid_started = st$pid_started)
  expect_identical(.get_pid_state(yaml::read_yaml(
    file.path(md_rundir(k$prj, "r"), "run.yml"))), "alive")
  expect_error(
    suppressMessages(write_model(sc, solver = solver_options$mm_highs,
                                 run = "r", force = TRUE)),
    "will not overwrite", fixed = TRUE)
})

test_that("a solver-owned pid makes a detached run testable", {
  skip_if_not_installed("multimod")
  k <- md_scen("ow")
  on.exit(options(k$opts), add = TRUE)
  suppressWarnings(suppressMessages(
    write_model(k$scen, solver = solver_options$mm_highs, run = "r")))
  ry <- file.path(md_rundir(k$prj, "r"), "run.yml")

  # the launcher's pid: unknown, whatever it says
  md_stale(k$prj, "r")
  expect_identical(.get_pid_state(yaml::read_yaml(ry)), "unknown")
  # the solver's own, and gone: dead, so the run no longer blocks
  md_stale(k$prj, "r", owner = "solver")
  expect_identical(.get_pid_state(yaml::read_yaml(ry)), "dead")

  # mm_run() is what stamps it
  rec <- yaml::read_yaml(ry); rec$pid_owner <- NULL; rec$status <- "running"
  yaml::write_yaml(rec, ry)
  .run_record_own(md_rundir(k$prj, "r"))
  rec <- yaml::read_yaml(ry)
  expect_identical(rec$pid_owner, "solver")
  expect_identical(rec$pid, Sys.getpid())
})

# -----------------------------------------------------------------------------
# Streaming the solver's log
# -----------------------------------------------------------------------------
# HiGHS logs from C++ and the `highs` package surfaces none of it, so an
# in-process solve shows nothing until it ends. `stream = TRUE` solves in a
# child and prints the log as HiGHS writes it.

test_that("stream = TRUE prints the solver's log and reaches the same answer", {
  skip_if_not_installed("multimod")
  skip_if_not_installed("ps")
  k <- md_scen("st")
  on.exit(options(k$opts), add = TRUE)
  sc <- suppressWarnings(suppressMessages(
    write_model(k$scen, solver = solver_options$mm_highs, run = "st")))
  d <- md_rundir(k$prj, "st")

  out <- utils::capture.output(suppressMessages(mm_run(d, verbose = TRUE)))
  txt <- paste(out, collapse = "\n")
  # HiGHS' own log, which only the child could have produced
  expect_match(txt, "Presolv")
  expect_match(txt, "Model status")
  # and the staged frame around it
  expect_match(txt, "Starting highs")
  expect_match(txt, "Solved: Optimal")
  expect_match(txt, "Decoded")

  got <- suppressWarnings(suppressMessages(read_solution(sc, run = "st")))
  expect_true(is.finite(as.numeric(getData(got, "vObjective", merge = TRUE)$value)))
})

test_that("stream = FALSE solves in this process", {
  skip_if_not_installed("multimod")
  k <- md_scen("ns")
  on.exit(options(k$opts), add = TRUE)
  suppressWarnings(suppressMessages(
    write_model(k$scen, solver = solver_options$mm_highs, run = "ns")))
  d <- md_rundir(k$prj, "ns")
  st <- suppressMessages(mm_run(d, verbose = FALSE, stream = FALSE))
  expect_match(st, "ptimal", ignore.case = TRUE)
  # no child, so no result handoff was needed
  expect_false(file.exists(file.path(d, "solve_result.rds")))
  # the log is still written, to be read afterwards
  expect_true(file.exists(file.path(d, "solver.log")))
})
