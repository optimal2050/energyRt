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
#' no separate `timeslice` column. `share` and `weight` follow.
#'
#' The label of a timeslice inside its parent (`h00` for `m01_h00`) is not
#' stored. It is the timeslice name without the leading part shared with the
#' parent's name, and `tokens` records which `timescales` vocabulary the labels
#' of a timeframe come from.
#'
#' A calendar saved by an earlier version, with labels in the timeframe columns
#' and a `timeslice` column, is brought to this form by
#' [upgrade_model_calendar()].
#'
#' @md
#' @slot name `r get_slot_doc("calendar", "name")`
#' @slot desc `r get_slot_doc("calendar", "desc")`
#' @slot timeframes `r get_slot_doc("calendar", "timeframes")`
#' @slot tokens `r get_slot_doc("calendar", "tokens")`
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
#'   timeframe holding the timeslice names of that timeframe, then `share` and
#'   `weight`. The finest timeframe column names the rows.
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
  .timetable_nested(dtf)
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
#' \describe{
#'   \item{ANNUAL}{character, annual, the top level of timeframes}
#'   \item{TIMEFRAME2}{character, (optional) first subannual level of timeframes}
#'   \item{TIMEFRAME3}{character, (optional) second subannual level of timeframes}
#'   \item{...}{character, (optional) further subannual levels of timeframes}
#'   \item{timeslice}{character, (optional, labels layout only) names of the timeslices of the lowest level of timeframes, used when they name every row uniquely. If not specified, they are composed with the formula: `{TIMESLICE2}_{TIMESLICE3}...`}
#'   \item{share}{numeric, the share of the year the row covers}
#'   \item{weight}{numeric, (optional) the number of times the row recurs in the year, see `year_fraction`}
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
    ...) {
  if (is.data.frame(timetable)) {
    colnames(timetable) <- .rename_slice_compat(colnames(timetable),
                                                "timetable")
  }
  obj <- .init_calendar(timetable = timetable, year_fraction = year_fraction,
                        tokens = .check_tokens(tokens, timetable))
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
.TIMETABLE_RESERVED <- c("timeslice", "share", "weight", "year")

# Timeframe columns of a timetable, coarsest first.
.timetable_frames <- function(tt) setdiff(names(tt), .TIMETABLE_RESERVED)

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
.check_timetable <- function(dtf, year_fraction = 1) {
  dtf <- as.data.frame(dtf)
  w <- dtf[["weight"]] # checked after the shares, at the end
  dtf <- dtf[, setdiff(names(dtf), "weight"), drop = FALSE]
  sl <- .timetable_leaves(dtf, setdiff(names(dtf), c("timeslice", "share")))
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
  if (round(sum(dtf$share) - year_fraction, 7) != 0) {
    stop(
      "Sum of timeslice shares must be equal to the given year_fraction = ",
      year_fraction, ", check: ", sum(dtf$share)
    )
  }
  # full year
  ll <- do.call(paste, c(unname(as.list(lab)), sep = "."))
  if (anyDuplicated(ll)) {
    stop(paste('duplicated sets in time-timeslices. ("',
      paste(ll[duplicated(ll)], collapse = '", "'), '").',
      sep = ""
    ))
  }
  # `weight` annualises a sample: `share * weight` sums to a full year whatever
  # `year_fraction` is. A non-annualising sum only WARNS, naming the factor:
  # `.complete_calendar()` normalises the weights it derives
  # (`wh / sum(wh * sh)`), so the calendar is right either way and a declared
  # weight is never discarded -- representative periods carry weights that
  # cannot be derived from `share`. Zero, negative and non-finite ARE refused:
  # they reach `@timeslice_share` as Inf / NaN.
  # Absent on the `make_timetable()` path, which validates before filling it.
  if (!is.null(w)) {
    if (!is.numeric(w)) {
      stop("The time-timeslices `weight` column must be numeric, got ",
           class(w)[1])
    }
    jj <- !is.finite(w) | w <= 0
    if (any(jj)) {
      stop(paste('timeslice `weight` must be finite and positive, check: "',
        paste(sl[jj], collapse = '", "'), '"',
        sep = ""
      ))
    }
    sw <- sum(dtf$share * w)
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

# Nominal length of ONE member of each core timeframe. A frame named after a
# time unit declares how long its members are; `share` has to agree.
.TIMEFRAME_HOURS <- c(YEAR = 8760, QUARTER = 2190, SEASON = 2190,
                      MONTH = 730.5, WEEK = 168, MWEEK = 168,
                      YDAY = 24, MDAY = 24, HOUR = 1, WHOUR = 1,
                      MINUTE = 1 / 60, SECOND = 1 / 3600)

# Warn when a leaf frame's slices are LONGER than the unit the frame is named
# after -- 24 slices called HOUR that are 91 hours each.
#
# `share` is the only duration the LP has, and every per-slice bound is scaled
# by it, so an inflated share makes the storage chain step 91 hours at a time
# and the reservoir comes out 91 times too large. Costs and annual totals stay
# right, which is why this goes unnoticed: the error is confined to whatever
# carries state between timeslices.
#
# The repetition belongs in `weight`, which reaches only the cost and
# cumulative equations: share = the length of ONE piece, weight = how many
# times it recurs. Calendar units are not all equal -- January is 744 h against
# a nominal 730.5 -- so anything under 1.5 is unit irregularity, not
# repetition. Frames with no nominal length (HOURTYPE, DAYTYPE, WDAY) are
# representative by name and are left alone.
.warn_representative_share <- function(timetable, name = "", where = "") {
  # `obj@name` is character(0) on a calendar built without one, and nzchar()
  # on it returns logical(0), which `if` refuses
  name <- if (length(name) == 1L && !is.na(name)) as.character(name) else ""
  where <- if (length(where) == 1L && !is.na(where)) as.character(where) else ""
  if (!is.data.frame(timetable) || !nrow(timetable)) return(invisible(NULL))
  cols <- .timetable_frames(timetable)
  if (!length(cols)) return(invisible(NULL))
  leaf <- cols[length(cols)]
  if (!leaf %in% names(.TIMEFRAME_HOURS)) return(invisible(NULL))
  cyc <- as.numeric(timetable$share) * 8760 / .TIMEFRAME_HOURS[[leaf]]
  if (!length(cyc) || anyNA(cyc) || !all(is.finite(cyc))) {
    return(invisible(NULL))
  }
  if (max(cyc) < 1.5) return(invisible(NULL))
  rng <- if (abs(diff(range(cyc))) < 1e-6) signif(cyc[1], 6) else
    paste(signif(range(cyc), 6), collapse = "-")
  warning("calendar ", if (nzchar(name)) paste0("'", name, "' ") else "",
          "is representative at '", leaf, "': its slices span ", rng,
          " x the length of one ", leaf, ". `share` carries the repetition, ",
          "so anything with state between timeslices -- storage above all -- ",
          "is scaled by it and comes out ", rng, " times too large. Declare ",
          "the repetition in `weight` and leave `share` at the length of one ",
          leaf, "; `Sum(share * weight)` must still be 1.",
          if (nzchar(where)) paste0(" (", where, ")") else "",
          call. = FALSE)
  invisible(cyc)
}

# internal function to populate all slots of `calendar` from given calendar@timetable
.complete_calendar <- function(obj, year_fraction = 1, ref = NULL,
                               tokens = NULL) {
  if (nrow(obj@timetable) == 0) {
    warning('no timeslices desc, using default: "ANNUAL"')
    obj@timetable <- make_timetable()
  } else if (is.null(obj@timetable[["weight"]])) {
    obj@timetable <- mutate(
      obj@timetable,
      weight = 1 / sum(obj@timetable$share)
    )
  }
  # validate the timetable
  .check_timetable(obj@timetable, year_fraction = year_fraction)
  .warn_representative_share(obj@timetable, name = obj@name,
                             where = "newCalendar()")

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
  # Timeframe contract: the top (ANNUAL) slice is FULL-YEAR magnitude --
  # share = weight = 1 regardless of sampling -- while sub-annual slices
  # keep their true duration shares (summing to year_fraction) and weight
  # 1/year_fraction. Sums crossing into ANNUAL annualize via
  # pTimesliceAgg = weight[child]/weight[parent] = 1/year_fraction; every
  # sub-annual level keeps sum(share * weight) == 1.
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
    sh <- tapply(dtf$share, timeslice_names, sum)
    wh <- tapply(dtf$share * dtf$weight, timeslice_names, sum) / sh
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
                           tokens = NULL) {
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
  .complete_calendar(tsl, year_fraction = year_fraction, tokens = tokens)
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
# A calendar is in the current form when it carries the `tokens` slot and its
# timetable has no `timeslice` column.
.calendar_is_current <- function(x) {
  methods::.hasSlot(x, "tokens") && is.null(x@timetable[["timeslice"]])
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
.upgrade_calendar <- function(x) {
  if (!methods::is(x, "calendar") || .calendar_is_current(x)) return(x)
  out <- methods::new("calendar")
  for (s in methods::slotNames("calendar")) {
    if (!methods::.hasSlot(x, s)) next
    # a slot whose stored type no longer matches the class keeps the prototype
    try(methods::slot(out, s) <- methods::slot(x, s), silent = TRUE)
  }
  tt <- x@timetable
  if (!is.data.frame(tt) || !nrow(tt)) return(out)
  frames <- .calendar_frames(x)
  out@tokens <- .timetable_tokens(.timetable_labels(tt, frames))
  node <- .calendar_nodes_from_slots(x, as.data.frame(tt), frames)
  out@timetable <- .timetable_nested(tt, frames, node)
  if (length(out@timeframes)) {
    out@timeslices_in_frame <- .timeslices_in_frame(out@timeframes)
  }
  out
}

# The calendars an object carries, in the current form: a calendar itself, the
# calendar and the per-year calendars of a config (or settings), those of a
# model's config, and those of a scenario's settings and model. Anything else,
# and an object whose calendars are current, comes back untouched.
.upgrade_calendars <- function(x) {
  if (methods::is(x, "calendar")) return(.upgrade_calendar(x))
  if (methods::is(x, "config")) {
    cal <- tryCatch(x@calendar, error = function(e) NULL)
    if (methods::is(cal, "calendar") && !.calendar_is_current(cal)) {
      x@calendar <- .upgrade_calendar(cal)
    }
    reg <- tryCatch(x@misc$calendars, error = function(e) NULL)
    if (is.list(reg) && length(reg)) {
      old <- vapply(reg, function(cl) {
        methods::is(cl, "calendar") && !.calendar_is_current(cl)
      }, logical(1))
      if (any(old)) {
        reg[old] <- lapply(reg[old], .upgrade_calendar)
        x@misc$calendars <- reg
      }
    }
    return(x)
  }
  if (methods::is(x, "model")) {
    cfg <- tryCatch(x@config, error = function(e) NULL)
    if (!is.null(cfg) && !.calendars_current(cfg)) {
      x@config <- .upgrade_calendars(cfg)
    }
    return(x)
  }
  if (methods::is(x, "scenario")) {
    st <- tryCatch(x@settings, error = function(e) NULL)
    if (!is.null(st) && !.calendars_current(st)) {
      x@settings <- .upgrade_calendars(st)
    }
    mod <- tryCatch(x@model, error = function(e) NULL)
    if (methods::is(mod, "model")) {
      cfg <- tryCatch(mod@config, error = function(e) NULL)
      if (!is.null(cfg) && !.calendars_current(cfg)) {
        x@model <- .upgrade_calendars(mod)
      }
    }
    return(x)
  }
  x
}

# TRUE when every calendar of a config (or settings) is in the current form.
.calendars_current <- function(cfg) {
  cal <- tryCatch(cfg@calendar, error = function(e) NULL)
  if (methods::is(cal, "calendar") && !.calendar_is_current(cal)) return(FALSE)
  reg <- tryCatch(cfg@misc$calendars, error = function(e) NULL)
  if (!is.list(reg)) return(TRUE)
  all(vapply(reg, function(cl) {
    !methods::is(cl, "calendar") || .calendar_is_current(cl)
  }, logical(1)))
}

#' Bring a calendar to the current form
#'
#' @description
#' Returns a [calendar][class-calendar] in the form the package works on. A
#' calendar saved by an earlier version keeps the labels of each timeframe in
#' its timetable (`HOUR = "h00"`) and the names of the finest timeslices in a
#' `timeslice` column. The current form holds the timeslice names of each
#' timeframe in the timeframe columns (`HOUR = "m01_h00"`), has no `timeslice`
#' column, and records the `timescales` token of each timeframe in `tokens`.
#'
#' @details
#' The tokens are recovered from the labels of the old timetable before it is
#' rewritten; a timeframe whose labels belong to no registered token gets no
#' entry. The timeslice names, shares, weights and every other slot are kept,
#' so a model gives the same sets and parameters on the upgraded calendar.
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
#' @seealso [newCalendar()], [calendars]
#' @export
#' @examples
#' cal <- upgrade_model_calendar(topia$modules$calendars$s4_h24)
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







