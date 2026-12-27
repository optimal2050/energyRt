# =========================================================================== #
# Feature family: constraint-filters -- process targeting on a constraint
# summand, and index validation for every dimension.
#
# Fixture: 1 region, two 10-year periods, discount 0. TA is VINTAGED, so its
# realized names are TA_VIN2025 / TA_VIN2035; TB is plain. Demand 40 of ELC,
# COA supplied at cost 1, TA cheap (invcost 300) and TB dear (3000).
#
# What the filters mean (same resolver as the levy classes, R/levy.R):
#   process_  regex over process names, matched against the DECLARED (base)
#             name as well as the realized one
#   vintage / cluster (+ `_` regex forms)
#             joined from `modInp@sets$variant`, never parsed out of the
#             mangled variant name -- the separator is user-configurable
#   classes   restricts to a process class ("technology", "storage", ...)
# and in `for.sum`:
#   <dim>_    a regex over that dimension
#   a base name expands to its realized variants, the way a coarse region
#   expands to its children
#
# Every one of these is an ERROR when it resolves to nothing. Before this, only
# `region` and `timeslice` were checked, so `for.sum = list(tech = "ECOA")`
# against a vintaged ECOA_VIN2030 dropped the term and still solved.
# =========================================================================== #

cnf_build <- function(...) {
  objs <- list(
    newCommodity("COA", timeframe = "ANNUAL"),
    newCommodity("ELC", timeframe = "ANNUAL"),
    newSupply("SUP", commodity = "COA", supply = data.frame(cost = 1)),
    newTechnology("TA", input = list(comm = "COA"), output = list(comm = "ELC"),
                  invcost = list(invcost = 300), cap2act = 1,
                  vintage = data.frame(vintage = c("2025", "2035"),
                                       olife = 30L)),
    newTechnology("TB", input = list(comm = "COA"), output = list(comm = "ELC"),
                  invcost = list(invcost = 3000), cap2act = 1,
                  vintage = data.frame(olife = 30L)),
    newDemand("DEM", commodity = "ELC", demand = data.frame(demand = 40)), ...)
  newModel("cnf",
    repo = do.call(newRepository, c(list("cnf_repo"), objs)),
    calendar = newCalendar(
      timetable = make_timetable(struct = list(ANNUAL = "ANNUAL")),
      name = "cnf_cal"),
    region = "R1", horizon = newHorizon(2025:2044, intervals = c(10, 10)),
    discount = 0)
}

cnf_interp <- function(cns, tag) {
  suppressMessages(suppressWarnings(
    interpolate_model(cnf_build(cns), name = tag, overwrite = TRUE)))
}

# A capacity constraint with whatever targeting the case under test needs.
cnf_cns <- function(...) {
  newConstraint("CNF", eq = "<=", for.each = data.frame(year = 2025),
                cap = c(list(variable = "vTechCap"), list(...)),
                rhs = 1000, defVal = 0)
}

# Which techs the compiled constraint actually selected. An unrestricted term
# emits no per-tech map at all, which is how "all of them" looks.
cnf_techs <- function(scen) {
  out <- character()
  for (n in grep("Cns", names(scen@modInp@parameters), value = TRUE)) {
    d <- tryCatch(get_data_slot(scen@modInp@parameters[[n]]),
                  error = function(e) NULL)
    if (!is.null(d) && "tech" %in% names(d)) {
      out <- c(out, as.character(d$tech))
    }
  }
  sort(unique(out))
}

test_that("family constraint-filters: the fixture realizes the vintages", {
  scen <- cnf_interp(NULL, "cnf_base")
  # TA: the base that carries the variants' activity
  expect_setequal(scen@modInp@sets$tech, c("TA", "TA_VIN2025", "TA_VIN2035", "TB"))
  # the provenance table is what vintage/cluster filters join
  expect_true(!is.null(scen@modInp@sets$variant))
})

# @covers vTechCap depth=I backends=glpk
test_that("family constraint-filters: process_ regex selects every variant", {
  scen <- cnf_interp(cnf_cns(process_ = "^TA", mult = 1), "cnf_rx")
  expect_equal(cnf_techs(scen), c("TA_VIN2025", "TA_VIN2035"))
})

# @covers vTechCap depth=I backends=glpk
test_that("family constraint-filters: vintage selects one vintage", {
  scen <- cnf_interp(cnf_cns(vintage = "2025", mult = 1), "cnf_vin")
  expect_equal(cnf_techs(scen), "TA_VIN2025")
})

# @covers vTechCap depth=I backends=glpk
test_that("family constraint-filters: a for.sum base name expands to variants", {
  # the headline fix: "TA" is not an index of vTechCap at all, but it is the
  # declared name behind both variants
  scen <- cnf_interp(cnf_cns(for.sum = list(tech = "TA"), mult = 1), "cnf_base_nm")
  expect_equal(cnf_techs(scen), c("TA_VIN2025", "TA_VIN2035"))
})

# @covers vTechCap depth=I backends=glpk
test_that("family constraint-filters: a <dim>_ for.sum key is a regex", {
  scen <- cnf_interp(cnf_cns(for.sum = list(tech_ = "^TA"), mult = 1), "cnf_key")
  expect_equal(cnf_techs(scen), c("TA_VIN2025", "TA_VIN2035"))
  # and it composes with the slot form to the same selection
  scen2 <- cnf_interp(cnf_cns(for.sum = list(tech_ = "^TA"),
                              process_ = "^TA", mult = 1), "cnf_key2")
  expect_equal(cnf_techs(scen2), c("TA_VIN2025", "TA_VIN2035"))
})

# @covers vTechCap depth=I backends=glpk
test_that("family constraint-filters: classes restricts to a process class", {
  # every process here is a technology, so this selects all of them and emits
  # no restriction -- the point is that it resolves rather than erroring
  scen <- cnf_interp(cnf_cns(classes = "technology", mult = 1), "cnf_cls")
  expect_true(length(cnf_techs(scen)) %in% c(0L, 3L))
})

test_that("family constraint-filters: a filter resolving to nothing errors", {
  expect_error(cnf_interp(cnf_cns(process_ = "^ZZ", mult = 1), "cnf_e1"),
               "`process_`.*selects no process")
  expect_error(cnf_interp(cnf_cns(vintage = "2099", mult = 1), "cnf_e2"),
               "`vintage`.*selects no process")
  expect_error(cnf_interp(cnf_cns(cluster = "nope", mult = 1), "cnf_e3"),
               "`cluster`.*selects no process")
  expect_error(cnf_interp(cnf_cns(classes = "nope", mult = 1), "cnf_e4"),
               "unknown class")
})

test_that("family constraint-filters: an unmatched for.sum index errors", {
  # this is the silent zero this family exists to close
  expect_error(cnf_interp(cnf_cns(for.sum = list(tech = "NOPE"), mult = 1),
                          "cnf_e5"),
               "is not an index of variable")
  # a regex key over a dimension the variable does not have
  expect_error(cnf_interp(cnf_cns(for.sum = list(zzz_ = "^T"), mult = 1),
                          "cnf_e6"),
               "regular expression over")
  # a regex key that matches nothing
  expect_error(cnf_interp(cnf_cns(for.sum = list(tech_ = "^ZZ"), mult = 1),
                          "cnf_e7"),
               "selects no process")
})

test_that("family constraint-filters: targeting needs a process dimension", {
  # vBalance is (comm, region, year, timeslice) -- nothing to target
  cns <- newConstraint("CNB", eq = "<=", for.each = data.frame(year = 2025),
                       bal = list(variable = "vBalance", process_ = "^TA"),
                       rhs = 1000, defVal = 0)
  expect_error(cnf_interp(cns, "cnf_e8"), "no process dimension")
})

test_that("family constraint-filters: a summand saved without the slots still works", {
  # `.upgrade_summand()` must add the targeting slots, exactly as it already
  # does for timeframe/geoframe -- otherwise a model serialized before them
  # errors with "no slot of name ..." at compile time
  cns <- cnf_cns(for.sum = list(tech = "TA"), mult = 1)
  sm <- cns@lhs[[1]]
  for (sl in c("process_", "classes", "vintage", "vintage_",
               "cluster", "cluster_")) {
    attr(sm, sl) <- NULL
  }
  expect_false(methods::.hasSlot(sm, "process_"))
  up <- energyRt:::.upgrade_summand(sm)
  expect_true(methods::.hasSlot(up, "process_"))
  expect_length(energyRt:::.summand_slot(up, "process_"), 0L)
})

test_that("family constraint-filters: newConstraintS is retired", {
  expect_false(exists("newConstraintS", where = asNamespace("energyRt"),
                      inherits = FALSE))
})

test_that("family constraint-filters: a term that could only be zero errors", {
  # `COA` is a real commodity, so it passes set membership -- but no technology
  # here OUTPUTS it, so `vTechOut` has no COA rows and the term would be zero on
  # every row. A declared-but-absent member is tolerated among others (TOPIA's
  # RES_SHARE names EHYD, which has no resource in that layout); a term made of
  # nothing but absent members is not.
  cns <- newConstraint("CNZ", eq = "<=", for.each = data.frame(year = 2025),
                       out = list(variable = "vTechOut",
                                  for.sum = list(comm = "COA")),
                       rhs = 1000, defVal = 0)
  expect_error(cnf_interp(cns, "cnf_e9"),
               "names no member that variable")

  # the tolerated case: one absent member alongside a present one
  cns2 <- newConstraint("CNZ2", eq = "<=", for.each = data.frame(year = 2025),
                        out = list(variable = "vTechOut",
                                   for.sum = list(comm = c("ELC", "COA"))),
                        rhs = 1000, defVal = 0)
  expect_s4_class(cnf_interp(cns2, "cnf_ok9"), "scenario")
})

# Groups by frames of the process and commodity scales. Beside TA and TB (coal)
# a gas plant TG, a wind farm TW and a heat plant TH.
cng_objs <- function(...) {
  list(
    newCommodity("GAS", timeframe = "ANNUAL"),
    newCommodity("HEA", desc = "Heat", timeframe = "ANNUAL"),
    newSupply("SUP_GAS", commodity = "GAS", supply = data.frame(cost = 2)),
    newTechnology("TG", input = list(comm = "GAS"), output = list(comm = "ELC"),
                  invcost = list(invcost = 400), cap2act = 1,
                  vintage = data.frame(olife = 30L)),
    newTechnology("TW", desc = "Wind farm", output = list(comm = "ELC"),
                  invcost = list(invcost = 5000), cap2act = 1,
                  vintage = data.frame(olife = 30L)),
    newTechnology("TH", desc = "Heat plant", input = list(comm = "COA"),
                  output = list(comm = "HEA"),
                  invcost = list(invcost = 100), cap2act = 1,
                  vintage = data.frame(olife = 30L)),
    newDemand("DEM_HEA", commodity = "HEA", demand = data.frame(demand = 5)),
    ...)
}

cng_model <- function(...) do.call(cnf_build, cng_objs(...))

cng_interp <- function(m, tag, ...) {
  suppressMessages(suppressWarnings(
    interpolate_model(m, name = tag, overwrite = TRUE, ...)))
}

# members of one dimension in the maps of the constraint
cng_members <- function(scen, dim, name = "CNF") {
  out <- lapply(grep(paste0("^mCns", name, "_"), names(scen@modInp@parameters),
                     value = TRUE), function(n) {
    d <- as.data.frame(get_data_slot(scen@modInp@parameters[[n]]))
    as.character(d[[dim]])
  })
  sort(unique(unlist(out)))
}

test_that("family constraint-filters: a group of processes becomes names", {
  coal <- c("TA_VIN2025", "TA_VIN2035", "TB")
  at <- function(...) cng_members(
    cng_interp(cng_model(cnf_cns(mult = 1, ...)), "cng"), "tech")
  expect_equal(at(proframe = list(flow = "ElectricityPlants",
                                  carrier = "FossilCoal")), coal)
  # any member of a frame, all frames
  expect_equal(at(proframe = list(flow = "ElectricityPlants",
                                  carrier = c("FossilCoal", "FossilGas"))),
               c(coal, "TG"))
  expect_equal(at(proframe = list(carrier = "FossilCoal")), sort(c(coal, "TH")))
  # with the other filters
  expect_equal(at(proframe = list(carrier = "FossilCoal"), vintage = "2035"),
               "TA_VIN2035")
  expect_equal(at(proframe = list(carrier = "FossilCoal"),
                  for.sum = list(tech = c("TA", "TG"))),
               c("TA_VIN2025", "TA_VIN2035"))
  # a member of the template that this model lacks, beside one it has
  expect_equal(at(proframe = list(carrier = c("FossilOil", "FossilGas"))), "TG")
})

test_that("family constraint-filters: a group of commodities becomes names", {
  cns <- newConstraint("CNF", eq = "<=", for.each = data.frame(year = 2025),
                       s = list(variable = "vSupOut",
                                commframe = list(category = "FossilFuels",
                                                 carrier = "FossilGas")),
                       rhs = 1000, defVal = 0)
  expect_equal(cng_members(cng_interp(cng_model(cns), "cngc"), "comm"), "GAS")
  # both groups on a variable of both dimensions
  cns <- newConstraint("CNF", eq = "<=", for.each = data.frame(year = 2025),
                       o = list(variable = "vTechOut",
                                proframe = list(carrier = "FossilCoal"),
                                commframe = list(carrier = "Electricity")),
                       rhs = 1000, defVal = 0)
  s <- cng_interp(cng_model(cns), "cngb")
  expect_equal(cng_members(s, "comm"), "ELC")
  # the vintages share the activity of TA
  expect_equal(cng_members(s, "tech"), c("TA", "TB", "TH"))
})

test_that("family constraint-filters: a commodity and its aggregate", {
  fos <- newCommodity("FOS", desc = "Coal", timeframe = "ANNUAL",
                      agg = data.frame(comm = "COA", agg = 1))
  cns <- function(...) newConstraint(
    "CNF", eq = "<=", for.each = data.frame(year = 2025),
    o = list(variable = "vOutTot", commframe = list(carrier = "FossilCoal"),
             ...), rhs = 1000, defVal = 0)
  expect_error(cng_interp(cng_model(fos, cns()), "cnga"), "count it twice")
  s <- cng_interp(cng_model(fos, cns(for.sum = list(comm = "FOS"))), "cnga2")
  expect_equal(cng_members(s, "comm"), "FOS")
})

test_that("family constraint-filters: a wrong group is an error", {
  bad <- function(..., msg) expect_error(
    cng_interp(cng_model(cnf_cns(mult = 1, ...)), "cnge"), msg)
  bad(proframe = list(fuel = "FossilCoal"), msg = "unknown frame.*fuel")
  bad(proframe = list(carrier = c("FossilCoal", "Cole")),
      msg = "no carrier 'Cole'.*FossilCoal")
  bad(proframe = list(carrier = "FossilOil"), msg = "selects nothing")
  bad(proframe = list(block = "Supply"), msg = "does not have")
  bad(commframe = list(carrier = "FossilGas"), msg = "no commodity dimension")
  bad(proframe = list(carrier = "FossilGas"), for.sum = list(tech = "TA"),
      msg = "nothing in common")
  expect_error(cnf_cns(proframe = "ElectricityPlants"), "names members by frame")
  expect_error(cnf_cns(proframe = list(flow = character())), "no member for flow")
  cns <- newConstraint("CNB", eq = "<=", for.each = data.frame(year = 2025),
                       bal = list(variable = "vBalance",
                                  proframe = list(carrier = "FossilCoal")),
                       rhs = 1000, defVal = 0)
  expect_error(cng_interp(cng_model(cns), "cnge2"), "no process dimension")
})

test_that("family constraint-filters: groups in print and in old objects", {
  cns <- cnf_cns(proframe = c(flow = "ElectricityPlants", carrier = "FossilCoal",
                              carrier = "FossilGas"))
  expect_equal(cns@lhs[[1]]@proframe,
               list(flow = "ElectricityPlants",
                    carrier = c("FossilCoal", "FossilGas")))
  out <- paste(capture.output(print(cns)), collapse = " ")
  expect_match(out, "flow ElectricityPlants")
  expect_match(out, "carrier FossilCoal, +FossilGas")
  old <- cnf_cns(process_ = "^T")@lhs[[1]]
  h <- object_hash(old)
  attr(old, "proframe") <- attr(old, "commframe") <- NULL
  expect_equal(object_hash(old), h)
  expect_length(.summand_groups(old), 0)
  expect_equal(.upgrade_summand(old)@proframe, list())
})

test_that("family constraint-filters: a corrected scale moves the group", {
  coal <- cnf_cns(proframe = list(carrier = "FossilCoal"), mult = 1)
  m <- cng_model(coal)
  tb <- data.frame(process = "TB", carrier = "FossilGas")
  m2 <- setProcessScale(m, map = tb)
  s <- cng_interp(m, "cngs")
  s2 <- cng_interp(m2, "cngs")
  expect_true("TB" %in% cng_members(s, "tech"))
  expect_false("TB" %in% cng_members(s2, "tech"))
  # the model is another one, unless the group stays as it was
  expect_false(model_hash(m) == model_hash(m2))
  expect_false(.inputs_id(s) == .inputs_id(s2))
  expect_equal(model_hash(m), model_hash(setProcessScale(m, map = data.frame(
    process = "TG", carrier = "FossilOil"))))
  # without a group the scale is no content
  p <- cng_model()
  expect_equal(model_hash(p), model_hash(setProcessScale(p, map = tb)))

  # added on a base: the scale of the model given
  b <- cng_interp(p, "cngp")
  a <- cng_interp(p, "cngp1", base = b, coal)
  expect_equal(a@misc$base$name, "cngp")
  expect_equal(cng_members(a, "tech"), cng_members(s, "tech"))
  a <- cng_interp(setProcessScale(p, map = tb), "cngp2", base = b, coal)
  expect_equal(cng_members(a, "tech"), cng_members(s2, "tech"))
})

# @covers vTechCap depth=S backends=glpk
test_that("family constraint-filters: a cap on a group binds", {
  skip_if_no_solver()
  # 40 of electricity; at most 15 from coal, the rest from the dearer gas plant
  cns <- newConstraint("CNF", eq = "<=", for.each = data.frame(year = 2025),
                       cap = list(variable = "vTechCap",
                                  proframe = list(flow = "ElectricityPlants",
                                                  carrier = "FossilCoal")),
                       rhs = 15, defVal = Inf)
  s <- vt_solve(cng_interp(cng_model(cns), "cngv"))
  d <- as.data.frame(getData(s, "vTechCap", merge = TRUE, year = 2025,
                             proframe = c("flow", "carrier")))
  d <- d[d$flow == "ElectricityPlants", ]
  expect_equal(sum(d$value[d$carrier == "FossilCoal"]), 15)
  expect_equal(sum(d$value[d$carrier == "FossilGas"]), 25)
})
