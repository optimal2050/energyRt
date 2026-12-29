# energyRt

[![Lifecycle:
maturing](https://img.shields.io/badge/lifecycle-maturing-blue.svg)](https://lifecycle.r-lib.org/articles/stages.html)
[![License: Apache
2.0](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](https://opensource.org/licenses/Apache-2.0)

> **An R framework for building, solving and analyzing energy system
> optimization models.**

**energyRt** (*energy* system modeling *R-t*oolbox, /ˈɛnərdʒi ɑrt/) is
an R package for capacity expansion and dispatch modeling of energy
systems. The modeler describes a system as a set of objects:
commodities, technologies, storage, trade, supply, demand and policies.
energyRt generates a least-cost linear optimization problem from them,
passes it to a solver and returns the solution as tables. The package is
a framework and not a model of a particular system; a teaching model,
TOPIA, is included.

Documentation: [energyRt.org](https://energyrt.org) · [Get
started](https://energyrt.org/articles/energyRt.html) · [Cheat
sheets](https://energyrt.org/articles/cheatsheets.html) · [Function
reference](https://energyrt.org/reference/index.html)

## Design principles

- **Component-based formulation.** A system is described by objects with
  tabular data. The sets, mappings, equations and solver files are
  generated from them.
- **Reusable components.** Objects are kept in repositories and shared
  between models. A scenario adds objects or settings to a model and
  leaves the model itself unchanged.
- **Resolution as a setting.** The calendar, the regional hierarchy and
  the planning horizon are declared separately from the processes.
  Commodities of one model can balance at different temporal and spatial
  levels, and a model can be solved on a sample of the year or a part of
  its regions.
- **Choice of solver.** The same model can be solved through GLPK, JuMP,
  Pyomo or GAMS, or as a matrix, with open-source or commercial solvers,
  locally or remotely.
- **Reproducible studies.** Models, scenarios and solver runs are saved
  in a project. Solutions can be verified, compared and reported from
  the same R session.

## Model structure

![Three columns: process diagrams of a solar plant, a gas plant, a
battery and a transmission line; nested regions as stacked map planes
with the calendar and planning horizon; and the solved daily dispatch,
storage levels and generation mix](reference/figures/readme-model.png)

Three columns: process diagrams of a solar plant, a gas plant, a battery
and a transmission line; nested regions as stacked map planes with the
calendar and planning horizon; and the solved daily dispatch, storage
levels and generation mix

*The teaching model TOPIA: (1) components as declared; (2) regions,
calendar and planning horizon; (3) solution of the reference scenario.*

1.  **Components.** Commodities, and the processes that supply, convert,
    store, trade and consume them, are R objects (“bricks” in the
    documentation). Each can be drawn and inspected before the model is
    solved.
2.  **Space and time.** Regions form a hierarchy
    ([geoscales](https://github.com/optimal2050/geoscales)) and the year
    is divided by a nested calendar
    ([timescales](https://github.com/optimal2050/timescales)). Each
    commodity balances at a chosen level of both: in TOPIA, coal and gas
    by zone, electricity by province and hour.
3.  **Solution.** The model is interpolated over the planning horizon,
    written for the selected solver and solved. Capacities, flows,
    storage levels, costs and prices are returned at the resolution of
    the model.

## Installation

``` r

pak::pkg_install(c("optimal2050/energyRt", "glpsol"))
```

The `glpsol` package contains the GLPK solver, which is sufficient for
small models. Other solvers are described in the [installation
guide](https://energyrt.org/articles/install.html);
[`en_check_dependencies()`](https://energyRt.org/reference/en_check.md)
lists those found.

## Example

The smallest version of TOPIA has one province with a gas plant, a solar
plant and a battery, and four representative days of 24 hours. GLPK
solves it in seconds.

``` r

library(energyRt)

TOPIA_TINY <- build_topia(
  preset = "tiny",
  as = "model",
  name = "TOPIA_TINY"
)

REF <- solve_model(
  TOPIA_TINY,
  name = "REF",
  solver = solver_options$glpk
)

getData(REF, name = "vTechCap", merge = TRUE)   # installed capacity
autoplot(REF, type = "generation")              # generation by year
```

[Get started](https://energyrt.org/articles/energyRt.html) builds a
first model object by object. [TOPIA
I](https://energyrt.org/articles/topia-build.html) and [TOPIA
II](https://energyrt.org/articles/topia-use.html) build the full
teaching model and solve it under several scenarios.

## Features

- [**Processes**](https://energyrt.org/articles/model-bricks.html) with
  several inputs and outputs, auxiliary flows and emissions
- [**Storage**](https://energyrt.org/articles/storage.html) with
  separately sized charger, reservoir and discharger
- [**Time**](https://energyrt.org/articles/resolution.html#time-calendars-and-horizons):
  nested calendars up to hourly, representative periods, several weather
  years
- [**Space**](https://energyrt.org/articles/resolution.html#space-regions-and-geoscales):
  multi-level regions, regional subsets and aggregation
- [**Vintages and
  clusters**](https://energyrt.org/articles/variants.html): build years
  and resource grades within one object
- [**Policies**](https://energyrt.org/articles/model-bricks.html#policies-and-custom-constraints):
  taxes, subsidies and user-defined constraints
- [**Solution methods**](https://energyrt.org/articles/model-size.html):
  perfect foresight, recursive, by sample, by region
- [**Solvers**](https://energyrt.org/articles/workflow.html#choosing-a-backend):
  GLPK, HiGHS, CBC, CPLEX and cuOpt (GPU); local, on NEOS or in the
  cloud
- [**Projects**](https://energyrt.org/articles/scenario-management.html):
  saved models, scenarios and runs; results on disk in Arrow format
- [**Validation**](https://energyrt.org/articles/debugging.html): checks
  of the inputs, the matrix and the solution
- [**Analysis**](https://energyrt.org/articles/reports.html): energy
  balances, dual prices, levelized costs, scenario comparison, plots,
  maps and reports

## Documentation

- **First steps:**
  [Installation](https://energyrt.org/articles/install.html), [Get
  started](https://energyrt.org/articles/energyRt.html)
- **Cheat sheets:** [one or two pages per
  topic](https://energyrt.org/articles/cheatsheets.html), as web pages
  and PDF
- **TOPIA:** [the model](https://energyrt.org/articles/topia.html),
  [building it](https://energyrt.org/articles/topia-build.html),
  [running scenarios](https://energyrt.org/articles/topia-use.html)
- **Articles:** the pages linked under Features, and [Units, conversions
  and currencies](https://energyrt.org/articles/units.html)
- **Application:** [reneuro](https://github.com/optimal2050/reneuro/), a
  power system model of Europe and neighboring countries built with
  energyRt

## Status and citation

The package is in active development towards version 1.0; the [release
notes](https://energyrt.org/news/) list the changes. Questions and bug
reports go to the [issue
tracker](https://github.com/optimal2050/energyRt/issues). To cite
energyRt, see `citation("energyRt")`.
