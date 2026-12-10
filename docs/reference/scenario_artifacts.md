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
#> project:   C:/Users/admin/AppData/Local/Temp/RtmpeIh9Kq/energyRt
#> model:     TOPIA (in memory)
#> storage:   in memory, auto-switch to disk at 35.9 GB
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
#> Expanding variants: 8 processes into 33 (SUP_COA, SUP_GAS, SUP_BIO, ..., H2ELC (8 total))
#>   SUP_COA into SUP_COA_CLS1, SUP_COA_CLS2, SUP_COA_CLS3
#>   SUP_GAS into SUP_GAS_CLS1, SUP_GAS_CLS2, SUP_GAS_CLS3
#>   ... 6 more; verbose = 2 lists all
#>   4 part stock value(s) derived from fixed ratios in 1 storage object(s): STG_ELC_VIN2025
#> ----------------------------------------------------------------------
#> dimensions: 18 regions, 13 commodities, 66 processes, 4 years, 101 timeslices
#> size: scenario 'EX'
#>   dimensions : 203 parameters, 366 maps, 16 sets
#>   param rows : 136,275
#>   estimate   : ~267,445 variables, ~285,318 constraints (from gating maps)
#> ----------------------------------------------------------------------
#> Scenario 'EX' interpolated  (in memory, 42.2 Mb, 6.3s)

# what exists on disk for this scenario, and what could be dropped
scenario_artifacts(scen)
#> # A tibble: 0 × 13
#> # ℹ 13 variables: kind <chr>, run <chr>, variant <chr>, solve <chr>,
#> #   status <chr>, imported <lgl>, scratch_mb <dbl>, solution_mb <dbl>,
#> #   active <lgl>, sealed <lgl>, has_record <lgl>, path <chr>, suggest <chr>
# }
```
