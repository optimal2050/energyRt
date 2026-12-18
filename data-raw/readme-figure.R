# Builds man/figures/readme-model.png: the README's central argument as a
# three-stage figure - declare reusable bricks, choose the model's time and
# space axes, then solve and analyze. TOPIA supplies a real multi-region model
# for every panel. Run from the package root; the solve is written to a scratch
# project so nothing lands in the repository.
suppressMessages({
  # load_all(), not library(): `data(package = "energyRt")` reads the INSTALLED
  # copy, so after a `data/topia.rda` rebuild this driver silently drew the
  # previous dataset -- it rendered the uncapped hydrogen chain for several
  # rounds after the cap had been changed. A data-raw driver has to see the
  # source tree it is run from.
  pkgload::load_all(".", quiet = TRUE)
  library(ggplot2)
  library(patchwork)
})
options(warn = 1)
# Every colour resolved through energypal has its chroma scaled by 1.25, at
# the same hue and lightness.
options(energypal.adjust = list(chroma = 1.25))

# The solve is kept in the package's own project store (gitignored), not in
# tempdir(): iterating on the figure should not cost another eight-minute
# solve. It is reused only when it came from the same model -- reusing a solve
# that no longer matches is the same class of error as reading a stale
# dataset, which this driver has already made once.
open_project(path = ".")
readme_scenario <- "README_FIGURE"
# PDLP in its Stable3 mode on the cloud service. Without an account,
# `solver_options$mm_highs_barrier` solves this model locally in about a
# minute.
readme_solver <- solver_options$mmcloud_stable3

# The whole shipped model, all eleven regions, at hourly resolution: a summer
# day's dispatch and the battery's cycle are two of the three result panels,
# so the time axis cannot be coarsened, and the map panel draws the full
# island. The calendar is the shipped sample of the hourly year, one day per
# season. The solve takes a few minutes; this driver is run by hand.
topia_electricity <- topia$modules$electricity
topia_calendar <- topia$modules$calendars$d365_h24_1dps
# The model's own horizon: the base year, the two years after it, then a
# milestone every five years to 2050.
topia_horizon <- topia$modules$horizons$BY2025_2050_by5

# Keep storage visible in this compact demonstration. A 1 GW existing battery
# in each region is a sunk asset, so the dispatch exposes charging and
# discharging even when TOPIA would not choose to invest in a new battery at
# the reference costs.
readme_repository <- topia_electricity$repo
readme_storage <- readme_repository@data$STG_ELC
readme_storage_capacity <- data.frame(
  out.stock = 1
)
readme_storage <- update(
  object = readme_storage,
  desc = "Lithium-ion battery, four-hour reservoir",
  capacity = readme_storage_capacity
)
readme_repository@data$STG_ELC <- readme_storage

TOPIA <- newModel(
  name = "TOPIA",
  data = readme_repository,
  calendar = topia_calendar,
  region = topia_electricity$regions,
  horizon = topia_horizon,
  discount = 0.05
)
# The model needs its geoscale: COA and GAS are balanced per zone, so their
# supply, imports and fuel trades are declared on zone codes.
TOPIA <- setGeoscale(
  obj = TOPIA,
  geoscale = topia_electricity$geoscale
)

stored_runs <- tryCatch(
  load_scenarios(names = readme_scenario, verbose = FALSE),
  error = function(e) list()
)
TOPIA_README <- NULL
if (length(stored_runs) >= 1L && methods::is(stored_runs[[1]], "scenario")) {
  stored_scenario <- stored_runs[[1]]
  stored_matches <- isTRUE(stored_scenario@status$solved) &&
    identical(model_hash(stored_scenario@model), model_hash(TOPIA))
  if (stored_matches) {
    message("reusing the stored solve '", readme_scenario, "'")
    TOPIA_README <- stored_scenario
  } else {
    message("the stored solve is from another model; solving again")
  }
}
if (is.null(TOPIA_README)) {
  TOPIA_README <- solve_model(
    object = TOPIA,
    name = readme_scenario,
    solver = readme_solver
  )
  TOPIA_README <- save_scenario(TOPIA_README)
}

# Space axis: one map plane per geoframe, nation on top, every unit named.
map_geoframes <- geoscales::geoscale_geoframes(topia$geoscales$island)
p_map <- autoplot(
  object = topia$geoscales$island,
  type = "stack",
  view = "oblique",
  depth = 1,
  labels = map_geoframes,
  frame = TRUE
) +
  labs(title = "2a  Space: nested geographies") +
  theme(legend.position = "none")
map_label_layer <- 7L
map_label_data <- p_map$layers[[map_label_layer]]$data
map_label_data$gf[map_label_data$gf == "nation"] <- "island"
p_map$layers[[map_label_layer]]$data <- map_label_data

# Time axis: the model's nested calendar, with the planning horizon below it.
# The calendar is the timescales catalog entry `d365_h24` sampled to one day
# per season; neither the hierarchy nor the number of slices is fixed here.
timescales_calendar <- timescales::calendar(name = "d365_h24")
# The sampled days by season, from the months the calendar gives them.
sampled_day <- unique(data.frame(
  day = as.character(topia_calendar@timetable$YDAY),
  month = timescales::tsl2month(
    tsl = as.character(topia_calendar@timetable$HOUR),
    calendar = timescales_calendar
  )
))
season_names <- c("winter", "spring", "summer", "autumn")
sampled_day$season <- season_names[(sampled_day$month %% 12) %/% 3 + 1]
# The panels of an average day take a plain mean over the sampled days, which
# is the year's mean only while the days weigh the same.
sampled_day_weight <- tapply(
  X = topia_calendar@timetable$weight,
  INDEX = as.character(topia_calendar@timetable$YDAY),
  FUN = sum
)
if (length(unique(round(sampled_day_weight, 6))) != 1L) {
  stop("the sampled days differ in weight: an average day needs their weights")
}
sampled_days <- nrow(sampled_day)
calendar_breaks <- seq(
  from = 0,
  to = 1,
  by = 0.25
)
calendar_x_expansion <- expansion(mult = c(0, 0.06))
p_cal <- autoplot(object = topia_calendar) +
  labs(
    title = "2b  Time: nested calendar and horizon",
    subtitle = NULL,
    x = NULL
  ) +
  theme(legend.position = "none")
calendar_x_scale <- p_cal$scales$get_scales("x")
calendar_x_scale$breaks <- calendar_breaks
calendar_x_scale$expand <- calendar_x_expansion
horizontal_year_text <- element_text(
  angle = 0,
  hjust = 0.5,
  vjust = 0.5
)
horizon_breaks <- seq(
  from = 2025,
  to = 2050,
  by = 5
)
horizon_x_expansion <- expansion(mult = c(0.03, 0.07))
p_hor <- autoplot(object = topia_horizon) +
  labs(
    title = NULL,
    subtitle = NULL
  ) +
  theme(
    axis.text.x = horizontal_year_text,
    legend.position = "none"
  )
horizon_x_scale <- p_hor$scales$get_scales("x")
horizon_x_scale$breaks <- horizon_breaks
# the horizon plot labels its own ticks; the decade ticks carry their years
horizon_x_scale$labels <- as.character(horizon_breaks)
horizon_x_scale$expand <- horizon_x_expansion
time_heights <- c(0.72, 0.18)
p_time <- p_cal / p_hor
p_time <- p_time + plot_layout(heights = time_heights)

# Bricks: draw() lays out each process on a device; rendered separately and
# placed as rasters so labels keep their size in the left stage of the figure.
brick <- function(object) {
  image_file <- tempfile(fileext = ".png")
  ragg::agg_png(
    filename = image_file,
    width = 1200,
    height = 800,
    res = 300,
    background = "white"
  )
  draw(object = object)
  closed_device <- dev.off()

  image <- png::readPNG(source = image_file)
  image_grob <- grid::rasterGrob(
    image = image,
    interpolate = TRUE
  )
  unlink(x = image_file)
  wrap_elements(full = image_grob)
}

brick_solar <- brick(object = topia_electricity$repo@data$ESOL)
brick_gas <- brick(object = topia_electricity$repo@data$EGAS)
brick_storage <- brick(object = topia_electricity$repo@data$STG_ELC)
# the first electricity link of the model stands for the trade brick
electricity_links <- grep("^TBD_ELC_", names(topia_electricity$repo@data),
                          value = TRUE)
brick_trade <- brick(
  object = topia_electricity$repo@data[[electricity_links[1]]]
)

p_bricks <- brick_solar / brick_gas / brick_storage / brick_trade
p_bricks <- wrap_elements(p_bricks) +
  ggtitle("1  Declare reusable bricks")

# Results. Processes are relabelled with keys that energypal's `processes`
# palette resolves, baseload first; the display names go on the legend.
carrier <- c(
  ENUC = "nuclear",
  ECOA = "coal",
  EHYD = "hydro",
  EGAS = "gas",
  EBIO = "biomass",
  EGEO = "geothermal",
  EWIN = "onwind",
  ESOL = "solar",
  STG_ELC = "battery",
  # the hydrogen store shares the battery's key: one Storage entry on the legend
  STG_H2 = "battery",
  H2PEM = "electrolysis",
  export = "electricity trade"
)
# Every electricity route is one legend key, however many the model carries:
# naming them one by one left the other nine unmapped and their rows NA.
trade_processes <- grep("^TBD_ELC_", names(topia_electricity$repo),
                        value = TRUE)
carrier[trade_processes] <- "electricity trade"
carrier_label <- c(
  nuclear = "Nuclear",
  coal = "Coal",
  hydro = "Hydro",
  gas = "Gas",
  biomass = "Bioenergy",
  geothermal = "Geothermal",
  onwind = "Wind",
  solar = "Solar",
  battery = "Storage",
  electrolysis = "Electrolysis",
  "electricity trade" = "Trade"
)

# A barrier solution leaves numerical zeros on processes that do not run
# (unserved electricity, a plant that is not built); a process below one
# millionth of the largest is not a part of the mix.
negligible_share <- 1e-6
# 3a is the average day of 2030. autoplot() sums the timeslices it is given by
# hour of the day; over every sampled day, divided by their number, that is
# the mean.
every_timeslice <- "."
p_day <- autoplot(
  object = TOPIA_README,
  type = "generation",
  timeslice = every_timeslice,
  year = 2030,
  drop_small = negligible_share
)
p_day$data$value <- p_day$data$value / sampled_days
day_load <- p_day$layers[[2]]$data
day_load$value <- day_load$value / sampled_days
p_day$layers[[2]]$data <- day_load
# 3b draws the LEVEL of the two stores in 2030, each over its own cycle: the
# battery over the average day, the hydrogen store over the sampled year, one
# day per season. `autoplot(type = "storage")` gives the in/out flows only;
# the level is `vStorageLevel`, whose `base` column names the store a vintage
# belongs to.
storage_level <- getData(
  object = TOPIA_README,
  name = "vStorageLevel",
  year = 2030,
  merge = TRUE
)
storage_level <- aggregate(
  x = value ~ base + timeslice,
  data = storage_level,
  FUN = sum
)
# Season and hour come from the calendar, not from the label text: the
# timetable names the day of every timeslice (its HOUR column), the day's
# month gives the season, and tsl2hour() reads the hour off the calendar
# rather than off the string.
calendar_slice <- data.frame(
  timeslice = as.character(topia_calendar@timetable$HOUR),
  day = as.character(topia_calendar@timetable$YDAY)
)
calendar_slice$hour <- timescales::tsl2hour(
  tsl = calendar_slice$timeslice,
  calendar = timescales_calendar
)
calendar_slice$season <- factor(
  x = sampled_day$season[match(calendar_slice$day, sampled_day$day)],
  levels = sampled_day$season
)
# A store at zero has no rows in the solution; every timeslice of the calendar
# gets one, so an idle store is drawn as idle and a mean counts every day.
level_of <- function(store) {
  rows <- storage_level[storage_level$base == store, c("timeslice", "value")]
  out <- merge(
    x = calendar_slice,
    y = rows,
    by = "timeslice",
    all.x = TRUE
  )
  out$value[is.na(out$value)] <- 0
  out
}
battery_level <- level_of(store = "STG_ELC")
battery_level <- aggregate(
  x = value ~ hour,
  data = battery_level,
  FUN = sum
)
battery_level$value <- battery_level$value / sampled_days
hydrogen_level <- level_of(store = "STG_H2")
# the sampled days follow one another along the axis
hours_per_day <- 24
hydrogen_level$position <-
  (as.integer(hydrogen_level$season) - 1) * hours_per_day + hydrogen_level$hour
hydrogen_level <- hydrogen_level[order(hydrogen_level$position), ]
p_year <- autoplot(
  object = TOPIA_README,
  type = "generation",
  drop_small = negligible_share
)
# 3c is faceted by region by default, and eleven panels in a third of the
# figure's width cannot carry a year axis. Faceting by zone instead put nearly
# all of the hydrogen in EAST, several times that zone's own demand, which
# reads as a defect rather than as the resource concentration it is. The panel
# is national: one set of bars for the island.
#
# `facet = NULL` does not do this -- autoplot reads NULL as "decide for me"
# and still facets when the model has more than one region -- so the region
# column is dropped and the facet removed after the fact. by_carrier()
# aggregates on every remaining column, which collapses the regions.
drop_region <- function(d) {
  d$region <- NULL
  d
}
p_year$data <- drop_region(p_year$data)
# the demand marks come one per region as well: one national mark a year
year_load <- p_year$layers[[2]]$data
year_load <- aggregate(
  x = value ~ year,
  data = year_load,
  FUN = sum
)
# the panel reads in TWh
gwh_per_twh <- 1000
p_year$data$value <- p_year$data$value / gwh_per_twh
year_load$value <- year_load$value / gwh_per_twh
p_year$layers[[2]]$data <- year_load

# one level set for both panels, so the collected legend is shared
day_process <- as.character(p_day$data$process)
year_process <- as.character(p_year$data$process)
processes <- c(day_process, year_process)
processes <- unique(processes)
# a process the table above does not name would be drawn as NA and lost
unnamed_processes <- setdiff(processes, names(carrier))
if (length(unnamed_processes) > 0L) {
  stop("no carrier key for: ", paste(unnamed_processes, collapse = ", "))
}
present <- carrier[processes]
carrier_levels <- unname(carrier)
carrier_levels <- unique(carrier_levels)
levels_shared <- carrier_levels[carrier_levels %in% present]
energy_palette <- "processes"

by_carrier <- function(plot, load_geom = NULL) {
  process <- as.character(plot$data$process)
  process_carrier <- carrier[process]
  plot$data$process <- factor(
    x = process_carrier,
    levels = levels_shared
  )
  plot$data <- aggregate(
    x = value ~ .,
    data = plot$data,
    FUN = sum
  )
  stack_position <- position_stack(reverse = TRUE)
  plot$layers[[1]]$position <- stack_position
  # Draw every key, including carriers absent from this panel, so the two
  # legends are identical.
  plot$layers[[1]]$show.legend <- c(fill = TRUE, colour = FALSE)
  # Use one fill scale in both panels so patchwork collects a single legend.
  fill_values <- energypal::energypal_colors(
    sources = levels_shared,
    palette = energy_palette
  )
  fill_labels <- carrier_label[levels_shared]
  fill_scale <- scale_fill_manual(
    values = fill_values,
    labels = fill_labels,
    drop = FALSE,
    name = NULL
  )
  plot <- plot + fill_scale
  if (is.null(load_geom)) {
    return(plot)
  }
  # Redraw the demand overlay with a colour mapping so it reaches the legend.
  load_data <- plot$layers[[2]]$data
  plot$layers[[2]] <- NULL
  load_values <- c(Load = "red")
  load_scale <- scale_colour_manual(
    values = load_values,
    name = NULL
  )
  plot <- plot + load_geom(data = load_data)
  plot <- plot + load_scale
  plot
}

day_load_mapping <- aes(
  x = hour,
  y = value,
  colour = "Load"
)
day_load_geom <- function(data) {
  geom_line(
    data = data,
    mapping = day_load_mapping,
    inherit.aes = FALSE,
    linewidth = 0.9
  )
}
p_day <- by_carrier(
  plot = p_day,
  load_geom = day_load_geom
) +
  labs(
    title = "3a  Dispatch: the average day of 2030",
    subtitle = NULL,
    # the caption would print the pattern that selects every timeslice
    caption = NULL,
    x = "hour",
    y = NULL
  ) +
  # 3a and 3c each keep their legend beside them: the load line belongs to
  # 3a alone, and `drop = FALSE` gives both the same fill keys.
  guides(
    fill = guide_legend(ncol = 1, order = 2),
    colour = guide_legend(ncol = 1, order = 1)
  )

battery_color <- energypal::energypal_colors(
  sources = "battery",
  palette = energy_palette
)
battery_color <- unname(battery_color)
hydrogen_color <- energypal::energypal_colors(
  sources = "hydrogen",
  palette = energy_palette
)
hydrogen_color <- unname(hydrogen_color)
battery_mapping <- aes(
  x = hour,
  y = value
)
storage_hour_breaks <- c(0, 6, 12, 18)
storage_x_expansion <- expansion(mult = c(0, 0))
p_battery <- ggplot(
  data = battery_level,
  mapping = battery_mapping
) +
  geom_area(fill = battery_color) +
  scale_x_continuous(
    breaks = storage_hour_breaks,
    expand = storage_x_expansion
  ) +
  labs(
    title = "3b  Storage level, 2030",
    subtitle = "four-hour battery · the average day",
    x = "hour",
    y = NULL
  ) +
  # the theme of the autoplot panels above and below
  theme_energyRt() +
  theme(legend.position = "none")

hydrogen_mapping <- aes(
  x = position,
  y = value
)
# a tick in the middle of each sampled day, named by its season
season_breaks <- (seq_len(sampled_days) - 0.5) * hours_per_day
season_edges <- seq_len(sampled_days - 1) * hours_per_day
p_hydrogen <- ggplot(
  data = hydrogen_level,
  mapping = hydrogen_mapping
) +
  geom_area(fill = hydrogen_color) +
  geom_vline(
    xintercept = season_edges,
    colour = "grey70",
    linetype = "dotted"
  ) +
  scale_x_continuous(
    breaks = season_breaks,
    labels = levels(hydrogen_level$season),
    expand = storage_x_expansion
  ) +
  labs(
    # an empty title keeps the two subtitles on one line
    title = " ",
    subtitle = "hydrogen store · the year, a day per season",
    x = "season",
    y = NULL
  ) +
  theme_energyRt() +
  theme(legend.position = "none")

storage_widths <- c(1, 1.5)
p_storage <- p_battery | p_hydrogen
p_storage <- p_storage + plot_layout(widths = storage_widths)

year_load_mapping <- aes(
  x = factor(year),
  y = value,
  colour = "Load"
)
year_load_geom <- function(data) {
  geom_point(
    data = data,
    mapping = year_load_mapping,
    inherit.aes = FALSE,
    shape = 95,
    size = 12
  )
}
p_year <- by_carrier(
  plot = p_year,
  load_geom = year_load_geom
) +
  facet_null() +
  # one column: `legend.direction = "vertical"` stacks the two guides but lets
  # the fill guide itself wrap, which gave three columns
  guides(
    fill = guide_legend(ncol = 1, order = 2),
    colour = guide_legend(ncol = 1, order = 1)
  ) +
  labs(
    title = "3c  Generation mix over the horizon, TWh",
    # the note on panel scales belongs to the regional facets dropped above
    caption = NULL,
    y = NULL
  ) +
  theme(
    axis.text.x = horizontal_year_text
  )

mix_heights <- c(0.82, 0.58, 1)
p_mix <- p_day / p_storage / p_year
# Guides are not collected, here or at the outer layout: each legend stays
# beside its own panel.
p_mix <- p_mix + plot_layout(heights = mix_heights)

# The README now explains energyRt as a flow: reusable components are combined
# with independent time and space axes, then compiled, solved and analyzed.
# Preserve that reading order rather than presenting four unrelated quadrants.
axes_heights <- c(1.2, 0.8)
p_axes <- p_map / p_time
p_axes <- p_axes + plot_layout(heights = axes_heights)

figure_widths <- c(0.72, 1.08, 1.28)
fig <- p_bricks | p_axes | p_mix
fig <- fig + plot_layout(widths = figure_widths, guides = "keep")

figure_subtitle <- paste(
  "TOPIA in energyRt: reusable components × modeler-defined time and space",
  "→ capacity expansion and dispatch"
)
figure_annotation <- plot_annotation(
  title = "Build once, vary the axes, solve and analyze",
  subtitle = figure_subtitle
)
fig <- fig + figure_annotation

panel_margin <- margin(
  t = 4,
  r = 4,
  b = 4,
  l = 4
)
legend_key_size <- unit(
  x = 0.4,
  units = "cm"
)
legend_spacing <- unit(
  x = 0.1,
  units = "cm"
)
figure_title_text <- element_text(
  size = 11,
  face = "plain"
)
figure_subtitle_text <- element_text(
  size = 10,
  colour = "grey35"
)
legend_text <- element_text(size = 8.5)
figure_theme <- theme(
  plot.title = figure_title_text,
  plot.subtitle = figure_subtitle_text,
  plot.margin = panel_margin,
  legend.key.size = legend_key_size,
  legend.text = legend_text,
  legend.spacing.y = legend_spacing,
  # one column, centred beside the panel it belongs to
  legend.direction = "vertical",
  legend.box = "vertical",
  legend.justification = "center"
)
fig <- fig & figure_theme

# What the results panel drew, so a stale dataset or a changed aggregation is
# visible in the log rather than only in the picture.
cat("\n3c generation by carrier and year (TWh):\n")
print(aggregate(value ~ process + year, data = p_year$data, FUN = sum),
      row.names = FALSE)

figure_file <- "man/figures/readme-model.png"
# ragg warns rather than errors when it cannot write (a viewer holding the
# file open is enough), and the report below used to print regardless -- a
# run then looked successful while the figure on disk was the previous one.
figure_before <- if (file.exists(figure_file)) file.mtime(figure_file) else NA
ggsave(
  filename = figure_file,
  plot = fig,
  width = 15,
  height = 9.5,
  dpi = 200,
  bg = "white"
)
if (!file.exists(figure_file) ||
    (!is.na(figure_before) && file.mtime(figure_file) <= figure_before)) {
  stop("ggsave() did not write ", figure_file,
       " -- it is most likely open in another program.", call. = FALSE)
}
cat("written ", figure_file, " - ",
    round(file.size(figure_file) / 1024), " KB\n", sep = "")
