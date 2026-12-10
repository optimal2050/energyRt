# Map inter-regional trade routes

Draws inter-regional trade routes (`src` → `dst`) as arrows between
region centroids, laid over a region map. Accepts a single `trade`, a
list of them, or a `repository`/`model`/`scenario` (all of whose trade
objects are drawn as one network). Bidirectional links (both `src`→`dst`
and `dst`→`src`, e.g. the `TBD_*` lines) are collapsed to a single
double-headed arrow. A `trade` stores no geometry, so the geometry comes
either from the model's geoscale (see
[`setGeoscale()`](https://energyRt.org/reference/setGeoscale.md)) or
from a `map` supplied by the caller — an `sf` object with `region`, `x`,
`y` (centroid) columns and polygon `geometry`, such as one of the
`topia$geoscales` layouts (`squares`, `honeycomb`, `island`,
`continent`).

## Usage

``` r
gg_trade_map(
  object,
  map = NULL,
  labels = TRUE,
  route_color = "steelblue",
  level = NULL,
  comm = NULL,
  palette = NULL,
  ...
)

# S3 method for class 'trade'
autoplot(object, map = NULL, ...)
```

## Arguments

- object:

  A `trade`, a list of `trade` objects, or a `repository`, `model` or
  `scenario` (whose trade objects are all drawn).

- map:

  An `sf`/data.frame with `region`, `x`, `y` and polygon `geometry` or a
  [`geoscales::GeoScale`](https://optimal2050.github.io/geoscales/r/reference/GeoScale.html)
  (e.g. `topia$geoscales$honeycomb`). When `NULL`, the geoscale attached
  to `object` is used. Region polygons need `sf`; without it, only
  centroids and routes are drawn.

- labels:

  Logical; label region centroids with their names (default `TRUE`).

- route_color:

  Colour of the route arrows.

- level:

  When `map` is a `Geoscale`, which level to draw. Defaults to the
  finest, i.e. the model's own regions.

- comm:

  draw only the trades carrying this commodity (or these). `NULL`
  (default) draws every one. A repository usually mixes commodities that
  share neither a geoscale level nor a capacity unit, so one at a time
  is the readable case.

- palette:

  `NULL` (default), or the name of an energypal palette
  (`"combined_shades"`): the routes are then drawn in the colour that
  palette gives the traded commodity, where the trades carry one.

- ...:

  Unused.

## Value

A `ggplot` object (or `NULL`, invisibly, if there is nothing to plot).

## Details

When the map carries a coordinate reference system, routes, centroids
and labels are drawn as `sf` layers rather than raw `x`/`y` ones.
`geom_sf()` installs a `coord_sf()` that reprojects the polygons but
would leave a `geom_segment()` untransformed, detaching every route from
its regions. Maps with no CRS — including the reference TOPIA layouts —
take the plain cartesian path, which is correct for them.

## Examples

``` r
if (FALSE) { # \dontrun{
TRD <- newTrade("TRD_ELC", commodity = "ELC",
  routes = data.frame(src = c("W1", "W2", "C1"), dst = c("W2", "C5", "C5")))
autoplot(TRD, map = topia$geoscales$honeycomb)

# a geoscale can be drawn at any level
gg_trade_map(TRD, map = topia$geoscales$honeycomb, level = "zone")
} # }
```
