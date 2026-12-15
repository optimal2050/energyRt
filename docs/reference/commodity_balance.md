# Commodity balance of a solved scenario

The supply and use of one commodity, as the model's own balance equation
writes it: one row per variable per `(comm, region, year, timeslice)`
cell, with `value` signed by the variable's role, so the rows of a cell
sum to that cell's `vBalance`.

## Usage

``` r
commodity_balance(
  object,
  commodity,
  region = NULL,
  year = NULL,
  timeslice = NULL,
  timeframe = "highest",
  detail = c("components", "totals")
)
```

## Arguments

- object:

  a solved `scenario`.

- commodity:

  character, the commodity to balance.

- region, year, timeslice:

  optional filters, as in
  [`getData()`](https://energyRt.org/reference/getData.md).

- timeframe:

  passed to [`getData()`](https://energyRt.org/reference/getData.md):
  `"highest"` (the default, native resolution), `"lowest"` (normally
  `ANNUAL`), `"all"`, or a calendar level such as `"HOUR"`. A roll-up
  keeps the identity – it applies the weight ratio the equation applies
  through `pTimesliceAgg`.

- detail:

  `"components"`, the fourteen `eqOutTot` / `eqInpTot` variables, or
  `"totals"`, just `vOutTot` and `vInpTot`.

## Value

a data.frame with one row per cell and variable: `scenario`, `name` (the
variable), `comm`, `region`, `year`, `timeslice`, `role` (`"source"` or
`"sink"`) and `value`, signed so that sinks are negative and
`sum(value)` over a cell is that cell's `vBalance`. A commodity with no
flows gives a zero-row data.frame with the same columns.

## Details

`eqBal` is two-term – `vBalance = vOutTot - vInpTot` – and the detail
sits one layer below, in `eqOutTot` / `eqInpTot`.
`detail = "components"` returns those fourteen variables,
`detail = "totals"` the two; both sum to the same `vBalance`. The rows
are the solver's own output, so the sum reproduces `vBalance` to solver
tolerance rather than exactly, and a commodity whose `limtype` is `LO`
may legitimately show a surplus.

Three things the balance does not say, each because the model does not
put it there:

- **Losses do not appear as a row.** `vImportTot` is already net of a
  corridor's efficiency and `vStorageOutTot` of a store's round trip, so
  a loss row would double-count what these terms have already netted
  out.

- **Interregional and rest-of-world flows share two variables.**
  `vImportTot` and `vExportTot` carry both, so summing a balance over
  regions nets the interregional pair away – the system balance, in
  which trade no longer appears.

- **`vTradeIrAOutTot` / `vTradeIrAInpTot` are a corridor's own auxiliary
  consumption**, not the traded commodity.

## See also

[`dual_price()`](https://energyRt.org/reference/dual_price.md) for the
price of the same balance row,
[`verify_solution()`](https://energyRt.org/reference/verify_solution.md)
for the identity as a check,
[`getMix()`](https://energyRt.org/reference/getMix.md) for the
generation mix as a chart.

Other solving:
[`check_convergence()`](https://energyRt.org/reference/check_convergence.md),
[`dual_price()`](https://energyRt.org/reference/dual_price.md),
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
# every hour of one province and milestone
b <- commodity_balance(scen, "ELC", region = "R10", year = 2050)

# the identity the table is built on
library(dplyr)
b |>
  group_by(comm, region, year, timeslice) |>
  summarise(balance = sum(value), .groups = "drop")

# the annual budget instead
commodity_balance(scen, "ELC", region = "R10", timeframe = "lowest")
} # }
```
