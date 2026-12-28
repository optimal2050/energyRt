# Create new commodity object

Create new commodity object

## Usage

``` r
newCommodity(
  name = "",
  desc = "",
  limtype = "LO",
  timeframe = character(),
  geoframe = character(),
  unit = character(),
  units = data.frame(),
  cluster = data.frame(),
  agg = data.frame(),
  emis = data.frame(),
  property = data.frame(),
  misc = list(),
  image = NULL,
  icon = NULL
)
```

## Arguments

- name:

  character. Name of the commodity.

- desc:

  character. Optional description of the commodity for reference.

- limtype:

  factor or character. The limit type of the commodity in balance
  equation, "LO", "UP", "FX" or "FREE". "LO" by default, meaning that
  the level of commodity in the model is restricted with the lower
  bound, excess is allowed. "UP" means that the level of commodity
  cannot exceed the upper bound. "FX" means that total commudity supply
  and demand are equal, no excess or deficit is allowed. "FREE" sets no
  limit: the balance is reported and may take either sign, as net
  emissions of CO2 do when a process removes it.

- timeframe:

  character. The default time-frame this commodity operates in the
  model. The lowest timeframe in the model is used by default.

- geoframe:

  character. The geoscale level at which this commodity is balanced –
  the spatial counterpart of `timeframe`. The finest level in the model
  is used by default, reproducing the flat, single-level behaviour.
  Naming a coarser level (e.g. balancing steel nationally while
  electricity stays state-level) asserts free, unlimited transport of
  the commodity within that level, so it suits goods with a genuinely
  integrated market and never a network-constrained carrier such as
  electricity. The coarse balance is the plain SUM of its children:
  regional quantities are extensive, so no weighting is applied.
  Requires a geoscale on the model config whose geoframes NEST –
  adjacent levels must refine one another, or a region would be counted
  into two parents. Supported by all back-ends.

- unit:

  character, the object's own measure, stored in `@units$comm`. See
  [`getUnit()`](https://energyRt.org/reference/getUnit.md).

- units:

  data.frame. Units this object is measured in, for reference and for
  carrying them with it: an object moved between models is only
  meaningful where the units agree, and nothing else in the object
  records them. Up to version 0.91 the object's own measure was a slot
  of its own, `@unit`.

- cluster:

  data.frame. Declaration of the commodity's parallel grades. For a
  commodity a cluster is a RESOURCE TIER: the same substance in grades
  that must NOT pool, so tier-3 land cannot serve a tier-1 plant. Tiers
  exist because the commodity balance is keyed on
  `(comm, region, year, timeslice)` and carries no cluster – every
  producer of one commodity name writes into the same cell. Declaring
  tiers here expands the object into one commodity per tier (`LAND` tier
  `T3` -\> `LAND_CLT3`), each with its own balance, and a reference from
  a clustered process resolves BY CLUSTER NAME. A commodity with no
  clusters is shared as before, which is why `ELC` needs no flag. Tiers
  may differ in DATA, not only in name: `emis`, `agg` and `property`
  carry a `cluster` column, so coal grades can differ in carbon content
  and heat value. A row with no cluster is shared by every tier, as
  elsewhere. Declared labels are authoritative – a label used in a data
  slot but absent from this declaration is a typo and an error. The
  declaration is REQUIRED whenever a data slot carries a label: labels
  are never harvested. There is deliberately no `region` column: a
  commodity has no `region` slot (only `geoframe`), and which tiers
  exist in a region follows from the processes that reference them.

  cluster

  :   character. Tier label, used in the expanded commodity name.

  desc

  :   character. Description of the tier.

  order

  :   integer. Reporting order, 1 = the best tier. Without it labels
      sort alphabetically and "T10" would precede "T2".

- agg:

  data.frame. Makes this commodity a weighted sum of others, a total to
  report, tax or limit (greenhouse gases in CO2 equivalent). Its output
  is the sum of `agg` times the output of each member: all that is
  produced or emitted, before any of it is captured or used. The members
  keep their own balances, and using the aggregate takes nothing from
  them. The `timeframe` and the `geoframe` must be those of the coarsest
  member, or coarser: the aggregate is computed at its own level, from
  the totals of the members there.

  cluster

  :   character. Tier this row applies to, NA for every tier. See the
      `cluster` slot: grades of one commodity differ in exactly this
      kind of data (carbon content, heat value), so a row may be shared
      or per tier.

  comm

  :   character. Name of a commodity being aggregated.

  unit

  :   character. Unit of the aggregation coefficient, as a RATE: THIS
      commodity's unit over the member's, e.g. "kt/t". Members may each
      be in a different measure (H2 in kg or GWh, CH4 in PJ, NO3 in t),
      so the denominator varies by row while the numerator must agree
      with this commodity's `@units$comm`. Reported as declared; nothing
      is converted.

  agg

  :   numeric. weight of the commodity in the aggregation, must be set
      for all aggregated commodities.

- emis:

  data.frame. Emissions factors related to the commodity consumption (if
  "combustion" parameter of a technology which consumes the commodity is
  \> 0). The emission is released where and when the fuel is burnt, so
  its own `timeframe` and `geoframe` must be those of the process, or
  coarser.

  cluster

  :   character. Tier this row applies to, NA for every tier. See the
      `cluster` slot: grades of one commodity differ in exactly this
      kind of data (carbon content, heat value), so a row may be shared
      or per tier.

  comm

  :   character. Name of the emitted commodity.

  unit

  :   character. Unit of the emission factor, as a RATE: the emitted
      commodity's unit over THIS commodity's, e.g. "kt/PJ". The
      numerator stays in the emitted commodity's own measure – a leakage
      factor is counted in GHG units, not the carrier's – and the
      denominator must agree with this commodity's `@units$comm`.
      Reported as declared; nothing is converted.

  emis

  :   numeric. Emission factor, emissions released per unit of the
      consumed commodity.

- property:

  data.frame. Physical properties of the commodity – heating values,
  density, molar mass, composition. Reference data: it is never written
  to the model input, but it gives
  [`convert()`](https://energyRt.org/reference/convert.md) the physics
  needed to move between measures of the same commodity (energy, mass,
  volume, amount). A property whose unit is a ratio of two dimensions,
  such as `lhv` in "GJ/t", acts as a conversion edge between them. Only
  properties of the commodity itself belong here – anything whose
  numerator is a *different* commodity, such as a CO2 emission factor,
  belongs in `emis`. See
  [`commodity_properties()`](https://energyRt.org/reference/commodity_properties.md)
  for the recognised names.

  cluster

  :   character. Tier this row applies to, NA for every tier. See the
      `cluster` slot: grades of one commodity differ in exactly this
      kind of data (carbon content, heat value), so a row may be shared
      or per tier.

  property

  :   character. Name of the property, e.g. "lhv", "hhv", "density",
      "molar_mass", or "frac_C" for an element mass fraction.
      Unrecognised names are kept with a warning.

  value

  :   numeric. The value of the property, in `unit`. Always the
      deterministic point estimate – the mean, mode or best guess;
      `min`, `max` and `sd` describe uncertainty around it and are never
      read by [`convert()`](https://energyRt.org/reference/convert.md).

  min

  :   numeric. Lower bound of the value, for sensitivity analysis.
      Optional.

  max

  :   numeric. Upper bound of the value, for sensitivity analysis.
      Optional.

  sd

  :   numeric. Standard deviation of the value, for sensitivity
      analysis. Optional.

  dist

  :   character. Distribution of the value for sensitivity analysis, one
      of "point", "uniform", "triangular", "pert", "normal", or
      "lognormal". Optional; "point" or NA means the value is treated as
      certain. "uniform" reads `min` and `max`; "triangular" and "pert"
      read `min`, `value` (the mode) and `max`; "normal" and "lognormal"
      read `value` and `sd`.

  unit

  :   character. Unit of the property, e.g. "GJ/t", "t/m3", "g/mol",
      "kg/kg". Applies to `value`, `min`, `max` and `sd` alike.

  comment

  :   character. Optional note on the source of the value or the
      conditions it refers to, such as "bulk, as stockpiled" or "gas, 0
      C, 1 atm".

- misc:

  list. List of additional parameters that are not used in the model but
  can be used for reference or user-defined functions. For example,
  links to the source of the commodity data, or other metadata. Two
  names are conventional: `misc$image`, a path or URL to an illustration
  used in reports, and `misc$icon`, a path or URL to a small icon. Both
  can be set with the `image` and `icon` arguments of `newCommodity`.

- image:

  character, optional path or URL to an illustration of the commodity,
  used in reports. Stored in `misc$image`.

- icon:

  character, optional path or URL to a small icon for the commodity.
  Stored in `misc$icon`.

## Value

commodity object

## See also

Other commodity:
[`commodity_properties()`](https://energyRt.org/reference/commodity_properties.md),
[`commodity_property()`](https://energyRt.org/reference/commodity_property.md),
[`object_image()`](https://energyRt.org/reference/object_image.md)

## Examples

``` r
newCommodity(name = "ELC", desc = "Electricity", unit = "GWh")
#> <commodity> ELC
#> Electricity
#> unit: GWh
#> 
#> units  [1 x 1]
#>    comm
#> 1:  GWh

# physical properties give `convert()` the physics to move between measures
newCommodity(
  name = "COA", desc = "Steam coal", unit = "PJ",
  property = data.frame(
    property = c("lhv", "density"),
    value = c(25.8, 0.85),
    unit = c("GJ/t", "t/m3"),
    comment = c("IEA average, other bituminous", "bulk, as stockpiled")
  ),
  emis = data.frame(comm = "CO2", unit = "Mt/PJ", emis = 0.0946)
)
#> <commodity> COA
#> Steam coal
#> unit: PJ
#> 
#> units  [1 x 1]
#>    comm
#> 1:   PJ
#> 
#> emis  [1 x 4]
#>    comm  unit   emis
#> 1:  CO2 Mt/PJ 0.0946
#> unused: cluster
#> 
#> property  [2 x 9]
#>    property value unit                       comment
#> 1:      lhv 25.80 GJ/t IEA average, other bituminous
#> 2:  density  0.85 t/m3           bulk, as stockpiled
#> unused: cluster, min, max, sd, dist
```
