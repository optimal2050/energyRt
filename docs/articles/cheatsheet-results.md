# Cheat sheet: Results

Reading a solved scenario:
[`getData()`](https://energyRt.org/reference/getData.html) and its
filters, aggregation on the way out, mixes, variants and scenario
comparison

[PDF, A4, 2
pages](https://energyRt.org/cheatsheets/energyRt-cheatsheet-results.pdf)
· energyRt 0.91.5.9015 (dev) · 2026-11-29

One call, one table

``` r
getData(CO2CAP, name = "vTechOut",
        comm = "ELC", year = 2040,
        merge = TRUE)
```

``` out
# A tibble: 1,185 × 12
   scenario name    tech  comm  region  year time…¹  value class
   <chr>    <chr>   <chr> <chr> <chr>  <int> <chr>   <dbl> <chr>
 1 CO2CAP   vTechO… EBIO  ELC   R04     2040 d015_… 0.0634 <NA> 
 2 CO2CAP   vTechO… EBIO  ELC   R04     2040 d015_… 0.0634 <NA> 
 3 CO2CAP   vTechO… EBIO  ELC   R04     2040 d015_… 0.0634 <NA> 
 4 CO2CAP   vTechO… EBIO  ELC   R04     2040 d015_… 0.0634 <NA> 
 5 CO2CAP   vTechO… EBIO  ELC   R04     2040 d015_… 0.0634 <NA> 
 6 CO2CAP   vTechO… EBIO  ELC   R04     2040 d015_… 0.0634 <NA> 
…
```

One row per index: process, commodity, region, year, timeslice. Values
in model units, per occurrence of the slice: here GWh in one hour of a
sampled day.

The scenarios on this sheet: TOPIA zone Z3, one real day per season,
milestones 2030/2040/2050, solved without (`BASE`) and with the shipped
CO2 cap (`CO2CAP`).

Filters

|  |  |
|----|----|
| `comm = "ELC"` | values of a set: `region`, `year`, `tech`, `comm`, `timeslice`, ... |
| `tech_ = "^ESOL"` | a trailing `_` makes it a regular expression |
| `name_ = "^vEms"` | parameters and variables by pattern |
| `parameters = FALSE` | variables only (and `variables = FALSE`) |
| `merge = TRUE` | one table; `FALSE` (default) gives a named list, one per name |
| `process = TRUE` | `tech`, `stg`, `trade`, `sup` ... renamed `process`, so classes stack |

``` r
names(getData(CO2CAP, comm = "CO2",
              parameters = FALSE))
```

``` out
[1] "vBalance"     "vEmsFuelTot"  "vOutTot"     
[4] "vTechEmsFuel"
```

Without `name`: everything that touches CO2.

Aggregate on the way out

``` r
getData(CO2CAP, name = "vTechOut",
  tech = "EBIO", comm = "ELC",
  timeframe = "lowest",
  geoframe = "coarsest", merge = TRUE)
```

``` out
# A tibble: 3 × 8
  scenario name     tech  comm  region  year timeslice value
  <chr>    <chr>    <chr> <chr> <chr>  <int> <chr>     <dbl>
1 CO2CAP   vTechOut EBIO  ELC   TOPIA   2030 ANNUAL    1065.
2 CO2CAP   vTechOut EBIO  ELC   TOPIA   2040 ANNUAL    1065.
…
```

|  |  |
|----|----|
| `timeframe =` | `"highest"` as stored (default); `"lowest"` sums to `ANNUAL`; or a level: `"YDAY"` |
| `geoframe =` | `"finest"` (default), `"coarsest"`, or a level: `"zone"`; trade counts only where it crosses the new border |
| `apply_weights` | × how often the slice occurs in its year: a sampled day stands for ~91 |
| `apply_period_length` | × years the milestone stands for; flows and costs, never capacity |

Levels (`vStorageLevel`) are not summed: they take the closing value.

Variants are columns

``` r
getData(CO2CAP, name = "vTechCap",
  tech_ = "^ESOL", year = 2050,
  merge = TRUE) |>
  select(base, vintage, cluster,
         region, value)
```

``` out
# A tibble: 6 × 5
  base  vintage cluster region value
  <chr> <chr>   <chr>   <chr>  <dbl>
1 ESOL  2030    FL      R05    3.85 
2 ESOL  2030    TH      R05    4.30 
3 ESOL  2030    TH      R06    4.74 
4 ESOL  2045    FL      R04    1.03 
5 ESOL  2045    FL      R05    0.763
…
```

A vintaged or clustered process reports per variant; `base`, `vintage`
and `cluster` say which. `variants = FALSE` drops them.

``` r
variantSummary(CO2CAP, name = "vTechCap",
               by = "base") |>
  filter(year == 2050)
```

``` out
  base region year n    total     mean
1 ESOL    R04 2050 1 1.033865 1.033865
2 ESOL    R05 2050 3 8.903742 2.967914
3 ESOL    R06 2050 2 5.881988 2.940994
…
```

Totals and spread over the variants of each base.

Several scenarios

``` r
getData(list(BASE, CO2CAP),
        name = "vEmsFuelTot",
        merge = TRUE) |>
  summarise(total = sum(value),
            .by = c(scenario, year))
```

``` out
# A tibble: 6 × 3
  scenario  year  total
  <chr>    <int>  <dbl>
1 BASE      2030 22242.
2 BASE      2040 15932.
3 BASE      2050  8924.
4 CO2CAP    2030 13500 
…
```

A list stacks the scenarios under a `scenario` column.

[`compare_scenarios`](https://energyRt.org/reference/compare_scenarios.html)`(object, runs, base, tol_rel, top_n, …)`

Status, objective and every variable against the first scenario.

``` r
cmp <- compare_scenarios(list(BASE, CO2CAP))
cmp$overview[, c("scenario", "objective",
                 "obj_rel")]
```

``` out
  scenario objective    obj_rel
1     BASE  56614.33 0.00000000
2   CO2CAP  58411.59 0.03174582
```

``` r
cmp$top[1:3, c("variable", "where", "diff")]
```

``` out
     variable                         where
1 vEmsFuelTot comm=CO2 region=R06 year=2030
2 vEmsFuelTot comm=CO2 region=R06 year=2040
3 vEmsFuelTot comm=CO2 region=R04 year=2030
…
```

The largest differences, located. `autoplot(cmp)` and `report(cmp)` draw
them.

Mixes, ready to plot

[`getMix`](https://energyRt.org/reference/getMix.html)`(object, type, comm, region, year, timeslice, by, drop_small, top_n)`

A tidy generation, capacity, new-capacity or fuel mix -- what
[`autoplot()`](https://energyRt.org/reference/reexports.html) draws.

``` r
getMix(CO2CAP, type = "generation",
       region = "R05", year = 2050) |>
  select(process, flow, value)
```

``` out
           process        flow      value
1             EBIO  generation  1108.5947
2             ECOA  generation   657.0000
3             EGAS  generation  1314.0000
4             EHYD  generation 19053.0000
5             ESOL  generation 14820.6079
6          STG_ELC storage-out  3928.1936
7          STG_ELC  storage-in -4352.5691
8           demand      demand   306.8493
…
```

Storage charging is negative; `demand` closes the balance.

Find what is there

[`findData`](https://energyRt.org/reference/findData.html)`(object, dataType, …)`

Every parameter or variable with its dimensions and row count.

``` r
get_variable(CO2CAP, "vObjective")
```

``` out
      value
      <num>
1: 58411.59
```

One variable as stored: no filters, no labels -- the fastest read.

``` r
getData(CO2CAP, name = "pDemand",
        region = "R05", merge = TRUE)
```

``` out
# A tibble: 288 × 8
   scenario name    dem     comm  region  year
   <chr>    <chr>   <chr>   <chr> <chr>  <int>
 1 CO2CAP   pDemand DEM_ELC ELC   R05     2030
…
```

Parameters come out the same way: what the solver was given.
`sets = TRUE`, `maps = TRUE` add the rest.

The variables

|                  |                                   |       |
|------------------|-----------------------------------|-------|
| `vEmsFuelTot`    | emissions from fuel use           | cryt  |
| `vBalance`       | commodity balance (surplus)       | cryt  |
| `vTotalCost`     | total cost by region and year     | ry    |
| `vObjective`     | objective: total discounted cost  |       |
| `vTechNewCap`    | new capacity                      | ry    |
| `vTechCap`       | installed capacity                | ry    |
| `vTechAct`       | activity                          | ryt   |
| `vTechInp`       | input of a commodity              | cryt  |
| `vTechOut`       | output of a commodity             | cryt  |
| `vSupOut`        | supply used                       | cryt  |
| `vDemInp`        | demand met                        | cryt  |
| `vDummyImport`   | balance slack (debug)             | cryt  |
| `vStorageInp`    | charge                            | cryt  |
| `vStorageOut`    | discharge                         | cryt  |
| `vStorageLevel`  | stored energy (a level)           | cryt  |
| `vStorageOutCap` | discharge capacity                | ry    |
| `vTradeIr`       | flow on a route, at the sender    | crryt |
| `vExportRow`     | export to the rest of the world   | cryt  |
| `vImportRow`     | import from the rest of the world | cryt  |
| `vTradeCap`      | route capacity                    | y     |

Dimensions: **r** region, **y** year, **t** timeslice, **c** commodity.
Cost variables: `vTechInv`, `vTechEac`, `vTechFixom`, `vTechVarom`,
`vSupCost`, `vTaxCost` and their storage and trade twins. Parameters
start with `p`, maps with `m`.

Recipes

``` r
getData(CO2CAP, name = "vTechOut",
  comm = "ELC", apply_weights = TRUE,
  merge = TRUE) |>
  mutate(tech = coalesce(base, tech)) |>
  summarise(GWh = sum(value),
            .by = c(tech, year)) |>
  arrange(year, desc(GWh))
```

``` out
# A tibble: 21 × 3
   tech   year    GWh
   <chr> <int>  <dbl>
 1 ENUC   2030 32855.
 2 ESOL   2030 21349.
 3 EHYD   2030 19053 
…
```

Annual generation by technology: per-slice values × slice weight,
summed; variants rolled up to their `base`.

``` r
out <- getData(CO2CAP, name = "vTechOut",
  tech_ = "^EWIN", year = 2050,
  timeframe = "lowest", merge = TRUE)
cap <- getData(CO2CAP, name = "vTechCap",
  tech_ = "^EWIN", year = 2050,
  merge = TRUE)
sum(out$value) / sum(cap$value) / 8760
```

``` out
[1] 0.2837396
```

The wind capacity factor in 2050: output over capacity × `cap2act` (8760
GWh per GW-year).

Inputs, before solving

``` r
getData(mod, name = "invcost",
        class = "technology",
        interpolate = TRUE,
        years = c(2030, 2050),
        merge = TRUE) |>
  select(tech, vintage, year, value)
```

``` out
# A tibble: 36 × 4
   tech  vintage  year value
   <chr> <chr>   <dbl> <dbl>
 1 ECOA  <NA>     2030  2000
 2 ECOA  <NA>     2050  2000
 3 ECOA  <NA>     2030    25
 4 ECOA  <NA>     2050    25
…
```

The same call on a model, repository or single object reads the declared
data; `interpolate = TRUE` fills the years as the model will.

Plot it yourself

![Hourly generation by process in R05 on a July day of
2050](data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAABvIAAAO6CAMAAAB64DBJAAAAIGNIUk0AAHomAACAhAAA+gAAAIDoAAB1MAAA6mAAADqYAAAXcJy6UTwAAAK7UExURf///+np6d3d3dvb29zc3Obm5oODgzMzM2xsbHx8fPT09Orq6uHh4ePj4/Hx8fPz8+vr6/Dw8O7u7uLi4pGRkYGBge3t7fz8/P7+/vb29vv7+/X19fn5+ezs7JeXl6OlAH5+fvj4+Pf39/Ly8pSUlGtra3l5eY2NjWhoaH9/f3p6eo6OjgC/ffh2bQUFBZubm6WlpU1NTRgYGAYGBiIiIllZWaqqqrCwsPr6+piYmDc3NwgICG1tbcXFxf39/c7OzkZGRhQUFE9PT4iIiNnZ2c/Pz4SEhEBAQBwcHOTk5IuLixYWFktLS4WFhdbW1k5OThAQEHFxcQAAAJmZmczMzAMDA6+vrygoKMTExLS0tCcnJ9DQ0LW1tRsbG1xcXNXV1S0tLSQkJODg4GlpacHBwUhISDAwMB4eHnZ2dhEREXh4eAICAjExMaurq9jY2FJSUlpaWre3t1RUVKenp56entHR0d7e3svLy5KSkmJiYlVVVSEhIc3NzXV1ddPT06ioqD09PW5ubg0NDTs7O6Ojo9ra2r6+vmVlZaCgoIaGhsDAwAoKCsnJycLCwhMTE8rKyjo6OsPDw7a2tnJycj4+Pr29vX19fbGxsbm5ucfHx0dHR7+/v+jo6GFhYYyMjCUlJZqaml5eXq6uroqKiisrK9fX10NDQ6ysrHt7e5WVlTQ0NLOzs9LS0lFRUefn5wsLC+Xl5WZmZkFBQURERHd3d7q6uioqKlZWVsbGxh8fH6KiopycnGRkZHNzc5OTk7u7u2BgYC4uLt/f352dncjIyA4ODoeHh0pKSlBQUBkZGe/v77i4uFhYWJCQkFNTU4CAgJaWlldXV1tbW5+fn4+Pj7KysqSkpKGhoTk5Oaampry8vGpqaqmpqdTU1IKCggCw9l1dXTY2NnBwcG9vb+dr82dnZ62trUlJSUxMTEC4UtIAAAABYktHRACIBR1IAAAACXBIWXMAAC4jAAAuIwF4pT92AAAAB3RJTUUH6gsdEhYRxyLOLAAAXSVJREFUeNrt3YmfHFWh8P0CCQNhyYSETGeS+DgEhcD7jBYBGQkMEIIQgiwHh00gLMpiIvsiu4bdIEEUr0hAkcWNEEQvoIiyKkQU0Su43kfvfe/7vn/Ge6qrl+rqPj11cur0OVX1+34+mqrqnuqupc+PnuklCAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA1bbNtnl4XySXNU1ru0Hd0CA3apB7b4D7b7tB3RAHymyjbB6oGa6HOCBp+yEAsGUH10MckETyANhD8uCV7Yd2nGlup5133nmXHNaTwa477zxrMLckt2nn4cHc1DY7bzOYGxqONmowNzVr551nD+aWdpHbtNNgbmp45xmDuaHdogO162Bua87Ou1lb91ySB79sP7R7DmuZOTw8PG8wd3hkeLg2mFuS2zQ8fzA3NWt41mBuaH60UYO5qdrw8Ohgbmme3KaZg7mpBcOzB3NDC6MDNTKY21o0vNDaut9P8uAXkqdE8oyQPBMkD7CC5CmRPCMkzwTJA6wgeUokzwjJM0HyACtInhLJM0LyTJA8wAqSp0TyjJA8EyQPsILkKZE8IyTPBMkDrCB5SiTPCMkzQfIAK0ieEskzQvJMkDzACpKnRPKMkDwTJA+wguQpkTwjJM8EyQOsIHlKJM8IyTNB8gArSJ4SyTNC8kyQPMAKkqdE8oyQPBMkD7CC5CmRPCMkzwTJA6wgeUokzwjJM0HyACtInhLJM0LyTJA8wAqSp0TyjJA8EyQPsILkKZE8IyTPBMkDrCB5SiTPCMkzQfIAK0ieEskzQvJMkDzACpKnRPKMkDwTJA+wguQpkTwjJM8EyQOsIHlKJM8IyTNB8gArSJ4SyTNC8kyQPMAKkqdE8oyQPBMkD7CC5CmRPCMkzwTJA6wgeUokzwjJM0HyACtInhLJM0LyTJA8wAqSp0TyjJA8EyQPsILkKZE8IyTPBMkDrCB5SiTPCMkzQfIAK0ieEskzQvJMkDzACpKnRPKMkDwTJA+wguQpeZq8/5Vd9w+TPDMkTxPJg2dInhLJM0LyTJA8wAqSp0TyjJA8EyQPsILkKZE8IyTPBMkDrCB5SiTPCMkzQfIAK0ieEskzQvJMkDzACpKnRPKMkDwTJA+wguQpkTwjJM8EyQOsIHlKxU+eSRyNkTwTJA+wguQpkTwjJM8EyQOsIHlKJM8IyTNB8gArSJ4SyTNC8kyQPMAKkqdE8oyQPBMkD7CC5CmRPCMkzwTJA6wgeUokzwjJM0HyACtInhLJM0LyTJA8wAqSp0TyjJA8EyQPsILkKZE8IyTPBMkDrCB5SiTPCMkzQfIAK0ieEskzQvJMkDzACpKnRPKMkDwTJA+wguQpkTwjJM8EyQOsIHlKJM8IyTNB8gArSJ4SyTNC8kyQPMAKkqdE8oyQPBMkD7CC5CmRPCMkzwTJA6wgeUokzwjJM0HyACtInhLJM0LyTJA8wAqSp0TyjJA8EyQPsILkKZE8IyTPBMkDrCB5SiTPCMkzQfIAK0ieEskzQvJMkDzACpKnRPKMkDwTJA+wguQpkTwjJM8EyQOsIHlKJM8IyTNB8gArSJ4SyTNC8kyQPMAKkqdE8oyQPBMkD7CC5CmRPCMkzwTJA6wgeUoDTZ6VkJG8vJE8TSQPniF5SiTPCMkzQfIAK0ieEskzQvJMkDzACpKnRPKMkDwTJA+wguQpkTwjJM8EyQOsIHlKJM8IyTNB8gArSJ4SyTNC8kyQPMAKkqdE8oyQPBMkD7CC5CmRPCMkzwTJA6wgeUokzwjJM0HyACtInlKVkmehjiTPBMkDrCB5SiSP5KWRPE0kD54heUokj+SlkTxNJA+eIXlKJI/kpZE8TSQPniF5SiSP5KWRPE0kD54heUokj+SlkTxNJA+eIXlKJI/kpZE8TSQPniF5SiTPEMnbeiQPsILkKZE8kpdG8jSRPHiG5CmRPJKXRvI0kTx4huQpkTySl0byNJE8eIbkKZE8kpdG8jSRPHiG5CmRPJKXRvI0kTx4huQpkTySl0byNJE8eIbkKZE8kpdG8jSRPHiG5CmRPJKXRvI0kTx4huQpkTySl0byNJE8eIbkKZE8kpdG8jSRPHiG5CmRPJKXRvI0kTx4huQpkTySl0byNJE8eIbkKZE8kpdG8jSRPHiG5CmRPJKXRvI0kTx4ZvehD4yZ21U+PhflsJ4M5g8P7zGYW4oGncWDuanZ5UzegsHsvUXyQO06mJvadXi3wdzQzPp/cA3mtuR/MFhb955DH3Q9xAFJHxj60DDcc50nK8lD5e01tLfrIQ5IWjK0zzxz0X9nD+ewniwGeEPyqetgbmpROZM3oL030ANVwrPP5g3tS/LgF/6WpxQNOvwtzyR5/C1vq/G3PMAKkqdE8kheGsnTRPLgGZKnRPJIXhrJ00Ty4BmSp0TySF4aydNE8uAZkqdE8kheGsnTRPLgGZKnRPJIXhrJ00Ty4BmSp0TySF4aydNE8uAZkqdE8kheGsnTRPLgGZKnRPJIXhrJ00Ty4BmSp0TyBsdo75E8MyQPFULylEgeyUsjeZpIHjxD8pRIHslLI3maSB48Q/KUSB7JSyN5mkgePEPylEgeyUsjeZpIHjxD8pRIHslLI3maSB48Q/KUSB7JSyN5mkgePEPylEgeyUsjeZpIHjxD8pRIHslLI3maSB48Q/KUSB7JSyN5mkgePEPylEgeyUsjeZpIHjxD8pRIHslLI3maSB48Q/KUSB7JSyN5mkgePEPylEgeyUsjeZpIHjxD8pRIHslLI3maSB48Q/KUSB7JSyN5mkgePEPylEgeyUsjeZpIHjxD8pRIHslLI3maSB48Q/KUSB7JSyN5mkgePEPylEgeyUsjeZpIHjxD8pRIHslLI3maSB48Q/KUSB7JSyN5mkgePEPylEgeyUsjeZpIHjxD8pRIHslLI3maSB48Q/KUSB7JSyN5mkgePEPylEgeyUsjeZpIHjxD8pRIHslLI3maSB48Q/KUzJPnOiTFYbSbSZ4ZkocKIXlKJG9wjHYzyTND8lAhJE+J5A2O0W4meWZIHiqE5CmRvMEx2s0kzwzJQ4WQPCWSNzhGu5nkmSF5qBCSp0TyBsdoN5M8MyQPFULylEje4BjtZpJnhuShQkieEsnzUY/dTPLMkDxUCMlTInk+6rGbSZ4ZkocKIXlKJM9HPXYzyTND8lAhJE+J5Pmox24meWZIHiqE5CmRPB/12M0kzwzJQ4WQPCWS56Meu5nkmSF5qBCSp0TyfNRjN5M8MyQPFULylEiej3rsZpJnhuShQkieEsnzUY/dTPLMkDxUCMlTInk+6rGbSZ4ZkocKIXlKJM9HPXYzyTND8lAhJE+J5Pmox24meWZIHiqE5CmRPB/12M0kzwzJQ4WQPCWS56Meu5nkmSF5qBCSp0TyfNRjN5M8MyQPFULylEiej3rsZpJnhuShQkieEsnzUY/dTPLMkDxUCMlTInk+6rGbSZ4ZkocKIXlKJM9HPXYzyTND8lAhJE+J5Pmox24meWZIHiqE5CmRPB/12M0kzwzJQ4WQPCWS56Meu5nkmSF5qBCSp0TyfNRjN5M8MyQPFULylEiej3rsZpJnhuShQkieEsnzUY/dTPLMkDxUCMlTInk+6rGbSZ4ZkocKIXlKJM9HPXYzyTND8lAhJE+J5Pmox24meWZIHiqE5CmRPB/12M0kzwzJQ4WQPCWS56Meu5nkmSF5qBCSp0TyCs7COUHyNJE8eIbkKZG8grNwTpA8TSQPniF5SiSv4CycEyRPE8mDZ0ieEskrOAvnBMnTRPLgGZKnRPIKzsI5QfI0kTx4huQpkbyCs3BOkDxNJA+eIXlKnibv/8rOdXMcs3BOkDxNJA+eIXlKJK/gLJwTJE8TyYNnSJ4SySs4C+cEydNE8uAZkqdE8grOwjlB8jSRPHiG5CmRvIKzcE6QPE0kD54heUokr+AsnBMkTxPJg2dInhLJKzgL5wTJ00Ty4BmSp0TyCs7COUHyNJE8eIbkKRU/eRWPo4VzguRpInnwDMlTInkFZ+GcIHmaSB48Q/KUSF7BWTgnSJ4mkgfPkDwlkldwFs4JneT97+y6f5jkAVaQPCWSV3AWzgmSp4nkwTMkT4nkFZyFc4LkaSJ58AzJUyJ5BWfhnCB5mkgePEPylEhewVk4J0ieJpIHz5A8JZJXcBbOCZKnieTBMyRPieQVnIVzguRpyi15tfHx8Q8HwR4fCfdbuv8BH008MEflJQcGEx87aNn+Bx8yGS+bPHTJYYcv22/5ESvSqzny40cdvvTo5e9f2bl8u2OW77ds1bGfOC41uLxvr+OPXnrCQSd+dHaWxSgAkqdE8grOwjlB8jTllzwhxEnBJ08Qsam5k81LRuXsyTNPiZefWr/uafuJptM/lVzLGWe2LjgrcSRXn91afM6hiaufe1BruThvwXSLUQgkT4nkFZyFc4Lkaco3eZ9up0Z8ZqJxSZS8k86PF14QjQ3zDxNJF7biOHJWcvlFzSd6tY93XP+zrfFl9VRy+X7D/RejGEieEskrOAvnBMnTlGvyPrNGiLWfW3HxR9dGrbmkMQ5EyVsqxKWHbHvZ5VfI+YVD0aWnXHnV1dd8vv5s79rmKq6L5q4/6YarP/nxcTl1ZuMJ2o3R4rVXHnr1TTd/IZr8YuP6M9fJmVtuPXTb226/I1p+UN/FKAiSp0TyCs7COUHyNOWaPOnWeO7OaPrkeHq0fsGHW9c8L/q950fj6cm7Ele8OZo+KR495p0ePf+rT35JTq2/vfHDd18k574cT+8pJz/fWH6xjKq4uN9iFATJUyJ5BWfhnCB5mnJO3mXN2Shf98T7p568o1qDwrbR7IbWz10ZBW1mNDURPTv7XHP5NvIZo4iWT6wSYs1treuvnBJiVbxi+ZTv8NZqPxr9yrPfYhQEyVMieQVn4ZzQSZ7RPSV5KfXkHdCev1fOfqU+VU/efa0LDpZzX0384Nfk/EeiifvlxBfay78uZ/9N/vsN+e8xiesfIecfqE/JFu7XWjx2zzcvPKPfYhQEyVMieQVn4ZwgeZryTd657fkH5eze9al68jY2l0+ul3PbJH7wk3L+/GjiITnxYHv5dtcf8PBx8t9QLt4pcf1z5fwd9akolu/vHmwUi1EQJE+J5BWchXOC5GnKNXlnJubni+aTrXryRpvLN8qZbyV/cGSqcfHhjd9kdq93zcoZbe9rreDb0YqH7jw3Nd4oFqMgSJ6SInmuB3KSl5WFc4Lkaco1eQ8lF0Tv0Kvf7yh5q1qLN7SepDVFL+BcGQRj0R/1ute7m+ilvucXXBTPrH/kOxsTP6FYjIIgeUokr+AsnBMkT1OuyXs0uSD6Y159zImS91hr8Wly7uGOn3xELrlJbmX03Kx7vY/3TF78bHDn/VoLLth9dWvYUSxGMZA8JZJXcBbOCZKnKdfkfTu54Inm3+xGm3+sq/tu9Je2jp+M3rRwaBDMkP98rXu9R/ZM3uL4wpnfW9pe9q3jmj+jWIxCIHlKJK/gLJwTJE9Trsn7fnLBD+SC+sHoTN4Pu57lXSqXyCzt1PtZ3pNy8Sb1zU5suPCiVt1Om24xCoDkKZG8gjN5X5wCydOUa/IuTC5Y3/yTW2fybuj6W170+ZlPxX/L29y93qfl4qP73/KMk38Uf7Tnmt2mXwzfkTwlklcZmc8Jkqcp1+Q9k5if1foLXmfydkq/YnN0TeN1LlGfko/ne3984kmN13vODKZR2/YnIv2bVfVi+IzkKZG8ysh8TpA8Tfm+L2+sPf/vcvbr9anO5E2uS70vL3oJ57PRxHNy4vn28qiZa4P4SeB3Etff+afhhT+LJla+sMMPHmgvj96i/nP1YhQFyVMieZWR+ZwgeZryTd6t7dnorQer65OdyQv2kbMvJn4weuf4L6KJX8qJsL38Cjn7sSD+uM7rR9vLX5LzB0cT0dc2fLG9fHXjXRKKxSgKkqdE8ioj8zlB8jTlm7x1rb+a3SrnXo4nU8l7JbriDa3Zj0Szi6Kphetan1EmLTi8sXzX8Y6/Eh4SXf+V+vXXxH8EbHihkUjFYhQFyVMieZWR+ZwgeZpy/ljpn8YfOVY7ScRvtoukklf/LqCpA+Ppybmi/X6+70QXND6YevEXWqF7NbrKeY1d8Np464PMgs/KyXOa7za/aWnzg8kUi1EQJE+J5FVG5nOC5GnK+8uDxHlfmXPbzY9FU83Pgk4nb6x+6flXHLfLkx/+aTR5bOM7Ymuborl7v7Nilxs+sSx69Uv8JbOTx0aLX//Vhl22u+/X0eTpe8TXn3lP/QZv33blisvqXy67pN9iuPfLNxJuU1yJ5CmRvMrIfE6QPE25Ju/NnyTeLX5X85J08oKZX+t4W/lDrd04ekBy+Tlbmosv7bj+Ka1DvN2yjgtemuy7GM7tGyaQPG0krzIynxMkT1OuybsguHVNs1evtS7pSl5Qu3ldK0j7P5i85DftN5DvmHj555fObC2e+sREe/nGY9tlO+E70y2Ga2eRPCMDTZ6VkJG8jDKfEyRPU87JC7bs+c31S9de+MnEGNCdPDlKPL/PM6+vOfyJR9MfgTl59z5HrVtz5uV3dr59vLb6ruX7TS1b+/PTUm/R2+XOt85etuaeY+96fiTDYji1Rxi+NX0cSJ4SyauMzOcEydOUd/IApVfCcK/pr0XylEheZWQ+J0ieJpKHgbk/DO+f/lokT4nkVUbmc4LkaSJ5GJi5YThn+muRPCWSVxmZzwmSp4nkYWBeCsOJ6a9F8pRIXmVkPidIniaSh0EZC8MPjlzz2zt+9/O5N/VpBMlTInmVkfmcIHmaSB4GZU4YPnJd4x0KHxxWXo3kKZG8ysj+zXr/m+RpIXkYlAfrsbvjrn02yX/e6Pir3uS2bTsOvT1iblaUvBzWk8HE8PDoYG4pGnRmdi+2M+iSPJd0kpf5/NG4/e4f3iM6+xYO5kRfNLyHtXX/fuiD+YxnJA/T+L0s3Z0L5MTkBvlk753ERw0EE0NtLw19aBg67Ay6JM8ljeRZOVFcn9P27DW0dz7jGcnDNE5e8odTG5PzfheGf0xcRPJM2Bl0HSev4nUkebbkljxAw/1h+EbiSxBJngk7g67rkJE8kmcDyYMLC8MwfKU9S/JM2Bl0XYeM5JE8G0genNg7DL/cnpt8vu1DQ0sWmttVntyLclhPBnsMD48N5paiR+ys7sV2Bl3XISN5Ge2W+fzRuP3uH14QnX17DOpEX2Bt3Xvm9fIVQMf2YXif4hLepKASDTpVeZMCycv8is3M54/G7Xf/MG9SAPSMzF/cntkxDG/vfTWSp0TySB7JM0TyMCBHhuEf2nNvheHjva9H8pRIHskjeYZIHgZkURiGzS+6D3aTMzN7X4/kKZG8ysSR5NlC8jAgtQPC8HPNmVfD8ELF9UieEskjeSY0br/7LCN5gJ7TwvD44XjyYvkkbzvF1UieEsmrTPI0kDwtJA+DMnptGF66Qk6MfEMW7z9UVyN5SiSP5HUjeVpIHgbmqejzpB86Zkn0z47KBw/JUyJ5JK8bydNC8jA4i05sfHdQeKs6EiRPieSRvG4kTwvJwwDVVvz+vOXPLfnT4j7XIXlKJI/kdSN5WkgePEPylEgeyetWnORlv6ckD9VB8pRIHsnrRvK0kDx4huQpkTyS143kaSF58AzJUyJ5JK8bydNC8uAZkqdE8kheN5KnheTBMyRPieSRvG4kTwvJg2dInhLJI3kD0n2WkTzACpKnRPJI3oB0n2Ukb+s3R8XaRqJISF7Myu+rNLjOE8lzqft8JHlbvzkkD32QvBjJI3nudJ+PJG/rN4fkoQ+SFyN5JM+d7vOR5G395pA89EHyYiSP5LnTfT7mkLzsN0/yUB0kL0bySJ473ecjydv6RyjJQx8kL0bySJ473ecjydv6RyjJQx8kL0bySJ473efjQJNnMRskD54heTGSR/Lc6T4fSd7WP0JJHvogeTGSR/Lc6T4fVcnTGOGz3zzJQ3WQvBjJI3nudJ+PJM9gy0ke1EhejOSRPHe6z0eSZ7DlJA9qJC9G8kieO93nI8kz2HKSBzWSF3M96LnOE3V0qft8JHkGW07yoEbyYq4HPdfNIXkumQ/nJI/kIROSF3M96LluDslzieRNj+QhFyQv5nrQc90ckucSyZseyUMuSF7M9aDnujkkzyWSNz2Sh1yQvJjrQc91c0ieSyRveiQPuSB5MdeDnuvmkDyXHCdPg+7jiuTBMyQv5nrQc90ckucSyZue3eQtHu9yYLT80NbsslVP7PP8ZPsnPj4+flZyDcPv7nD2uvWnvPXeDAvDE/JD8mKuBz3XzSF5LjnumAbdx1Vhkie6nBwtv6Fz2TnbtX5idyHeav/81Z9pX+nHj1sYoJAXkhdzPZS4bg7Jc4nkTc+L5ImpVvOSyavtW7/wzXDTs/WJJZMBfEXyYq6HEtfNIXkukbzp2U/e1T2WR8mrfwhObXLmnO+vEWL/Zs0SyavdEfXuilnR9Nhlp8uZTTTPWyQv5noocd0ckucSyZue/eSd22N5lLx2vo6Uc19qTCeSd5dcfGLrm+Un35azeW01ckfyYq6HEtfNIXkukbzp+ZC84LB2zNrJO05eZ6/kD0W/5vxybkMT8kXyYq6HEtfNIXnIQvdxVbLkfV+IZxqT7eQdJMQTnT8ly/hTfrXpKZIXcz2UuG4OyUMWuo+rkiXvhfZvM1vJ21Ze5eLOn5ojFz2Q19CEfJG8mOuhxHVzSB6y0H1clSx51wlxRWOylbxjhHgzPST9WYhrc9pu5IzkxVwPJa6bQ/KQhe7jqlzJWyHE1OLGdCt5BwmxY/rH5LPBdTaGKZgjeTHXQ4nr5pA8ZKH7uCpR8iY2fn9KiD81L2kmrzYuxHfSP3aV/LEBDYjQRPJirocS180hechC93FVpOSt6fi8sZvry6PkTUWzU/X3mG9+sPUTzeTtKhcfml7dNnLhCgvDFMyRvJjrocR1c0gestB9XBUpeZ3+Ul+e+vSVy9vPBJvJe7rXm9hnyoUbLAxTMEfyYq6HEtfNIXnIQvdxVbLkCfGT9Kev7CwXzkmvbpZc+JqFYQrmSF7M9VDiujkkD1noPq6KlLy+HzgW1CYWvRbKuZ83Lmkmb6dev8OMFvLh0n4ieTHXQ4nr5pA8ZKH7uCpS8jK8SeG3cvbueLKZvAm56N/TPxZ9MtmivMYm5IrkxVwPJa6bQ/KQhe7jqmTJq50txKZ4svUmhVOEeDT9Y7cKsZ43KfiJ5MVcDyWum0PykIXu46pkyQv2FGI8Hn9ayfu4EPunf+wWIS7NabuRswImL59zPMX1UOK6OSQPWeg+XMuWvPvk/ER9quMDx1Z3/tQMuegrOW03ckbyYq6HEtfNIXnIQvfhWrbkndT9LC96Sre28zdPxwrxJh8r7SmSF7MyPrgOSXG4HsmRke7DtWzJO0iIMJ5qJ+990fegJ3/ohV6vaIEnSF7MyvjgOiTF4XokR0a6D9eSJe9WOfvdeDLxFbF7yaVfnGheZ/IIOftSTluN3JG8mJXxwXVIisP1SI6MdB+uZUrexIod5Nz18dv0kskLDo6WHzgWTY7+da2c+eZoTluN3JG8mJXxwXVIisP1SI6MdB+uRUpe52dsjo9H2Wp9xub4mvjTV8abn7SSTF70Qk7p9AMufbk+cSLF8xfJi1kZH1yHpDhcj+TISPfhWqTkpTWTl/Tn1meLdSQveCVsX+feQwP4ayuSl9NJtpVIXhm5HsmRke7DtUTJW//s8mMSnyzWmbwg2Okvlz47PvWt665cmdMGww6SF7MyPrgOSXG4HsmRke7DtSjJQ2WQvJiV8cF1SMrI9ZhfcboPV5IHz5C8mJXxwXUeysj1mF9xug9XkgfPFDB5Vh6fVsYH13koI9djfsXpPlxJHjxD8mJWxgfXeSgj12N+xek+XEkePEPyYlbGB9d5KCPXY37F6T5cSR48Q/JiVsYH13koI9djfsXpPlxJHjxD8mJWxgfXeSgj12N+xek+XEkePEPyYlbGB9d5KCPXY37F6T5cSR48Q/JiVsYH13koI9djfsXpPlxJHjxD8mJWxgfXeSgj12N+xek+XEkePLMVybP4AMmA5FWb3REd09B9uJI8eIbkaW9Udq7zUEZ2R3RMQ/fhSvLgGZKnvVHZuc5DGdkd0TEN3YcryYNnSJ72RmXnOg9lZHdExzR0H64kD54hedoblZ3rPJSR3REd09B9uJI8eIbkaW9Udq7zUEZ2R3RMQ/fhSvLgGZKnvVHZuc5DGdkd0TEN3YcryYNnSJ72RmXnOg9lZHdExzR0H64kD54hedoblZ3rPJSR3REd09B9uJI8eIbkaW9Udq7zUEZ2R3RMQ/fhml/ygFyQPO2Nys51HsrI7oiOaeg+XEkePEPytDcqO9d5KCO7IzqmoftwJXnwDMnT3qjsXOehjOyO6JiG7sOV5MEzJE97o7JznYcysjuiYxq6D1eSB8+QPO2Nys51HsrI7oiOaeg+XEkePEPytDcqO9d5KCO7IzqmoftwzS95g7/vKCWSp71R2bnOQxlZOVDISvfhSvLgGZKnvVHZuc5DGVk5UMhK9+FK8uAZkqe9Udm5zkMZWTlQyEr34Ury4Bm7yTP/kKAerNy8lfHBdR7KyMqBQla6gwXJg2dIHskrKyvHtOJ0BwuSB8+QPJJXVlaOacXpDhYkD54heSSvrKwc04rTHSxIHjxD8kheWVk5phWnO1iQPHiG5JG8srJyTCtOd7AgefAMySN5ZWXlmFac7mBB8uAZkkfyysrKMa043cGC5MEzJI/klZWVY1pxuoMFyYNnSB7JKysrx7TidAcLkgfPkDySV1ZWjmnF6Q4WJA+eIXkkr6ysHNOK0x0sSB48Yzd5Fed6zK8414e/jHQHC5IHz5A8i1yP+RXn+vCXke5gQfLgGZJnkesxv+JcH/4y0h0sSB48Q/Iscj3mV5zrw19GuoMFycPWmpw/08ZqSZ5Frsf8inN9+MtId7AoSvIWj3c5MFo+Jifel7zixXLBQvnvt+W/J3Wu4wW56Pkg2Nhaw/oz733pvZ1y2v5qmbz7b6cIIeTUu1+dk++qSZ5Frsf8inN9+MtId7AoTPJEl5Oj5WNy4rbkFR+XC6LkTQ4JsWZj8pKNa4Q4L/o3tZ6ztuS0ByrkkP3ifScnfyLEDmN5rpvkWeR6zK8414e/jHQHi9ImL5gjJ46qtS+ofU2IM6OxOZ08sfm4nHZBVdS+2tx1ciaU/zy7a45rJ3kWuR7zK8714S8j3cGiSMm7usdydfKCuXLq7+0LrpCzV0UTUfKG64tqY0+dulzOLdslp31QEd8TieT9NPr32Yn81k7yLHI95lec68NfRrqDRZGSd26P5X2SN/myEEtbv7ScNy7E9+pTUfLmtX/gh3L2lJGcdkIlXCX32JpPXL0iTt4rZ0XN+1V+qyd5Frke8yvO9eEvI93BosTJC86Vk8uby38txLdG61Op5AXflfPv5rQTKuFbQpwwJwhmxMkLgi/L/5oYX5Db6kmeRa7H/IpzffjLSHewKHPygofl9DfiyT/Jye3iyXTygkuEOHwyp71QAdEefj5IJC84RE6dkdv6SZ5Frsf8inN9+MtId7AodfJGHhPi9fp7xxZvFuLhxtKu5F0sF/wjp71QAXcJcUv0bzt5wWeEuCO39ZM8i1yP+RXn+vCXke5gUerkBdvKmR9FE5cKsbb5RK4recEqIX6b016ogGOFuCL6N5G8M4QYym39JM8i12N+xbk+/GWkO1iUO3nBr+KXaT4vxJqVzWXdybs28Tc/TEf+B8JN0b+J5G0nxPrc1k/yLHI95lec68NfRrqDRcmTN3KKEKdMjp4pxKutZd3J+4UQ++W0FypgWePtIonk7SLEVG7rJ3kWuR7zK8714S8j3cGiSMlb0/F5YzfXl4+ll6/pSF5wm5y9Yt+ON6V3Jy96zWYtQDb7CXFk9G8ieRvy/G8GkmeR6zG/4lwf/jLSHSyKlLxOf6kvHxM9JJIX/KcQm9eIpYvaS7qT9xu5ZDSn3VB+y4W4M/o3kbxHhTg+t/WTPItcj/kV5/rwl5HuYFH65I2eEy35bmJJd/LOkEt4M3pWxzReq9JO3sIThPhEbusneRa5HvMrzvHR/z/ZuT5Rs9MdLIqUPNUHjl2cXLA6lbz6H/c6XpzSnbyP5PmnqNJ7n9x/DwbJ5O2Q67s8SJ5Frsf8inN89EleUKzkbcXLVyLrhbgvOd+dvCVCvJzTXqiCx4TYvG07eSP7yIk38/tbKMnT5XogR1aOTxSSF1QieZuFuCw535285UL8M6e9UAX/kDtwat9FK+vJW/Bv9d8cP5jf6pcMfW+LJtePOsdcD+TIyvGJUsrk6Q4W/zF0Xk4jlfl977d2m8mbXJZ8DwOmtXv9L6ZT8n/PXR//9fStHNf+gaEPDWty/ahzzPVAjqwcnyilTJ7uYLHX0N45jVTm973f2m0m71DFuqFQOzH1eqFv5vjdQcHuQx+Yr8n1o84x1wM5snJ8opQyebqDxS+G/pbTSGV+3/ut3WbyviDE2TkO2VVw++GJ4E19ONcP5eZvebpcD+TIyvGJUsrk6Q4W/C0vOE3O/zWnnVAZC+/7ZiN4p78wO99VkzxdrgdyZOX4RCF5AckLgvunhPgBn72ib3LRP6751C55/kozRvJ0uR7IkT8rJwrJC6qevIXb3B89WXl9p5z2AXJA8nS5Hp6RPysnCskLipW8zs/YHB+PPiNsK5M3Ff38VONXcxftktMuQB5Ini7XwzPyZ+VEIXlBsZKXZpC8pB1m5bQHkAuSp8v18Iz8WTlRSF5Q8eStWfWFvT+3OKftR05Ini7XwzPyZ+VEIXlBcZIHbzx3SU+5rZ/k6XI9PCN/Vk4UkheQPGgbFz3ltn6Sp8v18Iz8WTlRSF5A8qCN5PnG9fCM/Fk5UUheQPKgrUfylv/zn//Mbf0kT5fr4Rn5s3KikLyA5EHb7IR5uxyy5/5CHLZHjusnebpcD8/In5UTheQFJA/GJn8lxL9y/BAWkqfL9fCM/Fk5UUheQPKQg4OF+K/81kbydLkenpE/KycKyQtIHnIwc40QT+e2NpKny/XwjPxZOVFIXkDykIdQiEdzWxnJ0+V6eEb+rJwoJC8gecjDx4S4N7eVkTxdrodn5M/KiULyApKHPPxdiM25rYzk6XI9PCN/Vk4UkheQPOThUSHGc1sZydPlenhG/qycKCQvIHnIw8tCPJbbykieLtfDM/Jn5UQheQHJQw5OE3m+S4Hk6XI9PCN/Vk4UkheQPBhbsGf0mWN/zW19JE+X6+EZ+bNyopC8gORB27HfbDvsmZfvqX/K5uGjua2f5OlyPTwjf1ZOFJIXkDxo6/lNCq/lt36Sp8v18Iz8WTlRSF5A8qCtV/JuzXH9JE+X6+EZ+bNyopC8gORBW1fyzt5rtzzXT/J0uR6ekT8rJwrJC0getM3ssGBhLef1kzxdrodn5M/KiULygjyTB+SC5OlyPTwjf1ZOFJIXkDx4h+Tpcj08w6nsJwrJC0gevEPydLkec+FU9hOF5AUkD94hebpcj7lwKvuJQvICkgfvkDxdrsdcOJX9RCF5AcmDd0ieLtdjLpzKfqKQvCDP5JkfOuuDKQwkP2esl9xuiOTpcj3mwqnsJwrJC0gesur5OWMJud0QydPlesyFU9lPFJIXkDxkRfK85XrMhVPZTxSSF5A8ZEXyvOV6zIVT2U8UkheQPGQ1cxq53RDJ0+V6zIVT2U8UkheQPHiH5OlyPebCqewnCskLSB68Q/J0uR5z4VT2E4XkBSQP3iF5ulyPuSgIkheQPHiH5OlyPZKiIEheQPKQi1nf+Fpu6yJ5ulyPpCgIkheQPGyNPa740fKjbonc++d/vfzTE9bwJgWXXI+kKAiSF5A8bIU/LeV9eT5xPZKiIEheQPKg70jeiu4X1yMpCsJ18qzcvO5gQfKgqXZOV+5e3/tzG3NbP8nT5XokRUGQvIDkQdtVsnFv3r9l5stCfHTXeauvkP9O7Zzj+kmeLtcjKQqC5AUkD9qOkMmbIf+dK8RXo/na14U4ezK/9ZM8Xa5HUhQEyQtIHrS9JcSl0b8bhNg/XvKQEO/mt36Sp8v1SIqCIHkByYO2c4Q4Ofp3i3y2t6C+ZOaU2Dya2/pJni7XIykKguQFJA/a1gnxZH3idSGuihedJ8SDua2f5OlyPZKiIEheQPKgbZkQr9Qnfi3E3+NFZwixT27rJ3m6XI+kKAiSFxQneYvHuxzYvKy2+vPPHb3son998bTuL20bfneHs9etP+Wt92YkFh4qfzrH11tUzJtC3Faf2EeIHeNFtwnxRG7rJ3m6XI+kKAiSFxQoed3vfT65cdGRp7eX7TjW8VNXf6Z90Y8fby2+Qc6SvK31TSE+XZ94V4jPxItWCvF6busneTHX4yNKh+QFZUjeex0Lz9nS/pnavvVFb4abnq1PLGlmjuSZ+KwQb9cnHhBiWa0+dbEQa3JbP8mLuR4fUTokLyhW8q7udcGh8oILrpgxUZtc/NomOf3YSPOS2h1R766YFU2PXRY9FdzU6BzJM/FXITbPjyZmNN6gFwQfFeLw3NZP8mKux0eUDskLipW8c3tdsFaIZyaaM3LoFe81Z+6SMycubM5Nvi1nG9tK8kzMXyPELbPlxOS4fOYcLam9LMRhua2f5MVcj48oHZIXFD95O8nli9qzfxPizMbkcfKSvZJXjX7N+eX6FMkzso/cfeNfXxEE0dPoz9WChXKvi2NyWz3Ji7keH1E6JC8ofvKuEeLoxOwcebXhePKgrlcRHibET+ulI3lG5q+K/jJ6dP2FmkKccNC4UP3WeauQvJjr8RGlU5zkadAdLIqevCOF2Fxrz9YuOueoOfWpbeUPXNx53aiHD0QTJM/MnIvkDjxeTrzUetnQAfmtneTFXI+PKB2SFxQ/eTPl8h/2+oFjhHizllr2ZyGujf4leYZmnbhGfE/+O3FYo3hnz89v5SQv5np8ROmQvKD4yQtCecHHF3UvP6j1Pum2F4RYF2WQ5Bmbf9+h0T8j+y6T+3JqyYTp+hJIXsz1+IjSsZI8Kx0jeerk7bQuepaxds8nF3Ysro0L8Z30daNvepsXkLw8TV5994o8g0fySB4sIXlBsZK3puPzxm5uXDKj+eErax+9qfWevGBXueDQ9Eq2kQtXBCTPbySP5MEKkhcUK3md/tK8aOTm1ieOjX9xY2Ph071eRBj94W9DQPL8RvJIHqwgeUEpkidtfC9c01g8N37Nys5yck56JbPkwtcCkmfmrAfs7juSR/Jghes6kbyUfmtXfuBY08htV8afIX1jfXanxu8wO0QLow+XJnkmxsVFR8wwX40SySN5sMJ1nUheSr+1K1++krTHzZsbv7oMJuTEv6cvP7LxUS0kz0T9nef3nrbQfE29kTySBytc14nkpfRbe6bkBcGu1wvx6/rUKUI8mr70ViHW8yYFU+ONv5v+1+Pm6+qF5JE8WOG6TiQvpd/aFcmbc8natR0Lftms2ceF2D997VuEuDT6l+SZ2O57mxt/N93/yl0trJ/kkTxocN0ckrfV+q1dlTy5eHZywTy5YI9oIvrAsdWdV46+7OYr0QTJMzPyleuaLyK6/PncdyTJI3nQ4Lo5JG+r9Vu7Inkj40K8m1wQlS5+zaZ8Sre28xPHjhXiTT5WOh+z/nJ2I3on3PV0vqsmeSQPGlw3h+RttX5rV/0t72A55ia+CD34nhDHxlPvE41vc2t6ofWKFpKXhzmfuKhRvYP+NJbjekkeyYMG180heVut39pVydsol69q/wLz5uaXJUh7yekvtj4La/IIOftSPE3y8jG5oflVClMHrzZfXQPJI3nQ4Lo5JG+r9Vu78hWbP4tG3Lc+PVwLJodvf0JOX9e6SD4DFNcfWH8CMvrXtXLmm6PxBSQvN/P/9EyjermtkuSRPGhw3RySt9X6rb37MzbHx+OAfb/zQ1l+nfiM4z3rS04/4NKX6xMnNopXT95UYkV35LQLqmnLR14neSQPrrhuDsnbav3W3v2BY0I0CrZ6bXvR5vc6XrHySti+6N72p0zfkFrRtTntgiqavOqz9/Asj+TBGdfNIXlbrd/a+yRPlu3D/3xsnVj3gxe/1PU1Njv95dJnx6e+dd2VKxMLSV5etvv6CY19eFZu6yR5JA8aXDeH5G213AZNDMSib5/T6N3pt87Kb7Ukj+RBg+vmkLytlt+oCevGTjuq0bulL96W65pJHsmDBtfNIXlbLdeBExZNbnio+WVNt9yX73eikzySBy2um0PytlrOQycs2fbt1xu9s/ItQiSP5EGD6+aQvK2W/+gJC55tvurnuvw/XzNC8kgeNLhuDsnbajbGT+Qu/vKg61+18S0KEZJH8qDBdXNI3lazNIQiXzJ5UzusrpmvSIHkkTxocN0ckrfVrA2iyNP4v/4tz0+R7kLySB40uG4OydtqNsdR5Gal+Sr6InkkDxpcN4fkbTXLQymKgeSRPGhw3RySt9WsD6YoApJH8qDBdXNI3lazPpiiCAqYvOyPT5KHvLlujmO6gwXJg2dIHsmDBtfNcUx3sCB58AzJI3nQ4Lo5jukOFiQPniF5JA8aXDfHMd3BguTBMySP5EGD6+Y4pjtYkDx4huSRPGhw3RzHdAcLkgfPkDySBw2um+OY7mBB8uCZrUiexgOE5KFkXDfHMd3BguTBMySP5EGD6+Y4pjtY5Jc8IBckj+RBg+vmOKY7WJA8eIbkkTxocN0cx3QHC5IHz5A8kgcNrpvjmO5gQfLgGZJH8qDBdXMc0x0sSB48Q/JIHjS4bo5juoMFyYNnSB7JgwbXzXFMd7DIL3mDv+8oJZJH8qBh0I3xjO5gQfLgGZJH8qBh0I3xjO5gQfLgGZJH8qBh0I3xjO5gQfLgGZJH8qBh0I3xjO5gQfLgGZJH8qBh0I3xjO5gQfLgGZJH8qBh0I3xjO5gQfLgGZJH8qBh0I3xjO5gQfLgGZJH8qBh0I3xjO5gQfLgGZJH8jDocBSX7mBB8uAZkkfyMOhwFJfuYEHy4BmSR/Iw6HAUl+5gQfIwSDtdceJ1b+3+mwV9rkLySB4GHY7i0h0sSB4Gp/bHMLb8bvWVSB7Jw6DDUVy6gwXJw8DU5sraPbf9Z6PoPai8FskjeRh0OIpLd7AgeRiY52XqTq0Fwdj75cQ2qmuRPJKHQYejuHQHC5KHQRl5KwxviCdfDcOPq65G8kgeBh2O4tIdLEgeBuWaMPzvxuTI78JwtuJqJI/kYdDhKC7dwYLkYVCOCMMvN6fl07zLFFcjeSQPgw5HcekOFiQPA1LbFIbDzZknw3BHxfVIHsnDoMNRXLqDBcnDgCwOw3CyObMoDJcrrkfySB4GHY7i0h0sipS82urPP3f0sov+9cXTZjZH0fEedm7/xMSXdz/s6GWvv3zenXOmWXePNR0YLT9UTkwqfubp9w54dv3mlx86eXFOu7Dc5oThI62ZhbJ/o72vR/JIHgYdjuLSHSwKlLwjTxctO47VFy0WPZzb/IFdfzLeXvqvI/uuvMeaTo6W3yAneifvU7e0rrnms3vktBPL7B9h+GJrpiaTl/gvhZEPtB08tONiTRonGclDEQw6HMWlO1jMHTovpxHN/L73X/97HT06Z0u0rG/ybl8WzU39+ZLwzfryt2t91q6bvJEX6ys//5LwgmjizBmWe1EC14ThXe255R3vzJsYantp6EPDmjROMpKHIhh0OIpLd7DYa2jvnEY08/ved/WHyrBccMWMidrk4tc2yenHRpKX3ijEWakf+Jm80vgxM+qdW/CnKExH9Fl9lLyreyxXJG/kWLn8x5+s34ctR8jpexbltBvL69QwfLg991wYPtWeI3kkD0mDDkdxlTZ5a4V4ZqI581EZmfeSl/5EiH92Xv8BeZUvtDu08CE5/4p69YuTvxFNUCRvB7n4L62548aFuKXfc0hIh3Qk750wTDwzNkze/w2gmsqavJ1kYxJPpP4mxJnJi7uSt8c9skLJ10dM3tv9RDBBL3nPy6V/T8xfJuf/mtN+LK0NHb/YfCPxjoUgGH2n7X+GvrdFk+tHHQBHdAeL/yjI3/KuEeLoxOwc2ZjEiNmdvGOEGO/8XeOT8kdmKdevlbzaKUJs6lgie/pyTvuxtC4OwwtbM6mXryRtxSs2XT/qADiiO1gU5RWbRwqxOfGrw9pF5xyVfN9BOnkjm4XYN7WKJ1788qhy/VrJe1wu3K5jyadveXgDv9ns76kw/HlrJnqTwsLe1yN5ALLSHSyKkryZsjI/VF+cTt7d8urzdO69VvLeTv1aFVnMDMPjW/9ZsCgMNymuR/IAZKU7WBQleUEo2/Nx5csi08mTUTpb695rJe98IQ7Oaa9VSO2dxEdJPxmGSxTXI3kAstIdLAqTvJ3WRe9/W7vnkz1/HZZO3kFCfFbr3uskr5Z+vSgymRuGG5rTfwzD0xRXI3kAstIdLAqTvGBG88NX1j5600j6wnTy1gtxq9a9j5K3puPzxm6uL++VvFly2QM57bUquSYMm/8dMnK5+jtiSR6ArHQHi+IkLxi5ufWJY+Nf3Nh5WSp5I/I6lwU6uj99JX7bXa/kLZLL/pHTXquSqHPXxJN3tuvXheQByEp3sChQ8qSN74VrGkWa2/ECyVTyRpPJWzzV/Jn029UTdJI3Ty67Kae9Vim/DMPwfnncJl6VEytV1yJ5ALLSHSyKlTxp5LYrP1NP0o3JpelfbMrIfaQ5najZP5Wr1fnAsTG57JCc9lql1LaXqXvniN2Xh+q/5JE8ANnpDhaFS15kj5s3y+psSCxJJ+9ZIf6zOZ05eZlfsblUiJtz2mvVMhk9vav7jfpKJA9AVrqDRSGTFwS7Xi/ErxPz6eR9UYivpX9mr9yS92shvprTXqua4XdPfOPyGw/s9w2DJA9AVrqDRUGSN+eStWs7FvyyM0Xp5H1DXrwgtY7f5pa8k4R4M7Xolq+fynfm5YPkAchKd7AoSvJkeWYnF0QvIUk0Jp28sSkh3k2tI7/k7dL1gWMreN9CbkgegKx0B4uCJG9kPJWwbWVjEq/Z7PpY6c8KcULqQ6TzS17wLyEu71hwgBCHTwbIA8kDkJXuYFGQ5AUHy4RtScx/T4hjE7NdyZu1Togfd36KdI7J2yCX3peY/7ScfyGn/Vh5JA9AVrqDRVGSt1FGZdXq1uzNqV8kdn9F7CHyGrckPpNz8hur8kte9KxuzRntK8nnoKeMBMgFyQOQle5gUZTkBT+L3mTw1qeHa8Hk8O1PyOnrkpd2Jy/4rrzO1Pe2rf/2c3LlSRfk+CaFIBg7RS6/5Kb6JU9/UU6vezqn3QiSByAr3cGiMMkLvt/54Si/nkhe2CN5waGHR9db+oV/vjXU+PiV/5qtXHv3Z2yOj0e/F42SN5VYdkfj+jP/HK1w/TOPHL8qmrjn6gA5IXkAstIdLIqTvGD12nbwNr/X+YWsvZIXjM09IdHIw/fs92aw7g8cE6KZvKRrmz8w+f517aU/WRAgLyQPQFa6g0WBkhcEr3z4n4+tE+t+8OKXJlKX/KT3Ly0nP/Xb488Zn1p12I0feaX/l5ZrJy8IRr/y9SfOnFp69ksn75rTLkSE5AHISnewKFTyUAUkD0BWuoMFyYNnSB6ArHQHC5IHz5A8AFnpDhYkD54heQCy0h0sSB48Q/IAZKU7WFQteT/r8cpM8eAgbhkZkTwAWekOFiSP5HmG5AHISnewqFryFm/bw/xB3DIyKnXySrlRgDu6g0XVkgfvkbyibRTgju5gQfLgGZJXtI0C3NEdLEgePEPyirZRgDu6gwXJg2dIXtE2CnBHd7AgefAMySvaRgHu6A4WJA+eIXlF2yjAHd3BguTBMySvaBsFuKM7WJA8eIbkFW2jAHd0BwuSB8+QvKJtFOCO7mBB8uAZkle0jQLc0R0sSB48Q/KKtlGAO7qDBcmDZ0he0TYKcEd3sMgveUAuSF7RNgpwR3ewIHnwDMkr2kYB7ugOFiQPniF5RdsowB3dwYLkwTMkr2gbBbijO1iQPHiG5BVtowB3dAcLkgfPkLyibRTgju5gkV/yBn/fUUp2k2dlpVbOcSu3D5SM7mBB8uAZkmfx9oGS0R0sSB4840vyMhsZtnLzAx87gALSfbiSPHiG5GlvFFBZug9XkgfPkDztjQIqS/fhSvLgGZKnvVFAZek+XEkePEPytDcKqCzdhyvJg2dInvZGAZWl+3AlefAMydPeKKCydB+uJA+eIXnaGwVUlu7DleTBMyRPe6OAytJ9uJI8eIbkaW8UUFm6D1eSB8+QPO2NAipL9+FK8uAZkqe9UUBl6T5cSR48Q/K0NwqoLN2HK8mDZ0ie9kYBlaX7cCV58AzJ094ooLJ0H64kD54hedobBVSW7sOV5MEzJE97o4DK0n24kjx4huRpbxRQWboP12Ikb/F4DzsHwaGtmWWrntjn+cnWD2xsXbD+zHtfem+nae57j/UfGC2P1j+p+Jmn3zvg2fWbX37o5MV9Vz07sc6lF7383NzbOi7eefcfbD7h2JNmt5dcmbwXG/Jbrxyaf/Ojc5YdfcBlIzkdcUtInvZGAZWl+3AtSPJED+cGwQ2dS87ZrvkDG1PXPWtL3/veY/0nR8uj9fdO3qduaV1zzWf36LPq2V1rPn5B68LJGxvLpv6tteyfyetuyG+9wVWHN3fTuTkdcjtInvZGAZWl+3AtVfLEVLN56eSJzcf1u++6yRt5sX5r518SXhBNnDlDveooTU+8FbvuqNejq58/0bis9pCcWxd+IVr4bvMHVmVPntZ6D4zmzr7kp/L/12/M6ZhbQfK0NwqoLN2HazGS1yKfvZyVmI2SVP81XW1y5pzvrxFi/0agouQN16dqY0+dulzOLdulz2qj5F3dY7kieSPHyuU//mT9lrccIafvWaRcdZSmdhFr2x0m549ozH1HTn9Urn/B3+KCR2YKcUItw57QXe8KOXnAPDlx1ZtC/GCrj/IAkDztjQIqS/fhWrDk/USIfyZmO5N0pJz7UjwZJW9e+3o/lLOn9PkT1uJ2GjookreDXPyX1txx40LcoqxUZ5qCYPIZIZaO1idHTxDiN/FS+axxeTx1VWfUg7zWe74QP6+19s2RWW7CEZKnvVFAZek+XMuUvEA+02lsTSp5wXeTv+Lrppe85+XSvyfmL5Pzf1WtOp2mYLVc8Hh96jQhzm8snFgmxDb1qfeEeC/L7tZcryzp0aONhT8SYscsN+EIydPeKKCydB+upUre94V4Jp5KJy+4RIjDJ5Wr1Upe7RQhNnUsuVeIl1Wr7krTmFxwe33qciGuaC6VT8c+Vp+4VojVWXa35npPFOK05rINFw39JMtNOELytDcKqCzdh2upkveCEG/FU13Ju1gu+IdytVrJe1wu3K5jyadveXiD6jebXWmKFrwWTdSWCjGnufR2IZ6oT5wpxFiW3a253lUZV+sBkqe9UUBl6T5cS5W861pPb7qSF435v1WuVit5bwtxZvbd0pWm6Hes9Ve7zGu+9iayUoip6N8FQjw2ccZL+y+7/tovTea33kVC/Cv7fXZrK5LXw8zh4eF55qvJguQBzug+XMuUvBVyeG+8L7w7ede2XsjRg1byzhfi4Oy7JZ2mp08Q4qj61Goh3mwtni+vtjBeuN/mxjsUHpuT23qvEuI82b+H79283wHfKN9b0XsgeUAV6D5cS5O8iY3fnxLiT40LupP3C9kS5Wp1klcTGV9gEutI0/xXPj8uu7yyPvNlIQ5qXW2ycYffrcdu/0ueWSr/GV+d13p/I8TcyX0aKT19Z60DO2gkL+Z6KAGKQPfhWvzkTUUfuTUVv9/8weYF3cmLfu+nfCdBlLw1HZ83dnNr/enkzZLLHsi+W2Y372LzTooTDo0vOaPjVTBTcXT3llf4SfQxYSM/lE/2Xl+Q03q/LcRJlwqx9MfH3yOvuXRFTsfcCpIXcz2UAEWg+3AtfvISLm89U+tOnnyeI0ZVq+3+9JW/tNafTt6ivi+E6ZL+YLDXj2lm7HNCXNq+3johtpX/PPzNwz/aWPL0MiFuzGm9jwpxjxi/eUQ+Sb37Tfl8d6HhwbaJ5MVcDyVAEeg+XEuVPPkEKfHpK50D3hnJF3Wk6SQvenXITdl3S/ODwa57Yn30+Se7tJ9pfrcjTa8L8b7Uj74nxPjCfNb7n9E2NT5zbcsJ/V7J4x7Ji7keSoAi0H24Fj95ccdqE4teC+Xcz+MLupP3kcZLInvS+cCx6P1vh2TfLe2/uY1+WE7+Vzu7PxTikvb1xhPvLGiIXnpyVT7r/ZW8ysebi74jxKosn2nmCMmLuR5KgCLQfbgWP3mJJP1Wzt5dn+pO3pI+bxfXe8XmUiFuzr5bki8z+aWcvqQVmweEuKV1tcnmWwySTu9zS3rr/b78Z2Vz2R5dO8crBUzesI3/gnA9lABFoPu4KlXyamc3X7nRnbzlnT/ZSSt5vxbiq9l3S8crK++SM59ozmwrxPWtq0XP6Lq+g0g+bX1/Puv9YceGnCnEk9m3YNBIXsz1UAIUge7jqlTJC/YUYrw++nQlb3KZEK8qV6uVvJOS73uL3fL1U1XfmdeRpsnzmx+RIm0RYk1r5SuFWBr9O7o48VzvCSF+FuSy3mhD2j+7VohrMuxsR0hezPVQAhSB7uOqXMm7T87XvzSuK3mHKqIW00reLl0fOLaiz/sWOt8y/oqcW9X45K/a682Pkg7qHwz2GfnPvwtxePtnTxDi+SCX9UavuWl/e/s96Q3wCsmLuR5KgCLQfVyVK3knKZ/lfUGIs9Wr1fsmhX8JcXnHggP6fGZ16lNS3pazbzemHxLih83lNwrxi6D+pEy0vr91hpxRfpu73nqDC4Q4Nbm18zPsbEdIXsz1UIIq6z4fF8pH1PCIf+ep7uOqXMk7SIiwPpFO3mmiz/f76CZvg1x6X2L+03L+BdWqU2maWNV+IckZQnyhuXi9EK/If2sXCfGr5nVfTL4OxWy90bsUPtO87nv91useyYu5HkpQZd3nI8nLf8sz3Ej/5N0qZ79bn0ol7/4pIX7QZ1jS/IpY+axuzRntK433+/7Z9Gdh/lW0vuEo6tFpre36Wn1iT7nqxve3PyCveUOQ03qHRevvgjutb32DrJdInlI06PR4fu560EH5dJ9lJC//Lc9wI32SN7Ei+rLy6+Njkkjewm3u/2b06SQ79VmtZvLGToneFXBT/ZKnvyin1z2tXHXXNx48IRd8I568Mvq4TrmWsa/KifhDwBZeIMQ90QtR6u+2eyTIa73BJ+Tkw9Ff+zYcLsRBHr8tj+SpkTwMSPdZRvLy3/IMN6L6jM3xNfGHpow33s69sfPDN4W4aJd+q+3+jM3x8dGO9cfuaFx/5p+jda5/5pHjo98ninuuVq+6K03Rn+sOj19pUjs+avF1v47u5J6Ni7eNPk/66AM+E/3zxER+6508ILqnT1x6dHQ1j9+VR/L6IHkYkO6zjOTlv+UZbmSaDxz7c/MDTDamLthhVt/Vdn/gWPyBnOn1X9v8gcn3r0t8ytmCPqvuSlPylSYjX22u49uti1cONZd9bzLP9dY+1vjPAnGQ18UjeWokDwPSfZaRvPy3PMONqJO3/tnlx7S/IKCdvDWrvrD35xZPs1rt5AXB6Fe+/sSZU0vPfunkXfuuujtNY9GXGTSfdM75+g/G19+7b3Jwrr123ilT6z7z23k5rzeY9e3lJ6w55293+/xbzYDk9UHyMCDdZxnJy3/LLY8XKAaSp0TyMCDdZxnJy3/LLY8XKAaSp0TyMCDdZxnJy3/LLY8XKAaSp0TyMCDdZxnJy3/LLY8XKAaSp0TyMCDdZxnJy3/LLY8XKAaSp0TyMCDdZxnJy3/LLY8X0s96vDJTPOj3um3eZy+RPCWShwHpPstIXv5bbnm8CEheIZA8JZLno/+Tneu7ml33WUby8t9yy+OFtHjbHnL6UgFb67Z5n71E8pRIno8qnjwNA7qn/VUreSgAkqdE8nxE8rIa0D3tj+TBMyRPieT5iORlNaB72h/Jg2dInhLJ8xHJy2pA97Q/kgfPkDwlkucjkpfVgO5pfyQPniF5SiTPRyQvq+w3P7zQ2oOI5MEzJE+J5PmI5GWV/eZJHqqD5CmRPB+5Tt7szOePxkq7f5jkGezOzHsZFUTylEiej0he/rdP8lAdJE+J5PmI5OV/+yQP1UHylEiej0he/rdP8lAdJE+J5PmI5OV/+yQP1UHylEiej0he/rdfiOQBuSB5SiTPRyQv/9sneagOkqdE8nxE8vK/fZKH6iB5SiTPR1aSl/mcWDBM8rSQPHiG5CmRPB+RvPxvn+ShOkieEsnzEcnL//ZJHqqD5CmRPB+RvPxvn+ShOkieEsnzEcnL//ZJHqqD5CmRPB9pJM/COUHyNJE8eIbkKZE8H5G8/G+f5KE6SJ4SyfMRycv/9kkeqoPkKZE8H5G83C0ieagOkqdE8nxE8nJH8lAhJE9JkTwNrvNQRiQvdyQPFULylEiej0he7kgeKuQ/h5ZMmFssH5+LclhPBmPDwwsHc0vRoDPLaA2u81BGGsmzcE4sHt5i4+h3//D86Owbs7AFPSwanm9t3d8f+qDrIQ5I+sDQh4Zhies8lJFG8opz9F2fqPbsNbS36yEOSCJ5FrnOQxmRvEIhefAMf8tTih6x/C3PN/wtL3f8LQ8VQvKUSJ6PSF7uSB4qhOQpkTwfkbzckTxUCMlTInk+Inm5I3moEJKnRPJ8RPJyR/JQISRPqUrJ0whJce6phXOC5GkiefAMyVMieSQvjeRpInnwDMlTInkkL43kaSJ58AzJUyJ5JC+N5GkiefAMyVMieSQvjeRpInnwDMlTInkkL43kaSJ58AzJUyJ5JC+N5GkiefAMyVMieSQvjeRpInnwDMlTInkkL43kaSJ58AzJUyJ5JC+N5GkiefAMyVMieSQvjeRpInnwDMlTInkkL43kaSJ58AzJUyJ5JC+N5GkiefAMyVMieSQvjeRpInnwDMlTInkkL43kaSJ58AzJUyJ5JC+N5GkiefAMyVMieSQvjeRpInnwDMlTInkkL43kaSJ58AzJUyJ5JC+N5GkiefAMyVMieSQvjeRpInnwDMlTMk+exvCMjHrs5nnyQM0czDmhkzwjJA+wguQpkTwf9djNJM8MyUOFkDwlkuejHruZ5JkheagQkqdE8nzUYzeTPDMkDxVC8pRIno967GaSZ4bkoUJInhLJ81GP3UzyzJA8VAjJUyJ5Puqxm0meGZKHCiF5SiTPRz12M8kzQ/JQISRPieT5qMduJnlmSB4qhOQpkTwf9djNJM8MyUOFkDwlkuejHruZ5JkheagQkqdE8nzUYzeTPDMkDxVC8pRIno967GaSZ4bkoUJInhLJ81GP3UzyzJA8VAjJUyJ5Puqxm0meGZKHCiF5SiTPRz12M8kzQ/JQISRPieT5qMduJnlmSB4qhOQpkbzBMdrNJM8MyUOFkDwlkjc4RruZ5JkheagQkqdE8gbHaDeTPDMkDxVC8pRI3uAY7WaSZ4bkoUJInhLJGxyj3UzyzJA8VAjJUyJ5g2O0m0meGZKHCiF5SiRvcIx2M8kzQ/JQISRPieQNjtFuJnlmSB4qhOQpkbzBMdrNJM8MyUOFkDwlkjc4RruZ5JkheagQkqdE8gbHaDeTPDMkDxVC8pRI3uAY7WaSZ4bkoUJInhLJGxyj3UzyzJA8VAjJUyJ5g2O0m0meGZKHCiF5SiRvcIx2M8kzQ/JQISRPieQNjtFuJnlmSB4qhOQpkbzBMdrNJM8MyUOFkDwlkjc4RruZ5JkheagQkqdE8gbHaDeTPDMkDxVC8pRI3uAY7WaSZ4bkoUJInpJ58jKbNey6OSQvE5KnieTBMyRPieSRvDSSp4nkwTMkT4nkkbw0kqeJ5MEzJE+J5JG8NJKnieTBMyRPieSRvDSSp4nkwTMkT4nkkbw0kqeJ5MEzJE+J5JG8NJKnieTBMyRPieSRvDSSp4nkwTMkT4nkkbw0kqeJ5MEzJE+J5BkaHh3M3iN5ZkgeKoTkKZE8kpdG8jSRPHiG5CmRPJKXRvI0kTx4huQpkTySl0byNJE8eIbkKZE8kpdG8jSRPHiG5CmRPJKXRvI0kTx4huQpkTySl0byNJE8eIbkKZE8kpdG8jSRPHiG5CmRPJKXRvI0kTx4huQpkTySl0byNJE8eIbkKZE8kpdG8jSRPHiG5CmRPJKXRvI0kTx4huQpkTySl0byNJE8eIbkKZE8kpdG8jSRPHiG5CmRPJKXRvI0kTx4huQpkTySl0byNJE8eIbkKZE8kpdG8jSRPHiG5CmRPJKXRvI0kTx4huQpkbyesm5TbZjkbT2SB1hB8pRIHslLI3maSB48Q/KUSB7JSyN5mkgePEPylEgeyUsjeZpIHjxD8pSqlDwL20TyTJA8wAqSp0TyjJA8EyQPsILkKZE8IyTPBMkDrCB5SiTPCMkzQfIAK0ieEskzQvJMkDzACpKnRPKMkDwTJA+wguQpkTwjJM8EyQOsIHlKJM8IyTNB8gArSJ4SyTNC8kyQPMAKkqdE8oyQPBMkD7CC5CmRPCMkzwTJA6wgeUokzwjJM0HyACtInhLJM0LyTJA8wAqSp0TyjJA8EyQPsILkKZE8IyTPBMkDrCB5SiTPCMkzQfIAK0ieEskzQvJMkDzACpKnNNDkzcp8XZKXRvLMkDxUCMlTInlGSJ4JkgdYQfKUSJ4RkmeC5AFWkDwlkmeE5JkgeYAVJE+J5BkheSZIHmAFyVMieUZIngmSB+j65RsJtymuRPKUSJ4RkmeC5AG69g0TSJ42kmeE5JkgeYCus0ieEZJnhOSZIHmApj3C8K3p40DylEieEZJnguQBml4Jw72mvxbJUyJ5RkieCZIHaLo/DO+f/lokT4nkGSF5JkgeoGluGM6Z/lokT4nkGSF5JkgeoOmlMJyY/lokT4nkGSF5JkgeoGcsDD84cs1v7/jdz+fe1KcRJE+J5BkheSZIHqBnThg+cl3jHQofHFZejeQpkTwjJM8EyQP0PFiP3R137bNJ/vNGx1/1avPa3h56e9LcrCh5Oawngwk5EgzmlqJBZ8Fgbmrx8OLM17WSPAvbJP/bZOFg9l6UvFmDuamZw1sGc0Nj0dk3MZjbWjQ8Zm3dvyd5GJDfy9LduUBOTG6QT/beGUtcNDHU9tLQh4ZRJFaS53qjUFJ7De3teiRERZy85A+nNibn/S4M/5i4iOQVGclDcZA8uHB/GL6R+LsKySsykofiIHlwYWEYhq+0Z0lekZE8FAfJg0U3Nr8p6Mb0JXuH4Zfbc5NntN049IExc7vKk3tRDuvJYP7w8B6DuaXoEbt4MDc1e3h25utaSZ6FbdpjeHjBYPbeInmgdh3MTS0e3m0wNxS9Bnp4/mBua9HwTGvr3nPog66HRZTXi82vTXgxfcn2YXhf75/hTQpK9UFnMDfFmxRM8CYFM7xJAQXVkbyR+Yvbl+wYhrf3/hmSp0TyjJA8EyQP0HJkGP6hPfdWGD7e+3okT4nkGSF5JkgeoGWRfLK3pTmzm5xRjAkkT4nkGSF5JkgeoKV2QBh+rjnzahheqLgeyVMieUZIngmSB+g5LQyPH44nL5ZP8rZTXI3kKZE8IyTPBMkD9IxeG4aXrpATI9+QxfsP1dVInlLxk9f9w/OjjRrMNpE8EyQP0PRU9HnSDx2zJPpnR+WDh+QpkTwjJM8EyQN0LTqx+aaFW9WRIHlKnibPCMkzQ/I0kTwMUG3F789b/tySPy3ucx2Sp0TyjJA8EyQPsILkKZE8IyTPBMkDrCB5SiTPCMkzQfIAK0ieEskzQvJMkDzACpKnRPKMkDwTJA+wguQpkTwjJM8EyQOsIHlKJM8IyTNB8gArSJ4SyTNC8kyQPMAKkqdE8oyQPBMkD7CC5CmRPCMkzwTJA6wgeUokzwjJM0HyACtInhLJM0LyTJA8wAqSp0TyjJA8EyQPsILkKZE8IyTPBMkDrCB5SiTPCMkzQfIAK0ieEskzQvJMkDzACpKnRPKMkDwTJA+wguQpkTwjJM8EyQOsIHlKJM8IyTNB8gArSJ4SyTNC8kyQPMAKkqdE8oyQPBMkD7CC5CmRPCMkzwTJA6wgeUokzwjJM0HyACtInhLJM0LyTJA8wAqSp0TyjJA8EyQPsILkKZE8IyTPBMkDrCB5SiTPCMkzQfIAK0ieEskzQvJMkDzACpKnRPKMkDwTJA+wguQpkTwjJM8EyQOsIHlKJM8IyTNB8gArSJ4SyTNC8kyQPMAKkqdE8oyQPBMkD7Bi+6GvLzS324wZMzbmsJ4M5s+YMTaYW5LbNGP2YG5q3ox5g7mh2dFGDeamxmbMWDCYW9oot2m3wdzUlhk7DeaGZkUHav5gbuupGbOsrXtPkge/bD8EALaQPHiF5AGwh+TBK09dnIeHN23a9FAua5rW46tXD+aGLpbbtOnDg7mp41YfN5gbeiHaqAHd1urVjw/mhh6S2/ToYG5qYAfq/4kO1CGDuS27B2qO6yEOyN9e8r/m/l/XdyJv0X+i3ur6TuTsI9FGTbq+Fzn7/+Q2Per6TuTswehArXR9LwD0RPIKguQVBMkDPEbyCoLkFQTJAzxG8gqC5BUEyQM8RvIKguQVBMkDPEbyCoLkFQTJAzxG8gqC5BUEyQM8RvIKguQVBMkDPEbyCoLkFQTJAzxG8gqC5BUEyQM89o3tt99+rus7kTe5Tds/4PpO5OzuaKPKlrzPy236jes7kbOLowO1m+t7AQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAgOntdMWJ1721+28WuL4fOfrlGwm3ub435movvrG6Y0EZjlnnRhX/kNVue/XF5y7/72+vqCUWluFAAWVS+2MYW36367uSn33DhEKOn51+GYb/SMyW45h1blThD9k2/9289wdv01xWjgMFlEhtrnxAPrf9Z6PH5YOu70xuzir6+NlpZdhRh3Ics9RGFf2QrVwu7/cfdt/9APnPG40PlC7HgQLK5Hn5aDy1FgRj75cT25ivzwt7hOFbNfPV+GLRO511KMUxS21U0Q/ZxCNh+D/nyonaipfC8JGJ+sJSHCigTEbeCsMb4slXw/Djru9OTl4Jw71c34f8nPtc2FGHUhyz9EYV/ZDdH4YvjcWTM+Wm/TKaKMWBAkrlmjD878bkyO/CcLbr+5MPOf7c7/o+5KV2skzDdck6lOCYdW9U0Q/Z3q26BcGDjQNUggMFlMwRYfjl5rT8L9HLXN+ffMwNwzmu70NOVr4Yhsdfs2+yDsU/Zj02quCHbA+Z8IXNmXlyJvolbfEPFFAytU1hONyceTIMd3R9h/LxUhhOuL4P+RiRo+e1M4JkHYp/zHpsVNEP2eKHT3ykNTNLbt9IGQ4UUDaL5YOz9SXbi8Jwues7lIuxMPzgyDW/veN3P597U5FfEhHU6/DuaNBRh+Ifsx4bVaJDFgTbheEfgjIcKKBs5oRh+z9OF8qH6Kjre5TXVl3XeLn7B4dd3xsjI/tuif5J1qH4x0yxUSU5ZEHwizD8RVCGAwWUzT/C8MXWTE0+Khe7vkd5eLA+ct5x1z6bovdIFflPRE3JOpTmmCU3qkyH7Cm5CdsFJTpQQGlcE4Z3teeWl+TNQ7+Xw8ud0Uc8TW6QzxzeGXN9f8wl61CaY5bcqBIdson/CcPto4nSHCigNE4Nw4fbc8+F4VOu71EeTl7yh1Mbk/N+F4Z/dH1/zCXrUJpjltyo8hyykX3C8LqZ0VRpDhRQGod0PCrfCcMZru9R3u4PwzeK/zeUZB1Kc8z27fzg0JZCH7LRHcPw+Ffqk6U5UEBpbOj43csbiRdVl0X0soFXXN8JY8k6lOaYqZJX5EO2MHrH4cXxdGkOFFAaF4fhha2Zcv6Ffe/E+4ELK1mH0hwzVfIKfMhm/ygMNzVzXZoDBZTGU2H489bMwuQnSJTG9mF4n+v7YCxZh9IcM2XyCnvIog8Ofaf1F7vSHCigNGaG4fGtd/4ukv+F6voO5WJkfuK/p3cMw9td3yFjyTqU5pglN6oUh+wBmbUftT9JszQHCiiN2juJT7t9MgyXuL5DeTgy/vCLhrfC8HHX98hYxweOleWYJTaqFIfsMlm8fRLP5EpzoIDymBuGG5rTfwzD01zfnzzI/6AOtzRndpMzM13fI2PpT2AuxTFLbFQZDtl35d3eczK5pCwHCiiPa8Lws43JkctL8mbZ2gFh+LnmzKvJ1xAU1r6pLw8qxTFLbFQJDtn9snh/6VxUlgMFlEf0ULwmnryz/QAtuNPC8PjhePLixoc/FVxH8spyzJIbVfhD9lR38UpzoIAS+aV8qN5fC4IJ+d/W4UrX9yYfo9eG4aUr5MTIN+RG/Yfru5ODzhc3luSYJTeq6Ies9mIYfqDrKyBKcqCAEqltLx+N7xyx+/KwRH9seCr6cOKHjlkS/bPjiOt7k4PO5JXkmHVsVMEP2T/k3T7+jYT6y1hKcqCAMpl8tfGdLeFvXN+V/Cw6sblRtxb+29ciqbewleOYdW5UsQ/Z3DAlfuVmOQ4UUC7D7574xuU3Hliqz4aorfj9ecufW/KnkmxU17u2y3DMUhtV6EO2Q+/kleNAAQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAFEdtfHx8f9d3AgAA+2pCiAtc3wkAAOwjeQCAiiB5AICKIHkAgIogeQCAiiB5AICKIHkAgIogeQCAimgm7/HdD9q8bu1XX5vsuHTy0CWHHb5sv+VHrEgsnD8+Pn5Ye3axnN1UnxqVUwcGEx87aNn+Bx8yOe1NAwAwSHHy5j0jGr71vsRlp+3XXCxO/1Rr8Xw5+0z7WovlbFifGpVTJ888Jf6BU11vGQAAHerJW/16K21izU3Ni+YfJpIubD5v65u8k86Pr31BzfWWAQDQIUre0mXyfwd8+84LD49itWo0vmThUDR3ypVXXX3N5+vP9q5t/Ejf5C0V4tJDtr3s8itcbxgAAJ1q8ZOyPSeimcm7oun740vOk5NTH42n4wtOjmf6Jk+ID7veJAAAeomT9+nm7FvRbzDrU9tGyze0rnelnFs/sz7ZP3lH8RtNAICX6snbuzX7Dzl3WH3qYDn11cQVvybnP1Kf6p+8+1xvEQAAPdWT92RrdkzOHR1NTK6XU9skrvhJOX9+fap/8ja63iIAAHqqJ29We17OvR79uzF6w0LyiiNTckn9lS39kzfqeosAAOip/orNxPy4EJujfzfI5Xd0XDN6AefKaKJv8la53iAAAHqLkvdmYr6ZvNPk8oc7rvmIXFJ/z17f5D3meoMAAOgt/RmbzeR9Vy5/f8c1ozctHBpNpJK3a0fyzne9QQAA9KZK3g+7nuVdKpccF01EyTuqvXwLyQMAFIEqeTd0/S3vbLnkqWgiSt4t7eVPkzwAQBGokrdT+hWbo2vkkoXRVJS8Z9sXvEbyAABFoEre5LrU+/I2tEI30XwjQ+xjJA8AUASq5AX7yAteTFwQffrKL+LJjrfy1U4neQCAIlAm75UobDe0ln8kml0UT6+Vk79tXvCwIHkAgCJQJi+4MfomhQPj6cm5UdgebVynPvNv9ckFJwqSBwAoBHXyxh6LYnb+Fcft8uSHfxpNHtv8jtjZ0StZxNmP/v2k4+XUM5eTPABAAaiTF8z8Wse3oj800rrSXxKLh+ZfS/IAAAXQJ3lB7eZ1rbLt/2Dypzasai4/eCIgeQCAIuiXvCAYeX6fZ15fc/gTj65OffHryP0nPja++c9HRJ8zTfIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAD89v8D/RHJKrs7j+QAAAAASUVORK5CYII=)

``` r
d <- getMix(CO2CAP, region = "R05",
  year = 2050, timeslice = "^d196_") |>
  filter(flow != "demand") |>
  mutate(hour = as.integer(
    sub(".*_h", "", timeslice)))
ggplot(d, aes(hour, value,
              fill = process)) +
  geom_col(width = 1) +
  theme_energyRt()
```

A July day in R05, 2050: charging and exports below zero. Any tidy
result is a ggplot away.

Flows between regions

``` r
getData(CO2CAP, name = "vTradeIr",
  year = 2050, timeframe = "lowest",
  merge = TRUE) |>
  select(src, dst, value)
```

``` out
# A tibble: 5 × 3
  src   dst    value
  <chr> <chr>  <dbl>
1 R04   R05    651. 
2 R05   R04    901. 
3 R04   R06   3946. 
4 R06   R04     44.6
5 R05   R06   8259. 
```

One row per direction: `src` sends, `dst` receives, before losses. The
rest of the world: `vImportRow`, `vExportRow`.

Costs

``` r
getData(CO2CAP, parameters = FALSE,
  name_ = "^vTech(Eac|Fixom|Varom)$",
  merge = TRUE) |>
  summarise(cost = sum(value),
            .by = c(name, year))
```

``` out
# A tibble: 6 × 3
  name        year  cost
  <chr>      <int> <dbl>
1 vTechEac    2030  687.
2 vTechEac    2040  755.
3 vTechEac    2050  986.
4 vTechFixom  2030 1694.
5 vTechFixom  2040 1588.
6 vTechFixom  2050 1560.
```

Annualised investment, fixed and variable O&M per milestone year,
undiscounted; `vObjective` is the discounted total.

A storage through the day

![Storage level of each vintage in R05 through a July day of
2050](data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAABvIAAAMGCAIAAACvVIQiAAAAIGNIUk0AAHomAACAhAAA+gAAAIDoAAB1MAAA6mAAADqYAAAXcJy6UTwAAAAGYktHRAD/AP8A/6C9p5MAAAAJcEhZcwAALiMAAC4jAXilP3YAAAAHdElNRQfqCx0SFhHHIs4sAACAAElEQVR42uzdd5wU9f0/8Nndu+MKd1RRihVEEbE3RGOLQb/ysyQaS0zUJPaoMX6NXflaYjTR2Evi1xJb1GiMXRNFo9gLAUVFBUERlM5xdW93f3/MN8t5HEc7bna45/MPHu/dnZl77yy7M/vamc8kcrlcAAAAAAAQH8moGwAAAAAAWDFiTQAAAAAgZsSaAAAAAEDMiDUBAAAAgJgRawIAAAAAMSPWBAAAAABiRqwJAAAAAMSMWBMAAAAAiBmxJgAAAAAQM2JNAAAAACBmxJoAAAAAQMyINQEAAACAmBFrAgAAAAAxI9YEAAAAAGJGrAkAAAAAxIxYEwAAAACIGbEmAAAAABAzYk0AAAAAIGbEmgAAAABAzIg1AQAAAICYEWsCAAAAADEj1gQAAAAAYkasCQAAAADETFHUDazhvvzyy8bGxqi7WGHZbLb5zWRS/F1YwhcokUgkEomoe2GxXC6Xy+XyN71xCk3+k81LU2iab3R8shWa/CebN06hsbdW4OytFSZ7awXO3tqSevbs2b1796i7gMKVaP6xTrs74ogjJk2aFHUXAAAAQMycdtppP/7xj6PuAgqX30AAAAAAgJhxEnpH+OUvf3nQQQdF3cUKqK6uzp87X1xcXFVVFXVHfMu8efOy2WxlZWVJSUnUvbBYQ0PDokWL8jd79Ojh9JmCUltbW1dX16VLl65du0bdC98yZ86cfF1eXl5WVhZ1RyzW1NS0YMGCIAh69eoVdS98y6JFixoaGsK6qKioW7duUXfEt4R7a127du3SpUvUvbBYY2NjdXV1/mb37t1TqVTUTbFYuLdWUlJSWVkZdS/RO/HEEydOnBh1F1DoxJodoUuXLhUVFVF3sQIymUxR0f/93yguLo5X851BQ0NDNputqKgQaxaUoqKi5iOdVVRUiDULTSKRiN0HcmdQV1eXrysqKsSaBaWpqSmdTgdB4I1TaLLZbD6OKSoq8gIVmvzemlizoBQXF2cymfzNiooKsWahSSQSJSUlPtOCIMh/JQfa4Cs3AAAAABAzYk0AAAAAIGbEmgAAAABAzIg1AQAAAICYEWsCAAAAADEj1gQAAAAAYqYo6gbWcNlsNgiCxsbGmpqaqHtZAZlMpnkdr+Y7g1wuFwRBfX19Op2OuhcWa/7GCYKgtrY2kUhE3RSLhe+XpqYmn2mFrLGxMdx0UiDyL4c3TqFpamrK19ls1gtUaMK9tYaGhuavFJFrsbdWV1dnb62ghHtrvoGGwk1wi/+0QAtizdUr3KFpbGysq6uLupeVlM1m49v8mq2xsTHqFmhLfX191C3Qikwm4zOtkKXTaT/YFCZvnEJmb61g2VsrcPbWCpO9tVAYa/q5F9om1ly9wl//ioqKSkpKou5lBTQ1NeU/PROJRHFxcdQd8S3pdDqXyxUVFSWTxpEoINlstvkRGcXFxX7/LyiZTCaTySSTyaIi277C0vxrfyqVSqVSUXfEYrlcLgya47Un0xnYWytw4SebvbVCY2+twIWfbPbWQuF/Tp8h0DYfFqtX+BlUWlpaVVUVdS8rYOHChfkvmUVFRfFqvjOYO3duLpcrLy/3JbOgNDQ0VFdX529WVlbaCykoNTU1dXV1xcXFlZWVUffCt8yePTtfl5aWlpWVRd0RizU1Nc2fPz8IAjsDhaa6urqhoSGsU6mUF6jQzJ07N5vNlpWVdenSJepeWKyxsXHhwoX5m127dvVbWkEJ99Z8Aw2F/zn9F4W2+coNAAAAAMSMWBMAAAAAiBmxJgAAAAAQM2JNAAAAACBmxJoAAAAAQMyINQEAAACAmBFrAgAAAAAxI9YEAAAAAGJGrAkAAAAAxIxYEwAAAACIGbEmAAAAABAzYk0AAAAAIGaKom4AAABYA+WC4PovZ9z/zazqTCbqXjpaJpMJgiCZTCYSiah7YbFcLpfNZoMgGNSl5Nw+vXeIuh8AVpFYEwAAaH+PzJpz2qeTo+4CWvFRfcP42vrP1lk76kYAWCVOQgcAANrfS/MXRN0CLNW0dPqL+oaouwBglYg1AQCA9pfO5aJuAdrivyhA3DkJHQAAWL0qU6mD1+oVdRcdp6GhIZfLFRcXp1KpqHthsSl1dS8uqI66CwDajVgTAABYvdYuKb59042j7qLjzJ07N5vNVlZWdunSJepeWOyvM78WawKsSZyEDgAAAADEjFgTAAAAAIgZsSYAAAAAEDNiTQAAAAAgZsSaAAAAAEDMiDUBAAAAgJgRawIAAAAAMSPWBAAAAABiRqwJAAAAAMSMWBMAAAAAiBmxJgAAAAAQM2JNAAAAACBmxJoAAAAAQMyINQEAAACAmBFrAgAAAAAxI9YEAAAAAGJGrAkAAAAAxIxYEwAAAACIGbEmAAAAABAzYk0AAAAAIGbEmgAAAABAzIg1AQAAAICYEWsCAAAAADEj1gQAAAAAYkasCQAAAADEjFgTAAAAAIgZsSYAAAAAEDNiTQAAAAAgZsSaAAAAAEDMiDUBAAAAgJgRawIAAAAAMSPWBAAAAABiRqwJAAAAAMSMWBMAAAAAiBmxJgAAAAAQM2JNAAAAACBmxJoAAAAAQMyINQEAAACAmBFrAgAAAAAxI9YEAAAAAGJGrAkAAAAAxIxYEwAAAACIGbEmAAAAABAzYk0AAAAAIGbEmgAAAABAzIg1AQAAAICYEWsCAAAAADEj1gQAAAAAYkasCQAAAADEjFgTAAAAAIgZsSYAAAAAEDNiTQAAAAAgZsSaAAAAAEDMiDUBAAAAgJgRawIAAAAAMSPWBAAAAABiRqwJAAAAAMRMUdQNRCObzY4bN+61114bP378nDlzqqqqNttssz333HOrrbZKJkW9AAAAAFDQOmOs+fnnn59//vkLFy7M3zN79ux//etf//rXv/r27XvJJZf06dMn6h4BAAAAgKXqdEcmvvHGG6eeemo+01x//fWHDx+ezzFnzJhx8sknz58/P+o2AQAAAICl6lxHa06fPv2yyy4L6+985zvHH398ZWVlePPzzz+/6KKL5s2b19DQcPHFF1999dVRNwsAAAAAtK5zHa35u9/9Liy+973vnXHGGflMMwiCDTbY4Nprrw3rTz/9dPLkyVE3CwAAAAC0rhPFmp9//nkYVvbu3fvEE09MJBItJujevfvIkSPD+rXXXou6XwAAAACgdZ0o1nz++efD4qSTTkqlUq1O873vfa9r166DBg1qamqKul8AAAAAoHWdaGzNF198MSy23HLLpU2z8cYb33fffVF3CgAAAAC0pbMcrVldXb1gwYIgCAYPHlxcXBx1OwAAAADAyussR2vOmTMnLAYOHJi/5+WXX3711Vc///zzsrKyYcOG7bXXXltuuWUy2VmiXgAAAACIqc4Sa86dOzcsBgwYkMvl7rnnnoceeij/aH19/b/+9a9//etf/fv3v/jii9daa63lWeZXX33117/+te1pGhsbw39ramqiXgcrIJPJNK/j1XxnkMvlgiCor69Pp9NR98Jizd84QRDU1tYueWkyIhS+X5qamnymFbLGxsZsNht1FyyWfzm8cQpN84Hgs9lsYb5AsWhyNQn31hoaGgzZX1DCb2d5DQ0NNXbWCkm4t+YbaCjcBLf4igG00FlizVmzZoVFSUnJ1Vdf/dJLLwVBUFRUNHTo0C5dunz44YfV1dVBEEyfPv3444+//vrr+/fvv8xlzp49+89//nPb0wwYMCAIgsbGxrq6uqjXwUrKZrPxbX7N1mK3jEJTX18fdQu0IpPJ+EwrZOl02g82hckbp5AV7N5a80Qvl8sVZpOrlb21QtMiZW5oaKjL+S2t4NhbC4Wxpp97oW2dJdbM/9rz5z//ubq6OpVK/epXvxoxYkR4ynkul/vkk08uu+yyefPmNTU1nXvuuf/7v/9bVNRZVg4AAAAAxEtnGUcyf+hHeFTmddddt+uuu+aH0UwkEoMHD77pppsqKiqCIJg3b97TTz8ddcsAAAAAQOs6ywGJqVQqXx955JHrrrvuktNUVFSceuqpl19+eRAEDz744KhRo9oeF6+oqKhnz55t/91wCYlEIl5XIsrlcuF4QKF4Nd8ZhGciJBIJQzcWFG+cAhe+QN44Baj52VVeoAIUvkA+0wpNLDY6Ld7OhdnkamJvrTC1+E8Yu69pazx7a0uyKqBtnSXWLC8vz9d77bXX0ibbdtttw2LBggWLFi2qrKxsY5mbbbbZc8891/bfPeKII4IgqKioWGYAWlAWLlyYHwmouLi4W7duUXfEt8ydOzebzVZWVpaUlETdC4s1NDSEx4OHunfvbke5oNTU1NTV1ZWUlLT92U7Hmz17dr4uLy8vKyuLuiMWa2pqmj9/fhAE8dqT6Qyqq6sbGhrCuqioqHv37lF31Ious+fl61Qq1an+F4V7a127du3SpUvUvbBYaeO3hm+urKzs2bUi6qZYLNxbKy4urqqqirqX6IXD4hkcD9rWWb5yN7+4eRt7VCUlJb169Qrr/MXTAQAAAICC0llizeZRZttHceePTHQlVgAAAAAoTJ0l1uzTp0++rqura2PKWbNmhUXXrl2j7hoAAAAAaEVniTUrKyvz56F//vnnS5usrq4uPzRepxr9BwAAAABipLPEmkEQfO973wuLBx54YGnTvPbaa2ExZMgQF2MBAAAAgMLUiWLNfffdNyzefffdMWPGLDnBggULbr755rA+9NBDo+4XAAAAAGhdJ4o1q6qqfvzjH4f1H/7wh0cffbT5RYE++eSTk08+uaGhIQiCwYMHb7311lH3CwAAAAC0rijqBjrUwQcfPHXq1H/9619BENx+++233377lltu2b179w8++GD27NnhNFVVVRdddFHbV0sHAAAAACLUuWLNRCJxxhlnbL755jfffHMulwuC4N///nfzCQYPHnzRRRdVVlZG3SkAAAAAsFSdK9YMgiCRSOyzzz677777Sy+99Pbbb7///vu1tbXrrLPO1ltvveeee2688caO0wQAAACAAtfpYs1QaWnpyJEjR44cGXUjAAAAAMAK60SXDAIAAAAA1gxiTQAAAAAgZsSaAAAAAEDMdNKxNQEAIL4astnTps98auGi2my2YK94mc5lo24BAFiTiTUBACBmbp015755C/7vRi4XdTsAABFwEjoAAMTMuNq6qFtYMb2Ki6NuAQBY04g1AQAgZmJ3dvfx/daJugUAYE3jJHQAAIixvsVFvxjQP+oulqookdilW9XO3SqjbgQAWNOINQEAIMb6lRSfu/6AqLsAAOhoTkIHAAAAAGJGrAkAAAAAxIxYEwAAAACIGbEmAAAAABAzYk0AAAAAIGbEmgAAAABAzIg1AQAAAICYEWsCAAAAADEj1gQAAAAAYkasCQAAAADEjFgTAAAAAIgZsSYAAAAAEDNiTQAAAAAgZsSaAAAAAEDMiDUBAAAAgJgRawIAAAAAMSPWBAAAAABiRqwJAAAAAMSMWBMAAAAAiBmxJgAAAAAQM2JNAAAAACBmxJoAAAAAQMwURd0AAAAUloZsdtyimvpsNupGlmpWuinqFgAAIibWBACAxT6qrdt93ISvG9NRNwIAQFuchA4AAItd/cV0mSYAQOETawIAwGKf1zdE3cKK2bCkJOoWAAAiINYEAIC4Wruo6L/XXivqLgAAImBsTQAAaN1OVZU3bLxR1F20ora2trGxsSSZ3LikuLS4OOp2AAAiINYEAIDWdStKbVvZNeouWlEd5BpSzrsCADo1O0MAAAAAQMyINQEAAACAmBFrAgAAAAAxI9YEAAAAAGJGrAkAAAAAxIxYEwAAAACIGbEmAAAAABAzYk0AAAAAIGbEmgAAAABAzIg1AQAAAICYKYq6AQAAAOhov/hsSmVR4X4jHlhaeuqAfgO6lETdCEDhKtwPcQAAAFhN/jFvQdQtLMPf58z9cPttkomo+wAoVE5CBwAAYM1XkojZ999JtXUf1dZG3QVA4YrZxzoAAACshB26VlQkY/YVuDabjboFgMLlJHQAAADWfD2Lix7ZYN2b5sz9Kt0UBEEqlUokCu4E7wWZzMQaR2gCLBexJgAAAJ3CNuWlt5X3C+sePXqkUqmoO2rpX/MX7jZuQtRdAMRDzI7ABwAAAAAQawIAAAAAMSPWBAAAAABiRqwJAAAAAMSMWBMAAAAAiBmxJgAAAAAQM2JNAAAAACBmxJoAAAAAQMyINQEAAACAmBFrAgAAAAAxI9YEAAAAAGJGrAkAAAAAxIxYEwAAAACIGbEmAAAAABAzYk0AAAAAIGbEmgAAAABAzIg1AQAAAICYEWsCAAAAADEj1gQAAAAAYkasCQAAAADETFHUDazhcrlcEARNTU2NjY1R97ICstls8zpezXceTU1NUbfAt7R4RdLpdCKRiLopFstkMoHPtIKXyWS8QAUlfOMEQdCpXpdY7Ag1bzKXyxVmk51Z/luAnYGCsuTeWv5TrnCk0+kWNzvPG9zeWnPhx0jzT3tgSWLN1Sv8DKqvr1+4cGHUvaykTCYT3+bXbLW1tVG3QFuqq6ujboFWpNPpFt8WKCj19fX19fVRd0ErOtXOQPOYo6mpqfCfu721glVXV1dXVxd1FyzVokWLom6hFbW13/o/U1NTszBbcNnrahWLD94OEG6MCjB5h4Ii1uwIiUQimYzT+f65XC78aSgUr+Y7g/AF8roUGm+cAhe+QIlEwoEzhab5YQheoAIUvkCd9jOtYPfibHQKXPjG8ZlWgAp/o9OipWQy2Xne4N44S7IqoG1izdUrlUoFQVBRUdGzZ8+oe1kBCxcuzB/2X1xc3K1bt6g74lvmzp2by+W6du1aUlISdS8s1tDQ0PwIze7du3eefdBYqKmpqaurKykpqaysjLoXvmX27Nn5ury8vKysLOqOWKypqWn+/PlBEMRrT2YVFX8xY3FdXFyYz726urqhoSGsi4qKunfvHnVHfMvcuXOz2WzXrl27dOkSdS8s1tjY2PwwwO7du4ff1wpKVfJbX9Krqqp6VnaNuqkOEu6tFRcXV1VVRd1L9IqKivL/AkvjKzcAAAAAEDNiTQAAAAAgZsSaAAAAAEDMiDUBAAAAgJgRawIAAAAAMSPWBAAAAABiRqwJAAAAAMSMWBMAAAAAiBmxJgAAAAAQM2JNAAAAACBmxJoAAAAAQMyINQEAAACAmBFrAgAAAAAxI9YEAAAAAGJGrAkAAAAAxIxYEwAAAACImaKoGwAAoHPJ5oJckIu6i6Uq3M4AAGhGrAkAQAeZlU7/aOKkF+YvyOSEhwAArBKxJgAAHeTcyVP/MW9+1F0AALAmMLYmAAAdZNyimqhbWDFrFRdH3QIAAK0TawIA0EHideZ5l2TyuH7rRN0FAACtcxI6AAAR2LprxVHr9Im6i6UqTSb36tF9UFlp1I0AAK0oKSkJi7XXXvuLL76Iuh2iIdYEACACm5aXnzagX9RdAACxlE6nw6KpqanD/ujEiRPff//9H/7wh1E/e/6Pk9ABAAAAYKkWLlz4s5/9bOjQoZ999lnUvbCYozUBAAAAoHUzZszYYIMNGhsbo26ElhytCQAAAACtW7BggUyzMDlaEwAAAIA4yeVyUbdA9BytCQAAAADEjFgTAAAAAIgZsSYAAAAAEDNiTQAAAABWrxkzZpT8x6abbro8s3z++ef5WQ499NDmD+XvX3fddVvMlcvl8o/ee++9+Tvffvvt//7v/95yyy27du3arVu3XXbZ5cILL3z77beXNkzn7Nmzw4UMHTo0f+e5556bX/jVV1/d6oz19fUvvPDCeeedt88++wwYMKCsrKyqqmrjjTc+9NBDr7jiinHjxq3QwKBz5869/fbbDzjggHXXXbesrGzdddc99thjn3jiiUwmE05wxRVX5Fta5tI+++yz3//+9wceeGDfvn3LysrWXnvtUaNG/eY3v/nwww/jOFypSwYBAAAAsHr17dt3++23f/XVV4Mg+Pjjjz/77LOBAwe2Pcudd96ZTqfD+tRTT23+UP7+pqamJWfMP5rNZoMgmD59+gEHHPDOO+80n2bs2LFjx4695JJLhg4d+vTTTy8ZjzZfThsLb66+vv6yyy77zW9+0+Kh+vr66urqTz/99MEHHzz77LM32mijhx56aJtttmn76Tc0NPz617++7rrrmt/55Zdf3nbbbbfddlufPn0eeeSRESNGZLPZVvtsYeLEiYcddtiECRNaNPbkk08++eST55133qBBgx588MGtt956+V/TyDlaEwAAAIDV7txzz83Xd955Z9sTZzKZ/OGQVVVVw4cPX7k/OnHixI022qhFptncBx98sMEGG0ycOHEVn9306dM33HDDSy+9dMm4s4XJkydvu+22f/vb39qYZt68ecOGDWuRaTb3zTff7LLLLrfccssyj7LM5XKXXXbZ0KFDW2SaLXz66afbbLPNOeecE6PDNsWaAAAAAKx2e++9d3FxcVhfe+21+dOoW/Xmm29WV1eH9VlnnZVMrkyE9eqrr+6www6NjY1BEFRWVp500kl/+tOf7rzzzpNOOql79+75ybLZ7L777tsijuzZs+fnn3/++eefP/TQQ/k7jz322M//47jjjsvfX1NTs9VWW82cOTO8WV5eftFFF7300ksff/zxlClTxo8f/+ijjx555JHNl3/ooYfW1dW12nZDQ8Pw4cM/+eST/D2HHHLIc8899+mnn06cOPG+++4bNmxYeP+JJ564tHPh884666zzzz8/f3Prrbe+/fbb33333cmTJ0+YMOEvf/nLrrvumn/0t7/97S9/+cuVfYU7mpPQAQAAAFjtSkpKTj755GuuuSYIgurq6rfffnvHHXdc2sTXX399vj7qqKNW7i/ecsstQRCkUqnbb7/9Rz/6USqVyi/w2muvPffcc3/3u9+F90ybNm3s2LHNA75kMrn++usHQdA8fNxwww3DO1u4+OKLZ8+eHdbDhw9//vnny8rKmk8wbNiwAw444He/+93222//5ZdfBkGQTqcffvjhFlln6Jxzzvn444/DulevXmPGjMnnmEEQDBky5LDDDrvnnnt+8pOfBEEwZ86cNtbASy+9lH+O5eXlTzzxxB577NF8gs033/zQQw99880399lnn3nz5gVBcN111x188MHNV0XBcrQmAAAAAB3hhBNOyNc33njj0iarqam5//77w3rHHXfs37//qvzRd9555yc/+Uk+0wwVFRVdccUV3//+9/P3PPLIIyu3/Pr6+t///vdhnUqlnnrqqRaZZt4666xzzz335G+OGTNmyWmmT5/+hz/8IaxLSkr+/e9/N880Q4lE4sc//vETTzzRdmPpdPqHP/xhWCeTyXHjxrXINPN22GGHCRMm5FfRwQcf3PaxtAVCrAkAAABAR9hkk00GDRoU1nfffffSzsJ+8skn83XzETlXwoknnrjlllu2+lAikTjvvPPyN9seerINL7/8cv4E9rPOOqv56e1L2mqrrfL1119/veQE4RGmoWuvvbaNSHe//fbbf//92/hbY8aM+eabb8L6iiuu2HjjjduYuH///pdddllYf/PNN2+99dbKrY2OJNYEAAAAoINccMEF+fof//hHq9P89re/DYtUKjVy5MhV+XPHH398G49uuOGG+TqfAK6oPn36nH/++QcccMCAAQNaPam8uZKSknwdnvTdXC6Xa34Q6zLPvr/88svbePSGG25Y/kUFQXDYYYfl69tvv33l1kZHMrYmAAAAAB3koIMOykdsv//975c83nD69OnvvfdeWJ944oldunRZlT83ePDgNh6tqqrK14sWLVq5P7Hlllsu7YDQvAULFkyaNOn1119vHhc2NTW1mOybb77JZ5177LHH0k5mz9t0001LS0vr6+uXfCiXyz3++ONhnUwmGxsbZ8yY0fbS0ul0vn7xxRdXbm10JLEmAAA0k8tlXv1X9uOJQbpp1Re2mhRnMqn/nOyWSCTSRfbqC0tp+LUwlUqv1HV7W5cIEv0GFH13n6C0bNUXBhChysrKww8/PBw68+WXX541a9Zaa63VfILmo0+eeOKJq/K3iouL204Gm19gvb1Gk8xms998883UqVM//fTTDz/8cNy4cWPHjp0/f/7yzPvpp5/m65133nmZ0yeTye233/7ll19e8qHmfzGbzQ4YMGCFnsUnn3ySyWRaDEhaaOwAAQDAYpnXX2l67OGou1iGRBA0/5KRjbofWsi/Ou380nz2SW7O7OKjjo36+QGsql/+8pf5KwI9/PDDza8jlM1m81fuXn/99YcMGbIqf6h3794d+bw+++yzK6+88o477mh+2OMKaX5AZfMT5NswdOjQVmPNVgfuXCH19fUVFRWra2W1B2NrAgDAYtmPP4y6BViq7CT/P4E1wXbbbderV6+wzg+jGRo3btycOXPC+vzzz08kEqvyh4qLizvmGaXT6Z/97GeDBg364x//uLRMc8MNNzz99NP/+te/trGc6urqfF1aWro8f3ppyWOrZ6avkPx1kAqWozUBAKCZpsI99xz8/wTWDMlk8pxzzvnv//7vIAimTp06adKk/AiYN998c36yQw45JOpOl0s2m91///2feeaZ5neWlpbuvvvu22677bBhw4YMGTJo0KDy8vJgWSN4No8ya2pqluevL+1q8s3PHz/ooIMeeeSRqNdT+xNrAgBA6xIVFYn1luv8rw7W1NSUbTa2ZocdisJySqfTuVyuqKgo2R5ja+bmzMp9s6onEgIUmiOPPDKMNYMguOuuuy677LIgCBoaGvJX1DnggAO6desWdZvL5cYbb2yeaZ5//vknnnhi3759Wz3UtKnNH6jWXXfdfD158uTl+euTJk1q9f788bBBELz11ltRr6TVQqwJAACtS/Rfr/jo46LuohX11dUNDQ1hXVRUVN69e9Qd8S3Vc+dms9nKysriVbt6byjzrxeannw06ucE0M7WXnvt3XffPbzc9vXXX3/JJZckk8nnn38+/7tdPvQscNls9uyzz87fvP/++w877LA2pm8+5OWSZ3lvsMEG+frNN99c5l/P5XJvv/12qw/16dMnX3/55Zc1NTUFPlDmSjC2JgAAAAAd7ZxzzgmL6urqf//730EQXHvtteE9lZWVw4cPj7rB5fLFF1/U1tbm2z700EPbnn7ChAn5eslrr/fr16+qqiqsx4wZk/8Vs42/vrRrrBcVFQ0bNix/87nnnlvmc5k2bdoGG2yw//77n3XWWXfffXcUq3PFiDUBAAAA6Gh77LFHSUlJWN97770LFy7MR29nnnlm86Eho9X8XPIlj6+cPXt2vh48eHDb1zjK5XLNL5G05LCYyWTy+OOPz99s+/pCQRBcc801bTx6xhlnNK+bljVA80UXXTR16tTHH3/8yiuvjMV562JNAAAAADpacXHxL3/5y7D+3//936eeeir/0DHHHBN1d9/qM1/nr9Ke173ZUDDjxo1r+/jKSy655J133snfbH7d87zTTjstX5900klLOxgzCIIPP/zwD3/4Qxt/7qCDDso3P2XKlPPOO6+NiV999dU777wzf/NXv/rV6lul7UWsCQAAAEAEjjvu/8awnj9/fv4oxe22227AgAFRt7ZY8ysXPfzww/X19c0fXW+99fLRYSaTOfXUU3O53JILqa2tPe644y666KLmd7YaWfbv3/+UU04J64ULF26zzTZTp05dcrKxY8dut912bXdeVVV1yy235G9eeeWVJ510UmNj45JTvvHGG7vvvnv+5gknnNB8lM+CJdYEAAAAIAIDBw7cbLPNwnrhwoVh0fZBhR0vP9hlEATTpk3r27fv4Ycf/rOf/exvf/tbEATFxcUXXHBBfoI//vGPW2655YMPPvjRRx9Nnz79k08+eeqpp0455ZTu3bv/6U9/CoIgmUzmF1hTU9NqBnrllVfmg90pU6ZssMEGxx9//EsvvTRt2rQpU6Y8/fTT++677y677JIf07MNRx999H777Ze/efPNN6+11lq//e1v33rrrS+//PKzzz57+umn99tvv5122imdTofTbLLJJm0fBFo4XAkdAAAAgGicf/75RxxxRP5mMpncd999o27qW4qLi3fcccc33ngjvDl//vy//OUvQRDMnj37oIMOCoLgnHPOeeSRR8aNGxdOMGHChKVdOGjo0KFPPPHEVVdddcMNN4T3VFdXN49NQ6Wlpe+8885OO+00ZcqU8J4//vGPf/zjH5dc4AMPPND2RYqSyeSjjz561FFH3XfffeE9CxcuzF+saUmbbrrp66+/XlpaGvVaXy5iTQCANURuxvTs1ClBJrvqi/q/BWazJXV1QRBkKiraZ4FNi8f+z836JjN2ZoevpOVocv7cqFsAgE7kgAMOaH7z+OOP79KlS9RNtfTII48MHTq0xTnjr776algUFRW99tprxx577D333LO0JZSXl998881HHnlkMpnca6+98rHm2LFjW41x+/TpM3HixJNOOumOO+5odYHrrLPOs88+u8UWW+RjzcrKylanLCoquvfee4877rgf/ehH06dPX1qHqVTq4osvPvPMM5uPJVrgxJoAAGuC7Htvp//y53ZfbPitomkVl5I34ntBVY+wzE3/ounfr3XMygEAClZ5efnRRx+dv1jNSSedFHVHrejXr9/UqVNvvfXWp5566s033wzP/p49e3ZjY2N4MffS0tK777770ksv/etf//rcc8+9++67c+fO7dq167bbbrvjjjuOHDlyxIgR+bhwl112yS/5kksuWdrRqaWlpbfffvsVV1zx4IMPvvjiiy+++OK8efPWWWedkSNHHnLIIXvvvXcqlcpkMvnp11lnnTaewm677fbFF198+OGHf//7399444033nhj1qxZxcXFQ4YM2XbbbQ888MDdd9+9op1+ye4wYk0AgDVB09iXom5hTZSIugEA6ATuuOOOpR2TuDStDkkZSiQSbTy60hNXVVWdeeaZZ555ZhvTrL/++mecccYZZ5zR9qJ69+69/B2utdZaJ5988sknn9zqo80vvL7hhhsu88luttlm+cFM1wAuGQQAsEaoWRR1B2ugRN8CugwrAEALc+cuHjxnm222ibqdjuZoTQAAWEIqlRw8pGiPvaPuAwDoXE466aT3339/2LBhQ4YMOeGEE4qK2srunnzyyXy98847R917RxNrAgCsaVI77VK0/w9WfTlNTU3h0Pi9e/dul8YS700IFtWEdXLLbboc+sPI1tGye00ESSc2AQAdbb311rv55ptffvnlIAi23nrrESNGLG3KhQsXNj8pvvmQnZ2EWBMAYI2TSASp1KovJsjl/m857bK0sLF2bxIAYA2y55575usjjjjinXfeafUH5tmzZ+++++7V1dXhzZ/+9Kc9evSIuveOJtYEAAAAgIKw/fbbDxs2bMKECUEQTJs2be211z7++OMPOuig9ddfv6ysrKamZurUqQ8//PCf/vSn/Cz9+/e/4YYbom48AmJNAAAAACgIiUTixRdfHDp06MyZM4MgyGazN998880337y06TfeeOPXXnutrKws6sYjYMAgAAAAACgUPXv2/PTTT0899dS2J0smkxdffPEHH3zQq1evqFuOhqM1AQAAAKCAVFRUXHvttZdeeumYMWOefPLJcePGffjhhzU1NV27dh08ePAuu+zyve99b4899igtLY260yiJNQEAAACg4FRWVu6///77779/1I0UKCehAwAAAAAxI9YEAAAAAGJGrAkAAAAAxIxYEwAAAACImYgvGZTNZhsaGrLZbEVFRdSrAgAAoNDlpn8RdQttSazVJyjpEnUXAHQKEcSa2Wz27bffvuuuu1544YWPPvoovDOXy4XFvffe++677/7yl79cd911o145AAAAhaXxut9F3UKbUqmig49IbbN91H0AsObr6JPQX3311f79+++444433XRTPtNsbsKECVdfffV66613yimnNDQ0RL1+AAAAWG6ZTOaJR4L/HLYCAKtPx8WauVzujDPOGDFixMyZM9uYbOLEiWFxww03bLPNNgsXLox2BQEAAEQo0aNn1C2smFxNTVBfF3UXAKz5Oi7WvOCCC66++uplTjZ+/Ph8PXHixOHDh6fT6UhWDQAAQOSSmw5NbrRx1F0AQMHpoLE1x48ff9lll4V1Mpm85JJLDj/88HQ6vckmm7SY8sUXX7zgggvuueee8ObEiROvuuqqs88+O+oVBQAAEIXi4uLjfpH7emaudlHUrSxV9qMPMy/9M+ouAOhcOijWPPjgg8Oie/fu48ePDy8HNGPGjCWn3GCDDe6+++7jjjtur732Co/TvPDCC0899dTy8vKo1xUAAEAUEonEOn0TUXfRhtzcOVG3AECn0xEnoX/00UeffPJJWD/11FPLc4nzXXfd9cUXXwzrdDqdrwEAAAAAOiLW/Nvf/hYWI0aMGD58+HLOtfPOO++zzz5h/eijj67WDuvq6o444oiDDjro8ssv74AVAgAAAACsio6INceOHRsWv/jFL1ZoxlNOOSUs3n333dXa4VVXXbVo0aJMJpPJZDpghQAAAAAAq6IjYs233norLDbffPMVmjF/QaEPP/xw9bX3yiuvvPnmmx2wHgAAAACAdtERsebChQvDoqKiYoVm7NKlS1g0NDSspt4WLFhw1VVXdcBKAAAAAADaS0fEmt27dw+LBQsWrNCM+Uulr7XWWqujsVwud9lllznxHAAAAADipSNizR133DEs/v3vf6/QjPkLoO+www6ro7Gnnnrqo48+CoJgxIgRHbAeAAAAAIB20RGx5i677BIW119//fLP1djY+Jvf/Cas88FoO/r6669vvfXWIAi++93v/uAHP+iA9QAAAAAAtIuOiDUPPPDAsHjnnXfyB2Au0xlnnDF//vywPuCAA9q3pUwmM3r06CAIqqqqTjjhhEQi0QHrAQAAAABoF0Ud8DcGDRo0dOjQDz74IAiCUaNGjR8/fqONNmpj+kwmc+GFF95www3hzb59+2622Wbt29Jf/vKX6dOnB0Fw4YUXlpSUdMBKAAAAgBVy1RfT1y7gb6zrdeny43XWWqu4OOpGgE6qI2LNIAgeeOCBzTffPAiCmpqawYMH/+53v/vJT36SzWZbTFZbW/vPf/7zjDPO+PTTT/N33nfffe17NOWUKVMeeOCBIAj233//wYMHd8waAAAAgBXyl29mR93CMtw2Y+a/t9+62BmQQBQ6KNYcOnTo//zP/1x00UVBEGQymV/96le/+tWvUqlUfoJDDz30rbfemjJlSosZDzvssN13370dO0mn0+Hp52uttdbRRx+9KotasGDBu+++2/Y0TU1N4b+NjY3t+CxWt+aJczabjVfznUf4v4vC0eIVSafTBrgoKJlMJvCZVvAymYwXaKXlcrl8nclksu2xJsM3ThAE7fW6NG/S+3FVNN9by+Vy1mRhampq6jw7A7lv7wg1NjYGqQ76srn8ltxby3/KFY5sUzrqFlbMh7V1b8ydt0Nl11VflL215sIt5pJHgwHNddyW5oILLpg/f/4f/vCH/D3NNyEPPvjgkrOMHDnyz3/+c/u2ceutt86bNy8IgosuuqioaJWe/tSpU88888y2pxkwYEAQBPX19QsXLmzfJ9JhMplMfJtfs9XW1kbdAm2prq6OugVakU6n0+mYfVvoVOrr6+vr66PuIq4qstn8oOnpdLq+XTff7bUz0Hz3L51O28doF/bWClZdXV1dXV3UXXSQ4vr60mY3q6urc+lC/w1+0aJFUbfQio2y2bJkoi6bW/VFdZgZC6sX5totfWtqavKZFvxni1mAyTsUlI6LNROJxNVXX/3//t//++EPfzh79jIOpE+lUrfccstPf/rTZLI9L2o0YcKE5557LgiCww8/fL311uuw5w4AAADLVJ5M3r/+gN9+PXtaAf8Qm87lZjWJ24DodfR5AXvsscf06dOff/75a6+99tlnn11ygk022eTMM888+OCDu3Xr1r5/uq6u7tJLLw2CoH///j/84Q87+IkDAADAMo2oKH98o4I+CufD+obvfPp51F0AdHisGQRBSUnJvvvuu++++2az2Xnz5s2cObOurq64uLhXr15rr7128Wq7htpVV10VngNy0UUXNR/WEwAAAACIlyhHcU4mk7169erVq1cH/K2xY8e++eabQRD87Gc/W2edddplmZtuuuljjz3W9jRnnHFGEATl5eU9evTogKfZXhYtWpQfe66oqKiysjLqjviW+fPn53K5rl27rr6fAVgJjY2NNTU1+ZvdunVr32E0WEW1tbUNDQ0lJSUVFRVR98K3hGNeh8rKykpLS1dhYZ1aJpXKj8TWpUuXsvbY98gP2theezKp1Jf5uqSkJF47SAWlpqYmf0mNVCpVVVUVdUd8S7i3VlFRUVJSEnUvHSRbXt58bMXu3bsHZeVRN9VSOp1uPp5mVVWV411WTrfabw0aW1lZ2aNHO5xtGe6tFRcXd+3aDhcgirvwP+cqXhEE1nid4h2yYMGC3//+90EQDBo0aP/992+vxZaUlPTr16/tacJLHyaTyXhtL5tfsTGRSMSr+c4gkUjkcrnY/b9a47UIMVOplFizoIQvh8+0AueTbVU0H+Ssvf6r5y9c3l6vi32M9mJNFrjOuLeWTDaPNVOpVFB4z73F1VdSqVQneoHaVYu93Pb6r25vrbnwc775pz2wpE4Ra7711lvhBuzTTz/9/ve/v+QE2ez/bYLffPPNgw46KKxvueWWtddeO+reAQAAAICWOkWs2VyLH+jamCB/eAIAAAAAUFA6ItY89NBDm5qaVnEhDz/88ErPu/baa++6665tTDBr1qyPPvooCIKuXbtuvfXW4Z3G9gIAAACAwtQRsebf/va3/PVnIjFs2LBhw4a1McFnn312+umnB0Gw2WabnXnmmRG2CgAAAAAsk8tZAAAAAAAxU9Bjax5wwAFVVVVRdwEAAAC07v2a2vJUOxwyVV9f39DQUNSYrmjX61z0KynZqMwQc7Bm6ohYc9asWcucJpPJ1NbWTps27b333rv66qsnT54cBEFdXd1f/vIXY1wCAABAYTrjsylRt7AMh/Xpfc+QwalEIupGgHbWESehd1sOPXv2HDBgwM4773zyySd/8sknl19+eRAEzz333G677RbtuJwAAABAfP3lm9lvVy+Kugug/RXi2JrJZPLss88+5ZRTgiB48803f/3rX0fdEQAAABAEQbBuly6xO/JxSn1D1C0A7a8QY83Q5ZdfnkwmgyC45pprvvrqq9X6twYOHPjYY4899thj559/ftTPGwAAAApXt6LUpRuuF7NcE1gTFe4lgyoqKvbbb7/HH388CIJ77733zDPPjLojAAAAIDh7vQHH9l3ns7r6dlxmXV1dQ0NDcXFxRUXFqi9tVjo9asLEyFYQ0CEKN9YMgiAfaz766KNiTQAAACgQvYqLehV3bccF1qQSdalESUlJVVU7LParhsbIVg2sslwu9/bbbz/wwAOvvPLKxIkTM5nMJptssuuuux5xxBHbb799eHJzG6ZNm3bnnXc+/vjjH374YXFx8YgRI/bff/9DDz20W7duy/zTmUzm+eefv/fee1955ZWvvvqqT58+//Vf/7X//vvvvffeRUVtpYh33HHH8ccfv8zljx07dvvtt2+vFVXQsWaPHj3C4t///nfUvQAAAADA6vX5558fdNBB48aNa37ne++9995771133XVbbLHF3//+9w022KDVebPZ7Nlnn/273/2u+Z1PPvnkk08+edJJJz3yyCP7779/G3964sSJ++6777Rp0/L3TJs27ZZbbrnlllt69er1xBNP7LTTTkubd8yYMR1/0e/CHVszCIKpU6eGRWOjn1kAAAAAWJN9/PHHgwYNymeavXv33m+//fbbb7/8kX/jx48fPHjwpEmTlpw3l8v9/Oc/z2ealZWV/+///b9dd901vJnJZA444IB77713aX96woQJQ4cOzWeaG2+88fe///3hw4eHN+fMmTN8+PCnn356abM/++yzHb+6CjrWvOeee8Ji8ODBUfcCAAAAAKtLQ0PDHnvskclkgiDYeOONx48fP2vWrCeeeOKJJ56YM2fOG2+80b9//yAI0un07rvv3tDQ0GL2Rx999I477gjrBx98cP78+Y899ti//vWvmpqak046Kbz/yCOPzB9E2OJPf+c73wnrESNGfPHFF5MmTXr44YdfffXV6urqo48+Onxo1KhRc+bMWXL2mpqab775JgiC7t27Z7PZ3NK14xnoQSHHmk8++eT48ePDeu+99466HQAAAABYXf7yl7/MmDEjCIL+/fuPGzdu2LBh+YcSicQOO+zw/vvvV1ZWBkEwY8aM++67r/m8TU1NP/3pT8P6mWeeOeSQQ/JDcJaXl994441nnHFGePO0005b8k//7//+7/z584MgGDRo0AsvvDBgwID8Q127dr399tv/67/+KwiCbDZ7/fXXLzn7Z599FhajRo1KJBIdtsYKMdasra298cYbR40alb+neQ0AAAAAa5jLL788LG677bby8vIlJ+jevftNN90U1i3ixWeffTbMJbfaaquRI0e2uvDS0tIgCP7+97+HR1Y2d+WVV4bFzTffXFJS0uLRRCLx29/+Nt/bkgvPnzXfwQcmdsQlg0aNGtXU1NT2NLlcLp1Oz5kzZ/r06S0OZ+3du/duu+3WkSsFAAAAADpMTU3Nxx9/HNZt5GB77rlnWLz33nvZbDZ/SOadd94ZFmeddVarMxYXF5988slXXXVVEAR/+9vfml+1PJPJnH322a+++uqYMWN22WWXVmffcMMNw2L69OkNDQ1dunRp/uhLL70UFtttt11HrrSOiDWfe+65VbkW0hNPPNH2JeQBAAAAIL4aGhqOOOKISZMmTZ8+vaysbGmTNX8oH2vmcrnHHnssvHPEiBFLm3e//fYLY82HHnqoeayZSqVOOOGEE044oY326urqmk/f4tH89YIGDhzYkSutEE9Cb+7uu+/ecccdo+4CAAAAAFaXnj173nvvvW+99dZXX33VxmRTpkwJi969e+ePApw3b15jY2NY9+vXb2nz5q/I/eKLL65oe2PGjAmLvfbaq8XRh7W1tdOnTw+CYOjQoclk8qmnnjrmmGMGDhxYVla20UYb/exnP3vppZey2ezqWGkFehTksGHDjj766GOOOSZ/AXsAAAAA6MxuvvnmsDjwwAPzd86cOTMs+vbtu+ShlHk9e/YMi0wm09jYuOQYmkvzxRdf/PznPw/rM888s8Wjn3/+eVjMmTOnR48eNTU1+YemTJkyZcqU22+/fejQoU8//fS6667bvmujI2LNefPmLeeUiUSiqKiouLi4I6+aBAAAAEDHy372SZBujLqL5VNekVxvg2hbmDx5cv6KPSeeeGL+/vxVatZbb702Zm8+IOaiRYvyKefSZDKZr7766s9//vOFF14YHm75k5/85Hvf+16Lyd57772wyKerG2200VZbbTVv3ryxY8eGh5F+8MEHAwcOHDdu3GabbdaOK6QjYs2KiooO+CsAAAAAxEjTw3/JzZkVdRfLJbnRxsnjT4mwgYaGhn322Ses999//2222Sb/UHV1dVi0cQZ6EATJZDKVSmUymXCWtmPN3r17N7+mdzKZvPrqq0899dQlj0R85ZVX8vVZZ511zjnndOvWLbyZyWSefvrpww47rKamJp1ODx8+fMaMGa1e5H3lFPrYmgAAAADQmTU1Ne27776ffPJJEAQVFRV33XVX80dra2vDoo1rDYXykWIYbrbx55pnmkEQ9OnTp6ioqPkJ5nmDBg0aOXJk7969H3zwwd/+9rf5TDMIglQqNWrUqEmTJpWWlgZBsHDhwtGjR7fjahFrAgAAAECBamxs3GeffcKL9iSTyVdffbV79+7NJ1j+sRzzU7Z9DZ/q6urevXvvt99+++23X69evYIgmDlz5i9+8Yu11177tddeazHxGWec8cwzz8yaNeuQQw5pdWn9+vW79dZbw/qaa67JX91o1Yk1AQAAAKAQ1dXV7brrrs8//3wQBMlkcuzYsVtssUWLafKDZtbX1y9zaS1maVWPHj1mzZr1xBNPPPHEE7Nnzx4/fnw4JmZtbe3OO+8cHjS6QvKJZzqd/uijj9pr5RToldABAAAAWLMV//ykoM2zoQtIcXHH/81vvvlmxIgRn376aRAEJSUlb7311pKZZhAEvXv3Douvv/66jaVls9l0Oh3WKzTA5bBhw959991hw4aFgeYxxxzTfDzN5VFWVrbJJpt8/PHHQRB8+OGHrT6LlSDWBAAAACACiZ69om6hcE2YMGHEiBHh5YCqqqrefffdgQMHtjplnz59wuKrr75qY4ENDQ35ekWv792lS5d77713hx12CIJg7Nix8+fPb3Ei/DINHjw4jDXnzZvXXquo3WLNUaNGNTU1tdfSlvTMM8+svoUDAAAAQIF49NFHDzrooLAeNGjQq6++utZaay1t4vw1zadOnZrNZpPJ1secnDt3bliUlJSE1/BZIc2vvT5t2rR8rNnU1FRXV9fY2BiOwrk0+esarWii2oZ2izWfe+65/IGsAAB0vKZEYlJFVVMikUoVpxbVrPoCM5lMdX1DEATd22NpQRDUxuUsMwCA6Nx6660nnHBCWO++++5PPfVU25c479atW1VV1cKFC7PZ7OzZs/MHb7YwadKksNhzzz1XoqtUKlVcXBymf/kDP//xj39873vfC4Kgd+/es2bNamP2d955JywGDRrUXivKSegAAGuCt7tW7b/1d+aUlPzn9rioOwIAYIVdccUVZ599dlgfe+yxN998cyqVanuWRCLxgx/84I477giC4M033xw1alSrkz399NNhsd9++zW/f+rUqddcc824ceN69+790EMPLe2v1NbW5o9oXGeddcIivJRQEASzZ8/++uuv11577VbnnTFjxvz588N6yJAh7bWuXAkdAGBNcOGAQYszTQAAYujPf/5zPtMcPXr0H//4x2VmmqGDDz44LK688spWJ0in0zfeeGNYt8g9c7ncNddc8+KLL/71r3+dM2fO0v7EE088ERbl5eX9+vUL6379+vXo0SOsw1y1VVdddVVYjBgxYkUH5WxDu8Wa8+bNW7Q6tVefAABrpM9KV+ByloVg/dIuUbcAAFBAJk+efNRRR4X16NGjL7roouWfd++99w4vbv7yyy8/+eSTS05wwQUXhKNbfuc739lggw2aP7T++uuvv/76YX3CCSfkcrklZ585c+YxxxwT1hdeeGE+bE0kEpdccklYn3feeV9++eWS877++uv5WPO6665rxzXWbrFmxWrWjs8ZAIBorV/a5YR+60TdBQBAocjlcocffnhYf+9737vwwgtXaPbi4uIbbrghrEeNGvXnP/85m82GNxsaGs4444wrrrgivPmnP/2pxbyJROLOO+8M67/+9a9HHXVU84uVZ7PZp59+epNNNglT0Y022uj0009vPvuxxx673nrrhVNutdVWb7zxRv6hpqam2267bfjw4eHNn/zkJ82vO7TqjK0JALCm+X9N9aduu+2qLyeTyYQnzXTr1q0d26tIpbbt2rUkmYhq/QAAFJpXXnnlzTffDOt//vOfXbos+7yWBQsWNL+U0NFHH/3oo48+9thjQRAcddRRp5xyysiRI2tqap599tnMfy7beMMNNwwePHjJRe2+++6XXnrp+eefHwTB3Xfffffdd2+99dabb775nDlzXnrppZqa/7t6ZO/evV955ZWSbw98VFJSMmbMmCFDhjQ2Ns6ZM2ennXYaMGDArrvuOm/evBdeeKGxsTGcbK+99rrtttvad6WJNQEA1jQDMpnv9ui+6stpamqaH+SCIOjdHksDAGBp8sdLBkGQzWbzx1ouv0Qi8cgjj/z617+++uqrgyBYuHBhi+v//PGPfzz22GOXNvt55523ySab/PSnP62urg6C4L333nvvvfeaT3D44YffcsstVVVVS8670UYbTZ48+YADDggvd/7ll1/ef//9LRZ+8cUXJ5PtfI0flwwCAAAAgCi99dZbq76QVCp11VVXTZs27YILLthuu+2Ki4vLy8t33nnnq6++es6cOW1kmqGDDz541qxZjz766GGHHbb++usnk8mqqqq99trr8ssvnzJlyn333ddqphnq37//W2+99frrr5944ombbrppKpWqrKzcZ599rrnmmjlz5lx66aXtnmkGhX+05qJFi1599dXLLrvspZdeiroXAAAAAGh/48ePb69FrbvuuhdffPHFF1+8EvN26dLlgAMOOOCAA1Zi3kQiseOOO+64446rby210KGxZn19/aOPPjpmzJivv/56wYIF6XS6+aO5XC6Xy2Uymfr6+gULFixYsGDhwoUrccwtAAAAALBm67hY8/HHHz/44IPzA4UCAAAAAKycDoo1x40bt//++0f9ZAEAAACANUFHXDIol8sdcsghKzFjVVXVCSec8NBDD82cObOjVwwAAAAAUKg6ItacMGHCp59+GtZ9+/Z9/vnn582bt2jRoi222CK888EHH1ywYMGcOXM++OCD+++/P39/TU3NOeecc/DBB6+99tpRrygAAAAAoFB0RKz59NNP5+t33nlnzz337N69e0VFxc9+9rPwztdff72qqqpnz56bbbbZYYcdNm7cuAsuuCAIgkwmM2rUKFcNAgAAAACa64hYc9y4cWFxxBFH9O3bN3//8OHDw+LRRx9tPn0ikbj44ouPOeaYIAgmTJhw//33R72WAAAAAIAC0hGx5ttvvx0WLUbY3HjjjcNi8uTJtbW1Lea6/vrrU6lUEATHH398U1NT1CsKAAAAACgUHRFrfv3112ExcODA5vd37969qqoqrPODb+ZVVFQcd9xxQRDU1NS88sorUa8oAAAAAKBQdESsmU6nw6KysrLFQ7vssktYfPTRR0vOOGrUqLD4xz/+EdUKAgAAAAAKTUfEmj169AiLfL6Zt9VWW4XFhAkTlpwxf5b6G2+8EdH6AQAAAAAKTkfEmltssUVYzJgxo8VDm222WVjkx99srry8PCzeeuutqFYQAAAAAFBoOiLW3HrrrcNizJgxLR7Kj7b54osv5nK5Fo8uWrSoRQEAAAAA0BGx5ne/+92w+N3vfldXV9f8ofXXXz8s6uvrZ86c2WLG8ePHh0XPnj2jXU0AAAAAQOHoiFhz5513TiaTQRDU1NTsvffeCxYsyD+09tprFxcXh/Wtt97afK5cLnfppZeG9TbbbBP1igIAAAAACkVHxJplZWVnn312WI8dO3attda68MILJ02aFARBMpk8+uijw4f+53/+569//Wt4KnpjY+MvfvGL/NGae++9d9QrCgAAAAAoFB0RawZBcP755/fp0yes0+n0JZdcstdee4U3zzzzzPxkhxxySM+ePXfaaaeuXbvedNNN+ft/8IMfRL2iAAAAAIBC0UGxZllZ2dtvv92jR4/8PfnzyjfeeOP8AZtBEMyfP/+NN95Ip9P5ew4//PANN9ww6hUFAAAAABSKog77S+uuu+60adMuvPDCa6+9NpvNDhs2LP/QH//4x6+++uq5555bcq5hw4b97//+b9RrCQDo3Orrm559IvvF1CCXi7qVpRu0RdQdAABAx+m4WDMIgq5du1599dWXXXbZiy++uM466+TvLy4ufuqpp6677rpzzz23vr4+vDOVSp1//vnnnXde/ppCAACRSD/yl+y/3426i2UZKNYEAKAT6dBYM1RWVrbvvvu2uDOVSp1++umnnXba1KlTZ82a1b179w033FCgCQAUgtynk6JuYQWlUlF3AAAAq1cEsWYbksnkhhtuaCRNAKCg5DKZqFtYMYmevaJuAQAAVq/CijUBAApcYu11Euv0i7qL1pR0WdxkZVXU3QAAwOrVEbHmj3/845NPPnmHHXZIJjvowusAAKtJcvOtir73X1F30YrE6+8E/xmjHAAA1ngdkTM+8MADw4cP79279xVXXDFjxoyonzIAAAAAEG8dd/jkvHnzzj777H79+o0YMeLJJ59sbGyM+rkDAAAAALEUwVnhr7766qhRo7p27Xr66ad/9NFHUa8BAAAAACBmOiLW/PDDD88777yKiormd6bT6WuuuWbIkCEDBw684447Fi5cGPWqAAAAAADioSNizYEDB1566aULFix4+eWXDznkkBaPTp48+ac//Wm3bt0OOeSQ1157LZvNRr1OAAAAAICC1nEnoadSqV122eXBBx+srq6+7777hg0b1mKCv/71rzvvvHOvXr0uv/zyr776Kuo1AwAAAAAUqAjG1uzatevhhx8+fvz4adOmXXbZZT169Gj+6Pz5888999z+/fvvtNNOjz/+eENDQ9SrCAAAAAAoLBHEmnnrrrvuueeeO3v27DfffPPoo49u8egbb7yx//77V1RUnHrqqRMnToywTwAAAACgoEQZa/5fB8nk9ttvf8cdd9TW1j722GN77LFH80czmcz1118/dOjQqNsEAAAAAApF9LFmXllZ2f/7f//vhRdemDdv3r333ltVVRV1RwAAAABAISqKuoFvyWaz77///v333/+nP/1p4cKFUbcDAAAAABSiQok1P/vss7vuuuv666+fP3/+ko8eeeSRUTcIAAAAABSKiGPNOXPmPPLII1deeeWnn3665KObbLLJ+eeff+CBB3bt2jXaPgEAAACAwhFNrNnQ0PDPf/7z97///YsvvrjkoyUlJaeccsrxxx+/8cYbR7t2AAAAAIAC1KGxZjabfeedd26++ea77rorm80uOcGIESPOO++87373u8XFxVGvGQAAAACgQHVQrDl58uS777776quvbvVCQD169DjrrLN+8pOf9O3bN+oVAgDQ0tclXU7bbJu3uvXMJhKJki7Ba29F3VErZjY2Rt0CAAB0nI6INYcOHTpx4sRWHzrkkENOP/30HXfcMZlMRr0qAABad8KmWz3da+3FtxsEiAAAELGOiDU/+eSTFvdsuOGG559//sEHH1xVVRX1GgAAWIY3uvWIuoUV060oFXULAACwenXo2JqpVOrEE0888cQThwwZkkgkon7uAADLJRPEab+lLJk8ZK3eUXcBAACrVwfFmjvssMN55503cuTILl26RP2UAQBW3g65zC7rrRt1F0tVlSo6qHfPLbpWRN0IAACsXh0Ra06ZMqV///5RP1MAgHawd7bp0oEbRt0FQEHLzZ8X1NdH3cUS0unkokVBEGQrugYpg3UAxF5HxJoyTQAAgM6j8Zorom6hdeGh7Lnikvq9/yvYZbeo2wFoXS6Xe/vttx944IFXXnll4sSJmUxmk0022XXXXY844ojtt99+mZfdnjZt2p133vn4449/+OGHxcXFI0aM2H///Q899NBu3bqtRDPV1dXrr7/+okWLRo0a9cgjjyxtsjvuuOP4449f5tLGjh27/fbbt9eK6tCxNTutXC6XzWaj7mLFGo5v852Hl6bQNH/jBEHg1Sk04QvkjVPg4vECxaLJdpJ/pp3nKceFjU4sxOMzrf2ebNQtrIBEurH0H09md9zZJR8KSvvurbVYSEzfj/F6Z9FePv/884MOOmjcuHHN73zvvffee++96667bosttvj73/++wQYbtDpvNps9++yzf/e73zW/88knn3zyySdPOumkRx55ZP/991/Rfn70ox/NmzcvCIKmpqY2JhszZkw6ne7gdSXWXL0ymUwQBDU1NXPnzo26l5XU1NQU3+bXbNXV1VG3QFvmz58fdQu0orGx0WdaIautra2trY26i2VId8otYyd8yjFib61gLVq0KOoWOk4qSJZH3cMKSaTT1V9+ke3eI+pGaCmdTrfLZ9r89Lfyl0WLFs1NxSnFDvOjtlMk1kgff/zx0KFDwzQpCILevXvvuOOOQRC8+uqrYbY4fvz4wYMHv//++4MHD24xby6X+/nPf37HHXeENysrK3fffff58+e//PLLQRBkMpkDDjjgnnvu+dGPfrT8/Tz44IOPP/748kz57LPPdvzqSq76IgAAAOjMsuttkFl3/ai7AIi3hoaGPfbYI8w0N9544/Hjx8+aNeuJJ5544okn5syZ88Ybb4TDPKbT6d13372hoaHF7I8++mg+03zwwQfnz5//2GOP/etf/6qpqTnppJPC+4888sipU6cuZz+zZs068sgjl2fKmpqab775JgiC7t27Z7PZ3NK14xnogaM1V7dUKhUEQXl5eY8ecfoZcNGiRfkjh4uKiiorK6PuiG9ZsGBBNpvt2rVrcXFx1L2wWGNjY01NTf5mt27dljniCR2prq6uvr6+pKSkosIVogtL+LNzqKysrLS0NOqOlqG4qChem/VVkclkFi5cGARB53nKcVFTU9PY2BjWqVSqqqoq6o74lnBvraKioqSkJOpeOtBxp+SmfxFUL4y6j6Vq+nxKYuyL+Ztdu3ZN+XArJOHeWnFxcdeuXdthaQ2NzW9WVFTEa1sWhglFRUKbzuUvf/nLjBkzgiDo37//uHHjyssXHwefSCR22GGH999/f7311quurp4xY8Z99913zDHH5Cdoamr66U9/GtbPPPPMyJEj8w+Vl5ffeOONZWVlV111VRAEp5122qOPPrrMZrLZ7AEHHLCc55V/9tlnYTFq1KiOHN/DO6QjJJPJVKwutNf8v2AikYhX851H7P5frfFahJipVEqsWVDCTzafaQUuHp9snel/UX5Ir87zlOPC3losxOMzrR2lUsGGA6Nuoi3ZXC43dvHNTvcCFbz23VtrsZDYvdz5tRF1I3Soyy+/PCxuu+225plmXvfu3W+66aYf//jHQRBcf/31zWPNZ599NhwJbauttmqeaTZf+I033lhfX//3v//9m2++6dOnT9vN3HTTTa+99loQBIcccshDDz3U9sT5kUD33nvvjlxjvnIDAAAAQJRqamo+/vjjsN5tt92WNtmee+4ZFu+9917zC2HdeeedYXHWWWe1OmNxcfHJJ58c1n/729/abmbKlCmnnHJKEATHHHPMr3/962U2/9JLL4XFdttt15ErTawJAAAAAFFqaGg44ogjtttuu759+5aVlS1tsuYP5WPNXC732GOPhfWIESOWNu9+++0XFm0ffdnU1LTvvvsGQdC7d+8bb7xxeU5DzF8vaODADj1sX6wJAAAAAFHq2bPnvffe+9Zbb3311VdtTDZlypSw6N27d3701Xnz5uUH3e7Xr9/S5s1fPP3FF19s40/8z//8T3jc6JNPPtlGwJpXW1s7ffr0IAiGDh2aTCafeuqpY445ZuDAgWVlZRtttNHPfvazl156qfmBpe3I2JoAAAAAEAM333xzWBx44IH5O2fOnBkWffv2bWMY2Z49e4ZFJpNpbGxs9bp2//73vy+99NIgCH75y1/usMMOy9PS559/HhZz5szp0aNH80vpTpkyZcqUKbfffvvQoUOffvrpddddt33XhlgTAAAAgAiMmb+gNrNajuNrd72Ki3aqqoy2h8mTJ992221hfeKJJ+bvnzNnTlist956bczepUuXfL1o0aJ8ypnX0NAQnn6+3nrrXXHFFcvZ1XvvvRcW+XR1o4022mqrrebNmzd27NjwMNIPPvhg4MCB48aN22yzzdpxhYg1AQAAAIjAcR9/+mldfdRdLJfdu3cbs9XmETbQ0NCwzz77hPX++++/zTbb5B+qrq4OizbOQA+CIJlMplKpTCYTzrJkrPmLX/xixowZQRA89dRTrR7L2apXXnklX5911lnnnHNOt27dwpuZTObpp58+7LDDampq0un08OHDZ8yY0epF3leOsTUBAAAAoHCFl/H55JNPgiCoqKi46667mj9aW1sbFsscCjMfKYbhZnNjxowJDwUdPXr00KFDl7+3QYMGjRw5snfv3g8++OBvf/vbfKYZBEEqlRo1atSkSZNKS0uDIFi4cOHo0aPbcbWINQEAAACgQDU2Nu6zzz5jxowJgiCZTL766qvdu3dvPkEikVjOReWnbHENn+rq6gMOOCAIgk022eS8885bofbOOOOMZ555ZtasWYccckirE/Tr1+/WW28N62uuuSZ/daNVJ9YEAAAAgEJUV1e36667Pv/880EQJJPJsWPHbrHFFi2myQ+aWV9fv8yltZgldOSRR4Znsj/11FP5C6y3o3zimU6nP/roo/ZarLE1AQAAAIjAs1sMTedyUXexXMqSERwa+M0334wYMeLTTz8NgqCkpOStt95aMtMMgqB3795h8fXXX7extGw2m06nw7r5AJcPPfTQY489FgTB1VdfvdFGG62WtVdWtskmm3z88cdBEHz44YetPouVINYEAAAAIAIblZVG3ULhmjBhwogRI8KDKKuqqt59992BAwe2OmWfPn3C4quvvmpjgQ0NDfm6oqIiLGbNmvWjH/0oCIJtt932tNNOW31PZ/DgwWGsOW/evPZaplgTAAAAAArIo48+etBBB4X1oEGDXn311bXWWmtpE+evaT516tRsNptcyoGlc+fODYuSkpLwGj5BEDz++OPhIZzvvPNO/s7m8hcXevzxx/OXR//444833HDDsG5qaqqrq2tsbOzVq1cbzyh/XaN8orrqjK0JAAAAAIXi1ltvzWeau++++/jx49vINIMg6NatW1VVVRAE2Wx29uzZS5ts0qRJYbHnnnu2OkG6Nc0vLpS/M/efoQP+8Y9/FBcXV1VVbbrppm0/qXfeeScsBg0a1F4rytGaAAAAAFAQrrjiirPPPjusjz322JtvvjmVSrU9SyKR+MEPfnDHHXcEQfDmm2+OGjWq1cmefvrpsNhvv/3yd2600UaHHXZYGwufOnXqa6+9FgRBjx49Ro4cGd6ZP+Jys802C4vZs2d//fXXa6+9dqsLmTFjxvz588N6yJAh7bWuxJoAAAAAEL0///nP+Uxz9OjRF1100XLOePDBB4ex5pVXXtlqrJlOp2+88cawbj7B7rvvvvvuu7ex5HfffXfbbbcNgmCXXXa5//77Wzzar1+/Hj16hMNl3nHHHfnmW7jqqqvCYsSIEd27d2+v1eUkdAAAAACI2OTJk4866qiwXqFMMwiCvffeO7y4+csvv/zkk08uOcEFF1wQjm75ne98Z4MNNmivnhOJxCWXXBLW55133pdffrnkNK+//no+1rzuuuvacY2JNQEAAAAgSrlc7vDDDw/r733vexdeeOEKzV5cXHzDDTeE9ahRo/785z/nx8RsaGg444wzrrjiivDmn/70p/bt/Nhjj11vvfWCIMhms1tttdUbb7yRf6ipqem2224bPnx4ePMnP/nJNtts045/2knoAAAAABClV1555c033wzrf/7zn126dFnmLAsWLCgrK8vfPProox999NHHHnssCIKjjjrqlFNOGTlyZE1NzbPPPpu/mvkNN9wwePDg9u28pKRkzJgxQ4YMaWxsnDNnzk477TRgwIBdd9113rx5L7zwQmNjYzjZXnvtddttt7Xvn3a0JgAAAABE6c4778zX2Ww2vRxaLCGRSDzyyCO/+tWvwpsLFy586KGHnnrqqXym+cc//vHkk09eHc1vtNFGkydPDofgDILgyy+/vP/++5955pl8pnneeec999xzxcXF7ft3xZoAAAAAEKW33npr1ReSSqWuuuqqadOmXXDBBdttt11xcXF5efnOO+989dVXz5kz59hjj119/ffv3/+tt956/fXXTzzxxE033TSVSlVWVu6zzz7XXHPNnDlzLr300mSy/UNIJ6EDAAAAQJTGjx/fXotad911L7744osvvrhdlrbNNtvkcrnlmTKRSOy444477rjjalpFS3K0JgAAAAAQM2JNAAAAACBmxJoAAAAAQMyINQEAAACAmBFrAgAAAAAxI9YEAAAAAGJGrAkAAAAAxIxYEwAAAACIGbEmAAAAABAzYk0AAAAAIGbEmgAAAABAzIg1AQAAAICYEWsCAAAAADEj1gQAAAAAYkasCQAAAADEjFgTAAAAAIgZsSYAAAAAEDNiTQAAAAAgZsSaAAAAAEDMiDUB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tn///kOHDt1tt9023njjRCLR9uw2OgBxJNbk/+RyubvuuuuRRx5pfufbb7/99ttv33zzzeeee+4OO+wQdY9QiCZMmJDJZKLuAmLg+eefnzRpUhAEuVyu7SltkiBv+d84gU0Sndg333zzm9/8ZvLkyc3vnDx58uTJkx9//PENNtjg/PPP79OnT6vz2ugAxJeT0AmCIMjlctdff31+W15WVrbDDjsMHTo0vJnNZi+99NIXX3wx6jahEL377rtRtwAxMH369Ouuu255prRJgrzlf+OEbJLonKZPn37cccflM82qqqrttttuu+2269q1a3jP559/fvzxx0+fPn3JeW10AGLN0ZoEQRC8/vrr//znP8P6rLPO2nnnncPTNBoaGu64446nnnoqCIKrr756s802W9qPnNA51dfXL1iwIAiCioqK++67b5nnN0HnNGfOnDPOOGM5J7ZJgtAKvXECmyQ6q3Q6fe6552az2SAI+vXrd84556y//vrhQ7lc7pNPPrn88svnzJmTyWTOPffc2267rbi4uPnsNjoAseZoTYJMJpM/EGD06NEjRozI7wd36dLlhBNOOPDAA8Obf/rTn6JuFgrLzJkzw2L77bf3BRJaNXXq1JNOOqm2tnZ5JrZJgtAKvXFCNkl0Ti+//PK8efOCIOjVq9e1116bzzSDIEgkEoMHD77hhhvKysqCIJg3b95LL73UfF4bHYC4E2sSvPfeezU1NUEQbLTRRttss82SExx11FElJSVBELzxxhvhUQBAKH+601ZbbRV1L1Bwcrnco48+esopp9TV1QVBUFpausxZbJJgJd44IZskOqeHHnooLE455ZQuXbosOUFFRcWJJ54Y1k888UTzh2x0AOJOrEnw/PPPh8UPfvCDVidIpVL/9V//FdavvfZa1P1CAXn//ffDwiVloYXp06efeeaZt99+exAEiUTiwgsvHD58+DLnskmik1u5N07IJolOqL6+Pj9i5uabb760ybbYYouwmDx5cvOrb9noAMSdWLOzy+Vyb7zxRlgPGTJkaZNtv/32YTF27NioW4YC8t5774XFOuusE3UvUEAymcyJJ54YXr55rbXWuuWWW7bbbrtlzmWTRCe3cm+cPJskOqF0Or3bbrsNGjSoR48e4WGVrWr+UDgKZ2CjA7BGcMmgzm7RokVNTU1h3bNnz6VN1q9fv7CYMGFC1C1DoWhoaJgzZ04QBOutt14ymXz77bfHjh37wQcfzJ07t0ePHsOGDdtzzz2HDh1qgDM6s0MPPfTQQw8tKlqu/Q2bJAit0BsnZJNE51RZWbk8V9b6+uuvw6KqqiqVSoW1jQ7AGkCs2dnNnz8/LHr06JFMLvXo3crKyrDIZrNNTU0rtJ8Na6pvvvkmLKqrqw8//PD6+vr8Q19//fXXX3/9z3/+c7311hs9enTv3r2jbhY62h577HHMMcd07959+WexSYKVeOOEbJKgDU8//XRY7LTTTvk7bXQA1gBOQu/sFi5cGBZrrbVWG5MVFxfn63AAe+Czzz4Li3nz5oVfINdZZ53hw4cPGzYsv8s7bdq0Y4899osvvoi6WehQqVTq9NNPX9FoxiaJTm7l3jghmyRYmpkzZz733HNhve++++bvt9EBWAP4ramzy2+be/Xq1cZkiUQimUyGI9HU1dXlf7SEzuzDDz/M1z/4wQ8OOeSQ8vLy8GY2m33nnXd+97vf1dfXZzKZM88886677mr16pxAnk0SrDSbJGhVOp0ePXp0WO+www4DBw7MP2SjA7AGcLRmZ9fQ0BAWbYyxHcrv/uaH2YZOrm/fvttss01VVdVZZ5111FFH5b9ABkGQTCa33377W265JXxn1dbW3n///VH3C4XOJglWmk0SLCmTyYwePfqrr74KgqC0tPT0009v/qiNDsAaQKzZ2S3/yPH5KXO5XNRdQ0E48MADR48efc8994wYMaLVCXr27HnSSSeF9d///vf8sPRAq2ySYKXZJEELTU1No0ePDq/zk0gkrrzyyoqKiuYT2OgArAHEmp1dfrCYxsbGtqfM/57ZfHwZoG277LJLWGQymS+//DLqdqCg2STBamWTROfR2Nh49tln//vf/w7+k2lusMEGLaax0QFYA4g1O7uqqqqwyF8KsFW5XC6TyYS1wZhg+ZWUlPTv3z+sXaUB2maTBKuVTRKdxIIFC0455ZRJkyYFQVBUVHTttddusskmS05mowOwBhBrdnbdunULi7lz57YxWTqdztc257BC8t8hFy1aFHUvUNBskmB1s0lijTd16tTjjjtuxowZQRCUl5ffdNNNSx6nGbLRAVgDiDU7u/y1/L755ps2Bouprq4Oi6KiomUOqg2dRCaTqaury787liZ/4lJpaWnULUNBs0mClWaTBEEQvP7666ecckp4ifO+ffveeuut66yzztImttEBWAMURd0AESsvLy8vL6+trc3lcgsXLsz/aNlCeAHBIAi22GKLqFuGgjBu3LgLL7wwCIKqqqp77rmnjSk//fTTsOjbt2/UXUNBs0mClWOTBEEQPPPMMzfddFNYDxs27KKLLmo7hbTRAVgDOFqzs0skEjvvvHNYhwPQtOqdd94Ji+233z7qlqEgrLvuumGxcOHCNoZkmjdvXk1NTYtZgFbZJMHKsUmChx9+OJ9pjhw58pJLLlnmkZU2OgBrALEmQX5z/sgjj7Q6QSaTefLJJ8Pa5hxCPXv27Nq1a1j/85//XNpkf/vb38JiyJAhFRUVUXcNhc4mCVaCTRKd3AsvvHDXXXeF9eGHH37yyScnk8v1PddGByDuxJoEW2+9dTj69QcffPD2228vOcE999wTjsQ0dOjQPn36RN0vFIREIvGjH/0orO++++7Zs2cvOc3HH3/86KOPhvVxxx0XdcsQAzZJsBJskujMZs6cec0114T14Ycffvjhhy//vDY6AHEn1iRIpVLHH398WF988cUvvPBCfszsdDp9++23P/zww+HNX/ziF1E3CwVk5MiRa621VhAEuVzutNNOa376UiaTee65584888zw5p577jlw4MCo+4UYsEmClWOTROeUy+V+//vfh/XWW2992GGHrdDsNjoAcZdo46JvdB65XO6yyy578803w5vl5eVbb711Q0PDu+++m81mwzuPP/74/fbbL+pOobDMnDnzpJNOampqCm/27t17s802W7Ro0fjx4/N3brnllqNHj06lUlE3CxH7wx/+MGbMmCAILr/88qFDhy5tMpskaG453ziBTRKd0gcffHDOOeeEdSKRWJ5zzx944IHmw27a6ADEWmr06NFR90D0EonELrvsUl9f/9FHHwVBkE6nv/jii6+++iqfep988sn77rtv1G1Cwenatet3v/vdDz74YO7cuUEQ1NbWTp06dcaMGfn94B/+8IennXbacg7wBGu2119//fPPPw+C4Lvf/W4bp/LZJEFzy/nGCWyS6JT+8pe/TJ48OX8ztxx++MMfNk/2bXQAYq0o6gYoFMlk8qc//en+++//7LPPvvPOO1OmTCkqKtpwww1HjBix5557VlZWRt0gFKhevXpdddVVn3zyyfPPPz9hwoSvvvqqS5cuQ4YM2XbbbXfffXfvHVgJNkmwcmyS6Gw++eSTVV+IjQ5AfDkJHQAAAACIGSehAAAAAAAxI9YEAAAAAGJGrAkAAAAAxIxYEwAAAACIGbEmAAAAABAzYk0AAAAAIGbEmgAAAABAzIg1AQAAAICYEWsCAAAAADEj1gQAAAAAYkasCQAAAADEjFgTAAAAAIgZsSYAAAAAEDNiTQAAAAAgZsSaAAAAAEDMiDUBAAAAgJgRawIAAAAAMSPWBAA6qVwuV/IfAwcOjLodAABgBRRF3QAAQGTS6XRYNDU1Rd0LAACwAhytCQAAAADEjFgTAAAAAIgZsSYAAAAAEDNiTQAAAAAgZsSaAAAAAEDMiDUBAAAAgJgRawIAAAAAMSPWBAD4lo8++ujiiy/eaaedunbtWlVVtc0225xxxhlvvPFGNptdziVks9n33ntv9OjRI0eOXGuttcrKyvr27XvggQdeccUVkyZNWubsdXV1Jf8xcuTItieurq7OT/z973+/xaNNTU35R//+978HQZBOp2+99daddtqprKxs4MCBp5566quvvrr8Tw0AAApEIpfLRd0DAEAEcrlcMvl/P/Gut956U6dOnTt37sEHHzxmzJhWp994442feuqpQYMGtb3Mp5566uc///nMmTOXNs0mm2zywAMPbLnllkuboK6u7v+3d2ehVVx/HMAnib0uMRUTDMVSq4JoFfVq1Ae7YCyimAYFFesGigtWDYjYBKWPRTCiLaXQB0meRPtQEEN8UKgbQlBQA7bBBQRXNEbcU5d404dbhsuNiek/9d7/tJ/P02/mnJlzzzyFb+bM6devX7IuLS09cuRIFyM+fvz43XffTdbl5eV1dXWprW1tbe+8806y3r9//4wZMyZNmnThwoW0m5w8efLjjz/O3KMHAIAe87YmAEAQBEFTU9OwYcM6yzSDILh8+fLIkSN/++23zjr88ccfs2bN+uKLL7rINIMguHjxYjwer6qqyvA7ks3NzZ988knHTHPIkCFTp07N5C8BAICe65XtHwAAkH23b98uKSl59uxZEASxWGzevHmlpaWxWKypqam2tralpSXZLZFIfP755zdv3uzVK/2PqBcvXnz66adnzpwJz4waNaqysrKkpKSgoODevXsNDQ3btm0LE8/q6uqWlpaampqMzbGiouLFixdBECxevHj9+vXvvffepUuXampq5s2bl5OTk9XHDwAAf5tF6ADAf1TqIvTQjz/+uGbNmnDhdhAEiURi+/btW7duDc/8+uuv06dPT7tw3bp1P/30U7LOy8vbt2/fggUL0vp0vNX+/fvnzp2b1u0tLUJP2r1796pVq7L86AEAoMcsQgcA+Mvx48fXr1+flgPm5uZu2bLlyy+/DM8cOnQo7cIrV66EmWYQBA0NDR0zzfBWtbW14ZklS5Y8ffo0YxOcNm3aypUrMzYcAAC8PWJNAIAgCIK1a9d+9tlnnbV+8803Yd3Y2JjW+v3334f1pk2bJk+e3MVAK1asCAdqbW1NblCeGZWVldabAwDw7yDWBAAIgiBYt25dF62pG6A3NTWlNiUSidRPZFZVVb1xrF27doX1jh07MjbHiRMnZmwsAAB4q8SaAABBEATDhg3rorV3795h/ejRo9Smu3fvtra2JusRI0YUFxe/cax4PJ6Xl5esGxsb29raMjPHoqKizAwEAABvm1gTACCIxWL9+/fvuk/4zc1Xr16lnr927VpYT5s2rTvD5eXlxePx8PDOnTsZmGNxcXHHDdwBACCixJoAAD16jbG5uTmsR44c2c2rxowZE9b379/PwBwHDRqUgVEAACAzxJoAAEHa7ud/y7Nnz8I6Pz+/m1el9nz58uX/PHp7e3sG5ggAAP9vxJoAAD2S+tnNp0+fdvOqhw8fhnWfPn066/bG1DKRSGT7AQAAQBaINQEAemTw4MFhffHixW5edf78+bAeOHBgZ93e+CJnuFsRAAD8p4g1AQB65IMPPgjrY8eOdeeStra233//PTwsLCzsrOcbP7t5/fr1bD8AAADIArEmAECPFBUVFRQUJOvLly+n7iDUmXPnzoWLx0ePHh2LxVJbU/crv3HjRte3amxszPYDAACALBBrAgD0SG5ubkVFRXhYXV39xks2b94c1l999VVaa+rePo8ePXry5Eln92lvb//uu++y/QAAACALxJoAAD21evXqsN65c+fZs2e76Lx3794TJ06Eh4sWLerYZ8KECWFdU1PT2a127drV/a95AgDAv4lYEwCgp4YOHfr111+Hh1OmTDlw4EDHbolE4ocffliyZEl4prq6uqioqGPP5cuXh/XGjRvr6urSOrS2tm7atCn1rU8AAPhPyWlvb8/2bwAAyIL29vbc3L/+xTtkyJCrV6923T8WiyX3Jc/Pz++4MPz58+clJSWpGwHF4/Gqqqrx48cXFBTcv3//1KlT3377beooZWVldXV14W9I9fDhw8LCwvD7m0EQjB07dtmyZR9++OGDBw8OHjxYX1+fbC0tLS0qKvrll1+CICgvL08LQNva2sIl7fF4/Ny5c9l+6gAA8M/o1fNbAADQu3fvU6dOzZ49O1xg3tjY+NoF5kkrVqzYvXv3azPNIAgGDBiwZ8+exYsXh2fOnz9fWVmZ1q2kpOTgwYMbNmzI9uwBACDTLEIHAPhn5OfnHzt27Oeffw43Rn+t4cOHHz16tLa2Ni8vr4tuixYtOn36dHFxcWcdKioqGhoa+vbtm+15AwBAFnhbEwDgH5OTk7Nw4cL58+efPn26vr6+oaHhzJkzT548KSwsHD9+/MyZM8vKyj766KOcnJzu3G3y5Mm3bt06fvx4fX394cOHL126FIvFxo0bN2fOnKVLl77//vvZni4AAGSNb2sCAAAAABFjEToAAAAAEDFiTQAAAAAgYsSaAAAAAEDEiDUBAAAAgIgRawIAAAAAESPWBAAAAAAiRqwJAAAAAESMWBMAAAAAiBixJgAAAAAQMWJNAAAAACBixJoAAAAAQMSINQEAAACAiBFrAgAAAAARI9YEAAAAACJGrAkAAAAARIxYEwAAAACIGLEmAAAAABAxYk0AAAAAIGLEmgAAAABAxIg1AQAAAICIEWsCAAAAABEj1gQAAJEdjQoAAAARSURBVAAAIkasCQAAAABEzJ/QMB/PvQ2ywQAAAABJRU5ErkJggg==)

``` r
getData(CO2CAP, name = "vStorageLevel",
  region = "R05", year = 2050,
  timeslice_ = "^d196_", merge = TRUE) |>
  mutate(hour = as.integer(
    sub(".*_h", "", timeslice))) |>
  ggplot(aes(hour, value,
             colour = vintage)) +
  geom_step() + theme_energyRt()
```

A level, so it is never summed over slices: each value is the closing
state of its hour.

Save it

``` r
gen <- getMix(CO2CAP, type = "generation")
write.csv(gen, "gen.csv", row.names = FALSE)
arrow::write_parquet(gen, "gen.parquet")
```

Results are plain data frames: any writer takes them. The solved
scenario itself is kept by
[`save_scenario()`](https://energyRt.org/reference/save_scenario.html).

Shares

``` r
clean <- c("ESOL", "EWIN", "EHYD")
getMix(CO2CAP) |>
  filter(flow == "generation") |>
  summarise(share = sum(value[process
    %in% clean]) / sum(value),
    .by = year)
```

``` out
  year     share
1 2030 0.5049227
2 2040 0.5078004
3 2050 0.5534138
```

Wind, solar and hydro in generation, by year: storage and imports
excluded through `flow`.

Units

``` r
convert("GWh", "PJ")
```

``` out
[1] 0.0036
```

``` r
convert(1, "MEUR2020", "MUSD2020")
```

``` out
[1] 1.142196
```

Results are in the units the model declares -- here GWh and GW.
`cap2act` links capacity to activity;
[`convert()`](https://energyRt.org/reference/convert.html) changes
units, currencies and price years.

Runs and the base year

|  |  |
|----|----|
| `run = "mm_highs"` | read another solve of the same scenario; `"all"` adds a `run` column |
| `base_year = TRUE` | adds the separately solved base year, tagged in `source` |
| `digits`, `drop.zeros`, `na.rm` | tidy the output |
| `newNames`, `newValues` | rename sets, relabel their values |

[`sample_summary`](https://energyRt.org/reference/sample_summary.html)`(x, name, probs, by, …)`

Quantiles of a variable across the samples of a
[`solve_by_sample()`](https://energyRt.org/reference/solve_by_sample.html)
ensemble.

Pitfalls

- The default `timeframe = "highest"` returns every slice; it sums
  nothing. Ask for `"lowest"` or `apply_weights = TRUE` to get annual
  totals.
- A per-slice value is one occurrence: on a sampled calendar, multiply
  by the weight before summing.
- Summing a capacity over years, or a level over slices, gives a number
  with no meaning.
- Milestone values are for one year of the period; `apply_period_length`
  is for totals over the horizon.
- `merge = FALSE` (the default) returns a list, even for a single name.
