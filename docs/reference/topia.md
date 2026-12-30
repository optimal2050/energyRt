# The TOPIA reference dataset

Everything the TOPIA teaching model needs, in one list: the maps of the
imaginary country "Topia", the deterministic weather / demand / stock
profiles, and the kit of ready energyRt building blocks and scenario
levers. Built by `data-raw/topia_maps.R`, `topia_data.R` and
`topia_modules.R`, folded together by `data-raw/topia_assemble.R`.

## Usage

``` r
topia
```

## Format

A named list of seven elements:

- geoscales:

  named list of four
  [geoscales::GeoScale](https://optimal2050.github.io/geoscales/r/reference/GeoScale.html)
  objects (`squares`, `honeycomb`, `island`, `continent`). Each carries
  the same hierarchy – `nation TOPIA -> zone Z1..Z5 -> province` over
  `R01`..`R12` – and that layout's polygons, plus a planar `area`
  weight. This is the dataset's ONLY copy of the geometry: the plain
  `topia$map` and the `topia$geo` hierarchy table were removed in 0.91.
  Get either back with `geoscales::geoscale_geometry(gs, "province")`
  and `geoscales::geoscale_leaftable(gs)`. Every layout draws the same
  twelve provinces in different places, and each assigns the codes so
  that a zone is one contiguous block on that picture. The finest
  geoframe is `province`, not `region`: energyRt uses `region` for a
  model's own spatial dimension, so a geoframe of that name would make
  `level = "region"` ambiguous. `province` is the leaf column
  (`geoscales::geoscale_leaf_column(gs)`), and the province names are in
  `geoscales::geoscale_labels(gs)` together with the zone names
  (`Caldera`, `Capital`, `Highlands`, `Lowlands`, `Coastlands`); the
  nation has none. A map draws them with `labels = TRUE`.

- links:

  a 12 x 12 logical matrix over the provinces: `TRUE` where two
  provinces are joined by an electricity line.

- weather:

  solar / wind / hydro capacity factors and load shapes for the two
  calendars TOPIA runs on, in three weather years: a list with one table
  per calendar, `topia$weather$d365_h24` and
  `topia$weather$d365_h24_1dps`. Columns `dataset`, `resource`
  (`WSOL`/`WWIN`/`WHYD`/`WLOAD`), `region`, `cluster` (the resource
  grade, `NA` where ungraded), `wyear` (the weather year: 2019, 2022 or
  2025), `timeslice` and `wval` (capacity factor, 0-1; for `WLOAD` the
  load relative to the average hour of its year). `timeslice` holds the
  labels of the table's calendar and `region` the province codes. The
  one dataset, `sample`, is the measured graded hourly series on
  `d365_h24` – wind in `01` (exposed coast and ridge), `02` (open
  country) and `03` (inland terrain), solar in `01` (fixed tilt) and
  `02` (single-axis tracking). The `d365_h24_1dps` table holds the rows
  of the hourly one on the timeslices of that sample (one day per
  season), so it carries the same grades.

- demand:

  relative electricity-load shapes of 2025 by province and timeslice,
  one table per calendar as in `weather`. Columns `dataset`, `region`,
  `timeslice` and `load` (relative, mean ~1); scale by a province's
  annual demand and the timeslice shares to get energy per timeslice.

- stock:

  deterministic base-year installed capacity per technology. Columns
  `tech` and `gw`.

- grades:

  the resource grades the measured weather is split into: `resource`,
  `region`, `cluster`, `ann_cf` (annual capacity factor), `avail` (the
  ceiling, GW) and `cells` (how many grid cells it pools). 36 rows – a
  province appears only in the grades its own ground reaches.

- modules:

  the kit – see below.

## Details

The name, pronounced /ˈtoʊpiə/, is Latin *topia*, from Greek *tópos*,
"place".

The profile tables are region-agnostic; expand them to a model's regions
with
[`topia_profiles()`](https://energyRt.org/reference/topia_profiles.md).
For synthetic shapes on any calendar (rather than TOPIA's saved curves)
use
[`topia_profile()`](https://energyRt.org/reference/topia_profile.md).

## The `modules` kit

Mirrors the structure of
[`IDEEA::ideea_modules`](https://ideea-model.github.io/IDEEA/reference/ideea_modules.html).
Assemble a model from a chosen region layout, solve it, and layer the
levers to run scenarios (see the `topia-use` vignette).

- info:

  a description string.

- calendars:

  the two calendars TOPIA runs on: `d365_h24` (365 days x 24 hours,
  8,760 timeslices), the hourly year of the measured graded weather, and
  `d365_h24_1dps` (96), its sample of one day per season, which records
  `d365_h24` as its source. Both hold real hours at the timeframe
  `HOUR`. Another sample, `d365_h24_1dpm` (288), lives in
  [en_calendars](https://energyRt.org/reference/en_calendars.md);
  samples keep `d365_h24`'s timeslice names, so the measured grades
  survive being filtered onto them. The symmetric unit calendars
  (`unit_s4`, 4 equal seasons; `unit_s4h4`, 4x4) ship beside the unit
  kits under `$unit$calendars`, not here.

- horizons:

  planning horizons, named for their MILESTONES rather than the period
  end, with `BY` marking a one-year base year at the front.
  `BY2025_50_by10`, the model's own = milestones 2025/2030/2040/2050, a
  base year then 10-year intervals (its periods run to 2055).
  `BY2025_2050_by5` = milestones 2025, 2027 and every fifth year from
  2030 to 2050: a base year, the two years after it, then 5-year
  intervals. Each milestone is the MID-point of its period, so that is
  where its costs are discounted from. `BY2025` = the base year alone,
  for the unit kits.

- electricity:

  THE model, over all twelve provinces `R01`..`R12`: `repo` (the
  repository), `regions`, `calendar` (the name of the calendar it was
  built for), `geoscale` (its `nation -> zone -> province` hierarchy,
  without geometry – a model MUST carry it, see the examples), and the
  scenario levers `CO2_CAP`, `CT_CO2`, `EARLY_RET`, `GREEN_H2` and
  `FINANCE` (a repository of three objects: investment money in priced
  tiers), which are NOT in `repo` and are added to a scenario on top of
  it. Built by `data-raw/topia_model.R`, which tangles
  `vignettes/topia-build.Rmd` – the vignette is the source, so what it
  documents and what ships cannot drift apart. Smaller cases come from
  [`subset_model_regions()`](https://energyRt.org/reference/subset_model_regions.md),
  not from a saved layout.

  The resources are CONCENTRATED, which is what drives trade: `COA` and
  `GAS` are balanced per ZONE (`commodity@geoframe`) and traded between
  zones on `TBD_COA_*` / `TBD_GAS_*` corridors, with finite `ava.up`
  endowments – the only domestic coal is in `Z4` (Lowlands) and the only
  domestic gas in `Z2` (Capital) – above which `IMP_COA` / `IMP_GAS` are
  the unbounded backstop. Electricity is balanced and traded at the
  province level (`TBD_ELC_*`). Reservoir hydro sits in `R05` (12 GW)
  and the run-of-river valley `R07` (6), the single nuclear station in
  `R04`, and `EGEO`, a must-run geothermal field (`af.fx` 0.9) capped at
  0.6 GW, on the volcanic island `R01`. Costs are USD (MUSD/GW,
  MUSD/PJ).

- unit:

  the "unit model" kits (`U1`, `U3`): every input is 1 on the symmetric
  `unit_s4` calendar, single-year `unit` horizon, `discount = 0`, so
  each variant's objective is a small hand-checkable integer – base `U1`
  solves to exactly 8, `U3` (trade chain from the `W1` endowment) to 36,
  `SUP_CURVE` (2-step unit supply curve replacing the flat supply) to
  10, the self-contained `SOLAR` repository (on/off resource from
  [`topia_profile()`](https://energyRt.org/reference/topia_profile.md) +
  storage bridging) to 10. The arithmetic is written out in
  `data-raw/topia_modules.R` and pinned by `test-unit-model.R`.

## See also

[`topia_profiles()`](https://energyRt.org/reference/topia_profiles.md),
[`topia_profile()`](https://energyRt.org/reference/topia_profile.md),
[en_calendars](https://energyRt.org/reference/en_calendars.md),
[en_horizons](https://energyRt.org/reference/en_horizons.md),
[`asSupplyCurve()`](https://energyRt.org/reference/supply-curve.md), the
TOPIA vignettes, and the article "TOPIA: the model" on the package
website

Other topia:
[`topia_profile()`](https://energyRt.org/reference/topia_profile.md),
[`topia_profiles()`](https://energyRt.org/reference/topia_profiles.md),
[`topia_simulate()`](https://energyRt.org/reference/topia_simulate.md)

## Examples

``` r
names(topia)
#> [1] "geoscales" "links"     "weather"   "demand"    "stock"     "grades"   
#> [7] "modules"  
names(topia$geoscales)
#> [1] "squares"   "honeycomb" "island"    "continent"
names(topia$weather)
#> [1] "d365_h24"      "d365_h24_1dps"
head(topia$weather$d365_h24_1dps)
#>   dataset resource region cluster wyear timeslice wval
#> 1  sample     WSOL    R01      01  2019  d015_h00    0
#> 2  sample     WSOL    R01      01  2019  d015_h01    0
#> 3  sample     WSOL    R01      01  2019  d015_h02    0
#> 4  sample     WSOL    R01      01  2019  d015_h03    0
#> 5  sample     WSOL    R01      01  2019  d015_h04    0
#> 6  sample     WSOL    R01      01  2019  d015_h05    0
topia$stock
#>   tech gw
#> 1 ECOA  6
#> 2 EGAS  3
#> 3 ENUC  2
#> 4 EHYD  5
#> 5 ESOL  1
#> 6 EWIN  1

if (FALSE) { # \dontrun{
gs <- topia$geoscales$honeycomb          # hierarchy + that layout's polygons
geoscales::geoscale_leaftable(gs)        # the province table
plot_geoscale(gs, type = "map")

um <- topia$modules$electricity
mod <- newModel("TOPIA", data = um$repo,
                calendar = topia$modules$calendars$d365_h24_1dps,
                region = um$regions,
                horizon = topia$modules$horizons$BY2025_50_by10,
                discount = 0.05)
mod <- setGeoscale(mod, um$geoscale)
scen <- solve_scenario(interpolate_model(mod, "REF"),
                       solver = solver_options$glpk)

# the unit model: hand-checkable integer objective (8)
uk <- topia$modules$unit$U1
umod <- newModel("UNIT", data = uk$repo,
                 calendar = topia$modules$unit$calendars$unit_s4,
                 region = uk$regions,
                 horizon = topia$modules$horizons$BY2025, discount = 0)
} # }
```
