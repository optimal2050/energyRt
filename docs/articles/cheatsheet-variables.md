# Cheat sheet: Variables

The solver's unknowns: every model variable by what it belongs to, which
are free, and how the costs add up to the objective

[PDF, A4, one
page](https://energyRt.org/cheatsheets/energyRt-cheatsheet-variables.pdf)
· energyRt 0.91.5.9028 (dev) · 2026-12-19

Variables are the solution

``` r
getData(scen, name = "vTechCap",
        merge = TRUE) |>
  select(name, tech, region, year, value)
```

``` out
# A tibble: 6 × 5
  name     tech  region  year     value
  <chr>    <chr> <chr>  <int>     <dbl>
1 vTechCap EGAS  R1      2030 0.0000925
2 vTechCap EGAS  R1      2035 0.0000925
3 vTechCap EGAS  R1      2045 0.0000925
4 vTechCap EWIN  R1      2030 0.0153   
5 vTechCap EWIN  R1      2035 0.0153   
6 vTechCap EWIN  R1      2045 0.0153   
```

From costs to the objective

``` r
vTotalCost[r,y] = vSupCost + vTechEac + vTechFixom
  + vTechVarom + vTechRetCost + vStorageEac
  + vStorageFixom + vStorageVarom
  + vStorageShortCost + vStorageRetCost
  + vTradeEac + vTradeFixom + vTradeRetCost
  + vImportIrCost + vExportIrCost
  + vImportRowCost + vExportRowCost
  + vTaxCost + vSubsCost + vTotalUserCosts
  + vDummyImportCost + vDummyExportCost
vObjective = Σ(r,y) vTotalCost[r,y] × pPeriodLen[y]
  × pDiscountFactor[r,y] × pObjWeight[r,y]
```

Verification

``` r
tc <- getData(scen, name = "vTotalCost",
  apply_period_length = TRUE, merge = TRUE)
df <- getData(scen, name = "pDiscountFactor",
  merge = TRUE)
f <- df$value[match(tc$year, df$year)]
f[is.na(f)] <- 1   # default: the first year
c(sum = sum(tc$value * f),
  vObjective = get_variable(scen,
    "vObjective")$value)
```

``` out
       sum vObjective 
  19.36555   19.36555 
```

Technology

|  |  |  |
|----|----|----|
| `vTechAct` | Activity level of technology | r,y,t,wyear |
| `vTechInp` | Input level | c,r,y,t,wyear |
| `vTechOut` | Commodity output from technology - tech timeframe | c,r,y,t,wyear |
| `vTechAInp` | Auxiliary commodity input | c,r,y,t,wyear |
| `vTechAOut` | Auxiliary commodity output | c,r,y,t,wyear |

|  |  |  |
|----|----|----|
| `vTechNewCap` | New capacity | ry |
| `vTechRetiredStock` | Early retired stock | ry |
| `vTechRetiredNewCap` | Early retired new capacity | ryy |
| `vTechPhaseOut` | Capacity reaching the end of its operational life | ry |
| `vTechStockCap` | Surviving exogenous (legacy) capacity, after scheduled departures and early retirement | ry |
| `vTechStockPhaseOut` | Exogenous capacity leaving on the decommissioning schedule | ry |
| `vTechCap` | Total capacity of the technology | ry |

Capacity accounting

``` r
vTechCap[y] = vTechStockCap[y]
  + Σ(v alive) pPeriodLen[v]
      × vTechNewCap[v]  − early retirements
vTechEac[y] = Σ(v paying) pTechEac[v]
  × pPeriodLen[v] × vTechNewCap[v]  − …
vTechInv[y] = pTechInvcost[y]
  × vTechNewCap[y]
```

Storage

|  |  |  |
|----|----|----|
| `vStorageAInp` | Aux-commodity input to storage | c,r,y,t,wyear |
| `vStorageAOut` | Aux-commodity input from storage | c,r,y,t,wyear |
| `vStorageInp` | Storage input | c,r,y,t,wyear |
| `vStorageOut` | Storage output | c,r,y,t,wyear |
| `vStorageLevel` | Storage level | c,r,y,t,wyear |
| `vStorageShort` | Storage level shortfall below a tier's target | tier,c,r,y,t,wyear |

|  |  |  |
|----|----|----|
| `vStorageOutStockCap` | Surviving exogenous (legacy) storage discharging capacity | ry |
| `vStorageInpStockCap` | Surviving exogenous (legacy) storage charging capacity | ry |
| `vStorageStgStockCap` | Surviving exogenous (legacy) storage energy (reservoir) capacity | ry |
| `vStorageStockPhaseOut` | Exogenous storage capacity leaving on the decommissioning schedule | ry |
| `vStoragePhaseOut` | Storage capacity reaching the end of its operational life | ry |
| `vStorageOutRetiredStock` | Early retired storage discharging stock | ry |
| `vStorageOutRetiredNewCap` | Early retired new storage discharging capacity | ryy |
| `vStorageInpRetiredStock` | Early retired storage charging stock | ry |
| `vStorageInpRetiredNewCap` | Early retired new storage charging capacity | ryy |
| `vStorageStgRetiredStock` | Early retired storage energy (reservoir) stock | ry |
| `vStorageStgRetiredNewCap` | Early retired new storage energy (reservoir) capacity | ryy |
| `vStorageOutCap` | Storage capacity | ry |
| `vStorageOutNewCap` | Storage new capacity | ry |
| `vStorageStgCap` | Storage energy (storing) capacity | ry |
| `vStorageInpCap` | Storage charging (input) capacity | ry |
| `vStorageInpNewCap` | Storage new charging (input) capacity | ry |
| `vStorageStgNewCap` | Storage new energy (storing) capacity | ry |

Trade

|  |  |  |
|----|----|----|
| `vTradeRetiredStock` | Early retired trade stock | y |
| `vTradeRetiredNewCap` | Early retired new trade capacity | yy |
| `vTradeStockCap` | Surviving exogenous (legacy) trade capacity | y |
| `vTradePhaseOut` | Trade capacity reaching the end of its operational life | y |
| `vTradeStockPhaseOut` | Exogenous trade capacity leaving on the decommissioning schedule | y |
| `vTradeIr` | Total physical trade flows between regions | c,r,r,y,t,wyear |
| `vTradeIrAInp` | Trade auxilari input | c,r,y,t,wyear |
| `vTradeIrAOut` | Trade auxilari output | c,r,y,t,wyear |
| `vTradeCap` | Trade capacity | y |
| `vTradeNewCap` | New trade capacity | y |

Supply, demand, rest of the world

|                 |                                |               |
|-----------------|--------------------------------|---------------|
| `vSupOut`       | Output of supply               | c,r,y,t,wyear |
| `vSupReserve`   | Cumulative supply (weighted)   | cr            |
| `vDemInp`       | Input to demand                | c,r,y,t,wyear |
| `vExportRowCum` | Cumulative export to the ROW   | c             |
| `vExportRow`    | Export to the ROW              | c,r,y,t,wyear |
| `vImportRowCum` | Cumulative import from the ROW | c             |
| `vImportRow`    | Import from the ROW            | c,r,y,t,wyear |

Balances, totals, emissions

|  |  |  |
|----|----|----|
| `vEmsFuelTot` | Total emissions from fuels combustion (technologies) | c,r,y,t,wyear |
| `vBalance` | Net commodity balance (all sources) | c,r,y,t,wyear |
| `vAggOutTot` | Aggregated commodity output (weighted) | c,r,y,t,wyear |
| `vOutTot` | Total commodity output (all processes) (weighted) | c,r,y,t,wyear |
| `vInpTot` | Total commodity input (all processes) (weighted) | c,r,y,t,wyear |
| `vSupOutTot` | Total commodity supply (weighted) | c,r,y,t,wyear |
| `vTechInpTot` | Total commodity (main & aux) input to technologies (weighted) | c,r,y,t,wyear |
| `vTechOutTot` | Total commodity (main & aux) output from technologies (weighted) | c,r,y,t,wyear |
| `vStorageInpTot` | Total commodity (main & aux) input to storage (weighted) | c,r,y,t,wyear |
| `vStorageOutTot` | Total commodity (main & aux) output from storage (weighted) | c,r,y,t,wyear |
| `vDummyImport` | Dummy import (for debugging) | c,r,y,t,wyear |
| `vDummyExport` | Dummy export (for debugging) | c,r,y,t,wyear |
| `vImportTot` | Total regional import (Ir + ROW) (weighted) | c,r,y,t,wyear |
| `vExportTot` | Total regional export (Ir + ROW) (weighted) | c,r,y,t,wyear |
| `vTradeIrAInpTot` | Trade total auxilari input (weighted) | c,r,y,t,wyear |
| `vTradeIrAOutTot` | Trade auxilari output total (weighted) | c,r,y,t,wyear |

Costs of processes

|  |  |  |
|----|----|----|
| `vTechInv` | Overnight investment costs | ry |
| `vTechEac` | Annualized investment costs | ry |
| `vTechRetCost` | Early retirement costs | ry |
| `vTechFixom` | Fixed O&M costs | ry |
| `vTechVarom` | Variable O&M costs (AVarom + CVarom + ActVarom) | ry |
| `vStorageFixom` | Storage fixed O&M costs | ry |
| `vStorageVarom` | Storage variable O&M costs | ry |
| `vStorageShortCost` | Storage level shortfall costs (weighted) | ry |
| `vTradeEac` | Annualized investments in Interregional trade capacity | ry |
| `vTradeFixom` | Interregional trade fixed O&M costs | ry |
| `vTradeRetCost` | Trade early retirement costs | ry |
| `vStorageRetCost` | Storage early retirement costs | ry |
| `vStorageInv` | Storage investments | ry |
| `vStorageEac` | Storage EAC investments | ry |
| `vTradeInv` | Investment in trade capacity (overnight) | ry |

Other costs and the objective

|                    |                                               |          |
|--------------------|-----------------------------------------------|----------|
| `vSupCost`         | Supply costs (weighted)                       | ry       |
| `vTotalCost`       | Regional annual total costs (weighted)        | ry       |
| `vObjective`       | Objective costs                               |          |
| `vTaxCost`         | Total tax levies (tax costs)                  | levy,r,y |
| `vSubsCost`        | Total subsidies (substracted from costs)      | levy,r,y |
| `vDummyImportCost` | Dummy import costs (weighted)                 | cry      |
| `vDummyExportCost` | Dummy export costs (weighted)                 | cry      |
| `vImportIrCost`    | Import costs from other regions               | ry       |
| `vExportIrCost`    | Credits (revenue) for export to other regions | ry       |
| `vImportRowCost`   | Import costs from the ROW                     | ry       |
| `vExportRowCost`   | Credits for export to the ROW                 | ry       |
| `vTotalUserCosts`  | Total additional costs (set by user)          | ry       |

Reading variables

``` r
get_variable(scen, "vTechNewCap")
```

``` out
     tech region  year        value
   <fctr> <fctr> <int>        <num>
1:   EGAS     R1  2030 9.250009e-05
…
```

|                               |                         |
|-------------------------------|-------------------------|
| `parameters = FALSE`          | variables only          |
| `name_ = "Cost$"`             | by regular expression   |
| `findData(scen, "variables")` | what the solution holds |

Computed in R

``` r
getData(scen, name = "vTechEmsFuel",
  year = 2030, merge = TRUE) |>
  select(tech, comm, timeslice, value)
```

``` out
# A tibble: 1 × 4
  tech  comm  timeslice  value
  <chr> <chr> <chr>      <dbl>
1 EGAS  CO2   WIN       0.0400
```

Dimensions

|                |             |                  |
|----------------|-------------|------------------|
| `levy`, `tier` | spelled out | process: dropped |

See also:
[Parameters](https://energyRt.org/articles/cheatsheet-parameters.html) ·
[Equations](https://energyRt.org/articles/cheatsheet-equations.html) ·
[Results](https://energyRt.org/articles/cheatsheet-results.html) ·
[Custom
constraints](https://energyRt.org/articles/cheatsheet-constraints.html)
