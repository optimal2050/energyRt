# =========================================================================== #
# densify.R  —  materialise default-valued tuples (the `sparse = FALSE` path).
#
# energyRt stores parameters SPARSE: a tuple absent from `@data` reads back as the
# parameter's `defVal`. Backends with a native default (MathProg / JuMP / Pyomo)
# handle that; GAMS has no default and reads an absent tuple as 0, so any
# parameter with a non-zero `defVal` must be MATERIALISED over its domain before a
# GAMS write. `expand_default_values()` does that — the live-path reconnection of the
# legacy `fullsets` behaviour (`interpolation_funs.R`), which the `ob2mi` rewrite
# dropped.
#
# Only (param, type) pairs with a FINITE NON-ZERO `defVal` are filled — a `0`
# default needs nothing (absent already reads 0, GAMS included) and an `Inf`
# default is a trivial bound whose equation is never generated where absent. For
# bounds the fill is PER TYPE (`defVal = [lo, up]`, e.g. `pTechAf = [0, 1]` fills
# only `up`).
#
# Domain = the union of every map parameter whose dimensions COVER the param's,
# projected to the param's dims (a safe superset: a tuple no equation reads is
# inert). Falls back to the Cartesian product of the dimension member-sets when no
# covering map exists (e.g. calendar globals). Explicit values always win.
# =========================================================================== #

# Per-parameter domain override: the single variable/equation map that defines
# where the parameter is actually read, used instead of the union of all covering
# maps (which over-covers comm-bearing coefficients via the larger aux maps). A
# too-narrow choice under-covers and the sparse/dense spine test fails, so this is
# self-checking. Params absent here fall back to the covering-map union.
.densify_domain_map <- list(
  pTechAf        = "mvTechAct",
  # `mvTechInp` is the FLOW domain, and eqTechSng2Sng / eqTechSng2Grp read this
  # coefficient in two more terms than the flow one: the `mTechProcAggRegion` /
  # `mTechProcAggTimeslice` sums take it at the COARSE cell while the flow lives
  # at the fine one, so a technology declared coarser than an input it uses has
  # cells `mvTechInp` does not contain. GLPK falls back to its declared default
  # there and GAMS -- which has none -- read 0, deleting the input term and
  # making the model infeasible (modelstat 19); measured 2026-11-26 on
  # `.xs_coarse_time()`, in the DENSE build as much as the sparse one. The
  # equation-domain maps carry the coarse cell, so they are part of the gate.
  pTechCinp2use  = c("mvTechInp", "meqTechSng2Sng", "meqTechSng2Grp"),
  pTechUse2cact  = "mvTechOut",        # use->activity domain is the OUTPUT comm
  pTechCact2cout = "mvTechOut",
  pStorageAf     = "mvStorageLevel",
  # combustion factor (defVal 1) is read only on the tech input-commodity set;
  # GAMS has no native default, so absent tuples read as 0 and zero out all
  # fuel-combustion emissions. Materialise 1.0 over mTechInpComm (explicit 0s,
  # e.g. non-combusting feedstock, are preserved by .densify_one).
  pTechEmisComm  = "mTechInpComm",
  # Each efficiency is read on the domain of the flow it scales, NOT the level's.
  # `inp.eff`/`out.eff` are indexed by the INPUT / OUTPUT commodity (they are
  # cross-commodity conversion factors once the roles differ), so densifying them
  # over `mvStorageLevel` would materialise them against the STORED commodity and
  # leave the real flow tuples absent -- reading as 0 and killing the flow.
  pStorageInpEff = "mvStorageInp",
  pStorageOutEff = "mvStorageOut",
  pStorageStgEff = "mvStorageLevel",
  # weather coefficients: domain is the (empty-when-unused) weather link map, so a
  # model that does not use a given weather bound densifies to nothing.
  pTechWeatherAf      = "mTechWeatherAfUp",
  pTechWeatherAfs     = "mTechWeatherAfsUp",
  pTradeWeatherAf     = "mTradeWeatherAfUp",
  pTradeWeatherAfs    = "mTradeWeatherAfsUp",
  pTechWeatherAfc     = "mTechWeatherAfcUp",
  pTechWeatherCinp2use = "mTechWeatherCinp2use",
  pTechWeatherUse2cact = "mTechWeatherUse2cact",
  pTechWeatherCact2cout = "mTechWeatherCact2cout",
  pTechWeatherCinp2ginp = "mTechWeatherCinp2ginp",
  pTechWeatherGinp2use = "mTechWeatherGinp2use",
  pStorageWeatherInpEff = "mStorageWeatherInpEff",
  pStorageWeatherOutEff = "mStorageWeatherOutEff",
  pStorageWeatherStgEff = "mStorageWeatherStgEff",
  pTradeWeatherIrEff = "mTradeWeatherIrEff",
  pSupWeather         = "mSupWeatherUp",
  pDemWeather         = "mDemWeather",
  # read in `eqDemInp` for each demand of the commodity: no single map holds
  # (dem, region, year), so the domain is the two joined
  pDemScale           = list(join = c("mDemComm", "mvDemInp")),
  pStorageWeatherAf   = "mStorageWeatherAfUp",
  pStorageWeatherInpAf = "mStorageWeatherInpAfUp",
  pStorageWeatherOutAf = "mStorageWeatherOutAfUp"
)

# Parameters never densified by default-fill: their absent tuples are NOT the
# defVal in a uniform sense. `pTechShare` / `pTechCinp2ginp` are read only on the
# (here empty) share / commodity-group equation domains, which the covering-map
# union over-covers. Until a precise gating map is wired, leave them sparse.
# (`pTechEmisComm` now has a precise domain override — mTechInpComm — above.)
.densify_exclude <- c("pTechShare", "pTechCinp2ginp")

# All map-type parameters as (name, dimSets, data) — the domain pool.
.densify_map_pool <- function(scen) {
  pool <- list()
  for (nm in names(scen@modInp@parameters)) {
    p <- scen@modInp@parameters[[nm]]
    if (is.null(p) || p@type != "map") next
    d <- as.data.frame(get_data_slot(p))
    if (is.null(d) || nrow(d) == 0) next
    pool[[nm]] <- list(dims = p@dimSets, data = d)
  }
  pool
}

# Domain for a parameter: union of covering maps projected to `dims`; else the
# Cartesian product of each dimension's member set.
.densify_domain <- function(scen, dims, pool, pn = NULL) {
  # explicit override is AUTHORITATIVE: use only that map's domain. An absent or
  # empty override map (e.g. an unused weather link) yields no domain, so the
  # parameter densifies to nothing — never falling through to the over-covering
  # union below.
  ov <- if (!is.null(pn)) .densify_domain_map[[pn]] else NULL
  if (is.list(ov) && !is.null(ov$join)) {
    dom <- NULL
    for (o in ov$join) {
      mp <- pool[[o]]
      if (is.null(mp)) return(NULL)
      dom <- if (is.null(dom)) mp$data else
        dplyr::inner_join(dom, mp$data, by = intersect(names(dom), names(mp$data)),
                          relationship = "many-to-many")
    }
    if (!all(dims %in% names(dom))) return(NULL)
    dom <- dplyr::distinct(dom[, dims, drop = FALSE])
    return(dom[stats::complete.cases(dom), , drop = FALSE])
  }
  if (!is.null(ov)) {
    # SEVERAL maps may be named: a parameter read in more than one term of an
    # equation is gated by each of them, and the domain is their union. (The
    # up-aggregation terms read a coefficient at the COARSE cell while the flow
    # lives at the fine one, so one map does not always cover it.) A named map
    # that is absent or too narrow in its dims contributes nothing; if none
    # contributes, the parameter densifies to nothing rather than falling
    # through to the over-covering union below.
    parts <- list()
    for (o in ov) {
      mp <- pool[[o]]
      if (is.null(mp) || !all(dims %in% mp$dims)) next
      parts[[length(parts) + 1L]] <- dplyr::distinct(mp$data[, dims, drop = FALSE])
    }
    if (length(parts) == 0) return(NULL)
    dom <- dplyr::distinct(dplyr::bind_rows(parts))
    return(dom[stats::complete.cases(dom[, dims, drop = FALSE]), , drop = FALSE])
  }
  parts <- list()
  for (mp in pool) {
    if (!all(dims %in% mp$dims)) next
    parts[[length(parts) + 1L]] <- dplyr::distinct(mp$data[, dims, drop = FALSE])
  }
  if (length(parts) == 0) return(NULL)
  dom <- dplyr::distinct(dplyr::bind_rows(parts))
  # a wildcard (NA) is not a real member — drop any tuple with an NA dim
  dom[stats::complete.cases(dom[, dims, drop = FALSE]), , drop = FALSE]
}

.densify_one <- function(scen, pn, pool) {
  param <- scen@modInp@parameters[[pn]]
  dims  <- param@dimSets
  dv    <- param@defVal
  types <- if (param@type == "bounds") c("lo", "up") else NA_character_
  # which (type) slots need filling: finite & non-zero
  fill_idx <- which(is.finite(dv) & dv != 0)
  if (length(fill_idx) == 0) return(scen)

  dom <- .densify_domain(scen, dims, pool, pn)
  if (is.null(dom) || nrow(dom) == 0) return(scen)

  existing <- as.data.frame(get_data_slot(param))
  add <- list()
  for (i in fill_idx) {
    block <- dom
    if (param@type == "bounds") block$type <- types[i]
    block$value <- dv[i]
    add[[length(add) + 1L]] <- block
  }
  add <- dplyr::bind_rows(add)

  # explicit values win: drop filled rows whose key already exists
  key <- c(dims, if (param@type == "bounds") "type")
  if (nrow(existing) > 0) {
    ak <- do.call(paste, c(add[, key, drop = FALSE], sep = "\r"))
    ek <- do.call(paste, c(existing[, key, drop = FALSE], sep = "\r"))
    add <- add[!(ak %in% ek), , drop = FALSE]
  }
  if (nrow(add) == 0) return(scen)

  merged <- dplyr::bind_rows(existing, add)
  scen@modInp@parameters[[pn]] <- .fold_write_back(param, merged)
  scen
}

# Materialise every densifiable parameter (finite non-zero defVal). Runs on the
# `sparse = FALSE` path after interpolation + maps, and on the GAMS write path
# for a scenario built sparse (`.densify_for_gams()`).
#
# `exclude` defaults to `.densify_exclude`, which is right for the DENSE path:
# there `drop_default` is off, so those parameters keep their default-valued
# rows and need no fill, and skipping them avoids materialising the
# over-covering union for nothing. On a SPARSE scenario the rows were dropped,
# so skipping them leaves GAMS reading 0 -- measured on the coarse fixtures of
# `test-cross-solver.R`: 26 of 28 gate tuples of `pTechCinp2ginp` uncovered,
# which silently deletes the grouped-input term. The write path therefore passes
# `exclude = character()`. Over-covering is safe for a default FILL (a row at
# the default that no map indexes is dead data, and `trim_parameters()` drops
# it); under-covering is not.
expand_default_values <- function(scen, verbose = isVerbose(2),
                                  exclude = .densify_exclude) {
  pool <- .densify_map_pool(scen)
  for (pn in names(scen@modInp@parameters)) {
    p <- scen@modInp@parameters[[pn]]
    if (is.null(p) || p@type %in% c("set", "map")) next
    if (pn %in% exclude) next
    if (!any(is.finite(p@defVal) & p@defVal != 0)) next
    before <- nrow(as.data.frame(get_data_slot(p)))
    scen <- .densify_one(scen, pn, pool)
    if (isTRUE(verbose)) {
      after <- nrow(as.data.frame(get_data_slot(scen@modInp@parameters[[pn]])))
      if (after != before) .say("densify '", pn, "': ", before, " -> ", after)
    }
  }
  scen
}

# Give the GAMS writer a scenario it can render, without re-interpolating.
#
# GAMS has no `default` clause: an absent tuple reads as 0, so a parameter with
# a finite non-zero `defVal` must carry a row wherever an equation reads it.
# Every other backend says it in one line -- GMPL `param X default v`, a JuMP
# `pXDef`, a Pyomo `Param(default=)` -- which is why GAMS alone used to refuse a
# scenario built with `sparse = TRUE`.
#
# The conversion is the dense pipeline's own three steps (R/interpolation.R,
# "Dense path (GAMS)"), applied to the scenario on its way to the writer. It
# does NOT reproduce a `sparse = FALSE` build and does not need to: a sparse
# scenario is a complete, self-consistent model whose value-derived maps were
# built from its own parameters, and GLPK / JuMP / Pyomo / multimod all solve
# THAT model and agree on the objective. A `sparse = FALSE` build is a
# different valid model, carrying more vacuous equations. What this has to
# guarantee is only:
#
#   every tuple of every gating map that indexes a non-zero-default parameter
#   has a value
#
# which `tests/testthat/test-gams-sparse.R` asserts parameter by parameter.
#
# The scenario is restored by `.revert_densify_for_gams()` after the write: a
# densify has no rule-based inverse (a materialised default row is
# indistinguishable from an explicit one), so the snapshot is the only correct
# undo -- and the caller's scenario must keep saying `sparse = TRUE`, both
# because it is, and because `.problem_fingerprint()` hashes per-parameter row
# counts after the write and would otherwise record counts no fresh
# interpolation can reproduce.
.densify_for_gams <- function(scen, verbose = isVerbose()) {
  snap <- list(parameters = scen@modInp@parameters, sparse = scen@status$sparse)
  before <- .value_param_rows(scen)
  # On-disk parameters first: `.fold_write_back()` and `.interp_write_param()`
  # rewrite the parquet store, so without this the conversion would densify the
  # SAVED scenario and make its stored `status$sparse` a lie.
  scen <- .materialize_modInp(scen)
  scen <- unfold_parameters(scen, dims = .foldable_dims,
                            types = c("numpar", "bounds"))
  # `exclude = character()`: see expand_default_values(). The two parameters the
  # dense path skips are exactly the ones a sparse build drops.
  scen <- expand_default_values(scen, verbose = isVerbose(2),
                                exclude = character())
  # `wipe_empty = FALSE`: a value-derived map can be empty in sparse mode where
  # the dense build's is not, and wiping would drop rows the model still reads.
  scen <- trim_parameters(scen, verbose = isVerbose(2), wipe_empty = FALSE)
  scen@status$sparse <- FALSE
  scen@misc$gams_densify <- snap
  if (isTRUE(verbose)) {
    .say("densify for GAMS: ", before, " -> ", .value_param_rows(scen),
         " value-parameter rows")
  }
  scen
}

# Undo `.densify_for_gams()`. A no-op on any scenario it did not convert.
.revert_densify_for_gams <- function(scen) {
  snap <- scen@misc$gams_densify
  if (is.null(snap)) {
    return(scen)
  }
  scen@modInp@parameters <- snap$parameters
  scen@status$sparse <- snap$sparse
  scen@misc$gams_densify <- NULL
  scen
}
