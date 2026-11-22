## data-raw/calendars.R
## Recreate the package's example time-structure data:
##   data/calendars.rda  — named list of `calendar` objects
##   data/horizons.rda   — named list of `horizon` objects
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

calendars <- list()

calendars[["annual"]] <- newCalendar(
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
horizons <- list()

.hz <- function(start, mid, end, name, desc) {
  newHorizon(intervals = data.frame(start = start, mid = mid, end = end),
             name = name, desc = desc)
}

horizons[["Y2020_2060_by_5"]] <- .hz(
  start = c(2020, 2021, 2026, 2031, 2036, 2041, 2046, 2051, 2056),
  mid   = c(2020, 2025, 2030, 2035, 2040, 2045, 2050, 2055, 2060),
  end   = c(2020, 2025, 2030, 2035, 2040, 2045, 2050, 2055, 2060),
  name = "Y2020_2060_by_5", desc = "2020 to 2060 by 5 years")

horizons[["Y2020_2060_by_10"]] <- .hz(
  start = c(2020, 2021, 2026, 2036, 2046, 2056),
  mid   = c(2020, 2025, 2035, 2045, 2055, 2060),
  end   = c(2020, 2025, 2035, 2045, 2055, 2060),
  name = "Y2020_2060_by_10", desc = "2020 to 2060 by 10 years")

for (.y in c(2020, 2030, 2040, 2050, 2060, 2070)) {
  .n <- paste0("Y", .y)
  horizons[[.n]] <- newHorizon(.y, name = .n,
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
#   DAYHOUR  the hour of a typical day (`s4_h24`, `m12_h24`, `wd7_h24`,
#            `w52_h24`): a coarse calendar, each member with the share of the
#            block of hours it stands for, weight 1, `year_fraction` 1.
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

if (requireNamespace("timescales", quietly = TRUE)) {
  .ts_ver <- as.character(utils::packageVersion("timescales"))

  # `tokens`: the token of each timeframe, for a sample whose labels fit
  # several vocabularies; by default those the timescales calendar records,
  # and failing that the ones newCalendar() reads off the labels.
  # `source`: the energyRt calendar a sample was drawn from.
  ts_bridge <- function(cal, name, desc = "", tokens = NULL, source = NULL) {
    lv  <- as.data.frame(timescales::calendar_leaftable(cal))
    tfs <- timescales::calendar_timeframes(cal)
    ord <- do.call(order, lapply(tfs, function(tf) {
      match(as.character(lv[[tf]]),
            timescales::calendar_timeslices(cal, tf))
    }))
    lv <- lv[ord, , drop = FALSE]
    lv$ANNUAL <- "ANNUAL"
    yf <- sum(lv$share)
    if ("DAYHOUR" %in% tfs && is.null(source)) {
      # a typical-day calendar covers the year
      stopifnot(abs(yf - 1) < 1e-9)
      yf <- 1
    }
    lv$weight <- 1 / yf
    tt <- data.table::as.data.table(
      lv[, c("ANNUAL", tfs, "share", "weight")]
    )
    if (is.null(tokens)) {
      tokens <- tryCatch(as.list(summary(cal)$tokens),
                         error = function(e) NULL)
    }
    smry <- summary(cal)
    ys <- smry$year_start
    if (is.null(ys)) ys <- list(month = 1L, day = 1L)
    uo <- smry$utc_offset_minutes
    if (is.null(uo)) uo <- 0L
    out <- newCalendar(name = name, desc = desc, timetable = tt,
                       year_fraction = yf,
                       year_start = ys, utc_offset_minutes = uo,
                       tokens = tokens[intersect(names(tokens), tfs)])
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
    calendars[[id]] <- ts_bridge(timescales::calendar(id),
                                 name = id, desc = ts_desc(id))
  }

  # Sampled designs: timescales::filter_calendar keeps shares UNnormalized,
  # so year_fraction = sum(share) carries over -- the documented sampled-
  # calendar contract (never rebuild a subset with make_timetable()).
  # Retired here as well as skipped above: the list is seeded from the
  # previously shipped data/calendars.rda, so dropping the construction alone
  # would carry the old entries forward.
  calendars[c("s4_h24_subset_2seasons", "m12_h24_subset_4months")] <- NULL

  # `s4_h24_subset_2seasons` and `m12_h24_subset_4months` are NOT shipped.
  # `m12_subset_q1` stays as the sample of a coarse calendar.
  calendars[["m12_subset_q1"]] <- ts_bridge(
    timescales::filter_calendar(timescales::calendar("m12"),
                                "MONTH", c("m01", "m02", "m03")),
    name = "m12_subset_q1",
    desc = paste0("m12 sampled to Jan-Mar; year_fraction = 90/365 ",
                  "(timescales ", .ts_ver, ")"),
    tokens = calendars[["m12"]]@tokens,
    source = calendars[["m12"]]
  )

  calendars[["d365_h24_1dps"]] <- ts_bridge(
    timescales::filter_calendar(timescales::calendar("d365_h24"),
                                "YDAY", c("d015", "d105", "d196", "d288")),
    name = "d365_h24_1dps",
    desc = paste0("d365_h24 sampled to one day per season (d015/d105/",
                  "d196/d288); year_fraction = the four days' share ",
                  "(timescales ", .ts_ver, ")"),
    tokens = calendars[["d365_h24"]]@tokens,
    source = calendars[["d365_h24"]]
  )

  # Non-collision pins for the SKIPPED catalog ids: the shipped d365 /
  # d365_h24 entries are label-identical to the timescales designs, so
  # importing them would change nothing but the desc.
  stopifnot(
    setequal(calendars$d365@timeframes$YDAY,
             timescales::calendar_timeslices(timescales::calendar("d365"))),
    setequal(calendars$d365_h24@timeframes$HOUR,
             timescales::calendar_timeslices(
               timescales::calendar("d365_h24")))
  )
} else {
  # NON-DESTRUCTIVE fallback, mirroring the IDEEA block: carry the
  # previously shipped timescales imports over so a timescales-less rebuild
  # never shrinks the dataset.
  message("timescales not installed: carrying previously shipped catalog ",
          "imports over from data/calendars.rda.")
  .prev_ts <- new.env()
  if (file.exists("data/calendars.rda")) {
    load("data/calendars.rda", envir = .prev_ts)
  }
  for (key in setdiff(intersect(c(.ts_full, .ts_samples),
                                names(.prev_ts$calendars)),
                      names(calendars))) {
    calendars[[key]] <- rebuild_calendar(.prev_ts$calendars[[key]])
  }
}

# ── 2c. One day per month ────────────────────────────────────────────────────
# Solver working paths embed the calendar name, so the daily samples use
# compact names: 1dpm = one day per month, 1dps = one day per season.
#
# The twelve days are PINNED here. They used to be read off whichever 1dpm
# entry the IDEEA import or a carried rda happened to supply, which made the
# shipped sample depend on the library the rebuild ran against.
.days_1dpm <- c("d015", "d046", "d074", "d105", "d135", "d166",
                "d196", "d227", "d258", "d288", "d319", "d349")
if (requireNamespace("timescales", quietly = TRUE)) {
  calendars[["d365_h24_subset_1day_per_month"]] <- NULL   # retired long name
  calendars[["d365_h24_1dpm"]] <- ts_bridge(
    timescales::filter_calendar(timescales::calendar("d365_h24"),
                                "YDAY", .days_1dpm),
    name = "d365_h24_1dpm",
    desc = paste0("d365_h24 sampled to one day per month (",
                  paste(.days_1dpm, collapse = "/"),
                  "); year_fraction = the twelve days' share (timescales ",
                  as.character(utils::packageVersion("timescales")), ")"),
    tokens = calendars[["d365_h24"]]@tokens,
    source = calendars[["d365_h24"]]
  )
}

# ── 2d. Months above the days of the year ────────────────────────────────────
# d365_h24 with a MONTH level between ANNUAL and YDAY (months of 28-31 days,
# an irregular calendar). The leaf timeslices and the day labels are those of
# d365_h24, so data keyed on d365_h24 fits unchanged; a commodity can then
# balance by month. The sampled twin keeps the twelve days of d365_h24_1dpm.
if (!is.null(calendars[["d365_h24"]])) {
  # the timetable holds timeslice names: YDAY is the day, HOUR the day's hour
  # (`d001_h00`), which stays the name of the hour under the month as well
  .tt <- as.data.frame(calendars[["d365_h24"]]@timetable)
  .doy <- as.integer(sub("^d", "", .tt$YDAY))
  .tt$MONTH <- sprintf("m%02d", as.integer(format(
    as.Date(.doy - 1, origin = "2025-01-01"), "%m")))
  .tt <- .tt[, c("ANNUAL", "MONTH", "YDAY", "HOUR", "share")]
  calendars[["m12_d365_h24"]] <- newCalendar(
    name = "m12_d365_h24",
    desc = paste0("d365_h24 with months (28-31 days) above the days of the ",
                  "year; same day and hour timeslices as d365_h24"),
    timetable = data.table::as.data.table(.tt)
  )
  if (!is.null(calendars[["d365_h24_1dpm"]])) {
    .days <- unique(as.character(calendars[["d365_h24_1dpm"]]@timetable$YDAY))
    .st <- .tt[.tt$YDAY %in% .days, ]
    calendars[["m12_d365_h24_1dpm"]] <- newCalendar(
      name = "m12_d365_h24_1dpm",
      desc = paste0("m12_d365_h24 sampled to the days of d365_h24_1dpm (",
                    paste(.days, collapse = "/"), ")"),
      timetable = data.table::as.data.table(.st),
      year_fraction = sum(.st$share),
      tokens = calendars[["m12_d365_h24"]]@tokens
    )
    calendars[["m12_d365_h24_1dpm"]]@misc$sample_of <- list(
      name = "m12_d365_h24", id = .calendar_id(calendars[["m12_d365_h24"]]))
  }
}

# ── 3. Validate & store ──────────────────────────────────────────────────────
stopifnot(
  length(calendars) > 0,
  all(vapply(calendars, methods::is, logical(1), class2 = "calendar")),
  all(vapply(horizons,  methods::is, logical(1), class2 = "horizon"))
)
invisible(lapply(calendars, validObject))

# HOUR is a real hour and DAYHOUR a block of them; a sample records the name
# of its source, a calendar of this list that covers the year and holds the
# sample's timeslices
.typical <- c("s4_h24", "m12_h24", "wd7_h24", "w52_h24")
stopifnot(
  all(vapply(calendars[.typical], function(x) {
    identical(x@default_timeframe, "DAYHOUR") && x@year_fraction == 1 &&
      all(x@timetable$weight == 1) && !"HOUR" %in% names(x@timeframes)
  }, logical(1))),
  all(vapply(calendars, function(x) {
    !"HOUR" %in% names(x@timeframes) ||
      isTRUE(all.equal(range(x@timetable$share) * 8760, c(1, 1)))
  }, logical(1))),
  all(vapply(calendars, function(x) {
    if (x@year_fraction > 1 - 1e-9) return(is.null(x@misc$sample_of))
    rec <- x@misc$sample_of
    src <- calendars[[rec$name]]
    identical(names(rec), c("name", "id")) && methods::is(src, "calendar") &&
      identical(rec$id, .calendar_id(src)) &&
      src@year_fraction > 1 - 1e-9 &&
      all(x@timetable[[x@default_timeframe]] %in%
            src@timetable[[src@default_timeframe]])
  }, logical(1)))
)
invisible(lapply(horizons,  validObject))

message("calendars: ", paste(names(calendars), collapse = ", "))
message("horizons:  ", paste(names(horizons),  collapse = ", "))

usethis::use_data(calendars, horizons, overwrite = TRUE, compress = "xz")
