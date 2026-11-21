# @covers en_characters_to_factors en_factors_to_characters data2disk obj2mem get_storage_dictionary depth=I

# Set columns are stored as dictionaries (factors), with the DECLARED SET as the
# levels so the codes mean the same thing in every table. The conversion lives
# at the file boundary only: data2disk() encodes, obj2mem() decodes, and no
# in-memory object ever holds a factor -- which is what keeps dataset_hash() /
# model_hash() intact, since .dataset_canonical() reads a column's class.

sd_tab <- function(n = 50L) {
  data.frame(
    region = rep(c("R1", "R2"), length.out = n),
    year = rep(c(2020L, 2030L), length.out = n),
    timeslice = rep(c("WIN", "SUM"), length.out = n),
    note = rep("free text", n),
    value = seq_len(n) + 0.5,
    stringsAsFactors = FALSE)
}
sd_sets <- list(region = c("R1", "R2", "R3"), year = c(2020L, 2030L),
                timeslice = c("WIN", "SPR", "SUM", "AUT"))

test_that("only declared set columns are encoded, with the set as levels", {
  f <- en_characters_to_factors(sd_tab(), sd_sets)
  expect_true(is.factor(f$region))
  expect_true(is.factor(f$timeslice))
  # the levels are the SET, not the two values the table happens to carry
  expect_identical(levels(f$region), c("R1", "R2", "R3"))
  expect_identical(levels(f$timeslice), c("WIN", "SPR", "SUM", "AUT"))
  # a column no set names, and a numeric set, are left alone
  expect_true(is.character(f$note))
  expect_true(is.integer(f$year))
  expect_true(is.numeric(f$value))
  # and the values survive the round trip
  expect_identical(en_factors_to_characters(f)$region, sd_tab()$region)
})

test_that("two tables of one problem share an encoding, so a join is on codes", {
  a <- en_characters_to_factors(sd_tab(10), sd_sets)
  b <- en_characters_to_factors(sd_tab(10)[, c("region", "timeslice")], sd_sets)
  expect_identical(levels(a$region), levels(b$region))
  expect_identical(levels(a$timeslice), levels(b$timeslice))
  j <- suppressMessages(dplyr::inner_join(a, b, by = c("region", "timeslice")))
  expect_true(nrow(j) > 0)
  expect_true(is.factor(j$region))
})

test_that("a value the set does not declare is kept, not turned into NA", {
  d <- sd_tab(4)
  d$region[1] <- "RX"
  f <- en_characters_to_factors(d, sd_sets, verbose = FALSE)
  expect_false(anyNA(f$region))
  expect_true("RX" %in% levels(f$region))
})

test_that("en_factors_to_characters() can be narrowed to a problem's sets", {
  d <- sd_tab(4)
  d$note <- factor(d$note)
  f <- en_characters_to_factors(d, sd_sets)
  # with sets given, only their columns are converted back
  out <- en_factors_to_characters(f, sd_sets)
  expect_true(is.character(out$region))
  expect_true(is.factor(out$note))
  # without, every factor is
  expect_true(is.character(en_factors_to_characters(f)$note))
})

test_that("the option round-trips a store and leaves memory as characters", {
  skip_if_not_installed("arrow")
  d <- file.path(tempdir(), "sdict", "tab")
  unlink(dirname(d), recursive = TRUE)
  on.exit(unlink(dirname(d), recursive = TRUE), add = TRUE)

  old <- get_storage_dictionary()
  on.exit(set_storage_dictionary(old), add = TRUE)

  set_storage_dictionary(TRUE)
  expect_true(data2disk(sd_tab(2000), path = d, sets = sd_sets))
  back <- en_open_dataset(d) |> dplyr::collect()
  expect_true(is.factor(back$region))          # a dictionary on disk
  expect_true(is.character(back$note))
  expect_true(is.integer(back$year))
  expect_identical(sort(as.character(unique(back$region))), c("R1", "R2"))

  # and smaller than the same table written without the encoding
  d2 <- file.path(dirname(d), "plain")
  set_storage_dictionary(FALSE)
  expect_true(data2disk(sd_tab(2000), path = d2, sets = sd_sets))
  plain <- en_open_dataset(d2) |> dplyr::collect()
  expect_true(is.character(plain$region))
  sz <- function(p) sum(file.info(list.files(p, recursive = TRUE,
                                             full.names = TRUE))$size)
  expect_lt(sz(d), sz(d2))
})

test_that("csv is never dictionary-encoded", {
  d <- file.path(tempdir(), "sdictcsv", "tab")
  unlink(dirname(d), recursive = TRUE)
  on.exit(unlink(dirname(d), recursive = TRUE), add = TRUE)
  old <- get_storage_dictionary()
  on.exit(set_storage_dictionary(old), add = TRUE)
  set_storage_dictionary(TRUE)
  expect_true(data2disk(sd_tab(10), path = d, format = "csv", sets = sd_sets))
  expect_true(is.character(
    (en_open_dataset(d) |> dplyr::collect())$region))
})

test_that("a saved scenario reloads as characters and keeps its hash", {
  skip_if_not_installed("arrow")
  root <- file.path(tempdir(), "sdict-scen")
  unlink(root, recursive = TRUE)
  on.exit(unlink(root, recursive = TRUE), add = TRUE)
  old <- get_storage_dictionary()
  on.exit(set_storage_dictionary(old), add = TRUE)

  mod <- sp_tech(c(100, 100, 100), optret = FALSE, name = "SDICT")
  h0 <- model_hash(mod)

  set_storage_dictionary(TRUE)
  sc <- suppressMessages(interpolate_model(mod, name = "SDICT",
                                           path = file.path(root, "SDICT")))
  sc <- suppressMessages(save_scenario(sc, verbose = FALSE))

  # the in-memory contract: every set column comes back as character
  ld <- suppressMessages(load_scenario(file.path(root, "SDICT"), env = NULL,
                                       verbose = FALSE))
  mi <- suppressMessages(obj2mem(ld@modInp, verbose = FALSE))
  chk <- 0L
  for (nm in names(mi@parameters)) {
    d <- get_data_slot(mi@parameters[[nm]])
    if (is.null(d) || !nrow(d)) next
    expect_false(any(vapply(d, is.factor, logical(1))), info = nm)
    chk <- chk + 1L
  }
  expect_gt(chk, 0L)

  # the model's content hash is reached through .dataset_canonical(), which
  # reads a column's class -- so a factor leaking into memory would move it
  expect_identical(model_hash(ld@model), h0)

  # getData() still answers in characters
  gd <- getData(ld, "pTechCap2act", merge = TRUE)
  if (!is.null(gd) && nrow(gd) && "region" %in% names(gd)) {
    expect_true(is.character(gd$region))
  }
})
