# Levelized cost of transmission

Called through [`levcost()`](https://energyRt.org/reference/levcost.md)
on a `trade` object. The metric is cost per unit ARRIVING in the
receiving region, summed over both endpoints' capital and fixed charges
– see the header of its section in `R/levcost.R` for why both endpoints
pay.

## Usage

``` r
levcost_trade_(
  object,
  comm = NULL,
  route = NULL,
  utilisation = NULL,
  price = NULL,
  repo = NULL,
  discount = 0.05,
  base_year = NULL,
  horizon = NULL,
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

  A `trade` object.

- comm:

  Label for the priced commodity. Defaults to `@commodity`.

- route:

  The direction to price, as `c(src, dst)`. Defaults to the first row of
  `@routes`. Capacity is shared by both directions, so the full corridor
  capex is charged to the direction being priced.

- utilisation:

  Fraction of the corridor's capacity actually used, over the year.
  Defaults to `@trade$af.up` for the priced direction, then `1`.

- price:

  Price of the commodity in the sending region, per unit sent: one
  number, or one per year of the horizon. It is counted in the component
  `input`; without it, and without a supply in `repo`, the cost is that
  of the transmission alone. Named values price the auxiliary inputs too
  (`@aeff`, `*2ainp`); an auxiliary output (`*2aout`) named here earns
  its price, the component `export` (negative).

- repo:

  Commodity, supply, tax and subsidy objects. A supply gives the price
  of an input that is not in `price`.

- discount, base_year, horizon, solver, method, levies, tax, subsidy,
  verbose:

  As in [`levcost()`](https://energyRt.org/reference/levcost.md) for a
  technology.

- ...:

  Ignored, for signature compatibility with the technology method.

## Value

A `levcost` object – the same shape the technology method returns.

## Details

`@varom$varom` is priced, on the quantity SENT – it becomes
`pTradeIrVarom`, which `eqExportIrCost` charges at `src`.
`@varom$markup` is not priced: it is a transfer the importer pays and
the exporter receives, so it cancels system-wide and leaves the
objective unchanged.
