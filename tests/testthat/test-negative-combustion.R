# A negative `combustion` removes the emission: biomass with carbon capture.
# The total of a region may go below zero where the emission commodity has
# `limtype = "FREE"`.

nc_model <- function(coal = 6, limtype = "FREE", combustion = -0.9, agg = FALSE) {
  objs <- list(
    newCommodity("COA", timeframe = "ANNUAL", emis = data.frame(comm = "CO2", emis = 1)),
    newCommodity("BIO", timeframe = "ANNUAL", emis = data.frame(comm = "CO2", emis = 1)),
    newCommodity("CO2", timeframe = "ANNUAL", limtype = limtype),
    newCommodity("ELC", timeframe = "ANNUAL"),
    newSupply("SUP_COA", commodity = "COA", supply = data.frame(cost = 1)),
    newSupply("SUP_BIO", commodity = "BIO", supply = data.frame(cost = 5)),
    newDemand("DEM_ELC", commodity = "ELC", demand = data.frame(demand = 10)),
    newTax("TAX", comm = if (agg) "GHG" else "CO2", tax = data.frame(bal = 2)),
    newTechnology("EBECCS",
      input = data.frame(comm = "BIO", combustion = combustion),
      output = list(comm = "ELC"), cap2act = 1,
      capacity = data.frame(region = "R1", cap.fx = 10 - coal)))
  if (coal > 0) objs <- c(objs, newTechnology("ECOA",
    input = data.frame(comm = "COA", combustion = 1),
    output = list(comm = "ELC"), cap2act = 1,
    capacity = data.frame(region = "R1", cap.fx = coal)))
  if (agg) objs <- c(objs, newCommodity("GHG", timeframe = "ANNUAL",
    limtype = limtype, agg = data.frame(comm = "CO2", agg = 1)))
  newModel("nc", region = "R1", calendar = en_calendars[["d1_h1"]],
           horizon = newHorizon(2025), discount = 0,
           repo = do.call(newRepository, c(list("r"), objs)))
}
nc_solve <- function(mod, solver = "glpk") {
  scen <- suppressWarnings(suppressMessages(interpolate_model(
    mod, name = paste0("nc_", solver), overwrite = TRUE, verbose = 0)))
  suppressWarnings(suppressMessages(solve_scenario(
    scen, solver = solver_options[[solver]], verbose = 0)))
}
nc_sum <- function(scen, v, ...) {
  d <- suppressMessages(getData(scen, v, merge = TRUE, ...))
  if (is.null(d) || !nrow(d)) 0 else sum(d$value)
}

test_that("a removal offsets the emissions of the region", {
  skip_if_no_solver()
  s <- nc_solve(nc_model(coal = 6, limtype = "LO"))
  expect_equal(nc_sum(s, "vEmsFuelTot"), 6 - 0.9 * 4)
  expect_equal(nc_sum(s, "vObjective"), 6 + 5 * 4 + 2 * 2.4)
})

test_that("a region may remove more than it emits with limtype FREE", {
  skip_if_no_solver()
  s <- nc_solve(nc_model(coal = 0))
  expect_equal(nc_sum(s, "vBalance", comm = "CO2"), -9)
  expect_equal(nc_sum(s, "vObjective"), 50 - 18)
  v <- suppressMessages(verify_solution(s, verbose = FALSE))
  expect_true(v$ok)
})

test_that("an aggregate of the emission goes below zero with it", {
  skip_if_no_solver()
  s <- nc_solve(nc_model(coal = 0, agg = TRUE))
  expect_equal(nc_sum(s, "vBalance", comm = "GHG"), -9)
  expect_equal(nc_sum(s, "vObjective"), 50 - 18)
})

test_that("the back-ends agree on a net removal", {
  skip_if_tier_below("cross")
  skip_if_no_solver()
  # GAMS where its licence was probed, or through NEOS
  gams <- isTRUE(.probe_verdict()[["gams"]]$ok) ||
    identical(Sys.getenv("ENERGYRT_TEST_GAMS"), "neos")
  engines <- c("mm_highs", if (backend_usable("julia")) "julia_highs",
               if (backend_usable("pyomo")) "pyomo_glpk",
               if (gams && backend_usable("gams")) "gams_gdx_cplex")
  for (e in engines) {
    expect_equal(nc_sum(nc_solve(nc_model(coal = 0), e), "vObjective"), 32,
                 tolerance = 1e-6, info = e)
  }
})

test_that("interpolation names a removed emission that is not FREE", {
  note <- function(m) paste(capture.output(suppressWarnings(interpolate_model(
    m, name = "nc_n", ondisk = FALSE, verbose = 1))), collapse = "\n")
  expect_match(note(nc_model(limtype = "LO")), "limit on the balance: CO2")
  expect_no_match(note(nc_model(limtype = "FREE")), "limit on the balance")
  expect_no_match(note(nc_model(limtype = "LO", combustion = 0.1)), "limit on the balance")
})

test_that("the emission-cap check counts only what burns", {
  cap <- function(...) {
    m <- nc_model(...)
    m <- add(m, newConstraint("CAP", eq = "<=", rhs = 1,
      for.each = data.frame(comm = "CO2", year = 2025),
      term1 = list(variable = "vEmsFuelTot")))
    s <- suppressWarnings(suppressMessages(interpolate_model(
      m, name = "nc_c", ondisk = FALSE, verbose = 0)))
    f <- check_feasibility(s, verbose = FALSE)
    any(as.data.frame(f)$check %in% "emission-cap")
  }
  expect_false(cap(coal = 0, combustion = 0))
  expect_false(cap(coal = 0, combustion = -0.9))
})
