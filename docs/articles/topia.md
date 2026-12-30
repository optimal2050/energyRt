# TOPIA: An example model

**Key functions**

- The data: `topia`,
  [`topia_profiles()`](https://energyRt.org/reference/topia_profiles.md),
  [`topia_simulate()`](https://energyRt.org/reference/topia_simulate.md),
  [`topia_profile()`](https://energyRt.org/reference/topia_profile.md).
- The model:
  [`build_topia()`](https://energyRt.org/reference/build_topia.md),
  [`subset_model_regions()`](https://energyRt.org/reference/subset_model_regions.md),
  [`aggregate_model_regions()`](https://energyRt.org/reference/aggregate_model_regions.md).
- Time:
  [`calendar_samples()`](https://energyRt.org/reference/calendar_samples.md),
  [`sample_calendar()`](https://energyRt.org/reference/sample_calendar.md),
  [`recast_model_calendar()`](https://energyRt.org/reference/recast_model_calendar.md).
- Documents: [`report()`](https://energyRt.org/reference/report.md),
  [`report_templates()`](https://energyRt.org/reference/report_templates.md).

TOPIA (/ˈtoʊpiə/; Latin *topia*, from Greek *tópos*, “place”) is the
teaching model shipped with energyRt: an imaginary country of twelve
provinces with an hourly electricity system, a hydrogen export option
and a planning horizon from 2025 to 2050. It is a place, and not a
perfect one: every province has a different endowment, and the model is
about what follows from the differences.

This page describes the model: its geography, its data and where the
data comes from, its calendars, and the functions that build, reduce and
document it. [TOPIA I](https://energyRt.org/articles/topia-build.md)
writes the model object by object, and [TOPIA
II](https://energyRt.org/articles/topia-use.md) solves it under several
scenarios.

``` r

library(energyRt)
library(geoscales)
library(ggplot2)
library(patchwork)
```

Everything is in one dataset. `topia` holds the maps, the measured
profiles and the assembled model.

``` r

names(topia)
#> [1] "geoscales" "links"     "weather"   "demand"    "stock"     "grades"   
#> [7] "modules"
names(topia$modules)
#> [1] "info"        "calendars"   "horizons"    "electricity" "unit"
```

## The country: four maps

Topia has one hierarchy, a nation of five zones and twelve provinces,
and four maps of it. The model reads the codes `R01`–`R12` and never the
shapes, so the same model can be drawn as squares, as a honeycomb, as an
island or as a continent.

``` r

squares <- gg_geoscale(topia$geoscales$squares, type = "map",
  data = geoscale_leaftable(topia$geoscales$squares), z = "zone",
  labels = TRUE, palette = NA) +
  labs(title = "squares", fill = NULL)

honeycomb <- gg_geoscale(topia$geoscales$honeycomb, type = "map",
  data = geoscale_leaftable(topia$geoscales$honeycomb), z = "zone",
  labels = TRUE, palette = NA) +
  labs(title = "honeycomb", fill = NULL)

island <- gg_geoscale(topia$geoscales$island, type = "map",
  data = geoscale_leaftable(topia$geoscales$island), z = "zone",
  labels = TRUE, palette = NA) +
  labs(title = "island", fill = NULL)

continent <- gg_geoscale(topia$geoscales$continent, type = "map",
  data = geoscale_leaftable(topia$geoscales$continent), z = "zone",
  labels = TRUE, palette = NA) +
  labs(title = "continent", fill = NULL)

(squares + honeycomb) / (island + continent) +
  plot_layout(guides = "collect") &
  scale_fill_brewer(palette = "Set2") &
  theme_void()
```

![Four maps of the same twelve provinces: squares, honeycomb, island and
continent, each coloured by the five
zones.](topia_files/figure-html/four-maps-1.png)

The four map layouts of TOPIA, coloured by zone.

`honeycomb` is the layout the shipped model carries. The layouts differ
only in geometry. `R01` Geysia is detached on `squares` and `island`,
and it has no transmission line on any of them.

The provinces nest into zones of uneven size, and the zones into the
nation. The fossil fuels balance at the zone, so the size of a zone
decides how large a pool a province draws on.

``` r

gg_geoscale(topia$geoscales$island,
  type = "stack", view = "pyramid", direction = "up",
  outline = "zone", outline_colour = "black",
  frame = TRUE, frame_fill = alpha("grey60", 0.10)
)
```

![Three stacked map planes of the island layout: the nation on top, five
zones in the middle, twelve provinces at the
bottom.](topia_files/figure-html/stack-1.png)

Nation, zones and provinces on the island layout.

## Zones and provinces

The geoscale holds the hierarchy as a table, one row per province, and
the names of the zones and provinces as labels.

``` r

gs <- topia$geoscales$honeycomb
geoscale_leaftable(gs)
#>    nation zone province     area
#> 1   TOPIA   Z1      R01 5.657862
#> 2   TOPIA   Z2      R02 5.657862
#> 3   TOPIA   Z2      R03 5.657862
#> 4   TOPIA   Z3      R04 5.657862
#> 5   TOPIA   Z3      R05 5.657862
#> 6   TOPIA   Z3      R06 5.657862
#> 7   TOPIA   Z4      R07 5.657862
#> 8   TOPIA   Z4      R08 5.657862
#> 9   TOPIA   Z4      R09 5.657862
#> 10  TOPIA   Z4      R10 5.657862
#> 11  TOPIA   Z5      R11 5.657862
#> 12  TOPIA   Z5      R12 5.657862
geoscale_labels(gs)
#>    geoframe region variant      label
#> 1  province    R01    name     Geysia
#> 2  province    R02    name   Metropia
#> 3  province    R03    name    Solaria
#> 4  province    R04    name     Nuclia
#> 5  province    R05    name    Alpinia
#> 6  province    R06    name     Coalia
#> 7  province    R07    name  Torrentia
#> 8  province    R08    name     Lignia
#> 9  province    R09    name   Silvania
#> 10 province    R10    name  Industria
#> 11 province    R11    name     Windia
#> 12 province    R12    name    Maritia
#> 13     zone     Z1    name    Caldera
#> 14     zone     Z2    name    Capital
#> 15     zone     Z3    name  Highlands
#> 16     zone     Z4    name   Lowlands
#> 17     zone     Z5    name Coastlands
```

| zone | character |
|----|----|
| `Z1` Caldera | a remote island: no line to the mainland, no fuel of its own, the best wind in the country |
| `Z2` Capital | the best sun in the country and the only domestic gas |
| `Z3` Highlands | the firm interior: the nuclear station, the reservoirs, the largest load of any zone |
| `Z4` Lowlands | run-of-river hydro, the lignite basin and the only domestic coal, forestry |
| `Z5` Coastlands | the wind coast, with the largest load in the country at `R11` |

Fourteen transmission corridors join the mainland provinces. They are
listed in `topia$links` and declared in the model as `TBD_ELC_*` trade
objects.

``` r

repo <- topia$modules$electricity$repo
gg_trade_map(repo, map = gs, comm = "ELC") +
  labs(title = NULL)
```

![The honeycomb map with lines joining neighbouring provinces; R01 has
no line.](topia_files/figure-html/network-1.png)

The fourteen electricity corridors.

``` r

sum(topia$links) / 2
#> [1] 14
names(which(rowSums(topia$links) == 0))
#> [1] "R01"
```

## Endowments

What a province holds is stated in three places: the resource grades in
`topia$grades`, the base-year fleet in the technologies of the model,
and the annual demand in `DEM_ELC`.

Demand is the plainest difference between the provinces. `R11` Windia
carries the largest load and `R01` Geysia the smallest.

``` r

DEM_ELC <- getObject(repo, name = "DEM_ELC", drop = TRUE)
autoplot(DEM_ELC, style = "map", map = gs, year = 2025)
```

![The honeycomb map shaded by annual electricity demand in
2025.](topia_files/figure-html/demand-map-1.png)

Electricity demand in 2025 by province.

The base-year fleet is listed by technology in `topia$stock`, and each
technology holds its own fleet by province. Coal sits in the lignite
basin and at the load centres.

``` r

topia$stock
#>   tech gw
#> 1 ECOA  6
#> 2 EGAS  3
#> 3 ENUC  2
#> 4 EHYD  5
#> 5 ESOL  1
#> 6 EWIN  1

ECOA <- getObject(repo, name = "ECOA", drop = TRUE)
subset(ECOA@capacity, year == 2025, select = c(region, year, stock))
#>    region year stock
#> 1     R01 2025     1
#> 2     R02 2025     1
#> 3     R03 2025     1
#> 4     R04 2025     1
#> 5     R05 2025     1
#> 6     R06 2025     3
#> 7     R07 2025     1
#> 8     R08 2025     8
#> 9     R09 2025     4
#> 10    R10 2025     1
#> 11    R11 2025     1
#> 12    R12 2025     1
```

A model shows when each process exists and when it can be built. Grey is
the stock the model starts with, solid blue the years in which new
capacity can be built, and the pale band the years its last vintage
still operates.

``` r

TOPIA <- build_topia(calendar = "d365_h24_1dps", as = "model")
#> build_topia: selection
#>   regions    12 of 12
#>   calendar   d365_h24_1dps, 96 of 8760 timeslices, annual energy held fixed
#>   objects    57: trade 17, commodity 11, technology 9, supply 8, weather 4, import 3, storage 3, demand 1, export 1
autoplot(TOPIA)
```

![A horizontal bar per process over the years 2010 to 2100, showing
existing stock, the investment window and the operating
life.](topia_files/figure-html/windows-1.png)

Stock, investment windows and operating life of every process.

Wind and solar sites come in grades. A province offers wind in up to
three grades (`01` exposed coast and ridge, `02` open country, `03`
inland terrain) and solar in two mountings (`01` fixed tilt, `02`
tracking), each with its own hourly series and its own land. Land, and
not a capacity bound, is what limits how much can be built on a grade.

``` r

subset(topia$grades, region %in% c("R01", "R10", "R11"))
#>    resource region cluster    ann_cf avail cells
#> 18     WSOL    R01      01 0.1247703    54    12
#> 1      WWIN    R01      01 0.6271208    29    12
#> 14     WWIN    R01      02 0.3867426    18    12
#> 27     WSOL    R10      01 0.1356600   209    12
#> 3      WWIN    R10      01 0.5654671    61    12
#> 28     WSOL    R11      01 0.1306185   273    12
#> 4      WWIN    R11      01 0.5979233    67    12
#> 16     WWIN    R11      02 0.4332940   118    12
```

`ann_cf` is the capacity factor of the grade’s series over the year, and
`avail` counts the weather cells behind it, from which the model derives
the land in square kilometres.

The fuels are held by zones. Coal is mined in `Z4` only and gas in `Z2`
only, each on a three-step cost curve; every zone can import both.
Biomass and waste are provincial. Hydro inflow reaches the fleets at
`R05` and `R07`.

## Where the data comes from

TOPIA mixes measured series with designed numbers, and the two are kept
apart.

**Sampled from measurements.** The hourly profiles are real: wind and
solar capacity factors from a weather reanalysis, river inflow from a
discharge reanalysis, and load shapes from published system load, all
for the same year. Twelve sites were chosen, one per province. A wind or
solar series is the mean of the best twelve cells of the territory
around its site, and each grade is a band of capacity factor within that
territory. The shipped tables carry province codes and timeslice labels
and nothing else: no coordinates, no country and no year.

**Designed.** The maps, the corridors, the fleets, the annual demand
levels, the fuel curves and all costs are set by hand to make the
provinces differ in instructive ways. Demand keeps its measured hourly
shape and takes its annual level from the design.

The weather objects of the model carry those series. On the sampled
calendar a solar profile is four days, one per season, for each
mounting.

``` r

WSOL <- getObject(repo, name = "WSOL", drop = TRUE)
autoplot(WSOL, style = "line", region = "R03",
         calendar = topia$modules$calendars$d365_h24_1dps)
```

![Hourly solar capacity factor curves over the day for four sampled days
and two mountings.](topia_files/figure-html/solar-1.png)

Solar capacity factor at R03 on the four sampled days.

On the hourly calendar the same call shows the whole year. Wind at `R11`
has no daily shape to speak of and long calm and windy spells.

``` r

WWIN <- getObject(repo, name = "WWIN", drop = TRUE)
autoplot(WWIN, style = "heatmap", region = "R11",
         calendar = topia$modules$calendars$d365_h24)
```

![A heatmap of hourly wind capacity factor, day of the year against hour
of the day.](topia_files/figure-html/wind-1.png)

Wind capacity factor at R11 over the year.

**Generated.** Two functions produce synthetic profiles when the
measured ones are not wanted.
[`topia_simulate()`](https://energyRt.org/reference/topia_simulate.md)
writes closed-form weather and demand calibrated to the measured levels,
for any set of regions;
[`topia_profile()`](https://energyRt.org/reference/topia_profile.md)
draws one geometric shape on any calendar.

``` r

shape <- topia_profile(shape = "sine", calendar = "s4_h24",
                       regions = c("R01", "R02", "R03"), vary = "phase")
head(shape)
#>   region timeslice step     value
#> 1    R01   FAL_h00   NA 0.5163595
#> 2    R01   FAL_h01   NA 0.5490086
#> 3    R01   FAL_h02   NA 0.5814477
#> 4    R01   FAL_h03   NA 0.6135381
#> 5    R01   FAL_h04   NA 0.6451423
#> 6    R01   FAL_h05   NA 0.6761250
```

## Calendars and horizon

The model is written on the full hourly year, `d365_h24`: 8,760
timeslices. Its sample `d365_h24_1dps` keeps one real day per season,
every hour of it, and weights the days to stand for the year: 96
timeslices.

``` r

names(topia$modules$calendars)
#> [1] "d365_h24_1dps" "d365_h24"
autoplot(topia$modules$calendars$d365_h24_1dps)
```

![](topia_files/figure-html/calendars-1.png)

[`build_topia()`](https://energyRt.org/reference/build_topia.md) accepts
`d365_h24` and its samples. A sample keeps measured hours, so every
weather series stays a real series; an averaged calendar such as
`s4_h24` has no measured hour to read and is refused. The calendars
shipped with the package are listed in `calendars`, and [Model
dimensions](https://energyRt.org/articles/resolution.md) describes how
they are made.

The horizon has four milestones. 2025 is the base year, one year wide
and solved on its own; 2030, 2040 and 2050 each stand for a decade. A
finer one ships beside it, `BY2025_2050_by5`.

``` r

names(topia$modules$horizons)
#> [1] "BY2025_50_by10"  "BY2025_2050_by5" "BY2025"
autoplot(topia$modules$horizons$BY2025_50_by10)
```

![](topia_files/figure-html/horizon-1.png)

## Build, sample, aggregate

[`build_topia()`](https://energyRt.org/reference/build_topia.md) cuts an
instance out of the shipped model. It authors nothing: called with no
arguments it returns the model as shipped, and every argument asks for
less of it.

``` r

# the nation on the sampled calendar, built above
get_region(TOPIA)
#>  [1] "R01" "R02" "R03" "R04" "R05" "R06" "R07" "R08" "R09" "R10" "R11" "R12"
```

``` r

# one zone
TOPIA_Z4 <- build_topia(regions = "Z4", calendar = "d365_h24_1dps",
                        as = "model", name = "TOPIA_Z4")
#> build_topia: selection
#>   regions    4 of 12 (R07, R08, R09, R10)
#>   calendar   d365_h24_1dps, 96 of 8760 timeslices, annual energy held fixed
#>   objects    37: commodity 10, technology 7, supply 6, weather 4, import 3, trade 3, storage 2, demand 1, export 1
#>   dropped    20 objects and 27 trade routes outside the regions (1 left with nothing to do)
get_region(TOPIA_Z4)
#> [1] "R07" "R08" "R09" "R10"
```

``` r

# the smallest case: one province, two technologies
TOPIA_TINY <- build_topia(preset = "tiny", as = "model", name = "TOPIA_TINY")
#> build_topia: preset "tiny"
#>   regions    1 of 12 (R01)
#>   calendar   d365_h24_1dps, 96 of 8760 timeslices, annual energy held fixed
#>   techs      EGAS, ESOL
#>   objects    13: commodity 4, import 2, technology 2, weather 2, demand 1, storage 1, supply 1
#>   dropped    28 by selection: COA, BIO, WST, NUC, LANDW, HYD, H2, SUP_COA, ...
#>              16 objects and 29 trade routes outside the regions
#>              levers EARLY_RET, GREEN_H2 (name a process that is gone)
get_region(TOPIA_TINY)
#> [1] "R01"
```

| to do this | call | notes |
|----|----|----|
| build an instance | [`build_topia()`](https://energyRt.org/reference/build_topia.md) | `regions`, `preset` (`full`, `island`, `zone`, `tiny`), `calendar`, `techs`, `clusters`, `max_vintages`, `thermal_limits`, `wyear`; `as = "kit"`, `"model"` or `"repository"` |
| read the profiles | [`topia_profiles()`](https://energyRt.org/reference/topia_profiles.md) | the measured weather and load shapes for a region set and calendar, in one or several of the weather years 2019, 2022 and 2025 |
| generate profiles | [`topia_simulate()`](https://energyRt.org/reference/topia_simulate.md), [`topia_profile()`](https://energyRt.org/reference/topia_profile.md) | closed-form series; feed them to `build_topia(weather = , demand = )` |
| cut regions from a model | [`subset_model_regions()`](https://energyRt.org/reference/subset_model_regions.md) | a whole zone is a legal cut, the fuels balancing at the zone |
| merge regions | [`aggregate_model_regions()`](https://energyRt.org/reference/aggregate_model_regions.md) | provinces to zones or to the nation, along the geoscale |
| draw samples of a calendar | [`calendar_samples()`](https://energyRt.org/reference/calendar_samples.md), [`sample_calendar()`](https://energyRt.org/reference/sample_calendar.md) | days or seasons, sequential or random |
| coarsen a calendar | [`recast_model_calendar()`](https://energyRt.org/reference/recast_model_calendar.md) | hours to months or to the year, by each parameter’s own rule |
| solve piece by piece | [`solve_by_sample()`](https://energyRt.org/reference/solve_by_sample.md), [`solve_by_region()`](https://energyRt.org/reference/solve_by_region.md) | one scenario per sample or per region |

A cut in space, from a model already built:

``` r

TOPIA_Z2 <- subset_model_regions(TOPIA, region = "Z2", name = "TOPIA_Z2")
#> spatial sample: dropping trade route TBD_ELC_R02_R05: R02 -> R05 (no boundary price; no stub)
#> spatial sample: dropping trade route TBD_ELC_R02_R05: R05 -> R02 (no boundary price; no stub)
#> spatial sample: dropping trade route TBD_ELC_R04_R05: R04 -> R05 (no boundary price; no stub)
#> spatial sample: dropping trade route TBD_ELC_R04_R05: R05 -> R04 (no boundary price; no stub)
#> spatial sample: dropping trade route TBD_ELC_R04_R06: R04 -> R06 (no boundary price; no stub)
#> spatial sample: dropping trade route TBD_ELC_R04_R06: R06 -> R04 (no boundary price; no stub)
#> spatial sample: dropping trade route TBD_ELC_R05_R06: R05 -> R06 (no boundary price; no stub)
#> spatial sample: dropping trade route TBD_ELC_R05_R06: R06 -> R05 (no boundary price; no stub)
#> spatial sample: dropping trade route TBD_ELC_R02_R07: R02 -> R07 (no boundary price; no stub)
#> spatial sample: dropping trade route TBD_ELC_R02_R07: R07 -> R02 (no boundary price; no stub)
#> spatial sample: dropping trade route TBD_ELC_R03_R07: R03 -> R07 (no boundary price; no stub)
#> spatial sample: dropping trade route TBD_ELC_R03_R07: R07 -> R03 (no boundary price; no stub)
#> spatial sample: dropping trade route TBD_ELC_R05_R07: R05 -> R07 (no boundary price; no stub)
#> spatial sample: dropping trade route TBD_ELC_R05_R07: R07 -> R05 (no boundary price; no stub)
#> spatial sample: dropping trade route TBD_ELC_R07_R08: R07 -> R08 (no boundary price; no stub)
#> spatial sample: dropping trade route TBD_ELC_R07_R08: R08 -> R07 (no boundary price; no stub)
#> spatial sample: dropping trade route TBD_ELC_R08_R09: R08 -> R09 (no boundary price; no stub)
#> spatial sample: dropping trade route TBD_ELC_R08_R09: R09 -> R08 (no boundary price; no stub)
#> spatial sample: dropping trade route TBD_ELC_R06_R10: R06 -> R10 (no boundary price; no stub)
#> spatial sample: dropping trade route TBD_ELC_R06_R10: R10 -> R06 (no boundary price; no stub)
#> spatial sample: dropping trade route TBD_ELC_R09_R10: R09 -> R10 (no boundary price; no stub)
#> spatial sample: dropping trade route TBD_ELC_R09_R10: R10 -> R09 (no boundary price; no stub)
#> spatial sample: dropping trade route TBD_ELC_R10_R11: R10 -> R11 (no boundary price; no stub)
#> spatial sample: dropping trade route TBD_ELC_R10_R11: R11 -> R10 (no boundary price; no stub)
#> spatial sample: dropping trade route TBD_ELC_R11_R12: R11 -> R12 (no boundary price; no stub)
#> spatial sample: dropping trade route TBD_ELC_R11_R12: R12 -> R11 (no boundary price; no stub)
#> spatial sample: dropping trade route TBD_COA_Z4_Z3: Z4 -> Z3 (no boundary price; no stub)
#> spatial sample: dropping trade route TBD_COA_Z4_Z3: Z3 -> Z4 (no boundary price; no stub)
#> spatial sample: dropping trade route TBD_COA_Z4_Z5: Z4 -> Z5 (no boundary price; no stub)
#> spatial sample: dropping trade route TBD_COA_Z4_Z5: Z5 -> Z4 (no boundary price; no stub)
#> spatial sample: dropping trade route TBD_GAS_Z2_Z3: Z2 -> Z3 (no boundary price; no stub)
#> spatial sample: kept 2 region(s) (whole: Z2); dropped 28 object(s) and 31 trade route(s) outside the sample (4 left with nothing to do)
get_region(TOPIA_Z2)
#> [1] "R02" "R03"
```

A sample in time. Two random draws of two days each from the four
sampled days:

``` r

DAY_SAMPLES <- calendar_samples(
  calendar = topia$modules$calendars$d365_h24_1dps,
  level = "YDAY",
  sample_size = 2,
  n = 2,
  method = "random",
  seed = 2050
)
DAY_SAMPLES
#> calendar_samples: 2 sample(s), method = random
#>   slices per sample: 48-48 | distinct slices used: 96
```

The solving counterparts are shown and not run here; [Scaling and
alternative solves](https://energyRt.org/articles/model-size.md) covers
them.

``` r

open_project(tempdir())
BY_SAMPLE <- solve_by_sample(TOPIA_Z4, name = "BY_SAMPLE",
                             samples = DAY_SAMPLES,
                             solver = solver_options$mm_highs)
sample_summary(BY_SAMPLE, "vTechCap", by = "process")
```

## Reports

[`report()`](https://energyRt.org/reference/report.md) turns an object
or a model into a document: HTML by default, PDF, Word or LaTeX on
request. An object report carries the object’s diagram and parameters; a
model report carries the configuration, the inventory and the investment
windows, then every process.

``` r

create_project(file.path(tempdir(), "topia-reports"))
#> energyRt project created: <tempdir>/topia-reports
#> energyRt project: topia-reports (0 registered scenarios, ondisk = auto)

report(ECOA, format = "html", open = FALSE)
#> Report written to reports/report_ECOA.html
report(TOPIA_Z4, format = "html", open = FALSE)
#> Report written to reports/report_TOPIA_Z4.html
list_reports()
#> # A tibble: 2 × 10
#>   owner_type owner report    object class template formats size_mb created file 
#>   <chr>      <chr> <chr>     <chr>  <chr> <chr>    <chr>     <dbl> <chr>   <chr>
#> 1 project    NA    report_E… ECOA   tech… generic  html      0.612 2026-1… C:/U…
#> 2 project    NA    report_T… TOPIA… model model    html      0.951 2026-1… C:/U…
```

![Two report pages side by side: the datasheet of ECOA and the report of
the model of zone Z4.](topia_files/figure-html/report-pages-1.png)

First pages of the report of the coal plant and of the model of one
zone.

Every class of the model has a datasheet of its own, and a container
finds an object by name:

``` r

report(getObject(repo, name = "SUP_COA", drop = TRUE))    # a supply
report(topia$modules$calendars$d365_h24_1dps)             # a calendar
report(TOPIA_Z4, name = "EWIN")                           # a process of a model
report(TOPIA_Z4, template = "full")                       # the long model report
report_templates("model")
```

A solved scenario and a comparison of scenarios have reports too; see
[Results and reporting](https://energyRt.org/articles/reports.md).

## Next

- [TOPIA I: building the
  model](https://energyRt.org/articles/topia-build.md) writes every
  object of the model.
- [TOPIA II: running
  scenarios](https://energyRt.org/articles/topia-use.md) solves the base
  year and the horizon and adds policies.
- The [TOPIA cheat
  sheet](https://energyRt.org/articles/cheatsheet-topia.md) has the
  model on two pages.
