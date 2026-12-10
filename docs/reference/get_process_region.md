# Get regions for each process

Get regions for each process

## Usage

``` r
get_process_region(object, process = NULL, classes = NULL, return_list = TRUE)
```

## Arguments

- object:

  scenario object

- process:

  character vector of process names, if not provided, all processes in
  the scenario are returned.

- classes:

  character vector of class names to search for

- return_list:

  logical, if TRUE, return a list of results, otherwise data.frame with
  columns `process` and `region`

## Value

a list of named vectors, where each vector contains the regions
associated with a process. The names of the list elements are the
process names, and the values are the regions associated with each
process. If `return_list` is FALSE, the function returns a data frame
with two columns: "process" and "region", where each row represents a
process-region pair. The data frame is unique and sorted by process and
region.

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
#> Scenario 'EX' interpolated  (in memory, 42.2 Mb, 11.4s)

get_process_region(scen, process = "ECOA")
#> $ECOA
#>  [1] "R01" "R02" "R03" "R04" "R05" "R06" "R07" "R08" "R09" "R10" "R11" "R12"
#> 

# as a (process, region) table
head(get_process_region(scen, return_list = FALSE), 4)
#>    process region
#>     <char> <char>
#> 1: DEM_ELC    R01
#> 2: DEM_ELC    R02
#> 3: DEM_ELC    R03
#> 4: DEM_ELC    R04
# }
```
