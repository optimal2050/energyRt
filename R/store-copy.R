# =========================================================================== #
# store-copy.R -- copying and moving stored entries between projects, and
# projects as a whole.
#
# A stored entry (scenario, model, repository, dataset) is one folder with a
# manifest, and a registry is rebuilt from the manifests of its stores. So a
# copy is the folder copied into the target project's store, checked file by
# file, and the target's registry rescanned; a move is a copy followed by the
# removal of the source and a rescan of the project it left.
# =========================================================================== #

.SC_STORE <- c(scenario = "scenarios", model = "models",
               repository = "repositories", dataset = "datasets")

# The target project: an existing folder that holds a registry.
#' @noRd
.sc_target <- function(to, fn) {
  if (missing(to) || !is.character(to) || length(to) != 1L || is.na(to) ||
      !nzchar(to)) {
    stop(fn, "(to = ): name the folder of the project to ", sub("_.*", "", fn),
         " into.", call. = FALSE)
  }
  if (!dir.exists(to) || !.project_has_registry(to)) {
    stop(fn, "(to = ): '", to, "' is not a project (it holds no ",
         "'energyRt_registry.csv'). create_project() makes one.",
         call. = FALSE)
  }
  gsub("[\\/]+", "/", normalizePath(to, winslash = "/", mustWork = TRUE))
}

# The project a stored entry sits in: the folder two levels up, when it holds
# a registry; "" for an entry kept outside any project.
#' @noRd
.sc_home <- function(path) {
  root <- dirname(dirname(path))
  if (.project_has_registry(root)) gsub("[\\/]+", "/", root) else ""
}

# Run `expr` with `root` as the open project, and put the session back where
# it was. The registry and the save functions read the store paths of the
# open project, so work on another project's stores has to be done from
# inside it.
#' @noRd
.sc_inside <- function(root, expr) {
  if (.project_is_open(root)) return(force(expr))
  old <- open_project(root, verbose = FALSE)
  on.exit({
    .project_unregister()
    if (length(old$project_root) && .project_has_registry(old$project_root)) {
      open_project(old$project_root, verbose = FALSE)
    } else {
      set_project_root(old$project_root)
      set_registry_file(old$registry_file)
      set_scenarios_path(old$scenarios_path)
      set_models_path(old$models_path)
      set_repositories_path(old$repositories_path)
      set_datasets_path(old$datasets_path)
      set_reports_path(old$reports_path)
      set_levcost_cache_path(old$levcost_cache_path)
    }
  }, add = TRUE)
  force(expr)
}

.sc_rescan <- function(root) {
  .sc_inside(root, refresh_registry())
  invisible(root)
}

# Every file of a tree, relative to it, with its size.
#' @noRd
.sc_files <- function(dir, skip = character()) {
  f <- list.files(dir, recursive = TRUE, all.files = TRUE, no.. = TRUE)
  for (s in skip) f <- f[!(f == s | startsWith(f, paste0(s, "/")))]
  data.frame(file = f, size = file.size(file.path(dir, f)),
             stringsAsFactors = FALSE)
}

# Copy a tree and check it: the same files, each of the same size. A copy
# that does not check out is removed and reported.
#' @noRd
.sc_copy_tree <- function(from, to, skip = character(), fn = "copy") {
  src <- .sc_files(from, skip)
  dirs <- unique(dirname(src$file))
  dirs <- dirs[dirs != "."]
  dir.create(to, recursive = TRUE, showWarnings = FALSE)
  for (d in dirs) dir.create(file.path(to, d), recursive = TRUE,
                             showWarnings = FALSE)
  # folders that hold no file still belong to the entry
  all_dirs <- list.dirs(from, recursive = TRUE, full.names = FALSE)
  for (s in skip) {
    all_dirs <- all_dirs[!(all_dirs == s | startsWith(all_dirs, paste0(s, "/")))]
  }
  for (d in all_dirs[nzchar(all_dirs)]) {
    dir.create(file.path(to, d), recursive = TRUE, showWarnings = FALSE)
  }
  ok <- file.copy(file.path(from, src$file), file.path(to, src$file),
                  overwrite = TRUE, copy.date = TRUE)
  dst <- .sc_files(to)
  got <- dst$size[match(src$file, dst$file)]
  bad <- !ok | is.na(got) | got != src$size
  if (any(bad)) {
    unlink(to, recursive = TRUE, force = TRUE)
    stop(fn, "(): ", sum(bad), " of ", nrow(src), " file(s) did not copy ",
         "to '", to, "' (e.g. ", paste(utils::head(src$file[bad], 3),
                                      collapse = ", "),
         "). The partial copy was removed; the source is untouched.",
         call. = FALSE)
  }
  invisible(nrow(src))
}

# The folder name of the copy: the source's own, or, under a new name, the
# source's with the old name at its front replaced.
#' @noRd
.sc_folder <- function(path, old, new) {
  base <- basename(path)
  if (is.null(new) || identical(new, old)) return(base)
  o <- .path_slug(old)
  n <- .path_slug(new)
  if (nzchar(o) && (identical(base, o) || startsWith(base, paste0(o, "-")))) {
    return(paste0(n, substring(base, nchar(o) + 1L)))
  }
  n
}

# Give the copied entry its new name, in the manifest and in the stored
# object. Datasets are versioned by content and keyed on their name, so a
# dataset is renamed by saving it anew, not here.
#' @noRd
.sc_rename <- function(type, path, name, fn) {
  if (identical(type, "dataset")) {
    stop(fn, "(name = ): a dataset is not renamed on the way; load_dataset() ",
         "it and save_dataset() under the new name.", call. = FALSE)
  }
  if (identical(type, "scenario")) {
    f <- .scen_file_find(path)
    stub <- .scen_file_read(f)
    if (is.null(stub) || !is(stub, "scenario")) {
      stop(fn, "(): the scenario file '", f, "' could not be read, so the ",
           "copy keeps its name.", call. = FALSE)
    }
    stub@name <- name
    if (grepl("[.]rds$", f, ignore.case = TRUE)) {
      saveRDS(stub, f)
    } else {
      object <- stub
      save(object, file = f)
    }
  } else if (identical(type, "model")) {
    obj <- load_model(name, path = path, verbose = FALSE)
    obj@name <- name
    save_model(obj, path = path, verbose = FALSE)
  } else {
    obj <- load_repository(name, path = path, verbose = FALSE)
    obj@name <- name
    save_repository(obj, path = path, verbose = FALSE)
  }
  .entry_manifest_update(type, path, list(name = name,
                                          updated = .registry_now()))
  invisible(path)
}

# Give the model inside a copied scenario another name: in the manifest, in
# the stored scenario, and in the folder name. Only a scenario that embeds
# its model; one that refers to a stored model is pointed elsewhere with
# relink_scenario().
#' @noRd
.sc_remodel <- function(path, model, fn) {
  mf <- .entry_manifest("scenario", path)
  if (identical(mf$model$source, "ref")) {
    stop(fn, "(model = ): the scenario refers to a stored model; ",
         "relink_scenario() points it at another one.", call. = FALSE)
  }
  f <- .scen_file_find(path)
  stub <- .scen_file_read(f)
  if (is.null(stub) || !is(stub, "scenario")) {
    stop(fn, "(): the scenario file '", f, "' could not be read, so the ",
         "copy keeps its model's name.", call. = FALSE)
  }
  stub@model@name <- model
  if (!is.null(stub@misc$model_id)) stub@misc$model_id$name <- model
  if (grepl("[.]rds$", f, ignore.case = TRUE)) {
    saveRDS(stub, f)
  } else {
    object <- stub
    save(object, file = f)
  }
  ref <- mf$model %||% list()
  ref$name <- model
  .entry_manifest_update("scenario", path, list(model = ref,
                                                updated = .registry_now()))
  invisible(path)
}

# One entry, copied or moved.
#' @noRd
.sc_entry <- function(type, object, to, name, overwrite, move, fn,
                      model = NULL) {
  root <- .sc_target(to, fn)
  e <- .entry_resolve(type, object)
  src <- gsub("[\\/]+", "/", normalizePath(e$path, winslash = "/",
                                           mustWork = TRUE))
  mf <- .entry_manifest(type, src)
  old <- as.character(mf$name %||% e$name)[1]
  if (!is.null(name)) {
    if (!is.character(name) || length(name) != 1L || is.na(name) ||
        !nzchar(name)) {
      stop(fn, "(name = ) takes one name.", call. = FALSE)
    }
  }
  if (identical(type, "scenario")) {
    busy <- .runs_in_flight(src)
    if (length(busy)) {
      stop(fn, "(): scenario '", old, "' has a solve still being written (",
           paste(busy, collapse = ", "), "). Wait for it, or drop the run.",
           call. = FALSE)
    }
  }
  if (isTRUE(move) && isTRUE(mf$sealed)) {
    stop(fn, "(): ", type, " '", old, "' is sealed, read-only; ",
         .entry_kinds()[[type]]$unseal, "() it to move it, or copy it.",
         call. = FALSE)
  }
  old_model <- as.character(mf$model$name %||% "")[1]
  if (!is.null(model)) {
    if (!is.character(model) || length(model) != 1L || is.na(model) ||
        !nzchar(model)) {
      stop(fn, "(model = ) takes one name.", call. = FALSE)
    }
    if (identical(mf$model$source, "ref")) {
      stop(fn, "(model = ): the scenario refers to a stored model; ",
           "relink_scenario() points it at another one.", call. = FALSE)
    }
  }
  folder <- .sc_folder(src, old, name)
  if (!is.null(model) && nzchar(old_model) && !identical(model, old_model)) {
    # the model's name is a part of the folder's: "-<model>-" or "-<model>"
    om <- .path_slug(old_model)
    nm <- .path_slug(model)
    folder <- sub(paste0("-", om, "(-|$)"), paste0("-", nm, "\\1"), folder)
  }
  dst <- fp(root, .SC_STORE[[type]], folder)
  if (identical(.project_name_key(dst), .project_name_key(src))) {
    stop(fn, "(): '", src, "' is already there. Give `name` for a second ",
         "copy in the same project.", call. = FALSE)
  }
  if (file.exists(dst)) {
    if (!isTRUE(overwrite)) {
      stop(fn, "(): '", dst, "' exists. `overwrite = TRUE` replaces it.",
           call. = FALSE)
    }
    if (isTRUE(.entry_manifest(type, dst)$sealed)) {
      stop(fn, "(): the ", type, " at '", dst, "' is sealed, read-only, and ",
           "is not replaced.", call. = FALSE)
    }
    unlink(dst, recursive = TRUE, force = TRUE)
  }
  n <- .sc_copy_tree(src, dst, fn = fn)
  if (!is.null(name) && !identical(name, old)) {
    .sc_inside(root, .sc_rename(type, dst, name, fn))
  }
  if (!is.null(model) && !identical(model, old_model)) {
    .sc_inside(root, .sc_remodel(dst, model, fn))
  }
  # a scenario that refers to a stored model needs that model where it goes
  if (identical(type, "scenario") && identical(mf$model$source, "ref")) {
    mn <- as.character(mf$model$name %||% "")[1]
    if (nzchar(mn) && !file.exists(fp(root, "models", mn, "model.yml"))) {
      warning(fn, "(): scenario '", name %||% old, "' refers to model '", mn,
              "', which the target project does not hold. copy_model() it ",
              "there as well.", call. = FALSE)
    }
  }
  .sc_rescan(root)
  home <- .sc_home(src)
  if (isTRUE(move)) {
    unlink(src, recursive = TRUE, force = TRUE)
    if (file.exists(src)) {
      warning(fn, "(): the copy is at '", dst, "', but the source '", src,
              "' could not be removed (a file in it may be open).",
              call. = FALSE)
    }
    if (nzchar(home) && !identical(.project_key(home), .project_key(root))) {
      .sc_rescan(home)
    }
  }
  .say(type, " '", old, "' ", if (isTRUE(move)) "moved" else "copied",
       " to ", dst, if (!is.null(name) && !identical(name, old)) {
         paste0(" as '", name, "'")
       }, "  (", n, " files)")
  invisible(dst)
}

#' Copy or move a stored scenario, model, repository or dataset
#'
#' @description
#' A stored entry is one folder in its project's store. `copy_*()` puts a
#' copy of it into another project (or, under a new `name`, into the same
#' one); `move_*()` does the same and removes the source. The copy is checked
#' file by file before anything is removed, and the registries of the
#' projects involved are rescanned.
#'
#' A scenario travels whole: its inputs, its model when it embeds one, its
#' runs and its reports. A scenario that refers to a stored model, instead of
#' embedding it, needs that model in the target project too, and says so.
#'
#' @param object the entry: its name in the open project, the path of its
#'   folder, or (for a scenario) the scenario itself.
#' @param to the folder of the project to copy or move into. It must be a
#'   project already; [create_project()] makes one.
#' @param name a new name for the entry where it lands. `NULL` (the default)
#'   keeps its name. A dataset is not renamed on the way.
#' @param overwrite `TRUE` replaces an entry already at the target, unless it
#'   is sealed.
#'
#' @details
#' Refused: a scenario with a solve still being written; a move of a sealed
#' entry (copy it, or unseal it first); a target that is not a project; a
#' target entry that exists, unless `overwrite = TRUE`.
#'
#' @param model for a scenario that embeds its model: a new name for that
#'   model in the copy. `NULL` (the default) keeps it. A scenario that refers
#'   to a stored model is pointed at another one with [relink_scenario()].
#'
#' @return the path of the entry where it landed, invisibly.
#' @seealso [copy_project()] for a whole project; [relink_scenario()] to
#'   point a scenario at another stored model.
#' @family store
#' @name copy_entry
#' @examples
#' \dontrun{
#' open_project("~/projects/work")
#' create_project("~/projects/archive")
#' open_project("~/projects/work")
#'
#' copy_scenario("REF", to = "~/projects/archive")
#' move_model("MOD_A", to = "~/projects/archive")
#' # a second copy beside the first, under another name
#' copy_scenario("REF", to = "~/projects/work", name = "REF_trial")
#' }
NULL

#' @rdname copy_entry
#' @export
copy_scenario <- function(object, to, name = NULL, overwrite = FALSE,
                          model = NULL) {
  .sc_entry("scenario", object, to, name, overwrite, FALSE, "copy_scenario",
            model = model)
}

#' @rdname copy_entry
#' @export
move_scenario <- function(object, to, name = NULL, overwrite = FALSE,
                          model = NULL) {
  .sc_entry("scenario", object, to, name, overwrite, TRUE, "move_scenario",
            model = model)
}

#' @rdname copy_entry
#' @export
copy_model <- function(object, to, name = NULL, overwrite = FALSE) {
  .sc_entry("model", object, to, name, overwrite, FALSE, "copy_model")
}

#' @rdname copy_entry
#' @export
move_model <- function(object, to, name = NULL, overwrite = FALSE) {
  .sc_entry("model", object, to, name, overwrite, TRUE, "move_model")
}

#' @rdname copy_entry
#' @export
copy_repository <- function(object, to, name = NULL, overwrite = FALSE) {
  .sc_entry("repository", object, to, name, overwrite, FALSE,
            "copy_repository")
}

#' @rdname copy_entry
#' @export
move_repository <- function(object, to, name = NULL, overwrite = FALSE) {
  .sc_entry("repository", object, to, name, overwrite, TRUE,
            "move_repository")
}

#' @rdname copy_entry
#' @export
copy_dataset <- function(object, to, name = NULL, overwrite = FALSE) {
  .sc_entry("dataset", object, to, name, overwrite, FALSE, "copy_dataset")
}

#' @rdname copy_entry
#' @export
move_dataset <- function(object, to, name = NULL, overwrite = FALSE) {
  .sc_entry("dataset", object, to, name, overwrite, TRUE, "move_dataset")
}

# A whole project, copied or moved.
#' @noRd
.sc_project <- function(from, to, move, fn) {
  if (missing(from) || !is.character(from) || length(from) != 1L ||
      !dir.exists(from) || !.project_has_registry(from)) {
    stop(fn, "(from = ): name the folder of an existing project.",
         call. = FALSE)
  }
  if (missing(to) || !is.character(to) || length(to) != 1L || is.na(to) ||
      !nzchar(to)) {
    stop(fn, "(to = ): name the folder the project goes to.", call. = FALSE)
  }
  src <- gsub("[\\/]+", "/", normalizePath(from, winslash = "/",
                                           mustWork = TRUE))
  dst <- gsub("[\\/]+", "/", normalizePath(to, winslash = "/",
                                           mustWork = FALSE))
  if (file.exists(dst) && !dir.exists(dst)) {
    stop(fn, "(): '", dst, "' is a file, not a directory.", call. = FALSE)
  }
  .refuse_package_root(dst, fn)
  key <- function(p) paste0(sub("/+$", "", .project_name_key(p)), "/")
  if (startsWith(key(dst), key(src))) {
    stop(fn, "(): '", dst, "' is inside the project it would be a copy of.",
         call. = FALSE)
  }
  if (dir.exists(dst) && length(list.files(dst, all.files = TRUE,
                                           no.. = TRUE))) {
    stop(fn, "(): '", dst, "' is not empty. Name a new folder.",
         call. = FALSE)
  }
  runs <- .project_runs(src)
  if (nrow(runs)) {
    stop(fn, "(): the project has a solve still being written (",
         paste(unique(paste(runs$scenario, runs$run)), collapse = ", "),
         ").", call. = FALSE)
  }
  if (isTRUE(move)) {
    others <- .project_sessions(src)
    others <- others[!others$self, , drop = FALSE]
    if (nrow(others)) {
      stop(fn, "(): ", nrow(others), " other session(s) have the project ",
           "open: ", .project_users_text(others), ".", call. = FALSE)
    }
  }
  was_open <- .project_is_open(src)
  # the session records belong to the place, not to the project
  n <- .sc_copy_tree(src, dst, skip = ".sessions", fn = fn)
  if (isTRUE(move)) {
    if (was_open) close_project(verbose = FALSE)
    unlink(src, recursive = TRUE, force = TRUE)
    if (file.exists(src)) {
      warning(fn, "(): the copy is at '", dst, "', but the source '", src,
              "' could not be removed (a file in it may be open).",
              call. = FALSE)
    }
    if (was_open) open_project(dst, verbose = FALSE)
  }
  .say("project ", if (isTRUE(move)) "moved" else "copied", " to ", dst,
       "  (", n, " files)")
  invisible(dst)
}

#' Copy or move a project
#'
#' @description
#' `copy_project()` copies a project folder, with every store and the
#' registry, to a new place; `move_project()` does the same and removes the
#' source. The copy is checked file by file before the source is removed.
#' Stored paths are relative to the project, so the copy is a working project
#' as it stands. A moved project that was open is opened at its new place.
#'
#' @param from the folder of the project.
#' @param to the folder it goes to: one that does not exist yet, or an empty
#'   one. The root of an R package is refused, as in [open_project()].
#'
#' @details
#' Refused: a project with a solve still being written; a move while another
#' session has the project open; a target inside the source.
#'
#' @return the path of the project where it landed, invisibly.
#' @seealso [copy_scenario()] and its siblings for single entries;
#'   [delete_project()].
#' @family store
#' @export
#' @examples
#' \dontrun{
#' copy_project("~/projects/work", to = "~/projects/work_backup")
#' move_project("~/projects/work", to = "D:/projects/work")
#' }
copy_project <- function(from, to) {
  .sc_project(from, to, FALSE, "copy_project")
}

#' @rdname copy_project
#' @export
move_project <- function(from, to) {
  .sc_project(from, to, TRUE, "move_project")
}
