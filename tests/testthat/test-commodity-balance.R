# =========================================================================== #
# commodity_balance(): the supply and use of one commodity, signed by the
# variable's declared role, so a cell's rows sum to that cell's vBalance.
#
# The identity is the whole contract. getMix() looks similar and does NOT
# close -- its series list is a deliberate chart subset -- so these tests
# check the sum against the solver's own vBalance rather than against a
# hand-written expectation. See R/balance.R.
# =========================================================================== #

# solved_tier() (helper-mapping.R) caches one GLPK solve per tier
.cb_solved <- function(tier) solved_tier(tier)

# The model's own commodity set, NOT the vBalance rows: a solver exports
# non-zeros only, so an exactly balanced model exports NO vBalance at all and
# keying the tests on it would skip the identity precisely when it holds.
.cb_comms <- function(scen) {
  cm <- tryCatch(as.character(scen@modInp@sets$comm), error = function(e) NULL)
  if (length(cm)) return(cm)
  d <- tryCatch(getData(scen, "vBalance", merge = TRUE), error = function(e) NULL)
  if (is.null(d) || !NROW(d)) character(0) else unique(as.character(d$comm))
}

.cb_key <- c("comm", "region", "year", "timeslice")

.cb_cellsum <- function(b) {
  stats::aggregate(list(sum = b$value),
                   by = as.list(b[, .cb_key, drop = FALSE]), FUN = sum)
}

# vBalance at each cell of `got`, absent meaning zero
.cb_expected <- function(scen, cm, got, timeframe = "highest") {
  vb <- tryCatch(getData(scen, "vBalance", comm = cm, merge = TRUE,
                         timeframe = timeframe), error = function(e) NULL)
  if (is.null(vb) || !NROW(vb) || !all(.cb_key %in% names(vb))) {
    return(rep(0, nrow(got)))
  }
  m <- merge(got, vb[, c(.cb_key, "value")], by = .cb_key, all.x = TRUE,
             sort = FALSE)
  m <- m[match(do.call(paste, got[, .cb_key, drop = FALSE]),
               do.call(paste, m[, .cb_key, drop = FALSE])), , drop = FALSE]
  v <- m$value
  v[is.na(v)] <- 0
  v
}

# @covers vBalance vOutTot vInpTot vTechOutTot vTechInpTot depth=S backends=glpk
# @covers eqBal eqOutTot eqInpTot depth=S backends=glpk
test_that("a cell's rows sum to that cell's vBalance", {
  skip_if_no_fixtures()
  skip_if_no_solver()
  checked <- 0L
  for (tier in c("tm_core", "tm_weather")) {
    scen <- .cb_solved(tier)
    for (cm in .cb_comms(scen)) {
      b <- commodity_balance(scen, cm)
      if (!NROW(b)) next
      got <- .cb_cellsum(b)
      expect_lt(max(abs(got$sum - .cb_expected(scen, cm, got))), 1e-6,
                label = paste0(tier, "/", cm, " balance identity"))
      checked <- checked + nrow(got)
    }
  }
  # the identity must actually have been exercised, not skipped into silence
  expect_gt(checked, 0L)
})

test_that("the totals view sums to the same balance as the components", {
  skip_if_no_fixtures()
  skip_if_no_solver()
  scen <- .cb_solved("tm_core")
  cm <- .cb_comms(scen)[1]
  comp <- .cb_cellsum(commodity_balance(scen, cm, detail = "components"))
  tot <- .cb_cellsum(commodity_balance(scen, cm, detail = "totals"))
  cmp <- merge(comp, tot, by = .cb_key, suffixes = c("_comp", "_tot"))
  expect_gt(nrow(cmp), 0)
  expect_lt(max(abs(cmp$sum_comp - cmp$sum_tot)), 1e-6)
  # and the totals view really is the two-variable one
  expect_setequal(unique(commodity_balance(scen, cm, detail = "totals")$name),
                  c("vOutTot", "vInpTot"))
})

test_that("the identity survives a roll-up to a coarser timeframe", {
  skip_if_no_fixtures()
  skip_if_no_solver()
  scen <- .cb_solved("tm_core")
  cm <- .cb_comms(scen)[1]
  b <- commodity_balance(scen, cm, timeframe = "lowest")
  expect_gt(nrow(b), 0)
  got <- .cb_cellsum(b)
  expect_lt(max(abs(got$sum - .cb_expected(scen, cm, got, "lowest"))), 1e-6)
})

test_that("sinks are negative and sources positive, per the catalogue", {
  skip_if_no_fixtures()
  skip_if_no_solver()
  scen <- .cb_solved("tm_core")
  b <- commodity_balance(scen, .cb_comms(scen))
  expect_gt(nrow(b), 0)
  expect_true(all(b$role %in% c("source", "sink")))
  # the role in the table is the role in the catalogue, not a local label
  for (nm in unique(b$name)) {
    expect_identical(unique(b$role[b$name == nm]),
                     energyRt:::.variables[[nm]]$role, info = nm)
  }
  expect_true(all(b$value[b$role == "sink"] <= 0))
  expect_true(all(b$value[b$role == "source"] >= 0))
})

test_that("rows come back one cell at a time, sources first", {
  skip_if_no_fixtures()
  skip_if_no_solver()
  scen <- .cb_solved("tm_core")
  b <- commodity_balance(scen, .cb_comms(scen))
  cell <- do.call(paste, b[, .cb_key, drop = FALSE])
  expect_identical(cell, cell[order(match(cell, unique(cell)))])
  for (k in unique(cell)) {
    r <- b$role[cell == k]
    expect_false(any(r == "source" & c(FALSE, utils::head(r, -1) == "sink")), info = k)
  }
})

test_that("a name the scenario does not hold is an error", {
  skip_if_no_fixtures()
  skip_if_no_solver()
  scen <- .cb_solved("tm_core")
  cm <- .cb_comms(scen)[1]
  expect_error(commodity_balance(scen, "NOSUCHCOMMODITY"), "`commodity`")
  expect_error(commodity_balance(scen, cm, region = "NOSUCHREGION"), "`region`")
  expect_error(commodity_balance(scen, cm, year = 1900), "`year`")
  expect_error(commodity_balance(scen, cm, timeslice = "NOSLICE"), "`timeslice`")
  expect_error(commodity_balance(scen, cm, wyear = 1900), "`wyear`")
})

test_that("a balance with no flows is a zero-row frame with the schema", {
  b <- energyRt:::.balance_schema()
  expect_equal(nrow(b), 0L)
  expect_identical(names(b),
                   c("scenario", "name", "group", "process", "partner", "comm",
                     "region", "year", "timeslice", "role", "in_balance",
                     "value"))
  # the columns follow the arguments, on an empty result too
  z <- energyRt:::.balance_schema(by = "year", group = TRUE)
  expect_equal(nrow(energyRt:::.balance_wide(b, c("region", "year",
                                                  "timeslice"))), 0L)
  expect_identical(names(z), c("scenario", "group", "comm", "year", "role",
                               "in_balance", "value"))
})

test_that("the component set is the balance equation's, by role", {
  cp <- energyRt:::.balance_components()
  expect_length(cp$out, 8L)
  expect_length(cp$inp, 6L)
  # every component is a known variable, and its declared role decides which
  # side it is on -- this is what keeps the reporter and verify_solution()'s
  # flow-total check from drifting apart, since both read this one list
  for (v in unname(cp$out)) {
    expect_identical(energyRt:::.variables[[v]]$role, "source", info = v)
  }
  for (v in unname(cp$inp)) {
    expect_identical(energyRt:::.variables[[v]]$role, "sink", info = v)
  }
  expect_identical(energyRt:::.variables$vOutTot$role, "source")
  expect_identical(energyRt:::.variables$vInpTot$role, "sink")
  expect_identical(energyRt:::.variables$vBalance$role, "balance")
})

test_that("the arguments are checked", {
  skip_if_no_fixtures()
  skip_if_no_solver()
  scen <- .cb_solved("tm_core")
  expect_error(commodity_balance(scen), "names the commodity")
  expect_error(commodity_balance(scen, NA_character_), "names the commodity")
  expect_error(commodity_balance(scen, ""), "names the commodity")
  expect_error(commodity_balance(42, "ELC"), "needs a solved")
  expect_error(commodity_balance(scen, "ELC", detail = "nope"))
})

# @covers vTechOut vTechInp vStorageOut vStorageInp vSupOut depth=S backends=glpk
test_that("the process rows sum to the same cells as the components", {
  skip_if_no_fixtures()
  skip_if_no_solver()
  checked <- 0L
  for (tier in c("tm_core", "tm_weather")) {
    scen <- .cb_solved(tier)
    for (cm in .cb_comms(scen)) {
      comp <- commodity_balance(scen, cm)
      if (!NROW(comp)) next
      expect_no_warning(prc <- commodity_balance(scen, cm, detail = "process"))
      expect_null(attr(prc, "residual"))
      cmp <- merge(.cb_cellsum(comp), .cb_cellsum(prc), by = .cb_key,
                   all = TRUE, suffixes = c("_comp", "_proc"))
      cmp[is.na(cmp)] <- 0
      expect_lt(max(abs(cmp$sum_comp - cmp$sum_proc)), 1e-6,
                label = paste0(tier, "/", cm, " process identity"))
      # a member carries the name of its process, a term without members none
      expect_true(all(!is.na(prc$process[prc$name %in% c("vTechOut", "vTechInp")])))
      expect_true(all(is.na(prc$process[prc$name == "vDemInp"])))
      checked <- checked + nrow(cmp)
    }
  }
  expect_gt(checked, 0L)
})

test_that("`by` drops dimensions and every level sums to the finer one", {
  skip_if_no_fixtures()
  skip_if_no_solver()
  scen <- .cb_solved("tm_core")
  cm <- .cb_comms(scen)[1]
  ann <- commodity_balance(scen, cm, timeframe = "lowest")
  ry <- commodity_balance(scen, cm, by = c("region", "year"))
  expect_false("timeslice" %in% names(ry))
  expect_equal(sum(ry$value), sum(ann$value), tolerance = 1e-9)
  y <- commodity_balance(scen, cm, by = "year")
  expect_false(any(c("region", "timeslice") %in% names(y)))
  expect_equal(tapply(y$value, y$year, sum), tapply(ry$value, ry$year, sum),
               tolerance = 1e-9)
  tot <- commodity_balance(scen, cm, by = character(0))
  expect_false(any(c("region", "year", "timeslice") %in% names(tot)))
  expect_equal(sum(tot$value), sum(ry$value), tolerance = 1e-9)
  expect_identical(names(commodity_balance(scen, cm, by = NULL)), names(tot))
  expect_error(commodity_balance(scen, cm, by = "tech"), "`by` keeps")
})

test_that("`group` collapses the variables to their type", {
  skip_if_no_fixtures()
  skip_if_no_solver()
  scen <- .cb_solved("tm_core")
  cm <- .cb_comms(scen)[1]
  b <- commodity_balance(scen, cm, detail = "process")
  g <- commodity_balance(scen, cm, detail = "process", group = TRUE)
  expect_false(any(c("name", "process", "partner") %in% names(g)))
  expect_false(anyNA(g$group))
  expect_lt(nrow(g), nrow(b) + 1L)
  expect_equal(sum(g$value), sum(b$value), tolerance = 1e-9)
  a <- .cb_cellsum(b); h <- .cb_cellsum(g)
  cmp <- merge(a, h, by = .cb_key, suffixes = c("_var", "_grp"))
  expect_equal(nrow(cmp), nrow(a))
  expect_lt(max(abs(cmp$sum_var - cmp$sum_grp)), 1e-9)
  expect_error(commodity_balance(scen, cm, group = "yes"), "TRUE or FALSE")
})

test_that("the wide view carries the balance of each cell", {
  skip_if_no_fixtures()
  skip_if_no_solver()
  scen <- .cb_solved("tm_core")
  cm <- .cb_comms(scen)[1]
  b <- commodity_balance(scen, cm, by = c("region", "year"))
  w <- commodity_balance(scen, cm, by = c("region", "year"), view = "wide")
  expect_true(all(c("region", "year", "balance") %in% names(w)))
  expect_false(anyDuplicated(w[, c("comm", "region", "year")]) > 0)
  expect_true(all(unique(b$name) %in% names(w)))
  expect_equal(sum(w$balance), sum(b$value), tolerance = 1e-9)
  for (nm in unique(b$name)) {
    expect_equal(sum(w[[nm]]), sum(b$value[b$name == nm]), tolerance = 1e-9,
                 info = nm)
  }
})

test_that("the variables level is the process level summed over processes", {
  skip_if_no_fixtures()
  skip_if_no_solver()
  scen <- .cb_solved("tm_core")
  for (cm in .cb_comms(scen)) {
    prc <- commodity_balance(scen, cm, detail = "process")
    if (!NROW(prc)) next
    v <- commodity_balance(scen, cm, detail = "variables")
    expect_true(all(is.na(v$process)) && all(is.na(v$partner)), info = cm)
    expect_false(anyDuplicated(v[, c(.cb_key, "name", "role")]) > 0, info = cm)
    expect_equal(tapply(v$value, v$name, sum), tapply(prc$value, prc$name, sum),
                 tolerance = 1e-9, info = cm)
    # member variables, not the totals they add up to
    expect_false(any(c("vTechOutTot", "vTechInpTot") %in% v$name), info = cm)
  }
})

test_that("the result carries the solver's vBalance and the residual", {
  skip_if_no_fixtures()
  skip_if_no_solver()
  scen <- .cb_solved("tm_core")
  cm <- .cb_comms(scen)[1]
  for (dt in c("totals", "components", "variables", "process")) {
    b <- commodity_balance(scen, cm, detail = dt)
    ch <- attr(b, "check")
    expect_true(all(c(.cb_key, "balance", "vBalance", "residual") %in% names(ch)),
                info = dt)
    got <- .cb_cellsum(b)
    expect_equal(nrow(ch), nrow(got), info = dt)
    m <- merge(ch, got, by = .cb_key)
    expect_lt(max(abs(m$balance - m$sum)), 1e-9, label = paste(dt, "row sum"))
    expect_lt(max(abs(ch$vBalance - .cb_expected(scen, cm, ch))), 1e-12,
              label = paste(dt, "vBalance"))
    expect_lt(max(abs(ch$residual)), 1e-6, label = paste(dt, "residual"))
  }
  w <- commodity_balance(scen, cm, by = "year", view = "wide")
  expect_true(all(c("balance", "vBalance", "residual") %in% names(w)))
  expect_equal(w$residual, w$balance - w$vBalance)
  expect_lt(max(abs(w$residual)), 1e-6)
})

# ---- losses ---------------------------------------------------------------

test_that("losses leave the balance of every cell where it was", {
  skip_if_no_fixtures()
  skip_if_no_solver()
  checked <- 0L
  for (tier in c("tm_core", "tm_flows")) {
    scen <- .cb_solved(tier)
    for (cm in .cb_comms(scen)) {
      for (dt in c("components", "variables", "process")) {
        b0 <- commodity_balance(scen, cm, detail = dt)
        if (!NROW(b0)) next
        b <- commodity_balance(scen, cm, detail = dt, losses = TRUE)
        ch <- attr(b, "check")
        expect_lt(max(abs(ch$residual)), 1e-6,
                  label = paste(tier, cm, dt, "residual with losses"))
        # rows outside the balance are losses, and a loss is never a gain
        expect_true(all(b$role[!b$in_balance] == "loss"))
        expect_true(all(b$value[b$role == "loss"] <= 1e-12))
        checked <- checked + nrow(ch)
      }
    }
  }
  expect_gt(checked, 0L)
  expect_error(commodity_balance(.cb_solved("tm_core"), "ELC", losses = NA),
               "TRUE or FALSE")
})

# @covers vTradeIr pTradeIrEff eqImportTot depth=S backends=glpk
test_that("an import is shown whole, with what the line keeps beside it", {
  skip_if_no_solver()
  # R2's 10 come over a line that keeps a tenth: R1 sends 10 / 0.9
  scen <- tr_solve(tr_model(TR_ONE_WAY,
                            trade = data.frame(src = "R1", dst = "R2",
                                               teff = 0.9)))
  net <- commodity_balance(scen, "ELC", detail = "process")
  b <- commodity_balance(scen, "ELC", detail = "process", losses = TRUE)
  imp <- b[b$name == "vTradeIr" & b$role == "source", ]
  exp <- b[b$name == "vTradeIr" & b$role == "sink", ]
  los <- b[b$name == "vTradeIr" & b$role == "loss", ]
  expect_equal(imp$value, 10 / 0.9, tolerance = 1e-6)
  expect_equal(exp$value, -10 / 0.9, tolerance = 1e-6)
  expect_equal(los$value, -(10 / 0.9 - 10), tolerance = 1e-6)
  expect_identical(c(imp$region, imp$partner, imp$process), c("R2", "R1", "TRD"))
  expect_identical(c(exp$region, exp$partner), c("R1", "R2"))
  expect_identical(c(los$region, los$in_balance), c("R2", "TRUE"))
  # without losses the import is what arrives
  expect_equal(net$value[net$name == "vTradeIr" & net$role == "source"], 10,
               tolerance = 1e-6)
  expect_lt(max(abs(attr(b, "check")$residual)), 1e-6)
  # the components view moves the same amount out of vImportTot
  cp <- commodity_balance(scen, "ELC", losses = TRUE)
  expect_equal(cp$value[cp$name == "vImportTot" & cp$role == "source"],
               10 / 0.9, tolerance = 1e-6)
  expect_equal(cp$value[cp$name == "vImportTot" & cp$role == "loss"],
               los$value, tolerance = 1e-9)
  expect_lt(max(abs(attr(cp, "check")$residual)), 1e-6)
  # with the regions summed, a corridor is its loss and nothing else
  for (ls in c(FALSE, TRUE)) for (dt in c("process", "variables")) {
    tot <- commodity_balance(scen, "ELC", detail = dt, by = "year",
                             losses = ls)
    tr <- tot[tot$name == "vTradeIr", ]
    expect_identical(tr$role, "loss")
    expect_equal(tr$value, los$value, tolerance = 1e-9)
    expect_lt(max(abs(attr(tot, "check")$residual)), 1e-6)
  }
  # with the regions kept, the variables level names no partner
  vr <- commodity_balance(scen, "ELC", detail = "variables")
  expect_true(all(is.na(vr$partner)))
  expect_setequal(vr$role[vr$name == "vTradeIr"], c("source", "sink"))
})

.cb_store <- function(seff) {
  sl <- paste0("s", 1:4)
  mod <- newModel("cb_se",
    repo = newRepository("cb_se_repo",
      newCommodity("ELC", timeframe = "SL"),
      newSupply("SUP", commodity = "ELC",
                supply = data.frame(timeslice = sl, cost = 1,
                                    ava.up = c(1000, 0, 0, 0))),
      newStorage("STG", commodity = "ELC", olife = data.frame(olife = 30),
                 invcost = data.frame(stg.invcost = 0), seff = seff),
      newDemand("DEM", commodity = "ELC",
                demand = data.frame(timeslice = "s3", demand = 10))),
    calendar = newCalendar(
      timetable = make_timetable(struct = list(ANNUAL = "ANNUAL", SL = sl)),
      name = "cb_se_cal"),
    region = "R1", horizon = newHorizon(2025), discount = 0)
  suppressMessages(suppressWarnings(
    solve_model(mod, name = "cb_se", solver = solver_options$glpk,
                tmp.del = TRUE, wait = TRUE)))
}

# @covers pStorageInpEff pStorageOutEff pStorageStgEff eqStorageLevel depth=S backends=glpk
test_that("a store's losses add up to what it took less what it gave back", {
  skip_if_no_solver()
  scen <- .cb_store(data.frame(inp.eff = 0.8, out.eff = 0.5, stg.eff = 0.5))
  b <- commodity_balance(scen, "ELC", detail = "process", losses = TRUE)
  memo <- b[!b$in_balance, ]
  expect_setequal(memo$name, c("vStorageInp", "vStorageOut", "vStorageLevel"))
  expect_true(all(memo$process == "STG"))
  flow <- b[b$group == "storage" & b$in_balance, ]
  expect_equal(sum(memo$value), sum(flow$value), tolerance = 1e-6)
  # charged 35.36 at 0.8, two steps of 0.5^0.25, returned 10 at 0.5
  expect_equal(-sum(memo$value[memo$name == "vStorageInp"]), 35.355339 * 0.2,
               tolerance = 1e-5)
  expect_equal(-sum(memo$value[memo$name == "vStorageOut"]), 10,
               tolerance = 1e-6)
  expect_equal(-sum(memo$value[memo$name == "vStorageLevel"]),
               35.355339 * 0.8 - 20, tolerance = 1e-5)
  # the balance itself is untouched by the memo rows
  expect_lt(max(abs(attr(b, "check")$residual)), 1e-6)
  # the annual figure is the same loss, and the wide view sets it aside
  w <- commodity_balance(scen, "ELC", by = "year", losses = TRUE, view = "wide")
  after <- names(w)[seq_along(names(w)) > match("residual", names(w))]
  expect_setequal(after, c("vStorageInp.loss", "vStorageOut.loss",
                           "vStorageLevel.loss"))
  expect_equal(sum(w[, after]), sum(memo$value), tolerance = 1e-6)
})

# ---- weather years and the written matrix ---------------------------------

test_that("weather years are read as the mean year or as one, never summed", {
  skip_if_no_fixtures()
  skip_if_no_solver()
  scen <- .cb_solved("tm_core")
  cm <- .cb_comms(scen)[1]
  expect_error(commodity_balance(scen, cm, wyear = NULL), "one weather year")
  expect_error(commodity_balance(scen, cm, wyear = c(2019, 2020)),
               "one weather year")
  # one weather year in the run: the mean year is that year
  wy <- unique(as.character(getData(scen, "vOutTot", merge = TRUE)$wyear))
  skip_if(length(wy) != 1L, "the tier holds several weather years")
  expect_equal(commodity_balance(scen, cm, wyear = wy)$value,
               commodity_balance(scen, cm)$value)
})

test_that("the matrix view reads the balance rows as they were written", {
  skip_if_no_solver()
  skip_if_not_installed("arrow")
  scen <- tr_solve(tr_model(TR_ONE_WAY,
                            trade = data.frame(src = "R1", dst = "R2",
                                               teff = 0.9)))
  yr <- as.character(getData(scen, "vTradeIr", merge = TRUE, process = FALSE)$year[1])
  d <- withr::local_tempdir()
  # R2's balance with the demand moved to the right-hand side, the >= 0 of
  # eqBalLo written as a bound on vBalance, and one row substituted away
  writeLines(c("NAME        model", "ROWS", " N  Obj", " E  r0",
               "COLUMNS", "    c0  r0  1", "    c1  r0  -0.9  Obj  1",
               "RHS", "    RHS  r0  -10", "BOUNDS", " FR BND  c0", "ENDATA"),
             file.path(d, "model.mps"))
  utils::write.csv(data.frame(code = 1:6,
                              label = c("ELC", "R1", "R2", yr, "ANNUAL", "TRD")),
                   file.path(d, "model_codes.csv"), row.names = FALSE)
  utils::write.csv(data.frame(
    symbol = rep(c("vBalance", "vTradeIr"), c(4, 6)), position = c(1:4, 1:6),
    dim = c("comm", "region", "year", "timeslice",
            "trade", "comm", "src", "dst", "year", "timeslice")),
    file.path(d, "model_dim_names.csv"), row.names = FALSE)
  arrow::write_parquet(data.frame(
    i = 1:3, symbol = c("eqBal", "eqBalLo", "eqOutTot"), i1 = 1L, i2 = 3L,
    i3 = 4L, i4 = 5L, sense = c("==", ">=", "=="), rhs = 0,
    ired = c(1L, NA, NA), bcol = c(NA, 1L, NA), bcoef = c(NA, 1, NA)),
    file.path(d, "model_row_index.parquet"))
  arrow::write_parquet(data.frame(
    j = 1:2, symbol = c("vBalance", "vTradeIr"), i1 = c(1L, 6L),
    i2 = c(3L, 1L), i3 = c(4L, 2L), i4 = c(5L, 3L), i5 = c(NA, 4L),
    i6 = c(NA, 5L), jred = 1:2),
    file.path(d, "model_col_index.parquet"))
  local_mocked_bindings(.matrix_check_dir = function(scen, run = NULL) d,
                        .package = "energyRt")
  m <- commodity_balance(scen, "ELC", view = "matrix", run = "any")
  expect_identical(names(m), c("equation", "comm", "region", "year",
                               "timeslice", "sense", "rhs", "written",
                               "variable", "index", "coef", "level",
                               "activity"))
  row <- m[m$equation == "eqBal", ]
  expect_setequal(row$variable, c("vBalance", "vTradeIr"))
  expect_equal(unique(row$rhs), -10)
  tr <- row[row$variable == "vTradeIr", ]
  expect_equal(c(tr$coef, tr$level), c(-0.9, 10 / 0.9), tolerance = 1e-6)
  expect_match(tr$index, "trade=TRD, comm=ELC, src=R1, dst=R2")
  # the objective entry of the column is not an entry of the row
  expect_equal(nrow(row), 2L)
  expect_identical(m$written[m$equation == "eqBalLo"], "bound")
  expect_identical(m$variable[m$equation == "eqBalLo"], "vBalance")
  expect_identical(m$written[m$equation == "eqOutTot"], "substituted")
  expect_true(is.na(m$variable[m$equation == "eqOutTot"]))
  ch <- attr(m, "check")
  expect_equal(ch$residual[ch$equation == "eqBal"], 0, tolerance = 1e-6)
  # the filters reach the rows
  expect_equal(nrow(commodity_balance(scen, "ELC", region = "R1",
                                      view = "matrix", run = "any")), 0L)
  expect_error(commodity_balance(scen, "GAS", view = "matrix", run = "any"),
               "`commodity`")
  expect_warning(commodity_balance(scen, "ELC", view = "matrix", run = "any",
                                   by = "year"), "does not use `by`")
})

test_that("the matrix view says what it needs", {
  skip_if_no_fixtures()
  skip_if_no_solver()
  expect_error(commodity_balance(.cb_solved("tm_core"), "ELC", view = "matrix"),
               "commodity_balance\\(view = \"matrix\"\\)")
})

test_that("the matrix view reads a solved run's own matrix", {
  skip_if_no_solver()
  skip_if_no_multimod()
  skip_if_not_installed("arrow")
  old <- suppressMessages(open_project(withr::local_tempdir(), verbose = FALSE))
  withr::defer({
    set_registry_file(old$registry_file)
    set_scenarios_path(old$scenarios_path)
    set_models_path(old$models_path)
    set_repositories_path(old$repositories_path)
    set_datasets_path(old$datasets_path)
    set_reports_path(old$reports_path)
    set_levcost_cache_path(old$levcost_cache_path)
  })
  mod <- tr_model(TR_ONE_WAY, trade = data.frame(src = "R1", dst = "R2",
                                                 teff = 0.9), name = "cbm")
  sc <- suppressMessages(interpolate_model(mod, name = "cbm1", verbose = FALSE))
  utils::capture.output(
    sc <- suppressMessages(solve_scenario(sc, solver = solver_options$mm_highs)))
  # the solve keeps the matrix compressed
  run <- .run_dirs(sc)$dir[1]
  expect_true(file.exists(file.path(run, "model.mps.gz")))
  expect_false(file.exists(file.path(run, "model.mps")))
  m <- commodity_balance(sc, "ELC", view = "matrix")
  # a column with a weather year and one without both carry their level
  expect_equal(unique(m$level[m$variable == "vTradeIr"]), 10 / 0.9,
               tolerance = 1e-6)
  expect_true(any(m$level[m$variable != "vTradeIr"] > 0))
  ch <- attr(m, "check")
  expect_equal(ch$residual[ch$equation == "eqBal"], c(0, 0), tolerance = 1e-6)
  wy <- unique(m$wyear)
  expect_equal(commodity_balance(sc, "ELC", view = "matrix", wyear = wy)$level,
               m$level)
  expect_no_error(check_matrix(sc, verbose = FALSE))
})
