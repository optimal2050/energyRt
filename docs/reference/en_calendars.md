# Example calendars

A named list of ready-to-use
[calendar](https://energyRt.org/reference/class-calendar.md) objects
covering common sub-annual time resolutions. Pass any element to
[`newModel()`](https://energyRt.org/reference/newModel.md) /
[`setCalendar()`](https://energyRt.org/reference/setCalendar.md),
inspect it with [`plot()`](https://energyRt.org/reference/draw.md) /
[`autoplot()`](https://ggplot2.tidyverse.org/reference/autoplot.html),
or use it as a template for
[`newCalendar()`](https://energyRt.org/reference/newCalendar.md).

## Usage

``` r
en_calendars
```

## Format

A named list of `calendar` objects:

- annual:

  Annual resolution (1 timeslice).

- s4_hp3:

  BLOCKS: four seasons x three blocks of hours `DAY/PEAK/NIGHT` at
  `HOUR`: `DAY` is h06 to h16 (11 hours wide), `PEAK` h17 to h20 (4),
  `NIGHT` h21 to h05 (9); weight 90 to 92 days (12 timeslices).

- m12, m12a:

  Monthly resolution, day-proportional shares – `m01..m12` and
  `JAN..DEC` labels respectively (12 timeslices).

- q4:

  Calendar quarters `Q1..Q4`, day-proportional (4 timeslices).

- s4:

  Meteorological seasons `WIN/SPR/SUM/FAL` in calendar order,
  day-proportional 90/92/92/91 shares (4 timeslices).

- s4_h24:

  AVERAGED: an average day per season, seasons x 24 hours (96
  timeslices) at `HOUR`, weight 90 to 92 days.

- m12_h24:

  AVERAGED: an average day per month, months x 24 hours (288 timeslices)
  at `HOUR`, weight 28 to 31 days.

- wd7_h24:

  AVERAGED: weekday (`MON..SUN`) x 24 hours (168 timeslices) at `HOUR`,
  weight 52.14.

- w52_h24:

  AVERAGED: week (`w01..w52`) x 24 hours (1248 timeslices) at `HOUR`,
  weight 7.02.

- d365:

  Daily resolution, 365 days.

- d365_h24:

  Full hourly year: 365 days x 24 hours (8760 timeslices).

- m12_subset_q1:

  SAMPLED: `m12` filtered to Jan-Mar; `year_fraction` = 90/365.

- d365_h24_1dpm:

  SAMPLED: one day per month at hourly resolution (288 timeslices,
  `year_fraction` ~ 12/365).

- d365_h24_1dps:

  SAMPLED: one day per season at hourly resolution (d015/d105/d196/d288,
  96 timeslices, `year_fraction` ~ 4/365).

- d365_h24_3dpm:

  SAMPLED: three days IN A ROW per month at hourly resolution (the
  `1dpm` day plus the two that follow it, 864 timeslices,
  `year_fraction` ~ 36/365). The contiguous block is the point: storage
  closes its cycle per block, so a store can carry energy over 72 hours,
  which a one-day sample cannot represent.

- d365_h24_1wps:

  SAMPLED: one week per season at hourly resolution (seven days in a row
  from each `1dps` day, 672 timeslices, `year_fraction` ~ 28/365).

- d365_h24_1wpm:

  SAMPLED: one week per month at hourly resolution (seven days in a row
  from each `1dpm` day, 2016 timeslices, `year_fraction` ~ 84/365). It
  contains `1dpm`, `3dpm` and `1wps`.

- m12_d365_h24:

  IRREGULAR: `d365_h24` with months (28-31 days) above the days of the
  year; same day and hour timeslices, so a commodity can balance by
  month.

- m12_d365_h24_1dpm:

  SAMPLED: `m12_d365_h24` on the twelve days of `d365_h24_1dpm` (288
  timeslices).

The mainstream designs (`m12` .. `d365_h24` and the first three sampled
entries) are generated from the `timescales` catalog at DATA-BUILD time.
Sampled calendars carry `year_fraction < 1` and solve partial years
natively: their timetables are row subsets of the parent's (never
rebuilt with
[`make_timetable()`](https://energyRt.org/reference/calendar.md), which
would renormalise the shares) with the surviving `sum(share)` passed as
`year_fraction`. Each records the calendar it was drawn from in
`misc$sample_of`, by `name` and `id`: the source is one of the calendars
shipped here, so it is not stored with the sample. The record is how a
gap between sampled days is located for storage. See
`data-raw/calendars.R` for the generating script.

## Details

Only GENERIC calendars are shipped. Calendars belonging to a particular
model travel with it: the unit kits' symmetric calendars are
`topia$modules$unit$calendars`.

Three numbers describe a timeslice: `share`, the length of one unit of
its timeframe as a fraction of the year; `width`, its length in those
units; and `weight`, how many times it repeats. `HOUR` is one hour of
the year, 1/8760, in every calendar. `d365_h24` and `m12_d365_h24` hold
all of them with weight 1; their samples keep real hours and scale them
to the year with `weight`, and record the calendar they were drawn from.
The four `*_h24` calendars under a season, a month, a weekday or a week
are averaged calendars: each timeslice is one hour of an average day,
with the days it stands for in `weight` and no source. `s4_hp3` cuts the
day into blocks of hours, `HOUR` timeslices several hours wide: the
hours of a block are in `width` and the days of the season in `weight`.
Per-timeslice data is that of one step, `share` x `width`. See
[`newCalendar()`](https://energyRt.org/reference/newCalendar.md).

## See also

[`newCalendar()`](https://energyRt.org/reference/newCalendar.md),
[`make_timetable()`](https://energyRt.org/reference/calendar.md),
[en_horizons](https://energyRt.org/reference/en_horizons.md)

## Examples

``` r
names(en_calendars)
#>  [1] "annual"            "m12"               "m12a"             
#>  [4] "q4"                "s4"                "s4_h24"           
#>  [7] "m12_h24"           "wd7_h24"           "w52_h24"          
#> [10] "d365"              "d365_h24"          "s4_hp3"           
#> [13] "m12_subset_q1"     "d365_h24_1dps"     "d365_h24_1dpm"    
#> [16] "d365_h24_3dpm"     "d365_h24_1wps"     "d365_h24_1wpm"    
#> [19] "m12_d365_h24"      "m12_d365_h24_1dpm"
plot(en_calendars$s4_hp3)

# an averaged calendar and a sample both hold single hours; the sample records its source
head(en_calendars$s4_h24@timetable, 2)
#>    ANNUAL SEASON    HOUR        share weight width
#>    <char> <char>  <char>        <num>  <num> <num>
#> 1: ANNUAL    WIN WIN_h00 0.0001141553     90     1
#> 2: ANNUAL    WIN WIN_h01 0.0001141553     90     1
en_calendars$d365_h24_1dps@misc$sample_of$name
#> [1] "d365_h24"
# blocks of hours: the unit is the hour, the length is in `width`
head(en_calendars$s4_hp3@timetable, 3)
#>    ANNUAL SEASON      HOUR        share weight width
#>    <char> <char>    <char>        <num>  <num> <num>
#> 1: ANNUAL    WIN   WIN_DAY 0.0001141553     90    11
#> 2: ANNUAL    WIN  WIN_PEAK 0.0001141553     90     4
#> 3: ANNUAL    WIN WIN_NIGHT 0.0001141553     90     9
en_calendars$s4_hp3@units
#> $HOUR
#> [1] 1
#> 
names(en_calendars$s4_h24@timeframes)
#> [1] "ANNUAL" "SEASON" "HOUR"  
names(en_calendars$d365_h24_1dps@timeframes)
#> [1] "ANNUAL" "YDAY"   "HOUR"  
en_calendars$d365_h24_1dps@misc$sample_of$name
#> [1] "d365_h24"
```
