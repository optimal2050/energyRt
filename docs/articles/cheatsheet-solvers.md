# Cheat sheet: Backends & solvers

From a scenario to a solver and back: routes, `solver_options` presets,
paths, run folders and logs

[PDF, A4, 2
pages](https://energyRt.org/cheatsheets/energyRt-cheatsheet-solvers.pdf)
· energyRt 0.91.5.9028 (dev) · 2026-12-19

Routes and what each needs

|  |  |  |
|----|----|----|
| **\`lang\`** | **needs installed** | **presets** |
| `GLPK` | `glpsol`: the *glpsol* R package, Rtools on Windows, or a system GLPK | `glpk` |
| `GAMS` | GAMS with a licence; for GDX exchange the R package *gamstransfer* | `gams_*` |
| `JuMP` | Julia + JuMP, Arrow, ProgressMeter and the solver's package: HiGHS, Cbc, GLPK, CPLEX; cuOpt (Linux only) | `julia_*` |
| `PYOMO` | Python + pyomo, pandas, pyarrow; *highspy* for HiGHS; the `cbc` / `glpsol` executables; CPLEX | `pyomo_*` |
| `mm` | the *multimod* package (writes the MPS matrix) + the R *highs* package; Julia with HiGHS.jl for `mm_julia_*`; cuOpt in WSL on an NVIDIA GPU for `mm_cuopt_wsl*` | `mm_*` |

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

``` r
scen <- solve_model(mod, name = "BASE",
  solver = solver_options$mm_highs)
```

Solver selection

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

Solve

[`solve_model`](https://energyRt.org/reference/solve_model.html)`(object, name, solver, ondisk, fold, ...)`

Solve a model or an interpolated scenario

[`solve_scenario`](https://energyRt.org/reference/solve_model.html)`(object, solver, force, variant, wait, invisible, log, round, …)`

Solve a model or an interpolated scenario

``` r
scen <- solve_scenario(scen,
  solver = solver_options$glpk,
  run = "glpk-tight", force = TRUE,
  run.conflict = "suffix",
  verbose = FALSE)
```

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

Installation checks

[`en_check_dependencies`](https://energyRt.org/reference/en_check.html)`(solver_pkgs, solve)`

Detect external solver software and dependencies

[`en_check_solve`](https://energyRt.org/reference/en_check.html)`(backends, timeout)`

Detect external solver software and dependencies

[`en_setup`](https://energyRt.org/reference/en_setup.html)`(ref)`

Set up energyRt after installation

[`en_install_deps`](https://energyRt.org/reference/en_install_deps.html)`(julia, python, r, recheck)`

Install the energyRt dependency library layer

Paths to the toolchains

[`set_solver_path`](https://energyRt.org/reference/solver_path.html)`(backend, path)`

Set or get the path to a solver toolchain

[`get_solver_path`](https://energyRt.org/reference/solver_path.html)`(backend)`

Set or get the path to a solver toolchain

|  |  |
|----|----|
| [`set_glpk_path()`](https://energyRt.org/reference/solver.html) | [`get_glpk_path()`](https://energyRt.org/reference/solver.html) |
| [`set_gams_path()`](https://energyRt.org/reference/solver.html) | [`get_gams_path()`](https://energyRt.org/reference/solver.html) |
| [`set_julia_path()`](https://energyRt.org/reference/solver.html) | [`get_julia_path()`](https://energyRt.org/reference/solver.html) |
| [`set_python_path()`](https://energyRt.org/reference/solver.html) | [`get_python_path()`](https://energyRt.org/reference/solver.html) |
| [`set_gdxlib_path()`](https://energyRt.org/reference/energyRt-deprecated.html) | deprecated: GDX goes through *gamstransfer*, nothing reads it |

``` r
set_julia_path("~/.juliaup/bin/")
set_python_path("~/.conda/envs/energyRt")
```

Persistent settings

[`en_config_path`](https://energyRt.org/reference/en_config.html)`(global)`

The energyRt configuration file

[`en_config_write`](https://energyRt.org/reference/en_config.html)`(config, global, …)`

The energyRt configuration file

[`en_config_show`](https://energyRt.org/reference/en_config_show.html)`()`

Show the effective energyRt configuration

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

List, inspect, and drop a scenario's runs

[`scenario_run_info`](https://energyRt.org/reference/scenario_runs.html)`(object, run)`

List, inspect, and drop a scenario's runs

[`clear_run`](https://energyRt.org/reference/clear_run.html)`(object, run, …)`

Release a run that is marked running

Logs and clean-up

[`with_solver_log`](https://energyRt.org/reference/with_solver_log.html)`(opts, file)`

Send the solver's progress log to a file

``` r
with_solver_log(
  solver_options$julia_highs_barrier,
  "highs.log")$name
```

``` out
[1] "julia_highs_barrier+log"
```

[`drop_solver_outputs`](https://energyRt.org/reference/drop_solver_outputs.html)`(object, runs, dry_run, …)`

Delete the regenerable part of a solve

[`drop_scenario_run`](https://energyRt.org/reference/scenario_runs.html)`(object, run, force)`

List, inspect, and drop a scenario's runs

NEOS

[`set_neos_email`](https://energyRt.org/reference/neos_email.html)`(email)`

NEOS submission email

[`get_neos_email`](https://energyRt.org/reference/neos_email.html)`()`

NEOS submission email

[`neos_ping`](https://energyRt.org/reference/neos.html)`(timeout)`

NEOS Server client (query the remote solver service)

[`neos_list_solvers`](https://energyRt.org/reference/neos.html)`(category, …)`

NEOS Server client (query the remote solver service)

Preset names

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
 [8] "model_row_dim_names.csv" 
 [9] "model_row_index.parquet" 
[10] "model_subst"             
…
```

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

Write a scenario's model and data files for a solver

``` r
glpsol -m energyRt.mod -d energyRt.dat
gams energyRt.gms
julia energyRt.jl
python energyRt.py
Rscript --vanilla solve.R     # mm
```

[`mm_run`](https://energyRt.org/reference/mm_run.html)`(dir, verbose, stream, …)`

Solve a written matrix in its own process

``` r
scen <- read_solution(scen, run = "glpk",
  save = TRUE)
scen <- read_solution(scen,
  solver.dir = "path/to/copied/run")
```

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

[`compare_solve_settings`](https://energyRt.org/reference/compare_solve_settings.html)`(object, settings, solvers, …)`

Compare interpolation settings AND solvers for a model

``` r
compare_solve_settings(mod,
  settings = list(default = list()),
  solvers = list(
    glpk = solver_options$glpk,
    highs = solver_options$mm_highs))
```

A custom solver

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

``` r
g <- solver_options$gams_gdx_cplex
g$name <- "gams_cplex_ipm"
g$inc3 <- paste("energyRt.OptFile = 1;",
  "$onecho > cplex.opt", "lpmethod 4",
  "solutiontype 2", "$offecho",
  sep = "\n")
```

Exchange files

[`set_exchange_format`](https://energyRt.org/reference/exchange_format.html)`(format)`

Solver data-exchange options

[`set_exchange_compression`](https://energyRt.org/reference/exchange_format.html)`(codec)`

Solver data-exchange options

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
