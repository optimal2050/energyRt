# Compare two scenarios' model inputs

Mechanically diffs the interpolated model input (`modInp`) of two
scenarios: parameter presence, per-parameter metadata (`dimSets` –
distinguishing order-only changes – `type`, `defVal`, `interpolation`,
`desc`), parameter data (key-based, row-order insensitive, with numeric
tolerance), model sets, the compiled custom constraints / custom cost
terms, and `@misc`. The classic use is explaining WHY two solved
scenarios differ, or guarding a refactor of the interpolation pipeline.

## Usage

``` r
compare_inputs(a, b, tol = 1e-08, unfold = FALSE, names = c("A", "B"))

# S3 method for class 'inputs_cmp'
print(x, max_diffs = 5L, ...)
```

## Arguments

- a, b:

  `scenario` or `modInp` objects.

- tol:

  numeric, absolute tolerance for value comparisons.

- unfold:

  logical, unfold folded parameters before comparing (scenario inputs
  only).

- names:

  character(2), display names of the two sides.

- x:

  an `inputs_cmp` object.

- max_diffs:

  integer, number of differing parameters to render with a detailed
  waldo diff (when waldo is installed).

- ...:

  ignored.

## Value

An `inputs_cmp` object (a list) with components `names`, `summary` (one
row per common parameter:
`parameter, status, n_A, n_B, n_diff, max_abs_diff, meta`; status is one
of `identical`, `meta-diff`, `value-diff`, `rows-mismatch`,
`rows-only-A`, `rows-only-B`, `structural`, `diff`), `params` (`only_A`
/ `only_B` / `common` with per-parameter detail), `sets`, `equations`,
`misc`, and `tol`. [`print()`](https://energyRt.org/reference/print.md)
gives a compact report; with waldo installed it renders textual diffs
for the first differing parameters.

## Details

Data is compared as stored by default; `unfold = TRUE` collapses
fold-vs-dense representation drift first (requires scenario inputs).

## See also

[`compare_scenarios()`](https://energyRt.org/reference/compare_scenarios.md)
for solved-results comparison,
[`compare_models()`](https://energyRt.org/reference/compare_models.md)
for declaration-level model diffs.

Other comparison:
[`compare_models()`](https://energyRt.org/reference/compare_models.md),
[`compare_scenarios()`](https://energyRt.org/reference/compare_scenarios.md)

## Examples

``` r
# \donttest{
topia_elc <- topia$modules$electricity
mod <- newModel("TOPIA", data = topia_elc$repo,
                calendar = topia$modules$calendars$d365_h24_1dps,
                region = topia_elc$regions,
                horizon = topia$modules$horizons$BY2025_50_by10,
                discount = 0.05)
mod <- setGeoscale(mod, topia_elc$geoscale)

# the same model with every step of the gas supply curve priced 25% higher
sup_gas <- getObject(topia_elc$repo, name = "SUP_GAS", drop = TRUE)
sup_gas@supply$cost <- sup_gas@supply$cost * 1.25
mod2 <- add(mod, sup_gas, overwrite = TRUE)
a <- interpolate_model(mod,  name = "REF")
#> 
#> == interpolate_model: REF ============================================
#> project:   energyRt
#> model:     TOPIA (in memory)
#> storage:   in memory, auto-switch to disk at 19.1 GB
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
#> size: scenario 'REF'
#>   dimensions : 226 parameters, 392 maps, 19 sets
#>   param rows : 162,225
#>   estimate   : ~238,661 variables, ~272,414 constraints (from gating maps)
#> ----------------------------------------------------------------------
#> Scenario 'REF' interpolated  (in memory, 45.8 Mb, 11.5s)
b <- interpolate_model(mod2, name = "DEAR_GAS")
#> 
#> == interpolate_model: DEAR_GAS =======================================
#> project:   energyRt
#> model:     TOPIA (in memory)
#> storage:   in memory, auto-switch to disk at 19.0 GB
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
#> size: scenario 'DEAR_GAS'
#>   dimensions : 226 parameters, 392 maps, 19 sets
#>   param rows : 162,225
#>   estimate   : ~238,661 variables, ~272,414 constraints (from gating maps)
#> ----------------------------------------------------------------------
#> Scenario 'DEAR_GAS' interpolated  (in memory, 45.8 Mb, 10.4s)

cmp <- compare_inputs(a, b, names = c("base", "dear gas"))
cmp
#> ===========================================================================
#> compare_inputs:  A = base   vs   B = dear gas   (tol=1e-08, unfold=FALSE)
#> ===========================================================================
#> Parameters: 637 common  | identical: 636  differing: 1  | only-base: 0  only-dear gas: 0
#> 
#> --- Differing parameters ---
#>  parameter     status n_A n_B n_diff max_abs_diff meta
#>   pSupCost value-diff 172 172     12         1.82     
#> 
#> Sets: identical.
#> Custom constraints / costs: identical.
#> misc: identical.
#> 
#> --- Data diffs (waldo, first 1 of 1) ---
#> ------------------------------------------------------------
#> pSupCost  [value-diff]
#> base vs dear gas
#>                    value
#>   base[154, ]      2.288
#>   base[155, ]      2.470
#>   base[156, ]      2.600
#> - base[157, ]      3.200
#> + dear gas[157, ]  4.000
#> - base[158, ]      3.360
#> + dear gas[158, ]  4.200
#> - base[159, ]      3.680
#> + dear gas[159, ]  4.600
#> - base[160, ]      4.160
#> + dear gas[160, ]  5.200
#> - base[161, ]      4.000
#> + dear gas[161, ]  5.000
#> - base[162, ]      4.200
#> + dear gas[162, ]  5.250
#> - base[163, ]      4.600
#> + dear gas[163, ]  5.750
#> and 8 more ...
#> 
#>       base$value | dear gas$value               
#> [154] 2.29       | 2.29           [154]         
#> [155] 2.47       | 2.47           [155]         
#> [156] 2.60       | 2.60           [156]         
#> [157] 3.20       - 4.00           [157]         
#> [158] 3.36       - 4.20           [158]         
#> [159] 3.68       - 4.60           [159]         
#> [160] 4.16       - 5.20           [160]         
#> [161] 4.00       - 5.00           [161]         
#> [162] 4.20       - 5.25           [162]         
#> [163] 4.60       - 5.75           [163]         
#>   ... ...          ...            and 8 more ...
#> 
#> ===========================================================================
print(cmp, max_diffs = 3)
#> ===========================================================================
#> compare_inputs:  A = base   vs   B = dear gas   (tol=1e-08, unfold=FALSE)
#> ===========================================================================
#> Parameters: 637 common  | identical: 636  differing: 1  | only-base: 0  only-dear gas: 0
#> 
#> --- Differing parameters ---
#>  parameter     status n_A n_B n_diff max_abs_diff meta
#>   pSupCost value-diff 172 172     12         1.82     
#> 
#> Sets: identical.
#> Custom constraints / costs: identical.
#> misc: identical.
#> 
#> --- Data diffs (waldo, first 1 of 1) ---
#> ------------------------------------------------------------
#> pSupCost  [value-diff]
#> base vs dear gas
#>                    value
#>   base[154, ]      2.288
#>   base[155, ]      2.470
#>   base[156, ]      2.600
#> - base[157, ]      3.200
#> + dear gas[157, ]  4.000
#> - base[158, ]      3.360
#> + dear gas[158, ]  4.200
#> - base[159, ]      3.680
#> + dear gas[159, ]  4.600
#> - base[160, ]      4.160
#> + dear gas[160, ]  5.200
#> - base[161, ]      4.000
#> + dear gas[161, ]  5.000
#> - base[162, ]      4.200
#> + dear gas[162, ]  5.250
#> - base[163, ]      4.600
#> + dear gas[163, ]  5.750
#> and 8 more ...
#> 
#>       base$value | dear gas$value               
#> [154] 2.29       | 2.29           [154]         
#> [155] 2.47       | 2.47           [155]         
#> [156] 2.60       | 2.60           [156]         
#> [157] 3.20       - 4.00           [157]         
#> [158] 3.36       - 4.20           [158]         
#> [159] 3.68       - 4.60           [159]         
#> [160] 4.16       - 5.20           [160]         
#> [161] 4.00       - 5.00           [161]         
#> [162] 4.20       - 5.25           [162]         
#> [163] 4.60       - 5.75           [163]         
#>   ... ...          ...            and 8 more ...
#> 
#> ===========================================================================
# }
```
