# The cost of a solved system, in total or per unit of the commodities it
# delivers. Reached from `levcost(<scenario>)` when no process is named.

# Variables of role `cost` that are no term of the total cost: the totals
# themselves, the breakdown of the user costs (`vTotalUserCosts` is the term),
# and the overnight investment, which the total carries as an annuity.
.COST_NOT_A_TERM <- c("vObjective", "vTotalCost", "vUserCosts",
                      "vTechInv", "vStorageInv", "vTradeInv")

# The solved variables that add up to `vTotalCost`.
#' @noRd
.system_cost_vars <- function(scen) {
  vs <- tryCatch(scen@modOut@variables, error = function(e) list())
  if (!length(vs)) return(character())
  is_cost <- vapply(vs, function(v) identical(
    tryCatch(v@role, error = function(e) NA_character_), "cost"), logical(1))
  setdiff(names(vs)[is_cost], .COST_NOT_A_TERM)
}

# The component of each term. A term not listed is a component of its own name.
.SYSTEM_COST_COMPONENTS <- c(
  vTechEac = "eac", vStorageEac = "eac", vTradeEac = "eac",
  vTechFixom = "fixom", vStorageFixom = "fixom", vTradeFixom = "fixom",
  vTechVarom = "varom", vStorageVarom = "varom",
  vTechRetCost = "retirement", vStorageRetCost = "retirement",
  vTradeRetCost = "retirement", vStorageShortCost = "shortfall",
  vSupCost = "input", vImportRowCost = "import", vExportRowCost = "export",
  vImportIrCost = "trade", vExportIrCost = "trade",
  vTaxCost = "tax", vSubsCost = "subsidy", vTotalUserCosts = "user",
  vDummyImportCost = "unserved", vDummyExportCost = "unserved")

.SYSTEM_COMPONENT_ORDER <- c("eac", "fixom", "varom", "retirement", "input",
                             "import", "export", "trade", "tax", "subsidy",
                             "emission", "user", "shortfall", "unserved")

.syscost_schema <- function() data.frame(
  region = character(), year = integer(), component = character(),
  process = character(), comm = character(), value = numeric(),
  stringsAsFactors = FALSE)

# One row per term, region, year and process. `comm` is filled where the cost is
# of a commodity and not of a process.
#' @noRd
.syscost_terms <- function(scen, vars = .system_cost_vars(scen)) {
  out <- lapply(vars, function(v) {
    d <- tryCatch(as.data.frame(getData(scen, v, merge = TRUE, process = TRUE)),
                  error = function(e) NULL)
    if (is.null(d) || !nrow(d)) return(NULL)
    pick <- function(k) if (k %in% names(d)) as.character(d[[k]]) else
      rep(NA_character_, nrow(d))
    cp <- unname(.SYSTEM_COST_COMPONENTS[v])
    data.frame(region = pick("region"), year = as.integer(as.character(d$year)),
               component = if (is.na(cp)) v else cp,
               process = pick("process"), comm = pick("comm"),
               value = as.numeric(d$value), stringsAsFactors = FALSE)
  })
  out <- do.call(rbind, c(list(.syscost_schema()), out))
  out[out$value != 0, , drop = FALSE]
}

# Sum of `value` over the columns not in `by`.
#' @noRd
.syscost_sum <- function(d, by) {
  d |>
    dplyr::group_by(dplyr::across(dplyr::all_of(by))) |>
    dplyr::summarise(value = sum(value), .groups = "drop") |>
    as.data.frame()
}

# ---- taxes, subsidies and user costs by process ---------------------------

# The balance of a commodity by process at its own timeslices, signed. Fuel
# emissions are of the technologies that burn; an aggregate is of the processes
# that make its members.
#' @noRd
.syscost_flows <- function(scen, comm, seen = character()) {
  d <- tryCatch(commodity_balance(scen, comm, detail = "process"),
                error = function(e) NULL)
  cols <- c("name", "process", "region", "year", "timeslice", "role", "value")
  if (is.null(d) || !nrow(d)) return(NULL)
  slices <- unique(as.character(d$timeslice))
  split_of <- function(total, rows) {
    d <<- rbind(d[d$name != total, cols, drop = FALSE], rows[, cols, drop = FALSE])
  }
  d <- d[, cols, drop = FALSE]
  if (any(d$name == "vEmsFuelTot")) {
    e <- .balance_get(scen, "vTechEmsFuel", comm, list(wyear = "mean"), "highest")
    if (!is.null(e) && nrow(e)) {
      e <- .balance_to_slices(scen, e, slices)
      e$process <- as.character(e$tech)
      e$role <- "source"
      split_of("vEmsFuelTot", e)
    }
  }
  if (any(d$name == "vAggOutTot")) {
    ag <- as.data.frame(.vs_par(scen, "pAggregateFactor"))
    ag <- ag[as.character(ag$comm) == comm & ag$value != 0 &
               !as.character(ag$commp) %in% c(seen, comm), , drop = FALSE]
    rows <- lapply(seq_len(nrow(ag)), function(i) {
      m <- .syscost_flows(scen, as.character(ag$commp[i]), c(seen, comm))
      m <- if (!is.null(m)) m[m$role == "source", , drop = FALSE]
      if (is.null(m) || !nrow(m)) return(NULL)
      m$comm <- comm
      m <- .balance_to_slices(scen, m, slices)
      m$value <- m$value * ag$value[i]
      m
    })
    rows <- do.call(rbind, lapply(rows, function(r) r[, cols, drop = FALSE]))
    if (!is.null(rows)) split_of("vAggOutTot", rows)
  }
  d$year <- as.integer(as.character(d$year))
  rownames(d) <- NULL
  d
}

# Capacities and activity a levy on a process is charged on.
.SYSCOST_LEVY_BASES <- list(
  Act = c("vTechAct"), Inp = c("vTechInp", "vStorageInp"),
  Out = c("vTechOut", "vStorageOut"),
  Cap = c("vTechCap", "vTradeCap", "vStorageStgCap"),
  Ncap = c("vTechNewCap", "vTradeNewCap", "vStorageStgNewCap"),
  InpCap = "vStorageInpCap", InpNcap = "vStorageInpNewCap",
  OutCap = "vStorageOutCap", OutNcap = "vStorageOutNewCap")

# `vTaxCost` (`side = "Tax"`) or `vSubsCost` (`"Sub"`) by process: each rate of
# the cost equation on the flow or capacity it is charged on. What the rates do
# not reproduce stays without a process.
#' @noRd
.syscost_levies <- function(scen, total, side = c("Tax", "Sub")) {
  side <- match.arg(side)
  if (!nrow(total)) return(total)
  sgn <- if (side == "Tax") 1 else -1
  rate <- function(p) {
    r <- .vs_par(scen, p)
    if (is.null(r) || !nrow(r)) return(NULL)
    r <- as.data.frame(r)
    r <- r[!is.na(r$value) & r$value != 0, , drop = FALSE]
    if (!nrow(r)) return(NULL)
    names(r)[names(r) == "value"] <- "rate"
    r$year <- as.integer(as.character(r$year))
    r
  }
  wgt <- as.data.frame(.vs_par(scen, "pTimesliceWeight"))
  names(wgt)[names(wgt) == "value"] <- "wgt"
  wgt$year <- as.integer(as.character(wgt$year))
  charge <- function(r, d, comm = NA_character_) {
    if (is.null(d) || !nrow(d)) return(NULL)
    m <- merge(r, d, by = intersect(setdiff(names(r), "rate"), names(d)))
    if (!nrow(m)) return(NULL)
    if ("timeslice" %in% names(m)) {
      m <- merge(m, wgt, by = intersect(c("year", "timeslice"), names(wgt)))
      m$value <- m$value * m$wgt
    }
    data.frame(region = as.character(m$region), year = m$year,
               process = as.character(m$process),
               comm = ifelse(is.na(m$process), comm, NA_character_),
               value = sgn * m$rate * m$value, stringsAsFactors = FALSE)
  }
  out <- list()
  # on a commodity: its production, its consumption or its balance
  by_comm <- Filter(Negate(is.null), lapply(
    stats::setNames(nm = c("Out", "Inp", "Bal")),
    function(k) rate(paste0("p", side, "Cost", k))))
  for (cm in unique(unlist(lapply(by_comm, function(r) as.character(r$comm))))) {
    f <- .syscost_flows(scen, cm)
    if (is.null(f)) next
    for (k in names(by_comm)) {
      r <- by_comm[[k]]
      r <- r[as.character(r$comm) == cm, setdiff(names(r), "comm"), drop = FALSE]
      d <- switch(k, Out = f[f$role == "source", , drop = FALSE],
                  Inp = transform(f[f$role == "sink", , drop = FALSE],
                                  value = -value), Bal = f)
      if (nrow(r)) out[[length(out) + 1L]] <- charge(r, d, cm)
    }
  }
  # on a process: its activity, its main flows, its capacities
  for (k in names(.SYSCOST_LEVY_BASES)) {
    r <- rate(paste0("p", side, "Proc", k))
    if (is.null(r)) next
    for (v in .SYSCOST_LEVY_BASES[[k]]) {
      d <- tryCatch(as.data.frame(getData(scen, v, merge = TRUE, process = TRUE,
                                          wyear = "mean")),
                    error = function(e) NULL)
      if (is.null(d) || !nrow(d)) next
      d <- d[intersect(names(d), c("process", "comm", "region", "year",
                                   "timeslice", "value"))]
      d$year <- as.integer(as.character(d$year))
      out[[length(out) + 1L]] <- charge(r, d)
    }
  }
  .syscost_reconcile(do.call(rbind, out), total)
}

# Rows by process beside the solver's `total`, whose remainder by region and
# year is a row without a process.
#' @noRd
.syscost_reconcile <- function(rows, total) {
  cp <- total$component[1]
  key <- c("region", "year")
  tot <- .syscost_sum(total, key)
  if (is.null(rows) || !nrow(rows)) return(total)
  rows <- .syscost_sum(rows, c(key, "process", "comm"))
  got <- .syscost_sum(rows, key)
  m <- merge(tot, got, by = key, all = TRUE, suffixes = c("", ".got"))
  m$value[is.na(m$value)] <- 0
  m$value.got[is.na(m$value.got)] <- 0
  gap <- m$value - m$value.got
  left <- abs(gap) > 1e-6 * pmax(1, abs(m$value))
  if (any(left)) {
    rows <- rbind(rows, data.frame(region = m$region[left], year = m$year[left],
                                   process = NA_character_, comm = NA_character_,
                                   value = gap[left], stringsAsFactors = FALSE))
  }
  rows$component <- cp
  rows <- rows[rows$value != 0, names(.syscost_schema()), drop = FALSE]
  rownames(rows) <- NULL
  rows
}

# `vTotalUserCosts` by process, from the variable each cost is defined on.
#' @noRd
.syscost_user <- function(scen, total) {
  if (!nrow(total)) return(total)
  d <- tryCatch(.user_cost_rows(scen), error = function(e) NULL)
  if (is.null(d) || !nrow(d)) return(total)
  .syscost_reconcile(d[c("region", "year", "process", "comm", "value")], total)
}

# ---- units ----------------------------------------------------------------

# Declared units of the commodities `comms`, NA where none.
#' @noRd
.syscost_comm_units <- function(scen, comms) {
  objs <- tryCatch(getObjects(.scen_build_model(scen), "commodity"),
                   error = function(e) list())
  names(objs) <- vapply(objs, function(o) as.character(o@name), character(1))
  vapply(comms, function(cm) {
    u <- if (is.null(objs[[cm]])) NA_character_ else
      tryCatch(as.character(getUnit(objs[[cm]])), error = function(e) NA_character_)
    if (length(u) != 1L || is.na(u) || !nzchar(u)) NA_character_ else u
  }, character(1))
}

# How much of `to` one unit of each of `from` is; NA where they do not convert.
#' @noRd
.syscost_factor <- function(from, to) {
  vapply(from, function(u) {
    if (is.na(u) || is.na(to)) return(NA_real_)
    if (identical(u, to)) return(1)
    tryCatch(as.numeric(convert(1, u, to)), error = function(e) NA_real_)
  }, numeric(1), USE.NAMES = FALSE)
}

# Factors that bring the members of a set to the unit of the first one.
#' @noRd
.syscost_set_factor <- function(comms, units) {
  if (length(comms) == 1L) return(stats::setNames(1, comms))
  if (all(is.na(units))) {
    .say("levcost(): ", paste(comms, collapse = ", "),
         " declare no units and are added as they are.")
    return(stats::setNames(rep(1, length(comms)), comms))
  }
  if (anyNA(units)) {
    stop("levcost(): ", paste(comms[is.na(units)], collapse = ", "),
         " declares no unit, so it cannot be added to ",
         paste(comms[!is.na(units)], collapse = ", "), ".", call. = FALSE)
  }
  f <- .syscost_factor(units, units[[1]])
  if (anyNA(f)) {
    stop("levcost(): ", comms[1], " [", units[[1]], "] and ",
         paste0(comms[is.na(f)], " [", units[is.na(f)], "]", collapse = ", "),
         " are of different kinds and cannot be added.", call. = FALSE)
  }
  stats::setNames(f, comms)
}

# ---- flows of a year ------------------------------------------------------

# Annual flows by process, regions added (`by_region = FALSE`) or kept: what
# each process takes and makes, and the final use. A flow between regions is
# internal.
#' @noRd
.syscost_balance <- function(scen, comms, by_region = FALSE) {
  out <- lapply(comms, function(cm) {
    d <- tryCatch(suppressWarnings(commodity_balance(
      scen, cm, detail = "process",
      by = if (by_region) c("region", "year") else "year")),
      error = function(e) NULL)
    if (is.null(d) || !nrow(d)) return(NULL)
    d$region <- if (by_region) as.character(d$region) else NA_character_
    d$year <- as.integer(as.character(d$year))
    d[c("name", "process", "comm", "region", "year", "role", "value")]
  })
  d <- do.call(rbind, out)
  if (is.null(d)) return(NULL)
  d[d$value != 0, , drop = FALSE]
}

.SYSCOST_FINAL <- c("vDemInp", "vExportRow")
.SYSCOST_MAIN  <- c("vTechOut", "vStorageOut", "vSupOut", "vImportRow")
.SYSCOST_USE   <- c("vTechInp", "vTechAInp", "vStorageInp", "vStorageAInp",
                    "vTradeIrAInp")

# The commodities a process that made nothing in a year is meant to make.
#' @noRd
.syscost_products <- function(scen) {
  maps <- list(c("mTechOutComm", "tech"), c("mStorageOutComm", "stg"),
               c("mSupComm", "sup"), c("mTradeComm", "trade"),
               c("mImpComm", "imp"))
  d <- do.call(rbind, lapply(maps, function(m) {
    x <- .vs_par(scen, m[1])
    if (is.null(x) || !nrow(x) || !m[2] %in% names(x)) return(NULL)
    x <- as.data.frame(x)
    data.frame(process = as.character(x[[m[2]]]), comm = as.character(x$comm),
               stringsAsFactors = FALSE)
  }))
  if (is.null(d)) data.frame(process = character(), comm = character()) else
    unique(d)
}

# The process whose flows a capacity variant shares, itself otherwise.
#' @noRd
.syscost_carrier <- function(scen, process) {
  pv <- tryCatch(scen@modInp@sets$variant, error = function(e) NULL)
  if (is.null(pv) || !"carrier" %in% names(pv)) return(process)
  k <- as.character(pv$carrier[match(process, pv$name)])
  ifelse(is.na(k), process, k)
}

# ---- the average cost of a set of commodities ----------------------------
#
# The average cost a[g] of the commodities g of one year solves
#
#   a[g] * U[g] = sum over p of s[p, g] * (K[p] + sum over h of a[h] * I[p, h])
#
# U: all uses, I: what a process takes, K: its own cost, s: the share of g in
# its products. The set of commodities priced together is one node.

# U, s and I of one year. `flow`: one year of `.syscost_balance()`; `node`: the
# node of each commodity; `fac`: the factor of each to the unit of its node;
# `ener`: to a common energy unit, NA if none. `delivered` is what leaves a node:
# its uses without what its own makers take.
#' @noRd
.syscost_matrix <- function(flow, node, fac, ener, units, products) {
  nodes <- unique(unname(node))
  n <- length(nodes)
  flow$node <- unname(node[flow$comm])
  flow$qty <- abs(flow$value) * unname(fac[flow$comm])
  sum_by <- function(d) {
    v <- tapply(d$qty, factor(d$node, nodes), sum)
    v[is.na(v)] <- 0
    as.numeric(v)
  }
  use <- flow[flow$name %in% .SYSCOST_USE & flow$role == "sink", , drop = FALSE]
  fin <- sum_by(flow[flow$name %in% .SYSCOST_FINAL, , drop = FALSE])
  U <- sum_by(use) + fin

  # the shares of its products in what a process makes
  main <- flow[flow$name %in% .SYSCOST_MAIN & flow$role == "source" &
                 !is.na(flow$process), , drop = FALSE]
  made <- main[c("process", "comm", "value")]
  idle <- products[!products$process %in% made$process, , drop = FALSE]
  if (nrow(idle)) made <- rbind(made, data.frame(idle, value = 1))
  mixed <- character()
  S <- matrix(0, 0, n)
  if (nrow(made)) {
    made <- stats::aggregate(made["value"], made[c("process", "comm")], sum)
    made$w <- made$value
    many <- made$process %in% made$process[duplicated(made$process)]
    for (p in unique(made$process[many])) {
      i <- which(made$process == p)
      e <- ener[made$comm[i]]
      if (any(!is.na(e))) {
        made$w[i] <- ifelse(is.na(e), 0, made$value[i] * e)
      } else if (length(unique(units[made$comm[i]])) > 1L) mixed <- c(mixed, p)
    }
    S <- tapply(made$w, list(factor(made$process),
                             factor(unname(node[made$comm]), nodes)), sum)
    S[is.na(S)] <- 0
    tot <- rowSums(S)
    S <- S / ifelse(tot > 0, tot, 1)
  }

  # what the makers of g take of h
  M <- matrix(0, n, n)
  use <- use[!is.na(use$process) & use$process %in% rownames(S), , drop = FALSE]
  if (nrow(use)) {
    I <- tapply(use$qty, list(factor(use$process, rownames(S)),
                              factor(use$node, nodes)), sum)
    I[is.na(I)] <- 0
    M <- t(S) %*% I
  }
  own <- U - diag(M)
  own[own <= 1e-9 * pmax(U, 1e-12)] <- 0
  # the commodity of a process that only takes one
  snk <- flow[flow$role == "sink" & !is.na(flow$process), , drop = FALSE]
  list(nodes = nodes, S = S, M = M, U = U, final = fin, delivered = own,
       sink = stats::setNames(snk$node, snk$process), mixed = mixed)
}

# The cost of each row of `cost` (process, comm) embodied in a unit of the
# node `target` (`mult`) and in all final uses (`spread`), per unit of its value.
#' @noRd
.syscost_solve <- function(b, cost, node, carrier, target) {
  n <- length(b$nodes)
  dead <- b$delivered <= 0
  k <- match(target, b$nodes)
  none <- rep(0, nrow(cost))
  A <- diag(b$U, n) - b$M
  A[dead, ] <- 0
  diag(A)[dead] <- 1
  scale <- ifelse(dead, 1, b$U)
  inv <- tryCatch(solve(A / scale), error = function(e) {
    stop("levcost(): the average costs of the commodities do not solve: some ",
         "of them are only made from one another.", call. = FALSE)
  })
  lam <- sweep(inv, 2, scale, "/")
  # where the cost of a process enters: its products; a cost of a commodity,
  # or of a process that only takes one, enters at that commodity
  act <- carrier(cost$process)
  row <- match(act, rownames(b$S))
  W <- matrix(0, nrow(cost), n)
  has <- !is.na(row)
  W[has, ] <- b$S[row[has], , drop = FALSE]
  nd <- unname(node[cost$comm])
  lone <- !has & is.na(nd) & !is.na(act)
  nd[lone] <- unname(b$sink[act[lone]])
  j <- match(nd, b$nodes)
  put <- which(!has & !is.na(j))
  W[cbind(put, j[put])] <- 1
  W[, dead] <- 0
  list(mult = if (dead[k]) none else as.numeric(W %*% lam[k, ]),
       spread = as.numeric(W %*% crossprod(lam, b$final)))
}

# ---- the result -----------------------------------------------------------

# Weight of a year's cost in the objective, by region and year.
#' @noRd
.syscost_weights <- function(scen, discount = NULL, base_year = NULL) {
  dom <- .vs_par(scen, "mvTotalCost")
  if (is.null(dom) || !nrow(dom)) return(NULL)
  dom <- unique(dom[, c("region", "year")])
  w <- .vs_par_at(scen, "pPeriodLen", dom)
  y <- as.integer(as.character(dom$year))
  if (is.null(discount)) {
    w <- w * .vs_par_at(scen, "pDiscountFactor", dom) *
      .vs_par_at(scen, "pObjWeight", dom)
  } else {
    w <- w / (1 + discount)^(y - (base_year %||% min(y)))
  }
  data.frame(region = as.character(dom$region), year = y, w = w,
             stringsAsFactors = FALSE)
}

#' @noRd
.levcost_system <- function(scen, comm = NULL, scope = c("supply", "system"),
                            by_region = FALSE, discount = NULL, base_year = NULL,
                            levies = TRUE, verbose = TRUE, ...) {
  scope <- match.arg(scope)
  if (!isTRUE(scen@status$interpolated) ||
      !identical(tryCatch(scen@modOut@stage, error = function(e) NULL), "solved")) {
    .say("levcost(): the scenario is not solved -- solve it first.")
    return(invisible(NULL))
  }
  if (is.list(comm)) {
    lab <- vapply(comm, paste, character(1), collapse = "+")
    res <- lapply(comm, function(cm) .levcost_system(
      scen, comm = as.character(cm), scope = scope, by_region = by_region,
      discount = discount, base_year = base_year, levies = levies,
      verbose = verbose, ...))
    names(res) <- if (is.null(names(comm))) lab else
      ifelse(nzchar(names(comm)), names(comm), lab)
    class(res) <- c("levcost_list", "list")
    return(res)
  }
  if (!is.null(comm)) {
    comm <- unique(as.character(comm))
    all_comms <- as.character(scen@modInp@sets$comm)
    if (length(bad <- setdiff(comm, all_comms))) {
      stop("levcost(): not a commodity of the scenario: ",
           paste(bad, collapse = ", "), ".", call. = FALSE)
    }
    if (by_region && scope == "supply") {
      stop("levcost(): a region buys from the others, so `scope = \"supply\"` ",
           "has no cost by region; use `scope = \"system\"`.", call. = FALSE)
    }
  }
  cost <- .syscost_terms(scen)
  if (!isTRUE(levies)) {
    cost <- cost[!cost$component %in% c("tax", "subsidy"), , drop = FALSE]
  }
  is_part <- function(k) cost[cost$component == k, , drop = FALSE]
  cost <- rbind(cost[!cost$component %in% c("tax", "subsidy", "user"), ,
                     drop = FALSE],
                .syscost_levies(scen, is_part("tax"), "Tax"),
                .syscost_levies(scen, is_part("subsidy"), "Sub"),
                .syscost_user(scen, is_part("user")))
  # the discount weights are by region: a year's weight is that of its cost
  wt <- .syscost_weights(scen, discount, base_year)
  cost <- merge(cost, wt, by = c("region", "year"), all.x = TRUE)
  cost$w[is.na(cost$w)] <- 0
  units <- .syscost_units(scen, comm)
  what <- if (is.null(comm)) scen@name else paste(comm, collapse = "+")

  one <- function(cost, reg = NULL) {
    if (is.null(comm)) return(.syscost_result(cost, NULL, wt, what, units, scope, reg))
    years <- sort(unique(wt$year))
    del <- vapply(years, function(y) {
      b <- .syscost_year(cx, y, reg)
      b$delivered[match(cx$target, b$nodes)]
    }, numeric(1))
    names(del) <- years
    .syscost_result(cost, del, wt, what, units, scope, reg)
  }
  cx <- if (!is.null(comm)) .syscost_context(scen, comm, units$member, by_region)
  if (!is.null(comm) && is.null(cx)) {
    .say("levcost(): the scenario has no flows.")
    return(invisible(NULL))
  }
  if (is.null(comm) || scope == "system") {
    if (by_region) {
      regs <- sort(unique(cost$region))
      res <- lapply(stats::setNames(nm = regs), function(r)
        one(cost[cost$region %in% r, , drop = FALSE], r))
      class(res) <- c("levcost_list", "list")
      return(res)
    }
    return(one(cost))
  }
  .syscost_supply(scen, cost, cx, wt, what, units)
}

# Currency and units; `member`: the factor of each commodity to the set's unit.
#' @noRd
.syscost_units <- function(scen, comm) {
  cur <- tryCatch({
    u <- unlist(lapply(c("technology", "supply", "storage"), function(cl)
      lapply(getObjects(.scen_build_model(scen), cl), function(o) {
        u <- tryCatch(as.data.frame(o@units), error = function(e) NULL)
        k <- intersect(c("currency", "costs"), names(u))
        if (NROW(u) && length(k)) as.character(u[[k[1]]][1])
      })))
    u <- unique(u[!is.na(u) & nzchar(u)])
    if (length(u) == 1L) u else ""
  }, error = function(e) "")
  if (is.null(comm)) return(list(costs = cur, activity = ""))
  u <- .syscost_comm_units(scen, comm)
  list(costs = cur, activity = if (is.na(u[[1]])) "" else u[[1]],
       member = .syscost_set_factor(comm, u))
}

# What the balances of the years are built from. `comm` is one node, in the unit
# of its first member.
#' @noRd
.syscost_context <- function(scen, comm, member, by_region = FALSE) {
  comms <- as.character(scen@modInp@sets$comm)
  flow <- .syscost_balance(scen, comms, by_region = by_region)
  if (is.null(flow)) return(NULL)
  target <- paste(comm, collapse = "+")
  node <- stats::setNames(comms, comms)
  node[comm] <- target
  fac <- stats::setNames(rep(1, length(comms)), comms)
  fac[comm] <- member[comm]
  u <- .syscost_comm_units(scen, comms)
  list(flow = flow, node = node, fac = fac, units = u, target = target,
       ener = stats::setNames(.syscost_factor(u, "PJ"), comms),
       products = .syscost_products(scen))
}

.syscost_year <- function(cx, year, region = NULL) {
  f <- cx$flow[cx$flow$year == year, , drop = FALSE]
  if (!is.null(region)) f <- f[f$region == region, , drop = FALSE]
  .syscost_matrix(f, cx$node, cx$fac, cx$ener, cx$units, cx$products)
}

# Assemble the tables of a result. `cost`: region, year, component, process,
# value, w (total cost, or the part of it that is of the set); `del`: the
# delivered amount by year, NULL for a total.
#' @noRd
.syscost_result <- function(cost, del, wt, what, units, scope, region = NULL,
                            extra = list()) {
  years <- sort(unique(wt$year))
  cps <- unique(cost$component)
  cps <- c(intersect(.SYSTEM_COMPONENT_ORDER, cps),
           setdiff(cps, .SYSTEM_COMPONENT_ORDER))
  tab <- function(v) {
    m <- tapply(v, list(factor(cost$year, years), factor(cost$component, cps)), sum)
    m[is.na(m)] <- 0
    m
  }
  m <- tab(cost$value)
  mw <- tab(cost$value * cost$w)
  total <- rowSums(m)
  # a year's weight: the mean over the regions, by their cost
  if (!is.null(region)) wt <- wt[wt$region == region, , drop = FALSE]
  wy <- as.numeric(tapply(wt$w, factor(wt$year, years), mean))
  same <- as.numeric(tapply(wt$w, factor(wt$year, years),
                            function(x) diff(range(x)))) <= 1e-12 * wy
  k <- rowSums(mw) / total
  wy <- ifelse(same | !is.finite(k) | k <= 0, wy, k)
  q <- if (is.null(del)) rep(1, length(years)) else {
    v <- as.numeric(del[as.character(years)])
    ifelse(is.na(v), 0, v)
  }
  div <- ifelse(q > 0, q, NA_real_)
  npv_q <- if (is.null(del)) 1 else sum(wy * q)
  if (!is.finite(npv_q) || npv_q <= 0) npv_q <- NA_real_
  bd <- data.frame(year = rep(years, length(cps)),
                   component = rep(cps, each = length(years)),
                   value = as.numeric(m / div), stringsAsFactors = FALSE)
  yearly <- data.frame(year = years, m, total = total, check.names = FALSE)
  if (!is.null(del)) yearly$output <- q
  yearly$weight <- wy
  rownames(yearly) <- NULL
  by_p <- .syscost_sum(cost, c("year", "process", "component"))
  npv <- colSums(mw) / npv_q
  structure(c(list(
    levcost = data.frame(comm = what, year = years, levcost = as.numeric(total / div),
                         stringsAsFactors = FALSE),
    levcost_npv = stats::setNames(sum(mw) / npv_q, what),
    cost_breakdown = bd,
    cost_breakdown_npv = data.frame(component = cps, value = as.numeric(npv),
                                    stringsAsFactors = FALSE),
    cost_yearly = yearly, by_process = by_p,
    units = units[c("costs", "activity")],
    scope = if (is.null(del)) "total" else scope, region = region), extra),
    class = c("levcost_system", "levcost"))
}

#' @noRd
.syscost_supply <- function(scen, cost, cx, wt, what, units) {
  carrier <- function(p) .syscost_carrier(scen, p)
  sold <- cost$component == "export"
  parts <- list()
  del <- numeric()
  left <- list()
  mixed <- character()
  for (y in sort(unique(wt$year))) {
    cy <- cost[cost$year == y & !sold, , drop = FALSE]
    b <- .syscost_year(cx, y)
    q <- b$delivered[match(cx$target, b$nodes)]
    del[as.character(y)] <- q
    mixed <- union(mixed, b$mixed)
    if (!nrow(cy)) next
    r <- .syscost_solve(b, cy, cx$node, carrier, cx$target)
    of_set <- cy
    of_set$value <- cy$value * r$mult * q
    parts[[length(parts) + 1L]] <- of_set[of_set$value != 0, , drop = FALSE]
    rest <- cy
    rest$value <- cy$value * (1 - r$spread)
    left[[length(left) + 1L]] <-
      rest[abs(rest$value) > 1e-6 * pmax(1, abs(cy$value)), , drop = FALSE]
  }
  if (all(del <= 0)) {
    .say("levcost(): ", what, " is not delivered to a demand, an export or ",
         "another process in the solved scenario.")
    return(invisible(NULL))
  }
  if (length(mixed)) {
    .say("levcost(): the products of ", paste(mixed, collapse = ", "),
         " do not convert to one unit; its cost is divided by their numbers.")
  }
  left <- do.call(rbind, left)
  left <- if (is.null(left) || !nrow(left)) NULL else
    .syscost_sum(left, c("year", "process", "component"))
  if (!is.null(left)) {
    .say("levcost(): a cost of ", signif(sum(left$value), 4), " over the ",
         "milestone years is of no delivered commodity; see `$unallocated`.")
  }
  cost <- do.call(rbind, parts)
  .syscost_result(cost, del, wt, what, units, "supply",
                  extra = list(unallocated = left))
}

# The cached entry of a result: one per set of arguments and run of the scenario.
#' @noRd
.levcost_system_cached <- function(scen, comm = NULL, ...) {
  dots <- list(...)
  args <- dots[setdiff(names(dots), .levcost_cache_args)]
  known <- c("scope", "by_region", "discount", "base_year", "levies", "verbose")
  if (length(bad <- setdiff(names(args), known))) {
    warning("levcost(): not used for the cost of a system: ",
            paste(bad, collapse = ", "), ".", call. = FALSE)
    args <- args[intersect(names(args), known)]
  }
  compute <- function() do.call(.levcost_system, c(list(scen, comm = comm), args))
  run_id <- if (isFALSE(dots[["cache"]]) || is.null(.object_store_dir(scen))) NULL else
    .levcost_scen_run_id(scen)
  if (is.null(run_id)) return(compute())
  dir <- .levcost_cache_dir(scen, dots[["cache_dir"]])
  keyed <- args[setdiff(names(args), "verbose")]
  key <- rlang::hash(list(engine = "levcost/system", ver = 1L, run = run_id,
                          comm = comm, args = keyed[order(names(keyed))]))
  if (!isTRUE(dots[["force"]])) {
    hit <- .levcost_cache_read(dir, "system", key, verbose = FALSE)
    if (!is.null(hit)) return(hit)
  }
  res <- compute()
  if (!is.null(res)) {
    .levcost_cache_write(dir, "system", key, res, class = "scenario",
                         method = "ex-post")
  }
  res
}

#' @method print levcost_system
#' @export
print.levcost_system <- function(x, ...) {
  num <- function(v) vapply(v, function(k) format(
    signif(k, 5), big.mark = ",", scientific = FALSE, trim = TRUE), character(1))
  unit <- x$units$costs
  if (nzchar(x$units$activity)) unit <- paste0(unit, "/", x$units$activity)
  if (nzchar(unit)) unit <- paste0(" ", unit)
  cat("levcost: ", switch(x$scope, total = "total cost of the system",
    system = "cost of the system per unit delivered",
    supply = "average cost of supply"), "\n", sep = "")
  cat("  ", if (x$scope == "total") "Scenario:    " else "Commodity:   ",
      names(x$levcost_npv), "\n", sep = "")
  if (!is.null(x$region)) cat("  Region:      ", x$region, "\n", sep = "")
  cat("  Discounted:  ", num(x$levcost_npv), unit, "\n", sep = "")
  b <- x$cost_breakdown_npv
  cat("  Components:  ", paste(b$component, num(b$value), collapse = ", "),
      "\n", sep = "")
  y <- x$levcost
  cat("  Years:       ", paste0(y$year, ": ", num(y$levcost), collapse = ", "),
      "\n", sep = "")
  invisible(x)
}

# Fill of the cost components, in the colours of the energypal `costs` palette
# where it is installed.
#' @noRd
.system_fill_scale <- function(components) {
  pal <- c(eac = "Annualised", fixom = "FixedOM", varom = "VariableOM",
           retirement = "Decommissioning", input = "Fuel", import = "Imports",
           export = "Exports", trade = "Network", tax = "Taxes",
           subsidy = "Subsidies", emission = "Carbon", user = "Other",
           unserved = "Penalty")
  col <- c(eac = "#2E6399", fixom = "#5B9BD5", varom = "#A9CCEB",
           retirement = "#6F5A8A", input = "#C55A11", import = "#BF9000",
           export = "#F2CC5C", trade = "#00897B", tax = "#7030A0",
           subsidy = "#70AD47", emission = "#3A3A3A", user = "#A6A6A6",
           shortfall = "#E377C2", unserved = "#D7191C")
  if (requireNamespace("energypal", quietly = TRUE)) {
    k <- tryCatch(.carrier_match(unname(pal), "costs"),
                  error = function(e) rep(NA_character_, length(pal)))
    col[names(pal)[!is.na(k)]] <- k[!is.na(k)]
  }
  col <- col[components]
  col[is.na(col)] <- "#8C8C8C"
  lab <- .levcost_comp_labels[components]
  lab[is.na(lab)] <- components[is.na(lab)]
  ggplot2::scale_fill_manual(values = stats::setNames(col, components),
                             labels = stats::setNames(lab, components),
                             name = "Component",
                             guide = ggplot2::guide_legend(reverse = TRUE))
}

.system_title <- function(x) switch(x$scope, total = "Total cost",
  system = "Cost of the system per unit", supply = "Average cost of supply")

# What the axis of a result measures, with its unit.
#' @noRd
.system_axis_label <- function(x) {
  what <- if (x$scope == "total") "Cost" else "Cost per unit"
  u <- x$units$costs
  if (nzchar(u) && nzchar(x$units$activity)) u <- paste0(u, "/", x$units$activity)
  if (nzchar(u)) paste0(what, " [", u, "]") else what
}

#' @exportS3Method ggplot2::autoplot
autoplot.levcost_system <- function(object, type = c("components", "npv", "totals"),
                                    cost_unit = NULL, ...) {
  check_package("ggplot2")
  type <- match.arg(type)
  object <- .levcost_in_unit(object, cost_unit)
  d <- if (type == "npv") transform(object$cost_breakdown_npv, x = "discounted") else
    transform(object$cost_breakdown, x = as.character(year))
  if (type == "totals") {
    d <- .syscost_sum(d[!is.na(d$value), , drop = FALSE], "x")
  } else {
    d <- d[!is.na(d$value) & d$value != 0, , drop = FALSE]
    cps <- unique(as.character(d$component))
    cps <- c(intersect(.SYSTEM_COMPONENT_ORDER, cps),
             setdiff(cps, .SYSTEM_COMPONENT_ORDER))
    d$component <- factor(d$component, levels = cps)
  }
  if (!nrow(d)) {
    .emit("No cost breakdown data available.")
    return(invisible(NULL))
  }
  title <- paste0(.system_title(object), ": ", names(object$levcost_npv),
                  if (!is.null(object$region)) paste0(", ", object$region))
  p <- if (type == "totals") {
    ggplot2::ggplot(d, ggplot2::aes(.data$x, .data$value)) +
      ggplot2::geom_col(fill = "#4E79A7")
  } else {
    ggplot2::ggplot(d, ggplot2::aes(.data$x, .data$value, fill = .data$component)) +
      ggplot2::geom_col(position = .levcost_stack()) +
      .system_fill_scale(cps)
  }
  p + ggplot2::labs(title = title, x = NULL, y = .system_axis_label(object)) +
    theme_energyRt()
}
