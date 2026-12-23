# =========================================================================== #
# Gaps in a weather series: one rule for every class that reads weather. Each
# timeslice and region a process reads needs a value there or in a coarser one,
# unless the series states the value of its gaps (test-weather-defval.R).
#
# @covers pWeather mWeatherRegionAt depth=I
# =========================================================================== #

for (rd in names(wg_reader)) {
  local({
    rd <- rd
    test_that(paste0(rd, ": a timeslice missing in one region is an error"), {
      one <- wg_rows()
      one <- one[!(one$timeslice == "SUM" & one$region == "R1"), ]
      expect_error(wg_interp(wg_model(rd, one)),
                   "'OBJ'.* in R1: weather 'W', 1 of 2 timeslices \\(SUM\\)")
    })
    test_that(paste0(rd, ": a series finer than what reads it is an error"), {
      expect_error(wg_interp(wg_model(rd, wg_fine(), "PART")), "series is finer")
    })
  })
}

for (rd in c("technology", "storage", "trade", "supply", "demand", "import", "export")) {
  local({
    rd <- rd
    test_that(paste0(rd, ": a missing region is an error"), {
      # the region a process reads: for a trade, the source of the route
      other <- if (rd == "trade") "R2" else "R1"
      expect_error(wg_interp(wg_model(rd, wg_rows(region = other))), "cannot be resolved")
    })
  })
}

test_that("a timeslice missing in every region is an error", {
  expect_error(wg_interp(wg_model("supply", wg_rows("WIN"))), "no value at the timeslices")
})

test_that("a gap in one weather year is an error naming the year", {
  w <- rbind(cbind(wg_rows(), wyear = 2019L), cbind(wg_rows("WIN"), wyear = 2020L))
  expect_error(wg_interp(wg_model("supply", w), wyear = 2019:2020), "weather year 2020")
})
