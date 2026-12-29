# =============================================================================#
# accessors.R — terse name-based access to registered objects.
#
# Two layers of the storage API:
#   load_* : explicit IO — always read from disk, return the object, no
#            session state (load_scenario/load_model/load_repository/
#            load_dataset all resolve registry names).
#   get*   : name-first accessors on top. getScenario() CACHES the thin
#            object in the session bank `.scen` (created in .GlobalEnv at
#            attach, see start_msg.R) and reloads automatically when the
#            folder's manifest stamp drifts — a re-saved scenario is never
#            served stale. getModel/getRepository/getDataset are uncached
#            (content-addressed stores; a load is a cheap RData/parquet
#            read).
# =============================================================================#

# The session scenario bank; created at attach, re-created here defensively
# (non-attach contexts: Rscript -e with loadNamespace, some test harnesses).
.scen_bank <- function() {
  if (!exists(".scen", envir = .GlobalEnv, inherits = FALSE)) {
    assign(".scen", new.env(parent = .GlobalEnv), envir = .GlobalEnv)
  }
  get(".scen", envir = .GlobalEnv, inherits = FALSE)
}

# Freshness stamp of a scenario folder: the manifest's `updated` field,
# falling back to scen.RData's mtime for layout-2 folders.
.scenario_stamp <- function(path) {
  mf <- fp(path, "scenario.yml")
  if (file.exists(mf)) {
    up <- tryCatch(yaml::read_yaml(mf)$updated, error = function(e) NULL)
    if (!is.null(up) && nzchar(up)) return(up)
  }
  rd <- .scen_file_find(path)
  if (file.exists(rd)) return(as.character(file.mtime(rd)))
  ""
}

#' Access registered scenarios, models, repositories, and datasets by name
#'
#' @description
#' The short, name-first accessors over the project stores (see the
#' scenario-management article). `getScenario("base")` resolves the name
#' through the registry (falling back to a scan of the scenarios store),
#' loads the thin on-disk scenario object, and CACHES it in the session bank `.scen` —
#' a second call is free, and a scenario re-saved on disk is reloaded
#' automatically (the cache is stamped with the folder manifest's `updated`
#' field). [getData()] accepts names directly and uses this cache:
#' `getData(c("base", "policy"), name = "vTechOut", merge = TRUE)`.
#' [load_scenario()] is the plain read beside it: it takes a name or a folder
#' path, reads the disk on every call and keeps nothing for the session.
#'
#' `getModel()`, `getRepository()` and `getDataset()` are the typed
#' companions — thin wrappers over [load_model()], [load_repository()] and
#' [load_dataset()] name resolution (uncached).
#'
#' `open_project(path)` anchors the whole session on one project folder:
#' the registry file, the scenarios/models/repositories/datasets store
#' roots, and the temporary tiers for derived artifacts (`reports/`,
#' `levcosts/`). Without it, everything resolves under a per-session
#' temporary directory (the option defaults). The folder must exist;
#' `create_project(path)` makes a new one -- the folder, its store
#' sub-folders and an empty registry -- and opens it. A folder that already
#' holds a project is opened as it is, with a warning.
#'
#' @param name character, the object's registered name. Scenarios accept a
#'   name only; models/repositories/datasets also accept `"name@hash8"`.
#' @param registry an `en_registry` tibble to resolve against (default:
#'   [load_registry()]).
#' @param run character, optional run id activated in the returned scenario
#'   via [read_solution()] (the cached copy keeps the default run).
#' @param refresh logical, reload from disk even when the cached copy is
#'   current.
#' @param hash character, content hash to pin a stored version.
#' @param path character, project root directory. `open_project()` needs an
#'   existing one; `create_project()` creates it. The root of an R package (a
#'   folder holding a `DESCRIPTION` file) is refused by both: a project keeps
#'   its stores in a folder of its own.
#' @param ondisk where a scenario built in this project keeps its tables:
#'   `TRUE` on disk, `FALSE` in memory, `"auto"` by the size of the model.
#'   `NULL` in `open_project()` leaves the session's setting as it is.
#' @param model character, the model a scenario belongs to. A scenario's name
#'   is a label and may be shared — a 48-country pass can save every scenario
#'   as `"BY25A_F4"`, distinguished only by the model — in which case the name
#'   alone is refused and this picks one. See the `model` column of
#'   [load_registry()].
#' @param project character, the name of a project next to the open one (see
#'   [list_projects()]) to take the scenario from. The same as naming the
#'   scenario `"project::scenario"`.
#' @param verbose logical.
#' @param ... passed to the dispatched accessor.
#'
#' @return the requested object; `open_project()` and `create_project()`
#'   return the previous option values, invisibly -- the registry file, the
#'   store paths, the project root and the `ondisk` setting as they stood
#'   before the call, to be passed back to their own `set_*()` the way
#'   `options()` and `par()` allow.
#'
#' @rdname accessors
#' @export
#' @examples
#' \dontrun{
#' create_project("~/projects/mymodel")   # once
#' open_project("~/projects/mymodel")     # every later session
#' base <- getScenario("base")
#' getData(c("base", "policy"), name = "vTechOut", merge = TRUE)
#' }
getScenario <- function(name, ...) UseMethod("getScenario")

#' @rdname accessors
#' @export
getScenario.character <- function(name, registry = NULL, run = NULL,
                                  refresh = FALSE, verbose = FALSE,
                                  model = NULL, project = NULL, ...) {
  stopifnot(is.character(name), length(name) == 1L, nzchar(name))
  sp <- .project_spec(name, project)
  name <- sp$name
  path <- .scenario_resolve(name, registry = registry, model = model,
                            root = sp$root)
  if (is.null(path) && !is.null(sp$root)) {
    stop("Scenario '", name, "' was not found in project '", sp$project,
         "' ('", sp$root, "').", call. = FALSE)
  }
  if (is.null(path)) {
    stop("Scenario '", name, "' was not found in the registry ('",
         get_registry_file(), "') or the scenarios store ('",
         get_scenarios_path(), "').\n",
         "  Run refresh_registry() to rescan, or load_scenario(<path>) ",
         "directly.")
  }
  bank <- .scen_bank()
  stamp <- .scenario_stamp(path)
  # Cached on the resolved PATH, not the name. A name may be shared by several
  # scenarios, and the stamp alone cannot separate them: it is
  # `scenario.yml$updated`, at one-second resolution, so two countries written
  # in the same second of a parallel pass carry the same stamp and one would be
  # served for the other.
  key <- .registry_path_key(path)
  sc <- NULL
  if (!isTRUE(refresh) && exists(key, envir = bank, inherits = FALSE)) {
    cached <- get(key, envir = bank, inherits = FALSE)
    if (is(cached, "scenario") &&
        identical(cached@misc[[".accessor_stamp"]] %||% "", stamp)) {
      sc <- cached
    }
  }
  if (is.null(sc)) {
    sc <- load_scenario(path, env = NULL, verbose = verbose)
    sc@misc$.accessor_stamp <- stamp
    assign(key, sc, envir = bank)
  }
  if (!is.null(run)) sc <- read_solution(sc, run = run, verbose = FALSE)
  sc
}

# `run` selection shared by the registry accessors: the scenario's own
# (main) run by default, a named run, or every recorded run when NULL / NA /
# "ALL" is given.
#' @noRd
.run_is_all <- function(run) {
  is.null(run) || (length(run) == 1L &&
                     (is.na(run) || identical(toupper(as.character(run)),
                                              "ALL")))
}

# One registry row -> the object it points at. Version resolution and the
# "entry updated in place" errors belong to the store loaders, so delegate.
#' @noRd
.registry_row_object <- function(row, verbose = FALSE) {
  h <- if (nzchar(row$hash %||% "")) row$hash else NULL
  switch(row$type,
    model      = load_model(row$name, hash = h, verbose = verbose),
    repository = load_repository(row$name, hash = h, verbose = verbose),
    dataset    = load_dataset(row$name, hash = h, verbose = verbose),
    scenario   = load_scenario(
      gsub("[\\/]+", "/", fp(dirname(get_registry_file()), row$path)),
      env = NULL, verbose = verbose),
    stop("Registry rows of type '", row$type, "' hold no loadable object.",
         call. = FALSE))
}

#' @rdname accessors
#' @param scenario character, the scenario name to fetch from a registry.
#' @export
getScenario.en_registry <- function(name, scenario = NULL, run = NULL,
                                    refresh = FALSE, verbose = FALSE, ...) {
  reg <- name          # dispatch put the registry in the generic's first slot
  stopifnot(is.character(scenario), length(scenario) == 1L, nzchar(scenario))
  hit <- find_in_registry(reg, type = "scenario", name = scenario)
  if (!nrow(hit)) {
    known <- find_in_registry(reg, type = "scenario")$name
    stop("Scenario '", scenario, "' is not in this registry. Registered ",
         "scenarios: ",
         if (length(known)) paste(known, collapse = ", ") else "(none)",
         call. = FALSE)
  }
  getScenario(scenario, registry = reg, run = run, refresh = refresh,
              verbose = verbose)
}

#' @rdname accessors
#' @export
getModel <- function(name, hash = NULL, verbose = FALSE) {
  load_model(name, hash = hash, verbose = verbose)
}

#' @rdname accessors
#' @export
getRepository <- function(name, hash = NULL, verbose = FALSE) {
  load_repository(name, hash = hash, verbose = verbose)
}

#' @rdname accessors
#' @export
getDataset <- function(name, hash = NULL, verbose = FALSE) {
  load_dataset(name, hash = hash, verbose = verbose)
}

# A project keeps its scenarios, models and registry in its own folder. The
# root of an R package is not one: opened there, a project writes its stores
# into the package tree, some of them into the built package.
#' @noRd
.refuse_package_root <- function(path, fn) {
  d <- file.path(path, "DESCRIPTION")
  if (!file.exists(d)) return(invisible(path))
  first <- tryCatch(readLines(d, n = 40L, warn = FALSE),
                    error = function(e) character())
  if (!any(grepl("^Package:", first))) return(invisible(path))
  stop(fn, "(): '", path, "' is the root of an R package (it holds a ",
       "DESCRIPTION file). A project keeps its scenarios, models and ",
       "registry in a folder of its own: name one, such as a subfolder, or ",
       "`tempdir()` for a throwaway project.", call. = FALSE)
}

#' @rdname accessors
#' @export
open_project <- function(path, ondisk = NULL, verbose = isVerbose()) {
  # No default: `"."` made the working directory a write location.
  if (missing(path) || !length(path) || !nzchar(path[1])) {
    stop("`path` names the project directory and has no default. Pass a ",
         "directory to keep work in, or `tempdir()` for a throwaway one.",
         call. = FALSE)
  }
  ondisk <- .as_ondisk(ondisk)
  if (!dir.exists(path[1])) {
    stop("Project directory '", path[1], "' does not exist. ",
         "create_project() makes a new project.", call. = FALSE)
  }
  verbose <- .verbose_publish(verbose)
  path <- gsub("[\\/]+", "/",
               normalizePath(path[1], winslash = "/", mustWork = TRUE))
  .refuse_package_root(path, "open_project")
  # The settings in force BEFORE this call, so a caller can put them back the
  # way `options()` and `par()` allow -- which is what the returned list is
  # for. They are read with the getters, not taken from the setters' return
  # values: `options::opt_set()` reports the previously SET value, and a
  # working default that was never set explicitly reports as empty, so the
  # list came back empty on a fresh session and restoring from it did nothing.
  old <- list(
    registry_file      = get_registry_file(),
    scenarios_path     = get_scenarios_path(),
    models_path        = get_models_path(),
    repositories_path  = get_repositories_path(),
    datasets_path      = get_datasets_path(),
    reports_path       = get_reports_path(),
    levcost_cache_path = get_levcost_cache_path(),
    project_root       = get_project_root(),
    ondisk             = options::opt("ondisk", env = "energyRt")
  )
  if (!is.null(ondisk)) options::opt_set("ondisk", ondisk, env = "energyRt")
  set_project_root(path)
  set_registry_file(fp(path, "energyRt_registry.csv"))
  set_scenarios_path(fp(path, "scenarios"))
  set_models_path(fp(path, "models"))
  set_repositories_path(fp(path, "repositories"))
  set_datasets_path(fp(path, "datasets"))
  set_reports_path(fp(path, "reports"))
  set_levcost_cache_path(fp(path, "levcosts"))
  .project_register(path)
  if (isTRUE(verbose)) {
    n_scen <- tryCatch(
      nrow(find_in_registry(.registry_open(), type = "scenario")),
      error = function(e) 0L)
    .say("energyRt project: ", .project_label(path),
            " (", n_scen, " registered scenario",
            if (n_scen == 1L) "" else "s", ", ondisk = ",
            options::opt("ondisk", env = "energyRt"), ")")
  }
  invisible(old)
}

# the store folders of a project, as `open_project()` points the options
.project_dirs <- c("scenarios", "models", "repositories", "datasets",
                   "reports", "levcosts")

#' @rdname accessors
#' @export
create_project <- function(path, ondisk = "auto", verbose = isVerbose()) {
  if (missing(path) || !length(path) || !nzchar(path[1])) {
    stop("`path` names the project directory and has no default.",
         call. = FALSE)
  }
  ondisk <- .as_ondisk(ondisk)
  path <- gsub("[\\/]+", "/",
               normalizePath(path[1], winslash = "/", mustWork = FALSE))
  if (file.exists(path) && !dir.exists(path)) {
    stop("'", path, "' is a file, not a directory.", call. = FALSE)
  }
  .refuse_package_root(path, "create_project")
  reg <- fp(path, "energyRt_registry.csv")
  verbose <- .verbose_publish(verbose)
  if (file.exists(reg)) {
    warning("'", path, "' already holds a project: it is opened, and nothing ",
            "in it is changed.", call. = FALSE)
    return(open_project(path, ondisk = ondisk, verbose = verbose))
  }
  for (d in fp(path, .project_dirs)) {
    dir.create(d, recursive = TRUE, showWarnings = FALSE)
    if (!dir.exists(d)) {
      stop("Could not create '", d, "'.", call. = FALSE)
    }
  }
  save_registry(newRegistry(), reg)
  .say("energyRt project created: ", .show_path(path))
  open_project(path, ondisk = ondisk, verbose = verbose)
}
