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
library(dplyr)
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

zone_names <- geoscale_labels(topia$geoscales$honeycomb) |>
  filter(geoframe == "zone") |>
  mutate(zone = region, zone_name = paste(region, label)) |>
  select(zone, zone_name)

map_layout <- function(layout) {
  gs <- topia$geoscales[[layout]]
  zone_of <- as.data.frame(geoscale_leaftable(gs)) |>
    select(province, zone) |>
    left_join(zone_names, by = "zone")
  gg_geoscale(gs, type = "map", data = zone_of, z = "zone_name",
              labels = TRUE, palette = NA) +
    scale_fill_brewer(palette = "Set2") +
    labs(title = layout, fill = NULL) +
    theme_void() +
    theme(plot.title = element_text(hjust = 0.5))
}

maps <- lapply(names(topia$geoscales), map_layout)
patchwork::wrap_plots(maps, ncol = 2, guides = "collect") &
  theme(legend.position = "bottom")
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

``` r

gs <- topia$geoscales$honeycomb

province_names <- geoscale_labels(gs) |>
  filter(geoframe == "province") |>
  transmute(province = region, name = label)

provinces <- as.data.frame(geoscale_leaftable(gs)) |>
  select(zone, province) |>
  left_join(zone_names, by = "zone") |>
  left_join(province_names, by = "province")

provinces |>
  group_by(zone = zone_name) |>
  summarise(provinces = paste(province, name, collapse = ", ")) |>
  knitr::kable(caption = "Zones and their provinces")
```

| zone          | provinces                                              |
|:--------------|:-------------------------------------------------------|
| Z1 Caldera    | R01 Geysia                                             |
| Z2 Capital    | R02 Metropia, R03 Solaria                              |
| Z3 Highlands  | R04 Nuclia, R05 Alpinia, R06 Coalia                    |
| Z4 Lowlands   | R07 Torrentia, R08 Lignia, R09 Silvania, R10 Industria |
| Z5 Coastlands | R11 Windia, R12 Maritia                                |

Zones and their provinces {.table}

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

``` r

best_cf <- topia$grades |>
  group_by(province = region, resource) |>
  summarise(cf = max(ann_cf), .groups = "drop") |>
  tidyr::pivot_wider(names_from = resource, values_from = cf) |>
  rename(solar_cf = WSOL, wind_cf = WWIN)

fleet_2025 <- function(tech) {
  getObject(repo, name = tech, drop = TRUE)@capacity |>
    filter(year == 2025, !is.na(stock)) |>
    group_by(province = region) |>
    summarise(gw = sum(stock), .groups = "drop") |>
    mutate(tech = tech)
}
fleet <- lapply(c("ECOA", "EGAS", "ENUC", "EHYD", "EWIN", "ESOL"), fleet_2025) |>
  bind_rows() |>
  tidyr::pivot_wider(names_from = tech, values_from = gw, values_fill = 0)

demand <- getObject(repo, name = "DEM_ELC", drop = TRUE)@demand |>
  filter(year == 2025) |>
  group_by(province = region) |>
  summarise(demand_twh = sum(demand) / 1000, .groups = "drop")

endowment <- provinces |>
  select(province, name) |>
  left_join(demand, by = "province") |>
  left_join(best_cf, by = "province") |>
  left_join(fleet, by = "province")

knitr::kable(endowment, digits = c(0, 0, 0, 2, 2, 1, 1, 1, 1, 1, 1),
  caption = "Demand in 2025 (TWh), the best capacity factor on offer, and the base-year fleet (GW)")
```

| province | name      | demand_twh | solar_cf | wind_cf | ECOA | EGAS | ENUC | EHYD | EWIN | ESOL |
|:---------|:----------|-----------:|---------:|--------:|-----:|-----:|-----:|-----:|-----:|-----:|
| R01      | Geysia    |         10 |     0.10 |    0.60 |    1 |  4.0 |    0 |    0 |  0.6 |    1 |
| R02      | Metropia  |         18 |     0.18 |    0.36 |    1 |  2.0 |    0 |    0 |  0.5 |    1 |
| R03      | Solaria   |         20 |     0.19 |    0.21 |    1 |  6.0 |    0 |    0 |  0.8 |    1 |
| R04      | Nuclia    |         32 |     0.14 |    0.21 |    1 |  1.0 |    4 |    0 |  0.8 |    1 |
| R05      | Alpinia   |         28 |     0.17 |    0.09 |    1 |  1.0 |    0 |   12 |  0.2 |    1 |
| R06      | Coalia    |         46 |     0.16 |    0.21 |    3 |  2.0 |    0 |    0 |  0.6 |    1 |
| R07      | Torrentia |         26 |     0.17 |    0.12 |    1 |  0.0 |    0 |    6 |  0.4 |    1 |
| R08      | Lignia    |         32 |     0.17 |    0.17 |    8 |  0.0 |    0 |    0 |  0.6 |    1 |
| R09      | Silvania  |         24 |     0.12 |    0.53 |    4 |  0.0 |    0 |    0 |  1.4 |    1 |
| R10      | Industria |         16 |     0.12 |    0.54 |    1 |  0.0 |    0 |    0 |  2.5 |    1 |
| R11      | Windia    |         48 |     0.12 |    0.59 |    1 |  1.5 |    0 |    0 |  2.5 |    1 |
| R12      | Maritia   |         22 |     0.12 |    0.56 |    1 |  1.0 |    0 |    0 |  1.9 |    1 |

Demand in 2025 (TWh), the best capacity factor on offer, and the
base-year fleet (GW) {.table}

``` r

shade <- function(z, title, colour) {
  gg_geoscale(gs, type = "map", data = endowment, z = z,
              labels = TRUE, palette = NA) +
    scale_fill_gradient(low = "grey96", high = colour) +
    labs(title = title, fill = NULL) +
    theme_void() +
    theme(plot.title = element_text(hjust = 0.5))
}
patchwork::wrap_plots(
  shade("wind_cf", "Wind: best capacity factor", "steelblue"),
  shade("solar_cf", "Solar: capacity factor, fixed tilt", "orange"),
  shade("EHYD", "Hydro fleet, GW", "turquoise4"),
  shade("demand_twh", "Demand in 2025, TWh", "firebrick"),
  ncol = 2
)
```

![Four honeycomb maps shaded by the best wind capacity factor, the solar
capacity factor, hydro capacity and annual
demand.](topia_files/figure-html/endowment-maps-1.png)

Wind, sun, hydro and demand by province.

Wind and solar sites come in grades. A province offers wind in up to
three grades (`HI`, `MD`, `LO`) and solar in two mountings (`FL` fixed,
`TH` tracking), each with its own hourly series and its own land. Land,
and not a capacity bound, is what limits how much can be built on a
grade.

``` r

topia$grades |>
  filter(region %in% c("R01", "R10", "R11")) |>
  select(region, resource, cluster, ann_cf, avail)
#>   region resource cluster    ann_cf avail
#> 1    R01     WSOL      FL 0.1047453    36
#> 2    R01     WWIN      HI 0.6041933    20
#> 3    R01     WWIN      MD 0.3714845    13
#> 4    R10     WSOL      FL 0.1232228   151
#> 5    R10     WWIN      HI 0.5436481    48
#> 6    R11     WSOL      FL 0.1161487   191
#> 7    R11     WWIN      HI 0.5858087    40
#> 8    R11     WWIN      MD 0.4376893    88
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

``` r

hourly <- function(x, value) {
  x |>
    mutate(day = as.integer(substr(timeslice, 2, 4)),
           hour = as.integer(substr(timeslice, 7, 8)),
           value = .data[[value]])
}

week <- bind_rows(
  topia$weather$d365_h24 |>
    filter(resource == "WWIN" | (resource == "WSOL" & cluster == "FL")) |>
    group_by(region, resource) |>
    filter(cluster == first(cluster)) |>
    ungroup() |>
    hourly("wval") |>
    transmute(region, series = recode(resource, WWIN = "wind", WSOL = "solar"),
              day, hour, value),
  topia$demand$d365_h24 |>
    hourly("load") |>
    transmute(region, series = "load (mean = 1)", day, hour, value)
) |>
  filter(region %in% c("R03", "R11"), day %in% 190:196)

ggplot(week, aes(x = day + hour / 24, y = value, colour = series)) +
  geom_line() +
  facet_grid(series ~ region, scales = "free_y") +
  labs(x = "day of the year", y = NULL) +
  theme_minimal() +
  theme(legend.position = "none")
```

![Hourly lines of wind, solar and load over seven days for R03 and
R11.](topia_files/figure-html/week-1.png)

One summer week of the measured series in two provinces.

``` r

topia$weather$d365_h24 |>
  filter(resource == "WWIN", region == "R11", cluster == "HI") |>
  hourly("wval") |>
  ggplot(aes(x = day, y = hour, fill = value)) +
  geom_raster() +
  scale_fill_viridis_c(option = "D") +
  labs(x = "day of the year", y = "hour", fill = "CF") +
  theme_minimal()
```

![A heatmap of hourly wind capacity factor, day of the year against hour
of the day.](topia_files/figure-html/heatmap-1.png)

The best wind grade at R11 over the year.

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
head(shape, 3)
#>   region timeslice step     value
#> 1    R01   FAL_h00   NA 0.5163595
#> 2    R01   FAL_h01   NA 0.5490086
#> 3    R01   FAL_h02   NA 0.5814477

shape |>
  mutate(slice = match(timeslice, unique(timeslice))) |>
  ggplot(aes(x = slice, y = value, colour = region)) +
  geom_line() +
  labs(x = "timeslice of s4_h24", y = NULL, colour = NULL) +
  theme_minimal()
```

![Three sine curves over the seasons and hours of the s4_h24 calendar,
shifted in phase.](topia_files/figure-html/generated-1.png)

A generated profile: a sine over the year in three provinces.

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
and solved on its own; 2030, 2040 and 2050 each stand for a decade.

``` r

names(topia$modules$horizons)
#> [1] "BY2025_50_by10" "BY2025"
autoplot(topia$modules$horizons$BY2025_50_by10)
```

![](topia_files/figure-html/horizon-1.png)

## Build, sample, aggregate

[`build_topia()`](https://energyRt.org/reference/build_topia.md) cuts an
instance out of the shipped model. It authors nothing: called with no
arguments it returns the model as shipped, and every argument asks for
less of it.

``` r

# the nation on the sampled calendar
TOPIA <- build_topia(calendar = "d365_h24_1dps", as = "model")
get_region(TOPIA)
#>  [1] "R01" "R02" "R03" "R04" "R05" "R06" "R07" "R08" "R09" "R10" "R11" "R12"

# one zone
TOPIA_Z4 <- build_topia(regions = "Z4", calendar = "d365_h24_1dps", as = "model")
get_region(TOPIA_Z4)
#> [1] "R07" "R08" "R09" "R10"

# the smallest case: one province, two technologies
TOPIA_TINY <- build_topia(preset = "tiny", as = "model")
get_region(TOPIA_TINY)
#> [1] "R01"
```

| to do this | call | notes |
|----|----|----|
| build an instance | [`build_topia()`](https://energyRt.org/reference/build_topia.md) | `regions`, `preset` (`full`, `island`, `zone`, `tiny`), `calendar`, `techs`, `clusters`, `max_vintages`; `as = "kit"`, `"model"` or `"repository"` |
| read the profiles | [`topia_profiles()`](https://energyRt.org/reference/topia_profiles.md) | the measured weather and demand for a region set and calendar |
| generate profiles | [`topia_simulate()`](https://energyRt.org/reference/topia_simulate.md), [`topia_profile()`](https://energyRt.org/reference/topia_profile.md) | closed-form series; feed them to `build_topia(weather = , demand = )` |
| cut regions from a model | [`subset_model_regions()`](https://energyRt.org/reference/subset_model_regions.md) | a whole zone is a legal cut, the fuels balancing at the zone |
| merge regions | [`aggregate_model_regions()`](https://energyRt.org/reference/aggregate_model_regions.md) | provinces to zones or to the nation, along the geoscale |
| draw samples of a calendar | [`calendar_samples()`](https://energyRt.org/reference/calendar_samples.md), [`sample_calendar()`](https://energyRt.org/reference/sample_calendar.md) | days or seasons, sequential or random |
| coarsen a calendar | [`recast_model_calendar()`](https://energyRt.org/reference/recast_model_calendar.md) | hours to months or to the year, by each parameter’s own rule |
| solve piece by piece | [`solve_by_sample()`](https://energyRt.org/reference/solve_by_sample.md), [`solve_by_region()`](https://energyRt.org/reference/solve_by_region.md) | one scenario per sample or per region |

A cut in space, from a model already built:

``` r

TOPIA_Z2 <- subset_model_regions(TOPIA, region = "Z2")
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
sample_summary(BY_SAMPLE, "vTechCap", by = "tech")
```

## Reports

[`report()`](https://energyRt.org/reference/report.md) turns an object
or a model into a document: HTML by default, PDF, Word or LaTeX on
request. An object report carries the object’s diagram and parameters; a
model report carries the configuration, the inventory and the investment
windows, then every process.

``` r

create_project(file.path(tempdir(), "topia-reports"))

ECOA <- getObject(repo, name = "ECOA", drop = TRUE)
f_object <- report(ECOA, format = "html", open = FALSE)
f_model <- report(TOPIA_Z4, format = "html", open = FALSE)

first_page <- function(file) {
  png <- tempfile(fileext = ".png")
  webshot2::webshot(file, png, vwidth = 820, vheight = 1060,
                    cliprect = "viewport", zoom = 2, quiet = TRUE)
  grid::rasterGrob(magick::image_read(png))
}
patchwork::wrap_plots(first_page(f_object), first_page(f_model), ncol = 2)
```

![Two report pages side by side: the datasheet of ECOA and the report of
the model of zone Z4.](topia_files/figure-html/reports-1.png)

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
