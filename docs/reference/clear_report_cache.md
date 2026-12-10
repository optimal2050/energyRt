# Delete rendered reports

Removes the reports
[`report()`](https://energyRt.org/reference/report.md) rendered — the
files and their `.report.yml` sidecars. **Dry-run by default.** Reports
are derived artifacts: the sidecar keys them on the object content, the
template and the render arguments, so anything removed here re-renders
on demand.

## Usage

``` r
clear_report_cache(x = NULL, dry_run = TRUE, verbose = isVerbose())
```

## Arguments

- x:

  `NULL` (default) targets every report of the open project. An energyRt
  object targets the reports stored with it; a character path targets
  one reports directory.

- dry_run:

  logical. `TRUE` (default) lists what would go without removing it.

- verbose:

  logical. Reports each folder and what was done to it.

## Value

a tibble of report groups (`owner_type`, `owner`, `report`, `formats`,
`size_mb`, `created`, `action`, `path`), visible on a dry run and
invisible otherwise. `action` is `"would_delete"`, `"deleted"` or
`"kept_sealed"`. Files no sidecar claims are listed with `report = NA`
and are removed with the rest of their folder.

## Details

Where it looks, matching
[`list_reports()`](https://energyRt.org/reference/list_reports.md): with
no argument, every reports folder of the open project — those of saved
scenarios, models and repositories and the project-level
[`get_reports_path()`](https://energyRt.org/reference/reports_path.md)
tier; for a saved object, the owning folder's `reports/`; for an object
held in memory, the project-level tier; for a character path, that
directory.

A sealed owner is an archive, and its reports are part of what was
archived. Asked for by object, a sealed owner refuses; in a project-wide
call it is skipped and reported as `"kept_sealed"`.

## See also

[`list_reports()`](https://energyRt.org/reference/list_reports.md),
[`clear_levcost_cache()`](https://energyRt.org/reference/clear_levcost_cache.md),
[`scenario_artifacts()`](https://energyRt.org/reference/scenario_artifacts.md)

## Examples

``` r
if (FALSE) { # \dontrun{
clear_report_cache()                        # the whole project, dry run
clear_report_cache(scen)                    # one scenario, dry run
clear_report_cache(scen, dry_run = FALSE)   # remove them
} # }
```
