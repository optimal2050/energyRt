# Plot process investment / availability windows

A Gantt-style chart of when each technology (and storage) can be
**built** (solid bar, from `@start` to `@end`; defaults to the horizon
when the slots are empty) and how long the last-built vintage can
**operate** (translucent tail, `end + olife`). Faceted by region when
the windows differ regionally.

`autoplot(model, type = "windows")` and
`autoplot(repository, type = "windows")` dispatch here.

## Usage

``` r
plot_process_windows(object, region = NULL, horizon = NULL)

# S3 method for class 'model'
autoplot(
  object,
  type = c("windows", "objects"),
  class = NULL,
  comm = NULL,
  by = "process",
  ...
)

# S3 method for class 'repository'
autoplot(
  object,
  type = c("windows", "objects"),
  class = NULL,
  comm = NULL,
  by = "process",
  ...
)
```

## Arguments

- object:

  a `model` / `repository` object (autoplot methods).

- region:

  character vector to filter regions, or `NULL` (all).

- horizon:

  a `horizon` object used for defaults; taken from the model's config
  automatically (optional for a repository).

- type:

  `"windows"` for the investment and operating windows, `"objects"` for
  the declared objects over years
  ([`plot_object_collection()`](https://energyRt.org/reference/plot_object_collection.md)).
  Passing `class`, `comm` or `by` selects `"objects"`.

- class, comm, by:

  passed on to
  [`plot_object_collection()`](https://energyRt.org/reference/plot_object_collection.md):
  which object classes to keep, which commodities they must reference,
  and the column carrying the series key.

- ...:

  passed on to `plot_process_windows()` or
  [`plot_object_collection()`](https://energyRt.org/reference/plot_object_collection.md).

## Value

A `ggplot` object.

## Examples

``` r
if (FALSE) { # \dontrun{
autoplot(mod, type = "windows")
autoplot(repo, horizon = newHorizon(2020:2050))
} # }
```
