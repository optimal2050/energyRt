# Levelized cost of commodity production

Computes the levelized cost of energy (LCOE) for a `technology`,
`repository`, `model`, or `scenario` object.

`levcost()` on a `levcost_variants` object stacks its per-variant tables
without re-solving: `levcost(lc, by_variant = "npv")`.

## Usage

``` r
levcost(object, comm, name, ...)

# S4 method for class 'storage'
levcost(object, comm, name, by_variant = FALSE, by_region = FALSE, ...)

# S4 method for class 'trade'
levcost(object, comm, name, ...)

# S4 method for class 'list'
levcost(object, comm, name, ...)

# S4 method for class 'repository'
levcost(object, comm, name, by_variant = FALSE, by_region = FALSE, ...)

# S4 method for class 'model'
levcost(object, comm, name, by_variant = FALSE, by_region = FALSE, ...)

# S4 method for class 'scenario'
levcost(object, comm, name, ...)

# S4 method for class 'levcost_variants'
levcost(object, comm, name, by_variant = TRUE, ...)

# S4 method for class 'levcost'
levcost(object, comm, name, by_variant = FALSE, ...)
```

## Arguments

- object:

  A `technology`, `storage`, `trade`, `repository`, `model` or solved
  `scenario` object, or a list of them.

- comm:

  Character vector or `NULL`. Output commodity(ies) to use for LCOE
  normalisation; several are priced as one product, see *Several
  products*. `NULL` uses all commodities in the resolved output group.
  For a solved `scenario` without `name`, the commodity to price,
  several to price together, or a list to price each; see *The cost of a
  system*.

- name:

  Character. For `technology`, a name tag; for
  `repository`/`model`/`scenario`, the name of the process to price, or
  several names. A `scenario` without `name` gives the cost of the whole
  system.

- ...:

  Additional arguments passed to the underlying implementation. For
  `technology` objects the most useful are:

  `group`

  : Character or `NULL`. Output group name.

  `repo`

  : A `repository` or list of energyRt objects (supplies, commodities,
    weather, taxes, subsidies, user costs) to supplement the mini-model.
    A tax or subsidy that reaches the technology or one of its
    commodities enters the cost as the component `tax` or `subsidy`; a
    tax on an emission needs the fuel's commodity with its emission
    factors in `repo`. The mini-model is then solved, not computed
    analytically. A process pays what is levied on its inputs (`inp`,
    and `out` at their supply), its outputs and emissions (`out`,
    `bal`), its activity and its capacity; a levy on the consumption of
    its output is the buyer's.

  `levies`

  : Logical, default `TRUE`. `FALSE` leaves out the taxes and subsidies
    of `repo`, of the container or of the solved scenario. User costs,
    `tax` and `subsidy` stay.

  `mix`

  : Named shares of the products in `comm`, in one unit, e.g.
    `c(ELC = 0.6, HEA = 0.4)`; see *Several products*.

  `tax`, `subsidy`

  : Named rates per unit of a commodity, e.g. `tax = c(CO2 = 50)`; see
    *Policy costs*.

  `price`

  : Prices of inputs, named by commodity; see *Prices of inputs*.
    Auxiliary commodities consumed by the process (aux inputs) are
    priced the same way; unnamed ones are supplied at zero cost. The
    price of an auxiliary output of a `storage` or a `trade` is a
    credit, the component `export`; an unnamed one earns nothing.

  `exclude`

  : Names of supplies, imports and processes of a `repository` or a
    `model` that do not count as sources of the inputs.

  `autocomplete`

  : Logical, default `FALSE` (`repository`/`model` methods). When
    `TRUE`, input commodities without a source in the container are
    supplied at zero cost instead of returning `NULL`.

  `discount`

  : Numeric (0–1), default `0.05`.

  `base_year`

  : Integer or `NULL`.

  `horizon`

  : A `horizon` object, numeric year vector, or `NULL` (derives from
    `@olife`).

  `calendar`

  : A `calendar` object or `NULL`.

  `timeframe`

  : `"auto"` (default), `"ANNUAL"` or `"native"`. `"ANNUAL"` prices the
    technology on a single annual time-timeslice: any weather profile is
    collapsed to an annual capacity factor (applied as the technology's
    annual availability), so capacity is sized to serve unit annual
    demand at that factor (textbook LCOE). `"native"` keeps the supplied
    (sub-annual) calendar and normalises by total generation – useful
    when the technology is analysed together with storage or
    transmission, where sub-annual dispatch matters; it requires a
    `calendar` holding the process's timeslices and will not choose one
    for you. `"auto"` annualizes when that collapse is sound and prices
    natively when it is not. It is unsound when a process carries more
    than one `@weather` factor (the annual mean of a product is not the
    product of the annual means, so the pair has no single annual
    equivalent), a weather factor on something else than the
    availability (`wcinp2use`), or has parameter rows pinned to a named
    sub-annual timeslice (the slice stops existing). An explicit
    `"ANNUAL"` declines in those cases rather than return a number built
    on an invalid collapse.

  `backstop`

  : Logical, default `TRUE`. Enables a very expensive dummy-import slack
    on the output commodity balance so the mini-model always solves even
    when the technology cannot serve a timeslice on its own; the slack
    cost is excluded from the LCOE.

  `region`

  : Character or `NULL`.

  `weather`

  : A `weather` object, list of weather objects, or `NULL`.

  `frontier`

  : Logical, default `TRUE`. When `TRUE` additional solves are performed
    to map the production frontier for technologies with multi-commodity
    grouped output and share constraints (one solve per output / input
    corner solution). Has no effect for single-output or unconstrained
    technologies (the frontier is not meaningful, so only the base solve
    runs). Set `FALSE` to skip the extra solves. `FALSE` by default when
    `comm` names several products.

  `solver`

  : Solver spec list, default `solver_options$glpk`.

  `method`

  : `"auto"` (default), `"analytic"`, or `"solve"`. The unit-demand
    annual mini-model has a closed-form optimum for most technologies;
    `"auto"` computes it analytically (no solver needed) whenever the
    technology qualifies and falls back to the solver otherwise, with a
    message naming the reason. `"analytic"` refuses non-qualifying
    technologies instead of falling back; `"solve"` always builds and
    solves the mini-model. The analytic result carries the same fields
    (plus `$method = "analytic"` and `$frontier_vertices`, which reports
    EVERY corner of the input/output share polytopes with its
    per-activity NPV cost breakdown and an `optimal` flag); `$scenario`
    is `NULL` on this path. Not analytically representable (solver
    required): technology chains, `timeframe = "native"`, `afc.*`
    bounds, availability lower bounds, `optimizeRetirement`,
    year-varying `invcost`, reserve- or availability-constrained
    supplies, taxes, subsidies, user costs and emission prices, and
    group substitution combined with year-varying prices or
    efficiencies.

  `run`

  : `"single"` (default) or `"sequential"` – only meaningful for a
    technology declaring vintages or clusters. `"single"` prices every
    variant in one model (each in its own region, so they cannot
    compete); if that model does not solve it is retried with the
    dummy-import slack enabled and then, failing that, falls back to one
    model per variant. `"sequential"` goes straight to one model per
    variant, so a single non-converging variant cannot take the rest
    down.

  `max_failures`

  : Integer, default `10`. Abort the sequential fallback after this many
    consecutive failed variant solves, to bound the time spent on a
    technology whose variants all fail.

  `as_scenario`

  : Logical, default `FALSE`. When `TRUE` the full solved `scenario` is
    returned with LCOE tables attached to `scenario@misc`.

  `verbose`

  : Logical, default `TRUE`.

- by_variant:

  for a technology or storage declaring vintages or clusters: `FALSE`
  (default) returns the result object; `TRUE` (= `"levcost"`), `"npv"`
  or `"components"` returns that per-variant table instead. Passing an
  existing result — `levcost(lc, by_variant = "npv")` — extracts without
  re-solving.

- by_region:

  `FALSE` (default) prices a process once, in one of the regions it
  spans. `TRUE` prices it once PER region and returns a `levcost_list`
  named by region — the ladder a technology whose costs or efficiency
  vary by region actually has. levcost() builds a single-region
  mini-model, so without this a multi-region process reports only its
  first region's cost. On a container the entries are named
  `<process>@<region>`. A `storage` is priced the same way. A `trade` is
  unaffected: it spans two regions by construction and is priced across
  both at once.

## Value

For `technology` input: a list of class `"levcost"` with fields:

- `$levcost`:

  data.frame – total levelized cost by year.

- `$levcost_npv`:

  Named numeric – NPV-weighted average LCOE.

- `$cost_breakdown`:

  data.frame – tidy cost components by year. Components: `eac`, `fixom`,
  `varom`, `input`, `import`, `export` (negative, a credit), `tax`,
  `subsidy` (negative), `emission`, `user`.

- `$cost_breakdown_npv`:

  data.frame – NPV-weighted component breakdown.

- `$cost_yearly`:

  data.frame – wide undiscounted cost table with activity, capacity,
  per-commodity outputs and inputs.

- `$levcost_per_act`:

  data.frame or `NULL`.

- `$frontier`:

  data.frame or `NULL` (requires `frontier = TRUE` and multi-commodity
  grouped output).

- `$mix`:

  Shares of the products, when `comm` names several.

- `$scenario`:

  The solved `scenario` object.

For a list of technology objects: a named list of class
`"levcost_list"`.

For a solved `scenario` without `name`: a list of class
`"levcost_system"` with `$levcost`, `$levcost_npv`, `$cost_breakdown`,
`$cost_breakdown_npv` as above (costs, not costs per unit, when `comm`
is not given), `$cost_yearly` (undiscounted costs, the amount delivered
as `output`, and the `weight` of the year in the discounted sum),
`$by_process`, `$units`, `$scope` and `$unallocated`.

For a technology declaring **vintages** and/or **clusters**: a named
list of class `"levcost_variants"` (which inherits `"levcost_list"`),
holding one full `"levcost"` result per variant, keyed by variant name
(`"PWR_VIN2030"`). Each variant is priced in its own region so the
variants cannot serve each other's demand; without that isolation they
compete for one unit of demand and the result silently sums across them.
The stacked tables are reachable with `levcost(x, by_variant = )`, and
[`autoplot()`](https://ggplot2.tidyverse.org/reference/autoplot.html)
compares the variants. `$frontier` is `NULL` on this path – the frontier
corners are a per-commodity sweep, orthogonal to variants, and are not
fanned out. A technology with no vintages or clusters is unaffected and
still returns a single `"levcost"` object.

## Details

- `technology`:

  a minimal single-technology energyRt model is built around the
  technology, solved, and the LCOE derived from the resulting cost and
  production variables.

- `repository` / `model`:

  give the technology `name`; the method selects the related commodity
  and supply objects from the container and prices the named technology
  as above; see *Prices of inputs*. If an input commodity has no source
  in the container, it returns `NULL` with a message unless
  `autocomplete = TRUE` (which adds a zero-cost supply). The `model`
  method also takes the calendar, region, horizon and discount rate from
  the model's configuration (each overridable).

- `scenario`:

  an *ex-post* cost of the named process in the *solved* scenario: the
  discounted sum of its own costs (annualised investment, fixed and
  variable O&M, plus attributed fuel cost) divided by its discounted
  output. The process may be a `technology`, `storage` or `trade`; each
  reads its own solved variables (`vTechOut`/`vStorageOut`/`vTradeIr`
  and the matching `*Eac`/`*Fixom`/`*Varom`). For a `trade` the
  denominator is what ARRIVES, i.e. `vTradeIr` times the route
  efficiency.

On the `scenario` path, fuel is attributed from the process's own input
variable and priced at what the scenario paid for the commodity in that
year: the cost of its supplies and imports over the quantity supplied,
imported and made, in all regions together. A commodity the model
produces itself, which is the usual case for a store's charging
electricity, is charged at ZERO, because what it is worth is the
commodity balance's dual; one made in part is charged for the part
bought. The scenario path therefore reports a store's OWN cost per unit
discharged, not its delivered cost; use `levcost()` on the `storage`
object with `price =` for the latter.

## Prices of inputs

`price` sets the price of an input, for any process:
`price = c(GAS = 8, ELC = 0.05)`, or a list with one value per year of
the horizon. It goes before every other source. Without names it is the
price of the only input of a technology, of what a storage is charged
with, or of what a trade moves.

In a repository or a model, an input without a `price`

- that another process there makes counts as free, with a message: its
  cost is not known before the model is solved. This is the usual case
  of the electricity that charges a storage;

- that is only bought costs what its cheapest `supply` or `import` does,
  by the mean of its rows. An import that stands for unserved demand is
  dearer than any real source and is not used;

- that has no source leaves a technology or a storage unpriced, unless
  `autocomplete = TRUE`. A trade is then priced without it.

`exclude` names supplies, imports and processes that are not to count as
sources: `exclude = "BIOGAS"` prices gas at its import although the
technology `BIOGAS` makes some.

## Several products

`comm = c("ELC", "HEA")` gives one cost per unit of the two together,
with no split of the cost between them. The products are added in the
unit of the first one, taken from the commodities in `repo` or from the
output table of the technology; units of different kinds are an error.

The products of an output group are made in equal shares, moved into the
share band of the group where it does not allow them; `mix` sets other
shares. Products outside a group are made in the ratio the technology
fixes. The mix priced is returned as `$mix`. Without `comm`, or with one
commodity, the cost of a technology with an output group is per unit of
its activity.

A repository or a model without `name` prices each process on those of
the commodities it makes, in one unit; the others are listed in
`attr(x, "unpriced")`.

## Policy costs

- taxes and subsidies:

  of `repo`, of the container or of the solved scenario are a component
  named after the commodity they are charged on, such as `CO2`, a tax
  and a subsidy on it added up; those on the activity or the capacity of
  a process are the components `tax` and `subsidy`. A levy on several
  commodities, or on a commodity and a capacity, of a technology is in
  `tax` or `subsidy` too. `levies = FALSE` leaves them out.

- user costs:

  ([`newCosts()`](https://energyRt.org/reference/newCosts.md)), from the
  same places, are the component `user`. A cost on a variable that names
  no process is left out, with a message. A storage counts those on its
  input, its output and its capacities; a trade counts them in a solved
  scenario only.

- a rate on a commodity:

  `tax = c(CO2 = 50)` charges the rate on what the process releases of
  the commodity, less what it takes in: the emissions of the fuels it
  burns, by the emission factors of their commodities, its outputs and
  its auxiliary flows. A process that takes the commodity in earns the
  rate. It is added to any tax the model has on the same commodity, in
  the component of that commodity. A burnt fuel whose commodity is not
  in `repo`, or a commodity that nothing there has, is an error.
  `subsidy = c(ELC = 20)` pays the rate on what the process makes of the
  commodity, in its component. Other bases need a tax or subsidy object
  in `repo`. `emis_costs` is the former name of `tax`.

A *grouped* input is priced like any other: `vTechInp` carries the
consumption of each member commodity separately, so a multi-fuel
technology reports one `input` component covering the blend the solver
chose. What a group does not get is a share *frontier* –
[`tech_share_frontier()`](https://energyRt.org/reference/tech_share_frontier.md)
skips a group in which no commodity declares an explicit `grp.share.up`
or a positive `grp.share.lo`, since an unconstrained group has no band
to report.

## The cost of a system

`levcost(scen)` of a solved scenario, without `name`, returns the total
cost by component, region and process as the model counts it: the
discounted total is `vObjective`. With `comm` the cost is per unit of
the commodity delivered to demand, to exports and to other processes;
several commodities are added in the unit of the first one and have one
cost.

- `scope = "supply"` (default):

  the average cost of supplying the commodity. A process's cost is of
  what it makes, divided between several products by their energy, and
  what it buys is charged at its own average cost, fuels and
  intermediate products alike. The capacity of a process that does not
  run, storage and trade losses are part of it. The auxiliary outputs of
  a process carry no cost, and export revenue does not lower the average
  cost. A cost that is of no delivered commodity is returned as
  `$unallocated`.

- `scope = "system"`:

  the total cost of the system, export revenue included, divided by the
  same amount.

The components beside those of a process are `retirement` (early
retirement), `trade` (flows between regions), `user`
([`newCosts()`](https://energyRt.org/reference/newCosts.md)),
`shortfall` (storage below its target) and `unserved` (the slack of a
debug run).

The arguments are `scope`, `by_region` (`TRUE` for a result per region,
of the total or with `scope = "system"`), `levies`, `discount` and
`base_year` (the model's own discounting when not given), `cache`,
`force` and `verbose`. A list of scenarios gives a list of results,
which
[`autoplot()`](https://ggplot2.tidyverse.org/reference/autoplot.html)
draws side by side.

## Examples

``` r
if (FALSE) { # \dontrun{
lc <- levcost(my_tech, discount = 0.07, base_year = 2025)
lc$levcost_npv
lc$cost_breakdown
autoplot(lc)
autoplot(lc, type = "npv")

# Electricity and heat as one product, at a price of CO2
levcost(my_chp, comm = c("ELC", "HEA"), mix = c(ELC = 0.4, HEA = 0.6),
        repo = list(coal), tax = c(CO2 = 50))

# List of technologies (each solved independently):
lc_list <- levcost(list(tech1, tech2), discount = 0.07)
autoplot(lc_list, type = "npv")

# The cost of a solved system
levcost(scen)                                  # total, by component
levcost(scen, comm = "ELC")                    # average cost of electricity
levcost(scen, comm = c("ELC", "HEA"))          # of the two together
levcost(scen, comm = list("ELC", "HEA"))       # of each
levcost(scen, comm = "ELC", scope = "system")  # all costs per unit of ELC
autoplot(levcost(list(scen1, scen2), comm = "ELC"))
} # }
```
