# Validate interpolated scenario parameters

Runs a set of post-interpolation consistency checks over the numeric /
bounds / map parameters of a scenario and reports any issues. Checks:

- **NA index columns**: no NA in a parameter's `dimSets` id columns.
  When `fold = TRUE`, NA is permitted only in the trimmable dimensions
  (region / timeslice / vintage, which fold encodes as wildcards); when
  `fold = FALSE`, no NA is permitted in any id column.

- **Schema**: data columns match the declared `dimSets` (plus `value`,
  and `type` for bounds).

- **Duplicate keys**: no duplicate id tuples.

- **Map vs parameter (correctness)**: every tuple of a value map is
  covered by its source parameter; a missing value would otherwise be
  silently replaced by the solver default.

- **Parameter vs map (efficiency)**: value parameter rows lie within the
  union of their maps (no orphan / out-of-domain rows). After trimming
  this must hold exactly.

- **Free meals**: every object with flow variables has its governing
  constraints. A storage without its balance chain, or a trade corridor
  without its flow-capacity link, would supply the balance unbounded and
  solve to OPTIMAL with a meaningless objective – structural. Missing
  charge/discharge or availability bounds are advisory, since an open
  (`Inf`) side deliberately produces no equation.

- **Calendar chronology**: the timeslice successor chain (the storage
  balance and ramping order) is derived from the calendar's timetable
  row order; a row order that contradicts the timetable's own timeframe
  columns is structural.

## Usage

``` r
validate_scenario_parameters(
  object,
  fold = TRUE,
  action = c("warn", "stop", "silent")
)
```

## Arguments

- object:

  an interpolated scenario.

- fold:

  logical or character; whether (or in which dimensions) the scenario is
  folded, so NA wildcards are allowed there.

- action:

  one of `"warn"` (default), `"stop"`, `"silent"`: how to report
  advisory issues.

## Value

(invisibly) a data frame of findings with columns `parameter`, `check`,
`detail`, `severity`.

## Details

Structural findings always stop; `action` governs the advisory ones.
[`interpolate_model()`](https://energyRt.org/reference/interpolate_model.md)
runs this automatically (`validate = TRUE`, action `"warn"`); call it
directly to re-check a scenario or to collect the findings table.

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
#> project:   C:/Users/admin/AppData/Local/Temp/RtmpqGB9Li/energyRt
#> model:     TOPIA (in memory)
#> storage:   in memory, auto-switch to disk at 32.1 GB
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
#> Scenario 'EX' interpolated  (in memory, 42.2 Mb, 6.4s)

# no rows means every parameter's domain, bounds and defaults agree
validate_scenario_parameters(scen, action = "silent")
# }
```
