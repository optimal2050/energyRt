# Builds man/figures/readme-model.png: the README's central argument as a
# three-stage figure - declare reusable bricks, choose the model's time and
# space axes, then solve and analyze. TOPIA supplies a real multi-region model
# for every panel. Run from the package root. The driver solves nothing: the
# result panels read two solved scenarios of a TOPIA project.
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

# The results come from the scenarios of "TOPIA II: running scenarios", solved
# on the full hourly year: the base year, and the reference projection that
# starts from it. `ENERGYRT_README_PROJECT` names the project that holds them.
readme_project <- Sys.getenv(
  x = "ENERGYRT_README_PROJECT",
  unset = file.path("projects", "topia")
)
topia_electricity <- topia$modules$electricity
topia_calendar <- topia$modules$calendars$d365_h24
# The horizon of the scenarios read below: the base year, then three decades
# with the milestone in the middle of each.
topia_horizon <- topia$modules$horizons$BY2025_50_by10
# Panel 2b draws the sample of the calendar, one day per season: on the full
# year the hours of 365 days are too fine to show the nesting.
topia_calendar_sample <- topia$modules$calendars$d365_h24_1dps

base_year_folder <- file.path(
  readme_project, "scenarios", "BY2025-TOPIA-d365_h24"
)
reference_folder <- file.path(
  readme_project, "scenarios", "REF-TOPIA-d365_h24-BY2025_50_by10-plan"
)
missing_folder <- c(base_year_folder, reference_folder)
missing_folder <- missing_folder[!dir.exists(missing_folder)]
if (length(missing_folder) > 0L) {
  stop("solved scenario not found: ", paste(missing_folder, collapse = ", "),
       ". Solve the base year and the reference projection of TOPIA II on ",
       "the full year first.", call. = FALSE)
}
TOPIA_BASE_YEAR <- load_scenario(path = base_year_folder)
TOPIA_README <- load_scenario(path = reference_folder)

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
  theme(legend.position = "none")
map_label_layer <- 7L
map_label_data <- p_map$layers[[map_label_layer]]$data
map_label_data$gf[map_label_data$gf == "nation"] <- "island"
# The geoframe names sit inside the bottom left corner of their own plane.
# Beside the planes they took a fifth of the panel's width, which pushed the
# map to the right and made it smaller.
frame_layer <- c(province = 1L, zone = 3L, nation = 5L)
label_inset <- c(x = 0.03, y = 0.015)
for (geoframe_name in names(frame_layer)) {
  frame_corner <- p_map$layers[[frame_layer[[geoframe_name]]]]$data
  frame_corner <- frame_corner[which.min(frame_corner$y + frame_corner$x), ]
  label_row <- p_map$layers[[map_label_layer]]$data$gf == geoframe_name
  map_label_data$x[label_row] <- frame_corner$x + label_inset[["x"]]
  map_label_data$y[label_row] <- frame_corner$y + label_inset[["y"]]
}
# each plane is tinted, so the three geoframes read as three sheets; the blue
# of the geoscales README
frame_fill <- "#6FA8DC"
frame_fill_alpha <- 0.12
for (layer in frame_layer) {
  p_map$layers[[layer]]$aes_params$fill <- frame_fill
  p_map$layers[[layer]]$aes_params$alpha <- frame_fill_alpha
}
p_map$layers[[map_label_layer]]$data <- map_label_data
p_map$layers[[map_label_layer]]$aes_params$hjust <- 0
p_map$layers[[map_label_layer]]$aes_params$vjust <- 0
# the panel ends where the planes end
frame_x <- unlist(lapply(frame_layer, function(layer) p_map$layers[[layer]]$data$x))
map_x_margin <- 0.015
p_map$coordinates$limits$x <- range(frame_x) + c(-map_x_margin, map_x_margin)

# Trade routes: one line for every pair of provinces joined by an electricity
# link, between the provinces' centroids on the province plane.
province_layer <- 2L
province_plane <- p_map$layers[[province_layer]]$data
province_centroid <- suppressWarnings(
  sf::st_centroid(x = province_plane$geometry)
)
province_xy <- sf::st_coordinates(x = province_centroid)
rownames(province_xy) <- as.character(province_plane$code)
linked <- topia$links & upper.tri(topia$links)
link_pair <- which(linked, arr.ind = TRUE)
link_from <- rownames(topia$links)[link_pair[, "row"]]
link_to <- colnames(topia$links)[link_pair[, "col"]]
route <- data.frame(
  x = province_xy[link_from, "X"],
  y = province_xy[link_from, "Y"],
  xend = province_xy[link_to, "X"],
  yend = province_xy[link_to, "Y"]
)
route_mapping <- aes(
  x = x,
  y = y,
  xend = xend,
  yend = yend
)
route_layer <- geom_segment(
  data = route,
  mapping = route_mapping,
  inherit.aes = FALSE,
  colour = "grey15",
  linewidth = 0.45
)
node <- data.frame(
  x = province_xy[, "X"],
  y = province_xy[, "Y"]
)
node_mapping <- aes(
  x = x,
  y = y
)
node_layer <- geom_point(
  data = node,
  mapping = node_mapping,
  inherit.aes = FALSE,
  colour = "grey15",
  size = 0.9
)
# Fuel corridors: coal and gas move between zones, drawn dashed on the zone
# plane. A trade named on zone codes is one of them.
zone_layer <- 4L
zone_plane <- p_map$layers[[zone_layer]]$data
zone_centroid <- suppressWarnings(
  sf::st_centroid(x = zone_plane$geometry)
)
zone_xy <- sf::st_coordinates(x = zone_centroid)
rownames(zone_xy) <- as.character(zone_plane$code)
fuel_route <- lapply(
  X = topia_electricity$repo@data[topia_electricity$groups$fuel_trade],
  FUN = function(trade) trade@routes[, c("src", "dst")]
)
fuel_route <- do.call(rbind, fuel_route)
fuel_pair <- t(apply(fuel_route, 1, sort))
fuel_pair <- unique(as.data.frame(fuel_pair))
names(fuel_pair) <- c("from", "to")
corridor <- data.frame(
  x = zone_xy[fuel_pair$from, "X"],
  y = zone_xy[fuel_pair$from, "Y"],
  xend = zone_xy[fuel_pair$to, "X"],
  yend = zone_xy[fuel_pair$to, "Y"]
)
corridor_layer <- geom_segment(
  data = corridor,
  mapping = route_mapping,
  inherit.aes = FALSE,
  colour = "grey15",
  linewidth = 0.45,
  linetype = "dashed"
)
# the zone plane first: inserting above it does not move the province plane
p_map$layers <- append(
  x = p_map$layers,
  values = list(corridor_layer),
  after = zone_layer
)
# above the province plane, below the planes and labels drawn after it
p_map$layers <- append(
  x = p_map$layers,
  values = list(route_layer, node_layer),
  after = province_layer
)

# Region names go on top of everything, the routes included, each on a small
# pale pad so a line passing under a name does not cross its letters.
is_name_layer <- vapply(
  X = p_map$layers,
  FUN = function(layer) is.data.frame(layer$data) && ".label" %in% names(layer$data),
  FUN.VALUE = logical(1)
)
name_layer <- p_map$layers[[which(is_name_layer)]]
name_mapping <- aes(
  x = x,
  y = y,
  label = .label
)
name_pad <- unit(
  x = 0.1,
  units = "lines"
)
name_pad_fill <- alpha(
  colour = "white",
  alpha = 0.65
)
name_labels <- geom_label(
  data = name_layer$data,
  mapping = name_mapping,
  inherit.aes = FALSE,
  size = name_layer$aes_params$size,
  colour = name_layer$aes_params$colour,
  fill = name_pad_fill,
  label.padding = name_pad,
  border.colour = NA
)
p_map$layers <- c(p_map$layers[!is_name_layer], list(name_labels))

# Time axis: the model's nested calendar, with the planning horizon below it.
# The calendar is the timescales catalog entry `d365_h24`; neither the
# hierarchy nor the number of slices is fixed here.
timescales_calendar <- timescales::calendar(name = "d365_h24")
# The days of the calendar, each with its month.
calendar_day <- unique(data.frame(
  day = as.character(topia_calendar@timetable$YDAY),
  month = timescales::tsl2month(
    tsl = as.character(topia_calendar@timetable$HOUR),
    calendar = timescales_calendar
  )
))
# The panels of an average day take a plain mean over the days, which is the
# year's mean only while the days weigh the same.
calendar_day_weight <- tapply(
  X = topia_calendar@timetable$weight,
  INDEX = as.character(topia_calendar@timetable$YDAY),
  FUN = sum
)
if (length(unique(round(calendar_day_weight, 6))) != 1L) {
  stop("the days differ in weight: an average day needs their weights")
}
days_in_year <- nrow(calendar_day)
calendar_breaks <- seq(
  from = 0,
  to = 1,
  by = 0.25
)
# one expansion for the calendar and the horizon, so their bars start and end
# on the same vertical lines
time_x_expansion <- expansion(mult = c(0, 0.06))
calendar_x_expansion <- time_x_expansion
p_cal <- autoplot(object = topia_calendar_sample) +
  labs(
    title = "2b  Time: nested calendar and model horizon",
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
horizon_breaks <- topia_horizon@intervals$mid
horizon_x_expansion <- time_x_expansion
p_hor <- autoplot(object = topia_horizon) +
  labs(
    title = NULL,
    subtitle = NULL,
    caption = NULL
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
# three calendar rows above one horizon row of the same height
time_heights <- c(3, 1)
p_time <- p_cal / p_hor
p_time <- p_time + plot_layout(heights = time_heights)

# Bricks: draw() lays out each process on a device; rendered separately and
# placed as rasters so labels keep their size in the left stage of the figure.
# The device has the shape of the vertical drawing area of draw(), a little
# wider than tall so the arrow labels have room; the empty rows above
# and below each figure are cut off, and the bricks are stacked with heights
# in proportion to what is left, so all four keep one scale and no row of the
# column is spent on white. The titles and the labels are set smaller than the
# default so the longest ones fit the device and the box.
brick <- function(object) {
  image_file <- tempfile(fileext = ".png")
  ragg::agg_png(
    filename = image_file,
    width = 1040,
    height = 980,
    res = 300,
    background = "white"
  )
  draw(
    object = object,
    process_name_fontsize = 10,
    process_desc_fontsize = 7,
    label_size = 5
  )
  closed_device <- dev.off()

  image <- png::readPNG(source = image_file)
  inked_rows <- which(apply(X = image[, , 1:3] < 0.98, MARGIN = 1, FUN = any))
  row_pad <- round(0.03 * nrow(image))
  kept_rows <- seq(
    from = max(1, min(inked_rows) - row_pad),
    to = min(nrow(image), max(inked_rows) + row_pad)
  )
  image <- image[kept_rows, , , drop = FALSE]
  unlink(x = image_file)
  inked_columns <- which(apply(X = image[, , 1:3] < 0.98, MARGIN = 2, FUN = any))
  list(
    image = image,
    columns = range(inked_columns)
  )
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

bricks <- list(brick_solar, brick_gas, brick_storage, brick_trade)
# one cut of the white columns for all four, so the boxes stay in line
brick_columns <- vapply(X = bricks, FUN = function(b) b$columns,
                        FUN.VALUE = numeric(2))
column_pad <- 12
kept_columns <- seq(
  from = max(1, min(brick_columns[1, ]) - column_pad),
  to = min(ncol(bricks[[1]]$image), max(brick_columns[2, ]) + column_pad)
)
brick_panels <- lapply(X = bricks, FUN = function(b) {
  image_grob <- grid::rasterGrob(
    image = b$image[, kept_columns, , drop = FALSE],
    interpolate = TRUE
  )
  wrap_elements(full = image_grob)
})
brick_rows <- vapply(X = bricks, FUN = function(b) nrow(b$image),
                     FUN.VALUE = numeric(1))
p_bricks <- wrap_plots(brick_panels, ncol = 1, heights = brick_rows)
# `plot =` and not the panel: the bricks have no axes, so they take the rows
# the neighbouring panels give to theirs
p_bricks <- wrap_elements(plot = p_bricks) +
  ggtitle("1  Components: reusable objects")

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
  export = "electricity trade",
  # not processes: electricity nobody takes, and demand nobody serves
  curtailed = "curtailed",
  VOLL = "unserved"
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
  "electricity trade" = "Trade",
  curtailed = "Curtailed",
  unserved = "Unserved"
)
# the two keys the palette of processes does not hold
extra_fill <- c(
  curtailed = "grey75",
  unserved = "#B2182B"
)

# A first-order solution leaves numerical zeros on processes that do not run
# (a plant that is not built), and the full year has a few hours of unserved
# electricity, some gigawatt-hours in hundreds of thousands; a process below
# one ten-thousandth of the largest is not a part of the mix.
negligible_share <- 1e-4
# 3a is the average day of 2030. autoplot() sums the timeslices it is given by
# hour of the day; over every day of the year, divided by their number, that
# is the mean.
every_timeslice <- "."
p_day <- autoplot(
  object = TOPIA_README,
  type = "generation",
  timeslice = every_timeslice,
  year = 2030,
  drop_small = negligible_share
)
p_day$data$value <- p_day$data$value / days_in_year
day_load <- p_day$layers[[2]]$data
day_load$value <- day_load$value / days_in_year
p_day$layers[[2]]$data <- day_load
# 3b draws the LEVEL of the two stores in 2030, each over its own cycle: the
# battery over the average day, the hydrogen store over the year, both split by
# the time the energy is held. `autoplot(type = "storage")` gives the in/out flows
# only; the level is `vStorageLevel`, whose `base` column names the store a vintage
# belongs to.
storage_level <- getData(
  object = TOPIA_README,
  name = "vStorageLevel",
  year = 2030,
  merge = TRUE
)
# a store with no vintages has no base name: it is its own
storage_level$base <- ifelse(
  test = is.na(storage_level$base),
  yes = as.character(storage_level$process),
  no = as.character(storage_level$base)
)
storage_level <- aggregate(
  x = value ~ base + timeslice,
  data = storage_level,
  FUN = sum
)
# Day and hour come from the calendar, not from the label text: the timetable
# names the day of every timeslice (its HOUR column), and tsl2hour() reads the
# hour off the calendar rather than off the string.
calendar_slice <- data.frame(
  timeslice = as.character(topia_calendar@timetable$HOUR),
  day = as.character(topia_calendar@timetable$YDAY)
)
calendar_slice$hour <- timescales::tsl2hour(
  tsl = calendar_slice$timeslice,
  calendar = timescales_calendar
)
calendar_slice$day_index <- match(calendar_slice$day, calendar_day$day)
calendar_slice$month <- calendar_day$month[calendar_slice$day_index]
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
# Both stores are split by the time the energy is held. The bands of
# storage_duration() add up to the level; they are summed over the regions.
band_width <- c(6L, 12L, 24L, 24L * c(3L, 7L, 14L, 30L, 90L))
band_label <- c(
  "< 6 h", "6-12 h", "12-24 h", "1-3 days", "3-7 days", "7-14 days",
  "14-30 days", "30-90 days", "> 90 days"
)
band_of <- function(store) {
  band <- storage_duration(
    object = TOPIA_README,
    width = band_width,
    labels = band_label,
    stg = store
  )
  band <- band[band$year == 2030, ]
  band$duration <- as.character(band$duration)
  band <- aggregate(
    x = value ~ duration + timeslice,
    data = band,
    FUN = sum
  )
  band <- merge(
    x = calendar_slice,
    y = band,
    by = "timeslice"
  )
  band$duration <- factor(
    x = band$duration,
    levels = band_label
  )
  if (abs(sum(band$value) / sum(level_of(store = store)$value) - 1) > 1e-6) {
    stop("the duration bands do not add up to the level of ", store)
  }
  band
}
battery_band <- band_of(store = "STG_ELC")
battery_band <- aggregate(
  x = value ~ duration + hour,
  data = battery_band,
  FUN = sum
)
battery_band$value <- battery_band$value / days_in_year
hydrogen_band <- band_of(store = "STG_H2")
# the days follow one another along the axis
hours_per_day <- 24
hydrogen_band$position <-
  (hydrogen_band$day_index - 1) * hours_per_day + hydrogen_band$hour
hydrogen_band <- hydrogen_band[order(hydrogen_band$position), ]
# Curtailed and unserved electricity. Wind and solar are drawn at their full
# weather output, so what the balance leaves over -- everything given to it
# less everything taken from it, in each region and hour -- is the curtailed
# part; it is drawn below zero, beside the other takers. Unserved demand is
# the import of last resort.
electricity_left_over <- function(scenario) {
  # the balance by year and hour; summing the total-flow variables themselves
  # would count every regional level they are kept at
  balance <- commodity_balance(
    object = scenario,
    commodity = "ELC",
    by = c("year", "timeslice")
  )
  balance <- as.data.frame(balance)
  balance <- balance[balance$in_balance, ]
  out <- aggregate(
    x = value ~ year + timeslice,
    data = balance,
    FUN = sum
  )
  out$value <- -out$value
  out$process <- "curtailed"
  out[, c("process", "year", "timeslice", "value")]
}
electricity_unserved <- function(scenario) {
  unserved <- suppressWarnings(getData(
    object = scenario,
    name = "vImportRow",
    imp = "VOLL",
    merge = TRUE
  ))
  unserved <- as.data.frame(unserved)
  if (nrow(unserved) == 0L || is.null(unserved$value)) {
    return(NULL)
  }
  out <- aggregate(x = value ~ year + timeslice, data = unserved, FUN = sum)
  out$process <- "VOLL"
  out[, c("process", "year", "timeslice", "value")]
}
outside_the_mix <- rbind(
  electricity_left_over(scenario = TOPIA_BASE_YEAR),
  electricity_unserved(scenario = TOPIA_BASE_YEAR),
  electricity_left_over(scenario = TOPIA_README),
  electricity_unserved(scenario = TOPIA_README)
)
# 3a: the same average day as the mix it joins
day_outside <- outside_the_mix[outside_the_mix$year == 2030, ]
day_outside$hour <- calendar_slice$hour[
  match(day_outside$timeslice, calendar_slice$timeslice)
]
day_outside <- aggregate(
  x = value ~ process + hour,
  data = day_outside,
  FUN = sum
)
day_outside$value <- day_outside$value / days_in_year
day_mix <- p_day$data[, c("process", "hour", "value")]
day_mix$process <- as.character(day_mix$process)
p_day$data <- rbind(day_mix, day_outside)
# 3c: annual totals
year_outside <- aggregate(
  x = value ~ process + year,
  data = outside_the_mix,
  FUN = sum
)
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
# The projection starts after the base year, which is a scenario of its own:
# its bar and its demand mark are read from there and put in front.
p_base_year <- autoplot(
  object = TOPIA_BASE_YEAR,
  type = "generation",
  drop_small = negligible_share
)
mix_columns <- c("process", "year", "value")
base_year_mix <- drop_region(p_base_year$data)[, mix_columns]
projection_mix <- drop_region(p_year$data)[, mix_columns]
base_year_mix$process <- as.character(base_year_mix$process)
projection_mix$process <- as.character(projection_mix$process)
p_year$data <- rbind(base_year_mix, projection_mix, year_outside[, mix_columns])
# The panel shows the base year and the decades; the horizon has more
# milestones than a third of the figure's width reads well.
shown_years <- c(2025, 2030, 2040, 2050)
p_year$data <- p_year$data[p_year$data$year %in% shown_years, ]
# the demand marks come one per region as well: one national mark a year
load_columns <- c("year", "value")
year_load <- rbind(
  p_base_year$layers[[2]]$data[, load_columns],
  p_year$layers[[2]]$data[, load_columns]
)
year_load <- year_load[year_load$year %in% shown_years, ]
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
  palette_keys <- setdiff(levels_shared, names(extra_fill))
  fill_values <- energypal::energypal_colors(
    sources = palette_keys,
    palette = energy_palette
  )
  fill_values <- stats::setNames(unname(fill_values), palette_keys)
  fill_values <- c(fill_values, extra_fill)[levels_shared]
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
    title = "3a  Dispatch: the average day of the year, 2030",
    subtitle = NULL,
    # the caption would print the pattern that selects every timeslice
    caption = NULL,
    x = "hour of the day",
    y = NULL
  ) +
  # 3a and 3c each keep their legend beside them: the load line belongs to
  # 3a alone, and `drop = FALSE` gives both the same fill keys.
  guides(
    fill = guide_legend(ncol = 1, order = 2),
    colour = guide_legend(ncol = 1, order = 1)
  )

# 3a as areas. A carrier that both gives and takes over the day (the battery)
# is split by sign, and every carrier gets every hour, so an area never
# crosses zero between two hours.
day_area <- p_day$data
day_grid <- expand.grid(
  process = levels(day_area$process),
  hour = sort(unique(day_area$hour)),
  stringsAsFactors = FALSE
)
day_area <- merge(
  x = day_grid,
  y = day_area,
  by = c("process", "hour"),
  all.x = TRUE
)
day_area$value[is.na(day_area$value)] <- 0
day_area$process <- factor(
  x = day_area$process,
  levels = levels(p_day$data$process)
)
day_given <- day_area
day_given$value <- pmax(day_given$value, 0)
day_given$side <- "given"
day_taken <- day_area
day_taken$value <- pmin(day_taken$value, 0)
day_taken$side <- "taken"
day_area <- rbind(day_given, day_taken)
day_area_mapping <- aes(
  x = hour,
  y = value,
  fill = process,
  group = interaction(process, side)
)
day_area_position <- position_stack(reverse = TRUE)
day_area_legend <- c(fill = TRUE, colour = FALSE)
p_day$layers[[1]] <- geom_area(
  data = day_area,
  mapping = day_area_mapping,
  position = day_area_position,
  inherit.aes = FALSE,
  show.legend = day_area_legend
)

# one palette for both stores, darker the longer the energy is held; the
# legend stands beside the hydrogen store
band_scale <- scale_fill_viridis_d(
  option = "D",
  direction = -1,
  drop = FALSE,
  name = "Time held"
)
# the longest band at the bottom: it is the floor the shorter ones stand on
band_position <- position_stack(reverse = FALSE)
battery_mapping <- aes(
  x = hour,
  y = value,
  fill = duration
)
storage_hour_breaks <- c(0, 6, 12, 18)
storage_x_expansion <- expansion(mult = c(0, 0))
p_battery <- ggplot(
  data = battery_band,
  mapping = battery_mapping
) +
  geom_area(position = band_position) +
  band_scale +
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
  y = value,
  fill = duration
)
# a tick in the middle of each month, a dotted line where one ends
month_middle <- tapply(
  X = hydrogen_band$position,
  INDEX = hydrogen_band$month,
  FUN = mean
)
month_end <- tapply(
  X = hydrogen_band$position,
  INDEX = hydrogen_band$month,
  FUN = max
)
month_edges <- month_end[-length(month_end)]
month_labels <- substr(month.abb[as.integer(names(month_middle))], 1, 1)
p_hydrogen <- ggplot(
  data = hydrogen_band,
  mapping = hydrogen_mapping
) +
  # the month separators first, so the areas cover them
  geom_vline(
    xintercept = month_edges,
    colour = "grey70",
    linetype = "dotted"
  ) +
  geom_area(position = band_position) +
  band_scale +
  scale_x_continuous(
    breaks = month_middle,
    labels = month_labels,
    expand = storage_x_expansion
  ) +
  labs(
    # an empty title keeps the two subtitles on one line
    title = " ",
    subtitle = "hydrogen · full year, hour by hour",
    x = "month",
    y = NULL
  ) +
  guides(fill = guide_legend(ncol = 1)) +
  theme_energyRt() +
  # the separators are the only vertical lines of the panel
  theme(
    panel.grid.major.x = element_blank(),
    panel.grid.minor.x = element_blank()
  )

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
    x = NULL,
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
# The README now explains energyRt as a flow: reusable components are combined
# with independent time and space axes, then compiled, solved and analyzed.
# Preserve that reading order rather than presenting four unrelated quadrants.
axes_heights <- c(1.45, 0.55)
# The map has no axes, so it is given the whole cell: aligned with the time
# panels it would leave their axis-label margin empty and sit to the right.
# A wrapped plot is out of reach of the `&` below, so it takes the theme here.
# The title goes on the cell and not on the map: a map keeps its shape, so
# its own title sits just above it, below the line of the other panels'.
p_map_cell <- wrap_elements(full = p_map + figure_theme) +
  ggtitle("2a  Space: nested geographies") +
  figure_theme
p_axes <- p_map_cell / p_time
p_axes <- p_axes + plot_layout(heights = axes_heights)

figure_widths <- c(0.68, 1.14, 1.28)
fig <- p_bricks | p_axes | p_mix
fig <- fig + plot_layout(widths = figure_widths, guides = "keep")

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
