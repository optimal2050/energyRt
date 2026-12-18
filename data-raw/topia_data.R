## data-raw/topia_data.R
## TOPIA's input profiles, as the dataset `topia_profiles()` serves, plus the
## calendar-agnostic base-year capacity:
##   topia_weather - one table per calendar:
##                   dataset/resource/region/cluster/wyear/timeslice/wval;
##                   `WLOAD` is the load shape, mean 1 in each weather year
##   topia_demand  - one table per calendar: dataset/region/timeslice/load
##   topia_stock   - tech/gw
##
##   "sample"     a measured hourly set on d365_h24, read from
##                topia_profiles_sample.rds. topia_profiles_sample.R writes
##                that file from sources held by the maintainer. The dataset
##                can be rebuilt anywhere, only REFRESHING the sample needs
##                them. The table of the sampled calendar d365_h24_1dps (one
##                day per season) holds the rows of the hourly table on that
##                calendar's timeslices, so it carries the same grades.
##
## The shipped tables carry region codes and timeslice labels and nothing else:
## no coordinates, no country, no calendar year, no source path. The assertions
## at the end of section 2 enforce that.
##
## Run: pkgload::load_all(".") ; source("data-raw/topia_data.R")

if (!isNamespaceLoaded("energyRt")) library(energyRt)

# ── 1. sample: the measured hourly set ───────────────────────────────────────
.sample_rds <- "data-raw/topia_profiles_sample.rds"
if (!file.exists(.sample_rds)) {
  stop("missing ", .sample_rds, ": run data-raw/topia_profiles_sample.R with ",
       "ENERGYRT_TOPIA_SAMPLE=refresh on a machine that holds the sources.",
       call. = FALSE)
}
topia_sample <- readRDS(.sample_rds)

# ── 2. the dataset on each calendar, in one table each ───────────────────────
# `cluster` names the resource grade (wind) or the mounting (solar) a series
# belongs to; a series with no grades (hydro) carries NA.
# The solar mountings carry the merra2ools array-type codes: `FL` a fixed
# tilted array, `TH` a horizontal single-axis tracker (merra2ools writes them
# lower case, `fl` / `th`; upper case here so they read like the wind grades
# beside them). The committed sample was written with the older `FIX` / `TRK`,
# so it is relabelled as it is read rather than regenerated -- refreshing it
# needs sources only the maintainer holds, and the series are unchanged.
.SOL_MOUNTING <- c(FIX = "FL", TRK = "TH")

.keep_w <- c("dataset", "calendar", "resource", "region", "cluster",
             "wyear", "timeslice", "wval")
.keep_d <- c("dataset", "calendar", "region", "timeslice", "load")
.tag <- function(x, tag) {
  x <- as.data.frame(x)
  x$dataset <- tag
  if (!"cluster" %in% names(x)) x$cluster <- NA_character_
  cl <- as.character(x$cluster)
  hit <- !is.na(cl) & cl %in% names(.SOL_MOUNTING)
  if (any(hit)) x$cluster[hit] <- unname(.SOL_MOUNTING[cl[hit]])
  x
}

# The resource grades behind the sample's series: one row per (region,
# resource, cluster) with its mean capacity factor, the cells the series is
# built from, and the cells AVAILABLE in that grade -- which is what the
# model's buildable potential is sized from.
topia_grades <- as.data.frame(topia_sample$grades)
# the grades table names the same mountings and is relabelled with them, or
# the model's cluster roster joins against labels the weather no longer uses
# and comes out empty
.gcl <- as.character(topia_grades$cluster)
.ghit <- !is.na(.gcl) & .gcl %in% names(.SOL_MOUNTING)
if (any(.ghit)) topia_grades$cluster[.ghit] <- unname(.SOL_MOUNTING[.gcl[.ghit]])

# The sampled calendar's table is the hourly one on the timeslices the sample
# keeps: a sample of d365_h24 has its timeslice names, so the rows carry over
# unchanged.
.SAMPLED <- "d365_h24_1dps"
.on_sample <- function(x, cal) {
  x <- as.data.frame(x)
  stopifnot(all(as.character(x$calendar) == cal@misc$sample_of$name))
  leaf <- as.character(cal@timeframes[[length(cal@timeframes)]])
  x <- x[as.character(x$timeslice) %in% leaf, , drop = FALSE]
  stopifnot(setequal(unique(as.character(x$timeslice)), leaf))
  x$calendar <- cal@name
  x
}
.w_full <- .tag(topia_sample$weather, "sample")[, .keep_w]
.d_full <- .tag(topia_sample$demand, "sample")[, .keep_d]
topia_weather <- rbind(.on_sample(.w_full, en_calendars[[.SAMPLED]]), .w_full)
topia_demand <- rbind(.on_sample(.d_full, en_calendars[[.SAMPLED]]), .d_full)

# 3 decimals, not 4: rounding to 4 put a floor of exactly 1e-4 on the
# capacity factors, and that floor became the smallest coefficient in the LP
# (in `eqTechAfUp` against `vTechCap`) -- four orders below the median entry,
# carrying no physical content, and widening the matrix range an interior
# point method has to work across. At 3 decimals the floor is 1e-3 and the
# ~1.5% of values below it round to zero, where they are dropped as sparse.
.is_load <- as.character(topia_weather$resource) == "WLOAD"
topia_weather$wval <- round(as.numeric(topia_weather$wval),
                            ifelse(.is_load, 4, 3))
topia_weather$wyear <- as.integer(topia_weather$wyear)
topia_demand$load <- round(as.numeric(topia_demand$load), 4)
for (.k in setdiff(.keep_w, c("wval", "wyear"))) {
  topia_weather[[.k]] <- factor(as.character(topia_weather[[.k]]))
}
for (.k in setdiff(.keep_d, "load")) {
  topia_demand[[.k]] <- factor(as.character(topia_demand[[.k]]))
}
rownames(topia_weather) <- NULL
rownames(topia_demand) <- NULL

# nothing in the shipped tables may identify a place or a date
.banned <- c("lon", "lat", "cc", "country", "date", "time", "utc", "year",
             "cell_id", "uparea_km2")
stopifnot(
  !any(.banned %in% names(topia_weather)),
  !any(.banned %in% names(topia_demand)),
  !anyNA(topia_weather$wval), !anyNA(topia_demand$load),
  max(topia_weather$wval[!.is_load]) <= 1, min(topia_weather$wval) >= 0,
  min(topia_weather$wval[.is_load]) > 0,
  min(topia_demand$load) > 0,
  !anyNA(topia_weather$wyear),
  identical(levels(topia_weather$dataset), "sample"),
  identical(levels(topia_demand$dataset), "sample"),
  setequal(levels(topia_weather$resource), c("WHYD", "WLOAD", "WSOL", "WWIN"))
)
message("topia_weather: ", nrow(topia_weather), " rows (",
        paste(levels(topia_weather$calendar), collapse = ", "), ")")
message("topia_demand:  ", nrow(topia_demand), " rows")

# One table per calendar: the `calendar` column becomes the list's names.
# `timeslice` and `region` are plain character columns.
.per_calendar <- function(x) {
  cals <- levels(x$calendar)
  lapply(stats::setNames(nm = cals), function(nm) {
    v <- x[x$calendar == nm, setdiff(names(x), "calendar"), drop = FALSE]
    for (k in intersect(names(v), c("dataset", "resource", "cluster"))) {
      v[[k]] <- droplevels(v[[k]])
    }
    v$region <- as.character(v$region)
    v$timeslice <- as.character(v$timeslice)
    rownames(v) <- NULL
    v
  })
}
topia_weather <- .per_calendar(topia_weather)
topia_demand <- .per_calendar(topia_demand)
stopifnot(
  setequal(names(topia_weather), c(.SAMPLED, "d365_h24")),
  setequal(names(topia_demand), c(.SAMPLED, "d365_h24")),
  # each table covers exactly the finest timeslices of its calendar, in both
  # the weather and the demand
  all(vapply(names(topia_weather), function(nm) {
    tf <- en_calendars[[nm]]@timeframes
    leaf <- as.character(tf[[length(tf)]])
    setequal(unique(topia_weather[[nm]]$timeslice), leaf) &&
      setequal(unique(topia_demand[[nm]]$timeslice), leaf)
  }, logical(1))),
  # the sampled table is the hourly one on its timeslices, row for row
  isTRUE(all.equal(
    topia_weather[[.SAMPLED]],
    {
      v <- topia_weather$d365_h24
      v <- v[v$timeslice %in% topia_weather[[.SAMPLED]]$timeslice, ]
      rownames(v) <- NULL
      v
    }))
)

# ── 3. base-year capacity per technology (GW, per region) ────────────────────
topia_stock <- data.frame(
  tech = c("ECOA", "EGAS", "ENUC", "EHYD", "ESOL", "EWIN"),
  gw   = c(6.0,    3.0,    2.0,    5.0,    1.0,    1.0),
  stringsAsFactors = FALSE
)

# ── 4. the build seam ────────────────────────────────────────────────────────
# data-raw/topia_modules.R builds its repositories THROUGH topia_profiles(),
# which reads the shipped dataset. Publish the tables just built so the modules
# are built from THEM and not from the copy being replaced.
# data-raw/topia_assemble.R clears this.
options(energyRt.topia_data = list(geoscales = topia_geoscales,
                                   weather = topia_weather,
                                   demand = topia_demand,
                                   stock = topia_stock))

# ── 5. Store ─────────────────────────────────────────────────────────────────
# (no use_data here: data-raw/topia_assemble.R writes the single dataset)
rm(.sample_rds, .keep_w, .keep_d, .tag, .k, .banned, .per_calendar, .is_load,
   .SAMPLED, .on_sample, .w_full, .d_full)
