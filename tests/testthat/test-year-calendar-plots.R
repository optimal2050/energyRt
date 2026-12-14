# Milestone years on calendars of their own, as figures: the year-by-slice
# grid, the dispatch day per distinct calendar, and the report sections that
# carry them. The fixture has four days of six hours; one milestone keeps
# days 1-2, another days 3-4, the rest run on the full calendar.

.ycp_cal <- function() {
  newCalendar(timetable = make_timetable(struct = list(
    ANNUAL = "ANNUAL", DAY = sprintf("d%d", 1:4),
    HOURTYPE = sprintf("h%02d", 0:5))), name = "d4h6")
}

.ycp_days <- function(cal, days, name) {
  sample_calendar(cal, grep(paste0("^(", paste(days, collapse = "|"), ")"),
                            cal@timeslice_share$timeslice, value = TRUE),
                  name = name)
}

# `sampled`: list(<milestone index> = <days>)
.ycp_model <- function(name = "ycp", sampled = list(`2` = c("d1", "d2"),
                                                    `3` = c("d3", "d4"))) {
  cal <- .ycp_cal()
  mod <- newModel(name, region = "R1", discount = 0.05, calendar = cal,
    horizon = newHorizon(period = 2025:2039, intervals = c(5, 5, 5)),
    repo = newRepository("ycprepo",
      newCommodity("ELC", timeframe = "HOURTYPE"),
      newCommodity("GAS", timeframe = "ANNUAL"),
      newSupply("SUP", commodity = "GAS",
                supply = data.frame(region = "R1", cost = 15)),
      newTechnology("GEN", input = list(comm = "GAS"),
                    output = list(comm = "ELC"),
                    ceff = data.frame(comm = "GAS", cinp2use = 1),
                    invcost = list(invcost = 900), olife = list(olife = 30),
                    cap2act = 1),
      newDemand("DEM", commodity = "ELC",
                demand = data.frame(region = "R1",
                                    year = c(2027L, 2032L, 2037L),
                                    demand = c(40, 60, 80)))))
  yrs <- as.integer(mod@config@horizon@intervals$mid)
  for (i in names(sampled)) {
    mod <- setCalendar(mod, .ycp_days(cal, sampled[[i]],
                                      paste0("d4h6_", i)),
                       years = yrs[as.integer(i)])
  }
  mod
}

.ycp_solve <- function(mod, name) {
  suppressMessages(suppressWarnings(solve_model(
    mod, name = name, solver = solver_options$glpk, ondisk = FALSE,
    verbose = FALSE)))
}

.ycp_pandoc <- function() {
  skip_if_not_installed("rmarkdown")
  skip_if_not(rmarkdown::pandoc_available(), "pandoc not available")
}

test_that("the grid has a row per milestone and a gap where a year has none", {
  mod <- .ycp_model()
  p <- gg_year_calendars(mod)
  expect_s3_class(p, "ggplot")
  d <- p$data
  yrs <- as.character(as.integer(mod@config@horizon@intervals$mid))
  expect_setequal(unique(d$year), yrs)
  expect_equal(nrow(d), length(yrs) * 24L)
  # solved exactly where the year's calendar has the timeslice
  own <- .year_slice_df(mod)
  key <- paste(own$year, own$timeslice)
  expect_identical(d$solved, paste(d$year, d$timeslice) %in% key)
  expect_true(all(is.na(d$weight[!d$solved])))
  # a sampled half stands for the whole year
  expect_equal(unique(d$weight[d$year == yrs[2] & d$solved]), 2)
  expect_equal(unique(d$weight[d$year == yrs[1]]), 1)
  expect_s3_class(gg_year_calendars(mod, fill = "none"), "ggplot")
})

test_that("the grid is NULL when no milestone has a calendar of its own", {
  expect_null(gg_year_calendars(.ycp_model("ycn", sampled = list())))
})

test_that("a sampled year alone rolls up with its own weights", {
  skip_if_no_solver()
  s <- .ycp_solve(.ycp_model("ycr"), "ycr")
  ann <- function(...) {
    v <- as.data.frame(getData(s, "vTechAct", timeframe = "ANNUAL",
                               merge = TRUE, digits = 8, ...))
    stats::aggregate(value ~ year, v, sum)
  }
  all_years <- ann()
  for (y in all_years$year) {
    one <- ann(year = y)
    expect_equal(one$value, all_years$value[all_years$year == y],
                 tolerance = 1e-8, info = as.character(y))
  }
})

test_that("dispatch takes one year per distinct calendar and a day it has", {
  skip_if_no_solver()
  s <- .ycp_solve(.ycp_model("ycd"), "ycd")
  pn <- .dispatch_panels(s)
  expect_equal(nrow(pn), 3L)                      # full, days 1-2, days 3-4
  expect_setequal(pn$calendar, c("d4h6", "d4h6_2", "d4h6_3"))
  # no day is common to all three, so each calendar shows its own first
  for (i in seq_len(nrow(pn))) {
    own <- .year_slice_df(s)
    expect_true(any(startsWith(own$timeslice[own$year == pn$year[i]],
                               paste0(pn$day[i], "_"))))
  }
  p <- .plot_dispatch_panels(s)
  expect_s3_class(p, "ggplot")
  expect_setequal(as.character(unique(p$data$panel)), pn$panel)
})

test_that("a day every calendar has is the one shown", {
  skip_if_no_solver()
  s <- .ycp_solve(.ycp_model("ycc", sampled = list(`2` = c("d2", "d3"))),
                  "ycc")
  pn <- .dispatch_panels(s)
  expect_equal(nrow(pn), 2L)
  expect_identical(unique(pn$day), "d2")
})

test_that("autoplot() over several years draws one panel per year", {
  skip_if_no_solver()
  s <- .ycp_solve(.ycp_model("ycf", sampled = list(`2` = c("d1", "d2"))),
                  "ycf")
  yrs <- sort(unique(getData(s, "vTechOut", merge = TRUE)$year))[1:2]
  p <- ggplot2::autoplot(s, "generation", timeslice = "^d1_h", year = yrs)
  expect_setequal(unique(p$data$panel), as.character(yrs))
  # each year's column is its own output, not the sum over the years
  one <- ggplot2::autoplot(s, "generation", timeslice = "^d1_h",
                           year = yrs[2])
  expect_equal(sum(p$data$value[p$data$panel == as.character(yrs[2])]),
               sum(one$data$value), tolerance = 1e-8)
  expect_false("panel" %in% names(one$data))
})

test_that("the full reports carry the grid and the per-calendar dispatch", {
  .ycp_pandoc()
  skip_if_no_solver()
  mod <- .ycp_model("ycrep")
  s <- .ycp_solve(mod, "ycrep")
  html <- function(x, ...) {
    f <- suppressMessages(suppressWarnings(report(
      x, format = "html", file = tempfile("ycp_"), open = FALSE, ...)))
    gsub("\\s+", " ", paste(readLines(f, warn = FALSE), collapse = "\n"))
  }
  h <- html(s, template = "full")
  expect_match(h, "Timeslices solved in each milestone year")
  expect_match(h, "one milestone year per distinct calendar")
  expect_match(html(mod, template = "full"),
               "Timeslices solved in each milestone year")
})

test_that("the default report keeps its dispatch day on a sampled last year", {
  .ycp_pandoc()
  skip_if_no_solver()
  # the last milestone keeps days 3-4 only; the first day of the model
  # calendar is not one of them
  s <- .ycp_solve(.ycp_model("yclast", sampled = list(`4` = c("d3", "d4"))),
                  "yclast")
  f <- suppressMessages(suppressWarnings(report(
    s, format = "html", file = tempfile("ycl_"), open = FALSE)))
  h <- gsub("\\s+", " ", paste(readLines(f, warn = FALSE), collapse = "\n"))
  expect_match(h, "Dispatch profile over the calendar sample")
})

test_that("the day and the step of a timeslice come from the calendar", {
  # numbered labels give their number
  sp <- .slice_parts(.ycp_cal())
  expect_equal(nrow(sp), 24L)
  expect_identical(sp$parent[1:7], c(rep("d1", 6), "d2"))
  expect_identical(sp$step[1:7], c(0:5, 0L))
  # labels that are not `_hNN` work the same way
  u <- .slice_parts(topia$modules$unit$calendars[["unit_s4h4"]])
  expect_identical(u$parent[1:5], c(rep("S1", 4), "S2"))
  expect_identical(u$step[1:5], c(1:4, 1L))
  # three levels: the day is the member just above the finest
  m <- .slice_parts(en_calendars$m12_d365_h24_1dpm)
  expect_true(all(endsWith(m$timeslice, sprintf("_h%02d", m$step))))
  expect_equal(length(unique(m$parent)), 12L)
  # a single level below ANNUAL has no day to draw a profile over
  expect_null(.slice_parts(topia$modules$unit$calendars[["unit_s4"]]))
})
