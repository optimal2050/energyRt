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
#' @slot growth `r get_slot_doc("demand", "growth")`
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
    growth = "data.frame",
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
      growth = character(),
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
    # A multiplier on `@demand`, by year and region -- the sibling of
    # `@cluster` on the YEAR axis, where that slot scales on the region axis.
    # The factor is interpolated onto EVERY milestone by the rule `pDemand`
    # itself carries, `back.inter.forth`: linear between the years declared
    # here, constant beyond them. So 1.1 at 2030 and 1.5 at 2050 gives 1.3 at
    # 2040 without 2040 being named, and a key the slot says nothing about
    # takes 1 -- no scaling. That default is structural, not a catalogue
    # `defVal`: the column owns no parameter.
    #
    # NO `timeslice` column, and a given one is an error rather than a
    # warning: the slot scales a level and does not re-shape a year. A profile
    # that changes with the year is a second `@demand` table, not a factor.
    #
    # The factor is R-SIDE ONLY. It is multiplied into `pDemand` before the
    # model is written, so no backend sees it, no template knows it and the
    # matrix is the same as if the product had been declared by hand.
    #
    # `@units` says which side carries the measure: `units$comm` with a
    # dimensionless factor is a growth path, `units$growth` over a
    # dimensionless `@demand` shape is a level path in the commodity's own
    # unit. Exactly one of the two, so that their product is the commodity.
    growth = data.frame(
      cluster = character(),
      region = character(),
      year = integer(),
      growth = numeric(),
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
#' @param growth_unit character, the measure of `@growth$growth`, stored in
#'   `@units$growth`. Give it when `@demand` holds a dimensionless shape and
#'   the factor carries the quantity; leave it empty when `@demand` is already
#'   in the commodity's unit and the factor is a plain multiplier.
#' @param units `r get_slot_doc("demand", "units")`
#' @param demand `r get_slot_doc("demand", "demand")`
#' @param growth `r get_slot_doc("demand", "growth")`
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
    growth_unit = character(),
    units = data.frame(),
    demand = data.frame(),
    growth = data.frame(),
    weather = data.frame(),
    cluster = data.frame(),
    geoframe = character(),
    region = character(),
    misc = list(),
    ...)
{
  .data2slots("demand", name,
    desc = desc,
    commodity = commodity,
    unit = unit,
    growth_unit = growth_unit,
    units = units,
    demand = demand,
    growth = growth,
    weather = weather,
    cluster = cluster,
    geoframe = geoframe,
    region = region,
    misc = misc,
    ...
  )
}

# Which side of the declaration carries the commodity's unit. Exactly one of
# them may: their product is what `pDemand` is written in, so a unit on both
# squares it and a unit on neither leaves the demand unmeasured. Reported and
# cross-checked, never converted, as every other unit in the package.
.check_demand_growth_units <- function(obj) {
  u <- as.data.frame(obj@units)
  pick <- function(cc) {
    if (!NROW(u) || !cc %in% names(u)) return(NA_character_)
    v <- as.character(u[[cc]][1])
    if (length(v) != 1 || is.na(v) || !nzchar(v)) NA_character_ else v
  }
  q <- pick("comm")
  f <- pick("growth")
  if (!is.na(q) && !is.na(f)) {
    stop("Demand '", obj@name, "': both `unit` (", q, ") and `growth_unit` (",
         f, ") claim a measure, so their product would be ", q, " times ", f,
         ".\n  Exactly one side carries it: the quantity in `@demand`, or the ",
         "factor in `@growth` over a dimensionless shape.", call. = FALSE)
  }
  # Claiming NEITHER is not an error. "Leave it empty to claim nothing" is the
  # documented stance for every unit in the package, and the factor multiplies
  # the same either way -- which side is the shape matters to a reader, not to
  # the arithmetic. An unmeasured demand is reported by the `units` check of
  # `verify_solution()`, which never fails, and that is the right place for it.
  invisible(TRUE)
}

# Apply `@growth` to the demand rows, before `pDemand` is written. This is the
# ONE place the factor acts -- it reaches no backend, so the written matrix is
# the same as if the product had been declared by hand.
#
# `dat` is the (dem, comm, region, year, timeslice, value) table built by
# `obj2modInp`. A year in both the slot and the data multiplies the declared
# row; a year only in the slot is emitted from the BASE SHAPE -- the rows with
# no year, else the earliest year declared; a year only in the data is left
# alone, so a factor is an addition to a declaration and never a deletion.
# Annual demand totals by year, as the LP reads them, for the reports.
#
# Two things a bare `sum(@demand$demand)` gets wrong. Timeslice values are
# RATES, so a year's total is `sum(value * weight)` -- equal to the bare sum
# only where every weight is 1, true on a full hourly calendar and wrong on
# every sample of one. And `@growth` is a level the declaration does not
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
  ann <- tryCatch(as.data.frame(.demand_apply_growth(
    obj, ann, regions = regs, years = years, value_col = "value")),
    error = function(e) ann)
  ann <- ann[!is.na(ann$year), , drop = FALSE]
  if (!NROW(ann)) return(NULL)
  tot <- tapply(ann$value, ann$year, sum, na.rm = TRUE)
  out <- data.frame(year = as.integer(names(tot)), total = as.numeric(tot),
                    stringsAsFactors = FALSE)
  out[order(out$year), , drop = FALSE]
}

# The years `@growth` declares. A demand may name one anchor year and leave the
# path to the factor, so a reader of the year axis needs the slot's years too.
.demand_growth_years <- function(obj) {
  if (!methods::.hasSlot(obj, "growth")) return(integer(0))
  g <- tryCatch(as.data.frame(obj@growth), error = function(e) NULL)
  if (!NROW(g) || !"year" %in% names(g)) return(integer(0))
  sort(unique(stats::na.omit(as.integer(g$year))))
}

.demand_apply_growth <- function(obj, dat, regions = NULL, years = NULL,
                                 value_col = "value") {
  # An object serialised before the slot existed has no `@growth` at all -- the
  # shipped datasets and any saved model predate it -- and that is simply a
  # demand with no factor, not an error.
  if (!methods::.hasSlot(obj, "growth")) return(dat)
  g <- as.data.frame(obj@growth)
  if (!NROW(g) || !"growth" %in% names(g)) return(dat)
  if ("timeslice" %in% names(g)) {
    stop("Demand '", obj@name, "': `@growth` carries a `timeslice` column. ",
         "The slot scales a level by year and region; it does not re-shape a ",
         "year.\n  A profile that changes with the year is a second `@demand` ",
         "table, not a factor.", call. = FALSE)
  }
  g <- g[!is.na(g$growth), , drop = FALSE]
  if (!NROW(g)) return(dat)
  .check_demand_growth_units(obj)
  d <- as.data.frame(dat)
  if (!NROW(d) || !value_col %in% names(d)) return(dat)
  # the caller's own columns, restored on the way out: `cluster` below is a
  # grouping aid, and `pDemand` refuses a table carrying a column it has no dim
  # for
  cols0 <- names(d)
  for (k in c("cluster", "region", "year")) if (!k %in% names(g)) g[[k]] <- NA
  if (!"cluster" %in% names(d)) d$cluster <- NA_character_

  # A factor that names regions cannot act on a region wildcard: scaling the
  # `NA` row would scale every region at once. Materialise the wildcard over
  # the object's own scope first -- the same expansion the region filter does.
  if (any(!is.na(g$region)) && any(is.na(d$region)) && length(regions)) {
    dat <- .expand_na_region(data.table::as.data.table(d), regions)
    d <- as.data.frame(dat)
    if (!"cluster" %in% names(d)) d$cluster <- NA_character_
  }

  # The years the factor is resolved on: the model's milestones, plus anything
  # either declaration names, so nothing a user wrote is dropped.
  yrs <- sort(unique(stats::na.omit(c(as.integer(years), as.integer(g$year),
                                      as.integer(d$year)))))
  if (!length(yrs)) return(dat)

  base_rows <- if (any(is.na(d$year))) {
    d[is.na(d$year), , drop = FALSE]
  } else {
    d[!is.na(d$year) & d$year == min(d$year, na.rm = TRUE), , drop = FALSE]
  }
  kof <- function(x) paste(x$cluster, x$region, sep = "\r")

  # NA in a key is a wildcard, as everywhere else in the class
  hit <- function(col, val) is.na(val) | is.na(col) | col == val

  # `back.inter.forth`, the rule `pDemand` itself carries: linear between the
  # declared years and constant beyond them (`rule = 2`). A key the slot says
  # nothing about takes 1 -- the factor's default is no scaling, and it is
  # structural rather than a catalogue `defVal`, the column owning no parameter.
  fac_for <- function(clu, reg) {
    gi <- g[hit(g$cluster, clu) & hit(g$region, reg), , drop = FALSE]
    if (!NROW(gi)) return(stats::setNames(rep(1, length(yrs)), yrs))
    if (all(is.na(gi$year))) {
      return(stats::setNames(rep(as.numeric(gi$growth[1]), length(yrs)), yrs))
    }
    gi <- gi[!is.na(gi$year), , drop = FALSE]
    v <- rep(NA_real_, length(yrs))
    v[match(as.integer(gi$year), yrs)] <- as.numeric(gi$growth)
    v <- if (sum(!is.na(v)) == 1L) rep(v[!is.na(v)][1], length(v)) else
      .na_approx(v, x = yrs, rule = 2, na.rm = FALSE)
    stats::setNames(v, yrs)
  }

  kd <- kof(d)
  kb <- kof(base_rows)
  out <- list()
  for (k in unique(kd)) {
    di <- d[kd == k, , drop = FALSE]
    f <- fac_for(di$cluster[1], di$region[1])
    bi <- base_rows[kb == k, , drop = FALSE]
    for (y in yrs) {
      src <- di[!is.na(di$year) & di$year == y, , drop = FALSE]
      if (!NROW(src)) src <- bi
      if (!NROW(src)) next
      src$year <- as.integer(y)
      src[[value_col]] <- src[[value_col]] * f[[as.character(y)]]
      out[[length(out) + 1L]] <- src
    }
  }
  if (!length(out)) return(dat)
  res <- do.call(rbind, out)
  res <- res[!duplicated(res[, intersect(c("dem", "comm", "cluster", "region",
                                           "year", "timeslice"), names(res)),
                            drop = FALSE], fromLast = TRUE), , drop = FALSE]
  res <- res[, intersect(cols0, names(res)), drop = FALSE]
  rownames(res) <- NULL
  # give back the shape that came in: the readers hand it the slot's own table
  if (data.table::is.data.table(dat)) {
    force_cols_classes(data.table::as.data.table(res))
  } else {
    res
  }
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
  .data2slots("demand", object, ...)
})

