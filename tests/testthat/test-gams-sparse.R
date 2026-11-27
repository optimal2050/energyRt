# @covers .densify_for_gams .revert_densify_for_gams expand_default_values trim_parameters depth=S

# GAMS has no `default` clause: an absent tuple reads as 0, so every parameter
# with a finite non-zero `defVal` must carry a row wherever an equation reads
# it. Every other backend says it in one line -- GMPL `param X default v`, a
# JuMP `pXDef`, a Pyomo `Param(default=)` -- which is why GAMS alone used to
# refuse a scenario built with the default `sparse = TRUE`, costing the user the
# whole build. The write path now materialises the defaults instead.
#
# A sparse scenario is a COMPLETE model, not a damaged dense one: its
# value-derived maps were built from its own parameters, and GLPK / JuMP /
# Pyomo / multimod all solve it and agree. So nothing here reproduces a
# `sparse = FALSE` build. What must hold is the no-silent-zero invariant below.

# Every tuple of a parameter's gate domain that carries no row. The gate is the
# same authority the densifier uses, so this measures COVERAGE of the declared
# gate -- it cannot tell that a gate is itself narrower than what the template
# indexes (see the note on up-aggregation at the end of this file).
.gs_uncovered <- function(scen) {
  pool <- .densify_map_pool(scen)
  out <- list()
  for (pn in names(scen@modInp@parameters)) {
    p <- scen@modInp@parameters[[pn]]
    if (is.null(p) || p@type %in% c("set", "map")) next
    idx <- which(is.finite(p@defVal) & p@defVal != 0)
    if (!length(idx)) next
    dom <- .densify_domain(scen, p@dimSets, pool, pn)
    if (is.null(dom) || !nrow(dom)) next
    d <- as.data.frame(get_data_slot(p))
    if (is.null(d)) d <- p@data[0, , drop = FALSE]
    for (i in idx) {
      sub <- if (p@type == "bounds" && "type" %in% names(d)) {
        d[d$type == c("lo", "up")[i], , drop = FALSE]
      } else {
        d
      }
      n <- nrow(dplyr::anti_join(
        dom, unique(sub[, p@dimSets, drop = FALSE]), by = p@dimSets))
      if (n > 0) {
        out[[length(out) + 1L]] <- paste0(
          pn, if (p@type == "bounds") paste0("[", c("lo", "up")[i], "]") else "",
          " (", n, " of ", nrow(dom), ")")
      }
    }
  }
  unlist(out)
}

# Two seasons, two milestones, four objects -- small enough for a GAMS DEMO
# licence (2000 rows/columns), which the shared fixtures are not. It still
# carries the parameters that matter here: every technology brings a non-zero
# default (`pTechAf`'s upper bound, `pTechCinp2use`, `pTechCap2act`).
.gs_small <- function() {
  objs <- list(
    newCommodity("COA", timeframe = "ANNUAL"),
    newCommodity("ELC", timeframe = "SEASON"),
    newSupply("SUP", commodity = "COA", supply = data.frame(cost = 1)),
    newTechnology("ECOA", input = list(comm = "COA"),
                  output = list(comm = "ELC"),
                  invcost = data.frame(invcost = 900),
                  vintage = data.frame(olife = 30L), cap2act = 1),
    newDemand("DE", commodity = "ELC",
              demand = data.frame(timeslice = c("WIN", "SUM"),
                                  demand = c(20, 20))))
  newModel("gss", repo = do.call(newRepository, c(list("r"), objs)),
           calendar = newCalendar(timetable = make_timetable(
             struct = list(ANNUAL = "ANNUAL", SEASON = c("WIN", "SUM"))),
             name = "gssc"),
           region = "R1", horizon = newHorizon(2020:2030, intervals = 10),
           discount = 0)
}

# `.gs_small()` plus a technology declared COARSER than an input it uses: MILL
# is ANNUAL and consumes ELC, which is SEASON. That is the shape whose
# up-aggregation terms read a conversion coefficient at the coarse cell.
.gs_coarse <- function() {
  objs <- list(
    newCommodity("COA", timeframe = "ANNUAL"),
    newCommodity("ELC", timeframe = "SEASON"),
    newCommodity("STEEL", timeframe = "ANNUAL"),
    newSupply("SUP", commodity = "COA", supply = data.frame(cost = 1)),
    newTechnology("ECOA", input = list(comm = "COA"),
                  output = list(comm = "ELC"),
                  invcost = data.frame(invcost = 900),
                  vintage = data.frame(olife = 30L), cap2act = 1),
    newTechnology("MILL", input = list(comm = "ELC"),
                  output = list(comm = "STEEL"), timeframe = "ANNUAL",
                  invcost = data.frame(invcost = 50),
                  vintage = data.frame(olife = 30L), cap2act = 1),
    newDemand("DS", commodity = "STEEL", demand = data.frame(demand = 4)),
    newDemand("DE", commodity = "ELC",
              demand = data.frame(timeslice = c("WIN", "SUM"),
                                  demand = c(20, 20))))
  newModel("gsc", repo = do.call(newRepository, c(list("r"), objs)),
           calendar = newCalendar(timetable = make_timetable(
             struct = list(ANNUAL = "ANNUAL", SEASON = c("WIN", "SUM"))),
             name = "gscc"),
           region = "R1", horizon = newHorizon(2020:2030, intervals = 10),
           discount = 0)
}

test_that("a coarse technology's conversion coefficient is gated at the coarse cell", {
  # `eqTechSng2Sng` reads `pTechCinp2use` in three terms, and the two
  # `mTechProcAgg*` sums take it at the COARSE cell while the flow -- and so
  # `mvTechInp`, which used to be the whole gate -- lives at the fine one. GLPK
  # fell back to its declared default there; GAMS has none and read 0, deleting
  # the input term and returning modelstat 19. The gate therefore includes the
  # equation-domain maps, and this asserts the cells they add are covered.
  for (sparse in c(TRUE, FALSE)) {
    scen <- interpolate_model(.gs_coarse(), name = paste0("gsc", sparse),
                              sparse = sparse, verbose = FALSE)
    dn <- if (sparse) .densify_for_gams(scen, verbose = FALSE) else scen
    p <- dn@modInp@parameters$pTechCinp2use
    skip_if(is.null(p), "fixture has no pTechCinp2use")
    have <- unique(as.data.frame(get_data_slot(p))[, p@dimSets, drop = FALSE])

    # every cell the equation indexes, straight off its own domain map
    eq <- dn@modInp@parameters$meqTechSng2Sng
    skip_if(is.null(eq), "fixture generates no eqTechSng2Sng")
    read <- unique(as.data.frame(get_data_slot(eq))[, p@dimSets, drop = FALSE])
    skip_if(nrow(read) == 0, "no eqTechSng2Sng rows")

    expect_identical(
      nrow(dplyr::anti_join(read, have, by = p@dimSets)), 0L,
      info = paste("sparse =", sparse,
                   "-- cells eqTechSng2Sng reads with no pTechCinp2use value"))
  }
})

test_that("no non-zero default is left without a row after the GAMS densify", {
  scen <- interpolate_model(fold_model(), name = "gsnz", sparse = TRUE,
                            verbose = FALSE)

  # the gap is real before the conversion -- otherwise this test proves nothing
  expect_gt(length(.gs_uncovered(scen)), 0L)

  dn <- .densify_for_gams(scen, verbose = FALSE)
  left <- .gs_uncovered(dn)
  expect_identical(left, NULL, info = paste(
    "gate tuples still without a value:", paste(left, collapse = ", ")))
})

test_that("the densify is reverted, so the caller's scenario is untouched", {
  scen <- interpolate_model(fold_model(), name = "gsrev", sparse = TRUE,
                            verbose = FALSE)
  before <- .value_param_rows(scen)

  dn <- .densify_for_gams(scen, verbose = FALSE)
  expect_false(isTRUE(dn@status$sparse))
  expect_false(is.null(dn@misc$gams_densify))
  expect_gt(.value_param_rows(dn), before)

  back <- .revert_densify_for_gams(dn)
  expect_true(isTRUE(back@status$sparse))
  expect_null(back@misc$gams_densify)
  expect_identical(.value_param_rows(back), before)

  # a no-op on a scenario it never converted
  expect_identical(.revert_densify_for_gams(scen)@status$sparse, TRUE)
})

test_that("the dense path is unchanged by the write-path arguments", {
  # `expand_default_values(exclude = )` and `trim_parameters(wipe_empty = )`
  # exist for the sparse write path; their defaults must leave the dense build
  # bit-identical, because that is the build every GAMS cell is validated on.
  d1 <- interpolate_model(fold_model(), name = "gsd1", sparse = FALSE,
                          verbose = FALSE)
  expect_identical(.value_param_rows(trim_parameters(d1, verbose = FALSE)),
                   .value_param_rows(d1))
  expect_identical(
    .value_param_rows(expand_default_values(d1, verbose = FALSE)),
    .value_param_rows(d1))
})

test_that("a sparse scenario solves on GAMS exactly as it does on GLPK", {
  skip_on_cran()
  skip_if_no_gams()
  skip_if_no_solver()

  # One scenario, two backends. Not a sparse-vs-dense comparison: those are two
  # different valid models, and this asserts the weaker, meaningful thing --
  # GAMS renders the sparse model the same way GLPK does.
  #
  # `.gs_small()` rather than a shared fixture: a GAMS DEMO licence caps the
  # model at 2000 rows/columns and refuses anything larger with solver code 7,
  # which neither `fold_model()` nor `sp_tech()` fits (measured 2026-11-26).
  # That is an environment limit, not a defect, so a refusal skips.
  scen <- interpolate_model(.gs_small(), name = "gssolve", sparse = TRUE,
                            verbose = FALSE)
  obj <- function(s) {
    sum(as.data.frame(getData(s, "vObjective", merge = TRUE))$value, na.rm = TRUE)
  }
  g <- solve_scenario(scen, solver = solver_options$glpk,
                      solver.dir = withr::local_tempdir(), verbose = FALSE)
  for (preset in c("gams_csv_cplex", "gams_gdx_cplex")) {
    a <- try(solve_scenario(scen, solver = solver_options[[preset]],
                            solver.dir = withr::local_tempdir(),
                            verbose = FALSE), silent = TRUE)
    if (inherits(a, "try-error") &&
        grepl("error code 7", conditionMessage(attr(a, "condition")))) {
      skip("GAMS licence refuses this model (demo limit)")
    }
    expect_equal(obj(a), obj(g), tolerance = 1e-6, info = preset)
  }
})

# NOT covered here, and measured 2026-11-26 rather than assumed: on a
# technology declared COARSER than an input it uses, GAMS returns modelstat 19
# (infeasible) where GLPK solves -- in the DENSE build as much as the sparse
# one, so it predates this change. `pTechCinp2use` / `pTechCinp2ginp` are read
# at the COARSE cell by the `mTechProcAggRegion` / `mTechProcAggTimeslice`
# terms of eqTechSng2Sng / eqTechGrp2Sng, which `mvTechInp` -- their gate --
# need not contain; GLPK falls back to its declared default and GAMS reads 0.
# `.gs_uncovered()` cannot see it, because the gate it checks against is the
# narrow one. Catching that class needs the gate compared against the
# template's own index expressions.
