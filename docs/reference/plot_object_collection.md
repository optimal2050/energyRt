# Plot several declared objects in one figure

The collection twin of `plot_process_year()`: selects objects out of a
`model`/`repository` with
[`getData()`](https://energyRt.org/reference/getData.md) and draws them
together, the given data as points and its interpolation as lines.
Facets are the parameter family (`cap.lo`/`cap.up` share the facet
`cap`) with free y scales, and the series key is the object, so several
declarations of one parameter can be compared.

## Usage

``` r
plot_object_collection(
  object,
  class = NULL,
  comm = NULL,
  by = "process",
  year = NULL,
  interpolate = TRUE,
  name = NULL,
  region = NULL,
  palette = "D",
  page = 1,
  ...
)
```

## Arguments

- object:

  a `model` or `repository`.

- class:

  character vector of object classes to keep, or all-negative to drop
  them (`"-trade"`); `NULL` keeps every class.

- comm:

  character vector of commodities; keeps the objects that reference any
  of them on any side, then filters rows that name a commodity.

- by:

  name of the column carrying the series (colour) key. `"process"` (the
  default) is the object itself; `"class"`, `"region"` and `"year"` are
  the other useful ones.

- year:

  integer vector, the interpolation grid; `NULL` uses the yearly range
  of the declared data.

- interpolate:

  if `FALSE`, draw the declared points only.

- name:

  character vector of slot names to restrict to (e.g. `"capacity"`).

- region, palette:

  passed through as a row filter / to the colour scale.

- page:

  which page of panels to draw: a figure holds twelve parameter
  families, and the caption says which ones and how many pages there
  are.

- ...:

  further filters for
  [`getData()`](https://energyRt.org/reference/getData.md) (`year=`,
  `timeslice=`, `col_=`regex).

## Value

a `ggplot` object, or `NULL` (invisibly) when nothing is selected.
