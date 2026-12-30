# TOPIA II: running scenarios

## Overview

**Key functions**

- Get the model: `topia`,
  [`newModel()`](https://energyRt.org/reference/newModel.md),
  [`setGeoscale()`](https://energyRt.org/reference/setGeoscale.md),
  [`build_topia()`](https://energyRt.org/reference/build_topia.md),
  [`save_model()`](https://energyRt.org/reference/model_store.md).
- Solve:
  [`interpolate_model()`](https://energyRt.org/reference/interpolate_model.md),
  [`save_scenario()`](https://energyRt.org/reference/save_scenario.md),
  [`solve_scenario()`](https://energyRt.org/reference/solve_model.md),
  [`seal_scenario()`](https://energyRt.org/reference/seal.md).
- Reduce:
  [`sample_calendar()`](https://energyRt.org/reference/sample_calendar.md),
  [`subset_model_regions()`](https://energyRt.org/reference/subset_model_regions.md),
  [`aggregate_model_regions()`](https://energyRt.org/reference/aggregate_model_regions.md).
- Analyse: [`getData()`](https://energyRt.org/reference/getData.md),
  [`getMix()`](https://energyRt.org/reference/getMix.md),
  [`autoplot()`](https://ggplot2.tidyverse.org/reference/autoplot.html),
  [`compare_scenarios()`](https://energyRt.org/reference/compare_scenarios.md),
  [`levcost()`](https://energyRt.org/reference/levcost.md),
  [`report()`](https://energyRt.org/reference/report.md).

This vignette takes the TOPIA model built object by object in *TOPIA I:
building the model* and runs scenarios on it. The base year is solved
once, on the full hourly year, and kept. The projections are then solved
on a sampled calendar and start from that base year. The last sections
reduce the model further, in space and in its variants.

Two calls carry every scenario:
[`interpolate_model()`](https://energyRt.org/reference/interpolate_model.md)
expands the model over regions, years and timeslices, and
[`solve_scenario()`](https://energyRt.org/reference/solve_model.md)
writes the solver files, solves and reads the solution back.
[`save_scenario()`](https://energyRt.org/reference/save_scenario.md)
stores the scenario in the project after each of them.

A project holds the models, scenarios and runs. The default solver is
set once.

``` r

library(energyRt)
library(ggplot2)
have_sf <- requireNamespace("sf", quietly = TRUE)   # maps need sf
project <- file.path(tempdir(), "topia")
create_project(project)
set_default_solver(solver_options$julia_highs)
```

## Getting the model

The model is available in two ways. Both give the same objects, regions,
calendar and horizon.

The first assembles it from the shipped dataset.
`topia$modules$electricity` carries the repository, the regions it
covers, its geoscale and the policy objects used in the scenarios; the
calendars and horizons sit beside it.

``` r

topia_elc <- topia$modules$electricity
mod <- newModel("TOPIA", data = topia_elc$repo,
                calendar = topia$modules$calendars$d365_h24,
                region = topia_elc$regions,
                horizon = topia$modules$horizons$BY2025_50_by10,
                discount = 0.05,
                # Retirement is switched on twice, by the plant and by the
                # model. Unset here, `EARLY_RET` below is infeasible.
                optimizeRetirement = TRUE)
mod <- setGeoscale(mod, topia_elc$geoscale)
```

The second is
[`build_topia()`](https://energyRt.org/reference/build_topia.md), which
returns the shipped model in one call and takes arguments that cut it
down. They are used in the last section.

``` r

mod_built <- build_topia(as = "model")
setequal(names(getObject(mod)), names(getObject(mod_built)))   # TRUE
```

The vignette continues with `mod`, the full model: twelve provinces,
8,760 hourly timeslices, milestone years 2025 to 2050. It is saved to
the project, and [`size()`](https://energyRt.org/reference/size.md)
reports what it holds.

``` r

mod <- save_model(mod)
size(mod)
get_region(mod)
```

## The base year, on the full year

2025 is observed, not chosen, so it is solved alone:
`horizon_segment = "base_year"` takes it out of the horizon and fixes
capacity at the declared stock. It is solved on the full hourly year,
because every later scenario starts from it and it is solved only once.
The linear program has about four million variables.

``` r

scen_BY2025 <- interpolate_model(mod, name = "BY2025",
                                 horizon_segment = "base_year")
scen_BY2025 <- save_scenario(scen_BY2025)
scen_BY2025 <- solve_scenario(scen_BY2025)
scen_BY2025 <- save_scenario(scen_BY2025)
getData(scen_BY2025, "vObjective", merge = TRUE)        # 2025 system cost, MUSD
```

A well-stated base year builds nothing and leaves no demand unserved.
Both are read from the solution.

``` r

getData(scen_BY2025, "vTechNewCap", merge = TRUE)       # expected empty
getData(scen_BY2025, "vImportRow", imp = "VOLL", merge = TRUE)   # expected empty
```

The solved base year is then sealed. A sealed scenario cannot be
overwritten, so every projection below starts from the same base year.

``` r

seal_scenario(scen_BY2025, outputs = TRUE)
```

## A sampled calendar for the projections

A projection covers three milestone years and adds investment, so the
full hourly year is about three times the base-year problem. A sampled
calendar keeps part of the year at full hourly detail. The one below
keeps one week per season: 672 hours, 7.7% of the year.
[`sample_calendar()`](https://energyRt.org/reference/sample_calendar.md)
records the calendar it was taken from, so the kept hours are weighted
back to a full year and storage cycles within each kept day.

``` r

cal <- topia$modules$calendars$d365_h24
days <- sprintf("d%03d", c(12:18, 102:108, 193:199, 285:291))
week_hours <- cal@timeframes$HOUR[substr(cal@timeframes$HOUR, 1, 4) %in% days]
cal_1wps <- sample_calendar(cal, slices = week_hours, name = "d365_h24_1wps")
cal_1wps@year_fraction
```

The model is not changed. The sampled calendar is given to
[`interpolate_model()`](https://energyRt.org/reference/interpolate_model.md),
and `base_year_scenario =` carries the solved base year forward as
exogenous stock. The base year and the projection need not share a
calendar: what is carried is capacity, which has no timeslice.

``` r

scen_REF_1wps <- interpolate_model(mod,
                                   name = "REF",
                                   cal_1wps,               # the sampled calendar
                                   base_year_scenario = scen_BY2025)
scen_REF_1wps <- save_scenario(scen_REF_1wps)
scen_REF_1wps@modInp@sets$year                          # 2030, 2040, 2050
scen_REF_1wps <- solve_scenario(scen_REF_1wps)
scen_REF_1wps <- save_scenario(scen_REF_1wps)
getData(scen_REF_1wps, "vObjective", merge = TRUE)      # projection cost, MUSD
```

### Policy scenarios

The module ships five levers, described in *TOPIA I: building the
model*.

| Scenario | Object | What it does |
|----|----|----|
| `CO2CAP` | `CO2_CAP` | limits national CO2 emissions in each year |
| `CO2TAX` | `CT_CO2` | prices CO2 from 20 USD/t in 2025 to 80 USD/t in 2050 |
| `EARLY_RET` | `EARLY_RET` | limits national coal and gas capacity in 2030, 2040 and 2050 |
| `GREEN_H2` | `GREEN_H2` | keeps the electrolyser’s electricity use within renewable generation in every region and timeslice |
| `FINANCE` | `FINANCE` | supplies investment money in three tiers, dearer above 3,000 and above 4,500 MUSD a year |

Each scenario adds one of these objects to the model and starts from the
same solved base year. The call differs from the reference projection in
one argument, the policy object.

**Emissions cap.** `CO2_CAP` limits the national CO2 emissions of each
milestone year. The cap binds the whole country, so the regions share it
at least cost.

``` r

scen_CO2CAP_1wps <- interpolate_model(mod,
                                      name = "CO2CAP",
                                      cal_1wps,            # the sampled calendar
                                      topia_elc$CO2_CAP,   # the emissions cap
                                      base_year_scenario = scen_BY2025)
scen_CO2CAP_1wps <- save_scenario(scen_CO2CAP_1wps)
scen_CO2CAP_1wps <- solve_scenario(scen_CO2CAP_1wps)
scen_CO2CAP_1wps <- save_scenario(scen_CO2CAP_1wps)
```

**Carbon tax.** `CT_CO2` prices CO2 from 20 USD/t in 2025 to 80 USD/t in
2050. Emissions are not limited; they are reduced where that costs less
than the tax.

``` r

scen_CO2TAX_1wps <- interpolate_model(mod,
                                      name = "CO2TAX",
                                      cal_1wps,            # the sampled calendar
                                      topia_elc$CT_CO2,    # the carbon tax
                                      base_year_scenario = scen_BY2025)
scen_CO2TAX_1wps <- save_scenario(scen_CO2TAX_1wps)
scen_CO2TAX_1wps <- solve_scenario(scen_CO2TAX_1wps)
scen_CO2TAX_1wps <- save_scenario(scen_CO2TAX_1wps)
```

**Early retirement.** `EARLY_RET` limits the national coal and gas
capacity in 2030, 2040 and 2050. Existing plants above the limit are
retired before the end of their life, which is why the model was
assembled with `optimizeRetirement = TRUE`.

``` r

scen_ERET_1wps <- interpolate_model(mod,
                                    name = "EARLY_RET",
                                    cal_1wps,              # the sampled calendar
                                    topia_elc$EARLY_RET,   # the fossil capacity limit
                                    base_year_scenario = scen_BY2025)
scen_ERET_1wps <- save_scenario(scen_ERET_1wps)
scen_ERET_1wps <- solve_scenario(scen_ERET_1wps)
scen_ERET_1wps <- save_scenario(scen_ERET_1wps)
```

**Renewable hydrogen.** `GREEN_H2` keeps the electricity used by the
electrolyser within renewable generation, in every region and timeslice.

``` r

scen_GRN_1wps <- interpolate_model(mod,
                                   name = "GREEN_H2",
                                   cal_1wps,               # the sampled calendar
                                   topia_elc$GREEN_H2,     # the hydrogen rule
                                   base_year_scenario = scen_BY2025)
scen_GRN_1wps <- save_scenario(scen_GRN_1wps)
scen_GRN_1wps <- solve_scenario(scen_GRN_1wps)
scen_GRN_1wps <- save_scenario(scen_GRN_1wps)
```

**Limited investment money.** `FINANCE` is a repository of three
objects: the money, its sources in three priced tiers, and a constraint
that total investment may not exceed the money taken. The reference
projection invests in bursts, in the first years it may build and again
when a cheaper vintage arrives; with dearer money above a level, the
same investment is spread over the periods. Investment by period is read
from `vTechInv`, `vStorageInv` and `vTradeInv`, and the money taken from
each tier from the supply.

``` r

scen_FIN_1wps <- interpolate_model(mod,
                                   name = "FINANCE",
                                   cal_1wps,               # the sampled calendar
                                   topia_elc$FINANCE,      # money in tiers
                                   base_year_scenario = scen_BY2025)
scen_FIN_1wps <- save_scenario(scen_FIN_1wps)
scen_FIN_1wps <- solve_scenario(scen_FIN_1wps)
scen_FIN_1wps <- save_scenario(scen_FIN_1wps)
getData(scen_FIN_1wps, "vTechInv", merge = TRUE)           # MUSD a year
getData(scen_FIN_1wps, "vSupOut", comm = "FIN", merge = TRUE)   # by tier
```

## Results

The charts and tables below read the solved reference projection,
`scen_REF_1wps`.

### Generation and capacity

[`autoplot()`](https://ggplot2.tidyverse.org/reference/autoplot.html) on
a solved scenario draws annual bars by milestone year, one panel per
region. The generation chart shows the output of electricity by process;
storage charging and exports are drawn below zero, and demand is added
as a line.

``` r

autoplot(scen_REF_1wps, "generation")
```

The capacity charts show the installed capacity of technologies and
storage, and the capacity built in each milestone year.

``` r

autoplot(scen_REF_1wps, "capacity")
autoplot(scen_REF_1wps, "new_capacity")
```

### The same data as a table

[`getMix()`](https://energyRt.org/reference/getMix.md) returns the data
behind these charts as a data frame with one row per process, flow,
region and year.

``` r

gen <- getMix(scen_REF_1wps, "generation")
head(gen)

cap <- getMix(scen_REF_1wps, "capacity")
head(cap)
```

Any other variable of the solution is read with
[`getData()`](https://energyRt.org/reference/getData.md), as in the
sections above.

### Hourly dispatch

The `timeslice` argument selects a part of the calendar with a regular
expression. The chart below shows the hourly dispatch of the summer week
kept by the sample, days `d193` to `d199`.

``` r

autoplot(scen_REF_1wps, "generation", timeslice = "^d19[3-9]")
```

### Comparing the scenarios

[`compare_scenarios()`](https://energyRt.org/reference/compare_scenarios.md)
takes a named list of solved scenarios. The first one is the reference.
Printing the result gives the objective of each scenario, its difference
from the reference, and the variables that changed most.

``` r

scl <- list(REF = scen_REF_1wps, CO2CAP = scen_CO2CAP_1wps,
            CO2TAX = scen_CO2TAX_1wps, EARLY_RET = scen_ERET_1wps,
            GREEN_H2 = scen_GRN_1wps)
cmp_1wps <- compare_scenarios(scl)
cmp_1wps
```

[`autoplot()`](https://ggplot2.tidyverse.org/reference/autoplot.html) on
the comparison draws one chart per `type`.

``` r

autoplot(cmp_1wps, "objective")    # total discounted cost
autoplot(cmp_1wps, "emissions")
autoplot(cmp_1wps, "capacity")     # one panel per scenario
```

The overview table holds the total system cost of each scenario.

``` r

with(cmp_1wps$overview, setNames(round(objective), scenario))
```

[`getMix()`](https://energyRt.org/reference/getMix.md) and
[`getData()`](https://energyRt.org/reference/getData.md) also accept the
named list and add a `scenario` column to the result. `report(cmp_1wps)`
renders the comparison as a document.

### Levelized cost of a process

[`levcost()`](https://energyRt.org/reference/levcost.md) on a solved
scenario returns a process’s ex-post levelized cost: the discounted sum
of its own costs (annualised investment, fixed and variable O&M,
attributed fuel) over its output in that solution, at the model’s time
resolution.

``` r

lc_ENUC <- levcost(scen_REF_1wps, name = "ENUC")   # the existing nuclear fleet
lc_ENUC$levcost_npv                                # NPV levelized cost, MUSD/GWh
autoplot(lc_ENUC, type = "components")             # by cost component and year
```

`ENUC` runs on base-year capacity, so its investment is already paid:
the annualised investment is close to zero and the cost consists of
fixed O&M and fuel.
[`report()`](https://energyRt.org/reference/report.md) renders the
technology datasheet and the whole-scenario document, and needs pandoc.

``` r

report(scen_REF_1wps, name = "ENUC", format = "html")
report(scen_REF_1wps)
```

## Several weather years

The scenarios above see one year of weather, 2025. Capacity sized on one
year is sized for that year’s wind, sun, water and load. The dataset
holds two more weather years, 2019 and 2022, and a scenario can be run
on all three: one set of capacities is chosen, it is operated in each
weather year, and the operating costs enter the objective as their mean.

`build_topia(wyear = )` writes the weather years side by side into the
weather objects. That includes `WLOAD`, the load shape that `DEM_ELC`
multiplies in, so each weather year has its own hourly load next to its
own wind and sun. The demand level and its path over the milestones are
not changed.

``` r

topia_wy <- build_topia(wyear = c(2019, 2022, 2025))
topia_wy$wyear
head(getObject(topia_wy$repo)$WLOAD@weather)
```

The model is assembled as before, with the weather years declared in
[`newModel()`](https://energyRt.org/reference/newModel.md). Named
numbers give them weights,
`wyear = c("2019" = 1, "2022" = 2, "2025" = 1)`; plain years weigh the
same.

``` r

mod_wy <- newModel("TOPIA_WY", data = topia_wy$repo,
                   calendar = topia$modules$calendars$d365_h24,
                   region = topia_wy$regions,
                   horizon = topia$modules$horizons$BY2025_50_by10,
                   discount = 0.05,
                   optimizeRetirement = TRUE,
                   wyear = topia_wy$wyear)
mod_wy <- setGeoscale(mod_wy, topia_wy$geoscale)
mod_wy <- save_model(mod_wy)
```

The projection starts from the same solved base year and uses the same
sampled calendar. The problem is about three times the size of the
reference projection, because every hourly variable exists once per
weather year.

``` r

scen_REF_WY_1wps <- interpolate_model(mod_wy,
                                      name = "REF_WY",
                                      cal_1wps,
                                      base_year_scenario = scen_BY2025)
scen_REF_WY_1wps <- save_scenario(scen_REF_WY_1wps)
scen_REF_WY_1wps <- solve_scenario(scen_REF_WY_1wps)
scen_REF_WY_1wps <- save_scenario(scen_REF_WY_1wps)
getData(scen_REF_WY_1wps, "vObjective", merge = TRUE)
```

Capacity has no weather year; hourly results have one.
[`getData()`](https://energyRt.org/reference/getData.md) returns the
weather years apart with `wyear = NULL`, one of them by name, or their
weighted mean with `wyear = "mean"`.

``` r

getData(scen_REF_WY_1wps, "vTechNewCap", merge = TRUE)      # one decision

out <- getData(scen_REF_WY_1wps, "vTechOut", comm = "ELC", year = 2050,
               wyear = NULL, merge = TRUE)                  # by weather year
unique(out$wyear)
```

[`commodity_balance()`](https://energyRt.org/reference/commodity_balance.md)
gives the sources and sinks of a commodity, here by process and year. It
reads the mean year by default and one weather year when it is named, so
the same system can be compared in a windy and in a calm year.

``` r

commodity_balance(scen_REF_WY_1wps, "ELC", detail = "process", by = "year")
commodity_balance(scen_REF_WY_1wps, "ELC", detail = "process", by = "year",
                  wyear = 2022)
```

The charts show the mean year. An hourly dispatch belongs to one weather
year, which is named.

``` r

autoplot(scen_REF_WY_1wps, "generation")
autoplot(scen_REF_WY_1wps, "generation", timeslice = "^d19[3-9]", wyear = 2022)
```

## Sampling regions

A model is also reduced in space.
[`subset_model_regions()`](https://energyRt.org/reference/subset_model_regions.md)
keeps a part of the country: it drops the objects and trade routes
outside the kept regions and filters the geoscale. A whole zone is the
only legal cut, because the fuels balance at the zone.

Zone `Z4` holds the lignite basin and the only domestic coal supply,
hydro at `R07`, the wind coast at `R10` and two of the five hydrogen
ports, so the whole chain is visible in four provinces.

``` r

mod_Z4 <- subset_model_regions(mod, region = "Z4", name = "TOPIA_Z4")
mod_Z4 <- save_model(mod_Z4)
get_region(mod_Z4)
size(mod_Z4)
```

The regional model runs the same scenarios. The base year solved for the
whole country serves it as well: the carried capacity is narrowed to the
regions the model keeps.

``` r

scen_REF_Z4_1wps <- interpolate_model(mod_Z4, cal_1wps, name = "REF",
                                      base_year_scenario = scen_BY2025)
scen_REF_Z4_1wps <- save_scenario(scen_REF_Z4_1wps)
scen_REF_Z4_1wps <- solve_scenario(scen_REF_Z4_1wps)
scen_REF_Z4_1wps <- save_scenario(scen_REF_Z4_1wps)
getData(scen_REF_Z4_1wps, "vObjective", merge = TRUE)   # the zone's cost, MUSD
```

The policy objects are defined with national totals, so the policy
scenarios belong to the twelve-region model.
[`gg_trade_map()`](https://energyRt.org/reference/gg_trade_map.md) reads
a repository, not a solution, and draws the network the cut was taken
from.

``` r

gg_trade_map(topia_elc$repo, map = topia$geoscales$honeycomb)
```

## Further reduction

Three more reductions are available. Each changes the numbers as well as
the size, so a reduced model is a different model, with its own name.

**Aggregating regions.**
[`aggregate_model_regions()`](https://energyRt.org/reference/aggregate_model_regions.md)
merges the provinces of each zone into one region. The network inside a
zone disappears; the corridors between zones remain.

``` r

mod_zones <- aggregate_model_regions(mod, level = "zone", name = "TOPIA_ZONES")
get_region(mod_zones)
size(mod_zones)
```

**Dropping vintages and clusters.**
[`build_topia()`](https://energyRt.org/reference/build_topia.md) cuts
along the variant dimensions. `max_vintages = 1` keeps one member per
process in place of three build-year cohorts. `clusters = FALSE` keeps
one wind resource and one solar type per province in place of the wind
grades `01` to `03` and the solar types `01` and `02`.

``` r

mod_1vin <- build_topia(max_vintages = 1, as = "model", name = "TOPIA_1VIN")
mod_1cl <- build_topia(clusters = FALSE, as = "model", name = "TOPIA_1CL")
size(mod_1vin)
size(mod_1cl)
```

Merging vintages removes the most: a vintage carries its own hourly
activity throughout its operating life. Merged vintages price a 2050
build at the average of the cohorts they replace, and merged clusters
average away the spread between wind grades. Neither touches the fuel
supply tiers.

**Combining them.** The arguments of
[`build_topia()`](https://energyRt.org/reference/build_topia.md)
combine, and `preset = "tiny"` is the smallest instance: one province,
two technologies and one day per season. It is the one case GLPK suits.

``` r

mod_Z4_min <- build_topia(regions = "Z4", calendar = "d365_h24_1dps",
                          max_vintages = 1, clusters = FALSE,
                          as = "model", name = "TOPIA_Z4_MIN")
size(mod_Z4_min)

mod_tiny <- build_topia(preset = "tiny", as = "model", name = "TOPIA_TINY")
scen_TINY <- interpolate_model(mod_tiny, name = "TINY")
scen_TINY <- solve_scenario(scen_TINY, solver = solver_options$glpk)
getData(scen_TINY, "vObjective", merge = TRUE)          # total cost, MUSD
```

A model made by
[`build_topia()`](https://energyRt.org/reference/build_topia.md) leaves
`optimizeRetirement` at its default, so the `EARLY_RET` scenario needs
the model assembled with
[`newModel()`](https://energyRt.org/reference/newModel.md), as at the
start of this vignette.

## Next steps

Extensions include technologies introduced through scenarios (CCS, CHP,
direct air capture), other samples of the calendar, and the other
`topia$geoscales` layouts. The model-size and resolution articles
describe the reductions in detail.
