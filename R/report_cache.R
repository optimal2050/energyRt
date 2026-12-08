# =============================================================================#
# report_cache.R — output locations and skip-if-current for report().
#
# A rendered report is a pure function of (object content, template content,
# render/param arguments, image, levcost identity). The key over those parts
# is stored in a `<file_base>.report.yml` sidecar next to the rendered files;
# a format is re-rendered only when its file is missing or the key changed.
#
# Location: reports of SAVED objects live inside the owning folder
# (`<scenario>/reports/`, `models/<n>@<h8>/reports/`); reports of in-memory
# objects are temporary and land in the project-level `get_reports_path()`
# folder (default `reports/`). An explicit `file =` always wins verbatim and
# still gets a sidecar, so skip-if-current works there too.
# =============================================================================#

# Fallback order: file= > reports_path= arg > owning folder (saved objects
# only) > the reports_path option (temporary tier).
.report_output_base <- function(owner, file, reports_path, stub) {
  stub <- paste0("report_", gsub("[^A-Za-z0-9_]", "_", stub))
  base <- if (!is.null(file)) {
    tools::file_path_sans_ext(file)
  } else if (!is.null(reports_path)) {
    fp(reports_path, stub)
  } else {
    own <- if (!is.null(owner)) .object_store_dir(owner) else NULL
    if (!is.null(own)) fp(own, "reports", stub) else fp(get_reports_path(), stub)
  }
  dir_ <- dirname(base)
  if (!dir.exists(dir_)) dir.create(dir_, recursive = TRUE)
  normalizePath(base, mustWork = FALSE)
}

# The report content key. `args` are the user-supplied knobs (template params,
# render args, cost_unit, ...) normalized like the levcost key; the template
# enters by CONTENT so editing an Rmd re-renders; an image enters by content;
# `levcost_id` is the levcost identity (a cache key or a result hash), NULL
# when the report has no levcost section.
.report_key <- function(engine, object, tmpl, args = list(),
                        image_file = NULL, levcost_id = NULL) {
  a <- if (length(args)) args[order(names(args))] else list()
  norm_one <- function(v) {
    if (isS4(v)) return(object_hash(v))
    if (is.list(v) && !is.data.frame(v)) return(lapply(v, norm_one))
    v
  }
  tmpl_hash <- tryCatch(
    rlang::hash(readChar(tmpl, file.size(tmpl), useBytes = TRUE)),
    error = function(e) tmpl)
  img_hash <- if (!is.null(image_file) && file.exists(image_file)) {
    rlang::hash(readBin(image_file, "raw", file.size(image_file)))
  } else NULL
  rlang::hash(list(engine = engine, ver = 1L, object = object_hash(object),
                   template = tmpl_hash, args = lapply(a, norm_one),
                   image = img_hash, levcost = levcost_id,
                   code = .report_code_id()))
}

# What the installed code looks like, so a report rendered by other code is
# not taken for current. The package cannot tell which of its functions a
# report depends on -- a report reads data through most of them -- so the id
# covers every function and S4 method: formals and body only, which leaves
# out byte code, source references and environments and makes two builds of
# the same source agree. The palette package enters by version. Computed once
# per session.
.report_code_env <- new.env(parent = emptyenv())

#' @noRd
.report_code_id <- function() {
  if (!is.null(.report_code_env$id)) return(.report_code_env$id)
  ns <- asNamespace("energyRt")
  strip <- function(f) {
    if (!is.function(f) || is.primitive(f)) return(NULL)
    f <- utils::removeSource(f)
    list(formals(f), body(f))
  }
  # an S4 method with arguments of its own carries a closure inside its body,
  # which only its text identifies
  text <- function(f) {
    if (!is.function(f)) return(NULL)
    deparse(f, control = c("keepNA", "keepInteger", "niceNames"))
  }
  nms <- sort(ls(ns, all.names = TRUE))
  code <- lapply(nms, function(nm) {
    v <- get(nm, envir = ns, inherits = FALSE)
    if (is.environment(v) && startsWith(nm, ".__T__")) {
      m <- sort(ls(v, all.names = TRUE))
      stats::setNames(lapply(m, function(k) text(get(k, envir = v))), m)
    } else {
      strip(v)
    }
  })
  names(code) <- nms
  pal <- tryCatch(as.character(utils::packageVersion("energypal")),
                  error = function(e) NA_character_)
  .report_code_env$id <- rlang::hash(list(code = code, palette = pal))
  .report_code_env$id
}

.report_sidecar_path <- function(file_base) paste0(file_base, ".report.yml")

.report_sidecar_read <- function(file_base) {
  p <- .report_sidecar_path(file_base)
  if (!file.exists(p)) return(NULL)
  tryCatch(yaml::read_yaml(p), error = function(e) NULL)
}

# TRUE when this format's file exists and the sidecar records the same key.
.report_uptodate <- function(file_base, fmt, key) {
  side <- .report_sidecar_read(file_base)
  if (is.null(side) || !identical(side$key, key)) return(FALSE)
  f <- side$files[[fmt]]
  !is.null(f) && file.exists(fp(dirname(file_base), f))
}

.report_sidecar_write <- function(file_base, key, meta = list(),
                                  files = list()) {
  old <- .report_sidecar_read(file_base)
  # merge: files rendered earlier under the SAME key stay listed
  if (!is.null(old) && identical(old$key, key)) {
    files <- utils::modifyList(old$files %||% list(), files)
  }
  side <- c(list(kind = "report", version = 1L, key = key), meta,
            list(files = files,
                 created = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
                 energyRt_version =
                   as.character(utils::packageVersion("energyRt"))))
  tryCatch(yaml::write_yaml(side, .report_sidecar_path(file_base)),
           error = function(e) {
             warning("report: could not write the sidecar: ",
                     conditionMessage(e), call. = FALSE)
           })
  invisible(side)
}

# The levcost identity term of a report key WITHOUT running levcost: the
# cache key an auto-run would use (so an up-to-date report short-circuits
# before levcost runs), or a content hash of a ready result.
.levcost_call_key <- function(object, lc_dots) {
  .levcost_cache_key(tolower(class(object)[1]), object, lc_dots)
}

.levcost_result_id <- function(levcost) {
  rlang::hash(.levcost_strip_scenario(levcost))
}

# -- listing rendered reports ---------------------------------------------- #

# The `reports/` folders of one store: owners sit one or two levels down,
# depending on the path builder. No recursive walk -- a scenario folder holds
# thousands of run directories.
.report_store_dirs <- function(store, sub = "reports") {
  if (is.null(store) || !dir.exists(store)) return(character(0))
  d <- c(Sys.glob(fp(store, "*", sub)),
         Sys.glob(fp(store, "*", "*", sub)))
  gsub("[\\/]+", "/", d[dir.exists(d)])
}

#' List rendered reports
#'
#' @description
#' Finds the reports [report()] has written, wherever they are. A report lands
#' beside the object it describes -- `scenarios/<scenario>/reports/`,
#' `models/<name>/reports/` -- and only reports of objects held in memory go
#' to the project-level [get_reports_path()] folder, so no single folder holds
#' them all. The listing is read from the `.report.yml` sidecars at call time;
#' nothing is kept in a registry.
#'
#' @param x `NULL` (default) lists every report of the open project. An
#'   energyRt object lists the reports stored with it; a character path lists
#'   one reports directory.
#'
#' @return a tibble, one row per report: `owner_type` (`"scenario"`, `"model"`,
#'   `"repository"`, or `"project"` for the in-memory tier), `owner` (the
#'   owning folder), `report`, `object` and `class` (what the report
#'   describes), `template`, `formats`, `size_mb`, `created` and `file` (the
#'   rendered file, HTML first when several formats exist).
#' @seealso [report()], [clear_report_cache()], [get_reports_path()]
#' @examples
#' \dontrun{
#' list_reports()                     # the whole project
#' list_reports(scen)                 # one scenario
#' browseURL(list_reports()$file[1])
#' }
#' @export
list_reports <- function(x = NULL) {
  empty <- tibble(owner_type = character(0), owner = character(0),
                  report = character(0), object = character(0),
                  class = character(0), template = character(0),
                  formats = character(0), size_mb = numeric(0),
                  created = character(0), file = character(0))
  dirs <- if (is.character(x)) {
    data.frame(type = NA_character_, dir = gsub("[\\/]+", "/", x))
  } else if (!is.null(x)) {
    own <- .object_store_dir(x)
    tp <- if (is(x, "scenario")) "scenario" else
      if (is(x, "model")) "model" else
      if (is(x, "repository")) "repository" else NA_character_
    if (is.null(own)) {
      data.frame(type = "project", dir = get_reports_path())
    } else {
      data.frame(type = tp, dir = fp(own, "reports"))
    }
  } else {
    sc <- .report_store_dirs(get_scenarios_path())
    md <- .report_store_dirs(get_models_path())
    rp <- .report_store_dirs(get_repositories_path())
    data.frame(
      type = c(rep("scenario", length(sc)), rep("model", length(md)),
               rep("repository", length(rp)), "project"),
      dir = c(sc, md, rp, get_reports_path()))
  }
  dirs <- dirs[!is.na(dirs$dir) & dir.exists(dirs$dir), , drop = FALSE]
  rows <- list()
  for (i in seq_len(nrow(dirs))) {
    grp <- .report_groups(dirs$dir[i])
    if (!length(grp)) next
    g <- bind_rows(grp)
    g <- g[!is.na(g$report), , drop = FALSE]
    if (!nrow(g)) next
    fmt1 <- vapply(strsplit(g$formats, ", ", fixed = TRUE), function(f) {
      if ("html" %in% f) "html" else if (length(f)) f[1] else NA_character_
    }, character(1))
    g$file <- ifelse(is.na(fmt1), NA_character_, paste0(g$path, ".", fmt1))
    g$owner_type <- dirs$type[i]
    g$owner <- if (identical(dirs$type[i], "project")) NA_character_ else
      basename(dirname(dirs$dir[i]))
    rows[[length(rows) + 1L]] <- g
  }
  if (!length(rows)) return(empty)
  out <- bind_rows(rows)
  out[, names(empty)]
}

# -- removing rendered reports --------------------------------------------- #

# The report groups in a folder: one per sidecar, plus the files no sidecar
# claims. `reports/` is FLAT -- `<base>.html`, `<base>.pdf`, `<base>.report.yml`
# side by side -- so a report is identified by its sidecar, not by a directory.
.report_groups <- function(dir) {
  ff <- list.files(dir, full.names = TRUE, all.files = TRUE, no.. = TRUE)
  ff <- ff[!dir.exists(ff)]
  side <- ff[endsWith(ff, ".report.yml")]
  rows <- list()
  claimed <- character(0)
  for (sp in side) {
    # suffix strip, no regex: the base name may hold regex metacharacters
    base <- substr(sp, 1L, nchar(sp) - nchar(".report.yml"))
    mf <- tryCatch(yaml::read_yaml(sp), error = function(e) NULL)
    files <- c(sp, ff[startsWith(ff, paste0(base, "."))])
    files <- unique(files)
    claimed <- c(claimed, files)
    rows[[length(rows) + 1L]] <- tibble(
      report = basename(base),
      formats = paste(sort(names(mf$files %||% list())), collapse = ", "),
      size_mb = round(sum(file.size(files), na.rm = TRUE) / 1024^2, 3),
      created = as.character(mf$created %||% ""),
      path = gsub("[\\/]+", "/", base),
      object = as.character(mf$object$name %||% NA_character_)[1],
      class = as.character(mf$object$class %||% NA_character_)[1],
      template = as.character(mf$template %||% NA_character_)[1])
  }
  loose <- setdiff(ff, claimed)
  if (length(loose)) {
    rows[[length(rows) + 1L]] <- tibble(
      report = NA_character_, formats = "",
      size_mb = round(sum(file.size(loose), na.rm = TRUE) / 1024^2, 3),
      created = "",
      path = gsub("[\\/]+", "/", dir))
  }
  attr(rows, "loose") <- loose
  attr(rows, "claimed") <- claimed
  rows
}

#' Delete rendered reports
#'
#' @description
#' Removes the reports [report()] rendered — the files and their
#' `.report.yml` sidecars. **Dry-run by default.** Reports are derived
#' artifacts: the sidecar keys them on the object content, the template and the
#' render arguments, so anything removed here re-renders on demand.
#'
#' @details
#' Where it looks, matching [list_reports()]: with no argument, every reports
#' folder of the open project — those of saved scenarios, models and
#' repositories and the project-level [get_reports_path()] tier; for a saved
#' object, the owning folder's `reports/`; for an object held in memory, the
#' project-level tier; for a character path, that directory.
#'
#' A sealed owner is an archive, and its reports are part of what was
#' archived. Asked for by object, a sealed owner refuses; in a project-wide
#' call it is skipped and reported as `"kept_sealed"`.
#'
#' @param x `NULL` (default) targets every report of the open project. An
#'   energyRt object targets the reports stored with it; a character path
#'   targets one reports directory.
#' @param dry_run logical. `TRUE` (default) lists what would go without
#'   removing it.
#' @param verbose logical. Reports each folder and what was done to it.
#'
#' @return a tibble of report groups (`owner_type`, `owner`, `report`,
#'   `formats`, `size_mb`, `created`, `action`, `path`), visible on a dry run
#'   and invisible otherwise. `action` is `"would_delete"`, `"deleted"` or
#'   `"kept_sealed"`. Files no sidecar claims are listed with `report = NA`
#'   and are removed with the rest of their folder.
#' @seealso [list_reports()], [clear_levcost_cache()], [scenario_artifacts()]
#' @examples
#' \dontrun{
#' clear_report_cache()                        # the whole project, dry run
#' clear_report_cache(scen)                    # one scenario, dry run
#' clear_report_cache(scen, dry_run = FALSE)   # remove them
#' }
#' @export
clear_report_cache <- function(x = NULL, dry_run = TRUE, verbose = isVerbose()) {
  empty <- tibble(owner_type = character(0), owner = character(0),
                  report = character(0), formats = character(0),
                  size_mb = numeric(0), created = character(0),
                  action = character(0), path = character(0))
  dirs <- .report_clear_dirs(x)
  dirs <- dirs[!is.na(dirs$dir) & dir.exists(dirs$dir), , drop = FALSE]
  rows <- list()
  for (i in seq_len(nrow(dirs))) {
    dir <- dirs$dir[i]
    grp <- .report_groups(dir)
    if (!length(grp)) next
    out <- bind_rows(grp)
    out$owner_type <- dirs$type[i]
    out$owner <- dirs$owner[i]
    sealed <- .report_owner_sealed(dirs$type[i], dirname(dir))
    out$action <- if (sealed) "kept_sealed" else
      if (dry_run) "would_delete" else "deleted"
    if (!dry_run && !sealed) {
      unlink(c(attr(grp, "claimed"), attr(grp, "loose")), force = TRUE)
      # a folder that held nothing else goes with them
      if (!length(list.files(dir, all.files = TRUE, no.. = TRUE))) {
        unlink(dir, recursive = TRUE, force = TRUE)
      }
    }
    if (isTRUE(verbose)) {
      n <- sum(!is.na(out$report))
      .say(if (is.na(dirs$owner[i])) "project reports" else
             paste0(dirs$type[i], " '", dirs$owner[i], "'"),
           ": ", n, " report", if (n == 1L) "" else "s", " (",
           round(sum(out$size_mb, na.rm = TRUE), 2), " MB) ",
           switch(out$action[1], kept_sealed = "kept, the owner is sealed",
                  would_delete = "would be removed", deleted = "removed"))
    }
    rows[[length(rows) + 1L]] <- out
  }
  if (!length(rows)) {
    if (isTRUE(verbose)) .say("No reports found.")
    return(if (dry_run) empty else invisible(empty))
  }
  out <- bind_rows(rows)[, names(empty)]
  if (isTRUE(verbose)) {
    gone <- out[out$action != "kept_sealed", , drop = FALSE]
    mb <- round(sum(gone$size_mb, na.rm = TRUE), 2)
    n <- sum(!is.na(gone$report))
    if (dry_run) {
      .say("Dry run - nothing deleted: ", n, " report", if (n == 1L) "" else "s",
           " (", mb, " MB) in ", length(rows), " folder",
           if (length(rows) == 1L) "" else "s",
           "; clear_report_cache(dry_run = FALSE) to remove.")
    } else {
      .say("Removed ", n, " report", if (n == 1L) "" else "s", " (", mb,
           " MB).")
    }
  }
  if (dry_run) out else invisible(out)
}

# The reports folders a clear_report_cache() call targets, with their owners.
# An object's own seal is checked here, where the object is at hand, so asking
# for a sealed owner by name is refused.
#' @noRd
.report_clear_dirs <- function(x) {
  one <- function(type, owner, dir) {
    data.frame(type = type, owner = owner, dir = gsub("[\\/]+", "/", dir),
               stringsAsFactors = FALSE)
  }
  if (is.character(x)) return(one(NA_character_, NA_character_, x))
  if (is.null(x)) {
    sc <- .report_store_dirs(get_scenarios_path())
    md <- .report_store_dirs(get_models_path())
    rp <- .report_store_dirs(get_repositories_path())
    own <- c(sc, md, rp)
    return(one(c(rep("scenario", length(sc)), rep("model", length(md)),
                 rep("repository", length(rp)), "project"),
               c(basename(dirname(own)), NA_character_),
               c(own, get_reports_path() %||% NA_character_)))
  }
  own <- .object_store_dir(x)
  if (is.null(own)) {
    return(one("project", NA_character_, get_reports_path() %||% NA_character_))
  }
  tp <- if (is(x, "scenario")) "scenario" else
    if (is(x, "model")) "model" else
    if (is(x, "repository")) "repository" else NA_character_
  # a scenario's reports come from its runs: its outputs seal applies
  if (identical(tp, "scenario")) {
    .scenario_seal_guard(x, "outputs")
  } else if (!is.na(tp)) {
    .seal_guard(.entry_manifest(tp, own), tp, x@name,
                .entry_kinds()[[tp]]$unseal)
  }
  one(tp, basename(own), fp(own, "reports"))
}

#' @noRd
.report_owner_sealed <- function(type, owner_dir) {
  if (is.na(type) || !type %in% c("scenario", "model", "repository")) {
    return(FALSE)
  }
  mf <- .entry_manifest(type, owner_dir)
  if (is.null(mf)) return(FALSE)
  if (identical(type, "scenario")) {
    isTRUE(.scenario_seal_state(mf)$outputs)
  } else {
    isTRUE(mf$sealed)
  }
}
