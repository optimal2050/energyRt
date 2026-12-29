# Create new export object

Import object to represent commodity import from the Rest of the World
(RoW).

## Usage

``` r
newImport(
  name = "",
  desc = "",
  commodity = "",
  unit = NULL,
  units = data.frame(),
  reserve = data.frame(),
  import = data.frame(),
  cluster = data.frame(),
  geoframe = character(),
  region = character(),
  weather = data.frame(),
  misc = list(),
  ...
)
```

## Arguments

- name:

  character. Name of the import object, used in sets.

- desc:

  character. Description of the import object.

- commodity:

  character. Name of the imported commodity.

- unit:

  character, the object's own measure, stored in `@units$comm`. See
  [`getUnit()`](https://energyRt.org/reference/getUnit.md).

- units:

  data.frame. Units this object is measured in, for reference and for
  carrying them with it: an object moved between models is only
  meaningful where the units agree, and nothing else in the object
  records them. Up to version 0.91 the object's own measure was a slot
  of its own, `@unit`.

  comm

  :   character. The commodity this object is counted in, e.g. "GWh" or
      "PJ". Set by the `unit =` argument of the constructor. Leave it
      empty to claim nothing: a unit is reported and cross-checked,
      never converted.

  currency

  :   character. Currency of the cost columns, optionally with a year
      (`MUSD2020`). One that disagrees with the model's own is converted
      at interpolation and reported, or refused where no conversion
      exists.

- reserve:

  data.frame. Cumulative limit over the whole model horizon, summed
  across ALL regions, years and timeslices. A data.frame (rather than
  the bare number it was before 0.85) so it can carry a `cluster` column
  and be split across price steps; without that every step would inherit
  the FULL limit and the model would quietly hold `nsteps` times the
  resource. A plain number is still accepted by the constructor and read
  as `res.up`. There is deliberately no `region` column: adding one
  would turn this into a per-region cap and LOSE the all-region total,
  which is what it means today.

  cluster

  :   character. Price step this row applies to, NA for every step.

  res.lo

  :   numeric. Lower bound on the cumulative volume.

  res.up

  :   numeric. Upper bound on the cumulative volume.

  res.fx

  :   numeric. Fixed cumulative volume. Overrides `res.lo` and `res.up`.

- import:

  data.frame. Import parameters.

  cluster

  :   character. Price step this row applies to, NA for every step. See
      the `cluster` slot.

  region

  :   character. Region name to apply the parameter; use NA to apply to
      all regions.

  year

  :   integer. Year to apply the parameter; use NA to apply to all
      years.

  timeslice

  :   character. Time timeslice to apply the parameter; use NA to apply
      to all timeslices.

  imp.lo

  :   numeric. Lower bound on the import volume.

  imp.up

  :   numeric. Upper bound on the import volume.

  imp.fx

  :   numeric. Fixed import volume, ignored if NA. This parameter
      overrides `imp.lo` and `imp.up`.

  price

  :   numeric. Price paid per unit imported.

- cluster:

  data.frame. Declaration of the object's parallel sub-objects. For
  import a cluster is a PRICE STEP of a stepped curve: its own share of
  the quantity, at its own price. A single price cannot express a curve
  – real resource grades get dearer as they are exhausted, and a real
  export market pays less as more volume is pushed into it. This slot
  declares WHAT the steps are; the per-step values live in the `cluster`
  column of the other slots. Build both with
  [`asImportCurve()`](https://energyRt.org/reference/supply-curve.md),
  which also computes the prices and checks the direction of the curve.
  REQUIRED whenever any other slot carries a `cluster` label, and
  AUTHORITATIVE: a label used in a slot but not declared here is a typo
  and an error. Labels are never harvested from the data slots – a
  misspelling would otherwise become a variant with defaults for
  everything it does not carry (no cost, no bound). LIMITATION – there
  is deliberately no `cap.share.fx` column. A capacity share ties the
  variants' capacities to fixed proportions, and this class has no
  capacity variable for the tie to act on. The column is absent rather
  than present-and-ignored, so the mistake is rejected at construction
  instead of silently doing nothing. Bound the split with
  `act.share.lo/up/fx`, which acts on the quantity this class does have,
  or fix it directly in the per-step bounds. The share columns are
  different levers, not substitutes. `cap.share.fx` fixes the ratio of
  the variants' CAPACITIES in every year: loss tranches need it, because
  each tranche efficiency is calibrated to its place in the capacity
  stack and the flow must stay free to fill the cheapest first.
  `act.share.lo/up/fx` bounds a variant share of the family THROUGHPUT
  instead, which is what stops a clustered family collapsing to its
  cheapest member once regional borders are aggregated away. Both are
  optional; a variant with neither sizes and runs freely.

  cluster

  :   character. Step label, used in the expanded object name.

  desc

  :   character. Description of the step.

  region

  :   character. Region the row applies to, NA for every region.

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

  :   integer. Fill order, 1 = the cheapest step (or, for export, the
      best paid). Without it labels sort alphabetically and "S10" would
      precede "S2".

- geoframe:

  character. Optional. The geoscale level this object's regions are
  expressed at; unset (the default) derives it from the region codes.
  See `technology@geoframe` for the full rule, including the consistency
  checks it turns on. An import DELIVERS into the model, so its level
  may not be coarser than the commodity's balance level.

- region:

  character. Regions where the import process exists. Empty (or NA)
  means every region of the model. A region named in any other slot must
  be one of these; the other slots place VALUES and never change where
  the process exists.

- weather:

  data.frame. Weather factors on the import volume. In each timeslice a
  bound of `@import` is multiplied by its factor (`wimp.*`) times the
  weather series, in each weather year of the scenario. The factor
  scales a bound, so `imp.lo`, `imp.up` or `imp.fx` must be set on the
  same side. A `wprice` column scales `price` the same way, at
  interpolation and with one weather year. The cumulative limit in
  `@reserve` is not scaled.

  cluster

  :   character. Price step this row applies to, NA for every step. See
      the `cluster` slot.

  weather

  :   character. Name of the weather factor to apply. Must match the
      name of a `weather` object in the model.

  unit

  :   character. Optional. The unit this import EXPECTS from the series
      named in `weather`. Where this and the weather object's own
      `@units$wval` are both declared and differ, that is an error.

  transform

  :   character. Optional name of a function in the weather object's
      `@misc$transform`: the factor reads the series that function
      derives from the raw one, materialised at interpolation. NA reads
      the raw series.

  wimp.lo

  :   numeric. Multiplier on the weather series that scales the lower
      bound `imp.lo`.

  wimp.up

  :   numeric. Multiplier on the weather series that scales the upper
      bound `imp.up`.

  wimp.fx

  :   numeric. Multiplier on the weather series that scales the fixed
      value `imp.fx`. This parameter overrides `wimp.lo` and `wimp.up`.

- misc:

  list. Additional information.

- ...:

  further named slots of the class, set on the new object.

## Value

import object with given specifications.

## Details

Constructor for import object.

Import object adds an "external" source of commodity to the model. The
RoW is not modeled explicitly as a region, `export` and `import` objects
define and control the exchange with the RoW. The operation is similar
to the `demand` object, but the two ideas distinguishes between internal
and external final consumption. This exchange can be exogenously defined
(`imp.fx`) or optimized by the model within the given limits (`imp.lo`,
`imp.up`). The `price` column is used to define the price of the
imported commodity. "Reserve" sets the total amount that can be imported
over the model horizon.

## Examples

``` r
IMPOIL <- newImport(
  name = "IMPOIL", # used in sets
  desc = "Oil import to the model to the RoW", # for own reference
  commodity = "OIL", # must match the commodity name in the model
  unit = "Mtoe", # for own reference
  import = data.frame(
    region = rep(c("R1", "R2"), each = 2), # import region(s)
    year = rep(c(2020, 2050)), # import years
    price = 600, # import price in MUSD/Mtoe (USD/t),
    imp.up = rep(c(1e4, 1e6), each = 2), # upper bound for import in each year
    imp.lo = rep(c(1e4, 1e5), each = 2) # lower bound for import in each year
  )
)
draw(IMPOIL)

```
