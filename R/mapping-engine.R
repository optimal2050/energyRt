# =========================================================================== #
# mapping_engine.R
#
# Spec-driven creation of the model's mapping parameters (`m*` / `meq*`).
#
# The mapping catalogue lives in `.mapping_spec` (built from
# `data-raw/mapping_spec.yml` and baked into `R/sysdata.rda`). Every mapping is
# tagged with a `recipe` that determines HOW it is built and, by construction,
# WHEN it is built. `build_mappings()` evaluates the recipes in dependency
# order so each recipe's inputs already exist:
#
#   1 membership  - object-slot -> 2-column membership map
#   2 calendar    - calendar / horizon structure (model-independent)
#   closure       - mCommReg commodity<->region reachability fixpoint
#   3 lifespan    - new / span / eac investment windows (.process_lifespan)
#   4 value       - value-derived maps (where a parameter has a value)
#   5 filter      - activity / flow / aggregation / aux-conversion domains
#   6 constraint  - meq* and bound m* from custom constraint objects
#   7 cost_agg    - top-level cost aggregations
#
# Used-set members in a dimension `d` of a mapping `m` are, by definition,
# `unique(m[[d]])` - the projection of the mapping's tuples onto that column.
# =========================================================================== #

`%||%` <- function(a, b) if (is.null(a)) b else a

# Recipe evaluation order (recipe == build tier).
.mapping_recipe_order <- c(
  "membership", "calendar", "closure",
  "lifespan", "value", "filter", "constraint", "cost_agg"
)

#' Load the mapping specification
#'
#' @returns named list of mapping specs (see `data-raw/mapping_spec.yml`).
#' @keywords internal
load_mapping_spec <- function() {
  spec <- get0(".mapping_spec", envir = asNamespace("energyRt"),
               ifnotfound = NULL)
  if (is.null(spec)) {
    stop(
      "`.mapping_spec` not found. Rebuild package data with ",
      "`source('data-raw/DATASET.R')` after generating ",
      "`data-raw/mapping_spec.yml`."
    )
  }
  spec
}

#' Group mapping specs by recipe, in evaluation order
#'
#' @param spec mapping specification (defaults to `load_mapping_spec()`).
#' @returns named list keyed by recipe, each a character vector of mapping
#'   names, ordered per `.mapping_recipe_order`.
#' @keywords internal
mappings_by_recipe <- function(spec = load_mapping_spec()) {
  recipes <- vapply(spec, function(x) x$recipe %||% NA_character_, character(1))
  out <- lapply(.mapping_recipe_order, function(rc) names(recipes)[recipes == rc])
  names(out) <- .mapping_recipe_order
  # Carry along any recipe not in the canonical order (e.g. UNCLASSIFIED).
  extra <- setdiff(unique(recipes), c(.mapping_recipe_order, NA))
  for (rc in extra) out[[rc]] <- names(recipes)[recipes == rc]
  out
}

# --------------------------------------------------------------------------- #
# Recipe 1: membership maps (object slot -> 2-column map)
# --------------------------------------------------------------------------- #

# `recipe_membership` + `.membership_map_def` + `.build_membership_map` (the
# never-wired engine membership impl) have been retired.
# The core membership maps are built by R/mapping-builders.R (registry): the `*_comm`
# maps read the `*_comm` sets populated in interp_mod, and the input/output-group
# maps (mTechInpGroup / mTechOutGroup / mTechGroupComm) derive from checkInpOut() —
# these feed .build_tech_group_maps in the constraint recipe. This no-op fallback
# covers the remaining specialised membership-tagged maps (agg / same-timeslice /
# emission-fuel / weather-region) built later in the filter recipe.
recipe_membership <- function(scen, names, fmp) scen

# --------------------------------------------------------------------------- #
# Recipe "closure": mCommReg commodity<->region reachability fixpoint
# --------------------------------------------------------------------------- #

# Trade edges as a (comm, src, dst) table: each traded commodity can be moved
# from its source region(s) to its destination region(s).
.trade_edges <- function(scen) {
  lst <- apply_to_scenario_data(
    scen = scen, classes = "trade", as_list = TRUE,
    func = function(x) {
      rt <- x@routes
      comms <- as.character(x@commodity)
      if (is.null(rt) || nrow(rt) == 0 || length(comms) == 0) {
        return(list())
      }
      out <- list()
      out[[x@name]] <- tidyr::crossing(comm = comms) |>
        dplyr::cross_join(dplyr::select(rt, src, dst))
      out
    }
  )
  if (length(lst) == 0) {
    return(dplyr::tibble(
      comm = character(), src = character(), dst = character()
    ))
  }
  dplyr::bind_rows(lst) |>
    dplyr::filter(!is.na(src), !is.na(dst)) |>
    dplyr::distinct()
}

# Compute the (comm, region) availability set by fixpoint iteration. A commodity
# is available in a region if it is a primary (supply/import) output there, an
# output of a process whose inputs are all available there, or reachable by
# trade from a region where it is available.
# Availability within a commodity's BALANCING CELL. A commodity with a coarse
# `@geoframe` is balanced per cell of that level: whatever a supply, import or
# process provides in any region of the cell -- the cell itself or a region
# below it -- can be DRAWN by a technology anywhere in the cell. Without this, a
# plant in a NUTS3 region burning a fuel supplied at NUTS0 was judged to have no
# input and dropped (`.drop_region_gaps()`). A commodity at the finest level is
# left alone: its cells are the regions themselves, so nothing spreads.
#
# Used ONLY where a technology's inputs are gated (`mvTechInp`, the region-gap
# check). `mCommReg` itself is NOT widened: it also bounds the import, supply
# and totals domains, and spreading it put unpriced import rows (unserved load
# among them) in every sub-region.
#' @noRd
.commreg_reach <- function(scen) {
  h <- tryCatch(.scen_geo_hierarchy(scen), error = function(e) NULL)
  if (is.null(h) || is.null(h$family) || !nrow(h$family)) return(function(avail) avail)
  cgl <- map_comm_geoframe(scen)
  fam <- as.data.frame(h$family)
  up <- stats::setNames(as.character(fam$region), as.character(fam$regionp))
  all_regs <- unique(c(as.character(fam$region), as.character(fam$regionp)))
  # each region's ancestor-or-self at the commodity's level; NA above it
  anc_at <- function(r, cells) {
    vapply(r, function(x) {
      while (!is.na(x) && !(x %in% cells)) x <- unname(up[x])
      if (is.null(x) || length(x) == 0L) NA_character_ else x
    }, character(1), USE.NAMES = FALSE)
  }
  cells_of <- list()
  for (cm in names(cgl)) {
    lv <- cgl[[cm]]
    if (length(lv) == 0L || is.na(lv[1]) || !nzchar(lv[1]) || identical(lv[1], h$finest)) next
    cells <- as.character(.geo_level_regions(h, lv[1]))
    if (length(cells)) {
      cells_of[[cm]] <- list(cells = cells, anc = anc_at(all_regs, cells))
    }
  }
  if (!length(cells_of)) return(function(avail) avail)
  function(avail) {
    add <- lapply(intersect(names(cells_of), unique(avail$comm)), function(cm) {
      cc <- cells_of[[cm]]
      have <- unique(anc_at(avail$region[avail$comm == cm], cc$cells))
      have <- have[!is.na(have)]
      if (!length(have)) return(NULL)
      dplyr::tibble(comm = cm, region = all_regs[cc$anc %in% have])
    })
    dplyr::bind_rows(avail, add) |> dplyr::distinct()
  }
}

.commreg_closure <- function(scen) {
  preg <- get_process_region(scen, return_list = FALSE) |>
    dplyr::as_tibble()
  proc_reg <- split(preg$region, preg$process)

  prod_classes <- c("technology", "storage", "process")
  ins <- named_list_to_df(
    get_process_inputs(scen, classes = prod_classes),
    col_names = c("process", "comm")
  ) |> dplyr::as_tibble()
  outs <- named_list_to_df(
    get_process_outputs(scen, classes = prod_classes),
    col_names = c("process", "comm")
  ) |> dplyr::as_tibble()
  proc_in  <- split(ins$comm,  ins$process)
  proc_out <- split(outs$comm, outs$process)

  # Primary availability: supply + import outputs in their regions.
  primary <- dplyr::bind_rows(
    named_list_to_df(get_process_outputs(scen, classes = "supply"),
                     col_names = c("process", "comm")),
    named_list_to_df(get_process_outputs(scen, classes = "import"),
                     col_names = c("process", "comm"))
  ) |> dplyr::as_tibble()
  if (nrow(primary) > 0) {
    avail <- primary |>
      dplyr::inner_join(preg, by = "process") |>
      dplyr::select(comm, region) |>
      dplyr::distinct()
  } else {
    avail <- dplyr::tibble(comm = character(), region = character())
  }

  edges <- .trade_edges(scen)

  # Propagate a process's outputs into any region where all of its inputs are
  # already available. Returns the augmented availability table.
  propagate_processes <- function(avail, proc_map) {
    new_rows <- lapply(names(proc_map), function(p) {
      regs <- proc_reg[[p]]
      out_c <- proc_map[[p]]
      if (is.null(regs) || length(out_c) == 0) return(NULL)
      in_c <- proc_in[[p]]
      active_regs <- Filter(function(r) {
        length(in_c) == 0 ||
          all(in_c %in% dplyr::filter(avail, region == r)$comm)
      }, regs)
      if (length(active_regs) == 0) return(NULL)
      tidyr::crossing(comm = out_c, region = active_regs)
    })
    dplyr::bind_rows(avail, new_rows) |> dplyr::distinct()
  }

  # Fixpoint over availability (trade back-edge + process propagation).
  repeat {
    n_before <- nrow(avail)

    if (nrow(edges) > 0 && nrow(avail) > 0) {
      prop <- edges |>
        dplyr::inner_join(avail, by = c("comm", "src" = "region")) |>
        dplyr::transmute(comm, region = dst)
      avail <- dplyr::bind_rows(avail, prop) |> dplyr::distinct()
    }

    avail <- propagate_processes(avail, proc_out)

    if (nrow(avail) == n_before) break
  }

  # Auxiliary commodities: available where the owning process is active
  # (all of its main inputs are available in the region).
  aux <- named_list_to_df(
    get_process_aux(scen, classes = c(prod_classes, "trade")),
    col_names = c("process", "comm")
  ) |> dplyr::as_tibble()
  if (nrow(aux) > 0) {
    avail <- propagate_processes(avail, split(aux$comm, aux$process))
  }

  # Emission commodities: available wherever their parent commodity is.
  emiss_comm <- apply_to_scenario_data(
    scen = scen, classes = "commodity",
    func = function(x) {
      ll <- list()
      ll[[x@name]] <- x@emis$comm
      ll
    }
  ) |>
    named_list_to_df(col_names = c("comm", "emission")) |>
    dplyr::as_tibble()

  if (nrow(emiss_comm) > 0) {
    emiss_region <- emiss_comm |>
      dplyr::inner_join(avail, by = "comm") |>
      dplyr::transmute(comm = emission, region) |>
      dplyr::distinct()
    avail <- dplyr::bind_rows(avail, emiss_region) |> dplyr::distinct()
  }

  # Demand commodities: must be available in the demanding region.
  dem <- named_list_to_df(
    get_process_inputs(scen, classes = "demand"),
    col_names = c("process", "comm")
  ) |> dplyr::as_tibble()
  if (nrow(dem) > 0) {
    demand_comm_region <- dem |>
      dplyr::inner_join(preg, by = "process") |>
      dplyr::select(comm, region) |>
      dplyr::distinct()
    missing_dem <- demand_comm_region |>
      dplyr::anti_join(avail, by = c("comm", "region"))
    if (nrow(missing_dem) > 0) {
      stop(
        "There is no supply, production, interregional trade, or import for ",
        "demand-commodities in regions:\n   ",
        paste(utils::capture.output(print(as.data.frame(missing_dem))),
              collapse = "\n   "),
        "\nThe model will be infeasible.\n"
      )
    }
    avail <- dplyr::bind_rows(avail, demand_comm_region) |> dplyr::distinct()
  }

  avail |> dplyr::arrange(comm, region)
}

#' Build the mCommReg closure mapping (recipe "closure")
#'
#' @param scen scenario object.
#' @param names character vector of closure mapping names (expects `mCommReg`).
#' @param fmp function mapping a parameter name to its on-disk path.
#' @returns updated scenario object.
#' @keywords internal
recipe_closure <- function(scen, names, fmp) {
  if (!"mCommReg" %in% names) return(scen)

  comm_region <- .commreg_closure(scen)

  # Validate that every commodity is declared (when the comm set is known).
  declared <- scen@modInp@sets$comm
  if (!is.null(declared)) {
    undeclared <- comm_region |> dplyr::filter(!(comm %in% declared))
    if (nrow(undeclared) > 0) {
      stop(
        "The following commodities are not declared in the model:\n   ",
        paste(utils::capture.output(print(as.data.frame(undeclared))),
              collapse = "\n   "),
        "\nUse `newCommodity()` to create commodity objects to add to the ",
        "model.\n"
      )
    }
    orphan <- declared[!(declared %in% unique(comm_region$comm))]
    if (length(orphan) > 0) {
      warning(
        "The following commodities are not associated with any process:\n   ",
        paste(orphan, collapse = ", "),
        "\nand will be ignored.\n"
      )
    }
  }

  scen@modInp@sets$comm_region <-
    split(comm_region$region, comm_region$comm)
  scen@modInp@parameters$mCommReg <-
    d2p(scen@modInp@parameters$mCommReg, as.data.frame(comm_region),
        fmp("mCommReg"))
  scen
}

# --------------------------------------------------------------------------- #
# Recipe "calendar": model-independent calendar / horizon structure maps
# --------------------------------------------------------------------------- #

# Global calendar maps derived purely from `scen@settings` (calendar + horizon +
# region), plus the per-object / per-commodity timeslice maps (mCommTimeslice,
# mTechTimeslice, mSupTimeslice, mTradeTimeslice, mImpTimeslice, mExpTimeslice) which assign to each
# object the leaf timeslices of its own (finest) timeframe level, and the
# commodity timeslice-or-parent aggregation map (mCommTimesliceOrParent). The remaining
# timeslice maps (mWeatherTimeslice, mStorageFullYear, mTechFullYear) depend on
# interpolation data and are deferred.
.set_calendar_map <- function(scen, name, df, fmp) {
  scen@modInp@parameters[[name]] <-
    d2p(scen@modInp@parameters[[name]], as.data.frame(df), fmp(name))
  scen
}

# Timeslices of each commodity = the leaf timeslices of the commodity's own timeframe
# level (`cal@timeframes[[timeframe]]`).
.comm_timeslice_df <- function(scen) {
  cal    <- scen@settings@calendar
  frames <- cal@timeframes            # named list: timeframe -> timeslices
  ctf    <- map_comm_timeframe(scen)  # named list: comm -> timeframe
  rows <- lapply(names(ctf), function(cm) {
    tf <- ctf[[cm]]
    if (length(tf) == 0 || is.na(tf) || tf == "") tf <- cal@default_timeframe
    sl <- frames[[tf]]
    if (length(sl) == 0) sl <- tf
    data.frame(comm = cm, timeslice = as.character(sl), stringsAsFactors = FALSE)
  })
  dplyr::bind_rows(rows)
}

# Timeslices of each process = the leaf timeslices of its operating (finest)
# timeframe, PER YEAR: `(process, year, timeslice)`.
#
# Two callers want opposite things from it. `.filter_timeslice()`
# (mapping-filter.R) feeds the variable domains -- `mvTechAct`, `mvSupOut`,
# `mvStorage*` -- which are keyed by year and must admit only the slices a year
# has, so they merge on `year` and gate. `.proc_timeslice_map()`
# (mapping-builders.R) feeds the membership maps, which are keyed by process
# and timeslice only, so it projects `year` away and keeps the union over
# years. Hence the year column lives here, once, rather than in either caller.
.process_timeslice_df <- function(scen) {
  cal <- scen@settings@calendar
  # Rebuilt by each calendar-family builder; the table depends only on the
  # object roster (timeframe slots are fixed for the run), the calendar, and
  # the per-year calendar assignment.
  .interp_memo(
    key = "process_timeslice_df",
    fingerprint = list(.interp_model_fp(scen), cal@name, cal@default_timeframe,
                       .year_calendar_names(scen)),
    compute = function() {
      frames <- cal@timeframes
      ptf    <- get_process_timeframe(scen)  # named list: process -> timeframe
      rows <- lapply(names(ptf), function(p) {
        tf <- ptf[[p]]
        if (length(tf) == 0 || is.na(tf) || tf == "") tf <- cal@default_timeframe
        sl <- frames[[tf]]
        if (length(sl) == 0) sl <- tf
        data.frame(process = p, timeslice = as.character(sl), stringsAsFactors = FALSE)
      })
      .by_year_slices(scen, dplyr::bind_rows(rows))
    }
  )
}

# Project the process->timeslice table onto a single object class, renaming the
# `process` column to the map's key (e.g. `tech`, `sup`).
.proc_timeslice_for <- function(proc_timeslice, pclass, cls, key) {
  if (is.null(proc_timeslice) || is.null(pclass) || nrow(proc_timeslice) == 0) {
    return(NULL)
  }
  procs <- names(pclass)[vapply(pclass,
    function(x) identical(as.character(x)[1], cls), logical(1))]
  df <- proc_timeslice[proc_timeslice$process %in% procs, , drop = FALSE]
  if (nrow(df) == 0) return(NULL)
  names(df)[names(df) == "process"] <- key
  df
}

# `recipe_calendar` superseded by R/mapping-builders.R (registry) and retired.
# Retained as a no-op fallback for the three
# calendar-tagged maps (mWeatherTimeslice, mStorageFullYear, mTechFullYear) that are
# built in later recipes; the calendar timeslice helpers above remain live.
recipe_calendar <- function(scen, names, fmp) scen

# --------------------------------------------------------------------------- #
# Recipe "lifespan": investment / operation windows from start / end / olife
# --------------------------------------------------------------------------- #

# The investment ("New") and operation ("Span") windows are derived from the
# raw object lifespan (start/end/olife) and existing stock by the new-pipeline
# helpers `get_process_invest_years()` (= New) and `get_process_years()`
# (= invest-years UNION stock-years = Span). The early-amortisation ("Eac")
# window equals Span (legacy behaviour). These are interpolation-independent.
#
# NOTE: `.lifespan_family_def` moved to R/mapping-builders.R (authoritative). The
# lifespan window/retirement helpers below remain shared infrastructure used by
# the per-mapping builders in R/mapping-builders.R.

# Store a derived lifespan map: drop region for region-free families, reorder
# columns to the parameter's dimSets, and write via `d2p`.
.set_lifespan_map <- function(scen, name, df, key, fmp) {
  if (is.null(name) || is.na(name) || is.null(df) || nrow(df) == 0) return(scen)
  p <- scen@modInp@parameters[[name]]
  if (is.null(p)) return(scen)
  df <- df |>
    dplyr::rename(!!key := "process") |>
    dplyr::select(dplyr::any_of(p@dimSets)) |>
    dplyr::distinct()
  scen@modInp@parameters[[name]] <-
    d2p(p, as.data.frame(df), fmp(name))
  scen
}

# (obj, region) / (obj) tuples whose operational life is INFINITE. The model
# equations treat a vintage as never retiring by age when the object is in the
# `*OlifeInf` set (eqTechCap / eqStorageOutCap / eqTradeCap:
# "ordYear[y] < olife + ordYear[yp] OR (t,r) in mOlifeInf").
.lifespan_olife_inf <- function(scen, cls, key, region, regions) {
  res <- apply_to_scenario_data(
    scen = scen, classes = cls, as_list = TRUE,
    func = function(obj) {
      ol <- .lifespan_resolve(obj, "olife")
      if (nrow(ol) == 0 || is.null(ol$olife)) return(NULL)
      if (!any(is.infinite(ol$olife))) return(NULL)
      if (region) {
        # per-region resolution: a region-specific finite olife keeps its
        # region OUT of the infinite set even when a broadcast Inf row
        # exists (specific overrides broadcast)
        by_r <- .lifespan_by_region(obj, "olife", regions)
        regs <- by_r$region[!is.na(by_r$olife) & is.infinite(by_r$olife)]
        if (length(regs) == 0) return(NULL)
        df <- data.frame(process = obj@name, region = regs,
                         stringsAsFactors = FALSE)
      } else {
        df <- data.frame(process = obj@name, stringsAsFactors = FALSE)
      }
      out <- list(); out[[obj@name]] <- df; out
    }
  )
  if (length(res) == 0) return(NULL)
  dplyr::bind_rows(res) |> dplyr::distinct()
}

# --------------------------------------------------------------------------- #
# Lifespan retirement maps (technology only; optional capacity retirement)
# --------------------------------------------------------------------------- #
# Built only when the *global* `scen@settings@optimizeRetirement` is TRUE, and
# restricted to technologies whose own `@optimizeRetirement` slot is TRUE (the
# documented "both must be TRUE to be effective" rule). Three maps:
#   meqTechRetiredNewCap [tech, region, year]        = investment window
#   mvTechRetiredStock   [tech, region, year]        = pre-existing-stock years
#   mvTechRetiredNewCap  [tech, region, year, year]  = (invest, operation) pairs
#     kept when invest < operation < invest + olife (legacy obj2modInp.R logic).

# Names of objects opting into retirement (own `@optimizeRetirement` TRUE).
.retirement_objects <- function(scen, cls) {
  res <- apply_to_scenario_data(
    scen = scen, classes = cls, as_list = TRUE,
    func = function(obj) {
      if (!.hasSlot(obj, "optimizeRetirement")) return(NULL)
      if (!isTRUE(obj@optimizeRetirement)) return(NULL)
      out <- list()
      out[[obj@name]] <- data.frame(process = obj@name, stringsAsFactors = FALSE)
      out
    }
  )
  if (length(res) == 0) return(character(0))
  unique(dplyr::bind_rows(res)$process)
}

# Operational life per (object, region) from the raw `@olife` slot. NA region is
# expanded to the object's regions; missing data uses the default olife = 1.
# `trade` has no region of its own, so it inherits the model's regions and the
# column is dropped later by `.set_lifespan_map()`.
.class_olife <- function(scen, cls, objs, regions, process_region) {
  res <- apply_to_scenario_data(
    scen = scen, classes = cls, as_list = TRUE,
    func = function(obj) {
      if (!(obj@name %in% objs)) return(NULL)
      tregs <- process_region[[obj@name]]
      if (is.null(tregs)) tregs <- regions
      ol <- .lifespan_resolve(obj, "olife")
      if (nrow(ol) == 0 || is.null(ol$olife)) {
        df <- data.frame(process = obj@name, region = tregs, olife = 1,
                         stringsAsFactors = FALSE)
      } else {
        br <- .lifespan_by_region(obj, "olife", tregs)
        br <- br[!is.na(br$olife), , drop = FALSE]
        df <- data.frame(process = obj@name, region = br$region,
                         olife = br$olife, stringsAsFactors = FALSE)
      }
      df <- df[df$region %in% tregs, , drop = FALSE]
      if (nrow(df) == 0) return(NULL)
      out <- list(); out[[obj@name]] <- df; out
    }
  )
  if (length(res) == 0) return(NULL)
  dplyr::bind_rows(res) |> dplyr::distinct()
}

# Write the [key, (region,) year, year] retirement map. This map has a duplicate
# `year` dimension, so its data columns are (key, region, year, year.1) and we
# must align on `colnames(@data)` rather than the de-duplicated `@dimSets`.
.set_lifespan_retired_newcap <- function(scen, name, pairs, key, fmp) {
  if (is.null(name) || is.na(name)) return(scen)
  if (is.null(pairs) || nrow(pairs) == 0) return(scen)
  p <- scen@modInp@parameters[[name]]
  if (is.null(p)) return(scen)
  df <- pairs |>
    dplyr::rename(!!key := "process") |>
    dplyr::select(dplyr::all_of(colnames(p@data))) |>
    dplyr::distinct()
  scen@modInp@parameters[[name]] <- d2p(p, as.data.frame(df), fmp(name))
  scen
}

# Build the three retirement maps for ONE object family. `new_df` / `span_df`
# are that family's (process, region, year) invest / span windows.
#
# `storage` gets ONE set of maps for all three parts: `@vintage`/`olife` is
# storage-wide, not per-part, so the charger, reservoir and discharger share the
# same investment and operation windows and index the same maps.
.lifespan_retirement <- function(scen, names, fmp, new_df, span_df, regions,
                                 cls = "technology") {
  f <- .lifespan_family_def[[cls]]
  ret_names <- c(f$ret_eqnew, f$ret_stock, f$ret_pairs)
  ret_names <- ret_names[!is.na(ret_names)]
  if (!any(ret_names %in% names)) return(scen)
  # Global gate: retirement maps are only effective when enabled model-wide.
  if (!isTRUE(scen@settings@optimizeRetirement)) return(scen)

  objs <- .retirement_objects(scen, cls)
  if (length(objs) == 0) return(scen)

  new_r  <- new_df  |> dplyr::filter(.data$process %in% objs)
  span_r <- span_df |> dplyr::filter(.data$process %in% objs)

  # <ret_eqnew> [key, (region,) year] = investment window.
  if (!is.na(f$ret_eqnew) && f$ret_eqnew %in% names) {
    scen <- .set_lifespan_map(scen, f$ret_eqnew, new_r, f$key, fmp)
  }

  # <ret_stock> [key, (region,) year] = pre-existing-stock operation years.
  if (!is.na(f$ret_stock) && f$ret_stock %in% names) {
    stock_y <- get_process_stock_years(scen) |>
      dplyr::as_tibble() |>
      dplyr::filter(.data$process %in% objs)
    scen <- .set_lifespan_map(scen, f$ret_stock, stock_y, f$key, fmp)
  }

  # <ret_pairs> [key, (region,) year(invest), year.1(operation)].
  if (!is.na(f$ret_pairs) && f$ret_pairs %in% names && nrow(new_r) > 0) {
    olife <- .class_olife(scen, cls, objs, regions,
                          scen@modInp@sets[["process_region"]])
    pairs <- new_r |>
      dplyr::select(dplyr::all_of(c("process", "region", "year"))) |>
      dplyr::inner_join(
        span_r |> dplyr::select("process", "region", year.1 = "year"),
        by = c("process", "region"), relationship = "many-to-many"
      ) |>
      dplyr::left_join(olife, by = c("process", "region")) |>
      dplyr::mutate(olife = dplyr::coalesce(.data$olife, 1)) |>
      dplyr::filter(.data$year < .data$year.1,
                    .data$year + .data$olife > .data$year.1) |>
      dplyr::mutate(year = as.integer(.data$year),
                    year.1 = as.integer(.data$year.1)) |>
      dplyr::select(dplyr::all_of(c("process", "region", "year", "year.1"))) |>
      dplyr::distinct()
    scen <- .set_lifespan_retired_newcap(scen, f$ret_pairs, pairs, f$key, fmp)
  }
  scen
}

# Back-compatible alias: the technology-only entry point the older callers use.
.lifespan_retirement_tech <- function(scen, names, fmp, new_df, span_df, regions) {
  .lifespan_retirement(scen, names, fmp, new_df, span_df, regions, "technology")
}

# NOTE: `recipe_lifespan` superseded by R/mapping-builders.R and retired. The
# shared lifespan helpers above remain.

# --------------------------------------------------------------------------- #
# Shared set-reduction helpers (faithful ports of the legacy `.make_mapping`
# closures in R/write.R). Used by the value and filter recipes to build the
# derived total / balance / cost maps.
# --------------------------------------------------------------------------- #

# Drop duplicate rows (legacy `reduce.duplicate`). Radix duplicated() -- the
# data.frame method pastes every column per row; same rows kept, same order.
.reduce_dup <- function(x) {
  if (is.null(x)) return(x)
  x <- as.data.frame(x)
  if (nrow(x) < 2L) return(x)
  x[!duplicated(data.table::as.data.table(x)), , drop = FALSE]
}

# Project onto a set of columns (optional) and drop duplicate rows (legacy
# `reduce.sect`).
.reduce_sect <- function(x, set = NULL) {
  if (is.null(x)) return(x)
  x <- as.data.frame(x)
  if (!is.null(set)) {
    x <- dplyr::select(x, dplyr::all_of(set)) |>
      dplyr::relocate(dplyr::all_of(set))
  }
  if (nrow(x) < 2L) return(x)
  x[!duplicated(data.table::as.data.table(x)), , drop = FALSE]
}

# Row-bind the projections of several data.frames onto a common column set and
# de-duplicate (legacy `reduce.sect.merge.unique`).
.reduce_sect_merge_unique <- function(tx, set) {
  gg <- NULL
  for (x in tx) {
    if (is.null(x) || nrow(as.data.frame(x)) == 0) next
    gg <- rbind(gg, .reduce_sect(x, set))
  }
  if (is.null(gg)) return(NULL)
  unique(gg)
}

# Aggregate a fine-timeslice flow map up to each commodity's native timeslice level via
# the commodity timeslice-or-parent map (legacy `reduce_total_map`). `yy` must carry
# a `comm` and a `timeslice` column; the incoming `timeslice` is treated as the fine
# (`timeslicep`) resolution and replaced by the commodity's own `timeslice`.
.reduce_total_map <- function(yy, comm_timeslice_or_parent) {
  if (is.null(yy)) return(yy)
  yy <- as.data.frame(yy)
  if (nrow(yy) == 0) return(yy)
  if (is.null(comm_timeslice_or_parent) ||
      nrow(as.data.frame(comm_timeslice_or_parent)) == 0) {
    return(yy[0, , drop = FALSE])
  }
  yy$timeslicep <- yy$timeslice
  yy$timeslice <- NULL
  out <- merge0(yy, as.data.frame(comm_timeslice_or_parent),
                by = c("comm", "timeslicep"))
  out$timeslicep <- NULL
  .reduce_dup(out)
}

# Build a derived inter-regional trade aux flow map (mTradeIrCsrc2Ainp and
# siblings) from an interpolated aux-coefficient parameter. `pdat` is the folded
# parameter data (dims trade, acomm, src, dst, year, timeslice + value); `mTradeIr`
# is the trade flow domain. Faithful port of obj2modInp.R L3270-3388: keep the
# nonzero rows, drop the placeholder (all-NA / unspecified) index columns, rename
# acomm -> comm, then materialise the missing dimensions through `mTradeIr`.
.trade_aux_derived <- function(pdat, mTradeIr) {
  if (is.null(pdat) || is.null(mTradeIr) || nrow(mTradeIr) == 0) return(NULL)
  pdat <- as.data.frame(pdat)
  if (!"value" %in% names(pdat)) return(NULL)
  pdat <- pdat[!is.na(pdat$value) & pdat$value != 0, , drop = FALSE]
  if (nrow(pdat) == 0) return(NULL)
  keep <- intersect(c("trade", "acomm", "src", "dst", "year", "timeslice"),
                    names(pdat))
  pdat <- pdat[, keep, drop = FALSE]
  # drop placeholder dimension columns (folded wildcards: all-NA or unspecified)
  drop <- vapply(pdat, function(col) {
    inherits(col, "vctrs_unspecified") || all(is.na(col))
  }, logical(1))
  pdat <- pdat[, !drop, drop = FALSE]
  if ("acomm" %in% names(pdat)) {
    names(pdat)[names(pdat) == "acomm"] <- "comm"
  }
  pdat <- .reduce_dup(pdat)
  out <- as.data.frame(merge0(pdat, as.data.frame(mTradeIr)))
  out <- out[, c("trade", "comm", "src", "dst", "year", "timeslice"),
             drop = FALSE]
  .reduce_dup(out)
}

# Build the import / export "row" domain maps for one trade direction from the
# interpolated bounds parameter `prow` (long: key, region, year, timeslice, type,
# value), the timeslice-membership map `timeslice_map` (key, timeslice), the commodity
# membership map `comm_map` (key, comm) and the cumulative-reserve numpar `pres`
# (key, value). `key` is "imp" (import) or "expp" (export). Returns a named list
# with the four map data.frames (`row`, `up`, `lo`, `cumup`); any element may be
# NULL. Faithful port of the legacy import / export `.obj2modInp` methods, with
# the legacy `mImportRowCumUp` bug (using export's key / commodity) corrected.
.io_row_maps <- function(key, timeslice_map, comm_map, prow, pres,
                         regions, milestones) {
  if (is.null(timeslice_map) || is.null(comm_map) ||
      length(regions) == 0 || length(milestones) == 0) {
    return(list())
  }
  timeslice_map <- as.data.frame(timeslice_map)
  comm_map  <- as.data.frame(comm_map)
  out_cols  <- c(key, "comm", "region", "year", "timeslice")

  # full domain: (key, timeslice) x region x milestone, tagged with comm
  base <- merge0(timeslice_map,
                 data.frame(region = regions, stringsAsFactors = FALSE))
  base <- merge0(as.data.frame(base),
                 data.frame(year = as.integer(milestones)))
  base <- as.data.frame(merge0(as.data.frame(base), comm_map))
  base <- base[, intersect(out_cols, colnames(base)), drop = FALSE]

  zero_keys <- up_keys <- lo_keys <- NULL
  if (!is.null(prow)) {
    prow <- as.data.frame(prow)
    kc   <- intersect(c(key, "region", "year", "timeslice"), colnames(prow))
    is_up <- prow$type == "up" & !is.na(prow$value)
    is_lo <- prow$type == "lo" & !is.na(prow$value)
    z <- unique(prow[is_up & prow$value == 0, kc, drop = FALSE])
    u <- unique(prow[is_up & is.finite(prow$value) & prow$value != 0, kc,
                     drop = FALSE])
    l <- unique(prow[is_lo & prow$value != 0, kc, drop = FALSE])
    if (nrow(z) > 0) zero_keys <- z
    if (nrow(u) > 0) up_keys   <- u
    if (nrow(l) > 0) lo_keys   <- l
  }
  # A bound row naming a timeslice of its own row domain acts on that slice
  # only; a row with NA or another level's slice acts on every slice.
  by_slice <- function(d) {
    if (is.null(d) || !"timeslice" %in% colnames(d)) return(list(d))
    own <- !is.na(d$timeslice) &
      paste(d[[key]], d$timeslice) %in% paste(base[[key]], base$timeslice)
    Filter(Negate(is.null), list(
      if (any(own)) d[own, , drop = FALSE],
      if (any(!own)) unique(d[!own, setdiff(colnames(d), "timeslice"), drop = FALSE])))
  }
  join_keys <- function(m, keys) {
    j <- dplyr::bind_rows(lapply(by_slice(keys), function(k)
      dplyr::inner_join(m, k, by = colnames(k))))
    dplyr::distinct(j)
  }

  m_row <- base
  if (!is.null(zero_keys)) {
    for (k in by_slice(zero_keys)) m_row <- dplyr::anti_join(m_row, k, by = colnames(k))
  }
  m_row <- .reduce_dup(m_row[, intersect(out_cols, colnames(m_row)),
                            drop = FALSE])

  m_up <- meq_lo <- m_cumup <- NULL
  if (!is.null(up_keys) && nrow(m_row) > 0) {
    j <- join_keys(m_row, up_keys)
    if (nrow(j) > 0) m_up <- j
  }
  if (!is.null(lo_keys) && nrow(m_row) > 0) {
    j <- join_keys(m_row, lo_keys)
    if (nrow(j) > 0) meq_lo <- j
  }
  if (!is.null(pres)) {
    pres <- as.data.frame(pres)
    pres <- pres[!is.na(pres$value) & is.finite(pres$value), , drop = FALSE]
    if (nrow(pres) > 0) {
      cu <- as.data.frame(merge0(pres[, key, drop = FALSE], comm_map))
      cu <- .reduce_dup(cu[, c(key, "comm"), drop = FALSE])
      if (nrow(cu) > 0) m_cumup <- cu
    }
  }

  list(row   = if (nrow(m_row) > 0) m_row else NULL,
       up    = m_up,
       lo    = meq_lo,
       cumup = m_cumup)
}

# Build one auxiliary-conversion domain map (e.g. mTechAct2AInp,
# mStorageStg2AOut, mTechCinp2AInp) from an interpolated conversion-factor
# parameter `pdat` and the relevant flow domain `flow_dom`. `pdat` carries the
# object key (tech / stg), the auxiliary commodity `acomm`, optionally the
# driving flow commodity `comm`, the (folded) region / year / timeslice and a
# `value`. Rows with NA / zero conversion factor carry no domain. The auxiliary
# commodity becomes the map's `comm`; for the technology cinp/cout maps the
# original flow commodity is retained as a second `comm.1` dimension. Faithful
# port of the aeff loops in the legacy technology / storage `.obj2modInp`
# methods (obj2modInp.R L2233-2305 / L1170-1195).
.aux_conv_map <- function(pdat, flow_dom, second_comm = FALSE) {
  if (is.null(pdat) || is.null(flow_dom) ||
      nrow(as.data.frame(flow_dom)) == 0) {
    return(NULL)
  }
  pdat <- as.data.frame(pdat)
  if (!"value" %in% names(pdat) || !"acomm" %in% names(pdat)) return(NULL)
  pdat <- pdat[!is.na(pdat$value) & pdat$value != 0, , drop = FALSE]
  if (nrow(pdat) == 0) return(NULL)
  pdat$value <- NULL
  # an NA dimension is a wildcard for its row: rows declared per slice and rows
  # declared for all slices can share the table
  pdat[] <- lapply(pdat, function(col) {
    if (inherits(col, "vctrs_unspecified")) as.character(col) else col
  })
  if (second_comm) {
    # `comm` here is the driving flow commodity: join the flow domain on it to
    # materialise region / year / timeslice, THEN relabel acomm -> comm and the
    # original flow commodity -> comm.1.
    out <- .wild_join(as.data.frame(flow_dom), .reduce_dup(pdat))
    if (nrow(out) == 0) return(NULL)
    out$comm.1 <- out$comm
    out$comm <- out$acomm
  } else {
    # the auxiliary commodity is the only commodity dimension.
    names(pdat)[names(pdat) == "acomm"] <- "comm"
    out <- .wild_join(as.data.frame(flow_dom), .reduce_dup(pdat))
    if (nrow(out) == 0) return(NULL)
  }
  out$acomm <- NULL
  .reduce_dup(out)
}


# --------------------------------------------------------------------------- #
# Recipe 5: value maps (parameter-value-derived domains)
#
# A value map is the set of index tuples on which a cost / value parameter is
# defined, restricted to the relevant lifespan window. The legacy pipeline
# builds them as `merge0(<window map>, <source parameter, value != 0>)` and
# drops the value column (e.g. `mTechInv = mTechNew |X| pTechInvcost`,
# `mTechFixom = pTechFixom(value != 0) |X| mTechSpan`).
#
# Because the m* <-> source p* link is not carried in the spec, it is declared
# explicitly here. Regular maps follow the "project source onto the map's dims,
# inner-join with the window map" pattern (`.value_map_def`); irregular maps use
# bespoke builders (`.value_map_builders`). Unhandled names fall through and are
# reported as pending.
# --------------------------------------------------------------------------- #

# NOTE: `.value_map_def` (value map -> source p* params + window) moved to
# R/mapping-builders.R, which is now authoritative (it backs the per-mapping map_*
# builders and is read by interp.R `.param_value_maps()` for parameter trimming).

# Generic writer for derived maps: keep the columns present in the parameter's
# data template (its dimension sets), de-duplicate, and persist via `d2p`.
.set_map <- function(scen, name, df, fmp) {
  if (is.null(name) || is.null(df) || nrow(df) == 0) return(scen)
  p <- scen@modInp@parameters[[name]]
  if (is.null(p)) return(scen)
  cols <- colnames(p@data)
  df <- as.data.frame(df) |>
    dplyr::select(dplyr::any_of(cols)) |>
    dplyr::distinct()
  if (!all(cols %in% colnames(df))) return(scen)
  df <- df[, cols, drop = FALSE]
  if (nrow(df) == 0) return(scen)
  scen@modInp@parameters[[name]] <- d2p(p, df, fmp(name))
  scen
}

# NOTE: the value-family builders (.build_value_map_std, .build_mSupSpan,
# .build_mTechRetirement, .build_policy_cost, .build_mTaxCost, .build_mSubCost,
# .build_weather_map, .value_map_builders) were superseded by the per-mapping
# functions in R/mapping-builders.R and retired.

# Value maps whose derivation depends on filter-recipe maps and are therefore
# emitted as side-effects of their filter `map_*` siblings in R/mapping-filter.R
# (recipe_value runs before filter, so the source maps are absent there). Listed
# here so recipe_value does not report them as pending.
.value_maps_built_in_filter <- c(
  # [agg-rewrite] mInpSub/mOutSub removed
  "mDummyImportCost", "mDummyExportCost",
  "mImportRowCost", "mExportRowCost",
  "mImportIrCost", "mExportIrCost"
)

# Value maps for features whose source object slot is not implemented in the
# current class definitions (legacy code commented out -> always empty), e.g.
# mTechUpgrade (technology@upgrade.technology). Skipped silently.
.value_maps_unsupported <- c("mTechUpgrade")

# Fallback for value-family names NOT handled by the registry (R/mapping-builders.R):
# the filter-deferred maps and unsupported ones are intentional no-ops; anything
# else is reported pending. (The real value maps are built by their map_*().)
recipe_value <- function(scen, names, fmp) {
  pending <- setdiff(unique(names),
                     c(.value_maps_built_in_filter, .value_maps_unsupported))
  if (length(pending) > 0) {
    .say("recipe 'value': ", length(pending),
            " mapping(s) pending engine implementation: ",
            paste(pending, collapse = ", "))
  }
  scen
}

# --------------------------------------------------------------------------- #
# Recipe "filter": activity / flow domains (variable index sets)
#
# FULLY MIGRATED to R/mapping-filter.R (per-mapping registry). Every filter-recipe
# map is registry-backed, so build_mappings() never routes a name to a filter
# fallback; the legacy `.build_filter_core` / `.build_filter_derived` /
# `recipe_filter` builders were retired.
# The shared helpers they used (.trade_aux_derived, .io_row_maps, .aux_conv_map)
# stay live above; the setm_any side-effect maps (meqSupAvaLo, meq*RowLo,
# m*RowCumUp, mInpSub/mOutSub, *Cost, mTradeRoutes) are now emitted as
# side-effects of their filter siblings in R/mapping-filter.R.
# --------------------------------------------------------------------------- #

# --------------------------------------------------------------------------- #
# Recipe "constraint": equation index domains derived from the activity / flow
# domains built by earlier recipes.
# --------------------------------------------------------------------------- #

# Constraint-recipe maps whose derivation is shared with a filter-recipe map and
# are therefore emitted as side-effects of their filter `map_*` siblings in
# R/mapping-filter.R (map_mSupAvaUp, map_mImportRow, map_mExportRow), which run before
# recipe_constraint. Listed here so recipe_constraint does not report them as pending.
.constraint_maps_built_in_filter <- c(
  "meqImportRowLo", "meqExportRowLo",
  "mImportRowCumUp", "mExportRowCumUp",
  "meqSupAvaLo"
)

# Constraint-recipe maps that are produced by earlier stages of the pipeline
# (commodity ob2mi / membership / trade-route assembly) rather than here.
.constraint_maps_built_elsewhere <- c(
  "mLoComm", "mUpComm", "mFxComm", "mTradeRoutes"
)

# Constraint-recipe maps that are declared as GLPK index sets but were never
# populated by the legacy pipeline (no `.dat2par` assignment exists for them in
# obj2modInp.R / write.R). They must stay empty to reproduce legacy behaviour.
.constraint_maps_empty_legacy <- c(
  "mTechAfUp", "mTechAfcUp"
)

# --------------------------------------------------------------------------- #
# Generic "domain x filtered-source" constraint-map registry.
#
# Most constraint index maps are the de-duplicated projection of either
#   * a base activity/flow domain (`domain`),
#   * a bound parameter or membership map (`source`), optionally filtered by
#     `type` (lo/up) and a value predicate (`drop`), or
#   * the intersection of the two via `merge0()`.
# onto the map's own dimension sets. `.build_constraint_join_map()` implements
# all three shapes; `.constraint_map_def` lists the regular cases.
#
# Entry fields:
#   domain : base map name whose rows seed the index, or NULL.
#   source : bound parameter / membership map name to intersect, or NULL.
#   types  : character vector of `type` values to keep from `source`, or NULL.
#   drop   : value predicate on `source` -- "lo" keeps value != 0,
#            "up" keeps value != Inf, NULL applies no value filter.
#   structural : TRUE for an equation that MUST be instantiated over its whole
#            `domain` because its DEFAULT bound binds (e.g. `af.up` defaults to 1,
#            so activity <= capacity holds everywhere). For these the `source`
#            bound is only the per-cell coefficient (applied at write time), NOT a
#            domain filter, so the map is the full `domain` regardless of whether
#            an explicit bound is set. Omit / FALSE for CONDITIONAL equations whose
#            default is trivial (`af.lo` = 0: activity >= 0), which exist only
#            where a non-default bound is declared (`domain` intersect `source`).
#   structural_in : membership map naming where the default binds. The equation
#            is structural on `domain` intersect this membership and CONDITIONAL
#            outside it, so an OPTIONAL process part the model never declares
#            keeps its flow unbounded while one it does declare is always rated.
#            Such a parameter needs `dropIfEmpty: false` in parameters.yml: outside
#            the membership a declared default-valued row is what puts the tuple
#            in the map, so pruning it would delete the equation.
# --------------------------------------------------------------------------- #
.constraint_map_def <- list(
  # C1 commodity balance: restrict the balance domain to commodities that
  # carry a lower / upper / fixed external balance bound.
  meqBalLo = list(domain = "mvBalance", source = "mLoComm"),
  meqBalUp = list(domain = "mvBalance", source = "mUpComm"),
  meqBalFx = list(domain = "mvBalance", source = "mFxComm"),

  # C2 technology availability factors.
  meqTechAfLo     = list(domain = "mvTechAct", source = "pTechAf",
                         types = "lo", drop = "lo"),
  meqTechAfUp     = list(domain = "mvTechAct", source = "pTechAf",
                         types = "up", drop = "up", structural = TRUE),
  meqTechAfsLo    = list(domain = "mTechSpan", source = "pTechAfs",
                         types = "lo", drop = "lo"),
  meqTechAfsUp    = list(domain = "mTechSpan", source = "pTechAfs",
                         types = "up", drop = "up"),
  meqTechAfcInpLo = list(domain = "mvTechInp", source = "pTechAfc",
                         types = "lo", drop = "lo"),
  meqTechAfcInpUp = list(domain = "mvTechInp", source = "pTechAfc",
                         types = "up", drop = "up"),
  meqTechAfcOutLo = list(domain = "mvTechOut", source = "pTechAfc",
                         types = "lo", drop = "lo"),
  meqTechAfcOutUp = list(domain = "mvTechOut", source = "pTechAfc",
                         types = "up", drop = "up"),

  # C4 technology capacity / retirement bounds (no value predicate: legacy
  # keeps every row after the type filter).
  mTechCapLo    = list(domain = "mTechSpan", source = "pTechCap", types = "lo"),
  mTechCapUp    = list(domain = "mTechSpan", source = "pTechCap", types = "up"),
  mTechNewCapLo = list(domain = "mTechNew",  source = "pTechNewCap",
                       types = "lo"),
  mTechNewCapUp = list(domain = "mTechNew",  source = "pTechNewCap",
                       types = "up"),
  # Retirement bounds: only where a retirement variable exists, i.e. retirement
  # enabled model-wide (`gate`) and on the object itself (`retiring`, the class
  # whose `@optimizeRetirement` objects keep their rows). Elsewhere the row
  # would hold no variable and constrain nothing.
  mTechRetLo    = list(domain = "mTechSpan", source = "pTechRet", types = "lo",
                       gate = "optimizeRetirement", retiring = "technology"),
  mTechRetUp    = list(domain = "mTechSpan", source = "pTechRet", types = "up",
                       gate = "optimizeRetirement", retiring = "technology"),

  # C5 storage activity bounds (the storage balance map meqStorageLevel is
  # bespoke -- see `.build_meqStorageLevel`).
  meqStorageAfLo  = list(domain = "mvStorageLevel", source = "pStorageAf",
                         types = "lo", drop = "lo"),
  meqStorageAfUp  = list(domain = "mvStorageLevel", source = "pStorageAf",
                         types = "up", drop = "up", structural = TRUE),
  # Soft floor: conditional on a non-zero `target$stg.af.target` (numpar, no `type`);
  # the source carries `tier`, the level domain does not.
  meqStorageTarget = list(domain = "mvStorageLevel", source = "pStorageTarget",
                          drop = "lo"),
  # Flow bounds live on the FLOW's own domain, not the level's: the charging side
  # may consume a different commodity from the one stored.
  meqStorageInpLo = list(domain = "mvStorageInp", source = "pStorageInpAf",
                         types = "lo", drop = "lo"),
  # The charging part is OPTIONAL (`mStorageInpCap`: structure follows data), so
  # `inp.af.up` = 1 binds wherever a charger was declared -- paying for a rating
  # that constrains nothing is the defect this closes -- while a reservoir-only
  # storage keeps no charging bound and charges at whatever rate its level
  # allows. Outside the membership the map stays conditional, which is why
  # both `pStorageInpAf` and `pStorageOutAf` carry `dropIfEmpty: false`.
  #
  # The discharging part is optional in the same way (`mStorageOutCap`): the
  # reservoir is the storage's anchor, so a storage without a discharger
  # discharges at whatever rate its level allows.
  meqStorageInpUp = list(domain = "mvStorageInp", source = "pStorageInpAf",
                         types = "up", drop = "up",
                         structural_in = "mStorageInpCap"),
  meqStorageOutLo = list(domain = "mvStorageOut", source = "pStorageOutAf",
                         types = "lo", drop = "lo"),
  meqStorageOutUp = list(domain = "mvStorageOut", source = "pStorageOutAf",
                         types = "up", drop = "up",
                         structural_in = "mStorageOutCap"),

  # C6 storage capacity / retirement bounds.
  # Discharging-side bounds live on the discharger's own maps: without data
  # there is no vStorageOutCap to bound.
  mStorageOutCapLo    = list(domain = "mStorageOutCap", source = "pStorageOutCap",
                          types = "lo"),
  mStorageOutCapUp    = list(domain = "mStorageOutCap", source = "pStorageOutCap",
                          types = "up"),
  mStorageOutNewCapLo = list(domain = "mStorageOutNew", source = "pStorageOutNewCap",
                          types = "lo"),
  mStorageOutNewCapUp = list(domain = "mStorageOutNew", source = "pStorageOutNewCap",
                          types = "up"),
  # The reservoir is the anchor: mStorageStgCap is every storage-year.
  mStorageStgCapLo    = list(domain = "mStorageStgCap", source = "pStorageStgCap",
                             types = "lo"),
  mStorageStgCapUp    = list(domain = "mStorageStgCap", source = "pStorageStgCap",
                             types = "up"),
  mStorageStgNewCapLo = list(domain = "mStorageStgNew", source = "pStorageStgNewCap",
                             types = "lo"),
  mStorageStgNewCapUp = list(domain = "mStorageStgNew", source = "pStorageStgNewCap",
                             types = "up"),
  mStorageInpCapLo    = list(domain = "mStorageInpCap", source = "pStorageInpCap",
                             types = "lo"),
  mStorageInpCapUp    = list(domain = "mStorageInpCap", source = "pStorageInpCap",
                             types = "up"),
  mStorageInpNewCapLo = list(domain = "mStorageInpNew", source = "pStorageInpNewCap",
                             types = "lo"),
  mStorageInpNewCapUp = list(domain = "mStorageInpNew", source = "pStorageInpNewCap",
                             types = "up"),
  # THE LINKS EXIST ONLY WHERE DECLARED. All three ratios (inp2out, inp2stg,
  # duration) default to open [0, Inf], so a link is an equation only where a
  # finite bound is declared -- `drop` discards the opened sides
  # `.norm_ratio()` writes (0-lo / Inf-up). Each part with capacity data
  # stands on its own (priced, and bounding its own flow through `inp.af.up` /
  # `out.af.up`); the domain is the intersection of the two capacity domains:
  # no variable pair, no equation.
  mStorageInp2outLo   = list(domain = "mStorageInpOutCap", source = "pStorageInp2out",
                             types = "lo", drop = "lo"),
  mStorageInp2outUp   = list(domain = "mStorageInpOutCap", source = "pStorageInp2out",
                             types = "up", drop = "up"),
  mStorageInp2stgLo   = list(domain = "mStorageInpStgCap", source = "pStorageInp2stg",
                             types = "lo", drop = "lo"),
  mStorageInp2stgUp   = list(domain = "mStorageInpStgCap", source = "pStorageInp2stg",
                             types = "up", drop = "up"),
  mStorageDurationLo  = list(domain = "mStorageOutCap", source = "pStorageDuration",
                             types = "lo", drop = "lo"),
  mStorageDurationUp  = list(domain = "mStorageOutCap", source = "pStorageDuration",
                             types = "up", drop = "up"),
  mStorageOutRetLo    = list(domain = "mStorageSpan", source = "pStorageOutRet",
                          types = "lo", gate = "optimizeRetirement",
                          retiring = "storage"),
  mStorageOutRetUp    = list(domain = "mStorageSpan", source = "pStorageOutRet",
                          types = "up", gate = "optimizeRetirement",
                          retiring = "storage"),
  # The charging and storing parts retire on their own bounds; the windows are
  # storage-wide (olife is), so all three share `mStorageSpan` as the domain.
  mStorageInpRetLo    = list(domain = "mStorageSpan", source = "pStorageInpRet",
                          types = "lo", gate = "optimizeRetirement",
                          retiring = "storage"),
  mStorageInpRetUp    = list(domain = "mStorageSpan", source = "pStorageInpRet",
                          types = "up", gate = "optimizeRetirement",
                          retiring = "storage"),
  mStorageStgRetLo    = list(domain = "mStorageSpan", source = "pStorageStgRet",
                          types = "lo", gate = "optimizeRetirement",
                          retiring = "storage"),
  mStorageStgRetUp    = list(domain = "mStorageSpan", source = "pStorageStgRet",
                          types = "up", gate = "optimizeRetirement",
                          retiring = "storage"),

  # C7 trade capacity / retirement bounds (trade flow & cap-flow maps are
  # bespoke / pending -- see recipe_constraint).
  mTradeCapLo    = list(domain = "mTradeSpan", source = "pTradeCap",
                        types = "lo"),
  mTradeCapUp    = list(domain = "mTradeSpan", source = "pTradeCap",
                        types = "up"),
  mTradeNewCapLo = list(domain = "mTradeNew",  source = "pTradeNewCap",
                        types = "lo"),
  mTradeNewCapUp = list(domain = "mTradeNew",  source = "pTradeNewCap",
                        types = "up"),
  mTradeRetLo    = list(domain = "mTradeSpan", source = "pTradeRet",
                        types = "lo", gate = "optimizeRetirement",
                        retiring = "trade"),
  mTradeRetUp    = list(domain = "mTradeSpan", source = "pTradeRet",
                        types = "up", gate = "optimizeRetirement",
                        retiring = "trade"),

  # C7 trade inter-regional flow bounds: restrict the trade-flow domain to the
  # routes / timeslices that carry a lower / upper flow bound. The flow parameter
  # carries no `comm`; it is supplied by the `mvTradeIr` domain via merge0.
  meqTradeFlowLo = list(domain = "mvTradeIr", source = "pTradeIr",
                        types = "lo", drop = "lo"),
  meqTradeFlowUp = list(domain = "mvTradeIr", source = "pTradeIr",
                        types = "up", drop = "up"),

  # Relative flow bounds -- a fraction of the object's capacity, so each route
  # of a multi-route object can be rated separately. Same domain and the same
  # comm-from-merge0 trick as the absolute bounds above.
  meqTradeIrAfLo = list(domain = "mvTradeIr", source = "pTradeIrAf",
                        types = "lo", drop = "lo"),
  meqTradeIrAfUp = list(domain = "mvTradeIr", source = "pTradeIrAf",
                        types = "up", drop = "up"),

  # C8 supply reserve margins: direct projection of the bound parameter onto
  # its (sup, comm, region) dimensions -- no base domain to intersect.
  meqSupReserveLo = list(domain = NULL, source = "pSupReserve",
                         types = "lo", drop = "lo"),
  mSupReserveUp   = list(domain = NULL, source = "pSupReserve",
                         types = "up", drop = "up")
)

# The CONDITIONAL half of a constraint map: the rows where a non-default bound
# is declared (`domain` intersect `source`). NULL means there was no basis to
# build from, which leaves the map untouched rather than emptying it.
# Join (or anti-join) `dom` with `src` where an NA in `src` is a wildcard for
# that row: rows sharing one NA pattern are joined on their explicit columns.
# Objects declared at different resolutions (per region, for all regions) mix
# patterns in one table.
.wild_join <- function(dom, src, anti = FALSE) {
  src <- as.data.frame(src)
  if (nrow(src) == 0) return(if (anti) dom else as.data.frame(dom)[0, , drop = FALSE])
  pat <- do.call(paste0, lapply(src, function(col) as.integer(is.na(col))))
  out <- if (anti) as.data.frame(dom) else list()
  for (g in split(seq_len(nrow(src)), pat)) {
    s <- src[g, , drop = FALSE]
    keep <- vapply(s, function(col) !anyNA(col), logical(1))
    s <- dplyr::distinct(s[, keep, drop = FALSE])
    if (anti) {
      by <- intersect(colnames(out), colnames(s))
      if (length(by) && ncol(s)) out <- dplyr::anti_join(out, s, by = by)
    } else {
      out[[length(out) + 1L]] <- as.data.frame(merge0(dom, s))
    }
  }
  if (anti) out else dplyr::distinct(dplyr::bind_rows(out))
}

.constraint_cond_rows <- function(scen, p, def) {
  # Optional bound parameter / membership source, type- and value-filtered.
  src <- NULL
  if (!is.null(def$source)) {
    sp <- scen@modInp@parameters[[def$source]]
    if (is.null(sp)) return(NULL)
    src <- get_data_slot(sp)
    if (is.null(src) || nrow(src) == 0) return(NULL)
    src <- as.data.frame(src)
    if (!is.null(def$types) && !is.null(src$type)) {
      src <- src[src$type %in% def$types, , drop = FALSE]
    }
    if (!is.null(src$value)) {
      if (identical(def$drop, "lo")) {
        src <- src[src$value != 0, , drop = FALSE]
      } else if (identical(def$drop, "up")) {
        src <- src[src$value != Inf, , drop = FALSE]
      }
    }
    if (nrow(src) == 0) return(NULL)
    src <- src[, setdiff(colnames(src), c("type", "value")), drop = FALSE]
    src <- dplyr::distinct(src)
  }

  # Optional base activity / flow domain.
  dom <- NULL
  if (!is.null(def$domain)) {
    dp <- scen@modInp@parameters[[def$domain]]
    if (is.null(dp)) return(NULL)
    dom <- get_data_slot(dp)
    if (is.null(dom) || nrow(dom) == 0) return(NULL)
    dom <- as.data.frame(dom)
  }

  res <- if (is.null(dom)) {
    src
  } else if (is.null(src)) {
    dom
  } else {
    # The bound source is read before unfolding: NA is a wildcard ("all
    # members") for its row and must not constrain the join with the
    # explicit-membered domain; the domain supplies that dimension.
    .wild_join(dom, src)
  }
  if (is.null(res) || nrow(res) == 0) return(NULL)

  df <- res |>
    dplyr::select(dplyr::any_of(p@dimSets)) |>
    dplyr::distinct()
  df
}

# Build one regular constraint map from a `.constraint_map_def` entry.
.build_constraint_join_map <- function(scen, name, def, fmp) {
  p <- scen@modInp@parameters[[name]]
  if (is.null(p)) return(scen)
  if (!is.null(def$gate) && !isTRUE(slot(scen@settings, def$gate))) return(scen)
  if (!is.null(def$retiring)) {
    # rows of objects without retirement variables are dropped
    key <- .lifespan_family_def[[def$retiring]]$key
    keep <- .retirement_objects(scen, def$retiring)
    set_map <- function(scen, name, df, fmp) {
      if (!is.null(df) && key %in% colnames(df)) {
        df <- df[df[[key]] %in% keep, , drop = FALSE]
        if (nrow(df) == 0) df <- NULL
      }
      .set_map(scen, name, df, fmp)
    }
  } else {
    set_map <- .set_map
  }

  # Structural equation: instantiated over its WHOLE domain (its default bound
  # binds), so the source bound does not filter the domain -- emit the full
  # domain. EXCEPT where the user declared the side OPEN: `.norm_ratio()`
  # completes a one-sided range with lo = 0 / up = Inf ("the other side is
  # open, not the default"), and an open side must produce NO equation --
  # writers drop Inf rows from the data, so an instantiated equation would
  # silently fall back to the BINDING default (e.g. `inp2out.lo = 2` alone
  # made the model infeasible against the resurrected default up = 1).
  if (isTRUE(def$structural) || !is.null(def$structural_in)) {
    if (is.null(def$domain)) return(scen)
    dp <- scen@modInp@parameters[[def$domain]]
    if (is.null(dp)) return(scen)
    dom <- get_data_slot(dp)
    if (is.null(dom) || nrow(dom) == 0) return(scen)
    df <- as.data.frame(dom) |>
      dplyr::select(dplyr::any_of(p@dimSets)) |>
      dplyr::distinct()
    if (!is.null(def$source) && !is.null(def$types)) {
      sp <- scen@modInp@parameters[[def$source]]
      src <- if (is.null(sp)) NULL else get_data_slot(sp)
      if (!is.null(src) && nrow(src) > 0 && !is.null(src$type) &&
          !is.null(src$value)) {
        src <- as.data.frame(src)
        open_val <- if (identical(def$types, "lo")) 0 else Inf
        open <- src[src$type %in% def$types & src$value == open_val,
                    intersect(colnames(src), colnames(df)), drop = FALSE]
        if (nrow(open) > 0) {
          # NA in the source is a wildcard for its row
          df <- .wild_join(df, dplyr::distinct(open), anti = TRUE)
        }
      }
    }
    # `structural_in`: the default binds only inside a membership. Restrict the
    # structural rows to it, then add back the rows where a bound is declared
    # outside it -- those stay conditional, so a part the model never declares
    # keeps no equation while a declared bound is never lost.
    if (!is.null(def$structural_in)) {
      mp <- scen@modInp@parameters[[def$structural_in]]
      mem <- if (is.null(mp)) NULL else get_data_slot(mp)
      if (is.null(mem) || nrow(mem) == 0) {
        df <- df[0, , drop = FALSE]
      } else {
        mem <- as.data.frame(mem)
        by <- intersect(colnames(df), colnames(mem))
        df <- if (length(by) == 0) df[0, , drop = FALSE] else
          dplyr::semi_join(df, dplyr::distinct(mem[, by, drop = FALSE]), by = by)
      }
      cond <- .constraint_cond_rows(scen, p, def)
      if (!is.null(cond) && nrow(cond) > 0) {
        df <- dplyr::distinct(dplyr::bind_rows(df, cond[, colnames(df),
                                                        drop = FALSE]))
      }
    }
    if (nrow(df) == 0) return(set_map(scen, name, NULL, fmp))
    return(set_map(scen, name, df, fmp))
  }

  df <- .constraint_cond_rows(scen, p, def)
  if (is.null(df)) return(scen)
  set_map(scen, name, df, fmp)
}

# meqStorageLevel: storage-balance index. Each storing timeslice is paired with its
# PRECEDING timeslice (the inter-temporal storage link). Mirrors the legacy join in
# obj2modInp.R: mvStorageLevel.timeslice == mTimesliceNext.timeslicep, taking mTimesliceNext's
# own timeslice as the preceding timeslice (renamed `timeslicep`).
#
# POLARITY WARNING. `timeslicep` means the NEXT timeslice in mTimesliceNext /
# mTimesliceFYearNext (map_calendar.R:87-101) and the PREVIOUS one in this map -- the same
# token with opposite meanings, two maps apart. The join below is therefore REVERSED
# relative to `.build_ramp_maps()`, which joins forwards on `timeslice`: here we match each
# storing timeslice against the row whose SUCCESSOR it is, so the row we pick up is its
# predecessor. Copying the ramping join direction would run the storage balance backwards
# in time -- and still solve.
#
# Which successor map applies depends on whether the storage cycles over the whole year
# (`mTimesliceFYearNext`) or closes within its parent timeframe (`mTimesliceNext`).
# `fullYear` is a per-storage flag (default TRUE, class-storage.R:217), so storages are
# split accordingly -- the same treatment technology ramping gets in `.build_ramp_maps()`.
#
# The flag is read off the objects rather than from the `mStorageFullYear` map because that
# builder returns early when no object sets it (map_calendar.R:139), which leaves NULL
# ambiguous between "no storage is full-year" and "the map has not been built yet".
#
# [fullYear-fix] Before this, the parent-timeframe map was used unconditionally, so every
# storage closed its cycle at each parent boundary -- a battery on an hourly calendar nested
# under days could not carry energy from one day into the next, whatever @fullYear said, and
# multi-day/seasonal storage was not representable. `mStorageFullYear` was built and declared
# in all four backends but referenced by nothing. The archived GAMS template did honour it
# (gams/.archive/energyRt - 202308.gms:1120-1121). The successor relation lives entirely in
# this map, so restoring it needs no template change.
.build_meqStorageLevel <- function(scen, fmp) {
  name <- "meqStorageLevel"
  p <- scen@modInp@parameters[[name]]
  if (is.null(p)) return(scen)
  store_par <- scen@modInp@parameters[["mvStorageLevel"]]
  if (is.null(store_par)) return(scen)
  store <- get_data_slot(store_par)
  if (is.null(store) || nrow(store) == 0) return(scen)
  store <- as.data.frame(store)

  gdf <- function(nm) {
    pp <- scen@modInp@parameters[[nm]]
    if (is.null(pp)) return(NULL)
    d <- get_data_slot(pp)
    if (is.null(d) || nrow(d) == 0) return(NULL)
    as.data.frame(d)
  }
  snext_pf <- gdf("mTimesliceNext")       # cycle closes within the parent timeframe
  snext_fy <- gdf("mTimesliceFYearNext")  # cycle closes over the whole year
  # A year solved on a sample of the model calendar closes its cycle within
  # the sample: two seasons chain S1 -> S2 -> S1, where the model calendar
  # would say S1 follows S4. Reading the year-less maps there pairs the level
  # at S1 with a predecessor the year does not have, and the left join below
  # then yields an NA predecessor -- an unconstrained level, which is free
  # energy reported as OPTIMAL. NULL unless a milestone names a calendar.
  .ys_pf <- .year_successor_df(scen, "next_in_timeframe")
  .ys_fy <- .year_successor_df(scen, "next_in_year")
  if (!is.null(.ys_pf)) snext_pf <- .ys_pf
  if (!is.null(.ys_fy)) snext_fy <- .ys_fy
  if (is.null(snext_pf) && is.null(snext_fy)) return(scen)

  # [storage-gaps] A sampled calendar's successor relation chains blocks that
  # are months apart as if they were adjacent, so a level carried across such
  # a link moves a season's energy through one block's level capacity. Unless
  # the caller asks for that bridge, each contiguous block is closed onto its
  # own first timeslice instead -- see `.block_cyclic_next()`. A full calendar
  # has no gaps and comes back untouched, so this is a no-op off a sample.
  if (!isTRUE(options::opt("bridge_storage_gaps"))) {
    ref_fy <- .gap_ref_pairs(scen, "next_in_year")
    ref_pf <- .gap_ref_pairs(scen, "next_in_timeframe")
    if (is.null(ref_fy) && is.null(ref_pf) && .any_sampled_calendar(scen)) {
      warning("`bridge_storage_gaps = FALSE`, but this calendar carries no ",
              "reference to the one it samples, so the gaps cannot be ",
              "located: storage chains the sample's blocks as if they were ",
              "adjacent in time. Sample with `sample_calendar()`, which ",
              "records the reference.", call. = FALSE)
    }
    snext_fy <- .block_cyclic_next(snext_fy, ref_fy)
    snext_pf <- .block_cyclic_next(snext_pf, ref_pf)
  }

  # Per-storage cycle: the timeframe within which the level closes on itself.
  cyc <- apply_to_scenario_data(
    scen = scen, classes = "storage", as_list = TRUE,
    func = function(obj) {
      out <- list()
      out[[obj@name]] <- data.frame(stg = obj@name,
                                    cycle = .storage_cycle(obj),
                                    stringsAsFactors = FALSE)
      out
    }
  )
  cyc <- if (length(cyc) == 0) NULL else dplyr::bind_rows(cyc)
  all_stg <- unique(as.character(store$stg))
  declared <- stats::setNames(rep("ANNUAL", length(all_stg)), all_stg)
  if (!is.null(cyc)) {
    k <- intersect(all_stg, cyc$stg)
    declared[k] <- cyc$cycle[match(k, cyc$stg)]
  }

  # `interpolate_model(storage_cycle = )` overrides every object's own
  # `@cycle` for this build. Read here rather than written onto the objects:
  # the user's model is left as authored, and the override is recorded in
  # `scen@misc$storage` so a rebuild cycles the same way. `NULL` (no option
  # published) honours each object, which is the default.
  .sc <- getOption("energyRt.storage_cycle", NULL)
  if (!is.null(.sc)) declared[] <- as.character(.sc)

  # The year-wide cycle and the cycle within the parent timeframe read the two
  # successor maps of the calendar. A cycle within another timeframe above the
  # storage's own gets its successors from the calendar's rows.
  cal <- scen@settings@calendar
  frames <- names(cal@timeframes)
  frame_of <- stats::setNames(rep(frames, lengths(cal@timeframes)),
                              unlist(cal@timeframes, use.names = FALSE))
  own_of <- vapply(all_stg, function(st) {
    f <- unique(frame_of[as.character(store$timeslice[store$stg == st])])
    f <- f[!is.na(f)]
    if (!length(f)) frames[length(frames)] else f[which.max(match(f, frames))]
  }, character(1))
  kind <- vapply(all_stg, function(st) {
    cy <- declared[[st]]
    if (.cycle_is_year(cy, frames[1L])) return("fy")
    if (identical(cy, "timeframe")) return("pf")
    tf <- .resolve_storage_cycle(cy, frames, own_of[[st]], st)
    i <- match(own_of[[st]], frames)
    if (identical(tf, frames[1L])) "fy" else
      if (identical(tf, frames[max(1L, i - 1L)])) "pf" else tf
  }, character(1))
  fy_stg <- all_stg[kind == "fy"]
  other_stg <- all_stg[!kind %in% c("fy", "pf")]

  # Fall back rather than drop. A storage missing from this map has NO balance equation,
  # which leaves its level unconstrained by history -- free energy, reported OPTIMAL. Losing
  # the year-wide cycle is wrong but bounded; losing the cycle altogether is not.
  if (length(fy_stg) > 0 && is.null(snext_fy)) {
    warning("mTimesliceFYearNext is empty; storage(s) ",
            paste(utils::head(fy_stg, 5), collapse = ", "),
            " requested the year-wide cycle but will cycle within the parent timeframe.",
            call. = FALSE)
    fy_stg <- character(0)
  }
  if (length(fy_stg) + length(other_stg) < length(all_stg) &&
      is.null(snext_pf)) {
    warning("mTimesliceNext is empty; storage(s) cycling within the parent ",
            "timeframe will cycle over the full year instead.", call. = FALSE)
    fy_stg <- setdiff(all_stg, other_stg)
  }

  join_prev <- function(df, nextmap) {
    if (is.null(nextmap) || nrow(df) == 0) return(NULL)
    # per-year relation: match within the year as well, so a slice takes the
    # predecessor its OWN year has
    by <- if ("year" %in% colnames(nextmap) && "year" %in% colnames(df)) {
      c("year", timeslice = "timeslicep")
    } else {
      c(timeslice = "timeslicep")
    }
    df |>
      dplyr::left_join(nextmap, by = by, suffix = c(".x", ".y")) |>
      dplyr::rename(timeslicep = "timeslice.y")
  }
  fy_part <- if (length(fy_stg) > 0) {
    join_prev(store[store$stg %in% fy_stg, , drop = FALSE], snext_fy)
  } else NULL
  pf_part <- join_prev(store[!(store$stg %in% c(fy_stg, other_stg)), ,
                             drop = FALSE], snext_pf)
  other_part <- NULL
  if (length(other_stg)) {
    if (!is.null(.year_calendar_names(scen))) {
      stop("storage(s) ", paste(utils::head(other_stg, 5), collapse = ", "),
           ": a cycle within a timeframe other than the year or the parent ",
           "timeframe is not available with calendars assigned to ",
           "particular years.", call. = FALSE)
    }
    src <- if (isTRUE(options::opt("bridge_storage_gaps"))) NULL else
      .calendar_source(cal)
    other_part <- dplyr::bind_rows(lapply(other_stg, function(st) {
      nx <- .cycle_successor(cal, own_of[[st]], kind[[st]])
      if (!is.null(src)) {
        rf <- .cycle_successor(src, own_of[[st]], kind[[st]])
        if (!is.null(rf)) {
          nx <- .block_cyclic_next(nx, paste(rf$timeslice, rf$timeslicep))
        }
      }
      join_prev(store[store$stg == st, , drop = FALSE], nx)
    }))
  }

  res <- dplyr::bind_rows(fy_part, pf_part, other_part)
  if (is.null(res) || nrow(res) == 0) return(scen)
  df <- res |>
    dplyr::select(dplyr::any_of(p@dimSets)) |>
    dplyr::distinct()
  .set_map(scen, name, df, fmp)
}

# meqTradeCapFlow: links the trade capacity span to each traded timeslice and
# commodity. Mirrors the legacy composition merge0(mTradeSpan, mTradeTimeslice)
# with the commodity supplied by mTradeComm (legacy set comm = trd@commodity).
.build_meqTradeCapFlow <- function(scen, fmp) {
  name <- "meqTradeCapFlow"
  p <- scen@modInp@parameters[[name]]
  if (is.null(p)) return(scen)
  span_par <- scen@modInp@parameters[["mTradeSpan"]]
  timeslice_par <- scen@modInp@parameters[["mTradeTimeslice"]]
  comm_par <- scen@modInp@parameters[["mTradeComm"]]
  if (is.null(span_par) || is.null(timeslice_par) || is.null(comm_par)) return(scen)
  span <- get_data_slot(span_par)
  slc <- get_data_slot(timeslice_par)
  cmm <- get_data_slot(comm_par)
  if (is.null(span) || nrow(span) == 0) return(scen)
  if (is.null(slc) || nrow(slc) == 0) return(scen)
  if (is.null(cmm) || nrow(cmm) == 0) return(scen)
  df <- merge0(as.data.frame(span), as.data.frame(slc))
  df <- merge0(as.data.frame(df), as.data.frame(cmm))
  df <- as.data.frame(df) |>
    dplyr::select(dplyr::any_of(p@dimSets)) |>
    dplyr::distinct()
  .set_map(scen, name, df, fmp)
}

# --------------------------------------------------------------------------- #
# C3 technology commodity-grouping / share constraints.
#
# A technology may route several commodities through named input / output
# "groups". The equation index maps distinguish single-commodity ("Sng") from
# grouped ("Grp") inputs and outputs, plus the share bounds within a group.
# All maps are global de-duplicated joins of membership maps, activity / flow
# domains and the interpolated share / conversion parameters, mirroring the
# per-technology legacy derivation in obj2modInp.R (merge0 keyed on `tech`
# preserves the per-technology grouping in the global join).
# --------------------------------------------------------------------------- #
.build_tech_group_maps <- function(scen, names, fmp) {
  # The ten maps share every intermediate: build them once per interpolation
  # and hand each wrapper its own table. The entry is dropped when the last
  # table is taken, so no copy outlives the constraint stage.
  key <- "tech_group_maps"
  fp <- list(.interp_model_fp(scen),
             lapply(.tech_group_inputs, function(nm) scen@modInp@parameters[[nm]]))
  hit <- .step_clock$memo[[key]]
  if (is.null(hit) || !identical(hit$fp, fp) || !all(names %in% hit$left)) {
    # meqTechActSng recorded as its rule alone where the rule is exact: its
    # table (the output domain of the single-commodity technologies) is not
    # built
    sng_rule <- if (.rules_direct()) .meqTechActSng_rule(scen) else NULL
    tabs <- .tech_group_tables(scen, sng_rule = !is.null(sng_rule))
    if (is.null(.step_clock$memo)) .step_clock$memo <- new.env(parent = emptyenv())
    .step_clock$memo[[key]] <- list(fp = fp, value = tabs, left = names(tabs),
                                      sng_rule = sng_rule)
    hit <- .step_clock$memo[[key]]
  }
  for (nm in names) {
    if (nm == "meqTechActSng" && !is.null(hit$sng_rule)) {
      scen <- .set_map_rule(scen, nm, hit$sng_rule, empty_ok = TRUE)
      next
    }
    df <- hit$value[[nm]]
    if (!is.null(df) && nrow(df) > 0) scen <- .set_map(scen, nm, df, fmp)
    if (nm == "meqTechActSng") scen <- .set_map_rule(scen, nm, .meqTechActSng_rule(scen))
  }
  left <- setdiff(hit$left, names)
  if (length(left)) {
    hit$value[names] <- NULL
    hit$left <- left
    .step_clock$memo[[key]] <- hit
  } else {
    rm(list = key, envir = .step_clock$memo)
  }
  scen
}

.tech_group_inputs <- c("mvTechAct", "mvTechInp", "mvTechOut", "mTechOneComm",
                        "mTechInpGroup", "mTechOutGroup", "mTechGroupComm",
                        "pTechShare", "pTechCinp2use", "pTechCact2cout")

# All ten tech-group / share maps as a named list (NULL where empty).
# `sng_rule`: meqTechActSng is recorded as its rule, so the single-output
# domain is joined only for the technologies the coupling maps read it for.
.tech_group_tables <- function(scen, sng_rule = FALSE) {
  gdf <- function(nm) {
    p <- scen@modInp@parameters[[nm]]
    if (is.null(p)) return(NULL)
    d <- get_data_slot(p)
    if (is.null(d) || nrow(d) == 0) return(NULL)
    as.data.frame(d)
  }

  mvTechAct  <- gdf("mvTechAct")
  mvTechInp  <- gdf("mvTechInp")
  mvTechOut  <- gdf("mvTechOut")
  mTechOneComm   <- gdf("mTechOneComm")
  mTechInpGroup  <- gdf("mTechInpGroup")
  mTechOutGroup  <- gdf("mTechOutGroup")
  mTechGroupComm <- gdf("mTechGroupComm")
  pTechShare     <- gdf("pTechShare")
  pTechCinp2use  <- gdf("pTechCinp2use")
  pTechCact2cout <- gdf("pTechCact2cout")

  # Drop single-commodity domain cells whose conversion factor is EXPLICITLY zero.
  # The conversion params (pTechCinp2use / pTechCact2cout, defVal = 1) are stored
  # sparsely, so a cell ABSENT from `conv` carries the default (1, non-zero) and
  # must be KEPT — only cells set to 0 are removed. (The legacy stored `conv`
  # densely with all-1 values, so an inner-join happened to keep everything;
  # against sparse storage that inner-join wrongly drops every default-valued cell,
  # emptying the domain. Mirrors the optional refinement in the legacy `techSing*`.)
  refine <- function(dom, conv) {
    if (is.null(dom) || is.null(conv)) return(dom)
    if (is.null(conv$value)) return(dom)
    zero <- conv[!is.na(conv$value) & conv$value == 0, , drop = FALSE]
    if (nrow(zero) == 0) return(dom)
    keep <- intersect(colnames(dom), colnames(zero))
    zero <- dplyr::distinct(dplyr::select(zero, dplyr::all_of(keep)))
    out <- dplyr::anti_join(dom, zero, by = keep)
    if (nrow(out) == 0) return(NULL)
    out
  }
  nz <- function(df) if (is.null(df) || nrow(df) == 0) NULL else df

  # A coarse process's equations are indexed at ITS cell, while its INPUT flows
  # were spread down to the commodity's. Lift the input-derived domains once,
  # here, so every downstream domain (Sng2Sng, Grp2Sng, Sng2Grp, Grp2Grp and the
  # input share bounds) inherits the process's own cell. Idempotent, and the
  # identity when no process is coarser. Output domains need no lift -- outputs
  # are never spread (the no-disaggregation rule).
  lift <- function(df)
    .lift_flow_to_proc_timeslice(
      scen, .lift_flow_to_proc_region(scen, df, "tech"), "tech")

  # Single-commodity input / output domains.
  techSingInp <- if (!is.null(mvTechInp) && !is.null(mTechOneComm)) {
    nz(lift(refine(as.data.frame(merge0(mvTechInp, mTechOneComm)), pTechCinp2use)))
  } else NULL
  techSingOut <- if (!is.null(mvTechOut) && !is.null(mTechOneComm)) {
    dom <- mvTechOut
    if (isTRUE(sng_rule)) {
      need <- unique(c(mTechInpGroup$tech, techSingInp$tech))
      dom <- dom[dom$tech %in% need, , drop = FALSE]
    }
    nz(refine(as.data.frame(merge0(dom, mTechOneComm)), pTechCact2cout))
  } else NULL

  # Grouped input / output domains (domain x group-membership x group-commodity).
  # Raw (flow-level) and lifted (process-level) forms of the grouped input
  # domain: the ratio equations need the process's cell, the share bounds need
  # the group's own flow level.
  techGroupInpRaw <- if (!is.null(mvTechInp) && !is.null(mTechInpGroup) &&
                         !is.null(mTechGroupComm)) {
    nz(as.data.frame(merge0(as.data.frame(merge0(mvTechInp, mTechInpGroup)),
                            mTechGroupComm)))
  } else NULL
  techGroupInp <- nz(lift(techGroupInpRaw))
  techGroupOut <- if (!is.null(mvTechOut) && !is.null(mTechOutGroup) &&
                      !is.null(mTechGroupComm)) {
    nz(as.data.frame(merge0(as.data.frame(merge0(mvTechOut, mTechOutGroup)),
                            mTechGroupComm)))
  } else NULL

  # Share bounds (drop the value/type columns once filtered). A sparse value
  # parameter stores an UNSET dimension as NA ("applies to all"); such an all-NA
  # key column must be dropped before merge0, otherwise the literal NA-vs-value
  # timeslice join empties the domain (the share bound would silently never bind).
  share_map <- function(type) {
    if (is.null(pTechShare) || is.null(pTechShare$type)) return(NULL)
    s <- pTechShare[pTechShare$type == type & pTechShare$value > 0, ,
                    drop = FALSE]
    if (nrow(s) == 0) return(NULL)
    s <- s[, setdiff(colnames(s), c("value", "type")), drop = FALSE]
    keep <- vapply(s, function(col) !all(is.na(col)), logical(1))
    s[, keep, drop = FALSE]
  }
  has_groups <- !is.null(mTechInpGroup) || !is.null(mTechOutGroup)
  mpTechShareLo <- if (has_groups) share_map("lo") else NULL
  mpTechShareUp <- if (has_groups) share_map("up") else NULL

  out <- setNames(vector("list", 10), c(
    "meqTechActSng", "meqTechActGrp", "meqTechGrp2Sng", "meqTechSng2Grp",
    "meqTechSng2Sng", "meqTechGrp2Grp", "meqTechShareOutLo", "meqTechShareOutUp",
    "meqTechShareInpLo", "meqTechShareInpUp"))
  put <- function(out, nm, df) {
    out[nm] <- list(df)
    out
  }

  # Activity index maps.
  # the output domain lifted once (ActSng and Sng2Sng both use it); the input
  # domain `techSingInp` is lifted above already, and lifting is idempotent
  techSingOutL <- lift(techSingOut)
  if (!isTRUE(sng_rule)) out <- put(out, "meqTechActSng", techSingOutL)
  if (!is.null(mTechOutGroup) && !is.null(mvTechAct)) {
    out <- put(out, "meqTechActGrp",
                   as.data.frame(merge0(mvTechAct, mTechOutGroup)))
  }

  # Cross input/output coupling maps.
  if (!is.null(mTechInpGroup) && !is.null(techSingOut)) {
    out <- put(out, "meqTechGrp2Sng",
                   as.data.frame(merge0(mTechInpGroup, techSingOut)))
  }
  if (!is.null(mTechOutGroup) && !is.null(techSingInp)) {
    out <- put(out, "meqTechSng2Grp",
                   as.data.frame(merge0(mTechOutGroup, techSingInp)))
  }
  if (!is.null(techSingInp) && !is.null(techSingOut)) {
    out <- put(out, "meqTechSng2Sng",
                   as.data.frame(merge0(
                     techSingInp, techSingOutL,
                     by = c("tech", "region", "year", "timeslice"),
                     suffixes = c("", ".1"))))
  }
  if (!is.null(mTechInpGroup) && !is.null(mTechOutGroup) &&
      !is.null(mvTechAct)) {
    g2g <- as.data.frame(merge0(
      as.data.frame(merge0(mTechInpGroup, mTechOutGroup,
                           by = "tech", suffixes = c("", ".1"))),
      mvTechAct))
    out <- put(out, "meqTechGrp2Grp", g2g)
  }

  # Share index maps.
  if (!is.null(mpTechShareLo) && !is.null(techGroupOut)) {
    out <- put(out, "meqTechShareOutLo",
                   as.data.frame(merge0(mpTechShareLo, techGroupOut)))
  }
  if (!is.null(mpTechShareUp) && !is.null(techGroupOut)) {
    out <- put(out, "meqTechShareOutUp",
                   as.data.frame(merge0(mpTechShareUp, techGroupOut)))
  }
  # A share relates flows to FLOWS, so it arguably belongs at the coarsest flow
  # level in its group rather than at the process's level (where the ratio and
  # capacity equations live, because those relate activity and capacity).
  # NOT DONE: the share's level is set by the domain AND by `pTechShare`, which
  # is interpolated at the PROCESS's timeframe -- with the domain moved down the
  # parameter lookup misses and the bound silently stops binding (measured).
  # Moving it needs the parameter expanded to the group's flow slices, or a
  # second slice dimension on the domain. `.lift_to_group_level()` is the
  # domain half, kept and tested for when that lands.
  if (!is.null(mpTechShareLo) && !is.null(techGroupInp)) {
    out <- put(out, "meqTechShareInpLo",
                   as.data.frame(merge0(mpTechShareLo, techGroupInp)))
  }
  if (!is.null(mpTechShareUp) && !is.null(techGroupInp)) {
    out <- put(out, "meqTechShareInpUp",
                   as.data.frame(merge0(mpTechShareUp, techGroupInp)))
  }
  out
}

# Names handled by the C3 group/share builder.
.tech_group_maps <- c(
  "meqTechActSng", "meqTechActGrp", "meqTechGrp2Sng", "meqTechSng2Grp",
  "meqTechSng2Sng", "meqTechGrp2Grp", "meqTechShareInpLo", "meqTechShareInpUp",
  "meqTechShareOutLo", "meqTechShareOutUp"
)

# --------------------------------------------------------------------------- #
# Ramping constraints (C-ramp).
#
# `mTechRampUp` / `mTechRampDown` index the inter-timeslice ramping limits. Each map
# is the ramp parameter domain (tech/region/year/timeslice), restricted to the
# activity domain, with the "next" timeslice (`timeslicep`) appended. The next-timeslice map
# depends on whether a technology operates on the full-year cycle
# (`mTimesliceFYearNext`) or the regular timeslice cycle (`mTimesliceNext`); `fullYear` is a
# per-technology flag, so techs are split accordingly.
# --------------------------------------------------------------------------- #
.ramp_maps <- c("mTechRampUp", "mTechRampDown")

# A ramp declared where the model does not step is INERT, and silently so.
#
# A ramp limit becomes an equation only where its timeslice survives TWO
# restrictions: the activity domain (`mvTechAct`), and the successor relation
# that supplies `timeslicep`. A timeslice of a coarser timeframe passes
# neither -- the technology has no activity variable at `ANNUAL`, and
# `ANNUAL` has no successor at its own level -- so a `rampup` declared there
# is stored as a parameter, gates nothing, and changes no result. Measured on
# a four-slice fixture: `timeslice = "ANNUAL"` solved bit-identically to
# declaring no ramp at all, while the same value with the column left out
# bound and moved the objective.
#
# Leaving the `timeslice` column out is the form to use: the limit is a time
# in hours and the equation already scales it by the step, so it needs no
# per-timeslice declaration. Naming timeslices is for a machine whose ramp
# genuinely differs across the year.
#
# Reported rather than refused: a model whose ramp is inert still solves, and
# correctly -- it is the model without that ramp -- so stopping an existing
# model mid-interpolation would cost more than it saves. This follows the
# advisory a part that is neither priced nor bounded raises.
#' @noRd
.ramp_inert_warn <- function(src, res, map_name) {
  if (!is.data.frame(src) || !nrow(src) ||
      !all(c("tech", "timeslice") %in% names(src))) {
    return(invisible(NULL))
  }
  # A NA timeslice is the wildcard "every timeslice", which is the correct
  # declaration and never inert.
  d <- src[!is.na(src$timeslice), c("tech", "timeslice"), drop = FALSE]
  if (!nrow(d)) return(invisible(NULL))
  got <- if (is.data.frame(res) && nrow(res) &&
             all(c("tech", "timeslice") %in% names(res))) {
    unique(paste(res$tech, res$timeslice))
  } else character(0)
  d <- unique(d)
  d <- d[!paste(d$tech, d$timeslice) %in% got, , drop = FALSE]
  if (!nrow(d)) return(invisible(NULL))
  col <- if (grepl("Down$", map_name)) "rampdown" else "rampup"
  by <- split(as.character(d$timeslice), as.character(d$tech))
  shown <- utils::head(names(by), 3)
  txt <- vapply(shown, function(k) {
    paste0(k, ": ", paste(utils::head(by[[k]], 4), collapse = ", "),
           if (length(by[[k]]) > 4) ", ..." else "")
  }, character(1))
  warning(length(by), " process(es) declare `", col, "` at timeslices the ",
          "model does not step through (",
          paste(txt, collapse = "; "),
          if (length(by) > length(shown)) ", ..." else "",
          "), so no ramp equation is written there and the limit does ",
          "nothing. A ramp pairs a timeslice with its successor inside the ",
          "activity domain, and a timeslice of a coarser timeframe has ",
          "neither. Leave the `timeslice` column out of `@af` to ramp at ",
          "every timeslice, or declare it on the timeslices the model steps ",
          "through.", call. = FALSE)
  invisible(NULL)
}

.build_ramp_maps <- function(scen, names, fmp) {
  gdf <- function(nm) {
    p <- scen@modInp@parameters[[nm]]
    if (is.null(p)) return(NULL)
    d <- get_data_slot(p)
    if (is.null(d) || nrow(d) == 0) return(NULL)
    as.data.frame(d)
  }

  # Per-technology fullYear flag.
  fy <- apply_to_scenario_data(
    scen = scen, classes = "technology", as_list = TRUE,
    func = function(obj) {
      out <- list()
      out[[obj@name]] <- data.frame(tech = obj@name,
                                    fullYear = isTRUE(obj@fullYear),
                                    stringsAsFactors = FALSE)
      out
    }
  )
  fy <- if (length(fy) == 0) NULL else dplyr::bind_rows(fy)
  fy_techs <- if (is.null(fy)) character(0) else fy$tech[fy$fullYear]

  mvTechAct   <- gdf("mvTechAct")
  timesliceNextFY <- gdf("mTimesliceFYearNext")
  timesliceNext   <- gdf("mTimesliceNext")
  .ys_fy <- .year_successor_df(scen, "next_in_year")
  .ys_pf <- .year_successor_df(scen, "next_in_timeframe")
  if (!is.null(.ys_fy)) timesliceNextFY <- .ys_fy
  if (!is.null(.ys_pf)) timesliceNext <- .ys_pf

  build_one <- function(scen, src_name, map_name) {
    if (!(map_name %in% names)) return(scen)
    p <- scen@modInp@parameters[[map_name]]
    src <- gdf(src_name)
    if (is.null(src)) return(.set_map(scen, map_name, NULL, fmp))
    m <- src[, setdiff(colnames(src), "value"), drop = FALSE]
    # Restrict to the activity domain when the source carries fewer dimensions
    # than the target map (i.e. before `timeslicep` is appended). The source is
    # read while still FOLDED: a fully-NA dimension is a wildcard ("all
    # members") and must not constrain the join -- merge0 joins on shared
    # columns and NA never matches an explicit member, which would wrongly
    # empty the map (this kept mTechRampUp/Down empty and ramps inert). Drop
    # fully-NA source columns; the activity domain supplies those dimensions.
    if (!is.null(mvTechAct) && ncol(m) != length(p@dimSets)) {
      keep <- vapply(m, function(col) !all(is.na(col)), logical(1))
      m <- as.data.frame(merge0(mvTechAct, m[, keep, drop = FALSE]))
    }
    if (nrow(m) == 0) {
      .ramp_inert_warn(src, NULL, map_name)
      return(.set_map(scen, map_name, NULL, fmp))
    }
    join_next <- function(df, nextmap) {
      if (is.null(nextmap) || nrow(df) == 0) return(NULL)
      # as in the storage balance: a sampled year ramps within its own cycle,
      # so the successor comes from that year's relation and no pair names a
      # slice the year does not have
      by <- if ("year" %in% colnames(nextmap) && "year" %in% colnames(df)) {
        c("year", "timeslice")
      } else {
        "timeslice"
      }
      dplyr::left_join(df, nextmap, by = by)
    }
    fy_part <- if (length(fy_techs) > 0) {
      join_next(m[m$tech %in% fy_techs, , drop = FALSE], timesliceNextFY)
    } else NULL
    no_part <- join_next(m[!(m$tech %in% fy_techs), , drop = FALSE], timesliceNext)
    res <- dplyr::bind_rows(fy_part, no_part)
    if (is.null(res) || nrow(res) == 0) {
      .ramp_inert_warn(src, NULL, map_name)
      return(.set_map(scen, map_name, NULL, fmp))
    }
    # a pair with no successor is dropped here, so judge the declaration
    # against what actually gates
    res <- res[!is.na(res$timeslicep), , drop = FALSE]
    .ramp_inert_warn(src, res, map_name)
    if (nrow(res) == 0) return(.set_map(scen, map_name, NULL, fmp))
    .set_map(scen, map_name,
             dplyr::distinct(dplyr::select(res, dplyr::any_of(p@dimSets))), fmp)
  }

  scen <- build_one(scen, "pTechRampUp", "mTechRampUp")
  scen <- build_one(scen, "pTechRampDown", "mTechRampDown")
  scen
}

#' Build constraint mappings (recipe 7)
#'
#' @param scen scenario object.
#' @param names character vector of constraint mapping names to build.
#' @param fmp function mapping a parameter name to its on-disk path.
#' @returns updated scenario object.
#' @keywords internal
recipe_constraint <- function(scen, names, fmp) {
  names <- unique(names)

  # 1. Regular "domain x filtered-source" maps from the registry.
  for (nm in intersect(names, names(.constraint_map_def))) {
    scen <- .build_constraint_join_map(scen, nm, .constraint_map_def[[nm]], fmp)
  }

  # 2. Bespoke maps.
  if ("meqStorageLevel" %in% names) {
    scen <- .build_meqStorageLevel(scen, fmp)
  }
  if ("meqTradeCapFlow" %in% names) {
    scen <- .build_meqTradeCapFlow(scen, fmp)
  }

  # C3 technology group / share maps (computed together from shared intermediates).
  if (length(intersect(names, .tech_group_maps)) > 0) {
    scen <- .build_tech_group_maps(scen, names, fmp)
  }

  # Ramping maps (per-technology next-timeslice attachment).
  if (length(intersect(names, .ramp_maps)) > 0) {
    scen <- .build_ramp_maps(scen, names, fmp)
  }

  # 3. Report any remaining maps not yet implemented in the engine.
  handled <- c(
    names(.constraint_map_def), "meqStorageLevel",
    "meqTradeCapFlow", .tech_group_maps, .ramp_maps,
    .constraint_maps_built_in_filter, .constraint_maps_built_elsewhere,
    .constraint_maps_empty_legacy
  )
  pending <- setdiff(names, handled)
  if (length(pending) > 0) {
    .say("recipe 'constraint': ", length(pending),
            " mapping(s) pending engine implementation: ",
            paste(pending, collapse = ", "))
  }
  scen
}

# --------------------------------------------------------------------------- #
# Recipe: cost_agg (top-level cost aggregation domains)
# --------------------------------------------------------------------------- #

# NOTE: `recipe_cost_agg` + `.cost_agg_maps_empty_legacy` superseded by
# R/mapping-builders.R (registry) and retired.

# --------------------------------------------------------------------------- #
# Driver
# --------------------------------------------------------------------------- #

#' Build mapping parameters for a scenario, in recipe (dependency) order
#'
#' @param scen scenario object with sets already populated from model objects.
#' @param fmp function mapping a parameter name to its on-disk path. When
#'   `NULL`, parameters are kept in memory.
#' @param spec mapping specification (defaults to `load_mapping_spec()`).
#' @param recipes character vector of recipes to run (defaults to all, in
#'   `.mapping_recipe_order`).
#' @param maps optional character vector: build only these maps of the recipes.
#' @returns updated scenario object.
#' @keywords internal
build_mappings <- function(scen, fmp = NULL,
                           spec = load_mapping_spec(),
                           recipes = .mapping_recipe_order,
                           maps = NULL) {
  if (is.null(fmp)) fmp <- function(x) NULL
  by_recipe <- mappings_by_recipe(spec)
  builders <- .get_mapping_builders()
  .n_map <- sum(vapply(recipes, function(rc) {
    nms <- by_recipe[[rc]]
    if (!is.null(maps)) nms <- intersect(nms, maps)
    length(nms)
  }, integer(1)))
  .prg <- if (.n_map > 1L) .progressor(steps = .n_map) else NULL

  for (rc in recipes) {
    nms <- by_recipe[[rc]]
    if (!is.null(maps)) nms <- intersect(nms, maps)
    if (length(nms) == 0) next
    # Per-mapping registry takes precedence; registered names are built by their
    # map_<Name>() function, the rest fall back to this family's recipe_*().
    # Iterate in REGISTRY order (not spec order) so families with intra-family
    # dependencies (e.g. filter: mvTechAct before mvTechInp) build correctly via
    # their `.<family>_builders` list order.
    reg <- intersect(names(builders), nms)
    for (nm in reg) {
      .t0 <- Sys.time()
      .prg_tick(.prg, message = nm)
      scen <- builders[[nm]](scen, fmp)
      .interp_map_tick(nm, rc, as.numeric(Sys.time() - .t0, units = "secs"))
    }
    nms <- setdiff(nms, reg)
    if (length(nms) == 0) next
    .prg_tick(.prg, amount = length(nms), message = rc)
    scen <- switch(rc,
      membership = recipe_membership(scen, nms, fmp),
      closure    = recipe_closure(scen, nms, fmp),
      calendar   = recipe_calendar(scen, nms, fmp),
      # lifespan fully migrated to R/mapping-builders.R (registry); no fallback.
      value      = recipe_value(scen, nms, fmp),
      # filter fully migrated to R/mapping-filter.R (registry); no fallback.
      constraint = recipe_constraint(scen, nms, fmp),
      # cost_agg fully migrated to R/mapping-builders.R (registry); no fallback.
      # The remaining recipes are implemented incrementally; until each is
      # wired in, report the pending mappings rather than failing the pipeline.
      {
        .say("recipe '", rc, "': ", length(nms),
                " mapping(s) pending engine implementation")
        scen
      }
    )
  }
  scen
}


# ---------------------------------------------------------------------------
# (was R/mapping_helpers.R, merged 2026-09-20)
# ---------------------------------------------------------------------------

# =========================================================================== #
# mapping_helpers.R
#
# Shared primitives for the per-mapping builder functions (R/map_<family>.R).
# These are the reusable pieces a `map_<Name>(scen, fmp)` function calls; the
# per-mapping function supplies the variation (source parameter, window, bound
# types, ...) as plain arguments instead of a spec/def-table row.
#
# (Other primitives — `.set_map`, `merge0`, `get_data_slot`, `d2p`,
# `.reduce_*`, `.io_row_maps`, `apply_to_scenario_data` — currently live in
# mapping_engine.R / obj2modInp*.R and are reachable in the package namespace;
# they migrate here as the recipes they belong to are retired.)
# =========================================================================== #

# .gds(): read an already-built map/parameter from the scenario as a plain
# data.frame, NULL when absent or empty. The per-mapping builders use this to read
# the dependency maps they intersect/aggregate (every intermediate is a persisted
# parameter, so build order is the only requirement).
.gds <- function(scen, nm) {
  p <- scen@modInp@parameters[[nm]]
  if (is.null(p)) return(NULL)
  d <- get_data_slot(p)
  if (is.null(d) || nrow(d) == 0) return(NULL)
  as.data.frame(d)
}

# .filt_cr(): restrict commodity flows to feasible (commodity, region) pairs via
# the commodity-region closure map mCommReg. Empty mCommReg -> empty result (no
# commodity is reachable). `region_col` names the region column when it is not
# literally "region" (e.g. trade `src`/`dst`).
# `reach = TRUE`: a technology input -- REACHABILITY within the commodity's
# balancing cell (`.commreg_reach()`), not mCommReg's own regions. It widens the
# membership test only; the domain's regions still come from the process, so no
# row is ever created here. Not to be confused with `.flow_region_spread()`,
# which does create rows (a coarse process's flows moved down).
.filt_cr <- function(scen, df, region_col = "region", reach = FALSE) {
  if (is.null(df) || nrow(df) == 0) return(df)
  df <- as.data.frame(df)
  cr <- .gds(scen, "mCommReg")
  if (is.null(cr) || nrow(cr) == 0) return(df[0, , drop = FALSE])
  if (isTRUE(reach)) cr <- as.data.frame(.commreg_reach(scen)(dplyr::as_tibble(as.data.frame(cr)[, c("comm", "region")])))
  by <- if (region_col == "region") {
    c("comm", "region")
  } else {
    c("comm", stats::setNames("region", region_col))
  }
  dplyr::semi_join(df, cr, by = by)
}

# .fold_join(): inner-join `dom` with a possibly-FOLDED `src` (a parameter read
# mid-recipe, before unfolding). A fully-NA `src` column is a wildcard ("all
# members") and must NOT constrain the join — a plain join keys on shared columns
# and NA never matches an explicit member, which would wrongly drop every `dom`
# row and empty the map. Drop fully-NA `src` columns, then join on the shared
# remaining columns; the explicit-membered `dom` supplies the wildcarded dims.
# (Canonical form of the fold-aware fix also applied in value_on_window,
# .build_constraint_join_map and .build_tech_group_maps' refine.)
.fold_join <- function(dom, src) {
  if (is.null(src) || nrow(as.data.frame(src)) == 0) return(src)
  src <- as.data.frame(src)
  keep <- vapply(src, function(col) !all(is.na(col)), logical(1))
  src <- src[, keep, drop = FALSE]
  by <- intersect(colnames(as.data.frame(dom)), colnames(src))
  if (length(by) == 0) return(as.data.frame(dom))
  dplyr::inner_join(as.data.frame(dom), src, by = by)
}

# value_on_window(): domain of a derived "value" map = the points where one or
# more interpolated p* parameters carry a defined (non-NA) value, projected onto
# the map's dimensions and optionally intersected with a lifespan window map.
#
# Domain membership is STRUCTURAL: a defined value belongs to the domain even when
# it equals the parameter default (e.g. a zero cost). Only NA values carry no
# domain information and are dropped. (Port of the former `.build_value_map_std`.)
#
# @param source character vector of source p* parameter names.
# @param window optional lifespan window map name to intersect with (NULL = none).
# @param gate   optional scenario settings flag that must be TRUE to build the map.
value_on_window <- function(scen, name, source, window = NULL, gate = NULL, fmp) {
  p <- scen@modInp@parameters[[name]]
  if (is.null(p)) return(scen)
  if (!is.null(gate) && !isTRUE(slot(scen@settings, gate))) return(scen)
  dims <- p@dimSets

  src <- NULL
  for (sp in source) {
    sp_par <- scen@modInp@parameters[[sp]]
    if (is.null(sp_par)) next
    sd <- get_data_slot(sp_par)
    if (is.null(sd) || nrow(sd) == 0) next
    sd <- as.data.frame(sd)
    if (!is.null(sd$value)) sd <- sd[!is.na(sd$value), , drop = FALSE]
    if (nrow(sd) == 0) next
    sd <- sd |> dplyr::select(dplyr::any_of(dims)) |> dplyr::distinct()
    src <- dplyr::bind_rows(src, sd)
  }
  if (is.null(src) || nrow(src) == 0) return(scen)
  src <- dplyr::distinct(src)

  if (!is.null(window)) {
    win_par <- scen@modInp@parameters[[window]]
    win <- if (is.null(win_par)) NULL else get_data_slot(win_par)
    if (is.null(win) || nrow(win) == 0) return(scen)
    # The source parameter is read at recipe time while still FOLDED: a NA in
    # a key column is a wildcard ("all members") and must not constrain the
    # join with the explicit-membered window (`merge0` joins on shared columns
    # and NA never matches an explicit member). Wildcards are PER ROW, not per
    # column: one object's year-NA cost row sits beside another's year-keyed
    # rows in the same parameter, and a column-level fully-NA test silently
    # dropped the NA rows of every mixed column (a technology's varom vanished
    # from `mTechVarom` whenever any other technology keyed its varom by
    # year). Split by the rows' NA pattern and join each group on its non-NA
    # columns; the window supplies the wildcarded dimensions.
    win <- as.data.frame(win)
    src_df <- as.data.frame(src)
    na_pat <- apply(is.na(src_df), 1L, paste, collapse = "")
    df <- dplyr::distinct(dplyr::bind_rows(lapply(
      split(src_df, na_pat),
      function(g) {
        keep <- vapply(g, function(col) !all(is.na(col)), logical(1))
        merge0(win, g[, keep, drop = FALSE])
      }
    )))

    # ... but only if the window HAS that dimension. When neither side carries it
    # -- a region-folded source against a window with no region column -- `df` is
    # left short of a map dimension and .set_map() then produces an EMPTY map,
    # silently. mTradeEac hits exactly this: pTradeEac is region-folded whenever
    # the user supplies `@invcost$eac` without `invcost` (nothing rewrites it
    # region-explicitly), and mTradeNew is (trade, year), so the annuity domain
    # came out empty and the trade capital cost vanished from the objective.
    # Expand any such dimension over its set members, as .policy_cost_map()
    # already does for a NA region (R/mapping-builders.R).
    for (d in setdiff(dims, names(df))) {
      members <- scen@modInp@sets[[d]]
      if (length(members) == 0) next
      df <- merge0(df, stats::setNames(
        data.frame(members, stringsAsFactors = FALSE), d))
    }
  } else {
    df <- src
  }
  .set_map(scen, name, df, fmp)
}

# weather_map(): set of (weather, entity[, comm]) keys carrying a weather-dependent
# availability bound, from an interpolated bounds parameter, selecting the relevant
# bound `types` and projecting onto the map's dimensions. (Port of the former
# `.build_weather_map`; "Up" maps take up/fx, "Lo" maps take lo/fx.)
weather_map <- function(scen, name, source, types, fmp) {
  p <- scen@modInp@parameters[[name]]
  if (is.null(p)) return(scen)
  sp <- scen@modInp@parameters[[source]]
  if (is.null(sp)) return(scen)
  sd <- get_data_slot(sp)
  if (is.null(sd) || nrow(sd) == 0) return(scen)
  sd <- as.data.frame(sd)
  if (!is.null(sd$type)) sd <- sd[sd$type %in% types, , drop = FALSE]
  if (nrow(sd) == 0) return(scen)
  df <- dplyr::distinct(dplyr::select(sd, dplyr::any_of(p@dimSets)))
  .set_map(scen, name, df, fmp)
}


# ---------------------------------------------------------------------------
# (was R/mapping_registry.R, merged 2026-09-20)
# ---------------------------------------------------------------------------

# =========================================================================== #
# mapping_registry.R
#
# Registry of per-mapping builder functions. The refactor replaces the generic
# spec-driven recipe engine (`recipe_*` in mapping_engine.R) with one named
# function per mapping, `map_<Name>(scen, fmp) -> scen`, calling the shared
# helpers in `mapping_helpers.R`.
#
# `.mapping_builders` maps a mapping NAME to its builder function. `build_mappings()`
# consults this registry first; any mapping NOT registered falls back to the legacy
# `recipe_*` for its family. Families migrate one at a time: while the registry is
# empty every mapping falls back, so behaviour is identical to before.
#
# To add a mapping (user-extensibility goal): declare it in `mappings.yml`
# (type: map, dimSets), declare its variable/equation linkage in `maps.R`, write a
# `map_<Name>(scen, fmp)` function, and register it here.
# =========================================================================== #

# Per-family builder lists, each a named list (mapping name -> function(scen, fmp)),
# defined in the R/map_<family>.R files. Listed here by NAME and assembled at
# call-time (not source-time) so package source/collate order is irrelevant.
.mapping_builder_lists <- c(
  ".membership_builders", ".closure_builders", ".calendar_builders",
  ".region_builders",
  ".lifespan_builders", ".value_builders", ".filter_builders",
  ".constraint_builders", ".cost_agg_builders"
)

# Assemble the name -> builder registry from whichever family lists currently exist.
.get_mapping_builders <- function() {
  reg <- list()
  for (v in .mapping_builder_lists) {
    b <- get0(v, envir = asNamespace("energyRt"), ifnotfound = NULL)
    if (!is.null(b)) reg <- utils::modifyList(reg, b)
  }
  reg
}
