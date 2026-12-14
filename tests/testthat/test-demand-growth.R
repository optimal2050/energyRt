# =========================================================================== #
# demand@growth: a multiplier on @demand by year and region.
#
# The contract is that the factor is R-SIDE ONLY -- it is multiplied into
# pDemand before the model is written -- so the test that matters is that a
# growth-declared demand and the same thing declared by hand produce the same
# parameter, and the same written model. See R/class-demand.R.
# =========================================================================== #

dg_demand <- function(...) {
  newDemand(
    "DEM", commodity = "ELC",
    demand = data.frame(region = c("R1", "R1", "R2"),
                        year = 2025L,
                        timeslice = c("WIN", "SUM", "WIN"),
                        demand = c(10, 8, 6)),
    ...
  )
}

# the (dem, comm, region, year, timeslice, value) table obj2modInp builds
dg_dat <- function(obj) {
  d <- as.data.frame(obj@demand)
  data.table::data.table(dem = obj@name, comm = obj@commodity,
                         region = d$region, year = d$year,
                         timeslice = d$timeslice,
                         value = as.numeric(d$demand))
}

dg_apply <- function(obj, regions = c("R1", "R2"), years = NULL) {
  as.data.frame(energyRt:::.demand_apply_growth(obj, dg_dat(obj), regions,
                                                years = years))
}

# @covers pDemand depth=U
test_that("a factor multiplies the declared year and emits the others", {
  obj <- dg_demand(unit = "GWh",
                   growth = data.frame(year = c(2025, 2050), growth = c(1, 1.5)))
  out <- dg_apply(obj)
  expect_setequal(unique(out$year), c(2025L, 2050L))
  got <- out$value[out$year == 2050 & out$region == "R1" & out$timeslice == "WIN"]
  expect_equal(got, 15)
  # the factor of 1 leaves the base year alone
  expect_equal(out$value[out$year == 2025 & out$region == "R1" &
                           out$timeslice == "WIN"], 10)
})

test_that("the factor is interpolated onto every milestone", {
  # `back.inter.forth`, the rule pDemand itself carries: linear between the
  # declared years, constant beyond them
  obj <- dg_demand(unit = "GWh",
                   growth = data.frame(year = c(2030, 2050),
                                       growth = c(1.1, 1.5)))
  out <- dg_apply(obj, years = c(2025L, 2030L, 2040L, 2050L))
  one <- function(y) out$value[out$year == y & out$region == "R1" &
                                 out$timeslice == "WIN"]
  expect_equal(one(2025), 11)    # back: held at the earliest anchor
  expect_equal(one(2030), 11)
  expect_equal(one(2040), 13)    # linear between 1.1 and 1.5
  expect_equal(one(2050), 15)
})

test_that("a single declared year carries across the horizon", {
  obj <- dg_demand(unit = "GWh", growth = data.frame(year = 2050, growth = 2))
  out <- dg_apply(obj, years = c(2025L, 2050L))
  expect_equal(sort(out$value[out$year == 2025]), c(12, 16, 20))
  expect_equal(sort(out$value[out$year == 2050]), c(12, 16, 20))
})

test_that("a key the slot says nothing about takes a factor of 1", {
  obj <- dg_demand(unit = "GWh",
                   growth = data.frame(region = "R1", year = 2050, growth = 3))
  out <- dg_apply(obj, years = c(2025L, 2050L))
  # R2 is untouched at every milestone, R1 is scaled at every milestone
  expect_equal(unique(out$value[out$region == "R2"]), 6)
  expect_setequal(out$value[out$region == "R1"], c(24, 30))
})

test_that("a factor with no year applies to the whole horizon", {
  obj <- dg_demand(unit = "GWh",
                   growth = data.frame(year = NA_integer_, growth = 1.5))
  out <- dg_apply(obj, years = c(2025L, 2050L))
  expect_setequal(unique(out$year), c(2025L, 2050L))
  expect_equal(sort(out$value[out$year == 2050]), c(9, 12, 15))
})

test_that("a factor can be narrowed to one region", {
  obj <- dg_demand(unit = "GWh",
                   growth = data.frame(region = "R1", year = 2050, growth = 3))
  out <- dg_apply(obj)
  expect_setequal(out$value[out$region == "R1"], c(24, 30))
  expect_equal(unique(out$value[out$region == "R2"]), 6)
})

test_that("an empty slot changes nothing", {
  obj <- dg_demand(unit = "GWh")
  expect_equal(dg_apply(obj)$value, c(10, 8, 6))
})

test_that("a timeslice column in the slot is refused", {
  expect_error(
    dg_demand(unit = "GWh",
              growth = data.frame(year = 2050, timeslice = "WIN", growth = 2)),
    "timeslice"
  )
})

test_that("the two sides of the unit cannot both claim a measure", {
  obj <- dg_demand(unit = "GWh", growth_unit = "GWh",
                   growth = data.frame(year = 2050, growth = 2))
  expect_error(energyRt:::.check_demand_growth_units(obj), "both")
  expect_error(energyRt:::.check_demand_growth_units(obj), "GWh")
})

test_that("either side alone is accepted, and neither is not an error", {
  # a quantity with a plain multiplier
  q <- dg_demand(unit = "GWh", growth = data.frame(year = 2050, growth = 2))
  expect_true(energyRt:::.check_demand_growth_units(q))
  expect_identical(as.character(q@units$comm[1]), "GWh")
  expect_true(is.na(q@units$growth[1]))
  # a shape whose factor carries the quantity
  s <- dg_demand(growth_unit = "GWh", growth = data.frame(year = 2050, growth = 2))
  expect_true(energyRt:::.check_demand_growth_units(s))
  expect_identical(as.character(s@units$growth[1]), "GWh")
  # and a demand that claims nothing at all still works: "leave it empty to
  # claim nothing" is the documented stance for every unit in the package
  n <- dg_demand(growth = data.frame(year = 2050, growth = 2))
  expect_true(energyRt:::.check_demand_growth_units(n))
  expect_equal(sort(dg_apply(n)$value[dg_apply(n)$year == 2050]), c(12, 16, 20))
})

test_that("the slot survives a round trip through update()", {
  obj <- dg_demand(unit = "GWh", growth = data.frame(year = 2050, growth = 2))
  expect_equal(nrow(obj@growth), 1L)
  obj2 <- update(obj, growth = data.frame(year = c(2030, 2050),
                                          growth = c(1.1, 1.3)))
  expect_equal(nrow(obj2@growth), 2L)
  expect_equal(obj2@growth$growth, c(1.1, 1.3))
})

# --------------------------------------------------------------------------- #
# End to end: the factor reaches pDemand and nothing else. These need a model.
# --------------------------------------------------------------------------- #

dg_models <- function() {
  mod <- .mapping_fixture_env()$tm_core()
  dem <- getObjects(mod, "demand")[[1]]
  yrs <- sort(unique(mod@config@horizon@intervals$mid))
  g <- data.frame(year = c(yrs[1], yrs[length(yrs)]), growth = c(1, 1.4))
  base <- as.data.frame(dem@demand)
  # the same base-shape rule the slot uses, and branching rather than `|` so an
  # all-NA year column never reaches min()
  base <- if (any(is.na(base$year))) {
    base[is.na(base$year), , drop = FALSE]
  } else {
    base[base$year == min(base$year, na.rm = TRUE), , drop = FALSE]
  }
  hand <- do.call(rbind, lapply(seq_len(nrow(g)), function(i) {
    b <- base
    b$year <- g$year[i]
    b$demand <- b$demand * g$growth[i]
    b
  }))
  list(
    growth = add(mod, update(dem, growth = g), overwrite = TRUE),
    hand = add(mod, update(dem, demand = hand[, c("region", "year",
                                                  "timeslice", "demand")]),
               overwrite = TRUE)
  )
}

dg_pdemand <- function(m, nm) {
  s <- suppressWarnings(interpolate_model(m, name = nm, verbose = FALSE))
  d <- as.data.frame(get_data_slot(s@modInp@parameters[["pDemand"]]))
  d <- d[order(d$region, d$year, d$timeslice),
         c("region", "year", "timeslice", "value")]
  rownames(d) <- NULL
  d
}

# @covers pDemand depth=S
test_that("a growth factor gives the same pDemand as declaring the product", {
  skip_if_no_fixtures()
  m <- dg_models()
  a <- dg_pdemand(m$growth, "DGGROWTH")
  b <- dg_pdemand(m$hand, "DGHAND")
  expect_equal(nrow(a), nrow(b))
  expect_equal(a$value, b$value)
  expect_equal(a, b)
})

test_that("no backend sees the factor: the written model is identical", {
  skip_if_no_fixtures()
  skip_if_no_solver()
  m <- dg_models()
  wr <- function(mod, nm) {
    s <- suppressWarnings(interpolate_model(mod, name = nm, verbose = FALSE))
    s <- write_model(s, solver = solver_options$glpk, verbose = FALSE)
    d <- file.path(s@path, "runs", list.files(file.path(s@path, "runs"))[1])
    f <- list.files(d, pattern = "[.](mod|dat)$", full.names = TRUE)
    vapply(sort(f), function(p) unname(tools::md5sum(p)), character(1),
           USE.NAMES = FALSE)
  }
  expect_identical(wr(m$growth, "DGWGROW"), wr(m$hand, "DGWHAND"))
})
