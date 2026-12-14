# =========================================================================== #
# The shipped `calendars` dataset: every entry well-formed, the timescales
# imports present with their expected shapes, sampled entries solver-correct.
# Tests the SHIPPED objects -- no timescales needed at test time.
# =========================================================================== #

test_that("every shipped calendar is internally consistent", {
  for (nm in names(en_calendars)) {
    x <- en_calendars[[nm]]
    expect_s4_class(x, "calendar")
    # the year fraction is the part of the year the timeslices enumerate
    expect_lt(abs(sum(x@timetable$share * x@timetable$width) -
                    x@year_fraction), 1e-7)
    ss <- as.data.frame(x@timeslice_share)
    # timeframe contract: the top slice is full-year magnitude on every
    # calendar, and the timetable annualises --
    # `Sum(share * width * weight) == 1`.
    expect_equal(ss$share[1], 1, tolerance = 1e-9,
                 label = paste0(nm, ": top share == 1"))
    expect_equal(ss$weight[1], 1, tolerance = 1e-9,
                 label = paste0(nm, ": top weight == 1"))
    expect_equal(sum(as.numeric(x@timetable$share) *
                       as.numeric(x@timetable$width) *
                       as.numeric(x@timetable$weight)), 1, tolerance = 1e-9,
                 label = paste0(nm, ": Sum(share * width * weight) == 1"))
    expect_identical(x@name, nm)
  }
})

test_that("the timescales imports ship with their catalog shapes", {
  rows <- c(m12 = 12, m12a = 12, q4 = 4, s4 = 4, s4_h24 = 96,
            m12_h24 = 288, wd7_h24 = 168, w52_h24 = 1248)
  # The h24 imports hold an average day per season, month, weekday or week:
  # each timeslice is one hour, with the days it stands for in `weight`
  # (test-calendar-width.R). The others are their own units and cover the year.
  for (nm in names(rows)) {
    x <- en_calendars[[nm]]
    expect_false(is.null(x), label = paste0(nm, " present"))
    expect_equal(nrow(x@timetable), unname(rows[nm]),
                     label = paste0(nm, " row count"))
    if (grepl("_h24$", nm)) {
      expect_equal(x@year_fraction, unname(rows[nm]) / 8760,
                   label = paste0(nm, ": hours enumerated"))
      expect_true(all(x@timetable$weight > 7), label = paste0(nm, ": days"))
      expect_null(x@misc$sample_of, label = paste0(nm, ": no source"))
    } else {
      expect_equal(x@year_fraction, 1, label = paste0(nm, ": covers the year"))
      expect_true(all(x@timetable$weight == 1),
                  label = paste0(nm, ": weight 1"))
    }
  }
  # day-proportional shares, not equal splits
  s4 <- as.data.frame(en_calendars$s4@timetable)
  expect_equal(sort(round(s4$share * 365)), c(90, 91, 92, 92))
  m12 <- as.data.frame(en_calendars$m12@timetable)
  expect_equal(round(m12$share * 365)[1:3], c(31, 28, 31))
  # unified season vocabulary, calendar order
  expect_identical(s4$SEASON, c("WIN", "SPR", "SUM", "FAL"))
})

test_that("sampled calendars carry the surviving year fraction", {
  # `m12_subset_q1` is the shipped sample of a coarse calendar;
  # `s4_h24_subset_2seasons` and `m12_h24_subset_4months` are not shipped.
  expect_equal(en_calendars$m12_subset_q1@year_fraction, 90 / 365,
               tolerance = 1e-9)
  expect_lt(nrow(en_calendars$m12_subset_q1@timetable),
            nrow(en_calendars$m12@timetable))
  expect_null(en_calendars$s4_h24_subset_2seasons)
  expect_null(en_calendars$m12_h24_subset_4months)
})

test_that("calendar chronology follows the year, not the alphabet", {
  ny <- as.data.frame(en_calendars$s4_h24@next_in_year)
  succ <- function(x) ny[ny[[1]] == x, 2][1]
  expect_identical(succ("WIN_h23"), "SPR_h00")
  expect_identical(succ("SUM_h23"), "FAL_h00")
  expect_identical(succ("FAL_h23"), "WIN_h00")   # wraps the year
  nm <- as.data.frame(en_calendars$m12_h24@next_in_year)
  expect_identical(nm[nm[[1]] == "m01_h23", 2][1], "m02_h00")
})

# @covers pTimesliceShare depth=S backends=glpk forks=sampled
test_that("a shipped sampled calendar reproduces the full objective", {
  skip_if_no_solver()
  # grouped-identical INTENSITY: per-slice demand proportional to the
  # slice share (constant load), so sampling must reproduce the full
  # objective exactly (the test-subset_slices.R ground truth) even with
  # day-proportional shares -- here with the SHIPPED m12 / m12_subset_q1
  # pair.
  mk <- function(cal) {
    tt <- as.data.frame(cal@timetable)
    sl <- tt[[cal@default_timeframe]]
    newModel("caldata",
      repo = newRepository("r",
        newCommodity("COA", timeframe = "ANNUAL"),
        newCommodity("ELC", timeframe = "MONTH"),
        newSupply("SUP_COA", commodity = "COA",
                  supply = data.frame(region = "R1", cost = 5)),
        newTechnology("ECOA", input = list(comm = "COA"),
                      output = list(comm = "ELC"),
                      af = data.frame(af.up = 0.9),
                      invcost = data.frame(invcost = 1000),
                      olife = list(olife = 30), cap2act = 1),
        newDemand("DEM_ELC", commodity = "ELC",
                  demand = data.frame(region = "R1", timeslice = sl,
                                      demand = 960 * tt$share))),
      calendar = cal, region = "R1", horizon = newHorizon(2020),
      discount = 0.05)
  }
  obj <- function(cal, tag) {
    td <- file.path(tempdir(), paste0("caldata_", tag))
    on.exit(unlink(td, recursive = TRUE), add = TRUE)
    s <- suppressWarnings(suppressMessages(solve_scenario(
      interpolate_model(mk(cal), tag, ondisk = FALSE),
      solver = solver_options$glpk, tmp.dir = td, tmp.del = TRUE,
      force = TRUE)))
    getData(s, "vObjective", merge = TRUE)$value
  }
  o_full <- obj(en_calendars$m12, "full")
  o_smpl <- obj(en_calendars$m12_subset_q1, "smpl")
  expect_equal(o_smpl, o_full, tolerance = 1e-6)
})

test_that("the weekly samples hold whole weeks and contain the daily ones", {
  days <- function(nm) unique(as.character(en_calendars[[nm]]@timetable$YDAY))
  doy <- function(nm) as.integer(sub("^d", "", days(nm)))
  for (nm in c("d365_h24_1wps", "d365_h24_1wpm")) {
    x <- en_calendars[[nm]]
    expect_identical(nrow(x@timetable), 24L * length(days(nm)), label = nm)
    expect_equal(x@year_fraction, length(days(nm)) / 365, label = nm)
    # every block is seven days in a row
    blocks <- split(doy(nm), cumsum(c(1L, diff(doy(nm)) != 1L)))
    expect_true(all(lengths(blocks) == 7L), label = nm)
  }
  expect_length(days("d365_h24_1wps"), 28L)
  expect_length(days("d365_h24_1wpm"), 84L)
  expect_true(all(days("d365_h24_1dps") %in% days("d365_h24_1wps")))
  expect_true(all(days("d365_h24_1wps") %in% days("d365_h24_1wpm")))
  expect_true(all(days("d365_h24_1dpm") %in% days("d365_h24_1wpm")))
  expect_true(all(days("d365_h24_3dpm") %in% days("d365_h24_1wpm")))
})
