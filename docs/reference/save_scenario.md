# Save scenario object on disk in parquet format using `arrow` package.

Save scenario object on disk in parquet format using `arrow` package.

## Usage

``` r
save_scenario(
  object,
  path = object@path,
  embed_model = NULL,
  embed_datasets = NULL,
  mode = NULL,
  format = get_storage_format(),
  overwrite = TRUE,
  clean_start = FALSE,
  write_log = TRUE,
  verbose = isVerbose(),
  thin = FALSE
)
```

## Arguments

- object:

  scenario object.

- path:

  character. Path to scenario directory.

- embed_model:

  `NULL` (default: by `mode`), `TRUE`, or `FALSE`. Controls whether the
  model is embedded in the saved scenario or referenced from the model
  store (see
  [`save_model()`](https://energyRt.org/reference/model_store.md)).
  `NULL`: reference a sealed version holding the model's exact content,
  embed otherwise. `TRUE`: always embed (self-contained folder).
  `FALSE`: require a sealed version, error otherwise. A referenced save
  stores only `{name, hash, path}` and is recorded on the sealed version
  ([`list_dependents()`](https://energyRt.org/reference/list_dependents.md));
  [`load_scenario()`](https://energyRt.org/reference/load_scenario.md)
  resolves it back.

- embed_datasets:

  the same choice for the big data tables and maps — the geoscale on
  `@settings` and, when the model is embedded, its geoscale and its
  repositories' weather/demand tables (see
  [`save_dataset()`](https://energyRt.org/reference/dataset_store.md)).
  `NULL` (default) references whatever identical content is already in
  the dataset store; `TRUE` always embeds; `FALSE` requires a store hit.

- mode:

  `"ref"` or `"full"`; defaults to
  `getOption("energyRt.save_mode", "ref")`. `"ref"` references the model
  when its exact content is a SEALED version in the model store
  ([`seal_model()`](https://energyRt.org/reference/seal.md)) and copies
  it in otherwise; `"full"` copies the model and the datasets in (a
  self-contained folder). An explicit `embed_model` / `embed_datasets`
  overrides the mode for its level.

- format:

  the storage format: `"arrow"` (IPC; `"feather"` and `"ipc"` mean the
  same), `"parquet"` or `"csv"`. Defaults to
  [`get_storage_format()`](https://energyRt.org/reference/storage_format.md).

- overwrite:

  logical. Overwrite existing scenario directory.

- clean_start:

  logical. Clean scenario directory before saving.

- write_log:

  logical. Write (update) logfile.

- verbose:

  logical. Print messages.

- thin:

  logical. `TRUE` returns the scenario with the tables it wrote emptied,
  which is what [`to_disk()`](https://energyRt.org/reference/to_disk.md)
  does.

## Value

the scenario, invisibly.

## Details

Saving writes a copy and does not change where the scenario keeps its
tables: one held in memory comes back in memory, one on disk stays on
disk. [`to_disk()`](https://energyRt.org/reference/to_disk.md) and
[`to_memory()`](https://energyRt.org/reference/to_disk.md) move a
scenario between the two.

For a scenario held in memory this is the only writer of a run's
`modOut/` store: without a save its solution does not survive the
session. The store is written for the ACTIVE run — whichever `@misc$run`
names — so saving while one run is active does not persist another's
solution.
[`import_solution()`](https://energyRt.org/reference/import_solution.md)
does the read and the save in one call. A scenario on disk is recorded
by every stage, and saving it is a checkpoint.

## Examples

``` r
if (FALSE) { # \dontrun{
scen_REF@path # check the scenarion directory
scen_REF <- save_scenario(scen_REF) # saving in the default directory
} # }
```
