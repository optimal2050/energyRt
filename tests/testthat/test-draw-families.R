# =========================================================================== #
# draw() for vintaged and clustered storage, trade, supply, demand, import and
# export -- the variant layer the technology figure already had.
#
# The regression these tests exist for: every class but technology drew a
# family as ONE figure, merging the members' values into one label
# (`stg.invcost: 300/150`, `teff: [0.95, 0.99]`), and `vintage =` / `cluster =`
# were dropped without a word (storage, trade) or failed as unused arguments
# (supply, demand, import, export). Each member is now drawn on its own, with
# its own values, selected and indexed as for a technology.
#
# The checks read the TEXT drawn, so a member showing a merged label fails.
# =========================================================================== #

df_storage <- function() {
  newStorage("BAT", commodity = "ELC",
    vintage = data.frame(vintage = c("2025", "2035"),
                         start = c(2025, 2035), end = 2050, olife = 15),
    seff = data.frame(vintage = c("2025", "2035"), out.eff = c(0.92, 0.95)),
    invcost = data.frame(vintage = c("2025", "2035"),
                         stg.invcost = c(300, 150)))
}

df_trade <- function() {
  lt <- lossTranches(shares = c(0.4, 0.35, 0.25), loss = 0.03)
  newACLine("AC12", commodity = "ELC", from = "R1", to = "R2",
            reactance = 0.1, cluster = lt$cluster, trade = lt$trade)
}

df_supply <- function() {
  newSupply("RES_LAND", commodity = "LAND",
    cluster = data.frame(cluster = c("01", "02", "03")),
    supply = data.frame(cluster = c("01", "02", "03"), ava.up = 4,
                        cost = c(1, 2, 3)))
}

df_demand <- function() {
  newDemand("DEM", commodity = "ELC",
    cluster = data.frame(cluster = c("A", "B")),
    demand = data.frame(cluster = c("A", "B"), demand = c(5, 7)))
}

df_import <- function() {
  newImport("IMP", commodity = "GAS",
    cluster = data.frame(cluster = c("01", "02")),
    import = data.frame(cluster = c("01", "02"), price = c(5, 8)))
}

df_export <- function() {
  newExport("EXP", commodity = "OIL",
    cluster = data.frame(cluster = c("01", "02")),
    export = data.frame(cluster = c("01", "02"), price = c(50, 40)))
}

# Every text label drawn by `expr`, read off the display list.
df_text <- function(expr) {
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off(), add = TRUE)
  grid::grid.newpage()
  force(expr)
  out <- character()
  walk <- function(x) {
    if (inherits(x, "text")) out <<- c(out, as.character(x$label))
    if (!is.null(x$children)) for (ch in x$children) walk(ch)
  }
  walk(grid::grid.grab())
  out
}

has <- function(txt, pattern) any(grepl(pattern, txt, fixed = TRUE))

# --------------------------------------------------------------------------- #

test_that("storage: each vintage is drawn with its own values", {
  newest <- df_text(draw(df_storage()))
  expect_true("BAT" %in% newest)
  expect_true("VIN2035" %in% newest)
  expect_true(has(newest, "0.95"))
  expect_false(has(newest, "0.92"))        # not merged with the 2025 member
  expect_true(has(newest, "VIN2025"))      # the older vintage, as a ghost

  older <- df_text(draw(df_storage(), vintage = "2025"))
  expect_true("VIN2025" %in% older)
  expect_true(has(older, "0.92"))
  expect_false(has(older, "0.95"))
})

test_that("trade: each loss tranche is drawn with its own teff", {
  t2 <- df_text(draw(df_trade(), cluster = "T2", node = "R1"))
  expect_true("AC12, node: R1" %in% t2)
  expect_true(has(t2, "CLT2  (2 of 3)"))   # the rail caption
  expect_true(has(t2, "teff: 0.97"))
  expect_false(has(t2, "teff: ["))         # no merged range of all tranches
  t3 <- df_text(draw(df_trade(), cluster = 3, node = "R2", variant_name = TRUE))
  expect_true(has(t3, "AC12_CLT3, node: R2"))
})

test_that("trade: one route with both ends by default, one node on request", {
  tr <- newTrade("TRD", commodity = "ELC",
    routes = data.frame(src = c("R1", "R2"), dst = c("R2", "R3")),
    trade = data.frame(src = c("R1", "R2"), dst = c("R2", "R3"),
                       teff = c(0.95, 0.9)),
    aux = data.frame(acomm = c("LOSS", "STEEL"), unit = c("PJ", "kt")),
    aeff = data.frame(acomm = c("LOSS", "STEEL"), src = c("R1", NA),
                      dst = c("R2", NA), region = c(NA, "R1"),
                      csrc2aout = c(0.05, NA), ncap2ainp = c(NA, 10)),
    weather = data.frame(weather = "ICE", waf.up = 1))
  r1 <- df_text(draw(tr))
  expect_true(has(r1, "TRD, route: R1"))
  expect_true(all(c("ELC (R1)", "ELC (R2)", "LOSS, R1 (PJ)",
                    "STEEL, R1 (kt)", "ICE") %in% r1))
  expect_true(has(r1, "teff: 0.95"))
  expect_true(has(r1, "ncap2ainp: 10"))
  expect_true(has(r1, "route 1 of 2"))
  r2 <- df_text(draw(tr, route = c("R2", "R3")))
  expect_true(has(r2, "teff: 0.90"))
  expect_false("LOSS, R1 (PJ)" %in% r2)
  expect_error(draw(tr, route = c("R3", "R1")), "no route")
  n2 <- df_text(draw(tr, node = "R2"))
  expect_true(has(n2, "TRD, node: R2"))
  expect_true(all(c("ELC (R1)", "ELC (R3)") %in% n2))
  expect_false(has(n2, "STEEL"))
})

test_that("trade: availability, weather, costs and capacity bounds are drawn", {
  tr <- newTrade("TRD", commodity = "GAS",
    routes = data.frame(src = c("R1", "R2"), dst = c("R2", "R3")),
    trade = data.frame(src = c("R1", "R2"), dst = c("R2", "R3"),
                       af.up = c(0.7, 0.9), afs.up = c(0.5, 0.6),
                       reactance = 0.1),
    varom = data.frame(src = c("R1", "R2"), dst = c("R2", "R3"),
                       varom = c(1, 4), markup = c(2, 3)),
    invcost = data.frame(region = c("R1", "R2", "R3"),
                         invcost = c(500, 600, 700)),
    fixom = data.frame(fixom = 5),
    capacity = data.frame(ncap.up = 8),
    weather = data.frame(weather = "TEMP", wteff = 1))
  r1 <- df_text(draw(tr))
  for (k in c("af.up: 0.7", "afs.up: 0.5", "varom: 1", "markup: 2",
              "wteff: 1", "invcost: 500 (R1), 600 (R2)", "fixom: 5",
              "ncap.up: 8")) {
    expect_true(has(r1, k), info = k)
  }
  expect_false(has(r1, "reactance"))
  expect_false(has(r1, "700"))
  n3 <- df_text(draw(tr, node = "R3"))
  expect_true(has(n3, "invcost: 700 (R3)"))
  expect_true(has(n3, "varom: 4"))
  expect_false(has(n3, "varom: 1"))
})

test_that("supply, demand, import, export: one cluster, its own values", {
  sup <- df_text(draw(df_supply(), cluster = "02"))
  expect_true(all(c("RES_LAND", "CL02  (2 of 3)") %in% sup))
  expect_true(has(sup, "2.00"))
  expect_false(has(sup, "3.00"))

  dem <- df_text(draw(df_demand(), cluster = "B"))
  expect_true("DEM" %in% dem)
  expect_true(has(dem, "7"))

  imp <- df_text(draw(df_import()))        # default: the first cluster
  expect_true("IMP" %in% imp)
  expect_true(has(imp, "5.00"))

  exp <- df_text(draw(df_export(), cluster = "02"))
  expect_true("EXP" %in% exp)
  expect_true(has(exp, "40"))
})

test_that("every class: each selection and style draws, the stack stays balanced", {
  cases <- list(
    list(df_storage(), list(vintage = NULL), list(vintage = "2025"),
         list(vintage = 1L), list(vintage = "all")),
    list(df_trade(), list(cluster = NULL), list(cluster = "T3"),
         list(cluster = 2L, cluster_style = "deck"),
         list(cluster = "T1", cluster_style = "none"), list(cluster = "all")),
    list(df_supply(), list(cluster = "03"), list(cluster = "all")),
    list(df_demand(), list(cluster = "A", cluster_style = "deck"),
         list(cluster = "all")),
    list(df_import(), list(cluster = "02"), list(cluster = "all")),
    list(df_export(), list(cluster = 1L), list(cluster = "all"))
  )
  for (cs in cases) {
    obj <- cs[[1]]
    for (sel in cs[-1]) {
      grDevices::pdf(NULL)
      grid::grid.newpage()
      depth0 <- length(grid::current.vpPath())
      expect_silent(do.call(draw, c(list(obj), sel)))
      expect_equal(length(grid::current.vpPath()), depth0,
                   info = paste(class(obj)[1], deparse(sel)))
      grDevices::dev.off()
    }
  }
})

test_that("an unknown member is refused by name, listing the real ones", {
  expect_error(df_text(draw(df_storage(), vintage = "2040")), "Unknown vintage")
  expect_error(df_text(draw(df_trade(), cluster = "T9")),
               "Available: T1, T2, T3")
  expect_error(df_text(draw(df_supply(), cluster = 7L)), "out of range")
})

test_that("`\"all\"` lays out one panel per member", {
  members <- paste0("RES_LAND_CL0", 1:3)
  one <- df_text(draw(df_supply(), cluster = "01", variant_name = TRUE))
  all <- df_text(draw(df_supply(), cluster = "all", variant_name = TRUE))
  expect_true(all(members %in% all))
  expect_equal(members %in% one, c(TRUE, FALSE, FALSE))
  # under its own name each panel says which member it is
  own <- df_text(draw(df_supply(), cluster = "all"))
  expect_equal(sum(own == "RES_LAND"), 3L)
  expect_true(all(c("CL01", "CL02", "CL03") %in% own))
})

test_that("`variant_name` puts the member into the title", {
  title <- function(...) df_text(draw(...))
  expect_false(has(title(df_storage()), "BAT_VIN2035"))
  expect_true(has(title(df_storage(), variant_name = TRUE), "BAT_VIN2035"))
  land <- newCommodity("LAND", cluster = data.frame(cluster = c("01", "02")))
  expect_false(has(title(land), "LAND_CL01"))
  expect_true(has(title(land, variant_name = TRUE), "LAND_CL01"))
  expect_error(title(df_storage(), variant_name = NA), "TRUE or FALSE")
})

test_that("an object without variants draws exactly as its one-member path", {
  plain <- newSupply("SUP", commodity = "GAS", supply = data.frame(cost = 1))
  expect_equal(df_text(draw(plain)), df_text(energyRt:::.draw_supply_one(plain)))
  stg <- newStorage("STG", commodity = "ELC",
                    seff = data.frame(out.eff = 0.9))
  expect_equal(df_text(draw(stg)), df_text(energyRt:::.draw_storage_one(stg)))
})

test_that("storage and trade ghosts are bare boxes: no title, no flows", {
  txt <- df_text(energyRt:::.draw_ghost_box(0.4, 0.6))
  expect_true(all(!nzchar(txt)))           # no visible text
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off(), add = TRUE)
  grid::grid.newpage()
  energyRt:::.draw_ghost_box(0.4, 0.6)
  expect_false(any(grepl("lines", grid::grid.ls(print = FALSE)$name)))  # no arrows
})
