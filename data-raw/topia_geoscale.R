# topia$geoscales + per-layout region codes ##################################
#
# TOPIA's hierarchy is `nation TOPIA -> zone {Z1..Z5} -> province`, with
# twelve regions coded `R01`-`R12`, one to four to a zone.
#
# THE POINT OF THE CODES. Every zone is a compact group of touching
# neighbours on every layout, never a slice of the map. The four layouts are
# different pictures of the same model and they draw the regions in different
# places, so each one carries its own assignment of the twelve codes to its
# twelve polygons -- chosen so the zones come out contiguous there. The model
# never sees the difference: it knows only the codes, and `R01` is in `NW`
# whichever layout you draw it on.
#
# `R01` is the remote region. It is north-west on all four layouts, detached on
# `squares` and `island`, and it carries no transmission at all, so its
# endowment has to balance locally in every hour.
#
# The assignment is NOT chosen here. It arrives with the polygons in
# `data-raw/topia_geom12.rds` (`region`, `cell`, `zone`), which is the frozen
# twelve-region geometry. This replaces the eleven-region arrangement with
# zone-prefixed codes
# (`W1`-`W2`, `C1`-`C6`, `E1`-`E3`) and, before that, zones that were slices
# of the number line and contiguous on no layout at all.
#
# NAMES. The codes `R01`-`R12` are the identifiers; the long names are labels
# only, kept in the geoscale's label table for `province` (zones and the
# nation have none), each naming the endowment the region carries in `topia_modules.R` (or
# is meant to carry, for geothermal and offshore wind; biomass is carried).
#
# WHAT THIS FILE SHIPS. One `geoscales::GeoScale` per layout, in
# `topia$geoscales`. Each carries the hierarchy AND that layout's polygons, so
# the dataset holds exactly one copy of the geometry -- there is no separate
# `topia$map` or `topia$geo`.
#
# Run: pkgload::load_all(".") ; source("data-raw/topia_assemble.R")
#      (sourced by the assembler, after topia_maps.R, and uses the `map` list
#       that file leaves behind)

library(sf)

# -- the hierarchy ------------------------------------------------------------
# Canonical region ORDER. It is load-bearing twice over: the model kits are
# PREFIXES of it (`R3` = the first three, which is now one whole zone), and
# the reference transmission chain links consecutive pairs.
.topia_regions <- sprintf("R%02d", 1:12)

.topia_zones <- paste0("Z", 1:5)

# Zone membership is a property of the CODE, identical on every layout; the
# geometry file states it per layout and the agreement is checked below.
#
# The zones are DELIBERATELY uneven -- 1/2/3/4/2. `Z1` is the remote region on
# its own, which carries no transmission and must balance locally in every
# hour; the rest grade from the two-region sun to the four-region belt and the
# windy coastal pair. Compass names were retired with the even grouping: with
# these sizes they described nothing.
.topia_zone_of <- c(R01 = "Z1", R02 = "Z2", R03 = "Z2",
                    R04 = "Z3", R05 = "Z3", R06 = "Z3",
                    R07 = "Z4", R08 = "Z4", R09 = "Z4", R10 = "Z4",
                    R11 = "Z5", R12 = "Z5")

# Long names -- see "NAMES" above.
.topia_names <- c(
  R01 = "Geysia",    # remote island, no wire: gas and solar; the name is
                     # the INTENDED geothermal, which nothing declares yet
  R02 = "Metropia",  # the hub: peaky load, lives on imports
  R03 = "Solaria",   # best solar
  R04 = "Nuclia",    # the nuclear fleet
  R05 = "Alpinia",   # reservoir hydro and pumped storage
  R06 = "Coalia",    # largest coal fleet; its coal is railed in from Z4
  R07 = "Torrentia", # run-of-river
  R08 = "Lignia",    # the lignite basin: Z4's coal, railed to Coalia
  R09 = "Silvania",  # land-rich
  R10 = "Industria", # flattest load, standing wind; no gas fleet in Z4
  R11 = "Windia",    # onshore wind with land
  R12 = "Maritia"    # the coast's tip
)[.topia_regions]

geo <- data.frame(
  nation = "TOPIA",
  zone   = unname(.topia_zone_of[.topia_regions]),
  # The finest geoframe is `province`, NOT `region`: energyRt already uses
  # `region` for the model's own spatial dimension, and a geoscale frame of
  # the same name makes `level = "region"` read as the generic one. `province`
  # is the atom key.
  province = .topia_regions,
  stringsAsFactors = FALSE
)

# Zone names. A different register from the provinces' invented `-ia` names,
# so a legend cannot confuse the two levels, and none names a direction: the
# compass zone names were retired in v1.1 and `layout` changes the geometry,
# so a zone called "North" would be wrong on three of the four maps.
.topia_zone_names <- c(
  Z1 = "Caldera",     # the volcanic island: no wire, no domestic fuel
  Z2 = "Capital",     # the hub and its solar south; the only domestic gas
  Z3 = "Highlands",   # the nuclear fleet and the reservoirs
  Z4 = "Lowlands",    # run-of-river, land-rich, flat load; the only domestic coal
  Z5 = "Coastlands"   # the wind coast
)

geo_labels <- rbind(
  data.frame(
    geoframe = "province",
    region   = .topia_regions,
    variant  = "name",
    label    = unname(.topia_names[.topia_regions]),
    stringsAsFactors = FALSE
  ),
  data.frame(
    geoframe = "zone",
    region   = .topia_zones,
    variant  = "name",
    label    = unname(.topia_zone_names[.topia_zones]),
    stringsAsFactors = FALSE
  )
)

stopifnot(
  nrow(geo) == 12L, !anyDuplicated(geo$province), !anyNA(geo_labels$label),
  nrow(geo_labels) == 12L + length(.topia_zones),
  setequal(geo_labels$region[geo_labels$geoframe == "zone"], .topia_zones),
  !anyDuplicated(geo_labels[, c("geoframe", "region", "variant")]),
  identical(geo$province, .topia_regions),
  identical(sort(unique(geo$zone)), sort(.topia_zones)),
  identical(as.integer(table(geo$zone)[.topia_zones]), c(1L, 2L, 3L, 4L, 2L))
)

# -- the geometry agrees with the hierarchy ----------------------------------
for (nm in names(map)) {
  m <- map[[nm]]
  stopifnot(
    setequal(as.character(m$region), .topia_regions),
    identical(unname(.topia_zone_of[as.character(m$region)]),
              as.character(m$zone))
  )
}

# -- verification: every zone is ONE block on EVERY layout -------------------
# `R01` is alone in no zone, so a detached `R01` would split `NW`: it is
# joined to the nearest region for THIS check only. The check is about the
# picture being readable, not about what the model may ship, and the model
# ships no link to `R01` at all.
.sea_link <- function(x, nbl) {
  reg <- as.character(x$region)
  d <- st_distance(x); units(d) <- NULL
  for (i in which(lengths(nbl) == 0)) {
    v <- d[i, ]; v[i] <- Inf; j <- which.min(v)
    nbl[[reg[i]]] <- c(nbl[[reg[i]]], reg[j])
    nbl[[reg[j]]] <- c(nbl[[reg[j]]], reg[i])
  }
  nbl
}
.connected <- function(m, nbl) {
  if (length(m) <= 1) return(TRUE)
  seen <- m[1]; fr <- m[1]
  while (length(fr)) {
    nx <- setdiff(intersect(unlist(nbl[fr]), m), seen); seen <- c(seen, nx); fr <- nx
  }
  setequal(seen, m)
}
for (nm in names(map)) {
  x <- map[[nm]]; reg <- as.character(x$region)
  nb <- suppressMessages(suppressWarnings(
    st_relate(x, x, pattern = "F***1****")))
  nbl <- stats::setNames(lapply(nb, function(i) reg[i]), reg)
  nbl <- suppressMessages(.sea_link(x, nbl))
  split_zones <- names(which(!vapply(
    split(reg, geo$zone[match(reg, geo$province)]),
    .connected, logical(1), nbl = nbl)))
  cat(sprintf("%-10s zones: %s\n", nm,
      if (length(split_zones)) paste("SPLIT:", paste(split_zones, collapse = ", "))
      else "all contiguous"))
  stopifnot(length(split_zones) == 0L)
}

# -- the shipped objects: one Geoscale per layout ----------------------------
# The hierarchy is identical in all four; only the attached polygons differ.
# `area` is planar (the layouts carry no CRS), which is the honest measure for
# a synthetic map, so the warning is muffled rather than left to fire.
topia_geoscales <- lapply(stats::setNames(nm = names(map)), function(nm) {
  gs <- geoscales::geoscale_from_leaftable(
    geo,
    geoframes = c("nation", "zone", "province"),
    leaf = "province",
    weights = character(),
    name = paste0("topia_", nm),
    desc = paste0("TOPIA reference provinces (", nm,
                  " layout), nested nation -> zone -> province"),
    labels = geo_labels
  )
  gs <- geoscales::attach_geometry_geoscale(gs, map[[nm]][, "region"],
                                            by = "region",
                                            geoframe = "province")
  withCallingHandlers(
    gs <- geoscales::add_area_geoscale(gs, name = "area"),
    warning = function(w) {
      if (grepl("no CRS", conditionMessage(w))) invokeRestart("muffleWarning")
    }
  )
  gs
})

for (nm in names(topia_geoscales)) {
  gs <- topia_geoscales[[nm]]
  stopifnot(
    inherits(gs, "geoscales::GeoScale"),
    identical(geoscales::geoscale_geoframes(gs),
              c("nation", "zone", "province")),
    setequal(geoscales::geoscale_regions(gs, "province"), .topia_regions),
    nrow(geoscales::geoscale_geometry(gs, "zone")) == length(.topia_zones)
  )
  # every polygon is on the row of its code: compared shape by shape with the
  # layout it was attached from, which carries the codes
  chk <- geoscales::check_geometry_geoscale(gs, reference = map[[nm]],
                                            by = "region", quiet = TRUE)
  if (any(chk$status == "fail")) {
    print(chk)
    stop("topia$geoscales$", nm, ": geometry is not on the rows of its codes")
  }
}

# -- the hierarchy a MODEL is solved on --------------------------------------
# The same nation -> zone -> province table with NO geometry: `setGeoscale()`
# only needs the membership, and the kits narrow this to their own regions.
# Keeping it separate means a model carries no polygons, and the four layouts'
# maps stay the dataset's single copy of the geometry.
topia_model_geoscale <- geoscales::geoscale_from_leaftable(
  geo,
  geoframes = c("nation", "zone", "province"),
  leaf = "province",
  weights = character(),
  name = "topia",
  desc = "TOPIA hierarchy (nation -> zone -> province), no geometry",
  labels = geo_labels
)
stopifnot(
  inherits(topia_model_geoscale, "geoscales::GeoScale"),
  identical(geoscales::geoscale_geoframes(topia_model_geoscale),
            c("nation", "zone", "province"))
)

cat("topia$geoscales: ", length(topia_geoscales), " layouts x ", nrow(geo),
    " provinces in ", length(unique(geo$zone)), " zones\n", sep = "")
