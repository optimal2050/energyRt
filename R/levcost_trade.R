# =============================================================================
# levcost() for `trade` -- levelized cost of transmission (LCOT)
# =============================================================================
# A corridor moves a commodity between two regions and loses `teff` on the way.
# Its levelized cost is per unit ARRIVING, so it is comparable with a
# technology's LCOE and with LCOS.
#
# Two things about `trade` shape the arithmetic, and both are easy to get wrong:
#
# 1. Capacity is corridor-wide, costs are region-indexed. `vTradeNewCap` has no
#    region index while `eqTradeEac` / `eqTradeFixom` do
#    (`eqTradeEac` / `eqTradeFixom` in glpk/energyRt.mod), so BOTH endpoints pay
#    their own rate on the WHOLE capacity -- "a corridor whose two endpoints
#    each pay 100 therefore costs 200" (the `invcost` entry under `trade:` in
#    data-raw/classes-docs.yml). The numerator sums over
#    endpoints; picking one would halve the answer.
#
# 2. `@varom$varom` is a real cost and IS priced, on what is SENT. It becomes
#    `pTradeIrVarom`, which `eqExportIrCost` charges at `src`; `pTradeIrEff` is
#    applied only on arrival (`eqImportTot`), so the charge is on `sent`, not on
#    `delivered`. `@varom$markup` is NOT priced: it is a transfer the importer
#    pays and the exporter receives, so it cancels between `eqImportIrCost` and
#    `eqExportIrCost` and leaves the objective unchanged. (The dead parameter
#    `pTradeVarom`, declared in the old templates and read by no equation, was
#    never this slot -- see the `varom` entry in data-raw/classes-docs.yml.)
#
# On a unit-capacity basis:
#
#   sent      = cap2act * utilisation      (utilisation is `@trade$af.up`)
#   delivered = sent * teff
#   input     = price * sent + sum(aux price * aux input)
#   export    = sum(aux price * aux output)
#   LCOT      = (sum_endpoints(eac + fixom) + varom * sent + input - export)
#               / delivered
#
# `input` and `export` are there only when something in them has a price:
# without one the result is the cost of transport alone.
#
# Note `cap2act` on a trade is a SCALAR defaulting to 1, not the 8760 that a
# storage part carries -- with the default, capacity and annual activity are
# the same number and `utilisation` is the whole of the denominator.
# =============================================================================

#' The two regions a corridor's costs are charged in
#' @noRd
.lct_endpoints <- function(object) {
  r <- object@routes
  if (NROW(r) == 0) return(character(0))
  unique(c(as.character(r$src), as.character(r$dst)))
}

#' One direction of the corridor: the route being priced
#' @noRd
.lct_route <- function(object, route = NULL) {
  r <- object@routes
  if (NROW(r) == 0)
    stop("trade ", object@name, " declares no routes.", call. = FALSE)
  if (is.null(route))
    return(list(src = as.character(r$src)[1], dst = as.character(r$dst)[1]))
  if (length(route) != 2)
    stop("`route` must be c(src, dst).", call. = FALSE)
  hit <- as.character(r$src) == route[1] & as.character(r$dst) == route[2]
  if (!any(hit))
    stop("route ", route[1], " -> ", route[2],
         " is not among the trade's routes.", call. = FALSE)
  list(src = route[1], dst = route[2])
}

#' A src/dst-indexed series for one direction (`teff`, `af.up`)
#' @noRd
.lct_dir_series <- function(df, val, years, src, dst, default) {
  if (NROW(df) == 0 || !val %in% names(df)) return(rep(default, length(years)))
  d <- df[!is.na(df[[val]]), , drop = FALSE]
  if (NROW(d) == 0) return(rep(default, length(years)))
  if (all(c("src", "dst") %in% names(d))) {
    keep <- (is.na(d$src) | as.character(d$src) == src) &
            (is.na(d$dst) | as.character(d$dst) == dst)
    d <- d[keep, , drop = FALSE]
  }
  if (NROW(d) == 0) return(rep(default, length(years)))
  v <- unique(as.numeric(d[[val]]))
  if (length(v) > 1)
    .la_unsupported(val, " varies within the priced direction; ",
                    "levcost needs one value")
  rep(v, length(years))
}

#' The parts of the cost, `input` only when it is not zero
#' @noRd
.lct_result <- function(years, eac, fixom, varom, input, annual_out, ...) {
  cmp <- list(eac = eac, fixom = fixom, varom = varom)
  if (any(input != 0)) cmp$input <- input
  list(years = years, total = Reduce(`+`, cmp), annual_out = annual_out,
       components = cmp, ...)
}

#' Rows of a route-keyed table that belong to one route, or to every route
#' @noRd
.lct_on_route <- function(df, src, dst) {
  if (NROW(df) == 0 || !all(c("src", "dst") %in% names(df))) return(df)
  df[(is.na(df$src) | as.character(df$src) == src) &
       (is.na(df$dst) | as.character(df$dst) == dst), , drop = FALSE]
}

#' A region-keyed cost table with its region-free rows repeated for the ends
#' that are not on the priced route, which the model does not fill in itself
#' @noRd
.lct_fill_ends <- function(df, ends) {
  free <- df[is.na(df$region), , drop = FALSE]
  if (NROW(free) == 0) return(df)
  for (r in setdiff(ends, as.character(df$region))) {
    free$region <- r
    df <- rbind(df, free)
  }
  df
}

#' Yearly value of the auxiliary inputs (`ainp`) or outputs (`aout`) of one unit
#' of capacity
#'
#' The flow links are per unit SENT, at either end. `ncap2*` counts when the
#' capacity is built and `pho2*` when it reaches the end of its life, in the
#' region of the row. Nothing retires early here.
#' @noRd
.lct_aux_cost <- function(ctx, sent, built, ended, side = c("ainp", "aout")) {
  side  <- match.arg(side)
  years <- ctx$hor_years
  cost  <- rep(0, length(years))
  ae <- ctx$object@aeff
  comms <- if (side == "ainp") ctx$aux_inputs else ctx$aux_outputs
  if (!length(comms)) return(cost)
  col  <- function(k) paste0(k, "2", side)
  cols <- col(c("csrc", "cdst", "ncap", "pho"))
  for (a in comms) {
    d <- ae[!is.na(ae$acomm) & as.character(ae$acomm) == a, , drop = FALSE]
    set <- rowSums(!is.na(d[, intersect(cols, names(d)), drop = FALSE])) > 0
    if ("timeslice" %in% names(d) && any(!is.na(d$timeslice[set])))
      .la_unsupported("timeslice-keyed @aeff of '", a, "'")
    add <- function(q, r) {
      if (any(q != 0)) cost <<- cost + q * (ctx$aux_price(a, r) %||% 0)
    }
    add(sent * .lct_dir_series(d, col("csrc"), years, ctx$src, ctx$dst, 0),
        ctx$src)
    add(sent * .lct_dir_series(d, col("cdst"), years, ctx$src, ctx$dst, 0),
        ctx$dst)
    for (r in ctx$endpoints) {
      add(built * .la_series(d, col("ncap"), years, r, 0), r)
      add(ended * .la_series(d, col("pho"), years, r, 0), r)
    }
  }
  cost
}

#' What both engines leave out: the end of a life that ends with the horizon,
#' and the credit for the auxiliary outputs
#' @noRd
.lct_add_aux <- function(ctx, res) {
  end <- .levcost_end_after(ctx, ctx$endpoints[1])
  .levcost_add_costs(res, list(
    input  = .lct_aux_cost(ctx, 0, 0 * end, end),
    export = -.lct_aux_flows(ctx, "aout")))
}

#' Yearly value of all auxiliary inputs or outputs, the end of life included
#' @noRd
.lct_aux_flows <- function(ctx, side) {
  built <- .levcost_built(ctx$hor_years, ctx$object, ctx$endpoints[1])
  end   <- .levcost_end_after(ctx, ctx$endpoints[1])
  .lct_aux_cost(ctx, ctx$cap2act * ctx$utilisation, built,
                replace(built, 1L, 0) + end, side)
}

#' Closed-form levelized cost of a corridor
#' @noRd
.levcost_trade_analytic <- function(ctx) {
  object <- ctx$object
  years  <- ctx$hor_years
  ny     <- length(years)
  ends   <- ctx$endpoints

  life  <- .la_lifespan(object, ends[1])
  olife <- if (is.na(life$olife)) Inf else life$olife

  eac <- rep(0, ny); fixom <- rep(0, ny)
  for (rg in ends) {
    rate <- .la_series(object@invcost, "wacc", years, rg, default = NA_real_,
                       what = "wacc")
    if (all(is.na(rate))) rate <- rep(ctx$discount, ny)
    pb <- .la_series(object@invcost, "payback", years, rg, default = NA_real_,
                     what = "payback")
    span <- if (all(!is.na(pb)) && all(pb > 0)) pb[1] else olife
    inv <- .la_series(object@invcost, "invcost", years, rg, default = 0,
                      what = "invcost")
    ue  <- .la_series(object@invcost, "eac", years, rg, default = NA_real_,
                      what = "eac")
    # a unit keeps the annuity of the year it was built
    eac   <- eac + .levcost_at_build(
      ifelse(!is.na(ue), ue, inv * .crf(rate, rep(span, ny))),
      years, object, ends[1])
    fixom <- fixom + .la_series(object@fixom, "fixom", years, rg, default = 0,
                                what = "fixom")
  }

  # `@varom` is charged on what is SENT, not on what arrives: `eqExportIrCost`
  # multiplies `pTradeIrVarom` by `vTradeIr`, and `pTradeIrEff` is applied later,
  # on arrival (`eqImportTot`). `@markup` is deliberately not here -- it is a
  # transfer the importer pays and the exporter receives, so it nets to zero
  # over the corridor and is not part of a levelized COST.
  if (NROW(object@varom) > 0 && "timeslice" %in% names(object@varom) &&
      any(!is.na(object@varom$timeslice)))
    .la_unsupported("timeslice-keyed @varom: the closed form prices one rate ",
                    "per year")
  sent  <- ctx$cap2act * ctx$utilisation
  varom <- .lct_dir_series(object@varom, "varom", years, ctx$src, ctx$dst,
                           default = 0) * sent

  delivered <- rep(ctx$cap2act * ctx$utilisation * ctx$teff, ny)
  built <- .levcost_built(years, object, ends[1])

  .lct_result(years, eac, fixom, varom,
              input = ctx$price * sent +
                .lct_aux_cost(ctx, sent, built, replace(built, 1L, 0)),
              annual_out = delivered)
}

#' Build and solve the corridor mini-model
#'
#' A supply in the sending region, the demand in the receiving one, and the
#' corridor as the only link between them. Every end of the trade is a region of
#' the model, as each pays for the capacity. Auxiliary inputs are supplied at
#' their price at every end.
#'
#' The demand is what ONE unit of capacity delivers in a year, not one unit, so
#' the model builds `vTradeCap == 1` and its reported `vTradeEac` / `vTradeFixom`
#' ARE the per-capacity rates. A unit demand would size the corridor at
#' `1 / (cap2act * utilisation * teff)` -- for a `cap2act` of 8760 that is 2e-4,
#' which GLPK writes with about three significant digits, and dividing the costs
#' by it turned a 1e-6 write error into a 1e-3 error in the answer.
#' @noRd
.levcost_trade_solve <- function(ctx) {
  object <- ctx$object
  years  <- ctx$hor_years
  src <- ctx$src; dst <- ctx$dst
  cm  <- ctx$comm_moved

  # pin the priced direction and its utilisation, so the solver is answering
  # the same question the closed form is
  tr <- object@trade
  if (NROW(tr) > 0) {
    keep <- (is.na(tr$src) | as.character(tr$src) == src) &
            (is.na(tr$dst) | as.character(tr$dst) == dst)
    tr <- tr[keep, , drop = FALSE]
  }
  if (NROW(tr) == 0)
    tr <- object@trade[NA_integer_, , drop = FALSE]
  tr <- tr[1, , drop = FALSE]
  tr$src <- src; tr$dst <- dst
  tr$af.up <- ctx$utilisation
  tr$teff  <- ctx$teff
  for (cc in c("ava.up", "ava.lo", "ava.fx", "af.lo", "af.fx",
               "afs.up", "afs.lo", "afs.fx"))
    if (cc %in% names(tr)) tr[[cc]] <- NA_real_
  object@trade  <- tr
  object@routes <- data.frame(src = src, dst = dst, stringsAsFactors = FALSE)
  object@varom  <- .lct_on_route(object@varom, src, dst)
  object@aeff   <- .lct_on_route(.levcost_drop_reused(ctx), src, dst)
  off_route <- setdiff(ctx$endpoints, c(src, dst))
  object@invcost <- .lct_fill_ends(object@invcost, off_route)
  object@fixom   <- .lct_fill_ends(object@fixom, off_route)
  # the utilisation is given, so no weather series rates the route
  object@weather <- object@weather[0, , drop = FALSE]

  # the supply must exist in the SENDING region only: pinned by the @region
  # slot, not just by the row's region column. Left unpinned it broadcasts to
  # every model region, the demand is met locally, and the corridor -- the
  # thing being priced -- is never built at all (objective 0).
  sup <- newSupply(
    name = ".LCT_SUP", commodity = cm, region = src,
    supply = data.frame(region = src, year = years, ava.up = 1e6,
                        cost = ctx$price, stringsAsFactors = FALSE))
  unit_del <- ctx$cap2act * ctx$utilisation * ctx$teff
  dem <- newDemand(
    name = ".LCT_DEM", commodity = cm, region = dst,
    demand = data.frame(region = dst, year = years, demand = unit_del,
                        stringsAsFactors = FALSE))
  comms <- unique(c(cm, as.character(object@aux$acomm)))
  comms <- lapply(comms[!is.na(comms)], newCommodity, timeframe = "ANNUAL")
  aux_sup <- .levcost_aux_supplies(ctx, ctx$endpoints)
  repo <- do.call(newRepository, c(list(name = ".LCT_REPO"), comms, aux_sup,
                                   list(sup, dem, object)))
  mdl <- newModel(name = ".LCT", region = ctx$endpoints,
                  discount = ctx$discount,
                  horizon = ctx$horizon, data = repo)
  sc <- solve(mdl, name = ".LCT_RUN", solver = ctx$solver, transient = TRUE,
              path = .levcost_scratch_path(".LCT_RUN"), verbose = FALSE)
  if (!isTRUE(sc@status$optimal))
    stop("levcost(): the trade mini-model did not solve to optimality.",
         call. = FALSE)
  sc
}

#' Read the corridor mini-model back on the analytic engine's unit basis
#'
#' The mini-model sized itself to deliver one unit; the closed form works per
#' unit of CAPACITY. Dividing the solved costs by `vTradeCap` puts the two on
#' the same basis, so the comparison is of rates and not of sizes.
#' @noRd
.levcost_trade_extract <- function(sc, ctx) {
  years <- ctx$hor_years
  get <- function(v) tryCatch({
    d <- getData(sc, name = v, merge = TRUE, process = FALSE, drop.zeros = FALSE,
                 timeframe = "lowest", wyear = "mean")
    if (is.null(d) || nrow(d) == 0) return(NULL)
    as.data.frame(d)
  }, error = function(e) NULL)
  by_year <- function(d) {
    if (is.null(d) || !"year" %in% names(d))
      return(setNames(rep(0, length(years)), years))
    a <- tapply(d$value, as.integer(d$year), sum, na.rm = TRUE)
    v <- as.numeric(a[as.character(years)]); v[is.na(v)] <- 0
    setNames(v, years)
  }
  # the mini-model was sized so that vTradeCap == 1; costs are already rates
  cap <- by_year(get("vTradeCap"))
  if (any(abs(cap - 1) > 1e-3))
    warning("levcost(): the corridor mini-model built ",
            paste(signif(unname(cap), 4), collapse = ", "),
            " units of capacity where 1 was expected; the LCOT is scaled by ",
            "it, but something else is binding.", call. = FALSE)
  norm <- ifelse(cap > 0, 1 / cap, NA_real_)
  eac   <- unname(by_year(get("vTradeEac"))   * norm)
  fixom <- unname(by_year(get("vTradeFixom")) * norm)
  # `vExportIrCost` carries `(pTradeIrVarom - pTradeIrMarkup)` at `src` and
  # `vImportIrCost` carries `pTradeIrMarkup` at `dst`, so their SUM is
  # `pTradeIrVarom` alone: the markup cancels and only the real resource cost
  # survives -- the same quantity the closed form charges on `sent`. Reading
  # only the capacity costs used to drop this term, so a corridor with a
  # `@varom` priced below what the mini-model actually paid.
  varom <- unname((by_year(get("vExportIrCost")) +
                   by_year(get("vImportIrCost"))) * norm)
  input <- unname(by_year(get("vSupCost")) * norm)

  .lct_result(years, eac, fixom, varom, input,
              annual_out = rep(ctx$cap2act * ctx$utilisation * ctx$teff,
                               length(years)), scen = sc)
}

# =============================================================================
# Driver
# =============================================================================

#' Levelized cost of transmission
#'
#' Called through [levcost()] on a `trade` object. The metric is cost per unit
#' ARRIVING in the receiving region, summed over both endpoints' capital and
#' fixed charges -- see the header of this file for why both endpoints pay.
#'
#' `@varom$varom` is priced, on the quantity SENT -- it becomes `pTradeIrVarom`,
#' which `eqExportIrCost` charges at `src`. `@varom$markup` is not priced: it is
#' a transfer the importer pays and the exporter receives, so it cancels
#' system-wide and leaves the objective unchanged.
#'
#' @param object A `trade` object.
#' @param comm Label for the priced commodity. Defaults to `@commodity`.
#' @param route The direction to price, as `c(src, dst)`. Defaults to the first
#'   row of `@routes`. Capacity is shared by both directions, so the full
#'   corridor capex is charged to the direction being priced.
#' @param utilisation Fraction of the corridor's capacity actually used, over
#'   the year. Defaults to `@trade$af.up` for the priced direction, then `1`.
#' @param price Price of the commodity in the sending region, per unit sent: one
#'   number, or one per year of the horizon. It is counted in the component
#'   `input`. Defaults to `0`, which leaves the pure wheeling cost -- the
#'   conventional reading of a transmission tariff, and deliberately unlike
#'   [levcost_storage_()], where the charging price is taken from the container
#'   because round-trip loss is intrinsic to what a store costs. Set it (or
#'   `fuel_costs`) to get the delivered cost instead.
#' @param repo Commodity, supply, tax and subsidy objects. A supply of an
#'   auxiliary commodity gives its price. The commodity moved is not priced from
#'   here: pass `price` or `fuel_costs` to charge for it.
#' @param fuel_costs Named prices of the commodity moved and of the auxiliary
#'   inputs (`@aeff`, `*2ainp`), which add to the component `input`. An
#'   auxiliary output (`*2aout`) named here earns its price, the component
#'   `export` (negative).
#' @param discount,base_year,horizon,solver,method,levies,emis_costs,verbose As in
#'   [levcost()] for a technology.
#' @param ... Ignored, for signature compatibility with the technology method.
#' @return A `levcost` object -- the same shape the technology method returns.
#' @keywords internal
levcost_trade_ <- function(
    object,
    comm        = NULL,
    route       = NULL,
    utilisation = NULL,
    price       = 0,
    repo        = NULL,
    fuel_costs  = NULL,
    discount    = 0.05,
    base_year   = NULL,
    horizon     = NULL,
    solver      = solver_options$glpk,
    method      = c("auto", "analytic", "solve"),
    levies      = TRUE,
    emis_costs  = NULL,
    verbose     = isVerbose(),
    ...
) {
  method <- match.arg(method)
  if (!inherits(object, "trade"))
    stop("`object` must be an energyRt 'trade' object.", call. = FALSE)
  .check_trade_cap_region(object)

  name <- if (nzchar(object@name)) object@name else "TRADE"
  cm   <- as.character(object@commodity)[1]
  if (is.na(cm) || !nzchar(cm))
    stop("trade ", name, " declares no commodity.", call. = FALSE)
  if (!is.null(comm) && !cm %in% comm)
    stop("trade '", name, "' moves ", cm, ", not ", paste(comm, collapse = " or "),
         ".", call. = FALSE)
  comm <- cm

  # `@varom$varom` is priced (see the file header). `@varom$markup` is a
  # transfer, so it is outside a levelized cost by construction rather than by
  # omission -- say so once instead of warning about a cost that IS charged.
  vo <- object@varom
  if (verbose && NROW(vo) > 0 && "markup" %in% names(vo) &&
      any(!is.na(vo$markup)))
    .emit("levcost(): trade ", name, " sets @varom$markup; a markup is a ",
            "transfer between the two regions and cancels system-wide, so it ",
            "is not part of the levelized cost. @varom$varom is priced.")

  rt   <- .lct_route(object, route)
  ends <- .lct_endpoints(object)

  if (is.null(horizon))
    horizon <- .levcost_auto_horizon(object, base_year = base_year,
                                     verbose = verbose)
  hor_years <- as.integer(horizon@period)
  if (is.null(base_year)) base_year <- min(hor_years)

  # ── vintage / cluster variants ────────────────────────────────────────────
  # A trade cluster is a LOSS TRANCHE (see R/variants.R:35), so a fan-out here
  # prices each tranche separately -- which is the whole point of declaring
  # them. `.levcost_devintage()` blanks only `vintage`/`cluster`, never the
  # `src`/`dst` of `@routes`. The route is passed on explicitly because a cell
  # must be priced in the same direction as its parent, and the horizon is
  # resolved from the BASE object above so every cell is discounted on the same
  # span and base year -- otherwise the fan-out compares vintages priced on
  # different horizons, which is not a comparison at all.
  lev <- if (isTRUE(levies)) .levcost_repo_levies(repo) else list()
  if (verbose) for (x in .levcost_repo_costs(repo))
    .say("levcost(): the user cost '", x@name, "' on ", x@variable,
         " is not counted for trade '", name, "'.")
  repo_comms <- .levcost_comm_objects(repo)
  .levcost_emis_known(emis_costs, list(object), repo_comms, name)
  repo <- .levcost_repo_rest(repo)
  vfan <- .tech_variants(object)
  if (!is.null(vfan)) {
    if (verbose)
      .emit("levcost(): '", name, "' has ", length(vfan$objects),
              " vintage/cluster cells; pricing each.")
    cells <- lapply(lapply(vfan$objects, .levcost_devintage, region = ends[1]),
                    .levcost_unwindow)
    names(cells) <- vapply(cells, function(o) o@name, character(1))
    per <- lapply(cells, function(o)
      levcost_trade_(o, comm = comm, route = c(rt$src, rt$dst),
                     utilisation = utilisation, price = price,
                     repo = c(repo, .levcost_levies_named(lev, o, vfan$prov,
                                                          "trade")),
                     fuel_costs = fuel_costs, emis_costs = emis_costs,
                     discount = discount, base_year = base_year, horizon = horizon,
                     solver = solver, method = method, verbose = FALSE))
    return(.levcost_variants_object(per, vfan$prov, name))
  }

  object <- .levcost_strip_capacity(object, verbose = verbose,
                                    what = "LCOT mini-model")


  teff <- .lct_dir_series(object@trade, "teff", hor_years, rt$src, rt$dst,
                          default = 1)[1]
  if (!is.finite(teff) || teff <= 0 || teff > 1)
    stop("`teff` for ", rt$src, " -> ", rt$dst, " must be in (0, 1].",
         call. = FALSE)

  if (is.null(utilisation))
    utilisation <- .lct_dir_series(object@trade, "af.up", hor_years,
                                   rt$src, rt$dst, default = 1)[1]
  if (!is.finite(utilisation) || utilisation <= 0 || utilisation > 1)
    stop("`utilisation` must be in (0, 1].", call. = FALSE)

  cap2act <- if (length(object@cap2act) && is.finite(object@cap2act[1]))
    object@cap2act[1] else 1

  if (is.null(price) || !length(price)) price <- 0
  if (!is.null(fuel_costs) && cm %in% names(fuel_costs) && identical(price, 0))
    price <- as.numeric(fuel_costs[[cm]])
  price <- as.numeric(price)
  if (length(price) == 1L) price <- rep(price, length(hor_years))
  if (length(price) != length(hor_years) || any(!is.finite(price)))
    stop("`price` must be one number, or one per year of the horizon (",
         length(hor_years), ").", call. = FALSE)

  aux_inputs <- .levcost_aux_comms(object)
  aux_price <- .levcost_aux_pricer(aux_inputs, hor_years, fuel_costs, repo,
                                   what = paste("trade", name),
                                   verbose = verbose)

  ctx <- list(object = object, hor_years = hor_years, discount = discount,
              endpoints = ends, src = rt$src, dst = rt$dst, comm_moved = cm,
              teff = teff, utilisation = utilisation, cap2act = cap2act,
              price = price, aux_inputs = aux_inputs, aux_price = aux_price,
              aux_outputs = .levcost_aux_credited(object, fuel_costs),
              horizon = horizon, solver = solver)

  run_solve <- function() .levcost_trade_extract(.levcost_trade_solve(ctx), ctx)
  res <- switch(
    method,
    analytic = .levcost_trade_analytic(ctx),
    solve    = run_solve(),
    auto     = tryCatch(.levcost_trade_analytic(ctx),
                        levcost_analytic_unsupported = function(e) {
                          if (verbose)
                            .emit("levcost(): ", conditionMessage(e),
                                    " -- falling back to the solver.")
                          run_solve()
                        }))

  res <- .lct_add_aux(ctx, res)

  # taxes and subsidies by end of the corridor: the capacity pays in both, the
  # flow as consumption where it leaves and as production where it arrives
  if (length(lev)) {
    built <- .levcost_built(hor_years, object, ends[1])
    flow <- function(v) data.frame(comm = cm, year = hor_years, value = v)
    for (r in ends)
      res <- .levcost_add_costs(res, .levcost_levy_cost(
        .levcost_levies(lev, list(object), NULL, r, cm, list(),
                        class = "trade")$levies,
        list(targeted = FALSE,
             inp = if (r == rt$src) flow(cap2act * utilisation),
             out = if (r == rt$dst) flow(cap2act * utilisation * teff),
             cap = rep(1, length(hor_years)), ncap = built), hor_years))
  }

  if (length(emis_costs))
    res <- .levcost_add_costs(res, list(emission = .levcost_aux_emission(
      ctx, emis_costs, repo_comms, function(ctx, side) .lct_aux_flows(ctx, side))))

  # The denominator's unit: the commodity's in `repo`, else the activity unit
  # the trade declares in `@units`, and NA when neither says. Without it a PJ-priced
  # fuel corridor sat in one table beside GWh-priced ones with nothing to tell
  # them apart.
  # `repo` arrives as a plain LIST of the container's commodity and supply
  # objects, the way the storage engine reads it, not as a repository.
  tr_unit <- NA_character_
  if (!is.null(repo)) {
    cs <- if (is.list(repo) && !isS4(repo)) repo else
      tryCatch(getObjects(repo, "commodity"), error = function(e) list())
    for (co in cs) {
      if (!inherits(co, "commodity")) next
      if (!identical(as.character(co@name)[1], cm)) next
      u <- tryCatch(as.character(co@units$comm)[1], error = function(e) NA_character_)
      if (length(u) == 1L && !is.na(u) && nzchar(u)) tr_unit <- u
      break
    }
  }
  own_unit <- function(col) {
    u <- tryCatch(object@units[[col]], error = function(e) NULL)
    if (length(u) && !is.na(u[1]) && nzchar(as.character(u[1])))
      as.character(u[1]) else NA_character_
  }
  if (is.na(tr_unit)) tr_unit <- own_unit("activity")
  .levcost_assemble(res, name = name, comm = comm,
                    region = paste(rt$src, rt$dst, sep = "->"),
                    discount = discount, base_year = base_year,
                    units = data.frame(comm = comm, unit = tr_unit,
                                       costs = own_unit("currency"),
                                       activity = tr_unit,
                                       stringsAsFactors = FALSE),
                    scen = res$scen)
}
