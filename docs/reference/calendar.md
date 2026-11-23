# Create timetable of time-timeslices from given structure as a list

Create timetable of time-timeslices from given structure as a list

## Usage

``` r
make_timetable(
  struct = list(ANNUAL = "ANNUAL"),
  year_fraction = 1,
  warn = FALSE
)
```

## Arguments

- struct:

  named list of timeframes with sets of timeslices and optional shares
  of every timeslice or frame in the nest

- year_fraction:

  numeric. The fraction of a year covered by the calendar, e.g. 1 for
  annual calendar (default), 0.5 for semi-annual, 0.25 for quarterly,
  etc. Currently must be specified manually for subset calendars to
  validate the sum of the shares.

- warn:

  logical, if TRUE, warning will be issued if `ANNUAL` level does not
  exists in the given structure. The level will be auto-created to
  complete the time-structure.

## Value

A data.frame in the layout a calendar stores: one column per timeframe
holding the timeslice names of that timeframe, then `share`, `weight`
and `width` (1). The finest timeframe column names the rows.

## Examples

``` r
make_timetable()
#>    ANNUAL share weight width
#>    <char> <num>  <num> <num>
#> 1: ANNUAL     1      1     1
make_timetable(list("SEASON" = c("WINTER", "SUMMER")))
#>    ANNUAL SEASON share weight width
#>    <char> <char> <num>  <num> <num>
#> 1: ANNUAL SUMMER   0.5      1     1
#> 2: ANNUAL WINTER   0.5      1     1
make_timetable(list("SEASON" = c("WINTER" = .6, "SUMMER" = .4)))
#>    ANNUAL SEASON share weight width
#>    <char> <char> <num>  <num> <num>
#> 1: ANNUAL SUMMER   0.4      1     1
#> 2: ANNUAL WINTER   0.6      1     1
make_timetable(list(
  "SEASON" = list(
    "WINTER" = list(.3, DAY = c("MORNING", "EVENING")),
    "SUMMER" = list(.7, DAY = c("MORNING", "EVENING"))
  )
))
#>    ANNUAL SEASON            DAY share weight width
#>    <char> <char>         <char> <num>  <num> <num>
#> 1: ANNUAL SUMMER SUMMER_EVENING  0.35      1     1
#> 2: ANNUAL SUMMER SUMMER_MORNING  0.35      1     1
#> 3: ANNUAL WINTER WINTER_EVENING  0.15      1     1
#> 4: ANNUAL WINTER WINTER_MORNING  0.15      1     1

make_timetable(list(
  "SEASON" = list("WINTER" = .3, "SUMMER" = .7),
  "DAY" = c("MORNING", "EVENING")
))
#>    ANNUAL SEASON            DAY share weight width
#>    <char> <char>         <char> <num>  <num> <num>
#> 1: ANNUAL SUMMER SUMMER_EVENING  0.35      1     1
#> 2: ANNUAL SUMMER SUMMER_MORNING  0.35      1     1
#> 3: ANNUAL WINTER WINTER_EVENING  0.15      1     1
#> 4: ANNUAL WINTER WINTER_MORNING  0.15      1     1
```
