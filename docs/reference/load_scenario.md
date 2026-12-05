# Load scenario (in progress)

`load_scenario()` reads one saved scenario from disk and returns it. The
scenario is given by its registered name or by the path of its folder,
which may lie outside the project, and `model =` opens it with another
model. Every call reads the disk.
[`getScenario()`](https://energyRt.org/reference/accessors.md) is the
name-first companion inside a project: it keeps the object for the
session, reloads it when the scenario was saved again, and activates a
run with `run =`.

The batch companion of `load_scenario()`: resolves scenario NAMES
through the project registry (all registered scenarios by default) and
loads each as a thin on-disk scenario object. The result — a named list,
or a filled environment — feeds
[`getData()`](https://energyRt.org/reference/getData.md) directly:
`getData(load_scenarios(), name = "vTechOut", merge = TRUE)`.

A registered scenario whose folder is gone is skipped with a warning
(run [`refresh_registry()`](https://energyRt.org/reference/registry.md)
to drop the stale row).

## Usage

``` r
load_scenario(
  path,
  name = NULL,
  env = NULL,
  overwrite = FALSE,
  ignore_errors = FALSE,
  verbose = isVerbose(),
  model = NULL,
  project = NULL
)

load_scenarios(names = NULL, run = NULL, env = NULL, verbose = isVerbose())
```

## Arguments

- path:

  character. The registered name of a scenario, or the path of a
  scenario directory written by
  [`save_scenario()`](https://energyRt.org/reference/save_scenario.md).

- name:

  character. With `env`, the name to assign the loaded scenario under.
  By default, the name is taken from the loaded scenario object; when
  `env` already holds a scenario of that name loaded from another
  folder, the new one is kept beside it under a numbered key (`REF_2`),
  with a message.

- env:

  `NULL` (default), or an environment to assign the loaded scenario into
  as well. For `load_scenarios()`: the environment to assign the
  scenarios into, or `NULL` (default) to return them as a named list.

- overwrite:

  logical. With `env`, overwrite a scenario of the same name already
  there.

- ignore_errors:

  logical. Ignore load errors and continue execution. This option is
  useful when some data is missing or corrupted.

- verbose:

  logical.

- model:

  `NULL` (default) or the model to open the scenario with: a model
  object, the name of a model in the model store (`"name"`, or
  `"name@hash8"` for one version), or a model store directory, as
  [`load_model()`](https://energyRt.org/reference/model_store.md) takes
  them. It replaces the recorded model in the returned object – the
  referenced one, which is then not looked up, or the embedded copy –
  and nothing on disk is changed. One message names both models when
  their identity differs.
  [`relink_scenario()`](https://energyRt.org/reference/relink_scenario.md)
  rewrites the saved reference instead.

- project:

  character, the name of a project next to the open one (see
  [`list_projects()`](https://energyRt.org/reference/sibling_projects.md))
  to take a scenario named in `path` from. The same as
  `"project::scenario"`.

- names:

  character, scenario names to load; `NULL` (default) = every scenario
  in the registry.

- run:

  character, optional run id to activate in each loaded scenario via
  [`read_solution()`](https://energyRt.org/reference/read.md) (scenarios
  without that run keep their default, with a warning).

## Value

`load_scenario()`: the scenario; invisibly when `env` is given. `FALSE`,
invisibly, when the load failed and `ignore_errors = TRUE`.

`load_scenarios()`: a named list of scenarios, or (with `env=`) the
loaded names, invisibly.

## Slots stay on disk

A loaded scenario keeps its data-frame slots in the Arrow store rather
than in memory, so reading one directly — `obj@demand`, `obj@capacity` —
returns an **empty frame** rather than the data, and
[`isInMemory()`](https://energyRt.org/reference/isInMemory.md) is
`FALSE`. [`getData()`](https://energyRt.org/reference/getData.md) goes
through the lazy store and is unaffected, so it is the route to use;
[`findData()`](https://energyRt.org/reference/findData.md) and
[`get_variable()`](https://energyRt.org/reference/get_variable.md)
likewise. This bites report and plotting code written against an
in-memory model, where the symptom is an empty table rather than an
error.

## See also

[`getScenario()`](https://energyRt.org/reference/accessors.md);
[`relink_scenario()`](https://energyRt.org/reference/relink_scenario.md)
to repair the model reference of a saved scenario,
[`check_scenario_models()`](https://energyRt.org/reference/check_scenario_models.md)
to list the references that no longer resolve.

## Examples

``` r
if (FALSE) { # \dontrun{
scen <- load_scenario("REF")
scen <- load_scenario("scenarios/REF")

# the model it references is gone from the store: open it with another
scen <- load_scenario("scenarios/REF", model = "REF_MODEL")
} # }
```
