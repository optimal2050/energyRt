# Articles

### All vignettes

- [Cheat sheet: At a
  glance](https://energyRt.org/articles/cheatsheet-at-a-glance.md):

  energyRt and the software around it: where data comes from, where the
  problem is solved, where results go, and how to install and check it

- [Cheat sheet: Model
  bricks](https://energyRt.org/articles/cheatsheet-bricks.md):

  Commodities, weather factors, processes, policies and containers –
  what each brick is, how its data are written, and how the commodity
  balance ties them together

- [Cheat sheet:
  Commodity](https://energyRt.org/articles/cheatsheet-commodity.md):

  What flows between the processes: a fuel, electricity, heat, land, an
  emission. Every commodity has **one balance** per region, year and
  timeslice

- [Cheat sheet: Custom
  constraints](https://energyRt.org/articles/cheatsheet-constraints.md):

  Linear rules across the model’s variables – caps, shares, targets –
  and extra costs in the objective

- [Cheat sheet:
  Diagnostics](https://energyRt.org/articles/cheatsheet-diagnostics.md):

  A check for each stage: declared model, interpolated scenario,
  infeasible solve, solved result

- [Cheat sheet:
  Equations](https://energyRt.org/articles/cheatsheet-equations.md):

  The rows of the LP: the objective, the core equations in full, and
  every equation of the model by the brick that generates it

- [Cheat sheet: Get
  started](https://energyRt.org/articles/cheatsheet-get-started.md):

  From a project folder to a solved model: regions and time, five
  bricks, one model, one solve – and the sheet to open next

- [Cheat sheet: Levelized
  cost](https://energyRt.org/articles/cheatsheet-levcost.md):

  The cost of a unit of output: before solving, from an object and the
  prices around it; after solving, from what the model built and ran

- [Cheat sheet:
  Parameters](https://energyRt.org/articles/cheatsheet-parameters.md):

  The solver’s input: every value parameter, the slot column it is read
  from, its default and dimensions – and how defaults, interpolation and
  derived values work

- [Cheat sheet: Project
  space](https://energyRt.org/articles/cheatsheet-projects.md):

  The project folder: where models, repositories, datasets, scenarios
  and reports are stored, and the functions that save, load, version,
  copy and share them

- [Cheat sheet:
  Reports](https://energyRt.org/articles/cheatsheet-reports.md):

  One call turns an object, a model, a solved scenario or a comparison
  into a document: HTML, PDF, Word or LaTeX

- [Cheat sheet:
  Results](https://energyRt.org/articles/cheatsheet-results.md):

  Reading a solved scenario: getData() and its filters, aggregation on
  the way out, mixes, variants and scenario comparison

- [Cheat sheet: Backends &
  solvers](https://energyRt.org/articles/cheatsheet-solvers.md):

  From a scenario to a solver and back: routes, solver_options presets,
  paths, run folders and logs

- [Cheat sheet: Spatial
  resolution](https://energyRt.org/articles/cheatsheet-space.md):

  Regions and their hierarchy (geoscale): where commodities balance,
  where processes sit, and how to coarsen or cut a model

- [Cheat sheet:
  Storage](https://energyRt.org/articles/cheatsheet-storage.md):

  **storage**: the energyRt class of processes that move a commodity
  between timeslices with a charger, a reservoir and a discharger, each
  with its own capacity and cost

- [Cheat sheet: Supply, demand, import &
  export](https://energyRt.org/articles/cheatsheet-supply-demand.md):

  The energyRt classes at the edges of the model: **supply** and
  **import** bring a commodity in, **demand** and **export** take it out

- [Cheat sheet:
  Technology](https://energyRt.org/articles/cheatsheet-technology.md):

  **technology**: the energyRt class of processes that convert input
  commodities into outputs, with their parameters, auxiliary flows,
  weather factors, and emissions from fuel combustion

- [Cheat sheet: Time
  resolution](https://energyRt.org/articles/cheatsheet-time.md):

  Calendars (time within a year), timeframes and samples, and the
  horizon of milestone years

- [Cheat sheet: TOPIA, the example
  model](https://energyRt.org/articles/cheatsheet-topia.md):

  A country of 12 provinces in 5 zones, shipped with the package: what
  is in it, and how to build, cut, solve and compare it

- [Cheat sheet:
  Trade](https://energyRt.org/articles/cheatsheet-trade.md):

  **trade**: the energyRt class of processes that move a commodity
  between regions along directed routes, with losses, one capacity for
  all routes, and costs paid at the ends

- [Cheat sheet:
  Variables](https://energyRt.org/articles/cheatsheet-variables.md):

  The solver’s unknowns: every model variable by what it belongs to,
  which are free, and how the costs add up to the objective

- [Cheat sheet: Vintages &
  clusters](https://energyRt.org/articles/cheatsheet-variants.md):

  One object, a family of processes: build years (vintages) and parallel
  grades (clusters)

- [Cheat sheet:
  Visualization](https://energyRt.org/articles/cheatsheet-visualization.md):

  Plots of solved scenarios, of the objects that go into a model, maps
  and heat maps: every one a ggplot to extend

- [Cheat sheet: Weather
  factors](https://energyRt.org/articles/cheatsheet-weather.md):

  Exogenous series by region, year and timeslice that scale what a
  process can do: capacity factors, inflows, resource availability

- [Cheat sheet: Workflow &
  scenarios](https://energyRt.org/articles/cheatsheet-workflow.md):

  From a model to compared scenarios: the stages, runs and scope
  variants, what changed between two models, and sequences of solves

- [Cheat sheets](https://energyRt.org/articles/cheatsheets.md):

- [Validating and debugging a
  model](https://energyRt.org/articles/debugging.md):

- [Get started with
  energyRt](https://energyRt.org/articles/energyRt.md):

- [Installation and Settings](https://energyRt.org/articles/install.md):

- [Model bricks: commodities, processes, and
  policies](https://energyRt.org/articles/model-bricks.md):

- [Scaling models and alternative solve
  strategies](https://energyRt.org/articles/model-size.md):

- [Results and reporting](https://energyRt.org/articles/reports.md):

- [Model dimensions: time and
  space](https://energyRt.org/articles/resolution.md):

- [Development Status and
  Roadmap](https://energyRt.org/articles/roadmap.md):

- [Models, scenarios, and
  projects](https://energyRt.org/articles/scenario-management.md):

- [Storage](https://energyRt.org/articles/storage.md):

- [TOPIA I: building the
  model](https://energyRt.org/articles/topia-build.md):

- [TOPIA II: running
  scenarios](https://energyRt.org/articles/topia-use.md):

- [TOPIA: An example model](https://energyRt.org/articles/topia.md):

- [Units, conversions, and
  currencies](https://energyRt.org/articles/units.md):

- [Vintages and clusters](https://energyRt.org/articles/variants.md):

- [Solving models](https://energyRt.org/articles/workflow.md):
