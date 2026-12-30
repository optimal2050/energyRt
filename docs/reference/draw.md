# Draw a schematic representation of a process, a commodity or a weather

A generic method for drawing a schematic representation of
processes-type classes, commodities and weather factors.

## Usage

``` r
draw(object, ...)

draw.technology(
  object,
  ...,
  vintage = NULL,
  cluster = NULL,
  ghost = ghost_options(),
  cluster_style = c("rail", "deck", "none"),
  brackets = "auto",
  bracket_style = c("rounded", "bars", "flow"),
  headers = "auto",
  box_width = 0.46,
  box_height = box_width * .draw_ratio,
  max_facets = 24L
)

# S4 method for class 'technology'
draw(object, ...)

# S4 method for class 'storage'
draw(
  object,
  ...,
  vintage = NULL,
  cluster = NULL,
  ghost = ghost_options(),
  cluster_style = c("rail", "deck", "none"),
  max_facets = 24L,
  box_width = .draw_geom$storage[["w"]],
  box_height = .draw_geom$storage[["h"]]
)

# S4 method for class 'supply'
draw(
  object,
  ...,
  cluster = NULL,
  cluster_style = c("rail", "deck", "none"),
  max_facets = 24L,
  box_width = .draw_width(object),
  box_height = .draw_geom$supply[["h"]]
)

# S4 method for class 'demand'
draw(object, ...)

# S4 method for class 'export'
draw(
  object,
  ...,
  cluster = NULL,
  cluster_style = c("rail", "deck", "none"),
  max_facets = 24L,
  box_width = .draw_geom$export[["w"]],
  box_height = .draw_geom$export[["h"]]
)

# S4 method for class 'import'
draw(
  object,
  ...,
  cluster = NULL,
  cluster_style = c("rail", "deck", "none"),
  max_facets = 24L,
  box_width = .draw_width(object),
  box_height = .draw_geom$import[["h"]]
)

# S4 method for class 'trade'
draw(
  object,
  ...,
  vintage = NULL,
  cluster = NULL,
  ghost = ghost_options(),
  cluster_style = c("rail", "deck", "none"),
  max_facets = 24L,
  box_width = .draw_geom$trade[["w"]],
  box_height = .draw_geom$trade[["h"]]
)

# S4 method for class 'commodity'
draw(
  object,
  ...,
  cluster = NULL,
  cluster_style = c("rail", "none"),
  max_facets = 24L,
  box_width = .draw_geom$commodity[["w"]],
  box_height = .draw_geom$commodity[["h"]]
)

# S4 method for class 'weather'
draw(
  object,
  ...,
  cluster = NULL,
  cluster_style = c("rail", "none"),
  max_facets = 24L,
  box_width = .draw_geom$weather[["w"]],
  box_height = .draw_geom$weather[["h"]]
)
```

## Arguments

- object:

  The object to draw: `technology`, `storage`, `trade`, `demand`,
  `supply`, `export`, `import`, `commodity`, or `weather`.

- ...:

  Additional arguments passed to the specific method. The `trade` method
  takes `region` (alias `node`), the node to draw the trade process for,
  defaulting to the first node in the trade object.

- vintage:

  which vintage to draw in full for a vintaged technology, storage or
  trade: a level name, an index, `NULL` (the default, the newest one),
  or `"all"` to lay every vintage out side by side at full detail. Other
  vintages are drawn as faded ghosts behind the selected one – earlier
  to the left, later to the right.

- cluster:

  which cluster to draw, in the same forms as `vintage`, for a clustered
  technology, storage, trade, supply, demand, import, export, commodity
  or weather. The default `NULL` takes the FIRST declared cluster,
  declarations ranking clusters best-resource-first. Clusters are not
  fanned out like vintages: they coexist rather than succeed one
  another, and a process can carry dozens, so the axis is drawn as an
  index (see `cluster_style`). Each member is drawn with its own values;
  the family is never merged into one label.

- ghost:

  geometry of the ghost stack: a
  [`ghost_options()`](https://energyRt.org/reference/ghost_options.md)
  object, or a named list of overrides.

- cluster_style:

  how to show the cluster axis: `"rail"` (the default) a row of joined
  ticks in the colour of the border, the selection the darkest (of more
  than ten clusters, the ends and those around the selection, with dots
  for the rest), `"deck"` slivers at the box edge suggesting a stack of
  cards (not for a commodity or a weather), or `"none"`.

- brackets:

  for a technology: when to draw the marks tying the flows inside the
  box, around the grouped inputs, all inputs (`use`), all outputs
  (`act`) and the grouped outputs. `"auto"` (the default) marks a side
  with more than one commodity in `@input` or `@output`, `"all"` (or
  `TRUE`) one commodity too, `"none"` (or `FALSE`) nothing.

- bracket_style:

  for a technology: `"rounded"` (the default) draws brackets, `"bars"`
  translucent bars, `"flow"` lines from each input through its group to
  `use`, on to `act` and out to each output.

- headers:

  for a technology: the names of the columns inside the box. `"auto"`
  (the default) writes `inp` and `use` when the technology has an
  `@input`, `act` and `out` when it has an `@output`; `"all"` (or
  `TRUE`) writes the four of them, `"none"` (or `FALSE`) nothing.

- box_width, box_height:

  the largest width and height of the process box, as shares of the
  width and the height of the figure. The defaults depend on the class.
  The shape of the box is set by `ratio`.

- max_facets:

  refuse to lay out more than this many panels for `vintage = "all"` /
  `cluster = "all"`. A full 11 x 4 grid is unreadable, and silently
  drawing it is worse than saying so.

- variant_name:

  whether the title carries the vintage and the cluster drawn, the name
  the solver uses (`EGAS_VIN2035`). `FALSE` (the default) writes the
  name of the object; the vintage and the cluster are marked under the
  box.

- route, node:

  for a trade, the view to draw (passed in `...`). The default is one
  route, with both of its ends: `route` is an index into `@routes` (the
  first one when not given) or `c(src, dst)`. `node` (alias `region`)
  draws the view from one region instead: every route arriving at it and
  leaving it.

- icons:

  for a technology (passed in `...`): how an input that is burnt
  (`combustion` in `@input`) is marked where its arrow meets the box.
  `TRUE` (the default) draws a flame in a circle, `FALSE` a circle whose
  fill tells the factor: white to red over (0, 1\], brown-red above 1,
  purple below 0. A factor other than 1 is printed under the arrow; a
  factor of 0 is not marked. A commodity given after the technology,
  `draw(tech, COA)`, marks its input when it carries emission factors
  and unmarks it when it has none. For a commodity: the same mark where
  its emissions (`@emis`) leave, which arise when it is burnt.

- ratio:

  width of the box over its height. By default the box of a technology,
  storage, trade or weather is 0.8, or 1.5 in a figure more than 1.25
  times as wide as high. A supply, demand, import and export have the
  same height and about half the width, or three quarters of it when a
  weather factor enters a supply or import. A number sets the ratio in
  any figure. A commodity is always a circle.

- area:

  `"auto"` (the default) draws the box in its `ratio`, as large as the
  figure allows; `"fill"` takes the whole figure, and the box the shape
  that `box_width` and `box_height` give it.

- label_size:

  size of the labels inside the box, in points, 6 by default (8 for a
  commodity and a weather). A larger one suits a figure printed small;
  the box may need a larger `box_width` to hold them.

## Value

displays a schematic representation of the object, returns `NULL`.

A figure with a schematic representation of the export process.

A figure with a schematic representation of the import process.

For a commodity, a circle with its unit, `timeframe`, `geoframe` and
`limtype`, in another color for an aggregate. The commodities it adds up
(`@agg`) are small circles on the left with their weights: no arrow, as
nothing is taken from them. Its emissions (`@emis`) leave on the right
with the combustion mark, as they arise when it is burnt. The factor is
under each arrow.

For a weather, a rectangle pointed on the right with its unit,
`timeframe`, `geoframe`, the range of `wval`, and the regions, weather
years (`wyear`) and model years (`year`) of its rows.
[`autoplot()`](https://ggplot2.tidyverse.org/reference/autoplot.html)
shows the series.

## See also

Other draw:
[`ghost_options()`](https://energyRt.org/reference/ghost_options.md),
[`theme_energyRt()`](https://energyRt.org/reference/theme_energyRt.md)

## Examples

``` r
TECH01 <- newTechnology(
  "TECH01",
  desc = "Technology Description",
  input = data.frame(
    comm = c("COM1", "COM2", "COM5", "COM7", "COM8", "COM9"),
    group = c("1", "1", NA, "2", "2", "2"),
    unit = c("unit1", "unit2", "unit5", "unit7", "unit8", "unit9")
  ),
  output = data.frame(
    comm = c("COM3", "COM4", "COM6"),
    group = c("3", NA, "3"),
    unit = c("unit3", "unit4", "unit6")
  ),
  units = data.frame(capacity = "GW", activity = "GWh", currency = "MUSD"),
  group = data.frame(
    group = c("1", "2", "3"),
    desc = c("Group1", "Group2", "Group3"),
    unit = "unit"
  ),
  aux = data.frame(
    acomm = c("AUX1", "AUX2", "AUX3", "AUX4"),
    unit = c("unit1", "unit2", "unit3", "unit4")
  ),
  region = c("R1", "R2", "R3"),
  geff = data.frame(
    group = c("1", "2"),
    ginp2use = c(0.12, 0.789)
  ),
  ceff = data.frame(
    comm = c("COM1", "COM2", "COM5", "COM7", "COM8", "COM9", "COM3", "COM4", "COM6"),
    cinp2ginp = c(.1, .2, NA, .7, .8, .9, rep(NA, 3)),
    cinp2use = c(NA, NA, .5, NA, NA, NA, rep(NA, 3)),
    use2cact = c(rep(NA, 6), .36, .4, .36),
    cact2cout = c(rep(NA, 6), .3, NA, .6),
    grp.share.lo = c(.01, .02, NA, .07, .08, .0, .03, NA, .06),
    grp.share.up = c(.91, .92, NA, .97, .98, 1, .83, NA, .96)
  ),
  aeff = data.frame(
    acomm = c("AUX1", "AUX2", "AUX3", "AUX4"),
    comm = c(NA, "COM1", NA, "COM3"),
    act2ainp = c(1, NA, NA, NA),
    cinp2aout = c(NA, 2, NA, NA),
    cap2aout = c(NA, NA, 3, NA),
    cout2aout = c(NA, NA, NA, 4)
  ),
  af = data.frame(af.up = 1),
  weather = data.frame(
    weather = "WEATHER_CF1",
    waf.up = .99
  )
)
draw(TECH01)

STG_ELC <- newStorage(
  name = "STG_ELC", # used in sets
  desc = "Electricity storage (battery)", # for own reference
  commodity = "ELECTRICITY", # must match the commodity name in the model
  units = list(capacity = "GW", activity = "GWh", currency = "MUSD"),
  aux = data.frame(
    acomm = "LITHIUM", # auxiliary commodity for battery production
    unit = "ton" # unit of the auxiliary commodity
  ),
  start = data.frame(
    start = 2020 # the first year of the process is available for installation
  ),
  end = data.frame(
    end = 2030 # last year of the process is available for installation
  ),
  olife = data.frame(
    olife = 20 # operational life of the storage in years
  ),
  seff = data.frame(
    stg.eff = 0.999, # storage efficiency
    inp.eff = 0.9, # charging efficiency
    out.eff = 0.9 # discharging efficiency
  ),
  aeff = data.frame(
    acomm = "LITHIUM", # track lithium use for battery production
    # lithium per unit of NEW energy (reservoir) capacity -- `stg.` couples
    # the storing part; the bare `ncap2ainp` coupled only the discharger
    stg.ncap2ainp = convert(4 * 250, "Wh/kg", "GWh/kt")
  ),
  af = data.frame(
    # stg.af.lo = 0., # minimum state of charge
    stg.af.up = 1. # maximum state of charge
  ),
  fixom = data.frame(
    # region = "R1",
    # year = 2020,
    out.fixom = 0.9 # fixed operation and maintenance cost
  ),
  duration = 4, # four-hours of storage
  invcost = data.frame(
    region = c("R1", NA), # region R1 and all other regions
    out.invcost = c(1e3, 1.1e3), # discharger cost, MUSD/GW
    stg.invcost = c(120, 130) # reservoir cost, MUSD/GWh (materialises stg)
  ),
  cycle = "ANNUAL", # one storage cycle over the year
  weather = data.frame(
    weather = "AMBIENT_TEMP", # weather factor for capacity factor
    stg.waf.up = 1 # affects upper boundary of capacity factor
    # stg.waf.lo = 0.9 # affects lower boundary of capacity factor
  )
  # region = c("R1", "R2", "R3"),
)
draw(STG_ELC)


SUP_COA <- newSupply(
  name = "SUP_COA",
  desc = "Coal supply",
  commodity = "COA",
  unit = "PJ",
  reserve = data.frame(
    region = c("R1", "R2", "R3"),
    res.up = c(2e5, 1e4, 3e6) # total reserves/deposits
  ),
  supply = data.frame(
    region = c("R1", "R2", "R3"),
    year = NA_integer_,
    timeslice = "ANNUAL",
    ava.up = c(1e3, 1e2, 2e2), # annual availability
    cost = c(10, 20, 30) # cost of the resource (currency per unit)
  ),
  region = c("R1", "R2", "R3")
)
draw(SUP_COA)

DSTEEL <- newDemand(
  name = "DSTEEL",
  desc = "Steel demand",
  commodity = "STEEL",
  unit = "Mt",
  demand = data.frame(
    region = "TOPIA", # NA for every region
    year = c(2020, 2030, 2050),
    timeslice = "ANNUAL",
    demand = c(100, 200, 300)
  ),
  region = "TOPIA", # optional, to narrow the specification of the demand
)
draw(DSTEEL)

EXPOIL <- newExport(
  name = "EXPOIL", # used in sets
  desc = "Oil export from the model to RoW", # for own reference
  commodity = "OIL", # must match the commodity name in the model
  unit = "Mtoe", # for own reference
  exp = data.frame(
    region = rep(c("R1", "R2"), each = 2), # export region(s)
    year = rep(c(2020, 2050)), # export years
    price = 500, # export price in MUSD/Mtoe (USD/t),
    exp.up = rep(c(1e3, 1e4), each = 2), # upper bound for export in each year
    exp.lo = rep(c(5e2, 0), each = 2) # lower bound for export in each year
  )
)
draw(EXPOIL)

IMPOIL <- newImport(
  name = "IMPOIL", # used in sets
  desc = "Oil import to the model to RoW", # for own reference
  commodity = "OIL", # must match the commodity name in the model
  unit = "Mtoe", # for own reference
  imp = data.frame(
    region = rep(c("R1", "R2"), each = 2), # import region(s)
    year = rep(c(2020, 2050)), # import years
    price = 600, # import price in MUSD/Mtoe (USD/t),
    imp.up = rep(c(1e4, 1e6), each = 2), # upper bound for import in each year
    imp.lo = rep(c(1e4, 1e5), each = 2) # lower bound for import in each year
  )
)
draw(IMPOIL)

PIPELINE2 <- newTrade(
  name = "PIPELINE2",
  desc = "Some transport pipeline",
  commodity = "OIL",
  units = list(capacity = "Mt/year", activity = "Mt", currency = "MUSD"),
  routes = data.frame(
    src = c("R1", "R1", "R2", "R3"),
    dst = c("R2", "R3", "R3", "R2")
  ),
  trade = data.frame(
    src = c("R1", "R1", "R2", "R3"),
    dst = c("R2", "R3", "R3", "R2"),
    teff = c(0.912, 0.913, 0.923, 0.932)
  ),
  aux = data.frame(
    acomm = c("ELC", "CH4"),
    unit = c("MWh", "kt")
  ),
  aeff = data.frame(
    acomm = c("ELC", "CH4", "ELC", "CH4"),
    src = c("R1", "R1", "R2", "R3"),
    dst = c("R2", "R2", "R3", "R2"),
    csrc2ainp = c(.5, NA, .3, NA),
    cdst2ainp = c(.4, NA, .6, NA),
    csrc2aout = c(NA, .1, NA, .2)
  ),
  olife = list(olife = 60)
)
draw(PIPELINE2) # the first route

draw(PIPELINE2, route = c("R3", "R2"))

draw(PIPELINE2, node = "R2") # every route arriving at and leaving R2

COA <- newCommodity("COA",
  desc = "Steam coal", unit = "PJ", timeframe = "ANNUAL",
  emis = data.frame(comm = "CO2", unit = "kt/PJ", emis = 94.6)
)
draw(COA)

WSOL <- newWeather("WSOL",
  desc = "Solar capacity factor", timeframe = "HOUR",
  weather = data.frame(
    region = "R1",
    timeslice = sprintf("h%02d", 0:23),
    wval = round(pmax(0, sin((0:23 - 6) / 12 * pi)), 2)
  )
)
draw(WSOL)
```
