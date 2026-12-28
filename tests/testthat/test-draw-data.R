# =========================================================================== #
# draw() of a commodity and a weather: the shape, the parameters written in it,
# the arrows of emissions and aggregates, the curve, and the tiers.
# =========================================================================== #

dd_grab <- function(expr) {
  grDevices::pdf(NULL, width = 6, height = 4)
  on.exit(grDevices::dev.off(), add = TRUE)
  grid::grid.newpage()
  force(expr)
  out <- list(text = character(), class = character(), fill = character())
  walk <- function(x) {
    out$class <<- c(out$class, class(x)[1])
    if (inherits(x, "circle")) out$fill <<- c(out$fill, x$gp$fill)
    if (inherits(x, "text")) {
      out$text <<- c(out$text, unlist(strsplit(as.character(x$label), "\n")))
    }
    for (ch in x$children) walk(ch)
  }
  walk(grid::grid.grab())
  out
}

dd_coal <- function() {
  newCommodity("COAL", desc = "Coal", unit = "PJ", timeframe = "ANNUAL",
    cluster = data.frame(cluster = c("HRD", "LIG"), desc = c("hard", "lignite")),
    emis = data.frame(cluster = c("HRD", "LIG"), comm = "CO2", unit = "kt/PJ",
                      emis = c(94.6, 101)))
}

test_that("a commodity is a circle with its parameters", {
  g <- dd_grab(draw(newCommodity("STL", desc = "Steel", unit = "kt",
    timeframe = "ANNUAL", geoframe = "nation", limtype = "FX")))
  expect_equal(sum(g$class == "circle"), 1L)
  expect_false("lines" %in% g$class)
  expect_true(all(c("STL", "Steel", "unit: kt", "timeframe: ANNUAL",
                    "geoframe: nation", "limtype: FX") %in% g$text))
  # an unset slot leaves no line
  bare <- dd_grab(draw(newCommodity("X")))
  expect_false(any(grepl("unit|timeframe|geoframe", bare$text)))
})

test_that("emissions leave a commodity, its members are small circles", {
  g <- dd_grab(draw(newCommodity("GHG", unit = "kt",
    agg = data.frame(comm = c("CO2", "CH4"), agg = c(1, 28), unit = "kt/t"),
    emis = data.frame(comm = "SOX", emis = 0.25))))
  # a line per member and per emission; the commodity, two members, one mark
  expect_equal(sum(g$class == "lines"), 3L)
  expect_equal(sum(g$class == "circle"), 4L)
  expect_true(all(c("CO2", "CH4", "x 28 kt/t", "SOX", "0.25") %in% g$text))
  e <- dd_grab(draw(newCommodity("COA", unit = "PJ",
    emis = data.frame(comm = "CO2", unit = "kt/PJ", emis = 94.6))))
  # the unit of the other commodity comes from its side of the rate
  expect_true(all(c("CO2 (kt)", "94.6 kt/PJ") %in% e$text))
  many <- dd_grab(draw(newCommodity("ALL",
    agg = data.frame(comm = sprintf("M%02d", 1:12), agg = 1:12))))
  expect_equal(sum(many$class == "circle"), 9L)
  expect_true(all(c("M07", "+5") %in% many$text))
  expect_false("M08" %in% many$text)
})

test_that("an aggregate has its own colour, its members that of a commodity", {
  comm <- dd_grab(draw(newCommodity("CO2")))$fill
  ghg <- newCommodity("GHG", agg = data.frame(comm = c("CO2", "CH4"), agg = c(1, 28)))
  fill <- dd_grab(draw(ghg))$fill
  expect_equal(sum(fill == comm), 2L)
  expect_equal(sum(fill != comm), 1L)
  expect_equal(dd_grab(draw(ghg, box_fill = "white"))$fill, rep("white", 3))
})

test_that("each emission of a commodity starts with the combustion mark", {
  gas <- newCommodity("GAS", emis = data.frame(comm = c("CO2", "CH4"),
                                               emis = c(0.2, 0.001)))
  g <- dd_grab(draw(gas))
  # the commodity itself and a mark per emission, a flame being two shapes
  expect_equal(sum(g$class == "circle"), 3L)
  expect_equal(sum(g$class == "xspline"), 4L)
  plain <- dd_grab(draw(gas, icons = FALSE))
  expect_equal(sum(plain$class == "circle"), 3L)
  expect_equal(sum(plain$class == "xspline"), 0L)
  agg <- dd_grab(draw(newCommodity("GHG", agg = data.frame(comm = "CO2", agg = 1))))
  expect_equal(sum(agg$class == "xspline"), 0L)
})

test_that("a commodity is drawn one tier at a time", {
  first <- dd_grab(draw(dd_coal()))$text
  expect_true("94.6 kt/PJ" %in% first)
  expect_false("101 kt/PJ" %in% first)
  expect_true(any(grepl("(1 of 2)", first, fixed = TRUE)))
  expect_true("101 kt/PJ" %in% dd_grab(draw(dd_coal(), cluster = "LIG"))$text)
  both <- dd_grab(draw(dd_coal(), cluster = "all"))
  # two tiers, each with the mark of its emission
  expect_equal(sum(both$class == "circle"), 4L)
  expect_error(draw(dd_coal(), cluster = "PEAT"), "PEAT")
})

test_that("a weather is a pointed rectangle with its parameters", {
  g <- dd_grab(draw(newWeather("WSOL", desc = "Solar", timeframe = "HOUR",
    weather = data.frame(region = rep(c("R1", "R2"), each = 4),
                         wyear = c(2019, 2022, 2023, 2025),
                         timeslice = "h01", wval = 0:7 / 7))))
  expect_equal(sum(g$class == "polygon"), 1L)
  expect_false("lines" %in% g$class)
  expect_true(all(c("WSOL", "Solar", "timeframe: HOUR", "wval: [0,1]",
                    "region: R1, R2", "wyear: 2019, 2022, 2023, 2025") %in%
                    g$text))
  trend <- dd_grab(draw(newWeather("WAGE", timeframe = "ANNUAL",
    weather = data.frame(year = c(2025, 2050), wval = c(1, 0.9)))))
  expect_true("year: 2025, 2050" %in% trend$text)
  # a key without values leaves no line
  bare <- dd_grab(draw(newWeather("W0")))
  expect_false(any(grepl("region|year|wval", bare$text)))
})

test_that("a long vector is wrapped, then cut with its length", {
  expect_equal(.draw_values(c(2025, 2019:2022, NA, 2024)),
               c("2019:2022", "2024", "2025"))
  grDevices::pdf(NULL, width = 6, height = 4)
  on.exit(grDevices::dev.off())
  grid::grid.newpage()
  v <- sprintf("R%02d", 1:60)
  l <- .draw_vector_lines("region", v, width = 0.35, fontsize = 8)
  expect_length(l, 3L)
  expect_match(l[3], "... (60)", fixed = TRUE)
  whole <- .draw_vector_lines("region", v[1:12], width = 0.35, fontsize = 8)
  expect_equal(paste(whole, collapse = " "),
               paste("region:", paste(v[1:12], collapse = ", ")))
})

test_that("a weather keeps the rows of one tier and the rows of all", {
  w <- newWeather("WWIN", cluster = data.frame(cluster = c("A", "B")),
    weather = data.frame(cluster = c("A", "A", "B", "B", NA),
                         region = c("R1", "R1", "R1", "R1", "R2"),
                         timeslice = c("s1", "s2", "s1", "s2", "s1"),
                         wval = c(0.2, 0.4, 0.6, 0.8, 0.5)))
  expect_true("wval: [0.20,0.50]" %in% dd_grab(draw(w))$text)
  expect_true("wval: [0.50,0.80]" %in% dd_grab(draw(w, cluster = "B"))$text)
})

test_that("a misspelt argument is an error", {
  expect_error(draw(newCommodity("X"), lable_size = 9), "unused argument")
  expect_error(draw(newWeather("X"), lable_size = 9), "unused argument")
})
