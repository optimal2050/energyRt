# Costs of a solved scenario

The terms of the total cost of a solved scenario, by component:
annualised investment (`eac`), fixed and variable O&M, the cost of
supply (`input`), imports, exports, trade between regions, early
retirement, user costs. A tax or a subsidy on a commodity is a component
named after that commodity; one on activity or capacity is `tax` or
`subsidy`. The values of a year add up to `vTotalCost`.

## Usage

``` r
getCosts(scen, by = c("year", "component"), levies = TRUE, discount = FALSE)
```

## Arguments

- scen:

  a solved `scenario`, a named list of them, or the result of
  [`compare_scenarios()`](https://energyRt.org/reference/compare_scenarios.md).

- by:

  the columns kept, any of `"region"`, `"year"`, `"component"`,
  `"process"`, `"comm"`; the values are summed over the others. `NULL`
  keeps them all.

- levies:

  logical, count taxes and subsidies.

- discount:

  logical, weight every year as the objective does (period length and
  discount factor); the values then add up to `vObjective`.

## Value

A data.frame with `scenario`, the columns of `by` and `value`. `process`
is `NA` for a cost that is of no process, `comm` is the commodity of a
supply, an import or an export.

## See also

[`levcost()`](https://energyRt.org/reference/levcost.md) for the cost
per unit of a commodity,
[`getData()`](https://energyRt.org/reference/getData.md).

## Examples

``` r
if (FALSE) { # \dontrun{
getCosts(scen)
getCosts(scen, by = "component", discount = TRUE)
getCosts(scen, by = c("year", "process"))
getCosts(list(REF = scen, TAX = scen_tax), by = "component")
} # }
```
