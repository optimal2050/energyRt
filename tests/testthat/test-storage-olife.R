# The operational life of a storage in the model: capacity leaves when its life
# ends, and stays when the life is infinite. One battery of a fixed size, five
# yearly milestones, demand 1 in the discharging slice only.

so_model <- function(vintage, region = "R1", years = 2020:2024, name = "so",
                     intervals = rep(1, length(years)),
                     invcost = data.frame(stg.invcost = 60, out.invcost = 60)) {
  cal <- newCalendar(timetable = make_timetable(
    struct = list(HF = c(CHG = 0.5, DIS = 0.5))))
  BTR <- newStorage("BTR", commodity = "ELC", duration = 1,
                    vintage = vintage,
                    invcost = invcost)
  newModel(
    name = name, region = region, discount = 0.05, calendar = cal,
    horizon = newHorizon(years, intervals = intervals),
    repo = newRepository("so_repo",
      newCommodity("ELC", timeframe = "HF"),
      newSupply("SUP", commodity = "ELC", supply = data.frame(
        timeslice = c("CHG", "DIS"), ava.up = c(1e6, 0), cost = 1)),
      BTR,
      newDemand("DEM", commodity = "ELC",
                demand = data.frame(region = region, timeslice = "DIS",
                                    demand = 1))))
}

so_solve <- function(mod, engine = "glpk") {
  suppressMessages(suppressWarnings(solve_scenario(
    interpolate_model(mod, name = mod@name, ondisk = FALSE, verbose = FALSE),
    solver = solver_options[[engine]], force = TRUE)))
}

# years with a value, by region
so_years <- function(s, var, region = "R1") {
  d <- as.data.frame(getData(s, var, merge = TRUE, process = FALSE))
  sort(d$year[d$region == region & d$value > 1e-9])
}

so_inf <- function(s) {
  as.data.frame(s@modInp@parameters$mStorageOlifeInf@data)
}

# @covers mStorageOlifeInf pStorageOlife depth=S backends=glpk
test_that("a storage is rebuilt when its life ends", {
  skip_if_no_solver()
  s <- so_solve(so_model(data.frame(olife = 2L), name = "so_f"))
  expect_equal(nrow(so_inf(s)), 0L)
  for (v in c("vStorageOutNewCap", "vStorageStgNewCap", "vStorageInpNewCap")) {
    y <- tryCatch(so_years(s, v), error = function(e) NULL)
    if (length(y)) expect_equal(y, c(2020, 2022, 2024), info = v)
  }
  expect_equal(so_years(s, "vStorageOutCap"), 2020:2024)
  expect_equal(so_years(s, "vStoragePhaseOut"), c(2022, 2024))
})

test_that("a storage with an infinite life is built once", {
  skip_if_no_solver()
  s <- so_solve(so_model(data.frame(olife = Inf), name = "so_i"))
  expect_equal(so_inf(s)$stg, "BTR")
  expect_equal(so_years(s, "vStorageOutNewCap"), 2020)
  expect_equal(so_years(s, "vStorageOutCap"), 2020:2024)
})

test_that("the life of a storage is read by region", {
  skip_if_no_solver()
  s <- so_solve(so_model(data.frame(region = c("R1", "R2"), olife = c(2, Inf)),
                         region = c("R1", "R2"), name = "so_r"))
  expect_equal(so_inf(s)$region, "R2")
  expect_equal(so_years(s, "vStorageOutNewCap", "R1"), c(2020, 2022, 2024))
  expect_equal(so_years(s, "vStorageOutNewCap", "R2"), 2020)
})

# @covers mStorageOlifeInf pStorageOlife depth=S backends=glpk,mm,julia,pyomo
test_that("the life of a storage agrees across the backends", {
  skip_if_tier_below("cross")
  skip_if_no_solver()
  for (engine in c("mm_highs", "julia_highs", "pyomo_highs")) {
    s <- so_solve(so_model(data.frame(olife = 2L), name = "so_x"), engine)
    expect_equal(so_years(s, "vStorageOutNewCap"), c(2020, 2022, 2024),
                 info = engine)
    s <- so_solve(so_model(data.frame(olife = Inf), name = "so_xi"), engine)
    expect_equal(so_years(s, "vStorageOutNewCap"), 2020, info = engine)
  }
})

# The life is in years, not in milestones (2020, 2025, 2034, 2044, 2050): every
# part with a capacity of its own, built in 2020 for 20 years, is gone by 2044.
# @covers mStorageOlifeInf pStorageOlife depth=S backends=glpk,mm,julia,pyomo
test_that("every part of a storage retires in years when milestones are apart", {
  skip_if_tier_below("cross")
  skip_if_no_solver()
  mod <- so_model(data.frame(olife = 20L), name = "so_w",
                  years = c(2020, 2030, 2040, 2050), intervals = rep(10, 4),
                  invcost = data.frame(stg.invcost = 60, out.invcost = 60,
                                       inp.invcost = 60))
  for (engine in c("glpk", "mm_highs", "julia_highs", "pyomo_highs")) {
    s <- so_solve(mod, engine)
    for (v in c("vStorageOutNewCap", "vStorageInpNewCap",
                "vStorageStgNewCap")) {
      expect_equal(so_years(s, v), c(2020, 2044), info = paste(engine, v))
    }
  }
})
