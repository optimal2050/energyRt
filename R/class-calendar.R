# calendar-class ####
#' An S4 class to represent sub-annual time resolution structure.
#'
#' @name class-calendar
#'
#' @description
#' Sub-annual time resolution is represented by nested, named
#' time-frames and time-timeslices.
#'
#' @details
#' The `timetable` has one row per timeslice of the finest timeframe and one
#' column per timeframe. Each timeframe column holds the name of the timeslice
#' the row belongs to at that timeframe, the same names as in `timeframes`:
#' for months above hours a row reads `ANNUAL = "ANNUAL"`, `MONTH = "m01"`,
#' `HOUR = "m01_h00"`. The finest timeframe column names the rows, so there is
#' no separate `timeslice` column. Three numbers follow:
#'
#' * `share`: the length of ONE UNIT of the timeslice's timeframe, as a
#'   fraction of the year. For a timeslice counted in hours it is one hour,
#'   1/8760; for a month, a season, a day it is that timeslice's own length.
#' * `width`: how long the timeslice is on the time axis, in those units. 1
#'   by default; any value above zero.
#' * `weight`: how many times the timeslice repeats in the year, which is
#'   also the multiplicity of a sample. 1 by default (1 / `year_fraction` for
#'   a calendar that enumerates part of the year). Zero leaves the timeslice
#'   out; a negative weight is refused.
#'
#' The hours a timeslice stands for are `share` x `width` x `weight` x 8760,
#' and one step of the model is `share` x `width`: that product is what the
#' model takes as the length of the timeslice (`pTimesliceShare`), with the
#' weight beside it (`pTimesliceWeight`). Over the timeslices of positive
#' weight `share` x `width` x `weight` sums to 1.
#'
#' `units` declares, per timeframe, the length of one unit in hours
#' (`list(HOUR = 1)`). A timeframe that is listed is counted in those units:
#' the share of each of its timeslices is the unit. A timeframe that is not
#' listed is its own unit: the share is the length of the timeslice. A
#' timeframe named `HOUR` is in hours whether it is listed or not, so the
#' share of an `HOUR` timeslice is one hour of the year in every calendar;
#' its width may be above 1.
#'
#' A full hourly calendar (`d365_h24`) holds every hour with weight 1. A
#' sample of it (`d365_h24_1dps`) keeps real hours and scales them to the year
#' with `weight`. An averaged calendar (`s4_h24`) holds the hours of an
#' average day, each one hour with the days it stands for in `weight`.
#' `s4_hp3` cuts the day into blocks of hours: `HOUR` timeslices with the
#' share of one hour, the hours of a block in
#' `width` and the days of the season in `weight`. The numbers do not tell an
#' averaged calendar from a sample: a sample records the calendar it was drawn
#' from in `misc$sample_of` (the `name` and `id` of the source, and the source
#' `calendar` itself only when it is not one of the shipped [en_calendars]), or
#' holds timeslices of zero weight. A calendar with neither covers the year
#' and has no gaps.
#'
#' The label of a timeslice inside its parent (`h00` for `m01_h00`) is not
#' stored. It is the timeslice name without the leading part shared with the
#' parent's name, and `tokens` records which `timescales` vocabulary the labels
#' of a timeframe come from.
#'
#' A calendar saved by an earlier version is brought to this form by
#' [upgrade_model_calendar()].
#'
#' @md
#' @slot name `r get_slot_doc("calendar", "name")`
#' @slot desc `r get_slot_doc("calendar", "desc")`
#' @slot timeframes `r get_slot_doc("calendar", "timeframes")`
#' @slot tokens `r get_slot_doc("calendar", "tokens")`
#' @slot units `r get_slot_doc("calendar", "units")`
#' @slot year_fraction `r get_slot_doc("calendar", "year_fraction")`
#' @slot year_start `r get_slot_doc("calendar", "year_start")`
#' @slot utc_offset_minutes `r get_slot_doc("calendar", "utc_offset_minutes")`
#' @slot timetable `r get_slot_doc("calendar", "timetable")`
#' @slot timeslice_share `r get_slot_doc("calendar", "timeslice_share")`
#' @slot default_timeframe `r get_slot_doc("calendar", "default_timeframe")`
#' @slot timeframe_rank `r get_slot_doc("calendar", "timeframe_rank")`
#' @slot timeslices_in_frame `r get_slot_doc("calendar", "timeslices_in_frame")`
#' @slot timeslice_family `r get_slot_doc("calendar", "timeslice_family")`
#' @slot timeslice_ancestry `r get_slot_doc("calendar", "timeslice_ancestry")`
#' @slot next_in_timeframe `r get_slot_doc("calendar", "next_in_timeframe")`
#' @slot next_in_year `r get_slot_doc("calendar", "next_in_year")`
#' @slot misc `r get_slot_doc("calendar", "misc")`
#'
#' @include generics.R
#' @rdname class-calendar
#' @export
setClass("calendar",
  representation(
    name = "character",
    desc = "character",
    timeframes = "list",
    tokens = "list",
    units = "list",
    year_fraction = "numeric",
    year_start = "list",
    utc_offset_minutes = "integer",
    timetable = "data.frame",
    timeslice_share = "data.frame",
    default_timeframe = "character",
    timeframe_rank = "integer",
    timeslices_in_frame = "integer",
    timeslice_family = "data.frame",
    timeslice_ancestry = "data.frame",
    next_in_timeframe = "data.frame",
    next_in_year = "data.frame",
    misc = "list"
  ),
  prototype(
    name = character(),
    desc = character(),
    timeframes = list(), # Timeslices set by level
    tokens = list(), # timescales token by timeframe
    units = list(), # hours of one unit, by timeframe
    year_fraction = as.numeric(1),
    year_start = list(month = 1L, day = 1L),
    utc_offset_minutes = 0L,
    timetable = data.frame(stringsAsFactors = FALSE),
    timeslice_share = data.frame(
      timeslice = character(),
      share = numeric(),
      weight = numeric(),
      stringsAsFactors = FALSE
    ),
    timeslices_in_frame = integer(),
    timeslice_family = data.frame(
      parent = character(),
      child = character(),
      stringsAsFactors = FALSE
    ),
    timeslice_ancestry = data.frame(
      parent = character(),
      child = character(),
      stringsAsFactors = FALSE
    ),
    default_timeframe = character(),
    timeframe_rank = c("ANNUAL" = 1L),
    next_in_timeframe = data.frame(
      timeslice = character(),
      timeslicep = character()
    ),
    next_in_year = data.frame(
      timeslice = character(),
      timeslicep = character()
    ),
    misc = list()
  ),
  S3methods = FALSE
)

setMethod("initialize", "calendar", function(.Object, ...) {
  .refuse_initialize_dots("calendar", "newCalendar", ...)
  .Object
})


#' Create timetable of time-timeslices from given structure as a list
#'
#' @param struct named list of timeframes with sets of timeslices and optional shares of every timeslice or frame in the nest
#' @param warn logical, if TRUE, warning will be issued if `ANNUAL` level does not exists in the given structure. The level will be auto-created to complete the time-structure.
#' @param year_fraction `r get_slot_doc("calendar", "year_fraction")`
#'
#' @return A data.frame in the layout a calendar stores: one column per
#'   timeframe holding the timeslice names of that timeframe, then `share`,
#'   `weight` and `width` (1). The finest timeframe column names the rows.
#' @order 2
#' @export
#' @rdname calendar
#'
#' @examples
#' make_timetable()
#' make_timetable(list("SEASON" = c("WINTER", "SUMMER")))
#' make_timetable(list("SEASON" = c("WINTER" = .6, "SUMMER" = .4)))
#' make_timetable(list(
#'   "SEASON" = list(
#'     "WINTER" = list(.3, DAY = c("MORNING", "EVENING")),
#'     "SUMMER" = list(.7, DAY = c("MORNING", "EVENING"))
#'   )
#' ))
#'
#' make_timetable(list(
#'   "SEASON" = list("WINTER" = .3, "SUMMER" = .7),
#'   "DAY" = c("MORNING", "EVENING")
#' ))
#'
make_timetable <- function(struct = list(ANNUAL = "ANNUAL"),
                           year_fraction = 1, warn = FALSE) {
  # class and content check
  if (inherits(struct, "list")) {
    # check/add ANNUAL
    if (is.null(struct$ANNUAL)) {
      if (warn) warning("Adding `ANNUAL` level to timeframes")
      struct <- c(ANNUAL = "ANNUAL", struct)
    }
  } else {
    stop(
      "`struct` should be a named nested list with timeframes and timeslices ",
      "(see examples)"
    )
  }
  # check for duplicates
  nms <- names(struct)
  if (anyDuplicated(nms)) {
    stop(paste('duplicated timeslice levels: "',
      paste(unique(nms[duplicated(nms)]), collapse = '", "'),
      '"',
      sep = ""
    ))
  }
  # create timetable
  dtf <- data.table(share = numeric(), stringsAsFactors = FALSE)
  if (length(struct) == 1 && is.character(struct[[1]]) && length(struct[[1]]) == 1) {
    dtf <- data.table(
      share = year_fraction,
      ANNUAL = struct[[1]],
      stringsAsFactors = FALSE
    )
    if (!is.null(names(struct))) colnames(dtf)[2] <- names(struct)[1]
  } else {
    dtf <- .timeslice_constructor(dtf, struct)
    if (year_fraction != 1) dtf$share <- dtf$share * year_fraction
  }
  setcolorder(dtf, c(2:ncol(dtf)))
  if (abs(sum(dtf$share) - year_fraction) < 1e-10) {
    dtf$share <- (dtf$share / sum(dtf$share) * year_fraction)
  }

  x <- select(dtf, if_else(ncol(dtf) > 2, 2, 1):share, -share) |>
    tidyr::unite(timeslice)
  dtf <- mutate(dtf, timeslice = x$timeslice, .before = "share")
  .check_timetable(dtf, year_fraction = year_fraction) # check validity
  dtf <- dplyr::arrange(dtf, across(1:timeslice))
  dtf$weight <- 1./year_fraction
  .timetable_width(.timetable_nested(dtf))
}


#' Generate a new calendar object from
#'
#' @name newCalendar
#'
#'
#' @param name `r get_slot_doc("calendar", "name")`
#' @param desc `r get_slot_doc("calendar", "desc")`
#' @param timetable `r get_slot_doc("calendar", "timetable")`
#' @param year_fraction `r get_slot_doc("calendar", "year_fraction")`
#' @param year_start `r get_slot_doc("calendar", "year_start")`
#' @param utc_offset_minutes `r get_slot_doc("calendar", "utc_offset_minutes")`
#' @param default_timeframe `r get_slot_doc("calendar", "default_timeframe")`
#' @param misc `r get_slot_doc("calendar", "misc")`
#' @param tokens optional named list or character vector giving the
#'   `timescales` token of timeframes, e.g. `c(MONTH = "m12", HOUR = "h24")`.
#'   By default the token of each timeframe is read off its labels: the token
#'   whose vocabulary equals them, else the smallest one that contains them.
#'   Worth giving for a sample, whose labels fit several vocabularies.
#' @param units optional named list or numeric vector: the length of one unit
#'   of a timeframe in hours, e.g. `list(HOUR = 1, MONTH = 1)`. See the
#'   section Units and HOUR.
#' @param ... ignored
#'
#' @rdname newCalendar
#' @return an object of class `calendar` with the specified structure.
#'
#' @description
#' Calendars are defined by the structure of timeframes and time-timeslices
#' with shares of time in a year. The structure is represented by a
#' `timetable` data.frame with levels of timeframes in the named columns,
#' and names of individual time-timeslices in every timeframe.
#' The number of rows in `timetable` is equal to the total number
#' of time-timeslices on the lowest level.
#' Every timeframe is a set of timeslices ("timeslices") - a named fragment
#' of time with a year-share. Timeframes have nested structure.
#' A parent may have any number of children, so a level can be irregular
#' (months of 28-31 days above the days of the year). Each timeslice is named
#' by the shortest trailing part of its path of labels that is unique (a day
#' numbered through the year keeps its own label under a month; an hour needs
#' its day).
#'
#' The `timetable` argument is accepted in two layouts, and the calendar
#' stores the first:
#' * timeslice names: each timeframe column holds the name of the timeslice of
#'   the row at that timeframe (`MONTH = "m01"`, `HOUR = "m01_h00"`), and the
#'   finest timeframe column names the rows. This is what [make_timetable()]
#'   returns and what `@timetable` holds.
#' * labels: each timeframe column holds the label of the row inside its
#'   parent (`MONTH = "m01"`, `HOUR = "h00"`, repeated under every month), with
#'   an optional `timeslice` column naming the timeslices of the lowest level.
#'   The timeslice names are composed from the labels and the `timeslice`
#'   column is dropped.
#'
#' @section Share, width and weight:
#' Three numbers describe a row of the timetable.
#'
#' * `share`: the length of ONE UNIT of the timeslice's timeframe, as a
#'   fraction of the year. For a timeslice counted in hours it is one hour,
#'   1/8760; for a month, a season, a day it is that timeslice's own length.
#' * `width`: how long the timeslice is on the time axis, in those units. 1
#'   by default; any value above zero.
#' * `weight`: how many times the timeslice repeats in the year, which is
#'   also the multiplicity of a sample. 1 by default (1 / `year_fraction` for
#'   a calendar that enumerates part of the year). Zero leaves the timeslice
#'   out; a negative weight is refused.
#'
#' The hours a timeslice stands for are `share` x `width` x `weight` x 8760,
#' and one step of the model is `share` x `width`: that product is what the
#' model takes as the length of the timeslice (`pTimesliceShare`), with the
#' weight beside it (`pTimesliceWeight`). Over the timeslices of positive
#' weight `share` x `width` x `weight` sums to 1.
#'
#' A month is `share = 744/8760, width = 1`, or `share = 1/8760, width = 744`
#' with `units = list(MONTH = 1)`: the two are the same timeslice for the
#' model. When `weight` is absent it is 1 / `year_fraction`; declared weights
#' that do not annualise are scaled, with a warning. A calendar whose
#' timetable holds timeslices of zero weight is used as the sample that keeps
#' the others (see [sample_calendar()]): data declared on the timeslices left
#' out is accepted and ignored.
#'
#' @section Units and HOUR:
#' `units` gives the length of one unit of a timeframe in hours. The share of
#' every timeslice of a finest timeframe that is listed must be that unit; a
#' share that is not is an error naming the timeslices. A timeframe named
#' `HOUR` always has the unit of one hour: the share of each of its
#' timeslices is one hour of the year, 1/8760 (1/8784 in a year of 366 days),
#' in a full hourly calendar, in a sample of one and in an averaged calendar
#' alike. Its width may be above 1: a block of hours is an `HOUR` timeslice
#' several hours wide. The hours of an average day are declared with the
#' one-hour share and the days they stand for in `weight`, a block of hours
#' with its hours in `width` as well:
#' `data.frame(SEASON = "WIN", HOUR = "h00", share = 1/8760, weight = 90)`,
#' `data.frame(SEASON = "WIN", HOUR = "DAY", share = 1/8760, width = 11, weight = 90)`.
#' [make_timetable()] divides the year among the timeslices it is given, so
#' it does not build such a table; a timeframe named `HOUR` whose timeslices
#' it would give a longer share is refused. An hour of the day is read off an
#' `HOUR` timeslice only where it is 1 wide.
#'
#' \describe{
#'   \item{ANNUAL}{character, annual, the top level of timeframes}
#'   \item{TIMEFRAME2}{character, (optional) first subannual level of timeframes}
#'   \item{TIMEFRAME3}{character, (optional) second subannual level of timeframes}
#'   \item{...}{character, (optional) further subannual levels of timeframes}
#'   \item{timeslice}{character, (optional, labels layout only) names of the timeslices of the lowest level of timeframes, used when they name every row uniquely. If not specified, they are composed with the formula: `{TIMESLICE2}_{TIMESLICE3}...`}
#'   \item{share}{numeric, the length of one unit of the row's timeframe as a fraction of the year}
#'   \item{weight}{numeric, (optional) the number of times the row repeats in the year; zero leaves it out}
#'   \item{width}{numeric, (optional) the length of the row in units of its timeframe, 1 by default}
#' }
#'
#' @order 1
#' @export
#'
#' @examples
#' newCalendar()
newCalendar <- function(
    name = "",
    desc = "",
    timetable = NULL,
    year_fraction = 1,
    year_start = list(month = 1L, day = 1L),
    utc_offset_minutes = 0L,
    default_timeframe = NULL,
    misc = list(
      pTimesliceWeight = NULL
    ),
    tokens = NULL,
    units = NULL,
    ...) {
  .new_calendar(name = name, desc = desc, timetable = timetable,
                year_fraction = year_fraction, year_start = year_start,
                utc_offset_minutes = utc_offset_minutes,
                default_timeframe = default_timeframe, misc = misc,
                tokens = tokens, units = units, ...)
}

# The body of newCalendar(). `hour_check = FALSE` is for a sample of a
# calendar that already holds real hours at `HOUR` (see `.check_timetable()`).
.new_calendar <- function(name = "", desc = "", timetable = NULL,
                          year_fraction = 1,
                          year_start = list(month = 1L, day = 1L),
                          utc_offset_minutes = 0L, default_timeframe = NULL,
                          misc = list(pTimesliceWeight = NULL),
                          tokens = NULL, hour_check = TRUE, units = NULL,
                          ...) {
  if (is.data.frame(timetable)) {
    colnames(timetable) <- .rename_slice_compat(colnames(timetable),
                                                "timetable")
  }
  obj <- .init_calendar(timetable = timetable, year_fraction = year_fraction,
                        tokens = .check_tokens(tokens, timetable),
                        hour_check = hour_check, units = units)
  arg <- list(...)
  arg$name <- name
  arg$desc <- desc
  arg$misc <- misc
  if (!is.null(arg$name)) {
    .assert_object_name(arg$name, what = "calendar")
    obj@name <- arg$name
  }
  if (!is.null(arg$desc)) obj@desc <- arg$desc
  if (!is.null(arg$misc)) obj@misc <- arg$misc
  obj@year_start <- .check_year_start(year_start)
  obj@utc_offset_minutes <- .check_utc_offset(utc_offset_minutes)
  if (!is.null(arg$default_timeframe)) {
    if (!(obj@default_timeframe %in% names(obj@timeframes))) {
      stop(
        "The default_timeframe = ", default_timeframe,
        " is inconsistent with timeframes:\n       ",
        paste(names(obj@timeframes), collapse = " ")
      )
    }
    obj@default_timeframe <- arg$default_timeframe
  }
  obj
}


# Model-year anchor ####
# `year_start` places the first day of the model year. A nontrivial anchor makes
# model year `y` span [year_start(y), year_start(y + 1)); the anchored year is
# the STARTING Gregorian year, so Indian "FY 2021-22" is year 2021. The anchor
# is carried and reported only -- it does not drive timeslice-to-timestamp
# alignment, which stays on the calendar year. Rules mirror
# `timescales::calendar_build()` so both packages refuse the same inputs.
.check_year_start <- function(x) {
  if (is.null(x)) return(list(month = 1L, day = 1L))
  if (!is.list(x) || !all(c("month", "day") %in% names(x))) {
    stop("`year_start` must be `list(month = , day = )`.", call. = FALSE)
  }
  m <- suppressWarnings(as.integer(x$month))
  d <- suppressWarnings(as.integer(x$day))
  if (length(m) != 1L || is.na(m) || m < 1L || m > 12L) {
    stop("`year_start$month` must be an integer in 1:12.", call. = FALSE)
  }
  if (length(d) != 1L || is.na(d) || d < 1L || d > 31L) {
    stop("`year_start$day` must be an integer in 1:31.", call. = FALSE)
  }
  list(month = m, day = d)
}

.check_utc_offset <- function(x) {
  if (is.null(x)) return(0L)
  v <- suppressWarnings(as.integer(x))
  if (length(v) != 1L || is.na(v)) {
    stop("`utc_offset_minutes` must be a single integer number of minutes.",
         call. = FALSE)
  }
  v
}

# A calendar serialised before these slots existed does not carry them, and
# `obj@year_start` would raise "no slot of name". Same guard pattern as
# `R/class-config.R` (`methods::.hasSlot`).
.year_start <- function(cal) {
  dflt <- list(month = 1L, day = 1L)
  if (is.null(cal) || !isS4(cal) || !methods::.hasSlot(cal, "year_start")) {
    return(dflt)
  }
  ys <- cal@year_start
  if (!is.list(ys) || !all(c("month", "day") %in% names(ys))) return(dflt)
  ys
}

.utc_offset <- function(cal) {
  if (is.null(cal) || !isS4(cal) ||
      !methods::.hasSlot(cal, "utc_offset_minutes")) {
    return(0L)
  }
  v <- cal@utc_offset_minutes
  if (length(v) != 1L || is.na(v)) 0L else as.integer(v)
}

# TRUE when the anchor is anything other than January 1.
.is_fiscal_year_start <- function(ys) {
  ys <- if (is.list(ys)) ys else .year_start(ys)
  !(identical(as.integer(ys$month), 1L) && identical(as.integer(ys$day), 1L))
}

.print_if_not_empty <- function(x, pref = NULL, suff = NULL) {
  x <- as.character(x)
  msg <- paste0(pref, x, suff)
  if (length(x) != 0) cat(msg, "\n")
}

# print calendar ####
setMethod("print", "calendar", function(x, ...) {
  cat('An object of class "calendar"\n')
  .print_if_not_empty(x@name, "name: ")
  .print_if_not_empty(x@desc, "desc: ")
  ys <- .year_start(x)
  if (.is_fiscal_year_start(ys)) {
    cat(sprintf("year_start: month=%d, day=%d\n",
                as.integer(ys$month), as.integer(ys$day)))
  }
  uo <- .utc_offset(x)
  if (!identical(uo, 0L)) cat("utc_offset_minutes: ", uo, "\n", sep = "")
  printed_timeframes <- lapply(x@timeframes, function(y) {
    if (length(y) <= 10) return(y)
    y <- c(
      head(y, 5),
      "...", tail(y, 5), paste0(
      "(", length(y), " total)"
    ))
    paste(y, collapse = ", ")
  })
  un <- .calendar_units(x)
  if (length(un)) {
    cat("units: ", paste0(names(un), " = ", format(unlist(un)), " h",
                          collapse = ", "), "\n", sep = "")
  }
  w <- x@timetable[["width"]]
  if (is.numeric(w) && length(w) && any(abs(w - 1) > .WIDTH_TOL)) {
    fr <- .calendar_frames(x)
    u <- .timeframe_unit(un, fr[length(fr)])
    cat("width: ", paste(unique(signif(range(w), 6)), collapse = " to "),
        if (is.null(u)) " x share" else paste0(" x ", format(u), " h"),
        "\n", sep = "")
  }
})


# internal functions ####
# validation of names of individual time-timeslices
.check_timeslice_name <- function(nm) {
  # check / optimize script
  if (any(grep("^[A-z]", nm, invert = TRUE)) ||
    any(gsub("[[:alnum:]]*", "", nm) != "") ||
    anyDuplicated(nm)) {
    n1 <- unique(c(
      grep("^[A-z]", nm, invert = TRUE, value = TRUE),
      nm[(gsub("[[:alnum:]]*", "", nm) != "")]
    ))
    ms1 <- NULL
    ms2 <- NULL
    if (length(n1) != 0) {
      ms1 <- paste('Check timeslice names "',
        paste(n1, collapse = '", "'), '". ',
        sep = ""
      )
    }
    n2 <- unique(nm[duplicated(nm)])
    if (length(n2) != 0) {
      ms2 <- paste('Check timeslice names "',
        paste(n2, collapse = '", "'), '"',
        sep = ""
      )
    }
    ms <- paste(ms1, ms2, sep = "")
    stop(ms)
  }
}

# Columns of a timetable that are not timeframes.
.TIMETABLE_RESERVED <- c("timeslice", "share", "weight", "width", "year")

# Timeframe columns of a timetable, coarsest first.
.timetable_frames <- function(tt) setdiff(names(tt), .TIMETABLE_RESERVED)

# Share, width, weight ####
# One row of a timetable is a timeslice of the finest timeframe, and three
# numbers describe it.
#   share   the length of ONE UNIT of its timeframe, as a fraction of the
#           year: one hour for a timeslice counted in hours, the timeslice's
#           own length for a month, a season, a day.
#   width   how long the timeslice is on the time axis, in those units.
#   weight  how many times the timeslice repeats in the year, which is also
#           the multiplicity of a sample; zero leaves the timeslice out.
# The hours a timeslice stands for are share x width x weight x the hours of
# the year, and one step of the model is share x width.
.YEAR_HOURS <- 8760

# The hours of the model year: the one place a year of another length would
# state it. `cal` is the calendar asked about.
.year_hours <- function(cal = NULL) .YEAR_HOURS

# Relative tolerance of the comparisons of widths and units.
.WIDTH_TOL <- 1e-9

# Declared in hours ####
# `rampup` / `rampdown` of `technology@af` are declared in hours: the time a
# technology needs to go from zero to full output, and back. The model
# parameters hold the same time as a fraction of the year, the scale of
# `pTimesliceShare`, on which the ramp equations compare it with a step.
.HOUR_DECLARED_PARAMS <- c("pTechRampUp", "pTechRampDown")

# Values of a slot column on the scale of the parameter they feed: hours over
# the hours of the year for the parameters above, unchanged for every other.
# `Inf` and `NA` stay as they are.
.declared_to_param <- function(pname, value, cal = NULL) {
  if (!length(pname) || !pname[1L] %in% .HOUR_DECLARED_PARAMS) return(value)
  value / .year_hours(cal)
}

# A timetable with the `width` column in place, after `weight`: the declared
# widths, and 1 where the column is absent or a row holds NA.
.timetable_width <- function(tt, frames = .timetable_frames(tt)) {
  if (!is.data.frame(tt) || is.null(tt[["share"]])) return(tt)
  w <- tt[["width"]]
  if (is.null(w)) {
    w <- rep(1, nrow(tt))
  } else if (is.numeric(w)) {
    w <- as.numeric(w)
    w[is.na(w)] <- 1
  }
  nm <- setdiff(names(tt), "width")
  i <- match("weight", nm)
  ord <- append(nm, "width", after = if (is.na(i)) length(nm) else i)
  if (data.table::is.data.table(tt)) {
    tt <- data.table::copy(tt)
    data.table::set(tt, j = "width", value = w)
    return(tt[, ord, with = FALSE])
  }
  tt[["width"]] <- w
  tt[, ord, drop = FALSE]
}

# The rule on `width`: numeric, finite and above zero. `sl` names the rows in
# the message.
.check_width <- function(width, sl = NULL) {
  if (!is.numeric(width)) {
    stop("The time-timeslices `width` column must be numeric, got ",
         class(width)[1], call. = FALSE)
  }
  bad <- !is.finite(width) | width <= 0
  if (any(bad)) {
    i <- which(bad)[1L]
    stop("timeslice `width` is the length of the timeslice in units of its ",
         "timeframe: a finite number above zero. ", sum(bad),
         " timeslice(s) break the rule, e.g. ",
         if (is.null(sl)) paste("row", i) else paste0('"', sl[i], '"'),
         ": width ", format(width[i]), ".", call. = FALSE)
  }
  invisible(TRUE)
}

# The step of every timetable row: share x width, the length of the
# timeslice as a fraction of the year. A table without `width` has it at 1.
.timetable_step <- function(tt) {
  w <- tt[["width"]]
  as.numeric(tt[["share"]]) * (if (is.numeric(w)) ifelse(is.na(w), 1, w) else 1)
}

# Units ####
# `@units` declares, per timeframe, the length of one unit in hours
# (`list(HOUR = 1)`). A timeframe that is listed is counted in
# those units: the share of each of its timeslices is the unit and `width`
# counts the units. A timeframe that is not listed is its own unit: the share
# is the length of the timeslice. A timeframe named `HOUR` has the unit of
# one hour whether it is listed or not.

# `@units` of a calendar; empty for an object saved before the slot existed.
.calendar_units <- function(cal) {
  if (methods::.hasSlot(cal, "units")) cal@units else list()
}

# The `units` argument as a named list of hours, with `HOUR = 1` for a
# timetable that has the timeframe.
.check_units <- function(units, frames = character()) {
  units <- if (is.null(units)) list() else as.list(units)
  if (length(units)) {
    ok <- !is.null(names(units)) && all(nzchar(names(units))) &&
      !anyDuplicated(names(units)) &&
      all(vapply(units, function(u) {
        is.numeric(u) && length(u) == 1L && is.finite(u) && u > 0
      }, logical(1)))
    if (!ok) {
      stop("`units` must be a named list or numeric vector with the length ",
           "of one unit of a timeframe in hours, e.g. ",
           "list(HOUR = 1, MONTH = 1).", call. = FALSE)
    }
    bad <- setdiff(names(units), frames)
    if (length(frames) && length(bad)) {
      stop("`units` names timeframe(s) the timetable does not have: ",
           paste(bad, collapse = ", "), call. = FALSE)
    }
    units <- lapply(units, as.numeric)
  }
  if ("HOUR" %in% frames) {
    if (!is.null(units[["HOUR"]]) &&
        abs(units[["HOUR"]] - 1) > .WIDTH_TOL) {
      stop("the unit of a timeframe named `HOUR` is one hour; `units` ",
           "declares ", format(units[["HOUR"]]), ".", call. = FALSE)
    }
    units[["HOUR"]] <- 1
  }
  units[intersect(c(frames, names(units)), names(units))]
}

# The unit of a timeframe in hours, or NULL when it is its own unit.
.timeframe_unit <- function(units, frame) {
  if (identical(frame, "HOUR")) return(1)
  u <- if (is.null(units)) NULL else as.list(units)[[frame]]
  if (is.null(u)) NULL else as.numeric(u)
}

# The share of every row of a timetable whose finest timeframe is counted in
# units must be that unit: `unit / (24 x D)` of the year, for one day count
# `D` of `.YEAR_DAYS`. `sl` names the rows in the message.
.check_unit_share <- function(tt, frames, units, sl = NULL) {
  if (!length(frames)) return(invisible(TRUE))
  f <- frames[length(frames)]
  u <- .timeframe_unit(units, f)
  if (is.null(u) || is.null(tt[["share"]])) return(invisible(TRUE))
  sh <- suppressWarnings(as.numeric(tt[["share"]]))
  if (.is_year_hour(sh / u)) return(invisible(TRUE))
  bad <- is.na(sh) | abs(sh * .year_hours() / u - 1) > 1e-4
  if (!any(bad)) bad[] <- TRUE
  i <- which(bad)[1L]
  stop("timeframe `", f, "` is counted in units of ", format(u),
       " hour(s): the `share` of each of its timeslices is that unit, ",
       format(u), "/", .year_hours(), " of the year, with the length of ",
       "the timeslice in `width` and its repetition in `weight`. ", sum(bad),
       " timeslice(s) differ, e.g. ",
       if (is.null(sl)) paste("row", i) else paste0('"', sl[i], '"'),
       " with a share of ", signif(sh[i] * .year_hours(), 6), " hours.",
       if (identical(f, "HOUR")) {
         paste0(" The share of an `HOUR` timeslice is always one hour: an ",
                "hour of an average day is written with a one-hour share ",
                "and the days it stands for in `weight`, a block of hours ",
                "with a one-hour share, its hours in `width` and its days ",
                "in `weight`.")
       } else "", call. = FALSE)
}

# Timeframes of a calendar that its timetable carries, coarsest first.
.calendar_frames <- function(cal) {
  fr <- intersect(names(cal@timeframes), names(cal@timetable))
  if (length(fr)) fr else .timetable_frames(cal@timetable)
}

# Timeslice of the finest timeframe on every timetable row: the finest
# timeframe column, or the `timeslice` column of a table in the labels layout.
.timetable_leaves <- function(tt, frames = .timetable_frames(tt)) {
  if (!is.null(tt[["timeslice"]])) return(as.character(tt[["timeslice"]]))
  if (!length(frames)) return(character(0))
  as.character(tt[[frames[length(frames)]]])
}

.calendar_leaves <- function(cal) {
  .timetable_leaves(cal@timetable, .calendar_frames(cal))
}

# Label of a timeslice inside its parent: the timeslice name without the
# leading part it shares with the parent's name and the "_" after it. A
# timeslice is named by a trailing part of its path of labels, and its parent
# by a trailing part of the path one level up, so the shared part is the
# parent's whole name or a trailing piece of it; a name that shares nothing is
# its own label. With `vocab` (the labels of the timeframe's token) a result
# outside the vocabulary is replaced by the vocabulary label the name ends on.
.node_labels <- function(node, parent, vocab = NULL) {
  node <- as.character(node)
  parent <- as.character(parent)
  key <- paste(node, parent, sep = "\r")
  u <- !duplicated(key)
  nd <- node[u]
  p <- parent[u]
  lab <- nd
  open <- rep(TRUE, length(nd))
  repeat {
    hit <- open & startsWith(nd, paste0(p, "_"))
    lab[hit] <- substring(nd[hit], nchar(p[hit]) + 2L)
    open <- open & !hit & grepl("_", p, fixed = TRUE)
    if (!any(open)) break
    p[open] <- sub("^[^_]*_", "", p[open])
  }
  if (length(vocab)) {
    bad <- !lab %in% vocab
    for (v in vocab[order(-nchar(vocab))]) {
      if (!any(bad)) break
      m <- bad & (nd == v | endsWith(nd, paste0("_", v)))
      lab[m] <- v
      bad <- bad & !m
    }
  }
  lab[match(key, key[u])]
}

# Labels of the timetable rows inside their parents, one column per timeframe.
# The top timeframe and the one below it are their own labels. A table in the
# labels layout comes back unchanged, so both layouts read the same way.
# `tokens` is the calendar's `@tokens`. `top = FALSE` is for a table whose
# first timeframe column is already the first one below the year.
.timetable_labels <- function(tt, frames = .timetable_frames(tt),
                              tokens = list(), top = TRUE) {
  own <- if (isTRUE(top)) 2L else 1L
  out <- lapply(seq_along(frames), function(i) {
    x <- as.character(tt[[frames[i]]])
    if (i <= own) return(x)
    .node_labels(x, tt[[frames[i - 1L]]],
                 .token_vocabulary(tokens[[frames[i]]]))
  })
  names(out) <- frames
  structure(out, class = "data.frame", row.names = .set_row_names(nrow(tt)))
}

# Labels of a calendar's timetable rows: a data.frame with one column per
# timeframe, or the labels of one `timeframe`.
.calendar_labels <- function(cal, timeframe = NULL) {
  lab <- .timetable_labels(cal@timetable, .calendar_frames(cal),
                           .calendar_tokens(cal))
  if (is.null(timeframe)) lab else lab[[timeframe]]
}

# Labels of given timeslices of one timeframe (NA for names it does not have).
.timeslice_labels <- function(cal, timeslices, timeframe) {
  tt <- cal@timetable
  lab <- .calendar_labels(cal, timeframe)
  lab[match(as.character(timeslices), as.character(tt[[timeframe]]))]
}

# `@tokens` of a calendar; empty for an object saved before the slot existed.
.calendar_tokens <- function(cal) {
  if (methods::.hasSlot(cal, "tokens")) cal@tokens else list()
}

# The token of each timeframe below the top one, read off its labels; a
# timeframe whose labels belong to no registered token has no entry. `given`
# (tokens known from elsewhere, such as the calendar a sample is drawn from)
# takes precedence.
.timetable_tokens <- function(labels, given = NULL) {
  frames <- names(labels)[-1]
  out <- list()
  for (f in frames) {
    tok <- given[[f]]
    if (is.null(tok) || length(tok) != 1L || is.na(tok)) {
      tok <- .token_of_labels(labels[[f]])
    }
    if (!is.na(tok)) out[[f]] <- as.character(tok)
  }
  out
}

# A timetable in the stored layout: every timeframe column holds the name of
# the row's timeslice at that timeframe and there is no `timeslice` column.
# `node` is the matrix of those names (`.calendar_nodes()`).
.timetable_nested <- function(tt, frames = .timetable_frames(tt),
                              node = NULL) {
  if (is.null(node)) node <- .calendar_node_names(as.data.frame(tt), frames)
  dt <- data.table::is.data.table(tt)
  if (dt) tt <- as.data.frame(tt)
  for (i in seq_along(frames)) tt[[frames[i]]] <- unname(node[, i])
  tt[["timeslice"]] <- NULL
  if (dt) data.table::as.data.table(tt) else tt
}

# validation of calendar@timetable
# Both layouts are read: the stored one (timeslice names per timeframe) and the
# labels one (labels per timeframe, optional `timeslice`). The level rules are
# stated on the labels, which `.timetable_labels()` gives for either.
#
# A finest timeframe counted in units (see "Units" above; `HOUR` always is)
# must hold one unit per share. The test is on the shares alone, so a sample
# of an hourly calendar and an averaged calendar pass whatever their weights.
# `hour_check = FALSE` leaves the test out.
.check_timetable <- function(dtf, year_fraction = 1, hour_check = TRUE,
                             units = NULL) {
  dtf <- as.data.frame(dtf)
  w <- dtf[["weight"]]
  wd <- dtf[["width"]]
  dtf <- dtf[, setdiff(names(dtf), c("weight", "width")), drop = FALSE]
  sl <- .timetable_leaves(dtf, setdiff(names(dtf), c("timeslice", "share")))
  # Both are absent on the `make_timetable()` path, which validates before
  # filling them.
  if (!is.null(wd)) .check_width(wd, sl)
  if (!is.null(w)) {
    if (!is.numeric(w)) {
      stop("The time-timeslices `weight` column must be numeric, got ",
           class(w)[1])
    }
    jj <- !is.finite(w) | w < 0
    if (any(jj)) {
      stop(paste('timeslice `weight` must be finite and not negative, check: "',
        paste(sl[jj], collapse = '", "'), '"',
        sep = ""
      ))
    }
    if (!any(w > 0)) {
      stop("every timeslice `weight` is zero: a zero weight leaves a ",
           "timeslice out, and nothing is left.", call. = FALSE)
    }
  }
  # the step of a row, and the rows that are in (a zero weight leaves one out)
  step <- dtf$share * (if (is.null(wd)) 1 else wd)
  on <- if (is.null(w)) rep(TRUE, nrow(dtf)) else w > 0
  dtf <- dtf[, setdiff(names(dtf), "timeslice"), drop = FALSE]
  if (ncol(dtf) < 2) {
    stop("time-timeslices data.table must have more than one columns")
  }
  if (colnames(dtf)[ncol(dtf)] != "share") {
    stop("The time-timeslices data.table must have `share` column")
  }
  rcs <- setdiff(colnames(dtf), "share")
  if (anyDuplicated(rcs)) {
    stop(paste('duplicated timeslice levels: "',
      paste(unique(rcs[duplicated(rcs)]), collapse = '", "'), '"',
      sep = ""
    ))
  }
  lab <- .timetable_labels(dtf, rcs)

  # check length
  fl <- vapply(lab[-1], function(x) length(unique(x)) == 1, logical(1))

  if (any(fl)) {
    stop(paste('all timeslice levels except "ANNUAL", ',
      'should have more than one elements, check: "',
      paste(rcs[-1][fl], collapse = '", "'), '"',
      sep = ""
    ))
  }
  if (length(unique(lab[[1]])) != 1) {
    stop("first timeslice should have only one 'ANNUAL' element")
  }
  rcs <- unlist(lapply(lab, unique), use.names = FALSE)
  if (anyDuplicated(rcs)) {
    stop(paste('duplicated timeslice names in levels: "',
      paste(unique(rcs[duplicated(rcs)]), collapse = '", "'), '"',
      sep = ""
    ))
  }
  # Check sum == year_fraction
  if (round(sum(step[on]) - year_fraction, 7) != 0) {
    stop(
      "Sum of timeslice shares (share x width) must be equal to the given ",
      "year_fraction = ", year_fraction, ", check: ", sum(step[on])
    )
  }
  # a timeframe counted in units holds one unit per share; HOUR is an hour
  if (isTRUE(hour_check)) .check_unit_share(dtf, names(lab), units, sl)
  # full year
  ll <- do.call(paste, c(unname(as.list(lab)), sep = "."))
  if (anyDuplicated(ll)) {
    stop(paste('duplicated sets in time-timeslices. ("',
      paste(ll[duplicated(ll)], collapse = '", "'), '").',
      sep = ""
    ))
  }
  # `weight` annualises: `share * width * weight` sums to a full year over the
  # rows that are in, whatever `year_fraction` is. A non-annualising sum only
  # WARNS, naming the factor: `.complete_calendar()` normalises the weights it
  # derives (`wh / sum(wh * sh)`), so the calendar is right either way and a
  # declared weight is never discarded -- the days an average day stands for
  # cannot be derived from `share`.
  if (!is.null(w)) {
    sw <- sum(step * w)
    if (round(sw - 1, 7) != 0) {
      warning("Timeslice `share * weight` sums to ", signif(sw, 6),
              ", not 1: the declared weights are normalised (divided by ",
              signif(sw, 6), ") so that the shares annualise to a full year.",
              call. = FALSE)
    }
  }
}

# internal function to create the timeslices table from a nested list structure
# `add_val()` grows the frame by assigning past its extent, which a data.table
# silently ignores (returning 0 rows) -- hence the data.frame.
.timeslice_constructor <- function(dtf, arg) {
  dtf <- as.data.frame(dtf)
  if (is.null(names(arg)) || any(names(arg) == "")) {
    stop(paste("Unnamed arguments: ",
      paste(capture.output(print(arg)), collapse = "\n"),
      sep = "\n"
    ))
  }
  add_val <- function(dtf, val_sh, val_nm) {
    dtf0 <- dtf
    dtf <- dtf[0, , drop = FALSE]
    dtf[[lv]] <- character()
    if (nrow(dtf0) != 0) {
      dtf[1:(nrow(dtf0) * length(val_sh)), ] <- NA
      for (i in 2:ncol(dtf0)) dtf[[i]] <- dtf0[[i]]
      dtf[, lv] <- c(t(matrix(val_nm, length(val_sh), nrow(dtf0))))
      dtf[, "share"] <- dtf0[, "share"] * c(t(matrix(
        val_sh,
        length(val_sh),
        nrow(dtf0)
      )))
    } else {
      dtf[1:length(val_sh), ] <- NA
      dtf[, lv] <- val_nm
      dtf[, "share"] <- val_sh
    }
    dtf
  }
  while (length(arg) != 0) {
    lv <- names(arg)[1]
    dtf[, lv] <- rep(character(), nrow(dtf))
    if (is.character(arg[[1]]) ||
      (!is.null(names(arg[[1]])) &&
        is.numeric(arg[[1]]))) {
      if (is.character(arg[[1]])) {
        val_sh <- rep(1 / length(arg[[1]]), length(arg[[1]]))
        val_nm <- arg[[1]]
      } else {
        val_sh <- arg[[1]]
        val_nm <- names(arg[[1]])
      }
      .check_timeslice_name(val_nm)
      if (any(val_sh <= 0) || round(sum(val_sh), 10) != 1) { # avoiding precision issues on some systems (Mac/M2-Si)
        stop(paste(paste('Check time-timeslice data for level "', lv, '"\n',
          sep = ""
        ), paste(capture.output(print(arg[[1]])), collapse = "\n"), sep = "\n"))
      }
      arg <- arg[-1]
      dtf <- add_val(dtf, val_sh, val_nm)
    } else if (is.list(arg[[1]])) {
      arg2 <- arg[[1]]
      if (is.null(names(arg2)) || any(names(arg2) == "")) {
        stop(paste(
          paste('Check time-timeslice data for level "', lv, '"\n',
            sep = ""
          ), paste(capture.output(print(arg[[1]])), collapse = "\n"),
          sep = "\n"
        ))
      }
      if (is.numeric(arg2[[1]])) {
        if (!all(sapply(arg2, is.numeric))) {
          stop(paste(
            paste('Check time-timeslice data for level "', lv, '"\n',
              sep = ""
            ), paste(capture.output(print(arg[[1]])), collapse = "\n"),
            sep = "\n"
          ))
        }
        dtf <- add_val(dtf, c(arg2, recursive = TRUE), names(arg2))
        arg <- arg[-1]
      } else {
        if (!all(sapply(arg2, is.list))) {
          stop(paste(
            paste('Check time-timeslice data for level "', lv, '"\n',
              sep = ""
            ), paste(capture.output(print(arg[[1]])), collapse = "\n"),
            sep = "\n"
          ))
        }
        dtf0 <- dtf
        dtf <- NULL
        arg2 <- arg[[1]]
        for (i in seq(length.out = length(arg2))) {
          dtf1 <- .timeslice_constructor(add_val(
            dtf0, arg2[[i]][[1]],
            names(arg2)[i]
          ), arg2[[i]][-1])
          if (i == 1) {
            dtf <- dtf1
          } else {
            if (ncol(dtf) != ncol(dtf1) || any(colnames(dtf) != colnames(dtf1))) {
              stop(paste("Set of timeslice have to be the same for all ",
                "(check list timeslice arguments).",
                sep = ""
              ))
            }
            dtf <- rbind(dtf, dtf1)
          }
        }
        arg <- arg[-1]
      }
    } else {
      stop(paste('Unknown type of argument for timeslice level "', lv, '"',
        sep = ""
      ))
    }
  }
  as.data.table(dtf)
}

# HOUR ####
# The unit of a timeframe named `HOUR` is one hour in every calendar: each of
# its timeslices has the SHARE of one hour, 1/8760 of a 365-day year. Its
# width may be above 1: a block of hours (`WIN_DAY`, 11 hours wide) is an
# `HOUR` timeslice too. Single hours are those of width 1: in a full hourly
# calendar, in a sample of one (the kept hours carry the multiplicity in
# `weight`) and in an average-day calendar (each hour carries in `weight` the
# days it stands for). The numbers do not tell a sample from an average day:
# a sample is known by the source it records, or by rows of zero weight.
.HOUR_TIMEFRAMES <- "HOUR"

# Whether the timeframe `HOUR` of a calendar holds blocks of hours rather
# than single hours: it is the finest timeframe and a timeslice is not 1
# wide. An hour of the day can be read off a single hour only.
.hour_blocks <- function(cal) {
  fr <- .calendar_frames(cal)
  if (!length(fr) || !identical(fr[length(fr)], "HOUR")) return(FALSE)
  w <- cal@timetable[["width"]]
  is.numeric(w) && any(abs(w - 1) > .WIDTH_TOL)
}

# Day counts a year of dated days can have.
.YEAR_DAYS <- 360:366

# The hour-of-day timeframe a set of timeframe names holds; NA when it holds
# none.
.hour_timeframe <- function(frames) {
  hf <- intersect(.HOUR_TIMEFRAMES, frames)
  if (length(hf)) hf[1L] else NA_character_
}

# Whether shares are each one hour of a year: `1 / (24 * D)` for one day count
# `D` of `.YEAR_DAYS`.
.is_year_hour <- function(share) {
  share <- suppressWarnings(as.numeric(share))
  if (!length(share) || anyNA(share) || any(share <= 0)) return(FALSE)
  d <- 1 / (24 * share)
  all(abs(d - round(d)) < 1e-4) && length(unique(round(d))) == 1L &&
    round(d[1L]) %in% .YEAR_DAYS
}

# A calendar with rows of zero weight as the sample that keeps the others,
# which is what `sample_calendar()` gives: the same timeslices, weights scaled
# to the year, and the calendar itself recorded as the source, so that its
# own full set of rows locates the gaps. Any other calendar comes back as it
# is.
.without_zero_weight <- function(cal) {
  if (!methods::is(cal, "calendar")) return(cal)
  w <- cal@timetable[["weight"]]
  if (!is.numeric(w) || !any(w == 0, na.rm = TRUE)) return(cal)
  nm <- if (length(cal@name) == 1L && nzchar(cal@name)) cal@name else "sample"
  sample_calendar(cal, .calendar_leaves(cal)[w > 0], name = nm)
}

# The calendars of a model or scenario (the main one and those assigned to
# particular years) without their zero-weight timeslices.
.drop_zero_weight <- function(x) {
  h <- tryCatch(.calendar_host(x), error = function(e) NULL)
  if (is.null(h)) return(x)
  zero <- function(cl) {
    methods::is(cl, "calendar") && is.numeric(cl@timetable[["weight"]]) &&
      any(cl@timetable[["weight"]] == 0, na.rm = TRUE)
  }
  reg <- tryCatch(h@misc$calendars, error = function(e) NULL)
  hit <- zero(h@calendar) ||
    (is.list(reg) && any(vapply(reg, zero, logical(1))))
  if (!hit) return(x)
  h@calendar <- .without_zero_weight(h@calendar)
  if (is.list(reg) && length(reg)) {
    h@misc$calendars <- lapply(reg, .without_zero_weight)
  }
  if (methods::is(x, "model")) {
    x@config <- h
  } else if (methods::is(x, "scenario")) {
    x@settings <- h
  } else {
    x <- h
  }
  x
}

# Whether a calendar leaves part of the year out: it records the calendar it
# was drawn from, or holds rows of zero weight. A calendar with neither covers
# the year, whatever its weights, and has no gaps.
.calendar_has_gaps <- function(cal) {
  src <- tryCatch(cal@misc$sample_of, error = function(e) NULL)
  if (is.list(src) && length(src)) return(TRUE)
  w <- tryCatch(cal@timetable[["weight"]], error = function(e) NULL)
  is.numeric(w) && any(w == 0, na.rm = TRUE)
}

# internal function to populate all slots of `calendar` from given calendar@timetable
.complete_calendar <- function(obj, year_fraction = 1, ref = NULL,
                               tokens = NULL, hour_check = TRUE,
                               units = NULL) {
  if (nrow(obj@timetable) == 0) {
    warning('no timeslices desc, using default: "ANNUAL"')
    obj@timetable <- make_timetable()
  } else if (is.null(obj@timetable[["weight"]])) {
    obj@timetable <- mutate(
      obj@timetable,
      weight = 1 / sum(.timetable_step(obj@timetable))
    )
  }
  obj@timetable <- .timetable_width(obj@timetable)
  units <- .check_units(units, .timetable_frames(obj@timetable))
  # A zero weight leaves a timeslice out: the year fraction is that of the
  # rows that are in.
  w0 <- obj@timetable[["weight"]]
  if (is.numeric(w0) && any(w0 == 0, na.rm = TRUE) &&
      any(w0 > 0, na.rm = TRUE)) {
    year_fraction <- sum(.timetable_step(obj@timetable)[which(w0 > 0)])
  }
  # validate the timetable
  .check_timetable(obj@timetable, year_fraction = year_fraction,
                   hour_check = hour_check, units = units)
  obj@units <- units

  # timeframe_rank / levels
  fnames <- .timetable_frames(obj@timetable)
  nframes <- length(fnames)
  if (nframes == 0) stop("Empty timeframes / timeslices")
  obj@timeframe_rank <- seq_len(nframes)
  names(obj@timeframe_rank) <- fnames

  # The calendar is built from the timetable's rows, so a level may have a
  # different number of children under each parent (months of 28-31 days).
  # `node` holds, per row, the name of the timeslice the row belongs to at
  # every level.
  node <- .calendar_nodes(as.data.frame(obj@timetable), fnames, ref = ref)

  # The token of each timeframe is read off the labels the table came with,
  # then the table takes the stored layout: timeslice names per timeframe.
  obj@tokens <- .timetable_tokens(
    .timetable_labels(obj@timetable, fnames), given = tokens)
  obj@timetable <- .timetable_nested(obj@timetable, fnames, node)
  dtf <- obj@timetable

  # share of every timeslice in a year
  # `@timeslice_share$share` is the STEP of a timeslice, share x width of its
  # rows: what the model takes as the length of the timeslice.
  # Timeframe contract: the top (ANNUAL) slice is FULL-YEAR magnitude --
  # share = weight = 1 regardless of sampling -- while sub-annual slices
  # keep their true duration (summing to year_fraction) and the weight that
  # annualises it. Sums crossing into ANNUAL annualize via
  # pTimesliceAgg = weight[child]/weight[parent]; every
  # sub-annual level keeps sum(share * weight) == 1.
  step <- .timetable_step(dtf)
  shares <- list(data.table(timeslice = node[1, 1], share = 1, weight = 1))
  for (i in seq_len(nframes)[-1]) {
    # ROW-ORDER grouping: a bare tapply sorts groups alphabetically, which
    # silently reorders any vocabulary that does not collate
    # chronologically (e.g. seasons WIN/SPR/SUM/FAL) -- and
    # `@next_in_year` (full-year storage) is derived from this order.
    # The timetable's row order IS the calendar's chronology.
    timeslice_names <- factor(node[, i], levels = unique(node[, i]))
    # share-weighted mean of the rows' weights: a parent's weight must not
    # depend on how many children it has (months of 28-31 days)
    sh <- tapply(step, timeslice_names, sum)
    wh <- tapply(step * dtf$weight, timeslice_names, sum) / sh
    wh <- wh / sum(wh * sh)
    shares[[i]] <- data.table(timeslice = names(sh), share = as.numeric(sh),
                              weight = as.numeric(wh))
  }
  obj@timeslice_share <- rbindlist(shares)

  # @structure
  if (nframes == 1) {
    obj@timeframes <- list()
    obj@timeframes[fnames[1]] <- fnames[1]
  } else {
    obj@timeframes <- lapply(seq_len(nframes), function(i) unique(node[, i]))
  }
  names(obj@timeframes) <- fnames

  # number of timeslices in every timeframe
  obj@timeslices_in_frame <- .timeslices_in_frame(obj@timeframes)

  obj@default_timeframe <- fnames[nframes]


  # @timeslice_family
  if (nrow(obj@timetable) == 1) {
    obj@timeslice_family <- obj@timeslice_family[0, , drop = FALSE]
    obj@timeslice_ancestry <- obj@timeslice_ancestry[0, , drop = FALSE]
  } else {
    # parent-child pairs level by level; children stay grouped under their
    # parent in chronological order, which `@next_in_timeframe` relies on
    obj@timeslice_family <- do.call(rbind, lapply(
      seq_len(nframes - 1),
      function(i) {
        x <- unique(data.frame(parent = node[, i], child = node[, i + 1],
                               stringsAsFactors = FALSE))
        x[order(match(x$parent, unique(x$parent))), , drop = FALSE]
      }
    ))
    rownames(obj@timeslice_family) <- NULL
    # @timeslice_ancestry
    tmp <- obj@timeslice_family
    tmp$nlev <- NA
    for (i in seq_along(obj@timeframes)) {
      tmp$nlev[tmp$parent %in% obj@timeframes[[i]]] <- i
    }
    ll <- tmp[tmp$nlev + 1 == length(obj@timeframes), -3]
    for (i in rev(seq_along(obj@timeframes))[-(1:2)]) {
      gg <- tmp[tmp$nlev == i, -3]
      g3 <- gg
      colnames(gg)[2] <- "sht"
      l2 <- ll
      colnames(l2)[1] <- "sht"
      g2 <- merge(gg, l2)
      g2$sht <- NULL
      ll <- rbind(ll, g2, g3)
    }
    obj@timeslice_ancestry <- ll
  }
  # next timeslice in the same nest & in a year
  if (nrow(obj@timetable) != 1) {
    tmp <- obj@timeslice_family
    tmp$next_timeslice <- NA
    j <- 1
    for (i in 1:(nrow(tmp) - 1)) {
      if (tmp$parent[i] == tmp$parent[i + 1]) {
        tmp$next_timeslice[i] <- tmp$child[i + 1]
      } else {
        tmp$next_timeslice[i] <- tmp$child[j]
        j <- i + 1
      }
    }
    tmp$next_timeslice[i + 1] <- tmp$child[j]
    obj@next_in_timeframe <- data.table(
      timeslice = tmp$child, timeslicep = tmp$next_timeslice,
      stringsAsFactors = FALSE
    )
    n1 <- c(lapply(obj@timeframes[-1], function(x) x), recursive = TRUE)
    names(n1) <- NULL
    n2 <- c(lapply(obj@timeframes[-1], function(x) c(x[-1], x[1])),
            recursive = TRUE)
    names(n2) <- NULL
    obj@next_in_year <- data.table(
      timeslice = n1,
      timeslicep = n2,
      stringsAsFactors = FALSE
    )
  }
  obj@year_fraction <- year_fraction
  obj@timeslice_family <- as.data.table(obj@timeslice_family)
  obj@timeslice_ancestry <- as.data.table(obj@timeslice_ancestry)
  obj@next_in_timeframe <- as.data.table(obj@next_in_timeframe)
  obj@next_in_year <- as.data.table(obj@next_in_year)
  obj
}

# Name of the timeslice each timetable row belongs to, at every level.
# A timeslice at level i is the path of labels from level 2 down to i. Its
# name is the shortest trailing part of that path that is still unique
# (so a day numbered through the year keeps its own label under a month,
# while an hour needs its day). In a regular calendar every label repeats
# under each parent, so this is the full path joined by "_", as before.
# The lowest level takes the timetable's `timeslice` column when it names
# every row uniquely. A table that already holds timeslice names comes back
# with the same names: a name is unique along its path, so it is its own
# shortest unique trailing part. With `ref` (the timetable of the calendar the
# rows were taken from) the names are those of `ref`, so a sample keeps the
# full calendar's names even where a shorter label would be unique in the
# sample.
.calendar_nodes <- function(tt, frames, ref = NULL) {
  n <- nrow(tt)
  nfr <- length(frames)
  if (!is.null(ref)) {
    leaf <- .timetable_leaves(tt, frames)
    idx <- match(leaf, .timetable_leaves(ref, frames))
    if (anyNA(idx)) {
      stop("Timeslices not in the reference calendar: ",
           paste(utils::head(leaf[is.na(idx)], 4), collapse = ", "),
           call. = FALSE)
    }
    out <- .calendar_nodes(as.data.frame(ref), frames)[idx, , drop = FALSE]
  } else {
    out <- .calendar_node_names(tt, frames)
  }
  for (i in seq_len(nfr)[-1]) {
    # row order is the calendar's chronology: a timeslice's rows must be
    # contiguous, or the successor chains would jump between parents
    r <- rle(out[, i])$values
    if (anyDuplicated(r)) {
      stop("Timetable row order breaks the calendar's chronology: the rows of ",
           frames[i], " '", r[duplicated(r)][1], "' are not contiguous. ",
           "Rows must run in time order (a structural requirement; ",
           "hour-major order is the usual cause).", call. = FALSE)
    }
  }
  nms <- unlist(lapply(seq_len(nfr), function(i) unique(out[, i])))
  if (anyDuplicated(nms)) {
    stop("Timeslice names repeat across timeframes: \"",
         paste(unique(nms[duplicated(nms)]), collapse = "\", \""), "\"",
         call. = FALSE)
  }
  out
}

.calendar_node_names <- function(tt, frames) {
  n <- nrow(tt)
  nfr <- length(frames)
  lab <- lapply(frames, function(f) as.character(tt[[f]]))
  out <- matrix(NA_character_, n, nfr, dimnames = list(NULL, frames))
  out[, 1] <- lab[[1]]
  for (i in seq_len(nfr)[-1]) {
    path <- do.call(paste, c(lab[2:i], sep = "_"))
    np <- length(unique(path))
    nm <- path
    if (i == nfr && !is.null(tt[["timeslice"]]) &&
        !anyDuplicated(tt[["timeslice"]]) && np == n) {
      nm <- as.character(tt[["timeslice"]])
    } else {
      for (s in i:2) {
        cand <- do.call(paste, c(lab[s:i], sep = "_"))
        if (length(unique(cand)) == np) {
          nm <- cand
          break
        }
      }
    }
    out[, i] <- nm
  }
  out
}

# initialize calendar object from given list ("struct") or "timetable"
.init_calendar <- function(struct = NULL, timetable = NULL, year_fraction = 1,
                           tokens = NULL, hour_check = TRUE, units = NULL) {
  tsl <- new("calendar")
  if (is.null(timetable)) {
    if (is.null(struct)) {
      tsl@timetable <- make_timetable()
    } else {
      tsl@timetable <- make_timetable(struct)
    }
  } else if (!is.null(struct)) {
    stop("Only one parameter `struct` or `timetable` can be specified")
  } else {
    tsl@timetable <- timetable
  }
  .complete_calendar(tsl, year_fraction = year_fraction, tokens = tokens,
                     hour_check = hour_check, units = units)
}

# The `tokens` argument of newCalendar() as a named list, or NULL.
.check_tokens <- function(tokens, timetable = NULL) {
  if (is.null(tokens) || !length(tokens)) return(NULL)
  tokens <- as.list(tokens)
  ok <- !is.null(names(tokens)) && all(nzchar(names(tokens))) &&
    all(vapply(tokens, function(x) is.character(x) && length(x) == 1L &&
                 !is.na(x), logical(1)))
  if (!ok) {
    stop("`tokens` must be a named list or character vector with one token ",
         "per timeframe, e.g. c(MONTH = \"m12\", HOUR = \"h24\").",
         call. = FALSE)
  }
  if (is.data.frame(timetable)) {
    bad <- setdiff(names(tokens), .timetable_frames(timetable))
    if (length(bad)) {
      stop("`tokens` names timeframe(s) the timetable does not have: ",
           paste(bad, collapse = ", "), call. = FALSE)
    }
  }
  tokens
}

# Number of timeslices in every timeframe.
.timeslices_in_frame <- function(timeframes) {
  vapply(timeframes, length, integer(1))
}

# Upgrade of calendars saved by earlier versions ####
# A calendar is in the current form when it carries the `tokens` and `units`
# slots and its timetable has `width` and no `timeslice` column. `typical`
# also asks that it is not an average-day calendar in the form of blocks
# (`.is_block_hour_form()`).
.calendar_is_current <- function(x, typical = TRUE) {
  .calendar_layout_is_current(x) && .calendar_has_width(x) &&
    methods::.hasSlot(x, "units") &&
    !(isTRUE(typical) && (.is_block_hour_form(x) || .is_hourtype_hours(x)))
}

# Whether a calendar holds blocks of hours counted in hours under a finest
# timeframe named `HOURTYPE`: every share is one hour, the length is in
# `width`. Such a timeframe is `HOUR`. One whose timeslices carry their own
# length as the share is an ordinary timeframe and keeps its name.
.is_hourtype_hours <- function(x) {
  fr <- names(x@timeframes)
  n <- length(fr)
  if (n < 2L || fr[n] != "HOURTYPE" || "HOUR" %in% fr) return(FALSE)
  tt <- x@timetable
  !is.null(tt[["width"]]) && .is_year_hour(tt[["share"]])
}

# That calendar with the timeframe named `HOUR`; names, order and numbers of
# the timeslices are kept.
.hourtype_to_hour <- function(x) {
  tt <- as.data.frame(x@timetable)
  names(tt)[names(tt) == "HOURTYPE"] <- "HOUR"
  tok <- x@tokens
  names(tok)[names(tok) == "HOURTYPE"] <- "HOUR"
  un <- .calendar_units(x)
  un[["HOURTYPE"]] <- NULL
  out <- methods::new("calendar")
  out@timetable <- data.table::as.data.table(tt)
  out <- suppressWarnings(.complete_calendar(
    out, year_fraction = x@year_fraction, tokens = tok, units = un))
  for (sl in c("name", "desc", "year_start", "utc_offset_minutes", "misc")) {
    methods::slot(out, sl) <- methods::slot(x, sl)
  }
  out
}

.calendar_layout_is_current <- function(x) {
  methods::.hasSlot(x, "tokens") && is.null(x@timetable[["timeslice"]])
}

# Whether the timetable carries `width`; an empty timetable has nothing to
# carry.
.calendar_has_width <- function(x) {
  !NROW(x@timetable) || !is.null(x@timetable[["width"]])
}

# Timeframes of dated days.
.DAY_TIMEFRAMES <- c("YDAY", "MDAY")

# Whether a calendar holds the hours of an average day as blocks, the form of
# one earlier version: a finest timeframe `DAYHOUR` whose members carry the
# share of all the hours they stand for, every weight 1, the year covered,
# and no `width` column (a calendar built by this version has one, and its
# timeframes are taken as they are named). It is told by the tokens too: an
# hourly token under timeframes of registered tokens, none of dated days.
.is_block_hour_form <- function(x, tokens = .calendar_tokens(x)) {
  fr <- names(x@timeframes)
  n <- length(fr)
  if (n < 3L || fr[n] != "DAYHOUR" || "HOUR" %in% fr) return(FALSE)
  tt <- x@timetable
  if (!is.null(tt[["width"]])) return(FALSE)
  yf <- x@year_fraction
  if (length(yf) != 1L || !is.finite(yf) || abs(yf - 1) > 1e-9) return(FALSE)
  if (!is.null(x@misc$sample_of)) return(FALSE)
  if (!is.null(tt[["weight"]]) && !all(abs(tt$weight - 1) < 1e-9)) {
    return(FALSE)
  }
  if (!identical(.token_timeframe(tokens[["DAYHOUR"]]), "HOUR")) return(FALSE)
  upper <- vapply(fr[-c(1L, n)], function(f) .token_timeframe(tokens[[f]]),
                  character(1))
  !anyNA(upper) && !any(upper %in% .DAY_TIMEFRAMES)
}

# A calendar in the block form as one of hours: the timeframe `DAYHOUR`
# becomes `HOUR`, each share becomes one hour, the hours the member stood for
# go to `weight` and the width is 1. Timeslice names and their order are
# kept, and with them the families and the successor relations.
.hour_calendar <- function(x, quiet = FALSE) {
  tt <- as.data.frame(x@timetable)
  hours <- tt$share / sum(tt$share) * .year_hours()
  tt$share <- 1 / .year_hours()
  tt$weight <- hours
  tt$width <- 1
  names(tt)[names(tt) == "DAYHOUR"] <- "HOUR"
  tok <- x@tokens
  names(tok)[names(tok) == "DAYHOUR"] <- "HOUR"
  out <- methods::new("calendar")
  out@timetable <- data.table::as.data.table(tt)
  out <- .complete_calendar(out, year_fraction = nrow(tt) / .year_hours(),
                            tokens = tok)
  for (sl in c("name", "desc", "year_start", "utc_offset_minutes", "misc")) {
    methods::slot(out, sl) <- methods::slot(x, sl)
  }
  if (!isTRUE(quiet)) {
    nm <- if (length(x@name) == 1L && nzchar(x@name)) {
      paste0(" '", x@name, "'")
    } else {
      ""
    }
    .emit("calendar", nm, ": the timeframe `DAYHOUR` held the hours of an ",
            "average day as blocks and is now `HOUR`, each timeslice one ",
            "hour with the hours it stands for in `weight`. Per-timeslice ",
            "data on this calendar is that of one hour, so a model built on ",
            "the block form has to be rebuilt.")
  }
  out
}

# Timeslice names of the timetable rows at every timeframe, read back from the
# calendar's own slots: the finest timeframe from the rows, each coarser one
# through `@timeslice_family`. A sample keeps the names of the calendar it was
# drawn from this way. NULL when the slots do not reproduce `@timeframes`.
.calendar_nodes_from_slots <- function(x, tt, frames) {
  n <- length(frames)
  if (!n || !identical(frames, names(x@timeframes))) return(NULL)
  out <- matrix(NA_character_, nrow(tt), n, dimnames = list(NULL, frames))
  out[, n] <- .timetable_leaves(tt, frames)
  if (n > 1L) {
    out[, 1L] <- as.character(tt[[frames[1L]]])
    fam <- as.data.frame(x@timeslice_family)
    for (i in rev(seq_len(n - 1L))[-(n - 1L)]) {
      out[, i] <- as.character(fam$parent)[
        match(out[, i + 1L], as.character(fam$child))]
    }
  }
  same <- vapply(seq_len(n), function(i) {
    identical(unique(out[, i]), as.character(x@timeframes[[i]]))
  }, logical(1))
  if (anyNA(out) || !all(same)) return(NULL)
  out
}

# One calendar in the current form. The tokens are read off the labels the old
# timetable still holds before it is rewritten; every other slot is copied.
#
# Two conversions, in this order: the block form of an average day to hours
# (`.hour_calendar()`), and the earlier layout, a missing `width` column or a
# missing `units` slot to the current ones. `typical = FALSE` leaves the first
# out: the calendar of an interpolated scenario stays in the form its
# parameters were built from. A sample that records no source is left without
# one.
.upgrade_calendar <- function(x, typical = TRUE, quiet = FALSE) {
  if (!methods::is(x, "calendar") || .calendar_is_current(x, typical)) {
    return(x)
  }
  block <- isTRUE(typical) && .calendar_layout_is_current(x) &&
    .is_block_hour_form(x)
  x <- .upgrade_calendar_layout(x, width = !block)
  if (block) x <- .hour_calendar(x, quiet = quiet)
  if (isTRUE(typical) && .is_hourtype_hours(x)) x <- .hourtype_to_hour(x)
  x
}

# `width = FALSE` leaves the column out, for a calendar `.hour_calendar()`
# takes next.
.upgrade_calendar_layout <- function(x, width = TRUE) {
  if (.calendar_is_current(x, typical = FALSE)) return(x)
  layout <- .calendar_layout_is_current(x)
  out <- methods::new("calendar")
  for (s in methods::slotNames("calendar")) {
    if (!methods::.hasSlot(x, s)) next
    # a slot whose stored type no longer matches the class keeps the prototype
    try(methods::slot(out, s) <- methods::slot(x, s), silent = TRUE)
  }
  tt <- x@timetable
  if (!is.data.frame(tt) || !nrow(tt)) return(out)
  frames <- .calendar_frames(x)
  if (!layout) {
    out@tokens <- .timetable_tokens(.timetable_labels(tt, frames))
    node <- .calendar_nodes_from_slots(x, as.data.frame(tt), frames)
    tt <- .timetable_nested(tt, frames, node)
  }
  # every timeslice is one unit wide; a timeframe named `HOUR` is in hours
  out@timetable <- if (isTRUE(width)) .timetable_width(tt, frames) else tt
  if (!methods::.hasSlot(x, "units")) {
    out@units <- if ("HOUR" %in% frames) list(HOUR = 1) else list()
  }
  if (length(out@timeframes)) {
    out@timeslices_in_frame <- .timeslices_in_frame(out@timeframes)
  }
  out
}

# The calendars an object carries, in the current form: a calendar itself, the
# calendar and the per-year calendars of a config (or settings), those of a
# model's config, and those of a scenario's settings and model. Anything else,
# and an object whose calendars are current, comes back untouched. A scenario
# keeps an average-day calendar in the block form (`typical = FALSE`): its
# parameters were built from it.
.upgrade_calendars <- function(x, typical = !methods::is(x, "scenario")) {
  if (methods::is(x, "calendar")) return(.upgrade_calendar(x, typical))
  if (methods::is(x, "config")) {
    cal <- tryCatch(x@calendar, error = function(e) NULL)
    if (methods::is(cal, "calendar") && !.calendar_is_current(cal, typical)) {
      x@calendar <- .upgrade_calendar(cal, typical)
    }
    reg <- tryCatch(x@misc$calendars, error = function(e) NULL)
    if (is.list(reg) && length(reg)) {
      old <- vapply(reg, function(cl) {
        methods::is(cl, "calendar") && !.calendar_is_current(cl, typical)
      }, logical(1))
      if (any(old)) {
        reg[old] <- lapply(reg[old], .upgrade_calendar, typical = typical)
        x@misc$calendars <- reg
      }
    }
    return(x)
  }
  if (methods::is(x, "model")) {
    cfg <- tryCatch(x@config, error = function(e) NULL)
    if (!is.null(cfg) && !.calendars_current(cfg, typical)) {
      x@config <- .upgrade_calendars(cfg, typical)
    }
    return(x)
  }
  if (methods::is(x, "scenario")) {
    st <- tryCatch(x@settings, error = function(e) NULL)
    if (!is.null(st) && !.calendars_current(st, typical)) {
      x@settings <- .upgrade_calendars(st, typical)
    }
    mod <- tryCatch(x@model, error = function(e) NULL)
    if (methods::is(mod, "model")) {
      cfg <- tryCatch(mod@config, error = function(e) NULL)
      if (!is.null(cfg) && !.calendars_current(cfg, typical)) {
        x@model <- .upgrade_calendars(mod, typical)
      }
    }
    return(x)
  }
  x
}

# TRUE when every calendar of a config (or settings) is in the current form.
.calendars_current <- function(cfg, typical = TRUE) {
  cal <- tryCatch(cfg@calendar, error = function(e) NULL)
  if (methods::is(cal, "calendar") && !.calendar_is_current(cal, typical)) {
    return(FALSE)
  }
  reg <- tryCatch(cfg@misc$calendars, error = function(e) NULL)
  if (!is.list(reg)) return(TRUE)
  all(vapply(reg, function(cl) {
    !methods::is(cl, "calendar") || .calendar_is_current(cl, typical)
  }, logical(1)))
}

#' Bring a calendar to the current form
#'
#' @description
#' Returns a [calendar][class-calendar] in the form the package works on: the
#' timeslice names of each timeframe in the timeframe columns of the
#' timetable, no `timeslice` column, the columns `share`, `weight` and
#' `width`, and the slots `tokens` and `units`.
#'
#' * A calendar that keeps the labels of each timeframe in its timetable
#'   (`HOUR = "h00"`) and the names of the finest timeslices in a `timeslice`
#'   column gets the timeslice names in the timeframe columns.
#' * A calendar without `width` gets the column, 1 for every timeslice, and a
#'   calendar without `units` gets the slot, with `HOUR = 1` when it has the
#'   timeframe `HOUR`.
#' * A finest timeframe named `HOURTYPE` whose timeslices have the share of
#'   one hour and their length in `width` is renamed `HOUR`. One whose
#'   timeslices carry their own length as the share is an ordinary timeframe
#'   and keeps its name.
#' * A calendar that holds the hours of an average day as blocks (a finest
#'   timeframe `DAYHOUR`, each share the hours the timeslice stands for,
#'   weight 1, no `width` column) becomes one of hours: the timeframe is
#'   `HOUR`, each share is one hour, the hours go to `weight` and the width is
#'   1. Timeslice names are kept. A message reports the conversion:
#'   per-timeslice data on the calendar is then that of one hour, so a model
#'   built on the block form has to be rebuilt, with its objects declared at
#'   `timeframe = "HOUR"`. The calendar of an interpolated scenario is left in
#'   the form its parameters were built from.
#'
#' @details
#' The tokens are recovered from the labels of the old timetable before it is
#' rewritten; a timeframe whose labels belong to no registered token gets no
#' entry. Apart from the block form (above), the timeslice names, shares,
#' weights and every other slot are kept, so a model gives the same sets and
#' parameters on the upgraded calendar.
#' `timeslices_in_frame` is recounted and equals `lengths(timeframes)`.
#'
#' The upgrade is applied automatically where calendars enter the package:
#' [load_model()], [load_scenario()], [newModel()], [setCalendar()],
#' [interpolate_model()] and the functions that take a calendar as an
#' argument. Calling it directly is needed only for an object read by other
#' means (`readRDS()`, `load()`) and inspected before it is used.
#'
#' The content hash of a model or scenario covers its calendar, so
#' [model_hash()] of an upgraded object differs from the hash recorded when it
#' was saved in the earlier form.
#'
#' @param x a `calendar`, or a `model`, `scenario`, `config` or `settings`
#'   object, whose calendars (the main one and those assigned to particular
#'   years) are upgraded.
#' @return An object of the class of `x` with its calendars in the current
#'   form; `x` itself when they already are.
#' @seealso [newCalendar()], [en_calendars]
#' @export
#' @examples
#' cal <- upgrade_model_calendar(en_calendars$s4_h24)
#' head(cal@timetable, 3)
#' cal@tokens
#' identical(upgrade_model_calendar(cal), cal)
upgrade_model_calendar <- function(x) {
  ok <- methods::is(x, "calendar") || methods::is(x, "config") ||
    methods::is(x, "model") || methods::is(x, "scenario")
  if (!ok) {
    stop("`x` must be a calendar, or a model, scenario, config or settings ",
         "object.", call. = FALSE)
  }
  .upgrade_calendars(x)
}


#### migrated from class-timeslice ####
# the functions below to be review/rewritten







