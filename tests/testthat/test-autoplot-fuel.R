# The fuel mix of a solved scenario: its axis names the fuels' own unit, and
# the fuels take the colours of their carriers.

fm_solve <- function(gas_unit = "PJ", region = "R1") {
  plant <- function(name, fuel, unit) newTechnology(name,
    input = list(comm = fuel, unit = unit),
    output = list(comm = "ELC", unit = "GWh"),
    capacity = data.frame(stock = 1, cap.up = 1), olife = 30)
  mod <- newModel("fm", region = region, discount = 0,
    calendar = newCalendar(timetable = make_timetable(
      struct = list(ANNUAL = "ANNUAL"))),
    horizon = newHorizon(2030),
    repo = newRepository("fm_repo",
      newCommodity("ELC", unit = "GWh"),
      newCommodity("COA", unit = "PJ"),
      newCommodity("GAS", unit = gas_unit),
      newSupply("SUP_COA", commodity = "COA", supply = list(cost = 1)),
      newSupply("SUP_GAS", commodity = "GAS", supply = list(cost = 2)),
      plant("ECOA", "COA", "PJ"), plant("EGAS", "GAS", gas_unit),
      newDemand("DEM_ELC", commodity = "ELC", demand = list(demand = 2))))
  suppressMessages(suppressWarnings(solve_scenario(
    interpolate_model(mod, name = "fm", ondisk = FALSE, verbose = FALSE),
    solver = solver_options$glpk, force = TRUE)))
}

test_that("a fuel mix is drawn in the unit and the colours of the fuels", {
  skip_if_not_installed("ggplot2")
  skip_if_no_solver()
  s <- fm_solve()
  p <- autoplot(s, "fuel", fill = "comm")
  expect_equal(p$labels$y, "fuel input, PJ")
  expect_setequal(as.character(p$data$comm), c("COA", "GAS"))
  expect_equal(autoplot(s, "fuel")$labels$y, "fuel input, PJ")
  expect_equal(autoplot(s)$labels$y, "ELC output, GWh")

  skip_if_not_installed("energypal")
  got <- unique(ggplot2::layer_data(p)$fill)
  expect_setequal(got, unname(.process_colours(s, c("COA", "GAS"), "carriers")))
})

test_that("fuels of several units are all named on the axis", {
  skip_if_not_installed("ggplot2")
  skip_if_no_solver()
  p <- autoplot(fm_solve("GWh"), "fuel", fill = "comm")
  expect_equal(p$labels$y, "fuel input, GWh and PJ")
})

test_that("without region panels the bars and the demand are totals", {
  skip_if_not_installed("ggplot2")
  skip_if_no_solver()
  s <- fm_solve(region = c("R1", "R2"))
  one <- autoplot(s, facet = "none")
  expect_equal(nrow(ggplot2::ggplot_build(one)$layout$layout), 1L)
  expect_equal(sum(one$data$value), 4)
  expect_equal(one$layers[[2]]$data$value, 4)
  two <- autoplot(s)
  expect_equal(nrow(ggplot2::ggplot_build(two)$layout$layout), 2L)
  expect_equal(two$layers[[2]]$data$value, c(2, 2))
})
