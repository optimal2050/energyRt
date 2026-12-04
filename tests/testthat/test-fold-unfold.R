# `unfold_parameter` must reverse a fold for FULL-SET-fallback parameters --
# settings / weather params folded over the COMPLETE region/timeslice/year set, with
# no per-entity membership (`pDiscountFactor`, `pDiscount`, `pTimesliceWeight`,
# `pWeather`, ...). Two bugs lived here, both surfaced by the GAMS write path
# (which unfolds + densifies a sparse/folded scenario):
#   (1) a full-set membership carries only the `dim` column, so the join on
#       shared keys expanded nothing and the wildcard stayed -- densify then
#       mis-filled the default (e.g. pDiscountFactor 0.78 -> 1.0). Fixed by
#       cross-joining the wild rows with every member.
#   (2) expanding a YEAR wildcard clashed `character` (the coerced wildcard
#       column) with `integer` (the membership year) in bind_rows. Fixed by
#       coercing the membership dim column to character.
# This guards the fold -> unfold -> densify round-trip the GAMS writer relies on.

.fu_find <- function(rel) {
  cands <- c(testthat::test_path("fixtures", basename(rel)),
             rel, file.path("..", "..", rel))
  for (cand in cands) if (file.exists(cand)) return(cand)
  NULL
}

test_that("fold -> unfold + densify recovers the dense build for full-set params", {
  tm <- .fu_find("data-raw/testing-models.R")
  skip_if(is.null(tm), "data-raw/testing-models.R not available")
  source(tm, local = TRUE)
  mod <- tm_weather()   # multi-year + repeated weather -> pWeather folds year

  dn <- suppressWarnings(suppressMessages(
    interpolate_model(mod, name = "fu_dn", ondisk = FALSE, sparse = FALSE, fold = FALSE)))
  fo <- suppressWarnings(suppressMessages(
    interpolate_model(mod, name = "fu_fo", ondisk = FALSE, sparse = TRUE,
               fold = c("region", "timeslice", "year"))))

  expect_false(is_sparse(dn))
  expect_false(is_folded(dn))
  expect_true(is_sparse(fo))
  expect_true(is_folded(fo))
  expect_true(is_folded(fo, dims = c("region", "year")))
  expect_false(is_folded(fo, dims = c("region", "comm")))
  expect_false(is_folded(newScenario("fu_new")))

  # The GAMS-write transform: unfold value params, densify defaults, trim.
  tr <- unfold_parameters(fo, dims = energyRt:::.foldable_dims,
                                   types = c("numpar", "bounds"))
  tr <- expand_default_values(tr)
  tr <- trim_parameters(tr)

  sorted <- function(s, p) {
    d <- as.data.frame(get_data_slot(s@modInp@parameters[[p]]))
    if (is.null(d) || nrow(d) == 0) return(NULL)
    d <- d[do.call(order, lapply(d, as.character)), , drop = FALSE]
    rownames(d) <- NULL
    d
  }
  for (p in c("pDiscountFactor", "pWacc", "pSdr", "pTimesliceWeight", "pWeather")) {
    expect_true(isTRUE(all.equal(sorted(dn, p), sorted(tr, p),
                                 check.attributes = FALSE)),
                info = paste("full-set param round-trip:", p))
  }

  # No wildcard NA survives in a value parameter, and `year` stays integer
  # (the unfold's transient character coercion must be re-normalised).
  pw <- as.data.frame(get_data_slot(tr@modInp@parameters$pWeather))
  expect_false(anyNA(pw$year))
  expect_false(anyNA(pw$region))
  expect_true(is.integer(pw$year))
})

test_that("a technology outside its lifespan in every year leaves no wildcard rows", {
  skip_if_not_installed("geoscales")
  mod <- build_topia(regions = "Z4", calendar = "d365_h24_1dps", as = "model",
                     quiet = TRUE)
  expect_no_warning(
    scen <- interpolate_model(mod, name = "UNF_BY", horizon_segment = "base_year",
                              ondisk = FALSE, verbose = FALSE)
  )
  for (pn in c("pTechGinp2use", "pTechCinp2ginp")) {
    d <- as.data.frame(get_data_slot(scen@modInp@parameters[[pn]]))
    expect_false(anyNA(d$region), info = pn)
    expect_false(anyNA(d$timeslice), info = pn)
  }
})
