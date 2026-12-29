# =============================================================================#
# project.R — who is using a project, and removing one.
#
# A session that opens a project leaves a marker in <root>/.sessions/, one file
# per process. The marker carries the same process stamp as a run record, so
# `.get_pid_state()` judges both: a marker whose process is gone reads `dead`
# and is removed by the next reader.
# =============================================================================#

.project_sessions_dir <- function(root) fp(root, ".sessions")

.project_key <- function(path) {
  .registry_path_key(normalizePath(path, winslash = "/", mustWork = FALSE))
}

.project_marker_path <- function(root) {
  host <- gsub("[^A-Za-z0-9_.-]", "_", .run_host())
  fp(.project_sessions_dir(root), paste0(host, "-", Sys.getpid(), ".yml"))
}

# Record this session as a user of `root`. One marker per session: the marker
# of a project opened earlier is removed first.
#' @noRd
.project_register <- function(root) {
  f <- .project_marker_path(root)
  if (!identical(.en_state$project_marker, f)) .project_unregister()
  rec <- c(
    .run_proc_stamp(),
    list(hostname = .run_host(),
         user = unname(Sys.info()["user"]),
         opened = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
         status = "running")
  )
  ok <- tryCatch({
    dir.create(dirname(f), recursive = TRUE, showWarnings = FALSE)
    tmp <- paste0(f, ".tmp")
    yaml::write_yaml(rec, tmp)
    file.rename(tmp, f)
  }, warning = function(w) FALSE, error = function(e) FALSE)
  if (isTRUE(ok)) {
    .en_state$project_marker <- f
  } else {
    .say("project: the session could not be recorded in ",
         .show_path(.project_sessions_dir(root)),
         "; other sessions will not see this one")
  }
  invisible(isTRUE(ok))
}

#' @noRd
.project_unregister <- function() {
  f <- .en_state$project_marker
  if (length(f) == 1L && is.character(f) && file.exists(f)) {
    unlink(f, force = TRUE)
  }
  .en_state$project_marker <- NULL
  invisible(NULL)
}

.project_users_empty <- function() {
  tibble(kind = character(0), pid = integer(0), hostname = character(0),
         user = character(0), since = character(0), state = character(0),
         scenario = character(0), run = character(0), self = logical(0))
}

.project_is_self <- function(rec) {
  identical(as.character(rec$hostname %||% ""), .run_host()) &&
    identical(suppressWarnings(as.integer(rec$pid %||% NA)), Sys.getpid())
}

# The sessions that have `root` open. A marker whose process is gone is
# removed; one that cannot be read counts as `unknown`.
#' @noRd
.project_sessions <- function(root) {
  d <- .project_sessions_dir(root)
  ff <- if (dir.exists(d)) {
    list.files(d, pattern = "[.]yml$", full.names = TRUE)
  } else {
    character(0)
  }
  rows <- list()
  for (f in ff) {
    rec <- tryCatch(yaml::read_yaml(f), error = function(e) NULL)
    state <- if (is.list(rec)) .get_pid_state(rec) else "unknown"
    if (identical(state, "dead")) {
      unlink(f, force = TRUE)
      next
    }
    rows[[length(rows) + 1L]] <- tibble(
      kind = "session",
      pid = suppressWarnings(as.integer(rec$pid %||% NA)),
      hostname = as.character(rec$hostname %||% NA_character_),
      user = as.character(rec$user %||% NA_character_),
      since = as.character(rec$opened %||% NA_character_),
      state = state,
      scenario = NA_character_, run = NA_character_,
      self = is.list(rec) && .project_is_self(rec))
  }
  if (length(rows)) bind_rows(rows) else .project_users_empty()
}

# The runs still being written, over every scenario folder of `root`.
#' @noRd
.project_runs <- function(root) {
  sroot <- fp(root, "scenarios")
  if (!dir.exists(sroot)) return(.project_users_empty())
  rows <- list()
  for (d in list.dirs(sroot, recursive = FALSE)) {
    for (f in .run_yaml_paths(d)) {
      rec <- tryCatch(yaml::read_yaml(f), error = function(e) NULL)
      if (.run_output_complete(dirname(f))) next
      state <- .get_pid_state(rec)
      if (!state %in% c("alive", "unknown")) next
      rows[[length(rows) + 1L]] <- tibble(
        kind = "run",
        pid = suppressWarnings(as.integer(rec$pid %||% NA)),
        hostname = as.character(rec$hostname %||% NA_character_),
        user = as.character(rec$user %||% NA_character_),
        since = as.character(rec$started %||% NA_character_),
        state = state,
        scenario = basename(d),
        run = as.character(rec$label %||% basename(dirname(f))),
        self = FALSE)
    }
  }
  if (length(rows)) bind_rows(rows) else .project_users_empty()
}

# Entries of `root` that carry a seal, as "<type> <name>".
#' @noRd
.project_sealed <- function(root) {
  kinds <- c(scenarios = "scenario", models = "model",
             repositories = "repository", datasets = "dataset")
  out <- character(0)
  for (k in names(kinds)) {
    for (d in list.dirs(fp(root, k), recursive = FALSE)) {
      mf <- tryCatch(yaml::read_yaml(fp(d, paste0(kinds[[k]], ".yml"))),
                     error = function(e) NULL,
                     warning = function(w) NULL)
      if (!is.list(mf)) next
      vs <- vapply(mf$versions %||% list(),
                   function(v) is.list(v) && isTRUE(v$sealed), logical(1))
      if (isTRUE(mf$sealed) || isTRUE(mf$outputs_sealed) || any(vs)) {
        out <- c(out, paste(kinds[[k]], as.character(mf$name %||% basename(d))))
      }
    }
  }
  out
}

.project_users_text <- function(u) {
  who <- paste0(u$hostname, "/", u$user, " pid ", u$pid)
  what <- ifelse(u$kind == "run",
                 paste0("run '", u$run, "' of scenario '", u$scenario, "'"),
                 "session")
  paste0("    ", format(what), "  ", format(who), "  since ", u$since,
         ifelse(u$state == "unknown", "  (cannot be checked)", ""),
         collapse = "\n")
}

# Scenarios of this session's cache that live under `root`.
#' @noRd
.project_drop_cached <- function(root) {
  bank <- .scen_bank()
  pre <- paste0(.project_key(root), "/")
  keys <- ls(bank, all.names = TRUE)
  hit <- keys[startsWith(keys, pre)]
  if (length(hit)) rm(list = hit, envir = bank)
  invisible(length(hit))
}

.project_is_open <- function(root) {
  identical(.project_key(get_project_root()), .project_key(root))
}

#' Close, inspect and delete a project
#'
#' @description
#' `open_project()` and `create_project()` record the session in the project
#' folder (`.sessions/`, one small file per process), so other sessions can see
#' that the project is in use. `close_project()` removes the record;
#' `list_project_users()` reports who has a project open and which runs are
#' still being written; `delete_project()` removes a project folder, and
#' refuses while somebody else uses it.
#'
#' @details
#' The record of a session that ended without closing the project is
#' recognised by its process and ignored. A session on another machine, or any
#' session when the `ps` package is not installed, cannot be checked; it is
#' listed with state `unknown` and counts as a user.
#'
#' `delete_project()` refuses
#'
#' * a folder that holds no project (no `energyRt_registry.csv`), and a folder
#'   that contains the working directory -- `force` does not override these;
#' * a project another session has open, or with a run still being written;
#' * a project with sealed entries.
#'
#' `force = TRUE` overrides the last two. The folder is renamed before it is
#' removed, so a file held open by any process (on Windows) stops the deletion
#' as a whole and leaves the project intact. The error then names the
#' processes of this user found holding the folder -- a working directory
#' inside it, or an open file of an R or solver program -- which takes up to
#' a minute and needs the `ps` package. A project open in this session is
#' closed first. A path that does not exist returns `FALSE` and is not an
#' error, so `delete_project(path)` followed by `create_project(path)` starts
#' afresh.
#'
#' `close_project()` returns the store paths to their defaults, a per-session
#' temporary directory, and drops the scenarios of the project that
#' [getScenario()] cached.
#'
#' @param path character, the project directory. `delete_project()` has no
#'   default.
#' @param force logical. `TRUE` deletes a project that is in use or holds
#'   sealed entries.
#' @param verbose logical.
#'
#' @return `close_project()` the settings in force before the call, invisibly,
#'   as [open_project()] does. `list_project_users()` a tibble, one row per
#'   session or run: `kind`, `pid`, `hostname`, `user`, `since`, `state`
#'   (`alive` or `unknown`), `scenario`, `run`, `self`. `delete_project()`
#'   `TRUE` when the project was removed, `FALSE` when `path` does not exist,
#'   invisibly.
#' @seealso [open_project()], [get_status()], [clear_run()]
#' @rdname project
#' @export
#' @examples
#' proj <- file.path(tempdir(), "project_demo")
#' create_project(proj, verbose = FALSE)
#' if (interactive()) list_project_users(proj)
#' close_project(verbose = FALSE)
#' delete_project(proj, verbose = FALSE)
close_project <- function(verbose = isVerbose()) {
  verbose <- .verbose_publish(verbose)
  root <- get_project_root()
  old <- list(
    registry_file      = get_registry_file(),
    scenarios_path     = get_scenarios_path(),
    models_path        = get_models_path(),
    repositories_path  = get_repositories_path(),
    datasets_path      = get_datasets_path(),
    reports_path       = get_reports_path(),
    levcost_cache_path = get_levcost_cache_path(),
    project_root       = root,
    ondisk             = options::opt("ondisk", env = "energyRt")
  )
  .project_unregister()
  .project_drop_cached(root)
  set_project_root(file.path(tempdir(), "energyRt"))
  set_registry_file("energyRt_registry.csv")
  set_scenarios_path("scenarios/")
  set_models_path("models/")
  set_repositories_path("repositories/")
  set_datasets_path("datasets/")
  set_reports_path("reports/")
  set_levcost_cache_path("levcosts/")
  .say("energyRt project closed: ", .show_path(root))
  invisible(old)
}

#' @rdname project
#' @export
list_project_users <- function(path = get_project_root()) {
  if (!length(path) || !nzchar(path[1]) || !dir.exists(path[1])) {
    stop("No directory at '", path[1], "'.", call. = FALSE)
  }
  root <- gsub("[\\/]+", "/",
               normalizePath(path[1], winslash = "/", mustWork = TRUE))
  bind_rows(.project_sessions(root), .project_runs(root))
}

#' @rdname project
#' @export
delete_project <- function(path, force = FALSE, verbose = isVerbose()) {
  if (missing(path) || !length(path) || !nzchar(path[1])) {
    stop("`path` names the project directory and has no default.",
         call. = FALSE)
  }
  verbose <- .verbose_publish(verbose)
  if (!file.exists(path[1])) return(invisible(FALSE))
  if (!dir.exists(path[1])) {
    stop("'", path[1], "' is a file, not a project directory.", call. = FALSE)
  }
  root <- gsub("[\\/]+", "/",
               normalizePath(path[1], winslash = "/", mustWork = TRUE))
  if (!file.exists(fp(root, "energyRt_registry.csv"))) {
    stop("'", root, "' holds no energyRt project (no energyRt_registry.csv) ",
         "and is not deleted.", call. = FALSE)
  }
  wd <- paste0(.project_key(getwd()), "/")
  if (startsWith(wd, paste0(.project_key(root), "/"))) {
    stop("The working directory is inside '", root, "'. setwd() elsewhere ",
         "before deleting the project.", call. = FALSE)
  }

  users <- list_project_users(root)
  users <- users[!users$self, , drop = FALSE]
  sealed <- .project_sealed(root)
  if (!isTRUE(force) && (nrow(users) || length(sealed))) {
    stop("Project '", root, "' is not deleted.",
         if (nrow(users)) {
           paste0("\n  In use by:\n", .project_users_text(users))
         },
         if (length(sealed)) {
           paste0("\n  Sealed entries (", length(sealed), "): ",
                  .brief_list(sealed, 5L))
         },
         "\n  delete_project(path, force = TRUE) deletes it anyway.",
         call. = FALSE)
  }

  was_open <- .project_is_open(root)
  if (was_open) close_project(verbose = FALSE)
  .project_drop_cached(root)
  # the session's own marker, when the project was reached without being the
  # current one
  own <- .project_marker_path(root)
  if (file.exists(own)) unlink(own, force = TRUE)
  gc(verbose = FALSE)

  tmp <- paste0(root, ".deleting-", Sys.getpid())
  if (file.exists(tmp)) unlink(tmp, recursive = TRUE, force = TRUE)
  moved <- suppressWarnings(file.rename(root, tmp))
  if (!isTRUE(moved)) {
    if (was_open) open_project(root, verbose = FALSE)
    .say("project: the folder is held by a process; looking for it")
    stop("Project '", root, "' is not deleted: the folder could not be ",
         "renamed, so a process is holding a file or a working directory ",
         "inside it. Nothing was removed.\n",
         .project_holders_text(.project_holders(root)), call. = FALSE)
  }
  unlink(tmp, recursive = TRUE, force = TRUE)
  if (dir.exists(tmp)) {
    warning("Project '", root, "' was removed, but part of it could not be ",
            "deleted and remains at '", tmp, "'.", call. = FALSE)
  }
  .say("energyRt project deleted: ", .show_path(root))
  invisible(TRUE)
}

# The processes of this user that hold `root`: a working directory inside it,
# or an open file. Working directories are read for every process; open files
# only for the programs in `programs`, a query that takes seconds per process.
# `pids` limits the scan to those processes. `NULL` without the `ps` package.
#' @noRd
.project_holders <- function(root, pids = NULL,
    programs = paste0("^(R|Rscript|Rterm|Rgui|rsession|rsession-utf8|julia|",
                      "gams|gmsgennt|glpsol|highs|cbc|python|python3)",
                      "(\\.exe)?$")) {
  if (!requireNamespace("ps", quietly = TRUE)) return(NULL)
  norm <- function(x) tolower(gsub("[\\\\/]+", "/", x))
  key <- paste0(sub("/+$", "", norm(root)), "/")
  inside <- function(p) startsWith(paste0(norm(p), "/"), key)
  me <- tryCatch(ps::ps_username(ps::ps_handle()), error = function(e) NULL)
  pp <- tryCatch(ps::ps(user = me), error = function(e) NULL)
  empty <- data.frame(pid = integer(), name = character(), what = character(),
                      path = character(), n = integer())
  if (is.null(pp) || !nrow(pp)) return(empty)
  if (!is.null(pids)) pp <- pp[pp$pid %in% as.integer(pids), , drop = FALSE]
  out <- list()
  for (i in seq_len(nrow(pp))) {
    h <- pp$ps_handle[[i]]
    nm <- as.character(pp$name[i])
    cwd <- tryCatch(ps::ps_cwd(h), error = function(e) NA_character_)
    if (length(cwd) == 1L && !is.na(cwd) && inside(cwd)) {
      out[[length(out) + 1L]] <- data.frame(
        pid = pp$pid[i], name = nm, what = "working directory", path = cwd,
        n = 1L)
    }
    if (!grepl(programs, nm, ignore.case = TRUE)) next
    of <- tryCatch(ps::ps_open_files(h), error = function(e) NULL)
    if (is.null(of) || !nrow(of)) next
    p <- as.character(of$path)
    p <- p[!is.na(p)]
    p <- p[inside(p)]
    # the working directory is an open handle too, and is already listed
    if (length(cwd) == 1L && !is.na(cwd)) p <- p[norm(p) != norm(cwd)]
    if (length(p)) {
      out[[length(out) + 1L]] <- data.frame(
        pid = pp$pid[i], name = nm, what = "open file", path = p[1],
        n = length(p))
    }
  }
  if (!length(out)) return(empty)
  do.call(rbind, out)
}

#' @noRd
.project_holders_text <- function(h) {
  if (is.null(h)) {
    return(paste0("  The process is not named: that needs the 'ps' package."))
  }
  if (!nrow(h)) {
    return(paste0("  No holder was found among this user's processes ",
                  "(working directories of all, open files of R and solver ",
                  "programs). A file viewer or another user's process is ",
                  "not seen."))
  }
  self <- h$pid == Sys.getpid()
  paste0("  Held by:\n", paste0(
    "    pid ", h$pid, " ", h$name, if (any(self)) ifelse(self, " (this session)", ""),
    ": ", h$what, " ", gsub("[\\\\/]+", "/", h$path),
    ifelse(h$n > 1L, paste0(" (+", h$n - 1L, " more)"), ""),
    collapse = "\n"))
}

# Refuse to remove a scenario folder while one of its runs is being written by
# another process.
#' @noRd
.scenario_busy_guard <- function(path, what, force = FALSE) {
  if (isTRUE(force)) return(invisible(FALSE))
  live <- .runs_in_flight(path, skip_self = TRUE)
  if (!length(live)) return(invisible(FALSE))
  stop(what, ": ", length(live), " run", if (length(live) > 1L) "s",
       " of the scenario at '", path, "' ",
       if (length(live) > 1L) "are" else "is", " still running: ",
       .brief_list(live),
       ".\n  Wait for it, or clear_run(\"", path, "\", \"", live[1],
       "\") if you know it is gone.", call. = FALSE)
}

# --- sibling projects --------------------------------------------------------#
#
# A project is a folder holding `energyRt_registry.csv`, and its name is the
# folder's. The projects next to the open one are found by listing its parent:
# no list is kept, and nothing is written in a project that is only read.

.project_has_registry <- function(root) {
  file.exists(fp(root, "energyRt_registry.csv"))
}

# folder names compare as the filesystem compares them
.project_name_key <- function(x) {
  if (.Platform$OS.type == "windows") tolower(x) else x
}

#' Projects next to the open one, and scenarios in them
#'
#' @description
#' Project folders kept side by side under one parent can read each other's
#' scenarios by name. `list_projects()` lists them, `project_path()` gives the
#' folder of one, and `scenario_path()` the folder of a scenario in the open
#' project or in a sibling.
#'
#' @details
#' A project is a folder holding `energyRt_registry.csv`; its name is the
#' folder's name. No list of projects is kept: the parent folder of the open
#' project is scanned on every call. The other project is only read, never
#' opened or changed.
#'
#' A scenario of a sibling project is named `"project::scenario"`, or by
#' `project =`; [getScenario()], [load_scenario()] and the
#' `base_year_scenario` argument of [interpolate_model()] take both forms.
#' Giving two different projects at once is an error.
#'
#' @param parent character, the folder whose sub-folders are searched. The
#'   parent of the open project by default.
#' @param project character, a project's name: the name of its folder.
#' @param name character, a scenario name, or `"project::scenario"`.
#' @param model character, the model a scenario belongs to, where the name
#'   alone is shared by several (see [getScenario()]).
#'
#' @return `list_projects()` a tibble, one row per project: `project`, `path`,
#'   `scenarios` (how many are registered) and `open`. `project_path()` and
#'   `scenario_path()` a path.
#' @seealso [open_project()], [getScenario()], [load_registry()]
#' @rdname sibling_projects
#' @export
#' @examples
#' \dontrun{
#' open_project("~/projects/policy")
#' list_projects()
#' scenario_path("electricity::BY2025")
#' scen_BY <- getScenario("electricity::BY2025")
#' scen_BY <- getScenario("BY2025", project = "electricity")
#' }
list_projects <- function(parent = dirname(get_project_root())) {
  stopifnot(is.character(parent), length(parent) == 1L)
  if (!dir.exists(parent)) {
    stop("No directory at '", parent, "'.", call. = FALSE)
  }
  parent <- normalizePath(parent, winslash = "/", mustWork = TRUE)
  d <- list.dirs(parent, recursive = FALSE, full.names = TRUE)
  d <- d[vapply(d, .project_has_registry, logical(1), USE.NAMES = FALSE)]
  d <- sort(gsub("[/]+", "/", chartr(rawToChar(as.raw(92L)), "/", d)))
  n <- vapply(d, function(p) {
    reg <- tryCatch(load_registry(fp(p, "energyRt_registry.csv")),
                    error = function(e) NULL)
    if (is.null(reg)) NA_integer_ else sum(reg$type == "scenario")
  }, integer(1), USE.NAMES = FALSE)
  tibble(project = basename(d), path = d, scenarios = as.integer(n),
         open = vapply(d, .project_is_open, logical(1), USE.NAMES = FALSE))
}

#' @rdname sibling_projects
#' @export
project_path <- function(project) {
  stopifnot(is.character(project), length(project) == 1L, nzchar(project))
  root <- get_project_root()
  if (identical(.project_name_key(basename(root)),
                .project_name_key(project)) && .project_has_registry(root)) {
    return(root)
  }
  known <- list_projects(dirname(root))
  i <- which(.project_name_key(known$project) == .project_name_key(project))
  if (!length(i)) {
    stop("No project '", project, "' next to the open one ('", root, "'). ",
         "Projects found in '", dirname(root), "': ",
         if (nrow(known)) paste(known$project, collapse = ", ") else "(none)",
         ".", call. = FALSE)
  }
  known$path[i[1]]
}

# "project::scenario" and `project =` -> list(project, name, root). `root` is
# NULL for the open project, which resolves through the session's own store
# settings. Only the FIRST `::` separates the two.
#' @noRd
.project_spec <- function(name, project = NULL) {
  stopifnot(is.character(name), length(name) == 1L)
  pre <- NULL
  k <- regexpr("::", name, fixed = TRUE)
  if (k > 0L) {
    pre <- substr(name, 1L, k - 1L)
    rest <- substr(name, k + 2L, nchar(name))
    if (!nzchar(pre) || !nzchar(rest)) {
      stop("'", name, "' is not of the form \"project::scenario\".",
           call. = FALSE)
    }
    name <- rest
  }
  if (!is.null(project)) {
    stopifnot(is.character(project), length(project) == 1L, nzchar(project))
    if (!is.null(pre) &&
        !identical(.project_name_key(pre), .project_name_key(project))) {
      stop("Two projects are named for one scenario: \"", pre, "::", name,
           "\" and `project = \"", project, "\"`.", call. = FALSE)
    }
  }
  project <- project %||% pre
  root <- if (is.null(project)) NULL else project_path(project)
  if (!is.null(root) && .project_is_open(root)) root <- NULL
  list(project = project, name = name, root = root)
}

# The sibling project a scenario folder belongs to, as a name; "" when it is
# in the open project or outside the open project's parent folder.
#' @noRd
.project_of_path <- function(path) {
  if (!length(path) || is.na(path[1]) || !nzchar(path[1])) return("")
  root <- dirname(dirname(normalizePath(path[1], winslash = "/",
                                        mustWork = FALSE)))
  own <- get_project_root()
  if (!.project_has_registry(root) || .project_is_open(root)) return("")
  if (!identical(.project_key(dirname(root)), .project_key(dirname(own)))) {
    return("")
  }
  basename(root)
}

#' @rdname sibling_projects
#' @export
scenario_path <- function(name, project = NULL, model = NULL) {
  sp <- .project_spec(name, project)
  p <- .scenario_resolve(sp$name, model = model, root = sp$root)
  if (is.null(p)) {
    stop("Scenario '", sp$name, "' was not found in ",
         if (is.null(sp$root)) "the open project" else {
           paste0("project '", sp$project, "'")
         }, ".", call. = FALSE)
  }
  p
}
