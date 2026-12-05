# Cheat sheet: Diagnostics

A check for each stage: declared model, interpolated scenario,
infeasible solve, solved result

[PDF, A4, one
page](https://energyRt.org/cheatsheets/energyRt-cheatsheet-diagnostics.pdf)
· energyRt 0.91.5.9018 (dev) · 2026-12-04

Checks by stage

|  |  |  |
|----|----|----|
| **stage** | **check** | **finds** |
| declared model | [`check_feasibility()`](https://energyRt.org/reference/check_feasibility.html) | forced requirements above ceilings no decision can raise |
| interpolated | [`validate_scenario_parameters()`](https://energyRt.org/reference/validate_scenario_parameters.html) | missing, duplicated or out-of-domain rows; storages, lines without their equations |
|  | [`process_operability()`](https://energyRt.org/reference/process_operability.html) | processes that cannot run, and why |
|  | [`audit_coefficients()`](https://energyRt.org/reference/audit_coefficients.html) | coefficient range of each equation family |
| infeasible | balance slack (`debug =`) | which balance cannot close, where, when |
|  | [`multimod::lp_bounds()`](https://optimal2050.github.io/multimod/r/reference/lp_bounds.html) | matrix rows that cannot meet their bounds |
| solved | [`verify_solution()`](https://energyRt.org/reference/verify_solution.html) | accounting identities recomputed from the results |
|  | [`compare_solve_settings()`](https://energyRt.org/reference/compare_solve_settings.html) | disagreement between solvers or settings |

Most of them need no solver. A clean check does not prove feasibility:
what depends on decisions is left to the solver.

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

Supply capped at 6 against a demand of 10: found before any solve, with
the shortfall and the object that forces it.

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

`EOCGT` is capped at zero:
[`process_operability()`](https://energyRt.org/reference/process_operability.html)
names it and the reason.

``` r
interpolate_model(short, name = "S",
  check = TRUE)   # stops, naming SUP_ELC
```

[`audit_coefficients`](https://energyRt.org/reference/audit_coefficients.html)`(x, …)`

Writes the scenario, reads the matrix back, summarises coefficient
ranges per equation family -- for numerical difficulties.

Declared model

[`check_feasibility`](https://energyRt.org/reference/check_feasibility.html)`(object, years, …)`

Requirements above ceilings, per commodity, region, year.

``` r
interpolate_model(mod, name = "X",
  check = TRUE)
```

The same check inside interpolation: stops instead of building a
scenario that cannot solve.

Interpolated scenario

[`validate_scenario_parameters`](https://energyRt.org/reference/validate_scenario_parameters.html)`(object, action, …)`

`action = "silent"` returns the findings as a table; interpolation runs
it by default (`validate = TRUE`).

[`process_operability`](https://energyRt.org/reference/process_operability.html)`(object)`

No source for an input, no capacity and no investment window, a bound at
zero.

[`model_size`](https://energyRt.org/reference/model_size.html)`(object, top_n)`

Rows and columns by equation and variable, before solving.

[`trim_parameters`](https://energyRt.org/reference/trim_parameters.html)`(object, …)`

Drop parameter rows outside their maps.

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

A priced slack on every balance: the model solves, and the slack names
the commodity, region, year and timeslice that cannot close.

``` r
getData(scen, name = "vDummyImport",
        merge = TRUE)
summary(scen)   # includes the slack's cost
```

- Price it well above every real cost, so it is used only where nothing
  else closes the balance.
- Infeasible with the slack as well: a user constraint or two
  contradicting bounds, which the slack does not relax.

``` r
mm <- multimod_from_energyRt(scen)
lp <- multimod::model_to_lp(model = mm)
multimod::lp_bounds(lp = lp)
```

Rows whose possible activity cannot reach their bounds, found without a
solver.

Solved, with doubtful results

[`verify_solution`](https://energyRt.org/reference/verify_solution.html)`(object, checks, tol_rel, …)`

Recomputes the balance and its sign, source and sink totals, the cost
decomposition and the objective from the results.

[`verify_checks`](https://energyRt.org/reference/verify_checks.html)`()`

The checks available; `checks = "all"` adds the costlier ones.

[`compare_solve_settings`](https://energyRt.org/reference/compare_solve_settings.html)`(object, settings, solvers, …)`

The same scenario on several solvers or settings: objective, time,
status, disagreement.

``` r
compare_solve_settings(mod,
  settings = list(default = list()),
  solvers = list(
    glpk = solver_options$glpk,
    highs = solver_options$mm_highs))
```

A sequence for a failing model

- [`check_feasibility()`](https://energyRt.org/reference/check_feasibility.html),
  or `interpolate_model(check = TRUE)`.
- [`validate_scenario_parameters()`](https://energyRt.org/reference/validate_scenario_parameters.html)
  and
  [`process_operability()`](https://energyRt.org/reference/process_operability.html)
  on the scenario.
- INFEASIBLE: the balance slack; then
  [`multimod::lp_bounds()`](https://optimal2050.github.io/multimod/r/reference/lp_bounds.html)
  on the matrix.
- OPTIMAL with implausible results:
  [`verify_solution()`](https://energyRt.org/reference/verify_solution.html),
  then a second solver.
- Slow or numerically unstable:
  [`audit_coefficients()`](https://energyRt.org/reference/audit_coefficients.html),
  then units and `cap2act`.

Runs, logs, environment

[`get_status`](https://energyRt.org/reference/get_status.html)`(x, type, …)`

Status, solver, objective and sizes of saved scenarios and runs.

[`with_solver_log`](https://energyRt.org/reference/with_solver_log.html)`(opts, file)`

Keep the solver log in the run folder.

[`check_scenario_models`](https://energyRt.org/reference/check_scenario_models.html)`(path, …)`

Whether the saved scenarios still find their models.

[`en_check_packages`](https://energyRt.org/reference/en_check_packages.html)`(extras, external)`

Which optional packages and solver toolchains are installed.

``` r
scenario_runs(scen)[, c("run",
  "status", "objective")]
```

Common causes

|  |  |
|----|----|
| demand with no route to it | a commodity with demand but no supply, process or import in that region |
| a timeframe mismatch | a commodity balanced at a level the calendar does not have |
| units | capacity in GW, activity in PJ: `cap2act` converts; a wrong one shrinks or inflates every plant |
| a bound at zero | `cap.up = 0`, `af.up = 0`, or a `<=` constraint whose `rhs` defaulted to 0 |
| the base year | stock that cannot meet base-year demand when investment is frozen |

[nestedscales](https://optimal2050.github.io/nestedscales/r/articles/cheatsheet-nestedscales.html)
→
[timescales](https://optimal2050.github.io/timescales/r/articles/cheatsheet-timescales.html)
·
[geoscales](https://optimal2050.github.io/geoscales/r/articles/cheatsheet-geoscales.html)
→ **energyRt** →
[multimod](https://optimal2050.github.io/multimod/r/articles/cheatsheet-multimod.html)
→ solvers See also: [Workflow &
scenarios](https://energyRt.org/articles/cheatsheet-workflow.html) ·
[Backends &
solvers](https://energyRt.org/articles/cheatsheet-solvers.html) ·
[Variables](https://energyRt.org/articles/cheatsheet-variables.html)
