# Commodity and process scales: assignment from the objects, corrections, and
# what the interpolation stores.

ps_topia <- local({
  m <- NULL
  function() {
    if (is.null(m)) m <<- suppressMessages(build_topia(as = "model"))
    m
  }
})

ps_row <- function(x, id, what = "process") {
  s <- if (what == "process") getProcessScale(x) else getCommodityScale(x)
  d <- as.data.frame(s)
  d[match(id, d[[if (what == "process") "process" else "comm"]]), , drop = FALSE]
}

ps_meta <- function(s, i) attr(s, "meta", exact = TRUE)[[i]]

# two processes of a vintaged and clustered technology, on the small calendar
ps_model <- function(name, ...) {
  vt_model(
    newTechnology("EWIN", desc = "Wind farm", output = list(comm = "ELC"),
                  cluster = c("hi", "lo"),
                  afs = data.frame(cluster = c("hi", "lo"),
                                   timeslice = "ANNUAL", afs.up = c(.4, .2)),
                  invcost = data.frame(invcost = 150),
                  vintage = data.frame(olife = 25L), cap2act = 1),
    ..., name = name)
}

test_that("TOPIA commodities are assigned", {
  r <- ps_row(ps_topia(), c("COA", "ELC", "CO2", "LANDS"), "commodity")
  expect_equal(r$kind, c("Energy", "Energy", "Emission", "Resource"))
  expect_equal(r$carrier, c("FossilCoal", "Electricity", NA, NA))
  d <- as.data.frame(getCommodityScale(ps_topia()))
  expect_false("Other" %in% d$kind)
})

test_that("TOPIA processes are assigned", {
  r <- ps_row(ps_topia(), c("SUP_COA", "IMP_COA", "EXP_H2", "ECOA", "ESOL",
                            "STG_HYD", "H2PEM", "STG_ELC", "DEM_ELC", "VOLL",
                            "RES_LANDS"))
  expect_equal(r$flow, c("Production", "Imports", "Exports",
                         rep("ElectricityPlants", 3), "HydrogenPlants",
                         "Storage", "NotSpecified", "Unserved", "Resources"))
  expect_equal(r$block, c(rep("Supply", 3), rep("Transformation", 5),
                          "FinalConsumption", "Unserved", "NonEnergy"))
  expect_equal(r$type[4:8], c("CoalFired", "Solar", "Hydro",
                              "HydrogenProduction", "Storage"))
  d <- as.data.frame(getProcessScale(ps_topia()))
  expect_false("Other" %in% d$block)
  expect_true(all(d$flow[grepl("^TBD_", d$process)] == "Transmission"))
  expect_equal(nestedscales::scale_label(getProcessScale(ps_topia()),
                                         "ElectricityPlants", "flow"),
               "Electricity plants")
})

test_that("losses, potentials, services and converters are told apart", {
  m <- newModel("ps", region = "R1", repo = newRepository(
    "r",
    newCommodity("CNG"), newCommodity("LAND", unit = "kha"),
    newCommodity("CNG_LEAK"), newCommodity("CNG_REFUEL"),
    newCommodity("SINK", desc = "Stored CO2 in geological formations"),
    newCommodity("ELC"), newCommodity("UHV"),
    newCommodity("PKM", unit = "bpkm", desc = "Passenger cars"),
    newSupply("RES_SINK", commodity = "SINK"),
    newTechnology("REFUEL", input = list(comm = "LAND"),
                  output = list(comm = "CNG_REFUEL"),
                  aux = data.frame(acomm = "CNG_LEAK"),
                  aeff = data.frame(acomm = "CNG_LEAK", act2aout = .01)),
    newTechnology("CAR", input = list(comm = "CNG"),
                  output = list(comm = "PKM"),
                  aux = data.frame(acomm = "CNG_REFUEL"),
                  aeff = data.frame(acomm = "CNG_REFUEL", act2ainp = 1)),
    newTechnology("UP", input = list(comm = "ELC"), output = list(comm = "UHV")),
    newTechnology("DOWN", input = list(comm = "UHV"),
                  output = list(comm = "ELC"))))
  r <- ps_row(m, c("CNG", "CNG_LEAK", "CNG_REFUEL", "SINK", "PKM", "UHV"),
              "commodity")
  expect_equal(r$kind, c("Energy", "Emission", "Service", "Resource",
                         "Service", "Energy"))
  expect_equal(r$carrier[c(1, 6)], c("FossilGas", "Electricity"))
  r <- ps_row(m, c("RES_SINK", "REFUEL", "CAR", "UP"))
  expect_equal(r$flow, c("Resources", "Infrastructure", "Transport",
                         "Conversion"))
  expect_equal(r$type[3], "Road")
})

test_that("a correction moves the levels above and adds up", {
  m <- setProcessScale(ps_topia(),
                       map = data.frame(process = "EBIO", flow = "CHPPlants"))
  r <- ps_row(m, "EBIO")
  expect_equal(c(r$block, r$sector, r$type),
               c("Transformation", "EnergyTransformation", "CHPPlants"))
  m <- setProcessScale(m, map = data.frame(process = c("ECOA", "EGAS"),
                                           ets = "ETS"))
  r <- ps_row(m, c("EBIO", "ECOA", "EGAS"))
  expect_equal(r$flow[1], "CHPPlants")
  expect_equal(r$ets, c(NA, "ETS", "ETS"))
  a <- ps_meta(getProcessScale(m), "assigned")
  expect_equal(a$by[match(c("EBIO", "ENUC"), a$member)], c("map", "outputs"))

  k <- setCommodityScale(ps_topia(),
                         map = data.frame(comm = "COA", type = "Lignite"))
  expect_equal(unlist(ps_row(k, "COA", "commodity")[c("carrier", "type")],
                      use.names = FALSE), c("FossilCoal", "Lignite"))
  # the process scale follows the corrected commodities
  k <- setCommodityScale(ps_topia(),
                         map = data.frame(comm = "COA", carrier = "FossilGas"))
  expect_equal(ps_row(k, "ECOA")$type, "GasFired")
})

test_that("wrong corrections are errors", {
  bad <- function(...) setProcessScale(ps_topia(), map = data.frame(...))
  expect_error(bad(process = "XX", flow = "Storage"), "no such process.*XX")
  expect_error(bad(process = "ECOA", flow = "XX"), "no flow 'XX'")
  expect_error(bad(process = "ECOA", flow = "Storage", block = "Supply"),
               "belongs to 'Transformation'")
  expect_error(bad(process = "ECOA", type = "Rail", sector = "Industry"),
               "belongs to 'Transport'")
  expect_error(bad(process = c("ECOA", "ECOA"), flow = "Storage"), "once")
  expect_error(bad(process = "ECOA", known = "a"), "new level")
  expect_error(bad(comm = "ECOA"), "column `process`")
  expect_error(setCommodityScale(ps_topia(), map = data.frame(
    comm = "COA", type = "Lignite", carrier = "FossilGas")), "together")
  expect_error(getProcessScale(1), "model or a scenario")
  expect_error(getProcessScale(ps_topia(), template = "zz"), "unknown scale")
  expect_error(setProcessScale(ps_topia(), "a"), "NestedScale")
  expect_error(setProcessScale(ps_topia(), NULL,
                               map = data.frame(process = "ECOA")), "removes")
})

test_that("a finished scale is kept, and NULL returns to the automatic one", {
  own <- nestedscales::scale_from_leaftable(
    data.frame(grp = c("A", "B"), process = c("ECOA", "EGAS")),
    frames = "grp", leaf = "process", name = "mine",
    labels = data.frame(frame = "grp", member = "A", label = "First"))
  m <- setProcessScale(ps_topia(), own)
  s <- getProcessScale(m)
  expect_equal(nestedscales::scale_frames(s), "grp")
  expect_equal(ps_meta(s, "name"), "mine")
  expect_equal(nestedscales::scale_label(s, "A", "grp"), "First")
  expect_equal(ps_row(m, c("ECOA", "EGAS", "ENUC"))$grp, c("A", "B", NA))
  m <- setProcessScale(m, NULL)
  expect_null(m@config@misc$processScale)
  expect_equal(ps_row(m, "ECOA")$flow, "ElectricityPlants")
  expect_error(setProcessScale(ps_topia(), nestedscales::scale_example()),
               "no process of the model")
})

test_that("an object added later is assigned, and the hash does not move", {
  m <- setProcessScale(ps_topia(), map = data.frame(process = "EBIO", ets = "X"))
  expect_identical(energyRt:::model_hash(m), energyRt:::model_hash(ps_topia()))
  m <- add(m, newTechnology("ENEW", input = list(comm = "GAS"),
                            output = list(comm = "ELC")))
  r <- ps_row(m, c("EBIO", "ENEW"))
  expect_equal(r$ets, c("X", NA))
  expect_equal(r$type[2], "GasFired")
})

test_that("the interpolation stores both scales, variants under their base", {
  m <- setProcessScale(ps_model("psi"),
                       map = data.frame(process = "EWIN", ets = "RES"))
  sc <- vt_interp(m, "psi")
  s <- sc@misc$processScale
  expect_s3_class(s, "nestedscales::NestedScale")
  expect_s3_class(sc@misc$commodityScale, "nestedscales::NestedScale")
  d <- as.data.frame(s)
  expect_setequal(d$process, sc@modInp@sets$process)
  v <- d[d$base == "EWIN", ]
  expect_setequal(v$process, c("EWIN_CLhi", "EWIN_CLlo"))
  expect_equal(unique(v$type), "Wind")
  expect_equal(unique(v$ets), "RES")

  # the declared process stands for its variants, a variant's own row wins
  sc <- setProcessScale(sc, map = data.frame(
    process = c("EWIN", "EWIN_CLhi"), ets = c("A", "B")))
  expect_equal(ps_row(sc, c("EWIN_CLhi", "EWIN_CLlo"))$ets, c("B", "A"))

  # an older scenario has none
  sc@misc$processScale <- sc@misc$commodityScale <- NULL
  expect_equal(ps_row(sc, "EWIN_CLlo")$ets, "RES")
})

test_that("an object given to interpolate_model() is in the scale", {
  x <- newTechnology("EGAS2", input = list(comm = "COA"),
                     output = list(comm = "ELC"))
  sc <- suppressMessages(suppressWarnings(
    interpolate_model(ps_model("psx"), x, name = "psx")))
  expect_equal(ps_row(sc, "EGAS2")$type, "CoalFired")
})

test_that("a scenario on a base has the scales of its own processes", {
  base <- vt_interp(ps_model("psb"), "psb")
  base <- setProcessScale(base, map = data.frame(process = "ECOA", ets = "E"))
  run <- function(...) suppressMessages(suppressWarnings(
    interpolate_model(base, ..., name = "psb2")))
  tax <- run(newTax("CTAX", comm = "COA",
                    tax = data.frame(year = 2030, bal = 1)))
  expect_equal(ps_row(tax, "ECOA")$ets, "E")
  new <- run(newTechnology("EGAS2", input = list(comm = "COA"),
                           output = list(comm = "ELC")))
  d <- as.data.frame(new@misc$processScale)
  expect_setequal(d$process, new@modInp@sets$process)
  expect_equal(d$ets[match(c("ECOA", "EGAS2"), d$process)], c("E", NA))
  # interpolated again in full, with other settings
  full <- run(horizon = newHorizon(2020:2030, intervals = 5))
  expect_equal(ps_row(full, "ECOA")$ets, "E")
})

test_that("a scale that cannot be built does not stop the interpolation", {
  m <- ps_model("psf")
  m@config@misc$processScale <- "broken"
  expect_warning(
    sc <- suppressMessages(interpolate_model(m, name = "psf")),
    "process scale is not built")
  expect_true(sc@status$interpolated)
  expect_null(sc@misc$processScale)
})

test_that("a scenario saved and loaded keeps its scales", {
  sc <- vt_interp(ps_model("pss"), "pss")
  p <- withr::local_tempdir()
  suppressMessages(save_scenario(sc, path = file.path(p, "pss"),
                                 verbose = FALSE))
  back <- suppressMessages(load_scenario(file.path(p, "pss"), env = NULL,
                                         verbose = FALSE))
  expect_equal(as.data.frame(getProcessScale(back)),
               as.data.frame(getProcessScale(sc)))

  # a copy to share keeps them, without the paths of this machine
  r <- suppressMessages(strip_local_details(back, path = file.path(p, "share"),
                                            verbose = FALSE))
  expect_false(any(r$check$findings$severity == "red"))
  back <- suppressMessages(load_scenario(file.path(p, "share"), env = NULL,
                                         verbose = FALSE))
  expect_equal(as.data.frame(getProcessScale(back)),
               as.data.frame(getProcessScale(sc)))
  expect_output(print(getProcessScale(back)), "NestedScale")
})

test_that("a template can be edited and passed as a list or a file", {
  tpl <- yaml::read_yaml(system.file("scales", "energy_balance.yml",
                                     package = "energyRt"))
  tpl$process$class$demand <- "Buildings"
  s <- getProcessScale(ps_topia(), template = tpl)
  d <- as.data.frame(s)
  expect_equal(d$flow[d$process == "DEM_ELC"], "Buildings")
  f <- withr::local_tempfile(fileext = ".yml")
  yaml::write_yaml(tpl, f)
  m <- setProcessScale(ps_topia(), template = f)
  unlink(f)
  m <- setProcessScale(m, map = data.frame(process = "EBIO", ets = "X"))
  expect_equal(ps_row(m, "DEM_ELC")$flow, "Buildings")
})

test_that("the template names members of energypal", {
  skip_if_not_installed("energypal")
  tpl <- energyRt:::.scale_template()
  sec <- tpl$process$sector
  p <- energypal::energypal_table("processes", include_groups = TRUE)$name
  expect_setequal(setdiff(c(names(sec), unlist(lapply(sec, `[[`, "type"))), p),
                  character())
  k <- energyRt:::.scale_carriers(tpl)
  k <- k[k$kind == "Energy", ]
  a <- energypal::energypal_table("carriers", include_groups = TRUE)$name
  expect_setequal(setdiff(c(k$is, k$category), a), character())
  # what the rules point at exists
  flows <- energyRt:::.scale_flow_block(tpl)
  rules <- c(unlist(lapply(tpl$process$technology, `[[`, "flow")),
             unlist(lapply(tpl$process$word, `[[`, "flow")),
             unlist(tpl$process$class), unlist(tpl$process$kind),
             names(tpl$process$assign))
  expect_setequal(setdiff(rules, c(names(flows), "sector")), character())
})

# groups as sets of the solver's model ---------------------------------------

ps_interp <- function(m, name, ...) suppressMessages(suppressWarnings(
  interpolate_model(m, ..., name = name)))

ps_group <- function(sc, map = "mProGroup") {
  as.data.frame(energyRt:::get_data_slot(sc@modInp@parameters[[map]]))
}

ps_obj <- function(sc, solver = solver_options$glpk) {
  s <- suppressMessages(suppressWarnings(
    solve_scenario(sc, solver = solver, wait = TRUE)))
  getData(s, "vObjective", merge = TRUE)$value
}

test_that("groups are written as sets and maps on request only", {
  m <- ps_model("psg")
  no <- ps_interp(m, "psg")
  expect_equal(nrow(ps_group(no)), 0L)
  expect_length(no@modInp@sets$progroup, 0L)

  sc <- ps_interp(m, "psg", group_sets = c("type", "carrier"))
  d <- ps_group(sc)
  expect_setequal(d$process[d$progroup == "type_Wind"],
                  c("EWIN_CLhi", "EWIN_CLlo"))
  expect_setequal(sub("_.*", "", d$progroup), c("type", "carrier"))
  expect_setequal(sc@modInp@sets$progroup, d$progroup)
  k <- ps_group(sc, "mCommGroup")
  expect_equal(k$comm[k$commgroup == "carrier_Electricity"], "ELC")
  # the rest of the model is the same
  rest <- setdiff(names(no@modInp@parameters),
                  c("progroup", "commgroup", "mProGroup", "mCommGroup"))
  rows <- function(x) lapply(x@modInp@parameters[rest], function(p)
    as.data.frame(energyRt:::get_data_slot(p)))
  expect_equal(rows(sc), rows(no))
  inputs <- function(x) energyRt:::.inputs_parts(x)$rows
  expect_false(any(names(inputs(no)) %in% c("progroup", "mProGroup")))
  expect_true(all(c("progroup", "mProGroup") %in% names(inputs(sc))))

  disk <- ps_interp(m, "psgd", group_sets = c("type", "carrier"),
                    ondisk = TRUE, overwrite = TRUE)
  key <- function(x) sort(paste(x$progroup, x$process))
  expect_equal(key(ps_group(disk)), key(d))

  all <- ps_group(ps_interp(m, "psg", group_sets = TRUE))
  expect_setequal(sub("_.*", "", all$progroup),
                  c("block", "flow", "carrier", "sector", "type"))
  expect_error(ps_interp(m, "psg", group_sets = "fuel"), "unknown frame fuel")
  expect_error(ps_interp(m, "psg", group_sets = 1), "names of frames")
})

test_that("a level of your own is a frame, with names a solver reads", {
  m <- setProcessScale(ps_model("psh"), map = data.frame(
    process = "ECOA", ets = "Phase 4"))
  d <- ps_group(ps_interp(m, "psh", group_sets = "ets"))
  expect_equal(d$progroup, "ets_Phase_4")
  expect_equal(d$process, "ECOA")
  m <- setProcessScale(m, map = data.frame(
    process = c("ECOA", "EWIN"), ets = c("Phase 4", "Phase_4")))
  expect_error(ps_interp(m, "psh", group_sets = "ets"), "same name")
})

test_that("a scenario interpolated again or on a base keeps its groups", {
  sc <- ps_interp(ps_model("psk"), "psk", group_sets = "flow")
  expect_equal(ps_group(ps_interp(sc, "psk2")), ps_group(sc))
  expect_equal(nrow(ps_group(ps_interp(sc, "psk2", group_sets = FALSE))), 0L)
  x <- newTechnology("EGAS2", input = list(comm = "COA"),
                     output = list(comm = "ELC"))
  new <- ps_interp(sc@model, "psk3", x, base = sc)
  d <- ps_group(new)
  expect_true("EGAS2" %in% d$process[d$progroup == "flow_ElectricityPlants"])
  expect_setequal(unique(d$progroup), unique(ps_group(sc)$progroup))
})

test_that("an equation of the user's own reads a group in GLPK", {
  skip_if_no_solver()
  m <- ps_model("psl")
  cap <- newConstraint("WCAP", eq = "<=", rhs = 20,
                       for.each = list(year = c(2020, 2030)),
                       w = list(variable = "vTechCap",
                                proframe = list(type = "Wind")))
  ln <- energyRt:::.modelCode$GLPK
  i <- grep("^solve;", ln)[1]
  ln <- append(ln, after = i - 1L, paste0(
    "s.t. eqMyWind{y in mMidMilestone}: sum{(t, r, y) in mTechSpan: ",
    "('type_Wind', t) in mProGroup} vTechCap[t, r, y] <= 20;"))
  own <- ps_obj(ps_interp(m, "psl", group_sets = "type",
                          code = list(GLPK = ln)))
  free <- ps_obj(ps_interp(m, "psl"))
  expect_gt(own, free * (1 + 1e-6))
  expect_equal(own, ps_obj(ps_interp(m, "psl", cap)), tolerance = 1e-6)
})

# `inc3` is read after the model is built and before it is solved
ps_inc3 <- function(solver, lines) {
  solver$inc3 <- c(solver$inc3, lines)
  solver
}

test_that("an equation of the user's own reads a group in JuMP", {
  skip_if_no_solver()
  skip_if_no_julia_highs()
  sc <- ps_interp(ps_model("psj"), "psj", group_sets = "type")
  jl <- ps_inc3(solver_options$julia_highs, paste0(
    "@constraint(model, eqMyWind[y in mMidMilestone], sum(vTechCap[k] ",
    "for k in mTechSpan if k[3] == y && (\"type_Wind\", k[1]) in mProGroup) ",
    "<= 20);"))
  own <- ps_obj(sc, jl)
  expect_gt(own, ps_obj(sc) * (1 + 1e-6))
  cap <- newConstraint("WCAP", eq = "<=", rhs = 20,
                       for.each = list(year = c(2020, 2030)),
                       w = list(variable = "vTechCap",
                                proframe = list(type = "Wind")))
  expect_equal(own, ps_obj(ps_interp(ps_model("psj"), "psj", cap)),
               tolerance = 1e-5)
})

test_that("an equation of the user's own reads a group in Pyomo", {
  skip_if_no_solver()
  skip_if_no_pyomo()
  sc <- ps_interp(ps_model("psp"), "psp", group_sets = "type")
  py <- ps_inc3(solver_options$pyomo_cbc, c(
    "model.eqMyWind = Constraint(mMidMilestone, rule=lambda model, y: ",
    "    sum(model.vTechCap[k] for k in mTechSpan",
    "        if k[2] == y and ('type_Wind', k[0]) in mProGroup) <= 20)"))
  own <- ps_obj(sc, py)
  expect_gt(own, ps_obj(sc) * (1 + 1e-6))
  cap <- newConstraint("WCAP", eq = "<=", rhs = 20,
                       for.each = list(year = c(2020, 2030)),
                       w = list(variable = "vTechCap",
                                proframe = list(type = "Wind")))
  expect_equal(own, ps_obj(ps_interp(ps_model("psp"), "psp", cap)),
               tolerance = 1e-5)
})

test_that("an equation of the user's own reads a group in GAMS", {
  skip_if_no_solver()
  skip_if_no_gams()
  m <- ps_model("psq")
  sc <- ps_interp(m, "psq", group_sets = "type")
  # `inc2` is read with the equations, before the model is assembled
  for (k in c("gams_gdx_cplex", "gams_csv_cplex")) {
    gms <- solver_options[[k]]
    gms$inc2 <- c(gms$inc2, "equation eqMyWind(year);", paste0(
      "eqMyWind(year)$mMidMilestone(year).. sum((tech, region)$(",
      "mTechSpan(tech, region, year) and mProGroup('type_Wind', tech)), ",
      "vTechCap(tech, region, year)) =l= 20;"))
    own <- ps_obj(sc, gms)
    expect_gt(own, ps_obj(sc) * (1 + 1e-6))
    cap <- newConstraint("WCAP", eq = "<=", rhs = 20,
                         for.each = list(year = c(2020, 2030)),
                         w = list(variable = "vTechCap",
                                  proframe = list(type = "Wind")))
    expect_equal(own, ps_obj(ps_interp(m, "psq", cap)), tolerance = 1e-5)
    # the sets left empty
    no <- ps_interp(m, "psq0")
    expect_equal(ps_obj(no, solver_options[[k]]), ps_obj(no), tolerance = 1e-5)
  }
})
