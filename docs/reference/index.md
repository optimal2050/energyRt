# Package index

## Model components

The S4 classes a model is made of. Each is built by its `new*()`
constructor below and carries its data in slots.

- [`class-calendar`](https://energyRt.org/reference/class-calendar.md) :
  An S4 class to represent sub-annual time resolution structure.
- [`class-commodity`](https://energyRt.org/reference/class-commodity.md)
  : An S4 class to represent a commodity
- [`class-config`](https://energyRt.org/reference/class-config.md) : An
  S4 class to represent default model configuration.
- [`class-constraint`](https://energyRt.org/reference/class-constraint.md)
  [`class-summand`](https://energyRt.org/reference/class-constraint.md)
  [`summand-class`](https://energyRt.org/reference/class-constraint.md)
  : An S4 class to represent a custom constraint.
- [`class-costs`](https://energyRt.org/reference/class-costs.md) : An S4
  class to add costs to objective function
- [`class-demand`](https://energyRt.org/reference/class-demand.md) : An
  S4 class to declare a demand in the model
- [`class-export`](https://energyRt.org/reference/class-export.md) : An
  S4 class to represent commodity export to the rest of the world.
- [`class-horizon`](https://energyRt.org/reference/class-horizon.md) :
  An S4 class to represent model/scenario planning horizon with
  intervals (year-steps)
- [`class-import`](https://energyRt.org/reference/class-import.md) : An
  S4 class to represent commodity import from the rest of the world.
- [`class-model`](https://energyRt.org/reference/class-model.md)
  [`model`](https://energyRt.org/reference/class-model.md) : An S4 class
  to represent model
- [`class-modInp`](https://energyRt.org/reference/class-modInp.md) : An
  S4 class to represent model input
- [`class-modOut`](https://energyRt.org/reference/class-modOut.md) : An
  S4 class to store results of a solved scenario
- [`class-parameter`](https://energyRt.org/reference/class-parameter.md)
  : An S4 class to specify the model set or parameter
- [`class-repository`](https://energyRt.org/reference/class-repository.md)
  : An S4 class to store the model objects.
- [`class-scenario`](https://energyRt.org/reference/class-scenario.md)
  [`scenario`](https://energyRt.org/reference/class-scenario.md) : An S4
  class to represent scenario, an interpolated and/or solved model.
- [`class-settings`](https://energyRt.org/reference/class-settings.md) :
  An S4 class to represent scenario settings
- [`class-technology`](https://energyRt.org/reference/class-technology.md)
  : An S4 class to represent technology
- [`class-trade`](https://energyRt.org/reference/class-trade.md) : An S4
  class to represent inter-regional trade
- [`class-variable`](https://energyRt.org/reference/class-variable.md) :
  An S4 class to specify a model variable
- [`class-weather`](https://energyRt.org/reference/class-weather.md) :
  S4 class to represent weather factors
- [`storage-class`](https://energyRt.org/reference/class-storage.md) :
  An S4 class to represent storage type of technological process.
- [`subsidy-class`](https://energyRt.org/reference/class-subsidy.md) :
  An S4 class to represent a commodity subsidy
- [`tax-class`](https://energyRt.org/reference/class-tax.md) : An S4
  class to represent a commodity tax
- [`supply-class`](https://energyRt.org/reference/supply-class.md) : An
  S4 class to represent a supply of a commodity
- [`energyRt-validity`](https://energyRt.org/reference/energyRt-validity.md)
  : Object construction and validity in energyRt

## Building a model

Constructors for the objects above, the repository that holds them, and
the model that binds them to a calendar, regions and a horizon.

- [`newModel()`](https://energyRt.org/reference/newModel.md)
  [`setHorizon(`*`<model>`*`)`](https://energyRt.org/reference/newModel.md)
  [`getHorizon(`*`<model>`*`)`](https://energyRt.org/reference/newModel.md)
  : Create new model object
- [`newRepository()`](https://energyRt.org/reference/newRepository.md) :
  A constructor for the repository class
- [`newCommodity()`](https://energyRt.org/reference/newCommodity.md) :
  Create new commodity object
- [`newTechnology()`](https://energyRt.org/reference/technology.md)
  [`update(`*`<technology>`*`)`](https://energyRt.org/reference/technology.md)
  : Create a new "technology" object.
- [`newStorage()`](https://energyRt.org/reference/storage.md) : Create
  new storage object
- [`newSupply()`](https://energyRt.org/reference/newSupply.md) :
  Constructor for supply object.
- [`newDemand()`](https://energyRt.org/reference/newDemand.md)
  [`update(`*`<demand>`*`)`](https://energyRt.org/reference/newDemand.md)
  : Create new demand object
- [`newTrade()`](https://energyRt.org/reference/newTrade.md) : Create
  new trade object
- [`newACLine()`](https://energyRt.org/reference/newACLine.md) : Create
  an AC transmission line
- [`newDCLink()`](https://energyRt.org/reference/newDCLink.md) : Create
  a DC transmission link
- [`newImport()`](https://energyRt.org/reference/newImport.md) : Create
  new export object
- [`newExport()`](https://energyRt.org/reference/newExport.md)
  [`update(`*`<export>`*`)`](https://energyRt.org/reference/newExport.md)
  : Create new export object
- [`newWeather()`](https://energyRt.org/reference/newWeather.md)
  [`update(`*`<weather>`*`)`](https://energyRt.org/reference/newWeather.md)
  : Create new weather object
- [`newConstraint()`](https://energyRt.org/reference/newConstraint.md) :
  Create constraint object to add custom constraints to the model.
- [`newCosts()`](https://energyRt.org/reference/newCosts.md) : Create
  new costs object
- [`newTax()`](https://energyRt.org/reference/newTax.md) : Create a new
  tax object
- [`newSubsidy()`](https://energyRt.org/reference/newSubsidy.md) :
  Create a new subsidy object
- [`newScenario()`](https://energyRt.org/reference/newScenario.md) :
  Generate a new scenario object
- [`newRegistry()`](https://energyRt.org/reference/registry.md)
  [`load_registry()`](https://energyRt.org/reference/registry.md)
  [`save_registry()`](https://energyRt.org/reference/registry.md)
  [`add_to_registry()`](https://energyRt.org/reference/registry.md)
  [`add(`*`<en_registry>`*`)`](https://energyRt.org/reference/registry.md)
  [`summary(`*`<en_registry>`*`)`](https://energyRt.org/reference/registry.md)
  [`find_in_registry()`](https://energyRt.org/reference/registry.md)
  [`refresh_registry()`](https://energyRt.org/reference/registry.md) :
  Project registry of models, scenarios, and runs
- [`add(`*`<repository>`*`)`](https://energyRt.org/reference/add.md)
  [`add(`*`<model>`*`)`](https://energyRt.org/reference/add.md) : Add an
  object to the model's repository
- [`update(`*`<supply>`*`)`](https://energyRt.org/reference/update.md)
  [`update(`*`<storage>`*`)`](https://energyRt.org/reference/update.md)
  [`update(`*`<trade>`*`)`](https://energyRt.org/reference/update.md)
  [`update(`*`<import>`*`)`](https://energyRt.org/reference/update.md) :
  Update supply object
- [`update(`*`<model>`*`)`](https://energyRt.org/reference/update-model-method.md)
  : Update a model's elements and the frames they are declared at
- [`asSupplyCurve()`](https://energyRt.org/reference/supply-curve.md)
  [`asImportCurve()`](https://energyRt.org/reference/supply-curve.md)
  [`asExportCurve()`](https://energyRt.org/reference/supply-curve.md) :
  Stepped supply, export and import curves
- [`lossTranches()`](https://energyRt.org/reference/lossTranches.md) :
  Loss tranches for a transmission line
- [`combine_vintages()`](https://energyRt.org/reference/combine_vintages.md)
  : Combine per-vintage technology objects into one vintaged technology

## Time resolution

Calendars and horizons. The shipped `calendars` catalog is generated
with the sibling *timescales* package;
[`newCalendar()`](https://energyRt.org/reference/newCalendar.md) builds
your own.

- [`newCalendar()`](https://energyRt.org/reference/newCalendar.md) :
  Generate a new calendar object from
- [`newHorizon()`](https://energyRt.org/reference/newHorizon.md)
  [`update(`*`<horizon>`*`)`](https://energyRt.org/reference/newHorizon.md)
  [`setHorizon(`*`<config>`*`)`](https://energyRt.org/reference/newHorizon.md)
  [`update(`*`<config>`*`)`](https://energyRt.org/reference/newHorizon.md)
  : Create a new object of class 'horizon'
- [`en_calendars`](https://energyRt.org/reference/en_calendars.md) :
  Example calendars
- [`en_horizons`](https://energyRt.org/reference/en_horizons.md) :
  Example planning horizons
- [`tsl_sets`](https://energyRt.org/reference/timeslices.md)
  [`tsl_levels`](https://energyRt.org/reference/timeslices.md) : Sets of
  the common formats with structure
- [`make_timetable()`](https://energyRt.org/reference/calendar.md) :
  Create timetable of time-timeslices from given structure as a list
- [`upgrade_model_calendar()`](https://energyRt.org/reference/upgrade_model_calendar.md)
  : Bring a calendar to the current form
- [`recast_model_calendar()`](https://energyRt.org/reference/recast_model_calendar.md)
  : Recast a model onto another calendar
- [`setCalendar(`*`<config>`*`)`](https://energyRt.org/reference/setCalendar.md)
  [`setCalendar(`*`<model>`*`)`](https://energyRt.org/reference/setCalendar.md)
  [`setCalendar(`*`<scenario>`*`)`](https://energyRt.org/reference/setCalendar.md)
  [`getCalendar(`*`<config>`*`)`](https://energyRt.org/reference/setCalendar.md)
  [`getCalendar(`*`<model>`*`)`](https://energyRt.org/reference/setCalendar.md)
  [`getCalendar(`*`<scenario>`*`)`](https://energyRt.org/reference/setCalendar.md)
  : Set or get a model's calendar, for every year or for particular
  years
- [`getYearCalendars()`](https://energyRt.org/reference/getYearCalendars.md)
  : Calendars by milestone year
- [`autoplot(`*`<calendar>`*`)`](https://energyRt.org/reference/plot_calendar_method.md)
  : Visualize a Calendar object
- [`autoplot(`*`<horizon>`*`)`](https://energyRt.org/reference/plot_horizon_method.md)
  : Visualize a Horizon object
- [`year_label()`](https://energyRt.org/reference/year_label.md) :
  Display labels of the model's milestone years

## Space resolution

Multi-level regions. A commodity declares the level it balances on, and
coarse balances roll up without a `trade` route for every pair.

- [`setGeoscale(`*`<config>`*`)`](https://energyRt.org/reference/setGeoscale.md)
  [`getGeoscale(`*`<config>`*`)`](https://energyRt.org/reference/setGeoscale.md)
  [`setGeoscale(`*`<model>`*`)`](https://energyRt.org/reference/setGeoscale.md)
  [`getGeoscale(`*`<model>`*`)`](https://energyRt.org/reference/setGeoscale.md)
  [`setGeoscale(`*`<scenario>`*`)`](https://energyRt.org/reference/setGeoscale.md)
  [`getGeoscale(`*`<scenario>`*`)`](https://energyRt.org/reference/setGeoscale.md)
  : Attach or read a model's geoscale

- [`get_process_groups()`](https://energyRt.org/reference/get_process_groups.md)
  : Technologies that may be merged into one clustered object

- [`process_cluster_sweep()`](https://energyRt.org/reference/process_cluster_sweep.md)
  :

  Sweep a technology family's clusterings, to choose `k` by looking

- [`model_clusters()`](https://energyRt.org/reference/model_clusters.md)
  : The clustering behind an aggregated model

- [`check_geoscale_regions()`](https://energyRt.org/reference/check_geoscale_regions.md)
  : Check a geoscale against the model's declared regions

- [`write_script()`](https://energyRt.org/reference/energyRt-deprecated.md)
  [`plot_map()`](https://energyRt.org/reference/energyRt-deprecated.md)
  [`plot_heatmap()`](https://energyRt.org/reference/energyRt-deprecated.md)
  [`plot_trade_map()`](https://energyRt.org/reference/energyRt-deprecated.md)
  [`plot_trade_network()`](https://energyRt.org/reference/energyRt-deprecated.md)
  [`plot_share_frontier()`](https://energyRt.org/reference/energyRt-deprecated.md)
  [`plot_geoscale()`](https://energyRt.org/reference/energyRt-deprecated.md)
  [`set_gdxlib_path()`](https://energyRt.org/reference/energyRt-deprecated.md)
  [`get_gdxlib_path()`](https://energyRt.org/reference/energyRt-deprecated.md)
  [`model_size()`](https://energyRt.org/reference/energyRt-deprecated.md)
  : Deprecated names

- [`get_region()`](https://energyRt.org/reference/get_region.md) :
  Collect the regions an object operates in

- [`subset_model_regions()`](https://energyRt.org/reference/subset_model_regions.md)
  : Restrict a model to a region subset

- [`is_separable()`](https://energyRt.org/reference/is_separable.md) :
  Can these regions be separated from the model?

- [`aggregate_model_regions()`](https://energyRt.org/reference/aggregate_model_regions.md)
  : Aggregate a model to a coarser set of regions

- [`check_model_levels()`](https://energyRt.org/reference/check_model_levels.md)
  : Check declared resolutions against the commodities they serve

- [`verify_aggregation()`](https://energyRt.org/reference/verify_aggregation.md)
  : Check what an aggregation conserved

## Commodity and process scales

Nested groups of commodities and processes, by the rows of an energy
balance.

- [`getCommodityScale()`](https://energyRt.org/reference/process_scale.md)
  [`getProcessScale()`](https://energyRt.org/reference/process_scale.md)
  [`setCommodityScale()`](https://energyRt.org/reference/process_scale.md)
  [`setProcessScale()`](https://energyRt.org/reference/process_scale.md)
  : Process and commodity scales

## Process specifications

Portable YAML/JSON process definitions, and the interactive designer.

- [`process_from_spec()`](https://energyRt.org/reference/process_from_spec.md)
  : Build a process object from a spec

- [`process_to_spec()`](https://energyRt.org/reference/process_to_spec.md)
  : Export a process object as a spec list

- [`process_spec_code()`](https://energyRt.org/reference/process_spec_code.md)
  : The constructor call equivalent to a process spec, as text

- [`process_spec_issues()`](https://energyRt.org/reference/process_spec_issues.md)
  : Validate a process spec and report issues

- [`read_process_spec()`](https://energyRt.org/reference/read_process_spec.md)
  : Read and validate a process spec

- [`process_designer()`](https://energyRt.org/reference/process_designer.md)
  : Launch the process designer

- [`read_technology_xlsx()`](https://energyRt.org/reference/read_technology_xlsx.md)
  :

  Read `technology` object(s) from an Excel workbook

- [`write_technology_xlsx()`](https://energyRt.org/reference/write_technology_xlsx.md)
  :

  Write `technology` object(s) to an Excel workbook

## Interpolate, write, solve, read

The core pipeline, in stage order.
[`solve_model()`](https://energyRt.org/reference/solve_model.md) runs
the whole sequence; the separate verbs let a stage be inspected, re-run,
or handed to a solver outside R and collected later.

- [`interpolate_model()`](https://energyRt.org/reference/interpolate_model.md)
  [`interpolate(`*`<model>`*`)`](https://energyRt.org/reference/interpolate_model.md)
  : Interpolate a model into a solver-ready scenario
- [`write_model()`](https://energyRt.org/reference/write_model.md) :
  Write a scenario's model and data files for a solver
- [`write()`](https://energyRt.org/reference/write-generic.md) : Write a
  scenario's model, or anything else
- [`round_scenario()`](https://energyRt.org/reference/round-scenario.md)
  [`round(`*`<scenario>`*`)`](https://energyRt.org/reference/round-scenario.md)
  : Round an interpolated scenario's numbers, and strip the ones too
  small to mean
- [`solve_model()`](https://energyRt.org/reference/solve_model.md)
  [`solve_scenario()`](https://energyRt.org/reference/solve_model.md)
  [`solve(`*`<model>`*`,`*`<character>`*`)`](https://energyRt.org/reference/solve_model.md)
  : Solve a model or an interpolated scenario
- [`read_solution()`](https://energyRt.org/reference/read.md)
  [`read(`*`<scenario>`*`)`](https://energyRt.org/reference/read.md) :
  Read a solved run's solution into a scenario
- [`read_sequence()`](https://energyRt.org/reference/read_sequence.md) :
  Rebuild a solve sequence from the variants on disk
- [`setObjectiveWeights()`](https://energyRt.org/reference/setObjectiveWeights.md)
  : Weight the objective by milestone year and by region
- [`with_solver_log()`](https://energyRt.org/reference/with_solver_log.md)
  : Send the solver's progress log to a file

## multimod

Converting an interpolated scenario into a
[multimod](https://github.com/optimal2050/multimod) model, which can
then be rendered to any backend multimod supports or assembled straight
into a matrix and solved. multimod is a suggested package; these are
no-ops without it.

- [`as_multimod(`*`<scenario>`*`)`](https://energyRt.org/reference/as_multimod.scenario.md)
  : Build a multimod model from an interpolated scenario
- [`multimod_import_data()`](https://energyRt.org/reference/multimod_import_data.md)
  : Import energyRt scenario data into a multimod model
- [`multimod_import_log()`](https://energyRt.org/reference/multimod_import_log.md)
  : Get data import log from model
- [`multimod_unmatched()`](https://energyRt.org/reference/multimod_unmatched.md)
  : Show unmatched elements
- [`multimod_from_energyRt()`](https://energyRt.org/reference/multimod_from_energyRt.md)
  : Build a multimod model from an interpolated energyRt scenario
- [`mm_run()`](https://energyRt.org/reference/mm_run.md) : Solve a
  written matrix in its own process

## Solver configuration

Choosing a backend and pointing energyRt at it.

- [`get_default_solver()`](https://energyRt.org/reference/default_solver.md)
  [`set_default_solver()`](https://energyRt.org/reference/default_solver.md)
  : Default solver
- [`set_solver_path()`](https://energyRt.org/reference/solver_path.md)
  [`get_solver_path()`](https://energyRt.org/reference/solver_path.md) :
  Set or get the path to a solver toolchain
- [`set_gams_path()`](https://energyRt.org/reference/solver.md)
  [`get_gams_path()`](https://energyRt.org/reference/solver.md)
  [`set_glpk_path()`](https://energyRt.org/reference/solver.md)
  [`get_glpk_path()`](https://energyRt.org/reference/solver.md)
  [`set_julia_path()`](https://energyRt.org/reference/solver.md)
  [`get_julia_path()`](https://energyRt.org/reference/solver.md)
  [`set_python_path()`](https://energyRt.org/reference/solver.md)
  [`get_python_path()`](https://energyRt.org/reference/solver.md) : Set
  the GAMS directory
- [`get_exchange_format()`](https://energyRt.org/reference/exchange_format.md)
  [`set_exchange_format()`](https://energyRt.org/reference/exchange_format.md)
  [`get_exchange_compression()`](https://energyRt.org/reference/exchange_format.md)
  [`set_exchange_compression()`](https://energyRt.org/reference/exchange_format.md)
  [`get_exchange_compression_level()`](https://energyRt.org/reference/exchange_format.md)
  [`set_exchange_compression_level()`](https://energyRt.org/reference/exchange_format.md)
  : Solver data-exchange options
- [`get_save_format()`](https://energyRt.org/reference/save_format.md)
  [`set_save_format()`](https://energyRt.org/reference/save_format.md)
  [`get_save_compression()`](https://energyRt.org/reference/save_format.md)
  [`set_save_compression()`](https://energyRt.org/reference/save_format.md)
  [`get_save_compression_level()`](https://energyRt.org/reference/save_format.md)
  [`set_save_compression_level()`](https://energyRt.org/reference/save_format.md)
  [`get_save_dictionary()`](https://energyRt.org/reference/save_format.md)
  [`set_save_dictionary()`](https://energyRt.org/reference/save_format.md)
  : Format of saved tables

## Remote and cloud solving

Solving where you are not: the NEOS server for GAMS/CPLEX without a
local licence, and GPU/cloud execution for models too large for a
laptop.

- [`neos_ping()`](https://energyRt.org/reference/neos.md)
  [`neos_list_solvers()`](https://energyRt.org/reference/neos.md) : NEOS
  Server client (query the remote solver service)
- [`get_neos_email()`](https://energyRt.org/reference/neos_email.md)
  [`set_neos_email()`](https://energyRt.org/reference/neos_email.md) :
  NEOS submission email

## Solve strategies

Sequences of solves — recursive milestone-by-milestone, sampled
calendars, decomposition, and guided target-seeking — with their
primitives.

- [`solve_recursive()`](https://energyRt.org/reference/solve_recursive.md)
  : Solve a model recursively, milestone by milestone
- [`solve_by_sample()`](https://energyRt.org/reference/solve_by_sample.md)
  : Solve a model on samples of its calendar
- [`solve_by_region()`](https://energyRt.org/reference/solve_by_region.md)
  : Solve a model region by region
- [`solve_guided()`](https://energyRt.org/reference/solve_guided.md) :
  Solve a model with guided perfect foresight
- [`horizon_windows()`](https://energyRt.org/reference/horizon_windows.md)
  : Split a horizon into sequential solve windows
- [`solution_ledger()`](https://energyRt.org/reference/solution_ledger.md)
  : Extract the carry-forward ledger from a solved scenario
- [`apply_ledger()`](https://energyRt.org/reference/apply_ledger.md) :
  Apply a carry ledger to a model
- [`recursive_objective()`](https://energyRt.org/reference/recursive_objective.md)
  : Globally discounted total cost of a recursive sequence
- [`sequence_coverage()`](https://energyRt.org/reference/sequence_coverage.md)
  : What a solve sequence covered
- [`calendar_samples()`](https://energyRt.org/reference/calendar_samples.md)
  : Build a calendar-sample specification
- [`sample_calendar()`](https://energyRt.org/reference/sample_calendar.md)
  : Build a calendar from a sample of another's timeslices
- [`sample_summary()`](https://energyRt.org/reference/sample_summary.md)
  : Summarise an ensemble across samples
- [`boundary_window()`](https://energyRt.org/reference/boundary_window.md)
  : A generic boundary trade window
- [`guided_windows()`](https://energyRt.org/reference/guided_windows.md)
  : Two-milestone windows for a guided solve
- [`guided_gap()`](https://energyRt.org/reference/guided_gap.md) : Cost
  of the guidance
- [`solution_targets()`](https://energyRt.org/reference/solution_targets.md)
  : Capacity targets from a solved scenario
- [`apply_targets()`](https://energyRt.org/reference/apply_targets.md) :
  Impose capacity targets on a model

## Reading results

Getting tidy data out of a solved scenario.

- [`getData()`](https://energyRt.org/reference/getData.md) : Extract
  data from energyRt objects

- [`commodity_balance()`](https://energyRt.org/reference/commodity_balance.md)
  : Commodity balance of a solved scenario

- [`energy_balance()`](https://energyRt.org/reference/energy_balance.md)
  [`print(`*`<energy_balance>`*`)`](https://energyRt.org/reference/energy_balance.md)
  [`autoplot(`*`<energy_balance>`*`)`](https://energyRt.org/reference/energy_balance.md)
  : Energy balance of a solved scenario

- [`dual_price()`](https://energyRt.org/reference/dual_price.md) :
  Prices of commodities from the duals of the balance

- [`get_variable()`](https://energyRt.org/reference/get_variable.md) :
  Get one solved variable from a scenario

- [`get_weather()`](https://energyRt.org/reference/get_weather.md) :
  Collect the weather objects an object refers to

- [`getMix()`](https://energyRt.org/reference/getMix.md) : Extract a
  tidy mix (generation, capacity, fuel) from a solved scenario

- [`getCosts()`](https://energyRt.org/reference/getCosts.md) : Costs of
  a solved scenario

- [`objective_weights()`](https://energyRt.org/reference/objective_weights.md)
  : The objective, weighted and unweighted

- [`getObject()`](https://energyRt.org/reference/getObject.md) :
  Retrieve model objects from a repository, model or scenario

- [`getUnit()`](https://energyRt.org/reference/getUnit.md) : Unit of an
  object's own measure

- [`getScenario()`](https://energyRt.org/reference/accessors.md)
  [`getModel()`](https://energyRt.org/reference/accessors.md)
  [`getRepository()`](https://energyRt.org/reference/accessors.md)
  [`getDataset()`](https://energyRt.org/reference/accessors.md)
  [`open_project()`](https://energyRt.org/reference/accessors.md)
  [`create_project()`](https://energyRt.org/reference/accessors.md) :
  Access registered scenarios, models, repositories, and datasets by
  name

- [`getVariants()`](https://energyRt.org/reference/getVariants.md) :
  Process variants of a solved (or interpolated) scenario

- [`variantSummary()`](https://energyRt.org/reference/variantSummary.md)
  : Summarise a result variable across technology variants

- [`findData()`](https://energyRt.org/reference/findData.md) :

  Performs search for available data in *scenario* object.

- [`find_in_model()`](https://energyRt.org/reference/find_in_model.md) :
  Find where value(s) are stored across a model's objects

- [`findDuplicates()`](https://energyRt.org/reference/findDuplicates.md)
  : Function to find duplicated values in interpolated scenario.

- [`size()`](https://energyRt.org/reference/size.md) : Size of an object

## Levelized cost

Pricing a technology a-priori (screening LCOE) or ex-post from a solved
scenario.

- [`levcost()`](https://energyRt.org/reference/levcost.md) : Levelized
  cost of commodity production
- [`tech_share_frontier()`](https://energyRt.org/reference/tech_share_frontier.md)
  : Extract feasible share ranges for grouped inputs/outputs
- [`write_script()`](https://energyRt.org/reference/energyRt-deprecated.md)
  [`plot_map()`](https://energyRt.org/reference/energyRt-deprecated.md)
  [`plot_heatmap()`](https://energyRt.org/reference/energyRt-deprecated.md)
  [`plot_trade_map()`](https://energyRt.org/reference/energyRt-deprecated.md)
  [`plot_trade_network()`](https://energyRt.org/reference/energyRt-deprecated.md)
  [`plot_share_frontier()`](https://energyRt.org/reference/energyRt-deprecated.md)
  [`plot_geoscale()`](https://energyRt.org/reference/energyRt-deprecated.md)
  [`set_gdxlib_path()`](https://energyRt.org/reference/energyRt-deprecated.md)
  [`get_gdxlib_path()`](https://energyRt.org/reference/energyRt-deprecated.md)
  [`model_size()`](https://energyRt.org/reference/energyRt-deprecated.md)
  : Deprecated names
- [`clear_levcost_cache()`](https://energyRt.org/reference/clear_levcost_cache.md)
  : Clear cached levcost results
- [`list_levcost()`](https://energyRt.org/reference/list_levcost.md) :
  List cached levelized costs
- [`storage_duration()`](https://energyRt.org/reference/storage_duration.md)
  : Split a storage level into duration bands

## Reporting

Rendered datasheets for models, scenarios and processes.

- [`report()`](https://energyRt.org/reference/report.md) : Generate a
  summary report for an energyRt object
- [`report_html()`](https://energyRt.org/reference/report_html.md) :
  Generate an HTML report for an energyRt object
- [`report_pdf()`](https://energyRt.org/reference/report_pdf.md) :
  Generate a PDF report for an energyRt object
- [`report_docx()`](https://energyRt.org/reference/report_docx.md) :
  Generate a Word report for an energyRt object
- [`report_tex()`](https://energyRt.org/reference/report_tex.md) :
  Generate a LaTeX report for an energyRt object
- [`report_templates()`](https://energyRt.org/reference/report_templates.md)
  : List the available report templates
- [`report_output()`](https://energyRt.org/reference/report_helpers.md)
  [`report_setup()`](https://energyRt.org/reference/report_helpers.md)
  [`report_layout()`](https://energyRt.org/reference/report_helpers.md)
  [`report_esc()`](https://energyRt.org/reference/report_helpers.md)
  [`report_fmt_val()`](https://energyRt.org/reference/report_helpers.md)
  [`report_img()`](https://energyRt.org/reference/report_helpers.md)
  [`report_img_row()`](https://energyRt.org/reference/report_helpers.md)
  [`report_pagebreak()`](https://energyRt.org/reference/report_helpers.md)
  [`report_fig_height()`](https://energyRt.org/reference/report_helpers.md)
  [`report_plot_png()`](https://energyRt.org/reference/report_helpers.md)
  [`report_fig()`](https://energyRt.org/reference/report_helpers.md)
  [`report_sec()`](https://energyRt.org/reference/report_helpers.md)
  [`report_tbl()`](https://energyRt.org/reference/report_helpers.md)
  [`report_css()`](https://energyRt.org/reference/report_helpers.md)
  [`report_header()`](https://energyRt.org/reference/report_helpers.md)
  : Report template helpers
- [`object_tree()`](https://energyRt.org/reference/object_tree.md) : The
  structure of an energyRt object
- [`list_reports()`](https://energyRt.org/reference/list_reports.md) :
  List rendered reports
- [`clear_report_cache()`](https://energyRt.org/reference/clear_report_cache.md)
  : Delete rendered reports
- [`set_reports_path()`](https://energyRt.org/reference/reports_path.md)
  [`get_reports_path()`](https://energyRt.org/reference/reports_path.md)
  [`set_levcost_cache_path()`](https://energyRt.org/reference/reports_path.md)
  [`get_levcost_cache_path()`](https://energyRt.org/reference/reports_path.md)
  : Report and levcost output locations

## Comparison

Compare scenarios’ solved results (or runs of one scenario), models’
declarations, and interpolated model inputs.

- [`compare_inputs()`](https://energyRt.org/reference/compare_inputs.md)
  [`print(`*`<inputs_cmp>`*`)`](https://energyRt.org/reference/compare_inputs.md)
  : Compare two scenarios' model inputs
- [`compare_interp_settings()`](https://energyRt.org/reference/compare_interp_settings.md)
  : Compare interpolation settings (size & build time) for a model
- [`compare_models()`](https://energyRt.org/reference/compare_models.md)
  [`print(`*`<models_cmp>`*`)`](https://energyRt.org/reference/compare_models.md)
  : Compare two models' contents
- [`compare_scenarios()`](https://energyRt.org/reference/compare_scenarios.md)
  [`print(`*`<scenarios_cmp>`*`)`](https://energyRt.org/reference/compare_scenarios.md)
  [`autoplot(`*`<scenarios_cmp>`*`)`](https://energyRt.org/reference/compare_scenarios.md)
  [`plot(`*`<scenarios_cmp>`*`)`](https://energyRt.org/reference/compare_scenarios.md)
  : Compare solved scenarios (or runs of one scenario)
- [`compare_solve_settings()`](https://energyRt.org/reference/compare_solve_settings.md)
  : Compare interpolation settings AND solvers for a model

## Visualisation

Plots and diagrams.

- [`autoplot(`*`<commodity>`*`)`](https://energyRt.org/reference/autoplot.commodity.md)
  : Visualize a Commodity object
- [`autoplot(`*`<levcost_variants>`*`)`](https://energyRt.org/reference/autoplot.levcost_variants.md)
  : Compare levelized cost across a technology's variant grid
- [`autoplot(`*`<tax>`*`)`](https://energyRt.org/reference/autoplot.lever.md)
  [`autoplot(`*`<subsidy>`*`)`](https://energyRt.org/reference/autoplot.lever.md)
  [`autoplot(`*`<constraint>`*`)`](https://energyRt.org/reference/autoplot.lever.md)
  : Plot a tax, subsidy or custom constraint over years
- [`autoplot(`*`<supply>`*`)`](https://energyRt.org/reference/autoplot.process.md)
  [`autoplot(`*`<import>`*`)`](https://energyRt.org/reference/autoplot.process.md)
  [`autoplot(`*`<export>`*`)`](https://energyRt.org/reference/autoplot.process.md)
  [`autoplot(`*`<technology>`*`)`](https://energyRt.org/reference/autoplot.process.md)
  [`autoplot(`*`<storage>`*`)`](https://energyRt.org/reference/autoplot.process.md)
  : Visualize a process object over years
- [`autoplot(`*`<scenario>`*`)`](https://energyRt.org/reference/autoplot.scenario.md)
  : Plot mixes from a solved scenario
- [`autoplot(`*`<by_sample>`*`)`](https://energyRt.org/reference/autoplot.sequence.md)
  [`autoplot(`*`<by_region>`*`)`](https://energyRt.org/reference/autoplot.sequence.md)
  [`autoplot(`*`<recursive>`*`)`](https://energyRt.org/reference/autoplot.sequence.md)
  [`autoplot(`*`<guided>`*`)`](https://energyRt.org/reference/autoplot.sequence.md)
  : Draw what a solve sequence covered
- [`compare_scenarios()`](https://energyRt.org/reference/compare_scenarios.md)
  [`print(`*`<scenarios_cmp>`*`)`](https://energyRt.org/reference/compare_scenarios.md)
  [`autoplot(`*`<scenarios_cmp>`*`)`](https://energyRt.org/reference/compare_scenarios.md)
  [`plot(`*`<scenarios_cmp>`*`)`](https://energyRt.org/reference/compare_scenarios.md)
  : Compare solved scenarios (or runs of one scenario)
- [`energy_balance()`](https://energyRt.org/reference/energy_balance.md)
  [`print(`*`<energy_balance>`*`)`](https://energyRt.org/reference/energy_balance.md)
  [`autoplot(`*`<energy_balance>`*`)`](https://energyRt.org/reference/energy_balance.md)
  : Energy balance of a solved scenario
- [`gg_trade_map()`](https://energyRt.org/reference/gg_trade_map.md)
  [`autoplot(`*`<trade>`*`)`](https://energyRt.org/reference/gg_trade_map.md)
  : Map inter-regional trade routes
- [`autoplot(`*`<calendar>`*`)`](https://energyRt.org/reference/plot_calendar_method.md)
  : Visualize a Calendar object
- [`autoplot(`*`<horizon>`*`)`](https://energyRt.org/reference/plot_horizon_method.md)
  : Visualize a Horizon object
- [`reexports`](https://energyRt.org/reference/reexports.md)
  [`autoplot`](https://energyRt.org/reference/reexports.md) : Objects
  exported from other packages
- [`gg_heatmap()`](https://energyRt.org/reference/gg_heatmap.md) :
  Heatmap of timeslice-indexed values over a calendar
- [`gg_map()`](https://energyRt.org/reference/gg_map.md) : Map model
  results by region
- [`gg_share_frontier()`](https://energyRt.org/reference/gg_share_frontier.md)
  : Plot feasible share-mix diagram for technology inputs/outputs
- [`gg_trade_network()`](https://energyRt.org/reference/gg_trade_network.md)
  : Plot trade as a network: capacities and flows between regions
- [`gg_year_calendars()`](https://energyRt.org/reference/gg_year_calendars.md)
  : Calendars by milestone year, as a grid
- [`draw()`](https://energyRt.org/reference/draw.md)
  [`draw.technology()`](https://energyRt.org/reference/draw.md) : Draw a
  schematic representation of a process, a commodity or a weather
- [`write_script()`](https://energyRt.org/reference/energyRt-deprecated.md)
  [`plot_map()`](https://energyRt.org/reference/energyRt-deprecated.md)
  [`plot_heatmap()`](https://energyRt.org/reference/energyRt-deprecated.md)
  [`plot_trade_map()`](https://energyRt.org/reference/energyRt-deprecated.md)
  [`plot_trade_network()`](https://energyRt.org/reference/energyRt-deprecated.md)
  [`plot_share_frontier()`](https://energyRt.org/reference/energyRt-deprecated.md)
  [`plot_geoscale()`](https://energyRt.org/reference/energyRt-deprecated.md)
  [`set_gdxlib_path()`](https://energyRt.org/reference/energyRt-deprecated.md)
  [`get_gdxlib_path()`](https://energyRt.org/reference/energyRt-deprecated.md)
  [`model_size()`](https://energyRt.org/reference/energyRt-deprecated.md)
  : Deprecated names
- [`object_image()`](https://energyRt.org/reference/object_image.md) :
  Image or icon attached to a model object
- [`theme_energyRt()`](https://energyRt.org/reference/theme_energyRt.md)
  : energyRt's default ggplot theme
- [`ghost_options()`](https://energyRt.org/reference/ghost_options.md) :
  Geometry of the faded "ghost" vintages behind a drawn technology
- [`design()`](https://energyRt.org/reference/design.md) : Generate an R
  script that recreates an energyRt object

## Saving and loading

Models, repositories and scenarios on disk — Arrow-backed, so results
larger than memory stay readable.

- [`save_model()`](https://energyRt.org/reference/model_store.md)
  [`load_model()`](https://energyRt.org/reference/model_store.md) : Save
  a model to / load a model from the model store

- [`save_repository()`](https://energyRt.org/reference/repo_store.md)
  [`load_repository()`](https://energyRt.org/reference/repo_store.md) :
  Save a repository to / load a repository from the repository store

- [`save_scenario()`](https://energyRt.org/reference/save_scenario.md) :

  Save scenario object on disk in parquet format using `arrow` package.

- [`load_scenario()`](https://energyRt.org/reference/load_scenario.md)
  [`load_scenarios()`](https://energyRt.org/reference/load_scenario.md)
  : Load scenario (in progress)

- [`relink_scenario()`](https://energyRt.org/reference/relink_scenario.md)
  : Point a saved scenario at another model in the model store

- [`copy_scenario()`](https://energyRt.org/reference/copy_entry.md)
  [`move_scenario()`](https://energyRt.org/reference/copy_entry.md)
  [`copy_model()`](https://energyRt.org/reference/copy_entry.md)
  [`move_model()`](https://energyRt.org/reference/copy_entry.md)
  [`copy_repository()`](https://energyRt.org/reference/copy_entry.md)
  [`move_repository()`](https://energyRt.org/reference/copy_entry.md)
  [`copy_dataset()`](https://energyRt.org/reference/copy_entry.md)
  [`move_dataset()`](https://energyRt.org/reference/copy_entry.md) :
  Copy or move a stored scenario, model, repository or dataset

- [`copy_project()`](https://energyRt.org/reference/copy_project.md)
  [`move_project()`](https://energyRt.org/reference/copy_project.md) :
  Copy or move a project

- [`seal_model()`](https://energyRt.org/reference/seal.md)
  [`unseal_model()`](https://energyRt.org/reference/seal.md)
  [`seal_repository()`](https://energyRt.org/reference/seal.md)
  [`unseal_repository()`](https://energyRt.org/reference/seal.md)
  [`seal_dataset()`](https://energyRt.org/reference/seal.md)
  [`unseal_dataset()`](https://energyRt.org/reference/seal.md)
  [`seal_scenario()`](https://energyRt.org/reference/seal.md)
  [`unseal_scenario()`](https://energyRt.org/reference/seal.md)
  [`mark_delete()`](https://energyRt.org/reference/seal.md)
  [`unmark_delete()`](https://energyRt.org/reference/seal.md)
  [`delete_marked()`](https://energyRt.org/reference/seal.md) : Seal and
  unseal store entries; mark them for deletion

- [`get_status()`](https://energyRt.org/reference/get_status.md)
  [`print(`*`<en_status>`*`)`](https://energyRt.org/reference/get_status.md)
  : Seal, mark, runs, storage and lineage of a saved object

- [`clear_run()`](https://energyRt.org/reference/clear_run.md) : Release
  a run that is marked running

- [`close_project()`](https://energyRt.org/reference/project.md)
  [`list_project_users()`](https://energyRt.org/reference/project.md)
  [`delete_project()`](https://energyRt.org/reference/project.md) :
  Close, inspect and delete a project

- [`list_projects()`](https://energyRt.org/reference/sibling_projects.md)
  [`project_path()`](https://energyRt.org/reference/sibling_projects.md)
  [`scenario_path()`](https://energyRt.org/reference/sibling_projects.md)
  : Projects next to the open one, and scenarios in them

- [`list_versions()`](https://energyRt.org/reference/list_versions.md) :
  Versions held in the model, repository and dataset stores

- [`list_dependents()`](https://energyRt.org/reference/list_dependents.md)
  : What depends on a stored model, repository or dataset

- [`check_scenario_models()`](https://energyRt.org/reference/check_scenario_models.md)
  : Check the model references of saved scenarios

- [`model_hash()`](https://energyRt.org/reference/model_hash.md)
  [`object_hash()`](https://energyRt.org/reference/model_hash.md) :
  Content hash of a model

- [`repository_hash()`](https://energyRt.org/reference/repository_hash.md)
  : Content hash of a repository

- [`dataset_hash()`](https://energyRt.org/reference/dataset_store.md)
  [`save_dataset()`](https://energyRt.org/reference/dataset_store.md)
  [`load_dataset()`](https://energyRt.org/reference/dataset_store.md) :
  Content hash of a dataset payload

- [`isInMemory()`](https://energyRt.org/reference/isInMemory.md) : Is
  object stored in memory?

- [`isOnDisk()`](https://energyRt.org/reference/isOnDisk.md) : Is object
  stored on disk?

- [`to_disk()`](https://energyRt.org/reference/to_disk.md)
  [`to_memory()`](https://energyRt.org/reference/to_disk.md) : Move a
  scenario between memory and disk

- [`obj2mem()`](https://energyRt.org/reference/obj2mem.md) : Loads
  objects from disk to memory

- [`en_characters_to_factors()`](https://energyRt.org/reference/en_characters_to_factors.md)
  [`en_factors_to_characters()`](https://energyRt.org/reference/en_characters_to_factors.md)
  : Dictionary-encode a table's set columns, or undo it

- [`materialize_weather()`](https://energyRt.org/reference/materialize_weather.md)
  : Materialize one weather transform

## Scenario runs and artifacts

What a solved scenario leaves on disk, which solution to keep, and how
to hand a folder to somebody else.

- [`scenario_runs()`](https://energyRt.org/reference/scenario_runs.md)
  [`scenario_run_info()`](https://energyRt.org/reference/scenario_runs.md)
  [`drop_scenario_run()`](https://energyRt.org/reference/scenario_runs.md)
  : List, inspect, and drop a scenario's runs
- [`scenario_solutions()`](https://energyRt.org/reference/scenario_solutions.md)
  : What solutions does this scenario have, and which is worth
  importing?
- [`scenario_artifacts()`](https://energyRt.org/reference/scenario_artifacts.md)
  : Solver artifacts of a stored scenario
- [`import_solution()`](https://energyRt.org/reference/import_solution.md)
  : Import a run's solution and make it stick
- [`promote_solution()`](https://energyRt.org/reference/promote_solution.md)
  : Make a run's solution the scenario's own
- [`drop_solver_outputs()`](https://energyRt.org/reference/drop_solver_outputs.md)
  : Delete the regenerable part of a solve
- [`upgrade_scenario_layout()`](https://energyRt.org/reference/upgrade_scenario_layout.md)
  : Upgrade a scenario folder to the current on-disk layout
- [`strip_local_details()`](https://energyRt.org/reference/strip_local_details.md)
  : Remove machine and user information from a stored scenario
- [`check_local_details()`](https://energyRt.org/reference/check_local_details.md)
  : Review the local system details a folder carries
- [`prepare_for_sharing()`](https://energyRt.org/reference/prepare_for_sharing.md)
  : Prepare a stored scenario for sharing
- [`getScenario()`](https://energyRt.org/reference/accessors.md)
  [`getModel()`](https://energyRt.org/reference/accessors.md)
  [`getRepository()`](https://energyRt.org/reference/accessors.md)
  [`getDataset()`](https://energyRt.org/reference/accessors.md)
  [`open_project()`](https://energyRt.org/reference/accessors.md)
  [`create_project()`](https://energyRt.org/reference/accessors.md) :
  Access registered scenarios, models, repositories, and datasets by
  name
- [`getObject()`](https://energyRt.org/reference/getObject.md) :
  Retrieve model objects from a repository, model or scenario
- [`newRegistry()`](https://energyRt.org/reference/registry.md)
  [`load_registry()`](https://energyRt.org/reference/registry.md)
  [`save_registry()`](https://energyRt.org/reference/registry.md)
  [`add_to_registry()`](https://energyRt.org/reference/registry.md)
  [`add(`*`<en_registry>`*`)`](https://energyRt.org/reference/registry.md)
  [`summary(`*`<en_registry>`*`)`](https://energyRt.org/reference/registry.md)
  [`find_in_registry()`](https://energyRt.org/reference/registry.md)
  [`refresh_registry()`](https://energyRt.org/reference/registry.md) :
  Project registry of models, scenarios, and runs
- [`set_registry_file()`](https://energyRt.org/reference/registry_file.md)
  [`get_registry_file()`](https://energyRt.org/reference/registry_file.md)
  [`set_models_path()`](https://energyRt.org/reference/registry_file.md)
  [`get_models_path()`](https://energyRt.org/reference/registry_file.md)
  [`set_repositories_path()`](https://energyRt.org/reference/registry_file.md)
  [`get_repositories_path()`](https://energyRt.org/reference/registry_file.md)
  [`set_datasets_path()`](https://energyRt.org/reference/registry_file.md)
  [`get_datasets_path()`](https://energyRt.org/reference/registry_file.md)
  : Registry file and model store locations
- [`copy_scenario()`](https://energyRt.org/reference/copy_entry.md)
  [`move_scenario()`](https://energyRt.org/reference/copy_entry.md)
  [`copy_model()`](https://energyRt.org/reference/copy_entry.md)
  [`move_model()`](https://energyRt.org/reference/copy_entry.md)
  [`copy_repository()`](https://energyRt.org/reference/copy_entry.md)
  [`move_repository()`](https://energyRt.org/reference/copy_entry.md)
  [`copy_dataset()`](https://energyRt.org/reference/copy_entry.md)
  [`move_dataset()`](https://energyRt.org/reference/copy_entry.md) :
  Copy or move a stored scenario, model, repository or dataset
- [`dataset_hash()`](https://energyRt.org/reference/dataset_store.md)
  [`save_dataset()`](https://energyRt.org/reference/dataset_store.md)
  [`load_dataset()`](https://energyRt.org/reference/dataset_store.md) :
  Content hash of a dataset payload
- [`seal_model()`](https://energyRt.org/reference/seal.md)
  [`unseal_model()`](https://energyRt.org/reference/seal.md)
  [`seal_repository()`](https://energyRt.org/reference/seal.md)
  [`unseal_repository()`](https://energyRt.org/reference/seal.md)
  [`seal_dataset()`](https://energyRt.org/reference/seal.md)
  [`unseal_dataset()`](https://energyRt.org/reference/seal.md)
  [`seal_scenario()`](https://energyRt.org/reference/seal.md)
  [`unseal_scenario()`](https://energyRt.org/reference/seal.md)
  [`mark_delete()`](https://energyRt.org/reference/seal.md)
  [`unmark_delete()`](https://energyRt.org/reference/seal.md)
  [`delete_marked()`](https://energyRt.org/reference/seal.md) : Seal and
  unseal store entries; mark them for deletion

## Validation and diagnostics

Checks on a model’s inputs, on an interpolated scenario, and on a solved
one.
[`verify_solution()`](https://energyRt.org/reference/verify_solution.md)
re-derives the model’s identities from the results.

- [`check_feasibility()`](https://energyRt.org/reference/check_feasibility.md)
  : Check a model for contradictions that need no solver

- [`check_combustion()`](https://energyRt.org/reference/check_combustion.md)
  :

  Check `combustion` of the inputs with emission factors

- [`validate_scenario_parameters()`](https://energyRt.org/reference/validate_scenario_parameters.md)
  : Validate interpolated scenario parameters

- [`verify_solution()`](https://energyRt.org/reference/verify_solution.md)
  : Verify accounting identities of a solved scenario

- [`verify_checks()`](https://energyRt.org/reference/verify_checks.md) :

  Checks available to
  [`verify_solution()`](https://energyRt.org/reference/verify_solution.md)

- [`process_operability()`](https://energyRt.org/reference/process_operability.md)
  : Declared processes that cannot operate

- [`audit_coefficients()`](https://energyRt.org/reference/audit_coefficients.md)
  : Coefficient-range audit of a written model

- [`check_matrix()`](https://energyRt.org/reference/check_matrix.md) :
  Check a written matrix

- [`check_convergence()`](https://energyRt.org/reference/check_convergence.md)
  : Check how a solve converged

- [`is_folded()`](https://energyRt.org/reference/is_folded.md)
  [`is_sparse()`](https://energyRt.org/reference/is_folded.md) : How a
  scenario holds its interpolated parameters

- [`en_check_glpk()`](https://energyRt.org/reference/en_check.md)
  [`en_check_julia()`](https://energyRt.org/reference/en_check.md)
  [`en_check_python()`](https://energyRt.org/reference/en_check.md)
  [`en_check_pyomo()`](https://energyRt.org/reference/en_check.md)
  [`en_check_gams()`](https://energyRt.org/reference/en_check.md)
  [`en_check_gdx()`](https://energyRt.org/reference/en_check.md)
  [`en_check_julia_pkgs()`](https://energyRt.org/reference/en_check.md)
  [`en_check_solve()`](https://energyRt.org/reference/en_check.md)
  [`en_check_dependencies()`](https://energyRt.org/reference/en_check.md)
  : Detect external solver software and dependencies

- [`en_check_packages()`](https://energyRt.org/reference/en_check_packages.md)
  : Check R package and external-tool dependencies

- [`trim_parameters()`](https://energyRt.org/reference/trim_parameters.md)
  : Trim numeric/bounds parameters to the domain of the maps that index
  them

- [`update_parameter()`](https://energyRt.org/reference/update_parameter.md)
  : Update parameter in the scenario by adding data to it

## Datasets

Data bundled with the package for the examples and articles.

- [`topia`](https://energyRt.org/reference/topia.md) : The TOPIA
  reference dataset
- [`build_topia()`](https://energyRt.org/reference/build_topia.md) :
  TOPIA instances, cut from the shipped model
- [`topia_profile()`](https://energyRt.org/reference/topia_profile.md) :
  Synthetic input shapes on a calendar (deterministic)
- [`topia_profiles()`](https://energyRt.org/reference/topia_profiles.md)
  : TOPIA input profiles
- [`topia_simulate()`](https://energyRt.org/reference/topia_simulate.md)
  : Synthetic TOPIA profiles
- [`model_structure`](https://energyRt.org/reference/model_structure.md)
  : Catalogue of the model vocabulary
- [`prefix`](https://energyRt.org/reference/prefix.md)
  [`prefix_longname`](https://energyRt.org/reference/prefix.md) : Unit
  prefix multipliers
- [`solver_options`](https://energyRt.org/reference/solver_options.md) :
  Solver presets
- [`currency_codes`](https://energyRt.org/reference/currency_codes.md) :
  Currency spellings, and the ISO code and scale each denotes
- [`currency_fx`](https://energyRt.org/reference/currency_fx.md) :
  Annual exchange rates, local currency per US dollar
- [`currency_deflator`](https://energyRt.org/reference/currency_deflator.md)
  : Annual price indices, for moving money between years
- [`vre_cf`](https://energyRt.org/reference/vre_cf.md) : Hourly wind and
  solar capacity factors, one site, one year
- [`vre_storage_duration`](https://energyRt.org/reference/vre_storage_duration.md)
  : Duration bands of a full-year battery, precomputed

## Setup and environment

Installing and checking the solver toolchains.

- [`en_setup()`](https://energyRt.org/reference/en_setup.md) : Set up
  energyRt after installation
- [`en_install_deps()`](https://energyRt.org/reference/en_install_deps.md)
  : Install the energyRt dependency library layer
- [`en_install_julia_pkgs()`](https://energyRt.org/reference/en_install_julia_pkgs.md)
  : Install Julia packages
- [`en_install_python_deps()`](https://energyRt.org/reference/en_install_python_deps.md)
  : Install Python/Pyomo dependencies (deprecated)
- [`en_config_path()`](https://energyRt.org/reference/en_config.md)
  [`en_config_read()`](https://energyRt.org/reference/en_config.md)
  [`en_config_write()`](https://energyRt.org/reference/en_config.md) :
  The energyRt configuration file
- [`en_config_show()`](https://energyRt.org/reference/en_config_show.md)
  : Show the effective energyRt configuration

## Options and paths

Package options, and where energyRt reads and writes.

- [`energyRt-options`](https://energyRt.org/reference/energyRt-options.md)
  : energyRt Options
- [`set_option()`](https://energyRt.org/reference/en_option.md)
  [`get_option()`](https://energyRt.org/reference/en_option.md) : Get or
  set an energyRt option
- [`set_path_builder()`](https://energyRt.org/reference/path_builders.md)
  [`get_path_builder()`](https://energyRt.org/reference/path_builders.md)
  : Override how folder names are derived
- [`set_scenarios_path()`](https://energyRt.org/reference/scenarios_path.md)
  [`get_scenarios_path()`](https://energyRt.org/reference/scenarios_path.md)
  : Set or get the directory with scenarios
- [`get_project_root()`](https://energyRt.org/reference/project_root.md)
  [`set_project_root()`](https://energyRt.org/reference/project_root.md)
  : Set or get the project root directory
- [`set_registry_file()`](https://energyRt.org/reference/registry_file.md)
  [`get_registry_file()`](https://energyRt.org/reference/registry_file.md)
  [`set_models_path()`](https://energyRt.org/reference/registry_file.md)
  [`get_models_path()`](https://energyRt.org/reference/registry_file.md)
  [`set_repositories_path()`](https://energyRt.org/reference/registry_file.md)
  [`get_repositories_path()`](https://energyRt.org/reference/registry_file.md)
  [`set_datasets_path()`](https://energyRt.org/reference/registry_file.md)
  [`get_datasets_path()`](https://energyRt.org/reference/registry_file.md)
  : Registry file and model store locations
- [`set_log_file()`](https://energyRt.org/reference/log.md)
  [`get_log_file()`](https://energyRt.org/reference/log.md)
  [`set_profile_dir()`](https://energyRt.org/reference/log.md)
  [`get_profile_dir()`](https://energyRt.org/reference/log.md)
  [`read_log()`](https://energyRt.org/reference/log.md) : Read the
  operation log
- [`set_progress_bar()`](https://energyRt.org/reference/progress.md)
  [`show_progress_bar()`](https://energyRt.org/reference/progress.md) :
  Switch on/off and select/customize progress bar
- [`get_default_value()`](https://energyRt.org/reference/get_default_value.md)
  : Return default value for one, several, or all parameters
- [`isVerbose()`](https://energyRt.org/reference/isVerbose.md)
  [`isDebug()`](https://energyRt.org/reference/isVerbose.md) : Verbosity
  and debug level

## Utilities

Small helpers, conversions and accessors.

- [`get_process_aux()`](https://energyRt.org/reference/get_process_aux.md)
  : Get auxiliary commodities for each process

- [`get_process_class()`](https://energyRt.org/reference/get_process_class.md)
  : Get class of processes

- [`get_process_comm()`](https://energyRt.org/reference/get_process_comm.md)
  : Commodities associated with a processes

- [`get_process_groups()`](https://energyRt.org/reference/get_process_groups.md)
  : Technologies that may be merged into one clustered object

- [`get_process_inputs()`](https://energyRt.org/reference/get_process_inputs.md)
  : Get inputs of processes

- [`get_process_invest_window()`](https://energyRt.org/reference/get_process_invest_window.md)
  : Start and end years for process by region

- [`get_process_outputs()`](https://energyRt.org/reference/get_process_outputs.md)
  : Get output commodities for each process

- [`get_process_region()`](https://energyRt.org/reference/get_process_region.md)
  : Get regions for each process

- [`get_process_stored()`](https://energyRt.org/reference/get_process_stored.md)
  : Stored commodities of each process

- [`get_process_timeframe()`](https://energyRt.org/reference/get_process_timeframe.md)
  : Get operational timeframe of processes

- [`getUnits(`*`<commodity>`*`)`](https://energyRt.org/reference/getUnits.md)
  [`getUnits(`*`<technology>`*`)`](https://energyRt.org/reference/getUnits.md)
  [`getUnits(`*`<supply>`*`)`](https://energyRt.org/reference/getUnits.md)
  [`getUnits(`*`<demand>`*`)`](https://energyRt.org/reference/getUnits.md)
  [`getUnits(`*`<import>`*`)`](https://energyRt.org/reference/getUnits.md)
  [`getUnits(`*`<export>`*`)`](https://energyRt.org/reference/getUnits.md)
  [`getUnits(`*`<storage>`*`)`](https://energyRt.org/reference/getUnits.md)
  [`getUnits(`*`<trade>`*`)`](https://energyRt.org/reference/getUnits.md)
  [`getUnits(`*`<tax>`*`)`](https://energyRt.org/reference/getUnits.md)
  [`getUnits(`*`<subsidy>`*`)`](https://energyRt.org/reference/getUnits.md)
  [`getUnits(`*`<weather>`*`)`](https://energyRt.org/reference/getUnits.md)
  [`getUnits(`*`<calendar>`*`)`](https://energyRt.org/reference/getUnits.md)
  [`getUnits(`*`<config>`*`)`](https://energyRt.org/reference/getUnits.md)
  [`getUnits(`*`<settings>`*`)`](https://energyRt.org/reference/getUnits.md)
  : Get parameter units for energyRt class objects

- [`commodity_properties()`](https://energyRt.org/reference/commodity_properties.md)
  : Recognised commodity properties

- [`commodity_property()`](https://energyRt.org/reference/commodity_property.md)
  : Physical property of a commodity

- [`convert_data`](https://energyRt.org/reference/convert_data.md) :

  The unit database
  [`convert()`](https://energyRt.org/reference/convert.md) reads

- [`convert(`*`<character>`*`)`](https://energyRt.org/reference/convert.md)
  [`convert(`*`<numeric>`*`)`](https://energyRt.org/reference/convert.md)
  [`add_to_convert(`*`<character>`*`,`*`<character>`*`,`*`<numeric>`*`)`](https://energyRt.org/reference/convert.md)
  : Convert units

- [`currency_base_year()`](https://energyRt.org/reference/currency_base_year.md)
  : The year untagged money is read at

- [`add_currency_fx()`](https://energyRt.org/reference/add_currency.md)
  [`add_currency_deflator()`](https://energyRt.org/reference/add_currency.md)
  : Add an exchange rate or a price index

- [`normalize_model_currency()`](https://energyRt.org/reference/normalize_model_currency.md)
  : Convert a model's costs to one currency

- [`renameSets()`](https://energyRt.org/reference/renameSets.md) :
  Rename data.frame columns of list of data.frames.

- [`revalueSets()`](https://energyRt.org/reference/revalueSets.md) :
  Replace specified values with new values in factor or character
  columns of a data.frame.

- [`register_weather_transform()`](https://energyRt.org/reference/register_weather_transform.md)
  : Register a weather transform for the session

- [`print()`](https://energyRt.org/reference/print.md) : Print methods
  for the energyRt classes

- [`summary(`*`<model>`*`)`](https://energyRt.org/reference/summary.md)
  [`summary(`*`<scenario>`*`)`](https://energyRt.org/reference/summary.md)
  : Summarize a model or scenario
