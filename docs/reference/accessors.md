# Access registered scenarios, models, repositories, and datasets by name

The short, name-first accessors over the project stores (see the
scenario-management article). `getScenario("base")` resolves the name
through the registry (falling back to a scan of the scenarios store),
loads the thin on-disk scenario object, and CACHES it in the session
bank `.scen` — a second call is free, and a scenario re-saved on disk is
reloaded automatically (the cache is stamped with the folder manifest's
`updated` field).
[`getData()`](https://energyRt.org/reference/getData.md) accepts names
directly and uses this cache:
`getData(c("base", "policy"), name = "vTechOut", merge = TRUE)`.
[`load_scenario()`](https://energyRt.org/reference/load_scenario.md) is
the plain read beside it: it takes a name or a folder path, reads the
disk on every call and keeps nothing for the session.

`getModel()`, `getRepository()` and `getDataset()` are the typed
companions — thin wrappers over
[`load_model()`](https://energyRt.org/reference/model_store.md),
[`load_repository()`](https://energyRt.org/reference/repo_store.md) and
[`load_dataset()`](https://energyRt.org/reference/dataset_store.md) name
resolution (uncached).

`open_project(path)` anchors the whole session on one project folder:
the registry file, the scenarios/models/repositories/datasets store
roots, and the temporary tiers for derived artifacts (`reports/`,
`levcosts/`). Without it, everything resolves under a per-session
temporary directory (the option defaults). The folder must exist;
`create_project(path)` makes a new one – the folder, its store
sub-folders and an empty registry – and opens it. A folder that already
holds a project is opened as it is, with a warning.

## Usage

``` r
getScenario(name, ...)

# S3 method for class 'character'
getScenario(
  name,
  registry = NULL,
  run = NULL,
  refresh = FALSE,
  verbose = FALSE,
  model = NULL,
  project = NULL,
  ...
)

# S3 method for class 'en_registry'
getScenario(
  name,
  scenario = NULL,
  run = NULL,
  refresh = FALSE,
  verbose = FALSE,
  ...
)

getModel(name, hash = NULL, verbose = FALSE)

getRepository(name, hash = NULL, verbose = FALSE)

getDataset(name, hash = NULL, verbose = FALSE)

open_project(path, ondisk = NULL, verbose = isVerbose())

create_project(path, ondisk = "auto", verbose = isVerbose())
```

## Arguments

- name:

  character, the object's registered name. Scenarios accept a name only;
  models/repositories/datasets also accept `"name@hash8"`.

- ...:

  passed to the dispatched accessor.

- registry:

  an `en_registry` tibble to resolve against (default:
  [`load_registry()`](https://energyRt.org/reference/registry.md)).

- run:

  character, optional run id activated in the returned scenario via
  [`read_solution()`](https://energyRt.org/reference/read.md) (the
  cached copy keeps the default run).

- refresh:

  logical, reload from disk even when the cached copy is current.

- verbose:

  logical.

- model:

  character, the model a scenario belongs to. A scenario's name is a
  label and may be shared — a 48-country pass can save every scenario as
  `"BY25A_F4"`, distinguished only by the model — in which case the name
  alone is refused and this picks one. See the `model` column of
  [`load_registry()`](https://energyRt.org/reference/registry.md).

- project:

  character, the name of a project next to the open one (see
  [`list_projects()`](https://energyRt.org/reference/sibling_projects.md))
  to take the scenario from. The same as naming the scenario
  `"project::scenario"`.

- scenario:

  character, the scenario name to fetch from a registry.

- hash:

  character, content hash to pin a stored version.

- path:

  character, project root directory. `open_project()` needs an existing
  one; `create_project()` creates it. The root of an R package (a folder
  holding a `DESCRIPTION` file) is refused by both: a project keeps its
  stores in a folder of its own.

- ondisk:

  where a scenario built in this project keeps its tables: `TRUE` on
  disk, `FALSE` in memory, `"auto"` by the size of the model. `NULL` in
  `open_project()` leaves the session's setting as it is.

## Value

the requested object; `open_project()` and `create_project()` return the
previous option values, invisibly – the registry file, the store paths,
the project root and the `ondisk` setting as they stood before the call,
to be passed back to their own `set_*()` the way
[`options()`](https://rdrr.io/r/base/options.html) and
[`par()`](https://rdrr.io/r/graphics/par.html) allow.

## Examples

``` r
if (FALSE) { # \dontrun{
create_project("~/projects/mymodel")   # once
open_project("~/projects/mymodel")     # every later session
base <- getScenario("base")
getData(c("base", "policy"), name = "vTechOut", merge = TRUE)
} # }
```
