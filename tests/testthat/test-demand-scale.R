# =========================================================================== #
# demand@scale: a multiplier on @demand by year and region.
#
# The scale is a model parameter of its own, `pDemScale(dem, region, year)`,
# multiplied with `pDemand` in `eqDemInp`: the demand of a year is the table at
# that year times the scale of that year. A table naming no year folds to one copy.
#
# @covers pDemScale depth=X backends=glpk,julia,pyomo,mm
# =========================================================================== #

ds_demand <- function(...) {
  newDemand(
    "DEM", commodity = "ELC",
    demand = data.frame(region = c("R1", "R1", "R2"),
                        timeslice = c("WIN", "SUM", "WIN"),
                        demand = c(10, 8, 6)),
    ...
  )
}

# the rows of the table, as the object-level readers hand them over
ds_dat <- function(obj) {
  d <- as.data.frame(obj@demand)
  data.frame(region = d$region, timeslice = d$timeslice,
             value = as.numeric(d$demand), stringsAsFactors = FALSE)
}

ds_apply <- function(obj, regions = c("R1", "R2"), years = NULL) {
  as.data.frame(.demand_apply_scale(obj, ds_dat(obj), regions, years = years))
}

# --------------------------------------------------------------------------- #
# The object: slot, arguments, checks
# --------------------------------------------------------------------------- #

test_that("a demand carries a scale by year", {
  obj <- ds_demand(unit = "GWh",
                   scale = data.frame(year = c(2025, 2050), scale = c(1, 1.5)))
  expect_equal(obj@scale$scale, c(1, 1.5))
  expect_equal(obj@scale$year, c(2025L, 2050L))
  expect_equal(nrow(ds_demand(unit = "GWh")@scale), 0L)
})

test_that("the object-level readers multiply the scale in", {
  obj <- ds_demand(unit = "GWh",
                   scale = data.frame(year = c(2030, 2050), scale = c(1.1, 1.5)))
  out <- ds_apply(obj, years = c(2025L, 2030L, 2040L, 2050L))
  one <- function(y) out$value[out$year == y & out$region == "R1" &
                                 out$timeslice == "WIN"]
  expect_equal(one(2025), 11)    # held at the earliest year declared
  expect_equal(one(2030), 11)
  expect_equal(one(2040), 13)    # linear between 1.1 and 1.5
  expect_equal(one(2050), 15)
})

test_that("a single declared year carries across the horizon", {
  obj <- ds_demand(unit = "GWh", scale = data.frame(year = 2050, scale = 2))
  out <- ds_apply(obj, years = c(2025L, 2050L))
  expect_equal(sort(out$value[out$year == 2025]), c(12, 16, 20))
  expect_equal(sort(out$value[out$year == 2050]), c(12, 16, 20))
})

test_that("a key the slot says nothing about takes a scale of 1", {
  obj <- ds_demand(unit = "GWh",
                   scale = data.frame(region = "R1", year = 2050, scale = 3))
  out <- ds_apply(obj, years = c(2025L, 2050L))
  expect_equal(unique(out$value[out$region == "R2"]), 6)
  expect_setequal(out$value[out$region == "R1"], c(24, 30))
})

test_that("a scale with no year applies to the whole horizon", {
  obj <- ds_demand(unit = "GWh",
                   scale = data.frame(year = NA_integer_, scale = 1.5))
  out <- ds_apply(obj, years = c(2025L, 2050L))
  expect_setequal(unique(out$year), c(2025L, 2050L))
  expect_equal(sort(out$value[out$year == 2050]), c(9, 12, 15))
})

test_that("an empty slot changes nothing", {
  obj <- ds_demand(unit = "GWh")
  expect_equal(ds_apply(obj)$value, c(10, 8, 6))
})

test_that("a timeslice column in the slot is refused", {
  expect_error(
    ds_demand(unit = "GWh",
              scale = data.frame(year = 2050, timeslice = "WIN", scale = 2)),
    "timeslice"
  )
})

test_that("a table by year and a scale by year multiply", {
  obj <- newDemand("DEM", commodity = "ELC", unit = "GWh",
                   demand = data.frame(region = "R1", year = c(2025L, 2030L),
                                       timeslice = "WIN", demand = c(100, 120)),
                   scale = data.frame(year = c(2025, 2040), scale = c(1, 1.5)))
  d <- data.frame(region = "R1", year = c(2025L, 2030L), value = c(100, 120))
  out <- as.data.frame(.demand_apply_scale(obj, d, "R1",
                                           years = c(2025L, 2030L, 2040L)))
  at <- function(y) out$value[out$year == y]
  expect_equal(at(2025), 100)
  expect_equal(at(2030), 120 * (1 + 0.5 / 3))   # the scale is 1.1667 in 2030
  expect_equal(at(2040), 120 * 1.5)             # the table holds at 120
})

test_that("one year in the table is the shape of every year", {
  obj <- newDemand("DEM", commodity = "ELC", unit = "GWh",
                   demand = data.frame(region = "R1", year = 2025L,
                                       timeslice = "WIN", demand = 10),
                   scale = data.frame(year = c(2025, 2050), scale = c(1, 1.5)))
  d <- data.frame(region = "R1", year = 2025L, value = 10)
  out <- as.data.frame(.demand_apply_scale(obj, d, "R1",
                                           years = c(2025L, 2050L)))
  expect_equal(out$value[out$year == 2025], 10)
  expect_equal(out$value[out$year == 2050], 15)
})

test_that("the two sides of the unit cannot both claim a measure", {
  expect_error(
    ds_demand(unit = "GWh", scale_unit = "GWh",
              scale = data.frame(year = 2050, scale = 2)),
    "both")
})

test_that("either side alone carries the unit", {
  q <- ds_demand(unit = "GWh", scale = data.frame(year = 2050, scale = 2))
  expect_identical(as.character(q@units$comm[1]), "GWh")
  expect_true(is.na(q@units$scale[1]))
  s <- ds_demand(scale_unit = "GWh", scale = data.frame(year = 2050, scale = 2))
  expect_identical(as.character(s@units$scale[1]), "GWh")
  expect_true(is.na(s@units$comm[1]))
})

test_that("the slot survives a round trip through update()", {
  obj <- ds_demand(unit = "GWh", scale = data.frame(year = 2050, scale = 2))
  obj2 <- update(obj, scale = data.frame(year = c(2030, 2050),
                                         scale = c(1.1, 1.3)))
  expect_equal(obj2@scale$scale, c(1.1, 1.3))
})

test_that("`growth` and `growth_unit` are read as `scale`, with a warning", {
  expect_warning(
    old <- ds_demand(growth_unit = "GWh",
                     growth = data.frame(year = 2050, growth = 2)),
    "deprecated")
  expect_equal(old@scale$scale, 2)
  expect_identical(as.character(old@units$scale[1]), "GWh")
  expect_warning(
    upd <- update(ds_demand(unit = "GWh"),
                  growth = data.frame(year = 2050, growth = 3)),
    "deprecated")
  expect_equal(upd@scale$scale, 3)
})

test_that("a demand saved with `@growth` is read as one with `@scale`", {
  obj <- ds_demand(unit = "GWh")
  # the object as an earlier version stored it: no `scale` slot, the table
  # and its unit under the old names
  attr(obj, "scale") <- NULL
  attr(obj, "growth") <- data.frame(cluster = NA_character_,
                                    region = NA_character_, year = 2050L,
                                    growth = 2)
  u <- obj@units; u$scale <- NULL; u$growth <- NA_character_
  attr(obj, "units") <- u
  expect_equal(.demand_scale(obj)$scale, 2)
  up <- .upgrade_missing_slots(obj)
  expect_equal(up@scale$scale, 2)
  expect_null(attr(up, "growth"))
  expect_true("scale" %in% names(up@units))
  expect_false("growth" %in% names(up@units))
})

# --------------------------------------------------------------------------- #
# The model: pDemScale in eqDemInp
# --------------------------------------------------------------------------- #

ds_cal <- function() {
  newCalendar(timetable = make_timetable(
    struct = list(ANNUAL = "ANNUAL", SEASON = c("WIN", "SUM"))), name = "dscal")
}

# demand served by imports alone, so the objective follows the demand
ds_model <- function(dem, w = NULL, name = "ds",
                     years = c(2025L, 2030L, 2040L)) {
  objs <- list(newCommodity("ELC", timeframe = "SEASON"), dem,
               newImport("IMP", commodity = "ELC",
                         import = data.frame(price = 100)))
  if (!is.null(w)) objs <- c(objs, list(w))
  newModel(name, calendar = ds_cal(), region = "R1",
           horizon = suppressWarnings(newHorizon(
             intervals = data.frame(start = years, mid = years, end = years))),
           discount = 0,
           repo = do.call(newRepository, c(list("r"), objs)))
}

ds_shape <- function(...) {
  newDemand("DE", commodity = "ELC",
            demand = data.frame(timeslice = c("WIN", "SUM"), demand = c(4, 2)),
            ...)
}

ds_interp <- function(mod, ...) {
  suppressMessages(suppressWarnings(
    interpolate_model(mod, name = "ds_i", ondisk = FALSE, ...)))
}

ds_solve <- function(scen, engine = "glpk") {
  suppressMessages(suppressWarnings(solve_scenario(
    scen, solver = solver_options[[engine]], force = TRUE)))
}

ds_par <- function(scen, name) {
  as.data.frame(get_data_slot(scen@modInp@parameters[[name]]))
}

ds_dem <- function(s) {
  d <- getData(s, "vDemInp", merge = TRUE)
  d[order(d$year, d$timeslice), ]
}

test_that("the scale reaches the model as a parameter of its own", {
  dem <- ds_shape(unit = "GWh",
                  scale = data.frame(year = c(2025, 2040), scale = c(1, 1.6)))
  scen <- ds_interp(ds_model(dem))
  sc <- ds_par(scen, "pDemScale")
  at <- function(y) { v <- sc$value[sc$year == y]; if (length(v)) v else 1 }
  # a row at the default, 1, need not be stored
  expect_equal(c(at(2025), at(2030), at(2040)), c(1, 1.2, 1.6))
  # the demand table is not multiplied by the scale
  expect_setequal(ds_par(scen, "pDemand")$value, c(4, 2))
})

test_that("a demand with no scale writes none", {
  scen <- ds_interp(ds_model(ds_shape(unit = "GWh")))
  d <- get_data_slot(scen@modInp@parameters$pDemScale)
  expect_true(is.null(d) || nrow(d) == 0L)
})

test_that("demand of a year is the table times the scale of that year", {
  skip_if_no_solver()
  dem <- ds_shape(unit = "GWh",
                  scale = data.frame(year = c(2025, 2040), scale = c(1, 1.6)))
  d <- ds_dem(ds_solve(ds_interp(ds_model(dem))))
  val <- function(y, sl) d$value[d$year == y & d$timeslice == sl]
  expect_equal(val(2025, "WIN"), 4)
  expect_equal(val(2030, "WIN"), 4.8)
  expect_equal(val(2040, "WIN"), 6.4)
  expect_equal(val(2040, "SUM"), 3.2)
})

test_that("the model multiplies a table by year and a scale by year", {
  skip_if_no_solver()
  dem <- newDemand("DE", commodity = "ELC", unit = "GWh",
                   demand = data.frame(year = c(2025L, 2030L),
                                       timeslice = "WIN", demand = c(100, 120)),
                   scale = data.frame(year = c(2025, 2040), scale = c(1, 1.5)))
  d <- ds_dem(ds_solve(ds_interp(ds_model(dem, name = "dsyy"))))
  val <- function(y) d$value[d$year == y & d$timeslice == "WIN"]
  expect_equal(val(2025), 100)
  expect_equal(val(2030), 120 * (1 + 0.5 / 3))
  expect_equal(val(2040), 180)
})

test_that("a scale equals the product declared by year in the table", {
  skip_if_no_solver()
  by_scale <- ds_shape(unit = "GWh",
                       scale = data.frame(year = c(2025, 2030, 2040),
                                          scale = c(1, 1.1, 1.3)))
  by_hand <- newDemand(
    "DE", commodity = "ELC", unit = "GWh",
    demand = data.frame(year = rep(c(2025L, 2030L, 2040L), each = 2),
                        timeslice = rep(c("WIN", "SUM"), 3),
                        demand = c(4, 2) * rep(c(1, 1.1, 1.3), each = 2)))
  a <- ds_solve(ds_interp(ds_model(by_scale, name = "dsa")))
  b <- ds_solve(ds_interp(ds_model(by_hand, name = "dsb")))
  expect_equal(ds_dem(a)$value, ds_dem(b)$value)
  obj <- function(s) getData(s, "vObjective", merge = TRUE)$value[1]
  expect_equal(obj(a), obj(b), tolerance = 1e-8)
})

test_that("the unit on the table or on the scale gives the same demand", {
  skip_if_no_solver()
  mult <- newDemand("DE", commodity = "ELC", unit = "GWh",
                    demand = data.frame(demand = 55),
                    scale = data.frame(year = 2040, scale = 1.3))
  level <- newDemand("DE", commodity = "ELC", scale_unit = "GWh",
                     demand = data.frame(demand = 1),
                     scale = data.frame(year = 2040, scale = 71.5))
  a <- ds_dem(ds_solve(ds_interp(ds_model(mult, name = "dsu1"))))
  b <- ds_dem(ds_solve(ds_interp(ds_model(level, name = "dsu2"))))
  expect_equal(unique(a$value), 71.5)
  expect_equal(a$value, b$value)
})

test_that("the demand table does not grow with the scale", {
  plain <- ds_interp(ds_model(ds_shape(unit = "GWh")))
  scaled <- ds_interp(ds_model(ds_shape(
    unit = "GWh", scale = data.frame(year = c(2025, 2040), scale = c(1, 1.6)))))
  expect_equal(nrow(ds_par(scaled, "pDemand")), nrow(ds_par(plain, "pDemand")))
  # the table is the same in every year, so folding the year keeps one row
  # per timeslice for the three milestones
  folded <- ds_interp(ds_model(ds_shape(
    unit = "GWh", scale = data.frame(year = c(2025, 2040), scale = c(1, 1.6)))),
    fold = "year")
  expect_equal(nrow(ds_par(folded, "pDemand")), 2L)
})

test_that("level, scale and weather factor multiply", {
  skip_if_no_solver()
  load <- newWeather(
    name = "WLOAD", timeframe = "SEASON",
    weather = data.frame(wyear = rep(c(2019L, 2020L), each = 2), region = "R1",
                         timeslice = rep(c("WIN", "SUM"), 2),
                         wval = c(1, 1, 1.5, 0.5)))
  dem <- newDemand("DE", commodity = "ELC", unit = "GWh",
                   demand = data.frame(demand = 10),
                   scale = data.frame(year = c(2025, 2040), scale = c(1, 2)),
                   weather = data.frame(weather = "WLOAD", wdem = 1))
  s <- ds_solve(ds_interp(ds_model(dem, load, name = "ds3",
                                   years = c(2025L, 2040L)),
                          wyear = 2019:2020))
  d <- getData(s, "vDemInp", merge = TRUE)
  val <- function(y, wy, sl) d$value[d$year == y & d$wyear == wy &
                                       d$timeslice == sl]
  expect_equal(val(2025, "2019", "WIN"), 10)
  expect_equal(val(2025, "2020", "WIN"), 15)
  expect_equal(val(2040, "2020", "WIN"), 30)
  expect_equal(val(2040, "2020", "SUM"), 10)
  # the reader of the model's demand gives the same
  r <- .demand_by_wyear(s@modInp)
  expect_equal(r$value[r$year == "2040" & r$wyear == "2020" &
                         r$timeslice == "WIN"], 30)
})

test_that("the back-ends agree on a scaled demand", {
  skip_if_tier_below("cross")
  skip_if_no_solver()
  dem <- ds_shape(unit = "GWh",
                  scale = data.frame(year = c(2025, 2040), scale = c(1, 1.6)))
  scen <- ds_interp(ds_model(dem, name = "dsx"))
  engines <- c("glpk",
               if (backend_usable("julia")) "julia_highs",
               if (backend_usable("pyomo")) "pyomo_glpk",
               if (has_multimod()) "mm_highs")
  got <- vapply(engines, function(e) {
    r <- try(ds_solve(scen, e), silent = TRUE)
    if (inherits(r, "try-error")) NA_real_
    else getData(r, "vObjective", merge = TRUE)$value[1]
  }, numeric(1))
  expect_gt(length(engines), 1L)
  expect_false(anyNA(got))
  expect_equal(unname(got), rep(got[[1]], length(engines)), tolerance = 1e-6,
               info = toString(engines))
})
