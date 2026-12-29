# =========================================================================== #
# Spatial sampling: the region mirror of calendar sampling.
#
# A SAMPLED GEOSCALE supplied at interpolation (a `geoscales::filter_geoscale()`
# subset of the model's regions) turns the scenario into a SUB-TERRITORY model:
# only the sampled regions are declared, parameters interpolated for other
# regions are filtered out (exactly as `.filter_params_by_declared_timeslices()`
# does for a sampled calendar), and trade routes crossing the sample boundary
# are dropped -- optionally replaced by priced import/export stubs at the kept
# endpoint. Unlike calendar sampling there is NO reweighting: regional
# quantities are extensive (see map_region.R header), so the objective is the
# sample's own, not an estimate of the full model's.
#
# A PRUNED geoscale (coarser atom layer) requests a full-territory solve at the
# parent level; that requires aggregating object data fine->parent, which is a
# separate stage -- `aggregate_model_regions()` in aggregate_region.R.
#
# Validation note, mirroring `.declaration_calendar()`: declarations are judged
# against the MODEL's own regions and geoscale, never against the sample --
# otherwise every sampled model would flag its out-of-sample declarations.
# =========================================================================== #

#' @include geoscale.R mapping-builders.R
NULL

# Classify the geoscale on `settings` relative to the model's own regions.
# "full"      -- its atoms are exactly the model's regions (presentation +
#                multi-level hierarchy only; today's behaviour)
# "filtered"  -- its atoms are a strict subset (spatial sample)
# "pruned"    -- its atoms are a coarser level of the model's own geoscale
#' @noRd
.spatial_sample_mode <- function(gs, config) {
  check_package("geoscales")
  finest <- geoscales::geoscale_geoframes(gs, finest = TRUE)
  atoms  <- as.character(geoscales::geoscale_regions(gs, finest))
  r_m <- as.character(config@region)
  r_m <- r_m[!is.na(r_m) & nzchar(r_m)]
  if (length(r_m) == 0L || setequal(atoms, r_m)) return("full")
  if (all(atoms %in% r_m)) return("filtered")
  gm <- tryCatch(config@geoscale, error = function(e) NULL)
  if (!is.null(gm) && is_geoscale(gm)) {
    gmf <- geoscales::geoscale_geoframes(gm)
    if (finest %in% gmf[-length(gmf)] &&
        all(atoms %in% as.character(
          geoscales::geoscale_regions(gm, finest)))) {
      return("pruned")
    }
  }
  stop("The geoscale passed to interpolate_model() matches neither the ",
       "model's regions (", paste(utils::head(r_m, 4), collapse = ", "),
       if (length(r_m) > 4) ", ..." else "",
       ") nor a coarser level of the model's own geoscale. Its atoms: ",
       paste(utils::head(atoms, 4), collapse = ", "),
       if (length(atoms) > 4) ", ..." else "",
       ". A spatial sample must be built with geoscales::filter_geoscale() ",
       "or prune_geoscale() from the model's geoscale.", call. = FALSE)
}

# The regions the DECLARATIONS were written against: the model's own region
# set, widened by the model's own geoscale hierarchy. The twin of
# `.declaration_calendar()` -- a sampled geoscale on `settings` must never be
# the validation reference, or every sampled model would flag itself.
#' @noRd
.declaration_regions <- function(scen) {
  r <- as.character(tryCatch(scen@model@config@region,
                             error = function(e) NULL))
  r <- r[!is.na(r) & nzchar(r)]
  if (length(r) == 0L) {
    r <- as.character(scen@settings@region)
    r <- r[!is.na(r) & nzchar(r)]
  }
  h <- .declaration_geo_hierarchy(scen)
  if (is.null(h)) r else unique(c(r, h$region))
}

# The geo hierarchy the DECLARATIONS were written against (model's geoscale
# first, settings' as fallback) -- the geo twin of `.declaration_calendar()`.
#' @noRd
.declaration_geo_hierarchy <- function(scen) {
  gs <- tryCatch(scen@model@config@geoscale, error = function(e) NULL)
  if (is.null(gs) || !is_geoscale(gs)) {
    gs <- tryCatch(getGeoscale(scen@settings), error = function(e) NULL)
  }
  r <- as.character(tryCatch(scen@model@config@region,
                             error = function(e) NULL))
  r <- r[!is.na(r) & nzchar(r)]
  if (length(r) == 0L) r <- .model_regions(scen)
  .geo_hierarchy(gs, r)
}

#' Restrict a model to a region subset
#'
#' The spatial mirror of interpolating on a sampled calendar, usable up front:
#' declares only `region`, drops trade routes that cross the subset boundary
#' (with a message), and -- when `boundary_prices` supplies a price for a
#' dropped route -- replaces it with an import/export stub at the kept
#' endpoint. When the model carries a geoscale, it is filtered in step
#' (recording coverage; see `geoscales::geoscale_coverage()`).
#'
#' Much of this is also reachable without the verb, by passing a
#' `geoscales::filter_geoscale()` subset to [interpolate_model()] -- but not
#' all of it: that route does not yet keep a declaration made above the region
#' level (see below), so on a multi-level model the two do not agree. Use the
#' verb where any object is declared on a coarser code than the model's
#' regions.
#'
#' @section Declarations above the region level:
#' A model may declare an object at a coarser geoscale cell than its regions: a
#' commodity with `@geoframe = "zone"` is balanced per zone, and its supply,
#' imports and trade routes are then declared on zone codes rather than region
#' codes. Against a subset such a code is in one of three states.
#'
#' * **Covered** -- every region under it survives. It is kept exactly as it
#'   is, since it describes the ground the subset holds, and the message names
#'   it.
#' * **Outside** -- none survives. It is dropped, like any other out-of-sample
#'   object.
#' * **Split** -- some survive. Each value declared there is resolved column
#'   by column: a rate, a price or an invariant is carried unchanged, while a
#'   quantity asks for the weight to divide it by (`split_weight`), to be held
#'   whole (`keep`), or to be left out (`drop`). Until every quantity is
#'   settled the call **stops** with the pre-flight report, which names the
#'   objects, the columns and the ways on -- extend `region` to the whole
#'   group, [aggregate_model_regions()] to that level and subset there, or
#'   declare those objects on the finer regions.
#'
#' A split group that no object is declared at is not a problem and passes
#' silently: a geoscale whose groups the subset happens to cut is normal.
#' No class is exempt from the classification. `weather` passes it because a
#' coarse profile is an intensive series, which is carried unchanged; a coarse
#' `invcost` or `fixom` passes it for the same reason but stays a **caveat**,
#' since it is charged once at the cell -- the sub-model bears the whole cost
#' rather than its share, and the remedy is to declare the cost on the
#' endpoints.
#'
#' @param object a [model].
#' @param region character vector of regions to keep (must be a subset of the
#'   model's declared regions).
#' @param boundary_prices optional `data.frame` pricing the boundary stubs of
#'   dropped routes, with columns `src`, `dst`, `price`, and optionally
#'   `trade` (object name; `NA` = any), `year`, `timeslice` (both `NA` = all),
#'   and `cap.up` (explicit stub bound overriding the derivation from the
#'   route's `ava.*` rows). Routes without a price row are dropped without a
#'   stub.
#' @param split_weight the weight a value declared at a split region group is
#'   divided by, keyed on an object name or a class and optionally on a
#'   column: `list(SUP_COA = c(ava.up = "area"), demand = "population")`, or
#'   the flat form `c("SUP_COA:ava.up" = "area")`. One weight for everything
#'   that asks is `split_weight = "area"`, or `list(all = "area")`, and a key
#'   for one object or class still wins over it. A weight is a column the
#'   geoscale declares (see `geoscales::geoscale_weights()`) or a named
#'   numeric of shares over the kept regions. There is no default: dividing a
#'   demand or a fleet by area shares a city with a desert.
#' @param keep,drop keys, in the same grammar, whose values are settled
#'   without a weight -- held whole in every part, or left out of the cut.
#' @param dryrun return the pre-flight report instead of cutting: what the
#'   cut splits, which values still need a decision, which are carried, the
#'   caveats and the ways on. [`is_separable()`] is its verdict alone.
#' @param verbose print per-object messages.
#' @param name a name for the restricted model. `NULL` (default) keeps the
#'   parent's, so give one before saving both to a project, where a model is
#'   stored by name.
#'
#' @return the restricted [model], or the pre-flight report when
#'   `dryrun = TRUE`.
#' @family interpolation
#' @export
#' @examples
#' repo <- newRepository(
#'   "mini",
#'   newCommodity("COA", unit = "MWh"),
#'   newCommodity("ELC", unit = "MWh", timeframe = "ANNUAL"),
#'   newSupply("SUP_COA", commodity = "COA", unit = "MWh",
#'             supply = data.frame(cost = 1)),
#'   newTechnology("ECOA", input = list(comm = "COA", unit = "MWh"),
#'                 output = list(comm = "ELC", unit = "MWh"),
#'                 units = list(capacity = "MW", activity = "MWh"),
#'                 cap2act = 8760, invcost = list(invcost = 100),
#'                 olife = list(olife = 30)),
#'   newDemand("DEM", commodity = "ELC", unit = "MWh",
#'             demand = data.frame(region = c("W1", "W2"), year = 2020, demand = 10))
#' )
#' mod <- newModel("MINI", data = repo, calendar = en_calendars$annual,
#'                 region = c("W1", "W2"), horizon = en_horizons$Y2020_2060_by_5)
#'
#' # keep one region; demand, capacity and routes outside it are dropped
#' sub <- subset_model_regions(mod, "W1")
#' get_region(sub)
subset_model_regions <- function(object, region, boundary_prices = NULL,
                                 split_weight = NULL, keep = NULL,
                                 drop = NULL, dryrun = FALSE,
                                 verbose = isVerbose(), name = NULL) {
  stopifnot(inherits(object, "model"))
  stopifnot(is.null(name) ||
              (is.character(name) && length(name) == 1L && nzchar(name)))
  # A model that came back from `save_model()` keeps its large tables on disk.
  # The cut filters the slots in hand, so those tables would pass through
  # whole and return, at the next read, with every region of the parent.
  if (!isInMemory(object)) object <- obj2mem(object, verbose = FALSE)
  # The pre-flight is the same code that refuses, so a dry run and the cut
  # cannot disagree about what a region set needs.
  rep <- .region_subset_report(object, region, split_weight = split_weight,
                               keep = keep, drop = drop)
  if (isTRUE(dryrun)) return(rep)
  # A decision the caller gave is carried out BEFORE the surgery: the value
  # declared at the group is rewritten onto that group's own regions, so from
  # here on there is nothing above the region level left to refuse.
  settled <- character()
  if (isTRUE(rep$ready)) {
    object <- .apply_split_decisions(object, rep, split_weight = split_weight)
    # a group whose value the caller settled is kept like a covered one: its
    # declaration is still there, now carrying the share the subset keeps
    settled <- if (is.null(rep$rows)) character() else
      unique(unlist(strsplit(rep$rows$at[!is.na(rep$rows$decision)], ", ",
                             fixed = TRUE)))
  }
  r_m <- as.character(object@config@region)
  # A code at ANY geoframe is accepted and expands to the regions beneath it,
  # so the whole-group cut -- the only shape a multi-level model permits
  # without a rule -- can be ASKED for ("Z3") rather than spelled out and then
  # recognised. Expansion happens before anything else, so everything
  # downstream sees the same region set either way.
  gs_in <- tryCatch(object@config@geoscale, error = function(e) NULL)
  if (!is.null(gs_in) && is_geoscale(gs_in) &&
      length(setdiff(region, r_m)) > 0L) {
    region <- .tb_resolve_regions(region, r_m, gs_in,
                                  arg = "subset_model_regions(region = )")
  }
  unknown <- setdiff(region, r_m)
  if (length(unknown) > 0L) {
    stop("region(s) not declared in the model: ",
         paste(unknown, collapse = ", "), call. = FALSE)
  }
  # Warn BEFORE the surgery, while the model still has its full geoscale and
  # every route: a coarse-declared trade cost does not scale with the subset.
  .warn_sampled_coarse_costs(object, keep = region)

  # A declaration above the region level is covered by the subset only when
  # EVERY region under it survives; a group the subset cuts in half cannot be
  # honoured without a rule, and there is no safe default (see
  # `.refuse_split_groups()`).
  cl <- .region_group_closure(object, keep = region)
  if (!isTRUE(rep$ready)) {
    .refuse_split_groups(rep)
  }

  object <- .subset_model_regions(object, keep = region,
                               keep_up = union(cl$covered, settled),
                               boundary_prices = boundary_prices,
                               verbose = verbose)
  object@config@region <- r_m[r_m %in% region]
  gs <- tryCatch(object@config@geoscale, error = function(e) NULL)
  if (!is.null(gs) && is_geoscale(gs)) {
    check_package("geoscales")
    finest <- geoscales::geoscale_geoframes(gs, finest = TRUE)
    atoms <- as.character(geoscales::geoscale_regions(gs, finest))
    keep_atoms <- intersect(atoms, region)
    if (length(keep_atoms) > 0L && length(keep_atoms) < length(atoms)) {
      object@config@geoscale <- geoscales::filter_geoscale(
        gs, finest, keep_atoms, drop_empty_geoframes = TRUE)
    }
  }
  # The subset is no longer the stored version it was cut from, and
  # `save_model()` updates an entry in place BY NAME -- `@name` is deliberately
  # unchanged here -- so leaving the parent's hash on it would let a saved
  # subset overwrite the full model's entry while claiming to be it.
  object@misc$hash <- NULL
  if (!is.null(name)) object@name <- name
  object
}

# Trade surgery on the (build copy of the) model: drop routes crossing the
# boundary, filter route-level and endpoint-level rows, mint priced stubs.
#' @noRd
# Weather names surviving in a model, and the pruning of references to those
# that did not.
#
# Dropping a region-scoped weather object leaves its NAME behind in every
# process that referenced it (a `weather` column in one of the process's
# data.frame slots). `.check_declared_objects()` then refuses the model before
# it is ever interpolated: "references weather object(s) that are not in the
# repository". For resource-cluster models this is the normal case rather than
# an edge one -- narrowing to one region drops every other region's clusters
# while the cluster technologies go on naming them -- so pruning the references
# is the other half of dropping the objects.
#
# NA is the wildcard and stays. Returns the model and counts what it cut.
.prune_weather_refs <- function(mod, verbose = FALSE) {
  declared <- character(0)
  collect <- function(r) {
    if (!methods::is(r, "repository")) {
      if (methods::is(r, "weather")) declared <<- c(declared, r@name)
      return(invisible(NULL))
    }
    for (el in r@data) collect(el)
  }
  for (el in mod@data) collect(el)

  n_refs <- 0L
  dropped_names <- character(0)
  prune <- function(el) {
    if (methods::is(el, "repository")) {
      for (nm in names(el@data)) el@data[[nm]] <- prune(el@data[[nm]])
      return(el)
    }
    if (!isS4(el) || methods::is(el, "weather")) return(el)
    for (sn in .instance_slots(el)) {
      if (identical(sn, "misc")) next
      v <- methods::slot(el, sn)
      if (!is.data.frame(v) || !nrow(v) || !("weather" %in% colnames(v))) next
      w <- as.character(v[["weather"]])
      bad <- !is.na(w) & nzchar(w) & !(w %in% declared)
      if (any(bad)) {
        n_refs <<- n_refs + sum(bad)
        dropped_names <<- c(dropped_names, unique(w[bad]))
        methods::slot(el, sn) <- v[!bad, , drop = FALSE]
      }
    }
    el
  }
  for (i in seq_along(mod@data)) mod@data[[i]] <- prune(mod@data[[i]])

  if (n_refs > 0L) {
    .say("spatial sample: dropped ", n_refs, " weather reference(s) to ",
            length(unique(dropped_names)), " object(s) outside the sample",
            if (isTRUE(verbose))
              paste0(": ", paste(unique(dropped_names), collapse = ", "))
            else " (verbose = TRUE lists them)")
  }
  mod
}

.subset_model_regions <- function(mod, keep, keep_up = character(0),
                                  boundary_prices = NULL,
                                  verbose = isVerbose()) {
  # legacy models: storages serialized before the `inp2stg` slot would error
  # in the slot walk below ("no slot of name"); same shim as interp_mod()
  mod <- .upgrade_model_slots(mod)
  mod <- .upgrade_model_storages(mod)
  mod <- .upgrade_model_demands(mod)
  keep <- as.character(keep)
  # the geoscale the cut is made from: the one an earlier cut recorded, or the
  # model's own. Kept with the record of the cut, so that a report can draw
  # the subset on the whole.
  gs_full <- tryCatch(mod@misc$subset$geoscale, error = function(e) NULL)
  if (is.null(gs_full)) {
    gs_full <- tryCatch(mod@config@geoscale, error = function(e) NULL)
  }
  if (!isTRUE(tryCatch(is_geoscale(gs_full), error = function(e) FALSE))) {
    gs_full <- NULL
  }
  # A coarse code every one of whose regions survives is kept as it stands: it
  # describes exactly the ground the subset holds. Codes the subset cuts in
  # half never reach here -- `.refuse_split_groups()` stops the call.
  keep <- unique(c(keep, as.character(keep_up)))
  # measured on the model as it stands: after the cut every share is 1
  cov <- .region_coverage(mod, keep)
  stubs <- list()
  # Dropping model content must never be silent: count here, report once at the end.
  n_routes_dropped <- 0L
  n_objs_dropped <- 0L

  # The model's full declaration universe: its own regions plus every cell of
  # its geoscale (declarations may legitimately name a coarser level). The
  # pruning below drops only rows for regions INSIDE this universe but outside
  # the sample; a region the model never knew stays put, so the undeclared-
  # region guard (`.check_declared_regions()`, which runs after the sample) can
  # still name it instead of the sample silently swallowing the typo.
  declared <- as.character(mod@config@region)
  gs <- tryCatch(mod@config@geoscale, error = function(e) NULL)
  if (!is.null(gs) && is_geoscale(gs)) {
    declared <- unique(c(declared, unlist(lapply(
      geoscales::geoscale_geoframes(gs),
      function(f) as.character(geoscales::geoscale_regions(gs, f))))))
  }

  # A `weather` object may legitimately be declared at a COARSER region than
  # the sample: one adm1 profile feeding its adm2 children (mWeatherRegionAt).
  # Judging it by `keep` alone drops the parent, `.prune_weather_refs()` then
  # strips the surviving child's link, and the process silently loses its
  # availability limit altogether. Weather is therefore scoped against the
  # sample PLUS its ancestors.
  keep_wx <- keep
  if (!is.null(gs) && is_geoscale(gs)) {
    h <- tryCatch(.geo_hierarchy(gs, keep), error = function(e) NULL)
    if (!is.null(h)) keep_wx <- unique(c(keep, as.character(h$region)))
  }

  # A cluster roster, or NULL for an object that has no grades at all. Used
  # both before and after the pruning below, to tell "never clustered" from
  # "clustered, and none of its grades is in the sample".
  cl_rows <- function(el) {
    if (!.hasSlot(el, "cluster")) return(NULL)
    v <- tryCatch(methods::slot(el, "cluster"), error = function(e) NULL)
    if (!is.data.frame(v) || !"cluster" %in% names(v)) return(NULL)
    v
  }

  prune_obj <- function(el, nm) {
    if (!methods::is(el, "trade")) {
      cl_before <- cl_rows(el)
      had_cl <- !is.null(cl_before) && nrow(cl_before) > 0
      keep <- if (methods::is(el, "weather")) keep_wx else keep
      # A non-trade object declares its scope in `@region`. Narrowing the
      # scenario's region set without narrowing the DECLARATIONS leaves an
      # object claiming regions the sample no longer has, and validation
      # rejects it ("region(s) ... are not declared in the scenario region
      # set") -- so the sample has to do both.
      #
      # An empty `@region` is the wildcard "everywhere" and is left alone: it
      # broadcasts onto whatever the sample declares, which is already right.
      if (.hasSlot(el, "region")) {
        r <- methods::slot(el, "region")
        if (is.character(r) && length(r)) {
          kept <- r[r %in% keep | !(r %in% declared)]
          if (!length(kept)) return(NULL)      # nothing of it is in the sample
          if (length(kept) < length(r)) methods::slot(el, "region") <- kept
        }
      }
      # Narrowing the scope is only half of it: the DATA has to follow. A row
      # for a dropped region left in `@capacity` or `@af` is outside the
      # object's own scope, and validation says so ("appear in a slot but are
      # not in its @region scope"). NA stays -- it is the wildcard.
      for (sl in methods::slotNames(el)) {
        # `slotNames()` describes the CLASS; an object serialised before a slot
        # was added does not carry it, and reading it would stop the cut
        if (!.hasSlot(el, sl)) next
        v <- methods::slot(el, sl)
        if (is.data.frame(v) && nrow(v) && "region" %in% names(v)) {
          methods::slot(el, sl) <-
            v[is.na(v$region) | v$region %in% keep |
                !(v$region %in% declared), , drop = FALSE]
        }
      }
      # A cluster roster carries a `region` column -- a grade declares the
      # regions it exists in -- so the pruning above can delete a grade
      # outright. The rows keyed on it elsewhere (@aeff, @invcost, @fixom, @af)
      # do not carry a region and so survive, leaving the object naming a
      # label its own roster no longer declares; interpolation then refuses it
      # ("Undeclared cluster label(s)"). Second pass, once @cluster has settled.
      cl0 <- cl_rows(el)
      if (!is.null(cl0)) {
        live <- unique(as.character(cl0$cluster))
        live <- live[!is.na(live) & nzchar(live)]
        if (!length(live) && had_cl) return(NULL)        # no grade here at all
        for (sl in methods::slotNames(el)) {
          if (identical(sl, "cluster")) next
          if (!.hasSlot(el, sl)) next
          v <- methods::slot(el, sl)
          if (!is.data.frame(v) || !nrow(v) || !"cluster" %in% names(v)) next
          lab <- as.character(v$cluster)
          methods::slot(el, sl) <-
            v[is.na(lab) | !nzchar(lab) | lab %in% live, , drop = FALSE]
        }
      }
      return(el)
    }
    rt <- el@routes
    if (nrow(rt) == 0L) return(el)
    in_keep <- rt$src %in% keep & rt$dst %in% keep
    if (all(in_keep)) return(el)

    dropped <- rt[!in_keep, , drop = FALSE]
    for (i in seq_len(nrow(dropped))) {
      s <- as.character(dropped$src[i]); d <- as.character(dropped$dst[i])
      stub <- .boundary_stub(el, s, d, keep, boundary_prices)
      if (!is.null(stub)) stubs[[length(stubs) + 1L]] <<- stub
      n_routes_dropped <<- n_routes_dropped + 1L
      if (isTRUE(verbose)) .say(
        "spatial sample: dropping trade route ", el@name, ": ",
              s, " -> ", d,
              if (!is.null(stub)) paste0(" (", stub@name, " stub added)")
              else " (no boundary price; no stub)")
    }
    if (!any(in_keep)) return(NULL)          # whole object leaves the sample

    # keep only surviving routes in every route-indexed slot; endpoint-level
    # rows (invcost/fixom/vintage) keep NA wildcards -- per-endpoint rates
    # broadcast onto the sample and carry exactly its own cost share
    keep_route_rows <- function(df) {
      if (is.null(df) || nrow(df) == 0L ||
          !all(c("src", "dst") %in% names(df))) return(df)
      df[
        (is.na(df$src) | df$src %in% keep) &
          (is.na(df$dst) | df$dst %in% keep), , drop = FALSE]
    }
    keep_region_rows <- function(df) {
      if (is.null(df) || nrow(df) == 0L || !"region" %in% names(df)) return(df)
      df[is.na(df$region) | df$region %in% keep, , drop = FALSE]
    }
    el@routes <- rt[in_keep, , drop = FALSE]
    for (sl in c("trade", "aeff", "varom", "aux", "weather")) {
      if (.hasSlot(el, sl)) methods::slot(el, sl) <-
          keep_route_rows(methods::slot(el, sl))
    }
    for (sl in c("invcost", "fixom", "vintage")) {
      if (.hasSlot(el, sl)) methods::slot(el, sl) <-
          keep_region_rows(methods::slot(el, sl))
    }
    if (isTRUE(verbose) && nrow(el@capacity %||% data.frame()) > 0L) {
      .say2("spatial sample: trade ", el@name, " keeps its OBJECT-level ",
              "capacity bound while losing route(s); review @capacity")
    }
    el
  }

  walk <- function(r) {
    if (!methods::is(r, "repository")) return(r)
    for (nm in names(r@data)) {
      el <- r@data[[nm]]
      if (methods::is(el, "repository")) {
        r@data[[nm]] <- walk(el)
      } else {
        res <- prune_obj(el, nm)
        if (is.null(res)) {
          n_objs_dropped <<- n_objs_dropped + 1L
          if (isTRUE(verbose)) {
            .say2("spatial sample: removing ", class(el)[1], " ", nm,
                    if (methods::is(el, "trade")) " (no route inside the sample)"
                    else " (declared in no sampled region)")
          }
          r@data[[nm]] <- NULL
        } else {
          r@data[[nm]] <- res
        }
      }
    }
    r
  }
  for (i in seq_along(mod@data)) mod@data[[i]] <- walk(mod@data[[i]])

  # The objects are gone; now the references to them.
  mod <- .prune_weather_refs(mod, verbose = verbose)

  # A cut can also leave an object with nothing left to do: `HYD` and `NUC`
  # when the only province carrying them is gone, a store of a commodity
  # nothing takes any more, a corridor with one end outside. That is the
  # dependency closure's question, so the closure answers it here rather than
  # the interpolator reporting "declared but unused" much later.
  orphans <- .region_orphans(mod)
  if (length(orphans) > 0L) {
    mod <- .drop_objects_by_name(mod, orphans)
    n_objs_dropped <- n_objs_dropped + length(orphans)
    if (isTRUE(verbose)) {
      .say2("spatial sample: removing ", length(orphans),
            " object(s) left with nothing to do: ",
            paste(orphans, collapse = ", "))
    }
  }

  # the counts of this cut, for a caller that reports them itself
  .en_state$spatial_sample <- list(objects = n_objs_dropped,
                                   routes = n_routes_dropped,
                                   orphans = length(orphans))
  # One line, always: what left the model. `verbose = TRUE` names each item.
  if (n_objs_dropped > 0L || n_routes_dropped > 0L) {
    # `keep` carries the covered coarse codes too; the count is of regions.
    .say("spatial sample: kept ", length(setdiff(keep, keep_up)),
            " region(s)",
            if (length(keep_up))
              paste0(" (whole: ", paste(keep_up, collapse = ", "), ")") else "",
            "; dropped ", n_objs_dropped, " object(s) and ", n_routes_dropped,
            " trade route(s) outside the sample",
            if (length(orphans)) paste0(" (", length(orphans),
                                        " left with nothing to do)") else "",
            if (!isTRUE(verbose)) " (verbose = TRUE lists them)" else "")
  }

  if (length(stubs) > 0L) {
    repo <- newRepository("boundary_stubs")
    for (st in stubs) repo <- add(repo, st)
    mod <- add(mod, repo)
  }

  # What the cut did, kept with the model the way `aggregate_model_regions()`
  # keeps `@misc$aggregation`: a cut read back months later should not have to
  # be re-derived from the regions that survived it.
  # a variant whose rows the cut removed is no longer declared
  mod <- .subset_prune_rosters(mod)
  mod@misc$subset <- list(
    regions = setdiff(keep, keep_up),
    covered = as.character(keep_up),
    coverage = cov,
    objects_dropped = n_objs_dropped,
    routes_dropped = n_routes_dropped,
    orphans = orphans,
    stubs = vapply(stubs, function(x) x@name, character(1)),
    geoscale = gs_full)
  mod
}

# Objects the closure can no longer reach: a source for something nothing
# takes, a sink for something nothing makes, a store or a corridor that has
# lost one side, a weather series nobody names, a commodity nothing touches.
#
# The walk itself is `.tb_closure()` (R/topia-build.R), which
# `build_topia(techs = )` uses on the PROCESS axis. It is one function because
# its four traps are easy to get wrong a second time: a storage and a corridor
# sit on BOTH ends of a commodity, so counting them as consumers lets a
# commodity keep itself alive; `CO2` is reachable only as `@emis`; land is
# `acomm`, not `comm`; and a constraint's terms are S4 objects, for which
# `is.list()` is FALSE. A complete model is unchanged by it -- TOPIA goes in
# with 53 objects and comes out with 53.
#' @noRd
.region_orphans <- function(mod) {
  ob <- tryCatch(getObject(mod), error = function(e) NULL)
  if (!length(ob)) return(character(0))
  nms <- names(ob)
  setdiff(nms, .tb_closure(ob, nms))
}

# Remove named objects wherever they sit in the model's repositories.
#' @noRd
.drop_objects_by_name <- function(mod, nms) {
  if (!length(nms)) return(mod)
  strip <- function(r) {
    if (!methods::is(r, "repository")) return(r)
    for (nm in names(r@data)) {
      el <- r@data[[nm]]
      if (methods::is(el, "repository")) {
        r@data[[nm]] <- strip(el)
      } else if (nm %in% nms) {
        r@data[[nm]] <- NULL
      }
    }
    r
  }
  for (i in seq_along(mod@data)) mod@data[[i]] <- strip(mod@data[[i]])
  mod
}

# One stub (import at a kept dst / export at a kept src) for a dropped route,
# or NULL when no boundary price is given for it.
#' @noRd
.boundary_stub <- function(trd, src, dst, keep, boundary_prices) {
  if (is.null(boundary_prices) || nrow(boundary_prices) == 0L) return(NULL)
  bp <- boundary_prices
  hit <- bp$src == src & bp$dst == dst &
    (if ("trade" %in% names(bp)) is.na(bp$trade) | bp$trade == trd@name
     else TRUE)
  bp <- bp[hit & !is.na(bp$price), , drop = FALSE]
  if (nrow(bp) == 0L) return(NULL)

  kept_end <- if (dst %in% keep) "dst" else if (src %in% keep) "src" else
    return(NULL)                                 # neither endpoint kept

  # bound ladder: explicit cap.up > the route's ava rows > Inf (loud)
  route_rows <- trd@trade[
    !is.na(trd@trade$src) & trd@trade$src == src &
      !is.na(trd@trade$dst) & trd@trade$dst == dst, , drop = FALSE]
  mk_rows <- function(kind) {
    reg <- if (kind == "imp") dst else src
    up_col <- paste0(kind, ".up")
    lo_col <- paste0(kind, ".lo")
    rows <- data.frame(region = reg,
                       year = as.integer(bp$year %||% NA_integer_),
                       timeslice = as.character(bp$timeslice %||%
                                                  NA_character_),
                       price = bp$price,
                       stringsAsFactors = FALSE)
    if ("cap.up" %in% names(bp) && any(!is.na(bp$cap.up))) {
      rows[[up_col]] <- bp$cap.up
    } else if (nrow(route_rows) > 0L &&
               any(is.finite(route_rows$ava.up %||% NA)) ) {
      bound <- max(route_rows$ava.up, na.rm = TRUE)
      if (kind == "imp" && "teff" %in% names(route_rows) &&
          any(is.finite(route_rows$teff))) {
        bound <- bound * max(route_rows$teff, na.rm = TRUE)
        .say2("boundary stub ", src, "->", dst,
                ": import bound scaled by route teff")
      }
      rows[[up_col]] <- bound
    } else {
      .say2("boundary stub ", src, "->", dst, ": no cap.up and no route ",
              "ava.up -- the stub is priced but UNBOUNDED")
    }
    # the lower side of the window: a minimum contracted flow
    lo_src <- if (lo_col %in% names(bp)) bp[[lo_col]] else
      if ("cap.lo" %in% names(bp)) bp$cap.lo else NULL
    if (!is.null(lo_src) && any(!is.na(lo_src))) rows[[lo_col]] <- lo_src
    rows
  }

  stub <- if (kept_end == "dst") {
    newImport(name = paste0("IMP_", trd@name, "_", src, "2", dst),
              desc = paste0("boundary import stub for dropped route ",
                            src, " -> ", dst, " of ", trd@name),
              commodity = trd@commodity,
              import = mk_rows("imp"))
  } else {
    newExport(name = paste0("EXP_", trd@name, "_", src, "2", dst),
              desc = paste0("boundary export stub for dropped route ",
                            src, " -> ", dst, " of ", trd@name),
              commodity = trd@commodity,
              export = mk_rows("exp"))
  }

  # A stepped price curve instead of a flat price, when the window asks for one.
  # The exterior then has a rising cost of imports / falling revenue on exports
  # rather than being an infinitely elastic price taker. `asImportCurve()`
  # refuses an unbounded object and enforces the direction, so both are checked
  # for us -- but the range must be handed over in the right order: ASCENDING
  # for an import, DESCENDING for an export (export revenue is a negative cost,
  # so a rising curve would not be convex).
  .n <- suppressWarnings(as.integer((bp$nsteps %||% NA)[1]))
  .plo <- suppressWarnings(as.numeric((bp$price_lo %||% NA)[1]))
  .phi <- suppressWarnings(as.numeric((bp$price_hi %||% NA)[1]))
  if (!is.na(.n) && .n > 1L && !is.na(.plo) && !is.na(.phi)) {
    rng <- if (kept_end == "dst") c(.plo, .phi) else c(.phi, .plo)
    stub <- tryCatch({
      if (kept_end == "dst") {
        asImportCurve(stub, range = rng, nsteps = .n)
      } else {
        asExportCurve(stub, range = rng, nsteps = .n)
      }
    }, error = function(e) {
      warning("boundary stub ", src, "->", dst, ": could not build a ",
              .n, "-step price curve (", conditionMessage(e),
              "); falling back to the flat price.", call. = FALSE)
      stub
    })
  }
  stub
}

# Filter interpolated VALUE parameters to the scenario's DECLARED regions --
# the exact spatial twin of `.filter_params_by_declared_timeslices()` (see the
# rationale there). NA in a spatial column is a wildcard and always kept.
#' @noRd
.filter_params_by_declared_regions <- function(scen, verbose = FALSE,
                                               params = NULL) {
  rg <- scen@modInp@sets$region
  if (is.null(rg) || length(rg) == 0L) return(scen)
  rg <- as.character(rg)
  for (pn in .param_subset(scen, params)) {
    param <- scen@modInp@parameters[[pn]]
    if (is.null(param) || !(param@type %in% c("numpar", "bounds"))) next
    pdata <- get_data_slot(param)
    if (is.null(pdata) || nrow(pdata) == 0L) next
    scols <- intersect(c("region", "regionp", "src", "dst"), colnames(pdata))
    if (length(scols) == 0L) next
    keep <- Reduce(`&`, lapply(scols, function(cc) {
      v <- as.character(pdata[[cc]]); is.na(v) | v %in% rg
    }))
    if (all(keep)) next
    new_data <- as.data.frame(pdata)[keep, , drop = FALSE]
    if (isTRUE(verbose)) {
      .say("region-filter '", pn, "': ", nrow(pdata), " -> ",
              nrow(new_data), " rows")
    }
    scen <- .interp_write_param(scen, pn, new_data)
  }
  scen
}

# =========================================================================== #
# The boundary trade WINDOW.
#
# A dropped route can be replaced by a priced import/export stub at the kept
# endpoint (see .boundary_stub()). A flat price gives the exterior infinite
# elasticity; the window below builds a stepped curve instead -- a rising cost
# of imports, a falling revenue on exports -- sized from the region's demand.
#
# The bound is per timeslice, not an annual budget. An annual per-region cap
# cannot be expressed: `@reserve` is an all-region horizon total, and
# `newConstraint()` collapses the region dimension when interpolating its RHS.
# A per-timeslice bound lands on `pImportRowUp`, and applied to each slice's
# own demand it sums over the year to `share` x annual demand.
# =========================================================================== #

# The demand profile of a model, summed over every demand object, at the
# resolution it was DECLARED. `NA` region is a wildcard broadcast across
# `regions`; `NA` timeslice is left as-is (it means "every slice" and is
# resolved by interpolation, not here).
#' @noRd
.region_demand_profile <- function(mod, regions = NULL) {
  stopifnot(is(mod, "model"))
  if (is.null(regions)) regions <- as.character(mod@config@region)
  regions <- as.character(regions)
  out <- list()
  for (rp in names(mod@data)) {
    repo <- mod@data[[rp]]
    if (!isS4(repo)) next
    for (nm in names(repo@data)) {
      o <- repo@data[[nm]]
      if (!is(o, "demand")) next
      d <- as.data.frame(o@demand)
      if (!nrow(d) || !"demand" %in% names(d)) next
      # `@scale` is part of the declaration, so the annual figure this builds
      # must include it.
      d <- as.data.frame(.demand_apply_scale(o, d, regions = regions,
                                              value_col = "demand"))
      d <- d[!is.na(d$demand), , drop = FALSE]
      if (!nrow(d)) next
      if (!"region" %in% names(d)) d$region <- NA_character_
      if (!"year" %in% names(d)) d$year <- NA_integer_
      if (!"timeslice" %in% names(d)) d$timeslice <- NA_character_
      # a region-less row applies to every region the object is declared for,
      # falling back to the sample
      wild <- is.na(d$region)
      if (any(wild)) {
        own <- as.character(o@region)
        tgt <- if (length(own)) intersect(own, regions) else regions
        if (length(tgt)) {
          rep_rows <- d[rep(which(wild), each = length(tgt)), , drop = FALSE]
          rep_rows$region <- rep(tgt, times = sum(wild))
          d <- rbind(d[!wild, , drop = FALSE], rep_rows)
        } else {
          d <- d[!wild, , drop = FALSE]
        }
      }
      d <- d[d$region %in% regions, , drop = FALSE]
      if (!nrow(d)) next
      out[[length(out) + 1L]] <- data.frame(
        region = as.character(d$region), year = as.integer(d$year),
        timeslice = as.character(d$timeslice),
        demand = as.numeric(d$demand), stringsAsFactors = FALSE)
    }
  }
  if (!length(out)) {
    return(data.frame(region = character(0), year = integer(0),
                      timeslice = character(0), demand = numeric(0),
                      stringsAsFactors = FALSE))
  }
  res <- do.call(rbind, out)
  # NOT stats::aggregate(): it drops every row whose grouping variable is NA,
  # and `year`/`timeslice` are legitimately NA on a demand that applies to the
  # whole horizon and every slice -- the most common declaration shape.
  as.data.frame(dplyr::summarise(
    res, demand = sum(.data$demand, na.rm = TRUE),
    .by = c("region", "year", "timeslice")))
}

# Annualised demand per (region, year): each declared row weighted by its own
# timeslice weight -- 1 on a full calendar and at the top (ANNUAL) slice,
# 1/year_fraction on the sub-annual slices of a sampled one. Verified against
# `sum(pDemand * pTimesliceWeight)` of the interpolated scenario -- see
# test-region-window.R.
#' @noRd
.region_annual_demand <- function(mod, regions = NULL, calendar = NULL) {
  prof <- .region_demand_profile(mod, regions)
  if (!nrow(prof)) {
    return(data.frame(region = character(0), year = integer(0),
                      demand = numeric(0), stringsAsFactors = FALSE))
  }
  cal <- calendar %||% tryCatch(mod@config@calendar, error = function(e) NULL)
  w <- 1
  if (!is.null(cal) && is(cal, "calendar")) {
    ts <- as.data.frame(cal@timeslice_share)
    wv <- stats::setNames(as.numeric(ts$weight), as.character(ts$timeslice))
    w <- unname(wv[as.character(prof$timeslice)])
    w[is.na(w)] <- 1                 # NA timeslice, or a slice not in the map
  }
  prof$demand <- prof$demand * w
  as.data.frame(dplyr::summarise(
    prof, demand = sum(.data$demand, na.rm = TRUE),
    .by = c("region", "year")))
}

#' A generic boundary trade window
#'
#' @description
#' Builds a `boundary_prices` table for [subset_model_regions()] /
#' [solve_by_region()] sized from the model's own demand: each severed route is
#' replaced by a stepped import or export curve whose total quantity is
#' `share` of the region's demand in that timeslice.
#'
#' The quantity is sized from the model's own demand; the price is taken from
#' `price` and is not estimated from the model. Inspect and edit the returned
#' data.frame before use, or supply your own.
#'
#' @details
#' The bound is applied **per timeslice** (`share * demand[r, y, s]`), which is
#' where `pImportRowUp` lives. Summed over the year that is `share` of annual
#' demand, so the familiar "trade is at most 10% of consumption" reading holds
#' without needing an annual budget — which could not be expressed correctly
#' anyway (a per-region reserve does not exist, and a constraint RHS averages
#' across regions).
#'
#' @param object a model object.
#' @param regions character, the regions being solved (the sample). Routes are
#'   priced at whichever endpoint is inside this set.
#' @param share numeric in `(0, 1]`, the fraction of a region's demand the
#'   boundary may supply or absorb. `0.1` by default.
#' @param nsteps integer, steps in the price curve; `1` gives a flat price.
#' @param price numeric, the reference price. With `nsteps > 1` the curve spans
#'   `price * (1 +/- spread)`, rising for imports and falling for exports.
#' @param spread numeric, the half-width of the curve as a fraction of `price`.
#' @param routes optional `data.frame(src, dst)` limiting which routes get a
#'   window; by default every route leaving the sample.
#'
#' @return a `data.frame` with the `boundary_prices` columns — `src`, `dst`,
#'   `price`, `cap.up`, and the curve columns `nsteps`, `price_lo`, `price_hi`.
#' @seealso [subset_model_regions()], [solve_by_region()], [asImportCurve()]
#' @export
#' @examples
#' \dontrun{
#' topia_elc <- topia$modules$electricity
#' mod <- newModel("TOPIA", data = topia_elc$repo,
#'                 calendar = topia$modules$calendars$d365_h24_1dps,
#'                 region = topia_elc$regions,
#'                 horizon = topia$modules$horizons$BY2025_50_by10)
#' mod <- setGeoscale(mod, topia_elc$geoscale)
#'
#' # the priced import/export stubs a sub-territory solve needs at its edge:
#' # a share of the region's own demand, in `nsteps` price steps
#' boundary_window(mod, regions = c("W1", "W2"), price = 60, share = 0.1,
#'                 nsteps = 3)
#' }
boundary_window <- function(object, regions, share = 0.1, nsteps = 3,
                            price = NULL, spread = 0.5, routes = NULL) {
  stopifnot(is(object, "model"))
  if (!is.numeric(share) || length(share) != 1L || is.na(share) ||
      share <= 0 || share > 1) {
    stop("`share` must be one number in (0, 1].", call. = FALSE)
  }
  if (is.null(price) || !is.numeric(price) || is.na(price[1])) {
    stop("`boundary_window()` needs a reference `price`: the generic window ",
         "sizes the QUANTITY from demand but cannot invent a price. Pass ",
         "`price =`, or use trade = \"none\" for an autarky run.",
         call. = FALSE)
  }
  regions <- as.character(regions)
  price <- as.numeric(price)[1]
  nsteps <- max(1L, as.integer(nsteps))

  # every route with exactly one endpoint in the sample
  rr <- routes
  if (is.null(rr)) {
    rows <- list()
    for (rp in names(object@data)) {
      repo <- object@data[[rp]]
      if (!isS4(repo)) next
      for (nm in names(repo@data)) {
        o <- repo@data[[nm]]
        if (!is(o, "trade")) next
        rt <- as.data.frame(o@routes)
        if (!nrow(rt)) next
        cross <- xor(rt$src %in% regions, rt$dst %in% regions)
        if (any(cross)) {
          rows[[length(rows) + 1L]] <- data.frame(
            src = as.character(rt$src[cross]),
            dst = as.character(rt$dst[cross]),
            stringsAsFactors = FALSE)
        }
      }
    }
    rr <- if (length(rows)) unique(do.call(rbind, rows)) else NULL
  }
  if (is.null(rr) || !nrow(rr)) {
    return(data.frame(src = character(0), dst = character(0),
                      price = numeric(0), cap.up = numeric(0),
                      nsteps = integer(0), price_lo = numeric(0),
                      price_hi = numeric(0), stringsAsFactors = FALSE))
  }

  # the bound: `share` of the kept endpoint's demand, per timeslice
  prof <- .region_demand_profile(object, regions)
  out <- list()
  for (i in seq_len(nrow(rr))) {
    src <- as.character(rr$src[i])
    dst <- as.character(rr$dst[i])
    kept <- if (dst %in% regions) dst else src
    imp <- identical(kept, dst)
    dd <- prof[prof$region == kept, , drop = FALSE]
    if (!nrow(dd)) {
      # no declared demand to size against: skip rather than invent a bound
      next
    }
    # one row per (year, timeslice) the region declares demand for
    lo <- if (imp) price else price * (1 - spread)
    hi <- if (imp) price * (1 + spread) else price
    out[[length(out) + 1L]] <- data.frame(
      src = src, dst = dst,
      year = dd$year, timeslice = dd$timeslice,
      price = price, cap.up = share * dd$demand,
      nsteps = nsteps, price_lo = lo, price_hi = hi,
      stringsAsFactors = FALSE)
  }
  if (!length(out)) {
    return(data.frame(src = character(0), dst = character(0),
                      price = numeric(0), cap.up = numeric(0),
                      nsteps = integer(0), price_lo = numeric(0),
                      price_hi = numeric(0), stringsAsFactors = FALSE))
  }
  do.call(rbind, out)
}


# ---------------------------------------------------------------------------
# (was R/aggregate_region.R, merged 2026-09-20)
# ---------------------------------------------------------------------------

# =========================================================================== #
# Region aggregation: a coarser model built from a finer one.
#
# The stage `interpolate_model()` names when it is handed a pruned geoscale.
# Every region-keyed slot is recast from the model's own regions onto a coarser
# geoframe: extensive quantities add up, intensive ones take a weighted mean,
# and paired-region slots (trade) drop the routes that become internal.
#
# Objects that span many regions -- a technology, a supply, a demand -- keep
# their identity and only their data moves. Trade objects are one per region
# pair, so those MERGE: several fine corridors become one coarse corridor.
# =========================================================================== #

#' @include geoscale.R
NULL

# Columns that identify a row rather than measure it. `year`, `vintage` and
# `timeslice` are grouping keys, not quantities to be averaged.
.AGG_ID_COLS <- c("region", "src", "dst", "year", "vintage", "cluster",
                  "timeslice", "comm", "acomm", "group", "desc")

# Extensive: the quantity of a parent is the total of its children. Anchored on
# both sides so `ncap2ainp` and `cap2ainp` -- emission coefficients -- do not
# match the capacity family.
.AGG_EXTENSIVE_RE <- paste0(
  "(^|\\.)(stock|cap|ncap|ret)(\\.|$)",
  "|(^|\\.)ava(\\.|$)",
  "|^res\\.",
  "|^demand$",
  "|^(imp|exp)\\."
)

# Structural: the same value for every region of the group, and a conflict is
# an error rather than something to average.
.AGG_COPY_COLS <- c("start", "end", "olife", "order")

# Extensive quantities named in full rather than matched: a storage start
# level is energy, like `stg.stock`; a constraint right-hand side is the
# budget of the rows being merged.
.AGG_EXTENSIVE_COLS <- c("startLevel", "rhs")

# `payback` is a lifetime in years, like `olife`, and storage carries one per
# part (`out.payback`, `inp.payback`, `stg.payback`), so it is matched.
.AGG_COPY_RE <- "(^|[.])payback$"

# A levy's columns are prices per unit of a flow or of capacity. Weighting two
# regions' rates needs the quantity each would be charged on, which the levy
# does not carry, so the common value is kept and a difference is reported.
.AGG_LEVY_CLASSES <- c("tax", "subsidy")

#' Aggregation rule for each value column
#' @noRd
.agg_rules <- function(cols, cls = NULL, slot = NULL) {
  # The declared contract wins where it reaches. Columns it does not cover --
  # a slot whose name the caller could not supply, a column added since the
  # last build -- fall back to the inference the contract was seeded from.
  r <- stats::setNames(rep(NA_character_, length(cols)), cols)
  if (length(cls) && length(slot)) {
    r[] <- unname(.get_recast_rule(cls[1], slot[1], cols, "space"))
  }
  todo <- is.na(r)
  if (any(todo)) {
    cl <- cols[todo]
    if (length(cls) && cls[1] %in% .AGG_LEVY_CLASSES) {
      r[todo] <- "copy"
    } else {
      ext <- cl %in% .AGG_EXTENSIVE_COLS | grepl(.AGG_EXTENSIVE_RE, cl)
      cpy <- cl %in% .AGG_COPY_COLS | grepl(.AGG_COPY_RE, cl)
      r[todo] <- ifelse(cpy, "copy", ifelse(ext, "sum", "weighted_mean"))
    }
  }
  r
}

#' Normalise `resolve_conflicts` to one of "stop", "force", "drop"
#' @noRd
.agg_resolve_mode <- function(x) {
  if (is.logical(x)) {
    if (length(x) != 1L || is.na(x))
      stop("`resolve_conflicts` must be TRUE, FALSE, \"force\" or \"drop\".",
           call. = FALSE)
    return(if (x) "force" else "stop")
  }
  x <- as.character(x)
  if (length(x) != 1L || !x %in% c("stop", "force", "drop"))
    stop("`resolve_conflicts` must be TRUE, FALSE, \"force\" or \"drop\".",
         call. = FALSE)
  x
}

#' Aggregate rows declared above the atoms, through the atom layer
#'
#' The direct route (`geoscales::recast_geoscale(source = )`) answers `NA`
#' whenever a target's sources are only partly present in the data -- the
#' usual case here, since a supply declared in one zone says nothing about the
#' others -- and its wrapper exposes no way to ask for the other reading. The
#' atom routes do: a `sum` is split by the scale's weight and re-summed, which
#' is exact, and an intensive value is copied down and averaged back up.
#' @noRd
.agg_through_atoms <- function(df, gs, source, level, vals, rules) {
  atoms <- as.data.frame(geoscales::recast_to_geoleaves(
    df, gs, source = source, key = "region", values = vals, rule = rules,
    attach_weight = FALSE))
  if (!nrow(atoms)) return(atoms)
  geoscales::recast_from_geoleaves(
    atoms, gs, target = level, key = geoscales::geoscale_leaf_column(gs),
    values = vals, rule = rules, na_rm = TRUE, na_action = "drop")
}

#' Columns ruled `copy` whose values differ inside a target group
#'
#' The recast engine refuses a non-constant `copy` column in its own
#' vocabulary. Finding the conflict here first lets the object, the slot and
#' the regions be named, and lets `resolve_conflicts` take a mean instead.
#' @noRd
.agg_conflicts <- function(df, gs, level, cols) {
  if (!length(cols) || !"region" %in% names(df)) return(NULL)
  tgt <- .agg_map_codes(df$region, gs, level)
  # The cell is the target region AND the row's other identifiers: a `copy`
  # column may legitimately differ between clusters, vintages or years of one
  # region, and comparing all of them against each other reports a conflict
  # where there is none.
  id <- setdiff(intersect(.AGG_ID_COLS, names(df)), c("region", "src", "dst"))
  out <- list()
  for (cn in cols) {
    v <- df[[cn]]
    ok <- !is.na(v) & !is.na(tgt)
    if (!any(ok)) next
    cell <- tgt[ok]
    if (length(id)) {
      cell <- paste(cell, do.call(paste, c(lapply(id, function(k)
        as.character(df[[k]][ok])), list(sep = "
"))), sep = "
")
    }
    sp <- split(data.frame(region = as.character(df$region[ok]),
                           target = tgt[ok],
                           value = v[ok], stringsAsFactors = FALSE), cell)
    for (g in names(sp)) {
      u <- unique(sp[[g]]$value)
      if (length(u) > 1L)
        out[[length(out) + 1L]] <- data.frame(
          column = cn, target = sp[[g]]$target[1L],
          regions = paste(unique(sp[[g]]$region), collapse = ", "),
          values = paste(format(u, trim = TRUE), collapse = ", "),
          stringsAsFactors = FALSE)
    }
  }
  if (!length(out)) NULL else do.call(rbind, out)
}

#' Record what an aggregation did, on the object it did it to
#'
#' `@misc` is the one slot every aggregation traversal skips, so provenance
#' written there survives the rest of the pass.
#' @noRd
.agg_record <- function(obj, level, conflicts = list()) {
  if (!.hasSlot(obj, "misc")) return(obj)
  cf <- if (length(conflicts)) do.call(rbind, conflicts) else
    data.frame(slot = character(), column = character(), target = character(),
               regions = character(), values = character(),
               stringsAsFactors = FALSE)
  m <- obj@misc
  if (!is.list(m)) m <- list()
  m$aggregation <- list(level = level, conflicts = cf)
  obj@misc <- m
  obj
}

#' Value columns of a slot: numeric, and not an identifier
#' @noRd
.agg_values <- function(df) {
  num <- names(df)[vapply(df, is.numeric, logical(1))]
  setdiff(num, .AGG_ID_COLS)
}

# One weight per region per object -- a single size, not a time series.
# A year- or vintage-varying weight would make an efficiency's weighting
# depend on which year it is read for; a single size per region does not.
#' @noRd
.agg_weight <- function(obj) {
  pick <- function(slot, cols) {
    if (!.hasSlot(obj, slot)) return(NULL)
    df <- methods::slot(obj, slot)
    if (!is.data.frame(df) || !nrow(df) || !"region" %in% names(df)) return(NULL)
    cols <- intersect(cols, names(df))
    if (!length(cols)) return(NULL)
    v <- rowSums(as.matrix(df[, cols, drop = FALSE]), na.rm = TRUE)
    keep <- !is.na(df$region)
    if (!any(keep)) return(NULL)
    agg <- stats::aggregate(list(.agg_w = v[keep]),
                            by = list(region = df$region[keep]),
                            FUN = function(z) sum(z, na.rm = TRUE))
    if (all(!is.finite(agg$.agg_w) | agg$.agg_w == 0)) return(NULL)
    agg
  }
  cl <- class(obj)[1]
  switch(
    cl,
    technology = pick("capacity", c("stock", "cap.up", "cap.fx")),
    storage = pick("capacity", c("out.stock", "out.cap.up", "out.cap.fx")),
    trade = pick("trade", c("ava.up", "ava.fx")),
    supply = pick("supply", c("ava.up", "ava.fx")),
    demand = pick("demand", "demand"),
    import = pick("import", c("imp.up", "imp.fx")),
    export = pick("export", c("exp.up", "exp.fx")),
    NULL
  )
}

# An NA region is the wildcard "every region". For an intensive quantity that
# survives aggregation unchanged -- the weighted mean of one value is that
# value -- so the wildcard is left alone. An extensive one does not: a parent's
# total is the sum over its children, which differs by how many it has, so
# those rows are written out per region first.
#' @noRd
.agg_expand_wildcards <- function(df, regions, ext_cols) {
  if (!"region" %in% names(df) || !length(ext_cols)) return(df)
  wc <- which(is.na(df$region))
  if (!length(wc)) return(df)
  has_ext <- vapply(wc, function(i)
    any(!is.na(unlist(df[i, ext_cols, drop = FALSE]))), logical(1))
  wc <- wc[has_ext]
  if (!length(wc)) return(df)
  ex <- df[rep(wc, each = length(regions)), , drop = FALSE]
  ex$region <- rep(regions, times = length(wc))
  rbind(df[-wc, , drop = FALSE], ex)
}

#' Recast one region-keyed slot onto the coarser geoframe
#' @noRd
.agg_slot <- function(df, gs, level, w, regions, cls = NULL, slot = NULL,
                      resolve = FALSE, what = "this object") {
  if (!is.data.frame(df) || !nrow(df)) return(df)
  vals <- .agg_values(df)
  rules <- .agg_rules(vals, cls, slot)

  cf <- .agg_conflicts(df, gs, level, vals[rules == "copy"])
  if (!is.null(cf)) {
    msg <- paste0(
      what, ": ", paste0(cf$column, " differs across the regions merged into '",
                         cf$target, "' (", cf$regions, " = ", cf$values, ")",
                         collapse = "; "))
    mode <- .agg_resolve_mode(resolve)
    if (identical(mode, "stop"))
      stop(msg, ".
These values have no merged form. Declare one value for ",
           "the group, or pass `resolve_conflicts = \"force\"` to take their ",
           "mean, or `\"drop\"` to leave them unset.", call. = FALSE)
    warning(msg, ".
",
            if (identical(mode, "drop"))
              "Dropped, leaving them unset; see `@misc$aggregation`."
            else "Resolved by taking the mean; see `@misc$aggregation`.",
            call. = FALSE)
    cf$resolution <- mode
    rules[unique(cf$column)] <- "mean"
  }

  # A slot with nothing to measure -- @routes -- is a set of keys: remap and
  # take the distinct rows.
  if (!length(vals)) {
    df$region <- .agg_map_codes(df$region, gs, level)
    return(unique(df[!is.na(df$region), , drop = FALSE]))
  }

  df <- .agg_expand_wildcards(df, regions, vals[rules == "sum"])
  wild <- df[is.na(df$region), , drop = FALSE]
  df <- df[!is.na(df$region), , drop = FALSE]
  if (!nrow(df)) return(wild)

  # An object carrying no size of its own -- a weather profile has none --
  # defers to the weight the SCALE declares (area, population, ...). Forcing 1
  # here would silently decide that every region matters equally.
  if (is.null(w)) {
    wcol <- NULL
  } else {
    wcol <- ".agg_w"
    df$.agg_w <- w$.agg_w[match(df$region, w$region)]
    df$.agg_w[is.na(df$.agg_w)] <- 0
  }

  # Rows are grouped by the geoframe their code sits at: a declaration made
  # above the model's regions is not an atom, so one atoms-only recast over
  # the whole slot drops every coarse row. The atom group keeps that call, and
  # with it `na_rm`, which the general route does not take; a coarser group
  # recasts from its own geoframe.
  fine <- geoscales::geoscale_geoframes(gs, finest = TRUE)
  rk_t <- geoscales::geoscale_rank(gs, level)
  fr <- .agg_frames_of(df$region, gs)
  parts <- list()
  for (f in unique(stats::na.omit(fr))) {
    d <- df[!is.na(fr) & fr == f, , drop = FALSE]
    rk <- geoscales::geoscale_rank(gs, f)
    if (is.na(rk) || is.na(rk_t)) next
    if (rk <= rk_t) {
      # At the target there is nothing to merge; above it the geoframe
      # survives `prune_geoscale()`, so the declaration stays a legal one in
      # the aggregated model. Either way the rows are carried unchanged.
      d$.agg_w <- NULL
      parts[[length(parts) + 1L]] <- d
      next
    }
    # Only the atoms route takes a weight column of the data; the general one
    # resolves `weight` against the SCALE's declared weights. So a coarse
    # group is weighted by the geoscale -- as an object carrying no size of
    # its own already is -- and the atom group keeps today's behaviour, which
    # is what makes a single-geoframe model recast exactly as before.
    wc <- if (identical(f, fine)) wcol else NULL
    o <- if (identical(f, fine))
      geoscales::recast_from_geoleaves(
        d, gs, target = level, key = "region", values = vals, rule = rules,
        data_weight = wc, na_rm = TRUE, na_action = "drop")
    else
      .agg_through_atoms(d, gs, source = f, level = level, vals = vals,
                         rules = rules)
    o <- as.data.frame(o)
    names(o)[names(o) == level] <- "region"
    parts[[length(parts) + 1L]] <- o[, intersect(names(df), names(o)),
                                     drop = FALSE]
  }
  if (!length(parts)) {
    out <- df[0, setdiff(names(df), ".agg_w"), drop = FALSE]
  } else {
    cols <- intersect(setdiff(names(df), ".agg_w"),
                      Reduce(intersect, lapply(parts, names)))
    out <- do.call(rbind, lapply(parts, function(d) d[, cols, drop = FALSE]))
    rownames(out) <- NULL
    # Two geoframes landing on the same cell would have to be combined across
    # groups, which needs the weight mass of both. No model declares that yet,
    # so it is named rather than guessed.
    kcols <- setdiff(names(out), vals)
    if (length(kcols) && any(dup <- duplicated(out[, kcols, drop = FALSE]))) {
      stop(what, ": rows declared at more than one geoframe merge into the ",
           "same cell at '", level, "' (",
           paste(unique(as.character(out$region[dup])), collapse = ", "),
           "). Declare the slot at one geoframe.", call. = FALSE)
    }
  }

  if (nrow(wild)) {
    wild$.agg_w <- NULL
    out <- rbind(out[, names(wild), drop = FALSE], wild)
  }
  rownames(out) <- NULL
  # "drop" declines to invent a number: the merged cell is left unset, so the
  # parameter falls back to its default rather than to a fabricated mean.
  if (!is.null(cf) && identical(cf$resolution[1], "drop"))
    for (i in seq_len(nrow(cf)))
      out[[cf$column[i]]][as.character(out$region) == cf$target[i]] <- NA
  attr(out, "agg_conflicts") <- cf
  out
}

#' Which geoframe each code of a GeoScale sits at
#'
#' A model may declare an object above its own regions, so a region-keyed
#' column holds codes from more than one geoframe. The lookup is built once
#' per call off the leaftable: `.frame_of_code()` scans every geoframe column
#' per code, which is too slow for a slot of a hundred thousand rows.
#'
#' Coarsest first, so a finer geoframe overwrites: a code repeated at two
#' adjacent geoframes is a singleton group, and both readings roll up to the
#' same target.
#' @noRd
.agg_code_frames <- function(gs) {
  lt <- tryCatch(as.data.frame(geoscales::geoscale_leaftable(gs)),
                 error = function(e) NULL)
  frames <- tryCatch(geoscales::geoscale_geoframes(gs),
                     error = function(e) character())
  map <- character()
  if (is.null(lt)) return(map)
  for (f in frames) {
    if (!f %in% names(lt)) next
    cd <- unique(as.character(lt[[f]]))
    cd <- cd[!is.na(cd) & nzchar(cd)]
    if (length(cd)) map[cd] <- f
  }
  map
}

#' The geoframe each code is declared at; `NA` for a code the scale lacks
#' @noRd
.agg_frames_of <- function(x, gs, map = NULL) {
  if (is.null(map)) map <- .agg_code_frames(gs)
  if (!length(map)) return(rep(NA_character_, length(x)))
  unname(map[as.character(x)])
}

#' Crosswalk from one geoframe to a coarser one
#'
#' Geoframes are partitions of the atoms and need not nest: a code with two
#' parents has no single target, so it is dropped rather than silently taking
#' the first one.
#' @noRd
.agg_frame_xwalk <- function(gs, source, level) {
  lt <- as.data.frame(geoscales::geoscale_leaftable(gs))
  if (!all(c(source, level) %in% names(lt))) return(character())
  xw <- unique(data.frame(src = as.character(lt[[source]]),
                          tgt = as.character(lt[[level]]),
                          stringsAsFactors = FALSE))
  xw <- xw[!is.na(xw$src), , drop = FALSE]
  amb <- unique(xw$src[duplicated(xw$src)])
  if (length(amb)) {
    warning("geoframe '", source, "' does not nest inside '", level,
            "': code(s) ", paste(amb, collapse = ", "),
            " have more than one parent and are dropped", call. = FALSE)
    xw <- xw[!xw$src %in% amb, , drop = FALSE]
  }
  stats::setNames(xw$tgt, xw$src)
}

#' Map region codes to their code at `level`, whatever geoframe they sit at
#'
#' A code already at `level` maps to itself; one coarser than `level` has no
#' way down and maps to `NA`, which every caller treats as out of scope.
#' @noRd
.agg_map_codes <- function(x, gs, level) {
  x <- as.character(x)
  out <- rep(NA_character_, length(x))
  if (!length(x)) return(out)
  fr <- .agg_frames_of(x, gs)
  rk_t <- geoscales::geoscale_rank(gs, level)
  for (f in unique(stats::na.omit(fr))) {
    i <- which(!is.na(fr) & fr == f)
    rk <- geoscales::geoscale_rank(gs, f)
    if (is.na(rk) || is.na(rk_t) || rk < rk_t) next
    if (rk == rk_t) {
      out[i] <- x[i]
      next
    }
    xw <- .agg_frame_xwalk(gs, f, level)
    out[i] <- unname(xw[x[i]])
  }
  out
}

# -- trade ------------------------------------------------------------------- #
# A trade object is one region pair, so aggregation merges objects rather than
# moving rows inside one. Objects merge only when they agree on what they carry
# (commodity) and on how they are split (cluster names): corridors with
# different loss-tranche structures cannot share one set of tranche shares.

#' The object name with its endpoint tail removed
#'
#' A corridor family is keyed on this, so a name carrying its endpoints has to
#' give them up: `TBD_ELC_R02_R03` and `TBD_GAS_Z2_Z3` are two families and not
#' one. Three forms are recognised, in order -- the endpoints the object
#' actually connects written with a doubled separator, the same written with a
#' single one, and then any `__` tail whatever it names, since a doubled
#' separator cannot occur inside a region code. Only the single-separator form
#' needs the routes to disambiguate it, which is why they are tried first.
#'
#' A name encoding no endpoints keeps the generic label. The commodity is
#' already part of `.agg_trade_key()`, so corridors are not merged across
#' commodities by it.
#' @noRd
.agg_trade_prefix <- function(obj) {
  nm <- obj@name
  rt <- obj@routes
  if (is.data.frame(rt) && nrow(rt)) {
    ends <- unique(c(as.character(rt$src[1]), as.character(rt$dst[1])))
    if (length(ends) == 2L) {
      tails <- c(paste0("_", ends[1], "__", ends[2]),
                 paste0("_", ends[2], "__", ends[1]),
                 paste0("_", ends[1], "_", ends[2]),
                 paste0("_", ends[2], "_", ends[1]))
      for (tl in tails) {
        if (endsWith(nm, tl)) return(substr(nm, 1L, nchar(nm) - nchar(tl)))
      }
    }
  }
  cut <- sub("_[^_]+__[^_]+$", "", nm)
  if (!identical(cut, nm) && nzchar(cut)) return(cut)
  "TRD"
}

#' Coarse endpoints of a trade object, or NULL when it becomes internal
#' @noRd
.agg_trade_pair <- function(obj, gs, level) {
  rt <- obj@routes
  if (!is.data.frame(rt) || !nrow(rt)) return(NULL)
  s <- .agg_map_codes(rt$src, gs, level)
  d <- .agg_map_codes(rt$dst, gs, level)
  keep <- !is.na(s) & !is.na(d) & s != d
  if (!any(keep)) return(NULL)
  data.frame(src = pmin(s[keep], d[keep]), dst = pmax(s[keep], d[keep]),
             stringsAsFactors = FALSE) |> unique()
}

#' Signature of a trade's loss-tranche structure
#'
#' Labels alone are not the structure. Two corridors can both declare `T1,T2`
#' with different SHARE vectors; merging them averages the tranche `teff`s
#' while only the first corridor's shares survive, so the shares and the
#' efficiencies stop describing the same line -- and the tranche efficiencies
#' are derived FROM the shares. With equal shares the merge is exact; with
#' unequal ones it is silently wrong, so the shares belong in the identity.
#' @noRd
.agg_tranche_sig <- function(obj) {
  cl <- methods::slot(obj, "cluster")
  if (!is.data.frame(cl) || !nrow(cl)) return("")
  lab <- as.character(cl$cluster)
  shr <- if ("cap.share.fx" %in% names(cl)) cl$cap.share.fx else
    rep(NA_real_, nrow(cl))
  ord <- if ("order" %in% names(cl)) cl$order else rep(NA_integer_, nrow(cl))
  paste(sort(paste0(lab, "=", format(shr, trim = TRUE), ";",
                    format(ord, trim = TRUE))), collapse = ",")
}

#' Group key: objects sharing one merge into a single coarse corridor
#' @noRd
.agg_trade_key <- function(obj, pair) {
  paste(c(.agg_trade_prefix(obj),
          paste(sort(as.character(obj@commodity)), collapse = ","),
          .agg_tranche_sig(obj),
          sort(paste(pair$src, pair$dst, sep = "|"))),
        collapse = "::")
}

#' Recast one src/dst-keyed slot of the merged corridors
#' @noRd
.agg_pair_slot <- function(df, gs, level, w) {
  if (!is.data.frame(df) || !nrow(df)) return(df)
  vals <- .agg_values(df)
  if (!length(vals)) {
    df$src <- .agg_map_codes(df$src, gs, level)
    df$dst <- .agg_map_codes(df$dst, gs, level)
    df <- df[!is.na(df$src) & !is.na(df$dst) & df$src != df$dst, , drop = FALSE]
    return(unique(df))
  }
  df$.agg_w <- if (is.null(w)) 1 else
    w$.agg_w[match(paste(df$src, df$dst), paste(w$src, w$dst))]
  df$.agg_w[is.na(df$.agg_w)] <- 0
  # Endpoints follow the same rule as a region-keyed slot: a corridor may be
  # declared above the model's regions, and `recast_pairs()` takes ONE source
  # geoframe per call, so the rows are grouped by their endpoints' geoframe.
  map <- .agg_code_frames(gs)
  fs <- .agg_frames_of(df$src, gs, map)
  fd <- .agg_frames_of(df$dst, gs, map)
  mixed <- !is.na(fs) & !is.na(fd) & fs != fd
  if (any(mixed)) {
    stop("trade endpoints at two geoframes (",
         paste(unique(paste0(df$src[mixed], " [", fs[mixed], "] - ",
                             df$dst[mixed], " [", fd[mixed], "]")),
               collapse = "; "),
         "): declare both endpoints of a corridor at one geoframe.",
         call. = FALSE)
  }
  fine <- geoscales::geoscale_geoframes(gs, finest = TRUE)
  rk_t <- geoscales::geoscale_rank(gs, level)
  parts <- list()
  for (f in unique(stats::na.omit(fs))) {
    d <- df[!is.na(fs) & fs == f, , drop = FALSE]
    rk <- geoscales::geoscale_rank(gs, f)
    if (is.na(rk) || is.na(rk_t)) next
    if (rk <= rk_t) {
      d$.agg_w <- NULL
      parts[[length(parts) + 1L]] <- d
      next
    }
    o <- suppressWarnings(geoscales::recast_pairs(
      d, gs, target = level, source = if (identical(f, fine)) NULL else f,
      src = "src", dst = "dst", values = vals,
      rule = .agg_rules(vals), data_weight = ".agg_w", na_rm = TRUE))
    o <- as.data.frame(o)
    parts[[length(parts) + 1L]] <- o[, intersect(names(df), names(o)),
                                     drop = FALSE]
  }
  if (!length(parts)) return(df[0, setdiff(names(df), ".agg_w"), drop = FALSE])
  cols <- intersect(setdiff(names(df), ".agg_w"),
                    Reduce(intersect, lapply(parts, names)))
  out <- do.call(rbind, lapply(parts, function(d) d[, cols, drop = FALSE]))
  rownames(out) <- NULL
  out
}

#' Combine one slot that is keyed by neither `region` nor `src`/`dst`
#'
#' A trade's `@capacity` and `@vintage` carry no geography at all -- their keys
#' are `(vintage, cluster, year)` and `(vintage, cluster)`. Neither
#' `.agg_slot()` nor `.agg_pair_slot()` applies: the first needs a `region`
#' column to recast and returns nothing without one, the second needs
#' `src`/`dst`. Merging several corridors still has to combine them, by the
#' ordinary rules -- capacities add, copy columns must agree.
#' @noRd
.agg_keyed_slot <- function(df, w) {
  if (!is.data.frame(df) || !nrow(df)) return(df)
  vals <- .agg_values(df)
  if (!length(vals)) return(unique(df))
  rules <- .agg_rules(vals)
  keys <- setdiff(names(df), vals)
  id <- if (length(keys))
    do.call(paste, c(lapply(df[keys], as.character), sep = "
")) else
      rep("", nrow(df))
  ww <- if (is.null(w)) rep(1, nrow(df)) else w
  ww[!is.finite(ww) | ww <= 0] <- 1
  out <- do.call(rbind, lapply(split(seq_len(nrow(df)), id), function(i) {
    row <- df[i[1], , drop = FALSE]
    for (v in vals) {
      x <- df[[v]][i]
      ok <- !is.na(x)
      if (!any(ok)) { row[[v]] <- NA_real_; next }
      row[[v]] <- switch(
        unname(rules[[v]]),
        sum = sum(x[ok]),
        # `copy` is structural: a conflict is an error, not something to
        # average -- the same reading `.agg_rules()` gives it everywhere else.
        copy = {
          u <- unique(x[ok])
          if (length(u) > 1L) {
            stop("merging corridors disagree on `", v, "`: ",
                 paste(format(u), collapse = ", "),
                 ". It is a structural value, not one to average.",
                 call. = FALSE)
          }
          u
        },
        sum(x[ok] * ww[i][ok]) / sum(ww[i][ok]))
    }
    row
  }))
  rownames(out) <- NULL
  out
}

#' Merge a group of trade objects into one coarse corridor
#' @noRd
.agg_trade_merge <- function(objs, gs, level, pair) {
  base <- objs[[1L]]
  # a merged route would need one weather series for several
  wx <- Filter(function(o) .hasSlot(o, "weather") && nrow(o@weather) > 0, objs)
  if (length(wx)) {
    stop("trade '", wx[[1L]]@name, "' carries weather factors on its routes; ",
         "aggregating such routes is not supported.", call. = FALSE)
  }
  bind <- function(slot) {
    parts <- lapply(objs, function(o) {
      v <- methods::slot(o, slot)
      if (is.data.frame(v) && nrow(v)) v else NULL
    })
    parts <- parts[!vapply(parts, is.null, logical(1))]
    if (!length(parts)) return(methods::slot(base, slot))
    do.call(rbind, parts)
  }

  # Corridor capacity weights the intensive quantities, the way a cluster's
  # `p_nom` weights an aggregated line.
  #
  # One size per corridor, from `@capacity` first: `@trade$ava.up` is an
  # absolute FLOW bound that many models never set, while the rating lives in
  # the region-free `@capacity`. Weighting by an absent `ava.up` collapsed the
  # weights and made the "capacity-weighted" means unweighted.
  sz <- vapply(objs, function(o) {
    cap <- methods::slot(o, "capacity")
    v <- if (is.data.frame(cap) && nrow(cap))
      suppressWarnings(as.numeric(unlist(
        cap[intersect(c("cap.fx", "cap.up", "stock"), names(cap))]))) else
          numeric(0)
    v <- v[is.finite(v) & v > 0]
    if (length(v)) return(max(v))
    trd <- methods::slot(o, "trade")
    v <- if (is.data.frame(trd) && nrow(trd) && "ava.up" %in% names(trd))
      suppressWarnings(as.numeric(trd$ava.up)) else numeric(0)
    v <- v[is.finite(v) & v > 0]
    if (length(v)) max(v) else NA_real_
  }, numeric(1))
  if (all(is.na(sz))) sz[] <- 1
  sz[is.na(sz)] <- stats::median(sz, na.rm = TRUE)

  tr <- bind("trade")
  w <- NULL
  if (is.data.frame(tr) && nrow(tr) && "ava.up" %in% names(tr)) {
    v <- tr$ava.up
    if (!"ava.up" %in% names(tr) || all(is.na(v))) v <- rep(NA_real_, nrow(tr))
    ok <- !is.na(tr$src) & !is.na(tr$dst)
    if (any(ok)) {
      w <- stats::aggregate(list(.agg_w = v[ok]),
                            by = list(src = tr$src[ok], dst = tr$dst[ok]),
                            FUN = function(z) sum(z, na.rm = TRUE))
    }
  }

  out <- base
  out@name <- paste0(.agg_trade_prefix(base), "_", pair$src[1], "__",
                     pair$dst[1])
  # The DECLARED directions, mapped up -- not both. Adding the reverse
  # unconditionally turned a one-way pipeline into a two-way interconnector.
  dir_rt <- do.call(rbind, lapply(objs, function(o) {
    rt <- methods::slot(o, "routes")
    if (!is.data.frame(rt) || !nrow(rt)) return(NULL)
    sc <- .agg_map_codes(as.character(rt$src), gs, level)
    dc <- .agg_map_codes(as.character(rt$dst), gs, level)
    keep <- !is.na(sc) & !is.na(dc) & sc != dc
    if (!any(keep)) return(NULL)
    data.frame(src = sc[keep], dst = dc[keep], stringsAsFactors = FALSE)
  }))
  out@routes <- if (is.null(dir_rt)) pair else unique(dir_rt)
  rownames(out@routes) <- NULL
  for (sl in c("trade", "aeff", "varom")) {
    methods::slot(out, sl) <- .agg_pair_slot(bind(sl), gs, level, w)
  }
  # Impedances of parallel circuits combine as 1/x_eq = sum(1/x_i) -- the rule
  # `.kvl_lines()` states in its own refusal -- not as a mean, which the
  # generic recast would give and which is wrong by roughly the number of
  # circuits. Recomputed from the source rows, grouped the way the recast
  # grouped them.
  trd <- methods::slot(out, "trade")
  srcr <- bind("trade")
  for (col in intersect(c("reactance", "resistance"), names(trd))) {
    if (!is.data.frame(srcr) || !nrow(srcr) || !col %in% names(srcr)) next
    x <- suppressWarnings(as.numeric(srcr[[col]]))
    ok <- is.finite(x) & x > 0
    if (!any(ok)) next
    kc <- intersect(c("vintage", "cluster", "year", "timeslice"), names(trd))
    gid <- function(d, sc, dc) do.call(paste, c(
      list(as.character(d[[sc]]), as.character(d[[dc]])),
      lapply(kc, function(k) as.character(d[[k]])), list(sep = "
")))
    a <- gid(data.frame(
      s = .agg_map_codes(as.character(srcr$src), gs, level),
      d = .agg_map_codes(as.character(srcr$dst), gs, level),
      srcr[, kc, drop = FALSE], stringsAsFactors = FALSE), "s", "d")
    par <- tapply(x[ok], a[ok], function(v) 1 / sum(1 / v))
    hit <- match(gid(trd, "src", "dst"), names(par))
    trd[[col]][!is.na(hit)] <- unname(par[hit[!is.na(hit)]])
  }
  methods::slot(out, "trade") <- trd
  # A trade cost is a rate borne by each ENDPOINT, so weight each corridor's
  # rate by that corridor's size at the regions it touches. Unweighted, a 5 MW
  # spur counted as much as a 500 MW link.
  ends <- do.call(rbind, lapply(seq_along(objs), function(i) {
    rt <- methods::slot(objs[[i]], "routes")
    if (!is.data.frame(rt) || !nrow(rt)) return(NULL)
    data.frame(region = unique(c(as.character(rt$src), as.character(rt$dst))),
               .agg_w = sz[[i]], stringsAsFactors = FALSE)
  }))
  rw <- if (is.null(ends)) NULL else
    stats::aggregate(list(.agg_w = ends$.agg_w),
                     by = list(region = ends$region), FUN = sum)
  for (sl in c("invcost", "fixom")) {
    methods::slot(out, sl) <- .agg_slot(bind(sl), gs, level, rw,
                                        character(0))
  }
  # `@capacity` and `@vintage` carry no geography: without this they kept only
  # the first corridor's values (capacity) or came back empty (vintage).
  for (sl in c("capacity", "vintage")) {
    n <- vapply(objs, function(o) {
      v <- methods::slot(o, sl)
      if (is.data.frame(v)) nrow(v) else 0L
    }, integer(1))
    methods::slot(out, sl) <- .agg_keyed_slot(bind(sl), rep(sz, n))
  }
  if (length(objs) > 1L) {
    out@desc <- paste0(base@desc, " (merged from ", length(objs),
                       " corridors)")
  }
  out
}

# -- the driver -------------------------------------------------------------- #

#' Aggregate a model to a coarser set of regions
#'
#' Build a smaller model from a finer one by collapsing its regions onto a
#' coarser geoframe of a [geoscales::GeoScale]. The result is a model in its
#' own right: it can be interpolated, solved and reported like any other.
#'
#' Every region-keyed slot is recast. Extensive quantities -- capacities,
#' demand, supply availability, import and export limits -- are summed over the
#' regions of each parent. Intensive ones -- efficiencies, availability
#' factors, costs, weather values -- take a weighted mean, so an aggregated
#' value stays within the range of the values it came from. The weight is the
#' object's own size in each region where it carries one; an object that does
#' not -- a weather profile has no size -- is weighted by the geoscale instead,
#' by area or whatever weight it declares. When the weights of a group are all
#' zero the mean is unweighted, which keeps a group of empty regions at their
#' common value rather than undefined.
#'
#' Values with no merged form at all, such as a lifetime or a levy rate, are
#' copied, and a difference between regions stops the aggregation unless
#' `resolve_conflicts` says otherwise.
#'
#' Trade is different: a trade object is one region pair, so corridors that
#' land inside a single parent region become internal and are dropped, and the
#' rest merge -- their capacities add, and their loss factors take the
#' capacity-weighted mean. Corridors merge only when they agree on commodity
#' and on cluster structure, so tranched and untranched routes stay apart.
#'
#' @param object A `model`.
#' @param geoscale A [geoscales::GeoScale] whose finest geoframe contains the
#'   model's regions. `NULL` (default) uses the model's own.
#' @param level Name of the target geoframe, coarser than the model's regions.
#' @param clusters `NULL` (default) collapses each coarse region to one value.
#'   Otherwise a list keyed by process group (see [get_process_groups()]) that
#'   keeps some of the spread instead -- see the section below. A group that is
#'   not named is aggregated plainly, so clustering is opted into one family at
#'   a time.
#' @param dryrun Return a plan instead of aggregating: the geoframe each
#'   region-keyed slot sits at and what will happen to it (rolled up, carried,
#'   kept, or refused), the `copy` columns that disagree inside a target
#'   region, each corridor's fate, the clustering each family resolves to, the
#'   objects whose `@geoframe` will be cleared, and whether the call is ready.
#'   Computed by the same helpers the aggregation itself uses, so the plan and
#'   the call cannot disagree about the geography; it collects the refusals
#'   that would otherwise be raised one at a time.
#' @param max_clusters A ceiling on the number of clusters **per coarse
#'   region**, the readable alternative to `clusters`: `max_clusters = 3` is
#'   "at most three clusters in every `level` region", for every family.
#'   `list(EWIN = 3, SUP_BIO = 2)` sets it per family, with `all = 3` as the
#'   blanket that a family key overrides. Inside each coarse region the number
#'   is chosen by the best average silhouette over `2 .. min(max, regions)`,
#'   and falls back to 1 -- that region plainly aggregated -- where there is
#'   nothing to separate: one region, or no candidate parameter that varies.
#'   A cap is satisfied by 1, so that is reported rather than refused. Not for
#'   a corridor family, whose parts are coarse pairs and not regions: a
#'   blanket skips those, and naming one is refused. A family may not appear
#'   in both `clusters` and `max_clusters`.
#' @param as With `clusters`, the shape of the result: `"clusters"` (default)
#'   gives one object per family, region variants becoming
#'   `technology@cluster` entries; `"objects"` gives one object per
#'   (family x cluster), named with the cluster's label (`ECOA_W1`), each
#'   keeping its own clusters. Same LP either way -- what differs is how
#'   results are keyed.
#' @param name Name for the aggregated model. `NULL` (default) appends
#'   `level` to the source model's name.
#' @param resolve_conflicts What to do with a value that has no merged form,
#'   such as a lifetime or a levy rate. `FALSE` (default) stops, naming the
#'   object, the column and the regions that disagree. `"force"` (or `TRUE`)
#'   takes their mean; `"drop"` leaves the merged value unset, so the parameter
#'   falls back to its default rather than to a fabricated number. Both warn
#'   and record what was resolved in each object's `@misc$aggregation`.
#' @param verbose Report what was aggregated, merged and dropped.
#' @param .trade_parts internal; a named vector mapping trade names to a part
#'   label, appended to the merge key so corridors in different parts stay
#'   separate instead of collapsing into one merged object.
#'
#' @section Keeping the spread as clusters:
#' Collapsing a zone's regions to one average technology throws away the
#' difference between its cheap sites and its dear ones, and a model that can
#' no longer see that difference builds the average everywhere. `clusters`
#' keeps some of it: the fine regions are grouped into `k` connected clusters
#' and carried into `technology@cluster`, one parallel sub-process each, with
#' its own capacity, availability and costs.
#'
#' Settings are **per technology family**, because one `k` for the model is
#' meaningless -- a coal fleet groups on cost and efficiency, a wind fleet on
#' resource quality and profile shape:
#'
#' ```r
#' get_process_groups(mod)                                   # what can be merged
#' process_cluster_sweep(mod, "ECOA", level = "zone")     # where its structure is
#' aggregate_model_regions(
#'   mod, level = "zone",
#'   clusters = list(ECOA = list(k = 3, features = c("invcost", "eff")),
#'                   EWIN = list(k = 8, features = wind_shape)))
#' ```
#'
#' Each element is a list with `k` and optionally `features`; a bare number is
#' shorthand for `list(k = n)`. A bare number for the whole argument is
#' accepted only when the model has ONE group. `k = "auto"` picks the best
#' average silhouette, which is a rule rather than an answer -- sweep and look
#' instead.
#'
#' `k` runs from the number of coarse regions (one cluster each -- exactly what
#' `clusters = NULL` gives) to the number of fine regions (1:1, nothing
#' averaged, which on a model whose fine regions already pool inside each
#' coarse region reproduces the fine objective exactly). Clusters cannot
#' straddle a coarse region.
#'
#' Because of that constraint the partition is already independent inside each
#' coarse region, and `k` is only a decision about how one global budget is
#' shared out. `max_clusters` states the same thing the other way round and is
#' usually the easier dial: a ceiling per coarse region, with the number below
#' it chosen per region.
#'
#' A family that ALREADY has clusters -- wind by site grade -- keeps them: the
#' two groupings compose, `GOOD` in `W1` becoming `GOOD_W1`.
#'
#' @return A `model` declared over the coarser regions, carrying the pruned
#'   geoscale. With `clusters`, the grouping is attached and readable with
#'   [model_clusters()].
#'
#' @seealso [subset_model_regions()], which takes a sub-territory at the
#'   model's own resolution instead of coarsening the whole of it;
#'   [get_process_groups()], [process_cluster_sweep()], [model_clusters()].
#' @export
#' @examples
#' repo <- newRepository(
#'   "mini",
#'   newCommodity("COA", unit = "MWh"),
#'   newCommodity("ELC", unit = "MWh", timeframe = "ANNUAL"),
#'   newSupply("SUP_COA", commodity = "COA", unit = "MWh",
#'             supply = data.frame(cost = 1)),
#'   newTechnology("ECOA", input = list(comm = "COA", unit = "MWh"),
#'                 output = list(comm = "ELC", unit = "MWh"),
#'                 units = list(capacity = "MW", activity = "MWh"),
#'                 cap2act = 8760, invcost = list(invcost = 100),
#'                 olife = list(olife = 30)),
#'   newDemand("DEM", commodity = "ELC", unit = "MWh",
#'             demand = data.frame(region = c("W1", "W2"), year = 2020, demand = 10))
#' )
#' mod <- newModel("MINI", data = repo, calendar = en_calendars$annual,
#'                 region = c("W1", "W2"), horizon = en_horizons$Y2020_2060_by_5)
#'
#' # roll the two regions up into the zone they share
#' agg <- aggregate_model_regions(mod, geoscale = topia$geoscales$squares,
#'                                level = "zone")
#' get_region(agg)
aggregate_model_regions <- function(object, geoscale = NULL, level,
                                    clusters = NULL,
                                    max_clusters = NULL,
                                    as = c("clusters", "objects"),
                                    name = NULL,
                                    resolve_conflicts = FALSE,
                                    dryrun = FALSE,
                                    verbose = isVerbose(),
                                    .trade_parts = NULL) {
  stopifnot(inherits(object, "model"))
  # validated here so a bad value is refused even when nothing conflicts
  resolve_conflicts <- .agg_resolve_mode(resolve_conflicts)
  as <- match.arg(as)
  if (isTRUE(dryrun)) {
    check_package("geoscales")
    gsd <- geoscale %||% tryCatch(object@config@geoscale,
                                  error = function(e) NULL)
    if (is.null(gsd) || !is_geoscale(gsd)) {
      stop("no geoscale: pass `geoscale=`, or attach one with setGeoscale().",
           call. = FALSE)
    }
    return(.agg_plan(object, gsd, level = level, clusters = clusters,
                     max_clusters = max_clusters))
  }
  if (!is.null(clusters) || !is.null(max_clusters)) {
    return(.cl_cluster_model(object, geoscale = geoscale, level = level,
                             clusters = clusters, max_clusters = max_clusters,
                             as = as, name = name, verbose = verbose))
  }
  check_package("geoscales")
  # Weather values are mean-aggregated below, and a mean does not commute
  # with a nonlinear transform: transform(mean(stream)) != mean(transform).
  # Refuse rather than silently distort; materialize first if aggregation of
  # the derived series is what is wanted.
  .assert_no_weather_transforms(object)
  gs <- geoscale
  if (is.null(gs)) gs <- tryCatch(object@config@geoscale, error = function(e) NULL)
  if (is.null(gs) || !is_geoscale(gs)) {
    stop("no geoscale: pass `geoscale=`, or attach one to the model with ",
         "setGeoscale().", call. = FALSE)
  }
  frames <- geoscales::geoscale_geoframes(gs)
  if (!isTRUE(level %in% frames)) {
    stop("`level` = \"", level, "\" is not a geoframe of the geoscale; ",
         "one of: ", paste(frames, collapse = ", "), call. = FALSE)
  }
  fine <- geoscales::geoscale_geoframes(gs, finest = TRUE)
  if (identical(level, fine)) {
    stop("`level` = \"", level, "\" is the geoscale's finest geoframe; ",
         "there is nothing to aggregate.", call. = FALSE)
  }

  regions <- as.character(object@config@region)
  regions <- regions[!is.na(regions) & nzchar(regions)]
  atoms <- as.character(geoscales::geoscale_regions(gs, fine))
  unknown <- setdiff(regions, atoms)
  if (length(unknown) > 0L) {
    stop(length(unknown), " of the model's ", length(regions), " region(s) ",
         "are not atoms of the geoscale, so their data would be dropped ",
         "silently: ", paste(utils::head(unknown, 6), collapse = ", "),
         if (length(unknown) > 6) ", ..." else "",
         ". The geoscale must be keyed the way the model is.", call. = FALSE)
  }

  coarse <- unique(stats::na.omit(.agg_map_codes(regions, gs, level)))
  if (isTRUE(verbose)) {
    .say("Aggregating ", length(regions), " region(s) to ", length(coarse),
            " at `", level, "`")
  }

  # Every repository, not just the first: `add()` APPENDS a repository rather
  # than growing one, so a model built up object by object keeps its later
  # objects out of `@data[[1]]`. Reading only that one left them declared over
  # the FINE regions in a model whose regions are now coarse -- silently, and
  # the result solved a different problem than it looked like.
  objs <- .cl_all_objects(object)
  cls <- vapply(objs, function(o) class(o)[1], "")
  out <- list()

  # A `weather` object may sit ABOVE the atom layer: one adm1 profile shared by
  # its adm2 children (mWeatherRegionAt). The recast below keys on the FINEST
  # leaftable column, so such an object matches nothing and the aggregation
  # dies with "no rows of `x` matched the Geoscale's atoms". Three cases:
  #   * at the atoms          -> mean-aggregate, as before
  #   * already AT `level`    -> nothing to aggregate; pass it through untouched
  #   * anywhere else (an intermediate frame, or coarser than `level`)
  #                           -> refuse; recasting between two non-atom frames
  #                              needs a level-aware crosswalk we do not have
  target_codes <- as.character(geoscales::geoscale_regions(gs, level))
  .wx_level_case <- function(o) {
    if (!methods::is(o, "weather")) return("agg")
    r <- unique(c(as.character(methods::slot(o, "region")),
                  if (.hasSlot(o, "weather") &&
                      is.data.frame(o@weather) &&
                      "region" %in% names(o@weather))
                    as.character(o@weather$region)))
    r <- r[!is.na(r) & nzchar(r)]
    if (length(r) == 0) return("agg")          # wildcard: broadcasts either way
    if (all(r %in% atoms)) return("agg")
    if (all(r %in% target_codes)) return("keep")
    "refuse"
  }

  # -- weather: preserved, not averaged -------------------------------------
  # By ruling nothing is averaged by default, because the weight a VRE series
  # needs is the land available for that grade in that province -- a
  # (region, cluster) quantity a geoscale cannot carry. The series and
  # everything sharing their variant labels are promoted instead: the province
  # becomes part of the label and no value is touched.
  lt_par <- as.data.frame(geoscales::geoscale_leaftable(gs))
  par_of <- stats::setNames(as.character(lt_par[[level]]),
                            as.character(lt_par[[geoscales::geoscale_leaf_column(gs)]]))
  wx_seed <- names(objs)[vapply(objs, function(o)
    methods::is(o, "weather"), logical(1))]
  wx_seed <- wx_seed[vapply(objs[wx_seed], function(o)
    identical(.wx_level_case(o), "agg"), logical(1))]
  promoted <- list()
  if (length(wx_seed)) {
    grp <- .agg_wx_closure(objs, wx_seed)
    used <- character()
    own_used <- list()
    for (nm in grp) {
      r <- .agg_promote_object(objs[[nm]], par_of)
      promoted[[nm]] <- r$object
      own_used[[nm]] <- r$pairs
      used <- c(used, r$used)
    }
    used <- unique(used)
    all_pairs <- unique(do.call(rbind, c(own_used, list(
      data.frame(cluster = character(), region = character(),
                 stringsAsFactors = FALSE)))))
    for (nm in grp) {
      own <- own_used[[nm]]
      if (is.null(own) || !nrow(own)) own <- all_pairs
      promoted[[nm]] <- .agg_wx_sync_roster(
        promoted[[nm]], used, tier_slots = .COMMODITY_TIER_SLOTS, own = own)
      .agg_wx_reserve_check(promoted[[nm]])
    }
    if (isTRUE(verbose)) {
      .say("Weather preserved: ", length(grp), " object(s) carry ",
           length(used), " variant(s) (", paste(utils::head(grp, 6),
           collapse = ", "), if (length(grp) > 6) ", ..." else "", ")")
    }
  }

  # -- objects that span regions: the object stays, its data moves ------------
  for (i in which(cls != "trade")) {
    o <- objs[[i]]
    nm_i <- tryCatch(as.character(o@name)[1], error = function(e) NA_character_)
    if (!is.na(nm_i) && nm_i %in% names(promoted)) {
      # already at the coarse regions, as variants
      out[[nm_i]] <- promoted[[nm_i]]
      next
    }
    case <- .wx_level_case(o)
    if (identical(case, "refuse")) {
      r <- unique(c(as.character(methods::slot(o, "region")),
                    as.character(o@weather$region)))
      r <- r[!is.na(r) & nzchar(r)]
      stop("weather '", o@name, "' is declared at region(s) that are neither ",
           "atoms of the geoscale nor members of `level` = \"", level, "\": ",
           paste(utils::head(sort(unique(r)), 5), collapse = ", "),
           ".
Aggregating between two non-atom levels needs a level-aware ",
           "crosswalk that `aggregate_model_regions()` does not have. Declare ",
           "the profile at the model's finest regions, or aggregate to the ",
           "level it already sits at.", call. = FALSE)
    }
    if (identical(case, "keep")) {
      # already at the target level -- nothing to aggregate
      out[[o@name]] <- o
      next
    }
    # one object, one scale: the per-class method owns the rest
    o <- recast_object(o, scale = gs, target = level, as = "merge",
                       regions = regions,
                       resolve_conflicts = resolve_conflicts)
    out[[o@name]] <- o
  }

  # -- trade: merge the corridors that survive -------------------------------
  tr <- objs[cls == "trade"]
  pairs <- lapply(tr, .agg_trade_pair, gs = gs, level = level)
  internal <- vapply(pairs, is.null, logical(1))
  keys <- rep(NA_character_, length(tr))
  for (i in which(!internal)) keys[i] <- .agg_trade_key(tr[[i]], pairs[[i]])

  n_merged <- 0L
  # Two different keys routinely mint the SAME name: the name carries only the
  # prefix and the coarse pair, while the key also separates commodity and
  # tranche structure -- so two differently-tranched corridors between one
  # pair collide by construction. Overwriting one corridor with another is the
  # worst failure this file could have, and refusing would make a legal model
  # un-aggregatable, so disambiguate. Keys are sorted first, so the suffix a
  # corridor gets does not depend on the order the objects were declared in.
  # Corridor grouping sub-partitions the merge classes: a part becomes its own
  # merged object instead of every corridor between a coarse pair becoming
  # one. Appending to the key rather than replacing it keeps every separation
  # the key already makes, so `k` at its floor is plain aggregation exactly.
  if (!is.null(.trade_parts)) {
    sub <- unname(.trade_parts[names(tr)])
    keys <- ifelse(is.na(keys) | is.na(sub), keys, paste(keys, sub, sep = "##"))
  }
  kk <- sort(unique(stats::na.omit(keys)))
  merged <- lapply(kk, function(k) {
    idx <- which(keys == k)
    if (length(idx) > 1L) n_merged <<- n_merged + length(idx)
    o <- .agg_trade_merge(tr[idx], gs, level, pairs[[idx[1L]]])
    # A grouped corridor carries its part in the name: `_G1` is the
    # lowest-loss part of that coarse pair. Meaningful and stable, unlike the
    # positional suffix the collision guard would otherwise assign, which
    # depends on how the keys happened to sort.
    sfx <- sub("^.*##", "", k)
    if (grepl("##", k) && grepl("_G[0-9]+$", sfx)) {
      o@name <- paste0(o@name, regmatches(sfx, regexpr("_G[0-9]+$", sfx)))
    }
    o
  })
  nms <- vapply(merged, function(o) o@name, character(1))
  dup <- nms %in% nms[duplicated(nms)]
  if (any(dup)) {
    for (n in unique(nms[dup])) {
      i <- which(nms == n)
      nms[i] <- paste0(n, "_", seq_along(i))
    }
    if (isTRUE(verbose)) {
      .say("Trade: ", sum(dup), " corridor(s) shared a coarse name and ",
              "were suffixed; they differ in commodity or tranche structure")
    }
  }
  for (i in seq_along(merged)) {
    merged[[i]]@name <- nms[i]
    out[[nms[i]]] <- merged[[i]]
  }
  if (isTRUE(verbose)) {
    .say("Trade: ", length(tr), " corridor(s) -> ",
            sum(!is.na(unique(keys))), " (", sum(internal),
            " became internal, ", n_merged, " merged)")
  }

  res <- object
  res@name <- name %||% paste0(object@name, "_", level)
  # flattened to ONE repository, since that is where every object went. `[1]`
  # not `list([[1]])`: the list is NAMED and expand_variants() reads
  # `names(object@data)[i]`.
  res@data <- object@data[1]
  res@data[[1]]@data <- lapply(out, .agg_fix_geoframe, gs = gs, level = level)
  res@config@region <- coarse
  res@config@geoscale <- geoscales::prune_geoscale(gs, level)
  res
}

#' Re-read `@geoframe` against the aggregated model
#'
#' `@geoframe` names the geoframe an object's regions are expressed at. After
#' aggregation those regions are the model's OWN, so a declaration at the
#' target geoframe or finer no longer says anything and is cleared -- left in
#' place it contradicts the regions beside it, and at the coarsest level it
#' names a geoframe the pruned geoscale no longer has. A declaration COARSER
#' than the target survives the pruning and is kept.
#' @noRd
.agg_fix_geoframe <- function(obj, gs, level) {
  if (!isS4(obj) || !.hasSlot(obj, "geoframe")) return(obj)
  f <- as.character(methods::slot(obj, "geoframe"))
  f <- f[!is.na(f) & nzchar(f)]
  if (!length(f)) return(obj)
  rk <- geoscales::geoscale_rank(gs, f[1L])
  rk_t <- geoscales::geoscale_rank(gs, level)
  if (is.na(rk) || is.na(rk_t) || rk < rk_t) return(obj)
  methods::slot(obj, "geoframe") <- character()
  obj
}


# ---------------------------------------------------------------------------
# (was R/get_region.R, merged 2026-09-20)
# ---------------------------------------------------------------------------

#' Collect the regions an object operates in
#'
#' Generic, reflective accessor that walks every slot of an S4 model object
#' (except `misc`) and gathers the regions it refers to. Regions are read from:
#'   * any atomic slot named `region`, `src`, or `dst`, and
#'   * the `region`, `src`, and `dst` columns of any `data.frame` slot.
#'
#' The result is the set of unique, non-missing, non-empty region labels. The
#' function is intentionally schema-agnostic so it keeps working as region
#' information is added to classes that do not yet carry an explicit `@region`
#' slot (e.g. `import` / `export`).
#'
#' @param object a model object (S4) such as `technology`, `storage`, `trade`,
#'   `import`, or `export`.
#'
#' @returns a character vector of region labels (possibly empty).
#'
#' @family model
#' @export
#' @examples
#' topia_elc <- topia$modules$electricity
#' mod <- newModel("TOPIA", data = topia_elc$repo,
#'                 calendar = topia$modules$calendars$d365_h24_1dps,
#'                 region = topia_elc$regions,
#'                 horizon = topia$modules$horizons$BY2025_50_by10,
#'                 discount = 0.05)
#' mod <- setGeoscale(mod, topia_elc$geoscale)
#' get_region(mod)
get_region <- function(object) {
  if (!isS4(object)) {
    return(character(0))
  }
  # A model declares its regions on `@config`, not on a slot of its own, so the
  # reflective walk below finds nothing there. Its declared regions are the
  # answer a caller wants, and reading them should not require `@config@region`.
  if (methods::.hasSlot(object, "config")) {
    cfg <- methods::slot(object, "config")
    if (isS4(cfg) && methods::.hasSlot(cfg, "region")) {
      out <- as.character(methods::slot(cfg, "region"))
      return(unique(out[!is.na(out) & nzchar(out)]))
    }
  }
  keys <- c("region", "src", "dst")
  out <- character(0)
  for (sn in .instance_slots(object)) {
    if (identical(sn, "misc")) next
    v <- methods::slot(object, sn)
    if (is.data.frame(v)) {
      for (cc in intersect(keys, colnames(v))) {
        out <- c(out, as.character(v[[cc]]))
      }
    } else if (is.atomic(v) && sn %in% keys) {
      out <- c(out, as.character(v))
    }
  }
  out <- out[!is.na(out) & nzchar(out)]
  unique(out)
}

# Guard: error if any region referenced in the model's objects is not declared.
# `model@data` is a list of repositories (or bare objects); regions are gathered
# reflectively via `get_region()` (covers region / src / dst, atomic or
# data.frame). NA / "" entries are wildcards ("all declared regions") and are
# ignored. Run early in `interp_mod()` so a stray region fails fast with a clear
# message rather than as an out-of-domain error in a solver writer.
.check_declared_regions <- function(model, declared, hier = NULL) {
  declared <- as.character(declared)
  declared <- declared[!is.na(declared) & nzchar(declared)]
  used <- character(0)
  all_objs <- list()
  for (rp in model@data) {
    objs <- if (methods::is(rp, "repository")) rp@data else list(rp)
    for (o in objs) {
      used <- c(used, get_region(o))
      all_objs[[length(all_objs) + 1L]] <- o
    }
  }
  .check_declared_geoframes(all_objs, hier)
  undeclared <- setdiff(unique(used), declared)
  if (length(undeclared) > 0) {
    stop(
      "The model references undeclared region(s): ",
      paste(sort(undeclared), collapse = ", "),
      ".\nDeclare them in the model's regions (config/settings) or remove them ",
      "from the affected objects' data.",
      call. = FALSE
    )
  }
  invisible(TRUE)
}

# Guard: an object that DECLARES `@geoframe` may only name regions of that
# level. Without the declaration the level is derived from the codes and any
# mixture is legal (a national profile with one region overriding it); with it,
# a code from another level is a typo or a misreading -- `geoframe = "nation"`
# with `region = "R1"` reads as "this object is national" while naming a state,
# and the two cannot both be true. Raised here so it fails at the same point as
# an undeclared region, with the object named.
#' @noRd
.check_declared_geoframes <- function(objs, hier) {
  if (is.null(hier) || length(objs) == 0) {
    return(invisible(TRUE))
  }
  bad <- character(0)
  for (o in objs) {
    lv <- .obj_geoframe(o)
    if (is.na(lv)) next
    nm <- tryCatch(as.character(o@name), error = function(e) "<unnamed>")
    if (!lv %in% hier$levels) {
      bad <- c(bad, sprintf(
        "%s \"%s\": `geoframe = \"%s\"` is not a level of the model's ",
        class(o)[1], nm, lv))
      bad[length(bad)] <- paste0(bad[length(bad)], "geoscale (it has: ",
                                 paste(hier$levels, collapse = ", "), ")")
      next
    }
    members <- .geo_level_regions(hier, lv)
    codes <- get_region(o)
    off <- setdiff(codes, members)
    # a code the geoscale does not know at all is the business of the
    # undeclared-region guard below, which names it better
    off <- off[off %in% hier$region]
    if (length(off) == 0) next
    bad <- c(bad, sprintf(
      "%s \"%s\": `geoframe = \"%s\"` but names region(s) %s, which belong to %s",
      class(o)[1], nm, lv,
      paste0("\"", sort(off), "\"", collapse = ", "),
      paste0("\"", unique(unname(.geo_level_of(hier)[off])), "\"",
             collapse = ", ")))
  }
  if (length(bad) == 0) {
    return(invisible(TRUE))
  }
  stop("Region(s) inconsistent with a declared `@geoframe`:\n   ",
       paste(bad, collapse = "\n   "),
       "\nName regions of the declared level, or drop `@geoframe` to have the ",
       "level derived from the regions themselves.", call. = FALSE)
}

#' Collect the weather objects an object refers to
#'
#' Reflective accessor that walks every slot of an S4 model object (except
#' `misc`) and gathers the names in any `weather` column. A `technology`,
#' `storage` or `supply` links to a weather profile by name; the profile itself
#' is a separate `weather` object in the repository.
#'
#' @param object a model object (S4) such as `technology`, `storage` or `supply`.
#'
#' @returns a character vector of weather object names (possibly empty).
#'
#' @family model
#' @export
#' @examples
#' # the weather series a process is linked to, read from its own slots
#' topia_elc <- topia$modules$electricity
#' get_weather(getObject(topia_elc$repo, name = "EWIN", drop = TRUE))
#'
#' # a process with no weather link reports none
#' get_weather(getObject(topia_elc$repo, name = "ECOA", drop = TRUE))
get_weather <- function(object) {
  if (!isS4(object)) {
    return(character(0))
  }
  out <- character(0)
  for (sn in .instance_slots(object)) {
    if (identical(sn, "misc")) next
    v <- methods::slot(object, sn)
    if (is.data.frame(v) && "weather" %in% colnames(v)) {
      out <- c(out, as.character(v[["weather"]]))
    }
  }
  out <- out[!is.na(out) & nzchar(out)]
  unique(out)
}

# Guard: error if a weather profile referenced by name has no object behind it.
#
# `collect_set_elements()` builds the `weather` set from the REFERENCES, not
# from the declared objects, so a dangling name enters the set, contributes no
# `pWeather` rows, and the availability limit it carries is dropped without
# error -- the process then runs unconstrained.
.check_declared_objects <- function(model) {
  declared <- character(0)
  used <- list()
  for (rp in model@data) {
    objs <- if (methods::is(rp, "repository")) rp@data else list(rp)
    for (o in objs) {
      if (methods::is(o, "weather")) declared <- c(declared, o@name)
      w <- get_weather(o)
      if (length(w) > 0) {
        used[[length(used) + 1L]] <- data.frame(
          object = .object_label(o), weather = w, stringsAsFactors = FALSE)
      }
    }
  }
  if (length(used) == 0L) {
    return(invisible(TRUE))
  }
  used <- do.call(rbind, used)
  miss <- used[!used$weather %in% declared, , drop = FALSE]
  if (nrow(miss) > 0L) {
    by_w <- tapply(miss$object, miss$weather, function(x)
      paste(unique(x), collapse = ", "))
    stop(
      "The model references weather object(s) that are not in the repository: ",
      paste(sprintf("%s (from %s)", names(by_w), by_w), collapse = "; "),
      ".\nAdd them with `add()`, or remove the reference from the affected ",
      "objects' `weather` slot. A dangling reference does not fail on its own: ",
      "the availability limit it carries is silently dropped.",
      call. = FALSE
    )
  }
  invisible(TRUE)
}

# A technology may not take and give the same commodity: its input and output
# tables are keyed on the commodity, so one name on both sides is one row
# asked to be two. A store or a trade route is the object for a commodity that
# comes out as it went in.
#' @noRd
.check_in_out_commodity <- function(model) {
  bad <- list()
  for (rp in model@data) {
    objs <- if (methods::is(rp, "repository")) rp@data else list(rp)
    for (o in objs) {
      if (!methods::is(o, "technology")) next
      both <- intersect(.nonblank(.slot_col(o, "input", "comm")),
                        .nonblank(.slot_col(o, "output", "comm")))
      if (length(both) > 0L) {
        bad[[length(bad) + 1L]] <- sprintf("%s: %s", .object_label(o),
                                           paste(sort(both), collapse = ", "))
      }
    }
  }
  if (length(bad) > 0L) {
    stop(
      "A technology cannot have the same commodity as input and output: ",
      paste(unlist(bad), collapse = "; "),
      ".\nUse a storage for a commodity kept over time, a trade for one ",
      "moved between regions, or give the output its own commodity.",
      call. = FALSE
    )
  }
  invisible(TRUE)
}

# Guard: error if a technology's `geff` names an input group that no commodity
# belongs to.
#
# `@group` itself is optional -- groups are collected from the `group` column of
# `@input` / `@output`, and a model with the same groups declared and undeclared
# gives an identical answer -- so membership, not declaration, is what can be
# checked. A `geff` row for an empty group builds a group-efficiency constraint
# over no commodities, making the problem infeasible; the solver reports only
# "PROBLEM HAS NO PRIMAL FEASIBLE SOLUTION", which does not name the group.
.check_group_members <- function(model) {
  bad <- list()
  for (rp in model@data) {
    objs <- if (methods::is(rp, "repository")) rp@data else list(rp)
    for (o in objs) {
      if (!methods::is(o, "technology")) next
      ge <- methods::slot(o, "geff")
      if (!is.data.frame(ge) || !"group" %in% colnames(ge)) next
      used <- .nonblank(ge[["group"]])
      if (length(used) == 0L) next
      members <- unique(c(.slot_col(o, "input", "group"),
                          .slot_col(o, "output", "group")))
      orphan <- setdiff(used, members)
      if (length(orphan) > 0L) {
        bad[[length(bad) + 1L]] <- sprintf("%s: %s", .object_label(o),
                                           paste(sort(orphan), collapse = ", "))
      }
    }
  }
  if (length(bad) > 0L) {
    stop(
      "The `geff` of the following technology/ies names input group(s) that no ",
      "commodity belongs to: ", paste(unlist(bad), collapse = "; "),
      ".\nPut a commodity in the group via the `group` column of `@input` or ",
      "`@output`, or drop the `geff` row. A group with no members yields an ",
      "infeasible problem, not a wrong one.",
      call. = FALSE
    )
  }
  invisible(TRUE)
}

# Guard: every commodity, timeslice and timeframe an object names must be
# declared -- a commodity object, a timeslice or timeframe of the model's own
# calendar (the declaration calendar: a sampled calendar at interpolation keeps
# only some slices, and the data legitimately names the rest). NA / "" are
# wildcards. On a sampled calendar (year_fraction < 1) an undeclared timeslice
# is a warning: the data names the slices left out of the sample. Declared
# names nobody uses are fine; `.check_unused_names()` warns.
.check_declared_names <- function(model, cal) {
  objs <- .model_objects(model)
  comms <- .nonblank(unlist(lapply(objs, function(o)
    if (methods::is(o, "commodity")) o@name else character(0))))
  frames <- if (!is.null(cal)) names(cal@timeframes) else character(0)
  slices <- if (!is.null(cal)) .nonblank(unlist(cal@timeframes)) else character(0)
  bad <- list()
  note <- function(o, what, x) {
    if (length(x)) bad[[length(bad) + 1L]] <<- data.frame(
      object = .object_label(o), class = class(o)[1], what = what,
      name = sort(x), stringsAsFactors = FALSE)
  }
  for (o in objs) {
    used_c <- character(0); used_f <- character(0)
    for (sn in .instance_slots(o)) {
      if (identical(sn, "misc")) next
      # `@units$comm` holds a UNIT, not a commodity name: the column names the
      # dimension being measured, so a scan for commodity references must skip it
      if (identical(sn, "units")) next
      v <- methods::slot(o, sn)
      if (is.data.frame(v)) {
        for (cc in intersect(c("comm", "acomm"), colnames(v)))
          used_c <- c(used_c, .nonblank(v[[cc]]))
      } else if (is.atomic(v) && sn %in% c("commodity", "comm")) {
        used_c <- c(used_c, .nonblank(v))
      } else if (is.atomic(v) && identical(sn, "timeframe")) {
        used_f <- c(used_f, .nonblank(v))
      }
    }
    note(o, "commodity", setdiff(unique(used_c), comms))
    if (length(frames)) note(o, "timeframe", setdiff(unique(used_f), frames))
    if (length(slices)) note(o, "timeslice", setdiff(.declared_timeslices(o), slices))
  }
  if (!length(bad)) return(invisible(TRUE))
  bad <- do.call(rbind, bad)
  # a model built on a sampled calendar (year_fraction < 1) names the slices
  # outside the sample; dropping their rows is what sampling asks for, so it
  # is reported as an action, not as a condition
  sampled <- !is.null(cal) && isTRUE(cal@year_fraction < 1)
  if (sampled && any(bad$what == "timeslice")) {
    ts <- bad[bad$what == "timeslice", , drop = FALSE]
    .say("sampled calendar \"", cal@name, "\": rows of ",
         length(unique(ts$name)), " timeslice(s) outside it dropped, in ",
         length(unique(ts$object)), " object(s)")
    bad <- bad[bad$what != "timeslice", , drop = FALSE]
    if (!nrow(bad)) return(invisible(TRUE))
  }
  lines <- vapply(split(bad, bad$what), function(d) {
    by_o <- tapply(d$name, d$object, function(x) paste(unique(x), collapse = ", "))
    sprintf("  %s: %s", d$what[1],
            paste(sprintf("%s (in %s)", by_o, names(by_o)), collapse = "; "))
  }, character(1))
  # an undeclared timeframe is answered with the ones the calendar holds
  tf_note <- ""
  bad_tf <- bad$name[bad$what == "timeframe"]
  if (length(bad_tf)) {
    tf_note <- paste0("\nThe calendar \"", cal@name, "\" has the timeframes: ",
                      paste(frames, collapse = ", "), ".")
  }
  stop("The model references undeclared name(s):
", paste(lines, collapse = "
"),
       "
Declare commodities with `newCommodity()` and add them to the model; ",
       "timeslices and timeframes must be in the model's calendar.", tf_note,
       call. = FALSE)
}

# Advisory: declared weathers that no object refers to.
.check_unused_names <- function(model) {
  objs <- .model_objects(model)
  decl_c <- character(0); decl_w <- character(0); used <- character(0); used_w <- character(0)
  for (o in objs) {
    if (methods::is(o, "commodity")) { decl_c <- c(decl_c, o@name); next }
    if (methods::is(o, "weather")) { decl_w <- c(decl_w, o@name); next }
    used_w <- c(used_w, get_weather(o))
    for (sn in .instance_slots(o)) {
      # `@units$comm` is a unit, not a commodity name; see
      # `.check_undeclared_names()`
      if (identical(sn, "units")) next
      v <- methods::slot(o, sn)
      if (is.data.frame(v)) {
        for (cc in intersect(c("comm", "acomm"), colnames(v))) used <- c(used, .nonblank(v[[cc]]))
      } else if (is.atomic(v) && sn %in% c("commodity", "comm")) used <- c(used, .nonblank(v))
    }
  }
  # aggregates and emissions name their members on the commodity itself
  for (o in objs) if (methods::is(o, "commodity"))
    used <- c(used, .slot_col(o, "agg", "comm"), .slot_col(o, "emis", "comm"))
  # (unused commodities are reported by the closure step)
  uw <- setdiff(decl_w, used_w)
  if (length(uw)) warning("Declared but unused weather object", if (length(uw) > 1) "s: " else ": ",
                          paste(sort(uw), collapse = ", "), call. = FALSE)
  invisible(TRUE)
}

.model_objects <- function(model) {
  out <- list()
  for (rp in model@data) {
    objs <- if (methods::is(rp, "repository")) rp@data else list(rp)
    out <- c(out, unname(objs))
  }
  out
}

.slot_col <- function(o, slot, col) {
  v <- tryCatch(methods::slot(o, slot), error = function(e) NULL)
  if (!is.data.frame(v) || !col %in% colnames(v)) return(character(0))
  .nonblank(v[[col]])
}

.nonblank <- function(x) {
  x <- as.character(x)
  unique(x[!is.na(x) & nzchar(x)])
}

# A name for the error message. Every model object has `@name`, but an unnamed
# one would make the message useless, so fall back to the class.
.object_label <- function(o) {
  nm <- tryCatch(as.character(methods::slot(o, "name")), error = function(e) "")
  if (length(nm) != 1L || is.na(nm) || !nzchar(nm)) class(o)[1] else nm
}

# =========================================================================== #
# Cost-slot region guards.
#
# Trade capacity is region-free -- one number per corridor -- but its costs are
# region-indexed, and `eqTradeInv`/`eqTradeEac`/`eqTradeFixom`/`eqTradeRetCost`
# apply the FULL capacity in every region the cost names, with no share factor.
# That is the intended convention (`invcost` is what each endpoint bears), but it
# has two edges a user cannot see:
#
#   * an UNREGIONED row broadcasts to every endpoint, so a two-endpoint
#     corridor is charged twice;
#   * a COARSER geoscale level is charged ONCE at that cell -- not at each
#     child -- which is usually what a national cost datum means, but is a
#     different number from naming the children individually.
#
# Both are reported, not corrected.
#
# The unregioned case is a MESSAGE. It looked like an ambiguity worth refusing
# until the arithmetic was read properly: `invcost` is a RATE PER ENDPOINT, so
# an unregioned row is not a doubled total, it is the rate applied at each end.
# That is also what makes it right -- a corridor over A-B-C-D at 25 each costs
# 100 whole and 50 in a B-C subset, so a partial-region study bears its own
# share instead of the whole corridor. Refusing it would force allocation that
# buys nothing and produces the same numbers.
#
# The coarse-level case was a WARNING while such a cost never reached the
# objective at all. It does now (`mvTotalCost` carries the cells a cost was
# actually declared at), so it is a MESSAGE: legal, meaningful, and worth
# naming only because the arithmetic differs from the per-child form.
#
# Scope is the COST slots only. Trade `@aeff` also has `src`/`dst`, but there
# they are ROUTE SELECTORS -- "NA for every source region on the route" -- not
# a cost attribution, so an NA is meaningful there and stays allowed.
# =========================================================================== #

# Region column of a cost slot, or character(0) when the slot is absent/empty.
.cost_slot_regions <- function(obj, slot) {
  if (!.hasSlot(obj, slot)) return(character(0))
  d <- methods::slot(obj, slot)
  if (!is.data.frame(d) || !nrow(d) || !("region" %in% names(d))) return(character(0))
  as.character(d$region)
}

# `model_regions` = the regions costs can actually accrue in (`.model_regions()`
# in the scenario); `known_regions` additionally carries the geoscale's coarser
# levels. A cost region in the second but not the first is silently free.
.check_cost_regions <- function(model, model_regions, known_regions,
                                slots = c("invcost", "fixom")) {
  model_regions <- as.character(model_regions)
  coarse_hits <- list()
  broadcast <- character(0)

  for (rp in model@data) {
    objs <- if (methods::is(rp, "repository")) rp@data else list(rp)
    for (o in objs) {
      nm <- tryCatch(o@name, error = function(e) NA_character_)
      for (sl in slots) {
        rg <- .cost_slot_regions(o, sl)
        if (!length(rg)) next
        # coarse: named, declared, but not a region costs accrue in
        cs <- setdiff(unique(rg[!is.na(rg)]), model_regions)
        cs <- intersect(cs, as.character(known_regions))
        if (length(cs)) coarse_hits[[length(coarse_hits) + 1L]] <-
          paste0(nm, "@", sl, ": ", paste(sort(cs), collapse = ", "))
        # broadcast: an NA region on a multi-endpoint object (only trade has one)
        if (any(is.na(rg)) && methods::is(o, "trade")) {
          ends <- unique(c(as.character(o@routes$src), as.character(o@routes$dst)))
          ends <- ends[!is.na(ends) & nzchar(ends)]
          if (length(ends) > 1L)
            broadcast <- c(broadcast,
                           paste0(nm, "@", sl, " (", length(ends), " endpoints: ",
                                  paste(sort(ends), collapse = ", "), ")"))
        }
      }
    }
  }

  if (length(coarse_hits)) {
    .say(
      "Cost declared at a coarse geoscale level:\n  ",
      paste(unlist(coarse_hits), collapse = "\n  "),
      "\nThe cost is charged ONCE at that cell rather than at each ",
      "child region, and is discounted at the children's rate. That is ",
      "usually what a national cost datum means -- said here because it is ",
      "a different number from naming the children individually.")
  }
  if (length(broadcast)) {
    .say(
      "Trade cost with no `region` on a multi-endpoint route:\n  ",
      paste(sort(unique(broadcast)), collapse = "\n  "),
      "\nTrade costs are a rate borne by EACH endpoint, so an unregioned ",
      "row applies at every endpoint of the route: a two-region corridor ",
      "at 100 costs 200 in total.\n",
      "  PREFER NAMING THE REGIONS. It is the only form that states what ",
      "you meant, and it lets the rate differ between the ends:\n",
      "    invcost = data.frame(region = c(\"A\", \"B\"), invcost = c(60, 40))\n",
      "  This is reported, not corrected. Unregioned is valid and has one ",
      "real advantage: the rate follows whichever endpoints survive, so a ",
      "SAMPLED sub-model bears its own share rather than the whole corridor ",
      "-- declare a third on a three-node corridor, sample two nodes, and ",
      "two thirds is charged.")
  }
  invisible(NULL)
}


# Multi-level subsetting ------------------------------------------------------
#
# A model may declare an object at a coarser geoscale cell than its regions: a
# commodity with `@geoframe = "zone"` is balanced per zone, and its supply,
# imports and fuel trades are declared on zone codes (TOPIA's COA and GAS).
# Such a code is NOT a region, so judging it by the kept region vector drops
# it, and the surviving processes lose the source they drew on.
#
# Against a subset a coarse code is in one of three states:
#   covered -- every region under it survives: keep it exactly as it is, since
#              it describes the ground the subset holds,
#   split   -- some survive: it cannot be honoured without a rule, and there is
#              no safe default, so the call stops (`.refuse_split_groups()`),
#   outside -- none survive: drop it, as any other out-of-sample object.
#
# No class is exempt from that classification. A coarse weather object keeps
# its own code because `keep_wx` widens the kept set to the ancestors of the
# kept regions, and at a SPLIT group its profile is classified like any other
# declaration and carried unchanged -- a capacity factor is an intensive
# series, not a quantity to apportion.
#' @noRd
.region_group_closure <- function(mod, keep) {
  out <- list(covered = character(0), split = character(0))
  gs <- tryCatch(mod@config@geoscale, error = function(e) NULL)
  if (is.null(gs) || !is_geoscale(gs)) return(out)
  if (!requireNamespace("geoscales", quietly = TRUE)) return(out)
  keep <- as.character(keep)
  frames <- geoscales::geoscale_geoframes(gs)
  if (length(frames) < 2L) return(out)
  finest <- frames[length(frames)]
  lt <- tryCatch(as.data.frame(geoscales::geoscale_leaftable(gs)),
                 error = function(e) NULL)
  if (is.null(lt) || !finest %in% names(lt)) return(out)

  atoms <- as.character(lt[[finest]])
  for (f in setdiff(frames, finest)) {
    if (!f %in% names(lt)) next
    codes <- as.character(lt[[f]])
    for (code in unique(codes[!is.na(codes)])) {
      kids <- unique(atoms[!is.na(codes) & codes == code])
      kids <- kids[!is.na(kids)]
      if (!length(kids)) next
      n_kept <- sum(kids %in% keep)
      if (n_kept == length(kids)) {
        out$covered <- c(out$covered, code)
      } else if (n_kept > 0L) {
        out$split <- c(out$split, code)
      }
    }
  }
  out$covered <- setdiff(unique(out$covered), keep)
  out$split <- setdiff(unique(out$split), keep)
  out
}

# The cost slots a coarse declaration may sit in. Charged once at the cell,
# they are a COMPARABILITY problem, not a feasibility one: the subset still
# solves, and `.warn_sampled_coarse_costs()` warns and names the remedy
# (declare the cost on the endpoints). They are therefore excluded from the
# split refusal, which is for declarations the model cannot do without.
# Shared so the two cannot drift apart.
.coarse_cost_slots <- c("invcost", "fixom")

# Stop, naming the ways on -- which the report already does, so the refusal IS
# the report: one text, and the pre-flight and the stop cannot describe the
# same cut differently. No rule is defaulted anywhere: an unchanged parent
# resource overstates a pool the dropped regions shared, a proportional share
# understates one that is indivisible, and which applies is a modelling
# judgement the subset cannot make.
#' @noRd
.refuse_split_groups <- function(report) {
  if (isTRUE(report$ready)) return(invisible(NULL))
  stop(paste(utils::capture.output(print(report)), collapse = "
"),
       call. = FALSE)
}

# --------------------------------------------------------------------------- #
# The subset pre-flight: what a prospective cut would have to act on, and what
# it still needs from the caller. `subset_model_regions(dryrun = TRUE)` returns
# it, `is_separable()` reads its verdict, and the refusal is written from it,
# so the three cannot disagree.
# --------------------------------------------------------------------------- #

# code -> the geoframe it belongs to.
#' @noRd
.frame_of_code <- function(gs) {
  lt <- tryCatch(as.data.frame(geoscales::geoscale_leaftable(gs)),
                 error = function(e) NULL)
  frames <- tryCatch(geoscales::geoscale_geoframes(gs),
                     error = function(e) character())
  function(code) {
    if (is.null(lt)) return(NA_character_)
    f <- frames[vapply(frames, function(n)
      n %in% names(lt) && code %in% as.character(lt[[n]]), logical(1))]
    if (!length(f)) NA_character_ else f[1]
  }
}

# One row per value column standing at a group the cut would split.
#' @noRd
.region_split_rows <- function(mod, split, frame_of = function(x) NA_character_) {
  if (!length(split)) return(NULL)
  rows <- list()
  scan <- function(el) {
    if (methods::is(el, "repository")) {
      for (nm in names(el@data)) scan(el@data[[nm]])
      return(invisible(NULL))
    }
    if (!isS4(el)) return(invisible(NULL))
    nm_el <- tryCatch(as.character(el@name)[1],
                      error = function(e) NA_character_)
    cls <- class(el)[1]
    robj <- tryCatch(as.character(methods::slot(el, "region")),
                     error = function(e) character())
    obj_codes <- intersect(unique(robj), split)
    for (sn in .instance_slots(el)) {
      if (identical(sn, "misc")) next
      v <- tryCatch(methods::slot(el, sn), error = function(e) NULL)
      if (!is.data.frame(v) || !nrow(v)) next
      codes <- character()
      pair <- FALSE
      for (cn in intersect(c("region", "src", "dst"), colnames(v))) {
        hit <- intersect(unique(as.character(v[[cn]])), split)
        if (length(hit)) {
          codes <- c(codes, hit)
          if (cn != "region") pair <- TRUE
        }
      }
      if (!length(codes)) {
        if (!length(obj_codes)) next
        codes <- obj_codes
      }
      num <- names(v)[vapply(v, is.numeric, logical(1))]
      num <- num[vapply(num, function(cn) any(!is.na(v[[cn]])), logical(1))]
      d <- .div_rows(num, cls = cls, slot = sn, axis = "space")
      if (is.null(d) || !nrow(d)) next
      d <- tibble::add_column(d, name = nm_el, .before = 1L)
      d$at <- paste(sort(unique(codes)), collapse = ", ")
      d$geoframe <- paste(sort(unique(stats::na.omit(
        vapply(unique(codes), frame_of, character(1))))), collapse = ", ")
      if (pair && !sn %in% .coarse_cost_slots) {
        # A corridor endpoint at a split group is not a value to apportion: it
        # is a question about the network -- one corridor per kept child, or
        # one shared -- which the cut cannot answer. Declare the corridor on
        # the endpoint regions instead.
        d$needs <- "endpoint"
        d$ready <- FALSE
        d$reason <- paste("a corridor endpoint at a split group: declare the",
                          "corridor on the endpoint regions")
      }
      if (sn %in% .coarse_cost_slots) {
        # A coarse cost is a comparability problem, not a feasibility one:
        # the subset still solves, and `.warn_sampled_coarse_costs()` names
        # the remedy. It is reported as a caveat, not as something to settle.
        d$reason <- paste("a cost charged once at the group: the remainder",
                          "bears all of it (see the caveats)")
      }
      rows[[length(rows) + 1L]] <<- d
    }
    invisible(NULL)
  }
  for (el in mod@data) scan(el)
  if (!length(rows)) return(NULL)
  do.call(rbind, rows)
}

# The report itself.
#' @noRd
.region_subset_report <- function(mod, region, split_weight = NULL,
                                  keep = NULL, drop = NULL) {
  r_m <- as.character(mod@config@region)
  gs <- tryCatch(mod@config@geoscale, error = function(e) NULL)
  has_gs <- !is.null(gs) && is_geoscale(gs)
  if (has_gs && length(setdiff(region, r_m)) > 0L) {
    region <- .tb_resolve_regions(region, r_m, gs,
                                  arg = "subset_model_regions(region = )")
  }
  unknown <- setdiff(region, r_m)
  if (length(unknown) > 0L) {
    stop("region(s) not declared in the model: ",
         paste(unknown, collapse = ", "), call. = FALSE)
  }
  cl <- .region_group_closure(mod, keep = region)
  frame_of <- if (has_gs) .frame_of_code(gs) else function(x) NA_character_
  rows <- .region_split_rows(mod, cl$split, frame_of)
  wts <- if (has_gs) {
    tryCatch(geoscales::geoscale_weights(gs), error = function(e) NULL)
  } else {
    NULL
  }
  rows <- .div_decide(rows, split_weight, keep, drop, weights = wts)
  # What the caller would have to add to each split group to keep it whole.
  # Only a group a declaration actually sits at is a problem; a hierarchy
  # whose groups the cut happens to divide is normal -- TOPIA's nation carries
  # nothing, so cutting the nation in half is not an issue.
  declared <- if (is.null(rows)) character() else sort(unique(unlist(
    strsplit(rows$at, ", ", fixed = TRUE))))
  lt <- if (has_gs) {
    tryCatch(as.data.frame(geoscales::geoscale_leaftable(gs)),
             error = function(e) NULL)
  } else {
    NULL
  }
  fin <- if (has_gs) {
    geoscales::geoscale_geoframes(gs, finest = TRUE)
  } else {
    NA_character_
  }
  missing_kids <- stats::setNames(vapply(cl$split, function(code) {
    f <- frame_of(code)
    if (is.null(lt) || is.na(f) || !f %in% names(lt)) return("")
    kids <- unique(as.character(lt[[fin]])[as.character(lt[[f]]) == code])
    paste(sort(setdiff(kids, region)), collapse = ", ")
  }, character(1)), cl$split)
  out <- list(
    regions = region,
    dropped = setdiff(r_m, region),
    covered = cl$covered,
    split = cl$split,
    declared = intersect(cl$split, declared),
    missing = missing_kids,
    rows = rows,
    coverage = .region_coverage(mod, region),
    caveats = .sampled_coarse_cost_hits(mod, keep = region),
    ready = is.null(rows) || all(rows$ready))
  class(out) <- "region_subset_report"
  out
}

#' @method print region_subset_report
#' @export
print.region_subset_report <- function(x, ...) {
  rg <- paste(x$regions, collapse = ", ")
  if (isTRUE(x$ready)) {
    cat("The subset", rg, "can be cut.\n")
  } else {
    cat("The subset", rg, "cannot be cut as it stands.\n")
  }
  grp <- x$declared
  if (length(grp)) {
    cat("It splits region group(s) the model declares values at: ",
        paste(sprintf("%s (add %s to keep it whole)", grp,
                      x$missing[grp]), collapse = "; "), "\n",
        sep = "")
  }
  r <- x$rows
  if (!is.null(r) && nrow(r)) {
    ask <- r[!r$ready, , drop = FALSE]
    if (nrow(ask)) {
      cat("\n", nrow(ask), " value(s) need a decision:\n", sep = "")
      print(as.data.frame(ask[, intersect(
        c("name", "slot", "column", "geoframe", "at", "rule", "needs"),
        names(ask))]), row.names = FALSE)
    }
    ok <- r[r$ready, , drop = FALSE]
    if (nrow(ok)) {
      cat("\n", nrow(ok), " value(s) are settled: ",
          paste(unique(sprintf("%s$%s (%s)", ok$name, ok$column,
                               ifelse(nzchar(ok$weight) & !is.na(ok$weight),
                                      ok$weight, "carried"))),
                collapse = ", "), "\n", sep = "")
    }
  }
  cv <- x$coverage
  if (!is.null(cv) && nrow(cv)) {
    # only what is NOT whole: a line of 100%s says nothing
    part <- cv[!is.na(cv$share) & cv$share < 1 - 1e-9, , drop = FALSE]
    if (nrow(part)) {
      cat("
Keeps ", paste(sprintf("%s %.0f%%",
            sub("^<weight>[$]", "", part$measure), 100 * part$share),
            collapse = ", "), "
", sep = "")
    }
  }
  if (length(x$caveats)) {
    cat("\nCaveat(s):\n  ", paste(x$caveats, collapse = "\n  "), "\n", sep = "")
    cat("  A coarse cost is charged ONCE at that cell, so the sub-model bears",
        "the whole cost rather than its share.\n")
  }
  if (!isTRUE(x$ready)) {
    cat("\nWays on:\n",
        "  * name a weight: `split_weight = list(<object> = \"<weight>\")`,",
        " or `keep` / `drop` the value;\n",
        "  * extend `region` to the whole group, as named above;\n",
        "  * aggregate to that level first (`aggregate_model_regions(level =",
        " )`) and subset there;\n",
        "  * declare those objects on the finer regions.\n", sep = "")
  }
  invisible(x)
}

#' Can these regions be separated from the model?
#'
#' A quick check, before any cutting, of whether
#' [`subset_model_regions()`] can honour a region set as it stands. A cut that
#' keeps a whole region group needs nothing; one that splits a group has to be
#' told what to do with the values declared at that group, and
#' `subset_model_regions(dryrun = TRUE)` is the same check in full -- what
#' splits, which values ask, which are carried, and the ways on.
#'
#' @param object a `model`.
#' @param region the regions to keep, at any geoframe (a coarse code expands
#'   to its members).
#' @param geoframe instead of `region`: sweep a geoframe, asking the question
#'   once per code at that frame. Returns a named logical.
#' @param split_weight,keep,drop as in [`subset_model_regions()`]: the weight
#'   each quantity would be divided by, or the columns held whole / left out.
#'
#' @returns A logical. With `region`, one value, carrying the report in
#'   `attr(x, "report")`. With `geoframe`, one value per code at that frame.
#'
#' @seealso [`subset_model_regions()`]
#' @export
is_separable <- function(object, region = NULL, geoframe = NULL,
                         split_weight = NULL, keep = NULL, drop = NULL) {
  stopifnot(inherits(object, "model"))
  if (is.null(region) == is.null(geoframe)) {
    stop("give either `region` -- the cut you have in mind -- or `geoframe`, ",
         "to sweep every code at that frame.", call. = FALSE)
  }
  if (!is.null(geoframe)) {
    gs <- tryCatch(object@config@geoscale, error = function(e) NULL)
    if (is.null(gs) || !is_geoscale(gs)) {
      stop("`geoframe` needs a geoscale on the model.", call. = FALSE)
    }
    check_package("geoscales")
    codes <- as.character(geoscales::geoscale_regions(gs, geoframe))
    return(vapply(stats::setNames(codes, codes), function(cd)
      is_separable(object, region = cd, split_weight = split_weight,
                   keep = keep, drop = drop)[[1]], logical(1)))
  }
  rep <- .region_subset_report(object, region, split_weight = split_weight,
                               keep = keep, drop = drop)
  out <- isTRUE(rep$ready)
  attr(out, "report") <- rep
  out
}

# --------------------------------------------------------------------------- #
# Carrying the pre-flight's decisions out: a value declared at a group the cut
# divides is rewritten onto that group's OWN regions, so everything downstream
# sees an ordinary region-level declaration and the split refusal finds nothing
# left to refuse.
#
# Nothing here falls back to a weight of its own. The weight is the one named
# in `split_weight`, resolved through the same keys the pre-flight used, and a
# row without one never reaches this point.
# --------------------------------------------------------------------------- #

# The regions under a code, at the model's finest geoframe.
#' @noRd
.code_children <- function(code, lt, frames, fin) {
  for (f in setdiff(frames, fin)) {
    if (!f %in% names(lt)) next
    k <- unique(as.character(lt[[fin]])[as.character(lt[[f]]) == code])
    k <- k[!is.na(k)]
    if (length(k)) return(k)
  }
  character()
}

# The share of a code's value that the kept regions carry: the weight of its
# surviving children over the weight of ALL of them, which is what keeps a
# subset and its complement summing to the whole.
#' @noRd
.kept_share <- function(code, weight, keep, lt, frames, fin) {
  kids <- .code_children(code, lt, frames, fin)
  if (!length(kids)) return(NULL)
  if (is.character(weight)) {
    if (!weight %in% names(lt)) {
      stop("weight column '", weight, "' is not on the geoscale",
           call. = FALSE)
    }
    v <- as.numeric(lt[[weight]][match(kids, as.character(lt[[fin]]))])
  } else {
    miss <- setdiff(kids, names(weight))
    if (length(miss)) {
      stop("the shares given for '", code, "' leave out ",
           paste(sort(miss), collapse = ", "),
           "; name every region under it", call. = FALSE)
    }
    v <- as.numeric(weight[kids])
  }
  if (anyNA(v) || !isTRUE(sum(v, na.rm = TRUE) > 0)) {
    stop("the weight for '", code, "' is missing or sums to zero",
         call. = FALSE)
  }
  w <- stats::setNames(v, kids)
  sum(w[intersect(kids, keep)]) / sum(w)
}

# Rewrite one slot's parent-coded rows IN PLACE. The declaration stays at the
# group -- moving it onto the children would contradict a commodity that
# balances there -- and only the value changes: a quantity keeps the share its
# surviving children carry, a kept value stays whole, a dropped one goes NA.
# `dec` is one entry per column: `list(decision = , weight = )`.
#' @noRd
.apply_slot_decisions <- function(df, dec, codes, keep, lt, frames, fin) {
  if (!is.data.frame(df) || !nrow(df) || !"region" %in% names(df)) return(df)
  codes <- intersect(unique(as.character(df$region)), codes)
  if (!length(codes)) return(df)
  for (code in codes) {
    rows <- which(as.character(df$region) == code)
    if (!length(rows)) next
    for (cn in names(dec)) {
      if (!cn %in% names(df)) next
      d <- dec[[cn]]
      if (identical(d$decision, "weight")) {
        sh <- .kept_share(code, d$weight, keep, lt, frames, fin)
        if (is.null(sh)) next
        df[[cn]][rows] <- df[[cn]][rows] * sh
      } else if (identical(d$decision, "drop")) {
        df[[cn]][rows] <- NA_real_
      }
      # "keep" leaves the value as declared
    }
  }
  df
}

# Apply every decision the report carries, object by object.
#' @noRd
.apply_split_decisions <- function(mod, rep, split_weight = NULL) {
  keep <- rep$regions
  rows <- rep$rows
  if (is.null(rows) || !nrow(rows)) return(mod)
  todo <- rows[!is.na(rows$decision), , drop = FALSE]
  if (!nrow(todo)) return(mod)
  gs <- tryCatch(mod@config@geoscale, error = function(e) NULL)
  if (is.null(gs) || !is_geoscale(gs)) return(mod)
  check_package("geoscales")
  lt <- as.data.frame(geoscales::geoscale_leaftable(gs))
  frames <- geoscales::geoscale_geoframes(gs)
  fin <- frames[length(frames)]
  spec <- .div_spec(split_weight, "split_weight")
  walk <- function(el) {
    if (methods::is(el, "repository")) {
      for (nm in names(el@data)) el@data[[nm]] <- walk(el@data[[nm]])
      return(el)
    }
    if (!isS4(el)) return(el)
    nm_el <- tryCatch(as.character(el@name)[1], error = function(e) NA)
    t_obj <- todo[!is.na(todo$name) & todo$name == nm_el, , drop = FALSE]
    if (!nrow(t_obj)) return(el)
    codes <- unique(unlist(strsplit(t_obj$at, ", ", fixed = TRUE)))
    for (sn in unique(t_obj$slot)) {
      t_sl <- t_obj[t_obj$slot == sn, , drop = FALSE]
      dec <- stats::setNames(lapply(seq_len(nrow(t_sl)), function(i) {
        w <- NULL
        if (identical(t_sl$decision[i], "weight")) {
          hit <- .div_lookup(spec, nm_el, t_sl$class[i], t_sl$column[i])
          if (is.null(hit)) {
            stop("no weight for ", nm_el, "$", t_sl$column[i],
                 " -- the pre-flight and the cut disagree", call. = FALSE)
          }
          w <- hit$value
        }
        list(decision = t_sl$decision[i], weight = w)
      }), t_sl$column)
      v <- tryCatch(methods::slot(el, sn), error = function(e) NULL)
      if (!is.data.frame(v)) next
      methods::slot(el, sn) <- .apply_slot_decisions(v, dec, codes, keep, lt,
                                                     frames, fin)
    }
    # `@region` is left alone: the declaration still sits at the group, which
    # is where the commodity balances.
    el
  }
  for (i in seq_along(mod@data)) mod@data[[i]] <- walk(mod@data[[i]])
  mod
}

# A cost declared at a COARSE geoscale cell is charged once, in full, at that
# cell -- it does not know how many of the cell's children are still in the
# model. Subsetting the regions therefore changes the answer: the sub-model
# keeps the whole corridor's cost instead of the share its remaining endpoints
# should bear, and the sampled run stops being comparable with the full one.
#
# The unregioned form does not have this problem: it follows the endpoints that
# survive, which is why it is worth keeping. Warn only when the sampling
# actually bites -- the cell must lose at least one child and keep at least one,
# or nothing changes.
#' @noRd
.sampled_coarse_cost_hits <- function(mod, keep, slots = .coarse_cost_slots) {
  gs <- tryCatch(mod@config@geoscale, error = function(e) NULL)
  if (is.null(gs) || !is_geoscale(gs)) return(character())
  if (!requireNamespace("geoscales", quietly = TRUE)) return(character())
  keep <- as.character(keep)
  finest <- geoscales::geoscale_geoframes(gs, finest = TRUE)
  atoms <- as.character(geoscales::geoscale_regions(gs, finest))
  if (!length(atoms) || all(atoms %in% keep)) return(character())
  lt <- as.data.frame(geoscales::geoscale_leaftable(gs))
  frames <- geoscales::geoscale_geoframes(gs)

  hits <- character(0)
  for (rp in mod@data) {
    objs <- if (methods::is(rp, "repository")) rp@data else list(rp)
    for (o in objs) {
      if (!methods::is(o, "trade")) next
      nm <- tryCatch(o@name, error = function(e) NA_character_)
      for (sl in slots) {
        rg <- .cost_slot_regions(o, sl)
        rg <- unique(rg[!is.na(rg)])
        coarse <- setdiff(rg, atoms)
        for (cell in coarse) {
          kids <- character(0)
          for (f in setdiff(frames, finest)) {
            if (!f %in% names(lt)) next
            kids <- c(kids, as.character(lt[[finest]][lt[[f]] == cell]))
          }
          kids <- unique(kids[!is.na(kids)])
          if (!length(kids)) next
          lost <- setdiff(kids, keep)
          left <- intersect(kids, keep)
          if (length(lost) && length(left)) {
            hits <- c(hits, paste0(
              nm, "@", sl, " at '", cell, "' (keeps ", length(left), " of ",
              length(kids), " region(s): dropped ",
              paste(sort(lost), collapse = ", "), ")"))
          }
        }
      }
    }
  }
  sort(unique(hits))
}

# Warn with what the collector found. Split from the collection so the
# subset report can show the same lines without raising a warning.
#' @noRd
.warn_sampled_coarse_costs <- function(mod, keep,
                                      slots = .coarse_cost_slots) {
  hits <- .sampled_coarse_cost_hits(mod, keep = keep, slots = slots)
  if (!length(hits)) return(invisible(NULL))
  warning(
    "Sampling regions changes a trade cost declared at a coarse level:\n  ",
    paste(sort(unique(hits)), collapse = "\n  "),
    "\n  A coarse cost is charged ONCE at that cell, whatever is left under ",
    "it, so this sub-model bears the WHOLE corridor cost rather than the ",
    "share its remaining endpoints should -- its objective is not comparable ",
    "with the full model's.\n",
    "  Declare the cost on the endpoint regions instead, so it follows the ",
    "ones that survive.",
    call. = FALSE)
  invisible(NULL)
}


# ---------------------------------------------------------------------------
# (was R/region_gaps.R, merged 2026-09-20)
# ---------------------------------------------------------------------------

# =========================================================================== #
# region_gaps.R -- processes that cannot operate in a region they are declared
# in, because a commodity they require is not available there.
#
# `mCommReg` is the commodity-region closure: where each commodity can exist.
# The activity domains (`mvTechAct`, and the storage analogue) are built from
# the process's SPAN and carry no commodity, so they are not narrowed by it --
# only the per-commodity flow domains are (`.filt_cr`). A process declared where
# its input is unavailable therefore keeps its activity and output rows while
# losing its input rows: the input constraint is not violated, it does not
# exist, and the process produces from nothing at zero cost. The solution is
# feasible, optimal, and passes every `verify_solution()` invariant, because the
# balance it would violate was never generated.
#
# The gaps are computed once here, next to the closure that decides
# availability, and the activity domains subtract them.
# =========================================================================== #

#' @include mapping-builders.R
NULL

# Input requirements of one technology, split into commodities that are each
# required on their own and groups of which ANY ONE member suffices.
#
# A grouped input is a substitution set (co-firing, dual-fuel): the technology
# runs on whichever member is available, so requiring all of them would refuse
# models that work.
.tech_input_requirements <- function(scen) {
  one <- .gds(scen, "mTechOneComm")      # (tech, comm) -- ungrouped, any role
  inp <- .gds(scen, "mTechInpComm")      # (tech, comm) -- every input
  grp <- .gds(scen, "mTechGroupComm")    # (tech, group, comm)
  igr <- .gds(scen, "mTechInpGroup")     # (tech, group) -- groups typed input
  if (is.null(inp)) return(list(single = NULL, group = NULL))
  inp <- as.data.frame(inp)

  single <- if (is.null(one)) inp else
    dplyr::semi_join(inp, as.data.frame(one), by = c("tech", "comm"))

  group <- NULL
  if (!is.null(grp) && !is.null(igr)) {
    group <- dplyr::semi_join(as.data.frame(grp), as.data.frame(igr),
                              by = c("tech", "group"))
    if (nrow(group) == 0) group <- NULL
  }
  list(single = single, group = group)
}

# (process, class, region, missing) for every declared cell a process cannot
# operate in. `missing` names the commodities that are unavailable there.
.process_region_gaps <- function(scen) {
  cr <- .gds(scen, "mCommReg")
  if (is.null(cr) || nrow(cr) == 0) return(NULL)
  cr <- dplyr::distinct(as.data.frame(cr)[, c("comm", "region")])
  # an input balanced at a coarse geoframe is reachable anywhere in its cell
  cr <- as.data.frame(.commreg_reach(scen)(dplyr::as_tibble(cr)))
  # ... and the mirror, for a process COARSER than its commodities: a commodity
  # available in a fine region is reachable by a process placed above it. Only
  # ancestor cells are added, so a process at a fine region is unaffected --
  # it still needs the commodity at its own region.
  if (.coarse_axis_ready("region")) {
    anc <- .region_ancestry(scen)
    if (!is.null(anc) && nrow(anc) > 0) {
      up <- merge(cr,
                  data.frame(region = as.character(anc$regionp),
                             .anc = as.character(anc$region),
                             stringsAsFactors = FALSE),
                  by = "region")
      if (nrow(up) > 0) {
        cr <- dplyr::distinct(rbind(
          cr, data.frame(comm = up$comm, region = up$.anc,
                         stringsAsFactors = FALSE)))
      }
    }
  }

  # `have`: the cells that DO work. A cell is missing when its span row has no
  # match here.
  gaps <- list()

  add_gap <- function(span, req, key, cls) {
    if (is.null(span) || is.null(req) || nrow(span) == 0 || nrow(req) == 0) {
      return(NULL)
    }
    span <- dplyr::distinct(as.data.frame(span)[, c(key, "region")])
    need <- dplyr::inner_join(span, as.data.frame(req), by = key,
                              relationship = "many-to-many")
    if (nrow(need) == 0) return(NULL)
    short <- dplyr::anti_join(need, cr, by = c("comm", "region"))
    if (nrow(short) == 0) return(NULL)
    short |>
      dplyr::summarise(missing = paste(sort(unique(.data$comm)), collapse = ", "),
                       .by = dplyr::all_of(c(key, "region"))) |>
      dplyr::transmute(process = .data[[key]], class = cls,
                       region = .data$region, missing = .data$missing)
  }

  # -- technology: every ungrouped input, plus every input group that has no
  #    available member at all.
  tspan <- .gds(scen, "mTechSpan")
  treq  <- .tech_input_requirements(scen)
  gaps[[length(gaps) + 1L]] <- add_gap(tspan, treq$single, "tech", "technology")

  if (!is.null(tspan) && !is.null(treq$group)) {
    span <- dplyr::distinct(as.data.frame(tspan)[, c("tech", "region")])
    g <- dplyr::inner_join(span, treq$group, by = "tech",
                           relationship = "many-to-many") |>
      dplyr::left_join(dplyr::mutate(cr, .ok = TRUE), by = c("comm", "region")) |>
      dplyr::summarise(any_ok = any(!is.na(.data$.ok)),
                       missing = paste(sort(unique(.data$comm)), collapse = " | "),
                       .by = dplyr::all_of(c("tech", "region", "group"))) |>
      dplyr::filter(!.data$any_ok)
    if (nrow(g) > 0) {
      gaps[[length(gaps) + 1L]] <- g |>
        dplyr::summarise(missing = paste0("group(", paste(.data$missing,
                                                          collapse = "); group("),
                                          ")"),
                         .by = dplyr::all_of(c("tech", "region"))) |>
        dplyr::transmute(process = .data$tech, class = "technology",
                         region = .data$region, missing = .data$missing)
    }
  }

  # -- storage: the input role only. A storage with no input commodity
  #    available cannot be charged, so it cannot operate.
  gaps[[length(gaps) + 1L]] <-
    add_gap(.gds(scen, "mStorageSpan"), .gds(scen, "mStorageInpComm"),
            "stg", "storage")

  out <- dplyr::bind_rows(gaps)
  if (is.null(out) || nrow(out) == 0) return(NULL)
  out <- out[order(out$class, out$process, out$region), , drop = FALSE]
  rownames(out) <- NULL
  out
}

# Record the gaps on the scenario and report them once. Called from the closure
# recipe, after `mCommReg` exists; `map_mvTechAct()` / `.filter_storage_act()`
# subtract what it records.
.record_region_gaps <- function(scen, fmp = function(x) NULL) {
  g <- .process_region_gaps(scen)
  scen@misc$region_gaps <- g
  if (is.null(g)) return(scen)
  # a cell with existing capacity is capacity that cannot run: stop, unless
  # the caller asked for the drop
  ex <- .gap_existing(scen, g)
  if (any(ex) && identical(options::opt("on_missing_input"), "stop")) {
    e <- g[ex, , drop = FALSE]
    stop(
      nrow(e), " process-region cell", if (nrow(e) > 1) "s have" else " has",
      " existing capacity but no source for a required input:
   ",
      paste(utils::capture.output(print(utils::head(e, 20), row.names = FALSE)),
            collapse = "
   "),
      if (nrow(e) > 20) paste0("
   ... and ", nrow(e) - 20, " more"),
      "
Declare the missing supply/import/trade, remove the capacity, or ",
      "interpolate with `on_missing_input = \"warn\"` to drop these cells.",
      call. = FALSE)
  }
  n <- nrow(g)
  head_n <- utils::head(g, 10)
  warning(
    "Dropped ", n, " process-region cell", if (n > 1) "s" else "",
    ": a required commodity is not available there.\n",
    "Without this the process would keep its activity and output while losing\n",
    "its input, and produce from nothing.\n   ",
    paste(utils::capture.output(print(head_n, row.names = FALSE)),
          collapse = "\n   "),
    if (n > nrow(head_n)) paste0("\n   ... and ", n - nrow(head_n), " more"),
    "\n\nSee `scenario@misc$region_gaps` for the full table. Declare the ",
    "missing supply/import/trade, or narrow the process `@region`.",
    call. = FALSE
  )
  # the variable-cost maps (built before the gaps) sum the activity of the cell:
  # a dropped cell has none
  for (m in list(c("mTechVarom", "tech", "technology"), c("mStorageVarom", "stg", "storage"))) {
    d <- .gds(scen, m[1])
    if (is.null(d)) next
    kept <- .drop_region_gaps(scen, d, m[2], m[3])
    if (nrow(kept) < nrow(d)) scen <- .map_replace(scen, m[1], kept, fmp)
  }
  scen
}

# TRUE for gap cells whose process has existing capacity in that region: a
# positive stock, or a positive lower / fixed capacity bound (any part of a
# storage). Region NA in a folded parameter is a wildcard.
.gap_existing <- function(scen, g) {
  pos <- function(pars, key, cls) {
    out <- list()
    for (p in pars) {
      d <- .gds(scen, p)
      if (is.null(d) || !nrow(d) || !key %in% colnames(d)) next
      if ("type" %in% colnames(d)) d <- d[as.character(d$type) %in% c("lo", "fx"), , drop = FALSE]
      d <- d[!is.na(d$value) & d$value > 0, , drop = FALSE]
      if (!nrow(d)) next
      out[[length(out) + 1L]] <- data.frame(
        process = as.character(d[[key]]),
        region = if ("region" %in% colnames(d)) as.character(d$region) else NA_character_,
        class = cls, stringsAsFactors = FALSE)
    }
    out
  }
  ex <- c(pos(c("pTechStock", "pTechCap"), "tech", "technology"),
          pos(c("pStorageInpStock", "pStorageStgStock", "pStorageOutStock",
                "pStorageInpCap", "pStorageStgCap", "pStorageOutCap"), "stg", "storage"))
  if (!length(ex)) return(rep(FALSE, nrow(g)))
  ex <- unique(do.call(rbind, ex))
  vapply(seq_len(nrow(g)), function(i) {
    m <- ex$process == g$process[i] & ex$class == g$class[i]
    any(m & (is.na(ex$region) | ex$region == g$region[i]))
  }, logical(1))
}

# The (key, region) pairs to subtract from an activity domain.
.region_gap_pairs <- function(scen, key, cls) {
  g <- scen@misc$region_gaps
  if (is.null(g) || nrow(g) == 0) return(NULL)
  g <- g[g$class == cls, , drop = FALSE]
  if (nrow(g) == 0) return(NULL)
  stats::setNames(data.frame(g$process, g$region, stringsAsFactors = FALSE),
                  c(key, "region"))
}

# Drop them from an activity-domain frame.
.drop_region_gaps <- function(scen, df, key, cls) {
  pairs <- .region_gap_pairs(scen, key, cls)
  if (is.null(pairs) || is.null(df) || nrow(df) == 0) return(df)
  as.data.frame(dplyr::anti_join(as.data.frame(df), pairs,
                                 by = c(key, "region")))
}

# --------------------------------------------------------------------------- #
# Declaration-level check (no interpolation)
# --------------------------------------------------------------------------- #

# Every element object of a model, flattened out of its repositories.
.model_elements <- function(mod) {
  out <- list()
  for (rep in mod@data) {
    d <- tryCatch(rep@data, error = function(e) NULL)
    if (is.null(d)) next
    out <- c(out, d)
  }
  out
}

# The regions an object is declared in, per R1: `@region` when populated,
# every model region otherwise. Trade scopes on its route endpoints instead.
.declared_regions_of <- function(obj, regions) {
  if (is(obj, "trade")) {
    r <- tryCatch(unique(c(as.character(obj@routes$src),
                           as.character(obj@routes$dst))),
                  error = function(e) character())
    r <- r[!is.na(r) & nzchar(r)]
    return(if (length(r) == 0) regions else intersect(r, regions))
  }
  r <- if (.hasSlot(obj, "region")) as.character(obj@region) else character()
  r <- r[!is.na(r) & nzchar(r)]
  if (length(r) == 0) regions else intersect(r, regions)
}

# Input / output commodities of one process, with input groups kept apart:
# a group is a substitution set, so any one available member satisfies it.
.declared_io <- function(obj) {
  single <- character(); groups <- list(); outs <- character()
  if (is(obj, "technology")) {
    ct <- tryCatch(checkInpOut(obj)$comm, error = function(e) NULL)
    gt <- tryCatch(checkInpOut(obj)$group, error = function(e) NULL)
    if (is.null(ct) || nrow(ct) == 0) return(list(single = single, groups = groups,
                                                  outs = outs))
    cm <- rownames(ct)
    is_in  <- !is.na(ct$type) & ct$type == "input"
    is_out <- !is.na(ct$type) & ct$type == "output"
    outs <- cm[is_out]
    single <- cm[is_in & is.na(ct$group)]
    gnames <- unique(ct$group[is_in & !is.na(ct$group)])
    for (g in gnames) groups[[g]] <- cm[is_in & !is.na(ct$group) & ct$group == g]
  } else if (is(obj, "storage")) {
    gi <- function(sl) {
      d <- tryCatch(methods::slot(obj, sl), error = function(e) NULL)
      if (is.data.frame(d) && "comm" %in% names(d)) as.character(d$comm) else
        as.character(obj@commodity)
    }
    single <- unique(gi("input")); outs <- unique(gi("output"))
  } else if (is(obj, "supply") || is(obj, "import")) {
    outs <- as.character(obj@commodity)
  } else if (is(obj, "trade")) {
    outs <- as.character(obj@commodity); single <- as.character(obj@commodity)
  }
  list(single = unique(single[nzchar(single)]), groups = groups,
       outs = unique(outs[nzchar(outs)]))
}

#' Processes declared where a commodity they need is unavailable
#'
#' @description
#' Reports `(process, region)` cells a model declares but cannot support,
#' because a commodity the process consumes is produced nowhere in that region
#' and cannot be traded in. Works on the DECLARATIONS alone -- no interpolation
#' and no solver -- so it can be run on a model while it is being built.
#'
#' @details
#' Availability is grown to a fixed point: a commodity is available in a region
#' if a supply or import declares it there, if a process whose own inputs are
#' available there produces it, or if a trade route reaches that region from one
#' where it is available. A process is then short in a region when an ungrouped
#' input is unavailable, or when no member of one of its input groups is.
#'
#' `interpolate_model()` performs the same check on the interpolated model and
#' drops the cells it finds, recording them in `scenario@misc$region_gaps`.
#' This function is the declaration-time counterpart: it answers the same
#' question earlier and without the pipeline.
#'
#' @param mod a model object.
#'
#' @return a data.frame with columns `process`, `class`, `region` and `missing`,
#'   or `NULL` when every declared cell is supportable.
#'
#' Internal until a report template consumes it: templates call the package
#' through `energyRt::`, so the export goes in with the wiring, and the return
#' columns are still free to change until then.
#' @noRd
model_region_gaps <- function(mod) {
  stopifnot(is(mod, "model"))
  regions <- as.character(get_region(mod))
  regions <- regions[!is.na(regions) & nzchar(regions)]
  objs <- .model_elements(mod)
  if (length(regions) == 0 || length(objs) == 0) return(NULL)

  info <- list()
  for (o in objs) {
    if (!.hasSlot(o, "name") || is(o, "commodity")) next
    io <- .declared_io(o)
    if (length(io$single) == 0 && length(io$groups) == 0 &&
        length(io$outs) == 0) next
    info[[length(info) + 1L]] <- list(
      name = o@name, cls = class(o)[1],
      regions = .declared_regions_of(o, regions), io = io,
      routes = if (is(o, "trade")) tryCatch(o@routes, error = function(e) NULL)
    )
  }
  if (length(info) == 0) return(NULL)

  key <- function(cm, rg) paste(cm, rg, sep = "\r")
  avail <- character(0)
  for (i in info) {
    if (i$cls %in% c("supply", "import")) {
      avail <- c(avail, key(rep(i$io$outs, each = length(i$regions)),
                            rep(i$regions, times = length(i$io$outs))))
    }
  }
  avail <- unique(avail)

  can_run <- function(i, rg) {
    if (length(i$io$single) > 0 &&
        !all(key(i$io$single, rg) %in% avail)) return(FALSE)
    for (g in i$io$groups) if (!any(key(g, rg) %in% avail)) return(FALSE)
    TRUE
  }

  repeat {
    n0 <- length(avail)
    for (i in info) {
      if (i$cls == "trade") {
        rt <- i$routes
        if (is.null(rt) || nrow(rt) == 0) next
        for (k in seq_len(nrow(rt))) {
          if (key(i$io$outs, rt$src[k]) %in% avail) {
            avail <- unique(c(avail, key(i$io$outs, rt$dst[k])))
          }
        }
        next
      }
      if (length(i$io$outs) == 0) next
      for (rg in i$regions) {
        if (can_run(i, rg)) avail <- unique(c(avail, key(i$io$outs, rg)))
      }
    }
    if (length(avail) == n0) break
  }

  rows <- list()
  for (i in info) {
    if (i$cls %in% c("supply", "import", "export", "demand", "trade")) next
    for (rg in i$regions) {
      if (can_run(i, rg)) next
      miss <- i$io$single[!key(i$io$single, rg) %in% avail]
      for (g in names(i$io$groups)) {
        gm <- i$io$groups[[g]]
        if (!any(key(gm, rg) %in% avail)) {
          miss <- c(miss, paste0("group(", paste(gm, collapse = " | "), ")"))
        }
      }
      rows[[length(rows) + 1L]] <- data.frame(
        process = i$name, class = i$cls, region = rg,
        missing = paste(miss, collapse = ", "), stringsAsFactors = FALSE)
    }
  }
  if (length(rows) == 0) return(NULL)
  out <- do.call(rbind, rows)
  out <- out[order(out$class, out$process, out$region), , drop = FALSE]
  rownames(out) <- NULL
  out
}

# What share of the system a region subset keeps
#
# A sub-model looks like a whole one from the inside: an island model solves
# and reports exactly like the full map, and nothing in it says it is 8% of the
# demand. The shares answer the question the cut cannot ask for the reader --
# how much of the system is still in the room.
#
# Extensive columns only, by their own aggregation rule: summing a rate says
# nothing. Rows with no region are a wildcard applying everywhere, so they are
# left out of both totals rather than counted on one side.
#' @noRd
.region_coverage <- function(mod, keep) {
  objs <- .level_model_objects(mod)
  rows <- list()
  for (nm in names(objs)) {
    o <- objs[[nm]]
    cls <- class(o)[1]
    for (sl in .instance_slots(o)) {
      if (identical(sl, "misc")) next
      v <- tryCatch(methods::slot(o, sl), error = function(e) NULL)
      if (!is.data.frame(v) || !nrow(v) || !"region" %in% names(v)) next
      vals <- .agg_values(v)
      if (!length(vals)) next
      rules <- .agg_rules(vals, cls, sl)
      ext <- names(rules)[rules == "sum"]
      if (!length(ext)) next
      reg <- as.character(v$region)
      for (cn in ext) {
        x <- suppressWarnings(as.numeric(v[[cn]]))
        ok <- is.finite(x) & !is.na(reg)
        if (!any(ok)) next
        rows[[length(rows) + 1L]] <- data.frame(
          measure = paste0(cls, "$", cn),
          full = sum(x[ok]),
          kept = sum(x[ok & reg %in% keep]),
          stringsAsFactors = FALSE)
      }
    }
  }
  out <- if (!length(rows)) data.frame(
    measure = character(), full = numeric(), kept = numeric(),
    share = numeric(), stringsAsFactors = FALSE) else {
    d <- do.call(rbind, rows)
    d <- stats::aggregate(cbind(full, kept) ~ measure, data = d, FUN = sum)
    d
  }
  # the geoscale's own weights, which say how much GROUND is kept -- the
  # denominator a coverage share is usually wanted against
  gs <- tryCatch(mod@config@geoscale, error = function(e) NULL)
  if (!is.null(gs) && is_geoscale(gs)) {
    lt <- as.data.frame(geoscales::geoscale_leaftable(gs))
    atom <- as.character(lt[[geoscales::geoscale_leaf_column(gs)]])
    for (w in geoscales::geoscale_weights(gs)) {
      if (!w %in% names(lt)) next
      x <- suppressWarnings(as.numeric(lt[[w]]))
      ok <- is.finite(x)
      if (!any(ok)) next
      out <- rbind(out[, c("measure", "full", "kept")], data.frame(
        measure = paste0("<weight>$", w), full = sum(x[ok]),
        kept = sum(x[ok & atom %in% keep]),
        stringsAsFactors = FALSE))
    }
  }
  if (!nrow(out)) return(out)
  out$share <- ifelse(out$full > 0, out$kept / out$full, NA_real_)
  out[order(out$measure), ]
}

# =============================================================================
# aggregate_model_regions(dryrun = TRUE): what the coarsening will do
# =============================================================================
# The spatial mirror of `subset_model_regions(dryrun = TRUE)`. The refusals of
# an aggregation are raised deep inside the slot recast -- one at a time, so a
# model with three problems takes three runs to find them. This collects them
# from the same helpers the apply uses: `.agg_frames_of()` for the geoframe a
# code sits at, `.agg_conflicts()` for a `copy` column that disagrees, and
# `.agg_trade_pair()` for a corridor's fate.

#' @noRd
.agg_plan_slots <- function(objs, gs, level) {
  rk_t <- geoscales::geoscale_rank(gs, level)
  rows <- list()
  conf <- list()
  for (nm in names(objs)) {
    o <- objs[[nm]]
    cls <- class(o)[1]
    for (sl in .instance_slots(o)) {
      if (identical(sl, "misc")) next
      v <- tryCatch(methods::slot(o, sl), error = function(e) NULL)
      if (!is.data.frame(v) || !nrow(v)) next
      keys <- intersect(c("region", "src", "dst"), colnames(v))
      if (!length(keys)) next
      codes <- unique(unlist(lapply(keys, function(k) as.character(v[[k]]))))
      codes <- codes[!is.na(codes) & nzchar(codes)]
      if (!length(codes)) next
      fr <- .agg_frames_of(codes, gs)
      rk <- geoscales::geoscale_rank(gs, fr)
      act <- character()
      if (anyNA(fr)) act <- c(act, "unknown codes dropped")
      if (any(!is.na(rk) & rk > rk_t)) act <- c(act, "rolled up")
      if (any(!is.na(rk) & rk == rk_t)) act <- c(act, "carried (at target)")
      if (any(!is.na(rk) & rk < rk_t)) act <- c(act, "kept (coarser)")
      if (length(unique(stats::na.omit(fr))) > 1L) {
        act <- c(act, "MIXED geoframes in one slot")
      }
      vals <- .agg_values(v)
      rules <- if (length(vals)) .agg_rules(vals, cls, sl) else character()
      if (length(rules)) {
        cf <- .agg_conflicts(v, gs, level, names(rules)[rules == "copy"])
        if (!is.null(cf) && nrow(cf)) {
          cf <- tibble::add_column(cf, object = nm, slot = sl, .before = 1L)
          conf[[length(conf) + 1L]] <- as.data.frame(cf)
        }
      }
      rows[[length(rows) + 1L]] <- data.frame(
        object = nm, class = cls, slot = sl,
        geoframe = paste(sort(unique(stats::na.omit(fr))), collapse = ", "),
        action = paste(act, collapse = " + "),
        rules = paste(sort(unique(unname(rules))), collapse = ", "),
        stringsAsFactors = FALSE)
    }
  }
  list(slots = if (length(rows)) do.call(rbind, rows) else NULL,
       conflicts = if (length(conf)) do.call(rbind, conf) else NULL)
}

#' @noRd
.agg_plan_trade <- function(objs, gs, level) {
  tr <- objs[vapply(objs, function(o) methods::is(o, "trade"), logical(1))]
  if (!length(tr)) return(NULL)
  pr <- lapply(tr, function(o)
    tryCatch(.agg_trade_pair(o, gs = gs, level = level),
             error = function(e) NULL))
  pair <- vapply(pr, function(d) if (is.null(d)) NA_character_ else
    paste(d$src, d$dst, sep = " - "), character(1))
  out <- data.frame(object = names(tr),
                    coarse_pair = unname(pair),
                    fate = ifelse(is.na(pair), "internal (dropped)", "kept"),
                    stringsAsFactors = FALSE)
  # several corridors on one coarse pair merge into one object
  dup <- stats::ave(seq_len(nrow(out)), out$coarse_pair, FUN = length)
  out$fate[!is.na(out$coarse_pair) & dup > 1] <- "merged"
  out[order(out$fate, out$object), ]
}

#' @noRd
.agg_plan_clusters <- function(mod, objs, gs, level, clusters, max_clusters) {
  if (is.null(clusters) && is.null(max_clusters)) return(NULL)
  gdf <- tryCatch(get_process_groups(mod), error = function(e) NULL)
  if (is.null(gdf) || !nrow(gdf)) return(NULL)
  spec <- tryCatch(.cl_spec(clusters, gdf$group), error = function(e) list())
  caps <- tryCatch(.cl_cap_spec(max_clusters, gdf$group),
                   error = function(e) list())
  nms <- union(names(spec), names(caps))
  if (!length(nms)) return(NULL)
  fine <- geoscales::geoscale_geoframes(gs, finest = TRUE)
  rows <- list()
  for (g in nms) {
    i <- match(g, gdf$group)
    regs <- strsplit(gdf$regions[i], ",")[[1]]
    outcome <- NA_character_
    k <- NA_integer_
    if (!all(.agg_frames_of(regs, gs) %in% fine)) {
      outcome <- "not clustered: declared above the finest regions"
    } else if (identical(gdf$class[i], "trade") && g %in% names(caps)) {
      outcome <- "not clustered: a cap is per region, a corridor has none"
    } else if (g %in% names(caps)) {
      cr <- tryCatch(.cl_capped_crosswalk(
        objs[strsplit(gdf$members[i], ",")[[1]]], regs, caps[[g]], gs, level,
        features = spec[[g]]$features), error = function(e) NULL)
      if (is.null(cr)) outcome <- "not clustered: the partition failed" else {
        k <- as.integer(cr$k)
        outcome <- if (all(cr$per_region$k <= 1L))
          "not clustered: nothing separates its regions" else
            paste0("cap ", caps[[g]], " per ", level, ": ",
                   paste(cr$per_region$region, cr$per_region$k, sep = "=",
                         collapse = " "))
      }
    } else {
      k <- suppressWarnings(as.integer(spec[[g]]$k))
      outcome <- paste0("k = ", if (is.na(k)) "auto" else k)
    }
    rows[[length(rows) + 1L]] <- data.frame(
      group = g, class = gdf$class[i], regions = length(regs),
      k = k, outcome = outcome, stringsAsFactors = FALSE)
  }
  do.call(rbind, rows)
}

#' @noRd
.agg_plan <- function(mod, gs, level, clusters = NULL, max_clusters = NULL) {
  objs <- .level_model_objects(mod)
  sl <- .agg_plan_slots(objs, gs, level)
  rk_t <- geoscales::geoscale_rank(gs, level)
  cleared <- names(objs)[vapply(objs, function(o) {
    if (!methods::.hasSlot(o, "geoframe")) return(FALSE)
    f <- as.character(methods::slot(o, "geoframe"))
    f <- f[!is.na(f) & nzchar(f)]
    if (!length(f)) return(FALSE)
    rk <- geoscales::geoscale_rank(gs, f[1L])
    !is.na(rk) && rk >= rk_t
  }, logical(1))]
  out <- list(
    level = level,
    regions = sort(unique(as.character(
      as.data.frame(geoscales::geoscale_leaftable(gs))[[level]]))),
    slots = sl$slots,
    conflicts = sl$conflicts,
    trade = .agg_plan_trade(objs, gs, level),
    clusters = .agg_plan_clusters(mod, objs, gs, level, clusters,
                                  max_clusters),
    geoframe_cleared = cleared,
    levels = check_model_levels(mod))
  mixed <- !is.null(out$slots) &&
    any(grepl("MIXED", out$slots$action, fixed = TRUE))
  out$ready <- is.null(out$conflicts) && !mixed && nrow(out$levels) == 0L
  class(out) <- "aggregation_plan"
  out
}

#' @method print aggregation_plan
#' @export
print.aggregation_plan <- function(x, ...) {
  cat("Aggregation to `", x$level, "`: ", length(x$regions),
      " region(s) -- ", paste(utils::head(x$regions, 6), collapse = ", "),
      if (length(x$regions) > 6) ", ..." else "", "\n", sep = "")
  if (!is.null(x$slots)) {
    tb <- table(x$slots$action)
    cat(nrow(x$slots), " region-keyed slot(s): ",
        paste(names(tb), unname(tb), sep = " x ", collapse = ", "), "\n",
        sep = "")
  }
  if (length(x$geoframe_cleared)) {
    cat("`@geoframe` cleared on ", length(x$geoframe_cleared), ": ",
        paste(utils::head(x$geoframe_cleared, 6), collapse = ", "),
        if (length(x$geoframe_cleared) > 6) ", ..." else "", "\n", sep = "")
  }
  if (!is.null(x$trade)) {
    tb <- table(x$trade$fate)
    cat("Corridors: ", paste(names(tb), unname(tb), sep = " x ",
                             collapse = ", "), "\n", sep = "")
  }
  if (!is.null(x$clusters)) {
    cat("\nClustering:\n")
    print(as.data.frame(x$clusters), row.names = FALSE)
  }
  if (!is.null(x$conflicts)) {
    cat("\n", nrow(x$conflicts),
        " `copy` column(s) disagree inside a target region:\n", sep = "")
    print(as.data.frame(x$conflicts), row.names = FALSE)
    cat("Declare one value for the group, or pass `resolve_conflicts`.\n")
  }
  if (nrow(x$levels)) {
    cat("\n", nrow(x$levels),
        " declaration(s) do not match their commodity's level",
        " (see check_model_levels()).\n", sep = "")
  }
  cat("\n", if (isTRUE(x$ready)) "Ready to aggregate." else
    "Not ready: the call would stop.", "\n", sep = "")
  invisible(x)
}

# =============================================================================
# Preserving weather under a coarser region
# =============================================================================
# A weather series is already a clustered object: wind by site grade, solar by
# tilt. Averaging those series across the provinces of a zone needs a weight
# that no geoscale can carry -- the land available for THAT grade in THAT
# province, a (region, cluster) quantity living in the resource data -- so by
# ruling nothing is averaged by default. The series are PRESERVED instead: the
# province becomes part of the variant label, so `(R07, HI)` under `Z4` is the
# variant `HI_R07`, and no value is touched.
#
# Preserving one object is not enough. A grade is declared on the series, on
# the land commodity and on the processes that consume both, and all of them
# resolve `(object, cluster)` pairs at interpolation -- so every object in that
# closure composes the same labels or the references break.

# The label a (cluster, region) pair becomes. An unclustered series has no
# label of its own, so the region code IS the variant.
#' @noRd
.agg_wx_label <- function(cluster, region) {
  cl <- as.character(cluster)
  rg <- as.character(region)
  ifelse(is.na(cl) | !nzchar(cl), rg, paste0(cl, "_", rg))
}

# Compose every region-keyed slot of one object into variants, and move its
# rows to the parent region. Returns the object plus the labels it now uses,
# which the rosters of the objects it references have to declare.
#' @noRd
.agg_promote_object <- function(obj, par) {
  used <- character()
  pairs <- list()
  for (sl in .instance_slots(obj)) {
    if (identical(sl, "misc")) next
    v <- tryCatch(methods::slot(obj, sl), error = function(e) NULL)
    if (!is.data.frame(v) || !nrow(v) || !"region" %in% names(v)) next
    reg <- as.character(v$region)
    known <- !is.na(reg) & reg %in% names(par)
    if (!any(known)) next
    cl <- if ("cluster" %in% names(v)) as.character(v$cluster) else
      rep(NA_character_, nrow(v))
    lab <- .agg_wx_label(cl, reg)
    if (!"cluster" %in% names(v)) v$cluster <- NA_character_
    v$cluster[known] <- lab[known]
    v$region[known] <- unname(par[reg[known]])
    used <- c(used, lab[known])
    pairs[[length(pairs) + 1L]] <- data.frame(
      cluster = lab[known], region = v$region[known],
      stringsAsFactors = FALSE)
    methods::slot(obj, sl) <- v
  }
  # A cluster-keyed row with NO region applies to every region, so when its
  # label splits per region the row splits with it: one row per new label,
  # same values. Left alone it would reference a variant that no longer
  # exists, which is what interpolation refuses.
  used <- unique(used[!is.na(used)])
  if (length(used)) {
    # the labels an old one became: those that extend it, which pass 1
    # observed on real rows -- so a grade present in five provinces does not
    # grow twelve variants
    kids_of <- function(c0) used[startsWith(used, paste0(c0, "_"))]
    for (sl in .instance_slots(obj)) {
      if (identical(sl, "misc")) next
      v <- tryCatch(methods::slot(obj, sl), error = function(e) NULL)
      if (!is.data.frame(v) || !nrow(v) || !"cluster" %in% names(v)) next
      # A row with no region -- the column absent, or its value NA -- is a
      # wildcard over every region, so pass 1 left it alone and its label is
      # still the old one. It splits per variant and keeps the wildcard.
      reg <- if ("region" %in% names(v)) as.character(v$region) else
        rep(NA_character_, nrow(v))
      cl <- as.character(v$cluster)
      hit <- is.na(reg) & !is.na(cl) & nzchar(cl) & !cl %in% used &
        vapply(cl, function(c0) length(kids_of(c0)) > 0L, logical(1))
      if (!any(hit)) next
      grown <- do.call(rbind, lapply(which(hit), function(i) {
        kids <- kids_of(cl[i])
        rows <- v[rep(i, length(kids)), , drop = FALSE]
        rows$cluster <- kids
        rows
      }))
      out <- rbind(v[!hit, , drop = FALSE], grown)
      rownames(out) <- NULL
      methods::slot(obj, sl) <- out
    }
  }
  if (.hasSlot(obj, "region")) {
    r <- as.character(methods::slot(obj, "region"))
    hit <- !is.na(r) & r %in% names(par)
    if (any(hit)) {
      r[hit] <- unname(par[r[hit]])
      methods::slot(obj, "region") <- unique(r)
    }
  }
  pr <- if (length(pairs)) unique(do.call(rbind, pairs)) else
    data.frame(cluster = character(), region = character(),
               stringsAsFactors = FALSE)
  list(object = obj, used = used, pairs = pr)
}

# Which objects must move together: the series, everything that references
# them, every tiered object those reference, and everything referencing THOSE.
# Stopping short at any step splits a market -- a plant on `LANDW_CL01` whose
# land supply now provides `LANDW_CL01_R07` has no land at all.
#' @noRd
.agg_wx_closure <- function(objs, seeds) {
  wx_links <- function(o) {
    if (!.hasSlot(o, "weather")) return(character())
    d <- tryCatch(as.data.frame(methods::slot(o, "weather")),
                  error = function(e) NULL)
    if (is.null(d) || !nrow(d) || !"weather" %in% names(d)) return(character())
    unique(as.character(d$weather[!is.na(d$weather)]))
  }
  tiered <- names(objs)[vapply(objs, function(o) {
    if (!.hasSlot(o, "cluster")) return(FALSE)
    d <- tryCatch(methods::slot(o, "cluster"), error = function(e) NULL)
    is.data.frame(d) && nrow(d) > 0L
  }, logical(1))]
  comm_of <- lapply(objs, function(o)
    tryCatch(.lvl_object_comms(o, names(objs)), error = function(e) character()))
  grp <- unique(seeds)
  repeat {
    add <- character()
    for (nm in names(objs)) {
      if (nm %in% grp) next
      o <- objs[[nm]]
      # references a member series, or a member tiered object
      if (any(wx_links(o) %in% grp) ||
          any(intersect(comm_of[[nm]], tiered) %in% grp)) {
        add <- c(add, nm)
      }
    }
    # a tiered object a member references joins too
    for (nm in grp) {
      add <- c(add, intersect(comm_of[[nm]], tiered), wx_links(objs[[nm]]))
    }
    add <- setdiff(unique(add), grp)
    add <- intersect(add, names(objs))
    if (!length(add)) break
    grp <- c(grp, add)
  }
  grp
}

# The cumulative limit of an import or export holds for all its regions
# together. Split into one variant per region, each variant would get the whole
# limit, so such an object cannot be promoted.
#' @noRd
.agg_wx_reserve_check <- function(obj) {
  if (!class(obj)[1] %in% c("import", "export") || nrow(obj@cluster) < 2L) return(invisible())
  v <- obj@reserve[, intersect(c("res.lo", "res.up", "res.fx"), names(obj@reserve)), drop = FALSE]
  if (nrow(v) && any(is.finite(as.matrix(v)))) {
    stop(class(obj)[1], " '", obj@name, "' has a weather series or clusters that are kept by ",
         "region, and a cumulative limit in `reserve` that holds for all its regions together; ",
         "aggregating it would repeat the limit for each region. Remove `reserve`, or declare ",
         "one ", class(obj)[1], " per region of the coarse level.", call. = FALSE)
  }
  invisible()
}

# A roster declares the authoritative variant set, so an object whose variants
# were composed elsewhere needs its own roster extended: the parent tier's row
# is duplicated under each new label, and the tier data slots with it.
#' @noRd
.agg_wx_sync_roster <- function(obj, used, tier_slots = character(),
                                own = NULL) {
  if (!.hasSlot(obj, "cluster")) return(obj)
  d <- tryCatch(methods::slot(obj, "cluster"), error = function(e) NULL)
  if (!is.data.frame(d)) return(obj)
  if (!nrow(d) || !"cluster" %in% names(d)) {
    # An object that declared no variants now has them: the roster is the
    # authoritative set, so a label living only in a data slot would be read
    # as a typo. It is created from the labels THIS object uses -- not the
    # group's union, which would hand a hydro series the wind grades.
    if (is.null(own) || !nrow(own)) return(obj)
    new_tab <- unique(own[, c("cluster", "region"), drop = FALSE])
    # a region-scoped roster carries one row per (cluster, region), which is
    # what confines a variant to the coarse region it came from; without it the
    # variant exists everywhere the object does and its weather link breaks
    if (!"region" %in% names(d)) new_tab$region <- NULL
    for (cn in setdiff(names(d), names(new_tab))) new_tab[[cn]] <- d[[cn]][0][NA]
    methods::slot(obj, "cluster") <- new_tab[, names(d), drop = FALSE]
    return(obj)
  }
  have <- unique(as.character(d$cluster))
  new <- setdiff(used, have)
  if (!length(new)) return(obj)
  # the parent is the longest declared label the new one extends, so a tier
  # named `HI` claims `HI_R07` and never `MD_R07`
  parent_of <- function(lab) {
    cand <- have[vapply(have, function(p)
      startsWith(lab, paste0(p, "_")), logical(1))]
    if (!length(cand)) NA_character_ else cand[which.max(nchar(cand))]
  }
  reg_of <- if (is.null(own) || !nrow(own)) character() else
    stats::setNames(as.character(own$region), as.character(own$cluster))
  grow <- function(tab) {
    if (!is.data.frame(tab) || !nrow(tab) || !"cluster" %in% names(tab)) {
      return(tab)
    }
    add <- lapply(new, function(lab) {
      p <- parent_of(lab)
      if (is.na(p)) return(NULL)
      rows <- tab[as.character(tab$cluster) == p, , drop = FALSE]
      if (!nrow(rows)) return(NULL)
      rows$cluster <- lab
      # the child belongs to the coarse region its fine region rolled into
      if ("region" %in% names(rows) && lab %in% names(reg_of)) {
        rows$region <- unname(reg_of[[lab]])
        rows <- unique(rows)
      }
      rows
    })
    add <- add[!vapply(add, is.null, logical(1))]
    if (!length(add)) return(tab)
    out <- rbind(tab, do.call(rbind, add))
    rownames(out) <- NULL
    out
  }
  methods::slot(obj, "cluster") <- grow(d)
  for (sl in intersect(tier_slots, .instance_slots(obj))) {
    methods::slot(obj, sl) <- grow(tryCatch(methods::slot(obj, sl),
                                            error = function(e) NULL))
  }
  obj
}

# A roster declaration that outlived its data
#
# `@cluster` is the authoritative variant set, and the region surgery prunes
# only what it can see: a roster keyed by region loses its rows with the
# regions, but one declared WITHOUT a region column -- which is legal and
# deliberate for a series that applies anywhere -- survives the cut while the
# series behind it shrinks. Interpolation then refuses the object for
# declaring a variant it carries no rows for, which is a true statement about
# a model the cut made.
#
# So after the surgery a label no data row uses any more is dropped. An object
# whose data is not keyed by cluster at all is left alone: there the roster is
# the only declaration of its variants, and nothing about the cut contradicts
# it.
#' @noRd
.subset_prune_rosters <- function(mod) {
  edit <- function(o) {
    if (!isS4(o) || !.hasSlot(o, "cluster")) return(o)
    d <- tryCatch(methods::slot(o, "cluster"), error = function(e) NULL)
    if (!is.data.frame(d) || !nrow(d) || !"cluster" %in% names(d)) return(o)
    used <- character()
    for (sl in .instance_slots(o)) {
      if (identical(sl, "cluster") || identical(sl, "misc")) next
      v <- tryCatch(methods::slot(o, sl), error = function(e) NULL)
      if (!is.data.frame(v) || !nrow(v) || !"cluster" %in% names(v)) next
      used <- c(used, as.character(v$cluster))
    }
    used <- unique(used[!is.na(used) & nzchar(used)])
    if (!length(used)) return(o)
    keep <- as.character(d$cluster) %in% used
    if (all(keep)) return(o)
    methods::slot(o, "cluster") <- d[keep, , drop = FALSE]
    o
  }
  for (i in seq_along(mod@data)) {
    rp <- mod@data[[i]]
    if (methods::is(rp, "repository")) {
      mod@data[[i]]@data <- lapply(rp@data, edit)
    } else {
      mod@data[[i]] <- edit(rp)
    }
  }
  mod
}
