# TOPIA instances, cut from the shipped model

The dataset ships ONE model: twelve provinces, hourly, 57 objects. This
cuts smaller cases from it – one province, one zone, a sample across
zones – in a single call, resolving as it goes the things that are
tedious and error-prone to do by hand.

## Usage

``` r
build_topia(
  regions = NULL,
  preset = NULL,
  layout = "honeycomb",
  level = "province",
  calendar = "d365_h24",
  horizon = "BY2025_50_by10",
  techs = NULL,
  modules = NULL,
  clusters = TRUE,
  max_vintages = NULL,
  storage_duration = NULL,
  storage_inp2out = NULL,
  thermal_limits = TRUE,
  demand = NULL,
  weather = NULL,
  weatherYear = NULL,
  wyear = NULL,
  levers = TRUE,
  as = c("kit", "model", "repository"),
  boundary_prices = NULL,
  quiet = FALSE,
  verbose = isVerbose(),
  name = "TOPIA"
)
```

## Arguments

- regions:

  province codes, zone codes, the nation code, or a count for the first
  *n* in canonical order. `NULL` keeps all twelve.

- preset:

  one of `"full"`, `"island"` (`R01`, no wire and no domestic fuel) or
  `"zone"` (`Z3`, carrying the nuclear station and the reservoir). A
  preset expands to the arguments below and reports what it chose.

- layout:

  `"squares"`, `"honeycomb"` (the default, and the one the shipped model
  carries), `"island"` or `"continent"`.

- level:

  the geoframe the model's own regions are. Only `"province"` is built
  so far.

- calendar:

  a calendar name or object. It must be a **sample** of the model's own
  – its timeslices a subset of `d365_h24`'s – which every shipped sample
  of it is (`d365_h24_1dps`, `d365_h24_1dpm`, `d365_h24_3dpm`,
  `d365_h24_1wps`, `d365_h24_1wpm`). Anything else is refused, naming
  the slices that do not match.

- horizon:

  `"BY2025_50_by10"` (the default), `"BY2025_2050_by5"`, `"BY2025"`, or
  a `horizon` object.

- techs:

  which technologies to keep, or to drop with a leading `-`
  (`c("-EBIO", "-H2PEM")`). The reservoir hydropower plant `STG_HYD`, a
  storage that turns water into electricity, is selected here too. Two
  keywords are derived from the objects rather than listed: `"vre"` is a
  plant declaring a weather series, `"thermal"` one that burns its
  input. Keeps and drops cannot be mixed.

- modules:

  which of the article's nine sub-repositories to keep, or to drop with
  a leading `-`: `commodities`, `supply`, `weather`, `generators`,
  `storage`, `hydrogen`, `transmission`, `fuel_trade`, `demand`.
  `modules = "-hydrogen"` strips in one word the chain the article
  declares across three sections.

- clusters:

  `TRUE` (the default) keeps the measured grades as shipped. `FALSE`
  collapses every weather-driven cluster to one member per resource and
  region – the wind grades and the solar types – merging each column by
  its declared space rule, so the region keeps all its land and its
  series becomes the resource-weighted average of the grades it
  replaces. The fuel supply tiers are NOT touched: they are a cost curve
  rather than a resource class. A cluster count per family is not built
  yet.

- max_vintages:

  a ceiling on the number of vintages each vintaged process keeps: one
  whole number, or a list keyed by process with an optional `"all"`
  entry (`list(EWIN = 2, all = 1)`), the key shape
  [`aggregate_model_regions()`](https://energyRt.org/reference/aggregate_model_regions.md)'s
  `max_clusters` uses. `NULL`, the default, keeps every vintage as
  shipped. The ordered vintages are split into that many contiguous
  blocks and merged within each, by the declared space recast rule of
  every column – capacities add up, costs and efficiencies average by
  capacity – so a cap changes the model's numbers and not only its size.
  `1` leaves one un-vintaged member per process, which is where the
  saving is: the hourly variables are indexed on a cohort's operating
  span, so every live vintage carries its own activity per region, year
  and timeslice.

- storage_duration, storage_inp2out:

  the two ratios that decide a store's shape: energy per unit of
  discharge power, and charger size per unit of discharge power. `NULL`
  (the default) keeps what the model declares – the shipped stores pin
  `duration` and run symmetric. A number pins the ratio (`.fx`), two
  numbers give it a range for the model to choose within, and `"free"`
  unpins it. Each takes a list keyed by storage with an optional `"all"`
  entry. A single value and `"all"` leave the reservoir of `STG_HYD` as
  it is; name it to change it. `"free"` writes an open range.

- thermal_limits:

  `TRUE` (the default) keeps the hourly limits of the steam plants as
  shipped: nuclear at a fixed output, coal and the solid-fuel plant with
  ramp times and a minimum load, which coal has in the base year only.
  `FALSE` lifts them, so coal and the solid-fuel plant dispatch freely
  between zero and full output and nuclear between 70% and full output;
  the annual load-factor caps stay.

- weather, demand:

  the name of the shipped dataset (`"sample"`) or a `data.frame` shaped
  like the matching element of
  [`topia_profiles()`](https://energyRt.org/reference/topia_profiles.md)
  or
  [`topia_simulate()`](https://energyRt.org/reference/topia_simulate.md)
  – so the output of one is the input of the other. The frames are
  written into the shipped objects, which keeps each series' name, units
  and timeframe. A weather frame must cover every `(cluster, region)`
  pair the object's roster declares; a demand frame carrying `load` is a
  relative shape and is scaled to the annual energy the shipped object
  holds, one carrying `demand` is taken as given. The shape of a demand
  is the weather series it multiplies in (`WLOAD`), so a `load` frame is
  written there and the demand table keeps the level.

- weatherYear, wyear:

  the weather years of the model (`wyear` is the short name), of those
  [`topia_profiles()`](https://energyRt.org/reference/topia_profiles.md)
  holds. `NULL` (the default) is the shipped model, on 2025. One year
  puts that year's wind, sun, inflow and load shape in its place;
  several are written into the weather objects side by side and declared
  on the model (`as = "model"`), or returned as the kit's `wyear` for
  [`newModel()`](https://energyRt.org/reference/newModel.md).

- levers:

  `TRUE` for all five, `FALSE` for none, or names.

- as:

  `"kit"` (the named list the dataset itself uses, so the two are
  interchangeable), `"model"` (a ready
  [`newModel()`](https://energyRt.org/reference/newModel.md) with the
  geoscale set), or `"repository"`.

- boundary_prices:

  passed to
  [`subset_model_regions()`](https://energyRt.org/reference/subset_model_regions.md)
  to price the corridors a subset cuts.

- quiet:

  `TRUE` suppresses the report of what was built, whatever `verbose`
  says.

- verbose:

  logical; the report is a note like any other of the package, so
  `verbose = FALSE` and the `verbose` option silence it too.

- name:

  the name of the model returned with `as = "model"`. Every instance is
  `"TOPIA"` by default; give each its own name before saving more than
  one to a project, where a model is stored by name.

## Value

A kit (named list), a `model`, or a `repository`.

## Details

`build_topia()` authors nothing. Every object it returns was declared in
*TOPIA I: building the model*, which generates the shipped data files;
this selects from them. A technology TOPIA does not declare cannot be
asked for, and new processes are added to the article rather than here.

With every argument at its default the result is
`topia$modules$electricity` **unchanged**, which is what
`tests/testthat/test-topia-build.R` pins.

`regions` takes codes at any geoframe. A zone code expands to the
provinces beneath it, so a request never cuts a zone in half by accident
– which matters because `COA` and `GAS` balance at the zone, and a
subset that splits one is refused by
[`subset_model_regions()`](https://energyRt.org/reference/subset_model_regions.md)
rather than averaged.

Selecting processes pulls a **dependency closure** behind it: drop every
coal burner and `COA`, `SUP_COA`, `IMP_COA` and both coal corridors go
too, because nothing is left to use them. A storage and a corridor are
not counted as consumers or producers while deciding this – one
time-shifts and the other moves, so counting them lets a commodity keep
itself alive after its last real user is gone. The reservoir plant
`STG_HYD` is counted: it turns water into electricity. `CO2` is
reachable only as an emission declared on `COA` and `GAS`, and is kept
on that basis. A lever naming a process that is gone goes with it, since
it would otherwise reference what the model does not declare.

A cheaper `calendar` re-keys the series and the demand curve onto it,
and the **annual energy is held fixed**: a sample is a cheaper view of
the same year, not a smaller year, and two cases are only comparable if
the demand they must meet is the same. Only a sample of the model
calendar is accepted. The measured wind and solar grades exist on
`d365_h24` and its samples alone, so a calendar with timeslice names of
its own – `s4_h24`, a typical-day calendar no series is shipped for –
would leave every clustered technology with no weather row and running
unbounded.

The two levers that carry a spatial shape are narrowed with the model:
`GREEN_H2`, whose `for.each` names every province, and `CO2_CAP`, whose
cap is a per-province allowance times the province count and so is
rescaled by the count kept. The volumes of `FINANCE`'s money sources are
national and shrink by the same count. `CT_CO2` and `EARLY_RET` have no
province dimension.

`layout` chooses which of the four pictures the model is drawn on. The
corridor network is the SAME on all four – fourteen corridors frozen in
`data-raw/topia_links.R`, not derived from any one layout – so a layout
changes the map and nothing the model solves.

## See also

[topia](https://energyRt.org/reference/topia.md) for the dataset,
[`subset_model_regions()`](https://energyRt.org/reference/subset_model_regions.md)
and
[`aggregate_model_regions()`](https://energyRt.org/reference/aggregate_model_regions.md)
for the reduction verbs this sits beside.

## Examples

``` r
if (FALSE) { # \dontrun{
# the shipped model, unchanged
identical(build_topia(), topia$modules$electricity)

# one zone, ready to interpolate
mod <- build_topia("Z3", as = "model")

# the island, by name
kit <- build_topia(preset = "island")
} # }
```
