# Print methods for the energyRt classes

Print methods for the energyRt classes

## Usage

``` r
# S4 method for class 'modelData'
print(x, ...)

print(x, ...)

# S3 method for class 'model'
print(x, ...)

# S3 method for class 'scenario'
print(x, ...)

# S3 method for class 'config'
print(x, ...)

# S3 method for class 'technology'
print(x, n = .print_rows_default(), topn = .print_topn_default(), ...)

# S3 method for class 'storage'
print(x, n = .print_rows_default(), topn = .print_topn_default(), ...)

# S3 method for class 'supply'
print(x, n = .print_rows_default(), topn = .print_topn_default(), ...)

# S3 method for class 'demand'
print(x, n = .print_rows_default(), topn = .print_topn_default(), ...)

# S3 method for class 'import'
print(x, n = .print_rows_default(), topn = .print_topn_default(), ...)

# S3 method for class 'export'
print(x, n = .print_rows_default(), topn = .print_topn_default(), ...)

# S3 method for class 'trade'
print(x, n = .print_rows_default(), topn = .print_topn_default(), ...)

# S3 method for class 'weather'
print(x, n = .print_rows_default(), topn = .print_topn_default(), ...)

# S3 method for class 'tax'
print(x, n = .print_rows_default(), topn = .print_topn_default(), ...)

# S3 method for class 'subsidy'
print(x, n = .print_rows_default(), topn = .print_topn_default(), ...)

# S3 method for class 'costs'
print(x, n = .print_rows_default(), topn = .print_topn_default(), ...)

# S3 method for class 'horizon'
print(x, n = .print_rows_default(), topn = .print_topn_default(), ...)
```

## Arguments

- x:

  the object to print.

- ...:

  passed to the dispatched print method.

## Examples

``` r
# every class prints a summary of what it carries, not its slots
tech <- newTechnology(
  "ECOAL",
  desc    = "Coal power plant",
  input   = data.frame(comm = "COA", unit = "MMBtu"),
  output  = data.frame(comm = "ELC", unit = "MWh"),
  ceff    = data.frame(comm = "COA", cinp2use = 0.4),
  invcost = data.frame(invcost = 2000),
  olife   = data.frame(olife = 30),
  cap2act = 8760
)
print(tech)
#> <technology> ECOAL -- Coal power plant
#>   cap2act 8760
#> 
#> input  [1 x 2, 2 empty columns hidden]
#>    comm  unit
#> 1:  COA MMBtu
#> 
#> output  [1 x 2, 1 empty column hidden]
#>    comm unit
#> 1:  ELC  MWh
#> 
#> ceff  [1 x 2, 14 empty columns hidden]
#>    comm cinp2use
#> 1:  COA      0.4
#> 
#> invcost  [1 x 1, 8 empty columns hidden]
#>    invcost
#> 1:    2000
#> 
#> vintage  [1 x 1, 5 empty columns hidden]
#>    olife
#> 1:    30

# a model lists its data, calendar, regions and horizon
topia_elc <- topia$modules$electricity
mod <- newModel("TOPIA", data = topia_elc$repo,
                calendar = topia$modules$calendars$d365_h24_1dps,
                region = topia_elc$regions,
                horizon = topia$modules$horizons$BY2025_50_by10)
mod <- setGeoscale(mod, topia_elc$geoscale)
print(mod)
#> Name:  TOPIA 

# the configuration object behind it
print(mod@config)
#> 
#>  defVal 
#> data frame with 0 columns and 1 row
#> 
#> 
#>  interpolation 
#> data frame with 0 columns and 1 row
#> 
```
