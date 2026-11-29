# @covers .derive_storage_part_stock .stg_stock_from_ratios
#
# A fixed capacity ratio determines one storage part's stock from another's. An
# undeclared counterpart must be DERIVED, not read as a hard zero: through the
# ratio a zero pins the declared part to zero too, and the model goes infeasible
# with nothing naming the cause (TOPIA's STG_ELC, 2026-11-29).

test_that("inp.stock is derived from out.stock through inp2out.fx", {
  s <- newStorage(
    name = "STG", commodity = "ELC",
    capacity = data.frame(region = "R1", year = 2025, out.stock = 2),
    inp2out = data.frame(inp2out.fx = 0.5)
  )
  r <- energyRt:::.stg_stock_from_ratios(s)
  expect_equal(r$filled, 1L)
  expect_equal(as.data.frame(r$obj@capacity)$inp.stock, 1)
  expect_equal(as.data.frame(r$obj@capacity)$out.stock, 2)
})

test_that("out.stock is derived from inp.stock, the other direction", {
  s <- newStorage(
    name = "STG", commodity = "ELC",
    capacity = data.frame(region = "R1", year = 2025, inp.stock = 1),
    inp2out = data.frame(inp2out.fx = 0.5)
  )
  r <- energyRt:::.stg_stock_from_ratios(s)
  expect_equal(as.data.frame(r$obj@capacity)$out.stock, 2)
})

test_that("duration.fx derives the reservoir stock from the discharger", {
  s <- newStorage(
    name = "STG", commodity = "ELC",
    capacity = data.frame(region = "R1", year = 2025, out.stock = 2),
    duration = data.frame(duration.fx = 4)
  )
  r <- energyRt:::.stg_stock_from_ratios(s)
  expect_equal(as.data.frame(r$obj@capacity)$stg.stock, 8)
})

test_that("the whole triangle fills from one declared part", {
  s <- newStorage(
    name = "STG", commodity = "ELC",
    capacity = data.frame(region = "R1", year = 2025, out.stock = 2),
    inp2out = data.frame(inp2out.fx = 1),
    duration = data.frame(duration.fx = 4)
  )
  d <- as.data.frame(energyRt:::.stg_stock_from_ratios(s)$obj@capacity)
  expect_equal(d$inp.stock, 2)
  expect_equal(d$stg.stock, 8)
  expect_equal(d$out.stock, 2)
})

test_that("two declared parts that agree are left alone", {
  s <- newStorage(
    name = "STG", commodity = "ELC",
    capacity = data.frame(region = "R1", year = 2025,
                          out.stock = 2, inp.stock = 1),
    inp2out = data.frame(inp2out.fx = 0.5)
  )
  r <- energyRt:::.stg_stock_from_ratios(s)
  expect_equal(r$filled, 0L)
  expect_equal(as.data.frame(r$obj@capacity)$inp.stock, 1)
})

test_that("two declared parts that disagree are refused, naming the cell", {
  s <- newStorage(
    name = "STG", commodity = "ELC",
    capacity = data.frame(region = "R1", year = 2040,
                          out.stock = 1.4, inp.stock = 0),
    inp2out = data.frame(inp2out.fx = 1)
  )
  expect_error(energyRt:::.stg_stock_from_ratios(s),
               "region R1, year 2040")
  expect_error(energyRt:::.stg_stock_from_ratios(s),
               "disagree with inp2out[.]fx")
})

test_that("a ratio that is bounded but not fixed derives nothing", {
  s <- newStorage(
    name = "STG", commodity = "ELC",
    capacity = data.frame(region = "R1", year = 2025, out.stock = 2),
    inp2out = data.frame(inp2out.lo = 0.5, inp2out.up = 2)
  )
  r <- energyRt:::.stg_stock_from_ratios(s)
  expect_equal(r$filled, 0L)
  expect_true(is.na(as.data.frame(r$obj@capacity)$inp.stock))
})

test_that("a declaration with no stock at all is untouched", {
  s <- newStorage(
    name = "STG", commodity = "ELC",
    capacity = data.frame(region = "R1", year = 2025, out.cap.up = 5),
    inp2out = data.frame(inp2out.fx = 1)
  )
  r <- energyRt:::.stg_stock_from_ratios(s)
  expect_equal(r$filled, 0L)
})

test_that("a region-keyed ratio applies only where it is declared", {
  s <- newStorage(
    name = "STG", commodity = "ELC",
    capacity = data.frame(region = c("R1", "R2"), year = 2025,
                          out.stock = c(2, 3)),
    inp2out = data.frame(region = "R1", inp2out.fx = 0.5)
  )
  d <- as.data.frame(energyRt:::.stg_stock_from_ratios(s)$obj@capacity)
  expect_equal(d$inp.stock[d$region == "R1"], 1)
  expect_true(is.na(d$inp.stock[d$region == "R2"]))
})

test_that("a more specific ratio row wins over a wildcard", {
  s <- newStorage(
    name = "STG", commodity = "ELC",
    capacity = data.frame(region = c("R1", "R2"), year = 2025,
                          out.stock = 2),
    inp2out = data.frame(region = c(NA, "R2"), inp2out.fx = c(1, 0.25))
  )
  d <- as.data.frame(energyRt:::.stg_stock_from_ratios(s)$obj@capacity)
  expect_equal(d$inp.stock[d$region == "R1"], 2)
  expect_equal(d$inp.stock[d$region == "R2"], 0.5)
})
