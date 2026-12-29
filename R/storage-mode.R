# Where a scenario keeps its tables ############################################
#
# A scenario is in one of two modes, and the mode is a property of the object
# (`isInMemory()` / `isOnDisk()`):
#
#   in memory  every table is in the object; nothing is on disk until
#              save_scenario() writes a copy
#   on disk    the large tables are in the scenario folder and the object holds
#              pointers; every stage records what it did, so the folder can be
#              loaded after any of them
#
# The mode is chosen when the scenario is interpolated (`ondisk =`, default the
# `ondisk` option) and no stage changes it. These two verbs do.

#' Move a scenario between memory and disk
#'
#' @description
#' A scenario keeps its tables either in memory or on disk ([isInMemory()]).
#' `to_disk()` writes the tables to the scenario folder and returns the
#' scenario holding pointers to them; `to_memory()` reads them back and
#' returns the scenario holding the tables. Saving ([save_scenario()]) and
#' loading ([load_scenario()]) do not change the mode: a loaded scenario is on
#' disk.
#'
#' @param object a scenario.
#' @param path character, the scenario folder; the scenario's own by default.
#' @param verbose logical or level, see [isVerbose()].
#'
#' @return the scenario.
#' @seealso [save_scenario()], [load_scenario()], [isInMemory()]
#' @family scenario storage
#' @rdname to_disk
#' @export
#' @examples
#' \dontrun{
#' scen <- to_disk(scen)     # tables in the scenario folder, memory released
#' isOnDisk(scen)
#' scen <- to_memory(scen)   # tables back in the object
#' }
to_disk <- function(object, path = NULL, verbose = isVerbose()) {
  stopifnot(is(object, "scenario"))
  verbose <- .verbose_publish(verbose)
  if (is.null(path)) path <- object@path
  if (!length(path) || !nzchar(path)) {
    stop("The scenario has no folder: give `path`.", call. = FALSE)
  }
  t0 <- .act("Moving scenario '", object@name, "' to disk",
             .path_block(path, "scenario"))
  object <- save_scenario(object, path = path, verbose = FALSE, thin = TRUE)
  object <- mark_ondisk(object)
  .say_done(paste0("Scenario '", object@name, "'"), "is on disk", t0 = t0)
  object
}

#' @rdname to_disk
#' @export
to_memory <- function(object, verbose = isVerbose()) {
  stopifnot(is(object, "scenario"))
  verbose <- .verbose_publish(verbose)
  t0 <- .act("Reading scenario '", object@name, "' into memory")
  object <- obj2mem(object, verbose = verbose)
  .say_done(paste0("Scenario '", object@name, "'"), "is in memory", t0 = t0,
            note = format(utils::object.size(object), units = "auto"))
  object
}

# The mode of a new scenario ##################################################

# RAM the system can hand out now, in bytes; NA when it cannot be read.
#' @noRd
.avail_ram <- function() {
  if (!requireNamespace("ps", quietly = TRUE)) return(NA_real_)
  m <- tryCatch(ps::ps_system_memory(), error = function(e) NULL)
  a <- as.numeric(m[["avail"]] %||% NA_real_)
  if (length(a) != 1L) NA_real_ else a
}

# The memory an interpolated scenario of `object` is expected to take, in
# bytes. An estimate made before the build: the model as it stands (its
# tables on disk counted at four times their compressed size), spread over
# the milestone years, and doubled for the working copies of the build.
#' @noRd
.scenario_ram_estimate <- function(object) {
  if (!is(object, "model")) return(NA_real_)
  b <- as.numeric(utils::object.size(object))
  p <- getObjPath(object)
  if (!isInMemory(object) && length(p) && nzchar(p) && dir.exists(p)) {
    b <- b + 4 * as.numeric(tryCatch(dir_size(p), error = function(e) 0))
  }
  n <- tryCatch(NROW(object@config@horizon@intervals), error = function(e) 1L)
  b * max(1L, n) * 2
}

# What `ondisk = "auto"` allows in memory, in bytes.
#' @noRd
.ondisk_ram_limit <- function(avail = .avail_ram()) {
  x <- suppressWarnings(as.numeric(options::opt("ondisk_ram", env = "energyRt")))
  if (length(x) != 1L || is.na(x) || x <= 0) {
    stop("`energyRt.ondisk_ram` is a share of the available RAM (up to 1) ",
         "or gigabytes (above 1).", call. = FALSE)
  }
  if (x > 1) x * 2^30 else x * avail
}

# `ondisk` of interpolate_model() as a logical, and why. NULL falls back on the
# `ondisk` option; "auto" compares the estimate with the allowance, and keeps
# the allowance and the memory in use now for the checks made while the
# scenario is built (`.build_guard()`) and afterwards (`.mem_guard()`).
#' @noRd
.resolve_ondisk <- function(ondisk, object) {
  x <- .as_ondisk(ondisk) %||%
    .as_ondisk(options::opt("ondisk", env = "energyRt")) %||% "auto"
  if (!identical(x, "auto")) {
    return(list(ondisk = isTRUE(x), why = NULL, auto = FALSE))
  }
  est <- .scenario_ram_estimate(object)
  lim <- .ondisk_ram_limit()
  if (is.na(lim)) return(list(ondisk = FALSE, why = NULL, auto = FALSE))
  gb <- function(v) sprintf("%.1f GB", v / 2^30)
  list(ondisk = !is.na(est) && est > lim,
       why = if (!is.na(est)) {
         paste0("auto: estimated ", gb(est), ", ", gb(lim), " allowed")
       },
       auto = TRUE, limit = lim, estimate = est, base = .mem_used())
}

# Memory R holds now, in bytes; NA when it cannot be read.
#' @noRd
.mem_used <- function() {
  m <- tryCatch(.en_mem()$mem_mb, error = function(e) NA_real_)
  as.numeric(m) * 2^20
}

# During the build of a scenario started in memory under `ondisk = "auto"`:
# when the build has grown past the allowance, the tables built so far are
# written to the scenario's store and the scenario continues on disk. Returns
# the switched scenario, or NULL to carry on as it is. A folder that already
# exists is not taken over without `overwrite`.
#' @noRd
.build_guard <- function(scen, od, overwrite = FALSE) {
  if (!isTRUE(od$auto) || !isInMemory(scen)) return(NULL)
  grown <- .mem_used() - od$base
  if (is.na(grown) || grown <= od$limit) return(NULL)
  gb <- function(v) sprintf("%.1f GB", v / 2^30)
  if (dir.exists(scen@path)) {
    if (!isTRUE(overwrite)) {
      .say("interpolate_model(): the build has taken ", gb(grown),
           " of memory, over the ", gb(od$limit), " allowed, and stays in ",
           "memory because '", .show_path(scen@path),
           "' exists; overwrite = TRUE lets ",
           "it continue on disk.")
      return(NULL)
    }
    .replace_scenario_folder(scen@path, scen@name)
  }
  .say("interpolate_model(): the build has taken ", gb(grown),
       " of memory, over the ", gb(od$limit), " allowed (ondisk = \"auto\"); ",
       "continuing on disk at ", .show_path(scen@path))
  mi_path <- file.path(scen@path, "modInp")
  dir.create(mi_path, recursive = TRUE, showWarnings = FALSE)
  sets <- .dict_sets(scen@modInp)
  P <- scen@modInp@parameters
  for (nm in names(P)) {
    if (NROW(P[[nm]]@data) > 0L) {
      P[[nm]] <- obj2disk(P[[nm]], path = fp(mi_path, "parameters", nm),
                          sets = sets)
    }
  }
  scen@modInp@parameters <- P
  scen@modInp <- mark_ondisk(setObjPath(scen@modInp, mi_path))
  mark_ondisk(scen)
}

# After the build, at the start of a write and the end of a read: a scenario
# that `ondisk = "auto"` left in memory moves to disk once it has outgrown
# the allowance it was built under.
#' @noRd
.mem_guard <- function(scen) {
  lim <- scen@misc$ondisk_auto
  if (!is(scen, "scenario") || !is.numeric(lim) || length(lim) != 1L ||
      is.na(lim) || !isInMemory(scen)) {
    return(scen)
  }
  if (!length(scen@path) || !nzchar(scen@path)) return(scen)
  size <- as.numeric(utils::object.size(scen))
  if (size <= lim) return(scen)
  gb <- function(v) sprintf("%.1f GB", v / 2^30)
  .say("Scenario '", scen@name, "' takes ", gb(size), " of memory, over the ",
       gb(lim), " allowed (ondisk = \"auto\"); moving it to disk at ",
       .show_path(scen@path))
  tryCatch(to_disk(scen, verbose = FALSE), error = function(e) {
    warning("Scenario '", scen@name, "' could not be moved to disk (",
            conditionMessage(e), ") and stays in memory.", call. = FALSE)
    scen
  })
}

# The record of an on-disk scenario ###########################################

# A scenario on disk is recorded by the stage that changed it -- the scenario
# file, the manifest and the registry row -- so its folder can be loaded after
# any stage. A scenario in memory is left alone.
#
# `full = TRUE` is the record interpolation writes: everything save_scenario()
# does. A later stage changes no input, so its record is the light one --
# see `.record_stage()`.
#' @noRd
.persist_stage <- function(scen, full = FALSE) {
  if (!is(scen, "scenario") || isInMemory(scen)) return(scen)
  if (!length(scen@path) || !nzchar(scen@path)) return(scen)
  tryCatch(
    if (isTRUE(full)) save_scenario(scen, verbose = FALSE) else .record_stage(scen),
    error = function(e) {
      warning("Scenario '", scen@name, "' is on disk, but its record could ",
              "not be written (", conditionMessage(e), "). save_scenario() ",
              "writes it.", call. = FALSE)
      scen
    })
}

# The record of a stage that changed no input (write, solve, read): the run it
# left active, its status, the solver it used and where its solution is. The
# parameter tables are not read, the model is not written again -- both are
# taken as the full record left them -- so the cost does not grow with the
# model. Falls back on the full record where there is none to update, and
# where save_scenario() has rules of its own (sealed inputs, an own-problem
# variant).
#' @noRd
.record_stage <- function(scen) {
  path <- scen@path
  scen_file <- .scen_file_find(path)
  full <- function() save_scenario(scen, verbose = FALSE)
  if (!file.exists(scen_file) || !file.exists(fp(path, "scenario.yml")) ||
      nzchar(.run_variant(scen)) || .scenario_seal_state_of(scen)$inputs) {
    return(full())
  }
  prev <- .scen_file_read(scen_file)
  if (!is(prev, "scenario")) return(full())
  format <- tryCatch(readLines(fp(path, "format"), warn = FALSE)[1],
                     error = function(e) get_save_format())
  # a solution still in memory goes to its run store
  if (!is.null(scen@modOut) && !isOnDisk(scen@modOut) &&
      length(scen@modOut@variables)) {
    run <- scen@misc$run %||% ""
    mo_path <- if (nzchar(run)) {
      fp(.run_dir(scen, .run_variant(scen), run), "modOut")
    } else {
      fp(path, "modOut")
    }
    scen@modOut <- obj2disk(scen@modOut, path = mo_path, format = format,
                            sets = .dict_sets(scen@modInp))
  }
  saved <- .shed_persisted_tables(scen)
  # as the full record wrote them: the model, the geoscale reference, and the
  # code blocks that are the package's own
  saved@model <- prev@model
  saved@settings@geoscale <- prev@settings@geoscale
  saved@settings@misc[["dataset_ref"]] <- prev@settings@misc[["dataset_ref"]]
  code <- saved@settings@sourceCode
  own <- names(code)[vapply(names(code), function(k) {
    identical(code[[k]], .modelCode[[k]])
  }, logical(1))]
  if (length(own)) {
    saved@settings@sourceCode[own] <- NULL
    saved@misc$sourceCode_default <- own
  }
  saved@misc$has_base <- TRUE
  saveRDS(saved, .scen_file_path(path))
  .write_scenario_manifest(saved, format)
  .registry_record_scenario(saved)
  scen
}

# Replacing a scenario #########################################################

# `interpolate_model(overwrite = TRUE)` on a folder that exists: the folder is
# removed whole, since its runs are solutions of the inputs being replaced,
# and the message names them. Sealed inputs are not replaced.
#' @noRd
.replace_scenario_folder <- function(path, name) {
  mf <- tryCatch(.entry_manifest("scenario", path), error = function(e) NULL)
  if (isTRUE(.scenario_seal_state(mf)$inputs)) {
    stop("Scenario '", name, "' at '", path, "' is sealed (read-only) and is not ",
         "overwritten. unseal_scenario() it first, or give a different name ",
         "or path.", call. = FALSE)
  }
  .scenario_busy_guard(path, "overwrite = TRUE")
  runs <- dirname(list.files(fp(path, "runs"), pattern = "^run[.]yml$",
                             recursive = TRUE))
  .say("overwrite = TRUE: replacing the scenario at ", .show_path(path),
       if (length(runs)) {
         paste0("; ", length(runs), " run", if (length(runs) > 1L) "s",
                " removed: ", .brief_list(runs))
       })
  unlink(path, recursive = TRUE)
  invisible(runs)
}
