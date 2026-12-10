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
#> project:   C:/Users/admin/AppData/Local/Temp/RtmpeIh9Kq/energyRt
#> model:     TOPIA (in memory)
#> storage:   in memory, auto-switch to disk at 35.8 GB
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

# drop the approximation context the scenario no longer needs; the
# parameters themselves are untouched
size(scen)
#> size: scenario 'EX'
#>   memory     : 42.2 Mb
#>   dimensions : 203 parameters, 366 maps, 16 sets
#>   param rows : 136,275
#>   estimate   : ~267,445 variables, ~285,318 constraints (from gating maps)
#>   top parameters by rows:
#>     pTechCinp2use    23,424
#>     pStorageInpEff   18,432
#>     pStorageOutEff   18,432
#>     pWeather         14,348
#>     pTradeIrVarom    10,772
#>     pTradeIrEff      10,772
#>     pTechUse2cact     9,600
#>     pImportRowPrice   4,648
#>     pDemand           4,608
#>     pTechGinp2use     4,608
#>     pTechCinp2ginp    4,608
#>     pExportRowPrice   1,920
#>     pExportRow        1,920
#>     pTimesliceAgg     1,188
#>     pTechAf           1,152
size(trim_parameters(scen))
#> size: scenario 'EX'
#>   memory     : 42.1 Mb
#>   dimensions : 203 parameters, 366 maps, 16 sets
#>   param rows : 135,418
#>   estimate   : ~267,445 variables, ~285,318 constraints (from gating maps)
#>   top parameters by rows:
#>     pTechCinp2use    23,424
#>     pStorageInpEff   18,432
#>     pStorageOutEff   18,432
#>     pWeather         14,348
#>     pTradeIrVarom    10,772
#>     pTradeIrEff      10,772
#>     pTechUse2cact     9,600
#>     pImportRowPrice   4,648
#>     pDemand           4,608
#>     pTechGinp2use     4,608
#>     pTechCinp2ginp    4,608
#>     pExportRowPrice   1,920
#>     pExportRow        1,920
#>     pTimesliceAgg     1,188
#>     pTechAf           1,152
# }
```
