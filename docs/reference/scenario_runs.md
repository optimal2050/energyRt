# List, inspect, and drop a scenario's runs

A solved scenario's runs live under `<scenario>/runs/` — base-problem
runs directly (`runs/glpk/`), own-problem variants as named folders
holding their solves (`runs/cal-d24/glpk/`) — each with a `run.yml`
provenance record (see
[`solve_scenario()`](https://energyRt.org/reference/solve_model.md)).
The scenario manifest's `default:` field names the default run.

- `scenario_runs()` lists them as a tibble — one row per run, including
  legacy `script/<solver>/` directories from older layouts
  (`status = "legacy"`).

- `scenario_run_info()` returns one run's full `run.yml` record as a
  list.

- `drop_scenario_run()` deletes a run directory. The active run (the one
  currently loaded in the scenario object) is refused unless
  `force = TRUE`.

`status` is what the run last recorded: `written`, `running`, `solved`,
`finished` (the solver ran and the solution was not read back),
`not-optimal`, `failed`, `interrupted`, `abandoned`. `solved` always
carries an objective; a run that was optimal but whose objective did not
come back is recorded `unknown` instead. `unknown` is also what a run
*directory* with no readable `run.yml` reports — those rows carry no
`started`, `duration_sec` or `updated`, which is how the two are told
apart.

## Usage

``` r
scenario_runs(object)

scenario_run_info(object, run)

drop_scenario_run(object, run, force = FALSE)
```

## Arguments

- object:

  a scenario object with a non-empty `@path`.

- run:

  character, run identifier: `"<solve>"` for a base-problem run or
  `"<variant>/<solve>"`.

- force:

  logical, allow dropping the active run.

## Value

`scenario_runs()` a tibble (run, variant, solve, status, solver_name,
lang, started, duration_sec, peak_mb, updated, objective, modinp,
active, stale). `stale` is `TRUE` for a run written from inputs other
than the scenario's present ones – the scenario was interpolated again
and saved over the folder – and `NA` where that cannot be told;
`scenario_run_info()` a named list; `drop_scenario_run()` the dropped
directory, invisibly.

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
#> size: scenario 'EX'
#>   dimensions : 226 parameters, 392 maps, 19 sets
#>   param rows : 162,225
#>   estimate   : ~238,661 variables, ~272,414 constraints (from gating maps)
#> ----------------------------------------------------------------------
#> Scenario 'EX' interpolated  (in memory, 45.8 Mb, 10.3s)

# a freshly interpolated scenario has no runs yet; each solve adds one
scenario_runs(scen)
#> # A tibble: 0 × 14
#> # ℹ 14 variables: run <chr>, variant <chr>, solve <chr>, status <chr>,
#> #   solver_name <chr>, lang <chr>, started <chr>, duration_sec <dbl>,
#> #   peak_mb <dbl>, updated <chr>, objective <dbl>, modinp <chr>, active <lgl>,
#> #   stale <lgl>
# }
```
