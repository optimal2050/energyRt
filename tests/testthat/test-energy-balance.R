# energy_balance(): the balances of all energy commodities in one table.

# three regions in two zones: gas balanced by zone, a wind farm, a line that
# loses, two demands of electricity of which one is in industry
eb_scen <- local({
  s <- NULL
  function() {
    skip_if_no_solver()
    skip_if_not_installed("geoscales")
    if (!is.null(s)) return(s)
    regs <- c("A1", "A2", "B1")
    gs <- geoscales::geoscale_from_leaftable(
      data.frame(nation = "N", zone = c("ZA", "ZA", "ZB"), region = regs),
      geoframes = c("nation", "zone", "region"), key = "region", name = "eb")
    m <- newModel(
      "eb", region = regs, discount = 0,
      calendar = newCalendar(timetable = make_timetable(struct = list(
        ANNUAL = "ANNUAL", SEASON = c("WIN", "SUM"))), name = "eb"),
      horizon = newHorizon(2020:2021, intervals = c(1, 1)),
      repo = newRepository(
        "eb",
        newCommodity("GAS", timeframe = "ANNUAL", geoframe = "zone",
                     unit = "PJ"),
        newCommodity("ELC", timeframe = "SEASON", unit = "GWh"),
        newCommodity("CO2", timeframe = "ANNUAL", unit = "kt"),
        newSupply("SUP_GAS", commodity = "GAS", geoframe = "zone",
                  supply = data.frame(cost = 1)),
        newTechnology("EGAS", input = list(comm = "GAS"),
                      output = list(comm = "ELC"), region = c("A1", "B1"),
                      ceff = data.frame(comm = "GAS", cinp2use = 100),
                      capacity = data.frame(stock = 500, ncap.up = 0),
                      vintage = data.frame(olife = 30L), cap2act = 1),
        newTechnology("EWIN", desc = "Wind farm", output = list(comm = "ELC"),
                      afs = data.frame(timeslice = "ANNUAL", afs.fx = 0.5),
                      capacity = data.frame(stock = 20, ncap.up = 0),
                      vintage = data.frame(olife = 30L), cap2act = 1),
        newTrade("LINE", commodity = "ELC", cap2act = 1,
                 routes = data.frame(src = c("A1", "B1"), dst = "A2"),
                 trade = data.frame(teff = 0.9),
                 capacity = data.frame(stock = 100, ncap.up = 0),
                 vintage = data.frame(olife = 30L)),
        newDemand("DEM_ELC", commodity = "ELC", demand = data.frame(
          timeslice = c("WIN", "SUM"), demand = c(30, 20))),
        newDemand("DEM_IND", desc = "Industry", commodity = "ELC",
                  demand = data.frame(timeslice = c("WIN", "SUM"),
                                      demand = 10))))
    m <- setGeoscale(m, gs)
    s <<- vt_solve(vt_interp(m, "eb"))
    s
  }
})

eb <- function(...) as.data.frame(energy_balance(eb_scen(), ...))
eb_sum <- function(d, by) {
  v <- tapply(d$value, d[by], sum)
  max(abs(v), na.rm = TRUE)
}

test_that("every carrier sums to zero", {
  d <- eb(unit = "GWh")
  expect_named(d, c("scenario", "year", "block", "flow", "carrier", "unit",
                    "value"))
  expect_setequal(d$year, 2020:2021)
  expect_lt(eb_sum(d, c("carrier", "year")), 1e-4)
  expect_setequal(unique(d$carrier), c("FossilGas", "Electricity", "Wind"))
  expect_equal(unique(d$unit), "GWh")
})

test_that("the rows are the results of the model", {
  s <- eb_scen()
  d <- eb(year = 2020, unit = "GWh")
  v <- function(flow, carrier) sum(d$value[d$flow == flow &
                                             d$carrier == carrier])
  tot <- function(name, ...) {
    sum(getData(s, name, ..., year = 2020, timeframe = "ANNUAL", merge = TRUE,
                unit = "GWh")$value)
  }
  expect_equal(v("Production", "FossilGas"), tot("vSupOut"), tolerance = 1e-6)
  expect_equal(v("ElectricityPlants", "FossilGas"), -tot("vTechInp"),
               tolerance = 1e-6)
  # both demands, each in its own row
  expect_equal(v("Industry", "Electricity"), -60, tolerance = 1e-6)
  expect_equal(v("NotSpecified", "Electricity"), -150, tolerance = 1e-6)
  # the line leaves its losses
  expect_equal(v("Transmission", "Electricity"), -0.1 * tot("vTradeIr"),
               tolerance = 1e-6)
  expect_false("NetImport" %in% d$flow)
})

test_that("a plant without an energy input is production of its carrier", {
  d <- eb(year = 2020, unit = "GWh")
  # three farms of 10
  w <- d[d$carrier == "Wind", ]
  expect_equal(w$value[w$flow == "Production"], 30, tolerance = 1e-6)
  expect_equal(w$value[w$flow == "ElectricityPlants"], -30, tolerance = 1e-6)
  p <- eb(year = 2020, unit = "GWh", primary = FALSE)
  expect_false("Wind" %in% p$carrier)
  e <- function(x) x$value[x$flow == "ElectricityPlants" &
                             x$carrier == "Electricity"]
  expect_equal(e(p), e(d))
  # a gas plant stays one when its gas is not in the balance
  g <- eb(year = 2020, commodity = "ELC")
  expect_setequal(g$carrier, c("Electricity", "Wind"))
  expect_equal(e(g), e(d), tolerance = 1e-6)
})

test_that("a region has its net import and what it takes from its zone", {
  d <- eb(year = 2020, region = c("A2", "A1", "ZA", "N"), unit = "GWh")
  expect_equal(unique(d$region), c("A2", "A1", "ZA", "N"))
  expect_lt(eb_sum(d, c("carrier", "region")), 1e-4)
  v <- function(r, flow) sum(d$value[d$region == r & d$flow == flow])
  # A2 has no gas plant: 70 of demand less 10 of wind come by the line
  expect_equal(v("A2", "NetImport"), 60, tolerance = 1e-6)
  expect_false("FromZone" %in% d$flow[d$region == "A2"])
  expect_lt(v("A1", "NetImport"), 0)
  expect_equal(v("A1", "FromZone"),
               -sum(d$value[d$region == "A1" & d$carrier == "FossilGas" &
                              d$flow == "ElectricityPlants"]),
               tolerance = 1e-6)
  # the zone holds the supply of its gas
  expect_false("FromZone" %in% d$flow[d$region %in% c("ZA", "N")])
  n <- d[d$region == "N", setdiff(names(d), "region")]
  expect_equal(n, eb(year = 2020, unit = "GWh"), ignore_attr = TRUE)
})

test_that("frames of both scales make the rows and columns", {
  d <- eb(year = 2020, unit = "PJ", proframe = c("block", "carrier"),
          commframe = c("carrier", "comm"))
  expect_true(all(c("process.carrier", "comm.carrier", "comm") %in% names(d)))
  expect_lt(eb_sum(d, "comm.carrier"), 1e-6)
  p <- eb(year = 2020, unit = "PJ", proframe = c("flow", "process"))
  expect_true(all(c("SUP_GAS", "EGAS", "EWIN", "DEM_IND") %in% p$process))
  expect_error(eb(unit = "PJ", proframe = "nope"), "proframe")
  expect_error(eb(unit = "PJ", commframe = NULL), "at least one")
})

test_that("units are converted or refused", {
  expect_error(eb(), "ELC in GWh; GAS in PJ")
  a <- eb(year = 2020, unit = "GWh")
  b <- eb(year = 2020, unit = "PJ")
  expect_equal(a$value, b$value * convert("PJ", "GWh", 1))
  expect_error(eb(unit = "km2"), "cannot be converted")
  expect_error(eb(unit = "nope"), "convert")
  # one unit needs no conversion
  d <- eb(commodity = "ELC", year = 2020)
  expect_equal(unique(d$unit), "GWh")
  expect_error(eb(commodity = "NOPE", unit = "PJ"), "energy_balance.*NOPE")
})

test_that("a correction of the scale moves a row", {
  s <- setProcessScale(eb_scen(), map = data.frame(process = "DEM_ELC",
                                                   flow = "Buildings"))
  d <- as.data.frame(energy_balance(s, year = 2020, unit = "GWh"))
  expect_false("NotSpecified" %in% d$flow)
  expect_equal(d$value[d$flow == "Buildings"], -150, tolerance = 1e-6)
})

test_that("scenarios stand one below the other", {
  a <- eb_scen()
  b <- a
  b@name <- "other"
  d <- energy_balance(list(a, b), year = 2020, unit = "GWh")
  expect_equal(unique(d$scenario), c("eb", "other"))
  expect_equal(d$value[d$scenario == "eb"], d$value[d$scenario == "other"])
  expect_error(energy_balance(list(a, a), unit = "GWh"), "same name")
  # the names of the list come first
  n <- energy_balance(list(REF = a, b), year = 2020, unit = "GWh")
  expect_equal(unique(n$scenario), c("REF", "other"))
  expect_equal(n$value, d$value)
  expect_error(energy_balance(1), "solved `scenario`")
})

test_that("print shows carriers in columns, subtotals and the sum", {
  d <- energy_balance(eb_scen(), unit = "GWh")
  out <- capture.output(r <- withVisible(print(d)))
  expect_false(r$visible)
  expect_length(grep("^Energy balance: eb, 202[01], GWh", out), 2)
  expect_match(out[2], "Natural gas +Wind +Electricity +Total")
  for (k in c("^  Production", "^Supply", "^Electricity plants",
              "^Transmission losses", "^  Industry", "^  Not specified",
              "^Final consumption")) {
    expect_length(grep(k, out), 2)
  }
  expect_match(grep("^Sum", out, value = TRUE), "^Sum[ 0.]+$")
  out <- capture.output(print(energy_balance(eb_scen(), year = 2020,
                                             region = "A1", unit = "GWh")))
  expect_true(any(grepl("^  Net import from regions", out)))
  expect_true(any(grepl("^  From the zone", out)))
  # without its frames it is data
  expect_output(print(d[1:2, c("flow", "carrier", "value")]), "FossilGas")
})

test_that("autoplot draws the rows of the table by carrier", {
  skip_if_not_installed("ggplot2")
  b <- energy_balance(eb_scen(), year = 2020, unit = "GWh")
  p <- autoplot(b)
  expect_s3_class(p, "ggplot")
  expect_equal(sum(p$data$value[p$data$carrier == "Natural gas"]), 0,
               tolerance = 1e-6)
  # from the top in the order of the table
  expect_equal(rev(levels(p$data$row)),
               c("Production", "Electricity plants", "Transmission losses",
                 "Industry", "Not specified"))
  # only the plants both take and give
  dot <- function(p) Filter(function(l) inherits(l$geom, "GeomPoint"), p$layers)
  expect_equal(as.character(dot(p)[[1]]$data$row), "Electricity plants")
  expect_equal(dot(p)[[1]]$data$value,
               sum(b$value[b$flow == "ElectricityPlants"]))
  expect_length(dot(autoplot(b, total = FALSE)), 0)
  # consumption without sectors is named as in the table
  s <- autoplot(energy_balance(eb_scen(), year = 2020, unit = "GWh",
                               proframe = "block"))
  expect_true("Final consumption" %in% levels(s$data$row))
  expect_error(autoplot(b[, c("flow", "carrier")]), "frames")
})

test_that("autoplot puts years beside each other, regions below", {
  skip_if_not_installed("ggplot2")
  f <- function(...) {
    b <- energy_balance(eb_scen(), unit = "GWh", ...)
    nrow(ggplot2::ggplot_build(autoplot(b))$layout$layout)
  }
  expect_equal(f(year = 2020), 1)
  expect_equal(f(), 2)
  expect_equal(f(region = c("A1", "A2")), 4)
})

test_that("autoplot takes the colours of the carriers", {
  skip_if_not_installed("ggplot2")
  skip_if_not_installed("energypal")
  fill <- function(p, k) {
    p$scales$get_scales("fill")$palette(3)[[k]]
  }
  gas <- .carrier_match("FossilGas", "carriers")
  b <- energy_balance(eb_scen(), year = 2020, unit = "GWh")
  expect_equal(fill(autoplot(b), "Natural gas"), gas)
  k <- energy_balance(eb_scen(), year = 2020, unit = "GWh", commframe = "comm")
  expect_equal(fill(autoplot(k), "GAS"), gas)
  expect_null(autoplot(b, palette = FALSE)$scales$get_scales("fill"))
  # two commodities of one carrier are told apart
  two <- .energy_balance_colours(c("G1", "G2"), rep("FossilGas", 2), "carriers")
  expect_equal(length(unique(two)), 2)
})

test_that("the report section takes a unit and names what it leaves out", {
  skip_if_not_installed("ggplot2")
  r <- .energy_balance_report(eb_scen(), unit = "GWh")
  expect_named(r$tables, c("2020", "2021"))
  d <- r$tables[["2020"]]
  expect_equal(names(d)[1], "GWh")
  # the numbers of the printed table
  out <- capture.output(print(energy_balance(eb_scen(), unit = "GWh")))
  expect_equal(nrow(d), grep("^Sum", out)[1] - 2L)
  expect_equal(d$Total[d$GWh == "Final consumption"], "-210.0")
  expect_equal(r$note, "")
  # without a unit, one the commodities convert to
  expect_true(names(.energy_balance_report(eb_scen())$tables[[1]])[1] %in%
                c("PJ", "GWh"))
  # a commodity in tonnes stays out
  s <- eb_scen()
  units <- .scale_units(s)
  units$commodity[["GAS"]] <- "kt"
  local_mocked_bindings(.scale_units = function(scen) units)
  r <- .energy_balance_report(s, unit = "GWh")
  expect_match(r$note, "GAS (kt)", fixed = TRUE)
  expect_false("Natural gas" %in% names(r$tables[[1]]))
  # a long horizon is drawn for some of its years
  r <- .energy_balance_report(s, years = 1L)
  expect_match(r$note, "1 of the 2 milestone years")
  expect_length(r$tables, 2)
})

test_that("a commodity that one scenario lacks is left out of it alone", {
  a <- b <- eb_scen()
  b@modInp@sets$comm <- setdiff(b@modInp@sets$comm, "GAS")
  d <- as.data.frame(energy_balance(list(A = a, B = b), year = 2020,
                                    unit = "GWh", commodity = c("GAS", "ELC"),
                                    commframe = "comm", primary = FALSE))
  expect_setequal(d$comm[d$scenario == "A"], c("GAS", "ELC"))
  expect_setequal(d$comm[d$scenario == "B"], "ELC")
  expect_error(energy_balance(list(A = a, B = b), commodity = "NOPE"), "NOPE")
})

test_that("the report section of several scenarios shows the changes", {
  skip_if_not_installed("ggplot2")
  a <- eb_scen()
  r <- .energy_balance_report(list(REF = a, SAME = a), unit = "GWh")
  expect_named(r$tables, "Energy balance, REF, 2021")
  expect_match(r$note, "The same balance as in REF in 2021: SAME.", fixed = TRUE)
  expect_equal(r$plot$labels$title, "Energy balance")

  # double the numbers of one scenario: the change is the balance itself
  b <- energy_balance(list(REF = a, TWO = a), unit = "GWh")
  b$value[b$scenario == "TWO"] <- 2 * b$value[b$scenario == "TWO"]
  one <- b[b$scenario == "REF" & b$year == 2021, ]
  ch <- .energy_balance_change(b, "REF", "TWO", 2021)
  expect_equal(unique(ch$scenario), "TWO")
  expect_equal(ch$value, one$value[abs(one$value) > 1e-6])
  expect_equal(ch$flow, one$flow[abs(one$value) > 1e-6])
  # a row that only one of them has counts whole, in its place
  k <- b$scenario == "REF" & b$flow == "ElectricityPlants"
  ch <- .energy_balance_change(b[!k, ], "REF", "TWO", 2021)
  i <- b$scenario == "TWO" & b$year == 2021 & b$flow == "ElectricityPlants"
  expect_equal(sort(ch$value[ch$flow == "ElectricityPlants"]),
               sort(b$value[i]))
  expect_false(is.unsorted(match(ch$flow, attr(b, "members")$flow)))
})
