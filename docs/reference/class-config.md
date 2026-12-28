# An S4 class to represent default model configuration.

Config class is used to represent the default model configuration. It is
stored in the model object and is used to initialize the scenario
settings.

## Slots

- `name`:

  character. Name of the configuration object for own references, also
  can be used in functions to distinguish between different model or
  scenario instances.

- `desc`:

  character. Description of the configuration object for own references.

- `units`:

  data.frame. Optional. The model's units. Only `currency` is used:
  object costs in other currencies are converted to it at interpolation,
  or refused when no conversion exists. `comm`, `capacity`, `activity`
  and `use` are reserved for reporting and validation.

  comm

  :   character. The model's generic unit for a commodity flow, e.g.
      "GWh".

  capacity

  :   character. The model's generic unit of capacity, e.g. "GW".

  activity

  :   character. The model's generic unit of activity.

  use

  :   character. The model's generic unit of use; falls back to
      `activity` when empty.

  currency

  :   character. The currency every cost in the model is stated in, and
      the unit of the objective.

- `geoscale`:

  ANY. Optional
  [`geoscales::GeoScale`](https://optimal2050.github.io/geoscales/r/reference/GeoScale.html)
  declaring the model's nested regional structure. Must contain every
  region the model uses, at all levels (geoframes). `NULL` when unset.

- `region`:

  character. Region names at the finest level. Optional if `geoscale` is
  given, required if not. Subsets the geoscale to these regions and
  their ancestors; when not given, all regions of the geoscale's finest
  geoframe are used.

- `calendar`:

  calendar. Calendar object with the model time parameters.

- `horizon`:

  horizon. Horizon object with the model time parameters. The horizon
  defines the planning period and intervals of the model.

- `discount`:

  data.frame. The model's two rates, which can be assigned by region and
  year. `wacc` annuitises investment into the equivalent annual cost;
  `sdr` discounts the stream of system costs in the objective.

  region

  :   character. Region name to apply the parameter, NA for every
      region.

  year

  :   integer. Year to apply the parameter, NA for every year.

  wacc

  :   numeric. Weighted average cost of capital, used to annuitise
      investment costs into `pTechEac` / `pStorageOutEac` / `pTradeEac`.
      A process may override it with its own `@invcost$wacc`. Default is
      0.

  sdr

  :   numeric. Social discount rate, used to build the cumulative
      discount factor applied to total system costs in the objective. A
      property of the model, never of an individual process. Default is
      0.

- `objectiveWeights`:

  data.frame. The region weight in `pObjWeight[region, year]`. Unnamed
  cells read 1; weights are not interpolated. As an argument it also
  accepts a named numeric over regions, `c(R1 = 1, R2 = 0.6)`.

  region

  :   character. Region name to apply the weight to, NA for every
      region.

  year

  :   integer. Year to apply the weight to, NA for every year.

  weight

  :   numeric. Strictly positive multiplier on the region's total cost
      in the objective. Default 1. Zero is refused: it would leave the
      cell's dispatch cost-free and the solution arbitrary among many,
      and a negative weight would reward cost.

- `discountFirstYear`:

  logical. If TRUE, the discounting starts from the beginning of the
  year. If FALSE, the discounting starts from the end of the first year,
  i.e., the first year is not discounted.

- `optimizeRetirement`:

  logical. Incidates if the retirement of capacities of the model
  objects should be optimized. Also requires the same parameter in the
  classes with capacitu, such as `technology`, `storage`, `trade` to be
  set to TRUE to be effective for a specific object.

- `defVal`:

  data.frame. Model-wide OVERRIDES of parameter default values, applied
  at the interpolation step. Empty unless set.

- `interpolation`:

  data.frame. Model-wide OVERRIDES of parameter interpolation rules,
  keyed exactly as `defVal` and subject to the same rules. Empty unless
  set; each parameter's own rule is declared in the catalogue
  (`data-raw/parameters.yml`).

- `debug`:

  data.frame. Artificial (dummy or sluck) variables to debug model
  infeasibility. Can be specified by commodities, regions, years, and
  timeslices.

- `variantPrefix`:

  character. Named character vector giving the prefixes inserted into
  the names of expanded technology variants, keyed by variant dimension:
  `c(vintage = "_VIN", cluster = "_CL")`.

- `weatherYear`:

  data.frame. The weather years the model is operated in, on one set of
  capacities. Empty when the model names none.

  year

  :   integer. Milestone the row applies to. NA for every milestone that
      has no rows of its own.

  wyear

  :   integer. The weather year.

  weight

  :   numeric. Weight of the weather year in the costs of its milestone.
      NA for equal weights; normalised to sum to 1 over the weather
      years of a milestone when the scenario is built.

- `misc`:

  list. Any additional data or information to store in the object.

## See also

Other class config settings scenario model:
[`class-settings`](https://energyRt.org/reference/class-settings.md)
