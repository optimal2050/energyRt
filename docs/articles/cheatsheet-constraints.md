# Cheat sheet: Custom constraints

Linear rules across the model's variables -- caps, shares, targets --
and extra costs in the objective

[PDF, A4, one
page](https://energyRt.org/cheatsheets/energyRt-cheatsheet-constraints.pdf)
· energyRt 0.91.5.9035 (dev) · 2026-12-28

Anatomy of a constraint

``` r
CO2CAP <- newConstraint("CO2CAP",
  eq = "<=",
  for.each = data.frame(comm = "CO2",
    year = c(2030, 2040, 2050)),
  ems = list(variable = "vEmsFuelTot"),
  rhs = data.frame(year = c(2030, 2050),
                   rhs = c(500, 100)),
  defVal = Inf)
```

|  |  |
|----|----|
| `for.each` | one row of the table = one equation; its columns fix those sets |
| `ems = list(...)` | a left-hand term: a variable summed over every set not fixed |
| `eq` | `"<="`, `">="` or `"=="` |
| `rhs` | by the `for.each` sets; years between are interpolated |
| `defVal` | the right-hand side where `rhs` has no row; set it |

The resulting equations

For each row of `for.each` (here: CO2 in 2030, 2040, 2050):

``` r
Σ(region, timeslice) vEmsFuelTot[CO2, y]
     <= rhs[y]       # 500, 300, 100
```

Each term is `Σ mult × variable`, summed over the sets that `for.each`
does not fix and narrowed by `for.sum`. Several terms add up on the
left.

Verification without a solver:

``` r
scen <- interpolate_model(mod, CO2CAP,
  name = "POL", ondisk = FALSE)
```

A term in full

`variable` chr the model variable, e.g. `"vTechCap"`, `"vTechOut"`,
`"vEmsFuelTot"`

`for.sum` list [`list()`](https://rdrr.io/r/base/list.html) of set
values the sum is restricted to, e.g. `list(tech = "EGAS")`

`mult` df coefficient: a number, or a table by sets

`process_` chr processes by regular expression; a base name selects all
its variants

`classes` chr process classes, e.g. `"technology"`, `"storage"`

`vintage` chr vintages of vintaged processes

`vintage_` chr vintages, by regular expression

`cluster` chr clusters of clustered processes

`cluster_` chr clusters, by regular expression

`proframe` list group of processes, e.g.
`list(flow = "ElectricityPlants", carrier = "FossilCoal")`

`commframe` list group of commodities, e.g.
`list(carrier = "FossilGas")`

`timeframe` chr take the variable at one time level, e.g. `"ANNUAL"`

`geoframe` chr take the variable at one region level, e.g. `"nation"`

`defVal` num default coefficient

`desc` chr description

`misc` list free list

newConstraint()

[`newConstraint`](https://energyRt.org/reference/newConstraint.html)`(name, desc, ..., eq, for.each, rhs, defVal, interpolation)`

Each `...` argument is one left-hand term, a
[`list()`](https://rdrr.io/r/base/list.html); its name is a label.

`name` chr set name

`desc` chr description

`eq` chr `"=="` (default), `"<="`, `">="`

`for.each` list the sets the constraint is written for, one equation per
row

`lhs` list the terms, built from `...`

`rhs` df right-hand side by the `for.each` sets

`defVal` num right-hand side where `rhs` has no row

`interpolation` chr `"inter"` (default), `"back.inter.forw"`, ...: how
`rhs` fills years

`misc` list free list

A share

``` r
RES30 <- newConstraint("RES30",
  eq = ">=",
  for.each = data.frame(
    year = c(2040, 2050)),
  re = list(variable = "vTechOut",
    for.sum = list(tech = "EWIN",
                   comm = "ELC")),
  all = list(variable = "vTechOut",
    for.sum = list(comm = "ELC"),
    mult = -0.3),
  rhs = 0, defVal = 0)
```

`wind − 0.3 × all ≥ 0`: at least 30% of power from wind, per year.

A total over the horizon

``` r
NEWGAS <- newConstraint("NEWGAS",
  eq = "<=",
  cap = list(variable = "vTechNewCap",
    for.sum = list(tech = "EGAS")),
  rhs = 2, defVal = 2)
```

No `for.each`: one equation, summed over everything -- regions and
years. `vTechNewCap` is a yearly rate: a milestone enters once, whatever
the length of its period.

Targeting families

``` r
SEL <- newConstraint("SEL", eq = "<=",
  for.each = data.frame(year = 2050),
  cap = list(variable = "vTechCap",
    process_ = "^EW",
    classes = "technology"),
  rhs = 50, defVal = 50)
```

`process_`, `classes`, `vintage`, `cluster`: select processes without
listing them.

``` r
scen <- interpolate_model(mod, RES30,
  NEWGAS, SEL, name = "POL2",
  ondisk = FALSE)
```

All three accepted by the model.

Extra costs

[`newCosts`](https://energyRt.org/reference/newCosts.html)`(name, variable, mult, subset, …)`

Adds `Σ mult × variable` to the objective.

`name` chr set name

`desc` chr description

`variable` chr the variable charged

`subset` df set values it is restricted to, e.g. `list(tech = "EGAS")`

`mult` df cost per unit of the variable

`defVal` num default multiplier

`misc` list free list

``` r
FEE <- newCosts("FEE",
  variable = "vTechAct",
  mult = 2,
  subset = list(tech = "EGAS"))
```

Taxes and subsidies

For a price on a flow, a capacity or an emission,
[`newTax()`](https://energyRt.org/reference/newTax.html) and
[`newSubsidy()`](https://energyRt.org/reference/newSubsidy.html) are
shorter than a constraint -- see *Model bricks*.

``` r
CO2TAX <- newTax("CO2TAX", comm = "CO2",
  tax = data.frame(bal = 50))
```

[`newTax`](https://energyRt.org/reference/newTax.html)`(name, comm, process, classes, tax, …)`

Variables to constrain

|                 |                                     |                 |
|-----------------|-------------------------------------|-----------------|
| `vEmsFuelTot`   | Emissions from fuel combustion      | c,r,y,t,wyear   |
| `vBalance`      | Net commodity balance (all sources) | c,r,y,t,wyear   |
| `vTechNewCap`   | New capacity                        | ry              |
| `vTechCap`      | Total capacity of the technology    | ry              |
| `vTechAct`      | Activity level of technology        | r,y,t,wyear     |
| `vTechInp`      | Input level                         | c,r,y,t,wyear   |
| `vTechOut`      | Output of a main commodity          | c,r,y,t,wyear   |
| `vSupOut`       | Output of supply                    | c,r,y,t,wyear   |
| `vDemInp`       | Input to demand                     | c,r,y,t,wyear   |
| `vStorageOut`   | Storage output                      | c,r,y,t,wyear   |
| `vStorageLevel` | Storage level                       | c,r,y,t,wyear   |
| `vTradeIr`      | Trade flow between regions          | c,r,r,y,t,wyear |
| `vExportRow`    | Export to the rest of the world     | c,r,y,t,wyear   |
| `vImportRow`    | Import from the rest of the world   | c,r,y,t,wyear   |

Two sets with the same name (`vTradeIr` has two regions) are addressed
as `src`, `dst` in `for.each` and `for.sum`.

Pitfalls

- Always set `defVal`: without it a missing `rhs` row is 0, and a `<=`
  cap at zero disables the constrained variables.
- A `for.sum` name that matches nothing is an error, not a silent zero.
- A year outside the horizon drops the row, with a warning.
- A variable present at several time levels: pin one with `timeframe =`
  (and `geoframe =` for regions), so levels are not summed together.
- Use the owning process's own bounds (`cap.up`, `af.up`) where they
  suffice; constraints are for rules across objects.
- A term with `lag.year` or `lead.year` reads the previous or the next
  milestone; its `mult` is raised to the years between them.
- To see what a constraint costs, solve with `duals = "<name>"`; to see
  how far the model would go without it, with `exclude = "<name>"`.

See also: [Model
bricks](https://energyRt.org/articles/cheatsheet-bricks.html) ·
[Variables](https://energyRt.org/articles/cheatsheet-variables.html) ·
[Workflow &
scenarios](https://energyRt.org/articles/cheatsheet-workflow.html)
