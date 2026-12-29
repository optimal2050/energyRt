# Create new trade object

Constructor for trade object.

## Usage

``` r
newTrade(
  name = "",
  desc = "",
  commodity = character(),
  geoframe = character(),
  routes = data.frame(),
  trade = data.frame(),
  fixom = data.frame(),
  varom = data.frame(),
  cluster = data.frame(),
  invcost = data.frame(),
  olife = data.frame(),
  start = data.frame(start = -Inf, stringsAsFactors = FALSE),
  end = data.frame(end = Inf, stringsAsFactors = FALSE),
  vintage = data.frame(),
  capacity = data.frame(),
  aux = data.frame(),
  aeff = data.frame(),
  weather = data.frame(),
  cap2act = 1,
  optimizeRetirement = FALSE,
  units = data.frame(),
  misc = list(),
  ...
)
```

## Arguments

- name:

  character. Name of the trade object, used in sets.

- desc:

  character. Description of the trade object.

- commodity:

  character. The traded commodity short name.

- geoframe:

  character. Optional. The geoscale level this object's regions are
  expressed at; unset (the default) derives it from the region codes.
  See `technology@geoframe` for the full rule, including the consistency
  checks it turns on. `trade` has no `region` slot: the level is the one
  its ROUTES are expressed at, checked against every `src` and `dst`. A
  corridor delivers at `dst`, so its level may not be coarser than the
  traded commodity's – moving a state-level commodity between nations
  would have to distribute it among the destination's children, which
  the balance layer does not do.

- routes:

  data.frame. Source and destination regions. For bivariate trade define
  both directions in separate rows.

  src

  :   character. Source region of the route.

  dst

  :   character. Destination region of the route.

- trade:

  data.frame. Technical parameters of trade per directed route. Two
  kinds of flow bound live here and they are not interchangeable:
  `ava.*` is ABSOLUTE, in physical commodity units per timeslice, and
  does not scale with capacity; `af.*` is RELATIVE, a fraction of the
  object's own capacity (`cap2act` x `vTradeCap` x the timeslice share),
  and is the direct analogue of `technology@af`. Use `af.*` to rate
  individual lines of a multi-route object, where the absolute bound
  would have to be a number correct for exactly one capacity – and
  capacity is the decision.

  vintage

  :   character. Vintage label selecting the variant this row applies
      to, NA for every vintage. See the `vintage` slot.

  cluster

  :   character. Cluster (loss tranche) label selecting the tranche this
      row applies to, NA for every tranche. See the `cluster` slot.

  src

  :   character. Source region of the flow, NA for every source region
      on the route.

  dst

  :   character. Destination region of the flow, NA for every
      destination region on the route.

  year

  :   integer. Year of operation, NA for every year. Applies to all
      capacity operating in that year, whenever it was built. For values
      that depend on the build year, use `vintage`.

  timeslice

  :   character. Time timeslice to apply the parameter, NA for every
      timeslice.

  ava.lo

  :   numeric. Lower bound on the traded flow from `src` to `dst`, in
      physical commodity units per timeslice.

  ava.up

  :   numeric. Upper bound on the traded flow from `src` to `dst`, in
      physical commodity units per timeslice.

  ava.fx

  :   numeric. Fixed value of the traded flow from `src` to `dst`, in
      physical commodity units per timeslice. This parameter overrides
      `ava.lo` and `ava.up`.

  af.lo

  :   numeric. Lower bound on the flow from `src` to `dst` as a FRACTION
      of the object's capacity: `af.lo x cap2act x vTradeCap x share`.
      Forces a minimum loading on that direction.

  af.up

  :   numeric. Upper bound on the flow from `src` to `dst` as a FRACTION
      of the object's capacity: `af.up x cap2act x vTradeCap x share`.
      This is how a single trade object carrying several routes gives
      each line its own rating – `af.up = 0.5` on one leg limits it to
      half the corridor whatever the corridor turns out to be. Note that
      `af.up` of 1 is already implied by `eqTradeCapFlow` and cannot
      bind.

  af.fx

  :   numeric. Fixed loading of the direction `src` -\> `dst` as a
      fraction of capacity. Overrides `af.lo` and `af.up`.

  afs.lo

  :   numeric. Lower bound on the flow from `src` to `dst` summed over
      the `timeslice` of the row (a parent timeslice, e.g. a day or the
      year), as a FRACTION of the object's capacity over that timeslice:
      `afs.lo x cap2act x vTradeCap x share`. As `technology@afs`.

  afs.up

  :   numeric. Upper bound on the flow from `src` to `dst` summed over
      the `timeslice` of the row, as a fraction of capacity – e.g. an
      annual utilisation limit.

  afs.fx

  :   numeric. Fixed flow from `src` to `dst` over the `timeslice` of
      the row, as a fraction of capacity. Overrides `afs.lo` and
      `afs.up`.

  teff

  :   numeric. Trade efficiency: the fraction of the flow sent from
      `src` that is delivered to `dst` (1 = lossless).

  reactance

  :   numeric. Experimental. Series reactance `x` of the line, in the
      model's own impedance units. Carried for AC lines and used by
      nothing unless the model is interpolated with `kvl = TRUE`, when
      it becomes the coefficient of Kirchhoff's voltage law. Presence of
      a finite `reactance` is what marks a route as a PASSIVE AC branch:
      a controllable DC link has none, because its flow is chosen rather
      than set by impedance. Must be SYMMETRIC across the two directed
      rows of a line – the voltage law constrains the net flow – and a
      line under KVL must be declared in both directions. Where several
      physical circuits have been merged into one route, the value is
      the EQUIVALENT reactance, `1/x_eq = sum(1/x_i)`, not any one
      circuit's.

  resistance

  :   numeric. Experimental. Series resistance `r` of the line, same
      units and same symmetry requirement as `reactance`. Recorded so a
      line keeps both parameters through a round trip. It does not drive
      losses by itself – losses are the per-route `teff` – but it is the
      input
      [`lossTranches()`](https://energyRt.org/reference/lossTranches.md)
      turns into a piecewise-linear loss curve: pass it with the rating
      it was measured against, since `loss_full = r * F` and a
      resistance alone does not determine a loss fraction.

- fixom:

  data.frame. Fixed operation and maintenance costs, per unit of
  standing capacity per year. Like the other trade cost slots this is a
  RATE PER ENDPOINT REGION, named in its `region` column – see the note
  on `invcost`.

  vintage

  :   character. Vintage label selecting the variant this row applies
      to, NA for every vintage.

  cluster

  :   character. Cluster (loss tranche) label selecting the tranche this
      row applies to, NA for every tranche.

  region

  :   character. Endpoint region charged, NA for every endpoint; see
      `invcost`.

  year

  :   integer. Year of operation, NA for every year. All capacity
      standing in that year pays this rate, whenever it was built. For a
      rate that depends on the build year, use `vintage`.

  fixom

  :   numeric. Fixed operation and maintenance cost per unit of capacity
      per year.

- varom:

  data.frame. Costs charged on the traded flow, PER ROUTE. Unlike the
  capacity costs above – which are a rate per endpoint region – these
  are indexed by `(src, dst, year, timeslice)`, so they can differ by
  direction. The two columns mean different things:

  `varom` – variable operation and maintenance, a REAL resource cost.
  Charged where the flow ORIGINATES (`src`) and added to total system
  cost, exactly as `technology@varom` is. Use it for wheeling fees,
  transit taxes or any real charge per unit shipped. Becomes
  `pTradeIrVarom`.

  `markup` – a border price or bilateral charge: a TRANSFER. The
  importing region pays it and the exporting region receives it, so it
  moves cost between regions and leaves the objective unchanged – the
  same distinction as a tax versus a cap. Becomes `pTradeIrMarkup`.

  Before 0.85 both columns were summed into a single term that cancelled
  between `eqImportIrCost` and `eqExportIrCost`, so `varom` could not
  express an operating cost at all; it now enters the objective once,
  positively, at `src`. (A separate parameter `pTradeVarom` was once
  declared in the GLPK and GAMS templates and read by no equation; it
  has been removed and was never this slot.)

  vintage

  :   character. Vintage label selecting the variant this row applies
      to, NA for every vintage.

  cluster

  :   character. Cluster (loss tranche) label selecting the tranche this
      row applies to, NA for every tranche.

  src

  :   character. Source region of the route, NA for every route.

  dst

  :   character. Destination region of the route, NA for every route.

  year

  :   integer. Year of operation, NA for every year. Applies to all
      capacity operating in that year, whenever it was built. For values
      that depend on the build year, use `vintage`.

  timeslice

  :   character. Timeslice to apply the parameter, NA for every
      timeslice.

  varom

  :   numeric. Variable cost per unit of flow, charged at `src` and
      added to system cost.

  markup

  :   numeric. Transfer per unit of flow, paid by the importing region
      to the exporting one; it leaves system cost unchanged.

- cluster:

  data.frame. Declaration of the object's parallel sub-lines. For trade
  a cluster is a LOSS TRANCHE: one segment of a piecewise-linear
  approximation of the quadratic loss curve, with its own share of the
  capacity and its own `teff`. Real losses go as `r * f^2`, so the loss
  FRACTION rises with loading – which a single `teff` cannot express,
  since under it a half-loaded and a fully-loaded line lose the same
  proportion. This slot declares WHAT the tranches are; the per-tranche
  values live in the `cluster` column of the variant-varying slots
  (`trade`, `capacity`, ...). Build both with
  [`lossTranches()`](https://energyRt.org/reference/lossTranches.md)
  rather than by hand. There is deliberately no `region` column: a trade
  object has no `region` slot – its scope comes from the route endpoints
  – so a region here could restrict nothing, and its absence rejects the
  mistake at construction rather than deep inside variant expansion.
  REQUIRED whenever any other slot carries a `cluster` label, and
  AUTHORITATIVE: a label used in a slot but not declared here is a typo
  and an error. Labels are never harvested from the data slots – a
  misspelling would otherwise become a variant with defaults for
  everything it does not carry (no cost, no bound). The share columns
  are different levers, not substitutes. `cap.share.fx` fixes the ratio
  of the variants' CAPACITIES in every year: loss tranches need it,
  because each tranche efficiency is calibrated to its place in the
  capacity stack and the flow must stay free to fill the cheapest first.
  `act.share.lo/up/fx` bounds a variant share of the family THROUGHPUT
  instead, which is what stops a clustered family collapsing to its
  cheapest member once regional borders are aggregated away. Both are
  optional; a variant with neither sizes and runs freely.

  cluster

  :   character. Tranche label, used in the expanded object name.

  desc

  :   character. Description of the tranche.

  cap.share.fx

  :   numeric. Fixed share of the family's capacity this variant holds,
      in every year. Ties the variants' capacities to fixed proportions
      (e.g. loss tranches).

  act.share.lo

  :   numeric. Lower bound on the share of the family's throughput this
      variant carries.

  act.share.up

  :   numeric. Upper bound on the share of the family's throughput this
      variant carries.

  act.share.fx

  :   numeric. Fixed share of the family's throughput this variant
      carries.

  order

  :   integer. Fill order, 1 = the lowest-loss tranche. Without it
      labels sort alphabetically, so "T10" would precede "T2".

- invcost:

  data.frame. Investment cost of the trade capacity, as a RATE PER
  ENDPOINT REGION per unit of capacity. Trade capacity is region-free –
  one number per corridor – but its costs are region-indexed, and each
  region named in `region` pays its own rate on the whole capacity. A
  corridor whose two endpoints each pay 100 therefore costs 200 in
  total. Leaving `region` unset applies the rate at every endpoint of
  the route; energyRt reports that rather than correcting it, because
  the same rate is what a partial-region study would see – solve a
  subset of the endpoints and it bears only their share, which is the
  intended behaviour. Name the regions to vary the rate between them.
  `fixom`, `retcost` and `eac` follow the same convention.

  vintage

  :   character. Vintage label selecting the variant this row applies
      to, NA for every vintage. See the `vintage` slot.

  cluster

  :   character. Cluster (loss tranche) label selecting the tranche this
      row applies to, NA for every tranche. See the `cluster` slot.

  region

  :   character. Endpoint region bearing this rate. NA applies the rate
      at every endpoint of the route; name the regions to vary it
      between them. A coarser geoscale level is accepted and charged
      ONCE at that cell, not once per child region.

  year

  :   integer. Year of building, NA for every year. A unit pays the
      annuity of the year it was built in (`invcost`, `wacc`, `payback`,
      `eac`) until the investment is recovered; a change in later years
      applies only to units built later. `retcost` applies in the year
      of retirement. For units that differ by build year in other
      parameters too, see the `vintage` slot.

  invcost

  :   numeric. Investment cost.

  wacc

  :   numeric. Weighted average cost of capital used to annuitise
      `invcost` for this corridor. Overrides the model-wide `wacc` (see
      the model `discount` argument). The social discount rate is never
      used here.

  payback

  :   numeric. Cost-recovery period in years. Where given it replaces
      `olife` in the annuity AND in the years over which the annuity is
      charged, so the investment is repaid over `payback` years while
      the capacity keeps operating for its full operational life. Must
      be positive and not exceed `olife`. Unset (or 0) means recover
      over `olife`.

  eac

  :   numeric. Equivalent annual cost, supplied directly instead of
      being computed from `invcost`, `wacc` and the lifetime. Where
      given it wins; where absent the annuity is computed. Mutually
      exclusive with `invcost` per row.

  retcost

  :   numeric. Costs of early retirement of the trade capacity, default
      is 0.

- olife:

  deprecated, use the `olife` column of `vintage`.

- start:

  deprecated, use the `start` column of `vintage`.

- end:

  deprecated, use the `end` column of `vintage`.

- vintage:

  data.frame. Investment window and operational life of the trade
  object, one row per vintage. Replaces the former `start`, `end` and
  `olife` slots. A vintage is a separately investable variant that keeps
  the characteristics of its build year for its whole life, so several
  vintages of one corridor mean several capacities on the same
  `(src, dst)` route, with their flows summed in the commodity balance.
  `region` is present for a uniform shape across process classes but is
  unused for trade: its scope comes from the route endpoints. `cluster`
  selects a loss tranche declared in the `cluster` slot. Vintages are
  for units that differ by build year in more than the investment cost:
  a cost that only changes over time can be given in `invcost` by
  `year`, without adding processes.

  vintage

  :   character. Vintage label, normally the build year as a string. NA
      for an un-vintaged trade.

  cluster

  :   character. Cluster (loss tranche) this row applies to, NA for
      every tranche. See the `cluster` slot.

  start

  :   integer. The first year the trade object is available for
      investment. NA means unbounded (up to `end`).

  end

  :   integer. The last year the trade object is available for
      investment. NA means unbounded (from `start` on).

  olife

  :   numeric. Operational life of the trade object in whole years,
      default is 1. `Inf` means it never retires.

- capacity:

  data.frame. Capacity parameters of the trade object: `stock` (the
  legacy corridor still standing at each milestone), the `cap.*` bounds
  on total capacity, the `ncap.*` bounds on the build RATE and the
  `ret.*` bounds on the early retirement rate. Region-free: a route IS a
  pair of regions, so a per-region capacity would be ambiguous.

  vintage

  :   character. Vintage label selecting the variant this row applies
      to, NA for every vintage.

  cluster

  :   character. Cluster (loss tranche) label selecting the tranche this
      row applies to, NA for every tranche.

  year

  :   integer. Year to apply the parameter, NA for every year.

  stock

  :   numeric. Capacity standing at the milestone, built before the
      horizon.

  cap.lo

  :   numeric. Lower bound on total capacity.

  cap.up

  :   numeric. Upper bound on total capacity.

  cap.fx

  :   numeric. Fixed total capacity.

  ncap.lo

  :   numeric. Lower bound on new capacity per year.

  ncap.up

  :   numeric. Upper bound on new capacity per year.

  ncap.fx

  :   numeric. Fixed new capacity per year.

  ret.lo

  :   numeric. Lower bound on early retirement per year.

  ret.up

  :   numeric. Upper bound on early retirement per year.

  ret.fx

  :   numeric. Fixed early retirement per year.

- aux:

  data.frame. Auxiliary commodity of trade.

  acomm

  :   character. Name of the auxiliary commodity (used in sets).

  unit

  :   character. Unit of the auxiliary commodity.

- aeff:

  data.frame. Auxiliary commodity efficiency parameters. Rows can be
  assigned to a single variant via the `vintage` and/or `cluster` key
  columns; each variant then carries only its own couplings.

  vintage

  :   character. Vintage label selecting the variant this row applies
      to, NA for every vintage. See the `vintage` slot.

  cluster

  :   character. Cluster (loss tranche) label selecting the tranche this
      row applies to, NA for every tranche. See the `cluster` slot.

  acomm

  :   character. Name of the auxiliary commodity (used in sets).

  src

  :   character. Source region of the route the row applies to, NA for
      every route.

  dst

  :   character. Destination region of the route the row applies to, NA
      for every route.

  year

  :   integer. Year to apply the parameter, NA for every year.

  timeslice

  :   character. Time timeslice to apply the parameter, NA for every
      timeslice.

  csrc2ainp

  :   numeric. Auxiliary input taken in the source region per unit of
      flow on the route.

  csrc2aout

  :   numeric. Auxiliary output released in the source region per unit
      of flow on the route.

  cdst2ainp

  :   numeric. Auxiliary input taken in the destination region per unit
      of flow on the route.

  cdst2aout

  :   numeric. Auxiliary output released in the destination region per
      unit of flow on the route.

  region

  :   character. Region where a capacity link takes or releases the
      auxiliary commodity (`ncap2*`, `pho2*`, `ret2*`). Trade capacity
      has no region of its own, so such a row must name one: a link with
      no region is an error. `src` and `dst` stay NA on such a row.

  ncap2ainp

  :   numeric. Auxiliary input taken in `region` per unit of NEW trade
      capacity, once, at construction.

  ncap2aout

  :   numeric. Auxiliary output released in `region` per unit of NEW
      trade capacity, once, at construction.

  pho2ainp

  :   numeric. Auxiliary input taken in `region` per unit of trade
      capacity reaching the end of its life.

  pho2aout

  :   numeric. Auxiliary output released in `region` per unit of trade
      capacity reaching the end of its life.

  ret2ainp

  :   numeric. Auxiliary input taken in `region` per unit of trade
      capacity retired early.

  ret2aout

  :   numeric. Auxiliary output released in `region` per unit of trade
      capacity retired early.

- weather:

  data.frame. Weather factors of a route's rating: `waf.*` multiplies
  `@trade$af.*`, `wafs.*` multiplies `@trade$afs.*` (e.g. a dynamic line
  rating). The series is read at the route's source region, or at the
  nearest ancestor region the weather serves. A factor needs the bound
  it multiplies on the same side, `af` for `waf` and `afs` for `wafs`
  (`.fx` covers both sides); without it interpolation stops with an
  error. Declare `af.up = 1` for a rating set by the weather alone.

  vintage

  :   character. Vintage label selecting the variant this row applies
      to, NA for every vintage.

  cluster

  :   character. Cluster (loss tranche) label selecting the tranche this
      row applies to, NA for every tranche.

  weather

  :   character. Name of the weather object.

  unit

  :   character. Optional. The unit this process EXPECTS from the series
      named in `weather`, e.g. "degC". Per row, because one process may
      read a temperature from one series and a wind speed from another.
      Where this and the weather object's own `@units$wval` are both
      declared and differ, that is an error: nothing in the model
      converts between weather units, so a coefficient fitted to one
      measure and applied to another is wrong in a way no output
      reveals. Empty on either side claims nothing and is not checked.

  src

  :   character. Source region of the route, NA for every route.

  dst

  :   character. Destination region of the route, NA for every route.

  waf.lo

  :   numeric. Weather factor of the lower route rating `af.lo`.

  waf.up

  :   numeric. Weather factor of the upper route rating `af.up`.

  waf.fx

  :   numeric. Weather factor of the fixed route rating `af.fx`.

  wafs.lo

  :   numeric. Weather factor of the lower rating over a timeframe
      `afs.lo`.

  wafs.up

  :   numeric. Weather factor of the upper rating over a timeframe
      `afs.up`.

  wafs.fx

  :   numeric. Weather factor of the fixed rating over a timeframe
      `afs.fx`.

  wteff

  :   numeric. Multiplying coefficient to the trade efficiency
      `trade$teff` of the route `src` to `dst`, applied with the weather
      series of the source region in each timeslice, ignored if NA.

- cap2act:

  numeric. Capacity to activity ratio.

- optimizeRetirement:

  logical. Incidates if the retirement of the trade object should be
  optimized. Also requires the same parameter in the `model` or
  `scenario` class to be set to TRUE to be effective.

- units:

  data.frame. Key units of the object, for reference and for carrying
  its units with it. An object moved between models is only meaningful
  where the units agree, and nothing else in the object records them:
  the numbers in the cost, capacity and activity columns are bare. A
  declared `currency` that disagrees with the model's own is converted
  to it at interpolation, with every factor reported; one with no
  conversion at all is refused. Leave a column empty to claim nothing.
  One unit per kind: a storage prices three capacities but states
  `capacity` once.

  comm

  :   character. The commodity this object is counted in, e.g. "GWh" or
      "PJ". The unit of the traded flow, which `markup`, `varom` and the
      `ava` bounds are all stated per. Leave it empty to claim nothing:
      a unit is reported and cross-checked, never converted.

  capacity

  :   character. Unit of capacity.

  activity

  :   character. Unit of the activity variable.

  currency

  :   character. Currency of the cost columns.

- misc:

  list. Additional information.

- ...:

  further named slots of the class, set on the new object.

## Value

trade object with given specifications.

## Details

Trade objects are used to represent inter-regional exchange in the
model. Without trade, every region is isolated and can only use its own
resources. The class defines trade routes, efficiency, costs, and other
parameters related to the process. Number of routes per trade object is
not limited. One trade object can have a part or entire trade network of
the model. However, it has a distinct name and all the routs will be
optimized together. Create separate trade objects to optimize different
parts of the trade network (aka transmission lines).

## Examples

``` r
PIPELINE1 <- newTrade(
  name = "PIPELINE1",
  desc = "Some transport pipeline",
  commodity = "OIL",
  units = list(capacity = "Mt/year", activity = "Mt", currency = "MUSD"),
  routes = data.frame(
    src = c("R1", "R2"),
    dst = c("R2", "R3")
  ),
  trade = data.frame(
    src = c("R1", "R2"),
    dst = c("R2", "R3"),
    teff = c(0.99, 0.98)
  ),
  olife = list(olife = 60)
)
draw(PIPELINE1)


PIPELINE2 <- newTrade(
  name = "PIPELINE2",
  desc = "Some transport pipeline",
  commodity = "OIL",
  units = list(capacity = "Mt/year", activity = "Mt", currency = "MUSD"),
  routes = data.frame(
    src = c("R1", "R1", "R2", "R3"),
    dst = c("R2", "R3", "R3", "R2")
  ),
  trade = data.frame(
    src = c("R1", "R1", "R2", "R3"),
    dst = c("R2", "R3", "R3", "R2"),
    teff = c(0.912, 0.913, 0.923, 0.932)
  ),
  aux = data.frame(
    acomm = c("ELC", "CH4"),
    unit = c("MWh", "kt")
  ),
  aeff = data.frame(
    acomm = c("ELC", "CH4", "ELC", "CH4"),
    src = c("R1", "R1", "R2", "R3"),
    dst = c("R2", "R2", "R3", "R2"),
    csrc2ainp = c(.5, NA, .3, NA),
    cdst2ainp = c(.4, NA, .6, NA),
    csrc2aout = c(NA, .1, NA, .2)
  ),
  olife = list(olife = 60)
)
draw(PIPELINE2) # the first route

draw(PIPELINE2, route = c("R3", "R2"))

draw(PIPELINE2, node = "R2") # every route arriving at and leaving R2
```
