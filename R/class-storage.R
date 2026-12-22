# Class storage ####
#' An S4 class to represent storage type of technological process.
#'
#' @inherit newStorage description
#' @inherit newStorage details
#'
#' @md
#' @slot name `r get_slot_doc("storage", "name")`
#' @slot desc `r get_slot_doc("storage", "desc")`
#' @slot units `r get_slot_doc("storage", "units")`
#' @slot aux `r get_slot_doc("storage", "aux")`
#' @slot geoframe `r get_slot_doc("storage", "geoframe")`
#' @slot region `r get_slot_doc("storage", "region")`
#' @slot cluster `r get_slot_doc("storage", "cluster")`
#' @slot vintage `r get_slot_doc("storage", "vintage")`
#' @slot capacity `r get_slot_doc("storage", "capacity")`
#' @slot input `r get_slot_doc("storage", "input")`
#' @slot output `r get_slot_doc("storage", "output")`
#' @slot storage `r get_slot_doc("storage", "storage")`
#' @slot startLevel `r get_slot_doc("storage", "startLevel")`
#' @slot seff `r get_slot_doc("storage", "seff")`
#' @slot af `r get_slot_doc("storage", "af")`
#' @slot aeff `r get_slot_doc("storage", "aeff")`
#' @slot fixom `r get_slot_doc("storage", "fixom")`
#' @slot varom `r get_slot_doc("storage", "varom")`
#' @slot target `r get_slot_doc("storage", "target")`
#' @slot invcost `r get_slot_doc("storage", "invcost")`
#' @slot cycle `r get_slot_doc("storage", "cycle")`
#' @slot duration `r get_slot_doc("storage", "duration")`
#' @slot inp2out `r get_slot_doc("storage", "inp2out")`
#' @slot inp2stg `r get_slot_doc("storage", "inp2stg")`
#' @slot weather `r get_slot_doc("storage", "weather")`
#' @slot optimizeRetirement `r get_slot_doc("storage", "optimizeRetirement")`
#' @slot defVal `r get_slot_doc("storage", "defVal")`
#' @slot interpolation `r get_slot_doc("storage", "interpolation")`
#' @slot misc `r get_slot_doc("storage", "misc")`
#'
#' @include class-technology.R
#'
#' @rdname class-storage
#' @family process storage
#'
#' @export
setClass("storage",
  representation(
    name = "character",
    desc = "character",
    units = "data.frame",
    input = "data.frame",    # what fills the store   (the "charger" side)
    output = "data.frame",   # what it releases       (the "discharger" side)
    storage = "data.frame",  # what it HOLDS -- the level's commodity
    aux = "data.frame", #
    geoframe = "character",
    region = "character",
    cluster = "data.frame",
    vintage = "data.frame",
    # stock = "data.frame", #
    capacity = "data.frame", #
    startLevel = "data.frame", #
    seff = "data.frame", #
    af = "data.frame", # Availability of the resource with prices
    aeff = "data.frame", #  Commodity efficiency
    fixom = "data.frame", #
    varom = "data.frame", #
    target = "data.frame", # soft floors on the level, one row per tier
    invcost = "data.frame",
    cycle = "character",
    duration = "data.frame", # energy-to-power ratio; varies by cluster (duration)
    inp2out = "data.frame",  # charge-to-discharge power ratio
    inp2stg = "data.frame",  # charge-to-storing capacity ratio (charging C-rate)
    weather = "data.frame", # weather condisions multiplier
    optimizeRetirement = "logical",
    defVal = "data.frame",
    interpolation = "data.frame",
    misc = "list" #
  ),
  prototype(
    name = "",
    desc = "",
    units = data.frame(
      capacity = character(),
      activity = character(),
      currency = character(),
      stringsAsFactors = FALSE
    ),
    # Cluster declaration -- see the `technology` class for the full rationale.
    # For storage the motivating case is site-constrained capacity: pumped-hydro
    # head classes, CAES caverns, or duration classes via per-cluster `duration`.
    cluster = data.frame(
      cluster = character(),
      desc = character(),
      region = character(),
      cap.share.fx = numeric(),
      act.share.lo = numeric(),
      act.share.up = numeric(),
      act.share.fx = numeric(),
      order = integer(),
      stringsAsFactors = FALSE
    ),
    # Lifespan / vintage table, replacing the former `start`/`end`/`olife` slots
    # (which is what the old `# year = integer(), # add year to distinguish
    # vintages` note here was reaching for). One row per (vintage, region,
    # cluster); `start`/`end` = user-defined window (NA side = unbounded).
    vintage = data.frame(
      vintage = character(),
      region = character(),
      cluster = character(),
      start = integer(),
      end = integer(),
      olife = integer(),
      stringsAsFactors = FALSE
    ),
    # Energy added to the level ONCE PER CYCLE, at the first timeslice of the
    # cycle. There is deliberately NO `timeslice` column: the slice is derived
    # from the calendar and `@cycle`, which is what removes the wildcard trap
    # the old per-timeslice `@charge` had. Which cycle depends on `@cycle`:
    # once a year when TRUE, once per parent timeframe when FALSE.
    # The three commodity ROLES -- the ONLY place a storage's commodities live.
    # There is no `@commodity` slot: `newStorage(commodity = )` is still accepted
    # and fills whichever roles were not named, at construction, so the object
    # never carries two answers to "what does this consume". Same treatment
    # `@start`/`@end`/`@olife` got when they merged into `@vintage`.
    #
    # A role slot DECLARES; it does not parameterise. `comm`, `unit` and
    # `cap2act` are invariant -- a charger consumes ELC in MW whatever the
    # vintage, region or year -- so the slot carries no key columns at all.
    # Everything that varies lives in `@capacity`, `@invcost` and `@fixom`,
    # under a `inp.`/`out.`/`stg.` prefix naming the part it belongs to:
    # `inp.cap.up`, `stg.invcost`, `out.fixom`. That is one home per quantity,
    # which is what stops the same number being reachable two ways.
    #
    # The charging side. A dedicated charger rated differently from the
    # discharger -- an EV drawing 7 kW but delivering 100 kW to the motor -- is
    # `inp.cap.fx = 7` next to `out.cap.fx = 100`.
    input = data.frame(
      comm = character(),
      # Unit of `comm` on this side, as on `technology@input`/`@output`. Purely
      # descriptive -- carried for reporting and `convert()`, never interpolated.
      # The COMMODITY's unit, not the capacity's: capacity follows `cap2act`.
      unit = character(),
      # Capacity -> ANNUAL flow, exactly as `technology@cap2act`. The flow bound
      # is `inp.af.up * cap2act * cap * pTimesliceShare[s]`, so `cap` is a RATE and
      # means the same physical thing on any calendar. Defaults to 8760 (hours in
      # a year), which makes `cap` "commodity per hour" -- and leaves an hourly
      # full-year model numerically unchanged, because 8760 * (1/8760) = 1.
      #
      # Invariant, which is why it belongs here: a conversion factor between two
      # units does not vary by vintage, region or year.
      cap2act = numeric(),
      stringsAsFactors = FALSE
    ),
    # The discharging side. `comm` is what the store releases; the capacity and
    # cost columns are accepted here for symmetry with `@input`/`@storage` and are
    # FOLDED at construction into `@capacity`/`@invcost`/`@fixom`, which is where
    # the output side has always lived. Writing `output = list(invcost = 12144)`
    # and `invcost = 12144` are therefore the same statement -- supplying both is
    # an error rather than a silent winner.
    output = data.frame(
      comm = character(),
      # Unit of `comm` on this side, as on `technology@input`/`@output`. Purely
      # descriptive -- carried for reporting and `convert()`, never interpolated.
      # The COMMODITY's unit, not the capacity's: capacity follows `cap2act`.
      unit = character(),
      # Capacity -> ANNUAL flow, exactly as `technology@cap2act`. The flow bound
      # is `inp.af.up * cap2act * cap * pTimesliceShare[s]`, so `cap` is a RATE and
      # means the same physical thing on any calendar. Defaults to 8760 (hours in
      # a year), which makes `cap` "commodity per hour" -- and leaves an hourly
      # full-year model numerically unchanged, because 8760 * (1/8760) = 1.
      #
      # Invariant, which is why it belongs here: a conversion factor between two
      # units does not vary by vintage, region or year.
      cap2act = numeric(),
      stringsAsFactors = FALSE
    ),
    # The storing side. `comm` is what the store HOLDS; every other column is
    # that part's OWN capacity and economics, measured in ENERGY (e.g. MWh) --
    # NOT power. This is what `@duration` used to stand in for: a battery's
    # energy cost had to be hand-multiplied into its per-MW number because there
    # was nowhere else to put it.
    #
    # A part carrying nothing but `comm` gets NO capacity variable: naming a
    # commodity is metadata, not data. That rule is what keeps a storage written
    # the old way byte-identical -- see `.storage_part_has_data()`.
    storage = data.frame(
      comm = character(),
      # Unit of `comm` on this side, as on `technology@input`/`@output`. Purely
      # descriptive -- carried for reporting and `convert()`, never interpolated.
      # The COMMODITY's unit, not the capacity's: capacity follows `cap2act`.
      unit = character(),
      stringsAsFactors = FALSE
    ),
    startLevel = data.frame(
      vintage = character(),
      cluster = character(),
      region = character(),
      year = integer(),
      startLevel = numeric(),
      stringsAsFactors = FALSE
    ),
    seff = data.frame(
      vintage = character(),
      cluster = character(),
      region = character(),
      year = integer(),
      timeslice = character(),
      stg.eff = numeric(),
      inp.eff = numeric(),
      out.eff = numeric(),
      stringsAsFactors = FALSE
    ),
    aux = data.frame(
      acomm = character(),
      unit = character(),
      stringsAsFactors = FALSE
    ),
    aeff = data.frame(
      vintage = character(),
      cluster = character(),
      acomm = character(),
      region = character(),
      year = integer(),
      timeslice = character(),
      stg2ainp = numeric(),
      cinp2ainp = numeric(),
      cout2ainp = numeric(),
      stg2aout = numeric(),
      cinp2aout = numeric(),
      cout2aout = numeric(),
      # --- capacity couplings, PER PART --------------------------------
      # Each multiplies its own part's capacity variable (cap = standing,
      # ncap = newly built). The pre-part-aware `cap2ainp`/`ncap2ainp` names
      # coupled ONLY the discharger and are refused with a rename hint --
      # they read as "the" capacity, which a three-part storage does not have.
      inp.cap2ainp = numeric(),
      inp.cap2aout = numeric(),
      inp.ncap2ainp = numeric(),
      inp.ncap2aout = numeric(),
      stg.cap2ainp = numeric(),
      stg.cap2aout = numeric(),
      stg.ncap2ainp = numeric(),
      stg.ncap2aout = numeric(),
      out.cap2ainp = numeric(),
      out.cap2aout = numeric(),
      out.ncap2ainp = numeric(),
      out.ncap2aout = numeric(),
      # --- end of life -------------------------------------------------
      # `pho2a*` fires when capacity reaches the END OF ITS LIFE, `ret2a*` when
      # it is retired EARLY. They are separate because the recovery differs:
      # a plant scrapped early is largely intact, a worn-out one is not.
      #
      # Both multiply the per-year retirement/phase-out FLOW, so the charge
      # lands ONCE -- in the milestone where the capacity disappears -- exactly
      # as the `*.ncap2a*` couplings land once at construction. Multiplying a
      # standing quantity instead would recur every year.
      #
      # AUX TIMESLICE: every aux flow sits at the AUX COMMODITY's timeslices.
      # The capacity-type couplings (cap, ncap, pho, ret) are PER-YEAR
      # coefficients, booked into each aux slice as its share of the year, so
      # `timeslice = NA` gives the annual total on any calendar; the flow-type
      # couplings (level, charge, discharge) are summed over the process's own slices
      # inside each aux slice.
      pho2ainp = numeric(),
      pho2aout = numeric(),
      ret2ainp = numeric(),
      ret2aout = numeric(),
      ncap2stg = numeric(),
      stringsAsFactors = FALSE
    ),
    af = data.frame(
      vintage = character(),
      cluster = character(),
      region = character(),
      year = integer(),
      timeslice = character(),
      stg.af.lo = numeric(),
      stg.af.up = numeric(),
      stg.af.fx = numeric(),
      inp.af.up = numeric(),
      inp.af.fx = numeric(),
      inp.af.lo = numeric(),
      out.af.up = numeric(),
      out.af.fx = numeric(),
      out.af.lo = numeric(),
      stringsAsFactors = FALSE
    ),
    fixom = data.frame(
      vintage = character(),
      cluster = character(),
      region = character(),
      year = integer(),
      out.fixom = numeric(),
      inp.fixom = numeric(),
      stg.fixom = numeric(),
      stringsAsFactors = FALSE
    ),
    varom = data.frame(
      vintage = character(),
      cluster = character(),
      region = character(),
      year = integer(),
      timeslice = character(),
      inp.varom = numeric(),
      out.varom = numeric(),
      stg.varom = numeric(),
      stringsAsFactors = FALSE
    ),
    # Soft floors on the LEVEL, priced. Each row is one tier: the level may fall
    # below `stg.af.target` (a share of storing capacity, the base of
    # `stg.af.lo`) at `stg.af.cost` per unit short. Tiers stack -- the prices of
    # every tier a level is below add up -- so a deeper tier with its own price
    # makes draining dearer the further it goes. A missing or NA `tier` is the
    # tier "1".
    target = data.frame(
      vintage = character(),
      cluster = character(),
      region = character(),
      year = integer(),
      timeslice = character(),
      tier = character(),
      stg.af.target = numeric(),
      stg.af.cost = numeric(),
      stringsAsFactors = FALSE
    ),
    # `wacc` overrides the model-wide rate when annuitising this storage;
    # `payback` shortens the cost-recovery period below `@vintage$olife`; `eac`
    # supplies the annuity directly, bypassing both.
    invcost = data.frame(
      vintage = character(),
      cluster = character(),
      region = character(),
      year = integer(),
      out.invcost = numeric(),
      out.wacc = numeric(),
      out.payback = numeric(),
      out.eac = numeric(),
      out.retcost = numeric(),
      inp.invcost = numeric(),
      inp.wacc = numeric(),
      inp.payback = numeric(),
      inp.eac = numeric(),
      inp.retcost = numeric(),
      stg.invcost = numeric(),
      stg.wacc = numeric(),
      stg.payback = numeric(),
      stg.eac = numeric(),
      stg.retcost = numeric(),
      stringsAsFactors = FALSE
    ),
    capacity = data.frame(
      vintage = character(),
      cluster = character(),
      region = character(),
      year = integer(),
      # discharging side
      out.stock = numeric(),
      out.cap.lo = numeric(),
      out.cap.up = numeric(),
      out.cap.fx = numeric(),
      out.ncap.lo = numeric(),
      out.ncap.up = numeric(),
      out.ncap.fx = numeric(),
      out.ret.lo = numeric(),
      out.ret.up = numeric(),
      out.ret.fx = numeric(),
      # charging side
      inp.stock = numeric(),
      inp.cap.lo = numeric(),
      inp.cap.up = numeric(),
      inp.cap.fx = numeric(),
      inp.ncap.lo = numeric(),
      inp.ncap.up = numeric(),
      inp.ncap.fx = numeric(),
      inp.ret.lo = numeric(),
      inp.ret.up = numeric(),
      inp.ret.fx = numeric(),
      # stored energy side
      stg.stock = numeric(),
      stg.cap.lo = numeric(),
      stg.cap.up = numeric(),
      stg.cap.fx = numeric(),
      stg.ncap.lo = numeric(),
      stg.ncap.up = numeric(),
      stg.ncap.fx = numeric(),
      stg.ret.lo = numeric(),
      stg.ret.up = numeric(),
      stg.ret.fx = numeric(),
      stringsAsFactors = FALSE
    ),
    # Energy-to-power ratio. A data.frame (not a scalar) so it can differ by
    # cluster: 1h / 4h / 8h duration classes of the same battery. The scalar
    # shorthand `duration = 4` still works via `.data2slots()`, because the slot
    # carries a column of its own name.
    # `duration` = storing capacity / output capacity: ENERGY per POWER in
    # the stored commodity's own units (PJ/GW for an ELC store), not hours --
    # glpk/energyRt.mod adds `pStorageDurationLo * vStorageOutCap` straight
    # to `vStorageStgCap` with no conversion, so an h-hour store is
    # `h * 0.0036`. Now a BOUND:
    # `.fx` ties the two (an N-hour battery), `.lo`/`.up` let the model choose
    # the ratio. The bare `duration` column is kept as the scalar shorthand
    # (`duration = 6`) and is normalised to `duration.fx` at construction --
    # `.pack_bounds_long()` reads only the `.lo`/`.up`/`.fx` suffixes, so a bare
    # column alone would be silently ignored.
    duration = data.frame(
      vintage = character(),
      cluster = character(),
      region = character(),
      year = integer(),
      duration = numeric(),
      duration.lo = numeric(),
      duration.up = numeric(),
      duration.fx = numeric(),
      stringsAsFactors = FALSE
    ),
    # inp2out = input capacity / output capacity, dimensionless. The charger
    # rating relative to the discharger. Same bound semantics as `duration`:
    # `.fx` ties them (one bidirectional inverter), `.lo`/`.up` let the model
    # size them apart. Default [1, 1] -- symmetric, which is what a storage
    # without a separate charger has always been.
    inp2out = data.frame(
      vintage = character(),
      cluster = character(),
      region = character(),
      year = integer(),
      inp2out = numeric(),
      inp2out.lo = numeric(),
      inp2out.up = numeric(),
      inp2out.fx = numeric(),
      stringsAsFactors = FALSE
    ),
    # inp2stg = input capacity / storing capacity, 1/hours -- a charging
    # C-rate. Unlike the two ratios above there is NO binding default: the
    # constraint exists only where a bound is declared (and only for storages
    # whose charging AND storing parts both carry capacity variables), so a
    # storage saying nothing keeps its charger and reservoir untied.
    inp2stg = data.frame(
      vintage = character(),
      cluster = character(),
      region = character(),
      year = integer(),
      inp2stg = numeric(),
      inp2stg.lo = numeric(),
      inp2stg.up = numeric(),
      inp2stg.fx = numeric(),
      stringsAsFactors = FALSE
    ),
    cycle = "ANNUAL",
    geoframe = character(),
    region = character(),
    weather = data.frame(
      vintage = character(),
      cluster = character(),
      weather = character(),
      unit = character(),
      transform = character(),
      stg.waf.lo = numeric(),
      stg.waf.up = numeric(),
      stg.waf.fx = numeric(),
      inp.waf.lo = numeric(),
      inp.waf.fx = numeric(),
      inp.waf.up = numeric(),
      out.waf.lo = numeric(),
      out.waf.fx = numeric(),
      out.waf.up = numeric(),
      inp.weff = numeric(),
      out.weff = numeric(),
      stg.weff = numeric(),
      stringsAsFactors = FALSE
    ),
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


# Reject the pre-refactor column spellings ---------------------------------
#
# `.storage_deprecated_args()` runs inside `newStorage()`/`update()` only, so a
# DESERIALISED object bypasses it entirely. Every `.rds` written before the
# `inp.`/`out.`/`stg.` prefixes existed carries `cap.up` in `@capacity` and keys
# plus capacity in `@input` -- columns no mapping now reads. Without this check
# such a model loads clean and solves with the store simply absent: no error, no
# warning, a silently different answer. Validity is the only place that catches
# it, because it is the only thing that runs on `readRDS()`.
.storage_decl_cols <- c("comm", "unit", "cap2act")
.storage_key_cols  <- c("vintage", "cluster", "region", "year")
.storage_part_cols <- local({
  q <- c("stock", outer(c("cap", "ncap", "ret"), c("lo", "up", "fx"),
                        paste, sep = "."))
  list(capacity = as.vector(outer(c("out", "inp", "stg"), q, paste, sep = ".")),
       invcost  = as.vector(outer(c("out", "inp", "stg"),
                                  c("invcost", "wacc", "payback", "eac", "retcost"),
                                  paste, sep = ".")),
       fixom    = paste0(c("out", "inp", "stg"), ".fixom"))
})

# v0.80: `cinp.*` / `cout.*` (and their weather twins) were availability factors
# wearing a flow name. The bound the model builds is
# `cinp.up * cap2act * cap * pTimesliceShare[s]` -- a per-capacity availability
# factor, which is exactly what `af` means everywhere else, and the name read as
# a flow limit in commodity units. Renamed onto the same `inp.`/`out.` prefixes
# the cost and capacity slots already carry. A hard break, so the old name is an
# error rather than a silent no-op -- but one that names its replacement.
.storage_renamed_cols <- c(
  stats::setNames(paste0("inp.af.",  c("lo", "up", "fx")),
                  paste0("cinp.",  c("lo", "up", "fx"))),
  stats::setNames(paste0("out.af.",  c("lo", "up", "fx")),
                  paste0("cout.",  c("lo", "up", "fx"))),
  stats::setNames(paste0("inp.waf.", c("lo", "up", "fx")),
                  paste0("wcinp.", c("lo", "up", "fx"))),
  stats::setNames(paste0("out.waf.", c("lo", "up", "fx")),
                  paste0("wcout.", c("lo", "up", "fx"))))

# The storing part carries the `stg.` prefix its capacity and cost columns
# already use, and the per-part efficiencies and variable costs are dotted like
# every other part column. Old spellings are renamed with a deprecation warning
# in `newStorage()`/`update()`, and silently in a deserialized object by
# `.upgrade_storage_inp2stg()`. Keyed by slot: `cost` is an old name only in
# `@target`.
.storage_dotted_cols <- list(
  af      = stats::setNames(paste0("stg.af.", c("lo", "up", "fx")),
                            paste0("af.", c("lo", "up", "fx"))),
  weather = stats::setNames(paste0("stg.waf.", c("lo", "up", "fx")),
                            paste0("waf.", c("lo", "up", "fx"))),
  seff    = c(stgeff = "stg.eff", inpeff = "inp.eff", outeff = "out.eff"),
  varom   = c(stgcost = "stg.varom", inpcost = "inp.varom",
              outcost = "out.varom"),
  target  = c(af.target = "stg.af.target", cost = "stg.af.cost")
)

# Rename the old spellings in a named list of slot data; returns the list and
# the renamed pairs, new names keyed by "@slot$old".
.storage_rename_dotted <- function(slots) {
  done <- character()
  for (sl in intersect(names(.storage_dotted_cols), names(slots))) {
    x <- slots[[sl]]
    if (is.null(x) || is.null(names(x))) next
    map <- .storage_dotted_cols[[sl]]
    hit <- names(x) %in% names(map)
    if (!any(hit)) next
    old <- names(x)[hit]
    clash <- intersect(map[old], names(x))
    if (length(clash)) {
      stop("storage @", sl, ": both the old and the new spelling are given (",
           paste0("`", names(map)[match(clash, map)], "` and `", clash, "`",
                  collapse = ", "), ")", call. = FALSE)
    }
    names(x)[hit] <- map[old]
    slots[[sl]] <- x
    done <- c(done, stats::setNames(map[old], paste0("@", sl, "$", old)))
  }
  list(slots = slots, renamed = done)
}

setValidity("storage", function(object) {
  bad <- character()
  for (role in c("input", "output", "storage")) {
    ok <- if (role == "storage") .storage_decl_cols[1:2] else .storage_decl_cols
    x <- setdiff(names(slot(object, role)), ok)
    if (length(x)) bad <- c(bad, sprintf(
      "@%s holds the declaration only (%s); found %s", role,
      paste(ok, collapse = ", "), paste(x, collapse = ", ")))
  }
  for (nm in c("af", "weather")) {
    hit <- intersect(names(slot(object, nm)), names(.storage_renamed_cols))
    if (length(hit)) bad <- c(bad, sprintf(
      "@%s: %s renamed -- %s", nm,
      if (length(hit) > 1) "columns" else "column",
      paste(sprintf("`%s` is now `%s`", hit, .storage_renamed_cols[hit]),
            collapse = ", ")))
  }
  for (nm in names(.storage_part_cols)) {
    ok <- c(.storage_key_cols, .storage_part_cols[[nm]])
    x <- setdiff(names(slot(object, nm)), ok)
    if (length(x)) bad <- c(bad, sprintf(
      "@%s: unknown column%s %s -- parameters are prefixed inp./out./stg. now",
      nm, if (length(x) > 1) "s" else "", paste(x, collapse = ", ")))
  }
  if (length(bad)) paste0("storage '", object@name, "': ",
                          paste(bad, collapse = "; ")) else TRUE
})

setMethod("initialize", "storage", function(.Object, ...) {
  .refuse_initialize_dots("storage", "newStorage", ...)
  .Object
})

# `@charge` -> `@startLevel` (v0.80) ------------------------------------------
#
# Renamed twice, and the second rename changed the semantics deliberately.
#
# `@charge` was documented as "pre-charged level at the beginning of the
# operational cycle" but was implemented as an additive term in the level
# balance at EVERY timeslice the user gave a row for. Since the balance is
# cyclic there is no "beginning", so a row with no `timeslice` was broadcast to
# every slice by the usual NA wildcard -- 8760 unpriced injections on an hourly
# calendar where one was meant. That was the form the shipped example used.
#
# `@startLevel` keeps the additive behaviour but takes the slice out of the
# user's hands: it is added ONCE PER CYCLE at the first timeslice of the cycle,
# derived from the calendar and `@cycle`. Dropping the `timeslice` column is
# what removes the wildcard trap -- there is no longer anything to leave unset.
#
# It is free to the model, by design and unavoidably: a store that ends a cycle
# below where it started has consumed an endowment nobody paid for. Being
# additive, the level at
# the first slice is `startLevel + carried-over`, i.e. >= startLevel, not equal
# to it; the model may end the cycle empty and make it exact.
#
# Hydro inflow does NOT belong here -- use a `supply` (weather-driven, with
# `ava.up` so spilling is free) feeding the storage.
.storage_deprecated_args <- function(args, name = "") {
  # `newStorage()` defaults both formals to `data.frame()`, so "supplied" has to
  # mean "carries rows" -- `!is.null()` alone is TRUE for every call. Same
  # reasoning as the `nonempty` filter in `.tech_lifespan_args()`.
  .given <- function(x) {
    if (is.null(x)) return(FALSE)
    if (is.data.frame(x)) return(nrow(x) > 0L)
    if (is.list(x)) return(length(x) > 0L)
    length(x) > 0L
  }
  rn <- .storage_rename_dotted(args)
  if (length(rn$renamed)) {
    args <- rn$slots
    warning("storage", if (nzchar(name)) paste0(" '", name, "'"), ": ",
            "renamed column", if (length(rn$renamed) > 1) "s", " -- ",
            paste0("`", names(rn$renamed), "` is now `", rn$renamed, "`",
                   collapse = ", "), call. = FALSE)
  }
  # `commodity` is an ARGUMENT, not a slot. Fill whichever roles were not named;
  # an explicitly named role always wins. Doing this at construction (rather
  # than leaving `@commodity` as a fallback) is what stops an object carrying
  # two answers to "what does this consume" -- and what makes `update()`
  # unambiguous.
  if (!is.null(args$commodity)) {
    cm <- as.character(args$commodity)
    cm <- cm[!is.na(cm) & nzchar(cm)]
    if (length(cm)) {
      for (role in c("input", "output", "storage")) {
        if (!.given(args[[role]])) {
          # nothing supplied for this role -- it is exactly the default
          args[[role]] <- data.frame(comm = cm, stringsAsFactors = FALSE)
        } else if (!("comm" %in% names(args[[role]]))) {
          # Data supplied WITHOUT a commodity, e.g. `storage = list(invcost =)`
          # next to `commodity = "ELC"`. Replacing the frame here (as this did)
          # silently threw that data away -- and it is precisely the shape the
          # documented examples use, so a battery priced per MWh lost its energy
          # cost without a word. Add the commodity to the supplied rows instead.
          x <- as.data.frame(args[[role]])
          args[[role]] <- if (length(cm) == 1L) {
            cbind(comm = cm, x, stringsAsFactors = FALSE)
          } else {
            # several default commodities: every supplied row applies to each
            merge(data.frame(comm = cm, stringsAsFactors = FALSE), x)
          }
        }
      }
    }
    args$commodity <- NULL
  }

  # `cap2act` at the top level applies to BOTH power sides.
  #
  # Not a formal and not a slot, so it would otherwise fall through `...` into
  # `.data2slots()` and be dropped silently. `cap2act` is the declaration slots'
  # own content, so the shorthand fills whichever power side did not name one.
  # `@storage` never gets it -- energy is energy at any resolution.
  if (!is.null(args$cap2act)) {
    c2a <- args$cap2act
    for (role in c("input", "output")) {
      x <- args[[role]]
      if (is.null(x) || !.given(x)) {
        args[[role]] <- data.frame(cap2act = c2a, stringsAsFactors = FALSE)
      } else {
        x <- as.data.frame(x)
        if (!("cap2act" %in% names(x))) x$cap2act <- c2a
        args[[role]] <- x
      }
    }
    args$cap2act <- NULL
  }

  # A role slot DECLARES: `comm`, `unit`, `cap2act` and nothing else. Every
  # parameter lives in `@capacity`/`@invcost`/`@fixom` under an `inp.`/`out.`/
  # `stg.` prefix, so there is exactly one home per quantity and no fold.
  #
  # This USED to accept `output = list(cap.up = )` and quietly move it. That
  # convenience was the second route this class was refactored to remove, so it
  # is now an error that names the column to write instead -- silence here would
  # mean a capacity that no mapping reads and a store that is simply absent.
  .DECL <- c("comm", "unit", "cap2act")
  .PREFIX <- c(input = "inp", output = "out", storage = "stg")
  .HOME <- c(stock = "capacity", cap = "capacity", ncap = "capacity",
             ret = "capacity", invcost = "invcost", wacc = "invcost",
             payback = "invcost", eac = "invcost", retcost = "invcost",
             fixom = "fixom")
  for (role in c("input", "output", "storage")) {
    if (!.given(args[[role]])) next
    x <- args[[role]]
    extra <- setdiff(names(as.data.frame(x)), .DECL)
    # `@storage` holds ENERGY on both sides, so it has no cap2act to convert.
    if (role == "storage") extra <- union(extra, intersect(names(as.data.frame(x)), "cap2act"))
    if (!length(extra)) next
    pre <- .PREFIX[[role]]
    home <- unname(.HOME[sub("[.](lo|up|fx)$", "", extra)])
    known <- !is.na(home)
    msg <- paste0("storage", if (nzchar(name)) paste0(" '", name, "'") else "",
                  ": `", role, "` holds the declaration only (",
                  paste(if (role == "storage") .DECL[1:2] else .DECL,
                        collapse = ", "), ").")
    # A misplaced parameter gets the column to write; an unrecognised name is a
    # different mistake and saying "move `frobnicate` to `frobnicate`" helps
    # nobody -- name the two cases separately.
    if (any(known)) {
      msg <- paste0(msg, "
  Move ",
                    paste0("`", extra[known], "`", collapse = ", "), " to ",
                    paste(unique(paste0("`", home[known], "$", pre, ".",
                                        extra[known], "`")), collapse = ", "),
                    ".")
    }
    if (any(!known)) {
      msg <- paste0(msg, "
  Not a storage parameter: ",
                    paste0("`", extra[!known], "`", collapse = ", "), ".")
    }
    stop(msg, call. = FALSE)
  }

  # `charge`/`inflow` became `@startLevel` in v0.80 and the shim is gone as of
  # v0.90. Refused by name, because the SEMANTICS changed with the rename: the
  # old slots added their value at every timeslice given, `@startLevel` adds it
  # once per cycle at the first slice. Silently accepting the old spelling would
  # change what the model means, not just what it is called.
  for (old_nm in c("charge", "inflow")) {
    if (!.given(args[[old_nm]])) { args[[old_nm]] <- NULL; next }
    stop("`storage@", old_nm, "` was renamed to `@startLevel` in energyRt ",
         "v0.80 and is no longer accepted (v0.90). It is not a pure rename: ",
         "`@startLevel` is added ONCE PER CYCLE at the first timeslice, where ",
         "`@", old_nm, "` added its value at every timeslice given. For a ",
         "weather-driven inflow profile use a `supply` feeding the storage.",
         call. = FALSE)
  }

  # `cap2stg` was renamed to `@duration` in v0.80 and the compatibility shim is
  # gone as of v0.90. Refused by name so the message states the replacement --
  # the generic unknown-slot error would only list `duration` among 24 others.
  if (.given(args$cap2stg)) {
    stop("`storage@cap2stg` was renamed to `@duration` in energyRt v0.80 and ",
         "is no longer accepted (v0.90). It is the same number: the ratio of ",
         "storing to (dis)charging capacity, i.e. how long the store runs at ",
         "its rated output.", call. = FALSE)
  }

  # `duration` is a BOUND now, and `.pack_bounds_long()` reads only the
  # `.lo`/`.up`/`.fx` suffixes. A bare `duration` column -- which is what both
  # the `duration = 6` scalar shorthand and every pre-v0.80 `cap2stg` produce --
  # would therefore be read as nothing at all, silently untying the store's
  # energy from its power. Normalise it to `duration.fx`, which is what "an
  # N-hour battery" has always meant. An explicit bound always wins.
  # `duration` and `inp2out` are both RATIO bounds and normalise identically.
  # `.pack_bounds_long()` reads only the `.lo`/`.up`/`.fx` suffixes, so a bare
  # column -- which is what the scalar shorthand and every pre-v0.80 `cap2stg`
  # produce -- would be read as nothing at all, silently untying the two
  # capacities it is supposed to link.
  .norm_ratio <- function(x, nm) {
    if (is.null(x)) return(x)
    fx <- paste0(nm, ".fx"); lo <- paste0(nm, ".lo"); up <- paste0(nm, ".up")
    if (is.numeric(x) && is.null(dim(x)) && is.null(names(x))) {
      # an unnamed number means the ratio is FIXED
      out <- data.frame(as.numeric(x), stringsAsFactors = FALSE)
      names(out) <- fx
      return(out)
    }
    if (is.list(x) && !is.data.frame(x)) x <- as.data.frame(x, stringsAsFactors = FALSE)
    if (!is.data.frame(x)) return(x)
    # An absent column must read as a column of NAs, not NULL: `!is.na(NULL)` is
    # `logical(0)` and `TRUE & logical(0)` is `logical(0)`, which silently
    # collapses the whole vector and moves nothing.
    col <- function(d, k) if (is.null(d[[k]])) rep(NA_real_, nrow(d)) else as.numeric(d[[k]])
    if (nm %in% names(x)) {
      if (is.null(x[[fx]])) x[[fx]] <- NA_real_
      bare  <- !is.na(x[[nm]])
      given <- !is.na(col(x, fx)) | !is.na(col(x, lo)) | !is.na(col(x, up))
      move <- bare & !given
      x[[fx]][move] <- x[[nm]][move]
      x[[nm]][move] <- NA_real_
      if (all(is.na(x[[nm]]))) x[[nm]] <- NULL
    }
    # A ONE-SIDED range means the other side is open, not the default. The
    # parameter defaults to [1, 1] so a storage saying nothing keeps the legacy
    # tie; that must not leak into a deliberate `.up = 8`, which would otherwise
    # also impose `.lo = 1`.
    if (any(c(lo, up) %in% names(x))) {
      if (is.null(x[[lo]])) x[[lo]] <- NA_real_
      if (is.null(x[[up]])) x[[up]] <- NA_real_
      one_sided <- is.na(col(x, fx)) & xor(is.na(x[[lo]]), is.na(x[[up]]))
      x[[lo]][one_sided & is.na(x[[lo]])] <- 0
      x[[up]][one_sided & is.na(x[[up]])] <- Inf
    }
    x
  }
  if (.given(args$duration)) args$duration <- .norm_ratio(args$duration, "duration")
  if (.given(args$inp2out))  args$inp2out  <- .norm_ratio(args$inp2out, "inp2out")
  if (.given(args$inp2stg))  args$inp2stg  <- .norm_ratio(args$inp2stg, "inp2stg")

  # The pre-part-aware aux capacity couplings coupled ONLY the discharger.
  # HARD BREAK (no aliases): refuse them with the rename, so a model meaning
  # "per unit of energy capacity" cannot silently charge per unit of power.
  if (.given(args$aeff) && is.data.frame(args$aeff)) {
    legacy <- intersect(names(args$aeff),
                        c("cap2ainp", "cap2aout", "ncap2ainp", "ncap2aout"))
    if (length(legacy)) {
      stop("Storage '", name, "': aeff column(s) ",
           paste0("`", legacy, "`", collapse = ", "),
           " are renamed -- they coupled only the DISCHARGER capacity. Use ",
           paste0("`out.", legacy, "`", collapse = ", "),
           " for that meaning, or `inp.`/`stg.` prefixes to couple the ",
           "charger / reservoir capacity instead.", call. = FALSE)
    }
  }

  .check_storage_ratios(args, name)
}

# Slots added to `storage` after objects of it were first serialized.
.storage_late_slots <- c("inp2stg", "target", "cycle")

# Storage cycle ####
# `@cycle` names the timeframe within which the level of a storage closes on
# itself: `"ANNUAL"` for one cycle over the year, or any timeframe above the
# storage's own. Two shorthands are resolved against the calendar: `"year"`,
# the top timeframe, and `"timeframe"`, the parent of the storage's own
# timeframe.
.STORAGE_CYCLE_SHORTHANDS <- c("year", "timeframe")

# The `cycle` argument of newStorage(), with the deprecated logical
# `fullYear` read as `"ANNUAL"` (TRUE) or `"timeframe"` (FALSE).
.storage_cycle_arg <- function(cycle, fullYear = NULL, name = "") {
  if (!is.null(fullYear)) {
    if (!is.logical(fullYear) || length(fullYear) != 1L || is.na(fullYear)) {
      stop("newStorage(fullYear = ) must be TRUE or FALSE; it is deprecated, ",
           "use `cycle`.", call. = FALSE)
    }
    cycle <- if (fullYear) "ANNUAL" else "timeframe"
    .emit("newStorage('", name, "'): `fullYear` is deprecated, use ",
            "`cycle = \"", cycle, "\"`.")
  }
  if (is.logical(cycle) && length(cycle) == 1L && !is.na(cycle)) {
    cycle <- if (cycle) "ANNUAL" else "timeframe"
  }
  if (!is.character(cycle) || length(cycle) != 1L || is.na(cycle) ||
      !nzchar(cycle)) {
    stop("storage '", name, "': `cycle` is the name of one timeframe, e.g. ",
         "\"ANNUAL\", or \"year\" / \"timeframe\".", call. = FALSE)
  }
  cycle
}

# The declared cycle of a storage; of one saved with the logical `fullYear`
# slot, what that slot said.
.storage_cycle <- function(obj) {
  cy <- if (methods::.hasSlot(obj, "cycle")) obj@cycle else character()
  if (length(cy) == 1L && !is.na(cy) && nzchar(cy)) return(as.character(cy))
  fy <- attr(obj, "fullYear", exact = TRUE)
  if (is.null(fy) || isTRUE(fy)) "ANNUAL" else "timeframe"
}

# Whether a declared cycle is the year-wide one. `top` is the top timeframe of
# the calendar.
.cycle_is_year <- function(cycle, top = "ANNUAL") {
  cycle %in% c("year", "ANNUAL", top)
}

# The timeframe a declared cycle names for a storage whose own timeframe is
# `own`, among the timeframes `frames` of the calendar (coarsest first). An
# ancestor of `own` is valid; anything else is an error.
.resolve_storage_cycle <- function(cycle, frames, own, name = "") {
  i <- match(own, frames)
  if (is.na(i)) return(frames[1L])
  if (identical(cycle, "year")) return(frames[1L])
  if (identical(cycle, "timeframe")) return(frames[max(1L, i - 1L)])
  j <- match(cycle, frames)
  if (is.na(j) || (j >= i && i > 1L)) {
    stop("storage '", name, "': `cycle = \"", cycle, "\"` is not a ",
         "timeframe above the storage's own (`", own, "`). The calendar ",
         "has ", paste(frames, collapse = " > "), "; valid cycles here: ",
         paste(c(frames[seq_len(max(1L, i - 1L))], "year", "timeframe"),
               collapse = ", "), ".", call. = FALSE)
  }
  frames[min(j, max(1L, i - 1L))]
}

# The successor of every timeslice of the timeframe `own` when the cycle
# closes within each member of the timeframe `within`: `timeslice` ->
# `timeslicep`, the next one, the last of a member returning to its first.
.cycle_successor <- function(cal, own, within) {
  tt <- as.data.frame(cal@timetable)
  if (!all(c(own, within) %in% names(tt))) return(NULL)
  d <- unique(data.frame(g = as.character(tt[[within]]),
                         s = as.character(tt[[own]]),
                         stringsAsFactors = FALSE))
  nx <- unlist(lapply(split(d$s, factor(d$g, unique(d$g))), function(v) {
    c(v[-1L], v[1L])
  }), use.names = FALSE)
  data.frame(timeslice = d$s[order(match(d$g, unique(d$g)))],
             timeslicep = nx, stringsAsFactors = FALSE)
}

# Bring a `storage` serialized before a late slot existed up to the current
# class definition. Old objects lack the slot, so accessing it errors ("no
# slot of name ..."); add it (S4 slots are attributes) with the prototype
# empty frame. Same device as `.upgrade_summand()`.
.upgrade_storage_inp2stg <- function(s) {
  if (!methods::is(s, "storage")) return(s)
  for (sl in setdiff(.storage_late_slots, names(attributes(s)))) {
    attr(s, sl) <- methods::slot(methods::new("storage"), sl)
  }
  # the logical `fullYear` slot of an earlier version
  fy <- attr(s, "fullYear", exact = TRUE)
  if (!is.null(fy)) {
    attr(s, "cycle") <- if (isTRUE(fy)) "ANNUAL" else "timeframe"
    attr(s, "fullYear") <- NULL
  }
  # old column spellings (`.storage_dotted_cols`)
  sls <- names(.storage_dotted_cols)
  rn <- .storage_rename_dotted(stats::setNames(
    lapply(sls, function(sl) attr(s, sl)), sls))
  if (length(rn$renamed)) {
    for (sl in sls) attr(s, sl) <- rn$slots[[sl]]
  }
  s
}

# TRUE when a storage needs `.upgrade_storage_inp2stg()`.
.storage_needs_upgrade <- function(s) {
  if (!all(.storage_late_slots %in% names(attributes(s)))) return(TRUE)
  if (!is.null(attr(s, "fullYear", exact = TRUE))) return(TRUE)
  any(vapply(names(.storage_dotted_cols), function(sl) {
    any(names(attr(s, sl)) %in% names(.storage_dotted_cols[[sl]]))
  }, logical(1)))
}

# Upgrade every storage in a model (in each repository) so legacy models
# serialized before the slot interpolate cleanly. Called once at the top of
# interp_mod(), beside .upgrade_model_summands().
.upgrade_model_storages <- function(mod) {
  for (i in seq_along(mod@data)) {
    rp <- mod@data[[i]]
    if (!methods::is(rp, "repository")) next
    objs <- rp@data
    hit <- FALSE
    for (j in seq_along(objs)) {
      o <- objs[[j]]
      if (methods::is(o, "storage") && .storage_needs_upgrade(o)) {
        objs[[j]] <- .upgrade_storage_inp2stg(o)
        hit <- TRUE
      }
    }
    if (hit) mod@data[[i]]@data <- objs
  }
  mod
}

# `@target` tier labels: a missing or NA `tier` is the tier "1". Never a
# wildcard -- one untiered row standing for every tier would stack its price
# once per tier.
.storage_tier_labels <- function(d) {
  d <- as.data.frame(d)
  if (!nrow(d)) {
    if (!"tier" %in% names(d)) d$tier <- character()
    return(d)
  }
  tr <- if ("tier" %in% names(d)) as.character(d$tier) else rep(NA_character_, nrow(d))
  tr[is.na(tr) | !nzchar(tr)] <- "1"
  d$tier <- tr
  d
}

# The `tier` set: every tier label used by a storage of the model.
.storage_tiers <- function(mod) {
  out <- character()
  for (rp in mod@data) {
    if (!methods::is(rp, "repository")) next
    for (o in rp@data) {
      if (!methods::is(o, "storage") || !methods::.hasSlot(o, "target")) next
      d <- o@target
      if (!is.data.frame(d) || !nrow(d)) next
      out <- c(out, .storage_tier_labels(d)$tier)
    }
  }
  sort(unique(out))
}

# Cross-check the three capacity ratios: `inp2out` = inp/out, `inp2stg` =
# inp/stg, `duration` = stg/out. Any two determine the third
# (inp2stg == inp2out / duration), so a fixed triangle must satisfy the
# identity, and a triangle constrained on all three edges is over-determined.
# Runs on the normalised args (bounds in `.lo`/`.up`/`.fx` columns); a key
# column that is absent or NA acts as a wildcard when matching rows across
# the three slots.
.check_storage_ratios <- function(args, name) {
  keys <- c("vintage", "cluster", "region", "year")
  rows <- function(x) if (is.data.frame(x) && nrow(x) > 0) x else NULL
  dur <- rows(args$duration)
  i2o <- rows(args$inp2out)
  i2s <- rows(args$inp2stg)
  if (is.null(dur) || is.null(i2o) || is.null(i2s)) return(args)

  kv <- function(d, i, k) if (k %in% names(d)) d[[k]][i] else NA
  compat <- function(a, ia, b, ib) {
    for (k in keys) {
      va <- kv(a, ia, k); vb <- kv(b, ib, k)
      if (!is.na(va) && !is.na(vb) &&
          as.character(va) != as.character(vb)) return(FALSE)
    }
    TRUE
  }
  col <- function(d, nm) if (nm %in% names(d)) as.numeric(d[[nm]]) else
    rep(NA_real_, nrow(d))
  # A ratio side counts as CONSTRAINING only when it can bind: an opened side
  # (lo <= 0, or up >= 1e6 -- the "switched off" convention) is not a third
  # edge of the triangle, or every storage opening duration + inp2out around
  # a C-rate would warn.
  bounded <- function(d, nm) {
    lo <- col(d, paste0(nm, ".lo"))
    up <- col(d, paste0(nm, ".up"))
    fx <- col(d, paste0(nm, ".fx"))
    (!is.na(fx)) | (!is.na(lo) & lo > 0) | (!is.na(up) & up < 1e6)
  }

  over <- FALSE
  for (id in seq_len(nrow(dur))) {
    for (io in seq_len(nrow(i2o))) {
      if (!compat(dur, id, i2o, io)) next
      for (is_ in seq_len(nrow(i2s))) {
        if (!compat(dur, id, i2s, is_) || !compat(i2o, io, i2s, is_)) next
        f_d <- col(dur, "duration.fx")[id]
        f_o <- col(i2o, "inp2out.fx")[io]
        f_s <- col(i2s, "inp2stg.fx")[is_]
        if (!is.na(f_d) && !is.na(f_o) && !is.na(f_s)) {
          if (f_d > 0 &&
              abs(f_s - f_o / f_d) >
                1e-6 * max(abs(f_s), abs(f_o / f_d), 1e-12)) {
            stop("Storage '", name, "': fixed capacity ratios are ",
                 "inconsistent -- inp2stg.fx (", f_s, ") != inp2out.fx / ",
                 "duration.fx (", f_o, " / ", f_d, " = ",
                 signif(f_o / f_d, 8), "). Any two of the three ratios ",
                 "determine the third.", call. = FALSE)
          }
          next  # a consistent fixed triangle is exact, not over-determined
        }
        if (bounded(dur, "duration")[id] && bounded(i2o, "inp2out")[io] &&
            bounded(i2s, "inp2stg")[is_]) over <- TRUE
      }
    }
  }
  if (over) {
    warning("Storage '", name, "': all three capacity ratios (duration, ",
            "inp2out, inp2stg) are constrained on overlapping keys. Any two ",
            "determine the third; inconsistent ranges will surface as an ",
            "infeasible model.", call. = FALSE)
  }
  args
}

# The three fixed capacity ratios pin one storage part's capacity to another's:
# `inp2out` = inp/out, `duration` = stg/out, `inp2stg` = inp/stg. A stock
# declared on one part therefore STATES the other's, so an undeclared
# counterpart is derived rather than read as a hard zero -- which, through a
# fixed ratio, forces the declared part's capacity to zero as well and makes the
# model infeasible with nothing naming the cause. Where both sides are declared
# the ratio is an identity to check, not a value to fill.
.STG_STOCK_LINKS <- list(
  list(ratio = "inp2out",  num = "inp.stock", den = "out.stock"),
  list(ratio = "duration", num = "stg.stock", den = "out.stock"),
  list(ratio = "inp2stg",  num = "inp.stock", den = "stg.stock")
)

# Derive (or check) the stock of every storage part a fixed ratio determines.
# Runs on ONE storage object; see `.derive_storage_part_stock()` for the model.
.stg_stock_from_ratios <- function(obj) {
  cap <- as.data.frame(obj@capacity)
  if (!NROW(cap)) return(list(obj = obj, filled = 0L))
  keys <- c("vintage", "cluster", "region", "year")
  stocks <- unique(unlist(lapply(.STG_STOCK_LINKS, `[`, c("num", "den"))))
  for (cl in stocks) if (!cl %in% names(cap)) cap[[cl]] <- NA_real_

  kv <- function(d, i, k) if (k %in% names(d)) d[[k]][i] else NA
  compat <- function(a, ia, b, ib) {
    for (k in keys) {
      va <- kv(a, ia, k); vb <- kv(b, ib, k)
      if (!is.na(va) && !is.na(vb) &&
          as.character(va) != as.character(vb)) return(FALSE)
    }
    TRUE
  }
  spec <- function(d, i) sum(vapply(keys, function(k) !is.na(kv(d, i, k)),
                                    logical(1)))
  cell <- function(i) {
    bits <- vapply(keys, function(k) {
      v <- kv(cap, i, k)
      if (is.na(v)) NA_character_ else paste0(k, " ", as.character(v))
    }, character(1))
    bits <- bits[!is.na(bits)]
    if (!length(bits)) "every cell" else paste(bits, collapse = ", ")
  }
  # the fixed ratio that applies to capacity row `ic`: a key that is absent or
  # NA is a wildcard, and the most specific matching row wins
  fx_for <- function(ic, ratio) {
    rd <- tryCatch(as.data.frame(slot(obj, ratio)), error = function(e) NULL)
    fxc <- paste0(ratio, ".fx")
    if (is.null(rd) || !NROW(rd) || !fxc %in% names(rd)) return(NA_real_)
    hit <- which(vapply(seq_len(nrow(rd)), function(ir)
      !is.na(rd[[fxc]][ir]) && compat(cap, ic, rd, ir), logical(1)))
    if (!length(hit)) return(NA_real_)
    sp <- vapply(hit, function(ir) spec(rd, ir), integer(1))
    best <- hit[sp == max(sp)]
    vals <- unique(as.numeric(rd[[fxc]][best]))
    if (length(vals) > 1L) {
      stop("Storage '", obj@name, "': ", fxc, " is declared more than once at ",
           cell(ic), " with different values (",
           paste(signif(vals, 8), collapse = ", "),
           "). Narrow the keys so one row applies.", call. = FALSE)
    }
    vals[[1]]
  }
  close_enough <- function(a, b) {
    abs(a - b) <= 1e-6 * max(abs(a), abs(b), 1e-12)
  }

  filled <- 0L
  repeat {
    changed <- FALSE
    for (ic in seq_len(nrow(cap))) {
      for (lk in .STG_STOCK_LINKS) {
        fx <- fx_for(ic, lk$ratio)
        if (is.na(fx)) next
        a <- as.numeric(cap[[lk$num]][ic])
        b <- as.numeric(cap[[lk$den]][ic])
        if (!is.na(a) && !is.na(b)) {
          if (!close_enough(a, b * fx)) {
            stop("Storage '", obj@name, "': ", lk$num, " (", signif(a, 8),
                 ") and ", lk$den, " (", signif(b, 8), ") disagree with ",
                 lk$ratio, ".fx (", signif(fx, 8), ") at ", cell(ic),
                 " -- expected ", lk$num, " = ", signif(b * fx, 8), ".\n",
                 "  A fixed ratio determines one part's stock from the ",
                 "other's: declare one of them, or correct the ratio.",
                 call. = FALSE)
          }
        } else if (is.na(a) && !is.na(b)) {
          cap[[lk$num]][ic] <- b * fx
          filled <- filled + 1L
          changed <- TRUE
        } else if (!is.na(a) && is.na(b) && fx > 0) {
          cap[[lk$den]][ic] <- a / fx
          filled <- filled + 1L
          changed <- TRUE
        }
      }
    }
    if (!changed) break
  }
  if (filled > 0L) obj@capacity <- cap
  list(obj = obj, filled = filled)
}

# Model-wide pass: every storage object's part stock completed from its fixed
# ratios, before any map is built -- a derived `inp.stock` is what brings the
# charger part into being (`mStorageInpCap` takes `pStorageInpStock` as a
# source), so this cannot run after the membership maps.
.derive_storage_part_stock <- function(mod, verbose = FALSE) {
  filled <- 0L
  touched <- character()
  walk <- function(r) {
    for (j in seq_along(r@data)) {
      el <- r@data[[j]]
      if (methods::is(el, "repository")) {
        r@data[[j]] <- walk(el)
      } else if (methods::is(el, "storage")) {
        res <- .stg_stock_from_ratios(el)
        if (res$filled > 0L) {
          r@data[[j]] <- res$obj
          filled <<- filled + res$filled
          touched <<- c(touched, el@name)
        }
      }
    }
    r
  }
  for (i in seq_along(mod@data)) {
    if (methods::is(mod@data[[i]], "repository")) mod@data[[i]] <- walk(mod@data[[i]])
  }
  if (filled > 0L && isTRUE(verbose)) {
    .say("  ", filled, " part stock value(s) derived from fixed ratios in ",
         length(unique(touched)), " storage object(s): ",
         paste(utils::head(unique(touched), 5), collapse = ", "))
  }
  mod
}

#' Create new storage object
#'
#' @description Storage type of technological processes with accumulating capacity of a commodity.
#'
#' @details
#' Storage can be used in combination with other processes, such as
#' technologies, supply, or demand to represent complex technological chains,
#' demand or supply technologies with time-shift.
#' Operation of storage includes accumulation, storing, and release
#' of the stored commodity. The storing cycle operates on the ordered
#' time-timeslices of the commodity timeframe. The cycle is looped either
#' on an annual basis (last time-timeslice of a year follows the first time
#' timeslice of the same year) or within the parent time-frame (for example,
#' when commodity time-frame is "HOUR" and the parent time-frame is "DAY" then
#' the storage cycle will be a calendar day).
#'
#' @param name `r get_slot_doc("storage", "name")`
#' @param desc `r get_slot_doc("storage", "desc")`
#' @param units `r get_slot_doc("storage", "units")`
#' @param commodity convenience shorthand: the commodity used for whichever of
#'   `input`, `output` and `storage` do not name their own. A battery is
#'   `commodity = "ELC"` and nothing else; a hydrogen store is
#'   `commodity = "H2"` with `input`/`output` naming `"ELC"`. There is no
#'   `@commodity` slot -- this is folded into the three roles at construction,
#'   so the object never carries two answers.
#' @param aux `r get_slot_doc("storage", "aux")`
#' @param geoframe `r get_slot_doc("storage", "geoframe")`
#' @param region `r get_slot_doc("storage", "region")`
#' @param cluster `r get_slot_doc("storage", "cluster")`
#' @param vintage `r get_slot_doc("storage", "vintage")`
#' @param start deprecated, use the `start` column of `vintage`.
#' @param end deprecated, use the `end` column of `vintage`.
#' @param olife deprecated, use the `olife` column of `vintage`.
#' @param input `r get_slot_doc("storage", "input")`
#' @param output `r get_slot_doc("storage", "output")`
#' @param storage `r get_slot_doc("storage", "storage")`
#' @param startLevel `r get_slot_doc("storage", "startLevel")`
#' @param seff `r get_slot_doc("storage", "seff")`
#' @param aeff `r get_slot_doc("storage", "aeff")`
#' @param af `r get_slot_doc("storage", "af")`
#' @param inp2out `r get_slot_doc("storage", "inp2out")`
#' @param inp2stg `r get_slot_doc("storage", "inp2stg")`
#' @param fixom `r get_slot_doc("storage", "fixom")`
#' @param varom `r get_slot_doc("storage", "varom")`
#' @param target `r get_slot_doc("storage", "target")`
#' @param invcost `r get_slot_doc("storage", "invcost")`
#' @param capacity `r get_slot_doc("storage", "capacity")`
#' @param duration `r get_slot_doc("storage", "duration")`
#' @param cycle `r get_slot_doc("storage", "cycle")`
#' @param fullYear deprecated, use `cycle`: `TRUE` is `cycle = "ANNUAL"`,
#'   `FALSE` is `cycle = "timeframe"`.
#' @param weather `r get_slot_doc("storage", "weather")`
#' @param optimizeRetirement `r get_slot_doc("storage", "optimizeRetirement")`
#' @param misc `r get_slot_doc("storage", "misc")`
#' @param ... further named slots of the class, set on the new object.
#' @return storage object
#'
#' @name newStorage
#' @family storage process
#' @rdname storage
#' @export
#' @examples
#' STG1 <- newStorage(
#'   name = "STG1",
#'   desc = "Storage description",
#'   commodity = "electricity",
#'   region = "R1",
#'   start = data.frame(region = "R1", start = 0),
#'   end = data.frame(region = "R1", end = 1),
#'   olife = data.frame(region = "R1", olife = 20),
#'   startLevel = data.frame(
#'     # region = "R1",
#'     year = 2020,
#'     startLevel = 0.1
#'   ),
#'   seff = data.frame(
#'     # region = "R1",
#'     # year = 2020,
#'     # timeslice = "HOUR",
#'     stg.eff = 0.999,
#'     inp.eff = 0.9,
#'     out.eff = 0.9
#'   ),
#'   aeff = data.frame(
#'     acomm = "electricity",
#'     region = "R1",
#'     year = 2020,
#'     # timeslice = "HOUR",
#'     stg2ainp = 0.9,
#'     cinp2ainp = 0.1,
#'     cout2ainp = 0.2,
#'     stg2aout = 0.9,
#'     cinp2aout = 0.9,
#'     cout2aout = 0.9,
#'     out.cap2ainp = 0.9,
#'     out.cap2aout = 0.9,
#'     stg.ncap2ainp = 0.9,
#'     out.ncap2aout = 0.9,
#'     ncap2stg = 0.9
#'   ),
#'   af = data.frame(
#'     region = "R1", year = 2020, timeslice = "HOUR",
#'     stg.af.lo = 0.9, stg.af.up = 0.9, stg.af.fx = 0.9, inp.af.up = 0.9,
#'     inp.af.fx = 0.9, inp.af.lo = 0.9, out.af.up = 0.9,
#'     out.af.fx = 0.9, out.af.lo = 0.9
#'   ),
#'   fixom = data.frame(region = "R1", year = 2020, out.fixom = 0.9),
#'   varom = data.frame(
#'     region = "R1", year = 2020, timeslice = "HOUR",
#'     inp.varom = 0.9, out.varom = 0.9, stg.varom = 0.9
#'   ),
#'   invcost = data.frame(
#'     region = "R1", year = 2020, out.invcost = 0.9,
#'     out.wacc = 0.09, out.payback = 10, out.retcost = 0.9
#'   ),
#'   capacity = data.frame(
#'     region = "R1", year = 2020, out.stock = 0.9,
#'     out.cap.lo = 0.9, out.cap.up = 0.9, out.cap.fx = 0.9, out.ncap.lo = 0.9,
#'     out.ncap.up = 0.9, out.ncap.fx = 0.9, out.ret.lo = 0.9, out.ret.up = 0.9,
#'     out.ret.fx = 0.9
#'   ),
#'   duration = 1,
#'   cycle = "ANNUAL",
#'   weather = data.frame(
#'     weather = "sunny",
#'     stg.waf.lo = 0.9,
#'     stg.waf.up = 0.9,
#'     stg.waf.fx = 0.9, inp.waf.lo = 0.9,
#'     inp.waf.fx = 0.9, inp.waf.up = 0.9, out.waf.lo = 0.9, out.waf.fx = 0.9,
#'     out.waf.up = 0.9
#'   ),
#'   optimizeRetirement = FALSE,
#'   misc = list()
#'   )
newStorage <- function(
    name = "",
    desc = "",
    commodity = character(),
    aux = data.frame(),
    geoframe = character(),
    region = character(),
    start = data.frame(),
    end = data.frame(),
    olife = data.frame(),
    input = data.frame(),
    output = data.frame(),
    storage = data.frame(),
    startLevel = data.frame(),
    seff = data.frame(),
    aeff = data.frame(),
    af = data.frame(),
    fixom = data.frame(),
    varom = data.frame(),
    target = data.frame(),
    invcost = data.frame(),
    capacity = data.frame(),
    cluster = data.frame(),
    vintage = data.frame(),
    duration = NULL,
    inp2out = NULL,
    inp2stg = NULL,
    cycle = "ANNUAL",
    weather = data.frame(),
    optimizeRetirement = FALSE,
    units = data.frame(),
    misc = list(),
    ...,
    fullYear = NULL
    ) {
  args <- list(
    desc = desc,
    units = units,
    commodity = commodity,
    aux = aux,
    geoframe = geoframe,
    region = region,
    cluster = cluster,
    vintage = vintage,
    start = start,
    end = end,
    olife = olife,
    input = input,
    output = output,
    storage = storage,
    startLevel = startLevel,
    seff = seff,
    aeff = aeff,
    af = af,
    fixom = fixom,
    varom = varom,
    target = target,
    invcost = invcost,
    capacity = capacity,
    duration = duration,
    inp2out = inp2out,
    inp2stg = inp2stg,
    cycle = .storage_cycle_arg(cycle, fullYear, name),
    weather = weather,
    optimizeRetirement = optimizeRetirement,
    misc = misc,
    ...)
  # fold the deprecated `start`/`end`/`olife` arguments into `vintage`
  args <- .tech_lifespan_args(args)
  # fold the deprecated `charge` into `inflow`, and warn on a wildcard injection
  args <- .storage_deprecated_args(args, name)
  do.call(.data2slots, c(list("storage", name), args))
}


#' @param object storage object.
#'
#' @rdname update
#'
#' @family storage update
#' @keywords storage update
#' @export
setMethod("update", signature(object = "storage"),
          function(object, ...) {
  # fold the deprecated `start`/`end`/`olife` arguments into `vintage` before
  # they reach `.data2slots()`, which no longer knows those slot names
  args <- .tech_lifespan_args(list(...))
  args <- .storage_deprecated_args(args, tryCatch(object@name, error = function(e) ""))
  object <- .upgrade_storage_inp2stg(object)
  do.call(.data2slots, c(list("storage", object), args))
})
