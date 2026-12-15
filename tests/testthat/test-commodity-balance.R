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

test_that("a commodity with no flows gives a zero-row frame with the schema", {
  skip_if_no_fixtures()
  skip_if_no_solver()
  scen <- .cb_solved("tm_core")
  b <- commodity_balance(scen, "NOSUCHCOMMODITY")
  expect_equal(nrow(b), 0L)
  expect_identical(names(b),
                   c("scenario", "name", "comm", "region", "year",
                     "timeslice", "role", "value"))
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
