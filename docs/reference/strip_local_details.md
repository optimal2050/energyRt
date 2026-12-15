# Remove machine and user information from a stored scenario

Clears the absolute paths, solver command line and — with
`scope = "share"` — the host/user provenance from a scenario, so the
folder can move between machines or leave the team.

## Usage

``` r
strip_local_details(
  object,
  path = NULL,
  scope = c("share", "store"),
  keep_solver = FALSE,
  confirm = FALSE,
  verbose = isVerbose()
)
```

## Arguments

- object:

  a scenario object.

- path:

  target directory for a cleaned copy, or `NULL` to edit in place.

- scope:

  `"share"` (default) or `"store"` — see Details.

- keep_solver:

  logical, keep the solver settings and any user-authored template code.
  `FALSE` by default.

- confirm:

  logical, required to edit in place.

- verbose:

  logical.

  Links to other scenarios, models and datasets keep their name and
  hash, and a path inside the project is made relative to it rather than
  removed, so a scenario built on a base still finds the base's tables.
  Paths deeper in the stored object are cleared as well: those of every
  stored table, the attributes a solution decoder leaves on results, and
  the source-file references of packages installed from source.

  After the pass the copy is checked with
  [`check_local_details()`](https://energyRt.org/reference/check_local_details.md),
  whose result is returned; it reports, it does not remove.

## Value

invisibly, a list with `path`, `scope`, `run_yml` (run and solution
records scrubbed), `solver_csv`, `remaining` — files that still contain
the home directory or user name after the pass, which should be empty —
and `check`, the
[`check_local_details()`](https://energyRt.org/reference/check_local_details.md)
report on the result.

## Details

`scope = "store"` removes only what breaks cross-machine use: the stored
absolute paths and the solver command line, which is the one path the
load-time rebase does not reconstruct and which every backend
regenerates when empty. Provenance is kept, because on a shared drive
"who ran this" is the point.

`scope = "share"` (default) additionally clears `hostname` and `user`
from every `run.yml`, the save-history `logfile.csv`, and user-authored
constraint code.

Structural bookkeeping is never touched — in particular `@misc$onDisk`,
which is not user-identifying and whose loss would silently return every
result as zero rows.

**Rendered reports are reported, not cleaned.** A report can embed an
absolute path or a user name inside a PDF or DOCX, where byte-level
scrubbing would corrupt the file; such files show up in `remaining`.
Remove them with
[`clear_report_cache()`](https://energyRt.org/reference/clear_report_cache.md)
— they re-render — or let
[`prepare_for_sharing()`](https://energyRt.org/reference/prepare_for_sharing.md)
drop them, which it does by default.

Passing `path` writes a cleaned copy and leaves the original working.
`path = NULL` edits in place, which is irreversible, so it is a dry run
unless `confirm = TRUE`.

## See also

[`check_local_details()`](https://energyRt.org/reference/check_local_details.md),
[`prepare_for_sharing()`](https://energyRt.org/reference/prepare_for_sharing.md),
[`scenario_artifacts()`](https://energyRt.org/reference/scenario_artifacts.md)

## Examples

``` r
if (FALSE) { # \dontrun{
open_project("~/projects/mymodel")
scen <- getScenario("REF")

# in place, on the scenario's own folder -- `confirm = TRUE` is required
# because it rewrites what is on disk
strip_local_details(scen, confirm = TRUE)
} # }
```
