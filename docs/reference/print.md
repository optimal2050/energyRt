# Print methods for the energyRt classes

Typing an object, or `print(x)`, prints a header and the table of each
slot that carries data: the columns in use, the first and last rows, and
below it the names of the unused columns. The numbers beside the name of
a slot are its rows and all its columns. The arguments show the whole
structure of the class and the default values, or print a tree or a
summary in place of the tables.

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
print(
  x,
  format = get_option("print_format"),
  full = FALSE,
  show_defaults = FALSE,
  n = .print_rows_default(full),
  topn = .print_topn_default(),
  ...
)

# S3 method for class 'storage'
print(
  x,
  format = get_option("print_format"),
  full = FALSE,
  show_defaults = FALSE,
  n = .print_rows_default(full),
  topn = .print_topn_default(),
  ...
)

# S3 method for class 'supply'
print(
  x,
  format = get_option("print_format"),
  full = FALSE,
  show_defaults = FALSE,
  n = .print_rows_default(full),
  topn = .print_topn_default(),
  ...
)

# S3 method for class 'demand'
print(
  x,
  format = get_option("print_format"),
  full = FALSE,
  show_defaults = FALSE,
  n = .print_rows_default(full),
  topn = .print_topn_default(),
  ...
)

# S3 method for class 'import'
print(
  x,
  format = get_option("print_format"),
  full = FALSE,
  show_defaults = FALSE,
  n = .print_rows_default(full),
  topn = .print_topn_default(),
  ...
)

# S3 method for class 'export'
print(
  x,
  format = get_option("print_format"),
  full = FALSE,
  show_defaults = FALSE,
  n = .print_rows_default(full),
  topn = .print_topn_default(),
  ...
)

# S3 method for class 'trade'
print(
  x,
  format = get_option("print_format"),
  full = FALSE,
  show_defaults = FALSE,
  n = .print_rows_default(full),
  topn = .print_topn_default(),
  ...
)

# S3 method for class 'weather'
print(
  x,
  format = get_option("print_format"),
  full = FALSE,
  show_defaults = FALSE,
  n = .print_rows_default(full),
  topn = .print_topn_default(),
  ...
)

# S3 method for class 'tax'
print(
  x,
  format = get_option("print_format"),
  full = FALSE,
  show_defaults = FALSE,
  n = .print_rows_default(full),
  topn = .print_topn_default(),
  ...
)

# S3 method for class 'subsidy'
print(
  x,
  format = get_option("print_format"),
  full = FALSE,
  show_defaults = FALSE,
  n = .print_rows_default(full),
  topn = .print_topn_default(),
  ...
)

# S3 method for class 'costs'
print(
  x,
  format = get_option("print_format"),
  full = FALSE,
  show_defaults = FALSE,
  n = .print_rows_default(full),
  topn = .print_topn_default(),
  ...
)

# S3 method for class 'horizon'
print(
  x,
  format = get_option("print_format"),
  full = FALSE,
  show_defaults = FALSE,
  n = .print_rows_default(full),
  topn = .print_topn_default(),
  ...
)

# S3 method for class 'commodity'
print(
  x,
  format = get_option("print_format"),
  full = FALSE,
  show_defaults = FALSE,
  n = .print_rows_default(full),
  topn = .print_topn_default(),
  ...
)

# S3 method for class 'constraint'
print(
  x,
  format = get_option("print_format"),
  full = FALSE,
  show_defaults = FALSE,
  n = .print_rows_default(full),
  topn = .print_topn_default(),
  ...
)

# S3 method for class 'summand'
print(
  x,
  format = get_option("print_format"),
  full = FALSE,
  show_defaults = FALSE,
  n = .print_rows_default(full),
  topn = .print_topn_default(),
  ...
)
```

## Arguments

- x:

  the object to print.

- ...:

  passed to the dispatched print method.

- format:

  how the slots are shown:

  - `"table"`: the table of each slot;

  - `"tree"`: the slots, their columns and the values, or the range, of
    each column, as a tree in the manner of
    [`lobstr::tree()`](https://lobstr.r-lib.org/reference/tree.html), in
    colour where the console has it;

  - `"summary"`: one entry per slot, with its rows, the sets its values
    apply to, and the values as a number or a range.

  The default is the option `print_format`, `"table"` unless set, which
  also decides what typing an object prints:
  `set_option("print_format", "tree")`, or
  `options(energyRt.print_format = "tree")` in `.Rprofile`.

- full:

  logical, show every slot, those without data included, and every
  column.

- show_defaults:

  logical, show the default values of the unused columns, in the slots
  shown.

- n:

  in the `"table"` format, a table with more rows than `n` is cut to its
  first and last rows; `Inf` prints every row. The default is
  `getOption("energyRt.print_rows")`, or 10, and at least 100 with
  `full = TRUE`.

- topn:

  number of rows at each end of a table that is cut. The default is
  `getOption("energyRt.print_topn")`, or 5.

## Details

`format`, `full`, `show_defaults`, `n` and `topn` are for the
declaration classes: commodity, technology, storage, supply, demand,
import, export, trade, weather, tax, subsidy, costs, constraint and
horizon. The output uses the width of the console, `getOption("width")`.

The defaults are those of the package, or the object's own where its
`defVal` slot sets one, marked `(set here)`. The `config` of a model can
replace a package default, which the object alone does not show.

## See also

[`object_tree()`](https://energyRt.org/reference/object_tree.md) for the
structure as an object.

## Examples

``` r
# the tables that carry data
tech <- newTechnology(
  "ECOAL",
  desc    = "Coal power plant",
  input   = data.frame(comm = "COA", unit = "MWh"),
  output  = data.frame(comm = "ELC", unit = "MWh"),
  units   = data.frame(capacity = "MW", activity = "MWh", currency = "kUSD"),
  ceff    = data.frame(comm = "COA", cinp2use = 0.4),
  invcost = data.frame(invcost = 2000),
  olife   = data.frame(olife = 30),
  cap2act = 8760
)
print(tech)
#> <technology> ECOAL
#> Coal power plant
#> MW / MWh / kUSD | cap2act 8760
#> 
#> input  [1 x 4]
#>    comm unit
#> 1:  COA  MWh
#> unused: group, combustion
#> 
#> output  [1 x 3]
#>    comm unit
#> 1:  ELC  MWh
#> unused: group
#> 
#> units  [1 x 4]
#>    capacity activity currency
#> 1:       MW      MWh     kUSD
#> unused: use
#> 
#> ceff  [1 x 16]
#>    comm cinp2use
#> 1:  COA      0.4
#> unused: vintage, cluster, region, year, timeslice, use2cact, cact2cout,
#>   cinp2ginp, grp.share.lo, grp.share.up, grp.share.fx, afc.lo, afc.up, afc.fx
#> 
#> invcost  [1 x 9]
#>    invcost
#> 1:    2000
#> unused: vintage, cluster, region, year, wacc, payback, eac, retcost
#> 
#> vintage  [1 x 6]
#>    olife
#> 1:    30
#> unused: vintage, region, cluster, start, end

# as a tree, and as a summary
print(tech, format = "tree")
#> <technology> ECOAL
#> ├─desc<chr>: "Coal power plant"
#> ├─input<table [1 x 4]>
#> │ ├─comm<chr>: "COA"
#> │ └─unit<chr>: "MWh"
#> ├─output<table [1 x 3]>
#> │ ├─comm<chr>: "ELC"
#> │ └─unit<chr>: "MWh"
#> ├─units<table [1 x 4]>
#> │ ├─capacity<chr>: "MW"
#> │ ├─activity<chr>: "MWh"
#> │ └─currency<chr>: "kUSD"
#> ├─cap2act<num>: 8760
#> ├─ceff<table [1 x 16]>
#> │ ├─comm<chr>: "COA"
#> │ └─cinp2use<num>: 0.4
#> ├─invcost<table [1 x 9]>
#> │ └─invcost<num>: 2000
#> └─vintage<table [1 x 6]>
#>   └─olife<num>: 30
print(tech, format = "summary")
#> <technology> ECOAL
#> Coal power plant
#> MW / MWh / kUSD | cap2act 8760
#> 
#> slot     rows  applies to  values
#> -------  ----  ----------  ------------
#> input       1  COA         unit MWh
#> output      1  ELC         unit MWh
#> ceff        1  COA         cinp2use 0.4
#> invcost     1              invcost 2000
#> vintage     1              olife 30

# the format of every object printed from here on
old <- set_option("print_format", "tree")
tech
#> <technology> ECOAL
#> ├─desc<chr>: "Coal power plant"
#> ├─input<table [1 x 4]>
#> │ ├─comm<chr>: "COA"
#> │ └─unit<chr>: "MWh"
#> ├─output<table [1 x 3]>
#> │ ├─comm<chr>: "ELC"
#> │ └─unit<chr>: "MWh"
#> ├─units<table [1 x 4]>
#> │ ├─capacity<chr>: "MW"
#> │ ├─activity<chr>: "MWh"
#> │ └─currency<chr>: "kUSD"
#> ├─cap2act<num>: 8760
#> ├─ceff<table [1 x 16]>
#> │ ├─comm<chr>: "COA"
#> │ └─cinp2use<num>: 0.4
#> ├─invcost<table [1 x 9]>
#> │ └─invcost<num>: 2000
#> └─vintage<table [1 x 6]>
#>   └─olife<num>: 30
set_option("print_format", "table")

# every slot and column of the class, with the default values
print(tech, full = TRUE, show_defaults = TRUE)
#> <technology> ECOAL
#> Coal power plant
#> MW / MWh / kUSD | cap2act 8760
#> name: ECOAL
#> desc: Coal power plant
#> cap2act: 8760 (default: 1)
#> optimizeRetirement: FALSE
#> fullYear: TRUE
#> timeframe: (empty)
#> geoframe: (empty)
#> region: (empty)
#> misc: (empty)
#> 
#> input  [1 x 4]
#>    comm unit group combustion
#> 1:  COA  MWh  <NA>         NA
#> defaults: combustion 0
#> 
#> output  [1 x 3]
#>    comm unit group
#> 1:  ELC  MWh  <NA>
#> 
#> aux  [0 x 2]
#> unused: acomm, unit
#> 
#> units  [1 x 4]
#>    capacity  use activity currency
#> 1:       MW <NA>      MWh     kUSD
#> 
#> group  [0 x 3]
#> unused: group, desc, unit
#> 
#> geff  [0 x 7]
#> unused: vintage, cluster, region, year, timeslice, group, ginp2use
#> defaults: ginp2use 1
#> 
#> ceff  [1 x 16]
#>    vintage cluster region year timeslice comm cinp2use use2cact cact2cout
#> 1:    <NA>    <NA>   <NA>   NA      <NA>  COA      0.4       NA        NA
#>    cinp2ginp grp.share.lo grp.share.up grp.share.fx afc.lo afc.up afc.fx
#> 1:        NA           NA           NA           NA     NA     NA     NA
#> defaults: use2cact 1, cact2cout 1, cinp2ginp 1, grp.share.lo 0,
#>   grp.share.up 1, afc.lo 0, afc.up Inf
#> 
#> aeff  [0 x 21]
#> unused: vintage, cluster, acomm, comm, region, year, timeslice, cinp2ainp,
#>   cinp2aout, cout2ainp, cout2aout, act2ainp, act2aout, cap2ainp, cap2aout,
#>   ncap2ainp, ncap2aout, pho2ainp, pho2aout, ret2ainp, ret2aout
#> defaults: cinp2ainp 0, cinp2aout 0, cout2ainp 0, cout2aout 0, act2ainp 0,
#>   act2aout 0, cap2ainp 0, cap2aout 0, ncap2ainp 0, ncap2aout 0, pho2ainp 0,
#>   pho2aout 0, ret2ainp 0, ret2aout 0
#> 
#> af  [0 x 10]
#> unused: vintage, cluster, region, year, timeslice, af.lo, af.up, af.fx,
#>   rampup, rampdown
#> defaults: af.lo 0, af.up 1, rampup Inf, rampdown Inf
#> 
#> afs  [0 x 8]
#> unused: vintage, cluster, region, year, timeslice, afs.lo, afs.up, afs.fx
#> defaults: afs.lo 0, afs.up Inf
#> 
#> weather  [0 x 21]
#> unused: vintage, cluster, weather, unit, transform, comm, group, wafc.lo,
#>   wafc.up, wafc.fx, waf.lo, waf.up, waf.fx, wafs.lo, wafs.up, wafs.fx,
#>   wcinp2use, wuse2cact, wcact2cout, wcinp2ginp, wginp2use
#> defaults: wafc.lo 1, wafc.up 1, waf.lo 1, waf.up 1, wafs.lo 1, wafs.up 1,
#>   wcinp2use 1, wuse2cact 1, wcact2cout 1, wcinp2ginp 1, wginp2use 1
#> 
#> fixom  [0 x 5]
#> unused: vintage, cluster, region, year, fixom
#> defaults: fixom 0
#> 
#> varom  [0 x 10]
#> unused: vintage, cluster, region, year, timeslice, comm, acomm, varom, cvarom,
#>   avarom
#> defaults: varom 0, cvarom 0, avarom 0
#> 
#> invcost  [1 x 9]
#>    vintage cluster region year invcost wacc payback eac retcost
#> 1:    <NA>    <NA>   <NA>   NA    2000   NA      NA  NA      NA
#> defaults: wacc 0, payback 0, eac 0, retcost 0
#> 
#> cluster  [0 x 8]
#> unused: cluster, desc, region, cap.share.fx, act.share.lo, act.share.up,
#>   act.share.fx, order
#> 
#> vintage  [1 x 6]
#>    vintage region cluster start end olife
#> 1:    <NA>   <NA>    <NA>    NA  NA    30
#> 
#> capacity  [0 x 14]
#> unused: vintage, cluster, region, year, stock, cap.lo, cap.up, cap.fx,
#>   ncap.lo, ncap.up, ncap.fx, ret.lo, ret.up, ret.fx
#> defaults: stock 0, cap.lo 0, cap.up Inf, ncap.lo 0, ncap.up Inf, ret.lo 0,
#>   ret.up Inf
#> 
#> defVal  (empty)
#> 
#> interpolation  (empty)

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
