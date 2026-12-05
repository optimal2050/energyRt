# Projects next to the open one, and scenarios in them

Project folders kept side by side under one parent can read each other's
scenarios by name. `list_projects()` lists them, `project_path()` gives
the folder of one, and `scenario_path()` the folder of a scenario in the
open project or in a sibling.

## Usage

``` r
list_projects(parent = dirname(get_project_root()))

project_path(project)

scenario_path(name, project = NULL, model = NULL)
```

## Arguments

- parent:

  character, the folder whose sub-folders are searched. The parent of
  the open project by default.

- project:

  character, a project's name: the name of its folder.

- name:

  character, a scenario name, or `"project::scenario"`.

- model:

  character, the model a scenario belongs to, where the name alone is
  shared by several (see
  [`getScenario()`](https://energyRt.org/reference/accessors.md)).

## Value

`list_projects()` a tibble, one row per project: `project`, `path`,
`scenarios` (how many are registered) and `open`. `project_path()` and
`scenario_path()` a path.

## Details

A project is a folder holding `energyRt_registry.csv`; its name is the
folder's name. No list of projects is kept: the parent folder of the
open project is scanned on every call. The other project is only read,
never opened or changed.

A scenario of a sibling project is named `"project::scenario"`, or by
`project =`;
[`getScenario()`](https://energyRt.org/reference/accessors.md),
[`load_scenario()`](https://energyRt.org/reference/load_scenario.md) and
the `base_year_scenario` argument of
[`interpolate_model()`](https://energyRt.org/reference/interpolate_model.md)
take both forms. Giving two different projects at once is an error.

## See also

[`open_project()`](https://energyRt.org/reference/accessors.md),
[`getScenario()`](https://energyRt.org/reference/accessors.md),
[`load_registry()`](https://energyRt.org/reference/registry.md)

## Examples

``` r
if (FALSE) { # \dontrun{
open_project("~/projects/policy")
list_projects()
scenario_path("electricity::BY2025")
scen_BY <- getScenario("electricity::BY2025")
scen_BY <- getScenario("BY2025", project = "electricity")
} # }
```
