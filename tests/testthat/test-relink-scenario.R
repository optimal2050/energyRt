# Model references of saved scenarios: opening a scenario with a chosen model
# (load_scenario(model = )), rewriting the saved reference (relink_scenario())
# and the report of references across the store (check_scenario_models()).
#
# What would break silently without these:
#   * a relink that updates the manifest but not the scenario file (or the
#     other way round) leaves a scenario that reports one model and loads
#     another;
#   * a relink that leaves the scenario among the old model's dependents keeps
#     that model undeletable for nothing;
#   * a dry run or a report that writes anything.
#
# Covers the R API load_scenario(model = ), relink_scenario() and
# check_scenario_models(). Deliberately NOT an `@covers` tag -- see the note in
# test-report-clear.R. Fixtures from helper-stock-path.R; no solver: the
# reference is recorded on save, so an interpolated scenario is enough.

rl_local <- function(env = parent.frame()) {
  root <- gsub("[\\/]+", "/", tempfile("relink-suite-"))
  dir.create(root, recursive = TRUE, showWarnings = FALSE)
  old <- suppressMessages(open_project(root, verbose = FALSE))
  expr <- bquote({
    old <- .(old)
    set_registry_file(old$registry_file)
    set_scenarios_path(old$scenarios_path)
    set_models_path(old$models_path)
    set_repositories_path(old$repositories_path)
    set_datasets_path(old$datasets_path)
    set_reports_path(old$reports_path)
    set_levcost_cache_path(old$levcost_cache_path)
    unlink(.(root), recursive = TRUE)
  })
  do.call(on.exit, list(expr, add = TRUE), envir = env)
  root
}

# one technology, one region; `tech` renames the technology and `fixom` turns
# a parameter value, so two models can differ in names or in values only
rl_mod <- function(name, tech = "TECH", fixom = 1) {
  m <- sp_tech(c(100, 100, 100), optret = FALSE, name = name)
  m@data[[1]]@data[["TECH"]]@fixom$fixom[1] <- fixom
  if (!identical(tech, "TECH")) {
    m@data[[1]]@data[["TECH"]]@name <- tech
    names(m@data[[1]]@data)[names(m@data[[1]]@data) == "TECH"] <- tech
  }
  m
}

rl_store <- function(mod) {
  suppressMessages(save_model(mod, verbose = FALSE))
  suppressMessages(seal_model(mod@name))
  yaml::read_yaml(fp(get_models_path(), mod@name, "model.yml"))$hash
}

rl_scen <- function(mod, name, ...) {
  sc <- suppressWarnings(suppressMessages(
    interpolate_model(mod, name = name, path = fp(get_scenarios_path(), name),
                      verbose = FALSE)))
  suppressMessages(save_scenario(sc, verbose = FALSE, ...))
}

rl_load <- function(x, ...) load_scenario(x, env = NULL, verbose = FALSE, ...)

rl_manifest <- function(scen) yaml::read_yaml(fp(scen@path, "scenario.yml"))

rl_stub_ref <- function(scen) {
  .scen_file_read(.scen_file_find(scen@path))@model@misc$model_ref
}

# content hash of every file under a folder, keyed by relative path
rl_files <- function(root) {
  ff <- list.files(root, recursive = TRUE, all.files = TRUE, full.names = TRUE)
  h <- unname(tools::md5sum(ff))
  names(h) <- substring(ff, nchar(root) + 2L)
  h[order(names(h))]
}

test_that("load_scenario() without model= resolves the recorded reference", {
  root <- rl_local()
  a <- rl_mod("rl_a")
  ha <- rl_store(a)
  s <- rl_scen(a, "rl_s")
  expect_identical(rl_manifest(s)$model$source, "ref")
  expect_false(any(grepl("opened with model",
                         utils::capture.output(back <- rl_load(s@path)))))
  expect_identical(back@model@name, "rl_a")
  expect_identical(model_hash(.deep_mem(back@model)), ha)
})

test_that("load_scenario(model = ) attaches the given model and writes nothing", {
  root <- rl_local()
  a <- rl_mod("rl_a")
  ha <- rl_store(a)
  b <- rl_mod("rl_b", fixom = 7)
  hb <- rl_store(b)
  s <- rl_scen(a, "rl_s")
  before <- rl_files(root)

  # the recorded model itself, as an object and by name: nothing to say
  expect_false(any(grepl("opened with model", utils::capture.output(
    same <- rl_load(s@path, model = a)))))
  expect_identical(model_hash(.deep_mem(same@model)), ha)
  expect_false(any(grepl("opened with model", utils::capture.output(
    rl_load(s@path, model = "rl_a")))))

  # another model: one message naming both, by name and short hash
  msg <- paste0("opened with model 'rl_b' @", substr(hb, 1, 8),
                " in place of the referenced 'rl_a' @", substr(ha, 1, 8))
  expect_output(by_obj <- rl_load(s@path, model = b), msg)
  expect_identical(by_obj@model@name, "rl_b")
  expect_identical(model_hash(.deep_mem(by_obj@model)), hb)
  expect_identical(by_obj@misc$model_id, list(name = "rl_b", hash = hb))
  expect_output(by_name <- rl_load(s@path, model = "rl_b"), msg)
  expect_identical(by_name@model@name, "rl_b")
  expect_output(
    by_ver <- rl_load(s@path, model = paste0("rl_b@", substr(hb, 1, 8))), msg)
  expect_identical(by_ver@model@name, "rl_b")

  expect_identical(rl_files(root), before)
  expect_error(rl_load(s@path, model = "rl_nowhere"), "not found")
  expect_error(rl_load(s@path, model = 1), "model object or the name")
})

test_that("load_scenario(model = ) opens a scenario whose model is gone", {
  root <- rl_local()
  a <- rl_mod("rl_a")
  rl_store(a)
  s <- rl_scen(a, "rl_s")
  unlink(fp(get_models_path(), "rl_a"), recursive = TRUE)

  # the refusal names the two routes
  expect_error(rl_load(s@path), "load_scenario\\(model = \\)")
  expect_error(rl_load(s@path), "relink_scenario\\(\\)")
  back <- suppressMessages(rl_load(s@path, model = a))
  expect_identical(back@model@name, "rl_a")
  expect_true("TECH" %in% names(back@model@data[[1]]@data))
})

test_that("load_scenario(model = ) replaces an embedded model", {
  root <- rl_local()
  a <- rl_mod("rl_a")
  b <- rl_mod("rl_b", fixom = 7)
  s <- rl_scen(a, "rl_emb", embed_model = TRUE)
  expect_identical(rl_manifest(s)$model$source, "embedded")
  before <- rl_files(root)
  expect_output(back <- rl_load(s@path, model = b),
                         "opened with model 'rl_b'.*in place of the embedded 'rl_a'")
  expect_identical(back@model@name, "rl_b")
  expect_identical(back@model@data[[1]]@data[["TECH"]]@fixom$fixom[1], 7)
  expect_identical(rl_files(root), before)
  expect_identical(rl_load(s@path)@model@name, "rl_a")
})

test_that("the name-only warning points at relink_scenario()", {
  root <- rl_local()
  a <- rl_mod("rl_a")
  ha <- rl_store(a)
  s <- rl_scen(a, "rl_s")
  suppressMessages(unseal_model("rl_a", force = TRUE))
  suppressMessages(save_model(rl_mod("rl_a", fixom = 5), verbose = FALSE))
  unlink(fp(get_models_path(), "rl_a", ha), recursive = TRUE)
  expect_warning(rl_load(s@path), "relink_scenario\\(\\)")
})

test_that("relink_scenario() follows a model moved to another folder, silently", {
  root <- rl_local()
  a <- rl_mod("rl_a")
  ha <- rl_store(a)
  s <- rl_scen(a, "rl_s")
  moved <- fp(get_models_path(), "rl_a_moved")
  expect_true(file.rename(fp(get_models_path(), "rl_a"), moved))

  expect_no_warning(res <- suppressMessages(relink_scenario(s@path, "rl_a")))
  expect_identical(res$old$path, "models/rl_a")
  expect_identical(res$new$path, "models/rl_a_moved")
  expect_identical(res$new$hash, ha)
  expect_length(res$differences, 0L)
  expect_identical(rl_manifest(s)$model$path, "models/rl_a_moved")
  expect_identical(rl_stub_ref(s)$path, "models/rl_a_moved")
  expect_identical(list_dependents("rl_a", type = "model")$name, "rl_s")
  expect_no_warning(back <- rl_load(s@path))
  expect_identical(model_hash(.deep_mem(back@model)), ha)

  # relinking again changes nothing
  again <- suppressMessages(relink_scenario(s@path, "rl_a"))
  expect_length(again$written, 0L)
})

test_that("relink_scenario() to the same content under a new name reports no difference", {
  root <- rl_local()
  a <- rl_mod("rl_a")
  ha <- rl_store(a)
  b <- rl_mod("rl_b")
  hb <- rl_store(b)
  # the name is part of the content hash
  expect_false(identical(ha, hb))
  s <- rl_scen(a, "rl_s")

  expect_no_warning(res <- suppressMessages(relink_scenario("rl_s", b)))
  expect_identical(res$old[c("name", "hash")], list(name = "rl_a", hash = ha))
  expect_identical(res$new[c("name", "hash")], list(name = "rl_b", hash = hb))
  expect_length(res$differences, 0L)
  expect_no_error(suppressMessages(relink_scenario("rl_s", "rl_b", strict = TRUE)))

  mf <- rl_manifest(s)
  expect_identical(mf$model[c("name", "hash", "source", "path")],
                   list(name = "rl_b", hash = hb, source = "ref",
                        path = "models/rl_b"))
  expect_identical(rl_stub_ref(s)[c("name", "hash", "source", "path")],
                   mf$model[c("name", "hash", "source", "path")])
  reg <- load_registry()
  row <- reg[reg$type == "scenario" & reg$name == "rl_s", ]
  expect_identical(row$model, "rl_b")
  expect_identical(row$model_hash, hb)

  expect_false(any(grepl("opened with model", utils::capture.output(
    expect_no_warning(back <- rl_load("rl_s"))))))
  expect_identical(back@model@name, "rl_b")
  # a re-save keeps the new reference
  suppressMessages(save_scenario(back, verbose = FALSE))
  expect_identical(rl_manifest(s)$model$name, "rl_b")
  expect_identical(rl_manifest(s)$model$hash, hb)
})

test_that("relink_scenario() moves the dependency edge and frees the old model", {
  root <- rl_local()
  a <- rl_mod("rl_a")
  rl_store(a)
  b <- rl_mod("rl_b")
  rl_store(b)
  s <- rl_scen(a, "rl_s")
  expect_identical(list_dependents("rl_a", type = "model")$name, "rl_s")
  expect_identical(nrow(list_dependents("rl_b", type = "model")), 0L)
  expect_error(unseal_model("rl_a"), "rl_s")

  suppressMessages(relink_scenario(s@path, "rl_b"))
  expect_identical(nrow(list_dependents("rl_a", type = "model", details = TRUE)), 0L)
  expect_identical(list_dependents("rl_b", type = "model")$name, "rl_s")
  mfa <- yaml::read_yaml(fp(get_models_path(), "rl_a", "model.yml"))
  expect_length(mfa$versions[[1]]$dependents, 0L)
  mfb <- yaml::read_yaml(fp(get_models_path(), "rl_b", "model.yml"))
  expect_identical(mfb$versions[[1]]$dependents[[1]]$path, "scenarios/rl_s")

  # nothing references the old model: it unseals without force and deletes
  expect_no_error(suppressMessages(unseal_model("rl_a")))
  suppressMessages(mark_delete("rl_a", type = "model"))
  dry <- delete_marked(types = "model", verbose = FALSE)
  expect_identical(dry$action[dry$name == "rl_a" & is.na(dry$version)],
                   "would_delete")
  delete_marked(types = "model", dry_run = FALSE, verbose = FALSE)
  expect_false(dir.exists(fp(get_models_path(), "rl_a")))
  expect_no_warning(back <- rl_load(s@path))
  expect_identical(back@model@name, "rl_b")
  # the new one is guarded
  expect_error(unseal_model("rl_b"), "rl_s")
})

test_that("relink_scenario() lists the differences in one warning; strict errors", {
  root <- rl_local()
  a <- rl_mod("rl_a")
  rl_store(a)
  d <- rl_mod("rl_d", tech = "OTHER")
  d@config@region <- "R9"
  hd <- rl_store(d)
  s <- rl_scen(a, "rl_s")
  before <- rl_files(root)

  expect_error(relink_scenario(s@path, "rl_d", strict = TRUE),
               "computed on a model that differs.*strict = TRUE")
  expect_identical(rl_files(root), before)

  w <- testthat::capture_warnings(
    res <- suppressMessages(relink_scenario(s@path, "rl_d")))
  expect_length(w, 1L)
  expect_match(w, "results were computed on a model that differs from 'rl_d'")
  expect_match(w, "regions \\(not in the model: R1\\)")
  expect_match(w, "technology \\(not in the model: TECH; only in the model: OTHER\\)")
  expect_length(res$differences, 2L)
  expect_identical(rl_manifest(s)$model$hash, hd)
  expect_identical(rl_stub_ref(s)$name, "rl_d")
})

test_that("objects derived at interpolation are not reported as differences", {
  root <- rl_local()
  cl <- c("T1", "T2")
  mk <- function(name) {
    newModel(name, region = "R1", horizon = newHorizon(2025), discount = 0,
             repo = newRepository("rl_cl_repo",
               newCommodity("ELC", timeframe = "ANNUAL"),
               newDemand("DE", commodity = "ELC",
                         demand = data.frame(demand = 3)),
               newImport("IMP", commodity = "ELC",
                         import = data.frame(price = 100)),
               newTechnology(
                 "EWIN", output = list(comm = "ELC"),
                 cluster = data.frame(cluster = cl, region = NA_character_),
                 capacity = data.frame(cluster = cl, cap.up = 10),
                 invcost = data.frame(cluster = cl, invcost = 1),
                 vintage = data.frame(olife = 30L), cap2act = 1)))
  }
  a <- mk("rl_ca")
  rl_store(a)
  rl_store(mk("rl_cb"))
  s <- rl_scen(a, "rl_cs")
  # the scenario lists the cluster variants (beside the process that carries
  # their shared activity), the model the declared technology
  stub <- .scen_file_read(.scen_file_find(s@path))
  expect_true(all(c("EWIN_CLT1", "EWIN_CLT2") %in%
                    as.character(stub@modInp@sets$tech)))
  expect_no_warning(res <- suppressMessages(relink_scenario(s@path, "rl_cb")))
  expect_length(res$differences, 0L)
})

test_that("relink_scenario(dry_run = TRUE) writes nothing", {
  root <- rl_local()
  a <- rl_mod("rl_a")
  ha <- rl_store(a)
  b <- rl_mod("rl_b")
  hb <- rl_store(b)
  s <- rl_scen(a, "rl_s")
  before <- rl_files(root)

  expect_output(res <- relink_scenario(s@path, "rl_b", dry_run = TRUE),
                        "nothing written")
  expect_identical(rl_files(root), before)
  expect_true(res$dry_run)
  expect_identical(res$new$hash, hb)
  expect_identical(res$old$hash, ha)
  expect_setequal(
    substring(res$written, nchar(root) + 2L),
    c("scenarios/rl_s/scen.rds", "scenarios/rl_s/scenario.yml",
      "models/rl_a/model.yml", "models/rl_b/model.yml",
      basename(get_registry_file())))
})

test_that("relink_scenario() refuses a sealed scenario and an embedded model", {
  root <- rl_local()
  a <- rl_mod("rl_a")
  rl_store(a)
  b <- rl_mod("rl_b")
  hb <- rl_store(b)
  s <- rl_scen(a, "rl_s")

  suppressMessages(seal_scenario(s@path))
  before <- rl_files(root)
  expect_error(relink_scenario(s@path, "rl_b"),
               "inputs sealed.*unseal_scenario")
  expect_error(relink_scenario(s@path, "rl_b", dry_run = TRUE), "inputs sealed")
  expect_identical(rl_files(root), before)
  suppressMessages(unseal_scenario(s@path))
  suppressMessages(relink_scenario(s@path, "rl_b"))
  expect_identical(rl_manifest(s)$model$hash, hb)

  emb <- rl_scen(a, "rl_emb", embed_model = TRUE)
  expect_error(relink_scenario(emb@path, "rl_b"), "embeds its model")
})

test_that("relink_scenario() refuses a target that is not a sealed stored version", {
  root <- rl_local()
  a <- rl_mod("rl_a")
  rl_store(a)
  s <- rl_scen(a, "rl_s")
  before <- rl_files(root)

  expect_error(relink_scenario(s@path, "rl_nowhere"), "not found in the model store")
  # an object that is not stored
  expect_error(relink_scenario(s@path, rl_mod("rl_loose")),
               "save_model\\(\\) it first")
  # an object whose name is stored with other content
  expect_error(relink_scenario(s@path, rl_mod("rl_a", fixom = 3)),
               "save_model\\(\\) it first")
  # stored, not sealed
  suppressMessages(save_model(rl_mod("rl_open"), verbose = FALSE))
  expect_error(relink_scenario(s@path, "rl_open"), "seal_model")
  unlink(fp(get_models_path(), "rl_open"), recursive = TRUE)
  expect_error(relink_scenario("rl_no_such_scenario", "rl_a"), "not found")
  # the registry row of the model saved above aside, nothing was written
  now <- rl_files(root)
  keep <- setdiff(names(before), basename(get_registry_file()))
  expect_identical(now[keep], before[keep])
})

test_that("check_scenario_models() reports each status and writes nothing", {
  root <- rl_local()
  mods <- get_models_path()
  hs <- list()
  for (nm in c("rl_ok", "rl_mv", "rl_no", "rl_gone")) {
    m <- rl_mod(nm)
    hs[[nm]] <- rl_store(m)
    rl_scen(m, paste0("s_", nm))
  }
  rl_scen(rl_mod("rl_own"), "s_rl_own", embed_model = TRUE)

  # moved: the entry's folder renamed
  file.rename(fp(mods, "rl_mv"), fp(mods, "rl_mv_elsewhere"))
  # name only: the name saved anew, the referenced version removed
  suppressMessages(unseal_model("rl_no", force = TRUE))
  cur <- suppressMessages(save_model(rl_mod("rl_no", fixom = 4), verbose = FALSE))
  unlink(fp(mods, "rl_no", hs$rl_no), recursive = TRUE)
  # missing: the entry removed
  unlink(fp(mods, "rl_gone"), recursive = TRUE)

  before <- rl_files(root)
  chk <- suppressMessages(check_scenario_models())
  expect_identical(rl_files(root), before)

  expect_s3_class(chk, "tbl_df")
  expect_identical(names(chk), c("scenario", "path", "model", "hash", "status",
                                 "current", "found", "candidates"))
  expect_identical(nrow(chk), 5L)
  st <- stats::setNames(chk$status, chk$scenario)
  expect_identical(st[["s_rl_ok"]], "ok")
  expect_identical(st[["s_rl_mv"]], "moved")
  expect_identical(st[["s_rl_no"]], "name_only")
  expect_identical(st[["s_rl_gone"]], "missing")
  expect_identical(st[["s_rl_own"]], "embedded")

  row <- function(s) chk[chk$scenario == s, ]
  expect_identical(row("s_rl_ok")$hash, substr(hs$rl_ok, 1, 8))
  expect_identical(row("s_rl_ok")$model, "rl_ok")
  expect_identical(row("s_rl_mv")$found, fp(mods, "rl_mv_elsewhere"))
  expect_identical(row("s_rl_no")$current, substr(cur@misc$hash, 1, 8))
  expect_identical(row("s_rl_no")$candidates,
                   paste0("rl_no@", substr(cur@misc$hash, 1, 8)))
  expect_true(is.na(row("s_rl_gone")$candidates))
  expect_identical(row("s_rl_own")$model, "rl_own")

  # one scenario folder, and the summary
  expect_output(
    one <- check_scenario_models(fp(get_scenarios_path(), "s_rl_gone"), verbose = TRUE),
    "1 scenario: 0 ok, 0 moved, 0 name_only, 1 missing, 0 embedded")
  expect_identical(one$status, "missing")
  expect_output(check_scenario_models(verbose = TRUE), "relink_scenario\\(\\)")
  expect_identical(rl_files(root), before)

  # the report agrees with what load_scenario() does
  expect_no_warning(rl_load(row("s_rl_mv")$path))
  expect_warning(rl_load(row("s_rl_no")$path), "loading the current version")
  expect_error(rl_load(row("s_rl_gone")$path), "model store")

  # repairing the broken ones leaves every reference ok
  suppressMessages(seal_model("rl_no"))
  suppressWarnings(suppressMessages({
    relink_scenario(row("s_rl_mv")$path, "rl_mv")
    relink_scenario(row("s_rl_no")$path, "rl_no")
    relink_scenario(row("s_rl_gone")$path, "rl_ok")
  }))
  again <- suppressMessages(check_scenario_models())
  expect_identical(sort(again$status), c("embedded", "ok", "ok", "ok", "ok"))
})
