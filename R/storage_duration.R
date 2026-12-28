# =========================================================================== #
# storage_duration() -- split a storage level into duration bands
#
# A storage level time-series answers "how full is the store", but not the
# question people actually ask of it: how much of that energy is doing SHORT
# cycling (an evening peak) and how much is sitting there for weeks (a seasonal
# reserve)? Those have completely different economics and are served by
# completely different technologies, yet both show up as one `vStorageLevel`
# number.
#
# The decomposition below answers it by nested FLOORS. For a window of `w`
# hours,
#
#     floor_w[i] = max over the w windows of length w containing i,
#                  of the minimum level inside that window
#
# is the energy that never leaves the store across some w-hour stretch spanning
# `i` -- energy committed for at least `w` hours. Those floors are nested by
# construction (a longer window can only have a lower floor), so successive
# differences partition the level into bands with no overlap and no remainder:
#
#     >= w_k            floor_wk
#     w_j .. w_{j+1}    floor_wj - floor_w{j+1}
#     < w_1             level    - floor_w1
#
# Ported from the IDEEA figure script (`R/fMA.R` + `R/storage_duration_figure.R`
# in IDEEA-Internal-Repo), which computed the same quantity by sampling a
# left-aligned rolling minimum at every phase offset, filling down and taking a
# row-wise maximum. That is exactly a right-aligned rolling MAXIMUM of the
# rolling minimum -- the two are the same number, and the direct form is one
# pass instead of `w` of them. Fixed along the way: the hard-coded
# "Asia/Kolkata", a `browser()`, the pre-v0.80 `slice` vocabulary, and
# `vStorageStore`, which is now `vStorageLevel`.
#
# NOTE despite the original name, `fMA`, none of this is a moving AVERAGE. An
# average would blur the bands into each other and would not sum back to the
# level.
# =========================================================================== #

#' Format a number of hours as a compact human label
#' @keywords internal
#' @noRd
.sd_fmt_hours <- function(h) {
  vapply(h, function(x) {
    if (x < 24) return(paste0(x, "h"))
    if (x %% (24 * 7) == 0) return(paste0(x %/% (24 * 7), "w"))
    if (x %% 24 == 0) return(paste0(x %/% 24, "d"))
    paste0(x, "h")
  }, character(1))
}

#' The committed-energy floor for one window width
#'
#' `floor_w[i]` is the largest "never dips below" level over any window of
#' `w` consecutive points containing `i`.
#'
#' @param x numeric level series, in calendar order
#' @param w window width in points
#' @return numeric of the same length as `x`
# Replacements for the two `zoo::rollapply()` forms `.sd_floor()` used.
# `.roll_min_left(x, w)[i]` is `min(x[i .. i+w-1])`, `.roll_max_right(x, w)[i]`
# is `max(x[i-w+1 .. i], na.rm = TRUE)`; both return NA where the window runs
# off the vector, as `fill = NA` does. An all-NA window maxes to -Inf, which is
# what `max(na.rm = TRUE)` returns and `pmax(na.rm = TRUE)` does not, so the
# NAs are substituted before the running comparison.
#' @noRd
.roll_min_left <- function(x, w) {
  n <- length(x)
  out <- rep(NA_real_, n)
  m <- n - w + 1L
  if (m < 1L) return(out)
  i <- seq_len(m)
  acc <- x[i]
  for (j in seq_len(w - 1L)) acc <- pmin(acc, x[i + j])
  out[i] <- acc
  out
}

#' @noRd
.roll_max_right <- function(x, w) {
  n <- length(x)
  out <- rep(NA_real_, n)
  m <- n - w + 1L
  if (m < 1L) return(out)
  xx <- x
  xx[is.na(xx)] <- -Inf
  i <- seq_len(m)
  acc <- xx[i]
  for (j in seq_len(w - 1L)) acc <- pmax(acc, xx[i + j])
  out[seq.int(w, n)] <- acc
  out
}

#' @keywords internal
#' @noRd
.sd_floor <- function(x, w) {
  n <- length(x)
  if (w <= 1L) return(x)
  if (w >= n) return(rep(min(x, na.rm = TRUE), n))
  # rmin[s] = min(x[s .. s+w-1]) -- the floor of the window STARTING at s
  rmin <- .roll_min_left(x, w)
  # the windows containing i start at i-w+1 .. i, so take the best of those
  out <- .roll_max_right(rmin, w)
  # `fill = NA` leaves the first w-1 positions empty; with cyclic padding these
  # are inside the pad and get trimmed, so this only matters when the caller
  # padded by edge replication.
  out[is.na(out)] <- suppressWarnings(min(x, na.rm = TRUE))
  out
}

#' Add the timeslices a level series has no row for
#'
#' A solution holds no rows for zero values, so an empty store leaves gaps. The
#' windows are counted in rows: without the gaps filled, the hours before and
#' after an empty stretch would be neighbours.
#'
#' @param g level of one storage, commodity, region, year and weather year
#' @param frames named list, the timeslices of each timeframe of the calendar
#' @param keys the columns that identify the series
#' @return `g` with a zero for every missing timeslice of its own timeframe;
#'   unchanged when its timeslices belong to no timeframe of the calendar
#' @noRd
.sd_fill_zeros <- function(g, frames, keys) {
  g <- g[, c(keys, "timeslice", "value"), drop = FALSE]
  has <- as.character(g$timeslice)
  own <- Filter(function(s) all(has %in% as.character(s)), frames)
  if (length(own) == 0L) return(g)
  gap <- setdiff(as.character(own[[1L]]), has)
  if (length(gap) == 0L) return(g)
  add <- g[rep(1L, length(gap)), , drop = FALSE]
  add$timeslice <- gap
  add$value <- 0
  rbind(g, add)
}

#' Split a storage level into duration bands
#'
#' Decomposes `vStorageLevel` into how long the energy actually sits in the
#' store: the part cycling within a few hours, within a day, across a week, and
#' the part held for a month or more. The bands partition the level exactly --
#' they sum back to it at every timeslice -- so they can be stacked in an area
#' chart directly.
#'
#' @param object a solved scenario.
#' @param width integer vector of window widths in HOURS, strictly increasing.
#'   The default splits at half a day, a day, a week and 30 days, producing five
#'   bands. Widths at or above the length of the series collapse to the series
#'   minimum, which is the honest answer rather than an error.
#' @param labels optional character vector naming the bands, from shortest to
#'   longest. Must be `length(width) + 1`. Defaults to labels derived from
#'   `width`, e.g. `"<12h"`, `"12h-1d"`, `"1d-1w"`, `"1w-30d"`, `">30d"`.
#' @param cyclic how to pad the ends of the series before the rolling windows.
#'   `NA` (default) takes it from each storage's `@cycle`: a store whose cycle
#'   closes over the year genuinely continues into itself, so the head and tail
#'   are wrapped. `FALSE` repeats the edge values instead. `TRUE`/`FALSE` force
#'   one choice for every storage.
#' @param tmz time zone used to build the datetime column. `"UTC"` by default;
#'   the original IDEEA script hard-coded `"Asia/Kolkata"`, which silently moved
#'   every model's clock.
#' @param stg optional character vector restricting the storages considered.
#'
#' @return A data frame with one row per storage, commodity, region, year,
#'   weather year, timeslice and band: columns `stg`, `comm`, `region`, `year`,
#'   `wyear`, `timeslice`, `datetime`, `duration` (an ordered factor, shortest
#'   first) and `value`. Each weather year is split on its own; `wyear` is
#'   `"0"` in a scenario that names none.
#'   Timeslices in which the store is empty are included, with zeros.
#'   Zero rows if the scenario has no storage level to decompose.
#'
#' @section Reading the result:
#' A store cycling within its parent timeframe (`@cycle = "timeframe"`) cannot hold
#' energy for longer than that cycle, so its long-duration bands come out at or
#' near zero. That is a property of the model, not a failure of the split.
#'
#' @examples
#' \dontrun{
#' d <- storage_duration(scen)
#' library(ggplot2)
#' ggplot(d, aes(datetime, value, fill = duration)) +
#'   geom_area() +
#'   facet_wrap(~region)
#' }
#' @export
storage_duration <- function(object,
                             width = c(12L, 24L, 24L * 7L, 24L * 30L),
                             labels = NULL,
                             cyclic = NA,
                             tmz = "UTC",
                             stg = NULL) {
  width <- sort(unique(as.integer(width)))
  if (length(width) == 0L || any(width < 1L)) {
    stop("`width` must be one or more positive numbers of hours.", call. = FALSE)
  }
  if (is.null(labels)) {
    f <- .sd_fmt_hours(width)
    labels <- c(paste0("<", f[1]),
                if (length(f) > 1) paste0(f[-length(f)], "-", f[-1]),
                paste0(">", f[length(f)]))
  }
  if (length(labels) != length(width) + 1L) {
    stop("`labels` must have one more element than `width` (", length(width) + 1L,
         "), one per band.", call. = FALSE)
  }

  lev <- try(as.data.frame(getData(object, "vStorageLevel", merge = TRUE, process = FALSE,
                                   drop.zeros = FALSE)), silent = TRUE)
  empty <- data.frame(stg = character(), comm = character(), region = character(),
                      year = integer(), wyear = character(),
                      timeslice = character(),
                      datetime = as.POSIXct(character(), tz = tmz),
                      duration = factor(character(), levels = labels, ordered = TRUE),
                      value = numeric(), stringsAsFactors = FALSE)
  if (inherits(lev, "try-error") || is.null(lev) || !NROW(lev)) return(empty)
  if (!is.null(stg)) lev <- lev[lev$stg %in% stg, , drop = FALSE]
  if (!NROW(lev)) return(empty)

  # Which storages wrap. Read from the objects rather than from a map so this
  # works on a scenario whose maps were dropped after solving.
  fy <- tryCatch(
    apply_to_scenario_data(scen = object, classes = "storage", as_list = TRUE,
      func = function(x) {
        o <- list()
        o[[x@name]] <- data.frame(stg = x@name,
                                  fullYear = .cycle_is_year(.storage_cycle(x)),
                                  stringsAsFactors = FALSE)
        o
      }),
    error = function(e) NULL)
  fy <- if (is.null(fy) || !length(fy)) NULL else dplyr::bind_rows(fy)

  # The scenario's own calendar, not a format read back out of the timeslice
  # names. `@settings` and `@model@config` both carry one depending on how the
  # scenario was built.
  ecal <- tryCatch(object@settings@calendar, error = function(e) NULL) %||%
    tryCatch(object@model@config@calendar, error = function(e) NULL)
  cal_name <- if (methods::is(ecal, "calendar")) ecal@name else "<none>"
  cal <- .ts_calendar(ecal)
  if (is.null(cal)) {
    stop("`storage_duration()` needs the scenario's calendar to put storage ",
         "levels in time order, and this scenario carries none.", call. = FALSE)
  }

  # a milestone year may have a calendar of its own
  year_cal <- tryCatch(getYearCalendars(object), error = function(e) NULL)

  keys <- c("stg", "comm", "region", "year", "wyear")
  keys <- intersect(keys, names(lev))
  out <- lapply(split(lev, lev[keys], drop = TRUE), function(g) {
    if (!NROW(g)) return(NULL)
    own_cal <- year_cal[[as.character(g$year[1])]] %||% ecal
    if (methods::is(own_cal, "calendar")) {
      g <- .sd_fill_zeros(g, frames = own_cal@timeframes, keys = keys)
    }
    # tsl2dtm() returns the instant each timeslice STARTS at, so a month-based
    # calendar (`m12_h24`) lands on the 1st -- arbitrary but monotonic, which
    # is all the ordering needs.
    dtm <- tryCatch(
      timescales::tsl2dtm(g$timeslice, cal, year = g$year, tz = tmz),
      error = function(e) NULL)
    if (is.null(dtm) || all(is.na(dtm))) return(NULL)
    g$datetime <- dtm
    g <- g[order(g$datetime), , drop = FALSE]
    x <- g$value
    x[is.na(x)] <- 0

    wrap <- if (!is.na(cyclic)) isTRUE(cyclic) else {
      if (is.null(fy)) TRUE else {
        i <- match(g$stg[1], fy$stg)
        if (is.na(i)) TRUE else isTRUE(fy$fullYear[i])
      }
    }
    n <- length(x)
    pad <- min(max(width), n)
    xp <- if (wrap) {
      c(utils::tail(x, pad), x, utils::head(x, pad))
    } else {
      c(rep(x[1], pad), x, rep(x[n], pad))
    }
    keep <- (pad + 1L):(pad + n)

    floors <- lapply(width, function(w) .sd_floor(xp, min(w, length(xp)))[keep])
    names(floors) <- paste0("w", width)

    k <- length(width)
    bands <- vector("list", k + 1L)
    bands[[1]] <- x - floors[[1]]                       # shorter than width[1]
    if (k > 1L) {
      for (j in seq_len(k - 1L)) bands[[j + 1L]] <- floors[[j]] - floors[[j + 1L]]
    }
    bands[[k + 1L]] <- floors[[k]]                      # longer than width[k]

    res <- do.call(rbind, lapply(seq_along(bands), function(j) {
      d <- g[, c(keys, "timeslice"), drop = FALSE]
      d$datetime <- g$datetime
      d$duration <- labels[j]
      # tiny negatives are floating-point noise on differences of equal floors
      v <- bands[[j]]
      v[abs(v) < 1e-10] <- 0
      d$value <- v
      d
    }))
    res
  })
  out <- do.call(rbind, out[!vapply(out, is.null, logical(1))])
  if (is.null(out) || !NROW(out)) {
    # `lev` had rows, so the level exists and it is the DATING that failed.
    # Returning `empty` here is how this looked like "storage_duration() gives
    # an empty figure" with nothing to go on; say what could not be done.
    stop("`storage_duration()` could not place the storage level in time. ",
         "The scenario's calendar \"", cal_name,
         "\" carries no date. A dated calendar (day/hour, e.g. ",
         "`en_calendars$d365_h24`, or month/hour) is required.", call. = FALSE)
  }
  out$duration <- factor(out$duration, levels = labels, ordered = TRUE)
  rownames(out) <- NULL
  out
}
