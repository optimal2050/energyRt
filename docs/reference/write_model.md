# Write a scenario's model and data files for a solver

Emits the model in the backend's own language – a GAMS, MathProg, Pyomo
or JuMP script with its data files, or an MPS matrix for `lang = "mm"` –
and does not solve it. This is the WRITE stage of interpolate -\> write
-\> solve -\> read;
[`write()`](https://energyRt.org/reference/write-generic.md) is its
short form.

## Usage

``` r
write_model(
  object,
  solver.dir = NULL,
  solver = NULL,
  round = FALSE,
  round_tol = NULL,
  log = NULL,
  ...,
  exclude = NULL,
  overwrite = FALSE
)
```

## Arguments

- object:

  scenario object, must be interpolated

- solver.dir:

  character, an external directory to write into; default (`NULL`)
  writes into the run's directory under the scenario (`tmp.dir` is the
  deprecated alias).

- solver:

  list of character with solver specification.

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

- log:

  where the solver's own log is kept when the run is solved: `TRUE` (the
  default) names `solver.log` beside the run record, a string names the
  file instead, `FALSE` asks the backend not to log. The write stage is
  where it lands, because every backend but the matrix one is told to
  log on its command line or in its generated script.

- ...:

  additional solver parameters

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

- overwrite:

  logical. `FALSE` (default) skips the write when the run already holds
  this problem, written or solved (its recorded fingerprint matches);
  `TRUE` writes it again.

## Value

The scenario, with `@status$script` set and `@misc$run` naming the run
that was written.

## Details

The destination is the scenario's own run directory, named with
`run = "<label>"`, or an external directory with `solver.dir`. A run
written into the scenario is recorded with `status: "written"`, so
[`scenario_runs()`](https://energyRt.org/reference/scenario_runs.md)
lists it and
[`solve_scenario()`](https://energyRt.org/reference/solve_model.md) runs
it later without writing it again – provided the problem has not changed
since. Written again by `write_model()` it is skipped too: a run already
written, or solved, from the same problem keeps its files unless
`overwrite = TRUE`.

The parameter data is read through `get_data_slot()` by each backend's
writer, so an on-disk scenario (`interpolate_model(ondisk = TRUE)`) is
written from its store and the result does not depend on the storage
mode.

## See also

[`write()`](https://energyRt.org/reference/write-generic.md), the short
form;
[`solve_scenario()`](https://energyRt.org/reference/solve_model.md) to
run it; [`read_solution()`](https://energyRt.org/reference/read.md) to
read the solution back.

Other write scenario:
[`write()`](https://energyRt.org/reference/write-generic.md)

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
[`solve_model()`](https://energyRt.org/reference/solve_model.md),
[`solve_recursive()`](https://energyRt.org/reference/solve_recursive.md),
[`with_solver_log()`](https://energyRt.org/reference/with_solver_log.md)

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
scen_REF <- interpolate_model(mod, name = "REF")

# write the backend's model and data files without solving, to read them
# or to run the solver by hand
scen_REF <- write_model(scen_REF, solver = solver_options$glpk,
                         run = "glpk")

# ... solve it elsewhere, then read it back and keep it
scen_REF <- read_solution(scen_REF, run = "glpk", save = TRUE)
} # }
```
