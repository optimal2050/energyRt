# Create new weather object

`weather` is a data-carrying class with exogenous shocks used to
influence operation of processes in the model.

## Usage

``` r
newWeather(
  name = "",
  desc = "",
  unit = as.character(NA),
  units = data.frame(),
  geoframe = character(),
  region = character(),
  timeframe = character(),
  defVal = data.frame(),
  cluster = data.frame(),
  weather = data.frame(),
  interpolation = data.frame(),
  misc = list(),
  ...
)

# S4 method for class 'weather'
update(object, ...)
```

## Arguments

- name:

  character. Name of the weather factor, used in sets.

- desc:

  character. Description of the weather factor.

- unit:

  character, the object's own measure, stored in `@units$wval`. See
  [`getUnit()`](https://energyRt.org/reference/getUnit.md).

- units:

  data.frame. Unit of the weather series. A weather factor is
  DIMENSIONLESS by default and that is the common case; a unit is
  declared only when the series carries a real measure, and then it is
  used for reporting and for a cross-check against what a process
  expects – never for conversion.

- geoframe:

  character. Optional. The geoscale level this object's regions are
  expressed at; unset (the default) derives it from the region codes.
  See `technology@geoframe` for the full rule, including the consistency
  checks it turns on. A weather factor is multiplicative and balances
  nothing, so no commodity rule applies. This is the class where
  declaring the level matters most: left unset, a series whose data
  names no region spans every region of every level, where naming the
  level scopes it to that level alone.

- region:

  character. Region(s) the weather factor is declared at. May be a
  COARSER region of the model's geoscale than the processes that use it:
  a process reads the series at its own region when the object serves
  it, otherwise at the NEAREST ancestor that does. One profile declared
  at a parent therefore feeds every child region from a single stored
  series instead of being copied per child. Unset means every region. A
  process whose region the object neither serves nor has an ancestor for
  is an error – the factor is multiplicative and defaults to 0, so an
  unresolved link would shut the process down silently.

- timeframe:

  character. Timeframe of the weather factor.

- defVal:

  data.frame. The value of the timeslices and regions the series gives
  no row for: `defVal = 0` in `newWeather()` for a solar profile without
  its night hours, stored as `defVal$wval`. Recommended whenever rows
  are left out: with no `defVal`, a missing timeslice or region that a
  process reads is an error. It fills the timeslices of the series' own
  `timeframe`, and the regions without rows when `region` is empty.
  `config@defVal$pWeather` sets it for every series of a model that has
  none of its own.

- cluster:

  data.frame. Declaration of the object's parallel series. For weather a
  cluster is a RESOURCE TIER – one profile per grade of the same
  resource, so a single object covers a whole tier set instead of one
  hand-named object per tier. This slot declares WHAT the tiers are; the
  per-tier values live in the `cluster` column of `weather`. It is
  REQUIRED whenever that column carries a label, and authoritative:
  labels are never harvested from the series, so a misspelled tier is an
  error rather than a series nobody asked for. At interpolation each
  tier referenced by a process is cloned into an ordinary weather object
  named with the model's cluster prefix (`WWIN` tier `T3` -\>
  `WWIN_CLT3`), so the backends only ever see plain series. A consumer
  finds its tier BY CLUSTER NAME: a `weather` link row of a technology,
  storage or supply carrying `cluster = "T3"` reads this object's `T3`
  rows. A link row with no cluster reads an unclustered object whole, as
  before, and is an ERROR against a clustered one – the factor is
  multiplicative, so "every tier at once" has no reading. LIMITATION –
  there are deliberately no share columns. A share ties parallel parts'
  capacity or activity to fixed proportions, and a capacity-factor
  series has neither. Size the tiers on the processes that read them.

  cluster

  :   character. Tier label, used in the expanded object name.

  desc

  :   character. Description of the tier.

  region

  :   character. Region(s) the tier's series is declared for, NA for
      everywhere. Intersected with the object's own `region` slot. A
      process whose region no tier series covers (directly or through
      the nearest ancestor) is an error, not a silent zero.

  order

  :   integer. Reporting order, 1 = the best tier. Without it labels
      sort alphabetically and "T10" would precede "T2".

- weather:

  data.frame. Weather factor values. Every timeslice and region a
  process reads needs a value, 0 included, in that timeslice or region
  or in a coarser one; `defVal` gives the value of the missing ones.

  cluster

  :   character. Tier this row belongs to, NA for every tier. See the
      `cluster` slot.

  wyear

  :   integer. Weather year the row was observed in, NA for every
      weather year. One object can hold the series of several weather
      years; a build reads those named by `interpolate_model(wyear = )`.
      Not together with `year` in one object.

  region

  :   character. Region name to apply the parameter, NA for every
      region.

  year

  :   integer. Model year the row applies to, NA for every year. The
      years between the given ones take the previous value, those before
      the first and after the last the nearest; `interpolation` sets
      another rule. Not together with `wyear` in one object.

  timeslice

  :   character. Time timeslice to apply the parameter, NA for every
      timeslice.

  wval

  :   numeric. Weather factor value.

- interpolation:

  data.frame. The interpolation rule of the series over the model years,
  for the rows that name a `year`:
  `interpolation = list(wval = "back.inter.forw")` in `newWeather()` for
  a linear change between the given years. The default is
  `back.prev.forw`, which holds each value until the next one given.
  `back` fills the years before the first, `forw` those after the last,
  and `inter` (linear), `prev` or
  [`next`](https://rdrr.io/r/base/Control.html) those in between. A
  model year the rule leaves without a value is an error. The rule holds
  for the whole object, its clusters included.

- misc:

  list. Additional information.

- ...:

  slot-names with data to update (see `newWeather`)

- object:

  object of class weather

## Value

weather object with given specifications.

## Details

Weather factors are separated from the model parameters and can be added
or replaced for different scenarios.

`wyear` is the year the weather was observed in: alternative conditions
for the same model year. A build reads the weather years named by
`interpolate_model(wyear = )` or declared on the model; with several,
one set of capacities is operated in each of them, and costs enter the
objective as their weighted mean. Most series need only `wyear`.

`year` is the model year a row applies to: the series changes along the
horizon, for example with better turbines. The years between the given
ones take the previous value, those before the first and after the last
take the nearest (`back.prev.forw`). Another rule is set with
`interpolation`, for example `list(wval = "back.inter.forw")` for a
linear change; a model year the rule leaves without a value is an error.

One object uses `year` or `wyear`, not both. For a trend on top of
weather years, give the trend as a second weather object, with `year`
and `timeframe = "ANNUAL"`, and link the process to both: the factors
multiply.

## Examples

``` r
if (FALSE) { # \dontrun{

# use/make time resolution of the model: timetalbe
ttbl <- make_timetable(tsl_levels$d365_h24)
ttbl

WSOL <- newWeather(
  name = "WSOL",
  desc = "Horiontal solar PV capacity factor",
  timeframe = "HOUR",
  defVal = 0, # the hours without a row
  weather = data.frame(
    region = "R1",
    wyear = 2015, # the year of observation
    timeslice = ttbl$HOUR,
    wval = runif(nrow(ttbl), 0., 1) # use your data
  )
)

# ageing of the panels: one factor per model year, linear in between
WAGE <- newWeather(
  name = "WAGE",
  timeframe = "ANNUAL",
  weather = data.frame(year = c(2025, 2050), wval = c(1, 0.9)),
  interpolation = list(wval = "back.inter.forw")
)
} # }
```
