# Cheat sheet: Workflow & scenarios

From a model to results: the solve pipeline, runs, projects, and reading
back

[PDF, A4, 2
pages](https://energyRt.org/cheatsheets/energyRt-cheatsheet-workflow.pdf)
· energyRt 0.91.5.9015 (dev) · 2026-11-29

One call, or stage by stage

``` r
open_project("~/models/demo")   # once per session
scen <- solve_model(mod, name = "BASE",
  solver = solver_options$glpk)
```

``` r
scen <- interpolate_model(mod, name = "BASE")
scen <- write_model(scen,
  solver = solver_options$glpk)
scen <- solve_scenario(scen,
  solver = solver_options$glpk)
scen <- read_solution(scen)
scen <- save_scenario(scen)
```

One step per line, each result assigned: a stage can be inspected,
re-run, or handed to a solver outside R.

|  |  |
|----|----|
| **model** | bricks, regions, calendar, horizon |
| ↓ [`interpolate_model()`](https://energyRt.org/reference/interpolate_model.html) | parameters on the horizon |
| **scenario** | `@modInp`: the problem |
| ↓ [`write_model()`](https://energyRt.org/reference/write_model.html) | solver files in a run folder |
| ↓ [`solve_scenario()`](https://energyRt.org/reference/solve_model.html) | the solver runs (or `wait = FALSE`) |
| ↓ [`read_solution()`](https://energyRt.org/reference/read.html) | `@modOut`: the solution |
| ↓ [`save_scenario()`](https://energyRt.org/reference/save_scenario.html) | to the project folder |

The scenario folder

``` r
scenarios/<name-model-calendar-horizon>/
  scenario.yml   # manifest; default: run
  scen.rds       # thin S4 shell
  modInp/        # the interpolated problem
  modOut/        # the promoted solution
  runs/
    glpk/        # one folder per run
      run.yml    # solver, time, status
      input/     # tables for the solver
      output/    # raw solver dump
      modOut/    # the parsed solution
```

- A **run** owns its artifacts: a second solver writes beside the first,
  never over it.
- One solution is active in memory; switching is
  `read_solution(scen, run = )`, not a re-solve.
- A run's place is derived, so a moved folder keeps its runs.

Solvers

``` r
names(solver_options)
set_default_solver(solver_options$julia_highs)
scen <- solve_model(mod)       # default solver
logged <- with_solver_log(
  solver_options$julia_highs, "highs.log")
scen <- solve_scenario(scen, solver = logged,
  run = "highs-logged", wait = TRUE)
```

[`set_default_solver`](https://energyRt.org/reference/default_solver.html)`(solver)`

[`get_default_solver`](https://energyRt.org/reference/default_solver.html)`()`

[`set_solver_path`](https://energyRt.org/reference/solver_path.html)`(backend, path)`

Where a backend's executable lives.

[`with_solver_log`](https://energyRt.org/reference/with_solver_log.html)`(opts, file)`

Keep the solver's log in the run folder.

[`mm_run`](https://energyRt.org/reference/mm_run.html)`(dir, …)`

Run a model written through *multimod*, any of its backends.

[`en_setup`](https://energyRt.org/reference/en_setup.html)`(ref)`

Install and check the solver toolchains.

Project

[`create_project`](https://energyRt.org/reference/accessors.html)`(path, ondisk, …)`

Folders and a registry, once.

[`open_project`](https://energyRt.org/reference/accessors.html)`(path, ondisk, …)`

Every session: scenarios, models and datasets are found from here.

``` r
open_project("~/models/demo",
  ondisk = "auto")
options(energyRt.ondisk_ram = 0.5)
```

`ondisk`: keep tables in Arrow files, not memory -- `TRUE`, `FALSE`, or
`"auto"` by size.

[`to_disk`](https://energyRt.org/reference/to_disk.html)`(object, …)`

Move tables to the scenario folder, free memory;
[`to_memory()`](https://energyRt.org/reference/to_disk.html) back.

Interpolate

[`interpolate_model`](https://energyRt.org/reference/interpolate_model.html)`(object, name, ..., base, ondisk, overwrite, horizon_segment)`

Extra bricks in `...` are added for this scenario only.

``` r
CO2TAX <- newTax("CO2TAX", comm = "CO2",
  tax = data.frame(bal = 50))
co2 <- interpolate_model(mod, CO2TAX,
  name = "CO2TAX", base = scen)
```

`base =`: reuse the unchanged tables of a solved scenario.

``` r
by <- interpolate_model(mod,
  name = "BY",
  horizon_segment = "base_year")
by <- solve_scenario(by,
  solver = solver_options$glpk)
prj <- interpolate_model(mod,
  name = "BASE",
  base_year_scenario = "BY")
```

Calibrate the base year first, then project from it.

Runs

[`solve_scenario`](https://energyRt.org/reference/solve_model.html)`(object, solver, force, variant, wait, …)`

`run =` names the run; `variant =` solves an own-problem variant.

[`scenario_runs`](https://energyRt.org/reference/scenario_runs.html)`(object)`

Every run: solver, status, objective, which is active.

[`read_solution`](https://energyRt.org/reference/read.html)`(object, run, …)`

Activate a run's solution.

[`scenario_solutions`](https://energyRt.org/reference/scenario_solutions.html)`(object, …)`

Which attempts exist, to choose one to keep.

[`promote_solution`](https://energyRt.org/reference/promote_solution.html)`(object, run, …)`

Make a run the scenario's own solution.

[`import_solution`](https://energyRt.org/reference/import_solution.html)`(object, run, …)`

Read a solve finished outside R.

[`drop_scenario_run`](https://energyRt.org/reference/scenario_runs.html)`(object, run, force)`

Save, load, share

[`save_scenario`](https://energyRt.org/reference/save_scenario.html)`(object, path, embed_model, …)`

Identical content is a no-op; changed content updates in place.

[`load_scenario`](https://energyRt.org/reference/load_scenario.html)`(path, name, …)`

[`getScenario`](https://energyRt.org/reference/accessors.html)`(name, …)`

By name from the project, cached in the session.

[`save_model`](https://energyRt.org/reference/model_store.html)`(object, …)`

Models and repositories are stored and referenced, not copied.

[`seal_model`](https://energyRt.org/reference/seal.html)`(x, …)`

Freeze the current content as a version;
[`seal_scenario()`](https://energyRt.org/reference/seal.html) alike.

[`list_versions`](https://energyRt.org/reference/list_versions.html)`(x, type, …)`

[`list_dependents`](https://energyRt.org/reference/list_dependents.html)`(x, type, …)`

What references a model or scenario.

[`prepare_for_sharing`](https://energyRt.org/reference/prepare_for_sharing.html)`(object, path, …)`

A self-contained copy for somebody else.

The registry

``` r
reg <- load_registry()
find_in_registry(reg,
  type = "run", parent = "BASE")
getData(c("BASE", "CO2TAX"),
  name = "vObjective",
  merge = TRUE)
```

Scenarios are found by name:
[`getData()`](https://energyRt.org/reference/getData.html) takes names,
not objects.

[`refresh_registry`](https://energyRt.org/reference/registry.html)`(root, file, write, lazy)`

Rebuild the index from the manifests on disk.

Read results

[`getData`](https://energyRt.org/reference/getData.html)`(scen, name, ..., merge = FALSE, run = NULL)`

Tidy tables; `...` filters by set: `tech =`, `comm =`, `region =`,
`year =`.

``` r
getData(scen, name = "vTechOut",
  comm = "ELC", merge = TRUE)
getData(scen, name = "vTechCap",
  variants = TRUE, merge = TRUE)
getData(scen, name = "vTechOut",
  run = c("glpk", "highs"),
  merge = TRUE)
```

[`getMix`](https://energyRt.org/reference/getMix.html)`(object, type, comm, region, year, …)`

Generation or capacity mix, ready to plot.

[`get_variable`](https://energyRt.org/reference/get_variable.html)`(object, name, …)`

[`findData`](https://energyRt.org/reference/findData.html)`(object, …)`

Search names across sets, parameters and variables.

|                |                                                      |       |
|----------------|------------------------------------------------------|-------|
| `vEmsFuelTot`  | Total emissions from fuels combustion (technologies) | cryt  |
| `vBalance`     | Net commodity balance (all sources)                  | cryt  |
| `vTotalCost`   | Regional annual total costs                          | ry    |
| `vObjective`   | Objective costs                                      |       |
| `vTechNewCap`  | New capacity                                         | ry    |
| `vTechCap`     | Total capacity of the technology                     | ry    |
| `vTechOut`     | Technology output                                    | cryt  |
| `vDummyImport` | Slack import, for debugging                          | cryt  |
| `vStorageOut`  | Storage output                                       | cryt  |
| `vTradeIr`     | Trade flows between regions                          | crryt |

Plot

``` r
autoplot(scen, type = "capacity",
  comm = "ELC")
autoplot(scen, type = "generation",
  comm = "ELC", by = "cluster")
```

`type`: `generation`, `capacity`, `new_capacity`, `fuel`, `storage`.

[`gg_map`](https://energyRt.org/reference/gg_map.html)`(object, type, comm, year, …)`

Results on the regions' map.

[`gg_heatmap`](https://energyRt.org/reference/gg_heatmap.html)`(object, value, …)`

A variable by timeslice and year.

[`gg_trade_network`](https://energyRt.org/reference/gg_trade_network.html)`(object, value, year, …)`

Flows between regions.

Compare and check

[`compare_scenarios`](https://energyRt.org/reference/compare_scenarios.html)`(object, runs, base, …)`

Solved results of several scenarios or runs.

[`compare_inputs`](https://energyRt.org/reference/compare_inputs.html)`(a, b, …)`

Which interpolated inputs differ.

[`check_feasibility`](https://energyRt.org/reference/check_feasibility.html)`(object, years, …)`

Cheap checks before a solve.

[`verify_solution`](https://energyRt.org/reference/verify_solution.html)`(object, …)`

Re-derive the model's identities from the results.

[`model_size`](https://energyRt.org/reference/model_size.html)`(object, …)`

Rows and columns by equation and variable.

Beyond one solve

[`solve_recursive`](https://energyRt.org/reference/solve_recursive.html)`(object, name, horizon, step, …)`

Milestone by milestone (myopic), carrying capacity forward.

[`solve_by_sample`](https://energyRt.org/reference/solve_by_sample.html)`(object, name, samples, …)`

On sampled calendars, then the full one.

[`solve_by_region`](https://energyRt.org/reference/solve_by_region.html)`(object, name, regions, …)`

Region by region, with boundary prices.

[`solve_guided`](https://energyRt.org/reference/solve_guided.html)`(object, name, stages, …)`

Coarse solve guides the fine one.

Scenario, variant, or run?

|  |  |  |
|----|----|----|
| what changed | it is a | lives at |
| solver, tolerance, method | **run** | `runs/<label>/` |
| the *scope*: sampled calendar, region subset, horizon window | **variant** (own problem) | `runs/<variant>/` |
| assumptions: a price, a cap, a cost | **scenario** (`base =` a reference) | its own folder |

Runs of one problem agree on every number going in. Not to be confused
with vintage and cluster *variants* of a process
([`getVariants()`](https://energyRt.org/reference/getVariants.html)).

When it does not solve

- `check_feasibility(mod)` or `interpolate_model(check = TRUE)`:
  contradictions in the declarations.
- [`validate_scenario_parameters()`](https://energyRt.org/reference/validate_scenario_parameters.html),
  [`process_operability()`](https://energyRt.org/reference/process_operability.html):
  on the interpolated scenario.
- Infeasible: switch on the balance slack, solve, read `vDummyImport` /
  `vDummyExport` -- they name the commodity, region, year and slice that
  cannot close.
- Optimal but suspect:
  [`verify_solution()`](https://energyRt.org/reference/verify_solution.html),
  then a second solver.
- Numerical trouble:
  [`audit_coefficients()`](https://energyRt.org/reference/audit_coefficients.html).

``` r
mod <- newModel("demo", repo = repo,
  region = "R1", calendar = cal,
  horizon = newHorizon(2030),
  debug = data.frame(comm = NA,
    region = NA, year = NA,
    timeslice = NA,
    dummyImport = 1e3,
    dummyExport = 1e3))
```

A slack price well above every real cost; it does not relax
[`newConstraint()`](https://energyRt.org/reference/newConstraint.html)
rows.

Reports

[`report`](https://energyRt.org/reference/report.html)`(object, format, file, …)`

A datasheet of a scenario, model or brick: `"html"`, `"pdf"`, `"docx"`.

``` r
report(scen, format = "html")
levcost(scen, name = "EGAS")
summary(scen)
```
