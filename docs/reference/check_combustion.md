# Check `combustion` of the inputs with emission factors

Lists the technology inputs whose commodity has emission factors
(`commodity@emis`) and whose `combustion` is

## Usage

``` r
check_combustion(x)
```

## Arguments

- x:

  a `model` or a `scenario`.

## Value

A data frame with columns `tech`, `comm`, `combustion` (`NA` where it is
not declared) and `issue` (`"not burnt"` or `"beyond 1"`), one row per
input; no rows when there is nothing to report.

## Details

- 0 or not declared, so they emit nothing. `combustion` defaults to 0:
  an input emits only where it is declared, for example
  `input = list(comm = "COA", combustion = 1)`;

- beyond 1 or -1, so they emit, or remove, more than the fuel contains.
  A negative value removes the emission, as biomass with carbon capture
  does.

## See also

Other validation:
[`check_model_levels()`](https://energyRt.org/reference/check_model_levels.md),
[`verify_aggregation()`](https://energyRt.org/reference/verify_aggregation.md)

## Examples

``` r
COA <- newCommodity("COA", unit = "PJ",
                    emis = list(comm = "CO2", unit = "kt/PJ", emis = 94.6))
ECOA <- newTechnology("ECOA", input = list(comm = "COA", unit = "PJ"),
                      output = list(comm = "ELC", unit = "PJ"),
                      units = list(capacity = "GW", activity = "PJ"),
                      cap2act = 31.536)
check_combustion(newModel("m", data = list(COA, ECOA)))
#>   tech comm combustion     issue
#> 1 ECOA  COA         NA not burnt
```
