# Check a geoscale against the model's declared regions

Errors when a declared region is absent from the geoscale. A geoscale
covering more ground than the model uses (a world map for a two-country
model) is normal and passes.

## Usage

``` r
check_geoscale_regions(geoscale, region, level = NULL)
```

## Arguments

- geoscale:

  A
  [`geoscales::GeoScale`](https://optimal2050.github.io/geoscales/r/reference/GeoScale.html).

- region:

  Character vector of declared model regions.

- level:

  Level of the geoscale to match against. Defaults to the finest.

## Value

Invisibly, an empty character vector.

## See also

Other geoscale:
[`get_process_groups()`](https://energyRt.org/reference/get_process_groups.md),
[`gg_map()`](https://energyRt.org/reference/gg_map.md),
[`model_clusters()`](https://energyRt.org/reference/model_clusters.md),
[`process_cluster_sweep()`](https://energyRt.org/reference/process_cluster_sweep.md),
[`setGeoscale,config-method`](https://energyRt.org/reference/setGeoscale.md)

## Examples

``` r
gs <- topia$geoscales$squares
check_geoscale_regions(gs, c("W1", "W2", "C1"))        # all placed: character(0)
#> Error: The geoscale has no code at level 'province' for 3 declared region(s): C1, W1, W2. Add them to the geoscale or remove them from the model's regions.
try(check_geoscale_regions(gs, c("W1", "NOWHERE")))   # error
#> Error : The geoscale has no code at level 'province' for 2 declared region(s): NOWHERE, W1. Add them to the geoscale or remove them from the model's regions.
```
