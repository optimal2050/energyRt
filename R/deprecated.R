# =============================================================================
# Deprecated names
# =============================================================================
# Thin aliases for renamed functions: each warns once per session through
# .en_deprecate_once() and forwards. Removed before 1.0.

# A renamed argument VALUE: one warning per session, then translate.
#' @noRd
.en_renamed_value <- function(where, old, new) {
  .en_deprecate_once(paste0(where, "=", old), sprintf(
    "`%s = \"%s\"` is now `\"%s\"`; the old value will be removed before 1.0.",
    where, old, new))
}

# Any renamed function: one warning per session, then forward.
#' @noRd
.en_renamed <- function(old, new) {
  .en_deprecate_once(old, sprintf(
    "`%s()` was renamed `%s()`; the old name will be removed before 1.0.",
    old, new))
}

#' @noRd
.gg_renamed <- function(old, new) {
  .en_deprecate_once(old, sprintf(
    "`%s()` was renamed `%s()`; the old name will be removed before 1.0.",
    old, new))
}

#' Deprecated names
#'
#' Renamed functions, kept as thin aliases that warn once per session and
#' forward. Removed before 1.0.
#'
#' The figure functions that return a ggplot object are named `gg_*`; the
#' former `plot_*` names forward to them. `plot_geoscale()` drew a model's
#' geoscale and has no `gg_` successor in energyRt: call
#' [geoscales::gg_geoscale()] on `getGeoscale(object)` instead, with
#' `type = "map"`, `"stack"` or `"icicle"`.
#'
#' `write_script()` is [write_model()], named after the stage it performs and
#' after the `.write_model_*()` backends it dispatches to.
#'
#' `set_gdxlib_path()` / `get_gdxlib_path()` are deprecated without a
#' successor. GDX input/output goes through the `gamstransfer` package, which
#' reads and writes in-process, so there is no shared library to locate and
#' nothing in energyRt reads the path. The GDX route is chosen by the solver
#' spec (`export_format` / `import_format` = `"gdx"`), not by this setting.
#' Use [set_gams_path()] to pick between installed GAMS versions.
#'
#' `model_size()` is [size()], which measures any energyRt object; for a
#' scenario it reports what `model_size()` did.
#'
#' @param object,... Passed to the renamed function.
#' @param type,geoframe,view,direction,geoscale The former `plot_geoscale()`
#'   arguments.
#' @param solver.dir,solver The [write_model()] arguments.
#' @param path The former `set_gdxlib_path()` argument.
#' @param top_n The [size()] argument.
#' @return What the renamed function returns.
#' @name energyRt-deprecated
#' @keywords internal
NULL

#' @rdname energyRt-deprecated
#' @export
write_script <- function(object, solver.dir = NULL, solver = NULL, ...) {
  .en_renamed("write_script", "write_model")
  write_model(object, solver.dir = solver.dir, solver = solver, ...)
}

#' @rdname energyRt-deprecated
#' @export
plot_map <- function(object, ...) {
  .gg_renamed("plot_map", "gg_map")
  gg_map(object, ...)
}

#' @rdname energyRt-deprecated
#' @export
plot_heatmap <- function(object, ...) {
  .gg_renamed("plot_heatmap", "gg_heatmap")
  gg_heatmap(object, ...)
}

#' @rdname energyRt-deprecated
#' @export
plot_trade_map <- function(object, ...) {
  .gg_renamed("plot_trade_map", "gg_trade_map")
  gg_trade_map(object, ...)
}

#' @rdname energyRt-deprecated
#' @export
plot_trade_network <- function(object, ...) {
  .gg_renamed("plot_trade_network", "gg_trade_network")
  gg_trade_network(object, ...)
}

#' @rdname energyRt-deprecated
#' @export
plot_share_frontier <- function(object, ...) {
  .gg_renamed("plot_share_frontier", "gg_share_frontier")
  gg_share_frontier(object, ...)
}

#' @rdname energyRt-deprecated
#' @export
plot_geoscale <- function(object, type = c("map", "stack", "icicle"),
                          geoframe = NULL, view = "cabinet",
                          direction = "down", geoscale = NULL, ...) {
  .en_deprecate_once("plot_geoscale", paste0(
    "`plot_geoscale()` is deprecated: call `geoscales::gg_geoscale()` on ",
    "`getGeoscale(object)`."))
  type <- match.arg(type)
  check_package("geoscales")
  gs <- if (is_geoscale(object)) object else .resolve_geoscale(object, geoscale)
  switch(type,
    icicle = geoscales::gg_geoscale(gs, type = "icicle", ...),
    stack = geoscales::gg_geoscale(gs, type = "stack", view = view,
                                   direction = direction, ...),
    map = .gg_membership_map(gs, geoframe = geoframe, ...))
}

# The `gdxlib_path` option is still read by `get_solver_path("gdxlib")` and
# still accepted in a config file, so an existing setup loads unchanged -- it
# is simply never consulted. Forward rather than refuse, so a script that sets
# it keeps running.
#' @rdname energyRt-deprecated
#' @export
set_gdxlib_path <- function(path = NULL) {
  .en_gdxlib_deprecated()
  set_solver_path("gdxlib", path)
}

#' @rdname energyRt-deprecated
#' @export
get_gdxlib_path <- function() {
  .en_gdxlib_deprecated()
  get_solver_path("gdxlib")
}

#' @noRd
.en_gdxlib_deprecated <- function() {
  .en_deprecate_once("gdxlib_path", paste0(
    "`set_gdxlib_path()` / `get_gdxlib_path()` are deprecated and the ",
    "`gdxlib_path` option is not read: GDX i/o goes through `gamstransfer`, ",
    "in-process. Use `set_gams_path()` to choose a GAMS version."))
}

#' @rdname energyRt-deprecated
#' @export
model_size <- function(object, top_n = 15L) {
  .en_renamed("model_size", "size")
  size(object, top_n = top_n)
}
