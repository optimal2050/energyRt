# Write a scenario's model and data files for a solver

Emits the model in the backend's own language – a GAMS, MathProg, Pyomo
or JuMP script with its data files, or an MPS matrix for `lang = "mm"` –
and does not solve it. This is the WRITE stage of interpolate -\> write
-\> solve -\> read;
[`write()`](https://energyRt.org/reference/write-generic.md) is its
short form.

## Usage

``` r
write_model(object, solver.dir = NULL, solver = NULL, ...)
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

- ...:

  additional solver parameters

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
since.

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
scen_BASE <- interpolate_model(mod, name = "BASE")

# write the backend's model and data files without solving, to read them
# or to run the solver by hand
scen_BASE <- write_model(scen_BASE, solver = solver_options$glpk,
                         run = "glpk")

# ... solve it elsewhere, then read it back and keep it
scen_BASE <- read_solution(scen_BASE, run = "glpk", save = TRUE)
} # }
```
