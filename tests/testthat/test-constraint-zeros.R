# @covers newConstraint .getSetEquation round_scenario .round_one .tiny_value_tol validate_scenario_parameters audit_coefficients depth=I

# A zero right-hand side must reach the solver as 0.
#
# `newConstraint(replace_zerros = 1e-20)` substituted a tiny value for every
# zero in `rhs` and for a zero `defVal`. Measured 2026-11-24, that did two
# things:
#
#   * it worked, but not by the route its name suggests. `.interp_numpar()`
#     opens with `if (approxim$fullsets && mtp@defVal != 0 && is.finite(...))
#     all.val <- TRUE` -- a NON-ZERO finite default disables the row drop
#     entirely, and `pCnsRhs*` takes the constraint's `defVal` as its own. The
#     substitution flipped that switch.
#   * and it cost more than the zeros: the constraint's `defVal` IS the written
#     parameter's default, so `param pCnsRhsX default 1e-20` made every row of
#     that constraint read 1e-20 rather than 0 -- not only the declared zeros.
#
# The drop was never the bug the name implies: without the substitution a zero
# row is dropped and the GMPL `default 0` supplies it, so the constraint row
# exists and reads `>= 0`. What genuinely broke was an ALL-default rhs table --
# every row dropped, `.interp_numpar()` returns NULL, and the `ncol(yy)` test
# stopped with "argument is of length zero". The constraint's parameters now
# interpolate with `all.val = TRUE`, keeping every row explicit.

cz_mod <- function() .mapping_fixture_env()$tm_core()

cz_years <- function(mod) sort(unique(as.integer(mod@config@horizon@intervals$mid)))

cz_cns <- function(mod, vals, name = "ZC", eq = ">=", defVal = 0, ...) {
  newConstraint(name = name, eq = eq,
                for.each = data.frame(year = cz_years(mod)),
                term1 = list(variable = "vTechNewCap"),
                rhs = data.frame(year = cz_years(mod), rhs = vals),
                defVal = defVal, ...)
}

cz_interp <- function(mod, cns, name) {
  suppressWarnings(suppressMessages(
    interpolate_model(add(mod, cns), name = name, ondisk = FALSE,
                      verbose = FALSE)))
}

cz_tab <- function(scen, pn) as.data.frame(get_data_slot(scen@modInp@parameters[[pn]]))

test_that("a zero rhs is kept as 0, not substituted", {
  skip_if_no_fixtures()
  cns <- cz_cns(cz_mod(), c(0, 5))
  expect_equal(cns@defVal, 0)
  expect_equal(cns@rhs$rhs, c(0, 5))
})

test_that("every rhs row survives interpolation, including an all-zero table", {
  skip_if_no_fixtures()
  mod <- cz_mod()
  yrs <- cz_years(mod)

  mix <- cz_interp(mod, cz_cns(mod, c(0, 5), "MIX"), "czmix")
  d <- cz_tab(mix, "pCnsRhsMIX")
  expect_setequal(d$year, yrs)
  expect_equal(d$value[order(d$year)], c(0, 5))
  expect_equal(mix@modInp@parameters[["pCnsRhsMIX"]]@defVal, 0)

  # the check that must FAIL before the fix: every row equals the default, so
  # `.interp_numpar()` returned NULL and `ncol(NULL)` stopped the build
  allz <- cz_interp(mod, cz_cns(mod, c(0, 0), "ALLZERO"), "czall")
  d0 <- cz_tab(allz, "pCnsRhsALLZERO")
  expect_setequal(d0$year, yrs)
  expect_true(all(d0$value == 0))
})

test_that("nothing writes 1e-20, and the zero row is explicit", {
  skip_if_no_fixtures()
  skip_if_no_solver()
  mod <- cz_mod()
  s <- cz_interp(mod, cz_cns(mod, c(0, 5), "WZ"), "czwz")
  path <- file.path(tempdir(), "cz-write")
  unlink(path, recursive = TRUE)
  s <- suppressWarnings(suppressMessages(
    write_model(s, solver.dir = path, solver = solver_options$glpk,
                verbose = FALSE)))
  dat <- readLines(file.path(path, "energyRt.dat"), warn = FALSE)
  expect_false(any(grepl("1e-20", dat, fixed = TRUE)))
  i <- grep("param pCnsRhsWZ", dat)
  expect_length(i, 1L)
  blk <- dat[i:(i + 3)]
  expect_match(blk[1], "default 0")
  expect_true(any(grepl("2020", blk, fixed = TRUE)))
})

test_that("an NA in a written value is refused, and Inf still drops out", {
  skip_if_no_fixtures()
  skip_if_no_solver()
  mod <- cz_mod()
  s <- cz_interp(mod, cz_cns(mod, c(0, 5), "NAZ"), "cznaz")
  path <- file.path(tempdir(), "cz-na")

  # The index side of a written row came from `filter(d, fl)` and the value
  # side from `d[["value"]][fl]`, which disagree about NA: filter() drops the
  # row, `[fl]` keeps an NA element. The value vector was longer, paste()
  # recycled the index, and every pair after the first NA named the wrong
  # tuple -- measured on a 3-row pTimesliceShare: `[WIN] NA` plus a second
  # `[ANNUAL]` carrying WIN's value. GMPL has no NA, so it is refused.
  sna <- s
  d <- as.data.frame(get_data_slot(sna@modInp@parameters[["pTimesliceShare"]]))
  skip_if(nrow(d) < 2 || !"value" %in% names(d), "fixture has no share table")
  d$value[1] <- NA_real_
  sna@modInp@parameters[["pTimesliceShare"]]@data <- data.table::as.data.table(d)
  unlink(path, recursive = TRUE)
  expect_error(
    suppressWarnings(suppressMessages(
      write_model(sna, solver.dir = path, solver = solver_options$glpk,
                  verbose = FALSE))),
    "NA value")

  # `Inf` is the other half of the same filter and must keep its meaning: "no
  # bound" is omitted so GMPL's own `default` supplies it.
  unlink(path, recursive = TRUE)
  s2 <- suppressWarnings(suppressMessages(
    write_model(s, solver.dir = path, solver = solver_options$glpk,
                verbose = FALSE)))
  dat <- readLines(file.path(path, "energyRt.dat"), warn = FALSE)
  expect_false(any(grepl("\bNA\b", dat)))
  expect_true(any(grepl("^param ", dat)))
})

test_that("write_model(round = ) cleans the values the writers read", {
  skip_if_no_fixtures()
  skip_if_no_solver()
  mod <- cz_mod()
  s <- cz_interp(mod, cz_cns(mod, c(0, 5), "RZ"), "czrz")

  # plant a value too small to be meant, as the retired placeholder did
  d <- as.data.frame(get_data_slot(s@modInp@parameters[["pCnsRhsRZ"]]))
  d$value[d$value == 0] <- 1e-20
  s@modInp@parameters[["pCnsRhsRZ"]]@data <- data.table::as.data.table(d)

  # declared arguments, not `...`: `round` and `round_tol` are formals of
  # write_model() and solve_scenario(), so they are documented and reach
  # round_scenario() through `.executeScenario()`.
  expect_true(all(c("round", "round_tol") %in% names(formals(write_model))))
  expect_true(all(c("round", "round_tol") %in% names(formals(solve_scenario))))

  wr <- function(tag, ...) {
    path <- file.path(tempdir(), paste0("cz-round-", tag))
    unlink(path, recursive = TRUE)
    suppressWarnings(suppressMessages(
      write_model(s, solver.dir = path, solver = solver_options$glpk,
                  verbose = FALSE, ...)))
    readLines(file.path(path, "energyRt.dat"), warn = FALSE)
  }
  expect_true(any(grepl("1e-20", wr("off"), fixed = TRUE)))
  expect_false(any(grepl("1e-20", wr("on", round = TRUE), fixed = TRUE)))
  # the scenario handed in is not mutated: rounding runs on the copy the
  # writers read
  expect_true(any(as.data.frame(
    get_data_slot(s@modInp@parameters[["pCnsRhsRZ"]]))$value == 1e-20))
})

test_that("`replace_zerros` still substitutes, warns once, and only on `rhs`", {
  skip_if_no_fixtures()
  .en_deprecate_reset()
  mod <- cz_mod()
  expect_warning(
    cns <- cz_cns(mod, c(0, 5), "OLD", replace_zerros = 1e-20),
    "no longer needed")
  expect_equal(cns@defVal, 1e-20)
  expect_equal(cns@rhs$rhs, c(1e-20, 5))
  # the warning is once per session
  expect_warning(cz_cns(mod, c(0, 5), "OLD2", replace_zerros = 1e-20), NA)

  # `rhs[rhs == 0] <- x` assigned over the WHOLE table, so a zero in any other
  # column was replaced too -- the fold's `0` year wildcard among them
  .en_deprecate_reset()
  cns2 <- suppressWarnings(newConstraint(
    name = "Y0", eq = ">=", for.each = data.frame(year = c(0L, 2030L)),
    term1 = list(variable = "vTechNewCap"),
    rhs = data.frame(year = c(0L, 2030L), rhs = c(0, 5)), defVal = 0,
    replace_zerros = 1e-20))
  expect_identical(cns2@rhs$year, c(0L, 2030L))
  expect_equal(cns2@rhs$rhs, c(1e-20, 5))
})

# -----------------------------------------------------------------------------
# The guard and the cleanup
# -----------------------------------------------------------------------------

test_that("a tiny value is reported by the parameter validator", {
  skip_if_no_fixtures()
  .en_deprecate_reset()
  mod <- cz_mod()
  s <- cz_interp(mod, suppressWarnings(
    cz_cns(mod, c(0, 5), "TINY", replace_zerros = 1e-20)), "cztiny")
  iss <- validate_scenario_parameters(s, action = "silent")
  ti <- iss[iss$check == "tiny_value", , drop = FALSE]
  expect_equal(nrow(ti), 1L)
  expect_equal(ti$parameter[1], "pCnsRhsTINY")
  expect_match(ti$detail[1], "below 1e-12")
  # advisory, not structural: a small coefficient can be meant
  expect_false(any(ti$severity == "structural"))

  # ... and a legitimately small value is not flagged
  s2 <- cz_interp(mod, cz_cns(mod, c(1e-9, 5), "SMALL"), "czsmall")
  iss2 <- validate_scenario_parameters(s2, action = "silent")
  expect_equal(sum(iss2$check == "tiny_value"), 0L)
})

test_that("round() strips what the validator reports, and records it", {
  skip_if_no_fixtures()
  .en_deprecate_reset()
  mod <- cz_mod()
  s <- cz_interp(mod, suppressWarnings(
    cz_cns(mod, c(0, 5), "RND", replace_zerros = 1e-20)), "czrnd")

  r <- suppressMessages(round_scenario(s, verbose = FALSE))
  d <- cz_tab(r, "pCnsRhsRND")
  # the same rows, with the value replaced: `.dat2par()` APPENDS, which
  # doubled every row and produced duplicate keys
  expect_equal(nrow(d), 2L)
  expect_equal(d$value[order(d$year)], c(0, 5))
  expect_equal(r@misc$rounded$zeroed, 1L)
  expect_equal(r@misc$rounded$parameters, "pCnsRhsRND")
  expect_equal(sum(validate_scenario_parameters(r, action = "silent")$check ==
                     "tiny_value"), 0L)

  # idempotent: a second pass finds nothing
  r2 <- suppressMessages(round_scenario(r, verbose = FALSE))
  expect_equal(cz_tab(r2, "pCnsRhsRND")$value, d$value)
})

test_that("round(digits =) rounds, and the bare method strips only", {
  skip_if_no_fixtures()
  mod <- cz_mod()
  s <- cz_interp(mod, cz_cns(mod, c(1 / 3, 5), "DIG"), "czdig")
  expect_true(any(abs(cz_tab(s, "pCnsRhsDIG")$value - 1 / 3) < 1e-12))

  r <- suppressMessages(round_scenario(s, digits = 3, verbose = FALSE))
  expect_true(any(cz_tab(r, "pCnsRhsDIG")$value == 0.333))

  # `round(scen)` must NOT take base's `digits = 0` default and flatten every
  # coefficient to an integer
  r0 <- suppressMessages(round(s))
  expect_true(any(abs(cz_tab(r0, "pCnsRhsDIG")$value - 1 / 3) < 1e-12))
})

test_that("the audit reads the right-hand side it used to skip", {
  skip_if_no_fixtures()
  skip_if_no_solver()
  .en_deprecate_reset()
  mod <- cz_mod()
  s <- cz_interp(mod, suppressWarnings(
    cz_cns(mod, c(0, 5), "AUD", replace_zerros = 1e-20)), "czaud")
  au <- suppressWarnings(suppressMessages(audit_coefficients(s)))
  expect_false(is.null(au$rhs))
  expect_gt(au$rhs$n, 0L)
  expect_equal(au$rhs$n_tiny, 1L)
  expect_match(au$rhs$tiny_rows, "eqCnsAUD")
  expect_gte(au$summary$n_tiny, 1L)
  expect_equal(au$summary$tiny_threshold, 1e-12)
})

# -----------------------------------------------------------------------------
# The scalar shape: no `rhs` table, so no parameter either
# -----------------------------------------------------------------------------
# A constraint given only a `defVal` compiles that value into the equation as a
# LITERAL (`... =g= 1e-20;`) and creates no `pCnsRhs*` parameter at all. It is
# the commonest shape and the one the shipped TOPIA `GREEN_H2` lever uses, so a
# scan of the parameters alone was blind to exactly the case this addresses.

test_that("a tiny literal is found and stripped in a constraint equation", {
  skip_if_no_fixtures()
  .en_deprecate_reset()
  mod <- cz_mod()
  cns <- suppressWarnings(newConstraint(
    name = "LIT", eq = ">=", for.each = data.frame(year = cz_years(mod)),
    term1 = list(variable = "vTechNewCap"), defVal = 1e-20))
  s <- cz_interp(mod, cns, "czlit")

  # no parameter: the value is in the equation text
  expect_false("pCnsRhsLIT" %in% names(s@modInp@parameters))
  expect_match(s@modInp@user_constraints[["LIT"]]$equation, "1e-20")

  iss <- validate_scenario_parameters(s, action = "silent")
  ti <- iss[iss$check == "tiny_value", , drop = FALSE]
  expect_equal(nrow(ti), 1L)
  expect_equal(ti$parameter[1], "LIT")
  expect_match(ti$detail[1], "literal")

  r <- suppressMessages(round_scenario(s, verbose = FALSE))
  expect_false(grepl("1e-20", r@modInp@user_constraints[["LIT"]]$equation))
  expect_match(r@modInp@user_constraints[["LIT"]]$equation, "=g= 0;")
  expect_equal(r@misc$rounded$literals, 1L)
  expect_equal(r@misc$rounded$constraints, "LIT")
})

test_that("the literal scanner leaves real numbers alone", {
  g <- function(x) .strip_tiny_literals(x, 1e-12)
  expect_equal(g("sum(x) =g= 1e-20;")$text, "sum(x) =g= 0;")
  # above the tolerance, so meant
  expect_equal(g("x =g= 0.25 * y + 1e-9;")$n, 0L)
  # inside an identifier, so not a number at all
  expect_equal(g("pTech1e-20x =g= 5;")$n, 0L)
  # an index and an ordinary coefficient
  expect_equal(g("v[2020] =l= 100;")$n, 0L)
  # several in one equation
  expect_equal(g("a =e= 1e-20 + 2e-18 * b - 3;")$text, "a =e= 0 + 0 * b - 3;")
})

test_that("the shipped TOPIA levers are what the guard was written for", {
  skip_if_not(exists("topia"), "the topia dataset is not attached")
  el <- topia$modules$electricity
  # GREEN_H2 was built before the default changed, so it still carries the
  # substituted value -- the guard reports it and round() clears it without
  # rebuilding the dataset.
  expect_true(is(el$GREEN_H2, "constraint"))
  expect_equal(nrow(el$GREEN_H2@rhs), 0L)    # the scalar shape
  # CO2_CAP and EARLY_RET are `<=` with an Inf default: never substituted
  expect_true(is.infinite(el$CO2_CAP@defVal))
  expect_true(is.infinite(el$EARLY_RET@defVal))
})
