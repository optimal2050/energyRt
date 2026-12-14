# =========================================================================== #
# Subsetting a MULTI-LEVEL model: what happens to a declaration made above the
# region level.
#
# A commodity with `@geoframe = "zone"` is balanced per zone, so its supply and
# its trade routes are declared on zone codes. Against a subset each such code
# is covered (every region under it survives), split (some do) or outside
# (none does). The ground truths:
#   * covered -> the object is kept as it stands, and the model still solves,
#   * split   -> the call stops, naming the group and the ways on,
#   * a split group no object is declared at stays silent, so the flat case
#     (every object at region level) is unaffected.
# =========================================================================== #

skip_if_not_installed("geoscales")

# two zones: Z1 = {R1, R2}, Z2 = {R3}
gs2 <- function() {
  geoscales::geoscale_from_leaftable(
    data.frame(zone = c("Z1", "Z1", "Z2"),
               region = c("R1", "R2", "R3"),
               km2 = c(1, 1, 1)),
    geoframes = c("zone", "region"), name = "gs2")
}

# COA is balanced per ZONE and supplied on the zone code; ELC is per region.
mk_zoned <- function(regions = c("R1", "R2", "R3")) {
  repo <- newRepository(
    "zoned",
    newCommodity("COA", timeframe = "ANNUAL", geoframe = "zone"),
    newCommodity("ELC", timeframe = "ANNUAL"),
    # the zone-level declaration: scope AND data on zone codes, as TOPIA's
    # SUP_COA is declared at WEST
    newSupply("SUP_COA", commodity = "COA", region = c("Z1", "Z2"),
              supply = data.frame(region = c("Z1", "Z2"), cost = 5)),
    newTechnology("ECOA", input = list(comm = "COA"),
                  output = list(comm = "ELC"),
                  cap2act = 1, invcost = list(invcost = 100),
                  olife = list(olife = 30)),
    # a region-level object outside the subset, so something is dropped and the
    # summary message fires
    newSupply("SUP_R3", commodity = "ELC", region = "R3",
              supply = data.frame(region = "R3", cost = 99)),
    newDemand("DEM", commodity = "ELC",
              demand = data.frame(region = regions, year = 2025L, demand = 10))
  )
  mod <- newModel("ZONED", data = repo, calendar = en_calendars$annual,
                  region = regions, horizon = newHorizon(2025L, name = "Y2025"),
                  discount = 0.05)
  setGeoscale(mod, gs2())
}

# every object at region level: the flat case
mk_flat <- function(regions = c("R1", "R2", "R3")) {
  repo <- newRepository(
    "flat",
    newCommodity("COA", timeframe = "ANNUAL"),
    newCommodity("ELC", timeframe = "ANNUAL"),
    newSupply("SUP_COA", commodity = "COA",
              supply = data.frame(region = regions, cost = 5)),
    newTechnology("ECOA", input = list(comm = "COA"),
                  output = list(comm = "ELC"),
                  cap2act = 1, invcost = list(invcost = 100),
                  olife = list(olife = 30)),
    newDemand("DEM", commodity = "ELC",
              demand = data.frame(region = regions, year = 2025L, demand = 10))
  )
  mod <- newModel("FLAT", data = repo, calendar = en_calendars$annual,
                  region = regions, horizon = newHorizon(2025L, name = "Y2025"),
                  discount = 0.05)
  setGeoscale(mod, gs2())
}

test_that("a fully covered group is reported covered, a halved one split", {
  cl <- energyRt:::.region_group_closure(mk_zoned(), c("R1", "R2"))
  expect_identical(cl$covered, "Z1")
  expect_false("Z1" %in% cl$split)

  cl1 <- energyRt:::.region_group_closure(mk_zoned(), "R1")
  expect_identical(cl1$split, "Z1")
  expect_length(cl1$covered, 0L)

  # a group with nothing kept is neither: it is simply dropped
  cl3 <- energyRt:::.region_group_closure(mk_zoned(), "R3")
  expect_identical(cl3$covered, "Z2")
  expect_false("Z1" %in% c(cl3$covered, cl3$split))
})

test_that("a covered group keeps its zone-level supply, and the model solves", {
  sub <- suppressMessages(subset_model_regions(mk_zoned(), c("R1", "R2")))
  expect_setequal(get_region(sub), c("R1", "R2"))
  sup <- getObject(sub, name = "SUP_COA", drop = TRUE)
  expect_false(is.null(sup))
  expect_identical(unique(as.character(sup@supply$region)), "Z1")

  skip_on_cran()
  scen <- suppressMessages(interpolate_model(sub, name = "ZCOV"))
  td <- file.path(tempdir(), "zoned_cov")
  unlink(td, recursive = TRUE)
  on.exit(unlink(td, recursive = TRUE), add = TRUE)
  solved <- suppressMessages(suppressWarnings(
    solve_scenario(scen, solver = solver_options$glpk, tmp.dir = td,
                   tmp.del = TRUE, force = TRUE)))
  expect_true(isTRUE(solved@status$solved))
})

test_that("the kept message counts regions, not the coarse codes", {
  expect_output(subset_model_regions(mk_zoned(), c("R1", "R2")),
                 "kept 2 region\\(s\\) \\(whole: Z1\\)")
})

# A QUANTITY at the split group: nothing can apportion it without a weight.
mk_zoned_q <- function() {
  mod <- mk_zoned()
  mod@data$zoned@data$SUP_COA <- update(
    mod@data$zoned@data$SUP_COA,
    supply = data.frame(region = c("Z1", "Z2"), cost = 5, ava.up = 100))
  mod
}

test_that("a quantity at a split group stops and names the ways on", {
  expect_error(subset_model_regions(mk_zoned_q(), "R1"),
               "splits region group")
  err <- tryCatch(subset_model_regions(mk_zoned_q(), "R1"),
                  error = conditionMessage)
  expect_match(err, "Z1 \\(add R2 to keep it whole\\)")
  expect_match(err, "SUP_COA")
  expect_match(err, "aggregate_model_regions")
  expect_match(err, "finer regions")
  # naming the weight settles it
  expect_true(is_separable(mk_zoned_q(), "R1",
                           split_weight = list(SUP_COA = "km2")))
})

test_that("only RATES at a split group: the cut goes through", {
  # CHANGED 2026-11-15: a declaration at a group the cut divides used to
  # stop the call whatever it held. A rate holds for each child unchanged,
  # so there is nothing to apportion and nothing to ask.
  expect_true(is_separable(mk_zoned(), "R1"))
  sub <- subset_model_regions(mk_zoned(), "R1")
  expect_equal(get_region(sub), "R1")
})

test_that("a coarse COST on a split group warns rather than stopping", {
  # the distinction the refusal rests on: a cost charged once at the cell makes
  # the subset too expensive, not infeasible, so it stays the comparability
  # warning it was. See test-trade-cost-regions.R for the warning's own tests.
  repo <- newRepository(
    "cost",
    newCommodity("ELC", timeframe = "ANNUAL"),
    newSupply("SUP_ELC", commodity = "ELC",
              supply = data.frame(region = c("R1", "R2", "R3"), cost = 5)),
    newDemand("DEM", commodity = "ELC",
              demand = data.frame(region = c("R1", "R2", "R3"), year = 2025L,
                                  demand = 10)),
    newTrade("TRD", commodity = "ELC",
             routes = data.frame(src = "R1", dst = "R2"),
             trade = data.frame(src = "R1", dst = "R2", teff = 1),
             invcost = data.frame(region = "Z1", invcost = 50))
  )
  mod <- newModel("COST", data = repo, calendar = en_calendars$annual,
                  region = c("R1", "R2", "R3"),
                  horizon = newHorizon(2025L, name = "Y2025"))
  mod <- setGeoscale(mod, gs2())
  expect_warning(suppressMessages(subset_model_regions(mod, c("R1", "R3"))),
                 "coarse level")
})

test_that("a split group no object is declared at stays silent", {
  # R1 alone halves Z1 here too, but every object sits at region level
  sub <- suppressMessages(subset_model_regions(mk_flat(), "R1"))
  expect_identical(get_region(sub), "R1")
  sup <- getObject(sub, name = "SUP_COA", drop = TRUE)
  expect_identical(unique(as.character(sup@supply$region)), "R1")
})

# A model whose zone-level supply carries a QUANTITY, with an uneven weight so
# a split is visible: Z1 = R1 (km2 1) + R2 (km2 3), Z2 = R3.
mk_zoned_w <- function() {
  gs <- geoscales::geoscale_from_leaftable(
    data.frame(zone = c("Z1", "Z1", "Z2"), region = c("R1", "R2", "R3"),
               km2 = c(1, 3, 5)),
    geoframes = c("zone", "region"), name = "gsw")
  mod <- mk_zoned()
  mod@data$zoned@data$SUP_COA <- update(
    mod@data$zoned@data$SUP_COA,
    supply = data.frame(region = c("Z1", "Z2"), cost = 5,
                        ava.up = c(100, 200)))
  setGeoscale(mod, gs)
}
sup_up <- function(m) m@data$zoned@data$SUP_COA@supply$ava.up

# @covers subset_model_regions depth=U
test_that("a named weight leaves the group the share its regions carry", {
  sub <- subset_model_regions(mk_zoned_w(), "R1", split_weight = "km2",
                              verbose = FALSE)
  # Z1's 100 divided 1:3 -- R1 keeps a quarter
  expect_equal(sup_up(sub), 25)
  expect_equal(sub@data$zoned@data$SUP_COA@supply$cost, 5)
  # the declaration STAYS at the zone -- that is where the commodity balances,
  # so only the value changes
  expect_equal(sub@data$zoned@data$SUP_COA@region, "Z1")
  expect_equal(sub@data$zoned@data$SUP_COA@supply$region, "Z1")
})

# @covers subset_model_regions depth=U
test_that("a subset and its complement still sum to the whole", {
  a <- subset_model_regions(mk_zoned_w(), "R1", split_weight = "km2",
                            verbose = FALSE)
  b <- subset_model_regions(mk_zoned_w(), c("R2", "R3"), split_weight = "km2",
                            verbose = FALSE)
  expect_equal(sum(sup_up(a)) + sum(sup_up(b)), 300)
})

# @covers subset_model_regions depth=U
test_that("keep holds the value whole, drop removes it", {
  k <- subset_model_regions(mk_zoned_w(), "R1", keep = "SUP_COA",
                            verbose = FALSE)
  expect_equal(sup_up(k), 100)
  d <- subset_model_regions(mk_zoned_w(), "R1", drop = "SUP_COA:ava.up",
                            verbose = FALSE)
  expect_true(is.na(sup_up(d)))
  # dropping one column leaves the others alone
  expect_equal(d@data$zoned@data$SUP_COA@supply$cost, 5)
})

# @covers subset_model_regions depth=U
test_that("explicit shares are used as given, over every child", {
  s <- subset_model_regions(
    mk_zoned_w(), "R1",
    split_weight = list(SUP_COA = list(ava.up = c(R1 = 0.9, R2 = 0.1))),
    verbose = FALSE)
  expect_equal(sup_up(s), 90)
  # shares that leave a child out are refused: they would not sum to the whole
  expect_error(subset_model_regions(
    mk_zoned_w(), "R1",
    split_weight = list(SUP_COA = list(ava.up = c(R1 = 1))),
    verbose = FALSE), "leave out")
})

# @covers subset_model_regions depth=U
test_that("a weight the geoscale does not declare is refused by the cut", {
  expect_error(subset_model_regions(mk_zoned_w(), "R1",
                                    split_weight = "population",
                                    verbose = FALSE),
               "not a weight column")
})

# @covers interpolate_model depth=U
test_that("a filtered geoscale is cut by the verb: same refusal, same weights", {
  skip_if_not_installed("geoscales")
  mod <- mk_zoned_w()
  gs <- mod@config@geoscale
  f1 <- geoscales::filter_geoscale(gs, "region", "R1")
  # before: the interpolator cut silently and warned later; now it refuses on
  # the same terms as the verb
  expect_error(suppressMessages(interpolate_model(mod, f1, name = "sp1")),
               "cannot be cut as it stands")
  # and takes the same decisions
  s <- suppressMessages(interpolate_model(mod, f1, name = "sp2",
                                          split_weight = "km2"))
  # `scen@model` is the model AS AUTHORED -- the cut is recorded in
  # `@misc$spatial` and reapplied on rebuild -- so the weight shows in the
  # interpolated parameter
  av <- getData(s, "pSupAva")$pSupAva
  expect_equal(av$value[av$region == "Z1" & av$type == "up"], 25)
  expect_equal(s@misc$spatial$split_weight, "km2")
})
