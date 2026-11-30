# Solving models

**Key functions**

- Project:
  [`create_project()`](https://energyRt.org/reference/accessors.md),
  [`open_project()`](https://energyRt.org/reference/accessors.md),
  [`close_project()`](https://energyRt.org/reference/project.md),
  [`delete_project()`](https://energyRt.org/reference/project.md).
- One-call workflow:
  [`solve_model()`](https://energyRt.org/reference/solve_model.md) and
  `solver_options`.
- Explicit stages:
  [`interpolate_model()`](https://energyRt.org/reference/interpolate_model.md),
  [`write_model()`](https://energyRt.org/reference/write_model.md),
  [`solve_scenario()`](https://energyRt.org/reference/solve_model.md),
  [`read_solution()`](https://energyRt.org/reference/read.md),
  [`save_scenario()`](https://energyRt.org/reference/save_scenario.md).
- Storage mode:
  [`to_disk()`](https://energyRt.org/reference/to_disk.md),
  [`to_memory()`](https://energyRt.org/reference/to_disk.md),
  [`isInMemory()`](https://energyRt.org/reference/isInMemory.md).
- Runs and diagnostics:
  [`scenario_runs()`](https://energyRt.org/reference/scenario_runs.md),
  [`with_solver_log()`](https://energyRt.org/reference/with_solver_log.md).

## The project

A session works inside a project: a folder that holds the registry and
the stores for scenarios, models, repositories, datasets and reports.
[`create_project()`](https://energyRt.org/reference/accessors.md) makes
a new one and opens it;
[`open_project()`](https://energyRt.org/reference/accessors.md) opens an
existing one in a later session and stops when the folder does not
exist. Without a project, everything is written under a temporary
directory that ends with the session.

``` r

create_project("~/projects/mymodel")   # once
open_project("~/projects/mymodel")     # every later session
```

## The solve pipeline

Solving is a short pipeline with inspectable boundaries:

1.  a `model` holds economic objects and configuration;
2.  [`interpolate_model()`](https://energyRt.org/reference/interpolate_model.md)
    expands their compact data into a `scenario` and validates the
    solver input (`modInp`);
3.  a backend writes and solves the mathematical program;
4.  [`read_solution()`](https://energyRt.org/reference/read.md) decodes
    solver output into `modOut`.

For routine work,
[`solve_model()`](https://energyRt.org/reference/solve_model.md)
performs the whole pipeline:

``` r

scen <- solve_model(model, name = "BASE", solver = solver_options$glpk)
```

During development, keep interpolation and solving separate. It makes
data errors distinguishable from backend or solver errors:

``` r

scen <- interpolate_model(model, name = "BASE")
scen <- solve_scenario(scen, solver = solver_options$glpk, wait = TRUE)
```

Model configuration such as calendar, horizon, regions, geoscale, and
discount rate belongs to the model or scenario. A solver preset controls
only how the already-declared optimization problem is written,
exchanged, and solved.

The full staged sequence, one step per line, is:

``` r

scen <- interpolate_model(model, name = "BASE")
scen <- write_model(scen, solver = solver_options$glpk)
scen <- solve_scenario(scen, solver = solver_options$glpk)
scen <- read_solution(scen)
scen <- save_scenario(scen)
```

The functions of the workflow, with the options that steer it:

    create_project(path, ondisk = "auto")          once: folder, stores, registry
    open_project(path, ondisk = NULL)              every later session

    SHORT PIPELINE
    solve_model(model, name, solver, ondisk, fold, ...)        short form: solve(model, name)
    │     = interpolate_model() + solve_scenario(); "..." is split between the two
    │     given an interpolated scenario, it only solves; force = TRUE rebuilds it
    │
    STAGES
    ├─ save_model(model)                           optional: model to the model store
    │  └─ seal_model(name)                         optional: freeze that version
    │
    ├─ interpolate_model(model, name, ...)         model -> scenario; interpolate(model, name)
    │     storage     ondisk = NULL | TRUE | FALSE | "auto",  overwrite
    │     base year   horizon_segment = "full" | "base_year" | "projection"
    │                 base_year_scenario = object | name | "name/run" | folder
    │                 base_year_capacity = "fixed" | "free",  base_year_relax
    │     build       fold, sparse, prune, validate, check
    │     derived     base = <interpolated scenario>
    │     overrides   "..." : calendar, horizon, settings, repositories, objects
    │
    ├─ write_model(scen, solver)                   scenario -> solver files; write(scen)
    │     solver.dir, run = "<label>", round, round_tol, log
    │
    ├─ solve_scenario(scen, solver)                writes if needed, solves, reads; solve(scen)
    │     run = "<label>", variant, wait = TRUE | FALSE, force,
    │     transient, solver.dir, read.solution, log
    │
    ├─ read_solution(scen)                         solver output -> solution; read(scen)
    │     run = "<run id>", dir, wait, save, promote, cleanup, ondisk
    │
    └─ save_scenario(scen)                         in memory: writes a copy
          path, embed_model, mode = "ref" | "full"  on disk: a checkpoint
       └─ seal_scenario(scen, inputs, outputs)     optional: freeze it

    BETWEEN SESSIONS
    scen <- load_scenario("BASE", env = NULL)      the scenario object, holding pointers
    load_scenario("BASE")                          a reference: the object goes to `.scen`
    scen <- getScenario("BASE")                    the same by name, cached in `.scen`
    mod  <- load_model("MODEL")

    STORAGE MODE (any time after interpolation)
    to_disk(scen)   to_memory(scen)   isInMemory(scen)

    EVERY FUNCTION ABOVE
    verbose = 0 | 1 | 2                            silent | actions | detail

    SEE ALSO: sequences of solves
    solve_recursive()   solve_by_region()   solve_by_sample()   solve_guided()

The short forms
[`interpolate()`](https://energyRt.org/reference/interpolate_model.md),
[`write()`](https://energyRt.org/reference/write-generic.md),
[`solve()`](https://rdrr.io/r/base/solve.html) and
[`read()`](https://energyRt.org/reference/read.md) are generics that
dispatch on the object: `solve(model)` is
[`solve_model()`](https://energyRt.org/reference/solve_model.md) and
`solve(scenario)` is
[`solve_scenario()`](https://energyRt.org/reference/solve_model.md).
They take the same arguments as the functions they stand for.

``` r

scen <- interpolate(model, name = "BASE")
scen <- write(scen, solver = solver_options$glpk)
scen <- solve(scen)
scen <- read(scen)
```

[`solve_scenario()`](https://energyRt.org/reference/solve_model.md)
writes the program when it has not been written yet and reads the
solution when the solve has finished, so
[`write_model()`](https://energyRt.org/reference/write_model.md) and
[`read_solution()`](https://energyRt.org/reference/read.md) are needed
as separate steps only to inspect the files in between or to read a run
solved elsewhere.

## In memory or on disk

A scenario keeps its tables in one of two places, and the choice stays
with it through every stage.

|  | in memory | on disk |
|----|----|----|
| tables | in the R object | in the scenario folder; the object holds pointers |
| after [`interpolate_model()`](https://energyRt.org/reference/interpolate_model.md) | nothing is written | the folder can be loaded |
| after write, solve, read | only the run files are written | the folder records the stage |
| [`save_scenario()`](https://energyRt.org/reference/save_scenario.md) | writes a copy; the object is unchanged | a checkpoint |

The mode is set when the scenario is interpolated. `ondisk = TRUE` or
`FALSE` chooses it directly, and `"auto"` puts the scenario on disk when
it is expected to take more memory than the `ondisk_ram` option allows:
a share of the available RAM (0.25 by default), or a number of gigabytes
when the value is above 1. The default is the project’s setting, which
[`create_project()`](https://energyRt.org/reference/accessors.md) and
[`open_project()`](https://energyRt.org/reference/accessors.md) take as
`ondisk =`. Under `"auto"` the estimate made before the build is only
the first test: a scenario started in memory continues on disk when the
build itself outgrows the allowance, and one left in memory moves to
disk at a later write or read once it has outgrown it. Each switch is
reported. `ondisk = FALSE` and `ondisk = TRUE` are never switched.

``` r

open_project("~/projects/mymodel", ondisk = "auto")
options(energyRt.ondisk_ram = 0.5)             # half of the available RAM
scen <- interpolate_model(model, name = "BASE")            # the project's setting
scen <- interpolate_model(model, name = "BIG", ondisk = TRUE)
isInMemory(scen)
```

On disk, no stage reads the parameter tables back to record itself:
interpolation writes each table as it is built and records the scenario
once, and the later stages update only the run they produced. Two verbs
move a scenario between the modes.

``` r

scen <- to_disk(scen)     # tables to the scenario folder, memory released
scen <- to_memory(scen)   # tables back into the object
```

A loaded scenario holds pointers to its folder, so
[`to_memory()`](https://energyRt.org/reference/to_disk.md) is also the
way to bring one fully into the session.
`interpolate_model(overwrite = TRUE)` starts the scenario’s folder
afresh, in either mode: the folder is removed together with its runs,
which were solutions of the replaced inputs, and the runs removed are
named; a sealed scenario is not replaced. Without it, a scenario rebuilt
in memory and saved over its folder keeps the earlier runs, and
[`scenario_runs()`](https://energyRt.org/reference/scenario_runs.md)
marks them `stale`.

## Messages and progress

Every stage reports through one level, `verbose`, given per call or set
for the session with `options(energyRt.verbose = )`.

| level | what is printed |
|----|----|
| `0` | nothing |
| `1` (default) | each stage opens with what it is doing and where, and closes with what it did, the size and the elapsed time |
| `2` | per-table and per-object detail, and the backend’s own narration |

``` r

scen <- interpolate_model(model, name = "BASE", verbose = 0)   # silent
scen <- solve_scenario(scen, verbose = 2)                      # detailed
```

Long loops (object interpolation, mapping builds, the writers and the
solution read) report progress through the progressr package, at level 1
and above. A bar is drawn once a handler is registered, which
[`set_progress_bar()`](https://energyRt.org/reference/progress.md) does;
`show_progress_bar(FALSE)` turns the bars off.

## Choosing a backend

`solver_options` is a named catalog of working presets. Start with a
preset and pass it explicitly while comparing runs:

``` r

names(solver_options)
solver_options$glpk

solve_model(model, solver = solver_options$julia_highs)
solve_model(model, solver = solver_options$gams_gdx_cplex)
```

| family | modelling layer | typical use |
|----|----|----|
| GLPK / MathProg | native energyRt formulation | portable baseline and small models |
| Python / Pyomo | Pyomo | access to CBC, CPLEX, and other Python solvers |
| Julia / JuMP | JuMP | HiGHS, CPLEX, and GPU-capable solvers |
| GAMS | GAMS | established commercial-solver installations |
| matrix route | direct sparse matrix | large LPs and local or cloud GPU solving |
| NEOS | remote service | occasional remote solving; never send confidential data |

Not every preset works on every machine. It may require its language
runtime, solver license, or an exchange library. The [installation
article](https://energyRt.org/articles/install.md) lists those
prerequisites. GLPK is the useful reference backend: solve a small case
there before investigating a more complex stack.

To make one preset the session default:

``` r

set_default_solver(solver_options$julia_highs)
scen <- solve_model(model)
```

Keep project scripts explicit when reproducibility matters; a session
default is convenient interactively but invisible in a saved analysis.

### Solver settings

A preset is an R list containing the backend, exchange format,
executable or runtime, and solver-specific options. Copy a preset before
changing it:

``` r

my_solver <- solver_options$julia_highs
# Modify the documented backend/solver option in my_solver.
scen <- solve_model(model, solver = my_solver)
```

Prefer solver-native tolerances, time limits, algorithms, and thread
settings inside that copy. Save the chosen preset with the analysis or
record it in the scenario metadata; otherwise two runs named alike may
not be comparable.

## Runs and project storage

With a project directory configured, interpolation creates the stable
scenario area and each solve creates a run below it. A named run
preserves alternatives side by side:

``` r

scen <- solve_scenario(
  scen,
  solver = solver_options$glpk,
  run = "glpk-baseline",
  wait = TRUE
)

scenario_runs(scen)
scen <- read_solution(scen, run = "glpk-baseline")
```

Use meaningful labels such as solver, algorithm, or experiment ID.
Reusing an unlabelled default run is appropriate for disposable
iteration, not for a comparison that must be audited. See [Models,
scenarios, and
projects](https://energyRt.org/articles/scenario-management.md) for the
directory layout and in-memory versus on-disk objects.

`wait = TRUE` returns after the solution is available. A backend that
supports asynchronous execution can return earlier with `wait = FALSE`;
inspect
[`scenario_runs()`](https://energyRt.org/reference/scenario_runs.md)
before trying to read the result.

## Inspecting the stages

When something fails, identify the boundary first.

### Interpolation and declaration

[`interpolate_model()`](https://energyRt.org/reference/interpolate_model.md)
validates names, dimensions, bounds, and relationships while it
constructs `modInp`. Inspect it before blaming the solver:

``` r

scen <- interpolate_model(model, name = "CHECK")
names(scen@modInp)
getData(scen, "pTechCapUp")
```

An error here is usually a model-data or configuration problem. The
[validation article](https://energyRt.org/articles/debugging.md) gives a
systematic checklist.

### Written program and raw output

For backend-level diagnosis, keep the generated files and use the
explicit write/run/read stages supported by that backend:

``` r

scen <- write_model(scen, solver = solver_options$glpk)
scen <- solve_scenario(scen, solver = solver_options$glpk, wait = TRUE)
scen <- read_solution(scen)
```

The run directory contains the generated program or matrix, exchange
files, solver log, and raw output. These are implementation artifacts;
query the decoded scenario rather than parsing them in reports.

### Logs and status

Ask a supported solver preset to write a progress log while diagnosing
numerical or installation problems:

``` r

logged_solver <- with_solver_log(solver_options$julia_highs, "highs.log")
scen <- write_model(scen, solver = logged_solver)
scen <- solve_scenario(scen, solver = logged_solver, wait = TRUE)
```

Check three things in order: process exit status, solver termination
status, and whether a primal solution was decoded. “Executable not
found”, “infeasible”, and “optimal but unreadable output” are different
failures and need different fixes.

## Cross-checking a solution

For a new backend or a material model change:

1.  solve a small deterministic case with GLPK and the target backend;
2.  compare termination status and objective within an explicit
    tolerance;
3.  compare a few structural quantities (capacity, activity, imports,
    storage);
4.  retain both run labels and solver logs.

Barrier or first-order methods can legitimately return objectives that
differ in the last digits, and alternative optima can have the same
objective with different activities. Treat the objective as a first
check, not proof that the solutions are identical.

## Beyond one perfect-foresight solve

A horizon that marks a base year (`newHorizon(base_year = )`) can be
solved in three ways: together with the projection, which is the
default; on its own, with
`interpolate_model(horizon_segment = "base_year")`; or beforehand, with
the solved base year handed to the projection as `base_year_scenario =`.
The source may be the solved scenario, a loaded one, a registered name,
`"name/run"` or a scenario folder, and one that holds no optimal
base-year solution is an error.

``` r

by <- interpolate_model(model, name = "BY", horizon_segment = "base_year")
by <- solve_scenario(by, solver = solver_options$glpk)
by <- save_scenario(by)

prj <- interpolate_model(model, name = "BASE", base_year_scenario = "BY")
```

Base-year calibration, recursive/myopic solving, repeated calendar
samples, and region-by-region sequences change the solution method
rather than the backend. They are covered with subsetting and
aggregation in [Scaling models and alternative
solves](https://energyRt.org/articles/model-size.md). Results, plots,
run selection, and reports are covered in [Results and
reporting](https://energyRt.org/articles/reports.md).
