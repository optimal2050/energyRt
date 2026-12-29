## data-raw/topia_modules.R
## Build the packaged `topia_modules` -- a kit of energyRt building blocks and
## scenario levers for the TOPIA teaching model, mirroring the structure of
## IDEEA::ideea_modules. Region layouts (R1/R3/R7/R11) are assembled on the
## sampled `d365_h24_1dps` calendar by the local `build_topia()` below (the same
## explicit steps the "TOPIA I: building the model" vignette walks through).
##
## Naming conventions (see the vignette's "Conventions" section):
##   * set elements (regions, commodities, technologies) are UPPER-CASE, so the
##     model behaves identically on case-sensitive (GLPK/Pyomo/JuMP) and
##     case-insensitive (GAMS) backends;
##   * supply objects  -> SUP_*  ; renewable resources -> RES_* ;
##     storage -> STG_* ; trade -> TRD_* (bi-directional TBD_*) ;
##     export -> EXP_*  ; import -> IMP_*.
##
## Run: pkgload::load_all(".") ; source("data-raw/topia_modules.R") ; devtools::document()

if (!isNamespaceLoaded("energyRt")) library(energyRt)
library(usethis)

# Renewable-target lever: a minimum renewable (SOL/WIN/HYD) generation floor that
# grows by year, expressed as a share of national electricity demand. Single term
# (renewable output >= floor) so it binds cleanly.
#
# `weights` (`timeslice`, `weight`) is the calendar's: the floor is a share of
# the YEAR's demand, and on a sampled calendar a slice stands for `weight`
# slices of the year, so the output of each slice is counted that many times.
res_share_lever <- function(years, growth, annual_demand, nreg,
                            ren = c("ESOL", "EWIN", "EHYD"),
                            share = c(0.65, 0.85), weights = NULL) {
  tot <- annual_demand * growth * nreg                 # ~national demand, PJ
  sh  <- seq(share[1], share[2], length.out = length(years))
  term <- list(variable = "vTechOut", for.sum = list(tech = ren))
  if (!is.null(weights) && any(weights$weight != 1)) {
    term$mult <- data.frame(timeslice = as.character(weights$timeslice),
                            value = weights$weight, stringsAsFactors = FALSE)
  }
  newConstraint(name = "RES_SHARE", eq = ">=",
    for.each = data.frame(year = years, comm = "ELC"),
    term1 = term,
    rhs = data.frame(year = years, rhs = sh * tot), defVal = 0)
}

# Assemble a complete TOPIA electricity kit for `regions` on `calendar`.
# ── TOPIA's own calendars ────────────────────────────────────────────────────
# energyRt ships GENERIC calendars only (data-raw/calendars.R); the symmetric
# unit calendars below are TOPIA's and travel with the model.
#
# TOPIA runs on TWO calendars: `d365_h24`, the hourly year the measured
# profiles are served at and the shipped model is built on, and its sample
# `d365_h24_1dps` (one day per season), which the region kits use. Both hold
# real hours at `HOUR`, where `ELC` is declared; a typical-day calendar
# (`s4_h24`) holds the average day of each season, not dated days.
#
# Every share is a power of 1/4, so weights are exactly 4 (and 16) and the unit
# kits' objectives come out as small integers. No catalog entry can serve this:
# timescales' `s4` is day-proportional (0.2466/0.2521/0.2521/0.2493).
unit_calendars <- list(
  unit_s4 = newCalendar(
    make_timetable(list(SEASON = paste0("S", 1:4))),
    name = "unit_s4",
    desc = "Unit calendar: 4 equal seasons (share 1/4 each, weight 4)"
  ),
  # The four members of the inner frame are 1/16 of a year each -- 547.5
  # hours, a six-hour daypart repeated across the season -- so the frame is
  # HOURTYPE, not HOUR. Naming them hours would claim a length they do not
  # have, and anything carrying state between timeslices would be scaled by
  # it. The shares stay exactly 1/16 so the kits' objectives remain integers.
  unit_s4h4 = newCalendar(
    make_timetable(list(
      SEASON   = paste0("S", 1:4),
      HOURTYPE = paste0("H", 1:4)
    )),
    name = "unit_s4h4",
    desc = paste("Unit calendar: 4 seasons x 4 dayparts, 16 timeslices",
                 "(share 1/16 each)")
  )
)

# name -> object for the builders below: the shipped generic list plus TOPIA's
topia_calendars <- c(en_calendars, unit_calendars)

# ── resource geography ───────────────────────────────────────────────────────
# Each resource is CONCENTRATED rather than spread evenly: one zone dominates
# coal, another gas, and hydro and nuclear sit in named regions. That is what
# gives the mid-level fuel corridors a direction and the regions distinct
# prices -- with an endowment in every region nothing would ever flow.
#
# Coal and gas are balanced at the ZONE (`commodity@geoframe`), so their
# endowments and rest-of-world imports are declared AT the zone: `@region` on a
# strict class (supply / import / export / trade / demand / storage) must match
# the commodity's own level. Hydro is an hourly region-level resource, and
# nuclear is restricted by the plant's own `@region`.
#
# Caps are per region OF THE ZONE, so a layout that reaches further into a zone
# gets a proportionally larger pool; costs are USD/GJ, the same unit as the
# fuels' import prices.
#
# The endowment follows the twelve-region design: the lignite basin is `R08`
# in `SW`, so coal is cheapest there; domestic gas is `R03`'s shale in `NW`.
# Because gas is pooled at the ZONE, `R01` -- which carries no transmission at
# all -- can draw fuel from the `NW` pool even though no wire reaches it, and
# must then convert it locally. That is the one import an island can have.
# Coal sits in the interior belt `Z3`, gas in the larger belt `Z4`, so the
# mid-level corridors carry fuel in a direction: `Z2` and `Z5` have neither and
# must buy, and `Z1` -- one region, no wire -- has nothing but its own weather
# and whatever a ship can bring. Caps are per region OF the zone and scale with
# how many of it a layout reaches, so `Z4` (four regions) pools more than `Z2`
# (two). Costs are USD/GJ, the same unit as the import prices below.
.TOPIA_COAL      <- c(Z3 = 150, Z4 = 40)            # PJ/yr per region of zone
.TOPIA_COAL_COST <- c(Z3 = 1.8, Z4 = 2.8)           # USD/GJ
.TOPIA_GAS       <- c(Z4 = 120, Z2 = 25)
.TOPIA_GAS_COST  <- c(Z4 = 4.0, Z2 = 6.0)

# Where the dispatchable fleets and the free resources sit. A region absent
# from a table gets `base` (thermal) or nothing at all (hydro, nuclear). The
# placements follow the resource archetypes: thermal on the fuel, the
# reservoir in the alpine region, run-of-river in the valley, and the pumped
# store where there is head -- the mountain, and the island that has to ride
# through a night alone.
.TOPIA_NUC_REGIONS <- "R04"
.TOPIA_NUC_GW      <- c(R04 = 4)                    # base-year nuclear, GW
.TOPIA_HYD_GW      <- c(R05 = 12, R07 = 6)          # alpine reservoir, valley
.TOPIA_COAL_GW     <- c(R06 = 8, R04 = 4, R08 = 3)  # on the Z3 coal, elsewhere 1
# Sized against the base-year solve: a plant that runs no hour in 2025 is an
# assumption, not a fleet, so the coal, hydro and windiest regions carry none.
.TOPIA_GAS_GW      <- c(R07 = 6, R08 = 4, R09 = 2, R03 = 2, R02 = 1,
                        R01 = 1, R04 = 1, R05 = 1, R06 = 1,
                        R10 = 0, R11 = 0, R12 = 0)
.TOPIA_PSP_GW      <- c(R05 = 4, R01 = 2)

# Base-year VRE fleet, GW per "<region>.<grade>". 2025 starts from a plausible
# build-out rather than empty: the windy coast has part of its best sites
# standing, the sun belt has fixed-tilt solar, and nothing stands where the
# resource is poor. Tracking is new in the horizon and has no legacy fleet.
# The grades are `01` to `03` for wind and `01`, `02` for solar.
.TOPIA_WIN_STOCK <- c(
  "R10.01" = 2.5, "R11.01" = 2.0, "R12.01" = 1.5, "R09.01" = 1.0,
  "R01.01" = 0.4, "R11.02" = 0.5, "R12.02" = 0.4, "R02.02" = 0.3)
.TOPIA_SOL_STOCK <- c(
  "R03.01" = 2.0, "R02.01" = 1.5, "R05.01" = 0.8, "R06.01" = 0.8,
  "R07.01" = 0.6, "R08.01" = 0.6, "R04.01" = 0.5)

build_topia <- function(regions = .topia_regions[1:3],
                         calendar = "d365_h24_1dps",
                         annual_demand = 100,
                         years = c(2025, 2030, 2040, 2050),
                         demand_growth = c(1, 1.1, 1.3, 1.5)) {
  stopifnot(is.character(regions), length(regions) > 0)
  cal  <- topia_calendars[[calendar]]
  if (is.null(cal)) stop("unknown calendar '", calendar, "'")
  prof <- topia_profiles(regions, calendar = calendar)
  # The unit kits declare one series per resource, so the grades the profiles
  # now carry are pooled to the resource before they are read.
  prof$weather <- stats::aggregate(
    wval ~ resource + region + timeslice,
    data = prof$weather, FUN = mean)
  prof$weather$cluster <- NA_character_
  prof$weather <- prof$weather[, c("resource", "cluster", "region",
                                   "timeslice", "wval")]
  mg   <- function(usd_kw) convert("USD/kW", "MUSD/GW", usd_kw)   # -> MUSD/GW

  # the layout's place in the hierarchy: which zones it spans, and how many of
  # each zone's regions it carries (the endowments scale with that)
  zone_of <- stats::setNames(geo$zone, geo$province)
  zones   <- unique(unname(zone_of[regions]))
  zcount  <- table(unname(zone_of[regions]))

  # ---- commodities ----
  # COA and GAS are pooled inside a zone and move between zones on the
  # mid-level corridors below; ELC is balanced at the finest level, so
  # electricity trades region to region.
  COA <- newCommodity("COA", timeframe = "ANNUAL", geoframe = "zone",
    emis = data.frame(comm = "CO2", unit = "kt/PJ", emis = 95))
  GAS <- newCommodity("GAS", timeframe = "ANNUAL", geoframe = "zone",
    emis = data.frame(comm = "CO2", unit = "kt/PJ", emis = 56))
  BIO <- newCommodity("BIO", timeframe = "ANNUAL")
  NUC <- newCommodity("NUC", timeframe = "ANNUAL")
  SOL <- newCommodity("SOL", timeframe = "HOUR")
  WIN <- newCommodity("WIN", timeframe = "HOUR")
  HYD <- newCommodity("HYD", timeframe = "HOUR")
  ELC <- newCommodity("ELC", timeframe = "HOUR")
  CO2 <- newCommodity("CO2", timeframe = "ANNUAL")
  repo_comm <- newRepository("topia_comm",
    COA, GAS, BIO, NUC, SOL, WIN, HYD, ELC, CO2)

  # which concentrated resources this layout actually reaches
  nuc_regs   <- intersect(regions, .TOPIA_NUC_REGIONS)
  hyd_regs   <- intersect(regions, names(.TOPIA_HYD_GW))
  coal_zones <- intersect(zones, names(.TOPIA_COAL))
  gas_zones  <- intersect(zones, names(.TOPIA_GAS))

  # ---- supply: finite domestic endowments, free renewable resources ----------
  # `ava.up` is what makes the geography bite: a region can exhaust its own
  # fuel, and then pays either a corridor (zone trade) or the rest of the world
  # (IMP_*). The pre-0.92 kits declared unbounded supplies, so no fuel ever
  # flowed and every region faced the same price.
  sup_zone <- function(nm, comm, desc, caps, costs, z) {
    if (length(z) == 0) return(NULL)
    newSupply(nm, desc = desc, commodity = comm, region = z,
      supply = data.frame(region = z, cost = unname(costs[z]),
                          ava.up = unname(caps[z]) * as.integer(zcount[z])))
  }
  sup_reg <- function(nm, comm, desc, cost, reg, ava = NULL) {
    if (length(reg) == 0) return(NULL)
    d <- data.frame(region = reg, cost = cost)
    if (!is.null(ava)) d$ava.up <- ava
    newSupply(nm, desc = desc, commodity = comm, region = reg, supply = d)
  }
  supplies <- list(
    SUP_COA = sup_zone("SUP_COA", "COA", "Domestic coal, pooled within a zone",
                       .TOPIA_COAL, .TOPIA_COAL_COST, coal_zones),
    SUP_GAS = sup_zone("SUP_GAS", "GAS", "Domestic gas, pooled within a zone",
                       .TOPIA_GAS, .TOPIA_GAS_COST, gas_zones),
    SUP_BIO = sup_reg("SUP_BIO", "BIO", "Biomass residues, collected locally",
                      8.0, regions, ava = 15),
    SUP_NUC = sup_reg("SUP_NUC", "NUC", "Nuclear fuel assemblies",
                      0.9, nuc_regs),
    RES_SOL = sup_reg("RES_SOL", "SOL", "Solar resource", 0, regions),
    RES_WIN = sup_reg("RES_WIN", "WIN", "Wind resource", 0, regions),
    RES_HYD = sup_reg("RES_HYD", "HYD", "River inflow to the reservoirs",
                      0, hyd_regs))
  supplies <- Filter(Negate(is.null), supplies)
  repo_supply <- newRepository("topia_supply", supplies)

  # ---- rest-of-world trade: fuel imports at a premium, capped ELC exports ----
  # The fuel imports are the unbounded backstop above every domestic cap, and
  # they are declared at the ZONE because that is where the fuels are balanced.
  IMP_COA <- newImport("IMP_COA", desc = "Coal import from the rest of the world",
    commodity = "COA", unit = "PJ", region = zones,
    import = data.frame(region = zones, price = 3.5))
  IMP_GAS <- newImport("IMP_GAS", desc = "LNG import from the rest of the world",
    commodity = "GAS", unit = "PJ", region = zones,
    import = data.frame(region = zones, price = 9.0))
  # export price below new-build LCOE (never build-to-export); exp.up paced by
  # timeslice-shares (~10 PJ/yr/region -- a bare exp.up would be read PER TIMESLICE and
  # the model would front-load the whole reserve into the base year)
  #
  # Restricted to the timeslices ELC is BALANCED at. `@timeslice_share` carries every
  # level (ANNUAL = 1, then day-proportional seasonal/hourly shares), so an unfiltered
  # `10 * share` also wrote an ANNUAL 10 and four seasonal 2.5 bounds. Those
  # read as a nested cap and are not one: only `mExportRowUp` timeslices are read,
  # and it holds the HOUR level alone, so the 20 coarse rows per region were
  # written and silently ignored.
  sl <- as.data.frame(cal@timeslice_share)
  sl <- sl[sl$timeslice %in% as.character(cal@timeframes[["HOUR"]]), , drop = FALSE]
  EXP_ELC <- newExport("EXP_ELC", desc = "Electricity export to the rest of the world",
    commodity = "ELC", unit = "PJ", reserve = 300,
    export = merge(data.frame(region = regions, price = 5.0),
                data.frame(timeslice = sl$timeslice, exp.up = 10 * sl$share)))

  # ---- weather ----
  # One weather object per resource GRADE. Wind comes in site grades -- `01`
  # coastal, `02`, `03` inland -- and solar in two mountings on the same
  # ground, `01` fixed tilt and `02` single-axis tracking. Each is a series of its own,
  # built from different cells or a different mounting, never a scaled copy of
  # one shape: scaling leaves the grades correlated at 1.000 and the model
  # then sees no reason to hold more than one.
  #
  # Which grades exist in a region is read off the shipped series, so the
  # membership is a property of the data rather than a table repeated here.
  wsel <- function(res, cl) {
    w <- prof$weather
    k <- w$resource == res &
      (if (is.na(cl)) is.na(w$cluster) else !is.na(w$cluster) & w$cluster == cl)
    w[k, c("region", "timeslice", "wval")]
  }
  wname <- function(res, cl) if (is.na(cl)) res else paste(res, cl, sep = "_")
  wobj <- function(res, cl, desc) newWeather(wname(res, cl), desc = desc,
    timeframe = "HOUR", weather = wsel(res, cl))
  .cls <- function(res) {
    v <- unique(prof$weather$cluster[prof$weather$resource == res])
    v[order(is.na(v), v)]
  }
  win_cl <- .cls("WWIN")
  sol_cl <- .cls("WSOL")
  WWIN_OBJ <- lapply(win_cl, function(cl)
    wobj("WWIN", cl, paste0("Wind capacity factor, grade ", cl)))
  WSOL_OBJ <- lapply(sol_cl, function(cl)
    wobj("WSOL", cl, paste0("Solar capacity factor, ", cl)))
  WHYD <- wobj("WHYD", NA, "Hydro inflow factor by timeslice and region")

  # (region, cluster) pairs the data offers -- what a technology may build
  .members <- function(res) unique(
    prof$weather[prof$weather$resource == res, c("region", "cluster")])

  # ---- demand ----
  # `demand` is the energy IN the slice, and a slice recurs `weight` times a
  # year, so the annual total is sum(demand * weight) -- not sum(demand).
  # On a sampled calendar the weight carries the repetition, and dividing by
  # the unweighted sum would inflate the year by that factor.
  share <- as.data.frame(cal@timeslice_share)[, c("timeslice", "share", "weight")]
  d0 <- merge(prof$demand, share, by = "timeslice"); d0$w <- d0$load * d0$share
  dem_rows <- do.call(rbind, lapply(seq_along(years), function(i) {
    do.call(rbind, lapply(regions, function(r) {
      dr <- d0[d0$region == r, ]
      data.frame(region = r, year = years[i], timeslice = dr$timeslice,
                 demand = annual_demand * demand_growth[i] * dr$w /
                   sum(dr$w * dr$weight))
    }))
  }))
  DEM_ELC <- newDemand("DEM_ELC", desc = "Electricity demand", commodity = "ELC",
    demand = dem_rows)

  # ---- technologies (names are UPPER-CASE set elements; no prefix required) ----
  # Three ways an existing fleet leaves the system, and the choice carries the
  # modelling story:
  #
  #   stk_keep()    a stock declared in the base year and nothing more. It
  #                 survives to its `olife`, which for hydro and nuclear is
  #                 beyond the horizon -- those plants are refurbished, not
  #                 retired, and nothing in the model forces them out.
  #   stk_decline() a MODERATE exogenous path: the ceiling falls to `share` of
  #                 the base-year fleet by the last milestone. Coal ages out
  #                 faster than gas. Combined with `optimizeRetirement = TRUE`
  #                 it is a ceiling, not a schedule: the model closes a plant
  #                 earlier when the economics say so, and the path only stops
  #                 an ageing fleet from standing forever.
  #   nothing       solar and wind carry no legacy stock worth tracking.
  #
  # The fleets follow the geography above: the coal plants stand on the coal,
  # the gas plants on the gas, hydro and nuclear only where they exist.
  # `start`/`end` bound the years new capacity can be built.
  by <- min(years)
  ey <- max(years)
  stk_keep <- function(gw_by_region) {
    gw <- gw_by_region[gw_by_region > 0]
    if (length(gw) == 0) return(data.frame())
    # BOTH ends, at the same value: `stock` is an exogenous series, and a row
    # in the base year alone leaves every later milestone at the parameter's
    # default of zero -- the fleet would simply disappear after 2025.
    data.frame(region = rep(names(gw), 2),
               year   = rep(c(by, ey), each = length(gw)),
               stock  = rep(unname(gw), 2))
  }
  stk_decline <- function(gw_by_region, share) {
    gw <- gw_by_region[gw_by_region > 0]
    if (length(gw) == 0) return(data.frame())
    data.frame(region = rep(names(gw), 2),
               year   = rep(c(by, ey), each = length(gw)),
               stock  = c(unname(gw), unname(gw) * share))
  }
  # a fleet table -> GW per region of THIS layout, `base` where unnamed
  fleet <- function(tbl, base = 0) stats::setNames(
    ifelse(regions %in% names(tbl), tbl[regions], base), regions)
  thermal <- function(nm, comm, desc, eff, inv, fixom, ...) newTechnology(nm,
    desc = desc,
    input = list(comm = comm, combustion = 1), output = list(comm = "ELC"),
    ceff = data.frame(comm = comm, cinp2use = eff), cap2act = 31.536, fixom = fixom,
    invcost = list(invcost = inv), olife = 30L, start = 2010L,
    optimizeRetirement = TRUE, ...)
  ECOA <- thermal("ECOA", "COA", "Coal-fired power plant, subcritical",
    0.40, mg(2000), 55, end = 2030L,                  # no new coal after 2030
    capacity = stk_decline(fleet(.TOPIA_COAL_GW, 1), 0.3))
  EGAS <- thermal("EGAS", "GAS", "Gas-fired combined-cycle plant",
    0.58, mg(900), 25,
    capacity = stk_decline(fleet(.TOPIA_GAS_GW, 1), 0.6))
  ENUC <- if (length(nuc_regs) > 0) newTechnology("ENUC",
    desc = "Nuclear power plant",
    input = list(comm = "NUC"), output = list(comm = "ELC"),
    ceff = data.frame(comm = "NUC", cinp2use = 0.35), af = data.frame(af.lo = 0.7),
    cap2act = 31.536, fixom = 120, invcost = list(invcost = mg(8000)),
    olife = 50L, start = 2030L,                       # licensing/construction lead
    region = nuc_regs,
    capacity = stk_keep(fleet(.TOPIA_NUC_GW)))
  vre <- function(nm, comm, wname, desc, inv, fixom, olife = 25L, start = 2015L, ...)
    newTechnology(nm, desc = desc,
      input = list(comm = comm), output = list(comm = "ELC"),
      ceff = data.frame(comm = comm, cinp2use = 1),
      weather = list(weather = wname, comm = comm, waf.up = 1),
      af = data.frame(af.up = 1),
      cap2act = 31.536, fixom = fixom, invcost = list(invcost = inv),
      olife = olife, start = start, ...)
  # Clustered VRE. Each grade is a parallel sub-process with its own series
  # and its own base-year fleet, so "where can this be built, and how good is
  # it there" is answered by the geography rather than by one averaged
  # capacity factor. The technologies carry no capacity ceiling: in the model
  # it is land that limits them.
  # the legacy fleet, as capacity rows at both ends of the horizon (a row in
  # the base year alone leaves every later milestone at the default of zero)
  vre_stock <- function(res) {
    v <- if (identical(res, "WWIN")) .TOPIA_WIN_STOCK else .TOPIA_SOL_STOCK
    p <- do.call(rbind, strsplit(names(v), ".", fixed = TRUE))
    k <- p[, 1] %in% regions
    if (!any(k)) return(NULL)
    d <- data.frame(cluster = rep(p[k, 2], 2L), region = rep(p[k, 1], 2L),
                    year = rep(c(by, ey), each = sum(k)),
                    stock = rep(unname(v[k]), 2L), stringsAsFactors = FALSE)
    # the grades are pooled to the resource above, so the fleet is too: a
    # stock row naming a grade the technology has no roster for is refused
    if (all(is.na(.cls(res)))) {
      d <- stats::aggregate(stock ~ region + year, data = d, FUN = sum)
      d$cluster <- NA_character_
      d <- d[, c("cluster", "region", "year", "stock")]
    }
    d
  }
  vre_cl <- function(nm, comm, res, desc, inv, fixom) {
    cls <- .cls(res)
    newTechnology(nm, desc = desc,
      cluster = data.frame(cluster = cls, stringsAsFactors = FALSE),
      input = list(comm = comm), output = list(comm = "ELC"),
      ceff = data.frame(comm = comm, cinp2use = 1),
      weather = data.frame(cluster = cls, weather = wname(res, cls),
                           comm = comm, waf.fx = 1, stringsAsFactors = FALSE),
      af = data.frame(af.fx = 1),
      capacity = vre_stock(res) %||% data.frame(),
      cap2act = 31.536, fixom = fixom, invcost = list(invcost = inv),
      olife = 25L, start = 2015L)
  }
  ESOL <- vre_cl("ESOL", "SOL", "WSOL", "Solar photovoltaic plant", mg(650), 12)
  EWIN <- vre_cl("EWIN", "WIN", "WWIN", "Onshore wind farm", mg(1300), 35)
  EHYD <- if (length(hyd_regs) > 0)
    vre("EHYD", "HYD", "WHYD", "Reservoir hydropower plant", mg(3000), 45,
        region = hyd_regs,
        capacity = stk_keep(fleet(.TOPIA_HYD_GW)),
        start = 2010L, end = 2010L, olife = 60L)  # window closed: legacy only
  EBIO <- newTechnology("EBIO", desc = "Biomass power plant (carbon-neutral)",
    input  = list(comm = "BIO", combustion = 1), output = list(comm = "ELC"),
    ceff   = data.frame(comm = "BIO", cinp2use = 0.35),
    cap2act = 31.536, fixom = 60, invcost = list(invcost = mg(2200)),
    olife = 30L, start = 2030L, optimizeRetirement = TRUE)

  # ---- storage (STG_*, 4-hour battery on a declining cost path) --------------
  # UNITS, which the pre-0.92 object got wrong: `cap2act` makes the power
  # capacity mean the same thing as a technology's (GW -> PJ/yr), and
  # `@duration` is reservoir energy per unit of POWER capacity, not hours --
  # `vStorageStgCap = pStorageDuration * vStorageOutCap` with no conversion of
  # its own, so 4 hours of a GW discharger is 4 * 0.0036 PJ. The reservoir's
  # cost belongs on `stg.invcost`, which is measured in energy; `out.invcost`
  # prices the discharger per GW. Put on the wrong slot the battery reads as a
  # free reservoir behind a dear converter.
  STG_ELC <- newStorage("STG_ELC",
    desc = "Lithium-ion battery, four-hour reservoir",
    commodity = "ELC", olife = 20L, cap2act = 31.536,
    duration = 4 * 0.0036,
    invcost = data.frame(year = years,
      stg.invcost = convert("USD/kWh", "MUSD/PJ", c(200, 140, 90, 60)),
      out.invcost = convert("USD/kW",  "MUSD/GW", c(150, 130, 110, 90))),
    seff = data.frame(inp.eff = 0.95, out.eff = 0.95))

  # ---- trade: electricity at the finest level, fuels at the mid level -------
  # ELC moves region to region along the SHIPPED corridors (`topia$links`),
  # narrowed to the regions this layout carries; COA and GAS move ZONE to
  # zone, because that is where they are balanced. A corridor inside one zone
  # would be a no-op: both ends would be the same balance.
  #
  # The corridors are read off the frozen network rather than drawn between
  # consecutive codes. A chain over `R01`-`R12` would hand `R01` a line, and
  # `R01` is the remote region: it has no transmission on any layout and has
  # to meet its demand locally in every hour.
  .pairs <- local({
    lk <- topia_links[intersect(regions, rownames(topia_links)),
                      intersect(regions, colnames(topia_links)),
                      drop = FALSE]
    w <- which(lk & upper.tri(lk), arr.ind = TRUE)
    if (!nrow(w)) return(list())
    lapply(seq_len(nrow(w)), function(k)
      c(rownames(lk)[w[k, 1]], colnames(lk)[w[k, 2]]))
  })
  trades <- list()
  if (length(.pairs)) {
    for (.pr in .pairs) {
      r1 <- .pr[1]; r2 <- .pr[2]
      trades[[length(trades) + 1L]] <- newTrade(
        name = paste("TBD_ELC", r1, r2, sep = "_"),
        desc = paste("Bidirectional transmission line", r1, "-", r2),
        commodity = "ELC",
        routes = data.frame(src = c(r1, r2), dst = c(r2, r1)),
        trade  = data.frame(src = c(r1, r2), dst = c(r2, r1), teff = 0.97),
        capacity = data.frame(stock = 1),
        # `capacityVariable = TRUE` used to be passed here; the slot was removed
        # because a trade's capacity is ALWAYS a decision variable now, so TRUE
        # is simply the behaviour
        invcost = data.frame(region = c(r1, r2), invcost = 350),
        # A wheeling charge on the flow, per direction. Without it a built
        # corridor is free to use and only the 3% `teff` loss discourages
        # trade, so regional prices converge further than they should.
        # `markup` is deliberately unset: it is a transfer between the two
        # regions, not a resource cost, and cancels in the objective.
        varom = data.frame(src = c(r1, r2), dst = c(r2, r1),
                           varom = convert("USD/MWh", "MUSD/PJ", 2)),
        olife = list(olife = 50))
    }
  }
  zchain <- intersect(c("NW", "NE", "SW", "SE"), zones)
  for (i in seq_len(max(0, length(zchain) - 1))) {
    z1 <- zchain[i]; z2 <- zchain[i + 1]
    trades[[length(trades) + 1L]] <- newTrade(
      name = paste("TBD_COA", z1, z2, sep = "_"),
      desc = paste("Coal rail corridor", z1, "-", z2),
      commodity = "COA",
      routes = data.frame(src = c(z1, z2), dst = c(z2, z1)),
      trade  = data.frame(src = c(z1, z2), dst = c(z2, z1), teff = 0.99),
      capacity = data.frame(stock = 60),
      invcost = data.frame(region = c(z1, z2), invcost = 20),
      varom = data.frame(src = c(z1, z2), dst = c(z2, z1), varom = 0.3),
      olife = list(olife = 40))
    trades[[length(trades) + 1L]] <- newTrade(
      name = paste("TBD_GAS", z1, z2, sep = "_"),
      desc = paste("Gas pipeline", z1, "-", z2),
      commodity = "GAS",
      routes = data.frame(src = c(z1, z2), dst = c(z2, z1)),
      trade  = data.frame(src = c(z1, z2), dst = c(z2, z1), teff = 0.98),
      capacity = data.frame(stock = 40),
      invcost = data.frame(region = c(z1, z2), invcost = 60),
      varom = data.frame(src = c(z1, z2), dst = c(z2, z1), varom = 0.2),
      olife = list(olife = 40))
  }

  # ---- base repository (order mirrors the TOPIA I vignette) ----
  repo <- newRepository("topia",
    COA, GAS, BIO, NUC, SOL, WIN, HYD, ELC, CO2,
    repo_supply,
    IMP_COA, IMP_GAS, EXP_ELC,
    WHYD,
    ECOA, EGAS, ESOL, EWIN, EBIO, STG_ELC)
  for (ob in c(WWIN_OBJ, WSOL_OBJ)) repo <- add(repo, ob)
  for (ob in list(ENUC, EHYD)) if (!is.null(ob)) repo <- add(repo, ob)
  for (trd in trades) repo <- add(repo, trd)
  repo <- add(repo, DEM_ELC)

  # the hierarchy this layout is solved on: the shipped nation -> zone -> province
  # table narrowed to its own regions, without geometry (the layouts' polygons
  # live in `topia$geoscales`)
  gscale <- geoscales::filter_geoscale(topia_model_geoscale, geoframe = "province",
                                       region = regions,
                                       drop_empty_geoframes = FALSE)

  # ---- scenario levers (pre-built objects) ----
  # CO2_CAP starts near BASE 2020 emissions (~5,000 kt/region) and tightens to a
  # deep cut. CT_CO2: costs are MUSD, emissions kt -> 20-80 USD/t = 0.02-0.08.
  nreg <- length(regions)
  CO2_CAP <- newConstraint(name = "CO2_CAP", eq = "<=",
    for.each = data.frame(year = years, comm = "CO2"),
    term1 = list(variable = "vEmsFuelTot"),
    rhs = data.frame(year = range(years), rhs = c(5000, 2500) * nreg),
    defVal = Inf)
  CT_CO2 <- newTax(name = "CT_CO2", comm = "CO2",
    tax = data.frame(year = range(years), bal = c(0.02, 0.08)))
  RES_SHARE <- res_share_lever(years, demand_growth, annual_demand, nreg,
    ren = c("ESOL", "EWIN", if (length(hyd_regs) > 0) "EHYD"),
    weights = share[, c("timeslice", "weight")])
  NO_NEW_NUC <- if (length(nuc_regs) > 0) newConstraint(name = "NO_NEW_NUC",
    eq = "<=",
    for.each = data.frame(year = years, tech = "ENUC"),
    term1 = list(variable = "vTechNewCap"),
    rhs = 0, defVal = 0)
  # forced early retirement of the fossil fleets: a declining ceiling on the
  # installed coal and on the installed gas capacity of the whole kit (the
  # constraint is per technology and year, summed over the regions;
  # optimizeRetirement lets the model pick which units go). A full fossil exit
  # is infeasible here (must-run nuclear and limited transmission need some
  # firm fossil capacity for peak), so the schedule keeps a firm-backup floor.
  # NOTE: scope for.each to the milestones AFTER the base year -- including the
  # base-year milestone (even with an unbound Inf ceiling) makes the LP
  # infeasible via rhs interpolation.
  EARLY_RET <- newConstraint(name = "EARLY_RET", eq = "<=",
    for.each = expand.grid(year = c(2030, 2040, 2050), tech = c("ECOA", "EGAS"),
                           stringsAsFactors = FALSE),
    term1 = list(variable = "vTechCap"),
    # ceilings on the installed fleet of the whole kit, as multiples of its
    # base-year fleet: coal is held below the path it would otherwise keep,
    # gas below the build-out it would otherwise make
    rhs = data.frame(
      tech = rep(c("ECOA", "EGAS"), each = 3),
      year = rep(c(2030, 2040, 2050), 2),
      rhs  = c(sum(fleet(.TOPIA_COAL_GW, 1)) * c(1.5, 1.2, 0.9),
               sum(fleet(.TOPIA_GAS_GW, 1)) * c(1.0, 1.4, 1.7))),
    defVal = Inf)

  # ---- add-on modules: supply curve, resource clusters, vintages -------------
  # Shipped like the levers: NOT in `repo`. A scenario opts in with
  # `add(mod, kit$<MODULE>, overwrite = TRUE)` -- GAS_CURVE / EWIN_SITES /
  # ENUC_VINT REPLACE the flat SUP_GAS / EWIN / ENUC by name -- so the base
  # kits (and their goldens) are untouched.
  #
  # GAS_CURVE: domestic gas as a 3-step marginal-cost curve (cluster variants
  # via asSupplyCurve) around the flat zone price, at the zone level like the
  # supply it replaces.
  GAS_CURVE <- if (length(gas_zones) > 0) {
    asSupplyCurve(
      newSupply("SUP_GAS", desc = "Domestic gas, stepped marginal cost",
                commodity = "GAS", region = gas_zones,
                supply = data.frame(region = gas_zones,
                                    ava.up = unname(.TOPIA_GAS[gas_zones]) *
                                             as.integer(zcount[gas_zones]))),
      price = c(4, 8, 12))
  }
  # EWIN_SITES: wind split into two resource grades -- GOOD sites keep the
  # base capacity factor but are finite (5 GW/region), POOR sites are
  # down-rated to 60% and unlimited. The classic supply-curve-of-sites: the
  # model fills GOOD first, then pays the lower CF.
  wwin_cf <- prof$weather[prof$weather$resource == "WWIN",
                          c("region", "timeslice", "wval")]
  WWIN_GOOD <- newWeather("WWIN_GOOD", desc = "Wind CF, good sites",
                          timeframe = "HOUR", weather = wwin_cf)
  wwin_poor <- wwin_cf; wwin_poor$wval <- 0.6 * wwin_poor$wval
  WWIN_POOR <- newWeather("WWIN_POOR", desc = "Wind CF, poor sites",
                          timeframe = "HOUR", weather = wwin_poor)
  EWIN_CL <- newTechnology("EWIN",
    desc = "Wind power in two site grades (GOOD finite, POOR down-rated)",
    cluster = data.frame(cluster = c("GOOD", "POOR")),
    input = list(comm = "WIN"), output = list(comm = "ELC"),
    ceff = data.frame(comm = "WIN", cinp2use = 1),
    weather = data.frame(cluster = c("GOOD", "POOR"),
                         weather = c("WWIN_GOOD", "WWIN_POOR"),
                         comm = "WIN", waf.fx = 1),
    af = data.frame(af.fx = 1),
    capacity = data.frame(cluster = "GOOD", year = years, cap.up = 5),
    cap2act = 31.536, fixom = 35, invcost = list(invcost = mg(1300)),
    olife = 25L, start = 2015L)
  EWIN_SITES <- newRepository("EWIN_SITES", WWIN_GOOD, WWIN_POOR, EWIN_CL)
  # ENUC_VINT: two build vintages -- the 2040 generation is cheaper, more
  # efficient, and longer-lived. Same name as the base ENUC, same legacy stock,
  # same single nuclear region.
  ENUC_VINT <- if (length(nuc_regs) > 0) newTechnology("ENUC",
    desc = "Nuclear with two build vintages (v2025, v2040)",
    vintage = data.frame(vintage = c("v2025", "v2040"),
                         start = c(2025L, 2040L), end = c(2039L, NA),
                         olife = c(50L, 60L)),
    input = list(comm = "NUC"), output = list(comm = "ELC"),
    ceff = data.frame(vintage = c("v2025", "v2040"), comm = "NUC",
                      cinp2use = c(0.35, 0.40)),
    af = data.frame(af.lo = 0.7),
    cap2act = 31.536, fixom = 120,
    invcost = data.frame(vintage = c("v2025", "v2040"),
                         invcost = mg(c(8000, 5500))),
    region = nuc_regs,
    capacity = stk_keep(fleet(.TOPIA_NUC_GW)))

  list(regions = regions, calendar = calendar, repo = repo, geoscale = gscale,
       repo_comm = repo_comm, repo_supply = repo_supply,
       DEM_ELC = DEM_ELC,
       WSOL = WSOL_OBJ, WWIN = WWIN_OBJ, WHYD = WHYD,
       ECOA = ECOA, EGAS = EGAS, ENUC = ENUC, ESOL = ESOL, EWIN = EWIN,
       EHYD = EHYD, EBIO = EBIO, STG_ELC = STG_ELC,
       CO2_CAP = CO2_CAP, CT_CO2 = CT_CO2, RES_SHARE = RES_SHARE,
       NO_NEW_NUC = NO_NEW_NUC, EARLY_RET = EARLY_RET,
       GAS_CURVE = GAS_CURVE, EWIN_SITES = EWIN_SITES, ENUC_VINT = ENUC_VINT)
}

# ---- unit kit ---------------------------------------------------------------
# The "unit model": every input is 1 (efficiencies, costs, lifetimes, cap2act,
# demand per slice) on a perfectly symmetric calendar and a single-year
# horizon with discount = 0, so every solved quantity and the objective are
# small integers a reader verifies in their head. Complexity is opt-in through
# add-on modules, each changing the arithmetic by a hand-computable amount.
#
#   base repo (U1):  DEM 1/slice -> E1 activity 4, capacity 4 (peak 1 over
#                    share 1/4 at cap2act 1), fuel 4x1 -> objective 8.
#   U3: PRM exists only in the first region; the other two import ELC over
#       a unit trade chain:
#                    fuel 12 + E1 cap 12 + trade caps 8 + 4 -> objective 36.
#   SOLAR module:    a SELF-CONTAINED solar + storage model -- free resource
#                    ON in half the slices (step levels = 2), storage bridges
#                    the rest: ESUN cap 8 (2 per ON slice over share 1/4) +
#                    storage out cap 4 (discharging 1 in a share-1/4 slice at
#                    cap2act = 1, the same arithmetic as E1 above)
#                    -> objective 12. Layered onto the base
#                    (add, overwrite = TRUE) it stays idle: 12 > 8 is the
#                    merit-order lesson.
#   SUP_CURVE:       SUP_PRM as a 2-step curve (2 units @1 + 2 @2 -> fuel 6,
#                    objective 10 when it replaces the flat supply).
build_unit <- function(regions = .topia_regions[1], calendar = "unit_s4") {
  stopifnot(is.character(regions), length(regions) > 0)
  cal <- topia_calendars[[calendar]]
  if (is.null(cal)) stop("unknown calendar '", calendar, "'")
  lvl <- cal@default_timeframe
  slices <- as.character(cal@timeframes[[lvl]])

  ELC <- newCommodity("ELC", timeframe = lvl)
  PRM <- newCommodity("PRM", timeframe = "ANNUAL")
  SUN <- newCommodity("SUN", timeframe = lvl)

  # the primary resource is an ENDOWMENT of the first region only: single-
  # region kits are self-sufficient, multi-region kits must trade
  SUP_PRM <- newSupply("SUP_PRM", commodity = "PRM",
    supply = data.frame(region = regions[1], cost = 1))
  E1 <- newTechnology("E1", desc = "Unit converter PRM -> ELC",
    input = list(comm = "PRM"), output = list(comm = "ELC"),
    ceff = data.frame(comm = "PRM", cinp2use = 1),
    cap2act = 1, invcost = list(invcost = 1), olife = 1L,
    region = regions[1])
  DEM_ELC <- newDemand("DEM_ELC", commodity = "ELC",
    demand = expand.grid(region = regions, timeslice = slices, demand = 1,
                         stringsAsFactors = FALSE))

  trades <- list()
  if (length(regions) > 1) {
    for (i in seq_len(length(regions) - 1)) {
      r1 <- regions[i]; r2 <- regions[i + 1]
      trades[[length(trades) + 1L]] <- newTrade(
        name = paste("TBD_ELC", r1, r2, sep = "_"), commodity = "ELC",
        routes = data.frame(src = c(r1, r2), dst = c(r2, r1)),
        trade  = data.frame(src = c(r1, r2), dst = c(r2, r1), teff = 1),
        invcost = data.frame(region = c(r1, r2), invcost = 0.5),  # 1 per corridor
        cap2act = 1, olife = list(olife = 1))
    }
  }

  repo <- newRepository("unit", ELC, PRM, SUP_PRM, E1, DEM_ELC)
  for (trd in trades) repo <- add(repo, trd)

  # -- SOLAR module: free on/off resource (+ storage makes it bridge) --------
  prof <- topia_profile("step", levels = 2, calendar = cal, regions = regions)
  RES_SUN <- newSupply("RES_SUN", commodity = "SUN",
    supply = data.frame(region = regions, cost = 0))
  WSUN <- newWeather("WSUN", timeframe = lvl,
    weather = data.frame(region = prof$region, timeslice = prof$timeslice,
                         wval = prof$value))
  ESUN <- newTechnology("ESUN", desc = "Unit solar: free fuel, ON half the year",
    input = list(comm = "SUN"), output = list(comm = "ELC"),
    ceff = data.frame(comm = "SUN", cinp2use = 1),
    weather = list(weather = "WSUN", comm = "SUN", waf.fx = 1),
    af = data.frame(af.fx = 1),
    cap2act = 1, invcost = list(invcost = 1), olife = 1L)

  STG_ELC <- newStorage("STG_ELC", commodity = "ELC", olife = 1L, cap2act = 1,
    invcost = list(out.invcost = 1), duration = 1,
    seff = data.frame(inp.eff = 1, out.eff = 1))

  # self-contained: `newModel(data = kit$SOLAR)` is the storage-bridging model
  # on its own (objective 10); added onto the base repo the shared objects
  # replace identically and the solar chain sits idle (8 < 10)
  SOLAR <- newRepository("SOLAR", ELC, SUN, RES_SUN, WSUN, ESUN, STG_ELC,
                         DEM_ELC)

  SUP_CURVE <- asSupplyCurve(
    newSupply("SUP_PRM", desc = "Unit supply as a 2-step curve",
              commodity = "PRM",
              supply = data.frame(region = regions[1], ava.up = 4)),
    price = c(1, 2))

  list(regions = regions, calendar = calendar, repo = repo,
       DEM_ELC = DEM_ELC, E1 = E1, SUP_PRM = SUP_PRM,
       SOLAR = SOLAR, STG_ELC = STG_ELC, SUP_CURVE = SUP_CURVE)
}

# The milestone is the MIDDLE of its period, which is what `newHorizon()` does
# by default: 2025 alone is the base year, then 2026-2035, 2036-2045 and
# 2046-2055 are represented by 2030, 2040 and 2050. The pre-0.92 horizon passed
# `mid_is_end = TRUE`, so each period's costs were discounted from its LAST
# year -- about five extra years of discounting per period, against everything
# built late.
# Horizons are named for their MILESTONES, not the period end: the `by10`
# intervals run to 2055, but 2050 is the last year the model decides. `BY`
# marks a one-year base year at the front.
# `base_year = 2025` marks the first milestone as GIVEN rather than decided:
# it is solved on its own (`horizon_segment = "base_year"`) and what it holds crosses into
# the projection as stock. The projection then optimises 2030/2040/2050.
horizon_BY2025_50_by10 <- newHorizon(
  period = 2025:2055, intervals = c(1, 10, 10, 10), base_year = 2025,
  name = "BY2025_50_by10",
  desc = "base year 2025, then 10-year intervals; milestones 2025/2030/2040/2050")
# A finer horizon beside the model's own: a short first step, 2026-2027, then
# five-year periods with the milestone in the middle.
horizon_BY2025_2050_by5 <- newHorizon(
  intervals = data.frame(
    start = c(2025, 2026, 2028, 2033, 2038, 2043, 2048),
    mid   = c(2025, 2027, 2030, 2035, 2040, 2045, 2050),
    end   = c(2025, 2027, 2032, 2037, 2042, 2047, 2052)),
  base_year = 2025,
  name = "BY2025_2050_by5",
  desc = paste("base year 2025, 2026-2027, then 5-year intervals;",
               "milestones 2025/2027/2030/2035/2040/2045/2050"))
horizon_BY2025 <- newHorizon(
  period = 2025, name = "BY2025",
  desc = "base year 2025 alone, the single-year horizon for the unit kits")

topia_modules <- list(
  info = paste("TOPIA teaching-model modules. `$electricity` is ONE model --",
               "twelve provinces `R01`..`R12` in five zones, hourly, with a",
               "ready repository `$repo`, the `$geoscale` hierarchy and five",
               "scenario levers (CO2_CAP, CT_CO2, EARLY_RET, GREEN_H2,",
               "FINANCE) --",
               "tangled from the TOPIA I vignette, which is its only authoring",
               "site. `build_topia()` cuts smaller cases out of it.",
               "`$calendars` holds the hourly calendar it runs on and a",
               "sample of it (one day per season), and",
               "`$horizons` the three horizons; `$unit` holds the all-unit-input",
               "models with hand-checkable integer objectives. Mirrors",
               "IDEEA::ideea_modules."),
  # the two calendars TOPIA runs on, and nothing else: `d365_h24` because the
  # measured weather is hourly, and `d365_h24_1dps`, its sample of one day per
  # season, as the small case. The sample records `d365_h24` as its source.
  calendars = en_calendars[c("d365_h24_1dps", "d365_h24")],
  horizons  = list(BY2025_50_by10  = horizon_BY2025_50_by10,
                   BY2025_2050_by5 = horizon_BY2025_2050_by5,
                   BY2025          = horizon_BY2025),
  # Keyed `R<n>` for an n-region layout. `R12` covers the whole map; the
  # smaller kits are PREFIXES of the canonical order, which since the
  # twelve-region freeze means they fill up zone by zone: `R1` is the remote
  # region alone, `R3` is the whole `NW` zone, `R7` adds `NE` and reaches the
  # first `SW` region. (The kit KEYS stay `R<n>` -- they name a size, not a
  # region.)
  electricity = list(
    R1  = build_topia(.topia_regions[1],     calendar = "d365_h24_1dps"),
    R3  = build_topia(.topia_regions[1:3],   calendar = "d365_h24_1dps"),
    R7  = build_topia(.topia_regions[1:7],   calendar = "d365_h24_1dps"),
    R12 = build_topia(.topia_regions[1:12],  calendar = "d365_h24_1dps")
  ),
  # Unit kits: `U<n>` layouts on the symmetric unit calendar; use with
  # `$horizons$BY2025` and `discount = 0` so the objective stays an integer.
  unit = list(
    # the unit kits' own calendars live with the kits -- `unit_s4`/`unit_s4h4`
    # are not shipped in `energyRt::en_calendars`
    calendars = unit_calendars,
    U1 = build_unit(.topia_regions[1],   calendar = "unit_s4"),
    U3 = build_unit(.topia_regions[1:3], calendar = "unit_s4")
  )
)

# sanity: each config has a base repo + the five levers + the add-on modules
for (cfg in names(topia_modules$electricity)) {
  k <- topia_modules$electricity[[cfg]]
  stopifnot(methods::is(k$repo, "repository"),
            all(c("CO2_CAP", "CT_CO2", "RES_SHARE", "NO_NEW_NUC",
                  "EARLY_RET") %in% names(k)),
            methods::is(k$EWIN_SITES, "repository"),
            inherits(k$geoscale, "geoscales::GeoScale"),
            # nuclear sits in R04 alone, so the nuclear objects appear at R7
            !(cfg %in% c("R7", "R12")) || methods::is(k$ENUC, "technology"),
            !(cfg %in% c("R7", "R12")) ||
              methods::is(k$ENUC_VINT, "technology"),
            # A layout has a gas curve only where it reaches a gas-endowed
            # zone. `R1` is the island alone: `Z1` holds one region, carries
            # no transmission and has no domestic fuel, so there is nothing
            # for a supply curve to step.
            !(cfg %in% c("R3", "R7", "R12")) ||
              methods::is(k$GAS_CURVE, "supply"))
}
# `unit` also carries its own `calendars` entry, which is not a kit.
for (cfg in setdiff(names(topia_modules$unit), "calendars")) {
  k <- topia_modules$unit[[cfg]]
  stopifnot(methods::is(k$repo, "repository"),
            methods::is(k$SOLAR, "repository"),
            methods::is(k$STG_ELC, "storage"),
            methods::is(k$SUP_CURVE, "supply"))
}
message("topia_modules configs: ",
        paste(names(topia_modules$electricity), collapse = ", "),
        " | unit: ", paste(names(topia_modules$unit), collapse = ", "))

# (no use_data here: data-raw/topia_assemble.R writes the single dataset)
