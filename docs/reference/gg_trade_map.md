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
  route_color = "dodgerblue",
  level = NULL,
  comm = NULL,
  palette = NULL,
  view = c("auto", "stack", "flat"),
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

  Colour of the route arrows, where the routes carry one commodity on
  one geoframe. Routes of several commodities are coloured by commodity;
  those of one commodity on several geoframes, by geoframe.

- level:

  When `map` is a `Geoscale`, which level to draw. Defaults to the
  geoframe the routes are declared on where they share one, and to the
  finest, i.e. the model's own regions, otherwise.

- comm:

  draw only the trades carrying this commodity (or these). `NULL`
  (default) draws every one. A repository usually mixes commodities that
  share neither a geoscale level nor a capacity unit, so one at a time
  is the readable case.

- palette:

  the name of an energypal palette (`"carriers"`, `"pypsa"`), which
  gives the routes the colour of the traded commodity. `NULL` (default)
  is `"epa_generation"` for routes of several commodities, where
  energypal is installed, and `route_color` for one; `FALSE` uses no
  energypal palette. A commodity the palette does not have takes its
  colour in `"carriers"`.

- view:

  how to draw routes declared on several geoframes of a geoscale:
  `"stack"`, the planes of the geoscale one above another, each with the
  routes between its own regions; `"flat"`, one map with all the routes;
  `"auto"` (default), the stack where the routes are on more than one
  geoframe and it can be drawn.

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
  units = data.frame(capacity = "GW", activity = "GWh"), cap2act = 8760,
  routes = data.frame(src = c("W1", "W2", "C1"), dst = c("W2", "C5", "C5")))
autoplot(TRD, map = topia$geoscales$honeycomb)

# a geoscale can be drawn at any level
gg_trade_map(TRD, map = topia$geoscales$honeycomb, level = "zone")
} # }
```
