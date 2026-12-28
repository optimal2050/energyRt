# Commodity balance of a solved scenario

The supply and use of one commodity, as the model's own balance equation
writes it, with `value` signed so that the rows of a
`(comm, region, year, timeslice)` cell sum to that cell's `vBalance`.
The arguments choose how far the balance is taken apart (`detail`,
`group`, `losses`), over which dimensions it is kept (`by`) and in which
shape it is returned (`view`).

## Usage

``` r
commodity_balance(
  object,
  commodity,
  region = NULL,
  year = NULL,
  timeslice = NULL,
  timeframe = "highest",
  detail = c("components", "totals", "variables", "process"),
  group = FALSE,
  by = c("region", "year", "timeslice"),
  losses = FALSE,
  view = c("long", "wide", "matrix"),
  wyear = "mean",
  run = NULL
)
```

## Arguments

- object:

  a solved `scenario`.

- commodity:

  character, the commodity to balance.

- region, year, timeslice:

  optional filters, as in
  [`getData()`](https://energyRt.org/reference/getData.md). A name the
  scenario does not hold is an error, here and in `commodity`.

- timeframe:

  passed to [`getData()`](https://energyRt.org/reference/getData.md):
  `"highest"` (the default, native resolution), `"lowest"` (normally
  `ANNUAL`), `"all"`, or a calendar level such as `"HOUR"`. A roll-up
  keeps the identity – it applies the weight ratio the equation applies
  through `pTimesliceAgg`.

- detail:

  `"components"` (default), `"totals"`, `"variables"` or `"process"`;
  see Details.

- group:

  logical, sum the rows by type instead of by variable: `technology`,
  `storage`, `supply`, `trade`, `row_trade`, `trade_aux`, `demand`,
  `dummy`, `emissions`, `aggregate`.

- by:

  the dimensions kept, any of `"region"`, `"year"`, `"timeslice"`;
  `NULL` or `character(0)` for one total. Without `"timeslice"` the
  balance is read at the coarsest timeframe, since slice values are
  weighted. Without `"region"` the regions of one geoframe level are
  summed. Without `"year"` the milestone years are added as they are,
  not weighted by the length of their periods.

- losses:

  logical, show losses: the line loss of an import as a row of the
  balance, and the losses inside stores beside it; see Details.

- view:

  `"long"`, one row per cell and variable; `"wide"`, one row per cell
  and one column per variable, process or group, then `balance`,
  `vBalance`, `residual` and the columns that are not part of the
  balance; `"matrix"`, the balance rows of the written matrix, which
  `timeframe`, `detail`, `group`, `by` and `losses` do not shape.

- wyear:

  `"mean"` (default), the mean over the weather years of the scenario,
  or one weather year; see
  [`getData()`](https://energyRt.org/reference/getData.md).

- run:

  for `view = "matrix"`, the run that holds the written matrix, when it
  is not the one the scenario was read from.

## Value

For `view = "long"`, a data.frame with `scenario`, `name` (the
variable), `group`, `process`, `partner`, `comm`, the dimensions in
`by`, `role` (`"source"`, `"sink"` or `"loss"`), `in_balance` and
`value`, signed so that the rows with `in_balance = TRUE` sum to
`vBalance`; with `group = TRUE` it has no `name`, `process` or
`partner`. For `view = "wide"`, one row per cell. For `view = "matrix"`,
a data.frame with `equation`, the cell, `sense`, `rhs`, `written`,
`variable`, `index` (the set elements of the column), `coef`, `level`
and `activity`. `attr(, "check")` holds, per cell, the sum of the rows,
the solver's `vBalance` and their difference; for the matrix view, each
row's activity against its right-hand side. A commodity of the scenario
with no flows gives a zero-row data.frame with the same columns.

## Details

`eqBal` is two-term – `vBalance = vOutTot - vInpTot` – and each level of
`detail` opens one more layer of it:

- `"totals"`: `vOutTot` and `vInpTot`.

- `"components"`: the fourteen variables of `eqOutTot` / `eqInpTot`.

- `"variables"`: the variables those totals sum, such as `vTechOut` and
  `vTechAOut` for `vTechOutTot`, added over the processes.

- `"process"`: the same, one row per technology, storage, supply, trade
  object or rest-of-world flow, named in `process`; a flow between
  regions names the other region in `partner`.

Every level sums to the same `vBalance`. The rows are the solver's own
output, so the sum reproduces `vBalance` to solver tolerance, and a
commodity whose `limtype` is `LO` may legitimately show a surplus. The
solver's `vBalance` is returned beside the sum: as the columns
`vBalance` and `residual` of the wide view, and as `attr(, "check")` of
every result.

**Trade.** A flow between regions is one variable, `vTradeIr`, on both
sides: the source is debited all of it and the destination credited
`pTradeIrEff * vTradeIr`. The import row holds what arrives; with
`losses = TRUE` it holds the whole flow, followed by a row of role
`"loss"` for what the line keeps. When `region` is not in `by`, a flow
between two of the regions summed is internal and, at
`detail = "variables"` and `"process"`, only its loss remains;
`vImportTot` and `vExportTot` of the coarser levels keep both sides.
`vTradeIrAOut` / `vTradeIrAInp` are a corridor's own auxiliary
consumption, not the traded commodity.

**Losses inside a store** are not part of the balance, which holds what
a store takes and what it returns. `losses = TRUE` appends them as rows
with `in_balance = FALSE`, named by the variable each is computed from:
`vStorageInp` (charging, `1 - pStorageInpEff`), `vStorageOut`
(discharging, `1 / pStorageOutEff - 1`), `vStorageLevel` (standing,
`1 - pStorageStgEff ^ pTimesliceShare` of the level carried into the
slice). A store that holds another commodity than this one is left out
and named in `attr(, "skipped")`. A technology converts one commodity to
another, which is a use of the first, not a loss.

**The matrix view** reads the rows a matrix-route run wrote for `eqBal`,
`eqBalLo`, `eqBalUp`, `eqBalFx`, `eqOutTot` and `eqInpTot`: one row per
entry, with the coefficient, the solved level of the column and their
product. The matrix is shown as written. A variable the writer
substituted is not a column, so a row carries what stands for it (a
capacity in place of a fixed output, a demand in the right-hand side); a
row written as a bound on one column has `written = "bound"`, and one
that was substituted away is listed without entries. A row belongs to
one weather year: `wyear` selects the rows of one, and `"mean"` lists
those of every weather year. The whole matrix file is read, which takes
memory in proportion to its size; a matrix kept compressed is unpacked
to a temporary file first.

## See also

[`energy_balance()`](https://energyRt.org/reference/energy_balance.md)
for all energy commodities in one table,
[`dual_price()`](https://energyRt.org/reference/dual_price.md) for the
price of the same balance row,
[`verify_solution()`](https://energyRt.org/reference/verify_solution.md)
for the identity as a check,
[`check_matrix()`](https://energyRt.org/reference/check_matrix.md) for
the written matrix as a whole,
[`getMix()`](https://energyRt.org/reference/getMix.md) for the
generation mix as a chart.

Other solving:
[`check_convergence()`](https://energyRt.org/reference/check_convergence.md),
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
# every hour of one province and milestone
b <- commodity_balance(scen, "ELC", region = "R10", year = 2050)

# the identity the table is built on
attr(b, "check")

# the balance of each year in the model's variables, against vBalance
commodity_balance(scen, "ELC", detail = "variables", by = "year",
                  view = "wide")

# every process of one region, with the losses
commodity_balance(scen, "ELC", region = "R10", year = 2050,
                  detail = "process", by = c("region", "year"),
                  losses = TRUE)

# the system by type, one row per year
commodity_balance(scen, "ELC", detail = "process", group = TRUE,
                  by = "year", losses = TRUE, view = "wide")

# the rows of the written matrix for one hour
commodity_balance(scen, "ELC", region = "R10", year = 2050,
                  timeslice = "d001_h12", view = "matrix")
} # }
```
