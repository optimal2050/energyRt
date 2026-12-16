# `@invcost$payback` is the COST-RECOVERY life, distinct from the technical life
# in `@vintage$olife`. It shortens the annuity period AND the years over which
# the annuity is charged (the eqXEac window); capacity keeps operating for its
# full `olife` after the annuity stops.
#
# The storage and trade equations take pXPayback where the user set one and
# fall back to pXOlife otherwise. A technology's two windows are maps built
# from the same values: mTechCohort (the years its capacity stands) and
# mTechEacCohort (the years it pays its annuity).

test_that("no payback leaves the parameter empty and the model unchanged", {
  skip_if_no_solver()
  sc <- rt_interp(rt_model(name = "p0", discount = 0.05), "p0")
  expect_length(rt_val(sc, "pTechPayback"), 0L)
  expect_equal(rt_val(sc, "pTechEac"), round(1000 * rt_crf(0.05, 40), 6))
})

test_that("payback shortens the annuity period", {
  skip_if_no_solver()
  sc <- rt_interp(rt_model(
    invcost = data.frame(invcost = 1000, payback = 10),
    name = "p1", discount = 0.05), "p1")
  expect_equal(rt_val(sc, "pTechPayback"), 10)
  expect_equal(rt_val(sc, "pTechEac"), round(1000 * rt_crf(0.05, 10), 6))
  # Strictly more per year than recovering over the full 40-year life.
  expect_gt(rt_val(sc, "pTechEac"), 1000 * rt_crf(0.05, 40))
})

test_that("the annuity stops at the end of the window, the capacity does not", {
  skip_if_no_solver()
  # `build_first_only` forbids new capacity after 2020, so every unit is the
  # 2020 vintage and the charging window is readable straight off vTechEac.
  # Milestones are 2020, 2025, 2035, 2045, 2051.
  pb <- rt_solve(rt_interp(rt_model(
    invcost = data.frame(invcost = 1000, payback = 10),
    build_first_only = TRUE, name = "p2", discount = 0.05), "p2"))
  base <- rt_solve(rt_interp(rt_model(
    build_first_only = TRUE, name = "p3", discount = 0.05), "p3"))

  eac_pb <- rt_by_year(pb, "vTechEac")
  eac_bs <- rt_by_year(base, "vTechEac")
  # Without payback the annuity runs the whole 40-year life: all 5 milestones.
  expect_setequal(names(eac_bs), c("2020", "2025", "2035", "2045", "2051"))
  expect_true(all(eac_bs > 0))
  # With a 10-year payback only the milestones inside the window are charged.
  expect_setequal(names(eac_pb), c("2020", "2025"))

  # ... while the capacity itself is untouched: same in every year, and present
  # long after the annuity has stopped.
  cap_pb <- rt_by_year(pb, "vTechCap")
  expect_setequal(names(cap_pb), c("2020", "2025", "2035", "2045", "2051"))
  expect_true(all(cap_pb > 0))
  expect_equal(unname(cap_pb), unname(rt_by_year(base, "vTechCap")))

  # Per charged year the payback annuity is the 10-year CRF, not the 40-year one.
  expect_equal(unname(eac_pb["2020"] / cap_pb["2020"]),
               round(1000 * rt_crf(0.05, 10), 4), tolerance = 1e-4)
  expect_equal(unname(eac_bs["2020"] / cap_pb["2020"]),
               round(1000 * rt_crf(0.05, 40), 4), tolerance = 1e-4)
})

test_that("payback must be positive and no longer than olife", {
  expect_error(
    rt_interp(rt_model(invcost = data.frame(invcost = 1000, payback = 50),
                       olife = 40L, name = "p4", discount = 0.05), "p4"),
    "cannot exceed `olife`")
  expect_error(
    rt_interp(rt_model(invcost = data.frame(invcost = 1000, payback = -5),
                       name = "p5", discount = 0.05), "p5"),
    "must be positive")
})

test_that("a payback of zero reads as unset, not as an instant recovery", {
  skip_if_no_solver()
  # 0 is the parameter default, so it cannot mean "recover immediately"; it is
  # treated as absent and the annuity falls back to the operational life.
  sc <- rt_interp(rt_model(invcost = data.frame(invcost = 1000, payback = 0),
                           name = "p6", discount = 0.05), "p6")
  expect_equal(rt_val(sc, "pTechEac"), round(1000 * rt_crf(0.05, 40), 6))
})

test_that("a payback off the milestone grid is reported, not silently rounded", {
  skip_if_no_solver()
  # Periods here are 1, 10, 10, 10, 9 years, so a 10-year payback from the 2020
  # vintage is charged over 1 + 10 = 11 years. Saying so is the whole point:
  # otherwise it looks like an exact recovery.
  # `verbose = TRUE`: the advisory is a `.say()`, so it is level-1 narration,
  # and a call that asks for silence now gets it. This read `verbose = FALSE`
  # while the emitters still consulted the option alone.
  expect_output(
    interpolate_model(rt_model(
      invcost = data.frame(invcost = 1000, payback = 10),
      name = "p7", discount = 0.05), name = "p7", fold = TRUE, verbose = TRUE),
    "does not land on a milestone boundary")
})

test_that("payback is refused only by the engine that does not implement it", {
  skip_if_no_solver()
  sc <- rt_interp(rt_model(invcost = data.frame(invcost = 1000, payback = 10),
                           name = "p8", discount = 0.05), "p8")
  guard <- utils::getFromNamespace(".assert_payback_supported", "energyRt")
  # Pyomo-Abstract is still on the pre-vintaging `pXEac * vXCap` form, where a
  # cost-recovery window has nothing to narrow, so it alone refuses.
  expect_error(guard(sc, "Pyomo-Abstract"), "not implemented for Pyomo-Abstract")
  # ... and accepted where there is none set.
  ok <- rt_interp(rt_model(name = "p9", discount = 0.05), "p9")
  expect_null(guard(ok, "Pyomo-Abstract"))
})

test_that("the cohort maps hold the life and the payback window of each build year", {
  # Milestones 2020, 2025, 2035, 2045, 2051; a life of 40 years, a payback of 10.
  sc <- rt_interp(rt_model(
    invcost = data.frame(invcost = 1000, payback = 10),
    name = "p10", discount = 0.05), "p10")
  years_of <- function(map, built) {
    d <- as.data.frame(get_data_slot(sc@modInp@parameters[[map]]))
    sort(d[[4]][d[[3]] == built])
  }
  expect_equal(years_of("mTechCohort", 2020), c(2020, 2025, 2035, 2045, 2051))
  expect_equal(years_of("mTechCohort", 2035), c(2035, 2045, 2051))
  expect_equal(years_of("mTechEacCohort", 2020), c(2020, 2025))
  expect_equal(years_of("mTechEacCohort", 2025), 2025)
  # without a payback the annuity runs the whole life
  s0 <- rt_interp(rt_model(name = "p11", discount = 0.05), "p11")
  pairs <- function(map) {
    d <- as.data.frame(get_data_slot(s0@modInp@parameters[[map]]))
    sort(paste(d[[3]], d[[4]]))
  }
  expect_identical(pairs("mTechEacCohort"), pairs("mTechCohort"))
})

test_that("payback is present in every backend template that claims to support it", {
  # A cheap structural guard: the eqXEac of each supported backend must
  # reference pXPayback, or for a technology the mTechEacCohort map that
  # carries its payback window. Catches a template edit that drops it, and a
  # `sysdata` that was not rebuilt after one. No solver needed.
  code <- utils::getFromNamespace(".modelCode", "energyRt")
  strip <- function(x, cmt) x[!grepl(cmt, x)]
  cases <- list(
    list(nm = "GLPK",          cmt = "^[[:space:]]*#"),
    list(nm = "GAMS",          cmt = "^[*]"),
    list(nm = "JuMP",          cmt = "^[[:space:]]*#"),
    list(nm = "PYOMOConcrete", cmt = "^[[:space:]]*#")
  )
  for (cs in cases) {
    src <- code[[cs$nm]]
    expect_true(!is.null(src), info = paste(cs$nm, "template missing"))
    body <- strip(src, cs$cmt)
    for (par in c("mTechEacCohort", "pStorageOutPayback", "pTradePayback")) {
      expect_true(any(grepl(par, body, fixed = TRUE)),
                  info = paste(cs$nm, "does not use", par))
    }
  }
  # Pyomo-Abstract was RETIRED: it was on the
  # pre-vintaging EAC form and could not carry payback. It must no longer be
  # shipped as a template at all -- that is what replaces the old
  # "must not pretend to support payback" assertion.
  expect_null(code[["PYOMOAbstract"]])
  expect_null(code[["PYOMOAbstractOutput"]])
})

test_that("payback reaches storage and trade, and their equations compile", {
  skip_if_no_solver()
  # eqStorageEac and eqTradeEac carry their own copy of the window condition, so
  # each needs its own exercise: a malformed MathProg condition does not produce
  # a wrong answer, it fails to compile. Solving is the assertion.
  BATT <- newStorage(
    "BATT", commodity = "ELC",
    invcost = data.frame(out.invcost = 300, out.payback = 5),
    vintage = data.frame(olife = 15L), duration = 4)
  TBD <- newTrade(
    "TBD_ELC", commodity = "ELC",
    routes = data.frame(src = c("R1", "R2"), dst = c("R2", "R1")),
    invcost = data.frame(invcost = 200, payback = 5),
    vintage = data.frame(olife = 20L), cap2act = 1)

  sc <- vt_interp(vt_model(BATT, TBD, name = "pbst"), "pbst")
  expect_equal(unique(rt_val(sc, "pStorageOutPayback")), 5)
  expect_equal(unique(rt_val(sc, "pTradePayback")), 5)
  expect_equal(rt_val(sc, "pStorageOutEac"), round(300 * rt_crf(0.05, 5), 6))
  expect_equal(rt_val(sc, "pTradeEac"), round(200 * rt_crf(0.05, 5), 6))

  sol <- vt_solve(sc)
  expect_equal(sol@modOut@stage, "solved")

  # Both classes validate the same way as technology.
  expect_error(vt_interp(vt_model(
    newStorage("BATT2", commodity = "ELC",
               invcost = data.frame(out.invcost = 300, out.payback = 40),
               vintage = data.frame(olife = 15L), duration = 4),
    name = "pbs2"), "pbs2"), "cannot exceed `olife`")
})
