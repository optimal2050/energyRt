# Cheat sheet: Workflow & scenarios

From a project folder to stored results: projects, the round trip, runs
and scope variants, the registry, and what changed between two models

[PDF, A4, 2
pages](https://energyRt.org/cheatsheets/energyRt-cheatsheet-workflow.pdf)
· energyRt 0.91.5.9018 (dev) · 2026-12-04

The project

``` r
create_project("toy_project")
list_projects()[, c("project", "scenarios", "open")]
```

``` out
# A tibble: 1 × 3
  project     scenarios open 
  <chr>           <int> <lgl>
1 toy_project         0 TRUE 
```

Once: the folder, its stores and an empty registry; the project is
opened. Everything below is stored in it.

``` r
open_project("toy_project")    # a later session
close_project()                # a temporary folder again
delete_project("toy_project")
```

|  |  |
|----|----|
| `create_project(path, ondisk)` | once; `ondisk`: tables in Arrow files, `TRUE`, `FALSE` or `"auto"` by size |
| `open_project(path)` | every later session: everything is stored and found under it |
| `list_projects(parent)` | the projects in one parent folder, the open one marked |
| `delete_project(path, force)` | refused while another session uses it or it holds sealed entries |
| [`list_project_users()`](https://energyRt.org/reference/project.html) | sessions that have it open, runs still being written |
| [`project_path()`](https://energyRt.org/reference/sibling_projects.html), [`scenario_path()`](https://energyRt.org/reference/sibling_projects.html) | the folder of a project, of a scenario |

Project → model → scenario → run

|  |  |
|----|----|
| **project** | a folder: the registry and the stores |
| **model** | bricks, regions, calendar, horizon |
| ↓ [`interpolate_model()`](https://energyRt.org/reference/interpolate_model.html) | every parameter on the horizon |
| **scenario** | `@modInp`: the problem |
| ↓ [`write_model()`](https://energyRt.org/reference/write_model.html) | solver files in a run folder |
| ↓ [`solve_scenario()`](https://energyRt.org/reference/solve_model.html) | the solver runs (or `wait = FALSE`) |
| **run** | one solve of the problem, by one solver |
| ↓ [`read_solution()`](https://energyRt.org/reference/read.html) | `@modOut`: the solution, in memory |
| ↓ [`save_scenario()`](https://energyRt.org/reference/save_scenario.html) | to the project folder and the registry |

- Projects side by side under one parent folder read each other's
  scenarios by name: `getScenario("other::BASE")`, or
  `project = "other"`.
- [`set_scenarios_path()`](https://energyRt.org/reference/scenarios_path.html)
  moves the scenario store alone, to a larger disk;
  [`set_project_root()`](https://energyRt.org/reference/project_root.html)
  moves the root that relative store paths start at.
- [`to_disk()`](https://energyRt.org/reference/to_disk.html) and
  [`to_memory()`](https://energyRt.org/reference/to_disk.html) move one
  scenario between Arrow files and memory.

The folders

``` r
toy_project/
  energyRt_registry.csv  # the registry
  models/  repositories/  datasets/
  reports/  levcosts/
  scenarios/
    BASE-TOY-annual-TOY_HORIZON/
      scenario.yml  # manifest
      scen.rds      # thin S4 shell
      modInp/       # the problem, on disk
      modOut/       # a promoted solution
      runs/
        glpk/       # a run: run.yml,
                    # solver files, modOut/
        y2030/      # a scope variant:
          modInp/   # its own problem
          glpk/     # and its runs
```

- A scenario folder is named after the scenario, the model, and its
  calendar and horizon when they have names.
- A run owns its files: a second solver writes beside the first, never
  over it.
- One solution is active in memory; switching is
  `read_solution(run = )`, not another solve.
- In memory (`ondisk = FALSE`) the problem travels in `scen.rds`; there
  is no `modInp/`.

A model in the project

``` r
REGIONS <- "R1"
CALENDAR <- calendars$annual
TOY_HORIZON <- newHorizon(
  name = "TOY_HORIZON",
  period = 2030:2040,
  intervals = c(1, 10)
)
```

Two decisions first: the regions and the time resolution (*Spatial
resolution*, *Time resolution*).

``` r
ELC <- newCommodity(
  name = "ELC",
  timeframe = "ANNUAL"
)
SUP_ELC <- newSupply(
  name = "SUP_ELC",
  commodity = "ELC",
  supply = data.frame(cost = 1)
)
DEM_ELC <- newDemand(
  name = "DEM_ELC",
  commodity = "ELC",
  demand = data.frame(demand = 10)
)
TOY_REPOSITORY <- newRepository(
  name = "TOY_REPOSITORY",
  ELC, SUP_ELC, DEM_ELC
)
TOY <- newModel(
  name = "TOY",
  data = TOY_REPOSITORY,
  region = REGIONS,
  calendar = CALENDAR,
  horizon = TOY_HORIZON,
  discount = 0.05
)
```

Small enough for GLPK; every block of the sheet runs on it, in reading
order.

The round trip

``` r
glpk <- solver_options$glpk
BASE <- solve_model(TOY,
  name = "BASE", solver = glpk)
```

One call.

``` r
BASE <- interpolate_model(TOY,
  name = "BASE")
BASE <- write_model(BASE,
  solver = glpk)
BASE <- solve_scenario(BASE,
  solver = glpk)
BASE <- read_solution(BASE)
BASE <- save_scenario(BASE)
```

Stage by stage, each result assigned: a stage can be inspected,
repeated, or handed to a solver outside R.

``` r
scenario_runs(BASE)[,
  c("run", "status", "active")]
```

``` out
# A tibble: 1 × 3
  run   status active
  <chr> <chr>  <lgl> 
1 glpk  solved TRUE  
```

A scenario holds any number of runs; one is active.

Run, scope variant or scenario

|  |  |
|----|----|
| solver, tolerance, method | **run** of the same problem, in `runs/<label>/` |
| the *scope*: a sampled calendar, a region subset, a horizon window | **scope variant**: a problem of its own inside the scenario, in `runs/<variant>/` |
| an assumption: a price, a cap, a cost | **scenario**: a folder of its own; `base =` builds it on a reference |

``` r
TOY_2030 <- setHorizon(TOY,
  period = 2030)
BASE <- interpolate_model(TOY_2030,
  name = "BASE", path = BASE@path)
BASE <- solve_scenario(BASE,
  solver = glpk, variant = "y2030")
BASE <- save_scenario(BASE)
BASE <- read_solution(BASE,
  run = "glpk")
```

A scope variant: the base year alone, stored beside the full problem.
The last line switches back, problem and solution together.

"Variant" has two meanings. Here a **scope variant** is another problem
of one scenario. The vintage and cluster *variants* of a process
([`getVariants()`](https://energyRt.org/reference/getVariants.html),
sheet *Vintages & clusters*) live inside one problem and are unrelated.

Interpolate

[`interpolate_model`](https://energyRt.org/reference/interpolate_model.html)`(object, name, ..., base, overwrite)`

Bricks, a calendar or a horizon in `...` belong to this scenario only.

``` r
TAX_ELC <- newTax("TAX_ELC",
  comm = "ELC",
  tax = data.frame(out = 0.5))
TAX <- interpolate_model(TOY, TAX_ELC,
  name = "TAX", base = BASE)
```

`base =`: the tables of a reference scenario are reused, only what the
new bricks add is built.

``` r
SHORT <- interpolate_model(TOY,
  newHorizon(period = 2030),
  name = "SHORT")
```

A horizon or a calendar in `...` replaces the model's own.

- A horizon with a marked base year: `horizon_segment = "base_year"`
  builds that year alone, `base_year_scenario =` projects from its
  solution.
- `check = TRUE` stops on a contradiction in the declarations.
- `overwrite = TRUE` clears the scenario folder, runs included.

Runs

[`solve_scenario`](https://energyRt.org/reference/solve_model.html)`(object, solver, force, variant, wait, …)`

`run =` labels the run (default: the preset name); `variant =` solves a
scope variant.

``` r
BASE <- solve_scenario(BASE,
  solver = glpk, run = "glpk-2",
  force = TRUE)
scenario_runs(BASE)[,
  c("run", "status", "active")]
```

``` out
# A tibble: 3 × 3
  run        status active
  <chr>      <chr>  <lgl> 
1 glpk       solved FALSE 
2 glpk-2     solved TRUE  
3 y2030/glpk solved FALSE 
```

[`read_solution`](https://energyRt.org/reference/read.html)`(object, run, …)`

Activate a run: its solution and, for a scope variant, its problem.

[`scenario_solutions`](https://energyRt.org/reference/scenario_solutions.html)`(object, …)`

The runs that hold a solution.

[`promote_solution`](https://energyRt.org/reference/promote_solution.html)`(object, run, …)`

Copy a run's solution to the scenario itself.

[`drop_scenario_run`](https://energyRt.org/reference/scenario_runs.html)`(object, run, force)`

Delete a run, or a whole scope variant.

``` r
BASE <- read_solution(BASE,
  run = "glpk")
BASE <- save_scenario(BASE)
```

The run active at saving is the default at loading.

Change and compare

``` r
SUP_ELC <- update(SUP_ELC,
  supply = data.frame(cost = 2))
TOY_DEAR <- add(TOY, SUP_ELC,
  overwrite = TRUE)
TOY_DEAR@name <- "TOY_DEAR"
cmp <- compare_models(TOY, TOY_DEAR)
cmp$inventory[, c("name", "status")]
```

``` out
     name  status
1     ELC    same
2 SUP_ELC changed
3 DEM_ELC    same
```

[`compare_models`](https://energyRt.org/reference/compare_models.html)`(a, b, names, …)`

Declarations of two models or repositories: bricks added, removed,
changed; `print(x, name = )` drills into one.

``` r
DEAR <- solve_model(TOY_DEAR,
  name = "DEAR", solver = glpk)
DEAR <- save_scenario(DEAR)
inputs <- compare_inputs(BASE, DEAR)
inputs$summary |>
  subset(status != "identical",
         c(parameter, status))
```

``` out
   parameter     status
34  pSupCost value-diff
```

[`compare_inputs`](https://energyRt.org/reference/compare_inputs.html)`(a, b, tol, …)`

Interpolated parameters, sets and constraints of two scenarios: why two
solves differ.

Adjust horizon and parameters

[`getHorizon`](https://energyRt.org/reference/newModel.html)`(obj)`

[`setHorizon`](https://energyRt.org/reference/newModel.html)`(obj, period, intervals)`

Read, or replace, the horizon of a model or scenario.

``` r
getHorizon(TOY)@intervals
```

``` out
   start   mid   end  label
   <num> <num> <num> <char>
1:  2030  2030  2030   2030
2:  2031  2035  2040   2035
```

[`update_parameter`](https://energyRt.org/reference/update_parameter.html)`(object, param, data, …)`

Append rows to one interpolated parameter, without a rebuild; `data` has
exactly the parameter's columns.

[`round_scenario`](https://energyRt.org/reference/round-scenario.html)`(x, digits, tol, …)`

Zero the values below `tol`, round the rest. It changes the problem, and
records what it changed.

Save, load, share

[`save_scenario`](https://energyRt.org/reference/save_scenario.html)`(object, path, …)`

Identical content is a no-op; changed content updates in place.

[`load_scenario`](https://energyRt.org/reference/load_scenario.html)`(path, name, …)`

One scenario, from its folder or by registered name.

[`save_model`](https://energyRt.org/reference/model_store.html)`(object, …)`

Models and repositories are stored once and referenced by their
scenarios.

[`getModel`](https://energyRt.org/reference/accessors.html)`(name, hash, …)`

A stored model by name;
[`getRepository()`](https://energyRt.org/reference/accessors.html)
alike.

[`prepare_for_sharing`](https://energyRt.org/reference/prepare_for_sharing.html)`(object, path, …)`

A self-contained copy for transfer.

Sealing, tracking, clean-up

[`seal_model`](https://energyRt.org/reference/seal.html)`(x, …)`

Freeze a stored model: changed content is refused until
[`unseal_model()`](https://energyRt.org/reference/seal.html).

[`seal_scenario`](https://energyRt.org/reference/seal.html)`(x, inputs, outputs, …)`

Inputs frozen, new runs still allowed; `outputs = TRUE` makes an
archive.

[`get_status`](https://energyRt.org/reference/get_status.html)`(x, type, …)`

Sealed, marked, runs, size on disk and lineage of a saved object.

[`list_versions`](https://energyRt.org/reference/list_versions.html)`(x, type, …)`

[`list_dependents`](https://energyRt.org/reference/list_dependents.html)`(x, type, …)`

What references a model or scenario.

[`relink_scenario`](https://energyRt.org/reference/relink_scenario.html)`(scenario, model, …)`

Point a saved scenario at another stored model.

[`mark_delete`](https://energyRt.org/reference/seal.html)`(x, importance, type, …)`

Queue an entry for deletion.

[`delete_marked`](https://energyRt.org/reference/seal.html)`(types, max_importance, dry_run, …)`

Remove the queued entries: a dry run by default; sealed and referenced
entries stay.

The registry

``` r
reg <- load_registry()
runs <- find_in_registry(reg,
  type = "run", parent = "BASE")
runs[, c("name", "variant")]
```

``` out
# A tibble: 3 × 2
  name   variant
  <chr>  <chr>  
1 glpk   ""     
2 glpk-2 ""     
3 glpk   "y2030"
```

The registry: one row per saved model, repository, scenario and run of
the project.

[`find_in_registry`](https://energyRt.org/reference/registry.html)`(reg, type, name, parent, variant, …)`

Rows by exact match.

[`refresh_registry`](https://energyRt.org/reference/registry.html)`(root, write, …)`

Rebuild the index from the folders on disk.

[`newRegistry`](https://energyRt.org/reference/registry.html)`()`

An empty one;
[`create_project()`](https://energyRt.org/reference/accessors.html)
writes it.

Finding and loading

[`load_scenarios`](https://energyRt.org/reference/load_scenario.html)`(names, run, …)`

Registered scenarios as a named list.

``` r
scens <- load_scenarios()
getData(scens, name = "vObjective",
  merge = TRUE)
```

``` out
# A tibble: 2 × 3
  scenario name       value
  <chr>    <chr>      <dbl>
1 BASE     vObjective  88.4
2 DEAR     vObjective 177. 
```

[`getScenario`](https://energyRt.org/reference/accessors.html)`(name, …)`

One scenario by name, cached in the session; `"project::scenario"` reads
a neighbouring project.
[`getData()`](https://energyRt.org/reference/getData.html) takes names
too: `getData(c("BASE", "DEAR"), ...)`.

[`getObject`](https://energyRt.org/reference/getObject.html)`(x, class, name, region, ..., drop)`

Bricks of a repository, model or scenario, by class, name, region or any
slot.

[`find_in_model`](https://energyRt.org/reference/find_in_model.html)`(x, pattern, fixed, …)`

Where a label is used: object, slot, column.

``` r
find_in_model(TOY_DEAR, "ELC")[, 1:3]
```

``` out
   object     class      slot
1     ELC commodity      name
2 SUP_ELC    supply commodity
3 DEM_ELC    demand commodity
```

Sequences of solves

[`solve_recursive`](https://energyRt.org/reference/solve_recursive.html)`(object, name, horizon, step, …)`

Milestone by milestone (myopic), carrying capacity forward.

[`solve_by_sample`](https://energyRt.org/reference/solve_by_sample.html)`(object, name, samples, …)`

On sampled calendars, then the full one.

[`solve_by_region`](https://energyRt.org/reference/solve_by_region.html)`(object, name, regions, …)`

Region by region, with boundary prices.

[`solve_guided`](https://energyRt.org/reference/solve_guided.html)`(object, name, stages, …)`

A coarse solve guides the fine one.

Each keeps its steps in one scenario, as scope variants.

Related sheets

|  |  |
|----|----|
| *Backends & solvers* | presets, the default solver, toolchains, run status and logs |
| *Results* | [`getData()`](https://energyRt.org/reference/getData.html) and its filters, mixes, variable names |
| *Visualization* | [`autoplot()`](https://energyRt.org/reference/reexports.html), maps, heat maps, networks |
| *Diagnostics* | checks before a solve, the balance slack, [`verify_solution()`](https://energyRt.org/reference/verify_solution.html) |
| *Reports* | [`report()`](https://energyRt.org/reference/report.html) of a scenario, model or brick |

Pitfalls

- A project is created before the first brick. With none open, scenarios
  are written to a temporary folder and are lost with the session.
- Interpolating under an existing name keeps the folder: the next
  [`save_scenario()`](https://energyRt.org/reference/save_scenario.html)
  marks the earlier runs `stale`. `overwrite = TRUE` deletes them.
- A new price or cap is a scenario, not a run and not a scope variant:
  runs of one problem share every input.
- A scope variant cannot be promoted: its problem stays in
  `runs/<variant>/`.
- The slots of a loaded scenario read empty: its tables stay in the
  Arrow store.
  [`getData()`](https://energyRt.org/reference/getData.html) reads them.
- Folders moved or deleted by hand leave the registry out of date:
  [`refresh_registry()`](https://energyRt.org/reference/registry.html).

[nestedscales](https://optimal2050.github.io/nestedscales/r/articles/cheatsheet-nestedscales.html)
→
[timescales](https://optimal2050.github.io/timescales/r/articles/cheatsheet-timescales.html)
·
[geoscales](https://optimal2050.github.io/geoscales/r/articles/cheatsheet-geoscales.html)
→ **energyRt** →
[multimod](https://optimal2050.github.io/multimod/r/articles/cheatsheet-multimod.html)
→ solvers See also: [Get
started](https://energyRt.org/articles/cheatsheet-get-started.html) ·
[Backends &
solvers](https://energyRt.org/articles/cheatsheet-solvers.html) ·
[Results](https://energyRt.org/articles/cheatsheet-results.html)
