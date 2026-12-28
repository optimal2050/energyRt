# Solve a model with guided perfect foresight

Reaches a full-horizon solution by solving cheap endpoint problems first
and using their capacity as targets for the expensive full solve. Unlike
[`solve_recursive()`](https://energyRt.org/reference/solve_recursive.md),
every subproblem sees the horizon's last milestone, so the transition is
disciplined by where it must arrive rather than by local optimality —
and the final stage is one ordinary full-horizon solve, whose objective
is therefore directly comparable to a true perfect-foresight one.

## Usage

``` r
solve_guided(
  object,
  name = NULL,
  ...,
  horizon = NULL,
  stages = c("endpoint", "pairs", "final"),
  slack = 0.2,
  basis = c("cap", "ncap"),
  mode = c("lo", "fx"),
  calendar_guide = NULL,
  direction = c("backward", "forward"),
  solver = NULL,
  on_infeasible = c("relax", "stop"),
  overwrite = FALSE,
  keep_scenarios = TRUE,
  verbose = isVerbose()
)
```

## Arguments

- object:

  a model object.

- name:

  character, the sequence name (a scenario folder).

- ...:

  passed to
  [`interpolate_model()`](https://energyRt.org/reference/interpolate_model.md)
  for every stage.

- horizon:

  a horizon; defaults to the model's own. At least two milestone years
  are required.

- stages:

  character, which stages to run, in order. Defaults to
  `c("endpoint", "pairs", "final")`; add `"base"` and/or `"transition"`.

- slack:

  numeric in `[0, 1]`, how far below a target the solver may go (the
  bound is `(1 - slack) * target`). `0.2` by default.

- basis:

  `"cap"` (default) or `"ncap"` — see Details.

- mode:

  `"lo"` (default) writes lower bounds; `"fx"` fixes capacity.

- calendar_guide:

  an optional reduced
  [`newCalendar()`](https://energyRt.org/reference/newCalendar.md) used
  for the guide stages (`base`, `endpoint`, `transition`, `pairs`) but
  never for `final`.

- direction:

  `"backward"` (default) or `"forward"`, for the `pairs` stage.

- solver:

  a solver option list; the scenario's default when `NULL`.

- on_infeasible:

  the ladder, not an error policy: `"relax"` (default) retries a stage
  with progressively looser guidance before giving up; `"stop"` fails
  immediately.

- overwrite:

  logical; `FALSE` (default) refuses to run when a variant of the same
  label already exists on disk with a different type or different
  parameters. `TRUE` skips that guard and writes into it.

- keep_scenarios:

  logical, keep each stage's scenario object in the result.

- verbose:

  logical.

## Value

a `guided` object: `stages` (a tibble of what ran), `scenarios`,
`targets`, `ledger`, and `final` — the full-horizon solved scenario.

## Details

Stages, each stored as an own-problem variant of one scenario:

- `"base"` — solve the base year alone and write the result back as
  `stock`, so the past enters later stages as sunk capacity rather than
  being re-optimised.

- `"endpoint"` — solve `{base, last}`. Whatever survives from the base
  year stands; everything else is built at the last milestone. This is
  the end-state fleet. The base-year row is kept so discounting stays
  anchored there.

- `"transition"` — optionally carry the endpoint target across every
  milestone on a reduced `calendar_guide`, cheaply.

- `"pairs"` — refine each interior milestone against the endpoint, via
  [`guided_windows()`](https://energyRt.org/reference/guided_windows.md).

- `"final"` — the deliverable: the full horizon with every accumulated
  target imposed as a bound.

Targets bound the STANDING FLEET (`cap.lo`) by default. `basis = "ncap"`
bounds the yearly build rate instead.

## See also

[`solve_recursive()`](https://energyRt.org/reference/solve_recursive.md),
[`apply_targets()`](https://energyRt.org/reference/apply_targets.md),
[`guided_gap()`](https://energyRt.org/reference/guided_gap.md)

Other solving:
[`check_convergence()`](https://energyRt.org/reference/check_convergence.md),
[`commodity_balance()`](https://energyRt.org/reference/commodity_balance.md),
[`dual_price()`](https://energyRt.org/reference/dual_price.md),
[`energy_balance()`](https://energyRt.org/reference/energy_balance.md),
[`mm_run()`](https://energyRt.org/reference/mm_run.md),
[`read_solution()`](https://energyRt.org/reference/read.md),
[`solve_by_region()`](https://energyRt.org/reference/solve_by_region.md),
[`solve_by_sample()`](https://energyRt.org/reference/solve_by_sample.md),
[`solve_model()`](https://energyRt.org/reference/solve_model.md),
[`solve_recursive()`](https://energyRt.org/reference/solve_recursive.md),
[`with_solver_log()`](https://energyRt.org/reference/with_solver_log.md),
[`write_model()`](https://energyRt.org/reference/write_model.md)

## Examples

``` r
if (FALSE) { # \dontrun{
open_project(tempdir())

topia_elc <- topia$modules$electricity
mod <- newModel("TOPIA", data = topia_elc$repo,
                calendar = topia$modules$calendars$d365_h24_1dps,
                region = topia_elc$regions,
                horizon = topia$modules$horizons$BY2025_50_by10,
                discount = 0.05)
mod <- setGeoscale(mod, topia_elc$geoscale)

# the endpoint first, then each neighbouring pair, then the full horizon
# with the guidance as bounds
res <- solve_guided(mod, name = "GUIDED", slack = 0.2,
                    solver = solver_options$glpk)
sum(getData(res$final, "vObjective", merge = TRUE)$value)
} # }
```
