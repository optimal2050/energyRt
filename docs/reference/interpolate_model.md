# Interpolate a model into a solver-ready scenario

Builds an interpolated
[scenario](https://energyRt.org/reference/class-scenario.md) from a
[model](https://energyRt.org/reference/class-model.md) via the mapping
pipeline: collects sets from the model objects, builds the membership /
calendar / lifespan / value / constraint / cost mappings, extracts and
interpolates the numeric parameters over the milestone years, and
(optionally) folds, prunes and validates the result. The returned
scenario is ready for
[`solve_model()`](https://energyRt.org/reference/solve_model.md) /
[`solve_scenario()`](https://energyRt.org/reference/solve_model.md).

## Usage

``` r
interpolate_model(
  object,
  name = NULL,
  ...,
  base = NULL,
  base_year_scenario = base,
  base_year_capacity = c("fixed", "free"),
  base_year_relax = character(),
  horizon_segment = NULL,
  segment = NULL,
  desc = NULL,
  ondisk = NULL,
  overwrite = FALSE,
  fold = FALSE,
  sparse = TRUE,
  prune = TRUE,
  storage_cycle = NULL,
  weatherYear = NULL,
  wyear = NULL,
  bridge_storage_gaps = options::opt("bridge_storage_gaps"),
  validate = TRUE,
  code = NULL,
  kvl = FALSE,
  boundary_prices = NULL,
  split_weight = NULL,
  keep = NULL,
  drop = NULL,
  .prefilter = FALSE,
  parent_levels = options::opt("parent_levels"),
  fx_equ = options::opt("fx_equ"),
  on_missing_input = options::opt("on_missing_input"),
  group_sets = FALSE,
  check = FALSE,
  verbose = isVerbose(),
  .reuse = NULL
)

# S4 method for class 'model'
interpolate(object, ...)
```

## Arguments

- object:

  as `mod`, for the method dispatched on a scenario.

- name:

  character scenario name. If `NULL`, a default `scen_<model>` is used
  (with a warning).

- ...:

  additional energyRt objects folded into the model BEFORE the pipeline
  runs: `settings`, `config`, `calendar`, `horizon`, a whole
  `repository`, or individual model "bricks" (`technology`, `commodity`,
  `storage`, ...). This is how a scenario overrides or extends the model
  (e.g. pass a sampled `calendar` to interpolate on a reduced time
  resolution).

- base:

  optional interpolated
  [scenario](https://energyRt.org/reference/class-scenario.md) to build
  on. The objects in `...` must be new to the model: constraints, costs,
  taxes and subsidies, new processes and commodities, or a `calendar` /
  geoscale that samples the base's. The result is the base plus what
  they add: the base's tables are reused, nothing is written into its
  store, and the result equals a full interpolation of the model with
  the base's additions and the new ones. The base's `fold`, `sparse` and
  `prune` settings apply. Otherwise (another model, a replaced object,
  settings or horizon objects) a message says why and the model is
  interpolated in full. `object` may be the base itself.

  New processes, commodities and other model objects are built on the
  base too: the per-object tables of the objects the base already holds
  are reused, the new objects' tables are computed, and every map is
  rebuilt.

- base_year_scenario:

  where the base year's own solution comes from, when the horizon marks
  one (see
  [`newHorizon()`](https://energyRt.org/reference/newHorizon.md)).
  Defaults to `base`, so a projection built on a base takes that base's
  base-year solution for free. May also be a solved
  [scenario](https://energyRt.org/reference/class-scenario.md), a
  scenario name, `"<scenario>/<run>"`, or a scenario folder. A scenario
  of a project next to the open one is named `"<project>::<scenario>"`
  (see
  [`list_projects()`](https://energyRt.org/reference/sibling_projects.md)).
  A source that is named and holds no optimal base-year solution is an
  error.

  Which SEGMENT of the horizon becomes the LP is `horizon_segment`'s
  job. Left unset, the segment is inferred from this argument exactly as
  it always was: a source means this LP is the projection, none means
  the whole horizon in one LP. What crosses is only what that solve
  DECIDED — its new capacity, written as sunk `stock` at its true
  vintage. The model's own `@stock` is left alone. With no source the
  projection still excludes the base year, and starts from the model's
  declared `@stock`; a message says so.

- base_year_capacity:

  when the base year is solved WITH the projection – that is, when no
  `base_year_scenario` is given – `"fixed"` (default) pins its TOTAL
  capacity at the declared stock. The base year has already happened:
  its fleet is data, and an LP left free to build or retire in it is
  re-optimising the past. `"free"` lifts the pin. A process that must be
  built in a pinned year, by `ncap.lo` or `ncap.fx` or by a constraint
  on new capacity, is left out of the pin. Ignored when a base year is
  supplied, since that solve has already decided its own capacity.

- base_year_relax:

  process names left free to invest despite
  `base_year_capacity = "fixed"`. Where an observed fleet cannot serve
  an observed load, letting a named process correct the stock beats an
  infeasible solve; each name is a stated assumption and is reported.

- horizon_segment:

  which part of a marked horizon becomes the LP, when the horizon marks
  a base year (see
  [`newHorizon()`](https://energyRt.org/reference/newHorizon.md)):

  - `"full"` – every milestone in one LP. The base year is dispatched
    here at its own period weight, with capacity pinned by
    `base_year_capacity`.

  - `"base_year"` – the base year ALONE, as its own one-year problem.
    Capacity and retirement are pinned at the declared stock unless
    `base_year_capacity = "free"`: the year has already happened, so the
    LP may neither build in it nor retire from it. Carry the result to a
    projection with `base_year_scenario =`.

  - `"projection"` – the milestones AFTER the base year. What the base
    year decided crosses as sunk stock when `base_year_scenario` names
    it.

  `NULL` (the default) infers the segment from `base_year_scenario`: a
  source means `"projection"`, none means `"full"`, so a projection
  built on a `base` keeps working untouched. An explicit value that
  contradicts the source is refused rather than silently preferred.

  The horizon keeps every milestone in all three cases and records which
  part it solves, so a scenario can still say what the whole horizon
  was; only the LP narrows.

- segment:

  deprecated: the former spelling of `horizon_segment`. It is still
  accepted, with a message; naming both is refused unless they agree.

- desc:

  character scenario description.

- ondisk:

  where the scenario keeps its tables. `TRUE`: in the scenario folder,
  with every later stage recording what it did, so the folder can be
  loaded after any of them. `FALSE`: in memory, with nothing on disk
  until
  [`save_scenario()`](https://energyRt.org/reference/save_scenario.md).
  `"auto"`: on disk when the scenario is expected to take more memory
  than the `ondisk_ram` option allows; one started in memory continues
  on disk if the build outgrows that allowance, and moves to disk at a
  later write or read once it has. `NULL` (default) takes the `ondisk`
  option, which
  [`open_project()`](https://energyRt.org/reference/accessors.md) sets.
  The mode stays with the scenario;
  [`to_disk()`](https://energyRt.org/reference/to_disk.md) and
  [`to_memory()`](https://energyRt.org/reference/to_disk.md) change it.

- overwrite:

  logical; replace what an earlier build of the scenario left in its
  folder. `TRUE` removes the folder, runs included, and names the runs
  removed; a sealed scenario is refused. On disk an existing folder is
  an error without it. In memory the folder is left alone without it,
  and a later
  [`save_scenario()`](https://energyRt.org/reference/save_scenario.md)
  keeps the earlier runs, marked stale in
  [`scenario_runs()`](https://energyRt.org/reference/scenario_runs.md);
  a folder given as `path` is never removed in memory. Also passed to
  [`add()`](https://energyRt.org/reference/add.md) for the objects given
  in `...`.

- fold:

  logical or character; whole-column "fold" of trimmable dimensions to
  NA wildcards to shrink the data. `TRUE` folds `region` + `timeslice` +
  `year`; `FALSE` (default) folds nothing; a character vector selects
  dims among `region`, `timeslice`, `year`, `comm`, `tech`, `stg`,
  `trade`, `wyear` (a weather series the same in every weather year).
  The wildcards are substituted by an artificial set member in the
  written model files only; the scenario object keeps them and
  [`getData()`](https://energyRt.org/reference/getData.md) expands them.

  A dimension folds only where the value is uniform across its WHOLE
  set, so folding never changes the solution — it changes how the same
  numbers are stored. `year` matters most in weather-heavy models: one
  weather series repeated across milestone years is usually the largest
  parameter, and `region`/`timeslice` alone do not touch it. Measured on
  a 4-region `d365_h24` model over 7 milestones, adding `year` took
  `pWeather` from 245,259 to 35,037 rows (-85.7%) with a bit-identical
  objective on GLPK and Pyomo/HiGHS. A model whose weather genuinely
  differs by year simply does not fold.

- sparse:

  logical; the storage knob, and the user-facing switch between
  `drop_default_values()` and `expand_default_values()`. `TRUE` drops
  `value == defVal` rows; `FALSE` materialises the default over each
  parameter's full domain and then trims rows no map indexes. Folding
  applies to either. GAMS reads the dense form – it has no `default`
  clause – but needs no dense BUILD: the write path materialises what
  its equations read and puts the scenario back, so the default is as
  good for a GAMS run as for any other.

- prune:

  logical; apply the per-parameter `misc$prune$value` filter via
  `drop_default_values()` - rows whose interpolated value equals that
  parameter's flagged value are dropped (lossless: an absent tuple reads
  as the default, which equals the dropped value). One parameter is
  flagged today (`pWeather`). Superseded by `sparse`'s `value =` form;
  retained for compatibility.

- storage_cycle:

  `NULL`, or the name of a timeframe of the calendar, or `"year"` /
  `"timeframe"`; where every storage closes its cycle, overriding each
  object's own `storage@cycle` for this build. `NULL` (default) honours
  the objects. `"year"` gives every storage the year-wide cycle,
  `"timeframe"` closes every cycle at its parent timeframe boundary, and
  a timeframe name closes it within each member of that timeframe. The
  objects themselves are not changed; the override is recorded in
  `scen@misc$storage`.

- weatherYear, wyear:

  `NULL`, or the weather years this build reads (`wyear` is the short
  name), such as `2019` or `2019:2025`. A `weather` object may hold the
  series of several weather years in the `wyear` column of its table;
  the rows of the years named here are used, together with the rows that
  name none. With several, the system is operated in each weather year
  on the same capacities, and costs enter the objective as their
  weighted mean. A list assigns them by milestone:
  `list(2019:2024, "2025" = 2025)` operates the milestone 2025 in its
  own weather year and every other one in 2019 to 2024. Without the
  unnamed element, the others take the years the model declares for all
  milestones; where it declares none, the years given hold until the
  next ones: `list("2025" = 2025, "2040" = 2019:2020)` operates the
  milestones before 2040 in the weather year 2025, and the later ones in
  2019 and 2020. A year between milestones applies from the milestone
  whose period contains it. Nothing is carried back: a milestone before
  the first year named is an error. The build prints the assignment.
  `NULL` (default) takes the years the model declares
  (`newModel(weatherYear = )`); with none declared it reads an object
  holding one weather year as it is and stops on one holding several.
  Recorded in `scen@settings@weatherYear`, by milestone and with the
  weights.

- bridge_storage_gaps:

  logical; may a storage level be carried across a gap a SAMPLED
  calendar leaves in the year? A sample's successor relation chains its
  blocks in order, so without this the level moves a season's energy
  through one block's worth of level capacity. `FALSE` (default) closes
  each contiguous block of kept timeslices onto itself, so nothing
  crosses a gap; `TRUE` chains the blocks as if they were adjacent in
  time. A full calendar has no gaps and is unaffected either way, and
  ramping bridges gaps regardless – a ramp limit across one is
  restrictive rather than permissive, and nearly non-binding.

- validate:

  logical; run
  [`validate_scenario_parameters()`](https://energyRt.org/reference/validate_scenario_parameters.md)
  after interpolation (schema, duplicate keys, map/parameter coverage,
  missing governing constraints, calendar chronology).

- code:

  optional named list overriding solver source-code blocks (`GLPK`,
  `GAMS`, `JuMP`, `PYOMOConcrete`, ...), each either a script-file path
  or a character vector of lines. Lets a model-script version be
  supplied at interpolation time without rebuilding `sysdata` (handy to
  A/B templates).

- kvl:

  logical or `NULL`; build the Kirchhoff voltage-law cycle constraints
  for meshed trade networks. `NULL` (default) engages them when the
  network has cycles and reactances to use. Experimental, as are
  `reactance` and `resistance` of a trade.

- boundary_prices:

  optional `data.frame` pricing import/export stubs for trade routes
  dropped by a SPATIAL SAMPLE (a
  [`geoscales::filter_geoscale()`](https://optimal2050.github.io/geoscales/r/reference/filter_geoscale.html)
  subset passed via `...`); see
  [`subset_model_regions()`](https://energyRt.org/reference/subset_model_regions.md)
  for the columns. Ignored (with a warning) when no sampled geoscale is
  supplied.

- split_weight, keep, drop:

  passed to
  [`subset_model_regions()`](https://energyRt.org/reference/subset_model_regions.md)
  when a spatial sample divides a region group a value is declared at:
  the weight the value is apportioned by, or the keys held whole / left
  out. Without them such a sample is refused, as it is for the verb.
  Recorded in `@misc$spatial`, so a rebuilt copy is cut the same way.

- .prefilter:

  EXPERIMENTAL, default `FALSE`. Restrict each model object's data to
  the timeslices and regions the SCENARIO declares before interpolating
  it, rather than interpolating everything and discarding the excess
  afterwards.

  On the sampled-calendar recipe – a full-year model with a subset
  calendar handed to this function – the default order expands all 8,760
  timeslices in `ob2mi` and then keeps 96. The parameter filters that
  follow are cheap (0.05s on a 5-node model); the cost is the
  interpolation they cannot undo.

  Off by default because it is not obviously safe: anything deriving a
  relation from the full declared grid rather than from the calendar
  would see a narrower input. Compare objectives before relying on it.

- parent_levels:

  logical or character; give a variable rows at every timeslice / region
  level COARSER than the one it occupies, each defined by a roll-up of
  its finer rows, so a constraint can be written at a level the variable
  does not natively carry (`summand@timeframe` / `@geoframe`). `FALSE`
  (default) builds none; `TRUE` builds them for every SUPPORTED
  variable; a character vector selects among those. Naming an
  unsupported variable is an error listing what is supported – a parent
  row with no equation to define it would be a free variable.

  `vOutTot` / `vInpTot` carry their parent rows unconditionally and are
  not affected: `eqOutTot` / `eqInpTot` are written against them.

  Defaults to the `energyRt.parent_levels` option, so a whole run or
  test suite can be switched in one place.

- fx_equ:

  logical; write a bound whose two sides coincide (`.fx`, or
  `.lo == .up`, with the same weather factors) as one equality row
  (`eq<Family>Fx`) instead of a pair of inequalities (`eq<Family>Lo` +
  `eq<Family>Up`). Applies to every bound family: technology
  availability (`af`, `afs`, `afc`), shares, capacity, new capacity and
  retirement of technologies, storages and trade, storage availability,
  charge, discharge, duration and part ratios, supply availability and
  reserve, trade flows and availability, import and export rows. The
  solution is the same; the model has fewer rows before presolve (-25%
  on an hourly full-year VRE model). `FALSE` writes the pairs. Defaults
  to `getOption("energyRt.fx_equ", TRUE)`.

- on_missing_input:

  `"stop"` or `"warn"`: what to do when a process with existing capacity
  (stock, or a lower / fixed capacity bound) is declared in a region
  where one of its input commodities has no source. `"stop"` names the
  cells; `"warn"` drops them, as is always done for processes that could
  only be built new. Defaults to the `energyRt.on_missing_input` option.

- group_sets:

  logical, or names of frames of the process and commodity scales
  ([`getProcessScale()`](https://energyRt.org/reference/process_scale.md),
  [`getCommodityScale()`](https://energyRt.org/reference/process_scale.md)).
  Writes the groups of the scales to the solver's model as the sets
  `progroup` and `commgroup`, with their members in the maps
  `mProGroup(progroup, process)` and `mCommGroup(commgroup, comm)`, for
  equations of your own. A group is named by its frame and member,
  `flow_ElectricityPlants`. `TRUE` writes all frames,
  `c("flow", "carrier")` only these. No equation of the model reads the
  sets. `FALSE` (default) leaves them empty; a scenario interpolated
  again keeps its choice. For a constraint on a group see
  [`newConstraint()`](https://energyRt.org/reference/newConstraint.md).

- check:

  run
  [`check_feasibility()`](https://energyRt.org/reference/check_feasibility.md)
  on the interpolated scenario and STOP when it finds a contradiction,
  rather than returning a scenario that can only solve to INFEASIBLE.
  Off by default: the check costs a pass over the parameter tables, and
  a model known to be sound does not need it.

- verbose:

  logical; print per-step progress. This also governs the
  variant-expansion report – how many process objects were expanded and
  how many constraints were generated for them. The generated
  constraints themselves are retrievable with
  `getObject(scen, class = "constraint")`; each carries a readable
  `desc` and, in `misc$.variant_source`, the object it was derived from.

- .reuse:

  internal: an interpolated scenario whose per-object tables are reused
  for the objects it holds (set by `base`).

## Value

an interpolated
[scenario](https://energyRt.org/reference/class-scenario.md) object.

## See also

[`solve_model()`](https://energyRt.org/reference/solve_model.md),
[`solve_scenario()`](https://energyRt.org/reference/solve_model.md), the
`interpolate` S4 method.

Other interpolation:
[`recast_model_calendar()`](https://energyRt.org/reference/recast_model_calendar.md),
[`round_scenario()`](https://energyRt.org/reference/round-scenario.md),
[`subset_model_regions()`](https://energyRt.org/reference/subset_model_regions.md)

## Examples

``` r
# \donttest{
topia_elc <- topia$modules$electricity
mod <- newModel("TOPIA", data = topia_elc$repo,
                calendar = topia$modules$calendars$d365_h24_1dps,
                region = topia_elc$regions,
                horizon = topia$modules$horizons$BY2025_50_by10,
                discount = 0.05)
mod <- setGeoscale(mod, topia_elc$geoscale)

# build the solver-facing sets and parameters; nothing is solved yet
scen <- interpolate_model(mod, name = "REF")
#> 
#> == interpolate_model: REF ============================================
#> project:   energyRt
#> model:     TOPIA (in memory)
#> storage:   in memory, auto-switch to disk at 19.0 GB
#> sparse:    TRUE
#> prune:     TRUE
#> fold:      none
#> validate:  TRUE
#> base year: 2025, included, fixed capacity
#> ----------------------------------------------------------------------
#> (2/29) checking declarations
#> sampled calendar "d365_h24_1dps": rows of 8664 timeslice(s) outside it dropped, in 4 object(s)
#> Cost declared at a coarse geoscale level:
#>   TBD_COA_Z4_Z3@invcost: Z3, Z4
#>   TBD_COA_Z4_Z5@invcost: Z4, Z5
#>   TBD_GAS_Z2_Z3@invcost: Z2, Z3
#> The cost is charged ONCE at that cell rather than at each child region, and is discounted at the children's rate. That is usually what a national cost datum means -- said here because it is a different number from naming the children individually.
#> (3/29) expanding vintage/cluster variants
#> Expanding variants: 8 processes into 39 (SUP_COA, SUP_GAS, SUP_BIO, ..., H2PEM (8 total))
#>   SUP_COA into SUP_COA_CLS1, SUP_COA_CLS2, SUP_COA_CLS3
#>   SUP_GAS into SUP_GAS_CLS1, SUP_GAS_CLS2, SUP_GAS_CLS3
#>   ... 6 more; verbose = 2 lists all
#> (4/29) deriving storage part stock from fixed ratios
#>   6 part stock value(s) derived from fixed ratios in 2 storage object(s): STG_HYD, STG_ELC_VIN2025
#> (5/29) materializing commodity clusters
#> (6/29) materializing weather clusters
#> (7/29) materializing weather transforms
#> (8/29) collecting sets: object names
#> (9/29) collecting sets: process classes
#> (10/29) collecting sets: timeframes
#> (11/29) collecting sets: process inputs/outputs
#> (12/29) collecting sets: membership comm sets
#> (13/29) collecting sets: process regions
#> (14/29) building maps: membership + closure
#> (15/29) collecting sets: invest/stock windows
#> (16/29) settings parameters (discount, period length, timeslice share)
#> (17/29) building maps: calendar + lifespan
#> (18/29) ob2mi: interpolating 93 model objects
#> (19/29) interpolating parameters over milestone years
#> (20/29) calendar-filter: restricting parameters to declared timeslices
#> (21/29) computing equivalent annual costs (EAC)
#> (22/29) building maps: value
#> (23/29) building maps: filter
#> (24/29) building maps: constraint
#> (25/29) base-year pin: 52 object(s) in 2025
#> (26/29) prune: dropping flagged default-valued rows
#> (27/29) building maps: cost aggregation
#> (28/29) validating parameters
#> (29/29) computing model-size summary
#> ----------------------------------------------------------------------
#> dimensions: 18 regions, 13 commodities, 73 processes, 4 years, 101 timeslices
#> size: scenario 'REF'
#>   dimensions : 226 parameters, 392 maps, 19 sets
#>   param rows : 162,225
#>   estimate   : ~238,661 variables, ~272,414 constraints (from gating maps)
#> ----------------------------------------------------------------------
#> Scenario 'REF' interpolated  (in memory, 45.8 Mb, 10.3s)
scen
#> Name:  REF 
#> Model:
#> Name:  TOPIA 

# `fold = TRUE` substitutes constant parameters into the equations, which
# shrinks what the backend has to read
size(interpolate_model(mod, name = "FOLDED", fold = TRUE))
#> 
#> == interpolate_model: FOLDED =========================================
#> project:   energyRt
#> model:     TOPIA (in memory)
#> storage:   in memory, auto-switch to disk at 18.9 GB
#> sparse:    TRUE
#> prune:     TRUE
#> fold:      region, timeslice, year
#> validate:  TRUE
#> base year: 2025, included, fixed capacity
#> ----------------------------------------------------------------------
#> (2/30) checking declarations
#> sampled calendar "d365_h24_1dps": rows of 8664 timeslice(s) outside it dropped, in 4 object(s)
#> Cost declared at a coarse geoscale level:
#>   TBD_COA_Z4_Z3@invcost: Z3, Z4
#>   TBD_COA_Z4_Z5@invcost: Z4, Z5
#>   TBD_GAS_Z2_Z3@invcost: Z2, Z3
#> The cost is charged ONCE at that cell rather than at each child region, and is discounted at the children's rate. That is usually what a national cost datum means -- said here because it is a different number from naming the children individually.
#> (3/30) expanding vintage/cluster variants
#> Expanding variants: 8 processes into 39 (SUP_COA, SUP_GAS, SUP_BIO, ..., H2PEM (8 total))
#>   SUP_COA into SUP_COA_CLS1, SUP_COA_CLS2, SUP_COA_CLS3
#>   SUP_GAS into SUP_GAS_CLS1, SUP_GAS_CLS2, SUP_GAS_CLS3
#>   ... 6 more; verbose = 2 lists all
#> (4/30) deriving storage part stock from fixed ratios
#>   6 part stock value(s) derived from fixed ratios in 2 storage object(s): STG_HYD, STG_ELC_VIN2025
#> (5/30) materializing commodity clusters
#> (6/30) materializing weather clusters
#> (7/30) materializing weather transforms
#> (8/30) collecting sets: object names
#> (9/30) collecting sets: process classes
#> (10/30) collecting sets: timeframes
#> (11/30) collecting sets: process inputs/outputs
#> (12/30) collecting sets: membership comm sets
#> (13/30) collecting sets: process regions
#> (14/30) building maps: membership + closure
#> (15/30) collecting sets: invest/stock windows
#> (16/30) settings parameters (discount, period length, timeslice share)
#> (17/30) building maps: calendar + lifespan
#> (18/30) ob2mi: interpolating 93 model objects
#> (19/30) interpolating parameters over milestone years
#> (20/30) calendar-filter: restricting parameters to declared timeslices
#> (21/30) computing equivalent annual costs (EAC)
#> (22/30) building maps: value
#> (23/30) building maps: filter
#> (24/30) building maps: constraint
#> (25/30) base-year pin: 52 object(s) in 2025
#> (26/30) prune: dropping flagged default-valued rows
#> (27/30) fold: folding region, timeslice, year
#> (28/30) building maps: cost aggregation
#> (29/30) validating parameters
#> (30/30) computing model-size summary
#> ----------------------------------------------------------------------
#> dimensions: 18 regions, 13 commodities, 73 processes, 4 years, 101 timeslices
#> size: scenario 'FOLDED'
#>   dimensions : 226 parameters, 392 maps, 19 sets
#>   param rows : 7,080  (fold step: 23,848 -> 7,080, saved 16,768 = 70%)
#>   folded dims: region=33  timeslice=20  year=23
#>   estimate   : ~238,661 variables, ~272,414 constraints (from gating maps)
#> ----------------------------------------------------------------------
#> Scenario 'FOLDED' interpolated  (in memory, 39.5 Mb, 10.8s)
#> size: scenario 'FOLDED'
#>   memory     : 39.5 Mb
#>   dimensions : 226 parameters, 392 maps, 19 sets
#>   param rows : 7,080  (fold step: 23,848 -> 7,080, saved 16,768 = 70%)
#>   folded dims: region=33  timeslice=20  year=23
#>   estimate   : ~238,661 variables, ~272,414 constraints (from gating maps)
#>   top parameters by rows:
#>     pWeather          4,756
#>     pSupAva             332
#>     pTimesliceAgg       297
#>     pTechStock          175
#>     pSupCost            172
#>     pTechStockSurv      147
#>     pTimesliceShare     101
#>     pTimesliceWeight    101
#>     pTechFixom           96
#>     pTechInvcost         96
#>     pTechCap2AInp        60
#>     pDiscountFactor      51
#>     pStorageInp2out      48
#>     pStorageDuration     48
#>     pTechAf              41
# }
```
