# =============================================================================
# levcost() for `storage` -- levelized cost of storage (LCOS)
# =============================================================================
# A store creates no energy: it buys at one time, sells at another, and loses
# `inp.eff * out.eff` on the way. So its levelized cost is per unit DISCHARGED,
# which makes it directly comparable with a technology's LCOE, and it depends on
# something no slot carries -- how often the store cycles. `cycles` supplies it.
#
# The unit basis is one unit delivered per cycle. Everything else follows:
#
#   level drawn per cycle = 1 / out.eff       (vStorageOut is already post-out.eff)
#   stgCap                = 1 / out.eff       (the peak level)
#   charged per cycle     = 1 / (out.eff * inp.eff)
#   outCap                = stgCap / duration (energy-to-power ratio)
#   inpCap                = outCap * inp2out, or stgCap * inp2stg
# A part with no ratio linking it is sized by its own flow: the representative
# cycle charges in one half and discharges in the other (`.lcs_half`), so
#   inpCap = charged * cycles / (cap2act * .lcs_half)   (outCap likewise).
#
#   LCOS = ( sum_part eac_part * cap_part
#          + sum_part fixom_part * cap_part
#          + cycles * (inp.varom*charged + out.varom*1 + stg.varom*stgCap)
#          + cycles * price * charged                <- the charging term
#          + sum(aux price * aux input) - sum(aux price * aux output) )
#          / (cycles * 1)
# The charging term and the auxiliary inputs are the component `input`, the
# auxiliary outputs with a price the component `export`.
#
# Both engines are implemented and must agree: `.levcost_storage_analytic()`
# evaluates the closed form above, `.levcost_storage_solve()` builds a
# representative-CYCLE mini-model (see below) and reads the solution back. The
# parity test in test-levcost-storage.R is the guard that keeps them honest.
#
# The mini-model is one cycle, weighted up to a year, rather than 8760
# timeslices: a calendar of two timeslices (CHG, DIS) with
# `year_fraction = 1/cycles` gives the CHG/DIS slices `weight = cycles` and
# `share * weight == 1`, so one modelled cycle IS a year (the top slice is
# full-year magnitude, weight 1, and carries no flows here). `cycle = "timeframe"`
# closes the cycle inside the representative period. Note `year_fraction` must be passed to BOTH
# `make_timetable()` and `newCalendar()` -- the latter validates the shares
# against its own default of 1 and errors otherwise.
#
# Flows in the solution are per-timeslice while costs are annualised by the
# timeslice weight, so annual delivered energy is `vStorageOut * weight`.
# =============================================================================

#' Scalar value of a storage ratio slot (`duration`, `inp2out`, `inp2stg`)
#'
#' A levelized cost needs a definite sizing, so a genuine range is refused: the
#' model would pick a point on it, and which point depends on the rest of the
#' system, which is exactly what a single-process metric cannot see.
#' @noRd
.lcs_ratio <- function(df, base, years, region, default = 1) {
  fx <- .la_series(df, paste0(base, ".fx"), years, region, default = NA_real_,
                   what = paste0(base, ".fx"))
  if (all(!is.na(fx))) return(fx)
  bare <- .la_series(df, base, years, region, default = NA_real_, what = base)
  if (all(!is.na(bare))) return(bare)
  lo <- .la_series(df, paste0(base, ".lo"), years, region, default = NA_real_)
  up <- .la_series(df, paste0(base, ".up"), years, region, default = NA_real_)
  if (all(!is.na(lo)) && all(!is.na(up))) {
    if (isTRUE(all.equal(lo, up))) return(lo)
    .la_unsupported(base, " is a range (", base, ".lo != ", base,
                    ".up); levcost needs a fixed ratio")
  }
  if (all(!is.na(lo)) || all(!is.na(up))) {
    .la_unsupported("one-sided ", base, " bound; levcost needs a fixed ratio")
  }
  rep(as.numeric(default), length(years))
}

#' Does this storage have a capacity variable for the given part?
#'
#' Structure follows data: a part carrying nothing but a commodity gets no
#' capacity variable, so its `invcost`/`fixom` never enter the objective. The
#' analytic path must mirror that or it would price capacity the solver never
#' builds. One predicate, shared with the mapping layer, so the two agree.
#' @noRd
.lcs_has_part <- function(object, part) {
  nzchar(.storage_part_decl(object, part))
}

# Share of the year the representative cycle charges (and discharges) in.
.lcs_half <- 0.5

# A part's cap2act (capacity -> annual flow), 8760 when not given.
.lcs_cap2act <- function(d) {
  v <- if (nrow(d) && "cap2act" %in% names(d)) suppressWarnings(as.numeric(d$cap2act[1])) else NA
  if (is.na(v)) 8760 else v
}

#' Yearly drivers of the auxiliary flows of a storage of the given size
#'
#' `flows` holds the yearly charged and discharged energy and the level, `caps`
#' the capacity of each part. New capacity counts when it is built, `pho` when
#' it ends, per unit of the reservoir (`eqStoragePhaseOut`); nothing retires
#' early here.
#' @noRd
.lcs_aux_drivers <- function(ctx, flows, caps) {
  built <- .levcost_built(ctx$hor_years, ctx$object, ctx$region)
  out <- list(cinp = flows$charged, cout = flows$delivered, stg = flows$level,
              pho = caps$stg * replace(built, 1L, 0))
  for (p in names(caps)) {
    out[[paste0(p, ".cap")]]  <- caps[[p]]
    out[[paste0(p, ".ncap")]] <- caps[[p]] * built
  }
  out
}

#' Yearly value of the auxiliary inputs (`ainp`) or outputs (`aout`)
#' @noRd
.lcs_aux_cost <- function(ctx, drivers, side = c("ainp", "aout")) {
  side  <- match.arg(side)
  years <- ctx$hor_years
  cost  <- rep(0, length(years))
  comms <- if (side == "ainp") ctx$aux_inputs else ctx$aux_outputs
  if (!length(comms)) return(cost)
  ae <- ctx$object@aeff
  base <- stats::setNames(drivers, paste0(names(drivers), "2", side))
  base <- base[intersect(names(base), names(ae))]
  if (!length(base)) return(cost)
  for (a in comms) {
    d <- ae[!is.na(ae$acomm) & as.character(ae$acomm) == a, , drop = FALSE]
    set <- rowSums(!is.na(d[, names(base), drop = FALSE])) > 0
    if ("timeslice" %in% names(d) && any(!is.na(d$timeslice[set])))
      .la_unsupported("timeslice-keyed @aeff of '", a, "'")
    use <- Reduce(`+`, lapply(names(base), function(k)
      base[[k]] * .la_series(d, k, years, ctx$region, default = 0)))
    if (any(use != 0))
      cost <- cost + use * (ctx$aux_price(a, ctx$region) %||% 0)
  }
  cost
}

#' What both engines leave out: the end of a life that ends with the horizon,
#' and the credit for the auxiliary outputs
#' @noRd
.lcs_add_aux <- function(ctx, res) {
  end <- list(pho = res$caps$stg * .levcost_end_after(ctx, ctx$region))
  .levcost_add_costs(res, list(
    input  = .lcs_aux_cost(ctx, end),
    export = -.lcs_aux_cost(ctx, .lcs_aux_flows(ctx, res), "aout")))
}

#' The drivers of the auxiliary flows of a priced storage, its end of life
#' included
#' @noRd
.lcs_aux_flows <- function(ctx, res) {
  out <- .lcs_aux_drivers(ctx, caps = res$caps,
    flows = list(charged = res$charged, delivered = res$annual_out,
                 level = ctx$cycles * res$caps$stg))
  out$pho <- out$pho + res$caps$stg * .levcost_end_after(ctx, ctx$region)
  out
}

#' Closed-form levelized cost of a storage
#' @noRd
.levcost_storage_analytic <- function(ctx) {
  object <- ctx$object
  years  <- ctx$hor_years
  region <- ctx$region
  ny     <- length(years)

  eff <- function(k) {
    v <- .la_series(object@seff, k, years, region, default = 1, what = k)
    if (any(!is.finite(v)) || any(v <= 0 | v > 1))
      .la_unsupported("@seff$", k, " outside (0, 1]")
    v
  }
  inpeff <- eff("inp.eff")
  outeff <- eff("out.eff")

  duration <- .lcs_ratio(object@duration, "duration", years, region, NA_real_)
  inp2out  <- .lcs_ratio(object@inp2out,  "inp2out",  years, region, 1)
  # legacy objects predate the slot; treat an absent slot as undeclared
  i2s_df <- tryCatch(object@inp2stg, error = function(e) data.frame())
  inp2stg <- .lcs_ratio(i2s_df, "inp2stg", years, region, NA_real_)
  if (any(duration <= 0, na.rm = TRUE)) .la_unsupported("duration must be positive")

  # unit basis: one unit delivered per cycle
  delivered <- rep(1, ny)
  stgCap    <- delivered / outeff
  charged   <- delivered / (outeff * inpeff)
  # a part no ratio links is sized by its own flow over its half of the cycle
  flow_cap <- function(e, d) e * ctx$cycles / (.lcs_cap2act(d) * .lcs_half)
  outCap    <- if (all(!is.na(duration))) stgCap / duration
               else flow_cap(delivered, object@output)
  # the ratio triangle: prefer the declared inp2out route; a storage sized by
  # its C-rate alone (inp2stg declared, inp2out not) uses inp = stg * inp2stg
  has_i2o <- nrow(object@inp2out) > 0
  inpCap  <- if (has_i2o) outCap * inp2out
             else if (!all(is.na(inp2stg))) stgCap * inp2stg
             else flow_cap(charged, object@input)
  if (has_i2o && !all(is.na(inp2stg)) &&
      any(abs(stgCap * inp2stg - outCap * inp2out) >
            1e-6 * pmax(abs(outCap * inp2out), 1e-12))) {
    warning("levcost(): storage '", object@name, "' declares both inp2out ",
            "and inp2stg and they disagree; sizing the charger by inp2out.",
            call. = FALSE)
  }

  caps <- list(out = outCap, stg = stgCap, inp = inpCap)
  for (p in c("stg", "inp"))
    if (!.lcs_has_part(object, p)) caps[[p]] <- rep(0, ny)

  life <- .la_lifespan(object, region)
  olife <- if (is.na(life$olife)) Inf else life$olife

  # annuity, per part, on that part's own capacity, at that part's own wacc
  # and payback; a part without them takes the discharger's (`out.*`), then
  # the discount rate and the operational life -- the order R/eac.R's
  # `.eac_one()` resolves the solver's pStorage{Stg,Inp}Eac in.
  part_series <- function(p, what) {
    v <- .la_series(object@invcost, paste0(p, ".", what), years, region,
                    default = NA_real_, what = paste0(p, ".", what))
    if (all(is.na(v)) && p != "out")
      v <- .la_series(object@invcost, paste0("out.", what), years, region,
                      default = NA_real_, what = paste0("out.", what))
    v
  }

  eac <- rep(0, ny)
  eac_parts <- list()
  for (p in c("out", "stg", "inp")) {
    rate <- part_series(p, "wacc")
    if (all(is.na(rate))) rate <- rep(ctx$discount, ny)
    pb <- part_series(p, "payback")
    span <- if (all(!is.na(pb)) && all(pb > 0)) pb[1] else olife
    inv <- .la_series(object@invcost, paste0(p, ".invcost"), years, region,
                      default = 0, what = paste0(p, ".invcost"))
    ue <- .la_series(object@invcost, paste0(p, ".eac"), years, region,
                     default = NA_real_, what = paste0(p, ".eac"))
    # a unit keeps the annuity of the year it was built
    unit <- .levcost_at_build(
      ifelse(!is.na(ue), ue, inv * .crf(rate, rep(span, ny))),
      years, object, region)
    eac_parts[[p]] <- unit * caps[[p]]
    eac <- eac + eac_parts[[p]]
  }

  fixom <- rep(0, ny)
  for (p in c("out", "stg", "inp")) {
    fx <- .la_series(object@fixom, paste0(p, ".fixom"), years, region,
                     default = 0, what = paste0(p, ".fixom"))
    fixom <- fixom + fx * caps[[p]]
  }

  # varom is charged per unit flowed / held, once per cycle
  inpcost <- .la_series(object@varom, "inp.varom", years, region, default = 0,
                        what = "inp.varom")
  outcost <- .la_series(object@varom, "out.varom", years, region, default = 0,
                        what = "out.varom")
  stgcost <- .la_series(object@varom, "stg.varom", years, region, default = 0,
                        what = "stg.varom")
  varom <- ctx$cycles * (inpcost * charged + outcost * delivered +
                           stgcost * stgCap)

  # the charging term: the commodity the store consumes, priced like a
  # technology's fuel. Round-trip loss shows up here AND in the denominator.
  price <- ctx$price %||% rep(0, ny)
  supply <- ctx$cycles * price * charged +
    .lcs_aux_cost(ctx, .lcs_aux_drivers(
      ctx, caps = caps,
      flows = list(charged = ctx$cycles * charged,
                   delivered = ctx$cycles * delivered,
                   level = ctx$cycles * stgCap)))

  annual_out <- ctx$cycles * delivered
  total <- eac + fixom + varom + supply

  list(years = years, total = total, annual_out = annual_out,
       components = list(eac = eac, fixom = fixom, varom = varom,
                         input = supply),
       eac_parts = eac_parts, caps = caps,
       charged = ctx$cycles * charged)
}

#' Build and solve the representative-cycle mini-model for a storage
#'
#' The store is the only path from the charging slice to the discharging one:
#' the supply is available in `CHG` only (`ava.up = 0` in `DIS`), so a unit of
#' demand placed in `DIS` can be met by nothing else. Without that restriction
#' the model would serve the demand straight from the supply and the store would
#' never be built -- a zero-cost answer that looks plausible and is wrong.
#' @noRd
.levcost_storage_solve <- function(ctx) {
  object <- ctx$object
  years  <- ctx$hor_years
  region <- ctx$region
  cycles <- ctx$cycles

  out_comm <- as.character(object@output$comm)[1]
  inp_comm <- if (nrow(object@input) > 0 && !is.na(object@input$comm[1]))
    as.character(object@input$comm)[1] else out_comm

  tt  <- make_timetable(struct = list(CYCLE = c(CHG = .lcs_half, DIS = 1 - .lcs_half)),
                        year_fraction = 1 / cycles)
  cal <- newCalendar(timetable = tt, year_fraction = 1 / cycles,
                     name = "levcost_cycle")

  # a store cannot close its cycle across a representative period that is not
  # the whole year, so the cycle is pinned to the parent timeframe whatever
  # the object declared
  object@cycle <- "timeframe"
  object@region   <- region
  object@aeff <- .levcost_drop_reused(ctx)

  big <- 1e6
  price <- rep_len(ctx$price %||% 0, length(years))
  sup <- newSupply(
    name = ".LCS_SUP", commodity = inp_comm,
    supply = data.frame(
      region = region,
      year = rep(years, 2L),
      timeslice = rep(c("CHG", "DIS"), each = length(years)),
      ava.up = rep(c(big, 0), each = length(years)),
      cost = rep(price, 2L),
      stringsAsFactors = FALSE))

  # one unit delivered per cycle, placed in the discharging slice
  dem <- newDemand(
    name = ".LCS_DEM", commodity = out_comm, region = region,
    demand = data.frame(region = region, year = rep(years, each = 1L),
                        timeslice = "DIS", demand = 1,
                        stringsAsFactors = FALSE))

  # the STORED commodity is declared too: a store whose reservoir medium is
  # neither its input nor its output (electricity into a battery stock out as
  # vehicle-km) would otherwise reference a name the mini-model never declares
  stg_comm <- tryCatch(as.character(object@storage$comm)[1],
                       error = function(e) NA_character_)
  if (length(stg_comm) != 1L || is.na(stg_comm) || !nzchar(stg_comm)) {
    stg_comm <- character(0)
  }
  aux_comm <- as.character(object@aux$acomm)
  comms <- unique(c(inp_comm, out_comm, stg_comm, aux_comm[!is.na(aux_comm)]))
  comms <- lapply(comms, function(cm)
    newCommodity(name = cm, timeframe = "CYCLE"))
  aux_sup <- .levcost_aux_supplies(ctx, region)

  repo <- do.call(newRepository, c(list(name = ".LCS_REPO"), comms, aux_sup,
                                   list(sup, dem, object)))
  mdl <- newModel(name = ".LCS", region = region, discount = ctx$discount,
                  calendar = cal, horizon = ctx$horizon, data = repo)
  # The mini-model's calendar IS one representative cycle (`year_fraction =
  # 1 / cycles`), not a sample of a larger calendar, so it has no gaps for the
  # storage chain to cross and nothing to reference: keep the gap machinery,
  # and its no-reference warning, out of an internal two-slice solve.
  .bg_prev <- options::opt("bridge_storage_gaps")
  options(energyRt.bridge_storage_gaps = TRUE)
  on.exit(options(energyRt.bridge_storage_gaps = .bg_prev), add = TRUE)
  sc <- solve(mdl, name = ".LCS_RUN", solver = ctx$solver, transient = TRUE,
              path = .levcost_scratch_path(".LCS_RUN"), verbose = FALSE)
  if (!isTRUE(sc@status$optimal))
    stop("levcost(): the storage mini-model did not solve to optimality.",
         call. = FALSE)
  sc
}

#' Pull the solved mini-model apart into the same shape the analytic path returns
#'
#' Flows are per-timeslice, costs are already annual: the cost equations carry
#' the timeslice weight, the flow variables do not. So annual delivered energy is
#' `sum(vStorageOut) * cycles`, and multiplying the costs by anything would
#' double-count. Flows are read at `timeframe = "highest"` (raw slices): the
#' timeframe roll-up annualizes with the child/top weight ratio, which is the
#' same `cycles` factor — reading "lowest" AND multiplying would double-count.
#' @noRd
.levcost_storage_extract <- function(sc, ctx) {
  years <- ctx$hor_years
  get <- function(v) tryCatch({
    d <- getData(sc, name = v, merge = TRUE, process = FALSE, drop.zeros = FALSE,
                 timeframe = "highest", wyear = "mean")
    if (is.null(d) || nrow(d) == 0) return(NULL)
    as.data.frame(d)
  }, error = function(e) NULL)
  by_year <- function(d) {
    if (is.null(d) || !"year" %in% names(d)) return(setNames(rep(0, length(years)), years))
    a <- tapply(d$value, as.integer(d$year), sum, na.rm = TRUE)
    v <- as.numeric(a[as.character(years)]); v[is.na(v)] <- 0
    setNames(v, years)
  }

  eac   <- by_year(get("vStorageEac"))
  fixom <- by_year(get("vStorageFixom"))
  varom <- by_year(get("vStorageVarom"))
  total <- by_year(get("vTotalCost"))
  # what is left is the charging energy and the auxiliary inputs
  supply <- total - eac - fixom - varom
  annual_out <- by_year(get("vStorageOut")) * ctx$cycles

  list(years = years, total = unname(total), annual_out = unname(annual_out),
       components = list(eac = unname(eac), fixom = unname(fixom),
                         varom = unname(varom), input = unname(supply)),
       caps = list(out = unname(by_year(get("vStorageOutCap"))),
                   stg = unname(by_year(get("vStorageStgCap"))),
                   inp = unname(by_year(get("vStorageInpCap")))),
       charged = unname(by_year(get("vStorageInp")) * ctx$cycles),
       scen = sc)
}

# =============================================================================
# Shared plumbing -- used by `levcost_storage_()` and `levcost_trade_()` alike
# =============================================================================

#' Blank the capacity bounds that would distort a unit-demand mini-model
#'
#' The technology path matched these names literally, which silently did nothing
#' for a storage: its columns are `out.cap.up` / `stg.stock` / `inp.ncap.fx`, so
#' `intersect()` came back empty and the bounds leaked into the mini-model. Match
#' on the suffix after an optional `part.` prefix instead.
#' @noRd
.levcost_strip_capacity <- function(object, verbose = TRUE, what = "mini-model") {
  cap <- object@capacity
  if (NROW(cap) == 0) return(object)
  bounds <- c("stock", "cap.lo", "cap.up", "cap.fx",
              "ncap.lo", "ncap.up", "ncap.fx",
              "ret.lo", "ret.up", "ret.fx")
  hit <- names(cap)[vapply(names(cap), function(nm) {
    nm %in% bounds || sub("^[a-z]+[.]", "", nm) %in% bounds
  }, logical(1))]
  if (!length(hit)) return(object)
  for (col in hit) cap[[col]] <- NA_real_
  object@capacity <- cap
  if (verbose) .emit("Capacity constraints stripped for the ", what, ".")
  object
}

#' Auxiliary commodities a storage or a trade takes in (`ainp`) or releases
#' (`aout`)
#' @noRd
.levcost_aux_comms <- function(object, side = "ainp") {
  ae <- object@aeff
  if (NROW(ae) == 0) return(character(0))
  cols <- grep(paste0("2", side, "$"), names(ae), value = TRUE)
  used <- rowSums(!is.na(ae[, cols, drop = FALSE])) > 0
  unique(stats::na.omit(as.character(ae$acomm[used])))
}

#' Auxiliary outputs that earn a credit: those `fuel_costs` prices, and those
#' that are inputs too
#' @noRd
.levcost_aux_credited <- function(object, fuel_costs) {
  a <- .levcost_aux_comms(object, "aout")
  a[a %in% c(names(fuel_costs), .levcost_aux_comms(object))]
}

#' `@aeff` for a mini-model, without the outputs of a commodity that is an input
#' too: they would replace its supply and be credited twice
#' @noRd
.levcost_drop_reused <- function(ctx) {
  ae <- ctx$object@aeff
  k <- as.character(ae$acomm) %in% intersect(ctx$aux_inputs, ctx$aux_outputs)
  if (any(k)) ae[k, grep("2aout$", names(ae))] <- NA_real_
  ae
}

#' Prices of the auxiliary inputs: a function of commodity and region
#'
#' The yearly price comes from `fuel_costs`, then from a supply in `repo`: one of
#' the region, else the first of the commodity. NULL when neither has it, which
#' is reported.
#' @noRd
.levcost_aux_pricer <- function(aux_inputs, years, fuel_costs, repo, what,
                                verbose = FALSE) {
  sups <- Filter(function(x) inherits(x, "supply"), repo %||% list())
  of <- function(cm) Filter(function(s) cm %in% as.character(s@commodity), sups)
  if (verbose)
    for (a in aux_inputs)
      if (!a %in% names(fuel_costs) && !length(of(a)))
        .emit("levcost(): no price of '", a, "', an auxiliary input of ", what,
              "; it counts as free. Give one in `fuel_costs`.")
  function(cm, region) {
    if (cm %in% names(fuel_costs))
      return(rep(.fuel_cost_or(fuel_costs, cm), length(years)))
    s <- of(cm)
    if (!length(s)) return(NULL)
    here <- vapply(s, function(x) {
      if (length(x@region)) return(region %in% x@region)
      r <- x@supply$region
      !length(r) || anyNA(r) || region %in% r
    }, logical(1))
    if (!any(here)) return(.la_supply_price(s[[1]], years, cm))
    .la_series(s[[which(here)[1]]]@supply, "cost", years, region, default = 0,
               what = paste0("the supply price of '", cm, "'"))
  }
}

#' Supplies of the auxiliary inputs for a mini-model, at their price by region
#' @noRd
.levcost_aux_supplies <- function(ctx, regions) {
  lapply(seq_along(ctx$aux_inputs), function(i) {
    a <- ctx$aux_inputs[i]
    newSupply(name = paste0(".LC_AUX", i), commodity = a, region = regions,
              supply = do.call(rbind, lapply(regions, function(r)
                data.frame(region = r, year = ctx$hor_years,
                           cost = ctx$aux_price(a, r) %||% 0,
                           stringsAsFactors = FALSE))))
  })
}

#' Turn per-year totals and an output series into a `levcost` object
#'
#' One assembler for both classes, and deliberately the same list shape as
#' `levcost_technology_()` returns -- every existing accessor, `autoplot()`
#' method and `report()` template reads that shape and none of them should need
#' to know which class produced it.
#' @noRd
.levcost_assemble <- function(res, name, comm, region, discount, base_year,
                              units = NULL, scen = NULL) {
  years <- as.integer(res$years)
  lc <- ifelse(is.finite(res$annual_out) & res$annual_out != 0,
               res$total / res$annual_out, NA_real_)

  levcost_tbl <- data.frame(
    tech = name, group = NA_character_, comm = comm, region = region,
    year = years, levcost = lc, stringsAsFactors = FALSE)

  te  <- years - as.integer(base_year)
  dsc <- (1 + discount)^te
  pv  <- function(x) {
    ok <- is.finite(x) & is.finite(dsc) & dsc > 0
    if (any(ok)) sum(x[ok] / dsc[ok]) else NA_real_
  }
  npv_den <- pv(res$annual_out)
  levcost_npv <- if (is.finite(npv_den) && npv_den > 0) pv(res$total) / npv_den
                 else NA_real_

  cmp <- res$components
  cost_breakdown <- do.call(rbind, lapply(names(cmp), function(nm)
    data.frame(tech = name, group = NA_character_, comm = comm, region = region,
               year = years, component = nm,
               value = ifelse(is.finite(res$annual_out) & res$annual_out != 0,
                              cmp[[nm]] / res$annual_out, NA_real_),
               stringsAsFactors = FALSE)))
  rownames(cost_breakdown) <- NULL

  cost_breakdown_npv <- if (is.finite(npv_den) && npv_den > 0)
    do.call(rbind, lapply(names(cmp), function(nm)
      data.frame(tech = name, group = NA_character_, comm = comm,
                 component = nm, value = pv(cmp[[nm]]) / npv_den,
                 stringsAsFactors = FALSE))) else NULL
  if (!is.null(cost_breakdown_npv)) rownames(cost_breakdown_npv) <- NULL

  cost_yearly <- data.frame(tech = name, group = NA_character_, region = region,
                            year = years, total = res$total,
                            stringsAsFactors = FALSE)
  for (nm in names(cmp)) cost_yearly[[nm]] <- cmp[[nm]]
  cost_yearly$activity <- res$annual_out

  result <- list(
    levcost            = levcost_tbl,
    levcost_npv        = setNames(levcost_npv, name),
    cost_breakdown     = cost_breakdown,
    cost_breakdown_npv = cost_breakdown_npv,
    levcost_per_act    = NULL,
    cost_yearly        = cost_yearly,
    frontier           = NULL,
    levcost_by_comm    = NULL,
    levcost_by_act     = NULL,
    levcost_by_act_cbd = NULL,
    input_frontier     = NULL,
    discount           = discount,
    base_year          = as.integer(base_year),
    units              = units,
    scenario           = scen
  )
  class(result) <- c("levcost", "list")
  result
}

# =============================================================================
# Driver
# =============================================================================

#' Levelized cost of storage
#'
#' Called through [levcost()] on a `storage` object. See
#' `vignette("levcost")` for the metric; the header of this file for the algebra.
#'
#' @param object A `storage` object.
#' @param comm Commodity to price the output in. Defaults to the discharged
#'   commodity.
#' @param cycles Full charge/discharge cycles per year. A store's levelized cost
#'   is inversely proportional to how hard it is worked, and no slot carries
#'   that, so it is an argument. `365` is one cycle a day.
#' @param price Price of the charging commodity, per unit. Taken from
#'   `fuel_costs`, then from a matching `supply` in `repo`, then `0`.
#' @param repo,fuel_costs Prices of the charging commodity and of the auxiliary
#'   inputs (`@aeff`, `*2ainp`), which add to the component `input`: named values
#'   in `fuel_costs`, else the supplies in `repo`. An auxiliary output (`*2aout`)
#'   named in `fuel_costs` earns its price, the component `export` (negative).
#' @param discount,base_year,horizon,region,solver,method,levies,emis_costs,verbose
#'   As in [levcost()] for a technology.
#' @param ... Ignored, for signature compatibility with the technology method.
#' @return A `levcost` object -- the same shape the technology method returns.
#' @keywords internal
levcost_storage_ <- function(
    object,
    comm       = NULL,
    cycles     = 365,
    price      = NULL,
    repo       = NULL,
    fuel_costs = NULL,
    discount   = 0.05,
    base_year  = NULL,
    horizon    = NULL,
    region     = NULL,
    solver     = solver_options$glpk,
    method     = c("auto", "analytic", "solve"),
    levies     = TRUE,
    emis_costs = NULL,
    verbose    = isVerbose(),
    ...
) {
  method <- match.arg(method)
  if (!inherits(object, "storage"))
    stop("`object` must be an energyRt 'storage' object.", call. = FALSE)
  object <- .upgrade_storage_inp2stg(object)
  if (!is.numeric(cycles) || length(cycles) != 1 || !is.finite(cycles) ||
      cycles <= 0)
    stop("`cycles` must be one positive number (cycles per year).", call. = FALSE)

  name <- if (nzchar(object@name)) object@name else "STORAGE"
  out_comm <- as.character(object@output$comm)[1]
  if (is.na(out_comm) || !nzchar(out_comm))
    stop("storage '", name, "' declares no output commodity.", call. = FALSE)
  inp_comm <- if (NROW(object@input) > 0 && !is.na(object@input$comm[1]))
    as.character(object@input$comm)[1] else out_comm
  if (!is.null(comm) && !out_comm %in% comm)
    stop("storage '", name, "' delivers ", out_comm, ", not ",
         paste(comm, collapse = " or "), ".", call. = FALSE)
  comm <- out_comm

  # ── region ────────────────────────────────────────────────────────────────
  if (is.null(region)) {
    cand <- .levcost_tech_regions(object)
    region <- if (length(cand)) cand[1] else "REGION"
    if (length(cand) > 1 && verbose)
      .emit("Multiple regions in storage; using first: '", region, "'.")
  } else region <- region[1]
  if (length(.levcost_tech_regions(object)) > 1)
    object <- .levcost_subset_tech_region(object, region)

  # ── horizon ───────────────────────────────────────────────────────────────
  if (is.null(horizon))
    horizon <- .levcost_auto_horizon(object, base_year = base_year,
                                     verbose = verbose)
  hor_years <- as.integer(horizon@period)
  if (is.null(base_year)) base_year <- min(hor_years)

  # ── vintage / cluster variants ────────────────────────────────────────────
  # One cell per (vintage, cluster), each priced by a fresh call. The technology
  # path instead rides every cell in ONE model pinned to artificial regions --
  # worth it there because a technology mini-model is expensive, pointless here
  # because a storage mini-model is two timeslices. `price` is deliberately
  # still NULL at this point, so each cell resolves its own charging price.
  #
  # The horizon is resolved from the BASE object ABOVE and passed down, so it
  # spans every vintage window. Letting each cell auto-size its own would price
  # the vintages on different horizons and different discounting base years,
  # which is exactly the comparison a variant fan-out exists to make.
  lev <- if (isTRUE(levies)) .levcost_repo_levies(repo) else list()
  uc <- .levcost_repo_costs(repo)
  if (verbose) .levcost_say_costs(uc)
  costs_of <- function(o, prov) .levcost_user_costs(
    uc, o@name, prov, region, unique(c(inp_comm, out_comm)), hor_years, "storage")
  repo_comms <- .levcost_comm_objects(repo)
  .levcost_emis_known(emis_costs, list(object), repo_comms, name)
  repo <- .levcost_repo_rest(repo)
  vfan <- .tech_variants(object)
  if (!is.null(vfan)) {
    if (verbose)
      .emit("levcost(): '", name, "' has ", length(vfan$objects),
              " vintage/cluster cells; pricing each.")
    cells <- lapply(lapply(vfan$objects, .levcost_devintage, region = region),
                    .levcost_unwindow)
    names(cells) <- vapply(cells, function(o) o@name, character(1))
    per <- lapply(cells, function(o)
      levcost_storage_(o, comm = comm, cycles = cycles, price = price,
                       repo = c(repo, .levcost_levies_named(lev, o, vfan$prov,
                                                            "storage"),
                                costs_of(o, vfan$prov)),
                       emis_costs = emis_costs,
                       fuel_costs = fuel_costs,
                       discount = discount, base_year = base_year,
                       horizon = horizon, region = region, solver = solver,
                       method = method, verbose = FALSE))
    return(.levcost_variants_object(per, vfan$prov, name))
  }

  object <- .levcost_strip_capacity(object, verbose = verbose,
                                    what = "LCOS mini-model")

  # ── price of the charging commodity ───────────────────────────────────────
  if (is.null(price)) {
    price <- if (!is.null(fuel_costs) && inp_comm %in% names(fuel_costs))
      rep(as.numeric(fuel_costs[[inp_comm]]), length(hor_years))
    else {
      sups <- Filter(function(o) inherits(o, "supply") &&
                       inp_comm %in% as.character(o@commodity), repo %||% list())
      if (length(sups)) .la_supply_price(sups[[1]], hor_years, inp_comm)
      else rep(0, length(hor_years))
    }
  }
  if (length(price) == 1L) price <- rep(as.numeric(price), length(hor_years))

  aux_inputs <- .levcost_aux_comms(object)
  aux_price <- .levcost_aux_pricer(aux_inputs, hor_years, fuel_costs, repo,
                                   what = paste("storage", name),
                                   verbose = verbose)

  # Both engines price ONE cycle and scale it by `cycles`, so a seasonal store
  # -- `cycle = "ANNUAL"`, cycling across the whole year rather than within its
  # parent timeframe -- is being asked a different question from the one it was
  # built to answer. `cycles` is then the user's declaration of how often it
  # actually cycles, which is the only sizing a single-process metric can have.
  if (.cycle_is_year(.storage_cycle(object)) && verbose)
    .emit("levcost(): '", name, "' cycles over the year; LCOS prices one ",
            "cycle scaled by cycles = ", cycles, ", not the annual cycle.")

  ctx <- list(object = object, hor_years = hor_years, region = region,
              discount = discount, cycles = cycles, price = price,
              aux_inputs = aux_inputs, aux_price = aux_price,
              aux_outputs = .levcost_aux_credited(object, fuel_costs),
              horizon = horizon, solver = solver)

  # ── engines ───────────────────────────────────────────────────────────────
  run_solve <- function() {
    sc <- .levcost_storage_solve(ctx)
    .levcost_storage_extract(sc, ctx)
  }
  res <- switch(
    method,
    analytic = .levcost_storage_analytic(ctx),
    solve    = run_solve(),
    auto     = tryCatch(.levcost_storage_analytic(ctx),
                        levcost_analytic_unsupported = function(e) {
                          if (verbose)
                            .emit("levcost(): ", conditionMessage(e),
                                    " -- falling back to the solver.")
                          run_solve()
                        }))

  res <- .lcs_add_aux(ctx, res)

  # taxes and subsidies on what the store draws, delivers and is made of
  lev <- .levcost_levies(lev, list(object), NULL, region,
                         unique(c(inp_comm, out_comm)), list(),
                         class = "storage")$levies
  if (length(lev)) {
    built <- .levcost_built(hor_years, object, region)
    flow <- function(cm, v) data.frame(comm = cm, year = hor_years, value = v)
    supplied <- inp_comm %in% .levcost_supplied_comms(repo)
    f <- list(inp = flow(inp_comm, res$charged), out = flow(out_comm, res$annual_out),
              buy = if (supplied) flow(inp_comm, res$charged))
    for (p in names(res$caps)) {
      f[[paste0(p, ".cap")]]  <- res$caps[[p]]
      f[[paste0(p, ".ncap")]] <- res$caps[[p]] * built
    }
    res <- .levcost_add_costs(res, .levcost_levy_cost(lev, f, hor_years))
  }
  if (length(emis_costs))
    res <- .levcost_add_costs(res, list(emission = .levcost_aux_emission(
      ctx, emis_costs, repo_comms, function(ctx, side) .lcs_aux_cost(
        ctx, .lcs_aux_flows(ctx, res), side))))
  uc <- costs_of(object, NULL)
  if (length(uc)) {
    flows <- list(vStorageInp = list(comm = inp_comm, value = res$charged),
                  vStorageOut = list(comm = out_comm, value = res$annual_out))
    built <- .levcost_built(hor_years, object, region)
    for (p in names(res$caps)) {
      v <- paste0("vStorage", toupper(substr(p, 1, 1)), substr(p, 2, 3))
      flows[[paste0(v, "Cap")]]    <- list(comm = NA, value = res$caps[[p]])
      flows[[paste0(v, "NewCap")]] <- list(comm = NA, value = res$caps[[p]] * built)
    }
    res <- .levcost_add_costs(res, list(user = .levcost_flow_costs(
      uc, flows, hor_years, paste0("storage '", name, "'"), verbose)))
  }

  # The unit of what is discharged: the output row's own, else the activity
  # unit the store declares in `@units`. `costs` and `activity` repeat the
  # fields a technology result carries, which is what the axis labels read.
  slot_unit <- function(col) {
    u <- tryCatch(object@units[[col]], error = function(e) NULL)
    if (length(u) && !is.na(u[1]) && nzchar(as.character(u[1])))
      as.character(u[1]) else NA_character_
  }
  out_unit <- {
    u <- object@output$unit
    if (length(u) && !is.na(u[1])) as.character(u[1]) else slot_unit("activity")
  }
  units <- data.frame(comm = comm, unit = out_unit,
                      costs = slot_unit("currency"), activity = out_unit,
                      stringsAsFactors = FALSE)

  .levcost_assemble(res, name = name, comm = comm, region = region,
                    discount = discount, base_year = base_year,
                    units = units, scen = res$scen)
}
