# =========================================================================== #
# HOUR, samples and averaged calendars.
#
# `HOUR` is one hour of the year, 1/8760, in every calendar: in a full hourly
# calendar, in a sample of one (the weight scales a kept hour to the year) and
# in an averaged calendar (the weight is the days an hour of the average day
# stands for). The numbers do not tell the last two apart.
#
# A sampled calendar records the calendar it was drawn from: its name, and the
# calendar itself only when it is not one of the shipped ones. The gaps a
# sample leaves are located from that source. A calendar that records none,
# and has no timeslice of zero weight, has no gaps.
#
# `fixtures/calendars-typical-hour.rds` holds calendars saved without `width`
# and `units`: the four averaged ones, and two samples that record no source.
# The share, width and weight rules themselves are in test-calendar-width.R.
# =========================================================================== #

dh_old <- function() {
  readRDS(testthat::test_path("fixtures", "calendars-typical-hour.rds"))
}

dh_plain <- function(v) if (is.data.frame(v)) as.data.frame(v) else v

dh_typical <- c("s4_h24", "m12_h24", "wd7_h24", "w52_h24")
dh_samples <- c(m12_subset_q1 = "m12", d365_h24_1dps = "d365_h24",
                d365_h24_1dpm = "d365_h24", d365_h24_3dpm = "d365_h24",
                d365_h24_1wps = "d365_h24", d365_h24_1wpm = "d365_h24",
                m12_d365_h24_1dpm = "m12_d365_h24")

# One region, a plant, hourly demand, and optionally a store or a ramp limit,
# with electricity at the finest timeframe of `cal`.
dh_model <- function(cal, storage = FALSE, ramp = FALSE, tf = NULL) {
  fr <- names(cal@timeframes)
  if (is.null(tf)) tf <- fr[length(fr)]
  objs <- list(
    newCommodity("COA", timeframe = "ANNUAL"),
    newCommodity("ELC", timeframe = tf),
    newSupply("SUP_COA", commodity = "COA",
              supply = data.frame(region = "R1", cost = 1)),
    newTechnology("ECOA", input = list(comm = "COA"),
                  output = list(comm = "ELC"), cap2act = 1,
                  invcost = data.frame(region = "R1", invcost = 100),
                  olife = list(olife = 30),
                  af = if (ramp) data.frame(rampup = 0.5 * 8760) else
                    data.frame(af.up = 1)),
    newDemand("DEM_ELC", commodity = "ELC",
              demand = data.frame(region = "R1", demand = 1)))
  if (storage) {
    objs <- c(objs, list(newStorage("STG_ELC", commodity = "ELC",
                                    duration = 4,
                                    invcost = list(out.invcost = 10),
                                    olife = list(olife = 15))))
  }
  newModel("dh", repo = do.call(newRepository, c(list("dh"), objs)),
           calendar = cal, region = "R1", horizon = newHorizon(2030),
           discount = 0.05)
}

# Warnings raised while a model is interpolated.
dh_warnings <- function(mod, ...) {
  w <- character()
  scen <- withCallingHandlers(
    suppressMessages(interpolate_model(mod, name = "dh", overwrite = TRUE,
                                       verbose = FALSE, ...)),
    warning = function(e) {
      w <<- c(w, conditionMessage(e))
      invokeRestart("muffleWarning")
    })
  list(scen = scen, warnings = w)
}

# The storage balance's index as "<timeslice> <predecessor>".
dh_level_pairs <- function(scen) {
  d <- as.data.frame(get_data_slot(
    scen@modInp@parameters[["meqStorageLevel"]]))
  sort(unique(paste(d$timeslice, d$timeslicep)))
}

# --------------------------------------------------------------------------- #
# 1. the shipped dataset
# --------------------------------------------------------------------------- #

test_that("HOUR is a real hour in every shipped calendar that holds it", {
  with_hour <- names(en_calendars)[vapply(en_calendars, function(x) {
    "HOUR" %in% names(x@timeframes)
  }, logical(1))]
  # `s4_hp3` holds blocks of hours at HOUR: the share is one hour there too
  expect_setequal(with_hour, c("d365_h24", "m12_d365_h24", "d365_h24_1dps",
                               "d365_h24_1dpm", "d365_h24_3dpm",
                               "d365_h24_1wps", "d365_h24_1wpm",
                               "m12_d365_h24_1dpm", dh_typical, "s4_hp3"))
  for (nm in with_hour) {
    x <- en_calendars[[nm]]
    tt <- as.data.frame(x@timetable)
    expect_equal(tt$share * 8760, rep(1, nrow(tt)), label = nm)
    expect_identical(x@units, list(HOUR = 1), label = nm)
    expect_equal(x@year_fraction, min(1, sum(tt$width) / 8760), label = nm)
    expect_equal(sum(tt$share * tt$width * tt$weight), 1, label = nm)
    if (nm == "s4_hp3") {
      expect_null(x@misc$sample_of, label = nm)
      expect_equal(sort(unique(tt$width)), c(4, 9, 11), label = nm)
    } else if (nm %in% dh_typical) {
      # an averaged calendar: the weight is the days an hour stands for, and
      # there is no source
      expect_null(x@misc$sample_of, label = nm)
      expect_true(all(tt$weight > 7), label = nm)
    } else if (x@year_fraction < 1 - 1e-9) {
      # a sample: the weight says how many hours a kept hour stands for
      expect_equal(tt$weight, rep(1 / x@year_fraction, nrow(tt)), label = nm)
      expect_false(is.null(x@misc$sample_of), label = nm)
    } else {
      expect_equal(tt$weight, rep(1, nrow(tt)), label = nm)
      expect_equal(nrow(tt), 8760L, label = nm)
    }
  }
})

test_that("the coarser calendars carry no HOUR and are their own units", {
  for (nm in c("annual", "m12", "m12a", "q4", "s4", "d365")) {
    fr <- names(en_calendars[[nm]]@timeframes)
    expect_false("HOUR" %in% fr, label = nm)
    expect_identical(en_calendars[[nm]]@year_fraction, 1, label = nm)
    expect_identical(en_calendars[[nm]]@units, list(), label = nm)
  }
})

# --------------------------------------------------------------------------- #
# 2. the source a sample records
# --------------------------------------------------------------------------- #

dh_rec <- function(name) {
  list(name = name, id = energyRt:::.calendar_id(en_calendars[[name]]))
}

test_that("every shipped sample records its source by name and id alone", {
  # a sample is known by the source it records, not by its numbers
  sampled <- names(en_calendars)[vapply(en_calendars, function(x) {
    !is.null(x@misc$sample_of)
  }, logical(1))]
  expect_setequal(sampled, names(dh_samples))
  for (nm in names(dh_samples)) {
    rec <- en_calendars[[nm]]@misc$sample_of
    # the source is a shipped calendar, so the object is not stored
    expect_identical(rec, dh_rec(unname(dh_samples[nm])), label = nm)
    src <- energyRt:::.calendar_source(en_calendars[[nm]])
    expect_identical(src, en_calendars[[dh_samples[nm]]], label = nm)
    # the sample's timeslices are the source's
    leaf <- function(x) as.character(x@timeframes[[length(x@timeframes)]])
    expect_true(all(leaf(en_calendars[[nm]]) %in% leaf(src)), label = nm)
  }
  # a sample no larger in memory than its own tables
  expect_lt(as.numeric(utils::object.size(en_calendars$d365_h24_1dps)), 2e5)
  # a calendar that covers the year records none
  expect_null(en_calendars$d365_h24@misc$sample_of)
  expect_null(en_calendars$s4_h24@misc$sample_of)
  expect_null(energyRt:::.calendar_source(en_calendars$d365_h24))
})

test_that("a sample of a shipped calendar records the name, of the first source", {
  full <- en_calendars$d365_h24
  hrs <- full@timeframes$HOUR
  four <- sample_calendar(full, grep("^d(015|105|196|288)_", hrs, value = TRUE),
                          name = "four")
  expect_identical(four@misc$sample_of, dh_rec("d365_h24"))
  expect_identical(energyRt:::.calendar_source(four), full)
  # the sample holds real hours and annualises
  expect_identical(names(four@timeframes), c("ANNUAL", "YDAY", "HOUR"))
  expect_equal(four@timetable$share * 8760, rep(1, 96))
  expect_equal(four@timetable$weight, rep(8760 / 96, 96))
  expect_equal(four@year_fraction, 96 / 8760)
  # the shipped sample of the same days is the same calendar
  for (s in setdiff(methods::slotNames("calendar"), c("name", "desc"))) {
    expect_equal(dh_plain(methods::slot(four, s)),
                 dh_plain(methods::slot(en_calendars$d365_h24_1dps, s)),
                 label = s)
  }
  # a sample of the sample records the hourly year, not the four days
  two <- sample_calendar(four, grep("^d(015|196)_", hrs, value = TRUE),
                         name = "two")
  expect_identical(two@misc$sample_of, dh_rec("d365_h24"))
  expect_identical(energyRt:::.calendar_source(two), full)
  # a sample of a shipped averaged calendar records it the same way
  cs <- en_calendars$s4_h24
  half <- sample_calendar(cs, grep("^(WIN|SUM)_", cs@timeframes$HOUR,
                                   value = TRUE), name = "half")
  expect_identical(half@misc$sample_of, dh_rec("s4_h24"))
  expect_identical(names(half@timeframes), c("ANNUAL", "SEASON", "HOUR"))
  # `desc` and `misc` play no part in telling a shipped calendar
  noted <- full
  noted@desc <- "the hourly year, annotated"
  noted@misc$note <- "local"
  s <- sample_calendar(noted, grep("^d(015|196)_", hrs, value = TRUE))
  expect_identical(s@misc$sample_of, dh_rec("d365_h24"))
})

test_that("a source that is not a shipped calendar is stored with the sample", {
  # built by hand
  hand <- newCalendar(name = "hand", timetable = make_timetable(list(
    SEASON = c("WIN", "SPR", "SUM", "AUT"), DAYNITE = c("DAY", "NGT"))))
  smp <- sample_calendar(hand, grep("^(WIN|SUM)_", hand@timeframes$DAYNITE,
                                    value = TRUE), name = "hand_half")
  expect_identical(names(smp@misc$sample_of), c("name", "id", "calendar"))
  expect_identical(smp@misc$sample_of$name, "hand")
  expect_identical(smp@misc$sample_of$id, energyRt:::.calendar_id(hand))
  expect_identical(smp@misc$sample_of$calendar, hand)
  expect_identical(energyRt:::.calendar_source(smp), hand)
  # a sample of that sample keeps the same record
  three <- sample_calendar(hand, grep("^(WIN|SPR|SUM)_",
                                      hand@timeframes$DAYNITE, value = TRUE))
  two <- sample_calendar(three, grep("^(WIN|SUM)_", hand@timeframes$DAYNITE,
                                     value = TRUE))
  expect_identical(two@misc$sample_of$calendar, hand)

  # a shipped calendar changed in a way that affects results, under its name
  cs <- en_calendars$s4
  moved <- cs
  tt <- as.data.frame(moved@timetable)
  tt$share <- c(0.25, 0.25, 0.25, 0.25)
  tt$width <- NULL # the default of the new shares
  moved <- newCalendar(name = "s4", timetable = tt)
  expect_false(energyRt:::.same_calendar(moved, en_calendars$s4))
  sm <- sample_calendar(moved, c("WIN", "SUM"), name = "s4_half")
  expect_identical(names(sm@misc$sample_of), c("name", "id", "calendar"))
  expect_identical(sm@misc$sample_of$calendar, moved)
  expect_identical(energyRt:::.calendar_source(sm), moved)
  # ... and one changed in its anchor alone
  anch <- en_calendars$m12
  anch@year_start <- list(month = 4L, day = 1L)
  expect_false(energyRt:::.same_calendar(anch, en_calendars$m12))
  expect_identical(
    sample_calendar(anch, c("m01", "m02", "m03"))@misc$sample_of$calendar,
    anch)
  # a shipped calendar under another name is not found by that name
  renamed <- en_calendars$m12
  renamed@name <- "my_months"
  expect_identical(
    names(sample_calendar(renamed, c("m01", "m02"))@misc$sample_of),
    c("name", "id", "calendar"))
})

test_that("the source of a sample is found in the three cases", {
  smp <- en_calendars$d365_h24_1dps
  # the name of a shipped calendar
  expect_identical(energyRt:::.calendar_source(smp), en_calendars$d365_h24)
  # a stored object, which takes precedence over the name
  other <- en_calendars$m12_d365_h24
  kept <- smp
  kept@misc$sample_of <- list(name = "d365_h24", calendar = other)
  expect_identical(energyRt:::.calendar_source(kept), other)
  # a name that is not shipped, and no record at all
  lost <- smp
  lost@misc$sample_of <- list(name = "not_a_shipped_calendar")
  expect_null(energyRt:::.calendar_source(lost))
  none <- smp
  none@misc$sample_of <- NULL
  expect_null(energyRt:::.calendar_source(none))
  # a shipped calendar that is no longer the one sampled: refused, with a
  # warning; a record without an id is taken by name
  stale <- smp
  stale@misc$sample_of$id <- "0000"
  expect_warning(expect_null(energyRt:::.calendar_source(stale)),
                 "differs from the shipped calendar")
  noid <- smp
  noid@misc$sample_of$id <- NULL
  expect_identical(energyRt:::.calendar_source(noid), en_calendars$d365_h24)
  # the id ignores name, desc and misc
  noted <- en_calendars$d365_h24
  noted@name <- "x"; noted@desc <- "y"; noted@misc$note <- "z"
  expect_identical(energyRt:::.calendar_id(noted),
                   energyRt:::.calendar_id(en_calendars$d365_h24))
  # an unknown name locates no gap, and says so at interpolation
  expect_null(energyRt:::.gap_ref_pairs(dh_model(lost, storage = TRUE)))
  w <- dh_warnings(dh_model(lost, storage = TRUE))$warnings
  expect_equal(sum(grepl("gaps cannot be located", w)), 1L)
})

test_that("a draw with replacement scales the weight of a repeated hour", {
  full <- en_calendars$d365_h24
  pick <- grep("^d(015|196)_", full@timeframes$HOUR, value = TRUE)
  cnt <- stats::setNames(rep(1L, length(pick)), pick)
  cnt[grepl("^d015_", pick)] <- 2L
  bs <- sample_calendar(full, pick, counts = cnt, name = "boot")
  expect_identical(names(bs@timeframes), c("ANNUAL", "YDAY", "HOUR"))
  # 48 hours are enumerated; the day drawn twice weighs twice the other
  expect_equal(bs@year_fraction, 48 / 8760)
  expect_equal(bs@timetable$share * 8760, rep(1, 48))
  w <- stats::setNames(bs@timetable$weight, bs@timetable$HOUR)
  expect_equal(w[["d015_h00"]] / w[["d196_h00"]], 2)
  expect_equal(sum(bs@timetable$share * bs@timetable$weight), 1)
  expect_identical(bs@misc$sample_of$name, "d365_h24")
})

# --------------------------------------------------------------------------- #
# 3. storage gaps are located from the recorded source
# --------------------------------------------------------------------------- #

test_that("gap blocks from the recorded source equal those from the two tables", {
  smp <- en_calendars$d365_h24_1dps
  src <- energyRt:::.calendar_source(smp)
  # the record an earlier version wrote: the source's two successor relations
  old_form <- smp
  old_form@misc$sample_of <- list(
    name = src@name,
    next_in_year = as.data.frame(src@next_in_year),
    next_in_timeframe = as.data.frame(src@next_in_timeframe))
  none <- smp
  none@misc$sample_of <- NULL

  mod_new <- dh_model(smp, storage = TRUE)
  mod_old <- dh_model(old_form, storage = TRUE)
  for (sl in c("next_in_year", "next_in_timeframe")) {
    expect_identical(energyRt:::.gap_ref_pairs(mod_new, sl),
                     energyRt:::.gap_ref_pairs(mod_old, sl), label = sl)
    expect_identical(
      energyRt:::.gap_ref_pairs(mod_new, sl),
      paste(as.character(methods::slot(src, sl)$timeslice),
            as.character(methods::slot(src, sl)$timeslicep)), label = sl)
  }
  expect_null(energyRt:::.gap_ref_pairs(dh_model(none, storage = TRUE)))

  a <- dh_warnings(mod_new)
  b <- dh_warnings(mod_old)
  expect_identical(dh_level_pairs(a$scen), dh_level_pairs(b$scen))
  expect_false(any(grepl("gaps cannot be located", c(a$warnings, b$warnings))))
  # the four days are not adjacent, so each closes onto its own first hour
  pr <- dh_level_pairs(a$scen)
  expect_true("d015_h00 d015_h23" %in% pr)
  expect_true("d105_h00 d105_h23" %in% pr)
  expect_false("d105_h00 d015_h23" %in% pr)

  # without a source, and with no timeslice of zero weight, the calendar has
  # no gaps: the days are chained by its own successor relations, silently
  n <- dh_warnings(dh_model(none, storage = TRUE))
  expect_equal(sum(grepl("gaps cannot be located", n$warnings)), 0L)
  expect_true("d105_h00 d015_h23" %in% dh_level_pairs(n$scen))
  # the bridge chains them on request, source or not
  br <- dh_warnings(mod_new, bridge_storage_gaps = TRUE)
  expect_identical(dh_level_pairs(br$scen), dh_level_pairs(n$scen))
})

test_that("an averaged calendar is untouched by the gap logic", {
  r <- dh_warnings(dh_model(en_calendars$s4_h24, storage = TRUE))
  expect_false(any(grepl("gaps cannot be located", r$warnings)))
  pr <- dh_level_pairs(r$scen)
  # the year cycle: the first hour of spring follows the last of winter
  expect_true("SPR_h00 WIN_h23" %in% pr)
  expect_true("WIN_h00 FAL_h23" %in% pr)
})

# --------------------------------------------------------------------------- #
# 4. storage and ramps on an averaged calendar
# --------------------------------------------------------------------------- #

test_that("an averaged calendar with storage or ramps raises no calendar warning", {
  cal <- en_calendars$s4_h24
  n_dh <- function(w) sum(grepl("calendar|gaps", w))
  expect_equal(n_dh(dh_warnings(dh_model(cal))$warnings), 0L)
  expect_equal(n_dh(dh_warnings(dh_model(cal, storage = TRUE))$warnings), 0L)
  expect_equal(n_dh(dh_warnings(dh_model(cal, ramp = TRUE))$warnings), 0L)
  expect_equal(n_dh(dh_warnings(dh_model(cal, storage = TRUE,
                                         ramp = TRUE))$warnings), 0L)
})

test_that("building a calendar raises no storage warning", {
  expect_no_warning(newCalendar(
    name = "td", timetable = make_timetable(list(
      SEASON = c("COLD", "WARM"), PART = sprintf("h%02d", 0:23)))))
})

# --------------------------------------------------------------------------- #
# 6. building each kind
# --------------------------------------------------------------------------- #

test_that("a timeframe HOUR whose share is not one hour is refused", {
  expect_error(
    make_timetable(list(ANNUAL = "ANNUAL", HOUR = c("t1", "t2", "t3"))),
    "counted in units of 1 hour")
  tt <- data.frame(ANNUAL = "ANNUAL", SEASON = rep(c("A", "B"), each = 2),
                   HOUR = rep(c("x1", "x2"), 2), share = 0.25)
  expect_error(newCalendar(name = "bad", timetable = tt), "always one hour")
  expect_error(newCalendar(name = "bad", timetable = tt), "x1")
  # the same table under a name that is its own unit is taken as it is
  names(tt)[names(tt) == "HOUR"] <- "PART"
  ok <- newCalendar(name = "ok", timetable = tt)
  expect_identical(names(ok@timeframes), c("ANNUAL", "SEASON", "PART"))
  expect_identical(ok@year_fraction, 1)
  expect_identical(ok@units, list())
  # and stated in hours, with the repetition in the weight
  tt$share <- 1 / 8760
  tt$weight <- 2190
  names(tt)[names(tt) == "PART"] <- "HOUR"
  hr <- newCalendar(name = "hr", timetable = tt, year_fraction = 4 / 8760)
  expect_identical(hr@units, list(HOUR = 1))
  # the validator refuses it on a stored timetable as well
  expect_error(energyRt:::.check_timetable(
    data.frame(ANNUAL = "ANNUAL", HOUR = c("a", "b"), share = 0.5)),
    "always one hour")
})

test_that("real hours keep HOUR, in a full calendar and in a sample", {
  # dated days above 24 hours enumerate the hours of the year
  tt <- make_timetable(list(YDAY = sprintf("d%03d", 1:365),
                            HOUR = sprintf("h%02d", 0:23)))
  expect_true("HOUR" %in% names(tt))
  expect_equal(range(tt$share) * 8760, c(1, 1))
  # one day out of the year: the share of one hour, `year_fraction` below 1
  yf <- 24 / 8760
  one <- newCalendar(
    name = "one_day", year_fraction = yf,
    timetable = make_timetable(list(ANNUAL = "ANNUAL",
                                    HOUR = sprintf("h%02d", 0:23)),
                               year_fraction = yf))
  expect_identical(names(one@timeframes), c("ANNUAL", "HOUR"))
  expect_equal(one@timetable$share * 8760, rep(1, 24))
  expect_equal(one@timetable$weight, rep(365, 24))
  # a sampled calendar is checked on its shares alone, not share x weight
  expect_silent(energyRt:::.check_timetable(one@timetable, year_fraction = yf))
  # a leap year's hour is a real hour too
  leap <- make_timetable(list(YDAY = sprintf("d%03d", 1:366),
                              HOUR = sprintf("h%02d", 0:23)))
  expect_true("HOUR" %in% names(leap))
})

# --------------------------------------------------------------------------- #
# 7. calendars stored before the rule
# --------------------------------------------------------------------------- #

# a calendar without the `width` column of its timetable
dh_no_width <- function(cal) {
  tt <- cal@timetable
  keep <- setdiff(names(tt), "width")
  cal@timetable <- if (data.table::is.data.table(tt)) {
    tt[, keep, with = FALSE]
  } else {
    tt[, keep, drop = FALSE]
  }
  cal
}

test_that("an old sample without a source is left as it is", {
  old <- dh_old()
  for (nm in c("d365_h24_1dps", "m12_subset_q1")) {
    expect_silent(up <- upgrade_model_calendar(old[[nm]]))
    # nothing but the width and the units are added
    expect_equal(up@timetable$width, rep(1, nrow(up@timetable)), label = nm)
    expect_identical(up@units,
                     if (nm == "d365_h24_1dps") list(HOUR = 1) else list(),
                     label = nm)
    for (sl in c("timeframes", "year_fraction", "timeslice_share",
                 "next_in_year", "next_in_timeframe")) {
      expect_identical(dh_plain(methods::slot(up, sl)),
                       dh_plain(methods::slot(old[[nm]], sl)),
                       label = paste(nm, sl))
    }
    expect_identical(as.data.frame(dh_no_width(up)@timetable),
                     as.data.frame(old[[nm]]@timetable), label = nm)
    expect_null(up@misc$sample_of, label = nm)
  }
  # so is a day built with `year_fraction`, with HOUR directly below the year
  yf <- 24 / 8760
  one <- newCalendar(
    name = "one_day", year_fraction = yf,
    timetable = make_timetable(list(ANNUAL = "ANNUAL",
                                    HOUR = sprintf("h%02d", 0:23)),
                               year_fraction = yf))
  expect_identical(upgrade_model_calendar(one), one)
  expect_false(energyRt:::.calendar_has_gaps(one))
})

# --------------------------------------------------------------------------- #
# 8. the hour of the day
# --------------------------------------------------------------------------- #

test_that("the bridge to timescales hands hours over as HOUR", {
  skip_if_not_installed("timescales")
  td <- energyRt:::.ts_calendar(en_calendars$s4_h24)
  expect_s3_class(td, "timescales::Calendar")
  expect_identical(timescales::calendar_timeframes(td), c("SEASON", "HOUR"))
  expect_identical(as.integer(timescales::tsl2hour(
    c("WIN_h00", "SUM_h13", "FAL_h23"), td)), c(0L, 13L, 23L))
  hr <- energyRt:::.ts_calendar(en_calendars$d365_h24_1dps)
  expect_identical(timescales::calendar_timeframes(hr), c("YDAY", "HOUR"))
  expect_identical(as.integer(timescales::tsl2hour(
    c("d015_h00", "d288_h23"), hr)), c(0L, 23L))
  # a calendar stored before `width` and `units` is read the same way
  expect_silent(od <- energyRt:::.ts_calendar(dh_old()$m12_h24))
  expect_identical(timescales::calendar_timeframes(od), c("MONTH", "HOUR"))
  # the leaftable as labels
  lt <- energyRt:::.ts_leaftable(td)
  expect_setequal(unique(lt$HOUR), sprintf("h%02d", 0:23))
  expect_setequal(lt$timeslice, en_calendars$s4_h24@timeframes$HOUR)
})

test_that("synthetic profiles are placed by the hour of the day", {
  a <- topia_simulate(regions = "R01", calendar = "s4_h24")
  expect_setequal(unique(a$demand$timeslice),
                  en_calendars$s4_h24@timeframes$HOUR)
  b <- topia_simulate(regions = "R01", calendar = "d365_h24_1dps")
  expect_setequal(unique(b$demand$timeslice),
                  en_calendars$d365_h24_1dps@timeframes$HOUR)
  expect_error(topia_simulate(regions = "R01", calendar = "m12"), "HOUR")
})
