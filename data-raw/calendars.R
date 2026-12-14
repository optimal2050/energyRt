## data-raw/calendars.R
## Recreate the package's example time-structure data:
##   data/en_calendars.rda  — named list of `calendar` objects
##   data/en_horizons.rda   — named list of `horizon` objects
##
## Run with the *development* version of energyRt loaded so the stored S4
## objects match the current class definitions, then re-document:
##   pkgload::load_all(".")
##   source("data-raw/calendars.R")
##   devtools::document()
##
## Everything here is built from energyRt's own constructors and the timescales
## catalog, so a rebuild gives the same datasets on any machine. Nothing is
## imported from IDEEA: that dependency ran the wrong way -- IDEEA takes its
## calendars from this package -- and it made the result depend on which
## library the rebuild happened to run against.

if (!isNamespaceLoaded("energyRt")) library(energyRt)
library(usethis)

# ── helpers ──────────────────────────────────────────────────────────────────
# Rebuild calendar/horizon objects through the *current* energyRt constructors,
# so the stored objects are guaranteed valid under the current class
# definitions regardless of which energyRt version produced the source (the
# imported IDEEA objects may have been built against an older version).

rebuild_calendar <- function(cal) {
  newCalendar(
    # `.complete_calendar()` uses data.table semantics on @timetable
    timetable     = data.table::as.data.table(cal@timetable),
    year_fraction = cal@year_fraction,
    year_start    = energyRt:::.year_start(cal),
    utc_offset_minutes = energyRt:::.utc_offset(cal),
    name          = if (length(cal@name)) cal@name else "",
    desc          = if (length(cal@desc)) cal@desc else "",
    # carries the source a sample records
    misc          = cal@misc,
    tokens        = energyRt:::.calendar_tokens(cal)
  )
}

rebuild_horizon <- function(hor) {
  newHorizon(
    period    = hor@period,
    intervals = as.data.frame(hor@intervals),
    name      = if (length(hor@name) && nzchar(hor@name)) hor@name else NULL,
    desc      = if (length(hor@desc) && nzchar(hor@desc)) hor@desc else NULL
  )
}

# name a list element by the object's own @name, else the cleaned source key
.nm <- function(obj, key) {
  if (length(obj@name) == 1 && nzchar(obj@name)) {
    obj@name
  } else {
    sub("^(calendar|horizon)_", "", key)
  }
}

# ── 1. Self-contained calendars (always available) ───────────────────
# energyRt ships GENERIC calendars only. Everything else comes from the
# timescales catalog (Section 2b); calendars that belong to a particular model
# travel with that model -- the TOPIA teaching calendars live in
# `topia$modules$calendars`, and the unit kits' symmetric calendars in
# `topia$modules$unit$calendars`.
#
# `annual` is the one exception: the catalog has no single-timeslice entry, and
# it is the coarsest resolution used across the package.

en_calendars <- list()

en_calendars[["annual"]] <- newCalendar(
  make_timetable(list(ANNUAL = "ANNUAL")),
  name = "annual",
  desc = "Annual resolution (1 timeslice)"
)

# ── 2. Horizons, defined here ────────────────────────────────────────────────
# Calendars and horizons used to be imported from IDEEA when it happened to be
# installed, which made the shipped datasets depend on which library the
# rebuild ran against -- and inverted the real relationship, since IDEEA takes
# its calendars from here. The two calendars it offered also still carried the
# pre-v0.80 `slice` column, so the import stopped the rebuild outright on a
# current R. Horizons are written out below; calendars come from the
# timescales catalog in section 2b.
#
# `mid` == `end` throughout: a milestone stands for the interval ending on it.
en_horizons <- list()

.hz <- function(start, mid, end, name, desc) {
  newHorizon(intervals = data.frame(start = start, mid = mid, end = end),
             name = name, desc = desc)
}

en_horizons[["Y2020_2060_by_5"]] <- .hz(
  start = c(2020, 2021, 2026, 2031, 2036, 2041, 2046, 2051, 2056),
  mid   = c(2020, 2025, 2030, 2035, 2040, 2045, 2050, 2055, 2060),
  end   = c(2020, 2025, 2030, 2035, 2040, 2045, 2050, 2055, 2060),
  name = "Y2020_2060_by_5", desc = "2020 to 2060 by 5 years")

en_horizons[["Y2020_2060_by_10"]] <- .hz(
  start = c(2020, 2021, 2026, 2036, 2046, 2056),
  mid   = c(2020, 2025, 2035, 2045, 2055, 2060),
  end   = c(2020, 2025, 2035, 2045, 2055, 2060),
  name = "Y2020_2060_by_10", desc = "2020 to 2060 by 10 years")

for (.y in c(2020, 2030, 2040, 2050, 2060, 2070)) {
  .n <- paste0("Y", .y)
  en_horizons[[.n]] <- newHorizon(.y, name = .n,
                               desc = paste("one year horizon:", .y))
}
rm(.y, .n)

# ── 2b. Mainstream calendars imported from the timescales catalog ────────────
# Built AT DATA-BUILD TIME from the timescales catalog. The bridge follows the
# canonical contract (timescales tests/testthat/test-regressions.R): the
# leaftable plus an ANNUAL root, timeframes coarsest-first, then `share` and
# `weight`. The leaftable holds the timeslice names of each timeframe, which is
# the layout newCalendar() stores. Rows are reordered CHRONOLOGICALLY (member
# order per timeframe, coarsest-major), since energyRt's `next_in_year` follows
# row order.
#
# Two kinds of hourly calendar come out of the catalog, told apart by the name
# of their hourly timeframe:
#
#   HOUR     a real hour, 1/8760 of the year: `d365_h24`, and the samples of
#            it below, where a kept hour keeps that share, `weight`
#            annualises and `year_fraction` is the surviving sum of shares.
#            The hour of an average day (`s4_h24`, `m12_h24`, `wd7_h24`,
#            `w52_h24`) is `HOUR` too: one hour, with the days it stands for
#            in `weight`, and no source.
#
# In both `share` is taken from the catalog as it is and `weight` is
# `1 / sum(share)`: 1 for a calendar that covers the year. A sample records
# the calendar it was drawn from in `@misc$sample_of`, by name: the source is
# shipped in this list, so the object itself is not stored with the sample.
#
# Vocabulary note: seasons are WIN/SPR/SUM/FAL in calendar order, with
# DAY-PROPORTIONAL shares (90/92/92/91 days).

.ts_full <- c("m12", "m12a", "q4", "s4", "s4_h24", "m12_h24",
              "wd7_h24", "w52_h24",
              "d365", "d365_h24",
              # season x daypart
              "s4_hp3")
.ts_samples <- c("m12_subset_q1", "d365_h24_1dps")
.ts_average <- c("s4_h24", "m12_h24", "wd7_h24", "w52_h24")
.ts_blocks <- "s4_hp3"

if (requireNamespace("timescales", quietly = TRUE)) {
  .ts_ver <- as.character(utils::packageVersion("timescales"))

  # `tokens`: the token of each timeframe, for a sample whose labels fit
  # several vocabularies; by default those the timescales calendar records,
  # and failing that the ones newCalendar() reads off the labels.
  # `source`: the energyRt calendar a sample was drawn from.
  # `form`: "own" takes the catalog's rows as they are; "average" states an
  # average day as single hours with the days in `weight`; "blocks" states
  # blocks of hours in units of one hour, with `width` and `weight`.
  ts_bridge <- function(cal, name, desc = "", tokens = NULL, source = NULL,
                        form = "own") {
    lv  <- as.data.frame(timescales::calendar_leaftable(cal))
    tfs <- timescales::calendar_timeframes(cal)
    ord <- do.call(order, lapply(tfs, function(tf) {
      match(as.character(lv[[tf]]),
            timescales::calendar_timeslices(cal, tf))
    }))
    lv <- lv[ord, , drop = FALSE]
    if (is.null(tokens)) {
      tokens <- tryCatch(as.list(summary(cal)$tokens),
                         error = function(e) NULL)
    }
    lv$ANNUAL <- "ANNUAL"
    units <- NULL
    hours_tf <- intersect(c("HOUR", "DAYHOUR"), tfs)
    fin <- tfs[length(tfs)]
    # the hours each row stands for in the year, whichever way the catalog
    # states them: as the share alone, or as share x width x weight
    one <- function(v) if (is.null(v)) 1 else as.numeric(v)
    total <- if (abs(sum(lv$share) - 1) < 1e-9 || !is.null(source)) {
      lv$share * 8760
    } else {
      lv$share * one(lv[["width"]]) * one(lv[["weight"]]) * 8760
    }
    if (form == "average") {
      # an hour of an average day: one hour, repeated on the days it stands
      # for
      stopifnot(length(hours_tf) == 1L, identical(fin, hours_tf),
                is.null(source), abs(sum(total) - 8760) < 1e-6)
      names(lv)[names(lv) == fin] <- "HOUR"
      if (!is.null(tokens)) names(tokens)[names(tokens) == fin] <- "HOUR"
      tfs[length(tfs)] <- "HOUR"
      lv$share <- 1 / 8760
      lv$width <- 1
      lv$weight <- total
      yf <- nrow(lv) / 8760
      desc <- gsub("representative", "averaged",
                   gsub("DAYHOUR", "HOUR", desc, fixed = TRUE), fixed = TRUE)
    } else if (form == "blocks") {
      # blocks of a day are the timeframe HOUR: the share is one hour,
      # `width` the hours of the block in one day and `weight` the days of
      # the parent. The day block is one piece, so the order within a day is
      # DAY, PEAK, NIGHT.
      stopifnot(is.null(source), length(tfs) == 2L,
                abs(sum(total) - 8760) < 1e-6)
      par <- as.character(lv[[tfs[1L]]])
      days <- as.numeric(tapply(total, factor(par, unique(par)), sum))[
        match(par, unique(par))] / 24
      blk <- sub("^.*_", "", as.character(lv[[fin]]))
      stopifnot(setequal(blk, c("DAY", "PEAK", "NIGHT")))
      # The blocks: DAY h06..h16 (11 hours), PEAK h17..h20 (4), NIGHT
      # h21..h05 (9). A catalog that still holds hour 21 in DAY (12 / 4 / 8)
      # is brought to that; one that already gives 11 / 4 / 9 is taken as it
      # is.
      .hp_new <- c(DAY = 11, PEAK = 4, NIGHT = 9)
      .hp_old <- c(DAY = 12, PEAK = 4, NIGHT = 8)
      wd <- total / days
      # A block width is a COUNT of hours, so it is TAKEN from the intended
      # widths rather than kept as the quotient: `total / days` lands on
      # 3.9999999999999996 for PEAK and 8.9999999999999982 for NIGHT, and a
      # width that is not exactly 4 fails every `==` and makes `unique()`
      # report two values where there is one. A catalog that still holds hour
      # 21 in DAY (12 / 4 / 8) is brought to 11 / 4 / 9 by the same step.
      stopifnot(all(abs(wd - .hp_new[blk]) < 1e-6) ||
                  all(abs(wd - .hp_old[blk]) < 1e-6))
      wd <- unname(.hp_new[blk])
      lv$share <- 1 / 8760
      lv$width <- wd
      lv$weight <- days
      lv <- lv[order(match(par, unique(par)),
                     match(blk, c("DAY", "PEAK", "NIGHT"))), , drop = FALSE]
      yf <- sum(lv$share * lv$width)
      names(lv)[names(lv) == fin] <- "HOUR"
      if (!is.null(tokens)) names(tokens)[names(tokens) == fin] <- "HOUR"
      tfs[length(tfs)] <- "HOUR"
      desc <- gsub(paste0("/", fin), "/HOUR", desc, fixed = TRUE)
    } else {
      yf <- sum(lv$share * one(lv[["width"]]))
      lv$weight <- 1 / yf
    }
    tt <- data.table::as.data.table(
      lv[, c("ANNUAL", tfs, "share", "weight", intersect("width", names(lv)))]
    )
    smry <- summary(cal)
    ys <- smry$year_start
    if (is.null(ys)) ys <- list(month = 1L, day = 1L)
    uo <- smry$utc_offset_minutes
    if (is.null(uo)) uo <- 0L
    out <- newCalendar(name = name, desc = desc, timetable = tt,
                       year_fraction = yf,
                       year_start = ys, utc_offset_minutes = uo,
                       tokens = tokens[intersect(names(tokens), tfs)],
                       units = units)
    if (!is.null(source)) {
      stopifnot(methods::is(source, "calendar"), yf < 1,
                all(tt[[tfs[length(tfs)]]] %in%
                      source@timetable[[source@default_timeframe]]))
      out@misc$sample_of <- list(name = source@name,
                                 id = .calendar_id(source))
    }
    out
  }

  .ts_cat <- timescales::calendar_catalog()
  ts_desc <- function(id) {
    paste0(.ts_cat$desc[match(id, .ts_cat$id)],
           " (timescales ", .ts_ver, ")")
  }

  for (id in .ts_full) {
    en_calendars[[id]] <- ts_bridge(
      timescales::calendar(id), name = id, desc = ts_desc(id),
      form = if (id %in% .ts_average) "average" else
        if (id %in% .ts_blocks) "blocks" else "own")
  }

  # Sampled designs: timescales::filter_calendar keeps shares UNnormalized,
  # so year_fraction = sum(share) carries over -- the documented sampled-
  # calendar contract (never rebuild a subset with make_timetable()).
  # Retired here as well as skipped above: the list is seeded from the
  # previously shipped data/en_calendars.rda, so dropping the construction alone
  # would carry the old entries forward.
  en_calendars[c("s4_h24_subset_2seasons", "m12_h24_subset_4months")] <- NULL

  # `s4_h24_subset_2seasons` and `m12_h24_subset_4months` are NOT shipped.
  # `m12_subset_q1` stays as the sample of a coarse calendar.
  en_calendars[["m12_subset_q1"]] <- ts_bridge(
    timescales::filter_calendar(timescales::calendar("m12"),
                                "MONTH", c("m01", "m02", "m03")),
    name = "m12_subset_q1",
    desc = paste0("m12 sampled to Jan-Mar; year_fraction = 90/365 ",
                  "(timescales ", .ts_ver, ")"),
    tokens = en_calendars[["m12"]]@tokens,
    source = en_calendars[["m12"]]
  )

  en_calendars[["d365_h24_1dps"]] <- ts_bridge(
    timescales::filter_calendar(timescales::calendar("d365_h24"),
                                "YDAY", c("d015", "d105", "d196", "d288")),
    name = "d365_h24_1dps",
    desc = paste0("d365_h24 sampled to one day per season (d015/d105/",
                  "d196/d288); year_fraction = the four days' share ",
                  "(timescales ", .ts_ver, ")"),
    tokens = en_calendars[["d365_h24"]]@tokens,
    source = en_calendars[["d365_h24"]]
  )

  # Non-collision pins for the SKIPPED catalog ids: the shipped d365 /
  # d365_h24 entries are label-identical to the timescales designs, so
  # importing them would change nothing but the desc.
  stopifnot(
    setequal(en_calendars$d365@timeframes$YDAY,
             timescales::calendar_timeslices(timescales::calendar("d365"))),
    setequal(en_calendars$d365_h24@timeframes$HOUR,
             timescales::calendar_timeslices(
               timescales::calendar("d365_h24")))
  )
} else {
  # NON-DESTRUCTIVE fallback, mirroring the IDEEA block: carry the
  # previously shipped timescales imports over so a timescales-less rebuild
  # never shrinks the dataset.
  message("timescales not installed: carrying previously shipped catalog ",
          "imports over from data/en_calendars.rda.")
  .prev_ts <- new.env()
  if (file.exists("data/en_calendars.rda")) {
    load("data/en_calendars.rda", envir = .prev_ts)
  }
  for (key in setdiff(intersect(c(.ts_full, .ts_samples),
                                names(.prev_ts$en_calendars)),
                      names(en_calendars))) {
    en_calendars[[key]] <- rebuild_calendar(.prev_ts$en_calendars[[key]])
  }
}

# ── 2c. One day per month ────────────────────────────────────────────────────
# Solver working paths embed the calendar name, so the daily samples use
# compact names: 1dpm = one day per month, 1dps = one day per season,
# 3dpm = three days per month, 1wpm / 1wps = one week per month / season.
#
# The twelve days are PINNED here. They used to be read off whichever 1dpm
# entry the IDEEA import or a carried rda happened to supply, which made the
# shipped sample depend on the library the rebuild ran against.
.days_1dpm <- c("d015", "d046", "d074", "d105", "d135", "d166",
                "d196", "d227", "d258", "d288", "d319", "d349")
if (requireNamespace("timescales", quietly = TRUE)) {
  en_calendars[["d365_h24_subset_1day_per_month"]] <- NULL   # retired long name
  en_calendars[["d365_h24_1dpm"]] <- ts_bridge(
    timescales::filter_calendar(timescales::calendar("d365_h24"),
                                "YDAY", .days_1dpm),
    name = "d365_h24_1dpm",
    desc = paste0("d365_h24 sampled to one day per month (",
                  paste(.days_1dpm, collapse = "/"),
                  "); year_fraction = the twelve days' share (timescales ",
                  as.character(utils::packageVersion("timescales")), ")"),
    tokens = en_calendars[["d365_h24"]]@tokens,
    source = en_calendars[["d365_h24"]]
  )
}

# ── 2c-bis. Three days in a row per month ─────────────────────────
# 3dpm = three CONSECUTIVE days per month, the 1dpm day plus the two that
# follow it. The block is what the sample is for: storage closes its cycle
# per contiguous block (`interpolate_model()` locates the gaps from the
# source calendar), so a three-day block lets a store carry energy over 72
# hours, which a one-day sample cannot represent at all. 36 days, 864 hours.
.days_3dpm <- as.vector(vapply(.days_1dpm, function(d) {
  sprintf("d%03d", as.integer(sub("^d", "", d)) + 0:2)
}, character(3)))
if (requireNamespace("timescales", quietly = TRUE)) {
  en_calendars[["d365_h24_3dpm"]] <- ts_bridge(
    timescales::filter_calendar(timescales::calendar("d365_h24"),
                                "YDAY", .days_3dpm),
    name = "d365_h24_3dpm",
    desc = paste0("d365_h24 sampled to three days in a row per month (",
                  paste(utils::head(.days_3dpm, 3), collapse = "/"),
                  ", ...); year_fraction = the thirty-six days' share ",
                  "(timescales ",
                  as.character(utils::packageVersion("timescales")), ")"),
    tokens = en_calendars[["d365_h24"]]@tokens,
    source = en_calendars[["d365_h24"]]
  )
}

# ── 2c-ter. One week per season, one week per month ───────────────
# 1wps / 1wpm = seven CONSECUTIVE days starting at the day the daily sample
# pins, so `1dps` lies inside `1wps`, `1dpm` and `3dpm` inside `1wpm`, and
# `1wps` inside `1wpm`. 28 days (672 hours) and 84 days (2016 hours).
.week_of <- function(days) {
  as.vector(vapply(days, function(d) {
    sprintf("d%03d", as.integer(sub("^d", "", d)) + 0:6)
  }, character(7)))
}
.days_1wps <- .week_of(c("d015", "d105", "d196", "d288"))
.days_1wpm <- .week_of(.days_1dpm)
if (requireNamespace("timescales", quietly = TRUE)) {
  en_calendars[["d365_h24_1wps"]] <- ts_bridge(
    timescales::filter_calendar(timescales::calendar("d365_h24"),
                                "YDAY", .days_1wps),
    name = "d365_h24_1wps",
    desc = paste0("d365_h24 sampled to one week per season (seven days from ",
                  "d015/d105/d196/d288); year_fraction = the twenty-eight ",
                  "days' share (timescales ",
                  as.character(utils::packageVersion("timescales")), ")"),
    tokens = en_calendars[["d365_h24"]]@tokens,
    source = en_calendars[["d365_h24"]]
  )
  en_calendars[["d365_h24_1wpm"]] <- ts_bridge(
    timescales::filter_calendar(timescales::calendar("d365_h24"),
                                "YDAY", .days_1wpm),
    name = "d365_h24_1wpm",
    desc = paste0("d365_h24 sampled to one week per month (seven days from ",
                  paste(utils::head(.days_1dpm, 3), collapse = "/"),
                  ", ...); year_fraction = the eighty-four days' share ",
                  "(timescales ",
                  as.character(utils::packageVersion("timescales")), ")"),
    tokens = en_calendars[["d365_h24"]]@tokens,
    source = en_calendars[["d365_h24"]]
  )
}

# ── 2d. Months above the days of the year ────────────────────────────────────
# d365_h24 with a MONTH level between ANNUAL and YDAY (months of 28-31 days,
# an irregular calendar). The leaf timeslices and the day labels are those of
# d365_h24, so data keyed on d365_h24 fits unchanged; a commodity can then
# balance by month. The sampled twin keeps the twelve days of d365_h24_1dpm.
if (!is.null(en_calendars[["d365_h24"]])) {
  # the timetable holds timeslice names: YDAY is the day, HOUR the day's hour
  # (`d001_h00`), which stays the name of the hour under the month as well
  .tt <- as.data.frame(en_calendars[["d365_h24"]]@timetable)
  .doy <- as.integer(sub("^d", "", .tt$YDAY))
  .tt$MONTH <- sprintf("m%02d", as.integer(format(
    as.Date(.doy - 1, origin = "2025-01-01"), "%m")))
  .tt <- .tt[, c("ANNUAL", "MONTH", "YDAY", "HOUR", "share")]
  en_calendars[["m12_d365_h24"]] <- newCalendar(
    name = "m12_d365_h24",
    desc = paste0("d365_h24 with months (28-31 days) above the days of the ",
                  "year; same day and hour timeslices as d365_h24"),
    timetable = data.table::as.data.table(.tt)
  )
  if (!is.null(en_calendars[["d365_h24_1dpm"]])) {
    .days <- unique(as.character(en_calendars[["d365_h24_1dpm"]]@timetable$YDAY))
    .st <- .tt[.tt$YDAY %in% .days, ]
    en_calendars[["m12_d365_h24_1dpm"]] <- newCalendar(
      name = "m12_d365_h24_1dpm",
      desc = paste0("m12_d365_h24 sampled to the days of d365_h24_1dpm (",
                    paste(.days, collapse = "/"), ")"),
      timetable = data.table::as.data.table(.st),
      year_fraction = sum(.st$share),
      tokens = en_calendars[["m12_d365_h24"]]@tokens
    )
    en_calendars[["m12_d365_h24_1dpm"]]@misc$sample_of <- list(
      name = "m12_d365_h24", id = .calendar_id(en_calendars[["m12_d365_h24"]]))
  }
}

# ── 3. Validate & store ──────────────────────────────────────────────────────
stopifnot(
  length(en_calendars) > 0,
  all(vapply(en_calendars, methods::is, logical(1), class2 = "calendar")),
  all(vapply(en_horizons,  methods::is, logical(1), class2 = "horizon"))
)
invisible(lapply(en_calendars, validObject))

# The three numbers of every calendar: `HOUR` is one hour of the year, an
# average-day calendar carries its days in `weight`, the blocks of hours of
# `s4_hp3` are `HOUR` timeslices several hours wide, and everything else is
# one unit wide. A sample
# records the name of its source, a calendar of this list that holds the
# sample's timeslices; an average-day calendar records none.
.typical <- .ts_average
stopifnot(
  all(vapply(en_calendars[.typical], function(x) {
    tt <- x@timetable
    identical(x@default_timeframe, "HOUR") && is.null(x@misc$sample_of) &&
      all(tt$width == 1) && all(tt$weight > 7) &&
      isTRUE(all.equal(sum(tt$share * tt$weight), 1)) &&
      isTRUE(all.equal(x@year_fraction, nrow(tt) / 8760)) &&
      identical(x@units, list(HOUR = 1))
  }, logical(1))),
  identical(round(en_calendars$s4_hp3@timetable$width[1:3], 9), c(11, 4, 9)),
  all(en_calendars$s4_hp3@timetable$weight %in% c(90, 91, 92)),
  identical(en_calendars$s4_hp3@units, list(HOUR = 1)),
  identical(names(en_calendars$s4_hp3@timeframes), c("ANNUAL", "SEASON", "HOUR")),
  identical(sub("^.*_", "", en_calendars$s4_hp3@timetable$HOUR[1:3]),
            c("DAY", "PEAK", "NIGHT")),
  # every other calendar: timeslices one unit of their timeframe wide
  all(vapply(en_calendars[setdiff(names(en_calendars), "s4_hp3")], function(x) {
    all(x@timetable$width == 1)
  }, logical(1))),
  all(vapply(en_calendars, function(x) {
    isTRUE(all.equal(sum(x@timetable$share * x@timetable$width *
                           x@timetable$weight), 1))
  }, logical(1))),
  all(vapply(en_calendars, function(x) {
    if (!"HOUR" %in% names(x@timeframes)) return(is.null(x@units[["HOUR"]]))
    identical(x@units[["HOUR"]], 1) &&
      isTRUE(all.equal(range(x@timetable$share) * 8760, c(1, 1)))
  }, logical(1))),
  all(vapply(en_calendars, function(x) {
    if (is.null(x@misc$sample_of)) {
      return(x@year_fraction > 1 - 1e-9 || x@name %in% c(.typical, "s4_hp3"))
    }
    rec <- x@misc$sample_of
    src <- en_calendars[[rec$name]]
    identical(names(rec), c("name", "id")) && methods::is(src, "calendar") &&
      identical(rec$id, .calendar_id(src)) &&
      is.null(src@misc$sample_of) &&
      all(x@timetable[[x@default_timeframe]] %in%
            src@timetable[[src@default_timeframe]])
  }, logical(1)))
)
invisible(lapply(en_horizons,  validObject))

message("calendars: ", paste(names(en_calendars), collapse = ", "))
message("horizons:  ", paste(names(en_horizons),  collapse = ", "))

# shipped under the `en_` prefix: `timescales` ships its own catalogue as
# `ts_calendars`, and before the prefixes both were `calendars`, so whichever
# package was attached second decided what the bare name meant
usethis::use_data(en_calendars, en_horizons, overwrite = TRUE, compress = "xz")
