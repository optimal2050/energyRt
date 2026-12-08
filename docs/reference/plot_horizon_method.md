# Visualize a Horizon object

[`autoplot()`](https://ggplot2.tidyverse.org/reference/autoplot.html) is
the ggplot2-idiomatic entry point and returns the same `ggplot` object
as [`plot()`](https://energyRt.org/reference/draw.md), so the result can
be further customised with `+ ...` layers.

When the horizon carries a base year, the milestones that are GIVEN
rather than optimised are washed out and a rule is drawn at the last
given year: milestones before the base year are history and enter no LP
at all, so they are washed more heavily than the base year, which is
solved on its own (`horizon_segment = "base_year"` in
[`interpolate_model()`](https://energyRt.org/reference/interpolate_model.md)).
The caption says which is which. A horizon with no base year is drawn
unchanged.

A milestone that is solved on a calendar of its own –
`intervals$calendar`, which
[`setCalendar()`](https://energyRt.org/reference/setCalendar.md) writes
with `years = ` – is labelled with that calendar's name inside its
interval. The column holds names, so the figure needs nothing but the
horizon.

## Usage

``` r
# S3 method for class 'horizon'
autoplot(object, ...)
```

## Arguments

- object:

  An object of class `horizon`.

- ...:

  Additional optional arguments: `hjust` (numeric) to adjust the
  horizontal position of the intervals, accepts values between 0 and 1.
  `palette` (character), the viridis option of the year gradient, `"G"`
  by default. `legend` (logical), `TRUE` adds the colour bar of the
  gradient; the years are on the axis, so it is off by default.

## Value

A `ggplot` object.
