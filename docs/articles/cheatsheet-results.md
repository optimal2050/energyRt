# Cheat sheet: Results

Reading a solved scenario:
[`getData()`](https://energyRt.org/reference/getData.html) and its
filters, aggregation on the way out, mixes, variants and scenario
comparison

[PDF, A4, 2
pages](https://energyRt.org/cheatsheets/energyRt-cheatsheet-results.pdf)
· energyRt 0.91.5.9018 (dev) · 2026-12-04

One table per call

``` r
getData(CO2CAP, name = "vTechOut",
        comm = "ELC", year = 2040,
        merge = TRUE)
```

``` out
# A tibble: 1,189 × 12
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
in model units, per occurrence of the timeslice: here GWh in one hour of
a sampled day.

The scenarios on this sheet: TOPIA zone Z3, one real day per season,
milestones 2030/2040/2050, solved without (`BASE`) and with the shipped
CO2 cap (`CO2CAP`). Built with
[`build_topia()`](https://energyRt.org/reference/build_topia.html) as on
the *Get started* sheet; the cap is a lever of the kit, added at
[`interpolate_model()`](https://energyRt.org/reference/interpolate_model.html).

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

Aggregation on reading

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
| `apply_weights` | × how often the timeslice occurs in its year: a sampled day stands for ~91 |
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

Mixes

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

Listing the stored data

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

Annual generation by technology: per-timeslice values × timeslice
weight, summed; variants rolled up to their `base`.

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

Custom plots

![Hourly generation by process in R05 on a July day of
2050](data:image/png;base64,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)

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
result can be passed to ggplot.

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
2050](data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAABvIAAAMGCAIAAACvVIQiAAAAIGNIUk0AAHomAACAhAAA+gAAAIDoAAB1MAAA6mAAADqYAAAXcJy6UTwAAAAGYktHRAD/AP8A/6C9p5MAAAAJcEhZcwAALiMAAC4jAXilP3YAAAAHdElNRQfqDAUEFQZQ+mSKAAB/c0lEQVR42uzdd5wU9f0/8Nnd68edNAtiQUEUCEaNDdHEEkV/8rUkGjUxMSYxisYYY4wFC7HEaNTYjcZYYks0GmMUyzeKvRcCiopIUwQpUq9u+/0x36zHASfluNnhns8HDx6f2f3M7Htnb3dmXzszn0Q+nw8AAAAAAOIjGXUBAAAAAACrRqwJAAAAAMSMWBMAAAAAiBmxJgAAAAAQM2JNAAAAACBmxJoAAAAAQMyINQEAAACAmBFrAgAAAAAxI9YEAAAAAGJGrAkAAAAAxIxYEwAAAACIGbEmAAAAABAzYk0AAAAAIGbEmgAAAABAzIg1AQAAAICYEWsCAAAAADEj1gQAAAAAYkasCQAAAADEjFgTAAAAAIgZsSYAAAAAEDNiTQAAAAAgZsSaAAAAAEDMiDUBAAAAgJgpibqAddwnn3zS3NwcdRWrLJfLtZxMJsXfxSV8gRKJRCKRiLoWvpDP5/P5fGHSG6fYFD7ZvDTFpuVGxydbsSl8snnjFBt7a0XO3lpxsrdW5OytLat79+5du3aNugooXomWH+u0u+9+97sTJ06MugoAAAAgZk455ZTvf//7UVcBxctvIAAAAABAzDgJvSP84he/OPTQQ6OuYhUsXry4cO58aWlpbW1t1BWxlPnz5+dyuZqamrKysqhr4QtNTU1LliwpTHbr1s3pM0Wlvr6+oaGhvLy8S5cuUdfCUubNm1doV1VVVVZWRl0RX8hkMgsXLgyCoEePHlHXwlKWLFnS1NQUtktKStZbb72oK2Ip4d5aly5dysvLo66FLzQ3Ny9evLgw2bVr11QqFXVRfCHcWysrK6upqYm6luiNGDFiwoQJUVcBxU6s2RHKy8urq6ujrmIVZLPZkpL/+9soLS2NV/GdQVNTUy6Xq66uFmsWlZKSkpZXOquurhZrFptEIhG7D+TOoKGhodCurq4WaxaVTCaTTqeDIPDGKTa5XK4Qx5SUlHiBik1hb02sWVRKS0uz2Wxhsrq6WqxZbBKJRFlZmc+0IAgKX8mBNvjKDQAAAADEjFgTAAAAAIgZsSYAAAAAEDNiTQAAAAAgZsSaAAAAAEDMiDUBAAAAgJgpibqAdVwulwuCoKGhYcGCBVHXsgqy2Wyhnclk4lV8Z5DP54MgqKurq6+vj7oWvhC+LgULFy5MJBJRF8UXwg/k5uZmn2nFrKGhoampKeoqWA5vnGITfqaFstmsF6jYhC9QfX19Q0ND1LXwhVZ7a4sWLbK3VlTC76HpdNpnWhAEmUym8D+wImLNtSvccGaz2fh+GOXz+fgWv25rmT5ThLxAxclnWpHL5XItwxqKhzdOMfPJVrTsDBQ5L1Bx8pnWUqssHmhFrLl2JZPJIAjKy8u7dOkSdS2roLGxsbAhSaVSlZWVUVfEUurq6vL5fEVFRUmJt3ARyWQyjY2Nhcnq6mq//xeV5ubm5ubmkpKSioqKqGthKUuWLCm0y8vLS0tLo66IL+RyufDMgHjtyXQGLffWkslkVVVV1BWxFHtrxSmbzbY8fraqqir8vkaRaGpqSqfT9tZC4R9nKpWKuhAoaraya1cYapSWlsbrc7m5ubnQTiaT8Sq+M6ivr8/n82VlZWVlZVHXwheamppaxprl5eV2lItKeERGKpXymVZsWsaavskUm0wmE8aaXpdik06nW8aaXqBiE+6tlZaWlpeXR10LX2hubm4Za5aXl8uMiko2m02n0z7TQuFXCV8ooG3eIQAAAABAzIg1AQAAAICYEWsCAAAAADEj1gQAAAAAYkasCQAAAADEjFgTAAAAAIgZsSYAAAAAEDNiTQAAAAAgZsSaAAAAAEDMiDUBAAAAgJgRawIAAAAAMSPWBAAAAABipiTqAgAAgHVQPgiu/WTmvbPnLM5mo66lo2Wz2SAIkslkIpGIuha+kM/nc7lcEAT9ysvO3qDnzlHXA8AaEmsCAADt78E5806ZNDnqKmA53m9sGlff+NFGG0ZdCABrxEnoAABA+3t2wcKoS4AVmp5Of9zYFHUVAKwRsSYAAND+0vl81CVAW/yJAsSdk9ABAIC1qyaVOmz9HlFX0XGampry+XxpaWkqlYq6Fr4wpaHhmYWLo64CgHYj1gQAANauDctKb91mq6ir6Diff/55LperqakpLy+Puha+8PdZn4k1AdYlTkIHAAAAAGJGrAkAAAAAxIxYEwAAAACIGbEmAAAAABAzYk0AAAAAIGbEmgAAAABAzIg1AQAAAICYEWsCAAAAADEj1gQAAAAAYkasCQAAAADEjFgTAAAAAIgZsSYAAAAAEDNiTQAAAAAgZsSaAAAAAEDMiDUBAAAAgJgRawIAAAAAMSPWBAAAAABiRqwJAAAAAMSMWBMAAAAAiBmxJgAAAAAQM2JNAAAAACBmxJoAAAAAQMyINQEAAACAmBFrAgAAAAAxI9YEAAAAAGJGrAkAAAAAxIxYEwAAAACIGbEmAAAAABAzYk0AAAAAIGbEmgAAAABAzIg1AQAAAICYEWsCAAAAADEj1gQAAAAAYkasCQAAAADEjFgTAAAAAIgZsSYAAAAAEDNiTQAAAAAgZsSaAAAAAEDMiDUBAAAAgJgRawIAAAAAMSPWBAAAAABiRqwJAAAAAMSMWBMAAAAAiBmxJgAAAAAQM2JNAAAAACBmxJoAAAAAQMyINQEAAACAmBFrAgAAAAAxI9YEAAAAAGJGrAkAAAAAxIxYEwAAAACIGbEmAAAAABAzYk0AAAAAIGbEmgAAAABAzIg1AQAAAICYEWsCAAAAADEj1gQAAAAAYkasCQAAAADETEnUBUQjl8uNHTv25ZdfHjdu3Lx582prawcOHLj33ntvt912yaSoFwAAAACKWmeMNadOnXrOOecsWrSocMvcuXOfe+655557rlevXhdeeOEGG2wQdY0AAAAAwAp1uiMTX3311Z///OeFTHPzzTcfMmRIIcecOXPmSSedtGDBgqjLBAAAAABWqHMdrTljxoyLL744bH/9618//vjja2pqwsmpU6eef/758+fPb2pquuCCC6688sqoiwUAAAAAlq9zHa35+9//Pmzst99+p512WiHTDIKgT58+V199ddieNGnS5MmToy4WAAAAAFi+ThRrTp06NQwre/bsOWLEiEQi0apD165dhw0bFrZffvnlqOsFAAAAAJavE8WaTz31VNg48cQTU6nUcvvst99+Xbp06devXyaTibpeAAAAAGD5OtG1NZ955pmw8dWvfnVFfbbaaqt77rkn6koBAAAAgLZ0lqM1Fy9evHDhwiAI+vfvX1paGnU5AAAAAMDq6yxHa86bNy9s9O3bt3DL888//9JLL02dOrWysnLw4MH77LPPV7/61WSys0S9AAAAABBTnSXW/Pzzz8PGJptsks/n77rrrvvvv79wb2Nj43PPPffcc8/17t37ggsuWH/99VdymS+++GLbfcJrdKbT6cbGxqjXwSrI5XIt2/EqvjPI5/NBEDQ3N7d8pYhcq2vyNjU1LTs0GREKX6BsNuszrZhlMhkvUFEpbGi8LsUmm80W2kW7t9ayyHw+X5xFriXh3lo6nQ4bFIlWe2vNzc2NjanVXRjtz95aS+Em2Dc+aFtniTXnzJkTNsrKyq688spnn302CIKSkpJBgwaVl5e/9957ixcvDoJgxowZxx9//LXXXtu7d+8vXeYnn3zym9/8pu0+m2yySRAETU1NS5YsiXodrKZsNhvf4tdtNvZFrq6uLuoSWI5MJuMzrZg1NTU1NTVFXQXL4Y1TzHK5XHG+QOl0uviLXKvsrRWb5ubmlpONjY1LctnVXRhri2+goTDQbPn7ELCszhJrFvKFv/zlL4sXL06lUr/85S+HDh0annKez+c//PDDiy++eP78+ZlM5uyzz/7zn/9cUtJZVg4AAAAAxEtnuY5k4bfi8KjMa665Zo899ihcRjORSPTv3/+GG26orq4OgmD+/PmPPfZY1CUDAAAAAMvXWWLNVOqLa6YcffTRm2666bJ9qqurf/7zn4ft++67z3VwAAAAAKA4dZbzrKuqqgrtffbZZ0Xdvva1r4WNhQsXLlmypKampo1lDhw48Omnn277cU844YQgCKqrq3v06BH1OlgFixcvLlx3prS0tLa2NuqKWMr8+fNzuVxNTU1ZWVnUtfCFVlfR7datW+GQcIpBfX19Q0NDeXl5ly5doq6FpcybN6/QrqqqqqysjLoivpDJZBYuXBgEQbz2ZDqDJUuWFC5EW1JSst5660Vd0XJUfL6w0E6lUp3qryjcW+vSpUt5eXnUtfCFyvRSQwbV1tb2qK5a3YXR/sK9tbKysra/iXcS4WXxXBwP2tZZ3iEtBzfv3r37irqVlZX16NEj/H71+eeft/1hWlJSspJ5XyKRiPWAyLEufh0W97+rdU+rl8MLVLS8LsXMG6fYFF4Or0uRi8ULFIsi2/0pd8JnXcyWfTm8QMXJ61JgVUDbOsuRRC2jzLY/Fwq/dbccuhEAAAAAKB6dJdbcYIMNCu2GhoY2es6ZMydsOEsRAAAAAIpTZ4k1a2pqCuehT506dUXdGhoawqHSgzbPVQcAAAAAItRZYs0gCPbbb7+w8be//W1FfV5++eWwMWDAAIOxAAAAAEBx6kSx5gEHHBA23nrrrTFjxizbYeHChTfeeGPYPuKII6KuFwAAAABYvk4Ua9bW1n7/+98P23/4wx8eeuihloMCffjhhyeddFJTU1MQBP37999+++2jrhcAAAAAWL6SqAvoUIcddti0adOee+65IAhuvfXWW2+99atf/WrXrl3ffffduXPnhn1qa2vPP//8tkdLBwAAAAAi1LlizUQicdppp33lK1+58cYb8/l8EAT/+c9/Wnbo37//+eefX1NTE3WlAAAAAMAKda5YMwiCRCKx//7777nnns8+++wbb7zxzjvv1NfXb7TRRttvv/3ee++91VZbOU4TAAAAAIpcp4s1QxUVFcOGDRs2bFjUhQAAwOp4rb7hicV19dlsMpksn/N51OUsxwsLF0VdAgCwLuuksSYAAMTXM4sWHzrl42w+H3UhAACR6UQjoQMAwLrhgfkL45VplrjQEwDQ3sSaAAAQM4tzuahLWDVD16uNugQAYF3jJHQAAIix0kRi4/KyqKtYoZJEYo/1aq/su0XUhQAA6xqxJgAAxNi2VRVv7LRD1FUAAHQ0J6EDAAAAADEj1gQAAAAAYkasCQAAAADEjFgTAAAAAIgZsSYAAAAAEDNiTQAAAAAgZsSaAAAAAEDMiDUBAAAAgJgRawIAAAAAMSPWBAAAAABiRqwJAAAAAMSMWBMAAAAAiBmxJgAAAAAQM2JNAAAAACBmxJoAAAAAQMyINQEAAACAmBFrAgAAAAAxI9YEAAAAAGJGrAkAAAAAxIxYEwAAAACIGbEmAAAAABAzYk0AAAAAIGbEmgAAAABAzJREXQAAAJ3I5IbGFxYuas7noy4k3qY0NkVdAgBAxMSaAAB0kCc+X/A/4yekZZoAAKwxJ6EDANBBrpnxqUyz3SWCRNQlAABEQKwJAEAH+aw5HXUJ66CBFeVRlwAAEAGxJgAAxNXOVZUje20QdRUAABFwbU0AACJw2Po9/rz1VlFXEVdLlixpamoqSSQqk4mSErv0AEBnZB8IAIAIlCaStSWpqKuIq0QqWZZy3hUA0KnZGQIAAAAAYsbRmgAA647F2Wy2/YYaz2QyC7PZIAhKMpn2WaBh0AEAaCdiTQCAdcGkhsZvv/v+uCV1a2nxUT8/AABYipPQAQDWBb+cNGWtZZoAAFB0xJoAAOuCd+rqoy5h1WxUVhp1CQAAxJhYEwCAjtatpOTHvTaMugoAAGLMtTUBANY1e3Vd7+gN11/z5eRyufr6+iAIunTp0o7lVadSe3VdbwNHawIAsAbEmgAA65qB1VU/ao9jITOZzIIFC4Ig6NmzZ9TPCQAAluIkdAAAAAAgZsSaAAAAAEDMiDUBAAAAgJgRawIAAAAAMSPWBAAAAABiRqwJAAAAAMSMWBMAAAAAiBmxJgAAAAAQM2JNAAAAACBmxJoAAAAAQMyINQEAAACAmBFrAgAAAAAxI9YEAAAAAGJGrAkAAAAAxIxYEwAAAACIGbEmAAAAABAzYk0AAAAAIGbEmgAAAABAzIg1AQAAAICYEWsCAAAAADEj1gQAAAAAYkasCQAAAADEjFgTAAAAAIgZsSYAAAAAEDNiTQAAAAAgZsSaAAAAAEDMiDUBAAAAgJgRawIAAAAAMSPWBAAAAABiRqwJAAAAAMRMSdQFAAAAQEf76YeTu5Skoq4i3jYrL//5JhtvU1UZdSFAJyXWBAAAoNN5duGiqEtYFzwwd97UXXesTDoTFIiAjx4AAADWfeWit7VgdnP6jcVLoq4C6KQcrbl25XK5IAgaGhoWLlwYdS2rIJvNFtqZTCZexXcG+Xw+CIL6+vqGhoaoa+EL4fu9YNGiRYlEIuqi+EL4AqXTaZ9pxayxsbG5uTnqKuKq5adQc3Nzu/yph1ucIAi8cYpNy721bDbrBSo24fuxvr6+sbEx6lr4wrapZG0quSibW/NF0dLcRYsXBvk1X074yeYbaKiwNqIuBIqaWHPtCr8MZLPZdDoddS2r/xTiW/y6zRauyHmBilMul2sVQFNUstlsy7CGVVKIIIMgyOVy7bv5tjNQzOytFS2facWmOgge2mKzm+bNn9HsLbNG6nK5txu+iOwzmUw7fgrZWwuFm/WWG3dgWWLNtSs8VqusrKyqqirqWlZBU1NTYQ8smUxWVFREXRFLaWhoyOfz5eXlqZRrnBeRbDbb1NRUmKysrHS0ZlFJp9PpdLqkpKSsrCzqWlhKfX19oV1aWlpaWhp1RXGVbHFyZUlJSbvse+RyufBYs3jtyXQGzc3Nhd/P7K0VIXtrxSmbzQ4Ogut6bxROVlRUJJ2WvlomNDTuNP69wmRFRUW7bCbCT7ZUKlVeXh71U4xe+MfpTxTaJtZcu8LPoNjFmplMphBrplKpeBXfGTQ2NoY7ytKZotLU1NQq1rQXUlTq6urS6bTPtCLUMtYsKyurrDSa6mpq+VNKe8WamUxGrFmcstlsy1jTC1Rswr21srIy6UxRaW5ubrW3JndePRVLH0FYXl7eLp9C+Xw+jDV9pgX/DRP8iULbfOUGAAAAAGJGrAkAAAAAxIxYEwAAAACIGbEmAAAAABAzYk0AAAAAIGbEmgAAAABAzIg1AQAAAICYEWsCAAAAADEj1gQAAAAAYkasCQAAAADEjFgTAAAAAIgZsSYAAAAAEDNiTQAAAAAgZsSaAAAAAEDMiDUBAAAAgJgRawIAAAAAMSPWBAAAAABiRqwJAAAAAMSMWBMAAACAOCn7r0033TTqWoiMWBMAAACAOEn/VyaT6bAHnTBhwn333Rf1U+cLYk0AAAAAWKFFixb9+Mc/HjRo0EcffRR1LXyhJOoCAAAAAKBIzZw5s0+fPs3NzVEXQmuO1gQAAACA5Vu4cKFMszg5WhMAAACAOMnn81GXQPQcrQkAAAAAxIxYEwAAAACIGbEmAAAAABAzYk0AAAAA1q6ZM2eW/dc222yzMrNMnTq1MMsRRxzR8q7C7ZtuummrufL5fOHeu+++u3DjG2+88atf/eqrX/1qly5d1ltvvd133/2888574403VnSZzrlz54YLGTRoUOHGs88+u7DwK6+8crkzNjY2Pv300yNHjtx///032WSTysrK2trarbba6ogjjrj00kvHjh27ShcG/fzzz2+99daDDz540003rays3HTTTY877rhHHnkkm82GHS699NJCSV+6tI8++ujyyy8/5JBDevXqVVlZueGGGw4fPvy3v/3te++9F8fLlRoyCAAAAIC1q1evXjvttNNLL70UBMEHH3zw0Ucf9e3bt+1Zbr/99nQ6HbZ//vOft7yrcHsmk1l2xsK9uVwuCIIZM2YcfPDBb775Zss+L7744osvvnjhhRcOGjToscceWzYebbmcNhbeUmNj48UXX/zb3/621V2NjY2LFy+eNGnSfffdd+aZZ2655Zb333//Djvs0PbTb2pq+vWvf33NNde0vPGTTz655ZZbbrnllg022ODBBx8cOnRoLpdbbp2tTJgw4cgjjxw/fnyrwh599NFHH3105MiR/fr1u++++7bffvuVf00j52hNAAAAANa6s88+u9C+/fbb2+6czWYLh0PW1tYOGTJk9R50woQJW265ZatMs6V33323T58+EyZMWMNnN2PGjC222OKiiy5aNu5sZfLkyV/72tf+8Y9/tNFn/vz5gwcPbpVptjR79uzdd9/9j3/845ceZZnP5y+++OJBgwa1yjRbmTRp0g477HDWWWfF6LBNsSYAAAAAa92+++5bWloatq+++urCadTL9dprry1evDhsn3HGGcnk6kRYL7300s4779zc3BwEQU1NzYknnvinP/3p9ttvP/HEE7t27VrolsvlDjjggFZxZPfu3adOnTp16tT777+/cONxxx039b9++tOfFm6vq6vbbrvtZs2aFU5WVVWdf/75zz777AcffDBlypRx48Y99NBDRx99dMvlH3HEEQ0NDcstu6mpaciQIR9++GHhlsMPP/zJJ5+cNGnShAkT7rnnnsGDB4e3jxgxYkXnwhecccYZ55xzTmFy++23v/XWW996663JkyePHz/+r3/96x577FG493e/+90vfvGL1X2FO5qT0AEAAABY68rKyk466aSrrroqCILFixe/8cYbu+yyy4o6X3vttYX2Mcccs3qP+Mc//jEIglQqdeutt37ve99LpVKFBV599dVnn33273//+/CW6dOnv/jiiy0DvmQyufnmmwdB0DJ83GKLLcIbW7ngggvmzp0btocMGfLUU09VVla27DB48OCDDz7497///U477fTJJ58EQZBOpx944IFWWWforLPO+uCDD8J2jx49xowZU8gxgyAYMGDAkUceedddd/3gBz8IgmDevHltrIFnn3228ByrqqoeeeSRvfbaq2WHr3zlK0ccccRrr722//77z58/PwiCa6655rDDDmu5KoqWozUBAAAA6AgnnHBCoX399devqFtdXd29994btnfZZZfevXuvyYO++eabP/jBDwqZZqikpOTSSy/91re+VbjlwQcfXL3lNzY2Xn755WE7lUqNHj26VaZZsNFGG911112FyTFjxizbZ8aMGX/4wx/CdllZ2X/+85+WmWYokUh8//vff+SRR9ouLJ1Of+c73wnbyWRy7NixrTLNgp133nn8+PGFVXTYYYe1fSxtkRBrAgAAANARtt566379+oXtO++8c0VnYT/66KOFdssrcq6GESNGfPWrX13uXYlEYuTIkYXJti892Ybnn3++cAL7GWec0fL09mVtt912hfZnn322bIfwCNPQ1Vdf3Uake+CBBx500EFtPNaYMWNmz54dti+99NKtttqqjc69e/e++OKLw/bs2bNff/311VsbHUmsCQAAAEAHOffccwvt//3f/11un9/97ndhI5VKDRs2bE0e7vjjj2/j3i222KLQLiSAq2qDDTY455xzDj744E022WS5J5W3VFZWVmiHJ323lM/nWx7E+qVn319yySVt3Hvdddet/KKCIDjyyCML7VtvvXX11kZHcm1NAAAAADrIoYceWojYLr/88mWPN5wxY8bbb78dtkeMGFFeXr4mD9e/f/827q2trS20lyxZsnoP8dWvfnVFB4QWLFy4cOLEia+88krLuDCTybTqNnv27ELWuddee63oZPaCbbbZpqKiorGxcdm78vn8v/71r7CdTCabm5tnzpzZ9tLS6XSh/cwzz6ze2uhIYk0AAAAAOkhNTc1RRx0VXjrz+eefnzNnzvrrr9+yQ8urT44YMWJNHqu0tLTtZLDlAOvtdTXJXC43e/bsadOmTZo06b333hs7duyLL764YMGClZl30qRJhfZuu+32pf2TyeROO+30/PPPL3tXy0fM5XKbbLLJKj2LDz/8MJvNtrogabERawIAAADQcX7xi18URgR64IEHWo4jlMvlCiN3b7755gMGDFiTB+rZs2dHPq+PPvrosssuu+2221oe9rhKWh5Q2fIE+TYMGjRoubHmci/cuUoaGxurq6vX1spqD66tCQAAAEDH2XHHHXv06BG2C5fRDI0dO3bevHlh+5xzzkkkEmvyQKWlpR3zjNLp9I9//ON+/frdfPPNK8o0t9hii1NPPfXvf/97G8tZvHhxoV1RUbEyD72i5HG5Z6avksI4SEXL0ZoAAMBakf98Xu6DCUFTU9SFdLTS+vp8Ph+Ul2dLOt0XrsRGvZJbDwzWLIYA1nnJZPKss8761a9+FQTBtGnTJk6cWLgC5o033ljodvjhh0dd6UrJ5XIHHXTQ448/3vLGioqKPffc82tf+9rgwYMHDBjQr1+/qqqq4Muu4Nkyyqyrq1uZR1/RaPItzx8/9NBDH3zwwajXU/vrdFtZAACgA+Q/m9l8wx+CNT5UJI4KY9xm1mQpsZUaskfJIfFIIoAIHX300WGsGQTBHXfccfHFFwdB0NTUVBhR5+CDD15vvfWiLnOlXH/99S0zzXPOOWfEiBG9evVa7qGmyw4T1NKmm25aaE+ePHllHn3ixInLvb1wPGwQBK+//nrUK2mtEGsCAMDS6utz06cGmdW8KlYHSDY0lPz3BLdUKpUryuteZZ54pHNmmmRff7lk+KFB5ztSFVglG2644Z577hkOt33ttddeeOGFyWTyqaeeKpz4XAg9i1wulzvzzDMLk/fee++RRx7ZRv+Wl7xc9izvPn36FNqvvfbalz56Pp9/4403lnvXBhtsUGh/8skndXV1RX6hzNVgSwMAAF/If/pJ803XBo0Na76otadk6f344s1f6ZwymSDdLNYEvtRZZ50VxpqLFy/+z3/+s/3221999dXhXTU1NUOGDIm6wJXy8ccf19fXF8o+4ogj2u4/fvz4QnvZsdc33njj2traRYsWBUEwZsyYpqam8vLyth99RWOsl5SUDB48uPBwTz755KGHHtp2bdOnT//617++7bbbDhgw4Ctf+cr3v//9qNfulzBkEAAAfCH74rNFnmnGVTLp37r8z8U0gVW31157lZX933U77r777kWLFj355JPh5Omnn97y0pDRanku+bLHV86dO7fQ7t+/f9tjHOXz+ZZDJC17WcxkMnn88ccXJtseXygIgquuuqqNe0877bSW7bbPfw+C4Pzzz582bdq//vWvyy67LBbnrfsBDQAAvpBfuDDqEtZByQFfKf3hT6OuouN8/vnnuVyupqam7UNs1iXZN17J3H9P1FUAMVNaWvqLX/zisssuC4Lgz3/+84477li469hjj426uqXqLLQLo7QXdO3atdAeO3Zs28dXXnjhhW+++WZhsuW45wWnnHLK73//+7B94oknHnjggS0foqX33nvvD3/4QxuVH3rooccdd1w4MvuUKVNGjhx56aWXrqjzSy+9dPvttxcmf/nLX3bYGl5tjtYEAADWokS37iUHHBR1FQAUo5/+9P9+9FqwYEHhKMUdd9xxk002ibq0L7QcueiBBx5oXPrK0Ztttlkh98xmsz//+c/z+fyyC6mvr//pT396/vnnt7xxueeP9+7d++STTw7bixYt2mGHHaZNm7ZstxdffLFlELxctbW1f/zjHwuTl1122Yknntjc3Lxsz1dffXXPPfcsTJ5wwgktr/JZtBytCQAAy5fcom/JEcV4Vam6urrCd5JUKlVbWxt1RSuWTCZq13OGMgDL1bdv34EDB06YMCEIgvCCkkEQjBw5Muq6ltJyOzt9+vRevXrtv//+VVVVw4cPP/TQQ0tLS88999zzzjsv7HDzzTe//PLL55xzzrbbbltTU1NfX//hhx8+9thjN910U3jUZDKZ7NKlS/hk6+rq8vn8suetX3bZZf/4xz8++eSTIAimTJnSp0+fn/70p9/97ne32GKLbDb7/vvvX3PNNS3HXm/DD3/4wwcffPDRRx8NJ2+88ca77777rLPO2meffXr16tXU1DRx4sTrrrtu9OjRhVm23nrrtg8CLR5iTQAAWIHSskS37lEXsRz5ktJcU1PYTpaUJFZwbhoAFL9zzjnnu9/9bmEymUwecMABURe1lNLS0l122eXVV18NJxcsWPDXv/41CIK5c+eGg/CcddZZDz744NixY8MO48ePX9HAQYMGDXrkkUeuuOKK6667Lrxl8eLFy/48WVFR8eabb+66665TpkwJb7n55ptvvvnmZRf4t7/9re1BipLJ5EMPPXTMMcfcc8//XSpk0aJFZ5111or6b7PNNq+88kpFRUXUa32lOAkdAAAAgGgcfPDBLSePP/74Irww8YMPPrjsBS5feumlsFFSUvLyyy8fffTRbSyhqqrqjjvuGDduXJ8+ffbZZ5/C7S+++OJy+2+wwQYTJkxo4xqjG2200X/+85/vfOc7hVtqamqW27OkpOTuu+9+5plnevfu3UaFqVTq4osvHjduXMuT7oucWBMAAACAaFRVVf3whz8sTJ544olRV7QcG2+88bRp0y677LI999yzqqoqvHHu3LmFa8JUVFTceeedU6dOvfzyy/fbb7+ePXsmk8na2tq99trrzDPPHDNmzIIFC37wgx8kk8kgCHbffffCki+88MIVPWhFRcWtt946e/bs66677rDDDuvZs2cqlerdu/ePfvSjxx577JNPPtl2222z2Wyh/0YbbdTGU/jGN77x8ccfv/vuu7/97W8PPvjgjTbaKJVKVVRUbL/99j/5yU8eeeSRhQsXnn322S3HRyp+TkIHAAAAIDK33XbbbbfdtkqzLHdYnlAikWjj3tXuXFtbe/rpp59++ult9Nl8881PO+200047re1F9ezZc+UrXH/99U866aSTTjppufc2/feiNEEQbLHFFl/6ZAcOHDhw4MCVfOji52hNAAAAAIifzz//vNDeYYcdoi6nozlaEwAAAACKwoknnvjOO+8MHjx4wIABJ5xwQklJW9ldYYjzIAh22223qGvvaGJNAAAAACgKm2222Y033vj8888HQbD99tsPHTp0RT0XLVrU8qT4lpfs7CSchA4AAAAARWHvvfcutL/73e/OnTt3ud3mzp272267LV68OJz80Y9+1K1bt6hr72iO1gQAAACAorDTTjsNHjx4/PjxQRBMnz59ww03PP744w899NDNN9+8srKyrq5u2rRpDzzwwJ/+9KfCLL17977uuuuiLjwCYk0AAAAAKAqJROKZZ54ZNGjQrFmzgiDI5XI33njjjTfeuKL+W2211csvv1xZWRl14RFwEjoAAAAAFIvu3btPmjTp5z//edvdksnkBRdc8O677/bo0SPqkqPhaE0AAAAAKCLV1dVXX331RRddNGbMmEcffXTs2LHvvfdeXV1dly5d+vfvv/vuu++333577bVXRUVF1JVGSawJAAAAAEWnpqbmoIMOOuigg6IupEg5CR0AAAAAiBmxJgAAAAAQM2JNAAAAACBmxJoAAAAAQMxEHGvmcrmGhoa6urqo1wMAAAAAEBsRxJq5XO6111476aSTBgwYkEqlqqqqunTpUrj37rvvPu200z7++OOo1wwAAAAAUKQ6OtZ86aWXevfuvcsuu9xwww3vv//+sh3Gjx9/5ZVXbrbZZieffHJTU1PU6wcAAAAAKDodF2vm8/nTTjtt6NChs2bNaqPbhAkTwsZ11123ww47LFq0KNoVBAAAAAAUm46LNc8999wrr7zyS7uNGzeu0J4wYcKQIUPS6XQkqwYAAAAAKE4dFGuOGzfu4osv/r+HTCYvvvjiyZMnf/DBB8v2fOaZZ44++ujC5IQJE6644oqo1xIAAAAAUEQ6KNY87LDDwkbXrl2nTp169tlnb7HFFjU1Ncv27NOnz5133vncc8+VlpaGt5x33nn19fVRrygAAAAAoFh0RKz5/vvvf/jhh2F79OjRm2666ZfOssceezzzzDNhO51OF9oAAAAAAB0Ra/7jH/8IG0OHDh0yZMhKzrXbbrvtv//+Yfuhhx6KYN0AAAAAAEWpI2LNF198MWz87Gc/W6UZTz755LDx1ltvdexqAQAAAACKV0fEmq+//nrY+MpXvrJKM2699dZh47333uvY1QIAAAAAFK+OiDUXLVoUNqqrq1dpxvLy8rDR1NTUsasFAAAAACheHRFrdu3aNWwsXLhwlWacOXNm2Fh//fXXaoUNDQ3f/e53Dz300EsuuaQDVggAAAAAsCY6ItbcZZddwsZ//vOfVZqxMAD6zjvvvFYrvOKKK5YsWZLNZrPZbAesEAAAAABgTXRErLn77ruHjWuvvXbl52pubv7tb38btgvB6NrwwgsvvPbaax2wHgAAAACAdtERseYhhxwSNt58883CAZhf6rTTTluwYEHYPvjgg9dSbQsXLrziiis6YCUAAAAAAO2lI2LNfv36DRo0KGwPHz588uTJbffPZrMjR4687rrrwslevXoNHDhwbRSWz+cvvvhiJ54DAAAAQLx0RKwZBMHf/va3sFFXV9e/f/8//OEP8+bNy+VyrbrV19c//PDD22yzTeH08yAI7rnnnkQisTaqGj169Pvvvx8EwdChQztmPQAAAAAAa66DYs1Bgwb95je/CdvZbPaXv/xlz549N99880KHI444Ysstt6yurj744IMnTZpUuP3II4/cc88910ZJn3322U033RQEwTe/+c1vf/vbHbMeAAAAAIA110GxZhAE55577qmnntrylpZnf993331TpkxpNcuwYcP+8pe/rI1istnsqFGjgiCora094YQT1tLRoAAAAADA2tBxsWYikbjyyiuffvrpnj17fmnnVCr1pz/9afTo0aWlpWujmL/+9a8zZswIguC8884rKyvrsJUAAAAAAKy5jos1Q3vttdeMGTNGjx49bNiw5XbYeuutb7nllnnz5v3kJz9JJtdKeVOmTAmv9XnQQQf179+/g9cAAAAAALCGSjr+IcvKyg444IADDjggl8vNnz9/1qxZDQ0NpaWlPXr02HDDDdfS4ZkF6XQ6PP18/fXX/+EPf7gmi1q0aNHYsWPb7hOeaJ/JZJqbm9fq82pfLUdzyuVy8Sq+M8jn80EQZDKZqAthKa1ekXQ67QIXRSX8QPaZVuSy2awXaLWFW4dQe63JwiWDOtXrko/DjlDLvbV8Pl+cRXZmhb21zrMzkF96R6i5uTlIRfBls23L7q21vDAaKy+dTrecbK8vvPbWWgo/RpYdaRloKcotTTKZ7NGjR48ePTryQW+66ab58+cHQXD++eeXlKzR0586deovf/nLtvtssskmQRA0NjYuWrSoI59mO8pms/Etft1WX18fdQm0ZfHixVGXwHKk0+lWO+IUlcbGxsbGxqiriKuW33zS6XT7br471c5AVTab+m87k8k0FP1zt7dWtBoaGhoaGqKuooOUNjZWtJhcvHhxPl3sv8EvWbIk6hLiakljU8vJurq6Re13pmUmk/GZFvw35JW8Q9s6+iT0aI0fP/7JJ58MguCoo47abLPNoi4HAAAAAFgdnSjWbGhouOiii4Ig6N2793e+852oywEAAAAAVlMnijWvuOKK8ByQ888/P5VKrfHyAAAAAIBodMS1NY844og1H9vkgQceWJPZX3zxxddeey0Igh//+McbbbRRuzyvrbfe+sEHH2y7zxlnnBEEQVVVVbdu3drlQTvGkiVLCteeKykpqampiboilrJw4cJcLtelS5e1PcQWq6S5ubmurq4wud566yWTneino+LX0NDQ2NhYVlZWXV0ddS0sJbzmdaiysrKiomINFtappVKp4L+b7/Ly8nbZ9yhctDFeezJr+qxLSgqjL5WWllYU5XOvq6srDKmRSqVqa2ujroilhHtr1dXVZWVlUdfSQXJVVS1HNunatWtQWRV1Ua2l0+mW19Osra11vMvqWa9+qYvG1tTUdOu23povNtxbKy0t7dKlS9RPMXrhH+cajggC67yOeIf84x//iHZ8hoULF15++eVBEPTr1++ggw5qr8WWl5d/6QU6w6EPk8lkvLaXLUdsTCQS8Sq+84jd39U6r1WImUqlxJpFJfxk85lW5HyytZf2+lMvjK7eqV6XXCJRiDWL9kPD3losdK7PtGSyZayZSqWC4nvurUZfSaVSnegFalet9nLb60/d3lpLhbURdSFQ1DpF8P/666+HG7BJkyZ961vfWrZDYeTQ11577dBDDw3bf/zjHzfccMOoawcAAAAAWivqWPPggw9u9xNqWv1A10aHwuEJAAAAAEBR6YhYc86cOV/aJ5vN1tfXT58+/e23377yyisnT54cBEFDQ8Nf//rXNb/G1oYbbrjHHnu0XeH7778fBEGXLl2233778EbX9gIAAACA4tQRseZ6663UxYO7d+++ySab7LbbbiNGjLjsssvOOuusJ5988hvf+MYLL7ywhuOiDB48ePDgwW10+Oijj0499dQgCAYOHHj66ad3wDoBAAAAAFZbMQ5nkUwmzzzzzJNPPjkIgtdee+3Xv/511BUBAAAAAEWkGGPN0CWXXBIOr3bVVVd9+umnUZcDAAAAABSL4o01q6urDzzwwLB99913R10OAAAAAFAsijfWDIKgEGs+9NBDUdcCAAAAAGtdPp9//fXXf/WrX+266661tbXV1dU77LDDKaec8uqrr+ZyuS+dffr06RdccMFOO+3UpUuXbt26DR8+/Oabb164cOHKPHQ2m33yySePOeaYvn37VlZWbr755iNGjHjssccymUzbM952221lK+H1119vxxXVEUMGrbZu3bqFjf/85z9R1wIAAAAAa9fUqVMPPfTQsWPHtrzx7bfffvvtt6+55pptt932n//8Z58+fZY7by6XO/PMM3//+9+3vPHRRx999NFHTzzxxAcffPCggw5q46EnTJhwwAEHTJ8+vXDL9OnT//jHP/7xj3/s0aPHI488suuuu65o3jFjxqTT6Q5eV0Uda06bNi1sNDc3r9UH6tu378MPPxz10wUAAACg8/rggw8GDRqUzWbDyZ49e+6yyy5BELz00kvz588PgmDcuHH9+/d/5513+vfv32refD7/k5/85Lbbbgsna2pq9txzzwULFjz//PNBEGSz2YMPPviuu+763ve+t9yHHj9+/LbbbluY3GqrrQYPHjxz5syXX345CIJ58+YNGTJk9OjRBxxwwHJnf+KJJzp+dRX1Seh33XVX2Fj2pQIAAACAdUZTU9Nee+0VZppbbbXVuHHj5syZ88gjjzzyyCPz5s179dVXe/fuHQRBOp3ec889m5qaWs3+0EMPFTLN++67b8GCBQ8//PBzzz1XV1d34oknhrcfffTRhYMIWz3017/+9bA9dOjQjz/+eOLEiQ888MBLL720ePHiH/7wh+Fdw4cPnzdv3rKz19XVzZ49OwiCrl275nK5/IrttNNO7bjGijfWfPTRR8eNGxe2991336jLAQAAAIC15a9//evMmTODIOjdu/fYsWMHDx5cuCuRSOy8887vvPNOTU1NEAQzZ8685557Ws6byWR+9KMfhe3HH3/88MMPTyb/L/Srqqq6/vrrTzvttHDylFNOWfah//znPy9YsCAIgn79+j399NObbLJJ4a4uXbrceuut/+///b8gCHK53LXXXrvs7B999FHYGD58eCKR6LA1VownodfX1992220/+9nPCrcMHz486qIAgM7r46amn3ww6bVFS3JBPupaVmhRJht1CQAArL5LLrkkbNxyyy1VVVXLdujatesNN9zw/e9/PwiCa6+99thjjy3c9cQTT4S55HbbbTds2LDlLvz6669vbGz85z//OXv27A022KDlvZdddlnYuPHGG8vKylrNm0gkfve7340ePTqsbdSoUa06FK4E2sEHJnZErDl8+PAvHS8pn8+n0+l58+bNmDGj1eGsPXv2/MY3vtGRKwUAoKXjPpj05OcLoq4CAIB1Vl1d3QcffBC228jB9t5777Dx9ttv53K5wiGZt99+e9g444wzljtjaWnpSSeddMUVVwRB8I9//OP4448v3JXNZs8888yXXnppzJgxu++++3Jn32KLLcLGjBkzmpqaysvLW9777LPPho0dd9yxI1daR8SaTz755JqMhfTII4+UlBTjUaUAQCfx2qIlUZewarrZdwIAiJWmpqbvfve7EydOnDFjRmVl5Yq6tbyrEGvm8/nCUNhDhw5d0bwHHnhgGGvef//9LWPNVCp1wgknnHDCCW2U19DQ0LJ/q3sL4wX17du3I1da8V5bM3TnnXeGQz4BAESlmM89X1aXVOqIDXpGXQUAAKuge/fud9999+uvv/7pp5+20W3KlClho2fPnoWjAOfPn9/c3By2N9544xXNWxiR+5lnnlnV8saMGRM29tlnn1ZHH9bX18+YMSMIgkGDBiWTydGjRx977LF9+/atrKzccsstf/zjHz/77LO5XG5trLQi/SV/8ODBP/zhD4899thu3bpFXQsAwBf2WK92r27rRV3FCtWmUv/To3v/qso1XxQAAMXmxhtvDBuHHHJI4cZZs2aFjV69ei17KGVB9+7dw0Y2m21ubl72Gpor8vHHH//kJz8J26effnqre6dOnRo25s2b161bt7q6usJdU6ZMmTJlyq233jpo0KDHHnts0003bd+10RGx5vz581eyZyKRKCkpKS0t7chRkwAAVt6eXdf7TZ/Noq4CAGBdkPvowyDdHHUVK6eqOrlZn2hLmDx58i233BK2R4wYUbi9MErNZpu1tZva8oKYS5YsKaScK5LNZj/99NO//OUv5513Xni45Q9+8IP99tuvVbe33347bBTS1S233HK77babP3/+iy++GB5G+u677/bt23fs2LEDBw5sxxXSEbFmdXV1BzwKAAAAADGSeeCv+Xlzoq5ipSS33Cp5/MkRFtDU1LT//vuH7YMOOmiHHXYo3LV48eKw0cYZ6EEQJJPJVCqVzWbDWdqONXv27NlyTO9kMnnllVf+/Oc/X/ZIxBdeeKHQPuOMM84666z11vu/c5uy2exjjz125JFH1tXVpdPpIUOGzJw5c7mDvK+eYr+2JgAAAAB0ZplM5oADDvjwww+DIKiurr7jjjta3ltfXx822hhrKFSIFMNws42Ha5lpBkGwwQYblJSUtDzBvKBfv37Dhg3r2bPnfffd97vf/a6QaQZBkEqlhg8fPnHixIqKiiAIFi1aNGrUqHZcLWJNAAAAAChSzc3N+++/fzhoTzKZfOmll7p27dqyw8pfy7HQs+0xfBYvXtyzZ88DDzzwwAMP7NGjRxAEs2bN+tnPfrbhhhu+/PLLrTqfdtppjz/++Jw5cw4//PDlLm3jjTe+6aabwvZVV11VGN1ozYk1AQAAAKAYNTQ07LHHHk899VQQBMlk8sUXX9x2221b9SlcNLOxsfFLl9ZqluXq1q3bnDlzHnnkkUceeWTu3Lnjxo0Lr4lZX1+/2267hQeNrpJC4plOp99///32WjlFOhI6AAAAAOu20p+cGLR5NnQRKS3t+MecPXv20KFDJ02aFARBWVnZ66+/vmymGQRBz549w8Znn33WxtJyuVw6nQ7bq3SBy8GDB7/11luDBw8OA81jjz225fU0V0ZlZeXWW2/9wQcfBEHw3nvvLfdZrAaxJgAAAAARSHTvEXUJxWv8+PFDhw4NhwOqra196623+vbtu9yeG2ywQdj49NNP21hgU1NTob2q43uXl5fffffdO++8cxAEL7744oIFC1qdCP+l+vfvH8aa8+fPb69V1G6x5vDhwzOZTHstbVmPP/742ls4AAAAABSJhx566NBDDw3b/fr1e+mll9Zff/0VdS6MaT5t2rRcLpdMLv+ak59//nnYKCsrC8fwWSUtx16fPn16IdbMZDINDQ3Nzc3hVThXpDCu0aomqm1ot1jzySefLBzICgAAy5X7YEJu0sRiPt0sP+ezNV8IAMBqu+mmm0444YSwveeee44ePbrtIc7XW2+92traRYsW5XK5uXPnFg7ebGXixIlhY++9916NqlKpVGlpaZj+FQ78/N///d/99tsvCIKePXvOmTOnjdnffPPNsNGvX7/2WlFOQgcAoINkX38l8/d7oq4CAKB4XXrppWeeeWbYPu6442688cZUKtX2LIlE4tvf/vZtt90WBMFrr702fPjw5XZ77LHHwsaBBx7Y8vZp06ZdddVVY8eO7dmz5/3337+iR6mvry8c0bjRRhuFjXAooSAI5s6d+9lnn2244YbLnXfmzJkLFiwI2wMGDGivdWUkdAAAOkju7dejLmEVJe0tAwAd5y9/+Ush0xw1atTNN9/8pZlm6LDDDgsbl1122XI7pNPp66+/Pmy3yj3z+fxVV131zDPP/P3vf583b96KHuKRRx4JG1VVVRtvvHHY3njjjbt16xa2w1x1ua644oqwMXTo0FW9KGcb2m1Hbf78+UvWpvaqEwCAqOQbG6MuYdUk+2wZdQkAQGcxefLkY445JmyPGjXq/PPPX/l5991333Bw8+eff/7RRx9dtsO5554bXt3y61//ep8+fVretfnmm2+++eZh+4QTTsjn88vOPmvWrGOPPTZsn3feeYWwNZFIXHjhhWF75MiRn3zyybLzvvLKK4VY85prrmnHNdZuJ6G34/U+AQBY95WWJqq7RF3EipWUJgcMSn19da48BQCwqvL5/FFHHRW299tvv/POO2+VZi8tLb3uuut+9KMfBUEwfPjwO+644+ijjw7HDmpqajr77LOvvPLKsOef/vSnVvMmEonbb799r732CoLg73//+zHHHHP11VcXjsHM5XJPPPHEkUceGaaiW2655amnntpy9uOOO+6yyy6bPn16LpfbbrvtHn300V122SW8K5PJ3H777ccdd1w4+YMf/KDluENrzrU1AQCIQHLQtqVHHRN1FQAAReGFF1547bXXwva///3v8vLyL51l4cKFLYcS+uEPf/jQQw89/PDDQRAcc8wxJ5988rBhw+rq6p544onsf0drvO666/r377/sovbcc8+LLrronHPOCYLgzjvvvPPOO7fffvuvfOUr8+bNe/bZZ+vq6sJuPXv2fOGFF8rKylrOW1ZWNmbMmAEDBjQ3N8+bN2/XXXfdZJNN9thjj/nz5z/99NPNzc1ht3322eeWW25p35XmakEAAAAAEKXbb7+90M7lcumV0GoJiUTiwQcf/OUvfxlOLlq06P777x89enQh07z55ptPOumkFRUwcuTI+++/v6amJpx8++2377zzztGjRxcyzaOOOuqjjz7q1avXsvNuueWWkydP/trXvhZOfvLJJ/fee+/jjz9eyDRHjhz55JNPlpaWtu9KE2sCAAAAQJRef70dRlZMpVJXXHHF9OnTzz333B133LG0tLSqqmq33Xa78sor582bVzgZfEUOO+ywOXPmPPTQQ0ceeeTmm2+eTCZra2v32WefSy65ZMqUKffcc09tbe2K5u3du/frr7/+yiuvjBgxYptttkmlUjU1Nfvvv/9VV101b968iy66KLkWRmIs9pPQlyxZ8tJLL1188cXPPvts1LUAAAAAQPsbN25cey1q0003veCCCy644ILVmLe8vPzggw8++OCDV2PeRCKxyy67FC6s2QE6NNZsbGx86KGHxowZ89lnny1cuLDV4bL5fD6fz2ez2cbGxoULFy5cuHDRokW5XK4jKwQAAAAAil/HxZr/+te/DjvssMJJ9QAAAAAAq6eDYs2xY8cedNBBUT9ZAAAAAGBd0BFDBuXz+cMPP3w1ZqytrT3hhBPuv//+WbNmdfSKAQAAAACKVUfEmuPHj580aVLY7tWr11NPPTV//vwlS5Zsu+224Y333XffwoUL582b9+677957772F2+vq6s4666zDDjtsww03jHpFAQAAAADFoiNizccee6zQfvPNN/fee++uXbtWV1f/+Mc/Dm985ZVXamtru3fvPnDgwCOPPHLs2LHnnntuEATZbHb48OFGDQIAAAAAWuqIWHPs2LFh47vf/W6vXr0Ktw8ZMiRsPPTQQy37JxKJCy644Nhjjw2CYPz48ffee2/UawkAAAAAKCIdEWu+8cYbYaPVFTa32mqrsDF58uT6+vpWc1177bWpVCoIguOPPz6TyUS9ogAAAACAYtERseZnn30WNvr27dvy9q5du9bW1obtwsU3C6qrq3/6058GQVBXV/fCCy9EvaIAAAAAgGLREbFmOp0OGzU1Na3u2n333cPG+++/v+yMw4cPDxv/+7//G9UKAgAAAACKTUfEmt26dQsbhXyzYLvttgsb48ePX3bGwlnqr776akTrBwAAAAAoOh0Ra2677bZhY+bMma3uGjhwYNgoXH+zpaqqqrDx+uuvR7WCAAAAAIBi0xGx5vbbbx82xowZ0+quwtU2n3nmmXw+3+reJUuWtGoAAAAAAHRErPnNb34zbPz+979vaGhoedfmm28eNhobG2fNmtVqxnHjxoWN7t27R7uaAAAAAIDi0RGx5m677ZZMJoMgqKur23fffRcuXFi4a8MNNywtLQ3bN910U8u58vn8RRddFLZ32GGHqFcUAAAAAFAsOiLWrKysPPPMM8P2iy++uP7665933nkTJ04MgiCZTP7whz8M7/rNb37z97//PTwVvbm5+Wc/+1nhaM1999036hUFAAAAABSLjog1gyA455xzNthgg7CdTqcvvPDCffbZJ5w8/fTTC90OP/zw7t2777rrrl26dLnhhhsKt3/729+OekUBAAAAAMWig2LNysrKN954o1u3boVbCueVb7XVVoUDNoMgWLBgwauvvppOpwu3HHXUUVtssUXUKwoAAAAAKBYdFGsGQbDppptOnz791FNPDa+zOXjw4MJdN99883777bfcuQYPHvznP/856rUEAAAAABSRjos1gyDo0qXLlVdeuWTJktGjR7c8r7y0tHT06NFXXnllRUVF4cZUKnX++ee/+eablZWVUa8lAAAAAKCIlHT8Q1ZWVh5wwAGtbkylUqeeeuopp5wybdq0OXPmdO3adYsttigMkg4AAAAAUBBBrNmGZDK5xRZbuJImAABAfKXvuT1IFdeXzSAI8rlcZSYTBEGue4/mnYYELcZ+ACCOim5LAwAAQKzlJr4fdQnL939fgD8KUtOnBqf8OupyAFgjHXFtze9///uvvPJKLpeL+skCAADQ/hIlMTtiJvXZzPyihVFXAcAa6YhY829/+9uQIUN69ux56aWXzpw5M+qnDAAAQHtK9OkbxG5ohHQ66goAWCMd95Pa/PnzzzzzzDPPPHO33XY7++yz991337KysqifPgAAAGsq0bVb6U9Oyr70XLB4cdS1rFBuyeJg9qyoqwCg3URwpsBLL700fPjw0tLSk0466fjjj99mm22iXgkAAACskWSfLZN9toy6irY0/+et/D23R10FAO2mI05Cf++990aOHFldXd3yxnQ6fdVVVw0YMKBv37633XbbokWLol4VAAAAAEA8dESs2bdv34suumjhwoXPP//84Ycf3ureyZMn/+hHP1pvvfUOP/zwl19+2chCAAAAAEDbOiLWDKVSqd133/2+++5bvHjxPffcM3jw4FYd/v73v++22249evS45JJLPv3006jXDAAAAABQpCK4tmaXLl2OOuqoo4466uOPP77zzjsvv/zy+fPnF+5dsGDB2WefffbZZ++yyy4jR47cb7/9ysvLo15LAAAAwHJcN2Pmw/M+X/PlpNPpbDabTCbLyua2Y3kbl5V9f6P1NxUswLooglizYNNNNz377LPPPPPMN99884Ybbrj99ttb3vvqq68edNBBqVTqxBNPPOGEEwYOHBjtmgIAAABa+Vd7ZJpr1R8/nfXOTtvXlqSiLgRoZx13EvoKK0gmd9ppp9tuu62+vv7hhx/ea6+9Wt6bzWavvfbaQYMGRV0mAAAAEJQkElGXsGo+bmp6YaFhimEdFH2sWVBZWfk///M/Tz/99Pz58+++++7a2tqoKwIAAACWslVlxQZlpVFXsWoWZbNRlwC0vyhPQl9WLpd755137r333j/96U+LFvktBQAAAIpLKpEYPXjgyCnTJtY3tuNi8/l8LpdLJBLJZDscgJXJ5z9uaopsHQEdolhizY8++uiOO+649tprFyxYsOy9Rx99dNQFAgAAAEEQBF+r6fL4tu18sbi6urqGhoaysrJ2OXfz06bm3i+/Hs3aATpKxLHmvHnzHnzwwcsuu2zSpEnL3rv11lufc845hxxySJcuXaKtEwAAAAAoHtHEmk1NTf/+978vv/zyZ555Ztl7y8rKTj755OOPP36rrbaKdu0AAAAAAEWoQ2PNXC735ptv3njjjXfccUcul1u2w9ChQ0eOHPnNb36ztDRmlx8GAAAAADpMB8WakydPvvPOO6+88srlDgTUrVu3M8444wc/+EGvXr2iXiEAAAAAQLHriFhz0KBBEyZMWO5dhx9++KmnnrrLLru0y0hnAAAAAEBn0BGx5ocfftjqli222OKcc8457LDD2mWAMwAAAACgU+nQa2umUqkRI0aMGDFiwIABiUQi6ucOAAAAAMRSB8WaO++888iRI4cNG1ZeXh71UwYAAAAA4q0jYs0pU6b07t076mcKAAAAAKwjOmKgHpkmAAAAAKyMfD7/+uuv/+pXv9p1111ra2urq6t32GGHU0455dVXX83lcl86+/Tp0y+44IKddtqpS5cu3bp1Gz58+M0337xw4cLVK2bx4sXdu3cvKyv71re+1Ua32267rWwlvP766+24ojr02poAAAAAwIpMnTr10EMPHTt2bMsb33777bfffvuaa67Zdttt//nPf/bp02e58+ZyuTPPPPP3v/99yxsfffTRRx999MQTT3zwwQcPOuigVa3ne9/73vz584MgyGQybXQbM2ZMOp3u4HXVEUdrAgAAAABt++CDD/r161fINHv27HnggQceeOCB3bp1C28ZN25c//79J06cuOy8+Xz+Jz/5SSHTrKmp+Z//+Z899tgjnMxmswcffPDdd9+9SvXcd999//rXv1am5xNPPNHxq0usCQAAAAARa2pq2muvvbLZbBAEW2211bhx4+bMmfPII4888sgj8+bNe/XVV8PLPKbT6T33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TZoUBEFZWdnrr7++bKYZBEHPnj3DxmeffdbG0nK5XDqdDtstL3B5//33P/zww0EQXHnllVtuueVaWXuVlVtvvfUHH3wQBMF777233GexGsSaAAAAAERgy8qKqEsoXuPHjx86dGh4EGVtbe1bb73Vt2/f5fbcYIMNwsann37axgKbmpoK7erq6rAxZ86c733ve0EQfO1rXzvllFPW3tPp379/GGvOnz+/vZYp1gQAAACAIvLQQw8deuihYbtfv34vvfTS+uuvv6LOhTHNp02blsvlkis4sPTzzz8PG2VlZeEYPkEQ/Otf/woP4XzzzTcLN7ZUGFzoX//6V2F49A8++GCLLbYI25lMpqGhobm5uUePHm08o8K4RoVEdc25tiYAAAAAFIubbrqpkGnuueee48aNayPTDIJgvfXWq62tDYIgl8vNnTt3Rd0mTpwYNvbee+/ldkgvT8vBhQo35v976YD//d//LS0tra2t3Wabbdp+Um+++WbY6NevX3utKEdrAgAAAEBRuPTSS88888ywfdxxx914442pVKrtWRKJxLe//e3bbrstCILXXntt+PDhy+322GOPhY0DDzywcOOWW2555JFHtrHwadOmvfzyy0EQdOvWbdiwYeGNhSMuBw4cGDbmzp372WefbbjhhstdyMyZMxcsWBC2BwwY0F7rSqwJAAAAANH7y1/+Usg0R40adf7556/kjIcddlgYa1522WXLjTXT6fT1118ftlt22HPPPffcc882lvzWW2997WtfC4Jg9913v/fee1vdu/HGG3fr1i28XOZtt91WKL6VK664ImwMHTq0a9eu7bW6nIQOAAAAABGbPHnyMcccE7ZXKdMMgmDfffcNBzd//vnnH3300WU7nHvuueHVLb/+9a/36dOnvWpOJBIXXnhh2B45cuQnn3yybJ9XXnmlEGtec8017bjGxJoAAAAAEKV8Pn/UUUeF7f322++8885bpdlLS0uvu+66sD18+PC//OUvhWtiNjU1nXbaaZdeemk4+ac//al9Kz/uuOM222yzIAhyudx222336quvFu7KZDK33HLLkCFDwskf/OAHO+ywQzs+tJPQAQAAACBKL7zwwmuvvRa2//3vf5eXl3/pLAsXLqysrCxM/vCHP3zooYcefvjhIAiOOeaYk08+ediwYXV1dU888URhNPPrrruuf//+7Vt5WVnZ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m6OuYhU0Nzen0+mwnc/n41V8Z5BOp3O5nNel2LR844STyaSfjopI+AIlEgnvnWLT6o2TSqWirogvZDKZ8AXyxik29taKXGFvLZFIRF0LX1h2b81Gp6gUXiCfaUEQ5HK5qEuAGBBrdoQrrrjiiiuuiLoKAAAAAFhHOJIIAAAAAIiZRD6fj7qGddnUqVObmpqirmKV3X777R988EHY7tu3709+8pOoK2Ip2Ww2CIJkMum0pqIyduzYv/3tb4XJkSNHdunSJeqi+EIul8vn84lEwsUBikoulxs5cmRh8sADD9x9992jLoov5PP58CQ452kWm3vuuWf8+PFhe9NNNz3xxBOjroilhBsde2vF5t13373rrrsKk7/61a969OgRdVF8wd7astZff/3u3btHXQUULyehr119+vSJuoTV0dDQMH369LC9wQYbbL311lFXBDEwefLkwhsnCIItttjCLgh8qVwu1/KNU1lZaaMDK6O5ubnw3qmpqfHGgZUxc+bMlhudzTbbbJNNNom6KABWn99AAAAAAICYEWsCAAAAADEj1gQAAAAAYkasCQAAAADEjFgTAAAAAIgZsSYAAAAAEDNiTQAAAAAgZsSaAAAAAEDMiDUBAAAAgJgpiboAitGQIUN69uwZtjfffPOoy4F42GSTTQ455JDCZHl5edQVQTy0fOP069cv6nIgHnbaaafq6uqwvfHGG0ddDsRDr169Wm50qqqqoq4IgDWSyOfzUdcAAAAAALAKnIQOAAAAAMSMWBMAAAAAiBmxJgAAAAAQM2JNAAAAACBmxJoAAAAAQMyINQEAAACAmBFrAgAAAAAxI9YEAAAAAGKmJOoCKC5z5sx56qmnXnvttU8++SSVSg0YMGCXXXbZY489qqqqoi4NitS///3v66+//ku7XXbZZVtttVXUxUKU8vn86aef/tFHH1188cUDBw780v42SRCs4hvHJonOLJ/PT5o06fnnn58wYcLHH3+cy+V69+49aNCgb3zjG1tttVUikWh7dhsdgDgSa/J/8vn8HXfc8eCDD7a88Y033njjjTduvPHGs88+e+edd466RihG48ePz2azUVcBMfDUU09NnDgxCIJ8Pt92T5skKFj5N05gk0QnNnv27N/+9reTJ09ueePkyZMnT578r3/9q0+fPuecc84GG2yw3HltdADiy0noBEEQ5PP5a6+9trAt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3TRsLFq0qI1LMs2fP7+urq7VLMBy2STB6rFJggceeKCQaQ4bNuzCCy/80iMrbXQA1gFiTYLC5vzBBx9cbodsNvvoo4+GbZtzCHXv3r1Lly5h+9///veKuv3jH/8IGwMGDKiuro66aih2NkmwGmyS6OSefvrpO+64I2wfddRRJ510UjK5Ut9zbXQA4k6sSbD99tuHV79+991333jjjWU73HXXXeGVmAYNGrTBBhtEXS8UhUQi8b3vfS9s33nnnXPnzl22zwcffPDQQw+F7Z/+9KdRlwwxYJMEq8Emic5s1qxZV111Vdg+6qijjjrqqJWf10YHIO7EmgSpVOr4448P2xdccMHTTz9duGZ2Op2+9dZbH3jggXDyZz/7WdTFQhEZNmzY+uuvHwRBPp8/5ZRTWp6+lM1mn3zyydNPPz2c3Hvvvfv27Rt1vRADNkmwemyS6Jzy+fzll18etrfffvsjjzxylWa30QGIu0Qbg77ReeTz+Ysvvvi1114LJ6uqqrbffvumpqa33norl8uFNx5//PEHHnhg1JVCcZk1a9aJJ56YyWTCyZ49ew4cOHDJkiXjxo0r3PjVr3511KhRqVQq6mIhYn/4wx/GjBkTBMEll1wyaNCgFXWzSYKWVvKNE9gk0Sm9++67Z511VthOJBIrc+753/72t5aX3bTRAYi11KhRo6KugeglEondd9+9sbHx/fffD4IgnU5//PHHn376aSH1Pumkkw444ICoy4Si06VLl29+85vvvvvu559/HgRBfX39tGnTZs6cWdgP/s53vnPKKaes5AWeYN32yiuvTJ06NQiCb37zm22cymeTBC2t5BsnsEmiU/rrX/86efLkwmR+JXznO99pmezb6ADEWknUBVAsksnkj370o4MOOuiJJ5548803p0yZUlJSssUWWwwdOnTvvfeuqamJukAoUj169Ljiiis+/PDDp556avz48Z9++ml5efmAAQO+9rWv7bnnnt47sBpskmD12CTR2Xz44YdrvhAbHYD4chI6AAAAABAzTkIBAAAAAGJGrAkAAAAAxIxYEwAAAACIGbEmAAAAABAzYk0AAAAAIGbEmgAAAABAzIg1AQAAAICYEWsCAAAAADEj1gQAAAAAYkasCQAAAADEjFgTAAAAAIgZsSYAAAAAEDNiTQAAAAAgZsSaAAAAAEDMiDUBAAAAgJgRawIAAAAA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)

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

A level, so it is never summed over timeslices: each value is the
closing state of its hour.

Saving results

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

- The default `timeframe = "highest"` returns every timeslice; it sums
  nothing. Use `"lowest"` or `apply_weights = TRUE` to get annual
  totals.
- A per-timeslice value is one occurrence: on a sampled calendar,
  multiply by the weight before summing.
- Summing a capacity over years, or a level over timeslices, gives a
  number with no meaning.
- Milestone values are for one year of the period; `apply_period_length`
  is for totals over the horizon.
- `merge = FALSE` (the default) returns a list, even for a single name.

[nestedscales](https://optimal2050.github.io/nestedscales/r/articles/cheatsheet-nestedscales.html)
→
[timescales](https://optimal2050.github.io/timescales/r/articles/cheatsheet-timescales.html)
·
[geoscales](https://optimal2050.github.io/geoscales/r/articles/cheatsheet-geoscales.html)
→ **energyRt** →
[multimod](https://optimal2050.github.io/multimod/r/articles/cheatsheet-multimod.html)
→ solvers See also: [Get
started](https://energyRt.org/articles/cheatsheet-get-started.html) ·
[TOPIA, the example
model](https://energyRt.org/articles/cheatsheet-topia.html) ·
[Visualization](https://energyRt.org/articles/cheatsheet-visualization.html)
· [Variables](https://energyRt.org/articles/cheatsheet-variables.html)
