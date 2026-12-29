# Class trade ####
#' An S4 class to represent inter-regional trade
#'
#' @name class-trade
#'
#' @inherit newTrade details
#'
#' @md
#' @slot name `r get_slot_doc("trade", "name")`
#' @slot desc `r get_slot_doc("trade", "desc")`
#' @slot units `r get_slot_doc("trade", "units")`
#' @slot commodity `r get_slot_doc("trade", "commodity")`
#' @slot geoframe `r get_slot_doc("trade", "geoframe")`
#' @slot routes `r get_slot_doc("trade", "routes")`
#' @slot trade `r get_slot_doc("trade", "trade")`
#' @slot aux `r get_slot_doc("trade", "aux")`
#' @slot aeff `r get_slot_doc("trade", "aeff")`
#' @slot weather `r get_slot_doc("trade", "weather")`
#' @slot invcost `r get_slot_doc("trade", "invcost")`
#' @slot fixom `r get_slot_doc("trade", "fixom")`
#' @slot varom `r get_slot_doc("trade", "varom")`
#' @slot capacity `r get_slot_doc("trade", "capacity")`
#' @slot vintage `r get_slot_doc("trade", "vintage")`
#' @slot cluster `r get_slot_doc("trade", "cluster")`
#' @slot cap2act `r get_slot_doc("trade", "cap2act")`
#' @slot optimizeRetirement `r get_slot_doc("trade", "optimizeRetirement")`
#' @slot defVal `r get_slot_doc("trade", "defVal")`
#' @slot interpolation `r get_slot_doc("trade", "interpolation")`
#' @slot misc `r get_slot_doc("trade", "misc")`
#'
#' @include class-storage.R
#'
#' @export
#'
setClass("trade",
  representation(
    # General information
    name = "character", # Short name
    desc = "character", # Details
    units = "data.frame",
    commodity = "character", # Vector if NULL that
    geoframe = "character",
    routes = "data.frame",
    # Performance parameters
    trade = "data.frame",
    aux = "data.frame", #
    aeff = "data.frame", #  Commodity efficiency
    weather = "data.frame", # weather factors of the route ratings
    invcost = "data.frame",
    fixom = "data.frame",
    varom = "data.frame", # -> pTradeIrVarom / pTradeIrMarkup
    cluster = "data.frame", # parallel sub-lines (loss tranches)
    vintage = "data.frame",
    capacity = "data.frame",
    cap2act = "numeric", #
    optimizeRetirement = "logical",
    defVal = "data.frame",
    interpolation = "data.frame",
    misc = "list"
  ),
  # Default values and structure of slots
  prototype(
    # General information
    name = "", # name in sets
    desc = "",
    units = data.frame(
      comm = character(),
      capacity = character(),
      activity = character(),
      currency = character(),
      stringsAsFactors = FALSE
    ),
    # `character()`, not NULL: the slot is typed "character", so a NULL
    # prototype made a default trade fail `validObject()`.
    commodity = character(), #
    geoframe = character(),
    routes = data.frame(
      src = character(),
      dst = character(),
      stringsAsFactors = FALSE
    ),
    trade = data.frame(
      vintage = character(),
      cluster = character(),
      src = character(),
      dst = character(),
      year = integer(),
      timeslice = character(),
      ava.up = numeric(),
      ava.fx = numeric(),
      ava.lo = numeric(),
      # Relative flow bounds -- a fraction of the object's own capacity, as
      # technology@af is. `ava.*` above is absolute, and cannot rate a line of a
      # multi-route object because the right number depends on the capacity the
      # solver is choosing.
      af.up = numeric(),
      af.fx = numeric(),
      af.lo = numeric(),
      # the same fractions summed over a parent timeslice (cf. technology@afs)
      afs.lo = numeric(),
      afs.up = numeric(),
      afs.fx = numeric(),
      teff = numeric(),
      # Electrical characteristics of the line. Inert unless the model is
      # interpolated with `kvl = TRUE`; a finite `reactance` is what marks a
      # route as a passive AC branch (see newACLine / newDCLink).
      reactance = numeric(),
      resistance = numeric(),
      stringsAsFactors = FALSE
    ),
    fixom = data.frame(
      vintage = character(),
      cluster = character(),
      region = character(),
      year = integer(),
      fixom = numeric(),
      stringsAsFactors = FALSE
    ),
    varom = data.frame(
      vintage = character(),
      cluster = character(),
      src = character(),
      dst = character(),
      year = integer(),
      timeslice = character(),
      varom = numeric(),
      markup = numeric(),
      stringsAsFactors = FALSE
    ),
    # `wacc` overrides the model-wide rate when annuitising this corridor;
    # `payback` shortens the cost-recovery period below `@vintage$olife`; `eac`
    # supplies the annuity directly, bypassing both.
    invcost = data.frame(
      vintage = character(),
      cluster = character(),
      region = character(),
      year = integer(),
      invcost = numeric(),
      wacc = numeric(),
      payback = numeric(),
      eac = numeric(),
      retcost = numeric(),
      stringsAsFactors = FALSE
    ),
    # Cluster declaration. A cluster is a parallel sub-line of the same corridor
    # -- in practice a LOSS TRANCHE: one segment of a piecewise-linear
    # approximation of the quadratic loss curve, with its own share of the
    # capacity and its own `teff`. Real losses go as `r * f^2`, so the loss
    # FRACTION rises with loading, which a single `teff` cannot express.
    #
    # `share` is the fraction of the line's capacity the tranche occupies; the
    # shares must sum to 1, because the derived efficiencies are only calibrated
    # when they do. `order` fixes the fill order (1 = lowest-loss); without it
    # labels sort alphabetically and "T10" would precede "T2".
    #
    # There is deliberately NO `region` column. A trade object has no `@region`
    # slot -- its scope comes from the route endpoints -- so a region here could
    # restrict nothing, and its absence rejects the mistake at construction
    # rather than deep inside variant expansion. Same technique, and the same
    # reasoning, as the missing `region` on `@capacity`.
    #
    # Optional: when empty, cluster labels are harvested from the `cluster`
    # column of the variant slots. When populated it is AUTHORITATIVE.
    # See `lossTranches()`, which builds this table and the matching `teff`.
    cluster = data.frame(
      cluster = character(),
      desc = character(),
      cap.share.fx = numeric(),
      act.share.lo = numeric(),
      act.share.up = numeric(),
      act.share.fx = numeric(),
      order = integer(),
      stringsAsFactors = FALSE
    ),
    # Lifespan / vintage table, replacing the former `start`/`end`/`olife` slots
    # One row per vintage; `start`/`end` = user-defined window
    # (NA side = unbounded).
    # No `region` column, unlike technology and storage: a trade's lifespan
    # belongs to the route, not to a region. `pTradeOlife` is declared
    # `{trade}` and `mTradeSpan`/`mTradeNew` are (trade, year) in every solver
    # template, so `start`/`end`/`olife` have nowhere to carry a region.
    # `cluster` selects a tranche declared in `@cluster` (above).
    vintage = data.frame(
      vintage = character(),
      cluster = character(),
      start = integer(),
      end = integer(),
      olife = numeric(),  # `Inf`: never retires
      stringsAsFactors = FALSE
    ),
    capacity = data.frame(
      vintage = character(),
      cluster = character(),
      # region = character(),
      year = integer(),
      stock = numeric(),
      cap.lo = numeric(),
      cap.up = numeric(),
      cap.fx = numeric(),
      ncap.lo = numeric(),
      ncap.up = numeric(),
      ncap.fx = numeric(),
      ret.lo = numeric(),
      ret.up = numeric(),
      ret.fx = numeric(),
      stringsAsFactors = FALSE
    ),
    aux = data.frame(
      acomm = character(),
      unit = character(),
      stringsAsFactors = FALSE
    ),
    # Auxiliary commodity parameters
    aeff = data.frame(
      vintage = character(),
      cluster = character(),
      acomm = character(),
      src = character(),
      dst = character(),
      region = character(),
      year = integer(),
      timeslice = character(),
      csrc2aout = numeric(),
      csrc2ainp = numeric(),
      cdst2aout = numeric(),
      cdst2ainp = numeric(),
      ncap2ainp = numeric(),
      ncap2aout = numeric(),
      pho2ainp = numeric(),
      pho2aout = numeric(),
      ret2ainp = numeric(),
      ret2aout = numeric(),
      stringsAsFactors = FALSE
    ),
    # Weather factors of a route's rating: `waf.*` multiplies `@trade$af.*`,
    # `wafs.*` multiplies `@trade$afs.*`. The series is read at the route's
    # `src` region (or the nearest ancestor the weather serves).
    weather = data.frame(
      vintage = character(),
      cluster = character(),
      weather = character(),
      unit = character(),
      src = character(),
      dst = character(),
      waf.lo = numeric(),
      waf.up = numeric(),
      waf.fx = numeric(),
      wafs.lo = numeric(),
      wafs.up = numeric(),
      wafs.fx = numeric(),
      wteff = numeric(),
      stringsAsFactors = FALSE
    ),
    cap2act = 1, #
    optimizeRetirement = FALSE,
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

setMethod("initialize", "trade", function(.Object, ...) {
  .refuse_initialize_dots("trade", "newTrade", ...)
  .Object
})


#' Create new trade object
#'
#' @description Constructor for trade object.
#'
#' @details Trade objects are used to represent inter-regional exchange in the model.
#' Without trade, every region is isolated and can only use its own resources.
#' The class defines trade routes, efficiency, costs,
#' and other parameters related to the process. Number of routes per trade object is not
#' limited. One trade object can have a part or entire trade network of the model.
#' However, it has a distinct name and all the routs will be optimized together.
#' Create separate trade objects to optimize different parts of the trade network
#' (aka transmission lines).
#'
#' @md
#' @param name `r get_slot_doc("trade", "name")`
#' @param desc `r get_slot_doc("trade", "desc")`
#' @param units `r get_slot_doc("trade", "units")`
#' @param commodity `r get_slot_doc("trade", "commodity")`
#' @param geoframe `r get_slot_doc("trade", "geoframe")`
#' @param routes `r get_slot_doc("trade", "routes")`
#' @param trade `r get_slot_doc("trade", "trade")`
#' @param fixom `r get_slot_doc("trade", "fixom")`
#' @param varom `r get_slot_doc("trade", "varom")`
#' @param invcost `r get_slot_doc("trade", "invcost")`
#' @param vintage `r get_slot_doc("trade", "vintage")`
#' @param cluster `r get_slot_doc("trade", "cluster")`
#' @param olife deprecated, use the `olife` column of `vintage`.
#' @param start deprecated, use the `start` column of `vintage`.
#' @param end deprecated, use the `end` column of `vintage`.
#' @param capacity `r get_slot_doc("trade", "capacity")`
#' @param aux `r get_slot_doc("trade", "aux")`
#' @param aeff `r get_slot_doc("trade", "aeff")`
#' @param weather `r get_slot_doc("trade", "weather")`
#' @param cap2act `r get_slot_doc("trade", "cap2act")`
#' @param optimizeRetirement `r get_slot_doc("trade", "optimizeRetirement")`
#' @param misc `r get_slot_doc("trade", "misc")`
#'
#' @param ... further named slots of the class, set on the new object.
#' @return trade object with given specifications.
#' @export
#' @rdname newTrade
#' @family trade process constructor
#' @examples
#' PIPELINE1 <- newTrade(
#'   name = "PIPELINE1",
#'   desc = "Some transport pipeline",
#'   commodity = "OIL",
#'   units = list(capacity = "Mt/year", activity = "Mt", currency = "MUSD"),
#'   routes = data.frame(
#'     src = c("R1", "R2"),
#'     dst = c("R2", "R3")
#'   ),
#'   trade = data.frame(
#'     src = c("R1", "R2"),
#'     dst = c("R2", "R3"),
#'     teff = c(0.99, 0.98)
#'   ),
#'   olife = list(olife = 60)
#' )
#' draw(PIPELINE1)
#'
#' PIPELINE2 <- newTrade(
#'   name = "PIPELINE2",
#'   desc = "Some transport pipeline",
#'   commodity = "OIL",
#'   units = list(capacity = "Mt/year", activity = "Mt", currency = "MUSD"),
#'   routes = data.frame(
#'     src = c("R1", "R1", "R2", "R3"),
#'     dst = c("R2", "R3", "R3", "R2")
#'   ),
#'   trade = data.frame(
#'     src = c("R1", "R1", "R2", "R3"),
#'     dst = c("R2", "R3", "R3", "R2"),
#'     teff = c(0.912, 0.913, 0.923, 0.932)
#'   ),
#'   aux = data.frame(
#'     acomm = c("ELC", "CH4"),
#'     unit = c("MWh", "kt")
#'   ),
#'   aeff = data.frame(
#'     acomm = c("ELC", "CH4", "ELC", "CH4"),
#'     src = c("R1", "R1", "R2", "R3"),
#'     dst = c("R2", "R2", "R3", "R2"),
#'     csrc2ainp = c(.5, NA, .3, NA),
#'     cdst2ainp = c(.4, NA, .6, NA),
#'     csrc2aout = c(NA, .1, NA, .2)
#'   ),
#'   olife = list(olife = 60)
#' )
#' draw(PIPELINE2) # the first route
#' draw(PIPELINE2, route = c("R3", "R2"))
#' draw(PIPELINE2, node = "R2") # every route arriving at and leaving R2
newTrade <- function(
    name = "",
    desc = "",
    commodity = character(),
    geoframe = character(),
    routes = data.frame(),
    trade = data.frame(),
    fixom = data.frame(),
    varom = data.frame(),
    cluster = data.frame(),
    invcost = data.frame(),
    olife = data.frame(),
    # `-Inf` / `Inf` mean "no restriction"; `.tech_lifespan_args()` treats an
    # all-infinite bound as absent, so these produce no `vintage` row.
    start = data.frame(start = -Inf, stringsAsFactors = FALSE),
    end = data.frame(end = Inf, stringsAsFactors = FALSE),
    vintage = data.frame(),
    capacity = data.frame(),
    aux = data.frame(),
    aeff = data.frame(),
    weather = data.frame(),
    cap2act = 1,
    optimizeRetirement = FALSE,
    units = data.frame(),
    misc = list(),
    ...
) {
  args <- list(
    desc = desc,
    units = units,
    commodity = commodity,
    geoframe = geoframe,
    routes = routes,
    trade = trade,
    fixom = fixom,
    varom = varom,
    cluster = cluster,
    invcost = invcost,
    vintage = vintage,
    olife = olife,
    start = start,
    end = end,
    capacity = capacity,
    aux = aux,
    aeff = aeff,
    weather = weather,
    cap2act = cap2act,
    optimizeRetirement = optimizeRetirement,
    misc = misc,
    ...
  )
  args <- .trade_removed_args(args)
  args <- .trade_vintage_region(args)
  args <- .tech_lifespan_args(args, "trade")
  do.call(.data2slots, c(list("trade", name), args))
}




# Capacity links with no region ###############################################

# The capacity of a trade has no region, so a row of `@aeff` with a capacity
# link names the one that takes or releases the auxiliary commodity. Returns the
# columns set on rows that name none.
.trade_cap_no_region <- function(object) {
  ae <- object@aeff
  if (NROW(ae) == 0) return(character())
  cols <- grep("^(ncap|pho|ret)2a(inp|out)$", names(ae), value = TRUE)
  open <- if ("region" %in% names(ae)) {
    is.na(ae$region) | !nzchar(as.character(ae$region))
  } else {
    rep(TRUE, nrow(ae))
  }
  cols[vapply(cols, function(k) any(!is.na(ae[[k]][open])), logical(1))]
}

# Error when a trade is built or updated.
.check_trade_cap_region <- function(object) {
  bad <- .trade_cap_no_region(object)
  if (length(bad)) {
    stop("trade '", object@name, "': ", paste0("`aeff$", bad, "`", collapse = ", "),
         " needs a `region`: the capacity of a trade has none, so name the ",
         "region that takes or releases the auxiliary commodity, one row per ",
         "region.", call. = FALSE)
  }
  invisible(object)
}

# The same at interpolation, for objects changed through their slots.
.assert_trade_cap_region <- function(scen) {
  apply_to_scenario_data(
    scen = scen, classes = "trade", as_list = TRUE,
    func = function(x) {
      .check_trade_cap_region(x)
      NULL
    })
  invisible(NULL)
}

## Methods ####################################################################
#' Update trade object
#' @rdname update
#'
#' @family trade update
#' @keywords trade update
#' @export
setMethod("update", signature(object = "trade"), function(object, ...) {
  args <- .trade_removed_args(list(...))
  args <- .trade_vintage_region(args)
  args <- .tech_lifespan_args(args, "trade")
  do.call(.data2slots, c(list("trade", object), args))
})


# ---------------------------------------------------------------------------
# (was R/trade_losses.R, merged 2026-09-20)
# ---------------------------------------------------------------------------

# =========================================================================== #
# Piecewise-linear transmission losses, by capacity tranches.
#
# A `trade` object loses a FIXED fraction of what it carries: `teff` is the share
# of the flow leaving `src` that arrives at `dst`. Real transmission losses are
# QUADRATIC in flow,
#
#     loss(f) = r * f^2
#
# so the loss FRACTION is `r*f`, rising linearly with loading. Under a single
# `teff` a half-loaded and a fully-loaded line lose the same proportion, where
# physically the fraction should double.
#
# The fix here splits the line's capacity into TRANCHES: parallel sub-lines, each
# with its own share of the capacity and its own `teff`, the loss rate rising
# from tranche to tranche. The loss curve becomes piecewise-linear and CONVEX,
# and that convexity is what makes it work without integer variables -- a lossier
# tranche delivers strictly less per unit sent, so cost minimisation fills the
# cheap one first of its own accord.
#
# With shares `w_1..w_T` summing to 1 and cumulative boundaries
# `alpha_0 = 0`, `alpha_t = w_1 + ... + w_t`:
#
#     lambda_t = loss_full * (alpha_{t-1} + alpha_t)     # tranche t loss fraction
#     teff_t   = 1 - lambda_t
#
# `lambda_t` is the secant slope of `r*f^2` across the tranche, so the fit is
# EXACT at every breakpoint and `sum_t w_t * lambda_t == loss_full` identically.
#
# WHY SHARES AND NOT MEGAWATTS. `loss_full = r * F` -- the loss fraction at rated
# load -- is invariant under parallel-circuit expansion: a second circuit halves
# `r` and doubles `F`. So relative tranches carry over to an expanded line with
# no recomputation, which is what lets losses work when capacity is a decision
# variable. A formulation with absolute breakpoints cannot do this: it needs a
# finite capacity bound to place them.
#
# WHAT THIS DOES NOT COVER. Convexity is an assumption about the rest of the
# model, not a theorem. The merit order holds because `teff` falls across
# tranches while every other per-unit coefficient is equal. Give the tranches
# different `varom`, or force flow onto one with a binding `af.lo` / `ava.fx`,
# and the ordering can invert. It is also only STRICT while the delivered
# commodity has value: if supply at `src` is free, `varom` is zero and capacity
# is costless, the split between tranches is a tie -- degenerate rather than
# wrong, but the reported split is then arbitrary.
# =========================================================================== #

#' Loss tranches for a transmission line
#'
#' @description
#' Derive a piecewise-linear approximation of a line's quadratic losses, as a set
#' of parallel capacity tranches with rising loss rates.
#'
#' @details
#' Returns the two (or three) data frames a `trade` object needs to describe the
#' tranches: a `cluster` declaration carrying the shares, a `trade` frame
#' carrying each tranche's `teff`, and -- when `fix` is given -- a `capacity`
#' frame splitting a fixed rating between them.
#'
#' The tranches are declared as **fractions** of the line's capacity rather than
#' absolute quantities. That is what makes them invariant under parallel-circuit
#' expansion, so they need no recomputation when capacity is optimised; see the
#' loss-tranche note at the top of this file.
#'
#' `loss` is the documented input: the dimensionless fraction of the sent flow
#' lost when the line runs at its rating. It is the quantity the arithmetic
#' actually needs, and the one that stays put under expansion. A `resistance`
#' may be given instead, but only together with the `capacity` it was measured
#' against, because `loss = resistance * capacity` -- a resistance alone does not
#' determine a loss fraction. The two must be in units whose product is
#' dimensionless; for a per-unit resistance on base `S_base`, pass
#' `capacity = F / S_base`.
#'
#' @param shares numeric, the fraction of the line's capacity each tranche
#'   occupies. Must be positive and sum to 1. A single share reproduces the
#'   ordinary flat-`teff` line exactly.
#' @param loss numeric, the loss fraction at rated load (dimensionless).
#' @param resistance,capacity numeric, an alternative to `loss`: their product is
#'   the loss fraction at rated load. Both or neither.
#' @param teff numeric, a base efficiency multiplied through every tranche, for
#'   losses that are not resistive (default 1).
#' @param labels character, tranche names. Default `T1`, `T2`, ...
#' @param fix numeric, a fixed line rating. When given, the result carries a
#'   `capacity` frame with `cap.fx = shares * fix`.
#' @param desc character, per-tranche descriptions.
#'
#' @return An object of class `loss_tranches`: a list with `cluster`, `trade` and
#'   (optionally) `capacity` data frames, ready to pass to [newACLine()],
#'   [newDCLink()] or [newTrade()].
#'
#' @seealso [newACLine()], [newDCLink()], [newTrade()]
#' @family class trade
#' @export
#'
#' @examples
#' # A line losing 3% at full load, in three tranches
#' lossTranches(shares = c(0.4, 0.35, 0.25), loss = 0.03)
lossTranches <- function(shares,
                         loss = NULL,
                         resistance = NULL,
                         capacity = NULL,
                         teff = 1,
                         labels = NULL,
                         fix = NULL,
                         desc = NULL) {
  if (missing(shares) || !length(shares)) {
    stop("lossTranches(): `shares` is required -- the fraction of the line's ",
         "capacity each tranche occupies.", call. = FALSE)
  }
  w <- as.numeric(shares)
  if (any(!is.finite(w) | w <= 0)) {
    stop("lossTranches(): every `share` must be finite and greater than zero; ",
         "got ", paste(format(w), collapse = ", "), ".", call. = FALSE)
  }
  if (abs(sum(w) - 1) > 1e-8) {
    stop("lossTranches(): `shares` sum to ", format(sum(w)), ", not 1. They are ",
         "FRACTIONS of the capacity, not absolute capacities -- the derived ",
         "efficiencies are calibrated only when they sum to 1.", call. = FALSE)
  }

  # `loss` XOR (`resistance` AND `capacity`). Both supplied is an error rather
  # than a preference: silently picking one would hide a disagreement.
  has_loss <- !is.null(loss)
  has_rc <- !is.null(resistance) || !is.null(capacity)
  if (has_loss && has_rc) {
    stop("lossTranches(): give either `loss` or `resistance` + `capacity`, not ",
         "both -- if the two disagree there is no way to tell which was meant.",
         call. = FALSE)
  }
  if (!has_loss) {
    if (is.null(resistance) || is.null(capacity)) {
      stop("lossTranches(): supply `loss` (the loss fraction at rated load), or ",
           "`resistance` together with the `capacity` it was measured against. ",
           "A resistance alone does not determine a loss fraction.",
           call. = FALSE)
    }
    loss <- as.numeric(resistance) * as.numeric(capacity)
    if (!is.finite(loss) || loss <= 0 || loss >= 1) {
      stop("lossTranches(): `resistance * capacity` = ", format(loss),
           ", which is not a loss fraction. The two must be in units whose ",
           "product is dimensionless -- for a per-unit resistance on base ",
           "S_base, pass `capacity = F / S_base`.", call. = FALSE)
    }
  }
  loss_full <- as.numeric(loss)
  if (length(loss_full) != 1L || !is.finite(loss_full) || loss_full <= 0) {
    stop("lossTranches(): `loss` must be a single positive number; got ",
         format(loss_full), ".", call. = FALSE)
  }

  alpha <- cumsum(w)
  alpha0 <- c(0, utils::head(alpha, -1))
  lambda <- loss_full * (alpha0 + alpha)
  if (max(lambda) >= 1) {
    lim <- 1 / (alpha0[length(alpha0)] + alpha[length(alpha)])
    stop("lossTranches(): with these shares the last tranche loses ",
         format(max(lambda)), " of what it carries, so its efficiency would be ",
         "zero or negative. `loss` must be below ", format(lim), ".",
         call. = FALSE)
  }
  eff <- as.numeric(teff) * (1 - lambda)

  n <- length(w)
  if (is.null(labels)) labels <- sprintf("T%d", seq_len(n))
  labels <- as.character(labels)
  if (length(labels) != n) {
    stop("lossTranches(): `labels` has ", length(labels), " entries for ", n,
         " shares.", call. = FALSE)
  }
  if (anyDuplicated(labels)) {
    stop("lossTranches(): `labels` must be unique; got ",
         paste(labels, collapse = ", "), ".", call. = FALSE)
  }
  if (is.null(desc)) {
    desc <- sprintf("loss tranche %d of %d: %.4g-%.4g of capacity, %.4g%% lost",
                    seq_len(n), n, alpha0, alpha, 100 * lambda)
  }

  out <- list(
    cluster = data.frame(cluster = labels, desc = as.character(desc),
                         cap.share.fx = w, order = seq_len(n),
                         stringsAsFactors = FALSE),
    # No `src` / `dst`: `.line_common()` broadcasts an endpoint-free frame onto
    # both routes. No `resistance` either -- it would join the merge key there
    # and break the join.
    trade = data.frame(cluster = labels, teff = eff, stringsAsFactors = FALSE),
    capacity = NULL)
  if (!is.null(fix)) {
    if (length(fix) != 1L || !is.finite(fix) || fix <= 0) {
      stop("lossTranches(): `fix` must be a single positive rating; got ",
           format(fix), ".", call. = FALSE)
    }
    out$capacity <- data.frame(cluster = labels, cap.fx = w * as.numeric(fix),
                               stringsAsFactors = FALSE)
  }
  attr(out, "loss_full") <- loss_full
  attr(out, "alpha") <- alpha
  attr(out, "alpha0") <- alpha0
  attr(out, "lambda") <- lambda
  class(out) <- "loss_tranches"
  out
}

#' @exportS3Method print loss_tranches
print.loss_tranches <- function(x, ...) {
  lf <- attr(x, "loss_full")
  a0 <- attr(x, "alpha0"); a1 <- attr(x, "alpha")
  lam <- attr(x, "lambda")
  cat("Loss tranches: ", length(lam), " segment(s), ",
      format(100 * lf, digits = 4), "% lost at rated load\n", sep = "")
  d <- data.frame(cluster = x$cluster$cluster,
                  share = x$cluster$cap.share.fx,
                  from = a0, to = a1,
                  loss = lam, teff = x$trade$teff)
  if (!is.null(x$capacity)) d$cap.fx <- x$capacity$cap.fx
  print(d, row.names = FALSE, digits = 5)
  # The calibration identity: the flow-weighted loss at full load must come back
  # to `loss_full`, which is the one property a reviewer wants to see and cannot
  # eyeball from the table.
  cat("check: sum(share x loss) = ", format(sum(x$cluster$cap.share.fx * lam)),
      "  (= loss at rated load, ", format(lf), ")\n", sep = "")
  invisible(x)
}
