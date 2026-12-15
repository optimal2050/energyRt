# Bring a calendar to the current form

Returns a [calendar](https://energyRt.org/reference/class-calendar.md)
in the form the package works on: the timeslice names of each timeframe
in the timeframe columns of the timetable, no `timeslice` column, the
columns `share`, `weight` and `width`, and the slots `tokens` and
`units`.

- A calendar that keeps the labels of each timeframe in its timetable
  (`HOUR = "h00"`) and the names of the finest timeslices in a
  `timeslice` column gets the timeslice names in the timeframe columns.

- A calendar without `width` gets the column, 1 for every timeslice, and
  a calendar without `units` gets the slot, with `HOUR = 1` when it has
  the timeframe `HOUR`.

- A finest timeframe named `HOURTYPE` whose timeslices have the share of
  one hour and their length in `width` is renamed `HOUR`. One whose
  timeslices carry their own length as the share is an ordinary
  timeframe and keeps its name.

- A calendar that holds the hours of an average day as blocks (a finest
  timeframe `DAYHOUR`, each share the hours the timeslice stands for,
  weight 1, no `width` column) becomes one of hours: the timeframe is
  `HOUR`, each share is one hour, the hours go to `weight` and the width
  is

  1.  Timeslice names are kept. A message reports the conversion:
      per-timeslice data on the calendar is then that of one hour, so a
      model built on the block form has to be rebuilt, with its objects
      declared at `timeframe = "HOUR"`. The calendar of an interpolated
      scenario is left in the form its parameters were built from.

## Usage

``` r
upgrade_model_calendar(x)
```

## Arguments

- x:

  a `calendar`, or a `model`, `scenario`, `config` or `settings` object,
  whose calendars (the main one and those assigned to particular years)
  are upgraded.

## Value

An object of the class of `x` with its calendars in the current form;
`x` itself when they already are.

## Details

The tokens are recovered from the labels of the old timetable before it
is rewritten; a timeframe whose labels belong to no registered token
gets no entry. Apart from the block form (above), the timeslice names,
shares, weights and every other slot are kept, so a model gives the same
sets and parameters on the upgraded calendar. `timeslices_in_frame` is
recounted and equals `lengths(timeframes)`.

The upgrade is applied automatically where calendars enter the package:
[`load_model()`](https://energyRt.org/reference/model_store.md),
[`load_scenario()`](https://energyRt.org/reference/load_scenario.md),
[`newModel()`](https://energyRt.org/reference/newModel.md),
[`setCalendar()`](https://energyRt.org/reference/setCalendar.md),
[`interpolate_model()`](https://energyRt.org/reference/interpolate_model.md)
and the functions that take a calendar as an argument. Calling it
directly is needed only for an object read by other means
([`readRDS()`](https://rdrr.io/r/base/readRDS.html),
[`load()`](https://rdrr.io/r/base/load.html)) and inspected before it is
used.

The content hash of a model or scenario covers its calendar, so
[`model_hash()`](https://energyRt.org/reference/model_hash.md) of an
upgraded object differs from the hash recorded when it was saved in the
earlier form.

## See also

[`newCalendar()`](https://energyRt.org/reference/newCalendar.md),
[en_calendars](https://energyRt.org/reference/en_calendars.md)

## Examples

``` r
cal <- upgrade_model_calendar(en_calendars$s4_h24)
head(cal@timetable, 3)
#>    ANNUAL SEASON    HOUR        share weight width
#>    <char> <char>  <char>        <num>  <num> <num>
#> 1: ANNUAL    WIN WIN_h00 0.0001141553     90     1
#> 2: ANNUAL    WIN WIN_h01 0.0001141553     90     1
#> 3: ANNUAL    WIN WIN_h02 0.0001141553     90     1
cal@tokens
#> $SEASON
#> [1] "s4"
#> 
#> $HOUR
#> [1] "h24"
#> 
identical(upgrade_model_calendar(cal), cal)
#> [1] TRUE
```
