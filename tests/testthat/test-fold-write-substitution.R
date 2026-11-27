# A folded scenario keeps its wildcards as NA; the generated model source must
# index the artificial set member (ANYREGION) instead. That substitution used
# to live in solve_scenario() only, so `write_model()` emitted a model whose
# every folded lookup missed and silently took the parameter default -- 0 for
# costs and discount rates, Inf for the afs upper bound (which surfaces under
# JuMP as `-Inf * vTechCap`, and under GLPK as a technology forced to zero).
# It now happens on the common write path, so both entry points get it.

# `fold_model()` / `written_source()` are shared with the other fold suites
# through helper-fold.R.

test_that("the map outruns the folded parameter (the condition being guarded)", {
  scen <- interpolate_model(fold_model(), name = "f", fold = TRUE,
                            verbose = FALSE)
  p <- as.data.frame(get_data_slot(scen@modInp@parameters$pTechAfs))
  m <- as.data.frame(get_data_slot(scen@modInp@parameters$meqTechAfsUp))
  # one wildcard row, but a map entry per region
  expect_true(all(is.na(p$region)))
  expect_setequal(m$region, c("R1", "R2"))
})

test_that("write_model substitutes the artificial member on every backend", {
  scen <- interpolate_model(fold_model(), name = "f", fold = TRUE,
                            verbose = FALSE)
  for (sv in c("glpk", "julia_highs_barrier", "pyomo_highs_barrier")) {
    src <- written_source(scen, solver_options[[sv]])
    expect_gt(sum(grepl("ANYREGION", src)), 0L, label = sv)
  }
})

test_that("an unfolded scenario needs no substitution", {
  scen <- interpolate_model(fold_model(), name = "u", fold = FALSE,
                            verbose = FALSE)
  for (sv in c("glpk", "julia_highs_barrier")) {
    src <- written_source(scen, solver_options[[sv]])
    expect_equal(sum(grepl("ANYREGION", src)), 0L, label = sv)
  }
})

test_that("folded and unfolded solve to the same objective", {
  skip_on_cran()
  obj <- function(fold) {
    scen <- interpolate_model(fold_model(), name = paste0("o", fold),
                              fold = fold, verbose = FALSE)
    d <- withr::local_tempdir()
    s <- solve_scenario(scen, solver = solver_options$glpk, solver.dir = d)
    sum(as.data.frame(getData(s, "vObjective", merge = TRUE))$value, na.rm = TRUE)
  }
  expect_equal(obj(TRUE), obj(FALSE), tolerance = 1e-6)
})

# GAMS has no native parameter default, so every non-zero default must carry a
# row where an equation reads it. That used to be a refusal -- "requires a dense
# scenario" -- which cost the user the whole build. The write path now
# materialises them instead (`.densify_for_gams()`, R/solve.R) and reverts
# after, so a sparse scenario writes, folded or not, and the scenario handed in
# comes back unchanged.
test_that("a sparse folded scenario writes to GAMS and is handed back sparse", {
  scen <- interpolate_model(fold_model(), name = "g", fold = TRUE,
                            sparse = TRUE, verbose = FALSE)
  d <- withr::local_tempdir()
  rows_before <- .value_param_rows(scen)

  out <- write_model(scen, solver.dir = d,
                     solver = solver_options$gams_gdx_cplex)

  # the write happened
  expect_true(file.exists(file.path(d, "energyRt.gms")))
  expect_true(file.exists(file.path(d, "input", "data.gdx")))

  # ... and neither the returned scenario nor the one passed in was densified:
  # the conversion belongs to the written files only, like the artificial fold
  # member beside it
  for (s in list(out, scen)) {
    expect_true(isTRUE(s@status$sparse))
    expect_null(s@misc$gams_densify)
    expect_identical(.value_param_rows(s), rows_before)
  }
})

# The densify is what closes the gap, so assert the gap WAS there: a non-zero
# default that the sparse build dropped has a row in the written gdx.
test_that("the GAMS write materialises a default the sparse build dropped", {
  skip_if_not_installed("gamstransfer")
  scen <- interpolate_model(fold_model(), name = "gd", fold = FALSE,
                            sparse = TRUE, verbose = FALSE)
  d <- withr::local_tempdir()
  write_model(scen, solver.dir = d, solver = solver_options$gams_gdx_cplex)

  m <- getExportedValue("gamstransfer", "Container")$new(
    file.path(d, "input", "data.gdx"))
  syms <- m$listSymbols()
  # pick any parameter with a finite non-zero default that the sparse scenario
  # carries fewer rows of than the gdx does
  filled <- vapply(syms, function(nm) {
    p <- scen@modInp@parameters[[nm]]
    if (is.null(p) || !any(is.finite(p@defVal) & p@defVal != 0)) return(FALSE)
    sp <- nrow(as.data.frame(get_data_slot(p)))
    inherits(m[nm], "Parameter") && m[nm]$numberRecords > sp
  }, logical(1))
  expect_true(any(filled))
})

# Densify materialises every default over the domain and the fold collapses
# exactly that back, so a dense build is where folding pays most.
test_that("folding survives a dense interpolation", {
  scen <- interpolate_model(fold_model(), name = "d", fold = TRUE,
                            sparse = FALSE, verbose = FALSE)
  expect_gt(length(unlist(energyRt:::.folded_params(scen))), 0L)
  # `fold = TRUE` is the alias for the trimmable dims; `year` joined it because
  # a weather series repeated across milestones is where the saving actually is.
  expect_equal(scen@status$folded, c("region", "timeslice", "year"))
})

# GAMS spells a parameter's declaration and its use identically, so the rewrite
# is confined to non-declaration lines, and GAMS domain-checks a quoted label at
# compile time, so the set members must be included ahead of the equations.
test_that("a dense folded scenario writes GAMS with the member substituted", {
  scen <- interpolate_model(fold_model(), name = "gd", fold = TRUE,
                            sparse = FALSE, verbose = FALSE)
  d <- withr::local_tempdir()
  write_model(scen, solver.dir = d, solver = solver_options$gams_csv_cplex)
  gms <- readLines(file.path(d, "energyRt.gms"), warn = FALSE)
  hits <- grep("'ANYREGION'", gms, fixed = TRUE)
  expect_gt(length(hits), 0L)
  # never inside a declaration block
  expect_false(any(energyRt:::.gams_decl_lines(gms)[hits]))
  # the set include precedes the first equation definition
  inc <- grep("^[$]include[[:space:]]+sets[.]gms", gms)
  eqs <- grep("^eq[A-Za-z0-9_]+.*[.][.]", gms)
  expect_length(inc, 1L)
  expect_lt(inc, eqs[1])
  # set members (with the artificial one) come through sets.gms, not data.gms
  sets <- readLines(file.path(d, "sets.gms"), warn = FALSE)
  expect_true(any(grepl("input/region.gms", sets, fixed = TRUE)))
  dat <- readLines(file.path(d, "data.gms"), warn = FALSE)
  expect_false(any(grepl("input/region.gms", dat, fixed = TRUE)))
  reg <- readLines(file.path(d, "input", "region.gms"), warn = FALSE)
  expect_true(any(grepl("ANYREGION", reg, fixed = TRUE)))
  # the year wildcard is materialised for GAMS: no `'0'` label anywhere
  expect_false(any(grepl("'0'", gms, fixed = TRUE)))
})

# The artificial member belongs to the written files: the scenario handed back
# by write_model() / solve_scenario() still carries the NA wildcard.
test_that("the written scenario keeps its NA wildcards", {
  scen <- interpolate_model(fold_model(), name = "w", fold = TRUE,
                            verbose = FALSE)
  d <- withr::local_tempdir()
  out <- write_model(scen, solver.dir = d, solver = solver_options$glpk)
  reg <- as.data.frame(get_data_slot(out@modInp@parameters$region))$region
  expect_false("ANYREGION" %in% reg)
  p <- as.data.frame(get_data_slot(out@modInp@parameters$pTechAfs))
  expect_true(all(is.na(p$region)))
  # the substitution still fires on the next write
  src <- written_source(out, solver_options$glpk)
  expect_gt(sum(grepl("ANYREGION", src)), 0L)
})
