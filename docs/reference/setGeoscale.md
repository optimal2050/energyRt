# Attach or read a model's geoscale

A geoscale describes the model's regions – their nesting into coarser
levels, their weights, and optionally their geometry. It is built with
the [geoscales](https://github.com/optimal2050/geoscales) package.

## Usage

``` r
# S4 method for class 'config'
setGeoscale(obj, geoscale, ...)

# S4 method for class 'config'
getGeoscale(obj, ...)

# S4 method for class 'model'
setGeoscale(obj, geoscale, ...)

# S4 method for class 'model'
getGeoscale(obj, ...)

# S4 method for class 'scenario'
setGeoscale(obj, geoscale, ...)

# S4 method for class 'scenario'
getGeoscale(obj, ...)
```

## Arguments

- obj:

  A `config`, `settings`, `model` or `scenario`.

- geoscale:

  A
  [`geoscales::GeoScale`](https://optimal2050.github.io/geoscales/r/reference/GeoScale.html),
  or `NULL` to clear it.

- ...:

  Unused.

## Value

`setGeoscale()` returns the modified object; `getGeoscale()` returns a
[`geoscales::GeoScale`](https://optimal2050.github.io/geoscales/r/reference/GeoScale.html)
or `NULL`.

## Details

Attaching one is inert by itself: it widens the model's region set with
the coarser codes and enables level-aware plotting, reporting and
subsetting (`getData(geoframe = )`), but the extra members stay unused
and the model solves exactly as before. It is also the prerequisite for
`newCommodity(geoframe = )`, which balances a commodity at a coarser
level and does change the optimisation model – see
`vignette("resolution")`. The geoframes must NEST: adjacent levels have
to refine one another, or a region would be aggregated into two parents.

It also SUPPLIES the region set when none is declared: the members of
the geoscale's finest geoframe become `@region`, the way a calendar
supplies the timeslices and a horizon the years, and one line at
`verbose = 1` names the geoframe and the count. A region set given
explicitly always wins, and clearing the geoscale afterwards does not
clear the regions – once filled they are declared. A geoscale with a
single geoframe is therefore a way to declare a flat region set, and
neither constructor needs geometry, so a map is not required:
[`geoscales::geoscale_from_leaftable()`](https://optimal2050.github.io/geoscales/r/reference/geoscale_from_leaftable.html)
takes one wide table (coarsest column first) and
[`geoscales::geoscale_build()`](https://optimal2050.github.io/geoscales/r/reference/geoscale_build.html)
parent-child crosswalks. Without geometry the model side is unaffected,
while maps and contiguity-constrained clustering are not available.

`setGeoscale()` stores it on a `config` (and therefore on a `settings`,
which inherits from `config`) or on a `model`. `getGeoscale()` reads it
back; for a `scenario` it reads `@settings` first and falls back to the
model's `@config`, matching how `@calendar` is resolved.

## See also

Other geoscale:
[`check_geoscale_regions()`](https://energyRt.org/reference/check_geoscale_regions.md),
[`get_process_groups()`](https://energyRt.org/reference/get_process_groups.md),
[`gg_map()`](https://energyRt.org/reference/gg_map.md),
[`model_clusters()`](https://energyRt.org/reference/model_clusters.md),
[`process_cluster_sweep()`](https://energyRt.org/reference/process_cluster_sweep.md)

## Examples

``` r
if (FALSE) { # \dontrun{
gs <- geoscales::geoscale_from_leaftable(
  data.frame(zone = c("N", "N", "S"), region = c("R1", "R2", "R3")),
  geoframes = c("zone", "region")
)
mod <- newModel("demo", region = c("R1", "R2", "R3"), geoscale = gs)
getGeoscale(mod)
} # }
```
