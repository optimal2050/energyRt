# Storage

**Key functions**

- Declare and inspect:
  [`newStorage()`](https://energyRt.org/reference/storage.md),
  [`storage_duration()`](https://energyRt.org/reference/storage_duration.md),
  [`draw()`](https://energyRt.org/reference/draw.md).
- Put storage in context:
  [`newCommodity()`](https://energyRt.org/reference/newCommodity.md),
  [`newModel()`](https://energyRt.org/reference/newModel.md),
  [`interpolate_model()`](https://energyRt.org/reference/interpolate_model.md).
- Solve and analyse:
  [`solve_model()`](https://energyRt.org/reference/solve_model.md),
  [`getData()`](https://energyRt.org/reference/getData.md),
  [`autoplot()`](https://ggplot2.tidyverse.org/reference/autoplot.html).

The examples keep their scenarios and runs in a throwaway project.

``` r

storage_project <- file.path(tempdir(), "storage")
delete_project(storage_project)
create_project(storage_project)
#> energyRt project created: C:/Users/admin/AppData/Local/Temp/RtmpMfoR0i/storage
#> energyRt project: storage (0 registered scenarios, ondisk = auto)
```

## What a storage is

Every other process in energyRt turns a flow into another flow *now*. A
`storage` is the only one that moves energy **between timeslices**: it
holds a level, and the level carries across the calendar.

That gives it three separate physical things, which for a long time
energyRt squeezed into one:

|                | what it is            | unit       | slot       |
|----------------|-----------------------|------------|------------|
| **charger**    | how fast it can fill  | power      | `@input`   |
| **reservoir**  | how much it can hold  | **energy** | `@storage` |
| **discharger** | how fast it can empty | power      | `@output`  |

A battery is an inverter plus a stack of cells. A pumped-hydro plant is
a pump, a reservoir and a turbine. An electric car is a charge point, a
battery and a motor. In each case the three are sized — and priced —
separately, and the interesting modelling questions are about the
*ratios* between them.

Declare the commodity first, with its unit, then the process:

``` r

ELC <- newCommodity(
  name      = "ELC",
  desc      = "Electricity",
  unit      = "MWh",
  timeframe = "HOUR"
)

STG_BTR <- newStorage(
  name      = "STG_BTR",
  desc      = "Lithium-ion battery (6-hour)",
  commodity = "ELC",
  output    = list(comm = "ELC", unit = "MWh"),
  storage   = list(comm = "ELC", unit = "MWh"),
  invcost   = list(
    out.invcost = 12144,                  # EUR/MW  -- the inverter
    stg.invcost = 8081                    # EUR/MWh -- the cells
  ),
  duration  = 6,                          # a 6-hour battery
  vintage   = data.frame(olife = 15L)
)
draw(STG_BTR)
```

![Flow diagram of a six-hour lithium-ion battery with electricity
entering the charger, passing through the reservoir, and leaving through
the discharger.](storage_files/figure-html/battery-diagram-1.png)

`commodity = "ELC"` is shorthand: it fills all three roles at once.
There is no `@commodity` slot — the argument is folded into `@input`,
`@storage` and `@output` when the object is built, so a storage never
carries two answers to “what does it consume”. Naming a role explicitly,
as `@output` and `@storage` are named above, overrides the shorthand for
that role only.

`unit` is descriptive: it is the unit of the **commodity** on that side,
carried for reporting and
[`convert()`](https://energyRt.org/reference/convert.md), and never
reaches the solver. Capacity units are not declared — they follow from
`cap2act`, which is why the storing side has none.

## The three commodities need not be the same

This is the part that changes what you can model. `@storage$comm` is
what the store *holds*; `@input$comm` and `@output$comm` are what it
*exchanges*. When all three coincide you have a battery. When they do
not:

``` r

H2 <- newCommodity(
  name      = "H2",
  desc      = "Hydrogen",
  unit      = "MWh",
  timeframe = "HOUR"
)

STG_H2 <- newStorage(
  name      = "STG_H2",
  desc      = "Salt-cavern hydrogen store with electrolyser and fuel cell",
  commodity = "H2",                       # what it HOLDS
  input     = list(comm = "ELC", unit = "MWh"),   # electrolyser
  output    = list(comm = "ELC", unit = "MWh"),   # fuel cell
  storage   = list(comm = "H2",  unit = "MWh"),   # the cavern
  invcost   = list(
    inp.invcost = 226174,                 # the electrolyser
    stg.invcost = 112                     # the cavern
  ),
  seff      = data.frame(
    inp.eff  = 0.70,
    out.eff  = 0.50
  ),
  vintage   = data.frame(olife = 25L)
)
draw(STG_H2)
```

![Flow diagram of a hydrogen storage system with electricity entering an
electrolyser, hydrogen held in a salt cavern, and electricity leaving a
fuel cell.](storage_files/figure-html/hydrogen-storage-diagram-1.png)

`@seff$inp.eff` and `$out.eff` are **cross-commodity conversion
factors** here — input→stored and stored→output — the same role
`cinp2use` plays for a technology. When the three commodities coincide
they are the round-trip efficiencies they have always been, and nothing
changes.

Before this, the same system needed an electrolyser, a store, a fuel
cell, and an artificial `H2` commodity whose only job was to join them.
On a two-day test model the fused object reproduces the decomposition’s
objective **exactly** (193.142857 on GLPK, Julia/HiGHS, Pyomo and GAMS
alike) in 149 variables and 151 constraints instead of 251 and 257.

The saving is structural rather than clever: the artificial commodity’s
balance rows disappear along with the two technologies.

An electric car is the case where this really bites. `ELC` is shared
with the grid, so a composed model needs an artificial on-board
commodity to stop the motor drawing from the mains while driving.
Disjoint availability profiles do not save you — the profile sits on the
*technology*, not on the commodity.

## The whole object at a glance

Everything a `storage` can carry, and where the rest of this article
covers it.

| slot | what it holds | section |
|----|----|----|
| `@name`, `@desc` | identity | above |
| `@input`, `@output`, `@storage` | the three parts: commodity, unit, capacity, cost | above, and *Sizing the parts* |
| `@duration`, `@inp2out` | ratios tying the parts together | *Sizing the parts* |
| `@cycle` | the timeframe within which the cycle closes | *`@cycle`* |
| `@startLevel` | endowment at the start of a cycle | *`@startLevel`* |
| `@seff` | storing / charging / discharging efficiency | *The three commodities*, *Losses* |
| `@af` | availability of the level and of the two flows | *Availability* |
| `@capacity` | whole-object stock, bounds and retirement | *Capacity, stock and retirement* |
| `@invcost`, `@fixom`, `@varom` | economics | *Costs* |
| `@aux`, `@aeff` | auxiliary commodities | *Auxiliary commodities* |
| `@weather` | weather-driven availability | *Weather* |
| `@region` | where it may be built | *Regions and variants* |
| `@cluster`, `@vintage` | variants of one object | *Regions and variants* |
| `@optimizeRetirement` | let the model retire early | *Capacity, stock and retirement* |
| `@misc` | anything else, untouched | — |

## `@cycle`: where the cycle closes

The single most consequential setting on a storage, and the easiest to
get wrong. `cycle` names the timeframe within which the level closes on
itself.

- `cycle = "ANNUAL"` (the default) — one cycle over the whole **year**.
  Energy put in during April can come out in October.
- `cycle = "timeframe"` — one cycle **per parent timeframe**. On a
  day/hour calendar every day is an independent loop and nothing crosses
  midnight.
- any timeframe above the storage’s own, by name — on months above days
  above hours, `cycle = "MONTH"` closes every month and `cycle = "YDAY"`
  every day.

Cheap generation is unavailable on the second of two consecutive days,
and all demand falls there, so the store is the only cheap way to serve
it — and only if energy may cross the midnight between the two days.

The two days are a *sample* of the hourly year: each timeslice is one
real hour, and the sample records the calendar it was drawn from. That
record is how the model knows the two days are adjacent. Days that are
not — the twelve of the bundled `d365_h24_1dpm`, a month apart — are
never chained: a level is not carried across the gap between them,
whatever `@cycle` says, unless
`interpolate_model(bridge_storage_gaps = TRUE)` asks for it.

``` r

# Two consecutive days of the hourly year, 24 hours each
hourly <- en_calendars$d365_h24
cal2 <- sample_calendar(
  hourly,
  grep("^d(015|016)_", hourly@timeframes$HOUR, value = TRUE),
  name = "two_days"
)
jan <- grep("^d015_", cal2@timeframes$HOUR, value = TRUE)   # the first day
feb <- grep("^d016_", cal2@timeframes$HOUR, value = TRUE)   # the second day

# A bundled calendar for the sections below: one day per month, 24 hours
# each. Its timeslices are DATED (`d015_h00`), which the reporting tools need.
cal <- en_calendars$d365_h24_1dpm
slices <- cal@timeframes$HOUR

COA <- newCommodity(
  name      = "COA",
  desc      = "Steam coal",
  unit      = "MWh",
  timeframe = "ANNUAL"
)

SUP_COA <- newSupply(
  name      = "SUP_COA",
  desc      = "Coal supply",
  commodity = "COA",
  supply    = data.frame(cost = 1)
)

ECOA <- newTechnology(
  name    = "ECOA",
  desc    = "Cheap coal plant, unavailable on the second day",
  input   = list(comm = "COA", unit = "MWh"),
  output  = list(comm = "ELC", unit = "MWh"),
  invcost = data.frame(invcost = 10),
  af      = data.frame(timeslice = feb, af.up = 0),   # off on the second day
  vintage = data.frame(olife = 30L),
  cap2act = 1
)

EPEAK <- newTechnology(
  name    = "EPEAK",
  desc    = "Expensive peaking plant, always available",
  input   = list(comm = "COA", unit = "MWh"),
  output  = list(comm = "ELC", unit = "MWh"),
  invcost = data.frame(invcost = 5000),
  vintage = data.frame(olife = 30L),
  cap2act = 1
)

STG_YEAR <- newStorage(
  name      = "STG_YEAR",
  desc      = "Electricity store, one cycle over the whole year",
  commodity = "ELC",
  invcost   = list(out.invcost = 1),
  duration  = 1,                              # the reservoir: one hour of discharge
  vintage   = data.frame(olife = 30L),
  cycle     = "ANNUAL"
)

STG_DAY <- newStorage(
  name      = "STG_DAY",
  desc      = "The same store, but cycling once per day",
  commodity = "ELC",
  invcost   = list(out.invcost = 1),
  duration  = 1,                              # the reservoir: one hour of discharge
  vintage   = data.frame(olife = 30L),
  cycle     = "timeframe"
)

DEM_ELC <- newDemand(
  name      = "DEM_ELC",
  desc      = "Electricity demand, second day only",
  commodity = "ELC",
  demand    = data.frame(timeslice = feb, demand = 10)
)
```

The two stores are identical apart from `@cycle`, so each gets its own
repository and model:

``` r

repo_year <- newRepository(
  name = "repo_year",
  COA, ELC, SUP_COA, ECOA, EPEAK, STG_YEAR, DEM_ELC
)

repo_day <- newRepository(
  name = "repo_day",
  COA, ELC, SUP_COA, ECOA, EPEAK, STG_DAY, DEM_ELC
)

mod_year <- newModel(
  name     = "fy_year",
  desc     = "Storage cycling over the year",
  region   = "R1",
  horizon  = newHorizon(2020),
  discount = 0,
  calendar = cal2,
  repo     = repo_year
)

mod_day <- newModel(
  name     = "fy_day",
  desc     = "Storage cycling every day",
  region   = "R1",
  horizon  = newHorizon(2020),
  discount = 0,
  calendar = cal2,
  repo     = repo_day
)

scen_year <- solve_model(mod_year, name = "fy_year")
#> 
#> == interpolate_model: fy_year ========================================
#> project:   storage
#> model:     fy_year (in memory)
#> storage:   in memory, auto-switch to disk at 36.2 GB
#> sparse:    TRUE
#> prune:     TRUE
#> fold:      none
#> validate:  TRUE
#> ----------------------------------------------------------------------
#> (2/28) checking declarations                            (3/28) expanding vintage/cluster variants                                         (4/28) deriving storage part stock from fixed ratios                                                    (5/28) materializing commodity clusters                                       (6/28) materializing weather clusters                                     (7/28) materializing weather transforms                                       (8/28) collecting sets: object names                                    (9/28) collecting sets: process classes                                       (10/28) collecting sets: timeframes                                   (11/28) collecting sets: process inputs/outputs                                               (12/28) collecting sets: membership comm sets                                             (13/28) collecting sets: process regions                                        (14/28) building maps: membership + closure                                           (15/28) collecting sets: invest/stock windows                                             (16/28) settings parameters (discount, period length, timeslice share)                                                                      (17/28) building maps: calendar + lifespan                                          (18/28) ob2mi: interpolating 7 model objects                                            (19/28) interpolating parameters over milestone years                                                     (20/28) calendar-filter: restricting parameters to declared timeslices                                                                      (21/28) computing equivalent annual costs (EAC)                                               (22/28) building maps: value                            (23/28) building maps: filter                             (24/28) building maps: constraint                                 (25/28) prune: dropping flagged default-valued rows                                                   (26/28) building maps: cost aggregation                                       (27/28) validating parameters                             (28/28) computing model-size summary                                    ----------------------------------------------------------------------
#> dimensions: 1 regions, 2 commodities, 5 processes, 1 years, 51 timeslices
#> size: scenario 'fy_year'
#>   dimensions : 226 parameters, 380 maps, 17 sets
#>   param rows : 320
#>   estimate   : ~801 variables, ~887 constraints (from gating maps)
#> ----------------------------------------------------------------------
#> Scenario 'fy_year' interpolated  (in memory, 5.5 Mb, 3.4s)
#> 
#> == write_model: fy_year ==============================================
#> project:   storage
#> scenario:  scenarios/fy_year-two_days
#> run:       runs/glpk
#> backend:   GLPK  preset glpk
#> record:    run.yml
#> logs:      output/log.csv, solver.log
#> ----------------------------------------------------------------------
#> writing GLPK files
#> Model files written to runs/glpk  (8 files, 329.6 Kb, 0.5s)
#> solving with GLPK
#> reading the solution
#> Duals: 25 constraint(s) in 740 row(s), reduced costs of 2 variable(s).
#> Optimal, objective 73,008
scen_day <- solve_model(mod_day, name = "fy_day")
#> 
#> == interpolate_model: fy_day =========================================
#> project:   storage
#> model:     fy_day (in memory)
#> storage:   in memory, auto-switch to disk at 36.2 GB
#> sparse:    TRUE
#> prune:     TRUE
#> fold:      none
#> validate:  TRUE
#> ----------------------------------------------------------------------
#> (2/28) checking declarations                            (3/28) expanding vintage/cluster variants                                         (4/28) deriving storage part stock from fixed ratios                                                    (5/28) materializing commodity clusters                                       (6/28) materializing weather clusters                                     (7/28) materializing weather transforms                                       (8/28) collecting sets: object names                                    (9/28) collecting sets: process classes                                       (10/28) collecting sets: timeframes                                   (11/28) collecting sets: process inputs/outputs                                               (12/28) collecting sets: membership comm sets                                             (13/28) collecting sets: process regions                                        (14/28) building maps: membership + closure                                           (15/28) collecting sets: invest/stock windows                                             (16/28) settings parameters (discount, period length, timeslice share)                                                                      (17/28) building maps: calendar + lifespan                                          (18/28) ob2mi: interpolating 7 model objects                                            (19/28) interpolating parameters over milestone years                                                     (20/28) calendar-filter: restricting parameters to declared timeslices                                                                      (21/28) computing equivalent annual costs (EAC)                                               (22/28) building maps: value                            (23/28) building maps: filter                             (24/28) building maps: constraint                                 (25/28) prune: dropping flagged default-valued rows                                                   (26/28) building maps: cost aggregation                                       (27/28) validating parameters                             (28/28) computing model-size summary                                    ----------------------------------------------------------------------
#> dimensions: 1 regions, 2 commodities, 5 processes, 1 years, 51 timeslices
#> size: scenario 'fy_day'
#>   dimensions : 226 parameters, 380 maps, 17 sets
#>   param rows : 320
#>   estimate   : ~801 variables, ~887 constraints (from gating maps)
#> ----------------------------------------------------------------------
#> Scenario 'fy_day' interpolated  (in memory, 5.5 Mb, 3.2s)
#> 
#> == write_model: fy_day ===============================================
#> project:   storage
#> scenario:  scenarios/fy_day-two_days
#> run:       runs/glpk
#> backend:   GLPK  preset glpk
#> record:    run.yml
#> logs:      output/log.csv, solver.log
#> ----------------------------------------------------------------------
#> writing GLPK files
#> Model files written to runs/glpk  (8 files, 329.2 Kb, 0.4s)
#> solving with GLPK
#> reading the solution
#> Duals: 24 constraint(s) in 451 row(s), reduced costs of 3 variable(s).
#> Optimal, objective 14,643,800

getData(scen_year, "vObjective", merge = TRUE)$value
#> [1] 73008
getData(scen_day, "vObjective", merge = TRUE)$value
#> [1] 14643800
```

With the cycle closed inside each day the store cannot help at all and
the model falls back on the expensive plant. The flag is not a detail.

The cycle setting (then the logical `@fullYear`) was **inert** before
energyRt v0.80 — every storage cycled within its parent timeframe
whatever the flag said, which made multi-day and seasonal storage
silently unrepresentable.

## `@startLevel`: an endowment, once per cycle

`@startLevel` says how much is in the store at the *start of a cycle*.
It has no `timeslice` column on purpose: the slice is derived from where
the cycle closes, not chosen. It is an **annual** quantity, so a store
cycling daily receives its share, not the whole thing 365 times over.

``` r

STG_HYD <- newStorage(
  name       = "STG_HYD",
  desc       = "Reservoir hydro with an inherited initial filling",
  commodity  = "ELC",
  capacity   = data.frame(stg.stock = 1000),  # the reservoir, MWh
  startLevel = data.frame(
    region     = "R1",
    year       = 2020L,
    startLevel = 500
  ),
  vintage    = data.frame(olife = 60L)
)
STG_HYD@startLevel
#>   vintage cluster region year startLevel
#> 1    <NA>    <NA>     R1 2020        500
```

## Sizing the parts

`@duration`, `@inp2out` and `@inp2stg` are the ratios that tie the three
parts together — the three edges of one triangle, so any two determine
the third (`inp2stg = inp2out / duration`). All are **bounds**, on
`(storage, region, year)`:

    duration = reservoir / discharger   [hours]
    inp2out  = charger   / discharger   [dimensionless]
    inp2stg  = charger   / reservoir    [1/hours]  (charging C-rate)

`duration = 6` fixes the ratio — a 6-hour battery. A range lets the
model choose:

``` r

STG_FLEX <- newStorage(
  name      = "STG_FLEX",
  desc      = "Battery whose energy-to-power ratio the model chooses",
  commodity = "ELC",
  output    = list(comm = "ELC", unit = "MWh"),
  storage   = list(comm = "ELC", unit = "MWh"),
  invcost   = list(out.invcost = 12, stg.invcost = 8),
  duration  = data.frame(
    duration.lo = 2,
    duration.up = 8
  ),
  vintage   = data.frame(olife = 15L)
)
STG_FLEX@duration
#>   vintage cluster region year duration duration.lo duration.up duration.fx
#> 1    <NA>    <NA>   <NA>   NA       NA           2           8          NA
```

A one-sided range opens the other side: `duration.up = 8` means “up to 8
hours” with no lower bound. A link that is not declared does not exist:
the parts it would tie are sized independently.

An optimised ratio only means something when the reservoir is *priced* —
with energy free the model simply takes the longest duration allowed.
Given a cost on both sides, and both sides binding, it lands strictly
inside the range.

`@inp2out` works the same way for the charger. Leave it out and the
charger and discharger are sized each for its own flow; fix it at 1 for
one bidirectional inverter, or give it a range and asymmetric hardware —
a fast charger with a slow fuel cell, or a pump smaller than its turbine
— becomes a decision rather than an assumption.

`@inp2stg` rates the charger against the **reservoir** instead — the
standard battery spec (a 0.5C charger fills in two hours:
`inp2stg.up = 0.5`). It is the link to use where there is no discharger:
a tank filled by its own charger and emptied by a separate technology.
Like the other two it binds only where a finite bound is declared.
Declaring all three ratios over-determines the triangle —
[`newStorage()`](https://energyRt.org/reference/storage.md) refuses a
contradictory fixed triple and warns when all three carry ranges.

### Structure follows data

The **reservoir** is the storage’s anchor: `vStorageStgCap` exists for
every storage, and it must be determined — by a stock, a capacity bound
or a price of its own (`stg.*`; `stg.invcost = 0` for a deliberately
free reservoir), or by a link to a sized part (`duration` to a
discharger, `inp2stg` to a charger). A storage whose reservoir nothing
determines would be a free, unbounded energy store, and interpolation
stops on it.

The **charger** and **discharger** exist only with data. A part carrying
only a commodity name gets no capacity variable: naming a commodity is
metadata, not data; a stock, a bound or a price (`inp.*`, `out.*`)
materialises `vStorageInpCap` / `vStorageOutCap`. Without them the
charge and discharge are limited by the level alone, so a storage can be
a reservoir between separate technologies — a pump and a turbine, an
electrolyser and a fuel cell.

Interpolation also stops on a declaration that has nothing to act on: an
availability (`inp.af`, `out.af`) on a part that does not exist, or a
link declared on one.

| variable         | side       | unit       |
|------------------|------------|------------|
| `vStorageInpCap` | charger    | power      |
| `vStorageStgCap` | reservoir  | **energy** |
| `vStorageOutCap` | discharger | power      |

`vStorageCap` no longer exists. It meant *power*, and `vStorageStgCap`
means *energy* — one syllable apart. Rather than leave a name whose
meaning had to be guessed, it was renamed `vStorageOutCap`, so the old
name resolves to nothing instead of returning the wrong quantity. Use
`getData(scen, "vStorageOutCap")`.

### Rates and energy: `cap2act`

A charger is a **rate** — 7 kW is 7 kW whether you model the year in
hours or in four-hour blocks. A reservoir is an **amount** — 60 kWh is
60 kWh either way. energyRt keeps flows as quantities *within* a
timeslice, so the rate has to be converted at the bound:

    vStorageInp[.,s] <= inp.af.up * cap2act * vStorageInpCap * pTimesliceShare[s]

`cap2act` is capacity → annual flow, exactly as on a `technology`. It
defaults to **8760**, the hours in a year, which makes a capacity read
as *commodity per hour* on any calendar:

| calendar   | share per slice | `8760 × share` |
|------------|----------------:|---------------:|
| 8760 × 1 h |          1/8760 |              1 |
| 2190 × 4 h |          4/8760 |              4 |
| 365 × 1 d  |           1/365 |             24 |
| 1 × annual |               1 |           8760 |

Write `cap.fx = 7` and you get 7 per hour in every row of that table. If
your commodity is TWh against GW capacity rather than GWh, use `8.76`.

### A calendar is a YEAR, so say which part of it you mean

`cap2act` only reads as “per hour” if a timeslice really is an hour, and
that is a property of the **calendar**, not of the storage. Declare 24
timeslices as a whole year and each is 365 hours long, so `cap.fx = 7`
quietly means 0.019 per hour. A timeframe named `HOUR` is refused for
such a table: `HOUR` is one hour of the year in every calendar.

The fix is not to adjust `cap2act` — that just renames the confusion. It
is to say the calendar covers one day *out of* the year:

``` r

YF  <- 1 / 365
cal <- newCalendar(
  timetable     = make_timetable(
    struct        = list(ANNUAL = "ANNUAL", HOUR = hrs),
    year_fraction = YF
  ),
  year_fraction = YF,
  name          = "one_day"
)
```

Each slice then has `share = 1/8760` — a real hour — and the timeslice
`weight` comes out as 365, so costs annualise as “this day, repeated all
year”. The bundled samples of the hourly year (`d365_h24_1dps`,
`d365_h24_1dpm`) work the same way, and also record the calendar they
were drawn from, so that a level is not carried between sampled days
that are months apart.

The bundled averaged calendars (`s4_h24`, `m12_h24`) are written the
same way, an hour of 1/8760 with the days it stands for in `weight`, and
record no source; see [Representative days: sampled or
averaged](https://energyRt.org/articles/resolution.html#representative-days-sampled-or-averaged).

Before this, the bound carried no share factor, so a capacity meant
“commodity per **timeslice**”. The same `cap.fx = 7` allowed 7 per hour
on a 24 × 1-hour calendar and 1.75 per hour on a 6 × 4-hour one — refine
the resolution and every store silently became weaker. `vStorageStgCap`
is deliberately **not** scaled: energy is energy.

This is also what makes `duration` honest. With the discharger a
per-hour rate and the reservoir an amount,
`duration = vStorageStgCap / vStorageOutCap` is an hour count — so
`duration = 6` on a 10 MW discharger gives exactly 60 MWh.

#### What aggregation still costs you

Making the rating resolution-independent does **not** make a coarse
calendar adequate. Discharge in a slice is bounded by three things:

    (1) out <= out.af.up · cap2act · outCap · share[s]
    (2) out / out.eff <= level[s]
    (3) level[s] <= stg.af.up · stgCap

For a 6 h / 10 MW battery (60 MWh), only (1) changes with resolution:

| calendar  | flow bound (1) | energy bound (2)+(3) | binds      |
|-----------|---------------:|---------------------:|------------|
| hourly    |         10 MWh |               60 MWh | flow       |
| daily     |        240 MWh |               60 MWh | **energy** |
| day/night |     43,800 MWh |               60 MWh | **energy** |

So on coarse slices the power rating goes slack and the store is
governed by its energy capacity alone. Hence:

> The power rating binds only when the timeslice is **shorter than the
> storage’s discharge duration**.

Worse, the *cycle count* collapses. `N` timeslices allow at most `⌊N/2⌋`
cycles, so on a day/night calendar a 6-hour battery can perform exactly
**one** cycle a year — 60 MWh moved, against roughly 21,900 MWh for a
store that really cycles daily. On a single annual timeslice there is no
dynamic at all: the cyclic balance pairs the slice with itself and
collapses to `inp.eff·inp = out/out.eff`.

A store whose cycle is shorter than one timeslice is therefore
**understated, not approximated**. Representing ~365 daily cycles needs
on the order of 730 timeslices — sub-6-hourly resolution. That is a
property of temporal aggregation, not something the units fix can
recover.

## Losses: `@seff`

`@seff` carries all three efficiencies, and they are applied at
different places in the level equation:

| column    | applies to  | meaning                                           |
|-----------|-------------|---------------------------------------------------|
| `inp.eff` | charging    | fraction of the input that reaches the level      |
| `out.eff` | discharging | level drawn per unit delivered is `1/out.eff`     |
| `stg.eff` | holding     | retention per hour, compounded as `stg.eff^share` |

`stg.eff` is the one to watch: it is a **rate**, raised to the timeslice
share, so `0.999` is a per-hour retention and not a per-timeslice one.
That is what keeps a self-discharge assumption stable when the calendar
is refined.

``` r

STG_BTR_LOSS <- newStorage(
  name      = "STG_BTR_LOSS",
  desc      = "Battery with round-trip and self-discharge losses",
  commodity = "ELC",
  duration  = 6,
  seff      = data.frame(
    inp.eff = 0.95,
    out.eff = 0.95,
    stg.eff = 0.999
  ),
  vintage   = data.frame(olife = 15L)
)
STG_BTR_LOSS@seff
#>   vintage cluster region year timeslice stg.eff inp.eff out.eff
#> 1    <NA>    <NA>   <NA>   NA      <NA>   0.999    0.95    0.95
```

Efficiencies may vary by `region`, `year` and `timeslice`, so a store
that ages or a cavern that leaks more in summer is a matter of extra
rows.

## Availability: `@af`

`@af` bounds the level and the two flows as fractions of their
capacities. Three families share the slot:

| columns | bounds |
|----|----|
| `stg.af.lo` / `stg.af.up` / `stg.af.fx` | the **level**, against `vStorageStgCap` |
| `inp.af.lo` / `inp.af.up` / `inp.af.fx` | **charging**, against the charger |
| `out.af.lo` / `out.af.up` / `out.af.fx` | **discharging**, against the discharger |

Each accepts `region`, `year` and `timeslice`, so the bound can follow
the calendar. A reservoir kept above a minimum head, and a grid
connection that may not charge during the evening peak:

``` r

STG_RES <- newStorage(
  name      = "STG_RES",
  desc      = "Reservoir with a minimum head and a charging curfew",
  commodity = "ELC",
  storage   = list(comm = "ELC", unit = "MWh"),
  invcost   = list(stg.invcost = 40),
  af        = data.frame(
    timeslice = c(NA, "d046_h18"),
    stg.af.lo = c(0.15, NA),              # never draw below 15% full
    inp.af.up   = c(NA, 0)                  # no charging in that slice
  ),
  vintage   = data.frame(olife = 40L)
)
STG_RES@af
#>   vintage cluster region year timeslice stg.af.lo stg.af.up stg.af.fx inp.af.up
#> 1    <NA>    <NA>   <NA>   NA      <NA>      0.15        NA        NA        NA
#> 2    <NA>    <NA>   <NA>   NA  d046_h18        NA        NA        NA         0
#>   inp.af.fx inp.af.lo out.af.up out.af.fx out.af.lo
#> 1        NA        NA        NA        NA        NA
#> 2        NA        NA        NA        NA        NA
```

`NA` in a key column means “every member of it”, so the first row
applies in every timeslice and the second only in the named one. `.fx`
overrides the matching `.lo`/`.up` pair.

## Capacity, stock and retirement

`@capacity` holds every capacity the storage has, in the same shape a
`technology` uses — existing `stock`, bounds on total capacity
(`cap.*`), on new builds (`ncap.*`) and on retirement (`ret.*`) — but
**once per part**, under a prefix naming the part it belongs to:

| prefix | the part       | measured in |
|--------|----------------|-------------|
| `out.` | the discharger | power       |
| `inp.` | the charger    | power       |
| `stg.` | the reservoir  | energy      |

So `out.cap.up` bounds the discharger, `inp.cap.fx` fixes the charger,
and `stg.stock` is the reservoir you already own. A charger rated
differently from the discharger — an EV drawing 7 kW but delivering 100
kW to the motor — is `inp.cap.fx = 7` beside `out.cap.fx = 100`.

The role slots `@input` / `@output` / `@storage` carry no capacity at
all. They declare *what* each side handles — `comm`, `unit`, and
`cap2act` on the two power sides — and nothing that varies by vintage,
region or year. Writing a capacity there is an error that names the
column to use instead.

``` r

STG_FLEET <- newStorage(
  name      = "STG_FLEET",
  desc      = "Existing battery fleet with a build limit",
  commodity = "ELC",
  capacity  = data.frame(
    region  = "R1",
    year    = 2020L,
    out.stock   = 120,                        # already built
    out.ncap.up = 50                          # at most 50 more in this year
  ),
  duration  = 2,                              # two hours of storage per MW
  vintage   = data.frame(olife = 15L)
)
STG_FLEET@capacity
#>   vintage cluster region year out.stock out.cap.lo out.cap.up out.cap.fx
#> 1    <NA>    <NA>     R1 2020       120         NA         NA         NA
#>   out.ncap.lo out.ncap.up out.ncap.fx out.ret.lo out.ret.up out.ret.fx
#> 1          NA          50          NA         NA         NA         NA
#>   inp.stock inp.cap.lo inp.cap.up inp.cap.fx inp.ncap.lo inp.ncap.up
#> 1        NA         NA         NA         NA          NA          NA
#>   inp.ncap.fx inp.ret.lo inp.ret.up inp.ret.fx stg.stock stg.cap.lo stg.cap.up
#> 1          NA         NA         NA         NA        NA         NA         NA
#>   stg.cap.fx stg.ncap.lo stg.ncap.up stg.ncap.fx stg.ret.lo stg.ret.up
#> 1         NA          NA          NA          NA         NA         NA
#>   stg.ret.fx
#> 1         NA
```

`@optimizeRetirement = TRUE` lets the model retire capacity before its
operational life ends — worth it when a store is cheap to build and
expensive to keep. It only takes effect when the model or scenario also
enables it, so the flag on the object is a permission rather than an
instruction.

## Costs: `@invcost`, `@fixom`, `@varom`

Three slots, on the three things you can spend money on:

| slot | charged on | key columns |
|----|----|----|
| `@invcost` | new capacity | `<part>.invcost`, `.wacc`, `.payback`, `.eac`, `.retcost` |
| `@fixom` | installed capacity, per year | `<part>.fixom` |
| `@varom` | flows and level, per timeslice | `inp.varom`, `out.varom`, `stg.varom` |

`@invcost` and `@fixom` take the same `out.` / `inp.` / `stg.` prefixes
as `@capacity`, so each part is priced in its own units: `out.invcost`
per MW of discharger, `stg.invcost` per MWh of reservoir — which is
exactly what the battery at the top of this article does. `@varom` takes
the same prefixes, by what each part moves or holds: `inp.varom` per
unit charged, `out.varom` per unit discharged, `stg.varom` per unit
held.

The `year` column of `@invcost` is the year of building: a unit pays the
price of the year it was built in until the investment is recovered. In
`@fixom` and `@varom` it is the year of operation, and all standing
capacity pays the rate of that year. When a price by `year` is enough
and when a vintage is needed is discussed in [Vintages and
clusters](https://energyRt.org/articles/variants.html#a-price-by-year-or-a-vintage).

``` r

STG_PRICED <- newStorage(
  name      = "STG_PRICED",
  desc      = "Battery priced on capacity and on every unit moved",
  commodity = "ELC",
  duration  = 6,
  invcost   = data.frame(out.invcost = 8081), # EUR/MWh on new capacity
  fixom     = data.frame(out.fixom = 5),      # EUR/MW/yr on the whole store
  varom     = data.frame(
    inp.varom = 0.5,
    out.varom = 0.5
  ),
  vintage   = data.frame(olife = 15L)
)
STG_PRICED@varom
#>   vintage cluster region year timeslice inp.varom out.varom stg.varom
#> 1    <NA>    <NA>   <NA>   NA      <NA>       0.5       0.5        NA
```

`wacc`, `payback` and `eac` behave exactly as on a `technology`: see the
[technology](https://energyRt.org/articles/model-bricks.md) article
rather than a second copy here.

## Auxiliary commodities: `@aux` and `@aeff`

An auxiliary commodity is anything the store consumes or produces that
is not one of its three roles — lithium for the cells, water for a
reservoir, land. `@aux` declares the commodity and its unit; `@aeff`
says what it is proportional to.

The `@aeff` column names read *source*`2`*target*. A storage has
**three** capacities, so the capacity couplings carry a part prefix —
each multiplies its own part’s capacity variable:

| column | auxiliary flow driven by |
|----|----|
| `inp.cap2a*` / `inp.ncap2a*` | charging capacity (installed / newly built) |
| `stg.cap2a*` / `stg.ncap2a*` | energy capacity (installed / newly built) |
| `out.cap2a*` / `out.ncap2a*` | discharging capacity (installed / newly built) |
| `cinp2ainp` / `cinp2aout` | charging |
| `cout2ainp` / `cout2aout` | discharging |
| `stg2ainp` / `stg2aout` | the level itself |
| `ncap2stg` | new capacity, on the storing side |

The bare `cap2a*` / `ncap2a*` names are **refused**: they used to couple
only the discharger while reading as “the” capacity. A `ncap2a*`
coupling lands once, at construction; a `cap2a*` coupling recurs on the
standing capacity. A capacity coupling needs its part **materialised**
(priced or bounded) — a coefficient on a part with no capacity variable
is dropped with a warning.

``` r

MAT <- newCommodity(
  name = "MAT",
  desc = "Battery-grade lithium",
  unit = "kt"
)

STG_MAT <- newStorage(
  name      = "STG_MAT",
  desc      = "Battery that consumes lithium when it is built",
  commodity = "ELC",
  duration  = 6,
  aux       = data.frame(
    acomm = "MAT",
    unit  = "kt"
  ),
  aeff      = data.frame(
    acomm         = "MAT",
    stg.ncap2ainp = 0.25       # kt of lithium per GWh of reservoir built
  ),
  invcost   = data.frame(stg.invcost = 8),  # materialises the storing part
  vintage   = data.frame(olife = 15L)
)
STG_MAT@aeff[, c("acomm", "stg.ncap2ainp")]
#>   acomm stg.ncap2ainp
#> 1   MAT          0.25
```

## Weather

`@weather` multiplies availability by a named `weather` object, so an
inflow series or an ambient-temperature derating drives the bounds. The
coefficients mirror `@af`: `waf.*` scales the level bound, `wcinp.*`
charging and `wcout.*` discharging.

``` r

STG_HYD_W <- newStorage(
  name      = "STG_HYD_W",
  desc      = "Reservoir hydro driven by an inflow series",
  commodity = "ELC",
  weather   = data.frame(
    weather  = "WHYD",                    # a newWeather() object in the repo
    inp.waf.fx = 1                          # inflow drives charging
  ),
  capacity  = data.frame(inp.stock = 300,     # the intake, MW: the inflow scales its rating
                         stg.stock = 1000),   # the reservoir, MWh
  vintage   = data.frame(olife = 60L)
)
```

The weather object itself must be in the same repository. Availability,
not capacity, is what weather scales — a dry year does not shrink the
reservoir.

Several weather factors may act on the same bound — they multiply, on
every backend. Verified across GLPK and Julia/HiGHS on a two-factor
process, which agree on the objective to ten digits.

## Regions and variants

`@region` restricts where the storage may be built — leave it empty and
it is available everywhere in the model.

`@cluster` and `@vintage` turn one object into several. A **vintage** is
a build period with its own lifetime and costs; a **cluster** is a
parallel variant, such as a resource grade. Both are declared once and
then referenced from the `vintage` / `cluster` column that nearly every
other slot carries, which is how a 2020 battery and a 2050 battery can
differ in cost without becoming two objects.

``` r

STG_VINT <- newStorage(
  name      = "STG_VINT",
  desc      = "Battery with two build vintages",
  commodity = "ELC",
  region    = "R1",
  vintage   = data.frame(
    vintage = c("v2020", "v2050"),
    start   = c(2020L, 2050L),
    end     = c(2049L, 2100L),
    olife   = c(12L, 20L)
  ),
  storage   = list(comm = "ELC", unit = "MWh"),
  # the reservoir is what gets cheaper, so the per-vintage price is `stg.`
  invcost   = data.frame(
    vintage     = c("v2020", "v2050"),
    stg.invcost = c(8081, 3200)           # cells get cheaper
  )
)
STG_VINT@vintage
#>   vintage region cluster start  end olife
#> 1   v2020   <NA>    <NA>  2020 2049    12
#> 2   v2050   <NA>    <NA>  2050 2100    20
STG_VINT@invcost[, c("vintage", "stg.invcost")]
#>   vintage stg.invcost
#> 1   v2020        8081
#> 2   v2050        3200
```

Every slot that carries a `vintage` (or `cluster`) column can be split
this way, so the two vintages differ only where you say they do. See the
[variants](https://energyRt.org/articles/variants.md) material for how
the two interact.

## Reading the result: `storage_duration()`

A level series tells you how full the store is. It does not tell you the
thing that decides what technology you need: how much of that energy is
cycling within a few hours, and how much is sitting there for weeks.

[`storage_duration()`](https://energyRt.org/reference/storage_duration.md)
splits the level into duration bands by nested **floors**. For a window
of `w` hours, the floor is the energy that never leaves the store across
some `w`-hour stretch — energy committed for at least that long. Floors
are nested, so successive differences partition the level with no
overlap and no remainder: **the bands sum back to `vStorageLevel`
exactly.**

A solar-plus-battery system on the same bundled calendar gives it
something to decompose: generation only in the middle of the day, demand
in the evening.

``` r

hr <- as.integer(sub(".*_h", "", slices))

SOL <- newCommodity(
  name      = "SOL",
  desc      = "Solar irradiation",
  unit      = "MWh",
  timeframe = "HOUR"
)

SUP_SOL <- newSupply(
  name      = "SUP_SOL",
  desc      = "Solar resource, daylight hours only",
  commodity = "SOL",
  supply    = data.frame(
    timeslice = slices,
    cost      = 0,
    ava.up    = ifelse(hr >= 8 & hr <= 16, 100, 0)
  )
)

ESOL <- newTechnology(
  name    = "ESOL",
  desc    = "Solar PV",
  input   = list(comm = "SOL", unit = "MWh"),
  output  = list(comm = "ELC", unit = "MWh"),
  invcost = data.frame(invcost = 10),
  vintage = data.frame(olife = 30L),
  cap2act = 8760
)

DEM_EVE <- newDemand(
  name      = "DEM_EVE",
  desc      = "Evening-peaked electricity demand",
  commodity = "ELC",
  demand    = data.frame(
    timeslice = slices,
    demand    = ifelse(hr >= 17 & hr <= 22, 10, 1)
  )
)

STG_BTR_SOL <- newStorage(
  name      = "STG_BTR_SOL",
  desc      = "Battery paired with the solar plant",
  commodity = "ELC",
  invcost   = list(out.invcost = 1),
  duration  = 1,                              # the reservoir: one hour of discharge
  vintage   = data.frame(olife = 30L),
  cycle     = "ANNUAL"
)

repo_sol <- newRepository(
  name = "repo_sol",
  SOL, COA, ELC, SUP_SOL, SUP_COA, ESOL, EPEAK, STG_BTR_SOL, DEM_EVE
)

sol_mod <- newModel(
  name     = "solar_battery",
  desc     = "Solar plus a battery on one day per month",
  region   = "R1",
  horizon  = newHorizon(2020),
  discount = 0,
  calendar = cal,
  repo     = repo_sol
)

scen <- solve_model(sol_mod, name = "solar_battery")
#> 
#> == interpolate_model: solar_battery ==================================
#> project:   storage
#> model:     solar_battery (in memory)
#> storage:   in memory, auto-switch to disk at 36.2 GB
#> sparse:    TRUE
#> prune:     TRUE
#> fold:      none
#> validate:  TRUE
#> ----------------------------------------------------------------------
#> (2/28) checking declarations                            (3/28) expanding vintage/cluster variants                                         (4/28) deriving storage part stock from fixed ratios                                                    (5/28) materializing commodity clusters                                       (6/28) materializing weather clusters                                     (7/28) materializing weather transforms                                       (8/28) collecting sets: object names                                    (9/28) collecting sets: process classes                                       (10/28) collecting sets: timeframes                                   (11/28) collecting sets: process inputs/outputs                                               (12/28) collecting sets: membership comm sets                                             (13/28) collecting sets: process regions                                        (14/28) building maps: membership + closure                                           (15/28) collecting sets: invest/stock windows                                             (16/28) settings parameters (discount, period length, timeslice share)                                                                      (17/28) building maps: calendar + lifespan                                          (18/28) ob2mi: interpolating 9 model objects                                            (19/28) interpolating parameters over milestone years                                                     (20/28) calendar-filter: restricting parameters to declared timeslices                                                                      (21/28) computing equivalent annual costs (EAC)                                               (22/28) building maps: value                            (23/28) building maps: filter                             (24/28) building maps: constraint                                 (25/28) prune: dropping flagged default-valued rows                                                   (26/28) building maps: cost aggregation                                       (27/28) validating parameters                             (28/28) computing model-size summary                                    ----------------------------------------------------------------------
#> dimensions: 1 regions, 3 commodities, 6 processes, 1 years, 301 timeslices
#> size: scenario 'solar_battery'
#>   dimensions : 226 parameters, 380 maps, 17 sets
#>   param rows : 2,088
#>   estimate   : ~6,415 variables, ~7,269 constraints (from gating maps)
#> ----------------------------------------------------------------------
#> Scenario 'solar_battery' interpolated  (in memory, 7.1 Mb, 3.6s)
#> 
#> == write_model: solar_battery ========================================
#> project:   storage
#> scenario:  scenarios/solar_battery-d365_h24_1dpm
#> run:       runs/glpk
#> backend:   GLPK  preset glpk
#> record:    run.yml
#> logs:      output/log.csv, solver.log
#> ----------------------------------------------------------------------
#> writing GLPK files
#> Model files written to runs/glpk  (8 files, 716.5 Kb, 0.7s)
#> solving with GLPK
#> reading the solution
#> Duals: 26 constraint(s) in 2,257 row(s), reduced costs of 3 variable(s).
#> Optimal, objective 5.188888889
```

``` r

d <- storage_duration(scen)                 # 12h / 1d / 1w / 30d by default

# One panel per representative day: this calendar's days are a month apart, so
# plotting them on one continuous axis would draw lines across gaps that are not
# in the model.
d$day <- format(d$datetime, "%b")
d$hour <- as.integer(format(d$datetime, "%H"))
ggplot(d, aes(hour, value, fill = duration)) +
  geom_area() +
  facet_wrap(~factor(day, levels = unique(d$day))) +
  scale_fill_viridis_d(direction = -1, name = "Duration") +
  labs(x = "Hour of the representative day", y = "Storage level") +
  theme_bw()
```

![Faceted area charts for twelve representative days showing storage
levels split into twelve-hour, one-day, one-week, and thirty-day
duration
bands.](storage_files/figure-html/representative-day-storage-duration-1.png)

Every band here is short: a day-per-month calendar has no way to
represent energy held from spring to autumn, so the long bands can only
show as a flat floor. A genuinely seasonal split needs a contiguous
full-year calendar.

### A full year, on measured wind and solar

`vre_cf` is a year of hourly capacity factors for one wind and one solar
resource, derived from the MERRA-2 reanalysis. Its `slice` column is
already in the `d365_h24` vocabulary, so it drops onto the bundled
hourly calendar:

``` r

str(vre_cf)
#> 'data.frame':    8760 obs. of  3 variables:
#>  $ slice: chr  "d001_h00" "d001_h01" "d001_h02" "d001_h03" ...
#>  $ solar: num  0 0 0 0 0 0 0 0 0.002 0.013 ...
#>  $ wind : num  0.995 0.966 0.89 0.84 0.81 ...
colMeans(vre_cf[, c("solar", "wind")])
#>     solar      wind 
#> 0.1256643 0.2488839
```

The model is deliberately spare: two weather-driven plants, a gas
backstop, a cheap store and a **constant** demand. With demand flat,
everything the store does is forced by the resource rather than by the
load.

``` r

cal <- en_calendars$d365_h24

# The capacity factor belongs on the TECHNOLOGY, as an hourly availability
# bound. Putting it on a supply's `ava.up` instead caps the resource in
# absolute terms, so the plant can never be built larger than one unit however
# cheap it is, and the backstop quietly covers the rest.
ESOL <- newTechnology(
  name    = "ESOL",
  desc    = "Solar PV",
  output  = list(comm = "ELC", unit = "MWh"),
  af      = data.frame(timeslice = vre_cf$slice, af.up = vre_cf$solar),
  invcost = data.frame(invcost = 700),
  vintage = data.frame(olife = 25L),
  cap2act = 8760
)

EWIN <- newTechnology(
  name    = "EWIN",
  desc    = "Wind turbine",
  output  = list(comm = "ELC", unit = "MWh"),
  af      = data.frame(timeslice = vre_cf$slice, af.up = vre_cf$wind),
  invcost = data.frame(invcost = 1300),
  vintage = data.frame(olife = 25L),
  cap2act = 8760
)

# Cheap, and its ENERGY far cheaper than its power, so the model would rather
# keep a surplus than spill it. Price the store highly and the optimum is
# simply to curtail: the level never carries, and every band above a day comes
# out empty.
STG_BTR_VRE <- newStorage(
  name      = "STG_BTR_VRE",
  desc      = "Cheap store, energy and power sized separately",
  commodity = "ELC",
  output    = list(comm = "ELC", unit = "MWh"),
  storage   = list(comm = "ELC", unit = "MWh"),
  # power priced per MW on the discharger, energy per MWh on the reservoir
  invcost   = list(out.invcost = 20, stg.invcost = 1),
  seff      = data.frame(inp.eff = 0.95, out.eff = 0.95),
  vintage   = data.frame(olife = 15L),
  cycle     = "ANNUAL"
)

DEM_VRE <- newDemand(
  name      = "DEM_VRE",
  desc      = "Constant electricity demand",
  commodity = "ELC",
  demand    = data.frame(timeslice = vre_cf$slice, demand = 1)
)

# ... plus the ELC and GAS commodities, SUP_GAS and the EPEAK backstop;
# the whole script is data-raw/vre_storage_duration.R

scen_vre <- solve_model(mod_vre, solver = solver_options$julia_highs)
vre_storage_duration <- storage_duration(scen_vre)
```

The answer is a system with **no gas built at all**: 2.4 units of solar
and 3.0 of wind generate 9064 against a demand of 8760, the 3.5% gap
being the store’s round-trip loss rather than spilled energy. To do that
it buys a 520 MWh store — three weeks of demand — and runs it as a
season-length reservoir.

Solve that one on **julia/HiGHS**, not GLPK — at 8760 timeslices the
difference is minutes, which is why the result is precomputed and
shipped as `vre_storage_duration` rather than solved while this page
builds.

``` r

ggplot(vre_storage_duration, aes(datetime, value, fill = duration)) +
  geom_area() +
  scale_fill_viridis_d(direction = -1, name = "Duration") +
  labs(x = NULL, y = "Storage level") +
  theme_bw()
```

![Full-year stacked area chart showing storage energy split by cycling
duration, including a large band held for more than thirty
days.](storage_files/figure-html/full-year-storage-duration-1.png)

Now the split is worth reading. The store is not one thing doing one
job: a thin band cycles within the day, while most of the energy is
committed for **more than thirty days** — charged when wind and sun are
abundant and released a season later.

``` r

tapply(vre_storage_duration$value, vre_storage_duration$duration, sum)
#>        <12h      12h-1d       1d-1w      1w-30d        >30d 
#>    3848.461    6035.640   56860.498  173581.134 2141880.391
```

Those long bands are exactly what a coarse calendar cannot see. Reading
them off a model with `@cycle = "timeframe"`, or with timeslices longer
than the cycle you care about, would return near-zero — not because the
storage is short-duration, but because the model was never able to say
otherwise.

Change the bands with `width` (in hours) and name them with `labels`. A
store that cycles within its parent timeframe cannot hold energy longer
than that cycle, so its long bands come out near zero — a property of
the model, not a failure of the split.

Despite its name in the original IDEEA script, this is not a moving
average. An average would blur the bands into each other and would not
sum back to the level.

## See also

- [Model dimensions](https://energyRt.org/articles/resolution.md) —
  calendars, timeslices, and what `@cycle` is relative to.
- [Model bricks](https://energyRt.org/articles/model-bricks.md) — how
  `storage` sits beside `technology`, `supply` and `demand`.
