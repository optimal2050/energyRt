# Create new demand object

Create new demand object

Update data in a demand object

## Usage

``` r
newDemand(
  name = "",
  desc = character(),
  commodity = character(),
  unit = character(),
  growth_unit = character(),
  units = data.frame(),
  demand = data.frame(),
  growth = data.frame(),
  cluster = data.frame(),
  geoframe = character(),
  region = character(),
  misc = list(),
  ...
)

# S4 method for class 'demand'
update(object, ...)
```

## Arguments

- name:

  character. Name of the demand.

- desc:

  character. Optional description of the demand for reference.

- commodity:

  character. Name of the commodity for which the demand will be
  specified.

- unit:

  character, the object's own measure, stored in `@units$comm`. See
  [`getUnit()`](https://energyRt.org/reference/getUnit.md).

- growth_unit:

  character, the measure of `@growth$growth`, stored in `@units$growth`.
  Give it when `@demand` holds a dimensionless shape and the factor
  carries the quantity; leave it empty when `@demand` is already in the
  commodity's unit and the factor is a plain multiplier.

- units:

  data.frame. Units this object is measured in, for reference and for
  carrying them with it: an object moved between models is only
  meaningful where the units agree, and nothing else in the object
  records them. Up to version 0.91 the object's own measure was a slot
  of its own, `@unit`.

  comm

  : character. The commodity this object is counted in, e.g. "GWh" or
    "PJ". Set by the `unit =` argument of the constructor. Leave it
    empty to claim nothing: a unit is reported and cross-checked, never
    converted.

  growth

  : character. The measure of `@growth$growth`, set by the
    `growth_unit =` argument. Empty where the factor is a plain
    multiplier and `@demand` already carries the commodity's unit; the
    commodity's unit where `@demand` holds a dimensionless shape and the
    factor carries the quantity. Exactly one of the two sides claims the
    unit, so that their product is the commodity: claiming it on both is
    refused, and on neither leaves the demand with no measure.

  currency

  : character. Currency of the cost columns, optionally with a year
    (`MUSD2020`). One that disagrees with the model's own is converted
    at interpolation and reported, or refused where no conversion
    exists.

- demand:

  data.frame. Specification of the demand.

  region

  : character. Name of region for the demand value. NA for every region.

  year

  : integer. Year of the demand. NA for every year.

  timeslice

  : character. Name of the timeslice for the demand value. NA for every
    timeslice.

  demand

  : numeric. Value of the demand.

  cluster

  : character. Cluster label of the row (see `@cluster`), NA for the
    whole demand.

- growth:

  data.frame. A multiplier on `@demand`, by year and region – the
  sibling of `@cluster` on the YEAR axis, where that slot scales on the
  region axis. The base shape is the rows with no year, else the
  earliest year declared. The factor is INTERPOLATED onto every
  milestone by the rule `pDemand` itself carries, `back.inter.forth`:
  linear between the years declared here and constant beyond them.
  Declaring 1.1 at 2030 and 1.5 at 2050 therefore gives 1.3 at 2040
  without 2040 being named, and a factor at a single year applies to the
  whole horizon. Where the slot says nothing about a key the factor is 1
  – no scaling. That default is structural rather than a catalogue
  `defVal`, since the column owns no parameter of its own. `@units` says
  which side carries the measure, and the two readings are the reason
  the slot exists. With `units$comm` set and `units$growth` empty,
  `@demand` is already in the commodity's unit and the factor is a plain
  multiplier – a growth path, 1.0 then 1.1 then 1.3. With `units$growth`
  set and `units$comm` empty, `@demand` is a dimensionless shape and the
  factor carries the quantity – a level path, 100 then 110 then 130 GWh,
  where the name `growth` is a misnomer worth remembering. Exactly one
  side claims the unit, so their product is the commodity. LIMITATION –
  no `timeslice` column, and one that is given is an ERROR rather than a
  warning: the slot scales a level and does not re-shape a year. A
  profile that changes with the year is a second `@demand` table, not a
  factor. The factor is R-SIDE ONLY: it is multiplied into `pDemand`
  before the model is written, so no backend sees it and the matrix is
  the same as if the product had been declared by hand.

  cluster

  : character. Cluster the factor applies to (see `@cluster`), NA for
    all of them.

  region

  : character. Region the factor applies to. NA for every region.

  year

  : integer. Year the factor applies to. The years named here are the
    anchors the demand is emitted at; the interpolation rule fills
    between.

  growth

  : numeric. The multiplier, in the unit `@units$growth` declares.
    Dimensionless where `@demand` carries the commodity's unit.

- cluster:

  data.frame. Declaration of the demand's parallel parts. REQUIRED
  whenever `demand` carries a `cluster` label, and authoritative: labels
  are never harvested from the data slot. For demand a cluster is a
  SUB-REGIONAL SHARE: the object carries one total, declared at a coarse
  region, and each cluster takes a fixed fraction of it in one finer
  region. Variant expansion mints one `dem` set member per cluster and
  `pDemand` is indexed by `dem`, so `eqDemInp` sums the parts back – the
  coarse figure is the AGGREGATE of its children and stays the number
  you edit. LIMITATION – only `dem.share.fx`, deliberately. A `lo`/`up`
  split would need the LP to CHOOSE where load sits inside the region,
  and nothing indexed by `dem` is a variable for such a bound to act on:
  `pDemand` sits on the right-hand side of an equality. There is no
  `cap.share.fx` either (a demand has no capacity) and no `act.share.*`
  (same reason – no variable per demand object). Shares are fractions of
  THIS object's total and must sum to 1, so one demand object is one
  coarse region. Several zones are several demand objects, the same way
  one [`lossTranches()`](https://energyRt.org/reference/lossTranches.md)
  object is one line. Note the commodity's own `@geoframe` is a
  different question: a commodity balanced at the coarse level cannot
  read region-level demand at all, and declaring both is refused. Split
  the demand when the commodity stays at the finer level.

  cluster

  : character. Cluster label, referenced by the `cluster` column of
    `@demand`.

  desc

  : character. Optional description of the share.

  region

  : character. The finer region this share lands in. Required – it is
    where the share of the demand goes.

  dem.share.fx

  : numeric. This cluster's fixed fraction of the object's total demand.
    Must be positive, and the shares of one object must sum to 1.

  order

  : integer. Optional ordering for reporting. Without it labels sort
    alphabetically and "R10" would precede "R2".

- geoframe:

  character. Optional. The geoscale level this object's regions are
  expressed at; unset (the default) derives it from the region codes.
  See `technology@geoframe` for the full rule, including the consistency
  checks it turns on. A demand CONSUMES, so it may sit at a coarser
  level than the commodity it takes.

- region:

  character. Optional name of region to narrow the specification of the
  demand in the case of used NAs. Error will be returned if specified
  regions in `@demand` are not mensioned in the `@region` slot (if the
  slot is not empty).

- misc:

  list. Optional list of additional information.

- ...:

  further named slots of the class – set on the new object by
  `newDemand()`, replacing the current values in
  [`update()`](https://energyRt.org/reference/update.md).

- object:

  demand object

## Value

demand object with given specifications.

## Examples

``` r
DSTEEL <- newDemand(
 name = "DSTEEL",
 desc = "Steel demand",
 commodity = "STEEL",
 unit = "Mt",
 demand = data.frame(
    region = "TOPIA", # NA for every region
    year = c(2020, 2030, 2050),
    timeslice = "ANNUAL",
    demand = c(100, 200, 300)
 ),
 region = "TOPIA", # optional, to narrow the specification of the demand
 )
 class(DSTEEL)
#> [1] "demand"
#> attr(,"package")
#> [1] "energyRt"
 draw(DSTEEL)

```
