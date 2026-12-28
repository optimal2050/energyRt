# Solve a written matrix in its own process

Solves the `model.mps` of a run directory and decodes it into `output/`,
taking the solver, the machine and the control options from the
`solve.yml` that the write phase leaves beside the matrix. This is what
`solve_scenario(wait = FALSE)` launches with `Rscript`, and what to run
by hand to solve a staged model out of band:

    Rscript --vanilla solve.R        # the driver written beside the matrix

Nothing is carried over from the session that wrote the matrix – the
directory is the whole input – so the solve does not sit on top of the
build's heap. The process uses the INSTALLED energyRt, which need not be
the one that wrote the matrix.

## Usage

``` r
mm_run(
  dir = ".",
  verbose = TRUE,
  stream = TRUE,
  continue = FALSE,
  min_vram_gb = NULL,
  gpu_class = NULL
)
```

## Arguments

- dir:

  the run directory, holding `model.mps` and `solve.yml`.

- verbose:

  print the stages and the solver's progress.

- stream:

  solve in a process of its own and print the solver's log as it is
  written, which is the only live view of a HiGHS solve – the `highs`
  package surfaces none of the solver's own output. `FALSE` solves in
  this process, leaving the log to be read afterwards (or followed by
  hand).

- continue:

  for a solve service: go on from the job already recorded in the
  directory (`cloud_job.yml`) instead of collecting its result. A job
  that stopped at its time limit runs its next round from where it
  stopped; one that finished with its solver state kept (`keep_state` on
  the preset) is followed by a job that starts from that solved point;
  any other is run once more from the start. The service solves the
  matrix it holds, so nothing is uploaded; a matrix it no longer keeps
  is sent and solved from the start. `FALSE` (the default) collects the
  recorded job, or sends the matrix when no job is recorded for it.

- min_vram_gb, gpu_class:

  for a solve service: the GPU the job needs, in place of the preset's
  (see
  [solver_options](https://energyRt.org/reference/solver_options.md)),
  e.g. `gpu_class = "V3"` after a job ran out of memory. The service
  already queues such a job again for a larger GPU when it has one.

## Value

the solver's status, invisibly.

## Solving a written matrix again

Nothing is interpolated or written again: the run directory holds the
matrix and the solve settings.

    mm_run(dir, continue = TRUE, gpu_class = "V3")
    scen <- read_solution(scen, run = "<run>", save = TRUE)

## See also

[`write_model()`](https://energyRt.org/reference/write_model.md) to
produce the directory,
[`read_solution()`](https://energyRt.org/reference/read.md) to collect
it.

Other solving:
[`check_convergence()`](https://energyRt.org/reference/check_convergence.md),
[`commodity_balance()`](https://energyRt.org/reference/commodity_balance.md),
[`dual_price()`](https://energyRt.org/reference/dual_price.md),
[`energy_balance()`](https://energyRt.org/reference/energy_balance.md),
[`read_solution()`](https://energyRt.org/reference/read.md),
[`solve_by_region()`](https://energyRt.org/reference/solve_by_region.md),
[`solve_by_sample()`](https://energyRt.org/reference/solve_by_sample.md),
[`solve_guided()`](https://energyRt.org/reference/solve_guided.md),
[`solve_model()`](https://energyRt.org/reference/solve_model.md),
[`solve_recursive()`](https://energyRt.org/reference/solve_recursive.md),
[`with_solver_log()`](https://energyRt.org/reference/with_solver_log.md),
[`write_model()`](https://energyRt.org/reference/write_model.md)
