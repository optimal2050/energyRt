# Saved on disk scenario and model objects have the same structure as in memory  objects. The only difference is that data-frame slots are saved in `parquet`  format, while other "large" slots are saved in `RData` format.  Saved on disk objects have the same structure of directories and files as in  memory objects. The in-memory object stores the information about the path to  each slot on disk, the dimensions of the data-frame slots, the file format, and the file name. This information is stored in the `@misc` slot of the in-memory object. The `inMemory` slot of the object is set to `FALSE` to indicate that the object is saved on disk. The scenario or model object itself with stored  on disk slots is saved in the same directory as `scen.RData` or `mod.RData`. The access to the saved on disk slots is provided by the `getData` function.
# The structure of the information stored in the `@misc` slot of the in-memory part of an object is a nested `list`, where every level corresponds to a directory. The last level of the nested list contains the information about the file format, the file name, and the dimensions of the data-frame slots or length of the vector slot.


#' Save scenario object on disk in parquet format using `arrow` package.
#'
#' @param object scenario object.
#' @param path character. Path to scenario directory.
#' @param mode `"ref"` or `"full"`; defaults to
#'   `getOption("energyRt.save_mode", "ref")`. `"ref"` references the model
#'   when its exact content is a SEALED version in the model store
#'   ([seal_model()]) and copies it in otherwise; `"full"` copies the model
#'   and the datasets in (a self-contained folder). An explicit
#'   `embed_model` / `embed_datasets` overrides the mode for its level.
#' @param embed_model `NULL` (default: by `mode`), `TRUE`, or `FALSE`.
#'   Controls whether the model is embedded in the saved scenario or
#'   referenced from the model store (see [save_model()]). `NULL`: reference
#'   a sealed version holding the model's exact content, embed otherwise.
#'   `TRUE`: always embed (self-contained folder). `FALSE`: require a sealed
#'   version, error otherwise. A referenced save stores only
#'   `{name, hash, path}` and is recorded on the sealed version
#'   ([list_dependents()]); [load_scenario()] resolves it back.
#' @param embed_datasets the same choice for the big data tables and maps —
#'   the geoscale on `@settings` and, when the model is embedded, its
#'   geoscale and its repositories' weather/demand tables (see
#'   [save_dataset()]). `NULL` (default) references whatever identical
#'   content is already in the dataset store; `TRUE` always embeds; `FALSE`
#'   requires a store hit.
#' @param format file format (currently `parquet` only, arrow or feather will be implemented in further releases).
#' @param overwrite logical. Overwrite existing scenario directory.
#' @param clean_start logical. Clean scenario directory before saving.
#' @param write_log logical. Write (update) logfile.
#' @param verbose logical. Print messages.
#' @param thin logical. `TRUE` returns the scenario with the tables it wrote
#'   emptied, which is what [to_disk()] does.
#'
#' @details
#' Saving writes a copy and does not change where the scenario keeps its
#' tables: one held in memory comes back in memory, one on disk stays on
#' disk. [to_disk()] and [to_memory()] move a scenario between the two.
#'
#' For a scenario held in memory this is the only writer of a run's `modOut/`
#' store: without a save its solution does not survive the session. The store
#' is written for the ACTIVE run — whichever `@misc$run` names — so saving
#' while one run is active does not persist another's solution.
#' [import_solution()] does the read and the save in one call. A scenario on
#' disk is recorded by every stage, and saving it is a checkpoint.
#'
#' @return the scenario, invisibly.
#' @export
#'
#' @examples
#' \dontrun{
#' scen_REF@path # check the scenarion directory
#' scen_REF <- save_scenario(scen_REF) # saving in the default directory
#' }
save_scenario <- function(
    object,
    path = object@path,
    embed_model = NULL,
    embed_datasets = NULL,
    mode = NULL,
    format = get_storage_format(),
    overwrite = TRUE,
    clean_start = FALSE,
    write_log = TRUE,
    verbose = isVerbose(),
    thin = FALSE) {
  verbose <- .verbose_publish(verbose)   # this call's level wins; see verbosity.R
  # On-disk STORAGE format. feather/IPC and parquet are both compressible and
  # both support lazy, filtered reads through open_dataset(); they trade off
  # differently -- parquet is smaller, feather reads faster. "arrow" and "ipc"
  # are aliases for feather; "csv" stays csv.
  format <- if (tolower(format) %in% c("arrow", "ipc")) {
    "feather"
  } else {
    tolower(format)
  }
  # identify directories
  if (is.null(path)) {
    object@path <- fp(get_scenarios_path(), object@name)
  } else {
    object@path <- path
  }
  .t0 <- .act("Saving scenario '", object@name, "'",
              .path_block(object@path, "scenario"))

  # sealed inputs are not rewritten: with open outputs only the active run is
  # written (see ?seal_scenario)
  .seal_st <- .scenario_seal_state_of(object)
  if (.seal_st$inputs) {
    .scenario_seal_guard(object, "outputs")
    return(invisible(.save_scenario_outputs(object, format = format,
                                            verbose = verbose)))
  }

  # An on-disk scenario already holds its parameter tables, so it skips the
  # obj2disk() pass that writes them -- but never scen.RData, the markers, the
  # manifest and the registry row, without which the folder has data that
  # load_scenario() cannot open.
  ondisk_data <- isOnDisk(object)
  # Saving writes a copy: a scenario held in memory comes back as it was
  # given. `thin = TRUE` returns the emptied object instead (to_disk()).
  as_given <- if (!ondisk_data && !isTRUE(thin)) object else NULL

  # Model reference vs embedding. `embed_model = NULL` (auto): reference the
  # model store entry, putting the model there first when the store has
  # nothing under that name (see save_model()); embed when the name is taken
  # by different content, since store entries update in place and writing
  # would replace the version other scenarios reference. TRUE forces
  # embedding; FALSE requires an existing store hit and never writes. A
  # referenced save replaces the model in the SAVED copy with a stub carrying
  # `misc$model_ref`; the returned in-memory object keeps its model.
  model_ref <- NULL
  model_hash_ <- ""
  if (identical(.save_mode(mode), "full")) {
    embed_model <- embed_model %||% TRUE
    embed_datasets <- embed_datasets %||% TRUE
  }
  # the model interpolate_model() was given, when it is a sealed version:
  # referenced by the identity recorded then, with no hashing here
  id <- object@misc$model_id
  id_dir <- if (!isTRUE(embed_model) && !is.null(id$hash) &&
                identical(id$name, object@model@name)) {
    .sealed_entry("model", id$name, id$hash)
  } else {
    NULL
  }
  if (!is.null(id_dir)) {
    model_ref <- list(name = id$name, hash = id$hash, source = "ref",
                      path = .registry_rel_path(id_dir))
    model_added <- intersect(as.character(object@misc$added %||% character()),
                             names(object@model@data))
    if (length(model_added)) model_ref$added <- model_added
    model_hash_ <- id$hash
  } else if (!isTRUE(embed_model) && nzchar(object@model@name %||% "")) {
    # a model loaded thinned from a sealed version carries that version's
    # hash; anything else is hashed on its content
    model_hash_ <- if (!isInMemory(object@model) &&
                       nzchar(object@model@misc$hash %||% "")) {
      object@model@misc$hash
    } else if (isFALSE(embed_model) || !.lazy_hash() ||
               .has_sealed("model", object@model@name)) {
      tryCatch(model_hash(.deep_mem(object@model)), error = function(e) "")
    } else {
      ""   # no sealed version to compare with: copied in, not hashed
    }
    store_dir <- .sealed_entry("model", object@model@name, model_hash_)
    # the repositories interpolate_model() added are the scenario's own: the
    # model without them may be a sealed version
    model_added <- intersect(as.character(object@misc$added %||% character()),
                             names(object@model@data))
    if (is.null(store_dir) && length(model_added) &&
        .has_sealed("model", object@model@name)) {
      base <- object@model
      base@data <- base@data[setdiff(names(base@data), model_added)]
      bh <- tryCatch(model_hash(.deep_mem(base)), error = function(e) "")
      bdir <- .sealed_entry("model", object@model@name, bh)
      if (!is.null(bdir)) {
        model_hash_ <- bh
        store_dir <- bdir
      } else {
        model_added <- character()
      }
      rm(base)
    } else if (is.null(store_dir)) {
      model_added <- character()
    }
    if (!is.null(store_dir)) {
      model_ref <- list(name = object@model@name, hash = model_hash_,
                        source = "ref",
                        path = .registry_rel_path(store_dir))
      if (length(model_added)) model_ref$added <- model_added
    } else if (isFALSE(embed_model)) {
      stop("embed_model = FALSE, but model '", object@model@name, "' (",
           substr(model_hash_, 1, 8), ") is not a sealed version in the model ",
           "store ('", get_models_path(), "'). save_model() and seal_model() ",
           "it first, or use embed_model = NULL/TRUE.")
    }
  }
  full_model <- NULL
  if (!is.null(model_ref)) {
    full_model <- object@model
    stub <- new("model")
    stub@name <- object@model@name
    stub@misc$model_ref <- model_ref
    # the scenario's own repositories travel with it
    if (length(model_ref$added)) stub@data <- object@model@data[model_ref$added]
    object@model <- stub
    if (verbose) {
      .cat("Model '", model_ref$name, "' referenced from the store (",
          substr(model_ref$hash, 1, 8), "), not embedded\n", sep = "")
    }
  }

  # Dataset references (see save_dataset()): the geoscale map on @settings
  # and — when the model is EMBEDDED — the model's own geoscale and its
  # repositories' big tables become {name, hash} refs when the identical
  # content is in the dataset store. A referenced model resolves its own
  # datasets when its store entry loads.
  ds_entries <- list()
  full_settings_gs <- NULL
  model_ds_backup <- NULL
  if (!isTRUE(embed_datasets)) {
    th <- .thin_dataset_slot(object@settings, embed_datasets, id = "settings",
                             verbose = verbose)
    if (!is.null(th$entry)) {
      object@settings <- th$obj
      ds_entries[[length(ds_entries) + 1L]] <- th$entry
      full_settings_gs <- th$full
    }
    if (is.null(model_ref) && is(object@model, "model")) {
      model_backup <- object@model   # captured BEFORE any thinning
      touched_model <- FALSE
      mth <- .thin_dataset_slot(object@model@config, embed_datasets,
                                id = "config", verbose = verbose)
      if (!is.null(mth$entry)) {
        object@model@config <- mth$obj
        ds_entries[[length(ds_entries) + 1L]] <- mth$entry
        touched_model <- TRUE
      }
      for (rp in names(object@model@data)) {
        repo <- object@model@data[[rp]]
        if (!is(repo, "repository") || !is.null(repo@misc[["repo_ref"]])) next
        for (ob in names(repo@data)) {
          th2 <- .thin_dataset_slot(repo@data[[ob]], embed_datasets, id = ob,
                                    verbose = verbose)
          if (!is.null(th2$entry)) {
            repo@data[[ob]] <- th2$obj
            ds_entries[[length(ds_entries) + 1L]] <- th2$entry
            touched_model <- TRUE
          }
        }
        object@model@data[[rp]] <- repo
      }
      if (touched_model) model_ds_backup <- model_backup
    }
  }

  # sourceCode blocks identical to the package's own templates are dropped
  # from the saved copy (~0.5 MB per scenario) and restored from the current
  # package on load; user-overridden blocks fail the identity test and are
  # kept verbatim.
  sourceCode_full <- object@settings@sourceCode
  if (length(sourceCode_full)) {
    same <- vapply(
      names(sourceCode_full),
      function(k) identical(sourceCode_full[[k]], .modelCode[[k]]),
      logical(1)
    )
    if (any(same)) {
      object@settings@sourceCode[names(sourceCode_full)[same]] <- NULL
      object@misc$sourceCode_default <- names(sourceCode_full)[same]
    }
  }

  # clean directories
  if (clean_start) {
    .scenario_busy_guard(object@path, "save_scenario(clean_start = TRUE)")
    .say("Cleaning directory '", object@path, "'")
    if (write_log) {
      ff <- list.files(object@path, include.dirs = TRUE)
      ff <- ff[!(ff == "logfile.csv")]
      clear_status <- unlink(fp(object@path, ff),
        recursive = TRUE,
        force = TRUE
      )
      if (clear_status != 0) {
        stop(
          "Cannot delete content of'", object@path,
          "' directory"
        )
      }
      rm(ff)
    } else {
      clear_status <- unlink(fp(object@path),
        force = TRUE,
        recursive = TRUE
      )
      if (clear_status != 0) stop("Cannot delete '", object@path, "' directory")
    }
  }

  # create scenario directories
  if (!dir.exists(object@path)) {
    .say2("Creating directory '", object@path, "'")
    dir.create(object@path, recursive = TRUE)
  }

  # write format and log
  format_file <- fp(object@path, "format")
  write(format, format_file, append = FALSE)
  class_file <- fp(object@path, "class")
  write(class(object), class_file, append = FALSE)
  # Directory-layout version. Bumped to 2 when `modOut@variables` became a list
  # of `variable` objects, moving each variable's data from
  # `variables/<v>/` down to `variables/<v>/data/`. Without the marker, new code
  # reading an old directory finds no `data/` sub-directory, and
  # `get_lazy_data()` returns NULL rather than erroring -- every result would
  # silently come back empty.
  write(as.character(.SCENARIO_LAYOUT), fp(object@path, "layout"), append = FALSE)
  log_file <- (fp(object@path, "logfile.csv"))
  write(paste(lubridate::now(tzone = "UTC"), "format", format, sep = ","),
    file = log_file, append = TRUE
  )

  # The large tables identical to a sealed base scenario's become references
  # to that base; every other table stays in the scenario's own store, its
  # hash recorded for scenarios built on this one. On every save, so the
  # manifest lists the references a loaded scenario still holds.
  th <- .thin_param_tables(object@modInp, object, format = format,
                           verbose = verbose)
  object@modInp <- th$modInp
  ds_entries <- c(ds_entries, th$entries)

  if (!ondisk_data) {
    .say2("Writing the large tables of scenario '", object@name, "'")
    # Layout 3: the solution store belongs to its run — with an active run,
    # modOut is written under runs/[<variant>/]<solve>/modOut instead of the
    # top-level modOut/ (which remains the fallback for solved scenarios that
    # predate run records, e.g. loaded from layout 2). An OWN-PROBLEM VARIANT
    # additionally owns its modInp: the store goes to runs/<variant>/modInp/
    # (the scenario-level modInp/ stays the base problem's), plus the
    # variant.yml manifest and the problem swap file. The base problem gets
    # its symmetric swap file <object>/problem.RData, enabling
    # read_solution(run=) to switch problems in both directions.
    run_label <- object@misc$run %||% ""
    active_variant <- .run_variant(object)
    mo <- NULL
    if (nzchar(run_label)) {
      mo <- object@modOut
      object@modOut <- new("modOut") # keep the main walk off the modOut slot
    }
    mi <- NULL
    if (nzchar(active_variant)) {
      mi <- object@modInp
      object@modInp <- new("modInp") # keep the main walk off the modInp slot
    }
    # One dictionary for the whole scenario: the sets are taken once, here, so
    # the model store and the solution store encode their set columns the same
    # way as the problem store (R/dictionary.R).
    .sets <- .dict_sets(if (is.null(mi)) object@modInp else mi)
    object <- obj2disk(
      object,
      path = object@path,
      format = format,
      verbose = verbose,
      min_rows = options::opt("ondisk_min_rows"),
      sets = .sets
    )
    if (!is.null(mi)) {
      object@modInp <- obj2disk(
        mi,
        path = fp(object@path, "runs", active_variant, "modInp"),
        format = format,
        verbose = verbose
      )
    }
    if (!is.null(mo)) {
      .mo_path <- fp(.run_dir(object, active_variant, run_label), "modOut")
      # `read_solution(ondisk = TRUE)` already streamed the solution into this
      # store; its data slots are empty, so re-running the walk would write
      # nothing and record dim-0 bookkeeping over a complete store.
      object@modOut <- if (isOnDisk(mo) &&
                         identical(gsub("[\\/]+", "/", getObjPath(mo) %||% ""),
                                   gsub("[\\/]+", "/", .mo_path))) {
        mo
      } else {
        obj2disk(mo, path = .mo_path, format = format, verbose = verbose,
                 sets = .sets)
      }
    }
    # swap file for the ACTIVE problem (variant.RData / problem.RData)
    .write_problem_swap(object, object@modInp)
  } else {
    .say2("Tables already on disk; updating the scenario file, manifest ",
          "and registry")
    # A solve after an ondisk interpolation leaves the solution in memory:
    # park it in its run store so scen.RData stays thin.
    if (nzchar(.run_variant(object))) {
      # A re-save of an already-stored variant is fine (its modInp store sits
      # under the variant dir). What is NOT supported is a variant problem
      # whose store was written to the scenario level by
      # interpolate_model(ondisk = TRUE) — that location belongs to the base.
      mi_path <- gsub("[\\/]+", "/", getObjPath(object@modInp) %||% "")
      expected <- gsub("[\\/]+", "/", .problem_modinp_root(object))
      if (!identical(mi_path, expected)) {
        stop("Own-problem variants of an ondisk-interpolated scenario are ",
             "not supported yet: interpolate_model(ondisk = TRUE) writes ",
             "the parameter store to the scenario level, which belongs to ",
             "the base problem. Interpolate the variant's problem in memory.")
      }
    }
    # tables read back into memory that are persisted (the scenario's store
    # or a referenced dataset version) stay out of the saved scenario
    object <- .shed_persisted_tables(object)
    # An embedded model keeps its large tables beside the scenario file, not
    # in it: the file is rewritten by every stage and has to stay small.
    if (is.null(model_ref) && is(object@model, "model") &&
        isInMemory(object@model)) {
      if (is.null(model_ds_backup)) model_ds_backup <- object@model
      object@model <- obj2disk(
        object@model, path = fp(object@path, "model"), format = format,
        verbose = verbose, min_rows = options::opt("ondisk_min_rows"),
        sets = .dict_sets(object@modInp))
    }
    # interpolate_model(ondisk = TRUE) leaves @modOut NULL (prototype);
    # only a materialized in-memory solution needs parking
    if (!is.null(object@modOut) && !isOnDisk(object@modOut) &&
        length(object@modOut@variables)) {
      run_label <- object@misc$run %||% ""
      modout_path <- if (nzchar(run_label)) {
        fp(.run_dir(object, .run_variant(object), run_label), "modOut")
      } else {
        fp(object@path, "modOut")
      }
      object@modOut <- obj2disk(
        object@modOut,
        path = modout_path,
        format = format,
        verbose = verbose,
        sets = .dict_sets(object@modInp)
      )
    }
    .write_problem_swap(object, object@modInp)
  }
  # scen.RData is the BASE problem's one and only home (problem.RData is
  # retired): with the base problem active the file is (re)written from
  # the in-memory object; with a VARIANT active the existing file is left
  # untouched — the variant's problem lives in its own variant.RData, and
  # the base files must never be overwritten by a variant's. A
  # variant-born scenario (no base problem ever materialized) writes a
  # file flagged `misc$has_base = FALSE`, so a later swap to base errors
  # informatively instead of restoring garbage.
  # moved to disk: the mode is recorded even when every table is small enough
  # to stay in the scenario file
  if (isTRUE(thin)) object <- mark_ondisk(object)
  scen_file <- .scen_file_path(object@path)
  if (!nzchar(.run_variant(object))) {
    object@misc$has_base <- TRUE
    saveRDS(object, scen_file)
    .check_scen_file_size(object, scen_file)
  } else if (!file.exists(scen_file)) {
    born <- object
    born@misc$variant <- NULL
    born@misc$run <- NULL
    born@misc$has_base <- FALSE
    born@modInp <- new("modInp")
    born@modOut <- new("modOut")
    saveRDS(born, scen_file)
    rm(born)
  }
  mf_model <- model_ref %||% list(
    name = object@model@name %||% "",
    hash = model_hash_,
    source = "embedded"
  )
  # the sealed model version it references records it as a dependent
  if (!is.null(model_ref)) {
    .dependents_add("model", .abs_store_path(model_ref$path), model_ref$hash,
                    list(type = "scenario", name = object@name,
                         path = .registry_rel_path(object@path), hash = ""))
  }
  .write_scenario_manifest(object, format, model = mf_model,
                           datasets = ds_entries, tables = th$tables)
  .registry_record_scenario(object)
  # the references table: which versions this scenario points at
  tryCatch({
    pe <- Filter(function(e) identical(e$via, "parameter"), ds_entries)
    rows <- if (length(pe)) data.frame(
      object = vapply(pe, function(e) e$object, ""), slot = "data",
      name = vapply(pe, function(e) e$name, ""), hash = vapply(pe, function(e) e$hash, ""),
      path = vapply(pe, function(e) e$path %||% "", ""), stringsAsFactors = FALSE) else NULL
    .refs_replace(.registry_rel_path(object@path), rows, run = .run_variant(object) %||% "")
  }, error = function(e) {
    warning("Could not update the references table (", conditionMessage(e), ")", call. = FALSE)
  })
  # the returned in-memory object keeps its full model, datasets & sourceCode
  if (!is.null(full_model)) object@model <- full_model
  if (!is.null(model_ds_backup)) object@model <- model_ds_backup
  if (!is.null(full_settings_gs)) {
    object@settings@geoscale <- full_settings_gs
    object@settings@misc[["dataset_ref"]] <- NULL
  }
  object@settings@sourceCode <- sourceCode_full
  dirsize <- dir_size(object@path)
  if (!is.null(as_given)) object <- as_given
  # runs an earlier build left in the folder stay, and are named
  if (isTRUE(verbose)) .say_stale_runs(object)
  .say_done(paste0("Scenario '", object@name, "'"), "saved", t0 = .t0,
            note = c(.mode_note(object), .fmt_bytes(dirsize)))
  object@misc$dirsize <- dirsize
  return(invisible(object))
}


# mem2disk
# mem_to_disk
# disk2mem

# Target rows per row group (parquet) / record batch (feather) when writing a
# store. arrow's own default is one group per incoming batch, which for a
# data.table is 32,768 rows regardless of table size; see the note at the
# write_dataset() calls below for what that costs.
.EN_ROWS_PER_GROUP <- 1000000L

# Compression codec for feather/IPC datasets. `write_dataset(format = "ipc")`
# takes a Codec object as `codec`, not the `compression` string parquet uses;
# passing the string errors. Falls back to no compression when the codec is
# unavailable in this arrow build.
.en_ipc_codec <- function(compression, level = NULL) {
  cmp <- tolower(compression)
  if (identical(cmp, "lz4")) cmp <- "lz4_frame"
  z <- try(if (is.null(level) || identical(cmp, "lz4_frame")) {
    arrow::Codec$create(cmp)
  } else {
    arrow::Codec$create(cmp, compression_level = as.integer(level))
  }, silent = TRUE)
  if (inherits(z, "try-error")) {
    warning("arrow codec '", compression, "' unavailable; writing uncompressed",
            call. = FALSE)
    return(NULL)
  }
  z
}

data2disk <- function(
    obj,
    path = NULL,
    format = get_storage_format(),
    compression = get_storage_compression(),
    compression_level = get_storage_compression_level(),
    sets = NULL,
    verbose = FALSE) {
  # saves certain type of data to disk, returns TRUE if saved, FALSE if not
  if (is.null(path)) path <- getObjPath(obj)
  stopifnot(!is.null(path))

  # One writer for both shapes: an atomic vector becomes a one-column table
  # named after the slot. It used to be written as csv unconditionally, which
  # put csv files in a store whose other slots were feather/parquet -- a
  # directory arrow refuses to open as one dataset.
  if (inherits(obj, c("character", "numeric", "logical")) &&
      !inherits(obj, "data.frame")) {
    obj <- as.data.table(obj)
    data.table::setnames(obj, old = "obj", new = basename(path))
  }
  if (inherits(obj, "data.frame")) {
    obj <- as.data.table(obj)
    obj_class <- class(obj)
    if (anyDuplicatedSets(obj)) obj <- rename_duplicated_sets(obj)
    # Set columns as DICTIONARIES: integer codes plus one copy of each label,
    # with the declared set as the levels so the codes agree across tables.
    # The file boundary is the only place this happens -- obj2mem() converts
    # back -- so no in-memory object holds a factor and the content hashes,
    # which read a column's class, are untouched. See R/dictionary.R.
    if (get_storage_dictionary() && !identical(format, "csv")) {
      obj <- as.data.table(en_characters_to_factors(obj, sets, verbose = FALSE))
    }
    dir.create(path, recursive = TRUE, showWarnings = FALSE)
    # Compression is spelled differently per format: parquet takes
    # `compression` + `compression_level`, feather/IPC takes a `codec` object.
    # csv takes neither.
    .cmp <- !identical(tolower(compression), "uncompressed")
    # Row group size is load-bearing and the default is wrong. write_dataset()
    # emits ONE ROW GROUP PER RECORD BATCH, and a data.table reaches arrow in
    # 32,768-row batches, so every table written here was split into ~32k-row
    # groups however large it was. Each group repeats the dictionary and
    # carries its own statistics, and a group that small often spans a single
    # run of a sorted key, which makes its dictionary 1:1 and useless.
    # Measured on a 2.9M-row hourly table: 33.1 MB at the default against
    # 15.1 MB here, and 1.95x across a 49 MB set. The same argument applies to
    # feather, where a row group is a record batch.
    if (format == "parquet" && .cmp) {
      arrow::write_dataset(obj, path = path, format = "parquet",
                           compression = compression,
                           compression_level = as.integer(compression_level),
                           min_rows_per_group = .EN_ROWS_PER_GROUP,
                           max_rows_per_group = 2L * .EN_ROWS_PER_GROUP)
    } else if (format %in% c("feather", "arrow", "ipc") && .cmp) {
      arrow::write_dataset(obj, path = path, format = "ipc",
                           codec = .en_ipc_codec(compression, compression_level),
                           min_rows_per_group = .EN_ROWS_PER_GROUP,
                           max_rows_per_group = 2L * .EN_ROWS_PER_GROUP)
    } else {
      # arrow names Feather V2 "ipc"; the files are `.arrow` under either name
      arrow::write_dataset(obj, path = path,
                           format = if (format %in% c("feather", "arrow")) "ipc" else format)
    }
    return(invisible(TRUE))
  }
  return(FALSE)
}

# What a list of tables being written is, for the heading of its bar.
#' @noRd
.obj2disk_label <- function(obj, cl, s) {
  if (inherits(obj, "repository")) {
    return(paste0("repository '", obj@name, "'"))
  }
  switch(paste0(cl, "@", s),
         "modInp@parameters" = "parameters",
         "modInp@sets" = "sets",
         "modOut@variables" = "variables",
         "modOut@sets" = "solution sets",
         paste(cl, s))
}

obj2disk <- function(
    obj,
    path = NULL,
    format = get_storage_format(),
    save_not_S4 = FALSE,
    force_save = FALSE,
    verbose = FALSE,
    delay = 0,
    min_rows = 0L,
    sets = NULL) {
  # `min_rows`: a table with fewer rows stays in the object (and so in its
  # .RData) instead of getting a file of its own. Writing one small file per
  # slot of every model object is what made saving a large model take half an
  # hour; save_scenario() and save_model() pass
  # getOption("energyRt.ondisk_min_rows"). The default 0 keeps every non-empty
  # table on disk, which callers that empty the slot afterwards rely on.
  Sys.sleep(delay)
  # identifies which slots of S4 obj are savable,
  # proceeds with saving and wiping the saved slots with marks in @misc
  if (is.null(path)) path <- getObjPath(obj)
  stopifnot(!is.null(path))
  if (isOnDisk(obj)) {
    if (!dir.exists(path)) {
      dir.create(path, recursive = TRUE, showWarnings = FALSE)
    }
  }
  isSaved <- FALSE
  # The declared sets are the dictionary's levels. A modInp carries them, so it
  # supplies its own and every table beneath it shares one encoding; any other
  # object uses what its caller passed (save_scenario() hands the scenario's
  # sets to the modOut and model stores for the same reason).
  if (is.null(sets)) sets <- .dict_sets(obj)
  if (isS4(obj)) {
    cl <- class(obj)[1]
    obj <- set_ondisk_slots(obj)
    ondsk <- get_ondisk_slots(obj)
    stopifnot(all(ondsk %in% slotNames(obj)))
    for (s in ondsk) { # slots to save
      if (isS4(slot(obj, s))) {
        slot(obj, s) <- obj2disk(
          slot(obj, s),
          path = fp(path, s),
          format = format,
          verbose = verbose,
          min_rows = min_rows,
          sets = sets
        )
        if (isOnDisk(slot(obj, s))) isSaved <- TRUE
      } else if (inherits(slot(obj, s), "list")) {
        # list of S4s (repo@data, modInp@parameters) or data.frames, ...
        nm <- names(obj@misc$onDisk[[s]])
        p <- if (!(is(obj, "model") && s == "data") && isTRUE(verbose) &&
                 length(nm) > 1L) {
          .progressor(along = nm)
        }
        # a bar that is drawn gets a heading saying what it counts; without a
        # bar the slot is named at level 2 only
        if (!is.null(p) && .prg_shown()) {
          .cat("  ", .obj2disk_label(obj, cl, s), " (", length(nm), ")\n",
               sep = "")
        } else if (inherits(obj, "repository")) {
          if (verbose) .cat2("model@data[['", obj@name, "']]\n", sep = "")
        } else if (inherits(obj, "model")) {
        } else {
          if (verbose) .cat2(cl, "@", s, "\n", sep = "")
        }
        # The list is taken out of the slot once and put back once:
        # `slot(obj, s)[[i]] <- x` duplicates the slot on every element,
        # which is quadratic in the number of objects in a repository.
        lst <- slot(obj, s)
        info <- obj@misc$onDisk[[s]]
        changed <- FALSE
        for (i in nm) { # loop over list
          .prg_tick(p, i)
          if (isS4(lst[[i]])) { # list of S4
            lst[[i]] <- obj2disk(
              lst[[i]],
              path = fp(path, s, i),
              save_not_S4 = TRUE,
              format = format,
              verbose = verbose,
              min_rows = min_rows,
              sets = sets
            )
            changed <- TRUE
            if (isOnDisk(lst[[i]])) isSaved <- TRUE
          } else { # call data2disk for not S4 elements
            if (any(info[[i]]$class %in% "data.frame")) {
              save_i <- info[[i]]$dim[1] >= max(1L, min_rows)
            } else {
              save_i <- info[[i]]$length >= max(1L, min_rows)
            }
            if (isTRUE(save_i)) {
              xs <- data2disk(
                obj = as.data.table(lst[[i]]),
                path = fp(path, s, i),
                format = format,
                sets = sets,
                verbose = verbose
              )
              if (xs) {
                isSaved <- TRUE
                lst[[i]] <- reset_slot(lst[[i]])
                changed <- TRUE
              }
            }
          }
        }
        if (changed) slot(obj, s) <- lst
        rm(lst)
        # save dim_list
      } else { # obj@s slot is not S4
        if (any(obj@misc$onDisk[[s]]$class %in% "data.frame")) {
          save_i <- obj@misc$onDisk[[s]]$dim[1] >= max(1L, min_rows)
        } else {
          save_i <- obj@misc$onDisk[[s]]$length >= max(1L, min_rows)
        }
        if (isTRUE(save_i) && methods::is(obj, "parameter") &&
            identical(s, "data") && !is.null(obj@misc$param_ref)) {
          # the rows live in the dataset store; the slot is emptied and the
          # parameter keeps its own path, where a later write would land
          slot(obj, s) <- reset_slot(slot(obj, s))
          obj <- setObjPath(obj, path = fp(path))
          isSaved <- TRUE
          save_i <- FALSE
        }
        if (isTRUE(save_i)) {
          xs <- data2disk(
            obj = slot(obj, s),
            path = fp(path, s),
            format = format,
            sets = sets,
            verbose = verbose
          )
          if (xs) {
            isSaved <- TRUE
            # store dim
            slot(obj, s) <- reset_slot(slot(obj, s))
            obj <- setObjPath(obj, path = fp(path))
          }
        }
      }
    }
  } else if (save_not_S4 && NROW(obj) >= max(1L, min_rows)) {
    x <- data2disk(
      obj = obj,
      path = fp(path),
      format = format, sets = sets, verbose = verbose
    )
    if (x) {
      isSaved <- TRUE
      # store dim
      obj <- reset_slot(obj)
    }
  }
  # mark if any data is on disk
  if (isSaved) {
    obj <- mark_ondisk(obj)
    obj <- setObjPath(obj, path = path)
  }
  # a solution's duals go with it, under `duals/` of the same store
  if (isS4(obj) && methods::is(obj, "modOut")) {
    du <- .mo_duals(obj)
    if (length(du$variables) + length(du$constraints)) {
      obj@duals <- .duals_to_disk(du, path, format = format)
    }
  }
  return(obj)
}

reset_slot <- function(x) {
  if (inherits(x, "data.frame")) {
    return(as.data.table(x)[0, ])
  }
  if (is.vector(x)) {
    return(x[0])
  }
  return(x)
}


rename_duplicated_sets <- function(x) {
  # x - table
  stopifnot(inherits(x, "data.frame"))
  nm <- colnames(x)
  ii <- duplicated(nm)
  if (any(ii)) {
    all_sets <- unique(nm)
    for (s in all_sets) {
      jj <- which(nm %in% s)
      if (length(jj) > 1) {
        # Suffixes skip names already in the table: `b2` for a second `b` is a
        # collision when a `b2` column exists, and renaming duplicates must not
        # create one. Taken == every name except the ones being replaced here.
        taken <- nm[-jj]
        k <- 2L
        for (j in jj[-1]) {
          while (paste0(s, k) %in% c(taken, nm[jj])) k <- k + 1L
          nm[j] <- paste0(s, k)
          k <- k + 1L
        }
      }
    }
    colnames(x) <- nm
  }
  x
}

anyDuplicatedSets <- function(x) {
  if (!inherits(x, "data.frame")) {
    return(NULL)
  }
  any(duplicated(colnames(x)))
}

# The extensions each dataset format writes. `write_dataset(format =
# "feather")` names its files `.arrow`, so feather owns three spellings.
.en_format_ext <- list(
  csv = "csv", parquet = "parquet",
  feather = c("arrow", "feather", "ipc"), RData = "RData"
)

# Infer a dataset's format from the extensions present; NULL when they are
# mixed or unrecognized -- a mix means two writers disagreed about the codec,
# which arrow cannot read as one dataset.
#
# An EMPTY vector matches the first format vacuously, and that is deliberate: a
# slot with no rows writes no files, and reading such a directory as csv yields
# an empty dataset. A directory that does not exist at all still fails in the
# reader below, which is how get_lazy_data() tells "never written" (fine) from
# "written but the folder moved" (an error worth raising).
.en_sniff_format <- function(ext) {
  for (fmt in names(.en_format_ext)) {
    if (all(ext %in% .en_format_ext[[fmt]])) return(fmt)
  }
  NULL
}

# The codec to use when REWRITING an existing store. Priority:
#   1. the files already there -- authoritative, because a directory holding two
#      codecs is not a readable dataset (see en_open_dataset);
#   2. the format recorded in the owning manifest (scenario.yml / model.yml /
#      repository.yml / dataset.yml), for a store whose data dir is empty;
#   3. the storage option.
# Nothing here consults the option while files exist, so changing the option
# never mixes codecs inside a store that is already written.
.store_format <- function(data_dir = NULL, manifest = NULL) {
  if (!is.null(data_dir) && dir.exists(data_dir)) {
    ext <- unique(tools::file_ext(list.files(data_dir)))
    # only files decide; an empty store matches every format vacuously (see
    # .en_sniff_format) and must fall through to the manifest instead
    if (length(ext)) {
      fmt <- .en_sniff_format(ext)
      if (!is.null(fmt)) return(fmt)
    }
  }
  if (!is.null(manifest) && file.exists(manifest)) {
    mf <- tryCatch(yaml::read_yaml(manifest), error = function(e) NULL)
    fmt <- tolower(as.character(mf$format %||% ""))
    if (length(fmt) == 1L && nzchar(fmt)) {
      if (fmt %in% c("arrow", "ipc")) fmt <- "feather"
      if (fmt %in% names(.en_format_ext)) return(fmt)
    }
  }
  get_storage_format()
}

en_open_dataset <- function(path, format = NULL, engine = "arrow") {
  # identify format
  ff <- list.files(path)
  ext <- tools::file_ext(ff) |> unique()
  sniffed <- .en_sniff_format(ext)
  if (is.null(format)) {
    if (is.null(sniffed)) {
      stop(
        "Cannot identify format of the dataset\n     ",
        paste0(length(ff), " files or directories, extensions: '"),
        paste(ext, collapse = "', '"), "'"
      )
    }
    format <- sniffed
  } else {
    # A declared format must match what is on disk: reading parquet files as
    # feather fails deep inside arrow with an opaque message, and a directory
    # that mixes codecs cannot be one dataset whatever the caller declares.
    format <- tolower(format)
    if (format %in% c("arrow", "ipc")) format <- "feather"
    if (!format %in% names(.en_format_ext)) {
      stop("Unknown dataset format: '", format, "'.")
    }
    if (length(ext) && !all(ext %in% .en_format_ext[[format]])) {
      stop("Dataset '", path, "' was opened as '", format,
           "' but holds extensions '", paste(ext, collapse = "', '"),
           "'. The store's recorded format and its files disagree.")
    }
  }

  if (engine == "arrow") {
    if (format == "csv") {
      return(arrow::open_csv_dataset(path))
    }
    if (format == "parquet") {
      return(arrow::open_dataset(path))
    }
    if (format %in% c("feather", "arrow", "ipc")) {
      return(arrow::open_dataset(path, format = "ipc"))
    }
  }
  if (format == "RData") {
    # load
    stop("Reading an on-disk dataset in RData format is not implemented.",
         call. = FALSE)
    return(NULL)
  }
}


#' Is object stored in memory?
#'
#' @param object Object, checks
#'
#' @return Logical value, TRUE if object is stored in memory, FALSE if on disk.
#'
#' @export
#'
#' @examples
#' \dontrun{
#' isInMemory(scen_REF)
#' }
isInMemory <- function(object) {
  if (!isS4(object)) {
    has_path <- try({!is.null(object$misc$inMemory)}, silent = TRUE)
    if (inherits(has_path, "try-error")) {
      return(TRUE)
    }
    if (is.character(has_path)) {
      return(!is.null(object$path))
    }
    return(TRUE)
  }
  sts <- slotNames(object)
  if (any(sts %in% "inMemory")) {
    return(object@inMemory)
  } else if (any(sts %in% "misc")) {
    if (!is.null(object@misc$inMemory)) {
      return(object@misc$inMemory)
    }
  }
  return(TRUE)
}

#' Is object stored on disk?
#'
#' The complement of [isInMemory()]. An on-disk object holds its data in an
#' Arrow dataset rather than in its slots, so reading it is a scan rather than a
#' subset -- which is what makes predicate pushdown possible for it and
#' pointless for an in-memory one.
#'
#' @param object Object, checks
#'
#' @return Logical value, TRUE if object is stored on disk, FALSE if in memory.
#'
#' @seealso [isInMemory()]
#' @export
#'
#' @examples
#' \dontrun{
#' isOnDisk(scen_REF)
#' }
isOnDisk <- function(object) {
  !isInMemory(object)
}


getObjPath <- function(obj, path = NULL) {
  if (!isS4(obj)) {
    return(NULL)
  }
  sts <- slotNames(obj)
  if (any(sts %in% "path")) {
    return(obj@path)
  } else if (any(sts %in% "misc")) {
    if (!is.null(obj@misc$path)) {
      return(obj@misc$path)
    }
  }
  return(NULL)
}

setObjPath <- function(obj, path = NULL) {
  if (!isS4(obj)) {
    return(obj)
  }
  sts <- slotNames(obj)
  if (any(sts %in% "path")) {
    obj@path <- path
    return(obj)
  } else if (any(sts %in% "misc")) {
    obj@misc$path <- path
    return(obj)
    # }
  }
  return(obj)
}


get_lazy_data <- function(obj,
                          slot = NULL, element = NULL,
                          InMemory = isInMemory(obj),
                          path = NULL,
                          collect_data = TRUE,
                          default = NULL,
                          optional = FALSE,
                          filter = NULL
                          ) {
  # check if the object is "inMemory"
  if (InMemory) {
    if (is.null(slot)) {
      x <- obj
    } else {
      if (!.hasSlot(obj, slot)) {
        return(NULL)
      }
      x <- slot(obj, slot)
    }
    if (!is.null(element)) x <- x[[element]]
    return(.en_apply_filter(x, filter))
  }
  if (is.null(path)) path <- getObjPath(obj)
  stopifnot(!is.null(path))
  if (!is.null(slot) && !.hasSlot(obj, slot)) {
    return(NULL)
  }
  path <- paste(c(path, slot, element), collapse = "/")
  if (file.exists(path) || dir.exists(path)) path <- normalizePath(path)
  qu <- try(en_open_dataset(path), silent = TRUE)
  if (inherits(qu, "try-error") && identical(slot, "data") && .hasSlot(obj, "misc") &&
      !is.null(obj@misc$param_ref)) {
    # a referenced table: its rows are in the dataset store or a base scenario
    alt <- .param_ref_data_dir(obj)
    if (!is.null(alt)) qu <- try(en_open_dataset(alt), silent = TRUE)
    # a reference to a sample of the table: its rows, wildcards kept
    rf <- obj@misc$param_ref$filter
    if (length(rf) && !inherits(qu, "try-error")) {
      qu <- .en_apply_filter(qu, rf, keep_na = TRUE)
    }
  }
  if (inherits(qu, "try-error")) {
    ff <- list.files(path)
    if (length(ff) == 0) {
      # Distinguish "never written" (an empty slot writes no dataset — normal)
      # from "written but not there" (the folder was moved/renamed): the
      # object's own onDisk bookkeeping records what was saved. Silently
      # returning NULL in the second case made every result of a moved
      # scenario come back as zero rows.
      expected <- tryCatch({
        od <- if (.hasSlot(obj, "misc")) obj@misc$onDisk else NULL
        if (!is.null(slot)) od <- od[[slot]]
        if (!is.null(element)) od <- od[[element]]
        isTRUE(od$dim[1] > 0) || isTRUE(od$length > 0)
      }, error = function(e) FALSE)
      if (expected && !optional) {
        # Classed, so a caller can tell a FAILED READ from an absent
        # variable. Report code that wraps getData() in a tryCatch otherwise
        # has to treat both as "no data", which turns a moved folder into
        # silently empty output. The message is unchanged.
        stop(errorCondition(
          paste0("On-disk data expected but not found: ", path, "\n",
                 "  The scenario/model folder may have been moved or renamed. ",
                 "Re-load it with load_scenario() / load_model() to rebase ",
                 "its paths."),
          class = c("energyRt_ondisk_missing", "energyRt_error"),
          path = path))
      }
      return(NULL)
    }
    stop("Cannot open dataset: ", path, "\n",
        "Files: ", paste(ff, collapse = ", "))
  }
  # Push the predicate into the Arrow query so only matching row groups /
  # batches are read. Filtering after collect() reads the whole dataset first.
  qu <- .en_apply_filter(qu, filter)
  if (collect_data) {
    qu <- collect(qu)
  }
  if (is.null(qu)) {return(default)}
  return(qu)
}

get_lazy_dim_names <- function(obj, slot = NULL, element = NULL,
                               InMemory = isInMemory(obj),
                               path = NULL) {
  # returns dim and names of the object's slot if available
  ll <- list(
    dim = NULL,
    names = NULL
  )
  # check if the object is "inMemory"
  if (InMemory) {
    if (is.null(slot)) {
      x <- obj # slot is not assigned
    } else {
      if (!.hasSlot(obj, slot)) {
        return(ll)
      }
      x <- slot(obj, slot)
    }
    if (!is.null(element)) x <- x[[element]]
    ll$dim <- dim(x)
    ll$names <- colnames(x)
    return(ll)
  }
  # not inMemory object
  if (is.null(path)) path <- getObjPath(obj)
  stopifnot(!is.null(path))

  if (!is.null(slot) && !.hasSlot(obj, slot)) {
    return(ll) # no data
  }
  # One branch for `parameter` and `variable` alike. The `modOut` container used
  # to be handled separately, reading `colnames()` off the list ELEMENT; once
  # those elements became S4 objects that returned NULL, which `findData()`'s
  # value-column filter reads as "no value column" -- silently dropping every
  # variable from `getData()`. Passing the object itself removes the trap.
  if (inherits(obj, "modelData")) {
    ll$dim <- obj@misc$onDisk[[slot]]$dim
    ll$names <- slot(obj, slot) |> colnames()
  } else {
    stop("get_lazy_dim_names: not implemented for object type ", class(obj))
  }
  return(ll)
}



# On-disk directory layout version, written to `<scen>/layout` by
# `save_scenario()` and checked by `load_scenario()`.
#   1  modOut@variables stored as `variables/<v>/`      (data.frames)
#   2  modOut@variables stored as `variables/<v>/data/` (`variable` objects)
#   3  solve artifacts + the solution store live per run under
#      `runs/[<variant>/]<solve>/{run.yml, solver/, modOut/}`; the scenario
#      carries a `scenario.yml` manifest (default_variant, active run).
#      Layout 2 is still readable; `save_scenario()` writes only 3.
.SCENARIO_LAYOUT <- 3L

.save_slots <- list(
  weather = c("weather"),
  demand = c("demand"),
  repository = c("data"),
  model = c("data"),
  parameter = c("data"),
  # Without this entry `set_ondisk_slots()` finds no match for a `variable`,
  # `@misc$onDisk` is never recorded, nothing is written, and `save_scenario()`
  # reports success having stored no results at all.
  variable = c("data"),
  modInp = c("parameters"),
  modOut = c("variables"),
  scenario = c("model", "modInp", "modOut")
)

set_ondisk_slots <- function(obj) {
  # obj - object to be marked
  for (o in names(.save_slots)) {
    if (inherits(obj, o)) {
      if (.hasSlot(obj, "misc")) {
        obj@misc$onDisk <- list()
        for (s in .save_slots[[o]]) {
          obj@misc$onDisk[[s]] <- list()
          if (inherits(slot(obj, s), "list")) {
            for (i in names(slot(obj, s))) {
              obj@misc$onDisk[[s]][[i]] <- list()
              obj@misc$onDisk[[s]][[i]]$class <- class(slot(obj, s)[[i]])
              obj@misc$onDisk[[s]][[i]]$dim <- dim(slot(obj, s)[[i]])
              obj@misc$onDisk[[s]][[i]]$length <- length(slot(obj, s)[[i]])
            }
          } else {
            obj@misc$onDisk[[s]] <- list()
            obj@misc$onDisk[[s]]$class <- class(slot(obj, s))
            obj@misc$onDisk[[s]]$dim <- dim(slot(obj, s))
            obj@misc$onDisk[[s]]$length <- length(slot(obj, s))
          }
        }
      } else {
        stop("Object has no slot 'misc'")
      }
    }
  }
  return(obj)
}

# Refresh a parameter's `@misc$onDisk$data` stamp after its STORE was rewritten
# in place. `obj2disk()` records the stamp through `set_ondisk_slots()` on its
# way past, but the write-back paths go straight to `data2disk()`
# (`.interp_write_param()`, `.fold_write_back()`), and those passes ADD rows --
# the default-value expansion, the year-slice filter, the fold. Without this the
# stamp keeps the count from whenever the parameter last went through
# `obj2disk()`, and every reader of it is then wrong in the same direction:
# `model_size()` under-reports (measured 151 rows against 320 on `tm_weather`),
# `.param_nrow()` mis-sizes a dataset entry, `save_scenario()` can judge a grown
# table too small to persist, and `getData()` can read one as empty.
#
# The fields are exactly the three `set_ondisk_slots()` writes, so a restamped
# parameter is indistinguishable from a freshly saved one. Taken from the table
# WRITTEN, never from `@data`, which the caller resets to an empty frame.
.param_restamp <- function(p, data) {
  if (!.hasSlot(p, "misc")) return(p)
  p@misc$onDisk$data$class <- class(data)
  p@misc$onDisk$data$dim <- dim(data)
  p@misc$onDisk$data$length <- length(data)
  p
}

get_ondisk_slots <- function(obj) {
  if (!isS4(obj)) {
    return(NULL)
  }
  if (!.hasSlot(obj, "misc")) {
    return(NULL)
  }
  return(names(obj@misc$onDisk))
}

mark_ondisk <- function(obj) {
  sts <- slotNames(obj)
  if (any(sts %in% "inMemory")) {
    obj@inMemory <- FALSE
    return(obj)
  } else if (any(sts %in% "misc")) {
    obj@misc$inMemory <- FALSE
    return(obj)
  }
  return(obj)
}

mark_inMemory <- function(obj) {
  sts <- slotNames(obj)
  if (any(sts %in% "inMemory")) {
    obj@inMemory <- TRUE
    return(obj)
  } else if (any(sts %in% "misc")) {
    obj@misc$inMemory <- TRUE
    return(obj)
  }
  return(obj)
}


#' Load scenario (in progress)
#'
#' @description
#' `load_scenario()` reads one saved scenario from disk and returns it. The
#' scenario is given by its registered name or by the path of its folder,
#' which may lie outside the project, and `model =` opens it with another
#' model. Every call reads the disk. [getScenario()] is the name-first
#' companion inside a project: it keeps the object for the session, reloads it
#' when the scenario was saved again, and activates a run with `run =`.
#'
#' @section Slots stay on disk:
#' A loaded scenario keeps its data-frame slots in the Arrow store rather than
#' in memory, so reading one directly — `obj@demand`, `obj@capacity` — returns
#' an **empty frame** rather than the data, and `isInMemory()` is `FALSE`.
#' [getData()] goes through the lazy store and is unaffected, so it is the
#' route to use; `findData()` and [get_variable()] likewise. This bites report
#' and plotting code written against an in-memory model, where the symptom is
#' an empty table rather than an error.
#'
#' @param path character. The registered name of a scenario, or the path of a
#'   scenario directory written by `save_scenario()`.
#' @param name character. With `env`, the name to assign the loaded scenario
#' under. By default, the name is taken from the loaded scenario object; when `env`
#' already holds a scenario of that name loaded from another folder, the new
#' one is kept beside it under a numbered key (`REF_2`), with a message.
#' @param env `NULL` (default), or an environment to assign the loaded
#'   scenario into as well. For `load_scenarios()`: the environment to assign
#'   the scenarios into, or `NULL` (default) to return them as a named list.
#' @param overwrite logical. With `env`, overwrite a scenario of the same name
#'   already there.
#' @param ignore_errors logical. Ignore load errors and continue execution.
#' This option is useful when some data is missing or corrupted.
#' @param verbose logical. Print messages.
#' @param model `NULL` (default) or the model to open the scenario with: a
#'   model object, the name of a model in the model store (`"name"`, or
#'   `"name@hash8"` for one version), or a model store directory, as
#'   [load_model()] takes them. It replaces the recorded model in the returned
#'   object -- the referenced one, which is then not looked up, or the
#'   embedded copy -- and nothing on disk is changed. One message names both
#'   models when their identity differs. [relink_scenario()] rewrites the
#'   saved reference instead.
#' @param project character, the name of a project next to the open one (see
#'   [list_projects()]) to take a scenario named in `path` from. The same as
#'   `"project::scenario"`.
#'
#' @return `load_scenario()`: the scenario; invisibly when `env` is given.
#'   `FALSE`, invisibly, when the load failed and `ignore_errors = TRUE`.
#' @seealso [getScenario()]; [relink_scenario()] to repair the model
#'   reference of a saved scenario, [check_scenario_models()] to list the
#'   references that no longer resolve.
#' @export
#'
#' @examples
#' \dontrun{
#' scen <- load_scenario("REF")
#' scen <- load_scenario("scenarios/REF")
#'
#' # the model it references is gone from the store: open it with another
#' scen <- load_scenario("scenarios/REF", model = "REF_MODEL")
#' }
load_scenario <- function(
    path,
    name = NULL,
    env = NULL,
    overwrite = FALSE,
    ignore_errors = FALSE,
    verbose = isVerbose(),
    model = NULL,
    project = NULL) {
  # The level decides this call's own lines only: the advisories a load can
  # raise (a deletion mark, a model override) follow the session's level.
  verbose <- .verbose_level(verbose) >= 1
  # A `path` that is not an existing file/directory is resolved as a
  # scenario NAME: registry first, then a scan of the scenarios store
  # (see .scenario_resolve). `project::name`, or `project =`, reads the
  # registry and the store of a project next to the open one.
  by_name <- !file.exists(path) && !dir.exists(path)
  if (!is.null(project) && !by_name) {
    stop("`project` goes with a scenario name; '", path, "' is a path.",
         call. = FALSE)
  }
  if (by_name) {
    resolved <- if (!grepl("[\\/]", path)) {
      sp <- .project_spec(path, project)
      found <- .scenario_resolve(sp$name, root = sp$root)
      if (is.null(found) && !is.null(sp$root)) {
        stop("Scenario '", sp$name, "' was not found in project '",
             sp$project, "' ('", sp$root, "').", call. = FALSE)
      }
      found
    } else {
      NULL
    }
    if (is.null(resolved)) {
      msg <- paste0(
        "'", path, "' is neither an existing scenario directory nor a ",
        "registered scenario name.\n",
        "  Run refresh_registry() to rescan the scenarios store ('",
        get_scenarios_path(), "'), or pass the folder path.")
      if (!ignore_errors) stop(msg)
      if (verbose) message(msg)
      return(invisible(FALSE))
    }
    path <- resolved
  }
  # Anchor the path absolutely before anything is derived from it. The on-disk
  # slot paths are rebased onto `scen_root` below, so a relative path here is
  # kept verbatim and every later read breaks the moment the working directory
  # changes -- as it does inside rmarkdown::render().
  path <- normalizePath(path, winslash = "/", mustWork = FALSE)
  .t0 <- .act("Loading scenario", .path_block(path, "scenario"),
              verbose = verbose)
  finf <- file.info(path)
  if (finf$isdir) {
    .mark_notice("scenario", path, basename(path))
    # Layout check before anything is read. An older directory stores each
    # variable's data one level up from where this version looks for it, and
    # that reads as "no data" rather than as an error -- so refuse it outright.
    lay <- fp(path, "layout")
    ver <- if (file.exists(lay)) {
      suppressWarnings(as.integer(readLines(lay, warn = FALSE)[1]))
    } else {
      1L
    }
    if (is.na(ver) || !(ver %in% c(2L, 3L))) {
      msg <- paste0(
        "Scenario directory '", path, "' uses on-disk layout ",
        if (is.na(ver)) "?" else ver, ", this version of energyRt reads ",
        "layouts 2 and 3.\n",
        "  Layout 2 moved each variable's data from `variables/<name>/` to ",
        "`variables/<name>/data/` when `modOut@variables` became a list of ",
        "`variable` objects.\n",
        "  Re-run and re-save the scenario with this version."
      )
      if (!ignore_errors) stop(msg)
      if (verbose) message(msg)
      return(invisible(FALSE))
    }
    if (ver == 2L && verbose) {
      message(
        "Scenario '", basename(path), "' uses on-disk layout 2; it loads ",
        "fine. Run upgrade_scenario_layout('", path, "') to migrate it to ",
        "layout 3 (per-run folders with provenance under runs/)."
      )
    }
    scen_root <- path # the directory actually being loaded (for path rebase)
    path <- .scen_file_find(path)
    if (!file.exists(path)) {
      msg <- paste0("Scenario file '", path, "' has not been found.")
      if (!ignore_errors) stop(msg)
      if (verbose) message(msg)
      return(invisible(FALSE))
    }
  } else {
    scen_root <- dirname(path)
  }
  scen_obj <- .scen_file_read(path)
  if (is.null(scen_obj)) {
    msg <- paste0("Scenario file '", path, "' could not be read.")
    if (!ignore_errors) stop(msg)
    if (verbose) message(msg)
    return(invisible(FALSE))
  }
  if (!inherits(scen_obj, "scenario")) {
    msg <- paste0(path, " must contain a 'scenario' object; actual class: ",
                  class(scen_obj)[1])
    if (!ignore_errors) stop(msg)
    if (verbose) message(msg)
    return(invisible(FALSE))
  }

  # migrate modInp objects saved before the 2026-08 slot cleanup
  # (set -> sets; gams.equation/costs.equation -> user_constraints/user_costs)
  scen_obj@modInp <- .upgrade_modInp(scen_obj@modInp)

  # Rebase every stored path onto the folder actually loaded: the saved
  # object recorded save-time paths (relative to the then-working directory),
  # which break when the folder is moved or getwd() differs. Deterministic
  # reconstruction, so nothing depends on the stored strings.
  scen_obj <- tryCatch(
    .scenario_rebase_paths(scen_obj, scen_root),
    error = function(e) {
      warning("Could not rebase the scenario's on-disk paths (",
              conditionMessage(e), ")", call. = FALSE)
      scen_obj
    })
  # parameter tables referenced into the dataset store: resolved at path level
  resolved <- .resolve_param_refs(scen_obj, ignore_errors = ignore_errors,
                                  verbose = verbose)
  if (isFALSE(resolved)) return(invisible(FALSE))
  scen_obj <- resolved

  # restore the sourceCode blocks dropped at save time (identical to the
  # package templates then; refilled from the CURRENT package — a re-solve
  # uses current code, and the run's actual script is preserved in its run
  # directory). User-overridden blocks were saved verbatim and stay.
  dk <- scen_obj@misc$sourceCode_default
  if (length(dk)) {
    for (k in dk) {
      if (is.null(scen_obj@settings@sourceCode[[k]])) {
        scen_obj@settings@sourceCode[[k]] <- .modelCode[[k]]
      }
    }
  }

  # resolve a model reference (scenario saved with embed_model ref)
  ref <- scen_obj@model@misc$model_ref
  # a model given by the caller is attached in place of the recorded one, so
  # the reference is not resolved and the embedded copy is not rehydrated
  model_given <- !is.null(model)
  if (model_given) {
    scen_obj <- .scenario_attach_model(scen_obj, model)
  } else if (!is.null(ref)) {
    mod <- tryCatch(
      load_model(ref$name, hash = ref$hash, verbose = FALSE),
      error = function(e) NULL)
    # the recorded path is relative to a project: the open one, then the one
    # the scenario itself lives in, when it was loaded from another project
    roots <- unique(c(dirname(get_registry_file()),
                      dirname(dirname(scen_root))))
    for (rt in if (is.null(ref$path)) character() else roots) {
      if (!is.null(mod)) break
      cand <- fp(rt, ref$path)
      # accept the recorded path only when it still holds the recorded
      # VERSION (as its current payload or a sealed version) -- an
      # in-place-updated entry falls through to the warning
      if (!is.null(.store_payload_dir(cand, .entry_manifest("model", cand),
                                      "mod.RData", ref$hash))) {
        mod <- tryCatch(load_model(ref$name, hash = ref$hash, path = cand,
                                   verbose = FALSE),
                        error = function(e) NULL)
      }
    }
    if (is.null(mod)) {
      # exact version gone (entry updated in place): resolve by NAME, warn
      cur <- tryCatch(.model_store_resolve(ref$name, NULL),
                      error = function(e) NULL)
      if (!is.null(cur)) {
        cur_h <- tryCatch(yaml::read_yaml(fp(cur, "model.yml"))$hash,
                          error = function(e) "")
        mod <- tryCatch(load_model(ref$name, path = cur, verbose = FALSE),
                        error = function(e) NULL)
        if (!is.null(mod)) {
          warning("Scenario '", scen_obj@name, "' references model '",
                  ref$name, "' @", substr(ref$hash %||% "", 1, 8),
                  "; the store now holds @", substr(cur_h %||% "", 1, 8),
                  " — loading the current version. Results may not ",
                  "reproduce; relink_scenario() or re-saving the scenario ",
                  "adopts it, or seal_model() the inputs of finished work.",
                  call. = FALSE)
        }
      }
    }
    if (is.null(mod)) {
      msg <- paste0(
        "Scenario '", scen_obj@name, "' references model '", ref$name, "@",
        substr(ref$hash %||% "", 1, 8), "' which is not in the registry or ",
        "the model store ('", get_models_path(), "').\n",
        "  Run refresh_registry() to rescan; load_scenario(model = ) opens ",
        "the scenario with a chosen model, and relink_scenario() repairs ",
        "the saved reference (check_scenario_models() lists the candidates)."
      )
      if (!ignore_errors) stop(msg)
      if (verbose) message(msg)
      return(invisible(FALSE))
    }
    # the scenario's own repositories, saved with it, are added back
    for (r in scen_obj@model@data) {
      if (is(r, "repository")) mod <- add(mod, r, overwrite = TRUE)
    }
    scen_obj@model <- mod
    if (verbose) .say2("Model '", ref$name, "' resolved from the model store")
  }

  # resolve dataset references: the geoscale map on @settings, and — for an
  # embedded model — its geoscale and its repositories' big tables (a
  # referenced model already resolved its own datasets in load_model())
  resolve_ds <- function() {
    scen_obj@settings <<- .resolve_dataset_refs(scen_obj@settings,
                                                verbose = verbose)
    if (!model_given && is.null(ref) && is(scen_obj@model, "model")) {
      scen_obj@model@config <<- .resolve_dataset_refs(scen_obj@model@config,
                                                      verbose = verbose)
      for (rp in names(scen_obj@model@data)) {
        repo <- scen_obj@model@data[[rp]]
        if (!is(repo, "repository")) next
        for (ob in names(repo@data)) {
          o <- repo@data[[ob]]
          if (isS4(o) && .hasSlot(o, "misc")) {
            repo@data[[ob]] <- .resolve_dataset_refs(o, verbose = verbose)
          }
        }
        scen_obj@model@data[[rp]] <<- repo
      }
    }
    TRUE
  }
  ds_ok <- tryCatch(resolve_ds(), error = function(e) e)
  if (inherits(ds_ok, "error")) {
    if (!ignore_errors) stop(ds_ok)
    if (verbose) message(conditionMessage(ds_ok))
    return(invisible(FALSE))
  }

  # scen.RData holds the BASE problem; the manifest's `default:` run names
  # what should be ACTIVE. When that is a variant run, activate it — the
  # loaded object then matches what was last saved, exactly as before the
  # problem.RData retirement.
  # A run added to a scenario with sealed inputs is recorded in the manifest
  # only (the file is not rewritten): activated the same way.
  def <- tryCatch(.scenario_default_run(scen_obj), error = function(e) NULL)
  other_run <- !is.null(def) && (
    (nzchar(def$variant %||% "") &&
       !identical(def$variant, .run_variant(scen_obj))) ||
    (!nzchar(def$variant %||% "") && !nzchar(.run_variant(scen_obj)) &&
       !identical(def$solve, scen_obj@misc$run %||% "")))
  if (other_run) {
    scen_act <- tryCatch(
      read_solution(scen_obj, run = .run_id(def$variant, def$solve),
                    verbose = FALSE),
      error = function(e) {
        if (verbose) {
          message("Could not activate the default run '",
                  .run_id(def$variant, def$solve), "': ",
                  conditionMessage(e))
        }
        NULL
      })
    if (!is.null(scen_act)) scen_obj <- scen_act
  }
  .name_free <- is.null(name)        # the caller did not choose the key
  if (is.null(name)) name <- scen_obj@name
  .loaded <- function() {
    run <- scen_obj@misc$run %||% ""
    .say_done(paste0("Scenario '", scen_obj@name, "'"), "loaded",
              t0 = .t0, verbose = verbose,
              note = c(.mode_note(scen_obj),
                       if (nzchar(run)) paste0("run ", run)))
  }
  if (is.null(env)) {
    .loaded()
    return(scen_obj)
  }
  # Two scenarios may share a name -- a label, not an identity -- while the
  # bank holds one object per key. A scenario from ANOTHER folder than the one
  # already under its name is kept beside it under a numbered key; `name = `
  # chooses the key outright.
  if (.name_free && !overwrite && exists(name, envir = env, inherits = FALSE)) {
    held <- get(name, envir = env, inherits = FALSE)
    norm <- function(p) {
      gsub("[\\/]+", "/", normalizePath(p, winslash = "/", mustWork = FALSE))
    }
    if (is(held, "scenario") && !identical(norm(held@path), norm(scen_root))) {
      k <- 2L
      while (exists(paste0(name, "_", k), envir = env, inherits = FALSE)) {
        k <- k + 1L
      }
      key <- paste0(name, "_", k)
      .say("Scenario '", name, "' from ", scen_root, " is kept as '", key,
           "': '", name, "' is the one loaded from ", held@path,
           ". `name = ` chooses the key.")
      name <- key
    }
  }
  if (exists(name, envir = env) & !overwrite) {
    msg <- paste0(
      "Scenario '", name,
      "' already exists in 'env' environment. \n",
      "Use 'overwrite = TRUE' or different name"
    )
    if (!ignore_errors) stop(msg)
    if (verbose) message(msg)
    return(invisible(FALSE))
  }
  if (!exists(name, envir = env) | overwrite) {
    assign(name, scen_obj, envir = env)
    .loaded()
    if (verbose) .say("Kept in env as '", name, "'.")
    return(invisible(scen_obj))
  }
  return(invisible(FALSE))
}

#' Load several registered scenarios at once
#'
#' @description
#' The batch companion of [load_scenario()]: resolves scenario NAMES through
#' the project registry (all registered scenarios by default) and loads each
#' as a thin on-disk scenario object. The result — a named list, or a filled
#' environment — feeds [getData()] directly:
#' `getData(load_scenarios(), name = "vTechOut", merge = TRUE)`.
#'
#' A registered scenario whose folder is gone is skipped with a warning
#' (run [refresh_registry()] to drop the stale row).
#'
#' @param names character, scenario names to load; `NULL` (default) = every
#'   scenario in the registry.
#' @param run character, optional run id to activate in each loaded scenario
#'   via [read_solution()] (scenarios without that run keep their default,
#'   with a warning).
#' @param verbose logical.
#' @return `load_scenarios()`: a named list of scenarios, or (with `env=`)
#'   the loaded names, invisibly.
#' @rdname load_scenario
#' @export
load_scenarios <- function(names = NULL, run = NULL, env = NULL,
                           verbose = isVerbose()) {
  if (is.null(names)) {
    reg <- .registry_open()
    names <- find_in_registry(reg, type = "scenario")$name
  }
  stopifnot(is.character(names))
  out <- list()
  for (nm in names) {
    sc <- tryCatch(
      load_scenario(nm, env = NULL, verbose = verbose),
      error = function(e) {
        warning("Scenario '", nm, "' could not be loaded: ",
                conditionMessage(e), call. = FALSE)
        NULL
      })
    if (is.null(sc)) next
    if (!is.null(run)) {
      sc <- tryCatch(read_solution(sc, run = run, verbose = FALSE),
                     error = function(e) {
                       warning("Scenario '", nm, "' has no run '", run,
                               "'; keeping its default solution.",
                               call. = FALSE)
                       sc
                     })
    }
    out[[nm]] <- sc
  }
  if (is.null(env)) return(out)
  for (nm in names(out)) assign(nm, out[[nm]], envir = env)
  invisible(names(out))
}

## - DRAFTS -------------------------------------------------------####

#' Loads objects from disk to memory
#'
#' @param object Object of S4 class, saved on disk (scenario, model, etc.)
#' @param verbose If TRUE, prints messages
#'
#' @return Object of the same S4 class as input object, with
#' all of the slots loaded in memory.
#' @export
#'
#' @examples
#' \dontrun{
#' obj2mem(scen_ondisk)
#' }
obj2mem <- function(object, verbose = isVerbose()) {
  if (!isS4(object)) {
    stop("Object must be of S4 class, actual class: ", class(object))
  }
  # The slots that can hold a table or a pointer to one are a property of the
  # class (`.save_slots`), not of the bookkeeping a particular writer left in
  # `@misc$onDisk`: an on-disk interpolation records none.
  cls <- names(.save_slots)[vapply(names(.save_slots),
                                   function(o) inherits(object, o), logical(1))]
  sls <- intersect(unique(unlist(.save_slots[cls])), slotNames(object))
  on_disk <- isOnDisk(object)
  obj_pth <- getObjPath(object)
  # one table of an on-disk object, or NULL when it holds none there
  read_tbl <- function(s, i = NULL) {
    if (!on_disk || is.null(obj_pth)) return(NULL)
    if (isTRUE(verbose)) .cat2(paste(c(obj_pth, s, i), collapse = "/"), "\n")
    d <- get_lazy_data(object, slot = s, element = i, InMemory = FALSE)
    if (is.null(d) || !inherits(d, "data.frame")) return(NULL)
    if (inherits(object, c("parameter", "variable")) && nrow(d) > 0) {
      d <- force_cols_classes(d)
    }
    # A dictionary column collects as a factor; the in-memory contract is
    # character -- the mirror of data2disk()'s encode.
    as.data.table(en_factors_to_characters(d))
  }
  for (s in sls) {
    x <- slot(object, s)
    if (isS4(x)) {
      slot(object, s) <- obj2mem(x, verbose = verbose)
    } else if (is.list(x) && !is.data.frame(x)) {
      nms <- names(x)
      p <- if (length(nms) > 1L && isTRUE(verbose)) {
        .progressor(along = nms)
      }
      # a container in memory can still hold members that are not
      for (i in nms) {
        .prg_tick(p, i)
        if (isS4(x[[i]])) {
          x[[i]] <- obj2mem(x[[i]], verbose = verbose)
        } else {
          d <- read_tbl(s, i)
          if (!is.null(d)) x[[i]] <- d
        }
      }
      slot(object, s) <- x
    } else {
      d <- read_tbl(s)
      if (!is.null(d)) slot(object, s) <- d
    }
  }
  if (methods::is(object, "modOut")) {
    du <- .mo_duals(object)
    if (length(du$variables) + length(du$constraints)) {
      for (k in .DUAL_KINDS) {
        du[[k]] <- lapply(du[[k]], obj2mem, verbose = verbose)
      }
      object@duals <- du
    }
  }
  if (.hasSlot(object, "misc")) object@misc$onDisk <- NULL
  object <- mark_inMemory(object)
  invisible(object)
}





# ---------------------------------------------------------------------------
# (was R/arrow_filter.R, merged 2026-09-21)
# ---------------------------------------------------------------------------

# Predicate pushdown for on-disk data ------------------------------------------
#
# A filter is a named list mapping a column to the values to keep, e.g.
# `list(timeslice = c("d001_h00", "d001_h01"), region = c("ES111", "PT111"))`.
# Applied to an Arrow query it restricts what is read from disk; applied to a
# data frame it subsets in memory, so both branches of `get_lazy_data()` return
# the same rows.
#
# Columns named in the filter that the data does not have are ignored: a filter
# is a restriction on the dimensions a dataset happens to carry, and requiring
# every dataset to carry every dimension would make it unusable as a default.

# Apply a named-list filter to an Arrow query or a data frame.
.en_apply_filter <- function(x, filter, keep_na = FALSE) {
  if (is.null(x) || is.null(filter) || !length(filter)) return(x)
  if (!is.list(filter) || is.null(names(filter)) || any(!nzchar(names(filter)))) {
    stop("`filter` must be a named list of column = allowed values",
         call. = FALSE)
  }
  cols <- .en_filter_cols(x)
  if (is.null(cols)) return(x)
  for (nm in names(filter)) {
    vals <- filter[[nm]]
    if (!nm %in% cols || is.null(vals) || !length(vals)) next
    x <- if (inherits(x, "data.frame")) {
      keep <- as.character(x[[nm]]) %in% as.character(vals)
      if (keep_na) keep <- keep | is.na(x[[nm]])
      x[keep, , drop = FALSE]
    } else {
      # `filter()` on an arrow_dplyr_query is lazy; the restriction reaches the
      # scanner and limits what is read.
      if (keep_na) {
        dplyr::filter(x, is.na(!!rlang::sym(nm)) | !!rlang::sym(nm) %in% !!as.character(vals))
      } else {
        dplyr::filter(x, !!rlang::sym(nm) %in% !!as.character(vals))
      }
    }
  }
  x
}

# Column names of an Arrow query, Dataset or data frame; NULL when unknown.
.en_filter_cols <- function(x) {
  if (inherits(x, "data.frame")) return(names(x))
  out <- tryCatch(names(x), error = function(e) NULL)
  if (is.null(out)) out <- tryCatch(x$schema$names, error = function(e) NULL)
  out
}

#' Warn when the saved scenario file carries data it should reference
#'
#' `scen.RData` is meant to hold the scenario's settings and the bookkeeping
#' of its stores; tables live in the stores. A file larger than the
#' `energyRt.scen_file_mb_limit` option means tables were written into it:
#' the warning names the largest slots.
#' @keywords internal
#' @noRd
.check_scen_file_size <- function(object, path) {
  lim <- suppressWarnings(as.numeric(options::opt("scen_file_mb_limit")))
  if (is.na(lim) || !is.finite(lim)) return(invisible(NULL))
  mb <- file.size(path) / 2^20
  if (is.na(mb) || mb <= lim) return(invisible(NULL))
  sz <- function(x) as.numeric(utils::object.size(x)) / 2^20
  parts <- c(model = sz(object@model@data), modInp = sz(object@modInp@parameters),
             modOut = sz(object@modOut), settings = sz(object@settings))
  parts <- sort(parts, decreasing = TRUE)
  warning(sprintf(paste("The saved scenario %s is %.0f MB (limit %.0f MB,",
                        "option energyRt.scen_file_mb_limit): tables that",
                        "belong in the stores are in it. In memory: %s."),
                  path, mb, lim,
                  paste(sprintf("%s %.0f MB", names(parts), parts), collapse = ", ")),
          call. = FALSE)
  invisible(NULL)
}

