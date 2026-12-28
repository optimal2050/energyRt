# =========================================================================== #
# levcost() for technologies declaring vintages / clusters.
#
# The regression being guarded: the LCOE mini-model prices ONE process against a
# unit demand, but `interpolate_model()` expands a vintaged technology into one
# process per cell. Left alone the cells compete for that single unit of demand
# and the extraction sums across them -- no error, just a wrong number. Each cell
# now gets its own artificial region, and is extracted by filtering to it.
# =========================================================================== #

# A coal plant whose capex falls with each vintage, so the per-vintage LCOE has
# a known ordering. Every year is a period, so each vintage year is investable.
lv_hor <- function() newHorizon(2020:2060)

lv_tech <- function(vintages = NULL, invcost = 300, clusters = NULL,
                    name = "PWR") {
  args <- list(
    name    = name,
    input   = data.frame(comm = "COA", unit = "PJ"),
    output  = data.frame(comm = "ELC", unit = "PJ"),
    ceff    = data.frame(comm = c("COA", "ELC"), cinp2use = c(1, NA),
                         use2cact = c(NA, 0.4)),
    cap2act = 1,
    fixom   = list(fixom = 10)
  )
  if (is.null(vintages) && is.null(clusters)) {
    args$vintage <- data.frame(olife = 20L)
    args$invcost <- list(invcost = invcost)
  } else if (is.null(clusters)) {
    args$vintage <- data.frame(vintage = as.character(vintages), olife = 20L)
    args$invcost <- data.frame(vintage = as.character(vintages), invcost = invcost)
  } else {
    grid <- expand.grid(vintage = as.character(vintages),
                        cluster = as.character(clusters),
                        stringsAsFactors = FALSE)
    args$vintage <- data.frame(vintage = as.character(vintages), olife = 20L)
    args$cluster <- data.frame(cluster = as.character(clusters))
    grid$invcost <- invcost
    args$invcost <- grid
  }
  do.call(newTechnology, args)
}

lv_repo <- function() {
  newRepository(
    "lv",
    newCommodity("COA", timeframe = "ANNUAL"),
    newCommodity("ELC", timeframe = "ANNUAL"),
    newSupply("SUP_COA", commodity = "COA",
              supply = data.frame(region = "R1", cost = 1))
  )
}

lv_run <- function(tech, ...) {
  suppressMessages(suppressWarnings(
    levcost(tech, repo = lv_repo(), region = "R1", horizon = lv_hor(),
            calendar = newCalendar(), verbose = FALSE, ...)
  ))
}

# --------------------------------------------------------------------------- #

test_that("an un-vintaged technology is unaffected", {
  skip_if_no_solver()
  lc <- lv_run(lv_tech())

  expect_s3_class(lc, "levcost")
  expect_false(inherits(lc, "levcost_variants"))
  expect_length(lc$levcost_npv, 1L)
  expect_equal(names(lc$levcost_npv), "PWR")
  expect_true(is.finite(lc$levcost_npv))
})

test_that("a vintaged technology returns one levcost per vintage", {
  skip_if_no_solver()
  lc <- lv_run(lv_tech(c(2020, 2030, 2040), invcost = c(300, 200, 100)))

  expect_s3_class(lc, "levcost_variants")
  expect_s3_class(lc, "levcost_list")
  expect_length(lc, 3L)
  expect_equal(names(lc), c("PWR_VIN2020", "PWR_VIN2030", "PWR_VIN2040"))
  # each element is a fully-formed levcost result
  expect_s3_class(lc[[1]], "levcost")
  expect_length(lc[[1]]$levcost_npv, 1L)
  # exactly one _VIN token per name: a second expansion would double-suffix
  expect_true(all(lengths(regmatches(names(lc), gregexpr("_VIN", names(lc)))) == 1L))
})

test_that("cheaper vintages price lower, and the base vintage matches the plain tech", {
  skip_if_no_solver()
  lc  <- lv_run(lv_tech(c(2020, 2030, 2040), invcost = c(300, 200, 100)))
  npv <- levcost(lc, by_variant = "npv")$levcost_npv

  expect_true(all(is.finite(npv)))
  expect_true(all(diff(npv) < 0))          # 300 > 200 > 100 invcost

  # The 2020 vintage carries the same capex as the un-vintaged technology, so it
  # must reproduce it exactly. This is the assertion that would have caught the
  # old silent sum-across-vintages behaviour.
  plain <- lv_run(lv_tech(invcost = 300))
  expect_equal(unname(npv[1]), unname(plain$levcost_npv), tolerance = 1e-8)
})

test_that("vintage x cluster expands to the full grid", {
  skip_if_no_solver()
  lc <- lv_run(lv_tech(c(2020, 2030), clusters = c("a", "b"),
                       invcost = c(300, 200, 280, 180)))

  expect_s3_class(lc, "levcost_variants")
  expect_length(lc, 4L)
  expect_setequal(names(lc), c("PWR_VIN2020_CLa", "PWR_VIN2030_CLa",
                               "PWR_VIN2020_CLb", "PWR_VIN2030_CLb"))
  key <- levcost(lc, by_variant = "npv")
  expect_setequal(unique(key$vintage), c("2020", "2030"))
  expect_setequal(unique(key$cluster), c("a", "b"))
})

test_that("levcost(, by_variant = TRUE) stacks the tables with variant keys", {
  skip_if_no_solver()
  lc <- lv_run(lv_tech(c(2020, 2030, 2040), invcost = c(300, 200, 100)))

  npv <- levcost(lc, by_variant = "npv")
  expect_equal(nrow(npv), 3L)
  expect_true(all(c("tech", "variant", "vintage", "cluster", "levcost_npv")
                  %in% names(npv)))
  expect_equal(unique(npv$tech), "PWR")

  lcv <- levcost(lc, by_variant = "levcost")
  expect_true(all(c("tech", "variant", "vintage", "year", "levcost") %in% names(lcv)))
  expect_setequal(unique(lcv$variant), names(lc))

  cmp <- levcost(lc, by_variant = "components")
  expect_true(all(c("variant", "component", "value") %in% names(cmp)))
  expect_true("eac" %in% cmp$component)

  # a result with no variants names the reason, rather than failing dispatch
  expect_error(levcost(lv_run(lv_tech()), by_variant = TRUE),
               "vintages or clusters")
})

test_that("sequential and single runs agree", {
  skip_if_no_solver()
  tech <- lv_tech(c(2020, 2030, 2040), invcost = c(300, 200, 100))
  a <- levcost(lv_run(tech, run = "single"), by_variant = "npv")
  b <- levcost(lv_run(tech, run = "sequential"), by_variant = "npv")

  expect_equal(a$variant, b$variant)
  expect_equal(a$levcost_npv, b$levcost_npv, tolerance = 1e-8)
})

test_that("artificial variant regions never reach the results", {
  skip_if_no_solver()
  lc <- lv_run(lv_tech(c(2020, 2030, 2040), invcost = c(300, 200, 100)))

  regs <- unique(unlist(lapply(lc, function(x)
    c(x$levcost$region, x$cost_breakdown$region, x$cost_yearly$region))))
  regs <- regs[!is.na(regs)]
  expect_equal(unique(regs), "R1")
  expect_false(any(grepl("_VIN", regs)))
})

test_that(".levcost_devintage() collapses a cell to a single un-vintaged row", {
  tech <- lv_tech(c(2020, 2030, 2040), invcost = c(300, 200, 100))
  ex   <- utils::getFromNamespace(".expand_one_process", "energyRt")(tech)
  dv   <- utils::getFromNamespace(".levcost_devintage", "energyRt")(ex$objects[[2]], "R1_VIN2030")

  expect_equal(nrow(dv@vintage), 1L)
  expect_true(is.na(dv@vintage$vintage))
  expect_true(is.na(dv@vintage$cluster))
  # the cell's window survives the collapse AS DECLARED: no start/end
  # given here, so both stay NA (unbounded -- nothing defaults to the
  # vintage year)
  expect_true(is.na(dv@vintage$start))
  expect_true(is.na(dv@vintage$end))
  expect_equal(dv@vintage$olife, 20L)
  # its own capex is kept, untagged
  expect_equal(dv@invcost$invcost, 200)
  expect_true(all(is.na(dv@invcost$vintage)))
  expect_equal(dv@region, "R1_VIN2030")
  # and it will not be expanded a second time
  expect_null(utils::getFromNamespace(".tech_variants", "energyRt")(dv))
})

test_that("variant region names are built from the base region and validated", {
  f <- utils::getFromNamespace(".levcost_variant_regions", "energyRt")
  prov <- data.frame(vintage = c("2020", "2030"), cluster = c(NA, NA),
                     stringsAsFactors = FALSE)
  expect_equal(f("IND", prov), c("IND_VIN2020", "IND_VIN2030"))

  prov2 <- data.frame(vintage = c("2020", "2020"), cluster = c("a", "a"),
                      stringsAsFactors = FALSE)
  expect_error(f("IND", prov2), "collide")

  # a base region that is not a legal set name cannot yield a legal variant name
  expect_error(f("1BAD", prov), "must match")
})

test_that("autoplot.levcost_list survives variants without a breakdown", {
  skip_if_not_installed("ggplot2")
  # a solved variant carries the 5-column breakdown; a variant whose window
  # yields no solution carries none -- the plot must not rbind them raw
  full <- list(
    levcost_npv = c(ELC = 0.1),
    cost_breakdown_npv = data.frame(
      tech = "T_VIN2025", group = NA_character_, comm = "ELC",
      component = c("eac", "fixom"), value = c(0.06, 0.04),
      stringsAsFactors = FALSE))
  empty <- list(levcost_npv = 0, cost_breakdown_npv = NULL)
  x <- structure(list(T_VIN2025 = full, T_VIN2050 = empty),
                 class = c("levcost_variants", "levcost_list", "list"))
  p <- ggplot2::autoplot(x)
  expect_s3_class(p, "ggplot")
})

test_that("autoplot.levcost_list sorts, caps and facets for comparisons", {
  skip_if_not_installed("ggplot2")
  mk <- function(nm, v) structure(list(
    levcost_npv = stats::setNames(v, nm),
    cost_breakdown_npv = data.frame(component = c("eac", "varom"),
                                    value = c(v * 0.6, v * 0.4)),
    units = list(costs = "MUSD", activity = "GWh")),
    class = c("levcost", "list"))
  lcl <- structure(list(A = mk("A", 5), B = mk("B", 9), C = mk("C", 2)),
                   class = c("levcost_list", "list"))
  # default keeps the list's own order (the variants contract)
  p0 <- ggplot2::autoplot(lcl)
  expect_equal(levels(p0$data$tech), c("A", "B", "C"))
  # sort = most expensive first
  p1 <- ggplot2::autoplot(lcl, sort = TRUE)
  expect_equal(levels(p1$data$tech), c("B", "A", "C"))
  # top_n caps and captions
  p2 <- ggplot2::autoplot(lcl, top_n = 2)
  expect_setequal(unique(as.character(p2$data$tech)), c("A", "B"))
  expect_match(p2$labels$caption, "2 most expensive of 3")
  # groups facet with the short index
  grp <- list(list(index = "G1", label = "x", members = c("A", "B"), n = 2L),
              list(index = "G2", label = "y", members = "C", n = 1L))
  p3 <- ggplot2::autoplot(lcl, groups = grp)
  expect_equal(sort(unique(p3$data$group)), c("G1", "G2"))
  expect_s3_class(p3$facet, "FacetWrap")
})

test_that("price prices auxiliary input commodities", {
  tech <- newTechnology(
    name    = "PWRA",
    input   = data.frame(comm = "COA", unit = "PJ"),
    output  = data.frame(comm = "ELC", unit = "PJ"),
    aux     = data.frame(acomm = "LUB", unit = "kt"),
    ceff    = data.frame(comm = c("COA", "ELC"), cinp2use = c(1, NA),
                         use2cact = c(NA, 0.4)),
    aeff    = data.frame(acomm = "LUB", act2ainp = 0.1),
    cap2act = 1,
    vintage = data.frame(olife = 20L),
    invcost = list(invcost = 300),
    fixom   = list(fixom = 10)
  )
  free   <- lv_run(tech, frontier = FALSE)
  priced <- lv_run(tech, frontier = FALSE,
                   price = c(COA = 1, LUB = 5))
  npv <- function(x) as.numeric(x$levcost_npv[1])
  expect_gt(npv(priced), npv(free))
  # 0.1 kt LUB per unit activity at 5 -> +0.5 per unit output-activity
  expect_equal(npv(priced) - npv(free), 0.5 / 0.4 * 0.4, tolerance = 0.1)
})

test_that("the auto-horizon covers late vintage windows", {
  # horizon omitted: it used to be sized to the FIRST cell's window, which
  # priced every later vintage to zero via the backstop
  tech <- lv_tech(vintages = c(2030, 2060), invcost = c(300, 300))
  res <- suppressMessages(suppressWarnings(
    levcost(tech, repo = lv_repo(), region = "R1",
            calendar = newCalendar(), frontier = FALSE, verbose = FALSE)))
  npv <- vapply(res, function(z) as.numeric(z$levcost_npv[1]), numeric(1))
  expect_true(all(is.finite(npv)))
  expect_true(all(npv > 0))
})
# levcost(by_variant = ) -- the merged form of the former
# levcost(, by_variant = TRUE). Both paths must give the same tables: computing with
# by_variant set, and passing an already-computed result back (no re-solve).

test_that("levcost(by_variant=) matches the result's own tables", {
  skip_if_no_solver()
  tech <- newTechnology("TV",
    input = list(comm = "COA"), output = list(comm = "ELC"),
    vintage = data.frame(vintage = c("v1", "v2"), start = c(2020L, 2030L),
                         end = c(2029L, 2050L), olife = c(20L, 20L)),
    ceff = data.frame(comm = "COA", cinp2use = 0.4),
    invcost = data.frame(vintage = c("v1", "v2"), invcost = c(1000, 800)),
    cap2act = 1)
  lc <- suppressMessages(suppressWarnings(
    levcost(tech, comm = "ELC", price = c(COA = 2), verbose = FALSE)))
  skip_if_not(inherits(lc, "levcost_variants"),
              "technology did not fan out into variants")

  # result method: extraction without recomputing
  expect_identical(levcost(lc, by_variant = TRUE), attr(lc, "by_variant"))
  expect_identical(levcost(lc, by_variant = "levcost"), attr(lc, "by_variant"))
  expect_identical(levcost(lc, by_variant = "npv"), attr(lc, "by_variant_npv"))
  expect_identical(levcost(lc, by_variant = "components"),
                   attr(lc, "by_variant_components"))


  # computing with by_variant returns the table, not the object
  direct <- suppressMessages(suppressWarnings(
    levcost(tech, comm = "ELC", price = c(COA = 2), verbose = FALSE,
            by_variant = "npv")))
  expect_s3_class(direct, "data.frame")
  expect_identical(nrow(direct), nrow(attr(lc, "by_variant_npv")))

  # a technology with no variants says so rather than returning NULL
  flat <- newTechnology("TF", input = list(comm = "COA"),
                        output = list(comm = "ELC"),
                        ceff = data.frame(comm = "COA", cinp2use = 0.4),
                        invcost = data.frame(invcost = 1000), cap2act = 1)
  expect_error(
    suppressMessages(suppressWarnings(
      levcost(flat, comm = "ELC", price = c(COA = 2), verbose = FALSE,
              by_variant = TRUE))),
    "vintages or clusters")
})

# --------------------------------------------------------------------------- #
# report(levcost = TRUE, by_variant = ) on a vintaged technology.
#
# The regression: `by_variant` used to fall through report()'s dots straight to
# rmarkdown::render(). Forwarding it to levcost() instead is equally wrong --
# levcost(by_variant = TRUE) returns an EXTRACTED data.frame, which fails
# report()'s `inherits(levcost, "levcost_variants")` test and silently drops the
# whole levelised-cost section. report() consumes the flag itself: TRUE (the
# default for a variant process) keeps the per-variant table and comparison
# chart, FALSE reports the display instance alone.
# --------------------------------------------------------------------------- #

test_that("report() consumes by_variant instead of forwarding it to levcost()", {
  skip_if_not_installed("rmarkdown")
  tech <- lv_tech(vintages = c(2020, 2030, 2040), invcost = c(300, 200, 100))

  f_on <- tempfile(fileext = ".html")
  expect_no_error(suppressWarnings(suppressMessages(
    report(tech, levcost = TRUE, by_variant = TRUE, horizon = lv_hor(),
           file = f_on, format = "html", open = FALSE))))
  expect_true(file.exists(f_on))

  f_off <- tempfile(fileext = ".html")
  expect_no_error(suppressWarnings(suppressMessages(
    report(tech, levcost = TRUE, by_variant = FALSE, horizon = lv_hor(),
           file = f_off, format = "html", open = FALSE))))
  expect_true(file.exists(f_off))

  # by_variant = TRUE must not degrade the report: dropping the per-variant
  # section was the silent failure. Its table names every vintage.
  vintages <- paste0("PWR_VIN", c(2020, 2030, 2040))
  named <- function(f) {
    html <- paste(readLines(f, warn = FALSE, encoding = "UTF-8"), collapse = "\n")
    vapply(paste0(">\\s*", vintages, "\\s*<"), grepl, NA, x = html,
           USE.NAMES = FALSE)
  }
  expect_identical(named(f_on), rep(TRUE, 3))
  expect_identical(named(f_off), rep(FALSE, 3))

  # and it must match the default, which is already per-variant
  f_def <- tempfile(fileext = ".html")
  suppressWarnings(suppressMessages(
    report(tech, levcost = TRUE, horizon = lv_hor(),
           file = f_def, format = "html", open = FALSE)))
  expect_identical(named(f_def), rep(TRUE, 3))
})

# levcost() builds a SINGLE-region mini-model whose region is synthetic, so a
# process whose costs vary by region is priced at just one of them. `by_region`
# prices it once per region instead -- the third axis alongside vintage and
# cluster.

# Covers the R API: levcost()
test_that("by_region prices a multi-region technology once per region", {
  regs <- c("R1", "R2", "R3")
  eff <- c(0.30, 0.40, 0.50)
  tech <- newTechnology(
    name = "EMR",
    region = regs,
    input = list(comm = "COA", unit = "PJ"),
    output = list(comm = "ELC", unit = "PJ"),
    ceff = data.frame(region = regs, comm = "COA", cinp2use = eff),
    invcost = data.frame(region = regs, invcost = c(900, 1200, 1500)),
    af = data.frame(af.up = 0.9),
    olife = data.frame(olife = 25))

  one <- suppressMessages(levcost(tech, comm = "ELC"))
  expect_s3_class(one, "levcost")

  many <- suppressMessages(levcost(tech, comm = "ELC", by_region = TRUE))
  expect_s3_class(many, "levcost_list")
  expect_setequal(names(many), regs)

  # each region gets ITS OWN parameters, so the costs differ -- the single
  # result above is only one of these, which is the reason `by_region` exists
  npv <- vapply(many, function(x) x$levcost_npv, numeric(1))
  expect_equal(length(unique(round(npv, 6))), 3L)
  expect_true(any(abs(npv - one$levcost_npv) < 1e-9))

  # the dearest region is the one with the highest capital cost and the worst
  # efficiency, not whichever happened to be first
  expect_equal(names(which.max(npv)), "R3")
  expect_equal(names(which.min(npv)), "R1")
})

# Covers the R API: levcost()
test_that("by_region needs regions, and leaves a trade alone", {
  bare <- newTechnology(
    name = "EBARE",
    input = list(comm = "COA", unit = "PJ"),
    output = list(comm = "ELC", unit = "PJ"),
    ceff = data.frame(comm = "COA", cinp2use = 0.4),
    invcost = data.frame(invcost = 1000),
    olife = data.frame(olife = 25))
  expect_error(
    suppressMessages(levcost(bare, comm = "ELC", by_region = TRUE)),
    "names its regions")

  # a trade spans two regions by construction and is priced across both at
  # once; splitting it per region would halve its capital charge
  trd <- newTrade(
    name = "TRD", commodity = "ELC",
    routes = data.frame(src = "R1", dst = "R2"),
    trade = data.frame(src = "R1", dst = "R2", teff = 0.95),
    invcost = data.frame(region = c("R1", "R2"), invcost = 300),
    olife = data.frame(olife = 30))
  repo <- newRepository(
    name = "tr",
    newCommodity(name = "ELC", unit = "PJ", timeframe = "ANNUAL"),
    newSupply(name = "SUP_ELC", commodity = "ELC", unit = "PJ",
              supply = data.frame(region = c("R1", "R2"), cost = 1)),
    trd)
  res <- suppressMessages(levcost(repo, comm = "ELC", name = "TRD",
                                  by_region = TRUE))
  expect_s3_class(res, "levcost")          # not split per region
})

# =========================================================================== #
# Region-keyed cost slots, and build windows, under the variant fan-out.
#
# Both guards added 2026-10-03 after `levcost(by_variant=)` returned NA for
# every cell of a vintaged + clustered wind technology translated from PyPSA.
# The fixtures above never carried a `region` column on a cost slot, so the
# fan-out's region pinning was only ever exercised against region-NA
# (broadcast) rows -- which match everywhere and hid both defects.
# =========================================================================== #

# Stamp a real region onto cost slots, as any translated model carries.
lv_stamp <- function(tech, region = "R1",
                     slots = c("invcost", "fixom", "varom")) {
  for (s in slots) {
    d <- methods::slot(tech, s)
    if (NROW(d) == 0) next
    d$region <- region
    methods::slot(tech, s) <- d
  }
  tech
}

# Covers the R API: levcost()
test_that("region-keyed cost slots survive the variant fan-out", {
  tech <- lv_tech(c(2020, 2030, 2040), invcost = c(300, 200, 100))
  a <- levcost(lv_run(lv_stamp(tech), method = "analytic"),
               by_variant = "npv")
  b <- levcost(lv_run(tech, method = "analytic"), by_variant = "npv")

  # The regression: the cell is pinned to an artificial region (`R1_VIN2030`)
  # while its capex row still said `R1`, so every region filter downstream
  # dropped it, the cell cost zero and the npv came back NA.
  expect_true(all(is.finite(a$levcost_npv)))
  expect_equal(a$variant, b$variant)
  expect_equal(a$levcost_npv, b$levcost_npv, tolerance = 1e-10)
})

# Covers the R API: levcost()
test_that("region-keyed costs survive a vintage x cluster grid", {
  tech <- lv_tech(c(2020, 2030), invcost = 300, clusters = c("A", "B"))
  a <- levcost(lv_run(lv_stamp(tech), method = "analytic"),
               by_variant = "npv")

  expect_equal(nrow(a), 4L)
  expect_true(all(is.finite(a$levcost_npv)))
})

# Covers the R API: levcost()
test_that("each region-keyed cell priced alone reproduces its fan-out value", {
  tech <- lv_tech(c(2020, 2030, 2040), invcost = c(300, 200, 100))
  tech <- lv_stamp(tech)
  fan  <- levcost(lv_run(tech, method = "analytic"), by_variant = "npv")

  vinfo <- utils::getFromNamespace(".tech_variants", "energyRt")(tech)
  dv    <- utils::getFromNamespace(".levcost_devintage", "energyRt")
  uw    <- utils::getFromNamespace(".levcost_unwindow", "energyRt")
  for (i in seq_along(vinfo$objects)) {
    cell <- uw(dv(vinfo$objects[[i]], "R1", real_region = "R1"))
    one  <- lv_run(cell, method = "analytic")
    expect_equal(unname(one$levcost_npv),
                 fan$levcost_npv[fan$variant == cell@name],
                 tolerance = 1e-10, info = cell@name)
  }
})

test_that(".levcost_devintage() relabels the region column, not just the slot", {
  tech <- lv_stamp(lv_tech(c(2020, 2030, 2040), invcost = c(300, 200, 100)))
  ex   <- utils::getFromNamespace(".expand_one_process", "energyRt")(tech)
  dv   <- utils::getFromNamespace(".levcost_devintage", "energyRt")(
            ex$objects[[2]], "R1_VIN2030", real_region = "R1")

  expect_equal(dv@region, "R1_VIN2030")
  # the column has to move with the slot, or the row matches nothing
  expect_equal(unique(dv@invcost$region), "R1_VIN2030")
  expect_equal(unique(dv@fixom$region), "R1_VIN2030")
  expect_equal(dv@invcost$invcost, 200)
})

test_that(".levcost_devintage() does not promote a foreign region's row", {
  tech <- lv_tech(c(2020, 2030), invcost = 300)
  # two capex rows: the cell's own region and a region the mini-model never
  # declares. Relabelling both would collide them onto one key.
  tech@invcost <- rbind(
    transform(tech@invcost, region = "R1"),
    transform(tech@invcost, region = "R2"))
  ex <- utils::getFromNamespace(".expand_one_process", "energyRt")(tech)
  dv <- utils::getFromNamespace(".levcost_devintage", "energyRt")(
          ex$objects[[1]], "R1_VIN2020", real_region = "R1")

  expect_true("R1_VIN2020" %in% dv@invcost$region)
  expect_true("R2" %in% dv@invcost$region)
  expect_false(any(duplicated(dv@invcost$region)))
})

test_that("an NA (broadcast) region row is left alone, not pinned", {
  tech <- lv_tech(c(2020, 2030), invcost = 300)
  ex   <- utils::getFromNamespace(".expand_one_process", "energyRt")(tech)
  dv   <- utils::getFromNamespace(".levcost_devintage", "energyRt")(ex$objects[[1]],
                                                             "R1_VIN2020")
  # `lv_tech()` leaves `region` NA; a broadcast row already applies everywhere
  # and must stay broadcast
  expect_true(all(is.na(dv@invcost$region)))
  expect_equal(dv@region, "R1_VIN2020")
})

# Covers the R API: levcost()
test_that("a build window outside the horizon is still priced", {
  # `.levcost_unwindow()` is applied on the technology path as it already was
  # on storage and trade: a levelized cost asks what a unit of THIS vintage
  # costs, not whether it could have been built inside the priced horizon.
  # Left in, the window makes the cell unbuildable and it priced to ZERO --
  # worse than NA, because zero reads as a free technology.
  tech <- lv_tech(c(2020, 2030), invcost = 300)
  tech@vintage$start <- c(NA_integer_, 2065L)   # lv_hor() ends 2060

  a <- levcost(lv_run(tech, method = "analytic"), by_variant = "npv")
  expect_true(all(is.finite(a$levcost_npv)))
  expect_true(all(a$levcost_npv > 0))

  # and it matches the same technology with no window declared at all
  b <- levcost(lv_run(lv_tech(c(2020, 2030), invcost = 300),
                      method = "analytic"), by_variant = "npv")
  expect_equal(a$levcost_npv, b$levcost_npv, tolerance = 1e-10)
})

# Covers the R API: levcost()
test_that("analytic and solve agree on region-keyed variants", {
  skip_if_no_solver()
  tech <- lv_stamp(lv_tech(c(2020, 2030, 2040), invcost = c(300, 200, 100)))
  a <- levcost(lv_run(tech, method = "analytic"), by_variant = "npv")
  s <- levcost(lv_run(tech, method = "solve"), by_variant = "npv")

  expect_equal(a$variant, s$variant)
  expect_equal(a$levcost_npv, s$levcost_npv, tolerance = 5e-5)
})

# --------------------------------------------------------------------------- #
# Ex-post (a SOLVED scenario). The scenario holds the EXPANDED processes, so
# `name = "PWR"` -- the name `getVariants()` reports as the base, and the one a
# caller thinks in -- used to be refused outright, and a vector of variant names
# raised R's "'length = n' in coercion to 'logical(1)'" from a scalar `if`.
# Both now resolve, and the result is the same `levcost_variants` shape the
# declared-object path returns.
# --------------------------------------------------------------------------- #

lv_solved <- function() {
  cal <- newCalendar(
    timetable = make_timetable(
      struct = list(ANNUAL = "ANNUAL", SEASON = c("WIN", "SUM"))),
    name = "lv_two_seasons")
  EWIN <- newTechnology(
    name = "EWIN",
    output = data.frame(comm = "ELC", unit = "GWh"),
    cluster = data.frame(cluster = c("01", "02"), order = 1:2),
    vintage = data.frame(vintage = c("2025", "2035"),
                         start = c(2025, 2035), end = 2050, olife = 25L),
    af = data.frame(cluster = c("01", "02"), af.up = c(0.45, 0.33)),
    invcost = data.frame(
      vintage = rep(c("2025", "2035"), each = 2),
      cluster = rep(c("01", "02"), times = 2),
      invcost = c(600, 900, 450, 700)),
    cap2act = 8.76)
  mod <- newModel(
    name = "lv_scen", region = "R1", discount = 0.05,
    horizon = newHorizon(seq(2025, 2050, by = 5)), calendar = cal,
    repo = newRepository("r",
      newCommodity("ELC", timeframe = "SEASON", unit = "GWh"),
      newImport("IMP_ELC", commodity = "ELC",
                import = data.frame(price = 500)),
      EWIN,
      newDemand("DEM_ELC", commodity = "ELC",
                demand = data.frame(demand = 20))))
  suppressMessages(suppressWarnings(
    solve_model(mod, name = "lv_scen", solver = solver_options$glpk,
                ondisk = FALSE, overwrite = TRUE, verbose = FALSE)))
}

# @covers vTechEac vTechFixom vTechOut depth=S backends=glpk
test_that("a base name prices every built variant of a solved scenario", {
  skip_if_no_solver()
  scen <- lv_solved()
  built <- unique(as.character(as.data.frame(
    getData(scen, "vTechNewCap", merge = TRUE, process = FALSE))$tech))
  expect_gte(length(built), 1L)

  lc <- suppressMessages(levcost(scen, name = "EWIN"))
  expect_s3_class(lc, "levcost_variants")
  expect_setequal(names(lc), built)          # unbuilt variants are skipped

  npv <- levcost(lc, by_variant = "npv")
  expect_true(all(c("tech", "variant", "vintage", "cluster", "levcost_npv")
                  %in% names(npv)))
  expect_equal(unique(npv$tech), "EWIN")     # the BASE, not the variant name
  expect_false(any(is.na(npv$vintage)))
  expect_false(any(is.na(npv$cluster)))
})

# @covers vTechEac depth=S backends=glpk
test_that("by_variant = TRUE gives the tidy table ex-post, as for an object", {
  skip_if_no_solver()
  scen <- lv_solved()
  d <- suppressMessages(levcost(scen, name = "EWIN", by_variant = TRUE))
  expect_true(is.data.frame(d))
  expect_true(all(c("tech", "variant", "vintage", "cluster", "year", "levcost")
                  %in% names(d)))
  expect_gt(nrow(d), 0L)
})

# @covers vTechEac depth=S backends=glpk
test_that("a vector of variant names is priced, not refused", {
  skip_if_no_solver()
  scen <- lv_solved()
  built <- unique(as.character(as.data.frame(
    getData(scen, "vTechNewCap", merge = TRUE, process = FALSE))$tech))
  skip_if(length(built) < 2, "needs two built variants")
  lc <- suppressMessages(levcost(scen, name = built))
  expect_s3_class(lc, "levcost_variants")
  expect_setequal(names(lc), built)
})

# @covers vTechEac depth=S backends=glpk
test_that("one expanded name still returns a single levcost, unknown names report", {
  skip_if_no_solver()
  scen <- lv_solved()
  built <- unique(as.character(as.data.frame(
    getData(scen, "vTechNewCap", merge = TRUE, process = FALSE))$tech))[1]
  one <- suppressMessages(levcost(scen, name = built))
  expect_s3_class(one, "levcost")
  expect_false(inherits(one, "levcost_variants"))
  expect_output(levcost(scen, name = "NOPE"), "not a technology")
})

test_that("levcost: the region is taken from every slot that names one", {
  # `by_region` sweeps every region-bearing slot; the single-cell path read
  # only `@region` and `@capacity`, so a technology naming its regions in
  # `invcost` alone was priced in the synthetic "REGION", where none of its
  # region-keyed rows matched and every number came back NA.
  skip_if_no_solver()
  TT <- newTechnology(
    "SOLX", input = list(comm = "SUN"), output = list(comm = "ELC"),
    cluster = data.frame(cluster = c("A", "B")),
    invcost = data.frame(region = c("R1", "R1", "R2", "R2"),
                         cluster = c("A", "B", "A", "B"),
                         invcost = c(800, 900, 1000, 1100)),
    af = data.frame(af.up = 0.3),
    olife = data.frame(olife = 25), cap2act = 1)
  one <- suppressMessages(suppressWarnings(
    levcost(TT, by_variant = TRUE, price = c(SUN = 0), discount = 0.06,
            base_year = 2025, verbose = FALSE)))
  expect_true(all(one$region == "R1"))
  expect_true(all(is.finite(one$levcost)))
  # and it equals the R1 leg of the per-region sweep, which was always right
  grid <- suppressMessages(suppressWarnings(
    levcost(TT, by_variant = TRUE, by_region = TRUE, price = c(SUN = 0),
            discount = 0.06, base_year = 2025, verbose = FALSE)))
  expect_setequal(names(grid), c("R1", "R2"))
  expect_equal(one$levcost, grid$R1$levcost, tolerance = 1e-8)
})

test_that("levcost: a container prices several named processes", {
  skip_if_no_solver()
  repo <- add(lv_repo(), lv_tech(name = "PA"), lv_tech(name = "PB", invcost = 600),
              lv_tech(vintages = c(2020, 2030), name = "PC"))
  run <- function(...) suppressMessages(suppressWarnings(
    levcost(repo, region = "R1", horizon = lv_hor(), calendar = newCalendar(),
            verbose = FALSE, ...)))
  two <- run(name = c("PB", "PA"))
  expect_s3_class(two, "levcost_list")
  expect_named(two, c("PB", "PA"))
  expect_equal(two$PA$levcost_npv, run(name = "PA")$levcost_npv)
  expect_named(run(name = c("PA", "PC"))$PC, c("PC_VIN2020", "PC_VIN2030"))
  # a name the repository does not have is reported, the others are priced
  expect_output(x <- levcost(repo, name = c("PA", "NOPE"), region = "R1",
                              horizon = lv_hor(), calendar = newCalendar(),
                              verbose = FALSE), "NOPE")
  expect_named(x, "PA")
  expect_null(run(name = c("NO1", "NO2")))
})

test_that("a printed list names the region of each variant", {
  one <- function(v) structure(list(levcost_npv = v), class = c("levcost", "list"))
  bundle <- function(...) structure(list(...), class = c("levcost_list", "list"))
  vars <- bundle(P_VIN2020 = one(1), P_VIN2030 = one(2))
  expect_output(print(bundle(R1 = vars, R2 = vars)), "P_VIN2030@R2: 2")
  expect_output(print(bundle(`P@R1` = vars)), "P_VIN2020@R1: 1")
  expect_output(print(bundle(P = vars)), "  P_VIN2020: 1")
  expect_output(print(bundle(R1 = one(1))), "  R1: 1")
})
