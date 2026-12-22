# =========================================================================== #
# Weather factors on efficiencies: `wcinp2use`, `wuse2cact`, `wcact2cout`,
# `wcinp2ginp`, `wginp2use` (technology), `inp.weff`, `out.weff`, `stg.weff`
# (storage) and `wteff` (trade).
#
# Each multiplies its efficiency by coefficient x weather series in every
# timeslice, formed in the model code as the availability factors are. A model
# with the factor must solve to the same objective as the model with the
# efficiency given by timeslice, scaled by hand.
# =========================================================================== #

we_hrs <- c("d1_h00", "d1_h01", "d2_h00", "d2_h01")
we_w <- c(0.8, 1.0, 0.9, 0.95)

we_cal <- function(name) {
  newCalendar(timetable = make_timetable(struct = list(ANNUAL = "ANNUAL", DAY = c("d1", "d2"),
                                                       DAYHOUR = sprintf("h%02d", 0:1))),
              name = paste0("cal_", name))
}

we_weather <- function(region = "R1") {
  newWeather("WT", timeframe = "DAYHOUR", region = region,
             weather = data.frame(region = region, timeslice = we_hrs, wval = we_w))
}

we_model <- function(name, ..., region = "R1") {
  newModel(name = name, calendar = we_cal(name), region = region, horizon = newHorizon(2025),
           discount = 0,
           repo = newRepository(paste0("repo_", name),
             newCommodity("ELC", timeframe = "DAYHOUR"), newCommodity("GAS"), we_weather(region[1]),
             newSupply("SUP_GAS", commodity = "GAS", region = region[1], supply = data.frame(cost = 1)),
             ...))
}

we_demand <- function(region = "R1") {
  newDemand("DEM", commodity = "ELC", region = region,
            demand = data.frame(region = region, timeslice = we_hrs, demand = 10))
}

# The objective, after checking the solution against the model's identities:
# verify_solution() recomputes the flows with the efficiencies, weather factor
# included, so a factor it missed shows as a violation.
we_objective <- function(name, ..., region = "R1") {
  scen <- suppressMessages(suppressWarnings(
    interpolate_model(we_model(name, ..., region = region), name = name, overwrite = TRUE)))
  scen <- .fork_solve(scen, solver_options$glpk)
  vs <- suppressMessages(suppressWarnings(verify_solution(scen)))
  expect_true(vs$ok, label = paste(name, "verify_solution"))
  .fork_objective(scen)
}

we_tech <- function(ceff = NULL, geff = NULL, weather = NULL, input = list(comm = "GAS"),
                    group = NULL) {
  newTechnology("EGAS", input = input, output = list(comm = "ELC"), group = group,
                region = "R1", cap2act = 1, ceff = ceff, geff = geff, weather = weather,
                capacity = data.frame(region = "R1", stock = 100))
}

# @covers mTechWeatherCinp2use mTechWeatherUse2cact mTechWeatherCact2cout depth=I
test_that("efficiency weather columns become coefficients and links", {
  tech <- we_tech(ceff = data.frame(comm = "GAS", cinp2use = 0.5),
                  weather = data.frame(weather = "WT", comm = "GAS", wcinp2use = 1.2))
  scen <- suppressMessages(suppressWarnings(
    interpolate_model(we_model("we_map", tech, we_demand()), name = "we_map", overwrite = TRUE)))
  p <- .gds(scen, "pTechWeatherCinp2use")
  expect_equal(p$value[p$tech == "EGAS" & p$comm == "GAS"], 1.2)
  m <- .gds(scen, "mTechWeatherCinp2use")
  expect_equal(nrow(m), 1L)
  expect_null(.gds(scen, "mTechWeatherUse2cact"))
})

# @covers eqTechSng2Sng pTechWeatherCinp2use depth=S backends=glpk
test_that("wcinp2use equals cinp2use scaled by the weather in each timeslice", {
  skip_if_no_solver()
  a <- we_objective("we_cinp_a", we_demand(),
    we_tech(ceff = data.frame(comm = "GAS", cinp2use = 0.5),
            weather = data.frame(weather = "WT", comm = "GAS", wcinp2use = 1)))
  b <- we_objective("we_cinp_b", we_demand(),
    we_tech(ceff = data.frame(comm = "GAS", timeslice = we_hrs, cinp2use = 0.5 * we_w)))
  expect_equal(a, b, tolerance = 1e-8)
  expect_false(is.na(a))
})

# @covers eqTechSng2Sng pTechWeatherUse2cact pTechWeatherCact2cout depth=S backends=glpk
test_that("wuse2cact and wcact2cout equal their efficiencies scaled by the weather", {
  skip_if_no_solver()
  for (col in c("use2cact", "cact2cout")) {
    w <- data.frame(weather = "WT", comm = "ELC"); w[[paste0("w", col)]] <- 1
    ca <- data.frame(comm = "ELC"); ca[[col]] <- 0.5
    cb <- data.frame(comm = "ELC", timeslice = we_hrs); cb[[col]] <- 0.5 * we_w
    a <- we_objective(paste0("we_", col, "_a"), we_demand(), we_tech(ceff = ca, weather = w))
    b <- we_objective(paste0("we_", col, "_b"), we_demand(), we_tech(ceff = cb))
    expect_equal(a, b, tolerance = 1e-8, label = col)
    expect_false(is.na(a))
  }
})

# @covers eqTechGrp2Sng pTechWeatherGinp2use pTechWeatherCinp2ginp depth=S backends=glpk
test_that("wginp2use and wcinp2ginp equal their efficiencies scaled by the weather", {
  skip_if_no_solver()
  grp <- list(input = list(comm = "GAS", group = "f"), group = list(group = "f"))
  a <- we_objective("we_ginp_a", we_demand(),
    we_tech(input = grp$input, group = grp$group,
            geff = data.frame(group = "f", ginp2use = 0.5),
            weather = data.frame(weather = "WT", group = "f", wginp2use = 1)))
  b <- we_objective("we_ginp_b", we_demand(),
    we_tech(input = grp$input, group = grp$group,
            geff = data.frame(group = "f", timeslice = we_hrs, ginp2use = 0.5 * we_w)))
  expect_equal(a, b, tolerance = 1e-8)
  a <- we_objective("we_cgin_a", we_demand(),
    we_tech(input = grp$input, group = grp$group,
            geff = data.frame(group = "f", ginp2use = 0.5),
            ceff = data.frame(comm = "GAS", cinp2ginp = 1),
            weather = data.frame(weather = "WT", comm = "GAS", wcinp2ginp = 1)))
  b <- we_objective("we_cgin_b", we_demand(),
    we_tech(input = grp$input, group = grp$group,
            geff = data.frame(group = "f", ginp2use = 0.5),
            ceff = data.frame(comm = "GAS", timeslice = we_hrs, cinp2ginp = we_w)))
  expect_equal(a, b, tolerance = 1e-8)
  expect_false(is.na(a))
})

# A gas plant that runs only in the first hour of each day; the second hour is
# served from storage, so the storage efficiencies set the gas burnt.
we_storage_case <- function(name, seff, weather = NULL) {
  gen <- newTechnology("EGAS", input = list(comm = "GAS"), output = list(comm = "ELC"),
                       region = "R1", cap2act = 1,
                       ceff = data.frame(comm = "GAS", cinp2use = 0.5),
                       af = data.frame(timeslice = we_hrs, af.up = c(1, 0, 1, 0)),
                       capacity = data.frame(region = "R1", stock = 100))
  stg <- newStorage("STG", commodity = "ELC", region = "R1", seff = seff, weather = weather,
                    capacity = data.frame(region = "R1", out.stock = 100, inp.stock = 100, stg.stock = 100))
  we_objective(name, we_demand(), gen, stg)
}

# @covers eqStorageLevel pStorageWeatherInpEff pStorageWeatherOutEff depth=S backends=glpk
test_that("inp.weff and out.weff equal the storage efficiencies scaled by the weather", {
  skip_if_no_solver()
  for (col in c("inp", "out")) {
    w <- data.frame(weather = "WT"); w[[paste0(col, ".weff")]] <- 1
    sa <- data.frame(inp.eff = 0.9, out.eff = 0.9)
    sb <- data.frame(timeslice = we_hrs, inp.eff = 0.9, out.eff = 0.9)
    sb[[paste0(col, ".eff")]] <- 0.9 * we_w
    a <- we_storage_case(paste0("we_s", col, "_a"), sa, w)
    b <- we_storage_case(paste0("we_s", col, "_b"), sb)
    expect_equal(a, b, tolerance = 1e-8, label = col)
    expect_false(is.na(a))
  }
})

# @covers eqImportTot pTradeWeatherIrEff depth=S backends=glpk
test_that("wteff equals the trade efficiency scaled by the source weather", {
  skip_if_no_solver()
  gen <- newTechnology("EGAS", input = list(comm = "GAS"), output = list(comm = "ELC"),
                       region = "R1", cap2act = 1,
                       ceff = data.frame(comm = "GAS", cinp2use = 0.5),
                       capacity = data.frame(region = "R1", stock = 100))
  trd <- function(trade = NULL, weather = NULL) {
    newTrade("TRD", commodity = "ELC", cap2act = 1,
             routes = data.frame(src = "R1", dst = "R2"),
             trade = trade, weather = weather,
             capacity = data.frame(cap.up = 100, stock = 100))
  }
  a <- we_objective("we_trd_a", gen, we_demand("R2"),
    trd(trade = data.frame(src = "R1", dst = "R2", teff = 0.9),
        weather = data.frame(weather = "WT", src = "R1", dst = "R2", wteff = 1)),
    region = c("R1", "R2"))
  b <- we_objective("we_trd_b", gen, we_demand("R2"),
    trd(trade = data.frame(src = "R1", dst = "R2", timeslice = we_hrs, teff = 0.9 * we_w)),
    region = c("R1", "R2"))
  expect_equal(a, b, tolerance = 1e-8)
  expect_false(is.na(a))
})

we_interp <- function(name, ...) {
  suppressMessages(suppressWarnings(
    interpolate_model(we_model(name, ...), name = name, overwrite = TRUE)))
}

# @covers mTechWeatherCinp2use mTechWeatherCact2cout depth=I
test_that("a non-positive coefficient, a gap in the series and a 0 under a divisor are errors", {
  expect_error(we_interp("we_neg", we_demand(),
    we_tech(ceff = data.frame(comm = "GAS", cinp2use = 0.5),
            weather = data.frame(weather = "WT", comm = "GAS", wcinp2use = -1))),
    "wcinp2use: the coefficient must be positive")
  gap <- newWeather("WG", timeframe = "DAYHOUR", region = "R1",
                    weather = data.frame(region = "R1", timeslice = we_hrs[1:2], wval = 0.9))
  expect_error(we_interp("we_gap", we_demand(), gap,
    we_tech(ceff = data.frame(comm = "GAS", cinp2use = 0.5),
            weather = data.frame(weather = "WG", comm = "GAS", wcinp2use = 1))),
    "no value at the timeslices")
  zero <- newWeather("WZ", timeframe = "DAYHOUR", region = "R1",
                     weather = data.frame(region = "R1", timeslice = we_hrs, wval = c(1, 0, 1, 1)))
  expect_error(we_interp("we_zero", we_demand(), zero,
    we_tech(ceff = data.frame(comm = "ELC", cact2cout = 1),
            weather = data.frame(weather = "WZ", comm = "ELC", wcact2cout = 1))),
    "wcact2cout: the weather series has a 0 value")
})

# @covers eqTechSng2Sng pTechWeatherCinp2use depth=S backends=glpk
test_that("with two weather years each year's operation reads its own series", {
  skip_if_no_solver()
  wy <- newWeather("WT", timeframe = "DAYHOUR", region = "R1",
                   weather = data.frame(wyear = rep(c(2019L, 2020L), each = 4), region = "R1",
                                        timeslice = rep(we_hrs, 2),
                                        wval = c(we_w, rev(we_w) * 0.9)))
  mod <- function(name) {
    newModel(name = name, calendar = we_cal(name), region = "R1", horizon = newHorizon(2025),
             discount = 0,
             repo = newRepository(paste0("repo_", name),
               newCommodity("ELC", timeframe = "DAYHOUR"), newCommodity("GAS"), wy,
               newSupply("SUP_GAS", commodity = "GAS", region = "R1", supply = data.frame(cost = 1)),
               we_demand(),
               we_tech(ceff = data.frame(comm = "GAS", cinp2use = 0.5),
                       weather = data.frame(weather = "WT", comm = "GAS", wcinp2use = 1))))
  }
  obj <- function(name, wyear) {
    scen <- suppressMessages(suppressWarnings(
      interpolate_model(mod(name), name = name, overwrite = TRUE, wyear = wyear)))
    .fork_objective(.fork_solve(scen, solver_options$glpk))
  }
  both <- obj("we_wy_both", c(2019, 2020))
  one <- c(obj("we_wy_19", 2019), obj("we_wy_20", 2020))
  expect_false(anyNA(c(both, one)))
  expect_false(isTRUE(all.equal(one[1], one[2])))
  expect_equal(both, mean(one), tolerance = 1e-8)
})
