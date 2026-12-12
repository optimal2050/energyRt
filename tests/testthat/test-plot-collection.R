# @covers plot_object_collection autoplot.repository autoplot.model .autoplot_container_type depth=I

# The collection chart. `autoplot()` had 24 per-class methods, every one of
# them drawing a single object, so several declarations of one parameter could
# not be compared -- the case being two demand objects on one commodity, which
# the balance adds and `pDemand` keys separately, so there is nothing to merge
# and nothing to draw them with.
#
# It is the two `getData()` calls of `plot_process_year()` against a container:
# given data to points, its interpolation to lines, with the object as the
# series key instead of the parameter.

pc_repo <- function(second_demand = FALSE) {
  objs <- list(
    newCommodity("ELC", unit = "GWh"),
    newCommodity("COA", unit = "PJ"),
    newDemand("DEM_A", commodity = "ELC", unit = "GWh",
              demand = data.frame(region = "R1", year = c(2020, 2030),
                                  demand = c(10, 20))),
    newSupply("SUP_COA", commodity = "COA",
              supply = data.frame(region = "R1", year = c(2020, 2030),
                                  ava.up = c(100, 200))),
    newTechnology("ECOA", input = list(comm = "COA"),
                  output = list(comm = "ELC"),
                  capacity = data.frame(region = "R1", year = c(2020, 2030),
                                        cap.up = c(5, 9)))
  )
  if (second_demand) {
    objs <- c(objs, list(
      newDemand("DEM_B", commodity = "ELC", unit = "GWh",
                demand = data.frame(region = "R1", year = c(2020, 2030),
                                    demand = c(1, 2)))))
  }
  do.call(newRepository, c("pc", objs))
}

test_that("a container still draws process windows by default", {
  skip_if_not_installed("ggplot2")
  p <- ggplot2::autoplot(pc_repo())
  expect_s3_class(p, "ggplot")
})

test_that("class = and comm = draw the object collection", {
  skip_if_not_installed("ggplot2")
  p <- ggplot2::autoplot(pc_repo(), class = "demand", comm = "ELC")
  expect_s3_class(p, "ggplot")
  # points for the given data, and a line layer for the interpolation
  expect_gte(length(p$layers), 2L)
})

test_that("each object is its own series", {
  skip_if_not_installed("ggplot2")
  one <- ggplot2::ggplot_build(ggplot2::autoplot(pc_repo(FALSE), class = "demand"))
  two <- ggplot2::ggplot_build(ggplot2::autoplot(pc_repo(TRUE), class = "demand"))
  n <- function(b) length(unique(b$data[[length(b$data)]]$colour))
  expect_equal(n(one), 1L)
  expect_equal(n(two), 2L)
})

test_that("the collection reads the same two getData passes as one object", {
  repo <- pc_repo()
  dem <- getObject(repo, class = "demand")[["DEM_A"]]
  coll <- getData(repo, class = "demand", merge = TRUE, process = TRUE,
                  interpolate = FALSE)
  solo <- getData(dem, merge = TRUE, process = TRUE, interpolate = FALSE)
  expect_equal(nrow(coll), nrow(solo))
  expect_equal(sum(coll$value), sum(solo$value))
  # and the interpolated pass expands over the grid rather than filtering to it
  itp <- getData(repo, class = "demand", merge = TRUE, interpolate = TRUE,
                 years = 2020:2030)
  expect_setequal(sort(unique(itp$year)), 2020:2030)
})

test_that("by = names the series column and is refused when absent", {
  skip_if_not_installed("ggplot2")
  p <- ggplot2::autoplot(pc_repo(), class = c("demand", "supply"), by = "class")
  expect_s3_class(p, "ggplot")
  expect_error(ggplot2::autoplot(pc_repo(), class = "demand", by = "nonsuch"),
               "not a column of the selection")
})

test_that("type = windows with collection filters is a contradiction", {
  skip_if_not_installed("ggplot2")
  expect_error(ggplot2::autoplot(pc_repo(), type = "windows", class = "demand"),
               "reads none")
  # explicit `type = "objects"` needs no filters
  expect_s3_class(ggplot2::autoplot(pc_repo(), type = "objects"), "ggplot")
})

test_that("objects declaring different units get a facet per unit", {
  skip_if_not_installed("ggplot2")
  # `ava.up` of a PJ supply and of a km2 supply would share one facet
  repo <- newRepository(
    "u",
    newCommodity("COA", unit = "PJ"),
    newCommodity("LAND", unit = "km2"),
    newSupply("SUP_COA", commodity = "COA", unit = "PJ",
              supply = data.frame(region = "R1", year = 2020, ava.up = 1)),
    newSupply("SUP_LAND", commodity = "LAND", unit = "km2",
              supply = data.frame(region = "R1", year = 2020, ava.up = 2)))
  p <- ggplot2::autoplot(repo, class = "supply")
  b <- ggplot2::ggplot_build(p)
  expect_setequal(as.character(b$layout$layout$base),
                  c("ava [PJ]", "ava [km2]"))
})

test_that("an empty selection returns NULL rather than erroring", {
  skip_if_not_installed("ggplot2")
  expect_null(suppressMessages(ggplot2::autoplot(pc_repo(), class = "storage")))
})

test_that("the model method behaves like the repository method", {
  skip_if_not_installed("ggplot2")
  mod <- newModel("m", data = pc_repo(), region = "R1")
  expect_s3_class(ggplot2::autoplot(mod, class = "demand", comm = "ELC"), "ggplot")
  expect_s3_class(ggplot2::autoplot(mod), "ggplot")
})
