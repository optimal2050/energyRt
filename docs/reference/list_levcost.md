# List cached levelized costs

Finds the results
[`levcost()`](https://energyRt.org/reference/levcost.md) has cached,
wherever they are. A result is kept beside the object it was priced in –
`models/<name>/levcost/` for a saved model (ex ante),
`scenarios/<scenario>/levcost/` for a scenario (ex post) – and results
for objects held in memory go to the project-level
[`get_levcost_cache_path()`](https://energyRt.org/reference/reports_path.md)
folder. The listing is read from the sidecars at call time; nothing is
kept in a registry.

## Usage

``` r
list_levcost(x = NULL)
```

## Arguments

- x:

  `NULL` (default) lists every cached result of the open project. An
  energyRt object lists the results stored with it; a character path
  lists one cache directory.

## Value

a tibble, one row per cached result: `owner_type` (`"scenario"`,
`"model"`, `"repository"`, or `"project"` for the in-memory tier),
`owner` (the owning folder), `process`, `class` (of what was priced; a
`"scenario"` entry is an ex-post result), `method`, `size_mb`, `created`
and `file` (read it with
[`readRDS()`](https://rdrr.io/r/base/readRDS.html)).

## See also

[`levcost()`](https://energyRt.org/reference/levcost.md),
[`clear_levcost_cache()`](https://energyRt.org/reference/clear_levcost_cache.md),
[`list_reports()`](https://energyRt.org/reference/list_reports.md)

## Examples

``` r
if (FALSE) { # \dontrun{
list_levcost()             # the whole project
list_levcost(scen)         # ex-post results of one scenario
readRDS(list_levcost()$file[1])
} # }
```
