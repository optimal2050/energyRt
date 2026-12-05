# How a scenario holds its interpolated parameters

`is_sparse()` tells whether the parameters were interpolated sparse
(`interpolate_model(sparse = TRUE)`), `is_folded()` whether they are
folded over one or more dimensions (`interpolate_model(fold = )`). The
printed scenario shows the same on its `Inputs` line.

## Usage

``` r
is_folded(x, dims = NULL)

is_sparse(x)
```

## Arguments

- x:

  a scenario.

- dims:

  `NULL`, or a character vector of dimensions (`"region"`,
  `"timeslice"`, `"year"`, ...).

## Value

`TRUE` or `FALSE`. `is_folded()` is `TRUE` when the scenario is folded
over any dimension or, with `dims`, over every one of them. Both are
`FALSE` for a scenario that is not interpolated.

## See also

[`interpolate_model()`](https://energyRt.org/reference/interpolate_model.md)

## Examples

``` r
if (FALSE) { # \dontrun{
mod <- build_topia("Z3", as = "model")
scen <- interpolate_model(mod, name = "REF", fold = TRUE)
is_sparse(scen)
is_folded(scen)
is_folded(scen, dims = c("region", "year"))
} # }
```
