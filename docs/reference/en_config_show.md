# Show the effective energyRt configuration

Prints every registered option with its current value and where that
value came from – an R option, an environment variable, a config file,
or the package default. This is the first thing to run when a solver is
not found.

## Usage

``` r
en_config_show()
```

## Value

a data frame with columns `option`, `value`, `source` and `origin`,
invisibly. `origin` names the environment variable or config file the
value came from, where applicable.

## See also

[`en_config_write()`](https://energyRt.org/reference/en_config.md) to
persist the current settings.

Other options:
[`en_config_path()`](https://energyRt.org/reference/en_config.md),
[`get_default_solver()`](https://energyRt.org/reference/default_solver.md),
[`get_exchange_format()`](https://energyRt.org/reference/exchange_format.md),
[`get_project_root()`](https://energyRt.org/reference/project_root.md),
[`get_save_format()`](https://energyRt.org/reference/save_format.md),
[`isVerbose()`](https://energyRt.org/reference/isVerbose.md),
[`set_log_file()`](https://energyRt.org/reference/log.md),
[`set_option()`](https://energyRt.org/reference/en_option.md),
[`set_path_builder()`](https://energyRt.org/reference/path_builders.md),
[`set_registry_file()`](https://energyRt.org/reference/registry_file.md),
[`set_reports_path()`](https://energyRt.org/reference/reports_path.md),
[`set_scenarios_path()`](https://energyRt.org/reference/scenarios_path.md),
[`set_solver_path()`](https://energyRt.org/reference/solver_path.md)

## Examples

``` r
if (interactive()) en_config_show()
```
