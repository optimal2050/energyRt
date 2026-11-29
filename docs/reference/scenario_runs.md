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
#> ── interpolate_model: EX ───────────────────────────────────────────────────────
#> storage: in-memory [auto: estimated 0.2 GB, 35.7 GB allowed]
#> sparse: TRUE
#> prune: TRUE
#> fold: none
#> validate: TRUE
#> ℹ preparing the model: settings, regions, repositories
#> base year 2025: solved WITH the projection; retirement pinned, and nothing is built in 2025. Pass `base_year_scenario =` to solve it separately instead.
#> ✔ preparing the model: settings, regions, repositories (0.0s)
#> ℹ checking declarations
#> Warning: 8664 timeslice(s) named by 4 object(s) are outside the sampled calendar "d365_h24_1dps"; their rows are dropped.
#> Cost declared at a coarse geoscale level:
#>   TBD_COA_Z4_Z3@invcost: Z3, Z4
#>   TBD_COA_Z4_Z5@invcost: Z4, Z5
#>   TBD_GAS_Z2_Z3@invcost: Z2, Z3
#> The cost is charged ONCE at that cell rather than at each child region, and is discounted at the children's rate. That is usually what a national cost datum means -- said here because it is a different number from naming the children individually.
#> ✔ checking declarations (0.1s)
#> ℹ expanding vintage/cluster variants
#> Expanded 8 process objects into 33 variants (vintage/cluster).
#> ✔ expanding vintage/cluster variants (0.1s)
#> ℹ materializing commodity clusters
#> ✔ materializing commodity clusters (0.0s)
#> ℹ materializing weather clusters
#> ✔ materializing weather clusters (0.0s)
#> ℹ materializing weather transforms
#> ✔ materializing weather transforms (0.4s)
#> Processes with no input commodity (output is bounded, not fuelled): EGEO, ESOL_VIN2015_CLFL, ESOL_VIN2015_CLTH, ..., EWIN_VIN2045_CLMD (16 total)
#> ℹ building maps: membership + closure
#> ✔ building maps: membership + closure (0.2s)
#> ℹ settings parameters (discount, period length, timeslice share)
#> ✔ settings parameters (discount, period length, timeslice share) (0.1s)
#> ℹ building maps: calendar + lifespan
#> ✔ building maps: calendar + lifespan (0.2s)
#> ℹ ob2mi: interpolating 84 model objects
#> ✔ ob2mi: interpolating 84 model objects (0.8s)
#> ℹ interpolating parameters over milestone years
#> ✔ interpolating parameters over milestone years (2.0s)
#> ℹ calendar-filter: restricting parameters to declared timeslices
#> ✔ calendar-filter: restricting parameters to declared timeslices (0.0s)
#> ℹ computing equivalent annual costs (EAC)
#> ✔ computing equivalent annual costs (EAC) (0.1s)
#> ℹ building maps: value
#> ✔ building maps: value (0.1s)
#> ℹ building maps: filter
#> ✔ building maps: filter (0.6s)
#> ℹ building maps: constraint
#> ✔ building maps: constraint (0.2s)
#> ℹ base-year pin: 45 object(s) in 2025
#> ✔ base-year pin: 45 object(s) in 2025 (0.0s)
#> ℹ prune: dropping flagged default-valued rows
#> ✔ prune: dropping flagged default-valued rows (0.2s)
#> ℹ building maps: cost aggregation
#> ✔ building maps: cost aggregation (0.0s)
#> ℹ validating parameters
#> validate_scenario_parameters: 1 issue(s) (0 structural, 1 advisory)
#> Warning: validate_scenario_parameters: 1 issue(s):
#>   [unsized_part] mStorageInpCap: charger capacity is declared but nothing sizes it, so an af bound on it constrains nothing -- give it inp.invcost, inp.cap.up, inp2stg or inp2out -- at 122 cell(s) of 4 object(s): STG_ELC_VIN2025, STG_ELC_VIN2035, STG_ELC_VIN2045, STG_H2
#> ✔ validating parameters (0.2s)
#> ℹ computing model-size summary
#> ✔ computing model-size summary (0.1s)
#> ────────────────────────────────────────────────────────────────────────────────
#> dimensions: 18 regions, 13 commodities, 65 processes, 4 years, 101 timeslices
#> model_size: EX
#>   parameters : 203 value, 366 maps, 16 sets
#>   param rows : 131,269
#>   estimate   : ~262,404 variables, ~284,763 constraints (from gating maps)
#>   top parameters by rows:
#>     pTechCinp2use      23,424
#>     pStorageInpEff     18,432
#>     pStorageOutEff     18,432
#>     pWeather           14,348
#>     pTradeIrVarom      10,772
#>     pTradeIrEff        10,772
#>     pTechUse2cact      9,600
#>     pDemand            4,608
#>     pTechGinp2use      4,608
#>     pTechCinp2ginp     4,608
#>     pExportRowPrice    1,920
#>     pExportRow         1,920
#>     pTimesliceAgg      1,188
#>     pTechAf            1,152
#>     pTechFixom         708
#> Map rules: mWeatherTimeslice, mExpTimeslice, mImpTimeslice, mTechTimeslice, mSupTimeslice, mTradeTimeslice, mCommTimeslice, mvTechAct, mvTechOut, meqTechAfLo, meqTechAfUp, meqTechAfFx, meqTechActSng kept as rules, tables dropped
#> Scenario 'EX' interpolated  (in memory, 6.3s)

# a freshly interpolated scenario has no runs yet; each solve adds one
scenario_runs(scen)
#> # A tibble: 0 × 14
#> # ℹ 14 variables: run <chr>, variant <chr>, solve <chr>, status <chr>,
#> #   solver_name <chr>, lang <chr>, started <chr>, duration_sec <dbl>,
#> #   peak_mb <dbl>, updated <chr>, objective <dbl>, modinp <chr>, active <lgl>,
#> #   stale <lgl>
# }
```
