# =========================================================================== #
# HOUR and DAYHOUR.
#
# `HOUR` is a real hour, 1/8760 of the year: it exists in a full hourly
# calendar and in a sample of one, where a kept hour keeps that share, the
# weight says how many it stands for and `year_fraction` is below 1.
#
# `DAYHOUR` is the hour of a typical day, under a season, a month, a weekday
# or a week. Such a calendar is coarse: a member carries the share of the
# whole block of hours it stands for, every weight is 1 and the calendar
# covers the year.
#
# A sampled calendar records the calendar it was drawn from: its name, and the
# calendar itself only when it is not one of the shipped ones. The gaps a
# sample leaves are located from that source.
#
# `fixtures/calendars-typical-hour.rds` holds calendars as shipped before the
# rule: the four typical-day ones with their hours under `HOUR` in the sampled
# form, and two samples that record no source.
# =========================================================================== #

dh_old <- function() {
  readRDS(testthat::test_path("fixtures", "calendars-typical-hour.rds"))
}

dh_plain <- function(v) if (is.data.frame(v)) as.data.frame(v) else v

dh_typical <- c("s4_h24", "m12_h24", "wd7_h24", "w52_h24")
dh_samples <- c(m12_subset_q1 = "m12", d365_h24_1dps = "d365_h24",
                d365_h24_1dpm = "d365_h24",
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
                  af = if (ramp) data.frame(rampup = 0.5) else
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
  with_hour <- names(calendars)[vapply(calendars, function(x) {
    "HOUR" %in% names(x@timeframes)
  }, logical(1))]
  expect_setequal(with_hour, c("d365_h24", "m12_d365_h24", "d365_h24_1dps",
                               "d365_h24_1dpm", "m12_d365_h24_1dpm"))
  for (nm in with_hour) {
    x <- calendars[[nm]]
    tt <- as.data.frame(x@timetable)
    expect_equal(tt$share * 8760, rep(1, nrow(tt)), label = nm)
    expect_false("DAYHOUR" %in% names(x@timeframes), label = nm)
    if (x@year_fraction < 1 - 1e-9) {
      # a sample: the weight says how many hours a kept hour stands for
      expect_equal(tt$weight, rep(1 / x@year_fraction, nrow(tt)), label = nm)
      expect_equal(x@year_fraction, nrow(tt) / 8760, label = nm)
    } else {
      expect_equal(tt$weight, rep(1, nrow(tt)), label = nm)
      expect_equal(nrow(tt), 8760L, label = nm)
    }
  }
})

test_that("the typical-day calendars are coarse, with DAYHOUR", {
  days <- list(s4_h24 = c(WIN = 90, SPR = 92, SUM = 92, FAL = 91),
               m12_h24 = c(31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31))
  for (nm in dh_typical) {
    x <- calendars[[nm]]
    fr <- names(x@timeframes)
    expect_identical(fr[length(fr)], "DAYHOUR", label = nm)
    expect_false("HOUR" %in% fr, label = nm)
    expect_identical(x@default_timeframe, "DAYHOUR", label = nm)
    expect_identical(names(x@timeframe_rank), fr, label = nm)
    expect_identical(names(x@timeslices_in_frame), fr, label = nm)
    expect_identical(names(x@tokens)[length(x@tokens)], "DAYHOUR", label = nm)
    expect_identical(x@tokens$DAYHOUR, "h24", label = nm)
    tt <- as.data.frame(x@timetable)
    expect_identical(names(tt), c(fr, "share", "weight"), label = nm)
    expect_true(all(tt$weight == 1), label = nm)
    expect_identical(x@year_fraction, 1, label = nm)
    expect_equal(sum(tt$share), 1, label = nm)
    # a member is a block of hours, not one hour
    expect_true(all(tt$share * 8760 > 6), label = nm)
    ss <- as.data.frame(x@timeslice_share)
    expect_equal(ss$weight, rep(1, nrow(ss)), label = nm)
  }
  # the block is the hour on every day of the parent
  s4 <- as.data.frame(calendars$s4_h24@timetable)
  expect_equal(s4$share * 8760,
               unname(days$s4_h24[as.character(s4$SEASON)]))
  m12 <- as.data.frame(calendars$m12_h24@timetable)
  expect_equal(m12$share * 8760,
               days$m12_h24[as.integer(sub("^m", "", m12$MONTH))])
})

test_that("the coarser calendars carry neither timeframe", {
  for (nm in c("annual", "m12", "m12a", "q4", "s4", "d365", "s4_hp3")) {
    fr <- names(calendars[[nm]]@timeframes)
    expect_false(any(c("HOUR", "DAYHOUR") %in% fr), label = nm)
    expect_identical(calendars[[nm]]@year_fraction, 1, label = nm)
  }
})

# --------------------------------------------------------------------------- #
# 2. the source a sample records
# --------------------------------------------------------------------------- #

dh_rec <- function(name) {
  list(name = name, id = energyRt:::.calendar_id(calendars[[name]]))
}

test_that("every shipped sample records its source by name and id alone", {
  sampled <- names(calendars)[vapply(calendars, function(x) {
    x@year_fraction < 1 - 1e-9
  }, logical(1))]
  expect_setequal(sampled, names(dh_samples))
  for (nm in names(dh_samples)) {
    rec <- calendars[[nm]]@misc$sample_of
    # the source is a shipped calendar, so the object is not stored
    expect_identical(rec, dh_rec(unname(dh_samples[nm])), label = nm)
    src <- energyRt:::.calendar_source(calendars[[nm]])
    expect_identical(src, calendars[[dh_samples[nm]]], label = nm)
    # the sample's timeslices are the source's
    leaf <- function(x) as.character(x@timeframes[[length(x@timeframes)]])
    expect_true(all(leaf(calendars[[nm]]) %in% leaf(src)), label = nm)
  }
  # a sample no larger in memory than its own tables
  expect_lt(as.numeric(object.size(calendars$d365_h24_1dps)), 2e5)
  # a calendar that covers the year records none
  expect_null(calendars$d365_h24@misc$sample_of)
  expect_null(calendars$s4_h24@misc$sample_of)
  expect_null(energyRt:::.calendar_source(calendars$d365_h24))
})

test_that("a sample of a shipped calendar records the name, of the first source", {
  full <- calendars$d365_h24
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
                 dh_plain(methods::slot(calendars$d365_h24_1dps, s)),
                 label = s)
  }
  # a sample of the sample records the hourly year, not the four days
  two <- sample_calendar(four, grep("^d(015|196)_", hrs, value = TRUE),
                         name = "two")
  expect_identical(two@misc$sample_of, dh_rec("d365_h24"))
  expect_identical(energyRt:::.calendar_source(two), full)
  # a sample of a coarse shipped calendar records it the same way, and keeps
  # DAYHOUR
  cs <- calendars$s4_h24
  half <- sample_calendar(cs, grep("^(WIN|SUM)_", cs@timeframes$DAYHOUR,
                                   value = TRUE), name = "half")
  expect_identical(half@misc$sample_of, dh_rec("s4_h24"))
  expect_identical(names(half@timeframes), c("ANNUAL", "SEASON", "DAYHOUR"))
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
  cs <- calendars$s4
  moved <- cs
  tt <- as.data.frame(moved@timetable)
  tt$share <- c(0.25, 0.25, 0.25, 0.25)
  moved <- newCalendar(name = "s4", timetable = tt)
  expect_false(energyRt:::.same_calendar(moved, calendars$s4))
  sm <- sample_calendar(moved, c("WIN", "SUM"), name = "s4_half")
  expect_identical(names(sm@misc$sample_of), c("name", "id", "calendar"))
  expect_identical(sm@misc$sample_of$calendar, moved)
  expect_identical(energyRt:::.calendar_source(sm), moved)
  # ... and one changed in its anchor alone
  anch <- calendars$m12
  anch@year_start <- list(month = 4L, day = 1L)
  expect_false(energyRt:::.same_calendar(anch, calendars$m12))
  expect_identical(
    sample_calendar(anch, c("m01", "m02", "m03"))@misc$sample_of$calendar,
    anch)
  # a shipped calendar under another name is not found by that name
  renamed <- calendars$m12
  renamed@name <- "my_months"
  expect_identical(
    names(sample_calendar(renamed, c("m01", "m02"))@misc$sample_of),
    c("name", "id", "calendar"))
})

test_that("the source of a sample is found in the three cases", {
  smp <- calendars$d365_h24_1dps
  # the name of a shipped calendar
  expect_identical(energyRt:::.calendar_source(smp), calendars$d365_h24)
  # a stored object, which takes precedence over the name
  other <- calendars$m12_d365_h24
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
  expect_identical(energyRt:::.calendar_source(noid), calendars$d365_h24)
  # the id ignores name, desc and misc
  noted <- calendars$d365_h24
  noted@name <- "x"; noted@desc <- "y"; noted@misc$note <- "z"
  expect_identical(energyRt:::.calendar_id(noted),
                   energyRt:::.calendar_id(calendars$d365_h24))
  # an unknown name locates no gap, and says so at interpolation
  expect_null(energyRt:::.gap_ref_pairs(dh_model(lost, storage = TRUE)))
  w <- dh_warnings(dh_model(lost, storage = TRUE))$warnings
  expect_equal(sum(grepl("gaps cannot be located", w)), 1L)
})

test_that("a draw with replacement scales the share of a repeated hour", {
  full <- calendars$d365_h24
  pick <- grep("^d(015|196)_", full@timeframes$HOUR, value = TRUE)
  cnt <- stats::setNames(rep(1L, length(pick)), pick)
  cnt[grepl("^d015_", pick)] <- 2L
  bs <- sample_calendar(full, pick, counts = cnt, name = "boot")
  expect_identical(names(bs@timeframes), c("ANNUAL", "YDAY", "HOUR"))
  expect_equal(bs@year_fraction, 72 / 8760)
  expect_identical(bs@misc$sample_of$name, "d365_h24")
})

# --------------------------------------------------------------------------- #
# 3. storage gaps are located from the recorded source
# --------------------------------------------------------------------------- #

test_that("gap blocks from the recorded source equal those from the two tables", {
  smp <- calendars$d365_h24_1dps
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

  # without a source the gaps cannot be located: the days are chained, with
  # the warning
  n <- dh_warnings(dh_model(none, storage = TRUE))
  expect_equal(sum(grepl("gaps cannot be located", n$warnings)), 1L)
  expect_true("d105_h00 d015_h23" %in% dh_level_pairs(n$scen))
  # the bridge chains them on request, source or not
  br <- dh_warnings(mod_new, bridge_storage_gaps = TRUE)
  expect_identical(dh_level_pairs(br$scen), dh_level_pairs(n$scen))
})

test_that("a coarse calendar is untouched by the gap logic", {
  r <- dh_warnings(dh_model(calendars$s4_h24, storage = TRUE))
  expect_false(any(grepl("gaps cannot be located", r$warnings)))
  pr <- dh_level_pairs(r$scen)
  # the year cycle: the first hour of spring follows the last of winter
  expect_true("SPR_h00 WIN_h23" %in% pr)
  expect_true("WIN_h00 FAL_h23" %in% pr)
})

# --------------------------------------------------------------------------- #
# 4. the warning for storage and ramps on a coarse calendar
# --------------------------------------------------------------------------- #

test_that("DAYHOUR with storage or ramps warns once at interpolation", {
  cal <- calendars$s4_h24
  n_dh <- function(w) sum(grepl("`DAYHOUR`", w, fixed = TRUE))
  # nothing carries state: no warning
  expect_equal(n_dh(dh_warnings(dh_model(cal))$warnings), 0L)
  # a storage: one warning, naming the calendar, the object and the samples
  w <- dh_warnings(dh_model(cal, storage = TRUE))$warnings
  expect_equal(n_dh(w), 1L)
  msg <- w[grepl("`DAYHOUR`", w, fixed = TRUE)]
  expect_match(msg, "s4_h24", fixed = TRUE)
  expect_match(msg, "STG_ELC", fixed = TRUE)
  expect_match(msg, "sample_calendar()", fixed = TRUE)
  expect_match(msg, "d365_h24_1dps", fixed = TRUE)
  expect_match(msg, "d365_h24_1dpm", fixed = TRUE)
  # a ramp limit alone
  w <- dh_warnings(dh_model(cal, ramp = TRUE))$warnings
  expect_equal(n_dh(w), 1L)
  expect_match(w[grepl("`DAYHOUR`", w, fixed = TRUE)], "ECOA", fixed = TRUE)
  # both: still one
  expect_equal(n_dh(dh_warnings(dh_model(cal, storage = TRUE,
                                         ramp = TRUE))$warnings), 1L)
  # a sample of the hourly year, and a coarse calendar of another name
  expect_equal(n_dh(dh_warnings(dh_model(calendars$d365_h24_1dps,
                                         storage = TRUE))$warnings), 0L)
  expect_equal(n_dh(dh_warnings(dh_model(calendars$s4_hp3,
                                         storage = TRUE))$warnings), 0L)
})

test_that("building a calendar raises no storage warning", {
  expect_no_warning(newCalendar(
    name = "td", timetable = make_timetable(list(
      SEASON = c("COLD", "WARM"), DAYHOUR = sprintf("h%02d", 0:23)))))
})

test_that("the calendars in play that hold DAYHOUR are found by name", {
  cal <- calendars$s4_h24
  expect_identical(energyRt:::.dayhour_calendars(dh_model(cal)), "s4_h24")
  expect_identical(energyRt:::.dayhour_calendars(
    dh_model(calendars$s4, storage = TRUE)), character(0))
  # a sample of a coarse calendar given to one year, with the model's own
  half <- sample_calendar(cal, grep("^(WIN|SUM)_", cal@timeframes$DAYHOUR,
                                    value = TRUE), name = "half")
  mod <- dh_model(calendars$d365, storage = TRUE)
  mod@config@horizon <- newHorizon(period = 2030:2031, intervals = c(1, 1))
  mod@config@misc$calendars <- list(half = half)
  mod@config@horizon@intervals$calendar <- c(NA, "half")
  expect_identical(energyRt:::.dayhour_calendars(mod), "half")
})

# --------------------------------------------------------------------------- #
# 5. HOUR is not read as DAYHOUR
# --------------------------------------------------------------------------- #

test_that("an object at HOUR on a DAYHOUR calendar is refused, naming both", {
  mod <- dh_model(calendars$s4_h24, tf = "HOUR")
  err <- tryCatch(
    suppressMessages(interpolate_model(mod, name = "dh_lv", overwrite = TRUE,
                                       verbose = FALSE)),
    error = function(e) conditionMessage(e))
  expect_type(err, "character")
  expect_match(err, "timeframe: HOUR (in ELC)", fixed = TRUE)
  expect_match(err, "ANNUAL, SEASON, DAYHOUR", fixed = TRUE)
  expect_match(err, "timeframe = \"DAYHOUR\"", fixed = TRUE)
  lv <- check_model_levels(mod)
  expect_equal(nrow(lv), 1L)
  expect_identical(lv$declared, "HOUR")
  expect_match(lv$expected, "DAYHOUR", fixed = TRUE)
  # the other way round: DAYHOUR on an hourly calendar names its timeframes
  err <- tryCatch(
    suppressMessages(interpolate_model(
      dh_model(calendars$d365_h24_1dps, tf = "DAYHOUR"), name = "dh_lv2",
      overwrite = TRUE, verbose = FALSE)),
    error = function(e) conditionMessage(e))
  expect_match(err, "timeframe: DAYHOUR (in ELC)", fixed = TRUE)
  expect_match(err, "ANNUAL, YDAY, HOUR", fixed = TRUE)
})

# --------------------------------------------------------------------------- #
# 6. building each kind
# --------------------------------------------------------------------------- #

test_that("a timeframe HOUR that does not hold real hours is refused", {
  # labels of no hourly vocabulary: refused, with the name to use
  expect_error(
    make_timetable(list(ANNUAL = "ANNUAL", HOUR = c("t1", "t2", "t3"))),
    "DAYHOUR")
  tt <- data.frame(ANNUAL = "ANNUAL", SEASON = rep(c("A", "B"), each = 2),
                   HOUR = rep(c("x1", "x2"), 2), share = 0.25)
  expect_error(newCalendar(name = "bad", timetable = tt), "real hours")
  expect_error(newCalendar(name = "bad", timetable = tt), "DAYHOUR")
  # the same table under the right name is a coarse calendar
  names(tt)[names(tt) == "HOUR"] <- "DAYHOUR"
  ok <- newCalendar(name = "ok", timetable = tt)
  expect_identical(names(ok@timeframes), c("ANNUAL", "SEASON", "DAYHOUR"))
  expect_identical(ok@year_fraction, 1)
  # and the validator refuses it on a stored timetable as well
  expect_error(energyRt:::.check_timetable(
    data.frame(ANNUAL = "ANNUAL", HOUR = c("a", "b"), share = 0.5)),
    "real hours")
})

test_that("hours of a typical day given as HOUR are named DAYHOUR", {
  expect_message(
    tt <- make_timetable(list(SEASON = c("COLD", "WARM"),
                              HOUR = sprintf("h%02d", 0:23))),
    "DAYHOUR")
  expect_true("DAYHOUR" %in% names(tt))
  expect_false("HOUR" %in% names(tt))
  cal <- newCalendar(name = "td", timetable = tt)
  expect_identical(names(cal@timeframes), c("ANNUAL", "SEASON", "DAYHOUR"))
  expect_identical(cal@tokens, list(DAYHOUR = "h24"))
  expect_equal(cal@timetable$share, rep(1 / 48, 48))
  expect_true(all(cal@timetable$weight == 1))
  # a labels table through newCalendar(), and `tokens` naming the vocabulary
  lab <- data.frame(ANNUAL = "ANNUAL",
                    MONTH = rep(c("m01", "m02"), each = 24),
                    HOUR = rep(sprintf("h%02d", 0:23), 2), share = 1 / 48)
  expect_message(
    cal2 <- newCalendar(name = "td2", timetable = lab,
                        tokens = c(MONTH = "m12", HOUR = "h24")),
    "DAYHOUR")
  expect_identical(cal2@tokens, list(MONTH = "m12", DAYHOUR = "h24"))
  expect_identical(cal2@timeframes$DAYHOUR[1:2], c("m01_h00", "m01_h01"))
  # stated by name, nothing is renamed and nothing is said
  expect_silent(make_timetable(list(SEASON = c("COLD", "WARM"),
                                    DAYHOUR = sprintf("h%02d", 0:23))))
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

test_that("the fixture holds typical days at HOUR in the sampled form", {
  old <- dh_old()
  expect_setequal(names(old), c(dh_typical, "d365_h24_1dps", "m12_subset_q1"))
  for (nm in dh_typical) {
    x <- old[[nm]]
    expect_identical(x@default_timeframe, "HOUR", label = nm)
    expect_lt(x@year_fraction, 1)
    expect_true(all(x@timetable$weight > 1), label = nm)
    expect_equal(x@timetable$share * 8760, rep(1, nrow(x@timetable)),
                 label = nm)
    expect_null(x@misc$sample_of, label = nm)
    expect_true(energyRt:::.is_typical_hour_form(x), label = nm)
  }
})

test_that("an old typical-day calendar becomes the coarse DAYHOUR form", {
  old <- dh_old()
  for (nm in dh_typical) {
    o <- old[[nm]]
    msgs <- character()
    up <- withCallingHandlers(upgrade_model_calendar(o), message = function(m) {
      msgs <<- c(msgs, conditionMessage(m))
      invokeRestart("muffleMessage")
    })
    # one message, saying what per-timeslice data now covers
    expect_length(msgs, 1L)
    expect_match(msgs, nm, fixed = TRUE)
    expect_match(msgs, "DAYHOUR", fixed = TRUE)
    expect_match(msgs, "covers the block", fixed = TRUE)
    expect_match(msgs, "rebuilt", fixed = TRUE)
    expect_true(methods::validObject(up))
    to <- as.data.frame(o@timetable)
    tu <- as.data.frame(up@timetable)
    # share = old share x old weight, weight 1, the whole year
    expect_equal(tu$share, to$share * to$weight, label = nm)
    expect_true(all(tu$weight == 1), label = nm)
    expect_identical(up@year_fraction, 1, label = nm)
    # names, families, ancestry and successors are kept
    expect_identical(tu$DAYHOUR, to$HOUR, label = nm)
    expect_identical(unname(up@timeframes), unname(o@timeframes), label = nm)
    for (s in c("timeslice_family", "timeslice_ancestry", "next_in_year",
                "next_in_timeframe", "name", "desc", "misc", "year_start",
                "utc_offset_minutes")) {
      expect_identical(dh_plain(methods::slot(up, s)),
                       dh_plain(methods::slot(o, s)),
                       label = paste0(nm, "@", s))
    }
    # the result is the calendar shipped under that name
    for (s in setdiff(methods::slotNames("calendar"), "desc")) {
      expect_equal(dh_plain(methods::slot(up, s)),
                   dh_plain(methods::slot(calendars[[nm]], s)),
                   label = paste0("shipped ", nm, "@", s))
    }
    # converted once
    expect_silent(again <- upgrade_model_calendar(up))
    expect_identical(again, up)
  }
})

test_that("an old sample without a source is left as it is", {
  old <- dh_old()
  for (nm in c("d365_h24_1dps", "m12_subset_q1")) {
    expect_false(energyRt:::.is_typical_hour_form(old[[nm]]), label = nm)
    expect_silent(up <- upgrade_model_calendar(old[[nm]]))
    expect_identical(up, old[[nm]], label = nm)
    expect_null(up@misc$sample_of, label = nm)
  }
  # so is a day built with `year_fraction`, with HOUR directly below the year
  yf <- 24 / 8760
  one <- newCalendar(
    name = "one_day", year_fraction = yf,
    timetable = make_timetable(list(ANNUAL = "ANNUAL",
                                    HOUR = sprintf("h%02d", 0:23)),
                               year_fraction = yf))
  expect_false(energyRt:::.is_typical_hour_form(one))
  expect_identical(upgrade_model_calendar(one), one)
})

test_that("a model on an old typical-day calendar is converted with it", {
  old <- dh_old()$s4_h24
  mod <- dh_model(calendars$s4_h24)
  mod@config@calendar <- old
  expect_message(up <- upgrade_model_calendar(mod), "DAYHOUR")
  expect_identical(names(up@config@calendar@timeframes),
                   c("ANNUAL", "SEASON", "DAYHOUR"))
  # the same where a calendar enters a model
  expect_message(m2 <- newModel("dh_in", calendar = old, region = "R1",
                                horizon = newHorizon(2030)), "DAYHOUR")
  expect_identical(m2@config@calendar@default_timeframe, "DAYHOUR")
  # a model whose objects were declared at HOUR is refused at interpolation
  bad <- dh_model(calendars$s4_h24, tf = "HOUR")
  bad@config@calendar <- old
  expect_error(suppressMessages(interpolate_model(bad, name = "dh_old",
                                                  overwrite = TRUE,
                                                  verbose = FALSE)),
               "DAYHOUR")
})

test_that("an interpolated scenario keeps the calendar it was built from", {
  old <- dh_old()$s4_h24
  scen <- dh_warnings(dh_model(calendars$s4_h24))$scen
  scen@settings@calendar <- old
  expect_silent(up <- upgrade_model_calendar(scen))
  expect_identical(up@settings@calendar, old)
  expect_identical(getCalendar(up), old)
})

# --------------------------------------------------------------------------- #
# 8. DAYHOUR is read as the hour of the day
# --------------------------------------------------------------------------- #

test_that("the bridge to timescales keeps HOUR and DAYHOUR apart", {
  skip_if_not_installed("timescales")
  td <- energyRt:::.ts_calendar(calendars$s4_h24)
  expect_s3_class(td, "timescales::Calendar")
  expect_identical(timescales::calendar_timeframes(td), c("SEASON", "DAYHOUR"))
  expect_identical(as.integer(timescales::tsl2hour(
    c("WIN_h00", "SUM_h13", "FAL_h23"), td)), c(0L, 13L, 23L))
  hr <- energyRt:::.ts_calendar(calendars$d365_h24_1dps)
  expect_identical(timescales::calendar_timeframes(hr), c("YDAY", "HOUR"))
  expect_identical(as.integer(timescales::tsl2hour(
    c("d015_h00", "d288_h23"), hr)), c(0L, 23L))
  # a calendar stored with its typical day under HOUR is read as DAYHOUR
  expect_silent(od <- energyRt:::.ts_calendar(dh_old()$m12_h24))
  expect_identical(timescales::calendar_timeframes(od), c("MONTH", "DAYHOUR"))
  # the leaftable as labels, for either timeframe
  lt <- energyRt:::.ts_leaftable(td)
  expect_setequal(unique(lt$DAYHOUR), sprintf("h%02d", 0:23))
  expect_setequal(lt$timeslice, calendars$s4_h24@timeframes$DAYHOUR)
})

test_that("synthetic profiles are placed by the hour of the day on DAYHOUR", {
  a <- topia_simulate(regions = "R01", calendar = "s4_h24")
  expect_setequal(unique(a$demand$timeslice),
                  calendars$s4_h24@timeframes$DAYHOUR)
  b <- topia_simulate(regions = "R01", calendar = "d365_h24_1dps")
  expect_setequal(unique(b$demand$timeslice),
                  calendars$d365_h24_1dps@timeframes$HOUR)
  expect_error(topia_simulate(regions = "R01", calendar = "m12"), "DAYHOUR")
})
