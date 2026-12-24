# ========================================================================== #
# Technology variants: vintage and cluster expansion
#
# A `technology` carrying `vintage` and/or `cluster` values describes a GROUP of
# similar processes rather than a single one:
#
#   vintage  capacity built in a given year keeps the characteristics of that
#            build year (capex, efficiency, lifetime) for its whole life;
#   cluster  parallel sub-processes -- resource class, geography, fleet type --
#            each with its own capacity, availability factor and costs.
#
# Rather than adding two indices to every tech variable and equation (which
# would mean rewriting `gams/energyRt.gms` and all four solver templates), the
# group is EXPANDED into one ordinary `technology` per (vintage, cluster) cell
# before interpolation. Each variant is indistinguishable from a hand-written
# technology, so the whole model core -- equations, mappings, templates, the
# `.dimSets` whitelist -- is untouched.
#
# A vintage is exactly a variant with a one-period investment window, which is
# why `@vintage` doubles as the lifespan table: `start`/`end` default to the
# vintage year.
#
# The link back from a variant to its base technology is kept in a provenance
# table (`scen@modInp@sets$tech_variant`), NOT in the mangled name: reporting
# joins that table and never parses strings.
# ========================================================================== #

# -------------------------------------------------------------------------- #
# Per-class registry
#
# `slots`      slots whose rows may be selected by vintage/cluster. Everything
#              else is structural -- it defines the process's topology and must
#              be identical across variants, otherwise it is a different process.
# `dims`       the variant dimensions this class supports. All three classes
#              support both. For `trade` a cluster is a LOSS TRANCHE: a parallel
#              part of one line, with its own share of the capacity and its own
#              `teff`, approximating the quadratic loss curve piecewise.
# `bound_var`  capacity variables a group-aggregate ("TOTAL") bound constrains.
# `bound_dims` dimensions available to such a bound. `vTradeCap{trade, year}`
#              carries no region index, so a trade bound can only span years.
# -------------------------------------------------------------------------- #
.variant_classes <- list(
  technology = list(
    key = "tech",
    dims = c("vintage", "cluster"),
    slots = c("vintage", "capacity", "ceff", "geff", "aeff",
              "af", "afs", "weather", "fixom", "varom", "invcost"),
    bound_var = list(cap = "vTechCap", ncap = "vTechNewCap",
                     act = "vTechAct"),
    bound_dims = c("region", "year"),
    # Availability factors that may be declared for a GROUP of variants: the
    # summed activity of the group against its summed capacity. `afs` sums the
    # activity over the DESCENDANTS of the named slice, `af` takes it at that
    # slice -- the same difference the two slots have per variant.
    af_bounds = list(
      list(slot = "af",  stem = "af",  act = "vTechAct", cap = "vTechCap",
           sum_children = FALSE),
      list(slot = "afs", stem = "afs", act = "vTechAct", cap = "vTechCap",
           sum_children = TRUE)
    )
  ),
  storage = list(
    key = "stg",
    dims = c("vintage", "cluster"),
    # Every data slot carrying a `vintage`/`cluster` column belongs here, or a
    # user's per-variant rows are copied identically to each variant and
    # silently ignored. `test-variant-registry.R` re-derives this list from the
    # class so it cannot drift again: `charge` was a slot that had been renamed
    # away, while `startLevel` and `inp2out` arrived later and were never added
    # -- the C-rate coupling in `inp2out` is the one that mattered, since a
    # per-cluster ratio took whichever row came first.
    slots = c("vintage", "capacity", "invcost", "fixom", "varom",
              "af", "seff", "startLevel", "aeff", "weather", "duration",
              "inp2out", "inp2stg", "target"),
    # A storage keeps one capacity per PART, so its `@capacity` columns read
    # `out.cap.up`, not `cap.up`, and each part has its own variable. Keyed on
    # the FULL stem: keying on `cap`/`ncap` behind a single `out.` prefix made
    # `inp.*` and `stg.*` match no column at all, so a TOTAL on either was
    # silently dropped -- no variant (the token is filtered out of the level
    # set) and no bound.
    bound_var = list(
      out.cap  = "vStorageOutCap", out.ncap = "vStorageOutNewCap",
      inp.cap  = "vStorageInpCap", inp.ncap = "vStorageInpNewCap",
      stg.cap  = "vStorageStgCap", stg.ncap = "vStorageStgNewCap",
      act      = "vStorageOut"
    ),
    # Still the discharger for `.cluster_fixed_caps()`, which needs ONE primary
    # capacity column to check share proportions against.
    bound_prefix = "out.",
    bound_dims = c("region", "year")
  ),
  trade = list(
    key = "trade",
    # `@routes` gives one object several LINES; `cluster` gives one line several
    # parallel TRANCHES on the same (src, dst) pair, each with its own capacity
    # and its own `teff`. That is what a piecewise-linear approximation of the
    # quadratic loss curve needs, and routes cannot express it -- so the two
    # axes are not redundant. `@routes` stays out of `slots` below: it is
    # structural, and every tranche must keep BOTH directed routes or it fails
    # the KVL "declared in one direction only" check.
    dims = c("vintage", "cluster"),
    slots = c("vintage", "capacity", "invcost", "fixom", "varom", "aeff",
              "trade", "weather"),
    bound_var = list(cap = "vTradeCap", ncap = "vTradeNewCap",
                     act = "vTradeIr"),
    # `vTradeCap{trade, year}` has no region index, so a group bound spans years
    # only; a region on a TOTAL row errors rather than being silently replicated.
    bound_dims = "year",
    # Absolute FLOW bounds that may be declared for a group of variants. Needed
    # by loss tranches: a line split into tranches has its capacity split too, so
    # a per-tranche `ava.up` is NOT the line's limit -- broadcasting 50 to two
    # tranches permits 100, and splitting it 25/25 forces flow onto the dear
    # tranche and DOUBLES the modelled loss. Only an aggregate is correct.
    #
    # `keys` are pinned in `for.sum` (one constraint each) rather than in
    # `for.each`, because `src`/`dst` are dimension names, not sets.
    flow_bounds = list(
      list(slot = "trade", stems = "ava", var = "vTradeIr",
           keys = c("src", "dst"), cells = c("year", "timeslice"))
    ),
    # `af` on a tranched line has the same problem `ava` does: the capacity is
    # split, so a per-tranche relative bound forces flow onto the dearer tranche.
    af_bounds = list(
      list(slot = "trade", stem = "af", act = "vTradeIr", cap = "vTradeCap",
           sum_children = FALSE)
    )
  ),
  # supply / export / import have NO capacity variable at all -- quantity is
  # limited purely by parameters (pSupAvaUp, pSupReserveUp, pImportRowUp, ...).
  # So `bound_var` is empty and both constraint builders bail on their own
  # guards: .variant_group_constraints() on `!.hasSlot(tech, "capacity")` and
  # .variant_share_constraints() on `is.null(bvar)`. A cluster here is a PRICE
  # STEP of a stepped curve, and nothing needs tying -- the helper writes the
  # quantity split straight into the bounds.
  #
  # `slots` must list EVERY slot holding a quantity or a price. A slot left out
  # is copied identically to every step, so an N-step curve would silently hold
  # N times the resource. `reserve` is the trap: it is the cumulative cap.
  supply = list(
    key = "sup",
    dims = "cluster",
    slots = c("supply", "reserve", "weather"),
    bound_var = list(act = "vSupOut"),
    bound_dims = character()
  ),
  export = list(
    key = "expp",
    dims = "cluster",
    slots = c("export", "reserve", "weather"),
    bound_var = list(act = "vExportRow"),
    bound_dims = character()
  ),
  # A demand cluster is a SUB-REGIONAL SHARE, not a competing variant: the
  # object holds one coarse total and each cluster takes a fixed fraction of it
  # in one finer region. `share_scales` says which slot's quantities are scaled
  # by the share, and `share_region` that the cluster's own region replaces the
  # coarse one -- neither of which the ordinary per-variant FILTER does.
  demand = list(
    key = "dem",
    dims = "cluster",
    slots = c("demand", "scale", "weather"),
    bound_var = list(),
    bound_dims = character(),
    share_col = "dem.share.fx",
    share_scales = "demand",
    share_region = TRUE,
    # rows keyed by the coarse region follow their cluster to its own region
    region_follows = "scale"
  ),
  import = list(
    key = "imp",
    dims = "cluster",
    slots = c("import", "reserve", "weather"),
    bound_var = list(act = "vImportRow"),
    bound_dims = character()
  )
)

# Every variant selector column across all classes. Used for the naming prefixes
# (a model-wide setting) as opposed to what one class actually supports.
.variant_dims <- c("vintage", "cluster")

# Registry entry for an object, or NULL when its class has no variants.
.variant_def <- function(obj) {
  .variant_classes[[class(obj)[1]]]
}

# The slots / dims of the class an object belongs to (empty for a non-variant
# class, so the generic helpers degrade to no-ops).
.variant_slots_of <- function(obj) {
  d <- .variant_def(obj)
  if (is.null(d)) return(character())
  # an object saved before its class gained a slot does not carry it
  d$slots[vapply(d$slots, function(s) methods::.hasSlot(obj, s), logical(1))]
}
.variant_dims_of <- function(obj) {
  d <- .variant_def(obj)
  if (is.null(d)) character() else d$dims
}

# -------------------------------------------------------------------------- #
# Variant name prefixes
#
# The prefixes inserted into an expanded variant's name become solver set-member
# names, so they are a model-wide naming convention held in `config@variantPrefix`
# and inherited by `settings`. Everything below is merge-based, which makes it
# idempotent, tolerant of partial overrides (`c(cluster = "_RC")`) and tolerant of
# objects serialised before the slot existed.
# -------------------------------------------------------------------------- #

# The built-in defaults. Single source of truth: `config`'s prototype must match,
# which a unit test asserts so the two cannot drift.
.variant_prefix_default <- function() c(vintage = "_VIN", cluster = "_CL")

.variant_prefix_validate <- function(p) {
  if (!all(nzchar(p))) {
    stop("`variantPrefix` entries must be non-empty; got ",
         paste0(names(p), ' = "', p, '"', collapse = ", "), ".")
  }
  bad <- names(p)[!grepl("^[[:alnum:]_]+$", p)]
  if (length(bad) > 0L) {
    stop("`variantPrefix` must match ^[[:alnum:]_]+$ because it becomes part of ",
         "a solver set-member name; offending entr",
         if (length(bad) == 1L) "y: " else "ies: ",
         paste0(bad, ' = "', p[bad], '"', collapse = ", "), ".")
  }
  if (p[["vintage"]] == p[["cluster"]]) {
    stop('The vintage and cluster prefixes must differ; both are "',
         p[["vintage"]], '". Otherwise a vintage and a cluster label could ',
         "produce the same variant name.")
  }
  # NOTE deliberately NOT enforced: "one prefix must not be a prefix of the
  # other". c(vintage = "_V", cluster = "_VC") can in principle collide, but
  # forbidding it would reject reasonable schemes; the mint-then-check collision
  # detector in expand_tech_variants() catches the actual collision with a far
  # more useful message.
  invisible(TRUE)
}

# Normalise a user-supplied value and merge it over `base`.
.variant_prefix_merge <- function(x, base = .variant_prefix_default()) {
  if (is.null(x) || length(x) == 0L) {
    .variant_prefix_validate(base)
    return(base[.variant_dims])
  }
  nms <- names(x)          # capture BEFORE as.character(), which strips them
  x <- as.character(x)
  names(x) <- nms
  if (is.null(nms) || any(!nzchar(nms))) {
    if (length(x) == length(.variant_dims)) {
      names(x) <- .variant_dims           # positional: (vintage, cluster)
    } else {
      stop("`variantPrefix` must be named, e.g. c(vintage = \"_VIN\", ",
           "cluster = \"_CL\"); an unnamed vector of length ", length(x),
           " is ambiguous (only a full unnamed pair is accepted positionally).")
    }
  }
  unknown <- setdiff(names(x), .variant_dims)
  if (length(unknown) > 0L) {
    stop("Unknown variant dimension(s) in `variantPrefix`: ",
         paste0('"', unknown, '"', collapse = ", "),
         ". Valid: ", paste(.variant_dims, collapse = ", "), ".")
  }
  if (anyDuplicated(names(x)) > 0L) {
    stop("Duplicated variant dimension(s) in `variantPrefix`: ",
         paste(unique(names(x)[duplicated(names(x))]), collapse = ", "), ".")
  }
  out <- base
  out[names(x)] <- x
  .variant_prefix_validate(out)
  out[.variant_dims]                      # canonical order -> identical() safe
}

# Resolve the prefixes from a config / settings / model / scenario.
.variant_prefix <- function(x) {
  if (methods::is(x, "scenario")) x <- x@settings
  else if (methods::is(x, "model")) x <- x@config
  raw <- if (methods::.hasSlot(x, "variantPrefix")) slot(x, "variantPrefix") else
    # an object saved before the slot was renamed carries `variant_prefix`
    attr(x, "variant_prefix", exact = TRUE)
  .variant_prefix_merge(raw)
}

# Bound columns for which the reserved "TOTAL" token means a group aggregate.
.variant_bound_cols <- c(
  "cap.lo", "cap.up", "cap.fx",
  "ncap.lo", "ncap.up", "ncap.fx",
  "ret.lo", "ret.up", "ret.fx"
)

# -------------------------------------------------------------------------- #
# helpers
# -------------------------------------------------------------------------- #

# The declared cluster table (@cluster), or NULL when the slot is empty.
# When present it is AUTHORITATIVE for which clusters exist.
# A slot added to an S4 class is MISSING from instances serialized before it,
# and `.hasSlot()` answers from the CLASS definition -- so it says TRUE while
# `obj@cluster` errors with "no slot of name". The shipped `topia` dataset
# predates `weather@cluster` / `commodity@cluster`, so every reader of a cluster
# table goes through here.
#' @noRd
.cluster_table <- function(obj) {
  if (!.hasSlot(obj, "cluster")) return(NULL)
  d <- tryCatch(obj@cluster, error = function(e) NULL)
  if (is.null(d)) return(NULL)
  as.data.frame(d)
}

.declared_clusters <- function(tech) {
  d <- .cluster_table(tech)
  if (is.null(d)) return(NULL)
  if (nrow(d) == 0L || !"cluster" %in% names(d)) return(NULL)
  d$cluster <- as.character(d$cluster)
  d <- d[!is.na(d$cluster) & nzchar(d$cluster), , drop = FALSE]
  if (nrow(d) == 0L) return(NULL)
  if (!"order" %in% names(d)) d$order <- NA_integer_
  if (!"region" %in% names(d)) d$region <- NA_character_
  d
}

# Resolve a reference from a clustered consumer to a clustered TARGET: the
# "match by cluster name" rule, shared by the weather links and (slice 2) the
# commodity references, so the semantics exist once.
#
#   ref      the name the row carries (`"WWIN"`)
#   cluster  the row's own cluster, NA when the consumer is not clustered
#   roster   the target's declared clusters, character(0) when it has none
#   what     "weather" / "commodity", for the message
#   owner    the consumer's name, for the message
#
# An UNCLUSTERED target is returned untouched: that is what keeps single-series
# weather and shared commodities working without a flag anywhere. A clustered
# target needs a cluster to pick from, because every use of these references is
# a one-to-one link -- a multiplicative weather factor or a commodity in one
# balance cell -- so "every cluster at once" has no reading.
# A variant roster must be DECLARED: `@cluster` for the cluster axis, `@vintage`
# for vintages. Labels were once harvested out of the data slots, which made a
# misspelling into a variant carrying the typo's rows and defaults for
# everything else -- no investment cost and no capacity bound. The roster is
# also the only place `region` (which regions a member exists in) and `order`
# can be stated, so a region-scoped or sorted set needs it regardless.
#
# `used` are the labels found in the data slots, `by_slot` the per-slot lists
# from `.variant_levels_by_slot()`, used to say where each label came from.
#' @noRd
.assert_roster_declared <- function(obj, axis, used, by_slot) {
  used <- unique(used[!is.na(used) & nzchar(used)])
  if (length(used) == 0L) return(invisible(TRUE))
  where <- names(by_slot)[vapply(by_slot, function(z) any(used %in% z),
                                 logical(1))]
  stop(class(obj)[1], ' "', obj@name, '" uses ', axis, ' label(s) ',
       paste0('"', used, '"', collapse = ", "), ' in ',
       paste0('`', where, '`', collapse = ", "),
       ', but declares no `', axis, '` roster. Add e.g.
    ', axis, ' = data.frame(', axis, ' = c(',
       paste0('"', used, '"', collapse = ", "), '))
The roster is the authoritative set: a label that appears only in a data slot ',
       'is a typo, and `region` / `order` can be stated nowhere else.',
       call. = FALSE)
}

#' @noRd
.resolve_cluster_ref <- function(ref, cluster, roster, what, owner,
                                 owner_class = "object",
                                 prefix = .variant_prefix_default()) {
  if (length(roster) == 0L) return(ref)
  if (is.na(cluster) || !nzchar(cluster)) {
    stop(owner_class, ' "', owner, '" references ', what, ' "', ref,
         '" without a cluster, but that ', what, ' declares cluster(s) ',
         paste0('"', roster, '"', collapse = ", "),
         '. Name the cluster on the referencing row, or split the ', what,
         ' into one object per cluster.', call. = FALSE)
  }
  if (!cluster %in% roster) {
    stop(owner_class, ' "', owner, '" references ', what, ' "', ref,
         '" with cluster "', cluster, '", which that ', what,
         ' does not declare (it has ',
         paste0('"', roster, '"', collapse = ", "),
         '). The consumer decides which clusters exist, so the ', what,
         ' must cover every one it is asked for.', call. = FALSE)
  }
  .variant_name(ref, NA, cluster, prefix)
}

# Per-slot occurrences of a selector column, used both to build the level set and
# to spot labels that appear in some slots but not others (the typo signature).
.variant_levels_by_slot <- function(tech, dim) {
  sl <- .variant_slots_of(tech)
  out <- lapply(sl, function(s) {
    if (!.hasSlot(tech, s)) return(NULL)
    d <- as.data.frame(slot(tech, s))
    if (nrow(d) == 0L || !dim %in% names(d)) return(NULL)
    v <- as.character(d[[dim]])
    v <- v[!is.na(v) & v != .VARIANT_TOTAL]
    if (length(v) == 0L) return(NULL)
    unique(v)
  })
  names(out) <- sl
  out[!vapply(out, is.null, logical(1))]
}

# Distinct real (non-NA, non-TOTAL) values of a selector column across all
# variant-aware slots of one technology. For `cluster`, a populated @cluster slot
# overrides the harvest: declaring clusters is enough to create the variants,
# even if no slot carries per-cluster data yet.
.variant_levels <- function(tech, dim) {
  if (identical(dim, "cluster")) {
    dc <- .declared_clusters(tech)
    if (!is.null(dc)) {
      ord <- order(dc$order, dc$cluster, na.last = TRUE)
      return(unique(dc$cluster[ord]))
    }
  }
  vals <- unlist(.variant_levels_by_slot(tech, dim), use.names = FALSE)
  # sorted so harvested levels are deterministic regardless of slot order
  sort(unique(vals))
}

# Regions a declared cluster exists in, or NULL for "all regions".
# `region = NA` in the declaration means everywhere (the usual NA-broadcast
# convention); one row per region restricts the cluster to those named.
.cluster_regions <- function(dc, cl) {
  if (is.null(dc)) return(NULL)
  rows <- dc[dc$cluster == cl, , drop = FALSE]
  if (nrow(rows) == 0L) return(NULL)
  regs <- as.character(rows$region)
  regs <- regs[!is.na(regs)]
  if (length(regs) == 0L) NULL else unique(regs)
}

# Build the (vintage, cluster) grid for one technology; NULL when there is
# nothing to expand.
.variant_grid <- function(tech) {
  vins <- .variant_levels(tech, "vintage")
  clus <- .variant_levels(tech, "cluster")
  if (length(vins) == 0L && length(clus) == 0L) return(NULL)
  # `.variant_levels()` already returns the intended order -- declared `order`
  # for clusters, sorted otherwise -- so do NOT re-sort here, or a declared
  # ranking (best, mid, poor) would be shuffled back to alphabetical.
  expand.grid(
    vintage = if (length(vins)) sort(vins) else NA_character_,
    cluster = if (length(clus)) clus else NA_character_,
    KEEP.OUT.ATTRS = FALSE, stringsAsFactors = FALSE
  )
}

# Reduce a label to the token used inside a variant name.
.variant_token <- function(x) gsub("[^[:alnum:]]", "", as.character(x))

# Variant set name. Base names already satisfy `check_name()`; labels are
# sanitised to alphanumerics so the result still does.
.variant_name <- function(base, vintage = NA, cluster = NA,
                          prefix = .variant_prefix_default()) {
  out <- base
  if (!is.na(vintage)) {
    out <- paste0(out, prefix[["vintage"]], .variant_token(vintage))
  }
  if (!is.na(cluster)) {
    out <- paste0(out, prefix[["cluster"]], .variant_token(cluster))
  }
  out
}

# Rows of one slot belonging to a given cell. NA in a selector column broadcasts
# to every variant; "TOTAL" rows are group aggregates and are dropped here (they
# become constraints instead). The selector columns are then pinned to the cell.
# Stock columns of a capacity table: `stock` (technology, trade) and the
# per-part `inp.stock`, `out.stock`, `stg.stock` (storage).
.stock_cols <- function(d) grep("(^|\\.)stock$", names(d), value = TRUE)

# Mark the capacity rows whose stock names no vintage (`.stock_orphan`), so
# that after the per-variant selection fills in the vintage they can still be
# told apart.
.mark_orphan_stock <- function(d) {
  d <- as.data.frame(d)
  sc <- .stock_cols(d)
  if (!nrow(d) || !length(sc)) return(d)
  has_stock <- Reduce(`|`, lapply(sc, function(cn) !is.na(d[[cn]])))
  no_vin <- if ("vintage" %in% names(d)) is.na(d$vintage) else rep(TRUE, nrow(d))
  d$.stock_orphan <- has_stock & no_vin
  d
}

# Clear the marked stock on every variant but the earliest vintage (`keep =
# FALSE`), and drop the mark.
.drop_orphan_stock <- function(d, keep) {
  if (!".stock_orphan" %in% names(d)) return(d)
  if (!keep) {
    sc <- .stock_cols(d)
    if (length(sc)) d[d$.stock_orphan %in% TRUE, sc] <- NA_real_
  }
  d$.stock_orphan <- NULL
  d
}

.variant_timeslice <- function(d, vintage, cluster) {
  d <- as.data.frame(d)
  if (nrow(d) == 0L) return(d)
  keep <- rep(TRUE, nrow(d))
  for (dm in .variant_dims) {
    if (!dm %in% names(d)) next
    v <- as.character(d[[dm]])
    cell <- if (dm == "vintage") vintage else cluster
    keep <- keep & (is.na(v) | (v != .VARIANT_TOTAL & (is.na(cell) | v == cell)))
  }
  d <- d[keep, , drop = FALSE]
  # nothing left for this cell (e.g. the slot held only "TOTAL" group-bound
  # rows): return the empty frame as-is -- assigning a length-1 value into a
  # zero-row column would error.
  if (nrow(d) == 0L) {
    rownames(d) <- NULL
    return(d)
  }
  for (dm in .variant_dims) {
    if (dm %in% names(d)) {
      d[[dm]] <- if (dm == "vintage") as.character(vintage) else as.character(cluster)
    }
  }
  rownames(d) <- NULL
  d
}

# Investment-window semantics: `start`/`end` are user-defined and may
# overlap across vintages. An NA `start` means "all
# years up to `end`", an NA `end` means "all years from `start` on", and
# both NA means the full model horizon — exactly the pre-merge `@start`/
# `@end` semantics, now uniform for vintaged and plain technologies.
# (The earlier behaviour — defaulting empty fields to the vintage year —
# is retired; declare `start = end = <year>` for a point window.)
.variant_default_window <- function(vin_df, vintage) {
  vin_df
}

# Validate one process object's variant declaration before expanding it.
.variant_validate <- function(tech) {
  nm <- tech@name
  cls <- class(tech)[1]
  # "TOTAL" is only meaningful on the bound columns of @capacity. Elsewhere it
  # is a user error -- and it must be caught, because `.variant_levels()`
  # deliberately filters the token out, so such a row would otherwise be
  # silently ignored rather than becoming a variant.
  # Slots where the token IS meaningful: `capacity` (stock bounds) plus any slot
  # declaring flow bounds. The builders check the COLUMN, so a TOTAL row landing
  # in an accepted slot but on a non-boundable column is caught there rather
  # than dropped.
  vdef   <- .variant_def(tech)
  fb_def <- vdef$flow_bounds
  ab_def <- vdef$af_bounds
  tot_ok <- c("capacity",
              if (length(fb_def)) vapply(fb_def, function(x) x$slot,
                                         character(1)) else character(),
              if (length(ab_def)) vapply(ab_def, function(x) x$slot,
                                         character(1)) else character())
  # A TOTAL row landing in an accepted slot must carry a value some builder can
  # use. The token is filtered out of the variant levels, so a row that no
  # builder claims creates neither a variant nor a bound -- it does nothing at
  # all. Checked here, once, because a slot may feed several builders (`@trade`
  # carries `ava.*` for the flow builder and `af.*` for the availability one).
  acc <- list()
  for (x in fb_def) acc[[x$slot]] <- c(acc[[x$slot]],
    as.vector(outer(x$stems, c(".lo", ".up", ".fx"), paste0)))
  for (x in ab_def) acc[[x$slot]] <- c(acc[[x$slot]],
    paste0(x$stem, c(".lo", ".up", ".fx")))
  for (sl in names(acc)) {
    if (!.hasSlot(tech, sl)) next
    d <- as.data.frame(slot(tech, sl))
    if (!nrow(d)) next
    dm <- intersect(.variant_dims, names(d))
    if (!length(dm)) next
    tot <- Reduce(`|`, lapply(dm, function(x)
      !is.na(d[[x]]) & d[[x]] == .VARIANT_TOTAL))
    if (!any(tot)) next
    cols <- intersect(acc[[sl]], names(d))
    for (i in which(tot)) {
      if (length(cols) && any(!is.na(unlist(d[i, cols, drop = FALSE])))) next
      stop('A "', .VARIANT_TOTAL, '" row in `', sl, '` of ', cls, ' "', nm,
           '" carries no group-boundable value. On this slot the token applies ',
           'to ', paste(sort(acc[[sl]]), collapse = ", "),
           '; a row without one of those creates neither a variant nor a bound.',
           call. = FALSE)
    }
  }

  for (s in setdiff(.variant_slots_of(tech), tot_ok)) {
    if (!.hasSlot(tech, s)) next
    d <- as.data.frame(slot(tech, s))
    if (nrow(d) == 0L) next
    for (dm in intersect(.variant_dims, names(d))) {
      if (any(!is.na(d[[dm]]) & d[[dm]] == .VARIANT_TOTAL)) {
        stop('"', .VARIANT_TOTAL, '" in `', dm, '` is only supported on the ',
             'bound columns of `capacity` (', paste(.variant_bound_cols,
             collapse = ", "), '), not in slot `', s, '`: ', cls, ' "', nm, '".')
      }
    }
  }
  # stock must not be broadcast across variants
  if (.hasSlot(tech, "capacity")) {
    cap <- as.data.frame(tech@capacity)
    if (nrow(cap) > 0L && "stock" %in% names(cap)) {
      st <- cap[!is.na(cap$stock), , drop = FALSE]
      if (nrow(st) > 0L) {
        if ("cluster" %in% names(st) && length(.variant_levels(tech, "cluster")) > 0L &&
            any(is.na(st$cluster))) {
          stop('Existing `stock` must name its `cluster` once ', cls, ' "', nm,
               '" is clustered: stock cannot be broadcast across clusters ',
               '(that would duplicate it).')
        }
        if ("vintage" %in% names(st) &&
            any(is.na(st$vintage)) && length(.variant_levels(tech, "vintage")) > 0L) {
          .say("Technology '", nm, "': `stock` rows without a `vintage` are ",
                  "assigned to the earliest vintage.")
        }
      }
    }
  }
  # ── vintage labels ─────────────────────────────────────────────────────────
  # The roster is `@vintage` itself: a row with only the label and an NA window
  # is enough, since `.variant_default_window()` supplies the default.
  if ("vintage" %in% .variant_dims_of(tech) && .hasSlot(tech, "vintage")) {
    vin_by_slot <- .variant_levels_by_slot(tech, "vintage")
    vin_used <- unique(unlist(vin_by_slot, use.names = FALSE))
    vin_dec <- as.data.frame(tech@vintage)
    vin_dec <- if (nrow(vin_dec) == 0L || !"vintage" %in% names(vin_dec)) {
      character(0)
    } else {
      v <- as.character(vin_dec$vintage)
      unique(v[!is.na(v) & nzchar(v)])
    }
    if (length(vin_used) > 0L && length(vin_dec) == 0L) {
      .assert_roster_declared(tech, "vintage", vin_used, vin_by_slot)
    }
    undeclared_vin <- setdiff(vin_used, vin_dec)
    if (length(vin_dec) > 0L && length(undeclared_vin) > 0L) {
      where <- vapply(undeclared_vin, function(u) {
        paste(names(vin_by_slot)[
          vapply(vin_by_slot, function(z) u %in% z, logical(1))],
          collapse = ", ")
      }, character(1))
      stop('Undeclared vintage label(s) in ', cls, ' "', nm, '": ',
           paste0('"', undeclared_vin, '" (in ', where, ')', collapse = "; "),
           '. Declared vintages are: ',
           paste0('"', vin_dec, '"', collapse = ", "),
           '. Add the label to the `vintage` slot or fix the spelling.',
           call. = FALSE)
    }
  }

  # ── cluster labels ─────────────────────────────────────────────────────────
  dc      <- .declared_clusters(tech)
  by_slot <- .variant_levels_by_slot(tech, "cluster")
  used    <- unique(unlist(by_slot, use.names = FALSE))

  if (!is.null(dc)) {
    # Declared clusters are authoritative: an undeclared label is a typo, not an
    # extra variant. Left unchecked it becomes a technology with whatever data
    # happens to carry the misspelling and DEFAULTS for everything else -- e.g.
    # no investment cost and no capacity bound, i.e. free and unlimited.
    undeclared <- setdiff(used, dc$cluster)
    if (length(undeclared) > 0L) {
      where <- vapply(undeclared, function(u) {
        paste(names(by_slot)[vapply(by_slot, function(z) u %in% z, logical(1))],
              collapse = ", ")
      }, character(1))
      stop('Undeclared cluster label(s) in ', cls, ' "', nm, '": ',
           paste0('"', undeclared, '" (in ', where, ')', collapse = "; "),
           '. Declared clusters are: ',
           paste0('"', dc$cluster, '"', collapse = ", "),
           '. Add the label to the `cluster` slot or fix the spelling.')
    }
    # The row identity of a cluster DECLARATION is (cluster, region): "cluster 1
    # exists in EAST" and "cluster 1 exists in NORTH" are different statements,
    # and `.cluster_regions()` is already written to read every row of a label
    # and return the region set. Keying on the label alone rejected that, so a
    # cluster could be scoped to one region or (NA) to all, never to a subset.
    #
    # `@cluster` declares an axis rather than carrying a parameter, so it has no
    # entry in `.param_interp_map()` and `.assert_no_conflicting_rows()` -- the
    # general per-parameter key rule -- skips the slot. Hence the key here.
    kc <- intersect(c("cluster", "region"), names(dc))
    if (anyDuplicated(dc[, kc, drop = FALSE]) > 0L) {
      d <- duplicated(dc[, kc, drop = FALSE])
      stop('Duplicated cluster declaration(s) in the `cluster` slot of ', cls,
           ' "', nm, '": ',
           paste(unique(do.call(paste, c(dc[d, kc, drop = FALSE], sep = "@"))),
                 collapse = ", "),
           '. A label may repeat across regions, but not within one.')
    }
  } else {
    # No roster: required, not optional. Harvesting the labels out of the data
    # slots used to be allowed, and a single misspelling then became a variant
    # carrying whatever data held the typo and DEFAULTS for everything else --
    # no investment cost and no capacity bound, i.e. free and unlimited.
    .assert_roster_declared(tech, "cluster", used, by_slot)
  }

  # A class with no `@region` slot has no region scope for a cluster to
  # restrict. Refused here, earlier and more legibly than the expansion loop
  # could -- though `trade@cluster` has no `region` column at all, so the usual
  # route to this is a hand-built declaration frame.
  if (!is.null(dc) && !.hasSlot(tech, "region") &&
      "region" %in% names(dc) && any(!is.na(dc$region))) {
    stop(cls, ' "', nm, '" has no `region` slot, so a `region` on its `cluster` ',
         'declaration cannot restrict anything. Remove the column.',
         call. = FALSE)
  }

  # Cluster SHARES: the fractions of one process's capacity its parallel parts
  # occupy. Used by loss tranches, where the derived efficiencies
  # `lambda_t = loss_full * (alpha_{t-1} + alpha_t)` are calibrated ONLY when
  # the shares sum to 1 -- shares summing to 0.9 understate total losses by 10%
  # with no other symptom, which is why this is an error and not a warning.
  # A demand's shares are fractions of THIS object's coarse total, so they must
  # sum to 1 or the split changes the demand -- the one promise the mechanism
  # makes. One object is one coarse region; several zones are several objects.
  if (!is.null(dc) && "dem.share.fx" %in% names(dc)) {
    sh <- suppressWarnings(as.numeric(dc$dem.share.fx))
    if (any(!is.na(sh))) {
      if (anyNA(sh) || any(!is.finite(sh) | sh <= 0)) {
        stop(cls, ' "', nm, '": every cluster needs a finite `dem.share.fx` ',
             'greater than zero; got ',
             paste(format(sh), collapse = ", "), '.', call. = FALSE)
      }
      if (abs(sum(sh) - 1) > 1e-8) {
        stop(cls, ' "', nm, '": the `dem.share.fx` values sum to ',
             format(sum(sh)), ', not 1, so the split would change the ',
             'demand. They are FRACTIONS of this object’s total -- one ',
             'demand object is one coarse region.', call. = FALSE)
      }
      if (!"region" %in% names(dc) ||
          any(is.na(dc$region) | !nzchar(as.character(dc$region)))) {
        stop(cls, ' "', nm, '": every cluster needs a `region` -- that is ',
             'where its share of the demand lands.', call. = FALSE)
      }
    }
  }
  if (!is.null(dc) && "cap.share.fx" %in% names(dc)) {
    sh <- dc$cap.share.fx
    if (any(!is.na(sh))) {
      # A capacity share can only tie a capacity. `supply`, `import` and
      # `export` have no capacity variable at all -- their registry entries
      # carry an empty `bound_var` -- so the tie was skipped and the
      # declaration did nothing whatsoever. Say so rather than accept it.
      vdef <- .variant_def(tech)
      if (!is.null(vdef) && is.null(vdef$bound_var$cap)) {
        stop(cls, ' "', nm, '" declares `cap.share.fx`, but a ', cls,
             ' has no capacity variable for the shares to tie -- the ',
             'declaration would do nothing. Use `act.share.lo/up/fx` to ',
             'bound its share of the group activity instead.',
             call. = FALSE)
      }
      if (anyNA(sh)) {
        stop('Either every declared cluster of ', cls, ' "', nm, '" carries a ',
             '`cap.share.fx` or none does; got ', sum(!is.na(sh)), ' of ', length(sh),
             '. A partly-shared set has no defensible reading.', call. = FALSE)
      }
      if (any(!is.finite(sh) | sh <= 0)) {
        stop('The `cap.share.fx` values of ', cls, ' "', nm, '" must be finite and ',
             'greater than zero; got ',
             paste(format(sh), collapse = ", "), '.', call. = FALSE)
      }
      if (abs(sum(sh) - 1) > 1e-8) {
        stop('The `cap.share.fx` values of ', cls, ' "', nm, '" sum to ',
             format(sum(sh)), ', not 1. Shares are FRACTIONS of a capacity, ',
             'not absolute capacities -- the tranche efficiencies were derived ',
             'from them and would be wrong.', call. = FALSE)
      }
    }
  }

  # @vintage must not reference a (cluster, region) the declaration excludes
  if (!is.null(dc) && .hasSlot(tech, "vintage")) {
    v <- as.data.frame(tech@vintage)
    if (nrow(v) > 0L && all(c("cluster", "region") %in% names(v))) {
      chk <- v[!is.na(v$cluster) & v$cluster != .VARIANT_TOTAL &
                 !is.na(v$region), , drop = FALSE]
      for (i in seq_len(nrow(chk))) {
        regs <- .cluster_regions(dc, chk$cluster[i])
        if (!is.null(regs) && !chk$region[i] %in% regs) {
          stop('`vintage` row for cluster "', chk$cluster[i], '" names region "',
               chk$region[i], '", but the `cluster` slot restricts that cluster ',
               'to: ', paste(regs, collapse = ", "), ' (', cls, ' "', nm, '").')
        }
      }
    }
  }

  # at most one NA-region row per (vintage, cluster) cell in @vintage
  if (.hasSlot(tech, "vintage")) {
    v <- as.data.frame(tech@vintage)
    if (nrow(v) > 0L && "region" %in% names(v)) {
      na_reg <- v[is.na(v$region), , drop = FALSE]
      if (nrow(na_reg) > 1L) {
        key <- paste(na_reg$vintage, na_reg$cluster, sep = "\r")
        if (any(duplicated(key))) {
          stop('More than one region-agnostic row for the same ',
               '(vintage, cluster) in `@vintage` of ', cls, ' "', nm, '".')
        }
      }
    }
  }
  invisible(TRUE)
}

# -------------------------------------------------------------------------- #
# group-aggregate bounds ("TOTAL")
#
# A bound row whose `vintage`/`cluster` is the reserved token "TOTAL" applies to
# the SUM over that dimension instead of to each variant separately. Since the
# variants are ordinary technologies, such a bound is just a custom constraint
# summing `vTechCap`/`vTechNewCap` over the variant subset -- it rides the
# existing `newConstraint()` path and needs no new equation.
#
#   cluster = "TOTAL", vintage = NA   -> one constraint per vintage,
#                                        summing that vintage's clusters
#   vintage = "TOTAL", cluster = NA   -> one constraint per cluster
#   both    = "TOTAL"                 -> a single constraint over everything
# -------------------------------------------------------------------------- #

# bound column stem -> variable it constrains, per class (see `.variant_classes`)
# bound suffix -> relation
.variant_bound_eq <- c(lo = ">=", up = "<=", fx = "==")

# Constraints tying the capacities of a process's clusters to fixed PROPORTIONS
# of one another, from the `share` column of its `@cluster` declaration.
#
# This is what makes loss tranches hold their shape when capacity is a decision.
# A group-aggregate ("TOTAL") bound is NOT sufficient and is not a substitute: it
# caps the SUM over variants -- the corridor size -- and says nothing about the
# SPLIT, which is the entire content of the model. With a TOTAL cap of 4 and
# three tranches the optimum is (4, 0, 0): tranche 1 has the best `teff` at the
# same per-unit capex, so the piecewise-linear loss curve silently collapses back
# to a single low-loss straight line, leaving the model MORE optimistic about
# losses than the flat-`teff` model it replaced.
#
# Emitted here rather than by the user-facing helper because the variant names
# are minted inside `expand_variants()` from `config@variantPrefix`; a
# pre-computed name would be wrong for any model that overrides the prefix, and
# would quietly reference a `trade` set member that does not exist.
#
# Ties are WITHIN a vintage, never across: each vintage is a physically separate
# line. Two vintages x three tranches is 2 x 2 = 4 constraints, not 5.
.variant_share_constraints <- function(tech, prov, regions, years) {
  def <- .variant_def(tech)
  if (is.null(def)) return(list())
  dc <- .declared_clusters(tech)
  if (is.null(dc) || !"cap.share.fx" %in% names(dc)) return(list())
  dc <- dc[!is.na(dc$cap.share.fx), , drop = FALSE]
  if (nrow(dc) < 2L) return(list())
  bvar <- def$bound_var$cap
  if (is.null(bvar)) return(list())
  cls <- class(tech)[1]
  dc <- dc[order(dc$order, dc$cluster, na.last = TRUE), , drop = FALSE]

  # A fully FIXED set of capacities already determines the proportions, so a tie
  # would be a redundant equality stacked on two fixed bounds. Verify instead --
  # editing the shares and forgetting the capacities is the likeliest silent
  # error, and it leaves the ratings disagreeing with the efficiencies.
  fx <- .cluster_fixed_caps(tech, dc$cluster, def)
  if (!is.null(fx)) {
    if (anyNA(fx)) {
      stop(cls, ' "', tech@name, '": some clusters have a fixed capacity and ',
           'some do not (', paste(dc$cluster[is.na(fx)], collapse = ", "),
           ' missing). A partly-fixed set of shares has no defensible reading ',
           '-- fix all of them or none.', call. = FALSE)
    }
    ratio <- fx / sum(fx)
    if (any(abs(ratio - dc$cap.share.fx) > 1e-6)) {
      stop(cls, ' "', tech@name, '": the fixed capacities ',
           paste(format(fx), collapse = ", "), ' are in proportion ',
           paste(format(round(ratio, 6)), collapse = ", "),
           ', but the declared shares are ',
           paste(format(dc$cap.share.fx), collapse = ", "),
           '. The tranche efficiencies were derived from the shares, so the ',
           'ratings and the losses now disagree.', call. = FALSE)
    }
    return(list())
  }

  cell_args <- list(year = years)
  if ("region" %in% def$bound_dims) {
    cell_args <- c(list(region = regions), cell_args)
  }
  cells <- do.call(expand.grid, c(cell_args,
    list(KEEP.OUT.ATTRS = FALSE, stringsAsFactors = FALSE)))

  vins <- unique(prov$vintage[prov$base == tech@name])
  if (!length(vins)) vins <- NA_character_
  out <- list()
  for (vin in vins) {
    pick <- function(cl) {
      sel <- prov$base == tech@name & !is.na(prov$cluster) & prov$cluster == cl &
        (if (is.na(vin)) is.na(prov$vintage) else
           (!is.na(prov$vintage) & prov$vintage == vin))
      as.character(prov$name[sel])
    }
    nref <- pick(dc$cluster[1])
    if (length(nref) != 1L) next
    for (i in seq_len(nrow(dc))[-1]) {
      nvar <- pick(dc$cluster[i])
      # A cluster with no variant in THIS vintage used to skip the tie in
      # silence, leaving that tranche free while its siblings were tied -- the
      # shares then held for some vintages and not others, with no symptom.
      # Shares require the same cluster set in every vintage.
      if (length(nvar) != 1L) {
        stop(cls, ' "', tech@name, '": cluster "', dc$cluster[i],
             '" has no variant in vintage "',
             if (is.na(vin)) "NA" else vin,
             '" while "', dc$cluster[1], '" does, so the capacity shares ',
             'cannot be tied there. A shared set needs the same clusters in ',
             'every vintage.', call. = FALSE)
      }
      nm <- paste0(.VARIANT_SHARE_PREFIX, .variant_token(tech@name),
                   if (!is.na(vin)) .variant_token(vin) else "",
                   .variant_token(dc$cluster[i]))
      cns <- newConstraint(
        name = nm,
        desc = paste0("Capacity share tie: ", dc$cluster[i], " / ",
                      dc$cluster[1], " = ", format(dc$cap.share.fx[i]), " / ",
                      format(dc$cap.share.fx[1]), " for ", tech@name),
        eq = "==", for.each = cells, rhs = 0, defVal = 0,
        # A share ratio is exact, not a quantity to smooth between milestones.
        interpolation = "inter",
        t1 = list(variable = bvar,
                  for.sum = stats::setNames(list(nvar), def$key),
                  mult = dc$cap.share.fx[1]),
        t2 = list(variable = bvar,
                  for.sum = stats::setNames(list(nref), def$key),
                  mult = -dc$cap.share.fx[i]))
      cns@misc$.variant_source <- tech@name
      cns@misc$.variant_class <- cls
      out[[nm]] <- cns
    }
  }
  out
}

# Constraints bounding a cluster's share of its FAMILY's activity, from the
# `act.share.lo/up/fx` columns of its `@cluster` declaration.
#
# This is what makes clustering mean anything once regional borders are gone.
# Merge two regions and their plants compete on one copperplate, where the
# merit order keeps only the cheapest variant: the spread the clustering was
# built to preserve is present in the data and absent from the dispatch. A
# floor on a cluster's share of the family's output is the bound that prevents
# it.
#
# NOT the same lever as `afs`, which bounds activity against the cluster's OWN
# capacity: a plant told to run at 40% of what it built can comply by building
# less, so an `afs` floor pushes toward early retirement. A share of the family
# can only be met by keeping capacity, which is usually what was meant.
#
# Unpinned dimensions of the variable -- `timeslice`, and `comm` where the
# variable carries one -- are summed by the constraint builder, so the bound is
# annual and across commodities. A per-timeslice or per-commodity share would
# be a much stronger statement and needs a declaration that can carry those
# dimensions; `@cluster` cannot.
#' @noRd
.variant_act_share_constraints <- function(tech, prov, regions, years) {
  def <- .variant_def(tech)
  if (is.null(def)) return(list())
  avar <- def$bound_var$act
  if (is.null(avar)) return(list())
  dc <- .declared_clusters(tech)
  if (is.null(dc) || nrow(dc) < 2L) return(list())
  stems <- c(lo = "act.share.lo", up = "act.share.up", fx = "act.share.fx")
  stems <- stems[stems %in% names(dc)]
  if (!length(stems)) return(list())
  if (!any(vapply(stems, function(x) any(!is.na(dc[[x]])), logical(1)))) {
    return(list())
  }
  cls <- class(tech)[1]
  dc <- dc[order(dc$order, dc$cluster, na.last = TRUE), , drop = FALSE]

  cell_args <- list(year = years)
  if ("region" %in% def$bound_dims) {
    cell_args <- c(list(region = regions), cell_args)
  }
  cells <- do.call(expand.grid, c(cell_args,
    list(KEEP.OUT.ATTRS = FALSE, stringsAsFactors = FALSE)))

  vins <- unique(prov$vintage[prov$base == tech@name])
  if (!length(vins)) vins <- NA_character_
  out <- list()
  for (vin in vins) {
    pick <- function(cl) {
      sel <- prov$base == tech@name & !is.na(prov$cluster) &
        prov$cluster == cl &
        (if (is.na(vin)) is.na(prov$vintage) else
           (!is.na(prov$vintage) & prov$vintage == vin))
      as.character(prov$name[sel])
    }
    all_nm <- unlist(lapply(dc$cluster, pick), use.names = FALSE)
    # The denominator is the family, so every cluster must be present in this
    # vintage or the share is a fraction of something other than what was
    # declared.
    if (length(all_nm) != nrow(dc)) next
    for (i in seq_len(nrow(dc))) {
      nvar <- pick(dc$cluster[i])
      for (sfx in names(stems)) {
        sh <- dc[[stems[[sfx]]]][i]
        if (is.na(sh)) next
        if (!is.finite(sh) || sh < 0 || sh > 1) {
          stop(cls, ' "', tech@name, '": `', stems[[sfx]], '` of cluster "',
               dc$cluster[i], '" is ', format(sh),
               '. An activity share is a FRACTION of the group total, so it ',
               'must lie between 0 and 1.', call. = FALSE)
        }
        nm <- paste0(.VARIANT_ASHARE_PREFIX, .variant_token(tech@name),
                     if (!is.na(vin)) .variant_token(vin) else "",
                     .variant_token(dc$cluster[i]), toupper(sfx))
        cns <- newConstraint(
          name = nm,
          desc = paste0("Activity share ", sfx, ": ", dc$cluster[i], " = ",
                        format(sh), " of ", tech@name),
          eq = unname(.variant_bound_eq[[sfx]]), for.each = cells, rhs = 0,
          defVal = 0, interpolation = "inter",
          t1 = list(variable = avar,
                    for.sum = stats::setNames(list(nvar), def$key),
                    mult = 1),
          t2 = list(variable = avar,
                    for.sum = stats::setNames(list(all_nm), def$key),
                    mult = -sh))
        cns@misc$.variant_source <- tech@name
        cns@misc$.variant_class <- cls
        out[[nm]] <- cns
      }
    }
  }
  out
}

# Apply a cluster's FIXED share to the slot it scales.
#
# The ordinary per-variant step filters rows and stamps the cell's label on
# them. A share-scaled slot needs two more things: its quantities multiplied by
# this cluster's share, and its region replaced by the cluster's own -- a coarse
# total of 100 at `WEST` becoming 60 at `W1` and 40 at `W2`. Only classes that
# declare `share_scales` in the registry are touched, so nothing else changes.
#' @noRd
.variant_share_scale <- function(d, tech, slot_name, cluster) {
  def <- .variant_def(tech)
  if (is.null(def) || is.null(def$share_scales)) return(d)
  if (slot_name %in% def$region_follows) {
    if (!is.data.frame(d) || !nrow(d) || is.na(cluster)) return(d)
    dc <- .declared_clusters(tech)
    i <- if (is.null(dc)) NA else match(cluster, as.character(dc$cluster))
    if (!is.na(i) && "region" %in% names(dc) && "region" %in% names(d)) {
      r <- as.character(dc$region[i])
      if (length(r) == 1L && !is.na(r) && nzchar(r)) d$region <- r
    }
    return(d)
  }
  if (!identical(slot_name, def$share_scales)) return(d)
  if (!is.data.frame(d) || !nrow(d) || is.na(cluster)) return(d)
  dc <- .declared_clusters(tech)
  col <- def$share_col
  if (is.null(dc) || is.null(col) || !col %in% names(dc)) return(d)
  # A share names one parallel PART of a process, and `share_region` even
  # rewrites the row's region to the declared one -- both assume a label sits
  # in exactly one row. Now that a label may span regions, refuse the
  # combination rather than silently taking the first row's share.
  nrow_lab <- sum(as.character(dc$cluster) == cluster)
  if (nrow_lab > 1L && any(!is.na(dc[[col]][as.character(dc$cluster) == cluster]))) {
    stop(class(tech)[1], ' "', tech@name, '": cluster "', cluster,
         '" is declared in several regions AND carries `', col,
         '`. A share is a fraction of one process in one region, so the two ',
         'have no combined reading -- give the regional variants distinct ',
         'cluster labels, or drop the share.', call. = FALSE)
  }
  i <- match(cluster, as.character(dc$cluster))
  if (is.na(i)) return(d)
  sh <- suppressWarnings(as.numeric(dc[[col]][i]))
  if (!is.finite(sh)) return(d)
  vals <- .agg_values(d)
  for (v in vals) d[[v]] <- d[[v]] * sh
  if (isTRUE(def$share_region) && "region" %in% names(dc) &&
      "region" %in% names(d)) {
    r <- as.character(dc$region[i])
    if (length(r) == 1L && !is.na(r) && nzchar(r)) d$region <- r
  }
  d
}

# Per-cluster FIXED capacity, or NULL when the class/slot cannot carry one.
# Returns one value per requested cluster, NA where that cluster has no `.fx`.
.cluster_fixed_caps <- function(tech, clusters, def) {
  if (!.hasSlot(tech, "capacity")) return(NULL)
  cap <- as.data.frame(tech@capacity)
  if (nrow(cap) == 0L || !"cluster" %in% names(cap)) return(NULL)
  bpre <- if (is.null(def$bound_prefix)) "" else def$bound_prefix
  # `stock` as well as `cap.fx`: an EXISTING fleet already fixes the
  # proportions just as a fixed bound does. The tie is on TOTAL capacity in
  # every year, so a stock out of proportion makes the model infeasible in its
  # first year -- and before this it did so with no message pointing at the
  # shares, which is the hardest kind of failure to read.
  col <- paste0(bpre, "cap.fx")
  if (!col %in% names(cap)) col <- paste0(bpre, "stock")
  if (!col %in% names(cap)) return(NULL)
  vals <- vapply(clusters, function(cl) {
    r <- cap[!is.na(cap$cluster) & cap$cluster == cl, , drop = FALSE]
    v <- r[[col]][!is.na(r[[col]])]
    if (length(v)) as.numeric(v[1]) else NA_real_
  }, numeric(1))
  if (all(is.na(vals))) return(NULL)
  unname(vals)
}

# Group-aggregate bounds on a FLOW, from a `"TOTAL"` token in the vintage or
# cluster column of a non-capacity slot.
#
# Capacity group bounds (above) constrain a stock: one summand, one variable, no
# selector columns. A flow bound differs in two ways. It can vary by TIMESLICE,
# which the capacity cell grid has no room for; and its variable may carry
# selector dimensions -- `vTradeIr`'s `src`/`dst` -- that identify WHICH flow is
# bounded. Those are pinned inside `for.sum`, not `for.each`, because they are
# dimension names rather than sets, and one constraint is emitted per key
# combination.
#
# Why this is needed rather than splitting the bound across variants: a tranched
# line already has its CAPACITY split, so a per-tranche `ava.up` of half the
# line's limit forces flow onto the dearer tranche before the cheap one is full.
# On a 100-unit line in two tranches with a 50 flow limit that doubles the
# modelled loss (2 instead of the true 1). Only the aggregate is correct.
.variant_flow_group_constraints <- function(tech, prov, regions, years, slices) {
  def <- .variant_def(tech)
  if (is.null(def) || is.null(def$flow_bounds)) return(list())
  cls <- class(tech)[1]
  out <- list()

  for (fb in def$flow_bounds) {
    if (!.hasSlot(tech, fb$slot)) next
    d <- as.data.frame(slot(tech, fb$slot))
    dims <- intersect(.variant_dims, names(d))
    if (nrow(d) == 0L || length(dims) == 0L) next

    is_tot <- Reduce(`|`, lapply(dims, function(x)
      !is.na(d[[x]]) & d[[x]] == .VARIANT_TOTAL))
    rows <- d[is_tot, , drop = FALSE]
    if (nrow(rows) == 0L) next

    bcols <- as.vector(outer(fb$stems, c(".lo", ".up", ".fx"), paste0))
    lv <- lapply(stats::setNames(dims, dims),
                 function(x) .variant_levels(tech, x))

    for (i in seq_len(nrow(rows))) {
      r <- rows[i, , drop = FALSE]
      tot   <- dims[vapply(dims, function(x) !is.na(r[[x]]) &&
                             r[[x]] == .VARIANT_TOTAL, logical(1))]
      per   <- dims[vapply(dims, function(x) is.na(r[[x]]), logical(1))]
      fixed <- setdiff(dims, c(tot, per))
      per   <- per[vapply(per, function(x) length(lv[[x]]) > 0L, logical(1))]

      hit <- intersect(bcols, names(r))
      hit <- hit[vapply(hit, function(bc) !is.na(r[[bc]]), logical(1))]
      # A row this builder cannot use may still be for another one -- `@trade`
      # carries both `ava.*` (here) and `af.*`. The "usable by nobody" case is
      # caught once, in .variant_validate().
      if (!length(hit)) next

      # Which key combinations (e.g. routes) this row speaks for: the value it
      # names, or every one the object declares.
      keyvals <- lapply(stats::setNames(fb$keys, fb$keys), function(k) {
        if (k %in% names(r) && !is.na(r[[k]])) as.character(r[[k]])
        else unique(as.character(d[[k]][!is.na(d[[k]])]))
      })
      keygrid <- if (length(fb$keys) && all(lengths(keyvals) > 0)) {
        expand.grid(keyvals, KEEP.OUT.ATTRS = FALSE, stringsAsFactors = FALSE)
      } else data.frame(.one = 1L)

      grid <- if (length(per)) {
        expand.grid(lv[per], KEEP.OUT.ATTRS = FALSE, stringsAsFactors = FALSE)
      } else data.frame(.one = 1L)

      for (bc in hit) {
        val <- r[[bc]]
        sfx <- sub("^.*[.]", "", bc)
        for (g in seq_len(nrow(grid))) {
          keep <- rep(TRUE, nrow(prov))
          for (x in per)   keep <- keep & !is.na(prov[[x]]) & prov[[x]] == grid[[x]][g]
          for (x in fixed) keep <- keep & !is.na(prov[[x]]) & prov[[x]] == r[[x]]
          variants <- prov$name[keep]
          if (length(variants) < 1L) next

          for (kk in seq_len(nrow(keygrid))) {
            # `for.each` carries only the cell dims the bound may vary over,
            # restricted to what the row named.
            cell_args <- list()
            for (cd in fb$cells) {
              pool <- switch(cd, year = years, timeslice = slices,
                             region = regions, NULL)
              if (is.null(pool)) next
              cell_args[[cd]] <- if (cd %in% names(r) && !is.na(r[[cd]]))
                (if (cd == "year") as.integer(r[[cd]]) else as.character(r[[cd]]))
                else pool
            }
            cells <- do.call(expand.grid, c(cell_args,
              list(KEEP.OUT.ATTRS = FALSE, stringsAsFactors = FALSE)))
            if (!nrow(cells)) next

            fs <- c(stats::setNames(list(variants), def$key),
                    lapply(stats::setNames(fb$keys, fb$keys),
                           function(k) keygrid[[k]][kk]))
            nm <- paste0(.VARIANT_GROUP_PREFIX, .variant_token(tech@name),
                         .variant_token(bc),
                         if (length(per)) paste0(vapply(per, function(x)
                           .variant_token(grid[[x]][g]), character(1)),
                           collapse = "") else "",
                         if (length(fb$keys)) paste0(vapply(fb$keys, function(k)
                           .variant_token(keygrid[[k]][kk]), character(1)),
                           collapse = "") else "")
            cns <- newConstraint(
              name = nm,
              desc = paste0("Group ", sfx, " bound on ", sub("[.].*$", "", bc),
                            " across ", paste(tot, collapse = "+"), " for ",
                            tech@name),
              eq = .variant_bound_eq[[sfx]],
              for.each = cells,
              term1 = list(variable = fb$var, for.sum = fs),
              defVal = as.numeric(val))
            cns@misc$.variant_source <- tech@name
            cns@misc$.variant_class <- cls
            out[[nm]] <- cns
          }
        }
      }
    }
  }
  out
}

# Group-aggregate AVAILABILITY-FACTOR bounds: a `"TOTAL"` token on `@af` /
# `@afs`, bounding the summed ACTIVITY of a group of variants against their
# summed CAPACITY.
#
#   sum_k act_k  <op>  af * cap2act * share_s * sum_k cap_k
#
# Unlike a capacity group bound this has TWO summands and a coefficient, and the
# coefficient varies by timeslice (`pTimesliceShare[s]`) -- carried in a
# timeslice-keyed `mult`, which is only usable because the data.frame-`mult`
# defect on multi-indexed variables was fixed.
#
# `afs` differs from `af` in one way: the activity side is summed over the
# DESCENDANTS of the named slice rather than taken at that slice, so the
# constraint is emitted once per named parent with the descendants listed in
# `for.sum`. `timeslice_ancestry` is a transitive closure, so that is a lookup.
#
# WHAT THIS IS AND IS NOT. A group bound is a constraint in its own right --
# "however good the weather, the fleet cannot exceed X% of nameplate". It is NOT
# the sum of the per-variant limits: those carry each variant's own weather
# factor, a `prod{}` only the solver template can evaluate. That sum is still
# enforced, because the per-variant constraints remain. A group bound with its
# OWN weather profile would need a model equation and is not attempted here.
.variant_af_group_constraints <- function(tech, prov, regions, years, slices,
                                          shares, ancestry) {
  def <- .variant_def(tech)
  if (is.null(def) || is.null(def$af_bounds)) return(list())
  cls <- class(tech)[1]
  c2a <- tryCatch(as.numeric(tech@cap2act), error = function(e) 1)
  if (!length(c2a) || !is.finite(c2a)) c2a <- 1
  shr <- function(x) {
    v <- shares$share[match(as.character(x), as.character(shares$timeslice))]
    ifelse(is.na(v), 1, v)
  }
  out <- list()

  for (ab in def$af_bounds) {
    if (!.hasSlot(tech, ab$slot)) next
    d <- as.data.frame(slot(tech, ab$slot))
    dims <- intersect(.variant_dims, names(d))
    if (nrow(d) == 0L || length(dims) == 0L) next
    is_tot <- Reduce(`|`, lapply(dims, function(x)
      !is.na(d[[x]]) & d[[x]] == .VARIANT_TOTAL))
    rows <- d[is_tot, , drop = FALSE]
    if (nrow(rows) == 0L) next

    bcols <- paste0(ab$stem, c(".lo", ".up", ".fx"))
    lv <- lapply(stats::setNames(dims, dims),
                 function(x) .variant_levels(tech, x))

    for (i in seq_len(nrow(rows))) {
      r <- rows[i, , drop = FALSE]
      tot   <- dims[vapply(dims, function(x) !is.na(r[[x]]) &&
                             r[[x]] == .VARIANT_TOTAL, logical(1))]
      per   <- dims[vapply(dims, function(x) is.na(r[[x]]), logical(1))]
      fixed <- setdiff(dims, c(tot, per))
      per   <- per[vapply(per, function(x) length(lv[[x]]) > 0L, logical(1))]

      hit <- intersect(bcols, names(r))
      hit <- hit[vapply(hit, function(bc) !is.na(r[[bc]]), logical(1))]
      if (!length(hit)) next

      # Which timeslice cells this row speaks for. For `af` each named slice is
      # its own cell; for `afs` the named slice is a PARENT and the activity is
      # summed over its descendants.
      parents <- if ("timeslice" %in% names(r) && !is.na(r$timeslice))
        as.character(r$timeslice) else slices
      regs <- if ("region" %in% names(r) && !is.na(r$region))
        as.character(r$region) else regions
      yrs  <- if ("year" %in% names(r) && !is.na(r$year))
        as.integer(r$year) else years

      grid <- if (length(per)) {
        expand.grid(lv[per], KEEP.OUT.ATTRS = FALSE, stringsAsFactors = FALSE)
      } else data.frame(.one = 1L)

      for (bc in hit) {
        val <- as.numeric(r[[bc]])
        sfx <- sub("^.*[.]", "", bc)
        for (g in seq_len(nrow(grid))) {
          keep <- rep(TRUE, nrow(prov))
          for (x in per)   keep <- keep & !is.na(prov[[x]]) & prov[[x]] == grid[[x]][g]
          for (x in fixed) keep <- keep & !is.na(prov[[x]]) & prov[[x]] == r[[x]]
          variants <- prov$name[keep]
          if (length(variants) < 1L) next

          for (ps in parents) {
            act_slices <- if (isTRUE(ab$sum_children)) {
              unique(c(ps, ancestry$child[as.character(ancestry$parent) == ps]))
            } else ps
            # The capacity side is weighted by the share of the NAMED slice --
            # the parent's own share for `afs`, the slice's for `af`.
            coef <- -val * c2a * shr(ps)
            cells <- expand.grid(region = regs, year = yrs,
                                 KEEP.OUT.ATTRS = FALSE,
                                 stringsAsFactors = FALSE)
            if (!nrow(cells)) next
            nm <- paste0(.VARIANT_GROUP_PREFIX, .variant_token(tech@name),
                         .variant_token(bc),
                         if (length(per)) paste0(vapply(per, function(x)
                           .variant_token(grid[[x]][g]), character(1)),
                           collapse = "") else "",
                         .variant_token(ps))
            cns <- newConstraint(
              name = nm,
              desc = paste0("Group ", sfx, " ", ab$stem, " bound across ",
                            paste(tot, collapse = "+"), " for ", tech@name,
                            " at ", ps),
              eq = .variant_bound_eq[[sfx]],
              for.each = cells,
              term1 = list(
                variable = ab$act,
                for.sum = c(stats::setNames(list(variants), def$key),
                            list(timeslice = act_slices))),
              term2 = list(
                variable = ab$cap,
                for.sum = stats::setNames(list(variants), def$key),
                mult = coef),
              rhs = 0, defVal = 0, interpolation = "inter")
            cns@misc$.variant_source <- tech@name
            cns@misc$.variant_class <- cls
            out[[nm]] <- cns
          }
        }
      }
    }
  }
  out
}

.variant_group_constraints <- function(tech, prov, regions, years) {
  def <- .variant_def(tech)
  if (is.null(def) || !.hasSlot(tech, "capacity")) return(list())
  cls <- class(tech)[1]
  bvar <- def$bound_var
  bdims <- def$bound_dims

  cap <- as.data.frame(tech@capacity)
  dims <- intersect(.variant_dims, names(cap))
  if (nrow(cap) == 0L || length(dims) == 0L) return(list())

  is_tot <- Reduce(`|`, lapply(dims, function(d)
    !is.na(cap[[d]]) & cap[[d]] == .VARIANT_TOTAL))
  rows <- cap[is_tot, , drop = FALSE]
  if (nrow(rows) == 0L) return(list())

  lv <- lapply(stats::setNames(dims, dims), function(d) .variant_levels(tech, d))
  out <- list()
  acc <- list()   # constraint name -> accumulated cells + summands

  for (i in seq_len(nrow(rows))) {
    r <- rows[i, , drop = FALSE]
    tot   <- dims[vapply(dims, function(d) !is.na(r[[d]]) &&
                           r[[d]] == .VARIANT_TOTAL, logical(1))]
    per   <- dims[vapply(dims, function(d) is.na(r[[d]]), logical(1))]
    fixed <- setdiff(dims, c(tot, per))
    per   <- per[vapply(per, function(d) length(lv[[d]]) > 0L, logical(1))]

    # Scan EVERY bound-shaped column the row carries, and look the stem up in
    # `bound_var`. Deriving the scan list from a prefix instead let a column the
    # class does have -- storage's `inp.*` / `stg.*` -- match nothing and be
    # skipped in silence. An unsupported stem must be loud.
    for (bc in grep("[.](lo|up|fx)$", names(r), value = TRUE)) {
      val <- r[[bc]]
      if (is.na(val)) next
      stem <- sub("[.](lo|up|fx)$", "", bc)
      sfx  <- sub("^.*[.]", "", bc)
      if (is.null(bvar[[stem]])) {
        stop('Group-aggregate ("', .VARIANT_TOTAL, '") bounds on ', cls, ' "',
             tech@name, '" are supported on ',
             paste0(names(bvar), ".*", collapse = ", "),
             ' but not on `', bc, '`. The retirement variables carry a second ',
             'year index (and no retirement equation exists for storage or ',
             'trade), so a group retirement bound must be written explicitly ',
             'with `newConstraint()`.', call. = FALSE)
      }
      grid <- if (length(per)) {
        expand.grid(lv[per], KEEP.OUT.ATTRS = FALSE, stringsAsFactors = FALSE)
      } else {
        data.frame(.one = 1L)
      }

      for (g in seq_len(nrow(grid))) {
        keep <- rep(TRUE, nrow(prov))
        for (d in per)   keep <- keep & !is.na(prov[[d]]) & prov[[d]] == grid[[d]][g]
        for (d in fixed) keep <- keep & !is.na(prov[[d]]) & prov[[d]] == r[[d]]
        variants <- prov$name[keep]
        if (length(variants) < 1L) next

        # The name identifies (technology, bound column, per-level cell) plus
        # region/year ONLY when the user restricted them.
        #
        # Ideally region and year would be pure data -- one constraint whose RHS
        # is a (region, year) table. `newConstraint()` cannot represent that:
        # its RHS interpolation collapses the region dimension and AVERAGES the
        # values (a per-region 5 and 8 come back as region = NA, value = 6.5),
        # so a region-varying bound is silently wrong. Until that is fixed, a
        # restricted region/year is part of the identity, which keeps every
        # bound correct and distinct. The common case -- one bound for all
        # regions and years -- still yields exactly one constraint.
        rg <- if ("region" %in% names(r) && !is.na(r$region))
          as.character(r$region) else NA_character_
        yr <- if ("year" %in% names(r) && !is.na(r$year)) as.integer(r$year) else NA_integer_
        # A class whose capacity variable has no region index cannot carry a
        # region-restricted group bound: `newConstraint()` auto-sums an unmatched
        # for.each dimension, so it would silently replicate the same region-free
        # constraint once per region (and be plain wrong for `.fx`).
        if (!is.na(rg) && !"region" %in% bdims) {
          stop('A group-aggregate `', bc, '` bound for ', cls, ' "', tech@name,
               '" names region "', rg, '", but ', bvar[[stem]],
               ' has no region index -- a ', cls,
               ' group bound can only span years. Drop the `region` value.')
        }
        nm <- paste0(.VARIANT_GROUP_PREFIX, .variant_token(tech@name),
                     .variant_token(bc),
                     if (length(per)) paste0(vapply(per, function(d)
                       .variant_token(grid[[d]][g]), character(1)),
                       collapse = "") else "",
                     if (length(fixed)) paste0(vapply(fixed, function(d)
                       .variant_token(r[[d]]), character(1)),
                       collapse = "") else "",
                     if (!is.na(rg)) paste0("R", .variant_token(rg)) else "",
                     if (!is.na(yr)) paste0("Y", .variant_token(yr)) else "")

        # `for.each` carries only the dimensions the capacity variable has.
        cell_args <- list(year = if (!is.na(yr)) yr else years)
        if ("region" %in% bdims) {
          cell_args <- c(list(region = if (!is.na(rg)) rg else regions), cell_args)
        }
        cells <- do.call(expand.grid, c(cell_args,
          list(KEEP.OUT.ATTRS = FALSE, stringsAsFactors = FALSE)))

        # Same identity twice => the same cells bounded by two different values.
        if (!is.null(acc[[nm]])) {
          stop('Contradictory group-aggregate `', bc, '` bounds for ', cls, ' "',
               tech@name, '": ', format(acc[[nm]]$val), ' and ', format(val),
               ' both apply to ',
               if (is.na(rg)) "all regions" else paste0('region "', rg, '"'),
               " / ",
               if (is.na(yr)) "all years" else paste0("year ", yr),
               ". Give one bound per (region, year).")
        }
        acc[[nm]] <- list(cells = cells, variants = variants, bc = bc,
                          sfx = sfx, stem = stem, tot = tot, val = val)
      }
    }
  }

  for (nm in names(acc)) {
    a <- acc[[nm]]
    cns <- newConstraint(
      name = nm,
      desc = paste0("Group ", a$sfx, " bound on ", a$stem, " across ",
                    paste(a$tot, collapse = "+"), " for ", tech@name),
      eq = .variant_bound_eq[[a$sfx]],
      # for.each is exactly the bounded cells: there is no non-binding default
      # for `.fx`, so spanning every cell would pin the sum to the default
      # wherever the user gave no bound.
      for.each = a$cells,
      term1 = list(variable = bvar[[a$stem]],
                   for.sum = stats::setNames(list(a$variants), def$key)),
      defVal = as.numeric(a$val)
    )
    cns@misc$.variant_source <- tech@name
    cns@misc$.variant_class <- cls
    out[[nm]] <- cns
  }
  out
}

# Labels are reduced to alphanumerics for the variant name, and that reduction is
# many-to-one: "best-1" and "best 1" both become "best1". Two labels that collapse
# would mint the same variant name and one process would silently replace the
# other, so refuse up front. Must run on the RAW labels, hence per object.
.variant_check_tokens <- function(tech) {
  for (dm in .variant_dims_of(tech)) {
    lv <- .variant_levels(tech, dm)
    if (length(lv) < 1L) next
    tok <- .variant_token(lv)
    empty <- lv[!nzchar(tok)]
    if (length(empty) > 0L) {
      stop('The ', dm, ' label(s) ', paste0('"', empty, '"', collapse = ", "),
           ' of ', class(tech)[1], ' "', tech@name, '" contain no letters or digits, so ',
           'they reduce to an empty variant-name token. Rename them.')
    }
    if (anyDuplicated(tok) > 0L) {
      dups <- unique(tok[duplicated(tok)])
      msg <- vapply(dups, function(t) {
        paste0(paste0('"', lv[tok == t], '"', collapse = " and "),
               ' both reduce to "', t, '"')
      }, character(1))
      stop("Distinct ", dm, " labels of ", class(tech)[1], " \"", tech@name,
           "\" collapse to the same variant-name token: ",
           paste(msg, collapse = "; "),
           ". They would produce one variant instead of two -- rename one, or ",
           "use labels that differ in letters or digits.")
    }
  }
  invisible(TRUE)
}

# -------------------------------------------------------------------------- #
# expansion
# -------------------------------------------------------------------------- #

# -- variants that share an activity ----------------------------------------- #
# The vintages of a technology (within one cluster) that differ on the capacity
# side only -- investment, lifetime, fixed O&M, capacity-based auxiliary flows,
# stock and limits -- need one activity between them. Each such variant keeps
# its capacity side and gives up its commodities, availability and weather; a
# BASE technology carries those, and its capacity is the weighted sum of its
# variants' (mTechVariant, pTechVariantWeight, eqTechCap). The weight is the
# variant's weather factor relative to the first vintage's, so the base's
# capacity is an effective one: capacity in its own units is the variants'.
.CAP_SIDE_SLOTS <- c("vintage", "capacity", "invcost", "fixom")
.CAP_SIDE_AEFF <- c("cap2ainp", "cap2aout", "ncap2ainp", "ncap2aout",
                    "pho2ainp", "pho2aout", "ret2ainp", "ret2aout")
.ACT_SIDE_SLOTS <- c("input", "output", "group", "geff", "ceff", "af", "afs",
                     "weather", "varom")
# a trade: the flows, their costs and their auxiliary commodities are the
# activity side; the routes and the commodity stay on every variant
.ACT_SIDE_SLOTS_TRADE <- c("trade", "varom", "weather", "aeff", "aux")
# a storage: its commodities and the ratios between its parts stay on every
# variant, which keeps its three capacities and the links between them
.ACT_SIDE_SLOTS_STORAGE <- c("startLevel", "seff", "af", "varom", "target", "weather")
.act_side_slots <- function(v) {
  if (methods::is(v, "trade")) return(.ACT_SIDE_SLOTS_TRADE)
  if (methods::is(v, "storage")) return(.ACT_SIDE_SLOTS_STORAGE)
  .ACT_SIDE_SLOTS
}
# the capacity-driven columns of an aeff table
.cap_side_aeff <- function(v) {
  if (methods::is(v, "storage")) {
    return(grep("cap2a(inp|out)$|^(pho|ret)2a(inp|out)$", names(v@aeff), value = TRUE))
  }
  .CAP_SIDE_AEFF
}
.AEFF_KEYS <- c("vintage", "cluster", "acomm", "comm", "region", "year",
                "timeslice")

# The rows of an aeff table that still carry a value once `drop` columns are
# cleared.
.aeff_without <- function(d, drop) {
  d <- as.data.frame(d)
  if (!nrow(d)) return(d)
  for (cn in intersect(drop, names(d))) d[[cn]] <- NA_real_
  val <- setdiff(names(d), .AEFF_KEYS)
  keep <- Reduce(`|`, lapply(val, function(cn) !is.na(d[[cn]])), rep(FALSE, nrow(d)))
  d <- d[keep, , drop = FALSE]
  rownames(d) <- NULL
  d
}

# The variables a capacity variant holds; every other technology variable is
# the base's.
.CAP_SIDE_VARS <- c("vTechCap", "vTechNewCap", "vTechStockCap",
                    "vTechRetiredStock", "vTechRetiredNewCap", "vTechPhaseOut",
                    "vTechStockPhaseOut", "vTechEac", "vTechInv", "vTechFixom",
                    "vTechRetCost",
                    "vTradeCap", "vTradeNewCap", "vTradeStockCap",
                    "vTradeRetiredStock", "vTradeRetiredNewCap", "vTradeEac",
                    "vTradeInv", "vTradeFixom", "vTradeRetCost",
                    "vStorageOutCap", "vStorageInpCap", "vStorageStgCap",
                    "vStorageOutNewCap", "vStorageInpNewCap", "vStorageStgNewCap",
                    "vStorageOutStockCap", "vStorageInpStockCap", "vStorageStgStockCap",
                    "vStorageOutRetiredStock", "vStorageInpRetiredStock",
                    "vStorageStgRetiredStock", "vStorageOutRetiredNewCap",
                    "vStorageInpRetiredNewCap", "vStorageStgRetiredNewCap",
                    "vStoragePhaseOut", "vStorageStockPhaseOut", "vStorageEac",
                    "vStorageInv", "vStorageFixom", "vStorageRetCost")

# Of the provenance rows `rows`, the names that hold variable `v`: the
# capacity variants and the full ones for a capacity-side variable, the bases
# and the full ones for any other.
.shared_holders <- function(rows, v) {
  if (v %in% .CAP_SIDE_VARS) return(as.character(rows$name[!rows$role %in% "base"]))
  as.character(rows$name[is.na(rows$carrier)])
}

# The names `x` of a constraint term on variable `v`, where a declared
# technology or a base stands for the technologies that hold `v`, and a
# capacity-only variant for the process that carries its activity.
.shared_names <- function(x, prov, v) {
  if (is.null(prov) || !"role" %in% names(prov)) return(x)
  unique(unlist(lapply(as.character(x), function(nm) {
    d <- prov[as.character(prov$base) == nm, , drop = FALSE]
    if (nrow(d)) return(.shared_holders(d, v))
    if (any(prov$role %in% "base" & prov$name == nm)) {
      return(.shared_holders(prov[prov$name == nm | prov$carrier %in% nm, , drop = FALSE], v))
    }
    # a variant named itself: its activity is its carrier's
    own <- prov[prov$name == nm, , drop = FALSE]
    if (nrow(own) && !is.na(own$carrier[1]) && !v %in% .CAP_SIDE_VARS) {
      return(as.character(own$carrier[1]))
    }
    nm
  }), use.names = FALSE))
}

# `x` without the technologies that do not hold variable `v`.
.shared_side <- function(x, prov, v) {
  if (is.null(prov) || !"role" %in% names(prov)) return(x)
  drop <- if (v %in% .CAP_SIDE_VARS) prov$name[prov$role %in% "base"] else
    prov$name[!is.na(prov$carrier)]
  setdiff(x, as.character(drop))
}

# What the custom constraints name in terms on an activity-side variable: a
# vintage among them keeps its own activity. `names` are technology names as
# written; `rules` are terms that pick vintages of a technology (`tech`, as
# written, or a `regex` on the name) through a `vintage` filter.
.activity_named <- function(mod) {
  names_ <- character()
  rules <- list()
  crules <- list()
  linked <- character()
  chr <- function(x) {
    x <- as.character(unlist(x))
    x[!is.na(x) & nzchar(x)]
  }
  # a levy on the activity or the flows of a vintage, or of a variant by name
  levy <- function(o) {
    rt <- tryCatch(as.data.frame(get_lazy_data(o, class(o)[1])),
                   error = function(e) NULL)
    if (is.null(rt)) return(invisible())
    set <- vapply(intersect(c("act", "inp", "out"), names(rt)),
                  function(k) any(!is.na(rt[[k]])), logical(1))
    if (!any(set)) return(invisible())
    nm <- c(chr(.levy_slot(o, "process")), if ("process" %in% names(rt)) chr(rt$process))
    vin <- chr(.levy_slot(o, "vintage"))
    vrx <- chr(.levy_slot(o, "vintage_"))
    if (length(c(chr(.levy_slot(o, "cluster")), chr(.levy_slot(o, "cluster_"))))) {
      crules[[length(crules) + 1L]] <<- list(tech = nm, regex = chr(.levy_slot(o, "process_")))
    }
    if (length(vin) || length(vrx)) {
      rules[[length(rules) + 1L]] <<- list(
        tech = nm, regex = chr(.levy_slot(o, "process_")), vintage = vin, vintage_rx = vrx)
    } else {
      names_ <<- c(names_, nm)
    }
  }
  walk <- function(r) {
    if (!methods::is(r, "repository")) return(invisible())
    for (o in r@data) {
      if (methods::is(o, "repository")) { walk(o); next }
      if (methods::is(o, "tax") || methods::is(o, "subsidy")) { levy(o); next }
      if (methods::is(o, "weather") || methods::is(o, "commodity")) {
        ct <- .cluster_table(o)
        if (!is.null(ct) && nrow(ct)) linked <<- c(linked, o@name)
        next
      }
      if (!methods::is(o, "constraint")) next
      each <- tryCatch(o@for.each, error = function(e) NULL)
      for (tm in o@lhs) {
        if (!methods::is(tm, "summand")) next
        v <- chr(tm@variable)
        if (!length(v) || !grepl("^v(Tech|Trade|Storage)", v) || v %in% .CAP_SIDE_VARS) next
        key <- if (grepl("^vTrade", v)) "trade" else if (grepl("^vStorage", v)) "stg" else "tech"
        nm <- chr(tm@for.sum[[key]])
        if (is.data.frame(each) && key %in% names(each)) nm <- c(nm, chr(each[[key]]))
        vin <- chr(tm@vintage)
        if (length(c(chr(tm@cluster), chr(tm@cluster_)))) {
          crules[[length(crules) + 1L]] <<- list(tech = nm, regex = chr(tm@process_))
        }
        rx <- c(chr(tm@process_), chr(tm@vintage_))
        if (length(vin)) {
          rules[[length(rules) + 1L]] <<- list(tech = nm, regex = chr(tm@process_), vintage = vin)
        } else {
          names_ <<- c(names_, nm)
        }
      }
    }
  }
  for (r in mod@data) walk(r)
  list(names = unique(names_), rules = rules, clusters = crules, linked = unique(linked))
}

# Whether an activity term or a levy selects clusters of process `name`, or
# the process links a weather or a commodity that has clusters of its own
# (the link goes by the cluster label): its clusters then keep their
# activities apart from each other.
.clusters_named <- function(name, named, tech = NULL) {
  if (!is.null(tech) && length(named$linked)) {
    refs <- unlist(lapply(c("weather", "input", "output", "aux"), function(s) {
      d <- as.data.frame(slot(tech, s))
      unlist(d[intersect(c("weather", "comm", "acomm"), names(d))], use.names = FALSE)
    }))
    if (any(as.character(refs) %in% named$linked)) return(TRUE)
  }
  for (r in named$clusters) {
    if (!length(r$tech) && !length(r$regex)) return(TRUE)
    if (name %in% r$tech) return(TRUE)
    for (x in r$regex) if (grepl(x, name)) return(TRUE)
  }
  FALSE
}

# The variants of `prov` that `named` (from .activity_named()) keeps apart.
.apart_variants <- function(prov, named) {
  if (is.null(named)) return(character())
  out <- intersect(as.character(prov$name), named$names)
  for (r in named$rules) {
    hit <- prov$vintage %in% r$vintage
    for (x in r$vintage_rx) hit <- hit | (!is.na(prov$vintage) & grepl(x, prov$vintage))
    who <- rep(!length(r$tech) && !length(r$regex), nrow(prov))
    if (length(r$tech)) who <- who | prov$base %in% r$tech | prov$name %in% r$tech
    for (x in r$regex) who <- who | grepl(x, prov$name) | grepl(x, prov$base)
    out <- c(out, as.character(prov$name[hit & who]))
  }
  unique(out)
}

# A variant without its capacity side and its vintage label: what two variants
# must have in common to share an activity.
# `cluster = FALSE`: without the cluster label too, to compare across clusters.
.activity_side <- function(v, cluster = TRUE) {
  v@name <- ""
  for (s in .CAP_SIDE_SLOTS) slot(v, s) <- slot(v, s)[0, , drop = FALSE]
  if (!methods::is(v, "trade")) v@aeff <- .aeff_without(v@aeff, .cap_side_aeff(v))
  drop <- c("vintage", if (!cluster) "cluster")
  for (s in methods::slotNames(v)) {
    d <- slot(v, s)
    if (!is.data.frame(d) || !any(drop %in% names(d))) next
    for (k in intersect(drop, names(d))) d[[k]] <- rep(NA_character_, nrow(d))
    rownames(d) <- NULL
    slot(v, s) <- d
  }
  v
}

# The weight of activity side `a` against the reference `ref`: 1 when they are
# identical, the common ratio of the weather factors when only those differ and
# every availability bound of the technology is a weather-driven one, NA when
# the two cannot share an activity.
.activity_weight <- function(a, ref) {
  if (identical(a, ref)) return(1)
  if (!methods::is(a, "technology")) return(NA_real_)
  wa <- as.data.frame(a@weather)
  wr <- as.data.frame(ref@weather)
  cols <- grep("^waf[.]", names(wa), value = TRUE)
  if (!nrow(wa) || nrow(wa) != nrow(wr)) return(NA_real_)
  x <- unlist(wa[cols], use.names = FALSE)
  y <- unlist(wr[cols], use.names = FALSE)
  if (any(is.na(x) != is.na(y)) || !any(!is.na(x))) return(NA_real_)
  k <- unique(signif((x / y)[!is.na(x)], 12))
  if (length(k) != 1L || !is.finite(k) || k <= 0) return(NA_real_)
  # the scale reaches the bounds only through the weather factor: no annual
  # or commodity availability, no ramp limit, no weather on those
  plain <- function(d, cols) {
    d <- as.data.frame(d)
    cols <- intersect(cols, names(d))
    !nrow(d) || !length(cols) || all(is.na(unlist(d[cols], use.names = FALSE)))
  }
  if (nrow(as.data.frame(ref@afs)) ||
      !plain(ref@af, c("rampup", "rampdown")) ||
      !plain(ref@ceff, c("afc.lo", "afc.up", "afc.fx")) ||
      !plain(ref@weather, grep("^waf[sc][.]", names(wr), value = TRUE))) {
    return(NA_real_)
  }
  wa[cols] <- wr[cols]
  a@weather <- wa
  if (!identical(a, ref)) return(NA_real_)
  k
}

# A variant reduced to its capacity side.
.capacity_side <- function(v) {
  for (s in .act_side_slots(v)) slot(v, s) <- slot(v, s)[0, , drop = FALSE]
  v@misc$capacity_only <- TRUE
  if (methods::is(v, "trade")) return(v)
  d <- as.data.frame(v@aeff)
  d <- .aeff_without(d, setdiff(names(d), c(.AEFF_KEYS, .cap_side_aeff(v))))
  if ("comm" %in% names(d)) d$comm <- rep(NA_character_, nrow(d))
  v@aeff <- d
  ax <- as.data.frame(v@aux)
  v@aux <- ax[ax$acomm %in% d$acomm, , drop = FALSE]
  v@misc$capacity_only <- TRUE
  v
}

# The base of a group: the reference variant's activity side under the name
# the cluster alone gives, standing in every year and never built itself.
.activity_base <- function(ref, name) {
  b <- ref
  b@name <- name
  for (s in c("invcost", "fixom")) slot(b, s) <- slot(b, s)[0, , drop = FALSE]
  if (!methods::is(b, "trade")) {
    b@aeff <- .aeff_without(b@aeff, .cap_side_aeff(b))
    ax <- as.data.frame(b@aux)
    b@aux <- ax[ax$acomm %in% b@aeff$acomm, , drop = FALSE]
  }
  vn <- as.data.frame(ref@vintage)[1, , drop = FALSE]
  for (cn in setdiff(names(vn), "cluster")) vn[[cn]] <- NA
  rownames(vn) <- NULL
  b@vintage <- vn
  cp <- as.data.frame(ref@capacity)[1, , drop = FALSE]
  for (cn in setdiff(names(cp), "cluster")) cp[[cn]] <- NA
  if (!nrow(as.data.frame(ref@capacity))) cp <- as.data.frame(ref@capacity)[NA_integer_, , drop = FALSE]
  cp$ncap.fx <- 0
  rownames(cp) <- NULL
  # a storage base has no capacity row: its parts get no new-capacity
  # variable at all (the part maps)
  b@capacity <- if (methods::is(b, "storage")) as.data.frame(ref@capacity)[0, , drop = FALSE] else cp
  b
}

# A trade whose vintages can share its flows: no absolute flow bound, which
# is a bound of each object, and no electrical data, which describe one line.
.trade_can_share <- function(x) {
  if (!methods::is(x, "trade")) return(FALSE)
  d <- as.data.frame(x@trade)
  cols <- intersect(c("ava.up", "ava.fx", "ava.lo", "reactance", "resistance"), names(d))
  !nrow(d) || !length(cols) || all(is.na(unlist(d[cols], use.names = FALSE)))
}

# A storage whose vintages can share its level and flows: no initial charge
# brought by new capacity, which enters the level of the storage that is
# built, and parts in one fixed proportion.
.storage_can_share <- function(x) {
  if (!methods::is(x, "storage")) return(FALSE)
  d <- as.data.frame(x@aeff)
  if (nrow(d) && "ncap2stg" %in% names(d) && any(!is.na(d$ncap2stg))) return(FALSE)
  .storage_parts_tied(x)
}

# The capacities of a storage's parts are in one fixed proportion: the
# reservoir to the discharger by a fixed duration, the charger by a fixed
# inp2out or inp2stg. Only then are the summed capacities of the vintages
# those of one storage; with free proportions the sum would pair the power
# of one vintage with the energy of another. A part with no data at all
# does not exist and needs no tie; a ratio given as a range ties nothing.
.storage_parts_tied <- function(x) {
  has <- function(part) {
    pre <- paste0("^", part, "[.]")
    for (s in c("capacity", "invcost", "fixom", "seff", "af", "varom", "weather",
                "aeff", "target")) {
      d <- as.data.frame(slot(x, s))
      cols <- grep(pre, names(d), value = TRUE)
      if (nrow(d) && length(cols) && any(!is.na(unlist(d[cols], use.names = FALSE)))) return(TRUE)
    }
    FALSE
  }
  # TRUE: fixed in every row; FALSE: a range somewhere; NA: not declared
  fixed <- function(nm) {
    d <- as.data.frame(slot(x, nm))
    g <- function(k) if (k %in% names(d)) as.numeric(d[[k]]) else rep(NA_real_, nrow(d))
    fx <- g(paste0(nm, ".fx")); lo <- g(paste0(nm, ".lo")); up <- g(paste0(nm, ".up"))
    bare <- g(nm)
    set <- !is.na(fx) | !is.na(lo) | !is.na(up) | !is.na(bare)
    if (!any(set)) return(NA)
    all(!is.na(fx[set]) | (!is.na(lo[set]) & !is.na(up[set]) & lo[set] == up[set]))
  }
  dur <- fixed("duration"); i2o <- fixed("inp2out"); i2s <- fixed("inp2stg")
  if (isFALSE(dur) || isFALSE(i2o) || isFALSE(i2s)) return(FALSE)
  if (has("out") && !isTRUE(dur)) return(FALSE)
  if (has("inp") && !(isTRUE(i2o) || isTRUE(i2s))) return(FALSE)
  TRUE
}

# Expand one process object into its variants. Returns a list of objects of the
# same class (the original, unchanged, when there is nothing to expand) plus the
# provenance rows.
#
# `shared`: whether the vintages that differ on the capacity side only are to
# share one activity (a base and capacity-only variants). The model build asks
# for it; the tools that look at one variant as a whole process -- its
# drawing, its levelized cost -- take every variant complete.
#
# `named`: what the constraints name on the activity side (.activity_named()):
# those variants keep their own activity whatever they have in common with the
# others.
.expand_one_process <- function(tech, prefix = .variant_prefix_default(),
                                shared = FALSE, named = NULL) {
  if (is.null(.variant_def(tech))) {
    return(list(objects = list(tech), provenance = NULL))
  }
  grid <- .variant_grid(tech)
  if (is.null(grid)) {
    return(list(objects = list(tech), provenance = NULL))
  }
  .variant_validate(tech)
  .variant_check_tokens(tech)

  earliest <- {
    vv <- .variant_levels(tech, "vintage")
    if (length(vv)) sort(vv)[1] else NA_character_
  }

  dc <- .declared_clusters(tech)

  source <- tech
  build <- function(tech) {
  objs <- vector("list", nrow(grid))
  for (i in seq_len(nrow(grid))) {
    vin <- grid$vintage[i]
    clu <- grid$cluster[i]
    v <- tech
    v@name <- .variant_name(tech@name, vin, clu, prefix)

    # Region-scoped clusters: restrict this variant to the regions the cluster
    # exists in, intersected with any restriction already on the technology.
    if (!is.na(clu)) {
      cregs <- .cluster_regions(dc, clu)
      if (!is.null(cregs)) {
        # A class with no `@region` slot has no region scope to intersect with,
        # and `tech@region` would error rather than say so. `trade` is the case:
        # its scope comes from the route endpoints. Generic on purpose -- the
        # branch below is unchanged byte-for-byte for technology and storage,
        # which both declare the slot.
        if (!.hasSlot(tech, "region")) {
          stop('Cluster "', clu, '" of ', class(tech)[1], ' "', tech@name,
               '" is restricted to region(s) ', paste(cregs, collapse = ", "),
               ', but a ', class(tech)[1], ' has no `region` slot, so there is ',
               'nothing for a cluster region to intersect with. Its scope comes ',
               'from ',
               if (methods::is(tech, "trade")) 'the route endpoints' else
                 'the `region` column of its own data slots',
               '. Drop the `region` column from the `cluster` declaration.',
               call. = FALSE)
        }
        base_regs <- as.character(tech@region)
        v@region <- if (length(base_regs) == 0L) cregs else
          intersect(base_regs, cregs)
        if (length(v@region) == 0L) {
          stop('Cluster "', clu, '" of ', class(tech)[1], ' "', tech@name, '" exists in ',
               'region(s) ', paste(cregs, collapse = ", "),
               ', which do not overlap the technology\'s own `region` (',
               paste(base_regs, collapse = ", "), ').')
        }
      }
    }
    # Keep only this variant's own declaration row. Leaving the whole table on
    # every variant would make `.variant_levels()` report all clusters again, so
    # the expanded model would fail `.assert_variants_expanded()`.
    if (!is.null(dc)) {
      cd <- as.data.frame(tech@cluster)
      v@cluster <- if (is.na(clu)) cd[0, , drop = FALSE] else
        cd[!is.na(cd$cluster) & cd$cluster == clu, , drop = FALSE]
      rownames(v@cluster) <- NULL
    }

    for (s in .variant_slots_of(tech)) {
      if (!.hasSlot(tech, s)) next
      # Every variant slot must be a data.frame: `.variant_timeslice()` coerces
      # with as.data.frame() and the assignment below would then fail with
      # "assignment of an object of class data.frame is not valid for @'...'".
      # Loud here rather than cryptic there.
      if (!is.data.frame(slot(tech, s))) {
        stop('Variant slot "', s, '" of ', class(tech)[1], ' "', tech@name,
             '" is a ', class(slot(tech, s))[1], ', not a data.frame. A slot ',
             'listed in `.variant_classes$', class(tech)[1], '$slots` must be a ',
             'table, or its rows cannot be selected per variant.', call. = FALSE)
      }
      src <- slot(tech, s)
      # stock without a vintage belongs to the earliest vintage only (a
      # technology's `stock`, a storage's `inp.stock`/`out.stock`/`stg.stock`):
      # the rows are marked before the selection fills in the vintage
      if (s == "capacity") src <- .mark_orphan_stock(src)
      d <- .variant_timeslice(src, vin, clu)
      d <- .variant_share_scale(d, tech, s, clu)
      if (s == "vintage") d <- .variant_default_window(d, vin)
      if (s == "capacity") {
        d <- .drop_orphan_stock(d, keep = is.na(vin) || identical(vin, earliest))
      }
      slot(v, s) <- d
    }
    objs[[i]] <- v
  }
  objs
  }
  objs <- build(tech)

  prov <- data.frame(
    name = vapply(objs, function(z) z@name, character(1)),
    class = class(tech)[1],
    base = tech@name,
    vintage = grid$vintage,
    cluster = grid$cluster,
    stringsAsFactors = FALSE
  )

  # the object's own word: `misc$shared_activity = FALSE` keeps every variant
  # complete, a character vector names the vintages or clusters that keep
  # their own activity while the others share
  own <- tech@misc$shared_activity
  if (isFALSE(own)) shared <- FALSE
  apart <- .apart_variants(prov, named)
  if (is.character(own)) {
    apart <- c(apart, prov$name[prov$vintage %in% own | prov$cluster %in% own])
  }

  # the variants that can share an activity: the vintages of a cluster, and
  # clusters with each other when nothing selects one by its label
  can <- methods::is(tech, "technology") || .trade_can_share(tech) ||
    .storage_can_share(tech)
  if (can && isTRUE(shared) && nrow(grid) > 1L) {
    cd <- as.data.frame(tech@cluster)
    tied <- nrow(cd) && any(!is.na(unlist(cd[intersect(
      c("cap.share.fx", "act.share.lo", "act.share.up", "act.share.fx"), names(cd))],
      use.names = FALSE)))
    groups <- list()
    if (!tied) {
      across <- methods::is(tech, "technology") && !all(is.na(grid$cluster)) &&
        !.clusters_named(tech@name, named, tech)
      pools <- if (across) list(seq_len(nrow(grid))) else
        lapply(unique(grid$cluster), function(cl) {
          which(if (is.na(cl)) is.na(grid$cluster) else grid$cluster %in% cl)
        })
      for (k in pools) {
        k <- k[!prov$name[k] %in% apart]
        act <- lapply(objs[k], .activity_side, cluster = !across)
        left <- seq_along(k)
        while (length(left) > 1L) {
          w <- vapply(act[left], .activity_weight, numeric(1), ref = act[[left[1]]])
          m <- left[!is.na(w)]
          if (length(m) > 1L) {
            cl <- unique(grid$cluster[k[m]])
            groups[[length(groups) + 1L]] <- list(
              cluster = if (length(cl) == 1L) cl else NA_character_,
              label = if (length(cl) == 1L) cl else
                if (setequal(cl, unique(grid$cluster))) NA_character_ else
                  paste(cl, collapse = ""),
              cells = k[m], weight = w[!is.na(w)])
          }
          left <- setdiff(left, m)
        }
      }
      # a base takes a name no variant or other base holds
      taken <- vapply(objs, function(z) z@name, character(1))
      for (i in rev(seq_along(groups))) {
        nm <- .variant_name(tech@name, NA, groups[[i]]$label, prefix)
        if (nm %in% taken) groups[[i]] <- NULL else taken <- c(taken, nm)
      }
    }
    if (length(groups)) {
      prov$carrier <- NA_character_
      prov$weight <- NA_real_
      prov$role <- "variant"
      bases <- list()
      for (g in groups) {
        nm <- .variant_name(tech@name, NA, g$label, prefix)
        bases[[length(bases) + 1L]] <- .activity_base(objs[[g$cells[1]]], nm)
        objs[g$cells] <- lapply(objs[g$cells], .capacity_side)
        prov$carrier[g$cells] <- nm
        prov$weight[g$cells] <- g$weight
      }
      prov <- rbind(prov, data.frame(
        name = vapply(bases, function(z) z@name, character(1)),
        class = class(tech)[1], base = tech@name, vintage = NA_character_,
        cluster = vapply(groups, function(g) as.character(g$cluster), character(1)),
        carrier = NA_character_, weight = NA_real_, role = "base",
        stringsAsFactors = FALSE))
      objs <- c(objs, bases)
    }
  }
  list(objects = objs, provenance = prov, source = source)
}

# Back-compat wrapper: local scripts and downstream repos call this directly.
.expand_one_tech <- function(tech, prefix = .variant_prefix_default()) {
  .expand_one_process(tech, prefix)
}

# Walk a model's repositories and replace every vintaged/clustered process object
# (any class in `.variant_classes`) with its variants. Non-destructive: the
# caller's model is not modified in place, the returned one is used for the build.
#
# @return list(model = <expanded model>, provenance = <data.frame|NULL>)
# @noRd
expand_variants <- function(mod, prefix = .variant_prefix(mod),
                            verbose = isVerbose()) {
  prefix <- .variant_prefix_merge(prefix)

  regions <- as.character(mod@config@region)
  years   <- tryCatch(.lp_years(mod@config@horizon),
                      error = function(e) integer())
  # Flow bounds (unlike capacity bounds) can vary by timeslice, so the cell grid
  # needs the calendar's slices too.
  slices  <- tryCatch(unique(as.character(
                        mod@config@calendar@timeslice_share$timeslice)),
                      error = function(e) character())
  shares  <- tryCatch(as.data.frame(mod@config@calendar@timeslice_share),
                      error = function(e)
                        data.frame(timeslice = character(), share = numeric()))
  # A transitive closure, so a named parent reaches every descendant in one
  # lookup -- which is what an `afs` group bound sums over.
  ancestry <- tryCatch(as.data.frame(mod@config@calendar@timeslice_ancestry),
                       error = function(e)
                         data.frame(parent = character(), child = character()))

  shared <- isTRUE(getOption("energyRt.shared_activity", TRUE))
  named <- if (shared) .activity_named(mod) else NULL

  # ---- 1. COLLECT ---------------------------------------------------------- #
  # Pure traversal: expand each object but mutate nothing yet. Inserting as we go
  # would hide collisions, because `out[[name]] <- obj` on a named list REPLACES
  # a same-named entry -- so two variants that mangle to one name would silently
  # become one and the duplicate check below could never see it.
  #
  # Every class is collected into the SAME `minted`/`survivor` tables, so the
  # cross-class checks are symmetric: a storage variant colliding with a
  # technology (they share `sets$process`) is caught from either direction.
  expanded <- list()   # repo path -> base name -> expansion result
  minted   <- list()   # rows: name, class, base, repo
  survivor <- list()   # rows: name, class, repo  (everything NOT replaced)

  walk <- function(r, path = "") {
    if (!methods::is(r, "repository")) return(invisible(NULL))
    for (nm in names(r@data)) {
      el <- r@data[[nm]]
      if (methods::is(el, "repository")) {
        walk(el, paste0(path, "/", nm))
        next
      }
      res <- if (is.null(.variant_def(el))) NULL else .expand_one_process(
        el, prefix, shared = shared, named = named)
      if (is.null(res) || is.null(res$provenance)) {
        survivor[[length(survivor) + 1L]] <<- data.frame(
          name = el@name, class = class(el)[1], repo = path,
          stringsAsFactors = FALSE)
      } else {
        expanded[[path]][[nm]] <<- res
        minted[[length(minted) + 1L]] <<- data.frame(
          name = res$provenance$name, class = class(el)[1],
          base = el@name, repo = path, stringsAsFactors = FALSE)
      }
    }
    invisible(NULL)
  }
  for (i in seq_along(mod@data)) walk(mod@data[[i]], names(mod@data)[i])

  minted <- if (length(minted)) bind_rows(minted) else NULL

  # ---- 2. CHECK (before anything is inserted) ------------------------------ #
  if (!is.null(minted)) {
    survivor <- if (length(survivor)) bind_rows(survivor) else
      data.frame(name = character(), class = character(), repo = character())

    # 2a. two variants of the same base
    for (b in unique(minted$base)) {
      nmb <- minted$name[minted$base == b]
      if (anyDuplicated(nmb) > 0L) {
        cls_b <- minted$class[minted$base == b][1]
        stop(cls_b, ' "', b, '" produces the same variant name more than ',
             'once: ', paste(unique(nmb[duplicated(nmb)]), collapse = ", "),
             ". Rename a vintage/cluster label.")
      }
    }
    # 2b. variants of DIFFERENT bases colliding with each other -- possibly from
    #     different classes, since they all share `sets$process`
    if (anyDuplicated(minted$name) > 0L) {
      d <- unique(minted$name[duplicated(minted$name)])
      det <- vapply(d, function(n) {
        i <- minted$name == n
        paste0('"', n, '" from ',
               paste(unique(paste0(minted$class[i], ' "', minted$base[i], '"')),
                     collapse = " and "))
      }, character(1))
      stop("Variant expansion produces the same name from more than one ",
           "process: ", paste(det, collapse = "; "),
           ". Rename a base object, rename a label, or change `variantPrefix`.")
    }
    # 2c. variants colliding with an object that is NOT being replaced. All
    #     process classes share `sets$process`, so a clash with a storage or a
    #     trade is as fatal as one with a technology.
    hit <- merge(minted, survivor, by = "name")
    if (nrow(hit) > 0L) {
      det <- vapply(seq_len(nrow(hit)), function(i) {
        sprintf('"%s" (from %s "%s") collides with an existing %s%s',
                hit$name[i], hit$class.x[i], hit$base[i], hit$class.y[i],
                if (nzchar(hit$repo.y[i])) paste0(' in repository "',
                                                  hit$repo.y[i], '"') else "")
      }, character(1))
      stop("Variant name collision: ", paste(det, collapse = "; "),
           ". Rename the base object, rename the vintage/cluster label, or ",
           "change `variantPrefix`.")
    }
    # 2d. validity as a set member
    bad <- unique(minted$name[!vapply(minted$name, check_name, logical(1))])
    if (length(bad) > 0L) {
      stop("Variant name(s) are not valid set members: ",
           paste(bad, collapse = ", "), ".")
    }
  }

  # ---- 3. INSERT ----------------------------------------------------------- #
  prov <- list()
  cns  <- list()
  insert <- function(r, path = "") {
    if (!methods::is(r, "repository")) return(r)
    out <- list()
    for (nm in names(r@data)) {
      el <- r@data[[nm]]
      if (methods::is(el, "repository")) {
        out[[nm]] <- insert(el, paste0(path, "/", nm))
      } else if (!is.null(expanded[[path]][[nm]])) {
        res <- expanded[[path]][[nm]]
        for (v in res$objects) out[[v@name]] <- v
        prov[[length(prov) + 1L]] <<- res$provenance
        # the bounds are read from the object as the expansion left it, and
        # sum over the variants that hold capacity, not over a base
        el <- res$source
        if ("role" %in% names(res$provenance)) {
          res$provenance <- res$provenance[res$provenance$role != "base", , drop = FALSE]
        }
        gb <- .variant_group_constraints(el, res$provenance, regions, years)
        if (length(gb)) cns[[length(cns) + 1L]] <<- gb
        fb <- .variant_flow_group_constraints(el, res$provenance, regions,
                                              years, slices)
        if (length(fb)) cns[[length(cns) + 1L]] <<- fb
        ab <- .variant_af_group_constraints(el, res$provenance, regions, years,
                                            slices, shares, ancestry)
        if (length(ab)) cns[[length(cns) + 1L]] <<- ab
        sb <- .variant_share_constraints(el, res$provenance, regions, years)
        if (length(sb)) cns[[length(cns) + 1L]] <<- sb
        asb <- .variant_act_share_constraints(el, res$provenance, regions,
                                              years)
        if (length(asb)) cns[[length(cns) + 1L]] <<- asb
      } else {
        out[[nm]] <- el
      }
    }
    r@data <- out
    r
  }
  for (i in seq_along(mod@data)) {
    mod@data[[i]] <- insert(mod@data[[i]], names(mod@data)[i])
  }

  # group-aggregate bounds become ordinary custom constraints on the model
  cns <- unlist(cns, recursive = FALSE, use.names = TRUE)
  if (length(cns)) {
    # Two objects whose names collapse under sanitisation mint the same
    # constraint name; `add(overwrite = TRUE)` below would silently drop one.
    # They may be of different classes, since the constraint namespace is shared.
    if (anyDuplicated(names(cns)) > 0L) {
      d <- unique(names(cns)[duplicated(names(cns))])
      src <- vapply(d, function(n) {
        srcs <- vapply(cns[names(cns) == n], function(k) {
          tt <- k@misc$.variant_source
          cc <- k@misc$.variant_class
          if (is.null(tt)) NA_character_ else
            paste0(if (is.null(cc)) "" else paste0(cc, " "), '"', tt, '"')
        }, character(1))
        paste0('"', n, '" from ', paste(unique(srcs), collapse = " and "))
      }, character(1))
      stop("Group-aggregate bound constraints collide on name: ",
           paste(src, collapse = "; "),
           ". The object names reduce to the same token; rename one.")
    }
    mod <- add(mod, cns, overwrite = TRUE)
    if (verbose) {
      # Names are mangled tokens and there can be hundreds of them (455 on a
      # 41-node tranched network), so report the families and leave the objects
      # to `getObject(scen, class = "constraint")`, which carries a readable
      # `desc` and `misc$.variant_source` for each.
      n_share <- sum(startsWith(names(cns), .VARIANT_SHARE_PREFIX))
      n_group <- length(cns) - n_share
      .say("Added ", length(cns), " generated constraint(s): ",
              n_group, " group bound(s), ", n_share, " capacity-share tie(s).")
    }
  }

  prov <- if (length(prov)) bind_rows(prov) else NULL
  if (!is.null(prov) && verbose) {
    n_base <- length(unique(paste(prov$class, prov$base)))
    # below the count, one line per process and three lines at most: all of
    # them at level 2
    base <- as.character(prov$base)
    by <- split(as.character(prov$name), factor(base, levels = unique(base)))
    all <- isVerbose(2L) || length(by) <= 3L
    show <- if (all) by else by[seq_len(2L)]
    .say_act("Expanding variants", n_base, " process",
             if (n_base == 1L) "" else "es", " into ", nrow(prov),
             if (!all) paste0(" (", .brief_list(names(by)), ")"))
    # level 1: a process takes one line, shortened until it fits the console
    width <- max(40L, getOption("width", 80L)) - 1L
    for (b in names(show)) {
      if (isVerbose(2L)) {
        .say("  ", b, " into ", paste(show[[b]], collapse = ", "))
        next
      }
      line <- paste0("  ", b, " into ", .brief_list(show[[b]], n = 2L))
      if (nchar(line) > width) {
        line <- paste0("  ", b, " into ", .brief_list(show[[b]], n = 1L))
      }
      if (nchar(line) > width) line <- paste0(substr(line, 1L, width - 3L), "...")
      .say(line)
    }
    if (!all) .say("  ... ", length(by) - 2L, " more; verbose = 2 lists all")
  }
  list(model = mod, provenance = prov)
}

# Back-compat wrapper for the technology-only name.
# @noRd
expand_tech_variants <- function(mod, prefix = .variant_prefix(mod),
                                verbose = isVerbose()) {
  expand_variants(mod, prefix, verbose = verbose)
}

# -------------------------------------------------------------------------- #
# reporting
# -------------------------------------------------------------------------- #

#' Process variants of a solved (or interpolated) scenario
#'
#' @description
#' Lists the vintage/cluster variants a scenario was built from, i.e. the
#' provenance table `scenario@modInp@sets$variant`: which base object each
#' variant came from, of which class, and which `(vintage, cluster)` cell it
#' represents.
#'
#' Variant names are an implementation detail of the solver-facing sets; use this
#' table (or `getData(..., variants = TRUE)`) to analyse results by vintage or
#' cluster rather than parsing the names.
#'
#' A `model` is accepted as well, which answers the same question *before*
#' interpolating: the names a constraint, levy or report will have to refer to.
#' The expansion runs on a throwaway copy, so the model passed in is unchanged.
#'
#' @param object a `scenario` object, or a `model` to expand on the fly.
#' @param class optional character, keep only variants of these process classes
#'   (e.g. `"technology"`, `"storage"`).
#' @param base_process logical; `TRUE` also lists the processes that carry the
#'   activity shared by a group of variants, with the columns `carrier` (the
#'   process a variant shares its activity through), `weight` (the variant's
#'   weight in that process's capacity) and `role` (`"variant"` or `"base"`).
#'
#' @return A data.frame with columns `name`, `class`, `base`, `vintage`,
#'   `cluster`, or `NULL` when the model has no variants.
#' @family technology process
#' @export
#' @examples
#' topia_elc <- topia$modules$electricity
#' mod <- newModel("TOPIA", data = topia_elc$repo,
#'                 calendar = topia$modules$calendars$d365_h24_1dps,
#'                 region = topia_elc$regions,
#'                 horizon = topia$modules$horizons$BY2025_50_by10,
#'                 discount = 0.05)
#' mod <- setGeoscale(mod, topia_elc$geoscale)
#'
#' # the shipped model is already varied: wind is split into site grades and
#' # several processes carry vintages. This is the roster of names the
#' # solver-facing sets will carry.
#' getVariants(mod)
#' getVariants(mod, class = "technology")
#'
#' # a process gains variants from its own @cluster / @vintage tables
#' getObject(topia_elc$repo, name = "EWIN", drop = TRUE)@cluster
getVariants <- function(object, class = NULL, base_process = FALSE) {
  tv <- if (methods::is(object, "model")) {
    # the same provenance the interpolation would record, from the model's own
    # `variantPrefix`; the expanded copy is discarded
    expand_variants(object, prefix = .variant_prefix(object),
                    verbose = FALSE)$provenance
  } else {
    tryCatch(object@modInp@sets$variant, error = function(e) NULL)
  }
  if (is.null(tv) || NROW(tv) == 0) return(NULL)
  tv <- as.data.frame(tv)
  if (isTRUE(base_process) && !"role" %in% names(tv)) {
    tv$carrier <- NA_character_
    tv$weight <- NA_real_
    tv$role <- "variant"
  }
  if (!isTRUE(base_process)) {
    # the processes that carry a shared activity are not variants themselves
    if ("role" %in% names(tv)) tv <- tv[!tv$role %in% "base", , drop = FALSE]
    tv <- tv[, intersect(c("name", "class", "base", "vintage", "cluster"), names(tv)),
             drop = FALSE]
    if (nrow(tv) == 0L) return(NULL)
    rownames(tv) <- NULL
  }
  if (!is.null(class)) {
    tv <- tv[tv$class %in% class, , drop = FALSE]
    if (nrow(tv) == 0L) return(NULL)
    rownames(tv) <- NULL
  }
  tv
}

# The variant table of a scenario, or NULL: `getVariants()` with the processes
# that carry a shared activity.
.scen_variants <- function(scen) {
  tv <- tryCatch(scen@modInp@sets$variant, error = function(e) NULL)
  if (is.null(tv) || NROW(tv) == 0) NULL else as.data.frame(tv)
}

# `names` with the variants of each that is the base of some.
.variant_names <- function(names, prov) {
  if (is.null(prov)) return(names)
  unique(unlist(lapply(as.character(names), function(nm)
    c(nm, as.character(prov$name[prov$base %in% nm]))), use.names = FALSE))
}

#' Summarise a result variable across technology variants
#'
#' @description
#' Aggregates a solved variable over the variants of each base technology and
#' reports the spread across them: total, mean, standard deviation, min and max,
#' plus the number of variants contributing. This is the "analyse by cluster and
#' vintage" view -- e.g. the spread of capacity factors across wind resource
#' clusters, or of capacity across vintages.
#'
#' @param object a solved `scenario`.
#' @param name character, name of the variable or parameter (e.g. `"vTechCap"`).
#' @param by character vector, variant dimensions to keep as grouping columns:
#'   any of `"vintage"` and `"cluster"`. Empty (default) summarises across all
#'   variants of a base technology.
#' @param weight optional character, name of a variable to use as weights for
#'   the mean (e.g. `"vTechCap"` to capacity-weight a per-unit quantity). When
#'   `NULL` the mean is unweighted.
#' @param ... further filters passed to [getData()] (e.g. `year = 2050`).
#'
#' @return A data.frame with the grouping columns plus `n`, `total`, `mean`,
#'   `sd`, `min` and `max`.
#' @family technology process
#' @export
#' @examples
#' \dontrun{
#' open_project(tempdir())
#'
#' topia_elc <- topia$modules$electricity
#' mod <- newModel("TOPIA", data = topia_elc$repo,
#'                 calendar = topia$modules$calendars$d365_h24_1dps,
#'                 region = topia_elc$regions,
#'                 horizon = topia$modules$horizons$BY2025_50_by10,
#'                 discount = 0.05)
#' mod <- setGeoscale(mod, topia_elc$geoscale)
#'
#' # wind is already split into site grades, so solve and read the result BY
#' # GRADE rather than by variant name
#' scen <- solve_model(mod, name = "SITES", solver = solver_options$glpk)
#'
#' variantSummary(scen, "vTechCap", by = "cluster")
#' variantSummary(scen, "vTechOut", by = c("cluster", "region"))
#' }
variantSummary <- function(object, name, by = character(), weight = NULL, ...) {
  by <- intersect(by, c("vintage", "cluster"))
  d <- getData(object, name = name, merge = TRUE, variants = TRUE, ...)
  if (NROW(d) == 0) {
    stop("No data for '", name, "' in scenario '", object@name, "'.")
  }
  if (!"base" %in% names(d)) {
    stop("Scenario '", object@name, "' has no process variants.")
  }
  d <- d |> filter(!is.na(.data$base))
  if (nrow(d) == 0) {
    stop("Variable '", name, "' carries no variant processes.")
  }
  # the id column is `tech` / `stg` / `trade`, or `process` when renamed
  idcol <- intersect(c("tech", "stg", "trade", "sup", "expp", "imp",
                       "process"), names(d))[1]
  if (!is.null(weight)) {
    w <- getData(object, name = weight, merge = TRUE, variants = TRUE, ...)
    keys <- intersect(names(d), names(w))
    keys <- setdiff(keys, c("value", "name", "scenario"))
    w <- w |> select(all_of(c(keys, "value"))) |> rename(.w = "value")
    d <- d |> left_join(w, by = keys)
  } else {
    d$.w <- 1
  }
  grp <- c("base", by, intersect(c("region", "year"), names(d)))
  d |>
    group_by(across(all_of(grp))) |>
    summarise(
      n     = dplyr::n_distinct(.data[[idcol]]),
      total = sum(.data$value, na.rm = TRUE),
      mean  = if (all(is.na(.data$.w)) || sum(.data$.w, na.rm = TRUE) == 0) {
        mean(.data$value, na.rm = TRUE)
      } else {
        stats::weighted.mean(.data$value, .data$.w, na.rm = TRUE)
      },
      sd    = stats::sd(.data$value, na.rm = TRUE),
      min   = min(.data$value, na.rm = TRUE),
      max   = max(.data$value, na.rm = TRUE),
      .groups = "drop"
    ) |>
    as.data.frame()
}

# The process classes are unioned into a single `sets$process`, so a name used
# twice there silently merges two different processes into one solver entity.
# Nothing else in the pipeline notices, so check the assembled namespace once.
#
# Scope note: `comm`, `group` and `weather` are DELIBERATELY excluded. They are
# separate sets, and a model may legitimately use one string for both a commodity
# and a technology; widening this check would break working models for no gain.
# @noRd
.check_process_names <- function(sets) {
  cls <- c(sup = "supply", dem = "demand", tech = "technology", stg = "storage",
           expp = "export", imp = "import", trade = "trade")
  cls <- cls[names(cls) %in% names(sets)]
  if (length(cls) == 0L) return(invisible(TRUE))

  nm  <- unlist(lapply(names(cls), function(s) as.character(sets[[s]])),
                use.names = FALSE)
  cl  <- rep(unname(cls), vapply(names(cls), function(s) length(sets[[s]]),
                                 integer(1)))
  if (length(nm) == 0L) return(invisible(TRUE))

  dup <- unique(nm[duplicated(nm)])
  if (length(dup) == 0L) return(invisible(TRUE))

  within  <- character()
  between <- character()
  for (d in dup) {
    k <- cl[nm == d]
    if (length(unique(k)) == 1L) {
      within <- c(within, sprintf('"%s" (%s, x%d)', d, unique(k), length(k)))
    } else {
      between <- c(between, sprintf('"%s" (%s)', d,
                                    paste(sort(unique(k)), collapse = ", ")))
    }
  }
  msg <- character()
  if (length(within) > 0L) {
    msg <- c(msg, paste0("Duplicated process name(s) within one class: ",
                         paste(within, collapse = "; "),
                         ". Object names must be unique within a class."))
  }
  if (length(between) > 0L) {
    msg <- c(msg, paste0("Process name(s) used by more than one process class: ",
                         paste(between, collapse = "; "),
                         ". supply/demand/technology/storage/export/import/trade ",
                         "share the single `process` set, so a duplicate ",
                         "silently merges two processes into one solver entity."))
  }
  stop(paste(msg, collapse = " "))
}

# Guard: nothing carrying more than one distinct (vintage, cluster) cell may
# reach `ob2mi`, because `make_data_param()` silently ignores unknown slot
# columns -- an unexpanded object would produce quietly wrong data rather than
# an error. Covers every class in `.variant_classes`.
# @noRd
.assert_variants_expanded <- function(mod) {
  for (cls in names(.variant_classes)) {
    objs <- try(getObjects(mod, cls), silent = TRUE)
    if (inherits(objs, "try-error") || length(objs) == 0L) next
    for (t in objs) {
      n_v <- length(.variant_levels(t, "vintage"))
      n_c <- length(.variant_levels(t, "cluster"))
      if (n_v > 1L || n_c > 1L) {
        stop(cls, ' "', t@name, '" still carries ', n_v, " vintage(s) and ",
             n_c, " cluster(s) at interpolation time -- variant expansion did ",
             "not run. This would silently drop the vintage/cluster distinction.")
      }
      # the lifespan columns must resolve to one value per
      # (vintage, region, cluster) key before parameters are packed;
      # `.lifespan_resolve()` errors on conflicting duplicate keys
      if (.hasSlot(t, "vintage")) {
        for (cc in .vintage_val_cols) .lifespan_resolve(t, cc)
      }
    }
  }
  invisible(TRUE)
}
