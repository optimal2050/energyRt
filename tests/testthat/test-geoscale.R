# Attaching a geoscales::GeoScale to a model, and using it for maps and
# region-level aggregation. `geoscales` is a Suggests dependency, so every
# test that needs the package skips without it.

skip_if_no_geoscales <- function() skip_if_not_installed("geoscales")

demo_gs <- function() {
  geoscales::geoscale_from_leaftable(
    data.frame(
      zone   = c("N", "N", "S", "S"),
      region = c("R1", "R2", "R3", "R4"),
      km2    = c(10, 20, 30, 40)
    ),
    geoframes = c("zone", "region"),
    name = "demo"
  )
}

# Attachment -------------------------------------------------------------------

test_that("energyRt:::is_geoscale() needs no geoscales namespace", {
  expect_false(energyRt:::is_geoscale(NULL))
  expect_false(energyRt:::is_geoscale(42))
  expect_false(energyRt:::is_geoscale(data.frame()))
  # An S7 object carries a plain character class attribute, so the test is a
  # pure attribute check -- this is what lets `config` validate without a
  # hard dependency.
  fake <- structure(list(), class = c("geoscales::GeoScale", "S7_object"))
  expect_true(energyRt:::is_geoscale(fake))
})

test_that("a fresh config has no geoscale", {
  expect_null(getGeoscale(new("config")))
})

test_that("setGeoscale round-trips on config, model and scenario", {
  skip_if_no_geoscales()
  gs <- demo_gs()

  cfg <- setGeoscale(new("config"), gs)
  expect_true(energyRt:::is_geoscale(getGeoscale(cfg)))
  expect_null(getGeoscale(setGeoscale(cfg, NULL)))

  mod <- newModel("demo", region = c("R1", "R2", "R3", "R4"), geoscale = gs)
  expect_true(energyRt:::is_geoscale(getGeoscale(mod)))

  # settings inherits from config, so `.config_to_settings()` carries it over
  # with no extra plumbing
  stt <- .config_to_settings(mod@config)
  expect_true(energyRt:::is_geoscale(getGeoscale(stt)))
})

test_that("the setter and the validity method reject non-geoscales", {
  expect_error(setGeoscale(new("config"), 42), "must be a .*Geo[Ss]cale")

  # `config`'s prototype leaves `region` NULL in a "character" slot, so a
  # default object fails the slot-type check before any validity method runs.
  # Give it a valid region so the geoscale contract is what is being tested.
  cfg <- new("config")
  cfg@region <- character()
  cfg@geoscale <- 42
  msg <- methods::validObject(cfg, test = TRUE)
  expect_true(any(grepl("geoscale", msg)))

  cfg@geoscale <- NULL
  expect_true(isTRUE(methods::validObject(cfg, test = TRUE)))
})

test_that("update() and unnamed dispatch both reach the slot", {
  skip_if_no_geoscales()
  gs <- demo_gs()
  expect_true(energyRt:::is_geoscale(getGeoscale(update(new("config"), geoscale = gs))))
  # name and desc are positional, so an unnamed geoscale must follow them
  mod <- newModel("demo", "desc", gs, region = c("R1", "R2"))
  expect_true(energyRt:::is_geoscale(getGeoscale(mod)))
})

# A geoscale supplies the region set ------------------------------------------
# Space was the one LP axis whose set had to be typed out: `timeslice` comes
# from the calendar and `year` from the horizon, while `region` was declared.

test_that("a geoscale supplies the region set when none is declared", {
  skip_if_no_geoscales()
  gs <- demo_gs()
  all4 <- c("R1", "R2", "R3", "R4")

  expect_equal(setGeoscale(new("config"), gs)@region, all4)
  expect_equal(update(new("config"), geoscale = gs)@region, all4)
  expect_equal(newModel("demo", geoscale = gs)@config@region, all4)
  # unnamed dispatch: name and desc are positional
  expect_equal(newModel("demo", "desc", gs)@config@region, all4)

  # the one line at level 1, which is the insurance against the opposite
  # surprise -- a world map silently declaring every country it carries
  expect_output(setGeoscale(new("config"), gs),
                "regions from the geoscale: 4 at geoframe 'region'")
})

test_that("an explicit region wins over the geoscale's", {
  skip_if_no_geoscales()
  gs <- demo_gs()
  two <- c("R1", "R2")

  expect_equal(newModel("demo", region = two, geoscale = gs)@config@region, two)
  expect_equal(newModel("demo", "desc", gs, region = two)@config@region, two)
  expect_equal(update(new("config"), geoscale = gs, region = two)@region, two)
  # and nothing is announced, since nothing was filled
  expect_silent(newModel("demo", region = two, geoscale = gs))
})

test_that("clearing the geoscale leaves the regions declared", {
  skip_if_no_geoscales()
  # Once filled they ARE declared: removing the structure above the ground
  # does not un-declare the ground.
  cfg <- setGeoscale(new("config"), demo_gs())
  cleared <- setGeoscale(cfg, NULL)
  expect_null(getGeoscale(cleared))
  expect_equal(cleared@region, cfg@region)
})

test_that("a one-geoframe geoscale is a flat region declaration", {
  skip_if_no_geoscales()
  gs <- geoscales::geoscale_from_leaftable(
    data.frame(region = c("R1", "R2", "R3")), geoframes = "region",
    name = "flat")
  cfg <- setGeoscale(new("config"), gs)
  expect_equal(cfg@region, c("R1", "R2", "R3"))
  # no structure above the atoms, so nothing is added to `sets$region`
  expect_null(.geo_hierarchy(gs, cfg@region))
})

test_that("a model serialised before the slot existed still converts", {
  # `.config_to_settings()` skips slots the stored object does not carry, which
  # is what keeps models saved before a slot was added loadable.
  cfg <- new("config")
  cfg@region <- c("R1", "R2")
  attr(cfg, "geoscale") <- NULL
  expect_false(methods::.hasSlot(cfg, "geoscale"))

  stt <- .config_to_settings(cfg)
  expect_s4_class(stt, "settings")
  expect_equal(stt@region, c("R1", "R2"))
  expect_null(getGeoscale(stt))
})

test_that("getCalendar has methods again", {
  mod <- newModel("demo", region = "R1")
  expect_s4_class(getCalendar(mod), "calendar")
  expect_s4_class(getCalendar(mod@config), "calendar")
})

test_that("check_geoscale_regions errors only on uncovered regions", {
  skip_if_no_geoscales()
  gs <- demo_gs()
  expect_silent(check_geoscale_regions(gs, c("R1", "R2")))
  expect_error(check_geoscale_regions(gs, c("R1", "GHOST")), "GHOST")
  # a geoscale wider than the model is normal, not a problem
  expect_silent(check_geoscale_regions(gs, "R1"))
})

# The variable catalogue drives the aggregation rules -------------------------

test_that("interregional variables are identified from the catalogue, not a list", {
  expect_true(.is_interregional_var("vTradeIr"))
  expect_false(.is_interregional_var("vTechOut"))
  # If a second inter-regional variable is ever declared, the netting path
  # must be revisited -- this pins the assumption.
  spec <- .variables
  flows <- names(spec)[vapply(spec, function(z) identical(z$role, "interregional"),
                              logical(1))]
  expect_equal(flows, "vTradeIr")
  # role and dimensions agree independently
  two_region <- names(spec)[vapply(
    spec, function(z) sum(z$dimSets == "region") > 1, logical(1))]
  expect_equal(two_region, "vTradeIr")
})

test_that("region dimensions are read off the catalogue", {
  expect_true(.has_region_dim("vTechOut"))
  expect_false(.has_region_dim("vTradeCap"))
})

test_that("the temporal stock rule does NOT carry over to space", {
  skip_if_no_geoscales()
  # `role: stock` means "never summed over timeslices". Summing a storage level
  # across regions is meaningful, so it must aggregate normally here.
  expect_true(.is_state_var("vStorageLevel"))
  expect_false(.is_interregional_var("vStorageLevel"))

  gs <- demo_gs()
  x <- data.frame(region = c("R1", "R2", "R3", "R4"), value = c(1, 2, 3, 4))
  out <- .geo_aggregate(x, gs, from = "region", to = "zone",
                        name = "vStorageLevel")
  expect_equal(sum(out$value), 10)
  expect_equal(out$value[out$zone == "N"], 3)
})

# Aggregation ------------------------------------------------------------------

test_that("extensive results roll up and conserve the total", {
  skip_if_no_geoscales()
  gs <- demo_gs()
  x <- data.frame(region = c("R1", "R2", "R3", "R4"), value = c(1, 2, 3, 4))
  out <- .geo_aggregate(x, gs, from = "region", to = "zone", name = "vTechOut")
  expect_equal(sum(out$value), sum(x$value))
  expect_equal(out$value[out$zone == "N"], 3)
  expect_equal(out$value[out$zone == "S"], 7)
})

test_that("aggregating to the same level is a no-op", {
  skip_if_no_geoscales()
  gs <- demo_gs()
  x <- data.frame(region = "R1", value = 1)
  expect_identical(.geo_aggregate(x, gs, "region", "region"), x)
})

test_that("inter-regional flows net instead of summing", {
  skip_if_no_geoscales()
  gs <- demo_gs()   # N = R1,R2 ; S = R3,R4
  trd <- data.frame(
    src   = c("R1", "R3", "R2"),
    dst   = c("R2", "R4", "R3"),   # first two are internal to a zone
    value = c(10, 20, 5)
  )
  out <- .geo_aggregate(trd, gs, from = "region", to = "zone",
                        name = "vTradeIr")
  # only R2 -> R3 crosses the boundary
  expect_equal(nrow(out), 2L)
  expect_equal(out$value[out$zone == "N"], -5)
  expect_equal(out$value[out$zone == "S"], 5)
  expect_equal(sum(out$value), 0)
})

test_that("wholly internal trade disappears at the coarser level", {
  skip_if_no_geoscales()
  gs <- demo_gs()
  trd <- data.frame(src = "R1", dst = "R2", value = 9)
  out <- .geo_aggregate(trd, gs, "region", "zone", name = "vTradeIr")
  expect_equal(nrow(out), 0L)
})

test_that("the src/dst shape is netted even without a variable name", {
  skip_if_no_geoscales()
  gs <- demo_gs()
  trd <- data.frame(src = "R2", dst = "R3", value = 4)
  out <- .geo_aggregate(trd, gs, "region", "zone")
  expect_equal(sum(out$value), 0)
  expect_setequal(out$zone, c("N", "S"))
})

# Maps -------------------------------------------------------------------------

test_that("topia ships one Geoscale per layout, sharing one hierarchy", {
  skip_if_no_geoscales()
  skip_if_not_installed("sf")
  expect_setequal(names(topia$geoscales),
                  c("squares", "honeycomb", "island", "continent"))

  g0 <- topia$geoscales$honeycomb
  expect_equal(geoscales::geoscale_geoframes(g0), c("nation", "zone", "province"))
  expect_setequal(geoscales::geoscale_regions(g0, "province"),
                  sprintf("R%02d", 1:12))
  # five zones, of 1, 2, 3, 4 and 2 provinces, in the canonical order
  expect_equal(geoscales::geoscale_children(g0, "zone", "Z2"),
               c("R02", "R03"))
  expect_equal(geoscales::geoscale_children(g0, "zone", "Z5"),
               c("R11", "R12"))
  expect_equal(geoscales::geoscale_weights(g0), "area")
  expect_equal(nrow(geoscales::geoscale_geometry(g0, "zone")), 5L)

  # The four layouts differ ONLY in the polygons they carry. `area` is measured
  # from those, so compare the hierarchy columns and leave it out.
  # the leaftable carries the geoframe columns plus the weight; the labels
  # moved to their own table in the geoscale redesign, so there is no `name`
  cols <- c("nation", "zone", "province")
  ref <- geoscales::geoscale_leaftable(g0)[, cols]
  for (nm in names(topia$geoscales)) {
    gs <- topia$geoscales[[nm]]
    expect_s3_class(gs, "geoscales::GeoScale")
    expect_equal(geoscales::geoscale_leaftable(gs)[, cols], ref,
                 label = paste0("hierarchy of ", nm))
    expect_equal(nrow(geoscales::geoscale_geometry(gs, "province")), 12L,
                 label = paste0("features in ", nm))
  }
})

test_that("every zone is one contiguous block on every layout", {
  skip_if_no_geoscales()
  skip_if_not_installed("sf")
  # The reason the codes are assigned per layout (data-raw/topia_geoscale.R):
  # the four layouts draw the same eleven regions in different places, and each
  # one gets the assignment that keeps W/C/E together on the picture. Before
  # 0.91 the zones were slices of R1..R11 and 7 of these 12 cells were split,
  # which is what made zone shapes and zone-level labels fragile.
  #
  # `nrow(geoscale_geometry(gs, "zone")) == 3` above passes even when a zone
  # dissolves to several disjoint parts, so assert connectedness directly.
  geo <- geoscales::geoscale_leaftable(topia$geoscales[[1]])
  for (nm in names(topia$geoscales)) {
    x <- geoscales::geoscale_geometry(topia$geoscales[[nm]], "province")
    reg <- as.character(x$province)
    nbl <- setNames(lapply(sf::st_touches(x), function(i) reg[i]), reg)
    # an offshore region touches nothing and joins its nearest neighbour
    # across the sea -- one explicit link, not a distance tolerance (a
    # tolerance wide enough to bridge the gap on `squares` also links every
    # pair one cell apart)
    d <- sf::st_distance(x)
    units(d) <- NULL
    for (i in which(lengths(nbl) == 0)) {
      v <- d[i, ]; v[i] <- Inf; j <- which.min(v)
      nbl[[reg[i]]] <- c(nbl[[reg[i]]], reg[j])
      nbl[[reg[j]]] <- c(nbl[[reg[j]]], reg[i])
    }
    for (z in unique(geo$zone)) {
      m <- geo$province[geo$zone == z]
      seen <- m[1]; fr <- m[1]
      while (length(fr)) {
        nx <- setdiff(intersect(unlist(nbl[fr]), m), seen)
        seen <- c(seen, nx); fr <- nx
      }
      expect_setequal(seen, m)
    }
  }
})

test_that("topia reaches its data the way an INSTALL does", {
  skip_if_no_geoscales()
  # `topia` is LazyData: under load_all() it sits in the namespace, but in an
  # installed package it is in the lazy-load database instead. Reading it with
  # get(..., asNamespace()) therefore worked in dev and failed only once
  # installed -- which is how it escaped into a broken vignette build. Assert
  # the accessor the installed path actually uses.
  expect_false(is.null(getExportedValue("energyRt", "topia")))
  e <- new.env(parent = emptyenv())
  utils::data("topia", package = "energyRt", envir = e)
  shipped <- get("topia", envir = e)
  expect_setequal(names(shipped),
                  c("geoscales", "links", "weather", "demand", "stock",
                    "grades", "modules"))
  # the 0.91 break: no second copy of the geometry anywhere in the dataset
  expect_false(any(c("map", "geo") %in% names(shipped)))
  expect_null(shipped$modules$maps)
  expect_s3_class(shipped$geoscales$honeycomb, "geoscales::GeoScale")
})

test_that("a shipped geoscale subsets to a model's regions", {
  skip_if_no_geoscales()
  skip_if_not_installed("sf")
  # `topia_geoscale(region =)` was removed in 0.91; subsetting is now the
  # geoscales verb, which keeps the geometry and the `area` weight
  full <- topia$geoscales$honeycomb
  # a subset that spans two zones: the whole of Z2 plus one province of Z5
  gs <- geoscales::filter_geoscale(full, "province", c("R02", "R03", "R11"))
  expect_setequal(geoscales::geoscale_regions(gs, "province"), c("R02", "R03", "R11"))
  expect_setequal(geoscales::geoscale_regions(gs, "zone"), c("Z2", "Z5"))
  expect_equal(geoscales::geoscale_weights(gs), "area")
  expect_equal(nrow(geoscales::geoscale_geometry(gs, "province")), 3L)

  gsw <- geoscales::filter_geoscale(full, "province", c("R02", "R03"))
  expect_equal(geoscales::geoscale_regions(gsw, "zone"), "Z2")
  expect_error(geoscales::filter_geoscale(full, "province", "R99"))
})

test_that("gg_map delegates drawing to geoscales::gg_geoscale", {
  skip_if_no_geoscales()
  skip_if_not_installed("sf")
  skip_if_not_installed("ggplot2")
  skip_if_no_solver()
  # energyRt decides WHAT to draw (variable, netting, level); geoscales draws
  # it. This pins the handover: the plot must carry the viridis scale, the
  # titles energyRt composes, and no legend key -- the same output as when
  # gg_map built the ggplot itself.

  regs <- c("R02", "R03")
  mod <- setGeoscale(vt_model(name = "gm", regions = regs),
                     geoscales::filter_geoscale(topia$geoscales$honeycomb,
                                                "province", regs))
  sol <- vt_solve(vt_interp(mod, "gm"))

  p <- gg_map(sol, "capacity")
  expect_s3_class(p, "ggplot")
  geoms <- vapply(p$layers, function(l) class(l$geom)[1], character(1))
  expect_true("GeomSf" %in% geoms)
  expect_equal(p$labels$title, "capacity")
  expect_null(p$labels$subtitle)
  # the legend names the quantity mapped and its unit, not the level drawn
  expect_equal(p$labels$fill, .mix_axis_label(sol, "capacity", "ELC"))
  expect_match(p$labels$fill, "^capacity")
  expect_true(inherits(p$scales$get_scales("fill")$name, "waiver"))
  # viridis, not ggplot's default blue gradient
  fills <- ggplot2::ggplot_build(p)$data[[1]]$fill
  expect_true(any(grepl("^#", fills)))
  expect_false(any(fills == "#132B43"))

  # a coarser level aggregates first and yields one polygon per zone
  pz <- gg_map(sol, "capacity", level = "zone")
  expect_null(pz$labels$subtitle)
  expect_equal(pz$labels$fill, p$labels$fill)
  expect_equal(nrow(ggplot2::ggplot_build(pz)$data[[1]]), 1L)
})

test_that("gg_trade_map keeps working on a CRS-less map", {
  skip_if_no_geoscales()
  skip_if_not_installed("sf")
  skip_if_not_installed("ggplot2")
  trd <- newTrade("TRD", commodity = "ELC",
                  routes = data.frame(src = c("R01", "R03"),
                                      dst = c("R03", "R06")))
  # a plain `sf` straight out of the geoscale: no `x`/`y` columns, so this
  # also pins that gg_trade_map() derives the label anchors itself
  m <- geoscales::geoscale_geometry(topia$geoscales$honeycomb, "province")
  expect_false(any(c("x", "y") %in% names(m)))
  p <- gg_trade_map(trd, map = m)
  geoms <- vapply(p$layers, function(l) class(l$geom)[1], character(1))
  # no CRS -> the plain cartesian layers are correct and are kept
  expect_true("GeomSegment" %in% geoms)
})

test_that("gg_trade_map draws sf layers when the map has a CRS", {
  skip_if_no_geoscales()
  skip_if_not_installed("sf")
  skip_if_not_installed("ggplot2")
  trd <- newTrade("TRD", commodity = "ELC",
                  routes = data.frame(src = c("R01", "R03"),
                                      dst = c("R03", "R06")))
  m <- geoscales::geoscale_geometry(topia$geoscales$honeycomb, "province")
  sf::st_crs(m) <- 4326
  p <- gg_trade_map(trd, map = m)
  geoms <- vapply(p$layers, function(l) class(l$geom)[1], character(1))
  # `geom_sf()` installs a coord_sf that would leave geom_segment behind
  expect_false("GeomSegment" %in% geoms)
  expect_false("GeomPoint" %in% geoms)
})

test_that("gg_trade_map accepts a Geoscale and a coarser level", {
  skip_if_no_geoscales()
  skip_if_not_installed("sf")
  skip_if_not_installed("ggplot2")
  gs <- topia$geoscales$honeycomb
  trd <- newTrade("TRD", commodity = "ELC",
                  routes = data.frame(src = c("R02", "R05"),
                                      dst = c("R03", "R12")))
  expect_s3_class(gg_trade_map(trd, map = gs), "ggplot")

  # R02->R03 is inside Z2 and drops out; R05->R12 crosses Z3 -> Z5
  p <- gg_trade_map(trd, map = gs, level = "zone")
  expect_s3_class(p, "ggplot")

  only_internal <- newTrade("TRD2", commodity = "ELC",
                            routes = data.frame(src = "R02", dst = "R03"))
  expect_output(gg_trade_map(only_internal, map = gs, level = "zone"),
                 "cross a boundary")
})

test_that("gg_trade_map draws the network diagram when there is no geometry", {
  trd <- newTrade("TRD", commodity = "ELC",
                  routes = data.frame(src = "R1", dst = "R2"))
  # without a map the network diagram is drawn
  out <- utils::capture.output(p <- gg_trade_map(trd))
  expect_true(any(grepl("network diagram", out)))
  # this trade declares no capacity, so the diagram has nothing to draw
  expect_true(is.null(p) || inherits(p, "ggplot"))
})

test_that("routes on several geoframes are drawn on a stack of planes", {
  skip_if_not_installed("sf")
  skip_if_not_installed("geoscales")
  TR <- topia$modules$electricity$repo
  HEX <- topia$geoscales$honeycomb
  p <- gg_trade_map(TR, map = HEX)
  d <- Filter(function(z) is.data.frame(z) && "xsrc" %in% names(z),
              lapply(p$layers, function(l) l$data))
  seg <- do.call(rbind, lapply(d, function(z) z[c("level", "ysrc", "ydst")]))
  expect_setequal(as.character(unique(seg$level)), c("province", "zone"))
  # the planes do not share a height: the zone routes sit above the others
  rng <- tapply(c(seg$ysrc, seg$ydst), rep(as.character(seg$level), 2), range)
  expect_gt(rng$zone[1], rng$province[2])
  flat <- gg_trade_map(TR, map = HEX, view = "flat")
  expect_false(identical(length(flat$layers), length(p$layers)))
})

test_that("routes of several commodities are coloured by commodity", {
  skip_if_not_installed("sf")
  skip_if_not_installed("geoscales")
  TR <- topia$modules$electricity$repo
  HEX <- topia$geoscales$honeycomb
  legend <- function(p) {
    ggplot2::ggplot_build(p)$plot$scales$get_scales("colour")
  }
  for (view in c("stack", "flat")) {
    p <- gg_trade_map(TR, map = HEX, view = view)
    expect_identical(legend(p)$name, "commodity")
    expect_setequal(legend(p)$get_limits(), c("ELC", "COA", "GAS"))
  }
  # one commodity on one geoframe has one colour and no legend
  expect_null(legend(gg_trade_map(TR, map = HEX, comm = "ELC")))
  # a pair of regions with two commodities is one arrow named by both
  two <- lapply(c("ELC", "GAS"), function(k) newTrade(paste0("T_", k),
    commodity = k, routes = data.frame(src = "R02", dst = "R03")))
  two <- c(two, newTrade("T_COA", commodity = "COA",
    routes = data.frame(src = "R04", dst = "R05")))
  p <- gg_trade_map(two, map = HEX)
  expect_setequal(legend(p)$get_limits(), c("ELC, GAS", "COA"))
  skip_if_not_installed("energypal")
  colours <- function(...) {
    legend(gg_trade_map(TR, map = HEX, ...))$map(c("ELC", "COA", "GAS"))
  }
  expect_length(unique(colours()), 3L)
  expect_false(anyNA(colours()))
  expect_identical(colours(), colours(palette = "epa_generation"))
  # electricity, which that palette does not have, as in "carriers"
  expect_identical(colours()[1], colours(palette = "carriers")[1])
  expect_false(identical(colours(), colours(palette = FALSE)))
})
