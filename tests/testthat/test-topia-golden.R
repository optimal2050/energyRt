# =========================================================================== #
# TOPIA golden regression -- pins the shipped teaching model that the frozen
# (eval = FALSE) vignettes describe as "validated out-of-band": base layouts
# R1 / R3 on d365_h24_1dps and four scenario levers on R1, each against
# tests/testthat/goldens/topia.json (captured by make_goldens.R, which
# refuses a benchmark that fails verify_solution()).
#
# Lever note: CO2_CAP and CT_CO2 move the objective on R1; RES_SHARE and
# EARLY_RET do not bind there, and the goldens pin that invariance too.
# NO_NEW_NUC needs a layout with nuclear and runs on R7 in the full suite.
# =========================================================================== #

# @covers vObjective vTechNewCap vTechOut depth=S backends=glpk
# The R3 corridors carry a flow cost, so the frozen objective moves with
# `trade@varom`: this entry is what pins it to a number.
# @covers pTradeIrVarom depth=X backends=glpk
test_that("TOPIA layouts and levers reproduce their goldens (GLPK)", {
  skip_if_no_solver()
  g <- skip_if_no_golden("topia")
  entries <- ut_entries()
  objs <- c()
  for (nm in names(g)) {
    skip_if(is.null(entries[[nm]]), paste0("entry ", nm, " not in ut_entries()"))
    scen <- ut_solve_glpk(entries[[nm]], paste0("utg_", nm))
    vs <- verify_solution(scen)
    expect_true(vs$ok, label = paste0(nm, " invariants"))
    expect_true(isTRUE(scen@status$solved), label = paste0(nm, " solved"))
    expect_matches_golden(scen, "topia", nm, kind = "same_solver")
    objs[nm] <- .fork_objective(scen)
  }
  # levers can only constrain (or tax): never cheaper than the base of the SAME
  # layout, which is what the entry's suffix names
  for (nm in setdiff(names(objs), c("base_R1", "base_R3"))) {
    base <- paste0("base_", sub("^.*_", "", nm))
    skip_if(is.null(objs[[base]]), paste0("no base entry for ", nm))
    expect_gte(objs[[nm]], objs[[base]] - 1e-6)
  }
  # the carbon tax strictly increases the objective
  expect_gt(objs[["ctco2_R1"]], objs[["base_R1"]])
})
