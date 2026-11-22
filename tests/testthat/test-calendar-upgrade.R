# =========================================================================== #
# Calendars in the earlier form -- labels in the timeframe columns of the
# timetable, a `timeslice` column for the finest timeslices, no `tokens`
# slot -- and their upgrade to the current form.
#
# `fixtures/calendars-old-form.rds` holds four such objects as they were
# shipped in `calendars`: a regular one (`m12_h24`), a typological leaf
# (`s4_hp3`), a subset (`m12_subset_q1`) and an irregular sample
# (`m12_d365_h24_1dpm`).
#
# `m12_h24` there is also in the earlier typical-day form: its hours are the
# timeframe `HOUR` at the share of one hour, with the repetition in `weight`
# and `year_fraction` below 1. Its upgrade is two conversions, the layout and
# then the coarse `DAYHOUR` form; the second is pinned in
# test-calendar-dayhour.R. The stored samples carry no source and keep none.
# =========================================================================== #

cu_old <- function() {
  readRDS(testthat::test_path("fixtures", "calendars-old-form.rds"))
}

cu_plain <- function(v) if (is.data.frame(v)) as.data.frame(v) else v

cu_is_old <- function(x) {
  !methods::.hasSlot(x, "tokens") &&
    "timeslice" %in% names(attr(x, "timetable"))
}

# every slot of two calendars, tables compared as plain data.frames
cu_expect_same <- function(x, y, label, skip = character()) {
  for (s in setdiff(methods::slotNames("calendar"), skip)) {
    expect_equal(cu_plain(methods::slot(x, s)), cu_plain(methods::slot(y, s)),
                 label = paste0(label, "@", s))
  }
}

# a calendar built today from the inputs an old object holds
cu_fresh <- function(old) {
  suppressWarnings(suppressMessages(newCalendar(
    name = old@name, desc = old@desc, timetable = old@timetable,
    year_fraction = old@year_fraction,
    year_start = energyRt:::.year_start(old),
    utc_offset_minutes = energyRt:::.utc_offset(old), misc = old@misc)))
}

# the earlier form of a current calendar: labels per timeframe, a `timeslice`
# column, the counts of labels, and no `tokens` attribute
cu_as_old <- function(cal) {
  tt <- as.data.frame(cal@timetable)
  fr <- names(cal@timeframes)
  lab <- energyRt:::.calendar_labels(cal)
  leaf <- as.character(tt[[fr[length(fr)]]])
  for (f in fr) tt[[f]] <- lab[[f]]
  tt <- cbind(tt[fr], timeslice = leaf, tt[setdiff(names(tt), fr)],
              stringsAsFactors = FALSE)
  cal@timetable <- tt
  cal@timeslices_in_frame <- vapply(lab, function(x) length(unique(x)),
                                    integer(1))
  attr(cal, "tokens") <- NULL
  cal
}

test_that("the fixture and the TOPIA calendars are in the earlier form", {
  old <- cu_old()
  expect_setequal(names(old), c("s4_hp3", "m12_h24", "m12_subset_q1",
                                "m12_d365_h24_1dpm"))
  for (nm in names(old)) expect_true(cu_is_old(old[[nm]]), label = nm)
  expect_identical(unname(old$m12_h24@timeslices_in_frame), c(1L, 12L, 24L))
})

test_that("an upgraded calendar equals one built today, slot by slot", {
  old <- cu_old()
  for (nm in names(old)) {
    up <- suppressMessages(upgrade_model_calendar(old[[nm]]))
    expect_s4_class(up, "calendar")
    expect_true(methods::validObject(up))
    # the typical-day calendar is also converted to the coarse form, which a
    # rebuild from its old timetable is not
    if (nm != "m12_h24") cu_expect_same(up, cu_fresh(old[[nm]]), nm)
    # and the shipped calendar of that name; a shipped sample records the
    # tokens of the calendar it was drawn from, which labels cannot tell, and
    # its source, which a stored sample does not have. `desc` names the
    # version of the catalog a calendar was built from.
    cu_expect_same(up, calendars[[nm]], paste0("shipped ", nm),
                   skip = c("desc", "misc",
                            if (nm == "m12_d365_h24_1dpm") "tokens"))
    expect_null(up@misc$sample_of, label = nm)
  }
})

test_that("the upgrade rewrites the timetable and nothing else", {
  old <- cu_old()
  for (nm in setdiff(names(old), "m12_h24")) {
    o <- old[[nm]]
    up <- upgrade_model_calendar(o)
    to <- as.data.frame(o@timetable)
    tu <- as.data.frame(up@timetable)
    fr <- names(up@timeframes)
    expect_identical(names(tu), setdiff(names(to), "timeslice"), label = nm)
    # the finest column names the rows as `timeslice` did
    expect_identical(tu[[fr[length(fr)]]], as.character(to$timeslice),
                     label = nm)
    # every column holds the timeslices of its timeframe
    for (f in fr) {
      expect_identical(unique(tu[[f]]), as.character(up@timeframes[[f]]),
                       label = paste(nm, f))
    }
    expect_identical(tu$share, to$share, label = nm)
    expect_identical(tu$weight, to$weight, label = nm)
    for (s in setdiff(methods::slotNames("calendar"),
                      c("timetable", "tokens", "timeslices_in_frame"))) {
      expect_identical(cu_plain(methods::slot(up, s)),
                       cu_plain(methods::slot(o, s)),
                       label = paste0(nm, "@", s))
    }
    expect_identical(up@timeslices_in_frame, lengths(up@timeframes),
                     label = nm)
    # the labels the old table held are derived from the new one
    expect_identical(as.list(energyRt:::.calendar_labels(up)),
                     lapply(to[fr], as.character), label = nm)
  }
  # the typical-day calendar: the layout and the coarse form together
  expect_message(up <- upgrade_model_calendar(old$m12_h24), "DAYHOUR")
  to <- as.data.frame(old$m12_h24@timetable)
  tu <- as.data.frame(up@timetable)
  expect_identical(names(tu), c("ANNUAL", "MONTH", "DAYHOUR", "share", "weight"))
  expect_identical(tu$DAYHOUR, as.character(to$timeslice))
  expect_equal(tu$share, to$share * to$weight)
  expect_identical(up@tokens, list(MONTH = "m12", DAYHOUR = "h24"))
  expect_identical(unname(up@timeslices_in_frame), c(1L, 12L, 288L))
  expect_identical(upgrade_model_calendar(old$s4_hp3)@tokens,
                   list(SEASON = "s4", HOURTYPE = "hp3"))
})

test_that("a current calendar comes back as it is", {
  for (nm in c("annual", "m12_h24", "m12_d365_h24")) {
    expect_identical(upgrade_model_calendar(calendars[[nm]]), calendars[[nm]])
  }
  up <- upgrade_model_calendar(cu_old()$m12_h24)
  expect_identical(upgrade_model_calendar(up), up)
  expect_error(upgrade_model_calendar(list()), "must be a calendar")
})

test_that("labels of no registered token leave the entry out", {
  cal <- suppressWarnings(newCalendar(
    name = "custom",
    timetable = make_timetable(list(SEASON = c("COLD", "WARM"),
                                    HOUR = sprintf("h%02d", 0:23)))))
  # hours of the day under a season are the timeframe DAYHOUR
  expect_identical(names(cal@timeframes), c("ANNUAL", "SEASON", "DAYHOUR"))
  expect_identical(cal@tokens, list(DAYHOUR = "h24"))
  up <- upgrade_model_calendar(cu_as_old(cal))
  cu_expect_same(up, cal, "custom")
  # the round trip holds for shipped calendars of every shape
  for (nm in c("annual", "s4", "wd7_h24", "d365_h24_1dps", "m12_d365_h24")) {
    old <- cu_as_old(calendars[[nm]])
    expect_true(cu_is_old(old), label = nm)
    cu_expect_same(upgrade_model_calendar(old), calendars[[nm]], nm,
                   skip = if (nm == "d365_h24_1dps") "tokens" else character())
  }
})

test_that("a timetable in the labels layout is converted, not refused", {
  old <- cu_old()$m12_h24
  tt <- as.data.frame(old@timetable)
  cal <- suppressWarnings(newCalendar(name = "m12_h24", timetable = tt,
                                      year_fraction = old@year_fraction))
  expect_false("timeslice" %in% names(cal@timetable))
  expect_identical(as.character(cal@timetable$HOUR), as.character(tt$timeslice))
  # without the `timeslice` column the names are composed from the labels
  cal2 <- suppressWarnings(newCalendar(
    name = "m12_h24", timetable = tt[setdiff(names(tt), "timeslice")],
    year_fraction = old@year_fraction))
  expect_identical(cu_plain(cal2@timetable), cu_plain(cal@timetable))
  # the stored layout is read back unchanged
  cal3 <- suppressWarnings(newCalendar(name = "m12_h24",
                                       timetable = cal@timetable,
                                       year_fraction = old@year_fraction))
  cu_expect_same(cal3, cal, "rebuilt")
  expect_silent(energyRt:::.check_timetable(
    cal@timetable, year_fraction = cal@year_fraction))
  expect_silent(energyRt:::.check_timetable(
    tt, year_fraction = old@year_fraction))
})

test_that("the TOPIA calendars are upgraded where they are taken out", {
  tc <- c(topia$modules$calendars, topia$modules$unit$calendars)
  for (nm in names(tc)) {
    o <- tc[[nm]]
    skip_if(!cu_is_old(o), "the TOPIA dataset holds current calendars")
    up <- upgrade_model_calendar(o)
    cu_expect_same(up, cu_fresh(o), nm)
    expect_identical(up@timeframes, o@timeframes, label = nm)
    expect_identical(cu_plain(up@timeslice_share), cu_plain(o@timeslice_share),
                     label = nm)
    expect_false("timeslice" %in% names(up@timetable), label = nm)
  }
  # entry points: a model, a sample, the build
  mod <- newModel("cu", calendar = topia$modules$calendars$d365_h24_1dps,
                  region = "R1", horizon = newHorizon(2030))
  expect_true(energyRt:::.calendar_is_current(mod@config@calendar))
  expect_true(energyRt:::.calendar_is_current(getCalendar(mod)))
  mod <- setCalendar(mod, topia$modules$unit$calendars$unit_s4h4)
  expect_true(energyRt:::.calendar_is_current(mod@config@calendar))
  # a typical-day calendar: sampled by season, and the sample keeps DAYHOUR
  sam <- calendar_samples(calendars$s4_h24, n = 2)
  expect_setequal(unique(sam$timeslice), calendars$s4_h24@timeframes$DAYHOUR)
  smp <- sample_calendar(calendars$s4_h24,
                         grep("^(WIN|SUM)",
                              calendars$s4_h24@timeframes$DAYHOUR,
                              value = TRUE))
  expect_true(energyRt:::.calendar_is_current(smp))
  expect_identical(smp@tokens, list(SEASON = "s4", DAYHOUR = "h24"))
})

# a model that reads every level of `cal`
cu_model <- function(cal, name = "cu") {
  fr <- names(cal@timeframes)
  sl <- as.character(cal@timeframes[[length(fr)]])
  newModel(name,
    repo = newRepository("r",
      newCommodity("COA", timeframe = "ANNUAL"),
      newCommodity("ELC", timeframe = fr[length(fr)]),
      newCommodity("HEAT", timeframe = fr[2]),
      newSupply("SUP_COA", commodity = "COA",
                supply = data.frame(region = "R1", cost = 5)),
      newTechnology("ECOA", input = list(comm = "COA"),
                    output = list(comm = "ELC"),
                    invcost = data.frame(region = "R1", invcost = 800),
                    olife = list(olife = 30), cap2act = 1),
      newTechnology("HCOA", input = list(comm = "COA"),
                    output = list(comm = "HEAT"),
                    invcost = data.frame(region = "R1", invcost = 300),
                    olife = list(olife = 30), cap2act = 1),
      newStorage("STG_ELC", commodity = "ELC",
                 invcost = list(out.invcost = 20), duration = 1,
                 olife = list(olife = 15)),
      newDemand("DEM_HEAT", commodity = "HEAT",
                demand = data.frame(region = "R1", demand = 3)),
      newDemand("DEM_ELC", commodity = "ELC",
                demand = data.frame(region = "R1", timeslice = sl,
                                    demand = 1 + seq_along(sl) %% 7))),
    calendar = cal, region = "R1", horizon = newHorizon(2020), discount = 0.05)
}

cu_inputs <- function(scen) {
  P <- scen@modInp@parameters
  pars <- lapply(stats::setNames(sort(names(P)), sort(names(P))), function(n) {
    d <- as.data.frame(P[[n]]@data)
    if (!nrow(d)) return(d)
    for (k in names(d)) if (is.factor(d[[k]])) d[[k]] <- as.character(d[[k]])
    d <- d[do.call(order, unname(as.list(d))), , drop = FALSE]
    rownames(d) <- NULL
    d
  })
  list(sets = scen@modInp@sets, parameters = pars)
}

test_that("a model on an old-form calendar interpolates to the same inputs", {
  old <- cu_old()
  for (nm in c("m12_h24", "m12_d365_h24_1dpm")) {
    new_cal <- calendars[[nm]]
    # the stored sample records no source, so the comparison is with the
    # shipped sample without its own
    new_cal@misc$sample_of <- NULL
    mod_new <- cu_model(new_cal)
    # as read from a file written by an earlier version: the old object sits
    # in the model untouched, and interpolation upgrades it
    mod_old <- mod_new
    mod_old@config@calendar <- old[[nm]]
    expect_true(cu_is_old(mod_old@config@calendar), label = nm)
    s_new <- suppressWarnings(suppressMessages(
      interpolate_model(mod_new, name = paste0("cu_new_", nm))))
    s_old <- suppressWarnings(suppressMessages(
      interpolate_model(mod_old, name = paste0("cu_old_", nm))))
    expect_true(energyRt:::.calendar_is_current(s_old@settings@calendar),
                label = nm)
    a <- cu_inputs(s_new)
    b <- cu_inputs(s_old)
    expect_identical(b$sets, a$sets, label = paste(nm, "sets"))
    expect_identical(names(b$parameters), names(a$parameters))
    for (p in names(a$parameters)) {
      expect_equal(b$parameters[[p]], a$parameters[[p]],
                   label = paste(nm, p))
    }
    # the same through the constructor
    mod_arg <- cu_model(old[[nm]])
    expect_true(energyRt:::.calendar_is_current(mod_arg@config@calendar))
    cu_expect_same(mod_arg@config@calendar, mod_new@config@calendar, nm,
                   skip = c("desc",
                            if (nm == "m12_d365_h24_1dpm") "tokens"))
  }
})

test_that("calendars are upgraded as models and scenarios are read", {
  old <- cu_old()$m12_h24
  mod <- cu_model(calendars$m12_h24, name = "cu_read")
  mod@config@calendar <- old
  mod@config@misc$calendars <- list(m12_subset_q1 = cu_old()$m12_subset_q1)
  up <- upgrade_model_calendar(mod)
  expect_true(energyRt:::.calendar_is_current(up@config@calendar))
  expect_true(energyRt:::.calendar_is_current(
    up@config@misc$calendars$m12_subset_q1))
  expect_identical(upgrade_model_calendar(up), up)

  # a scenario file, as load_scenario() and the variant switch read it
  scen <- suppressWarnings(suppressMessages(
    interpolate_model(cu_model(calendars$m12_h24, name = "cu_file"),
                      name = "cu_file")))
  scen@settings@calendar <- old
  scen@model@config@calendar <- old
  f <- tempfile(fileext = ".rds")
  on.exit(unlink(f), add = TRUE)
  saveRDS(scen, f)
  # the layout is upgraded; the typical-day form stays, since the scenario's
  # parameters were built from it
  back <- energyRt:::.scen_file_read(f)
  expect_true(energyRt:::.calendar_is_current(back@settings@calendar,
                                              typical = FALSE))
  expect_true(energyRt:::.calendar_is_current(back@model@config@calendar,
                                              typical = FALSE))
  expect_identical(names(back@settings@calendar@timeframes),
                   c("ANNUAL", "MONTH", "HOUR"))
  expect_equal(back@settings@calendar@year_fraction, old@year_fraction)
  expect_identical(names(getCalendar(back)@timeframes),
                   c("ANNUAL", "MONTH", "HOUR"))

  # the model store
  root <- gsub("[\\/]+", "/", file.path(tempdir(), "calendar-upgrade-suite"))
  unlink(root, recursive = TRUE)
  old_mp <- set_models_path(file.path(root, "models"))
  old_rf <- set_registry_file(file.path(root, "reg.csv"))
  on.exit({
    set_models_path(old_mp)
    set_registry_file(old_rf)
    unlink(root, recursive = TRUE)
  }, add = TRUE)
  suppressMessages(save_model(mod))
  # the stored payload still holds the earlier form
  e <- new.env()
  pl <- list.files(file.path(root, "models"), pattern = "^mod[.]RData$",
                   recursive = TRUE, full.names = TRUE)
  expect_length(pl, 1L)
  load(pl, envir = e)
  expect_true(cu_is_old(get(ls(e)[1], envir = e)@config@calendar))
  got <- suppressMessages(load_model("cu_read"))
  expect_true(energyRt:::.calendar_is_current(got@config@calendar))
  cu_expect_same(got@config@calendar, calendars$m12_h24, "load_model",
                 skip = "desc")
})

test_that("sampling a level draws its labels unless told otherwise", {
  cal <- calendars$m12_h24
  # by label: two hours of the day, kept in every month
  s <- calendar_samples(cal, level = "DAYHOUR", sample_size = 2, n = 3,
                        method = "random", seed = 3)
  expect_identical(attr(s, "by"), "label")
  one <- s[s$sample == "s01", ]
  expect_equal(nrow(one), 2L * 12L)
  expect_length(unique(sub("^.*_", "", one$timeslice)), 2L)
  # the old-form calendar gives the same draws
  s_old <- suppressMessages(
    calendar_samples(cu_old()$m12_h24, level = "DAYHOUR", sample_size = 2,
                     n = 3, method = "random", seed = 3))
  expect_identical(as.data.frame(s_old)[c("sample", "timeslice", "count")],
                   as.data.frame(s)[c("sample", "timeslice", "count")])
  # by timeslice: two month-hours
  s2 <- calendar_samples(cal, level = "DAYHOUR", sample_size = 2, n = 3,
                         method = "random", seed = 3, by = "timeslice")
  expect_equal(nrow(s2[s2$sample == "s01", ]), 2L)
  expect_true(all(s2$timeslice %in% cal@timeframes$DAYHOUR))
  # the coarsest level has one member per label either way
  a <- calendar_samples(cal, level = "MONTH", sample_size = 3)
  b <- calendar_samples(cal, level = "MONTH", sample_size = 3,
                        by = "timeslice")
  expect_identical(a$timeslice, b$timeslice)
  # one hour kept under several months is still one member of DAYHOUR
  expect_error(
    sample_calendar(cal, grep("_h00$", cal@timeframes$DAYHOUR, value = TRUE)),
    "at least two members")
})

test_that("the bridge hands timescales the labels and the tokens", {
  skip_if_not_installed("timescales")
  cal <- calendars$m12_d365_h24_1dpm
  tc <- energyRt:::.ts_calendar(cal)
  expect_s3_class(tc, "timescales::Calendar")
  expect_identical(timescales::calendar_timeframes(tc),
                   c("MONTH", "YDAY", "HOUR"))
  sl <- cal@timeframes$HOUR
  expect_identical(as.integer(timescales::tsl2hour(sl[1:3], tc)), 0:2)
  expect_identical(as.integer(timescales::tsl2yday(sl[c(1, 25)], tc)),
                   c(15L, 46L))
  # the same Calendar from the earlier form
  tc_old <- energyRt:::.ts_calendar(cu_old()$m12_d365_h24_1dpm)
  expect_identical(timescales::tsl2yday(sl, tc_old),
                   timescales::tsl2yday(sl, tc))
  # the leaftable read back as labels, whatever layout timescales writes
  lt <- energyRt:::.ts_leaftable(tc)
  expect_setequal(lt$timeslice, sl)
  expect_setequal(unique(lt$HOUR), sprintf("h%02d", 0:23))
})
