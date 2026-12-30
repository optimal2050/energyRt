# TOPIA I: building the model

## Overview

**Key functions**

- Declare the system:
  [`newCommodity()`](https://energyRt.org/reference/newCommodity.md),
  [`newSupply()`](https://energyRt.org/reference/newSupply.md),
  [`newDemand()`](https://energyRt.org/reference/newDemand.md),
  [`newTechnology()`](https://energyRt.org/reference/technology.md),
  [`newStorage()`](https://energyRt.org/reference/storage.md),
  [`newTrade()`](https://energyRt.org/reference/newTrade.md).
- Assemble it:
  [`newRepository()`](https://energyRt.org/reference/newRepository.md),
  [`newModel()`](https://energyRt.org/reference/newModel.md),
  [`setGeoscale()`](https://energyRt.org/reference/setGeoscale.md).
- Inspect it: [`draw()`](https://energyRt.org/reference/draw.md),
  [`autoplot()`](https://ggplot2.tidyverse.org/reference/autoplot.html),
  [`plot_trade_map()`](https://energyRt.org/reference/energyRt-deprecated.md).

TOPIA (/ˈtoʊpiə/; Latin *topia*, from Greek *tópos*, “place”) is a
teaching model for energy-system optimization. Its **Reference Energy
System (RES)** links primary resources, conversion technologies,
storage, trade, and electricity demand across up to twelve regions.

The complete model is packaged as `topia$modules$electricity`. Smaller
cases are cut from it with
[`subset_model_regions()`](https://energyRt.org/reference/subset_model_regions.md)
rather than kept as separate saved layouts.

This vignette writes the model object by object. [TOPIA: the
model](https://energyRt.org/articles/topia.html) describes the country
itself: its four maps, the endowment of each province, where the data
comes from, and the functions that build and reduce the model.

## Conventions

TOPIA uses uppercase set elements and typed process names.

- **Set elements are uppercase:** provinces, commodities, technologies,
  groups, and user-defined timeslices use names such as `R01`, `COA`,
  and `ECOA`.

- **Process names carry a type prefix:**

  | Prefix | Process family                                           |
  |--------|----------------------------------------------------------|
  | `SUP_` | supply of a fuel / primary energy (`SUP_COA`, `SUP_GAS`) |
  | `RES_` | supply of a renewable resource (`RES_HYD`)               |
  | `STG_` | storage (`STG_ELC`)                                      |
  | `TRD_` | inter-regional trade (uni-directional)                   |
  | `TBD_` | inter-regional trade (bi-directional, `TBD_ELC_W1_W2`)   |
  | `IMP_` | import from the rest of the world                        |
  | `EXP_` | export to the rest of the world                          |

  Electricity generating technologies use an uppercase mnemonic with `E`
  fixed prefix, such as `ECOA` and `ESOL`.

### Units

TOPIA uses the following units:

| quantity | unit | where it is declared |
|----|----|----|
| electricity, and the renewable resources feeding it | **GWh** | `commodity@units$comm` |
| coal, gas, biomass, nuclear fuel | **PJ** | `commodity@units$comm` |
| emissions | kt | `commodity@units$comm` |
| capacity (plants, storage power, corridors) | GW | `cap2act` fixes the link |
| investment cost | MUSD/GW | `invcost` |
| storage reservoir | GWh, priced MUSD/GWh | `duration`, `stg.invcost` |
| fuel cost, import price | MUSD/PJ (= USD/GJ) | `supply@cost`, `import@price` |

Electricity and renewable-resource flows use GWh; fuels use PJ.
`@units$comm` records the unit but does not convert values. Explicit
conversions appear in:

- `cap2act` – GW of capacity to GWh of annual activity.
- `ceff$use2cact` – the PJ-to-GWh bridge on a fuel-burning plant.
- `trade@cap2act` – GW of corridor capacity to GWh of annual flow.

Conversion efficiency is dimensionless in `ceff$cinp2use`.

``` r

convert("PJ", "GWh", 1) # 277.7778 -- the fuel/electricity bridge
#> [1] 277.7778
convert("GW*year", "GWh", 1) # 8760     -- cap2act for electricity
#> [1] 8760
```

## Provinces and the map

TOPIA’s territory divides into twelve **provinces**, `R01`–`R12`. The
`squares`, `honeycomb`, `island`, and `continent` layouts in
`topia$geoscales` share these codes: each layout draws them in different
places, chosen so that every zone comes out as one compact group of
neighbours, and the model sees only the codes.

Two words are in play and they are not the same one. **`region`** is
energyRt’s own spatial dimension – what `newModel(region = )` takes and
what the `region` column of every parameter table keys on.
**`province`** is the name of TOPIA’s finest geoframe, the level its own
geography is divided at. Here the two coincide: the model is solved on
the twelve provinces, so its regions *are* the provinces. They are kept
apart because a geoframe called `region` would make `level = "region"`
read as the generic dimension rather than as a place in TOPIA’s
hierarchy, and because a real model names its own levels – states,
NUTS2, balancing areas – which is the arrangement this teaches.

`R01` is the remote province. It is detached on two of the four layouts
and carries no transmission at all, so it has to meet its own demand in
every hour from what it holds locally.

``` r

gs <- topia$geoscales$honeycomb
regions <- geoscale_regions(gs, geoframe = "province")
regions
#>  [1] "R01" "R02" "R03" "R04" "R05" "R06" "R07" "R08" "R09" "R10" "R11" "R12"

# the zones the fossil fuels balance on, and where the rest of the world
# reaches the model
zones <- geoscale_regions(gs, geoframe = "zone")
zones
#> [1] "Z1" "Z2" "Z3" "Z4" "Z5"
```

``` r

plot_geoscale(gs, type = "map")
```

![The honeycomb layout.](topia-build_files/figure-html/maps-1.png)

The honeycomb layout.

### Zones: the province hierarchy

The provinces nest into five zones of uneven size and one nation.
`geoscale_leaftable()` returns this hierarchy.

``` r

geo <- as.data.frame(geoscale_leaftable(gs))

# `region` is the ATOM KEY the constructor adds -- a copy of the finest
# geoframe, so a downstream model can always join on one name. It is dropped
# from the printed table because it repeats `province`.
knitr::kable(geo[, setdiff(names(geo), "region")],
             caption = "The province hierarchy")
```

| nation | zone | province |     area |
|:-------|:-----|:---------|---------:|
| TOPIA  | Z1   | R01      | 5.657862 |
| TOPIA  | Z2   | R02      | 5.657862 |
| TOPIA  | Z2   | R03      | 5.657862 |
| TOPIA  | Z3   | R04      | 5.657862 |
| TOPIA  | Z3   | R05      | 5.657862 |
| TOPIA  | Z3   | R06      | 5.657862 |
| TOPIA  | Z4   | R07      | 5.657862 |
| TOPIA  | Z4   | R08      | 5.657862 |
| TOPIA  | Z4   | R09      | 5.657862 |
| TOPIA  | Z4   | R10      | 5.657862 |
| TOPIA  | Z5   | R11      | 5.657862 |
| TOPIA  | Z5   | R12      | 5.657862 |

The province hierarchy {.table}

The zones are deliberately uneven – 1, 2, 3, 4 and 2 provinces. A zone
is where the fossil fuels balance, so its size decides how large a pool
a province can draw on, and an even grouping would have made that
uniform and uninteresting.

| zone | provinces | resource | load |
|----|----|----|----|
| `Z1` | `R01` | the island: the best wind in the model and the least sun, alone and with no wire | small, winter-peaking |
| `Z2` | `R02`–`R03` | the sun: the highest solar yield, little wind, the domestic gas | moderate, evening peak |
| `Z3` | `R04`–`R06` | the firm interior: the nuclear station, the mountain reservoir, the calmest air in the model | large and flat, industrial |
| `Z4` | `R07`–`R10` | the belt: run-of-river, the lignite basin, forestry, and the north-coast wind at its eastern end | mixed |
| `Z5` | `R11`–`R12` | the windy coast: exposed sites at both provinces, poor sun | the largest single load, at `R11` |

Each province is endowed differently, and the endowment is what the
model is about: `R01` an island with no wire and no fuel of its own,
`R02` and `R03` the solar potential with `R03` holding the domestic gas,
`R04` the nuclear incumbent, `R05` the reservoir, `R06` industry, `R07`
run-of-river, `R08` the lignite basin, `R09` forestry and the first
exposed coast, `R10` the most wind land and the largest wind fleet,
`R11` the load centre with the best wind on the mainland, `R12` the tip
of the wind coast.

Solar and wind are available everywhere – what differs is which *grades*
of each a region can offer, and the capacity factor its own weather
delivers. The grades are measured rather than assigned: see “Input
profiles” below.

``` r

gg_geoscale(gs,
  type = "stack", view = "pyramid", direction = "up",
  outline = c("zone"), outline_colour = "black",
  frame = TRUE, frame_fill = alpha("grey60", 0.10)
)
```

![The spatial hierarchy in a 3D
stack.](topia-build_files/figure-html/geoscale-stack-1.png)

The spatial hierarchy in a 3D stack.

## Time resolution

The base calendar is the full hourly year: 365 days of 24 hours, 8,760
timeslices. The measured resource grades below are hourly series, and
the things this model is about – a multi-day lull, a storage cycle, a
corridor that saturates in one hour and idles in the next – only exist
at that resolution. Smaller calendars are cut from it when a case needs
to be quick: `d365_h24_1dps` keeps one day a season and weights it,
which is the same year seen through 96 timeslices.

``` r

calendar <- topia$modules$calendars$d365_h24
autoplot(calendar)
```

![](topia-build_files/figure-html/calendar-1.png)

## Horizon

The horizon contains four milestone years: 2025, 2030, 2040, and 2050.
The first of them is one year wide and the rest stand for ten,
2026-2035, 2036-2045 and 2046-2055, with the milestone in the MIDDLE of
its period – so costs are discounted from the middle of the decade they
represent rather than from its end. A finer horizon ships beside it,
`BY2025_2050_by5`: the base year, 2026-2027, then five-year periods to
2050.

2025 is the **base year**, declared with `base_year =`. A base year is
given rather than decided: it is solved on its own with
`interpolate_model(horizon_segment = "base_year")`, and what it holds
crosses into the projection as stock. The projection then optimises
2030, 2040 and 2050. *TOPIA II: running scenarios* runs both halves.

Marking it also disciplines the input data. Everything standing in 2025
has to be stated as capacity, because the base-year solve will otherwise
build whatever the fleet is short of – and any capacity it builds, or
leaves idle, is a statement about the assumptions rather than about the
system.

``` r

horizon <- topia$modules$horizons$BY2025_50_by10
horizon@base_year
#> [1] 2025
horizon@intervals
#>    start   mid   end  label
#>    <num> <num> <num> <char>
#> 1:  2025  2025  2025   2025
#> 2:  2026  2030  2035   2030
#> 3:  2036  2040  2045   2040
#> 4:  2046  2050  2055   2050
autoplot(horizon)
```

![](topia-build_files/figure-html/horizon-1.png)

## Input profiles

[`topia_profiles()`](https://energyRt.org/reference/topia_profiles.md)
returns weather, demand, and base-year stock profiles for a selected
region set and calendar.

``` r

# `d365_h24` is the hourly year of the MEASURED dataset, with wind in three
# site grades and solar in two mountings. Its sample `d365_h24_1dps` carries
# the same series on one day per season. The dataset holds three weather
# years, 2019, 2022 and 2025; the model is built on 2025, the default.
prof <- topia_profiles(regions = regions, calendar = "d365_h24")
head(prof$weather, 3)
#>   resource cluster region timeslice wval
#> 1     WHYD    <NA>    R01  d001_h00    1
#> 2     WHYD    <NA>    R01  d001_h01    1
#> 3     WHYD    <NA>    R01  d001_h02    1
# head(prof$stock, 3) # !!! should not be here, stock is not a profile
```

## Commodities

The model has eleven commodities. `COA` and `GAS` are annual zone-level
commodities; `BIO`, `WST`, `NUC`, `LANDS`, `LANDW`, and `CO2` are
annual; and `HYD`, `H2`, and `ELC` are hourly. Electricity is balanced
by region. Solar and wind carry no fuel: their technologies are driven
by a weather profile and consume nothing but land. The two land
commodities are separate pools, so solar siting and wind siting do not
compete for the same hectares.

``` r

COA <- newCommodity(
  name = "COA",
  desc = "Steam coal",
  unit = "PJ",
  timeframe = "ANNUAL", # no sub-annual balances
  geoframe = "zone", # balancing on zone-level makes it moving freely
  # between all regions in each zone
  emis = data.frame(
    comm = "CO2",
    unit = "kt/PJ",
    emis = 95
  )
)

GAS <- newCommodity(
  name = "GAS",
  desc = "Natural gas",
  unit = "PJ",
  timeframe = "ANNUAL",
  geoframe = "zone",
  emis = data.frame(
    comm = "CO2",
    unit = "kt/PJ",
    emis = 56
  )
)

BIO <- newCommodity(
  name = "BIO",
  desc = "Biomass residues, carbon-neutral",
  unit = "PJ",
  timeframe = "ANNUAL",
  geoframe = "province" # TOPIA's finest geoframe
)

# `limtype` is the balance's inequality. Every other commodity here takes the
# default "LO" -- supply must cover demand and surplus is allowed to go
# nowhere. Waste is the one commodity that cannot: it arises whether or not
# anyone wants it, and it has to be disposed of. "FX" makes the balance an
# equality, so the waste a province produces must be burnt, not spilled.
WST <- newCommodity(
  name = "WST",
  desc = "Municipal and industrial waste, must be disposed of",
  unit = "PJ",
  timeframe = "ANNUAL",
  geoframe = "province",
  limtype = "FX"
)

NUC <- newCommodity(
  name = "NUC",
  desc = "Nuclear fuel assemblies",
  unit = "PJ",
  timeframe = "ANNUAL"
)

HYD <- newCommodity(
  name = "HYD",
  desc = "River inflow",
  unit = "GWh",
  timeframe = "HOUR"
)

LANDS <- newCommodity(
  name = "LANDS",
  desc = "Land suitable for solar siting",
  unit = "km2",
  timeframe = "ANNUAL",
  geoframe = "province"
)

LANDW <- newCommodity(
  name = "LANDW",
  desc = "Land suitable for wind siting",
  unit = "km2",
  timeframe = "ANNUAL",
  geoframe = "province",
  # tiers, not labels: exposed coast, open country and inland terrain must not
  # pool, so the commodity becomes one balance per tier and a clustered wind
  # farm draws on the tier its own cluster names. The three tiers match the
  # measured wind grades -- a region holds land in a tier only where its own
  # cells reach that grade.
  cluster = data.frame(
    cluster = c("01", "02", "03"),
    desc = c("exposed coast and ridge", "open country", "inland terrain"),
    order = 1:3
  )
)

H2 <- newCommodity(
  name = "H2",
  desc = "Hydrogen, lower heating value",
  unit = "GWh",
  timeframe = "HOUR",
  geoframe = "province"
)

ELC <- newCommodity(
  name = "ELC",
  desc = "Electricity",
  unit = "GWh",
  timeframe = "HOUR"
)

CO2 <- newCommodity(
  name = "CO2",
  desc = "Carbon dioxide",
  unit = "kt",
  timeframe = "ANNUAL"
)

repo_commodities <- newRepository(
  name = "topia_commodities",
  COA, GAS, BIO, WST, NUC, LANDS, LANDW, HYD, H2, ELC, CO2
)
```

## Supply and resources

Each fossil fuel comes from one zone and one only: coal from `Z4`, where
the lignite basin is, gas from `Z2`, where the shale is. The other zones
have neither, so everything they burn arrives over a corridor or from
the rest of the world – which is what gives the map a direction and the
corridors something to carry. `R01` is the exception twice over: it is
alone in `Z1`, so it is in neither fuel’s zone and no wire reaches it
either. It burns the biomass available in every region, runs on its own
weather, and buys the rest from the rest of the world. Nuclear fuel is
supplied in `R04`. For zone-pooled fuels, `ava.up` applies to the entire
zone.

None of the three is a single price. A resource gets dearer as it is
used up – the accessible seam first, then the deep one – and that is a
**supply curve**: the quantity split into steps, each dearer than the
last, declared as `cluster`s of one supply object. The model buys the
cheap step first because it is cheaper, not because anything orders it
to.

``` r

# A curve that does not move is a snapshot. Both fossil curves travel: the
# quantity on every step grows as more of the resource becomes reachable,
# while the price goes the other way for coal (mechanization outruns
# depletion) and the same way for gas (the easy fields go first).
fuel_steps <- data.frame(
  cluster = c("S1", "S2", "S3"),
  order = 1:3
)

fuel_path <- tibble::tribble(
  ~fuel,  ~year, ~price_x, ~volume_x,
  "COA",   2025,     1.00,      1.00,
  "COA",   2030,     0.95,      1.10,
  "COA",   2040,     0.88,      1.25,
  "COA",   2050,     0.80,      1.40,
  "GAS",   2025,     1.00,      1.00,
  "GAS",   2030,     1.05,      1.15,
  "GAS",   2040,     1.15,      1.35,
  "GAS",   2050,     1.30,      1.50
)

# The 2025 curve, which the path above moves. `asSupplyCurve()` is the
# shortcut when a curve stands still -- its `price` is absolute, so it cannot
# carry a trajectory, and the steps are written out instead.
fuel_base <- tibble::tribble(
  ~fuel, ~region,   ~cluster, ~price0, ~ava0,
  "COA",  "Z4",      "S1",       1.4,    100,
  "COA",  "Z4",      "S2",       1.8,    100,
  "COA",  "Z4",      "S3",       2.6,    100,
  "GAS",  "Z2",      "S1",       3.2,    120,
  "GAS",  "Z2",      "S2",       4.0,    120,
  "GAS",  "Z2",      "S3",       5.6,    120
)

# every step meets every year, which is the expansion wanted here -- said
# out loud, because dplyr warns about a many-to-many join it has to infer
fuel_supply <- fuel_base |>
  left_join(fuel_path, by = "fuel", relationship = "many-to-many") |>
  mutate(cost = price0 * price_x, ava.up = ava0 * volume_x) |>
  select(fuel, region, cluster, year, ava.up, cost) |>
  arrange(fuel, cluster, year)

coa_supply <- fuel_supply |> filter(fuel == "COA") |> select(-fuel)
gas_supply <- fuel_supply |> filter(fuel == "GAS") |> select(-fuel)

knitr::kable(
  coa_supply,
  digits = 2,
  caption = "Coal: three steps, each cheaper and larger over the horizon"
)
```

| region | cluster | year | ava.up | cost |
|:-------|:--------|-----:|-------:|-----:|
| Z4     | S1      | 2025 |    100 | 1.40 |
| Z4     | S1      | 2030 |    110 | 1.33 |
| Z4     | S1      | 2040 |    125 | 1.23 |
| Z4     | S1      | 2050 |    140 | 1.12 |
| Z4     | S2      | 2025 |    100 | 1.80 |
| Z4     | S2      | 2030 |    110 | 1.71 |
| Z4     | S2      | 2040 |    125 | 1.58 |
| Z4     | S2      | 2050 |    140 | 1.44 |
| Z4     | S3      | 2025 |    100 | 2.60 |
| Z4     | S3      | 2030 |    110 | 2.47 |
| Z4     | S3      | 2040 |    125 | 2.29 |
| Z4     | S3      | 2050 |    140 | 2.08 |

Coal: three steps, each cheaper and larger over the horizon {.table}

``` r


SUP_COA <- newSupply(
  name = "SUP_COA",
  desc = "Domestic coal, pooled within a zone",
  units = data.frame(
    activity = "PJ",
    costs = "MUSD"
  ),
  commodity = "COA",
  unit = "PJ",
  region = "Z4",
  cluster = fuel_steps |>
    mutate(desc = c("open cast", "shallow seam", "deep seam")),
  supply = coa_supply
)

SUP_GAS <- newSupply(
  name = "SUP_GAS",
  desc = "Domestic gas, pooled within a zone",
  units = data.frame(
    activity = "PJ",
    costs = "MUSD"
  ),
  commodity = "GAS",
  unit = "PJ",
  region = "Z2",
  cluster = fuel_steps |>
    mutate(desc = c("associated gas", "conventional", "tight")),
  supply = gas_supply
)
autoplot(SUP_GAS, style = "map", map = gs)
```

![](topia-build_files/figure-html/supply-fuels-1.png)

``` r



# Biomass follows the land rather than the geology: the forestry region is
# plentiful and cheap, the arid west and the load centre thin and dear. Three
# steps per region -- the easy quarter, the bulk, and the tail that has to be
# collected from far away.
bio <- tibble::tribble(
  ~region, ~bio_PJ, ~bio_cost,
  "R01",      10,       9.5,
  "R02",      12,       9.0,
  "R03",      18,       8.0,
  "R04",      35,       7.0,
  "R05",      40,       6.5,
  "R06",      35,       7.0,
  "R07",      50,       5.5,
  "R08",      45,       6.0,
  "R09",      65,       4.8,
  "R10",      25,       7.5,
  "R11",      15,       9.0,
  "R12",      20,       8.5
)

bio_steps <- data.frame(
  cluster = c("S1", "S2", "S3"),
  desc = c("residues at the mill", "field collection", "long haul"),
  order = 1:3
)

# `asSupplyCurve()` prices steps in ABSOLUTE terms, which would flatten the
# regional spread above, so the steps are written out: each region keeps its
# own price level and the three steps scale around it.
bio_supply <- bio |>
  tidyr::crossing(bio_steps["cluster"]) |>
  mutate(
    share = c(S1 = 0.25, S2 = 0.45, S3 = 0.30)[cluster],
    mult  = c(S1 = 0.75, S2 = 1.00, S3 = 1.50)[cluster],
    ava.up = bio_PJ * share,
    cost = bio_cost * mult
  ) |>
  select(region, cluster, ava.up, cost) |>
  arrange(match(region, regions), cluster)

knitr::kable(
  head(bio_supply, 6),
  digits = 2,
  caption = "Biomass supply steps, the first two regions"
)
```

| region | cluster | ava.up |  cost |
|:-------|:--------|-------:|------:|
| R01    | S1      |    2.5 |  7.12 |
| R01    | S2      |    4.5 |  9.50 |
| R01    | S3      |    3.0 | 14.25 |
| R02    | S1      |    3.0 |  6.75 |
| R02    | S2      |    5.4 |  9.00 |
| R02    | S3      |    3.6 | 13.50 |

Biomass supply steps, the first two regions {.table}

``` r


SUP_BIO <- newSupply(
  name = "SUP_BIO",
  desc = "Biomass residues, collected locally",
  units = data.frame(
    activity = "PJ",
    costs = "MUSD"
  ),
  commodity = "BIO",
  unit = "PJ",
  region = regions,
  cluster = bio_steps,
  supply = bio_supply
)
autoplot(SUP_BIO, style = "map", map = gs, param = "cost")
```

![](topia-build_files/figure-html/supply-fuels-2.png)

``` r

autoplot(SUP_BIO)
```

![](topia-build_files/figure-html/supply-fuels-3.png)

``` r



# Waste follows people, not land: the load centre produces the most and the
# land-rich, lightly loaded provinces the least -- the opposite gradient to
# forestry biomass above, which is what makes the two resources interesting on
# the same map. The quantity is proportional to each province's electricity
# demand and sums to 45 PJ, around one per cent of generation once burnt.
#
# `ava.up` caps the arising rather than fixing it: this much waste is there to
# be burnt, free at the gate, and the plant takes as much of it as it wants.
# Fixing it would instead force waste into the years before `EBIO`'s vintage
# opens, where the "FX" balance above leaves nowhere for it to go, and no
# horizon that models those years could solve. The equality still does its
# work: nothing that arises may be spilled, and a free fuel is taken before a
# priced one, so waste is burnt first wherever `EBIO` is built.
wst <- tibble::tribble(
  ~region, ~wst_PJ,
  "R01",      1.4,
  "R02",      2.5,
  "R03",      2.8,
  "R04",      4.5,
  "R05",      3.9,
  "R06",      6.4,   # the industrial province
  "R07",      3.6,
  "R08",      4.5,
  "R09",      3.4,
  "R10",      2.2,   # land-rich and lightly loaded: the least waste
  "R11",      6.7,   # the load centre: the most
  "R12",      3.1
)
stopifnot(abs(sum(wst$wst_PJ) - 45) < 1e-8)

# The ceiling is the same in every milestone, the base year included: waste
# follows people and does not wait for a power station. Whether any of it is
# burnt is the model's choice, so the arising can stand from 2025 although
# `EBIO`'s vintage opens in 2030.
wst_supply <- wst |>
  tidyr::crossing(year = c(2025L, 2030L, 2040L, 2050L)) |>
  mutate(ava.up = wst_PJ, cost = 0) |>
  select(region, year, ava.up, cost)

SUP_WST <- newSupply(
  name = "SUP_WST",
  desc = "Waste arising, free at the gate and not to be spilled",
  units = data.frame(
    activity = "PJ",
    costs = "MUSD"
  ),
  commodity = "WST",
  unit = "PJ",
  region = regions,
  supply = wst_supply
)
autoplot(SUP_WST, style = "map", map = gs, param = "ava.up")
```

![](topia-build_files/figure-html/supply-fuels-4.png)

``` r



SUP_NUC <- newSupply(
  name = "SUP_NUC",
  desc = "Nuclear fuel assemblies",
  units = data.frame(
    activity = "PJ",
    costs = "MUSD"
  ),
  commodity = "NUC",
  unit = "PJ",
  region = "R04",
  supply = data.frame(region = "R04", cost = 0.9)
)
autoplot(SUP_NUC, style = "map", map = gs)
```

![](topia-build_files/figure-html/supply-fuels-5.png)

Unserved electricity is declared as an import. `VOLL` delivers
electricity in every province at 10 MUSD/GWh (10,000 USD/MWh), the value
of lost load. The price is far above the cost of any generator, so
`VOLL` enters a solution only in an hour the system cannot cover, which
a short sampled calendar can produce. The model then stays feasible, and
the unserved energy is read from the import of `VOLL`. The name carries
no `IMP_` prefix, which keeps it apart from the fuel imports.

``` r

VOLL <- newImport(
  name = "VOLL",
  desc = "Unserved electricity at the value of lost load",
  commodity = "ELC",
  unit = "GWh",
  region = regions,
  import = data.frame(
    region = regions,
    price = 10
  )
)
```

Hydro inflow is available in `R05`, the mountain reservoir, and `R07`,
the run-of-river valley, at zero cost. Solar and wind draw no fuel, but
both occupy land, and a land pool replaces their former build limits.
The pools are separate because the terrain is: `RES_LANDS` is the open
ground a photovoltaic field can take, `RES_LANDW` the exposed terrain a
wind farm needs. Each region’s budget follows from `topia$grades`: the
number of weather cells behind each grade, turned into square
kilometres.

``` r

# Potential, not weather. `topia$grades` carries, for every region and every
# resource grade, the capacity factor of the series and the number of weather
# cells standing behind it -- so the land a region can offer follows the
# geography that produced the series rather than a hand-written ceiling.
#
# The two resources take land differently. A wind farm leaves the ground in
# use and spreads thinly, so it is given a tenth of each cell and needs a lot
# of km2 per GW; a photovoltaic field takes the ground outright, so it gets a
# hundredth of each cell and needs little. The km2-per-GW figures differ by
# grade the way `EWIN`'s own land intensity does: an exposed ridge is spaced
# wider than open inland terrain, so it buys its yield with land.
WIND_KM2_PER_CELL <- 10
SOL_KM2_PER_CELL <- 1
WIND_KM2_PER_GW <- c("01" = 120, "02" = 95, "03" = 70)   # as `EWIN`'s aeff
SOL_KM2_PER_GW <- 20

grades <- as.data.frame(topia$grades) |>
  filter(region %in% regions)

land_w <- grades |>
  filter(resource == "WWIN") |>
  transmute(region, cluster,
            ava.up = round(avail * WIND_KM2_PER_CELL, 1))

land_s <- grades |>
  filter(resource == "WSOL", cluster == "01") |>
  transmute(region, ava.up = round(avail * SOL_KM2_PER_CELL, 1))

# what that land is worth in GW, which is the number to sanity-check
siting <- land_w |>
  mutate(GW = round(ava.up / WIND_KM2_PER_GW[cluster], 1)) |>
  select(region, cluster, km2 = ava.up, GW) |>
  arrange(region, cluster)

knitr::kable(
  siting,
  caption = "Wind land by region and grade, and the capacity it supports (GW)"
)
```

| region | cluster |  km2 |   GW |
|:-------|:--------|-----:|-----:|
| R01    | 01      |  290 |  2.4 |
| R01    | 02      |  180 |  1.9 |
| R02    | 02      |  110 |  1.2 |
| R02    | 03      | 1820 | 26.0 |
| R03    | 03      | 2920 | 41.7 |
| R04    | 03      | 3710 | 53.0 |
| R05    | 03      | 2540 | 36.3 |
| R06    | 03      | 1830 | 26.1 |
| R07    | 03      | 2500 | 35.7 |
| R08    | 03      | 2480 | 35.4 |
| R09    | 01      |  380 |  3.2 |
| R09    | 03      | 2060 | 29.4 |
| R10    | 01      |  610 |  5.1 |
| R11    | 01      |  670 |  5.6 |
| R11    | 02      | 1180 | 12.4 |
| R12    | 01      |  440 |  3.7 |
| R12    | 02      |  860 |  9.1 |

Wind land by region and grade, and the capacity it supports (GW)
{.table}

A region appears only in the grades its own cells reach: the island and
the north coast have no inland tier at all, the becalmed interior has
nothing but inland terrain, and only the exposed coast carries grade
`01`. That is the whole point of grading the land rather than the
turbine – where a region may build is decided before any cost is
compared.

``` r

# A cluster carries a `region` column: the grade exists THERE and nowhere
# else. Without it every region would declare all three grades, and the
# two-thirds that have no such ground would reference a wind series that does
# not exist -- which is an error at interpolation, not a silent zero.
win_cl <- tibble::tribble(
  ~cluster,                     ~desc, ~order,
     "01", "exposed coast and ridge",      1,
     "02",            "open country",      2,
     "03",          "inland terrain",      3
) |>
  inner_join(distinct(land_w, cluster, region), by = "cluster") |>
  select(cluster, desc, region, order)

sol_cl <- tibble::tribble(
  ~cluster,                 ~desc, ~order,
     "01",                   "fixed tilt",      1,
     "02", "horizontal single-axis track",      2
) |>
  inner_join(
    grades |> filter(resource == "WSOL") |> distinct(cluster, region),
    by = "cluster"
  ) |>
  select(cluster, desc, region, order)

knitr::kable(
  win_cl |> count(cluster, name = "regions"),
  caption = "Regions offering each wind grade"
)
```

| cluster | regions |
|:--------|--------:|
| 01      |       5 |
| 02      |       4 |
| 03      |       8 |

Regions offering each wind grade {.table}

``` r

RES_LANDS <- newSupply(
  name = "RES_LANDS",
  desc = "Land suitable for solar siting",
  units = data.frame(
    activity = "km2",
    costs = "MUSD"
  ),
  commodity = "LANDS",
  unit = "km2",
  region = regions,
  supply = land_s
)
autoplot(RES_LANDS, style = "map", map = gs)
```

![](topia-build_files/figure-html/supply-renewables-1.png)

``` r



RES_LANDW <- newSupply(
  name = "RES_LANDW",
  desc = "Land suitable for wind siting",
  units = data.frame(
    activity = "km2",
    costs = "MUSD"
  ),
  commodity = "LANDW",
  unit = "km2",
  region = regions,
  cluster = win_cl,
  # only the grades a region actually reaches: a tier it has no cells for is
  # absent rather than zero, so nothing is declared where it cannot be built
  supply = land_w
)
autoplot(RES_LANDW, style = "map", map = gs)
```

![](topia-build_files/figure-html/supply-renewables-2.png)

``` r


RES_HYD <- newSupply(
  name = "RES_HYD",
  desc = "River inflow to the hydropower plants",
  units = data.frame(
    activity = "GWh",
    costs = "MUSD"
  ),
  commodity = "HYD",
  unit = "GWh",
  region = c("R05", "R07"),
  supply = data.frame(
    region = c("R05", "R07"),
    cost = 0
  )
)
autoplot(RES_HYD, style = "map", map = gs)
```

![](topia-build_files/figure-html/supply-renewables-3.png)

## Rest-of-world trade

Coal and gas can be imported without a quantity limit in each zone at
3.5 and 9.0 MUSD/PJ, respectively.

Hydrogen is sold outward at 0.09 MUSD/GWh, and what matters about that
number is how close it sits to the cost of making the stuff. An export
price values a GWh of electricity at the price times the electrolyser’s
conversion efficiency, 0.65 in 2030 rising to 0.74 in 2050. The
electricity it has to buy is not priced at its fuel alone: a plant built
to serve the export recovers its capital too, so coal delivers at about
0.0405 MUSD/GWh (0.0245 of capital and fixed O&M, 0.016 of fuel) rather
than the 0.016 the supply curve shows. The electrolyser then adds its
own 1400 MUSD/GW over twenty-five years plus 40 MUSD/GW/year, roughly
139 MUSD/GW/year, or 0.0159 MUSD/GWh if it runs flat out. A
thermally-supplied export business therefore breaks even near
0.0405/0.65 + 0.0159, about 0.078 MUSD/GWh, and 0.09 is a little above
it.

So the chain is in the money, and the question becomes *how much of it
gets built* — which is settled by the export’s quantity bound, not its
price. That is where this had been wrong. `exp.up` stood at 38 GWh per
province in every timeslice, which over a year is 332,880 GWh per
province and some four million nationally against 377,579 actually sold:
not a bound at all. Unbounded, a business with a thin margin over a very
large volume is worth building at any scale, and a full hourly solve
duly sent 60% of all electricity generated in 2050 into electrolysis for
export — 69.6 GW of electrolysers, more than coal and gas together.

An export needs a port. Only the five provinces with a coast have a
terminal here — the island, the two coasts and the load centre between
them — and each has a throughput, 0.3 to 1.2 GWh per timeslice, sized on
the province. That caps the business at 31,536 GWh a year, about a tenth
of domestic electricity: visible, and no longer the system’s main
purpose.

A market of that size does not open in one year. The terminals start in
2027 at 5% of their throughput, 1,577 GWh a year, and grow on a straight
line to all of it in 2050, so the electrolyser fleet and the generation
behind it are built up over the horizon rather than in the first year
the model may build.

Cutting the price instead was tried, and is the wrong instrument.
Nothing in the shipped lever set pays for hydrogen — `GREEN_H2` is a
constraint that caps electrolysis by renewable generation, and a carbon
price makes hydrogen dearer from every source — so a price under the
breakeven leaves the electrolyser, the store and the terminal idle in
every scenario, which teaches nothing at all.

A bounded pipeline is also what gives the hydrogen store below something
to do: two hundred hours of it, between an electrolyser that follows the
wind and a terminal that flows steadily. Against an unbounded export
there was never a reason to store anything.

``` r

IMP_COA <- newImport(
  name = "IMP_COA",
  desc = "Coal import from the rest of the world",
  commodity = "COA",
  unit = "PJ",
  region = zones,
  import = data.frame(
    region = zones,
    price = 3.5
  )
)
autoplot(IMP_COA, style = "map", map = gs)
```

![](topia-build_files/figure-html/imports-1.png)

``` r



IMP_GAS <- newImport(
  name = "IMP_GAS",
  desc = "LNG import from the rest of the world",
  commodity = "GAS",
  unit = "PJ",
  region = zones,
  import = data.frame(
    region = zones,
    price = 9.0
  )
)
autoplot(IMP_GAS, style = "map", map = gs)
```

![](topia-build_files/figure-html/imports-2.png)

``` r



# A terminal, not a hole in the map: throughput in GWh per timeslice, sized on
# the province. The eight interior provinces have no port and no row here.
h2_ports <- tibble::tribble(
  ~region, ~exp.up,
  "R01",      0.3,   # the island, small and alone
  "R09",      0.5,   # the first exposed coast
  "R10",      1.2,   # the wind peak, land-rich and lightly loaded
  "R11",      0.6,   # the load centre, which has other uses for its power
  "R12",      1.0    # the second wind peak
)

# A market that grows: the terminals open in 2027 at 5% of their throughput
# and reach all of it in 2050, on a straight line.
h2_market <- tibble::tibble(year = c(2027, 2030, 2035, 2040, 2045, 2050)) |>
  mutate(share = 0.05 + 0.95 * (year - 2027) / (2050 - 2027))

EXP_H2 <- newExport(
  name = "EXP_H2",
  desc = "Hydrogen export to the rest of the world",
  commodity = "H2",
  unit = "GWh",
  region = h2_ports$region,
  export = h2_ports |>
    tidyr::crossing(h2_market) |>
    mutate(exp.up = exp.up * share, price = 0.09) |>
    select(region, year, exp.up, price)
)
autoplot(EXP_H2, style = "map", map = gs)
```

![](topia-build_files/figure-html/imports-3.png)

``` r



repo_supply <- newRepository(
  name = "topia_supply",
  SUP_COA, SUP_GAS, SUP_BIO, SUP_WST, SUP_NUC,
  RES_LANDS, RES_LANDW, RES_HYD,
  IMP_COA, IMP_GAS, VOLL
)
```

## Weather

`WSOL`, `WWIN`, and `WHYD` contain hourly capacity factors by region and
timeslice for solar, wind, and hydro. `WLOAD` is the fourth series of
the weather year: the hourly shape of the electricity load, relative to
the average hour.

``` r

# The grades are MEASURED, not derived. Each series is the mean of the
# weather cells whose own annual capacity factor falls in that band, so the
# grades differ in shape as well as in level -- a scaled copy of one series
# would leave them correlated at 1.000, and the model would then see no reason
# to hold more than one.
#
# A region carries only the grades its own ground reaches: the island and the
# north coast have no inland tier, and the becalmed interior has nothing else.
wwin <- prof$weather |>
  filter(resource == "WWIN") |>
  select(region, cluster, timeslice, wval)

# Solar is graded by MOUNTING rather than by site: within a territory the best
# and the median cell differ by a few per cent, while single-axis tracking on
# the same ground is worth 5-16% more energy, spread over a longer day.
# Tracking is offered only where the resource repays it.
wsol <- prof$weather |>
  filter(resource == "WSOL") |>
  select(region, cluster, timeslice, wval)

whyd <- prof$weather |>
  filter(resource == "WHYD") |>
  select(region, timeslice, wval)

WSOL <- newWeather(
  name = "WSOL",
  desc = "Solar capacity factor by timeslice, region and mounting",
  timeframe = "HOUR",
  cluster = sol_cl,
  weather = wsol
)

# autoplot(WSOL, region = "R02")

WWIN <- newWeather(
  name = "WWIN",
  desc = "Wind capacity factor by timeslice, region and site grade",
  timeframe = "HOUR",
  cluster = win_cl,
  weather = wwin
)

WHYD <- newWeather(
  name = "WHYD",
  desc = "Hydro inflow factor by timeslice and region",
  timeframe = "HOUR",
  weather = whyd
)

# The load follows the weather as wind and sun do, so its shape is a weather
# series as well: 1 is the average hour of the year, and the mean over the
# year is 1.
wload <- prof$weather |>
  filter(resource == "WLOAD") |>
  select(region, timeslice, wval)

WLOAD <- newWeather(
  name = "WLOAD",
  desc = "Load shape by timeslice and region, relative to the average hour",
  timeframe = "HOUR",
  weather = wload
)

repo_weather <- newRepository(
  name = "topia_weather",
  WSOL, WWIN, WHYD, WLOAD
)
```

The series are measured, so the capacity factors follow no designed
gradient: the summary below is what each province’s own weather
delivers.

``` r

cf_summary <- prof$weather |>
  filter(resource %in% c("WSOL", "WWIN")) |>
  summarise(cf = mean(wval), .by = c(resource, region)) |>
  tidyr::pivot_wider(names_from = resource, values_from = cf) |>
  arrange(match(region, regions))

knitr::kable(cf_summary, digits = 3, caption = "Annual mean capacity factor by region")
```

| region |  WSOL |  WWIN |
|:-------|------:|------:|
| R01    | 0.125 | 0.507 |
| R02    | 0.198 | 0.315 |
| R03    | 0.212 | 0.204 |
| R04    | 0.158 | 0.216 |
| R05    | 0.194 | 0.149 |
| R06    | 0.182 | 0.239 |
| R07    | 0.183 | 0.148 |
| R08    | 0.179 | 0.184 |
| R09    | 0.137 | 0.416 |
| R10    | 0.136 | 0.565 |
| R11    | 0.131 | 0.516 |
| R12    | 0.129 | 0.517 |

Annual mean capacity factor by region {.table}

``` r

autoplot(WSOL, calendar = calendar, region = c("R02", "R10"))
```

![](topia-build_files/figure-html/weather-plot-1.png)

## Demand

`DEM_ELC` defines electricity demand for twelve regions and four
milestone years. The arid west peaks in the evening; the firm and
industrial north-east is flatter. `R11` is the load centre and `R06` the
industrial one, between them a third of the system’s demand; `R01`, the
island, is the smallest, and `R10`, where the wind is, is land-rich and
lightly loaded.

``` r

levels <- tibble::tribble(
  ~region, ~annual_GWh,
  "R01", 10000,
  "R02", 18000,
  "R03", 20000,
  "R04", 32000,
  "R05", 28000,
  "R06", 46000,
  "R07", 26000,
  "R08", 32000,
  "R09", 24000,
  "R10", 16000,
  "R11", 48000,
  "R12", 22000
)

knitr::kable(
  levels,
  caption = "Annual electricity demand in 2025, GWh"
)
```

| region | annual_GWh |
|:-------|-----------:|
| R01    |      10000 |
| R02    |      18000 |
| R03    |      20000 |
| R04    |      32000 |
| R05    |      28000 |
| R06    |      46000 |
| R07    |      26000 |
| R08    |      32000 |
| R09    |      24000 |
| R10    |      16000 |
| R11    |      48000 |
| R12    |      22000 |

Annual electricity demand in 2025, GWh {.table}

The demand of an hour is the product of three pieces, each declared
once: the level of the region, the path over the milestones, and the
hourly shape of the weather year.

``` r

DEM_ELC <- newDemand(
  name = "DEM_ELC",
  desc = "Electricity demand",
  commodity = "ELC",
  unit = "GWh",
  # the level: the energy of an average hour, one number per region. The
  # table names no timeslice and no year, so it holds in every one of them.
  demand = levels |>
    mutate(demand = annual_GWh / 8760) |>
    select(region, demand),
  # the path: a scalar per milestone. Two anchors describe a straight line,
  # and the rule fills what lies between.
  scale = data.frame(year = c(2025, 2050), scale = c(1.0, 1.5)),
  # the shape: the load series of the weather year, multiplied in hour by hour
  weather = data.frame(weather = "WLOAD", wdem = 1)
)

repo_demand <- newRepository(
  name = "topia_demand",
  DEM_ELC
)
```

| Piece | Slot | Size |
|----|----|----|
| level per region | `DEM_ELC@demand` | 12 numbers |
| path over the milestones | `DEM_ELC@scale` | 2 numbers |
| hourly shape | `WLOAD@weather` | 12 x 8,760 numbers per weather year |

In region `R11` the average hour of 2025 carries 48,000 / 8,760 = 5.48
GWh. In 2030 the scale is 1.1, and an hour where `WLOAD` reads 1.3 then
asks for 5.48 x 1.1 x 1.3 = 7.84 GWh.

The shape is kept out of the demand table because it belongs to the
weather year. A scenario run on several weather years reads a load shape
for each of them from `WLOAD`, next to that year’s wind and sun, while
the level and the path stay as declared here.

### The projection

A projection is the base year times a path, and `@scale` is where the
path is declared. The scale is interpolated `back.inter.forw`, linear
between the years declared, so declaring the two ends is enough wherever
the path is a straight line: 1.1 in 2030 and 1.3 in 2040 follow from a
table that never mentions them.

``` r

DEM_ELC@scale
#>   cluster region year scale
#> 1    <NA>   <NA> 2025   1.0
#> 2    <NA>   <NA> 2050   1.5

# the scale the milestones in between resolve to
approx(DEM_ELC@scale$year, DEM_ELC@scale$scale,
       xout = horizon@intervals$mid)$y
#> [1] 1.0 1.1 1.3 1.5
```

A path with a bend needs its corners declared and nothing else: anchor
the years where the slope changes and let the rule draw the straight
pieces.

The scale is a model parameter of its own, `pDemScale`, multiplied with
the demand in the demand equation; the weather factor is another,
`pDemWeather`.

The projected demand, interpolated across years, can be displayed as an
`"area"` plot of the annual totals stacked by region over every year
between the first and last milestone. The bands are interpolated, the
points are the milestone years as given, drawn on the edge of their own
band.

``` r

autoplot(DEM_ELC, style = "area")
#> 'DEM_ELC' carries a weather factor (WLOAD): the chart shows the demand before it.
```

![](topia-build_files/figure-html/demand-annual-1.png)

The hourly shape is read off the weather series.

``` r

autoplot(WLOAD, calendar = calendar, region = c("R06", "R11"))
```

![](topia-build_files/figure-html/demand-plot-1.png)

## Technologies

The model includes eight electricity-generation technologies. `cap2act`
converts GW of capacity to annual GWh; fuel-based technologies also
convert PJ of input to GWh of output. Seven are sized by the model where
their costs and bounds allow; the eighth, geothermal, is must-run and
capped at the size of its field.

### Coal

`ECOA` is a 40%-efficient subcritical coal plant. The fleet sits on the
lignite basin – `R08` has eight of its gigawatts and neighbouring `R09`
four, against one apiece elsewhere – which is what gives the coal
corridors a direction to carry. It declines to 30% of 2025 capacity by
2050, may retire early, and cannot be built after 2030.

A coal unit is not a peaking plant, and three bounds keep it from being
dispatched as one. `rampup` and `rampdown` give the hours between zero
and full output, eight each, so output moves by at most an eighth of
capacity from one hour to the next. `afs.up = 0.85` caps the load factor
of the year, for maintenance. `af.lo = 0.4` is a minimum load, 40% of
capacity in every hour, and it holds in the base year only. From 2026 it
is zero: a floor on the whole fleet would keep coal running through
hours that already spill wind and solar. After the base year coal runs
in such an hour only where its ramp does not let it stop in time.

``` r

# Capacity fleat: (arbitrary) assignment by region
coal_fleet <- tibble::tribble(
  ~region, ~GW,
  "R01",     1,
  "R02",     1,
  "R03",     1,
  "R04",     1,
  "R05",     1,
  "R06",     3,
  "R07",     1,
  "R08",     8,
  "R09",     4,
  "R10",     1,
  "R11",     1,
  "R12",     1
)

# Explicit retirement of existing capacity is set by defining the stock by year
coal_cap <- bind_rows(
  coal_fleet |> mutate(year = 2025, stock = GW),
  coal_fleet |> mutate(year = 2050, stock = GW * 0.3)
) |>
  select(region, year, stock)

# Technological process is defined for each type of technology with unique name
ECOA <- newTechnology(
  name = "ECOA",
  desc = "Coal-fired power plant, subcritical",
  units = data.frame(
    capacity = "GW",
    activity = "GWh",
    costs = "MUSD"
  ),
  input = list(
    comm = "COA",
    unit = "PJ",
    combustion = 1
  ),
  output = list(
    comm = "ELC",
    unit = "GWh"
  ),
  ceff = data.frame(
    comm     = c("COA", "ELC"),
    cinp2use = c(0.40, NA), # 40% conversion efficiency
    use2cact = c(NA, convert("PJ", "GWh", 1)) # the PJ -> GWh bridge
  ),
  af = data.frame(
    year = c(2025, 2026, NA),
    af.lo = c(0.40, 0, NA), # minimum load, in the base year only
    rampup = c(NA, NA, 8), # hours from zero to full output, every year
    rampdown = c(NA, NA, 8) # hours from full output to zero, every year
  ),
  afs = data.frame(
    timeslice = "ANNUAL",
    afs.up = 0.85 # load factor of the year
  ),
  cap2act = convert("GW*year", "GWh", 1),
  invcost = data.frame(
    invcost = convert("USD/kW", "MUSD/GW", 2000),
    retcost = convert("USD/kW", "MUSD/GW", 25) # paid on early retirement only
  ),
  fixom = 55,
  vintage = data.frame(
    start = 2010L,
    end = 2030L, # no new coal after 2030
    olife = 30L
  ),
  optimizeRetirement = TRUE,
  capacity = coal_cap
)

# A schematic view of the process with key parameters
draw(ECOA)
```

![](topia-build_files/figure-html/fleet-coal-1.png)

### Gas

`EGAS` is a 58%-efficient combined-cycle gas plant. The fleet follows
the domestic gas: `R03` sits on the field, and `R01` – which has no wire
and must convert its imported fuel itself – carries four gigawatts of
it. The fleet declines to 60% of 2025 capacity by 2050, may retire
early, and remains available for new construction throughout the
horizon.

``` r

# Gas sits where the gas is, plus a peaker at the load centre. The base-year
# solve is what sized this: a plant that runs no hour in 2025 is not a fleet,
# it is an assumption, so the regions whose gas never started -- the lignite
# basin, the forestry belt and the run-of-river valley, which have coal, hydro
# and imports -- carry none. `R06` and `R11` were raised after a base-year run
# on the full hourly year built peaking gas there: the twelve-day sample the
# sizing began from does not contain the hours that call for it.
gas_fleet <- tibble::tribble(
  ~region, ~GW,
  "R01",     4,
  "R02",     2,
  "R03",     6,
  "R04",     1,
  "R05",     1,
  "R06",     2,
  "R11",   1.5,
  "R12",     1
)

gas_cap <- bind_rows(
  gas_fleet |> mutate(year = 2025, stock = GW),
  gas_fleet |> mutate(year = 2050, stock = GW * 0.6)
) |>
  select(region, year, stock)

EGAS <- newTechnology(
  name = "EGAS",
  desc = "Gas-fired combined-cycle plant",
  units = data.frame(
    capacity = "GW",
    activity = "GWh",
    costs = "MUSD"
  ),
  input = list(
    comm = "GAS", 
    unit = "PJ", 
    combustion = 1),
  output = list(
    comm = "ELC", 
    unit = "GWh"),
  ceff = data.frame(
    comm     = c("GAS", "ELC"),
    cinp2use = c(0.58, NA),
    use2cact = c(NA, convert("PJ", "GWh", 1))
  ),
  cap2act = convert("GW*year", "GWh", 1),
  invcost = list(
    invcost = convert("USD/kW", "MUSD/GW", 900)
    ),
  fixom = 25,
  vintage = data.frame(
    start = 2010L,
    olife = 30L
  ),
  optimizeRetirement = TRUE,
  capacity = gas_cap
)
```

### Nuclear

`ENUC` is a 4 GW station in `R04`, the region that inherited the fleet,
with 35% conversion efficiency, a 50-year life, and new builds allowed
from 2030. It runs as baseload: `af.fx = 0.95` fixes its output at 95%
of capacity in every hour, so it neither follows the load nor backs down
for solar.

``` r

ENUC <- newTechnology(
  name = "ENUC",
  desc = "Nuclear power plant",
  units = data.frame(
    capacity = "GW",
    activity = "GWh",
    costs = "MUSD"
  ),
  region = "R04",
  input = list(comm = "NUC", unit = "PJ"),
  output = list(comm = "ELC", unit = "GWh"),
  ceff = data.frame(
    comm     = c("NUC", "ELC"),
    cinp2use = c(0.35, NA),
    use2cact = c(NA, convert("PJ", "GWh", 1))
  ),
  af = data.frame(
    af.fx = 0.95 # fixed hourly generation (baseload)
  ),
  cap2act = convert("GW*year", "GWh", 1),
  invcost = data.frame(
    invcost = convert("USD/kW", "MUSD/GW", 8000)
  ),
  fixom = 120,
  vintage = data.frame(
    start = 2030L,
    olife = 50L
  ),
  capacity = data.frame(
    region = "R04",
    year = c(2025, 2050),
    stock = c(4, 4)
  )
)

draw(ENUC)
```

![](topia-build_files/figure-html/tech-nuclear-1.png)

### Solar and wind

`ESOL` and `EWIN` have no fuel: the hourly weather profile bounds their
output directly, and their land pool bounds how much may be built. Each
region starts with 1 GW of legacy solar; the legacy wind fleet differs
by region and grade. Both decline to zero by 2050.

`EWIN` carries its site grades as clusters, and the grades reach through
every object the wind chain touches. `WWIN` holds a profile per grade:
`01` is the exposed ridge and coast as measured, `03` the inland
terrain, weaker and steadier. `LANDW` is declared in the same tiers, so
the commodity becomes one balance per grade and ridgeline cannot be
spent on an inland farm; `RES_LANDW` gives each tier its own budget, the
exposed land being the scarce one. `EWIN` then carries its own cost and
land intensity per grade, and a reference to `WWIN` or `LANDW` resolves
to the matching tier by cluster name. The numbers belong to one
resource: `01` of `ESOL` is the fixed tilt and has nothing to do with
`01` of `EWIN`.

The grades are not simply better and worse. `01` yields more energy per
GW and occupies more land per GW, and its land is the scarce kind; `03`
is weaker but plentiful. Which one a region builds is a question about
its terrain.

``` r

# Everything standing in 2025 is fixed tilt: tracking is new in this horizon
# and has no legacy fleet.
sol_cap <- data.frame(
  vintage = "2015",
  cluster = "01",
  region = rep(regions, times = 2),
  year = rep(c(2025, 2050), each = length(regions)),
  stock = rep(c(1, 0), each = length(regions))
)

ESOL <- newTechnology(
  name = "ESOL",
  desc = "Solar photovoltaic plant",
  units = data.frame(
    capacity = "GW",
    activity = "GWh",
    costs = "MUSD"
  ),
  output = list(
    comm = "ELC", 
    unit = "GWh"
  ),
  # output follows the profile in every hour; a surplus is left on the balance
  weather = list(
    weather = "WSOL", 
    waf.fx = 1
  ),
  af = data.frame(af.fx = 1),
  cap2act = convert("GW*year", "GWh", 1),
  vintage = data.frame(
    vintage = c("2015", "2030", "2045"),
    # the 2030 vintage is on offer from the first year after the base year
    start = c(2015L, 2026L, 2045L),
    # The legacy vintage closes to investment BEFORE the base year: 2025 is
    # observed, so what stands in it is stock and not a decision. Left open to
    # 2025 the base-year solve bought legacy turbines at legacy prices, up to
    # the land ceiling.
    end = c(2020L, 2040L, 2050L),
    olife = c(25L, 30L, 30L)
  ),
  # Two mountings on the same ground. Tracking earns 5-16% more energy from the
  # same cells, spread over a longer day, and pays for it in capital and in
  # land: the rows must not shade one another, so a tracking field is spread
  # wider.
  cluster = sol_cl,
  invcost = data.frame(
    cluster = rep(c("01", "02"), each = 3),
    vintage = rep(c("2015", "2030", "2045"), times = 2),
    invcost = convert("USD/kW", "MUSD/GW",
                      c(650, 450, 350, 780, 540, 420))
  ),
  fixom = data.frame(
    cluster = rep(c("01", "02"), each = 3),
    vintage = rep(c("2015", "2030", "2045"), times = 2),
    fixom = c(12, 10, 9, 15, 13, 11)
  ),
  aux = data.frame(
    acomm = "LANDS",
    unit = "km2"
  ),
  aeff = data.frame(
    cluster = rep(c("01", "02"), each = 3),
    vintage = rep(c("2015", "2030", "2045"), times = 2),
    acomm = "LANDS",
    cap2ainp = c(20, 16, 14, 28, 23, 20) # km2 of land per GW standing
  ),
  capacity = sol_cap
)

draw(ESOL)
```

![](topia-build_files/figure-html/tech-solar-1.png)

``` r


# A clustered technology cannot broadcast one stock across its clusters, so
# each grade is named. Every region inherits 1 GW of inland (`03`) turbines;
# the three windy regions also inherit a fleet on the exposed ridges and coast,
# which is where turbines were actually built first.
#
# The `01` fleet has to FIT: `01` land is 30 km2 per GW of the region's wind
# siting budget and an `01` farm takes 120 km2 per GW, so the ceiling is a
# quarter of that budget -- 3.5 GW in `R10`, 2.5 in `R12`, 0.75 in `R11`. The
# inherited fleet is set below each ceiling so the later vintages have room to
# build; filling it would leave the exposed grade nowhere to grow.
# The 2025 fleet, by region and grade. What stands in the base year is
# observed, so it is stock rather than a decision, and it retires to nothing
# by 2050 -- the legacy vintage is closed to investment before 2025.
#
# The table is FILTERED to the grades a region actually has: declaring a
# turbine on a tier with no land and no wind series would reach the model as a
# plant that can never run.
win_stock <- tibble::tribble(
  ~region, ~cluster, ~stock,
  "R10",   "01",       2.5,
  "R11",   "01",       2.0,
  "R12",   "01",       1.5,
  "R09",   "01",       1.0,
  "R01",   "01",       0.4,
  "R11",   "02",       0.5,
  "R12",   "02",       0.4,
  "R02",   "02",       0.3,
  "R01",   "02",       0.2,
  "R03",   "03",       0.8,
  "R04",   "03",       0.8,
  "R06",   "03",       0.6,
  "R08",   "03",       0.6,
  "R07",   "03",       0.4,
  "R09",   "03",       0.4,
  "R05",   "03",       0.2,
  "R02",   "03",       0.2
) |>
  semi_join(land_w, by = c("region", "cluster"))

win_cap <- bind_rows(
  win_stock |> mutate(vintage = "2015", year = 2025),
  win_stock |> mutate(vintage = "2015", year = 2050, stock = 0)
) |>
  select(vintage, cluster, region, year, stock)

knitr::kable(
  win_stock |> tidyr::pivot_wider(names_from = cluster, values_from = stock),
  caption = "Base-year wind fleet by grade, GW: 01 exposed coast and ridge, 02 open country, 03 inland terrain"
)
```

| region |  01 |  02 |  03 |
|:-------|----:|----:|----:|
| R10    | 2.5 |  NA |  NA |
| R11    | 2.0 | 0.5 |  NA |
| R12    | 1.5 | 0.4 |  NA |
| R09    | 1.0 |  NA | 0.4 |
| R01    | 0.4 | 0.2 |  NA |
| R02    |  NA | 0.3 | 0.2 |
| R03    |  NA |  NA | 0.8 |
| R04    |  NA |  NA | 0.8 |
| R06    |  NA |  NA | 0.6 |
| R08    |  NA |  NA | 0.6 |
| R07    |  NA |  NA | 0.4 |
| R05    |  NA |  NA | 0.2 |

Base-year wind fleet by grade, GW: 01 exposed coast and ridge, 02 open
country, 03 inland terrain {.table}

``` r


EWIN <- newTechnology(
  name = "EWIN",
  desc = "Onshore wind farm",
  units = data.frame(
    capacity = "GW",
    activity = "GWh",
    costs = "MUSD"
  ),
  output = list(comm = "ELC", unit = "GWh"),
  weather = list(weather = "WWIN", waf.fx = 1),
  af = data.frame(af.fx = 1),
  cap2act = convert("GW*year", "GWh", 1),
  vintage = data.frame(
    vintage = c("2015", "2030", "2045"),
    # the 2030 vintage is on offer from the first year after the base year
    start = c(2015L, 2026L, 2045L),
    # The legacy vintage closes to investment BEFORE the base year: 2025 is
    # observed, so what stands in it is stock and not a decision. Left open to
    # 2025 the base-year solve bought legacy turbines at legacy prices, up to
    # the land ceiling.
    end = c(2020L, 2040L, 2050L),
    olife = c(25L, 30L, 30L)
  ),
  invcost = data.frame(
    vintage = c("2015", "2030", "2045"),
    invcost = convert("USD/kW", "MUSD/GW", c(1300, 1100, 950))
  ),
  fixom = data.frame(
    vintage = c("2015", "2030", "2045"),
    fixom = c(35, 30, 28)
  ),
  cluster = win_cl,
  aux = data.frame(
    acomm = "LANDW",
    unit = "km2"
  ),
  aeff = data.frame(
    cluster = rep(c("01", "02", "03"), each = 3),
    vintage = rep(c("2015", "2030", "2045"), times = 3),
    acomm = "LANDW",
    # the windier grade needs wider spacing, so it buys its yield with land
    cap2ainp = c(120, 114, 108, 95, 90, 86, 70, 66, 63)
  ),
  capacity = win_cap
)
draw(EWIN)
```

![](topia-build_files/figure-html/tech-solar-2.png)

### Hydro

Hydropower stands in two regions, and the two plants differ in what they
do with the water. Both are inherited, have a 60-year life and cannot be
expanded.

`EHYD` is the run-of-river plant of the valley `R07`, 6 GW. Its output
in an hour is limited by the inflow of that hour, `WHYD`, and water that
is not used is gone.

`STG_HYD` is the reservoir plant of the mountain region `R05`: 12 GW of
turbines behind a reservoir. It is a storage with water on one side and
electricity on the other. Charging is the river: the intake is rated as
the turbines and `inp.waf.up = 1` limits it to the inflow of the hour.
The limit is an upper one, so a full reservoir lets the water pass.
Discharging is the turbines, which can run at full output in any hour as
long as there is water. `duration = 100` gives the reservoir 100 hours
of full output, 1.2 TWh, about twelve days of average inflow. The size
is an assumption.

``` r

EHYD <- newTechnology(
  name = "EHYD",
  desc = "Run-of-river hydropower plant",
  units = data.frame(
    capacity = "GW",
    activity = "GWh",
    costs = "MUSD"
  ),
  region = "R07",
  input = list(
    comm = "HYD", 
    unit = "GWh"),
  output = list(
    comm = "ELC", 
    unit = "GWh"),
  ceff = data.frame(
    comm = "HYD", 
    cinp2use = 1),
  weather = list(
    weather = "WHYD", 
    comm = "HYD", 
    waf.up = 1),
  af = data.frame(af.up = 1),
  cap2act = convert("GW*year", "GWh", 1),
  invcost = list(
    invcost = convert("USD/kW", "MUSD/GW", 3000)
    ),
  fixom = 45,
  vintage = data.frame(
    start = 2010L,
    end = 2010L,
    olife = 60L
  ),
  capacity = data.frame(
    region = "R07",
    year = c(2025, 2050),
    stock = 6
  )
)
autoplot(EHYD, map = gs, style = "map")
```

![](topia-build_files/figure-html/tech-hydro-1.png)

``` r


STG_HYD <- newStorage(
  name = "STG_HYD",
  desc = "Reservoir hydropower plant",
  units = data.frame(
    capacity = "GW",
    activity = "GWh",
    costs = "MUSD"
  ),
  region = "R05",
  input = data.frame(
    comm = "HYD",
    unit = "GWh",
    cap2act = convert("GW*year", "GWh", 1)
  ),
  output = data.frame(
    comm = "ELC",
    unit = "GWh",
    cap2act = convert("GW*year", "GWh", 1)
  ),
  storage = data.frame(comm = "HYD", unit = "GWh"),
  seff = data.frame(inp.eff = 1, out.eff = 1),
  # the weather factor scales the intake's availability, so that bound has to
  # be declared for the inflow to act on it
  af = data.frame(inp.af.up = 1, out.af.up = 1),
  weather = data.frame(weather = "WHYD", inp.waf.up = 1),
  duration = 100, # GWh of water per GW of turbines = hours
  inp2out = 1, # the intake takes what the turbines can pass
  invcost = data.frame(out.invcost = convert("USD/kW", "MUSD/GW", 3000)),
  fixom = data.frame(out.fixom = 45),
  vintage = data.frame(
    start = 2010L,
    end = 2010L,
    olife = 60L
  ),
  capacity = data.frame(
    region = "R05",
    year = c(2025, 2050),
    out.stock = 12, # turbines, GW
    stg.stock = 12 * 100 # reservoir, GWh
  )
)
draw(STG_HYD)
```

![](topia-build_files/figure-html/tech-hydro-2.png)

### Geothermal

`EGEO` is the firm resource the island `R01` is named for. A geothermal
field has no fuel and no weather, so its output is given rather than
chosen: `af.fx = 0.9` makes it must-run at nine-tenths of its capacity
in every hour. That is also why it carries a ceiling. Fuel-free baseload
at this cost would otherwise be built without limit and would dominate
the whole country, and a must-run plant larger than the island’s minimum
load (0.767 GW) would have nowhere to send its output. `cap.up` is
therefore the size of the field, and the plant is investable from 2030
rather than standing in the 2025 fleet.

``` r

EGEO <- newTechnology(
  name = "EGEO",
  desc = "Geothermal plant",
  units = data.frame(
    capacity = "GW",
    activity = "GWh",
    costs = "MUSD"
  ),
  region = "R01",
  output = list(
    comm = "ELC",
    unit = "GWh"),
  af = data.frame(af.fx = 0.9),
  cap2act = convert("GW*year", "GWh", 1),
  invcost = list(
    invcost = convert("USD/kW", "MUSD/GW", 4500)
    ),
  fixom = 110,
  vintage = data.frame(
    start = 2030L,
    end = 2050L,
    olife = 30L
  ),
  capacity = data.frame(
    region = "R01",
    year = c(2030, 2050),
    cap.up = 0.6
  )
)
draw(EGEO)
```

![](topia-build_files/figure-html/tech-geothermal-1.png)

### Solid fuels: biomass and waste

`EBIO` is the one technology here that burns more than one thing. It is
carbon-neutral, available for new builds from 2030, and it is a **single
flexible plant**: biomass and waste both enter through one input group,
and nothing obliges it to burn one rather than the other. Flexible in
fuel, not in output: like coal it is a steam plant, with a minimum load
of 30% (`af.lo`), six hours between zero and full output (`rampup`,
`rampdown`) and a load factor of at most 85% over the year (`afs.up`).
Unlike coal it keeps the minimum load in every year. The fleet is a few
hundred megawatts, so the output this forces is small.

An input group is converted to *use* once, through `ginp2use` in `geff`,
while each member commodity is converted into the group’s own unit by
`cinp2ginp`. That split is what lets one plant take two fuels without
being duplicated. Here the plant has a single efficiency, 0.35, which
rides on `ginp2use` together with the PJ-to-GWh factor; the fuels then
differ only in what a PJ of each is worth to it.

| commodity | `cinp2ginp` | why |
|----|---:|----|
| `BIO` | 1.00 | a PJ of wood is a PJ of group fuel |
| `WST` | 0.74 | wet and heterogeneous, and its steam is held cool against corrosion, so about a quarter less useful heat |

Waste therefore burns at an effective 0.26 against biomass’s 0.35, and
that difference is a property of the *fuel* rather than of a second
power station. No `grp.share` bounds are set, so the blend is whatever
is cheapest.

What the plant actually burns is decided by the two supplies rather than
by anything in the technology, and they are opposites. Waste is free at
the gate: `SUP_WST` carries an `ava.up` and no cost, and `WST` carries
an `"FX"` balance, so what arises may not be spilled and `EBIO`, its
only consumer, is the only place for it to go. Biomass is optional and
priced on a clustered regional curve – one commodity, three steps per
province – from 3.6 MUSD/PJ for residues at the mill in the forestry
province to 14.3 for long haul on the island. So the plant burns the
waste within reach before any biomass, and tops up with biomass only
where biomass pays.

Where that is depends on the carbon price, and the reason is worth
keeping in view: at 0.35 efficiency biomass loses to gas almost entirely
on efficiency rather than on fuel price. Biomass and gas cost much the
same per PJ at their cheapest, 3.6 against 3.2, but burning at 0.35
where gas burns at 0.58 adds about 15 USD/MWh, and that is most of the
gap. Carbon being free in the reference case, the top-up is nowhere;
under `CT_CO2` it appears in the forestry province first.

``` r

EBIO <- newTechnology(
  name = "EBIO",
  desc = "Solid-fuel plant, biomass and waste, carbon-neutral",
  units = data.frame(
    capacity = "GW",
    activity = "GWh",
    costs = "MUSD"
  ),
  # Both fuels enter through ONE group, so this is a single flexible plant
  # rather than two: it can burn biomass, waste, or any mix of the two, and
  # nothing here pins it to either.
  input = data.frame(
    comm = c("BIO", "WST"),
    group = "S",
    unit = "PJ",
    combustion = 1
  ),
  output = data.frame(
    comm = "ELC",
    unit = "GWh"
  ),
  group = data.frame(
    group = "S",
    desc = "Solid fuel, biomass or waste",
    unit = "PJ"
  ),
  # `ginp2use` carries BOTH the PJ->GWh conversion and the efficiency, which
  # keeps activity -- and therefore capacity and `invcost` -- measured in
  # ELECTRICAL GWh, as every other generator here is. Putting the efficiency
  # in `cact2cout` instead would leave activity measured in fuel and quietly
  # re-rate `invcost` to a cost per kW of fuel input.
  geff = data.frame(
    group = "S",
    ginp2use = convert("PJ", "GWh", 1) * 0.35
  ),
  # `cinp2ginp` is where the two fuels differ: a PJ of wood is a PJ of group
  # fuel, a PJ of waste only 0.74 of one. Waste is wet and heterogeneous and
  # its steam is kept cool to limit corrosion, so it yields about a quarter
  # less useful heat -- the 0.26-against-0.35 difference, expressed as fuel
  # quality inside one plant instead of as two plants.
  ceff = data.frame(
    comm = c("BIO", "WST"),
    cinp2ginp = c(1, 0.74)
  ),
  af = data.frame(
    af.lo = 0.30, # minimum load, every hour
    rampup = 6, # hours from zero to full output
    rampdown = 6 # hours from full output to zero
  ),
  afs = data.frame(
    timeslice = "ANNUAL",
    afs.up = 0.85 # load factor of the year
  ),
  cap2act = convert("GW*year", "GWh", 1),
  invcost = list(invcost = convert("USD/kW", "MUSD/GW", 1600)),
  fixom = 60,
  vintage = data.frame(
    start = 2030L,
    olife = 30L
  ),
  optimizeRetirement = TRUE
)
draw(EBIO)
```

![](topia-build_files/figure-html/tech-biomass-1.png)

``` r


repo_generators <- newRepository(
  name = "topia_generators",
  ECOA, EGAS, ENUC, ESOL, EWIN, EHYD, STG_HYD, EBIO, EGEO
)
summary(repo_generators)
#>    storage technology 
#>          1          8
```

### Hydrogen

`H2PEM` is an electrolyser: it consumes electricity and produces
hydrogen. Three vintages become available, the first from 2026, each
cheaper and more efficient than the last. Having an hourly electricity
input and an hourly hydrogen output, it can absorb surplus wind and
solar in the hours when they are abundant, which is what makes `STG_H2`
and `EXP_H2` below worth building.

``` r

H2PEM <- newTechnology(
  name = "H2PEM",
  desc = "Water electrolyser, grid-connected",
  units = data.frame(
    capacity = "GW",
    activity = "GWh",
    costs = "MUSD"
  ),
  input = list(
    comm = "ELC",
    unit = "GWh"
  ),
  output = list(
    comm = "H2",
    unit = "GWh"
  ),
  ceff = data.frame(
    vintage = c("2030", "2040", "2050"),
    comm = "ELC",
    cinp2use = c(0.65, 0.70, 0.74) # GWh of H2 per GWh of electricity
  ),
  cap2act = convert("GW*year", "GWh", 1),
  vintage = data.frame(
    vintage = c("2030", "2040", "2050"),
    # the first vintage is on offer from the first year after the base year
    start = c(2026L, 2040L, 2050L),
    end = 2050L,
    olife = 25L
  ),
  invcost = data.frame(
    vintage = c("2030", "2040", "2050"),
    invcost = convert("USD/kW", "MUSD/GW", c(1400, 1000, 800))
  ),
  fixom = data.frame(
    vintage = c("2030", "2040", "2050"),
    fixom = c(40, 34, 30)
  )
)
draw(H2PEM)
```

![](topia-build_files/figure-html/tech-h2-1.png)

## Storage

`STG_ELC` is a four-hour lithium-ion battery with 95% input and output
efficiencies. `stg.invcost` prices energy capacity in MUSD/GWh;
`out.invcost` prices discharge power in MUSD/GW. `inp2out = 1` rates the
charger as the discharger; without it nothing sizes the charger and
charging power is unbounded. Three vintages become available over the
horizon, each cheaper than the last.

``` r

STG_ELC <- newStorage(
  name = "STG_ELC",
  desc = "Lithium-ion battery, four-hour reservoir",
  units = data.frame(
    capacity = "GW",
    activity = "GWh",
    costs = "MUSD"
  ),
  commodity = "ELC",
  cap2act = convert("GW*year", "GWh", 1),
  duration = 4, # GWh per GW = hours
  inp2out = 1,  # charger rated as the discharger: one inverter
  vintage = data.frame(
    vintage = c("2025", "2035", "2045"),
    start = c(2025L, 2035L, 2045L),
    end = c(2030L, 2040L, 2050L),
    olife = c(20L, 20L, 25L)
  ),
  invcost = data.frame(
    vintage = c("2025", "2035", "2045"),
    stg.invcost = convert("USD/kWh", "MUSD/GWh", c(200, 110, 70)),
    out.invcost = convert("USD/kW", "MUSD/GW", c(150, 120, 95))
  ),
  seff = data.frame(inp.eff = 0.95, out.eff = 0.95),
  # The windy east already stores: a base-year run on the full hourly year
  # builds 1.9 GW in `R11` and 1.0 GW in `R12` from nothing, which says the
  # fleet standing in 2025 includes batteries there and the kit was not
  # declaring them. Both halves are declared -- the power rating AND the
  # reservoir, four hours of it, because `duration` is a constraint between
  # two stocks and not a way to derive one from the other: a declared power
  # rating with no reservoir behind it makes the base year build the
  # reservoir instead. It halves by 2050, so the projection replaces the
  # fleet rather than inheriting it forever.
  capacity = data.frame(
    vintage = "2025",
    region    = rep(c("R11", "R12"), times = 2),
    year      = rep(c(2025, 2050), each = 2),
    out.stock = c(2.0, 1.10, 1.0, 0.55),
    stg.stock = c(8.0, 4.40, 4.0, 2.20)
  )
)
draw(STG_ELC)
```

![](topia-build_files/figure-html/storage-1.png)

``` r


STG_H2 <- newStorage(
  name = "STG_H2",
  desc = "Hydrogen store, two hundred hours",
  units = data.frame(
    capacity = "GW",
    activity = "GWh",
    costs = "MUSD"
  ),
  commodity = "H2",
  cap2act = convert("GW*year", "GWh", 1),
  duration = 200, # GWh per GW = hours
  inp2out = 1,    # injection rated as withdrawal
  vintage = data.frame(olife = 30L),
  invcost = data.frame(
    stg.invcost = convert("USD/kWh", "MUSD/GWh", 2),
    out.invcost = convert("USD/kW", "MUSD/GW", 400)
  ),
  seff = data.frame(inp.eff = 0.98, out.eff = 0.98)
)
draw(STG_H2)
```

![](topia-build_files/figure-html/storage-2.png)

``` r


repo_storage <- newRepository(
  name = "topia_storage",
  STG_ELC
)

# the hydrogen chain is declared across three sections: the electrolyser with
# the technologies, the store here, the export with the rest-of-world trade
repo_hydrogen <- newRepository(
  name = "topia_hydrogen",
  H2PEM, STG_H2, EXP_H2
)
```

## Inter-regional trade

`topia$links` is the transmission network, a symmetric region-by-region
matrix settled with the geometry: two regions are linked when they share
a border on most of the four layouts, and a link never crosses another
on the map it was taken from. `R01` is the exception that is not an
exception – it has no link at all. It is the remote region, and a model
in which it balances locally is the point of it rather than an
oversight.

``` r

links <- topia$links[regions, regions]

knitr::kable(
  ifelse(links, "x", ""),
  caption = "Transmission network: a cross marks a linked pair"
)
```

|     | R01 | R02 | R03 | R04 | R05 | R06 | R07 | R08 | R09 | R10 | R11 | R12 |
|:----|:----|:----|:----|:----|:----|:----|:----|:----|:----|:----|:----|:----|
| R01 |     |     |     |     |     |     |     |     |     |     |     |     |
| R02 |     |     | x   |     | x   |     | x   |     |     |     |     |     |
| R03 |     | x   |     |     |     |     | x   |     |     |     |     |     |
| R04 |     |     |     |     | x   | x   |     |     |     |     |     |     |
| R05 |     | x   |     | x   |     | x   | x   |     |     |     |     |     |
| R06 |     |     |     | x   | x   |     |     |     |     | x   |     |     |
| R07 |     | x   | x   |     | x   |     |     | x   |     |     |     |     |
| R08 |     |     |     |     |     |     | x   |     | x   |     |     |     |
| R09 |     |     |     |     |     |     |     | x   |     | x   |     |     |
| R10 |     |     |     |     |     | x   |     |     | x   |     | x   |     |
| R11 |     |     |     |     |     |     |     |     |     | x   |     | x   |
| R12 |     |     |     |     |     |     |     |     |     |     | x   |     |

Transmission network: a cross marks a linked pair {.table}

Each linked pair becomes one bidirectional corridor carrying `ELC`, with
97% transfer efficiency, 350 MUSD/GW investment cost and a 2 USD/MWh
wheeling cost. `cap2act` converts corridor capacity from GW to GWh. The
upper triangle is enough: a pair is one object, declared in both
directions inside it.

Existing capacity is 3 GW on most corridors and 8 GW where **both**
endpoints carry the wind grade `01`. The windy east is meshed more
strongly than the rest because that is where the wind is: a grid gets
built out to collect it. The rule is read off the resource data rather
than listed by hand, so it follows the grades wherever a rebuild puts
them. Its practical effect is that the base year installs nothing – at a
flat 3 GW the 2025 run buys 3.1 GW of extra wire between the two
windiest regions, which would make the base year a forecast rather than
an observation of a fleet that exists.

``` r

pairs <- which(links & upper.tri(links), arr.ind = TRUE)

hi_wind <- unique(as.character(
  win_cl$region[win_cl$cluster == "01"]
))
elc_stock <- function(a, b) if (all(c(a, b) %in% hi_wind)) 8 else 3

repo_transmission <- newRepository("topia_transmission")

for (i in seq_len(nrow(pairs))) {
  a <- regions[pairs[i, 1]]
  b <- regions[pairs[i, 2]]
  trd <- newTrade(
    name = paste0("TBD_ELC_", a, "_", b),
    desc = paste0("Bidirectional transmission line ", a, " - ", b),
    units = data.frame(
      capacity = "GW",
      activity = "GWh",
      costs = "MUSD"
    ),
    commodity = "ELC",
    routes = data.frame(
      src = c(a, b),
      dst = c(b, a)
    ),
    trade = data.frame(
      src = c(a, b),
      dst = c(b, a),
      teff = 0.97
    ),
    cap2act = convert("GW*year", "GWh", 1),
    capacity = data.frame(stock = elc_stock(a, b)),
    invcost = data.frame(
      region = c(a, b),
      invcost = 350
    ),
    varom = data.frame(
      src = c(a, b),
      dst = c(b, a),
      varom = convert("USD/MWh", "MUSD/GWh", 2)
    ),
    vintage = data.frame(olife = 50L)
  )
  repo_transmission <- add(repo_transmission, trd)
}

names(repo_transmission)
#>  [1] "TBD_ELC_R02_R03" "TBD_ELC_R02_R05" "TBD_ELC_R04_R05" "TBD_ELC_R04_R06"
#>  [5] "TBD_ELC_R05_R06" "TBD_ELC_R02_R07" "TBD_ELC_R03_R07" "TBD_ELC_R05_R07"
#>  [9] "TBD_ELC_R07_R08" "TBD_ELC_R08_R09" "TBD_ELC_R06_R10" "TBD_ELC_R09_R10"
#> [13] "TBD_ELC_R10_R11" "TBD_ELC_R11_R12"
```

### Fuel corridors

Coal rail corridors and gas pipelines connect adjacent zones. They are
written out rather than looped because they live at a different
geoframe: `COA` and `GAS` are balanced per zone, so their corridors run
zone to zone and are not in the region matrix.

The two fuels move differently, which is the point of separating them.
Coal leaves the basin in `Z4` on **two** corridors, to `Z3` and to `Z5`,
and runs in **both** directions on each, so a surplus can travel either
way. Gas has **one** pipe and it runs **one way**, `Z2` to `Z3`: a
pipeline is built to deliver from a field to a market, and declaring a
single `routes` row is how that is said – the model then cannot send gas
back, whatever the prices do. Neither fuel reaches `Z1` at all: the
remote zone buys from the rest of the world instead, which is what the
import objects are for. Coal corridors carry 60 PJ/year at 99%
efficiency, the gas pipe 40 PJ/year at 98%. Their capacity unit is
PJ/year, so `cap2act = 1`.

``` r

TBD_COA_Z4_Z3 <- newTrade(
  name = "TBD_COA_Z4_Z3",
  desc = "Coal rail corridor Z4 - Z3",
  units = data.frame(
    capacity = "PJ/year",
    activity = "PJ",
    costs = "MUSD"
  ),
  commodity = "COA",
  routes = data.frame(
    src = c("Z4", "Z3"),
    dst = c("Z3", "Z4")
  ),
  trade = data.frame(
    src = c("Z4", "Z3"),
    dst = c("Z3", "Z4"),
    teff = 0.99
  ),
  cap2act = 1, # capacity in PJ/yr
  capacity = data.frame(stock = 60),
  invcost = data.frame(
    region = c("Z4", "Z3"),
    invcost = 20
  ),
  varom = data.frame(
    src = c("Z4", "Z3"),
    dst = c("Z3", "Z4"),
    varom = 0.3
  ),
  vintage = data.frame(olife = 40L)
)

TBD_COA_Z4_Z5 <- newTrade(
  name = "TBD_COA_Z4_Z5",
  desc = "Coal rail corridor Z4 - Z5",
  units = data.frame(
    capacity = "PJ/year",
    activity = "PJ",
    costs = "MUSD"
  ),
  commodity = "COA",
  routes = data.frame(
    src = c("Z4", "Z5"),
    dst = c("Z5", "Z4")
  ),
  trade = data.frame(
    src = c("Z4", "Z5"),
    dst = c("Z5", "Z4"),
    teff = 0.99
  ),
  cap2act = 1,
  capacity = data.frame(stock = 60),
  invcost = data.frame(
    region = c("Z4", "Z5"),
    invcost = 20
  ),
  varom = data.frame(
    src = c("Z4", "Z5"),
    dst = c("Z5", "Z4"),
    varom = 0.3
  ),
  vintage = data.frame(olife = 40L)
)

TBD_GAS_Z2_Z3 <- newTrade(
  name = "TBD_GAS_Z2_Z3",
  desc = "Gas pipeline Z2 - Z3, one way",
  units = data.frame(
    capacity = "PJ/year",
    activity = "PJ",
    costs = "MUSD"
  ),
  commodity = "GAS",
  # one row, so the pipe runs one way only: gas leaves the producing zone
  routes = data.frame(
    src = "Z2",
    dst = "Z3"
  ),
  trade = data.frame(
    src = "Z2",
    dst = "Z3",
    teff = 0.98
  ),
  cap2act = 1,
  capacity = data.frame(stock = 40),
  invcost = data.frame(
    region = c("Z2", "Z3"),
    invcost = 60
  ),
  varom = data.frame(
    src = "Z2",
    dst = "Z3",
    varom = 0.2
  ),
  vintage = data.frame(olife = 40L)
)

repo_fuel_trade <- newRepository(
  name = "topia_fuel_trade",
  TBD_COA_Z4_Z3, TBD_COA_Z4_Z5,
  TBD_GAS_Z2_Z3
)

names(repo_fuel_trade)
#> [1] "TBD_COA_Z4_Z3" "TBD_COA_Z4_Z5" "TBD_GAS_Z2_Z3"
```

### Drawing the network

Four ready-made views of the same repository.
[`plot_trade_map()`](https://energyRt.org/reference/energyRt-deprecated.md)
draws straight arrows between region centroids;
[`plot_trade_network()`](https://energyRt.org/reference/energyRt-deprecated.md)
curves the edges and scales them by capacity, which separates the links
that are not borders on this particular layout.

``` r

plot_trade_map(repo_transmission, map = gs)
```

![](topia-build_files/figure-html/trade-plot-map-1.png)

``` r

plot_trade_map(repo_fuel_trade, map = gs, comm = "GAS", level = "zone")
```

![](topia-build_files/figure-html/trade-plot-map-2.png)

``` r

plot_trade_map(repo_fuel_trade, map = gs, comm = "COA", level = "zone")
```

![](topia-build_files/figure-html/trade-plot-map-3.png)

``` r

plot_trade_network(repo_transmission, map = gs)
```

![](topia-build_files/figure-html/trade-plot-network-1.png)

The fuel corridors run zone to zone, so they are absent from a
region-level drawing and need `level =` to appear at all:

``` r

plot_trade_network(repo_transmission, map = gs, level = "zone")
```

![](topia-build_files/figure-html/trade-plot-zone-1.png)

A single corridor draws on its own. `R10`-`R11` is the one worth looking
at: both its endpoints carry the wind grade `01`, so it is one of the
three built out to 8 GW rather than 3.

``` r

autoplot(getObject(repo_transmission, name = "TBD_ELC_R10_R11", drop = TRUE),
         map = gs)
```

![](topia-build_files/figure-html/trade-plot-one-1.png)

## The repository

Each group of objects was collected into its own repository as it was
built: `repo_commodities`, `repo_supply`, `repo_weather`,
`repo_generators`, `repo_storage`, `repo_hydrogen`, `repo_transmission`,
`repo_fuel_trade` and `repo_demand`. A group can be inspected, drawn or
swapped on its own – `repo_generators` is the fleet, `repo_hydrogen` the
whole hydrogen chain declared across three sections, and
`repo_transmission` the electricity grid kept apart from
`repo_fuel_trade` because the two sit at different geoframes and carry
different units. Combining them gives the model’s repository:

``` r

repo <- newRepository(
  name = "topia",
  repo_commodities,
  repo_supply,
  repo_weather,
  repo_generators,
  repo_storage,
  repo_hydrogen,
  repo_transmission,
  repo_fuel_trade,
  repo_demand
)
repo
#> repository 'topia': 57 objects.
```

## The model

`TOPIA` combines the repository with the region set, calendar, horizon,
5% discount rate, and spatial hierarchy.

``` r

TOPIA <- newModel(
  name = "TOPIA",
  currency = "MUSD",
  region = regions,
  calendar = calendar,
  horizon = horizon,
  discount = 0.05,
  # Early retirement is gated TWICE: a process opts in with its own
  # `optimizeRetirement = TRUE` (ECOA, EGAS and EBIO do, above), and the
  # model must switch the machinery on here -- it is FALSE by default, and
  # without it no retirement variable is built, so capacity can never fall
  # below the declared stock path and any capacity ceiling below that path
  # is infeasible.
  optimizeRetirement = TRUE,
  data = repo
) |>
  setGeoscale(gs)

TOPIA
#> Name:  TOPIA
```

## Scenario levers

Five optional scenario levers are defined but not added to the base
repository: an emissions cap, a carbon tax, early-retirement limits, a
renewable-hydrogen rule, and a limited supply of investment money.

``` r

CO2_CAP <- newConstraint(
  name = "CO2_CAP",
  eq = "<=",
  for.each = data.frame(
    year = horizon@intervals$mid,
    comm = "CO2"
  ),
  term1 = list(variable = "vEmsFuelTot"),
  rhs = data.frame(
    year = c(2025, 2050),
    rhs = c(5000, 2500) * length(regions)
  ),
  defVal = Inf
)

CT_CO2 <- newTax(
  name = "CT_CO2",
  comm = "CO2",
  tax = data.frame(
    year = c(2025, 2050),
    bal = c(0.02, 0.08)
  )
)
```

`CT_CO2` raises the carbon price from 20 USD/t in 2025 to 80 USD/t in
2050.

``` r

EARLY_RET <- newConstraint(
  name = "EARLY_RET",
  eq = "<=",
  for.each = expand.grid(
    year = c(2030, 2040, 2050),
    tech = c("ECOA", "EGAS"),
    stringsAsFactors = FALSE
  ),
  term1 = list(variable = "vTechCap"),
  rhs = data.frame(
    tech = rep(c("ECOA", "EGAS"), each = 3),
    year = rep(c(2030, 2040, 2050), times = 2),
    rhs = c(
      12, 10, 8, # coal ceiling, GW nationally
      7, 6, 5
    ) # gas ceiling, GW nationally
  ),
  defVal = Inf
)
```

`EARLY_RET` sets national coal and gas capacity ceilings for 2030, 2040
and 2050. Neither `for.each` nor `rhs` carries a region, and
[`newConstraint()`](https://energyRt.org/reference/newConstraint.md)
collapses the region dimension when it interpolates the right-hand side,
so each ceiling applies to the country’s whole fleet rather than to each
region – unlike `CO2_CAP` above, whose `rhs` is multiplied by
`length(regions)` to build a national budget out of a per-region figure.

``` r

GREEN_H2 <- newConstraint(
  name = "GREEN_H2",
  desc = "Electrolysis capped by renewable generation in the same hour",
  eq = "<=",
  for.each = expand.grid(
    region = regions,
    year = c(2030, 2040, 2050),
    timeslice = calendar@timeframes$HOUR,
    stringsAsFactors = FALSE
  ),
  term1 = list(
    variable = "vTechInp",
    for.sum = list(tech = "H2PEM", comm = "ELC")
  ),
  term2 = list(
    variable = "vTechOut",
    for.sum = list(tech = c("ESOL", "EWIN", "EHYD", "EGEO"), comm = "ELC"),
    mult = -1
  ),
  term3 = list(
    variable = "vStorageOut",
    for.sum = list(stg = "STG_HYD", comm = "ELC"),
    mult = -1
  ),
  rhs = 0,
  defVal = 0
)
```

`GREEN_H2` requires the electrolyser’s electricity draw to stay within
renewable generation in the same region and the same timeslice. The
renewable set is `ESOL`, `EWIN`, `EGEO` and the two hydropower plants,
`EHYD` and `STG_HYD`: geothermal counts, and being must-run it
contributes the same amount in every hour, so on the island it raises
the floor under which electrolysis is allowed rather than the peak. It
is an *hourly matching* rule, of the kind used to certify renewable
hydrogen, rather than a physical separation: the same renewable MWh may
back both grid demand and electrolysis, because the model balances one
pooled electricity commodity and cannot trace individual flows. Hydro
counts as renewable here; biomass does not, matching the attribution
used in *TOPIA II*.

Two consequences are worth anticipating. The rule is binding, so
hydrogen output falls and system cost rises. And the hydrogen it
produces is *not* reported as wholly green by an average attribution:
that convention divides the draw among everything generating in the
hour, and fossil plants are still serving other loads at the time. The
constraint and the attribution answer two different questions, which
*TOPIA II* takes up with the solved results.

### Investment money

The reference projection invests unevenly: a great deal in the first
years it may build, little in some periods, and again a great deal when
a cheaper vintage arrives. Nothing in the model so far says that money
is harder to find in a year when everybody builds. `FINANCE` says it,
with three objects.

`FIN` is investment money, in MUSD a year, balanced for the whole
country. `SUP_FIN` supplies it from three sources, each with a volume a
year and a premium: the first 3,000 MUSD cost nothing extra, the next
1,500 cost 10% on top, and anything beyond costs 30%. `FIN_LINK` ties
the two sides together: in every milestone year the investment of all
technologies, storages and trade routes may not exceed the money taken.

``` r

FIN <- newCommodity(
  name = "FIN",
  desc = "Investment money",
  unit = "MUSD",
  timeframe = "ANNUAL",
  geoframe = "nation"
)

fin_sources <- tibble::tribble(
  ~cluster, ~desc,                          ~ava.up, ~cost,
  "T1",     "domestic and public funds",       3000,  0.00,
  "T2",     "commercial loans",                1500,  0.10,
  "T3",     "foreign and high-risk capital",    Inf,  0.30
)

SUP_FIN <- newSupply(
  name = "SUP_FIN",
  desc = "Sources of investment money",
  units = data.frame(
    activity = "MUSD",
    costs = "MUSD"
  ),
  commodity = "FIN",
  unit = "MUSD",
  region = "TOPIA",
  cluster = fin_sources |>
    mutate(order = 1:3) |>
    select(cluster, desc, order),
  supply = fin_sources |>
    mutate(region = "TOPIA") |>
    select(region, cluster, ava.up, cost)
)

# The model already has the investment of every process as a variable, in
# MUSD a year, so the constraint needs no table of costs: it sums the three
# and takes the money supplied off.
FIN_LINK <- newConstraint(
  name = "FIN_LINK",
  desc = "Investment covered by the money taken",
  eq = "<=",
  for.each = data.frame(year = c(2030, 2040, 2050)),
  tech = list(variable = "vTechInv"),
  stg = list(variable = "vStorageInv"),
  trade = list(variable = "vTradeInv"),
  money = list(
    variable = "vSupOut",
    for.sum = list(sup = "SUP_FIN"),
    mult = -1
  ),
  rhs = 0,
  defVal = 0
)

FINANCE <- newRepository(
  name = "finance",
  FIN, SUP_FIN, FIN_LINK
)
```

The premium is not a ceiling. Investment above 4,500 MUSD a year stays
possible, at 30% more, and the model takes it where waiting would cost
more. None of the processes is changed: the constraint reads their
investment and the lever is added to a scenario, or left out, as a
whole.

One difference from a higher `invcost` is worth knowing. An investment
cost is spread over the life of the plant; the premium is the price of a
commodity and is paid once, in the period the plant is built. It
therefore weighs somewhat more than its percentage suggests, most of all
late in the horizon.

## Next steps

**TOPIA II: running scenarios** builds and solves scenarios from this
model.
