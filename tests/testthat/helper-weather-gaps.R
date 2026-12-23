# Models of one process that reads the weather series "W", one per class and
# kind of link: test-weather-gaps.R, test-weather-defval.R.

wg_ss <- c("WIN", "SUM")

wg_link <- function(...) data.frame(weather = "W", ...)

# one process of each class reading the series "W"
wg_reader <- list(
  technology = function(link = wg_link(waf.up = 1), ...) newTechnology(
    "OBJ", input = list(comm = "GAS"), output = list(comm = "ELC"),
    ceff = data.frame(comm = "GAS", cinp2use = 1), af = data.frame(af.up = 1),
    varom = data.frame(varom = 1), cap2act = 1,
    capacity = data.frame(stock = 5), weather = link, ...),
  storage = function() newStorage(
    "OBJ", commodity = "ELC", capacity = data.frame(stg.stock = 5, inp.stock = 5, out.stock = 5),
    af = data.frame(out.af.up = 1), weather = wg_link(out.waf.up = 1)),
  trade = function() newTrade(
    "OBJ", commodity = "ELC", routes = data.frame(src = "R1", dst = "R2"),
    trade = data.frame(src = "R1", dst = "R2", af.up = 1), cap2act = 1,
    capacity = data.frame(stock = 5),
    weather = wg_link(src = "R1", dst = "R2", waf.up = 1)),
  supply = function() newSupply(
    "OBJ", commodity = "ELC", supply = data.frame(ava.up = 4, cost = 1),
    weather = wg_link(wava.up = 1)),
  demand = function() newDemand(
    "OBJ", commodity = "ELC", demand = data.frame(demand = 1), weather = wg_link(wdem = 1)),
  import = function() newImport(
    "OBJ", commodity = "ELC", import = data.frame(imp.up = 4, price = 1),
    weather = wg_link(wimp.up = 1)),
  export = function() newExport(
    "OBJ", commodity = "ELC", export = data.frame(exp.up = 4, price = 200),
    weather = wg_link(wexp.up = 1)),
  # other bounds, an efficiency and a scaled parameter
  wafs = function() wg_reader$technology(
    wg_link(wafs.up = 1), afs = data.frame(timeslice = wg_ss, afs.up = 1)),
  wafc = function() newTechnology(
    "OBJ", input = list(comm = "GAS"), output = list(comm = "ELC"),
    ceff = data.frame(comm = c("GAS", "ELC"), cinp2use = c(1, NA), afc.up = c(NA, 1)),
    cap2act = 1, capacity = data.frame(stock = 5),
    weather = wg_link(comm = "ELC", wafc.up = 1)),
  wcinp2use = function() wg_reader$technology(wg_link(comm = "GAS", wcinp2use = 1)),
  wvarom = function() wg_reader$technology(wg_link(wvarom = 1))
)

wg_rows <- function(timeslice = wg_ss, region = c("R1", "R2"), wval = 1) {
  expand.grid(timeslice = timeslice, region = region, wval = wval, stringsAsFactors = FALSE)
}

wg_model <- function(reader, rows, timeframe = "SEASON", ...) {
  cal <- newCalendar(timetable = make_timetable(
    struct = list(ANNUAL = "ANNUAL", SEASON = wg_ss, PART = c("a", "b"))), name = "wgcal")
  newModel("wg", calendar = cal, region = c("R1", "R2"), discount = 0,
           horizon = suppressWarnings(newHorizon(
             intervals = data.frame(start = 2025L, mid = 2025L, end = 2025L))),
           repo = newRepository(
             "r", newCommodity("ELC", timeframe = "SEASON"), newCommodity("GAS", timeframe = "SEASON"),
             newDemand("DE", commodity = "ELC", demand = data.frame(demand = 10)),
             newImport("BACK", commodity = "ELC", import = data.frame(price = 100)),
             newSupply("SGAS", commodity = "GAS", supply = data.frame(cost = 1)),
             wg_reader[[reader]](),
             newWeather("W", timeframe = timeframe, weather = rows, ...)))
}

wg_interp <- function(mod, ...) suppressMessages(suppressWarnings(
  interpolate_model(mod, name = "wg", ondisk = FALSE, ...)))

wg_series <- function(scen) {
  d <- as.data.frame(get_data_slot(scen@modInp@parameters$pWeather))
  d[order(d$region, d$timeslice), c("region", "timeslice", "value")]
}

# a series below the seasons
wg_fine <- function() wg_rows(paste(rep(wg_ss, each = 2), c("a", "b"), sep = "_"))
