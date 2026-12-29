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
#> == interpolate_model: EX =============================================
#> project:   energyRt
#> model:     TOPIA (in memory)
#> storage:   in memory, auto-switch to disk at 18.9 GB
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
#> Scenario 'EX' interpolated  (in memory, 45.8 Mb, 10.0s)

# drop the approximation context the scenario no longer needs; the
# parameters themselves are untouched
size(scen)
#> size: scenario 'EX'
#>   memory     : 45.8 Mb
#>   dimensions : 226 parameters, 392 maps, 19 sets
#>   param rows : 162,225
#>   estimate   : ~238,661 variables, ~272,414 constraints (from gating maps)
#>   top parameters by rows:
#>     pTechCinp2use    23,424
#>     pTechAf          21,120
#>     pWeather         19,024
#>     pTradeIrVarom    10,772
#>     pTradeIrEff      10,772
#>     pTechUse2cact     9,600
#>     pTechRampUp       9,216
#>     pTechRampDown     9,216
#>     pStorageInpEff    9,216
#>     pStorageOutEff    9,216
#>     pImportRowPrice   4,648
#>     pDemand           4,608
#>     pTechGinp2use     4,608
#>     pTechCinp2ginp    4,608
#>     pExportRowPrice   1,920
size(trim_parameters(scen))
#> size: scenario 'EX'
#>   memory     : 45.8 Mb
#>   dimensions : 226 parameters, 392 maps, 19 sets
#>   param rows : 161,372
#>   estimate   : ~238,661 variables, ~272,414 constraints (from gating maps)
#>   top parameters by rows:
#>     pTechCinp2use    23,424
#>     pTechAf          21,120
#>     pWeather         19,024
#>     pTradeIrVarom    10,772
#>     pTradeIrEff      10,772
#>     pTechUse2cact     9,600
#>     pTechRampUp       9,216
#>     pTechRampDown     9,216
#>     pStorageInpEff    9,216
#>     pStorageOutEff    9,216
#>     pImportRowPrice   4,648
#>     pDemand           4,608
#>     pTechGinp2use     4,608
#>     pTechCinp2ginp    4,608
#>     pExportRowPrice   1,920
# }
```
