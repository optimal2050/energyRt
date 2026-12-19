# Cheat sheet: Workflow & scenarios

From a project folder to stored results: projects, the round trip, runs
and scope variants, the registry, and what changed between two models

[PDF, A4, 2
pages](https://energyRt.org/cheatsheets/energyRt-cheatsheet-workflow.pdf)
· energyRt 0.91.5.9028 (dev) · 2026-12-19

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
| ↓ [`interpolate_model()`](https://energyRt.org/reference/interpolate_model.html) | every parameter on the horizon |
| ↓ [`write_model()`](https://energyRt.org/reference/write_model.html) | solver files in a run folder |
| ↓ [`solve_scenario()`](https://energyRt.org/reference/solve_model.html) | the solver runs (or `wait = FALSE`) |
| ↓ [`read_solution()`](https://energyRt.org/reference/read.html) | `@modOut`: the solution, in memory |
| ↓ [`save_scenario()`](https://energyRt.org/reference/save_scenario.html) | to the project folder and the registry |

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

A model in the project

``` r
REGIONS <- "R1"
CALENDAR <- en_calendars$annual
TOY_HORIZON <- newHorizon(
  name = "TOY_HORIZON",
  period = 2030:2040,
  intervals = c(1, 10)
)
```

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

The round trip

``` r
glpk <- solver_options$glpk
BASE <- solve_model(TOY,
  name = "BASE", solver = glpk)
```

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

Run, scope variant or scenario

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

Interpolate

[`interpolate_model`](https://energyRt.org/reference/interpolate_model.html)`(object, name, ..., base, overwrite)`

Interpolate a model into a solver-ready scenario

``` r
TAX_ELC <- newTax("TAX_ELC",
  comm = "ELC",
  tax = data.frame(out = 0.5))
TAX <- interpolate_model(TOY, TAX_ELC,
  name = "TAX", base = BASE)
```

``` r
SHORT <- interpolate_model(TOY,
  newHorizon(period = 2030),
  name = "SHORT")
```

Runs

[`solve_scenario`](https://energyRt.org/reference/solve_model.html)`(object, solver, force, variant, wait, …)`

Solve a model or an interpolated scenario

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

Read a solved run's solution into a scenario

[`scenario_solutions`](https://energyRt.org/reference/scenario_solutions.html)`(object, …)`

What solutions does this scenario have, and which is worth importing?

[`promote_solution`](https://energyRt.org/reference/promote_solution.html)`(object, run, …)`

Make a run's solution the scenario's own

[`drop_scenario_run`](https://energyRt.org/reference/scenario_runs.html)`(object, run, force)`

List, inspect, and drop a scenario's runs

``` r
BASE <- read_solution(BASE,
  run = "glpk")
BASE <- save_scenario(BASE)
```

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

Compare two models' contents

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
38  pSupCost value-diff
```

[`compare_inputs`](https://energyRt.org/reference/compare_inputs.html)`(a, b, tol, …)`

Compare two scenarios' model inputs

Adjust horizon and parameters

[`getHorizon`](https://energyRt.org/reference/newModel.html)`(obj)`

[`setHorizon`](https://energyRt.org/reference/newModel.html)`(obj, period, intervals)`

Create new model object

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

Update parameter in the scenario by adding data to it

[`round_scenario`](https://energyRt.org/reference/round-scenario.html)`(x, digits, tol, …)`

Round an interpolated scenario's numbers, and strip the ones too small
to mean

Save, load, share

[`save_scenario`](https://energyRt.org/reference/save_scenario.html)`(object, path, …)`

Save scenario object on disk in parquet format using list("arrow")
package.

[`load_scenario`](https://energyRt.org/reference/load_scenario.html)`(path, name, …)`

Load scenario (in progress)

[`save_model`](https://energyRt.org/reference/model_store.html)`(object, …)`

Save a model to / load a model from the model store

[`getModel`](https://energyRt.org/reference/accessors.html)`(name, hash, …)`

Access registered scenarios, models, repositories, and datasets by name

[`prepare_for_sharing`](https://energyRt.org/reference/prepare_for_sharing.html)`(object, path, …)`

Prepare a stored scenario for sharing

Sealing, tracking, clean-up

[`seal_model`](https://energyRt.org/reference/seal.html)`(x, …)`

Seal and unseal store entries; mark them for deletion

[`seal_scenario`](https://energyRt.org/reference/seal.html)`(x, inputs, outputs, …)`

Seal and unseal store entries; mark them for deletion

[`get_status`](https://energyRt.org/reference/get_status.html)`(x, type, …)`

Seal, mark, runs, storage and lineage of a saved object

[`list_versions`](https://energyRt.org/reference/list_versions.html)`(x, type, …)`

[`list_dependents`](https://energyRt.org/reference/list_dependents.html)`(x, type, …)`

What depends on a stored model, repository or dataset

[`relink_scenario`](https://energyRt.org/reference/relink_scenario.html)`(scenario, model, …)`

Point a saved scenario at another model in the model store

[`mark_delete`](https://energyRt.org/reference/seal.html)`(x, importance, type, …)`

Seal and unseal store entries; mark them for deletion

[`delete_marked`](https://energyRt.org/reference/seal.html)`(types, max_importance, dry_run, …)`

Seal and unseal store entries; mark them for deletion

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

[`find_in_registry`](https://energyRt.org/reference/registry.html)`(reg, type, name, parent, variant, …)`

Project registry of models, scenarios, and runs

[`refresh_registry`](https://energyRt.org/reference/registry.html)`(root, write, …)`

Project registry of models, scenarios, and runs

[`newRegistry`](https://energyRt.org/reference/registry.html)`()`

Project registry of models, scenarios, and runs

Finding and loading

[`load_scenarios`](https://energyRt.org/reference/load_scenario.html)`(names, run, …)`

Load scenario (in progress)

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

Access registered scenarios, models, repositories, and datasets by name

[`getObject`](https://energyRt.org/reference/getObject.html)`(x, class, name, region, ..., drop)`

Retrieve model objects from a repository, model or scenario

[`find_in_model`](https://energyRt.org/reference/find_in_model.html)`(x, pattern, fixed, …)`

Find where value(s) are stored across a model's objects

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

Solve a model recursively, milestone by milestone

[`solve_by_sample`](https://energyRt.org/reference/solve_by_sample.html)`(object, name, samples, …)`

Solve a model on samples of its calendar

[`solve_by_region`](https://energyRt.org/reference/solve_by_region.html)`(object, name, regions, …)`

Solve a model region by region

[`solve_guided`](https://energyRt.org/reference/solve_guided.html)`(object, name, stages, …)`

Solve a model with guided perfect foresight

See also: [Get
started](https://energyRt.org/articles/cheatsheet-get-started.html) ·
[Backends &
solvers](https://energyRt.org/articles/cheatsheet-solvers.html) ·
[Results](https://energyRt.org/articles/cheatsheet-results.html) · [At a
glance](https://energyRt.org/articles/cheatsheet-at-a-glance.html)
