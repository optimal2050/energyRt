# =========================================================================== #
# map_filter.R  —  activity / flow index-domain maps (family "filter")
#
# One `map_<Name>(scen, fmp) -> scen` per filter map. A filter map is the index
# domain of a flow/activity variable: the product of an operation window x a
# membership map x a timeslice map (x years), restricted to feasible (comm, region)
# pairs via the commodity-region closure mCommReg (.filt_cr). Each map reads its
# dependency maps from the scenario with .gds; the registry builds them in
# dependency order (the `.filter_builders` list order — build_mappings iterates in
# registry order).
#
# The family is FULLY migrated: core flow domains, derived totals / aggregations,
# aux-conversion, import/export-row, inter-regional trade (mTradeIr), the coarse-
# timeslice substitution chain (*2Lo) and the commodity balance domains all build
# here in `.filter_builders` order. A handful of constraint-recipe maps
# (meqSupAvaLo, meq{Import,Export}RowLo, m{Import,Export}RowCumUp) and value-recipe
# maps (mInpSub/mOutSub, the *Cost maps) plus mTradeRoutes share a derivation with
# a filter map and are emitted as SIDE-EFFECTS of that sibling here (recipe_value /
# recipe_constraint skip them). The legacy recipe_filter fallback has been
# retired.
# =========================================================================== #

# per-object timeslice map (leaf timeslices of each object's finest timeframe).
.filter_timeslice <- function(scen, cls, key) {
  .proc_timeslice_for(.process_timeslice_df(scen), get_process_class(scen), cls, key)
}

# -- technology core ------------------------------------------------------- #
# mvTechAct: operation window x timeslice. It carries no commodity, so mCommReg
# cannot filter it directly -- instead the (tech, region) cells whose required
# inputs are unavailable are subtracted (region_gaps.R). Without that the
# per-commodity domains below lose the input rows while activity and output
# remain, and the technology produces from nothing.
# `variants`: with the capacity variants, which have no activity but keep the
# flows their capacity drives (cap2ainp, cap2aout).
.tech_window <- function(scen, variants = FALSE) {
  tech_span  <- .gds(scen, "mTechSpan")
  tech_timeslice <- .filter_timeslice(scen, "technology", "tech")
  if (is.null(tech_span) || is.null(tech_timeslice)) return(NULL)
  if (!variants) tech_span <- .drop_capacity_variants(scen, tech_span)
  .drop_region_gaps(scen, as.data.frame(merge0(tech_span, tech_timeslice)),
                    "tech", "technology")
}

# the activity domain plus the window of the capacity variants
.tech_aux_window <- function(scen) {
  act <- .gds(scen, "mvTechAct")
  pv <- scen@modInp@sets$variant
  if (is.null(act) || is.null(pv) || !"carrier" %in% names(pv) ||
      all(is.na(pv$carrier))) return(act)
  w <- .tech_window(scen, variants = TRUE)
  w <- w[w$tech %in% pv$name[!is.na(pv$carrier)], colnames(act), drop = FALSE]
  rbind(as.data.frame(act), w)
}

map_mvTechAct <- function(scen, fmp) {
  act <- .tech_window(scen)
  if (is.null(act)) return(scen)
  scen <- .set_map(scen, "mvTechAct", act, fmp)
  .set_map_rule(scen, "mvTechAct", .mvTechAct_rule(scen))
}

map_mvTechInp <- function(scen, fmp) {
  act <- .gds(scen, "mvTechAct"); inp <- .gds(scen, "mTechInpComm")
  if (is.null(act) || is.null(inp)) return(scen)
  # a technology may draw a coarse-geoframe input anywhere in its cell, and a
  # technology COARSER than its input draws at the input's own regions
  dom <- .flow_region_spread(scen, as.data.frame(merge0(act, inp)), "tech")
  dom <- .flow_timeslice_spread(scen, dom, "tech")
  .set_map(scen, "mvTechInp", .filt_cr(scen, dom, reach = TRUE), fmp)
}

map_mvTechOut <- function(scen, fmp) {
  act <- .gds(scen, "mvTechAct"); out <- .gds(scen, "mTechOutComm")
  if (is.null(act) || is.null(out)) return(scen)
  dom <- .flow_region_spread(scen, as.data.frame(merge0(act, out)), "tech")
  scen <- .set_map(scen, "mvTechOut", .filt_cr(scen, dom), fmp)
  .set_map_rule(scen, "mvTechOut", .mvTechOut_rule(scen))
}

# mTechProcAggRegion: for a technology COARSER than a commodity it touches, its
# own region paired with each commodity region beneath it. The `Agg` branch of
# the process equations sums the flow over `regionp`; the map is empty in every
# model where no process is coarser, so the branch generates nothing.
# ALWAYS set, even with no rows: the templates declare the set unconditionally,
# and a declared set with no data is a MathProg error ("no value for <map>").
# The commodity-side Agg maps are emitted the same way.
.set_proc_agg_region <- function(scen, fmp, nm, key, cls_want) {
  empty <- stats::setNames(
    data.frame(character(), character(), character(), character(),
               stringsAsFactors = FALSE),
    c(key, "comm", "region", "regionp"))
  ag <- .flow_region_agg(scen)
  if (!is.null(ag) && nrow(ag) > 0) {
    cls <- get_process_class(scen)
    keep <- vapply(ag$process, function(p)
      identical(unname(cls[[p]]), cls_want), logical(1))
    ag <- ag[keep, , drop = FALSE]
  }
  df <- if (is.null(ag) || nrow(ag) == 0) {
    empty
  } else {
    stats::setNames(
      data.frame(ag$process, ag$comm, ag$region, ag$regionp,
                 stringsAsFactors = FALSE),
      c(key, "comm", "region", "regionp"))
  }
  .set_map(scen, nm, df, fmp)
}

map_mTechProcAggRegion <- function(scen, fmp)
  .set_proc_agg_region(scen, fmp, "mTechProcAggRegion", "tech", "technology")

map_mStorageProcAggRegion <- function(scen, fmp)
  .set_proc_agg_region(scen, fmp, "mStorageProcAggRegion", "stg", "storage")

# The TIME twin. Same contract: always set, empty when no process is coarser.
.set_proc_agg_timeslice <- function(scen, fmp, nm, key, cls_want) {
  empty <- stats::setNames(
    data.frame(character(), character(), character(), character(),
               stringsAsFactors = FALSE),
    c(key, "comm", "timeslice", "timeslicep"))
  ag <- .flow_timeslice_agg(scen)
  if (!is.null(ag) && nrow(ag) > 0) {
    cls <- get_process_class(scen)
    keep <- vapply(ag$process, function(p)
      identical(unname(cls[[p]]), cls_want), logical(1))
    ag <- ag[keep, , drop = FALSE]
  }
  df <- if (is.null(ag) || nrow(ag) == 0) {
    empty
  } else {
    stats::setNames(
      data.frame(ag$process, ag$comm, ag$timeslice, ag$timeslicep,
                 stringsAsFactors = FALSE),
      c(key, "comm", "timeslice", "timeslicep"))
  }
  .set_map(scen, nm, df, fmp)
}

map_mTechProcAggTimeslice <- function(scen, fmp)
  .set_proc_agg_timeslice(scen, fmp, "mTechProcAggTimeslice", "tech",
                          "technology")

# [agg-rewrite] map_mTechOutRY removed (*RY retired — dead reporting)

# AUX FLOWS LIVE AT THE AUX COMMODITY'S SLICES. A process slice is lifted to
# the commodity's own slice that is itself or its ancestor
# (mCommTimesliceOrParent); a commodity finer than the process keeps the
# process slice. An ANNUAL aux commodity therefore gets one row per
# (process, comm, region, year) -- eqTechAInp/AOut and eqStorageAInp/AOut sum
# the process's flows over the child slices themselves.
.lift_to_comm_slice <- function(scen, d) {
  if (is.null(d) || !nrow(d)) return(d)
  d <- as.data.frame(d)
  cp <- .gds(scen, "mCommTimesliceOrParent")
  if (is.null(cp) || !nrow(cp)) return(d)
  cp <- as.data.frame(cp)[, c("comm", "timeslice", "timeslicep")]
  names(cp) <- c("comm", ".parent", "timeslice")
  x <- dplyr::left_join(d, cp, by = c("comm", "timeslice"), relationship = "many-to-many")
  x$timeslice <- ifelse(is.na(x$.parent), x$timeslice, x$.parent)
  x$.parent <- NULL
  dplyr::distinct(x)
}

# An aux flow sits at the aux commodity's SLICE (.lift_to_comm_slice) and at
# the aux commodity's REGIONS (.flow_region_spread) -- the two axes are
# mirrors: the slice lift moves the flow UP to a coarser commodity, the region
# spread moves it DOWN to a finer one. A process coarser than its aux
# commodity therefore draws it in each finer cell beneath its own, exactly as
# it draws a main input (map_mvTechInp). Both are no-ops without a coarse
# process.
map_mvTechAInp <- function(scen, fmp) {
  act <- .tech_aux_window(scen); ainp <- .gds(scen, "mTechAInp")
  if (is.null(act) || is.null(ainp)) return(scen)
  d <- .lift_to_comm_slice(scen, as.data.frame(merge0(act, ainp)))
  d <- .flow_region_spread(scen, d, "tech")
  .set_map(scen, "mvTechAInp", .filt_cr(scen, d), fmp)
}

map_mvTechAOut <- function(scen, fmp) {
  act <- .tech_aux_window(scen); aout <- .gds(scen, "mTechAOut")
  if (is.null(act) || is.null(aout)) return(scen)
  d <- .lift_to_comm_slice(scen, as.data.frame(merge0(act, aout)))
  d <- .flow_region_spread(scen, d, "tech")
  .set_map(scen, "mvTechAOut", .filt_cr(scen, d), fmp)
}

# Equation domains for the aux flows. The VARIABLE may sit at the commodity's
# finer regions; the EQUATION stays on the process's own cell, because every
# term on its right-hand side (capacity, activity, the main flows) lives
# there -- one equation per (process, acomm, process region, year, aux slice),
# whose left side sums the child variables over m*ProcAggRegion.
#
# Only the REGION axis is lifted. The timeslice axis is deliberately left at
# the aux commodity's slice, which is what the equation's own `timeslicep` sum
# is written against.
map_meqTechAInp <- function(scen, fmp) {
  d <- .gds(scen, "mvTechAInp")
  if (is.null(d) || !nrow(d)) return(scen)
  .set_map(scen, "meqTechAInp",
           .lift_flow_to_proc_region(scen, as.data.frame(d), "tech"), fmp)
}

map_meqTechAOut <- function(scen, fmp) {
  d <- .gds(scen, "mvTechAOut")
  if (is.null(d) || !nrow(d)) return(scen)
  .set_map(scen, "meqTechAOut",
           .lift_flow_to_proc_region(scen, as.data.frame(d), "tech"), fmp)
}

# -- supply core ----------------------------------------------------------- #
# mSupAva: supply span x comm x timeslice x milestone years, mCommReg-restricted.
map_mSupAva <- function(scen, fmp) {
  sup_span  <- .gds(scen, "mSupSpan")
  sup_comm  <- .gds(scen, "mSupComm")
  sup_timeslice <- .filter_timeslice(scen, "supply", "sup")
  milestones <- .lp_years(scen@settings@horizon)
  if (is.null(sup_span) || is.null(sup_comm) || is.null(sup_timeslice) ||
      length(milestones) == 0) return(scen)
  ava <- merge0(sup_span, sup_comm)
  ava <- merge0(ava, sup_timeslice)
  ava <- merge0(as.data.frame(ava), data.frame(year = milestones))
  ava <- .filt_cr(scen, as.data.frame(ava))
  # a supply whose cumulative reserve is zero in a region produces nothing
  # there: it gets no output variable, where a reserve row would hold a sum
  # over the whole horizon at zero
  zero <- .sup_zero_reserve(scen, ava)
  if (NROW(zero)) {
    ava <- dplyr::anti_join(ava, zero, by = c("sup", "comm", "region"))
    scen@misc$zero_reserve <- zero
    n <- table(zero$sup)
    .say("A supply with a zero reserve gets no output there: ",
         paste0(names(n), " in ", n, " region", ifelse(n == 1L, "", "s"),
                collapse = ", "), ".")
  } else {
    scen@misc$zero_reserve <- NULL
  }
  .set_map(scen, "mSupAva", ava, fmp)
}

# The (sup, comm, region) cells of `ava` whose reserve has an upper limit of
# exactly zero. A supply with a positive lower limit anywhere, on the reserve
# or on the availability, is left as it is: there the zero reserve makes the
# model infeasible, and it has to stay so. A wildcard (NA) in a reserve row
# stands for every member.
#' @noRd
.sup_zero_reserve <- function(scen, ava) {
  res <- .gds(scen, "pSupReserve")
  if (is.null(res) || !NROW(res) || !"type" %in% names(res)) return(NULL)
  res <- as.data.frame(res)
  tp <- as.character(res$type)
  z <- res[tp == "up" & !is.na(res$value) & res$value == 0, , drop = FALSE]
  if (!nrow(z)) return(NULL)
  forced <- unique(as.character(res$sup[tp == "lo" & !is.na(res$value) & res$value > 0]))
  pa <- .gds(scen, "pSupAva")
  if (!is.null(pa) && NROW(pa) && "type" %in% names(pa)) {
    pa <- as.data.frame(pa)
    forced <- union(forced, unique(as.character(
      pa$sup[as.character(pa$type) == "lo" & !is.na(pa$value) & pa$value > 0])))
  }
  z <- z[!as.character(z$sup) %in% forced, , drop = FALSE]
  if (!nrow(z)) return(NULL)
  cells <- unique(ava[, c("sup", "comm", "region"), drop = FALSE])
  hit <- rep(FALSE, nrow(cells))
  for (k in seq_len(nrow(z))) {
    m <- rep(TRUE, nrow(cells))
    for (d in c("sup", "comm", "region")) {
      if (d %in% names(z) && !is.na(z[[d]][k])) {
        m <- m & as.character(cells[[d]]) == as.character(z[[d]][k])
      }
    }
    hit <- hit | m
  }
  cells[hit, , drop = FALSE]
}

# -- storage core ---------------------------------------------------------- #
# Unfiltered storage store intermediate (stg span x comm x timeslice). The aux maps
# below derive their base from THIS (unfiltered) frame, not the comm-filtered
# persisted mvStorageLevel, so it is recomputed here.
# The storage's operating domain, WITHOUT a commodity -- the direct analogue of
# mvTechAct. Each of the three roles then crosses it with its own commodity map,
# exactly as mvTechInp = mvTechAct x mTechInpComm. This is what lets a storage
# consume one commodity, hold a second and release a third: the flows follow
# their own commodity while the level follows what is stored.
#
# Note the timeslices come from the STORAGE (`.filter_timeslice`), not from each
# commodity, so a coarse output commodity is produced at the storage's own
# resolution and its balance aggregates it up -- the same way a technology with a
# coarse output behaves today.
# `variants`: with the capacity variants, which have no level and no flows
# but keep the auxiliary flows their capacities drive.
.filter_storage_act <- function(scen, variants = FALSE) {
  stg_span <- .gds(scen, "mStorageSpan")
  stg_timeslice <- .filter_timeslice(scen, "storage", "stg")
  if (is.null(stg_span) || is.null(stg_timeslice)) return(NULL)
  pv <- scen@modInp@sets$variant
  if (!variants && !is.null(pv) && "carrier" %in% names(pv)) {
    stg_span <- stg_span[!stg_span$stg %in% pv$name[!is.na(pv$carrier)], , drop = FALSE]
  }
  .drop_region_gaps(scen, as.data.frame(merge0(stg_span, stg_timeslice)),
                    "stg", "storage")
}

# `role_map` is one of mStorageStgComm / mStorageInpComm / mStorageOutComm. All
# three default from `newStorage(commodity = )`, so a storage written the old way
# yields three identical domains and the model is unchanged.
.filter_storage_role <- function(scen, role_map, variants = FALSE) {
  act <- .filter_storage_act(scen, variants)
  cm  <- .gds(scen, role_map)
  if (is.null(act) || is.null(cm)) return(NULL)
  as.data.frame(merge0(act, cm))
}

# Kept for the aux maps below, which derive from the UNFILTERED store frame.
.filter_storage_store <- function(scen) {
  .filter_storage_role(scen, "mStorageStgComm", variants = TRUE)
}

map_mvStorageLevel <- function(scen, fmp) {
  store <- .filter_storage_role(scen, "mStorageStgComm")
  if (is.null(store)) return(scen)
  .set_map(scen, "mvStorageLevel", .filt_cr(scen, store), fmp)
}

map_mvStorageInp <- function(scen, fmp) {
  d <- .filter_storage_role(scen, "mStorageInpComm")
  if (is.null(d)) return(scen)
  # a storage COARSER than its input charges at the input's own regions
  d <- .flow_region_spread(scen, d, "stg")
  .set_map(scen, "mvStorageInp", .filt_cr(scen, d), fmp)
}

map_mvStorageOut <- function(scen, fmp) {
  d <- .filter_storage_role(scen, "mStorageOutComm")
  if (is.null(d)) return(scen)
  .set_map(scen, "mvStorageOut", .filt_cr(scen, d), fmp)
}

# the storage's aux pairs at the STORAGE's own slices: the domain of the
# flow-type couplings (level, charge, discharge), summed in the equation
.storage_aux_proc <- function(scen, which = c("AInp", "AOut")) {
  which <- match.arg(which)
  store <- .filter_storage_store(scen)
  sa <- .gds(scen, paste0("mStorage", which))
  if (is.null(store) || is.null(sa)) return(NULL)
  base <- dplyr::select(store, -dplyr::any_of("comm"))
  .filt_cr(scen, as.data.frame(merge0(base, sa)))
}

map_meqStorageAInp <- function(scen, fmp) {
  d <- .gds(scen, "mvStorageAInp")
  if (is.null(d) || !nrow(d)) return(scen)
  .set_map(scen, "meqStorageAInp",
           .lift_flow_to_proc_region(scen, as.data.frame(d), "stg"), fmp)
}

map_meqStorageAOut <- function(scen, fmp) {
  d <- .gds(scen, "mvStorageAOut")
  if (is.null(d) || !nrow(d)) return(scen)
  .set_map(scen, "meqStorageAOut",
           .lift_flow_to_proc_region(scen, as.data.frame(d), "stg"), fmp)
}

map_mvStorageAInp <- function(scen, fmp) {
  d <- .storage_aux_proc(scen, "AInp")
  if (is.null(d)) return(scen)
  d <- .flow_region_spread(scen, .lift_to_comm_slice(scen, d), "stg")
  .set_map(scen, "mvStorageAInp", d, fmp)
}

map_mvStorageAOut <- function(scen, fmp) {
  d <- .storage_aux_proc(scen, "AOut")
  if (is.null(d)) return(scen)
  d <- .flow_region_spread(scen, .lift_to_comm_slice(scen, d), "stg")
  .set_map(scen, "mvStorageAOut", d, fmp)
}

# =========================================================================== #
# DERIVED maps (totals / aggregations) — read core/membership/calendar maps from
# the scenario and collapse to each commodity's native timeslice via
# mCommTimesliceOrParent (.reduce_total_map), in dependency order.
# =========================================================================== #

# mvDemInp: each demand commodity over its own timeslices x region x milestones.
map_mvDemInp <- function(scen, fmp) {
  dc <- .gds(scen, "mDemComm"); comm_timeslice <- .gds(scen, "mCommTimeslice")
  regions <- as.character(scen@settings@region)
  milestones <- .lp_years(scen@settings@horizon)
  if (is.null(dc) || is.null(comm_timeslice) ||
      length(regions) == 0 || length(milestones) == 0) return(scen)
  di <- merge0(dc, comm_timeslice)
  # [nested-regions] the demand cells sit at the commodity's OWN region level,
  # which mCommRegion already encodes (finest for a normal commodity, the
  # declared level for a coarse one). Falls back to the flat cross-join when
  # there is no geoscale, which is the unchanged behaviour.
  comm_region <- .gds(scen, "mCommRegion")
  di <- if (is.null(comm_region)) {
    merge0(as.data.frame(di),
           data.frame(region = regions, stringsAsFactors = FALSE))
  } else {
    merge0(as.data.frame(di), comm_region)
  }
  di <- merge0(as.data.frame(di), data.frame(year = milestones))
  .set_map(scen, "mvDemInp", di, fmp)
}

# Per-process input/output total = union of the (a)main + aux flow domains with
# the process key dropped, reduced to the commodity's native timeslice, mCommReg-cut.
.filter_proc_tot <- function(scen, name, main, aux, key, fmp, reach = FALSE) {
  m <- .gds(scen, main); a <- .gds(scen, aux)
  if (is.null(m) && is.null(a)) return(scen)
  pieces <- lapply(Filter(Negate(is.null), list(m, a)),
                   function(x) dplyr::select(x, -dplyr::any_of(key)))
  tot <- .reduce_total_map(.reduce_sect(dplyr::bind_rows(pieces)),
                           .gds(scen, "mCommTimesliceOrParent"))
  .set_map(scen, name, .filt_cr(scen, tot, reach = reach), fmp)
}
# Commodity-timeslice classification of a flow domain: join the flow's (key, comm,
# timeslice) to mCommTimesliceOrParent (timeslicep = the flow's child timeslice, timeslice = the
# commodity's native/parent timeslice) and split by whether the flow runs at the
# commodity's native timeslice (`SameTimeslice`) or a finer one needing aggregation
# (`AggTimeslice` keeps timeslice/timeslicep, `Agg` drops them). These membership-tagged maps
# depend on the filter flow domains, so they are emitted here (in the filter
# recipe) as side-effects of the totals builders; recipe_membership skips them.
# Faithful port of the legacy write.R block (L361-494).
.comm_timeslice_class_maps <- function(scen, flow, base, fmp) {
  mv <- .gds(scen, flow); csop <- .gds(scen, "mCommTimesliceOrParent")
  if (is.null(mv) || is.null(csop)) return(scen)
  ags <- dplyr::distinct(dplyr::select(mv, -dplyr::any_of(c("region", "year"))))
  ags <- as.data.frame(dplyr::left_join(ags, csop,
            by = c("comm", "timeslice" = "timeslicep"), suffix = c("", "p")))
  ags <- ags[!is.na(ags$timeslicep), , drop = FALSE]
  same <- ags[ags$timeslicep == ags$timeslice, , drop = FALSE]   # flow at commodity's native timeslice
  aggs <- ags[ags$timeslicep != ags$timeslice, , drop = FALSE]   # flow finer than native -> aggregate
  scen <- .set_map(scen, paste0(base, "SameTimeslice"), same, fmp)  # dims: key, comm
  scen <- .set_map(scen, paste0(base, "AggTimeslice"),  aggs, fmp)  # dims: key, comm, timeslice, timeslicep
  .set_map(scen, paste0(base, "Agg"), aggs, fmp)               # dims: key, comm
}

map_mTechInpTot <- function(scen, fmp) {
  # a technology's inputs are drawn anywhere in the commodity's cell
  # (mvTechInp); their totals must exist there too, or the flow is counted in
  # no balance and the input is free
  scen <- .filter_proc_tot(scen, "mTechInpTot", "mvTechInp", "mvTechAInp", "tech", fmp, reach = TRUE)
  scen <- .comm_timeslice_class_maps(scen, "mvTechInp",  "mTechInpComm",  fmp)
  .comm_timeslice_class_maps(scen, "mvTechAInp", "mTechAInpComm", fmp)
}
map_mTechOutTot <- function(scen, fmp) {
  scen <- .filter_proc_tot(scen, "mTechOutTot", "mvTechOut", "mvTechAOut", "tech", fmp)
  scen <- .comm_timeslice_class_maps(scen, "mvTechOut",  "mTechOutComm",  fmp)
  .comm_timeslice_class_maps(scen, "mvTechAOut", "mTechAOutComm", fmp)
}

# mSupOutTot: supply availability domain with the leading `sup` column dropped.
map_mSupOutTot <- function(scen, fmp) {
  mSupAva <- .gds(scen, "mSupAva")
  if (is.null(mSupAva)) return(scen)
  .set_map(scen, "mSupOutTot", .reduce_sect(mSupAva[, -1, drop = FALSE]), fmp)
}

# mStorageInpTot / mStorageOutTot: which (comm, region, year, timeslice) cells a
# storage contributes to the commodity balance on each side.
#
# These MUST follow the flow's own commodity, not the level's. Legacy built both
# from mvStorageLevel (plus mvStorageAInp for both sides), which was invisible
# while a storage had one commodity -- and fatal once it can hold something other
# than what it exchanges: a hydrogen store would register only in the H2 balance,
# so the ELC balance never saw it charge or discharge and the store sat unused.
# The aux side is likewise split: AInp feeds the input total, AOut the output.
# Like .filter_proc_tot, the domain is reduced to the COMMODITY's native
# timeslice (and mCommReg-cut): a storage flowing into a coarser-timeframe
# commodity (an ANNUAL aux from a slice-level storage) must instantiate the
# totals equation at the commodity's level, with the Agg branch summing the
# finer flow rows -- previously the rows stayed at the storage's timeslice,
# nothing referenced them, and the aux was silently FREE.
.filter_storage_tot <- function(scen, name, main, aux, fmp) {
  m <- .gds(scen, main); a <- .gds(scen, aux)
  if (is.null(m) && is.null(a)) return(scen)
  pieces <- lapply(Filter(Negate(is.null), list(a, m)),
                   function(x) x[, -1, drop = FALSE])
  tot <- .reduce_total_map(.reduce_sect(dplyr::bind_rows(pieces)),
                           .gds(scen, "mCommTimesliceOrParent"))
  .set_map(scen, name, .filt_cr(scen, tot), fmp)
}
map_mStorageInpTot <- function(scen, fmp) {
  scen <- .filter_storage_tot(scen, "mStorageInpTot", "mvStorageInp",
                              "mvStorageAInp", fmp)
  scen <- .comm_timeslice_class_maps(scen, "mvStorageInp",  "mStorageInpComm",  fmp)
  .comm_timeslice_class_maps(scen, "mvStorageAInp", "mStorageAInpComm", fmp)
}
map_mStorageOutTot <- function(scen, fmp) {
  scen <- .filter_storage_tot(scen, "mStorageOutTot", "mvStorageOut",
                              "mvStorageAOut", fmp)
  scen <- .comm_timeslice_class_maps(scen, "mvStorageOut",  "mStorageOutComm",  fmp)
  .comm_timeslice_class_maps(scen, "mvStorageAOut", "mStorageAOutComm", fmp)
}

# -- auxiliary-conversion domains (mTech*2A* / mStorage*2A*) ---------------- #
# Each: relabel a conversion-factor parameter's aux commodity as `comm` and
# materialise dims through the relevant (already-built) flow domain, mCommReg-cut.
# spec: map name -> (conversion param, flow-domain map, second_comm flag).
.aux_conv_spec <- list(
  mTechAct2AInp     = list("pTechAct2AInp",     "mvTechAct",      FALSE),
  mTechAct2AOut     = list("pTechAct2AOut",     "mvTechAct",      FALSE),
  mTechCap2AInp     = list("pTechCap2AInp",     "mvTechAInp",      FALSE),
  mTechCap2AOut     = list("pTechCap2AOut",     "mvTechAOut",      FALSE),
  mTechNCap2AInp    = list("pTechNCap2AInp",    "mvTechAInp",      FALSE),
  mTechNCap2AOut    = list("pTechNCap2AOut",    "mvTechAOut",      FALSE),
  # the domain follows the MAIN commodity's side: `cinp*` multiplies an input
  # flow, `cout*` an output flow, whichever aux side the coupling feeds
  mTechCinp2AInp    = list("pTechCinp2AInp",    "mvTechInp",      TRUE),
  mTechCinp2AOut    = list("pTechCinp2AOut",    "mvTechInp",      TRUE),
  mTechCout2AInp    = list("pTechCout2AInp",    "mvTechOut",      TRUE),
  mTechCout2AOut    = list("pTechCout2AOut",    "mvTechOut",      TRUE),
  mStorageStg2AInp  = list("pStorageStg2AInp",  ".storage_aux_proc_AInp",  FALSE),
  mStorageStg2AOut  = list("pStorageStg2AOut",  ".storage_aux_proc_AOut",  FALSE),
  mStorageCinp2AInp = list("pStorageCinp2AInp", ".storage_aux_proc_AInp",  FALSE),
  mStorageCinp2AOut = list("pStorageCinp2AOut", ".storage_aux_proc_AOut",  FALSE),
  mStorageCout2AInp = list("pStorageCout2AInp", ".storage_aux_proc_AInp",  FALSE),
  mStorageCout2AOut = list("pStorageCout2AOut", ".storage_aux_proc_AOut",  FALSE),
  # Per-part capacity couplings. The optional 4th element names the part's
  # capacity DOMAIN: the coupled variable exists only for materialised parts,
  # so rows outside it must be dropped (a solver would index a variable out
  # of its domain). The reservoir's variable always exists (the anchor); the
  # discharger, like the charger, only with data.
  mStorageInpCap2AInp  = list("pStorageInpCap2AInp",  "mvStorageAInp", FALSE, "mStorageInpCap"),
  mStorageInpCap2AOut  = list("pStorageInpCap2AOut",  "mvStorageAOut", FALSE, "mStorageInpCap"),
  mStorageInpNCap2AInp = list("pStorageInpNCap2AInp", "mvStorageAInp", FALSE, "mStorageInpCap"),
  mStorageInpNCap2AOut = list("pStorageInpNCap2AOut", "mvStorageAOut", FALSE, "mStorageInpCap"),
  mStorageStgCap2AInp  = list("pStorageStgCap2AInp",  "mvStorageAInp", FALSE, "mStorageStgCap"),
  mStorageStgCap2AOut  = list("pStorageStgCap2AOut",  "mvStorageAOut", FALSE, "mStorageStgCap"),
  mStorageStgNCap2AInp = list("pStorageStgNCap2AInp", "mvStorageAInp", FALSE, "mStorageStgCap"),
  mStorageStgNCap2AOut = list("pStorageStgNCap2AOut", "mvStorageAOut", FALSE, "mStorageStgCap"),
  mStorageOutCap2AInp  = list("pStorageOutCap2AInp",  "mvStorageAInp", FALSE, "mStorageOutCap"),
  mStorageOutCap2AOut  = list("pStorageOutCap2AOut",  "mvStorageAOut", FALSE, "mStorageOutCap"),
  mStorageOutNCap2AInp = list("pStorageOutNCap2AInp", "mvStorageAInp", FALSE, "mStorageOutNew"),
  mStorageOutNCap2AOut = list("pStorageOutNCap2AOut", "mvStorageAOut", FALSE, "mStorageOutNew"),
  mTechPho2AInp    = list("pTechPho2AInp",    "mvTechAInp",      FALSE),
  mTechRet2AInp    = list("pTechRet2AInp",    "mvTechAInp",      FALSE),
  mTechPho2AOut    = list("pTechPho2AOut",    "mvTechAOut",      FALSE),
  mTechRet2AOut    = list("pTechRet2AOut",    "mvTechAOut",      FALSE),
  mStoragePho2AInp = list("pStoragePho2AInp", "mvStorageAInp",  FALSE),
  mStorageRet2AInp = list("pStorageRet2AInp", "mvStorageAInp",  FALSE),
  mStoragePho2AOut = list("pStoragePho2AOut", "mvStorageAOut",  FALSE),
  mStorageRet2AOut = list("pStorageRet2AOut", "mvStorageAOut",  FALSE)
)
.filter_aux_conv <- function(scen, name, fmp) {
  sp <- .aux_conv_spec[[name]]
  # a flow domain named `.storage_aux_proc_<AInp|AOut>` is computed, not read:
  # the storage flow couplings stay at the storage's own slices
  dom <- if (startsWith(sp[[2]], ".storage_aux_proc_"))
    .storage_aux_proc(scen, sub(".storage_aux_proc_", "", sp[[2]], fixed = TRUE)) else .gds(scen, sp[[2]])
  m <- .aux_conv_map(.gds(scen, sp[[1]]), dom, second_comm = sp[[3]])
  # A conversion coefficient lives at the PROCESS's cell: the equation reads
  # `pTechCap2AInp(tech, comm, region, ...)` at the region its capacity and
  # activity variables sit in. A coarse process's flow domains sit at the
  # commodity's finer regions, so lift the materialised rows back up. Both
  # steps are no-ops without a coarse process.
  key <- if (startsWith(name, "mStorage")) "stg" else "tech"
  m <- .filt_cr_or_beneath(scen, m, key)
  m <- .lift_flow_to_proc_region(scen, m, key)
  # A per-part coupling can only fire where that part's capacity variable
  # exists; a declared coefficient on an unpriced part is dropped with a
  # warning rather than emitted (the solver would index the variable out of
  # its domain -- and silence here would hide a costless coupling). The part
  # capacity domains are keyed at the storage's own region, so this runs AFTER
  # the lift: against the unlifted rows it would drop every coupling of a
  # coarse storage.
  if (length(sp) >= 4L && !is.null(m) && nrow(m) > 0) {
    req <- .gds(scen, sp[[4]])
    n0 <- nrow(m)
    m <- if (is.null(req) || !nrow(req)) m[0, , drop = FALSE] else
      dplyr::semi_join(m, as.data.frame(req), by = c("stg", "region", "year"))
    if (nrow(m) < n0) {
      warning("Aux coupling ", sp[[1]], ": ", n0 - nrow(m), " row(s) dropped ",
              "-- the coupled part has no capacity variable there (part not ",
              "priced or bounded).", call. = FALSE)
    }
  }
  .set_map(scen, name, m, fmp)
}

# The reachability cut for an aux coupling: the commodity must exist where the
# row sits, OR anywhere beneath it. A coarse process's coupling row is keyed at
# the process's own region while the aux commodity is balanced in the finer
# cells below, so the plain (comm, region) test would drop every such row and
# the coupling would vanish without a word -- the term's `$` guard fails and a
# multiplicative coefficient silently reads zero.
#' @noRd
.filt_cr_or_beneath <- function(scen, df, key) {
  if (is.null(df) || nrow(df) == 0) return(df)
  df <- as.data.frame(df)
  here <- .filt_cr(scen, df)
  ag <- .flow_region_agg(scen)
  if (is.null(ag) || nrow(ag) == 0) return(here)
  below_keys <- unique(data.frame(ag$process, ag$comm, ag$region,
                                  stringsAsFactors = FALSE))
  names(below_keys) <- c(key, "comm", "region")
  if (!all(names(below_keys) %in% names(df))) return(here)
  below <- dplyr::semi_join(df, below_keys, by = c(key, "comm", "region"))
  unique(dplyr::bind_rows(here, below))
}
map_mTechAct2AInp     <- function(scen, fmp) .filter_aux_conv(scen, "mTechAct2AInp", fmp)
map_mTechAct2AOut     <- function(scen, fmp) .filter_aux_conv(scen, "mTechAct2AOut", fmp)
map_mTechCap2AInp     <- function(scen, fmp) .filter_aux_conv(scen, "mTechCap2AInp", fmp)
map_mTechCap2AOut     <- function(scen, fmp) .filter_aux_conv(scen, "mTechCap2AOut", fmp)
map_mTechNCap2AInp    <- function(scen, fmp) .filter_aux_conv(scen, "mTechNCap2AInp", fmp)
map_mTechNCap2AOut    <- function(scen, fmp) .filter_aux_conv(scen, "mTechNCap2AOut", fmp)
map_mTechCinp2AInp    <- function(scen, fmp) .filter_aux_conv(scen, "mTechCinp2AInp", fmp)
map_mTechCinp2AOut    <- function(scen, fmp) .filter_aux_conv(scen, "mTechCinp2AOut", fmp)
map_mTechCout2AInp    <- function(scen, fmp) .filter_aux_conv(scen, "mTechCout2AInp", fmp)
map_mTechCout2AOut    <- function(scen, fmp) .filter_aux_conv(scen, "mTechCout2AOut", fmp)
map_mStorageStg2AInp  <- function(scen, fmp) .filter_aux_conv(scen, "mStorageStg2AInp", fmp)
map_mStorageStg2AOut  <- function(scen, fmp) .filter_aux_conv(scen, "mStorageStg2AOut", fmp)
map_mStorageCinp2AInp <- function(scen, fmp) .filter_aux_conv(scen, "mStorageCinp2AInp", fmp)
map_mStorageCinp2AOut <- function(scen, fmp) .filter_aux_conv(scen, "mStorageCinp2AOut", fmp)
map_mStorageCout2AInp <- function(scen, fmp) .filter_aux_conv(scen, "mStorageCout2AInp", fmp)
map_mStorageCout2AOut <- function(scen, fmp) .filter_aux_conv(scen, "mStorageCout2AOut", fmp)
map_mStorageOutCap2AInp  <- function(scen, fmp) .filter_aux_conv(scen, "mStorageOutCap2AInp", fmp)
map_mStorageOutCap2AOut  <- function(scen, fmp) .filter_aux_conv(scen, "mStorageOutCap2AOut", fmp)
map_mStorageOutNCap2AInp <- function(scen, fmp) .filter_aux_conv(scen, "mStorageOutNCap2AInp", fmp)
map_mStorageOutNCap2AOut <- function(scen, fmp) .filter_aux_conv(scen, "mStorageOutNCap2AOut", fmp)
map_mStorageInpCap2AInp  <- function(scen, fmp) .filter_aux_conv(scen, "mStorageInpCap2AInp", fmp)
map_mStorageInpCap2AOut  <- function(scen, fmp) .filter_aux_conv(scen, "mStorageInpCap2AOut", fmp)
map_mStorageInpNCap2AInp <- function(scen, fmp) .filter_aux_conv(scen, "mStorageInpNCap2AInp", fmp)
map_mStorageInpNCap2AOut <- function(scen, fmp) .filter_aux_conv(scen, "mStorageInpNCap2AOut", fmp)
map_mStorageStgCap2AInp  <- function(scen, fmp) .filter_aux_conv(scen, "mStorageStgCap2AInp", fmp)
map_mStorageStgCap2AOut  <- function(scen, fmp) .filter_aux_conv(scen, "mStorageStgCap2AOut", fmp)
map_mStorageStgNCap2AInp <- function(scen, fmp) .filter_aux_conv(scen, "mStorageStgNCap2AInp", fmp)
map_mStorageStgNCap2AOut <- function(scen, fmp) .filter_aux_conv(scen, "mStorageStgNCap2AOut", fmp)
map_mTechPho2AInp         <- function(scen, fmp) .filter_aux_conv(scen, "mTechPho2AInp", fmp)
map_mTechPho2AOut         <- function(scen, fmp) .filter_aux_conv(scen, "mTechPho2AOut", fmp)
map_mTechRet2AInp         <- function(scen, fmp) .filter_aux_conv(scen, "mTechRet2AInp", fmp)
map_mTechRet2AOut         <- function(scen, fmp) .filter_aux_conv(scen, "mTechRet2AOut", fmp)
map_mStoragePho2AInp      <- function(scen, fmp) .filter_aux_conv(scen, "mStoragePho2AInp", fmp)
map_mStoragePho2AOut      <- function(scen, fmp) .filter_aux_conv(scen, "mStoragePho2AOut", fmp)
map_mStorageRet2AInp      <- function(scen, fmp) .filter_aux_conv(scen, "mStorageRet2AInp", fmp)
map_mStorageRet2AOut      <- function(scen, fmp) .filter_aux_conv(scen, "mStorageRet2AOut", fmp)

# -- dummy import / export slack domains ----------------------------------- #
# (comm, region, year, timeslice) tuples with a finite dummy-slack cost (default Inf
# -> empty), mCommReg-restricted.
.filter_dummy <- function(scen, param, name, fmp) {
  d <- .gds(scen, param)
  if (is.null(d)) return(scen)
  d <- d[!is.na(d$value) & is.finite(d$value), , drop = FALSE]
  if (nrow(d) == 0) return(scen)
  d <- d[, intersect(c("comm", "region", "year", "timeslice"), colnames(d)),
         drop = FALSE]
  .set_map(scen, name, .filt_cr(scen, .reduce_dup(d)), fmp)
}
# mDummy*Cost (value-recipe sibling): project the dummy flow domain onto the
# cost param's dims. Built here as a side-effect (recipe_value skips it).
.cost_sect <- function(scen, src_nm, nm, fmp) {
  d <- .gds(scen, src_nm); p <- scen@modInp@parameters[[nm]]
  if (is.null(d) || is.null(p)) return(scen)
  .set_map(scen, nm, .reduce_sect(d, p@dimSets), fmp)
}
map_mDummyImport <- function(scen, fmp) {
  scen <- .filter_dummy(scen, "pDummyImportCost", "mDummyImport", fmp)
  .cost_sect(scen, "mDummyImport", "mDummyImportCost", fmp)
}
map_mDummyExport <- function(scen, fmp) {
  scen <- .filter_dummy(scen, "pDummyExportCost", "mDummyExport", fmp)
  .cost_sect(scen, "mDummyExport", "mDummyExportCost", fmp)
}

# -- emission-fuel domains -------------------------------------------------- #
# Links each technology's input commodity (commp) to the emission commodity it
# generates (comm) via pEmissionFactor; only an input with a non-zero combustion
# coeff (pTechEmisComm, default 0) burns; a negative one removes the emission. Builds mTechEmsFuel (membership-tagged, produced here) and its
# aggregate mEmsFuelTot. Registered under mEmsFuelTot; mTechEmsFuel is its
# side-effect (matches the legacy `if mEmsFuelTot %in% want` block).
map_mEmsFuelTot <- function(scen, fmp) {
  effac     <- .gds(scen, "pEmissionFactor")
  mvTechInp <- .gds(scen, "mvTechInp")
  if (is.null(mvTechInp) || is.null(effac)) return(scen)
  effac <- .reduce_dup(effac[!is.na(effac$value) & effac$value != 0, , drop = FALSE])
  if (nrow(effac) == 0) return(scen)
  ti <- dplyr::rename(mvTechInp, commp = "comm")   # input fuel -> commp for join
  emis <- .gds(scen, "pTechEmisComm")
  if (is.null(emis)) return(scen)
  burnt <- emis[!is.na(emis$value) & emis$value != 0, c("tech", "comm"), drop = FALSE]
  if (nrow(burnt) == 0) return(scen)
  burnt <- dplyr::distinct(dplyr::rename(burnt, commp = "comm"))
  ti <- dplyr::semi_join(ti, burnt, by = c("tech", "commp"))
  ems  <- merge0(effac, ti, by = "commp")
  keep <- intersect(c("tech", "comm", "commp", "region", "year", "timeslice"),
                    colnames(ems))
  .check_emission_frames(scen, as.data.frame(ems)[, keep, drop = FALSE])
  # an emission belongs to the plant's own region, as its fuel input does:
  # reachability within the emission commodity's balancing cell, not mCommReg's
  # own regions (CO2 balanced at the nation is in mCommReg at the nation only,
  # which dropped every sub-region plant's emissions)
  ems <- .filt_cr(scen, as.data.frame(ems)[, keep, drop = FALSE], reach = TRUE)
  if (is.null(ems) || nrow(ems) == 0) return(scen)
  scen <- .set_map(scen, "mTechEmsFuel",
                   dplyr::rename(dplyr::distinct(ems), comm.1 = "commp"), fmp)
  tot <- .reduce_total_map(.reduce_sect(ems, c("comm", "region", "year", "timeslice")),
                           .gds(scen, "mCommTimesliceOrParent"))
  .set_map(scen, "mEmsFuelTot", tot, fmp)
}

# An emission lands where its fuel is burnt. At a region or a timeslice coarser
# than the ones the emission is balanced at it would have to be split, and
# unsplit it enters no balance: no tax and no limit would count it.
#' @noRd
.check_emission_frames <- function(scen, ems) {
  cal <- scen@settings@calendar
  h <- .scen_geo_hierarchy(scen)
  tanc <- as.data.frame(cal@timeslice_ancestry)
  axes <- list(
    timeframe = list(
      col = "timeslice", own = .gds(scen, "mCommTimeslice"), levels = cal@timeframes,
      anc = data.frame(child = as.character(tanc$child),
                       parent = as.character(tanc$parent))),
    geoframe = list(
      col = "region", own = .gds(scen, "mCommRegion"), levels = h$members,
      anc = if (!is.null(h)) {
        ranc <- .region_ancestry(scen)
        data.frame(child = as.character(ranc$regionp),
                   parent = as.character(ranc$region))
      }))
  level <- function(x, levels) {
    hit <- vapply(levels, function(z) x %in% as.character(z), logical(1))
    if (any(hit)) names(levels)[hit][1] else x
  }
  for (slot in names(axes)) {
    ax <- axes[[slot]]
    if (NROW(ax$own) == 0 || NROW(ax$anc) == 0) next
    own <- data.frame(comm = as.character(ax$own$comm),
                      cell = as.character(ax$own[[ax$col]]))
    cells <- unique(data.frame(comm = as.character(ems$comm),
                               cell = as.character(ems[[ax$col]])))
    # cells above the emission's own ones
    above <- merge(own[own$comm %in% cells$comm, ], ax$anc,
                   by.x = "cell", by.y = "child")
    above <- unique(data.frame(comm = above$comm, cell = above$parent,
                               child = above$cell))
    above <- above[!duplicated(above[, c("comm", "cell")]), , drop = FALSE]
    above <- dplyr::anti_join(above, own, by = c("comm", "cell"))
    bad <- dplyr::inner_join(cells, above, by = c("comm", "cell"))
    if (nrow(bad) == 0) next
    who <- unique(data.frame(tech = as.character(ems$tech),
                             comm = as.character(ems$comm),
                             cell = as.character(ems[[ax$col]])))
    who <- dplyr::inner_join(who, bad, by = c("comm", "cell"))
    who$at <- vapply(who$cell, level, character(1), ax$levels)
    who$own <- vapply(who$child, level, character(1), ax$levels)
    who <- who[!duplicated(who[, c("tech", "comm", "at")]), , drop = FALSE]
    n <- nrow(who)
    who <- utils::head(who, 5)
    stop("Emissions at a ", slot, " coarser than the one they are balanced at ",
         "would enter no balance:\n   ",
         paste(sprintf('%s emits "%s" at %s, balanced by %s', who$tech, who$comm,
                       ifelse(who$cell == who$at, who$cell,
                              paste0(who$cell, " (", who$at, ")")), who$own),
               collapse = "\n   "),
         if (n > 5) paste0("\n   ... ", n - 5, " more") else "",
         "\nSet the `", slot, "` of the emission to that of the process, or ",
         "coarser: ", paste(unique(sprintf('newCommodity("%s", %s = "%s")',
                                           who$comm, slot, who$at)),
                            collapse = ", "), ".", call. = FALSE)
  }
  invisible(NULL)
}

# -- supply availability upper-bound domain -------------------------------- #
# mSupAvaUp: restrict mSupAva to (sup,comm,region,year) keys with a finite
# non-default upper bound. The lower-bound sibling meqSupAvaLo is a constraint
# map sharing this derivation; it is emitted here as a side-effect (recipe_constraint
# skips it).
map_mSupAvaUp <- function(scen, fmp) {
  # a supply with a weather lower bound and no `ava.lo`: ava.lo = 1 over its
  # domain, so the weather bound binds (see .weather_lo_default)
  scen <- .weather_lo_default(scen, "mSupWeatherLo", "pSupAva", "mSupAva", "sup")
  mSupAva <- .gds(scen, "mSupAva"); pSupAva <- .gds(scen, "pSupAva")
  if (is.null(mSupAva) || is.null(pSupAva)) return(scen)
  sk <- intersect(c("sup", "comm", "region", "year"), colnames(pSupAva))
  # The non-default test is per BOUND TYPE: `up` defaults to Inf, `lo` to 0
  # (`mapping-builders.R` spells the same rule for the generic recipes). Testing
  # `value != 0` on the UP bound dropped a declared `ava.up = 0` -- the most
  # binding ceiling there is -- so `eqSupAvaUp` was never generated for that
  # cell and the supply solved as unbounded.
  up <- unique(pSupAva[pSupAva$type == "up" & !is.na(pSupAva$value) &
                         is.finite(pSupAva$value),
                       sk, drop = FALSE])
  if (nrow(up) > 0) {
    scen <- .set_map(scen, "mSupAvaUp",
             .filt_cr(scen, .reduce_dup(.fold_join(mSupAva, up))), fmp)
  }
  # meqSupAvaLo (constraint-recipe sibling): same derivation, lower-bound keys.
  # Here `value != 0` IS the non-default test, because 0 is the `lo` default.
  lo <- unique(pSupAva[pSupAva$type == "lo" & !is.na(pSupAva$value) &
                         pSupAva$value != 0, sk, drop = FALSE])
  if (nrow(lo) > 0) {
    scen <- .set_map(scen, "meqSupAvaLo",
             .filt_cr(scen, .reduce_dup(.fold_join(mSupAva, lo))), fmp)
  }
  scen
}

# -- import / export row flow domains -------------------------------------- #
# .io_row_maps returns {row, up, lo, cumup}; map_m*Row persists row + the lo/cumup
# constraint siblings (meq*RowLo, m*RowCumUp) as side-effects, map_m*RowUp the up.
# The model's regions PLUS the coarse geoscale cells (`sets$region`): an import
# or export of a commodity balanced at a coarse level sits at that level, which
# the finest regions alone cannot express. `.filt_comm_level()` then keeps each
# row at its commodity's own level only.
.row_regions <- function(scen) {
  unique(c(as.character(scen@settings@region), as.character(scen@modInp@sets[["region"]])))
}
.filter_row_bundle <- function(scen, key, timeslice_m, comm_m, prow, pres) {
  .io_row_maps(key, .gds(scen, timeslice_m), .gds(scen, comm_m),
               .gds(scen, prow), .gds(scen, pres),
               .row_regions(scen),
               .lp_years(scen@settings@horizon))
}
# m*RowCost (value-recipe sibling): unique (key, region, year) of the row flow
# domain, intersected with the model's region x year grid (recipe_value skips it).
.cost_row <- function(scen, src_nm, nm, fmp) {
  d <- .gds(scen, src_nm); p <- scen@modInp@parameters[[nm]]
  regions    <- .row_regions(scen)
  milestones <- .lp_years(scen@settings@horizon)
  if (is.null(d) || is.null(p) ||
      length(regions) == 0 || length(milestones) == 0) return(scen)
  dregionyear <- expand.grid(region = regions, year = as.integer(milestones),
                             stringsAsFactors = FALSE)
  x <- .reduce_sect(d, p@dimSets)
  .set_map(scen, nm, as.data.frame(merge0(x, dregionyear)), fmp)
}
# Imports and exports have no aggregation path of their own: their rows exist
# only at the commodity's BALANCING level (mCommRegion). Without this, a coarse
# commodity that is also produced in sub-regions (electricity from NUTS3 plants
# under a NUTS0 balance) got an import row in every sub-region -- unpriced, as
# the price is declared at the coarse region, so unserved load became free
# there and the model stopped generating. No geoscale: no mCommRegion, no-op.
.filt_comm_level <- function(scen, df) {
  if (is.null(df) || nrow(df) == 0) return(df)
  cr <- .gds(scen, "mCommRegion")
  if (is.null(cr) || nrow(cr) == 0) return(df)
  as.data.frame(dplyr::semi_join(as.data.frame(df),
                                 as.data.frame(cr)[, c("comm", "region")],
                                 by = c("comm", "region")))
}

# An import or export with a populated `@region` exists only there (the uniform
# scope rule of get_process_region()); an empty `@region` means every region.
# The row domain is built over all regions, so the scope is applied here: rows of
# a scoped object outside its `@region` are dropped. Without it an import declared
# for one region was open in every other region of the same balancing level.
.filt_io_span <- function(scen, df, class, key) {
  if (is.null(df) || nrow(df) == 0) return(df)
  span <- apply_to_scenario_data(
    scen = scen, classes = class, as_list = TRUE,
    func = function(obj) {
      regs <- unique(as.character(obj@region))
      regs <- regs[!is.na(regs) & nzchar(regs)]
      if (length(regs) == 0) return(list())
      out <- list()
      out[[obj@name]] <- stats::setNames(
        data.frame(obj@name, regs, stringsAsFactors = FALSE), c(key, "region"))
      out
    }
  )
  if (length(span) == 0) return(df)
  span <- dplyr::bind_rows(span)
  df <- as.data.frame(df)
  scoped <- df[[key]] %in% span[[key]]
  keep <- !scoped |
    paste(df[[key]], df$region) %in% paste(span[[key]], span$region)
  df[keep, , drop = FALSE]
}

# map_mImportRow / map_mExportRow build the row domain AND its constraint-recipe
# siblings (meq*RowLo, m*RowCumUp) and value-recipe cost (m*RowCost). The lo/cumup
# maps share .io_row_maps; cumup is NOT mCommReg-filtered (legacy parity).
map_mImportRow <- function(scen, fmp) {
  b <- .filter_row_bundle(scen, "imp", "mImpTimeslice", "mImpComm",
                          "pImportRow", "pImportRowRes")
  scen <- .set_map(scen, "mImportRow", .filt_io_span(scen, .filt_comm_level(scen, .filt_cr(scen, b$row)), "import", "imp"), fmp)
  scen <- .set_map(scen, "meqImportRowLo", .filt_io_span(scen, .filt_comm_level(scen, .filt_cr(scen, b$lo)), "import", "imp"), fmp)
  scen <- .set_map(scen, "mImportRowCumUp", b$cumup, fmp)
  .cost_row(scen, "mImportRow", "mImportRowCost", fmp)
}
map_mImportRowUp <- function(scen, fmp)
  .set_map(scen, "mImportRowUp",
           .filt_io_span(scen, .filt_comm_level(scen, .filt_cr(scen, .filter_row_bundle(scen, "imp", "mImpTimeslice", "mImpComm",
                                             "pImportRow", "pImportRowRes")$up)), "import", "imp"), fmp)
map_mExportRow <- function(scen, fmp) {
  b <- .filter_row_bundle(scen, "expp", "mExpTimeslice", "mExpComm",
                          "pExportRow", "pExportRowRes")
  scen <- .set_map(scen, "mExportRow", .filt_io_span(scen, .filt_comm_level(scen, .filt_cr(scen, b$row)), "export", "expp"), fmp)
  scen <- .set_map(scen, "meqExportRowLo", .filt_io_span(scen, .filt_comm_level(scen, .filt_cr(scen, b$lo)), "export", "expp"), fmp)
  scen <- .set_map(scen, "mExportRowCumUp", b$cumup, fmp)
  .cost_row(scen, "mExportRow", "mExportRowCost", fmp)
}
map_mExportRowUp <- function(scen, fmp)
  .set_map(scen, "mExportRowUp",
           .filt_io_span(scen, .filt_comm_level(scen, .filt_cr(scen, .filter_row_bundle(scen, "expp", "mExpTimeslice", "mExpComm",
                                             "pExportRow", "pExportRowRes")$up)), "export", "expp"), fmp)

# -- inter-regional trade flow domains (mTradeIr family) ------------------- #
# Faithful port of the recipe_filter trade block (mapping_engine.R L1295-1438).
# mTradeIr = per-trade routes x timeslices x years; the year domain is always the
# trade's operation span (mTradeSpan) -- a trade must not carry flow outside the
# window it declares. (This used to fall back to all milestones when the removed
# `capacityVariable` slot was FALSE, which made the domain LARGER, contrary to
# that slot's stated purpose.) Each trade's routes come straight from the object
# (apply_to_scenario_data); every downstream map reads mTradeIr back from scen.

.trade_route_info <- function(scen) {
  apply_to_scenario_data(
    scen = scen, classes = "trade", as_list = TRUE,
    func = function(x) {
      rt <- x@routes
      if (is.null(rt) || nrow(rt) == 0) return(list())
      o <- list()
      o[[x@name]] <- list(
        routes = data.frame(
          trade = x@name, src = as.character(rt$src),
          dst = as.character(rt$dst), stringsAsFactors = FALSE))
      o
    })
}

# mImportIrCost / mExportIrCost: trade flow domain with the destination / source
# region renamed to `region`, projected onto the param's dims and intersected
# with the model's region x year grid. Value-recipe maps built here (recipe_value
# runs before filter, so the source map is absent there; recipe_value skips them).
.trade_ir_cost <- function(scen, ren_from, nm, fmp) {
  mti <- .gds(scen, "mTradeIr")
  p <- scen@modInp@parameters[[nm]]
  regions    <- as.character(scen@settings@region)
  milestones <- .lp_years(scen@settings@horizon)
  if (is.null(mti) || is.null(p) ||
      length(regions) == 0 || length(milestones) == 0) return(scen)
  dregionyear <- expand.grid(region = regions, year = as.integer(milestones),
                             stringsAsFactors = FALSE)
  names(mti)[names(mti) == ren_from] <- "region"
  keep <- intersect(p@dimSets, colnames(mti))
  x <- .reduce_sect(mti[, keep, drop = FALSE])
  .set_map(scen, nm, as.data.frame(merge0(x, dregionyear)), fmp)
}

map_mTradeIr <- function(scen, fmp) {
  trade_info <- .trade_route_info(scen)
  if (length(trade_info) == 0) return(scen)
  # mTradeRoutes (constraint-recipe intermediate): the per-trade (src, dst)
  # pairs. Built here because the inter-regional flow maps below depend on it AND
  # fold_parameters() reads it to fold the trade aux-coefficient params.
  # recipe_constraint skips it (.constraint_maps_built_elsewhere).
  routes_all <- do.call(rbind, lapply(trade_info, `[[`, "routes"))
  rownames(routes_all) <- NULL
  scen <- .set_map(scen, "mTradeRoutes", .reduce_dup(routes_all), fmp)
  trade_timeslice <- .gds(scen, "mTradeTimeslice")
  trade_span  <- .gds(scen, "mTradeSpan")
  milestones  <- .lp_years(scen@settings@horizon)
  if (is.null(trade_timeslice)) return(scen)
  ir_pieces <- list()
  for (nm in names(trade_info)) {
    rt <- trade_info[[nm]]$routes
    sl <- trade_timeslice[trade_timeslice$trade == nm, , drop = FALSE]
    if (nrow(sl) == 0) next
    base <- as.data.frame(merge0(rt, sl))      # trade, src, dst, timeslice
    yrs <- if (!is.null(trade_span)) {
      trade_span$year[trade_span$trade == nm]
    } else {
      milestones
    }
    if (length(yrs) == 0) next
    ir_pieces[[nm]] <- as.data.frame(
      merge0(base, data.frame(year = as.integer(yrs))))
  }
  if (length(ir_pieces) == 0) return(scen)
  mTradeIr <- .reduce_dup(do.call(rbind, ir_pieces))
  mTradeIr <- mTradeIr[, c("trade", "src", "dst", "year", "timeslice"),
                       drop = FALSE]
  # a capacity variant has no flow: its base carries it
  pv <- scen@modInp@sets$variant
  if (!is.null(pv) && "carrier" %in% names(pv)) {
    mTradeIr <- mTradeIr[!mTradeIr$trade %in% pv$name[!is.na(pv$carrier)], , drop = FALSE]
  }
  scen <- .set_map(scen, "mTradeIr", mTradeIr, fmp)
  # value-recipe cost siblings (read mTradeIr back from scen)
  scen <- .trade_ir_cost(scen, "dst", "mImportIrCost", fmp)
  scen <- .trade_ir_cost(scen, "src", "mExportIrCost", fmp)
  scen
}

# mvTradeIr: mTradeIr tagged with the traded commodity (via mTradeComm).
map_mvTradeIr <- function(scen, fmp) {
  mTradeIr <- .gds(scen, "mTradeIr"); trade_comm <- .gds(scen, "mTradeComm")
  if (is.null(mTradeIr) || is.null(trade_comm)) return(scen)
  mv <- as.data.frame(merge0(mTradeIr, trade_comm))
  mv <- mv[, c("trade", "comm", "src", "dst", "year", "timeslice"), drop = FALSE]
  .set_map(scen, "mvTradeIr", mv, fmp)
}

# membership: mTradeIrAInp / mTradeIrAOut (trade, comm) = the aux commodities
# with a non-zero src/dst conversion coefficient for the direction.
.trade_nz_trade_comm <- function(p) {
  if (is.null(p)) return(NULL)
  p <- as.data.frame(p)
  p <- p[!is.na(p$value) & p$value != 0, , drop = FALSE]
  if (nrow(p) == 0) return(NULL)
  .reduce_dup(p[, c("trade", "acomm"), drop = FALSE])
}
.trade_aux_membership <- function(scen, name, ps, fmp) {
  m <- .reduce_dup(do.call(rbind, lapply(ps,
                   function(pn) .trade_nz_trade_comm(.gds(scen, pn)))))
  if (is.null(m) || nrow(m) == 0) return(scen)
  names(m)[names(m) == "acomm"] <- "comm"
  .set_map(scen, name, m, fmp)
}
map_mTradeIrAInp <- function(scen, fmp)
  .trade_aux_membership(scen, "mTradeIrAInp",
                        c("pTradeIrCsrc2Ainp", "pTradeIrCdst2Ainp",
                          "pTradeNCap2AInp", "pTradePho2AInp", "pTradeRet2AInp"),
                        fmp)
map_mTradeIrAOut <- function(scen, fmp)
  .trade_aux_membership(scen, "mTradeIrAOut",
                        c("pTradeIrCsrc2Aout", "pTradeIrCdst2Aout",
                          "pTradeNCap2AOut", "pTradePho2AOut", "pTradeRet2AOut"),
                        fmp)

# per-route aux-coefficient domains: project the interpolated coefficient param
# onto mTradeIr (.trade_aux_derived). Empty -> NULL -> no-op.
map_mTradeIrCsrc2Ainp <- function(scen, fmp)
  .set_map(scen, "mTradeIrCsrc2Ainp",
           .trade_aux_derived(.gds(scen, "pTradeIrCsrc2Ainp"),
                              .gds(scen, "mTradeIr")), fmp)
map_mTradeIrCdst2Ainp <- function(scen, fmp)
  .set_map(scen, "mTradeIrCdst2Ainp",
           .trade_aux_derived(.gds(scen, "pTradeIrCdst2Ainp"),
                              .gds(scen, "mTradeIr")), fmp)
map_mTradeIrCsrc2Aout <- function(scen, fmp)
  .set_map(scen, "mTradeIrCsrc2Aout",
           .trade_aux_derived(.gds(scen, "pTradeIrCsrc2Aout"),
                              .gds(scen, "mTradeIr")), fmp)
map_mTradeIrCdst2Aout <- function(scen, fmp)
  .set_map(scen, "mTradeIrCdst2Aout",
           .trade_aux_derived(.gds(scen, "pTradeIrCdst2Aout"),
                              .gds(scen, "mTradeIr")), fmp)

# region projection of a per-route coefficient map (src/dst -> region).
.trade_proj_region <- function(m, dim_col) {
  if (is.null(m) || nrow(m) == 0) return(NULL)
  a <- .reduce_dup(m[, c("trade", "comm", dim_col, "year", "timeslice"),
                     drop = FALSE])
  names(a)[names(a) == dim_col] <- "region"
  a
}
# cells a capacity link (new capacity, end of life, early retirement) charges:
# the region the row names, wherever the coefficient is not zero. A year or a
# timeslice the row leaves open is every year the trade spans and every slice
# of the auxiliary commodity.
.trade_cap_aux_cells <- function(scen, ps) {
  span <- .gds(scen, "mTradeSpan")
  ctp <- .gds(scen, "mCommTimesliceOrParent")
  if (is.null(span) || is.null(ctp)) return(NULL)
  slices <- .reduce_dup(as.data.frame(ctp)[, c("comm", "timeslice"), drop = FALSE])
  .reduce_dup(do.call(rbind, lapply(ps, function(pn) {
    p <- .gds(scen, pn)
    if (is.null(p)) return(NULL)
    p <- as.data.frame(p)
    p <- p[!is.na(p$value) & p$value != 0 & !is.na(p$region), , drop = FALSE]
    if (nrow(p) == 0) return(NULL)
    a <- p[, c("trade", "acomm", "region", "year", "timeslice"), drop = FALSE]
    names(a)[names(a) == "acomm"] <- "comm"
    open <- vapply(a, function(col) {
      inherits(col, "vctrs_unspecified") || all(is.na(col))
    }, logical(1))
    a <- .reduce_dup(a[, !open, drop = FALSE])
    a <- merge0(a, as.data.frame(span)[, c("trade", "year"), drop = FALSE])
    a <- as.data.frame(merge0(a, slices))
    a[, c("trade", "comm", "region", "year", "timeslice"), drop = FALSE]
  })))
}
map_mvTradeIrAInp <- function(scen, fmp) {
  mv <- .reduce_dup(do.call(rbind, list(
    .trade_proj_region(.gds(scen, "mTradeIrCsrc2Ainp"), "src"),
    .trade_proj_region(.gds(scen, "mTradeIrCdst2Ainp"), "dst"),
    .filt_cr(scen, .trade_cap_aux_cells(scen,
      c("pTradeNCap2AInp", "pTradePho2AInp", "pTradeRet2AInp"))))))
  .set_map(scen, "mvTradeIrAInp", mv, fmp)
}
map_mvTradeIrAOut <- function(scen, fmp) {
  mv <- .reduce_dup(do.call(rbind, list(
    .trade_proj_region(.gds(scen, "mTradeIrCsrc2Aout"), "src"),
    .trade_proj_region(.gds(scen, "mTradeIrCdst2Aout"), "dst"),
    .filt_cr(scen, .trade_cap_aux_cells(scen,
      c("pTradeNCap2AOut", "pTradePho2AOut", "pTradeRet2AOut"))))))
  .set_map(scen, "mvTradeIrAOut", mv, fmp)
}

# inter-regional trade aux totals: reduce to the commodity's native timeslice.
.trade_aux_tot <- function(scen, src, name, fmp) {
  mv <- .gds(scen, src)
  if (is.null(mv)) return(scen)
  .set_map(scen, name,
           .reduce_total_map(.reduce_sect(mv, c("comm", "region", "year",
                                                "timeslice")),
                             .gds(scen, "mCommTimesliceOrParent")), fmp)
}
map_mvTradeIrAInpTot <- function(scen, fmp)
  .trade_aux_tot(scen, "mvTradeIrAInp", "mvTradeIrAInpTot", fmp)
map_mvTradeIrAOutTot <- function(scen, fmp)
  .trade_aux_tot(scen, "mvTradeIrAOut", "mvTradeIrAOutTot", fmp)

# -- aggregate commodity domains ------------------------------------------- #
# mAggregateFactor: (comm, comm.1) linking each aggregate commodity to its
# component commodity (pAggregateFactor value != 0).
map_mAggregateFactor <- function(scen, fmp) {
  agg <- .gds(scen, "pAggregateFactor")
  if (is.null(agg)) return(scen)
  agg <- agg[!is.na(agg$value) & agg$value != 0, , drop = FALSE]
  if (nrow(agg) == 0) return(scen)
  af <- dplyr::distinct(dplyr::rename(
    agg[, c("comm", "commp"), drop = FALSE], comm.1 = "commp"))
  .set_map(scen, "mAggregateFactor", af, fmp)
}

# mAggOut: aggregate-output total = aggregate commodities x year x the regions
# and timeslices of the aggregate's OWN geoframe and timeframe. The equation
# reads `vOutTot` of a member there, which holds the sum of its finer regions
# and timeslices; the totals above come from `eqOutTot`, as for any commodity.
map_mAggOut <- function(scen, fmp) {
  agg <- .gds(scen, "pAggregateFactor"); comm_timeslice <- .gds(scen, "mCommTimeslice")
  regions    <- as.character(scen@settings@region)
  milestones <- .lp_years(scen@settings@horizon)
  if (is.null(agg) || is.null(comm_timeslice) ||
      length(regions) == 0 || length(milestones) == 0) return(scen)
  # empty without a geoscale: every commodity is then balanced in each region
  comm_region <- .gds(scen, "mCommRegion")
  .check_aggregate_frames(scen, agg, comm_timeslice, comm_region)
  a <- .reduce_sect(agg, "comm")
  if (is.null(comm_region) || nrow(as.data.frame(comm_region)) == 0) {
    a <- merge0(a, data.frame(region = regions, stringsAsFactors = FALSE))
  } else {
    a <- merge0(as.data.frame(a), as.data.frame(comm_region), by = "comm")
  }
  a <- merge0(as.data.frame(a), data.frame(year = milestones))
  a <- merge0(as.data.frame(a), as.data.frame(comm_timeslice), by = "comm")
  .set_map(scen, "mAggOut",
           .reduce_dup(as.data.frame(a)[, c("comm", "region", "year", "timeslice")]),
           fmp)
}

# An aggregate adds up its members at its own level, in time and in space, so a
# member balanced at a coarser one would have to be split.
#' @noRd
.check_aggregate_frames <- function(scen, agg, comm_timeslice, comm_region) {
  agg <- as.data.frame(agg)
  agg <- agg[!is.na(agg$value) & agg$value != 0, , drop = FALSE]
  cal <- scen@settings@calendar
  anc <- as.data.frame(cal@timeslice_ancestry)
  .stop_finer_aggregate(
    agg, comm_timeslice, "timeslice",
    data.frame(parent = as.character(anc$parent), child = as.character(anc$child)),
    cal@timeframes, "timeframe")
  if (is.null(comm_region) || nrow(as.data.frame(comm_region)) == 0) {
    return(invisible(NULL))
  }
  anc <- .region_ancestry(scen)
  .stop_finer_aggregate(
    agg, comm_region, "region",
    data.frame(parent = as.character(anc$region), child = as.character(anc$regionp)),
    .scen_geo_hierarchy(scen)$members, "geoframe")
}

# `own`: (comm, `col`) members each commodity is balanced in; `anc`: every
# (parent, child) pair of them; `levels`: the members of each level, by name.
#' @noRd
.stop_finer_aggregate <- function(agg, own, col, anc, levels, slot) {
  own <- as.data.frame(own)
  own <- lapply(split(as.character(own[[col]]), as.character(own$comm)), unique)
  level <- function(x) {
    hit <- vapply(levels, function(z) all(x %in% as.character(z)), logical(1))
    if (any(hit)) names(levels)[hit][1] else paste(utils::head(x, 3), collapse = ", ")
  }
  bad <- character()
  for (i in seq_len(nrow(agg))) {
    total <- own[[as.character(agg$comm[i])]]
    member <- own[[as.character(agg$commp[i])]]
    if (length(total) &&
        length(setdiff(member, c(total, anc$child[anc$parent %in% total])))) {
      bad <- c(bad, sprintf('"%s" (%s) adds up "%s" (%s)', agg$comm[i],
                            level(total), agg$commp[i], level(member)))
    }
  }
  if (length(bad)) {
    stop("The `", slot, "` of an aggregate commodity is finer than that of a ",
         "member: ", paste(unique(bad), collapse = "; "), ". Set it to that of ",
         "the coarsest member, or coarser.", call. = FALSE)
  }
  invisible(NULL)
}

# -- import / export to Rest-of-World flow domains ------------------------- #
# mExport / mImport: the (comm, region, year, timeslice) domains for the row exchange
# (m*Row) unioned with the inter-regional trade flows (mTradeIr x mTradeComm),
# each remapped to the commodity's own timeslice via mCommTimesliceOrParent. Export keeps
# the source region (src), import keeps the destination (dst).
.io_rowir_union <- function(scen, row_nm, region_col, drop_col) {
  csop <- .gds(scen, "mCommTimesliceOrParent")
  ry_cols <- c("comm", "region", "year", "timeslice")
  csop2 <- csop
  if (!is.null(csop2)) names(csop2)[names(csop2) == "timeslicep"] <- "timeslice.1"
  io_row <- function() {
    d <- .gds(scen, row_nm)
    if (is.null(d) || is.null(csop2)) return(NULL)
    x <- .reduce_sect(as.data.frame(d)[, ry_cols, drop = FALSE], ry_cols)
    names(x)[names(x) == "timeslice"] <- "timeslice.1"
    out <- as.data.frame(merge0(x, csop2))    # by comm, timeslice.1 -> native timeslice
    if (nrow(out) == 0) return(NULL)
    .reduce_dup(out[, ry_cols, drop = FALSE])
  }
  io_ir <- function() {
    mTradeComm_d <- .gds(scen, "mTradeComm"); mTradeIr_d <- .gds(scen, "mTradeIr")
    if (is.null(mTradeComm_d) || is.null(mTradeIr_d) || is.null(csop2)) {
      return(NULL)
    }
    trd <- as.data.frame(merge0(mTradeComm_d, mTradeIr_d))
    names(trd)[names(trd) == "timeslice"] <- "timeslice.1"
    trd[[drop_col]] <- NULL
    names(trd)[names(trd) == region_col] <- "region"
    out <- as.data.frame(merge0(trd, csop2))  # by comm, timeslice.1 -> native timeslice
    if (nrow(out) == 0) return(NULL)
    .reduce_dup(out[, ry_cols, drop = FALSE])
  }
  .reduce_dup(dplyr::bind_rows(io_row(), io_ir()))
}
map_mExport <- function(scen, fmp)
  .set_map(scen, "mExport",
           .io_rowir_union(scen, "mExportRow", "src", "dst"), fmp)
map_mImport <- function(scen, fmp)
  .set_map(scen, "mImport",
           .io_rowir_union(scen, "mImportRow", "dst", "src"), fmp)

# -- coarser-than-native flow substitution chain (*2Lo) -------------------- #
# A flow total tagged at a timeslice coarser than its commodity's native resolution
# (e.g. an ANNUAL output of a seasonal commodity) must be redistributed to the
# native timeslices via a substitution variable. mInp2Lo/mOut2Lo = the coarse rows;
# mvInp2Lo/mvOut2Lo = those rows expanded to (coarse timeslice, native timeslice.1);
# mInpSub/mOutSub (value-recipe siblings) = the native-timeslice substitution domain.
.ry_cols <- c("comm", "region", "year", "timeslice")

# [agg-rewrite] *2Lo substitution chain removed (mInp2Lo/mOut2Lo/mvInp2Lo/
# mvOut2Lo + mInpSub/mOutSub builders & helpers). These maps were always 0 rows
# in well-formed models (processes are at-or-finer than their commodities), so
# the down-disaggregation they fed is dead code; up-aggregation in eqOutTot/
# eqInpTot (mTimesliceFamily/pTimesliceAgg) supersedes it across all engines.

# -- commodity balance domains -------------------------------------------- #
# mvInpTot / mvOutTot: union of all input- / output-side flow totals, restricted
# to each commodity's own timeslice level via mCommTimeslice. mvBalance = their union;
# the *RY maps are the year-resolution projections (timeslice dropped).
.bind_ry <- function(...) {
  fr <- Filter(function(x) !is.null(x) && nrow(as.data.frame(x)) > 0, list(...))
  if (length(fr) == 0) return(NULL)
  fr <- lapply(fr, function(x) {
    x <- as.data.frame(x); x[, intersect(.ry_cols, colnames(x)), drop = FALSE]
  })
  .reduce_dup(dplyr::bind_rows(fr))
}
.restrict_comm_timeslice <- function(df, comm_timeslice) {
  if (is.null(df) || nrow(df) == 0 || is.null(comm_timeslice)) return(df)
  dplyr::distinct(as.data.frame(merge0(df, comm_timeslice)))
}
# [timeframe-contract] totals also exist at every ancestor timeslice level up
# to the calendar top, so eqInpTot/eqOutTot have cells to aggregate the finer
# ones into (chained one level at a time via mTimesliceFamily/pTimesliceAgg;
# the top-level cell is the annualized total on a sampled calendar). The
# timeslice twin of `.extend_comm_region`.
.extend_comm_timeslice <- function(df, ancestry) {
  if (is.null(df) || nrow(df) == 0 || is.null(ancestry) ||
      nrow(ancestry) == 0) return(df)
  df <- as.data.frame(df)
  if (!"timeslice" %in% names(df)) return(df)
  anc <- data.frame(parent = as.character(ancestry$parent),
                    child = as.character(ancestry$child))
  add <- merge(df, anc, by.x = "timeslice", by.y = "child")
  if (nrow(add) == 0) return(df)
  add$timeslice <- add$parent
  add$parent <- NULL
  .udf(rbind(df, add[, names(df), drop = FALSE]))
}
map_mvInpTot <- function(scen, fmp) {
  inptot <- .restrict_comm_timeslice(.bind_ry(
    .gds(scen, "mvDemInp"), .gds(scen, "mDummyExport"), .gds(scen, "mTechInpTot"),
    .gds(scen, "mStorageInpTot"), .gds(scen, "mExport"),
    .gds(scen, "mvTradeIrAInpTot")),                    # [agg-rewrite] mInpSub dropped
    .gds(scen, "mCommTimeslice"))
  inptot <- .extend_comm_timeslice(inptot,
                                   scen@settings@calendar@timeslice_ancestry)
  # [nested-regions] totals also exist at every ancestor region level for
  # EVERY commodity (the full-chain twin of the timeslice extension above;
  # supersedes the geoframe-declared subset), so eqInpTot has a cell to
  # aggregate the finer ones into at each (level x timeframe) lattice point.
  # A no-op without a geoscale.
  inptot <- .extend_region_chain(inptot, .region_ancestry(scen))
  .set_map(scen, "mvInpTot", inptot, fmp)
}
map_mvOutTot <- function(scen, fmp) {
  outtot <- .restrict_comm_timeslice(.bind_ry(
    .gds(scen, "mDummyImport"), .gds(scen, "mSupOutTot"), .gds(scen, "mEmsFuelTot"),
    .gds(scen, "mAggOut"), .gds(scen, "mTechOutTot"), .gds(scen, "mStorageOutTot"),
    .gds(scen, "mImport"), .gds(scen, "mvTradeIrAOutTot")),  # [agg-rewrite] mOutSub dropped
    .gds(scen, "mCommTimeslice"))
  outtot <- .extend_comm_timeslice(outtot,
                                   scen@settings@calendar@timeslice_ancestry)
  outtot <- .extend_region_chain(outtot, .region_ancestry(scen))
  .set_map(scen, "mvOutTot", outtot, fmp)
}
# [nested-regions] the balance is enforced at the commodity's OWN region level
# only -- this is what makes steel national while electricity stays per-state.
# [timeframe-contract] likewise the commodity's OWN timeslice level only:
# mvOutTot/mvInpTot carry parent-level total cells (region AND timeslice) for
# aggregation and constraint targeting, never extra balance rows.
map_mvBalance <- function(scen, fmp)
  .set_map(scen, "mvBalance",
           .restrict_comm_timeslice(
             .restrict_comm_region(
               .bind_ry(.gds(scen, "mvInpTot"), .gds(scen, "mvOutTot")),
               .gds(scen, "mCommRegion")),
             .gds(scen, "mCommTimeslice")), fmp)
# [agg-rewrite] map_mInpTotRY/mOutTotRY/mBalanceRY removed (*RY retired)

# -- registry for the filter family (dependency order) --------------------- #
# Built in THIS order (build_mappings iterates the list): core flow domains, then
# derived totals / aux-conversion / dummy / emission / row / supply, then trade
# (mTradeIr family), aggregate + import/export union, and finally the *2Lo
# substitution chain and commodity balance domains. The whole filter family is
# registry-backed — there is no recipe_filter fallback.
.filter_builders <- list(
  # core
  mvTechAct      = map_mvTechAct,
  mvTechInp      = map_mvTechInp,
  mvTechOut      = map_mvTechOut,
  mTechProcAggRegion = map_mTechProcAggRegion,
  mTechProcAggTimeslice = map_mTechProcAggTimeslice,
  mStorageProcAggRegion = map_mStorageProcAggRegion,
  mvTechAInp     = map_mvTechAInp,
  mvTechAOut     = map_mvTechAOut,
  meqTechAInp    = map_meqTechAInp,
  meqTechAOut    = map_meqTechAOut,
  mSupAva        = map_mSupAva,
  mvStorageLevel = map_mvStorageLevel,
  mvStorageInp   = map_mvStorageInp,
  mvStorageOut   = map_mvStorageOut,
  mvStorageAInp  = map_mvStorageAInp,
  mvStorageAOut  = map_mvStorageAOut,
  # after BOTH variable domains: each lifts the one of the same name
  meqStorageAInp = map_meqStorageAInp,
  meqStorageAOut = map_meqStorageAOut,
  # derived totals
  mvDemInp       = map_mvDemInp,
  mTechInpTot    = map_mTechInpTot,
  mTechOutTot    = map_mTechOutTot,
  mSupOutTot     = map_mSupOutTot,
  mStorageInpTot = map_mStorageInpTot,
  mStorageOutTot = map_mStorageOutTot,
  # aux-conversion
  mTechAct2AInp     = map_mTechAct2AInp,
  mTechAct2AOut     = map_mTechAct2AOut,
  mTechCap2AInp     = map_mTechCap2AInp,
  mTechPho2AInp     = map_mTechPho2AInp,
  mTechPho2AOut     = map_mTechPho2AOut,
  mTechRet2AInp     = map_mTechRet2AInp,
  mTechRet2AOut     = map_mTechRet2AOut,
  mStoragePho2AInp  = map_mStoragePho2AInp,
  mStoragePho2AOut  = map_mStoragePho2AOut,
  mStorageRet2AInp  = map_mStorageRet2AInp,
  mStorageRet2AOut  = map_mStorageRet2AOut,
  mTechCap2AOut     = map_mTechCap2AOut,
  mTechNCap2AInp    = map_mTechNCap2AInp,
  mTechNCap2AOut    = map_mTechNCap2AOut,
  mTechCinp2AInp    = map_mTechCinp2AInp,
  mTechCinp2AOut    = map_mTechCinp2AOut,
  mTechCout2AInp    = map_mTechCout2AInp,
  mTechCout2AOut    = map_mTechCout2AOut,
  mStorageStg2AInp  = map_mStorageStg2AInp,
  mStorageStg2AOut  = map_mStorageStg2AOut,
  mStorageCinp2AInp = map_mStorageCinp2AInp,
  mStorageCinp2AOut = map_mStorageCinp2AOut,
  mStorageCout2AInp = map_mStorageCout2AInp,
  mStorageCout2AOut = map_mStorageCout2AOut,
  mStorageOutCap2AInp  = map_mStorageOutCap2AInp,
  mStorageOutCap2AOut  = map_mStorageOutCap2AOut,
  mStorageOutNCap2AInp = map_mStorageOutNCap2AInp,
  mStorageOutNCap2AOut = map_mStorageOutNCap2AOut,
  mStorageInpCap2AInp  = map_mStorageInpCap2AInp,
  mStorageInpCap2AOut  = map_mStorageInpCap2AOut,
  mStorageInpNCap2AInp = map_mStorageInpNCap2AInp,
  mStorageInpNCap2AOut = map_mStorageInpNCap2AOut,
  mStorageStgCap2AInp  = map_mStorageStgCap2AInp,
  mStorageStgCap2AOut  = map_mStorageStgCap2AOut,
  mStorageStgNCap2AInp = map_mStorageStgNCap2AInp,
  mStorageStgNCap2AOut = map_mStorageStgNCap2AOut,
  # dummy + emission (mEmsFuelTot also builds mTechEmsFuel as a side-effect)
  mDummyImport   = map_mDummyImport,
  mDummyExport   = map_mDummyExport,
  mEmsFuelTot    = map_mEmsFuelTot,
  # supply-ava + import/export row (lo/cumup constraint siblings stay on fallback)
  mSupAvaUp      = map_mSupAvaUp,
  mImportRow     = map_mImportRow,
  mImportRowUp   = map_mImportRowUp,
  mExportRow     = map_mExportRow,
  mExportRowUp   = map_mExportRowUp,
  # inter-regional trade (mTradeIr family; mImport/ExportIrCost side-effects)
  mTradeIr          = map_mTradeIr,
  mvTradeIr         = map_mvTradeIr,
  mTradeIrAInp      = map_mTradeIrAInp,
  mTradeIrAOut      = map_mTradeIrAOut,
  mTradeIrCsrc2Ainp = map_mTradeIrCsrc2Ainp,
  mTradeIrCdst2Ainp = map_mTradeIrCdst2Ainp,
  mTradeIrCsrc2Aout = map_mTradeIrCsrc2Aout,
  mTradeIrCdst2Aout = map_mTradeIrCdst2Aout,
  mvTradeIrAInp     = map_mvTradeIrAInp,
  mvTradeIrAOut     = map_mvTradeIrAOut,
  mvTradeIrAInpTot  = map_mvTradeIrAInpTot,
  mvTradeIrAOutTot  = map_mvTradeIrAOutTot,
  # aggregate + import/export ROW union (depend on mTradeIr + m*Row above)
  mAggregateFactor  = map_mAggregateFactor,
  mAggOut           = map_mAggOut,
  mExport           = map_mExport,
  mImport           = map_mImport,
  # [agg-rewrite] mInp2Lo/mOut2Lo/mvInp2Lo/mvOut2Lo builders removed (dead *2Lo)
  # commodity balance domains (depend on all totals)
  mvInpTot          = map_mvInpTot,
  mvOutTot          = map_mvOutTot,
  mvBalance         = map_mvBalance
)
