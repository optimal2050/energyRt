# timeslices.R ###############################################################
#
# Calendar datasets and the chronological walk over a solved scenario.
#
# The timeslice <-> datetime conversions moved to timescales on 2026-09-26. They
# read the
# timeframe off the CALENDAR now rather than parsing the label text, so they
# take the calendar: timescales::tsl2hour(tsl, calendar). `.ts_calendar()`
# below turns an energyRt calendar into the one they expect.


#' Sets of the common formats with structure
#'
#' @name tsl_sets
#' @rdname timeslices
#'
"tsl_sets"

#' Timeslice labels by level for the common calendar formats
#'
#' For each shipped timeslice format, the labels of every level it is built
#' from, outermost first. `d365_h24` for example holds the 365 day labels
#' (`d001`..`d365`) and the 24 hour labels (`h00`..`h23`); the timeslice names
#' themselves are their cross-product.
#'
#' @format A named list of 7 formats -- `d364`, `d365`, `d366`, `d364_h24`,
#'   `d365_h24`, `d366_h24`, `m12_h24` -- each a list of character vectors, one
#'   per level.
#' @name tsl_levels
#' @rdname timeslices
#' @examples
#' names(tsl_levels)
#' lengths(tsl_levels$d365_h24)
"tsl_levels"

#' Example calendars
#'
#' A named list of ready-to-use [calendar][class-calendar] objects covering
#' common sub-annual time resolutions. Pass any element to [newModel()] /
#' `setCalendar()`, inspect it with [plot()] / `autoplot()`, or use it as a
#' template for [newCalendar()].
#'
#' Only GENERIC calendars are shipped. Calendars belonging to a particular
#' model travel with it: the unit kits' symmetric calendars are
#' `topia$modules$unit$calendars`.
#'
#' Three numbers describe a timeslice: `share`, the length of one unit of its
#' timeframe as a fraction of the year; `width`, its length in those units;
#' and `weight`, how many times it repeats. `HOUR` is one hour of the year,
#' 1/8760, in every calendar. `d365_h24` and `m12_d365_h24` hold all of them
#' with weight 1; their samples keep real hours and scale them to the year
#' with `weight`, and record the calendar they were drawn from. The four
#' `*_h24` calendars under a season, a month, a weekday or a week are
#' averaged calendars: each timeslice is one hour of an average day, with the
#' days it stands for in `weight` and no source. `s4_hp3` cuts the day into
#' blocks of hours, `HOUR` timeslices several hours wide: the hours of a block
#' are in `width` and the days of the season in `weight`. Per-timeslice data is that of one step, `share` x
#' `width`. See [newCalendar()].
#'
#' @format A named list of `calendar` objects:
#' \describe{
#'   \item{annual}{Annual resolution (1 timeslice).}
#'   \item{s4_hp3}{BLOCKS: four seasons x three blocks of hours
#'     `DAY/PEAK/NIGHT` at `HOUR`: `DAY` is h06 to h16 (11 hours wide),
#'     `PEAK` h17 to h20 (4), `NIGHT` h21 to h05 (9); weight 90 to 92 days
#'     (12 timeslices).}
#'   \item{m12, m12a}{Monthly resolution, day-proportional shares --
#'     `m01..m12` and `JAN..DEC` labels respectively (12 timeslices).}
#'   \item{q4}{Calendar quarters `Q1..Q4`, day-proportional (4 timeslices).}
#'   \item{s4}{Meteorological seasons `WIN/SPR/SUM/FAL` in calendar order,
#'     day-proportional 90/92/92/91 shares (4 timeslices).}
#'   \item{s4_h24}{AVERAGED: an average day per season, seasons x 24 hours
#'     (96 timeslices) at `HOUR`, weight 90 to 92 days.}
#'   \item{m12_h24}{AVERAGED: an average day per month, months x 24 hours
#'     (288 timeslices) at `HOUR`, weight 28 to 31 days.}
#'   \item{wd7_h24}{AVERAGED: weekday (`MON..SUN`) x 24 hours (168 timeslices)
#'     at `HOUR`, weight 52.14.}
#'   \item{w52_h24}{AVERAGED: week (`w01..w52`) x 24 hours (1248 timeslices)
#'     at `HOUR`, weight 7.02.}
#'   \item{d365}{Daily resolution, 365 days.}
#'   \item{d365_h24}{Full hourly year: 365 days x 24 hours (8760
#'     timeslices).}
#'   \item{m12_subset_q1}{SAMPLED: `m12` filtered to Jan-Mar;
#'     `year_fraction` = 90/365.}
#'   \item{d365_h24_1dpm}{SAMPLED: one day per month at hourly
#'     resolution (288 timeslices, `year_fraction` ~ 12/365).}
#'   \item{d365_h24_1dps}{SAMPLED: one day per season at hourly
#'     resolution (d015/d105/d196/d288, 96 timeslices,
#'     `year_fraction` ~ 4/365).}
#'   \item{d365_h24_3dpm}{SAMPLED: three days IN A ROW per month at hourly
#'     resolution (the `1dpm` day plus the two that follow it, 864
#'     timeslices, `year_fraction` ~ 36/365). The contiguous block is the
#'     point: storage closes its cycle per block, so a store can carry
#'     energy over 72 hours, which a one-day sample cannot represent.}
#'   \item{d365_h24_1wps}{SAMPLED: one week per season at hourly
#'     resolution (seven days in a row from each `1dps` day, 672
#'     timeslices, `year_fraction` ~ 28/365).}
#'   \item{d365_h24_1wpm}{SAMPLED: one week per month at hourly
#'     resolution (seven days in a row from each `1dpm` day, 2016
#'     timeslices, `year_fraction` ~ 84/365). It contains `1dpm`, `3dpm`
#'     and `1wps`.}
#'   \item{m12_d365_h24}{IRREGULAR: `d365_h24` with months (28-31 days)
#'     above the days of the year; same day and hour timeslices, so a
#'     commodity can balance by month.}
#'   \item{m12_d365_h24_1dpm}{SAMPLED: `m12_d365_h24` on the twelve days
#'     of `d365_h24_1dpm` (288 timeslices).}
#' }
#' The mainstream designs (`m12` .. `d365_h24` and the first three sampled
#' entries) are generated from the `timescales` catalog at DATA-BUILD time.
#' Sampled calendars carry `year_fraction < 1` and solve partial years
#' natively: their timetables are row subsets of the parent's (never rebuilt
#' with [make_timetable()], which would renormalise the shares) with the
#' surviving `sum(share)` passed as `year_fraction`. Each records the
#' calendar it was drawn from in `misc$sample_of`, by `name` and `id`: the source is
#' one of the calendars shipped here, so it is not stored with the sample.
#' The record is how a gap between sampled days is located for storage. See
#' `data-raw/calendars.R` for the generating script.
#'
#' @seealso [newCalendar()], [make_timetable()], [en_horizons]
#' @examples
#' names(en_calendars)
#' plot(en_calendars$s4_hp3)
#' # an averaged calendar and a sample both hold single hours; the sample records its source
#' head(en_calendars$s4_h24@timetable, 2)
#' en_calendars$d365_h24_1dps@misc$sample_of$name
#' # blocks of hours: the unit is the hour, the length is in `width`
#' head(en_calendars$s4_hp3@timetable, 3)
#' en_calendars$s4_hp3@units
#' names(en_calendars$s4_h24@timeframes)
#' names(en_calendars$d365_h24_1dps@timeframes)
#' en_calendars$d365_h24_1dps@misc$sample_of$name
"en_calendars"

#' Example planning horizons
#'
#' A named list of ready-to-use [horizon][class-horizon] objects with common
#' milestone-year structures. Pass any element to [newModel()] / `setHorizon()`,
#' or visualize it with [plot()] / `autoplot()`.
#'
#' @format A named list of `horizon` objects, including:
#' \describe{
#'   \item{Y2020_2060_by_5}{2020-2060 in 5-year steps (base year 2020).}
#'   \item{Y2020_2060_by_10}{2020-2060 in 10-year steps.}
#'   \item{Y2020, Y2030, Y2040, Y2050, Y2060, Y2070}{single-year horizons.}
#' }
#' Imported from the IDEEA package; see `data-raw/calendars.R` for the
#' generating script.
#'
#' @seealso [newHorizon()], [en_calendars]
#' @examples
#' names(en_horizons)
#' plot(en_horizons$Y2020_2060_by_5)
"en_horizons"



# ---------------------------------------------------------------------------
# (was R/timeslice_walk.R, merged 2026-09-20)
# ---------------------------------------------------------------------------

# =========================================================================== #
# timeslice_walk.R -- sequential, chronological access to a solved scenario.
#
# Walks the calendar's finest timeslices in order and hands back the rows of a
# caller-chosen set of variables and parameters for each one. Intended for
# per-slice work that has to see the year as a sequence: storage trajectories,
# dispatch profiles, and tests that assert slice-by-slice behaviour.
#
# Why not `getData()` in a loop: `getData()` collects the whole table and then
# filters in R (`get_data.R:424-432`), so a per-slice loop over it re-reads the
# entire dataset once per slice. The storage datasets are also unpartitioned --
# one directory per table, `part-0.<ext>` (`data2disk()`, arrow.R:405) -- so a
# per-slice predicate prunes no files. Both facts point the same way: open each
# table once, read in BLOCKS, and split in memory.
#
# Three properties of the stored data shape the contract:
#
#   * the solver writes only NON-ZERO rows (`glpk/energyRt.mod:1165`), so a
#     slice with no row is a structural zero, not the end of the series;
#   * a folded parameter carries NA as a WILDCARD in `timeslice` / `region`,
#     meaning "all of them". `%in%` does not match NA, so the block predicate
#     has to admit NA explicitly or every folded parameter silently vanishes;
#   * a table with no `timeslice` column at all (capacity, for instance) is
#     year-indexed and applies to every slice; it is read once and attached
#     unchanged to each step rather than re-read.
# =========================================================================== #

#' @include arrow.R
NULL

# Chronological finest-level slices of the scenario's calendar.
#
# `@timeframes[[leaf]]` is already in the timetable's row order, and the
# timetable's row order IS the calendar's chronology (class-calendar.R:586-592);
# `@next_in_year` is derived from it by wrapping the last slice onto the first,
# so the two agree by construction.
#
# NOT `.shape_slices()`: that anchors the walk at `sort(sl)[1]` because the
# cycle it generates shapes for has no canonical start. The rotation is
# harmless there and wrong here -- on `s4_h24` it starts the year at FAL rather
# than WIN, which a plotted profile or a storage trajectory would show.
.tw_slice_order <- function(scen) {
  cal <- tryCatch(scen@settings@calendar, error = function(e) NULL)
  if (is.null(cal) || length(cal@timeframes) == 0) {
    stop("The scenario carries no calendar to walk.", call. = FALSE)
  }
  lvl <- cal@default_timeframe
  sl <- as.character(cal@timeframes[[lvl]])
  if (!length(sl)) {
    stop("The calendar's finest timeframe ('", lvl, "') has no timeslices.",
         call. = FALSE)
  }
  sl
}

# The lazy query, columns and timeslice-awareness of one requested table.
.tw_source <- function(obj, nm, kind, filter) {
  if (is.null(obj)) return(NULL)
  cols <- tryCatch(obj@colNames, error = function(e) NULL)
  qu <- get_lazy_data(obj, slot = "data", collect_data = FALSE,
                      filter = filter, optional = TRUE)
  if (is.null(qu)) return(NULL)
  if (is.null(cols) || !length(cols)) cols <- .en_filter_cols(qu)
  list(name = nm, kind = kind, query = qu, cols = cols,
       has_ts = "timeslice" %in% (cols %||% character()))
}

# Collect a table that has no timeslice dimension. Read once, reused for every
# slice.
.tw_collect_static <- function(src) {
  d <- tryCatch(dplyr::collect(src$query), error = function(e) NULL)
  if (is.null(d)) return(NULL)
  force_cols_classes(as.data.frame(d))
}

# Rows of one timeslice-bearing table for a block of slices, keeping the NA
# wildcards that apply to every slice in it.
.tw_collect_block <- function(src, block) {
  q <- src$query
  d <- if (inherits(q, "data.frame")) {
    ts <- as.character(q$timeslice)
    q[ts %in% block | is.na(ts), , drop = FALSE]
  } else {
    # `%in%` alone drops NA, which is the wildcard a folded parameter uses to
    # mean "every timeslice" -- admit it explicitly.
    dplyr::filter(q, .data$timeslice %in% !!block | is.na(.data$timeslice)) |>
      dplyr::collect()
  }
  if (is.null(d)) return(NULL)
  force_cols_classes(as.data.frame(d))
}

#' Walk a solved scenario one timeslice at a time
#'
#' @description
#' Steps through the calendar's finest timeslices in chronological order,
#' returning the rows of the requested variables and parameters for each one.
#' Built for work that has to see the year as a sequence — storage
#' trajectories, dispatch profiles, and slice-by-slice tests.
#'
#' @details
#' Each table is opened once and read in blocks of `block` slices, with the
#' block pushed into the Arrow scanner; the block is then split in memory. That
#' is the opposite of calling [getData()] per slice, which collects the whole
#' table every time.
#'
#' Three conventions of the stored data are handled for you:
#'
#' * **Absent rows are zeros.** The solver writes only non-zero rows, so a
#'   slice with no row for a process is not the end of the series.
#' * **`NA` is a wildcard.** A folded parameter uses `NA` in `timeslice` to
#'   mean "every slice"; such rows are returned at every step.
#' * **Tables with no `timeslice` column** (capacity, lifetimes) are read once
#'   and attached unchanged to every step.
#'
#' @param scen a solved scenario.
#' @param vars character, solved variables to pull (e.g. `"vTechOut"`).
#' @param pars character, interpolated parameters to pull (e.g. `"pTechAf"`).
#' @param ... unused, for future extension.
#' @param slices character, the slices to walk and their order; defaults to the
#'   calendar's chronological order.
#' @param block integer, slices read from disk at a time. Larger is fewer,
#'   bigger reads.
#' @param filter named list of column = allowed values, pushed into the scanner
#'   (e.g. `list(region = "R1", year = 2030L)`).
#' @param fun optional function applied to each step; when given, the walk runs
#'   to completion and its results are returned as a list.
#'
#' @return With `fun`, a named list of its results, one per slice. Without, a
#'   `timeslice_walk` object: call `$next_slice()` for the next step (`NULL`
#'   when exhausted) or `$reset()` to start over.
#' @noRd
timeslice_walk <- function(scen, vars = NULL, pars = NULL, ...,
                           slices = NULL, block = 24L, filter = list(),
                           fun = NULL) {
  stopifnot(is(scen, "scenario"))
  vars <- as.character(vars %||% character())
  pars <- as.character(pars %||% character())
  if (!length(vars) && !length(pars)) {
    stop("Nothing to walk: give `vars` and/or `pars`.", call. = FALSE)
  }
  block <- max(1L, as.integer(block))

  order_all <- .tw_slice_order(scen)
  slices <- if (is.null(slices)) order_all else as.character(slices)
  unknown <- setdiff(slices, order_all)
  if (length(unknown)) {
    stop("Not timeslices of this scenario's calendar: ",
         paste(utils::head(unknown, 5), collapse = ", "),
         if (length(unknown) > 5) ", ..." else "", call. = FALSE)
  }

  srcs <- list()
  for (v in vars) {
    s <- .tw_source(scen@modOut@variables[[v]], v, "variable", filter)
    if (is.null(s)) {
      # an empty table is never written; that is normal, not an error
      warning("No stored data for variable '", v, "'; it will be empty at ",
              "every step.", call. = FALSE)
    } else {
      srcs[[v]] <- s
    }
  }
  for (p in pars) {
    s <- .tw_source(scen@modInp@parameters[[p]], p, "parameter", filter)
    if (is.null(s)) {
      warning("No stored data for parameter '", p, "'; it will be empty at ",
              "every step.", call. = FALSE)
    } else {
      srcs[[p]] <- s
    }
  }

  # year-indexed tables: read once, reused at every step
  static <- list()
  for (nm in names(srcs)) {
    if (!srcs[[nm]]$has_ts) static[[nm]] <- .tw_collect_static(srcs[[nm]])
  }
  dynamic <- names(srcs)[vapply(srcs, function(s) s$has_ts, logical(1))]

  share <- tryCatch(as.data.frame(scen@settings@calendar@timeslice_share),
                    error = function(e) NULL)
  share_of <- function(s) {
    if (is.null(share) || !"share" %in% names(share)) return(NA_real_)
    v <- share$share[as.character(share$timeslice) == s]
    if (length(v)) as.numeric(v[1]) else NA_real_
  }

  pos <- 0L
  cache <- list(block = character(), data = list())

  load_block <- function(i) {
    blk <- slices[seq(i, min(i + block - 1L, length(slices)))]
    d <- list()
    for (nm in dynamic) d[[nm]] <- .tw_collect_block(srcs[[nm]], blk)
    cache <<- list(block = blk, data = d)
  }

  step <- function() {
    if (pos >= length(slices)) return(NULL)
    pos <<- pos + 1L
    s <- slices[pos]
    if (!s %in% cache$block) load_block(pos)
    out <- list(timeslice = s, index = pos, share = share_of(s))
    for (nm in dynamic) {
      d <- cache$data[[nm]]
      out[[nm]] <- if (is.null(d) || !nrow(d)) d else {
        ts <- as.character(d$timeslice)
        d[ts == s | is.na(ts), , drop = FALSE]
      }
    }
    for (nm in names(static)) out[[nm]] <- static[[nm]]
    out
  }

  if (!is.null(fun)) {
    res <- vector("list", length(slices))
    names(res) <- slices
    for (i in seq_along(slices)) res[[i]] <- fun(step())
    return(res)
  }

  structure(
    list(next_slice = step,
         reset = function() { pos <<- 0L; invisible(NULL) },
         slices = slices, tables = names(srcs), block = block,
         scenario = scen@name),
    class = "timeslice_walk"
  )
}

# `print` is an S4 generic here whose default body is `UseMethod("print")`
# (print.R:11), so an S3 method has to be registered explicitly or dispatch
# falls through and dumps the raw list.
#' @exportS3Method print timeslice_walk
print.timeslice_walk <- function(x, ...) {
  cat("<timeslice_walk> scenario '", x$scenario, "'\n", sep = "")
  cat("  ", length(x$slices), " slices, blocks of ", x$block, "\n", sep = "")
  cat("  tables: ", paste(x$tables, collapse = ", "), "\n", sep = "")
  cat("  $next_slice() for the next step, $reset() to start over\n")
  invisible(x)
}

# --------------------------------------------------------------------------
# The bridge to timescales
# --------------------------------------------------------------------------

#' An energyRt calendar as a timescales Calendar
#'
#' The timeslice conversions live in timescales and take a `Calendar`.
#' `@timetable` has the shape of a timescales leaftable -- one row per finest
#' timeslice, one column per timeframe holding the timeslice names of that
#' timeframe, plus `share`/`weight` -- so the table is handed over as it is,
#' and the tokens go with it from `@tokens`. `width` goes with it when the
#' installed timescales reads the column; otherwise timescales applies its
#' own default.
#'
#' `share`, `weight` and `width` are handed over as they are, and so are the
#' `units` when the installed timescales takes them.
#'
#' Building from the table rather than looking the name up in timescales'
#' catalog matters: the sampled and subset calendars (`d365_h24_1dps`,
#' `m12_subset_q1`, ...) are constructed here and have no entry there.
#' `ANNUAL` is dropped because it is a single-member column, not a timeframe
#' the conversions can read anything off.
#'
#' @param calendar An energyRt [calendar][class-calendar], or `NULL`.
#' @return A `timescales::Calendar`, or `NULL` when the calendar carries no
#'   timeframe below `ANNUAL`.
#' @keywords internal
#' @noRd
.ts_calendar <- function(calendar) {
  if (is.null(calendar)) return(NULL)
  if (inherits(calendar, "timescales::Calendar")) return(calendar)
  if (is.character(calendar) && length(calendar) == 1L) {
    return(tryCatch(timescales::calendar(calendar), error = function(e) NULL))
  }
  if (!methods::is(calendar, "calendar")) return(NULL)
  calendar <- .upgrade_calendar(calendar, quiet = TRUE)
  tfs <- setdiff(.calendar_frames(calendar), "ANNUAL")
  if (length(tfs) == 0L) return(NULL)
  tt <- as.data.frame(calendar@timetable)
  keep <- tt[, tfs, drop = FALSE]
  keep[] <- lapply(keep, as.character)
  width <- if (.ts_reads_width()) tt[["width"]] else NULL
  # a timescales without `width` takes the length of a timeslice as its share
  keep$share <- if (is.null(width)) .timetable_step(tt) else tt$share
  keep$weight <- tt$weight
  units <- .calendar_units(calendar)
  labels <- .calendar_labels(calendar)
  tokens <- calendar@tokens[intersect(tfs, names(calendar@tokens))]
  # energyRt names timeframes freely -- `DAY` is common here and is timescales'
  # `YDAY`. Rename by what the labels ARE rather than by a synonym table, so a
  # column named anything at all still lands on the right timeframe: the
  # timeframe of the token the calendar records, or, for a timeframe with no
  # recorded token, of the vocabulary its labels belong to.
  # An hourly vocabulary is registered as `HOUR`. A timeframe of another name
  # that carries it is handed over as `HOUR` only when its timeslices are
  # single hours; otherwise it keeps its own name.
  core <- vapply(tfs, function(f) {
    tf <- .token_timeframe(tokens[[f]])
    # `HOUR` goes as `HOUR`, unless its labels are those of a token the
    # installed timescales registers under another timeframe (blocks of
    # hours): then it goes under that name
    if (f == "HOUR") return(if (is.na(tf)) f else tf)
    if (is.na(tf)) tf <- .core_timeframe(labels[[f]])
    if (identical(tf, "HOUR")) {
      real <- f == tfs[length(tfs)] && .is_year_hour(tt$share)
      return(if (real) "HOUR" else f)
    }
    tf
  }, character(1))
  named <- !is.na(core) & core != tfs & !core %in% tfs
  if (any(named)) {
    names(keep)[match(tfs[named], names(keep))] <- core[named]
    if (length(tokens)) {
      i <- match(names(tokens), tfs[named])
      names(tokens)[!is.na(i)] <- core[named][i[!is.na(i)]]
    }
    if (length(units)) {
      i <- match(names(units), tfs[named])
      names(units)[!is.na(i)] <- core[named][i[!is.na(i)]]
    }
    tfs[named] <- core[named]
  }
  # a timescales with `width` states the part of the year the timeslices
  # stand for with their weights; without it, the part they enumerate
  stands_for <- if (is.null(width)) {
    calendar@year_fraction
  } else {
    sum(tt$share * width * tt$weight)
  }
  args <- list(keep, timeframes = tfs, name = calendar@name,
               year_fraction = stands_for, layout = "nested")
  if (length(tokens)) args$tokens <- unlist(tokens)
  # the unit of each timeframe, where the installed timescales takes it
  if (length(units) && "units" %in%
      names(formals(timescales::calendar_from_leaftable))) {
    args$units <- unlist(units[intersect(names(units), tfs)])
  }
  build <- function(a) {
    tryCatch(do.call(timescales::calendar_from_leaftable, a),
             error = function(e) NULL)
  }
  if (!is.null(width)) {
    with_width <- args
    with_width[[1L]]$width <- width
    out <- build(with_width)
    if (!is.null(out)) return(out)
  }
  build(args)
}

# Whether the installed timescales carries `width` in its leaftables.
.ts_reads_width <- local({
  known <- NULL
  function() {
    if (is.null(known)) {
      known <<- isTRUE(tryCatch(
        "width" %in% names(timescales::calendar_leaftable(
          timescales::calendar("m12"))),
        error = function(e) FALSE))
    }
    known
  }
})

#' The leaftable of a timescales Calendar, as labels
#'
#' One row per leaf timeslice with the label of the row at each timeframe
#' (`h00`, repeated under every day) and the leaf names in `timeslice`. The
#' leaftable holds the timeslice names per timeframe, and the labels are
#' derived from them.
#' @noRd
.ts_leaftable <- function(cal) {
  lt <- as.data.frame(timescales::calendar_leaftable(cal))
  tfs <- intersect(timescales::calendar_timeframes(cal), names(lt))
  if (!length(tfs)) return(lt)
  tokens <- tryCatch(as.list(summary(cal)$tokens), error = function(e) list())
  lab <- .timetable_labels(lt, tfs, tokens = tokens, top = FALSE)
  lt$timeslice <- as.character(lt[[tfs[length(tfs)]]])
  lt[tfs] <- lab
  lt
}

#' The token a set of timeslice labels belongs to
#'
#' Asks the token registry which vocabulary contains them, preferring an exact
#' match over the smallest superset. `NA` when none does.
#' @noRd
.token_of_labels <- function(labels) {
  labels <- unique(labels[!is.na(labels)])
  if (!length(labels)) return(NA_character_)
  best <- NA_character_
  best_n <- Inf
  toks <- tryCatch(timescales::list_calendar_tokens(),
                   error = function(e) character())
  for (tok in toks) {
    vocab <- .token_vocabulary(tok)
    if (is.null(vocab) || !all(labels %in% vocab)) next
    if (setequal(vocab, labels)) return(tok)
    if (length(vocab) < best_n) { best <- tok; best_n <- length(vocab) }
  }
  best
}

# The labels of a token; NULL for no token or one the registry does not have.
#' @noRd
.token_vocabulary <- function(token) {
  if (is.null(token) || length(token) != 1L || is.na(token)) return(NULL)
  tryCatch(as.character(
    timescales::get_calendar_token(as.character(token))$expand()$label),
    error = function(e) NULL)
}

# The timeframe a token belongs to; NA for no token or an unregistered one.
#' @noRd
.token_timeframe <- function(token) {
  if (is.null(token) || length(token) != 1L || is.na(token)) {
    return(NA_character_)
  }
  tryCatch(as.character(
    timescales::get_calendar_token(as.character(token))$timeframe)[1],
    error = function(e) NA_character_)
}

#' The core timeframe a set of timeslice labels belongs to
#'
#' The timeframe of the token `.token_of_labels()` finds. `NA` when none does.
#' @noRd
.core_timeframe <- function(labels) {
  .token_timeframe(.token_of_labels(labels))
}
