# Trim numeric/bounds parameters to the domain of the maps that index them

Drops rows of a value parameter that lie outside the union of the
equation- domain maps referencing it (lifespan window x membership). The
maps are the authority on the minimal domain, so any parameter row no
map indexes is dead data: it bloats the written model and (for unfolded
scenarios) may carry a stale wildcard NA that is out-of-domain in the
solver.

## Usage

``` r
trim_parameters(object, verbose = isVerbose(2), wipe_empty = TRUE)
```

## Arguments

- object:

  scenario.

- verbose:

  logical; report per-parameter trim counts.

- wipe_empty:

  logical; when every registered map of a parameter is EMPTY, `TRUE`
  (the default) clears the parameter – an empty gating map means the
  equation is not generated, so the data is dead. `FALSE` leaves such a
  parameter untouched, which is what a sparse scenario needs: a
  value-derived map can be empty there while the dense build's is not.

## Value

scenario with trimmed parameter slots.

## Details

Intended for the unfolded (`fold = FALSE`) pipeline, where wildcard (NA)
dimensions have already been materialised. A parameter is left untouched
when none of its registered maps is available, to avoid clearing data
whose map was not built.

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
#> storage: in-memory [auto: estimated 0.2 GB, 36.4 GB allowed]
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
#> ✔ checking declarations (0.2s)
#> ℹ expanding vintage/cluster variants
#> Expanded 8 process objects into 33 variants (vintage/cluster).
#> ✔ expanding vintage/cluster variants (0.2s)
#> ℹ materializing commodity clusters
#> ✔ materializing commodity clusters (0.0s)
#> ℹ materializing weather clusters
#> ✔ materializing weather clusters (0.1s)
#> ℹ materializing weather transforms
#> ✔ materializing weather transforms (0.4s)
#> Processes with no input commodity (output is bounded, not fuelled): EGEO, ESOL_VIN2015_CLFL, ESOL_VIN2015_CLTH, ..., EWIN_VIN2045_CLMD (16 total)
#> ℹ building maps: membership + closure
#> ✔ building maps: membership + closure (0.4s)
#> ℹ settings parameters (discount, period length, timeslice share)
#> ✔ settings parameters (discount, period length, timeslice share) (0.2s)
#> ℹ building maps: calendar + lifespan
#> ✔ building maps: calendar + lifespan (0.4s)
#> ℹ ob2mi: interpolating 84 model objects
#> ✔ ob2mi: interpolating 84 model objects (1.2s)
#> ℹ interpolating parameters over milestone years
#> ✔ interpolating parameters over milestone years (3.9s)
#> ℹ calendar-filter: restricting parameters to declared timeslices
#> ✔ calendar-filter: restricting parameters to declared timeslices (0.1s)
#> ℹ computing equivalent annual costs (EAC)
#> ✔ computing equivalent annual costs (EAC) (0.2s)
#> ℹ building maps: value
#> ✔ building maps: value (0.2s)
#> ℹ building maps: filter
#> ✔ building maps: filter (1.4s)
#> ℹ building maps: constraint
#> ✔ building maps: constraint (0.4s)
#> ℹ base-year pin: 45 object(s) in 2025
#> ✔ base-year pin: 45 object(s) in 2025 (0.1s)
#> ℹ prune: dropping flagged default-valued rows
#> ✔ prune: dropping flagged default-valued rows (0.3s)
#> ℹ building maps: cost aggregation
#> ✔ building maps: cost aggregation (0.1s)
#> ℹ validating parameters
#> validate_scenario_parameters: 1 issue(s) (0 structural, 1 advisory)
#> Warning: validate_scenario_parameters: 1 issue(s):
#>   [unsized_part] mStorageInpCap: charger capacity is declared but nothing sizes it, so an af bound on it constrains nothing -- give it inp.invcost, inp.cap.up, inp2stg or inp2out -- at 122 cell(s) of 4 object(s): STG_ELC_VIN2025, STG_ELC_VIN2035, STG_ELC_VIN2045, STG_H2
#> ✔ validating parameters (0.4s)
#> ℹ computing model-size summary
#> ✔ computing model-size summary (0.2s)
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
#> Scenario 'EX' interpolated  (in memory, 11.9s)

# drop the approximation context the scenario no longer needs; the
# parameters themselves are untouched
model_size(scen)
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
model_size(trim_parameters(scen))
#> model_size: EX
#>   parameters : 203 value, 366 maps, 16 sets
#>   param rows : 130,412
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
#>     pTechFixom         479
# }
```
