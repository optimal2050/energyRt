# Verbosity and debug level

Test the current reporting level. `isVerbose()` gates user-facing
progress messages, `isDebug()` gates internal consistency warnings that
are silent in normal use. Set the levels with
`options(energyRt.verbose = )` / `options(energyRt.debug = )`, or
`set_option("verbose", )`.

Both accept a level (`0`, `1`, `2`, ...) or a logical, which is read as
`1`/`0`.

## Usage

``` r
isVerbose(level = 1)

isDebug(level = 1)
```

## Arguments

- level:

  numeric, the level to test against.

## Value

`TRUE` if the configured level is at or above `level`.

## Details

The pipeline verbs —
[`interpolate_model()`](https://energyRt.org/reference/interpolate_model.md),
[`write_model()`](https://energyRt.org/reference/write_model.md),
[`solve_scenario()`](https://energyRt.org/reference/solve_model.md),
[`read_solution()`](https://energyRt.org/reference/read.md),
[`save_scenario()`](https://energyRt.org/reference/save_scenario.md) —
take the same level as their `verbose` argument, and a call's level wins
while it runs:

- `0` (or `FALSE`) silent;

- `1` (or `TRUE`) one banner with the settings of the step, the stage in
  progress on a line that is rewritten in place, each backend's own
  summary, the solver's verdict and objective;

- `2` a line per stage with its time, and per-object and per-parameter
  detail: the backend scripts' own narration (one line per parameter in
  Julia, per equation in Pyomo), the matrix build block by block, the
  import's per-symbol accounting.

A bare `TRUE` never lowers a level already set, so
`solve_model(verbose = 2)` stays at 2 through the steps it drives.

## See also

Other options:
[`en_config_path()`](https://energyRt.org/reference/en_config.md),
[`en_config_show()`](https://energyRt.org/reference/en_config_show.md),
[`get_default_solver()`](https://energyRt.org/reference/default_solver.md),
[`get_exchange_format()`](https://energyRt.org/reference/exchange_format.md),
[`get_project_root()`](https://energyRt.org/reference/project_root.md),
[`get_storage_format()`](https://energyRt.org/reference/storage_format.md),
[`set_log_file()`](https://energyRt.org/reference/log.md),
[`set_option()`](https://energyRt.org/reference/en_option.md),
[`set_path_builder()`](https://energyRt.org/reference/path_builders.md),
[`set_registry_file()`](https://energyRt.org/reference/registry_file.md),
[`set_reports_path()`](https://energyRt.org/reference/reports_path.md),
[`set_scenarios_path()`](https://energyRt.org/reference/scenarios_path.md),
[`set_solver_path()`](https://energyRt.org/reference/solver_path.md)

## Examples

``` r
isVerbose()
#> [1] TRUE
isDebug(2)
#> [1] FALSE
```
