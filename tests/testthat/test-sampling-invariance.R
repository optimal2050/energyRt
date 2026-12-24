# =========================================================================== #
# Timeslice-sampling contract for ANNUAL-quantity couplings.
#
# test-subset_slices.R establishes the base check: on grouped-identical data
# a weighted sample (year_fraction < 1, top-slice weight 1/yf) reproduces
# the full objective exactly. This file pins the two halves of the timeframe
# contract around that:
#   (a) per-slice variables are RAW -- operation at native resolution,
#       identical between full and sampled calendars, so hourly/seasonal
#       operation stays visible and directly constrainable;
#   (b) sums that cross into the ANNUAL timeframe carry the annualisation
#       weight (child/parent weight ratio; a no-op on a full calendar).
# (b) is carried by the top slice being full-year magnitude (share =
# weight = 1) and by pTimesliceAgg -- the child/parent weight ratio, 1
# everywhere except 1/year_fraction into the top slice -- applied in every
# fine -> coarse aggregation; the totals chain gives each commodity cells at
# every ancestor level, while balances stay at the commodity's own level.
#
# Fixture: one year, four identical seasons; sampled twin keeps two seasons
# (year_fraction = 1/2), so any weight defect shows as an exact factor 2.
# =========================================================================== #

sv_seasons <- c("WIN", "SPR", "SUM", "AUT")

sv_cal <- function(keep = sv_seasons, name = "svfull") {
  tt <- make_timetable(struct = list(ANNUAL = "ANNUAL", SEASON = sv_seasons))
  tt1 <- tt[tt$SEASON %in% keep, ]
  newCalendar(timetable = tt1, name = name,
              year_fraction = sum(tt1$share))
}

# One year, one region. ELC is seasonal (10 per season); GAS carries a unit
# CO2 factor; HEA is ANNUAL for the annual-process test.
sv_model <- function(..., cal, name = "sv", fuel_cost = 1) {
  newModel(
    name = name, desc = "", calendar = cal, region = "R1",
    horizon = newHorizon(2020), discount = 0,
    repo = newRepository(
      paste0("repo_", name),
      newCommodity("GAS", timeframe = "ANNUAL",
                   emis = data.frame(comm = "CO2", emis = 1)),
      newCommodity("BIO", timeframe = "ANNUAL"),
      newCommodity("CO2", timeframe = "ANNUAL"),
      newCommodity("ELC", timeframe = "SEASON"),
      newSupply("SUP_GAS", commodity = "GAS",
                supply = data.frame(region = "R1", cost = fuel_cost)),
      newSupply("SUP_BIO", commodity = "BIO",
                supply = data.frame(region = "R1", cost = 0)),
      newDemand("DEM_ELC", commodity = "ELC",
                demand = data.frame(region = "R1", timeslice = sv_seasons,
                                    demand = 10)),
      ...
    )
  )
}

sv_tech <- function(name = "E1", input_comm = "GAS", ...) {
  newTechnology(
    name, input = list(comm = input_comm, combustion = 1), output = list(comm = "ELC"),
    ceff = data.frame(comm = input_comm, cinp2use = 1),
    cap2act = 1, vintage = data.frame(olife = 100L), ...
  )
}

# Demand rows exist for all four seasons; the sampled calendar serves only
# the kept ones, weighted back to a full year.
sv_solve <- function(mod, name) {
  scen <- suppressMessages(suppressWarnings(
    interpolate_model(mod, name = name, ondisk = FALSE)
  ))
  suppressMessages(suppressWarnings(
    solve_scenario(scen, solver = solver_options$glpk, wait = TRUE,
                   tmp.del = TRUE, force = TRUE)
  ))
}

sv_obj <- function(sol) {
  sum(suppressMessages(getData(sol, "vObjective", merge = TRUE))$value)
}

# ---------------------------------------------------------------------------
test_that("per-slice operation is raw; annual emission totals annualise", {
  skip_if_no_solver()
  # dirty tech serves 10/season at emis 1. Contract (a): seasonal fuel use
  # on the slices PRESENT in the sample is identical to the full calendar
  # (raw operation, no weight). Contract (b): the ANNUAL total vEmsFuelTot
  # reads 40 on both calendars (weights annualise the sample).
  mk <- function(cal, nm) sv_model(
    sv_tech(capacity = data.frame(cap.fx = 40)), cal = cal, name = nm)
  ems <- function(sol)
    sum(suppressMessages(getData(sol, "vEmsFuelTot", merge = TRUE))$value)
  inp_win <- function(sol) {
    d <- suppressMessages(getData(sol, "vTechInp", merge = TRUE, process = FALSE))
    sum(d$value[d$tech == "E1" & d$timeslice == "WIN"])
  }
  s_full <- sv_solve(mk(sv_cal(), "svef"), "svef")
  s_half <- sv_solve(mk(sv_cal(c("WIN", "SUM"), "svhalf"), "sveh"), "sveh")
  expect_equal(inp_win(s_full), 10, tolerance = 1e-9)
  expect_equal(inp_win(s_half), inp_win(s_full), tolerance = 1e-9,
               info = "raw per-slice operation, sampled slice == full")
  expect_equal(ems(s_full), 40, tolerance = 1e-9)
  expect_equal(ems(s_half), ems(s_full), tolerance = 1e-9,
               info = "annualised emissions, yf = 1/2 sample vs full")
})

# ---------------------------------------------------------------------------
test_that("an annual CO2 cap binds identically on a sampled calendar", {
  skip_if_no_solver()
  # dirty (fuel 1, emis 1) vs clean (varom 5); demand 40/yr; cap 16/yr.
  # Optimum splits dirty 16 / clean 24 -> objective 16x1 + 24x5 = 136,
  # full and sampled alike. A cap row missing the annualisation weight
  # loosens to 2x on the half-year sample (objective drops toward 40).
  cap <- newConstraint(
    name = "CO2CAP", eq = "<=",
    for.each = data.frame(year = 2020, comm = "CO2"),
    term1 = list(variable = "vEmsFuelTot"),
    rhs = data.frame(year = 2020, rhs = 16),
    defVal = Inf)
  mk <- function(cal, nm) sv_model(
    sv_tech(capacity = data.frame(cap.fx = 40)),
    sv_tech(name = "ECLN", input_comm = "BIO",
            varom = data.frame(varom = 5),
            capacity = data.frame(cap.fx = 40)),
    cap, cal = cal, name = nm)
  o_full <- sv_obj(sv_solve(mk(sv_cal(), "svcf"), "svcf"))
  o_half <- sv_obj(sv_solve(mk(sv_cal(c("WIN", "SUM"), "svch"), "svch"),
                            "svch"))
  expect_equal(o_full, 136, tolerance = 1e-9)
  expect_equal(o_half, o_full, tolerance = 1e-9,
               info = "capped objective, yf = 1/2 sample vs full")
})

# ---------------------------------------------------------------------------
test_that("ANNUAL-timeframe processes are sampling-invariant", {
  skip_if_no_solver()
  # A fully ANNUAL chain (GAS -> HEA, annual demand 10, invcost 7): capacity,
  # investment and objective must not depend on the calendar sample. A
  # missing annualisation weight at the ANNUAL level inflates capacity and
  # objective by exactly 1/yf.
  mk <- function(cal, nm) newModel(
    name = nm, desc = "", calendar = cal, region = "R1",
    horizon = newHorizon(2020), discount = 0,
    repo = newRepository(
      paste0("repo_", nm),
      newCommodity("GAS", timeframe = "ANNUAL"),
      newCommodity("HEA", timeframe = "ANNUAL"),
      newSupply("SUP_GAS", commodity = "GAS",
                supply = data.frame(region = "R1", cost = 1)),
      newDemand("DEM_HEA", commodity = "HEA",
                demand = data.frame(region = "R1", demand = 10)),
      newTechnology("EANN", input = list(comm = "GAS", combustion = 1),
                    output = list(comm = "HEA"),
                    ceff = data.frame(comm = "GAS", cinp2use = 1),
                    cap2act = 1, vintage = data.frame(olife = 100L),
                    invcost = data.frame(invcost = 7))
    )
  )
  cap_of <- function(sol) {
    d <- suppressMessages(getData(sol, "vTechCap", merge = TRUE, process = FALSE))
    max(d$value[d$tech == "EANN"])
  }
  s_full <- sv_solve(mk(sv_cal(), "svaf"), "svaf")
  s_half <- sv_solve(mk(sv_cal(c("WIN", "SUM"), "svah"), "svah"), "svah")
  expect_equal(cap_of(s_full), 10, tolerance = 1e-9)
  expect_equal(cap_of(s_half), cap_of(s_full), tolerance = 1e-9,
               info = "ANNUAL tech capacity, yf = 1/2 sample vs full")
  expect_equal(sv_obj(s_half), sv_obj(s_full), tolerance = 1e-9,
               info = "ANNUAL chain objective, yf = 1/2 sample vs full")
})

# ---------------------------------------------------------------------------
test_that("sub-annual commodities carry annualized top-level totals", {
  skip_if_no_solver()
  # the totals chain gives every commodity coarse-level cells: the ANNUAL
  # vOutTot row of a seasonal commodity reads the full-year total on both
  # calendars, while the per-slice rows stay raw.
  mk <- function(cal, nm) sv_model(
    sv_tech(capacity = data.frame(cap.fx = 40)), cal = cal, name = nm)
  tot <- function(sol, ts) {
    d <- suppressMessages(getData(sol, "vOutTot", merge = TRUE,
                                  timeframe = "all"))
    sum(d$value[d$comm == "ELC" & as.character(d$timeslice) == ts])
  }
  s_full <- sv_solve(mk(sv_cal(), "svtf"), "svtf")
  s_half <- sv_solve(mk(sv_cal(c("WIN", "SUM"), "svth"), "svth"), "svth")
  expect_equal(tot(s_full, "ANNUAL"), 40, tolerance = 1e-6)
  expect_equal(tot(s_half, "ANNUAL"), 40, tolerance = 1e-6,
               info = "annualized ANNUAL companion row on the sample")
  expect_equal(tot(s_half, "WIN"), 10, tolerance = 1e-6,
               info = "raw per-slice row unchanged")
})

# ---------------------------------------------------------------------------
test_that("nested regions compose with the annualized top level", {
  skip_if_not_installed("geoscales")
  skip_if_no_solver()
  # region + timeslice corner: a nation-balanced ANNUAL commodity fed by a
  # seasonal chain in one child region. Region roll-up is a plain extensive
  # sum; the timeslice ratio must apply exactly once.
  gs <- geoscales::geoscale_from_leaftable(
    data.frame(nation = "NAT", region = c("R1", "R2")),
    geoframes = c("nation", "region"), key = "region", name = "svg")
  mk <- function(cal, nm) {
    m <- newModel(
      name = nm, desc = "", calendar = cal, region = c("R1", "R2"),
      horizon = newHorizon(2020), discount = 0,
      repo = newRepository(
        paste0("repo_", nm),
        newCommodity("GAS", timeframe = "ANNUAL"),
        newCommodity("ELC", timeframe = "SEASON"),
        newCommodity("STL", timeframe = "ANNUAL", geoframe = "nation"),
        newSupply("SUP_GAS", commodity = "GAS",
                  supply = data.frame(region = c("R1", "R2"), cost = 1)),
        newDemand("DEM_ELC", commodity = "ELC",
                  demand = data.frame(region = rep(c("R1", "R2"), each = 4),
                                      timeslice = rep(sv_seasons, 2),
                                      demand = 10)),
        newDemand("DEM_STL", commodity = "STL", region = "NAT",
                  demand = data.frame(region = "NAT", demand = 5)),
        sv_tech(name = "E1"),
        newTechnology("MILL", input = list(comm = "ELC"),
                      output = list(comm = "STL"), region = "R1",
                      ceff = data.frame(comm = "ELC", cinp2use = 1),
                      cap2act = 1, vintage = data.frame(olife = 100L))
      ))
    setGeoscale(m, gs)
  }
  # ELC 80/yr + 5/yr milled to STL -> 85 units of GAS at cost 1
  s_full <- sv_solve(mk(sv_cal(), "svnf"), "svnf")
  s_half <- sv_solve(mk(sv_cal(c("WIN", "SUM"), "svnh"), "svnh"), "svnh")
  expect_equal(sv_obj(s_full), 85, tolerance = 1e-6)
  expect_equal(sv_obj(s_half), sv_obj(s_full), tolerance = 1e-6,
               info = "nation-ANNUAL corner, yf = 1/2 sample vs full")
  # full region x timeframe lattice: ELC never declares a geoframe, yet its
  # national annual total exists and annualizes on the sample
  nat <- function(sol) {
    d <- suppressMessages(getData(sol, "vOutTot", merge = TRUE,
                                  timeframe = "all"))
    sum(d$value[d$comm == "ELC" & d$region == "NAT" &
                  as.character(d$timeslice) == "ANNUAL"])
  }
  expect_equal(nat(s_full), 85, tolerance = 1e-6)
  expect_equal(nat(s_half), nat(s_full), tolerance = 1e-6,
               info = "vOutTot[ELC, NAT, ANNUAL], sample vs full")
})
