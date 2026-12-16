# Vintages that differ on the capacity side only can share one activity: each
# keeps its capacity side as a technology of its own, and a base technology
# carries the commodities, availability and weather, with the weighted sum of
# their capacities as its capacity (mTechVariant, pTechVariantWeight,
# eqTechCap). Opt-in for now: options(energyRt.shared_activity = TRUE).

sa_scen <- function(shared, name) {
  withr::local_options(energyRt.shared_activity = shared)
  mod <- suppressMessages(build_topia(preset = "tiny", as = "model",
                                      name = "SA", quiet = TRUE))
  suppressMessages(suppressWarnings(interpolate_model(mod, name = name)))
}

test_that("the vintages of a pinned plant get a base and keep their capacity side", {
  sc <- sa_scen(TRUE, "sa_on")
  pv <- sc@modInp@sets$variant
  base <- pv[pv$role %in% "base", , drop = FALSE]
  expect_equal(base$name, "ESOL_CLFL")
  vr <- pv[pv$carrier %in% "ESOL_CLFL", , drop = FALSE]
  expect_setequal(vr$vintage, c("2015", "2030", "2045"))
  expect_equal(vr$weight, c(1, 1, 1))
  m <- as.data.frame(get_data_slot(sc@modInp@parameters[["mTechVariant"]]))
  expect_setequal(m[[2]], vr$name)
  expect_true(all(m[[1]] == "ESOL_CLFL"))
  # the base carries the output, the variants none
  out <- as.data.frame(get_data_slot(sc@modInp@parameters[["mTechOutComm"]]))
  expect_true("ESOL_CLFL" %in% out$tech)
  expect_false(any(vr$name %in% out$tech))
  # a base holds no capacity of its own: nothing of it ages out
  po <- as.data.frame(get_data_slot(sc@modInp@parameters[["mvTechPhaseOut"]]))
  expect_false("ESOL_CLFL" %in% po$tech)
})

test_that("without the option every vintage is a full technology", {
  sc <- sa_scen(FALSE, "sa_off")
  pv <- sc@modInp@sets$variant
  expect_false("role" %in% names(pv) && any(pv$role %in% "base"))
  expect_equal(nrow(as.data.frame(get_data_slot(sc@modInp@parameters[["mTechVariant"]]))), 0L)
})

test_that("sharing the activity leaves the optimum and the capacities unchanged", {
  skip_if_no_solver()
  slv <- function(sc) suppressMessages(suppressWarnings(
    solve_scenario(sc, solver = solver_options$glpk, wait = TRUE)))
  a <- slv(sa_scen(FALSE, "sa_a"))
  b <- slv(sa_scen(TRUE, "sa_b"))
  val <- function(s, v) suppressMessages(getData(s, v, merge = TRUE))
  expect_equal(val(b, "vObjective")$value, val(a, "vObjective")$value, tolerance = 1e-8)
  cap <- function(s) {
    d <- val(s, "vTechCap")
    d <- d[grepl("_VIN", d$tech), c("tech", "region", "year", "value")]
    d[order(d$tech, d$region, d$year), ]
  }
  expect_equal(cap(b)$value, cap(a)$value, tolerance = 1e-6)
  # the base's capacity is the sum of its variants', and its output theirs
  cb <- val(b, "vTechCap")
  base <- cb[cb$tech == "ESOL_CLFL", ]
  vars <- cb[grepl("^ESOL_VIN", cb$tech), ]
  tot <- tapply(vars$value, vars$year, sum)
  expect_equal(base$value[order(base$year)],
               as.numeric(tot[order(as.integer(names(tot)))]), tolerance = 1e-8)
  out <- function(s) sum(val(s, "vTechOut")$value[grepl("^ESOL", val(s, "vTechOut")$tech)])
  expect_equal(out(b), out(a), tolerance = 1e-6)
})
