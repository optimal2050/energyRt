# =========================================================================== #
# model_size.R  —  size() for energyRt objects; for an interpolated scenario the
# size of the problem and the result of folding.
#
# Reports, for `scen@modInp`:
#   * total value-parameter rows (numpar + bounds) and the top-N parameters,
#   * an estimate of the model's #variables / #constraints from the row counts of
#     the variable-gating (`gates_var`) and equation-gating (`gates_eq`) maps in
#     the mapping spec (a variable/equation instance exists per gating-map tuple),
#   * what folding saved: the folded row total vs the equivalent unfolded total
#     (each wildcard re-expanded over its membership), plus how many parameters
#     fold on each dimension.
#
# Non-zeros are out of scope (they need the assembled constraint matrix / solver
# output, not the modInp). Surfaced standalone (`size()` + print method),
# by `summary(scenario)`, and at the end of a `verbose` `interp_mod()` run.
# =========================================================================== #

# Row count of a parameter. For an on-disk parameter the count is taken from the
# dimensions recorded at save time, so the data itself is never read.
#
# The stamp is only authoritative while the data IS in the store, which is why
# `isOnDisk()` gates it. A parameter can be written, stamped, then emptied and
# un-marked by a later interpolation pass -- measured on `tm_weather`, where
# `mStorageDurationLo` keeps a 4-row stamp with no store directory and an empty
# slot -- and an ungated stamp then reports rows that no longer exist. For a
# parameter held in memory the table is in the slot, so reading it costs
# nothing.
.ms_rows <- function(p) {
  if (.rule_only(p)) {
    return(as.integer(p@misc$rule_rows %||% .rule_count(p@misc$rule)))
  }
  nv <- if (isOnDisk(p)) {
    tryCatch(p@misc$onDisk$data$dim[1], error = function(e) NULL)
  } else {
    NULL
  }
  if (!is.null(nv) && length(nv) == 1L && !is.na(nv) && nv >= 0) return(as.integer(nv))
  d <- get_data_slot(p)
  if (is.null(d)) 0L else nrow(d)
}

# Total rows of the value parameters (numpar + bounds). Used by `interp_mod` to
# record the pre-fold total (so the exact fold saving is known) and by `size()`.
.value_param_rows <- function(scen) {
  P <- scen@modInp@parameters
  sum(vapply(names(P), function(nm) {
    p <- P[[nm]]
    if (is.null(p) || !as.character(p@type) %in% c("numpar", "bounds")) return(0L)
    .ms_rows(p)
  }, integer(1)))
}

# The optimisation problem an interpolated scenario holds: parameter rows, the
# variable / constraint estimate and the fold saving. No memory or disk scan,
# so it is cheap enough for the interpolation summary.
#' @noRd
.scenario_size <- function(object, top_n = 15L) {
  P <- object@modInp@parameters
  spec <- tryCatch(load_mapping_spec(), error = function(e) list())

  nm    <- names(P)
  type  <- vapply(nm, function(x) if (is.null(P[[x]])) NA_character_ else
    as.character(P[[x]]@type), character(1))
  rows  <- vapply(nm, function(x) if (is.null(P[[x]])) 0L else .ms_rows(P[[x]]),
                  integer(1))
  is_val <- type %in% c("numpar", "bounds")

  # --- variable / constraint estimate from gating-map row counts -------------- #
  # Variables are counted PER VARIABLE, from each one's own gating map. Counting
  # per map instead (as this did) adds a map's rows once however many variables
  # it gates -- and `mvStorageLevel` gates three (vStorageInp, vStorageOut,
  # vStorageLevel) while `mvTechRetiredStock` gates two, so a storage-heavy
  # model was understated by a wide margin.
  n_var <- 0L
  for (v in .variables) {
    if (!nzchar(v$gate)) next
    r <- rows[[v$gate]]
    if (!is.null(r) && !is.na(r)) n_var <- n_var + r
  }
  # An unconditional variable exists over the full product of its dims; the only
  # one is the scalar objective.
  n_var <- n_var + sum(vapply(.variables, function(v)
    !nzchar(v$gate) && length(v$dimSets) == 0L, logical(1)))

  n_con <- 0L
  for (x in nm[type == "map"]) {
    sp <- spec[[x]]; if (is.null(sp)) next
    if (length(sp$gates_eq) && any(nzchar(sp$gates_eq))) n_con <- n_con + rows[[x]]
  }

  # --- fold result ------------------------------------------------------------ #
  # How many value parameters carry a wildcard on each foldable dim.
  fold_by_dim <- stats::setNames(integer(length(.foldable_dims)), .foldable_dims)
  for (x in nm[is_val]) {
    d <- as.data.frame(get_data_slot(P[[x]]))
    if (nrow(d) == 0) next
    for (dd in intersect(.foldable_dims, names(d))) {
      if (any(is.na(d[[dd]]) | is_any(d[[dd]]))) fold_by_dim[[dd]] <- fold_by_dim[[dd]] + 1L
    }
  }
  folded_total <- sum(rows[is_val])
  # Exact saving of the fold STEP: interp_mod records the value-parameter total
  # just before `fold_parameters` (R/fold.R). NULL for an unfolded build
  # or a scenario loaded without the record -> report no saving.
  rb <- object@misc$fold_rows_before
  before_fold <- if (!is.null(rb) && length(rb) == 1L && !is.na(rb) && rb >= folded_total)
    as.integer(rb) else NA_integer_

  ord <- order(rows[is_val], decreasing = TRUE)
  top <- data.frame(parameter = nm[is_val][ord], rows = rows[is_val][ord],
                    type = type[is_val][ord], stringsAsFactors = FALSE)

  structure(list(
    name           = object@name,
    n_param        = sum(is_val),
    n_map          = sum(type == "map"),
    n_set          = sum(type == "set"),
    param_rows     = folded_total,
    before_fold    = before_fold,
    rows_saved     = if (is.na(before_fold)) NA_integer_ else before_fold - folded_total,
    n_var_est      = n_var,
    n_con_est      = n_con,
    fold_by_dim    = fold_by_dim[fold_by_dim > 0],
    top            = utils::head(top, top_n)
  ), class = c("scenario_size", "energyRt_size"))
}

# Rows of every data.frame slot of a declared object. A slot whose table was
# moved to disk is empty in the object; its row count is the one recorded at
# save time.
#' @noRd
.size_slot_rows <- function(object) {
  sn <- methods::slotNames(object)
  od <- if ("misc" %in% sn) object@misc$onDisk else NULL
  rows <- integer()
  for (s in setdiff(sn, "misc")) {
    v <- methods::slot(object, s)
    if (!is.data.frame(v)) next
    n <- od[[s]]$dim[1]
    rows[[s]] <- if (length(n) == 1L && !is.na(n)) as.integer(n) else nrow(v)
  }
  rows
}

# Every declared object of a model or repository, nested repositories opened.
#' @noRd
.size_objects <- function(object) {
  out <- list()
  for (o in object@data) {
    out <- c(out, if (is(o, "repository")) .size_objects(o) else list(o))
  }
  out
}

# Objects and declared rows by class.
#' @noRd
.size_by_class <- function(objects) {
  if (!length(objects)) {
    return(data.frame(class = character(), objects = integer(),
                      rows = integer(), stringsAsFactors = FALSE))
  }
  cls <- vapply(objects, function(o) class(o)[1], character(1))
  rws <- vapply(objects, function(o) sum(.size_slot_rows(o)), numeric(1))
  data.frame(class = sort(unique(cls)),
             objects = as.integer(table(cls)[sort(unique(cls))]),
             rows = as.numeric(tapply(rws, cls, sum)[sort(unique(cls))]),
             stringsAsFactors = FALSE)
}

# Bytes of the folder an object was saved to; NA when it has none.
#' @noRd
.size_disk <- function(object) {
  p <- getObjPath(object)
  if (!length(p) || is.na(p[1]) || !nzchar(p[1]) || !dir.exists(p[1])) {
    return(NA_real_)
  }
  dir_size(p[1], missing = "zero")
}

#' @noRd
.size_new <- function(object, dims = NULL, tables = NULL, extra = list()) {
  nm <- tryCatch(as.character(object@name), error = function(e) character())
  cls <- class(object)[1]
  structure(c(list(
    name = if (length(nm)) nm[1] else "",
    class = cls,
    memory = as.numeric(utils::object.size(object)),
    disk = .size_disk(object),
    in_memory = isInMemory(object),
    dims = dims,
    tables = tables
  ), extra), class = c(paste0(cls, "_size"), "energyRt_size"))
}

#' @noRd
.size_declared <- function(object, ...) {
  rows <- .size_slot_rows(object)
  rows <- sort(rows[rows > 0], decreasing = TRUE)
  .size_new(object,
            dims = c(tables = length(rows), rows = sum(rows)),
            tables = data.frame(slot = names(rows), rows = as.integer(rows),
                                stringsAsFactors = FALSE))
}

#' @noRd
.size_default <- function(object, level1 = FALSE, units = "auto", sort = TRUE,
                          decreasing = FALSE, byteTol = 0, asNumeric = FALSE,
                          ...) {
  parts <- if (!level1) NULL else if (isS4(object)) {
    sn <- methods::slotNames(object)
    stats::setNames(lapply(sn, function(z) methods::slot(object, z)), sn)
  } else if (is.list(object)) object else NULL
  if (is.null(parts)) {
    b <- utils::object.size(object)
    return(if (asNumeric) as.numeric(b) else format(b, units = units))
  }
  val <- lapply(parts, utils::object.size)
  b <- vapply(val, as.numeric, numeric(1))
  if (sort) {
    ii <- order(b, decreasing = decreasing)
    val <- val[ii]
    b <- b[ii]
  }
  out <- if (asNumeric) as.list(b) else lapply(val, format, units = units)
  out[b >= byteTol]
}

#' Size of an object
#'
#' What an object holds and what it takes: memory, the folder it was saved to,
#' and the dimensions that matter for its class.
#'
#' | class | reported |
#' |---|---|
#' | `scenario` | the optimisation problem: parameter rows, estimated variables and constraints, the fold saving, the largest parameters |
#' | `model` | regions, timeslices, milestone years, objects and declared rows by class |
#' | `repository` | objects and declared rows by class |
#' | `technology`, `storage`, `trade`, `supply`, `demand`, `import`, `export`, `commodity`, `weather`, `constraint`, `costs`, `tax`, `subsidy` | rows of each declared table |
#' | `calendar` | timeslices by timeframe |
#' | `horizon` | years and milestone years |
#' | anything else | the memory footprint, as text |
#'
#' A scenario has to be interpolated for its problem to be measured; the
#' variable and constraint counts are estimates read from the mapping tables,
#' before any solver presolve. Rows of a table that was moved to disk are the
#' count recorded when it was saved, so nothing is read back.
#'
#' @param object an energyRt object, or any R object.
#' @param top_n for a scenario, the number of largest parameters to list.
#' @param level1 for other R objects: report each slot or list element.
#' @param units for other R objects: the unit of the footprint, `"auto"` by
#'   default.
#' @param sort,decreasing for other R objects with `level1`: order the parts
#'   by size.
#' @param byteTol for other R objects with `level1`: drop parts below this
#'   many bytes.
#' @param asNumeric for other R objects: return bytes instead of text.
#' @param ... passed to methods.
#' @return For an energyRt object, a list of class `energyRt_size` with
#'   `name`, `class`, `memory` and `disk` (bytes; `disk` is `NA` for an object
#'   that was not saved), `in_memory`, `dims` (named counts) and `tables` (a
#'   data.frame); a scenario adds `param_rows`, `n_var_est`, `n_con_est`,
#'   `before_fold`, `rows_saved`, `fold_by_dim` and `top`. For any other
#'   object, the footprint as text.
#' @examples
#' topia_elc <- topia$modules$electricity
#' size(topia_elc$repo)
#' size(topia_elc$repo@data$ECOA)
#' size(topia$modules$calendars$d365_h24)
#'
#' \donttest{
#' mod <- newModel("TOPIA", data = topia_elc$repo,
#'                 calendar = topia$modules$calendars$d365_h24_1dps,
#'                 region = topia_elc$regions,
#'                 horizon = topia$modules$horizons$BY2025_50_by10,
#'                 discount = 0.05)
#' mod <- setGeoscale(mod, topia_elc$geoscale)
#' size(mod)
#'
#' scen <- interpolate_model(mod, name = "EX")
#' size(scen, top_n = 5)
#' }
#' @aliases size,technology-method size,storage-method size,trade-method size,supply-method size,demand-method size,import-method size,export-method size,commodity-method size,weather-method size,constraint-method size,costs-method size,tax-method size,subsidy-method
#' @family model size
#' @export
setGeneric("size", function(object, ...) standardGeneric("size"))

#' @rdname size
#' @export
setMethod("size", "ANY", .size_default)

#' @rdname size
#' @export
setMethod("size", "scenario", function(object, top_n = 15L, ...) {
  if (is.null(object@modInp) || !length(object@modInp@parameters)) {
    stop("Scenario '", object@name, "' is not interpolated, so there is no ",
         "problem to measure: run interpolate_model() first.", call. = FALSE)
  }
  ps <- unclass(.scenario_size(object, top_n = top_n))
  .size_new(object,
            dims = c(parameters = ps$n_param, maps = ps$n_map, sets = ps$n_set),
            tables = ps$top,
            extra = ps[setdiff(names(ps), "name")])
})

#' @rdname size
#' @export
setMethod("size", "model", function(object, ...) {
  cal <- tryCatch(getCalendar(object), error = function(e) NULL)
  hor <- tryCatch(getHorizon(object), error = function(e) NULL)
  tab <- .size_by_class(.size_objects(object))
  .size_new(object,
            dims = c(regions = length(object@config@region),
                     timeslices = if (is.null(cal)) 0L else
                       max(0L, as.integer(cal@timeslices_in_frame)),
                     milestone_years = if (is.null(hor)) 0L else
                       NROW(hor@intervals),
                     objects = sum(tab$objects), rows = sum(tab$rows)),
            tables = tab)
})

#' @rdname size
#' @export
setMethod("size", "repository", function(object, ...) {
  tab <- .size_by_class(.size_objects(object))
  .size_new(object, dims = c(objects = sum(tab$objects), rows = sum(tab$rows)),
            tables = tab)
})

#' @rdname size
#' @export
setMethod("size", "calendar", function(object, ...) {
  n <- object@timeslices_in_frame
  .size_new(object, dims = c(timeframes = length(n),
                             timeslices = max(0L, as.integer(n))),
            tables = data.frame(timeframe = names(n) %||% character(),
                                timeslices = as.integer(n),
                                stringsAsFactors = FALSE))
})

#' @rdname size
#' @export
setMethod("size", "horizon", function(object, ...) {
  .size_new(object, dims = c(years = length(object@period),
                             milestone_years = NROW(object@intervals)))
})

for (.cl in c("technology", "storage", "trade", "supply", "demand", "import",
              "export", "commodity", "weather", "constraint", "costs", "tax",
              "subsidy")) {
  setMethod("size", .cl, .size_declared)
}
rm(.cl)

#' @method print energyRt_size
#' @export
print.energyRt_size <- function(x, tables = TRUE, ...) {
  mb <- function(b) format(structure(b, class = "object_size"), units = "auto")
  num <- function(v) format(v, big.mark = ",", scientific = FALSE, trim = TRUE)
  cat(sprintf("size: %s '%s'\n", x$class %||% "scenario", x$name))
  if (!is.null(x$memory)) {
    cat(sprintf("  memory     : %s%s\n", mb(x$memory),
                if (isTRUE(x$in_memory)) "" else "  (tables on disk)"))
  }
  if (!is.null(x$disk) && !is.na(x$disk)) {
    cat(sprintf("  on disk    : %s\n", mb(x$disk)))
  }
  if (is.null(x$dims) && !is.null(x$n_param)) {
    x$dims <- c(parameters = x$n_param, maps = x$n_map, sets = x$n_set)
    x$tables <- x$top
  }
  if (length(x$dims)) {
    cat(sprintf("  dimensions : %s\n",
                paste(num(x$dims), gsub("_", " ", names(x$dims)),
                      collapse = ", ")))
  }
  if (!is.null(x$param_rows)) {
    if (!is.na(x$before_fold)) {
      pct <- if (x$before_fold > 0) {
        sprintf(" = %.0f%%", 100 * x$rows_saved / x$before_fold)
      } else {
        ""
      }
      cat(sprintf("  param rows : %s  (fold step: %s -> %s, saved %s%s)\n",
                  num(x$param_rows), num(x$before_fold), num(x$param_rows),
                  num(x$rows_saved), pct))
    } else {
      cat(sprintf("  param rows : %s\n", num(x$param_rows)))
    }
    if (length(x$fold_by_dim)) {
      cat(sprintf("  folded dims: %s\n",
                  paste(names(x$fold_by_dim), x$fold_by_dim, sep = "=",
                        collapse = "  ")))
    }
    cat(sprintf("  estimate   : ~%s variables, ~%s constraints (from gating maps)\n",
                num(x$n_var_est), num(x$n_con_est)))
    if (isTRUE(tables)) cat("  top parameters by rows:\n")
  }
  tb <- x$tables
  if (isTRUE(tables) && !is.null(tb) && nrow(tb)) {
    isn <- vapply(tb, is.numeric, logical(1))
    hdr <- sum(isn) > 1L
    out <- format(c(if (hdr) "", as.character(tb[[1]])))
    for (nm in names(tb)[isn]) {
      out <- paste(out, format(c(if (hdr) nm, num(tb[[nm]])),
                               justify = "right"), sep = "  ")
    }
    cat(paste0("    ", out, "\n"), sep = "")
  }
  invisible(x)
}
#' Compare interpolation settings (size & build time) for a model
#'
#' Interpolates `mod` in memory under each of several setting combinations and
#' tabulates how big the resulting model is: total value-parameter rows, the
#' parameter / map / set counts, the variable & constraint estimate (from
#' [size()]), the in-memory size, and the build time. A quick way to see
#' how `fold` / `sparse` / `prune` trade off model size and speed before
#' committing to a solve.
#'
#' All builds use `ondisk = FALSE` (so sizes are measured in memory and are
#' directly comparable) and `overwrite = TRUE`.
#'
#' @param object a `model`.
#' @param settings a *named* list of setting combinations; each element is a list
#'   of arguments forwarded to [interpolate_model()], e.g.
#'   `list(fold = TRUE, sparse = TRUE, prune = TRUE)`. When `NULL` a default grid
#'   (dense / sparse / sparse+prune / fold+sparse+prune / fold-all) is used.
#' @param ... arguments forwarded to EVERY `interp_mod()` call, e.g.
#'   `horizon = newHorizon(period = 2024)`.
#' @param name base scenario name; each build is `"<name>_<setting>"`.
#' @param verbose forwarded to [interpolate_model()] (per-build progress).
#' @param top_n number of largest parameters to keep per build.
#' @param keep_scen if `TRUE`, the interpolated scenarios are returned in
#'   `$scen` (handy to feed a later solve step). Off by default to save memory.
#'
#' @return an object of class `interp_settings_cmp`: a list with
#'   * `summary` — one row per setting (ok, seconds, mb, param_rows, counts,
#'     variable/constraint estimates, error),
#'   * `top` — wide data.frame of the largest parameters' row counts per setting,
#'   * `details` — named list of per-build [size()] objects,
#'   * `scen` — named list of scenarios when `keep_scen = TRUE`,
#'   * `settings` — the settings grid used.
#'
#' @examples
#' \dontrun{
#' cmp <- compare_interp_settings(mod, horizon = newHorizon(period = 2024))
#' cmp                       # prints the comparison table
#' # custom grid:
#' compare_interp_settings(mod,
#'   settings = list(
#'     none    = list(fold = FALSE, sparse = FALSE, prune = FALSE),
#'     all     = list(fold = c("region","timeslice","year","comm","tech","stg","trade"),
#'                    sparse = TRUE, prune = TRUE)),
#'   horizon = newHorizon(period = 2024))
#' }
#' @seealso [size()], [interpolate_model()]
#' @export
compare_interp_settings <- function(object, settings = NULL, ...,
                                    name = "cmp", verbose = FALSE,
                                    top_n = 12L, keep_scen = FALSE) {
  if (is.null(settings)) {
    settings <- list(
      dense             = list(fold = FALSE, sparse = FALSE, prune = FALSE),
      sparse            = list(fold = FALSE, sparse = TRUE,  prune = FALSE),
      sparse_prune      = list(fold = FALSE, sparse = TRUE,  prune = TRUE),
      fold_sparse_prune = list(fold = TRUE,  sparse = TRUE,  prune = TRUE),
      foldall_sparse_prune = list(
        fold = c("region", "timeslice", "year", "comm", "tech", "stg", "trade"),
        sparse = TRUE, prune = TRUE)
    )
  }
  if (is.null(names(settings)) || any(!nzchar(names(settings)))) {
    names(settings) <- paste0("set", seq_along(settings))
  }
  dots <- list(...)

  details <- list()
  scens   <- list()
  rows    <- list()
  for (k in seq_along(settings)) {
    nm  <- names(settings)[k]
    arg <- settings[[k]]
    if (isTRUE(verbose)) .say("interp [", nm, "] ...")
    t0  <- Sys.time()
    scen <- tryCatch(
      do.call(interpolate_model, c(
        list(object, name = paste0(name, "_", nm), ondisk = FALSE,
             overwrite = TRUE, verbose = verbose),
        arg, dots
      )),
      error = function(e) e
    )
    secs <- round(as.numeric(difftime(Sys.time(), t0, units = "secs")), 2)
    if (inherits(scen, "error")) {
      rows[[nm]] <- data.frame(
        setting = nm, ok = FALSE, seconds = secs, mb = NA_real_,
        param_rows = NA_integer_, n_param = NA_integer_, n_map = NA_integer_,
        n_set = NA_integer_, n_var_est = NA_integer_, n_con_est = NA_integer_,
        error = conditionMessage(scen), stringsAsFactors = FALSE)
      next
    }
    ms <- .scenario_size(scen, top_n = top_n)
    details[[nm]] <- ms
    if (isTRUE(keep_scen)) scens[[nm]] <- scen
    rows[[nm]] <- data.frame(
      setting = nm, ok = TRUE, seconds = secs,
      mb = round(as.numeric(utils::object.size(scen@modInp)) / 1024^2, 1),
      param_rows = ms$param_rows, n_param = ms$n_param, n_map = ms$n_map,
      n_set = ms$n_set, n_var_est = ms$n_var_est, n_con_est = ms$n_con_est,
      error = NA_character_, stringsAsFactors = FALSE)
  }
  summary <- do.call(rbind, rows)
  rownames(summary) <- NULL

  # Wide table of the largest parameters' rows across builds, ordered by the
  # biggest row count any build produced for that parameter.
  top <- NULL
  if (length(details)) {
    allp <- unique(unlist(lapply(details, function(d) d$top$parameter)))
    top  <- data.frame(parameter = allp, stringsAsFactors = FALSE)
    for (nm in names(details)) {
      d <- details[[nm]]
      top[[nm]] <- d$top$rows[match(allp, d$top$parameter)]
    }
    mx <- apply(top[, -1, drop = FALSE], 1,
                function(z) suppressWarnings(max(z, na.rm = TRUE)))
    top <- top[order(-mx), , drop = FALSE]
    rownames(top) <- NULL
  }

  structure(list(summary = summary, top = top, details = details,
                 scen = if (isTRUE(keep_scen)) scens else NULL,
                 settings = settings),
            class = "interp_settings_cmp")
}

#' @method print interp_settings_cmp
#' @export
print.interp_settings_cmp <- function(x, top = 12L, ...) {
  cat("interp settings comparison\n")
  print(x$summary, row.names = FALSE)
  if (!is.null(x$top) && nrow(x$top) > 0) {
    cat("\ntop parameters (rows) per setting:\n")
    print(utils::head(x$top, top), row.names = FALSE)
  }
  invisible(x)
}

#' Compare interpolation settings AND solvers for a model
#'
#' Interpolates `mod` under each setting combination (via
#' [compare_interp_settings()]) and then solves every build with each supplied
#' solver option, tabulating the objective, solve time and status. Because the
#' solution must not depend on storage settings, the objective should be
#' identical across `fold` / `sparse` / `prune` for a given solver -- the print
#' method flags any per-solver disagreement.
#'
#' @param object a `model`.
#' @param settings a named list of `interp_mod()` setting combinations (see
#'   [compare_interp_settings()]); `NULL` uses the default grid.
#' @param solvers a list of solver-option objects, e.g.
#'   `list(solver_options$glpk, solver_options$julia_highs)`. Names are taken
#'   from the list names when present, otherwise from each option's `$name`.
#' @param ... forwarded to every `interp_mod()` build (e.g.
#'   `horizon = newHorizon(period = 2024)`).
#' @param name base scenario name.
#' @param verbose forwarded to `interp_mod()`.
#' @param solver.dir external solver working directory (passed to
#'   [solve_scenario()]); `NULL` solves into each scenario's own run directory.
#'
#' @return an object of class `solve_settings_cmp`: `summary` (one row per
#'   setting x solver: ok, seconds, objective, error), `interp` (the interp-size
#'   table), plus `top` / `details` from the interpolation comparison.
#'
#' @examples
#' \dontrun{
#' compare_solve_settings(mod,
#'   solvers = list(solver_options$glpk),
#'   horizon = newHorizon(period = 2024))
#' }
#' @seealso [compare_interp_settings()], [solve_scenario()], [size()]
#' @export
compare_solve_settings <- function(object, settings = NULL, solvers, ...,
                                   name = "cmp", verbose = FALSE,
                                   solver.dir = NULL) {
  if (!is.list(solvers) || length(solvers) == 0) {
    stop("`solvers` must be a non-empty list, e.g. list(solver_options$glpk).")
  }
  snames <- names(solvers)
  if (is.null(snames)) snames <- rep("", length(solvers))
  for (i in seq_along(solvers)) {
    if (!nzchar(snames[i])) {
      lab <- tryCatch(solvers[[i]]$name, error = function(e) NULL)
      snames[i] <- if (is.null(lab) || !nzchar(lab)) paste0("solver", i) else lab
    }
  }

  # Interpolate every setting once, keeping the scenarios to solve.
  ic <- compare_interp_settings(object, settings, ..., name = name,
                                verbose = verbose, keep_scen = TRUE)

  rows <- list()
  for (st in names(ic$scen)) {
    scen <- ic$scen[[st]]
    for (i in seq_along(solvers)) {
      sv <- solvers[[i]]
      sl <- snames[i]
      if (isTRUE(verbose)) .say("solve [", st, " x ", sl, "] ...")
      t0 <- Sys.time()
      res <- tryCatch(
        solve_scenario(scen, solver = sv, force = TRUE, solver.dir = solver.dir),
        error = function(e) e)
      secs <- round(as.numeric(difftime(Sys.time(), t0, units = "secs")), 2)
      if (inherits(res, "error")) {
        rows[[length(rows) + 1L]] <- data.frame(
          setting = st, solver = sl, ok = FALSE, seconds = secs,
          objective = NA_real_, error = conditionMessage(res),
          stringsAsFactors = FALSE)
      } else {
        obj <- tryCatch(getData(res, "vObjective", merge = TRUE)$value[1],
                        error = function(e) NA_real_)
        rows[[length(rows) + 1L]] <- data.frame(
          setting = st, solver = sl, ok = TRUE, seconds = secs,
          objective = obj, error = NA_character_, stringsAsFactors = FALSE)
      }
    }
  }
  summary <- do.call(rbind, rows)
  rownames(summary) <- NULL

  structure(list(summary = summary, interp = ic$summary,
                 top = ic$top, details = ic$details),
            class = "solve_settings_cmp")
}

#' @method print solve_settings_cmp
#' @export
print.solve_settings_cmp <- function(x, ...) {
  cat("solve settings comparison\n")
  print(x$summary, row.names = FALSE)
  # Objective invariance: per solver, the objective must not vary with storage
  # settings (fold/sparse/prune). Flag any disagreement (numeric tolerance).
  ok <- x$summary[x$summary$ok & !is.na(x$summary$objective), , drop = FALSE]
  if (nrow(ok) > 0) {
    cat("\nobjective by solver (should match across settings):\n")
    for (sl in unique(ok$solver)) {
      v <- ok$objective[ok$solver == sl]
      tag <- if (length(v) > 1 &&
                 diff(range(v)) > 1e-6 * max(1, abs(stats::median(v)))) {
        "  <-- DIFFER!"
      } else {
        ""
      }
      cat(sprintf("  %-14s %s%s\n", sl,
                  paste(format(v, digits = 8), collapse = "  "), tag))
    }
  }
  invisible(x)
}

# =========================================================================== #
# Coefficient-range audit of a written LP.
# glpsol re-emits the written GLPK model as free MPS (`--check --wfreemps`),
# whose row and column names keep the equation / variable family and the index
# tuple (`eqTechAfUp[TPP,R1,2020,ANNUAL]`). The non-zeros are summarised per
# equation family: the |a_ij| range, the widest row (max / min |a_ij| within
# one row) and the (variable family, coefficient) pair at each end of it.
# Solvers scale rows and columns, so the per-row ratio is what a solver has to
# absorb; the global range is context. The objective row is reported as the
# family "objective".
# =========================================================================== #

#' Coefficient-range audit of a written model
#'
#' Writes the scenario for GLPK (or reads an already written run directory /
#' free-MPS file), has `glpsol` re-emit the constraint matrix as free MPS, and
#' summarises the non-zero coefficients per constraint family: the range of
#' `|a_ij|`, the widest row and the variable families at each end of it. Wide
#' rows come from unit choices (a capacity in MW against an hourly activity
#' share, `1 / pTimesliceShare` on a ramp), and the table shows which constraints
#' carry them before a solver has to scale them away.
#'
#' @param x an interpolated `scenario`, a directory holding `energyRt.mod` +
#'   `energyRt.dat`, or the path of a free-MPS file.
#' @param solver.dir directory to write the scenario into (default: a
#'   temporary directory). Ignored when `x` is a path.
#' @param ratio a row whose `max |a_ij| / min |a_ij|` exceeds this is counted
#'   as wide.
#' @param keep keep the non-zero triplets in `$entries` (row, col, value).
#' @return an object of class `coefficient_audit` with `$summary` (matrix
#'   size, global range and the count of values below the tiny threshold),
#'   `$families` (one row per constraint family), `$variables` (one row per
#'   variable family), `$decades` (count of coefficients per power of ten),
#'   `$rhs` (the right-hand side's count and range, `NULL` when the model has
#'   none), `$entries` (the non-zero triplets, when `keep = TRUE`) and
#'   `$source` (the MPS file read).
#' @examples
#' \dontrun{
#' scen <- interpolate_model(mod, name = "audit")
#' au <- audit_coefficients(scen)
#' au
#' au$families[order(-au$families$ratio_max), ]
#' }
#' @family model size
#' @export
audit_coefficients <- function(x, solver.dir = NULL, ratio = 1e6,
                               keep = FALSE) {
  mps <- if (is.character(x)) {
    if (dir.exists(x)) .write_matrix_glpk(x)
    else if (file.exists(x)) x
    else stop("`x` is neither a directory nor a file: ", x, call. = FALSE)
  } else if (is(x, "scenario")) {
    if (!isTRUE(x@status$interpolated)) {
      stop("The scenario must be interpolated first.", call. = FALSE)
    }
    d <- if (is.null(solver.dir)) tempfile("audit_") else solver.dir
    dir.create(d, recursive = TRUE, showWarnings = FALSE)
    write_model(x, solver.dir = d, solver = list(name = "glpk", lang = "GLPK"))
    .write_matrix_glpk(d)
  } else {
    stop("`x` must be a scenario, a run directory or an MPS file.",
         call. = FALSE)
  }
  m <- .read_free_mps(mps)
  e <- m$entries
  e$abs <- abs(e$value)
  e$eq <- sub("[[].*$", "", e$row)
  e$var <- sub("[[].*$", "", e$col)
  obj <- m$rows$name[m$rows$type == "N"]
  e$eq[e$row %in% obj] <- "objective"

  # per row: range and the family at each end
  by_row <- e |>
    dplyr::group_by(.data$row, .data$eq) |>
    dplyr::summarise(
      nnz = dplyr::n(),
      row_min = min(.data$abs), row_max = max(.data$abs),
      var_min = .data$var[which.min(.data$abs)],
      var_max = .data$var[which.max(.data$abs)],
      .groups = "drop") |>
    dplyr::mutate(ratio = .data$row_max / .data$row_min)

  # the row-level columns keep their own names: a summary column defined
  # earlier in the same summarise() call shadows the input column of that name
  families <- by_row |>
    dplyr::group_by(.data$eq) |>
    dplyr::summarise(
      rows = dplyr::n(), nnz = sum(.data$nnz),
      min_abs = min(.data$row_min), max_abs = max(.data$row_max),
      ratio_max = max(.data$ratio),
      rows_wide = sum(.data$ratio > ratio),
      widest_row = .data$row[which.max(.data$ratio)],
      widest_min = sprintf("%s = %.6g", .data$var_min[which.max(.data$ratio)],
                           .data$row_min[which.max(.data$ratio)]),
      widest_max = sprintf("%s = %.6g", .data$var_max[which.max(.data$ratio)],
                           .data$row_max[which.max(.data$ratio)]),
      .groups = "drop") |>
    dplyr::rename(equation = "eq") |>
    dplyr::arrange(dplyr::desc(.data$ratio_max)) |>
    as.data.frame()

  variables <- e |>
    dplyr::group_by(variable = .data$var) |>
    dplyr::summarise(nnz = dplyr::n(), min_abs = min(.data$abs),
                     max_abs = max(.data$abs), .groups = "drop") |>
    dplyr::mutate(ratio = .data$max_abs / .data$min_abs) |>
    dplyr::arrange(dplyr::desc(.data$ratio)) |>
    as.data.frame()

  dec <- floor(log10(e$abs))
  decades <- as.data.frame(table(decade = dec), stringsAsFactors = FALSE)
  decades$decade <- as.integer(as.character(decades$decade))
  names(decades)[2] <- "n"

  # The right-hand side, which this used to skip: a tiny |rhs| is invisible in
  # the coefficients and is exactly what `replace_zerros` left behind.
  tol <- .tiny_value_tol()
  rh <- m$rhs %||% data.frame(row = character(), value = numeric())
  rhs <- NULL
  if (nrow(rh)) {
    rh$abs <- abs(rh$value)
    rhs <- data.frame(n = nrow(rh), min_abs = min(rh$abs), max_abs = max(rh$abs),
                      n_tiny = sum(rh$abs < tol))
    rhs$tiny_rows <- paste(utils::head(rh$row[rh$abs < tol], 6), collapse = ", ")
  }

  summary <- data.frame(
    rows = nrow(m$rows), cols = length(unique(e$col)), nnz = nrow(e),
    min_abs = min(e$abs), max_abs = max(e$abs),
    ratio_global = max(e$abs) / min(e$abs),
    rows_wide = sum(by_row$ratio > ratio), ratio_threshold = ratio,
    n_tiny = sum(e$abs < tol) + (if (is.null(rhs)) 0L else rhs$n_tiny),
    tiny_threshold = tol)

  structure(list(summary = summary, families = families,
                 variables = variables, decades = decades, rhs = rhs,
                 entries = if (isTRUE(keep)) e[, c("row", "col", "value")] else NULL,
                 source = mps),
            class = "coefficient_audit")
}

#' @method print coefficient_audit
#' @export
print.coefficient_audit <- function(x, n = 12L, ...) {
  s <- x$summary
  cat(sprintf("coefficient audit: %s rows, %s columns, %s non-zeros\n",
              format(s$rows, big.mark = ","), format(s$cols, big.mark = ","),
              format(s$nnz, big.mark = ",")))
  cat(sprintf("  |a_ij| in [%.3g, %.3g] (global ratio %.2g); %d row(s) wider than %.0e\n",
              s$min_abs, s$max_abs, s$ratio_global, s$rows_wide,
              s$ratio_threshold))
  cat("  per decade:",
      paste0("1e", x$decades$decade, ":", x$decades$n, collapse = "  "), "\n")
  if (!is.null(x$rhs)) {
    cat(sprintf("  rhs: %s entr%s, |rhs| in [%.3g, %.3g]\n",
                format(x$rhs$n, big.mark = ","),
                if (x$rhs$n == 1) "y" else "ies",
                x$rhs$min_abs, x$rhs$max_abs))
  }
  if (s$n_tiny > 0) {
    cat(sprintf(paste0("  %d value(s) below %.0e: too small to be meant -- ",
                       "round(scenario) clears them\n"),
                s$n_tiny, s$tiny_threshold))
  }
  cat(sprintf("  equation families by widest row (top %d):\n", n))
  f <- utils::head(x$families, n)
  for (i in seq_len(nrow(f))) {
    cat(sprintf("    %-24s rows %-6d ratio %-9.3g  %s  ..  %s\n",
                f$equation[i], f$rows[i], f$ratio_max[i],
                f$widest_min[i], f$widest_max[i]))
  }
  invisible(x)
}

# Re-emit a written GLPK run directory as free MPS via `glpsol --check`.
.write_matrix_glpk <- function(dir, file = "model.mps") {
  mod <- file.path(dir, "energyRt.mod")
  if (!file.exists(mod)) {
    stop("no energyRt.mod in ", dir, call. = FALSE)
  }
  out <- file.path(dir, file)
  if (file.exists(out)) unlink(out)
  cmd <- .glpsol_cmdline(log = NULL,
                         args = paste0("-m energyRt.mod -d energyRt.dat ",
                                       "--check --wfreemps ", file))
  old <- setwd(dir)
  on.exit(setwd(old), add = TRUE)
  rs <- system(cmd, ignore.stdout = TRUE, ignore.stderr = TRUE)
  if (rs != 0 || !file.exists(out)) {
    stop("glpsol --check failed (exit ", rs, ") in ", dir, call. = FALSE)
  }
  out
}

# Free-MPS reader: ROWS (type, name), the COLUMNS non-zeros (row, col, value)
# and the RHS entries (row, value). A COLUMNS or RHS line carries one or two
# (row, value) pairs; MARKER lines none. RANGES / BOUNDS are still skipped.
#
# The RHS is read because a value too small to be meant shows up there and
# nowhere else: `newConstraint(replace_zerros = 1e-20)` put 1e-20 into every
# zero right-hand side, and an audit of the coefficients alone -- which is
# what this was -- reported nothing at all.
.read_free_mps <- function(path) {
  ln <- readLines(path, warn = FALSE)
  ln <- ln[!grepl("^[*]", ln) & nzchar(trimws(ln))]
  hdr <- !grepl("^[[:space:]]", ln)
  sect <- cumsum(hdr)
  key <- toupper(sub("[[:space:]].*$", "", ln[hdr]))
  sec_of <- key[sect]
  rows_ln <- ln[sec_of == "ROWS" & !hdr]
  rt <- strsplit(trimws(rows_ln), "[[:space:]]+")
  rows <- data.frame(type = vapply(rt, `[`, "", 1L),
                     name = vapply(rt, `[`, "", 2L),
                     stringsAsFactors = FALSE)
  col_ln <- ln[sec_of == "COLUMNS" & !hdr]
  col_ln <- col_ln[!grepl("'MARKER'", col_ln, fixed = TRUE)]
  tk <- strsplit(trimws(col_ln), "[[:space:]]+")
  n <- lengths(tk)
  col <- vapply(tk, `[`, "", 1L)
  r1 <- vapply(tk, `[`, "", 2L)
  v1 <- as.numeric(vapply(tk, `[`, "", 3L))
  two <- n >= 5L
  r2 <- vapply(tk[two], `[`, "", 4L)
  v2 <- as.numeric(vapply(tk[two], `[`, "", 5L))
  entries <- data.frame(row = c(r1, r2), col = c(col, col[two]),
                        value = c(v1, v2), stringsAsFactors = FALSE)
  entries <- entries[entries$value != 0, , drop = FALSE]
  # the same shape, one section along: `<RHSNAME> <row> <value> [<row> <value>]`
  rhs_ln <- ln[sec_of == "RHS" & !hdr]
  rhs <- data.frame(row = character(), value = numeric(),
                    stringsAsFactors = FALSE)
  if (length(rhs_ln)) {
    rk <- strsplit(trimws(rhs_ln), "[[:space:]]+")
    rn <- lengths(rk)
    rhs <- data.frame(
      row = c(vapply(rk, `[`, "", 2L), vapply(rk[rn >= 5L], `[`, "", 4L)),
      value = as.numeric(c(vapply(rk, `[`, "", 3L),
                           vapply(rk[rn >= 5L], `[`, "", 5L))),
      stringsAsFactors = FALSE)
    rhs <- rhs[!is.na(rhs$value) & rhs$value != 0, , drop = FALSE]
  }
  list(rows = rows, entries = entries, rhs = rhs)
}
