# =============================================================================#
# carry.R — sequential-solving primitives: the solution ledger and its
# application to a model (Part 2: recursive/sequential solving).
#
# The seam has two halves:
#   solution_ledger(scen, years)   WHAT was decided — pure extraction of the
#                                  capacity/retirement/budget outcomes of the
#                                  decided milestone years of a solved
#                                  scenario, with the solving horizon's period
#                                  lengths and each process's lifetime frozen
#                                  in (windows may differ in interval shape).
#   apply_ledger(mod, ...)   HOW it enters the next problem — a model
#                                  COPY whose objects carry the decided past
#                                  as dense exogenous `stock` schedules (the
#                                  recursive stock balance and its Surv/New
#                                  split are re-derived by the normal
#                                  interpolation pipeline), with cumulative
#                                  budgets debited.
#
# Every application starts from the PRISTINE model and applies the FULL
# ledger, so double-counting is structurally impossible. Capacity carried
# forward mirrors eqTechCap exactly: a vintage built at yp with per-year rate
# r stands at plen(yp)*r while y - yp < olife (or forever when olife is
# infinite), minus its recorded retirements. Endogenous retirements of
# CARRIED stock in later steps are attributed to the carried pool
# oldest-vintage-first (FIFO); the user-stock share follows from the factual
# terminal stock. Carried capacity enters later steps as `stock`, which pays
# no EAC — sunk investment, by design (see solve_recursive()).
# =============================================================================#

# family spec: how each process class maps to variables, lifetime, and the
# stock column(s) of its @capacity slot.
#
# `totalcap` and `bound_prefix` serve the TARGET layer (apply_targets()) rather
# than the carry: `totalcap` is the solved standing-capacity variable a target
# is read from, and `bound_prefix` builds the bound column it is written to
# (`""` -> `cap.lo`; `"out."` -> `out.cap.lo`).
.carry_families <- function() {
  list(
    tech = list(
      class = "technology", proc = "tech",
      newcap = "vTechNewCap", retnew = "vTechRetiredNewCap",
      stockcap = "vTechStockCap", retstock = "vTechRetiredStock",
      totalcap = "vTechCap", bound_prefix = "",
      olife = "pTechOlife", olife_inf = "mTechOlifeInf",
      stock_col = "stock", has_region = TRUE
    ),
    stg_out = list(
      class = "storage", proc = "stg",
      newcap = "vStorageOutNewCap", retnew = "vStorageOutRetiredNewCap",
      stockcap = "vStorageOutStockCap", retstock = "vStorageOutRetiredStock",
      totalcap = "vStorageOutCap", bound_prefix = "out.",
      olife = "pStorageOlife", olife_inf = "mStorageOlifeInf",
      stock_col = "out.stock", has_region = TRUE
    ),
    stg_inp = list(
      class = "storage", proc = "stg",
      newcap = "vStorageInpNewCap", retnew = "vStorageInpRetiredNewCap",
      stockcap = "vStorageInpStockCap", retstock = "vStorageInpRetiredStock",
      totalcap = "vStorageInpCap", bound_prefix = "inp.",
      olife = "pStorageOlife", olife_inf = "mStorageOlifeInf",
      stock_col = "inp.stock", has_region = TRUE
    ),
    stg_stg = list(
      class = "storage", proc = "stg",
      newcap = "vStorageStgNewCap", retnew = "vStorageStgRetiredNewCap",
      stockcap = "vStorageStgStockCap", retstock = "vStorageStgRetiredStock",
      totalcap = "vStorageStgCap", bound_prefix = "stg.",
      olife = "pStorageOlife", olife_inf = "mStorageOlifeInf",
      stock_col = "stg.stock", has_region = TRUE
    ),
    trade = list(
      class = "trade", proc = "trade",
      newcap = "vTradeNewCap", retnew = "vTradeRetiredNewCap",
      stockcap = "vTradeStockCap", retstock = "vTradeRetiredStock",
      totalcap = "vTradeCap", bound_prefix = "",
      olife = "pTradeOlife", olife_inf = "mTradeOlifeInf",
      stock_col = "stock", has_region = FALSE
    )
  )
}

.ledger_empty_tab <- function() {
  tibble(family = character(0), proc = character(0), region = character(0),
         vintage = integer(0), cap = numeric(0), olife = numeric(0))
}

.ledger_new <- function() {
  structure(list(
    newcap = .ledger_empty_tab(),
    retnew = tibble(family = character(0), proc = character(0),
                    region = character(0), vintage = integer(0),
                    ret_year = integer(0), amount = numeric(0)),
    retstock = tibble(family = character(0), proc = character(0),
                      region = character(0), amount = numeric(0)),
    terminal = tibble(family = character(0), proc = character(0),
                      region = character(0), y_last = integer(0),
                      value = numeric(0)),
    sup_use = tibble(sup = character(0), comm = character(0),
                     region = character(0), consumed = numeric(0)),
    provenance = NULL,
    steps = tibble(y_first = integer(0), y_last = integer(0))
  ), class = "carry_ledger")
}

# variable data as a data.frame, NULL when absent or empty. A name the scenario
# does not hold is absent; a name it holds and cannot read is an error, or a
# failed read would pass for "nothing was built".
.ledger_var <- function(scen, name) {
  d <- tryCatch(.quiet(getData(scen, name, merge = TRUE, process = FALSE)),
                error = function(e) e)
  if (inherits(d, "error")) {
    held <- tryCatch(c(names(scen@modOut@variables),
                       names(scen@modInp@parameters)),
                     error = function(e) character())
    if (!name %in% held) return(NULL)
    stop("carry ledger: cannot read `", name, "` of scenario '", scen@name,
         "': ", conditionMessage(d), call. = FALSE)
  }
  if (is.null(d) || !is.data.frame(d) || nrow(d) == 0) return(NULL)
  d
}

# per-milestone period length of the SOLVING horizon
.ledger_plen <- function(scen) {
  iv <- scen@settings@horizon@intervals
  stats::setNames(as.numeric(iv$end - iv$start + 1L), as.character(iv$mid))
}

# olife per (proc, region): finite values from the parameter, Inf where the
# OlifeInf map names the process
.ledger_olife <- function(scen, fam) {
  ol <- .ledger_var(scen, fam$olife)
  inf <- .ledger_var(scen, fam$olife_inf)
  list(
    finite = ol,
    inf = inf
  )
}

.olife_of <- function(ol, fam, proc, region) {
  if (!is.null(ol$inf) && nrow(ol$inf)) {
    ii <- ol$inf[[fam$proc]] == proc
    if (fam$has_region && "region" %in% names(ol$inf)) {
      ii <- ii & (as.character(ol$inf$region) == region)
    }
    if (any(ii, na.rm = TRUE)) return(Inf)
  }
  if (is.null(ol$finite) || !nrow(ol$finite)) return(Inf)
  ii <- as.character(ol$finite[[fam$proc]]) == proc
  if (fam$has_region && "region" %in% names(ol$finite)) {
    ii <- ii & (as.character(ol$finite$region) == region)
  }
  v <- ol$finite$value[ii]
  if (length(v) == 0 || is.na(v[1])) Inf else as.numeric(v[1])
}

#' Extract the carry-forward ledger from a solved scenario
#'
#' @description
#' The extraction half of the sequential-solving seam: reads WHAT a solved
#' scenario decided in its (decided) milestone years — new capacity by
#' vintage (with the solving horizon's period length and the process
#' lifetime frozen in), retirements of that capacity, endogenous stock
#' retirements, the terminal exogenous-stock level, and cumulative supply
#' use — into a `carry_ledger`. Pure read: nothing is modified. Ledgers of
#' consecutive steps accumulate; [apply_ledger()] turns the
#' accumulated ledger into the next step's model.
#'
#' @param object a solved scenario.
#' @param years integer, the DECIDED milestone years to extract (default:
#'   all milestones of the scenario's horizon). With look-ahead windows,
#'   restrict to the decided years so look-ahead decisions are discarded.
#' @param ledger an existing `carry_ledger` to append to (default: empty).
#'
#' @return a `carry_ledger` object.
#' @seealso [apply_ledger()], [solve_recursive()]
#' @export
#' @examples
#' \dontrun{
#' open_project(tempdir())
#'
#' topia_elc <- topia$modules$electricity
#' mod  <- newModel("TOPIA", data = topia_elc$repo,
#'                  calendar = topia$modules$calendars$d365_h24_1dps,
#'                  region = topia_elc$regions,
#'                  horizon = topia$modules$horizons$BY2025_50_by10,
#'                  discount = 0.05)
#' mod <- setGeoscale(mod, topia_elc$geoscale)
#' scen <- solve_model(mod, name = "REF", solver = solver_options$glpk)
#'
#' # what the step decided, as the input to the next one
#' led <- solution_ledger(scen)
#' names(led)
#'
#' # the accumulated ledger is what `solve_recursive()` writes into the next
#' # step's model
#' led$steps
#' }
solution_ledger <- function(object, years = NULL, ledger = NULL) {
  stopifnot(is(object, "scenario"))
  if (!isTRUE(object@status$optimal)) {
    stop("solution_ledger() needs a solved scenario ('",
         object@name, "' is not solved to optimal).")
  }
  L <- ledger %||% .ledger_new()
  stopifnot(inherits(L, "carry_ledger"))
  mids <- .lp_years(object@settings@horizon)
  years <- as.integer(years %||% mids)
  years <- intersect(years, mids)
  if (length(years) == 0) stop("No decided years to extract")
  plen <- .ledger_plen(object)
  y_last <- max(years)

  for (fk in names(.carry_families())) {
    fam <- .carry_families()[[fk]]
    ol <- .ledger_olife(object, fam)
    reg_of <- function(d) {
      if (fam$has_region && "region" %in% names(d)) {
        as.character(d$region)
      } else {
        rep(NA_character_, nrow(d))
      }
    }

    nc <- .ledger_var(object, fam$newcap)
    if (!is.null(nc)) {
      nc <- nc[nc$year %in% years & nc$value > 0, , drop = FALSE]
      if (nrow(nc)) {
        rr <- reg_of(nc)
        L$newcap <- bind_rows(L$newcap, tibble(
          family = fk,
          proc = as.character(nc[[fam$proc]]),
          region = rr,
          vintage = as.integer(nc$year),
          cap = nc$value * plen[as.character(nc$year)],
          olife = mapply(function(p, r) .olife_of(ol, fam, p, r),
                         as.character(nc[[fam$proc]]), rr)
        ))
      }
    }

    rn <- .ledger_var(object, fam$retnew)
    if (!is.null(rn)) {
      # (proc[, region], year = vintage, yearp = retirement year)
      rn <- rn[rn$year %in% years & rn$value > 0, , drop = FALSE]
      if (nrow(rn)) {
        L$retnew <- bind_rows(L$retnew, tibble(
          family = fk,
          proc = as.character(rn[[fam$proc]]),
          region = reg_of(rn),
          vintage = as.integer(rn$year),
          ret_year = as.integer(rn$yearp),
          amount = rn$value * plen[as.character(rn$yearp)]
        ))
      }
    }

    rs <- .ledger_var(object, fam$retstock)
    if (!is.null(rs)) {
      rs <- rs[rs$year %in% years & rs$value > 0, , drop = FALSE]
      if (nrow(rs)) {
        rs$.amount <- rs$value * plen[as.character(rs$year)]
        L$retstock <- bind_rows(L$retstock, tibble(
          family = fk,
          proc = as.character(rs[[fam$proc]]),
          region = reg_of(rs),
          amount = rs$.amount
        ))
      }
    }

    ts <- .ledger_var(object, fam$stockcap)
    if (!is.null(ts)) {
      ts <- ts[ts$year == y_last, , drop = FALSE]
      if (nrow(ts)) {
        keep <- tibble(
          family = fk,
          proc = as.character(ts[[fam$proc]]),
          region = reg_of(ts),
          y_last = y_last,
          value = ts$value
        )
        # the LATEST terminal supersedes earlier ones for the same key
        L$terminal <- bind_rows(
          anti_join(L$terminal, keep, by = c("family", "proc", "region")),
          keep
        )
      }
    }
  }

  so <- .ledger_var(object, "vSupOut")
  if (!is.null(so)) {
    so <- so[so$year %in% years, , drop = FALSE]
    if (nrow(so)) {
      so$.consumed <- so$value * plen[as.character(so$year)]
      grp <- intersect(c("sup", "comm", "region"), names(so))
      add <- so |>
        group_by(across(all_of(grp))) |>
        summarise(consumed = sum(.data$.consumed), .groups = "drop") |>
        mutate(across(all_of(grp), as.character))
      for (m in setdiff(c("sup", "comm", "region"), grp)) {
        add[[m]] <- NA_character_
      }
      L$sup_use <- bind_rows(L$sup_use, add)
    }
  }

  prov <- object@modInp@sets$variant
  if (!is.null(prov) && is.data.frame(prov) && nrow(prov)) {
    L$provenance <- unique(bind_rows(L$provenance, as_tibble(prov)))
  }
  L$steps <- bind_rows(L$steps,
                       tibble(y_first = min(years), y_last = y_last))
  L
}

#' @method print carry_ledger
#' @export
print.carry_ledger <- function(x, ...) {
  cat("carry_ledger: ", nrow(x$steps), " step(s)",
      if (nrow(x$steps)) paste0(" (", min(x$steps$y_first), "-",
                                max(x$steps$y_last), ")"),
      "\n", sep = "")
  cat("  new-capacity vintages: ", nrow(x$newcap),
      " | retirements: ", nrow(x$retnew),
      " | stock retirements: ", nrow(x$retstock), "\n", sep = "")
  cat("  terminal stock keys: ", nrow(x$terminal),
      " | supply-use keys: ", nrow(x$sup_use), "\n", sep = "")
  invisible(x)
}

# standing carried capacity of one (family, proc, region) at year y:
# eqTechCap's vintage arithmetic, minus recorded new-cap retirements, minus
# the FIFO share of endogenous stock retirements
.carried_at <- function(L, fk, proc, region, y) {
  vv <- L$newcap[L$newcap$family == fk & L$newcap$proc == proc &
                   (L$newcap$region %in% region |
                      (is.na(L$newcap$region) & is.na(region))), ,
                 drop = FALSE]
  if (nrow(vv) == 0) return(0)
  vv <- vv[order(vv$vintage), , drop = FALSE]
  rn <- L$retnew[L$retnew$family == fk & L$retnew$proc == proc &
                   (L$retnew$region %in% region |
                      (is.na(L$retnew$region) & is.na(region))), ,
                 drop = FALSE]
  fifo <- sum(L$retstock$amount[
    L$retstock$family == fk & L$retstock$proc == proc &
      (L$retstock$region %in% region |
         (is.na(L$retstock$region) & is.na(region)))])
  total <- 0
  for (i in seq_len(nrow(vv))) {
    alive <- is.infinite(vv$olife[i]) || (y - vv$vintage[i] < vv$olife[i])
    if (!alive) next
    ret_i <- sum(rn$amount[rn$vintage == vv$vintage[i] & rn$ret_year <= y])
    net <- max(0, vv$cap[i] - ret_i)
    # FIFO: endogenous stock retirements consume the oldest carried vintages
    eat <- min(net, fifo)
    fifo <- fifo - eat
    total <- total + (net - eat)
  }
  total
}

# evaluate the user's declared stock schedule at `years`: linear between
# declared years; before the first declared year hold it; after the last one
# 0 for technologies (interpolation `.inter.`, falls to the 0 default) and
# held for storage/trade (`back.inter.forth`)
.user_stock_eval <- function(schedule, years, hold_end) {
  if (is.null(schedule) || nrow(schedule) == 0) {
    return(stats::setNames(rep(0, length(years)), years))
  }
  s <- schedule[order(schedule$year), , drop = FALSE]
  if (nrow(s) == 1) {
    # a single declared year: approx() needs two points; rule = 2 semantics
    # degenerate to a flat hold at the declared value
    out <- rep(s$value[1], length(years))
  } else {
    out <- stats::approx(s$year, s$value, xout = years,
                         method = "linear", rule = 2)$y
  }
  if (!hold_end) out[years > max(s$year)] <- 0
  stats::setNames(out, years)
}

# roll the user-stock share forward from an anchor level, using the RATIOS of
# the declared schedule between consecutive grid years (the .stock_path_one
# split: commissioning stream + survival share)
.user_stock_roll <- function(anchor, y_anchor, schedule, mids, hold_end) {
  grid <- c(y_anchor, mids)
  sched <- .user_stock_eval(schedule, grid, hold_end)
  out <- numeric(length(mids))
  lev <- anchor
  prev <- sched[[1]]
  for (i in seq_along(mids)) {
    cur <- sched[[i + 1]]
    new_i <- max(0, cur - prev)
    surv_i <- if (prev <= 0) 1 else max(0, (cur - new_i) / prev)
    lev <- surv_i * lev + new_i
    out[i] <- lev
    prev <- cur
  }
  stats::setNames(out, mids)
}

#' Apply a carry ledger to a model
#'
#' @description
#' The application half of the sequential-solving seam: returns a COPY of
#' the (pristine) model whose technology / storage / trade objects carry the
#' ledger's decided past as dense exogenous `stock` schedules over the
#' target horizon's milestones, and whose supply objects have their
#' cumulative reserves debited by past use. Carried capacity stands while
#' `year - vintage < olife` (mirroring the model's own capacity equation)
#' and enters as `stock` — investment-cost-free, i.e. sunk.
#'
#' @param mod the pristine model (never a previously-applied copy: each
#'   application applies the FULL ledger from scratch).
#' @param ledger a `carry_ledger` from [solution_ledger()].
#' @param horizon the horizon of the NEXT step (its milestone `mid` years
#'   receive the dense stock rows).
#' @param carry character, what to carry: `"capacity"` (with its
#'   retirements) and/or `"budgets"` (supply reserves debited).
#' @param tolerance numeric, carried values below it are written as zero.
#' @param verbose logical.
#'
#' @return a model object.
#' @seealso [solution_ledger()], [solve_recursive()]
#' @keywords internal
apply_ledger <- function(mod, ledger, horizon,
                               carry = c("capacity", "budgets"),
                               tolerance = 1e-6, verbose = isVerbose(2)) {
  stopifnot(is(mod, "model"), inherits(ledger, "carry_ledger"),
            is(horizon, "horizon"))
  mids <- .lp_years(horizon)
  carry <- match.arg(carry, c("capacity", "retirements", "budgets"),
                     several.ok = TRUE)
  if ("retirements" %in% carry && !("capacity" %in% carry)) {
    warning("carry = \"retirements\" without \"capacity\" has no effect: ",
            "retirements are consumed inside the capacity carry.",
            call. = FALSE)
  }

  if ("capacity" %in% carry) {
    keys <- unique(bind_rows(
      ledger$newcap[, c("family", "proc", "region")],
      ledger$terminal[, c("family", "proc", "region")]
    ))
    for (i in seq_len(nrow(keys))) {
      fk <- keys$family[i]
      fam <- .carry_families()[[fk]]
      proc <- keys$proc[i]
      region <- keys$region[i]

      # solved (possibly variant-expanded) name -> base object + selectors
      base <- proc
      sel <- list()
      pv <- ledger$provenance
      if (!is.null(pv) && proc %in% pv$name) {
        pr <- pv[pv$name == proc, , drop = FALSE][1, ]
        base <- pr$base
        if (!is.na(pr$vintage %||% NA)) sel$vintage <- pr$vintage
        if (!is.na(pr$cluster %||% NA)) sel$cluster <- pr$cluster
      }
      hit <- .model_find_object(mod, base, fam$class)
      if (is.null(hit)) {
        warning("Ledger names ", fam$class, " '", base,
                "' which the model does not contain; skipped.",
                call. = FALSE)
        next
      }
      obj <- hit$obj

      # user-declared schedule for this key (NA selector rows apply too)
      cap <- obj@capacity
      sched <- NULL
      if (is.data.frame(cap) && nrow(cap) &&
          fam$stock_col %in% names(cap)) {
        rows <- rep(TRUE, nrow(cap))
        if (fam$has_region && "region" %in% names(cap)) {
          rows <- rows & (is.na(cap$region) | cap$region %in% region)
        }
        for (s in names(sel)) {
          if (s %in% names(cap)) {
            rows <- rows & (is.na(cap[[s]]) | cap[[s]] %in% sel[[s]])
          }
        }
        rows <- rows & !is.na(cap[[fam$stock_col]]) & !is.na(cap$year)
        if (any(rows)) {
          sched <- data.frame(year = as.integer(cap$year[rows]),
                              value = as.numeric(cap[[fam$stock_col]][rows]))
        }
      }
      hold_end <- fam$class %in% c("storage", "trade")

      term <- ledger$terminal[
        ledger$terminal$family == fk & ledger$terminal$proc == proc &
          (ledger$terminal$region %in% region |
             (is.na(ledger$terminal$region) & is.na(region))), ,
        drop = FALSE]
      y_anchor <- if (nrow(term)) term$y_last[1] else
        max(ledger$steps$y_last)
      carried_anchor <- .carried_at(ledger, fk, proc, region, y_anchor)
      user_anchor <- if (nrow(term)) {
        max(0, term$value[1] - carried_anchor)
      } else {
        0
      }

      user_path <- .user_stock_roll(user_anchor, y_anchor, sched, mids,
                                    hold_end)
      carried_path <- vapply(mids, function(y)
        .carried_at(ledger, fk, proc, region, y), numeric(1))
      total <- user_path + carried_path
      total[total < tolerance] <- 0

      # replace the schedule: clear this key's stock column on existing rows,
      # append one dense row per milestone
      if (is.data.frame(cap) && nrow(cap) &&
          fam$stock_col %in% names(cap)) {
        rows <- rep(TRUE, nrow(cap))
        if (fam$has_region && "region" %in% names(cap)) {
          rows <- rows & (is.na(cap$region) | cap$region %in% region)
        }
        for (s in names(sel)) {
          if (s %in% names(cap)) {
            rows <- rows & (is.na(cap[[s]]) | cap[[s]] %in% sel[[s]])
          }
        }
        cap[[fam$stock_col]][rows] <- NA
        # drop rows made empty (nothing but keys left)
        num_cols <- setdiff(names(cap)[vapply(cap, is.numeric, logical(1))],
                            "year")
        empty <- rows & !apply(!is.na(cap[, num_cols, drop = FALSE]), 1, any)
        cap <- cap[!empty, , drop = FALSE]
      }
      add <- data.frame(year = mids)
      if (fam$has_region) add$region <- region
      for (s in names(sel)) add[[s]] <- sel[[s]]
      add[[fam$stock_col]] <- as.numeric(total)
      if (!is.data.frame(cap) || nrow(cap) == 0) {
        cap <- add
      } else {
        cap <- bind_rows(cap, add)
      }
      obj@capacity <- as.data.frame(cap)
      mod <- .model_replace_object(mod, hit$repo, obj)
      if (verbose) {
        .emit("carry: ", fam$class, " '", base, "'",
                if (!is.na(region)) paste0(" [", region, "]"),
                " stock <- ", paste(round(total, 4), collapse = ", "))
      }
    }
  }

  if ("budgets" %in% carry && nrow(ledger$sup_use)) {
    use <- ledger$sup_use |>
      group_by(.data$sup, .data$region) |>
      summarise(consumed = sum(.data$consumed), .groups = "drop")
    for (i in seq_len(nrow(use))) {
      hit <- .model_find_object(mod, use$sup[i], "supply")
      if (is.null(hit)) next
      obj <- hit$obj
      res <- obj@reserve
      if (!is.data.frame(res) || nrow(res) == 0) next
      rows <- rep(TRUE, nrow(res))
      if ("region" %in% names(res) && !is.na(use$region[i])) {
        rows <- rows & (is.na(res$region) | res$region %in% use$region[i])
      }
      for (cc in intersect(c("res.up", "res.fx"), names(res))) {
        res[[cc]][rows] <- pmax(0, res[[cc]][rows] - use$consumed[i])
      }
      if ("res.lo" %in% names(res)) {
        res$res.lo[rows] <- pmax(0, res$res.lo[rows] - use$consumed[i])
      }
      obj@reserve <- res
      mod <- .model_replace_object(mod, hit$repo, obj)
      if (verbose) {
        .emit("carry: supply '", use$sup[i], "' reserve debited by ",
                round(use$consumed[i], 4))
      }
    }
  }

  mod
}

# locate an object by name (and class) across the model's repositories;
# returns list(repo = <repo name>, obj = <object>) or NULL
.model_find_object <- function(mod, name, class) {
  for (rp in names(mod@data)) {
    repo <- mod@data[[rp]]
    if (!isS4(repo) || !name %in% names(repo@data)) next
    o <- repo@data[[name]]
    if (is(o, class)) return(list(repo = rp, obj = o))
  }
  NULL
}

# replace an object IN PLACE inside its repository (never add(): it rejects
# duplicate names across repositories)
.model_replace_object <- function(mod, repo_name, obj) {
  mod@data[[repo_name]]@data[[obj@name]] <- obj
  mod
}

# =========================================================================== #
# Capacity TARGETS -- the guided-foresight counterpart of the carry above.
#
# A carry moves a DECIDED capacity forward as `stock`: exogenous, sunk, paying
# no EAC. A target moves an INDICATIVE capacity sideways as a `cap.lo` bound:
# the capacity is still built and still pays for itself, but the solver may not
# fall below (1 - slack) of the guiding run's answer. That is what lets a cheap
# endpoint or reduced-calendar run steer an expensive full-horizon one.
#
# Basis. `cap.lo` bounds the standing fleet with no period-length factor
# (`eqTechCapLo: vTechCap >= pTechCapLo`); `ncap.lo` bounds the annual build
# RATE (`eqTechNewCapLo: vTechNewCap >= pTechNewCapLo`), likewise with no
# period-length factor. `cap` is the default basis.
#
# Years. `inter.forth` holds the last anchor to the end of the horizon, so a
# target binds every milestone at or after the last year supplied. Targets are
# written at exactly the years given, and a set ending before the horizon's
# last milestone warns.
# =========================================================================== #

#' Capacity targets from a solved scenario
#'
#' @description
#' Harvests standing capacity per process, region and milestone year from a
#' solved scenario, for use as a guide on a later solve of the same model. The
#' target counterpart of [solution_ledger()]: where a ledger records decided
#' capacity to be carried forward as sunk `stock`, a target records indicative
#' capacity to be imposed as a `cap.lo` bound by [apply_targets()].
#'
#' @param object a solved scenario.
#' @param years integer, milestone years to harvest; `NULL` (default) takes
#'   every year present in the solution.
#' @param classes character, families to harvest; defaults to all
#'   (technology, the three storage parts, trade).
#'
#' @return a `capacity_targets` tibble: `family`, `proc`, `region`, `year`,
#'   `value`, carrying the scenario's variant `provenance` as an attribute.
#' @seealso [apply_targets()], [solve_guided()]
#' @export
#' @examples
#' \dontrun{
#' open_project(tempdir())
#'
#' topia_elc <- topia$modules$electricity
#' mod  <- newModel("TOPIA", data = topia_elc$repo,
#'                  calendar = topia$modules$calendars$d365_h24_1dps,
#'                  region = topia_elc$regions,
#'                  horizon = topia$modules$horizons$BY2025_50_by10,
#'                  discount = 0.05)
#' mod <- setGeoscale(mod, topia_elc$geoscale)
#' scen <- solve_model(mod, name = "REF", solver = solver_options$glpk)
#'
#' # the capacity the solved run decided, per process, region and year
#' tg <- solution_targets(scen)
#' tg
#'
#' # technologies only
#' solution_targets(scen, classes = "technology")
#' }
solution_targets <- function(object, years = NULL, classes = NULL) {
  stopifnot(is(object, "scenario"))
  if (!isTRUE(object@status$optimal)) {
    stop("Capacity targets can only be taken from an optimal solution; ",
         "this scenario's status is '",
         object@status$solution_status %||% "unsolved", "'.", call. = FALSE)
  }
  .capacity_targets(object, var = "totalcap", years = years, classes = classes)
}

# The family walk behind solution_targets(), over any capacity variable named
# in `.carry_families()`: "totalcap" is the standing fleet a guide steers with,
# "newcap" the build rate a sampled ensemble agrees on. Same row shape either
# way -- one per (family, proc, region, year) -- so `apply_targets()` reads
# both, and the basis it is given decides how the number becomes a bound.
#' @noRd
.capacity_targets <- function(object, var = "totalcap", years = NULL,
                              classes = NULL) {
  fams <- .carry_families()
  if (!is.null(classes)) fams <- fams[intersect(names(fams), classes)]
  out <- list()
  for (fk in names(fams)) {
    fam <- fams[[fk]]
    d <- .ledger_var(object, fam[[var]])
    if (is.null(d) || !"value" %in% names(d)) next
    if (!is.null(years)) d <- d[d$year %in% as.integer(years), , drop = FALSE]
    d <- d[!is.na(d$value) & d$value > 0, , drop = FALSE]
    if (!nrow(d)) next
    reg <- if (fam$has_region && "region" %in% names(d)) {
      as.character(d$region)
    } else {
      NA_character_
    }
    out[[length(out) + 1L]] <- tibble(
      family = fk, proc = as.character(d[[fam$proc]]), region = reg,
      year = as.integer(d$year), value = as.numeric(d$value))
  }
  res <- if (length(out)) bind_rows(out) else
    tibble(family = character(0), proc = character(0), region = character(0),
           year = integer(0), value = numeric(0))
  prov <- object@modInp@sets$variant
  if (!is.null(prov) && is.data.frame(prov) && nrow(prov)) {
    attr(res, "provenance") <- as_tibble(prov)
  }
  structure(res, class = c("capacity_targets", class(res)))
}

#' Impose capacity targets on a model
#'
#' @description
#' Writes capacity targets from [solution_targets()] into a model's process
#' `@capacity` slots as bounds, so a later solve is steered toward a guiding
#' run's answer without being pinned to it. The target counterpart of
#' [apply_ledger()].
#'
#' @details
#' Targets are written at exactly the years present in `targets` — they are
#' NOT densified across the horizon, because a bound is forward-filled to the
#' end of the horizon by `inter.forth` interpolation and a fabricated
#' intermediate value would bind years the guiding run never examined. A target
#' set whose last year precedes the horizon's last milestone warns for the same
#' reason.
#'
#' Every imposed value is rounded down, so a target cannot exceed what another
#' constraint permits and turn a guide into an infeasibility.
#'
#' @param object a model object.
#' @param targets a `capacity_targets` tibble from [solution_targets()].
#' @param horizon the horizon of the solve the targets are being written for;
#'   used to validate the target years.
#' @param slack numeric in `[0, 1]`, the fraction by which a target is relaxed:
#'   the bound is `(1 - slack) * value`. `slack = 1` disables the guidance.
#' @param mode `"lo"` (default) writes a lower bound, `"fx"` fixes the
#'   capacity outright.
#' @param basis `"cap"` (default) bounds the standing fleet; `"ncap"` bounds
#'   the yearly new-build rate.
#' @param digits integer, decimal places kept when rounding a target down.
#' @param tolerance numeric, targets below this are dropped rather than written
#'   as a zero bound.
#' @param verbose logical.
#'
#' @return the model, with `@capacity` bound columns written.
#' @seealso [solution_targets()], [solve_guided()], [apply_ledger()]
#' @export
#' @examples
#' \dontrun{
#' open_project(tempdir())
#'
#' topia_elc <- topia$modules$electricity
#' mod  <- newModel("TOPIA", data = topia_elc$repo,
#'                  calendar = topia$modules$calendars$d365_h24_1dps,
#'                  region = topia_elc$regions,
#'                  horizon = topia$modules$horizons$BY2025_50_by10,
#'                  discount = 0.05)
#' mod <- setGeoscale(mod, topia_elc$geoscale)
#' scen <- solve_model(mod, name = "REF", solver = solver_options$glpk)
#'
#' # steer a second solve toward the first without pinning it
#' tg   <- solution_targets(scen)
#' mod2 <- apply_targets(mod, tg, horizon = getHorizon(mod), slack = 0.2)
#' scen2 <- solve_model(mod2, name = "STEERED", solver = solver_options$glpk)
#' }
apply_targets <- function(object, targets, horizon, slack = 0.2,
                          mode = c("lo", "fx"), basis = c("cap", "ncap"),
                          digits = 6, tolerance = 1e-6, verbose = FALSE) {
  stopifnot(is(object, "model"), is.data.frame(targets), is(horizon, "horizon"))
  mode <- match.arg(mode)
  basis <- match.arg(basis)
  if (!is.numeric(slack) || length(slack) != 1L || is.na(slack) ||
      slack < 0 || slack > 1) {
    stop("`slack` must be one number in [0, 1].", call. = FALSE)
  }
  if (slack >= 1 || nrow(targets) == 0) return(object)

  iv <- as.data.frame(horizon@intervals)
  mids <- as.integer(iv$mid)

  # years outside the solved milestones cannot bind: the bound parameter is
  # narrowed to milestones during interpolation, so such a row vanishes.
  off <- setdiff(unique(targets$year), mids)
  if (length(off)) {
    warning("apply_targets(): ", length(off), " target year(s) are not ",
            "milestones of this horizon and were dropped: ",
            paste(sort(off), collapse = ", "), call. = FALSE)
    targets <- targets[targets$year %in% mids, , drop = FALSE]
  }
  if (!nrow(targets)) return(object)
  if (max(targets$year) < max(mids)) {
    warning("apply_targets(): the last target year (", max(targets$year),
            ") precedes the horizon's last milestone (", max(mids), "). ",
            "Bounds are forward-filled, so this target will also bind every ",
            "later milestone.", call. = FALSE)
  }

  prov <- attr(targets, "provenance")
  fams <- .carry_families()
  keys <- unique(targets[, c("family", "proc", "region")])

  for (i in seq_len(nrow(keys))) {
    fk <- keys$family[i]
    fam <- fams[[fk]]
    proc <- keys$proc[i]
    region <- keys$region[i]

    # solved (possibly variant-expanded) name -> base object + selectors,
    # exactly as apply_ledger() resolves it
    base <- proc
    sel <- list()
    if (!is.null(prov) && proc %in% prov$name) {
      pr <- prov[prov$name == proc, , drop = FALSE][1, ]
      base <- pr$base
      if (!is.na(pr$vintage %||% NA)) sel$vintage <- pr$vintage
      if (!is.na(pr$cluster %||% NA)) sel$cluster <- pr$cluster
    }
    hit <- .model_find_object(object, base, fam$class)
    if (is.null(hit)) {
      warning("Targets name ", fam$class, " '", base,
              "' which the model does not contain; skipped.", call. = FALSE)
      next
    }
    obj <- hit$obj

    rows <- targets$family == fk & targets$proc == proc &
      (targets$region %in% region | (is.na(targets$region) & is.na(region)))
    tt <- targets[rows, , drop = FALSE]
    if (!nrow(tt)) next
    tt <- tt[order(tt$year), , drop = FALSE]

    val <- (1 - slack) * tt$value
    # round DOWN so a guide never over-reaches a bound it cannot see
    val <- floor(val * 10^digits) / 10^digits
    keep <- !is.na(val) & val > tolerance
    if (!any(keep)) next
    tt <- tt[keep, , drop = FALSE]
    val <- val[keep]

    bcol <- paste0(fam$bound_prefix, basis, ".",
                   if (mode == "fx") "fx" else "lo")
    add <- data.frame(year = as.integer(tt$year))
    if (fam$has_region) add$region <- region
    for (s in names(sel)) add[[s]] <- sel[[s]]
    add[[bcol]] <- as.numeric(val)

    cap <- obj@capacity
    obj@capacity <- if (!is.data.frame(cap) || nrow(cap) == 0) {
      add
    } else {
      as.data.frame(bind_rows(cap, add))
    }
    object <- .model_replace_object(object, hit$repo, obj)
    if (verbose) {
      .emit("target: ", fam$class, " '", base, "'",
              if (!is.na(region)) paste0(" [", region, "]"),
              " ", bcol, " <- ", paste(round(val, 4), collapse = ", "))
    }
  }
  object
}

#' @method print capacity_targets
#' @export
print.capacity_targets <- function(x, ...) {
  cat("capacity_targets: ", nrow(x), " row(s)", sep = "")
  if (nrow(x)) {
    cat(" | ", length(unique(paste(x$family, x$proc, x$region))),
        " key(s) | years ", min(x$year), "-", max(x$year), sep = "")
  }
  cat("\n")
  if (nrow(x)) {
    fam <- table(x$family)
    cat("  by family: ",
        paste(names(fam), unname(fam), sep = "=", collapse = ", "), "\n",
        sep = "")
  }
  invisible(x)
}
