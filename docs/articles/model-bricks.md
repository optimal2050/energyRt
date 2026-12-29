# Model bricks: commodities, processes, and policies

![Four energyRt flow diagrams: gas supply, a gas-to-electricity
technology, an electricity battery with charger reservoir and
discharger, and an electricity trade node connecting western and eastern
regions.](model-bricks_files/figure-html/bricks-overview-1.png)

Four representative process objects drawn by energyRt: a source, a
converter, temporal storage, and spatial trade.

An energyRt model is assembled from a small set of building blocks —
*bricks*:

- **commodities** — the things that flow (fuels, electricity, heat,
  emissions, materials);
- **processes** — the elements that move and convert them (supply,
  demand, trade, storage, technologies …);
- **custom constraints** — extra linear limits you impose on the
  solution (an emission cap, a build limit);
- **structures** — the containers that hold everything: a
  **repository**, a **model**, and a **scenario**.

This article walks through each brick and how it is drawn.

## Commodities

A **commodity** is any quantity that flows through the model. Energy
carriers (`COA`, `GAS`, `ELC`, `HEAT`), environmental accounting
commodities (`CO2`, `NOx`) and materials (`WATER`, `MAT`) are all
commodities — they differ only in which processes produce and consume
them.

A fuel commodity can carry **emission factors** (`emis`): how much of an
environmental commodity is released per unit burned. `timeframe` sets
the finest calendar level at which the commodity is tracked.

``` r

COA <- newCommodity("COA", desc = "Coal", unit = "PJ", timeframe = "ANNUAL",
                    emis = data.frame(comm = "CO2", unit = "kt/PJ", emis = 95))
GAS <- newCommodity("GAS", desc = "Natural gas", unit = "PJ",
                    timeframe = "ANNUAL",
                    emis = data.frame(comm = "CO2", unit = "kt/PJ", emis = 56))
ELC  <- newCommodity("ELC",  desc = "Electricity", unit = "GWh", timeframe = "HOUR")
HEAT <- newCommodity("HEAT", desc = "Heat",        unit = "PJ",  timeframe = "HOUR")
CO2  <- newCommodity("CO2",  desc = "Carbon dioxide", unit = "kt")   # accounting commodity
names(getData(COA))
#> [1] "units" "emis"
```

Because a commodity’s emission factors are just data, they can be
compared with
[`autoplot()`](https://ggplot2.tidyverse.org/reference/autoplot.html)
(see the *autoplot* article for the full set of arguments):

``` r

autoplot(COA, GAS)   # emission intensity of the two fuels
```

![](model-bricks_files/figure-html/comm-plot-1.png)

## Processes

**Processes** are the model elements that move and convert commodities.
energyRt has seven of them, and every one has a
[`draw()`](https://energyRt.org/reference/draw.md) method that renders a
schematic of its inputs, outputs, auxiliary commodities and key
coefficients.

| Process | Role | Main commodity flow |
|----|----|----|
| `supply` | domestic source of a commodity | → out |
| `demand` | final consumption (a sink) | in → |
| `import` | purchase from the rest of the world | → out |
| `export` | sale to the rest of the world | in → |
| `trade` | move a commodity between regions | in ↔︎ out (per region) |
| `storage` | shift a commodity across time | in → 
``` math
store
```
 → out |
| `technology` | convert input commodities into outputs | in → **use → activity** → out |

### supply

A source of a commodity, with an availability bound and a cost (see the
*autoplot* article for the by-year view of the same data).

``` r

SUP_COA <- newSupply(
  name = "SUP_COA", desc = "Coal supply", commodity = "COA", unit = "PJ",
  reserve = data.frame(region = "R1", res.up = 2e5),
  supply = data.frame(region = "R1", year = NA_integer_, timeslice = "ANNUAL",
                            ava.up = 1e3, cost = 10))
draw(SUP_COA)
```

![](model-bricks_files/figure-html/sup-1.png)

### demand

A commodity sink; `dem` is the demanded quantity over years/timeslices.

``` r

DEM_ELC <- newDemand(
  name = "DEM_ELC", desc = "Electricity demand", commodity = "ELC", unit = "GWh",
  demand = data.frame(region = "R1", year = c(2020, 2050), timeslice = "ANNUAL",
                   demand = c(100, 300)))
draw(DEM_ELC)
```

![](model-bricks_files/figure-html/dem-1.png)

### import / export

Trade with the “rest of the world” at a `price`, bounded by `imp.*` /
`exp.*`.

``` r

IMP_GAS <- newImport(
  name = "IMP_GAS", desc = "Gas import", commodity = "GAS", unit = "PJ",
  import = data.frame(region = "R1", year = c(2020, 2050), price = 6, imp.up = 500))
draw(IMP_GAS)
```

![](model-bricks_files/figure-html/impexp-1.png)

``` r


EXP_OIL <- newExport(
  name = "EXP_OIL", desc = "Oil export", commodity = "OIL", unit = "Mt",
  export = data.frame(region = "R1", year = c(2020, 2050), price = 500, exp.up = 100))
draw(EXP_OIL)
```

![](model-bricks_files/figure-html/impexp-2.png)

### trade

Moves a commodity along `routes` (`src` → `dst`) between regions with a
transport efficiency `teff`.
[`draw()`](https://energyRt.org/reference/draw.md) shows the flows for
one node at a time.

``` r

PIPE <- newTrade(
  name = "PIPE", desc = "Gas pipeline", commodity = "GAS",
  units = data.frame(capacity = "GW", activity = "PJ", currency = "MUSD"),
  cap2act = 31.536,   # PJ per GW-year
  routes = data.frame(src = c("R1", "R2"), dst = c("R2", "R3")),
  trade  = data.frame(src = c("R1", "R2"), dst = c("R2", "R3"), teff = c(0.97, 0.96)))
draw(PIPE, node = "R2")   # imports from R1, exports to R3
```

![](model-bricks_files/figure-html/trade-1.png)

### storage

Shifts a commodity across time. `seff` holds the
charging/discharging/holding efficiencies
(`inp.eff`/`out.eff`/`stg.eff`) and `duration` is the storage duration.

``` r

STG_ELC <- newStorage(
  name = "STG_ELC", desc = "Battery", commodity = "ELC",
  units = data.frame(capacity = "GW", activity = "GWh", currency = "MUSD"),
  seff = data.frame(inp.eff = 0.9, out.eff = 0.9, stg.eff = 0.999),
  duration = 4,                                   # 4 hours of storage per unit power
  aux  = data.frame(acomm = "MAT", unit = "kt"),
  # a storage has three parts, so an aux coupling must say WHICH capacity it
  # scales with: `out.` the discharger, `inp.` the charger, `stg.` the
  # reservoir. (A technology has one capacity and keeps the bare names.)
  aeff = data.frame(acomm = "MAT", out.ncap2ainp = 0.25))  # per new discharge capacity
draw(STG_ELC)
```

![](model-bricks_files/figure-html/stg-1.png)

### Anatomy of a technology

A `technology` converts **input** commodities into **output**
commodities. Read its diagram left-to-right through four internal
stages:

       input(s)  ──▶  use  ──▶  activity  ──▶  output(s)
                 cinp2use   use2cact      cact2cout

- **`cinp2use`** — how much of a common *use* each unit of a commodity
  input provides (e.g. converting fuels to a common energy basis).
- **`use2cact`** — *use* to the technology’s **activity** (the central
  variable that all costs, availability and capacity are tied to).
- **`cact2cout`** — activity to each **output** commodity (efficiency /
  yield). All three default to `1`.

``` r

BOILER <- newTechnology(
  name = "BOILER", desc = "Gas boiler",
  input  = data.frame(comm = "GAS",  unit = "PJ"),
  output = data.frame(comm = "HEAT", unit = "PJ"),
  units = data.frame(capacity = "GW", activity = "PJ", currency = "MUSD"),
  ceff = data.frame(comm = c("GAS", "HEAT"),
                    cinp2use  = c(1,  NA),
                    cact2cout = c(NA, 0.9)),   # 90% efficiency
  cap2act = 31.536)                            # PJ per GW-year
draw(BOILER)
```

![](model-bricks_files/figure-html/tech-chain-1.png)

The four column headers in the box (`inp`, `use`, `act`, `out`) are
exactly these stages; each coefficient is printed next to the flow it
scales.

#### Groups and shares

When several commodities are interchangeable on the input (or output)
side, put them in a **group**. A group is converted to *use* once (via
`ginp2use` in `geff`), and each member’s contribution is bounded by a
**share** (`grp.share.lo`/`grp.share.up`/`grp.share.fx` – named for the
GROUP they share, since `cap.share.fx` and `act.share.*` on `@cluster`
are different things). `cinp2ginp` converts each commodity into the
group’s common unit.

``` r

CHP <- newTechnology(
  name = "CHP", desc = "Co-firing plant (coal + biomass)",
  input = data.frame(comm = c("COA", "BIO"), group = "fuel", unit = "PJ"),
  output = data.frame(comm = "ELC", unit = "GWh"),
  units = data.frame(capacity = "GW", activity = "GWh", currency = "MUSD"),
  group = data.frame(group = "fuel", desc = "Blended fuel", unit = "PJ"),
  # inputs are PJ but the output is GWh: the PJ->GWh conversion (1 PJ =
  # 277.78 GWh) rides on `ginp2use`, so use/activity are measured in GWh
  geff  = data.frame(group = "fuel", ginp2use = 277.78),
  ceff  = data.frame(comm = c("COA", "BIO", "ELC"),
                    cinp2ginp = c(1, 1, NA),
                    cact2cout = c(NA, NA, 0.4),     # 40% efficiency
                    grp.share.up = c(1.0, 0.3, NA)),   # max 30% biomass
  cap2act = 8760)                                   # 1 GW x 8760 h = 8760 GWh
draw(CHP)
```

![](model-bricks_files/figure-html/tech-group-1.png)

The share range is drawn in square brackets next to each grouped
commodity.

**Mixed units live in the coefficients.** When inputs and outputs use
different units the conversion has to appear somewhere, so that *use*,
*activity* and `cap2act` agree — and a chain coefficient is the natural
place for it. Here the fuels are PJ and electricity is GWh:
`ginp2use = 277.78` converts the fuel group to GWh (so the technology
*operates* in GWh), and `cap2act = 8760` matches (1 GW × 8760 h). You do
not have to work the factor out by hand: `convert("PJ", "GWh", 1)` gives
it. The dedicated [units
article](https://energyRt.org/articles/units.md) explains where each
unit is declared, how
[`convert()`](https://energyRt.org/reference/convert.md) finds a factor,
and how currencies and currency-years are handled.

#### Activity, capacity and units

Everything a technology does is measured by its **activity**. Installed
**capacity** limits the *maximum* activity through the scalar `cap2act`:

- `cap2act` — “how much product (activity, or output commodity if
  identical) is produced per unit of capacity”. Its own units are
  *activity per capacity*, so the number depends on both. A power plant
  rated in `GW` running flat out for a year produces 8760 GWh, so
  `cap2act = 8760` with activity in `GWh` — and `cap2act = 31.536` for
  the same plant with activity in `PJ` (1 GW × 8760 h = 31.536 PJ),
  which is the convention *TOPIA I* uses.
- Capacity itself is bounded in the `capacity` slot: `stock`
  (pre-existing), `cap.lo/up/fx` (total), `ncap.lo/up/fx` (new builds)
  and `ret.lo/up/fx` (retirement). Availability factors `af`/`afs` bound
  activity within capacity: `af.up` caps activity in *each* timeslice as
  a fraction of capacity — a maximum capacity factor per slice, with
  `af.lo` as a must-run floor — while `afs` bounds activity *summed over
  a timeframe*, so `afs` with `timeslice = "ANNUAL"` is the annual
  capacity-factor bound (e.g. `afs.lo = 0.4` forces at least 40% annual
  utilization). A third variant, `afc.*` in the `ceff` slot, applies the
  same capacity-relative bound to an individual commodity flow instead
  of total activity.

##### Capacity in input vs. output units

Because capacity is tied to **activity**, whether it is expressed in
*input* or *output* units depends on where you place the efficiency.
Keep `cinp2use = 1` and put the loss on the output (`cact2cout = 0.9`)
and activity tracks the **input** — so capacity is in fuel-input units.
Move the efficiency to the input side instead and capacity becomes an
**output** rating:

``` r

# capacity rated on OUTPUT (e.g. a 1 GW_e turbine): activity == output
BOILER_out <- newTechnology(
  name = "BOILER_out", desc = "Boiler rated by heat output",
  input  = data.frame(comm = "GAS",  unit = "PJ"),
  output = data.frame(comm = "HEAT", unit = "PJ"),
  units = data.frame(capacity = "GW", activity = "PJ", currency = "MUSD"),
  ceff = data.frame(comm = c("GAS", "HEAT"),
                    cinp2use  = c(1 / 0.9, NA),   # efficiency on the input side
                    cact2cout = c(NA, 1)),        # activity == heat output
  cap2act = 31.536)
draw(BOILER_out)
```

![](model-bricks_files/figure-html/tech-caps-1.png)

Both boilers have the same 90% efficiency; they differ only in what a
unit of capacity *means* (fuel input vs. heat output).

#### Auxiliary commodities

**Auxiliary** commodities are extra flows tracked alongside the main
conversion — emissions (`NOx`, `SO2`, `CH4`, `PM10`, `PM25`), recovered
`HEAT`, land, cooling `WATER`, construction `MAT`erials, by-products.
They are declared in `aux` and linked in `aeff` by a coefficient named
`<driver>2a<out|inp>`:

- the **driver** is what scales the flow: `cinp` (commodity input),
  `cout` (output), `act` (activity), `cap` (installed capacity), `ncap`
  (new capacity), or storage terms;
- `…2aout` **produces** the aux commodity (emissions, recovered heat,
  by-products); `…2ainp` **consumes** it (water, materials, energy).

Each tab isolates one driver on the same base technology (`GAS → ELC`);
only the `aux` and `aeff` rows differ. Activity is the fuel burnt, in
PJ, and `cact2cout` turns it into GWh at 40% efficiency.

##### act2aout

Produced **per unit of activity** — the usual way to attach combustion
`NOx`.

``` r

TECH_ACT2AOUT <- newTechnology(
  name = "TECH_act2aout", desc = "aux via act2aout",
  input = data.frame(comm = "GAS", unit = "PJ"),
  output = data.frame(comm = "ELC", unit = "GWh"),
  units = data.frame(capacity = "GW", activity = "PJ", currency = "MUSD"),
  cap2act = 31.536,
  ceff = data.frame(comm = c("GAS", "ELC"), cinp2use = c(1, NA),
                    cact2cout = c(NA, 0.4 * 277.78)),   # GWh per PJ
  aux = data.frame(acomm = "NOx", unit = "kt"),
  aeff = data.frame(acomm = "NOx", act2aout = 0.20)
)
draw(TECH_ACT2AOUT)
```

![](model-bricks_files/figure-html/unnamed-chunk-2-1.png)

##### cout2aout

Produced **per unit of output** commodity — e.g. `SO2` scaling with
generation.

``` r

TECH_COUT2AOUT <- newTechnology(
  name = "TECH_cout2aout", desc = "aux via cout2aout",
  input = data.frame(comm = "GAS", unit = "PJ"),
  output = data.frame(comm = "ELC", unit = "GWh"),
  units = data.frame(capacity = "GW", activity = "PJ", currency = "MUSD"),
  cap2act = 31.536,
  ceff = data.frame(comm = c("GAS", "ELC"), cinp2use = c(1, NA),
                    cact2cout = c(NA, 0.4 * 277.78)),   # GWh per PJ
  aux = data.frame(acomm = "SO2", unit = "kt"),
  aeff = data.frame(acomm = "SO2", cout2aout = 0.01)
)
draw(TECH_COUT2AOUT)
```

![](model-bricks_files/figure-html/unnamed-chunk-3-1.png)

##### cinp2aout

Produced **per unit of input** commodity — e.g. fugitive `CH4` from the
fuel feed.

``` r

TECH_CINP2AOUT <- newTechnology(
  name = "TECH_cinp2aout", desc = "aux via cinp2aout",
  input = data.frame(comm = "GAS", unit = "PJ"),
  output = data.frame(comm = "ELC", unit = "GWh"),
  units = data.frame(capacity = "GW", activity = "PJ", currency = "MUSD"),
  cap2act = 31.536,
  ceff = data.frame(comm = c("GAS", "ELC"), cinp2use = c(1, NA),
                    cact2cout = c(NA, 0.4 * 277.78)),   # GWh per PJ
  aux = data.frame(acomm = "CH4", unit = "kt"),
  aeff = data.frame(acomm = "CH4", cinp2aout = 0.001)
)
draw(TECH_CINP2AOUT)
```

![](model-bricks_files/figure-html/unnamed-chunk-4-1.png)

##### cap2aout

Produced **per unit of installed capacity** (e.g. land occupied while
the plant stands).

``` r

TECH_CAP2AOUT <- newTechnology(
  name = "TECH_cap2aout", desc = "aux via cap2aout",
  input = data.frame(comm = "GAS", unit = "PJ"),
  output = data.frame(comm = "ELC", unit = "GWh"),
  units = data.frame(capacity = "GW", activity = "PJ", currency = "MUSD"),
  cap2act = 31.536,
  ceff = data.frame(comm = c("GAS", "ELC"), cinp2use = c(1, NA),
                    cact2cout = c(NA, 0.4 * 277.78)),   # GWh per PJ
  aux = data.frame(acomm = "LAND", unit = "km2"),
  aeff = data.frame(acomm = "LAND", cap2aout = 10)
)
draw(TECH_CAP2AOUT)
```

![](model-bricks_files/figure-html/unnamed-chunk-5-1.png)

##### ncap2aout

Produced **per unit of new capacity** — one-off, e.g. construction-dust
`PM10`.

``` r

TECH_NCAP2AOUT <- newTechnology(
  name = "TECH_ncap2aout", desc = "aux via ncap2aout",
  input = data.frame(comm = "GAS", unit = "PJ"),
  output = data.frame(comm = "ELC", unit = "GWh"),
  units = data.frame(capacity = "GW", activity = "PJ", currency = "MUSD"),
  cap2act = 31.536,
  ceff = data.frame(comm = c("GAS", "ELC"), cinp2use = c(1, NA),
                    cact2cout = c(NA, 0.4 * 277.78)),   # GWh per PJ
  aux = data.frame(acomm = "PM10", unit = "kt"),
  aeff = data.frame(acomm = "PM10", ncap2aout = 0.5)
)
draw(TECH_NCAP2AOUT)
```

![](model-bricks_files/figure-html/unnamed-chunk-6-1.png)

##### act2ainp

**Consumed per unit of activity** — e.g. cooling `WATER`.

``` r

TECH_ACT2AINP <- newTechnology(
  name = "TECH_act2ainp", desc = "aux via act2ainp",
  input = data.frame(comm = "GAS", unit = "PJ"),
  output = data.frame(comm = "ELC", unit = "GWh"),
  units = data.frame(capacity = "GW", activity = "PJ", currency = "MUSD"),
  cap2act = 31.536,
  ceff = data.frame(comm = c("GAS", "ELC"), cinp2use = c(1, NA),
                    cact2cout = c(NA, 0.4 * 277.78)),   # GWh per PJ
  aux = data.frame(acomm = "WATER", unit = "Mm3"),
  aeff = data.frame(acomm = "WATER", act2ainp = 0.1)
)
draw(TECH_ACT2AINP)
```

![](model-bricks_files/figure-html/unnamed-chunk-7-1.png)

##### cap2ainp

**Consumed per unit of capacity** — a stock of `MAT`erial tied up in the
plant.

``` r

TECH_CAP2AINP <- newTechnology(
  name = "TECH_cap2ainp", desc = "aux via cap2ainp",
  input = data.frame(comm = "GAS", unit = "PJ"),
  output = data.frame(comm = "ELC", unit = "GWh"),
  units = data.frame(capacity = "GW", activity = "PJ", currency = "MUSD"),
  cap2act = 31.536,
  ceff = data.frame(comm = c("GAS", "ELC"), cinp2use = c(1, NA),
                    cact2cout = c(NA, 0.4 * 277.78)),   # GWh per PJ
  aux = data.frame(acomm = "MAT", unit = "kt"),
  aeff = data.frame(acomm = "MAT", cap2ainp = 4)
)
draw(TECH_CAP2AINP)
```

![](model-bricks_files/figure-html/unnamed-chunk-8-1.png)

##### ncap2ainp

**Consumed per unit of new capacity** — `MAT`erials used to build (as in
the storage example above).

``` r

TECH_NCAP2AINP <- newTechnology(
  name = "TECH_ncap2ainp", desc = "aux via ncap2ainp",
  input = data.frame(comm = "GAS", unit = "PJ"),
  output = data.frame(comm = "ELC", unit = "GWh"),
  units = data.frame(capacity = "GW", activity = "PJ", currency = "MUSD"),
  cap2act = 31.536,
  ceff = data.frame(comm = c("GAS", "ELC"), cinp2use = c(1, NA),
                    cact2cout = c(NA, 0.4 * 277.78)),   # GWh per PJ
  aux = data.frame(acomm = "MAT", unit = "kt"),
  aeff = data.frame(acomm = "MAT", ncap2ainp = 2)
)
draw(TECH_NCAP2AINP)
```

![](model-bricks_files/figure-html/unnamed-chunk-9-1.png)

### A full aux inventory

Real technologies carry several aux flows at once. A coal plant might
emit `NOx`, `SO2`, `CH4`, `PM10` and `PM25`, recover `HEAT` as a
by-product, and consume cooling `WATER` and construction `MAT`erials —
all in a single `aux`/`aeff` pair, each row filling only the driver
column that applies:

``` r

PLANT <- newTechnology(
  name = "PLANT", desc = "Coal plant with a full aux inventory",
  input  = data.frame(comm = "COA", unit = "PJ"),
  output = data.frame(comm = "ELC", unit = "GWh"),
  units = data.frame(capacity = "GW", activity = "PJ", currency = "MUSD"),
  cap2act = 31.536,
  ceff = data.frame(comm = c("COA", "ELC"), cinp2use = c(1, NA),
                    cact2cout = c(NA, 0.4 * 277.78)),   # GWh per PJ
  aux  = data.frame(
    acomm = c("NOx", "SO2", "CH4", "PM10", "PM25", "HEAT", "WATER", "MAT"),
    unit  = c("kt",  "kt",  "kt",  "kt",   "kt",   "PJ",   "Mm3",   "kt")),
  aeff = data.frame(
    acomm     = c("NOx", "SO2", "CH4",  "PM10", "PM25", "HEAT", "WATER", "MAT"),
    act2aout  = c(0.20,  0.01,  0.001,  0.05,   0.03,   0.4,    NA,      NA),
    act2ainp  = c(NA,    NA,    NA,     NA,     NA,     NA,     0.1,     NA),
    ncap2ainp = c(NA,    NA,    NA,     NA,     NA,     NA,     NA,      2)))
draw(PLANT)
```

![](model-bricks_files/figure-html/aux-full-1.png)

### Timeframe (operating frequency)

A technology operates at a **timeframe** — the level of the calendar it
is dispatched on. By default it is the **finest (highest-frequency)**
timeframe among the commodities it uses: a plant producing hourly `ELC`
runs hourly, while one producing only annual `STEEL` runs annually. Set
`timeframe =` to force a coarser level (e.g. run an electricity plant at
`"SEASON"` rather than `"HOUR"` to shrink the model).

``` r

newTechnology(
  name = "WIND",
  output = data.frame(comm = "ELC", unit = "GWh"),
  units = data.frame(capacity = "GW", activity = "GWh"), cap2act = 8760,
  timeframe = "HOUR")            # dispatch hourly (else inferred from commodities)
```

## Looking at a brick

[`draw()`](https://energyRt.org/reference/draw.md) shows the structure
of a brick; printing it shows its data. Typing the name of an object
prints the table of each slot that carries data, with the columns in
use. The numbers in brackets are the rows and all the columns of the
slot, and the unused columns are named below the table. A table with
more than ten rows is cut to its first and last five.

``` r

BOILER
#> <technology> BOILER
#> Gas boiler
#> GW / PJ / MUSD | cap2act 31.536
#> 
#> input  [1 x 4]
#>    comm unit
#> 1:  GAS   PJ
#> unused: group, combustion
#> 
#> output  [1 x 3]
#>    comm unit
#> 1: HEAT   PJ
#> unused: group
#> 
#> units  [1 x 4]
#>    capacity activity currency
#> 1:       GW       PJ     MUSD
#> unused: use
#> 
#> ceff  [2 x 16]
#>    comm cinp2use cact2cout
#> 1:  GAS        1        NA
#> 2: HEAT       NA       0.9
#> unused: vintage, cluster, region, year, timeslice, use2cact, cinp2ginp,
#>   grp.share.lo, grp.share.up, grp.share.fx, afc.lo, afc.up, afc.fx
```

The same content as a tree, in colour where the console supports it:

``` r

print(BOILER, format = "tree")
#> <technology> BOILER
#> ├─desc<chr>: "Gas boiler"
#> ├─input<table [1 x 4]>
#> │ ├─comm<chr>: "GAS"
#> │ └─unit<chr>: "PJ"
#> ├─output<table [1 x 3]>
#> │ ├─comm<chr>: "HEAT"
#> │ └─unit<chr>: "PJ"
#> ├─units<table [1 x 4]>
#> │ ├─capacity<chr>: "GW"
#> │ ├─activity<chr>: "PJ"
#> │ └─currency<chr>: "MUSD"
#> ├─cap2act<num>: 31.536
#> └─ceff<table [2 x 16]>
#>   ├─comm<chr>: "GAS", "HEAT"
#>   ├─cinp2use<num>: 1
#>   └─cact2cout<num>: 0.9
```

A third format, `"summary"`, gives one line per slot. Two arguments
extend any of them: `show_defaults = TRUE` adds the default values of
the unused columns, and `full = TRUE` shows every slot and column of the
class, which answers what else could be declared.

``` r

print(BOILER, format = "tree", show_defaults = TRUE)
#> <technology> BOILER
#> ├─desc<chr>: "Gas boiler"
#> ├─input<table [1 x 4]>
#> │ ├─comm<chr>: "GAS"
#> │ ├─unit<chr>: "PJ"
#> │ └─combustion<num>: default 0
#> ├─output<table [1 x 3]>
#> │ ├─comm<chr>: "HEAT"
#> │ └─unit<chr>: "PJ"
#> ├─units<table [1 x 4]>
#> │ ├─capacity<chr>: "GW"
#> │ ├─activity<chr>: "PJ"
#> │ └─currency<chr>: "MUSD"
#> ├─cap2act<num>: 31.536 (default 1)
#> └─ceff<table [2 x 16]>
#>   ├─comm<chr>: "GAS", "HEAT"
#>   ├─cinp2use<num>: 1
#>   ├─use2cact<num>: default 1
#>   ├─cact2cout<num>: 0.9
#>   ├─cinp2ginp<num>: default 1
#>   ├─grp.share.lo<num>: default 0
#>   ├─grp.share.up<num>: default 1
#>   ├─afc.lo<num>: default 0
#>   └─afc.up<num>: default Inf
```

The option `print_format` sets the format for the session, for the
objects typed at the prompt as well:

``` r

set_option("print_format", "tree")   # "table" by default
```

## Units

Every commodity and process should declare enough unit information to
make its arithmetic auditable. The focused [Units, conversions, and
currencies](https://energyRt.org/articles/units.md) article covers
declarations, inspection, compatible and property-assisted conversions,
currency-years, and model-level normalization.

## Policies and custom constraints

Taxes, subsidies, and custom costs change the objective without changing
the physical process. Use
[`newTax()`](https://energyRt.org/reference/newTax.md),
[`newSubsidy()`](https://energyRt.org/reference/newSubsidy.md), and
[`newCosts()`](https://energyRt.org/reference/newCosts.md) for those
reusable policy bricks; their process, class, vintage, and cluster
selectors let one declaration target a family of realized processes.

Use [`newConstraint()`](https://energyRt.org/reference/newConstraint.md)
when the policy is a linear relationship among model variables: an
emissions budget, a renewable share, or a joint capacity limit. Keep
physical limits on the owning process when possible; custom constraints
are best reserved for rules that genuinely span several objects.

Beyond the physics baked into each process, you can add your own
**linear constraints** on the model variables.
[`newConstraint()`](https://energyRt.org/reference/newConstraint.md) is
the low-level form: you name the raw model variable, its dimension
(`for.each`), the relation (`eq`) and a right-hand side (`rhs`). A
classic use is an economy-wide **emission cap**:

``` r

CO2CAP <- newConstraint(
  name = "CO2CAP", desc = "Economy-wide CO2 cap", eq = "<=",
  for.each  = data.frame(year = c(2030, 2040, 2050), comm = "CO2"),
  emissions = list(variable = "vEmsFuelTot"),         # LHS term
  rhs       = data.frame(year = c(2030, 2050), rhs = c(5000, 2000)),
  defVal    = Inf)
CO2CAP@rhs        # the emission-cap path (interpolated over the horizon)
#>   year  rhs
#> 1 2030 5000
#> 2 2050 2000
```

Each left-hand term names the variable it constrains, and `for.sum` says
which members to sum over — so capping the new capacity of one
technology reads:

``` r

# limit total new coal capacity across the horizon
COALLIM <- newConstraint(
  name = "COALLIM", desc = "Cap on new coal capacity", eq = "<=",
  cap = list(variable = "vTechNewCap", for.sum = list(tech = "PLANT")),
  rhs = 50)
COALLIM@lhs[[1]]@for.sum$tech
#> [1] "PLANT"
```

A term can also be *targeted* rather than enumerated. `process_` is a
regular expression over process names, `vintage` and `cluster` select
variants of a vintaged or clustered process, and `classes` restricts to
a process class — the same filters
[`newTax()`](https://energyRt.org/reference/newTax.md) and
[`newSubsidy()`](https://energyRt.org/reference/newSubsidy.md) take. A
name in `for.sum` that matches nothing is an error, never a silent zero,
and a declared (base) name expands to all of its realized variants:

``` r

# every vintage of ECOA built in 2030, by regex and by vintage
newConstraint(
  name = "ECOA30", eq = "<=",
  cap = list(variable = "vTechCap", process_ = "^ECOA", vintage = "2030"),
  for.each = data.frame(year = 2030), rhs = 100)
```

Processes and commodities can also be selected by group. `proframe` and
`commframe` name members of the process and commodity scales, which are
built from the model
([`getProcessScale()`](https://energyRt.org/reference/process_scale.md),
[`getCommodityScale()`](https://energyRt.org/reference/process_scale.md)).
Several names of one frame mean any of them; several frames have to
match together:

``` r

# all coal- and gas-fired power plants, whatever they are called
newConstraint(
  name = "FOSCAP", eq = "<=",
  cap = list(variable = "vTechCap",
             proframe = list(flow = "ElectricityPlants",
                             carrier = c("FossilCoal", "FossilGas"))),
  for.each = data.frame(year = 2030), rhs = 100)
```

`interpolate_model(group_sets = TRUE)` writes the same groups to the
solver’s model as the sets `progroup` and `commgroup` and the maps
`mProGroup` and `mCommGroup`, for equations written in the solver’s own
language. A group is named by its frame and member,
`flow_ElectricityPlants`.

## Structures

The bricks above are collected into three nested containers.

### Repository

A **repository** is an unordered bag of commodities and processes — the
reusable “parts library” you draw a model from. Pass objects straight to
[`newRepository()`](https://energyRt.org/reference/newRepository.md), or
[`add()`](https://energyRt.org/reference/add.md) them later.

``` r

repo <- newRepository("demo", COA, GAS, ELC, HEAT, CO2,
                      SUP_COA, DEM_ELC, IMP_GAS, BOILER)
repo <- add(repo, PLANT)          # add more parts later
names(repo)
#>  [1] "COA"     "GAS"     "ELC"     "HEAT"    "CO2"     "SUP_COA" "DEM_ELC"
#>  [8] "IMP_GAS" "BOILER"  "PLANT"
```

Members are reachable by name (`repo$BOILER`, `repo[["COA"]]`), and
[`length()`](https://rdrr.io/r/base/length.html) /
[`print()`](https://energyRt.org/reference/print.md) summarise the bag.

### Model

A **model** binds a repository to the dimensions it is solved over: a
`region` set, a `calendar` (the sub-annual structure — see the
[model-dimensions article](https://energyRt.org/articles/resolution.md))
and a `horizon` (the milestone years). See the *autoplot* article for
plots of the calendar and horizon bricks.

``` r

mod <- newModel(
  name     = "demo",
  data     = repo,
  region   = "R1",
  calendar = en_calendars$s4_hp3,
  horizon  = newHorizon(period = 2020:2050, intervals = c(1, 10, 10, 10)))
mod
#> Name:  demo
```

### Scenario

A **scenario** is a model prepared for a specific solver run —
parameters interpolated onto the horizon, settings attached, and (after
solving) results stored.
[`interpolate_model()`](https://energyRt.org/reference/interpolate_model.md)
builds one without touching a solver; the actual optimisation is
[`solve_scenario()`](https://energyRt.org/reference/solve_model.md),
covered in the *solver backends* article.

``` r

scen <- interpolate_model(mod, name = "REF")   # no solver needed
# scen <- solve_scenario(scen, solver = "GLPK") # the optimisation step
```

### Levelized cost

Once a technology sits in a container you can price its output with
[`levcost()`](https://energyRt.org/reference/levcost.md). Given a
**repository** or **model** and a technology name, it builds and solves
a tiny unit-demand model around that technology, drawing the related
commodities and supplies – and, from a model, the region / calendar /
discount – from the container. On a **solved scenario** it instead
reports the *realized* (ex-post) cost read from the solution.

``` r

levcost(mod,  name = "PLANT")                        # a-priori LCOE from the model
levcost(mod,  name = "PLANT", autocomplete = TRUE)   # if an input lacks a supply
levcost(scen, name = "PLANT")                        # ex-post cost (solved scenario)
report(scen,  name = "PLANT", format = "html")       # datasheet with cost embedded
```

By default [`levcost()`](https://energyRt.org/reference/levcost.md)
prices on an **annual** timeframe (a weather profile collapses to its
annual capacity factor, sizing capacity to serve demand at that factor);
pass `timeframe = "native"` to keep the model’s sub-annual calendar and
normalise by total generation. An input is priced at its cheapest supply
or import; one the model makes itself counts as free, with a message;
and with no source at all the result is `NULL`, unless
`autocomplete = TRUE`. `price =` sets any of them. See *TOPIA I*
(a-priori screening across technologies) and *TOPIA II* (ex-post cost
with `autoplot`) for worked numbers.

## See also

- **Model dimensions** — calendars, horizons, regions, and geoscales.
- **Units, conversions, and currencies** — declarations, conversion,
  physical properties, and model-level normalization.
- **Results and reporting** — plots, result queries, comparisons, and
  reports.
- **Solving models** — turning a scenario into a solved model.
- [`?draw`](https://energyRt.org/reference/draw.md),
  [`?newCommodity`](https://energyRt.org/reference/newCommodity.md),
  [`?newTechnology`](https://energyRt.org/reference/technology.md),
  [`?newConstraint`](https://energyRt.org/reference/newConstraint.md),
  [`?newRepository`](https://energyRt.org/reference/newRepository.md),
  [`?newModel`](https://energyRt.org/reference/newModel.md),
  [`?levcost`](https://energyRt.org/reference/levcost.md),
  [`?convert`](https://energyRt.org/reference/convert.md),
  [`?getUnits`](https://energyRt.org/reference/getUnits.md).
