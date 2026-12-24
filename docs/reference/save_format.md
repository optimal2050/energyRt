# Format of saved tables

Getters / setters for the codec of the tables energyRt writes to disk: a
scenario's parameter and variable stores, and the model / repository /
dataset stores. The format is the default of `format =` in
[`save_scenario()`](https://energyRt.org/reference/save_scenario.md) and
the other `save_*()` functions, and applies to the tables a scenario
writes when it is kept on disk. `"arrow"` (Arrow IPC) and `"parquet"`
both compress and both support lazy, filtered reads through
`open_dataset()`; parquet is smaller, arrow reads faster. `"feather"`,
the former name of the IPC format, is still accepted and means
`"arrow"`. `"csv"` is uncompressed and loses column types on the round
trip.

The format is recorded in the store's manifest and is authoritative when
an existing store is rewritten, so changing this option never mixes
codecs inside one store. The stores of
[`save_model()`](https://energyRt.org/reference/model_store.md),
[`save_repository()`](https://energyRt.org/reference/repo_store.md) and
[`save_dataset()`](https://energyRt.org/reference/dataset_store.md)
follow it too: their content hash does not depend on the format.

For the files handed to a solver, see
[`get_exchange_format()`](https://energyRt.org/reference/exchange_format.md).

## Usage

``` r
get_save_format()

set_save_format(format = c("arrow", "parquet", "csv"))

get_save_compression()

set_save_compression(codec = c("zstd", "lz4", "uncompressed"))

get_save_compression_level()

set_save_compression_level(level = 15L)

get_save_dictionary()

set_save_dictionary(dictionary = TRUE)
```

## Arguments

- format:

  one of `"arrow"`, `"parquet"`, `"csv"` (`"feather"` is deprecated and
  means `"arrow"`).

- codec:

  compression codec, e.g. `"zstd"`, `"lz4"`, `"uncompressed"`.

- level:

  integer compression level (ZSTD: 1-22; ignored for lz4).

## Value

the option value (getters) or the previous value, invisibly (setters).

## See also

Other options:
[`en_config_path()`](https://energyRt.org/reference/en_config.md),
[`en_config_show()`](https://energyRt.org/reference/en_config_show.md),
[`get_default_solver()`](https://energyRt.org/reference/default_solver.md),
[`get_exchange_format()`](https://energyRt.org/reference/exchange_format.md),
[`get_project_root()`](https://energyRt.org/reference/project_root.md),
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
get_save_format()
#> [1] "arrow"
```
