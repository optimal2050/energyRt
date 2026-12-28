# Extract data from energyRt objects

Generic accessor. Dispatches on the object class:

- `scenario` (or a list of scenarios): interpolated/solved data from
  `modInp`/`modOut` – see the `scenario` method below.

- model objects (`technology`, `commodity`, `storage`, `supply`,
  `demand`, `trade`, ...): the object's own *raw input* slot data
  (pre-interpolation).

- `model` / `repository`: raw input slots stacked across all contained
  objects.

Model-object methods (`technology`, `commodity`, `storage`, `supply`,
`demand`, `trade`) return the object's raw input slot data.
`model`/`repository` stack that across all contained objects. Use `name`
to select slot(s) (e.g. `"invcost"`), `class` to select object classes,
`...` to filter (`region=`, `year=`, `comm=`, or `col_=`regex),
`merge=TRUE` for one long tidy frame (`param`/`value`), and
`interpolate=TRUE` to expand year-bearing slots over `years` (or the
observed year range) with each parameter's default interpolation rule.

On a `model`/`repository`, `comm=` selects the OBJECTS that reference
the commodity on any side – consumed, produced, auxiliary or stored, and
a `commodity` object by its own name – and then filters the rows of
whichever selected slots carry a `comm` column. The regex form `comm_=`
filters rows only. An emission factor is not a flow, so a commodity's
emitted species does not select the commodity that emits it.

## Usage

``` r
getData(object, ...)

# S3 method for class 'scenario'
getData(
  object,
  name = NULL,
  ...,
  merge = FALSE,
  timeframe = c("highest", "lowest", "all"),
  geoframe = c("finest", "coarsest", "all"),
  process = options::opt("process_column"),
  proframe = NULL,
  commframe = NULL,
  unit = NULL,
  parameters = TRUE,
  variables = TRUE,
  sets = FALSE,
  maps = FALSE,
  ignore.case = TRUE,
  newNames = NULL,
  newValues = NULL,
  na.rm = FALSE,
  digits = NULL,
  drop.zeros = FALSE,
  add_weights = "auto",
  add_period_length = "auto",
  apply_weights = FALSE,
  apply_period_length = FALSE,
  asTibble = TRUE,
  as_data_table = FALSE,
  stringsAsFactors = FALSE,
  yearsAsFactors = FALSE,
  drop_duplicated_scenarios = TRUE,
  scenNameInList = as.logical(length(object) - 1),
  unfold = TRUE,
  variants = TRUE,
  run = NULL,
  base_year = FALSE,
  duals = FALSE,
  wyear = NULL,
  verbose = FALSE
)

# S3 method for class 'list'
getData(
  object,
  name = NULL,
  ...,
  merge = FALSE,
  timeframe = c("highest", "lowest", "all"),
  geoframe = c("finest", "coarsest", "all"),
  process = options::opt("process_column"),
  proframe = NULL,
  commframe = NULL,
  unit = NULL,
  parameters = TRUE,
  variables = TRUE,
  sets = FALSE,
  maps = FALSE,
  ignore.case = TRUE,
  newNames = NULL,
  newValues = NULL,
  na.rm = FALSE,
  digits = NULL,
  drop.zeros = FALSE,
  add_weights = "auto",
  add_period_length = "auto",
  apply_weights = FALSE,
  apply_period_length = FALSE,
  asTibble = TRUE,
  as_data_table = FALSE,
  stringsAsFactors = FALSE,
  yearsAsFactors = FALSE,
  drop_duplicated_scenarios = TRUE,
  scenNameInList = as.logical(length(object) - 1),
  unfold = TRUE,
  variants = TRUE,
  run = NULL,
  base_year = FALSE,
  duals = FALSE,
  wyear = NULL,
  verbose = FALSE
)

# S3 method for class 'character'
getData(object, ...)

# S3 method for class 'environment'
getData(object, ...)

# Default S3 method
getData(object, ...)

# S3 method for class 'technology'
getData(
  obj,
  name = NULL,
  ...,
  merge = FALSE,
  interpolate = FALSE,
  years = NULL,
  process = options::opt("process_column"),
  class = NULL,
  asTibble = TRUE,
  ignore.case = TRUE,
  verbose = FALSE
)

# S3 method for class 'commodity'
getData(
  obj,
  name = NULL,
  ...,
  merge = FALSE,
  interpolate = FALSE,
  years = NULL,
  process = options::opt("process_column"),
  class = NULL,
  asTibble = TRUE,
  ignore.case = TRUE,
  verbose = FALSE
)

# S3 method for class 'storage'
getData(
  obj,
  name = NULL,
  ...,
  merge = FALSE,
  interpolate = FALSE,
  years = NULL,
  process = options::opt("process_column"),
  class = NULL,
  asTibble = TRUE,
  ignore.case = TRUE,
  verbose = FALSE
)

# S3 method for class 'supply'
getData(
  obj,
  name = NULL,
  ...,
  merge = FALSE,
  interpolate = FALSE,
  years = NULL,
  process = options::opt("process_column"),
  class = NULL,
  asTibble = TRUE,
  ignore.case = TRUE,
  verbose = FALSE
)

# S3 method for class 'demand'
getData(
  obj,
  name = NULL,
  ...,
  merge = FALSE,
  interpolate = FALSE,
  years = NULL,
  process = options::opt("process_column"),
  class = NULL,
  asTibble = TRUE,
  ignore.case = TRUE,
  verbose = FALSE
)

# S3 method for class 'trade'
getData(
  obj,
  name = NULL,
  ...,
  merge = FALSE,
  interpolate = FALSE,
  years = NULL,
  process = options::opt("process_column"),
  class = NULL,
  asTibble = TRUE,
  ignore.case = TRUE,
  verbose = FALSE
)

# S3 method for class 'import'
getData(
  obj,
  name = NULL,
  ...,
  merge = FALSE,
  interpolate = FALSE,
  years = NULL,
  process = options::opt("process_column"),
  class = NULL,
  asTibble = TRUE,
  ignore.case = TRUE,
  verbose = FALSE
)

# S3 method for class 'export'
getData(
  obj,
  name = NULL,
  ...,
  merge = FALSE,
  interpolate = FALSE,
  years = NULL,
  process = options::opt("process_column"),
  class = NULL,
  asTibble = TRUE,
  ignore.case = TRUE,
  verbose = FALSE
)

# S3 method for class 'weather'
getData(
  obj,
  name = NULL,
  ...,
  merge = FALSE,
  interpolate = FALSE,
  years = NULL,
  process = options::opt("process_column"),
  class = NULL,
  asTibble = TRUE,
  ignore.case = TRUE,
  verbose = FALSE
)

# S3 method for class 'model'
getData(
  obj,
  name = NULL,
  ...,
  merge = FALSE,
  interpolate = FALSE,
  years = NULL,
  process = options::opt("process_column"),
  class = NULL,
  asTibble = TRUE,
  ignore.case = TRUE,
  verbose = FALSE
)

# S3 method for class 'repository'
getData(
  obj,
  name = NULL,
  ...,
  merge = FALSE,
  interpolate = FALSE,
  years = NULL,
  process = options::opt("process_column"),
  class = NULL,
  asTibble = TRUE,
  ignore.case = TRUE,
  verbose = FALSE
)
```

## Arguments

- object:

  the object whose data is returned, for the per-class methods
  (`technology`, `commodity`, `storage`, ...).

- ...:

  filters for various sets (setname = c(val1, val2) or setname\_ =
  "matching pattern"), see details.

- name:

  character vector with names of parameters and/or variables.

- merge:

  if TRUE, the search results will be merged in one dataframe; the named
  list will be returned if FALSE. When TRUE, a data.frame (empty if
  nothing matched) is always returned, never NULL.

- timeframe:

  controls sub-annual time aggregation of results that carry a
  `timeslice` column. One of `"highest"` (default, native/finest
  resolution, as stored), `"lowest"` (aggregate/sum flows up to the
  coarsest level, normally `ANNUAL`), `"all"` (return every timeframe
  level stacked), or an explicit calendar level name (e.g. `"SEASON"`,
  `"YDAY"`) to aggregate to that level. Non-timeslice data is returned
  unchanged. How a variable combines is declared per variable (`recast`
  in `data-raw/variables.yml`): a quantity is summed at the child/target
  weight ratio, while a state/level variable (e.g. `vStorageLevel`)
  takes its CLOSING value, with the swing inside each target slice
  recorded in `attr(x, "absorbed")`.

  The default was `"lowest"` up to v0.80 and is now `"highest"`,
  matching the spatial twin `geoframe`, whose default `"finest"` has
  always meant "as stored". Returning data at native resolution unless
  asked otherwise is the safer default: the old one silently summed an
  8760-slice hourly series into a single annual number, which reads as a
  plausible value rather than as an error, and is indistinguishable from
  a genuine annual result. Aggregation is easy to ask for and hard to
  notice when it is not wanted. Code that relied on annual totals must
  now pass `timeframe = "lowest"` explicitly.

- geoframe:

  controls spatial aggregation of results that carry a `region` column,
  the spatial twin of `timeframe`. One of `"finest"` (default, native
  resolution as stored), `"coarsest"` (aggregate up to the top geoscale
  level), `"all"` (return every level stacked), or an explicit geoscale
  level name (e.g. `"zone"`, `"nation"`). Requires a geoscale on the
  model; without one this is inert. How a variable combines is declared
  per variable (`recast` in `data-raw/variables.yml`): a quantity is
  summed, while an inter-regional flow (e.g. `vTradeIr`) is summed only
  where it CROSSES the new border. Rows whose endpoints land in the same
  target region are no longer a transfer, so they leave the total and
  are recorded as in-region flow in `attr(x, "absorbed")` rather than
  double-counted.

- process:

  `TRUE` (default) names the column of the process `process` whatever
  its class, so results of different classes stack into one table;
  `FALSE` keeps the model's own names: `tech`, `stg`, `trade`, `sup`,
  `dem`, `imp`, `expp`. A character vector selects processes by name,
  `process = c("ECOA", "EGAS")`; the name of a process declared with
  vintages or clusters selects all its variants. `process_` selects by
  regular expressions, `process_ = "^E"`; several are alternatives, and
  both arguments together select what satisfies both. A selection always
  names the column `process`. A filter by the model's own name
  (`tech = "ECOA"`, `stg_ = "BTR"`) works either way.
  `options(energyRt.process_column = FALSE)` changes the default.

- proframe, commframe:

  frames of the process and of the commodity scale
  ([`getProcessScale()`](https://energyRt.org/reference/process_scale.md),
  [`getCommodityScale()`](https://energyRt.org/reference/process_scale.md))
  to sum the results to, the counterparts of `timeframe` and `geoframe`:
  `proframe = "flow"`, `commframe = "carrier"`. Several frames give one
  column each, `proframe = c("flow", "carrier")`. The columns take the
  place of `process` and `comm`; name these too to keep them,
  `commframe = c("carrier", "comm")`. A frame that is asked of both
  scales, or has the name of another column, is named `process.carrier`,
  `comm.carrier`. Rows follow the order of the scale; an object without
  a member in a frame has `NA`. `vDemInp`, which has no process, is
  given that of the demands behind it. An input parameter is a rate and
  not summed: it gains the columns and keeps its own. A variable without
  a process, or without a commodity, is returned as it is.

- unit:

  character, the unit to return results in, `unit = "PJ"`. Values whose
  unit cannot be converted to it keep their own. With `unit`, `proframe`
  or `commframe` results have a column `unit`, from the units the
  objects declare. Values in different units are not summed: the call
  stops and names them; a sum over a value of unknown unit has no unit,
  with a warning.

- parameters:

  if TRUE, parameters will be included in the search and returned if
  found.

- variables:

  if TRUE, variables will be included in the search and returned if
  found.

- sets:

  logical, include set-type parameters in the result (by default only
  value-bearing parameters are returned).

- maps:

  if TRUE, map-type parameters (membership mappings, no `value` column)
  are also returned.

- ignore.case:

  grepl parameter if regular expressions are used in '...' or 'name\_'.

- newNames:

  renaming sets, named character vector or list with new names as
  values, and old names as names - the input parameter to renameSets
  function. The operation is performed before merging the data (merge
  parameter).

- newValues:

  revalue sets, named character vector or list with new values as
  values, and old values as names - the input parameter to revalueSets
  function. The operation is performed after merging the data (merge
  parameter).

- na.rm:

  if TRUE, NA values will be dropped.

- digits:

  if integer, indicates the number of decimal places for rounding, if
  NULL - no actions.

- drop.zeros:

  logical, should rows containing zero values be filtered out.

- add_weights, add_period_length:

  attach the factor as a column (`weight`, `period_length`). `"auto"`
  (the default) attaches it when the matching `apply_*` applied it, so
  the result shape is unchanged unless asked for; `TRUE` attaches it
  wherever the axis is defined, including on rows that are not
  multiplied – which is how a skipped row shows the reader why.

- apply_weights:

  logical, multiply `value` by the timeslice weight
  `pTimesliceWeight(year, timeslice)`: how many times the slice occurs
  in its year. `1` on a full calendar, `1/year_fraction` on a sampled
  one, and `1` at the top (`ANNUAL`) slice always, so a per-slice
  quantity times its weight is the annual quantity and applying weights
  after `timeframe = "lowest"` multiplies by 1 rather than
  double-counting. Only a result declared `sum` on the time axis is
  scaled: a level (`vStorageLevel`, declared `last`) is a snapshot and
  an input parameter is a rate, so neither is a quantity to weight.
  Anything left unscaled is named in a warning.

- apply_period_length:

  logical, multiply `value` by `pPeriodLen(year)`, the number of years
  the milestone stands for. Flow-like results only (roles `source`,
  `sink`, `activity`, `balance`, `interregional`, `cost`), never a
  capacity or a stock.

- asTibble:

  logical, if the data.frames should be converted into tibbles.

- as_data_table:

  accepted and currently ignored.

- stringsAsFactors:

  logical, should the sets values be converted to factors?

- yearsAsFactors:

  logical, should `year` be converted to factors? Set 'year' is integer
  by default.

- drop_duplicated_scenarios:

  logical, when several scenarios carry the same name, keep only the
  first.

- scenNameInList:

  logical, should the name of the scenarios be used if not provided in
  the list with several scenarios?

- unfold:

  logical, expand a stored parameter back over its full domain before
  returning it.

- variants:

  logical, default `TRUE`: attach the technology-variant provenance
  columns `base`, `vintage` and `cluster` (from
  `scenario@modInp@sets$variant`) to the returned data, so results of a
  vintaged / clustered technology can be grouped or rolled up by those
  dimensions without parsing the variant names. These are TECHNOLOGY
  variants — unrelated to the own-problem run variants under `runs/`,
  which are selected by switching the scenario with
  [`read_solution()`](https://energyRt.org/reference/read.md). A column
  that says nothing about the rows returned is dropped, so a query whose
  processes are not variants keeps its shape instead of carrying
  all-`NA` columns; `class` comes along the same way. Has no effect when
  the model has no variants. Set `FALSE` to skip the join altogether.

- run:

  character, one or more runs to read (`"<solve>"` or
  `"<variant>/<solve>"`), or `"all"` for every run of each scenario. The
  returned rows gain a `run` column naming their source. `NULL`
  (default) reads each object's ACTIVE run and adds no column, so
  existing calls are unchanged. Each run is read on a COPY of the
  scenario, so the object you passed keeps its active run; a variant run
  brings its own problem with it, parameters included. Spanning runs of
  different problems warns — their results are not like-for-like. Not to
  be confused with `variants`, below, which is about technologies.

- base_year:

  logical, default `FALSE`. When `TRUE`, a scenario whose horizon marks
  a base year also returns that year, read from the separate run the
  scenario recorded (see
  [`interpolate_model()`](https://energyRt.org/reference/interpolate_model.md)),
  and every row gains a `source` column — `"solved"` for the scenario's
  own LP, `"base"` for the base year. `vObjective` is returned for both,
  tagged in `source`, with a warning: the two are separate optimisations
  – one undiscounted year against a discounted multi-period total – so
  they may be shown side by side but do not sum into a system cost. A
  scenario whose linked base year has been re-solved since also warns. A
  scenario that records no base year, or whose recorded source cannot be
  read, warns and returns its own rows alone. Note that post-processing
  applies the FIRST object's horizon and calendar labels to every row.

- duals:

  logical, for a scenario solved with `duals = `: return each named
  variable with its reduced cost in a `dual` column beside `value`,
  including the rows where the level is zero. A constraint's duals are
  read by its name, `getData(scen, "eqBal")`: its index columns, `value`
  (the row's activity, in the form the route writes the row), `dual` and
  `decoded` (`TRUE` where the dual was filled in from a variable's
  reduced cost, the row having been written as a bound on that
  variable). The values are the solver's own and carry the period length
  and the discount factor of their year.

- wyear:

  the weather years of the results, for a scenario operated in several.
  `NULL` (default) returns every weather year, in the `wyear` column. A
  weather year, `wyear = 2019`, returns that one. `"mean"` returns the
  mean over the weather years, weighted as the scenario weighs them,
  without the column: the expected year, which the objective counts.
  Meant for annual totals; an hourly profile is one weather year's.

- verbose:

  logical, print progress and diagnostic messages.

- interpolate:

  if TRUE, expand year-bearing object slots over the target years using
  each parameter's default interpolation rule (for quick demonstration
  plots). Default FALSE (raw data as stored). Only meaningful for
  object/model/repository methods.

- years:

  integer vector of target milestone years for `interpolate` (default:
  the yearly range observed in the data).

- class:

  character vector of object classes to keep (e.g. `"demand"`,
  `c("supply", "import")`), or all-negative to drop them (`"-trade"`);
  `NULL` (default) keeps every class. An unknown class name is refused.
  Only meaningful for object/model/repository methods.

## See also

the per-class methods for the full argument list.

## Examples

``` r
if (FALSE) { # \dontrun{
data("topia_scen_BAU.RData")
getData(scen, name = "pDemand", year = 2015, merge = TRUE)
getData(scen, name = "vTechOut", comm = "ELC", merge = TRUE, year = 2015)
elc2050 <- getData(scen, parameters = FALSE, comm = "ELC", year = 2050)
names(elc2050)
elc2050$vBalance

# yearly output by the flow and carrier of the process scale, in PJ
getData(scen, "vTechOut", merge = TRUE, timeframe = "ANNUAL",
        proframe = c("flow", "carrier"), unit = "PJ")
} # }
```
