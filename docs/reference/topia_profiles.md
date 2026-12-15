# TOPIA input profiles

Expand TOPIA's per-region profiles (`topia$weather`, `topia$demand`,
`topia$stock`) to a set of regions for a chosen calendar, returning a
list of three tidy data.frames.

## Usage

``` r
topia_profiles(
  regions,
  calendar = c("d365_h24_1dps", "d365_h24"),
  dataset = NULL,
  source = c("saved", "ideea"),
  resources = c(WSOL = "WSOL", WWIN = "WWIN", WHYD = "WHYD"),
  cluster = 1L,
  diversify = NULL
)
```

## Arguments

- regions:

  character vector of geoscale codes: a province of the TOPIA map
  (`R01`–`R12`), a zone (`Z1`–`Z5`) or the nation (`TOPIA`). An unknown
  code is an error that lists what is known.

- calendar:

  target resolution: `"d365_h24_1dps"` (one day per season of the hourly
  year, 96 hourly timeslices, the default) or `"d365_h24"` (365 days x
  24 hours, 8,760). These are the only two the shipped profiles are
  built for.

- dataset:

  `"sample"`, the one shipped set; `NULL` (the default) is the same.

- source:

  `"saved"` (packaged data, default) or `"ideea"` (re-aggregate from
  [`IDEEA::ideea_modules`](https://ideea-model.github.io/IDEEA/reference/ideea_modules.html)
  if installed). The IDEEA route yields one region-agnostic shape per
  resource and replicates it to every region.

- resources:

  named character vector mapping resource keys (`WSOL`, `WWIN`, `WHYD`)
  to IDEEA element names, used when `source = "ideea"`.

- cluster:

  integer, which IDEEA resource cluster to use (`source = "ideea"`).

- diversify:

  defunct. TOPIA's profiles are per region and are not scaled copies of
  one shape, so there is nothing to diversify; passing it warns and
  changes nothing.

## Value

a list of tidy data.frames: `weather` (`resource`, `region`,
`timeslice`, `wval`), `demand` (`region`, `timeslice`, `load` – a
relative load shape) and `stock` (`region`, `tech`, `gw` – base-year
capacity, replicated across `regions`).

## Details

One input dataset ships, `"sample"`: a measured hourly set on
`d365_h24`, with wind in three site grades and solar in two mountings.
Multi-day calm spells survive only at that resolution, so it is where
flexibility has something to earn. On the sampled calendar
`d365_h24_1dps` (one day per season) the profiles are the hourly ones on
the four sampled days: the grades are kept, the calm spells are not.
Closed-form profiles for any calendar come from
[`topia_simulate()`](https://energyRt.org/reference/topia_simulate.md).

A request for a coarser geoscale code – a zone, or the nation – averages
its member regions, which is what a copperplate zone sees.

Not to be confused with the near-namesake
[`topia_profile()`](https://energyRt.org/reference/topia_profile.md),
which takes no TOPIA data at all: it generates a synthetic step / sine /
cosine / hex shape over any calendar and returns a single data.frame.

## See also

[topia](https://energyRt.org/reference/topia.md),
[`topia_profile()`](https://energyRt.org/reference/topia_profile.md),
[en_calendars](https://energyRt.org/reference/en_calendars.md)

Other topia: [`topia`](https://energyRt.org/reference/topia.md),
[`topia_profile()`](https://energyRt.org/reference/topia_profile.md),
[`topia_simulate()`](https://energyRt.org/reference/topia_simulate.md)

## Examples

``` r
# weather, demand and stock for two provinces of the TOPIA map
prof <- topia_profiles(c("R01", "R02"), calendar = "d365_h24_1dps")
head(prof$weather, 3)
#>   resource cluster region timeslice  wval
#> 1     WHYD    <NA>    R01  d015_h00 0.516
#> 2     WHYD    <NA>    R01  d015_h01 0.516
#> 3     WHYD    <NA>    R01  d015_h02 0.516
```
