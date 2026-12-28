# Create constraint object to add custom constraints to the model.

The function creates a new constraint object that can be used to add
custom constraints to the model.

## Usage

``` r
newConstraint(
  name = "",
  desc = "",
  ...,
  eq = "==",
  for.each = NULL,
  rhs = data.frame(),
  defVal = NULL,
  interpolation = "inter",
  replace_zerros = NULL,
  wyear_mean = FALSE
)
```

## Arguments

- name:

  character. Name of the constraint object, used in sets.

- desc:

  character. Description of the constraint.

- ...:

  named or unnamed list(s) of left-hand side (LHS) linear terms
  (summands) to define the constraint. Every summand is defined as a
  list with the following elements:

  - `variable` - name of the variable in the summand.

  - `mult` - multiplier for the variable in the summand.

  - `for.sum` - list of sets for which the summand is defined.

  - `proframe`, `commframe` - groups of processes and of commodities, by
    frames of the nested scales
    ([`getProcessScale()`](https://energyRt.org/reference/process_scale.md),
    [`getCommodityScale()`](https://energyRt.org/reference/process_scale.md)):
    `proframe = list(flow = "ElectricityPlants", carrier = c("FossilCoal", "FossilGas"))`.
    A member of any of the names of a frame is taken, and it has to fit
    all frames given.

  - `process_`, `classes`, `vintage`, `cluster`, `timeframe`,
    `geoframe` - other filters, see
    [class-constraint](https://energyRt.org/reference/class-constraint.md).
    The summands can be passed as named or unnamed lists. They will be
    added to the `lhs` slot of the constraint object as linear terms of
    mulipliers and variables.

- eq:

  Type of the relation ('==' default, '\<=', '\>=')

- for.each:

  list or data.frame with sets that define the dimension of the
  constraint.

- rhs:

  a numeric value, list or data frame with sets and numeric values for
  each constraint. A single value (a number, a one-element list or a
  one-cell data frame) is the right-hand side of every row: it replaces
  `defVal`. Zeros are kept: the constraint's parameters interpolate with
  every row explicit, so a zero right-hand side reaches the solver as
  `0`.

- defVal:

  numeric. The default value for the rhs. It is recommended to set the
  default value for the rhs of every constraint to avoid unexpected
  behavior. If not specified, the default value is 0, and the warning is
  issued.

- interpolation:

  character. Interpolation rule for the constraint. Recognized values,
  any combination of "back", "forw" and one of "inter", "prev", "next",
  e.g., "back.inter" or "prev.forw". The default value is "inter",
  meaning that the interpolation is done for years between the specified
  values; "prev" and "next" give those years the previous or the next
  specified value instead. "back" and "forw" extend the first and the
  last `rhs` value to the years before and after them.

- replace_zerros:

  deprecated, `NULL`. Zeros no longer need replacing; a value here
  substitutes it in `rhs` and in a zero `defVal` as before, which also
  becomes the written parameter's default.

- wyear_mean:

  logical. A constraint over variables that carry the weather year
  (`wyear`: activity, flows, storage levels) holds in each weather year
  by default. `TRUE` writes one row over their weighted mean, so that a
  poor weather year can be offset by a good one. A `wyear` column in
  `for.each` restricts the constraint to the years it names.

## Value

Object of class `constraint`.

## Details

Custom constraints extend the functionality of the model by adding
user-defined constraints to the optimization problem. If the predefined
constraints are not sufficient to describe the problem, custom
constraints can be used to add linear equality or inequality constraints
to define additional relationships between the variables. In many cases
this can be done without writing constraints in the GAMS, Julia/JuMP,
Python/Pyomo, or GLPK-MathProg languages by using the `constrant` class
and the `newConstraint` function. To define a custom constraint with the
`newConstraint` function, the user needs to specify the name of the
constraint, the type of the relation (equality, less than or equal,
greater than or equal), the left-hand side (LHS) terms of the statement,
and the right-hand side (RHS) value. The dimension of the constraint is
set by the `for.each` parameter. The 'lhs' terms are defined as a list
of linear terms (summands). Each summand consists of a variable, a
multiplier, and a set of sets for which the summand is defined.

## See also

Other class constraint policy:
[`class-constraint`](https://energyRt.org/reference/class-constraint.md),
[`class-costs`](https://energyRt.org/reference/class-costs.md),
[`newCosts()`](https://energyRt.org/reference/newCosts.md),
[`newSubsidy()`](https://energyRt.org/reference/newSubsidy.md),
[`newTax()`](https://energyRt.org/reference/newTax.md),
[`subsidy-class`](https://energyRt.org/reference/class-subsidy.md),
[`tax-class`](https://energyRt.org/reference/class-tax.md)

## Examples

``` r
# cap total exports in 2020 at 1 unit
cnst <- newConstraint(
  name = "EXP_CAP",
  desc = "Total exports in 2020",
  eq = "<=",
  defVal = 1,
  for.each = data.frame(year = 2020L),
  total = list(variable = "vExportTot", for.sum = list(region = "R1"))
)
cnst
#> <constraint> EXP_CAP
#> Total exports in 2020
#> relation <= | defVal 1
#> term 1: vExportTot, defVal 1; sum over: region R1; comm (all); timeslice (all);
#>   wyear (all)
#> 
#> for.each  [1 x 1]
#>    year
#> 1: 2020

# cap the capacity of all coal-fired power plants
coal <- newConstraint(
  name = "COAL_CAP",
  eq = "<=",
  for.each = data.frame(year = 2030L),
  rhs = 10,
  cap = list(
    variable = "vTechCap",
    proframe = list(flow = "ElectricityPlants", carrier = "FossilCoal"))
)
coal
#> <constraint> COAL_CAP
#> relation <= | defVal 10
#> term 1: vTechCap, defVal 1, flow ElectricityPlants, carrier FossilCoal; sum
#>   over: tech (all); region (all)
#> 
#> for.each  [1 x 1]
#>    year
#> 1: 2030
```
