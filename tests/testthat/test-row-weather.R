# =========================================================================== #
# Weather factors on import and export: `import@weather` / `export@weather`
# link a weather series, and a bound of the flow is multiplied by `wimp.*` /
# `wexp.*` times the series in each timeslice and weather year. `wprice`
# scales the price at interpolation.
#
# @covers pImpWeather pExpWeather depth=X backends=glpk,julia,pyomo,mm
# =========================================================================== #

rw_cal <- function() {
  newCalendar(timetable = make_timetable(
    struct = list(ANNUAL = "ANNUAL", SEASON = c("WIN", "SUM"))), name = "rwcal")
}

rw_wth <- function(win = 0.5, sum = 1, wyear = NA_integer_, ...) {
  newWeather(name = "WB", timeframe = "SEASON", weather = data.frame(
    wyear = rep(wyear, each = 2), region = "R1",
    timeslice = rep(c("WIN", "SUM"), length(wyear)), wval = c(rbind(win, sum))), ...)
}

rw_link <- function(...) data.frame(weather = "WB", ...)

rw_model <- function(..., name = "rw") {
  newModel(name, calendar = rw_cal(), region = "R1", discount = 0,
           horizon = suppressWarnings(newHorizon(
             intervals = data.frame(start = 2025L, mid = 2025L, end = 2025L))),
           repo = newRepository("r", newCommodity("ELC", timeframe = "SEASON"), ...))
}

# demand 10 per season; a cheap import with a bound and a dear one without
rw_import <- function(imp = data.frame(imp.up = 4, price = 1),
                      link = rw_link(wimp.up = 1), w = rw_wth(), ...) {
  rw_model(
    newDemand("DE", commodity = "ELC",
              demand = data.frame(timeslice = c("WIN", "SUM"), demand = 10)),
    newImport("BORDER", commodity = "ELC", import = imp, weather = link),
    newImport("BACKUP", commodity = "ELC", import = data.frame(price = 100)),
    w, ...)
}

# a free import and an export sold at a profit up to its bound
rw_export <- function(exp = data.frame(exp.up = 4, price = 5),
                      link = rw_link(wexp.up = 1), w = rw_wth(), ...) {
  rw_model(
    newImport("SRC", commodity = "ELC", import = data.frame(price = 1)),
    newExport("SALE", commodity = "ELC", export = exp, weather = link),
    w, ...)
}

rw_interp <- function(mod, ...) {
  suppressMessages(suppressWarnings(
    interpolate_model(mod, name = "rw_i", ondisk = FALSE, ...)))
}

rw_solve <- function(scen, engine = "glpk") {
  suppressMessages(suppressWarnings(solve_scenario(
    scen, solver = solver_options[[engine]], force = TRUE)))
}

rw_flow <- function(s, var, key, name, wyear = NULL) {
  d <- as.data.frame(getData(s, var, merge = TRUE, process = FALSE))
  d <- d[as.character(d[[key]]) == name, , drop = FALSE]
  if (!is.null(wyear)) d <- d[as.character(d$wyear) == wyear, , drop = FALSE]
  v <- d$value[match(c("WIN", "SUM"), as.character(d$timeslice))]
  v[is.na(v)] <- 0
  v
}

rw_par <- function(scen, name) {
  as.data.frame(get_data_slot(scen@modInp@parameters[[name]]))
}

# --------------------------------------------------------------------------- #

test_that("import and export carry a weather link", {
  i <- newImport("I", commodity = "ELC", import = data.frame(imp.up = 1),
                 weather = rw_link(wimp.up = 1))
  e <- newExport("E", commodity = "ELC", export = data.frame(exp.fx = 1),
                 weather = rw_link(wexp.fx = 0.5))
  expect_equal(i@weather$wimp.up, 1)
  expect_equal(e@weather$wexp.fx, 0.5)
  expect_equal(nrow(newImport("I", commodity = "ELC")@weather), 0L)
  expect_equal(nrow(newExport("E", commodity = "ELC")@weather), 0L)
})

test_that("the links reach the model as parameters and maps", {
  si <- rw_interp(rw_import())
  expect_equal(nrow(rw_par(si, "mImpWeatherUp")), 1L)
  expect_equal(NROW(rw_par(si, "mImpWeatherLo")), 0L)
  p <- rw_par(si, "pImpWeather")
  expect_equal(p$value[as.character(p$type) == "up"], 1)
  se <- rw_interp(rw_export(exp = data.frame(exp.fx = 2, price = 1),
                            link = rw_link(wexp.fx = 1)))
  expect_equal(nrow(rw_par(se, "mExpWeatherUp")), 1L)
  expect_equal(nrow(rw_par(se, "mExpWeatherLo")), 1L)
})

test_that("the upper bound follows the series", {
  skip_if_no_solver()
  s <- rw_solve(rw_interp(rw_import()))
  expect_equal(rw_flow(s, "vImportRow", "imp", "BORDER"), c(2, 4))
  s <- rw_solve(rw_interp(rw_export()))
  expect_equal(rw_flow(s, "vExportRow", "expp", "SALE"), c(2, 4))
})

test_that("the coefficient multiplies the series", {
  skip_if_no_solver()
  s <- rw_solve(rw_interp(rw_import(link = rw_link(wimp.up = 2))))
  expect_equal(rw_flow(s, "vImportRow", "imp", "BORDER"), c(4, 8))
})

test_that("lower and fixed bounds follow the series", {
  skip_if_no_solver()
  # dearer than the backup, so it runs at its floor
  s <- rw_solve(rw_interp(rw_import(data.frame(imp.lo = 4, price = 200),
                                    rw_link(wimp.lo = 1))))
  expect_equal(rw_flow(s, "vImportRow", "imp", "BORDER"), c(2, 4))
  s <- rw_solve(rw_interp(rw_import(data.frame(imp.fx = 4, price = 200),
                                    rw_link(wimp.fx = 1))))
  expect_equal(rw_flow(s, "vImportRow", "imp", "BORDER"), c(2, 4))
  # sold at a loss, so it runs at its floor
  s <- rw_solve(rw_interp(rw_export(data.frame(exp.lo = 4, price = 0),
                                    rw_link(wexp.lo = 1))))
  expect_equal(rw_flow(s, "vExportRow", "expp", "SALE"), c(2, 4))
  s <- rw_solve(rw_interp(rw_export(data.frame(exp.fx = 4, price = 0),
                                    rw_link(wexp.fx = 1))))
  expect_equal(rw_flow(s, "vExportRow", "expp", "SALE"), c(2, 4))
})

test_that("a fixed bound with a factor on one side only stays two rows", {
  skip_if_no_solver()
  # at most 4 x series, at least 1
  s <- rw_solve(rw_interp(rw_import(data.frame(imp.lo = 1, imp.up = 4, price = 200),
                                    rw_link(wimp.up = 1))))
  expect_equal(rw_flow(s, "vImportRow", "imp", "BORDER"), c(1, 1))
})

test_that("a factor of zero closes the border", {
  skip_if_no_solver()
  s <- rw_solve(rw_interp(rw_import(w = rw_wth(0, 1))))
  expect_equal(rw_flow(s, "vImportRow", "imp", "BORDER"), c(0, 4))
})

test_that("the bounds follow the weather year", {
  skip_if_no_solver()
  w <- rw_wth(c(0.5, 0.25), c(1, 0.75), wyear = 2019:2020)
  s <- rw_solve(rw_interp(rw_import(w = w), wyear = 2019:2020))
  expect_equal(rw_flow(s, "vImportRow", "imp", "BORDER", "2019"), c(2, 4))
  expect_equal(rw_flow(s, "vImportRow", "imp", "BORDER", "2020"), c(1, 3))
})

test_that("`wprice` scales the price", {
  s <- rw_interp(rw_import(link = rw_link(wprice = 1)))
  p <- rw_par(s, "pImportRowPrice")
  p <- p[as.character(p$imp) == "BORDER", ]
  expect_equal(p$value[match(c("WIN", "SUM"), as.character(p$timeslice))], c(0.5, 1))
  s <- rw_interp(rw_export(link = rw_link(wprice = 2)))
  p <- rw_par(s, "pExportRowPrice")
  p <- p[as.character(p$expp) == "SALE", ]
  expect_equal(p$value[match(c("WIN", "SUM"), as.character(p$timeslice))], c(5, 10))
})

test_that("a transform on the link is the transformed series", {
  w <- rw_wth(1, 2)
  w@misc$transform <- list(HALF = function(weather, ...) weather / 2)
  s <- rw_interp(rw_import(link = rw_link(transform = "HALF", wimp.up = 1), w = w))
  expect_identical(as.character(rw_par(s, "mImpWeatherUp")$weather), "WB_HALF")
})

test_that("each price step takes its own factor", {
  skip_if_no_solver()
  imp <- newImport("BORDER", commodity = "ELC",
                   cluster = data.frame(cluster = c("A", "B")),
                   import = data.frame(cluster = c("A", "B"), imp.up = c(4, 2), price = c(1, 2)),
                   weather = data.frame(cluster = "A", weather = "WB", wimp.up = 1))
  mod <- rw_model(newDemand("DE", commodity = "ELC",
                            demand = data.frame(timeslice = c("WIN", "SUM"), demand = 10)),
                  imp, newImport("BACKUP", commodity = "ELC", import = data.frame(price = 100)),
                  rw_wth())
  d <- as.data.frame(getData(rw_solve(rw_interp(mod)), "vImportRow", merge = TRUE, process = FALSE))
  d <- d[grepl("^BORDER", d$imp), ]
  v <- tapply(d$value, paste(sub(".*(.)$", "\\1", d$imp), d$timeslice), sum)
  expect_equal(as.numeric(v[c("A WIN", "A SUM", "B WIN", "B SUM")]), c(2, 4, 2, 2))
})

test_that("a factor with no bound under it is refused", {
  expect_warning(newImport("I", commodity = "ELC", weather = rw_link(wimp.up = 1)), "imp.up")
  expect_warning(newExport("E", commodity = "ELC", export = data.frame(exp.up = 1),
                           weather = rw_link(wexp.lo = 1)), "exp.lo")
  bad <- suppressWarnings(rw_import(data.frame(price = 1), rw_link(wimp.up = 1)))
  expect_error(rw_interp(bad), "wimp")
})

test_that("a series with no value at a slice is refused", {
  half <- newWeather(name = "WB", timeframe = "SEASON",
                     weather = data.frame(region = "R1", timeslice = "WIN", wval = 1))
  expect_error(rw_interp(rw_import(w = half)), "wimp.up")
  expect_error(rw_interp(rw_export(w = half)), "wexp.up")
})

test_that("an unknown weather is refused", {
  expect_error(rw_interp(rw_model(
    newImport("I", commodity = "ELC", import = data.frame(imp.up = 1),
              weather = rw_link(wimp.up = 1)))), "WB")
})

test_that("an object saved before the slot existed still builds", {
  mod <- rw_import(link = data.frame())
  for (r in names(mod@data)) for (n in names(mod@data[[r]]@data)) {
    if (class(mod@data[[r]]@data[[n]])[1] == "import") {
      attr(mod@data[[r]]@data[[n]], "weather") <- NULL
    }
  }
  expect_equal(NROW(rw_par(rw_interp(mod), "mImpWeatherUp")), 0L)
})

test_that("aggregating regions keeps the series and refuses a common limit", {
  skip_if_not_installed("geoscales")
  gs <- geoscales::geoscale_from_leaftable(
    data.frame(ZONE = c("Z1", "Z1"), region = c("R1", "R2")), geoframes = c("ZONE", "region"))
  build <- function(...) {
    newModel("rwa", calendar = rw_cal(), region = c("R1", "R2"), geoscale = gs, discount = 0,
             horizon = suppressWarnings(newHorizon(
               intervals = data.frame(start = 2025L, mid = 2025L, end = 2025L))),
             repo = newRepository(
               "r", newCommodity("ELC", timeframe = "SEASON"),
               newDemand("DE", commodity = "ELC", demand = data.frame(region = c("R1", "R2"), demand = 10)),
               newImport("BACKUP", commodity = "ELC", import = data.frame(price = 100)),
               newImport("BORDER", commodity = "ELC",
                         import = data.frame(region = c("R1", "R2"), imp.up = c(4, 2), price = 1),
                         weather = rw_link(wimp.up = 1), ...),
               newWeather(name = "WB", timeframe = "SEASON", weather = data.frame(
                 region = rep(c("R1", "R2"), each = 2), timeslice = c("WIN", "SUM"),
                 wval = c(0.5, 1, 0.5, 0.25)))))
  }
  agg <- function(m) suppressMessages(aggregate_model_regions(m, level = "ZONE"))
  expect_error(agg(build(reserve = 9)), "cumulative limit")
  skip_if_no_solver()
  d <- as.data.frame(getData(rw_solve(rw_interp(agg(build()))), "vImportRow", merge = TRUE, process = FALSE))
  d <- d[grepl("^BORDER", d$imp), ]
  expect_equal(sum(d$value[d$timeslice == "WIN"]), 3)
  expect_equal(sum(d$value[d$timeslice == "SUM"]), 4.5)
})

test_that("the figures show the link", {
  i <- newImport("I", commodity = "ELC", import = data.frame(imp.up = 1),
                 weather = rw_link(wimp.up = 1))
  e <- newExport("E", commodity = "ELC", export = data.frame(exp.up = 1),
                 weather = rw_link(wexp.up = 1))
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off())
  expect_no_error(draw(i))
  expect_no_error(draw(e))
})

test_that("the back-ends agree on weather factors on import and export", {
  skip_if_tier_below("cross")
  skip_if_no_solver()
  w <- rw_wth(c(0.5, 0.25), c(1, 0.75), wyear = 2019:2020)
  scen <- rw_interp(rw_import(
    imp = data.frame(imp.up = 4, price = 1), link = rw_link(wimp.up = 1), w = w,
    newImport("FIX", commodity = "ELC", import = data.frame(imp.fx = 2, price = 50),
              weather = rw_link(wimp.fx = 1)),
    newExport("SALE", commodity = "ELC", export = data.frame(exp.up = 3, price = 150),
              weather = rw_link(wexp.up = 1)),
    newExport("DUTY", commodity = "ELC", export = data.frame(exp.lo = 2, price = 0),
              weather = rw_link(wexp.lo = 1))), wyear = 2019:2020)
  engines <- c("glpk",
               if (backend_usable("julia")) "julia_highs",
               if (backend_usable("pyomo")) "pyomo_glpk",
               if (has_multimod()) "mm_highs")
  got <- vapply(engines, function(e) {
    r <- try(rw_solve(scen, e), silent = TRUE)
    if (inherits(r, "try-error")) NA_real_ else
      getData(r, "vObjective", merge = TRUE)$value[1]
  }, numeric(1))
  expect_gt(length(engines), 1L)
  expect_false(anyNA(got))
  expect_equal(unname(got), rep(got[[1]], length(engines)), tolerance = 1e-6,
               info = toString(engines))
})
