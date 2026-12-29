# Solver artifacts of a stored scenario

Lists what each solve left on disk — whether its solution was imported,
what the scratch costs, and which rows are safe to clean up. Read-only.

## Usage

``` r
scenario_artifacts(object)
```

## Arguments

- object:

  a scenario object.

  Rows for the scenario-level derived tiers are listed too,
  distinguished by `kind`: `"reports"` for rendered reports and
  `"levcost"` for cached levcost results. They sit beside `runs/` rather
  than inside it, and each has its own remover —
  [`clear_report_cache()`](https://energyRt.org/reference/clear_report_cache.md)
  and
  [`clear_levcost_cache()`](https://energyRt.org/reference/clear_levcost_cache.md)
  — so
  [`drop_solver_outputs()`](https://energyRt.org/reference/drop_solver_outputs.md),
  a run cleaner, leaves them alone.

## Value

a tibble: `kind`, `run`, `variant`, `solve`, `status`, `imported`,
`scratch_mb`, `solution_mb`, `active`, `sealed`, `has_record`, `path`,
`suggest`.

## Details

The `scratch_mb` column counts the regenerable part: the generated model
source, the exchange `input/`, solver logs, and `output/` **only when
the solution has been imported** into `modOut/`. Until that has happened
`output/` is the only copy of the solution and is never counted as
scratch, whatever `status` says — `status == "solved"` records that the
solution reached memory, not disk.

`suggest` is a reason string, empty when the row is not a candidate. A
sealed scenario suggests nothing. The **active** run is suggested like
any other — unlike
[`drop_scenario_run()`](https://energyRt.org/reference/scenario_runs.md),
cleaning scratch keeps the record and the solution, so the run stays
listed and readable.

## See also

[`drop_solver_outputs()`](https://energyRt.org/reference/drop_solver_outputs.md),
[`scenario_runs()`](https://energyRt.org/reference/scenario_runs.md),
[`clear_report_cache()`](https://energyRt.org/reference/clear_report_cache.md)

## Examples

``` r
# \donttest{
topia_elc <- topia$modules$electricity
mod  <- newModel("TOPIA", data = topia_elc$repo,
                 calendar = topia$modules$calendars$d365_h24_1dps,
                 region = topia_elc$regions,
                 horizon = topia$modules$horizons$BY2025_50_by10,
                 discount = 0.05)
mod <- setGeoscale(mod, topia_elc$geoscale)
scen <- interpolate_model(mod, name = "EX")
#> 
#> == interpolate_model: EX =============================================
#> project:   energyRt
#> model:     TOPIA (in memory)
#> storage:   in memory, auto-switch to disk at 18.6 GB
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
#>   param rows : 162,225
#>   estimate   : ~238,661 variables, ~272,414 constraints (from gating maps)
#> ----------------------------------------------------------------------
#> Scenario 'EX' interpolated  (in memory, 45.8 Mb, 10.4s)

# what exists on disk for this scenario, and what could be dropped
scenario_artifacts(scen)
#> # A tibble: 0 × 13
#> # ℹ 13 variables: kind <chr>, run <chr>, variant <chr>, solve <chr>,
#> #   status <chr>, imported <lgl>, scratch_mb <dbl>, solution_mb <dbl>,
#> #   active <lgl>, sealed <lgl>, has_record <lgl>, path <chr>, suggest <chr>
# }
```
