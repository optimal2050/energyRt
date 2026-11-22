# Content-addressed dataset store (R/dataset_store.R): tables as parquet,
# objects (Geoscale maps) as rds, functional datasets as recorded calls with
# a materialized snapshot. The fourth storage tier next to models/,
# repositories/, scenarios/.

ds_root <- function(...) {
  gsub("[\\/]+", "/", file.path(tempdir(), "dataset-store-suite", ...))
}

ds_local <- function(env = parent.frame()) {
  old_dp <- set_datasets_path(ds_root("datasets"))
  old_rf <- set_registry_file(ds_root("reg.csv"))
  expr <- bquote({
    set_datasets_path(.(old_dp))
    set_registry_file(.(old_rf))
  })
  do.call(on.exit, list(expr, add = TRUE), envir = env)
  invisible(NULL)
}

ds_table <- function(scale = 1) {
  data.frame(
    region = rep(c("R1", "R2"), each = 4L),
    year = rep(2025L, 8L),
    timeslice = rep(sprintf("t%02d", 1:4), 2L),
    wval = scale * c(0.1, 0.5, 0.8, 0.3, 0.2, 0.6, 0.7, 0.2),
    stringsAsFactors = FALSE)
}

test_that("dataset_hash is content-based and attribute-blind", {
  d1 <- ds_table()
  d2 <- data.table::as.data.table(ds_table())
  data.table::setindexv(d2, "region")   # session noise
  expect_false(identical(dataset_hash(d1), dataset_hash(ds_table(2))))
  # NOTE: data.frame vs data.table wrap differ by class attr — same wrapper
  # must be compared; the store records the wrapper in payload_class
  expect_identical(dataset_hash(data.table::as.data.table(ds_table())),
                   dataset_hash(d2))
})

test_that("a table round-trips through the store with column classes intact", {
  ds_local()
  info <- save_dataset(ds_table(), "wtest", verbose = FALSE)
  expect_identical(info$kind, "table")
  # the version lives under the name, by its hash
  expect_true(dir.exists(fp(info$path, info$hash)))

  # identical content again is a no-op
  expect_message(save_dataset(ds_table(), "wtest"), "already in the store")

  d <- load_dataset("wtest", verbose = FALSE)
  expect_identical(class(d$year), "integer")   # parquet round-trip pinned
  expect_identical(d[order(d$region, d$timeslice), ],
                   ds_table()[order(ds_table()$region,
                                    ds_table()$timeslice), ],
                   ignore_attr = TRUE)
  expect_identical(dataset_hash(d), info$hash)

  # name@hash8 and path= addressing
  d2 <- load_dataset(paste0("wtest@", substr(info$hash, 1, 8)),
                     verbose = FALSE)
  expect_identical(dataset_hash(d2), info$hash)
  d3 <- load_dataset(info$path, verbose = FALSE)
  expect_identical(dataset_hash(d3), info$hash)

  # changed content UPDATES IN PLACE: same folder, new manifest hash
  info2 <- save_dataset(ds_table(2), "wtest", verbose = FALSE)
  expect_identical(info2$path, info$path)
  expect_false(identical(info2$hash, info$hash))
  expect_length(list.dirs(ds_root("datasets"), recursive = FALSE), 1L)
  expect_identical(dataset_hash(load_dataset("wtest", verbose = FALSE)),
                   info2$hash)

  # ...and rehash = FALSE keeps the recorded hash for a change the user
  # declares insignificant (a version tag, not a content proof)
  info3 <- save_dataset(ds_table(3), "wtest", rehash = FALSE,
                        verbose = FALSE)
  expect_identical(info3$hash, info2$hash)          # hash kept
  mf3 <- yaml::read_yaml(fp(info3$path, "dataset.yml"))
  expect_true(isTRUE(mf3$hash_kept))
  expect_identical(load_dataset("wtest", verbose = FALSE)$wval[1],
                   ds_table(3)$wval[1])             # content updated
})

test_that("a non-tabular object (Geoscale map) stores as rds", {
  skip_if_not_installed("geoscales")
  ds_local()
  gs <- topia$geoscales$honeycomb
  info <- save_dataset(gs, "topia_map", verbose = FALSE)
  expect_identical(info$kind, "object")
  expect_true(file.exists(fp(info$path, info$hash, "payload.rds")))
  gs2 <- load_dataset("topia_map", verbose = FALSE)
  expect_identical(dataset_hash(gs2), info$hash)
})

test_that("missing datasets error loudly, naming the remedies", {
  ds_local()
  expect_error(load_dataset("nope", verbose = FALSE), "refresh_registry")
})

test_that("the registry indexes datasets and refresh_registry rescans them", {
  ds_local()
  unlink(ds_root(), recursive = TRUE)
  info <- save_dataset(ds_table(), "wreg", verbose = FALSE)
  reg <- load_registry()
  row <- find_in_registry(reg, type = "dataset", name = "wreg")
  expect_identical(nrow(row), 1L)
  expect_identical(row$hash, info$hash)

  # rebuild from disk alone
  unlink(ds_root("reg.csv"))
  reg2 <- refresh_registry(root = ds_root(), file = ds_root("reg.csv"),
                           write = FALSE)
  expect_identical(find_in_registry(reg2, type = "dataset")$name, "wreg")
})

test_that("functional dataset: snapshot identity, drift check, call-hash mode", {
  ds_local()
  args <- list(regions = c("R01", "R03"), calendar = "d365_h24_1dps")
  info <- save_dataset(name = "utp", fun = "energyRt::topia_profiles",
                       args = args, verbose = FALSE)
  expect_identical(info$kind, "function")
  mf <- yaml::read_yaml(fp(info$path, "dataset.yml"))
  expect_identical(mf$hash_of, "content")
  expect_true(isTRUE(mf$snapshot))
  expect_identical(mf$fun, "energyRt::topia_profiles")

  # snapshot equals a fresh evaluation, and identity is the RESULT hash
  snap <- load_dataset("utp", verbose = FALSE)
  fresh <- load_dataset("utp", evaluate = TRUE, verbose = FALSE)
  expect_identical(dataset_hash(snap), info$hash)
  expect_identical(dataset_hash(fresh), info$hash)

  # a tampered result_hash warns on evaluate, errors under strict
  mf$result_hash <- "deadbeef"
  yaml::write_yaml(mf, fp(info$path, "dataset.yml"))
  expect_warning(load_dataset("utp", evaluate = TRUE, verbose = FALSE),
                 "no longer reproduces")
  expect_error(load_dataset("utp", evaluate = TRUE, strict = TRUE,
                            verbose = FALSE),
               "no longer reproduces")

  # materialize = FALSE records the call only and hashes the call
  info2 <- save_dataset(name = "utp_call", fun = "energyRt::topia_profiles",
                        args = args, materialize = FALSE, verbose = FALSE)
  mf2 <- yaml::read_yaml(fp(info2$path, "dataset.yml"))
  expect_identical(mf2$hash_of, "call")
  expect_false(isTRUE(mf2$snapshot))
  expect_false(identical(info2$hash, info$hash))
  ev <- load_dataset("utp_call", verbose = FALSE)
  expect_identical(dataset_hash(ev), info$hash)   # evaluates to same content

  # a bad generator spec is rejected up front
  expect_error(save_dataset(name = "bad", fun = "no_namespace_fun"),
               "namespaced")
})

test_that("a referenced dataset version is not rewritten in place", {
  ds_local()
  old_sp <- set_scenarios_path(ds_root("scenarios"))
  on.exit(set_scenarios_path(old_sp), add = TRUE)
  info <- save_dataset(ds_table(1), "wref", verbose = FALSE)
  # a scenario manifest that references this version
  sdir <- fp(get_scenarios_path(), "S_REF")
  dir.create(sdir, recursive = TRUE)
  yaml::write_yaml(list(layout = 3L, class = "scenario", name = "S_REF",
                        datasets = list(list(object = "pWeather", slot = "data",
                                             via = "parameter", name = "wref",
                                             hash = info$hash, kind = "table",
                                             source = "ref"))),
                   fp(sdir, "scenario.yml"))
  expect_error(save_dataset(ds_table(2), "wref", rehash = FALSE, verbose = FALSE),
               "referenced by 1 entry: scenario 'S_REF'")
  expect_error(save_dataset(ds_table(1), "wref", overwrite = TRUE, verbose = FALSE),
               "S_REF")
  # a new version is always possible
  info2 <- save_dataset(ds_table(2), "wref", verbose = FALSE)
  expect_false(identical(info2$hash, info$hash))
  # with the dependent gone, the version can be rewritten
  unlink(sdir, recursive = TRUE)
  expect_silent(save_dataset(ds_table(3), "wref", rehash = FALSE, verbose = FALSE))
})
