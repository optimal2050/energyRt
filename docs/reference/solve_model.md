# Solve a model or an interpolated scenario

`solve_model()` interpolates a model with
[`interpolate_model()`](https://energyRt.org/reference/interpolate_model.md)
and solves it (an already-interpolated scenario passed to it is solved
as-is; an un-interpolated one is interpolated first). `solve_scenario()`
solves a scenario that was already interpolated with
[`interpolate_model()`](https://energyRt.org/reference/interpolate_model.md)
and errors otherwise. Both reuse the write / run / read framework
(`.executeScenario()`); all solver backends (GLPK/GMPL, GAMS, Pyomo,
JuMP, and the `mm` matrix route) work unchanged.

## Usage

``` r
solve_model(
  object,
  name = NULL,
  solver = NULL,
  ondisk = NULL,
  fold = FALSE,
  invisible = NULL,
  ...
)

solve_scenario(
  object,
  name = object@name,
  solver = NULL,
  solver.dir = NULL,
  transient = FALSE,
  force = FALSE,
  kvl = NULL,
  variant = NULL,
  wait = TRUE,
  invisible = FALSE,
  log = NULL,
  round = FALSE,
  round_tol = NULL,
  ...,
  tmp.dir = NULL,
  tmp.del = NULL,
  exclude = NULL,
  duals = NULL,
  continue = FALSE
)

# S4 method for class 'model,character'
solve(a, b, ...)
```

## Arguments

- object:

  a model object (`solve_model()`) or an interpolated scenario object
  (`solve_scenario()`).

- name:

  character name of the scenario to create / return.

- solver:

  a character or list with solver settings. When `NULL`, the scenario's
  own solver settings or
  [`get_default_solver()`](https://energyRt.org/reference/default_solver.md)
  are used.

- ondisk, fold:

  passed to
  [`interpolate_model()`](https://energyRt.org/reference/interpolate_model.md).
  `ondisk = NULL` takes the `ondisk` option; `fold = FALSE` keeps the
  parameters unfolded.

- invisible:

  logical; whether the launched solver is kept from having a console of
  its own. `FALSE` (the default of `solve_scenario()`) lets it show one,
  `TRUE` hides it, and `NULL` (the default of `solve_model()`) takes the
  solver preset's own `$invisible`, and `TRUE` when it sets none. It is
  independent of `wait`: on Windows a detached solver's console is how
  the run is watched, so `wait = FALSE, invisible = FALSE` is the
  combination that shows its progress. In an interactive session that
  window stays open after the solver ends, to be read and closed by
  hand.

- ...:

  for `solve_model()`, arguments are routed to
  [`interpolate_model()`](https://energyRt.org/reference/interpolate_model.md)
  (settings / calendar / horizon / model data) or to the solver run
  (`solver.dir`, `transient`, `force`, `read.solution`, `wait`,
  `verbose`, `run`, `run.conflict`, `n.threads`, ...). For
  `solve_scenario()`, arguments are passed to `.executeScenario()`. Set
  `verbose = FALSE` for a quiet run: it silences both the progress
  messages and the solver's own console output.

  `run` doubles as the run label: `TRUE`/`FALSE` keeps its historical
  meaning (run the solver or only write the script), while a character
  value names the run — the solve lands in `<scenario>/runs/<run>/` (or
  `runs/<variant>/<run>/` for an own-problem variant) with a `run.yml`
  provenance record (default label: the solver directory name, e.g.
  `"glpk"`). `run.conflict` controls an existing recorded run under the
  same label: `"overwrite"` (default), `"suffix"` (append `-2`, `-3`,
  ...), `"error"`. See
  [`scenario_runs()`](https://energyRt.org/reference/scenario_runs.md)
  to list runs and
  [`read_solution()`](https://energyRt.org/reference/read.md) to switch
  between them.

- solver.dir:

  character, an EXTERNAL solver working directory. When set, the solve
  runs there verbatim and records no run; the default (`NULL`) solves
  into the scenario's own run directory `runs/[<variant>/]<label>/`.

- transient:

  logical, use a throwaway timestamp directory deleted after the run (no
  run record).

- force:

  logical, re-solve a scenario already solved to optimal; and claim a
  run whose `running` record this session cannot verify – a detached
  solve it cannot see, a record from another machine, one written before
  process ids were kept. It does NOT claim a run whose process is alive
  on this host: that solver is still writing the directory, so solve
  into another run (`run = "<label>"`) or wait for it. In
  `solve_model()` on an interpolated scenario, `force = TRUE` also
  interpolates it again from its own model and settings; without it the
  scenario goes to `solve_scenario()` as it is.

- kvl:

  logical or `NULL`; what the caller expects of Kirchhoff's voltage law.
  It GUARDS rather than builds – the cycle constraints are baked in at
  interpolation time, so this is the last chance to notice that a solve
  is about to differ from what was asked for. `NULL` reports what the
  scenario actually carries.

- variant:

  character (`solve_scenario()` only): declare the scenario's
  interpolated problem an OWN-PROBLEM VARIANT of this name. Its solves
  land in `runs/<variant>/<solve>/`, and
  [`save_scenario()`](https://energyRt.org/reference/save_scenario.md)
  stores the variant's problem (`modInp`, settings snapshot,
  `variant.yml`) under `runs/<variant>/` — once, shared by all its
  solves — leaving the scenario-level (base) problem untouched. Switch
  between problems with
  [`read_solution()`](https://energyRt.org/reference/read.md)
  (`run = "<variant>/<solve>"` vs `run = "<solve>"`).

- wait:

  logical. `TRUE` (default) blocks until the solver exits. `FALSE`
  launches it detached and returns at once, leaving the run record at
  `status: "running"` for the solver's process to close; collect the
  result later with
  [`read_solution()`](https://energyRt.org/reference/read.md)
  (`save = TRUE` to keep it). Detached solving works for the backends
  that launch a solver process – GLPK, GAMS, Pyomo and JuMP – and is
  refused together with `read.solution = TRUE`, `transient = TRUE` or an
  external `solver.dir`, none of which can be honoured once the call
  returns before the solve does.

- log:

  where the solver's own log is kept, beside the run record: `TRUE` (the
  default) writes `solver.log`, a string names the file instead, and
  `FALSE` asks the backend not to log. `NULL` takes the solver preset's
  own `$log` and `TRUE` when it sets none. The solver is asked to log
  natively rather than having its console redirected, so the log and a
  visible console are not alternatives.

- round:

  clean the values on the way out: `FALSE` (default) writes them as they
  are, `TRUE` snaps every value whose magnitude is below `round_tol` to
  exactly `0`, and a number additionally rounds to that many digits. It
  runs on the scenario the writers are about to read, so a model already
  built – or stored on disk, which
  [`round_scenario()`](https://energyRt.org/reference/round-scenario.md)
  declines – is cleaned without rebuilding it. Off by default because it
  changes values;
  [`validate_scenario_parameters()`](https://energyRt.org/reference/validate_scenario_parameters.md)
  reports a tiny value rather than editing it.

- round_tol:

  the magnitude below which `round` snaps a value to zero; `NULL` takes
  `getOption("energyRt.tiny_value_tol")`, 1e-12.

- tmp.dir, tmp.del:

  deprecated aliases of `solver.dir` / `transient`.

- exclude:

  limits to leave out of the written model: `"cumulative"` (supply
  reserves and the cumulative import and export limits), constraint
  names among `eqSupReserveUp`, `eqSupReserveLo`, `eqSupReserveFx`,
  `eqImportRowResUp`, `eqExportRowResUp`, or the names of the scenario's
  custom constraints (see
  [`newConstraint()`](https://energyRt.org/reference/newConstraint.md)).
  Excluding one side of a reserve also excludes a fixed reserve. The
  scenario and its limits are not changed: the rows are not written, the
  run records what was excluded, and
  [`verify_solution()`](https://energyRt.org/reference/verify_solution.md)
  reports each excluded limit the solution exceeds (check
  `excluded_limits`). A solver preset may carry `exclude` too.

- duals:

  the duals to keep from the solve: `NULL` (default) takes the solver
  preset's `duals`, and `TRUE` when the preset has none; `TRUE` the dual
  of every constraint and the reduced cost of every variable the solver
  returns; `FALSE` none; or a character vector of constraint names
  (`"eqBal"`, the name of a custom constraint), with which the reduced
  costs are kept too. They are stored in `modOut@duals` and read with
  [`getData()`](https://energyRt.org/reference/getData.md): a constraint
  by its name, a variable with `duals = TRUE`. On the matrix route
  (`mm_*` presets) a constraint named here is not substituted. A row the
  matrix writer turns into a bound on a variable gets its dual from that
  variable's reduced cost (marked `decoded`); a row it removes returns
  none. The solve reports which constraints came back without one, and a
  preset with `presolve = FALSE` writes every row. The GLPK, JuMP and
  Pyomo routes return the duals of every row; a GAMS run returns them
  with GDX output (`gams_gdx_*` presets). A solver preset may carry
  `duals` too.

- continue:

  logical, for a run solved on a solve service: go on from the job the
  service ran for it instead of writing and sending the matrix again. A
  job that stopped at its time limit runs its next round from where it
  stopped; one that finished with its solver state kept (`keep_state` on
  the preset) is followed by a job that starts from that solved point;
  any other is run once more from the start. The solver settings are the
  first job's; the preset's GPU and time limit apply. The new solution
  replaces the run's. A run with no such job is refused. See
  [`mm_run()`](https://energyRt.org/reference/mm_run.md).

- a, b:

  the [`solve()`](https://rdrr.io/r/base/solve.html) S4 signature: `a`
  the model, `b` the scenario name.

## Value

a scenario object with the solution.

## See also

[`interpolate_model()`](https://energyRt.org/reference/interpolate_model.md),
[`read_solution()`](https://energyRt.org/reference/read.md)

Other solving:
[`check_convergence()`](https://energyRt.org/reference/check_convergence.md),
[`commodity_balance()`](https://energyRt.org/reference/commodity_balance.md),
[`dual_price()`](https://energyRt.org/reference/dual_price.md),
[`energy_balance()`](https://energyRt.org/reference/energy_balance.md),
[`mm_run()`](https://energyRt.org/reference/mm_run.md),
[`read_solution()`](https://energyRt.org/reference/read.md),
[`solve_by_region()`](https://energyRt.org/reference/solve_by_region.md),
[`solve_by_sample()`](https://energyRt.org/reference/solve_by_sample.md),
[`solve_guided()`](https://energyRt.org/reference/solve_guided.md),
[`solve_recursive()`](https://energyRt.org/reference/solve_recursive.md),
[`with_solver_log()`](https://energyRt.org/reference/with_solver_log.md),
[`write_model()`](https://energyRt.org/reference/write_model.md)

## Examples

``` r
if (FALSE) { # \dontrun{
open_project(tempdir())

topia_elc <- topia$modules$electricity
mod  <- newModel("TOPIA", data = topia_elc$repo,
                 calendar = topia$modules$calendars$d365_h24_1dps,
                 region = topia_elc$regions,
                 horizon = topia$modules$horizons$BY2025_50_by10,
                 discount = 0.05)
mod <- setGeoscale(mod, topia_elc$geoscale)
scen <- solve_model(mod, name = "REF", solver = solver_options$glpk)

sum(getData(scen, "vObjective", merge = TRUE)$value)

# or in two steps, which is what you want when the inputs need inspecting
# before the solver sees them
scen <- interpolate_model(mod, name = "BASE2")
scen <- solve_scenario(scen, solver = solver_options$glpk)
} # }
```
