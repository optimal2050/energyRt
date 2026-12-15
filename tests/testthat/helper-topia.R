# =========================================================================== #
# TOPIA golden-suite builders, shared by test-topia-golden.R,
# test-cross-solver.R, and tools/test/make_goldens.R (--suite=topia).
#
# Assembles a model from the shipped `topia$modules` teaching kits (deterministic
# inputs) per the documented pattern (?topia$modules): a region layout's `repo`
# + a calendar + the base horizon; scenario levers (constraints / a carbon tax)
# are added on top. Closes the gap that the TOPIA vignettes are `eval = FALSE`
# ("validated out-of-band"): these entries pin them to goldens.
# =========================================================================== #

# The retiring pre-0.92 region kits. They left the shipped dataset when they
# stopped being something to point users at; the goldens still pin them, so
# they live here as a test fixture until the replacement model covers the
# same ground, at which point this file and the fixture go together.
ut_golden_kits <- local({
  cache <- NULL
  function() {
    if (is.null(cache)) {
      cache <<- lapply(readRDS(testthat::test_path("fixtures", "topia_golden.rds")),
                       ut_bound_weather)
    }
    cache
  }
})

# The kits predate the rule that a weather factor needs a bound on every side it
# is set on: their VRE technologies carry `waf.up` and no `af.up`. The value 1 is
# what `pTechAf` defaulted to on that side, so declaring it moves no golden.
ut_bound_weather <- function(kit) {
  for (r in seq_along(kit$repo@data)) {
    x <- kit$repo@data[[r]]
    miss <- energyRt:::.weather_unbounded_sides(x)
    if (!nrow(miss)) next
    for (i in seq_len(nrow(miss))) {
      sl <- miss$slot[i]
      col <- paste0(miss$bcol[i], ".", miss$side[i])
      d <- methods::slot(x, sl)
      if (!nrow(d)) d[1, ] <- NA
      d[[col]] <- 1
      methods::slot(x, sl) <- d
    }
    kit$repo@data[[r]] <- x
  }
  kit
}

ut_build <- function(layout = "R3", calendar = "d365_h24_1dps", lever = NULL) {
  um <- ut_golden_kits()[[layout]]
  stopifnot(!is.null(um))
  # the horizon without its base-year mark: a marked base year is solved with
  # the fleet fixed at the declared stock, and the kits' 2025 stock is not
  # sized to the load -- they build in 2025
  hor <- topia$modules$horizons$BY2025_50_by10
  hor@base_year <- integer(0)
  mod <- newModel(paste0("UT_", layout),
    data = um$repo,
    calendar = topia$modules$calendars[[calendar]],
    region = um$regions,
    horizon = hor,
    discount = 0.05)
  # COA and GAS are balanced at the zone, so every kit model carries the
  # hierarchy it was built against (`nation -> zone -> region`, no geometry)
  mod <- setGeoscale(mod, um$geoscale)
  if (!is.null(lever)) {
    lv <- um[[lever]]
    stopifnot(!is.null(lv))
    mod <- add(mod, lv)
  }
  mod
}

# The golden-suite entries: name -> builder args. Every layout kit targets
# `d365_h24_1dps`, one day per season of the hourly year (ELC lives at the
# HOUR level and the kits carry storage, which a typical-day calendar does not
# size), so all entries run on that calendar. R3 base ~seconds; four levers run on
# the single-region R1 layout to keep the fast tier quick. The larger R7/R12
# layouts live in the `topia_full` suite below (test-full-deep.R), and with
# them `NO_NEW_NUC`: nuclear sits in R04 alone, so R7 is the smallest layout
# that carries an ENUC for the constraint to bind on.
ut_entries <- function() list(
  base_R1      = list(layout = "R1", calendar = "d365_h24_1dps"),
  base_R3      = list(layout = "R3", calendar = "d365_h24_1dps"),
  co2cap_R1    = list(layout = "R1", calendar = "d365_h24_1dps", lever = "CO2_CAP"),
  ctco2_R1     = list(layout = "R1", calendar = "d365_h24_1dps", lever = "CT_CO2"),
  resshare_R1  = list(layout = "R1", calendar = "d365_h24_1dps", lever = "RES_SHARE"),
  earlyret_R1  = list(layout = "R1", calendar = "d365_h24_1dps", lever = "EARLY_RET")
)

# Full-only entries: the two larger region layouts on the same calendar.
# Kept out of `ut_entries()` so the fast/cross tiers stay quick; goldens are
# frozen with make_goldens.R --suite=topia_full.
ut_full_entries <- function() list(
  base_R7  = list(layout = "R7", calendar = "d365_h24_1dps"),
  base_R12 = list(layout = "R12", calendar = "d365_h24_1dps"),
  nonewnuc_R7 = list(layout = "R7", calendar = "d365_h24_1dps", lever = "NO_NEW_NUC")
)

# -- unit kits (topia$modules$unit): all-unit inputs, integer objectives ---- #
# `module = "SOLAR_only"` builds the self-contained solar+storage model from
# kit$SOLAR; any other module name is `add()`ed onto the base repo with
# overwrite = TRUE (SUP_CURVE replaces the flat supply, SOLAR layers on idle).
un_build <- function(layout = "U1", module = NULL) {
  kit <- topia$modules$unit[[layout]]
  stopifnot(!is.null(kit))
  mod <- newModel(paste0("UN_", layout),
    data = if (identical(module, "SOLAR_only")) kit$SOLAR else kit$repo,
    # the unit kits carry their own calendars (`unit_s4`/`unit_s4h4` are
    # not shipped in energyRt::en_calendars); fall back to the model bundle
    calendar = topia$modules$unit$calendars[[kit$calendar]] %||%
      topia$modules$calendars[[kit$calendar]],
    region = kit$regions,
    horizon = topia$modules$horizons$BY2025,
    discount = 0)
  if (!is.null(module) && !identical(module, "SOLAR_only")) {
    mod <- add(mod, kit[[module]], overwrite = TRUE)
  }
  mod
}

# name -> builder args + the HAND-COMPUTED objective each model must hit
# exactly (the kit's whole point); arithmetic in data-raw/topia_modules.R.
un_entries <- function() list(
  base_U1      = list(layout = "U1"),                          # 8
  trade_U3     = list(layout = "U3"),                          # 36
  curve_U1     = list(layout = "U1", module = "SUP_CURVE"),    # 10
  solar_U1     = list(layout = "U1", module = "SOLAR_only"),   # 10
  basesolar_U1 = list(layout = "U1", module = "SOLAR")         # 8 (solar idle)
)

un_hand_objectives <- c(base_U1 = 8, trade_U3 = 36, curve_U1 = 10,
                        solar_U1 = 12, basesolar_U1 = 8)

# Solve a TOPIA entry with a chosen backend. The backend-choice convention
# (tests/TESTING.md): glpsol for small models, julia/HiGHS for mid-size and
# sampled ones -- so R1/R3 suites reference glpk, R7/R11 julia_highs
# (matching SUITE_SOLVERS in tools/test/make_goldens.R).
ut_solve <- function(args, tag, solver = "glpk") {
  mod <- do.call(ut_build, args)
  scen <- suppressMessages(suppressWarnings(interpolate_model(
    mod, name = tag, overwrite = TRUE)))
  suppressMessages(suppressWarnings(
    solve_scenario(scen, solver = solver_options[[solver]], force = TRUE,
                   wait = TRUE)))
}

ut_solve_glpk <- function(args, tag) ut_solve(args, tag, solver = "glpk")
