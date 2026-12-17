#' An S4 class to declare a demand in the model
#' 
#' @name class-demand
#'
#' @md
#' @slot name `r get_slot_doc("demand", "name")`
#' @slot desc `r get_slot_doc("demand", "desc")`
#' @slot commodity `r get_slot_doc("demand", "commodity")`
#' @slot units `r get_slot_doc("demand", "units")`
#' @slot demand `r get_slot_doc("demand", "demand")`
#' @slot scale `r get_slot_doc("demand", "scale")`
#' @slot weather `r get_slot_doc("demand", "weather")`
#' @slot cluster `r get_slot_doc("demand", "cluster")`
#' @slot geoframe `r get_slot_doc("demand", "geoframe")`
#' @slot region `r get_slot_doc("demand", "region")`
#' @slot defVal `r get_slot_doc("demand", "defVal")`
#' @slot interpolation `r get_slot_doc("demand", "interpolation")`
#' @slot misc `r get_slot_doc("demand", "misc")`
#'
#' @include class-commodity.R
#' @rdname class-demand
#'
#' @export
setClass("demand",
  representation(
    name = "character",
    desc = "character",
    commodity = "character",
    units = "data.frame",
    demand = "data.frame",
    scale = "data.frame",
    weather = "data.frame",
    cluster = "data.frame",
    geoframe = "character",
    region = "character",
    defVal = "data.frame",
    interpolation = "data.frame",
    misc = "list"
  ),
  prototype(
    name = "",
    desc = "",
    units = data.frame(
      comm = character(),
      scale = character(),
      currency = character(),
      stringsAsFactors = FALSE
    ),
    geoframe = character(),
    region = character(),
    demand = data.frame(
      cluster = character(),
      region = character(),
      year = integer(),
      timeslice = character(),
      demand = numeric(),
      stringsAsFactors = FALSE
    ),
    # A multiplier on `@demand`, by year and region. It is the model parameter
    # `pDemScale`, multiplied with `pDemand` in `eqDemInp`, so the demand table
    # is the same in every year and folds to one copy (`fold = "year"`).
    # Interpolated
    # `back.inter.forth`: linear between the years declared here, constant
    # beyond them, and 1 where the slot says nothing.
    #
    # The demand of a year is the table at that year times the scale of that
    # year; the table may name years of its own or none. The slot has no
    # `timeslice` column: it scales a level and does not re-shape a year.
    #
    # `@units` says which side carries the measure: `units$comm` with a
    # dimensionless scale is a growth path, `units$scale` over a dimensionless
    # `@demand` shape is a level path in the commodity's own unit. Exactly one
    # of the two, so that their product is the commodity.
    scale = data.frame(
      cluster = character(),
      region = character(),
      year = integer(),
      scale = numeric(),
      stringsAsFactors = FALSE
    ),
    # A weather factor on the demand: the value of each slice is multiplied by
    # `wdem` times the weather series at that slice, in the weather year the
    # row of `eqDemInp` belongs to. One multiplier and no `.lo`/`.up`/`.fx`:
    # demand is a value, not a bound.
    weather = data.frame(
      cluster = character(),
      weather = character(),
      unit = character(),
      transform = character(),
      wdem = numeric(),
      stringsAsFactors = FALSE
    ),
    # Declaration of the demand's parallel parts. For demand a cluster is a
    # SUB-REGIONAL SHARE: the object carries one coarse total and each cluster
    # takes a fixed fraction of it in one finer region. Variant expansion mints
    # one `dem` set member per cluster, and `pDemand` is indexed by `dem`, so
    # the parts are summed back by `eqDemInp` -- the coarse figure is the
    # AGGREGATE of its children and stays the number you edit.
    #
    # Only `dem.share.fx`, and deliberately so. A `lo`/`up` split would need
    # the LP to CHOOSE where load sits, and there is no variable indexed by
    # `dem` for such a bound to act on: `pDemand` sits on the right-hand side
    # of an equality. Fixed is what the data supports.
    #
    # Shares are fractions of THIS object's total and must sum to 1, so one
    # demand object is one coarse region -- several zones are several objects,
    # the same way one `lossTranches()` object is one line.
    cluster = data.frame(
      cluster = character(),
      desc = character(),
      region = character(),
      dem.share.fx = numeric(),
      order = integer(),
      stringsAsFactors = FALSE
    ),
    # Per-object overrides of the catalogue's default and interpolation
    # rule, keyed by PARAMETER name (a column name of this class is
    # accepted and resolved). Empty by default: one row, zero columns,
    # so `$<-` works. See `.check_param_overrides()`.
    defVal = data.frame(row.names = 1L),
    interpolation = data.frame(row.names = 1L),
    misc = list()
  ),
  S3methods = FALSE
)

setMethod("initialize", "demand", function(.Object, ...) {
  .refuse_initialize_dots("demand", "newDemand", ...)
  .Object
})

#' Create new demand object
#'
#' @param name `r get_slot_doc("demand", "name")`
#' @param desc `r get_slot_doc("demand", "desc")`
#' @param commodity `r get_slot_doc("demand", "commodity")`
#' @param unit character, the object's own measure, stored in `@units$comm`.
#'   See [getUnit()].
#' @param scale_unit character, the measure of `@scale$scale`, stored in
#'   `@units$scale`. Give it when `@demand` holds a dimensionless shape and
#'   the scale carries the quantity; leave it empty when `@demand` is already
#'   in the commodity's unit and the scale is a plain multiplier.
#' @param growth,growth_unit deprecated names of `scale` and `scale_unit`.
#' @param units `r get_slot_doc("demand", "units")`
#' @param demand `r get_slot_doc("demand", "demand")`
#' @param scale `r get_slot_doc("demand", "scale")`
#' @param weather `r get_slot_doc("demand", "weather")`
#' @param cluster `r get_slot_doc("demand", "cluster")`
#' @param geoframe `r get_slot_doc("demand", "geoframe")`
#' @param region `r get_slot_doc("demand", "region")`
#' @param misc `r get_slot_doc("demand", "misc")`
#' @param ... further named slots of the class -- set on the new object by
#'   `newDemand()`, replacing the current values in `update()`.
#'
#' @rdname newDemand
#' @order 1
#' @return demand object with given specifications.
#' @export
#'
#' @examples
#' DSTEEL <- newDemand(
#'  name = "DSTEEL",
#'  desc = "Steel demand",
#'  commodity = "STEEL",
#'  unit = "Mt",
#'  demand = data.frame(
#'     region = "TOPIA", # NA for every region
#'     year = c(2020, 2030, 2050),
#'     timeslice = "ANNUAL",
#'     demand = c(100, 200, 300)
#'  ),
#'  region = "TOPIA", # optional, to narrow the specification of the demand
#'  )
#'  class(DSTEEL)
#'  draw(DSTEEL)
#'
newDemand <- function(
    name = "",
    desc = character(),
    commodity = character(),
    unit = character(),
    scale_unit = character(),
    units = data.frame(),
    demand = data.frame(),
    scale = data.frame(),
    weather = data.frame(),
    cluster = data.frame(),
    geoframe = character(),
    region = character(),
    misc = list(),
    growth = NULL,
    growth_unit = NULL,
    ...)
{
  arg <- .demand_legacy_args(list(
    desc = desc,
    commodity = commodity,
    unit = unit,
    scale_unit = scale_unit,
    units = units,
    demand = demand,
    scale = scale,
    weather = weather,
    cluster = cluster,
    geoframe = geoframe,
    region = region,
    misc = misc,
    growth = growth,
    growth_unit = growth_unit,
    ...
  ))
  do.call(.data2slots, c(list("demand", name), arg))
}

# Which side of the declaration carries the commodity's unit. Exactly one of
# them may: their product is the demand, so a unit on both squares it.
# Reported and cross-checked, never converted, as every other unit in the
# package.
.check_demand_units <- function(obj) {
  u <- as.data.frame(obj@units)
  pick <- function(cc) {
    if (!NROW(u) || !cc %in% names(u)) return(NA_character_)
    v <- as.character(u[[cc]][1])
    if (length(v) != 1 || is.na(v) || !nzchar(v)) NA_character_ else v
  }
  q <- pick("comm")
  f <- pick("scale")
  if (is.na(f)) f <- pick("growth")   # an object saved before the rename
  if (!is.na(q) && !is.na(f)) {
    stop("Demand '", obj@name, "': both `unit` (", q, ") and `scale_unit` (",
         f, ") claim a measure, so their product would be ", q, " times ", f,
         ".\n  Exactly one side carries it: the quantity in `@demand`, or the ",
         "level in `@scale` over a dimensionless shape.", call. = FALSE)
  }
  invisible(TRUE)
}

# A demand made of several pieces (a scale, a weather factor) with no unit on
# any of them: nothing says which piece holds the level.
.demand_unit_missing <- function(obj) {
  u <- as.data.frame(obj@units)
  has <- function(cc) NROW(u) && cc %in% names(u) && !is.na(u[[cc]][1]) &&
    nzchar(as.character(u[[cc]][1]))
  if (has("comm") || has("scale") || has("growth")) return(FALSE)
  linked <- methods::.hasSlot(obj, "weather") && NROW(obj@weather) > 0
  !is.null(.demand_scale(obj)) || linked
}

# Warnings at construction, run by `.data2slots()`.
.warn_demand_units <- function(obj) {
  if (.demand_unit_missing(obj)) {
    warning("Demand '", obj@name, "' has a scale or a weather factor and no ",
            "unit, so nothing says which part holds the level.\n  Give ",
            "`unit =` when the demand table is in the commodity's unit, or ",
            "`scale_unit =` when the scale is.", call. = FALSE)
  }
  # a weather series multiplies the demand, so it is a plain number unless a
  # transform makes one of it
  wt <- if (methods::.hasSlot(obj, "weather")) as.data.frame(obj@weather) else NULL
  if (NROW(wt) && "unit" %in% names(wt)) {
    tr <- if ("transform" %in% names(wt)) as.character(wt$transform) else
      rep(NA_character_, nrow(wt))
    bad <- !is.na(wt$unit) & nzchar(as.character(wt$unit)) &
      (is.na(tr) | !nzchar(tr))
    if (any(bad)) {
      warning("Demand '", obj@name, "': the weather series ",
              paste(unique(as.character(wt$weather[bad])), collapse = ", "),
              " is expected in ", paste(unique(as.character(wt$unit[bad])), collapse = ", "),
              " and multiplies the demand as it is.\n  A series with a unit ",
              "needs a `transform` that turns it into a factor.", call. = FALSE)
    }
  }
  invisible(obj)
}

# Annual demand totals by year, as the LP reads them, for the reports.
#
# Two things a bare `sum(@demand$demand)` gets wrong. Timeslice values are
# RATES, so a year's total is `sum(value * weight)` -- equal to the bare sum
# only where every weight is 1, true on a full hourly calendar and wrong on
# every sample of one. And `@scale` is a level the declaration does not
# carry, so a demand that grows reports its base year for every year.
#
# Returns a (year, total) frame over the years either declaration names, or
# NULL when there is nothing to total.
.demand_annual_totals <- function(obj, calendar = NULL, years = NULL) {
  d <- tryCatch(as.data.frame(obj@demand), error = function(e) NULL)
  if (!NROW(d) || !"demand" %in% names(d)) return(NULL)
  if (!"region" %in% names(d)) d$region <- NA_character_
  if (!"year" %in% names(d)) d$year <- NA_integer_
  w <- NULL
  if (!is.null(calendar) && "timeslice" %in% names(d)) {
    # A declaration carries the slices of the calendar it was written for. On
    # a SAMPLE the rows outside the sample are dropped at interpolation, and
    # `.timeslice_weight_vec()` would instead give them a weight of 1 -- so a
    # 672-slice sample of an 8760-slice declaration would total both.
    ks <- tryCatch(as.character(calendar@timeslice_share$timeslice),
                   error = function(e) NULL)
    if (length(ks)) {
      keep <- is.na(d$timeslice) | as.character(d$timeslice) %in% ks
      d <- d[keep, , drop = FALSE]
      if (!NROW(d)) return(NULL)
    }
    w <- tryCatch(.timeslice_weight_vec(d, calendar), error = function(e) NULL)
  }
  v <- as.numeric(d$demand) * (if (is.null(w)) 1 else w)
  # aggregate() drops NA groups, and `NA` is the wildcard on both keys here
  key <- paste(as.character(d$region), as.character(d$year), sep = "\r")
  s <- tapply(v, key, sum, na.rm = TRUE)
  parts <- do.call(rbind, strsplit(names(s), "\r", fixed = TRUE))
  ann <- data.frame(region = parts[, 1], year = parts[, 2],
                    value = as.numeric(s), stringsAsFactors = FALSE)
  ann$region[ann$region == "NA"] <- NA_character_
  ann$year <- suppressWarnings(as.integer(ann$year))
  regs <- tryCatch(as.character(obj@region), error = function(e) NULL)
  if (!length(regs)) regs <- NULL
  ann <- tryCatch(as.data.frame(.demand_apply_scale(
    obj, ann, regions = regs, years = years, value_col = "value")),
    error = function(e) ann)
  ann <- ann[!is.na(ann$year), , drop = FALSE]
  if (!NROW(ann)) return(NULL)
  tot <- tapply(ann$value, ann$year, sum, na.rm = TRUE)
  out <- data.frame(year = as.integer(names(tot)), total = as.numeric(tot),
                    stringsAsFactors = FALSE)
  out[order(out$year), , drop = FALSE]
}

# The `@scale` table of a demand, with the columns cluster, region, year and
# scale. An object saved when the slot was `@growth` keeps that table as an
# attribute, which is read here under the new names.
.demand_scale <- function(obj) {
  g <- if (methods::.hasSlot(obj, "scale")) as.data.frame(obj@scale) else NULL
  if (!NROW(g)) {
    old <- attr(obj, "growth")
    if (is.data.frame(old) && nrow(old)) {
      g <- as.data.frame(old)
      names(g)[names(g) == "growth"] <- "scale"
    }
  }
  if (!NROW(g) || !"scale" %in% names(g)) return(NULL)
  g <- g[!is.na(g$scale), , drop = FALSE]
  if (!NROW(g)) return(NULL)
  for (k in c("cluster", "region", "year")) if (!k %in% names(g)) g[[k]] <- NA
  g
}

# The years `@scale` declares, for a reader of the year axis.
.demand_scale_years <- function(obj) {
  g <- .demand_scale(obj)
  if (is.null(g)) return(integer(0))
  sort(unique(stats::na.omit(as.integer(g$year))))
}

# The demand table times `@scale`, for the readers that total a demand OBJECT
# (plots, reports, region totals). The model itself keeps the two apart, as
# `pDemand` and `pDemScale`, and multiplies them in `eqDemInp`.
#
# `dat` holds rows of the table or totals of them (region, year, value, ...).
# The demand of a year is the table at that year times the scale of that year,
# each brought to the year by the same rule: linear between the years it
# declares, constant beyond them. A table naming no year is the same in every
# year, and the scale is 1 for a key the slot says nothing about. The result
# has one row for each year of `years`, of the slot and of the table.
.demand_apply_scale <- function(obj, dat, regions = NULL, years = NULL,
                                value_col = "value") {
  g <- .demand_scale(obj)
  if (is.null(g)) return(dat)
  if ("timeslice" %in% names(g)) {
    stop("Demand '", obj@name, "': `@scale` carries a `timeslice` column. ",
         "The slot scales a level by year and region; it does not re-shape a ",
         "year.", call. = FALSE)
  }
  .check_demand_units(obj)
  d <- as.data.frame(dat)
  if (!NROW(d) || !value_col %in% names(d)) return(dat)
  cols0 <- names(d)
  if (!"cluster" %in% names(d)) d$cluster <- NA_character_
  if (!"region" %in% names(d)) d$region <- NA_character_
  # a scale that names regions cannot act on a row for every region
  if (any(!is.na(g$region)) && any(is.na(d$region)) && length(regions)) {
    d <- as.data.frame(.expand_na_region(data.table::as.data.table(d), regions))
    if (!"cluster" %in% names(d)) d$cluster <- NA_character_
  }
  if (!"year" %in% names(d)) d$year <- NA_integer_
  yrs <- sort(unique(stats::na.omit(c(as.integer(years), as.integer(g$year),
                                      as.integer(d$year)))))
  if (!length(yrs)) return(dat)
  hit <- function(col, val) is.na(val) | is.na(col) | col == val
  fac_for <- function(clu, reg) {
    gi <- g[hit(g$cluster, clu) & hit(g$region, reg), , drop = FALSE]
    if (!NROW(gi)) return(stats::setNames(rep(1, length(yrs)), yrs))
    if (all(is.na(gi$year))) {
      return(stats::setNames(rep(as.numeric(gi$scale[1]), length(yrs)), yrs))
    }
    gi <- gi[!is.na(gi$year), , drop = FALSE]
    v <- rep(NA_real_, length(yrs))
    v[match(as.integer(gi$year), yrs)] <- as.numeric(gi$scale)
    v <- if (sum(!is.na(v)) == 1L) rep(v[!is.na(v)][1], length(v)) else
      .na_approx(v, x = yrs, rule = 2, na.rm = FALSE)
    stats::setNames(v, yrs)
  }
  kd <- paste(d$cluster, d$region, sep = "\r")
  out <- list()
  for (k in unique(kd)) {
    di <- d[kd == k, , drop = FALSE]
    f <- fac_for(di$cluster[1], di$region[1])
    # the table at each year: rows naming no year hold in all of them, rows
    # by year are interpolated per key of the remaining columns
    any_y <- di[is.na(di$year), , drop = FALSE]
    for (y in if (NROW(any_y)) yrs) {
      src <- any_y
      src$year <- as.integer(y)
      src[[value_col]] <- src[[value_col]] * f[[as.character(y)]]
      out[[length(out) + 1L]] <- src
    }
    own <- di[!is.na(di$year), , drop = FALSE]
    if (NROW(own)) {
      kc <- setdiff(names(own), c("year", value_col))
      ko <- if (length(kc)) do.call(paste, c(own[kc], sep = "\r")) else rep("", nrow(own))
      for (kk in unique(ko)) {
        oi <- own[ko == kk, , drop = FALSE]
        v <- if (nrow(oi) == 1L) rep(oi[[value_col]], length(yrs)) else
          stats::approx(oi$year, oi[[value_col]], xout = yrs, rule = 2,
                        ties = mean)$y
        src <- oi[rep(1L, length(yrs)), , drop = FALSE]
        src$year <- as.integer(yrs)
        src[[value_col]] <- v * as.numeric(f[as.character(yrs)])
        out[[length(out) + 1L]] <- src
      }
    }
  }
  res <- do.call(rbind, out)
  res <- res[, union(intersect(cols0, names(res)), "year"), drop = FALSE]
  rownames(res) <- NULL
  if (data.table::is.data.table(dat)) {
    force_cols_classes(data.table::as.data.table(res))
  } else {
    res
  }
}

# The `growth` and `growth_unit` arguments of earlier versions, read as
# `scale` and `scale_unit`.
.demand_legacy_args <- function(arg) {
  old <- intersect(c("growth", "growth_unit"), names(arg))
  old <- old[!vapply(arg[old], is.null, logical(1))]
  if (!length(old)) {
    arg$growth <- NULL; arg$growth_unit <- NULL
    return(arg)
  }
  warning("`", paste(old, collapse = "`, `"), "` is deprecated: use `scale` ",
          "and `scale_unit`.", call. = FALSE)
  if ("growth" %in% old) {
    g <- as.data.frame(arg$growth)
    names(g)[names(g) == "growth"] <- "scale"
    if (is.null(arg$scale) || !NROW(arg$scale)) arg$scale <- g
  }
  if ("growth_unit" %in% old && !length(arg$scale_unit)) {
    arg$scale_unit <- arg$growth_unit
  }
  arg$growth <- NULL; arg$growth_unit <- NULL
  arg
}

# A demand saved when the slot was `@growth`: the table moves to `@scale`, and
# `units$growth` to `units$scale`.
.upgrade_demand_scale <- function(x) {
  if (!methods::is(x, "demand")) return(x)
  old <- attr(x, "growth")
  if (is.data.frame(old)) {
    if (nrow(old) && methods::.hasSlot(x, "scale") && !NROW(x@scale)) {
      names(old)[names(old) == "growth"] <- "scale"
      x@scale <- old
    }
    attr(x, "growth") <- NULL
  }
  u <- x@units
  if (is.data.frame(u) && "growth" %in% names(u)) {
    if (!"scale" %in% names(u)) u$scale <- u$growth
    u$growth <- NULL
    x@units <- u
  }
  x
}

# The same for every demand of a model, before a build reads them.
.upgrade_model_demands <- function(mod) {
  for (i in seq_along(mod@data)) {
    rp <- mod@data[[i]]
    if (!methods::is(rp, "repository")) next
    for (j in seq_along(rp@data)) {
      o <- rp@data[[j]]
      if (methods::is(o, "demand") &&
          (!methods::.hasSlot(o, "scale") || !is.null(attr(o, "growth")) ||
           "growth" %in% names(o@units))) {
        if (!methods::.hasSlot(o, "scale")) {
          attr(o, "scale") <- methods::new("demand")@scale
        }
        mod@data[[i]]@data[[j]] <- .upgrade_demand_scale(o)
      }
    }
  }
  mod
}

#' Update data in a demand object
#'
#' @param object demand object
#'
#' @rdname newDemand
#' @order 2
#' @family demand update
#' @keywords demand update
#' @exportMethod update
setMethod("update", signature(object = "demand"), function(object, ...) {
  do.call(.data2slots, c(list("demand", object), .demand_legacy_args(list(...))))
})

