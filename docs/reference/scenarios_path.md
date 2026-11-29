# Set or get the directory with scenarios

Set or get the directory with scenarios

## Usage

``` r
set_scenarios_path(path = NULL)

get_scenarios_path()
```

## Arguments

- path:

  character, path to the directory holding scenario folders.

## Value

`get_scenarios_path()` the path; `set_scenarios_path()` the previous
value, invisibly.

## See also

Other options:
[`en_config_path()`](https://energyRt.org/reference/en_config.md),
[`en_config_show()`](https://energyRt.org/reference/en_config_show.md),
[`get_default_solver()`](https://energyRt.org/reference/default_solver.md),
[`get_exchange_format()`](https://energyRt.org/reference/exchange_format.md),
[`get_project_root()`](https://energyRt.org/reference/project_root.md),
[`get_storage_format()`](https://energyRt.org/reference/storage_format.md),
[`isVerbose()`](https://energyRt.org/reference/isVerbose.md),
[`set_log_file()`](https://energyRt.org/reference/log.md),
[`set_option()`](https://energyRt.org/reference/en_option.md),
[`set_path_builder()`](https://energyRt.org/reference/path_builders.md),
[`set_registry_file()`](https://energyRt.org/reference/registry_file.md),
[`set_reports_path()`](https://energyRt.org/reference/reports_path.md),
[`set_solver_path()`](https://energyRt.org/reference/solver_path.md)

## Examples

``` r
get_scenarios_path()
#> [1] "C:/Users/admin/AppData/Local/Temp/RtmpCo8Cmm/energyRt/scenarios"
```
