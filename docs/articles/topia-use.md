# TOPIA II: running scenarios

## Overview

**Key functions**

- Prepare and solve:
  [`newModel()`](https://energyRt.org/reference/newModel.md),
  [`setGeoscale()`](https://energyRt.org/reference/setGeoscale.md),
  `interpolate_model(horizon_segment = )`,
  [`solve_scenario()`](https://energyRt.org/reference/solve_model.md).
- Analyse: [`getData()`](https://energyRt.org/reference/getData.md),
  [`autoplot()`](https://ggplot2.tidyverse.org/reference/autoplot.html),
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
library(dplyr)
library(ggplot2)
have_sf  <- requireNamespace("sf", quietly = TRUE)        # maps need sf
have_pal <- requireNamespace("energypal", quietly = TRUE) # palette + order
topia_project <- file.path(tempdir(), "topia")
unlink(topia_project, recursive = TRUE)
create_project(topia_project)
# GLPK suits small kits only; a model of this size needs a real LP solver.
set_default_solver(solver_options$julia_highs)
```

## The smallest TOPIA

[`build_topia()`](https://energyRt.org/reference/build_topia.md) cuts
instances out of the shipped model and authors nothing.
`preset = "tiny"` asks for one province, three technologies and a
calendar of one day per season – the one case GLPK suits, hence the
explicit solver.

``` r

mod_tiny <- build_topia(preset = "tiny", as = "model")
scen_tiny <- interpolate_model(mod_tiny, name = "TINY", verbose = FALSE)
scen_tiny <- solve_scenario(scen_tiny, solver = solver_options$glpk,
                            verbose = FALSE)
getData(scen_tiny, "vObjective", merge = TRUE)   # total system cost, MUSD
```

Build, interpolate, solve, read: everything below is the same four calls
on larger cases, with the levers and the reports added.

### Asking for less

Three arguments decide an instance’s size. `calendar` is the largest
lever – 9,126 timeslices hourly against about a hundred sampled – while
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
covers, its geoscale and the scenario levers; calendars, horizons and
map layouts sit alongside it. The calendar used here samples the model’s
own `d365_h24` to one day per season, every hour of it, shrinking the LP
about ninety-fold while every grade keeps its measured series.

``` r

topia_elc <- topia$modules$electricity
# A SAMPLE of `d365_h24`: it records its source, so storage cycles per kept day.
# An AVERAGED calendar (`s4_h24`) labels hours otherwise, losing every weather row.
calendar_sample <- topia$modules$calendars$d365_h24_1dps
horizon_BY2025_50_by10 <- topia$modules$horizons$BY2025_50_by10
topia_elc$regions
```

## Assembling and solving the base model

The walkthrough below runs on one zone and the scenario section on all
twelve regions, where the national levers are correctly scaled; every
number names its scale.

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
new_by[new_by$value > 1e-6, ]
```

### The projection

`base_year_scenario =` carries the base year forward as exogenous stock,
leaving 2030, 2040 and 2050 to solve.

``` r

scen_BASE_Z4 <- interpolate_model(mod_Z4, name = "BASE_Z4",
                                  base_year_scenario = scen_BY2025_Z4,
                                  verbose = TRUE, check = TRUE)
scen_BASE_Z4@modInp@sets$year             # 2030, 2040, 2050

scen_BASE_Z4 <- solve_scenario(scen_BASE_Z4, verbose = TRUE)
getData(scen_BASE_Z4, "vObjective", merge = TRUE) # projection cost, MUSD
```

[`gg_trade_map()`](https://energyRt.org/reference/gg_trade_map.md) reads
the repository rather than a solution, so it draws the whole
twelve-region network whatever scale the solve ran at, over any of the
`topia$geoscales` layouts.

``` r

gg_trade_map(topia_elc$repo, map = topia$geoscales$honeycomb)
```

## Reading the solution

### The electricity balance

The bands take their colours and their order from the `carriers` palette
in **energypal**. TOPIA’s own codes are mapped onto that vocabulary
explicitly, a fuzzy lookup matching `NUC` to nothing and `EGAS` to
enhanced geothermal.

``` r

pal <- energypal::energypal("carriers", order = "merit_order",
                            include_groups = FALSE, include_subtypes = FALSE)

carrier_of <- c(ESOL = "Solar", EWIN = "Wind", EHYD = "Hydro",
                ENUC = "Nuclear", EBIO = "Bioenergy", EGEO = "Geothermal",
                ECOA = "FossilCoal", EGAS = "FossilGas")

stem <- function(x) sub("_(VIN|CL).*$", "", x)   # drop vintage/cluster suffixes
```

Sources stack above zero and consumers below: final demand (`vDemInp`),
the electrolyser’s draw (`vTechInp`) and storage charging
(`vStorageInp`).

``` r

gen <- getData(scen_BASE_Z4, "vTechOut", comm = "ELC", merge = TRUE)
elc_use <- getData(scen_BASE_Z4, "vTechInp", comm = "ELC", merge = TRUE)
elc_dem <- getData(scen_BASE_Z4, "vDemInp", comm = "ELC", merge = TRUE)
elc_sto <- getData(scen_BASE_Z4, "vStorageInp", comm = "ELC", merge = TRUE)

sources <- gen |>
  mutate(band = unname(carrier_of[stem(tech)])) |>
  group_by(year, band) |>
  summarise(GWh = sum(value), .groups = "drop")

consumers <- bind_rows(
  elc_dem |> mutate(band = "Electricity"),
  elc_use |> mutate(band = "Hydrogen"),
  elc_sto |> mutate(band = "Storage")) |>
  group_by(year, band) |>
  summarise(GWh = -sum(value), .groups = "drop")

balance <- bind_rows(sources, consumers)
balance$band <- factor(balance$band, levels = names(pal))

ggplot(balance, aes(factor(year), GWh, fill = band)) +
  geom_col() +
  geom_hline(yintercept = 0, linewidth = 0.3) +
  scale_fill_manual(values = pal, breaks = names(pal), drop = TRUE) +
  labs(x = "year", y = "GWh", fill = "carrier",
       title = "The electricity balance (BASE)",
       subtitle = "sources above zero, consumers below") +
  theme_bw()
```

Generation runs well above final demand because the electrolyser is a
large load. Storage appears from 2040 on, once the solar build is big
enough for intra-day shifting to earn its capital. Trade is not a
consumer – `vTradeIr` moves electricity between regions rather than out
of the system – so the gap between the two sides is the line losses, 3%
at each hop.

``` r

balance |>
  mutate(GWh = round(GWh)) |>
  arrange(band) |>
  tidyr::pivot_wider(id_cols = band, names_from = year, values_from = GWh,
                     values_fill = 0) |>
  knitr::kable(caption = "The electricity balance, GWh (consumers negative)")
```

### The colour of the hydrogen

Hydrogen is conventionally named for the electricity that made it, but
electricity is a pooled commodity: the solution records generation and
electrolyser draw in the same region-hour and nothing about which flowed
into which. The convention here is the hourly average mix, and
`timeframe = "highest"` keeps the timeslice detail an annual average
would lose along with any evidence of when the electrolyser ran.

``` r

gen_h <- getData(scen_BASE_Z4, "vTechOut", comm = "ELC", merge = TRUE,
                 timeframe = "highest")
use_h <- getData(scen_BASE_Z4, "vTechInp", comm = "ELC", merge = TRUE,
                 timeframe = "highest")

colour_of <- c(Solar = "GreenHydrogen", Wind = "GreenHydrogen",
               Hydro = "GreenHydrogen", Nuclear = "PinkHydrogen",
               Bioenergy = "OtherHydrogen", FossilCoal = "GreyHydrogen",
               FossilGas = "GreyHydrogen")

draw <- use_h |>
  filter(stem(tech) == "H2ELC") |>
  group_by(region, year, timeslice) |>
  summarise(drawn = sum(value), .groups = "drop")

h2_colour <- gen_h |>
  group_by(region, year, timeslice) |>
  mutate(share = value / sum(value)) |>
  ungroup() |>
  inner_join(draw, by = c("region", "year", "timeslice")) |>
  mutate(colour = unname(colour_of[carrier_of[stem(tech)]]),
         GWh = share * drawn) |>
  group_by(year, colour) |>
  summarise(GWh = sum(GWh), .groups = "drop")

ggplot(h2_colour, aes(factor(year), GWh, fill = colour)) +
  geom_col(position = "fill") +
  scale_fill_manual(values = energypal::energypal_colors(
    unique(h2_colour$colour), palette = "carriers")) +
  labs(x = "year", y = "share of the electricity consumed", fill = "colour",
       title = "The colour of the hydrogen (BASE)",
       subtitle = paste("the electrolyser's draw attributed to the",
                        "hourly generation mix")) +
  theme_bw()
```

Just under two thirds comes out green, a bit over a third grey and 1%
from biomass. No pink appears although the country has a reactor:
attribution is per region and hour, and the electrolysers stand at R09
and R10 while the plant is at R04.

``` r

c(attributed = round(sum(h2_colour$GWh)),
  drawn = round(sum(elc_use$value)))
```

The attributed total matches the recorded draw, which is the check that
the attribution neither invents nor loses energy. Per region the colour
follows local generation: 87% green on the wind coast at R10, about half
grey at R09 beside the lignite basin.

``` r

h2_region <- gen_h |>
  group_by(region, year, timeslice) |>
  mutate(share = value / sum(value)) |>
  ungroup() |>
  inner_join(draw, by = c("region", "year", "timeslice")) |>
  mutate(colour = unname(colour_of[carrier_of[stem(tech)]]),
         GWh = share * drawn) |>
  filter(year == max(year)) |>
  group_by(region, colour) |>
  summarise(GWh = sum(GWh), .groups = "drop_last") |>
  mutate(share = round(100 * GWh / sum(GWh), 1)) |>
  ungroup()

h2_region |>
  tidyr::pivot_wider(id_cols = region, names_from = colour,
                     values_from = share, values_fill = 0) |>
  knitr::kable(caption = "The colour of the hydrogen by region, final year (%)")
```

The convention is one of several. A marginal attribution would ask which
plant changed output because the electrolyser ran, needing duals or a
counterfactual solve; a stricter hourly-matching rule would leave the
non-renewable remainder uncoloured. What matters is that the rule is
stated beside the number.

The dispatch over a representative summer day – `d196`, one of the four
days the sample keeps: generation stacked by technology, storage
charging below zero, demand as the line.

``` r

calendar_sample@timeframes$YDAY                 # d015, d105, d196, d288
autoplot(scen_BASE_Z4, "generation", timeslice = "^d196")
```

## Scenarios: layering the levers

The scenarios run on all twelve regions. `CO2_CAP` and `EARLY_RET` carry
national totals keyed by year, which mean something else applied to a
quarter of the system, and `GREEN_H2`’s `for.each` names all twelve
provinces, so on a subset it refuses outright. The base year and the
baseline projection are therefore solved again at full scale.

``` r

scen_BY2025 <- interpolate_model(mod, name = "BY2025",
                                 horizon_segment = "base_year", verbose = FALSE)
scen_BY2025 <- solve_scenario(scen_BY2025, verbose = FALSE)

scen_BASE <- interpolate_model(mod, name = "BASE",
                               base_year_scenario = scen_BY2025, verbose = FALSE)
scen_BASE <- solve_scenario(scen_BASE, verbose = FALSE)
getData(scen_BASE, "vObjective", merge = TRUE)   # twelve-region baseline, MUSD
```

Each scenario adds a pre-built lever to that model, from the same base
year: 2025 is an observation no lever can change.

``` r

# emissions cap
scen_CO2CAP <- interpolate_model(mod, "CO2CAP", topia_elc$CO2_CAP,
                                 base_year_scenario = scen_BY2025)
scen_CO2CAP <- solve_scenario(scen_CO2CAP, verbose = FALSE)
# carbon tax
scen_CTAX <- interpolate_model(mod, "CARBONTAX", topia_elc$CT_CO2,
                               base_year_scenario = scen_BY2025)
scen_CTAX <- solve_scenario(scen_CTAX, verbose = FALSE)
# early fossil retirement
scen_ERET <- interpolate_model(mod, "EARLY_RET", topia_elc$EARLY_RET,
                               base_year_scenario = scen_BY2025)
scen_ERET <- solve_scenario(scen_ERET, verbose = FALSE)
# renewable-backed hydrogen
scen_GRN <- interpolate_model(mod, "GREEN_H2", topia_elc$GREEN_H2,
                              base_year_scenario = scen_BY2025)
scen_GRN <- solve_scenario(scen_GRN, verbose = FALSE)
```

`EARLY_RET` puts a declining national ceiling on installed coal and gas
capacity: the plants carry `optimizeRetirement = TRUE`, so the model
chooses which units close while the constraint sets the pace.

How much storage gets built is a result rather than an assumption – a
legacy gas fleet, unlimited LNG above the domestic cap, transmission and
the electrolyser all compete with shifting electricity in time.
Discharge capacity (`vStorageOutCap`, GW) rises with the tightness of
the policy:

| BASE | GREEN_H2 | CO2CAP | CARBONTAX | EARLY_RET |
|-----:|---------:|-------:|----------:|----------:|
| 23.8 |     25.4 |   34.4 |      44.8 |      55.2 |

`EARLY_RET` builds the most, taking the most firm capacity away. The
storage cycle closes within each kept day, so nothing here lasts longer
than a night.

[`compare_scenarios()`](https://energyRt.org/reference/compare_scenarios.md)
collects the runs: every objective with its difference against the
baseline, the value tables flagging which solved variables moved, and
the comparison charts. `report(cmp)` renders the whole comparative
document.

``` r

scl <- list(BASE = scen_BASE, CO2CAP = scen_CO2CAP,
            CARBONTAX = scen_CTAX, EARLY_RET = scen_ERET,
            GREEN_H2 = scen_GRN)
cmp <- compare_scenarios(scl)
cmp
autoplot(cmp, "emissions")
```

Total system cost by scenario, straight from the overview.

``` r

with(cmp$overview, setNames(round(objective), scenario))
```

A tax and a cap both cut emissions but through different mechanisms – a
price against a quantity – and reach a given abatement at different
cost. The same charts can be hand-rolled from `getData(scl, ...)` and
`getMix(scl, ...)`, which accept named scenario lists and add a
`scenario` column.

### Requiring green hydrogen, and what that does not buy

`GREEN_H2` makes the matching rule binding rather than descriptive: in
every region and timeslice the electrolyser’s draw may not exceed
renewable generation at that moment. It is the certification test, it is
costly – hydrogen output falls and system cost rises – and it does not
turn the attribution wholly green.

``` r

colour_share <- function(scen) {
  g <- getData(scen, "vTechOut", comm = "ELC", merge = TRUE,
               timeframe = "highest")
  u <- getData(scen, "vTechInp", comm = "ELC", merge = TRUE,
               timeframe = "highest")
  d <- u |>
    filter(stem(tech) == "H2ELC") |>
    group_by(region, year, timeslice) |>
    summarise(drawn = sum(value), .groups = "drop")
  g |>
    group_by(region, year, timeslice) |>
    mutate(share = value / sum(value)) |>
    ungroup() |>
    inner_join(d, by = c("region", "year", "timeslice")) |>
    mutate(colour = unname(colour_of[carrier_of[stem(tech)]]),
           GWh = share * drawn) |>
    group_by(colour) |>
    summarise(GWh = sum(GWh), .groups = "drop") |>
    mutate(pct = round(100 * GWh / sum(GWh), 1))
}

base_mix <- colour_share(scen_BASE)
green_mix <- colour_share(scen_GRN)
base_mix |>
  select(colour, BASE = pct) |>
  full_join(select(green_mix, colour, GREEN_H2 = pct), by = "colour") |>
  knitr::kable(caption = "Attributed colour, whole horizon (%)")
```

The constraint compares electrolysis against renewable output in the
same hour; the attribution divides the draw among everything generating
in it, the fossil plant serving the rest of the load included. One
solution therefore supports both statements – the hydrogen is fully
renewable-backed, and about a quarter of the mix it drew from was fossil
– and reconciling them would need integer variables or a physically
separate green commodity.

## Levelized cost of a process

[`levcost()`](https://energyRt.org/reference/levcost.md) on a solved
scenario returns a process’s ex-post levelized cost: the discounted sum
of its own costs – annualised investment `vTechEac`, fixed and variable
O&M, attributed fuel – over its output in that solution, exact at the
model’s time resolution.

``` r

lc <- levcost(scen_BASE, name = "ENUC")      # the existing nuclear fleet
lc$levcost_npv                               # NPV levelized cost, MUSD/GWh
autoplot(lc, type = "components")            # eac / fixom / varom / input, by year
```

`ENUC` runs on base-year capacity, so its capital is sunk: `eac` is ~0
and the cost is fixed O&M plus fuel, where a new plant would add its
`eac`. Across the scenarios it comes out at 0.023 MUSD/GWh in every one,
which is itself the finding – cheap firm capacity no lever displaces,
its costs and its output moving together.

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

report(scen_BASE, name = "ENUC", format = "html")

# run provenance, solution checks, charts and a role-driven cost breakdown;
# `run =` reports any recorded run, not only the active one
report(scen_BASE)
```

## Next steps

Extensions include technologies introduced via scenarios (CCS, CHP,
direct air capture), a finer calendar where storage and the hydrogen
chain have more to earn, and the other `topia$geoscales` layouts. The
workshop exercises give a step-by-step build.
