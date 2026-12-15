# Size of an object

What an object holds and what it takes: memory, the folder it was saved
to, and the dimensions that matter for its class.

## Usage

``` r
size(object, ...)

# S4 method for class 'ANY'
size(
  object,
  level1 = FALSE,
  units = "auto",
  sort = TRUE,
  decreasing = FALSE,
  byteTol = 0,
  asNumeric = FALSE,
  ...
)

# S4 method for class 'scenario'
size(object, top_n = 15L, ...)

# S4 method for class 'model'
size(object, ...)

# S4 method for class 'repository'
size(object, ...)

# S4 method for class 'calendar'
size(object, ...)

# S4 method for class 'horizon'
size(object, ...)
```

## Arguments

- object:

  an energyRt object, or any R object.

- ...:

  passed to methods.

- level1:

  for other R objects: report each slot or list element.

- units:

  for other R objects: the unit of the footprint, `"auto"` by default.

- sort, decreasing:

  for other R objects with `level1`: order the parts by size.

- byteTol:

  for other R objects with `level1`: drop parts below this many bytes.

- asNumeric:

  for other R objects: return bytes instead of text.

- top_n:

  for a scenario, the number of largest parameters to list.

## Value

For an energyRt object, a list of class `energyRt_size` with `name`,
`class`, `memory` and `disk` (bytes; `disk` is `NA` for an object that
was not saved), `in_memory`, `dims` (named counts) and `tables` (a
data.frame); a scenario adds `param_rows`, `n_var_est`, `n_con_est`,
`before_fold`, `rows_saved`, `fold_by_dim` and `top`. For any other
object, the footprint as text.

## Details

|  |  |
|----|----|
| class | reported |
| `scenario` | the optimisation problem: parameter rows, estimated variables and constraints, the fold saving, the largest parameters |
| `model` | regions, timeslices, milestone years, objects and declared rows by class |
| `repository` | objects and declared rows by class |
| `technology`, `storage`, `trade`, `supply`, `demand`, `import`, `export`, `commodity`, `weather`, `constraint`, `costs`, `tax`, `subsidy` | rows of each declared table |
| `calendar` | timeslices by timeframe |
| `horizon` | years and milestone years |
| anything else | the memory footprint, as text |

A scenario has to be interpolated for its problem to be measured; the
variable and constraint counts are estimates read from the mapping
tables, before any solver presolve. Rows of a table that was moved to
disk are the count recorded when it was saved, so nothing is read back.

## See also

Other model size:
[`audit_coefficients()`](https://energyRt.org/reference/audit_coefficients.md)

## Examples

``` r
topia_elc <- topia$modules$electricity
size(topia_elc$repo)
#> size: repository 'topia'
#>   memory     : 21.3 Mb
#>   dimensions : 55 objects, 526,416 rows
#>                 objects     rows
#>     commodity        11       16
#>     demand            1  105,125
#>     export            1        8
#>     import            3       31
#>     storage           2       30
#>     supply            8      190
#>     technology        9      276
#>     trade            17      218
#>     weather           3  420,522
size(topia_elc$repo@data$ECOA)
#> size: technology 'ECOA'
#>   memory     : 37.5 Kb
#>   dimensions : 12 tables, 36 rows
#>     capacity       24
#>     ceff            2
#>     input           1
#>     output          1
#>     units           1
#>     af              1
#>     afs             1
#>     fixom           1
#>     invcost         1
#>     vintage         1
#>     defVal          1
#>     interpolation   1
size(topia$modules$calendars$d365_h24)
#> size: calendar 'd365_h24'
#>   memory     : 6.4 Mb
#>   dimensions : 3 timeframes, 8,760 timeslices
#>     ANNUAL      1
#>     YDAY      365
#>     HOUR    8,760

# \donttest{
mod <- newModel("TOPIA", data = topia_elc$repo,
                calendar = topia$modules$calendars$d365_h24_1dps,
                region = topia_elc$regions,
                horizon = topia$modules$horizons$BY2025_50_by10,
                discount = 0.05)
mod <- setGeoscale(mod, topia_elc$geoscale)
size(mod)
#> size: model 'TOPIA'
#>   memory     : 21.4 Mb
#>   dimensions : 12 regions, 96 timeslices, 4 milestone years, 55 objects, 526,416 rows
#>                 objects     rows
#>     commodity        11       16
#>     demand            1  105,125
#>     export            1        8
#>     import            3       31
#>     storage           2       30
#>     supply            8      190
#>     technology        9      276
#>     trade            17      218
#>     weather           3  420,522

scen <- interpolate_model(mod, name = "EX")
#> 
#> == interpolate_model: EX =============================================
#> project:   energyRt
#> model:     TOPIA (in memory)
#> storage:   in memory, auto-switch to disk at 33.3 GB
#> sparse:    TRUE
#> prune:     TRUE
#> fold:      none
#> validate:  TRUE
#> base year: 2025, included, fixed capacity
#> ----------------------------------------------------------------------
#> sampled calendar "d365_h24_1dps": rows of 8664 timeslice(s) outside it dropped, in 4 object(s)
#> Cost declared at a coarse geoscale level:
#>   TBD_COA_Z4_Z3@invcost: Z3, Z4
#>   TBD_COA_Z4_Z5@invcost: Z4, Z5
#>   TBD_GAS_Z2_Z3@invcost: Z2, Z3
#> The cost is charged ONCE at that cell rather than at each child region, and is discounted at the children's rate. That is usually what a national cost datum means -- said here because it is a different number from naming the children individually.
#> Expanding variants: 8 processes into 33 (SUP_COA, SUP_GAS, SUP_BIO, ..., H2PEM (8 total))
#>   SUP_COA into SUP_COA_CLS1, SUP_COA_CLS2, SUP_COA_CLS3
#>   SUP_GAS into SUP_GAS_CLS1, SUP_GAS_CLS2, SUP_GAS_CLS3
#>   ... 6 more; verbose = 2 lists all
#>   4 part stock value(s) derived from fixed ratios in 1 storage object(s): STG_ELC_VIN2025
#> ----------------------------------------------------------------------
#> dimensions: 18 regions, 13 commodities, 66 processes, 4 years, 101 timeslices
#> size: scenario 'EX'
#>   dimensions : 203 parameters, 366 maps, 16 sets
#>   param rows : 164,403
#>   estimate   : ~267,445 variables, ~309,210 constraints (from gating maps)
#> ----------------------------------------------------------------------
#> Scenario 'EX' interpolated  (in memory, 43.8 Mb, 12.9s)
size(scen, top_n = 5)
#> size: scenario 'EX'
#>   memory     : 43.8 Mb
#>   dimensions : 203 parameters, 366 maps, 16 sets
#>   param rows : 164,403
#>   estimate   : ~267,445 variables, ~309,210 constraints (from gating maps)
#>   top parameters by rows:
#>     pTechCinp2use   23,424
#>     pStorageInpEff  18,432
#>     pStorageOutEff  18,432
#>     pWeather        14,348
#>     pTradeIrVarom   10,772
# }
```
