# Check how a solve converged

Reads the convergence tables of a run and turns them into findings:
whether the solver finished, where the remaining infeasibility sits,
which prices and values had not settled, and what to look at next.

## Usage

``` r
check_convergence(
  object,
  run = NULL,
  source = c("auto", "diagnostics", "solution"),
  matrix = FALSE,
  top = 10,
  full_paths = NULL,
  verbose = isVerbose()
)
```

## Arguments

- object:

  a scenario, or the folder of a run.

- run:

  the run to read when the scenario has several; the run the scenario
  holds by default.

- source:

  `"diagnostics"` reads the tables of the run, `"solution"` rebuilds
  them from the solution file; `"auto"` takes the tables when the run
  has them and the solution otherwise.

- matrix:

  `TRUE` reads the matrix of the run to form the row activities a
  solution file lacks. Only with the solution as the source.

- top:

  the number of groups named in a finding.

- full_paths:

  `TRUE` prints the folder of the run in full; `FALSE` names the project
  and the run inside it. `options(energyRt.full_paths = )` by default.

- verbose:

  `FALSE` returns the result without printing it.

## Value

an object of class `convergence_check`, invisibly: `findings` (a data
frame with `level`, `topic`, `finding`, `suggestion`), `final` (the
solver's closing figures), `state`, `notes`, and the tables (`trend`,
`equations`, `variables`, `years`, `worst_rows`, `worst_cols`,
`constraints`, `moved_rows`, `moved_cols`), and `log_trend`, the
iteration table of the solver log. `NULL` tables were not available for
the run.

## Details

The tables are in the `diagnostics` folder of the run. A solve on the
queue service writes them when the solver options ask for diagnostics
(the default of that preset). The final figures and the iteration trend
are also read from `solver.log` when the solver writes an iteration
table there.

A run on the matrix route (`lang = "mm"`) without that folder gets the
same tables for its final point from the stored solution file and the
index files of the matrix (`source = "solution"`): the residual of each
row and column by equation, variable and year, the worst rows and
columns, and the small constraints with their duals. There is no history
there, so nothing on what moved between iterations. The dual side needs
a solve with `duals = TRUE` on a solver that returns them. A solver that
writes no row activities (cuOpt) gives the primal side only with
`matrix = TRUE`, which reads the matrix once and holds it in memory.

Residuals in the tables are absolute, in the units of the model, while a
solver stops on relative ones: a run can be optimal for the solver and
still show rows that are met only within a few units.

When the tables come from a presolved problem (`state$duals_complete` is
`FALSE`) their dual-side figures are overstated, and the findings say so
instead of naming columns.

## See also

[`check_matrix()`](https://energyRt.org/reference/check_matrix.md),
[`verify_solution()`](https://energyRt.org/reference/verify_solution.md),
[`check_feasibility()`](https://energyRt.org/reference/check_feasibility.md)

Other solving:
[`commodity_balance()`](https://energyRt.org/reference/commodity_balance.md),
[`dual_price()`](https://energyRt.org/reference/dual_price.md),
[`energy_balance()`](https://energyRt.org/reference/energy_balance.md),
[`mm_run()`](https://energyRt.org/reference/mm_run.md),
[`read_solution()`](https://energyRt.org/reference/read.md),
[`solve_by_region()`](https://energyRt.org/reference/solve_by_region.md),
[`solve_by_sample()`](https://energyRt.org/reference/solve_by_sample.md),
[`solve_guided()`](https://energyRt.org/reference/solve_guided.md),
[`solve_model()`](https://energyRt.org/reference/solve_model.md),
[`solve_recursive()`](https://energyRt.org/reference/solve_recursive.md),
[`with_solver_log()`](https://energyRt.org/reference/with_solver_log.md),
[`write_model()`](https://energyRt.org/reference/write_model.md)

## Examples

``` r
if (FALSE) { # \dontrun{
chk <- check_convergence(scen)
chk$findings
chk$equations
# a run folder, without loading the scenario
check_convergence("projects/demo/scenarios/REF/runs/mmcloud")
} # }
```
