# Prices of commodities from the duals of the balance

The dual of the commodity balance (`eqBal`) is the change of the
objective per unit of the commodity in a region, year, timeslice and
weather year. The objective counts a timeslice's cost as many times as
the slice occurs in its year (its weight, above 1 on a sampled
calendar), weighs each weather year by its share, and sums each year's
cost times the length of its period, its discount factor and its
objective weight. A dual carries all five factors, so duals of different
slices, weather years and years do not compare. `dual_price()` divides
them out and turns the sign, giving the marginal cost of the commodity
in the model's currency per unit, undiscounted.

## Usage

``` r
dual_price(scen, commodity = NULL, region = NULL, year = NULL)
```

## Arguments

- scen:

  a solved scenario holding the duals of `eqBal`.

- commodity, region, year:

  optional, keep only these.

## Value

a tibble: `comm`, `region`, `year`, `timeslice`, `wyear`, `price`, and
the terms it was computed from: `dual`, `period_length`,
`discount_factor`, `objective_weight`, `timeslice_weight`,
`wyear_weight`, and `decoded` (see
[`getData()`](https://energyRt.org/reference/getData.md)).

## Details

The scenario must have been solved with `duals = TRUE` or with `"eqBal"`
among the names (see
[`solve_scenario()`](https://energyRt.org/reference/solve_model.md)).
Only rows with a non-zero dual are stored, so a commodity, region, year
and timeslice that is absent has a zero price, or belongs to a row the
solve returned no dual for (the solve names those). The timeslice share
is not divided out: the balance is written in the units of the commodity
in that timeslice. A timeslice or weather year of weight zero has no
price (`NA`).

How exact a price is depends on the solve: at a vertex (simplex or
crossover) it is one of the corner's prices; an interior or first-order
solution without crossover spreads a degenerate price over the rows that
share it and carries the solver's tolerance. The printed scenario and
the run's `run.yml` (`duals_returned`) say which.

## See also

[`getData()`](https://energyRt.org/reference/getData.md) for the duals
themselves.

Other solving:
[`check_convergence()`](https://energyRt.org/reference/check_convergence.md),
[`commodity_balance()`](https://energyRt.org/reference/commodity_balance.md),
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
scen <- solve_scenario(scen, solver = solver_options$mm_highs, duals = "eqBal")
dual_price(scen, commodity = "ELC")
} # }
```
