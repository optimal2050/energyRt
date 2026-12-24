# Object autoplots: points + interpolated lines (interpolate = TRUE default),
# optional defaults (show_defaults), and the NULL-filter fix that made every
# process autoplot claim "No year-indexed data".

skip_if_not_installed("ggplot2")

# A fill legend's title may sit on the scale rather than in `labs()`.
.ap_fill_name <- function(p) {
  nm <- p$labels$fill
  if (!is.null(nm)) return(as.character(nm))
  for (sc in p$scales$scales) {
    if ("fill" %in% sc$aesthetics && !is.null(sc$name) && !is.na(sc$name)) {
      return(as.character(sc$name))
    }
  }
  NA_character_
}

.ap_geoms <- function(p) vapply(p$layers, function(l) class(l$geom)[1],
                                character(1))

test_that("a year-less supply plots without the 'no data' message", {
  sup <- newSupply("SUP_COA", commodity = "COA",
                   supply = data.frame(region = "R1", cost = 2.5))
  expect_silent(p <- ggplot2::autoplot(sup))
  expect_s3_class(p, "ggplot")
  # constant series: dashed hline + the given point
  expect_true("GeomHline" %in% .ap_geoms(p))
  expect_true("GeomPoint" %in% .ap_geoms(p))
})

# A demand that names no year is the base-year idiom: the observed level and
# shape, with the milestone it lands on left to the horizon. The annual stack
# has no window of its own to draw it on, and `stats::aggregate()` drops NA groups,
# so both branches used to fail -- the area one by erroring.
test_that("a year-less demand declines the annual axis instead of erroring", {
  dem <- newDemand("DEM_BY", commodity = "ELC", unit = "GWh",
                   demand = data.frame(region = c("R1", "R2"),
                                       timeslice = "ANNUAL",
                                       demand = c(10, 20)))
  expect_output(p <- ggplot2::autoplot(dem, style = "area"), "names no year")
  expect_null(p)
})

test_that("`year =` gives a year-less demand its window, at a constant level", {
  dem <- newDemand("DEM_BY", commodity = "ELC", unit = "GWh",
                   demand = data.frame(region = c("R1", "R2"),
                                       timeslice = "ANNUAL",
                                       demand = c(10, 20)))
  p <- ggplot2::autoplot(dem, style = "area", year = 2020:2030)
  expect_s3_class(p, "ggplot")
  expect_identical(range(p$data$year), c(2020L, 2030L))
  # the level applies to every year, so each region is flat across the window
  expect_equal(sum(p$data$value), (10 + 20) * 11)
  # no year is given, so there are no given-value points to carry
  expect_equal(nrow(p$layers[[2]]$data), 0L)
})

test_that("year-keyed data gives points + interpolated lines, extrapolable", {
  sup <- newSupply("SUP_GAS", commodity = "GAS",
                   supply = data.frame(year = c(2020L, 2040L),
                                       cost = c(10, 20)))
  p <- ggplot2::autoplot(sup, year = 2020:2050)
  g <- .ap_geoms(p)
  expect_true("GeomLine" %in% g)
  expect_true("GeomPoint" %in% g)
  ld <- ggplot2::layer_data(p, which(g == "GeomLine")[1])
  expect_equal(range(ld$x), c(2020, 2050))          # grid, not observed range
  expect_equal(ld$y[ld$x == 2050], 20)              # constant extrapolation
  expect_equal(ld$y[ld$x == 2030], 15)              # linear inside
})

test_that("interpolate = FALSE draws the given data only", {
  sup <- newSupply("SUP_GAS", commodity = "GAS",
                   supply = data.frame(year = c(2020L, 2040L),
                                       cost = c(10, 20)))
  p <- ggplot2::autoplot(sup, interpolate = FALSE)
  expect_false("GeomLine" %in% .ap_geoms(p))
  expect_true("GeomPoint" %in% .ap_geoms(p))
})

test_that("show_defaults draws finite defaults, notes non-finite ones", {
  sup <- newSupply("SUP_COA", commodity = "COA",
                   supply = data.frame(region = "R1", cost = 2.5))
  p <- ggplot2::autoplot(sup, show_defaults = TRUE)
  g <- .ap_geoms(p)
  expect_gte(sum(g == "GeomHline"), 2L)   # constant cost + ava.lo default
  hl <- do.call(rbind, lapply(which(g == "GeomHline"), function(i)
    ggplot2::layer_data(p, i)))
  expect_true(0 %in% hl$yintercept)       # ava.lo default = 0 drawn
  expect_match(p$labels$caption, "ava.up = Inf")   # Inf not drawn, noted
})

test_that("supply style='bar' stacks availability by region", {
  sup <- newSupply("SUP_BAR", commodity = "COA", unit = "GWh",
                   supply = data.frame(region = rep(c("R1", "R2"), each = 2),
                                       year = rep(c(2025L, 2030L), 2),
                                       ava.up = c(10, 12, 20, 24),
                                       cost = c(2, 3, 4, 5)))
  p <- ggplot2::autoplot(sup, style = "bar")
  expect_s3_class(p, "ggplot")
  expect_true("GeomCol" %in% .ap_geoms(p))
  b <- ggplot2::ggplot_build(p)
  expect_equal(nrow(b$data[[1]]), 4L)             # 2 regions x 2 years
  pc <- ggplot2::autoplot(sup, style = "bar", type = "cost")
  expect_true("GeomStep" %in% .ap_geoms(pc))
})

test_that("supply style='bar' orders supply-curve steps by @cluster$order", {
  sup <- newSupply("SUP_CURVE", commodity = "GAS", unit = "GWh",
                   supply = data.frame(year = c(2025L, 2030L),
                                       ava.up = c(100, 120), cost = 2))
  cur <- asSupplyCurve(sup, range = c(1, 5), nsteps = 3)
  p <- ggplot2::autoplot(cur, style = "bar")
  expect_s3_class(p, "ggplot")
  expect_true(is.factor(p$data$cluster))
  expect_equal(levels(p$data$cluster),
               cur@cluster$cluster[order(cur@cluster$order)])
  # mass preserved: each year's stack sums to the original bound
  y25 <- sum(p$data$value[p$data$year == 2025])
  expect_equal(y25, 100)
})

test_that("supply style='regions' draws uncapped availability full-height", {
  sup <- newSupply("SUP_REG", commodity = "COA", unit = "GWh",
                   region = c("R1", "R2"),
                   supply = data.frame(region = c("R1", "R2"), year = 2025L,
                                       ava.up = c(50, NA), cost = c(2, 3)))
  p <- ggplot2::autoplot(sup, style = "regions")
  expect_s3_class(p, "ggplot")
  expect_match(p$labels$caption, "unlimited availability")
  expect_true("GeomText" %in% .ap_geoms(p))       # the "uncapped" label
  d <- p$data
  ava <- d[grepl("^ava", as.character(d$measure)), , drop = FALSE]
  # the uncapped region's bar is drawn at the finite panel maximum
  expect_equal(ava$value[ava$uncapped], max(ava$value[!ava$uncapped]))
  expect_no_error(ggplot2::ggplot_build(p))
})

test_that(".facet_cap cuts the panels into pages of 12 and captions them", {
  d <- data.frame(region = rep(paste0("R", 1:20), each = 2), v = 1)
  dc <- energyRt:::.facet_cap(d, "region")
  expect_equal(attr(dc, "n_panels"), 12L)
  expect_equal(attr(dc, "n_total"), 20L)
  expect_equal(unique(dc$region), paste0("R", 1:12))   # first appearance
  p <- energyRt:::.facet_caption(ggplot2::ggplot(dc), dc)
  expect_match(p$labels$caption, "panels 1-12 of 20, page 1 of 2")
  expect_equal(attr(p, "n_pages"), 2L)
  d2 <- energyRt:::.facet_cap(d, "region", page = 2)
  expect_equal(unique(d2$region), paste0("R", 13:20))
  expect_match(energyRt:::.facet_caption(ggplot2::ggplot(d2), d2)$labels$caption,
               "panels 13-20 of 20, page 2 of 2")
  expect_error(energyRt:::.facet_cap(d, "region", page = 3), "from 1 to 2")
  # untouched below the cap: no attributes-driven caption
  d5 <- energyRt:::.facet_cap(d[d$region %in% paste0("R", 1:5), ], "region")
  expect_null(energyRt:::.facet_caption(ggplot2::ggplot(d5), d5)$labels$caption)
})

test_that(".facet_scales frees the y scales when the panels differ widely", {
  d <- data.frame(region = rep(c("A", "B"), each = 4),
                  year = rep(c(2030, 2040), 4),
                  value = c(1, 1, 2, 2, 30, 30, 40, 40))
  fs <- energyRt:::.facet_scales
  expect_identical(fs(d, "region", x = "year"), "free_y")
  expect_identical(fs(d, "region", x = "year", scales = "fixed"), "fixed")
  d$value[5:8] <- c(3, 3, 4, 4)
  expect_identical(fs(d, "region", x = "year"), "fixed")
  expect_identical(fs(d, "region", x = "year", scales = "free_y"), "free_y")
  expect_identical(fs(d, "none"), "fixed")
})

test_that("a 20-region weather heatmap builds with 12 panels", {
  # The structured layout is read from the calendar, so one is passed and the
  # timeslices are real d365_h24 labels. Without a calendar the timeslices are
  # drawn in order and there is nothing to facet -- see the test below.
  w <- newWeather("WBIG", unit = "1",
    weather = data.frame(region = rep(paste0("R", 1:20), each = 2),
                         timeslice = rep(c("d001_h01", "d001_h02"), 20),
                         wval = stats::runif(40)))
  p <- ggplot2::autoplot(w, calendar = en_calendars$d365_h24)
  b <- ggplot2::ggplot_build(p)
  expect_equal(length(unique(b$layout$layout$PANEL)), 12L)
  expect_match(p$labels$caption, "panels 1-12 of 20")
})

test_that("without a calendar the layout degrades instead of guessing", {
  # The timeslice names are never parsed, so labels no calendar defines get the
  # plain in-order axis and say so. The old code read "s1_h01" as hour 1 and
  # silently discarded the "s1".
  w <- newWeather("WODD", unit = "1",
    weather = data.frame(region = rep(paste0("R", 1:2), each = 2),
                         timeslice = rep(c("s1_h01", "s1_h02"), 2),
                         wval = stats::runif(4)))
  expect_output(ggplot2::autoplot(w), "pass `calendar =`")
})

test_that("report_fig_height follows the facet rows", {
  d <- data.frame(g = rep(paste0("g", 1:8), each = 2), x = 1:16, y = 1)
  p1 <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  expect_equal(report_fig_height(p1, base = 3), 3)
  p8 <- p1 + ggplot2::facet_wrap(~g, ncol = 4)          # 2 rows
  expect_equal(report_fig_height(p8, base = 3, per_row = 1.5), 4.5)
  expect_equal(report_fig_height(p8, base = 3, per_row = 1.5, max = 4), 4)
  expect_equal(report_fig_height(NULL, base = 3), 3)
})

test_that("demand style='heatmap' draws region rows on the calendar", {
  dem <- newDemand("DEM_HM", desc = "Heatmap demand", commodity = "ELC",
    unit = "GWh",
    demand = data.frame(region = rep(c("R1", "R2"), each = 3),
                        timeslice = rep(c("s1_h01", "s1_h02", "s1_h03"), 2),
                        demand = c(1, 2, 3, 4, 5, 6)))
  p <- ggplot2::autoplot(dem, style = "heatmap")
  expect_true("GeomTile" %in% .ap_geoms(p))
  expect_setequal(unique(as.character(p$data$region)), c("R1", "R2"))
  # the subtitle carries `@desc`, never a reading of the chart
  expect_match(p$labels$subtitle, "Heatmap demand")
  expect_match(.ap_fill_name(p), "GWh")
})

test_that("weather family heatmap keeps the best and last clusters", {
  ws <- lapply(1:15, function(i) newWeather(
    paste0("WWIN_c", i), unit = "1",
    weather = data.frame(region = "R1",
                         timeslice = c("s1_h01", "s1_h02"),
                         wval = c(i / 20, i / 10))))
  expect_equal(energyRt:::.weather_type_key("WWIN_c7"), "WWIN")
  expect_equal(energyRt:::.weather_type_key("WSOL"), "WSOL")
  p <- energyRt:::.weather_group_heatmap(ws, title = "WWIN")
  fl <- levels(p$data$fct)
  expect_length(fl, 12L)
  expect_true(all(paste0("WWIN_c", 10:15) %in% fl))   # 6 highest means
  expect_true(all(paste0("WWIN_c", 1:6) %in% fl))     # 6 lowest
  expect_match(p$labels$subtitle, "15 factors")
})

test_that(".weather_cf_df averages per weather and region", {
  w <- newWeather("WX", unit = "1",
    weather = data.frame(region = c("R1", "R1", "R2"),
                         timeslice = c("a", "b", "a"),
                         wval = c(0.2, 0.4, 0.6)))
  cf <- energyRt:::.weather_cf_df(list(w))
  expect_equal(cf$mean[cf$region == "R1"], 0.3)
  expect_equal(cf$min[cf$region == "R1"], 0.2)
  expect_equal(cf$max[cf$region == "R2"], 0.6)
})

test_that("the other process classes plot without messages", {
  tech <- newTechnology("TT", output = list(comm = "ELC"),
    invcost = data.frame(year = c(2020L, 2030L), invcost = c(1000, 800)),
    fixom = data.frame(fixom = 20),
    vintage = data.frame(olife = 20L), cap2act = 1)
  expect_silent(pt <- ggplot2::autoplot(tech))
  expect_s3_class(pt, "ggplot")
  imp <- newImport("IMP_GAS", commodity = "GAS",
                   imp = data.frame(year = 2025L, imp.up = 100))
  expect_silent(pi <- ggplot2::autoplot(imp))
  expect_s3_class(pi, "ggplot")
})

test_that("the parameter registry is populated and aliased", {
  mp <- energyRt:::.param_interp_map()
  expect_gt(length(mp), 50L)
  cost <- mp[[paste("supply", "supply", "cost", sep = "\r")]]
  expect_identical(cost$param, "pSupCost")
  expect_identical(cost$rule, "back.inter.forth")
  expect_identical(cost$defVal, 0)
  ava <- mp[[paste("supply", "supply", "ava.up", sep = "\r")]]
  expect_identical(ava$param, "pSupAva")
  expect_identical(ava$defVal, Inf)
  # technology slots are mapped under their real names
  expect_false(is.null(mp[[paste("technology", "invcost", "invcost",
                                 sep = "\r")]]))
  cols <- energyRt:::.slot_param_cols("supply", "supply")
  expect_true(all(c("cost", "ava.lo", "ava.up") %in% names(cols)))
})

test_that("interpolation expands only GIVEN columns, never defaults", {
  sup <- newSupply("SUP_GAS", commodity = "GAS",
                   supply = data.frame(year = c(2020L, 2040L),
                                       cost = c(10, 20)))
  gd <- getData(sup, interpolate = TRUE, years = 2020:2040)
  d <- as.data.frame(gd[[1]])
  expect_true("cost" %in% names(d))
  # ava.* were not given: they must not materialise at their defaults
  for (cc in intersect(c("ava.lo", "ava.up", "ava.fx"), names(d)))
    expect_true(all(is.na(d[[cc]])))
})

test_that("NULL filters are ignored; real filters still work", {
  sup <- newSupply("SUP_GAS", commodity = "GAS",
                   supply = data.frame(year = c(2020L, 2040L),
                                       cost = c(10, 20)))
  d0 <- as.data.frame(getData(sup, year = NULL)[[1]])
  expect_equal(nrow(d0), 2L)                        # NULL = no filter
  d1 <- as.data.frame(getData(sup, year = 2020)[[1]])
  expect_equal(nrow(d1), 1L)                        # explicit filter kept
})

test_that("lever and demand plots honour interpolate", {
  tax <- newTax("CTAX", comm = "CO2",
                tax = data.frame(year = c(2025L, 2040L), bal = c(10, 50)))
  p1 <- ggplot2::autoplot(tax)
  expect_true("GeomLine" %in% .ap_geoms(p1))
  p2 <- ggplot2::autoplot(tax, interpolate = FALSE)
  expect_false("GeomLine" %in% .ap_geoms(p2))
  dem <- newDemand("DEM", commodity = "ELC",
                   demand = data.frame(year = c(2020L, 2030L),
                                       demand = c(1, 2)))
  expect_s3_class(ggplot2::autoplot(dem), "ggplot")
  expect_s3_class(ggplot2::autoplot(dem, interpolate = FALSE), "ggplot")
})

# ── unit labels on the process autoplots ──────────────────────────────────────
# These are the package's first assertions on a plot label. The facet strip
# carries the unit because each facet holds one parameter family
# (ava.lo/up/fx share a dimension) while the y scale is free.

.facet_labs <- function(p) {
  keys <- unique(as.character(ggplot2::ggplot_build(p)$layout$layout$base))
  as.character(unlist(p$facet$params$labeller(data.frame(base = keys))))
}

.units_supply <- function() {
  newSupply("SUP_COA", commodity = "COA", unit = "GWh",
            reserve = data.frame(region = "R1", res.up = 1e5),
            supply = data.frame(region = "R1", year = c(2020L, 2060L),
                                ava.up = c(1000, 2000), cost = c(50, 60)))
}

test_that("supply autoplot labels facets with the commodity unit", {
  skip_if_not_installed("ggplot2")
  labs <- .facet_labs(ggplot2::autoplot(.units_supply()))
  expect_true(any(grepl("ava [GWh/year]", labs, fixed = TRUE)))
  # the currency is unknown on a supply, so it stays a placeholder token
  expect_true(any(grepl("cost [{currency}/GWh]", labs, fixed = TRUE)))
})

test_that("`units =` resolves the tokens the object cannot know", {
  skip_if_not_installed("ggplot2")
  labs <- .facet_labs(
    ggplot2::autoplot(.units_supply(), units = c(costs = "cr.INR")))
  expect_true(any(grepl("cost [cr.INR/GWh]", labs, fixed = TRUE)))
  expect_true(any(grepl("ava [GWh/year]", labs, fixed = TRUE)))
})

test_that("technology autoplot resolves units from @units", {
  skip_if_not_installed("ggplot2")
  tec <- newTechnology(
    "EGAS", input = data.frame(comm = "GAS", unit = "GWh"),
    output = data.frame(comm = "ELC", unit = "GWh"),
    units = data.frame(capacity = "GW", activity = "GWh", costs = "MUSD"),
    invcost = data.frame(year = c(2020L, 2050L), invcost = c(800, 700)),
    fixom = data.frame(fixom = 20), varom = data.frame(varom = 2),
    capacity = data.frame(year = 2020L, stock = 1))
  labs <- .facet_labs(ggplot2::autoplot(tec))
  expect_true(any(grepl("invcost [MUSD/GW]", labs, fixed = TRUE)))
  expect_true(any(grepl("varom [MUSD/GWh]", labs, fixed = TRUE)))
  expect_true(any(grepl("stock [GW]", labs, fixed = TRUE)))
})

test_that("getUnits() covers the flow classes", {
  u <- getUnits(.units_supply())
  expect_s3_class(u, "energyRtUnits")
  expect_setequal(u$parameter, c("res.up", "ava.up", "cost"))
  expect_equal(u$unit[u$parameter == "ava.up"], "GWh/year")
  expect_equal(u$unit[u$parameter == "cost"], "{currency}/GWh")
  u2 <- getUnits(.units_supply(), units = c(costs = "cr.INR"))
  expect_equal(u2$unit[u2$parameter == "cost"], "cr.INR/GWh")
})


# `units` names a base unit per commodity for the axis label. A bare value is
# the `param =` mistake, and it used to be accepted and dropped -- the chart
# then answered a different question in silence.
.ua_supply <- function() {
  newSupply("SUP_COA", commodity = "COA", unit = "PJ",
            supply = data.frame(region = c("R1", "R2"), cost = c(2.5, 3.5),
                                ava.up = c(10, 20)))
}

test_that("a bare `units` value is refused, naming `param =`", {
  expect_error(ggplot2::autoplot(.ua_supply(), units = "cost"), "use `param =`")
  expect_s3_class(
    ggplot2::autoplot(.ua_supply(), units = list(COA = "PJ")), "ggplot")
})

test_that("a style that cannot label from `units` says so", {
  expect_warning(ggplot2::autoplot(.ua_supply(), style = "bar",
                                   units = list(COA = "PJ")),
                 "no effect on style")
  expect_silent(p <- ggplot2::autoplot(.ua_supply(), style = "bar"))
  expect_s3_class(p, "ggplot")
})

# Base year and history in autoplot(horizon) ----------------------------------
# The three states the plot has to distinguish are energyRt's own: milestones
# before the base year enter no LP, the base year is solved alone, the rest is
# optimised. A horizon with no base year must be untouched.

.hz_unmarked <- function() {
  newHorizon(period = 2020:2050, intervals = c(5, 5, 5))
}

.hz_with_history <- function() {
  # no shipped horizon has history: the base year is the FIRST milestone in
  # topia's, so `mid < base_year` is empty there
  newHorizon(intervals = data.frame(
    start = c(2015, 2016, 2021, 2026, 2036, 2046),
    mid   = c(2015, 2020, 2025, 2030, 2040, 2050),
    end   = c(2015, 2020, 2025, 2035, 2045, 2055)),
    base_year = 2025L)
}

test_that("an unmarked horizon is drawn without the given-year highlight", {
  skip_if_not_installed("ggplot2")
  p <- ggplot2::autoplot(.hz_unmarked())
  expect_s3_class(p, "ggplot")
  expect_false("GeomSegment" %in% .ap_geoms(p))
  expect_null(p$labels$caption)
})

test_that("a marked horizon washes the base year and rules its last year", {
  skip_if_not_installed("ggplot2")
  hz <- newHorizon(period = 2025:2055, intervals = c(1, 10, 10, 10),
                   base_year = 2025L)
  p <- ggplot2::autoplot(hz)
  g <- .ap_geoms(p)
  expect_true("GeomRect" %in% g)
  expect_true("GeomSegment" %in% g)
  expect_match(p$labels$caption, "given, not optimised", fixed = TRUE)
  # this horizon's base year IS its first milestone, so there is no history
  expect_false(grepl("historical", p$labels$caption, fixed = TRUE))
})

test_that("milestones before the base year are named as historical", {
  skip_if_not_installed("ggplot2")
  p <- ggplot2::autoplot(.hz_with_history())
  expect_match(p$labels$caption, "historical", fixed = TRUE)
  expect_match(p$labels$caption, "given, not optimised", fixed = TRUE)
  # one wash for history, one for the base year, plus the interval bars
  n_rect <- sum(.ap_geoms(p) == "GeomRect")
  expect_gte(n_rect, 3L)
})

test_that("the highlight follows hjust", {
  skip_if_not_installed("ggplot2")
  hz <- .hz_with_history()
  p0 <- ggplot2::autoplot(hz, hjust = 1)
  p1 <- ggplot2::autoplot(hz, hjust = 0)
  seg <- function(p) {
    i <- which(.ap_geoms(p) == "GeomSegment")[1]
    p$layers[[i]]$data$x[1]
  }
  expect_false(isTRUE(all.equal(seg(p0), seg(p1))))
})

# Per-year calendars in autoplot(horizon) -------------------------------------
# `intervals$calendar` is a character column of NAMES, so the figure needs
# nothing but the horizon: no config, no calendar objects.

.hz_with_calendars <- function() {
  newHorizon(intervals = data.frame(
    start    = c(2030, 2031, 2035),
    mid      = c(2030, 2032, 2037),
    end      = c(2030, 2034, 2039),
    calendar = c(NA, "d365_h24_1dpm", NA)))
}

test_that("a milestone's own calendar is labelled in its interval", {
  skip_if_not_installed("ggplot2")
  p <- ggplot2::autoplot(.hz_with_calendars())
  expect_true("GeomLabel" %in% .ap_geoms(p))
  i <- which(.ap_geoms(p) == "GeomLabel")[1]
  # only the year that names one is labelled
  expect_equal(p$layers[[i]]$data$lab, "d365_h24_1dpm")
  expect_match(p$labels$caption, "calendar that milestone is solved on",
               fixed = TRUE)
})

test_that("a horizon that names no calendar gets no label and no caption", {
  skip_if_not_installed("ggplot2")
  p <- ggplot2::autoplot(.hz_unmarked())
  expect_false("GeomLabel" %in% .ap_geoms(p))
  expect_null(p$labels$caption)
})

test_that("a single-interval horizon shows both of its boundaries", {
  skip_if_not_installed("ggplot2")
  # the leading tick is the panel edge: unshifted it collapsed onto `mid`,
  # leaving one tick at the right edge and no way to see the width
  p <- ggplot2::autoplot(en_horizons$Y2050)
  expect_equal(sort(p$scales$get_scales("x")$breaks), c(2049, 2050))
})

test_that("the year legend breaks on whole years", {
  expect_equal(.horizon_year_breaks(c(2025, 2035)) %% 1, rep(0, length(
    .horizon_year_breaks(c(2025, 2035)))))
  expect_true(all(.horizon_year_breaks(c(2030, 2032)) ==
                    as.integer(.horizon_year_breaks(c(2030, 2032)))))
})

test_that("a report figure of several pages is emitted page by page", {
  d <- data.frame(region = rep(paste0("R", 1:20), each = 2),
                  x = rep(1:2, 20), v = 1)
  draw <- function(page) {
    dc <- energyRt:::.facet_cap(d, "region", page = page)
    energyRt:::.facet_caption(
      ggplot2::ggplot(dc, ggplot2::aes(x, v)) + ggplot2::geom_col() +
        ggplot2::facet_wrap(~region), dc)
  }
  pg <- energyRt:::.report_pages(draw)
  expect_s3_class(pg, "report_pages")
  expect_length(pg, 2L)
  expect_match(pg[[2]]$labels$caption, "panels 13-20 of 20, page 2 of 2")
  one <- energyRt:::.report_pages(function(page) ggplot2::ggplot())
  expect_s3_class(one, "ggplot")
  expect_null(energyRt:::.report_pages(function(page) NULL))
  out <- utils::capture.output(report_fig(pg, 6, caption = "Mix", output = "html"))
  expect_equal(sum(grepl("Mix \\(1 of 2\\)", out)), 1L)
  expect_equal(sum(grepl("Mix \\(2 of 2\\)", out)), 1L)
})

test_that("`param =` picks the parameters of the year chart", {
  drawn <- function(p) sort(unique(as.character(p$layers[[length(p$layers)]]$data$param)))
  yr <- c(2025, 2030)
  st <- newStorage("S", commodity = "ELC",
                   capacity = data.frame(year = yr, out.cap.up = c(5, 9), out.stock = c(1, 0)),
                   invcost = data.frame(year = yr, out.invcost = c(10, 8)))
  expect_equal(drawn(autoplot(st)), c("out.cap.up", "out.invcost", "out.stock"))
  expect_equal(drawn(autoplot(st, param = "out.invcost")), "out.invcost")
  expect_equal(drawn(autoplot(st, param = "out.cap")), "out.cap.up")
  expect_error(autoplot(st, param = "nope"), "Available: ")
  sup <- newSupply("U", commodity = "GAS",
                   supply = data.frame(year = yr, ava.up = c(1, 2), cost = c(3, 4)))
  expect_equal(drawn(autoplot(sup, param = "cost")), "cost")
  imp <- newImport("I", commodity = "GAS",
                   import = data.frame(year = yr, imp.up = c(1, 2), price = c(3, 4)))
  expect_equal(drawn(autoplot(imp, param = "price")), "price")
})
