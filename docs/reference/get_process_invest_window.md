# Start and end years for process by region

Start and end years for process by region

## Usage

``` r
get_process_invest_window(object, process = NULL, classes = NULL)
```

## Arguments

- object:

  scenario object

- process:

  character vector of process names, if not provided,

- classes:

  character vector of class names to search for

## Value

data frame with columns `process`, `region`, `start`, `end`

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

# the years a process may be invested in, by region
get_process_invest_window(scen, process = c("ECOA", "EWIN"))
#>     process region start   end
#>      <char> <char> <int> <int>
#>  1:    ECOA    R01  2010  2030
#>  2:    ECOA    R02  2010  2030
#>  3:    ECOA    R03  2010  2030
#>  4:    ECOA    R04  2010  2030
#>  5:    ECOA    R05  2010  2030
#>  6:    ECOA    R06  2010  2030
#>  7:    ECOA    R07  2010  2030
#>  8:    ECOA    R08  2010  2030
#>  9:    ECOA    R09  2010  2030
#> 10:    ECOA    R10  2010  2030
#> 11:    ECOA    R11  2010  2030
#> 12:    ECOA    R12  2010  2030
#> 13:    EWIN   <NA>  2015  2020
#> 14:    EWIN   <NA>  2015  2040
#> 15:    EWIN   <NA>  2015  2050
#> 16:    EWIN   <NA>  2030  2020
#> 17:    EWIN   <NA>  2030  2040
#> 18:    EWIN   <NA>  2030  2050
#> 19:    EWIN   <NA>  2045  2020
#> 20:    EWIN   <NA>  2045  2040
#> 21:    EWIN   <NA>  2045  2050
#>     process region start   end
#>      <char> <char> <int> <int>
# }
```
