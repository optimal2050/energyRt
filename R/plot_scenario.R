# plot_scenario.R -- mix extraction from solved scenarios + scenario/model
# autoplot methods: generation / capacity / fuel mixes and process
# investment-window charts.

# ── getMix ─────────────────────────────────────────────────────────────────────

#' Extract a tidy mix (generation, capacity, fuel) from a solved scenario
#'
#' @description
#' Collects the building blocks of a "mix" chart from a solved scenario into one
#' tidy data.frame: technology output, storage charge/discharge, inter-regional
#' and rest-of-world trade, and demand. The same extractor feeds
#' `autoplot(scenario, ...)`, the scenario report, and any custom analysis
#' (including sonification -- see the useR! training course).
#'
#' @param object a solved `scenario` object, or a **named list** of scenarios
#'   (results are row-bound with the list names in the `scenario` column).
#' @param type character: `"generation"` (default -- output of `comm` by process,
#'   with storage-in and exports negative), `"capacity"` (`vTechCap` +
#'   `vStorageOutCap`), `"new_capacity"` (`vTechNewCap` + `vStorageOutNewCap`), or
#'   `"fuel"` (technology fuel consumption `vTechInp` by input commodity).
#' @param comm character, the balanced commodity for `"generation"`
#'   (default `"ELC"`). Ignored for the other types.
#' @param region character vector or `NULL` (all regions). Inter-regional trade
#'   flows are only meaningful for a region subset and are skipped when
#'   `region = NULL` (they cancel out in an all-region sum).
#' @param year integer vector or `NULL` (all milestone year).
#' @param timeslice `NULL` for annual sums, or a regular expression selecting a
#'   timeslice sample (e.g. `"^SUM_"` for the summer day on the `s4_h24`
#'   calendar). When the matched timeslices carry an hour tag (`"_h00"..."_h23"`),
#'   an integer `hour` column is added.
#' @param drop_small numeric in `[0, 1)`: drop processes whose total absolute
#'   value is below this share of the largest process (default `0`, keep all).
#'   Unlike `top_n` this DELETES rows -- stacked charts lose that mass.
#' @param wyear the weather year to read, for a scenario operated in several.
#'   By default annual totals are the mean over the weather years, weighted as
#'   the scenario weighs them, and a profile over timeslices is the first
#'   weather year's. See [getData()].
#' @param top_n integer: keep the `top_n` largest processes (by summed
#'   absolute value) and lump the rest into one `"Other"` series.
#'   Mass-preserving -- lumped rows are re-aggregated, not dropped -- and the
#'   demand overlay is never lumped. `NULL` (default) or `Inf` keeps every
#'   process. Applied after `drop_small`. On a list of scenarios the lumping
#'   runs per scenario, so each keeps its own top set.
#' @param by character vector, any of `"vintage"` and `"cluster"`. Technology
#'   variants are always rolled back up to their base technology in `process`;
#'   by default (`NULL`) they are simply summed, so charts do not fragment into
#'   one series per variant. Naming a dimension here keeps it as an extra
#'   grouping column (with `"(none)"` for processes that have no variants), ready
#'   to drive a fill or facet.
#'
#' @return A tidy data.frame with columns `scenario`, `type`, `process`, `flow`
#'   (`generation`, `storage-in/out`, `import/export`, `demand`, `fuel`,
#'   `capacity`, `new_capacity`), `comm`, `region`, `year`, `value`, and -- when
#'   `timeslice` is given -- `timeslice` (+ `hour` when parsable), plus any column named
#'   in `by`. Missing variables are skipped silently (e.g. a model without
#'   storage or trade). A storage that turns one commodity into another, such
#'   as a reservoir plant with water in and electricity out, is reported as
#'   `generation` of what it releases and `consumption` of what it takes in.
#'
#' @examples
#' \dontrun{
#' gen <- getMix(scen, "generation")                      # annual, all regions
#' day <- getMix(scen, "generation", timeslice = "^SUM_")     # summer-day dispatch
#' cmp <- getMix(list(REF = s1, CO2CAP = s2), "capacity")
#' cl  <- getMix(scen, "capacity", by = "cluster")        # split by cluster
#' }
#' @export
getMix <- function(object,
                   type = c("generation", "capacity", "new_capacity", "fuel"),
                   comm = "ELC", region = NULL, year = NULL, timeslice = NULL,
                   drop_small = 0, by = NULL, top_n = NULL, wyear = NULL) {
  type <- match.arg(type)
  by <- if (is.null(by)) character() else intersect(by, c("vintage", "cluster"))
  # named list of scenarios -> row-bind (lumping applied per scenario, so
  # each keeps its own top set)
  if (is.list(object) && !isS4(object)) {
    out <- lapply(seq_along(object), function(i) {
      d <- getMix(object[[i]], type = type, comm = comm, region = region,
                  year = year, timeslice = timeslice, drop_small = drop_small,
                  by = by, top_n = top_n, wyear = wyear)
      if (!is.null(d) && nrow(d) > 0) {
        nm <- names(object)[i]
        if (!is.null(nm) && nzchar(nm)) d$scenario <- nm
      }
      d
    })
    out <- do.call(rbind, Filter(Negate(is.null), out))
    rownames(out) <- NULL
    return(out)
  }
  stopifnot(inherits(object, "scenario"))
  # refuses a mean over weather years for a profile, before the reads below
  # (which return nothing on an error)
  .mix_wyear(object, wyear, native = !is.null(timeslice))

  # `by` is shadowed by a local further down, so keep a copy under another name
  by_dims <- by
  # Variant provenance for every process class. By DEFAULT variants are rolled
  # back up to their base object, so existing charts do not fragment into one
  # series per vintage/cluster; pass `by = c("vintage", "cluster")` to split.
  tv <- tryCatch(as.data.frame(object@modInp@sets$variant),
                 error = function(e) NULL)
  if (!is.null(tv) && NROW(tv) == 0) tv <- NULL
  # `.mix_fetch()` resolves the id column to `process`, so match on `name`
  if (!is.null(tv)) names(tv)[names(tv) == "name"] <- "tech"

  # Which series a chart is made of. The SIGN is not listed here: it is a
  # property of the (variable, chart) pair, not of the variable, so it is
  # derived from the variable's role by `.mix_sign()` below -- `vTechInp` is a
  # sink in a commodity balance but is plotted positive in a fuel-use chart.
  pieces <- switch(type,
    generation = list(
      list(var = "vTechOut",     flow = "generation",  comm = comm),
      list(var = "vTechInp",     flow = "consumption", comm = comm),
      list(var = "vStorageOut",  flow = "storage-out", comm = comm),
      list(var = "vStorageInp",  flow = "storage-in",  comm = comm),
      list(var = "vImportRow",   flow = "import",      comm = comm),
      list(var = "vExportRow",   flow = "export",      comm = comm),
      list(var = "vDemInp",      flow = "demand",      comm = comm)
    ),
    capacity = list(
      list(var = "vTechCap",       flow = "capacity", comm = NULL),
      list(var = "vStorageOutCap",    flow = "capacity", comm = NULL)
    ),
    new_capacity = list(
      list(var = "vTechNewCap",    flow = "new_capacity", comm = NULL),
      list(var = "vStorageOutNewCap", flow = "new_capacity", comm = NULL)
    ),
    fuel = list(
      list(var = "vTechInp", flow = "fuel", comm = NULL)
    )
  )

  rows <- list()
  for (p in pieces) {
    d <- .mix_fetch(object, p$var, native = !is.null(timeslice), wyear = wyear)
    if (is.null(d) || nrow(d) == 0) next
    # commodity filter (balanced commodity of the mix)
    if (!is.null(p$comm) && "comm" %in% names(d))
      d <- d[d$comm %in% p$comm, , drop = FALSE]
    if (!is.null(region) && "region" %in% names(d))
      d <- d[d$region %in% region, , drop = FALSE]
    if (!is.null(year) && "year" %in% names(d))
      d <- d[d$year %in% year, , drop = FALSE]
    if (nrow(d) == 0) next

    # process id: first matching id column; demand & row-trade have none
    pcol <- intersect(c("tech", "stg", "storage", "sup", "trade", "imp", "exp"),
                      names(d))
    d$process <- if (length(pcol) > 0) as.character(d[[pcol[1]]]) else p$flow

    # map variant technologies back to their base process, optionally keeping
    # the vintage / cluster as extra grouping columns
    if (!is.null(tv)) {
      m <- match(d$process, tv$tech)
      hit <- !is.na(m)
      if (length(by_dims) > 0) {
        for (dm in by_dims) {
          # "(none)" rather than NA: `stats::aggregate()` drops NA groups, which
          # would silently delete every non-variant process from the mix
          d[[dm]] <- "(none)"
          d[[dm]][hit] <- as.character(tv[[dm]][m[hit]])
          d[[dm]][is.na(d[[dm]])] <- "(none)"
        }
      }
      d$process[hit] <- as.character(tv$base[m[hit]])
    }

    # timeslice selection / annual aggregation
    if (!is.null(timeslice) && "timeslice" %in% names(d)) {
      d <- d[grepl(timeslice, d$timeslice), , drop = FALSE]
      if (nrow(d) == 0) next
      by <- intersect(c("process", "comm", "region", "year", "timeslice", by_dims),
                      names(d))
    } else {
      by <- intersect(c("process", "comm", "region", "year", by_dims), names(d))
    }
    agg <- stats::aggregate(d[["value"]], by = d[by], FUN = sum, na.rm = TRUE)
    names(agg)[ncol(agg)] <- "value"
    agg$value <- .mix_sign(p$var, type) * agg$value
    agg$flow  <- p$flow
    if (!"comm" %in% names(agg)) agg$comm <- NA_character_
    if (p$var %in% c("vStorageOut", "vStorageInp")) {
      conv <- .mix_converts(object, agg$process, agg$comm, p$var, tv)
      agg$flow[conv] <- if (p$var == "vStorageOut") "generation" else
        "consumption"
    }
    rows[[length(rows) + 1L]] <- agg
  }

  # inter-regional trade: only when a region subset is requested
  if (type == "generation" && !is.null(region)) {
    tr <- .mix_fetch(object, "vTradeIr", native = !is.null(timeslice))
    if (!is.null(tr) && nrow(tr) > 0 && all(c("src", "dst") %in% names(tr))) {
      if (!is.null(year)) tr <- tr[tr$year %in% year, , drop = FALSE]
      if (!is.null(timeslice) && "timeslice" %in% names(tr))
        tr <- tr[grepl(timeslice, tr$timeslice), , drop = FALSE]
      if ("comm" %in% names(tr)) tr <- tr[tr$comm %in% comm, , drop = FALSE]
      imp <- tr[tr$dst %in% region, , drop = FALSE]
      exp <- tr[tr$src %in% region, , drop = FALSE]
      for (side in list(list(d = imp, reg = "dst", flow = "import", sign = +1),
                        list(d = exp, reg = "src", flow = "export", sign = -1))) {
        d <- side$d
        if (nrow(d) == 0) next
        d$region  <- d[[side$reg]]
        d$process <- if ("trade" %in% names(d)) as.character(d$trade) else side$flow
        by  <- intersect(c("process", "comm", "region", "year",
                           if (!is.null(timeslice)) "timeslice"), names(d))
        agg <- stats::aggregate(d[["value"]], by = d[by], FUN = sum, na.rm = TRUE)
        names(agg)[ncol(agg)] <- "value"
        agg$value <- side$sign * agg$value
        agg$flow  <- side$flow
        if (!"comm" %in% names(agg)) agg$comm <- NA_character_
        rows[[length(rows) + 1L]] <- agg
      }
    }
  }

  if (length(rows) == 0) {
    return(data.frame(scenario = character(), type = character(),
                      process = character(), flow = character(),
                      comm = character(), region = character(),
                      year = integer(), value = numeric(),
                      stringsAsFactors = FALSE))
  }
  # align columns before binding
  cols <- unique(unlist(lapply(rows, names)))
  rows <- lapply(rows, function(d) {
    for (cc in setdiff(cols, names(d))) d[[cc]] <- NA
    d[, cols, drop = FALSE]
  })
  out <- do.call(rbind, rows)
  out$scenario <- object@name
  out$type     <- type
  # pieces that carry no technology (trade, demand overlay) got NA on the
  # variant columns during column alignment
  for (dm in by_dims) {
    if (dm %in% names(out)) out[[dm]][is.na(out[[dm]])] <- "(none)"
  }

  # hour column for timesliced output
  if (!is.null(timeslice) && "timeslice" %in% names(out)) {
    hr <- .slice_step(object, out$timeslice)
    if (any(is.finite(hr))) out$hour <- hr
  }

  # drop marginal processes (never the demand overlay)
  if (drop_small > 0) {
    tot <- tapply(abs(out$value), out$process, sum, na.rm = TRUE)
    keep <- names(tot)[tot >= drop_small * max(tot)]
    out <- out[out$process %in% keep | out$flow == "demand", , drop = FALSE]
  }
  # lump everything below the top_n largest processes into "Other"
  # (mass-preserving, unlike drop_small; applied AFTER drop_small)
  out <- .mix_lump(out, top_n)

  front <- intersect(c("scenario", "type", "process", "flow", "comm", "region",
                       "year", "timeslice", "hour", "value"), names(out))
  out <- out[, c(front, setdiff(names(out), front)), drop = FALSE]
  rownames(out) <- NULL
  out
}

# Is the flow of a storage a conversion? A store that releases `comm` without
# taking it in generates it (a reservoir plant: water in, electricity out), and
# one that takes `comm` in and releases something else consumes it. A store
# that returns what it was given is not converted, and neither is one whose
# other side the scenario does not record.
#' @noRd
.mix_converts <- function(object, process, comm, var, tv = NULL) {
  s <- object@modInp@sets
  other <- if (var == "vStorageOut") s$process_inputs else s$process_outputs
  if (!length(other)) return(rep(FALSE, length(process)))
  base <- names(other)
  if (!is.null(tv)) {
    m <- match(base, tv$tech)
    base[!is.na(m)] <- as.character(tv$base[m[!is.na(m)]])
  }
  mapply(function(p, cm) {
    o <- as.character(unlist(other[base == p], use.names = FALSE))
    length(o) > 0 && !is.na(cm) && !cm %in% o
  }, as.character(process), as.character(comm), USE.NAMES = FALSE)
}

# Lump all but the top_n largest processes (by summed |value| over
# non-demand rows) into `other`. Mass-preserving: lumped rows are
# re-aggregated over every non-value column, not dropped -- stacked charts
# still sum to the balance. The demand overlay is never lumped. Identity
# when top_n is NULL / non-finite / >= the process count.
.mix_lump <- function(out, top_n = NULL, other = "Other") {
  if (is.null(out) || nrow(out) == 0 || is.null(top_n) ||
      !is.finite(top_n) || !"process" %in% names(out)) {
    return(out)
  }
  pool <- out$flow != "demand"
  procs <- unique(out$process[pool])
  procs <- procs[!is.na(procs)]
  if (length(procs) <= top_n) return(out)
  tot <- tapply(abs(out$value[pool]), out$process[pool], sum, na.rm = TRUE)
  keep <- names(sort(tot, decreasing = TRUE))[seq_len(top_n)]
  if (other %in% keep) other <- paste(other, "processes")
  lump <- pool & !out$process %in% keep
  if (!any(lump)) return(out)
  out$process[lump] <- other
  # collapse the lumped rows over all non-value columns. NOT via
  # stats::aggregate: it silently drops rows whose by-columns hold NA
  # (comm/timeslice are NA for some mix types). A composite key keeps NA
  # groups and the original column types.
  lump_rows <- out[lump, , drop = FALSE]
  grp_cols <- setdiff(names(lump_rows), "value")
  key <- do.call(paste, c(lapply(lump_rows[grp_cols], function(z)
    ifelse(is.na(z), "\r<NA>", as.character(z))), list(sep = "\r")))
  sums <- tapply(lump_rows$value, key, sum, na.rm = TRUE)
  first <- !duplicated(key)
  agg <- lump_rows[first, , drop = FALSE]
  agg$value <- unname(sums[key[first]])
  out <- rbind(out[!lump, , drop = FALSE], agg)
  rownames(out) <- NULL
  out
}

# Sign of a series in a chart. Only a commodity BALANCE has two directions, so
# only there does a `sink` plot negative; a fuel-use or capacity chart plots
# every series positive even though `vTechInp` is a sink. The demand met
# (`vDemInp`) is the line the mix is read against and plots positive.
.mix_sign <- function(var, type) {
  if (!identical(type, "generation") || identical(var, "vDemInp")) return(1)
  role <- tryCatch(.variables[[var]]$role, error = function(e) NULL)
  if (identical(role, "sink")) -1 else 1
}

# Fetch one solved variable / parameter as a plain data.frame, or NULL.
# `native = TRUE` keeps timeslice-level values; `FALSE` rolls them up to ANNUAL,
# which is what the year-axis plots want.
#
# BOTH branches now pass `timeframe` explicitly. Neither may inherit the default:
# it was "lowest" up to v0.80 and is "highest" from v0.80 on, so an inherited
# value would silently flip these plots from annual totals to whichever timeslice
# happened to sort first.
# The weather years a view reads, for a scenario operated in several. An
# annual view reads their weighted mean, the expected year; a profile over
# timeslices is one weather year's, the first unless one is named.
# The weather years a scenario is operated in, as the labels of its results;
# empty for a scenario operated in one.
.scen_wyears <- function(scen) {
  wy <- tryCatch(as.character(scen@modInp@sets$wyear), error = function(e) NULL)
  if (length(wy) > 1L) wy else character(0)
}

.mix_wyear <- function(scen, wyear = NULL, native = FALSE) {
  if (!is.null(wyear)) {
    if (native && identical(wyear, "mean")) {
      stop("A profile over timeslices is one weather year's: name it, ",
           "`wyear = ", .scen_wyears(scen)[1], "`.", call. = FALSE)
    }
    return(wyear[1])
  }
  if (!native) return("mean")
  wy <- .scen_wyears(scen)
  if (length(wy)) wy[1] else NULL
}

.mix_fetch <- function(scen, vname, native = FALSE, wyear = NULL) {
  d <- tryCatch(
    getData(scen, name = vname, merge = TRUE, process = FALSE,
            drop.zeros = FALSE,
            wyear = .mix_wyear(scen, wyear, native),
            timeframe = if (native) "highest" else "lowest"),
    error = function(e) NULL)
  if (is.null(d) || nrow(d) == 0) return(NULL)
  as.data.frame(d)
}

# ── autoplot.scenario ──────────────────────────────────────────────────────────

#' Plot mixes from a solved scenario
#'
#' @description
#' `autoplot()` on a solved `scenario` draws the mixes extracted by [getMix()]:
#' annual stacked bars by milestone year, or -- when `timeslice` selects a sample
#' (e.g. one representative day) -- an hourly dispatch profile. Storage charging
#' and exports plot below zero; demand is overlaid as a line.
#'
#' @param object a solved `scenario` object.
#' @param type `"generation"` (default), `"capacity"`, `"new_capacity"`,
#'   `"fuel"`, or `"storage"` (the storage-in/out flows only).
#' @param comm,region,year,timeslice,drop_small passed to [getMix()]. For a dispatch
#'   profile (`timeslice` given) with `year = NULL`, the last milestone year is used.
#' @param by character vector passed to [getMix()], any of `"vintage"` and
#'   `"cluster"`, to keep those technology-variant dimensions as grouping
#'   columns. Implied automatically by `fill`/`facet`.
#' @param fill name of the column to colour the bars by (default `"process"`);
#'   `"vintage"` or `"cluster"` shows the composition of a variant group,
#'   `"comm"` the fuels of `type = "fuel"`.
#' @param wyear passed to [getMix()]: the weather year to draw. By default the
#'   annual bars are the weighted mean over the weather years and a dispatch
#'   profile is the first weather year's, named in the caption.
#' @param top_n integer, passed to [getMix()]: keep the `top_n` largest
#'   processes and lump the rest into `"Other"` (mass-preserving). Default
#'   `12` keeps legends readable on large models; `NULL`/`Inf` shows every
#'   process. Legends with more than 8 keys move to a compact bottom
#'   multi-column layout automatically.
#' @param facet name of the column to facet by. Defaults to `"region"` when the
#'   scenario has more than one region; `"none"` draws the total of the
#'   regions in one panel.
#' @param palette the name of an energypal palette, to colour each process by
#'   the carrier it runs on: the commodity it consumes or supplies, else a
#'   carrier named in its description, else its own name. Processes of one
#'   carrier are drawn in shades of its colour, processes the palette has no
#'   carrier for in grey. `NULL` (default) is `"carriers"` where
#'   energypal is installed and the ggplot2 hues where it is not; `FALSE`
#'   always gives the ggplot2 hues. Used when the bars are coloured by process
#'   or by commodity.
#' @param order the order of the processes in the stack and the legend, by
#'   the carrier each runs on: the name of an ordering of the energypal
#'   palette (see `energypal::energypal_orders()`), its first carrier at the
#'   bottom of the stack. `NULL` (default) is `"firmness"` (must-run, then
#'   dispatchable, then variable), and `"carbon_intensity"` for
#'   `type = "fuel"`; `"alpha"` orders by process name. The carriers are read
#'   from `palette`, or from `"carriers"` without one. Processes by name where
#'   energypal is not installed or does not declare the ordering.
#' @param scales the y scales of a faceted figure: `"fixed"` (one scale),
#'   `"free_y"` (one per panel), or `"auto"` (default): one scale unless the
#'   tallest panel is more than three times the shortest, which the caption
#'   then notes.
#' @param style how the hourly dispatch profile is drawn: `"col"` (default),
#'   one stacked column per hour, or `"area"`, stacked areas joined from hour
#'   to hour. The annual charts are columns.
#' @param page which page of panels to draw. A figure holds twelve panels;
#'   with more, the caption says which ones are shown and how many pages
#'   there are.
#' @param ... ignored.
#'
#' @return A `ggplot` object.
#' @examples
#' \dontrun{
#' autoplot(scen)                                    # annual generation mix
#' autoplot(scen, "generation", timeslice = "^SUM_")     # summer-day dispatch
#' autoplot(scen, "capacity")
#' autoplot(scen, "capacity", palette = "carriers")  # by carrier
#' autoplot(scen, "capacity", fill = "cluster")      # capacity by cluster
#' autoplot(scen, "fuel", fill = "comm")             # by fuel
#' autoplot(scen, facet = "none")                    # all regions together
#' autoplot(scen, "capacity", fill = "vintage", facet = "process")
#' }
#' @rdname autoplot.scenario
#' @exportS3Method ggplot2::autoplot
autoplot.scenario <- function(object,
    type = c("generation", "capacity", "new_capacity", "fuel", "storage"),
    comm = "ELC", region = NULL, year = NULL, timeslice = NULL,
    drop_small = 0, by = NULL, fill = NULL, facet = NULL, top_n = 12,
    palette = NULL, order = NULL, scales = "auto", page = 1,
    style = c("col", "area"), wyear = NULL, ...) {
  # ggplot2 is in Suggests. Without this the failure is R's bare "there is no
  # package called 'ggplot2'" from the first `ggplot2::` call, and R CMD check
  # flags a Suggests package used unconditionally. `R/plot.R` guards this way.
  check_package("ggplot2")
  type <- match.arg(type)
  style <- match.arg(style)
  gtype <- if (type == "storage") "generation" else type
  by <- if (is.null(by)) character() else intersect(by, c("vintage", "cluster"))
  # `fill`/`facet` default to the historical behaviour: colour by process, facet
  # by region when there is more than one
  if (!is.null(fill))  by <- union(by, intersect(fill,  c("vintage", "cluster")))
  if (!is.null(facet)) by <- union(by, intersect(facet, c("vintage", "cluster")))
  fill_var  <- if (is.null(fill))  "process" else fill[1]
  facet_var <- facet
  order <- order %||% if (type == "fuel") "carbon_intensity" else "firmness"
  palette <- .default_process_palette(palette)

  if (!is.null(timeslice) && is.null(year)) {
    # dispatch profile: default to the last milestone year
    yrs <- tryCatch(sort(unique(.mix_fetch(object, "vTechOut")$year)),
                    error = function(e) NULL)
    if (length(yrs) > 0) year <- max(yrs)
  }
  mx <- getMix(object, type = gtype, comm = comm, region = region,
               year = year, timeslice = timeslice, drop_small = drop_small,
               by = by, top_n = top_n, wyear = wyear)
  if (type == "storage")
    mx <- mx[grepl("^storage", mx$flow), , drop = FALSE]
  if (nrow(mx) == 0) stop("No '", type, "' data found in scenario '",
                          object@name, "'.")

  dem  <- mx[mx$flow == "demand", , drop = FALSE]
  bars <- mx[mx$flow != "demand", , drop = FALSE]
  cap1 <- function(s) sub("^(.)", "\\U\\1", s, perl = TRUE)
  ttl  <- paste0(cap1(gsub("_", " ", type)), " mix",
                 if (gtype == "generation") paste0(" (", comm, ")"),
                 " -- ", object@name)
  n_reg <- length(unique(bars$region))

  if (!is.null(timeslice) && "hour" %in% names(bars)) {
    # hourly dispatch over the timeslice sample; one panel per year, since a
    # year is a problem of its own and may run on its own calendar
    several <- length(unique(bars$year)) > 1L
    if (several) {
      bars$panel <- as.character(bars$year)
      if (nrow(dem) > 0) dem$panel <- as.character(dem$year)
    }
    return(.dispatch_plot(
      bars, dem, title = ttl,
      caption = paste0("timeslices: ", timeslice, "  year: ",
                       paste(sort(unique(bars$year)), collapse = ", "),
                       if (length(.scen_wyears(object))) paste0(
                         "  weather year: ", .mix_wyear(object, wyear, TRUE))),
      scen = object, palette = palette, order = order, comm = comm,
      style = style))
  }

  # annual stacked bars by milestone year
  auto_facet <- is.null(facet_var) && n_reg > 1
  if (is.null(facet_var) && auto_facet) facet_var <- "region"
  # regions are kept apart only where they are shown; else they are summed
  by_region <- "region" %in% c(facet_var, fill_var)
  bycols <- unique(c("process", "year", fill_var, facet_var))
  bycols <- intersect(bycols, names(bars))
  agg <- stats::aggregate(bars[["value"]], by = bars[bycols], FUN = sum)
  names(agg)[ncol(agg)] <- "value"
  # processes, and the commodities of a fuel mix, take the carrier's colour
  # and place in the stack
  by_carrier <- fill_var %in% c("process", "comm")
  if (by_carrier) {
    agg[[fill_var]] <- .process_factor(object, agg[[fill_var]], palette, order)
  }
  if (!is.null(facet_var) && facet_var %in% names(agg))
    agg <- .facet_cap(agg, facet_var, page = page)
  p <- ggplot2::ggplot(agg,
      ggplot2::aes(factor(.data$year), .data$value,
                   fill = .data[[fill_var]])) +
    ggplot2::geom_col() +
    ggplot2::labs(x = "year",
                  y = .mix_axis_label(object, gtype, comm, fuels = bars$comm),
                  fill = fill_var, title = ttl) +
    theme_energyRt()
  for (comp in .legend_compact(length(unique(agg[[fill_var]])))) p <- p + comp
  if (by_carrier)
    p <- p + .process_fill_scale(object, agg[[fill_var]], palette,
                                 name = fill_var)
  if (identical(fill_var, "vintage"))
    p <- p + .vintage_fill_scale(agg$vintage)
  if (identical(fill_var, "cluster"))
    p <- p + ggplot2::scale_fill_viridis_d(option = "D", name = "cluster")
  if (nrow(dem) > 0 && gtype == "generation") {
    dby <- c("year", if (by_region) "region")
    # the year's demand: the parameter holds one value per timeslice, which
    # on a sampled calendar is not the year's total, so the demand served is
    # read at the annual level where the solution has it
    da <- .mix_annual_demand(object, comm, dem, wyear = wyear)
    dsrc <- if (is.null(da)) dem else da
    dl <- stats::aggregate(dsrc[["value"]], by = dsrc[dby], FUN = sum)
    names(dl)[ncol(dl)] <- "value"
    # the overlay must not resurrect panels the cap dropped
    if (!is.null(facet_var) && facet_var %in% names(dl))
      dl <- dl[dl[[facet_var]] %in% unique(agg[[facet_var]]), , drop = FALSE]
    p <- p + ggplot2::geom_point(data = dl,
      ggplot2::aes(factor(.data$year), .data$value, shape = "demand"),
      inherit.aes = FALSE, size = 8, colour = .demand_colour) +
      ggplot2::scale_shape_manual(values = c(demand = 95), name = NULL) +
      ggplot2::guides(
        fill = ggplot2::guide_legend(order = 1L, ncol = 1L),
        shape = ggplot2::guide_legend(order = 2L,
                                      override.aes = list(size = 5))) +
      .legend_stack()
  }
  if (!is.null(facet_var) && facet_var %in% names(agg)) {
    fs <- .facet_scales(agg, facet_var, x = "year", scales = scales)
    p <- p + ggplot2::facet_wrap(stats::as.formula(paste("~", facet_var)),
                                 scales = fs)
    if (fs == "free_y" && identical(scales, "auto"))
      p <- .caption_note(p, "y scales differ between panels")
  }
  .facet_caption(p, agg)
}

# The fill of vintages: a ramp from the oldest (weathered brown) to the newest
# (fresh blue-green), in the order of the years; capacity of no vintage in
# grey.
#' @noRd
.vintage_fill_scale <- function(vintage) {
  lev <- sort(unique(as.character(vintage)))
  yr <- suppressWarnings(as.numeric(lev))
  dated <- lev[!is.na(yr)][order(yr[!is.na(yr)])]
  plain <- lev[is.na(yr)]
  ramp <- grDevices::colorRampPalette(
    c("#6B4226", "#A9743A", "#D9B44A", "#9CC36B", "#3E9B7A", "#1F6F8B"))
  vals <- stats::setNames(
    c(rep("grey80", length(plain)), ramp(max(length(dated), 2L))[seq_along(dated)]),
    c(plain, dated))
  ggplot2::scale_fill_manual(values = vals, breaks = c(plain, dated),
                             name = "vintage")
}

# Two legends in one column, the second directly under the first.
#' @noRd
.legend_stack <- function() {
  ggplot2::theme(legend.spacing.y = ggplot2::unit(0, "pt"),
                 legend.margin = ggplot2::margin(1, 0, 1, 0),
                 legend.box.just = "left")
}

# The palette of a process-keyed scenario plot: the one named; without one,
# `default` where energypal is installed and has it; NULL (the ggplot2
# hues) otherwise or on `FALSE`.
#' @noRd
.default_process_palette <- function(palette = NULL, default = "carriers") {
  if (isFALSE(palette)) return(NULL)
  if (!is.null(palette)) return(palette)
  ok <- requireNamespace("energypal", quietly = TRUE) &&
    tryCatch(is.data.frame(energypal::energypal_table(default)),
             error = function(e) FALSE)
  if (ok) default else NULL
}

# The fill scale of a process-keyed scenario plot under an energypal palette;
# NULL (the ggplot2 hues) without one.
#' @noRd
.process_fill_scale <- function(scen, process, palette, name = "process") {
  if (is.null(palette)) return(NULL)
  check_package("energypal")
  lev <- if (is.factor(process)) levels(droplevels(process)) else
    sort(unique(as.character(process)))
  ggplot2::scale_fill_manual(
    values = .process_colours(scen, lev, palette), name = name)
}

# The processes as a factor in stacking order: by the carrier of each under
# the energypal ordering `order`, the first carrier last among the levels (so
# at the bottom of a stack), processes of one carrier by name, those without a
# carrier and "Other" first. By name, "Other" last, where the ordering is not
# available.
#' @noRd
.process_factor <- function(scen, process, palette = NULL,
                            order = "firmness") {
  plain <- .mix_other_last(process)
  pal <- palette %||% "carriers"
  if (is.null(scen) || is.null(order) || identical(order, "alpha") ||
      !requireNamespace("energypal", quietly = TRUE)) {
    return(plain)
  }
  seq_ids <- tryCatch({
    declared <- energypal::energypal_orders(pal)
    if (!order %in% declared$order) NULL else
      as.character(energypal::energypal_table(pal, order = order)$name)
  }, error = function(e) NULL)
  if (!length(seq_ids)) return(plain)
  lev <- levels(plain)
  other <- lev %in% c("Other", "Other processes")
  rank <- match(.process_carriers(scen, lev, pal, what = "matched"), seq_ids)
  rank[other] <- NA
  ord <- base::order(other, is.na(rank), rank, lev)
  factor(as.character(process), levels = rev(lev[ord]))
}

# A colour per process from an energypal palette, named by process. The
# carrier of a process is looked up in this order: the commodities it consumes
# (a technology) or carries (supply, import, export, trade); a word of its
# description the palette knows exactly; the same commodities by an ambiguous
# match; its own name. A storage with none of them takes the storage colour
# of the palette, or of the processes palette. Processes of one carrier get shades of its colour, the rest
# shades of grey.
#' @noRd
.process_colours <- function(scen, process, palette) {
  process <- as.character(process)
  base <- .process_carriers(scen, process, palette)
  base[is.na(base)] <- "#8C8C8C"
  out <- base
  for (b in unique(base)) {
    i <- which(base == b)
    if (length(i) > 1L)
      out[i] <- energypal::energypal_gradient(b, n = length(i))
  }
  stats::setNames(out, process)
}

# The carrier colour of each process of a scenario, model or repository, NA
# where the palette has none. A name the palette knows itself ("Other",
# "demand") needs no object.
#' @noRd
.process_carriers <- function(scen, process, palette, what = "color") {
  one <- function(nm) {
    own <- .carrier_match(nm, palette, accept = c("exact", "alias"),
                          what = what)
    if (!is.na(own)) return(own)
    obj <- tryCatch(getObject(scen, name = nm, drop = TRUE),
                    error = function(e) NULL)
    if (!isS4(obj)) return(.carrier_match(nm, palette, what = what))
    .object_carrier(obj, palette, what = what)
  }
  vapply(as.character(process), one, character(1), USE.NAMES = FALSE)
}

# The carrier colour of one object, NA where the palette has none.
#' @noRd
.object_carrier <- function(obj, palette, what = "color") {
  first <- function(col) {
    col <- col[!is.na(col)]
    if (length(col)) col[1] else NA_character_
  }
  slot_chr <- function(sl, col = NULL) {
    v <- tryCatch({
      x <- methods::slot(obj, sl)
      as.character(if (is.null(col)) x else x[[col]])
    }, error = function(e) character())
    unique(v[!is.na(v) & nzchar(v)])
  }
  comm <- if (methods::is(obj, "technology")) {
    setdiff(slot_chr("input", "comm"), slot_chr("output", "comm"))
  } else if (methods::is(obj, "storage")) {
    character()
  } else {
    slot_chr("commodity")
  }
  nm <- slot_chr("name")
  dsc <- slot_chr("desc")
  words <- if (length(dsc)) strsplit(dsc[1], "[^[:alnum:]]+")[[1]] else
    character()
  first(c(
    .carrier_match(comm, palette, what = what),
    .carrier_match(words, palette, accept = c("exact", "alias"), what = what),
    .carrier_match(comm, palette, accept = .carrier_methods_any, what = what),
    .carrier_match(nm, palette, what = what),
    # storage is a technology: where the palette has no entry for it, the
    # processes palette has
    if (methods::is(obj, "storage")) c(
      .carrier_match("Storage", palette, accept = c("exact", "alias"),
                     what = what),
      .carrier_match("Storage", "processes", accept = c("exact", "alias"),
                     what = what))))
}

# ── investment / availability windows ─────────────────────────────────────────

# Collect per-process availability windows from a repository/model:
# build window  = [start, end]   (defaults: horizon range when slots are empty)
# operation til = end + olife
# Years over which a process carries EXOGENOUS capacity. Stock is a per-year
# series (`pTechStock[t,r,y]`), not a lifetime, so its span is simply the years
# it is declared for -- and a process with stock but no investment window has
# no `@vintage` row at all, which is why reading `@vintage` alone lost it.
#' @noRd
.proc_stock_years <- function(p, region, vintage = NA_character_) {
  cap <- tryCatch(methods::slot(p, "capacity"), error = function(e) NULL)
  if (!is.data.frame(cap) || nrow(cap) == 0 || !"year" %in% names(cap)) {
    return(list(NA_real_, NA_real_, NA_real_))
  }
  cols <- intersect(c("stock", "out.stock", "inp.stock", "stg.stock"),
                    names(cap))
  if (length(cols) == 0) return(list(NA_real_, NA_real_, NA_real_))
  has <- Reduce(`|`, lapply(cols, function(cc) {
    v <- suppressWarnings(as.numeric(cap[[cc]])); !is.na(v) & v != 0
  }))
  if ("region" %in% names(cap) && !identical(region, "(all)")) {
    has <- has & (is.na(cap$region) | cap$region == region)
  }
  # The stock belongs to the vintage that DECLARES it: a vintaged process
  # dedicates its earliest cohort to the existing fleet, so drawing the stock
  # bar on every vintage would claim each of them owns it.
  if (!is.na(vintage) && "vintage" %in% names(cap)) {
    has <- has & (is.na(cap$vintage) | as.character(cap$vintage) == vintage)
  }
  if (!any(has)) return(list(NA_real_, NA_real_, NA_real_))
  yr <- suppressWarnings(as.numeric(cap$year[has]))
  ok <- is.finite(yr)
  yr <- yr[ok]
  if (length(yr) == 0) return(list(NA_real_, NA_real_, NA_real_))
  # the year from which the stock is below its level before: the start of its
  # retirement. Summed over the rows of a year (regions, clusters).
  tot <- Reduce(`+`, lapply(cols, function(cc) {
    v <- suppressWarnings(as.numeric(cap[[cc]][has][ok])); ifelse(is.na(v), 0, v)
  }))
  by_year <- tapply(tot, yr, sum)
  yy <- as.numeric(names(by_year))
  o <- order(yy)
  yy <- yy[o]
  lv <- as.numeric(by_year)[o]
  fall <- which(lv < cummax(lv) * (1 - 1e-9))
  list(min(yr), max(yr),
       if (length(fall)) yy[max(1L, fall[1] - 1L)] else NA_real_)
}

.proc_windows <- function(x, horizon = NULL) {
  hspan <- if (!is.null(horizon) && nrow(horizon@intervals) > 0)
    range(horizon@intervals$mid) else c(NA_integer_, NA_integer_)
  hend <- if (!is.null(horizon) && nrow(horizon@intervals) > 0)
    max(horizon@intervals$end) else NA_real_
  procs <- c(tryCatch(getObjects(x, "technology"), error = function(e) list()),
             tryCatch(getObjects(x, "storage"),    error = function(e) list()))
  rows <- list()
  for (p in procs) {
    # lifespan lives in `@vintage`; `.lifespan_resolve()` returns keyed,
    # conflict-checked rows (one per vintage/region/cluster key)
    gslot <- function(col) {
      d <- .lifespan_resolve(p, col)
      if (nrow(d) > 0) d else NULL
    }
    st <- gslot("start"); en <- gslot("end"); ol <- gslot("olife")
    regs <- unique(c(if (!is.null(st)) as.character(st$region),
                     if (!is.null(en)) as.character(en$region),
                     if (!is.null(ol)) as.character(ol$region)))
    regs <- regs[!is.na(regs)]
    if (length(regs) == 0) regs <- "(all)"
    # One window per VINTAGE, not one per process. `.lifespan_resolve()` returns
    # the rows already keyed by (vintage, region, cluster), and taking the first
    # value collapsed them: a vintaged process showed only its earliest cohort
    # -- which is the STOCK vintage, the one cohort that by construction cannot
    # be built -- so every investable vintage was hidden and the chart read as
    # "no investment window". Keyed on vintage x region, not cluster: the
    # lifespan is declared per vintage, and a bar per cluster would multiply
    # rows without adding a window.
    vins <- unique(c(if (!is.null(st)) as.character(st$vintage),
                     if (!is.null(en)) as.character(en$vintage),
                     if (!is.null(ol)) as.character(ol$vintage)))
    vins <- vins[!is.na(vins)]
    if (length(vins) == 0) vins <- NA_character_
    for (r in regs) for (vn in vins) {
      pick <- function(d, col) {
        if (is.null(d)) return(NA_real_)
        keep <- rep(TRUE, nrow(d))
        if ("region" %in% names(d)) keep <- keep & (is.na(d$region) | d$region == r)
        if (!is.na(vn) && "vintage" %in% names(d)) {
          keep <- keep & (is.na(d$vintage) | as.character(d$vintage) == vn)
        }
        v <- suppressWarnings(as.numeric(d[[col]][keep]))
        v <- v[is.finite(v)]
        if (length(v) > 0) v[1] else NA_real_
      }
      b0 <- pick(st, "start"); b1 <- pick(en, "end"); ll <- pick(ol, "olife")
      if (!is.finite(b0)) b0 <- hspan[1]
      if (!is.finite(b1)) b1 <- hspan[2]
      # An `end` before the first milestone closes the investment window: the
      # process is exogenous over this horizon. Emitting b0 > b1 would draw the
      # bar backwards, which is how a stock plant came to look as though it
      # expired the year before the only year solved.
      if (is.finite(b0) && is.finite(b1) && b1 < b0) {
        b0 <- NA_real_; b1 <- NA_real_
      }
      sy <- .proc_stock_years(p, r, vn)
      rows[[length(rows) + 1L]] <- data.frame(
        process = p@name, region = r,
        vintage = vn,
        # the y-axis label: the process alone when it has one window, the
        # vintage named when it has several
        label = if (length(vins) > 1L && !is.na(vn))
          paste0(p@name, " [", vn, "]") else p@name,
        build_start = b0, build_end = b1,
        # No `olife` is an INFINITE life (`mTechOlifeInf`), not a zero one:
        # run the tail to the end of the horizon rather than collapsing it
        # onto the build year, which read as "operates for no time".
        oper_end = if (!is.finite(b1)) NA_real_
                   else if (is.finite(ll)) b1 + ll
                   else if (is.finite(hend)) hend else b1,
        stock_start = sy[[1L]], stock_end = sy[[2L]],
        # Retirement windows. Stock: from the year its declared level starts
        # to fall to its last year. New capacity: from the end of life of the
        # first cohort that can be built to that of the last; none when the
        # life is unlimited.
        ret_stock_start = sy[[3L]],
        ret_stock_end = if (is.finite(sy[[3L]])) sy[[2L]] else NA_real_,
        ret_new_start = if (is.finite(b0) && is.finite(ll)) b0 + ll else NA_real_,
        ret_new_end = if (is.finite(b1) && is.finite(ll)) b1 + ll else NA_real_,
        stringsAsFactors = FALSE)
    }
  }
  out <- do.call(rbind, rows)
  if (!is.null(out)) rownames(out) <- NULL
  out
}

#' Plot process investment / availability windows
#'
#' @description
#' A Gantt-style chart of when each technology (and storage) can be **built**
#' (solid bar, from `@start` to `@end`; defaults to the horizon when the slots
#' are empty) and how long the last-built vintage can **operate** (translucent
#' tail, `end + olife`). Faceted by region when the windows differ regionally.
#'
#' `autoplot(model, type = "windows")` and
#' `autoplot(repository, type = "windows")` dispatch here.
#'
#' @param object a `model` or `repository` object.
#' @param region character vector to filter regions, or `NULL` (all).
#' @param horizon a `horizon` object used for defaults; taken from the model's
#'   config automatically (optional for a repository).
#'
#' @return A `ggplot` object.
#' @examples
#' \dontrun{
#' autoplot(mod, type = "windows")
#' autoplot(repo, horizon = newHorizon(2020:2050))
#' }
#' @keywords internal
plot_process_windows <- function(object, region = NULL, horizon = NULL) {
  check_package("ggplot2")
  if (inherits(object, "model") && is.null(horizon)) {
    horizon <- tryCatch(object@config@horizon, error = function(e) NULL)
  }
  w <- .proc_windows(object, horizon = horizon)
  if (is.null(w) || nrow(w) == 0)
    stop("No technologies/storages with availability data found.")
  if (!is.null(region))
    w <- w[w$region %in% c(region, "(all)"), , drop = FALSE]
  .plot_windows_df(w)
}

# The bars of a windows chart, one lane per value of `ycol`. Wide bars: the
# exogenous stock, the years new capacity can be built, and the life of the
# last cohort. Narrow bars on top: the retirement window of the stock and of
# new capacity. `pt` holds the rows whose stock is declared for one year.
#' @noRd
.windows_plot <- function(d, ycol, pt = NULL, title = NULL, caption = NULL) {
  kinds <- c("stock", "new capacity built", "last cohort operates",
             "stock retires", "new capacity retires")
  cols <- stats::setNames(c("grey35", "steelblue", "#B5CBE0", "firebrick",
                            "darkorange"), kinds)
  for (k in c("ret_stock_start", "ret_stock_end", "ret_new_start",
              "ret_new_end")) {
    if (is.null(d[[k]])) d[[k]] <- NA_real_
  }
  seg <- function(x0, x1, kind) {
    out <- data.frame(y = d[[ycol]], x = d[[x0]], xend = d[[x1]],
                      kind = factor(kind, kinds), stringsAsFactors = FALSE)
    # the region of the row, for a chart faceted by it
    if ("region" %in% names(d)) out$region <- d$region
    out
  }
  wide <- rbind(seg("stock_start", "stock_end", kinds[1]),
                seg("build_end", "oper_end", kinds[3]),
                seg("build_start", "build_end", kinds[2]))
  thin <- rbind(seg("ret_stock_start", "ret_stock_end", kinds[4]),
                seg("ret_new_start", "ret_new_end", kinds[5]))
  wide <- wide[is.finite(wide$x) & is.finite(wide$xend), , drop = FALSE]
  thin <- thin[is.finite(thin$x) & is.finite(thin$xend), , drop = FALSE]
  # the frame stays the plot's own data: the layers draw from their segments
  p <- ggplot2::ggplot(d) +
    ggplot2::geom_segment(
      data = wide,
      ggplot2::aes(x = .data$x, xend = .data$xend, y = .data$y,
                   yend = .data$y, colour = .data$kind),
      linewidth = 4) +
    ggplot2::geom_segment(
      data = thin,
      ggplot2::aes(x = .data$x, xend = .data$xend, y = .data$y,
                   yend = .data$y, colour = .data$kind),
      linewidth = 1.4) +
    ggplot2::scale_colour_manual(values = cols, breaks = kinds, drop = FALSE,
                                 name = NULL) +
    ggplot2::labs(x = "year", y = NULL, title = title, caption = caption) +
    theme_energyRt()
  if (!is.null(pt) && nrow(pt) > 0) {
    p <- p + ggplot2::geom_point(
      data = pt, ggplot2::aes(x = .data$stock_start, y = .data[[ycol]]),
      size = 3, colour = "grey35", na.rm = TRUE)
  }
  p
}

# Draw a prepared windows frame (one row per process x region).
#' @noRd
.plot_windows_df <- function(w) {
  # One bar per ROW, and a row is a (process, region, vintage): `label` names
  # the vintage where a process has several, so the y axis is keyed on it while
  # `process` stays the process name for the grouped path.
  if (is.null(w$label)) w$label <- w$process
  # facet only when windows actually differ across regions
  wcols <- c("build_start", "build_end", "oper_end", "stock_start", "stock_end")
  vary <- length(unique(w$region)) > 1 &&
    nrow(unique(w[, c("label", wcols)])) <
    nrow(unique(w[, c("label", "region", wcols)]))
  if (vary) w <- .facet_cap(w, "region")
  # A process with no investment window still has to sort somewhere: order on
  # whichever of its bars starts first.
  w$.ord <- pmin(w$build_start, w$stock_start, na.rm = TRUE)
  w$label <- stats::reorder(w$label, w$.ord)
  # Stock declared for a single year has no width to draw as a segment.
  pt <- w[is.finite(w$stock_start) & w$stock_start == w$stock_end, ,
          drop = FALSE]

  p <- .windows_plot(w, "label", pt,
                     title = "Process investment and operating windows")
  if (vary) p <- p + ggplot2::facet_wrap(~region)
  .facet_caption(p, w)
}

# Availability windows collapsed to one row per process-topology group
# (min build_start .. max build_end solid, tail to max oper_end), sized for
# large models where the per-process chart is an unreadable band. `groups`
# comes from .proc_groups() (R/report.R).
#' @noRd
.plot_windows_grouped <- function(w, groups) {
  if (is.null(w) || nrow(w) == 0 || length(groups) == 0) return(NULL)
  labs_ <- vapply(groups, function(g) g$index %||% g$label, character(1))
  labs_ <- paste0(labs_, " (", vapply(groups, function(g) g$n, integer(1)),
                  ")")
  map <- unlist(lapply(seq_along(groups), function(i)
    stats::setNames(rep(labs_[i], length(groups[[i]]$members)),
                    groups[[i]]$members)))
  w$grp <- unname(map[w$process])
  w <- w[!is.na(w$grp), , drop = FALSE]
  if (nrow(w) == 0) return(NULL)
  # An all-NA group must stay NA, not become Inf: min/max of nothing warns and
  # returns +/-Inf, which ggplot then tries to draw.
  rng <- function(v, f) {
    v <- v[is.finite(v)]
    if (length(v) == 0) NA_real_ else f(v)
  }
  agg <- do.call(rbind, lapply(split(w, w$grp), function(d) data.frame(
    grp = d$grp[1],
    build_start = rng(d$build_start, min),
    build_end   = rng(d$build_end, max),
    oper_end    = rng(d$oper_end, max),
    stock_start = rng(d$stock_start, min),
    stock_end   = rng(d$stock_end, max),
    ret_stock_start = rng(d$ret_stock_start, min),
    ret_stock_end   = rng(d$ret_stock_end, max),
    ret_new_start   = rng(d$ret_new_start, min),
    ret_new_end     = rng(d$ret_new_end, max),
    stringsAsFactors = FALSE)))
  agg$.ord <- pmin(agg$build_start, agg$stock_start, na.rm = TRUE)
  agg$grp <- stats::reorder(agg$grp, agg$.ord)
  pt <- agg[is.finite(agg$stock_start) & agg$stock_start == agg$stock_end, ,
            drop = FALSE]
  .windows_plot(agg, "grp", pt,
                title = "Process investment and operating windows (by structure)",
                caption = "(n) = processes; Gk = group, see index table")
}

# `class`/`comm`/`by` belong to the object collection, so with `type` left at
# its default they select it; naming `type = "windows"` alongside them is a
# contradiction rather than a silent drop of the filters.
#' @noRd
.autoplot_container_type <- function(type, type_given, filters_given) {
  type <- match.arg(type, c("windows", "objects"))
  if (filters_given && type_given && identical(type, "windows")) {
    stop("autoplot(type = \"windows\") draws process windows and reads none ",
         "of `class`/`comm`/`by`. Drop `type =` to draw the object ",
         "collection, or drop the filters.", call. = FALSE)
  }
  if (filters_given && !type_given) "objects" else type
}

#' @param object a `model` / `repository` object (autoplot methods).
#' @param type `"windows"` for the investment and operating windows,
#'   `"objects"` for the declared objects over years
#'   ([plot_object_collection()]). Passing `class`, `comm` or `by` selects
#'   `"objects"`.
#' @param class,comm,by passed on to [plot_object_collection()]: which object
#'   classes to keep, which commodities they must reference, and the column
#'   carrying the series key.
#' @param ... passed on to [plot_process_windows()] or
#'   [plot_object_collection()].
#' @rdname plot_process_windows
#' @exportS3Method ggplot2::autoplot
autoplot.model <- function(object, type = c("windows", "objects"),
                           class = NULL, comm = NULL, by = "process", ...) {
  type <- .autoplot_container_type(
    type, !missing(type),
    !is.null(class) || !is.null(comm) || !missing(by))
  if (identical(type, "objects")) {
    return(plot_object_collection(object, class = class, comm = comm,
                                  by = by, ...))
  }
  plot_process_windows(object, ...)
}

#' @rdname plot_process_windows
#' @exportS3Method ggplot2::autoplot
autoplot.repository <- function(object, type = c("windows", "objects"),
                                class = NULL, comm = NULL, by = "process",
                                ...) {
  type <- .autoplot_container_type(
    type, !missing(type),
    !is.null(class) || !is.null(comm) || !missing(by))
  if (identical(type, "objects")) {
    return(plot_object_collection(object, class = class, comm = comm,
                                  by = by, ...))
  }
  plot_process_windows(object, ...)
}

# The value axis of a scenario chart: the quantity and its unit, from the
# commodity for flows and from the processes for capacities. A fuel mix is in
# the units of its `fuels`, whatever `comm` is. No unit when the model declares
# none.
#' @noRd
.mix_axis_label <- function(scen, type, comm = NULL, fuels = NULL) {
  if (type == "fuel") {
    mod <- tryCatch(scen@model, error = function(e) NULL)
    cm <- tryCatch(getObjects(mod, "commodity"), error = function(e) list())
    cm <- Filter(function(z) z@name %in% fuels, cm)
    u <- unique(unlist(lapply(cm, function(z)
      tryCatch(as.character(getUnit(z)), error = function(e) NULL))))
    u <- sort(u[!is.na(u) & nzchar(u)])
    return(paste(c("fuel input", if (length(u)) paste(u, collapse = " and ")),
                 collapse = ", "))
  }
  what <- switch(type, generation = "output",
                 capacity = "capacity", new_capacity = "new capacity", "value")
  mod <- tryCatch(scen@model, error = function(e) NULL)
  u <- NA_character_
  if (!is.null(mod) && type %in% c("capacity", "new_capacity")) {
    pr <- tryCatch(getObjects(mod, "technology"), error = function(e) list())
    cu <- unlist(lapply(pr, function(p) {
      d <- tryCatch(p@units, error = function(e) NULL)
      if (is.data.frame(d) && nrow(d) && "capacity" %in% names(d)) {
        as.character(d$capacity[1])
      }
    }))
    cu <- cu[!is.na(cu) & nzchar(cu)]
    if (length(cu)) u <- names(sort(table(cu), decreasing = TRUE))[1]
  } else if (!is.null(mod) && length(comm) == 1L) {
    cm <- tryCatch(getObjects(mod, "commodity"), error = function(e) list())
    k <- which(vapply(cm, function(z) identical(z@name, comm), logical(1)))
    if (length(k)) u <- tryCatch(getUnit(cm[[k[1]]]), error = function(e) NA_character_)
  }
  lab <- if (type == "generation" && length(comm) == 1L) {
    paste(comm, what)
  } else what
  if (length(u) == 1L && !is.na(u) && nzchar(u)) paste0(lab, ", ", u) else lab
}

# The colour of the demand overlay on the mix and dispatch charts.
.demand_colour <- "red"

# The demand met in each year and region, at the annual level. NULL when the
# solution does not hold it; the caller then falls back on the parameter.
#' @noRd
.mix_annual_demand <- function(scen, comm, like, wyear = NULL) {
  d <- tryCatch(as.data.frame(getData(scen, "vDemInp", comm = comm, merge = TRUE, process = FALSE,
                                      timeframe = "ANNUAL",
                                      wyear = .mix_wyear(scen, wyear))),
                error = function(e) NULL)
  if (is.null(d) || !nrow(d) || !all(c("year", "value") %in% names(d))) {
    return(NULL)
  }
  if ("region" %in% names(d) && "region" %in% names(like)) {
    d <- d[d$region %in% unique(like$region), , drop = FALSE]
  }
  d <- d[d$year %in% unique(like$year), , drop = FALSE]
  if (!nrow(d)) NULL else d
}

# Hourly dispatch: stacked columns by process over the hour of the day, the
# demand as a line. A `panel` column, when present, gives one facet per value.
#' @noRd
.dispatch_plot <- function(bars, dem, title = NULL, caption = NULL,
                           scen = NULL, palette = NULL, order = "firmness",
                           comm = NULL, style = "col") {
  by <- intersect(c("process", "hour", "panel"), names(bars))
  agg <- stats::aggregate(bars[["value"]], by = bars[by], FUN = sum)
  names(agg)[ncol(agg)] <- "value"
  agg$process <- .process_factor(scen, agg$process, palette, order)
  mix_layer <- if (identical(style, "area")) {
    # stacked areas need every process at every hour, and a process that
    # both supplies and draws (a store) as two bands, one each side of zero
    grid <- unique(agg[setdiff(by, "process")])
    full <- merge(merge(grid, data.frame(process = levels(droplevels(agg$process))),
                        by = NULL), agg, all.x = TRUE)
    full$process <- factor(full$process, levels = levels(agg$process))
    full$value[is.na(full$value)] <- 0
    side <- function(f, tag) {
      d <- full
      d$value <- f(d$value, 0)
      d$.band <- paste(d$process, tag)
      d[order(d$hour), , drop = FALSE]
    }
    band <- rbind(side(pmax, "+"), side(pmin, "-"))
    band <- band[band$.band %in% unique(band$.band[band$value != 0]), ,
                 drop = FALSE]
    # the bands stack in the order of the processes
    lev <- levels(full$process)
    band$.band <- factor(band$.band, levels = intersect(
      c(paste(lev, "+"), paste(lev, "-")), band$.band))
    ggplot2::geom_area(data = band, ggplot2::aes(group = .data$.band),
                       position = "stack")
  } else {
    ggplot2::geom_col(width = 1)
  }
  p <- ggplot2::ggplot(agg, ggplot2::aes(.data$hour, .data$value,
                                         fill = .data$process)) +
    mix_layer +
    ggplot2::labs(x = "hour", y = .mix_axis_label(scen, "generation", comm),
                  fill = "process", title = title, caption = caption) +
    theme_energyRt()
  for (comp in .legend_compact(length(unique(agg$process)))) p <- p + comp
  if (!is.null(scen)) p <- p + .process_fill_scale(scen, agg$process, palette)
  if (!is.null(dem) && nrow(dem) > 0 && "hour" %in% names(dem)) {
    dby <- intersect(c("hour", "panel"), names(dem))
    dl <- stats::aggregate(dem[["value"]], by = dem[dby], FUN = sum)
    names(dl)[ncol(dl)] <- "value"
    p <- p + ggplot2::geom_line(data = dl,
      ggplot2::aes(.data$hour, .data$value, linetype = "demand"),
      inherit.aes = FALSE, linewidth = 0.8, colour = .demand_colour) +
      ggplot2::scale_linetype_manual(values = c(demand = "solid"), name = NULL) +
      ggplot2::guides(fill = ggplot2::guide_legend(order = 1L, ncol = 1L),
                      linetype = ggplot2::guide_legend(order = 2L)) +
      .legend_stack()
  }
  if ("panel" %in% names(agg)) {
    p <- p + ggplot2::facet_wrap(~panel)
  }
  p
}

# One dispatch day per distinct calendar of a scenario whose milestones run on
# calendars of their own: the last milestone that uses each calendar, and a
# day to show it on -- one every calendar has when there is such a day,
# otherwise the calendar's own first. NULL when no milestone names a calendar
# or the calendars have no hourly level.
#' @noRd
.dispatch_panels <- function(scen) {
  yc <- getYearCalendars(scen)
  if (is.null(yc)) return(NULL)
  host <- .calendar_host(scen)
  years <- intersect(names(yc), as.character(.lp_years(host@horizon)))
  if (!length(years)) return(NULL)
  nm <- .year_calendar_names(scen)
  cal_of <- vapply(years, function(y) {
    own <- if (is.null(nm)) NA_character_ else nm[[y]] %||% NA_character_
    if (is.na(own)) host@calendar@name else own
  }, character(1))
  rep_year <- tapply(as.integer(years), cal_of, max)
  days_of <- function(y) {
    sp <- .slice_parts(yc[[as.character(y)]])
    if (is.null(sp)) character(0) else unique(sp$parent)
  }
  days <- lapply(rep_year, days_of)
  if (any(lengths(days) == 0L)) return(NULL)
  common <- Reduce(intersect, days)
  out <- data.frame(
    year = as.integer(rep_year),
    calendar = names(rep_year),
    day = vapply(days, function(d) if (length(common)) common[1] else d[1],
                 character(1)),
    stringsAsFactors = FALSE)
  out <- out[order(out$year), , drop = FALSE]
  out$panel <- paste0(out$year, "  ", out$calendar, "  ", out$day)
  rownames(out) <- NULL
  out
}

# The dispatch of `.dispatch_panels()`: one facet per distinct calendar.
#' @noRd
.plot_dispatch_panels <- function(scen, panels = .dispatch_panels(scen),
                                  comm = "ELC", top_n = 12,
                                  palette = NULL) {
  if (is.null(panels) || !nrow(panels)) return(NULL)
  parts <- lapply(seq_len(nrow(panels)), function(i) {
    mx <- getMix(scen, type = "generation", comm = comm,
                 year = panels$year[i],
                 timeslice = paste0("^", panels$day[i], "_"), top_n = top_n)
    if (!nrow(mx) || !"hour" %in% names(mx)) return(NULL)
    mx$panel <- panels$panel[i]
    mx
  })
  mx <- dplyr::bind_rows(parts)
  if (!nrow(mx)) return(NULL)
  mx$panel <- factor(mx$panel, levels = panels$panel)
  .dispatch_plot(mx[mx$flow != "demand", , drop = FALSE],
                 mx[mx$flow == "demand", , drop = FALSE],
                 title = paste0("Dispatch by calendar (", comm, ") -- ",
                                scen@name),
                 caption = "one milestone year per distinct calendar",
                 scen = scen, palette = palette)
}

# The leaf timeslices of a calendar that has a level between ANNUAL and its
# finest one, each with the member of that level it sits in (`parent`, the
# "day") and its place inside it (`step`, the "hour"). The step is the number
# in the leaf's own label where every label carries one (`h00` -> 0), and the
# label's position otherwise. NULL for a calendar with a single level below
# ANNUAL, which has no day to draw a profile over.
#' @noRd
.slice_parts <- function(cal) {
  leaves <- tryCatch(.calendar_leaves(cal), error = function(e) NULL)
  lab <- tryCatch(.calendar_labels(cal), error = function(e) NULL)
  if (!length(leaves) || !is.data.frame(lab) || ncol(lab) < 3L ||
      nrow(lab) != length(leaves)) {
    return(NULL)
  }
  fin <- as.character(lab[[ncol(lab)]])
  tail_ok <- endsWith(leaves, paste0("_", fin))
  if (!all(tail_ok)) return(NULL)
  parent <- substr(leaves, 1L, nchar(leaves) - nchar(fin) - 1L)
  num <- suppressWarnings(as.integer(gsub("[^0-9]", "", fin)))
  step <- if (all(grepl("[0-9]", fin)) && !anyNA(num)) {
    num
  } else {
    match(fin, unique(fin))
  }
  data.frame(timeslice = leaves, parent = parent, step = step,
             stringsAsFactors = FALSE)
}

# The step of each timeslice in a result of `scen`, NA where it has none.
#' @noRd
.slice_step <- function(scen, timeslice) {
  cal <- tryCatch(scen@settings@calendar, error = function(e) NULL)
  sp <- if (is.null(cal)) NULL else .slice_parts(cal)
  if (is.null(sp)) return(rep(NA_integer_, length(timeslice)))
  sp$step[match(as.character(timeslice), sp$timeslice)]
}
