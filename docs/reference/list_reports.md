# List rendered reports

Finds the reports [`report()`](https://energyRt.org/reference/report.md)
has written, wherever they are. A report lands beside the object it
describes – `scenarios/<scenario>/reports/`, `models/<name>/reports/` –
and only reports of objects held in memory go to the project-level
[`get_reports_path()`](https://energyRt.org/reference/reports_path.md)
folder, so no single folder holds them all. The listing is read from the
`.report.yml` sidecars at call time; nothing is kept in a registry.

## Usage

``` r
list_reports(x = NULL)
```

## Arguments

- x:

  `NULL` (default) lists every report of the open project. An energyRt
  object lists the reports stored with it; a character path lists one
  reports directory.

## Value

a tibble, one row per report: `owner_type` (`"scenario"`, `"model"`,
`"repository"`, or `"project"` for the in-memory tier), `owner` (the
owning folder), `report`, `object` and `class` (what the report
describes), `template`, `formats`, `size_mb`, `created` and `file` (the
rendered file, HTML first when several formats exist).

## See also

[`report()`](https://energyRt.org/reference/report.md),
[`clear_report_cache()`](https://energyRt.org/reference/clear_report_cache.md),
[`get_reports_path()`](https://energyRt.org/reference/reports_path.md)

## Examples

``` r
if (FALSE) { # \dontrun{
list_reports()                     # the whole project
list_reports(scen)                 # one scenario
browseURL(list_reports()$file[1])
} # }
```
