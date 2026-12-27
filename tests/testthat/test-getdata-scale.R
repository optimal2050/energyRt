# getData(proframe =, commframe =, unit =): results summed to the frames of the
# process and commodity scales.

# coal and gas plants, a wind farm of two clusters, two demands of electricity
# of which one follows a weather series; fuels in PJ, electricity in GWh
gs_scen <- local({
  s <- NULL
  function() {
    skip_if_no_solver()
    if (!is.null(s)) return(s)
    m <- vt_model(
      newCommodity("GAS", timeframe = "ANNUAL", unit = "PJ"),
      newCommodity("LAND", timeframe = "ANNUAL"),
      newSupply("SUP_GAS", commodity = "GAS", supply = data.frame(cost = 1)),
      newTechnology("EGAS", input = list(comm = "GAS"),
                    output = list(comm = "ELC"),
                    ceff = data.frame(comm = "GAS", cinp2use = 100),
                    capacity = data.frame(stock = 5, ncap.up = 0),
                    cap2act = 1),
      newTechnology("EWIN", desc = "Wind farm", output = list(comm = "ELC"),
                    cluster = c("hi", "lo"),
                    afs = data.frame(cluster = c("hi", "lo"),
                                     timeslice = "ANNUAL", afs.fx = c(.4, .2)),
                    capacity = data.frame(cluster = c("hi", "lo"),
                                          stock = c(5, 5), ncap.up = 0),
                    vintage = data.frame(olife = 25L), cap2act = 1,
                    units = list(capacity = "GW")),
      newWeather("WLOAD", timeframe = "SEASON", weather = data.frame(
        timeslice = c("WIN", "SPR", "SUM", "AUT"), wval = c(2, 1, .5, 1))),
      newDemand("DEM_IND", desc = "Industry", commodity = "ELC", unit = "GWh",
                demand = data.frame(timeslice = c("WIN", "SUM"), demand = 10),
                weather = data.frame(weather = "WLOAD", wdem = 1)),
      name = "gs")
    for (k in c("COA", "ELC")) {
      m <- update_units(m, k, if (k == "COA") "PJ" else "GWh")
    }
    s <<- vt_solve(vt_interp(m, "gs"))
    s
  }
})

# declare the unit of a commodity of the shared small model
update_units <- function(m, comm, unit) {
  for (r in seq_along(m@data)) {
    o <- m@data[[r]]@data[[comm]]
    if (is.null(o)) next
    m@data[[r]]@data[[comm]] <- update(o, unit = unit)
  }
  m
}

gs <- function(...) {
  as.data.frame(getData(gs_scen(), ..., merge = TRUE, timeframe = "ANNUAL"))
}

test_that("proframe sums processes to a frame and keeps the total", {
  raw <- gs("vTechOut")
  d <- gs("vTechOut", proframe = c("flow", "carrier"))
  expect_false(any(c("process", "base", "cluster") %in% names(d)))
  expect_equal(sum(d$value), sum(raw$value))
  i <- grepl("^EWIN", raw$process) & raw$year == 2020 & raw$region == "R1"
  expect_equal(d$value[d$carrier == "Wind" & d$year == 2020 & d$region == "R1"],
               sum(raw$value[i]))
  expect_equal(unique(d$unit), "GWh")
  # rows in the order of the scale
  s <- nestedscales::scale_members(getProcessScale(gs_scen()), "carrier")
  expect_false(is.unsorted(match(d$carrier[d$year == 2020 & d$region == "R1"], s)))
})

test_that("the objects can be kept beside their groups", {
  d <- gs("vTechOut", proframe = c("carrier", "process"),
          commframe = c("kind", "comm"))
  expect_equal(nrow(d), nrow(gs("vTechOut")))
  expect_true(all(c("carrier", "process", "kind", "comm") %in% names(d)))
  d <- gs("vTechOut", proframe = "base")
  expect_setequal(d$base, unique(sub("_CL.*", "", gs("vTechOut")$process)))
  # a frame of both scales is named after its object
  d <- gs("vTechOut", proframe = "carrier", commframe = "carrier")
  expect_true(all(c("process.carrier", "comm.carrier") %in% names(d)))
})

test_that("different units are converted or refused, never added", {
  a <- gs("vSupOut", unit = "GWh")
  b <- gs("vSupOut")
  expect_equal(a$value, b$value * convert("PJ", "GWh", 1))
  expect_equal(unique(a$unit), "GWh")
  both <- c("vTechOut", "vTechInp")
  d <- gs(both, proframe = "block", commframe = "kind", unit = "PJ")
  expect_equal(unique(d$unit), "PJ")
  expect_error(gs("vTechOut", unit = "nope"), "convert")

  # a mixture in one variable
  df <- data.frame(scenario = "s", name = "vTechInp", process = c("A", "B"),
                   comm = c("COA", "ELC"), value = 1:2)
  use <- list(
    pro = list(table = data.frame(process = c("A", "B"), flow = "F"),
               leaf = "process", frames = "flow", order = list(flow = "F")),
    com = list(table = data.frame(comm = c("COA", "ELC"), kind = "Energy"),
               leaf = "comm", frames = "kind", order = list(kind = "Energy")),
    units = list(commodity = c(COA = "PJ", ELC = "GWh")), base = character())
  f <- function(...) energyRt:::.scale_frame_df(df, use, ...)
  expect_error(f("flow", "kind", NULL), "GWh and PJ in .*flow = F")
  expect_equal(f("flow", "kind", "PJ")$value, 1 + 2 * convert("GWh", "PJ", 1))
  expect_equal(f("flow", NULL, NULL)$unit, c("PJ", "GWh"))
  use$units$commodity[["COA"]] <- "km2"
  expect_error(f("flow", "kind", "PJ"), "cannot|converted")
  use$units$commodity[["COA"]] <- NA
  expect_warning(d <- f("flow", "kind", "PJ"), "COA")
  expect_true(is.na(d$unit))
})

test_that("vDemInp is split between the demands of a commodity", {
  raw <- gs("vDemInp")
  d <- gs("vDemInp", proframe = "flow")
  expect_setequal(d$flow, c("Industry", "NotSpecified"))
  expect_equal(sum(d$value), sum(raw$value))
  one <- d[d$year == 2020 & d$region == "R1", ]
  # 10 in winter at twice the load, 10 in summer at half of it
  expect_equal(one$value[one$flow == "Industry"], 25)
  expect_equal(one$value[one$flow == "NotSpecified"], 60)
})

test_that("the energy balance of electricity closes", {
  out <- c("vTechOut", "vSupOut")
  d <- gs(c(out, "vTechInp", "vDemInp"), proframe = "flow",
          commframe = "carrier", unit = "PJ")
  d$value <- d$value * ifelse(d$name %in% out, 1, -1)
  fuel <- d[d$carrier %in% c("FossilCoal", "FossilGas"), ]
  expect_equal(sum(fuel$value), 0, tolerance = 1e-6)
  bal <- gs("vBalance", unit = "PJ")
  expect_equal(sum(d$value[d$carrier == "Electricity"]),
               sum(bal$value[bal$comm == "ELC"]), tolerance = 1e-6)
})

test_that("what is not summed keeps its shape", {
  s <- gs_scen()
  # an input parameter is a rate: columns are added, rows stay
  a <- getData(s, "pTechCinp2use", merge = TRUE)
  b <- getData(s, "pTechCinp2use", merge = TRUE, proframe = "flow")
  expect_equal(nrow(a), nrow(b))
  expect_true(all(c("flow", "process") %in% names(b)))
  expect_equal(getData(s, "vObjective", merge = TRUE, proframe = "flow")$value,
               getData(s, "vObjective", merge = TRUE)$value)
  # nothing asked, nothing added
  expect_false("unit" %in% names(getData(s, "vTechOut", merge = TRUE)))
})

test_that("capacity is summed in the unit of the processes", {
  d <- gs("vTechCap", proframe = "carrier", process = "EWIN")
  expect_equal(unique(d$unit), "GW")
  expect_equal(unique(d$carrier), "Wind")
  expect_equal(sum(d$value), sum(gs("vTechCap", process = "EWIN")$value))
})

test_that("unknown frames are errors, own levels are frames", {
  s <- gs_scen()
  expect_error(getData(s, "vTechOut", proframe = "zz"), "Unknown 'proframe'")
  expect_error(getData(s, "vTechOut", commframe = "zz"), "Unknown 'commframe'")
  expect_error(getData(s, "vTechOut", proframe = c("flow", "flow")), "once")
  s <- setProcessScale(s, map = data.frame(process = "ECOA", ets = "ETS"))
  d <- getData(s, "vTechOut", merge = TRUE, proframe = "ets")
  expect_setequal(d$ets, c("ETS", NA))
})

test_that("several scenarios use the scale of each", {
  a <- gs_scen()
  b <- setProcessScale(a, map = data.frame(process = "ECOA", flow = "CHPPlants"))
  d <- getData(list(a = a, b = b), "vTechOut", merge = TRUE, proframe = "flow")
  expect_false("CHPPlants" %in% d$flow[d$scenario == "a"])
  expect_true("CHPPlants" %in% d$flow[d$scenario == "b"])
})

test_that("the tiers of a clustered commodity have its groups and unit", {
  tiers <- c("hi", "lo")
  m <- vt_model(
    newCommodity("LAND", timeframe = "ANNUAL", unit = "km2", cluster = tiers),
    newSupply("RES_LAND", commodity = "LAND", cluster = tiers,
              supply = data.frame(cluster = tiers, ava.up = 100)),
    newTechnology("EWIN", desc = "Wind farm", output = list(comm = "ELC"),
                  aux = data.frame(acomm = "LAND"), cluster = tiers,
                  aeff = data.frame(acomm = "LAND", cap2ainp = 1),
                  vintage = data.frame(olife = 25L), cap2act = 1),
    name = "gt")
  s <- vt_interp(m, "gt")
  nm <- grep("^LAND", s@modInp@sets$comm, value = TRUE)
  expect_length(nm, 2)
  look <- .scale_lookup(list(s), "commodity")$table
  expect_equal(look$kind[match(nm, look$comm)], rep("Resource", 2))
  expect_equal(unname(.scale_units(s)$commodity[nm]), rep("km2", 2))
})
