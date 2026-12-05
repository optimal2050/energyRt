# Check a written matrix

Reads back the matrix of a run written on the matrix route
(`lang = "mm"`) and reports its structure and its numbers.
[`write_model()`](https://energyRt.org/reference/write_model.md) runs
the check after the matrix is written and stops when the matrix cannot
be solved as written; `check_matrix = FALSE` in the solver options turns
that off. A file above `check_matrix_max_gb` (4 by default) is not
checked unless the options say `check_matrix = TRUE`.

## Usage

``` r
check_matrix(
  x,
  run = NULL,
  small = 1e-04,
  large = 1e+06,
  verbose = isVerbose()
)
```

## Arguments

- x:

  a scenario, or the folder of a run holding `model.mps` and its index
  files.

- run:

  the run to check when the scenario has more than one; the run the
  scenario holds by default.

- small, large:

  thresholds for the counts of small and large numbers.

- verbose:

  `FALSE` returns the result without printing it.

## Value

an object of class `matrix_check`, invisibly: the counts, the findings
(`hard`, `soft`) and `tables` by equation and variable. Its print method
shows the tables.

## Details

Stopping findings: row or column counts, senses or right-hand sides that
disagree with the index files; a coefficient that is not finite; an
entry written twice; a row with no entries whose right-hand side cannot
be met; a lower bound above an upper bound.

Reported findings: coefficients spanning more than eight orders of
magnitude, right-hand sides above `large`, single-entry rows that fix a
column at zero, objective columns that are in no constraint, explicit
zeros.

The whole matrix is held in memory while it is checked.

## See also

[`audit_coefficients()`](https://energyRt.org/reference/audit_coefficients.md),
[`check_feasibility()`](https://energyRt.org/reference/check_feasibility.md)

## Examples

``` r
if (FALSE) { # \dontrun{
mod <- build_topia("Z3", as = "model")
scen <- interpolate_model(mod, name = "REF")
scen <- write_model(scen, solver = solver_options$mm_highs)
chk <- check_matrix(scen)
chk$tables$largest
} # }
```
