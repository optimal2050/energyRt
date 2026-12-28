# Cheat sheets

One or two A4 pages per topic, built from the package itself: each sheet
is a web page and a PDF.

## First steps

[![At a glance, first
page](../cheatsheets/thumb/at-a-glance.webp)](https://energyRt.org/articles/cheatsheet-at-a-glance.md)[At
a glance](https://energyRt.org/articles/cheatsheet-at-a-glance.md)

energyRt and the software around it: where data comes from, where the
problem is solved, where results go, and how to install and check it

[PDF](https://energyRt.org/cheatsheets/energyRt-cheatsheet-at-a-glance.pdf)

[![Get started, first
page](../cheatsheets/thumb/get-started.webp)](https://energyRt.org/articles/cheatsheet-get-started.md)[Get
started](https://energyRt.org/articles/cheatsheet-get-started.md)

From a project folder to a solved model: regions and time, five bricks,
one model, one solve -- and the sheet to open next

[PDF](https://energyRt.org/cheatsheets/energyRt-cheatsheet-get-started.pdf)

[![TOPIA, the example model, first
page](../cheatsheets/thumb/topia.webp)](https://energyRt.org/articles/cheatsheet-topia.md)[TOPIA,
the example model](https://energyRt.org/articles/cheatsheet-topia.md)

A country of 12 provinces in 5 zones, shipped with the package: what is
in it, and how to build, cut, solve and compare it

[PDF](https://energyRt.org/cheatsheets/energyRt-cheatsheet-topia.pdf)

## Building blocks

[![Model bricks, first
page](../cheatsheets/thumb/bricks.webp)](https://energyRt.org/articles/cheatsheet-bricks.md)[Model
bricks](https://energyRt.org/articles/cheatsheet-bricks.md)

Commodities, weather factors, processes, policies and containers -- what
each brick is, how its data are written, and how the commodity balance
ties them together

[PDF](https://energyRt.org/cheatsheets/energyRt-cheatsheet-bricks.pdf)

[![Commodity, first
page](../cheatsheets/thumb/commodity.webp)](https://energyRt.org/articles/cheatsheet-commodity.md)[Commodity](https://energyRt.org/articles/cheatsheet-commodity.md)

What flows between the processes: a fuel, electricity, heat, land, an
emission. Every commodity has **one balance** per region, year and
timeslice

[PDF](https://energyRt.org/cheatsheets/energyRt-cheatsheet-commodity.pdf)

[![Supply, demand, import & export, first
page](../cheatsheets/thumb/supply-demand.webp)](https://energyRt.org/articles/cheatsheet-supply-demand.md)[Supply,
demand, import &
export](https://energyRt.org/articles/cheatsheet-supply-demand.md)

The energyRt classes at the edges of the model: **supply** and
**import** bring a commodity in, **demand** and **export** take it out

[PDF](https://energyRt.org/cheatsheets/energyRt-cheatsheet-supply-demand.pdf)

[![Technology, first
page](../cheatsheets/thumb/technology.webp)](https://energyRt.org/articles/cheatsheet-technology.md)[Technology](https://energyRt.org/articles/cheatsheet-technology.md)

**technology**: the energyRt class of processes that convert input
commodities into outputs, with their parameters, auxiliary flows,
weather factors, and emissions from fuel combustion

[PDF](https://energyRt.org/cheatsheets/energyRt-cheatsheet-technology.pdf)

[![Storage, first
page](../cheatsheets/thumb/storage.webp)](https://energyRt.org/articles/cheatsheet-storage.md)[Storage](https://energyRt.org/articles/cheatsheet-storage.md)

**storage**: the energyRt class of processes that move a commodity
between timeslices with a charger, a reservoir and a discharger, each
with its own capacity and cost

[PDF](https://energyRt.org/cheatsheets/energyRt-cheatsheet-storage.pdf)

[![Trade, first
page](../cheatsheets/thumb/trade.webp)](https://energyRt.org/articles/cheatsheet-trade.md)[Trade](https://energyRt.org/articles/cheatsheet-trade.md)

**trade**: the energyRt class of processes that move a commodity between
regions along directed routes, with losses, one capacity for all routes,
and costs paid at the ends

[PDF](https://energyRt.org/cheatsheets/energyRt-cheatsheet-trade.pdf)

[![Weather factors, first
page](../cheatsheets/thumb/weather.webp)](https://energyRt.org/articles/cheatsheet-weather.md)[Weather
factors](https://energyRt.org/articles/cheatsheet-weather.md)

Exogenous series by region, year and timeslice that scale what a process
can do: capacity factors, inflows, resource availability

[PDF](https://energyRt.org/cheatsheets/energyRt-cheatsheet-weather.pdf)

[![Vintages & clusters, first
page](../cheatsheets/thumb/variants.webp)](https://energyRt.org/articles/cheatsheet-variants.md)[Vintages
& clusters](https://energyRt.org/articles/cheatsheet-variants.md)

One object, a family of processes: build years (vintages) and parallel
grades (clusters)

[PDF](https://energyRt.org/cheatsheets/energyRt-cheatsheet-variants.pdf)

[![Custom constraints, first
page](../cheatsheets/thumb/constraints.webp)](https://energyRt.org/articles/cheatsheet-constraints.md)[Custom
constraints](https://energyRt.org/articles/cheatsheet-constraints.md)

Linear rules across the model's variables -- caps, shares, targets --
and extra costs in the objective

[PDF](https://energyRt.org/cheatsheets/energyRt-cheatsheet-constraints.pdf)

## Model structure

[![Time resolution, first
page](../cheatsheets/thumb/time.webp)](https://energyRt.org/articles/cheatsheet-time.md)[Time
resolution](https://energyRt.org/articles/cheatsheet-time.md)

Calendars (time within a year), timeframes and samples, and the horizon
of milestone years

[PDF](https://energyRt.org/cheatsheets/energyRt-cheatsheet-time.pdf)

[![Spatial resolution, first
page](../cheatsheets/thumb/space.webp)](https://energyRt.org/articles/cheatsheet-space.md)[Spatial
resolution](https://energyRt.org/articles/cheatsheet-space.md)

Regions and their hierarchy (geoscale): where commodities balance, where
processes sit, and how to coarsen or cut a model

[PDF](https://energyRt.org/cheatsheets/energyRt-cheatsheet-space.pdf)

[![Project space, first
page](../cheatsheets/thumb/projects.webp)](https://energyRt.org/articles/cheatsheet-projects.md)[Project
space](https://energyRt.org/articles/cheatsheet-projects.md)

The project folder: where models, repositories, datasets, scenarios and
reports are stored, and the functions that save, load, version, copy and
share them

[PDF](https://energyRt.org/cheatsheets/energyRt-cheatsheet-projects.pdf)

## Solving

[![Backends & solvers, first
page](../cheatsheets/thumb/solvers.webp)](https://energyRt.org/articles/cheatsheet-solvers.md)[Backends
& solvers](https://energyRt.org/articles/cheatsheet-solvers.md)

From a scenario to a solver and back: routes, `solver_options` presets,
paths, run folders and logs

[PDF](https://energyRt.org/cheatsheets/energyRt-cheatsheet-solvers.pdf)

[![Workflow & scenarios, first
page](../cheatsheets/thumb/workflow.webp)](https://energyRt.org/articles/cheatsheet-workflow.md)[Workflow
& scenarios](https://energyRt.org/articles/cheatsheet-workflow.md)

From a model to compared scenarios: the stages, runs and scope variants,
what changed between two models, and sequences of solves

[PDF](https://energyRt.org/cheatsheets/energyRt-cheatsheet-workflow.pdf)

[![Diagnostics, first
page](../cheatsheets/thumb/diagnostics.webp)](https://energyRt.org/articles/cheatsheet-diagnostics.md)[Diagnostics](https://energyRt.org/articles/cheatsheet-diagnostics.md)

A check for each stage: declared model, interpolated scenario,
infeasible solve, solved result

[PDF](https://energyRt.org/cheatsheets/energyRt-cheatsheet-diagnostics.pdf)

## Analysis

[![Results, first
page](../cheatsheets/thumb/results.webp)](https://energyRt.org/articles/cheatsheet-results.md)[Results](https://energyRt.org/articles/cheatsheet-results.md)

Reading a solved scenario:
[`getData()`](https://energyRt.org/reference/getData.html) and its
filters, aggregation on the way out, mixes, variants and scenario
comparison

[PDF](https://energyRt.org/cheatsheets/energyRt-cheatsheet-results.pdf)

[![Visualization, first
page](../cheatsheets/thumb/visualization.webp)](https://energyRt.org/articles/cheatsheet-visualization.md)[Visualization](https://energyRt.org/articles/cheatsheet-visualization.md)

Plots of solved scenarios, of the objects that go into a model, maps and
heat maps: every one a ggplot to extend

[PDF](https://energyRt.org/cheatsheets/energyRt-cheatsheet-visualization.pdf)

[![Reports, first
page](../cheatsheets/thumb/reports.webp)](https://energyRt.org/articles/cheatsheet-reports.md)[Reports](https://energyRt.org/articles/cheatsheet-reports.md)

One call turns an object, a model, a solved scenario or a comparison
into a document: HTML, PDF, Word or LaTeX

[PDF](https://energyRt.org/cheatsheets/energyRt-cheatsheet-reports.pdf)

[![Levelized cost, first
page](../cheatsheets/thumb/levcost.webp)](https://energyRt.org/articles/cheatsheet-levcost.md)[Levelized
cost](https://energyRt.org/articles/cheatsheet-levcost.md)

The cost of a unit of output: before solving, from an object and the
prices around it; after solving, from what the model built and ran

[PDF](https://energyRt.org/cheatsheets/energyRt-cheatsheet-levcost.pdf)

## Reference

[![Variables, first
page](../cheatsheets/thumb/variables.webp)](https://energyRt.org/articles/cheatsheet-variables.md)[Variables](https://energyRt.org/articles/cheatsheet-variables.md)

The solver's unknowns: every model variable by what it belongs to, which
are free, and how the costs add up to the objective

[PDF](https://energyRt.org/cheatsheets/energyRt-cheatsheet-variables.pdf)

[![Parameters, first
page](../cheatsheets/thumb/parameters.webp)](https://energyRt.org/articles/cheatsheet-parameters.md)[Parameters](https://energyRt.org/articles/cheatsheet-parameters.md)

The solver's input: every value parameter, the slot column it is read
from, its default and dimensions -- and how defaults, interpolation and
derived values work

[PDF](https://energyRt.org/cheatsheets/energyRt-cheatsheet-parameters.pdf)

[![Equations, first
page](../cheatsheets/thumb/equations.webp)](https://energyRt.org/articles/cheatsheet-equations.md)[Equations](https://energyRt.org/articles/cheatsheet-equations.md)

The rows of the LP: the objective, the core equations in full, and every
equation of the model by the brick that generates it

[PDF](https://energyRt.org/cheatsheets/energyRt-cheatsheet-equations.pdf)

## The stack

[nestedscales](https://optimal2050.github.io/nestedscales/r/articles/cheatsheet-nestedscales.html)

Cheat sheet of the nestedscales package

[timescales](https://optimal2050.github.io/timescales/r/articles/cheatsheet-timescales.html)

Cheat sheet of the timescales package

[geoscales](https://optimal2050.github.io/geoscales/r/articles/cheatsheet-geoscales.html)

Cheat sheet of the geoscales package

[multimod](https://optimal2050.github.io/multimod/r/articles/cheatsheet-multimod.html)

Cheat sheet of the multimod package
