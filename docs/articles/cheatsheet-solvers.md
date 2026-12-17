# Cheat sheet: Backends & solvers

From a scenario to a solver and back: routes, `solver_options` presets,
paths, run folders and logs

[PDF, A4, 2
pages](https://energyRt.org/cheatsheets/energyRt-cheatsheet-solvers.pdf)
· energyRt 0.91.5.9026 (dev) · 2026-12-15

Routes and what each needs

|  |  |  |
|----|----|----|
| **\`lang\`** | **needs installed** | **presets** |
| `GLPK` | `glpsol`: the *glpsol* R package, Rtools on Windows, or a system GLPK | `glpk` |
| `GAMS` | GAMS with a licence; for GDX exchange the R package *gamstransfer* | `gams_*` |
| `JuMP` | Julia + JuMP, Arrow, ProgressMeter and the solver's package: HiGHS, Cbc, GLPK, CPLEX; cuOpt (Linux only) | `julia_*` |
| `PYOMO` | Python + pyomo, pandas, pyarrow; *highspy* for HiGHS; the `cbc` / `glpsol` executables; CPLEX | `pyomo_*` |
| `mm` | the *multimod* package (writes the MPS matrix) + the R *highs* package; Julia with HiGHS.jl for `mm_julia_*`; cuOpt in WSL on an NVIDIA GPU for `mm_cuopt_wsl*` | `mm_*` |
| NEOS | the R packages *httr2*, *xml2* and an email; a GAMS text job needs no local GAMS | `neos_*` |
| solve service | the *mmcloud* package and an API token: the matrix is built locally, solved on the GPU queue by the solver it chooses | `mmcloud` |

One formulation, maintained in each language. A preset is data only:
choosing it does not check the toolchain --
[`en_check_dependencies()`](https://energyRt.org/reference/en_check.html)
does.

The round trip

``` r
scen <- interpolate_model(mod,
  name = "BASE")
scen <- write_model(scen,
  solver = solver_options$glpk)
scen <- solve_scenario(scen)
scen <- read_solution(scen)
scen <- save_scenario(scen)
```

Write, run, read: each stage can be stopped, inspected or moved to
another machine.

``` r
scen <- solve_model(mod, name = "BASE",
  solver = solver_options$mm_highs)
```

The three stages in one call.

Solver selection

- `solver =` of the call, else
- the scenario's own (`scen@settings@solver`), else
- [`get_default_solver()`](https://energyRt.org/reference/default_solver.html)
  -- by default `glpk`.

``` r
get_default_solver()$name
```

``` out
[1] "glpk"
```

``` r
old <- set_default_solver(
  solver_options$julia_highs_barrier)
```

The setter returns the previous default. A session default is invisible
in a saved script: pass `solver =` where it matters.

Solve

[`solve_model`](https://energyRt.org/reference/solve_model.html)`(object, name, solver, ondisk, fold, ...)`

Interpolate a model and solve it; a scenario already interpolated is
solved as it is.

[`solve_scenario`](https://energyRt.org/reference/solve_model.html)`(object, solver, force, variant, wait, invisible, log, round, …)`

Solve an interpolated scenario into a run folder.

``` r
scen <- solve_scenario(scen,
  solver = solver_options$glpk,
  run = "glpk-tight", force = TRUE,
  run.conflict = "suffix",
  verbose = FALSE)
```

`run =` labels the run (default: the preset `name`); `run.conflict`:
`"overwrite"`, `"suffix"` or `"error"`; `verbose = FALSE` silences
progress and the solver console.

|                     |                                                     |
|---------------------|-----------------------------------------------------|
| `wait = FALSE`      | launch detached and return; the run stays `running` |
| `invisible = FALSE` | the solver gets a console of its own                |
| `round = TRUE`      | snap values below `round_tol` to 0 on the way out   |
| `solver.dir =`      | an external folder, no run record                   |
| `transient = TRUE`  | a throwaway folder, deleted after                   |

``` r
scen <- solve_scenario(scen,
  run = "bg", wait = FALSE)
scen <- read_solution(scen, run = "bg",
  wait = TRUE, save = TRUE)
```

Detached: GLPK, GAMS, Pyomo, JuMP; a matrix run is started as
`Rscript solve.R`.

Installation checks

[`en_check_dependencies`](https://energyRt.org/reference/en_check.html)`(solver_pkgs, solve)`

A status table per backend: found, version, path, next step. Read-only.

[`en_check_solve`](https://energyRt.org/reference/en_check.html)`(backends, timeout)`

Solves a tiny model (objective 8) on each configured backend; GAMS only
when named.

One backend each, a one-row table:
[`en_check_glpk()`](https://energyRt.org/reference/en_check.html),
[`en_check_gams()`](https://energyRt.org/reference/en_check.html),
[`en_check_julia()`](https://energyRt.org/reference/en_check.html),
[`en_check_julia_pkgs()`](https://energyRt.org/reference/en_check.html),
[`en_check_python()`](https://energyRt.org/reference/en_check.html),
[`en_check_pyomo()`](https://energyRt.org/reference/en_check.html).

[`en_setup`](https://energyRt.org/reference/en_setup.html)`(ref)`

OS, Linux system libraries, both check tables.

[`en_install_deps`](https://energyRt.org/reference/en_install_deps.html)`(julia, python, r, recheck)`

The Julia, Python and R libraries for the runtimes found.

Paths to the toolchains

[`set_solver_path`](https://energyRt.org/reference/solver_path.html)`(backend, path)`

`"gams"`, `"glpk"`, `"python"`, `"julia"`: the folder holding the
executable; `NULL` clears it.

[`get_solver_path`](https://energyRt.org/reference/solver_path.html)`(backend)`

Set or get the path to a solver toolchain

|  |  |
|----|----|
| [`set_glpk_path()`](https://energyRt.org/reference/solver.html) | [`get_glpk_path()`](https://energyRt.org/reference/solver.html) |
| [`set_gams_path()`](https://energyRt.org/reference/solver.html) | [`get_gams_path()`](https://energyRt.org/reference/solver.html) |
| [`set_julia_path()`](https://energyRt.org/reference/solver.html) | [`get_julia_path()`](https://energyRt.org/reference/solver.html) |
| [`set_python_path()`](https://energyRt.org/reference/solver.html) | [`get_python_path()`](https://energyRt.org/reference/solver.html) |
| [`set_gdxlib_path()`](https://energyRt.org/reference/energyRt-deprecated.html) | deprecated: GDX goes through *gamstransfer*, nothing reads it |

Unset, GLPK looks for the *glpsol* package, then `PATH` and known places
(Rtools); GAMS, Julia and Python are called by bare name on `PATH`. A
path is needed only to override that, e.g. to pick one of several GAMS
versions.

``` r
set_julia_path("~/.juliaup/bin/")
set_python_path("~/.conda/envs/energyRt")
```

Persistent settings

[`en_config_path`](https://energyRt.org/reference/en_config.html)`(global)`

The config file: user-wide under
[`tools::R_user_dir()`](https://rdrr.io/r/tools/userdir.html), or
`./.energyRt.yml` with `global = FALSE`.

[`en_config_write`](https://energyRt.org/reference/en_config.html)`(config, global, …)`

Write every option that differs from its default.

[`en_config_show`](https://energyRt.org/reference/en_config_show.html)`()`

What is in effect, and where each value came from.

An option is looked up as an R option (`energyRt.gams_path`), an
environment variable (`ENERGYRT_GAMS_PATH`), the config file, the
default.

Run status

|  |  |
|----|----|
| `written` | files written, not solved |
| `running` | the solver is (or was last seen) at work |
| `solved` | optimal, with an objective |
| `finished` | ran, solution not read back |
| `not-optimal` | no usable solution; also `failed`, `interrupted` |
| `abandoned` | released by [`clear_run()`](https://energyRt.org/reference/clear_run.html) |
| `unknown` | optimal without an objective, or no readable `run.yml` |

[`scenario_runs`](https://energyRt.org/reference/scenario_runs.html)`(object)`

Every run: status, solver, time, peak memory, objective, `active`,
`stale`.

[`scenario_run_info`](https://energyRt.org/reference/scenario_runs.html)`(object, run)`

One run's full `run.yml`.

[`clear_run`](https://energyRt.org/reference/clear_run.html)`(object, run, …)`

Release a run left `running` by a dead process.

Logs and clean-up

Every backend is asked to log natively: `log = TRUE` (default) writes
`solver.log` beside `run.yml`, a string names the file, `FALSE` turns it
off.

[`with_solver_log`](https://energyRt.org/reference/with_solver_log.html)`(opts, file)`

JuMP/HiGHS: a followable iteration log; other routes are returned
unchanged, with a warning.

``` r
with_solver_log(
  solver_options$julia_highs_barrier,
  "highs.log")$name
```

``` out
[1] "julia_highs_barrier+log"
```

[`drop_solver_outputs`](https://energyRt.org/reference/drop_solver_outputs.html)`(object, runs, dry_run, …)`

Delete the regenerable files of runs (sources, `input/`, logs, imported
`output/`); a dry run by default.

[`drop_scenario_run`](https://energyRt.org/reference/scenario_runs.html)`(object, run, force)`

Delete a whole run.

Failed solves

Check in order: the process exit status, the solver's termination
status, whether a primal solution was decoded. *Executable not found*,
*infeasible* and *optimal but unreadable output* are different failures
with different fixes.

NEOS

[`set_neos_email`](https://energyRt.org/reference/neos_email.html)`(email)`

Required for submission; also exported as `NEOS_EMAIL` for the Pyomo
route.

[`get_neos_email`](https://energyRt.org/reference/neos_email.html)`()`

NEOS submission email

[`neos_ping`](https://energyRt.org/reference/neos.html)`(timeout)`

Whether the server responds.

[`neos_list_solvers`](https://energyRt.org/reference/neos.html)`(category, …)`

`"lp"`, `"milp"`, ...: `solver:inputMethod` strings.

- Free for academic and non-commercial use; jobs are public and stored
  -- no confidential data. About 3 GB RAM, 8 h per job.
- `neos_gams_*` inline the data as text: small models only;
  `neos_gams_gdx_*` send it as compressed GDX (*gamstransfer* here).
- `neos_pyomo_*` build the Pyomo model here and send the solve.

Speed and accuracy

- `solve_model(fold = TRUE)`,
  `interpolate_model(fold =, sparse =, prune =)`: a smaller problem, the
  same answer by construction.
- `_barrier`: interior point without crossover -- no vertex solution;
  duals are interior-point duals. `_xover` / `_crossover` recover a
  vertex at the cost of an extra solve.
- PDLP (`_pdlp`, cuOpt): first-order, approximate duals. cuOpt returns
  duals through its Python interface (`_py` presets); its command line
  returns levels only.
- `solve_model(duals = TRUE)` keeps the duals of the constraints and the
  reduced costs; `duals = "eqBal"` or a custom constraint's name keeps
  those. See the *Results* sheet.
- `solve_model(exclude = )` leaves limits out of the written model:
  `"cumulative"`, the name of a reserve limit, or the name of a custom
  constraint;
  [`verify_solution()`](https://energyRt.org/reference/verify_solution.html)
  reports by how much the solution exceeds them.
- `_hipo` needs Julia's HiGHS build: the R *highs* and *highspy* builds
  fall back to `choose`.
- `_bs3`: for models in MW, MWh, EUR, where HiGHS warns of large bounds
  -- not for GW/GWh/MEUR.
- `pyomo_highs_barrier` hangs on HiGHS 1.7.2: use a current *highspy*.
- Barrier and first-order runs may differ from simplex in the last
  digits; alternative optima share an objective with different
  activities.

Preset names

**route** `_` **solver** `_` **method** `_` **place**:
`julia_highs_barrier`, `gams_gdx_cplex`, `mm_cuopt_wsl_crossover`.
Routes: `glpk`, `pyomo_`, `julia_`, `gams_`, `mm_`, `neos_`; solvers:
`cbc`, `glpk`, `cplex`, `highs`, `cuopt`.

|                     |                                            |
|---------------------|--------------------------------------------|
| `_barrier`          | interior point, crossover off              |
| `_simplex`          | simplex                                    |
| `_parallel`         | multi-threaded settings                    |
| `_hipo`, `_ipx`     | a HiGHS interior-point code by name        |
| `_pdlp`, `_hipdlp`  | first-order (PDLP)                         |
| `_concurrent`       | cuOpt: PDLP, barrier and dual simplex race |
| `_crossover`        | recover a vertex solution; `_xover` too    |
| `_bs3`              | bounds scaled by 2^-3 inside HiGHS         |
| `_wsl`              | cuOpt on a local GPU through WSL           |
| `_cloud`            | cuOpt on a rented GPU                      |
| `_py`               | cuOpt through its Python interface         |
| `_mps`              | write the matrix, do not solve             |
| `csv`, `gdx`        | GAMS exchange: text or GDX                 |
| `_sqlite`, `_rdata` | legacy exchange containers                 |

Contents of a run folder

``` r
scenario_runs(scen)[,
  c("run", "status", "lang")]
```

``` out
# A tibble: 3 × 3
  run         status  lang 
  <chr>       <chr>   <chr>
1 glpk        written GLPK 
2 julia_highs written JuMP 
3 mm_highs    written mm   
```

``` r
run <- function(r) list.files(
  file.path(scen@path, "runs", r))
run("glpk")
```

``` out
 [1] "energyRt.dat" "energyRt.mod"
 [3] "inc1"         "inc2"        
 [5] "inc3"         "inc4"        
 [7] "inc5"         "output"      
 [9] "run.yml"      "solver.csv"  
```

``` r
run("mm_highs")
```

``` out
 [1] "matrix_check.yml"        
 [2] "model.mps"               
 [3] "model_codes.csv"         
 [4] "model_col_index.parquet" 
 [5] "model_dim_names.csv"     
 [6] "model_eliminated.parquet"
 [7] "model_objective.csv"     
 [8] "model_row_index.parquet" 
 [9] "model_subst"             
[10] "model_symbols.csv"       
…
```

`run.yml`: solver, command, start and end, status, objective, host;
`solver.csv`: the solver identity; `input/`: exchange tables (JuMP,
Pyomo); `output/`: the raw dump; `modOut/`: the imported solution store.

The families

|  |  |
|----|----|
| `glpk` | GLPK, MathProg |
| `pyomo_*` | `cbc`, `glpk`, `cplex[_barrier]`, `highs[_barrier]`, `mps`, `cbc_sqlite` |
| `julia_*` | `highs` + `_simplex`, `_parallel`, `_barrier[_bs3]`, `_hipo[_xover|_bs3]`, `_ipx`, `_pdlp`, `_hipdlp`, `_rdata`; `cuopt` + `_concurrent`, `_pdlp`, `_crossover`; `cbc`, `glpk`, `cplex[_barrier]`, `mps` |
| `gams_*` | `csv_` or `gdx_` + `cplex`, `cbc`; `gdx_cplex_barrier`, `gdx_cplex_parallel` |
| `mm_*` | `highs[_barrier[_bs3]]`, `julia_highs_barrier[_bs3]`, `cuopt_wsl[_crossover]`, `cuopt_wsl_py` |
| `mmcloud` | the GPU queue *mmcloud* sends to; `mm_solver = "auto"`, `gpu_*` settings passed on |
| `neos_*` | `pyomo_cplex[_barrier]`, `pyomo_cbc`, `gams_[gdx_]cplex[_barrier]`, `gams_[gdx_]cbc` |

Outside R

[`write_model`](https://energyRt.org/reference/write_model.html)`(object, solver.dir, solver, log, …)`

Write the model and its data, do not solve; the run is recorded
`written`, and
[`solve_scenario()`](https://energyRt.org/reference/solve_model.html)
runs it later without writing again.

``` r
glpsol -m energyRt.mod -d energyRt.dat
gams energyRt.gms
julia energyRt.jl
python energyRt.py
Rscript --vanilla solve.R     # mm
```

GLPK, GAMS, JuMP, Pyomo, matrix: run in the run folder; the exact
command is `scenario_run_info(scen, run)$cmdline`.

[`mm_run`](https://energyRt.org/reference/mm_run.html)`(dir, verbose, stream, …)`

Solve a written matrix from its `solve.yml`, in a process of its own.

``` r
scen <- read_solution(scen, run = "glpk",
  save = TRUE)
scen <- read_solution(scen,
  solver.dir = "path/to/copied/run")
```

`run =` a recorded run; `solver.dir =` a folder solved elsewhere (a
cluster, a rented GPU).
[`write_script()`](https://energyRt.org/reference/energyRt-deprecated.html)
is the deprecated name of
[`write_model()`](https://energyRt.org/reference/write_model.html).

Fields of a preset

``` r
p <- solver_options$mm_highs_barrier
data.frame(value = unlist(p))
```

``` out
                                       value
name                        mm_highs_barrier
lang                                      mm
solver                                 HiGHS
backend                                   mm
mm_solver                              highs
where                                  local
highs_options.presolve                    on
highs_options.solver                     ipm
highs_options.run_crossover              off
```

|  |  |
|----|----|
| `name` | preset id; the default run label |
| `lang` | `GLPK`, `GAMS`, `JuMP`, `PYOMO`, `mm` |
| `solver` | the solver inside the route |
| `backend` | `"mm"`: solve through a matrix; `"neos"`: submit to NEOS |
| `*_format` | `export_format`, `import_format`: `"GDX"` for GAMS; legacy `"SQLite"`, `"RData"`, `"csv"`; unset: the `exchange_format` option |
| `inc1`…`inc5` | code pasted at five fixed points of the generated model; options go in `inc3` (JuMP, GAMS) or `inc4` (Pyomo) |
| `inc_solver` | the solver-selection code itself; not together with `solver` |
| `cmdline` | the command that runs the model; filled by the writer when empty |
| `wait` | default of `wait =`; likewise `invisible`, `log` |
| `mm_solver` | `"highs"`, `"julia_highs"`, `"cuopt"`; `"auto"` with `service`: the service chooses |
| `where` | `"local"`, `"wsl"` |
| `service` | `"default"`: the solve is sent to the GPU queue *mmcloud* chooses; `service_urgency`, `service_poll`, `service_max_wait` |
| `highs_options` | named list handed to HiGHS as is |
| `keep_mps` | `TRUE` keeps the matrix after decoding |
| `gpu_*` | cuOpt: `gpu_method`, `gpu_time_limit`, `gpu_solver_options`, `gpu_api`, … |
| `neos_*` | `neos_solver`, `neos_category` |
| `files` | named list: extra files written into the run folder, name = file name, value = its lines |

Cross-check a backend

A small case on GLPK and on the new backend: status and objective within
a stated tolerance, then capacity, activity, imports, storage. Keep both
runs and logs.

[`compare_solve_settings`](https://energyRt.org/reference/compare_solve_settings.html)`(object, settings, solvers, …)`

Objective, time, status and disagreement across solvers or settings.

``` r
compare_solve_settings(mod,
  settings = list(default = list()),
  solvers = list(
    glpk = solver_options$glpk,
    highs = solver_options$mm_highs))
```

A custom solver

Copy a preset, change the copy, give it a `name` of its own: the run
folder is named after it.

``` r
my <- solver_options$mm_highs_barrier
my$name <- "highs_ipm_nopresolve"
my$highs_options$presolve <- "off"
unlist(my$highs_options)
```

``` out
     presolve        solver run_crossover 
        "off"         "ipm"         "off" 
```

``` r
jl <- solver_options$julia_highs
jl$name <- "julia_highs_1h"
jl$inc3 <- c(jl$inc3, paste0(
  'set_attribute(model, ',
  '"time_limit", 3600.0)'))
noquote(jl$inc3)
```

``` out
[1] set_attribute(model, "time_limit", 3600.0)
```

JuMP options: Julia lines in `inc3`. Pyomo: Python lines in `inc4`
(`opt.options[...]`).

``` r
g <- solver_options$gams_gdx_cplex
g$name <- "gams_cplex_ipm"
g$inc3 <- paste("energyRt.OptFile = 1;",
  "$onecho > cplex.opt", "lpmethod 4",
  "solutiontype 2", "$offecho",
  sep = "\n")
```

GAMS: statements in `inc3`, here a CPLEX option file (barrier, no
crossover).

Pass the copy as any preset (`solver = my`). A field no writer reads is
ignored without a message; the former `hf_*` names are refused on the
matrix route.

Exchange files

JuMP and Pyomo read the data from `input/` and write the solution to
`output/` in the format of an option; a preset's `export_format` /
`import_format` override it.

[`set_exchange_format`](https://energyRt.org/reference/exchange_format.html)`(format)`

`"feather"` (Arrow IPC), `"parquet"` (Pyomo only: Julia's Arrow.jl reads
IPC), `"csv"`.

[`set_exchange_compression`](https://energyRt.org/reference/exchange_format.html)`(codec)`

`"zstd"`, `"lz4"`, `"uncompressed"`.

``` r
get_exchange_format()
```

``` out
[1] "feather"
```

See also: [Workflow &
scenarios](https://energyRt.org/articles/cheatsheet-workflow.html) ·
[Diagnostics](https://energyRt.org/articles/cheatsheet-diagnostics.html)
· [At a
glance](https://energyRt.org/articles/cheatsheet-at-a-glance.html) ·
[multimod](https://optimal2050.github.io/multimod/r/articles/cheatsheet-multimod.html)
