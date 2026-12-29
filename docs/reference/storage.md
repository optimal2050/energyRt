# Create new storage object

Storage type of technological processes with accumulating capacity of a
commodity.

## Usage

``` r
newStorage(
  name = "",
  desc = "",
  commodity = character(),
  aux = data.frame(),
  geoframe = character(),
  region = character(),
  start = data.frame(),
  end = data.frame(),
  olife = data.frame(),
  input = data.frame(),
  output = data.frame(),
  storage = data.frame(),
  startLevel = data.frame(),
  seff = data.frame(),
  aeff = data.frame(),
  af = data.frame(),
  fixom = data.frame(),
  varom = data.frame(),
  target = data.frame(),
  invcost = data.frame(),
  capacity = data.frame(),
  cluster = data.frame(),
  vintage = data.frame(),
  duration = NULL,
  inp2out = NULL,
  inp2stg = NULL,
  cycle = "ANNUAL",
  weather = data.frame(),
  optimizeRetirement = FALSE,
  units = data.frame(),
  misc = list(),
  ...,
  fullYear = NULL
)
```

## Arguments

- name:

  character. Name of the storage (used in sets).

- desc:

  character. Description of the storage.

- commodity:

  convenience shorthand: the commodity used for whichever of `input`,
  `output` and `storage` do not name their own. A battery is
  `commodity = "ELC"` and nothing else; a hydrogen store is
  `commodity = "H2"` with `input`/`output` naming `"ELC"`. There is no
  `@commodity` slot – this is folded into the three roles at
  construction, so the object never carries two answers.

- aux:

  data.frame. Auxiliary commodities.

  acomm

  :   character. Name of the auxiliary commodity (used in sets).

  unit

  :   character. Unit of the auxiliary commodity.

- geoframe:

  character. Optional. The geoscale level this object's regions are
  expressed at; unset (the default) derives it from the region codes.
  See `technology@geoframe` for the full rule, including the consistency
  checks it turns on. A storage both consumes and delivers, so its level
  may be coarser than an input commodity's but never than the commodity
  it outputs or holds.

- region:

  character. Region where the storage technology exists or can be
  installed. A region coarser than the finest geoscale level is allowed,
  and makes the object operate at that coarser cell: its capacity,
  activity and output live there, while an INPUT balanced at a finer
  level is drawn from the cells beneath it and summed. A commodity the
  object PRODUCES, an auxiliary one included, or STORES may never be
  finer than the object itself – that would require disaggregating one
  coarse decision into several fine ones, which energyRt does not do,
  and is refused. Coarsening is a MODEL CHANGE, not a re-representation.
  The object's own constraints bind at its own frame, so they are WEAKER
  than a finer declaration's and the model is cheaper: the input/output
  ratio and the `@ceff` group shares hold only in aggregate over the
  coarse cell, and availability is sized against that longer slice. If a
  blend limit must hold within the period, declare the object at that
  finer frame; an annual mandate on a finely-operated object belongs in
  a custom constraint with an explicit `timeframe`. Coarsening also does
  NOT reduce flow variables – those stay at the commodity's level; it
  removes activity variables and equation rows.

- start:

  deprecated, use the `start` column of `vintage`.

- end:

  deprecated, use the `end` column of `vintage`.

- olife:

  deprecated, use the `olife` column of `vintage`.

- input:

  data.frame. The commodity that FILLS the store – the "charger" side.
  Named by `comm`, with an optional `unit`. Left empty it takes whatever
  `newStorage(commodity = )` supplied. The charger is an OPTIONAL part:
  `vStorageInpCap` exists only where the object declares something on
  it, and naming the commodity here is not a declaration. See
  `@capacity` for the rule.

  comm

  :   character. Commodity consumed to fill the store.

  unit

  :   character. Unit of `comm` on this side, exactly as on
      `technology@input`/ `@output`. Descriptive only: it is carried for
      reporting and
      [`convert()`](https://energyRt.org/reference/convert.md) and never
      reaches the solver. It is the unit of the COMMODITY (e.g. MWh),
      not of the capacity – capacity units follow from `cap2act`, and
      the storing side has no `cap2act` because a reservoir is an amount
      rather than a rate.

  cap2act

  :   numeric. Capacity to ANNUAL flow, exactly as `technology@cap2act`.
      The flow bound is `inp.af.up * cap2act * cap * pTimesliceShare`,
      so `cap` is a RATE and means the same physical thing on any
      calendar. Defaults to 8760 (hours in a year), which makes `cap`
      read as commodity per HOUR; an hourly full-year model is unchanged
      because 8760 \* (1/8760) = 1. Assumes commodity unit = capacity
      unit x hour (GW with GWh); GW with TWh wants 8.76. The STORING
      side has no cap2act – energy is energy at any resolution.

- output:

  data.frame. The commodity the store RELEASES – the "discharger" side.
  Named by `comm`, with an optional `unit`. Left empty it takes whatever
  `newStorage(commodity = )` supplied. The discharger is an OPTIONAL
  part: `vStorageOutCap` exists only where the object declares something
  on it, and naming the commodity here is not a declaration. See
  `@capacity` for the rule.

  comm

  :   character. Commodity produced when the store discharges.

  unit

  :   character. Unit of `comm` on this side, exactly as on
      `technology@input`/ `@output`. Descriptive only: it is carried for
      reporting and
      [`convert()`](https://energyRt.org/reference/convert.md) and never
      reaches the solver. It is the unit of the COMMODITY (e.g. MWh),
      not of the capacity – capacity units follow from `cap2act`, and
      the storing side has no `cap2act` because a reservoir is an amount
      rather than a rate.

  cap2act

  :   numeric. Capacity to ANNUAL flow, exactly as `technology@cap2act`.
      The flow bound is `inp.af.up * cap2act * cap * pTimesliceShare`,
      so `cap` is a RATE and means the same physical thing on any
      calendar. Defaults to 8760 (hours in a year), which makes `cap`
      read as commodity per HOUR; an hourly full-year model is unchanged
      because 8760 \* (1/8760) = 1. Assumes commodity unit = capacity
      unit x hour (GW with GWh); GW with TWh wants 8.76. The STORING
      side has no cap2act – energy is energy at any resolution.

- storage:

  data.frame. The commodity the store HOLDS – what `vStorageLevel` is
  measured in. Named by `comm`, with an optional `unit`. Left empty it
  takes whatever `newStorage(commodity = )` supplied. It may differ from
  BOTH flows: a hydrogen store consumes and produces electricity while
  holding hydrogen. There is no `commodity` slot –
  `newStorage(commodity = )` is a shorthand folded into these three at
  construction, so an object never carries two answers to what it
  consumes. Beyond `comm`, this slot carries the storing side's OWN
  capacity and economics, measured in ENERGY (e.g. MWh) rather than
  power, so the store's energy can be sized, bounded and priced
  independently of its inverter. The reservoir is the ANCHOR:
  `vStorageStgCap` exists for every storage, whether or not any `stg.`
  column is supplied. What the `stg.` columns decide is whether it is
  DETERMINED – a reservoir with no stock, bound or price and no link to
  a sized part (`duration`, `inp2stg`) is a free, unbounded energy
  capacity, which interpolation refuses. `stg.invcost = 0` declares a
  deliberately free one.

  comm

  :   character. Commodity the store HOLDS – what `vStorageLevel` is
      measured in.

  unit

  :   character. Unit of `comm`. Descriptive only, carried for reporting
      and [`convert()`](https://energyRt.org/reference/convert.md) and
      never reaching the solver. There is no `cap2act` on this side –
      energy is energy at any resolution.

- startLevel:

  data.frame. Energy added to the storage level ONCE PER CYCLE, at the
  first timeslice of the cycle. There is deliberately no `timeslice`
  column: the slice is derived from the calendar and `cycle`, so it
  cannot be left unset and broadcast to every timeslice the way the old
  `charge` slot could. Which cycle depends on `cycle`: once a year for
  `"ANNUAL"`, once per member of the named timeframe otherwise. The
  value is ANNUAL. When the cycle is shorter than a year each cycle
  receives its own SHARE of it – 365 daily cycles get 1/365 each – so
  the annual endowment is the same however the cycle closes. A calendar
  covering part of a year endows that fraction, consistently. It is FREE
  to the model, by design and unavoidably – a store that ends a cycle
  below where it started has consumed an endowment nobody paid for.
  Being additive, the level at the first timeslice is `startLevel` PLUS
  whatever carried over from the previous cycle, i.e. at least
  `startLevel` rather than exactly it; the model may end the cycle empty
  to make it exact. Renamed from `charge` (via `inflow`) in v0.80; both
  are still accepted with a warning, and any `timeslice` column they
  carried is dropped. NOTE hydro inflow does NOT belong here – use a
  weather-driven `supply` (with `ava.up`, so spilling is free) feeding
  the storage.

  vintage

  :   character. Vintage label selecting the variant this row applies
      to, NA for every vintage. See the `vintage` slot.

  cluster

  :   character. Cluster label selecting the variant this row applies
      to, NA for every cluster. See the `cluster` slot.

  region

  :   character. Region name to apply the parameter, NA for every
      region.

  year

  :   integer. Year to apply the parameter, NA for every year.

  startLevel

  :   numeric. Energy added to the level at the first timeslice of each
      cycle.

- seff:

  data.frame. Storage efficiency parameters.

  vintage

  :   character. Vintage label selecting the variant this row applies
      to, NA for every vintage. See the `vintage` slot.

  cluster

  :   character. Cluster label selecting the variant this row applies
      to, NA for every cluster. See the `cluster` slot.

  region

  :   character. Region name to apply the parameter, NA for every
      region.

  year

  :   integer. Year of operation, NA for every year. Applies to all
      capacity operating in that year, whenever it was built. For values
      that depend on the build year, use `vintage`.

  timeslice

  :   character. Time timeslice to apply the parameter, NA for every
      timeslice.

  stg.eff

  :   numeric. Storage decay annual rate.

  inp.eff

  :   numeric. Input efficiency rate.

  out.eff

  :   numeric. Output efficiency rate.

- aeff:

  data.frame. Auxiliary commodities efficiency parameters. Rows can be
  assigned to a single variant via the `vintage` and/or `cluster` key
  columns; each variant then carries only its own couplings.

  vintage

  :   character. Vintage label selecting the variant this row applies
      to, NA for every vintage. See the `vintage` slot.

  cluster

  :   character. Cluster label selecting the variant this row applies
      to, NA for every cluster. See the `cluster` slot.

  acomm

  :   character. Name of the auxiliary commodity (used in sets).

  region

  :   character. Region name to apply the parameter, NA for every
      region.

  year

  :   integer. Year to apply the parameter, NA for every year.

  timeslice

  :   character. Time timeslice to apply the parameter, NA for every
      timeslice.

  stg2ainp

  :   numeric. Storaage-level-to-auxiliary-input-commodity coefficient
      (multiplier).

  cinp2ainp

  :   numeric. Input-commodity-to-auxiliary-input-commodity coefficient
      (multiplier).

  cout2ainp

  :   numeric. Output-commodity-to-auxiliary-input-commodity coefficient
      (multiplier).

  stg2aout

  :   numeric. Storage-level-to-auxiliary-output-commodity coefficient
      (multiplier).

  cinp2aout

  :   numeric. Input-commodity-to-auxiliary-output-commodity coefficient
      (multiplier).

  cout2aout

  :   numeric. Output-commodity-to-auxiliary-output-commodity
      coefficient (multiplier).

  inp.cap2ainp

  :   numeric. Charging (input-part) capacity to auxiliary input, per
      unit of vStorageInpCap.

  inp.cap2aout

  :   numeric. Charging (input-part) capacity to auxiliary output, per
      unit of vStorageInpCap.

  inp.ncap2ainp

  :   numeric. NEW charging capacity to auxiliary input, per unit of
      vStorageInpNewCap (lands once, at construction).

  inp.ncap2aout

  :   numeric. NEW charging capacity to auxiliary output, per unit of
      vStorageInpNewCap (lands once, at construction).

  stg.cap2ainp

  :   numeric. Energy (storing-part) capacity to auxiliary input, per
      unit of vStorageStgCap.

  stg.cap2aout

  :   numeric. Energy (storing-part) capacity to auxiliary output, per
      unit of vStorageStgCap.

  stg.ncap2ainp

  :   numeric. NEW energy capacity to auxiliary input, per unit of
      vStorageStgNewCap (lands once, at construction) – e.g. battery
      material per GWh of reservoir. This is what the pre-rename
      `ncap2ainp` was often ASSUMED to mean; that column actually
      coupled the discharger and is now `out.ncap2ainp`.

  stg.ncap2aout

  :   numeric. NEW energy capacity to auxiliary output, per unit of
      vStorageStgNewCap (lands once, at construction).

  out.cap2ainp

  :   numeric. Discharging (output-part) capacity to auxiliary input,
      per unit of vStorageOutCap. RENAMED from `cap2ainp`, which coupled
      only this part; the bare name is refused with a rename hint.

  out.cap2aout

  :   numeric. Discharging (output-part) capacity to auxiliary output,
      per unit of vStorageOutCap. Renamed from `cap2aout`.

  out.ncap2ainp

  :   numeric. NEW discharging capacity to auxiliary input, per unit of
      vStorageOutNewCap (lands once, at construction). Renamed from
      `ncap2ainp`.

  out.ncap2aout

  :   numeric. NEW discharging capacity to auxiliary output, per unit of
      vStorageOutNewCap (lands once, at construction). Renamed from
      `ncap2aout`.

  pho2ainp

  :   numeric. Aux commodity CONSUMED when capacity reaches the END OF
      ITS LIFE (demolition energy, labour), per unit of ENERGY
      (storing-part) capacity, vStoragePhaseOut. Multiplies the per-year
      phase-out FLOW, so the charge lands ONCE – in the milestone where
      the capacity disappears – not every year it stood. The value is
      per YEAR: it is spread over the auxiliary commodity's timeslices
      by their share of the year, so the slices add up to it.

  pho2aout

  :   numeric. Aux commodity RELEASED when capacity reaches the END OF
      ITS LIFE (demolition waste, recovered material), per unit of
      ENERGY (storing-part) capacity, vStoragePhaseOut. Fires even when
      `optimizeRetirement` is FALSE, which is the usual case. The value
      is per YEAR: it is spread over the auxiliary commodity's
      timeslices by their share of the year, so the slices add up to it.

  ret2ainp

  :   numeric. Aux commodity CONSUMED when capacity is retired EARLY,
      per unit of DISCHARGING (output-part) capacity,
      vStorageOutRetiredStock and vStorageOutRetiredNewCap. Separate
      from `pho2ainp` because the two differ physically: scrapping an
      intact plant is not the same job as demolishing a worn-out one.
      The value is per YEAR: it is spread over the auxiliary commodity's
      timeslices by their share of the year, so the slices add up to it.

  ret2aout

  :   numeric. Aux commodity RELEASED when capacity is retired EARLY
      (scrap), per unit of DISCHARGING (output-part) capacity,
      vStorageOutRetiredStock and vStorageOutRetiredNewCap. Usually
      LARGER than `pho2aout`: a plant retired before its time is still
      largely intact, so more material is recoverable. The value is per
      YEAR: it is spread over the auxiliary commodity's timeslices by
      their share of the year, so the slices add up to it.

  ncap2stg

  :   numeric. New-capacity-to-storage-level coefficient (multiplier).

- af:

  data.frame. Availability factor parameters. Unlike a technology's `af`
  (which bounds activity, a flow), the storage `stg.af.*` columns bound
  the stored LEVEL – a stock – as a fraction of the storing capacity,
  i.e. a state-of-charge range. They are not capacity factors. The
  flow-side bounds are the `inp.af.*`/`out.af.*` columns, which bound
  charge/discharge relative to the charger/discharger capacity per
  timeslice (those are the storage analogue of a technology's `af`). An
  `inp.af`/`out.af` is itself a declaration of that part, so writing one
  brings the converter into being – but it does not SIZE it. A part with
  no capacity bound, price or link behind it is sized freely by the LP,
  and a bound scaling a free capacity constrains nothing; see
  `@capacity`.

  vintage

  :   character. Vintage label selecting the variant this row applies
      to, NA for every vintage. See the `vintage` slot.

  cluster

  :   character. Cluster label selecting the variant this row applies
      to, NA for every cluster. See the `cluster` slot.

  region

  :   character. Region name to apply the parameter, NA for every
      region.

  year

  :   integer. Year of operation, NA for every year. Applies to all
      capacity operating in that year, whenever it was built. For values
      that depend on the build year, use `vintage`.

  timeslice

  :   character. Time timeslice to apply the parameter, NA for every
      timeslice.

  stg.af.lo

  :   numeric. Lower bound of the stored level as a fraction of storing
      capacity (minimum state of charge).

  stg.af.up

  :   numeric. Upper bound of the stored level as a fraction of storing
      capacity (maximum state of charge).

  stg.af.fx

  :   numeric. Fixed value of the stored-level fraction. This parameter
      overrides `stg.af.lo` and `stg.af.up`.

  inp.af.lo

  :   numeric. Lower bound of the charging (input) flow relative to
      charger capacity per timeslice.

  inp.af.up

  :   numeric. Upper bound of the charging (input) flow relative to
      charger capacity per timeslice.

  inp.af.fx

  :   numeric. Fixed value of the charging (input) flow relative to
      charger capacity per timeslice. This parameter overrides
      `inp.af.lo` and `inp.af.up`.

  out.af.lo

  :   numeric. Lower bound of the discharging (output) flow relative to
      discharger capacity per timeslice.

  out.af.up

  :   numeric. Upper bound of the discharging (output) flow relative to
      discharger capacity per timeslice.

  out.af.fx

  :   numeric. Fixed value of the discharging (output) flow relative to
      discharger capacity per timeslice. This parameter overrides
      `out.af.lo` and `out.af.up`.

- fixom:

  data.frame. Fixed operation and maintenance cost.

  vintage

  :   character. Vintage label selecting the variant this row applies
      to, NA for every vintage. See the `vintage` slot.

  cluster

  :   character. Cluster label selecting the variant this row applies
      to, NA for every cluster. See the `cluster` slot.

  region

  :   character. Region name to apply the parameter, NA for every
      region.

  year

  :   integer. Year of operation, NA for every year. All capacity
      standing in that year pays this rate, whenever it was built. For a
      rate that depends on the build year, use `vintage`.

  out.fixom

  :   numeric. Fixed operation and maintenance cost per unit of
      installed capacity of the discharging part – the power the store
      can deliver.

  inp.fixom

  :   numeric. Fixed operation and maintenance cost per unit of
      installed capacity of the charging part – the power the store can
      absorb.

  stg.fixom

  :   numeric. Fixed operation and maintenance cost per unit of
      installed capacity of the reservoir itself – the energy the store
      can hold.

- varom:

  data.frame. Variable operation and maintenance cost.

  vintage

  :   character. Vintage label selecting the variant this row applies
      to, NA for every vintage. See the `vintage` slot.

  cluster

  :   character. Cluster label selecting the variant this row applies
      to, NA for every cluster. See the `cluster` slot.

  region

  :   character. Region name to apply the parameter, NA for every
      region.

  year

  :   integer. Year of operation, NA for every year. Applies to all
      capacity operating in that year, whenever it was built. For values
      that depend on the build year, use `vintage`.

  timeslice

  :   character. Time timeslice to apply the parameter, NA for every
      timeslice.

  inp.varom

  :   numeric. Costs associated with the input commodity.

  out.varom

  :   numeric. Costs associated with the output commodity.

  stg.varom

  :   numeric. Costs associated with the storage level. A negative value
      rewards holding a charged store.

- target:

  data.frame. Soft floors on the stored level, priced. Each row is one
  tier: the level may fall below `stg.af.target` at `stg.af.cost` per
  unit short. Tiers stack – below several targets the prices add up – so
  a deeper tier with its own price makes draining dearer the further it
  goes.

  vintage

  :   character. Vintage label selecting the variant this row applies
      to, NA for every vintage. See the `vintage` slot.

  cluster

  :   character. Cluster label selecting the variant this row applies
      to, NA for every cluster. See the `cluster` slot.

  region

  :   character. Region name to apply the parameter, NA for every
      region.

  year

  :   integer. Year to apply the parameter, NA for every year.

  timeslice

  :   character. Time timeslice to apply the parameter, NA for every
      timeslice. An end-of-season target names its slice.

  tier

  :   character. Tier label; a missing or NA tier is the tier "1". Never
      a wildcard.

  stg.af.target

  :   numeric. Soft floor on the stored level as a fraction of storing
      capacity (the base of `stg.af.lo`), not an absolute level.

  stg.af.cost

  :   numeric. Cost per unit the level falls short of `stg.af.target`,
      on the same annual basis as `varom$stg.varom`. Without it the
      target has no effect.

- invcost:

  data.frame. Investment cost.

  vintage

  :   character. Vintage label selecting the variant this row applies
      to, NA for every vintage. See the `vintage` slot.

  cluster

  :   character. Cluster label selecting the variant this row applies
      to, NA for every cluster. See the `cluster` slot.

  region

  :   character. Region name to apply the parameter, NA for every
      region.

  year

  :   integer. Year of building, NA for every year. A unit pays the
      annuity of the year it was built in (the `invcost`, `wacc`,
      `payback` and `eac` columns) until the investment is recovered; a
      change in later years applies only to units built later.
      `*retcost` applies in the year of retirement. For units that
      differ by build year in other parameters too, see the `vintage`
      slot.

  out.invcost

  :   numeric. Investment cost per unit of new capacity of the
      discharging part – the power the store can deliver.

  out.wacc

  :   numeric. Cost of capital used to annuitise the discharging part –
      the power the store can deliver investment (overrides `pWacc`).

  out.payback

  :   numeric. Cost-recovery period of the discharging part – the power
      the store can deliver, in years (overrides the operational life in
      the EAC charge).

  out.eac

  :   numeric. Equivalent annual cost of the discharging part – the
      power the store can deliver, supplied directly instead of being
      annuitised from `invcost`.

  out.retcost

  :   numeric. Cost of retiring the discharging part – the power the
      store can deliver early.

  inp.invcost

  :   numeric. Investment cost per unit of new capacity of the charging
      part – the power the store can absorb.

  inp.wacc

  :   numeric. Cost of capital used to annuitise the charging part – the
      power the store can absorb investment (overrides `pWacc`).

  inp.payback

  :   numeric. Cost-recovery period of the charging part – the power the
      store can absorb, in years (overrides the operational life in the
      EAC charge).

  inp.eac

  :   numeric. Equivalent annual cost of the charging part – the power
      the store can absorb, supplied directly instead of being
      annuitised from `invcost`.

  inp.retcost

  :   numeric. Cost of retiring the charging part – the power the store
      can absorb early.

  stg.invcost

  :   numeric. Investment cost per unit of new capacity of the reservoir
      itself – the energy the store can hold.

  stg.wacc

  :   numeric. Cost of capital used to annuitise the reservoir itself –
      the energy the store can hold investment (overrides `pWacc`).

  stg.payback

  :   numeric. Cost-recovery period of the reservoir itself – the energy
      the store can hold, in years (overrides the operational life in
      the EAC charge).

  stg.eac

  :   numeric. Equivalent annual cost of the reservoir itself – the
      energy the store can hold, supplied directly instead of being
      annuitised from `invcost`.

  stg.retcost

  :   numeric. Cost of retiring the reservoir itself – the energy the
      store can hold early.

- capacity:

  data.frame. Capacity parameters of the storage technology, in three
  groups: the charger (`inp.`), the reservoir (`stg.`) and the
  discharger (`out.`). The reservoir always exists. The two converters
  do not: `vStorageInpCap` and `vStorageOutCap` exist only where the
  OBJECT declares something on that part, and the declaration may sit in
  any slot – a bound or a stock here, a cost in `@invcost` or `@fixom`,
  an `inp.af` in `@af`, an `inp.eff` in `@seff`, an aux coupling in
  `@aeff` – or be a ratio link (`inp2out`, `inp2stg`, `duration`), which
  declares both of its ends. `comm`, `unit` and `cap2act` declare
  nothing: `cap2act` is filled on every part at construction. The rule
  reads the object, not the interpolated parameters, so a declared `0`
  or `Inf` counts and `inp.invcost = 0` is a deliberately free charger.
  Only a stock, a `cap`/`ncap` bound, a price (`invcost`, `eac`,
  `fixom`) or a link SIZES a part; declared by anything else it exists
  but nothing fixes its size, so the LP sets it freely and an `af`
  scaling it constrains nothing –
  [`validate_scenario_parameters()`](https://energyRt.org/reference/validate_scenario_parameters.md)
  reports that as `unsized_part`.

  vintage

  :   character. Vintage label selecting the variant this row applies
      to, NA for every vintage. See the `vintage` slot.

  cluster

  :   character. Cluster label selecting the variant this row applies
      to, NA for every cluster. See the `cluster` slot.

  region

  :   character. Region name to apply the parameter, NA for every
      region.

  year

  :   integer. Year to apply the parameter, NA for every year.

  out.stock

  :   numeric. Existing (exogenous) capacity of the discharging part –
      the power the store can deliver, in power units.

  out.cap.lo

  :   numeric. Lower bound of the discharging part – the power the store
      can deliver capacity.

  out.cap.up

  :   numeric. Upper bound of the discharging part – the power the store
      can deliver capacity.

  out.cap.fx

  :   numeric. Fixed value of the discharging part – the power the store
      can deliver capacity. Overrides `out.cap.lo` and `out.cap.up`.

  out.ncap.lo

  :   numeric. Lower bound of the discharging part – the power the store
      can deliver new capacity per year.

  out.ncap.up

  :   numeric. Upper bound of the discharging part – the power the store
      can deliver new capacity per year.

  out.ncap.fx

  :   numeric. Fixed value of the discharging part – the power the store
      can deliver new capacity per year. Overrides `out.ncap.lo` and
      `out.ncap.up`.

  out.ret.lo

  :   numeric. Lower bound of the discharging part – the power the store
      can deliver capacity retirement per year.

  out.ret.up

  :   numeric. Upper bound of the discharging part – the power the store
      can deliver capacity retirement per year.

  out.ret.fx

  :   numeric. Fixed value of the discharging part – the power the store
      can deliver capacity retirement per year. Overrides `out.ret.lo`
      and `out.ret.up`.

  inp.stock

  :   numeric. Existing (exogenous) capacity of the charging part – the
      power the store can absorb, in power units.

  inp.cap.lo

  :   numeric. Lower bound of the charging part – the power the store
      can absorb capacity.

  inp.cap.up

  :   numeric. Upper bound of the charging part – the power the store
      can absorb capacity.

  inp.cap.fx

  :   numeric. Fixed value of the charging part – the power the store
      can absorb capacity. Overrides `inp.cap.lo` and `inp.cap.up`.

  inp.ncap.lo

  :   numeric. Lower bound of the charging part – the power the store
      can absorb new capacity per year.

  inp.ncap.up

  :   numeric. Upper bound of the charging part – the power the store
      can absorb new capacity per year.

  inp.ncap.fx

  :   numeric. Fixed value of the charging part – the power the store
      can absorb new capacity per year. Overrides `inp.ncap.lo` and
      `inp.ncap.up`.

  inp.ret.lo

  :   numeric. Lower bound of the charging part – the power the store
      can absorb capacity retirement per year.

  inp.ret.up

  :   numeric. Upper bound of the charging part – the power the store
      can absorb capacity retirement per year.

  inp.ret.fx

  :   numeric. Fixed value of the charging part – the power the store
      can absorb capacity retirement per year. Overrides `inp.ret.lo`
      and `inp.ret.up`.

  stg.stock

  :   numeric. Existing (exogenous) capacity of the reservoir itself –
      the energy the store can hold, in energy units.

  stg.cap.lo

  :   numeric. Lower bound of the reservoir itself – the energy the
      store can hold capacity.

  stg.cap.up

  :   numeric. Upper bound of the reservoir itself – the energy the
      store can hold capacity.

  stg.cap.fx

  :   numeric. Fixed value of the reservoir itself – the energy the
      store can hold capacity. Overrides `stg.cap.lo` and `stg.cap.up`.

  stg.ncap.lo

  :   numeric. Lower bound of the reservoir itself – the energy the
      store can hold new capacity per year.

  stg.ncap.up

  :   numeric. Upper bound of the reservoir itself – the energy the
      store can hold new capacity per year.

  stg.ncap.fx

  :   numeric. Fixed value of the reservoir itself – the energy the
      store can hold new capacity per year. Overrides `stg.ncap.lo` and
      `stg.ncap.up`.

  stg.ret.lo

  :   numeric. Lower bound of the reservoir itself – the energy the
      store can hold capacity retirement per year.

  stg.ret.up

  :   numeric. Upper bound of the reservoir itself – the energy the
      store can hold capacity retirement per year.

  stg.ret.fx

  :   numeric. Fixed value of the reservoir itself – the energy the
      store can hold capacity retirement per year. Overrides
      `stg.ret.lo` and `stg.ret.up`.

- cluster:

  data.frame. Declaration of the storage clusters – parallel
  sub-processes of the same storage with their own capacity,
  availability and costs. The motivating cases are site-constrained
  storage (pumped-hydro head classes, CAES caverns) and duration classes
  via a per-cluster `duration`. REQUIRED whenever another slot carries a
  `cluster` label, and authoritative: an undeclared label raises an
  error, and labels are never harvested. The share columns are different
  levers, not substitutes. `cap.share.fx` fixes the ratio of the
  variants' CAPACITIES in every year: loss tranches need it, because
  each tranche efficiency is calibrated to its place in the capacity
  stack and the flow must stay free to fill the cheapest first.
  `act.share.lo/up/fx` bounds a variant share of the family THROUGHPUT
  instead, which is what stops a clustered family collapsing to its
  cheapest member once regional borders are aggregated away. Both are
  optional; a variant with neither sizes and runs freely.

  cluster

  :   character. Cluster label. Must match the `cluster` column values
      used in the other slots.

  desc

  :   character. Human-readable description of the cluster, used in
      reports.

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

  region

  :   character. Region the cluster exists in, NA for every region.

  order

  :   integer. Optional display/ranking order; controls the order
      variants are created and reported in.

- vintage:

  data.frame. Investment window and operational life of the storage, one
  row per (vintage, region, cluster). Replaces the former `start`, `end`
  and `olife` slots. A vintage is a separately investable variant that
  keeps the characteristics of its build year for its whole life – for
  storage typically a falling capex and a rising round-trip efficiency.
  Vintages are for units that differ by build year in more than the
  investment cost: a cost that only changes over time can be given in
  `invcost` by `year`, without adding processes.

  vintage

  :   character. Vintage label, normally the build year as a string. NA
      for an un-vintaged storage.

  region

  :   character. Region name to apply the parameter, NA for every
      region.

  cluster

  :   character. Cluster label, NA for every cluster.

  start

  :   integer. The first year the storage can be installed. NA means
      unbounded (up to `end`).

  end

  :   integer. The last year the storage can be installed. NA means
      unbounded (from `start` on).

  olife

  :   numeric. Operational life of the storage in whole years,
      applicable to new investment only, default is 1. `Inf` means it
      never retires.

- duration:

  data.frame. How long the store can run at its rated output: the ratio
  of storing capacity to (dis)charging capacity, in ENERGY per POWER in
  the stored commodity's own units – PJ per GW for an ELC store, NOT
  hours. The equations multiply it by the discharging capacity with no
  conversion, so an h-hour store is `h * 0.0036` when energy is PJ and
  power GW: a 4-hour battery is `0.0144`. Renamed from `cap2stg` in
  v0.80; the old spelling is refused since v0.90. It is a BOUND on
  (storage, region, year): `duration.fx` ties energy to power,
  `duration.lo`/`duration.up` let the model choose the ratio – which
  only bites when the storing side is priced, via `@storage$invcost`.
  The bare `duration` column is the scalar shorthand and is normalised
  to `duration.fx` at construction. A one-sided range leaves the other
  side open. An empty slot does not link the two capacities; the
  reservoir then needs a size of its own – a stock, a capacity bound or
  a price (`stg.*`), or `inp2stg` – and interpolation refuses it without
  one.

  vintage

  :   character. Vintage label selecting the variant this row applies
      to, NA for every vintage.

  cluster

  :   character. Cluster label selecting the variant this row applies
      to, NA for every cluster.

  region

  :   character. Region name to apply the parameter, NA for every
      region.

  year

  :   integer. Year to apply the parameter, NA for every year.

  duration

  :   numeric. Capacity-to-storage ratio (storage duration).

  duration.lo

  :   numeric. Lower bound on the energy-to-power ratio, in energy per
      power in the stored commodity's own units (PJ/GW for an ELC
      store), not hours. See the slot description.

  duration.up

  :   numeric. Upper bound on the energy-to-power ratio, in the units of
      `duration.lo`.

  duration.fx

  :   numeric. Fixed energy-to-power ratio, in the units of
      `duration.lo`. The scalar shorthand `duration = 6` normalises to
      this.

- inp2out:

  data.frame. The charge-to-discharge capacity ratio, dimensionless: how
  big the charger is relative to the discharger. Same bound semantics as
  `duration` – `inp2out.fx` ties the two (one bidirectional inverter),
  `inp2out.lo`/`.up` let the model size them apart, and the bare
  `inp2out` column is the scalar shorthand, normalised to `.fx` at
  construction. A one-sided range leaves the other side open. An empty
  slot does not link the two capacities: a charger that is priced or
  bounded (`inp.*`) is sized on its own, and without either the charging
  is not limited by a capacity.

  vintage

  :   character. Vintage label selecting the variant this row applies
      to, NA for all.

  cluster

  :   character. Cluster label selecting the variant this row applies
      to, NA for all.

  region

  :   character. Region the row applies to, NA for all.

  year

  :   integer. Year the row applies to, NA for all.

  inp2out

  :   numeric. Scalar shorthand, normalised to `inp2out.fx`.

  inp2out.lo

  :   numeric. Lower bound on the charge-to-discharge capacity ratio.

  inp2out.up

  :   numeric. Upper bound on the charge-to-discharge capacity ratio.

  inp2out.fx

  :   numeric. Fixed charge-to-discharge capacity ratio.

- inp2stg:

  data.frame. The charging C-rate, in 1/hours: charging capacity per
  unit of storing (energy) capacity. `inp2stg.fx` ties the charger to
  the reservoir exactly, `inp2stg.lo`/`.up` bound the ratio, and the
  bare `inp2stg` column is the scalar shorthand, normalised to `.fx` at
  construction; a one-sided range opens the other side. Unlike
  `duration` and `inp2out` there is NO binding default: the constraint
  exists only where a finite bound is declared, and only for storages
  whose charging AND storing parts both carry capacity variables (priced
  or bounded). The three ratios form a triangle over the parts –
  `inp2out` = inp/out, `inp2stg` = inp/stg, `duration` = stg/out – so
  any two determine the third; `newStorage()` refuses a contradictory
  fixed triangle.

  vintage

  :   character. Vintage label selecting the variant this row applies
      to, NA for all.

  cluster

  :   character. Cluster label selecting the variant this row applies
      to, NA for all.

  region

  :   character. Region the row applies to, NA for all.

  year

  :   integer. Year the row applies to, NA for all.

  inp2stg

  :   numeric. Scalar shorthand, normalised to `inp2stg.fx`.

  inp2stg.lo

  :   numeric. Lower bound on the charging C-rate, 1/hours.

  inp2stg.up

  :   numeric. Upper bound on the charging C-rate, 1/hours.

  inp2stg.fx

  :   numeric. Fixed charging C-rate, 1/hours.

- cycle:

  character. The name of the timeframe within which the charge/discharge
  cycle closes on itself. With `"ANNUAL"` (default) the storage operates
  across parent timeframes through the whole year: the preceding
  time-timeslice of the first time-timeslice of a group is the last
  time-timeslice of the PREVIOUS group, and only the last time-timeslice
  of the year wraps round to the first. A battery on an hourly calendar
  nested under days can therefore carry energy from one day into the
  next, and seasonal storage is representable. With another timeframe
  above the storage's own, the cycle is closed within each member of
  that timeframe: the preceding time-timeslice of its first
  time-timeslice is its LAST one, so every member is an independent loop
  with no energy carried between them (hours under days under months:
  `"YDAY"` closes every day, `"MONTH"` every month). `"timeframe"`
  stands for the parent of the storage's own timeframe and `"year"` for
  the top one. A timeframe that is not above the storage's own is an
  error when the model is interpolated.

- weather:

  data.frame. Weather factors multipliers.

  vintage

  :   character. Vintage label selecting the variant this row applies
      to, NA for every vintage. See the `vintage` slot.

  cluster

  :   character. Cluster label selecting the variant this row applies
      to, NA for every cluster. See the `cluster` slot.

  weather

  :   character. Name of the weather factor to apply.

  unit

  :   character. Optional. The unit this process EXPECTS from the series
      named in `weather`, e.g. "degC". Per row, because one process may
      read a temperature from one series and a wind speed from another.
      Where this and the weather object's own `@units$wval` are both
      declared and differ, that is an error: nothing in the model
      converts between weather units, so a coefficient fitted to one
      measure and applied to another is wrong in a way no output
      reveals. Empty on either side claims nothing and is not checked.

  transform

  :   character. Optional name of a function in the weather object's
      `@misc$transform`: the factor reads the series that function
      derives from the raw one, materialised at interpolation. NA reads
      the raw series.

  stg.waf.lo

  :   numeric. Coefficient that links the weather factor with the lower
      bound of the availability factor.

  stg.waf.up

  :   numeric. Coefficient that links the weather factor with the upper
      bound of the availability factor.

  stg.waf.fx

  :   numeric. Coefficient that links the weather factor with the fixed
      value of the availability factor. This parameter overrides
      `stg.waf.lo` and `stg.waf.up`.

  inp.waf.lo

  :   numeric. Coefficient that links the weather factor with the lower
      bound of the input commodity availability factor.

  inp.waf.up

  :   numeric. Coefficient that links the weather factor with the upper
      bound of the input commodity availability factor.

  inp.waf.fx

  :   numeric. Coefficient that links the weather factor with the fixed
      value of the input commodity availability factor. This parameter
      overrides `inp.waf.lo` and `inp.waf.up`.

  out.waf.lo

  :   numeric. Coefficient that links the weather factor with the lower
      bound of the output commodity availability factor.

  out.waf.up

  :   numeric. Coefficient that links the weather factor with the upper
      bound of the output commodity availability factor.

  out.waf.fx

  :   numeric. Coefficient that links the weather factor with the fixed
      value of the output commodity availability factor. This parameter
      overrides `out.waf.lo` and `out.waf.up`.

  inp.weff

  :   numeric. Multiplying coefficient to the charging efficiency
      `seff$inp.eff`, applied with the weather series in each timeslice,
      ignored if NA.

  out.weff

  :   numeric. Multiplying coefficient to the discharging efficiency
      `seff$out.eff`, applied with the weather series in each timeslice,
      ignored if NA. Must be positive.

  stg.weff

  :   numeric. Multiplying coefficient to the storing efficiency
      `seff$stg.eff`, applied with the weather series in each timeslice,
      ignored if NA.

- optimizeRetirement:

  logical. Incidates if the retirement of the storage should be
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

  capacity

  :   character. Unit of capacity.

  activity

  :   character. Unit of the activity variable.

  currency

  :   character. Currency of the cost columns.

- misc:

  list. List of additional parameters that are not used in the model but
  can be used for reference or user-defined functions. For example,
  links to the source of the storage data, or other metadata.

- ...:

  further named slots of the class, set on the new object.

- fullYear:

  deprecated, use `cycle`: `TRUE` is `cycle = "ANNUAL"`, `FALSE` is
  `cycle = "timeframe"`.

## Value

storage object

## Details

Storage can be used in combination with other processes, such as
technologies, supply, or demand to represent complex technological
chains, demand or supply technologies with time-shift. Operation of
storage includes accumulation, storing, and release of the stored
commodity. The storing cycle operates on the ordered time-timeslices of
the commodity timeframe. The cycle is looped either on an annual basis
(last time-timeslice of a year follows the first time timeslice of the
same year) or within the parent time-frame (for example, when commodity
time-frame is "HOUR" and the parent time-frame is "DAY" then the storage
cycle will be a calendar day).

## Examples

``` r
STG1 <- newStorage(
  name = "STG1",
  desc = "Storage description",
  commodity = "electricity",
  units = list(capacity = "GW", activity = "GWh", currency = "MUSD"),
  region = "R1",
  start = data.frame(region = "R1", start = 0),
  end = data.frame(region = "R1", end = 1),
  olife = data.frame(region = "R1", olife = 20),
  startLevel = data.frame(
    # region = "R1",
    year = 2020,
    startLevel = 0.1
  ),
  seff = data.frame(
    # region = "R1",
    # year = 2020,
    # timeslice = "HOUR",
    stg.eff = 0.999,
    inp.eff = 0.9,
    out.eff = 0.9
  ),
  aeff = data.frame(
    acomm = "electricity",
    region = "R1",
    year = 2020,
    # timeslice = "HOUR",
    stg2ainp = 0.9,
    cinp2ainp = 0.1,
    cout2ainp = 0.2,
    stg2aout = 0.9,
    cinp2aout = 0.9,
    cout2aout = 0.9,
    out.cap2ainp = 0.9,
    out.cap2aout = 0.9,
    stg.ncap2ainp = 0.9,
    out.ncap2aout = 0.9,
    ncap2stg = 0.9
  ),
  af = data.frame(
    region = "R1", year = 2020, timeslice = "HOUR",
    stg.af.lo = 0.9, stg.af.up = 0.9, stg.af.fx = 0.9, inp.af.up = 0.9,
    inp.af.fx = 0.9, inp.af.lo = 0.9, out.af.up = 0.9,
    out.af.fx = 0.9, out.af.lo = 0.9
  ),
  fixom = data.frame(region = "R1", year = 2020, out.fixom = 0.9),
  varom = data.frame(
    region = "R1", year = 2020, timeslice = "HOUR",
    inp.varom = 0.9, out.varom = 0.9, stg.varom = 0.9
  ),
  invcost = data.frame(
    region = "R1", year = 2020, out.invcost = 0.9,
    out.wacc = 0.09, out.payback = 10, out.retcost = 0.9
  ),
  capacity = data.frame(
    region = "R1", year = 2020, out.stock = 0.9,
    out.cap.lo = 0.9, out.cap.up = 0.9, out.cap.fx = 0.9, out.ncap.lo = 0.9,
    out.ncap.up = 0.9, out.ncap.fx = 0.9, out.ret.lo = 0.9, out.ret.up = 0.9,
    out.ret.fx = 0.9
  ),
  duration = 1,
  cycle = "ANNUAL",
  weather = data.frame(
    weather = "sunny",
    stg.waf.lo = 0.9,
    stg.waf.up = 0.9,
    stg.waf.fx = 0.9, inp.waf.lo = 0.9,
    inp.waf.fx = 0.9, inp.waf.up = 0.9, out.waf.lo = 0.9, out.waf.fx = 0.9,
    out.waf.up = 0.9
  ),
  optimizeRetirement = FALSE,
  misc = list()
  )
```
