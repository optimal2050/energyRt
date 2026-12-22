# Weather scaling of timeslice parameters at interpolation.
#
# A `w` + column in a process's `@weather` (`wvarom`, `wcvarom`, `stg.wvarom`,
# `wact2ainp`, `wcost`, ...) multiplies the parameter fed by that column by
# coefficient x weather series in each timeslice, after interpolation and
# before the parameter is written. The series is read as the model code reads
# it for `waf`: at the region given by `mWeatherRegionAt` (the source region for
# a trade) and at the timeslice or its nearest ancestor that holds it. No model
# code is involved, so a scaled parameter has no weather-year dimension: with
# several weather years the scaling stops with an error.
#
# Efficiencies (`wcinp2use` ... `wteff`) and the availability and demand
# factors (`waf`, `wafs`, `wafc`, `*.waf`, `wava`, `wdem`) are applied in the
# model code instead and are not handled here.

#' @noRd
.WS_ID <- c(technology = "tech", storage = "stg", supply = "sup", trade = "trade")

# Parameters scaled elsewhere, or not process data.
#' @noRd
.WS_EXCLUDE <- c(names(.WEFF_BASE),
                 "pTechAf", "pTechAfs", "pTechAfc", "pStorageAf", "pStorageInpAf",
                 "pStorageOutAf", "pTradeIrAf", "pTradeIrAfs", "pSupAva", "pDemand",
                 "pStorageStartLevel")

# `w` before the column's last part: `varom` -> `wvarom`, `stg.varom` -> `stg.wvarom`.
#' @noRd
.ws_wcol <- function(col) sub("^(.*\\.)?([^.]+)$", "\\1w\\2", col)

# The scalable parameters: class, the column that feeds them, its `w` column,
# the process key, the other key dimensions a link may name, and the region
# dimension the series is read at.
#' @noRd
.weather_scaling_specs <- function() {
  rows <- lapply(names(.modInp), function(nm) {
    e <- .modInp[[nm]]
    dims <- unlist(e$dimSets)
    if (!isTRUE(e$type %in% c("numpar", "bounds")) || !"timeslice" %in% dims) return(NULL)
    if (!isTRUE(e$class %in% names(.WS_ID)) || is.null(e$colName) || is.null(e$slot)) return(NULL)
    if (nm %in% .WS_EXCLUDE) return(NULL)
    id <- .WS_ID[[e$class]]
    if (!id %in% dims) return(NULL)
    region <- if ("region" %in% dims) "region" else if ("src" %in% dims) "src" else NA_character_
    if (is.na(region) || !"year" %in% dims) return(NULL)
    by <- setdiff(dims, c(id, "region", "year", "timeslice"))
    data.frame(param = nm, class = e$class, col = e$colName, wcol = .ws_wcol(e$colName),
               id = id, by = paste(by, collapse = ","), region = region,
               stringsAsFactors = FALSE)
  })
  do.call(rbind, rows)
}

# The `w` columns a class takes, plus the key columns a link may need.
#' @noRd
.weather_scaling_cols <- function(cls) {
  sp <- .weather_scaling_specs()
  if (is.null(sp)) return(character())
  c(unique(sp$wcol[sp$class == cls]), "acomm")
}

# The product, over the weather series linked to each row of `d`, of
# coefficient x series, the series read at the row's region (column `region`
# of `d`) and timeslice or its nearest ancestor. `lk` holds `weather`, the
# `by` columns (NA = every member) and `.coef`. Without `wyear` in `d`, the
# factor is the weighted mean over the year's weather years. 1 where nothing
# is linked.
#   get  function(name) returning a parameter's rows as a data.frame, or NULL
#' @noRd
.weather_series_factor <- function(get, d, lk, by, region) {
  out <- rep(1, nrow(d))
  if (!nrow(d) || is.null(lk) || !nrow(lk)) return(out)
  chr <- function(x) {
    x <- as.data.frame(x, stringsAsFactors = FALSE)
    for (j in setdiff(names(x), c("value", ".coef"))) x[[j]] <- as.character(x[[j]])
    x
  }
  lk <- chr(lk)
  need <- c(by, region, "year", "timeslice")
  if (!all(need %in% names(d))) return(out)
  x <- chr(d[, intersect(c(need, "wyear"), names(d)), drop = FALSE])
  x$.id <- seq_len(nrow(x))
  # a link that leaves a key empty applies to every member of it
  for (k in by) {
    if (!k %in% names(lk)) lk[[k]] <- NA_character_
    wild <- is.na(lk[[k]])
    if (any(wild)) {
      lk <- rbind(lk[!wild, , drop = FALSE],
                  merge(lk[wild, setdiff(names(lk), k), drop = FALSE],
                        stats::setNames(data.frame(unique(x[[k]]), stringsAsFactors = FALSE), k)))
    }
  }
  x <- dplyr::inner_join(x, lk[, c("weather", by, ".coef")], by = by,
                         relationship = "many-to-many")
  if (!nrow(x)) return(out)
  if (!"wyear" %in% names(x)) {
    wyy <- get("pWyearWeight")
    if (is.null(wyy) || !nrow(wyy)) {
      wyy <- get("mWyearYear")
      if (is.null(wyy) || !nrow(wyy)) return(out)
      wyy <- chr(wyy); wyy$value <- 1
    }
    wyy <- chr(wyy)
    names(wyy)[names(wyy) == "value"] <- ".wyw"
    x <- dplyr::inner_join(x, wyy[, c("wyear", "year", ".wyw")], by = "year",
                           relationship = "many-to-many")
  } else {
    x$.wyw <- 1
  }
  names(x)[names(x) == region] <- ".reg"
  at <- get("mWeatherRegionAt")
  pw <- get("pWeather")
  ser <- rep(0, nrow(x))
  if (!is.null(at) && nrow(at) && !is.null(pw) && nrow(pw)) {
    at <- chr(at)
    names(at)[names(at) == "region"] <- ".reg"
    pw <- chr(pw)
    names(pw)[names(pw) == "region"] <- "regionp"
    names(pw)[names(pw) == "timeslice"] <- "parent"
    names(pw)[names(pw) == "value"] <- "wval"
    x$.row <- seq_len(nrow(x))
    y <- dplyr::inner_join(x[, c(".row", "weather", ".reg", "year", "timeslice", "wyear")],
                           at[, c("weather", ".reg", "regionp")], by = c("weather", ".reg"),
                           relationship = "many-to-many")
    pc <- get("mTimesliceParentChildE")
    anc <- if (is.null(pc) || !nrow(pc)) {
      data.frame(timeslice = unique(y$timeslice), parent = unique(y$timeslice),
                 stringsAsFactors = FALSE)
    } else {
      data.frame(timeslice = as.character(pc$timeslicep), parent = as.character(pc$timeslice),
                 stringsAsFactors = FALSE)
    }
    y <- dplyr::inner_join(y, anc, by = "timeslice", relationship = "many-to-many")
    pby <- intersect(c("weather", "wyear", "regionp", "year", "parent"), names(pw))
    # a key the series leaves empty holds at every member of it
    pby <- pby[vapply(pby, function(k) !anyNA(pw[[k]]), logical(1))]
    y <- dplyr::inner_join(y, pw[, c(pby, "wval")], by = pby, relationship = "many-to-many")
    if (nrow(y)) {
      s <- tapply(y$wval, y$.row, sum)
      ser[as.integer(names(s))] <- as.numeric(s)
    }
  }
  x$.f <- x$.coef * ser
  pr <- stats::aggregate(list(.f = x$.f), by = list(.id = x$.id, wyear = x$wyear, .wyw = x$.wyw),
                         FUN = prod)
  num <- tapply(pr$.f * pr$.wyw, pr$.id, sum)
  den <- tapply(pr$.wyw, pr$.id, sum)
  out[as.integer(names(num))] <- as.numeric(num / den)
  out
}

# The `w` columns declared on the objects of the scenario: one row per
# parameter, process, weather series and key, with its coefficient.
#' @noRd
.weather_scaling_links <- function(scen, specs) {
  rows <- dplyr::bind_rows(apply_to_scenario_data(
    scen = scen, classes = names(.WS_ID), as_list = TRUE,
    func = function(x) {
      w <- tryCatch(as.data.frame(x@weather), error = function(e) NULL)
      o <- list()
      if (is.null(w) || !nrow(w)) return(o)
      cls <- class(x)[1]
      sp <- specs[specs$class == cls & specs$wcol %in% names(w), , drop = FALSE]
      out <- lapply(seq_len(nrow(sp)), function(i) {
        v <- w[[sp$wcol[i]]]
        k <- !is.na(v)
        if (!any(k)) return(NULL)
        by <- if (nzchar(sp$by[i])) strsplit(sp$by[i], ",")[[1]] else character()
        d <- data.frame(param = sp$param[i], id = x@name, weather = as.character(w$weather[k]),
                        .coef = as.numeric(v[k]), stringsAsFactors = FALSE)
        for (b in by) d[[b]] <- if (b %in% names(w)) as.character(w[[b]][k]) else NA_character_
        d
      })
      o[[x@name]] <- dplyr::bind_rows(out)
      o
    }))
  if (is.null(rows) || !nrow(rows)) return(NULL)
  rows
}

# Multiply every scaled parameter by its weather factor. Run in
# interpolate_model() after interpolation and the calendar and region filters,
# before the values are read by the maps, folded or pruned.
#' @noRd
.apply_weather_scaling <- function(scen) {
  specs <- .weather_scaling_specs()
  if (is.null(specs)) return(scen)
  links <- .weather_scaling_links(scen, specs)
  if (is.null(links)) return(scen)
  wy <- as.character(scen@modInp@sets$wyear %||% character())
  if (length(wy) > 1L) {
    stop("Weather scaling of ", paste(unique(links$param), collapse = ", "),
         " reads one weather year, and the model has ", length(wy), " (",
         paste(wy, collapse = ", "), "). Use one weather year, or a weather link ",
         "the model code applies (waf, wafs, wafc, the efficiency columns).", call. = FALSE)
  }
  bad <- links[!is.finite(links$.coef) | links$.coef < 0, , drop = FALSE]
  if (nrow(bad)) {
    stop("Weather scaling: a coefficient must be a non-negative number (",
         paste(utils::head(paste(bad$param, bad$id, sep = "/"), 5), collapse = ", "), ").",
         call. = FALSE)
  }
  get <- function(nm) {
    p <- scen@modInp@parameters[[nm]]
    if (is.null(p)) return(NULL)
    d <- get_data_slot(p, optional = TRUE)
    if (is.null(d)) NULL else as.data.frame(d)
  }
  for (pn in unique(links$param)) {
    sp <- specs[specs$param == pn, , drop = FALSE]
    lk <- links[links$param == pn, , drop = FALSE]
    by <- if (nzchar(sp$by)) strsplit(sp$by, ",")[[1]] else character()
    d <- get(pn)
    if (is.null(d)) d <- data.frame()
    sel <- if (nrow(d)) as.character(d[[sp$id]]) %in% lk$id else logical()
    gone <- setdiff(lk$id, if (nrow(d)) unique(as.character(d[[sp$id]])) else character())
    if (length(gone)) {
      stop("Weather scaling: ", sp$wcol, " scales ", sp$col, ", which ",
           paste(gone, collapse = ", "), " does not declare. Declare ", sp$col,
           " for it; the default is not scaled.", call. = FALSE)
    }
    sub <- d[sel, , drop = FALSE]
    rest <- d[!sel, , drop = FALSE]
    # rows that hold for every timeslice, region or year become explicit, so
    # each can take its own factor
    tmp <- scen@modInp@parameters[[pn]]
    if ("inMemory" %in% methods::slotNames(tmp)) tmp@inMemory <- TRUE
    tmp@data <- data.table::as.data.table(sub)
    ms <- .fold_member_sets(scen, sub, dims = c("timeslice", "region", "year"), pname = pn)
    if (length(ms)) sub <- as.data.frame(unfold_parameter(tmp, ms))
    names(lk)[names(lk) == "id"] <- sp$id
    .ws_cover_check(scen, sub, lk, sp)
    sub$value <- sub$value * .weather_series_factor(get, sub, lk, c(sp$id, by), sp$region)
    new <- data.table::rbindlist(list(data.table::as.data.table(rest),
                                      data.table::as.data.table(sub)),
                                 use.names = TRUE, fill = TRUE)
    # unfolding a wildcard writes its column as character; restore the classes
    new <- data.table::as.data.table(force_cols_classes(new))
    scen <- .interp_write_param(scen, pn, new)
  }
  scen
}

# A series must hold a value (0 included) at every timeslice a scaled row has,
# or at an ancestor of it: a gap would read as 0 and remove the parameter there.
# The timeslices a series holds are those its weather object gives; an object
# with rows of no timeslice holds at all of them.
#' @noRd
.ws_cover_check <- function(scen, sub, lk, sp) {
  if (!nrow(sub)) return(invisible())
  wt <- dplyr::bind_rows(apply_to_scenario_data(
    scen = scen, classes = "weather", as_list = TRUE,
    func = function(x) {
      sl <- if ("timeslice" %in% names(x@weather)) unique(as.character(x@weather$timeslice)) else character()
      o <- list()
      o[[x@name]] <- data.frame(weather = x@name, timeslice = if (length(sl)) sl else NA_character_,
                                stringsAsFactors = FALSE)
      o
    }))
  if (is.null(wt) || !nrow(wt)) return(invisible())
  full <- unique(wt$weather[is.na(wt$timeslice)])
  x <- dplyr::distinct(dplyr::inner_join(
    data.frame(id = as.character(sub[[sp$id]]), timeslice = as.character(sub$timeslice),
               stringsAsFactors = FALSE),
    data.frame(id = as.character(lk[[sp$id]]), weather = as.character(lk$weather),
               stringsAsFactors = FALSE),
    by = "id", relationship = "many-to-many"))
  x <- x[!x$weather %in% full, , drop = FALSE]
  if (!nrow(x)) return(invisible())
  miss <- .weather_uncovered(scen, x[, c("weather", "timeslice")], wt[!is.na(wt$timeslice), ])
  if (nrow(miss)) {
    miss <- dplyr::distinct(dplyr::inner_join(x, miss, by = c("weather", "timeslice"))[, c("id", "weather")])
    stop(sp$wcol, ": the weather series has no value at the timeslices of ", sp$col, " (",
         paste(utils::head(paste(miss$id, miss$weather, sep = "/"), 5), collapse = ", "),
         "). Give the weather the timeframe of the parameter or a coarser one.", call. = FALSE)
  }
  invisible()
}
