# =========================================================================== #
# Share, width and weight of a timeslice, and the units of a timeframe.
#
#   share   the length of one unit of the timeframe, as a fraction of the year;
#   width   how long the timeslice is on the time axis, in those units;
#   weight  how many times it repeats in the year; zero leaves it out.
#
# 1. the calendar: defaults, rules, units, the shipped calendars, upgrade;
# 2. the model takes share x width as the length of a timeslice;
# 3. a day cut into blocks of hours against the same day hour by hour;
# 4. the averaged calendar against the same numbers built by hand;
# 5. zero weight against the sample that leaves the same timeslices out;
# 6. a ramp time in hours.
#
# @covers pTimesliceShare pTimesliceWeight pYearFraction eqStorageLevel eqTechRampUp eqTechRampDown depth=X backends=glpk,julia_highs,pyomo_cbc,gams,mm_highs forks=sampled
# =========================================================================== #

cw_old <- function() {
  readRDS(testthat::test_path("fixtures", "calendars-typical-hour.rds"))
}
cw_block_form <- function() {
  readRDS(testthat::test_path("fixtures", "calendars-dayhour-form.rds"))
}

cw_averaged <- c("s4_h24", "m12_h24", "wd7_h24", "w52_h24")
cw_tt <- function(cal) as.data.frame(cal@timetable)

# --------------------------------------------------------------------------- #
# 1. The calendar
# --------------------------------------------------------------------------- #

test_that("a timetable carries share, weight and width, width 1 by default", {
  tt <- make_timetable(list(SEASON = c("WIN", "SUM"), PART = c("DAY", "NGT")))
  expect_identical(names(tt), c("ANNUAL", "SEASON", "PART", "share", "weight",
                                "width"))
  expect_equal(tt$width, rep(1, 4))
  expect_equal(tt$weight, rep(1, 4))
  cal <- newCalendar(name = "c1", timetable = tt)
  expect_identical(cal@units, list())
  # a timeframe that is not listed in `units` is its own unit
  expect_equal(cal@timetable$share, rep(0.25, 4))
  d <- as.data.frame(tt)
  d$width <- c(2, NA, 1, 1)
  d$share <- c(0.125, 0.25, 0.25, 0.25)
  cal2 <- newCalendar(name = "c2", timetable = d)
  expect_equal(cal2@timetable$width, c(2, 1, 1, 1))
  expect_equal(cal2@timeslice_share$share[cal2@timeslice_share$timeslice ==
                                            "WIN_DAY"], 0.25)
})

test_that("width is above zero; weight is not negative and not all zero", {
  tt <- as.data.frame(make_timetable(list(SEASON = c("WIN", "SUM"))))
  for (bad in list(c(0, 1), c(-1, 1), c(Inf, 1))) {
    tt$width <- bad
    expect_error(newCalendar(name = "bad", timetable = tt), "width")
  }
  tt$width <- c("a", "b")
  expect_error(newCalendar(name = "bad", timetable = tt), "numeric")
  tt$width <- c(1, 1)
  tt$weight <- c(-1, 1)
  expect_error(newCalendar(name = "bad", timetable = tt), "weight")
  tt$weight <- c(0, 0)
  expect_error(newCalendar(name = "bad", timetable = tt), "zero")
  # one timeslice left out: the year fraction is that of the rest
  tt$weight <- c(0, 2)
  z <- newCalendar(name = "z", timetable = tt)
  expect_equal(z@year_fraction, 0.5)
  expect_true(energyRt:::.calendar_has_gaps(z))
})

test_that("a timeframe listed in units holds one unit per share", {
  hrs <- sprintf("h%02d", 0:23)
  tt <- data.frame(ANNUAL = "ANNUAL", SEASON = rep(c("WIN", "SUM"), each = 24),
                   HOUR = rep(hrs, 2), share = 1 / 8760,
                   weight = rep(c(180, 185), each = 24))
  cal <- newCalendar(name = "avg", timetable = tt, year_fraction = 48 / 8760)
  # `HOUR` is in hours whether it is listed or not
  expect_identical(cal@units, list(HOUR = 1))
  expect_equal(cal@timetable$width, rep(1, 48))
  expect_false(energyRt:::.calendar_has_gaps(cal))
  # an hour that is not an hour is refused, naming the timeslice
  bad <- tt
  bad$share <- 1 / 48
  bad$weight <- NULL
  expect_error(newCalendar(name = "bad", timetable = bad),
               "timeframe `HOUR` is counted in units of 1 hour")
  expect_error(make_timetable(list(SEASON = c("WIN", "SUM"), HOUR = hrs)),
               "HOUR")
  expect_error(newCalendar(name = "bad", timetable = tt,
                           year_fraction = 48 / 8760, units = list(HOUR = 2)),
               "one hour")
  # a declared unit: quarter hours
  q <- data.frame(ANNUAL = "ANNUAL", DAY = rep(c("d1", "d2"), each = 4),
                  QH = rep(paste0("q", 1:4), 2), share = 0.25 / 8760,
                  weight = 8760 / 2)
  qc <- newCalendar(name = "qh", timetable = q, year_fraction = 2 / 8760,
                    units = c(QH = 0.25))
  expect_identical(qc@units, list(QH = 0.25))
  q$share <- 1 / 8760
  expect_error(newCalendar(name = "bad", timetable = q,
                           year_fraction = 8 / 8760, units = c(QH = 0.25)),
               "QH")
  expect_error(newCalendar(name = "bad", timetable = q,
                           year_fraction = 8 / 8760, units = c(NOPE = 1)),
               "units")
  expect_output(print(en_calendars$s4_hp3), "HOUR = 1 h")
})

test_that("the shipped calendars state the three numbers", {
  for (nm in cw_averaged) {
    tt <- cw_tt(en_calendars[[nm]])
    expect_identical(en_calendars[[nm]]@default_timeframe, "HOUR", label = nm)
    expect_equal(tt$share * 8760, rep(1, nrow(tt)), label = nm)
    expect_equal(tt$width, rep(1, nrow(tt)), label = nm)
    expect_equal(sum(tt$share * tt$width * tt$weight), 1, label = nm)
    expect_null(en_calendars[[nm]]@misc$sample_of, label = nm)
    expect_identical(en_calendars[[nm]]@units, list(HOUR = 1), label = nm)
    # the form of the calendar before the block form, with the width
    old <- cw_tt(cw_old()[[nm]])
    expect_equal(tt$weight, old$weight, label = nm)
    expect_equal(en_calendars[[nm]]@year_fraction, cw_old()[[nm]]@year_fraction,
                 label = nm)
  }
  expect_equal(sort(unique(cw_tt(en_calendars$s4_h24)$weight)), c(90, 91, 92))
  hp <- cw_tt(en_calendars$s4_hp3)
  expect_identical(en_calendars$s4_hp3@units, list(HOUR = 1))
  expect_equal(hp$share * 8760, rep(1, 12))
  # the day block is one piece: DAY, PEAK, NIGHT
  expect_identical(hp$HOUR[1:3], c("WIN_DAY", "WIN_PEAK", "WIN_NIGHT"))
  # DAY h06..h16, PEAK h17..h20, NIGHT h21..h05
  expect_equal(hp$width[1:3], c(11, 4, 9))
  expect_equal(hp$weight[1:3], rep(90, 3))
  expect_equal(sum(hp$share * hp$width * hp$weight), 1)
  for (nm in setdiff(names(en_calendars), "s4_hp3")) {
    expect_equal(cw_tt(en_calendars[[nm]])$width,
                 rep(1, nrow(en_calendars[[nm]]@timetable)), label = nm)
  }
  for (nm in c("m12", "s4", "q4", "d365", "annual")) {
    expect_identical(en_calendars[[nm]]@units, list(), label = nm)
    expect_equal(sum(cw_tt(en_calendars[[nm]])$share), 1, label = nm)
  }
  expect_identical(en_calendars$d365_h24@units, list(HOUR = 1))
})

test_that("a sample keeps share, width and units, and scales the weights", {
  cal <- en_calendars$s4_h24
  keep <- grep("^(WIN|SUM)_", cal@timeframes$HOUR, value = TRUE)
  smp <- sample_calendar(cal, keep, name = "half")
  st <- cw_tt(smp)
  expect_equal(st$share * 8760, rep(1, 48))
  expect_equal(st$width, rep(1, 48))
  expect_identical(smp@units, cal@units)
  # the days of each season, scaled to the year
  expect_equal(sum(st$share * st$width * st$weight), 1)
  expect_equal(st$weight[25] / st$weight[1], 92 / 90)
  expect_identical(smp@misc$sample_of$name, "s4_h24")
  hp <- sample_calendar(en_calendars$s4_hp3,
                        grep("^(WIN|SUM)_", en_calendars$s4_hp3@timeframes$HOUR,
                             value = TRUE), name = "hp_half")
  expect_equal(cw_tt(hp)$width, rep(c(11, 4, 9), 2))
  expect_identical(hp@units, list(HOUR = 1))
  # a repeated draw scales the weight, not the share
  hr <- en_calendars$d365_h24_1dps
  hk <- hr@timeframes$HOUR[1:48]
  rp <- sample_calendar(hr, hk, counts = stats::setNames(
    rep(c(2L, 1L), each = 24), hk), name = "rep")
  expect_equal(cw_tt(rp)$share * 8760, rep(1, 48))
  expect_equal(cw_tt(rp)$weight[1] / cw_tt(rp)$weight[25], 2)
})

test_that("upgrade: the block form becomes hours, other calendars get width and units", {
  bf <- cw_block_form()
  for (nm in cw_averaged) {
    o <- bf[[nm]]
    expect_identical(o@default_timeframe, "DAYHOUR", label = nm)
    expect_null(o@timetable[["width"]], label = nm)
    expect_output(u <- upgrade_model_calendar(o), "HOUR", label = nm)
    ut <- cw_tt(u)
    nt <- cw_tt(en_calendars[[nm]])
    expect_identical(names(u@timeframes), names(en_calendars[[nm]]@timeframes),
                     label = nm)
    expect_identical(ut$HOUR, nt$HOUR, label = nm)
    expect_equal(ut$share, nt$share, label = nm)
    expect_equal(ut$weight, nt$weight, label = nm)
    expect_equal(ut$width, nt$width, label = nm)
    expect_equal(u@year_fraction, en_calendars[[nm]]@year_fraction, label = nm)
    expect_identical(u@units, list(HOUR = 1), label = nm)
    expect_equal(as.data.frame(u@timeslice_share),
                 as.data.frame(en_calendars[[nm]]@timeslice_share), label = nm)
    expect_identical(upgrade_model_calendar(u), u, label = nm)
  }
  # any other calendar of that version: the column and the slot, nothing else
  for (nm in c("m12", "d365_h24_1dps", "s4_hp3")) {
    o <- bf[[nm]]
    expect_silent(u <- upgrade_model_calendar(o))
    expect_equal(cw_tt(u)$width, rep(1, nrow(u@timetable)), label = nm)
    expect_equal(cw_tt(u)$share, cw_tt(o)$share, label = nm)
    expect_equal(cw_tt(u)$weight, cw_tt(o)$weight, label = nm)
    expect_identical(u@default_timeframe, o@default_timeframe, label = nm)
    expect_identical(u@units,
                     if (nm == "d365_h24_1dps") list(HOUR = 1) else list(),
                     label = nm)
  }
  # the form before the block form stays as it is, apart from the column
  for (nm in cw_averaged) {
    o <- cw_old()[[nm]]
    expect_silent(u <- upgrade_model_calendar(o))
    expect_identical(u@default_timeframe, "HOUR", label = nm)
    expect_equal(cw_tt(u)$weight, cw_tt(o)$weight, label = nm)
    expect_equal(cw_tt(u)$width, rep(1, nrow(u@timetable)), label = nm)
  }
  # blocks counted in hours under a timeframe named HOURTYPE: it is HOUR
  hp <- en_calendars$s4_hp3
  ht <- cw_tt(hp)
  names(ht)[names(ht) == "HOUR"] <- "HOURTYPE"
  named <- newCalendar(name = "s4_hp3", timetable = ht,
                       year_fraction = hp@year_fraction,
                       tokens = c(SEASON = "s4", HOURTYPE = "hp3"),
                       units = list(HOURTYPE = 1))
  expect_identical(named@default_timeframe, "HOURTYPE")
  ren <- upgrade_model_calendar(named)
  expect_identical(names(ren@timeframes), c("ANNUAL", "SEASON", "HOUR"))
  expect_identical(ren@units, list(HOUR = 1))
  expect_identical(ren@tokens, hp@tokens)
  expect_equal(cw_tt(ren), cw_tt(hp))
  expect_equal(as.data.frame(ren@timeslice_share),
               as.data.frame(hp@timeslice_share))
  # a calendar built now with a timeframe named DAYHOUR is taken as it is
  toy <- newCalendar(name = "toy", timetable = make_timetable(list(
    SEASON = c("WIN", "SUM"), DAYHOUR = sprintf("h%02d", 0:23))))
  expect_identical(upgrade_model_calendar(toy), toy)
  expect_identical(toy@default_timeframe, "DAYHOUR")
})

# --------------------------------------------------------------------------- #
# Models
# --------------------------------------------------------------------------- #

# Coal plant, weather-driven solar, storage, demand; one region, one year.
# `tsl`: the timeslices of the finest timeframe `tf`; `dem` and `wv`: demand
# and solar availability on them. `loss`: the standing loss of the storage.
cw_build <- function(cal, name, dem, wv, ramp = FALSE, stgeff = 0.5) {
  tf <- cal@default_timeframe
  tsl <- cal@timeframes[[tf]]
  ecoa <- list("ECOA", input = list(comm = "COA"), output = list(comm = "ELC"),
               cap2act = 8760,
               invcost = data.frame(region = "R1", invcost = 1000),
               fixom = data.frame(region = "R1", fixom = 20),
               varom = data.frame(region = "R1", varom = 0.1),
               olife = list(olife = 30))
  # ramp times are declared in hours
  if (ramp) ecoa$af <- data.frame(rampup = 8 * 8760, rampdown = 8 * 8760)
  newModel(
    name, calendar = cal, region = "R1", discount = 0.05,
    horizon = newHorizon(2030),
    repo = newRepository(
      paste0("repo_", name),
      newCommodity("COA", timeframe = "ANNUAL"),
      newCommodity("ELC", timeframe = tf),
      newSupply("SUP_COA", commodity = "COA",
                supply = data.frame(region = "R1", cost = 0.3)),
      do.call(newTechnology, ecoa),
      newTechnology("ESOL", output = list(comm = "ELC"), cap2act = 8760,
                    weather = data.frame(weather = "WSOL", waf.up = 1),
                    af = data.frame(af.up = 1),
                    invcost = data.frame(region = "R1", invcost = 8000),
                    fixom = data.frame(region = "R1", fixom = 5),
                    olife = list(olife = 25)),
      newWeather("WSOL", timeframe = tf,
                 weather = data.frame(region = "R1", year = 2030L,
                                      timeslice = tsl, wval = wv)),
      newDemand("DEM_ELC", commodity = "ELC",
                demand = data.frame(timeslice = tsl, demand = dem)),
      newStorage("STG_ELC", commodity = "ELC",
                 invcost = list(out.invcost = 300, stg.invcost = 150),
                 duration = data.frame(duration.lo = 0.01, duration.up = 1e8),
                 capacity = data.frame(inp.cap.up = 1e6), inp2out = 1,
                 seff = data.frame(stg.eff = stgeff),
                 olife = list(olife = 15))))
}

# demand per hour and solar availability of an hour of a season
cw_hour_data <- function(tsl) {
  hr <- as.integer(substr(tsl, 6, 7))
  sea <- substr(tsl, 1, 3)
  list(
    dem = unname(round(c(WIN = 1.2, SPR = 1.0, SUM = 0.9, FAL = 1.0)[sea] *
                         (8 + 3 * (hr >= 7 & hr <= 22) +
                            2 * (hr >= 17 & hr <= 21)), 4)),
    wv = unname(round(pmax(0, sin(pi * (hr - 6) / 12)) *
                        c(WIN = 0.5, SPR = 0.8, SUM = 1.0, FAL = 0.7)[sea], 4)))
}

cw_interp <- function(mod, name, ...) {
  suppressWarnings(suppressMessages(interpolate_model(
    mod, name = name, overwrite = TRUE, verbose = FALSE,
    storage_cycle = "timeframe", ...)))
}

cw_summary <- function(scen) {
  g <- function(v, col = NULL, k = NULL) {
    x <- tryCatch(as.data.frame(get_variable(scen, v, data = TRUE)),
                  error = function(e) NULL)
    if (is.null(x) || !nrow(x)) return(NA_real_)
    if (!is.null(k)) x <- x[as.character(x[[col]]) == k, , drop = FALSE]
    x$value
  }
  c(objective = sum(g("vObjective")),
    cap_coal = sum(g("vTechCap", "tech", "ECOA")),
    cap_solar = sum(g("vTechCap", "tech", "ESOL")),
    stg_power = sum(g("vStorageOutCap")),
    stg_energy = sum(g("vStorageStgCap")),
    max_level = max(g("vStorageLevel")))
}

cw_solve <- function(scen, solver) {
  s <- suppressWarnings(suppressMessages(
    solve_scenario(scen, solver = solver, verbose = FALSE)))
  cw_summary(s)
}

# every parameter and map of two interpolated scenarios, row for row
cw_expect_same_inputs <- function(a, b, label) {
  pa <- a@modInp@parameters
  pb <- b@modInp@parameters
  expect_setequal(names(pa), names(pb))
  tab <- function(p) {
    d <- as.data.frame(get_data_slot(p))
    if (!nrow(d)) return(d)
    d[] <- lapply(d, function(x) if (is.factor(x)) as.character(x) else x)
    d <- d[do.call(order, unname(d[setdiff(names(d), "value")])), , drop = FALSE]
    rownames(d) <- NULL
    d
  }
  for (nm in intersect(names(pa), names(pb))) {
    expect_equal(tab(pa[[nm]]), tab(pb[[nm]]), tolerance = 1e-12,
                 label = paste(label, nm))
  }
}

cw_backends <- list(
  list(id = "glpk", name = "GLPK", solver = quote(solver_options$glpk),
       skip = quote(skip_if_no_solver()), args = list()),
  list(id = "julia_highs", name = "Julia/HiGHS",
       solver = quote(solver_options$julia_highs),
       skip = quote(skip_if_no_julia_highs()), args = list()),
  list(id = "pyomo_cbc", name = "Pyomo/CBC",
       solver = quote(solver_options$pyomo_cbc),
       skip = quote(skip_if_no_pyomo()), args = list()),
  # the interpolation the fork harness gives the GAMS writer
  list(id = "gams", name = "GAMS", solver = quote(solver_options$gams_gdx_cplex),
       skip = quote(skip_if_no_gams()),
       args = list(sparse = FALSE, fold = TRUE)),
  list(id = "mm_highs", name = "multimod/HiGHS",
       solver = quote(solver_options$mm_highs),
       skip = quote(skip_if_no_multimod()), args = list()))

# --------------------------------------------------------------------------- #
# 2. The model takes share x width
# --------------------------------------------------------------------------- #

cw_par <- function(scen, name) {
  d <- as.data.frame(get_data_slot(scen@modInp@parameters[[name]]))
  stats::setNames(d$value, as.character(d$timeslice))
}

test_that("an object declared at HOURTYPE on the blocks calendar is refused, naming HOUR", {
  cal <- en_calendars$s4_hp3
  mod <- cw_build(cal, "cw_lv", dem = rep(5, 12), wv = rep(0.5, 12))
  mod@data[[1]]@data$ELC@timeframe <- "HOURTYPE"
  err <- tryCatch(
    suppressWarnings(suppressMessages(interpolate_model(
      mod, name = "cw_lv", overwrite = TRUE, verbose = FALSE))),
    error = function(e) conditionMessage(e))
  expect_type(err, "character")
  expect_match(err, "HOURTYPE", fixed = TRUE)
  expect_match(err, "ANNUAL, SEASON, HOUR", fixed = TRUE)
})

test_that("blocks of hours are told from single hours by their width", {
  expect_true(energyRt:::.hour_blocks(en_calendars$s4_hp3))
  for (nm in c("s4_h24", "d365_h24", "d365_h24_1dps", "m12", "annual")) {
    expect_false(energyRt:::.hour_blocks(en_calendars[[nm]]), label = nm)
  }
  # an hourly shape is not placed on blocks
  expect_error(topia_simulate(regions = "R01", calendar = "s4_hp3"),
               "blocks of hours")
  # a block is written with a one-hour share, and the message says so
  tt <- cw_tt(en_calendars$s4_hp3)
  tt$share <- tt$share * tt$width
  tt$width <- 1
  expect_error(newCalendar(name = "bad", timetable = tt,
                           year_fraction = en_calendars$s4_hp3@year_fraction),
               "its hours in `width` and its days in `weight`")
})

test_that("pTimesliceShare is share x width, and there is no width parameter", {
  cal <- en_calendars$s4_hp3
  tt <- cw_tt(cal)
  scen <- cw_interp(cw_build(cal, "cw_sh", dem = rep(5, 12) * tt$width,
                             wv = rep(c(0.6, 0.2, 0), 4)), "cw_sh")
  sh <- cw_par(scen, "pTimesliceShare")
  expect_equal(unname(sh[tt$HOUR]), tt$share * tt$width)
  expect_equal(unname(sh[tt$HOUR]), tt$width / 8760)
  # a parent is the sum of its children, the year is 1
  expect_equal(sh[["WIN"]], 24 / 8760)
  expect_equal(sh[["ANNUAL"]], 1)
  expect_null(scen@modInp@parameters[["pTimesliceWidth"]])
  w <- as.data.frame(get_data_slot(scen@modInp@parameters$pTimesliceWeight))
  expect_equal(unique(w$value[w$timeslice == "WIN_DAY"]), 90)
  expect_equal(unique(as.data.frame(get_data_slot(
    scen@modInp@parameters$pYearFraction))$value), 96 / 8760)
})

test_that("a month as its own unit and as hours with a width write the same model", {
  own <- en_calendars$m12
  tt <- cw_tt(own)
  hrs <- tt
  hrs$width <- tt$share * 8760
  hrs$share <- 1 / 8760
  cnt <- newCalendar(name = "m12", timetable = hrs, units = list(MONTH = 1))
  expect_identical(cnt@units, list(MONTH = 1))
  expect_equal(cw_tt(cnt)$width[1:2], c(744, 672))
  expect_equal(as.data.frame(cnt@timeslice_share),
               as.data.frame(own@timeslice_share))
  dem <- 10 + seq_len(12)
  wv <- round(0.3 + 0.05 * seq_len(12), 2)
  a <- cw_interp(cw_build(own, "cw_m_own", dem, wv, ramp = TRUE), "cw_m")
  b <- cw_interp(cw_build(cnt, "cw_m_cnt", dem, wv, ramp = TRUE), "cw_m")
  cw_expect_same_inputs(a, b, "month")
  expect_equal(unname(cw_par(a, "pTimesliceShare")[tt$MONTH]), tt$share)
})

# --------------------------------------------------------------------------- #
# 3. Blocks of a day against the day hour by hour
#
# `s4_hp3` cuts the day of each season into DAY (h06..h16, 11 hours), PEAK
# (h17..h20, 4) and NIGHT (h21..h05, 9), in that order; `s4_h24` holds the
# same day as 24 hours, with the same weights. The night runs over midnight,
# and the day closes on itself in both. With the data uniform inside each
# block, no standing loss and no ramp limit, the two size the same system.
# --------------------------------------------------------------------------- #

cw_block_pair <- function() {
  hp <- en_calendars$s4_hp3
  hh <- en_calendars$s4_h24
  bt <- cw_tt(hp)
  blk <- sub("^.*_", "", bt$HOUR)
  sea <- sub("_.*$", "", bt$HOUR)
  dem_b <- unname(c(DAY = 9, PEAK = 13, NIGHT = 7)[blk] *
                    c(WIN = 1.2, SPR = 1, SUM = 0.9, FAL = 1)[sea])
  wv_b <- unname(c(DAY = 0.7, PEAK = 0.1, NIGHT = 0)[blk] *
                   c(WIN = 0.5, SPR = 0.8, SUM = 1, FAL = 0.7)[sea])
  ht <- cw_tt(hh)
  hr <- as.integer(substr(ht$HOUR, 6, 7))
  hblk <- ifelse(hr >= 6 & hr <= 16, "DAY",
                 ifelse(hr >= 17 & hr <= 20, "PEAK", "NIGHT"))
  stopifnot(identical(as.numeric(table(hblk[1:24])[c("DAY", "PEAK", "NIGHT")]),
                      bt$width[1:3]))
  i <- match(paste(ht$SEASON, hblk, sep = "_"), bt$HOUR)
  stopifnot(!anyNA(i), isTRUE(all.equal(ht$weight, bt$weight[i])))
  list(
    # the demand of a block is that of all its hours
    blocks = cw_build(hp, "cw_blk", dem = dem_b * bt$width, wv = wv_b,
                      stgeff = 1),
    hours = cw_build(hh, "cw_hrs", dem = dem_b[i], wv = wv_b[i], stgeff = 1))
}

for (.be in cw_backends) local({
  be <- .be
  test_that(paste0("blocks of a day = the day hour by hour, ", be$name), {
    eval(be$skip)
    k <- cw_block_pair()
    run <- function(mod, nm) {
      cw_solve(do.call(cw_interp, c(list(mod, paste0(nm, "_", be$id)),
                                    be$args)), eval(be$solver))
    }
    b <- run(k$blocks, "cw_blk")
    h <- run(k$hours, "cw_hrs")
    cat(sprintf("@@WIDTH case=blocks backend=%s hours=%.6f blocks=%.6f\n",
                be$id, h[["objective"]], b[["objective"]]))
    expect_true(all(is.finite(h)) && all(is.finite(b)))
    expect_gt(h[["stg_energy"]], 0)
    for (q in names(h)) {
      expect_equal(b[[q]], h[[q]], tolerance = 1e-6,
                   label = paste("blocks", be$id, q),
                   expected.label = "the hourly form")
    }
  })
})

# --------------------------------------------------------------------------- #
# 4. The averaged calendar against the same numbers built by hand
#
# `s4_h24`, and a sample of two of its seasons, against a calendar built with
# newCalendar() from the same shares and weights: an hour of 1/8760 with the
# hours it stands for in `weight`.
# --------------------------------------------------------------------------- #

cw_calendars <- function(half = FALSE) {
  averaged <- en_calendars$s4_h24
  tt <- cw_tt(cw_old()$s4_h24)
  if (half) {
    keep <- grep("^(WIN|SUM)_", tt$HOUR, value = TRUE)
    averaged <- sample_calendar(averaged, keep, name = "cw_half")
    tt <- tt[tt$HOUR %in% keep, ]
    tt$weight <- tt$weight / sum(tt$share * tt$weight)
  }
  byhand <- suppressWarnings(suppressMessages(newCalendar(
    name = if (half) "cw_byhand_half" else "cw_byhand", timetable = tt,
    year_fraction = sum(tt$share), tokens = c(SEASON = "s4", HOUR = "h24"))))
  list(byhand = byhand, averaged = averaged)
}

cw_cases <- list(
  list(id = "storage", half = FALSE, ramp = FALSE, reference = 32511.749795),
  list(id = "storage_ramp", half = FALSE, ramp = TRUE,
       reference = 45252.696739),
  list(id = "sample", half = TRUE, ramp = FALSE, reference = 33484.428277),
  list(id = "sample_ramp", half = TRUE, ramp = TRUE,
       reference = 45259.920089))

for (.case in cw_cases) for (.be in cw_backends) local({
  case <- .case
  be <- .be
  test_that(paste0("averaged calendar = the same numbers by hand, ", be$name,
                   ": ", case$id), {
    eval(be$skip)
    k <- cw_calendars(half = case$half)
    expect_identical(k$averaged@default_timeframe, "HOUR")
    expect_equal(cw_tt(k$averaged)$weight, cw_tt(k$byhand)$weight)
    run <- function(cal, nm) {
      d <- cw_hour_data(cal@timeframes$HOUR)
      mod <- cw_build(cal, nm, d$dem, d$wv, ramp = case$ramp)
      cw_solve(do.call(cw_interp, c(list(mod, nm), be$args)),
               eval(be$solver))
    }
    nm <- paste0("cw_", case$id, "_", be$id)
    h <- run(k$byhand, paste0(nm, "_h"))
    a <- run(k$averaged, paste0(nm, "_a"))
    cat(sprintf("@@WIDTH case=%s backend=%s byhand=%.6f averaged=%.6f\n",
                case$id, be$id, h[["objective"]], a[["objective"]]))
    expect_true(all(is.finite(h)) && all(is.finite(a)))
    for (q in names(h)) {
      expect_equal(a[[q]], h[[q]], tolerance = 1e-6,
                   label = paste(case$id, be$id, q, "averaged"),
                   expected.label = "the calendar built by hand")
    }
    expect_equal(a[["objective"]], case$reference, tolerance = 1e-6)
  })
})

test_that("an averaged calendar has no gaps and raises no gap warning", {
  cal <- en_calendars$s4_h24
  expect_false(energyRt:::.calendar_has_gaps(cal))
  expect_true(energyRt:::.calendar_has_gaps(en_calendars$d365_h24_1dps))
  d <- cw_hour_data(cal@timeframes$HOUR)
  w <- character()
  withCallingHandlers(
    suppressMessages(interpolate_model(
      cw_build(cal, "cw_gap", d$dem, d$wv), name = "cw_gap", overwrite = TRUE,
      verbose = FALSE)),
    warning = function(c) {
      w <<- c(w, conditionMessage(c))
      invokeRestart("muffleWarning")
    })
  expect_false(any(grepl("gaps cannot be located", w)))
})

# --------------------------------------------------------------------------- #
# 5. Zero weight
# --------------------------------------------------------------------------- #

test_that("zero weight leaves a timeslice out as a sample does", {
  skip_if_no_solver()
  full <- en_calendars$d365_h24
  smp <- en_calendars$d365_h24_1dps
  keep <- smp@timeframes$HOUR
  tt <- cw_tt(full)
  tt$weight <- ifelse(tt$HOUR %in% keep, 1, 0)
  zero <- suppressWarnings(newCalendar(name = "d365_h24_1dps", timetable = tt,
                                       tokens = full@tokens))
  expect_equal(zero@year_fraction, smp@year_fraction)
  expect_equal(nrow(zero@timetable), 8760L)
  dem <- 5 + (seq_along(keep) %% 7)
  wv <- round(pmax(0, sin(pi * (seq_along(keep) %% 24 - 6) / 12)), 4)
  mk <- function(cal, nm) {
    # data are declared for the kept timeslices; the model is built on `cal`
    m <- cw_build(smp, nm, dem, wv)
    setCalendar(m, cal)
  }
  a <- suppressWarnings(suppressMessages(interpolate_model(
    mk(smp, "cw_zs"), name = "cw_z", overwrite = TRUE, verbose = FALSE)))
  b <- suppressWarnings(suppressMessages(interpolate_model(
    mk(zero, "cw_zz"), name = "cw_z", overwrite = TRUE, verbose = FALSE)))
  expect_identical(b@settings@calendar@timeframes$HOUR, keep)
  expect_equal(cw_tt(b@settings@calendar)$weight, cw_tt(smp)$weight)
  cw_expect_same_inputs(a, b, "zero weight")
  sa <- cw_solve(a, solver_options$glpk)
  sb <- cw_solve(b, solver_options$glpk)
  expect_equal(sb, sa, tolerance = 1e-9)
  expect_gt(sa[["stg_energy"]], 0)
})

# --------------------------------------------------------------------------- #
# 6. A ramp time in hours. One plant (cap2act 8760, so its capacity is its
# output per hour), a demand that jumps from 1 to 10 at noon, and `rampup =
# n` hours: the output per hour may rise by capacity / n from one hour to the
# next. Output above the demand is allowed, so the plant climbs ahead of the
# jump.
# --------------------------------------------------------------------------- #

cw_ramp_run <- function(cal, name, n) {
  tf <- cal@default_timeframe
  tsl <- cal@timeframes[[tf]]
  hr <- as.integer(substr(tsl, 6, 7))
  dem <- ifelse(hr >= 12, 10, 1)
  mod <- newModel(
    name, calendar = cal, region = "R1", discount = 0.05,
    horizon = newHorizon(2030),
    repo = newRepository(
      paste0("repo_", name),
      newCommodity("COA", timeframe = "ANNUAL"),
      newCommodity("ELC", timeframe = tf),
      newSupply("SUP_COA", commodity = "COA",
                supply = data.frame(region = "R1", cost = 0.3)),
      newTechnology("ECOA", input = list(comm = "COA"),
                    output = list(comm = "ELC"), cap2act = 8760,
                    invcost = data.frame(region = "R1", invcost = 1000),
                    af = data.frame(af.up = 1, rampup = n),
                    olife = list(olife = 30)),
      newDemand("DEM_ELC", commodity = "ELC",
                demand = data.frame(timeslice = tsl, demand = dem))))
  scen <- suppressWarnings(suppressMessages(interpolate_model(
    mod, name = name, overwrite = TRUE, verbose = FALSE)))
  par <- unique(as.data.frame(get_data_slot(
    scen@modInp@parameters$pTechRampUp))$value)
  s <- suppressWarnings(suppressMessages(
    solve_scenario(scen, solver = solver_options$glpk, verbose = FALSE)))
  act <- as.data.frame(get_variable(s, "vTechAct", data = TRUE))
  step <- stats::setNames(cal@timetable$share * cal@timetable$width, tsl)
  # output per hour, in the order of the calendar
  rate <- stats::setNames(act$value[match(tsl, as.character(act$timeslice))] /
                            (step[tsl] * 8760), tsl)
  nxt <- as.data.frame(get_data_slot(scen@modInp@parameters$mTechRampUp))
  list(objective = as.numeric(get_variable(s, "vObjective", data = TRUE)$value[1]),
       cap = sum(as.data.frame(get_variable(s, "vTechCap", data = TRUE))$value),
       rate = rate, parameter = par,
       rise = unname(rate[as.character(nxt$timeslicep)] -
                       rate[as.character(nxt$timeslice)]))
}

test_that("a ramp of n hours allows 1/n of capacity per hour", {
  skip_if_no_solver()
  n <- 6
  cal <- en_calendars$s4_h24
  hourly <- cw_ramp_run(cal, "cw_ramp_h", n)
  # the parameter is the time as a share of the year
  expect_equal(hourly$parameter, n / 8760)
  expect_gte(hourly$cap, 10 - 1e-9)
  # no rise above capacity / n, and the limit binds on the way to the jump
  expect_lte(max(hourly$rise), hourly$cap / n * (1 + 1e-9))
  expect_equal(max(hourly$rise), hourly$cap / n, tolerance = 1e-9)
  # without the limit the plant follows the demand: a rise of 9 in one hour
  free <- cw_ramp_run(cal, "cw_ramp_f", NA_real_)
  expect_equal(max(free$rate) - min(free$rate), 9, tolerance = 1e-9)
  expect_gt(hourly$objective, free$objective)
})
