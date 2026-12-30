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
#>   memory     : 23.4 Mb
#>   dimensions : 57 objects, 526,467 rows
#>                 objects     rows
#>     commodity        11       16
#>     demand            1       18
#>     export            1       33
#>     import            3       31
#>     storage           3       46
#>     supply            8      190
#>     technology        9      279
#>     trade            17      218
#>     weather           4  525,636
size(topia_elc$repo@data$ECOA)
#> size: technology 'ECOA'
#>   memory     : 38.4 Kb
#>   dimensions : 12 tables, 38 rows
#>     capacity       24
#>     af              3
#>     ceff            2
#>     input           1
#>     output          1
#>     units           1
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
#>   memory     : 23.5 Mb
#>   dimensions : 12 regions, 96 timeslices, 4 milestone years, 57 objects, 526,467 rows
#>                 objects     rows
#>     commodity        11       16
#>     demand            1       18
#>     export            1       33
#>     import            3       31
#>     storage           3       46
#>     supply            8      190
#>     technology        9      279
#>     trade            17      218
#>     weather           4  525,636

scen <- interpolate_model(mod, name = "EX")
#> 
#> == interpolate_model: EX =============================================
#> project:   energyRt
#> model:     TOPIA (in memory)
#> storage:   in memory, auto-switch to disk at 17.4 GB
#> sparse:    TRUE
#> prune:     TRUE
#> fold:      none
#> validate:  TRUE
#> base year: 2025, included, fixed capacity
#> ----------------------------------------------------------------------
#> (2/29) checking declarations
#> sampled calendar "d365_h24_1dps": rows of 8664 timeslice(s) outside it dropped, in 4 object(s)
#> Cost declared at a coarse geoscale level:
#>   TBD_COA_Z4_Z3@invcost: Z3, Z4
#>   TBD_COA_Z4_Z5@invcost: Z4, Z5
#>   TBD_GAS_Z2_Z3@invcost: Z2, Z3
#> The cost is charged ONCE at that cell rather than at each child region, and is discounted at the children's rate. That is usually what a national cost datum means -- said here because it is a different number from naming the children individually.
#> (3/29) expanding vintage/cluster variants
#> Expanding variants: 8 processes into 39 (SUP_COA, SUP_GAS, SUP_BIO, ..., H2PEM (8 total))
#>   SUP_COA into SUP_COA_CLS1, SUP_COA_CLS2, SUP_COA_CLS3
#>   SUP_GAS into SUP_GAS_CLS1, SUP_GAS_CLS2, SUP_GAS_CLS3
#>   ... 6 more; verbose = 2 lists all
#> (4/29) deriving storage part stock from fixed ratios
#>   6 part stock value(s) derived from fixed ratios in 2 storage object(s): STG_HYD, STG_ELC_VIN2025
#> (5/29) materializing commodity clusters
#> (6/29) materializing weather clusters
#> (7/29) materializing weather transforms
#> (8/29) collecting sets: object names
#> (9/29) collecting sets: process classes
#> (10/29) collecting sets: timeframes
#> (11/29) collecting sets: process inputs/outputs
#> (12/29) collecting sets: membership comm sets
#> (13/29) collecting sets: process regions
#> (14/29) building maps: membership + closure
#> (15/29) collecting sets: invest/stock windows
#> (16/29) settings parameters (discount, period length, timeslice share)
#> (17/29) building maps: calendar + lifespan
#> (18/29) ob2mi: interpolating 93 model objects
#> (19/29) interpolating parameters over milestone years
#> (20/29) calendar-filter: restricting parameters to declared timeslices
#> (21/29) computing equivalent annual costs (EAC)
#> (22/29) building maps: value
#> (23/29) building maps: filter
#> (24/29) building maps: constraint
#> (25/29) base-year pin: 52 object(s) in 2025
#> (26/29) prune: dropping flagged default-valued rows
#> (27/29) building maps: cost aggregation
#> (28/29) validating parameters
#> (29/29) computing model-size summary
#> ----------------------------------------------------------------------
#> dimensions: 18 regions, 13 commodities, 73 processes, 4 years, 101 timeslices
#> size: scenario 'EX'
#>   dimensions : 226 parameters, 392 maps, 19 sets
#>   param rows : 162,313
#>   estimate   : ~238,661 variables, ~272,414 constraints (from gating maps)
#> ----------------------------------------------------------------------
#> Scenario 'EX' interpolated  (in memory, 45.8 Mb, 10.2s)
size(scen, top_n = 5)
#> size: scenario 'EX'
#>   memory     : 45.8 Mb
#>   dimensions : 226 parameters, 392 maps, 19 sets
#>   param rows : 162,313
#>   estimate   : ~238,661 variables, ~272,414 constraints (from gating maps)
#>   top parameters by rows:
#>     pTechCinp2use  23,424
#>     pTechAf        21,120
#>     pWeather       19,112
#>     pTradeIrVarom  10,772
#>     pTradeIrEff    10,772
# }
```
