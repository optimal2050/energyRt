# An S4 class to represent sub-annual time resolution structure.

Sub-annual time resolution is represented by nested, named time-frames
and time-timeslices.

## Details

The `timetable` has one row per timeslice of the finest timeframe and
one column per timeframe. Each timeframe column holds the name of the
timeslice the row belongs to at that timeframe, the same names as in
`timeframes`: for months above hours a row reads `ANNUAL = "ANNUAL"`,
`MONTH = "m01"`, `HOUR = "m01_h00"`. The finest timeframe column names
the rows, so there is no separate `timeslice` column. Three numbers
follow:

- `share`: the length of ONE UNIT of the timeslice's timeframe, as a
  fraction of the year. For a timeslice counted in hours it is one hour,
  1/8760; for a month, a season, a day it is that timeslice's own
  length.

- `width`: how long the timeslice is on the time axis, in those units. 1
  by default; any value above zero.

- `weight`: how many times the timeslice repeats in the year, which is
  also the multiplicity of a sample. 1 by default (1 / `year_fraction`
  for a calendar that enumerates part of the year). Zero leaves the
  timeslice out; a negative weight is refused.

The hours a timeslice stands for are `share` x `width` x `weight` x
8760, and one step of the model is `share` x `width`: that product is
what the model takes as the length of the timeslice (`pTimesliceShare`),
with the weight beside it (`pTimesliceWeight`). Over the timeslices of
positive weight `share` x `width` x `weight` sums to 1.

`units` declares, per timeframe, the length of one unit in hours
(`list(HOUR = 1)`). A timeframe that is listed is counted in those
units: the share of each of its timeslices is the unit. A timeframe that
is not listed is its own unit: the share is the length of the timeslice.
A timeframe named `HOUR` is in hours whether it is listed or not, so the
share of an `HOUR` timeslice is one hour of the year in every calendar;
its width may be above 1.

A full hourly calendar (`d365_h24`) holds every hour with weight 1. A
sample of it (`d365_h24_1dps`) keeps real hours and scales them to the
year with `weight`. An averaged calendar (`s4_h24`) holds the hours of
an average day, each one hour with the days it stands for in `weight`.
`s4_hp3` cuts the day into blocks of hours: `HOUR` timeslices with the
share of one hour, the hours of a block in `width` and the days of the
season in `weight`. The numbers do not tell an averaged calendar from a
sample: a sample records the calendar it was drawn from in
`misc$sample_of` (the `name` and `id` of the source, and the source
`calendar` itself only when it is not one of the shipped
[en_calendars](https://energyRt.org/reference/en_calendars.md)), or
holds timeslices of zero weight. A calendar with neither covers the year
and has no gaps.

The label of a timeslice inside its parent (`h00` for `m01_h00`) is not
stored. It is the timeslice name without the leading part shared with
the parent's name, and `tokens` records which `timescales` vocabulary
the labels of a timeframe come from.

A calendar saved by an earlier version is brought to this form by
[`upgrade_model_calendar()`](https://energyRt.org/reference/upgrade_model_calendar.md).

## Slots

- `name`:

  character. Name of the calendar object. Use to distingush between
  different structures and subsets of time-timeslices. The name is used
  to propose default folder names for the model/scenario scripts to
  separate solutions of the same scenario with different calendar
  objects.

- `desc`:

  character. Description of the calendar object, for own references.

- `timeframes`:

  list. Named list of nested sub-annual levels with vectors of
  individual elements. The top level of the list is the highest level of
  the calendar, e.g., "ANNUAL". The lowest level is the smallest
  time-timeslice, e.g., "MONTH". "ANNUAL" is the default (hardwired) top
  level of the calendar. All other levels are optional, and create
  nested sub-annual levels of time-timeslices. The minimum number of
  time-timeslices in a timeframe is two (except for the top level).

- `tokens`:

  list. Auto-calculated from the `timetable` named list with the
  `timescales` token of each timeframe that has one, in timeframe order,
  e.g. `list(MONTH = "m12", HOUR = "h24")`; the top level has none. A
  token names the vocabulary the labels of a timeframe come from (`h24`
  is `h00`..`h23`). A timeframe whose labels belong to no registered
  token has no entry.

- `units`:

  list. Named list with the length of one unit of a timeframe in hours,
  e.g. `list(HOUR = 1)`; one optional entry per timeframe. A timeframe
  that is listed is counted in those units: the `share` of each of its
  time-timeslices is the unit and `width` counts the units. A timeframe
  that is not listed is its own unit: the `share` is the length of the
  time-timeslice. A timeframe named `HOUR` has the unit of one hour,
  listed or not: the share of an `HOUR` time-timeslice is one hour and
  its width may be above 1. Only the unit of the finest timeframe is
  read against the timetable.

- `year_fraction`:

  numeric. The fraction of a year covered by the calendar, e.g. 1 for
  annual calendar (default), 0.5 for semi-annual, 0.25 for quarterly,
  etc. Currently must be specified manually for subset calendars to
  validate the sum of the shares.

- `year_start`:

  list. `list(month = , day = )` giving the first day of the model year;
  defaults to January 1. A non-January anchor makes model year `y` span
  `[year_start(y), year_start(y + 1))`, and `y` is the STARTING
  Gregorian year – Indian "FY 2021-22" is model year 2021 – which is the
  convention
  [`timescales::calendar_build()`](https://optimal2050.github.io/timescales/r/reference/calendar_build.html)
  uses. The anchor is carried and reported only: it sets the default
  milestone labels (see
  [`year_label()`](https://energyRt.org/reference/year_label.md)) and
  does NOT yet drive timeslice-to-timestamp alignment or
  `year_fraction`.

- `utc_offset_minutes`:

  integer. Constant offset of local time from UTC, in minutes; defaults
  to 0 (UTC). E.g. 330 for IST (UTC+5:30). Carried for provenance
  alongside `year_start`; Olson time zones and DST are not supported.

- `timetable`:

  data.frame. Data frame with one row per time-timeslice of the lowest
  level and one named column per timeframe, coarsest first. Every
  timeframe is a set of time-timeslices ("timeslices") - a named
  fragment of time with a year-share. Timeframes have nested structure
  where every timeslice serves as a parent for the lower level of
  time-timeslices (children). Each timeframe column holds the name of
  the timeslice the row belongs to at that timeframe, the names listed
  in `timeframes` (`MONTH = "m01"`, `HOUR = "m01_h00"`); the column of
  the lowest timeframe names the rows. Three numbers follow. `share` is
  the length of one unit of the row's timeframe as a fraction of the
  year: one hour for a time-timeslice counted in hours, the
  time-timeslice's own length for a month, a season, a day. `width` is
  how long the time-timeslice is on the time axis, in those units;
  optional, 1 by default, any value above zero. `weight` is how many
  times the time-timeslice repeats in the year, which is also the
  multiplicity of a sample; optional, 1 by default (1 / `year_fraction`
  for a calendar that enumerates part of the year); zero leaves the
  time-timeslice out. The hours a row stands for are `share` x `width` x
  `weight` x 8760, and `share` x `width` over the rows of positive
  weight sums to `year_fraction`. A table with the labels of each
  timeframe in its columns (`HOUR = "h00"`) and an optional `timeslice`
  column is accepted on input and converted.

- `timeslice_share`:

  data.frame. Auto-calculated from the `timetable` two column data.frame
  with timeslices from all levels with their individual share in a year.
  The first column is the name of the time-timeslice, the second column
  is the share of the year covered by the time-timeslice.

- `default_timeframe`:

  character. The name of the default level of the time-timeslices used
  in the model. If not specified, the lowest level of the timeframes is
  used as the default timeframe.

- `timeframe_rank`:

  character. Auto-calculated from the `timetable` and `timeframes` slots
  named character vector with ranks of the timeframes. The rank is used
  to determine the order of the timeframes in the calendar.

- `timeslices_in_frame`:

  integer. Auto-calculated from the `timetable` Number of
  time-timeslices in every timeframe, equal to the lengths of
  `timeframes` (288 hours for twelve months of 24 hours).

- `timeslice_family`:

  data.frame. Auto-calculated from the `timetable` data.frame mapping
  "parent" to "child" timeslices in two nearest timeframes in the nested
  hierarchy. The first column is the name of the parent time-timeslice,
  the second column is the name of the child time-timeslice.

- `timeslice_ancestry`:

  data.frame. Auto-calculated from the `timetable` data.frame mapping
  "child", "grandchild", etc. timeslices to the "parent" and
  "grandparent" time-timeslices in the full hierarchy. The first column
  is the name of the (grand-) child time-timeslice, the second column is
  the name of the (grand-) parent time-timeslice.

- `next_in_timeframe`:

  data.frame. Auto-calculated from the `timetable` data.frame mapping
  chronological sequence between time-timeslices in the same timeframe.
  The first column is the name of the time-timeslice, the second column
  is the name of the next time-timeslice in the same timeframe.

- `next_in_year`:

  data.frame. Auto-calculated from the `timetable` data.frame mapping
  chronological sequence between time-timeslices in the same timeframe
  through the whole year. The first column is the name of the
  time-timeslice, the second column is the name of the next
  time-timeslice in the same timeframe.

- `misc`:

  list. Any additional data or information to store in the object.
