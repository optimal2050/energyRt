# The structure of an energyRt object

Every slot of an object, including the empty ones, with its type, its
extent and what it holds – a map of what the class can carry and what
this instance does. No rows are printed, whatever the object's size.

## Usage

``` r
object_tree(object, empty = TRUE, ...)
```

## Arguments

- object:

  an energyRt object.

- empty:

  logical, show the slots that carry nothing. `TRUE` by default: the
  empty slots are what tell a reader what the class accepts.

- ...:

  unused, for the generic.

## Value

A character vector of class `en_tree`, printed one line per slot.

## Details

[`print()`](https://energyRt.org/reference/print.md) is the view for
reading: `print(x)` shows the tables that carry data,
`print(x, full = TRUE)` every slot and column and
`print(x, format = "tree")` a tree of what the object holds.
`object_tree(x)` returns the structure as a character vector, with the
columns nested under their slot.

The layout follows
[`timescales::calendar_tree()`](https://optimal2050.github.io/timescales/r/reference/calendar_tree.html)
and
[`geoscales::geoscale_tree()`](https://optimal2050.github.io/geoscales/r/reference/geoscale_tree.html),
so the three packages read alike.

## Examples

``` r
tech <- newTechnology("ECOAL", input = data.frame(comm = "COA"),
                      output = data.frame(comm = "ELC"))
object_tree(tech)
#> <technology> ECOAL
#> ├─ name               chr [1]                ECOAL
#> ├─ desc               chr [1]                
#> ├─ input              data.frame [1 x 4]     
#> │  └─ comm dim   COA
#> ├─ output             data.frame [1 x 3]     
#> │  └─ comm dim   ELC
#> ├─ aux                data.frame [0 x 2]     empty: acomm, unit
#> ├─ units              data.frame [0 x 4]     empty: capacity, use, activity, currency
#> ├─ group              data.frame [0 x 3]     empty: group, desc, unit
#> ├─ cap2act            num [1]                1
#> ├─ geff               data.frame [0 x 7]     empty: vintage, cluster, region, year, timeslice, …
#> ├─ ceff               data.frame [0 x 16]    empty: vintage, cluster, region, year, timeslice, …
#> ├─ aeff               data.frame [0 x 21]    empty: vintage, cluster, acomm, comm, region, …
#> ├─ af                 data.frame [0 x 10]    empty: vintage, cluster, region, year, timeslice, …
#> ├─ afs                data.frame [0 x 8]     empty: vintage, cluster, region, year, timeslice, …
#> ├─ weather            data.frame [0 x 21]    empty: vintage, cluster, weather, unit, transform, …
#> ├─ fixom              data.frame [0 x 5]     empty: vintage, cluster, region, year, fixom
#> ├─ varom              data.frame [0 x 10]    empty: vintage, cluster, region, year, timeslice, …
#> ├─ invcost            data.frame [0 x 9]     empty: vintage, cluster, region, year, invcost, …
#> ├─ cluster            data.frame [0 x 8]     empty: cluster, desc, region, cap.share.fx, act.share.lo, …
#> ├─ vintage            data.frame [0 x 6]     empty: vintage, region, cluster, start, end, …
#> ├─ capacity           data.frame [0 x 14]    empty: vintage, cluster, region, year, stock, …
#> ├─ optimizeRetirement lgl [1]                FALSE
#> ├─ fullYear           lgl [1]                TRUE
#> ├─ timeframe          chr [0]                
#> ├─ geoframe           chr [0]                
#> ├─ region             chr [0]                
#> ├─ defVal             data.frame [1 x 0]     
#> ├─ interpolation      data.frame [1 x 0]     
#> └─ misc               list [0]               
object_tree(tech, empty = FALSE)
#> <technology> ECOAL
#> ├─ name               chr [1]                ECOAL
#> ├─ desc               chr [1]                
#> ├─ input              data.frame [1 x 4]     
#> │  └─ comm dim   COA
#> ├─ output             data.frame [1 x 3]     
#> │  └─ comm dim   ELC
#> ├─ cap2act            num [1]                1
#> ├─ optimizeRetirement lgl [1]                FALSE
#> └─ fullYear           lgl [1]                TRUE
```
