#' Interpolate a model into a solver-ready scenario
#'
#' @description
#' Builds an interpolated [scenario] from a [model] via the mapping pipeline:
#' collects sets from the model objects, builds the membership / calendar /
#' lifespan / value / constraint / cost mappings, extracts and interpolates the
#' numeric parameters over the milestone years, and (optionally) folds, prunes
#' and validates the result. The returned scenario is ready for [solve_model()] /
#' [solve_scenario()].
#'
#' @param object a [model] object, or an interpolated [scenario], which is then
#'   the `base` (see below). A scenario that cannot serve as a base is
#'   re-interpolated from its `@model` and `@settings`.
#' @param object as `mod`, for the method dispatched on a scenario.
#' @param kvl logical or `NULL`; build the Kirchhoff voltage-law cycle
#'   constraints for meshed trade networks. `NULL` (default) engages them when
#'   the network has cycles and reactances to use. Experimental, as are
#'   `reactance` and `resistance` of a trade.
#' @param name character scenario name. If `NULL`, a default `scen_<model>` is
#'   used (with a warning).
#' @param ... additional energyRt objects folded into the model BEFORE the
#'   pipeline runs: `settings`, `config`, `calendar`, `horizon`, a whole
#'   `repository`, or individual model "bricks" (`technology`, `commodity`,
#'   `storage`, ...). This is how a scenario overrides or extends the model (e.g.
#'   pass a sampled `calendar` to interpolate on a reduced time resolution).
#' @param desc character scenario description.
#' @param ondisk where the scenario keeps its tables. `TRUE`: in the scenario
#'   folder, with every later stage recording what it did, so the folder can
#'   be loaded after any of them. `FALSE`: in memory, with nothing on disk
#'   until [save_scenario()]. `"auto"`: on disk when the scenario is expected
#'   to take more memory than the `ondisk_ram` option allows; one started in
#'   memory continues on disk if the build outgrows that allowance, and moves
#'   to disk at a later write or read once it has. `NULL` (default)
#'   takes the `ondisk` option, which [open_project()] sets. The mode stays
#'   with the scenario; [to_disk()] and [to_memory()] change it.
#' @param overwrite logical; replace what an earlier build of the scenario
#'   left in its folder. `TRUE` removes the folder, runs included, and names
#'   the runs removed; a sealed scenario is refused. On disk an existing
#'   folder is an error without it. In memory the folder is left alone
#'   without it, and a later [save_scenario()] keeps the earlier runs, marked
#'   stale in [scenario_runs()]; a folder given as `path` is never removed in
#'   memory. Also passed to [add()] for the objects given in `...`.
#' @param fold logical or character; whole-column "fold" of trimmable dimensions
#'   to NA wildcards to shrink the data. `TRUE` folds `region` + `timeslice` +
#'   `year`; `FALSE` (default) folds nothing; a character vector selects dims
#'   among `region`, `timeslice`, `year`, `comm`, `tech`, `stg`, `trade`,
#'   `wyear` (a weather series the same in every weather year). The
#'   wildcards are substituted by an artificial set member in the written model
#'   files only; the scenario object keeps them and `getData()` expands them.
#'
#'   A dimension folds only where the value is uniform across its WHOLE set, so
#'   folding never changes the solution — it changes how the same numbers are
#'   stored. `year` matters most in weather-heavy models: one weather series
#'   repeated across milestone years is usually the largest parameter, and
#'   `region`/`timeslice` alone do not touch it. Measured on a 4-region
#'   `d365_h24` model over 7 milestones, adding `year` took `pWeather` from
#'   245,259 to 35,037 rows (-85.7%) with a bit-identical objective on GLPK and
#'   Pyomo/HiGHS. A model whose weather genuinely differs by year simply does
#'   not fold.
#' @param sparse logical; the storage knob, and the user-facing switch between
#'   `drop_default_values()` and `expand_default_values()`. `TRUE` drops
#'   `value == defVal` rows; `FALSE` materialises the default over each
#'   parameter's full domain and then trims rows no map indexes. Folding
#'   applies to either. GAMS reads the dense form -- it has no `default`
#'   clause -- but needs no dense BUILD: the write path materialises what its
#'   equations read and puts the scenario back, so the default is as good for
#'   a GAMS run as for any other.
#' @param prune logical; apply the per-parameter `misc$prune$value` filter via
#'   `drop_default_values()` - rows whose interpolated value equals that
#'   parameter's flagged value are dropped (lossless: an absent tuple reads as
#'   the default, which equals the dropped value). One parameter is flagged
#'   today (`pWeather`). Superseded by `sparse`'s `value =` form; retained for
#'   compatibility.
#' @param storage_cycle `NULL`, or the name of a timeframe of the calendar,
#'   or `"year"` / `"timeframe"`; where every storage closes its cycle,
#'   overriding each object's own `storage@cycle` for this build. `NULL`
#'   (default) honours the objects. `"year"` gives every storage the
#'   year-wide cycle, `"timeframe"` closes every cycle at its parent
#'   timeframe boundary, and a timeframe name closes it within each member of
#'   that timeframe. The objects themselves are not changed; the override is
#'   recorded in `scen@misc$storage`.
#' @param weatherYear,wyear `NULL`, or the weather years this build reads
#'   (`wyear` is the short name), such as `2019`
#'   or `2019:2025`. A `weather` object may hold the series of several weather
#'   years in the `wyear` column of its table; the rows of the years named here
#'   are used, together with the rows that name none. With several, the system
#'   is operated in each weather year on the same capacities, and costs enter
#'   the objective as their weighted mean. A list assigns them by milestone:
#'   `list(2019:2024, "2025" = 2025)` operates the milestone 2025 in its own
#'   weather year and every other one in 2019 to 2024. Without the unnamed
#'   element, the others take the years the model declares for all milestones;
#'   where it declares none, the years given hold until the next ones:
#'   `list("2025" = 2025, "2040" = 2019:2020)` operates the milestones
#'   before 2040 in the weather year 2025, and the later ones in 2019 and 2020. A year between
#'   milestones applies from the milestone whose period contains it. Nothing is
#'   carried back: a milestone before the first year named is an error. The
#'   build prints the assignment. `NULL` (default) takes the years
#'   the model declares (`newModel(weatherYear = )`); with none declared it reads an
#'   object holding one weather year as it is and stops on one holding
#'   several. Recorded in `scen@settings@weatherYear`, by milestone and with the
#'   weights.
#' @param bridge_storage_gaps logical; may a storage level be carried across a
#'   gap a SAMPLED calendar leaves in the year? A sample's successor relation
#'   chains its blocks in order, so without this the level moves a season's
#'   energy through one block's worth of level capacity. `FALSE` (default)
#'   closes each contiguous block of kept timeslices onto itself, so nothing
#'   crosses a gap; `TRUE` chains the blocks as if they were adjacent in time.
#'   A full calendar has no gaps and is unaffected either way, and ramping
#'   bridges gaps regardless -- a ramp limit across one is restrictive rather
#'   than permissive, and nearly non-binding.
#' @param parent_levels logical or character; give a variable rows at every
#'   timeslice / region level COARSER than the one it occupies, each defined by a
#'   roll-up of its finer rows, so a constraint can be written at a level the
#'   variable does not natively carry (`summand@timeframe` / `@geoframe`).
#'   `FALSE` (default) builds none; `TRUE` builds them for every SUPPORTED
#'   variable; a character vector selects among those. Naming an unsupported
#'   variable is an error listing what is supported -- a parent row with no
#'   equation to define it would be a free variable.
#'
#'   `vOutTot` / `vInpTot` carry their parent rows unconditionally and are not
#'   affected: `eqOutTot` / `eqInpTot` are written against them.
#'
#'   Defaults to the `energyRt.parent_levels` option, so a whole run or test
#'   suite can be switched in one place.
#' @param fx_equ logical; write a bound whose two sides coincide (`.fx`, or
#'   `.lo == .up`, with the same weather factors) as one equality row
#'   (`eq<Family>Fx`) instead of a pair of inequalities (`eq<Family>Lo` +
#'   `eq<Family>Up`). Applies to every bound family: technology availability
#'   (`af`, `afs`, `afc`), shares, capacity, new capacity and retirement of
#'   technologies, storages and trade, storage availability, charge,
#'   discharge, duration and part ratios, supply availability and reserve,
#'   trade flows and availability, import and export rows. The solution is the
#'   same; the model has fewer rows before presolve (-25% on an hourly
#'   full-year VRE model). `FALSE` writes the pairs. Defaults to
#'   `getOption("energyRt.fx_equ", TRUE)`.
#' @param on_missing_input `"stop"` or `"warn"`: what to do when a process
#'   with existing capacity (stock, or a lower / fixed capacity bound) is
#'   declared in a region where one of its input commodities has no source.
#'   `"stop"` names the cells; `"warn"` drops them, as is always done for
#'   processes that could only be built new. Defaults to
#'   the `energyRt.on_missing_input` option.
#' @param group_sets logical, or names of frames of the process and commodity
#'   scales ([getProcessScale()], [getCommodityScale()]). Writes the groups of
#'   the scales to the solver's model as the sets `progroup` and `commgroup`,
#'   with their members in the maps `mProGroup(progroup, process)` and
#'   `mCommGroup(commgroup, comm)`, for equations of your own. A group is named
#'   by its frame and member, `flow_ElectricityPlants`. `TRUE` writes all
#'   frames, `c("flow", "carrier")` only these. No equation of the model reads
#'   the sets. `FALSE` (default) leaves them empty; a scenario interpolated
#'   again keeps its choice. For a constraint on a group see
#'   [newConstraint()].
#' @param validate logical; run [validate_scenario_parameters()] after
#'   interpolation (schema, duplicate keys, map/parameter coverage, missing
#'   governing constraints, calendar chronology).
#' @param code optional named list overriding solver source-code blocks
#'   (`GLPK`, `GAMS`, `JuMP`, `PYOMOConcrete`, ...), each either a script-file
#'   path or a character vector of lines. Lets a model-script version be supplied
#'   at interpolation time without rebuilding `sysdata` (handy to A/B templates).
#' @param boundary_prices optional `data.frame` pricing import/export stubs
#'   for trade routes dropped by a SPATIAL SAMPLE (a
#'   `geoscales::filter_geoscale()` subset passed via `...`); see
#'   [subset_model_regions()] for the columns. Ignored (with a warning)
#'   when no sampled geoscale is supplied.
#' @param split_weight,keep,drop passed to [subset_model_regions()] when a
#'   spatial sample divides a region group a value is declared at: the weight
#'   the value is apportioned by, or the keys held whole / left out. Without
#'   them such a sample is refused, as it is for the verb. Recorded in
#'   `@misc$spatial`, so a rebuilt copy is cut the same way.
#' @param .prefilter EXPERIMENTAL, default `FALSE`. Restrict each model
#'   object's data to the timeslices and regions the SCENARIO declares before
#'   interpolating it, rather than interpolating everything and discarding the
#'   excess afterwards.
#'
#'   On the sampled-calendar recipe -- a full-year model with a subset calendar
#'   handed to this function -- the default order expands all 8,760 timeslices
#'   in `ob2mi` and then keeps 96. The parameter filters that follow are cheap
#'   (0.05s on a 5-node model); the cost is the interpolation they cannot undo.
#'
#'   Off by default because it is not obviously safe: anything deriving a
#'   relation from the full declared grid rather than from the calendar would
#'   see a narrower input. Compare objectives before relying on it.
#' @param base optional interpolated [scenario] to build on. The objects in
#'   `...` must be new to the model: constraints, costs, taxes and subsidies,
#'   new processes and commodities, or a `calendar` / geoscale that samples the
#'   base's. The result is the base plus what they add: the base's tables are
#'   reused, nothing is written into its store, and the result equals a full
#'   interpolation of the model with the base's additions and the new ones. The
#'   base's `fold`, `sparse` and `prune` settings apply. Otherwise (another
#'   model, a replaced object, settings or horizon objects) a message says why
#'   and the model is interpolated in full. `object` may be the base itself.
#'
#'   New processes, commodities and other model objects are built on the base
#'   too: the per-object tables of the objects the base already holds are
#'   reused, the new objects' tables are computed, and every map is rebuilt.
#' @param base_year_capacity when the base year is solved WITH the projection
#'   -- that is, when no `base_year_scenario` is given -- `"fixed"` (default)
#'   pins its TOTAL capacity at the declared stock. The base year has already
#'   happened: its fleet is data, and an LP left free to build or retire in it
#'   is re-optimising the past. `"free"` lifts the pin. A process that must be
#'   built in a pinned year, by `ncap.lo` or `ncap.fx` or by a constraint on new
#'   capacity, is left out of the pin. Ignored when a base
#'   year is supplied, since that solve has already decided its own capacity.
#' @param base_year_relax process names left free to invest despite
#'   `base_year_capacity = "fixed"`. Where an observed fleet cannot serve an
#'   observed load, letting a named process correct the stock beats an
#'   infeasible solve; each name is a stated assumption and is reported.
#' @param base_year_scenario where the base year's own solution comes from,
#'   when the horizon marks one (see [newHorizon()]). Defaults to `base`, so a
#'   projection built on a base takes that base's base-year solution for free.
#'   May also be a solved [scenario], a scenario name, `"<scenario>/<run>"`, or a scenario folder. A scenario of
#'   a project next to the open one is named `"<project>::<scenario>"` (see
#'   [list_projects()]). A source that is named and holds no optimal base-year
#'   solution is an error.
#'
#'   Which SEGMENT of the horizon becomes the LP is `horizon_segment`'s job. Left
#'   unset, the segment is inferred from this argument exactly as it always
#'   was: a source means this LP is the projection, none means the whole
#'   horizon in one LP.
#'   What crosses is only what that solve DECIDED — its new capacity, written
#'   as sunk `stock` at its true vintage. The model's own `@stock` is left
#'   alone. With no source the projection still excludes the base year, and
#'   starts from the model's declared `@stock`; a message says so.
#' @param horizon_segment which part of a marked horizon becomes the LP, when the
#'   horizon marks a base year (see [newHorizon()]):
#'
#'   * `"full"` -- every milestone in one LP. The base year is dispatched
#'     here at its own period weight, with capacity pinned by
#'     `base_year_capacity`.
#'   * `"base_year"` -- the base year ALONE, as its own one-year problem.
#'     Capacity and retirement are pinned at the declared stock unless
#'     `base_year_capacity = "free"`: the year has already happened, so the
#'     LP may neither build in it nor retire from it. Carry the result to a
#'     projection with `base_year_scenario =`.
#'   * `"projection"` -- the milestones AFTER the base year. What the base
#'     year decided crosses as sunk stock when `base_year_scenario` names it.
#'
#'   `NULL` (the default) infers the segment from `base_year_scenario`: a
#'   source means `"projection"`, none means `"full"`, so a projection built
#'   on a `base` keeps working untouched. An explicit value that contradicts
#'   the source is refused rather than silently preferred.
#'
#'   The horizon keeps every milestone in all three cases and records which
#'   part it solves, so a scenario can still say what the whole horizon was;
#'   only the LP narrows.
#' @param segment deprecated: the former spelling of `horizon_segment`. It is
#'   still accepted, with a message; naming both is refused unless they agree.
#' @param .reuse internal: an interpolated scenario whose per-object tables
#'   are reused for the objects it holds (set by `base`).
#' @param check run [check_feasibility()] on the interpolated scenario and
#'   STOP when it finds a contradiction, rather than returning a scenario
#'   that can only solve to INFEASIBLE. Off by default: the check costs a
#'   pass over the parameter tables, and a model known to be sound does
#'   not need it.
#' @param verbose logical; print per-step progress. This also governs the
#'   variant-expansion report -- how many process objects were expanded and how
#'   many constraints were generated for them. The generated constraints
#'   themselves are retrievable with `getObject(scen, class = "constraint")`;
#'   each carries a readable `desc` and, in `misc$.variant_source`, the object
#'   it was derived from.
#'
#' @return an interpolated [scenario] object.
#' @seealso [solve_model()], [solve_scenario()], the `interpolate` S4 method.
#' @family interpolation
#' @export
#' @examples
#' \donttest{
#' topia_elc <- topia$modules$electricity
#' mod <- newModel("TOPIA", data = topia_elc$repo,
#'                 calendar = topia$modules$calendars$d365_h24_1dps,
#'                 region = topia_elc$regions,
#'                 horizon = topia$modules$horizons$BY2025_50_by10,
#'                 discount = 0.05)
#' mod <- setGeoscale(mod, topia_elc$geoscale)
#'
#' # build the solver-facing sets and parameters; nothing is solved yet
#' scen <- interpolate_model(mod, name = "REF")
#' scen
#'
#' # `fold = TRUE` substitutes constant parameters into the equations, which
#' # shrinks what the backend has to read
#' size(interpolate_model(mod, name = "FOLDED", fold = TRUE))
#' }
interpolate_model <- function(object, name = NULL, ..., base = NULL,
                       base_year_scenario = base,
                       base_year_capacity = c("fixed", "free"),
                       base_year_relax = character(),
                       horizon_segment = NULL, segment = NULL,
                       desc = NULL, ondisk = NULL, overwrite = FALSE,
                       fold = FALSE, sparse = TRUE, prune = TRUE,
                       storage_cycle = NULL,
                       weatherYear = NULL, wyear = NULL,
                       bridge_storage_gaps =
                         options::opt("bridge_storage_gaps"),
                       validate = TRUE, code = NULL, kvl = FALSE,
                       boundary_prices = NULL, split_weight = NULL,
                       keep = NULL, drop = NULL, .prefilter = FALSE,
                       parent_levels = options::opt("parent_levels"),
                       fx_equ = options::opt("fx_equ"),
                       on_missing_input = options::opt("on_missing_input"),
                       group_sets = FALSE,
                       check = FALSE,
                       verbose = isVerbose(), .reuse = NULL) {
  base_year_capacity <- match.arg(base_year_capacity)
  # `wyear` is the short name of `weatherYear`; the rest reads `wyear`
  .wyear_given <- !missing(weatherYear) || !missing(wyear)
  wyear <- .weather_year_arg(weatherYear, wyear)
  # a source the caller named, as opposed to the default (`base`) or the one a
  # derived build hands itself to split the horizon the same way
  .baseyear_named <- !missing(base_year_scenario) && is.null(.reuse)
  # `segment` is the former spelling. Both are accepted for now and the rest of
  # the function reads `segment`, so nothing below has to know there are two
  # names. Disagreeing values are refused: either could be the one meant, and
  # picking silently builds a different LP from the one asked for.
  if (!missing(segment) && !is.null(segment)) {
    .say("interpolate_model(): `segment` is deprecated; use ",
         "`horizon_segment = \"", as.character(segment)[1], "\"`.")
  }
  if (!is.null(horizon_segment)) {
    if (!is.null(segment) && !identical(as.character(segment),
                                        as.character(horizon_segment))) {
      stop("`horizon_segment = \"", horizon_segment, "\"` and `segment = \"",
           segment, "\"` disagree. `segment` is the former spelling of the ",
           "same argument; pass one.", call. = FALSE)
    }
    segment <- horizon_segment
  }
  if (!is.null(segment)) {
    segment <- match.arg(segment, c("full", "base_year", "projection"))
  }
  # which build arguments the caller set (read before any is reassigned)
  .given <- c(fold = !missing(fold), sparse = !missing(sparse),
              prune = !missing(prune), code = !missing(code), kvl = !missing(kvl),
              storage_cycle = !missing(storage_cycle),
              wyear = .wyear_given,
              bridge_storage_gaps = !missing(bridge_storage_gaps),
              boundary_prices = !missing(boundary_prices),
              .prefilter = !missing(.prefilter),
              parent_levels = !missing(parent_levels), fx_equ = !missing(fx_equ),
              on_missing_input = !missing(on_missing_input),
              group_sets = !missing(group_sets))
  group_sets <- .group_sets_arg(group_sets)
  .log_t0 <- Sys.time()
  .interp_stages_reset()
  # `verbose` is a level, and this call's level wins while it runs: the gated
  # emitters read the option and take no argument. `verbose` itself becomes the
  # logical the body tests.
  verbose <- .verbose_publish(verbose)
  # where the scenario keeps its tables: the argument, else the `ondisk` option
  .od <- .resolve_ondisk(ondisk, object)
  ondisk <- .od$ondisk
  # data.table defaults to half the logical cores; interpolation is join-heavy
  # enough to use them all. `options(energyRt.threads = n)` overrides.
  .dt_prev <- data.table::setDTthreads(options::opt("threads"))
  on.exit(data.table::setDTthreads(.dt_prev), add = TRUE)
  # The mapping builders are dispatched as `f(scen, fmp)` from a registry, so
  # there is no argument channel into them. Publish the resolved setting as the
  # option they read, for this call only -- the same borrow-and-restore shape as
  # `setDTthreads()` above.
  parent_levels <- .parent_levels_resolve(parent_levels)
  .pl_prev <- options::opt("parent_levels")
  options(energyRt.parent_levels = parent_levels)
  on.exit(options(energyRt.parent_levels = .pl_prev), add = TRUE)
  .fx_prev <- options::opt("fx_equ")
  options(energyRt.fx_equ = isTRUE(fx_equ))
  on.exit(options(energyRt.fx_equ = .fx_prev), add = TRUE)
  on_missing_input <- match.arg(on_missing_input, c("stop", "warn"))
  .mi_prev <- options::opt("on_missing_input")
  options(energyRt.on_missing_input = on_missing_input)
  on.exit(options(energyRt.on_missing_input = .mi_prev), add = TRUE)
  # The storage cycle is decided inside `.build_meqStorageLevel()`, which the
  # registry dispatches as `f(scen, fmp)` -- so, like `parent_levels` above,
  # the resolved setting is published as the option that builder reads, for
  # this call only.
  if (!is.null(storage_cycle)) {
    if (!is.character(storage_cycle) || length(storage_cycle) != 1L ||
        is.na(storage_cycle) || !nzchar(storage_cycle)) {
      stop("`storage_cycle` is \"year\", \"timeframe\" or the name of a ",
           "timeframe of the calendar.", call. = FALSE)
    }
  }
  .sc_prev <- getOption("energyRt.storage_cycle")
  options(energyRt.storage_cycle = storage_cycle)
  on.exit(options(energyRt.storage_cycle = .sc_prev), add = TRUE)
  .bg_prev <- options::opt("bridge_storage_gaps")
  options(energyRt.bridge_storage_gaps = isTRUE(bridge_storage_gaps))
  on.exit(options(energyRt.bridge_storage_gaps = .bg_prev), add = TRUE)
  # An interpolated scenario is its own base: its tables are reused and what
  # `...` adds is built on them.
  if (is.null(base) && inherits(object, "scenario") &&
      isTRUE(object@status$interpolated)) {
    base <- object
  }
  # A derived scenario: the base plus what the new objects add (below).
  if (!is.null(base)) {
    # A base-year source other than the base itself writes `stock` into objects
    # the base ALREADY holds, so the base's tables are not the tables this call
    # asks for. `.base_refusal()` cannot see it: the carry happens inside this
    # function, after the model identity it compares was taken.
    .baseyear_reusable <- is.null(.base_year(
      tryCatch(getHorizon(object), error = function(e) NULL))) ||
      identical(base_year_scenario, base)
    if (!.baseyear_reusable && verbose) {
      .say("Interpolating in full: `base_year_scenario` differs from the ",
              "base, so the base's tables are not the ones this call needs.")
    }
    .derived <- if (.baseyear_reusable) {
      .interpolate_from_base(object, base, name = name, args = list(...),
                             ondisk = ondisk, given = .given, fold = fold,
                             sparse = sparse, prune = prune,
                             verbose = verbose, validate = validate,
                             boundary_prices = boundary_prices)
    } else {
      NULL
    }
    if (!is.null(.derived)) {
      # its inputs are its own, not the base's it was copied from
      .derived <- .inputs_stamp(.derived)
      .derived <- .scen_scales(
        .derived, given = base@misc[c("commodityScale", "processScale")])
      # built from the base's tables in memory; on disk is where it is asked
      # to live
      if (isTRUE(ondisk) && isInMemory(.derived)) {
        .derived <- to_disk(.derived, verbose = FALSE)
      }
      return(.derived)
    }
  }
  # A scenario re-interpolates its model with its settings (calendar, horizon)
  .scen_settings <- NULL
  .scales_given <- NULL
  .scen_baseyear_link <- NULL
  if (inherits(object, "scenario")) {
    .scen_settings <- object@settings
    .scales_given <- object@misc[c("commodityScale", "processScale")]
    if (!.given[["group_sets"]]) group_sets <- object@misc$group_sets
    # the base-year source this scenario was built on, so re-interpolating it
    # does not silently lose the carry (resolved below, after the horizon)
    .scen_baseyear_link <- object@misc$base_year
    object <- object@model
  }
  # the model as given, so a later `base = ` call can tell it is the same one
  .model_id <- list(name = object@name, hash = .model_identity(object))
  # A model loaded from the store keeps its large slots on disk (thinned).
  # The pipeline reads object slots directly, so interpolating a thinned
  # model would silently produce EMPTY parameters (no demand, no weather)
  # and a plausible-looking, meaningless scenario. Rehydrate first — the
  # same contract model hashing uses (model_store.R).
  if (!isInMemory(object)) {
    if (verbose) .emit("Model '", object@name,
                         "' has on-disk slots; rehydrating with obj2mem()")
    object <- obj2mem(object, verbose = FALSE)
  }
  # `...` (after `object`/`name`) accepts ANY energyRt objects -- settings, config,
  # calendar, horizon, whole repositories, or individual model "bricks"
  # (technology/commodity/...) -- and folds them into the model BEFORE the
  # mapping pipeline runs, reproducing the legacy `interpolate_model(object,...)`
  # interface. All controls (desc, ondisk, overwrite, fold, sparse, prune,
  # validate, code, verbose) live AFTER `...` and must therefore be named.
  # `code`: optional override of solver source-code blocks, so a model-script
  # version can be supplied at interpolation time WITHOUT rebuilding sysdata
  # (handy to A/B test template versions). A named list mapping a block name
  # (GLPK, GAMS, JuMP, PYOMOConcrete, ...) to either a script-file path or a
  # character vector of lines. See the override applied after `.modelCode` below.
  # `sparse` is the single storage knob: TRUE drops `value==defVal` rows (and
  # folds); FALSE materialises defVal over each parameter's domain (and unfolds).
  # `drop_default` is the internal strip-component of `sparse`, not user-facing.
  # Slots added or renamed since the model was saved, on every object.
  object <- .upgrade_model_slots(object)
  # Upgrade any constraint summands serialized before the `timeframe` slot so
  # legacy models interpolate without a "no slot of name timeframe" error.
  object <- .upgrade_model_summands(object)
  # Same for storages serialized before the `inp2stg` slot.
  object <- .upgrade_model_storages(object)
  # And for demands saved when `@scale` was `@growth`.
  object <- .upgrade_model_demands(object)
  # And for calendars saved with labels in the timetable and no `tokens`.
  object <- .upgrade_calendars(object)
  # A timeslice of zero weight is left out: the model is built on the sample
  # of the calendar that keeps the rest.
  object <- .drop_zero_weight(object)
  # An object priced in another currency is a mistake no number in the output
  # reveals, so it stops here rather than being absorbed. Silent unless both
  # the model and the object declare one.
  .check_model_currency(object)
  .check_weather_units(object)
  # `scen@model` keeps the model as given (plus the repositories added below);
  # the expanded build copy is used only while interpolating
  .model_given <- object

  # NOTE: the `kvl` hook is NOT here. It has to run after the model is both
  # complete (objects arriving through `...` are folded in further down) and
  # variant-expanded, or it builds the cycle basis on a subgraph and names
  # trade objects that expansion has renamed. See the hook below.

  drop_default <- isTRUE(sparse)
  # `fold` selects which dimensions to whole-column fold: TRUE -> region +
  # timeslice + year, FALSE -> none (the default), or a character vector of
  # foldable dims (region, timeslice, year, comm, tech, stg, trade, wyear).
  #
  # `year` is in the TRUE set because it is where the saving actually is:
  # a weather series repeated across milestone years is the dominant parameter
  # in weather-heavy models, and region/timeslice alone never touch it. Measured
  # on a 4-region d365_h24 model over 7 milestones: pWeather 245,259 -> 35,037
  # rows (-85.7%), all value parameters 443,545 -> 71,215 (-83.9%), objective
  # bit-identical on GLPK and Pyomo/HiGHS. Folding only fires where the value is
  # uniform across the WHOLE set, so a genuine multi-weather-year model is
  # untouched.
  fold_dims <- if (isTRUE(fold)) c("region", "timeslice", "year")
    else if (is.null(fold) || isFALSE(fold)) character(0)
    else intersect(as.character(fold), .foldable_dims)
  scen <- new("scenario")
  scen@misc$model_id <- .model_id

  # scenario name -- deriving one from the model is normal on the
  # `solve_model(object)` convenience path, so this is a message, not a warning
  if (is.null(name)) {
    name <- paste0("scen_", object@name)
    if (verbose) .emit("Scenario name not provided; using default: ", name)
  }
  .assert_object_name(name, what = "scenario")
  scen@name <- name

  if (!is.null(desc)) {
    # scen@description <- desc
    # scen@desc <- desc
  }

  args <- list(...)
  if (!is.null(.scen_settings) &&
      !any(vapply(args, function(x) inherits(x, "settings"), logical(1)))) {
    args <- c(list(.scen_settings), args)
  }

  # Scenario folder: an explicit `path` wins; otherwise a "smart" folder name
  # {scenario}_{model}_{calendar}_{horizon} (from the model's own
  # calendar/horizon here; recomputed from the final settings at the end to
  # reflect any `...` overrides).
  explicit_path <- !is.null(args$path)
  if (explicit_path) {
    scen@path <- args$path |> .fix_path()
    args$path <- NULL
  } else {
    scen@path <- fp(get_scenarios_path(), .scenario_dir_name(
      scen@name, object@name, object@config@calendar@name,
      .horizon_dir_part(
        object@config@horizon,
        .baseyear_segment(segment,
                    (if (isFALSE(base_year_scenario)) NULL else
                      base_year_scenario) %||%
                      .baseyear_link_spec(.scen_baseyear_link, run = FALSE)))
    )) |> .fix_path()
  }

  # scenario directory ####
  # Initialised before the branch: `fmp()` below reads `mi_path`, but the
  # `ondisk` branch does not assign it until the modInp store is created much
  # further down, so it was undefined on that path.
  mi_path <- NULL
  if (ondisk) {
    scen <- mark_ondisk(scen)
    if (dir.exists(scen@path)) {
      if (!overwrite) {
        stop(
          "Scenario directory already exists. ",
          "Use `overwrite = TRUE` to overwrite it, ",
          "or `ondisk = FALSE` to create a scenario in memory, ",
          "or provide a different path.\n"
        )
      } else {
        .replace_scenario_folder(scen@path, scen@name)
      }

      dir.create(scen@path, recursive = TRUE)

    } else {
      # add log/message
      dir.create(scen@path, recursive = TRUE)
    }
  } else {
    scen <- mark_inMemory(scen)
  }
  .interp_banner(scen, sparse, prune, fold_dims, validate, ondisk, verbose,
                 od = .od, model = .model_given)
  .step(verbose, "preparing the model: settings, regions, repositories",
        draw = FALSE)
  # Parameter path resolver. In-memory scenarios (`ondisk = FALSE`, `mi_path`
  # NULL) must return NULL so `d2p` keeps parameters in memory rather than
  # marking them on-disk with a bare (non-existent) path. The `parameters`
  # segment is the store convention (`obj2disk()` writes each parameter to
  # `<modInp path>/parameters/<name>`, and `.modinp_rebase()` rebuilds paths
  # under it on load) -- writing flat to `<modInp path>/<name>` strands the
  # table where no loaded reader looks.
  fmp <- function(x) {
    if (is.null(mi_path)) return(NULL)
    fp(mi_path, "parameters", x)
  }


  scen@model <- object

  # import settings from object@config
  scen@settings <- .config_to_settings(scen@model@config, scen@settings)

  # config object -> settings (legacy parity)
  ii <- vapply(args, function(x) inherits(x, "config"), logical(1))
  if (sum(ii) > 1) {
    stop("Only one config object is allowed in the arguments")
  } else if (sum(ii) == 1) {
    scen@settings <- .config_to_settings(args[[which(ii)]], scen@settings)
    args <- args[!ii]
  }

  # settings object (overrides config-derived settings)
  ii <- vapply(args, function(x) inherits(x, "settings"), logical(1))
  if (sum(ii) > 1) {
    stop("Only one settings object is allowed in the arguments")
  } else if (sum(ii) == 1) {
    scen@settings <- args[[which(ii)]]
    args <- args[!ii]
  }

  # calendar object -> settings@calendar (correct slot; the pipeline reads
  # scen@settings@calendar@timeslice_share below)
  ii <- vapply(args, function(x) inherits(x, "calendar"), logical(1))
  if (sum(ii) > 1) {
    stop("Only one calendar object is allowed in the arguments")
  } else if (sum(ii) == 1) {
    scen@settings@calendar <- .upgrade_calendar(args[[which(ii)]])
    args <- args[!ii]
  }

  # geoscale object -> settings@geoscale. Beyond presentation (maps, region
  # reporting), the geoscale is read for the region hierarchy
  # (`.geo_hierarchy()` below) and, when it is a SAMPLE of the model's
  # regions, it switches on spatial sampling -- the region mirror of the
  # sampled calendar above (see the header of R/region.R).
  .spatial_mode <- NULL
  ii <- vapply(args, is_geoscale, logical(1))
  if (sum(ii) > 1) {
    stop("Only one geoscale object is allowed in the arguments")
  } else if (sum(ii) == 1) {
    scen@settings@geoscale <- args[[which(ii)]]
    args <- args[!ii]

    .spatial_mode <- .spatial_sample_mode(scen@settings@geoscale,
                                          scen@model@config)
    if (identical(.spatial_mode, "filtered")) {
      .atoms <- geoscales::geoscale_regions(
        scen@settings@geoscale,
        geoscales::geoscale_geoframes(scen@settings@geoscale, finest = TRUE))
      .r <- as.character(scen@settings@region)
      scen@settings@region <- .r[.r %in% as.character(.atoms)]
      # One line at level 1. `.spatial_sample_mode()` accepts a filtered
      # geoscale silently, so without this a geoscale covering only some of the
      # declared regions yields a smaller solve -- a different answer from the
      # full model's -- with nothing said. It was once unsilenceable for that
      # reason; `verbose = 0` now means no output at all, so the line a user
      # should not miss cannot be the one exception to it.
      .say("spatial sample: sub-territory solve on ",
              length(scen@settings@region), " of ", length(.r), " regions",
              if (isTRUE(verbose)) {
                paste0(" (", scen@settings@geoscale |>
                         geoscales::geoscale_coverage() |>
                         (\(cv) paste(names(cv), sprintf("%.1f%%", 100 * cv),
                                      collapse = ", "))(),
                       " of the parent)")
              } else {
                ""
              })
      # Through the VERB, not the internal: one implementation, so a filtered
      # geoscale keeps the covered coarse declarations, refuses a split group
      # on the same terms, and takes the same decisions.
      object <- subset_model_regions(object, region = scen@settings@region,
                                     boundary_prices = boundary_prices,
                                     split_weight = split_weight,
                                     keep = keep, drop = drop,
                                     verbose = verbose)
      object@misc$hash <- NULL   # changed: no longer the stored version
      scen@model <- object
      # what .scen_build_model() needs to cut the model the same way again
      scen@misc$spatial <- list(regions = scen@settings@region,
                                boundary_prices = boundary_prices,
                                split_weight = split_weight,
                                keep = keep, drop = drop)
    } else if (identical(.spatial_mode, "pruned")) {
      stop("A pruned geoscale (coarser atom layer) requests a full-",
           "territory solve at the parent level. Aggregate the model first ",
           "with aggregate_model_regions(mod, geoscale, level = ...) and ",
           "interpolate the result, which carries the pruned geoscale ",
           "already. To solve a sub-territory at the model's own resolution ",
           "instead, sample regions with geoscales::filter_geoscale().",
           call. = FALSE)
    } else if (identical(.spatial_mode, "full")) {
      # A geoscale supplied only here, on a model that declares no regions:
      # its finest geoframe IS the region set. `.spatial_sample_mode()`
      # already answers "full" for an empty region set, so filling here can
      # never turn a full-territory build into a spurious sub-territory cut.
      # A model that already declares its regions is left untouched.
      scen@settings <- .geoscale_fill_region(scen@settings)
    }
  }
  if (!is.null(boundary_prices) && !identical(.spatial_mode, "filtered")) {
    warning("`boundary_prices` given but no filtered (sampled) geoscale ",
            "was passed; ignored.", call. = FALSE)
  }

  # horizon object -> settings@horizon (via setHorizon; the pipeline reads
  # scen@settings@horizon@intervals below)
  ii <- vapply(args, function(x) inherits(x, "horizon"), logical(1))
  if (sum(ii) > 1) {
    stop("Only one horizon object is allowed in the arguments")
  } else if (sum(ii) == 1) {
    scen <- setHorizon(scen, args[[which(ii)]])
    args <- args[!ii]
  }

  # whole repositories -> added to the model
  ii <- vapply(args, function(x) inherits(x, "repository"), logical(1))
  if (any(ii)) {
    for (repo in args[ii]) {
      object <- add(object, repo, overwrite = overwrite)
      .model_given <- add(.model_given, repo, overwrite = overwrite)
    }
    scen@misc$added <- c(scen@misc$added, vapply(args[ii], function(r) r@name, ""))
    object@misc$hash <- NULL   # changed: no longer the stored version
    .model_given@misc$hash <- NULL
    args <- args[!ii]
  }

  # model "bricks" (technology/commodity/...) -> bundled into a repository and
  # added to the model so the set/parameter collection below picks them up
  ii <- vapply(args, function(x) inherits(x, newRepository("")@permit), logical(1))
  if (any(ii)) {
    scen_specific_repo <- newRepository(name = paste0(scen@name, "_repo")) |>
      add(args[ii], overwrite = overwrite)
    object <- add(object, scen_specific_repo, overwrite = overwrite)
    .model_given <- add(.model_given, scen_specific_repo, overwrite = overwrite)
    scen@misc$added <- c(scen@misc$added, scen_specific_repo@name)
    object@misc$hash <- NULL   # changed: no longer the stored version
    .model_given@misc$hash <- NULL
    args <- args[!ii]
  }
  scen@model <- object # keep scen@model in sync with the (possibly extended) model

  # A milestone may name a calendar of its own, which must be a SAMPLE of the
  # model calendar (same levels, slices from its universe, same share). Checked
  # here because `scen@settings` now carries both halves -- the horizon with
  # its `calendar` column and the registry in `misc$calendars`, copied slot for
  # slot by `.config_to_settings()` -- and because every way of getting it
  # wrong is silent downstream: an unregistered name leaves a year with no
  # slices, a dropped level renames the leaves. `setCalendar(years =)` checks
  # the same thing at assignment; this catches a horizon or settings object
  # passed through `...`, and a model assembled by hand.
  # Settings taken from a scenario or passed through `...` may carry calendars
  # in an earlier form.
  scen@settings <- .upgrade_calendars(scen@settings)
  .check_year_calendars(scen)
  # Folding the timeslice axis under a per-year calendar used to be refused,
  # on the reading that a whole-column fold assumes every year has the same
  # slices. It does not. Folding runs BEFORE `.filter_year_slices()`, so the
  # column it judges still spans the model calendar's whole universe: a fold
  # therefore asserts uniformity over the universe, and every year's slice set
  # is a subset of it. What a wildcard then means at read time is decided by
  # the per-year membership, which `.unfold_year_gate()` reapplies wherever a
  # wildcard becomes concrete again; and at solve time by the year-gated
  # variable domains, since the lookup rewrite points every (year, slice) cell
  # the equations admit at the one wildcard cell. Measured on a sampled-year
  # model: same objective folded and unfolded.
  #
  # The converse case simply does not fold: a parameter uniform WITHIN each
  # year but differing between their slice sets fails the completeness test,
  # which costs a saving and never writes a wrong value.
  # A sampled year's weights are its own: a season standing for two seasons
  # weighs 2, so that the year still annualises to one year. `obj2modInp.R`
  # already prefers `calendar@misc$pTimesliceWeight` over broadcasting the
  # year-less weight vector across every year, so filling that hook is the
  # whole of it. Without this the membership gating alone would leave a
  # sampled year with the full calendar's weight of 1 and it would silently
  # count as a FRACTION of a year -- a wrong answer rather than an error,
  # which is why the two land together.
  .ytw <- .year_timeslice_weights(scen)
  if (!is.null(.ytw)) {
    scen@settings@calendar@misc$pTimesliceWeight <- .ytw
  }

  # Costs priced in another currency are converted HERE, on the build copy,
  # now that the model is complete -- objects arriving through `...` are folded
  # in just above -- and before variant expansion clones them. `.model_given`
  # is deliberately NOT normalised: `scen@model` keeps the values as authored,
  # `scen@modInp` carries the converted ones, and every factor applied is in
  # `scen@misc$currency` with the exchange-rate and deflator rows behind it.
  # NULL when the model declares no currency, or when every factor is 1, so a
  # model that tags nothing interpolates bit-identically.
  .cur <- .normalize_currency(object, verbose = verbose)
  if (!is.null(.cur)) {
    object <- .cur$model
    scen@misc$currency <- .cur$report
  }

  # Variant naming is stored twice -- on the model config and, copied from it, on
  # the scenario settings. Settings is a COPY, not an override point: variant
  # names are minted from the model, so a divergence would mean the scenario
  # carries one naming scheme while the sets were built with another. It can only
  # arise from passing a `config`/`settings` object through `...` above, so check
  # once both are final and before expansion consumes the value.
  .vp_cfg <- .variant_prefix(scen@model@config)
  .vp_set <- .variant_prefix(scen@settings)
  if (!identical(.vp_cfg, .vp_set)) {
    stop("`variantPrefix` disagrees between the model configuration (",
         paste0(names(.vp_cfg), ' = "', .vp_cfg, '"', collapse = ", "),
         ") and the scenario settings (",
         paste0(names(.vp_set), ' = "', .vp_set, '"', collapse = ", "),
         "). Scenario settings are a copy of the model configuration, not an ",
         "override point for variant naming. Set it once on the model, e.g. ",
         "`mod@config <- update(mod@config, variantPrefix = c(vintage = \"_V\"))`",
         ", and drop the config/settings object passed to `interpolate_model()`.")
  }

  # Named SETTINGS slots given through `...`, which the class-dispatched
  # branches above cannot catch (`discount = 0.05`, `optimizeRetirement = TRUE`,
  # ...). The legacy `interpolate()` assigned these one by one; here they go
  # through `.data2slots()` so they are typed and validated like any slot, with
  # `.discount_args()` expanding `discount` into its wacc/sdr rows exactly as
  # `update(config)` does. Excluded: the slots the branches above own
  # (calendar / geoscale / horizon / solver), the scenario's own name and desc,
  # `variantPrefix` (refused just above), `weatherYear` (built from the
  # `wyear =` argument), and the retired `yearFraction`.
  .set_slots <- setdiff(
    names(getSlots("settings")),
    c("name", "desc", "calendar", "geoscale", "horizon", "solver",
      "sourceCode", "subset", "misc", "variantPrefix", "weatherYear",
      "yearFraction")
  )
  ii <- names(args) %in% .set_slots
  if (any(ii)) {
    scen@settings <- do.call(
      .data2slots,
      c(list("settings", scen@settings), .discount_args(args[ii]),
        list(warn_nodata = FALSE))
    )
    args <- args[!ii]
  }

  # warn on any unrecognized leftover `...` argument (typo / misrouted control)
  if (length(args) > 0L) {
    nm <- names(args)
    if (is.null(nm)) nm <- rep("", length(args))
    nm[!nzchar(nm)] <- "<unnamed>"
    warning("interpolate_model(): ignoring unrecognized argument(s): ",
            paste(nm, collapse = ", "), call. = FALSE)
  }

  # deprecated, never-wired hooks: sampling goes through sampled calendar /
  # geoscale objects now. Warn when someone still fills them.
  .ss <- scen@settings@subset
  if (is.list(.ss) && any(vapply(unlist(.ss, recursive = FALSE),
                                 length, integer(1)) > 0L)) {
    warning("`settings@subset` is deprecated and has never been read; pass ",
            "a sampled calendar / geoscale to interpolate_model() instead.",
            call. = FALSE)
  }
  .yf <- scen@settings@yearFraction
  if (is.data.frame(.yf) && nrow(.yf) > 0L &&
      !all(is.na(.yf$year)) && !all(.yf$fraction == 1)) {
    warning("`settings@yearFraction` is deprecated (experimental, unwired); ",
            "a sampled calendar carries its own year_fraction.",
            call. = FALSE)
  }

  # guard: the mapping pipeline needs a non-empty horizon
  if (nrow(scen@settings@horizon@intervals) == 0L) {
    stop("The model has no horizon. Set one before interpolating, e.g. ",
         "`mod <- setHorizon(mod, 2020:2050)`, or pass a horizon object via ",
         "`...`: `interpolate_model(mod, name, newHorizon(period = ...))`.",
         call. = FALSE)
  }

  # --- the base year ------------------------------------------------------ #
  # Two independent effects, in this order.
  #
  # NARROWING is unconditional on the mark: a marked horizon says the base year
  # and everything before it are GIVEN, so they leave the solver whether or not
  # a base-year solution happens to be available. The years that left still
  # anchor interpolation -- `@period` is the whole horizon's and
  # `.interp_one_series()` extends its grid with the anchor years in the data.
  #
  # THE CARRY is conditional on a source. With none, the projection starts from
  # the model's own `@stock`, which is a complete request in itself: a
  # calibrated fleet is normally written into `@stock` at build time, with no
  # ledger to carry. Said out loud, not assumed.
  .baseyear_mark <- .base_year(scen@settings@horizon)
  # Asking for a segment of a horizon that marks no base year is a mistake,
  # not a no-op: there is only one segment, and silently ignoring the request
  # would hide a missing `newHorizon(base_year = )`. "full" is exempt -- it
  # IS the unmarked case.
  if (!is.null(segment) && !identical(segment, "full") &&
      is.null(.baseyear_mark)) {
    stop("`horizon_segment = \"", segment, "\"` needs the horizon to mark a base ",
         "year: newHorizon(..., base_year = ). Without a mark the horizon ",
         "has only one segment.", call. = FALSE)
  }
  if (!is.null(.baseyear_mark)) {
    # A marked horizon describes three problems, and `segment` says which of
    # them this LP is: the base year alone, the projection after it, or every
    # milestone together. The three map onto `.lp_years()`'s own branches
    # (`solve_part` "by" / "main" / unset), so this is a name for a mechanism
    # that already exists rather than a second one.
    #
    # `base_year_scenario` is the SOURCE of a base year already optimised
    # elsewhere, and nothing more. Left unset, `segment` is inferred from it
    # exactly as it used to be -- a source means the projection, none means
    # the whole horizon -- so every existing call, `base = ` included, keeps
    # its meaning. `FALSE` reads as "no source".
    .baseyear_nonempty <- function(x) {
      !is.null(x) &&
        !(is.character(x) && (!length(x) || !nzchar(x[1])))
    }
    # what the CALLER passed, as against what a scenario carries from an
    # earlier build: the inference below reads both, the contradiction check
    # only the former -- an inherited link is history, not a request
    .baseyear_arg <- if (isFALSE(base_year_scenario)) NULL else base_year_scenario
    .baseyear_spec <- .baseyear_arg %||% .baseyear_link_spec(.scen_baseyear_link, run = FALSE)
    .baseyear_given <- .baseyear_nonempty(.baseyear_spec)
    # `segment` names which part of the horizon becomes the LP; the source is
    # only the source. Unset, the segment is inferred from the source exactly
    # as it used to be, so `base = ` and every existing call keep their
    # meaning. Given explicitly, a source that disagrees is a contradiction
    # rather than a silent preference: a base year is either already
    # optimised -- and then this LP is the projection -- or optimised here.
    .seg <- .baseyear_segment(segment, .baseyear_spec)
    if (.baseyear_nonempty(.baseyear_arg) && !identical(.seg, "projection")) {
      stop("`horizon_segment = \"", .seg, "\"` and `base_year_scenario` contradict ",
           "each other: a base year is either already optimised -- and then ",
           "this LP is the projection -- or optimised here. Drop one.",
           call. = FALSE)
    }

    if (identical(.seg, "base_year")) {
      # BASE YEAR ALONE: its own one-year LP. The horizon keeps every
      # milestone and records that this problem solves the marked year, so
      # `.lp_years()` returns that year alone while reporting still sees the
      # whole horizon. Splitting is idempotent -- a horizon already marked as
      # one half returns NULL and is kept as it is.
      .hh <- .baseyear_split(scen@settings@horizon)
      if (!is.null(.hh)) scen <- setHorizon(scen, .hh$baseyear)
      .hist <- if (is.null(.hh)) {
        setdiff(as.integer(scen@settings@horizon@intervals$mid),
                .lp_years(scen@settings@horizon))
      } else {
        .hh$history
      }
      .hist <- .hist[.hist < .baseyear_mark]
      # Capacity is DATA, and retirement follows it: both halves of "total
      # capacity", or the LP shrinks an observed fleet instead of growing one.
      if (identical(base_year_capacity, "fixed")) {
        .obs <- as.integer(scen@settings@horizon@intervals$mid)
        .obs <- .obs[.obs <= .baseyear_mark]
        object <- .baseyear_freeze_retirement(object)
        .model_given <- .baseyear_freeze_retirement(.model_given)
        scen@model <- .model_given
        # Capacity is pinned by a constraint built after the custom constraints,
        # not by writing `ncap.up = 0` into the tables: see
        # `.baseyear_pin_capacity()`. Recorded here because this is where the
        # observed years are known.
        .pin <- list(years = .obs, relax = base_year_relax)
        .step_plan_more(1L)
      }
      scen@misc$base_year <- list(year = .baseyear_mark, history = .hist,
                                  mode = "base",
                                  capacity = base_year_capacity,
                                  relax = base_year_relax,
                                  pin = if (exists(".pin", inherits = FALSE)) .pin)
      if (isTRUE(verbose)) {
        .n <- attr(object, "n_capacity_frozen") %||% 0L
        .r <- attr(object, "capacity_relaxed") %||% character()
        .say_setting("base year", .baseyear_mark, ", this run",
             .baseyear_capacity_note(base_year_capacity, .r))
        .say2("base year ", .baseyear_mark, ": ",
              if (identical(base_year_capacity, "fixed")) {
                paste0("total capacity and retirement pinned at stock for ",
                       .n, " process(es)")
              } else "the LP may build and retire",
              "; carry it forward with `base_year_scenario =`")
      }
      .baseyear_src <- NULL
    } else if (identical(.seg, "full")) {
      # TOGETHER. No split: every milestone stays in the LP, so the base year
      # is dispatched here and carries its own period weight -- zero-weighting
      # it would leave its dispatch unpriced and therefore arbitrary, and that
      # arbitrary state would feed the first projection year.
      #
      # Its capacity is still DATA, so it is pinned at the declared stock
      # unless the caller says otherwise. Without that the LP is free to build
      # and retire in a year that has already happened.
      if (identical(base_year_capacity, "fixed")) {
        # at or before the mark: the base year and whatever history the
        # horizon carries, all of them observed
        .obs <- as.integer(scen@settings@horizon@intervals$mid)
        .obs <- .obs[.obs <= .baseyear_mark]
        # Both halves of "total capacity", not investment alone: with
        # retirement left endogenous the LP can still shrink an observed
        # fleet, which is the same error in the other direction.
        object <- .baseyear_freeze_retirement(object)
        # the scenario's model must describe what was actually built, the way
        # the carry path rewrites it -- otherwise `scen@model` says the past
        # is free while the LP says it is pinned
        .model_given <- .baseyear_freeze_retirement(.model_given)
        scen@model <- .model_given
        # Capacity is pinned by `.baseyear_pin_capacity()`, after the user
        # constraints; only the years and the relax list are decided here.
        .pin <- list(years = .obs, relax = base_year_relax)
        .step_plan_more(1L)
        if (isTRUE(verbose)) {
          .say_setting("base year", .baseyear_mark, ", included",
               .baseyear_capacity_note("fixed", base_year_relax))
          .say2("base year ", .baseyear_mark, ": retirement pinned, and ",
                "nothing is built in ", paste(.obs, collapse = ", "),
                "; pass `base_year_scenario =` to solve it separately")
        }
      } else if (isTRUE(verbose)) {
        .say_setting("base year", .baseyear_mark, ", included",
             .baseyear_capacity_note(base_year_capacity))
        .say2("base year ", .baseyear_mark, ": the LP may build and retire ",
              "in an observed year")
      }
      # recorded so a later solve can tell whether the knobs it was asked for
      # are the ones this scenario was actually built with
      scen@misc$base_year <- list(year = .baseyear_mark, history = integer(),
                                  mode = "together",
                                  capacity = base_year_capacity,
                                  relax = base_year_relax,
                                  pin = if (exists(".pin", inherits = FALSE)) .pin)
      .baseyear_src <- NULL
    } else {
    # PROJECTION: the base year was optimised elsewhere, or not at all.
    # A horizon that is already split returns NULL -- the split is idempotent
    # -- which happens when a derived scenario inherits its base's settings.
    # It is already the projection half, so it is kept as it is.
    .hh <- .baseyear_split(scen@settings@horizon)
    if (is.null(.hh)) {
      .hh <- list(main = scen@settings@horizon,
                  history = setdiff(
                    as.integer(scen@settings@horizon@intervals$mid),
                    .lp_years(scen@settings@horizon)))
      .hh$history <- .hh$history[.hh$history < .baseyear_mark]
    }
    scen <- setHorizon(scen, .hh$main)
    scen@misc$base_year <- list(year = .baseyear_mark, history = .hh$history,
                                mode = "separate",
                                capacity = NA_character_,
                                relax = character())
    .baseyear_src <- .baseyear_source(.baseyear_spec, .baseyear_mark)
    if (is.null(.baseyear_src) && .baseyear_named && .baseyear_given) {
      stop("`base_year_scenario` holds no base-year solution for ", .baseyear_mark,
           ": it has no solved run, the run is not optimal, or ", .baseyear_mark,
           " is not among its milestones. Solve the base year first ",
           "(interpolate_model(horizon_segment = \"base_year\"), then ",
           "solve_scenario()), or build the projection from the declared ",
           "stock with horizon_segment = \"projection\".", call. = FALSE)
    }
    if (is.null(.baseyear_src)) {
      .say_setting("base year", .baseyear_mark, ", excluded, not presolved, ",
           "declared stock used")
      .say2("base year ", .baseyear_mark, ": `base_year_scenario =` carries ",
            "a solved base year forward")
    } else {
      .n_carry <- nrow(as.data.frame(.baseyear_src$ledger$newcap %||% data.frame()))
      object <- .baseyear_carry_newcap(object, .baseyear_src$ledger, .hh$main,
                                 verbose = verbose)
      .model_given <- .baseyear_carry_newcap(.model_given, .baseyear_src$ledger, .hh$main,
                                       verbose = FALSE)
      scen@model <- .model_given
      scen@misc$base_year$scenario <- .baseyear_src$scenario
      scen@misc$base_year$project <- .baseyear_src$project
      scen@misc$base_year$run <- .baseyear_src$run
      scen@misc$base_year$hash <- .baseyear_src$hash
      .say_setting("base year", .baseyear_mark, ", presolved",
           if (!is.na(.baseyear_src$scenario)) {
             paste0(" (", .baseyear_link_spec(.baseyear_src, run = FALSE), ")")
           },
           ", excluded")
      .say2("base year ", .baseyear_mark, ": ",
            if (.n_carry == 0L) {
              paste0("nothing was built there, the projection starts from ",
                     "the declared stock")
            } else {
              paste0(.n_carry, " capacity vintage",
                     if (.n_carry == 1L) "" else "s",
                     " built there enter", if (.n_carry == 1L) "s" else "",
                     " the projection as stock")
            })
    }
    }
  }

  # guard: every region referenced by a model object must be declared. Catches
  # typos / stray regions (e.g. an offshore "ES_off" in object data that is not
  # a declared region) up front, instead of surfacing as an obscure
  # "<param> ... out of domain" error deep in the solver writer.
  #
  # A geoscale's coarser levels count as declared: national demand for a
  # nationally-balanced commodity names the nation, which is a legitimate
  # region of the model even though it is not one of `@region`'s atoms.
  # Declarations are judged against the MODEL's own regions and geoscale
  # (the `.declaration_calendar()` mirror): under a spatial sample the
  # data legitimately still names the full region set; the parameter
  # filter removes the out-of-sample rows later.
  # the settings above, the processing below
  .step_done(verbose)
  if (isTRUE(verbose)) .say_rule()
  .step(verbose, "checking declarations")
  .known_regions <- .declaration_regions(scen)
  .check_declared_regions(scen@model, .known_regions,
                          .declaration_geo_hierarchy(scen))

  # guard: a weather profile referenced by name must have an object behind it.
  # Unlike a stray region this one never surfaces later -- the reference is
  # simply dropped and the process loses its availability limit.
  .check_declared_objects(scen@model)
  .check_in_out_commodity(scen@model)
  .check_group_members(scen@model)
  .check_declared_names(scen@model, .declaration_calendar(scen))
  .check_unused_names(scen@model)

  # Costs accrue only in the model's own regions (`mvTotalCost` is built from
  # them, not from the widened set above), and trade costs are borne per
  # endpoint. Name both edges rather than silently mis-charging.
  .check_cost_regions(scen@model, as.character(scen@settings@region),
                      .known_regions)
  # inputs with emission factors that do not burn (combustion defaults to 0)
  .say_combustion(scen@model)
  .say_net_removal(scen@model)

  # Every model region must be in the geoscale, at its levels.
  .gs <- getGeoscale(scen)
  if (!is.null(.gs)) check_geoscale_regions(.gs, scen@settings@region)

  # Expand vintage/cluster groups of every variant-capable process class into one
  # ordinary object per (vintage, cluster) cell. Must run BEFORE the sets are
  # collected below, so `sets$tech` / `sets$stg` hold the variants.
  # Non-destructive: only the internal build copy is expanded, the caller's model
  # object is untouched. The link back to each base object is kept in
  # `sets$variant` (see R/variants.R).
  # the weather years given, else those the model declares, with their
  # assignment to milestones
  wyear <- .build_wyear(wyear, .wyear_tbl(object), scen@settings@horizon)
  if (isTRUE(verbose) && !is.null(attr(wyear, "by"))) {
    .say("Weather years: ", .wyear_label(attr(wyear, "by")))
  }
  scen@misc$wyear_spec <- wyear
  .tech_variants <- .build_model(object, prefix = .variant_prefix(scen@settings),
                                 wyear = wyear, verbose = verbose)
  object <- .tech_variants$model    # the sets below are collected from `object`
  scen@model <- object              # ... while get_process_*() read scen@model

  # `kvl`: enforce Kirchhoff's voltage law on the AC network -- the trade routes
  # that carry a `reactance`. OFF by default, because it is a restriction: a
  # transport model chooses its flows, and KVL takes that choice away, so a
  # model's objective can only rise. Turning it on emits one equality constraint
  # per independent cycle (see R/trade_kvl.R); a radial network has none, and a
  # model with no reactance anywhere is untouched either way.
  #
  # THIS IS THE EARLIEST CORRECT PLACE, and the position is load-bearing three
  # times over. Run before the `...` objects are folded in (above) and an AC line
  # passed that way is invisible, so the basis is built on a SUBGRAPH -- silently
  # too few cycles. Run before `expand_variants()` and a vintaged or tranched
  # line has been renamed, so `for.sum` names a `trade` member that no longer
  # exists. And `.kvl_for_each()` needs the SCENARIO's calendar and horizon,
  # which a `...` argument may have replaced, not the model's own.
  # What this build did to the storage cycle: kept for the record, and read
  # back by a driver that re-interpolates the same scenario.
  if (!is.null(storage_cycle) || isTRUE(.given[["bridge_storage_gaps"]])) {
    scen@misc$storage <- list(cycle = storage_cycle,
                              bridge_gaps = isTRUE(bridge_storage_gaps))
  }
  if (isTRUE(kvl)) {
    scen@misc$kvl <- TRUE
    kvl_cns <- .kvl_build(object, prov = .tech_variants$provenance,
                          settings = scen@settings, verbose = verbose)
    # Added as ONE named repository rather than one `add()` per cycle, so the
    # cycles arrive as a discoverable group instead of scattered among whatever
    # else the model carries.
    if (length(kvl_cns)) {
      object <- add(object, do.call(newRepository,
                              c(list("kvl_cycles"), unname(kvl_cns))))
      # MUST follow the add: `.interp_user_constraints()` compiles from
      # `scen@model`, not from `object`. Without this the constraints are silently
      # dropped and the solve returns the transport relaxation.
      scen@model <- object
    }
  }

  # process model inputs
  mi <- new("modInp")
  if (ondisk) {
    # add log/message
    mi <- mark_ondisk(mi)
    mi_path <- file.path(scen@path, "modInp")
    mi <- setObjPath(mi, mi_path)
  } else {
    # add log/message
    mi <- mark_inMemory(mi)
  }
  scen@modInp <- mi
  rm(mi)

  # Per-column default-value / interpolation-rule overrides from the scenario
  # settings (scenario-level source of truth; model-level `config` flows in via
  # `.config_to_settings()`). Catalog values from `.modInp` stay authoritative
  # unless the user CHANGED a column relative to the baked baseline.
  scen <- .apply_settings_param_overrides(scen)
  # the third layer: an individual object's own `@defVal` / `@interpolation`.
  # Records nothing where it agrees with the two above, so a model with
  # no overrides leaves every parameter exactly as it was.
  scen <- .collect_param_overrides(scen)

  .step(verbose, "collecting sets: object names", level = 2L)
  sets_from_settings <- c("region", "year", "timeslice") # from settings

  sets_from_model <- c(
    "comm", "sup", "dem", "tech",
    "group", "stg", "expp", "imp", "trade", "weather"
  )

  all_sets <- c(sets_from_settings, sets_from_model)
  scen@modInp@sets$set_names <- all_sets

  # Sets from settings ####
  scen@modInp@sets$region <- as.character(scen@settings@region) # factors not allowed
  # With a geoscale attached, `region` holds every level at once -- the states
  # AND the zones AND the nation -- exactly as `timeslice` already holds the timeslices
  # of every timeframe. Declared regions stay at the head in their original
  # order; coarser levels are appended and remain inert unless some commodity
  # names one via `@geoframe`.
  .geo_hier <- .geo_hierarchy(getGeoscale(scen@settings),
                              scen@modInp@sets$region)
  if (!is.null(.geo_hier)) scen@modInp@sets$region <- .geo_hier$region
  scen@modInp@sets$year <- .lp_years(scen@settings@horizon)
  # Sampled-calendar convention guard: the top slice must be full-year
  # magnitude (share = 1). A serialized calendar built before this
  # contract carries share = year_fraction there and would reproduce the
  # sample-magnitude LP silently -- refuse it at the door.
  # a calendar given to this call may hold rows of zero weight too
  scen <- .drop_zero_weight(scen)
  {
    .cal <- scen@settings@calendar
    .yf <- .cal@year_fraction
    if (length(.yf) == 1 && is.finite(.yf) && .yf < 1 &&
        nrow(.cal@timeslice_share) > 0 &&
        !isTRUE(all.equal(as.numeric(.cal@timeslice_share$share[1]), 1))) {
      stop("calendar '", .cal@name, "' predates the annualized-ANNUAL ",
           "convention: its top timeslice has share = ",
           signif(.cal@timeslice_share$share[1], 6), " instead of 1 on a ",
           "sampled calendar (year_fraction = ", signif(.yf, 6), "). ",
           "Rebuild it with newCalendar() (or reload the shipped ",
           "`en_calendars` catalog) before interpolating.")
    }
  }
  scen@modInp@sets$timeslice <- scen@settings@calendar@timeslice_share$timeslice

  # Sets from names of declared model-objects ####
  # INFO: if a set element is not declared as individual object, error will be thrown

  # ONE recursive walk over the model, subset per class below.
  # `collect_object_names(object, cls)` filters only as its LAST step, so ten
  # per-class calls repeated the identical full descent (every slot of every
  # object, nested lists included) ten times.
  .all_obj_names <- collect_object_names(object, classes = NULL)
  .obj_names_of <- function(cls) {
    .all_obj_names$name[.all_obj_names$class %in% cls]
  }

  ## commodity ####
  scen@modInp@sets$comm <- .obj_names_of("commodity")
  scen@modInp@parameters$comm <- d2p(scen@modInp@parameters$comm, scen@modInp@sets$comm, fmp("comm"))

  ## supply ####
  scen@modInp@sets$sup <- .obj_names_of("supply")
  scen@modInp@parameters$sup <- d2p(scen@modInp@parameters$sup, scen@modInp@sets$sup, fmp("sup"))

  ## demand ####
  scen@modInp@sets$dem <- .obj_names_of("demand")
  scen@modInp@parameters$dem <- d2p(scen@modInp@parameters$dem, scen@modInp@sets$dem, fmp("dem"))

  ## technology ####
  scen@modInp@sets$tech <- .obj_names_of("technology")
  scen@modInp@parameters$tech <- d2p(scen@modInp@parameters$tech, scen@modInp@sets$tech, fmp("tech"))

  ## storage ####
  scen@modInp@sets$stg <- .obj_names_of("storage")
  scen@modInp@parameters$stg <- d2p(scen@modInp@parameters$stg, scen@modInp@sets$stg, fmp("stg"))

  ## export ####
  scen@modInp@sets$expp <- .obj_names_of("export")
  scen@modInp@parameters$expp <- d2p(scen@modInp@parameters$expp, scen@modInp@sets$expp, fmp("expp"))

  ## import ####
  scen@modInp@sets$imp <- .obj_names_of("import")
  scen@modInp@parameters$imp <- d2p(scen@modInp@parameters$imp, scen@modInp@sets$imp, fmp("imp"))

  ## trade ####
  scen@modInp@sets$trade <- .obj_names_of("trade")
  scen@modInp@parameters$trade <- d2p(scen@modInp@parameters$trade, scen@modInp@sets$trade, fmp("trade"))

  ## weather ####
  scen@modInp@sets$weather <- .obj_names_of("weather")
  scen@modInp@parameters$weather <-
    d2p(scen@modInp@parameters$weather, scen@modInp@sets$weather, fmp("weather"))

  ## levy - tax and subsidy instrument names ####
  # One shared label space for both policy classes: a tax and a subsidy are the
  # same kind of object (an instrument with a signed rate) and they share one
  # reporting dimension, so a name must be unique across BOTH. Carrying the
  # name as a dimension is what stops two instruments on the same cell from
  # overwriting each other -- previously the name was attached by `class_col`
  # and then dropped, because no such set existed.
  scen@modInp@sets$levy <- c(.obj_names_of("tax"), .obj_names_of("subsidy"))
  dup <- unique(scen@modInp@sets$levy[duplicated(scen@modInp@sets$levy)])
  if (length(dup) > 0) {
    stop("tax/subsidy name(s) used twice: ",
         paste0('"', dup, '"', collapse = ", "),
         ". Names must be unique across both classes -- they share one ",
         "reporting dimension.", call. = FALSE)
  }
  # `@sets` never leaves R; the writers read `@parameters`.
  scen@modInp@parameters$levy <-
    d2p(scen@modInp@parameters$levy, scen@modInp@sets$levy, fmp("levy"))

  ## tier - storage level-target tiers ####
  scen@modInp@sets$tier <- .storage_tiers(object)
  scen@modInp@parameters$tier <-
    d2p(scen@modInp@parameters$tier, scen@modInp@sets$tier, fmp("tier"))

  ## wyear - the weather year the scenario reads ####
  # The years read; one member, "0", when the scenario names none.
  scen@modInp@sets$wyear <- as.character(wyear %||% 0L)
  scen@modInp@parameters$wyear <-
    d2p(scen@modInp@parameters$wyear, scen@modInp@sets$wyear, fmp("wyear"))
  # ... each milestone in its own weather years, weights summing to 1 there
  .wy_pairs <- .wyear_pairs(scen@misc$wyear_spec,
                            .lp_years(scen@settings@horizon),
                            .wyear_weights(.wyear_tbl(object)))
  # the scenario's own record, in its settings: empty when it names none
  scen@settings@weatherYear <- if (is.null(scen@misc$wyear_spec)) {
    methods::new("config")@weatherYear
  } else {
    data.frame(year = as.integer(.wy_pairs$year),
               wyear = as.integer(.wy_pairs$wyear),
               weight = as.numeric(.wy_pairs$weight), stringsAsFactors = FALSE)
  }
  scen@settings@misc[["wyear"]] <- NULL
  scen@settings@misc[["wyear_weight"]] <- NULL
  scen@misc$wyear_spec <- NULL
  scen <- update_parameter(scen, "pWyearWeight", data.table::data.table(
    wyear = as.character(.wy_pairs$wyear),
    year = as.integer(.wy_pairs$year),
    value = .wy_pairs$weight))

  # Other sets (not from model objects) ####
  ## group - groups of commodities
  scen@modInp@sets$group <- collect_set_elements(object, "group")
  scen@modInp@parameters$group <- d2p(scen@modInp@parameters$group, scen@modInp@sets$group, fmp("group"))

  ## process ####
  scen@modInp@sets$process <- c(
    # combined from all process classes
    scen@modInp@sets$sup,
    scen@modInp@sets$dem,
    scen@modInp@sets$tech,
    scen@modInp@sets$stg,
    scen@modInp@sets$expp,
    scen@modInp@sets$imp,
    scen@modInp@sets$trade
  )
  .check_process_names(scen@modInp@sets)
  scen@modInp@sets$process <- unique(scen@modInp@sets$process)
  # `process` is a declared set on every backend (the parent of tech/stg/... in
  # GAMS), so it must reach @parameters -- @sets alone never leaves R.
  scen@modInp@parameters$process <- d2p(
    scen@modInp@parameters$process, scen@modInp@sets$process, fmp("process")
  )

  # assemble summary sets to use in interpolation
  ## variant provenance: variant name -> (class, base, vintage, cluster), for
  ## every process class. `modInp@sets` is a plain list, exempt from the
  ## `.dimSets` whitelist, and already hosts derived tables of exactly this kind
  ## (process_region etc). Reporting joins this instead of parsing the mangled
  ## variant names.
  scen@modInp@sets$variant <- .tech_variants$provenance
  ## deprecated technology-only view, kept for one release
  scen@modInp@sets$tech_variant <- if (is.null(.tech_variants$provenance)) NULL else {
    tv <- .tech_variants$provenance
    tv <- tv[tv$class == "technology", , drop = FALSE]
    if (nrow(tv) == 0L) NULL else {
      names(tv)[names(tv) == "name"] <- "tech"
      tv[, c("tech", "base", "vintage", "cluster")]
    }
  }

  ## process class
  .step(verbose, "collecting sets: process classes", level = 2L)
  scen@modInp@sets$process_class <- get_process_class(scen)

  ## commodity and process scales, of the objects as declared
  scen <- .scen_scales(scen, .model_given, given = .scales_given)
  scen <- .scen_group_sets(scen, group_sets, fmp)

  ## (keep for future use)
  process_class <- named_list_to_df(scen@modInp@sets$process_class,
                                    col_names = c("process", "class")) |>
    arrange(class, process) |> as.data.table()

  .step(verbose, "collecting sets: timeframes", level = 2L)
  scen@modInp@sets[["comm_timeframe"]] <- map_comm_timeframe(scen)
  scen@modInp@sets[["process_timeframe"]] <-
    get_process_timeframe(scen, comm_timeframe = scen@modInp@sets$comm_timeframe)

  .step(verbose, "collecting sets: process inputs/outputs", level = 2L)
  scen@modInp@sets[["process_inputs"]] <- get_process_inputs(scen)
  scen@modInp@sets[["process_outputs"]] <- get_process_outputs(scen)
  scen@modInp@sets[["process_aux"]] <- get_process_aux(scen)
  scen@modInp@sets[["process_comm"]] <- get_process_comm(scen)

  # Mapping sets ####
  # The membership MAPS (mSupComm, mImpComm, mDemComm, mExpComm, mTradeComm,
  # mStorageComm, mTechInpComm, mTechOutComm and the aux maps mTech/StorageAInp/
  # AOut) are built from these sets by R/mapping-builders.R via
  # build_mappings(recipes = "membership") below. Here we only populate the
  # `*_comm` sets that those map builders read.
  .step(verbose, "collecting sets: membership comm sets", level = 2L)
  scen@modInp@sets[["supply_comm"]] <- get_process_outputs(scen, classes = "supply")
  scen@modInp@sets[["import_comm"]] <- get_process_outputs(scen, classes = "import")
  scen@modInp@sets[["demand_comm"]] <- get_process_inputs(scen, classes = "demand")
  scen@modInp@sets[["export_comm"]] <- get_process_inputs(scen, classes = "export")
  scen@modInp@sets[["trade_comm"]] <- get_process_inputs(scen, classes = "trade")
  # Three commodity ROLES for a storage. Each falls back to `@commodity` when the
  # corresponding part names none, so a storage written the old way resolves all
  # three to the same commodity and the model is unchanged.
  scen@modInp@sets$storage_inp_comm <- get_process_inputs(scen, classes = "storage")
  scen@modInp@sets$storage_out_comm <- get_process_outputs(scen, classes = "storage")
  scen@modInp@sets$storage_stg_comm <- get_process_stored(scen, classes = "storage")
  # kept as the STORED role: it is what indexed vStorageLevel before the split
  scen@modInp@sets$storage_comm <- scen@modInp@sets$storage_stg_comm

  scen@modInp@sets$tech_input_comm <- get_process_inputs(scen, classes = "technology")
  scen@modInp@sets$tech_output_comm <- get_process_outputs(scen, classes = "technology")

  ## mProcessRegion ####
  # map processes to regions
  .step(verbose, "collecting sets: process regions", level = 2L)
  scen@modInp@sets$process_region <- get_process_region(scen)

  # Build the membership maps then the mCommReg closure from the `*_comm` /
  # process sets above (R/mapping-builders.R, R/mapping-builders.R). The closure also
  # populates the primary/secondary/comm_region sets and validates commodity
  # reachability. Formerly built inline here.
  .step(verbose, "building maps: membership + closure",
        oneline = !.prg_shown())
  scen <- build_mappings(scen, fmp = fmp, recipes = c("membership", "closure"))
  # on a base with the same closure, its maps keyed by a process are reused
  .b2 <- if (!is.null(.reuse)) .b2_start(scen, .reuse)
  if (!is.null(.b2)) scen@misc$base_maps <- "reused"

  # Investment and stock windows ####
  .step(verbose, "collecting sets: invest/stock windows", level = 2L)
  scen@modInp@sets$process_invest_window <- get_process_invest_window(scen)
  scen@modInp@sets$process_invest_year <- get_process_invest_years(scen)

  scen@modInp@sets$process_stock_window <- get_process_stock_window(scen)
  scen@modInp@sets$process_stock_year <- get_process_stock_years(scen)

  ## mProcessYear ####
  ### process availability over years by region
  scen@modInp@sets$process_years <- get_process_years(scen)


  #============================================================================#
  # Settings-derived parameters ####
  #   Set members (year / region / timeslice) and the calendar / horizon / discount
  #   numerics (pPeriodLen, pDiscount, pDiscountFactor, pTimesliceShare,
  #   pTimesliceWeight, pYearFraction, ordYear, cardYear, ...). Built before the
  #   calendar recipe (so any overlapping calendar maps are subsequently
  #   refreshed by the recipe) and before `interpolate_parameters()` (discount
  #   factors feed value interpolation).
  .step(verbose, "settings parameters (discount, period length, timeslice share)")
  scen <- .interp_settings_params(scen)

  #============================================================================#
  # Structural mappings (calendar + lifespan) ####
  #   Built by the spec-driven recipe engine. These are interpolation-
  #   independent: calendar maps derive from settings, lifespan maps from the
  #   investment/stock windows computed above. (Membership and closure maps are
  #   still built inline above; they will be migrated to the engine later.)
  .step(verbose, "building maps: calendar + lifespan",
        oneline = !.prg_shown())
  scen <- build_mappings(scen, fmp = fmp,
                         recipes = c("calendar", "lifespan"))

  #============================================================================#
  # Parameters from model objects ####
  #   Collect raw (uninterpolated) parameters from the model's objects
  #   by applying ob2mi method to each model object.
  #   `classes <- NULL` processes every object in `scen@model@data`. Objects
  #   that live in `scen@settings` (horizon, calendar, settings) are not part
  #   of `scen@model@data`, so they are not dispatched here.
  classes <- NULL

  # Bulk mode: writes inside the loop below append O(chunk) instead of rebuilding
  # the accumulated table per write, and `.flush_pending_parameters()` collapses
  # them afterwards. `options(energyRt.bulk_param_write = FALSE)` forces the eager path.
  #
  # Scoped to THIS loop, which is the only place that appends to the same
  # parameter once per object. Later stages (`build_mappings()`) write each
  # parameter in one call, so they never paid the accumulation cost and stay
  # eager -- which also keeps `@data` valid for anything reading it directly.
  #
  # The caller's value is restored on EVERY exit path. Leaking TRUE out of an
  # interpolation that errors inside the loop leaves every later interpolation in
  # the session in bulk mode, shipping a scenario whose parameters are still
  # parked by `d2p()` (`.pending_chunks()`): it writes out with missing data and solves
  # to OPTIMAL with objective 0, silently.
  .bulk_prev <- getOption("energyRt.bulk_param_write")
  if (!identical(.bulk_prev, FALSE)) options(energyRt.bulk_param_write = TRUE)
  on.exit(options(energyRt.bulk_param_write = .bulk_prev), add = TRUE)

  .n_obj <- sum(vapply(scen@model@data, function(r) length(r@data), integer(1)))
  .step(verbose, paste0("ob2mi: interpolating ", .n_obj, " model objects"),
               oneline = !.prg_shown())
  .prg <- if (.n_obj > 0) .progressor(steps = .n_obj) else NULL
  # The grid the SCENARIO declares -- which a sampled calendar or a subset
  # geoscale narrows relative to the model.
  .pf_slices <- if (isTRUE(.prefilter)) {
    tryCatch(.calendar_leaves(scen@settings@calendar),
             error = function(e) character(0))
  } else character(0)
  .pf_regions <- if (isTRUE(.prefilter)) {
    tryCatch(as.character(scen@settings@region), error = function(e) character(0))
  } else character(0)
  if (isTRUE(.prefilter)) {
    .step(verbose, paste0("pre-filter: ", length(.pf_slices),
                                 " timeslice(s), ", length(.pf_regions),
                                 " region(s) declared"))
    .step(verbose, paste0("ob2mi: interpolating ", .n_obj,
                                 " model objects"), oneline = !.prg_shown())
  }
  # Built on a base (`.reuse`): the objects it holds are not re-read; their
  # interpolated rows join after EAC/stock. Levies are re-read, their rosters
  # cover every process. Tables already filled here come from the settings.
  .reuse_names <- if (is.null(.reuse)) character() else .reuse_object_names(.reuse)
  .pre_ob2mi <- if (is.null(.reuse)) character() else .filled_params(scen)
  for (i in seq(along = scen@model@data)) {
    for (j in seq(along = scen@model@data[[i]]@data)) {
      if (is.null(classes) || inherits(scen@model@data[[i]]@data[[j]], classes)) {
        # Advance the bar for EVERY object (incl. skipped ones) so it reaches
        # 100%; otherwise it freezes short of the end and looks stuck.
        if (!is.null(.prg)) .prg(message = scen@model@data[[i]]@data[[j]]@name)
        # Custom constraints and cost terms are compiled later
        # (.interp_user_constraints), after the variable domain maps they
        # reference (e.g. mTechNew) are built.
        if (inherits(scen@model@data[[i]]@data[[j]], c("constraint", "costs"))) next
        # built on a base: its objects' rows are taken from it (below)
        if (scen@model@data[[i]]@data[[j]]@name %in% .reuse_names) next
        .obj <- scen@model@data[[i]]@data[[j]]
        # PRE-FILTER (opt-in). The parameter filters at the end of this
        # pipeline are cheap in themselves but cannot undo that `ob2mi`
        # interpolated every row first. On the documented
        # sampled-calendar recipe (full-year model, subset calendar handed to
        # interpolate_model) that means 8,760 timeslices are expanded and then
        # 96 kept.
        #
        # Filtering the object's slots BEFORE ob2mi attacks the cause instead.
        # `.filter_data_in_slots()` keeps NA (wildcard) rows, so a parameter
        # declared for "all regions" survives untouched.
        #
        # OFF BY DEFAULT because it is not obviously safe: anything that needs
        # the full declared grid to build a relation -- reweighting a sampled
        # calendar, family maps derived from object data rather than the
        # calendar -- would see a narrower input. Compare objectives before
        # trusting it.
        if (isTRUE(.prefilter)) {
          if (length(.pf_slices)) {
            .obj <- .filter_data_in_slots(.obj, .pf_slices, "timeslice")
          }
          if (length(.pf_regions)) {
            .obj <- .filter_data_in_slots(.obj, .pf_regions, "region")
          }
        }
        scen <- ob2mi(scen, .obj, list())
      }
    }
  }

  # Leave bulk mode and collapse the chunks `d2p()` parked during the loop.
  # Unconditional: the later stages write each parameter in a single call and
  # MUST stay eager, so `@data` is valid for anything that reads it directly.
  # A caller who set the option TRUE does not get to hold the whole call in
  # bulk mode -- `on.exit()` above hands them their value back at the end.
  options(energyRt.bulk_param_write = FALSE)
  scen <- .flush_pending_parameters(scen)
  # `ondisk = "auto"`: a build that has outgrown its allowance continues on
  # disk from here (checked again after the parameters are interpolated)
  .to_disk_now <- function() {
    sw <- .build_guard(scen, .od, overwrite = overwrite)
    if (is.null(sw)) return(invisible(FALSE))
    scen <<- sw
    ondisk <<- TRUE
    mi_path <<- file.path(sw@path, "modInp")
    invisible(TRUE)
  }
  .to_disk_now()

  #============================================================================#
  # Fill NAs in sets ####
  #


  #============================================================================#
  # Interpolate parameters ####
  #
  .step(verbose, "interpolating parameters over milestone years",
        oneline = !.prg_shown())
  .assert_weather_milestones(scen)
  scen <- interpolate_parameters(scen, drop_default = drop_default)
  .to_disk_now()

  # Restrict interpolated value parameters to the scenario's declared calendar
  # timeslices (drops excess data for timeslices a sampled calendar does not declare;
  # required for GAMS correctness). Legacy interpolate_model did this by default.
  .step(verbose, "calendar-filter: restricting parameters to declared timeslices")
  scen <- .filter_params_by_declared_timeslices(scen, verbose)
  scen <- .filter_params_by_declared_regions(scen, verbose)
  # `w` columns of a process's @weather scale their timeslice parameters
  scen <- .apply_weather_scaling(scen)

  #============================================================================#
  # Equivalent annual cost (EAC) ####
  #   Annuitise investment cost into pTechEac / pStorageOutEac / pTradeEac. Must run
  #   after interpolation (reads pXInvcost / pDiscount / pXOlife) and before the
  #   value recipe (mTradeEac reads pTradeEac's value domain). The generic ob2mi
  #   slot loop leaves these equal to the raw invcost.
  .step(verbose, "computing equivalent annual costs (EAC)")
  # a process at a coarse geoscale cell annuitises at its children's rate
  scen <- .extend_rate_to_coarse(scen, "pWacc")
  scen <- .extend_rate_to_coarse(scen, "pSdr")
  scen <- compute_eac_parameters(scen)
  scen <- compute_stock_parameters(scen)
  if (!is.null(.reuse)) {
    scen <- .reuse_rows(scen, .reuse,
                        exclude = c(.pre_ob2mi, .levy_param_names(),
                                    "pStorageStartLevel"))
    scen <- .reuse_part_domain(scen, .reuse)
  }
  .assert_weather_complete(scen)

  #============================================================================#
  # Value-derived mapping parameters ####
  #   Built after interpolation because they project the (interpolated) cost /
  #   value parameters onto their lifespan windows.
  .step(verbose, "building maps: value", oneline = !.prg_shown())
  scen <- if (is.null(.b2)) {
    build_mappings(scen, fmp = fmp, recipes = "value")
  } else {
    .b2_build(scen, .reuse, .b2, "value", fmp)
  }

  # A process declared in a region where a commodity it requires is unavailable
  # must not keep its activity domain: the per-commodity domains below would
  # drop its input rows and keep its activity and output, and it would produce
  # from nothing. Recorded here -- the last point where both the closure
  # (mCommReg) and the span maps exist and the filter recipe has not yet run --
  # and subtracted by the activity domains (region_gaps.R).
  scen <- .record_region_gaps(scen, fmp)

  #============================================================================#
  # Filter / activity-domain mapping parameters ####
  #   Built after value maps because they join the operation windows, the
  #   membership commodity maps, the per-object timeslice maps and the commodity-
  #   region closure (and reuse mSupSpan from the value recipe).
  .step(verbose, "building maps: filter", oneline = !.prg_shown())
  scen <- if (is.null(.b2)) {
    build_mappings(scen, fmp = fmp, recipes = "filter")
  } else {
    .b2_build(scen, .reuse, .b2, "filter", fmp)
  }

  #============================================================================#
  # storage@startLevel ####
  #   `@startLevel` has no timeslice column, so ob2mi leaves `timeslice = NA` --
  #   a wildcard that would inject at EVERY slice. Replace it with one explicit
  #   row per cycle (first slice), honouring @cycle and scaled by the cycle's
  #   share of the year.
  #   MUST run after the FILTER recipe: it needs `mvStorageLevel` to know which
  #   timeslices each storage actually operates on. The successor maps carry a
  #   cycle at every timeframe, so without that restriction the endowment lands
  #   once per LEVEL (a DAY row and an HOUR row) instead of once per storage.
  scen <- place_start_level(scen)
  # placed already in the base
  if (!is.null(.reuse)) {
    scen <- .reuse_rows(scen, .reuse, only = "pStorageStartLevel")
  }

  #============================================================================#
  # Constraint / equation-domain mapping parameters ####
  #   Built after the filter recipe because they restrict the activity / flow
  #   domains to the equations that reference them. Several constraint maps that
  #   share a derivation with a filter map are built during the filter recipe;
  #   the rest are reported pending until implemented.
  .step(verbose, "building maps: constraint", oneline = !.prg_shown())
  # a builder may decide a map per cell and record only its rule where no later
  # step reads the table directly: the dense path and the fold read the maps
  # (R/mapping-builders.R, .tech_af_fx_maps)
  scen@misc$cells_maps <- isTRUE(sparse) && length(fold_dims) == 0
  scen <- if (is.null(.b2)) {
    build_mappings(scen, fmp = fmp, recipes = "constraint")
  } else {
    .b2_build(scen, .reuse, .b2, "constraint", fmp)
  }
  scen@misc$cells_maps <- NULL
  .check_storage_parts(scen)
  .check_storage_target(scen)
  # the hourly technology domains are read as tables by the map builders only:
  # from here on their rules answer
  scen <- .strip_rule_tables(scen, maps = .rule_maps_early)

  #============================================================================#
  # User-defined constraints and cost terms ####
  #   Compile each `constraint` / `costs` object to the GAMS-string IR
  #   (+ pCns/mCns/pCosts/mCosts params) now that all variable domain maps
  #   exist. Must run BEFORE the cost_agg recipe: mvTotalUserCosts is built
  #   from the mCosts* maps this step creates. See ob2mi("constraint"/"costs").
  scen <- .interp_user_constraints(scen, verbose)

  #============================================================================#
  # Base-year capacity pin ####
  #   AFTER the custom constraints, deliberately: the pin reads them, so an
  #   object that a constraint asks to be built in a pinned year is left to
  #   that constraint. See
  #   `.baseyear_pin_capacity()` for why the pin is a constraint and not a bound.
  scen <- .baseyear_pin_capacity(scen, verbose)

  #============================================================================#
  # Prune parameters ####
  #   Drop `value == prune$value` rows of parameters flagged `prune` in
  #   parameters.yml (e.g. pWeather: the 0 night-timeslice rows). Lossless: an absent
  #   tuple reads as the default, which equals the pruned value. The dependent
  #   variable-column removal is multimod `trim`'s cascade, not done here. The
  #   `prune` argument is a global on/off over the per-parameter flags.
  if (isTRUE(prune)) {
    .step(verbose, "prune: dropping flagged default-valued rows")
    scen <- drop_default_values(scen)
  }

  #============================================================================#
  # Fold parameters ####
  #   Collapse trimmable dimensions (region, timeslice) of interpolated numpar /
  #   bounds parameters to wildcard (NA) rows wherever the value does not vary
  #   across the entity's full membership of that dimension. Runs after the
  #   filter recipe so the per-object timeslice/region membership maps exist. The
  #   reverse operation (`unfold`) is applied at read time in `getData()`.
  #   Folded value parameters carry their single value at the artificial set
  #   member (ANYREGION / ANYTIMESLICE / 0 for year / ...), substituted into the
  #   model code at write time (apply_fold_artificial); the maps must never
  #   reference that member, so they always materialise to explicit members.
  if (!isTRUE(sparse)) {
    # Dense path (GAMS): materialise any source / interpolated wildcard (NA)
    # rows in the trimmable dimensions to explicit members, then materialise
    # each parameter's finite non-zero defVal over its domain, for backends
    # without a native default. Runs before the clip so over-covered rows are
    # pruned. The fold below collapses what densify materialised back to one
    # row per entity (reg5 electricity model: 481,008 -> 37,150 rows).
    scen <- unfold_parameters(scen, dims = .foldable_dims)
    .step(verbose, "densify: materialising defaults over the domain")
    scen <- expand_default_values(scen)
    # Drop value-parameter rows outside the equation-domain maps (lifespan
    # window x membership). The maps are the minimal authority on the domain, so
    # any remaining row no map indexes is dead data (and may still carry a stale
    # wildcard NA that is out-of-domain in the solver).
    scen <- trim_parameters(scen)
  }
  if (length(fold_dims) > 0) {
    # Record the pre-fold value-parameter total so `size()` can report the
    # exact rows folding saved (membership re-expansion under-counts entity dims).
    scen@misc$fold_dims <- fold_dims
    scen@misc$fold_rows_before <- .value_param_rows(scen)
    .step(verbose, paste0("fold: folding ", paste(fold_dims, collapse = ", ")))
    scen <- fold_parameters(scen, dims = fold_dims)
    # Maps must ALWAYS materialise to explicit members on every foldable dim --
    # some maps carry NA wildcards (built mid-pipeline on region-folded params)
    # independently of which value-parameter dims are being folded now.
    scen <- unfold_parameters(scen, dims = .foldable_dims, types = "map")
  } else if (isTRUE(sparse)) {
    # Materialise any source / interpolated wildcard (NA) rows in the trimmable
    # dimensions to explicit members, so the written model carries no NAs.
    scen <- unfold_parameters(scen, dims = .foldable_dims)
  }

  # Materialise wildcard (NA) trade route endpoints (`src` / `dst`) to the
  # explicit route pairs of each trade. Route endpoints are not foldable, so
  # this runs in both fold modes: the equations look trade parameters up over
  # maps that carry the explicit endpoints, and an unmaterialised wildcard would
  # silently resolve to the solver default.
  scen <- unfold_trade_routes(scen)

  #============================================================================#
  # Cost-aggregation mapping parameters ####
  #   Top-level cost domains (mvTotalCost, mvTotalUserCosts) projected onto the
  #   full region x year grid (or the union of custom-cost footprints). Built
  #   LAST, after the fold/unfold stage: mvTotalUserCosts reads the
  #   interpolated custom-cost (mCosts*) maps, and `.coarse_cost_cells()` scans
  #   the cost-domain maps for coarse geoscale cells -- a wildcard (region NA)
  #   cost row only becomes visible to that scan once map unfolding has
  #   materialised it onto its explicit regions (e.g. a supply priced at a
  #   nation through a region-less `supply` frame; before this ran post-unfold,
  #   the NAT cell was missed and the cost never reached the objective).
  .step(verbose, "building maps: cost aggregation",
        oneline = !.prg_shown())
  scen <- build_mappings(scen, fmp = fmp, recipes = "cost_agg")

  #   A cost declared at a coarse geoscale cell needs a discount factor there,
  #   or `eqObjective` weights it by nothing. Inherits the children's rate where
  #   they agree; refuses to invent one where they do not.
  scen <- .extend_discount_to_coarse(scen)
  scen <- .extend_objweight_to_coarse(scen)

  #============================================================================#
  # Make mapping-sets ####
  #

  ## mvDemInp ####

  ## mExpTimeslice ####

  ## mExportRow ####

  ## mExportRowUp ####

  ## meqExportRowLo ####

  ## mExportRowCumUp ####

  ## mExportRowCumLo ####

  ## mImpTimeslice ####

  ## mImportRow ####

  ## mImportRowUp ####

  ## mImportRowLo ####

  ## meqImportRowLo ####

  ## mImportRowCumUp ####

  ## mSupSpan ####

  ## mSupTimeslice ####

  ## mSupAva ####

  ## mvSupReserve ####

  ## mSupReserveUp ####

  ## meqSupReserveLo ####

  ## pSupReserve ####

  ## mvSupCost ####

  ## mWeatherTimeslice ####

  ## mWeatherRegion ####


  ## mTechTimeslice ####





  #============================================================================#
  # Return scenario object ####

  # Finalise the total custom-cost equation. Accumulated per-cost contributions
  # (if any) are wrapped into the `eqTotalUserCosts` definition; with no user
  # cost objects the default zero form is used. Mirrors write.R.
  scen@modInp@user_costs <- .wrap_user_costs(scen@modInp@user_costs)

  # Attach the solver source-code templates and mark the scenario interpolated
  # so it can be written / solved directly (parallel to the tail of
  # `interpolate()`).
  scen@settings@sourceCode <- .modelCode
  # Optional per-block override (see `code` arg): swap in a model script from a
  # file (or character vector) instead of the sysdata-baked `.modelCode`.
  if (!is.null(code)) {
    if (!is.list(code) || is.null(names(code)) || any(!nzchar(names(code))))
      stop("`code` must be a named list mapping a model block (e.g. 'GLPK') ",
           "to a script-file path or a character vector of lines.")
    for (.blk in names(code)) {
      .src <- code[[.blk]]
      if (is.character(.src) && length(.src) == 1L && file.exists(.src))
        .src <- readLines(.src)
      if (!.blk %in% names(scen@settings@sourceCode))
        warning("`code`: unknown model block '", .blk, "' (added anyway)")
      scen@settings@sourceCode[[.blk]] <- as.character(.src)
    }
  }
  scen@status$interpolated <- TRUE
  scen@status$script <- FALSE
  scen@status$solved <- FALSE
  # Refresh the smart scenario-folder name from the FINAL settings (so a
  # calendar/horizon passed via `...` is reflected). Only for in-memory
  # scenarios and default (non-explicit) paths -- an on-disk directory has
  # already been created at the early path.
  if (!explicit_path && !ondisk) {
    scen@path <- fp(get_scenarios_path(), .scenario_dir_name(
      scen@name, scen@model@name,
      scen@settings@calendar@name, .horizon_dir_part(scen@settings@horizon)
    )) |> .fix_path()
    # `overwrite = TRUE` starts the scenario's own folder afresh in memory
    # too: what an earlier build saved there, runs included, belongs to the
    # inputs being replaced. A folder given as `path` is the caller's to
    # manage and is left as it is.
    if (isTRUE(overwrite) && dir.exists(scen@path)) {
      .replace_scenario_folder(scen@path, scen@name)
    }
  }
  # Storage-state flags mirroring the build knobs (self-describing for the
  # writers, size(), and save/reload). `sparse`: parameters omit
  # value==defVal rows -- a native-default backend (MathProg/JuMP/Pyomo) reads an
  # absent tuple as its defVal, but GAMS reads 0, so a sparse scenario must be
  # densified before a GAMS write. `folded`: the dims actually collapsed to
  # wildcards (empty = none). `pruned`:
  # default-valued flagged rows were dropped. (Replaces the legacy
  # `status$fullsets`, which was `!sparse`.)
  scen@status$sparse <- isTRUE(sparse)
  scen@status$folded <- fold_dims
  scen@status$pruned <- isTRUE(prune)
  scen@status$drop_default <- isTRUE(drop_default)
  scen@status$parent_levels <- parent_levels

  # Post-interpolation consistency checks (NA index columns, schema, duplicate
  # keys, and bidirectional map <-> parameter coverage). Reports issues without
  # aborting by default; the folded pipeline permits wildcard NAs in trimmable
  # dimensions.
  if (isTRUE(validate)) {
    .step(verbose, "validating parameters", oneline = !.prg_shown())
    # Permit fold wildcards (NA) only in the dimensions actually folded this run.
    validate_scenario_parameters(scen, fold = fold_dims, action = "warn")
  }
  .demand_build_report(scen)

  .interp_footer(scen, verbose)
  # Per-stage rows first, then the summary. The breakdown is the point: a single
  # duration says an interpolation was slow, not WHICH part of it was.
  .st <- tryCatch(.step_stages(), error = function(e) NULL)
  if (!is.null(.st) && nrow(.st)) {
    for (i in seq_len(nrow(.st))) {
      .en_log("interpolate.stage", scen@name,
              duration = .st$secs[[i]],
              mem_mb = .st$mem_mb[[i]], peak_mb = .st$peak_mb[[i]],
              stage = .st$stage[[i]], d_mem_mb = .st$d_mem_mb[[i]])
    }
  }
  .en_log("interpolate", scen@name,
          duration = difftime(Sys.time(), .log_t0, units = "secs"),
          model = object@name,
          calendar = tryCatch(scen@settings@calendar@name,
                              error = function(e) ""),
          horizon = tryCatch(scen@settings@horizon@name,
                             error = function(e) ""),
          ondisk = isTRUE(ondisk))
  # Always-on profile log (timing + memory per stage/map/parameter) -- the
  # op log above needs set_log_file(); this appends whenever a sink resolves.
  .interp_profile_log(scen, object, ondisk,
                      difftime(Sys.time(), .log_t0, units = "secs"))
  # A year solved on a sample of the model calendar keeps only its own
  # timeslices. Runs here because every map is built by now, and before the
  # rule tables are stripped so a gated table is what a rule is verified
  # against. A no-op when no milestone names a calendar of its own.
  scen <- .filter_year_slices(scen, verbose = verbose)
  # maps defined by a rule keep the rule only (R/map-rules.R)
  scen <- .strip_rule_tables(scen, verbose = verbose)
  # the model as given; .scen_build_model() rebuilds the expanded copy
  scen@model <- .model_given
  # Opt-in: the only reason to ask for the check here is to be stopped before
  # a solve that cannot succeed, so a proven contradiction is an error. The
  # findings are printed first, because the message is the point.
  if (isTRUE(check)) {
    .f <- check_feasibility(scen, verbose = TRUE)
    # The report carries both retirement settings. A finding under the
    # setting this model does NOT have is a counterfactual, not a
    # contradiction -- with economic retirement on, the optimiser can scrap
    # the capacity that forced the requirement -- so only the live setting
    # stops the build.
    .ra <- attr(.f, "retirement_actual") %||% "off"
    .live <- if ("retirement" %in% names(.f)) {
      .f[.f$retirement == .ra, , drop = FALSE]
    } else {
      .f
    }
    if (NROW(.live) > 0) {
      stop("interpolate_model(): the model contradicts itself in ",
           NROW(.live), " place(s), listed above (retirement = ", .ra,
           ") -- a forced requirement exceeds a ceiling that cannot be ",
           "raised. Solving it would return INFEASIBLE without saying why. ",
           "Fix the declarations, or call again with `check = FALSE` to ",
           "build the scenario anyway.", call. = FALSE)
    }
  }
  # what these inputs are, for telling their runs from an earlier build's
  scen <- .inputs_stamp(scen)
  # `ondisk = "auto"`: the allowance stays with a scenario left in memory, and
  # is checked now and again at the start of a write and the end of a read
  .moved <- FALSE
  if (isTRUE(.od$auto) && !isTRUE(ondisk)) {
    scen@misc$ondisk_auto <- .od$limit
    scen <- .mem_guard(scen)
    .moved <- isOnDisk(scen)          # moved, and recorded by the move
  }
  # on disk: the folder is complete and loadable from here on
  if (isTRUE(ondisk) && !.moved) scen <- .persist_stage(scen, full = TRUE)
  if (isTRUE(verbose)) {
    # what the scenario takes where it is held: memory, or its folder
    .bytes <- if (isOnDisk(scen)) {
      tryCatch(.size_disk(scen), error = function(e) NA_real_)
    } else {
      as.numeric(utils::object.size(scen))
    }
    .say_done(paste0("Scenario '", scen@name, "'"), "interpolated",
              t0 = .log_t0, note = c(.mode_note(scen), .fmt_bytes(.bytes)))
  }
  scen
}

# Build the settings-derived parameters (set members + calendar / horizon /
# discount numerics) on the new-pipeline scenario. These are computed directly
# from `scen@settings` (not interpolated from model objects) and were previously
# missing from the new pipeline, leaving `pPeriodLen`, `pDiscount`,
# `pDiscountFactor`, `pTimesliceShare`, `pTimesliceWeight`, `pYearFraction`, `ordYear`,
# `cardYear` and the `year` / `region` / `timeslice` set parameters empty. Reuses the
# proven legacy settings builder `.obj2modInp(modInp, settings, approxim)`; the
# `approxim` list mirrors the one assembled in `interpolate()`.
#
# The legacy builder writes the in-memory `@data` slots. When the scenario is
# on-disk (`ondisk = TRUE`) those rows would not be persisted to the parameter
# store, so `save_scenario()` / the writers would see them empty. After building,
# the populated parameters are therefore flushed to disk through the canonical
# `update_parameter()` path (same as every `ob2mi` method) when `isOnDisk(scen)`.
.interp_user_constraints <- function(scen, verbose = FALSE) {
  cns <- list()
  for (i in seq_along(scen@model@data)) {
    for (j in seq_along(scen@model@data[[i]]@data)) {
      o <- scen@model@data[[i]]@data[[j]]
      # custom cost terms (`costs`) share the compile point: both need the
      # variable domain maps and the same set-value/calendar context
      if (inherits(o, c("constraint", "costs"))) cns[[length(cns) + 1L]] <- o
    }
  }
  if (length(cns) == 0L) return(scen)
  .step(verbose, paste0("compiling ", length(cns),
                               " custom constraint(s) / cost term(s)"))
  # Build the engine's set-value/calendar context once and reuse it.
  approxim <- .constraint_approxim(scen)
  for (o in cns) scen <- ob2mi(scen, o, list(approxim = approxim))
  scen
}

# Populate pDummyImportCost / pDummyExportCost from the config `@debug` table.
# `dbg` columns: comm, region, year, timeslice, dummyImport, dummyExport. Rows with a
# finite cost enable the slack; NA in comm / region / year / timeslice is a wildcard
# expanded to all commodities / regions / milestone years / timeslices.
.interp_dummy_slack <- function(scen, ss, mid) {
  dbg <- ss@debug
  if (!is.data.frame(dbg) || nrow(dbg) == 0) return(scen)
  all_comm   <- unique(unlist(lapply(scen@model@data, function(x)
    unlist(lapply(x@data, function(y) if (is(y, "commodity")) y@name else NULL)))))
  all_region <- ss@region
  all_year   <- as.integer(mid)
  all_timeslice  <- ss@calendar@timeslice_share$timeslice
  for (spec in list(c(col = "dummyImport", par = "pDummyImportCost"),
                    c(col = "dummyExport", par = "pDummyExportCost"))) {
    col <- spec[["col"]]; par <- spec[["par"]]
    if (!col %in% names(dbg)) next
    rows <- dbg[is.finite(suppressWarnings(as.numeric(dbg[[col]]))), , drop = FALSE]
    if (nrow(rows) == 0) next
    exp <- do.call(rbind, lapply(seq_len(nrow(rows)), function(i) {
      r  <- rows[i, ]
      cc <- if (is.na(r$comm))   all_comm   else as.character(r$comm)
      rr <- if (is.na(r$region)) all_region else as.character(r$region)
      yy <- if (is.na(r$year))   all_year   else as.integer(r$year)
      sl <- if (is.na(r$timeslice))  all_timeslice  else as.character(r$timeslice)
      e  <- expand.grid(comm = cc, region = rr, year = yy, timeslice = sl,
                        stringsAsFactors = FALSE)
      e$value <- as.numeric(r[[col]]); e
    }))
    if (is.null(exp) || nrow(exp) == 0) next
    exp <- exp[!duplicated(exp[c("comm", "region", "year", "timeslice")]), , drop = FALSE]
    scen@modInp@parameters[[par]] <-
      .dat2par(scen@modInp@parameters[[par]], as.data.table(exp))
  }
  scen
}

.interp_settings_params <- function(scen) {
  ss <- scen@settings
  mid <- .lp_years(ss@horizon)

  # Set parameters (legacy interpolate.R: year / timeslice / region).
  scen@modInp@parameters[["year"]] <-
    .dat2par(scen@modInp@parameters[["year"]], mid)
  scen@modInp@parameters[["timeslice"]] <-
    .dat2par(scen@modInp@parameters[["timeslice"]], ss@calendar@timeslice_share$timeslice)
  # The set the solver file DECLARES must be the same widened set as
  # `sets$region`, or a coarse region is written into parameter data that has no
  # matching set member ("... out of domain" in GLPK).
  scen@modInp@parameters[["region"]] <-
    .dat2par(scen@modInp@parameters[["region"]], .known_regions(scen))
  scen@modInp@parameters[["mMidMilestone"]] <-
    .dat2par(scen@modInp@parameters[["mMidMilestone"]],
             data.table(year = mid))

  # Approximation list (subset used by the settings builder), mirroring
  # `interpolate()`.
  xx <- c(mid[-1] - mid[-length(mid)], 1)
  names(xx) <- mid
  approxim <- list(
    region = ss@region,
    year = ss@horizon@period,
    calendar = ss@calendar,
    solver = NULL,
    mileStoneYears = mid,
    mileStoneForGrowth = xx,
    fullsets = TRUE,
    optimizeRetirement = ss@optimizeRetirement
  )
  approxim$ry <- merge0(
    data.table(region = approxim$region, stringsAsFactors = FALSE),
    data.table(year = approxim$mileStoneYears, stringsAsFactors = FALSE)
  ) |> as.data.table()
  approxim$rys <- merge0(
    approxim$ry,
    data.table(timeslice = approxim$calendar@timeslice_share$timeslice,
               stringsAsFactors = FALSE)
  ) |> as.data.table()
  approxim$all_comm <- unlist(lapply(scen@model@data, function(x)
    unlist(lapply(x@data, function(y)
      if (is(y, "commodity")) y@name else NULL))))
  names(approxim$all_comm) <- NULL

  # Build the calendar / horizon / discount parameters via the `ob2mi`
  # "settings" method (R/obj2modInp.R), which writes the in-memory `@data`
  # slots of `scen@modInp@parameters`. Ported from the legacy `.obj2modInp`
  # settings method; the overlapping calendar maps it also builds are refreshed
  # by the calendar recipe that runs next.
  scen <- ob2mi(scen, ss, list(approxim = approxim))

  # Dummy import / export slack costs from `config@debug`. A finite cost enables
  # a slack term in the corresponding commodity balance (the model may import /
  # export the commodity at that penalty), guaranteeing feasibility. The default
  # cost is Inf (no slack). NA in a dimension is a wildcard, expanded here to all
  # commodities / regions / milestone years / timeslices (no interpolation needed).
  scen <- .interp_dummy_slack(scen, ss, mid)

  # Persist the freshly-built parameters to the on-disk store so they survive
  # `save_scenario()` / reload and are seen by the writers. No-op in memory.
  if (isOnDisk(scen)) {
    built <- c(
      "year", "timeslice", "region", "mMidMilestone",
      "mTimesliceParentChild", "mTimesliceParentChildE", "mTimesliceNext",
      "mTimesliceFYearNext", "pWacc", "pSdr", "pTimesliceShare", "pTimesliceWeight",
      "mMilestoneLast", "mMilestoneFirst", "mMilestoneNext",
      "mMilestoneHasNext", "mSameTimeslice", "mSameRegion", "ordYear",
      "pYearFraction", "cardYear", "pPeriodLen", "pDiscountFactor",
      "pDummyImportCost", "pDummyExportCost"
    )
    for (nm in built) {
      p <- scen@modInp@parameters[[nm]]
      if (is.null(p)) next
      d <- .get_data_slot(p)
      if (is.null(d) || nrow(d) == 0) next
      # Reset to an empty (in-memory) template, then re-add the rows through
      # `update_parameter()` so they are written to the parameter store on disk.
      scen@modInp@parameters[[nm]] <- .resetParameter(p)
      scen <- update_parameter(scen, nm, as.data.frame(d))
    }
  }

  # Safety net: nothing should still be parked here (the object loop flushes its
  # own chunks and leaves bulk mode), but a caller who forces
  # `energyRt.bulk_param_write = TRUE` for the whole call would otherwise ship a
  # scenario whose `@data` is not yet materialised.
  scen <- .flush_pending_parameters(scen)

  scen
}





#' Search through model data for set elements
#'
#' @param obj model or another S4 object
#' @param set_name name of the set to search for
#'
#' @returns a character vector of set elements
#' @keywords internal
collect_set_elements <- function(obj, set_name) {

  set_elements <- list()
  if (isS4(obj)) {
    slots <- .instance_slots(obj)
    ii <- slots == set_name
    if (any(ii) &&
      inherits(
        slot(obj, set_name),
        c("character", "factor", "integer", "numeric", "logical")
      )) {
      set_elements <- c(set_elements, slot(obj, set_name))
      slots <- slots[!ii]
    }
    ll <- lapply(slots, function(x) {
      if (inherits(slot(obj, x), "data.frame")) {
        return(slot(obj, x)[[set_name]])
      } else if (inherits(slot(obj, x), "list")) {
        collect_set_elements(slot(obj, x), set_name)
      } else {
        return(NULL)
      }
    })
    set_elements <- c(set_elements, ll) |>
      unlist() |>
      unique() |>
      sort()
  } else if (inherits(obj, "data.frame")) {
    if (set_name %in% names(obj)) {
      set_elements <- unique(obj[[set_name]])
    }
  } else if (inherits(obj, "list")) {
    ll <- lapply(obj, function(x) {
      collect_set_elements(x, set_name)
    })
    set_elements <- c(set_elements, ll) |>
      unlist() |>
      unique() |>
      sort()
  }

  set_elements <- set_elements |>
    unlist() |>
    unique() |>
    sort()

  # An empty search collapses to NULL (`unlist(list())` is NULL, and `unique()`
  # and `sort()` keep it that way), which downstream `d2p()` cannot dispatch on.
  # Return the empty vector instead, matching `collect_object_names()$name`, so
  # a model that declares no technology (hence no `group`) still interpolates.
  if (is.null(set_elements)) set_elements <- character(0)

  return(set_elements)
}

collect_object_names <- function(
    obj,
    classes = c(
      "process", "technology", "storage", "trade",
      "export", "import",
      "demand", "supply", "commodity", "weather"
    )) {
  # obj - model or another S4 object
  # classes - character vector of class names to search for
  # returns a character vector of process names

  # Accumulate (name, desc, class) into growing vectors and run the set ops
  # (unique / arrange / class filter) ONCE at the top. The recursive
  # formulation built a data.frame per visited node and re-sorted the
  # accumulated rows at EVERY level of the descent, which dominated set
  # collection on large models. Filtering only at the top is equivalent:
  # union and filter commute, and the final arrange decides the order.
  acc <- new.env(parent = emptyenv())
  acc$name <- character(1024L)
  acc$desc <- character(1024L)
  acc$class <- character(1024L)
  acc$n <- 0L
  add <- function(nm, dsc, cls) {
    n <- acc$n + 1L
    if (n > length(acc$name)) {
      acc$name  <- c(acc$name,  character(length(acc$name)))
      acc$desc  <- c(acc$desc,  character(length(acc$desc)))
      acc$class <- c(acc$class, character(length(acc$class)))
    }
    acc$name[[n]]  <- nm
    acc$desc[[n]]  <- if (length(dsc) == 1L) dsc else NA_character_
    acc$class[[n]] <- cls
    acc$n <- n
  }
  # Two walkers, mirroring the recursion exactly: `walk_full` is the
  # function-entry path (an S4 contributes its row AND its list slots are
  # descended); `walk_list` is the slot-list loop, where a bare S4 element
  # contributes its row only and a nested list re-enters walk_full per element.
  walk_full <- function(x) {
    if (isS4(x)) {
      if (.hasSlot(x, "name")) {
        dsc <- if (.hasSlot(x, "desc") && length(x@desc) == 1L) x@desc
               else NA_character_
        add(x@name, dsc, as.character(class(x))[[1L]])
      }
      for (sl in .instance_slots(x)) {
        v <- methods::slot(x, sl)
        if (inherits(v, "list")) walk_list(list(v))
      }
    } else if (inherits(x, "list")) {
      walk_list(x)
    }
  }
  walk_list <- function(l) {
    for (el in l) {
      if (isS4(el) && .hasSlot(el, "name")) {
        dsc <- if (.hasSlot(el, "desc") && length(el@desc) == 1L) el@desc
               else NA_character_
        add(el@name, dsc, as.character(class(el))[[1L]])
      } else if (inherits(el, "list")) {
        for (e in el) walk_full(e)
      }
    }
  }
  walk_full(obj)

  idx <- seq_len(acc$n)
  process_names <- data.table(
    name = acc$name[idx],
    desc = acc$desc[idx],
    class = acc$class[idx]
  ) |>
    unique() |>
    arrange(class, name) |>
    as.data.table()

  if (!is.null(classes)) {
    process_names <- process_names[process_names$class %in% classes, ]
  }

  return(process_names)
}



#' Apply function to scenario data
#'
#' @param scen a `scenario`, `model` or `repository`, or a single model object.
#' @param func function to apply to every object of class `classes`
#' in the scenario's model data
#' @param ... additional arguments passed to `func`.
#' @param classes character vector of class names to apply the function to
#' @param as_list logical, if TRUE, return a list of results, otherwise
#' return a vector of results
#'
#' @returns a list or vector of `func` results, one per matching object.
#' @keywords internal
apply_to_scenario_data <- function(
    scen,
    func,
    ...,
    classes = NULL,
    as_list = TRUE
  ) {

  # Collect per-object results and flatten ONCE: growing with `c(rs, rr)`
  # copies the accumulated list on every object (quadratic in object count).
  objs <- .collect_model_objects(scen)
  chunks <- list()
  n <- 0L
  for (o in objs) {
    if (is.null(classes) || inherits(o, classes)) {
      rr <- func(o, ...)
      if (!is.null(rr)) {
        n <- n + 1L
        chunks[[n]] <- rr
      }
    }
  }
  rs <- if (n) do.call(c, chunks) else list()

  # return as named list
  if (as_list) {
    return(rs)
  }

  dd <- try(rbindlist(rs, use.names = TRUE, fill = TRUE), silent = TRUE)
  if (inherits(dd, "try-error")) {
    # add log/message
    stop("Function returns inconsistent results. Cannot merge into data.frame.\n", print(func))
  }
  return(dd)
}


# en_rapply <- function(object, f, classes = "ANY", ...) {
#
# }




#' Complete a data frame with missing set elements
#'
#' @description
#' Replaces `NA` values in a data frame column `set_name` with missing values
#' from `full_set` for each unique combination of other columns.
#'
#' @param x data frame with columns of sets and parameters
#' @param set_name name of the set to complete
#' @param full_set character vector, named list, or data frame with all possible
#' combinations of the `set_name` elements and other columns.
#' If character vector, it is converted to a data frame with one column.
#' If names list, the `set_name` is taken from the names of the list.
#' If data frame, all columns matching `x` are considered as a complete set.
#' @param ... additional arguments (currently unused).
#'
#' @returns a data frame with the completed set combinations.
#' @keywords internal
complete_set <- function(
    x, # data.frame
    set_name, # name of the set to complete
    full_set, # full set of elements
    ...
    ) {

  # check if set_name is in x

  # check if any NAs in set_name (return if no NAs)

  # match x-columns with full_set
  # keep {full_set} column and those in full_set that are in x
  # filter out rows in full_set where set_name is not NA

  # group by all columns in x except set_name

  # complete set_name with full_set

  # repeat for other sets in x with NA values

  # filter out rows where completed sets of x are not in full_set

  # return x

}


# Info ####
## Interpolation of NA values in parameter values ####
# done for a particular value column between years only for each unique
# combination of other columns.
# If all values are NA, then the value is set to default
# for each parameter. If the value is not NA for every combination of
# sets (excluding year), then the value is interpolated for the missing
# years using the interpolation rule for this parameter. NA values beyond
# the interpolation interval (if any) are set to the default value for the
# parameter.

## Expansion of NA values in columns with set elements ####
# done for a set column where the value is NA. The missing values are
# replaced with the full set of elements for each unique combination of
# other columns.

#' Expand rows with NA values in set columns
#'
#' @description Replaces `NA` values in a data frame column with all possible
#' values for each unique combination of other columns.
#'
#' @param data data frame with columns of sets and parameters
#' @param column name of the column to expand, can be a symbol or string
#' @param all_values vector of all possible values for the column
#' @param all_regions vector of all possible regions
#' @param all_years vector of all possible years
#'
#' @returns data frame with expanded rows
#' @keywords internal
expand_na_rows <- function(data, column, all_values, group_cols = NULL) {
  # checks
  if (is_empty(data) || is_empty(all_values)) {
    return(data)
  }

  # `rlang::` qualified: the bare call errored the first time this helper was
  # ever reached from the pipeline (it was dead code until the partial-wildcard
  # expansion started using it).
  if (!rlang::is_vector(all_values)) {
    stop("all_values must be a vector")
  }

  col <- tryCatch(
    rlang::as_string(column),
    error = function(e) {
      # if column is a symbol, convert to string
      rlang::ensym(column) |> rlang::as_string()
    }
  )

  if (!is_empty(group_cols)) {
    dd <- data |>
      dplyr::group_by(dplyr::across(dplyr::all_of(group_cols))) |>
      dplyr::group_split()
  } else {
    dd <- list(data)
  }

  # Separate NA and non-NA rows
  dd <- lapply(dd, function(d) {
    na_rows <- d |>
      dplyr::filter(is.na(.data[[col]])) |> dplyr::select(-dplyr::all_of(col))

    non_na_rows <- d |> dplyr::filter(!is.na(.data[[col]])) |>
      data.table::as.data.table()

    all_values_d <- all_values[!(all_values %in% non_na_rows[[col]])]

    # Create all combinations: NA rows × all_values
    expanded <- tidyr::crossing(
      na_rows,
      data.table::as.data.table(stats::setNames(list(all_values_d), col))
    )

    data.table::rbindlist(list(non_na_rows, expanded), use.names = TRUE)
  })
  dd <- data.table::rbindlist(dd, use.names = TRUE) |>
    dplyr::arrange(dplyr::across(dplyr::any_of(c("region", "vintage", "year"))))

  stopifnot(!anyDuplicated(dd))

  return(dd)

}

#' @rdname expand_na_rows
#' @keywords internal
expand_na_regions <- function(data, all_regions, group_cols = NULL) {
  expand_na_rows(data, "region", all_regions, group_cols)
}

#' @rdname expand_na_rows
#' @keywords internal
expand_na_years <- function(data, all_years, group_cols = NULL) {
  expand_na_rows(data, "year", all_years, group_cols)
}

#' @param full_sets data frame with all possible combinations of process
#' years, and other sets for the process (e.g. region, vintage, etc.). The
#' data frame is considered as a full set of elements for the process.
#' @param skip_na_dims logical, if TRUE, do not expand dimensions with all NA values.
#' @param add_missing_dims logical, if TRUE, add missing dimensions to the data
#' from the full_sets data frame.
#' @param unmatched_action action to take if no matching process years are found
#' in the data frame. Possible values are "warning", "drop", "error", and "ignore".
#' Default is a combination of "warning" and "drop".
#' @rdname expand_na_rows
#' @keywords internal
expand_sets <- function(
    data,
    full_sets,
    name_col = NULL,
    value_col = NULL,
    skip_na_dims = FALSE,
    add_missing_dims = !skip_na_dims,
    unmatched_action = c("warning", "drop")
    ) {

  # check if data is empty
  if (is_empty(data)) {
    return(data)
  }
  # check if full_sets is empty
  if (is_empty(full_sets)) {
    warning("full_sets is empty")
    return(data)
  }
  # check if data is a data frame
  if (!is.data.frame(data)) {
    stop("data must be a data frame")
  }
  # check if full_sets is a data frame
  if (!is.data.frame(full_sets)) {
    stop("full_sets must be a data frame")
  }
  if (anyNA(full_sets)) {
    stop("full_sets cannot have NAs. It should be a full set of elements.")
  }
  data_cols <- names(data)
  # check if data has 'name_col' column
  if (!is.null(name_col)) {
    if (!(name_col %in% names(data))) {
      stop("data does not have '", name_col, "' column")
    }
    # check if full_sets has 'name_col' column
    if (!(name_col %in% names(full_sets))) {
      if (!("process" %in% names(full_sets))) {
        stop("full_sets does not have '",
             paste(unique(c("process", name_col)), collapse = " or "),
             "' column")
      } else {
        # rename "process" column to `name_col`
        full_sets <- full_sets |>
          rename(!!name_col := process)
      }
    }
  }

  key_cols <- names(data)[names(data) %in% names(full_sets)]
  # key_cols_no_year <- key_cols[key_cols != "year"]
  if (length(key_cols) == 0) {
    stop("No matching columns found in data and full_sets")
  }

  # duplicated values for the same key_cols, with NAs
  amb_check <- data |> select(all_of(key_cols))
  ii <- duplicated(amb_check) | duplicated(amb_check, fromLast = TRUE)
  duplicated_rows <- data[ii, ]
  if (any(ii)) {
    stop("Ambiguous assignment for parameter '", value_col, "':\n",
         paste0(
           apply(duplicated_rows, 1, function(x) {
             paste0(x, collapse = ", ")
           }),
           collapse = "\n"
         ),
         "\nPlease check the data for duplicates."
    )
  }

  if (add_missing_dims) {
    # if (skip_na_dims) {
    #   stop("skip_na_dims and add_missing_dims cannot be both TRUE")
    # }
    missing_cols <- setdiff(names(full_sets), key_cols)
    # add missing dimensions
    for (col in missing_cols) {
      # add column to data with NA values
      data <- data |>
        mutate(!!col := as(NA, class(full_sets[[col]])[1]), .before = 1)
      key_cols <- c(col, key_cols)
      data_cols <- c(col, data_cols)
    }
  } else {
    # drop unused dimensions
    full_sets <- full_sets |>
      select(all_of(key_cols)) |>
      unique()
  }

  if (skip_na_dims) {
    na_cols <- data |>
      select(all_of(key_cols)) |>
      sapply(function(x) all(is_any(x)))
    na_cols <- names(na_cols[na_cols])
    if (add_missing_dims) {
      # exclude missing dimensions from na_cols
      na_cols <- na_cols[!(na_cols %in% missing_cols)]
    }
    # drop unused dimensions from full_sets
    full_sets <- full_sets |>
      select(-all_of(na_cols)) |>
      unique()
    # drop unused dimensions from key_cols
    key_cols <- key_cols[!(key_cols %in% na_cols)]
  }

  # check if full_sets has any data
  if (nrow(full_sets) == 0) {
    return(data)
  }


  # Rows with complete values
  complete_rows <- data |>
    filter(if_all(all_of(key_cols), ~ !is.na(.))) |>
    force_cols_classes()

  # exclude combinations of full_sets that are in complete_rows
  full_sets <- full_sets |>
    anti_join(complete_rows, by = key_cols)

  # Rows with NA in any of the specified columns
  na_rows <- data |> filter(if_any(all_of(key_cols), is.na))
  if (nrow(na_rows) == 0) {
    # add non-existing combinations of key_cols from full_sets
    data <- anti_join(full_sets, data, by = key_cols) |>
      full_join(data, complete_rows, by = key_cols) |>
      unique() |>
      arrange(across(any_of(c("region", "vintage", "year")))) |>
      select(all_of(data_cols)) |>
      force_cols_classes()

    return(data)
  }

  na_rows <- split(na_rows, 1:nrow(na_rows))

  # For each NA row, expand using full_sets
  # ll <- lapply(na_rows, function(row) {
  ll <- list()
  for (row in na_rows) {

    # find non-NA columns
    jj <- map_lgl(key_cols, ~ !is.na(row[[.x]]))
    non_na_keys <- key_cols[jj]
    na_keys <- key_cols[!jj]

    # Narrow by `year` first: cheap, and the `semi_join()` below filters on
    # every non-NA key anyway (year included), so this only shrinks its input.
    if (!is.null(row[["year"]]) && !is.na(row[["year"]])) {
      proc_year <- full_sets |> filter(year == row[["year"]])
    } else {
      proc_year <- full_sets
    }

    if (length(non_na_keys) == 0) {
      # every key is NA: the row expands over the whole domain. Collected like
      # any other row -- a `return()` here (left from the `lapply()` this loop
      # replaced) discarded every other row's expansion.
      ll[[length(ll) + 1]] <- cross_join(
        proc_year,
        select(row, -all_of(key_cols))
      )
      next
    }

    # continue with at least one non-NA column in the row
    # select rows in proc_year with matching to non-NA columns in the row


    fill_rows <- semi_join(
      proc_year,
      select(row, all_of(non_na_keys)),
      by = non_na_keys
    )

    expanded_rows <- full_join(
      fill_rows,
      select(row, -all_of(na_keys)),
      by = intersect(names(row), non_na_keys)
    )


    ll[[length(ll) + 1]] <- expanded_rows

  }
    # }) |> rbindlist()
  expanded_rows <- rbindlist(ll, use.names = TRUE, fill = TRUE)

  d <- rbindlist(list(complete_rows, expanded_rows), use.names = TRUE) |>
    unique() |>
    arrange(across(any_of(c("region", "vintage", "year"))))

  # complete
  d <- complete(d, nesting(full_sets)) |>
    arrange(across(any_of(c("region", "vintage", "year")))) |>
    select(all_of(data_cols)) |>
    force_cols_classes()

  return(d)
}



#' Interpolate numerical parameter for missing years
#'
#' @param data data frame with columns of sets and the parameter to interpolate
#' @param value_col name of the column with the parameter to interpolate
#' @param set_cols optional character vector of set columns to group by, if NULL,
#' all columns except `value_col` are used
#' @param int_rule interpolation rule, default is "inter" (linear interpolation
#' between years). "prev" and "next" take the previous or the next given value
#' instead. "forw" (forward fill) and "back" (backward fill) extend the last or
#' the first value beyond the given years.
#' @param def_val default value for the parameter, if not provided, NA values
#' will be returned for missing years not covered by the interpolation rule.
#'
#' @returns data frame with interpolated values for the parameter
#' @keywords internal
interpolate_numpar <- function(
    data,
    value_col,
    set_cols = NULL,
    int_rule = "inter",
    def_val = NULL
  ) {

  if (nrow(data) == 0) {
    return(data)
  }

  if (is.null(data[["year"]])) {
    # not a time series
    return(data)
  }

  if ("year" %in% set_cols) {
    set_cols <- set_cols[set_cols != "year"]
  }

  if (is.null(set_cols)) {
    set_cols <- names(data)[!(names(data) %in% c(value_col, "year"))]
  }

  # Fast path: nothing missing => nothing to interpolate. Skips the whole
  # group machinery, which otherwise dominates for high-resolution parameters
  # (e.g. an 8760-timeslice pDemand whose source years already cover the milestones).
  if (!anyNA(data[[value_col]])) {
    return(as.data.table(data))
  }

  # `int_rule` is canonical by the time it gets here -- both doors normalise --
  # so the tokens are matched exactly rather than by a loose regex that also
  # accepted, say, any rule containing the letters "for"
  tok <- strsplit(.normalise_interp_rule(int_rule), ".", fixed = TRUE)[[1]]
  approx_rule <- c(1, 1)
  if ("forw" %in% tok) approx_rule[2] <- 2
  if ("back" %in% tok) approx_rule[1] <- 2
  between <- intersect(c("inter", "prev", "next"), tok)
  interp_within <- length(between) > 0L

  # Per-group (set_cols) interpolation over `year`. Same logic as before, but
  # driven by data.table's C-level grouping instead of group_split() + lapply,
  # which allocated one tibble per group and was pathologically slow at tens of
  # thousands of groups (e.g. 8760 timeslices x regions x ...).
  .interp_grp <- function(year, val) {
    not_na <- !is.na(val)
    nval <- sum(not_na)
    # all-NA (nothing to drive interpolation) or no-NA (nothing missing): keep.
    if (nval == 0L || nval == length(val)) {
      return(val)
    }
    if (interp_within && nval > 1L) {
      return(approx(val, x = year, xout = year, rule = approx_rule,
                    method = if (between == "inter") "linear" else "constant",
                    f = if (between == "next") 1 else 0)$y)
    }
    # forward and/or backward fill only
    nval_first <- which(year == min(year[not_na]))[1]
    nval_last <- which(year == max(year[not_na]))[1]
    if (approx_rule[1] == 2 && nval_first > 1L) {
      val[1:nval_first] <- val[nval_first]
    }
    if (approx_rule[2] == 2 && nval_last < length(val)) {
      val[nval_last:length(val)] <- val[nval_last]
    }
    val
  }

  dt <- as.data.table(data)
  by_cols <- intersect(set_cols, names(dt))
  data.table::setorderv(dt, c(by_cols, "year"))
  if (length(by_cols) > 0L) {
    dt[, (value_col) := .interp_grp(year, get(value_col)), by = by_cols]
  } else {
    dt[, (value_col) := .interp_grp(year, get(value_col))]
  }

  ll <- dt |>
    arrange(across(any_of(c("region", "vintage", "year")))) |>
    as.data.table()

  if (!is.null(def_val)) {
    # replace NA values with default value
    ll[[value_col]][is.na(ll[[value_col]])] <- def_val
  }

  return(ll)

}


# =========================================================================== #
# Per-parameter interpolation pass ####
# =========================================================================== #
# One interpolation pass per `p*` parameter, operating on the full table of
# raw (sparse) values collected by `ob2mi` across all processes at once. Each
# value series (one per combination of the parameter's non-year dimensions) is
# interpolated across years using the parameter's own interpolation rule and
# default value, then filtered to the model's milestone years.

#' Normalise a parameter interpolation rule for `interpolate_numpar()`
#'
#' The canonical tokens are `back`/`inter`/`prev`/`next`/`forw`; `.interp_rule_aliases`
#' (R/class-parameter.R) lists the spellings accepted for each, and both doors
#' into a rule -- `newParameter()` and `settings@interpolation` -- normalise to
#' canonical, so a stored rule is always in that form. An empty/`NA` rule falls
#' back to linear interpolation only.
#' @noRd
.interp_rule_token <- function(rule) {
  # An empty rule means NO INTERPOLATION AT ALL -- not `inter`.
  # `strsplit("", ".")` yields no tokens, so `.interp_one_series()`
  # leaves `approx_rule` at c(1, 1) and `interp_within` FALSE: the
  # declared years stand, nothing is filled, and every other year falls
  # to the parameter's default. Coercing it to `inter` was the one place
  # the two engines disagreed -- the legacy one greps for the literals,
  # matches none, and fills with defVal throughout. Measured: no
  # catalogued parameter has an absent or NA rule, so that branch is
  # unreachable from `.modInp`; it means the same thing either way.
  if (length(rule) == 0 || is.na(rule[1])) return("")
  rule[1]
}

#' Broadcast partially-wildcarded key columns onto their member sets
#'
#' An NA in a key column means "every member of that dimension" -- the contract
#' `data-raw/classes-docs.yml` states for 160 slots ("NA for every region") and
#' `test-conflicting-rows.R` asserts at construction ("specific overrides
#' broadcast").
#'
#' When the column is ENTIRELY NA, `unfold_parameters()` materialises it late
#' and cheaply. When it carries a MIX of NA and named members, the NA rows used
#' to survive as their own `set_cols` tuple: a parallel series that anchored
#' nothing (so `back.inter.forw` back-filled over it) and was then dropped as
#' all-default. Expanding per row restores the contract, and taking the member
#' sets from `.fold_member_sets()` -- the same source the fully-NA path uses --
#' keeps the two spellings of "all regions" in agreement by construction.
#'
#' `expand_na_rows()` excludes members an explicit row already claims, but does
#' so across the WHOLE table, so it is called per group of the other keys:
#' precedence is judged cell by cell, not table-wide. Ungrouped, a wildcard at
#' 2025 beside named rows at 2030 would expand to nothing.
#' @noRd
.expand_partial_wildcards <- function(scen, raw, dims, pname = NULL) {
  cand <- intersect(c("region", "timeslice"), intersect(dims, names(raw)))
  if (length(cand) == 0) return(raw)
  # An OBJECT's own data decides, not the parameter's. A wildcard row has to be
  # materialised only where the SAME object also names members of that
  # dimension, because that is the only case where the two must meet in one
  # interpolation series. Judging it parameter-wide instead made an unrelated
  # object's rows change this one's representation: a supply declared with no
  # region at all stayed a wildcard row when interpolated alone and was
  # materialised when a second, region-keyed supply shared the parameter, so
  # the incremental (`base =`) and full paths disagreed on row count.
  ent <- setdiff(intersect(dims, names(raw)), c("region", "timeslice", "year"))
  mixed_ents <- function(cl) {
    if (length(ent) == 0) {
      v <- raw[[cl]]
      return(if (anyNA(v) && !all(is.na(v))) list(all = TRUE) else NULL)
    }
    key <- do.call(paste, c(raw[ent], list(sep = "
")))
    has_na <- tapply(is.na(raw[[cl]]), key, any)
    has_ex <- tapply(!is.na(raw[[cl]]), key, any)
    k <- names(has_na)[has_na & has_ex]
    if (length(k) == 0) NULL else list(all = FALSE, keys = k, key = key)
  }
  cand <- Filter(function(cl) !is.null(mixed_ents(cl)), cand)
  if (length(cand) == 0) return(raw)

  keys <- intersect(c(dims, "type"), names(raw))
  for (cl in cand) {
    # `.fold_member_sets()` answers in one of two shapes: a PER-ENTITY table
    # `data.frame(<key>, <dim>)` (the regions a given tech/sup/comm operates
    # in), or a one-column full member set from the `.entity_allowed()`
    # fallback. Joining on the entity key is the stricter reading -- a wildcard
    # means "every member this object operates at", not "every member in the
    # model" -- and it is the same answer `unfold_parameters()` gives the
    # fully-NA case.
    ms <- .fold_member_sets(scen, raw, dims = cl, pname = pname)[[cl]]
    if (is.null(ms)) next
    ms <- as.data.frame(ms)
    if (nrow(ms) == 0 || !cl %in% names(ms)) next
    by <- intersect(setdiff(names(ms), cl), names(raw))

    me <- mixed_ents(cl)
    if (is.null(me)) next
    in_scope <- if (isTRUE(me$all)) rep(TRUE, nrow(raw)) else me$key %in% me$keys
    na_rows <- raw[in_scope & is.na(raw[[cl]]), , drop = FALSE]
    # everything else is carried through untouched, wildcard rows of
    # single-spelling objects included
    ex_rows <- raw[!(in_scope & is.na(raw[[cl]])), , drop = FALSE]
    if (nrow(na_rows) == 0) next
    src <- na_rows[, setdiff(names(na_rows), cl), drop = FALSE]
    add <- if (length(by) > 0) {
      dplyr::inner_join(src, ms[, c(by, cl), drop = FALSE], by = by,
                        relationship = "many-to-many")
    } else {
      dplyr::cross_join(src, ms[, cl, drop = FALSE])
    }
    if (nrow(add) == 0) next
    # Explicit wins, judged cell by cell: drop only the cells an explicit row
    # already claims, so a wildcard still fills the rest of the dimension.
    #
    # The claim is per CELL, not per cell and bound type, which is the same
    # "most specific row wins" rule the bounds that stay unexpanded get from
    # `.bound_at()` (`test-fx-equ-families.R`). It matters because an `af.fx`
    # declaration has already been folded into a `lo` row and an `up` row by
    # the time this runs: suppressing only the matching type would land the
    # wildcard's `lo` half on a slice where an explicit `up` is the specific
    # value, and `lower > upper` would stop interpolation.
    cell <- intersect(setdiff(keys, "type"),
                      intersect(names(add), names(ex_rows)))
    if (nrow(ex_rows) > 0 && length(cell) > 0) {
      add <- dplyr::anti_join(add, unique(ex_rows[, cell, drop = FALSE]),
                              by = cell)
    }
    raw <- as.data.frame(dplyr::bind_rows(ex_rows, add))
  }
  raw
}

#' Interpolate a single value column across years for each set combination
#'
#' Builds the grid `distinct(set_cols) x year_seq` (where `year_seq` spans the
#' milestone years extended by any anchor years present in `raw`, so out-of-
#' horizon anchors can still drive back/forward extrapolation), joins the raw
#' values, interpolates with `interpolate_numpar()`, then keeps milestone years.
#' @noRd
.interp_one_series <- function(raw, set_cols, milestones, int_rule, def_val) {
  year_seq <- sort(unique(c(milestones, as.integer(raw$year))))

  # Values to drive interpolation. Rows with an explicit year are used as-is.
  # Rows with NA year represent a value held constant over the horizon, so they
  # are broadcast to every year in `year_seq`; an explicit-year value always
  # takes precedence over a broadcast value at the same (set_cols, year) key.
  raw_yr <- raw |> dplyr::filter(!is.na(year))
  raw_na <- raw |> dplyr::filter(is.na(year))
  vals <- raw_yr |> dplyr::select(dplyr::all_of(c(set_cols, "year", "value")))
  if (nrow(raw_na) > 0) {
    bc <- raw_na |>
      dplyr::select(dplyr::all_of(c(set_cols, "value"))) |>
      dplyr::distinct() |>
      dplyr::cross_join(dplyr::tibble(year = year_seq))
    if (nrow(vals) > 0) {
      bc <- dplyr::anti_join(bc, vals, by = c(set_cols, "year"))
    }
    vals <- dplyr::bind_rows(vals, bc)
  }

  grid <- raw |>
    dplyr::distinct(dplyr::across(dplyr::all_of(set_cols))) |>
    dplyr::cross_join(dplyr::tibble(year = year_seq))
  # `grid` is unique by construction, so this join can only ADD rows when
  # `vals` carries a repeated (set_cols, year) key. That multiplies the series
  # instead of interpolating it and every downstream total silently doubles,
  # which is the defect the construction-time checks exist to prevent -- fail
  # here rather than hand the solver a multiplied parameter.
  .n_grid <- nrow(grid)
  grid <- dplyr::left_join(grid, vals, by = c(set_cols, "year"))
  if (nrow(grid) != .n_grid) {
    dup <- vals[duplicated(vals[, c(set_cols, "year"), drop = FALSE]) |
                  duplicated(vals[, c(set_cols, "year"), drop = FALSE],
                             fromLast = TRUE), , drop = FALSE]
    dup <- utils::head(dup[do.call(order, as.list(dup[, c(set_cols, "year"),
                                                      drop = FALSE])), ,
                           drop = FALSE], 6L)
    stop("interpolation multiplied a series: ", nrow(grid), " rows from ",
         .n_grid, ". The data carries a repeated (",
         paste(c(set_cols, "year"), collapse = ", "),
         ") key; give each row a distinct key, or keep one row.
",
         "  repeated: ",
         paste(utils::capture.output(print(as.data.frame(dup))),
               collapse = "
  "),
         call. = FALSE)
  }
  out <- interpolate_numpar(
    data = grid, value_col = "value", set_cols = set_cols,
    int_rule = int_rule, def_val = def_val
  )
  out |> dplyr::filter(year %in% milestones, !is.na(value))
}

#' Build an empty (0-row) data table matching a parameter's schema
#'
#' Returns a 0-row copy of `param@data`, preserving its column names and
#' classes. Used to clear a parameter's data slot when interpolation leaves no
#' surviving rows, so the stale (sparse, possibly NA-indexed) raw data is not
#' written to the solver.
#' @param param a `parameter` object.
#' @returns a 0-row data frame / data.table with the parameter's schema.
#' @noRd
.empty_param_data <- function(param) {
  param@data[0, , drop = FALSE]
}

#' Write a parameter's data slot, honouring on-disk vs in-memory storage
#'
#' Shared write-back used by interpolation and trimming. For on-disk parameters
#' the existing on-disk `data` directory is replaced and the in-memory `@data`
#' is reset to the empty schema; for in-memory parameters `@data` is set
#' directly. `new_data` must already match the parameter's column schema.
#' @param scen scenario.
#' @param pn parameter name.
#' @param new_data data frame matching `param@data` columns.
#' @returns the scenario with the parameter slot updated.
#' @noRd
.interp_write_param <- function(scen, pn, new_data) {
  # the table changes: a reference into the dataset store no longer holds
  scen@modInp@parameters[[pn]] <- .param_ref_clear(scen@modInp@parameters[[pn]])
  param <- scen@modInp@parameters[[pn]]
  if (isOnDisk(param)) {
    ppath <- getObjPath(param)
    if (is.null(ppath)) {
      stop("On-disk parameter '", pn, "' has no path for write-back.")
    }
    data_dir <- file.path(ppath, "data")
    # Keep the store's own codec: re-deriving it used to recognize only
    # parquet-or-csv, so an arrow store got CSV written beside its `.arrow`
    # files and became unreadable (a dataset cannot mix codecs).
    fmt <- .store_format(data_dir, fp(scen@path, "scenario.yml"))
    unlink(data_dir, recursive = TRUE)
    .nd <- data.table::as.data.table(new_data)
    data2disk(.nd, path = data_dir, format = fmt)
    scen@modInp@parameters[[pn]] <-
      .param_restamp(scen@modInp@parameters[[pn]], .nd)
    scen@modInp@parameters[[pn]]@data <- reset_slot(.nd)
  } else {
    scen@modInp@parameters[[pn]]@data <- new_data
  }
  scen
}

#' Inverted parameter -> value-map registry
#'
#' Inverts `.value_map_def` (map -> source parameters) into a
#' parameter -> maps lookup, so a value parameter can be trimmed / validated
#' against the equation-domain maps that index it.
#' @returns named list: parameter name -> character vector of map names.
#' @noRd
.param_value_maps <- function() {
  reg <- list()
  for (mp in names(.value_map_def)) {
    for (sp in .value_map_def[[mp]]$source) {
      reg[[sp]] <- union(reg[[sp]], mp)
    }
  }
  reg
}

#' Trim numeric/bounds parameters to the domain of the maps that index them
#'
#' Drops rows of a value parameter that lie outside the union of the equation-
#' domain maps referencing it (lifespan window x membership). The maps are the
#' authority on the minimal domain, so any parameter row no map indexes is dead
#' data: it bloats the written model and (for unfolded scenarios) may carry a
#' stale wildcard NA that is out-of-domain in the solver.
#'
#' Intended for the unfolded (`fold = FALSE`) pipeline, where wildcard (NA)
#' dimensions have already been materialised. A parameter is left untouched when
#' none of its registered maps is available, to avoid clearing data whose map
#' was not built.
#' @param object scenario.
#' @param verbose logical; report per-parameter trim counts.
#' @param wipe_empty logical; when every registered map of a parameter is
#'   EMPTY, `TRUE` (the default) clears the parameter -- an empty gating map
#'   means the equation is not generated, so the data is dead. `FALSE` leaves
#'   such a parameter untouched, which is what a sparse scenario needs: a
#'   value-derived map can be empty there while the dense build's is not.
#' @returns scenario with trimmed parameter slots.
#' @export
#' @examples
#' \donttest{
#' topia_elc <- topia$modules$electricity
#' mod  <- newModel("TOPIA", data = topia_elc$repo,
#'                  calendar = topia$modules$calendars$d365_h24_1dps,
#'                  region = topia_elc$regions,
#'                  horizon = topia$modules$horizons$BY2025_50_by10,
#'                  discount = 0.05)
#' mod <- setGeoscale(mod, topia_elc$geoscale)
#' scen <- interpolate_model(mod, name = "EX")
#'
#' # drop the approximation context the scenario no longer needs; the
#' # parameters themselves are untouched
#' size(scen)
#' size(trim_parameters(scen))
#' }
trim_parameters <- function(object, verbose = isVerbose(2), wipe_empty = TRUE) {
  reg <- .param_value_maps()
  .prg <- if (length(reg) > 1L) .progressor(along = names(reg)) else NULL
  for (pn in names(reg)) {
    .prg_tick(.prg, message = pn)
    param <- object@modInp@parameters[[pn]]
    if (is.null(param)) next
    pdata <- get_data_slot(param)
    if (is.null(pdata) || nrow(pdata) == 0) next
    pdata <- as.data.frame(pdata)

    kept <- list()
    used_any <- FALSE
    for (mp in reg[[pn]]) {
      mpar <- object@modInp@parameters[[mp]]
      if (is.null(mpar)) next
      md <- get_data_slot(mpar)
      if (is.null(md)) next
      md <- as.data.frame(md)
      # Key on the map's declared dimensions (robust to an empty map whose data
      # slot may carry no columns), restricted to the parameter's own id cols.
      key <- intersect(intersect(colnames(pdata), mpar@dimSets), param@dimSets)
      if (length(key) == 0) next
      # An empty gating map means the equation is not generated, so on the DENSE
      # path the parameter is dead data and wiping it is right. In SPARSE mode a
      # value-derived map can be empty where the dense build's is not -- it was
      # built from the dropped rows (`mTradeRetUp` from `pTradeRet`, see
      # R/mapping-engine.R) -- and wiping would then remove rows the sparse
      # model still reads. `wipe_empty = FALSE` is the conservative branch the
      # write-time conversion takes; the dense path keeps the default.
      if (nrow(md) == 0 && !isTRUE(wipe_empty)) next
      used_any <- TRUE
      if (nrow(md) == 0) {
        kept[[mp]] <- pdata[0, , drop = FALSE]
      } else {
        kept[[mp]] <- dplyr::semi_join(
          pdata, dplyr::distinct(md[, key, drop = FALSE]), by = key
        )
      }
    }
    if (!used_any) next

    trimmed <- dplyr::distinct(dplyr::bind_rows(kept))
    if (nrow(trimmed) == nrow(pdata)) next

    new_data <- trimmed |>
      force_cols_classes() |>
      as.data.frame() |>
      (\(d) d[, colnames(param@data), drop = FALSE])()

    if (isTRUE(verbose)) {
      .say2("trim '", pn, "': ", nrow(pdata), " -> ", nrow(new_data),
              " rows")
    }
    object <- .interp_write_param(object, pn, new_data)
  }
  object
}

# Filter interpolated VALUE parameters (numpar/bounds) to the scenario's DECLARED
# calendar timeslices (scen@modInp@sets$timeslice, sourced from scen@settings@calendar).
# A sampled calendar declares fewer timeslices (that is the point of sampling); any
# interpolated row for a timeslice the calendar does not declare is excessive data.
# GAMS errors on data indexed by an undeclared timeslice; other backends tolerate it
# via gating maps but carry needless bulk (e.g. pWeather at full 8760h). Legacy
# interpolate_model filtered by default; this restores it. Runs BEFORE fold/prune
# so both the sparse (fold) and dense paths benefit. Maps are built later and are
# already calendar-consistent, so only value parameters need this.
.filter_params_by_declared_timeslices <- function(scen, verbose = FALSE,
                                                  params = NULL) {
  sl <- scen@modInp@sets$timeslice
  if (is.null(sl) || length(sl) == 0L) return(scen)
  sl <- as.character(sl)
  for (pn in .param_subset(scen, params)) {
    param <- scen@modInp@parameters[[pn]]
    if (is.null(param) || !(param@type %in% c("numpar", "bounds"))) next
    pdata <- get_data_slot(param)
    if (is.null(pdata) || nrow(pdata) == 0L) next
    scols <- intersect(c("timeslice", "timeslicep", "timeslice.1"), colnames(pdata))
    if (length(scols) == 0L) next
    # NA in a timeslice column is a wildcard ("applies to all timeslices", the sparse/fold
    # representation of a timeslice-independent value) -> always keep it. Drop a row only
    # when it names a CONCRETE timeslice the calendar does not declare.
    keep <- Reduce(`&`, lapply(scols, function(cc) {
      v <- as.character(pdata[[cc]]); is.na(v) | v %in% sl
    }))
    if (all(keep)) next
    new_data <- as.data.frame(pdata)[keep, , drop = FALSE]
    if (isTRUE(verbose)) {
      .say2("cal-filter '", pn, "': ", nrow(pdata), " -> ", nrow(new_data), " rows")
    }
    scen <- .interp_write_param(scen, pn, new_data)
  }
  scen
}

#' Validate interpolated scenario parameters
#'
#' Runs a set of post-interpolation consistency checks over the numeric / bounds
#' / map parameters of a scenario and reports any issues. Checks:
#' \itemize{
#'   \item \strong{NA index columns}: no NA in a parameter's `dimSets` id
#'     columns. When `fold = TRUE`, NA is permitted only in the trimmable
#'     dimensions (region / timeslice / vintage, which fold encodes as wildcards);
#'     when `fold = FALSE`, no NA is permitted in any id column.
#'   \item \strong{Schema}: data columns match the declared `dimSets`
#'     (plus `value`, and `type` for bounds).
#'   \item \strong{Duplicate keys}: no duplicate id tuples.
#'   \item \strong{Map vs parameter (correctness)}: every tuple of a value map is
#'     covered by its source parameter; a missing value would otherwise be
#'     silently replaced by the solver default.
#'   \item \strong{Parameter vs map (efficiency)}: value parameter rows lie
#'     within the union of their maps (no orphan / out-of-domain rows). After
#'     trimming this must hold exactly.
#'   \item \strong{Free meals}: every object with flow variables has its
#'     governing constraints. A storage without its balance chain, or a
#'     trade corridor without its flow-capacity link, would supply the
#'     balance unbounded and solve to OPTIMAL with a meaningless objective
#'     -- structural. Missing charge/discharge or availability bounds are
#'     advisory, since an open (`Inf`) side deliberately produces no
#'     equation.
#'   \item \strong{Calendar chronology}: the timeslice successor chain (the
#'     storage balance and ramping order) is derived from the calendar's
#'     timetable row order; a row order that contradicts the timetable's own
#'     timeframe columns is structural.
#' }
#'
#' Structural findings always stop; `action` governs the advisory ones.
#' [interpolate_model()] runs this automatically (`validate = TRUE`, action
#' `"warn"`); call it directly to re-check a scenario or to collect the
#' findings table.
#'
#' @param object an interpolated scenario.
#' @param fold logical or character; whether (or in which dimensions) the
#'   scenario is folded, so NA wildcards are allowed there.
#' @param action one of `"warn"` (default), `"stop"`, `"silent"`: how to
#'   report advisory issues.
#' @returns (invisibly) a data frame of findings with columns `parameter`,
#'   `check`, `detail`, `severity`.
#' @export
#' @examples
#' \donttest{
#' topia_elc <- topia$modules$electricity
#' mod  <- newModel("TOPIA", data = topia_elc$repo,
#'                  calendar = topia$modules$calendars$d365_h24_1dps,
#'                  region = topia_elc$regions,
#'                  horizon = topia$modules$horizons$BY2025_50_by10,
#'                  discount = 0.05)
#' mod <- setGeoscale(mod, topia_elc$geoscale)
#' scen <- interpolate_model(mod, name = "EX")
#'
#' # no rows means every parameter's domain, bounds and defaults agree
#' validate_scenario_parameters(scen, action = "silent")
#' }
validate_scenario_parameters <- function(object, fold = TRUE,
                                          action = c("warn", "stop", "silent")) {
  action <- match.arg(action)
  # Dimensions in which a fold wildcard (NA) is legitimate. `fold` may be the
  # legacy logical (TRUE -> the original trimmable dims) or the character vector of
  # dims actually folded (region / timeslice / year / comm / tech / stg / trade).
  # `year` joins the logical alias so it tracks `interpolate_model(fold = TRUE)`;
  # the interp call site passes the resolved character vector, so this branch
  # only serves direct callers.
  trim_dims <- if (isTRUE(fold)) c("region", "timeslice", "year", "vintage")
    else if (is.character(fold)) fold else character(0)
  issues <- list()
  # `severity`: "structural" means the model cannot be correct -- a populated
  # map whose source parameter is empty writes out as missing data and solves
  # to OPTIMAL with objective 0. Those are errors whatever `action` says;
  # `action` governs only the advisory findings.
  add <- function(parameter, check, detail, severity = "advisory") {
    issues[[length(issues) + 1L]] <<-
      data.frame(parameter = parameter, check = check, detail = detail,
                 severity = severity, stringsAsFactors = FALSE)
  }

  # Progress bar: this pass scans every parameter's rows (and the value-map
  # coverage joins below), the slowest stage on large models. Mirror ob2mi's
  # progressor so a registered handler shows movement instead of a frozen line.
  # Silent when no handler is set. Steps: all parameters + all value maps.
  pnames <- names(object@modInp@parameters)
  .n_val <- length(pnames) + length(.value_map_def)
  .prg <- if (.n_val > 0) .progressor(steps = .n_val) else NULL

  for (pn in pnames) {
    # Advance for EVERY parameter (incl. skipped types/empties) so the bar
    # reaches 100% instead of freezing short of the end.
    if (!is.null(.prg)) .prg(message = pn)
    param <- object@modInp@parameters[[pn]]
    ptype <- as.character(param@type)
    if (!(ptype %in% c("numpar", "bounds", "map"))) next
    # A map held as its rule alone: its columns are the dims (checked when the
    # rule was recorded) and its tuples are distinct; an NA can only come from
    # a rule table. Its rows are enumerated here in verify mode only.
    if (.rule_only(param) && .rules_direct()) {
      rule <- param@misc$rule
      ids <- rule$cols[!sub("\\.[0-9]+$", "", rule$cols) %in% trim_dims]
      for (cc in ids) {
        if (any(vapply(rule$tables, function(t) cc %in% names(t) && anyNA(t[[cc]]),
                       logical(1)))) {
          add(pn, "na_index", paste0("NA in id column '", cc, "' of a rule table"))
        }
      }
      next
    }
    d <- get_data_slot(param)
    if (is.null(d) || nrow(d) == 0) next
    d <- as.data.frame(d)
    # Id columns are the actual data columns minus the `value` column. Using the
    # data column names (rather than `intersect(dimSets, ...)`) preserves
    # repeated dimensions, which data frames disambiguate with a `.N` suffix
    # (e.g. a (timeslice, timeslice) map becomes columns `timeslice`, `timeslice.1`); collapsing
    # them would mis-key duplicate and NA checks. For bounds parameters the
    # bound `type` (lo / up / fx) is kept as an id column so that a `lo` and an
    # `up` row on the same dimensions are NOT counted as a duplicate key; `type`
    # is absent from `dimSets`, so the schema check below ignores it, and it is
    # never NA, so the NA check is unaffected.
    val_cols <- "value"
    id_cols <- setdiff(colnames(d), val_cols)
    # Base dimension name (drops the `.N` disambiguation suffix) for matching a
    # column against the trimmable-dimension set.
    base_dim <- sub("\\.[0-9]+$", "", id_cols)

    # NA index columns
    na_allowed <- id_cols[base_dim %in% trim_dims]
    for (cc in setdiff(id_cols, na_allowed)) {
      n_na <- sum(is.na(d[[cc]]))
      if (n_na > 0) {
        add(pn, "na_index", paste0(n_na, " NA in id column '", cc, "'"))
      }
    }

    # Schema: declared dimSets present (compare multiset counts so a repeated
    # dimension must appear the right number of times in the data).
    want <- table(param@dimSets)
    have <- table(base_dim)
    missing_cols <- character(0)
    for (dn in names(want)) {
      have_n <- if (dn %in% names(have)) have[[dn]] else 0L
      if (have_n < want[[dn]]) {
        missing_cols <- c(missing_cols,
                          paste0(dn, " (need ", want[[dn]], ", have ", have_n, ")"))
      }
    }
    if (length(missing_cols) > 0) {
      add(pn, "schema", paste0("missing id column(s): ",
                               paste(missing_cols, collapse = ", ")))
    }

    # Duplicate id tuples. Radix duplicated(): the data.frame method pastes
    # every column per row, which dominated validation on large parameters.
    if (length(id_cols) > 0) {
      key <- d[, id_cols, drop = FALSE]
      n_dup <- sum(duplicated(as.data.table(key)))
      if (n_dup > 0) {
        # Structural: a repeated id tuple in a written parameter is not a
        # warning-level oddity. The backends index by the id columns, so the
        # solver receives one cell declared twice -- GLPK takes the last, the
        # Arrow/data.frame paths multiply the row through later joins. The
        # constructor refuses these, so anything arriving here came from a
        # store, a converter, or a code path that bypassed `.data2slots()`.
        add(pn, "duplicate_key", paste0(n_dup, " duplicate id tuple(s)"),
            severity = "structural")
      }
    }

    # A value too small to be meant. `newConstraint(replace_zerros = 1e-20)`
    # put one in every zero right-hand side, and nothing reported it: a tiny
    # RIGHT-HAND SIDE is not a matrix coefficient, so `audit_coefficients()`
    # skips it by design, and no other check looks at magnitudes.
    #
    # Advisory, not structural: a real coefficient can legitimately be small
    # (a trace emission factor, a unit conversion), so this says what it found
    # and leaves the build alone. `tol` is well below anything an energy model
    # means -- `1e-12` of a GW or a Mt is not a quantity.
    for (vc in intersect(val_cols, colnames(d))) {
      v <- suppressWarnings(as.numeric(d[[vc]]))
      tiny <- which(!is.na(v) & v != 0 & abs(v) < .tiny_value_tol())
      if (length(tiny)) {
        sm <- v[tiny][which.min(abs(v[tiny]))]
        add(pn, "tiny_value",
            paste0(length(tiny), " non-zero value(s) below ",
                   format(.tiny_value_tol()), " (smallest ", format(sm, digits = 3),
                   "); round(scenario) or write_model(round = TRUE) clears them"))
      }
    }
  }

  # A constraint with no `rhs` table carries its `defVal` as a LITERAL in the
  # compiled equation and creates no `pCnsRhs*` parameter, so the scan above
  # cannot see it. That is the shape the shipped TOPIA `GREEN_H2` lever uses,
  # and it is where `newConstraint(replace_zerros = 1e-20)` is still visible in
  # a model built before the default changed.
  for (cn in names(object@modInp@user_constraints)) {
    eqt <- object@modInp@user_constraints[[cn]]$equation
    if (is.null(eqt) || !nzchar(eqt)) next
    lit <- .tiny_literal_spans(eqt, .tiny_value_tol())
    if (is.null(lit)) next
    add(cn, "tiny_value",
        paste0(length(lit$start), " literal(s) below ",
               format(.tiny_value_tol()), " in the constraint equation (",
               paste(utils::head(unique(lit$text), 3), collapse = ", "),
               "); round(scenario) or write_model(round = TRUE) clears them"))
  }

  # Map <-> parameter coverage checks.
  #
  # A value map is built from the UNION of its source parameters' value domains
  # (`.value_map_def`): a map tuple is covered if ANY source supplies a defined
  # value at it. The check is therefore MAP-centric and union-aware -- it pools
  # all sources before testing coverage, so an individually empty source (e.g.
  # `pStorageCostInp`) that is covered by a sibling (`pStorageCostStore`) is not
  # reported.
  for (mp in names(.value_map_def)) {
    if (!is.null(.prg)) .prg(message = mp)
    # The storage part domains are "sources OR declared on the object", so a
    # tuple with no parameter behind it is legitimate there: a part the user
    # declared but did not size. The `unsized_part` advisory below reports that
    # case, and a coverage test against the sources alone would call it
    # structural.
    if (mp %in% .storage_part_maps) next
    mpar <- object@modInp@parameters[[mp]]
    if (is.null(mpar)) next
    # a map held as its rule alone was decided from its sources (enumerated
    # and checked in verify mode)
    if (.rule_only(mpar) && .rules_direct()) next
    md <- get_data_slot(mpar)
    if (is.null(md) || nrow(md) == 0) next
    md <- as.data.frame(md)
    map_dims <- colnames(md)
    sources <- .value_map_def[[mp]]$source

    # Union of the source value domains, projected onto the map's columns and
    # restricted to defined (non-NA) values -- mirrors `.build_value_map_std`.
    union_src <- NULL
    for (sp in sources) {
      sp_par <- object@modInp@parameters[[sp]]
      if (is.null(sp_par)) next
      sd <- get_data_slot(sp_par)
      if (is.null(sd) || nrow(sd) == 0) next
      sd <- as.data.frame(sd)
      if (!is.null(sd$value)) sd <- sd[!is.na(sd$value), , drop = FALSE]
      if (nrow(sd) == 0) next
      sd <- sd[, intersect(map_dims, colnames(sd)), drop = FALSE]
      union_src <- dplyr::bind_rows(union_src, dplyr::distinct(sd))
    }

    src_label <- paste(sources, collapse = " + ")
    if (is.null(union_src) || nrow(union_src) == 0) {
      add(mp, "map_not_in_param",
          paste0("map has ", nrow(md),
                 " tuple(s) but source(s) '", src_label, "' are empty"),
          severity = "structural")
      next
    }
    union_src <- dplyr::distinct(union_src)

    key <- intersect(map_dims, colnames(union_src))
    if (length(key) == 0) next
    # A folded source carries wildcard (NA) values in trimmable dimensions that
    # cover every member of that dimension. Such columns must be dropped from
    # the coverage key, otherwise a literal join would falsely report the
    # explicit map tuples as uncovered.
    wild_cols <- key[vapply(key, function(cc) any(is.na(union_src[[cc]])),
                            logical(1))]
    jkey <- setdiff(key, wild_cols)
    if (length(jkey) == 0) next
    mk <- dplyr::distinct(md[, jkey, drop = FALSE])
    uncovered <- dplyr::anti_join(
      mk, dplyr::distinct(union_src[, jkey, drop = FALSE]), by = jkey
    )
    if (nrow(uncovered) > 0) {
      add(mp, "map_not_in_param",
          paste0(nrow(uncovered), " map tuple(s) not covered by source(s) '",
                 src_label, "' (would use solver default)"))
    }
  }

  # The same coverage test for CONSTRAINT maps. A `meq*` map is a domain
  # intersected with the parameter that drives it, so "no data = no constraint":
  # a tuple with no value behind it is a constraint the modeller never wrote.
  # Measured case: a process declared coarser than its commodity got
  # `meqTechAfcInpUp` rows at the commodity's finer slices while `pTechAfc` sat
  # at the process's own -- the bound then read the writer's `default 0` and
  # shut the process down with no capacity at all.
  for (mp in names(.constraint_map_def)) {
    spec <- .constraint_map_def[[mp]]
    if (is.null(spec$source)) next
    # A `structural = TRUE` entry is instantiated over its WHOLE domain by
    # design and its parameter's declared default binds -- `pTechAf` up = 1 is
    # the plain capacity limit, written for every slice the user left blank.
    # `structural_in` is the same thing on part of the domain. Only the
    # data-driven maps carry the "no data = no constraint" invariant.
    if (isTRUE(spec$structural) || !is.null(spec$structural_in)) next
    mpar <- object@modInp@parameters[[mp]]
    if (is.null(mpar)) next
    # a map held as its rule alone covers only cells its source defines whole
    # (`.tech_af_cells()`); enumerated and checked in verify mode
    if (.rule_only(mpar) && .rules_direct()) next
    md <- get_data_slot(mpar)
    if (is.null(md) || nrow(md) == 0) next
    md <- as.data.frame(md)
    sp_par <- object@modInp@parameters[[spec$source]]
    if (is.null(sp_par)) next
    sd <- get_data_slot(sp_par)
    if (is.null(sd) || nrow(sd) == 0) next
    sd <- as.data.frame(sd)
    # a bounds source carries both sides; keep only the one this map drives
    if (!is.null(spec$types) && "type" %in% colnames(sd)) {
      sd <- sd[sd$type %in% spec$types, , drop = FALSE]
      if (nrow(sd) == 0) next
    }
    key <- intersect(colnames(md), colnames(sd))
    key <- setdiff(key, c("value", "type"))
    wild <- key[vapply(key, function(cc) any(is.na(sd[[cc]])), logical(1))]
    key <- setdiff(key, wild)
    if (length(key) == 0) next
    uncovered <- dplyr::anti_join(dplyr::distinct(md[, key, drop = FALSE]),
                                  dplyr::distinct(sd[, key, drop = FALSE]),
                                  by = key)
    if (nrow(uncovered) > 0) {
      add(mp, "constraint_not_in_param",
          paste0(nrow(uncovered), " constraint tuple(s) with no value in '",
                 spec$source, "' (the bound would read the solver default)"),
          severity = "structural")
    }
  }

  # Free-meal guards: a populated variable DOMAIN whose governing constraint
  # map has no rows for an object leaves that object's variable unbounded on
  # that side -- storage discharging without a level chain is free energy,
  # reported OPTIMAL. The storage-balance and trade-capacity links are
  # structural (no legitimate model omits them); the af/power bounds are
  # advisory, since an open (Inf) side deliberately produces no equation.
  #
  # `within` restricts a guard to objects for which the bound is meant to
  # exist: the charging part is optional, so a reservoir-only storage is not
  # missing a charger rating it never declared.
  guards <- list(
    list(domain = "mvStorageLevel", by = "stg", requires = "meqStorageLevel",
         severity = "structural",
         meaning = "no storage balance chain: level unlinked from flows (free energy)"),
    list(domain = "mvStorageInp", by = "stg", requires = c("meqStorageInpUp", "meqStorageInpFx"),
         severity = "advisory", within = "mStorageInpCap",
         meaning = "charging power bound removed by inp.af.up = Inf: the rate is not tied to the charger rating"),
    list(domain = "mvStorageOut", by = "stg", requires = c("meqStorageOutUp", "meqStorageOutFx"),
         severity = "advisory", within = "mStorageOutCap",
         meaning = "discharging power bound removed by out.af.up = Inf: the rate is not tied to the discharger rating"),
    list(domain = "mvTradeIr", by = "trade", requires = "meqTradeCapFlow",
         severity = "structural",
         meaning = "no trade flow-capacity link (unbounded transmission)"),
    list(domain = "mvTechAct", by = "tech",
         requires = c("meqTechAfUp", "meqTechAfFx"),
         severity = "advisory",
         meaning = "no activity-capacity bound")
  )
  .members <- function(nm, col) {
    p <- object@modInp@parameters[[nm]]
    if (is.null(p)) return(NULL)
    .map_members(p, col)
  }
  for (g in guards) {
    have <- .members(g$domain, g$by)
    if (is.null(have) || length(have) == 0) next
    if (!is.null(g$within)) {
      have <- intersect(have, .members(g$within, g$by) %||% character(0))
      if (length(have) == 0) next
    }
    got <- unlist(lapply(g$requires, .members, col = g$by))
    if (is.null(got)) got <- character(0)
    missing <- setdiff(have, got)
    if (length(missing) > 0) {
      add(g$requires[1], "free_meal",
          paste0(g$meaning, " for ", length(missing), " object(s): ",
                 paste(utils::head(missing, 5), collapse = ", ")),
          severity = g$severity)
    }
  }

  # A storage part the user declared but never sized: its capacity carries no
  # price and no bound, so the LP sets it to whatever the flows ask for and the
  # flow is not limited by a rating. The part itself is legitimate -- a
  # declaration on it is what brings it into being -- so this is advisory.
  for (pt in list(
    list(part = "inp", map = "mStorageInpCap", what = "charger",
         flow = "charging",
         how = "inp.invcost, inp.cap.up, inp2stg or inp2out"),
    list(part = "out", map = "mStorageOutCap", what = "discharger",
         flow = "discharging",
         how = "out.invcost, out.cap.up, duration or inp2out"))) {
    mpar <- object@modInp@parameters[[pt$map]]
    md <- if (is.null(mpar)) NULL else get_data_slot(mpar)
    if (is.null(md) || nrow(md) == 0) next
    md <- as.data.frame(md)
    key <- intersect(c("stg", "region", "year"), colnames(md))
    if (!length(key)) next
    sized <- tryCatch(object@misc$.part_sized[[pt$map]], error = function(e) NULL)
    free <- if (is.null(sized) || !NROW(sized)) {
      dplyr::distinct(md[, key, drop = FALSE])
    } else {
      dplyr::anti_join(dplyr::distinct(md[, key, drop = FALSE]),
                       dplyr::distinct(as.data.frame(sized)[, key, drop = FALSE]),
                       by = key)
    }
    if (!NROW(free)) next
    # named per cell, because a part priced in one region and free in another is
    # exactly the case a per-object test misses
    who <- unique(as.character(free$stg))
    add(pt$map, "unsized_part",
        paste0(pt$what, " capacity is declared but nothing sizes it:\n",
               "      the model sets it freely, so ", pt$flow,
               " is not limited by a rating\n",
               "      at ", NROW(free), " cell(s) of ", length(who),
               " object(s): ", paste(utils::head(who, 5), collapse = ", "),
               "\n      give it ", pt$how))
  }

  # A levy on a storage part that does not exist charges nothing. The LP term is
  # summed over the part's own capacity map in eqTaxCost / eqSubCost, so a rate
  # on a cell outside it is silently free. `.levy_check_stg_cap()` runs on the
  # object and can only see its rate columns; the parts exist after the maps are
  # built. Advisory, not an error: a levy selecting every storage legitimately
  # sweeps reservoir-only ones. Tested against the part's CAPACITY map for the
  # `ncap` columns too -- a cell outside the NEW map usually means no investment
  # window rather than no part.
  local({
    pget <- function(nm) tryCatch({
      pr <- object@modInp@parameters[[nm]]
      if (is.null(pr)) return(NULL)
      d <- as.data.frame(get_data_slot(pr))
      if (is.null(d) || !nrow(d)) NULL else d
    }, error = function(e) NULL)
    sp <- pget("mStorageSpan")
    if (is.null(sp) || !"stg" %in% colnames(sp)) return(invisible())
    stg_all <- unique(as.character(sp$stg))
    for (lv in list(
      list(map = "mStorageInpCap", what = "charger",
           pars = c("pTaxProcInpCap", "pTaxProcInpNcap",
                    "pSubProcInpCap", "pSubProcInpNcap"),
           how = "inp.invcost, inp.cap.up, inp2stg or inp2out"),
      list(map = "mStorageOutCap", what = "discharger",
           pars = c("pTaxProcOutCap", "pTaxProcOutNcap",
                    "pSubProcOutCap", "pSubProcOutNcap"),
           how = "out.invcost, out.cap.up, duration or inp2out"))) {
      md <- pget(lv$map)
      have <- if (is.null(md) || !all(c("stg", "region", "year") %in% colnames(md)))
        NULL else dplyr::distinct(data.frame(
          stg = as.character(md$stg), region = as.character(md$region),
          year = as.integer(md$year), stringsAsFactors = FALSE))
      for (pn in lv$pars) {
        pd <- pget(pn)
        if (is.null(pd) ||
            !all(c("process", "region", "year", "value") %in% colnames(pd))) next
        pd <- pd[!is.na(pd$value) & pd$value != 0 &
                   !is.na(pd$region) & !is.na(pd$year) &
                   as.character(pd$process) %in% stg_all, , drop = FALSE]
        if (!nrow(pd)) next
        cells <- dplyr::distinct(data.frame(
          stg = as.character(pd$process), region = as.character(pd$region),
          year = as.integer(pd$year),
          levy = if ("levy" %in% colnames(pd)) as.character(pd$levy)
                 else NA_character_, stringsAsFactors = FALSE))
        gap <- if (is.null(have)) cells else
          dplyr::anti_join(cells, have, by = c("stg", "region", "year"))
        if (!NROW(gap)) next
        who <- unique(gap$stg)
        lvs <- unique(gap$levy[!is.na(gap$levy)])
        add(pn, "levy_no_part",
            paste0("charges a ", lv$what, " that does not exist, so it charges ",
                   "nothing -- declare the part (", lv$how, ") or levy the ",
                   "reservoir (stg.cap / stg.ncap) -- at ", NROW(gap),
                   " cell(s) of ", length(who), " object(s): ",
                   paste(utils::head(who, 5), collapse = ", "),
                   if (length(lvs))
                     paste0("; levy ", paste(utils::head(lvs, 3), collapse = ", "))
                   else ""))
      }
    }
  })

  # Variant provenance: `sets$variant` is the authoritative map from a minted
  # process name to its (base, vintage, cluster) cell, and the documented rule is
  # that a name is never parsed back into coordinates. That only holds if the
  # table and the names agree, which the expansion guarantees at mint time but
  # nothing re-checks on a scenario loaded from disk, assembled another way, or
  # read back after `variantPrefix` changed. Re-derive every name from the
  # scenario's OWN stored prefix.
  local({
    tv <- tryCatch(object@modInp@sets$variant, error = function(e) NULL)
    if (is.null(tv) || NROW(tv) == 0) return(invisible(NULL))
    tv <- as.data.frame(tv)
    need <- c("name", "base", "vintage", "cluster")
    if (!all(need %in% colnames(tv))) {
      add("variant", "variant_provenance",
          paste0("the provenance table lacks column(s): ",
                 paste(setdiff(need, colnames(tv)), collapse = ", ")),
          severity = "structural")
      return(invisible(NULL))
    }
    dup <- unique(tv$name[duplicated(tv$name)])
    if (length(dup) > 0L) {
      add("variant", "variant_provenance",
          paste0(length(dup), " variant name(s) appear more than once: ",
                 paste(utils::head(dup, 5), collapse = ", ")),
          severity = "structural")
    }
    prefix <- .variant_prefix(object)
    minted <- vapply(seq_len(nrow(tv)), function(i) {
      .variant_name(tv$base[i], tv$vintage[i], tv$cluster[i], prefix)
    }, character(1))
    off <- which(minted != tv$name)
    if (length(off) > 0L) {
      det <- paste0('"', tv$name[off], '" should be "', minted[off], '"')
      add("variant", "variant_provenance",
          paste0(length(off), " variant name(s) do not match their (base, ",
                 "vintage, cluster) under this scenario's variantPrefix (",
                 paste0(names(prefix), " = ", prefix, collapse = ", "), "): ",
                 paste(utils::head(det, 5), collapse = ", ")),
          severity = "structural")
    }
    # a base technology of capacity variants keeps the declared name when the
    # object has no clusters
    same <- which(tv$name == tv$base &
                    !(if ("role" %in% names(tv)) tv$role %in% "base" else FALSE))
    if (length(same) > 0L) {
      add("variant", "variant_provenance",
          paste0(length(same), " variant(s) carry their base's own name, so the ",
                 "base was not replaced: ",
                 paste(utils::head(tv$name[same], 5), collapse = ", ")),
          severity = "structural")
    }
    proc <- tryCatch(as.character(object@modInp@sets$process),
                     error = function(e) character())
    if (length(proc) > 0L) {
      gone <- setdiff(tv$name, proc)
      if (length(gone) > 0L) {
        add("variant", "variant_provenance",
            paste0(length(gone), " variant(s) are not members of `process`, so ",
                   "no equation can reach them: ",
                   paste(utils::head(gone, 5), collapse = ", ")),
            severity = "structural")
      }
    }
  })

  # No-disaggregation guard: a commodity FINER than the process may appear only
  # as an INPUT (see the rule in R/process-levels.R). An output or stored
  # commodity finer than its process lands at the process's cell, where that
  # commodity has no balance row, so the production enters no balance and is
  # silently discarded -- the model solves and simply never builds the object.
  # `.assert_process_geoframe()` refuses this at interpolation; this repeats it
  # on the finished scenario, so a modInp assembled or edited another way is
  # caught too.
  local({
    ag <- rbind(
      .pl_agg_pairs(object, "mTechProcAggRegion", "tech"),
      .pl_agg_pairs(object, "mStorageProcAggRegion", "stg")
    )
    if (is.null(ag) || nrow(ag) == 0) return(invisible(NULL))
    outs <- tryCatch(get_process_outputs(object), error = function(e) list())
    stg <- tryCatch(get_process_stored(object), error = function(e) list())
    aout <- tryCatch(.process_aux_outputs(object), error = function(e) list())
    bad <- ag[vapply(seq_len(nrow(ag)), function(i) {
      p <- ag$process[i]; cm <- ag$comm[i]
      cm %in% as.character(outs[[p]]) || cm %in% aout[[p]] || cm %in% as.character(stg[[p]])
    }, logical(1)), , drop = FALSE]
    if (nrow(bad) == 0) return(invisible(NULL))
    add("mTechProcAggRegion", "no_disaggregation",
        paste0("commodit(ies) finer than their process but NOT used only as an ",
               "input -- an output or stored commodity cannot be ",
               "disaggregated: ",
               paste(utils::head(paste0(bad$process, "/", bad$comm), 5),
                     collapse = ", ")),
        severity = "structural")
  })

  # Chronology guard: the storage/ramping chain AND the timeslice family are
  # both derived from timetable ROW ORDER, so a scrambled order (hour-major
  # rows chain the same wall-clock hour across parent frames) stays
  # self-consistent between them. The truth is the timetable's own COLUMNS:
  # every child's positional parent must appear in the child's own timetable
  # row -- as the timeslice name the row holds for that timeframe, or, in a
  # table that still holds labels, as a label or a composite of them.
  cal <- tryCatch(object@settings@calendar, error = function(e) NULL)
  fam <- if (is.null(cal)) NULL else
    tryCatch(as.data.frame(cal@timeslice_family), error = function(e) NULL)
  tt <- if (is.null(cal)) NULL else
    tryCatch(as.data.frame(cal@timetable), error = function(e) NULL)
  if (!is.null(fam) && nrow(fam) > 0 && !is.null(tt) && nrow(tt) > 0) {
    frame_cols <- .calendar_frames(cal)
    leaf_ts <- .calendar_leaves(cal)
    # every label of the child's own row, plus the composite timeslice ids of
    # its ancestors (family parents at intermediate levels are composites)
    labels_of <- new.env(parent = emptyenv())
    for (i in seq_len(nrow(tt))) {
      row_labels <- as.character(unlist(tt[i, frame_cols], use.names = FALSE))
      # composite prefixes: d060, d060_h00 style ancestors
      comp <- Reduce(function(a, b) paste(a, b, sep = "_"),
                     row_labels[-1], accumulate = TRUE)
      assign(leaf_ts[i],
             unique(c(row_labels, comp)), envir = labels_of)
    }
    child_ts <- as.character(fam$child)
    ok <- vapply(seq_len(nrow(fam)), function(k) {
      labs <- if (exists(child_ts[k], envir = labels_of, inherits = FALSE))
        get(child_ts[k], envir = labels_of) else NULL
      is.null(labs) || as.character(fam$parent[k]) %in% labs
    }, logical(1))
    n_bad <- sum(!ok)
    if (n_bad > 0) {
      add("timeslice_family", "chronology",
          sprintf(paste0("%d of %d parent assignments do not match the ",
                         "child's own timetable row; the timetable row ",
                         "order is non-chronological (hour-major?)"),
                  n_bad, nrow(fam)),
          severity = "structural")
    }
  }

  # Coefficient scale: the activity bounds read
  # `af * cap2act * pTimesliceShare * capacity`, so the coefficient on the
  # capacity variable is `cap2act x share` (times an availability <= 1). Far
  # from 1 it sits in a row with a 1 on the activity variable, and the row
  # ratio is what a solver has to scale away: an hourly calendar with
  # cap2act = 1 puts 1.1e-4 there. The remedy is the unit choice, not data.
  sc <- .vsp_coefficient_scale(object)
  for (i in seq_len(nrow(sc))) {
    add(sc$parameter[i], "coefficient_scale", sc$detail[i])
  }

  res <- if (length(issues) == 0) {
    data.frame(parameter = character(0), check = character(0),
               detail = character(0), severity = character(0),
               stringsAsFactors = FALSE)
  } else {
    do.call(rbind, issues)
  }

  .fmt <- function(d) paste0("  [", d$check, "] ", d$parameter, ": ",
                             d$detail, collapse = "\n")
  .structural <- res[res$severity == "structural", , drop = FALSE]
  .advisory <- res[res$severity != "structural", , drop = FALSE]

  # Always announce the count through message(): warnings are routinely
  # wrapped in suppressWarnings() around a solve, which is how a correct
  # diagnosis of this exact failure went unseen for a day.
  if (nrow(res) > 0) {
    .say("validate_scenario_parameters: ", nrow(res), " issue(s) (",
            nrow(.structural), " structural, ", nrow(.advisory),
            " advisory)")
  }

  # Structural findings are not silenceable: the model would be written out
  # with missing data and solve to OPTIMAL with a meaningless objective.
  if (nrow(.structural) > 0) {
    stop("validate_scenario_parameters: ", nrow(.structural),
         " structural issue(s) -- the model would be written out with ",
         "missing data:\n", .fmt(.structural), call. = FALSE)
  }
  if (nrow(.advisory) > 0 && action != "silent") {
    msg <- paste0("validate_scenario_parameters: ", nrow(.advisory),
                  " issue(s):\n", .fmt(.advisory))
    if (action == "stop") stop(msg, call. = FALSE) else
      warning(msg, call. = FALSE)
  }

  invisible(res)
}

# One `.interp_one_series()` pass per (rule, default) group of a parameter's
# rows. `ov` is `param@misc$override`: one row per overriding member, carrying
# the dim column to filter on. Rows no override claims keep the parameter's own
# rule, so they are the last group.
#' @noRd
.interp_groups <- function(raw, ov, bound, rule, defv, set_cols, milestones) {
  if (is.null(ov) || !nrow(ov) || !(ov$dim[1] %in% names(raw))) {
    return(list(list(rows = raw, rule = rule, defv = defv)))
  }
  sel <- if (is.null(bound)) is.na(ov$bound) | !nzchar(ov$bound) else
    is.na(ov$bound) | ov$bound == bound
  ov <- ov[sel, , drop = FALSE]
  if (!nrow(ov)) return(list(list(rows = raw, rule = rule, defv = defv)))
  dim <- ov$dim[1]
  ov$.r <- ifelse(is.na(ov$rule), rule, ov$rule)
  ov$.d <- ifelse(is.na(ov$defVal), defv, ov$defVal)
  out <- list()
  for (g in split(ov, paste(ov$.r, ov$.d, sep = "\r"))) {
    rows <- raw[raw[[dim]] %in% g$member, , drop = FALSE]
    if (!nrow(rows)) next
    out[[length(out) + 1L]] <- list(rows = rows, rule = g$.r[1],
                                    defv = as.numeric(g$.d[1]))
  }
  rest <- raw[!(raw[[dim]] %in% ov$member), , drop = FALSE]
  if (nrow(rest)) {
    out[[length(out) + 1L]] <- list(rows = rest, rule = rule, defv = defv)
  }
  if (!length(out)) list(list(rows = raw, rule = rule, defv = defv)) else out
}

# Interpolate one bound (or a numpar) through the groups above and stack the
# results. With no override this is one call, as before.
#' @noRd
.interp_with_overrides <- function(raw, ov, bound, rule, defv, set_cols,
                                   milestones) {
  gs <- .interp_groups(raw, ov, bound, rule, defv, set_cols, milestones)
  if (length(gs) == 1L) {
    return(.interp_one_series(gs[[1]]$rows, set_cols = set_cols,
                              milestones = milestones,
                              int_rule = .interp_rule_token(gs[[1]]$rule),
                              def_val = gs[[1]]$defv))
  }
  parts <- lapply(gs, function(g)
    .interp_one_series(g$rows, set_cols = set_cols, milestones = milestones,
                       int_rule = .interp_rule_token(g$rule),
                       def_val = g$defv))
  dplyr::bind_rows(parts)
}

#' Interpolate all year-indexed numeric/bounds parameters of a scenario
#'
#' @param scen scenario object whose `modInp@parameters` already hold the raw
#'   (sparse) values collected by `ob2mi`.
#' @param params optional character vector: interpolate only these parameters
#'   (`NULL`, the default, interpolates all).
#' @param drop_default logical; when `TRUE` rows whose interpolated value equals
#'   the parameter default are dropped (the solver substitutes the declared
#'   `default`), yielding a smaller data slot. When `FALSE` (the default, and
#'   the legacy behaviour) default-valued rows are kept and written explicitly.
#'   Dropping defaults requires the solver/writer to honour declared parameter
#'   defaults (GLPK / JuMP / Pyomo do; GAMS support is unverified).
#' @returns the scenario with interpolated parameter data.
#' @keywords internal
interpolate_parameters <- function(scen, drop_default = FALSE, params = NULL) {
  milestones <- as.integer(scen@modInp@sets$year)
  if (length(milestones) == 0) {
    stop("Milestone years (scen@modInp@sets$year) are not defined.")
  }
  # Storage parts are structure-follows-data, and the structure is decided after
  # this function has removed every default-valued row -- so the keys of those
  # rows are recorded before the drop. Interpolation has already run, so a year
  # has spread exactly as the parameter's own rule spread it, and a key left NA
  # is still NA, i.e. still a wildcard.
  .part_par <- unique(c(.storage_part_params("inp"), .storage_part_params("out")))
  .pd <- list()
  .pd_add <- function(pn, d) {
    k <- intersect(c("stg", "region", "year"), colnames(d))
    if (!("stg" %in% k) || !nrow(d)) return(invisible(NULL))
    .pd[[pn]] <<- dplyr::distinct(dplyr::bind_rows(
      .pd[[pn]], dplyr::distinct(as.data.frame(d)[, k, drop = FALSE])))
    invisible(NULL)
  }

  .pns <- .param_subset(scen, params)
  .prg <- if (length(.pns) > 1L) .progressor(along = .pns) else NULL
  for (pn in .pns) {
    .prg_tick(.prg, message = pn)
    param <- scen@modInp@parameters[[pn]]
    ptype <- as.character(param@type)
    if (!(ptype %in% c("numpar", "bounds"))) next
    if (!("year" %in% param@dimSets)) next

    raw <- get_data_slot(param)
    if (is.null(raw) || nrow(raw) == 0) next
    .tick0 <- Sys.time()
    raw <- as.data.frame(raw)
    non_year <- setdiff(param@dimSets, "year")
    # A partially-wildcarded key column is broadcast here, so the wildcard rows
    # join the series they qualify instead of becoming a parallel one.
    raw <- .expand_partial_wildcards(scen, raw, param@dimSets, pname = pn)
    # The DECLARED cells of a storage part, recorded before interpolation fills
    # the rest with defaults and the drop removes them again. It has to be the
    # raw row: once interpolation has run, a cell the user wrote at the default
    # and a cell the fill invented are the same number. A key left NA is still
    # a wildcard here, so `region = "R1"` declares R1 and nothing else.
    if (pn %in% .part_par) .pd_add(pn, raw)

    # Per-parameter override of the global `drop_default`. A parameter may set
    # `@misc$dropIfEmpty` (from the `dropIfEmpty` field in parameters.yml) to force
    # its own policy regardless of the global flag: `TRUE` drops default-valued
    # rows (so an all-default parameter collapses to empty and its constraint is
    # dropped), `FALSE` keeps them (so a structurally required parameter such as
    # `pTechCap2act` is always emitted).
    eff_drop <- if (!is.null(param@misc$dropIfEmpty)) {
      isTRUE(param@misc$dropIfEmpty)
    } else {
      isTRUE(drop_default)
    }

    .ov <- param@misc$override
    if (ptype == "numpar") {
      out <- .interp_with_overrides(
        raw, .ov, bound = NULL,
        rule = as.character(param@interpolation)[1],
        defv = param@defVal[1],
        set_cols = non_year, milestones = milestones
      )
      if (isTRUE(eff_drop) && length(param@defVal) >= 1) {
        out <- out |> dplyr::filter(value != param@defVal[1])
      }
      if (nrow(out) == 0) {
        # All rows collapsed to the default (or none survived). Clear the slot
        # to an empty (0-row) table with the correct schema rather than leaving
        # the stale sparse raw data in place, which would otherwise be written
        # with NA index columns and crash the solver (out-of-domain).
        out <- .empty_param_data(param)
      } else {
        out <- out |> dplyr::select(dplyr::all_of(c(param@dimSets, "value")))
      }
    } else {
      # bounds: long format with `type` in {lo, up, fx}.
      rule <- param@interpolation
      defv <- param@defVal

      # Fold fixed bounds (type == "fx") into equal lower and upper bounds so
      # the fixed value is interpolated and survives as lo == up. Done before
      # the conflict check and the lo/up interpolation loop.
      if ("fx" %in% as.character(raw$type)) {
        fx_rows <- raw |> dplyr::filter(as.character(type) == "fx")
        raw <- raw |> dplyr::filter(as.character(type) != "fx")
        raw <- dplyr::bind_rows(
          raw,
          fx_rows |> dplyr::mutate(type = "lo"),
          fx_rows |> dplyr::mutate(type = "up")
        )
      }

      # Hard stop if the GIVEN data points already conflict (lo > up at the
      # same key and year). Such conflicts are input errors, not artefacts of
      # interpolation, so they must be fixed in the model data.
      given <- raw |>
        dplyr::select(dplyr::all_of(c(non_year, "year", "type", "value"))) |>
        dplyr::mutate(type = as.character(type)) |>
        tidyr::pivot_wider(names_from = "type", values_from = "value")
      if (all(c("lo", "up") %in% names(given))) {
        # `pivot_wider()` returns a LIST column when one key carries several
        # values of the same bound type. Comparing those aborts with
        # "comparison of these types is not implemented", naming neither the
        # parameter nor the rows; say what is actually wrong instead.
        if (is.list(given$lo) || is.list(given$up)) {
          dup_key <- given[lengths(given$lo) > 1 | lengths(given$up) > 1, ,
                           drop = FALSE]
          stop(
            "Duplicated bounds in the input data for parameter '", pn,
            "': the same key carries more than one lower/upper value.
   ",
            paste(utils::capture.output(print(utils::head(
              as.data.frame(dup_key), 5))), collapse = "
   "),
            "
Declare one bound per key.
", call. = FALSE
          )
        }
        bad <- given |> dplyr::filter(!is.na(lo), !is.na(up), lo > up)
        if (nrow(bad) > 0) {
          stop(
            "Conflicting bounds in the input data for parameter '", pn,
            "' (lower > upper at given data points):\n   ",
            paste(utils::capture.output(print(as.data.frame(bad))),
                  collapse = "\n   "),
            "\nPlease fix the conflicting lower/upper bounds in the model data.\n"
          )
        }
      }

      # Interpolate each bound separately.
      parts <- list()
      for (tp in c("lo", "up")) {
        idx <- if (tp == "lo") 1L else min(2L, length(rule))
        didx <- if (tp == "lo") 1L else min(2L, length(defv))
        sub <- raw |> dplyr::filter(as.character(type) == tp)
        if (nrow(sub) == 0) next
        o <- .interp_with_overrides(
          sub, .ov, bound = tp,
          rule = as.character(rule[idx]), defv = defv[didx],
          set_cols = non_year, milestones = milestones
        )
        # Drop default-valued rows only when explicitly requested; by default
        # (legacy) bounds equal to their default are kept and written.
        if (isTRUE(eff_drop)) o <- o |> dplyr::filter(value != defv[didx])
        if (nrow(o) > 0) parts[[tp]] <- o |> dplyr::mutate(type = tp)
      }
      out <- dplyr::bind_rows(parts)
      if (nrow(out) == 0) {
        out <- .empty_param_data(param)
      } else {

      # Separate interpolation of lo/up can produce lo > up at interpolated
      # years even when the given anchors are consistent. Input-level conflicts
      # already errored above, so any remaining conflict is an interpolation
      # artefact: warn and clamp (lo <- min, up <- max).
      if (length(parts) == 2L) {
        wide <- out |>
          tidyr::pivot_wider(names_from = "type", values_from = "value")
        confl <- wide |> dplyr::filter(!is.na(lo), !is.na(up), lo > up)
        if (nrow(confl) > 0) {
          warning(
            "Interpolation produced lower > upper bounds for parameter '", pn,
            "' at ", nrow(confl), " point(s); clamping to lo = min, up = max.\n   ",
            paste(utils::capture.output(print(as.data.frame(utils::head(confl, 10)))),
                  collapse = "\n   ")
          )
          wide <- wide |>
            dplyr::mutate(
              .lo = dplyr::if_else(!is.na(lo) & !is.na(up), pmin(lo, up), lo),
              .up = dplyr::if_else(!is.na(lo) & !is.na(up), pmax(lo, up), up),
              lo = .lo, up = .up
            ) |>
            dplyr::select(-.lo, -.up)
        }
        out <- wide |>
          tidyr::pivot_longer(
            cols = dplyr::any_of(c("lo", "up")),
            names_to = "type", values_to = "value", values_drop_na = TRUE
          )
      }
      out <- out |> dplyr::select(dplyr::all_of(c(param@dimSets, "type", "value")))
      }
    }

    new_data <- as.data.frame(out)
    if ("type" %in% colnames(new_data)) {
      new_data$type <- factor(as.character(new_data$type), levels = c("lo", "up"))
    }
    new_data <- new_data |>
      force_cols_classes() |>
      as.data.frame() |>
      (\(d) d[, colnames(param@data), drop = FALSE])()

    # The raw (sparse) values were written to disk by `ob2mi`. Interpolation
    # supersedes them, so the on-disk `data` slot is replaced with the
    # interpolated result (the in-memory `@data` is kept as the empty schema).
    scen <- .interp_write_param(scen, pn, new_data)
    .interp_param_tick(pn, as.numeric(Sys.time() - .tick0, units = "secs"))
  }

  # Merge rather than replace: `params = ` re-interpolates a subset, and the
  # parts not touched keep the domain recorded for them earlier.
  if (length(.pd)) {
    prev <- scen@misc$.part_domain
    if (!is.list(prev)) prev <- list()
    prev[names(.pd)] <- .pd
    scen@misc$.part_domain <- prev
  }
  scen
}

"ANY"
"ANYREGION"
"ANYYEAR"
"ANYTIMESLICE"
"ANYVINTAGE"


#' Operational timeframe of a commodities
#'
#' @param scen scenario object
#' @param comm character vector of commodity names, if not provided,
#' all commodities retrieved from the scenario object using the
#' `collect_set_names` function.
#'
#' @returns a named list mapping each commodity to its timeframe.
#' @keywords internal
map_comm_timeframe <- function(scen, comm = NULL) {
  apply_to_scenario_data(
    scen = scen,
    classes = "commodity",
    func = function(x) {
      ll <- list()
      # An empty `@timeframe` is the documented default of `newCommodity()`
      # and means "the calendar's finest level" -- resolve it here to the
      # concrete `calendar@default_timeframe` (always set at interpolation
      # time), so consumers never see an empty value. `[[<-` keeps the entry
      # when the value is still empty (no calendar either), which `[<-`
      # rejected with "replacement has length zero" -- the crash that made
      # `newCommodity()` without `timeframe =` abort interpolation.
      v <- as.character(x@timeframe)
      if (length(v) == 0 || is.na(v[1]) || !nzchar(v[1])) {
        v <- as.character(scen@settings@calendar@default_timeframe)
      }
      ll[[x@name]] <- if (length(v) > 0) v[1] else NA_character_
      return(ll)
    }
  )
}

#' Balancing geo-level of commodities
#'
#' The spatial twin of [map_comm_timeframe()]. A commodity with no `@geoframe`
#' is balanced at the finest level, which is the flat, single-level behaviour.
#'
#' @param scen scenario object
#' @param comm character vector of commodity names, if not provided,
#' all commodities retrieved from the scenario object using the
#' `collect_set_names` function.
#'
#' @returns a named list mapping each commodity to its geo-level.
#' @keywords internal
map_comm_geoframe <- function(scen, comm = NULL) {
  apply_to_scenario_data(
    scen = scen,
    classes = "commodity",
    func = function(x) {
      ll <- list()
      # `@geoframe` post-dates the class, so a commodity restored from an older
      # model may not carry the slot at all. NA means "the finest level", i.e.
      # the flat behaviour; `[[<-` keeps the entry when the value is empty,
      # which `[<-` would reject.
      v <- if (.hasSlot(x, "geoframe")) as.character(x@geoframe) else character()
      ll[[x@name]] <- if (length(v) > 0) v[1] else NA_character_
      return(ll)
    }
  )
}

#' Get operational timeframe of processes
#'
#' @param object scenario object
#' @param process character vector of process names, if not provided,
#' all processes retrieved from the scenario object
#' @param comm_timeframe character vector of commodity timeframes, if not provided,
#' will be retrieved from the scenario object
#'
#' @returns a named list mapping each process to its operational timeframe.
#' @export
#' @examples
#' \donttest{
#' topia_elc <- topia$modules$electricity
#' mod  <- newModel("TOPIA", data = topia_elc$repo,
#'                  calendar = topia$modules$calendars$d365_h24_1dps,
#'                  region = topia_elc$regions,
#'                  horizon = topia$modules$horizons$BY2025_50_by10,
#'                  discount = 0.05)
#' mod <- setGeoscale(mod, topia_elc$geoscale)
#' scen <- interpolate_model(mod, name = "EX")
#'
#' # the timeframe a process is resolved at: the finest of its commodities
#' get_process_timeframe(scen, process = c("ECOA", "SUP_COA"))
#' }
get_process_timeframe <- function(object, process = NULL,
                                  comm_timeframe = NULL) {
  # collect assigned timeframes for all processes in the scenario
  ll <- apply_to_scenario_data(
    scen = object,
    classes = c(
      "process", "technology", "storage"
      # "trade",
      # "export", "import", "demand", "supply"
    ),
    func = function(x) {
      ll <- list()
      ll[[x@name]] <- character()
      if (.hasSlot(x, "timeframe")) {
        ll[[x@name]] <- x@timeframe
      }
      ll
    }
  )
  # ll
  # collect all commodities for each process w/o timeframe
  # `sapply` on an empty list returns `list()`, and `ll[list()]` is an error, so
  # short-circuit: a model with no technology/storage/process has nothing here.
  ii <- if (length(ll) == 0L) {
    logical(0)
  } else {
    sapply(ll, function(x) {
      is_empty(x) || is.na(x) || x == ""
    })
  }
  mm <- ll[ii]
  ll <- ll[!ii]
  rm(ii)

  # replace empty/na values with commodity timeframes
  if (is.null(comm_timeframe)) {
    comm_timeframe <- map_comm_timeframe(object)
  }

  # create a table of processes, commodities, timeframes
  process_comm <- get_process_comm(object) |>
    named_list_to_df(col_names = c("process", "comm"))

  process_comm_timeframe <- process_comm |>
    left_join(
      named_list_to_df(ll, col_names = c("process", "process_timeframe")),
      by = "process"
    ) |>
    left_join(
      named_list_to_df(comm_timeframe, col_names = c("comm", "comm_timeframe")),
      by = "comm"
    )

  # assign timeframe to processes based on commodity timeframes
  process_comm_timeframe <- process_comm_timeframe |>
    mutate(
      timeframe = if_else(
        is.na(process_timeframe), comm_timeframe, process_timeframe
      )
    )

  # for processess with several commodities (and not assigned timeframe)
  # select the FINEST (highest-resolution) timeframe -- the process operates at
  # the resolution of its finest commodity (e.g. a generator producing hourly
  # ELC, or an electrolyzer consuming hourly ELC, must run hourly even if other
  # commodities are annual; finer flows up-aggregate to the coarser balances).
  # This restores the legacy rule; the new multi-level up-aggregation
  # (mTimesliceFamily/pTimesliceAgg, eqOutTot/eqInpTot) only flows fine->coarse, so a
  # process pinned to a coarser timeframe than its commodities cannot meet the
  # finer balance and demand leaks to imports.
  process_comm_timeframe <- process_comm_timeframe |>
    left_join(
      named_list_to_df(object@settings@calendar@timeframe_rank,
        col_names = c("timeframe", "timeframe_rank")
      ),
      by = "timeframe"
    ) |>
    group_by(process) |>
    arrange(timeframe_rank)

  # check if directly assigned timeframes are consistent with commodity timeframes
  check_timeframe <- process_comm_timeframe |>
    rename(timeframe_rank_process = timeframe_rank) |>
    left_join(
      named_list_to_df(object@settings@calendar@timeframe_rank,
        col_names = c("comm_timeframe", "timeframe_rank_comm")
      ),
      by = c("comm_timeframe")
    ) |>
    filter(!is.na(process_timeframe)) |>
    # select(process, process_timeframe, timeframe, timeframe_rank) |>
    unique()

  # Only run the per-process consistency check when at least one process carries
  # a directly-assigned timeframe. Otherwise `check_timeframe` is empty and the
  # grouped `max()` calls below would warn on a zero-length vector ("no
  # non-missing arguments to max; returning -Inf").
  if (nrow(check_timeframe) > 0) {
    check_timeframe <- check_timeframe |>
      group_by(process) |>
      mutate(
        timeframe_max_pro = max(timeframe_rank_process),
        timeframe_max_comm = max(timeframe_rank_comm)
      ) |>
      filter(timeframe_max_pro != timeframe_max_comm) |>
      filter(timeframe_rank_process < timeframe_rank_comm) |>
      ungroup()
  }
  check_timeframe <- as.data.table(check_timeframe)

  # A commodity FINER than the process is permitted when it is only an INPUT
  # (the no-disaggregation rule, R/process-levels.R): the input is drawn from
  # the finer slices beneath the process and summed with `pTimesliceAgg`. An
  # output or stored commodity keeps the refusal -- it would have to be
  # disaggregated. Gated per class and per axis, so a class whose equations do
  # not carry the branch yet still errors.
  if (nrow(check_timeframe) > 0 && .coarse_axis_ready("timeslice")) {
    .cls <- get_process_class(object)
    .ins <- tryCatch(get_process_inputs(object), error = function(e) list())
    .out <- tryCatch(get_process_outputs(object), error = function(e) list())
    .stg <- tryCatch(get_process_stored(object), error = function(e) list())
    # the per-feature blockers apply on BOTH axes: a feature whose coarse form
    # is not written in every template must be refused here too, or a coarse
    # process carrying it is accepted and silently mis-modelled on the backends
    # that lack the branch
    .objs <- tryCatch(.level_check_objects(object), error = function(e) list())
    ok <- vapply(seq_len(nrow(check_timeframe)), function(i) {
      pr <- as.character(check_timeframe$process[i])
      cm <- as.character(check_timeframe$comm[i])
      if (!unname(.cls[[pr]]) %in% .coarse_classes_supported) return(FALSE)
      if (length(.coarse_blockers(.objs[[pr]])) > 0) return(FALSE)
      cm %in% as.character(.ins[[pr]]) &&
        !(cm %in% c(as.character(.out[[pr]]), as.character(.stg[[pr]])))
    }, logical(1))
    check_timeframe <- check_timeframe[!ok, , drop = FALSE]
  }

  if (nrow(check_timeframe) > 0) {
    # A technology (the only class with a `@timeframe` slot) may run at a
    # different resolution from its commodities, but never a COARSER one: the
    # aggregation only flows fine -> coarse, so a coarser process cannot meet
    # the finer balance and its demand leaks to imports. This used to warn and
    # silently substitute the finest timeframe, which hid the mistake; it is an
    # error now, matching `.assert_process_geoframe()` on the spatial side.
    stop(
      "Process(es) declared at a timeframe COARSER than a commodity they use:\n   ",
      paste(utils::capture.output(print(
        unique(as.data.frame(check_timeframe)[, c("process", "process_timeframe",
                                                  "comm", "comm_timeframe")]),
        row.names = FALSE)), collapse = "\n   "),
      "\nAggregation only flows fine -> coarse, so these flows could not reach ",
      "their commodity's balance.\nRemove the `@timeframe` (it defaults to the ",
      "finest of the process's commodities), or declare it no coarser than ",
      "every commodity the process touches.",
      call. = FALSE
    )
  }

  process_comm_timeframe <- process_comm_timeframe |>
    group_by(process) |>
    arrange(dplyr::desc(timeframe_rank)) |> # finest (highest-rank) timeframe
    dplyr::slice(1) |>
    ungroup() |>
    select(process, timeframe) |>
    unique() |>
    arrange(process) |>
    as.data.table()

  # coerce to list
  ll <- split(process_comm_timeframe$timeframe, process_comm_timeframe$process)

  if (!is.null(process)) ll <- ll[names(ll) %in% process]

  return(ll)
}

#' Get class of processes
#'
#' @param object scenario object
#' @param process character vector of process names, if not provided,
#' all processes retrieved from the scenario object
#' @param classes character vector of class names to search for
#'
#' @returns a named list mapping each process to its class.
#' @export
#' @examples
#' \donttest{
#' topia_elc <- topia$modules$electricity
#' mod  <- newModel("TOPIA", data = topia_elc$repo,
#'                  calendar = topia$modules$calendars$d365_h24_1dps,
#'                  region = topia_elc$regions,
#'                  horizon = topia$modules$horizons$BY2025_50_by10,
#'                  discount = 0.05)
#' mod <- setGeoscale(mod, topia_elc$geoscale)
#' scen <- interpolate_model(mod, name = "EX")
#'
#' # the class of the processes asked for, or of every one of them
#' get_process_class(scen, process = c("ECOA", "STG_ELC"))
#' get_process_class(scen, classes = "storage")
#' }
get_process_class <- function(object, process = NULL, classes = NULL) {
  # collect classes for processes in the scenario
  if (is.null(classes)) {
    classes <- c("process", "technology", "storage", "supply", "import",
                 "trade", "export", "demand")
  }

  # The walk over every model object is invariant within an interpolation run
  # (objects are fixed once variants are expanded) yet many map builders repeat
  # it; memoize per classes signature, fingerprinted on the object roster.
  ll <- .interp_memo(
    key = paste0("process_class|", paste(classes, collapse = ",")),
    fingerprint = .interp_model_fp(object),
    compute = function() {
      apply_to_scenario_data(
        object,
        classes = classes,
        func = function(x) {
          ll <- list()
          ll[[x@name]] <- class(x) |> as.character()
          return(ll)
        }
      )
    }
  )

  if (!is.null(process)) {
    ll <- ll[names(ll) %in% process]
  }

  return(ll)
}

#' Get inputs of processes
#'
#' @param object scenario object
#' @param process character vector of process names, if not provided,
#' all processes retrieved from the scenario object
#' @param classes character vector of class names to search for
#'
#' @returns a named list mapping each process to its input commodities.
#' @export
#' @examples
#' \donttest{
#' topia_elc <- topia$modules$electricity
#' mod  <- newModel("TOPIA", data = topia_elc$repo,
#'                  calendar = topia$modules$calendars$d365_h24_1dps,
#'                  region = topia_elc$regions,
#'                  horizon = topia$modules$horizons$BY2025_50_by10,
#'                  discount = 0.05)
#' mod <- setGeoscale(mod, topia_elc$geoscale)
#' scen <- interpolate_model(mod, name = "EX")
#'
#' get_process_inputs(scen, process = c("ECOA", "EGAS"))
#' }
get_process_inputs <- function(object, process = NULL, classes = NULL) {
  if (is.null(classes)) {
    classes <- c(
      "process", "technology", "storage",
      # "supply", "import" # no inputs
      "trade", "export", "demand"
    )
  }

  # Names of processes that turn out to have no input commodity, so they can be
  # reported in a single message instead of one warning each (see below).
  .no_input_processes <- character()

  # collect all inputs for each process

  ll <- apply_to_scenario_data(
    scen = object,
    classes = classes,
    func = function(x) {
      ll <- list()
      ll[[x@name]] <- character()
      # Dispatch on CONTENT, not on slot existence. `storage` now HAS an
      # `@input` slot, and its empty prototype carries a `comm` column with zero
      # rows -- so testing `.hasSlot()`, or even the column, takes this branch
      # and reports ZERO commodities, silently emptying the `*_comm` sets, the
      # membership maps, the process-timeframe resolution and check_levels().
      # Rows are what decides. Same shape as `.resolve_comm_units()`
      # (units.R:137), which guards on the columns it is about to read.
      if (.hasSlot(x, "input") && "comm" %in% names(x@input) &&
          NROW(x@input) > 0L) {
        ll[[x@name]] <- x@input$comm |>
          as.character() |>
          unique()
      } else if (.hasSlot(x, "commodity")) {
        ll[[x@name]] <- x@commodity |>
          as.character() |>
          unique()
      } else {
        # No input commodity. This is legitimate, not a mistake: a weather-driven
        # generator (wind, solar) converts an availability profile into output
        # and consumes nothing. Collect the names and report ONCE below rather
        # than warning per
        # process -- six identical warnings per interpolation drown out a real
        # one.
        .no_input_processes <<- c(.no_input_processes, x@name)
        ll[[x@name]] <- character()
      }
      ll
    }
  )

  # Verbose-only. A process with no input is a valid modelling choice, not a
  # suspected mistake, and `get_process_inputs()` is called many times during one
  # interpolation -- so reporting unconditionally produced the same list nine
  # times over. There is no way to tell a deliberate weather-driven generator
  # from a forgotten `@input`, so this informs rather than warns.
  # ... and the comment above understates it: the guard below only stopped the
  # list being rebuilt, not re-reported. One `.say()` per distinct list per
  # interpolation, keyed in the stage clock, which `.interp_stages_reset()`
  # empties at the start of every run.
  if (isTRUE(isVerbose(2L)) && length(.no_input_processes)) {
    .said <- paste(sort(unique(.no_input_processes)), collapse = ", ")
    if (!identical(.step_clock$said_no_input, .said)) {
      .step_clock$said_no_input <- .said
      .say_act("No input commodity (output is bounded, not fuelled)", .said,
               level = 2L)
    }
  }
  if (!is.null(process)) ll <- ll[names(ll) %in% process]
  ll
}

#' Get output commodities for each process
#'
#' @param object scenario object
#' @param process character vector of process names, if not provided,
#' all processes retrieved from the scenario object
#' @param classes character vector of class names to search for
#'
#' @returns a named list mapping each process to its output commodities.
#' @export
#' @examples
#' \donttest{
#' topia_elc <- topia$modules$electricity
#' mod  <- newModel("TOPIA", data = topia_elc$repo,
#'                  calendar = topia$modules$calendars$d365_h24_1dps,
#'                  region = topia_elc$regions,
#'                  horizon = topia$modules$horizons$BY2025_50_by10,
#'                  discount = 0.05)
#' mod <- setGeoscale(mod, topia_elc$geoscale)
#' scen <- interpolate_model(mod, name = "EX")
#'
#' get_process_outputs(scen, process = c("ECOA", "SUP_COA"))
#' }
get_process_outputs <- function(object, process = NULL, classes = NULL) {
  if (is.null(classes)) {
    classes <- c(
      "process", "technology", "storage",
      # "demand", "supply", # no outputs
      "supply", "import",
      "trade", "export"
    )
  }
  # collect all outputs for each process

  ll <- apply_to_scenario_data(
    scen = object,
    classes = classes,
    func = function(x) {
      ll <- list()
      ll[[x@name]] <- character()
      # Content, not slot existence -- see get_process_inputs().
      if (.hasSlot(x, "output") && "comm" %in% names(x@output) &&
          NROW(x@output) > 0L) {
        ll[[x@name]] <- x@output$comm |>
          as.character() |>
          unique()
      } else if (.hasSlot(x, "commodity")) {
        ll[[x@name]] <- x@commodity |>
          as.character() |>
          unique()
      } else {
        # a capacity variant has none: its base carries the commodities
        if (!isTRUE(x@misc$capacity_only)) {
          warning("No outputs found for process ", x@name)
        }
        ll[[x@name]] <- character()
      }
      ll
    }
  )
  if (!is.null(process)) ll <- ll[names(ll) %in% process]
  ll
}

#' Build the auxiliary-commodity membership maps (input / output direction)
#'
#' For each object of `classes`, splits its declared auxiliary commodities
#' (`aeff$acomm`) into the input-direction map (`inp_name`) and the
#' output-direction map (`out_name`) according to whether any `*2ainp` /
#' `*2aout` conversion factor is supplied for that commodity. Mirrors the
#' direction split in the legacy technology / storage `.obj2modInp` methods
#' (obj2modInp.R L840-856 / L2084-2096).
#'
#' @param scen scenario object.
#' @param classes object class(es) carrying an `aeff` slot.
#' @param key key column name (e.g. "tech", "stg").
#' @param fmp function mapping a parameter name to its on-disk path.
#' @param inp_name input-direction membership map name.
#' @param out_name output-direction membership map name.
#' @returns updated scenario object.
#' @keywords internal
.build_aux_membership <- function(scen, classes, key, fmp,
                                  inp_name, out_name) {
  inp_rows <- list()
  out_rows <- list()
  for (i in seq_along(scen@model@data)) {
    for (j in seq_along(scen@model@data[[i]]@data)) {
      x <- scen@model@data[[i]]@data[[j]]
      if (!inherits(x, classes)) next
      if (!.hasSlot(x, "aeff")) next
      ae <- x@aeff
      if (is.null(ae) || nrow(ae) == 0) next
      ae <- ae[!is.na(ae$acomm), , drop = FALSE]
      if (nrow(ae) == 0) next
      inp_cols <- grep("2ainp$", colnames(ae), value = TRUE)
      out_cols <- grep("2aout$", colnames(ae), value = TRUE)
      if (length(inp_cols) > 0) {
        hi <- apply(!is.na(ae[, inp_cols, drop = FALSE]), 1, any)
        cmm <- unique(as.character(ae$acomm[hi]))
        if (length(cmm) > 0) {
          inp_rows[[length(inp_rows) + 1L]] <-
            data.frame(k = x@name, comm = cmm, stringsAsFactors = FALSE)
        }
      }
      if (length(out_cols) > 0) {
        ho <- apply(!is.na(ae[, out_cols, drop = FALSE]), 1, any)
        cmm <- unique(as.character(ae$acomm[ho]))
        if (length(cmm) > 0) {
          out_rows[[length(out_rows) + 1L]] <-
            data.frame(k = x@name, comm = cmm, stringsAsFactors = FALSE)
        }
      }
    }
  }
  set_one <- function(scen, nm, rows) {
    df <- if (length(rows) > 0) {
      do.call(rbind, rows)
    } else {
      data.frame(k = character(), comm = character(), stringsAsFactors = FALSE)
    }
    names(df)[names(df) == "k"] <- key
    scen@modInp@parameters[[nm]] <-
      d2p(scen@modInp@parameters[[nm]], df, fmp(nm))
    scen
  }
  scen <- set_one(scen, inp_name, inp_rows)
  scen <- set_one(scen, out_name, out_rows)
  scen
}

#' Get auxiliary commodities for each process
#'
#' @param object scenario object
#' @param process character vector of process names, if not provided,
#' all processes retrieved from the scenario object
#' @param classes character vector of class names to search for
#'
#' @returns a named list mapping each process to its auxiliary commodities.
#' @export
#' @examples
#' \donttest{
#' topia_elc <- topia$modules$electricity
#' mod  <- newModel("TOPIA", data = topia_elc$repo,
#'                  calendar = topia$modules$calendars$d365_h24_1dps,
#'                  region = topia_elc$regions,
#'                  horizon = topia$modules$horizons$BY2025_50_by10,
#'                  discount = 0.05)
#' mod <- setGeoscale(mod, topia_elc$geoscale)
#' scen <- interpolate_model(mod, name = "EX")
#'
#' # a process with no auxiliary flow reports an empty vector, not a missing entry
#' get_process_aux(scen, process = "ECOA")
#' }
get_process_aux <- function(object, process = NULL, classes = NULL) {
  if (is.null(classes)) {
    classes <- c("process", "technology", "storage", "trade")
    # "demand", "supply", "import", "export") # no aux
  }
  # collect all outputs for each process

  ll <- apply_to_scenario_data(
    scen = object,
    classes = classes,
    func = function(x) {
      ll <- list()
      ll[[x@name]] <- character()
      if (.hasSlot(x, "aux")) {
        ll[[x@name]] <- x@aux$acomm |>
          as.character() |>
          unique()
      } else {
        warning("No aux slot found for process ", x@name)
        ll[[x@name]] <- character()
      }
      ll
    }
  )
  if (!is.null(process)) ll <- ll[names(ll) %in% process]
  ll
}


#' Stored commodities of each process
#'
#' The commodity a process HOLDS, as distinct from what it consumes or produces.
#' Only `storage` has one. It is `@storage$comm` where given, otherwise
#' `@commodity` -- so a storage that names no roles keeps today's behaviour.
#'
#' Needed because a storage may hold something that is neither its input nor its
#' output (hydrogen: ELC in, H2 stored, ELC out). Without this the stored
#' commodity never reaches `get_process_comm()`, and the storage's timeframe
#' would be derived from its ELC flows alone -- putting the level at the wrong
#' resolution.
#'
#' @param object scenario object
#' @param process optional character vector to restrict to
#' @param classes classes to search; defaults to `"storage"`
#' @returns a named list mapping each process to its stored commodity
#' @export
#' @examples
#' \donttest{
#' topia_elc <- topia$modules$electricity
#' mod  <- newModel("TOPIA", data = topia_elc$repo,
#'                  calendar = topia$modules$calendars$d365_h24_1dps,
#'                  region = topia_elc$regions,
#'                  horizon = topia$modules$horizons$BY2025_50_by10,
#'                  discount = 0.05)
#' mod <- setGeoscale(mod, topia_elc$geoscale)
#' scen <- interpolate_model(mod, name = "EX")
#'
#' # only `storage` holds a commodity
#' get_process_stored(scen)
#' }
get_process_stored <- function(object, process = NULL, classes = NULL) {
  if (is.null(classes)) classes <- "storage"
  ll <- apply_to_scenario_data(
    scen = object, classes = classes,
    func = function(x) {
      out <- list()
      out[[x@name]] <- character()
      if (.hasSlot(x, "storage") && "comm" %in% names(x@storage) &&
          NROW(x@storage) > 0) {
        out[[x@name]] <- unique(as.character(x@storage$comm))
      } else if (.hasSlot(x, "commodity")) {
        out[[x@name]] <- unique(as.character(x@commodity))
      }
      out
    })
  ll <- lapply(ll, function(v) v[!is.na(v) & nzchar(v)])
  if (!is.null(process)) ll <- ll[names(ll) %in% process]
  ll
}

#' Commodities associated with a processes
#'
#' @param object scenario object
#' @param process character vector of process names, if not provided,
#' @param classes character vector of class names to search for
#' @param return_list logical, if TRUE, return a list of results, otherwise
#' data.frame with columns `process` and `comm`
#'
#' @returns a named list, or a data.frame with columns `process` and `comm`.
#' @export
#' @examples
#' \donttest{
#' topia_elc <- topia$modules$electricity
#' mod  <- newModel("TOPIA", data = topia_elc$repo,
#'                  calendar = topia$modules$calendars$d365_h24_1dps,
#'                  region = topia_elc$regions,
#'                  horizon = topia$modules$horizons$BY2025_50_by10,
#'                  discount = 0.05)
#' mod <- setGeoscale(mod, topia_elc$geoscale)
#' scen <- interpolate_model(mod, name = "EX")
#'
#' # every commodity a process touches, whichever side it enters on
#' get_process_comm(scen, process = c("ECOA", "STG_ELC"))
#'
#' # as a two-column table instead of a list
#' head(get_process_comm(scen, classes = "technology", return_list = FALSE), 4)
#' }
get_process_comm <- function(object, process = NULL, classes = NULL,
                             return_list = TRUE) {

  # collect all commodities for each process
  ll_inp <- get_process_inputs(object, process = process, classes = classes)
  ll_out <- get_process_outputs(object, process = process, classes = classes)
  ll_aux <- get_process_aux(object, process = process, classes = classes)
  # ... and what a storage HOLDS, which may be neither (H2: ELC in, H2 stored,
  # ELC out). Without it the stored commodity never reaches the process
  # timeframe resolution and the level lands at the wrong one.
  stg_cls <- if (is.null(classes)) "storage" else intersect(classes, "storage")
  ll_stg <- if (length(stg_cls)) {
    get_process_stored(object, process = process, classes = stg_cls)
  } else {
    list()   # caller asked for other classes only -- do not inject storages
  }

  # combine all lists
  dd <- rbindlist(list(
    named_list_to_df(ll_inp, col_names = c("name", "value")),
    named_list_to_df(ll_out, col_names = c("name", "value")),
    named_list_to_df(ll_aux, col_names = c("name", "value")),
    named_list_to_df(ll_stg, col_names = c("name", "value"))
  )) |>
    unique() |>
    arrange(name) |>
    as.data.table()

  ll <- split(dd$value, dd$name)

  if (!return_list) {
    ll <- named_list_to_df(ll, col_names = c("process", "comm")) |>
      unique() |>
      arrange(process, comm)
  }

  return(ll)
}

#' Convert a named list of vectors to a data frame
#'
#' @param named_list named list of vectors, where each vector represents
#' a set of values for a given name
#' @param col_names character vector of column names for the resulting
#' data frame. Default is c("name", "value"), where "name" is the name of the
#' list element and "value" is the value of the list element.
#'
#' @returns data frame with two columns ("name" and "value" by default) where
#' each row represents a name-value pair from the input list. The function
#' ensures that the resulting data frame is unique and sorted by name.
#' @aliases nl2df
#' @keywords internal
named_list_to_df <- function(named_list, col_names = c("name", "value")) {
  nms <- names(named_list)
  # Empty input: return an empty table that still carries `col_names`, so that
  # downstream joins (`by = col_names[1]`) find the expected columns instead of
  # failing with "Join columns in `y` must be present".
  if (length(nms) == 0) {
    out <- data.table()
    for (cn in col_names) out[[cn]] <- character(0)
    return(out)
  }
  # Vectorised path: plain atomic elements of one type under non-missing,
  # non-empty names, at least one of them non-empty. One row per value (an
  # empty element adds none), a repeated name reads its first element (as
  # `[[` does), unique rows in first-occurrence order.
  plain <- vapply(named_list, function(v) {
    is.atomic(v) && !is.object(v)
  }, logical(1), USE.NAMES = FALSE)
  if (all(plain) && any(lengths(named_list) > 0L) &&
      !anyNA(nms) && all(nzchar(nms)) &&
      length(unique(vapply(named_list, typeof, character(1),
                           USE.NAMES = FALSE))) == 1L) {
    first <- named_list[match(nms, nms)]
    out <- data.table(rep.int(nms, lengths(first)),
                      unlist(first, use.names = FALSE))
    data.table::setnames(out, col_names)
    return(unique(out))
  }
  .named_list_to_df_loop(named_list, col_names)
}

# Element-by-element conversion: mixed types (coerced by rbindlist), factors,
# NULL and empty elements, missing or empty names.
.named_list_to_df_loop <- function(named_list, col_names) {
  lapply(names(named_list), function(x) {
    if (length(named_list[x]) == 1) {
      data.table(name = x, value = named_list[[x]]) |> setNames(col_names)
    } else if (length(named_list[x]) > 1) {
      stop(
        "List element '", x, "' has more than one element.",
        " Cannot convert to data frame."
      )
    } else {
      NULL
    }
  }) |>
    rbindlist(use.names = TRUE, fill = TRUE) |>
    unique() |>
    as.data.table()
}
# alias
nl2df <- named_list_to_df


#' Get regions for each process
#'
#' @param object scenario object
#' @param process character vector of process names, if not provided,
#' all processes in the scenario are returned.
#' @param classes character vector of class names to search for
#' @param return_list logical, if TRUE, return a list of results, otherwise
#' data.frame with columns `process` and `region`
#'
#' @returns a list of named vectors, where each vector contains the regions
#' associated with a process. The names of the list elements are the process
#' names, and the values are the regions associated with each process.
#' If `return_list` is FALSE, the function returns a data frame with two
#' columns: "process" and "region", where each row represents a process-region
#' pair. The data frame is unique and sorted by process and region.
#'
#' @export
#' @examples
#' \donttest{
#' topia_elc <- topia$modules$electricity
#' mod  <- newModel("TOPIA", data = topia_elc$repo,
#'                  calendar = topia$modules$calendars$d365_h24_1dps,
#'                  region = topia_elc$regions,
#'                  horizon = topia$modules$horizons$BY2025_50_by10,
#'                  discount = 0.05)
#' mod <- setGeoscale(mod, topia_elc$geoscale)
#' scen <- interpolate_model(mod, name = "EX")
#'
#' get_process_region(scen, process = "ECOA")
#'
#' # as a (process, region) table
#' head(get_process_region(scen, return_list = FALSE), 4)
#' }
get_process_region <- function(object, process = NULL, classes = NULL,
                               return_list = TRUE) {
  # collect all regions for each process
  if (is.null(classes)) {
    classes <- c(
      "process", "technology", "storage",
      "trade", "import", "export",
      "demand", "supply"
    )
  }

  # Default scope stays the DECLARED (finest) regions: an object with no
  # `@region` exists in every real place, never at a geoscale nation or zone.
  scen_regions <- object@settings@region
  # ... but an EXPLICIT `@region` may name a coarser level, which is how a
  # national demand for a nationally-balanced commodity is declared. Validation
  # therefore runs against the whole hierarchy.
  .h <- .geo_hierarchy(getGeoscale(object@settings), as.character(scen_regions))
  known_regions <- if (is.null(.h)) scen_regions else .h$region

  # Region scope of each object (uniform rule for all classes):
  #   * `@region` is AUTHORITATIVE. Populated with region names -> the object
  #     exists only there; empty or NA -> it exists in ALL regions.
  #   * `region` columns in OTHER (parameter) slots only localize a value
  #     (NA = all regions / overrides default; a name = that region only, then
  #     interpolated). They NEVER restrict the object's scope. A parameter-slot
  #     region that is not within a populated `@region` is an error.
  #   * Trade has no `@region`; its scope is the structural route endpoints
  #     (`src`/`dst`).
  #   * `@geoframe`, when declared, names the geoscale level the object's
  #     regions are expressed at. It narrows only the "exists in ALL regions"
  #     case, to all regions OF THAT LEVEL; it never overrides a populated
  #     `@region` (the membership of the two is checked up front by
  #     `.check_declared_geoframes()`).
  info <- apply_to_scenario_data(
    scen = object,
    classes = classes,
    func = function(x) {
      reg <- if (.hasSlot(x, "region")) unique(as.character(x@region)) else character()
      reg <- reg[!is.na(reg)]            # NA in @region == all regions (no restriction)
      struct <- character()              # route endpoints (trade): structural scope
      param  <- character()              # region values in parameter slots
      for (s in .instance_slots(x)) {
        v <- slot(x, s)
        if (!inherits(v, "data.frame")) next
        for (col in c("src", "dst")) {
          if (col %in% colnames(v)) struct <- c(struct, v[[col]])
        }
        if ("region" %in% colnames(v)) param <- c(param, v[["region"]])
      }
      o <- list()
      o[[x@name]] <- list(
        reg    = reg,
        struct = unique(struct[!is.na(struct)]),
        param  = unique(param[!is.na(param)]),
        gf     = .obj_geoframe(x)
      )
      o
    }
  )

  nn <- list()
  for (i in names(info)) {
    reg <- info[[i]]$reg; struct <- info[[i]]$struct; param <- info[[i]]$param
    gf <- info[[i]]$gf %||% NA_character_
    if (length(reg) > 0) {
      # @region populated: authoritative. Any region used in a slot must be in it.
      bad <- setdiff(c(param, struct), reg)
      if (length(bad) > 0) {
        stop("Process '", i, "': region(s) '", paste(bad, collapse = "', '"),
             "' appear in a slot but are not in its @region scope.")
      }
      nn[[i]] <- reg
    } else if (length(struct) > 0) {
      # no @region: structural route endpoints define the scope (trade).
      nn[[i]] <- struct
    } else if (!is.na(gf) && !is.null(.h)) {
      # no @region, no routes, but a declared level: the object exists in all
      # regions OF THAT LEVEL. This is the one default `@geoframe` sets, and it
      # is what makes the declaration mean something rather than merely being
      # checked. A coarse process still has to pass `.assert_process_geoframe()`.
      nn[[i]] <- .geo_level_regions(.h, gf)
    } else {
      # no @region, no routes: the object exists in ALL regions. Parameter-slot
      # regions only localize values; they do not restrict the scope.
      nn[[i]] <- scen_regions
    }
    bad2 <- setdiff(nn[[i]], known_regions)
    if (length(bad2) > 0) {
      stop("Process '", i, "': region(s) '", paste(bad2, collapse = "', '"),
           "' are not declared in the scenario region set.")
    }
  }

  if (!is.null(process)) nn <- nn[names(nn) %in% process]

  if (!return_list) {
    # convert to data.frame
    nn <- named_list_to_df(nn, col_names = c("process", "region")) |>
      unique() |>
      arrange(process, region)
  }

  return(nn)
}

# get_primary_comm_region <- function(scen) {
#   # find regions for commodities from supply and import processes
# }


# One lifespan column (`start`, `end`, `olife`) per (process, region), each
# with its own region granularity and its own NA-region broadcast (the
# universal rule: region-specific rows override the broadcast). Collecting
# them one column at a time through `.lifespan_resolve()` keeps the keying
# honest -- post-expansion each process is a single (vintage, cluster) cell,
# asserted in `.assert_variants_expanded()`. `inf_as_na`: an infinite value
# is an unbounded side (`start`/`end`); `olife` keeps it.
.lifespan_col_table <- function(object, col, classes, inf_as_na = TRUE) {
  collect_col <- function(col) {
    rows <- apply_to_scenario_data(
      scen = object,
      classes = classes,
      func = function(x) {
        ll <- list()
        dd <- data.table(process = character(), region = character(),
                         value = numeric())
        if (.hasSlot(x, "vintage") || .hasSlot(x, col)) {
          d <- .lifespan_resolve(x, col)
          dd <- data.table(process = x@name,
                           region = as.character(d$region),
                           value = suppressWarnings(as.numeric(d[[col]])))
          if (nrow(dd) == 0L) {
            # slot present but no data: available in all regions across
            # the whole horizon -- emit an NA broadcast row
            dd <- data.table(process = x@name, region = NA_character_,
                             value = NA_real_)
          }
        }
        ll[[x@name]] <- dd
        ll
      },
      as_list = FALSE
    )
    # empty/column-less result when the model holds none of the classes
    if (is.null(rows) || NROW(rows) == 0L ||
        !all(c("process", "region", "value") %in% names(rows))) {
      rows <- data.table(process = character(), region = character(),
                         value = numeric())
    }
    # Inf -> NA (unbounded side), then integer typing
    if (inf_as_na) {
      rows <- rows |>
        mutate(value = if_else(is.infinite(value), NA_real_, value),
               value = as.integer(value))
    }
    rows |>
      unique() |>
      as.data.table()
  }

  reg_map <- named_list_to_df(object@modInp@sets$process_region,
                              col_names = c("process", "region"))
  expand_na <- function(d) {
    # broadcast NA-region rows fill ONLY the regions without a specific
    # row: specific overrides broadcast, never a union of both
    spec <- d |> filter(!is.na(region))
    na_rows <- d |>
      filter(is.na(region)) |>
      select(-region) |>
      unique() |>
      left_join(reg_map, by = "process") |>
      anti_join(spec, by = c("process", "region"))
    bind_rows(spec, na_rows) |>
      unique() |>
      arrange(process, region)
  }

  expand_na(collect_col(col))
}

#' Start and end years for process by region
#'
#' @param object scenario object
#' @param process character vector of process names, if not provided,
#' @param classes character vector of class names to search for
#'
#' @returns data frame with columns `process`, `region`, `start`, `end`
#' @export
#'
#' @examples
#' \donttest{
#' topia_elc <- topia$modules$electricity
#' mod  <- newModel("TOPIA", data = topia_elc$repo,
#'                  calendar = topia$modules$calendars$d365_h24_1dps,
#'                  region = topia_elc$regions,
#'                  horizon = topia$modules$horizons$BY2025_50_by10,
#'                  discount = 0.05)
#' mod <- setGeoscale(mod, topia_elc$geoscale)
#' scen <- interpolate_model(mod, name = "EX")
#'
#' # the years a process may be invested in, by region
#' get_process_invest_window(scen, process = c("ECOA", "EWIN"))
#' }
get_process_invest_window <- function(object, process = NULL, classes = NULL) {
  # collect all lifespans for each process
  if (is.null(classes)) {
    classes <- c(
      "process", "technology", "storage",
      # "import", "export", "demand", "supply",
      "trade"
    )
  }

  ll_s <- .lifespan_col_table(object, "start", classes) |> rename(start = value)
  ll_e <- .lifespan_col_table(object, "end", classes) |> rename(end = value)

  win <- full_join(ll_s, ll_e, by = c("process", "region")) |>
    mutate(start = as.integer(start), end = as.integer(end)) |>
    arrange(process, region) |>
    as.data.table()

  # the mask is built OUTSIDE the `[` call: `win` is a data.table whose own
  # `process` column would shadow this argument inside it
  if (!is.null(process)) {
    keep <- win$process %in% process
    win <- win[keep, ]
  }

  win
}

# Cross a (process, region, start, end) window table with the milestone
# years in ONE keyed join, reproducing the legacy per-process loop's row
# order exactly: processes in `procs` order, then the window table's region
# order within each process, years innermost, multiple window rows per
# (process, region) consecutive in table order (i-join keeps i order and
# emits x matches in x order). The loop ran expand_grid + left_join + two
# filters per process, which dominated the invest/stock-window stage.
.window_years <- function(win, procs, mids) {
  empty <- data.table(process = character(), region = character(),
                      year = integer())
  if (is.null(win) || NROW(win) == 0L || !length(procs)) return(empty)
  w <- as.data.table(win)
  w <- w[w$process %in% procs, ]
  if (nrow(w) == 0L) return(empty)
  w <- w[order(match(w$process, procs)), ]
  pairs <- unique(w[, list(process, region)])
  nY <- length(mids)
  g <- pairs[rep(seq_len(nrow(pairs)), each = nY), ]
  g$year <- rep(mids, nrow(pairs))
  j <- w[g, on = c("process", "region"), allow.cartesian = TRUE]
  j <- j[(j$year >= j$start | is.na(j$start)) &
           (j$year <= j$end | is.na(j$end)), ]
  unique(j[, list(process, region, year)])
}

get_process_invest_years <- function(scen, process = NULL, classes = NULL) {
  # match model years with investment window
  if (is.null(scen@modInp@sets$process_invest_window)) {
    warning("Investment window is not defined. Running `get_process_invest_window()`.")
    scen@modInp@sets$process_invest_window <- get_process_invest_window(scen)
  }
  if (is.null(scen@modInp@sets$process)) {
    warning("No process set `scen@modInp@sets$process` found.",
            "Hint: either the model has not processes, or ",
            "the set was no created. Check `scen@modInp@sets$process`"
            )
  }

  process_invest_window <- scen@modInp@sets$process_invest_window

  # Every lifespan "new"-window builder recomputes this per-process expansion;
  # the result depends only on the frozen invest-window set, the process set
  # and the horizon, so memoize on exactly those.
  process_invest_year <- .interp_memo(
    key = "process_invest_year",
    fingerprint = list(process_invest_window, scen@modInp@sets$process,
                       .lp_years(scen@settings@horizon)),
    compute = function() {
      .window_years(process_invest_window, scen@modInp@sets$process,
                    .lp_years(scen@settings@horizon))
    }
  )

  # Every element is NULL when no capacity-bearing process exists, and
  # `rbindlist()` then returns a table with no columns at all. Callers join and
  # arrange on `process`/`year`, so hand back the correctly typed empty table.
  process_invest_year <- .empty_process_years(process_invest_year)

  return(process_invest_year)

}

# Normalise a (possibly column-less) process-years table -- see the callers above.
.empty_process_years <- function(x) {
  if (is.null(x) || NROW(x) == 0L ||
      !all(c("process", "region", "year") %in% names(x))) {
    return(data.table(
      process = character(),
      region = character(),
      year = integer()
    ))
  }
  x
}

# A `storage` keeps its exogenous capacity in THREE columns -- `out.stock`,
# `inp.stock`, `stg.stock` -- one per commodity role, while `technology` and
# `trade` keep a single `stock`. Everything that only asks "does this process
# exist in this year" wants the union: a store is present if ANY of its parts
# is. Collapse to a single `stock` column so those callers stay class-agnostic.
.capacity_stock <- function(cap) {
  if ("stock" %in% names(cap)) return(cap)
  sc <- intersect(c("out.stock", "inp.stock", "stg.stock"), names(cap))
  if (!length(sc)) {
    cap$stock <- rep(NA_real_, NROW(cap))
    return(cap)
  }
  cap$stock <- do.call(pmax, c(lapply(sc, function(k) cap[[k]]), na.rm = TRUE))
  cap
}

get_process_stock_window <- function(scen, process = NULL, classes = NULL) {
  # collect capacity$stock years by process and region
  if (is.null(classes)) {
    # processes with capacity
    classes <- c(
      "process", "technology", "storage",
      # "import", "export", "demand", "supply",
      "trade"
    )
  }

  mod_years <- .lp_years(scen@settings@horizon)

  # the stock rows of every object in one table (`.k` numbers the objects),
  # then the window per (object, region): the earliest and latest of its
  # stock years and the model years
  k <- 0L
  ll <- apply_to_scenario_data(
    scen = scen,
    classes = classes,
    func = function(x) {
      if (!.hasSlot(x, "capacity")) return(NULL)
      k <<- k + 1L
      cap <- .capacity_stock(x@capacity)
      # `trade` capacity is region-free (`vTradeCap{trade, year}`), so its rows
      # carry no `region`. Without one the guard below drops the WHOLE table --
      # in a trade-only model that silently emptied the stock window. An
      # explicit NA routes it through the existing "expand NA to the process's
      # regions" path instead.
      region <- if ("region" %in% names(cap)) cap[["region"]] else
        rep(NA_character_, NROW(cap))
      keep <- !is.na(cap[["stock"]])
      ll <- list()
      ll[[x@name]] <- data.table(.k = rep.int(k, sum(keep)),
                                 process = rep.int(x@name, sum(keep)),
                                 region = region[keep],
                                 year = cap[["year"]][keep])
      ll
    },
    as_list = FALSE
  )
  if (!is.null(ll) && NROW(ll) > 0L) {
    key <- paste(ll$.k, ifelse(is.na(ll$region), "", paste0("=", ll$region)),
                 sep = "\r")
    first <- !duplicated(key)
    yrs <- split(ll$year, factor(key, levels = unique(key)))
    ll <- data.table(
      process = ll$process[first],
      region = ll$region[first],
      start = unlist(lapply(yrs, function(y) min(c(y, mod_years), na.rm = TRUE)),
                     use.names = FALSE),
      end = unlist(lapply(yrs, function(y) max(c(y, mod_years), na.rm = TRUE)),
                   use.names = FALSE)
    )
  }

  # No technology/storage/trade in the model (e.g. a demand met by an import):
  # `apply_to_scenario_data()` returns an empty, column-less result and the
  # region expansion below would fail on a missing `region` column.
  if (is.null(ll) || NROW(ll) == 0L ||
      !all(c("process", "region", "start", "end") %in% names(ll))) {
    ll <- data.table(
      process = character(),
      region = character(),
      start = integer(),
      end = integer()
    )
  }

  # expand regions for NA values, keeping start and end years
  ll_na <- ll |>
    filter(is.na(region)) |>
    select(-region) |>
    unique() |>
    left_join(
      named_list_to_df(scen@modInp@sets$process_region,
        col_names = c("process", "region")
      ),
      by = "process"
    )

  ll <- ll |>
    filter(!is.na(region)) |>
    rbind(ll_na) |>
    unique() |>
    arrange(process, region)

  # A window region must be one the process operates in. The NA rows above are
  # expanded FROM `process_region`, but an explicitly declared region was kept
  # as given -- and `.lifespan_window_map()` (R/mapping-builders.R) builds
  # mTechNew / span maps from this table's `region` column directly, so a stray
  # region created capacity variables for a process that does not exist there.
  .preg <- scen@modInp@sets$process_region
  if (!is.null(.preg) && length(.preg) > 0 && nrow(ll) > 0) {
    .preg <- named_list_to_df(.preg, col_names = c("process", "region"))
    .outside <- anti_join(ll, .preg, by = c("process", "region"))
    if (nrow(.outside) > 0) {
      warning("Dropping ", nrow(.outside), " investment-window row(s) for ",
              "region(s) the process does not operate in: ",
              paste0(.outside$process, " @ ", .outside$region,
                     collapse = ", "), call. = FALSE)
      ll <- semi_join(ll, .preg, by = c("process", "region"))
    }
  }
  return(ll)
}

get_process_stock_years <- function(scen, process = NULL, classes = NULL) {
  # match model years with stock window
  if (is.null(scen@modInp@sets$process_stock_window)) {
    warning("Stock window is not defined. Running `get_process_stock_window()`.")
    scen@modInp@sets$process_stock_window <- get_process_stock_window(scen)
  }

  if (is.null(scen@modInp@sets$process)) {
    warning("No process set `scen@modInp@sets$process` found.",
            "Hint: either the model has not processes, or ",
            "the set was no created. Check `scen@modInp@sets$process`"
            )
  }

  process_stock_year <- .window_years(scen@modInp@sets$process_stock_window,
                                      scen@modInp@sets$process,
                                      .lp_years(scen@settings@horizon))

  process_stock_year <- .empty_process_years(process_stock_year)

  return(process_stock_year)

}

# The milestones capacity built in an investment year stands in: from the
# build year while year < build year + olife (no olife given: the default; an
# infinite one: to the horizon's end). With an investment window open to the
# horizon's end these are investment years already; a window closed by `end`
# ends the building, not the capacity built.
.process_life_years <- function(scen, invest_years) {
  empty <- data.table(process = character(), region = character(), year = integer())
  if (is.null(invest_years) || NROW(invest_years) == 0L) return(empty)
  ol <- .lifespan_col_table(scen, "olife", c("process", "technology", "storage", "trade"),
                            inf_as_na = FALSE)
  ol <- as.data.table(ol)[, list(olife = value[1]), by = c("process", "region")]
  inv <- as.data.table(invest_years)[, c("process", "region", "year")]
  data.table::setnames(inv, "year", "built")
  inv <- merge(inv, ol, by = c("process", "region"), all.x = TRUE)
  inv[is.na(olife), olife := .default_olife()]
  mids <- .lp_years(scen@settings@horizon)
  j <- inv[, list(year = mids), by = c("process", "region", "built", "olife")]
  j <- j[j$year >= j$built & (is.infinite(j$olife) | j$year < j$built + j$olife), ]
  unique(j[, list(process, region, year)])
}

utils::globalVariables(c("olife", "built"))

# The default operational life of a process with none given. The catalogue
# holds one `olife` parameter per process class; they must agree here, because
# this is used where the class is not yet known.
.default_olife <- function() {
  d <- tryCatch({
    cp <- .col_param
    j <- !is.na(cp$column) & cp$column == "olife" & !is.na(cp$parameter)
    unique(cp$defVal[j])
  }, error = function(e) NULL)
  if (is.numeric(d) && length(d) == 1L && is.finite(d)) d else 1
}

get_process_years <- function(scen, process = NULL, classes = NULL) {
  # check if scen@modInp@sets$process_years exists and/or rerun

  if (is.null(scen@modInp@sets$process_years)) {

    if (is.null(scen@modInp@sets$process_invest_window)) {
      warning("Investment window is not defined. Running `get_process_invest_window()`.")
      scen@modInp@sets$process_invest_window <- get_process_invest_window(scen)
    }
    if (is.null(scen@modInp@sets$process_invest_year)) {
      warning("Investment years are not defined. Running `get_process_invest_years()`.")
      scen@modInp@sets$process_invest_year <- get_process_invest_years(scen)
    }
    if (is.null(scen@modInp@sets$process_stock_window)) {
      warning("Stock window is not defined. Running `get_process_stock_window()`.")
      scen@modInp@sets$process_stock_window <- get_process_stock_window(scen)
    }
    if (is.null(scen@modInp@sets$process_stock_year)) {
      warning("Stock years are not defined. Running `get_process_stock_years()`.")
      scen@modInp@sets$process_stock_year <- get_process_stock_years(scen)
    }

    # ### process availability over years by region
    process_years <- rbind(
      scen@modInp@sets$process_invest_year,
      .process_life_years(scen, scen@modInp@sets$process_invest_year),
      scen@modInp@sets$process_stock_year
    )

    # Both tables are empty when the model carries no technology/storage/trade
    # (a demand met by an import, say). `rbindlist()` then yields a table with
    # no columns at all, and `arrange(process, year)` would resolve `year` to
    # `stats::year`. Substitute the correctly typed empty table.
    if (is.null(process_years) || NROW(process_years) == 0L ||
        !all(c("process", "region", "year") %in% names(process_years))) {
      process_years <- data.table(
        process = character(),
        region = character(),
        year = integer()
      )
    }

    scen@modInp@sets$process_years <- process_years |>
      unique() |>
      arrange(process, year) |>
      as.data.table()

  }

  process_years <- scen@modInp@sets$process_years

  if (!is.null(process)) {
    ii <- process_years$process %in% process
    process_years <- process_years[ii, ]
  }
  if (!is.null(classes)) {
    process_class <-
      get_process_class(scen, process = process, classes = classes) |>
      named_list_to_df(col_names = c("process", "class"))

    process_years <- process_years |>
      left_join(
        process_class,
        by = "process"
      ) |>
      filter(class %in% classes) |>
      select(-class)
  }

  return(process_years)
}

# get_comm_region <- function(scen, comm = NULL) {
#
# }

# The scenario's own default for one catalogued parameter, or NULL when it has
# none. Reads the interpolated parameter first -- that value is what reaches the
# solver -- then the `defVal` override table of settings/config, keyed by
# parameter name the way `.apply_settings_param_overrides()` keys it.
.adjusted_default <- function(object, meta) {
  nm <- meta[["name"]]
  pp <- tryCatch(object@modInp@parameters[[nm]], error = function(e) NULL)
  if (!is.null(pp) && length(pp@defVal) > 0 &&
      !identical(unname(pp@defVal), unname(meta[["defVal"]]))) {
    return(pp@defVal)
  }
  dv <- tryCatch(object@settings@defVal, error = function(e) NULL)
  if (!is.data.frame(dv) || !nrow(dv) || !ncol(dv) || is.null(nm)) return(NULL)
  k <- intersect(c(nm, paste0(nm, c(".lo", ".up"))), colnames(dv))
  if (!length(k)) return(NULL)
  out <- as.numeric(unlist(dv[1, k, drop = FALSE], use.names = FALSE))
  out <- out[!is.na(out)]
  if (!length(out)) NULL else out
}

#' Return default value for one, several, or all parameters
#'
#' @param object scenario object
#' @param pname character, parameter name, as it appears in the model
#' @param sname character, short name of the parameter, as it appears in classes
#' @param oname character, object name; accepted for symmetry with the other
#'   selectors and currently unused.
#' @param class character, class of the parameter to search for
#' @param bound character, name of the bound to retrieve, `lo` or `up`.
#' If `NULL`, the function will return the default value for both upper and
#' lower bounds.
#' @param global logical, if `FALSE`, the function will search for adjusted
#' values for the parameter in the scenario object. If `TRUE` or no adjustments
#' found, the function will return the default value stored in the package data.
#' @param one_value logical, if `TRUE`, the function will force returning
#' a single value for the parameter, and will throw an error if multiple values
#' are found. If `FALSE`, the function will return all found values.
#'
#'

#' @returns
#' A default value for one parameter, or a list of default values for several parameters.
#' @export
#' @examples
#' # the package-wide default and bound of a parameter, without a model
#' get_default_value(pname = c("pTechCap", "pTechAf"), global = TRUE)
get_default_value <- function(
    object = NULL,
    pname = NULL,
    sname = NULL,
    oname = NULL,
    class = NULL,
    bound = NULL,
    global = is.null(object),
    one_value = FALSE
    ) {
  # global defaults from .modInp
  if (!is.null(pname) && !is.null(sname)) {
    stop("Either `pname` or `sname` must be provided, not both.")
  }
  if (!is.null(pname)) {
    p <- .modInp[names(.modInp) %in% pname]
    if (is.null(p)) {
      stop("Parameter '", pname, "' not found in the `.modInp`.")
    }
  } else if (!is.null(sname)) {
    p <- get_slot_meta(class = class, colName = sname)

    if (is.null(p)) {
      stop("Parameter '", sname, "' not found in the `.modInp`.")
    }
  } else {
    stop("Either `pname` or `sname` must be provided.")
  }

  # check the bounds
  ii <- sapply(p, function(x) {x$type == "bounds"})
  # The catalogue default, unless an object was given and not overridden with
  # `global = TRUE`: a scenario carries its own value, either on the
  # interpolated parameter (which is what the writers emit) or, before
  # interpolation, in the `defVal` table of its settings keyed by `colName`.
  p <- lapply(p, function(x) {
    if (!isTRUE(global) && !is.null(object)) {
      pv <- .adjusted_default(object, x)
      if (!is.null(pv)) return(pv)
    }
    x[["defVal"]]
  })
  if (any(ii)) {
    if (!all(ii)) {
      stop("Parameter '", pname, "' has different types: ",
           paste(p$type[!ii], collapse = ", "),
           " and ", paste(p$type[ii], collapse = ", "),
           ". Cannot retrieve default value.")
    }
    if (!is.null(bound)) {
      if (bound == "lo") {
        p <- sapply(p, function(x) x[1])
      } else if (bound == "up") {
        p <- sapply(p, function(x) x[2])
      } else {
        stop("Invalid bound name. Use 'lo' or 'up'.")
      }
    } else {
      # return both bounds
      # p <- p[p$type == "bounds", c("lo", "up")]
    }
  } else {
    if (!is.null(bound)) {
      warning("Parameter '", pname, "' is not a bounds parameter.")
    }
  }

  # one_value
  if (one_value) {
    if (length(p) > 1) {
      stop("Parameter '", pname, "' has multiple values. Use `one_value = FALSE`.")
    }
    return(p[[1]])
  } else {
    return(p)
  }

}


get_interpolation_rule <- function(
    scen = NULL,
    pname = NULL,
    sname = NULL,
    oname = NULL,
    class = NULL,
    bound = NULL,
    global = is.null(scen),
    one_value = FALSE
) {

  # global defaults from .modInp
  if (!is.null(pname) && !is.null(sname)) {
    stop("Either `pname` or `sname` must be provided, not both.")
  }
  if (!is.null(pname)) {
    p <- .modInp[names(.modInp) %in% pname]
    if (is.null(p)) {
      stop("Parameter '", pname, "' not found in the `.modInp`.")
    }
  } else if (!is.null(sname)) {
    p <- get_slot_meta(class = class, colName = sname)

    if (is.null(p)) {
      stop("Parameter '", sname, "' not found in the `.modInp`.")
    }
  } else {
    stop("Either `pname` or `sname` must be provided.")
  }
  # check the bounds
  ii <- sapply(p, function(x) {x$type == "bounds"})
  p <- lapply(p, function(x) x[["interpolation"]])
  if (any(ii)) {
    if (!all(ii)) {
      stop("Parameter '", pname, "' has different types: ",
           paste(p$type[!ii], collapse = ", "),
           " and ", paste(p$type[ii], collapse = ", "),
           ". Cannot retrieve default value.")
    }
    if (!is.null(bound)) {
      if (bound == "lo") {
        p <- sapply(p, function(x) x[1])
      } else if (bound == "up") {
        p <- sapply(p, function(x) x[2])
      } else {
        stop("Invalid bound name. Use 'lo' or 'up'.")
      }
    } else {
      # return both bounds
      # p <- p[p$type == "bounds", c("lo", "up")]
    }
  } else {
    if (!is.null(bound)) {
      warning("Parameter '", pname, "' is not a bounds parameter.")
    }
  }
  # one_value
  if (one_value) {
    if (length(p) > 1) {
      stop("Parameter '", pname, "' has multiple values. Use `one_value = FALSE`.")
    }
    return(p[[1]])
  } else {
    return(p)
  }

}






# The `interpolate` generic''s methods, dispatching onto interpolate_model().
# LIVE API -- kept beside the implementation, not in the deprecation file
# (which is deleted wholesale at the sunset).
#' @rdname interpolate_model
#' @aliases interpolate
#' @export
setMethod("interpolate", signature(object = "model"),
          function(object, ...) interpolate_model(object, ...))

setMethod("interpolate", signature(object = "scenario"),
          function(object, ...) interpolate_model(object, ...))

# Objects whose `cap2act x finest timeslice share` falls outside [lo, hi]:
# one row per cap2act parameter with the offenders and the cap2act that would
# put the product at 1 on that timeslice. The share is the smallest over the
# timeslices the object operates in (`.timeslice_allowed`), falling back to
# the calendar's smallest share.
.vsp_coefficient_scale <- function(scen, lo = 1e-4, hi = 1e4) {
  out <- data.frame(parameter = character(0), detail = character(0),
                    stringsAsFactors = FALSE)
  sh <- .read_map(scen, "pTimesliceShare")
  if (is.null(sh) || !all(c("timeslice", "value") %in% names(sh))) return(out)
  sh$timeslice <- as.character(sh$timeslice)
  min_all <- min(sh$value, na.rm = TRUE)
  specs <- list(
    list(param = "pTechCap2act",       key = "tech"),
    list(param = "pTradeCap2Act",      key = "trade"),
    list(param = "pStorageInpCap2act", key = "stg"),
    list(param = "pStorageOutCap2act", key = "stg"))
  for (s in specs) {
    p <- scen@modInp@parameters[[s$param]]
    if (is.null(p)) next
    d <- get_data_slot(p)
    if (is.null(d) || nrow(d) == 0) next
    d <- as.data.frame(d)
    d[[s$key]] <- as.character(d[[s$key]])
    allowed <- .timeslice_allowed(scen, s$key, unique(d[[s$key]][!is.na(d[[s$key]])]))
    # the finest share an object can run at: min over its allowed timeslices
    d$share <- min_all
    if (!is.null(allowed)) {
      a <- data.table::data.table(obj = as.character(allowed[[s$key]]),
                                  timeslice = as.character(allowed$timeslice))
      a <- unique(a)[data.table::as.data.table(sh[, c("timeslice", "value")]),
                     on = "timeslice", nomatch = NULL]
      if (nrow(a)) {
        m <- a[, list(v = suppressWarnings(min(value, na.rm = TRUE))), by = "obj"]
        hit <- match(d[[s$key]], m$obj)
        d$share[!is.na(hit)] <- m$v[hit[!is.na(hit)]]
      }
    }
    d$scale <- d$value * d$share
    bad <- d[is.finite(d$scale) & (d$scale < lo | d$scale > hi), , drop = FALSE]
    if (nrow(bad) == 0) next
    ex <- bad[which.max(abs(log10(bad$scale))), ]
    out <- rbind(out, data.frame(
      parameter = s$param,
      detail = sprintf(paste0(
        "%d object(s) with cap2act x finest timeslice share outside ",
        "[%.0e, %.0e], e.g. %s: %.3g x %.3g = %.2g; choose cap2act so the ",
        "product is near 1 on the model's finest timeslice (here %.4g), ",
        "e.g. 8760 for hourly with MW and MWh"),
        nrow(bad), lo, hi, ex[[s$key]], ex$value, ex$share, ex$scale,
        1 / ex$share),
      stringsAsFactors = FALSE))
  }
  out
}

# ---------------------------------------------------------------------------
# (was R/interpolate-base.R, merged 2026-10-25)
# ---------------------------------------------------------------------------

# Derived scenarios: `interpolate_model(..., base = REF)`.
#
# A derived scenario is its base plus a few objects that leave the base's sets,
# maps and parameters untouched: custom constraints, custom cost terms, taxes and
# subsidies. Only what those objects contribute is computed -- in a throwaway
# copy of the base, through the same pipeline stages, in the same order -- and
# appended to a copy of the base. The result equals a full interpolation of the
# model with the base's additions and the new ones.
#
# Anything else (a new process or commodity, a replaced object, another
# calendar, horizon, geoscale or build setting) changes tables the base already
# holds, and is interpolated in full; `.base_refusal()` says why.

# Parameter names a stage loops over: all of them, or the given subset.
.param_subset <- function(scen, params = NULL) {
  nm <- names(scen@modInp@parameters)
  if (is.null(params)) nm else nm[nm %in% params]
}

# Classes a derived scenario can add without a full interpolation.
.base_delta_classes <- c("constraint", "costs", "tax", "subsidy")

# Arguments of interpolate_model() whose explicit use forces a full run.
.base_full_args <- c("code", "kvl", "boundary_prices", ".prefilter",
                     "parent_levels", "fx_equ", "on_missing_input",
                     "storage_cycle", "bridge_storage_gaps", "wyear",
                     "group_sets")

# Identity of the model a scenario was interpolated from. A model loaded thinned
# from the store and not rehydrated is the stored version itself, so its
# recorded hash stands for it; anything in memory may have been changed since
# it was loaded and is hashed on its content.
.model_identity <- function(m) {
  h <- m@misc$hash %||% ""
  if (!isInMemory(m) && nzchar(h)) return(h)
  model_hash(.deep_mem(m))
}

# The objects passed through `...`, flattened out of their repositories.
.base_additions <- function(args) {
  objs <- list()
  build <- list()
  sample <- list()
  bad <- character()
  bricks <- newRepository("")@permit
  nms <- names(args)
  if (length(nms) != length(args)) nms <- rep("", length(args))
  nms[is.na(nms)] <- ""
  # Model content arrives POSITIONALLY. `interpolate_model()` also takes
  # control arguments through `...` and consumes them by name on the full path
  # (`path` at least), and those reach here unstripped because the base is
  # dispatched before they are read. They say nothing about the base, so a
  # NAMED non-object is skipped rather than counted as an addition -- otherwise
  # `path =` on its own refuses every base, which is what every solve driver
  # passes.
  objish <- c("calendar", "geoscales::GeoScale", "repository",
              .base_delta_classes, bricks)
  for (i in seq_along(args)) {
    a <- args[[i]]
    if (nzchar(nms[i]) && !inherits(a, objish)) next
    # a calendar or a geoscale names a sample of the base's calendar or regions
    if (inherits(a, "calendar")) {
      sample$calendar <- .upgrade_calendar(a)
      next
    }
    if (inherits(a, "geoscales::GeoScale")) { sample$geoscale <- a; next }
    items <- if (inherits(a, "repository")) a@data else list(a)
    for (o in items) {
      if (inherits(o, .base_delta_classes)) {
        objs[[length(objs) + 1L]] <- o
      } else if (inherits(o, bricks)) {
        build[[length(build) + 1L]] <- o
      } else {
        bad <- c(bad, class(o)[1])
      }
    }
  }
  list(objects = c(objs, build), build = build, sample = sample,
       bad = unique(bad))
}

# Whether the pipeline has to run on the base's model again: for a new process
# or commodity, a sample, or a constraint that the base-year pin has to give way
# to.
#' @noRd
.base_rebuild <- function(base, add) {
  length(add$build) > 0 || length(add$sample) > 0 ||
    .baseyear_pin_blocks(base, Filter(function(o) inherits(o, "constraint"),
                                      add$objects))
}

# NULL when `object` + `args` can be built on `base`, else the reason it cannot.
.base_refusal <- function(object, base, args, given, fold, sparse, prune,
                          check_model = TRUE, name = NULL) {
  st <- base@status
  if (!isTRUE(st$sparse)) {
    return("the base was built dense (sparse = FALSE)")
  }
  folded <- as.character(st$folded %||% character())
  obj_dims <- intersect(folded, c("comm", "tech", "stg", "trade"))
  if (length(obj_dims)) {
    return(paste0("the base is folded over ", paste(obj_dims, collapse = ", "),
                  ", decided over the whole column"))
  }
  if (isTRUE(given[["fold"]])) {
    req <- if (isTRUE(fold)) c("region", "timeslice", "year")
      else if (is.null(fold) || isFALSE(fold)) character(0)
      else intersect(as.character(fold), .foldable_dims)
    if (!setequal(req, folded)) return("`fold` differs from the base")
  }
  if (isTRUE(given[["sparse"]]) && !isTRUE(sparse)) {
    return("`sparse` differs from the base")
  }
  if (isTRUE(given[["prune"]]) && !identical(isTRUE(prune), isTRUE(st$pruned))) {
    return("`prune` differs from the base")
  }
  add <- .base_additions(args)
  # `boundary_prices` belongs to a region sample
  full <- setdiff(.base_full_args, if (!is.null(add$sample$geoscale)) "boundary_prices")
  full <- full[vapply(full, function(a) isTRUE(given[[a]]), logical(1))]
  if (length(full)) {
    return(paste0("`", full[1], "` is given"))
  }
  if (length(add$bad)) {
    return(paste0("an object of class ", add$bad[1], " is added"))
  }
  rebuild <- .base_rebuild(base, add)
  if (rebuild && is.null(base@misc$model_id)) {
    return("the base keeps no model as given (interpolated before it did)")
  }
  if (rebuild && !is.null(base@misc$spatial)) {
    return("the base samples regions itself; building on it is not supported yet")
  }
  cal <- add$sample$calendar
  if (!is.null(cal)) {
    have_ts <- as.character(base@modInp@sets$timeslice)
    want_ts <- as.character(cal@timeslice_share$timeslice)
    if (!all(want_ts %in% have_ts)) {
      return("the calendar is not a sample of the base's timeslices")
    }
  }
  nm <- vapply(add$objects, function(o) o@name, character(1))
  if (!length(nm)) nm <- character()
  dup <- unique(nm[duplicated(nm)])
  if (length(dup)) return(paste0("'", dup[1], "' is passed twice"))
  repos <- vapply(Filter(function(a) inherits(a, "repository"), args),
                  function(r) r@name, character(1))
  if (length(add$objects) > length(unlist(lapply(
        Filter(function(a) inherits(a, "repository"), args), function(r) r@data))) &&
      !is.null(name)) {
    repos <- c(repos, paste0(name, "_repo"))
  }
  rclash <- intersect(repos, names(base@model@data))
  if (length(rclash)) {
    return(paste0("repository '", rclash[1], "' is already in the base"))
  }
  have <- collect_object_names(base@model, classes = NULL)$name
  clash <- intersect(nm, have)
  if (length(clash)) {
    return(paste0("'", clash[1], "' replaces an object of the base"))
  }
  if (!check_model) return(NULL)
  id <- base@misc$model_id
  if (is.null(id$hash)) {
    return("the base did not record the model it was built from")
  }
  if (!identical(object@name, id$name) || !identical(.model_identity(object), id$hash)) {
    return("the model differs from the one the base was built from")
  }
  NULL
}

# A parameter with its rows in memory and no reference: about to be written.
.param_to_memory <- function(p) {
  if (!is.null(p@misc$rule)) return(p)
  if (isInMemory(p) && is.null(p@misc$param_ref)) return(p)
  d <- get_data_slot(p)
  p@misc$param_ref <- NULL
  p@misc$onDisk <- NULL
  p <- mark_inMemory(setObjPath(p, NULL))
  p@data <- if (NROW(d)) {
    data.table::as.data.table(d)[, colnames(p@data), with = FALSE]
  } else {
    .empty_param_data(p)
  }
  p
}

# The base's tables in memory, except references that are not written to: a
# derived scenario never writes into the base's own store, and its referenced
# tables stay references.
.base_materialize <- function(mi, touched) {
  for (pn in names(mi@parameters)) {
    p <- mi@parameters[[pn]]
    keep_ref <- !is.null(p@misc$param_ref) && !(pn %in% touched)
    if (keep_ref) next
    mi@parameters[[pn]] <- .param_to_memory(p)
  }
  mark_inMemory(mi)
}

# The vTotalUserCosts equation from its terms (the same string the full
# pipeline writes), and its terms back from that string.
.wrap_user_costs <- function(terms) {
  if (length(terms) == 0) {
    return(paste0(
      "eqTotalUserCosts(region, year)$mvTotalUserCosts(region, year).. ",
      "vTotalUserCosts(region, year) =e= 0;"
    ))
  }
  paste0(
    "eqTotalUserCosts(region, year)$mvTotalUserCosts(region, year)..",
    "   vTotalUserCosts(region, year) =e= ",
    gsub("[+][ ]*[-]", "-", paste0(terms, collapse = " + ")), ";"
  )
}

.unwrap_user_costs <- function(eq) {
  if (length(eq) == 0 || identical(eq, .wrap_user_costs(character()))) {
    return(character())
  }
  if (length(eq) > 1) return(eq)           # not wrapped yet
  sub(";$", "", sub("^.*?=e= ", "", eq, perl = TRUE))
}

# Levy names in the order the full pipeline collects them: taxes, then
# subsidies, each in model order.
.levy_names <- function(model) {
  on <- collect_object_names(model, classes = c("tax", "subsidy"))
  c(on$name[on$class %in% "tax"], on$name[on$class %in% "subsidy"])
}

.levy_param_names <- function() {
  unique(unlist(c(.levy_comm_params, .levy_proc_params)))
}

#' Build a derived scenario from an interpolated base
#'
#' Called by [interpolate_model()] when `base` is given. Returns `NULL` (with a
#' message saying why) when the request needs a full interpolation.
#' @keywords internal
#' @noRd
.interpolate_from_base <- function(object, base, name, args, ondisk, given,
                                   fold, sparse, prune, verbose,
                                   validate = TRUE, boundary_prices = NULL) {
  t0 <- Sys.time()
  if (!inherits(base, "scenario") || !isTRUE(base@status$interpolated)) {
    stop("`base` must be an interpolated scenario.", call. = FALSE)
  }
  if (inherits(object, "scenario")) {
    if (!identical(object@name, base@name)) {
      .say("base = '", base@name, "': `object` is another scenario; ",
              "interpolating in full.")
      return(NULL)
    }
    object <- NULL
  }
  # the base passed as `object` is its own model
  why <- .base_refusal(object, base, args, given, fold, sparse, prune,
                       check_model = !is.null(object),
                       name = name %||% paste0("scen_", base@model@name))
  if (is.null(why) && .scales_matter(object, base@model, args)) {
    why <- "the model has another process or commodity scale"
  }
  if (!is.null(why)) {
    .say("base = '", base@name, "': ", why, "; interpolating in full.")
    return(NULL)
  }
  if (is.null(name)) {
    name <- paste0("scen_", base@model@name)
    if (verbose) .emit("Scenario name not provided; using default: ", name)
  }
  .assert_object_name(name, what = "scenario")
  add <- .base_additions(args)
  if (.base_rebuild(base, add)) {
    return(.interpolate_on_base(base, name, args, validate, verbose,
                                boundary_prices = boundary_prices))
  }

  # -- the copy -------------------------------------------------------------
  levy_par <- intersect(.levy_param_names(), names(base@modInp@parameters))
  levy_map <- c("mTaxCost", "mSubCost")
  agg_map <- c("mvTotalCost", "mvTotalUserCosts")
  scen <- base
  scen@name <- name
  scen@modInp <- .base_materialize(base@modInp,
                                   touched = c("levy", levy_par, levy_map, agg_map))
  scen@modOut <- new("modOut")
  # nothing of the base's solve carries over: a stale `optimal` made
  # solve_scenario() refuse the new scenario as already solved
  scen@status$solved <- FALSE
  scen@status$optimal <- FALSE
  scen@status$script <- FALSE
  scen@misc$run <- NULL
  scen@misc$base <- list(name = base@name, path = base@path %||% "",
                         model = base@misc$model_id)
  scen <- mark_inMemory(scen)
  scen@path <- fp(get_scenarios_path(), .scenario_dir_name(
    name, scen@model@name, scen@settings@calendar@name,
    .horizon_dir_part(scen@settings@horizon))) |> .fix_path()

  # the additions join the model as interpolate_model() adds them:
  # repositories first, then the loose objects as one repository
  repos <- Filter(function(a) inherits(a, "repository"), args)
  bricks <- Filter(function(a) !inherits(a, "repository"), args)
  model <- scen@model
  added <- character()
  for (r in repos) {
    model <- add(model, r)
    added <- c(added, r@name)
  }
  if (length(bricks)) {
    br <- newRepository(name = paste0(name, "_repo")) |> add(bricks)
    model <- add(model, br)
    added <- c(added, br@name)
  }
  model@misc$hash <- NULL
  scen@model <- model
  scen@misc$added <- c(scen@misc$added, added)
  new_objs <- .base_additions(args)$objects
  levies <- Filter(function(o) inherits(o, c("tax", "subsidy")), new_objs)
  cns <- Filter(function(o) inherits(o, c("constraint", "costs")), new_objs)
  .step(verbose, paste0("base '", base@name, "': adding ",
                               length(levies), " levies, ", length(cns),
                               " constraint(s) / cost term(s)"))

  # -- levy set --------------------------------------------------------------
  if (length(levies)) {
    scen@modInp@sets$levy <- .levy_names(scen@model)
    dup <- unique(scen@modInp@sets$levy[duplicated(scen@modInp@sets$levy)])
    if (length(dup)) {
      stop("A tax and a subsidy share the name ", paste0("'", dup, "'", collapse = ", "),
           ".", call. = FALSE)
    }
    p <- scen@modInp@parameters$levy
    p@data <- .empty_param_data(p)
    scen@modInp@parameters$levy <- d2p(p, scen@modInp@sets$levy, NULL)
  }

  # -- the delta, in a throwaway copy ----------------------------------------
  delta <- scen
  for (pn in c(levy_par, levy_map)) {
    p <- delta@modInp@parameters[[pn]]
    if (!is.null(p)) {
      p@data <- .empty_param_data(p)
      delta@modInp@parameters[[pn]] <- p
    }
  }
  for (o in levies) delta <- ob2mi(delta, o, list())
  delta <- .flush_pending_parameters(delta)
  if (length(levies)) {
    delta <- interpolate_parameters(delta, drop_default = isTRUE(scen@status$drop_default),
                                    params = levy_par)
    delta <- .filter_params_by_declared_timeslices(delta, params = levy_par)
    delta <- .filter_params_by_declared_regions(delta, params = levy_par)
    nofmp <- function(x) NULL
    delta <- map_mTaxCost(delta, nofmp)
    delta <- map_mSubCost(delta, nofmp)
  }
  old_pars <- names(delta@modInp@parameters)
  old_cns <- names(delta@modInp@user_constraints)
  delta@modInp@user_costs <- character()
  if (length(cns)) {
    approxim <- .constraint_approxim(delta)
    for (o in cns) delta <- ob2mi(delta, o, list(approxim = approxim))
  }
  new_pars <- setdiff(names(delta@modInp@parameters), old_pars)
  dpars <- c(levy_par, levy_map, new_pars)
  if (isTRUE(scen@status$pruned)) {
    delta <- drop_default_values(delta, params = dpars)
  }
  fold_dims <- as.character(scen@status$folded %||% character())
  if (length(fold_dims)) {
    delta <- fold_parameters(delta, dims = fold_dims, params = dpars)
    delta <- unfold_parameters(delta, dims = .foldable_dims, types = "map",
                               params = dpars)
  } else {
    delta <- unfold_parameters(delta, dims = .foldable_dims, params = dpars)
  }

  # -- the delta joins the copy ------------------------------------------------
  for (pn in c(levy_par, levy_map)) {
    p <- delta@modInp@parameters[[pn]]
    if (is.null(p)) next
    d <- get_data_slot(p)
    if (NROW(d)) {
      scen@modInp@parameters[[pn]] <- d2p(scen@modInp@parameters[[pn]],
                                          as.data.frame(d), NULL)
    }
  }
  for (pn in new_pars) scen@modInp@parameters[[pn]] <- delta@modInp@parameters[[pn]]
  new_cns <- setdiff(names(delta@modInp@user_constraints), old_cns)
  scen@modInp@user_constraints[new_cns] <- delta@modInp@user_constraints[new_cns]
  terms <- c(.unwrap_user_costs(scen@modInp@user_costs), delta@modInp@user_costs)
  rm(delta)

  # -- cost aggregation over the whole scenario --------------------------------
  base_cells <- .coarse_cost_cells(scen)
  for (pn in agg_map) {
    p <- scen@modInp@parameters[[pn]]
    if (!is.null(p)) {
      p@data <- .empty_param_data(p)
      scen@modInp@parameters[[pn]] <- p
    }
  }
  scen@modInp@user_costs <- terms
  scen <- build_mappings(scen, fmp = NULL, recipes = "cost_agg")
  scen <- .extend_discount_to_coarse(scen, skip = base_cells)
  scen <- .extend_objweight_to_coarse(scen, skip = base_cells)
  scen@modInp@user_costs <- .wrap_user_costs(terms)

  .en_log("interpolate", scen@name,
          duration = difftime(Sys.time(), t0, units = "secs"),
          model = scen@model@name, base = base@name)
  .step_done(verbose)
  if (verbose) {
    .say_done(paste0("Scenario '", scen@name, "'"),
              paste0("derived from '", base@name, "'"), t0 = t0,
              # it is built in memory and put on disk by the caller when asked
              note = if (isTRUE(ondisk)) "on disk" else .mode_note(scen))
  }
  scen
}

# ---------------------------------------------------------------------------
# (was R/build-model.R, merged 2026-10-25)
# ---------------------------------------------------------------------------

# The model interpolate_model() builds from: the model as given, with every
# vintage/cluster group expanded into one object per cell, clustered commodities
# and weather split into one object per tier, and weather transforms
# materialized. A scenario keeps the model as given in `@model`; readers that
# need the built objects (verify_solution(), levcost(), check_levels(), the
# source-table recompute) take them from .scen_build_model().

#' Expand a model into the objects the interpolation pipeline reads
#' @param object a model.
#' @param prefix variant-name prefixes (`.variant_prefix(settings)`).
#' @return `list(model =, provenance =)`; `provenance` is `sets$variant`.
#' @keywords internal
#' @noRd
.build_model <- function(object, prefix, wyear = NULL, verbose = FALSE) {
  # one weather year of every weather table; first, so the variant, cluster
  # and transform passes below see tables without the `wyear` column
  object <- select_weather_years(object, wyear = wyear,
                                 verbose = isTRUE(verbose) && isVerbose(2))
  # one ordinary object per (vintage, cluster) cell of every variant-capable
  # process; the link back to the base object is the provenance
  .step(verbose, "expanding vintage/cluster variants")
  tv <- expand_variants(object, prefix = prefix, verbose = verbose)
  object <- tv$model
  .assert_variants_expanded(object)
  # a storage part whose stock a FIXED ratio determines gets it filled in here,
  # before any map is built: `mStorageInpCap` takes `pStorageInpStock` as a
  # source, so a derived charger stock is what brings the charger part into
  # being. An undeclared counterpart would otherwise read as a hard zero and,
  # through the ratio, pin the DECLARED part to zero as well.
  .step(verbose, "deriving storage part stock from fixed ratios")
  object <- .derive_storage_part_stock(object, verbose = verbose)
  # a commodity declaring `@cluster` becomes one commodity per tier, and the
  # references from clustered processes are repointed
  .step(verbose, "materializing commodity clusters")
  detail <- isTRUE(verbose) && isVerbose(2)
  object <- materialize_commodity_clusters(object, verbose = detail,
                                           prefix = prefix)
  # one weather object per tier a process references; before the transforms,
  # so a transform derives from the tier's series
  .step(verbose, "materializing weather clusters")
  object <- materialize_weather_clusters(object, verbose = detail,
                                         prefix = prefix)
  # one derived weather object per (weather, transform) link
  .step(verbose, "materializing weather transforms")
  object <- materialize_weather_transforms(object, verbose = detail)
  object@misc$built <- TRUE
  list(model = object, provenance = tv$provenance)
}

# the last built model, keyed by the scenario it was built for
.scen_model_cache <- new.env(parent = emptyenv())

#' The built model of a scenario
#'
#' Rebuilds, once per scenario, the objects interpolate_model() built from
#' `scen@model`: the spatial cut (when the scenario samples regions),
#' .build_model(), and the Kirchhoff cycle constraints (when interpolated with
#' `kvl = TRUE`).
#' @keywords internal
#' @noRd
.scen_build_model <- function(scen, verbose = FALSE) {
  m <- scen@model
  # a scenario interpolated before the model was kept as given carries the
  # built objects already, and so does one still being interpolated
  if (!methods::is(m, "model") || is.null(scen@misc$model_id) ||
      isTRUE(m@misc$built)) {
    return(m)
  }
  key <- rlang::hash(list(scen@name, scen@path, scen@misc$model_id,
                          scen@misc$added, scen@misc$spatial$regions,
                          lapply(m@data, function(r) names(r@data))))
  hit <- .scen_model_cache$entry
  if (!is.null(hit) && identical(hit$key, key)) return(hit$model)
  m <- .deep_mem(m)
  sp <- scen@misc$spatial
  if (!is.null(sp)) {
    # interpolate_model() cuts the model before the scenario's own
    # repositories join it
    added <- intersect(as.character(scen@misc$added), names(m@data))
    own <- m@data[added]
    m@data <- m@data[setdiff(names(m@data), added)]
    m <- subset_model_regions(m, region = sp$regions,
                              boundary_prices = sp$boundary_prices,
                              split_weight = sp$split_weight,
                              keep = sp$keep, drop = sp$drop,
                              verbose = FALSE)
    for (r in own) m <- add(m, r)
  }
  # ... and the currency normalisation, for the same reason: `scen@model` is
  # the model as authored, so a copy rebuilt from it has to be converted again
  # or it disagrees with the scenario's own tables. `levcost()` reads this copy.
  m <- .currency_reapply(m, scen@misc$currency)
  b <- .build_model(m, prefix = .variant_prefix(scen@settings),
                    wyear = if (length(.wyear(scen))) .wyear(scen),
                    verbose = verbose)
  out <- b$model
  if (isTRUE(scen@misc$kvl)) {
    cns <- .kvl_build(out, prov = b$provenance, settings = scen@settings,
                      verbose = FALSE)
    if (length(cns)) {
      out <- add(out, do.call(newRepository,
                              c(list("kvl_cycles"), unname(cns))))
    }
    out@misc$built <- TRUE
  }
  .scen_model_cache$entry <- list(key = key, model = out)
  out
}

# -- phase B: new processes and commodities on a base -------------------------

# Names of the objects whose interpolated rows a base already holds: the
# expanded names of its sets, levies excluded (they are re-read).
.reuse_object_names <- function(base) {
  sets <- base@modInp@sets
  keep <- c("comm", "tech", "stg", "trade", "sup", "dem", "imp", "expp",
            "weather", "group")
  nm <- unlist(lapply(keep, function(k) as.character(sets[[k]])))
  unique(nm[!is.na(nm)])
}

# numpar/bounds parameters holding rows.
.filled_params <- function(scen) {
  nm <- names(scen@modInp@parameters)
  nm[vapply(scen@modInp@parameters, function(p) {
    as.character(p@type) %in% c("numpar", "bounds") && NROW(get_data_slot(p)) > 0
  }, logical(1))]
}

# Append a base's per-object rows to a scenario under interpolation, unfolded
# where the base was folded (the pipeline folds once, at the end).
# The pre-drop domain of the storage part parameters decides which parts a
# storage has, so it travels with the base's rows: without it the base's
# storages lose every part declared only by a scaling or default-valued column.
.reuse_part_domain <- function(scen, base) {
  bd <- base@misc$.part_domain
  if (!is.list(bd) || !length(bd)) return(scen)
  cur <- scen@misc$.part_domain
  if (!is.list(cur)) cur <- list()
  for (n in names(bd)) {
    cur[[n]] <- dplyr::distinct(dplyr::bind_rows(bd[[n]], cur[[n]]))
  }
  scen@misc$.part_domain <- cur
  scen
}

.reuse_rows <- function(scen, base, exclude = character(), only = NULL) {
  # a sampled calendar or region set takes the base's rows of its members;
  # anything outside the base's sets cannot be taken from it
  ts <- as.character(scen@modInp@sets$timeslice)
  rg <- as.character(.known_regions(scen))
  miss <- c(setdiff(ts, as.character(base@modInp@sets$timeslice)),
            setdiff(rg, as.character(.known_regions(base))))
  if (length(miss)) {
    stop(errorCondition(paste0("'", miss[1], "' is not in the base"),
                        class = "energyRt_reuse_mismatch"))
  }
  keep <- list(timeslice = ts, timeslicep = ts, region = rg, regionp = rg,
               src = rg, dst = rg)
  # and the rows of objects the scenario still holds (a region sample cuts
  # the routes that leave it)
  for (k in c("tech", "stg", "trade", "sup", "dem", "imp", "expp", "comm",
              "weather", "group")) {
    m <- as.character(scen@modInp@sets[[k]])
    # an empty set keeps no row (an empty filter would keep them all)
    keep[[k]] <- if (length(m)) m else ""
  }
  # a key that keeps every member of the base filters nothing
  have <- list(timeslice = as.character(base@modInp@sets$timeslice),
               region = as.character(.known_regions(base)))
  have$timeslicep <- have$timeslice
  have$regionp <- have$src <- have$dst <- have$region
  for (k in setdiff(names(keep), names(have))) {
    have[[k]] <- as.character(base@modInp@sets[[k]])
  }
  for (k in names(keep)) {
    if (all(stats::na.omit(have[[k]]) %in% keep[[k]])) keep[[k]] <- NULL
  }
  pn_all <- names(base@modInp@parameters)
  pn_all <- if (is.null(only)) setdiff(pn_all, exclude) else intersect(pn_all, only)
  folded <- length(base@status$folded %||% character()) > 0
  for (pn in pn_all) {
    bp <- base@modInp@parameters[[pn]]
    p <- scen@modInp@parameters[[pn]]
    if (is.null(p)) next
    # maps the per-object step writes itself join as a union
    if (pn %in% .constraint_maps_built_elsewhere) {
      bd <- as.data.frame(get_data_slot(bp))
      if (length(keep)) bd <- .en_apply_filter(bd, keep, keep_na = TRUE)
      d <- dplyr::distinct(dplyr::bind_rows(as.data.frame(get_data_slot(p)), bd))
      p@data <- .empty_param_data(p)
      scen@modInp@parameters[[pn]] <- d2p(p, d[, colnames(p@data), drop = FALSE], NULL)
      next
    }
    if (!(as.character(bp@type) %in% c("numpar", "bounds"))) next
    if (grepl("^p(Cns|Costs)", pn)) next
    d <- if (folded) {
      unfold_scenario_parameter(base, bp, dims = c(.foldable_dims, "vintage"))
    } else {
      get_data_slot(bp)
    }
    if (!NROW(d)) next
    d <- as.data.frame(d)
    if (length(keep)) {
      d <- .en_apply_filter(d, keep, keep_na = TRUE)
      if (!NROW(d)) next
    }
    d <- d[, colnames(p@data), drop = FALSE]
    scen@modInp@parameters[[pn]] <- d2p(p, d, NULL)
  }
  scen
}

# -- the maps of new processes on a base ----------------------------------------
# A map keyed by a process holds one block of rows per process, built from that
# process's own tables and the commodity-region closure. When the closure is
# the base's, the base's blocks stand and only the new processes' are built.
# Off by default (`options(energyRt.base_maps = TRUE)`): the maps the base
# keeps as rules are rebuilt in full anyway, and on a one-country full-year
# model the reuse does not pay for the cut of the tables.

.b2_proc_dims <- c("tech", "stg", "sup", "trade", "imp", "expp", "dem")

# The new processes by class, or NULL when the base's maps cannot be reused:
# a folded base, a sample, or another closure.
.b2_start <- function(scen, base) {
  if (!isTRUE(options::opt("base_maps"))) return(NULL)
  if (length(base@status$folded %||% character())) return(NULL)
  if (!setequal(as.character(scen@modInp@sets$timeslice),
                as.character(base@modInp@sets$timeslice)) ||
      !setequal(as.character(.known_regions(scen)),
                as.character(.known_regions(base)))) {
    return(NULL)
  }
  cr <- function(x) {
    d <- data.table::as.data.table(get_data_slot(x@modInp@parameters$mCommReg))
    unique(d[, c("comm", "region"), with = FALSE])
  }
  if (!isTRUE(data.table::fsetequal(cr(scen), cr(base)))) return(NULL)
  new <- lapply(.b2_proc_dims, function(k) {
    setdiff(as.character(scen@modInp@sets[[k]]), as.character(base@modInp@sets[[k]]))
  })
  names(new) <- .b2_proc_dims
  gone <- unlist(lapply(.b2_proc_dims, function(k) {
    setdiff(as.character(base@modInp@sets[[k]]), as.character(scen@modInp@sets[[k]]))
  }))
  if (length(gone)) return(NULL)
  list(new = new)
}

# The maps a recipe's builders write: the filter builders also write the value
# and constraint maps that share their derivation.
.b2_recipe_maps <- function(recipe) {
  nms <- mappings_by_recipe(load_mapping_spec())[[recipe]]
  switch(recipe,
    value = setdiff(nms, .value_maps_built_in_filter),
    filter = union(nms, c(.value_maps_built_in_filter,
                          .constraint_maps_built_in_filter)),
    constraint = setdiff(nms, .constraint_maps_built_in_filter),
    nms)
}

# Maps one builder writes together: reused together or built together.
.b2_groups <- list(c("meqTechAfLo", "meqTechAfUp", "meqTechAfFx"))

# The maps of a recipe keyed by a process whose base table can be reused.
.b2_proc_maps <- function(base, recipe) {
  spec <- load_mapping_spec()
  nms <- .b2_recipe_maps(recipe)
  ok <- function(m) {
    bp <- base@modInp@parameters[[m]]
    !is.null(bp) && is.null(bp@misc$rule) &&
      any(spec[[m]]$dims %in% .b2_proc_dims) &&
      !(m %in% .constraint_maps_built_elsewhere)
  }
  pm <- nms[vapply(nms, ok, logical(1))]
  for (g in .b2_groups) {
    if (any(g %in% pm) && !all(vapply(g, ok, logical(1)))) pm <- setdiff(pm, g)
  }
  pm
}

# The scenario cut to the new processes: every table keyed by a process keeps
# their rows only.
.b2_sandbox <- function(scen, new) {
  keep <- lapply(new, function(v) if (length(v)) v else "")
  for (k in names(keep)) scen@modInp@sets[[k]] <- new[[k]]
  for (pn in names(scen@modInp@parameters)) {
    p <- scen@modInp@parameters[[pn]]
    by <- intersect(names(keep), colnames(p@data))
    if (!length(by)) next
    d <- get_data_slot(p)
    if (!NROW(d)) next
    d <- .en_apply_filter(as.data.frame(d), keep[by], keep_na = TRUE)
    p@data <- .empty_param_data(p)
    scen@modInp@parameters[[pn]] <- if (NROW(d)) {
      d2p(p, d[, colnames(p@data), drop = FALSE], NULL)
    } else {
      p
    }
  }
  scen
}

# One recipe on a base: the base's blocks plus the new processes', and the maps
# not keyed by a process in full. `options(energyRt.base_maps_verify = TRUE)`
# also builds the recipe in full and stops on a difference.
.b2_build <- function(scen, base, b2, recipe, fmp) {
  pm <- .b2_proc_maps(base, recipe)
  full <- if (isTRUE(options::opt("base_maps_verify"))) {
    build_mappings(scen, fmp = fmp, recipes = recipe)
  }
  if (length(pm)) {
    # the sandbox builds every map of the recipe keyed by a process, the ones
    # the base keeps as rules too: the others are built from them
    spec <- load_mapping_spec()
    sm <- Filter(function(m) any(spec[[m]]$dims %in% .b2_proc_dims),
                 .b2_recipe_maps(recipe))
    sb <- build_mappings(.b2_sandbox(scen, b2$new), fmp = fmp, recipes = recipe,
                         maps = sm)
    for (m in pm) {
      p <- scen@modInp@parameters[[m]]
      cols <- colnames(p@data)
      d <- data.table::rbindlist(list(
        data.table::as.data.table(get_data_slot(base@modInp@parameters[[m]]))[, cols, with = FALSE],
        data.table::as.data.table(get_data_slot(sb@modInp@parameters[[m]]))[, cols, with = FALSE]),
        use.names = TRUE)
      d <- unique(d)
      p@data <- .empty_param_data(p)
      scen@modInp@parameters[[m]] <- if (nrow(d)) d2p(p, as.data.frame(d), NULL) else p
    }
  }
  rest <- setdiff(.b2_recipe_maps(recipe), pm)
  if (length(rest)) scen <- build_mappings(scen, fmp = fmp, recipes = recipe, maps = rest)
  if (!is.null(full)) .b2_verify(scen, full, .b2_recipe_maps(recipe))
  scen
}

.b2_verify <- function(scen, full, maps) {
  bad <- character()
  for (m in maps) {
    a <- scen@modInp@parameters[[m]]
    b <- full@modInp@parameters[[m]]
    if (is.null(a) || is.null(b)) next
    da <- unique(data.table::as.data.table(get_data_slot(a)))
    db <- unique(data.table::as.data.table(get_data_slot(b)))
    if (nrow(da) != nrow(db) ||
        (nrow(da) && !isTRUE(data.table::fsetequal(da, db[, colnames(da), with = FALSE])))) {
      bad <- c(bad, sprintf("%s (%d vs %d rows)", m, nrow(da), nrow(db)))
    }
  }
  if (length(bad)) {
    stop("base maps differ from a full build: ", paste(bad, collapse = ", "),
         call. = FALSE)
  }
  invisible(TRUE)
}

# The base's model as given plus the new objects, through the whole pipeline
# with the base's settings; the per-object work is skipped for the objects the
# base holds.
.interpolate_on_base <- function(base, name, args, validate, verbose,
                                 boundary_prices = NULL) {
  st <- base@status
  .step(verbose, paste0("base '", base@name, "': interpolating again, ",
                               "reusing its per-object tables"))
  # This re-enters interpolate_model(), where `base` is no longer in scope, so
  # `base_year_scenario` would default to NULL and the base year would be
  # solved WITH the projection -- a derived scenario silently treated
  # differently from the base it derives from. The base already records how
  # its own base year was handled, so that decision is carried over rather
  # than re-made.
  .baseyear <- tryCatch(base@misc$base_year, error = function(e) NULL)
  baseyear_args <- if (is.null(.baseyear) || is.null(.baseyear$year)) {
    list()
  } else if (identical(.baseyear$mode, "separate")) {
    # The source the base split against, by name, which survives the
    # re-entry. With none recorded the base itself is handed over: what
    # matters is that the horizon splits the same way, and any carry then
    # resolves through the base's own link.
    .src <- .baseyear_link_spec(.baseyear, run = FALSE)
    list(base_year_scenario = if (nzchar(.src)) .src else base)
  } else {
    # solved together: `base` being absent already selects that mode, so only
    # the capacity treatment needs restating
    list(base_year_capacity = .baseyear$capacity %||% "fixed",
         base_year_relax = .baseyear$relax %||% character())
  }
  scen <- tryCatch(do.call(interpolate_model, c(
    list(base@model, base@settings), args, baseyear_args,
    list(name = name, fold = as.character(st$folded %||% character()),
         sparse = TRUE, prune = isTRUE(st$pruned),
         kvl = isTRUE(base@misc$kvl),
         parent_levels = st$parent_levels %||% FALSE,
         group_sets = base@misc$group_sets %||% FALSE,
         boundary_prices = boundary_prices,
         validate = validate, verbose = verbose, .reuse = base))),
    energyRt_reuse_mismatch = function(e) {
      .say("base = '", base@name, "': ", conditionMessage(e),
              "; interpolating in full.")
      NULL
    })
  if (is.null(scen)) return(NULL)
  # the sample a saved scenario's references filter the base's tables to
  smp <- list()
  ts <- as.character(scen@modInp@sets$timeslice)
  if (!setequal(ts, as.character(base@modInp@sets$timeslice))) smp$timeslice <- ts
  rg <- as.character(.known_regions(scen))
  if (!setequal(rg, as.character(.known_regions(base)))) smp$region <- rg
  scen@misc$sample <- if (length(smp)) smp else NULL
  scen@misc$added <- unique(c(base@misc$added, scen@misc$added))
  scen@misc$model_id <- base@misc$model_id
  scen@misc$base <- list(name = base@name, path = base@path %||% "",
                         model = base@misc$model_id)
  scen
}
