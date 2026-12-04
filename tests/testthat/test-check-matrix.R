# check_matrix(): the written matrix read back -- counts against the index
# files, the findings that stop a solve, and the ones that are only reported.

cm_lines <- function(columns = NULL, rhs = NULL, bounds = NULL) {
  c("NAME        model", "ROWS", " N  Obj", " E  r0", " L  r1", " G  r2",
    "COLUMNS",
    columns %||% c("    c0  Obj  1", "    c0  r0  1", "    c1  r0  -2",
                   "    c1  r1  1000", "    c2  r1  0.5", "    c2  r2  1"),
    "RHS", rhs %||% "    RHS  r1  10",
    "BOUNDS", bounds %||% c(" UP BND  c1  5", " FR BND  c2"),
    "ENDATA")
}

cm_dir <- function(lines = cm_lines(), rows = 3L, cols = 3L,
                   sense = c("==", "<=", ">="), rhs = c(0, 10, 0),
                   env = parent.frame()) {
  d <- withr::local_tempdir(.local_envir = env)
  writeLines(lines, file.path(d, "model.mps"))
  arrow::write_parquet(
    data.frame(symbol = c("eqA", "eqB", "eqC")[seq_len(rows)],
               sense = sense[seq_len(rows)], rhs = rhs[seq_len(rows)],
               ired = seq_len(rows)),
    file.path(d, "model_row_index.parquet"))
  arrow::write_parquet(
    data.frame(symbol = c("vX", "vY", "vZ", "vW")[seq_len(cols)],
               jred = seq_len(cols)),
    file.path(d, "model_col_index.parquet"))
  d
}

test_that("a clean matrix is counted and passes", {
  r <- check_matrix(cm_dir(), verbose = FALSE)
  expect_s3_class(r, "matrix_check")
  expect_identical(c(r$rows, r$columns, r$nonzeros), c(3L, 3L, 5L))
  expect_identical(r$objective_entries, 1L)
  expect_length(r$hard, 0)
  expect_equal(c(r$coef_min, r$coef_max), c(0.5, 1000))
  expect_equal(r$coef_orders, 3.3)
  expect_equal(r$rhs_max, 10)
  expect_identical(r$empty_rows, 0L)
  expect_identical(r$empty_columns, 0L)
  # r2 is the one single-entry row; it is an inequality, so it pins nothing
  expect_identical(r$single_entry_rows, 1L)
  expect_identical(r$pinned_to_zero, 0L)
  expect_identical(r$tables$largest$equation[1], "eqB")
  expect_identical(r$tables$largest$variable[1], "vY")
  expect_match(utils::capture.output(print(r))[1],
               "^Matrix check: 3 rows, 3 columns, 5 non-zeros; coefficients 5e-1 to 1e3")
})

test_that("the sections are found wherever a chunk ends", {
  d <- cm_dir()
  whole <- energyRt:::.mps_sections(file.path(d, "model.mps"))
  expect_identical(names(whole), c("NAME", "ROWS", "COLUMNS", "RHS", "BOUNDS", "ENDATA"))
  expect_equal(unname(whole), c(1, 2, 7, 14, 16, 19))
  for (n in c(1, 7, 16, 64)) {
    expect_identical(energyRt:::.mps_sections(file.path(d, "model.mps"), chunk = n), whole)
  }
  # the coefficients read in slices are the ones read at once
  at_once <- energyRt:::.mps_columns(file.path(d, "model.mps"), whole, "Obj")
  expect_identical(nrow(at_once), 6L)
  for (n in c(1, 2, 5)) {
    expect_identical(
      energyRt:::.mps_columns(file.path(d, "model.mps"), whole, "Obj", slice = n),
      at_once)
  }
})

test_that("what cannot be solved as written is a hard finding", {
  hard <- function(...) check_matrix(cm_dir(...), verbose = FALSE)$hard
  # counts against the index
  expect_match(hard(rows = 2L), "3 rows, the row index 2")
  expect_match(hard(cols = 2L), "beyond the 2 of the column index")
  # the index disagrees on a sense and on a right-hand side
  expect_match(hard(sense = c("==", ">=", ">=")), "sense differs")
  expect_match(hard(rhs = c(0, 11, 0)), "right-hand side differs")
  # a coefficient that is not a number
  expect_match(hard(cm_lines(columns = c("    c0  Obj  1", "    c0  r0  nan",
                                         "    c1  r1  1", "    c2  r2  1"))),
               "not finite")
  # an entry written twice
  expect_match(hard(cm_lines(columns = c("    c0  r0  1", "    c0  r0  2",
                                         "    c1  r1  1", "    c2  r2  1"))),
               "written twice")
  # a row with no entries and a right-hand side it cannot meet
  expect_match(hard(cm_lines(columns = c("    c0  r0  1", "    c1  r0  1",
                                         "    c2  r0  1"),
                             rhs = c("    RHS  r1  -1")),
                    rhs = c(0, -1, 0)),
               "no entries .*eqB")
  # a lower bound above the upper bound
  expect_match(hard(cm_lines(bounds = c(" LO BND  c1  7", " UP BND  c1  5"))),
               "lower bound above")
})

test_that("soft findings are reported, not raised", {
  # a single-entry equality with a zero right-hand side pins its column
  r <- check_matrix(cm_dir(cm_lines(
    columns = c("    c0  Obj  1", "    c0  r0  -1", "    c1  r1  1e-5",
                "    c2  r1  1e6", "    c2  r2  1", "    c3  Obj  2"),
    rhs = "    RHS  r1  5e7"), cols = 4L, rhs = c(0, 5e7, 0)), verbose = FALSE)
  expect_length(r$hard, 0)
  expect_identical(r$pinned_to_zero, 1L)
  expect_identical(r$empty_objective_columns, 1L)
  expect_equal(r$coef_orders, 11)
  expect_match(r$soft, "span 11 orders", all = FALSE)
  expect_match(r$soft, "1 right-hand side\\(s\\) above 1e6", all = FALSE)
  expect_match(r$soft, "1 rows pin a column to zero", all = FALSE)
  expect_match(r$soft, "objective column\\(s\\) in no constraint", all = FALSE)
})

test_that("a folder without a matrix is refused", {
  expect_error(check_matrix(withr::local_tempdir(), verbose = FALSE),
               "model.mps.* not found")
})

test_that("write_model() checks the matrix it writes", {
  skip_if_no_multimod()
  old <- suppressMessages(open_project(withr::local_tempdir(), verbose = FALSE))
  withr::defer({
    set_registry_file(old$registry_file)
    set_scenarios_path(old$scenarios_path)
    set_models_path(old$models_path)
    set_repositories_path(old$repositories_path)
    set_datasets_path(old$datasets_path)
    set_reports_path(old$reports_path)
    set_levcost_cache_path(old$levcost_cache_path)
  })
  mod <- sp_tech(c(100, 100, 100), optret = FALSE, name = "cmgen")
  sc <- suppressMessages(interpolate_model(mod, name = "cm1", verbose = FALSE))
  said <- character()
  sc <- withCallingHandlers(
    write_model(sc, solver = solver_options$mm_highs, verbose = 1),
    message = function(m) {
      said <<- c(said, conditionMessage(m))
      invokeRestart("muffleMessage")
    })
  expect_match(said, "Matrix check: [0-9,]+ rows, [0-9,]+ columns", all = FALSE)
  run <- .run_dirs(sc)$dir[1]
  expect_true(file.exists(file.path(run, "matrix_check.yml")))
  rec <- yaml::read_yaml(file.path(run, "matrix_check.yml"))
  expect_length(rec$hard, 0)
  r <- check_matrix(sc, verbose = FALSE)
  expect_identical(r$rows, rec$rows)
  expect_identical(r$nonzeros, rec$nonzeros)

  # switched off in the solver options
  off <- solver_options$mm_highs
  off$check_matrix <- FALSE
  sc2 <- suppressMessages(interpolate_model(mod, name = "cm2", verbose = FALSE))
  said <- character()
  sc2 <- withCallingHandlers(
    write_model(sc2, solver = off, verbose = 1),
    message = function(m) {
      said <<- c(said, conditionMessage(m))
      invokeRestart("muffleMessage")
    })
  expect_no_match(said, "Matrix check")
})
