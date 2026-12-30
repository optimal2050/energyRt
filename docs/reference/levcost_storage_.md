# Levelized cost of storage

Called through [`levcost()`](https://energyRt.org/reference/levcost.md)
on a `storage` object. See `vignette("levcost")` for the metric; the
header of its section in `R/levcost.R` for the algebra.

## Usage

``` r
levcost_storage_(
  object,
  comm = NULL,
  cycles = 365,
  price = NULL,
  repo = NULL,
  discount = 0.05,
  base_year = NULL,
  horizon = NULL,
  region = NULL,
  solver = solver_options$glpk,
  method = c("auto", "analytic", "solve"),
  levies = TRUE,
  tax = NULL,
  subsidy = NULL,
  verbose = isVerbose(),
  ...
)
```

## Arguments

- object:

  A `storage` object.

- comm:

  Commodity to price the output in. Defaults to the discharged
  commodity.

- cycles:

  Full charge/discharge cycles per year. A store's levelized cost is
  inversely proportional to how hard it is worked, and no slot carries
  that, so it is an argument. `365` is one cycle a day.

- price:

  Price of the charging commodity, per unit: one number, or one per year
  of the horizon. Named values price the auxiliary inputs too (`@aeff`,
  `*2ainp`), which add to the component `input`; an auxiliary output
  (`*2aout`) named here earns its price, the component `export`
  (negative).

- repo:

  Commodity, supply, tax and subsidy objects. A supply gives the price
  of an input that is not in `price`; without either it is `0`.

- discount, base_year, horizon, region, solver, method, levies, tax,
  subsidy, verbose:

  As in [`levcost()`](https://energyRt.org/reference/levcost.md) for a
  technology.

- ...:

  Ignored, for signature compatibility with the technology method.

## Value

A `levcost` object – the same shape the technology method returns.
