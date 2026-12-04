# =============================================================================#
# base_year.R — a milestone that is given rather than decided.
#
# Every year in `horizon@intervals$mid` becomes a solver year, and there is no
# "present but fixed" state: a year is either in the LP or absent from it. So a
# base year whose values are known had to be pinned from inside the same LP --
# an investment ban, retirement bounds, availability bounds keyed to
# `min(years)` -- or isolated into a second model built for the purpose.
#
# Marking it instead splits one horizon three ways: the milestones before the
# base year, which are history and enter no LP at all; the base year alone,
# which is solved on its own; and the rest, which is what the projection
# optimises. What the base year decided crosses as `stock` (exogenous, sunk,
# no EAC), and every year that left -- history and base year alike -- still
# anchors interpolation, because the interpolation grid already includes anchor
# years outside the solved set.
#
# Slicing the interval table, rather than flagging a year inside it, is what
# keeps this consistent: `mMilestoneFirst`, `mMilestoneNext`, the invest/stock
# windows and the stock path all derive from `intervals$mid` or `sets$year`, so
# a slice moves them together. A flag would leave `mMilestoneFirst` naming a
# year the LP does not contain, which is where the stock initial condition is
# read.
# =============================================================================#

#' @include class-horizon.R carry.R
NULL

#' The base year a horizon marks, or NULL
#'
#' Read through the object's attributes rather than through `@base_year`:
#' `.hasSlot()` tests the CLASS, which has the slot, while a horizon
#' deserialized from a store written before it does not carry the data, and
#' `@base_year` on one of those errors with "no slot of name". The same guard
#' `.upgrade_model_storages()` uses for `inp2stg`.
#' @noRd
.base_year <- function(horizon) {
  if (is.null(horizon) || !isS4(horizon)) return(NULL)
  if (!("base_year" %in% names(attributes(horizon)))) return(NULL)
  by <- as.integer(attr(horizon, "base_year"))
  by <- by[!is.na(by)]
  if (!length(by)) NULL else by[[1]]
}

# Which part of a marked horizon this object solves: "by", "main", or
# character(0) when it is an unsplit horizon. Stored in `@misc` rather than as
# a slot so a horizon saved before this existed still loads.
#' @noRd
.solve_part <- function(horizon) {
  if (is.null(horizon) || !isS4(horizon)) return(character())
  p <- tryCatch(horizon@misc$solve_part, error = function(e) NULL)
  if (is.null(p)) character() else as.character(p)
}

# The milestones the LP contains, as opposed to the years the horizon
# describes. They differ once a base year is marked: the horizon still lists
# every milestone, so a saved scenario can report the whole span, while the LP
# holds only its own part. Membership, not solution state -- these are the
# years that WILL be solved, named before any solve has happened.
#
# Everything that derives LP structure -- the milestone maps, the invest and
# stock windows, the stock path -- must use this rather than
# `horizon@intervals$mid`, or a projection silently gains a base-year column.
#
# Returns an ascending integer vector; every milestone for an unsplit horizon.
#' @noRd
.lp_years <- function(horizon) {
  if (is.null(horizon) || !isS4(horizon)) return(integer())
  mids <- as.integer(horizon@intervals$mid)
  by <- .base_year(horizon)
  part <- .solve_part(horizon)
  if (is.null(by) || !length(part)) return(sort(mids))
  switch(part[[1]],
    by = sort(mids[mids == by]),
    main = sort(mids[mids > by]),
    sort(mids))
}

# Split a marked horizon into the problems it describes:
#
#   $by       the base year alone, solved on its own
#   $main     the projection, which is what the solver optimises
#   $history  the milestones BEFORE the base year, as an integer vector --
#             optimised nowhere. Deliberately not a horizon: nothing should be
#             able to hand it to a solver.
#
# NULL when the horizon marks no base year, which is how every caller tests
# for the mark.
#
# The one definition of the split, shared by solve_base_year(),
# interpolate_model() and solve_guided()'s base stage. Two traps it exists to
# hold in one place:
#
#   * each half is a ROW SLICE of the original interval table, so every
#     milestone it keeps has exactly the start/mid/end it had -- period
#     lengths, and therefore cost weights, are untouched. And
#     `force_BY_interval_to_1_year` is off, or each half would synthesise a
#     fresh one-year first interval and reweight the very years being split.
#
#   * both halves keep the ORIGINAL `@period`, reassigned after construction
#     because newHorizon() trims it to the slice. The bounds path interpolates
#     across `range(approxim$year)`, which IS `horizon@period`, so a trimmed
#     period would clamp every bound's extrapolation to the slice's first
#     milestone -- including bounds anchored in the dropped history.
#
# Dropping a declared milestone is never silent: with history, one message
# names the years that left. Their data is not lost -- a year outside the
# solved set still drives interpolation, whose grid is the milestones extended
# by the anchor years present in the data.
#' @noRd
.by_split <- function(horizon) {
  by <- .base_year(horizon)
  if (is.null(by)) return(NULL)
  # already a half: the mark is kept now, so the part marker is what makes
  # splitting idempotent
  if (length(.solve_part(horizon))) return(NULL)
  iv <- as.data.frame(horizon@intervals)
  mids <- as.integer(iv$mid)
  if (!(by %in% mids)) {
    stop("The horizon marks base year ", by, ", which is not among its ",
         "milestones (", paste(mids, collapse = ", "), ").", call. = FALSE)
  }
  if (!any(mids > by)) {
    stop("The horizon marks its last milestone (", by, ") as the base year, ",
         "leaving nothing to project.", call. = FALSE)
  }
  # Each half keeps the WHOLE interval table and records which part of it it
  # solves. The scenario can then describe every milestone it is about --
  # reporting reads `intervals$mid` and sees 2025..2060 -- while the LP reads
  # `.lp_years()` and sees only its own part. Slicing the table instead
  # made the two indistinguishable: a saved projection could not say that a
  # base year existed, let alone what it decided.
  cut <- function(part) {
    h <- newHorizon(intervals = iv, force_BY_interval_to_1_year = FALSE,
                    name = .horizon_name(horizon),
                    desc = horizon@desc)
    # the interpolation range is the whole horizon's -- newHorizon() trims
    # `period` to the intervals, and bounds extrapolation reads it
    h@period <- horizon@period
    # the mark is KEPT, not cleared: .lp_years() needs it to know which
    # milestones belong to which part
    h@base_year <- as.integer(by)
    h@misc$solve_part <- part
    h
  }
  history <- sort(mids[mids < by])
  # One line, always: a declared milestone leaving the model must be said out
  # loud, and so must the fact that its data is still read.
  if (length(history)) {
    .say("base year ", by, ": ", length(history),
            " milestone(s) before it (", paste(history, collapse = ", "),
            ") are historical and enter no LP; their data still anchors ",
            "interpolation")
  }
  list(by = cut("by"), main = cut("main"), history = history)
}

# The segment a build solves, known before the horizon is split: the one
# asked for, else the projection when a base-year source is given, else the
# whole horizon.
#' @noRd
.by_segment <- function(segment, source) {
  if (!is.null(segment)) return(segment)
  given <- !is.null(source) &&
    !(is.character(source) && (!length(source) || !nzchar(source[1])))
  if (given) "projection" else "full"
}

# The horizon's part of a scenario folder name. A base-year solve is named
# after the year alone (`BY2025`), the LP holding nothing else; a projection
# keeps the horizon name and adds `plan`; a horizon solved whole, or one that
# marks no base year, is its own name. `segment` names the part for a horizon
# that is not split yet.
#' @noRd
.horizon_dir_part <- function(horizon, segment = NULL) {
  nm <- tryCatch(as.character(horizon@name), error = function(e) character())
  by <- .base_year(horizon)
  if (is.null(by)) return(nm)
  part <- .solve_part(horizon)
  if (!length(part) && !is.null(segment)) {
    part <- switch(segment, base_year = "by", projection = "main", character())
  }
  if (!length(part)) return(nm)
  if (identical(part[[1]], "by")) paste0("BY", by) else c(nm, "plan")
}

# A horizon's name, or one derived from its milestones when it has none.
.horizon_name <- function(horizon) {
  nm <- as.character(horizon@name)
  nm <- nm[nzchar(nm)]
  if (length(nm)) return(nm[1])
  mids <- as.integer(horizon@intervals$mid)
  if (!length(mids)) return("h")
  sprintf("Y%d_%d", min(mids), max(mids))
}

# --- the base-year solve ----------------------------------------------------#

# Observed history has known retirements, not chosen ones. Left on,
# `optimizeRetirement` lets a base year retire its own observed fleet to save
# fixed cost, and the ledger then consumes those retirements FIFO against the
# OLDEST carried vintages (.carried_at()) -- arbitrary for a past year, and it
# mis-dates everything carried forward. Off by default; `TRUE` is for a base
# period that genuinely contains a decided retirement.
# The same split solve_model() makes (R/solve.R): arguments belonging to the
# solver run rather than to interpolation.
.by_solve_args <- function() {
  c("solver.dir", "transient", "tmp.dir", "tmp.del", "force", "read.solution",
    "wait", "verbose", "echo", "run", "run.conflict", "n.threads", "invisible",
    "show.output.on.console", "open.folder",
    # write-stage arguments: without them here, `solve_model(round = )` is
    # routed to `interpolate_model()`, which has no such argument
    "round", "round_tol", "log", "exclude")
}


.by_freeze_retirement <- function(mod) {
  objs <- tryCatch(.model_objects(mod), error = function(e) list())
  n <- 0L
  for (nm in names(mod@data)) {
    repo <- mod@data[[nm]]
    if (!isS4(repo) || !methods::.hasSlot(repo, "data")) next
    for (i in seq_along(repo@data)) {
      o <- repo@data[[i]]
      if (!methods::.hasSlot(o, "optimizeRetirement")) next
      if (!isTRUE(o@optimizeRetirement)) next
      o@optimizeRetirement <- FALSE
      repo@data[[i]] <- o
      n <- n + 1L
    }
    mod@data[[nm]] <- repo
  }
  attr(mod, "n_frozen") <- n
  mod
}

#' Solve the base year of a marked horizon
#'
#' @description
#' Solves the base year on its own, as an own-problem variant, and returns the
#' ledger of what it decided. This is the solve the projection does not
#' contain: with `base_year` marked, the projection's LP has no base-year
#' variables at all.
#'
#' @details
#' Endogenous retirement is switched off for this solve unless
#' `optimize_retirement = TRUE`. A past year's retirements are observed, not
#' chosen, and a base year left free to retire its own fleet mis-dates every
#' vintage carried forward.
#'
#' What crosses to the projection is **only what this solve decided** — the
#' ledger's `newcap`. The model's own `@stock`, which is where observed history
#' lives and which already carries its vintages, is left alone.
#'
#' The LP is the base year alone. Milestones before it are history and are
#' solved here no more than they are in the projection; their data still
#' anchors interpolation.
#'
#' @param object a model, or an interpolated scenario, whose horizon marks a
#'   `base_year`.
#' @param name scenario name; defaults to the object's own.
#' @param solver solver options, as [solve_scenario()] takes.
#' @param optimize_retirement allow the base year to retire stock endogenously.
#' @param capacity `"fixed"` (default) pins TOTAL capacity at the declared
#'   stock: the base year dispatches an observed fleet, it does not plan one.
#'   Blocking investment alone would not do it -- with retirement free the
#'   total could still fall -- so this pairs with `optimize_retirement`.
#'   `"free"` restores the old behaviour, in which any process without an
#'   explicit `ncap.up` may be built in the base year.
#' @param relax process names left free to invest despite `capacity =
#'   "fixed"`. Where an observed fleet cannot serve an observed load, letting
#'   a named process correct the stock beats an infeasible solve -- but the
#'   base year is then no longer a pure dispatch, so each name is a stated
#'   assumption and is reported.
#' @param variant the variant label for the base-year run.
#' @param save store the solved scenario, so a projection can refer to it by
#'   name later. `TRUE` by default: a base-year solution nothing can reopen
#'   cannot be carried into a scenario built in another session.
#' @param ... passed to [interpolate_model()] and [solve_scenario()].
#' @param verbose logical.
#'
#' @return A list with `scenario`, `ledger`, `horizon` and `base_year`.
#' @seealso [solution_ledger()], [newHorizon()], [horizon_windows()]
#' @export
#' @examples
#' \dontrun{
#' h <- newHorizon(intervals = iv, base_year = 2025, name = "h25")
#' mod <- setHorizon(mod, h)
#' # deprecated; the two stages below replace it
#' by <- solve_base_year(mod, solver = solver_options$glpk)
#'
#' scen_BY <- interpolate_model(mod, name = "BY", horizon_segment = "base_year")
#' scen_BY <- solve_scenario(scen_BY, solver = solver_options$glpk)
#' by$ledger
#' }
solve_base_year <- function(object, name = NULL, solver = NULL,
                            optimize_retirement = FALSE,
                            capacity = c("fixed", "free"),
                            relax = character(),
                            variant = "by",
                            save = TRUE, ...,
                            verbose = isVerbose()) {
  .en_deprecate_once("solve_base_year", paste0(
    "`solve_base_year()` is deprecated: ",
    "`interpolate_model(horizon_segment = \"base_year\")` then `solve_scenario()`, ",
    "which returns a scenario instead of a four-field list. ",
    "It will be removed before 1.0."))
  capacity <- match.arg(capacity)
  mod <- if (is(object, "scenario")) object@model else object
  if (!is(mod, "model")) {
    stop("`solve_base_year()` expects a model or an interpolated scenario; ",
         "got ", class(object)[1], ".", call. = FALSE)
  }
  horizon <- tryCatch(getHorizon(object), error = function(e) NULL)
  by <- .base_year(horizon)
  if (is.null(by)) {
    stop("This horizon marks no base year. Declare one with ",
         "newHorizon(..., base_year = ) before solving it separately.",
         call. = FALSE)
  }
  # Retirement now follows capacity (RULED 2026-11-20): held stock whose
  # retirement is optimised is a combination the interpolation route never
  # offered, and the two were argued as a pair here and in the together
  # branch. The non-default is refused rather than silently ignored.
  if (isTRUE(optimize_retirement)) {
    warning("`optimize_retirement = TRUE` is no longer supported: base-year ",
            "retirement follows `capacity`, so a pinned fleet is pinned in ",
            "both directions. Pass `capacity = \"free\"` to leave the base ",
            "year open.", call. = FALSE)
  }
  nm <- name %||% paste0(mod@name, "_by")
  # `...` carries both interpolation and solver arguments; route them the way
  # solve_model() does, or interpolate_model() warns about every solver knob
  dots <- list(...)
  is_solve <- names(dots) %in% .by_solve_args()
  scen <- suppressMessages(do.call(interpolate_model, c(
    list(mod, name = nm, horizon_segment = "base_year",
         base_year_capacity = capacity, base_year_relax = relax),
    dots[!is_solve])))
  sol <- do.call(solve_scenario, c(
    list(scen, solver = solver, variant = variant), dots[is_solve]))
  if (isTRUE(save) && isTRUE(sol@status$optimal)) {
    sol <- suppressMessages(save_scenario(sol, verbose = FALSE))
  }
  hh <- .by_split(horizon)
  list(scenario = sol,
       horizon = if (is.null(hh)) horizon else hh$by,
       base_year = by,
       ledger = if (isTRUE(sol@status$optimal)) {
         solution_ledger(sol, years = by)
       } else {
         NULL
       })
}

# --- the carry: only what the base year DECIDED -----------------------------#

# Add the base year's decided capacity to the projection's stock, leaving the
# model's own declared `@stock` as it is.
#
# This is deliberately NOT apply_ledger(carry = "capacity"). That clears the
# stock column and rebuilds it as `user_path + carried_path`, where
# `user_path` rolls a single anchor level forward through survival ratios
# re-derived from the schedule's shape (.user_stock_roll()). For a model whose
# `@stock` already states a vintage-correct level at every milestone -- which
# is how observed history is expressed, and what both the vintaged `@stock`
# tables in the field do -- that round-trips an exact table through ratio
# arithmetic and loses wherever the two disagree, silently.
#
# So only the keys the base year actually built are touched, and for those the
# declared schedule is evaluated (not rolled) and the decided capacity added.
# A key the base year did not build is left bit-identical.
# The regions a model may legitimately declare: its own, plus every cell of
# its geoscale, since a declaration above the model's regions is legal.
#' @noRd
.by_model_regions <- function(mod) {
  r <- tryCatch(as.character(mod@config@region), error = function(e) character())
  gs <- tryCatch(mod@config@geoscale, error = function(e) NULL)
  if (!is.null(gs) && is_geoscale(gs)) {
    lt <- tryCatch(as.data.frame(geoscales::geoscale_leaftable(gs)),
                   error = function(e) NULL)
    if (!is.null(lt)) {
      fr <- intersect(geoscales::geoscale_geoframes(gs), names(lt))
      r <- c(r, as.character(lt[[geoscales::geoscale_leaf_column(gs)]]),
             unlist(lapply(fr, function(f) as.character(lt[[f]])),
                    use.names = FALSE))
    }
  }
  unique(r[!is.na(r) & nzchar(r)])
}

.by_carry_newcap <- function(mod, ledger, horizon, tolerance = 1e-6,
                             verbose = TRUE) {
  # A ledger is solved against the model it came from. Carried into a SUBSET
  # of that model it still holds the regions the cut removed, and writing
  # their capacity back puts rows in the model for regions it no longer
  # declares -- which surfaces later as "references undeclared region(s)",
  # the right error from the wrong place. The ledger is narrowed here instead,
  # and what was left out is reported rather than dropped silently.
  if (!is.null(ledger) && !is.null(ledger$newcap) && nrow(ledger$newcap)) {
    keep_r <- .by_model_regions(mod)
    if (length(keep_r)) {
      for (tb in intersect(c("newcap", "retnew", "retstock", "sup_use"),
                           names(ledger))) {
        d <- ledger[[tb]]
        if (!is.data.frame(d) || !nrow(d) || !"region" %in% names(d)) next
        out <- !is.na(d$region) & !as.character(d$region) %in% keep_r
        if (!any(out)) next
        if (identical(tb, "newcap") && isTRUE(verbose)) {
          .say("Base year: ", sum(out), " ledger row(s) for ",
               length(unique(d$region[out])), " region(s) the model does not ",
               "declare were left out (",
               paste(utils::head(sort(unique(as.character(d$region[out]))), 4),
                     collapse = ", "), ")")
        }
        ledger[[tb]] <- d[!out, , drop = FALSE]
      }
    }
  }
  if (is.null(ledger) || is.null(ledger$newcap) || !nrow(ledger$newcap)) {
    return(mod)
  }
  # the years the PROJECTION solves, not every milestone the horizon lists:
  # writing carried stock into the base year or history would put the fleet
  # back into years that left the LP
  mids <- .lp_years(horizon)
  fams <- .carry_families()
  keys <- unique(ledger$newcap[, c("family", "proc", "region")])
  for (i in seq_len(nrow(keys))) {
    fk <- as.character(keys$family[i])
    fam <- fams[[fk]]
    if (is.null(fam)) next
    proc <- as.character(keys$proc[i])
    region <- keys$region[i]
    carried <- vapply(mids, function(y) {
      .carried_at(ledger, fk, proc, region, y)
    }, numeric(1))
    if (all(carried < tolerance)) next
    hit <- .model_find_object(mod, proc, fam$class)
    if (is.null(hit)) next
    o <- hit$obj
    cap <- o@capacity
    hold_end <- fam$class %in% c("storage", "trade")
    # the declared schedule for this key, evaluated at the projection's
    # milestones -- the same rule interpolation would apply
    sched <- NULL
    if (is.data.frame(cap) && nrow(cap) && fam$stock_col %in% names(cap)) {
      rows <- rep(TRUE, nrow(cap))
      if ("region" %in% names(cap) && !is.na(region)) {
        rows <- rows & (is.na(cap$region) | cap$region %in% region)
      }
      keep <- rows & !is.na(cap[[fam$stock_col]])
      if (any(keep)) {
        sched <- data.frame(year = as.integer(cap$year[keep]),
                            value = as.numeric(cap[[fam$stock_col]][keep]))
      }
    }
    declared <- .user_stock_eval(sched, mids, hold_end)
    total <- as.numeric(declared) + carried
    total[total < tolerance] <- 0
    o@capacity <- .by_write_stock(cap, fam$stock_col, region, mids, total)
    mod <- .model_replace_object(mod, hit$repo, o)
  }
  mod
}

# Replace this key's stock column with dense rows at `mids`. Only rows of the
# same key are cleared; another region's schedule is left alone.
.by_write_stock <- function(cap, col, region, mids, values) {
  if (!is.data.frame(cap)) cap <- data.frame()
  if (nrow(cap) && col %in% names(cap)) {
    rows <- rep(TRUE, nrow(cap))
    if ("region" %in% names(cap) && !is.na(region)) {
      rows <- rows & (is.na(cap$region) | cap$region %in% region)
    }
    cap[[col]][rows] <- NA_real_
    other <- setdiff(names(cap), c("year", "region"))
    empty <- rows & !apply(cap[, other, drop = FALSE], 1,
                           function(r) any(!is.na(r)))
    if (any(empty)) cap <- cap[!empty, , drop = FALSE]
  }
  add <- data.frame(year = as.integer(mids))
  if (!is.na(region)) add$region <- as.character(region)
  add[[col]] <- as.numeric(values)
  bind_rows(cap, add)
}

# --- resolving a base-year source ------------------------------------------#
#
# A base-year solution can be handed over in four shapes, and all four end in
# the same place: the ledger of what that solve DECIDED.
#
#   * the list `solve_base_year()` returns (it carries `$ledger`)
#   * a carry ledger on its own
#   * a solved `scenario` -- its own solution when it is positioned on one that
#     covers the base year, otherwise its `by` variant run
#   * "<scenario>" or "<scenario>/<run>" by name, loaded from the store. A
#     variant run id carries its own slash ("by/glpk"), and a scenario name
#     cannot, so only the FIRST slash separates the two.
#
# Returns list(ledger, scenario, run, hash), or NULL for "no source given".
# `hash` is over the ledger's `newcap`, so re-solving the base year to a
# different answer makes a recorded link detectably stale.
#' @noRd
.by_source <- function(src, year) {
  if (is.null(src) || isFALSE(src)) return(NULL)
  # a recorded link that names no scenario (the source was a bare ledger)
  if (is.character(src) &&
      (length(src) != 1L || is.na(src) || !nzchar(src))) return(NULL)
  mk <- function(ledger, scen_name = NA_character_, run = NA_character_,
                 project = "") {
    if (is.null(ledger)) return(NULL)
    nc <- ledger$newcap
    list(ledger = ledger,
         project = project,
         scenario = as.character(scen_name %||% NA_character_)[1],
         run = as.character(run %||% NA_character_)[1],
         hash = rlang::hash(if (is.null(nc)) list() else as.data.frame(nc)))
  }
  if (inherits(src, "carry_ledger")) return(mk(src))
  if (is.list(src) && !isS4(src)) {
    if (!inherits(src$ledger, "carry_ledger")) {
      stop("`base_year_scenario` is a list carrying no `$ledger`. Pass the ",
           "result of solve_base_year(), a solved scenario, or a scenario ",
           "name.", call. = FALSE)
    }
    # the run id is the VARIANT's ("by/glpk"), not the solve label alone, or
    # the recorded link names a run that read_solution() cannot find
    return(mk(src$ledger,
              tryCatch(src$scenario@name, error = function(e) NA_character_),
              tryCatch(.run_id(.run_variant(src$scenario),
                               src$scenario@misc$run %||% ""),
                       error = function(e) NA_character_)))
  }
  if (is.character(src) && length(src) == 1L) src <- .by_load_source(src)
  if (!is(src, "scenario")) {
    stop("`base_year_scenario` must be a scenario, a scenario name, ",
         "\"<scenario>/<run>\", a scenario folder, or the result of ",
         "solve_base_year(); got ",
         class(src)[1], ".", call. = FALSE)
  }
  # already positioned on a solution that covers the base year
  mids <- as.integer(tryCatch(src@settings@horizon@intervals$mid,
                              error = function(e) integer(0)))
  if (isTRUE(src@status$optimal) && year %in% mids) {
    return(mk(solution_ledger(src, years = year), src@name,
              .run_id(.run_variant(src), src@misc$run %||% ""),
              project = .project_of_path(src@path)))
  }
  run <- .by_find_run(src)
  if (is.null(run)) return(NULL)
  s <- suppressMessages(read_solution(src, run = run, verbose = FALSE,
                                      ondisk = FALSE))
  if (!isTRUE(s@status$optimal)) return(NULL)
  mk(solution_ledger(s, years = year), src@name, run,
     project = .project_of_path(src@path))
}

# A scenario's own base-year run: the `by` variant, preferring a run whose
# solution was read back ("solved") over one whose optimality is unrecorded.
# `finished` (the solution was not read) and `unknown` (it was, and its
# objective did not come back) are both of that second kind, and both stay
# eligible: the caller reads the solution and tests `@status$optimal`, so the
# verdict comes from the run's own log rather than from its record.
#' @noRd
.by_find_run <- function(scen) {
  rr <- tryCatch(scenario_runs(scen), error = function(e) NULL)
  if (is.null(rr) || !nrow(rr)) return(NULL)
  # `unknown` is also what a run DIRECTORY with no record at all reports, and
  # that one is not a run: a stored record always carries its start stamp.
  keep <- rr$status %in% c("solved", "finished") |
    (rr$status == "unknown" & nzchar(rr$started %||% ""))
  hit <- rr[rr$variant == "by" & keep, , drop = FALSE]
  if (!nrow(hit)) return(NULL)
  hit <- hit[order(hit$status != "solved"), , drop = FALSE]
  as.character(hit$run[1])
}

# "<scenario>" or "<scenario>/<run>" -> a scenario positioned on that run.
#' @noRd
.by_load_source <- function(spec) {
  proj <- NULL
  if (dir.exists(spec)) {
    # a scenario folder
    nm <- spec
    run <- NULL
  } else {
    # "<project>::" comes off first: a project name holds no slash, a run id
    # may
    rest <- spec
    k <- regexpr("::", spec, fixed = TRUE)
    if (k > 0L) {
      proj <- substr(spec, 1L, k - 1L)
      rest <- substr(spec, k + 2L, nchar(spec))
    }
    parts <- strsplit(rest, "/", fixed = TRUE)[[1]]
    nm <- parts[1]
    run <- if (length(parts) > 1L) paste(parts[-1], collapse = "/") else NULL
  }
  e <- new.env(parent = emptyenv())
  tryCatch(
    suppressMessages(load_scenario(nm, name = "by_src", env = e,
                                   overwrite = TRUE, verbose = FALSE,
                                   project = proj)),
    error = function(err) {
      stop("`base_year_scenario = \"", spec, "\"`: ", conditionMessage(err),
           call. = FALSE)
    })
  s <- get("by_src", envir = e)
  if (!is.null(run)) {
    s <- suppressMessages(read_solution(s, run = run, verbose = FALSE,
                                        ondisk = FALSE))
  }
  s
}

# --- the recorded link ------------------------------------------------------#

# The base-year link a scenario carries: from the object when it has one,
# otherwise from `scenario.yml` (a scenario loaded thin keeps its
# `@misc`, but one read straight off disk by another route may not).
# NULL when the scenario records no base year.
#' @noRd
.by_link_of <- function(scen) {
  by <- tryCatch(scen@misc$base_year, error = function(e) NULL)
  if (is.null(by)) {
    mfp <- tryCatch(fp(scen@path, "scenario.yml"), error = function(e) "")
    if (nzchar(mfp) && file.exists(mfp)) {
      by <- tryCatch(yaml::read_yaml(mfp)$base_year, error = function(e) NULL)
    }
  }
  if (is.null(by) || is.null(by$year)) return(NULL)
  by$year <- as.integer(by$year)
  by$history <- as.integer(by$history %||% integer(0))
  by$scenario <- as.character(by$scenario %||% "")[1]
  by$project <- as.character(by$project %||% "")[1]
  by$run <- as.character(by$run %||% "")[1]
  by$hash <- as.character(by$hash %||% "")[1]
  by
}

# A link as `base_year_scenario` takes it: "<project>::<scenario>/<run>", the
# project only when the source lives in a sibling of the open project.
#' @noRd
.by_link_spec <- function(link, run = TRUE) {
  nm <- as.character(link$scenario %||% "")[1]
  if (is.na(nm) || !nzchar(nm)) return("")
  pj <- as.character(link$project %||% "")[1]
  if (!is.na(pj) && nzchar(pj)) nm <- paste0(pj, "::", nm)
  rn <- as.character(link$run %||% "")[1]
  if (isTRUE(run) && !is.na(rn) && nzchar(rn)) nm <- paste0(nm, "/", rn)
  nm
}

# The scenario a link points at, positioned on its base-year run; NULL when
# the link names no solved source, or it can no longer be opened.
#' @noRd
.by_link_open <- function(link) {
  if (is.null(link) || is.na(link$scenario) || !nzchar(link$scenario)) {
    return(NULL)
  }
  s <- tryCatch(.by_load_source(.by_link_spec(link)), error = function(e) NULL)
  if (is.null(s) || !is(s, "scenario") || !isTRUE(s@status$optimal)) NULL else s
}

# TRUE when the source a link points at no longer holds the solution it
# recorded -- the base year was re-solved to a different answer.
#' @noRd
.by_link_stale <- function(link, scen) {
  if (is.null(link) || !nzchar(link$hash %||% "")) return(FALSE)
  s <- .by_link_open(link)
  if (is.null(s)) return(FALSE)
  now <- tryCatch(.by_source(s, link$year), error = function(e) NULL)
  !is.null(now) && !identical(now$hash, link$hash)
}

# =========================================================================== #
# The base-year capacity pin, as a CONSTRAINT
#
# `base_year_capacity = "fixed"` says the observed years' fleet is data, so
# nothing may be built in them. That is NOT a bound: `ncap.up = 0` in a
# capacity table is a statement about one year placed in a series, and
# `pTechNewCap`'s upper bound interpolates `inter.forth`, which carries the
# last declared value to the end of the horizon -- so the pin reaches every
# later year as well. The forward carry is intentional for a declared ceiling;
# the pin is what does not belong in the data.
#
# A constraint says the same thing in the years it names and nowhere else. It
# writes no bound, so it cannot override a narrower declared ceiling the way a
# blank-key row does, it leaves a forced build (`ncap.lo` / `ncap.fx`) intact,
# and it leaves `scen@model` alone.
#
# New capacity is non-negative, so ONE summed row per pinned year drives every
# term in it to zero.
# =========================================================================== #

# Which variable and which set dimension carry an object's new capacity.
#' @noRd
.by_pin_vars <- function() {
  list(
    list(cls = "technology", var = "vTechNewCap",       dim = "tech",
         cols = "ncap"),
    list(cls = "storage",    var = "vStorageInpNewCap", dim = "stg",
         cols = "inp.ncap"),
    list(cls = "storage",    var = "vStorageOutNewCap", dim = "stg",
         cols = "out.ncap"),
    list(cls = "storage",    var = "vStorageStgNewCap", dim = "stg",
         cols = "stg.ncap"),
    list(cls = "trade",      var = "vTradeNewCap",      dim = "trade",
         cols = "ncap")
  )
}

# Does this object FORCE a build in one of the pinned years? `ncap.lo` /
# `ncap.fx` there is a calibration statement -- this much was built -- so the
# pin steps aside for it rather than deleting it, which is what the data route
# did (`for (cl in force) cp[[cl]][at_y] <- NA`).
#' @noRd
.by_pin_forced <- function(o, prefix, years) {
  if (!methods::.hasSlot(o, "capacity")) return(FALSE)
  cp <- o@capacity
  if (!is.data.frame(cp) || !nrow(cp) || !"year" %in% names(cp)) return(FALSE)
  force <- intersect(paste0(prefix, c(".lo", ".fx")), names(cp))
  if (!length(force)) return(FALSE)
  at <- !is.na(cp$year) & as.integer(cp$year) %in% as.integer(years)
  if (!any(at)) return(FALSE)
  any(vapply(force, function(cl) any(!is.na(cp[[cl]][at])), logical(1)))
}

# Object names a user constraint already governs through one of the
# new-capacity variables. Compiled before this runs, so the pin can see them
# and leave those objects to the constraint their author wrote.
#' @noRd
.by_pin_claimed <- function(scen, var, dim) {
  out <- character()
  for (i in seq_along(scen@model@data)) {
    for (j in seq_along(scen@model@data[[i]]@data)) {
      o <- scen@model@data[[i]]@data[[j]]
      if (!methods::is(o, "constraint")) next
      for (sn in methods::slotNames(o)) {
        if (!grepl("^term", sn)) next
        tm <- tryCatch(methods::slot(o, sn), error = function(e) NULL)
        if (!methods::is(tm, "summand")) next
        v <- tryCatch(as.character(tm@variable), error = function(e) "")
        if (!identical(v, var)) next
        for (sl in c("for.each", "for.sum")) {
          d <- tryCatch(methods::slot(tm, sl), error = function(e) NULL)
          if (is.list(d) && !is.null(d[[dim]])) {
            out <- c(out, as.character(d[[dim]]))
          } else if (is.data.frame(d) && dim %in% names(d)) {
            out <- c(out, as.character(d[[dim]]))
          }
        }
      }
      fe <- tryCatch(o@for.each, error = function(e) NULL)
      if (is.data.frame(fe) && dim %in% names(fe)) {
        out <- c(out, as.character(fe[[dim]]))
      }
    }
  }
  unique(out[!is.na(out) & nzchar(out)])
}

# Build and compile the pin. Runs AFTER `.interp_user_constraints()`, so every
# variable domain map exists and every user constraint is already compiled --
# which is what lets `.by_pin_claimed()` see them.
#' @noRd
.by_pin_capacity <- function(scen, verbose = FALSE) {
  spec <- tryCatch(scen@misc$base_year, error = function(e) NULL)
  pin <- spec$pin
  if (is.null(pin) || !length(pin$years)) return(scen)
  years <- sort(unique(as.integer(pin$years)))
  relax <- as.character(pin$relax %||% character())
  regions <- as.character(scen@settings@region)
  if (!length(regions)) return(scen)

  terms <- list()
  pinned <- character(); forced <- character(); claimed <- character()
  for (v in .by_pin_vars()) {
    nms <- character()
    for (i in seq_along(scen@model@data)) {
      for (j in seq_along(scen@model@data[[i]]@data)) {
        o <- scen@model@data[[i]]@data[[j]]
        if (!methods::is(o, v$cls)) next
        nm <- tryCatch(o@name, error = function(e) NA_character_)
        if (is.na(nm) || !nzchar(nm)) next
        if (nm %in% relax) next
        if (.by_pin_forced(o, v$cols, years)) {
          forced <- c(forced, nm); next
        }
        nms <- c(nms, nm)
      }
    }
    if (!length(nms)) next
    own <- .by_pin_claimed(scen, v$var, v$dim)
    if (length(own)) {
      claimed <- c(claimed, intersect(nms, own))
      nms <- setdiff(nms, own)
    }
    if (!length(nms)) next
    fs <- list(regions); names(fs) <- "region"
    fs[[v$dim]] <- unique(nms)
    terms[[length(terms) + 1L]] <- list(variable = v$var, for.sum = fs)
    pinned <- c(pinned, unique(nms))
  }
  if (!length(terms)) return(scen)

  args <- list(name = "byCapacityPin",
               desc = "base-year capacity pin: nothing is built in an observed year",
               eq = "<=",
               for.each = data.frame(year = years),
               rhs = 0, defVal = 0)
  for (i in seq_along(terms)) args[[paste0("term", i)]] <- terms[[i]]
  cns <- tryCatch(do.call(newConstraint, args), error = function(e) NULL)
  if (is.null(cns)) {
    warning("the base-year capacity pin could not be built; capacity in ",
            paste(years, collapse = ", "), " is NOT pinned.", call. = FALSE)
    return(scen)
  }
  if (isTRUE(verbose)) {
    .step(verbose, paste0(
      "base-year pin: ", length(unique(pinned)), " object(s) in ",
      paste(years, collapse = ", "),
      if (length(forced)) paste0("; forced build kept on ",
                                 paste(sort(unique(forced)), collapse = ", ")) else "",
      if (length(claimed)) paste0("; left to a user constraint: ",
                                  paste(sort(unique(claimed)), collapse = ", ")) else ""))
  }
  scen <- ob2mi(scen, cns, list(approxim = .constraint_approxim(scen)))
  scen@misc$base_year$pin <- utils::modifyList(
    pin, list(objects = sort(unique(pinned)), forced = sort(unique(forced)),
              claimed = sort(unique(claimed))))
  scen
}
