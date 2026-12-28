# An S4 class to represent technology

Technology of a technological process in the model is used to convert
input commodities into output commodities with consumption or production
of auxiliary commodities linked to other parameters or variables of the
technology. A broad set of parameters provides flexibility to model
various technological processes, including efficiency, availability,
costs, and exogenous shocks (weather factors).

## Slots

- `name`:

  character. Name of the technology, used in sets.

- `desc`:

  character. Optional description of the technology for reference.

- `input`:

  data.frame. Main commodities input. Main commodities are linked to the
  process capacity and activity. Their parameters are defined in the
  `ceff` slot.

  comm

  :   character. Name of the input commodity.

  unit

  :   character. Unit of the input commodity.

  group

  :   character. Name of input-commodities-group.

  combustion

  :   numeric. Share of the input burnt, from 0 to 1, for the emissions
      of its commodity (`emis`). Default 0: an input emits only when
      declared. Negative where the process removes the emission, as
      biomass with carbon capture does; net removal in a region needs
      the emission commodity to have `limtype = "FREE"`.

- `output`:

  data.frame. Main commodities output. Main commodities are linked to
  the process capacity and activity. Their parameters are defined in the
  `ceff` slot.

  comm

  :   character. Name of the output commodity.

  unit

  :   character. Unit of the output commodity.

  group

  :   character. Name of output-commodities-group.

- `aux`:

  data.frame. Auxilary commodities, both input and output, their
  parameters are defined in the `aeff` slot.

  acomm

  :   character. Name of the auxilary commodity.

  unit

  :   character. Unit of the auxilary commodity.

- `units`:

  data.frame. Key units of the process activity and capacity (for
  reference).

  capacity

  :   character. Unit of capacity

  use

  :   character. Unit of 'use' (grouped input) if applicable.

  activity

  :   character. Unit of activity variable of the technology.

  currency

  :   character. Currency of costs variable of the technology.

- `group`:

  data.frame. Details for commodity groups if defined in input and
  output slots (for reference).

  group

  :   character. Name of the group. Must match the group names in the
      input and output slots.

  desc

  :   character. Description of the group.

  unit

  :   character. Unit of the group.

- `cap2act`:

  numeric. Capacity to activity ratio. Default is 1. Specifies how much
  product (activity, or output commodity if identical) will be produced
  per unit of capacity.

- `geff`:

  data.frame. Input-commodity-group efficiency parameters.

  vintage

  :   character. Vintage label selecting the technology variant this row
      applies to, NA for every vintage. See the `vintage` slot.

  cluster

  :   character. Cluster label selecting the technology variant this row
      applies to, NA for every cluster. See the `cluster` slot.

  region

  :   character. Name of region to apply the parameter, NA for every
      region.

  year

  :   integer. Year of operation, NA for every year. Applies to all
      capacity operating in that year, whenever it was built. For values
      that depend on the build year, use `vintage`.

  timeslice

  :   character. Name of timeslice to apply the parameter, NA for every
      timeslice.

  group

  :   character. Name of group to apply the parameter. Required, must
      match the group names in the input and output slots.

  ginp2use

  :   numeric. Group-input-to-use coefficient, default is 1.

- `ceff`:

  data.frame. Main commodity and activity efficiency parameters.

  vintage

  :   character. Vintage label selecting the technology variant this row
      applies to, NA for every vintage. See the `vintage` slot.

  cluster

  :   character. Cluster label selecting the technology variant this row
      applies to, NA for every cluster. See the `cluster` slot.

  region

  :   character. Region name to apply the parameter, NA for every
      region.

  year

  :   integer. Year of operation, NA for every year. Applies to all
      capacity operating in that year, whenever it was built. For values
      that depend on the build year, use `vintage`.

  timeslice

  :   character. Name of timeslice to apply the parameter, NA for every
      timeslice.

  comm

  :   character. Name of commodity to apply the parameter, different
      parameters require specification either input or output commodity.

  cinp2use

  :   numeric. Commodity-input-to-use coefficient, default is 1.

  use2cact

  :   numeric. Use-to-commodity-activity coefficient, default is 1.

  cact2cout

  :   numeric. Commodity-activity-to-commodity-output coefficient,
      default is 1.

  cinp2ginp

  :   numeric. Commodity-input-to-group-input coefficient, default is 1.

  grp.share.lo

  :   numeric. Lower bound on a share of commodity within a group,
      default is 0.

  grp.share.up

  :   numeric. Upper bound on a share of commodity within a group,
      default is 1.

  grp.share.fx

  :   numeric. Fixed share of commodity within a group, ignored if NA.
      This parameter overrides `grp.share.lo` and `grp.share.up`.

  afc.lo

  :   numeric. Lower bound on the per-commodity availability factor:
      bounds this commodity's input or output flow relative to installed
      capacity (times `cap2act`), the commodity-level analogue of
      `af.lo`. Ignored if NA.

  afc.up

  :   numeric. Upper bound on the per-commodity availability factor:
      bounds this commodity's input or output flow relative to installed
      capacity (times `cap2act`), the commodity-level analogue of
      `af.up`. Ignored if NA.

  afc.fx

  :   numeric. Fixed per-commodity availability factor, ignored if NA.
      This parameter overrides `afc.lo` and `afc.up`.

- `aeff`:

  data.frame. Parameters linking main commodities, activities, and
  capacities to auxiliary commodities. Rows can be assigned to a single
  variant via the `vintage` and/or `cluster` key columns; each variant
  then carries only its own couplings (e.g. one land-pool input per
  cluster), and the auxiliary membership maps are built from these
  coefficient rows alone.

  vintage

  :   character. Vintage label selecting the technology variant this row
      applies to, NA for every vintage. See the `vintage` slot.

  cluster

  :   character. Cluster label selecting the technology variant this row
      applies to, NA for every cluster. See the `cluster` slot.

  region

  :   character. Region name to apply the parameter, NA for every
      region.

  year

  :   integer. Year to apply the parameter, NA for every year.

  timeslice

  :   character. Name of timeslice to apply the parameter, NA for every
      timeslice.

  acomm

  :   character. Name of auxilary commodity to apply the parameter.

  comm

  :   character. Main commodity a `cinp2*` / `cout2*` coefficient refers
      to (an input or an output of the technology).

  cinp2ainp

  :   numeric. Main-commodity-input-to-auxilary-commodity-input
      coefficient, ignored if NA.

  cinp2aout

  :   numeric. Main-commodity-input-to-auxilary-commodity-output
      coefficient, ignored if NA.

  cout2ainp

  :   numeric. Main-commodity-output-to-auxilary-commodity-input
      coefficient, ignored if NA.

  cout2aout

  :   numeric. Main-commodity-output-to-auxilary-commodity-output
      coefficient, ignored if NA.

  act2ainp

  :   numeric. Technology-activity-to-auxilary-commodity-input
      coefficient, ignored if NA.

  act2aout

  :   numeric. Technology-activity-to-auxilary-commodity-output
      coefficient, ignored if NA.

  cap2ainp

  :   numeric. Technology-capacity-to-auxilary-commodity-input
      coefficient, ignored if NA.

  cap2aout

  :   numeric. Technology-capacity-to-auxilary-commodity-output
      coefficient, ignored if NA.

  ncap2ainp

  :   numeric. Aux commodity consumed per unit of NEW capacity – a
      one-time charge at construction (materials, embodied energy),
      ignored if NA. The value is per YEAR: it is spread over the
      auxiliary commodity's timeslices by their share of the year, so
      the slices add up to it.

  ncap2aout

  :   numeric. Technology-new-capacity-to-auxilary-commodity-output
      coefficient, ignored if NA.

  pho2ainp

  :   numeric. Aux commodity CONSUMED when capacity reaches the END OF
      ITS LIFE (demolition energy, labour). Multiplies the per-year
      phase-out FLOW, so the charge lands ONCE – in the milestone where
      the capacity disappears – not every year it stood. The value is
      per YEAR: it is spread over the auxiliary commodity's timeslices
      by their share of the year, so the slices add up to it.

  pho2aout

  :   numeric. Aux commodity RELEASED when capacity reaches the END OF
      ITS LIFE (demolition waste, recovered material). Fires even when
      `optimizeRetirement` is FALSE, which is the usual case. The value
      is per YEAR: it is spread over the auxiliary commodity's
      timeslices by their share of the year, so the slices add up to it.

  ret2ainp

  :   numeric. Aux commodity CONSUMED when capacity is retired EARLY.
      Separate from `pho2ainp` because the two differ physically:
      scrapping an intact plant is not the same job as demolishing a
      worn-out one. The value is per YEAR: it is spread over the
      auxiliary commodity's timeslices by their share of the year, so
      the slices add up to it.

  ret2aout

  :   numeric. Aux commodity RELEASED when capacity is retired EARLY
      (scrap). Usually LARGER than `pho2aout`: a plant retired before
      its time is still largely intact, so more material is recoverable.
      The value is per YEAR: it is spread over the auxiliary commodity's
      timeslices by their share of the year, so the slices add up to it.

- `af`:

  data.frame. Timeslice-level availability factor parameters, bounding
  activity in each timeslice relative to installed capacity. `af.up` is
  the maximum capacity factor per timeslice; `af.lo` is a must-run
  floor. See `afs` for timeframe-level (e.g. annual) bounds and
  `ceff$afc.*` for per-commodity bounds.

  vintage

  :   character. Vintage label selecting the technology variant this row
      applies to, NA for every vintage. See the `vintage` slot.

  cluster

  :   character. Cluster label selecting the technology variant this row
      applies to, NA for every cluster. See the `cluster` slot.

  region

  :   character. Region name to apply the parameter, NA for every
      region.

  year

  :   integer. Year of operation, NA for every year. Applies to all
      capacity operating in that year, whenever it was built. For values
      that depend on the build year, use `vintage`.

  timeslice

  :   character. Name of timeslice to apply the parameter, NA for every
      timeslice.

  af.lo

  :   numeric. Lower bound on the availability factor, default is 0.

  af.up

  :   numeric. Upper bound on the availability factor, default is 1.

  af.fx

  :   numeric. Fixed availability factor, ignored if NA. This parameter
      overrides `af.lo` and `af.up`.

  rampup

  :   numeric. Time to ramp from zero to full output, in hours, ignored
      if NA. The activity rate may rise by capacity x (hours of one
      step) / `rampup` from one timeslice to the next.

  rampdown

  :   numeric. Time to ramp from full output to zero, in hours, ignored
      if NA. The activity rate may fall by capacity x (hours of one
      step) / `rampdown` from one timeslice to the next.

- `afs`:

  data.frame. Timeframe-level availability factor constraints, bounding
  activity summed over all child timeslices of the named timeslice
  relative to installed capacity. With `timeslice = "ANNUAL"` this is
  the annual capacity-factor bound, e.g. `afs.lo = 0.4` requires at
  least 40% annual utilization. Unlike `af`, `afs` rows are not
  disaggregated to finer timeslices; they always constrain the sum over
  the given timeframe.

  vintage

  :   character. Vintage label selecting the technology variant this row
      applies to, NA for every vintage. See the `vintage` slot.

  cluster

  :   character. Cluster label selecting the technology variant this row
      applies to, NA for every cluster. See the `cluster` slot.

  region

  :   character. Region name to apply the parameter, NA for every
      region.

  year

  :   integer. Year of operation, NA for every year. Applies to all
      capacity operating in that year, whenever it was built. For values
      that depend on the build year, use `vintage`.

  timeslice

  :   character. Name of timeslice to apply the parameter, required.

  afs.lo

  :   numeric. Lower bound on the availability factor for the timeframe,
      default is 0.

  afs.up

  :   numeric. Upper bound on the availability factor for the timeframe,
      default is `Inf` (unbounded), in contrast to `af.up` which
      defaults to 1.

  afs.fx

  :   numeric. Fixed availability factor for the timeframe, ignored if
      NA. This parameter overrides `afs.lo` and `afs.up`.

- `weather`:

  data.frame. Parameters linking `weather factors` (external shocks
  specified by `weather` class) to the availability parameters `af`,
  `afs`, and `afc`.

  vintage

  :   character. Vintage label selecting the technology variant this row
      applies to, NA for every vintage. See the `vintage` slot.

  cluster

  :   character. Cluster label selecting the technology variant this row
      applies to, NA for every cluster. See the `cluster` slot.

  weather

  :   character. Name of the applied weather factor, required, must
      match the weather factor names in a `weather` class in the model.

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

  comm

  :   character. Name of the commodity with specified `afc.*` to be
      affected by the weather factor, required if `afc.*` parameters are
      specified.

  group

  :   character. Name of the input group whose `geff$ginp2use` is
      multiplied by `wginp2use`.

  wafc.lo

  :   numeric. Multiplying coefficient to the lower bound on the
      commodity availability parameter `afc.lo`, ignored if NA.

  wafc.up

  :   numeric. Multiplying coefficient to the upper bound on the
      commodity availability parameter `afc.up`, ignored if NA.

  wafc.fx

  :   numeric. Multiplying coefficient to the fixed value of the
      commodity availability parameter `afc.fx`, ignored if NA. This
      parameter overrides `wafc.lo` and `wafc.up`.

  waf.lo

  :   numeric. Multiplying coefficient to the lower bound on the
      availability factor parameter `af.lo`, ignored if NA.

  waf.up

  :   numeric. Multiplying coefficient to the upper bound on the
      availability factor parameter `af.up`, ignored if NA.

  waf.fx

  :   numeric. Multiplying coefficient to the fixed value on the
      availability factor parameter `af.fx`, ignored if NA. This
      parameter overrides `waf.lo` and `waf.up`.

  wafs.up

  :   numeric. Multiplying coefficient to the upper bound on the
      availability factor parameter `afs.up`, ignored if NA.

  wafs.lo

  :   numeric. Multiplying coefficient to the lower bound on the
      availability factor parameter `afs.lo`, ignored if NA.

  wafs.fx

  :   numeric. Multiplying coefficient to the fixed value on the
      availability factor parameter `afs.fx`, ignored if NA. This
      parameter overrides `wafs.lo` and `wafs.up`.

  wcinp2use

  :   numeric. Multiplying coefficient to the input-to-use efficiency
      `ceff$cinp2use` of the commodity in `comm`, applied with the
      weather series in each timeslice, ignored if NA.

  wuse2cact

  :   numeric. Multiplying coefficient to the use-to-activity efficiency
      `ceff$use2cact` of the commodity in `comm`, applied with the
      weather series in each timeslice, ignored if NA. Must be positive.

  wcact2cout

  :   numeric. Multiplying coefficient to the activity-to-output
      efficiency `ceff$cact2cout` of the commodity in `comm`, applied
      with the weather series in each timeslice, ignored if NA. Must be
      positive.

  wcinp2ginp

  :   numeric. Multiplying coefficient to the input-to-group-input
      efficiency `ceff$cinp2ginp` of the commodity in `comm`, applied
      with the weather series in each timeslice, ignored if NA.

  wginp2use

  :   numeric. Multiplying coefficient to the group-input-to-use
      efficiency `geff$ginp2use` of the group in `group`, applied with
      the weather series in each timeslice, ignored if NA.

- `fixom`:

  data.frame. Fixed operational and maintenance cost (per unit of
  capacity a year).

  vintage

  :   character. Vintage label selecting the technology variant this row
      applies to, NA for every vintage. See the `vintage` slot.

  cluster

  :   character. Cluster label selecting the technology variant this row
      applies to, NA for every cluster. See the `cluster` slot.

  region

  :   character. Region name to apply the parameter, NA for every
      region.

  year

  :   integer. Year of operation, NA for every year. All capacity
      standing in that year pays this rate, whenever it was built. For a
      rate that depends on the build year, use `vintage`.

  fixom

  :   numeric. Fixed operational and maintenance cost, default is 0.

- `varom`:

  data.frame. Variable operational and maintenance cost (per unit of
  activity or commodity).

  vintage

  :   character. Vintage label selecting the technology variant this row
      applies to, NA for every vintage. See the `vintage` slot.

  cluster

  :   character. Cluster label selecting the technology variant this row
      applies to, NA for every cluster. See the `cluster` slot.

  region

  :   character. Region name to apply the parameter, NA for every
      region.

  year

  :   integer. Year of operation, NA for every year. Applies to all
      capacity operating in that year, whenever it was built. For values
      that depend on the build year, use `vintage`.

  timeslice

  :   character. Name of the time-timeslice or (grand-)parent timeframe
      to apply the parameter, NA for every time-timeslice of the
      technology timeframe.

  varom

  :   numeric. Variable operational and maintenance cost per unit of
      activity, default is 0.

  comm

  :   character. Name of the commodity for which the parameter will be
      applied, required for `cvarom` parameter.

  cvarom

  :   numeric. Variable operational and maintenance cost per unit of
      commodity, default is 0.

  acomm

  :   character. Name of the auxilary commodity for which the `avarom`
      will be applied, required for `avarom` parameter.

  avarom

  :   numeric. Variable operational and maintenance cost per unit of
      auxilary commodity, default is 0.

- `invcost`:

  data.frame. Total overnight investment costs of the project (per unit
  of capacity).

  vintage

  :   character. Vintage label selecting the technology variant this row
      applies to, NA for every vintage. See the `vintage` slot.

  cluster

  :   character. Cluster label selecting the technology variant this row
      applies to, NA for every cluster. See the `cluster` slot.

  region

  :   character. Region name to apply the parameter, NA for every
      region.

  year

  :   integer. Year of building, NA for every year. A unit pays the
      annuity of the year it was built in (`invcost`, `wacc`, `payback`,
      `eac`) until the investment is recovered; a change in later years
      applies only to units built later. `retcost` applies in the year
      of retirement. For units that differ by build year in other
      parameters too, see the `vintage` slot.

  invcost

  :   numeric. Total overnight investment costs of the project (per unit
      of capacity), default is 0.

  wacc

  :   numeric. Weighted average cost of capital used to annuitise
      `invcost` for this technology. Overrides the model-wide `wacc`
      (see the model `discount` argument). The social discount rate is
      never used here.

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

  :   numeric. Costs of early retirement of the technology, default is
      0.

- `cluster`:

  data.frame. Declaration of the technology's clusters. A cluster is a
  parallel sub-process of the same technology – a resource class,
  geography or fleet type – with its own capacity, availability and
  costs. This slot declares WHAT the clusters are and WHERE they exist;
  the per-cluster values live in the `cluster` column of the
  variant-varying slots (`capacity`, `invcost`, `afs`, `weather`, ...),
  exactly as `group` declares input groups whose data lives in
  `input$group`. REQUIRED whenever those columns carry a label, and
  authoritative – a label used in a slot but not declared here raises an
  error instead of silently creating an extra technology with default
  (often unbounded) parameters. The share columns are different levers,
  not substitutes. `cap.share.fx` fixes the ratio of the variants'
  CAPACITIES in every year: loss tranches need it, because each tranche
  efficiency is calibrated to its place in the capacity stack and the
  flow must stay free to fill the cheapest first. `act.share.lo/up/fx`
  bounds a variant share of the family THROUGHPUT instead, which is what
  stops a clustered family collapsing to its cheapest member once
  regional borders are aggregated away. Both are optional; a variant
  with neither sizes and runs freely.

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
      Several rows restrict a cluster to several regions.

  order

  :   integer. Optional display/ranking order (e.g. best to worst
      resource class); controls the order variants are created and
      reported in.

- `vintage`:

  data.frame. Investment window and operational life of the technology,
  one row per (vintage, region, cluster). Replaces the former `start`,
  `end` and `olife` slots. A vintage is a separately investable variant
  of the technology that keeps the characteristics of its build year for
  its whole life; a cluster is a parallel sub-process (resource class,
  geography, fleet type) with its own capacity, availability and costs.
  Vintages are for units that differ by build year in more than the
  investment cost: a cost that only changes over time can be given in
  `invcost` by `year`, without adding processes.

  vintage

  :   character. Vintage label, normally the build year as a string. NA
      for an un-vintaged technology (a single variant).

  region

  :   character. Region name to apply the parameter, NA for every
      region.

  cluster

  :   character. Cluster label, NA for every cluster.

  start

  :   integer. The first year the technology can be installed. NA means
      unbounded (all horizon years up to `end`); windows are
      user-defined and may overlap across vintages.

  end

  :   integer. The last year the technology can be installed. NA means
      unbounded (all horizon years from `start` on).

  olife

  :   numeric. Operational life of the technology if installed during
      optimization, in whole years, default is 1. `Inf` means it never
      retires.

- `capacity`:

  data.frame. Capacity of the installed technology (in units of
  capacity).

  vintage

  :   character. Vintage label selecting the technology variant this row
      applies to, NA for every vintage. See the `vintage` slot.

  cluster

  :   character. Cluster label selecting the technology variant this row
      applies to, NA for every cluster. See the `cluster` slot.

  region

  :   character. Region name to apply the parameter, NA for every
      region.

  year

  :   integer. Year to apply the parameter, required, values between
      specified years will be interpolated.

  stock

  :   numeric. Predefined capacity of the technology in units of
      capacity, default is 0. This parameter also defines the exogenous
      capacity retirement (age-based), or exogenous capacity additions,
      not optimized by the model, and not included in investment costs.

  cap.lo

  :   numeric. Lower bound on the total capacity (preexisting stock and
      new installations), ignored if NA.

  cap.up

  :   numeric. Upper bound on the total capacity (preexisting stock and
      new installations), ignored if NA.

  cap.fx

  :   numeric. Fixed total capacity (preexisting stock and new
      installations), ignored if NA. This parameter overrides `cap.lo`
      and `cap.up`.

  ncap.lo

  :   numeric. Lower bound on the new capacity (new installations) per
      year, ignored if NA.

  ncap.up

  :   numeric. Upper bound on the new capacity (new installations) per
      year, ignored if NA.

  ncap.fx

  :   numeric. Fixed new capacity (new installations) per year, ignored
      if NA. This parameter overrides `ncap.lo` and `ncap.up`.

  ret.lo

  :   numeric. Lower bound on the capacity retirement (age-based) per
      year, ignored if NA.

  ret.up

  :   numeric. Upper bound on the capacity retirement (age-based) per
      year, ignored if NA.

  ret.fx

  :   numeric. Fixed capacity retirement (age-based) per year, ignored
      if NA. This parameter overrides `ret.lo` and `ret.up`.

- `optimizeRetirement`:

  logical. Incidates if the retirement of the technology should be
  optimized. Also requires the same parameter in the `model` or
  `scenario` class to be set to TRUE to be effective.

- `fullYear`:

  logical. Indicates if the technology operates on a full-year basis,
  i.e. where its timeslice cycle closes. Currently it affects RAMPING
  only (`ramp` slot): with TRUE (default) the preceding timeslice of the
  first timeslice of a group is the last timeslice of the previous
  group; with FALSE each parent timeframe is an independent loop. A
  technology without ramping constraints is unaffected. See the
  `storage` class, where the same flag governs the state-of-charge
  balance.

- `timeframe`:

  character. Name of timeframe level the technology is operating. By
  default, the lowest level of timeframe of commodities used in the
  technology is applied.

- `geoframe`:

  character. Optional. The geoscale level this object's regions are
  expressed at (e.g. "nation", "zone"). Unset (the default) DERIVES the
  level from the region codes themselves – the finest level any of them
  belongs to – which is what every model written before this slot
  existed relies on. Declared, it names the level, makes that level's
  own regions the object's default scope, and `region` may then narrow
  it; every code in `region` and in the data slots must be a member of
  the level, or it is an error rather than a silent reinterpretation. It
  adds those checks and that one default, never new behaviour: it does
  not aggregate, does not distribute, and does not by itself make a
  coarse process legal. The rule it makes checkable is that an object
  may be coarser than the commodities it CONSUMES, never than those it
  produces or stores – the balance layer rolls finer regions up into
  coarser ones and never splits a coarse quantity among children. So a
  technology at "nation" may burn a state-level fuel, but may not
  produce a state-level commodity. Requires a geoscale on the model
  config. Distinct from `commodity@geoframe`, which names the level a
  commodity is BALANCED at, and from `summand@geoframe`, which restricts
  the region dimension a constraint term is summed over.

- `region`:

  character. Vector of regions where the technology exists or can be
  installed. Optional. If not specified, the technology is applied to
  all regions. A region coarser than the finest geoscale level is
  allowed, and makes the object operate at that coarser cell: its
  capacity, activity and output live there, while an INPUT balanced at a
  finer level is drawn from the cells beneath it and summed. A commodity
  the object PRODUCES, an auxiliary one included, or STORES may never be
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
  removes activity variables and equation rows. If specified, must
  include all regions used in other slots.

- `defVal`:

  data.frame. Optional per-object override of a parameter's DEFAULT,
  keyed by the short column name the value is written under –
  `defVal$af.up <- 1` on a technology, `defVal$wval <- 3` on a weather
  series. Empty by default, and one column per override. A parameter
  name also works and is resolved (`pTechAf.up`, or `pTechAf` for both
  bounds). A key that names no column or parameter of this class is an
  error, not a silent no-op. This is the last of three layers: the
  catalogue (`data-raw/parameters.yml`), then `config@defVal`, then
  this; a value equal to what the layer before it says records nothing.

- `interpolation`:

  data.frame. Optional per-object override of a parameter's
  INTERPOLATION RULE, keyed exactly as `defVal` above:
  `interpolation$af.up <- "inter"`. Any accepted spelling of a rule
  works and is normalised, so `bwd.mid.fwd` is `back.inter.forw`. The
  override applies to THIS object's rows only: every other object of the
  class keeps the rule the catalogue or `config` gives it.

- `misc`:

  list. List of additional parameters that are not used in the model but
  can be used for reference or user-defined functions. For example,
  links to the source of the technology data, or other metadata. Two
  names are conventional: `misc$image`, a path or URL to an illustration
  used in reports (the `image` scalar of a techspec YAML file lands
  here), and `misc$icon`, a path or URL to a small icon.
