# =========================================================================== #
# build_topia(): TOPIA instances cut from the shipped data files.
#
# The load-bearing test is the FIRST one. `build_topia()` authors nothing, so
# with every argument at its default it must hand back the shipped kit object
# for object -- not an equal one, the same one. That is what keeps the article
# the only place a TOPIA object is declared: if this ever needs a tolerance,
# the function has started building rather than selecting.
# =========================================================================== #

tb_kit <- function() topia$modules$electricity

# Covers the R API: build_topia()
test_that("every default is an identity, not a rebuild", {
  expect_identical(build_topia(quiet = TRUE), tb_kit())
})

test_that("the kit shape is the dataset's own, so the two interchange", {
  k <- build_topia(quiet = TRUE)
  expect_identical(names(k), names(tb_kit()))
  expect_identical(names(k)[1:5],
                   c("regions", "groups", "calendar", "repo", "geoscale"))
  expect_s4_class(k$repo, "repository")
})

# Covers the R API: build_topia(regions=)
test_that("a zone code expands to the provinces beneath it", {
  skip_if_not_installed("geoscales")
  z <- build_topia("Z3", quiet = TRUE)
  expect_equal(z$regions, c("R04", "R05", "R06"))

  # the nation is a code too, and reaches everything
  expect_equal(build_topia("TOPIA", quiet = TRUE)$regions, tb_kit()$regions)

  # a count takes the first n in CANONICAL order, and so does an out-of-order
  # request -- the model's order is a property of the model, not of the asking
  expect_equal(build_topia(3, quiet = TRUE)$regions, c("R01", "R02", "R03"))
  expect_equal(build_topia(c("R03", "R02"), quiet = TRUE)$regions,
               c("R02", "R03"))
})

# Covers the R API: build_topia(regions=), subset_model_regions()
test_that("a request that splits a zone is refused, and names the province", {
  skip_if_not_installed("geoscales")
  # `COA` and `GAS` balance at the ZONE, so two of Z3's three provinces is not
  # a smaller model, it is a model whose fuel pool has no defined size. The
  # refusal comes from subset_model_regions() and names what to add -- which
  # is why asking by zone code is the shorter road.
  expect_error(build_topia(c("R04", "R05"), quiet = TRUE),
               "splits region group")
  expect_error(build_topia(c("R04", "R05"), quiet = TRUE), "R06")
  expect_no_error(build_topia("Z3", quiet = TRUE))
})

test_that("a code at no geoframe is refused, and the message lists them", {
  skip_if_not_installed("geoscales")
  expect_error(build_topia("R99", quiet = TRUE), "not a code at any geoframe")
  expect_error(build_topia("R99", quiet = TRUE), "Z1/Z2/Z3")
  expect_error(build_topia(99, quiet = TRUE), "between 1 and 12")
})

# Covers the R API: build_topia(regions=), subset_model_regions()
test_that("a subset drops the objects that left with its provinces", {
  skip_if_not_installed("geoscales")
  full <- length(getObject(tb_kit()$repo))
  one <- build_topia("R01", quiet = TRUE)
  three <- build_topia("Z3", quiet = TRUE)

  expect_lt(length(getObject(one$repo)), length(getObject(three$repo)))
  expect_lt(length(getObject(three$repo)), full)

  # `R01` carries no transmission on any layout, so the island keeps no
  # corridor at all while the three-province zone keeps its internal ones
  trades <- function(k) Filter(function(o) methods::is(o, "trade"),
                               getObject(k$repo))
  expect_length(trades(one), 0L)
  expect_gt(length(trades(three)), 0L)
})

# Covers the R API: build_topia(levers=)
test_that("the levers that carry a shape are narrowed with the model", {
  skip_if_not_installed("geoscales")
  k <- tb_kit()
  n_all <- length(k$regions)
  z <- build_topia("Z3", quiet = TRUE)

  # GREEN_H2 names every (region, year, timeslice): the rows of a dropped
  # province would reference a region the model no longer declares
  expect_setequal(unique(as.character(z$GREEN_H2@for.each$region)), z$regions)
  expect_equal(nrow(z$GREEN_H2@for.each),
               nrow(k$GREEN_H2@for.each) * length(z$regions) / n_all)

  # CO2_CAP is a per-province allowance times the province count, so it
  # rescales by the count kept -- left alone it would be four times the
  # emissions it is meant to bind, and would simply never bind
  expect_equal(z$CO2_CAP@rhs$rhs,
               k$CO2_CAP@rhs$rhs * length(z$regions) / n_all)

  # these two have no province dimension and must come back untouched
  expect_identical(z$CT_CO2, k$CT_CO2)
  expect_identical(z$EARLY_RET, k$EARLY_RET)
})

test_that("levers are chosen by name, or dropped", {
  k <- build_topia(levers = c("CT_CO2", "CO2_CAP"), quiet = TRUE)
  # named in the dataset's order, whatever order they were asked in
  expect_identical(names(k), c("regions", "groups", "calendar", "repo",
                               "geoscale", "CO2_CAP", "CT_CO2"))
  expect_identical(names(build_topia(levers = FALSE, quiet = TRUE)),
                   c("regions", "groups", "calendar", "repo", "geoscale"))
  expect_error(build_topia(levers = "NO_SUCH", quiet = TRUE), "unknown lever")
})

# Covers the R API: build_topia(as=)
test_that("`as` returns the three shapes, and the model carries its geoscale", {
  skip_if_not_installed("geoscales")
  expect_s4_class(build_topia(as = "repository", quiet = TRUE), "repository")
  m <- build_topia("Z3", as = "model", quiet = TRUE)
  expect_identical(m@name, "TOPIA")
  m4 <- subset_model_regions(build_topia(as = "model", quiet = TRUE),
                             region = "Z4", name = "TOPIA_Z4", verbose = FALSE)
  expect_identical(m4@name, "TOPIA_Z4")
  expect_identical(build_topia("Z3", as = "model", quiet = TRUE,
                               name = "TOPIA_Z3")@name, "TOPIA_Z3")
  expect_s4_class(m, "model")
  expect_equal(as.character(m@config@region), c("R04", "R05", "R06"))
  expect_true(is_geoscale(m@config@geoscale))
  expect_equal(geoscales::geoscale_geoframes(m@config@geoscale, finest = TRUE),
               "province")
})

# Covers the R API: build_topia(layout=)
test_that("a layout changes the picture, not the model", {
  skip_if_not_installed("geoscales")
  # the corridor network is frozen in data-raw/topia_links.R and is the same
  # on all four layouts, so the repository must not move with the drawing
  a <- build_topia(layout = "squares", quiet = TRUE)
  b <- build_topia(layout = "continent", quiet = TRUE)
  expect_identical(names(getObject(a$repo)), names(getObject(b$repo)))
  expect_false(identical(a$geoscale, b$geoscale))
  expect_error(build_topia(layout = "nope", quiet = TRUE), "unknown layout")
})

# Covers the R API: build_topia(preset=)
test_that("a preset expands to arguments and cannot contradict them", {
  skip_if_not_installed("geoscales")
  expect_equal(build_topia(preset = "island", quiet = TRUE)$regions, "R01")
  expect_equal(build_topia(preset = "zone", quiet = TRUE)$regions,
               c("R04", "R05", "R06"))
  expect_identical(build_topia(preset = "full", quiet = TRUE), tb_kit())
  expect_error(build_topia("R01", preset = "zone", quiet = TRUE),
               "not both")
  expect_error(build_topia(preset = "nope", quiet = TRUE), "unknown preset")
})

test_that("an argument that is not built yet is refused, not ignored", {
  # The whole point: a case asking for one of these must fail rather than come
  # back shaped like the default and silently wrong.
  for (call in list(
    # `clusters = FALSE` is built now; a cluster COUNT per family is not
    function() build_topia(clusters = list(WWIN = 2), quiet = TRUE),
    function() build_topia(demand = 2, quiet = TRUE),
    function() build_topia(level = "zone", quiet = TRUE))) {
    expect_error(call(), "is not built yet")
  }
})

# Covers the R API: build_topia(weather=), build_topia(demand=)
test_that("the series can be replaced by name or by frame", {
  skip_if_not_installed("geoscales")
  kit <- tb_kit()
  # The shipped measured set is what the model already holds, so naming it
  # round-trips: the same series come back and the annual energy is unchanged.
  k <- build_topia(weather = "sample", demand = "sample", quiet = TRUE)
  o1 <- getObject(k$repo)
  o0 <- getObject(kit$repo)
  expect_equal(o1$WSOL@weather$wval, o0$WSOL@weather$wval)
  # the level of the demand table times the hours of its shape
  ann <- function(o) {
    d <- o$DEM_ELC@demand
    s <- o$WLOAD@weather
    h <- tapply(s$wval, as.character(s$region), sum)
    as.numeric(d$demand * h[as.character(d$region)])
  }
  expect_equal(ann(o1), ann(o0), tolerance = 1e-5)

  # A name that is not a shipped set is refused naming the one that is,
  # rather than silently leaving the shipped series in place. The generated
  # set is no longer shipped: `topia_simulate()` makes it.
  expect_error(build_topia(weather = "simulated", quiet = TRUE),
               "TOPIA ships \"sample\"", fixed = TRUE)
  expect_error(build_topia(weather = "nope", quiet = TRUE), "sample")
  expect_no_error(build_topia(weather = "sample", quiet = TRUE))

  # A frame whose timeslices are not the model's is refused naming the model's.
  bad <- topia_profiles(kit$regions, calendar = "d365_h24")$demand
  bad$timeslice <- "WIN_h01"
  expect_error(build_topia(demand = bad, quiet = TRUE), "d365_h24")

  # A `load` column is a relative shape: it goes into the series the demand
  # multiplies in, and the table keeps the level.
  shape <- topia_profiles(kit$regions, calendar = "d365_h24")$demand
  o2 <- getObject(build_topia(demand = shape, quiet = TRUE)$repo)
  expect_equal(o2$DEM_ELC@demand, o0$DEM_ELC@demand)
  expect_equal(ann(o2), ann(o0), tolerance = 1e-5)

  # A table given in full carries its own shape, so the link is dropped.
  full <- shape
  full$demand <- full$load
  full$load <- NULL
  o3 <- getObject(build_topia(demand = full, quiet = TRUE)$repo)
  expect_equal(nrow(o3$DEM_ELC@weather), 0L)
  expect_equal(nrow(o3$DEM_ELC@demand), nrow(full))

  # A weather frame that covers none of a technology's declared grades is
  # refused: a clustered technology left with no weather row runs unbounded.
  flat <- topia_profiles(kit$regions, calendar = "d365_h24")$weather
  flat$cluster <- NA_character_
  expect_error(build_topia(weather = flat, quiet = TRUE), "clusters = FALSE")
})

test_that("quiet is quiet, and the default reports what it built", {
  skip_if_not_installed("geoscales")
  expect_silent(build_topia("Z3", quiet = TRUE))
  expect_output(build_topia(quiet = FALSE, verbose = TRUE),
                 "build_topia: the shipped model\n  regions    12 of 12")
  expect_silent(build_topia("Z3", verbose = FALSE))
  expect_output(build_topia(preset = "tiny", verbose = TRUE),
                 "calendar   d365_h24_1dps, 96 of 8760 timeslices")
})

# --------------------------------------------------------------------------- #
# Process selection and the dependency closure.
# --------------------------------------------------------------------------- #

tb_names <- function(k) names(getObject(k$repo))

# Covers the R API: build_topia(techs=)
test_that("dropping a burner takes its whole fuel chain with it", {
  k <- build_topia(techs = "-ECOA", quiet = TRUE)
  n <- tb_names(k)
  # nothing burns coal any more, so the fuel, both sources and both corridors
  # go -- this is the closure, and doing it by hand is where a kit ends up
  # with a supply feeding nothing
  expect_false(any(c("ECOA", "COA", "SUP_COA", "IMP_COA",
                     "TBD_COA_Z4_Z3", "TBD_COA_Z4_Z5") %in% n))
  # gas is untouched, and so is its corridor
  expect_true(all(c("EGAS", "GAS", "SUP_GAS", "IMP_GAS",
                    "TBD_GAS_Z2_Z3") %in% n))
})

test_that("an aux commodity is a consumer, so land follows its plants", {
  # `LANDS` is named in `@aux`/`@aeff` as `acomm`, not as an input `comm`.
  # Read only `comm` and solar looks like it consumes nothing, the land pool
  # looks unused, and it is dropped out from under the plant that needs it.
  with_sol <- build_topia(techs = "ESOL", quiet = TRUE)
  expect_true(all(c("ESOL", "LANDS", "RES_LANDS") %in% tb_names(with_sol)))

  no_sol <- build_topia(techs = "-ESOL", quiet = TRUE)
  expect_false(any(c("ESOL", "LANDS", "RES_LANDS") %in% tb_names(no_sol)))
  # wind keeps its own pool
  expect_true(all(c("EWIN", "LANDW", "RES_LANDW") %in% tb_names(no_sol)))
})

test_that("a store and a corridor do not keep their own commodity alive", {
  # Both sit on BOTH ends of one commodity -- `STG_H2` takes H2 in and puts
  # H2 out, a coal corridor carries COA either way -- so counting them as
  # consumers or producers lets a commodity hold itself up after its last
  # real user is gone.
  k <- build_topia(techs = "-H2PEM", quiet = TRUE)
  expect_false(any(c("H2PEM", "H2", "STG_H2", "EXP_H2") %in% tb_names(k)))
  # the electricity store survives: ELC has real producers and a real consumer
  expect_true("STG_ELC" %in% tb_names(k))
})

test_that("CO2 is reachable only as an emission, and must survive", {
  # Nothing takes CO2 in or puts it out: it is declared on `COA` and `GAS` as
  # `@emis`. Judged on flows alone it looks orphaned, and dropping it takes
  # the carbon cap and the tax with it.
  k <- build_topia(techs = "-ECOA", quiet = TRUE)
  expect_true("CO2" %in% tb_names(k))
  expect_true(all(c("CO2_CAP", "CT_CO2") %in% names(k)))

  # with nothing burning at all there is no CO2, and the levers go too
  v <- build_topia(techs = "vre", quiet = TRUE)
  expect_false("CO2" %in% tb_names(v))
  expect_false(any(c("CO2_CAP", "CT_CO2") %in% names(v)))
})

# Covers the R API: build_topia(modules=)
test_that("modules use the article's own nine groups", {
  k <- build_topia(quiet = TRUE)
  expect_setequal(names(k$groups),
                  c("commodities", "supply", "weather", "generators",
                    "storage", "hydrogen", "transmission", "fuel_trade",
                    "demand"))
  # the groups partition the repository: every object in exactly one
  g <- unlist(k$groups, use.names = FALSE)
  expect_setequal(g, tb_names(k))
  expect_equal(anyDuplicated(g), 0L)

  h <- build_topia(modules = "-hydrogen", quiet = TRUE)
  expect_false(any(c("H2PEM", "STG_H2", "EXP_H2", "H2") %in% tb_names(h)))
  expect_true("STG_ELC" %in% tb_names(h))
})

test_that("a keyword is derived from the objects, not from a list", {
  vre <- build_topia(techs = "vre", quiet = TRUE)
  th <- build_topia(techs = "thermal", quiet = TRUE)
  tech_of <- function(k) names(Filter(function(o) methods::is(o, "technology"),
                                      getObject(k$repo)))
  # a VRE plant is one that declares a weather series
  expect_setequal(tech_of(vre), c("ESOL", "EWIN", "EHYD"))
  # a thermal one is one that burns its input
  expect_setequal(tech_of(th), c("ECOA", "EGAS", "EBIO"))
})

test_that("a lever naming a process that is gone goes with it", {
  # `EARLY_RET` caps ECOA and EGAS by name; `GREEN_H2` sums over H2PEM, ESOL,
  # EWIN and EHYD. Left in place they reference a process the model does not
  # declare, and the model is refused before it is ever interpolated.
  expect_false("EARLY_RET" %in% names(build_topia(techs = "-ECOA",
                                                  quiet = TRUE)))
  expect_false("GREEN_H2" %in% names(build_topia(techs = "-H2PEM",
                                                 quiet = TRUE)))
  expect_true(all(c("EARLY_RET", "GREEN_H2") %in%
                    names(build_topia(quiet = TRUE))))
})

test_that("no kept process is left naming an object that is gone", {
  for (sel in list(list(techs = "-ECOA"), list(techs = c("EGAS", "ESOL")),
                   list(techs = "vre"), list(modules = "-hydrogen"))) {
    k <- do.call(build_topia, c(sel, list(quiet = TRUE)))
    ob <- getObject(k$repo)
    n <- names(ob)
    # every weather series a kept process names is still there
    wref <- unique(unlist(lapply(ob, energyRt:::.tb_wrefs), use.names = FALSE))
    expect_true(all(wref %in% n),
                label = paste(names(sel), sel, collapse = " "))
    # and every commodity it touches
    cm <- unique(unlist(lapply(
      Filter(function(o) !methods::is(o, "commodity") &&
                         !methods::is(o, "weather"), ob),
      energyRt:::.tb_touches), use.names = FALSE))
    expect_true(all(cm %in% n), label = paste(names(sel), sel, collapse = " "))
  }
})

test_that("a selection is all keeps or all drops, and names are checked", {
  expect_error(build_topia(techs = c("EGAS", "-ECOA"), quiet = TRUE),
               "not both")
  expect_error(build_topia(techs = "NOPE", quiet = TRUE), "unknown keyword")
  expect_error(build_topia(modules = "-nope", quiet = TRUE), "unknown modules")
})

test_that("process selection composes with a region subset", {
  skip_if_not_installed("geoscales")
  k <- build_topia("R01", techs = c("EGAS", "ESOL"), quiet = TRUE)
  expect_equal(k$regions, "R01")
  n <- tb_names(k)
  expect_setequal(
    names(Filter(function(o) methods::is(o, "technology"), getObject(k$repo))),
    c("EGAS", "ESOL"))
  # the island has no wire on any layout, and no coal is burned here
  expect_false(any(grepl("^TBD_", n)))
  expect_false("COA" %in% n)
})

# --------------------------------------------------------------------------- #
# Time: re-keying the series and the demand curve onto a cheaper calendar.
# --------------------------------------------------------------------------- #

tb_annual <- function(k) {
  d <- getObject(k$repo)$DEM_ELC@demand
  s <- getObject(k$repo)$WLOAD@weather
  cal <- topia$modules$calendars[[k$calendar]] %||% en_calendars[[k$calendar]]
  w <- as.data.frame(cal@timeslice_share)
  wt <- stats::setNames(w$weight, as.character(w$timeslice))
  h <- tapply(s$wval * wt[as.character(s$timeslice)], as.character(s$region),
              sum)
  sum(d$demand * h[as.character(d$region)])
}

# Covers the R API: build_topia(calendar=)
test_that("a sample of the hourly year keeps the annual energy", {
  full <- build_topia(quiet = TRUE)
  for (nm in c("d365_h24_1dpm", "d365_h24_1dps")) {
    k <- build_topia(calendar = nm, quiet = TRUE)
    expect_equal(k$calendar, nm)
    # fewer rows...
    expect_lt(nrow(getObject(k$repo)$WLOAD@weather),
              nrow(getObject(full$repo)$WLOAD@weather))
    # ...but the same year. A sample is a cheaper VIEW of the year, not a
    # smaller year: two cases are only comparable if the demand they must
    # meet is the same.
    expect_equal(tb_annual(k), tb_annual(full), tolerance = 1e-8)
  }
})

test_that("the measured grades survive a sample", {
  k <- build_topia(calendar = "d365_h24_1dps", quiet = TRUE)
  ob <- getObject(k$repo)
  expect_setequal(unique(ob$WSOL@weather$cluster), c("01", "02"))
  expect_setequal(unique(ob$WWIN@weather$cluster), c("01", "02", "03"))
  expect_gt(nrow(ob$WHYD@weather), 0L)
})

test_that("a calendar that is not a sample is refused, and says why", {
  # `s4_h24` carries its OWN timeslice names and no series, so every
  # clustered technology would lose its weather rows and run unbounded. That
  # is the whole reason this is a refusal and not a warning.
  expect_error(build_topia(calendar = "s4_h24", quiet = TRUE),
               "not a sample")
  expect_error(build_topia(calendar = "m12_h24", quiet = TRUE),
               "not a sample")
  expect_error(build_topia(calendar = "nope", quiet = TRUE),
               "unknown calendar")
  # the per-milestone form points at the verb that does it
  expect_error(build_topia(calendar = list(default = "d365_h24"),
                           quiet = TRUE), "setCalendar")
})

test_that("a horizon is taken by name or object", {
  k <- build_topia(horizon = "BY2025", as = "model", quiet = TRUE)
  expect_s4_class(k, "model")
  expect_error(build_topia(horizon = "nope", quiet = TRUE), "unknown horizon")
})

# Covers the R API: build_topia(preset=)
test_that("preset tiny is small enough to be worth having", {
  skip_if_not_installed("geoscales")
  k <- build_topia(preset = "tiny", quiet = TRUE)
  expect_equal(k$regions, "R01")
  expect_equal(k$calendar, "d365_h24_1dps")
  expect_lt(length(getObject(k$repo)), 15L)
  # a preset cannot contradict an argument it sets
  expect_error(build_topia(preset = "tiny", techs = "ECOA", quiet = TRUE),
               "not both")
})

test_that("a frame on another calendar than the model's is refused", {
  # the timeslice labels of the other calendar are not the model's
  other <- topia_simulate(calendar = "s4_h24")$demand
  expect_error(build_topia(demand = other, quiet = TRUE),
               "not in the model's calendar")
  # so are the rows of the sampled calendar's table alone: they leave the
  # other timeslices of the model's calendar without a value
  expect_setequal(names(topia$demand), c("d365_h24_1dps", "d365_h24"))
  # the right calendar's table goes through as an ordinary frame
  d <- topia$demand$d365_h24
  d <- d[as.character(d$dataset) == "sample", c("region", "timeslice", "load")]
  expect_no_error(build_topia(demand = d, quiet = TRUE))
})

# ---- max_vintages ---------------------------------------------------------- #
# The dimension is expensive because the hourly variables are indexed on a
# cohort's OPERATING span, not on its investment window: disjoint windows stop
# two cohorts being built in one year, not from running in the same year.

# Covers the R API: build_topia(max_vintages=)
test_that("max_vintages = 1 leaves one un-vintaged member per process", {
  skip_if_not_installed("geoscales")
  r0 <- topia$modules$electricity$repo
  vin <- c("ESOL", "EWIN", "H2PEM", "STG_ELC")
  # the shipped model: three cohorts each
  for (nm in vin) expect_equal(nrow(r0[[nm]]@vintage), 3L, info = nm)

  k <- build_topia(max_vintages = 1, quiet = TRUE)
  for (nm in vin) {
    v <- k$repo[[nm]]@vintage
    expect_equal(nrow(v), 1L, info = nm)
    # the label must be NA, not one of the three years: a single row labelled
    # "2030" still mints ESOL_VIN2030_CL01 and saves nothing
    expect_true(is.na(v$vintage[1]), info = nm)
  }
  # nothing else moved
  expect_setequal(getNames(k$repo), getNames(r0))
})

# Covers the R API: build_topia(max_vintages=)
test_that("a cap merges by the declared space rule of each column", {
  skip_if_not_installed("geoscales")
  r0 <- topia$modules$electricity$repo
  k <- build_topia(max_vintages = 1, quiet = TRUE)

  # `invcost` is weighted_mean, and no cohort of ESOL carries a fleet of its
  # own except 2015 -- so the cohorts weigh the same and it is a plain mean.
  # A capacity weight here would hand the merged cost to the 2015 cohort
  # alone and price all new solar at 650.
  i0 <- r0[["ESOL"]]@invcost
  fl <- i0$invcost[as.character(i0$cluster) == "01"]
  expect_equal(k$repo[["ESOL"]]@invcost$invcost[
    as.character(k$repo[["ESOL"]]@invcost$cluster) == "01"],
    mean(fl))
  expect_equal(nrow(k$repo[["ESOL"]]@invcost), 2L) # one per cluster

  # `capacity` is `sum`: the 2025 fleet must survive the merge exactly, or the
  # base year stops reproducing it and starts building
  stk <- function(o) sum(o@capacity$stock, na.rm = TRUE)
  for (nm in c("ESOL", "EWIN")) {
    expect_equal(stk(k$repo[[nm]]), stk(r0[[nm]]), info = nm)
  }

  # the windows are unioned, and `olife` averaged
  v0 <- r0[["ESOL"]]@vintage
  v1 <- k$repo[["ESOL"]]@vintage
  expect_equal(v1$start[1], min(v0$start))
  expect_equal(v1$end[1], max(v0$end))
  expect_equal(v1$olife[1], round(mean(v0$olife)))
})

# Covers the R API: build_topia(max_vintages=)
test_that("a cap above the count is a no-op, and NULL is the identity", {
  skip_if_not_installed("geoscales")
  expect_identical(build_topia(max_vintages = NULL, quiet = TRUE),
                   topia$modules$electricity)
  # three cohorts, capped at three or more: nothing to merge, so the shipped
  # objects come back as they are
  expect_identical(build_topia(max_vintages = 3, quiet = TRUE),
                   topia$modules$electricity)
  expect_identical(build_topia(max_vintages = 9, quiet = TRUE),
                   topia$modules$electricity)
})

# Covers the R API: build_topia(max_vintages=)
test_that("k > 1 splits the ordered vintages into contiguous blocks", {
  skip_if_not_installed("geoscales")
  k <- build_topia(max_vintages = 2, quiet = TRUE)
  v <- k$repo[["H2PEM"]]@vintage
  expect_equal(nrow(v), 2L)
  # blocks are labelled by their earliest year, and chronology is kept
  expect_equal(sort(as.character(v$vintage)), c("2030", "2050"))
  # the first block merged 2030 and 2040, so its window opens at 2030 and the
  # cost is their mean
  i0 <- topia$modules$electricity$repo[["H2PEM"]]@invcost
  got <- k$repo[["H2PEM"]]@invcost
  expect_equal(got$invcost[as.character(got$vintage) == "2030"],
               mean(i0$invcost[as.character(i0$vintage) %in%
                                 c("2030", "2040")]))
  # the block map is a pure relabelling of the vintage set
  expect_null(energyRt:::.tb_vin_map(c("2030", "2040", "2050"), 3))
  expect_equal(energyRt:::.tb_vin_map(c("2030", "2040", "2050"), 1),
               stats::setNames(rep(NA_character_, 3),
                               c("2030", "2040", "2050")))
})

# Covers the R API: build_topia(max_vintages=)
test_that("the cap is keyed per process, and a bad key is refused", {
  skip_if_not_installed("geoscales")
  k <- build_topia(max_vintages = list(EWIN = 1, all = 2), quiet = TRUE)
  expect_equal(nrow(k$repo[["EWIN"]]@vintage), 1L)   # named entry wins
  expect_equal(nrow(k$repo[["ESOL"]]@vintage), 2L)   # the blanket
  expect_error(build_topia(max_vintages = list(NOPE = 1), quiet = TRUE),
               "not a process")
  expect_error(build_topia(max_vintages = list(ECOA = 1), quiet = TRUE),
               "declares no vintages")
  expect_error(build_topia(max_vintages = 0, quiet = TRUE), "whole number")
  expect_error(build_topia(max_vintages = 1.5, quiet = TRUE), "whole number")
  expect_error(build_topia(max_vintages = list(2), quiet = TRUE), "be\n?\\s*named")
})

# Covers the R API: build_topia(max_vintages=)
test_that("a capped model interpolates and keeps the members it promises", {
  skip_if_not_installed("geoscales")
  skip_on_cran()
  mod <- build_topia(regions = "Z1", calendar = "d365_h24_1dps",
                     max_vintages = 1, as = "model", quiet = TRUE)
  scen <- suppressWarnings(interpolate_model(mod, name = "VIN1", verbose = 0))
  # no member carries a vintage suffix any more, which is where the saving is
  expect_false(any(grepl("_VIN", scen@modInp@sets$tech)))
  expect_false(any(grepl("_VIN", scen@modInp@sets$stg)))
  # the clusters are untouched by a vintage cap
  expect_true(any(grepl("_CL", scen@modInp@sets$tech)))
})

# ---- clusters = FALSE ------------------------------------------------------ #

# Covers the R API: build_topia(clusters=)
test_that("clusters = FALSE collapses the weather families and no others", {
  skip_if_not_installed("geoscales")
  r0 <- topia$modules$electricity$repo
  r1 <- build_topia(clusters = FALSE, quiet = TRUE)$repo

  # the weather-driven families: roster emptied, one member per region
  for (nm in c("LANDW", "RES_LANDW", "WWIN", "WSOL", "EWIN", "ESOL")) {
    expect_gt(nrow(r0[[nm]]@cluster), 0L, label = nm)
    expect_equal(nrow(r1[[nm]]@cluster), 0L, info = nm)
  }
  expect_equal(nrow(r1[["RES_LANDW"]]@supply), 12L)   # one per province
  expect_equal(nrow(r1[["WWIN"]]@weather), 12L * 8760L)

  # the fuel supply tiers are a cost curve, not a resource class: untouched
  for (nm in c("SUP_COA", "SUP_GAS", "SUP_BIO")) {
    expect_equal(nrow(r1[[nm]]@cluster), nrow(r0[[nm]]@cluster), info = nm)
    expect_equal(nrow(r1[[nm]]@supply), nrow(r0[[nm]]@supply), info = nm)
  }
})

# Covers the R API: build_topia(clusters=)
test_that("dropping clusters conserves the resource and the fleet", {
  skip_if_not_installed("geoscales")
  r0 <- topia$modules$electricity$repo
  r1 <- build_topia(clusters = FALSE, quiet = TRUE)$repo
  # `ava.up` is `sum`: a province keeps all of its land
  expect_equal(sum(r1[["RES_LANDW"]]@supply$ava.up, na.rm = TRUE),
               sum(r0[["RES_LANDW"]]@supply$ava.up, na.rm = TRUE))
  # `stock` is `sum`: the 2025 fleet survives
  for (nm in c("EWIN", "ESOL")) {
    expect_equal(sum(r1[[nm]]@capacity$stock, na.rm = TRUE),
                 sum(r0[[nm]]@capacity$stock, na.rm = TRUE), info = nm)
  }
})

# Covers the R API: build_topia(clusters=)
test_that("a merged series is weighted by the resource, not by grade count", {
  skip_if_not_installed("geoscales")
  r0 <- topia$modules$electricity$repo
  r1 <- build_topia(clusters = FALSE, quiet = TRUE)$repo
  ts <- "d001_h00"
  w0 <- r0[["WWIN"]]@weather
  x <- w0[as.character(w0$region) == "R01" &
            as.character(w0$timeslice) == ts, ]
  expect_gt(nrow(x), 1L)                      # R01 declares two grades
  a <- r0[["RES_LANDW"]]@supply
  a <- a[as.character(a$region) == "R01", ]
  wt <- stats::setNames(a$ava.up, as.character(a$cluster))
  wt <- wt[as.character(x$cluster)]
  w1 <- r1[["WWIN"]]@weather
  got <- w1$wval[as.character(w1$region) == "R01" &
                   as.character(w1$timeslice) == ts]
  expect_equal(length(got), 1L)
  expect_equal(got, sum(x$wval * wt) / sum(wt))
  # and NOT the plain mean of the grades, which is the easy mistake: the land
  # areas behind them are very unequal
  expect_false(isTRUE(all.equal(got, mean(x$wval))))
})

# Covers the R API: build_topia(clusters=)
test_that("the merged series does not depend on labels shared by resources", {
  ob <- getObject(topia$modules$electricity$repo)
  rename <- function(o) {
    for (sl in methods::slotNames(o)) {
      d <- methods::slot(o, sl)
      if (!is.data.frame(d) || !nrow(d) || !"cluster" %in% names(d)) next
      i <- !is.na(d$cluster)
      d$cluster <- as.character(d$cluster)
      d$cluster[i] <- paste0("S", d$cluster[i])
      methods::slot(o, sl) <- d
    }
    o
  }
  ob2 <- ob
  for (nm in c("WSOL", "ESOL")) ob2[[nm]] <- rename(ob2[[nm]])
  a <- .tb_cl_drop(ob, TRUE)
  b <- .tb_cl_drop(ob2, TRUE)
  for (nm in c("WSOL", "ESOL", "WWIN", "EWIN", "LANDW", "RES_LANDW")) {
    expect_equal(a[[nm]], b[[nm]], info = nm)
  }
})

# Covers the R API: build_topia(clusters=)
test_that("clusters = TRUE is the identity and a count is still refused", {
  skip_if_not_installed("geoscales")
  expect_identical(build_topia(clusters = TRUE, quiet = TRUE),
                   topia$modules$electricity)
  expect_error(build_topia(clusters = list(WWIN = 2), quiet = TRUE),
               "not built yet")
})

# Covers the R API: build_topia(clusters=), build_topia(max_vintages=)
test_that("both simplifications compose and the model still interpolates", {
  skip_if_not_installed("geoscales")
  skip_on_cran()
  mod <- build_topia(regions = "Z4", calendar = "d365_h24_1dps",
                     clusters = FALSE, max_vintages = 1, as = "model",
                     quiet = TRUE)
  scen <- suppressWarnings(interpolate_model(mod, name = "MIN", verbose = 0))
  # neither variant suffix survives in the member names
  expect_false(any(grepl("_VIN|_CL", scen@modInp@sets$tech)))
  # the fuel tiers do, because they are not weather clusters
  expect_true(any(grepl("_CL", scen@modInp@sets$sup)))
})

# ---- storage_duration / storage_inp2out ------------------------------------ #

# Covers the R API: build_topia(storage_duration=), build_topia(storage_inp2out=)
test_that("a storage ratio can be pinned, ranged or freed", {
  skip_if_not_installed("geoscales")
  # as shipped: both stores pin `duration` and a symmetric charger
  r0 <- topia$modules$electricity$repo
  expect_equal(r0[["STG_ELC"]]@duration$duration.fx, 4)
  expect_equal(r0[["STG_H2"]]@duration$duration.fx, 200)
  expect_equal(r0[["STG_ELC"]]@inp2out$inp2out.fx, 1)
  expect_equal(r0[["STG_H2"]]@inp2out$inp2out.fx, 1)

  # a number pins. The unit is energy per power in the MODEL's units:
  # TOPIA's cap2act is 8760, so energy is GWh and power GW and the ratio is
  # hours -- 6 is a six-hour store. A PJ model would want 6 * 0.0036.
  k <- build_topia(storage_duration = 6, quiet = TRUE)
  for (nm in c("STG_ELC", "STG_H2")) {
    d <- k$repo[[nm]]@duration
    expect_equal(nrow(d), 1L, info = nm)
    expect_equal(d$duration.fx, 6, info = nm)
    expect_true(is.na(d$duration.lo) && is.na(d$duration.up), info = nm)
  }
  # two numbers give a range
  k <- build_topia(storage_duration = c(1, 10), quiet = TRUE)
  d <- k$repo[["STG_ELC"]]@duration
  expect_equal(c(d$duration.lo, d$duration.up), c(1, 10))
  expect_true(is.na(d$duration.fx))
})

# Covers the R API: build_topia(storage_duration=)
test_that("\"free\" writes an open range, not an empty slot", {
  skip_if_not_installed("geoscales")
  # The trap: an EMPTY slot falls back to the parameter default of [1, 1],
  # which pins the ratio at one unit instead of freeing it. So "free" must
  # leave a bound behind.
  k <- build_topia(storage_duration = "free", storage_inp2out = "free",
                   quiet = TRUE)
  for (nm in c("STG_ELC", "STG_H2")) {
    d <- k$repo[[nm]]@duration
    expect_equal(nrow(d), 1L, info = nm)
    expect_true(is.na(d$duration.fx), info = nm)
    expect_equal(d$duration.lo, 0, info = nm)
    i <- k$repo[[nm]]@inp2out
    expect_equal(nrow(i), 1L, info = nm)
    expect_true(is.na(i$inp2out.fx), info = nm)
    expect_equal(i$inp2out.lo, 0, info = nm)
  }
})

# Covers the R API: build_topia(storage_duration=), build_topia(storage_inp2out=)
test_that("the storage ratios are keyed per store, and bad input is refused", {
  skip_if_not_installed("geoscales")
  k <- build_topia(storage_duration = list(STG_H2 = "free", all = 0.02),
                   quiet = TRUE)
  expect_equal(k$repo[["STG_ELC"]]@duration$duration.fx, 0.02)  # blanket
  expect_true(is.na(k$repo[["STG_H2"]]@duration$duration.fx))   # named wins
  # NULL is the identity
  expect_identical(build_topia(storage_duration = NULL,
                               storage_inp2out = NULL, quiet = TRUE),
                   topia$modules$electricity)
  expect_error(build_topia(storage_duration = -1, quiet = TRUE),
               "non-negative")
  expect_error(build_topia(storage_duration = "fixed", quiet = TRUE),
               "only word accepted")
  expect_error(build_topia(storage_duration = c(5, 1), quiet = TRUE),
               "the range is")
  expect_error(build_topia(storage_inp2out = list(NOPE = 1), quiet = TRUE),
               "is not a")
  expect_error(build_topia(storage_inp2out = list(1), quiet = TRUE),
               "must be")
})

# Covers the R API: build_topia(techs=), build_topia(storage_duration=)
test_that("the reservoir plant is selected as a plant, not as a store", {
  skip_if_not_installed("geoscales")
  hyd <- c("HYD", "RES_HYD", "WHYD", "EHYD", "STG_HYD")
  # no hydropower kept: nothing of it is left
  expect_false(any(hyd %in% tb_names(build_topia(techs = "thermal", quiet = TRUE))))
  expect_true(all(hyd %in% tb_names(build_topia(techs = "vre", quiet = TRUE))))
  # each of the two keeps the water without the other
  k <- tb_names(build_topia(techs = "-EHYD", quiet = TRUE))
  expect_equal(hyd %in% k, c(TRUE, TRUE, TRUE, FALSE, TRUE))
  k <- tb_names(build_topia(techs = "-STG_HYD", quiet = TRUE))
  expect_equal(hyd %in% k, c(TRUE, TRUE, TRUE, TRUE, FALSE))
  # a blanket ratio is for the stores; the reservoir changes by name
  k <- build_topia(storage_duration = 6, storage_inp2out = "free", quiet = TRUE)
  expect_equal(k$repo[["STG_HYD"]]@duration$duration.fx, 100)
  expect_equal(k$repo[["STG_HYD"]]@inp2out$inp2out.fx, 1)
  k <- build_topia(storage_duration = list(STG_HYD = c(50, 100)), quiet = TRUE)
  expect_equal(k$repo[["STG_HYD"]]@duration$duration.up, 100)
})

# ---- thermal_limits --------------------------------------------------------- #
#
# Covers the R API: build_topia(thermal_limits=)
test_that("thermal_limits = FALSE lifts the hourly limits of the steam plants", {
  k0 <- build_topia(quiet = TRUE)
  af0 <- lapply(c(ENUC = "ENUC", ECOA = "ECOA", EBIO = "EBIO"), function(n) k0$repo[[n]]@af)
  expect_equal(af0$ENUC$af.fx, 0.95)
  # the minimum load of coal holds in the base year only, that of the
  # solid-fuel plant and the ramps always
  expect_equal(af0$ECOA[, c("year", "af.lo", "rampup", "rampdown")],
               data.frame(year = c(2025, 2026, NA), af.lo = c(0.4, 0, NA),
                          rampup = c(NA, NA, 8), rampdown = c(NA, NA, 8)))
  expect_equal(af0$EBIO[, c("af.lo", "rampup", "rampdown")],
               data.frame(af.lo = 0.3, rampup = 6, rampdown = 6))
  k <- build_topia(thermal_limits = FALSE, quiet = TRUE)
  expect_equal(nrow(k$repo[["ECOA"]]@af), 0L)
  expect_equal(nrow(k$repo[["EBIO"]]@af), 0L)
  nuc <- k$repo[["ENUC"]]@af
  expect_equal(nuc$af.lo, 0.7)
  expect_true(is.na(nuc$af.fx))
  # the annual load-factor caps are not hourly limits: kept
  expect_identical(k$repo[["ECOA"]]@afs, k0$repo[["ECOA"]]@afs)
  expect_equal(k$repo[["EBIO"]]@afs$afs.up, 0.85)
  # nothing else is rewritten
  other <- setdiff(names(k0$repo@data), c("ENUC", "ECOA", "EBIO"))
  # (the shipped objects may predate a slot)
  now <- function(x) lapply(x, energyRt:::.upgrade_missing_slots)
  expect_identical(now(k$repo@data[other]), now(k0$repo@data[other]))
  # a plant that is dropped is skipped, and the argument is a switch
  expect_no_error(build_topia(techs = "-ECOA", thermal_limits = FALSE, quiet = TRUE))
  expect_error(build_topia(thermal_limits = "free", quiet = TRUE), "TRUE or FALSE")
})

# --------------------------------------------------------------------------- #
# Weather years: the dataset holds three, the shipped model is built on one.
# --------------------------------------------------------------------------- #

# Covers the R API: topia_profiles(wyear=), build_topia(wyear=)
test_that("the weather years of the dataset can be asked for", {
  skip_if_not_installed("geoscales")
  p1 <- topia_profiles("R01")
  expect_false("wyear" %in% names(p1$weather))
  p3 <- topia_profiles("R01", wyear = c(2019, 2022, 2025))
  expect_setequal(p3$weather$wyear, c(2019L, 2022L, 2025L))
  expect_equal(nrow(p3$weather), 3L * nrow(p1$weather))
  expect_equal(p3$weather$wval[p3$weather$wyear == 2025L], p1$weather$wval)
  expect_error(topia_profiles("R01", wyear = 2000), "2019, 2022, 2025")

  # 2025 is what the shipped objects hold
  expect_identical(build_topia(wyear = 2025, quiet = TRUE), tb_kit())

  k <- build_topia(wyear = c(2019, 2025), calendar = "d365_h24_1dps",
                   quiet = TRUE)
  expect_equal(k$wyear, c(2019L, 2025L))
  ob <- getObject(k$repo)
  for (nm in c("WSOL", "WWIN", "WHYD", "WLOAD")) {
    expect_setequal(ob[[nm]]@weather$wyear, c(2019L, 2025L))
  }
  # the load shape of each weather year carries the same annual energy
  s <- ob$WLOAD@weather
  w <- as.data.frame(en_calendars$d365_h24_1dps@timeslice_share)
  wt <- stats::setNames(w$weight, as.character(w$timeslice))
  h <- tapply(s$wval * wt[as.character(s$timeslice)],
              list(as.character(s$region), s$wyear), sum)
  expect_equal(unname(h[, "2019"]), unname(h[, "2025"]), tolerance = 1e-5)

  m <- build_topia("Z3", wyear = c(2019, 2025), calendar = "d365_h24_1dps",
                   horizon = "BY2025", as = "model", quiet = TRUE)
  expect_equal(.wyear(m@config), c(2019L, 2025L))

  # one other year takes the place of 2025
  one <- getObject(build_topia(wyear = 2019, quiet = TRUE)$repo)
  expect_false("wyear" %in% names(one$WWIN@weather)[
    colSums(!is.na(one$WWIN@weather)) > 0])
  expect_false(isTRUE(all.equal(one$WWIN@weather$wval,
                                getObject(tb_kit()$repo)$WWIN@weather$wval)))
})

# Covers the R API: build_topia(levers=)
test_that("the money lever ships as one repository and shrinks with the model", {
  skip_if_not_installed("geoscales")
  k <- build_topia(quiet = TRUE)
  expect_s4_class(k$FINANCE, "repository")
  expect_setequal(names(k$FINANCE@data), c("FIN", "SUP_FIN", "FIN_LINK"))
  full <- k$FINANCE@data$SUP_FIN@supply$ava.up
  expect_equal(full, c(3000, 1500, Inf))

  # a part of the country takes its share of the national volumes
  z <- build_topia("Z3", quiet = TRUE)
  share <- length(z$regions) / length(k$regions)
  expect_equal(z$FINANCE@data$SUP_FIN@supply$ava.up, full * share)
  expect_identical(z$FINANCE@data$FIN_LINK, k$FINANCE@data$FIN_LINK)

  expect_false("FINANCE" %in% names(build_topia(levers = "CO2_CAP",
                                                quiet = TRUE)))
})
