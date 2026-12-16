# Vintages that differ on the capacity side only can share one activity: each
# keeps its capacity side as a technology of its own, and a base technology
# carries the commodities, availability and weather, with the weighted sum of
# their capacities as its capacity (mTechVariant, pTechVariantWeight,
# eqTechCap). On by default; options(energyRt.shared_activity = FALSE) expands.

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
  # a capacity variant has no activity and no availability row
  for (nm in c("mvTechAct", "meqTechAfUp", "meqTechAfFx")) {
    d <- as.data.frame(get_data_slot(sc@modInp@parameters[[nm]]))
    expect_false(any(vr$name %in% d$tech), info = nm)
  }
  # but keeps the flow its capacity drives
  ai <- as.data.frame(get_data_slot(sc@modInp@parameters[["mTechCap2AInp"]]))
  expect_true(all(vr$name %in% ai$tech))
  # a base holds no capacity of its own: nothing of it ages out
  po <- as.data.frame(get_data_slot(sc@modInp@parameters[["mvTechPhaseOut"]]))
  expect_false("ESOL_CLFL" %in% po$tech)
})

test_that("a technology can keep all or some of its vintages apart", {
  withr::local_options(energyRt.shared_activity = TRUE)
  mod <- suppressMessages(build_topia(preset = "tiny", as = "model",
                                      name = "SA", quiet = TRUE))
  roles <- function(m) {
    pv <- getVariants(m, class = "technology", base_process = TRUE)
    pv[pv$base == "ESOL", c("name", "vintage", "carrier", "role")]
  }
  find <- function(m) {
    for (i in seq_along(m@data)) if ("ESOL" %in% names(m@data[[i]]@data)) return(i)
  }
  i <- find(mod)
  off <- mod
  off@data[[i]]@data$ESOL <- update(off@data[[i]]@data$ESOL, shared_activity = FALSE)
  expect_output(show(off@data[[i]]@data$ESOL), "shared activity: off")
  r <- roles(off)
  expect_false(any(r$role %in% "base"))
  expect_true(all(is.na(r$carrier)))
  one <- mod
  one@data[[i]]@data$ESOL <- update(one@data[[i]]@data$ESOL, shared_activity = "2030")
  r <- roles(one)
  expect_true(is.na(r$carrier[r$vintage %in% "2030"]))
  expect_equal(sum(!is.na(r$carrier)), 2L)
  expect_equal(sum(r$role %in% "base"), 1L)
  # back to the default: nothing is kept
  on <- update(one@data[[i]]@data$ESOL, shared_activity = TRUE)
  expect_null(on@misc$shared_activity)
})

test_that("shared_activity is an argument of newTechnology()", {
  mk <- function(...) newTechnology("TV", output = list(comm = "ELC"),
    vintage = data.frame(vintage = c("2020", "2030"), olife = c(25L, 25L)), ...)
  expect_null(mk()@misc$shared_activity)
  expect_false(mk(shared_activity = FALSE)@misc$shared_activity)
  expect_equal(mk(shared_activity = "2030")@misc$shared_activity, "2030")
  expect_error(mk(shared_activity = "2040"), "not a vintage or cluster")
  expect_error(mk(shared_activity = NA), "must be TRUE, FALSE")
  expect_error(mk(shared_activity = 1), "must be TRUE, FALSE")
})

test_that("a vintage named in an activity term of a constraint keeps its own activity", {
  withr::local_options(energyRt.shared_activity = TRUE)
  mod <- suppressMessages(build_topia(preset = "tiny", as = "model",
                                      name = "SA", quiet = TRUE))
  cns <- newConstraint("SA_OUT", eq = "<=", rhs = 1e6,
    term1 = list(variable = "vTechOut", for.sum = list(tech = "ESOL_VIN2045_CLFL")))
  pv <- getVariants(add(mod, cns), class = "technology", base_process = TRUE)
  pv <- pv[pv$base == "ESOL", ]
  expect_true(is.na(pv$carrier[pv$vintage %in% "2045"]))
  expect_equal(sum(!is.na(pv$carrier)), 2L)
  # a capacity term leaves the group whole
  cap <- newConstraint("SA_CAP", eq = "<=", rhs = 1e6,
    term1 = list(variable = "vTechCap", for.sum = list(tech = "ESOL_VIN2045_CLFL")))
  pv <- getVariants(add(mod, cap), class = "technology", base_process = TRUE)
  expect_equal(sum(!is.na(pv$carrier[pv$base == "ESOL"])), 3L)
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
  # the base's capacity is the sum of its variants'; it is an effective
  # capacity, so capacity results show the variants only
  cb <- val(b, "vTechCap")
  expect_false("ESOL_CLFL" %in% cb$tech)
  raw <- as.data.frame(get_data_slot(b@modOut@variables[["vTechCap"]]))
  base <- raw[raw$tech == "ESOL_CLFL", ]
  vars <- cb[grepl("^ESOL_VIN", cb$tech), ]
  tot <- tapply(vars$value, vars$year, sum)
  expect_equal(base$value[order(base$year)],
               as.numeric(tot[order(as.integer(names(tot)))]), tolerance = 1e-8)
  # and its output is theirs
  out <- function(s) sum(val(s, "vTechOut")$value[grepl("^ESOL", val(s, "vTechOut")$tech)])
  expect_equal(out(b), out(a), tolerance = 1e-6)
  # the land each vintage takes is unchanged
  land <- function(s) {
    d <- val(s, "vTechAInp")
    d <- d[grepl("^ESOL", d$tech), ]
    tapply(d$value, d$year, sum)
  }
  expect_equal(land(b), land(a), tolerance = 1e-6)
  # levelized cost by vintage: each takes its share of the base's output, by
  # capacity, and the shares add up to the output
  lc <- suppressMessages(levcost(b, name = "ESOL"))
  expect_s3_class(lc, "levcost_variants")
  expect_true(all(grepl("^ESOL_VIN", names(lc))))
  yrs <- c("2030", "2040", "2050")
  shared_out <- Reduce(`+`, lapply(lc, function(x) {
    y <- x$cost_yearly
    v <- stats::setNames(y$output, y$year)[yrs]
    v[is.na(v)] <- 0
    unname(v)
  }))
  # annual totals, as levcost() reads them
  o <- suppressMessages(getData(b, "vTechOut", merge = TRUE, timeframe = "lowest"))
  o <- o[o$tech == "ESOL_CLFL", ]
  expect_equal(shared_out, as.numeric(tapply(o$value, o$year, sum)[yrs]),
               tolerance = 1e-6)
})
