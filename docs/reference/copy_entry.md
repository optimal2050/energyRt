# Copy or move a stored scenario, model, repository or dataset

A stored entry is one folder in its project's store. `copy_*()` puts a
copy of it into another project (or, under a new `name`, into the same
one); `move_*()` does the same and removes the source. The copy is
checked file by file before anything is removed, and the registries of
the projects involved are rescanned.

A scenario travels whole: its inputs, its model when it embeds one, its
runs and its reports. A scenario that refers to a stored model, instead
of embedding it, needs that model in the target project too, and says
so.

## Usage

``` r
copy_scenario(object, to, name = NULL, overwrite = FALSE, model = NULL)

move_scenario(object, to, name = NULL, overwrite = FALSE, model = NULL)

copy_model(object, to, name = NULL, overwrite = FALSE)

move_model(object, to, name = NULL, overwrite = FALSE)

copy_repository(object, to, name = NULL, overwrite = FALSE)

move_repository(object, to, name = NULL, overwrite = FALSE)

copy_dataset(object, to, name = NULL, overwrite = FALSE)

move_dataset(object, to, name = NULL, overwrite = FALSE)
```

## Arguments

- object:

  the entry: its name in the open project, the path of its folder, or
  (for a scenario) the scenario itself.

- to:

  the folder of the project to copy or move into. It must be a project
  already;
  [`create_project()`](https://energyRt.org/reference/accessors.md)
  makes one.

- name:

  a new name for the entry where it lands. `NULL` (the default) keeps
  its name. A dataset is not renamed on the way.

- overwrite:

  `TRUE` replaces an entry already at the target, unless it is sealed.

- model:

  for a scenario that embeds its model: a new name for that model in the
  copy. `NULL` (the default) keeps it. A scenario that refers to a
  stored model is pointed at another one with
  [`relink_scenario()`](https://energyRt.org/reference/relink_scenario.md).

## Value

the path of the entry where it landed, invisibly.

## Details

Refused: a scenario with a solve still being written; a move of a sealed
entry (copy it, or unseal it first); a target that is not a project; a
target entry that exists, unless `overwrite = TRUE`.

## See also

[`copy_project()`](https://energyRt.org/reference/copy_project.md) for a
whole project;
[`relink_scenario()`](https://energyRt.org/reference/relink_scenario.md)
to point a scenario at another stored model.

Other store:
[`copy_project()`](https://energyRt.org/reference/copy_project.md)

## Examples

``` r
if (FALSE) { # \dontrun{
open_project("~/projects/work")
create_project("~/projects/archive")
open_project("~/projects/work")

copy_scenario("REF", to = "~/projects/archive")
move_model("MOD_A", to = "~/projects/archive")
# a second copy beside the first, under another name
copy_scenario("REF", to = "~/projects/work", name = "REF_trial")
} # }
```
