# Recast a model onto another calendar

Moves a model's time-varying data from the calendar it was written
against onto `calendar`, so the model can be built and solved at another
time resolution. The time mirror of
[`subset_model_regions()`](https://energyRt.org/reference/subset_model_regions.md)
and
[`aggregate_model_regions()`](https://energyRt.org/reference/aggregate_model_regions.md).

## Usage

``` r
recast_model_calendar(
  object,
  calendar,
  rules = NULL,
  year = NULL,
  verbose = isVerbose()
)
```

## Arguments

- object:

  a [model](https://energyRt.org/reference/class-model.md).

- calendar:

  the target
  [calendar](https://energyRt.org/reference/class-calendar.md); coarser
  or finer than the model's own.

- rules:

  optional named character vector of
  [timescales::CALENDAR_RULES](https://optimal2050.github.io/timescales/r/reference/CALENDAR_RULES.html)
  keyed by value column, overriding the rate default for those columns
  (e.g. `c(demand = "sum")`).

- year:

  model year used to materialise both calendars on a shared datetime
  grid. `NULL` (default) takes the model's first horizon milestone. It
  matters only where the calendars align to real dates (days of the
  year, weekdays), and then only across a leap year.

- verbose:

  print per-table messages.

## Value

the recast [model](https://energyRt.org/reference/class-model.md),
carrying `calendar`.

## Details

Every timeslice-indexed value in energyRt is a rate: the equations
multiply it by the timeslice weight to obtain an annual quantity.
Aggregating therefore takes the weighted mean, which conserves the
weighted annual total exactly, and disaggregating copies the rate into
each child timeslice. `rules` overrides this per column where a value is
not a rate (a declared quantity to be summed, a standard deviation).

Rows are recast by their own timeframe, not by their table: only rows at
the source calendar's leaf timeframe move. A row declared at `ANNUAL`,
or at any timeframe `calendar` also has, is left exactly as it is.

A `@timeframe` naming a timeframe `calendar` does not have falls back to
the finest timeframe that survives, and is reported – otherwise the
model references a timeframe its calendar cannot resolve.

## Comparability

A recast model is not a smaller answer to the same question. Collapsing
timeslices removes the variation inside them, which is what a model
prices: peaks flatten, variable resources become firmer than they are,
and storage loses the cycle it was built to serve. Its dispatch, costs
and objective are its own. Use it to run, plot and teach the shape of a
solution, not to report the source model's numbers.

## See also

Other interpolation:
[`interpolate_model()`](https://energyRt.org/reference/interpolate_model.md),
[`round_scenario()`](https://energyRt.org/reference/round-scenario.md),
[`subset_model_regions()`](https://energyRt.org/reference/subset_model_regions.md)

## Examples

``` r
mod <- newModel("TOPIA", data = topia$modules$electricity$repo,
                calendar = topia$modules$calendars$d365_h24_1dps,
                region = topia$modules$electricity$regions,
                horizon = topia$modules$horizons$BY2025,
                discount = 0.05)

# 96 hourly timeslices collapse to 4 seasons: the same model, small enough
# to solve in a second
light <- recast_model_calendar(mod, calendar = en_calendars$s4)
#> recast onto calendar 's4' (96 -> 4 timeslices): 4 table(s), 525,600 -> 520,080 row(s), 519,840 row(s) kept at their declared timeframe; 7 timeframe declaration(s) -> SEASON: HYD@timeframe (HOUR); H2@timeframe (HOUR); ELC@timeframe (HOUR); WSOL@timeframe (HOUR); WWIN@timeframe (HOUR); WHYD@timeframe (HOUR); WLOAD@timeframe (HOUR).
#> Dispatch, costs and the objective are the recast model's own, not the source model's.
getCalendar(light)
#> An object of class "calendar"
#> name: s4 
#> desc: SEASON calendar (4 timeslices; complete, regular) (timescales 0.8.0) 

# the hourly demand profile, and the four seasonal rates it becomes
dem <- getObject(light, name = "DEM_ELC", drop = TRUE)
head(dem@demand)
#>   cluster region year timeslice   demand
#> 1    <NA>    R01   NA      <NA> 1.141553
#> 2    <NA>    R02   NA      <NA> 2.054795
#> 3    <NA>    R03   NA      <NA> 2.283105
#> 4    <NA>    R04   NA      <NA> 3.652968
#> 5    <NA>    R05   NA      <NA> 3.196347
#> 6    <NA>    R06   NA      <NA> 5.251142
```
