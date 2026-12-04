# check <- function(...) UseMethod("check")

#' An S4 class to represent model/scenario planning horizon with intervals (year-steps)
#' @name class-horizon
#' 
#' @slot name `r get_slot_doc("horizon", "name")`
#' @slot desc `r get_slot_doc("horizon", "desc")`
#' @slot period `r get_slot_doc("horizon", "period")`
#' @slot intervals `r get_slot_doc("horizon", "intervals")`
#' @slot base_year `r get_slot_doc("horizon", "base_year")`
#' @slot misc `r get_slot_doc("horizon", "misc")`
#'
#' @rdname class-horizon
#' @family settings model scenario
#' @include generics.R
#' @export
setClass(
  "horizon",
  representation(
    name = "character",
    desc = "character",
    period = "integer",
    intervals = "data.table",
    base_year = "integer",
    misc = "list"
  ),
  prototype(
    name = character(),
    desc = character(),
    period = integer(),
    base_year = integer(),
    intervals = data.table(
      start = integer(),
      mid = integer(),
      end = integer(),
      label = character()
    ),
    misc = list()
  )
)

setMethod("initialize", "horizon", function(.Object, ...) {
  .refuse_initialize_dots("horizon", "newHorizon", ...)
  .Object
})

# Functions and methods to define and set model horizon

#' Create a new object of class 'horizon'
#'
#' @description 
#' The function creates a new object of class 'horizon' that represents the planning horizon of the model/scenario.
#' 
#' @rdname newHorizon
#'
#' @param name `r get_slot_doc("horizon", "name")` 
#' @param period (optional) integer vector with a range or a sequence of years to define
#' the full period of the model/scenario. If not provided, the range of 'intervals' will be used. 
#' @param intervals (optional) either data.frame or integer vector. 
#' The data.frame must have `start`, `mid`, and `end` columns with modeled interval. 
#' An optional `label` column gives each milestone a display name; it is filled
#' from `mid` when absent, must be unique, and is presentation only -- the model
#' key for a period stays the integer `mid`. See [year_label()].
#' The vector will be considered as lengths of each modeled interval in period.
#' @param desc `r get_slot_doc("horizon", "desc")`
#' @param misc `r get_slot_doc("horizon", "misc")`
#' @param object the `horizon` or `config` object to update.
#' @param obj the `config` object, for the `setHorizon` method.
#' @param ... named slots with new values.
#' @param warn_nodata logical; warn when the update is called with no data.
#' @param force_BY_interval_to_1_year logical, if TRUE (default), the base-year (first) interval will be forced to one year.
#' @param base_year a single integer year, or `NULL` (the default) for a
#' horizon every year of which is optimised. The marked year is GIVEN rather
#' than decided: it is interpolated as any other year and what it holds can be
#' carried forward as stock, but it is not passed to the solver -- its own
#' solution comes from a separate solve. Milestones **before** it are
#' historical and leave the model altogether, remaining interpolation anchors
#' only. Must name a milestone of this horizon, and cannot be its last.
#' See the `horizon_segment` argument of [interpolate_model()].
#' @param mid_is_end logical, if TRUE, the mid-year will be set to the end of the interval.
#' @param mid_is_start logical, if TRUE, the mid-year will be set to the start of the interval.
#'
#' @family horizon config settings model scenario
#'
#' @return An object of class 'horizon'
#'
#' @examples
#' newHorizon(2020:2050)
#' newHorizon(2020:2030, desc = "One-year intervals")
#' newHorizon(2020:2030, c(1, 2, 5, 10), desc = "Different length intervals")
#' newHorizon(2020:2035, c(1, 2, 5, 5, 5))
#' newHorizon(2020:2050, c(1, 2, 5, 7, 1))
#'
#' newHorizon(intervals = data.frame(
#'   start = c(2030, 2031, 2034),
#'   mid =   c(2030, 2032, 2037),
#'   end =   c(2030, 2033, 2040)),
#'   desc = "Explicit assignment of intervals via data.frame"
#'   )
#'
#' newHorizon(period = 2020:2050,
#'            intervals = data.frame(
#'              start = c(2030, 2031, 2034),
#'              mid =   c(2030, 2032, 2037),
#'              end =   c(2030, 2033, 2040)),
#'              desc = "The period will be trimmed to the scope of intervals")
#'
#' newHorizon(2020:2050, c(3, 2, 5, 10),
#'            desc = "Pay attention to the length of the first interval")
#'
#' # Explicit display labels; `mid` remains the model key
#' newHorizon(intervals = data.frame(
#'   start = c(2025, 2030),
#'   mid   = c(2025, 2030),
#'   end   = c(2029, 2034),
#'   label = c("FY2025-26", "FY2030-31")))
#'
#' newHorizon(period = 2020:2040,
#'            intervals = data.frame(
#'              start = c(2030, 2032, 2035),
#'              mid =   c(2031, 2033, 2037),
#'              end =   c(2032, 2034, 2040)))
#' @export
newHorizon <- function(
    period = NULL,
    intervals = NULL,
    mid_is_end = FALSE,
    mid_is_start = FALSE,
    force_BY_interval_to_1_year = TRUE,
    base_year = NULL,
    desc = NULL,
    name = NULL,
    misc = NULL
    ) {
  h <- new("horizon")
  if (!is.null(misc)) {
    stopifnot(is.list(misc))
    h@misc <- misc
  }
  if (!is.null(desc)) {
    stopifnot(is.character(desc))
    h@desc <- as.character(desc)
  }
  if (!is.null(name)) {
    stopifnot(is.character(name))
    .assert_object_name(as.character(name), what = "horizon")
    h@name <- as.character(name)
  }
  if (mid_is_end & mid_is_start) {
    stop("Only one of parameters 'mid_is_end' and  'mid_is_start' can be TRUE")
  }

  if (!is.null(period)) {
    .check_integer(period, ": period")
    period <- min(period):max(period) |> as.integer()
  }

  if (!is.null(intervals)) {
    if (is.data.frame(intervals)) {
      .check_intervals(intervals)
      intervals <- as.data.table(intervals)
      if (is.null(intervals[["label"]])) {
        intervals$label <- rep(NA_character_, nrow(intervals))
      }
      intervals <- intervals[order(start)]
      int_range <- as.list(intervals)[c("start", "mid", "end")] |>
        unlist() |>
        range() |>
        as.integer()
      # next step: merge the data.frame with `period`
    } else if (is.numeric(intervals)) {
      if (is.null(period)) {
        stop(
          "When `intervals` is an integer vector with length of intervals, ",
          "`period` must be a vector (or range) of modeled period."
        )
      }
      .check_integer(intervals, ": intervals")
      intervals <- as.integer(intervals)
      if (force_BY_interval_to_1_year && intervals[1] != 1) {
        # adjusting BY length to 1
        intervals <- c(1L, intervals)
        if (length(intervals) > 1 && intervals[2] > 1) {
          intervals[2] <- intervals[2] - 1L
        }
      }
      intervals <- data.table(
        start = period[1] + cumsum(c(0, intervals[-length(intervals)])),
        mid = as.integer(rep(NA, length(intervals))),
        end = period[1] + cumsum(intervals) - 1
      )
      intervals$mid <- trunc(.5 * (intervals[, "start"] + intervals[, "end"]))

      intervals <- intervals[start >= period[1] & start <= max(period), ]
      nr <- nrow(intervals)
      if (intervals$end[nr] > max(period)) {
        intervals$end[nr] <- max(period)
        intervals$mid[nr] <- round(mean(intervals$start[nr], intervals$end[nr]))
      }
      int_range <- as.list(intervals)[c("start", "mid", "end")] |>
        unlist() |>
        as.vector() |>
        range() |>
        as.integer()
      period <- period[period >= min(int_range) & period <= max(int_range)]
      h@period <- period
      if (mid_is_end) intervals$mid <- intervals$end
      if (mid_is_start) intervals$mid <- intervals$start
      h@intervals <- .fill_interval_labels(intervals)
      # `base_year` is applied on EVERY return path: this branch used to
      # return before the assignment at the end of the function, so a
      # base year declared with a numeric `intervals` was discarded in
      # silence -- which is how TOPIA's horizon lost its own.
      h <- .finish_horizon(h, base_year)
      return(h)
    }
  } else if (!is.null(period)) { # intervals == NULL
    intervals <- data.table(
      start = as.integer(period),
      mid = as.integer(period),
      end = as.integer(period)
    )
    h@period <- period
    if (mid_is_end) intervals$mid <- intervals$end
    if (mid_is_start) intervals$mid <- intervals$start
    h@intervals <- .fill_interval_labels(intervals)
    h <- .finish_horizon(h, base_year)
    return(h) # one year steps
  } else if (is.null(period)) { # no data
    # a base year on an empty horizon has nothing to mark: `.check_base_year()`
    # says so rather than dropping it
    h <- .finish_horizon(h, base_year)
    return(h) # empty
  }

  if (is.null(period)) {
    period <- min(int_range):max(int_range) |> as.integer()
  } else { # merge `period` vector with `intervals` data.table
    period <- seq(max(min(int_range), min(period)),
      min(max(int_range), max(period)),
      by = 1L
    ) |> as.integer()
    intervals <- intervals[start >= min(period) & end <= max(period), ]
  }

  # Check & fix BY interval
  if (force_BY_interval_to_1_year && nrow(intervals) > 0 &&
    (intervals$mid[1] != intervals$start[1] ||
      intervals$end[1] != intervals$start[1]) ||
    (nrow(intervals) > 1 && diff(intervals$mid[1:2] > 1))) {
    # warning("Adjusting base-year interval to be one-year.")
    int_BY <- intervals[1, ]
    .baseyear_start <- int_BY$start[1]
    for (.c in c("start", "mid", "end")) int_BY[[.c]][1] <- .baseyear_start
    intervals <- rbind(int_BY, intervals)
    intervals$start[2] <- intervals$end[1] + 1L
    intervals$mid[2] <- intervals$start[1] + 1L
    intervals$label[2] <- NA_character_
    # Rebuilt column by column to coerce the four it owns, so anything ELSE on
    # the table has to be carried over explicitly or it is dropped here and
    # nowhere else: `.check_intervals()` ignores unknown columns and
    # `.fill_interval_labels()` preserves them. `calendar` is the live case --
    # a per-year calendar assignment would vanish on a horizon that forces its
    # base-year interval to one year.
    .extra <- setdiff(names(intervals), c("start", "mid", "end", "label"))
    .keep <- if (length(.extra)) {
      as.data.table(intervals)[, .extra, with = FALSE]
    } else {
      NULL
    }
    intervals <- data.table(
      start = as.integer(intervals$start),
      mid = as.integer(intervals$mid),
      end = as.integer(intervals$end),
      label = as.character(intervals$label)
    )
    if (!is.null(.keep)) intervals <- cbind(intervals, .keep)
    intervals <- intervals[order(start)]
    .check_intervals(intervals) # double-check
  }
  h@period <- period
  if (mid_is_end) intervals$mid <- intervals$end
  if (mid_is_start) intervals$mid <- intervals$start
  h@intervals <- .fill_interval_labels(intervals)
  h <- .finish_horizon(h, base_year)
  return(h)
}

# Applied on EVERY return path of newHorizon(): the base year, and a warning
# for period years that no interval covers.
#
# A period year outside every interval is modelled by nothing -- it is in the
# horizon's span but carries no milestone, so no cost, demand or emission of
# that year enters the problem. That is a legitimate way to build a snapshot
# horizon, and it is also what a mistyped interval table looks like, so it is
# reported rather than refused.
#' @noRd
.finish_horizon <- function(h, base_year) {
  if (!is.null(base_year)) h@base_year <- .check_base_year(base_year, h)
  if (length(h@period) && nrow(h@intervals)) {
    covered <- unlist(Map(seq.int, h@intervals$start, h@intervals$end),
                      use.names = FALSE)
    gap <- setdiff(as.integer(h@period), as.integer(covered))
    # Years before the base year enter no LP whatever the intervals say --
    # history anchors interpolation and leaves the model -- so only the
    # projection span is reported. A lone historical milestone followed by a
    # hole is ordinary practice, not a mistake.
    if (length(h@base_year)) gap <- gap[gap >= min(h@base_year)]
    if (length(gap)) {
      span <- if (length(h@base_year)) {
        sum(as.integer(h@period) >= min(h@base_year))
      } else {
        length(h@period)
      }
      warning("newHorizon(): ", length(gap), " of ", span,
              " year(s) in the period belong to no interval and are modelled ",
              "by nothing (", .horizon_runs(gap), "). Each milestone stands ",
              "for its own interval only, so flows in these years do not ",
              "enter the problem.", call. = FALSE)
    }
  }
  h
}

# Collapse a year vector to runs, so a warning names 2026-2029 rather than
# every year in it.
#' @noRd
.horizon_runs <- function(y) {
  y <- sort(unique(as.integer(y)))
  brk <- c(0L, which(diff(y) != 1L), length(y))
  out <- vapply(seq_len(length(brk) - 1L), function(i) {
    z <- y[(brk[i] + 1L):brk[i + 1L]]
    if (length(z) == 1L) as.character(z) else paste0(z[1], "-", z[length(z)])
  }, character(1))
  if (length(out) > 4L) {
    paste0(paste(out[1:4], collapse = ", "), ", ...")
  } else {
    paste(out, collapse = ", ")
  }
}

# The base year is ONE milestone of this horizon, and cannot be its last --
# a horizon with nothing left to project is not a horizon. Milestones before
# the base year are historical and leave the model altogether
# (`.baseyear_split()`), which is why there is never more than one.
# Validated here rather than in a setValidity() so the message can name the
# milestones on offer; `horizon` has no validity method today.
.check_base_year <- function(base_year, h) {
  if (is.logical(base_year)) {
    stop("`base_year` is a year, not a flag: name the milestone itself ",
         "(base_year = 2025), or NULL to optimise every year.", call. = FALSE)
  }
  .check_integer(base_year, ": base_year")
  baseyear <- unique(as.integer(base_year))
  if (length(baseyear) != 1L) {
    stop("`base_year` is a single year (got ", length(baseyear),
         "). Milestones before it are historical and leave the model, so ",
         "there is never more than one.",
         call. = FALSE)
  }
  mids <- as.integer(h@intervals$mid)
  if (!length(mids)) {
    stop("`base_year` needs a horizon with intervals to mark.", call. = FALSE)
  }
  if (!(baseyear %in% mids)) {
    stop("base_year ", baseyear, " is not a milestone of this horizon. ",
         "Milestones: ", paste(mids, collapse = ", "), ".", call. = FALSE)
  }
  if (!any(mids > baseyear)) {
    stop("base_year ", baseyear, " is this horizon's last milestone, leaving ",
         "nothing to project. Milestones: ", paste(mids, collapse = ", "),
         ".", call. = FALSE)
  }
  baseyear
}

# `intervals` is DERIVED from `period` by `newHorizon()`, and `.data2slots()`
# writes slots one at a time: a new `period` left the old milestones standing,
# naming years the horizon no longer covers. Rebuilding them here would be
# worse than refusing -- `intervals` carries `calendar` and `weight` columns
# that `newHorizon(period = )` cannot know to preserve, so they would be
# dropped in silence. `intervals` itself stays settable, which is what the
# label fill below exists for.
.horizon_derived_from_period <- "period"


#' @family update horizon
#' @method update horizon
#' @rdname newHorizon
#' @export
setMethod("update", "horizon", function(object, ..., warn_nodata = TRUE) {
  if (any(.horizon_derived_from_period %in% names(list(...)))) {
    stop("update(horizon): `period` derives `intervals`, so it cannot be set ",
         "here -- the milestones would go on naming the old years.
",
         "  Build the horizon instead: newHorizon(period = ...).", call. = FALSE)
  }
  # cf <- .data2slots("config", object, ..., warn_nodata = FALSE)
  object <- .data2slots("horizon", object, ...,
    # ignore_args = c("name", "desc"),
    warn_nodata = warn_nodata
  )
  # `.data2slots()` fills the slot column-wise and never sees the label rule,
  # so an `intervals` table given without `label` would land all-NA.
  object@intervals <- .fill_interval_labels(object@intervals)
  object
})


# `label` is the display name of a milestone; the model key stays the integer
# `mid`, so an unlabelled horizon reads exactly as before. Called after the
# `mid_is_end` / `mid_is_start` rewrite so a derived label matches the final
# `mid`. An explicit label is never overwritten.
.fill_interval_labels <- function(intervals) {
  intervals <- as.data.table(intervals)
  if (nrow(intervals) == 0L) {
    if (is.null(intervals[["label"]])) intervals$label <- character()
    return(intervals[])
  }
  lb <- intervals[["label"]]
  if (is.null(lb)) lb <- rep(NA_character_, nrow(intervals))
  lb <- as.character(lb)
  ii <- is.na(lb) | !nzchar(trimws(lb))
  if (any(ii)) lb[ii] <- as.character(intervals[["mid"]][ii])
  data.table::set(intervals, j = "label", value = lb)
  data.table::setcolorder(
    intervals,
    c("start", "mid", "end", "label",
      setdiff(names(intervals), c("start", "mid", "end", "label")))
  )
  intervals[]
}

.check_integer <- function(x, msg_end = NULL, skip_null = TRUE) {
  if (is.null(x) & skip_null) {
    return(invisible(NULL))
  }
  if (!is.numeric(x)) stop("Expecting integer values", msg_end)
  y <- x - as.integer(x)
  if (!all(y == 0)) {
    stop(
      "Non-integer values with fractions aassigned to integer parameter",
      msg_end
    )
  }
  return(invisible(NULL))
}

.check_intervals <- function(x, ...) {
  # class
  if (!is.data.frame(x)) stop("Expecting `data.frame`")
  # columns
  if (any(sapply(c("start", "mid", "end"), function(i) is.null(x[[i]])))) {
    stop('The `intervals` table must have "start", "mid", and "end" columns')
  }
  # columns' class
  for (i in c("start", "mid", "end")) {
    .check_integer(x[[i]], paste0(": intefvals$", i))
  }

  # `calendar` is optional: it names the calendar a milestone is solved on,
  # resolved against `config@misc$calendars` at interpolation. NA (or an absent
  # column) means the model calendar, which is every horizon written before
  # per-year calendars existed. The NAME is not checked here -- a horizon does
  # not know the config it will join -- only the shape.
  if (!is.null(x[["calendar"]])) {
    cl <- x[["calendar"]]
    if (!is.character(cl) && !all(is.na(cl))) {
      stop("`intervals$calendar` must be a character column of calendar names")
    }
    cl <- as.character(cl)
    if (any(!is.na(cl) & !nzchar(trimws(cl)))) {
      stop("`intervals$calendar` must not contain empty strings; use NA for ",
           "the model calendar")
    }
  }

  # `weight` is optional: the YEAR half of the objective weight, how much a
  # milestone's costs count in `eqObjective`. NA (or an absent column) means 1,
  # which is every horizon written before the weight existed. Strictly
  # positive: 0 would leave the milestone's dispatch cost-free and its solution
  # arbitrary among many, and a negative weight would reward cost.
  if (!is.null(x[["weight"]])) {
    wt <- suppressWarnings(as.numeric(x[["weight"]]))
    if (length(wt) != NROW(x) || any(!is.na(x[["weight"]]) & is.na(wt))) {
      stop("`intervals$weight` must be a numeric column")
    }
    bad <- !is.na(wt) & (!is.finite(wt) | wt <= 0)
    if (any(bad)) {
      stop("`intervals$weight` must be finite and > 0; got ",
           paste(unique(x[["weight"]][bad]), collapse = ", "),
           ".\n  Use NA (or 1) for a milestone that counts in full. ",
           "A weight ",
           "of 0 would leave that milestone's costs out of the objective ",
           "entirely, so its dispatch would be cost-free and the solution ",
           "arbitrary among many.")
    }
  }

  # `label` is optional on input and filled from `mid` when absent; NA is
  # allowed here because the fill runs after the `mid_is_end`/`mid_is_start`
  # rewrite, later than this check.
  if (!is.null(x[["label"]])) {
    lb <- x[["label"]]
    if (!is.character(lb) && !all(is.na(lb))) {
      stop("`intervals$label` must be a character column")
    }
    lb <- as.character(lb)
    if (any(!is.na(lb) & !nzchar(trimws(lb)))) {
      stop("`intervals$label` must not contain empty strings")
    }
    if (anyDuplicated(lb[!is.na(lb)]) != 0) {
      stop("`intervals$label` must be unique: ",
           paste(unique(lb[!is.na(lb)][duplicated(lb[!is.na(lb)])]),
                 collapse = ", "))
    }
  }
  # NAs
  .num_cols <- intersect(c("start", "mid", "end"), colnames(x))
  if (any(is.na(as.data.frame(x)[, .num_cols, drop = FALSE]))) {
    stop("NA values are not allowed in `intervals` table")
  }
  # consistency of the data
  if (any(x$mid - x$start < 0)) stop("intervals$mid must be >= intervals$start")
  if (any(x$end - x$mid < 0)) stop("intervals$end must be >= intervals$mid")
  if (any(diff(x$start <= 0), diff(x$mid <= 0), diff(x$end <= 0))) {
    stop("Data in `intervals` table mult be stricly ascending")
  }
  return(invisible(NULL))
}

## tests ####


# Milestone labels ############################################################
#
# The model key for a period is the INTEGER milestone `intervals$mid`. `label`
# is its display name, and nothing downstream of the horizon reads it: the set
# members, the parameter tables, the backend files and the decoded solution all
# stay integer. A trivial calendar anchor makes every default label
# `as.character(mid)`, so an ordinary model renders exactly as before. The
# anchor itself (`year_start`) lives on `calendar`, in R/class-calendar.R.

# Fiscal default: with a non-January anchor, model year `y` spans
# [year_start(y), year_start(y + 1)), and `y` is the STARTING Gregorian year --
# the convention `timescales::calendar_build()` documents, where Indian
# "FY 2021-22" is model year 2021.
.default_year_labels <- function(mid, year_start = NULL) {
  mid <- as.integer(mid)
  if (!length(mid)) return(character())
  ys <- if (is.null(year_start)) list(month = 1L, day = 1L) else year_start
  if (!.is_fiscal_year_start(ys)) return(as.character(mid))
  paste0("FY", mid, "-", sprintf("%02d", (mid + 1L) %% 100L))
}

# The horizon alone cannot derive a fiscal label -- it does not carry the
# calendar. `newHorizon()` therefore defaults `label` to `as.character(mid)`,
# and the fiscal form is applied here, where both objects are in reach. A label
# the user set explicitly is left alone; "still the default" means identical to
# `as.character(mid)`.
.derive_labels <- function(intervals, year_start = NULL) {
  if (is.null(intervals) || !NROW(intervals)) return(character())
  mid <- as.integer(intervals[["mid"]])
  lb <- intervals[["label"]]
  lb <- if (is.null(lb)) rep(NA_character_, length(mid)) else as.character(lb)
  ii <- is.na(lb) | !nzchar(trimws(lb)) | lb == as.character(mid)
  if (any(ii)) lb[ii] <- .default_year_labels(mid, year_start)[ii]
  lb
}

.horizon_of <- function(obj) {
  if (is.null(obj)) return(NULL)
  if (is(obj, "horizon")) return(obj)
  if (is(obj, "scenario")) return(.horizon_of(obj@settings))
  if (is(obj, "model")) return(.horizon_of(obj@config))
  if (isS4(obj) && methods::.hasSlot(obj, "horizon")) return(obj@horizon)
  if (is.list(obj)) {
    for (e in obj) {
      r <- .horizon_of(e)
      if (!is.null(r)) return(r)
    }
  }
  NULL
}

.calendar_of <- function(obj) {
  if (is.null(obj)) return(NULL)
  if (is(obj, "calendar")) return(obj)
  if (is(obj, "scenario")) return(.calendar_of(obj@settings))
  if (is(obj, "model")) return(.calendar_of(obj@config))
  if (isS4(obj) && methods::.hasSlot(obj, "calendar")) return(obj@calendar)
  if (is.list(obj)) {
    for (e in obj) {
      r <- .calendar_of(e)
      if (!is.null(r)) return(r)
    }
  }
  NULL
}

#' Display labels of the model's milestone years
#'
#' @description
#' The milestone key in a model is the integer year (`horizon@intervals$mid`).
#' `year_label()` returns the display name of each milestone: the year itself
#' for an ordinary January-start calendar, or the fiscal form (`FY2025-26`) when
#' the calendar carries a non-January `year_start`. Labels are presentation
#' only -- they never reach the solver.
#'
#' Set a label explicitly with the `label` column of the `intervals` table in
#' [newHorizon()]; an explicit label always wins over the derived one.
#'
#' @param object a `horizon`, `calendar`, `config`, `settings`, `model` or
#'   `scenario` object. A bare `horizon` has no calendar, so it never yields
#'   fiscal labels.
#'
#' @return Named character vector: labels, named by the integer milestone year.
#'
#' @family horizon calendar
#' @export
#'
#' @examples
#' year_label(newHorizon(2020:2030, c(1, 2, 5, 10)))
year_label <- function(object) {
  hor <- .horizon_of(object)
  if (is.null(hor) || !NROW(hor@intervals)) return(stats::setNames(character(), character()))
  iv <- hor@intervals
  ys <- .year_start(.calendar_of(object))
  stats::setNames(.derive_labels(iv, ys), as.character(as.integer(iv[["mid"]])))
}

# Replace an integer year column with its label, as an ORDERED factor whose
# levels follow `intervals` order. Ordered-factor rather than character keeps
# chronological sorting, grouping and discrete ggplot axes correct without a
# numeric join -- lexical order on a label like "FY5" vs "FY25" is wrong.
.relabel_years <- function(df, obj, col = "year") {
  if (is.null(df) || !NROW(df) || is.null(df[[col]])) return(df)
  if (is.factor(df[[col]])) return(df)          # already labelled
  lut <- year_label(obj)
  if (!length(lut)) return(df)
  yr <- suppressWarnings(as.integer(df[[col]]))
  key <- as.character(yr)
  out <- unname(lut[key])
  # A year outside the horizon keeps its own number rather than becoming NA.
  miss <- is.na(out)
  if (any(miss)) out[miss] <- key[miss]
  # Levels follow the NUMERIC year, so an out-of-horizon year sorts into place
  # instead of onto the end, and a label like "FY5" never sorts lexically.
  lv_lab <- c(unname(lut), out[miss])
  lv_yr <- c(suppressWarnings(as.integer(names(lut))), yr[miss])
  keep <- !duplicated(lv_lab)
  lv_lab <- lv_lab[keep][order(lv_yr[keep])]
  df[[col]] <- factor(out, levels = lv_lab, ordered = TRUE)
  df
}

# Never let labelling break a data accessor: an object with no horizon, or one
# serialised before these slots existed, yields no labels rather than an error.
.year_label_safe <- function(obj) {
  tryCatch(year_label(obj),
           error = function(e) stats::setNames(character(), character()))
}

