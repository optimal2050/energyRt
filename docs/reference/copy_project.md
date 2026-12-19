# Copy or move a project

`copy_project()` copies a project folder, with every store and the
registry, to a new place; `move_project()` does the same and removes the
source. The copy is checked file by file before the source is removed.
Stored paths are relative to the project, so the copy is a working
project as it stands. A moved project that was open is opened at its new
place.

## Usage

``` r
copy_project(from, to)

move_project(from, to)
```

## Arguments

- from:

  the folder of the project.

- to:

  the folder it goes to: one that does not exist yet, or an empty one.
  The root of an R package is refused, as in
  [`open_project()`](https://energyRt.org/reference/accessors.md).

## Value

the path of the project where it landed, invisibly.

## Details

Refused: a project with a solve still being written; a move while
another session has the project open; a target inside the source.

## See also

[`copy_scenario()`](https://energyRt.org/reference/copy_entry.md) and
its siblings for single entries;
[`delete_project()`](https://energyRt.org/reference/project.md).

Other store:
[`copy_entry`](https://energyRt.org/reference/copy_entry.md)

## Examples

``` r
if (FALSE) { # \dontrun{
copy_project("~/projects/work", to = "~/projects/work_backup")
move_project("~/projects/work", to = "D:/projects/work")
} # }
```
