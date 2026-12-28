# Energy balance of a solved scenario

The balances of all energy commodities in one table: production, imports
and exports, what each kind of plant takes and gives, losses, final
consumption. Rows are frames of the process scale
([`getProcessScale()`](https://energyRt.org/reference/process_scale.md)),
columns are frames of the commodity scale
([`getCommodityScale()`](https://energyRt.org/reference/process_scale.md)).

## Usage

``` r
energy_balance(
  object,
  year = NULL,
  region = NULL,
  unit = NULL,
  proframe = c("block", "flow"),
  commframe = "carrier",
  commodity = NULL,
  primary = TRUE,
  wyear = "mean"
)

# S3 method for class 'energy_balance'
print(x, digits = NULL, ...)

# S3 method for class 'energy_balance'
autoplot(object, palette = NULL, total = TRUE, ...)
```

## Arguments

- year, region:

  optional filters. Without `region` the balance is that of all regions
  together; each region given has a balance of its own. A region of a
  coarser level of the geoscale stands for all regions in it.

- unit:

  character, the unit of the balance, `unit = "PJ"`. Not needed when all
  commodities have the same.

- proframe, commframe:

  frames of the process and of the commodity scale, as in
  [`getData()`](https://energyRt.org/reference/getData.md); `"process"`
  and `"comm"` are the objects themselves.

- commodity:

  character, the commodities to include; by default those of the kind
  `Energy`.

- primary:

  logical, count the output of plants without an energy input as
  production of their carrier; see Details.

- wyear:

  `"mean"` (default), the mean over the weather years of the scenario,
  or one weather year.

- x, object:

  an `energy_balance`; for `energy_balance()` a solved `scenario`, or a
  list of them; the names of the list name the scenarios.

- digits:

  number of decimals; by default four digits of the largest value.

- ...:

  passed to [`print()`](https://energyRt.org/reference/print.md) of a
  matrix; not used by
  [`autoplot()`](https://ggplot2.tidyverse.org/reference/autoplot.html).

- palette:

  the energypal palette of the carriers, by default `"carriers"` where
  energypal is installed; `FALSE` for the ggplot2 colours.

- total:

  logical, mark the total of a row that both takes and gives energy with
  a dot.

## Value

A data.frame of class `energy_balance` with `scenario`, `region` (when
asked for), `year`, the columns of `proframe` and `commframe`, `unit`
and `value`. A frame of both scales gives `process.carrier` and
`comm.carrier`.

## Details

The rows of
[`commodity_balance()`](https://energyRt.org/reference/commodity_balance.md)
are summed over the year and over the processes of a frame. What takes
energy is negative, what gives it is positive, and every carrier sums to
zero.

Besides the flows of the process scale the balance has

- `Surplus`: what is produced and not used, `vBalance` with the sign
  reversed.

- `NetImport`, for a `region`: what arrives from other regions less what
  is sent to them. Trade inside the region leaves its losses, in
  `Transmission`.

- `FromZone`, for a `region`, named after the level of the geoscale:
  what the region takes from a commodity that is balanced for a group of
  regions (`geoframe` of the commodity), less what it gives to it.

**Plants without an energy input.** The energy of wind or sun is not a
commodity in most models. With `primary = TRUE` the output of such a
plant, less its own use, is counted as production of the plant's carrier
and as its input. With `primary = FALSE` the output appears at the plant
alone.

**Units.** Values in different units are not added: `unit` names the one
to convert to. A commodity that cannot be converted can be left out by
`commodity`.

[`print()`](https://energyRt.org/reference/print.md) shows the table
with the carriers in columns, one table per scenario, region and year,
with subtotals of supply and of final consumption. The subtotals are not
rows of the data.

[`autoplot()`](https://ggplot2.tidyverse.org/reference/autoplot.html)
draws the rows of the table as bars, the carriers in the colours of
energypal. Years stand beside each other, scenarios and regions below.

## See also

[`commodity_balance()`](https://energyRt.org/reference/commodity_balance.md)
for one commodity in the variables of the model,
[`setProcessScale()`](https://energyRt.org/reference/process_scale.md)
to move a process to another row.

Other solving:
[`check_convergence()`](https://energyRt.org/reference/check_convergence.md),
[`commodity_balance()`](https://energyRt.org/reference/commodity_balance.md),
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
energy_balance(scen, year = 2030, unit = "PJ")

# one region, with what it takes from the others
energy_balance(scen, year = 2030, region = "R02", unit = "PJ")

# plants by fuel, commodities one by one
energy_balance(scen, year = 2030, unit = "PJ",
               proframe = c("block", "flow", "carrier"), commframe = "comm")

# two scenarios as data
b <- energy_balance(list(REF = scen, CAP = scen_cap), unit = "PJ")
as.data.frame(b)

autoplot(b)
} # }
```
