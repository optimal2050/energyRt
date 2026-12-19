# Cheat sheet: Diagnostics

A check for each stage: declared model, interpolated scenario,
infeasible solve, solved result

[PDF, A4, one
page](https://energyRt.org/cheatsheets/energyRt-cheatsheet-diagnostics.pdf)
· energyRt 0.91.5.9028 (dev) · 2026-12-19

Example: a defect in the data

``` r
ann <- newCalendar(name = "annual",
  timetable = make_timetable(
    struct = list(ANNUAL = "ANNUAL")))
ELC <- newCommodity("ELC",
  timeframe = "ANNUAL")
SUP_ELC <- newSupply("SUP_ELC", commodity = "ELC",
  supply = data.frame(cost = 1,
                      ava.up = 6))
DEM_ELC <- newDemand("DEM_ELC", commodity = "ELC",
  demand = data.frame(demand = 10))
short <- newModel("short", region = "R1",
  calendar = ann, discount = 0.05,
  horizon = newHorizon(period = 2030),
  data = newRepository("r", ELC, SUP_ELC, DEM_ELC))
check_feasibility(short)
```

After interpolation

``` r
EOCGT <- newTechnology("EOCGT",
  output = list(comm = "ELC"),
  cap2act = 1,
  capacity = data.frame(cap.up = 0))
toy <- add(short, EOCGT)
BASE <- interpolate_model(toy,
  name = "BASE", ondisk = FALSE)
validate_scenario_parameters(BASE,
  action = "silent")
process_operability(BASE)
```

``` r
interpolate_model(short, name = "S",
  check = TRUE)   # stops, naming SUP_ELC
```

[`audit_coefficients`](https://energyRt.org/reference/audit_coefficients.html)`(x, …)`

Coefficient-range audit of a written model

Declared model

[`check_feasibility`](https://energyRt.org/reference/check_feasibility.html)`(object, years, …)`

Check a model for contradictions that need no solver

``` r
interpolate_model(mod, name = "X",
  check = TRUE)
```

Interpolated scenario

[`validate_scenario_parameters`](https://energyRt.org/reference/validate_scenario_parameters.html)`(object, action, …)`

Validate interpolated scenario parameters

[`process_operability`](https://energyRt.org/reference/process_operability.html)`(object)`

Declared processes that cannot operate

[`model_size`](https://energyRt.org/reference/energyRt-deprecated.html)`(object, top_n)`

Deprecated names

[`trim_parameters`](https://energyRt.org/reference/trim_parameters.html)`(object, …)`

Trim numeric/bounds parameters to the domain of the maps that index them

Infeasible

``` r
mod <- newModel("demo", data = repo,
  region = "R1", calendar = cal,
  horizon = newHorizon(2030),
  debug = data.frame(comm = NA,
    region = NA, year = NA,
    timeslice = NA,
    dummyImport = 1e3,
    dummyExport = 1e3))
```

``` r
getData(scen, name = "vDummyImport",
        merge = TRUE)
summary(scen)   # includes the slack's cost
```

``` r
mm <- multimod_from_energyRt(scen)
lp <- multimod::model_to_lp(model = mm)
multimod::lp_bounds(lp = lp)
```

Solved, with doubtful results

[`verify_solution`](https://energyRt.org/reference/verify_solution.html)`(object, checks, tol_rel, …)`

Verify accounting identities of a solved scenario

[`verify_checks`](https://energyRt.org/reference/verify_checks.html)`()`

Checks available to list("verify_solution()")

[`compare_solve_settings`](https://energyRt.org/reference/compare_solve_settings.html)`(object, settings, solvers, …)`

Compare interpolation settings AND solvers for a model

``` r
compare_solve_settings(mod,
  settings = list(default = list()),
  solvers = list(
    glpk = solver_options$glpk,
    highs = solver_options$mm_highs))
```

Runs, logs, environment

[`get_status`](https://energyRt.org/reference/get_status.html)`(x, type, …)`

Seal, mark, runs, storage and lineage of a saved object

[`with_solver_log`](https://energyRt.org/reference/with_solver_log.html)`(opts, file)`

Send the solver's progress log to a file

[`check_scenario_models`](https://energyRt.org/reference/check_scenario_models.html)`(path, …)`

Check the model references of saved scenarios

[`en_check_packages`](https://energyRt.org/reference/en_check_packages.html)`(extras, external)`

Check R package and external-tool dependencies

``` r
scenario_runs(scen)[, c("run",
  "status", "objective")]
```

See also: [Workflow &
scenarios](https://energyRt.org/articles/cheatsheet-workflow.html) ·
[Backends &
solvers](https://energyRt.org/articles/cheatsheet-solvers.html) ·
[Variables](https://energyRt.org/articles/cheatsheet-variables.html)
