# Derived scenarios: interpolate_model(..., base = REF) adds constraints, cost
# terms, taxes and subsidies to an interpolated base and must equal a full
# interpolation of the model with the base's additions and the new ones.
# Solver-free except the objective check.

.ib_ref_add <- function() {
  newRepository("ref_policy",
    newTax("TCO2", comm = "CO2", tax = data.frame(out = 10)),
    newCosts("FEEGAS", variable = "vTechAct", mult = 2,
             subset = list(tech = "EGAS")))
}

.ib_new <- function() {
  list(
    newConstraint(name = "CAPCOA", eq = "<=",
                  for.each = data.frame(year = 2030),
                  term1 = list(variable = "vTechNewCap",
                               for.sum = list(tech = "ECOA")),
                  defVal = 1),
    newCosts("FEECOA", variable = "vTechAct", mult = 3,
             subset = list(tech = "ECOA")),
    newTax("TCOA", comm = "COA", tax = data.frame(inp = 2)),
    newSubsidy("SSOL", process = "ESOL", subsidy = data.frame(ncap = 5)))
}

.ib_quiet <- function(expr) suppressMessages(suppressWarnings(expr))
.ib_quiet_w <- function(expr) suppressWarnings(expr)

# a sample of a calendar: the timeslices whose names match `keep`
.ib_sample <- function(cal, keep) {
  sample_calendar(cal, grep(keep, .calendar_leaves(cal), value = TRUE),
                  name = "two")
}
.ib_kit_sample <- function() {
  .ib_sample(topia$modules$calendars$d365_h24_1dps, "^d(015|196)_")
}

# full interpolation and the derived one, from the same model
.ib_pair <- function(mod, fold = FALSE) {
  ref <- .ib_quiet(interpolate_model(mod, .ib_ref_add(), name = "REF",
                                     fold = fold, verbose = FALSE))
  full <- .ib_quiet(do.call(interpolate_model,
    c(list(mod, .ib_ref_add()), .ib_new(),
      list(name = "CAP", fold = fold, verbose = FALSE))))
  der <- .ib_quiet(do.call(interpolate_model,
    c(list(mod), .ib_new(), list(name = "CAP", base = ref, verbose = FALSE))))
  list(ref = ref, full = full, der = der)
}

test_that("a derived scenario equals the full interpolation", {
  p <- .ib_pair(ut_build("R1", "d365_h24_1dps"))
  expect_true(isTRUE(p$der@status$interpolated))
  expect_false(isTRUE(p$der@status$solved))
  expect_identical(p$der@misc$base$name, "REF")
  expect_true(all(c("ref_policy", "CAP_repo") %in% names(p$der@model@data)))
  ci <- compare_inputs(p$der, p$full)
  expect_equal(sum(ci$summary$status != "identical"), 0)
  expect_identical(p$der@modInp@user_costs, p$full@modInp@user_costs)
  expect_setequal(names(p$der@modInp@user_constraints),
                  names(p$full@modInp@user_constraints))
  # the base itself is untouched
  expect_false(any(c("TCOA", "SSOL") %in% p$ref@modInp@sets$levy))
  # an unsolved derived scenario prints
  shown <- utils::capture.output(methods::show(p$der))
  expect_match(shown, "^Solution: +not solved$", all = FALSE)
  expect_match(shown, "^Inputs: +sparse, .*not folded$", all = FALSE)
})

test_that("a scenario derived from a solved base starts unsolved", {
  mod <- ut_build("R1", "d365_h24_1dps")
  ref <- .ib_quiet(interpolate_model(mod, .ib_ref_add(), name = "REF", verbose = FALSE))
  # as a solved, read base carries them
  ref@status$solved <- TRUE
  ref@status$optimal <- TRUE
  der <- .ib_quiet(do.call(interpolate_model,
    c(list(mod), .ib_new(), list(name = "CAP", base = ref, verbose = FALSE))))
  # a stale `optimal` made solve_scenario() refuse it as already solved
  expect_false(isTRUE(der@status$optimal))
  expect_false(isTRUE(der@status$solved))
  # and no values of the base's solution
  expect_true(all(vapply(der@modOut@variables, NROW, numeric(1)) == 0))
})

test_that("a folded base gives a folded derived scenario equal to the full one", {
  skip_if_tier_below("fast")
  p <- .ib_pair(ut_build("R3", "d365_h24_1dps"), fold = TRUE)
  expect_setequal(p$der@status$folded, p$full@status$folded)
  expect_true(is_folded(p$der))
  expect_match(utils::capture.output(methods::show(p$der)),
               "^Inputs: .*folded over region", all = FALSE)
  ci <- compare_inputs(p$der, p$full)
  expect_equal(sum(ci$summary$status != "identical"), 0)
})

test_that("the base passed as `object` is its own model", {
  mod <- ut_build("R1", "d365_h24_1dps")
  ref <- .ib_quiet(interpolate_model(mod, .ib_ref_add(), name = "REF",
                                     verbose = FALSE))
  der <- .ib_quiet(do.call(interpolate_model,
    c(list(ref), .ib_new(), list(name = "CAP", base = ref, verbose = FALSE))))
  full <- .ib_quiet(do.call(interpolate_model,
    c(list(mod, .ib_ref_add()), .ib_new(), list(name = "CAP", verbose = FALSE))))
  ci <- compare_inputs(der, full)
  expect_equal(sum(ci$summary$status != "identical"), 0)
})

test_that("an interpolated scenario passed as `object` is the base", {
  mod <- ut_build("R1", "d365_h24_1dps")
  ref <- .ib_quiet(interpolate_model(mod, .ib_ref_add(), name = "REF",
                                     verbose = FALSE))
  der <- .ib_quiet(do.call(interpolate_model,
    c(list(ref), .ib_new(), list(name = "CAP", verbose = FALSE))))
  expect_identical(der@misc$base$name, "REF")
  full <- .ib_quiet(do.call(interpolate_model,
    c(list(mod, .ib_ref_add()), .ib_new(), list(name = "CAP", verbose = FALSE))))
  ci <- compare_inputs(der, full)
  expect_equal(sum(ci$summary$status != "identical"), 0)
})

test_that("anything beyond the supported additions is interpolated in full", {
  mod <- ut_build("R1", "d365_h24_1dps")
  ref <- .ib_quiet(interpolate_model(mod, .ib_ref_add(), name = "REF",
                                     verbose = FALSE))
  msg <- function(...) {
    m <- utils::capture.output(
      suppressWarnings(interpolate_model(..., base = ref, verbose = TRUE)))
    # a long note is wrapped: the phrase is matched across the line break
    gsub("\\s+", " ", paste(m, collapse = " "))
  }
  expect_match(msg(mod, newTax("TCO2", comm = "CO2", tax = data.frame(out = 3)),
                   name = "X1"), "replaces an object")
  expect_match(msg(mod, newHorizon(2030), name = "X2"), "class horizon")
  expect_match(msg(mod, .ib_new()[[3]], name = "X3", fold = TRUE),
               "`fold` differs")
  expect_match(msg(mod, .ib_ref_add(), name = "X6"), "already in the base")
  mod2 <- add(mod, newTechnology("ENEW", input = list(comm = "GAS"),
                                 output = list(comm = "ELC")))
  expect_match(msg(mod2, .ib_new()[[3]], name = "X4"), "model differs")
  expect_error(interpolate_model(mod, .ib_new()[[3]], name = "X5", base = mod),
               "interpolated scenario")
})

test_that("a saved base is read, never written, and the result saves", {
  skip_if_tier_below("fast")
  withr::local_options(energyRt.ondisk_min_rows = 1,
                       energyRt.param_ref_min_rows = 40,
                       energyRt.save_mode = "ref")
  tmp <- withr::local_tempdir()
  .ib_quiet(open_project(tmp))
  mod <- ut_build("R1", "d365_h24_1dps")
  ref <- .ib_quiet(interpolate_model(mod, .ib_ref_add(), name = "REF",
                                     verbose = FALSE))
  .ib_quiet(save_scenario(ref, verbose = FALSE))
  snap <- function(d) {
    f <- sort(list.files(d, recursive = TRUE, all.files = TRUE, full.names = TRUE))
    i <- file.info(f)
    data.frame(f = f, size = i$size, mtime = as.numeric(i$mtime))
  }
  before <- snap(ref@path)
  refl <- .ib_quiet(load_scenario(ref@path, env = NULL, verbose = FALSE))
  expect_true(any(vapply(refl@modInp@parameters, isOnDisk, logical(1))))
  der <- .ib_quiet(do.call(interpolate_model,
    c(list(mod), .ib_new(), list(name = "CAP", base = refl, verbose = FALSE))))
  full <- .ib_quiet(do.call(interpolate_model,
    c(list(mod, .ib_ref_add()), .ib_new(), list(name = "CAP", verbose = FALSE))))
  # on-disk tables are read through arrow's deprecated "feather" format name
  ci <- suppressWarnings(compare_inputs(der, full))
  expect_equal(sum(ci$summary$status != "identical"), 0)
  expect_identical(snap(ref@path), before)
  .ib_quiet(save_scenario(der, verbose = FALSE))
  mf <- yaml::read_yaml(file.path(der@path, "scenario.yml"))
  expect_identical(mf$base$name, "REF")
  derl <- .ib_quiet(load_scenario(der@path, env = NULL, verbose = FALSE))
  ci <- suppressWarnings(compare_inputs(derl, full))
  expect_equal(sum(ci$summary$status != "identical"), 0)
})

test_that("a derived scenario solves to the full scenario's objective", {
  skip_if_tier_below("fast")
  skip_if_no_solver()
  p <- .ib_pair(ut_build("R1", "d365_h24_1dps"))
  a <- .fork_solve(p$der, solver_options$glpk)
  b <- .fork_solve(p$full, solver_options$glpk)
  expect_equal(.fork_objective(a), .fork_objective(b), tolerance = 1e-8)
})

test_that("the model hash ignores the S7 class object of a geoscale", {
  gs <- ut_golden_kits()$R3$geoscale
  x <- .strip_volatile(gs)
  expect_null(attr(x, "S7_class"))
  expect_identical(class(x), class(gs))
})

# -- phase B: new processes and commodities on a base --------------------------

.ib_build_new <- function(repo) {
  stg <- repo@data$STG_ELC
  stg@name <- "STG_NEW"
  list(
    newTechnology("EGAS2", input = list(comm = "GAS"), output = list(comm = "ELC"),
                  ceff = data.frame(comm = "GAS", cinp2use = 0.6),
                  invcost = data.frame(invcost = 900),
                  vintage = data.frame(olife = 30L), cap2act = 8.76),
    stg,
    newCommodity("H2", timeframe = "ANNUAL"),
    newSupply("SUP_H2", commodity = "H2", supply = data.frame(cost = 50)),
    newTechnology("EH2", input = list(comm = "H2"), output = list(comm = "ELC"),
                  invcost = data.frame(invcost = 700),
                  vintage = data.frame(olife = 25L), cap2act = 8.76))
}

test_that("new processes and commodities on a base equal the full interpolation", {
  skip_if_tier_below("fast")
  for (fold in c(FALSE, TRUE)) {
    mod <- ut_build("R3", "d365_h24_1dps")
    new <- .ib_build_new(ut_golden_kits()$R3$repo)
    ref <- .ib_quiet(interpolate_model(mod, .ib_ref_add(), name = "REF",
                                       fold = fold, verbose = FALSE))
    full <- .ib_quiet(do.call(interpolate_model,
      c(list(mod, .ib_ref_add()), new, list(name = "CAP", fold = fold, verbose = FALSE))))
    der <- .ib_quiet(do.call(interpolate_model,
      c(list(mod), new, list(name = "CAP", base = ref, verbose = FALSE))))
    ci <- compare_inputs(der, full)
    expect_equal(sum(ci$summary$status != "identical"), 0, label = paste("fold", fold))
    expect_identical(der@misc$base$name, "REF")
    expect_true("EGAS2" %in% as.character(der@modInp@sets$tech))
  }
})

test_that("new processes on existing commodities reuse the base's maps", {
  skip_if_tier_below("fast")
  mod <- ut_build("R3", "d365_h24_1dps")
  new <- .ib_build_new(ut_golden_kits()$R3$repo)[1:2]
  ref <- .ib_quiet(interpolate_model(mod, .ib_ref_add(), name = "REF",
                                     verbose = FALSE))
  full <- .ib_quiet(do.call(interpolate_model,
    c(list(mod, .ib_ref_add()), new, list(name = "CAP", verbose = FALSE))))
  der <- withr::with_options(list(energyRt.base_maps = TRUE,
                                  energyRt.base_maps_verify = TRUE),
    .ib_quiet(do.call(interpolate_model,
      c(list(mod), new, list(name = "CAP", base = ref, verbose = FALSE)))))
  expect_identical(der@misc$base_maps, "reused")
  ci <- compare_inputs(der, full)
  expect_equal(sum(ci$summary$status != "identical"), 0)
})

test_that("a bound declared per region and one for all regions both bind", {
  # one storage's duration names its regions, the other's applies to all: the
  # NA of the second is a wildcard for its own rows
  repo <- ut_golden_kits()$R3$repo
  stg <- repo@data$STG_ELC
  stg@name <- "STG_REG"
  stg@duration <- data.frame(vintage = NA_character_, cluster = NA_character_,
                             region = c("R01", "R03"), year = NA_integer_,
                             duration = NA_real_, duration.lo = NA_real_,
                             duration.up = NA_real_, duration.fx = 0.0144)
  scen <- .ib_quiet(interpolate_model(add(ut_build("R3", "d365_h24_1dps"), stg),
                                      name = "MIX", verbose = FALSE))
  fx <- as.data.frame(get_data_slot(scen@modInp@parameters$mStorageDurationFx))
  expect_setequal(unique(as.character(fx$stg)), c("STG_ELC", "STG_REG"))
})

# -- phase C: a sample of the base's calendar or regions -------------------------

.ib_three_regions <- function() {
  regions <- c("R1", "R2", "R3")
  gs <- geoscales::geoscale_from_leaftable(
    data.frame(zone = c("Z12", "Z12", "Z3"), region = regions, km2 = 1),
    geoframes = c("zone", "region"), name = "g3")
  mod <- newModel("rs", region = regions, discount = 0.05,
    horizon = newHorizon(2020:2030, intervals = 5), calendar = en_calendars$s4_h24,
    repo = newRepository("r",
      newCommodity("COA", timeframe = "ANNUAL"),
      newCommodity("ELC", timeframe = "HOUR"),
      newSupply("SUP_COA", commodity = "COA",
                supply = data.frame(region = regions, cost = 5)),
      newTechnology("ECOA", input = list(comm = "COA"), output = list(comm = "ELC"),
                    af = data.frame(af.up = 0.9), invcost = data.frame(invcost = 1000),
                    olife = list(olife = 30), cap2act = 1),
      newDemand("DEM_ELC", commodity = "ELC",
                demand = data.frame(region = regions, demand = c(10, 20, 30))),
      newTrade("TR23", commodity = "ELC", cap2act = 1,
               routes = data.frame(src = "R2", dst = "R3"),
               trade = data.frame(src = "R2", dst = "R3", ava.up = 4),
               invcost = data.frame(invcost = 10),
               capacity = data.frame(year = 2020, cap.up = 100))))
  list(mod = setGeoscale(mod, gs), gs = gs)
}

test_that("a sampled calendar on a base equals the full interpolation of the sample", {
  skip_if_tier_below("fast")
  cal <- .ib_kit_sample()
  for (fold in c(FALSE, TRUE)) {
    mod <- ut_build("R3", "d365_h24_1dps")
    ref <- .ib_quiet(interpolate_model(mod, name = "REF", fold = fold, verbose = FALSE))
    full <- .ib_quiet(interpolate_model(mod, cal, name = "SMP", fold = fold, verbose = FALSE))
    der <- .ib_quiet(interpolate_model(mod, cal, name = "SMP", base = ref, verbose = FALSE))
    ci <- compare_inputs(der, full)
    expect_equal(sum(ci$summary$status != "identical"), 0, label = paste("fold", fold))
    expect_identical(names(der@misc$sample), "timeslice")
  }
})

test_that("a region sample on a base equals the full interpolation, stubs and all", {
  skip_if_not_installed("geoscales")
  m <- .ib_three_regions()
  gs2 <- geoscales::filter_geoscale(m$gs, "region", c("R1", "R2"),
                                    drop_empty_geoframes = TRUE)
  bp <- data.frame(src = "R2", dst = "R3", price = 50, cap.up = 4)
  ref <- .ib_quiet(interpolate_model(m$mod, name = "REF", verbose = FALSE))
  for (cal in list(NULL, .ib_sample(en_calendars$s4_h24, "^(WIN|SUM)_"))) {
    full <- .ib_quiet(do.call(interpolate_model, c(list(m$mod, gs2), cal,
      list(name = "S12", boundary_prices = bp, verbose = FALSE))))
    der <- .ib_quiet(do.call(interpolate_model, c(list(m$mod, gs2), cal,
      list(name = "S12", boundary_prices = bp, base = ref, verbose = FALSE))))
    ci <- compare_inputs(der, full)
    expect_equal(sum(ci$summary$status != "identical"), 0)
    expect_true("region" %in% names(der@misc$sample))
  }
  # a calendar that is not a sample of the base's falls back to a full run
  cal_other <- newCalendar(timetable = make_timetable(
    struct = list(ANNUAL = "ANNUAL", SL = c("x1", "x2"))), name = "other")
  m2_file <- tempfile()
  # the full run then fails on its own (the calendar does not fit the model).
  # `verbose = TRUE` because the fallback is announced through `.say()`, which
  # is level-1 narration: a call that asks for silence now gets it, so asking
  # for silence and then expecting the announcement cannot both hold. This read
  # `verbose = FALSE` while the emitters still consulted the option alone.
  # written to a file as it is printed: what was said before the error stays
  tryCatch(utils::capture.output(
    .ib_quiet_w(interpolate_model(m$mod, cal_other, name = "X", base = ref, verbose = TRUE)),
    file = m2_file),
    error = function(e) NULL)
  m2 <- readLines(m2_file, warn = FALSE)
  expect_true(any(grepl("not a sample of the base", m2)))
})

test_that("a saved sample references the sealed base's tables through filters", {
  skip_if_tier_below("fast")
  withr::local_options(energyRt.save_mode = "ref", energyRt.param_ref_min_rows = 50,
                       energyRt.ondisk_min_rows = 50)
  tmp <- withr::local_tempdir()
  .ib_quiet(open_project(tmp))
  mod <- ut_build("R3", "d365_h24_1dps")
  cal <- .ib_kit_sample()
  ref <- .ib_quiet(interpolate_model(mod, name = "REF", verbose = FALSE))
  ref <- .ib_quiet(save_scenario(ref, verbose = FALSE))
  .ib_quiet(seal_scenario(ref, verbose = FALSE))
  cap <- .ib_quiet(interpolate_model(mod, cal, name = "SMP", base = ref, verbose = FALSE))
  cap <- .ib_quiet(save_scenario(cap, verbose = FALSE))
  mc <- yaml::read_yaml(file.path(cap@path, "scenario.yml"))
  pe <- Filter(function(e) identical(e$source, "scenario"), mc$datasets)
  filtered <- Filter(function(e) length(e$filter) > 0, pe)
  expect_true(length(filtered) > 0)
  expect_true("pWeather" %in% vapply(filtered, function(e) e$object, ""))
  # only the calendar's own tables are kept
  expect_true(all(names(mc$tables) %in% c("pTimesliceShare", "pTimesliceWeight",
    "pTimesliceAgg", "mTimesliceNext", "mTimesliceFYearNext", "meqStorageLevel",
    "mSameTimeslice", "mTimesliceFamily", "mTimesliceParentChild",
    "mTimesliceParentChildE")))
  ld <- .ib_quiet(load_scenario(cap@path, env = NULL, verbose = FALSE))
  full <- .ib_quiet(interpolate_model(mod, cal, name = "SMP", verbose = FALSE))
  ci <- suppressWarnings(compare_inputs(ld, full))
  expect_equal(sum(ci$summary$status != "identical"), 0)
})

test_that("the closing line of a derived scenario says where it lives", {
  yrs <- c(2025L, 2030L)
  mod <- newModel("ibc",
    repo = newRepository("ibc_repo",
      newCommodity("GAS", timeframe = "ANNUAL"),
      newSupply("SCHEAP", commodity = "GAS", supply = data.frame(cost = 1)),
      newDemand("DEM", commodity = "GAS", demand = data.frame(demand = 50))),
    calendar = newCalendar(
      timetable = make_timetable(struct = list(ANNUAL = "ANNUAL")),
      name = "ibc_cal"),
    region = "R1",
    horizon = newHorizon(intervals = data.frame(start = yrs, mid = yrs, end = yrs)),
    discount = 0)
  cap <- newConstraint("IBCAP", eq = "<=", for.each = data.frame(year = yrs),
    term1 = list(variable = "vSupOut", for.sum = list(sup = "SCHEAP")),
    defVal = 100)
  for (od in c(TRUE, FALSE)) {
    ref <- suppressMessages(suppressWarnings(interpolate_model(
      mod, name = paste0("IBC_REF", od), ondisk = od, overwrite = TRUE)))
    msg <- utils::capture.output(der <- suppressWarnings(interpolate_model(
      mod, cap, name = paste0("IBC_CAP", od), base = ref, ondisk = od,
      overwrite = TRUE, verbose = TRUE)))
    line <- grep("derived from", msg, value = TRUE)
    expect_length(line, 1L)
    expect_match(line, if (od) "[(]on disk" else "[(]in memory")
    expect_identical(isOnDisk(der), od)
  }
})
