# Review the local system details a folder carries

Looks through every file under a folder – including the scenario objects
stored inside compressed `.rds` / `.RData` files – for local system
details: the home directory, the login and host name, the name and email
git is configured with, and absolute paths. It also flags anything
shaped like a token or a password, and content that is unusual for model
data, such as an email address or a URL carrying a password. It reports;
it changes nothing.
[`strip_local_details()`](https://energyRt.org/reference/strip_local_details.md)
removes the details energyRt itself writes.

## Usage

``` r
check_local_details(
  object,
  extra = character(),
  max_mb = 2048,
  verbose = isVerbose()
)
```

## Arguments

- object:

  a scenario object, or the path to a folder (a stored scenario, a
  project, or any folder about to be published).

- extra:

  character, further strings to look for (names of people,
  organisations, project code names); anything matching is reported as
  `"red"`.

- max_mb:

  numeric, files above this size are not read.

- verbose:

  logical, print the report.

## Value

invisibly, a list of class `local_details_check`: `status` (`"green"`,
`"yellow"` or `"red"`), `findings` (a data frame: `file`, `kind`,
`severity`, `count`, `examples`), `skipped` (files not read), `path` and
`disclaimer`.

## Details

The result is `"green"` when nothing matched, `"yellow"` when only
unusual content matched, and `"red"` when a local system detail or a
credential-shaped string did. A publishing step is expected to pause on
yellow or red so the findings can be read and a decision taken.

**The review covers the patterns it knows**, which are the details a
machine leaves behind. What a model's own data means is not among them,
so green says that nothing matched rather than that the folder is
cleared for release – the decision to share stays with whoever shares
it.

Files larger than `max_mb` (after reading, before decompression) are
listed as not checked.

## See also

[`strip_local_details()`](https://energyRt.org/reference/strip_local_details.md),
[`prepare_for_sharing()`](https://energyRt.org/reference/prepare_for_sharing.md)

## Examples

``` r
if (FALSE) { # \dontrun{
r <- check_local_details("path/to/folder/to/publish")
r$status
r$findings
} # }
```
