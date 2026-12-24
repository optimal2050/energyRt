# Plot mixes from a solved scenario

[`autoplot()`](https://ggplot2.tidyverse.org/reference/autoplot.html) on
a solved `scenario` draws the mixes extracted by
[`getMix()`](https://energyRt.org/reference/getMix.md): annual stacked
bars by milestone year, or – when `timeslice` selects a sample (e.g. one
representative day) – an hourly dispatch profile. Storage charging and
exports plot below zero; demand is overlaid as a line.

## Usage

``` r
# S3 method for class 'scenario'
autoplot(
  object,
  type = c("generation", "capacity", "new_capacity", "fuel", "storage"),
  comm = "ELC",
  region = NULL,
  year = NULL,
  timeslice = NULL,
  drop_small = 0,
  by = NULL,
  fill = NULL,
  facet = NULL,
  top_n = 12,
  palette = NULL,
  order = NULL,
  scales = "auto",
  page = 1,
  style = c("col", "area"),
  wyear = NULL,
  ...
)
```

## Arguments

- object:

  a solved `scenario` object.

- type:

  `"generation"` (default), `"capacity"`, `"new_capacity"`, `"fuel"`, or
  `"storage"` (the storage-in/out flows only).

- comm, region, year, timeslice, drop_small:

  passed to [`getMix()`](https://energyRt.org/reference/getMix.md). For
  a dispatch profile (`timeslice` given) with `year = NULL`, the last
  milestone year is used.

- by:

  character vector passed to
  [`getMix()`](https://energyRt.org/reference/getMix.md), any of
  `"vintage"` and `"cluster"`, to keep those technology-variant
  dimensions as grouping columns. Implied automatically by
  `fill`/`facet`.

- fill:

  name of the column to colour the bars by (default `"process"`);
  `"vintage"` or `"cluster"` shows the composition of a variant group,
  `"comm"` the fuels of `type = "fuel"`.

- facet:

  name of the column to facet by. Defaults to `"region"` when the
  scenario has more than one region; `"none"` draws the total of the
  regions in one panel.

- top_n:

  integer, passed to
  [`getMix()`](https://energyRt.org/reference/getMix.md): keep the
  `top_n` largest processes and lump the rest into `"Other"`
  (mass-preserving). Default `12` keeps legends readable on large
  models; `NULL`/`Inf` shows every process. Legends with more than 8
  keys move to a compact bottom multi-column layout automatically.

- palette:

  the name of an energypal palette, to colour each process by the
  carrier it runs on: the commodity it consumes or supplies, else a
  carrier named in its description, else its own name. Processes of one
  carrier are drawn in shades of its colour, processes the palette has
  no carrier for in grey. `NULL` (default) is `"carriers"` where
  energypal is installed and the ggplot2 hues where it is not; `FALSE`
  always gives the ggplot2 hues. Used when the bars are coloured by
  process or by commodity.

- order:

  the order of the processes in the stack and the legend, by the carrier
  each runs on: the name of an ordering of the energypal palette (see
  [`energypal::energypal_orders()`](https://optimal2050.github.io/energypal/reference/energypal_orders.html)),
  its first carrier at the bottom of the stack. `NULL` (default) is
  `"firmness"` (must-run, then dispatchable, then variable), and
  `"carbon_intensity"` for `type = "fuel"`; `"alpha"` orders by process
  name. The carriers are read from `palette`, or from `"carriers"`
  without one. Processes by name where energypal is not installed or
  does not declare the ordering.

- scales:

  the y scales of a faceted figure: `"fixed"` (one scale), `"free_y"`
  (one per panel), or `"auto"` (default): one scale unless the tallest
  panel is more than three times the shortest, which the caption then
  notes.

- page:

  which page of panels to draw. A figure holds twelve panels; with more,
  the caption says which ones are shown and how many pages there are.

- style:

  how the hourly dispatch profile is drawn: `"col"` (default), one
  stacked column per hour, or `"area"`, stacked areas joined from hour
  to hour. The annual charts are columns.

- wyear:

  passed to [`getMix()`](https://energyRt.org/reference/getMix.md): the
  weather year to draw. By default the annual bars are the weighted mean
  over the weather years and a dispatch profile is the first weather
  year's, named in the caption.

- ...:

  ignored.

## Value

A `ggplot` object.

## Examples

``` r
if (FALSE) { # \dontrun{
autoplot(scen)                                    # annual generation mix
autoplot(scen, "generation", timeslice = "^SUM_")     # summer-day dispatch
autoplot(scen, "capacity")
autoplot(scen, "capacity", palette = "carriers")  # by carrier
autoplot(scen, "capacity", fill = "cluster")      # capacity by cluster
autoplot(scen, "fuel", fill = "comm")             # by fuel
autoplot(scen, facet = "none")                    # all regions together
autoplot(scen, "capacity", fill = "vintage", facet = "process")
} # }
```
