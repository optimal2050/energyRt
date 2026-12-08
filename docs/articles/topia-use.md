# TOPIA II: running scenarios

## Overview

**Key functions**

- Prepare and solve:
  [`newModel()`](https://energyRt.org/reference/newModel.md),
  [`setGeoscale()`](https://energyRt.org/reference/setGeoscale.md),
  `interpolate_model(horizon_segment = )`,
  [`solve_scenario()`](https://energyRt.org/reference/solve_model.md).
- Analyse: [`getData()`](https://energyRt.org/reference/getData.md),
  [`getMix()`](https://energyRt.org/reference/getMix.md),
  [`autoplot()`](https://ggplot2.tidyverse.org/reference/autoplot.html),
  [`compare_scenarios()`](https://energyRt.org/reference/compare_scenarios.md),
  [`levcost()`](https://energyRt.org/reference/levcost.md).
- Publish: [`report()`](https://energyRt.org/reference/report.md).

This vignette assembles the packaged `topia$modules` model – built
object by object in *TOPIA I: building the model* – and runs scenarios
on it. Two calls carry every scenario:
[`interpolate_model()`](https://energyRt.org/reference/interpolate_model.md)
expands the model over regions, years and timeslices, and
[`solve_scenario()`](https://energyRt.org/reference/solve_model.md)
writes the solver files, solves and reads the solution back. The horizon
marks 2025 as its base year, so each scenario is two solves:
`horizon_segment = "base_year"` for the first, `base_year_scenario =` to
hand its result to the second.

A scratch project holds the scenarios, runs and registry; the default
solver is set once.

``` r

library(energyRt)
library(ggplot2)
have_sf <- requireNamespace("sf", quietly = TRUE)   # maps need sf
topia_project <- file.path(tempdir(), "topia-test")
topia_project <- file.path("projects", "topia-test")
delete_project(topia_project)
# create_project(topia_project)
# GLPK suits small kits only; a model of this size needs a real LP solver.
set_default_solver(solver_options$julia_highs)
set_default_solver(solver_options$mm_cuopt_wsl)
```

## The smallest TOPIA

[`build_topia()`](https://energyRt.org/reference/build_topia.md) cuts
instances out of the shipped model and authors nothing.
`preset = "tiny"` asks for one province, two technologies and a calendar
of one day per season – the one case GLPK suits, hence the explicit
solver.

``` r

mod_tiny <- build_topia(preset = "tiny", as = "model")
scen_tiny <- interpolate_model(mod_tiny, name = "TINY", verbose = TRUE)
scen_tiny <- solve_scenario(scen_tiny, solver = solver_options$glpk,
                            verbose = TRUE)
getData(scen_tiny, "vObjective", merge = TRUE)   # total system cost, MUSD
```

The sections below repeat the same four steps (build, interpolate,
solve, read) on larger cases and add policy scenarios and reports.

### Asking for less

Three arguments decide an instance’s size. `calendar` has the largest
effect –8,760 hourly timeslices against 96 sampled – while
`max_vintages` and `clusters` drop a variant dimension.

``` r

# one un-vintaged member per process instead of three build-year cohorts
mod_1v <- build_topia(max_vintages = 1, as = "model")

# one wind resource and one solar type per province instead of HI/MD/LO, FL/TH
mod_1c <- build_topia(clusters = FALSE, as = "model")

# both, on a sampled calendar and one zone
mod_min <- build_topia(regions = "Z4", calendar = "d365_h24_1dps",
                       max_vintages = 1, clusters = FALSE, as = "model")
```

`max_vintages` buys the most time: a vintage carries its own hourly
activity throughout its operating span, where a cluster is a fixed
partition that never grows. Both change the numbers – merged vintages
price a 2050 build at the average of the cohorts it replaces, merged
clusters average away a nine-fold spread across wind grades – and
neither touches the fuel supply tiers, which are a cost curve rather
than a resource class.

## The TOPIA model

`topia$modules$electricity` carries the base repository, the regions it
covers, its geoscale and the policy objects used in the scenarios;
calendars, horizons and map layouts sit alongside it. The calendar used
here samples the model’s own `d365_h24` to one day per season, every
hour of it, shrinking the LP about ninety-fold while every grade keeps
its measured series.

``` r

topia_elc <- topia$modules$electricity
# A SAMPLE of `d365_h24`: it records its source, so storage cycles per kept day.
# An AVERAGED calendar (`s4_h24`) labels hours otherwise, losing every weather row.
calendar_sample <- topia$modules$calendars$d365_h24_1dps
horizon_BY2025_50_by10 <- topia$modules$horizons$BY2025_50_by10
topia_elc$regions
```

## Assembling and solving the base model

The walkthrough below runs on one zone. The scenario section runs on all
twelve regions, because the policy objects are defined with national
totals.

``` r

set_progress_bar()
mod <- newModel("TOPIA", data = topia_elc$repo,
                calendar = calendar_sample,
                region = topia_elc$regions,
                horizon = horizon_BY2025_50_by10, discount = 0.05,
                # Retirement is gated twice, by the plant and by the model.
                # Unset, `EARLY_RET` below is infeasible at every value.
                optimizeRetirement = TRUE)
mod <- setGeoscale(mod, topia_elc$geoscale)
get_region(mod)
```

### One zone, for the walkthrough

Z4 holds the lignite basin and the only domestic coal supply, hydro at
R07, the wind coast at R10 and two of the five hydrogen ports, so the
whole chain is visible in four provinces. A whole zone is the only legal
cut, the fuels balancing at the zone; Z3 and Z5 would not stand alone,
being net importers whose severed `TBD_ELC_*` corridors leave the fixed
base-year fleet short of their peak.

``` r

zone  <- "Z4"
mod_Z4 <- subset_model_regions(mod, region = zone)
get_region(mod_Z4)
```

### The base year

2025 is given rather than chosen, so it is solved alone:
`horizon_segment = "base_year"` slices it out of the horizon and
switches endogenous retirement off, an observed retirement being data. A
well-stated base year builds nothing and leaves nothing idle.

``` r

scen_BY2025_Z4 <- interpolate_model(mod_Z4, name = "BY2025_Z4",
                                    horizon_segment = "base_year", verbose = TRUE)
scen_BY2025_Z4 <- solve_scenario(scen_BY2025_Z4, verbose = TRUE)
getData(scen_BY2025_Z4, "vObjective", merge = TRUE)  # the zone's 2025 cost, MUSD

# nothing should appear here
new_by <- getData(scen_BY2025_Z4, "vTechNewCap", merge = TRUE)
new_by
```

### The projection

`base_year_scenario =` carries the base year forward as exogenous stock,
leaving 2030, 2040 and 2050 to solve.

``` r

scen_REF_Z4 <- interpolate_model(mod_Z4, name = "REF_Z4",
                                 base_year_scenario = scen_BY2025_Z4,
                                 verbose = TRUE, check = TRUE)
scen_REF_Z4@modInp@sets$year             # 2030, 2040, 2050

scen_REF_Z4 <- solve_scenario(scen_REF_Z4, verbose = TRUE)
getData(scen_REF_Z4, "vObjective", merge = TRUE) # projection cost, MUSD
```

[`gg_trade_map()`](https://energyRt.org/reference/gg_trade_map.md) reads
the repository rather than a solution, so it draws the whole
twelve-region network whatever scale the solve ran at, over any of the
`topia$geoscales` layouts.

``` r

gg_trade_map(topia_elc$repo, map = topia$geoscales$honeycomb)
```

## Results

The charts and tables below read the solved projection of the zone,
`scen_REF_Z4`.

### Generation and capacity

[`autoplot()`](https://ggplot2.tidyverse.org/reference/autoplot.html) on
a solved scenario draws annual bars by milestone year, one panel per
region. The generation chart shows the output of electricity by process;
storage charging and exports are drawn below zero, and demand is added
as a line.

``` r

autoplot(scen_REF_Z4, "generation")
```

The capacity charts show the installed capacity of technologies and
storage, and the capacity built in each milestone year.

``` r

autoplot(scen_REF_Z4, "capacity")
autoplot(scen_REF_Z4, "new_capacity")
```

### The same data as a table

[`getMix()`](https://energyRt.org/reference/getMix.md) returns the data
behind these charts as a data frame with one row per process, flow,
region and year.

``` r

gen <- getMix(scen_REF_Z4, "generation")
head(gen)

cap <- getMix(scen_REF_Z4, "capacity")
head(cap)
```

Any other variable of the solution is read with
[`getData()`](https://energyRt.org/reference/getData.md), as in the
sections above.

### Hourly dispatch

The `timeslice` argument selects a part of the calendar with a regular
expression. The sampled calendar keeps four days; the chart below shows
the hourly dispatch on one of them, `d196`, in the last milestone year.

``` r

calendar_sample@timeframes$YDAY                 # d015, d105, d196, d288
autoplot(scen_REF_Z4, "generation", timeslice = "^d196")
```

## Scenarios

### The full model

The policy scenarios are defined for the whole country, so the base year
and the reference projection are solved again on all twelve regions.

``` r

scen_BY2025 <- interpolate_model(mod, name = "BY2025",
                                 horizon_segment = "base_year")
scen_BY2025 <- solve_scenario(scen_BY2025)

scen_REF <- interpolate_model(mod, name = "REF",
                              base_year_scenario = scen_BY2025)
scen_REF <- solve_scenario(scen_REF)
getData(scen_REF, "vObjective", merge = TRUE)   # twelve-region reference, MUSD
```

### Policy scenarios

The module ships four policy objects, described in *TOPIA I: building
the model*.

| Scenario | Object | What it does |
|----|----|----|
| `CO2CAP` | `CO2_CAP` | limits national CO2 emissions in each year |
| `CO2TAX` | `CT_CO2` | prices CO2 from 20 USD/t in 2025 to 80 USD/t in 2050 |
| `EARLY_RET` | `EARLY_RET` | limits national coal and gas capacity in 2030, 2040 and 2050 |
| `GREEN_H2` | `GREEN_H2` | keeps the electrolyser’s electricity use within renewable generation in every region and timeslice |

Each scenario adds one of these objects to the model and starts from the
same solved base year.

``` r

# emissions cap
scen_CO2CAP <- interpolate_model(mod, "CO2CAP", topia_elc$CO2_CAP,
                                 base_year_scenario = scen_BY2025)
scen_CO2CAP <- solve_scenario(scen_CO2CAP)
# carbon tax
scen_CO2TAX <- interpolate_model(mod, "CO2TAX", topia_elc$CT_CO2,
                                 base_year_scenario = scen_BY2025)
scen_CO2TAX <- solve_scenario(scen_CO2TAX)
# early fossil retirement
scen_ERET <- interpolate_model(mod, "EARLY_RET", topia_elc$EARLY_RET,
                               base_year_scenario = scen_BY2025)
scen_ERET <- solve_scenario(scen_ERET)
# renewable-backed hydrogen
scen_GRN <- interpolate_model(mod, "GREEN_H2", topia_elc$GREEN_H2,
                              base_year_scenario = scen_BY2025)
scen_GRN <- solve_scenario(scen_GRN)
```

### Comparing the scenarios

[`compare_scenarios()`](https://energyRt.org/reference/compare_scenarios.md)
takes a named list of solved scenarios. The first one is the reference.
Printing the result gives the objective of each scenario, its difference
from the reference, and the variables that changed most.

``` r

scl <- list(REF = scen_REF, CO2CAP = scen_CO2CAP,
            CO2TAX = scen_CO2TAX, EARLY_RET = scen_ERET,
            GREEN_H2 = scen_GRN)
cmp <- compare_scenarios(scl)
cmp
```

[`autoplot()`](https://ggplot2.tidyverse.org/reference/autoplot.html) on
the comparison draws one chart per `type`.

``` r

autoplot(cmp, "objective")    # total discounted cost
autoplot(cmp, "emissions")
autoplot(cmp, "capacity")     # one panel per scenario
```

The overview table holds the total system cost of each scenario.

``` r

with(cmp$overview, setNames(round(objective), scenario))
```

[`getMix()`](https://energyRt.org/reference/getMix.md) and
[`getData()`](https://energyRt.org/reference/getData.md) also accept the
named list and add a `scenario` column to the result. `report(cmp)`
renders the comparison as a document.

## Levelized cost of a process

[`levcost()`](https://energyRt.org/reference/levcost.md) on a solved
scenario returns a process’s ex-post levelized cost: the discounted sum
of its own costs – annualised investment `vTechEac`, fixed and variable
O&M, attributed fuel – over its output in that solution, exact at the
model’s time resolution.

``` r

lc <- levcost(scen_REF, name = "ENUC")      # the existing nuclear fleet
lc$levcost_npv                               # NPV levelized cost, MUSD/GWh
autoplot(lc, type = "components")            # eac / fixom / varom / input, by year
```

`ENUC` runs on base-year capacity, so its investment is already paid:
`eac` is close to zero and the cost consists of fixed O&M and fuel. A
new plant would add its `eac`. The chunk below computes the same cost in
every scenario.

``` r

sapply(scl, function(s) {
  lc <- suppressMessages(levcost(s, name = "ENUC"))
  if (inherits(lc, "levcost")) round(as.numeric(lc$levcost_npv), 2) else NA_real_
})
```

Fuel is attributed from `vTechInp`, which serves the single-fuel
technologies here; a grouped fuel input would need its group activity
instead. [`report()`](https://energyRt.org/reference/report.md) renders
the technology datasheet and the whole-scenario document, and needs
pandoc.

``` r

report(scen_REF, name = "ENUC", format = "html")

# run provenance, solution checks, charts and a role-driven cost breakdown;
# `run =` reports any recorded run, not only the active one
report(scen_REF)
```

## Next steps

Extensions include technologies introduced via scenarios (CCS, CHP,
direct air capture), a finer calendar where storage and the hydrogen
chain have more to earn, and the other `topia$geoscales` layouts. The
workshop exercises give a step-by-step build.
