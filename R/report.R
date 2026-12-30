# report.R
# Summary reports for energyRt S4 objects in PDF, HTML, or LaTeX format.
# Requires: rmarkdown, ggplot2; PDF/TeX also require tinytex or a local LaTeX
# installation.
#
# Ported and adapted from the IDEEA project (ideea_report.r).

# ── S4 generic ─────────────────────────────────────────────────────────────────

#' Generate a summary report for an energyRt object
#'
#' @description
#' Creates a PDF, HTML, or LaTeX document summarising key parameters of the
#' object.  The layout and content are controlled by the \code{template}
#' argument.
#'
#' For a \code{technology}, the datasheet describes that technology. For a
#' \code{repository}, \code{model}, or solved \code{scenario}, give the
#' technology via \code{name = }: the same datasheet is produced, but the
#' embedded levelized cost is computed for that container / solution (the
#' \code{scenario} method uses the \emph{ex-post} cost from the solved model).
#'
#' \strong{Without} \code{name}, the container methods report the whole object:
#' \describe{
#'   \item{\code{model} / \code{repository}}{a full model report -- the
#'     configuration (regions, horizon, calendar, discount; and the calendar
#'     per milestone year where the milestones do not share one), an
#'     inventory of
#'     commodities / supplies / demands / trade / constraints, the process
#'     availability windows chart, and every technology and storage described
#'     one-by-one (diagram + key parameters).}
#'   \item{\code{scenario}}{a results overview of the solved scenario -- solve
#'     status and objective, generation / capacity / new-capacity mixes (via
#'     \code{\link{getMix}} and \code{autoplot}), a sub-annual dispatch profile
#'     when the calendar has one, the energy balance
#'     (\code{\link{energy_balance}}), emissions and cost tables.}
#' }
#'
#' @param object An energyRt S4 object: \code{technology}, \code{repository},
#'   \code{model}, or solved \code{scenario}.
#' @param template Character.  Template name that defines which parameters to
#'   display.  Currently \code{"generic"} is built into the package.  Pass the
#'   absolute path to a custom \code{.Rmd} file to use your own template.
#'   Default \code{NULL} selects \code{"generic"} automatically.
#' @param image_file Character.  Optional path to a PNG/JPG image displayed in
#'   the upper-right corner of the page.  Defaults to the object's own
#'   \code{misc$image} when that names an existing local file (see
#'   \code{\link{object_image}}); \code{NULL} with no \code{misc$image} skips
#'   the image.
#' @param file Character.  Destination file path (used verbatim).  Without it
#'   the report lands inside the owning folder's \code{reports/} when the
#'   object is saved (a scenario folder, a model/repository store entry), and
#'   otherwise in the temporary project-level [get_reports_path()] folder.
#' @param reports_path Character.  Redirects the default output directory for
#'   this call (\code{file =} still wins).
#' @param force Logical.  Re-render even when the existing files are up to
#'   date.  Reports are skip-if-current: a sidecar (\code{*.report.yml})
#'   records a content key over the object, template, arguments, image and
#'   levcost identity, and an unchanged report is not rebuilt.
#' @param format Character.  Output format: \code{"html"} (default),
#'   \code{"pdf"}, \code{"tex"} (standalone LaTeX source), or \code{"docx"}
#'   (Word; the templates' LaTeX styling degrades to Word's own styles).
#'   Multiple values are accepted; one file is produced per format.
#'   \code{"pdf"}/\code{"tex"} require a LaTeX installation (e.g.
#'   \code{tinytex::install_tinytex()}) and are skipped with a warning when
#'   none is found.
#' @param open Logical.  Open the rendered report in the system browser/viewer
#'   when done.  Defaults to \code{interactive()} (opens in an interactive
#'   session, stays quiet in scripts and knits).
#' @param geoscale A \code{geoscales::GeoScale} (\code{technology} /
#'   \code{storage} methods), giving the report geometry so it can map WHERE
#'   the process is declared. Nothing about the costs changes.
#' @param model The \code{model} the process sits in (\code{technology} /
#'   \code{storage} methods). The levelized cost is then computed in that
#'   model's world -- its calendar, horizon, discount and regions -- and the
#'   model's geoscale supplies the map.
#' @param scenario A solved \code{scenario} (\code{technology} /
#'   \code{storage} methods): the report adds what the solve REALIZED -- the
#'   capacity built per region, and the ex-post levelized cost beside the
#'   ex-ante one, per variant. \code{scenario} implies its model, which implies
#'   its geoscale; a \code{model} that is not the scenario's is refused.
#'   For the \code{model} method, an interpolated scenario (solved or not) of
#'   the model: its diagnostics -- the processes that cannot operate
#'   ([process_operability()]) -- are added to the report.
#' @param interpolate \code{model} method: \code{FALSE} (default) adds no
#'   diagnostics; \code{TRUE} interpolates the model in memory (nothing is
#'   saved) and adds the processes that cannot operate and the interpolation's
#'   warnings; a list passes further arguments to [interpolate_model()], e.g.
#'   \code{list(en_calendars$d365_h24_1dpm)}. An interpolation that stops is
#'   reported in the section instead of failing the report.
#' @param levcost A \code{levcost} (or \code{levcost_list}) object returned by
#'   \code{\link{levcost}}, or \code{NULL} (default).  When \code{NULL} and any
#'   \code{levcost} keyword arguments are passed via \code{...} (e.g.
#'   \code{group}, \code{repo}, \code{discount}), \code{levcost()} is called
#'   automatically on \code{object} with those arguments. On a whole-model or
#'   scenario report, \code{levcost = TRUE} adds the levelized-cost
#'   comparison section (overall and per-topology-group charts + table).
#'
#'   For a process declaring vintages or clusters the report carries the
#'   per-variant levelised costs (a table plus a comparison chart) alongside
#'   the detail figures for one display instance. Pass \code{by_variant = FALSE}
#'   in \code{...} to report that single instance only. \code{by_variant} is
#'   consumed by \code{report()} and deliberately not forwarded to
#'   \code{levcost()}, whose \code{by_variant = TRUE} returns an extracted
#'   data frame rather than the object the report is built from.
#' @param cost_unit Character or \code{NULL}.  Unit of the levelized costs
#'   (e.g. \code{"USD/GJ"}); they are converted to it from the units of the
#'   process.  \code{NULL} keeps the units in \code{object@@units}.  Where the
#'   process declares no currency, \code{cost_unit} only names the unit.
#' @param energy_unit Character or \code{NULL} (one or several scenarios).  Unit
#'   of the energy balance (e.g. \code{"PJ"}).  \code{NULL} takes the unit most
#'   energy commodities can be converted to; those that cannot are left out and
#'   named.
#' @param levcost_peers A \code{levcost_list} of the process's topology-group
#'   peers, rendered as a comparison chart. Filled automatically when the
#'   datasheet is requested from a container (\code{report(mod, name = )});
#'   rarely passed by hand.
#' @param groups Process groups for model and scenario reports: a named list
#'   whose elements are character vectors of process names or regular
#'   expressions over process names (\code{list(Coal = "_coal_", Wind =
#'   c("WIN_ON", "^R._win"))}). Defaults to \code{object@misc$report_groups}
#'   (a scenario falls back to its model's). \code{FALSE} disables groups,
#'   \code{"topology"} groups automatically by structure. Without groups
#'   the report shows a representative sample of up to 12 processes.
#'   Processes in no group form a final "Ungrouped" sample.
#' @param ... Arguments forwarded to \code{\link{levcost}} (when
#'   \code{levcost = NULL} and levcost parameters are provided) and/or to
#'   \code{rmarkdown::render()}.  Known \code{levcost} parameter names are
#'   intercepted automatically; everything else is passed to the renderer.
#'   For a whole-scenario report, \code{levcost = TRUE} adds an ex-post
#'   levelized-cost table via \code{levcost(scenario)}.
#' @param run Character or \code{NULL} (\code{scenario} method). The run id to
#'   report, as listed by \code{\link{scenario_runs}} (\code{"<solve>"} or
#'   \code{"<variant>/<solve>"}).  The default \code{NULL} reports the active
#'   run; a different run is read into a local copy, so the caller's scenario
#'   keeps its active run.
#' @param verify Logical (\code{scenario} method), default \code{TRUE}:
#'   include the \code{\link{verify_solution}} checks section.
#' @param full_paths Logical or \code{NULL} (\code{scenario} method).
#'   \code{TRUE} keeps the command line, the machine and the user of the run
#'   in the report; \code{FALSE} leaves them out, so that the report can be
#'   shared. \code{NULL} (default) takes
#'   \code{getOption("energyRt.full_paths")}, which is \code{FALSE}.
#' @param logos Character vector of image paths rendered as a banner row
#'   (\code{model} / \code{repository} / \code{scenario} methods). Given
#'   explicitly it REPLACES the \code{misc}-derived set entirely and every file
#'   must exist; \code{NULL} (default) takes \code{misc$logos}, then the scalar
#'   \code{misc$logo} / \code{misc$image} -- a scenario shows its model's logos
#'   first, then its own.
#' @param figure An optional half-page hero figure (\code{model} /
#'   \code{repository} methods); \code{NULL} (default) takes
#'   \code{misc$figure}.
#' @param badges Small property-indicator images (\code{scenario} method);
#'   \code{NULL} (default) takes \code{misc$badges}.
#'
#'   Branding content enters the render key, so a changed logo or figure
#'   re-renders an otherwise up-to-date report.
#'
#' @return The path(s) to the generated output file(s) (invisibly).  A single
#'   string when one format is requested; a character vector when multiple
#'   formats are requested.
#'
#' @seealso \code{\link{levcost}}, \code{\link{report_pdf}},
#'   \code{\link{report_html}}, \code{\link{report_tex}}
#'
#' @examples
#' \dontrun{
#' open_project(tempdir())
#'
#' topia_elc <- topia$modules$electricity
#' tech <- getObject(topia_elc$repo, name = "ECOA", drop = TRUE)
#'
#' # an object on its own: its assumptions, and an ex-ante estimate of what it
#' # could do
#' report(tech)
#'
#' # the same object as the model sees it -- prices and calendar from the
#' # model it belongs to
#' mod <- newModel("TOPIA", data = topia_elc$repo,
#'                 calendar = topia$modules$calendars$d365_h24_1dps,
#'                 region = topia_elc$regions,
#'                 horizon = topia$modules$horizons$BY2025_50_by10)
#' mod <- setGeoscale(mod, topia_elc$geoscale)
#' report(tech, model = mod)
#'
#' # and as a solved scenario realized it, against that ex-ante estimate
#' scen <- solve_model(mod, name = "REF", solver = solver_options$glpk)
#' report(tech, scenario = scen)
#'
#' # with a map of where it is sited
#' report(tech, model = mod, geoscale = topia$geoscales$squares)
#'
#' # a container reports what the container is about: a model its
#' # assumptions, a scenario its results
#' report(mod)
#' report(scen)
#'
#' # other formats, and several at once
#' report(tech, format = "pdf")
#' report(tech, format = c("html", "docx"))
#' }
#' @export
setGeneric(
  "report",
  function(object, template = NULL, image_file = NULL, file = NULL,
           format = "html",
           levcost = NULL, cost_unit = NULL, open = interactive(), ...) {
    standardGeneric("report")
  }
)

# TRUE when a LaTeX toolchain is available for pdf/tex output.
.report_has_latex <- function() {
  nzchar(Sys.which("pdflatex")) || nzchar(Sys.which("xelatex")) ||
    (requireNamespace("tinytex", quietly = TRUE) &&
       isTRUE(tryCatch(tinytex::is_tinytex(), error = function(e) FALSE)))
}

# Prefer a Unicode-capable LaTeX engine: report content carries UTF-8 typography
# (box-drawing banners, em-dashes for NA) that pdflatex cannot typeset. Only fall
# back to pdflatex when no Unicode-capable engine is available.
.report_latex_engine <- function() {
  if (nzchar(Sys.which("xelatex")))  return("xelatex")
  if (nzchar(Sys.which("lualatex"))) return("lualatex")
  # tinytex ships xelatex even when it is not on the system PATH
  if (requireNamespace("tinytex", quietly = TRUE) &&
      isTRUE(tryCatch(tinytex::is_tinytex(), error = function(e) FALSE)))
    return("xelatex")
  "pdflatex"
}

# Drop pdf/tex from `format` (with a helpful warning) when LaTeX is missing.
.report_check_formats <- function(format) {
  needs_latex <- format %in% c("pdf", "tex")
  if (any(needs_latex) && !.report_has_latex()) {
    warning("No LaTeX installation found -- skipping format(s): ",
            paste(format[needs_latex], collapse = ", "),
            ". Install one with tinytex::install_tinytex(), ",
            "or use format = \"html\".", call. = FALSE)
    format <- format[!needs_latex]
    if (length(format) == 0) format <- "html"
  }
  format
}

# Run expr while shielding knitr's global state from corruption.
# rmarkdown::render() calls knitr::knit() internally, which mutates
# knitr's global stores (opts_chunk, opts_knit, knit_hooks, knit_patterns).
# Those mutations persist in the calling R session after render() returns,
# corrupting subsequent renders and — when report() is called from inside
# a knitr chunk — breaking the outer knit session so that subsequent
# chunks emit raw source instead of rendered output.
# Always saving and restoring the four stores eliminates both failure modes.
#
# knit_code — the chunk-label registry behind knitr's duplicate-label
# check — needs the OPPOSITE treatment: when report() runs inside a knit,
# the OUTER document's labels are still registered, so the template's own
# chunks (e.g. "en-setup") would be rejected as duplicates of common user
# labels. Empty it before the nested render, put the outer registry back
# after.
.with_knitr_guard <- function(expr) {
  saved_chunk   <- knitr::opts_chunk$get()
  saved_knit    <- knitr::opts_knit$get()
  saved_hooks   <- knitr::knit_hooks$get()
  saved_pat     <- knitr::knit_patterns$get()
  saved_code    <- tryCatch(knitr::knit_code$get(), error = function(e) NULL)

  on.exit({
    knitr::opts_chunk$restore(saved_chunk)
    knitr::opts_knit$restore(saved_knit)
    knitr::knit_hooks$restore(saved_hooks)
    knitr::knit_patterns$restore(saved_pat)
    tryCatch({
      knitr::knit_code$restore()
      if (length(saved_code)) knitr::knit_code$set(saved_code)
    }, error = function(e) NULL)
  }, add = TRUE)

  tryCatch(knitr::knit_code$restore(), error = function(e) NULL)
  force(expr)
}

# Open the first rendered file in the system viewer/browser.
.report_open <- function(out_files, open) {
  if (isTRUE(open) && length(out_files) > 0) {
    pick <- out_files[grepl("\\.(html|pdf)$", out_files)]
    if (length(pick) > 0)
      tryCatch(utils::browseURL(pick[1]), error = function(e) invisible(NULL))
  }
  invisible(NULL)
}

# ── technology method ──────────────────────────────────────────────────────────

# Dimension figures for a variant fan-out.
#
# The fan-out is a grid (vintage x cluster x region), and one chart with every
# cell on the x axis hides which dimension drives the spread. These are the
# same NPV components seen along each axis in turn: clusters compared within a
# vintage, vintages within a cluster, and -- only when it actually varies --
# region as a further facet. A dimension that does not vary is skipped rather
# than drawn as a single-panel figure that says nothing.
#
# Returns a named list of ggplots; the names become the subsection headings.
#' @noRd
.levcost_report_dim_plots <- function(object, cost_unit = NULL,
                                      compact_theme = NULL) {
  df <- .levcost_variants_long(object)
  if (is.null(df) || nrow(df) == 0) return(list())
  dims <- .levcost_variant_dims(df)
  if (length(dims) == 0) return(list())

  units <- NULL
  first <- if (inherits(object, "levcost_variants")) object[[1]] else
    tryCatch(object[[1]][[1]], error = function(e) NULL)
  if (!is.null(first)) units <- first$units
  base <- if (inherits(object, "levcost_variants")) attr(object, "base_tech") else
    attr(object[[1]], "base_tech")

  by_region <- "region" %in% dims
  specs <- list()
  if ("cluster" %in% dims && "vintage" %in% dims) {
    specs[["Clusters, by vintage"]] <-
      list(x = "cluster", facet = c("vintage", if (by_region) "region"))
    specs[["Vintages, by cluster"]] <-
      list(x = "vintage", facet = c("cluster", if (by_region) "region"))
  } else if ("cluster" %in% dims) {
    specs[["Clusters"]] <- list(x = "cluster",
                                facet = if (by_region) "region" else NULL)
  } else if ("vintage" %in% dims) {
    specs[["Vintages"]] <- list(x = "vintage",
                                facet = if (by_region) "region" else NULL)
  }
  if (by_region) {
    # region on its own axis, so a regional spread is readable directly
    inner <- intersect(c("cluster", "vintage"), dims)
    specs[["Regions"]] <- list(x = "region",
                               facet = if (length(inner)) inner[1] else NULL)
  }

  out <- lapply(names(specs), function(nm) {
    sp <- specs[[nm]]
    tryCatch({
      p <- .levcost_variant_plot(df, x = sp$x, facet = sp$facet,
                                 cost_unit = cost_unit, units = units,
                                 title = NULL)
      if (is.null(p)) return(NULL)
      keep <- attributes(p)[c("n_panels", "n_x")]
      if (!is.null(compact_theme)) p <- p + compact_theme
      p <- p + ggplot2::labs(title = NULL)
      attr(p, "n_panels") <- keep$n_panels
      attr(p, "n_x") <- keep$n_x
      p
    }, error = function(e) {
      warning("levcost ", nm, " plot failed: ", conditionMessage(e),
              call. = FALSE)
      NULL
    })
  })
  names(out) <- names(specs)
  Filter(Negate(is.null), out)
}

# The `...` names report() claims for levcost() instead of the renderer.
# `fuel_costs` is forwarded for levcost() to say that it is now `price`.
.report_levcost_params <- c("comm", "group", "repo", "price", "exclude", "fuel_costs",
                            "autocomplete", "discount", "base_year",
                            "horizon", "calendar", "region", "weather",
                            "frontier", "solver", "method", "full_output",
                            "verbose", "cache", "cache_dir",
                            "levies", "mix", "tax", "subsidy", "emis_costs",
                            # instance selectors, forwarded to levcost()
                            "vintage", "cluster")

# =========================================================================== #
# Report context: where a process report gets its world from.
#
# `report(object)` documents the DECLARATION -- an ex-ante estimate of what the
# process could do, priced against an auto-created horizon and a single region.
# Three optional arguments widen that:
#
#   geoscale =   geometry only, so the report can show WHERE the process is
#                declared. No prices change.
#   model =      the object as PLACED in a model: its calendar, horizon,
#                discount and regions, and the model's geoscale. Still ex ante.
#   scenario =   the REALIZATION: what the solver built and ran, priced ex post,
#                beside the ex-ante number for comparison.
#
# `scenario` implies its model, which implies its geoscale; an explicit argument
# wins over an implied one, and a model that is not the scenario's is refused
# rather than silently ignored.
# =========================================================================== #

#' @noRd
.report_context <- function(object, geoscale = NULL, model = NULL,
                            scenario = NULL) {
  if (!is.null(scenario) && !methods::is(scenario, "scenario")) {
    stop("`scenario` must be a scenario object; got ", class(scenario)[1], ".",
         call. = FALSE)
  }
  if (!is.null(model) && !methods::is(model, "model")) {
    stop("`model` must be a model object; got ", class(model)[1], ".",
         call. = FALSE)
  }
  scen_model <- if (!is.null(scenario))
    tryCatch(scenario@model, error = function(e) NULL) else NULL
  if (!is.null(model) && !is.null(scen_model) &&
      !identical(model@name, scen_model@name)) {
    stop("`model` (\"", model@name, "\") is not the scenario's model (\"",
         scen_model@name, "\"). Pass one of them, or the scenario alone.",
         call. = FALSE)
  }
  mod <- model %||% scen_model
  gs <- geoscale %||%
    (if (!is.null(scenario)) tryCatch(.resolve_geoscale(scenario, NULL),
                                      error = function(e) NULL)) %||%
    (if (!is.null(mod)) tryCatch(.resolve_geoscale(mod, NULL),
                                 error = function(e) NULL))
  list(
    geoscale = if (is_geoscale(gs)) gs else NULL,
    model    = mod,
    scenario = scenario,
    # what the levelized-cost section is entitled to show
    level    = if (!is.null(scenario)) "realized" else
      if (!is.null(mod)) "model" else "declared"
  )
}

# Which regions the process occupies, and with what value, for the choropleth.
# With a solved scenario this is the REALIZED capacity of the object's variants;
# without one it is the declaration -- a per-region ceiling when the object
# states one, otherwise presence.
#' @noRd
.report_locations <- function(object, ctx) {
  nm <- object@name
  scen <- ctx$scenario
  # which solved variable carries "how much of this process stands here", and
  # which column names the process, per class
  vars <- switch(class(object)[1],
    technology = list(v = c("vTechNewCap", "vTechCap"), key = "tech"),
    storage    = list(v = c("vStorageOutNewCap", "vStorageOutCap"), key = "stg"),
    NULL)
  if (!is.null(scen) && !is.null(vars)) {
    v <- NULL
    for (vn in vars$v) {
      v <- tryCatch(as.data.frame(getData(scen, name = vn, merge = TRUE,
                                            process = FALSE)),
                    error = function(e) NULL)
      if (!is.null(v) && nrow(v)) break
    }
    if (!is.null(v) && nrow(v) && all(c(vars$key, "region", "value") %in% names(v))) {
      names(v)[names(v) == vars$key] <- "tech"
      prov <- tryCatch(getVariants(scen), error = function(e) NULL)
      mine <- if (!is.null(prov) && NROW(prov))
        c(nm, prov$name[!is.na(prov$base) & prov$base == nm]) else nm
      v <- v[as.character(v$tech) %in% mine, , drop = FALSE]
      if (nrow(v)) {
        d <- stats::aggregate(list(value = v$value),
                              list(region = as.character(v$region)), sum)
        return(list(data = d, fill = "value", kind = "realized",
                    title = paste0(nm, ": capacity built, by region")))
      }
    }
  }
  # declared: a per-region ceiling if there is one, else presence
  cap <- tryCatch(as.data.frame(object@capacity), error = function(e) NULL)
  reg <- as.character(object@region)
  if (!is.null(cap) && nrow(cap) && "region" %in% names(cap)) {
    up <- intersect(c("cap.up", "ncap.up", "stock"), names(cap))
    if (length(up)) {
      d <- cap[!is.na(cap$region), c("region", up[1]), drop = FALSE]
      names(d) <- c("region", "value")
      d <- stats::aggregate(list(value = d$value),
                            list(region = as.character(d$region)),
                            function(z) max(z, na.rm = TRUE))
      if (nrow(d)) {
        return(list(data = d, fill = "value", kind = "declared",
                    title = paste0(nm, ": declared ceiling, by region")))
      }
    }
  }
  if (!length(reg)) return(NULL)
  d <- data.frame(region = reg, declared = "declared", stringsAsFactors = FALSE)
  list(data = d, fill = "declared", kind = "presence",
       title = paste0(nm, ": declared locations"))
}

# The choropleth itself. `gg_geoscale(type = "map")` is the same primitive
# the membership map uses, so the look matches the rest of the stack.
#' @noRd
.report_location_plot <- function(object, ctx) {
  gs <- ctx$geoscale
  if (is.null(gs)) return(NULL)
  if (!requireNamespace("geoscales", quietly = TRUE) ||
      !requireNamespace("sf", quietly = TRUE)) return(NULL)
  loc <- .report_locations(object, ctx)
  if (is.null(loc) || !NROW(loc$data)) return(NULL)
  finest <- tryCatch(.geo_default_level(gs), error = function(e) NULL)
  if (is.null(finest)) return(NULL)
  d <- loc$data
  names(d)[names(d) == "region"] <- finest
  tryCatch(
    geoscales::gg_geoscale(gs, type = "map", data = d, geoframe = finest,
                           z = loc$fill) +
      ggplot2::labs(title = loc$title,
                    fill = if (identical(loc$fill, "value")) "" else NULL),
    error = function(e) NULL)
}

# Ex-ante against realized, per variant. Both sides are NPV levelized costs
# keyed on the variant name, so the table says what the declaration promised and
# what the solve actually delivered.
# What a report could not compute and left out. A part that fails does not
# stop the document; it is recorded here and named in one closing line.
.report_left <- new.env(parent = emptyenv())

#' @noRd
.report_left_reset <- function() {
  .report_left$items <- list()
  invisible(NULL)
}

# For use as an error handler: records the part and returns NULL.
#' @noRd
.report_left_add <- function(what, e) {
  .report_left$items[[length(.report_left$items) + 1L]] <-
    list(what = what, why = conditionMessage(e))
  NULL
}

#' @noRd
.report_left_say <- function() {
  it <- .report_left$items
  .report_left_reset()
  if (!length(it)) return(invisible(NULL))
  what <- vapply(it, `[[`, "", "what")
  why <- vapply(it, `[[`, "", "why")
  keep <- !duplicated(what)
  .say("Report left out ", sum(keep), " part", if (sum(keep) != 1L) "s", ": ",
       .brief_list(what[keep]),
       if (!isVerbose(2L)) "; verbose = 2 gives the reasons")
  for (i in which(keep)) .say2("  ", what[i], ": ", why[i])
  invisible(NULL)
}

#' @noRd
.report_levcost_compare <- function(object, ctx, lc_dots = list(),
                                    cost_unit = NULL) {
  scen <- ctx$scenario
  if (is.null(scen)) return(NULL)
  nm <- object@name
  npv_of <- function(x) {
    if (is.null(x)) return(NULL)
    x <- .levcost_in_unit(x, cost_unit)
    if (inherits(x, "levcost_variants"))
      return(tryCatch(.levcost_by_variant(x, "npv"), error = function(e) NULL))
    if (inherits(x, "levcost")) {
      v <- x$levcost_npv
      if (!length(v)) return(NULL)
      # a single result carries the priced process in the names of its NPV,
      # which is the VARIANT when only one variant was built -- joining on the
      # base name would pair the wrong rows
      lbl <- names(v)[1] %||% nm
      return(data.frame(variant = lbl, levcost_npv = unname(v)[1],
                        stringsAsFactors = FALSE))
    }
    NULL
  }
  post <- tryCatch(.quiet(do.call(
    energyRt::levcost, c(list(object = scen, name = nm, verbose = FALSE),
                         lc_dots))),
    error = function(e) {
      .report_left_add(paste0("ex-post levelized cost of ", nm), e)
    })
  # Ex ante is the DECLARATION. Price it in model context when that model still
  # declares this object -- a scenario's `@model` holds the EXPANDED processes,
  # where the base name no longer exists, so there the object itself is the
  # only thing that can stand for the declaration.
  mod <- ctx$model
  mod_has <- !is.null(mod) && tryCatch(
    nm %in% names(getObjects(mod, class(object)[1])), error = function(e) FALSE)
  ante_from <- if (isTRUE(mod_has)) mod else object
  ante_src <- tryCatch(.quiet(do.call(
    energyRt::levcost, c(list(object = ante_from, name = nm, verbose = FALSE),
                         lc_dots))),
    error = function(e) {
      .report_left_add(paste0("ex-ante levelized cost of ", nm), e)
    })
  a <- npv_of(ante_src); p <- npv_of(post)
  if (is.null(a) && is.null(p)) return(NULL)
  keep <- function(d, lbl) {
    if (is.null(d)) return(NULL)
    k <- intersect(c("variant", "vintage", "cluster", "levcost_npv"), names(d))
    d <- d[, k, drop = FALSE]
    names(d)[names(d) == "levcost_npv"] <- lbl
    d
  }
  a <- keep(a, "ex_ante"); p <- keep(p, "realized")
  out <- if (is.null(a)) p else if (is.null(p)) a else
    merge(a, p, by = intersect(names(a), names(p)), all = TRUE)
  if (!is.null(out) && all(c("ex_ante", "realized") %in% names(out))) {
    out$difference <- out$realized - out$ex_ante
  }
  rownames(out) <- NULL
  out
}

#' @rdname report
#' @export
setMethod(
  "report",
  "technology",
  function(object, template = NULL, image_file = NULL, file = NULL,
           format = "html",
           levcost = NULL, cost_unit = NULL, levcost_peers = NULL,
           open = interactive(), geoscale = NULL, model = NULL,
           scenario = NULL, reports_path = NULL, force = FALSE, ...) {

    # Where this report gets its world from: geometry only, the model the
    # object sits in, or the solved scenario that realized it. See
    # `.report_context()` -- `scenario` implies its model implies its geoscale.
    ctx <- .report_context(object, geoscale = geoscale, model = model,
                           scenario = scenario)

    # default = html only (pdf/tex need LaTeX); explicit requests are honoured
    format <- match.arg(format, c("html", "pdf", "tex", "docx"), several.ok = TRUE)
    format <- .report_check_formats(format)

    # -- resolve template --------------------------------------------------
    tmpl_name <- template %||% .report_misc_template(object) %||% "generic"

    # -- split ... into levcost args vs rmarkdown::render args -------------
    .levcost_params <- .report_levcost_params
    dots        <- list(...)
    # `by_variant` is consumed HERE, not forwarded: levcost(by_variant = TRUE)
    # returns an extracted data.frame, which would fail the levcost_variants
    # test below and silently drop the whole levelised-cost section. The flag
    # instead selects whether the report carries the per-variant tables.
    by_variant  <- dots$by_variant
    dots$by_variant <- NULL
    lc_dots     <- dots[intersect(names(dots), .levcost_params)]
    render_dots <- dots[setdiff(names(dots), .levcost_params)]

    # `levcost` may be a logical convenience flag: TRUE = have report() run
    # levcost() itself (using comm/group/... from ...), FALSE = disable it.
    # NA marks "not specified as a flag" (i.e. NULL or a ready levcost object).
    run_levcost <- NA
    if (is.logical(levcost)) {
      run_levcost <- isTRUE(levcost)
      levcost <- NULL
    }
    auto_levcost <- is.null(levcost) &&
      (isTRUE(run_levcost) || (is.na(run_levcost) && length(lc_dots) > 0))

    # -- locate Rmd template -----------------------------------------------
    # If tmpl_name is an existing file path (not a directory), use it.
    if (file.exists(tmpl_name) && !dir.exists(tmpl_name)) {
      tmpl <- normalizePath(tmpl_name, mustWork = TRUE)
    } else {
      tmpl <- .find_report_template(tmpl_name)
    }

    # -- sort remaining ... into template params vs render args ------------
    # Anything the template declares as a param is passed as one; anything
    # rmarkdown::render() accepts is forwarded; the rest is dropped with a
    # warning (old scripts may carry arguments from retired templates).
    sorted      <- .report_sort_dots(render_dots, tmpl)
    param_dots  <- sorted$params
    render_dots <- sorted$render

    # -- output file base (extension stripped) ------------------------------
    # saved objects render inside their owning folder's reports/; in-memory
    # objects into the temporary get_reports_path() tier; file= wins verbatim
    file_base <- .report_output_base(object, file, reports_path, object@name)

    # -- absolute image path -----------------------------------------------
    # Fall back to the object's own `misc$image` convention, so `report(tech)`
    # picks up an image set in the process designer or a techspec YAML without
    # the caller having to repeat it. URLs are skipped: templates take local
    # files only.
    if (is.null(image_file)) image_file <- .object_image_file(object)
    image_file_abs <- NULL
    if (!is.null(image_file)) {
      if (!file.exists(image_file)) {
        warning("image_file not found and will be ignored: ", image_file)
      } else {
        image_file_abs <- normalizePath(image_file, mustWork = TRUE)
      }
    }

    # -- skip-if-current -----------------------------------------------------
    # The key names the report's content: object hash, template content, user
    # args, image content, and the levcost identity (the cache key an auto-run
    # WOULD use — computed without running, so an up-to-date report returns
    # before levcost, draw() or any plot work happens).
    lc_id <- if (!is.null(levcost)) {
      .levcost_result_id(levcost)
    } else if (auto_levcost) {
      .levcost_call_key(object, lc_dots)
    } else NULL
    # peers enter the key by their levcost identities (a ggplot or the list
    # itself would hash environments and never match across sessions)
    peers_id <- if (!is.null(levcost_peers))
      vapply(levcost_peers, .levcost_result_id, character(1)) else NULL
    key <- .report_key("report/technology", object, tmpl,
                       args = c(param_dots, render_dots,
                                list(cost_unit = cost_unit,
                                     levcost_peers_id = peers_id,
                                     context_level = ctx$level,
                                     context_model = if (!is.null(ctx$model))
                                       ctx$model@name else NULL,
                                     context_scen = if (!is.null(ctx$scenario))
                                       ctx$scenario@name else NULL)),
                       image_file = image_file_abs, levcost_id = lc_id)
    if (!isTRUE(force)) {
      current <- vapply(format, function(f)
        .report_uptodate(file_base, f, key), logical(1))
    } else {
      current <- rep(FALSE, length(format))
    }
    if (all(current)) {
      out_files <- paste0(file_base, ".", format)
      .report_left_reset()
      .say("Report up to date: ",
           paste(vapply(out_files, .show_path, ""), collapse = ", "),
              " (force = TRUE to re-render)")
      .report_open(out_files, open)
      return(invisible(if (length(out_files) == 1L) out_files[1L] else
        out_files))
    }
    format <- format[!current]

    # -- auto-run levcost (cache-backed, see R/levcost.R) --------------
    if (auto_levcost) {
      levcost <- tryCatch(
        do.call(energyRt::levcost, c(list(object = object), lc_dots)),
        error = function(e) {
          warning("levcost() failed inside report(): ",
                  conditionMessage(e), "\nLevelized cost section will be omitted.")
          NULL
        }
      )
    }

    # -- draw() schematic → temp PNG ---------------------------------------
    draw_file <- tryCatch({
      tmp_draw <- tempfile(pattern = "report_draw_", fileext = ".png")
      grDevices::png(tmp_draw, width = 900, height = 600, res = 150, bg = "white")
      draw_fn <- get("draw", envir = asNamespace("energyRt"))
      draw_fn(object)
      grDevices::dev.off()
      if (file.exists(tmp_draw) && file.info(tmp_draw)$size > 5000) tmp_draw else NULL
    }, error = function(e) {
      tryCatch(grDevices::dev.off(), error = function(e2) NULL)
      warning("draw() failed and will be omitted: ", conditionMessage(e))
      NULL
    })

    # -- share frontier chart (geometric, always when groups present) ------
    share_frontier_plot <- tryCatch({
      df <- tech_share_frontier(object)
      if (!is.null(df) && nrow(df) > 0)
        gg_share_frontier(df, base_size = if (any(format %in% c("pdf", "tex"))) 8L else 11L)
      else NULL
    }, error = function(e) {
      warning("share frontier plot failed: ", conditionMessage(e))
      NULL
    })

    # -- levcost: resolve the display instance and vintage tables ----------
    # A `levcost_variants` result is NOT reduced to its first variant any
    # more: the per-vintage NPVs go to the report as a table + comparison
    # chart, while the detail figures (components, frontier) come from ONE
    # instance -- draw()'s default cell (newest vintage / first cluster) --
    # re-priced with the same arguments (analytic under method = "auto",
    # so essentially free) and labeled as that instance.
    levcost_by_vintage_df  <- NULL
    levcost_instance_label <- NULL
    lc_obj <- levcost
    if (inherits(levcost, "levcost_variants") && identical(by_variant, FALSE)) {
      # explicitly asked for a single-instance report: keep the display
      # instance and drop the per-variant table and comparison chart
      lc_obj <- .report_pick_instance(levcost)
    } else if (inherits(levcost, "levcost_variants")) {
      levcost_by_vintage_df <- tryCatch(
        .report_drop_empty_cols(levcost(levcost, by_variant = "npv")),
        error = function(e) NULL)
      inst <- tryCatch(.levcost_instance(object), error = function(e) NULL)
      lc_inst <- NULL
      if (!is.null(inst)) {
        ld <- lc_dots
        ld$frontier <- TRUE
        ld$verbose  <- FALSE
        lc_inst <- tryCatch(
          .quiet(do.call(energyRt::levcost, c(list(object = inst), ld))),
          error = function(e) {
            .report_left_add(paste0("levelized cost of ", inst@name), e)
          })
        if (!inherits(lc_inst, "levcost")) lc_inst <- NULL
      }
      lc_obj <- if (!is.null(lc_inst)) lc_inst else
        .report_pick_instance(levcost)
      levcost_instance_label <- if (!is.null(inst)) inst@name else
        names(lc_obj$levcost_npv)[1]
    } else if (inherits(levcost, "levcost_list")) {
      lc_obj <- levcost[[1]]
    }

    levcost <- .levcost_in_unit(levcost, cost_unit)
    lc_obj  <- .levcost_in_unit(lc_obj, cost_unit)
    levcost_peers <- .levcost_in_unit(levcost_peers, cost_unit)
    if (!is.null(levcost_by_vintage_df))
      levcost_by_vintage_df <- .report_drop_empty_cols(
        levcost(levcost, by_variant = "npv"))

    # -- levcost plots (compact, for inline figure) ------------------------
    levcost_plot  <- NULL
    frontier_plot <- NULL
    levcost_variants_plot <- NULL
    levcost_dim_plots     <- list()
    levcost_peers_plot <- NULL
    if (!is.null(levcost_peers)) {
      levcost_peers_plot <- tryCatch({
        p <- ggplot2::autoplot(levcost_peers, sort = TRUE,
                               cost_unit = cost_unit)
        nm_self <- object@name
        if (!is.null(p)) p +
          ggplot2::scale_x_discrete(labels = function(l)
            ifelse(l == nm_self, paste0("\u25b6 ", l), l)) +
          ggplot2::labs(title = NULL, subtitle = NULL,
                        caption = "\u25b6 marks this process")
        else NULL
      }, error = function(e) NULL)
    }
    if (!is.null(levcost)) {
      compact_theme <- theme_energyRt(base_size = 10L) +
        ggplot2::theme(
          legend.position  = "bottom",
          legend.key.size  = ggplot2::unit(0.3, "cm"),
          legend.text      = ggplot2::element_text(size = 6),
          plot.title       = ggplot2::element_text(size = 8, face = "bold"),
          plot.subtitle    = ggplot2::element_text(size = 7),
          plot.caption     = ggplot2::element_text(size = 6),
          axis.text.x      = ggplot2::element_text(angle = 45, hjust = 1, size = 7),
          plot.margin      = ggplot2::margin(2, 4, 2, 2)
        )
      levcost_plot <- tryCatch({
        p <- ggplot2::autoplot(lc_obj, type = "npv", cost_unit = cost_unit)
        # the section header already names the instance -- an in-plot
        # title just repeats it and steals figure height
        if (!is.null(p)) p + compact_theme +
          ggplot2::labs(title = NULL, subtitle = NULL, caption = NULL)
        else NULL
      }, error = function(e) {
        warning("levcost plot (type='npv') failed: ", conditionMessage(e))
        NULL
      })
      if (!is.null(lc_obj$frontier) && nrow(lc_obj$frontier) > 0) {
        frontier_plot <- tryCatch({
          p <- ggplot2::autoplot(lc_obj, type = "frontier", cost_unit = cost_unit)
          if (!is.null(p)) p + compact_theme else NULL
        }, error = function(e) {
          warning("frontier plot failed: ", conditionMessage(e))
          NULL
        })
      }
      if (inherits(levcost, "levcost_variants")) {
        levcost_variants_plot <- tryCatch({
          p <- ggplot2::autoplot(levcost, type = "npv", cost_unit = cost_unit)
          # the compact raster clips autoplot's full "Levelized cost
          # [unit]" axis title; the section header already says
          # "Levelized Cost", so the axis carries just the unit
          y_short <- if (!is.null(cost_unit) && nzchar(cost_unit)) {
            cost_unit
          } else {
            u <- levcost[[1]]$units
            cu <- if (!is.null(u$costs) && nzchar(u$costs)) u$costs else ""
            au <- if (!is.null(u$activity) && nzchar(u$activity))
              u$activity else ""
            if (nzchar(cu) && nzchar(au)) paste0(cu, "/", au) else
              if (nzchar(cu)) cu else NULL
          }
          if (!is.null(p)) {
            p <- p + compact_theme +
              ggplot2::labs(title = NULL, subtitle = NULL, caption = NULL,
                            x = NULL)
            if (!is.null(y_short)) p <- p + ggplot2::labs(y = y_short)
            p
          } else NULL
        }, error = function(e) {
          warning("levcost by-vintage plot failed: ", conditionMessage(e))
          NULL
        })
      }
      # One figure per varying dimension, beside the combined chart. Handled
      # outside the branch above because `by_region = TRUE` returns a
      # levcost_list of fan-outs, not a levcost_variants -- and that nested
      # shape is the only one where region varies at all.
      levcost_dim_plots <- .levcost_report_dim_plots(
        levcost, cost_unit = cost_unit, compact_theme = compact_theme)
    }

    # -- build params list passed to rmarkdown::render ---------------------
    params <- .tech_report_params_generic(object, image_file_abs, draw_file)
    params$levcost_plot           <- levcost_plot
    params$frontier_plot          <- frontier_plot
    params$share_frontier_plot    <- share_frontier_plot
    params$levcost_variants_plot  <- levcost_variants_plot
    params$levcost_dim_plots      <- levcost_dim_plots
    params$levcost_peers_plot     <- levcost_peers_plot
    params$levcost_by_vintage_df  <- levcost_by_vintage_df
    params$levcost_instance_label <- levcost_instance_label
    # -- context sections: locations map, ex-ante vs realized ---------------
    params$context_level   <- ctx$level
    params$location_plot   <- tryCatch(.report_location_plot(object, ctx),
                                       error = function(e) NULL)
    params$levcost_compare_df <- tryCatch(
      .report_levcost_compare(object, ctx, lc_dots, cost_unit),
      error = function(e) NULL)
    # `units_costs` names the currency of the cost tables; the levelized costs
    # have their own unit once `cost_unit` is given
    params$units_costs         <- .report_currency(object, cost_unit)
    params$levcost_unit        <- .report_levcost_unit(
      cost_unit, if (inherits(lc_obj, "levcost")) lc_obj$units, params$units_act)
    params$levcost_npv         <- NULL
    if (!is.null(lc_obj)) {
      npv <- lc_obj$levcost_npv
      if (!is.null(npv)) params$levcost_npv <- as.numeric(npv)[1]
    }

    # -- ensure TinyTeX is loaded when needed ------------------------------
    if (any(format %in% c("pdf", "tex"))) {
      if (!isNamespaceLoaded("tinytex") && requireNamespace("tinytex", quietly = TRUE)) {
        loadNamespace("tinytex")
      }
    }

    # -- render each format ------------------------------------------------
    out_files <- character(0)
    for (fmt in format) {
      ext  <- switch(fmt, pdf = ".pdf", html = ".html", tex = ".tex",
                     docx = ".docx")
      fout <- paste0(file_base, ext)

      out_fmt <- switch(fmt,
        pdf  = rmarkdown::pdf_document(latex_engine = .report_latex_engine(),
                                       keep_tex = FALSE),
        html = rmarkdown::html_document(self_contained = TRUE,
               # pass hand-written <div>/<span> through as raw HTML: older pandoc
               # parses them as native divs and mis-balances them, swallowing the
               # rest of the document (chunks then leak as raw source).
               md_extensions = "-native_divs-native_spans"),
        tex  = rmarkdown::latex_document(),
        # LaTeX header-includes are ignored by pandoc's docx writer, so the
        # templates degrade gracefully to Word's own styles
        docx = rmarkdown::word_document()
      )

      fmt_params <- params
      if (length(param_dots) > 0) fmt_params[names(param_dots)] <- param_dots
      # only pass params the template declares -- rmarkdown hard-errors on
      # undeclared ones, which would break older / user-supplied templates
      # whenever report() grows a new param
      tmpl_params <- tryCatch(
        names(rmarkdown::yaml_front_matter(tmpl)$params),
        error = function(e) NULL)
      if (!is.null(tmpl_params))
        fmt_params <- fmt_params[names(fmt_params) %in% tmpl_params]
      if (!is.null(image_file_abs) && fmt %in% c("pdf", "tex")) {
        img <- image_file_abs
        if (grepl(" ", img)) {
          ext_img <- tolower(tools::file_ext(img))
          tmp_img <- tempfile(pattern = "report_img_", fileext = paste0(".", ext_img))
          file.copy(img, tmp_img, overwrite = TRUE)
          img <- tmp_img
        }
        fmt_params$image_file <- gsub("\\\\", "/", img)
      }

      .with_knitr_guard(
        do.call(rmarkdown::render, c(
          list(
            input             = tmpl,
            output_format     = out_fmt,
            output_file       = fout,
            params            = fmt_params,
            envir             = new.env(parent = globalenv()),
            intermediates_dir = tempfile("report_int_"),
            quiet             = TRUE
          ),
          render_dots
        ))
      )

      .say_written("Report", fout)
      .report_left_say()
      out_files <- c(out_files, fout)
    }

    .report_sidecar_write(
      file_base, key,
      meta = list(object = list(class = "technology", name = object@name),
                  template = tmpl_name),
      files = stats::setNames(as.list(basename(out_files)), format))

    .report_open(out_files, open)
    invisible(if (length(out_files) == 1L) out_files[1L] else out_files)
  }
)

# ── storage method ────────────────────────────────────────────────────────────
# The generic template renders storage through the same params contract as
# technology, plus the storage-only optional params (reservoir_df, seff_df,
# duration_df, storage_cost_df). The levelized-cost sections are not wired
# for storage yet and are omitted.

#' @rdname report
#' @export
setMethod(
  "report",
  "storage",
  function(object, template = NULL, image_file = NULL, file = NULL,
           format = "html",
           levcost = NULL, cost_unit = NULL, open = interactive(),
           geoscale = NULL, model = NULL, scenario = NULL,
           reports_path = NULL, force = FALSE, ...) {

    ctx <- .report_context(object, geoscale = geoscale, model = model,
                           scenario = scenario)

    format <- match.arg(format, c("html", "pdf", "tex", "docx"), several.ok = TRUE)
    format <- .report_check_formats(format)

    # Levelized cost of storage (LCOS): energyRt >= 0.89 computes levcost()
    # for `storage`, so the section is built exactly as for technology --
    # `levcost = TRUE` runs it here using the levcost arguments passed in `...`.
    .levcost_params <- c("comm", "group", "repo", "price", "exclude",
                         "fuel_costs", "discount",
                         "base_year", "horizon", "calendar", "region",
                         "weather", "solver", "method", "full_output",
                         "verbose", "vintage", "cluster")
    dots0   <- list(...)
    dots0$by_variant <- NULL   # consumed, see the technology method
    lc_dots <- dots0[intersect(names(dots0), .levcost_params)]
    run_levcost <- NA
    if (is.logical(levcost)) {
      run_levcost <- isTRUE(levcost)
      levcost <- NULL
    }
    if (is.null(levcost) &&
        (isTRUE(run_levcost) || (is.na(run_levcost) && length(lc_dots) > 0))) {
      levcost <- tryCatch(
        do.call(energyRt::levcost, c(list(object = object), lc_dots)),
        error = function(e) {
          warning("levcost() failed inside report(): ", conditionMessage(e),
                  "
Levelized cost section will be omitted.")
          NULL
        })
    }

    tmpl_name <- template %||% .report_misc_template(object) %||% "generic"
    tmpl <- if (file.exists(tmpl_name) && !dir.exists(tmpl_name)) {
      normalizePath(tmpl_name, mustWork = TRUE)
    } else {
      .find_report_template(tmpl_name)
    }

    sorted      <- .report_sort_dots(
      dots0[setdiff(names(dots0), .levcost_params)], tmpl)
    param_dots  <- sorted$params
    render_dots <- sorted$render

    file_base <- .report_output_base(object, file, reports_path, object@name)

    if (is.null(image_file)) image_file <- .object_image_file(object)
    image_file_abs <- NULL
    if (!is.null(image_file)) {
      if (!file.exists(image_file)) {
        warning("image_file not found and will be ignored: ", image_file)
      } else {
        image_file_abs <- normalizePath(image_file, mustWork = TRUE)
      }
    }

    key <- .report_key("report/storage", object, tmpl,
                       args = c(param_dots, render_dots,
                                list(cost_unit = cost_unit,
                                     context_level = ctx$level,
                                     context_model = if (!is.null(ctx$model))
                                       ctx$model@name else NULL,
                                     context_scen = if (!is.null(ctx$scenario))
                                       ctx$scenario@name else NULL)),
                       image_file = image_file_abs)
    current <- if (isTRUE(force)) rep(FALSE, length(format)) else
      vapply(format, function(f) .report_uptodate(file_base, f, key),
             logical(1))
    if (all(current)) {
      out_files <- paste0(file_base, ".", format)
      .report_left_reset()
      .say("Report up to date: ",
           paste(vapply(out_files, .show_path, ""), collapse = ", "),
              " (force = TRUE to re-render)")
      .report_open(out_files, open)
      return(invisible(if (length(out_files) == 1L) out_files[1L] else
        out_files))
    }
    format <- format[!current]

    draw_file <- tryCatch({
      tmp_draw <- tempfile(pattern = "report_draw_", fileext = ".png")
      grDevices::png(tmp_draw, width = 900, height = 600, res = 150,
                     bg = "white")
      draw_fn <- get("draw", envir = asNamespace("energyRt"))
      draw_fn(object)
      grDevices::dev.off()
      if (file.exists(tmp_draw) && file.info(tmp_draw)$size > 5000)
        tmp_draw else NULL
    }, error = function(e) {
      tryCatch(grDevices::dev.off(), error = function(e2) NULL)
      warning("draw() failed and will be omitted: ", conditionMessage(e))
      NULL
    })

    params <- .storage_report_params_generic(object, image_file_abs,
                                             draw_file)
    params$context_level   <- ctx$level
    params$location_plot   <- tryCatch(.report_location_plot(object, ctx),
                                       error = function(e) NULL)
    params$levcost_compare_df <- tryCatch(
      .report_levcost_compare(object, ctx, lc_dots, cost_unit),
      error = function(e) NULL)
    params$units_costs <- .report_currency(object, cost_unit)

    # LCOS section, in `cost_unit` or in the report's own units (`units_costs`
    # per `units_act`), which is also what the template uses for the section
    # header.
    if (!is.null(levcost)) {
      levcost <- .levcost_in_unit(levcost, cost_unit)
      params$levcost_unit <- .report_levcost_unit(
        cost_unit, (if (inherits(levcost, "levcost_list")) levcost[[1]] else levcost)$units,
        params$units_act)
      lc_unit <- if (nzchar(params$levcost_unit)) {
        cost_unit
      } else if (nzchar(params$units_costs) && nzchar(params$units_act)) {
        paste0(params$units_costs, "/", params$units_act)
      } else if (nzchar(params$units_costs)) {
        params$units_costs
      } else NULL
      lc_theme <- theme_energyRt(base_size = 10L) +
        ggplot2::theme(
          legend.position = "bottom",
          legend.key.size = ggplot2::unit(0.3, "cm"),
          legend.text     = ggplot2::element_text(size = 6),
          axis.text.x     = ggplot2::element_text(angle = 45, hjust = 1,
                                                  size = 7))
      if (inherits(levcost, "levcost_variants")) {
        params$levcost_by_vintage_df <- tryCatch(
          .report_drop_empty_cols(energyRt::levcost(levcost,
                                                    by_variant = "npv")),
          error = function(e) NULL)
        params$levcost_variants_plot <- tryCatch({
          p <- ggplot2::autoplot(levcost, type = "npv",
                                 cost_unit = lc_unit)
          if (!is.null(p)) {
            p <- p + lc_theme + ggplot2::labs(title = NULL, subtitle = NULL,
                                              caption = NULL, x = NULL)
            if (!is.null(lc_unit)) p <- p + ggplot2::labs(y = lc_unit)
            p
          } else NULL
        }, error = function(e) {
          warning("levcost by-vintage plot failed: ", conditionMessage(e))
          NULL
        })
      } else {
        npv <- levcost$levcost_npv
        if (!is.null(npv)) params$levcost_npv <- as.numeric(npv)[1]
        params$levcost_plot <- tryCatch({
          p <- ggplot2::autoplot(levcost, type = "npv",
                                 cost_unit = lc_unit)
          if (!is.null(p)) p + lc_theme +
            ggplot2::labs(title = NULL, subtitle = NULL, caption = NULL)
          else NULL
        }, error = function(e) NULL)
      }
    }

    if (any(format %in% c("pdf", "tex"))) {
      if (!isNamespaceLoaded("tinytex") &&
          requireNamespace("tinytex", quietly = TRUE)) {
        loadNamespace("tinytex")
      }
    }

    out_files <- character(0)
    for (fmt in format) {
      ext  <- switch(fmt, pdf = ".pdf", html = ".html", tex = ".tex",
                     docx = ".docx")
      fout <- paste0(file_base, ext)
      out_fmt <- switch(fmt,
        pdf  = rmarkdown::pdf_document(latex_engine = .report_latex_engine(),
                                       keep_tex = FALSE),
        html = rmarkdown::html_document(self_contained = TRUE,
               md_extensions = "-native_divs-native_spans"),
        tex  = rmarkdown::latex_document(),
        docx = rmarkdown::word_document()
      )

      fmt_params <- params
      if (length(param_dots) > 0) fmt_params[names(param_dots)] <- param_dots
      tmpl_params <- tryCatch(
        names(rmarkdown::yaml_front_matter(tmpl)$params),
        error = function(e) NULL)
      if (!is.null(tmpl_params))
        fmt_params <- fmt_params[names(fmt_params) %in% tmpl_params]
      if (!is.null(image_file_abs) && fmt %in% c("pdf", "tex")) {
        img <- image_file_abs
        if (grepl(" ", img)) {
          ext_img <- tolower(tools::file_ext(img))
          tmp_img <- tempfile(pattern = "report_img_",
                              fileext = paste0(".", ext_img))
          file.copy(img, tmp_img, overwrite = TRUE)
          img <- tmp_img
        }
        fmt_params$image_file <- gsub("\\\\", "/", img)
      }

      .with_knitr_guard(
        do.call(rmarkdown::render, c(
          list(
            input             = tmpl,
            output_format     = out_fmt,
            output_file       = fout,
            params            = fmt_params,
            envir             = new.env(parent = globalenv()),
            intermediates_dir = tempfile("report_int_"),
            quiet             = TRUE
          ),
          render_dots
        ))
      )
      .say_written("Report", fout)
      .report_left_say()
      out_files <- c(out_files, fout)
    }

    .report_sidecar_write(
      file_base, key,
      meta = list(object = list(class = "storage", name = object@name),
                  template = tmpl_name),
      files = stats::setNames(as.list(basename(out_files)), format))

    .report_open(out_files, open)
    invisible(if (length(out_files) == 1L) out_files[1L] else out_files)
  }
)

# ── repository / model / scenario methods ────────────────────────────────────
# Report a technology from a container: reuse the technology datasheet, injecting
# the levelized cost computed for that container / solved scenario. Give the
# technology via `name = ` (in `...`).
.report_lc_params <- c("comm", "group", "repo", "autocomplete", "price",
                       "exclude", "fuel_costs",
                       "levies", "mix", "tax", "subsidy", "emis_costs",
                       "discount", "base_year", "horizon", "calendar",
                       "region", "weather", "frontier", "solver", "method",
                       "full_output", "verbose", "cache", "cache_dir")

# The reported process plus its topology-group peers, each priced with the
# same arguments (cache-backed). NULL when the process has fewer than two
# priced peers; a peer that fails to price is dropped.
#' @noRd
.levcost_peers_list <- function(container, obj, lc_dots, cap = 12L) {
  procs <- tryCatch(.levcost_processes(container), error = function(e) list())
  if (length(procs) < 2) return(NULL)
  key0 <- .proc_topology_key(obj)
  peers <- Filter(function(p) class(p$object)[1] == class(obj)[1] &&
                    .proc_topology_key(p$object) == key0, procs)
  nms <- vapply(peers, `[[`, character(1), "name")
  if (length(nms) < 2) return(NULL)
  # the reported process always in, the rest alphabetical up to the cap
  nms <- unique(c(obj@name, sort(nms)))
  nms <- nms[seq_len(min(cap, length(nms)))]
  out <- .levcost_name_list(container, nms, lc_dots)
  if (is.null(out) || length(out) < 2) return(NULL)
  out
}

# Price the named processes of a container one by one (cache-backed); a
# variants result reduces to its display instance; failures drop.
#' @noRd
.levcost_name_list <- function(container, nms, lc_args = list()) {
  out <- list()
  for (nm in nms) {
    z <- tryCatch(
      .quiet(do.call(energyRt::levcost, c(list(container, name = nm), lc_args))),
      error = function(e) .report_left_add(paste0("levelized cost of ", nm), e))
    if (inherits(z, "levcost_variants"))
      z <- tryCatch(.report_pick_instance(z), error = function(e) NULL)
    if (inherits(z, "levcost")) out[[nm]] <- z
  }
  if (length(out) == 0) return(NULL)
  structure(out, class = c("levcost_list", "list"))
}

# The display instance of a ready-made `levcost_variants` result: newest
# vintage, first cluster (draw()'s default cell), via the variants key --
# never by parsing names.
#' @noRd
.report_pick_instance <- function(lcv) {
  key <- attr(lcv, "variants")
  if (is.null(key) || nrow(key) == 0) return(lcv[[1]])
  vin <- suppressWarnings(as.integer(key$vintage))
  pick <- if (any(is.finite(vin))) which(vin == max(vin, na.rm = TRUE))[1] else 1L
  lcv[[key$variant[pick]]]
}

.report_container <- function(container, tech_source, object_for_levcost,
                              template, image_file, file, format, levcost,
                              cost_unit, name, dots, open = interactive(),
                              reports_path = NULL, force = FALSE) {
  # a process report from a saved container lands in the CONTAINER's
  # reports/ folder (the process itself is not saved anywhere)
  if (is.null(file) && is.null(reports_path)) {
    own <- .object_store_dir(container)
    if (!is.null(own)) reports_path <- fp(own, "reports")
  }
  if (is.null(name) || !nzchar(name)) {
    .say("report(): give the element `name = ` to report.")
    return(invisible(NULL))
  }
  # element lookup across all classes; `class = ` in ... narrows/disambiguates
  cls_flt <- dots[["class"]]
  dots[["class"]] <- NULL
  found <- tryCatch(
    getObject(tech_source, name = name, class = cls_flt),
    error = function(e) list())
  if (length(found) == 0) {
    .say("report(): element '", name, "' not found in the ",
            class(container)[1], ".")
    return(invisible(NULL))
  }
  if (length(found) > 1) {
    # the same name in several classes: deterministic pick, priced classes
    # first, then alphabetical; `class = ` chooses explicitly
    cl1 <- vapply(found, function(o) class(o)[1], character(1))
    pri <- c(.LEVCOST_CLASSES, setdiff(sort(unique(cl1)), .LEVCOST_CLASSES))
    pick <- order(match(cl1, pri))[1]
    .say("report(): '", name, "' matches several classes (",
            paste(sort(unique(cl1)), collapse = ", "), "); reporting the ",
            cl1[pick], ". Pass `class = ` to choose another.")
    found <- found[pick]
  }
  obj <- found[[1]]
  cls <- class(obj)[1]

  lc_dots     <- dots[intersect(names(dots), .report_lc_params)]
  render_dots <- dots[setdiff(names(dots), .report_lc_params)]
  if (is.null(lc_dots$verbose)) lc_dots$verbose <- FALSE

  if (cls %in% c("technology", "storage")) {
    # process datasheet path, unchanged (storage becomes reachable by name)
    if (is.null(levcost)) {
      levcost <- tryCatch(
        do.call(energyRt::levcost,
                c(list(object_for_levcost, name = name), lc_dots)),
        error = function(e) {
          warning("levcost() failed in report(): ", conditionMessage(e))
          NULL
        })
      if (is.null(levcost)) {
        .say("report(): could not compute levelized cost for '", name,
                "'.")
        return(invisible(NULL))
      }
    }
    peers <- if (cls == "technology")
      .levcost_peers_list(object_for_levcost, obj, lc_dots) else NULL
    # only the technology method has the formal; a named NULL would fall
    # into `...` and warn as an unknown argument
    peers_arg <- if (is.null(peers)) list() else
      list(levcost_peers = peers)
    return(do.call(report, c(list(obj, template = template,
      image_file = image_file, file = file, format = format,
      levcost = levcost, cost_unit = cost_unit, open = open,
      reports_path = reports_path, force = force), peers_arg, render_dots)))
  }

  if (cls == "trade" && is.null(levcost)) {
    # priceable, but a trade datasheet without the levcost section is
    # still useful -- non-fatal
    levcost <- tryCatch(suppressWarnings(
      do.call(energyRt::levcost,
              c(list(object_for_levcost, name = name), lc_dots))),
      error = function(e) NULL)
  }
  do.call(report, c(list(obj, template = template, image_file = image_file,
    file = file, format = format,
    levcost = if (cls == "trade") levcost else NULL,
    open = open, reports_path = reports_path, force = force,
    .container = container), render_dots))
}

# ── whole-object reports ──────────────────────────────────────────────────────
# report(model) / report(repository) without `name`: a full model report --
# configuration + inventory + every process one-by-one.
# report(scenario) without `name`: a results overview built on getMix()/autoplot.

# Shared render loop for the whole-object templates. `params` may be a ready
# list or a zero-argument function building one — the lazy form lets an
# up-to-date report return before any plot/draw work happens. When `owner` and
# `engine` are given the render is skip-if-current (see R/report_cache.R).
.report_render <- function(tmpl_name, params, file, format, render_dots, stub,
                           open = interactive(), class = NULL, owner = NULL,
                           reports_path = NULL, force = FALSE, engine = NULL,
                           key_args = list()) {
  format <- .report_check_formats(
    match.arg(format, c("html", "pdf", "tex", "docx"), several.ok = TRUE))
  # file.exists() is TRUE for directories too -- a template NAME that happens
  # to match a folder in the working directory (e.g. "scenarios") must still
  # resolve as a built-in template name
  tmpl <- if (!is.null(tmpl_name) && file.exists(tmpl_name) &&
              !dir.exists(tmpl_name)) {
    normalizePath(tmpl_name, mustWork = TRUE)
  } else {
    .find_report_template(tmpl_name, class = class)
  }
  sorted <- .report_sort_dots(render_dots, tmpl)
  render_dots <- sorted$render
  file_base <- .report_output_base(owner, file, reports_path, stub)
  key <- if (!is.null(owner) && !is.null(engine)) {
    # key_args lets callers key the render on content OUTSIDE the object
    # hash (e.g. branding image files), without touching .report_key
    .report_key(engine, owner, tmpl,
                args = c(sorted$params, render_dots, key_args))
  } else NULL
  if (!is.null(key)) {
    current <- if (isTRUE(force)) rep(FALSE, length(format)) else
      vapply(format, function(f) .report_uptodate(file_base, f, key),
             logical(1))
    if (all(current)) {
      out_files <- paste0(file_base, ".", format)
      .report_left_reset()
      .say("Report up to date: ",
           paste(vapply(out_files, .show_path, ""), collapse = ", "),
              " (force = TRUE to re-render)")
      .report_open(out_files, open)
      return(invisible(if (length(out_files) == 1L) out_files[1L] else
        out_files))
    }
    format <- format[!current]
  }
  # Back-compat: rmarkdown hard-errors on params a template does not declare,
  # so filter to the declared set -- an older or minimal custom template keeps
  # rendering as the built-in param contracts grow. Computed BEFORE the
  # deferred builder runs so declaration-aware builders (closures taking a
  # `declared` argument) can skip components the template will not show.
  declared <- tryCatch(names(rmarkdown::yaml_front_matter(tmpl)$params),
                       error = function(e) NULL)
  params <- .report_call_params(params, declared)
  if (length(sorted$params) > 0) params[names(sorted$params)] <- sorted$params
  if (!is.null(declared)) params <- params[intersect(names(params), declared)]
  out_files <- character(0)
  for (fmt in format) {
    ext  <- switch(fmt, pdf = ".pdf", html = ".html", tex = ".tex",
                   docx = ".docx")
    fout <- paste0(file_base, ext)
    # a table of contents in the reports that have sections to list
    toc <- isTRUE(class %in% c("model", "scenario", "scenarios"))
    out_fmt <- switch(fmt,
      pdf  = rmarkdown::pdf_document(
        latex_engine = .report_latex_engine(), toc = toc, toc_depth = 3,
        includes = rmarkdown::includes(in_header = .report_latex_header())),
      html = rmarkdown::html_document(self_contained = TRUE,
               toc = toc, toc_depth = 3,
               # pass hand-written <div>/<span> through as raw HTML: older pandoc
               # parses them as native divs and mis-balances them, swallowing the
               # rest of the document (chunks then leak as raw source).
               md_extensions = "-native_divs-native_spans"),
      tex  = rmarkdown::latex_document(),
      docx = rmarkdown::word_document())
    .with_knitr_guard(
      do.call(rmarkdown::render, c(
        list(input = tmpl, output_format = out_fmt, output_file = fout,
             params = params, envir = new.env(parent = globalenv()),
             intermediates_dir = tempfile("report_int_"), quiet = TRUE),
        render_dots))
    )
    .say_written("Report", fout)
    .report_left_say()
    out_files <- c(out_files, fout)
  }
  if (!is.null(key)) {
    .report_sidecar_write(
      file_base, key,
      meta = list(object = list(class = sub("^report/", "", engine),
                                name = stub),
                  template = tmpl_name %||% ""),
      files = stats::setNames(as.list(basename(out_files)), format))
  } else if (length(out_files)) {
    # A report with no single owner (a scenario comparison) is not cached and
    # always renders; it still gets a sidecar, so `list_reports()` and
    # `clear_report_cache()` see it. `key = "uncached"` matches no render key.
    .report_sidecar_write(
      file_base, "uncached",
      meta = list(object = list(class = class %||% "", name = stub),
                  template = tmpl_name %||% ""),
      files = stats::setNames(as.list(basename(out_files)), format))
  }
  .report_open(out_files, open)
  invisible(if (length(out_files) == 1L) out_files[1L] else out_files)
}

# Compact parameter table for one process (technology or storage).
.proc_info_df <- function(p) {
  rows <- list()
  add <- function(k, v) {
    v <- v[!is.na(v) & nzchar(as.character(v))]
    if (length(v) > 0)
      rows[[length(rows) + 1L]] <<- data.frame(parameter = k,
        value = paste(unique(v), collapse = ", "), stringsAsFactors = FALSE)
  }
  gs <- function(sl) tryCatch(methods::slot(p, sl), error = function(e) NULL)
  inp <- gs("input"); out <- gs("output")
  if (is.data.frame(inp) && nrow(inp) > 0) add("input", as.character(inp$comm))
  if (is.data.frame(out) && nrow(out) > 0) add("output", as.character(out$comm))
  stg <- gs("storage")                       # storage reservoir role
  if (is.data.frame(stg) && nrow(stg) > 0) {
    add("storage", as.character(stg$comm))
  }
  ceff <- gs("ceff")
  if (is.data.frame(ceff) && nrow(ceff) > 0) {
    for (cc in intersect(c("cinp2use", "cact2cout", "cinp2ginp"), names(ceff))) {
      v <- ceff[[cc]]; v <- v[!is.na(v)]
      if (length(v) > 0) add(cc, paste(signif(v, 3)))
    }
  }
  geff <- gs("geff")
  if (is.data.frame(geff) && "ginp2use" %in% names(geff)) {
    v <- geff$ginp2use[!is.na(geff$ginp2use)]
    if (length(v) > 0) add("ginp2use", paste(signif(v, 3)))
  }
  num_rng <- function(d, col, unit = "") {
    if (is.data.frame(d) && col %in% names(d)) {
      v <- suppressWarnings(as.numeric(d[[col]])); v <- v[is.finite(v)]
      if (length(v) > 0) {
        r <- range(v)
        return(paste0(if (r[1] == r[2]) signif(r[1], 4) else
          paste(signif(r[1], 4), "-", signif(r[2], 4)), unit))
      }
    }
    NA_character_
  }
  add("invcost", num_rng(gs("invcost"), "invcost"))
  add("fixom",   num_rng(gs("fixom"),   "fixom"))
  add("varom",   num_rng(gs("varom"),   "varom"))
  # storage costs and efficiencies live in part-prefixed columns
  for (cc in c("stg.invcost", "inp.invcost", "out.invcost")) {
    add(cc, num_rng(gs("invcost"), cc))
  }
  for (cc in c("stg.fixom", "inp.fixom", "out.fixom")) {
    add(cc, num_rng(gs("fixom"), cc))
  }
  for (cc in c("stg.varom", "inp.varom", "out.varom")) {
    add(cc, num_rng(gs("varom"), cc))
  }
  for (cc in c("inp.eff", "out.eff", "stg.eff")) {
    add(cc, num_rng(gs("seff"), cc))
  }
  for (cc in c("duration.lo", "duration.up", "duration.fx", "duration")) {
    add(cc, num_rng(gs("duration"), cc))
  }
  # lifespan lives in `@vintage` for technology, in the separate slots elsewhere
  ol <- .lifespan_resolve(p, "olife")
  if (nrow(ol) > 0) add("olife", ol$olife[1])
  st <- .lifespan_resolve(p, "start")
  if (nrow(st) > 0) add("start", st$start[1])
  # retirement windows, the stock and new capacity apart
  rw <- tryCatch(.proc_retirement_rows(p), error = function(e) NULL)
  for (k in names(rw)) add(k, rw[[k]])
  # A clustered process is several parallel sub-processes -- resource grades,
  # mountings, loss tranches -- and a cluster may be declared only where it
  # exists. Naming them, with the count of regions each reaches, is the
  # difference between "a wind farm" and "a wind farm on the exposed coast".
  cl <- gs("cluster")
  if (is.data.frame(cl) && nrow(cl) > 0 && "cluster" %in% names(cl)) {
    u <- unique(as.character(cl$cluster))
    u <- u[!is.na(u)]
    if (length(u) > 0) {
      lab <- if ("region" %in% names(cl) && !all(is.na(cl$region))) {
        n <- vapply(u, function(k) length(unique(
          cl$region[as.character(cl$cluster) == k])), 1L)
        paste0(u, " (", n, ifelse(n == 1, " region", " regions"), ")")
      } else u
      add("grades", paste(lab, collapse = ", "))
    }
  }
  cap <- gs("capacity")
  if (is.data.frame(cap) && "stock" %in% names(cap)) {
    v <- cap$stock[!is.na(cap$stock)]
    if (length(v) > 0) add("stock (total)", signif(sum(v), 4))
    # the fleet standing in the FIRST declared year, split by grade: a stock
    # declared at both ends of the horizon would otherwise be counted twice
    if ("cluster" %in% names(cap) && "year" %in% names(cap)) {
      d <- cap[!is.na(cap$stock) & !is.na(cap$cluster), , drop = FALSE]
      # A stock may be declared without a year (it stands in every year);
      # min() over no year at all is Inf and would drop every row.
      if (any(!is.na(d$year)))
        d <- d[is.na(d$year) | d$year == min(d$year, na.rm = TRUE), , drop = FALSE]
      d <- d[d$stock > 0, , drop = FALSE]
      if (nrow(d) > 0) {
        bg <- tapply(d$stock, as.character(d$cluster), sum)
        add("stock by grade",
            paste(paste0(names(bg), " ", signif(bg, 4)), collapse = ", "))
      }
    }
  }
  w <- gs("weather")
  if (is.data.frame(w) && nrow(w) > 0) add("weather", as.character(w$weather))
  if (length(rows) == 0) return(NULL)
  do.call(rbind, rows)
}

# Materialize a params argument: plain lists pass through; a 0-arg closure
# is called as before; a closure with an argument receives the template's
# declared param names so it can build only what will be shown.
#' @noRd
.report_call_params <- function(params, declared = NULL) {
  if (!is.function(params)) return(params)
  if (length(formals(params)) > 0) params(declared) else params()
}

# User-supplied image paths: every file must exist (error names the
# missing ones), normalized and deduplicated.
#' @noRd
.validated_files <- function(paths, what = "image") {
  paths <- as.character(paths)
  bad <- paths[!file.exists(paths)]
  if (length(bad) > 0) {
    stop(what, " file(s) not found: ", paste(bad, collapse = ", "))
  }
  unique(normalizePath(paths, mustWork = TRUE))
}

# Validated existing files from misc keys, in order; character(0) if none.
#' @noRd
.misc_files <- function(x, keys) {
  out <- character(0)
  for (k in keys) {
    v <- tryCatch(x@misc[[k]], error = function(e) NULL)
    if (is.null(v) || !is.character(v)) next
    v <- v[nzchar(v) & file.exists(v)]
    if (length(v) > 0) out <- c(out, normalizePath(v, mustWork = TRUE))
  }
  unique(out)
}

# All branding images of a container, in display order. `override`
# (report(logos = )) REPLACES the misc-derived set entirely and every file
# must exist; otherwise `misc$logos` first, then the scalar `misc$logo` /
# `misc$image` conventions. A scenario shows its MODEL's logos first, then
# its own.
#' @noRd
.container_logo_files <- function(x, override = NULL) {
  if (!is.null(override)) return(.validated_files(override, "logo"))
  own <- .misc_files(x, c("logos", "logo", "image"))
  if (is(x, "scenario")) {
    mod_logos <- tryCatch(.misc_files(x@model, c("logos", "logo", "image")),
                          error = function(e) character(0))
    return(unique(c(mod_logos, own)))
  }
  own
}

# The optional half-page hero figure (misc$figure); override wins.
#' @noRd
.container_figure_file <- function(x, override = NULL) {
  if (!is.null(override)) return(.validated_files(override, "figure")[1])
  f <- .misc_files(x, "figure")
  if (length(f) > 0) f[1] else NULL
}

# Content hashes of branding files for the render key: a changed or
# reordered logo re-renders an otherwise up-to-date report.
#' @noRd
.branding_key <- function(...) {
  files <- unique(unlist(list(...)))
  files <- files[!is.na(files) & nzchar(files)]
  if (length(files) == 0) return(list())
  list(branding = vapply(files, function(f) {
    tryCatch(rlang::hash(readBin(f, "raw", file.size(f))),
             error = function(e) f)
  }, character(1)))
}

# Structural fingerprint of a process: class + sorted commodity sets. Two
# processes with the same key differ only in parameter VALUES -- values are
# deliberately not in the key, so region-replicated technologies group
# together.
#' @noRd
.proc_topology_key <- function(p) {
  gs <- function(sl, col) {
    d <- tryCatch(methods::slot(p, sl), error = function(e) NULL)
    if (!is.data.frame(d) || !col %in% names(d)) return(character(0))
    sort(unique(as.character(stats::na.omit(d[[col]]))))
  }
  paste0(class(p)[1],
         "|in=", paste(gs("input", "comm"), collapse = ","),
         "|out=", paste(gs("output", "comm"), collapse = ","),
         "|stg=", paste(gs("storage", "comm"), collapse = ","),
         "|aux=", paste(gs("aux", "acomm"), collapse = ","))
}

# Human-readable label from a topology key: "COA -> ELC (+CO2)".
#' @noRd
.proc_topology_label <- function(key) {
  part <- function(tag) {
    m <- regmatches(key, regexpr(paste0("\\|", tag, "=[^|]*"), key))
    if (length(m) == 0) return("")
    sub(paste0("^\\|", tag, "="), "", m)
  }
  inp <- part("in"); out <- part("out"); stg <- part("stg"); aux <- part("aux")
  # a class with no ports at all (e.g. trade) labels as its class name
  if (!nzchar(inp) && !nzchar(out) && !nzchar(stg) && !nzchar(aux))
    return(sub("\\|.*$", "", key))
  lab <- paste0(if (nzchar(inp)) inp else "-", " -> ",
                if (nzchar(out)) out else if (nzchar(stg))
                  paste0("[", stg, "]") else "-")
  if (nzchar(aux)) lab <- paste0(lab, " (+", aux, ")")
  lab
}

# Merge the per-member .proc_info_df() tables of one topology group into a
# ranges view: numeric singletons collapse to "min - max", small string sets
# to their union, anything else to "varies (n distinct)". Reuses
# .proc_info_df() itself, so the parameter list cannot drift.
#' @noRd
.proc_ranges_df <- function(members) {
  infos <- lapply(members, function(p)
    tryCatch(.proc_info_df(p), error = function(e) NULL))
  infos <- Filter(function(d) is.data.frame(d) && nrow(d) > 0, infos)
  if (length(infos) == 0) return(NULL)
  all_par <- unique(unlist(lapply(infos, function(d) d$parameter)))
  rows <- lapply(all_par, function(pp) {
    vals <- unlist(lapply(infos, function(d)
      d$value[d$parameter == pp]))
    vals <- vals[!is.na(vals) & nzchar(vals)]
    u <- unique(vals)
    num <- suppressWarnings(as.numeric(u))
    rng <- if (length(u) == 1) {
      u
    } else if (all(is.finite(num))) {
      paste(signif(min(num), 4), "-", signif(max(num), 4))
    } else if (length(u) <= 4) {
      paste(u, collapse = "; ")
    } else {
      paste0("varies (", length(u), " distinct)")
    }
    data.frame(parameter = pp, range = rng, members = length(vals),
               stringsAsFactors = FALSE)
  })
  do.call(rbind, rows)
}

# Group processes by topology. One draw() schematic per GROUP, rendered from
# the representative = first member, sorted by name.
#' @noRd
.proc_groups <- function(procs, draw = TRUE) {
  if (length(procs) == 0) return(list())
  keys <- vapply(procs, .proc_topology_key, character(1))
  nms <- vapply(procs, function(p) p@name, character(1))
  groups <- split(seq_along(procs), keys)
  out <- lapply(names(groups), function(k) {
    idx <- groups[[k]][order(nms[groups[[k]]])]
    .proc_group_build(procs[idx], key = k, label = .proc_topology_label(k),
                      draw = draw)
  })
  out <- out[order(-vapply(out, function(g) g$n, integer(1)),
                   vapply(out, function(g) g$class, character(1)),
                   vapply(out, function(g) g$label, character(1)))]
  # index stamped after the final sort so G1..Gn matches display order
  for (i in seq_along(out)) out[[i]]$index <- sprintf("G%d", i)
  out
}

# One report group from its member objects: schematic of the first member,
# member table, parameter ranges and the per-member detail table.
#' @noRd
.proc_group_build <- function(members, key, label, draw = TRUE) {
  rep_ <- members[[1]]
  draw_file <- if (isTRUE(draw)) .report_draw_png(rep_) else NULL
  members_df <- data.frame(
    name = vapply(members, function(p) p@name, character(1)),
    desc = vapply(members, function(p)
      tryCatch(p@desc, error = function(e) ""), character(1)),
    stringsAsFactors = FALSE)
  detail_df <- tryCatch({
    dparts <- lapply(members, function(p) {
      d <- .proc_info_df(p)
      if (is.null(d)) return(NULL)
      keep <- d$parameter %in% c("input", "output", "invcost", "fixom",
                                 "varom", "olife", "start",
                                 "stock (total)")
      d <- d[keep, , drop = FALSE]
      if (nrow(d) == 0) return(NULL)
      w <- as.data.frame(as.list(stats::setNames(d$value, d$parameter)),
                        optional = TRUE, stringsAsFactors = FALSE)
      cbind(data.frame(name = p@name, stringsAsFactors = FALSE), w)
    })
    dparts <- Filter(Negate(is.null), dparts)
    if (length(dparts) == 0) NULL else {
      cols <- unique(unlist(lapply(dparts, names)))
      dparts <- lapply(dparts, function(d) {
        for (cc in setdiff(cols, names(d))) d[[cc]] <- NA
        d[, cols, drop = FALSE]
      })
      do.call(rbind, dparts)
    }
  }, error = function(e) NULL)
  cls <- unique(vapply(members, function(p) class(p)[1], character(1)))
  list(key = key, class = if (length(cls) == 1L) cls else "process",
       label = label,
       members = members_df$name, n = length(members),
       representative = rep_@name,
       members_df = members_df,
       ranges_df = .proc_ranges_df(members),
       detail_df = detail_df,
       draw_file = draw_file)
}

# A representative sample of processes: one per topology first (alphabetical
# within each), then alphabetical fill, up to `n`.
#' @noRd
.proc_sample <- function(procs, n = 12L) {
  if (length(procs) <= n) return(procs)
  nms <- vapply(procs, function(p) p@name, character(1))
  procs <- procs[order(nms)]
  nms <- sort(nms)
  keys <- vapply(procs, .proc_topology_key, character(1))
  first <- !duplicated(keys)
  pick <- which(first)[seq_len(min(n, sum(first)))]
  if (length(pick) < n)
    pick <- c(pick, setdiff(seq_along(procs), pick)[seq_len(n - length(pick))])
  procs[sort(pick)]
}

# Resolve the report's process groups. Precedence: `groups` argument >
# `container@misc$report_groups` > a scenario's model misc. A spec is a
# named list of character vectors; an entry equal to a process name is that
# process, any other entry is a regex over process names. `FALSE` = no
# groups; `"topology"` = auto-grouping by structure. Processes in no group
# form a final "Ungrouped" sample.
#' @noRd
.report_groups_resolve <- function(container, groups = NULL, procs,
                                   draw = TRUE, sample_n = 12L) {
  spec <- groups
  if (is.null(spec)) {
    spec <- tryCatch(container@misc$report_groups, error = function(e) NULL)
    if (is.null(spec) && inherits(container, "scenario"))
      spec <- tryCatch(container@model@misc$report_groups,
                       error = function(e) NULL)
  }
  if (is.null(spec) || isFALSE(spec) || length(procs) == 0) return(list())
  if (identical(spec, "topology")) return(.proc_groups(procs, draw = draw))
  if (!is.list(spec) || is.null(names(spec)) || any(!nzchar(names(spec)))) {
    warning("report(): `groups` must be a named list of process names or ",
            "patterns; ignoring it.", call. = FALSE)
    return(list())
  }
  nms <- vapply(procs, function(p) p@name, character(1))
  taken <- rep(FALSE, length(procs))
  out <- list()
  for (g in names(spec)) {
    pat <- as.character(spec[[g]])
    hit <- rep(FALSE, length(procs))
    for (q in pat[nzchar(pat)]) {
      hit <- hit | if (q %in% nms) nms == q else
        grepl(q, nms, perl = TRUE)
    }
    idx <- which(hit & !taken)
    if (length(idx) == 0) {
      warning("report(): group '", g, "' matches no (unclaimed) process.",
              call. = FALSE)
      next
    }
    taken[idx] <- TRUE
    idx <- idx[order(nms[idx])]
    out[[length(out) + 1L]] <- .proc_group_build(procs[idx], key = g,
                                                 label = g, draw = draw)
  }
  rest <- which(!taken)
  if (length(rest) > 0) {
    smp <- .proc_sample(procs[rest], n = sample_n)
    lab <- if (length(rest) > length(smp))
      paste0("Ungrouped (sample of ", length(smp), " of ", length(rest), ")")
      else "Ungrouped"
    out[[length(out) + 1L]] <- .proc_group_build(smp, key = "Ungrouped",
                                                 label = lab, draw = draw)
  }
  for (i in seq_along(out)) out[[i]]$index <- out[[i]]$key
  out
}

# Normalized spec for the render key: a stable, environment-free value.
#' @noRd
.report_groups_key <- function(container, groups = NULL) {
  spec <- groups
  if (is.null(spec)) {
    spec <- tryCatch(container@misc$report_groups, error = function(e) NULL)
    if (is.null(spec) && inherits(container, "scenario"))
      spec <- tryCatch(container@model@misc$report_groups,
                       error = function(e) NULL)
  }
  if (is.null(spec)) return(NULL)
  if (is.list(spec)) lapply(spec, as.character) else as.character(spec)
}

# Per-(weather, region) summary of the factor values: unweighted mean /
# min / max over timeslices and years.
#' @noRd
.weather_cf_df <- function(weas) {
  rows <- lapply(weas, function(w) {
    d <- tryCatch(as.data.frame(w@weather), error = function(e) NULL)
    if (!is.data.frame(d) || !"wval" %in% names(d)) return(NULL)
    v <- suppressWarnings(as.numeric(d$wval))
    ok <- is.finite(v)
    if (!any(ok)) return(NULL)
    d <- d[ok, , drop = FALSE]; v <- v[ok]
    if (!"region" %in% names(d)) d$region <- NA_character_
    d$region[is.na(d$region)] <- "(all)"
    data.frame(weather = w@name,
               region = names(tapply(v, d$region, mean)),
               mean = signif(unname(tapply(v, d$region, mean)), 4),
               min = signif(unname(tapply(v, d$region, min)), 4),
               max = signif(unname(tapply(v, d$region, max)), 4),
               stringsAsFactors = FALSE)
  })
  rows <- Filter(Negate(is.null), rows)
  if (length(rows) == 0) return(NULL)
  do.call(rbind, rows)
}

# Group index table: the chart/section key (G1..Gn) mapped back to the
# full structure.
#' @noRd
.proc_group_index_df <- function(groups) {
  if (length(groups) == 0) return(NULL)
  data.frame(
    index = vapply(groups, function(g) g$index, character(1)),
    structure = vapply(groups, function(g) g$label, character(1)),
    class = vapply(groups, function(g) g$class, character(1)),
    n = vapply(groups, function(g) g$n, integer(1)),
    stringsAsFactors = FALSE)
}

# Levcost comparison components for a container report (`levcost = TRUE`
# opt-in): price every process the container can price, join the
# topology-group index, and build the overall + per-group comparison
# charts. Each component NULLs independently on failure.
#' @noRd
.levcost_cmp_params <- function(container, want, enabled,
                                lc_args = list(), cost_unit = NULL,
                                groups = NULL) {
  none <- list(levcost_df = NULL, levcost_cmp_plot = NULL,
               levcost_group_plots = NULL)
  wanted <- want("levcost_df") || want("levcost_cmp_plot") ||
    want("levcost_group_plots")
  if (!isTRUE(enabled) || !wanted) return(none)
  # not recorded as left out: a container that cannot be priced as a whole
  # is priced name by name below, and a failure there is recorded
  lc <- tryCatch(
    .quiet(do.call(energyRt::levcost, c(list(container), lc_args))),
    error = function(e) NULL)
  if (inherits(lc, "levcost") && !inherits(lc, "levcost_list")) {
    nm1 <- names(lc$levcost_npv)[1] %||% "process"
    lc <- structure(stats::setNames(list(lc), nm1),
                    class = c("levcost_list", "list"))
  }
  if (!inherits(lc, "levcost_list") || length(lc) == 0) {
    # no whole-container fan-out (a scenario's levcost needs `name =`):
    # price each priceable process by name instead
    nms <- vapply(tryCatch(.levcost_processes(container),
                           error = function(e) list()),
                  `[[`, character(1), "name")
    lc <- .levcost_name_list(container, nms, lc_args)
  }
  if (!inherits(lc, "levcost_list") || length(lc) == 0) return(none)
  lc <- .levcost_in_unit(lc, cost_unit)

  # groups come from the report's resolved set (user-defined or topology);
  # none means no per-group charts
  if (is.null(groups)) groups <- list()
  idx_map <- if (length(groups) > 0) unlist(lapply(groups, function(g)
    stats::setNames(rep(g$index, length(g$members)), g$members)))
    else stats::setNames(character(0), character(0))

  levcost_df <- if (want("levcost_df")) tryCatch({
    # One row per PRICED THING, which for a process declaring vintages or
    # resource grades is one row per cell, not one for the process. A graded
    # wind farm is six costs and they differ by a factor of two; reporting
    # the first of them as "the" levelized cost of the process reports one
    # grade and silently drops the rest.
    rows <- lapply(names(lc), function(nm) {
      grp <- unname(idx_map[nm])
      blank <- function(n) rep(NA_character_, n)
      if (inherits(lc[[nm]], "levcost_variants")) {
        v <- attr(lc[[nm]], "by_variant_npv")
        if (is.null(v) || nrow(v) == 0) return(NULL)
        return(data.frame(
          process = nm,
          variant = as.character(v$variant),
          vintage = if ("vintage" %in% names(v)) as.character(v$vintage)
                    else blank(nrow(v)),
          cluster = if ("cluster" %in% names(v)) as.character(v$cluster)
                    else blank(nrow(v)),
          group = grp,
          levcost_npv = signif(as.numeric(v$levcost_npv), 5),
          stringsAsFactors = FALSE))
      }
      npv <- lc[[nm]][["levcost_npv"]]
      if (is.null(npv) || length(npv) == 0) return(NULL)
      data.frame(process = nm, variant = NA_character_,
                 vintage = NA_character_, cluster = NA_character_,
                 group = grp,
                 levcost_npv = signif(as.numeric(npv)[1], 5),
                 stringsAsFactors = FALSE)
    })
    rows <- Filter(Negate(is.null), rows)
    if (length(rows) > 0) {
      lcdf <- do.call(rbind, rows)
      # a column nothing filled is noise in the table, not information
      for (cl in c("variant", "vintage", "cluster"))
        if (all(is.na(lcdf[[cl]]))) lcdf[[cl]] <- NULL
      # most expensive first, so a template cap shows what matters
      lcdf[order(-lcdf$levcost_npv), , drop = FALSE]
    } else NULL
  }, error = function(e) NULL) else NULL

  levcost_cmp_plot <- if (want("levcost_cmp_plot")) tryCatch(
    ggplot2::autoplot(lc, top_n = 15L, cost_unit = cost_unit),
    error = function(e) NULL) else NULL

  levcost_group_plots <- if (want("levcost_group_plots") &&
                             length(groups) > 0) tryCatch({
    ps <- list()
    for (g in groups) {
      mem <- intersect(g$members, names(lc))
      if (length(mem) < 2) next
      sub <- structure(lc[mem], class = c("levcost_list", "list"))
      p <- tryCatch(ggplot2::autoplot(sub, cost_unit = cost_unit),
                    error = function(e) NULL)
      # the list name is the figure caption in the templates
      if (!is.null(p)) ps[[if (identical(g$index, g$label)) g$label else
        paste0(g$index, " \u2014 ", g$label)]] <- p
    }
    if (length(ps) == 0) NULL else ps
  }, error = function(e) NULL) else NULL

  list(levcost_df = levcost_df, levcost_cmp_plot = levcost_cmp_plot,
       levcost_group_plots = levcost_group_plots)
}

# A container's header image: `misc$logo` first (the report-specific hook),
# then the general `misc$image` convention. Local files only.
#' @noRd
.container_logo_file <- function(x) {
  cand <- c(tryCatch(x@misc$logo, error = function(e) NULL),
            tryCatch(x@misc$image, error = function(e) NULL))
  for (p in cand) {
    if (is.character(p) && length(p) == 1L && nzchar(p) && file.exists(p)) {
      return(normalizePath(p, mustWork = TRUE))
    }
  }
  NULL
}

.report_model <- function(object, template, file, format, dots,
                          open = interactive(), reports_path = NULL,
                          force = FALSE, logos = NULL, figure = NULL,
                          levcost = NULL, cost_unit = NULL, groups = NULL,
                          interpolate = FALSE, scenario = NULL) {
  is_model <- inherits(object, "model")
  nm   <- if (nzchar(object@name)) object@name else class(object)[1]

  # `levcost = TRUE` opt-in claims the levcost() arguments from `...`
  lc_dots <- list()
  if (isTRUE(levcost)) {
    lc_dots <- dots[intersect(names(dots), .report_levcost_params)]
    dots <- dots[setdiff(names(dots), .report_levcost_params)]
  }

  # branding resolved eagerly (cheap): it also enters the render key, so a
  # changed logo/figure re-renders an otherwise up-to-date report
  logos_r <- .container_logo_files(object, override = logos)
  figure_r <- .container_figure_file(object, override = figure)

  # Everything below is deferred: an up-to-date report never builds it.
  # `declared` = the chosen template's param names; components a template
  # does not declare are never built.
  params_fn <- function(declared = NULL) {
  want <- function(p) is.null(declared) || p %in% declared
  desc <- tryCatch(object@desc, error = function(e) "")

  # -- diagnostics: an interpolation (in memory, discarded) or a given scenario
  diag <- if (is_model && (want("operability_df") || want("diagnostics_note")))
    .report_diagnostics(object, interpolate, scenario) else list()
  combustion_df <- if (is_model && want("combustion_df")) .report_combustion(object)

  # -- configuration (model only) ------------------------------------------
  config_df <- NULL
  horizon <- cal <- NULL
  discount_df <- calendar_df <- geoscale_df <- year_calendars_df <- NULL
  horizon_plot <- calendar_plot <- year_calendars_plot <- NULL
  calendar_full_plot <- calendar_note <- NULL
  geo_ok <- requireNamespace("geoscales", quietly = TRUE) &&
    requireNamespace("sf", quietly = TRUE)
  if (is_model) {
    cfg <- object@config
    horizon <- tryCatch(cfg@horizon, error = function(e) NULL)
    cal     <- tryCatch(cfg@calendar, error = function(e) NULL)
    config_df <- .config_report_rows(cfg)
    discount_df <- .config_discount_df(cfg)
    calendar_df <- if (!is.null(cal)) .calendar_frames_df(cal) else NULL
    if (want("year_calendars_df")) {
      year_calendars_df <- tryCatch(.year_calendars_df(cfg),
                                    error = function(e) NULL)
    }
    if (want("year_calendars_plot")) {
      year_calendars_plot <- tryCatch(gg_year_calendars(cfg),
                                      error = function(e) NULL)
    }

    if (!is.null(horizon) && want("horizon_plot")) {
      horizon_plot <- tryCatch(ggplot2::autoplot(horizon),
                               error = function(e) NULL)
    }
    if (!is.null(cal) && (want("calendar_plot") || want("calendar_full_plot"))) {
      cc <- .report_calendar_pair(cal, cal)
      calendar_full_plot <- cc$full
      calendar_plot <- cc$sample
      calendar_note <- cc$note
    }
  }

  # geoscale summary + figures: geoscales is Suggests, so everything crosses
  # through its exported accessors under a requireNamespace() guard
  geo_map <- geo_stack <- geo_full_map <- geo_note <- NULL
  if (is_model &&
      (want("geoscale_df") || want("geo_map") || want("geo_stack") ||
         want("geo_full_map"))) {
    gs <- tryCatch(getGeoscale(object), error = function(e) NULL)
    if (!is.null(gs) && requireNamespace("geoscales", quietly = TRUE)) {
      if (want("geoscale_df")) {
        geoscale_df <- tryCatch({
          lv <- as.character(geoscales::geoscale_geoframes(gs))
          data.frame(
            geoframe = lv,
            regions = vapply(lv, function(l)
              length(geoscales::geoscale_regions(gs, l)), integer(1)),
            stringsAsFactors = FALSE)
        }, error = function(e) NULL)
      }
      if (geo_ok && (want("geo_map") || want("geo_full_map"))) {
        gg <- .report_geoscale_pair(.report_geoscale_full(object, gs), gs)
        geo_full_map <- gg$full
        geo_map <- gg$sample
        geo_note <- gg$note
      }
      if (geo_ok && want("geo_stack")) {
        nfr <- tryCatch(length(geoscales::geoscale_geoframes(gs)),
                        error = function(e) 1L)
        if (nfr > 1) {
          geo_stack <- tryCatch(
            geoscales::gg_geoscale(gs, type = "stack", view = "cabinet",
                                   direction = "down"),
            error = function(e) NULL)
        }
      }
    }
  }

  gobj <- function(cls) tryCatch(getObjects(object, cls),
                                 error = function(e) list())
  comms <- gobj("commodity"); sups <- gobj("supply"); dems <- gobj("demand")
  stgs  <- gobj("storage");   trds <- gobj("trade")
  cns   <- gobj("constraint"); techs <- gobj("technology")
  exps  <- gobj("export");    imps  <- gobj("import")
  weas  <- gobj("weather");   taxes <- gobj("tax"); subs <- gobj("subsidy")
  csts  <- gobj("costs")

  # every class a repository can hold (`repository@permit`)
  counts_df <- data.frame(
    class = c("commodity", "supply", "demand", "technology", "storage",
              "trade", "export", "import", "weather", "tax", "subsidy",
              "costs", "constraint"),
    count = c(length(comms), length(sups), length(dems), length(techs),
              length(stgs), length(trds), length(exps), length(imps),
              length(weas), length(taxes), length(subs), length(csts),
              length(cns)),
    stringsAsFactors = FALSE)
  counts_df <- counts_df[counts_df$count > 0, , drop = FALSE]

  slot_chr <- function(x, sl) {
    v <- tryCatch(methods::slot(x, sl), error = function(e) NULL)
    v <- as.character(v); v <- v[!is.na(v) & nzchar(v)]
    if (length(v) == 0) "" else paste(unique(v), collapse = ", ")
  }

  # the level each commodity balances at (`@geoframe`); empty = the model's
  # finest regions. Shown beside every commodity the tables name.
  comm_gf <- vapply(comms, function(x) {
    g <- slot_chr(x, "geoframe"); if (nzchar(g)) g else "(finest)"
  }, character(1))
  names(comm_gf) <- vapply(comms, function(x) x@name, character(1))
  gf_of <- function(cm) {
    cm <- as.character(cm); cm <- cm[!is.na(cm) & nzchar(cm)]
    if (!length(cm)) return("")
    g <- comm_gf[cm]; g[is.na(g)] <- "?"
    paste(unique(g), collapse = ", ")
  }

  comm_df <- if (length(comms) > 0) do.call(rbind, lapply(comms, function(x) {
    em <- if (nrow(x@emis) > 0)
      paste(x@emis$comm, x@emis$emis, x@emis$unit, collapse = "; ") else ""
    data.frame(name = x@name, unit = .unit_chr_report(x),
               timeframe = x@timeframe[1], geoframe = gf_of(x@name), emissions = em,
               desc = slot_chr(x, "desc"), stringsAsFactors = FALSE)
  })) else NULL

  sup_df <- if (length(sups) > 0) do.call(rbind, lapply(sups, function(x) {
    cost <- if (nrow(x@supply) > 0 && "cost" %in% names(x@supply)) {
      v <- x@supply$cost[!is.na(x@supply$cost)]
      if (length(v) > 0) paste(unique(signif(range(v), 4)), collapse = " - ") else ""
    } else ""
    data.frame(name = x@name, commodity = paste(x@commodity, collapse = ", "),
               geoframe = gf_of(x@commodity),
               region = slot_chr(x, "region"), cost = cost,
               stringsAsFactors = FALSE)
  })) else NULL

  # Annual totals weighted by the model's calendar and grown, at both ends of
  # the path: the timeslice values are rates, and `@scale` is a level the
  # declaration does not carry. See `.demand_annual_totals()`.
  dem_df <- if (length(dems) > 0) do.call(rbind, lapply(dems, function(x) {
    ann <- tryCatch(.demand_annual_totals(x, calendar = cal),
                    error = function(e) NULL)
    tot <- if (!is.null(ann) && NROW(ann)) signif(ann$total[1], 4) else NA
    last <- if (!is.null(ann) && NROW(ann) > 1L)
      signif(ann$total[NROW(ann)], 4) else NA
    yrs <- if (!is.null(ann) && NROW(ann)) {
      if (NROW(ann) > 1L) paste0(ann$year[1], "-", ann$year[NROW(ann)]) else
        as.character(ann$year[1])
    } else ""
    data.frame(name = x@name, commodity = paste(x@commodity, collapse = ", "),
               geoframe = gf_of(x@commodity),
               region = slot_chr(x, "region"), years = yrs,
               total = tot, total_last = last,
               stringsAsFactors = FALSE)
  })) else NULL
  # a model where nothing grows says so by not carrying the column
  if (!is.null(dem_df) && all(is.na(dem_df$total_last))) {
    dem_df$total_last <- NULL
  }

  trd_df <- if (length(trds) > 0) do.call(rbind, lapply(trds, function(x) {
    rt <- tryCatch(x@routes, error = function(e) NULL)
    routes <- if (is.data.frame(rt) && nrow(rt) > 0 &&
                  all(c("src", "dst") %in% names(rt))) {
      paste(paste0(rt$src, " -> ", rt$dst), collapse = "; ")
    } else ""
    data.frame(name = x@name, commodity = paste(x@commodity, collapse = ", "),
               geoframe = gf_of(x@commodity),
               routes = routes, stringsAsFactors = FALSE)
  })) else NULL
  cns_df <- if (length(cns) > 0) data.frame(name = names(cns),
    desc = vapply(cns, function(x)
      tryCatch(x@desc, error = function(e) ""), character(1)),
    stringsAsFactors = FALSE) else NULL

  expimp <- c(exps, imps)
  expimp_df <- if (length(expimp) > 0) do.call(rbind,
    lapply(expimp, function(x) {
      data.frame(name = x@name, class = class(x)[1],
                 commodity = paste(x@commodity, collapse = ", "),
                 geoframe = gf_of(x@commodity),
                 desc = slot_chr(x, "desc"), stringsAsFactors = FALSE)
    })) else NULL

  weather_df <- if (length(weas) > 0) do.call(rbind, lapply(weas, function(x) {
    data.frame(name = x@name, timeframe = slot_chr(x, "timeframe"),
               region = slot_chr(x, "region"), desc = slot_chr(x, "desc"),
               stringsAsFactors = FALSE)
  })) else NULL

  weather_cf_df <- if (want("weather_cf_df") && length(weas) > 0)
    tryCatch(.weather_cf_df(weas), error = function(e) NULL) else NULL

  # one heatmap per factor family (name minus a cluster suffix); a family
  # of one keeps the richer single-object layout
  weather_heatmaps <- if (want("weather_heatmaps") &&
                          length(weas) > 0) tryCatch({
    fam <- split(weas, vapply(weas, function(w) .weather_type_key(w@name),
                              character(1)))
    ps <- list()
    for (ty in names(fam)) {
      p <- if (length(fam[[ty]]) == 1L) {
        tryCatch(.quiet(
          ggplot2::autoplot(fam[[ty]][[1]], calendar = cal)),
          error = function(e) .report_left_add(paste0("weather chart ", ty), e))
      } else {
        tryCatch(.weather_group_heatmap(fam[[ty]], title = ty,
                                        calendar = cal),
                 error = function(e) NULL)
      }
      if (!is.null(p)) ps[[ty]] <- p
    }
    if (length(ps) == 0) NULL else ps
  }, error = function(e) NULL) else NULL

  # The annual view: totals by region over the years, with `@scale` applied,
  # so a demand that grows is visible as a path rather than only as a shape.
  # A demand naming no year and no factor has no annual axis and is skipped.
  demand_area_plots <- if (want("demand_area_plots") &&
                           length(dems) > 0) tryCatch({
    ps <- list()
    for (x in dems) {
      p <- tryCatch(.quiet(
        ggplot2::autoplot(x, style = "area")),
        error = function(e) {
          .report_left_add(paste0("demand annual chart ", x@name), e)
        })
      if (!is.null(p)) ps[[x@name]] <- p
    }
    if (length(ps) == 0) NULL else ps
  }, error = function(e) NULL) else NULL

  demand_heatmaps <- if (want("demand_heatmaps") &&
                         length(dems) > 0) tryCatch({
    ps <- list()
    for (x in dems) {
      p <- tryCatch(.quiet(
        ggplot2::autoplot(x, style = "heatmap", calendar = cal)),
        error = function(e) {
          .report_left_add(paste0("demand chart ", x@name), e)
        })
      if (!is.null(p)) ps[[x@name]] <- p
    }
    if (length(ps) == 0) NULL else ps
  }, error = function(e) NULL) else NULL

  pols <- c(taxes, subs)
  policy_df <- if (length(pols) > 0) do.call(rbind, lapply(pols, function(x) {
    data.frame(name = x@name, class = class(x)[1],
               commodity = slot_chr(x, "comm"), geoframe = gf_of(x@comm),
               desc = slot_chr(x, "desc"),
               stringsAsFactors = FALSE)
  })) else NULL

  windows_plot <- if (want("windows_plot")) tryCatch(
    plot_process_windows(object, horizon = horizon), error = function(e) NULL)
    else NULL

  # -- process groups (user-defined) or a representative sample -------------
  procs <- c(techs, stgs)
  need_groups <- want("proc_groups") || want("windows_group_plot") ||
    want("group_index_df") || want("levcost_group_plots")
  proc_groups <- if (need_groups) tryCatch(
    .report_groups_resolve(object, groups, procs, draw = want("proc_groups")),
    error = function(e) list()) else list()
  grouped <- length(proc_groups) > 0
  sample_procs <- if (!grouped && (want("techs") || want("windows_group_plot")))
    .proc_sample(procs, 12L) else list()
  procs_note <- if (!grouped && length(sample_procs) < length(procs))
    paste0("Sample of ", length(sample_procs), " of ", length(procs),
           " processes; define `misc$report_groups` or `report(groups = )` ",
           "for a curated view.") else NULL
  windows_group_n <- if (grouped) length(proc_groups) else
    length(sample_procs)
  group_index_df <- if (grouped && want("group_index_df"))
    .proc_group_index_df(proc_groups) else NULL

  # -- levelized costs, ex-ante (opt-in: levcost = TRUE) -------------------
  lcp <- .levcost_cmp_params(object, want, isTRUE(levcost),
                             lc_args = lc_dots, cost_unit = cost_unit,
                             groups = if (length(proc_groups) > 0)
                               proc_groups else NULL)
  levcost_df <- lcp$levcost_df
  levcost_cmp_plot <- lcp$levcost_cmp_plot
  levcost_group_plots <- lcp$levcost_group_plots
  # grouped: one row per group; otherwise the sample's own windows
  windows_group_plot <- if (want("windows_group_plot") &&
                            windows_group_n > 0) tryCatch({
    w <- .proc_windows(object, horizon = horizon)
    if (grouped) .plot_windows_grouped(w, proc_groups) else {
      w <- w[w$process %in% vapply(sample_procs, function(p) p@name,
                                   character(1)), , drop = FALSE]
      if (nrow(w) == 0) NULL else .plot_windows_df(w)
    }
  }, error = function(e) NULL) else NULL

  # -- per-process sections (the sample, when no groups) --------------------
  tech_list <- if (!want("techs")) list() else
    lapply(sample_procs, function(p) {
    list(name = p@name,
         desc = tryCatch(p@desc, error = function(e) ""),
         class = class(p)[1],
         draw_file = .report_draw_png(p),
         info_df = .proc_info_df(p))
  })

  list(
    title      = paste0(if (is_model) "Model report: " else
      "Repository report: ", nm),
    model_name = nm, model_desc = desc,
    image_file = .container_logo_file(object),
    logos = logos_r, figure = figure_r,
    config_df  = config_df, discount_df = discount_df,
    horizon_plot = horizon_plot, calendar_plot = calendar_plot,
    calendar_df = calendar_df, year_calendars_df = year_calendars_df,
    year_calendars_plot = year_calendars_plot,
    geoscale_df = geoscale_df,
    counts_df = counts_df,
    comm_df = comm_df, sup_df = sup_df, dem_df = dem_df,
    trd_df = trd_df, expimp_df = expimp_df, weather_df = weather_df,
    weather_cf_df = weather_cf_df, weather_heatmaps = weather_heatmaps,
    demand_area_plots = demand_area_plots,
    demand_heatmaps = demand_heatmaps,
    policy_df = policy_df, cns_df = cns_df,
    windows_plot = windows_plot, techs = tech_list, procs_note = procs_note,
    proc_groups = proc_groups,
    windows_group_plot = windows_group_plot,
    windows_group_n = windows_group_n,
    group_index_df = group_index_df,
    levcost_df = levcost_df, levcost_cmp_plot = levcost_cmp_plot,
    levcost_group_plots = levcost_group_plots,
    geo_map = geo_map, geo_stack = geo_stack,
    geo_full_map = geo_full_map, geo_note = geo_note,
    calendar_full_plot = calendar_full_plot, calendar_note = calendar_note,
    operability_df = diag$df, operability_summary_df = diag$summary,
    diagnostics_note = diag$note, combustion_df = combustion_df)
  }

  tmpl <- template %||% .report_misc_template(object) %||% "model"
  .report_render(tmpl, params_fn, file, format, dots, nm, open = open,
                 class = "model", owner = object, reports_path = reports_path,
                 force = force,
                 engine = if (is_model) "report/model" else "report/repository",
                 key_args = c(.branding_key(logos_r, figure_r),
                              list(report_groups =
                                     .report_groups_key(object, groups),
                                   diagnostics = .report_diag_key(interpolate,
                                                                  scenario))))
}

# Diagnostic tables of the model report: the processes that cannot operate
# (process_operability()) on an interpolated copy of the model -- in memory,
# never saved -- or on a scenario the caller passes. An interpolation that
# stops is reported, not raised: the rest of the report still renders.
.report_diagnostics <- function(object, interpolate = FALSE, scenario = NULL) {
  scen <- scenario
  warn <- character(0)
  if (is.null(scen) && !isFALSE(interpolate)) {
    args <- if (is.list(interpolate)) interpolate else list()
    scen <- tryCatch(withCallingHandlers(
      .quiet(do.call(interpolate_model, c(
        list(object, name = paste0(object@name, "_report_check"),
             ondisk = FALSE), args))),
      warning = function(w) {
        warn <<- c(warn, conditionMessage(w))
        invokeRestart("muffleWarning")
      }),
      error = function(e) e)
  }
  if (is.null(scen)) return(list())
  if (inherits(scen, "error")) {
    return(list(note = paste0("Interpolation stopped: ",
                              conditionMessage(scen))))
  }
  .report_operability(scen, warn)
}

.report_operability <- function(scen, warn = character(0)) {
  op <- tryCatch(process_operability(scen), error = function(e) e)
  if (inherits(op, "error")) {
    return(list(note = paste("The operability check failed:",
                             conditionMessage(op))))
  }
  note <- if (!nrow(op)) "Every declared process can operate." else NULL
  if (length(warn)) {
    note <- c(note, paste0("Interpolation warnings: ",
                           paste(unique(gsub("\\s+", " ", warn)),
                                 collapse = " | ")))
  }
  summary <- if (nrow(op)) {
    sm <- stats::aggregate(process ~ kind + reason, op,
                           function(x) length(unique(x)))
    names(sm)[3] <- "processes"
    sm
  }
  list(df = if (nrow(op)) op, summary = summary,
       note = if (length(note)) paste(note, collapse = "\n\n"))
}

# The currency of the cost tables of a report: the one the process declares, else
# `cost_unit` where that is a currency.
#' @noRd
.report_currency <- function(object, cost_unit = NULL) {
  cur <- tryCatch(.slot_val_report(object@units, "currency", ""),
                  error = function(e) "")
  if (nzchar(cur) || is.null(cost_unit) || grepl("/", cost_unit, fixed = TRUE))
    return(cur)
  cost_unit
}

# The unit of the levelized costs of a report: `cost_unit` where the result is in
# it, "" where the units of the process apply.
#' @noRd
.report_levcost_unit <- function(cost_unit, units, act = "") {
  if (is.null(cost_unit) || !nzchar(cost_unit)) return("")
  if (!is.null(units) && !identical(units$cost_unit, cost_unit)) return("")
  if (grepl("/", cost_unit, fixed = TRUE) || !nzchar(act)) return(cost_unit)
  paste0(cost_unit, "/", act)
}

# Inputs with emission factors and a doubtful combustion (`check_combustion()`);
# NULL when there are none or the check fails.
.report_combustion <- function(x) {
  cb <- tryCatch(check_combustion(x), error = function(e) NULL)
  if (is.null(cb) || !nrow(cb)) return(NULL)
  cb$combustion <- ifelse(is.na(cb$combustion), "not declared",
                          as.character(cb$combustion))
  cb
}

.report_diag_key <- function(interpolate, scenario) {
  if (!is.null(scenario)) return(paste0("scenario:", scenario@name))
  if (isFALSE(interpolate)) return(NULL)
  "interpolate"
}

# The fields of a run record that name the machine, the user or a path.
.REPORT_RUN_PRIVATE <- c("cmdline", "hostname", "user", "pid", "pid_started",
                         "pid_owner")

# LaTeX preamble shared by every report: figures and their captions start at
# the left margin, as the tables do.
#' @noRd
.report_latex_header <- function() {
  f <- tempfile("report_header_", fileext = ".tex")
  writeLines(c(
    "\\usepackage{etoolbox}",
    "\\usepackage{caption}",
    "\\captionsetup[figure]{justification=raggedright,singlelinecheck=false}",
    "\\AtBeginEnvironment{figure}{\\let\\centering\\raggedright}"), f)
  f
}

# The full calendar and the sample of it in use, as two figures and a note.
# `cal_model` is the model's calendar, whose source is the full one when it
# is itself a sample; `cal_used` is the calendar the model or scenario runs
# on, drawn on the grid of the full one.
#' @noRd
.report_calendar_pair <- function(cal_model, cal_used) {
  out <- list(full = NULL, sample = NULL, note = NULL)
  if (is.null(cal_used)) return(out)
  full <- tryCatch(.calendar_source(cal_used), error = function(e) NULL) %||%
    tryCatch(.calendar_source(cal_model), error = function(e) NULL) %||%
    cal_model %||% cal_used
  n <- function(cal) tryCatch(nrow(cal@timetable), error = function(e) NA_integer_)
  same <- identical(full@name, cal_used@name) && identical(n(full), n(cal_used))
  out$full <- tryCatch(ggplot2::autoplot(full), error = function(e) NULL)
  # a calendar used whole is its own sample: one figure, and the note says so
  if (!same) {
    out$sample <- tryCatch(
      ggplot2::autoplot(cal_used, reference = full),
      error = function(e) tryCatch(ggplot2::autoplot(cal_used),
                                   error = function(e) NULL))
  }
  out$note <- if (same) {
    paste0("Calendar ", cal_used@name, ": the full calendar is used, ",
           format(n(full), big.mark = ","), " timeslices.")
  } else {
    yf <- tryCatch(cal_used@year_fraction, error = function(e) NA_real_)
    paste0("Calendar ", cal_used@name, " is a sample of ", full@name, ": ",
           format(n(cal_used), big.mark = ","), " of ",
           format(n(full), big.mark = ","), " timeslices",
           if (is.finite(yf)) paste0(", ", signif(100 * yf, 3), "% of the year"),
           ".")
  }
  out
}

# The geoscale a model was cut from: the one its subset record keeps, or the
# geoscale given.
#' @noRd
.report_geoscale_full <- function(model, gs) {
  rec <- tryCatch(model@misc$subset$geoscale, error = function(e) NULL)
  if (isTRUE(tryCatch(is_geoscale(rec), error = function(e) FALSE))) rec else gs
}

# A geoscale whose geometry column lost its class (a region subset can leave
# a bare list of shapes) with the column restored, so that it can be drawn.
#' @noRd
.report_geoscale_geometry <- function(gs) {
  g <- tryCatch(gs@geometry, error = function(e) NULL)
  if (is.list(g) && length(g) && !inherits(g, "sfc") &&
      all(vapply(g, inherits, logical(1), what = "sfg"))) {
    fixed <- tryCatch({
      gs@geometry <- sf::st_sfc(g)
      gs
    }, error = function(e) NULL)
    if (!is.null(fixed)) return(fixed)
  }
  gs
}

# The full geoscale and the part of it in use, as two maps and a note.
#' @noRd
.report_geoscale_pair <- function(gs_full, gs_used) {
  out <- list(full = NULL, sample = NULL, note = NULL)
  if (is.null(gs_used)) return(out)
  gs_full <- .report_geoscale_geometry(gs_full %||% gs_used)
  gs_used <- .report_geoscale_geometry(gs_used)
  reg <- function(g) tryCatch(
    as.character(geoscales::geoscale_regions(
      g, geoscales::geoscale_geoframes(g, finest = TRUE))),
    error = function(e) character())
  rf <- reg(gs_full)
  ru <- reg(gs_used)
  same <- setequal(rf, ru)
  used <- tryCatch(.gg_membership_map(gs_used), error = function(e) NULL)
  parent <- tryCatch(gs_used@meta$parent_name, error = function(e) NULL)
  cov <- tryCatch(gs_used@meta$coverage, error = function(e) NULL)
  if (!same) {
    # the part in use, and the whole it is taken from
    out$full <- tryCatch(.gg_membership_map(gs_full), error = function(e) NULL)
    out$sample <- used
    out$note <- paste0("Regions in use: ", length(ru), " of ", length(rf), ".")
  } else if (length(parent) == 1L && !is.na(parent) && length(cov)) {
    # a subset whose whole was not kept: the part is all there is to draw
    out$sample <- used
    out$note <- paste0(
      "The regions are a subset of ", parent, " (",
      paste0(signif(100 * cov, 3), "% of ", names(cov), collapse = ", "),
      "); the full geoscale is not stored with this model.")
  } else {
    out$full <- used
    out$note <- paste0("All ", length(rf), " regions of the geoscale are in use.")
  }
  out
}

# The retirement windows of a process for its parameter table: the years over
# which the declared stock is withdrawn, and the years in which new capacity
# reaches the end of its life.
#' @noRd
.proc_retirement_rows <- function(p) {
  rows <- list()
  span <- function(a, b) if (identical(a, b)) as.character(a) else paste(a, "-", b)
  regs <- "(all)"
  sy <- .proc_stock_years(p, regs)
  if (is.finite(sy[[3L]])) {
    rows[["stock retires"]] <- span(sy[[3L]], sy[[2L]])
  } else if (is.finite(sy[[1L]])) {
    rows[["stock retires"]] <- paste0("not within its declared years (",
                                      span(sy[[1L]], sy[[2L]]), ")")
  }
  ol <- .lifespan_resolve(p, "olife")
  st <- .lifespan_resolve(p, "start")
  en <- .lifespan_resolve(p, "end")
  num <- function(d, col, f) {
    v <- suppressWarnings(as.numeric(d[[col]]))
    v <- v[is.finite(v)]
    if (length(v)) f(v) else NA_real_
  }
  b0 <- num(st, "start", min)
  b1 <- num(en, "end", max)
  l0 <- num(ol, "olife", min)
  l1 <- num(ol, "olife", max)
  if (is.finite(b0) && is.finite(l0)) {
    rows[["new capacity retires"]] <- if (is.finite(b1) && is.finite(l1)) {
      span(b0 + l0, b1 + l1)
    } else paste("from", b0 + l0)
  }
  opt <- tryCatch(methods::slot(p, "optimizeRetirement"), error = function(e) NULL)
  if (length(opt) == 1L && !is.na(opt)) {
    rows[["early retirement"]] <- if (isTRUE(opt)) "optimised" else "not allowed"
  }
  rows
}

.report_scenario <- function(scen, template, file, format, dots,
                             open = interactive(), reports_path = NULL,
                             force = FALSE, run = NULL, verify = TRUE,
                             levcost = NULL, cost_unit = NULL,
                             logos = NULL, badges = NULL, groups = NULL,
                             energy_unit = NULL) {
  .scale_check_unit(energy_unit)
  nm <- if (nzchar(scen@name)) scen@name else "scenario"

  # `levcost = TRUE` opt-in claims the levcost() arguments from `...`
  lc_dots <- list()
  if (isTRUE(levcost)) {
    lc_dots <- dots[intersect(names(dots), .report_levcost_params)]
    dots <- dots[setdiff(names(dots), .report_levcost_params)]
  }

  # branding: model logos first, then the scenario's own; badges are the
  # scenario's small property indicators. Resolved eagerly -- they enter
  # the render key so a change re-renders.
  logos_r <- .container_logo_files(scen, override = logos)
  badges_r <- if (!is.null(badges)) .validated_files(badges, "badge") else
    .misc_files(scen, "badges")

  # -- run selection (layout 3) --------------------------------------------
  # `run =` reports a non-active run under runs/<variant>/<solve>/ by
  # switching a LOCAL copy of the scenario; the caller's object and its
  # active run are never touched.
  runs_df <- tryCatch(as.data.frame(scenario_runs(scen)),
                      error = function(e) NULL)
  if (!is.null(run)) {
    if (is.null(runs_df) || !run %in% runs_df$run) {
      stop("report(): unknown run '", run, "'. Available runs: ",
           if (is.null(runs_df) || nrow(runs_df) == 0) "(none)" else
             paste0('"', runs_df$run, '"', collapse = ", "), call. = FALSE)
    }
    active <- runs_df$run[which(runs_df$active)]
    if (!identical(run, active[1] %||% NA_character_)) {
      scen <- .quiet(read_solution(scen, run = run))
    }
  }
  run_id <- if (!is.null(run)) run else {
    a <- tryCatch(runs_df$run[which(runs_df$active)], error = function(e) NULL)
    if (length(a) > 0) a[1] else NA_character_
  }

  # Everything below is deferred: an up-to-date report never builds it.
  # `declared` = the chosen template's param names; a component the template
  # does not declare is never built (maps and levcost are expensive).
  params_fn <- function(declared = NULL) {
  want <- function(p) is.null(declared) || p %in% declared
  geo_ok <- requireNamespace("geoscales", quietly = TRUE) &&
    requireNamespace("sf", quietly = TRUE)
  gd <- function(v) tryCatch(
    as.data.frame(getData(scen, name = v, merge = TRUE, process = FALSE, drop.zeros = FALSE,
                          wyear = "mean")),
    error = function(e) NULL)

  obj    <- gd("vObjective")
  active_row <- if (!is.null(runs_df) && any(runs_df$active))
    runs_df[which(runs_df$active)[1], , drop = FALSE] else NULL
  rr <- function(col) {
    if (!is.null(run) && !is.null(runs_df) && run %in% runs_df$run) {
      v <- runs_df[[col]][runs_df$run == run][1]
    } else if (!is.null(active_row) && col %in% names(active_row)) {
      v <- active_row[[col]][1]
    } else v <- NA
    if (is.null(v) || is.na(v)) "" else as.character(v)
  }
  status_df <- data.frame(
    item  = c("scenario", "model", "run", "variant", "solver",
              "solved (optimal)", "solve started", "duration (s)",
              "objective (total discounted cost)"),
    value = c(nm,
              tryCatch(scen@model@name, error = function(e) ""),
              if (is.na(run_id)) "" else run_id,
              tryCatch(scen@misc$variant %||% "", error = function(e) ""),
              paste0(rr("solver_name"),
                     if (nzchar(rr("lang"))) paste0(" (", rr("lang"), ")")),
              as.character(isTRUE(scen@status$optimal)),
              rr("started"), rr("duration_sec"),
              if (!is.null(obj) && nrow(obj) > 0)
                format(signif(obj$value[1], 6), big.mark = ",") else "n/a"),
    stringsAsFactors = FALSE)
  status_df <- status_df[nzchar(status_df$value), , drop = FALSE]

  # -- run provenance ------------------------------------------------------
  show_full <- .full_paths()
  run_info_df <- if (!is.na(run_id)) tryCatch({
    ri <- scenario_run_info(scen, run_id)
    ri <- ri[!vapply(ri, is.list, logical(1))]
    # where and by whom the run was made stays out of a report to share
    if (!show_full) ri <- ri[setdiff(names(ri), .REPORT_RUN_PRIVATE)]
    data.frame(item = names(ri),
               value = vapply(ri, function(z)
                 paste(format(z), collapse = ", "), character(1)),
               stringsAsFactors = FALSE)
  }, error = function(e) NULL) else NULL

  # -- problem size (input side) -------------------------------------------
  size_df <- if (want("size_df")) tryCatch({
    ms <- .scenario_size(scen)
    data.frame(
      item = c("value parameters", "parameter rows",
               "variables (estimate)", "constraints (estimate)"),
      value = format(c(ms$n_param, ms$param_rows, ms$n_var_est, ms$n_con_est),
                     big.mark = ","),
      stringsAsFactors = FALSE)
  }, error = function(e) NULL) else NULL

  # -- solution checks -----------------------------------------------------
  verify_df <- if (isTRUE(verify) && want("verify_df")) tryCatch({
    vr <- verify_solution(scen)
    do.call(rbind, lapply(names(vr$checks), function(k) {
      ck <- vr$checks[[k]]
      data.frame(check = k, status = as.character(ck$status),
                 rows = ck$n %||% NA_integer_,
                 violations = if (!is.null(ck$violations))
                   nrow(ck$violations) else 0L,
                 note = ck$reason %||% "", stringsAsFactors = FALSE)
    }))
  }, error = function(e) NULL) else NULL

  # -- solver convergence --------------------------------------------------
  convergence <- if (want("convergence")) tryCatch({
    cv_run <- if (is.na(run_id)) NULL else run_id
    .cv_report_parts(check_convergence(
      scen, run = cv_run, source = .cv_report_source(scen, cv_run),
      verbose = FALSE))
  }, error = function(e) NULL) else NULL

  ap <- function(...) .report_pages(function(page)
    tryCatch(ggplot2::autoplot(scen, ..., palette = .report_palette_name(),
                               page = page),
             error = function(e) NULL))
  # top_n pinned explicitly so report output never drifts with the
  # autoplot default; keeps legends readable on large models
  gen_plot    <- if (want("gen_plot")) ap("generation", top_n = 12) else NULL
  cap_plot    <- if (want("cap_plot")) ap("capacity", top_n = 12) else NULL
  newcap_plot <- if (want("newcap_plot")) ap("new_capacity", top_n = 12)
    else NULL
  # dispatch profile over a sub-annual sample when the calendar has one
  # The day is taken from the slices of the year that is drawn (the last
  # milestone): a year on a calendar of its own may not have another year's.
  gen_day_plot <- NULL
  vo <- if (want("gen_day_plot"))
    tryCatch(.mix_fetch(scen, "vTechOut", native = TRUE),
             error = function(e) NULL) else NULL
  if (!is.null(vo) && NROW(vo) && all(c("year", "timeslice") %in% names(vo))) {
    last <- max(vo$year)
    sl <- setdiff(unique(as.character(vo$timeslice[vo$year == last])),
                  "ANNUAL")
    if (length(sl) > 1) {
      # one day: the member of the level above the finest that the first
      # timeslice sits in
      sp <- tryCatch(.slice_parts(scen@settings@calendar),
                     error = function(e) NULL)
      hit <- if (is.null(sp)) integer(0) else which(sp$timeslice %in% sl)
      pref <- if (length(hit)) sp$parent[hit[1]] else sub("_.*$", "", sl[1])
      gen_day_plot <- ap("generation", timeslice = paste0("^", pref, "_"),
                         year = last, top_n = 12)
    }
  }
  # milestones on calendars of their own: one dispatch day per calendar
  gen_day_plots <- if (want("gen_day_plots")) tryCatch(
    .plot_dispatch_panels(scen, top_n = 12,
                          palette = .report_palette_name()),
    error = function(e) NULL)
    else NULL

  energy_balance <- if (want("energy_balance")) tryCatch(
    .energy_balance_report(scen, energy_unit),
    error = function(e) {
      .report_left_add("the energy balance", e)
      NULL
    })

  emis <- if (want("emis_df") || want("emis_total_df")) gd("vEmsFuelTot")
    else NULL
  emis_df <- if (!is.null(emis) && nrow(emis) > 0 && want("emis_df")) {
    ag <- stats::aggregate(value ~ comm + year, emis, sum)
    ag$value <- signif(ag$value, 5); ag
  } else NULL
  emis_total_df <- if (!is.null(emis) && nrow(emis) > 0 &&
                       want("emis_total_df")) tryCatch({
    ag <- stats::aggregate(value ~ comm, emis, sum)
    names(ag)[2] <- "total"
    rbind(ag, data.frame(comm = "TOTAL", total = sum(ag$total)))
  }, error = function(e) NULL) else NULL

  # -- costs, role-driven --------------------------------------------------
  # The variable catalogue (data-raw/variables.yml) declares what each
  # variable IS; every solved variable that is a term of the total cost enters
  # the breakdown by name, so new cost variables appear without touching the
  # report.
  cost_vars <- if (want("cost_df") || want("costs_plot") ||
                   want("cost_total_df")) .system_cost_vars(scen) else character()
  cost_df <- NULL
  if (length(cost_vars) > 0) {
    parts <- lapply(cost_vars, function(v) {
      d <- gd(v)
      if (is.null(d) || nrow(d) == 0 || !"value" %in% names(d)) return(NULL)
      ag <- if ("year" %in% names(d)) stats::aggregate(value ~ year, d, sum)
        else data.frame(year = NA_integer_, value = sum(d$value, na.rm = TRUE))
      if (all(ag$value == 0)) return(NULL)
      cbind(data.frame(variable = v, stringsAsFactors = FALSE), ag)
    })
    parts <- Filter(Negate(is.null), parts)
    if (length(parts) > 0) {
      cost_df <- do.call(rbind, parts)
      cost_df$value <- signif(cost_df$value, 5)
    }
  }
  # fall back to the yearly total when no per-component variable was solved
  if (is.null(cost_df) && (want("cost_df") || want("cost_total_df"))) {
    cost <- gd("vTotalCost")
    cost_df <- if (!is.null(cost) && nrow(cost) > 0) {
      ag <- stats::aggregate(value ~ year, cost, sum)
      cbind(data.frame(variable = "vTotalCost", stringsAsFactors = FALSE),
            data.frame(year = ag$year, value = signif(ag$value, 6)))
    } else NULL
  }
  costs_plot <- if (!is.null(cost_df) &&
                    length(unique(cost_df$variable)) > 1 &&
                    !all(is.na(cost_df$year))) {
    tryCatch(
      ggplot2::ggplot(cost_df,
                      ggplot2::aes(.data$year, .data$value,
                                   fill = .data$variable)) +
        ggplot2::geom_col() +
        ggplot2::labs(x = NULL, y = "cost", fill = NULL) +
        theme_energyRt(),
      error = function(e) NULL)
  } else NULL
  cost_total_df <- if (!is.null(cost_df) && want("cost_total_df")) tryCatch({
    ag <- stats::aggregate(value ~ variable, cost_df, sum)
    names(ag)[2] <- "total"
    rbind(ag, data.frame(variable = "TOTAL", total = sum(ag$total)))
  }, error = function(e) NULL) else NULL

  # -- variants ------------------------------------------------------------
  variants_df <- if (want("variants_df")) tryCatch({
    tv <- getVariants(scen)
    if (!is.null(tv) && nrow(tv) > 0) {
      agg_by <- intersect(c("class", "base"), names(tv))
      if (length(agg_by) > 0) {
        ag <- stats::aggregate(list(variants = seq_len(nrow(tv))),
                               by = tv[agg_by], FUN = length)
        utils::head(ag[order(-ag$variants), , drop = FALSE], 25L)
      } else NULL
    } else NULL
  }, error = function(e) NULL) else NULL

  # -- levelized costs, ex-post (opt-in: levcost = TRUE) -------------------
  lc_groups <- if (isTRUE(levcost) && want("levcost_group_plots")) tryCatch(
    .report_groups_resolve(
      scen, groups,
      lapply(.levcost_processes(scen), `[[`, "object"), draw = FALSE),
    error = function(e) list()) else list()
  lcp <- .levcost_cmp_params(scen, want, isTRUE(levcost),
                             lc_args = lc_dots, cost_unit = cost_unit,
                             groups = lc_groups)
  levcost_df <- lcp$levcost_df
  levcost_cmp_plot <- lcp$levcost_cmp_plot
  levcost_group_plots <- lcp$levcost_group_plots

  # -- multiple runs: objective chart + comparison pointer -----------------
  runs_plot <- runs_note <- NULL
  if (!is.null(runs_df) && nrow(runs_df) > 1) {
    if (want("runs_plot")) {
      runs_plot <- tryCatch({
        rd <- runs_df[!is.na(runs_df$objective), , drop = FALSE]
        ggplot2::ggplot(rd, ggplot2::aes(.data$objective, .data$run,
                                         fill = .data$active)) +
          ggplot2::geom_col(show.legend = FALSE) +
          ggplot2::labs(x = "objective", y = NULL,
                        title = "Recorded runs") +
          theme_energyRt()
      }, error = function(e) NULL)
    }
    if (want("runs_note")) {
      runs_note <- paste0(
        "Compare runs side by side with compare_scenarios(scen, runs = c(",
        paste0('"', runs_df$run, '"', collapse = ", "), ")).")
    }
  }

  # -- time structure: calendars + horizon ---------------------------------
  calendar_plot <- calendar_model_plot <- calendar_note <- NULL
  if (want("calendar_plot") || want("calendar_model_plot")) {
    scen_cal <- tryCatch(scen@settings@calendar, error = function(e) NULL)
    mod_cal <- tryCatch(scen@model@config@calendar, error = function(e) NULL)
    cc <- .report_calendar_pair(mod_cal %||% scen_cal, scen_cal %||% mod_cal)
    calendar_model_plot <- cc$full
    calendar_plot <- cc$sample
    calendar_note <- cc$note
  }
  horizon_plot <- if (want("horizon_plot")) tryCatch(
    ggplot2::autoplot(scen@settings@horizon), error = function(e) NULL)
    else NULL
  horizon_df <- if (want("horizon_df")) tryCatch({
    as.data.frame(scen@settings@horizon@intervals)
  }, error = function(e) NULL) else NULL
  # the solve-time settings answer this, so a scenario that re-sampled the
  # calendar per year reports its own split rather than the model's
  year_calendars_df <- if (want("year_calendars_df")) tryCatch(
    .year_calendars_df(scen), error = function(e) NULL) else NULL
  year_calendars_plot <- if (want("year_calendars_plot")) tryCatch(
    gg_year_calendars(scen), error = function(e) NULL) else NULL

  # -- geography: geoscale map + layered stack -----------------------------
  geo_map <- geo_stack <- geo_note <- geo_full_map <- NULL
  if (geo_ok && (want("geo_map") || want("geo_stack") || want("geo_note") ||
                   want("geo_full_map"))) {
    gs <- tryCatch(getGeoscale(scen), error = function(e) NULL)
    if (!is.null(gs)) {
      if (want("geo_map") || want("geo_full_map")) {
        gm <- tryCatch(getGeoscale(scen@model), error = function(e) NULL)
        gg <- .report_geoscale_pair(
          .report_geoscale_full(scen@model, gm %||% gs), gs)
        geo_full_map <- gg$full
        geo_map <- gg$sample
      }
      if (want("geo_stack")) {
        nfr <- tryCatch(length(geoscales::geoscale_geoframes(gs)),
                        error = function(e) 1L)
        if (nfr > 1) {
          geo_stack <- tryCatch(
            geoscales::gg_geoscale(gs, type = "stack", view = "cabinet",
                                   direction = "down"),
            error = function(e) NULL)
        }
      }
      if (want("geo_note")) {
        geo_note <- tryCatch({
          mode <- .spatial_sample_mode(gs, scen@settings)
          paste0("geoframes: ",
                 paste(geoscales::geoscale_geoframes(gs), collapse = " > "),
                 "; spatial sample: ", mode,
                 if (exists("gg", inherits = FALSE) && !is.null(gg$note))
                   paste0(". ", gg$note))
        }, error = function(e) NULL)
      }
    }
  }

  # -- result maps ---------------------------------------------------------
  newcap_map <- if (want("newcap_map") && geo_ok) tryCatch(
    gg_map(scen, name = "vTechNewCap", facet = "year"),
    error = function(e) NULL) else NULL
  ret_map <- if (want("ret_map") && geo_ok) tryCatch({
    d <- gd("vTechRetiredStock")
    if (!is.null(d) && nrow(d) > 0 && any(d$value != 0)) {
      gg_map(scen, name = "vTechRetiredStock", facet = "year")
    } else NULL
  }, error = function(e) NULL) else NULL

  # -- retirement / inputs-outputs bars ------------------------------------
  ret_bars <- if (want("ret_bars")) tryCatch({
    parts <- Filter(Negate(is.null), list(
      tech = gd("vTechRetiredStock"),
      storage = gd("vStorageStgRetiredStock")))
    parts <- lapply(names(parts), function(k) {
      d <- parts[[k]]
      if (is.null(d) || nrow(d) == 0 || !"year" %in% names(d)) return(NULL)
      ag <- stats::aggregate(value ~ year, d, sum)
      ag$class <- k
      ag
    })
    parts <- Filter(function(d) !is.null(d) && any(d$value != 0), parts)
    if (length(parts) == 0) NULL else {
      rb <- do.call(rbind, parts)
      ggplot2::ggplot(rb, ggplot2::aes(factor(.data$year), .data$value,
                                       fill = .data$class)) +
        ggplot2::geom_col() +
        ggplot2::labs(x = NULL, y = "retired capacity", fill = NULL,
                      title = "Retirements by year") +
        theme_energyRt()
    }
  }, error = function(e) NULL) else NULL

  io_bars <- if (want("io_bars")) tryCatch({
    inp <- gd("vTechInp")
    out <- gd("vTechOut")
    parts <- list()
    if (!is.null(inp) && nrow(inp) > 0) {
      a <- stats::aggregate(value ~ comm + year, inp, sum)
      a$value <- -a$value
      parts$inp <- a
    }
    if (!is.null(out) && nrow(out) > 0) {
      parts$out <- stats::aggregate(value ~ comm + year, out, sum)
    }
    if (length(parts) == 0) NULL else {
      io <- do.call(rbind, parts)
      ggplot2::ggplot(io, ggplot2::aes(factor(.data$year), .data$value,
                                       fill = .data$comm)) +
        ggplot2::geom_col() +
        ggplot2::geom_hline(yintercept = 0, linewidth = 0.3) +
        ggplot2::labs(x = NULL, y = "inputs (-) / outputs (+)", fill = NULL,
                      title = "Process inputs and outputs") +
        theme_energyRt()
    }
  }, error = function(e) NULL) else NULL

  diag <- if (want("operability_df") || want("diagnostics_note"))
    .report_operability(scen) else list()
  combustion_df <- if (want("combustion_df")) .report_combustion(scen)

  desc <- tryCatch(scen@desc, error = function(e) "")
  if (is.null(desc) || length(desc) == 0) desc <- ""
  # Without a solution the result sections are empty; say so where the report
  # opens, ahead of a status table that only reads "solved: FALSE".
  if (!identical(tryCatch(scen@modOut@stage, error = function(e) NA_character_),
                 "solved")) {
    .say("report(): scenario '", nm, "' has no solution; the report covers ",
         "its inputs only.")
    desc <- paste0(
      "**This scenario has no solution.** The report describes the ",
      "interpolated model: its size, structure and the processes that cannot ",
      "operate. The result sections are empty.",
      if (nzchar(desc[1])) paste0("\n\n", desc[1]) else "")
  }
  list(
    title = paste0("Scenario report: ", nm),
    scen_name = nm, scen_desc = desc,
    image_file = .container_logo_file(scen),
    logos = logos_r, badges = badges_r,
    status_df = status_df, runs_df = runs_df, run_info_df = run_info_df,
    runs_plot = runs_plot, runs_note = runs_note,
    size_df = size_df, verify_df = verify_df, convergence = convergence,
    calendar_plot = calendar_plot,
    calendar_model_plot = calendar_model_plot,
    horizon_plot = horizon_plot, horizon_df = horizon_df,
    year_calendars_df = year_calendars_df,
    year_calendars_plot = year_calendars_plot,
    geo_map = geo_map, geo_stack = geo_stack, geo_note = geo_note,
    geo_full_map = geo_full_map, calendar_note = calendar_note,
    newcap_map = newcap_map, ret_map = ret_map,
    gen_plot = gen_plot, gen_day_plot = gen_day_plot,
    gen_day_plots = gen_day_plots,
    cap_plot = cap_plot, newcap_plot = newcap_plot,
    ret_bars = ret_bars, io_bars = io_bars,
    energy_balance = energy_balance,
    emis_df = emis_df, emis_total_df = emis_total_df,
    cost_df = cost_df, cost_total_df = cost_total_df,
    costs_plot = costs_plot,
    variants_df = variants_df, levcost_df = levcost_df,
    levcost_cmp_plot = levcost_cmp_plot,
    levcost_group_plots = levcost_group_plots,
    operability_df = diag$df, operability_summary_df = diag$summary,
    diagnostics_note = diag$note, combustion_df = combustion_df)
  }

  tmpl <- template %||% .report_misc_template(scen) %||% "scenario"
  .report_render(tmpl, params_fn, file, format, dots, nm, open = open,
                 class = "scenario", owner = scen, reports_path = reports_path,
                 force = force, engine = "report/scenario",
                 key_args = c(.branding_key(logos_r, badges_r),
                              list(report_groups =
                                     .report_groups_key(scen, groups),
                                   energy_unit = energy_unit,
                                   full_paths = .full_paths()),
                              .cv_key(scen, if (is.na(run_id)) NULL else run_id)))
}

#' @rdname report
#' @export
setMethod("report", "repository",
  function(object, template = NULL, image_file = NULL, file = NULL,
           format = "html", levcost = NULL, cost_unit = NULL,
           open = interactive(), reports_path = NULL, force = FALSE,
           logos = NULL, figure = NULL, groups = NULL, ...) {
    dots <- list(...); name <- dots[["name"]]; dots[["name"]] <- NULL
    if (is.null(name)) {
      return(.report_model(object, template, file, format, dots, open = open,
                           reports_path = reports_path, force = force,
                           logos = logos, figure = figure,
                           levcost = levcost, cost_unit = cost_unit,
                           groups = groups))
    }
    .report_container(object, object, object, template, image_file, file, format,
                      levcost, cost_unit, name, dots, open = open,
                      reports_path = reports_path, force = force)
  })

#' @rdname report
#' @export
setMethod("report", "model",
  function(object, template = NULL, image_file = NULL, file = NULL,
           format = "html", levcost = NULL, cost_unit = NULL,
           open = interactive(), reports_path = NULL, force = FALSE,
           logos = NULL, figure = NULL, groups = NULL,
           interpolate = FALSE, scenario = NULL, ...) {
    dots <- list(...); name <- dots[["name"]]; dots[["name"]] <- NULL
    if (is.null(name)) {
      return(.report_model(object, template, file, format, dots, open = open,
                           reports_path = reports_path, force = force,
                           logos = logos, figure = figure,
                           levcost = levcost, cost_unit = cost_unit,
                           groups = groups, interpolate = interpolate,
                           scenario = scenario))
    }
    .report_container(object, object, object, template, image_file, file, format,
                      levcost, cost_unit, name, dots, open = open,
                      reports_path = reports_path, force = force)
  })

#' @rdname report
#' @export
setMethod("report", "scenario",
  function(object, template = NULL, image_file = NULL, file = NULL,
           format = "html", levcost = NULL, cost_unit = NULL,
           open = interactive(), reports_path = NULL, force = FALSE,
           run = NULL, verify = TRUE, logos = NULL, badges = NULL,
           groups = NULL, full_paths = NULL, energy_unit = NULL, ...) {
    .full_paths_set(full_paths)
    dots <- list(...); name <- dots[["name"]]; dots[["name"]] <- NULL
    if (is.null(name)) {
      return(.report_scenario(object, template, file, format, dots, open = open,
                              reports_path = reports_path, force = force,
                              run = run, verify = verify, levcost = levcost,
                              cost_unit = cost_unit,
                              logos = logos, badges = badges,
                              groups = groups, energy_unit = energy_unit))
    }
    .report_container(object, object@model, object, template, image_file, file,
                      format, levcost, cost_unit, name, dots, open = open,
                      reports_path = reports_path, force = force)
  })

# ── format wrappers ────────────────────────────────────────────────────────────

#' Generate a PDF report for an energyRt object
#'
#' Thin wrapper around \code{\link{report}} that fixes \code{format = "pdf"}.
#'
#' @inheritParams report
#' @return Path to the generated \code{.pdf} file (invisibly).
#' @examples
#' \dontrun{
#' open_project(tempdir())
#'
#' # needs a LaTeX installation
#' report_pdf(getObject(topia$modules$electricity$repo, name = "ECOA", drop = TRUE))
#' }
#' @export
setGeneric("report_pdf", function(object, ...) standardGeneric("report_pdf"))

#' @rdname report_pdf
#' @export
setMethod("report_pdf", "ANY", function(object, ...) {
  report(object, ..., format = "pdf")
})

#' Generate an HTML report for an energyRt object
#'
#' Thin wrapper around \code{\link{report}} that fixes \code{format = "html"}.
#' Produces a portable single-file \code{.html} document with embedded assets.
#'
#' @inheritParams report
#' @return Path to the generated \code{.html} file (invisibly).
#' @examples
#' \dontrun{
#' open_project(tempdir())
#' tech <- getObject(topia$modules$electricity$repo, name = "ECOA", drop = TRUE)
#'
#' # a portable single-file page under the project's reports/
#' report_html(tech)
#'
#' # a scenario's report covers results, where an object's covers assumptions
#' topia_elc <- topia$modules$electricity
#' mod  <- newModel("TOPIA", data = topia_elc$repo,
#'                  calendar = topia$modules$calendars$d365_h24_1dps,
#'                  region = topia_elc$regions,
#'                  horizon = topia$modules$horizons$BY2025_50_by10)
#' mod <- setGeoscale(mod, topia_elc$geoscale)
#' scen <- solve_model(mod, name = "REF", solver = solver_options$glpk)
#' report_html(scen)
#' }
#' @export
setGeneric("report_html", function(object, ...) standardGeneric("report_html"))

#' @rdname report_html
#' @export
setMethod("report_html", "ANY", function(object, ...) {
  report(object, ..., format = "html")
})

#' Generate a LaTeX report for an energyRt object
#'
#' Thin wrapper around \code{\link{report}} that fixes \code{format = "tex"}.
#' Produces a standalone \code{.tex} file without compiling to PDF.
#'
#' @inheritParams report
#' @return Path to the generated \code{.tex} file (invisibly).
#' @examples
#' \dontrun{
#' open_project(tempdir())
#'
#' # the LaTeX source, for inclusion in a larger document
#' report_tex(getObject(topia$modules$electricity$repo, name = "ECOA", drop = TRUE))
#' }
#' @export
setGeneric("report_tex", function(object, ...) standardGeneric("report_tex"))

#' @rdname report_tex
#' @export
setMethod("report_tex", "ANY", function(object, ...) {
  report(object, ..., format = "tex")
})

#' Generate a Word report for an energyRt object
#'
#' Thin wrapper around \code{\link{report}} that fixes \code{format = "docx"}.
#'
#' @inheritParams report
#' @return Path to the generated \code{.docx} file (invisibly).
#' @examples
#' \dontrun{
#' open_project(tempdir())
#'
#' report_docx(getObject(topia$modules$electricity$repo, name = "ECOA", drop = TRUE))
#' }
#' @export
setGeneric("report_docx", function(object, ...) standardGeneric("report_docx"))

#' @rdname report_docx
#' @export
setMethod("report_docx", "ANY", function(object, ...) {
  report(object, ..., format = "docx")
})

# Split leftover ... into template params vs rmarkdown::render() args;
# anything else is dropped with a warning rather than crashing deep inside
# render() ("unused arguments") — old scripts may carry arguments from
# retired templates (e.g. img_height / n_columns).
#' @noRd
.report_sort_dots <- function(dots, tmpl) {
  if (length(dots) == 0) return(list(params = list(), render = list()))
  tmpl_params <- tryCatch(
    names(rmarkdown::yaml_front_matter(tmpl)$params),
    error = function(e) character())
  is_param  <- names(dots) %in% tmpl_params
  is_render <- !is_param &
    names(dots) %in% names(formals(rmarkdown::render))
  bad <- names(dots)[!is_param & !is_render]
  if (length(bad) > 0) {
    warning("report(): ignoring unknown argument(s): ",
            paste(bad, collapse = ", "),
            " (not template params or rmarkdown::render() arguments)",
            call. = FALSE)
  }
  list(params = dots[is_param], render = dots[is_render])
}

# ── template finder ────────────────────────────────────────────────────────────

# The shipped templates directory: installed package path, with a dev-mode
# fallback to inst/templates.
#' @noRd
.report_templates_dir <- function() {
  tdir <- suppressWarnings(tryCatch(
    system.file("templates", package = "energyRt"), error = function(e) ""))
  if (nzchar(tdir) && dir.exists(tdir)) return(tdir)
  this_dir <- tryCatch(dirname(normalizePath(sys.frame(0)$ofile)),
                       error = function(e) ".")
  for (p in c(file.path(this_dir, "..", "inst", "templates"),
              file.path("inst", "templates"))) {
    p2 <- tryCatch(normalizePath(p, mustWork = TRUE), error = function(e) NULL)
    if (!is.null(p2) && dir.exists(p2)) return(p2)
  }
  NULL
}

#' Locate a report Rmd template by name
#' @param name Character template name (e.g. \code{"generic"}).
#' @param class Optional class scope: with \code{class = "model"},
#'   \code{name = "summary"} resolves \code{report_model_summary.Rmd} first,
#'   then falls back to the unscoped \code{report_summary.Rmd}.
#' @return Absolute path to the \code{.Rmd} file.
#' @noRd
.find_report_template <- function(name, class = NULL) {
  fnames <- paste0("report_", name, ".Rmd")
  if (!is.null(class) && !identical(class, name)) {
    fnames <- c(paste0("report_", class, "_", name, ".Rmd"), fnames)
  }
  tdir <- .report_templates_dir()
  if (!is.null(tdir)) {
    for (fname in fnames) {
      p <- file.path(tdir, fname)
      if (file.exists(p)) return(normalizePath(p, mustWork = TRUE))
    }
  }
  # list what actually ships rather than a hardcoded (stale) set
  avail <- if (is.null(tdir)) character() else
    sub("^report_(.*)[.]Rmd$", "\\1",
        list.files(tdir, pattern = "^report_.*[.]Rmd$"))
  stop("Report template '", fnames[length(fnames)], "' not found.\n",
       "Expected location: inst/templates/", fnames[length(fnames)], "\n",
       "Available built-in templates: ",
       paste0('"', avail, '"', collapse = ", "))
}

#' List the available report templates
#'
#' Scans the shipped templates directory (`inst/templates/` of the installed
#' package) and returns one row per template. The `class` column says which
#' object class a template is designed for; it is read from the optional
#' `report-class:` field of the template's YAML front matter, falling back to
#' inference from the file name. Use the `name` as the `template =` argument
#' of [report()]; a template designed for another class can still be forced by
#' passing its file path.
#'
#' @param class Optional filter: return only templates whose `class` matches
#'   (e.g. `"model"`, `"scenario"`, `"process"`).
#' @return A data.frame with columns `name`, `class`, `title`, `path`.
#' @examples
#' report_templates()[, c("name", "class", "title")]
#' @export
report_templates <- function(class = NULL) {
  tdir <- .report_templates_dir()
  files <- if (is.null(tdir)) character() else
    list.files(tdir, pattern = "^report_.*[.]Rmd$", full.names = TRUE)
  known <- c("model", "scenario", "repository", "process",
             "technology", "storage", .REPORT_ELEMENT_CLASSES)
  rows <- lapply(files, function(f) {
    base <- sub("^report_(.*)[.]Rmd$", "\\1", basename(f))
    fm <- tryCatch(rmarkdown::yaml_front_matter(f), error = function(e) list())
    cls <- fm[["report-class"]]
    if (is.null(cls)) {
      # infer from the file name: report_<class>_<name>.Rmd or a bare name
      tok <- strsplit(base, "_", fixed = TRUE)[[1]]
      cls <- if (tok[1] %in% known) tok[1] else NA_character_
    }
    name <- base
    if (!is.na(cls) && startsWith(base, paste0(cls, "_"))) {
      name <- substr(base, nchar(cls) + 2L, nchar(base))
    }
    ttl <- fm[["title"]]
    if (!is.null(ttl) && grepl("`r ", ttl, fixed = TRUE)) {
      ttl <- fm[["params"]][["title"]]      # inline-R title: use its default
    }
    data.frame(name = name, class = as.character(cls),
               title = ttl %||% NA_character_,
               path = f, stringsAsFactors = FALSE)
  })
  out <- if (length(rows) == 0) {
    data.frame(name = character(), class = character(), title = character(),
               path = character(), stringsAsFactors = FALSE)
  } else {
    do.call(rbind, rows)
  }
  if (!is.null(class)) out <- out[!is.na(out$class) & out$class %in% class, ,
                                  drop = FALSE]
  rownames(out) <- NULL
  out
}

# ── params extractor ───────────────────────────────────────────────────────────

#' Build the params list passed to rmarkdown::render (generic technology)
#' @noRd
.tech_report_params_generic <- function(object, image_file = NULL,
                                        draw_file = NULL) {
  name    <- if (nzchar(object@name)) object@name else "(unnamed)"
  desc    <- if (nzchar(object@desc)) object@desc else ""
  cap2act <- object@cap2act

  units_cap   <- .slot_val_report(object@units, "capacity", "")
  units_act   <- .slot_val_report(object@units, "activity", "")
  units_costs <- .slot_val_report(object@units, "currency", "")

  # Key-parameter scalars are only honest when the value is unambiguous; a
  # vintaged technology carries per-vintage windows/lives, which belong in
  # the vintages TABLE, not in a scalar that silently shows the first row.
  .ls1 <- function(col) {
    d <- .lifespan_resolve(object, col)
    v <- unique(d[[col]])           # NA kept: an open window IS a value
    if (length(v) == 1 && !is.na(v)) v else NA_integer_
  }
  olife_val <- .ls1("olife")
  start_val <- .ls1("start")
  end_val   <- .ls1("end")

  vintage_df <- .report_drop_empty_cols(as.data.frame(object@vintage))

  # with several vintages the resolver only sees the non-NA rows, so a lone
  # closed window would masquerade as THE window -- the vintages table owns
  # this detail, the scalars stay blank
  multi_vin <- !is.null(vintage_df) && "vintage" %in% names(vintage_df) &&
    length(unique(vintage_df$vintage[!is.na(vintage_df$vintage)])) > 1
  if (multi_vin) {
    olife_val <- NA_integer_
    start_val <- NA_integer_
    end_val   <- NA_integer_
  }

  cap_df <- object@capacity
  if (nrow(cap_df) > 0) {
    value_cols <- setdiff(names(cap_df), c("region", "year"))
    keep <- rowSums(!is.na(cap_df[, value_cols, drop = FALSE])) > 0
    cap_df <- cap_df[keep, , drop = FALSE]
  }
  cap_df <- .report_drop_empty_cols(cap_df)
  stock_val <- if (!is.null(cap_df) && "stock" %in% names(cap_df)) {
    v <- cap_df$stock[!is.na(cap_df$stock)]; if (length(v) > 0) v[1] else NA_real_
  } else NA_real_

  input_df  <- .report_drop_empty_cols(object@input)
  output_df <- .report_drop_empty_cols(object@output)

  ceff_df <- if (nrow(object@ceff) > 0) {
    preferred_cols <- c("comm", "vintage", "cluster", "cinp2use", "use2cact",
                        "cact2cout", "cinp2ginp", "grp.share.lo", "grp.share.up",
                        "grp.share.fx")
    cc  <- intersect(preferred_cols, names(object@ceff))
    .report_drop_empty_cols(object@ceff[, cc, drop = FALSE])
  } else NULL

  invcost_df <- .clean_cost_df_report(object@invcost, "invcost")
  fixom_df   <- .clean_cost_df_report(object@fixom,   "fixom")
  varom_df   <- .clean_cost_df_report(object@varom,   "varom")

  list(
    name        = name,
    desc        = desc,
    cap2act     = cap2act,
    units_cap   = units_cap,
    units_act   = units_act,
    units_costs = units_costs,
    olife       = olife_val,
    stock       = stock_val,
    start       = start_val,
    end         = end_val,
    vintage_df  = vintage_df,
    cap_df      = cap_df,
    input_df    = input_df,
    output_df   = output_df,
    ceff_df     = ceff_df,
    invcost_df  = invcost_df,
    fixom_df    = fixom_df,
    varom_df    = varom_df,
    image_file  = image_file,
    draw_file   = draw_file
  )
}

#' Build the params list passed to rmarkdown::render (generic storage)
#' Fills the same contract as `.tech_report_params_generic()` plus the
#' storage-only optional params of the generic template (reservoir_df,
#' seff_df, duration_df, storage_cost_df); the technology-only params
#' stay NULL/NA so their sections are skipped.
#' @noRd
.storage_report_params_generic <- function(object, image_file = NULL,
                                           draw_file = NULL) {
  name <- if (nzchar(object@name)) object@name else "(unnamed)"
  desc <- if (nzchar(object@desc)) object@desc else ""

  # `@units` names the capacity and activity units; the role slots declare
  # comm/cap2act and, in objects saved before, the unit
  role1 <- function(df, col) {
    if (is.data.frame(df) && col %in% names(df) && nrow(df) > 0) {
      v <- df[[col]][!is.na(df[[col]])]
      if (length(v) > 0) v[1] else NA
    } else NA
  }
  cap2act <- suppressWarnings(as.numeric(role1(object@output, "cap2act")))
  units_cap <- as.character(.slot_val_report(object@units, "capacity", ""))
  if (is.na(units_cap)) units_cap <- ""
  units_act <- .slot_val_report(object@units, "activity", NA)
  if (is.na(units_act) || !nzchar(units_act)) units_act <- role1(object@output, "unit")
  if (is.na(units_act)) units_act <- ""

  .ls1 <- function(col) {
    d <- .lifespan_resolve(object, col)
    v <- unique(d[[col]])
    if (length(v) == 1 && !is.na(v)) v else NA_integer_
  }
  olife_val <- .ls1("olife")
  start_val <- .ls1("start")
  end_val   <- .ls1("end")
  vintage_df <- .report_drop_empty_cols(as.data.frame(object@vintage))
  multi_vin <- !is.null(vintage_df) && "vintage" %in% names(vintage_df) &&
    length(unique(vintage_df$vintage[!is.na(vintage_df$vintage)])) > 1
  if (multi_vin) {
    olife_val <- NA_integer_
    start_val <- NA_integer_
    end_val   <- NA_integer_
  }

  # costs: fold the part prefixes into tidy rows the template appends to
  # its cost table ("Investment cost (stg)" etc.)
  part_label <- c(stg = "stg", inp = "inp", out = "out")
  tidy_part_costs <- function(df, cols, label) {
    if (!is.data.frame(df) || nrow(df) == 0) return(NULL)
    rows <- list()
    for (cc in intersect(cols, names(df))) {
      v <- suppressWarnings(as.numeric(df[[cc]]))
      if (!any(is.finite(v))) next
      part <- sub("^(stg|inp|out)\\..*$", "\\1", cc)
      part <- if (part %in% names(part_label)) part_label[[part]] else cc
      rows[[length(rows) + 1L]] <- data.frame(
        cost = paste0(label, " (", part, ")"),
        vintage = if ("vintage" %in% names(df)) df$vintage else NA,
        cluster = if ("cluster" %in% names(df)) df$cluster else NA,
        region  = if ("region" %in% names(df)) df$region else NA,
        year    = if ("year" %in% names(df)) df$year else NA,
        value   = v,
        stringsAsFactors = FALSE
      )
    }
    if (length(rows) == 0) return(NULL)
    do.call(rbind, rows)
  }
  storage_cost_df <- do.call(rbind, Filter(Negate(is.null), list(
    tidy_part_costs(object@invcost,
                    c("stg.invcost", "inp.invcost", "out.invcost"),
                    "Investment cost"),
    tidy_part_costs(object@fixom,
                    c("stg.fixom", "inp.fixom", "out.fixom"),
                    "Fixed O&M"),
    tidy_part_costs(object@varom,
                    c("stg.varom", "inp.varom", "out.varom"),
                    "Variable O&M")
  )))
  if (!is.null(storage_cost_df)) {
    storage_cost_df <- storage_cost_df[!is.na(storage_cost_df$value), ,
                                       drop = FALSE]
    if (nrow(storage_cost_df) == 0) storage_cost_df <- NULL
  }

  seff_df <- if (nrow(object@seff) > 0) {
    cc <- intersect(c("vintage", "cluster", "region", "year", "timeslice",
                      "stg.eff", "inp.eff", "out.eff"), names(object@seff))
    .report_drop_empty_cols(object@seff[, cc, drop = FALSE])
  } else NULL

  duration_df <- .report_drop_empty_cols(as.data.frame(object@duration))

  cap_df <- .report_drop_empty_cols(as.data.frame(object@capacity))

  list(
    name        = name,
    desc        = desc,
    cap2act     = if (is.finite(cap2act)) cap2act else NA_real_,
    units_cap   = units_cap,
    units_act   = as.character(units_act),
    units_costs = "",
    olife       = olife_val,
    stock       = NA_real_,
    start       = start_val,
    end         = end_val,
    vintage_df  = vintage_df,
    cap_df      = cap_df,
    input_df    = .report_drop_empty_cols(as.data.frame(object@input)),
    output_df   = .report_drop_empty_cols(as.data.frame(object@output)),
    reservoir_df = .report_drop_empty_cols(as.data.frame(object@storage)),
    ceff_df     = NULL,
    seff_df     = seff_df,
    duration_df = duration_df,
    invcost_df  = NULL,
    fixom_df    = NULL,
    varom_df    = NULL,
    storage_cost_df = storage_cost_df,
    image_file  = image_file,
    draw_file   = draw_file
  )
}

# ── small helpers ──────────────────────────────────────────────────────────────

#' Extract a single value from a slot that may be a data.frame or list
#' @noRd
.slot_val_report <- function(x, col, default = NA) {
  # `currency` was `costs` up to 0.91; an object serialized then still carries
  # the old column, which no constructor passes through the renamer
  if (identical(col, "currency")) col <- c("currency", "costs")
  for (cc in col) {
    if (is.data.frame(x) && cc %in% names(x) && nrow(x) > 0) return(x[[cc]][1])
    if (is.list(x) && cc %in% names(x) && length(x[[cc]]) > 0) return(x[[cc]][1])
  }
  default
}

#' Drop all-NA / all-empty-string columns, then all-NA rows; NULL when nothing
#' remains. The one pruning rule every report table goes through, so no
#' template ever prints a column of NA.
#' @noRd
.report_drop_empty_cols <- function(df) {
  if (is.null(df) || !is.data.frame(df) || nrow(df) == 0) return(NULL)
  keep <- vapply(df, function(x) {
    if (is.character(x)) any(!is.na(x) & nzchar(x)) else any(!is.na(x))
  }, logical(1))
  df <- df[, keep, drop = FALSE]
  if (ncol(df) == 0) return(NULL)
  df <- df[rowSums(!is.na(df)) > 0, , drop = FALSE]
  if (nrow(df) == 0) NULL else df
}

#' Keep only relevant columns from a cost data.frame, dropping all-NA rows.
#' `vintage`/`cluster` are KEPT: collapsing them silently replaced a
#' per-vintage invcost table with its first row.
#' @noRd
.clean_cost_df_report <- function(df, cost_col) {
  if (is.null(df) || !is.data.frame(df) || nrow(df) == 0) return(NULL)
  keep_cols <- intersect(c("vintage", "cluster", "region", "year", cost_col),
                         names(df))
  df <- df[, keep_cols, drop = FALSE]
  if (!cost_col %in% names(df)) return(NULL)
  df <- df[!is.na(df[[cost_col]]), , drop = FALSE]
  .report_drop_empty_cols(df)
}
