# Commodity balance of a solved scenario.
#
# `eqBal` is two-term -- vBalance = vOutTot - vInpTot -- and every detail sits
# one layer below it, in eqOutTot / eqInpTot. Both layers are exported
# variables on the same (comm, region, year, timeslice) domain, so a balance is
# READ and signed rather than recomputed: getData() supplies the rows (and the
# timeslice roll-up, with the same weight ratio the equation applies through
# pTimesliceAgg), and the variable catalogue's `role` supplies the sign.

# The eqOutTot / eqInpTot components, keyed by the gate map each contributes
# on. One list, read by commodity_balance() and by verify_solution()'s
# flow-total check, so the two cannot name different sets.
.balance_components <- function() {
  list(
    out = c(mDummyImport = "vDummyImport", mSupOutTot = "vSupOutTot",
            mEmsFuelTot = "vEmsFuelTot", mAggOut = "vAggOutTot",
            mTechOutTot = "vTechOutTot", mStorageOutTot = "vStorageOutTot",
            mImport = "vImportTot", mvTradeIrAOutTot = "vTradeIrAOutTot"),
    inp = c(mvDemInp = "vDemInp", mDummyExport = "vDummyExport",
            mTechInpTot = "vTechInpTot", mStorageInpTot = "vStorageInpTot",
            mExport = "vExportTot", mvTradeIrAInpTot = "vTradeIrAInpTot")
  )
}

# The declared role decides the sign -- the rule .mix_sign() applies to a mix.
# An unknown variable keeps its sign rather than being dropped: a name absent
# from the catalogue is a catalogue gap, not a zero flow.
.balance_roles <- function(v) {
  role <- vapply(as.character(v), function(x) {
    tryCatch(.variables[[x]]$role, error = function(e) NULL) %||% NA_character_
  }, character(1), USE.NAMES = FALSE)
  list(role = role, sign = ifelse(!is.na(role) & role == "sink", -1, 1))
}

# The zero-row result, with the columns the arguments would have produced.
.balance_schema <- function(by = c("region", "year", "timeslice"),
                            group = FALSE) {
  d <- data.frame(scenario = character(), name = character(),
                  group = character(), process = character(),
                  partner = character(), comm = character(),
                  region = character(), year = integer(),
                  timeslice = character(), role = character(),
                  in_balance = logical(), value = numeric(),
                  stringsAsFactors = FALSE)
  drop <- setdiff(c("region", "year", "timeslice"), by)
  if (isTRUE(group)) drop <- c(drop, "name", "process", "partner")
  d[, setdiff(names(d), drop), drop = FALSE]
}
# ---- the layer below each total -------------------------------------------
#
# Each `...Tot` variable with the members its own equation sums, the column
# that names the process in each member, and the group every row of it falls
# in. `vImportTot` / `vExportTot` hold two kinds of member: the interregional
# flow, keyed by route, and the rest-of-world flow.
.balance_members <- function() {
  list(
    vTechOutTot = list(vars = c(vTechOut = "tech", vTechAOut = "tech")),
    vTechInpTot = list(vars = c(vTechInp = "tech", vTechAInp = "tech")),
    vStorageOutTot = list(vars = c(vStorageOut = "stg", vStorageAOut = "stg")),
    vStorageInpTot = list(vars = c(vStorageInp = "stg", vStorageAInp = "stg")),
    vSupOutTot = list(vars = c(vSupOut = "sup")),
    vImportTot = list(vars = c(vImportRow = "imp"), route = "dst"),
    vExportTot = list(vars = c(vExportRow = "expp"), route = "src"),
    vTradeIrAOutTot = list(vars = c(vTradeIrAOut = "trade")),
    vTradeIrAInpTot = list(vars = c(vTradeIrAInp = "trade"))
  )
}

.balance_group <- function(v) {
  v <- as.character(v)
  g <- rep(NA_character_, length(v))
  g[grepl("^vTech", v)] <- "technology"
  g[grepl("^vStorage", v)] <- "storage"
  g[grepl("^vSup", v)] <- "supply"
  g[v %in% c("vImportTot", "vExportTot", "vTradeIr")] <- "trade"
  g[v %in% c("vImportRow", "vExportRow")] <- "row_trade"
  g[grepl("^vTradeIrA", v)] <- "trade_aux"
  g[v == "vDemInp"] <- "demand"
  g[grepl("^vDummy", v)] <- "dummy"
  g[v == "vEmsFuelTot"] <- "emissions"
  g[v == "vAggOutTot"] <- "aggregate"
  g[v %in% c("vOutTot", "vInpTot")] <- "total"
  g
}

.balance_cols <- function() {
  c("scenario", "name", "group", "process", "partner", "comm", "region",
    "year", "timeslice", "role", "in_balance", "value")
}

# A name the scenario does not hold is an error, not an empty balance.
.balance_known <- function(object, commodity, flt,
                           fun = "commodity_balance") {
  sets <- tryCatch(object@modInp@sets, error = function(e) NULL)
  if (!length(sets)) return(invisible())
  geo <- tryCatch(unlist(.scen_geo_hierarchy(object)$members, use.names = FALSE),
                  error = function(e) NULL)
  cal <- tryCatch(names(.timeslice_rank_map(object@settings@calendar)),
                  error = function(e) NULL)
  has <- list(commodity = sets$comm, region = c(sets$region, geo),
              year = sets$year, timeslice = c(sets$timeslice, cal),
              wyear = sets$wyear)
  got <- c(list(commodity = commodity), flt)
  if (identical(got$wyear, "mean")) got$wyear <- NULL
  for (k in intersect(names(got), names(has))) {
    all_k <- unique(as.character(has[[k]]))
    if (!length(all_k)) next
    bad <- setdiff(as.character(got[[k]]), all_k)
    if (length(bad)) {
      stop(fun, "(): `", k, "` \"", paste(bad, collapse = "\", \""),
           "\" is not in scenario '", object@name, "'. It holds: ",
           paste(utils::head(all_k, 12), collapse = ", "),
           if (length(all_k) > 12) ", ..." else "", ".", call. = FALSE)
    }
  }
  invisible()
}

# One getData() read, NULL when it holds nothing. The filters travel as set
# arguments, and only when given: a NULL `region` must mean "every region".
.balance_get <- function(object, vars, commodity, flt, timeframe) {
  arg <- c(list(object, vars, merge = TRUE, process = FALSE,
                timeframe = timeframe), flt)
  if (!is.null(commodity)) arg$comm <- commodity
  d <- tryCatch(do.call(getData, arg), error = function(e) NULL)
  if (is.null(d) || !NROW(d) || !all(c("name", "value") %in% names(d))) {
    return(NULL)
  }
  as.data.frame(d, stringsAsFactors = FALSE)
}

# Bring the rows of one variable to the timeslices of the balance cells: a
# process may run on finer slices than its commodity, and its total is then
# the weighted sum eqTechInpTot and its siblings write with pTimesliceAgg --
# the roll-up getData() applies. `d` carries the variable in `name`, which is
# where the rule is read.
.balance_to_slices <- function(object, d, slices) {
  if (is.null(d) || !nrow(d) || !length(slices)) return(d)
  d <- as.data.frame(d, stringsAsFactors = FALSE)
  if (all(as.character(d$timeslice) %in% slices)) return(d)
  cal <- tryCatch(object@settings@calendar, error = function(e) NULL)
  rk <- if (is.null(cal)) NULL else .timeslice_rank_map(cal)
  rk <- unique(stats::na.omit(unname(rk[slices])))
  if (length(rk)) {
    ycal <- tryCatch(getYearCalendars(object), error = function(e) NULL)
    d <- dplyr::distinct(dplyr::bind_rows(lapply(rk, function(r)
      as.data.frame(.aggregate_timeframe_df(d, cal, r, ycal),
                    stringsAsFactors = FALSE))))
  }
  d <- as.data.frame(d, stringsAsFactors = FALSE)
  d[as.character(d$timeslice) %in% slices, , drop = FALSE]
}

# A parameter's value at each row of `d`, `default` where it declares none.
# A key the parameter leaves entirely unset is not joined on.
.balance_param <- function(object, param, d, keys, default = 1) {
  p <- tryCatch(getData(object, param, merge = TRUE, process = FALSE), error = function(e) NULL)
  out <- rep(default, nrow(d))
  if (is.null(p) || !NROW(p) || !("value" %in% names(p))) return(out)
  p <- as.data.frame(p, stringsAsFactors = FALSE)
  k <- intersect(keys, names(p))
  k <- k[vapply(k, function(x) !all(is.na(p[[x]])), logical(1))]
  if (!length(k)) return(rep(as.numeric(p$value[1]), nrow(d)))
  key <- function(x) do.call(paste, c(lapply(k, function(z) as.character(x[[z]])),
                                      sep = "\r"))
  v <- as.numeric(p$value)[match(key(d), key(p))]
  v[is.na(v)] <- default
  # an efficiency carries the weather factor the model code multiplies it by
  if (!is.null(.WEFF_BASE[[param]])) {
    v <- v * .weff_factor(function(nm) .gds(object, nm), param, as.data.frame(d))
  }
  v
}

# Interregional flow on one side of the balance. The destination is credited
# `pTradeIrEff * vTradeIr` and the source debited the whole `vTradeIr`
# (eqImportTot / eqExportTot), so the efficiency is applied at the native
# timeslice and the product rolled up, not the other way round.
.balance_routes <- function(object, commodity, flt, slices, end,
                            losses = FALSE) {
  f <- flt[setdiff(names(flt), c("region", "timeslice"))]
  if (!is.null(flt$region)) f[[end]] <- flt$region
  v <- .balance_get(object, "vTradeIr", commodity, f, "highest")
  key <- c("trade", "src", "dst", "year", "timeslice")
  if (is.null(v) || !all(key %in% names(v))) return(NULL)
  v <- v[, c("scenario", "name", "comm", key, "value"), drop = FALSE]
  other <- setdiff(c("src", "dst"), end)
  shape <- function(v, loss) {
    v <- .balance_to_slices(object, v, slices)
    if (is.null(v) || !nrow(v)) return(NULL)
    data.frame(scenario = v$scenario, name = v$name, process = v$trade,
               partner = v[[other]], comm = v$comm, region = v[[end]],
               year = v$year, timeslice = v$timeslice,
               value = as.numeric(v$value), loss = loss,
               stringsAsFactors = FALSE)
  }
  v$value <- as.numeric(v$value)
  if (!identical(end, "dst")) return(shape(v, FALSE))
  eff <- .balance_param(object, "pTradeIrEff", v, key)
  if (!losses) {
    v$value <- v$value * eff
    return(shape(v, FALSE))
  }
  # the whole flow, and beside it what the line keeps: the two add up to the
  # term eqImportTot credits
  l <- v
  l$value <- -(1 - eff) * v$value
  rbind(shape(v, FALSE), shape(l[l$value != 0, , drop = FALSE], TRUE))
}

# Losses inside a store, which the balance does not see: it holds what a
# store takes and what it returns, not what happens between the two. Each row
# is named by the variable it is computed from and is negative.
#   charge     (1 - pStorageInpEff) * vStorageInp
#   discharge  (1 / pStorageOutEff - 1) * vStorageOut
#   standing   (1 - pStorageStgEff ^ pTimesliceShare) * vStorageLevel, the
#              level being the one eqStorageLevel carries into the slice
# A store that holds another commodity than the one it is charged with or
# returns is left out: its efficiencies are then conversion factors.
.balance_memo <- function(object, commodity, flt, slices) {
  fm <- flt[setdiff(names(flt), "timeslice")]
  # a loss may fall in a slice with no flow of the commodity, so the rows are
  # kept on every slice of the levels the balance is on, not on its cells
  cal <- tryCatch(object@settings@calendar, error = function(e) NULL)
  if (!is.null(cal)) {
    rk <- .timeslice_rank_map(cal)
    slices <- names(rk)[rk %in% unique(stats::na.omit(unname(rk[slices])))]
    if (!is.null(flt$timeslice)) slices <- intersect(slices, flt$timeslice)
  }
  cols <- c("scenario", "name", "process", "comm", "region", "year",
            "timeslice", "value")
  key <- c("stg", "comm", "region", "year", "timeslice")
  out <- list()
  skipped <- character(0)
  add <- function(d, name, proc) {
    d <- d[is.finite(d$value) & d$value != 0, , drop = FALSE]
    if (!nrow(d)) return(invisible())
    d <- d[, intersect(c("scenario", "name", proc, "comm", "region", "year",
                         "timeslice", "value"), names(d)), drop = FALSE]
    d <- .balance_to_slices(object, d, slices)
    if (!nrow(d)) return(invisible())
    d$process <- as.character(d[[proc]])
    d$name <- name
    out[[length(out) + 1L]] <<- d[, cols, drop = FALSE]
  }

  si <- .balance_get(object, "vStorageInp", commodity, fm, "highest")
  so <- .balance_get(object, "vStorageOut", commodity, fm, "highest")
  ok <- function(d) !is.null(d) && all(key %in% names(d))
  stgs <- unique(c(if (ok(si)) as.character(si$stg),
                   if (ok(so)) as.character(so$stg)))
  if (length(stgs)) {
    lv <- .balance_get(object, "vStorageLevel", NULL, c(fm, list(stg = stgs)),
                       "highest")
    if (ok(lv)) {
      lv <- lv[as.character(lv$stg) %in% stgs, , drop = FALSE]
      skipped <- unique(as.character(lv$stg)[!(as.character(lv$comm) %in%
                                                 commodity)])
    }
    if (ok(si)) {
      d <- si[!(as.character(si$stg) %in% skipped), , drop = FALSE]
      d$value <- -(1 - .balance_param(object, "pStorageInpEff", d, key)) *
        as.numeric(d$value)
      add(d, "vStorageInp", "stg")
    }
    if (ok(so)) {
      d <- so[!(as.character(so$stg) %in% skipped), , drop = FALSE]
      d$value <- -(1 / .balance_param(object, "pStorageOutEff", d, key) - 1) *
        as.numeric(d$value)
      add(d, "vStorageOut", "stg")
    }
    if (ok(lv)) {
      d <- lv[!(as.character(lv$stg) %in% skipped), , drop = FALSE]
      eff <- .balance_param(object, "pStorageStgEff", d, key)
      if (nrow(d) && any(eff != 1)) {
        d <- .balance_carried_level(object, d)
        eff <- .balance_param(object, "pStorageStgEff", d, key)
        sh <- .balance_param(object, "pTimesliceShare", d, "timeslice")
        d$value <- -(1 - eff^sh) * as.numeric(d$value)
        # a level is a snapshot and its loss a flow: rolled up as one
        d$name <- "vStorageInp"
        add(d, "vStorageLevel", "stg")
      }
    }
  }

  d <- if (length(out)) do.call(rbind, out) else NULL
  if (!is.null(d)) {
    d$partner <- NA_character_
    rownames(d) <- NULL
  }
  list(rows = d, skipped = skipped)
}

# eqStorageLevel decays the level of the PREVIOUS slice: level(t) holds
# pStorageStgEff(t) ^ share(t) * level(tp). Each row of `d` is moved to the
# slice it is carried into, so the loss is the equation's own term.
.balance_carried_level <- function(object, d) {
  m <- tryCatch(as.data.frame(get_data_slot(
    object@modInp@parameters[["meqStorageLevel"]], optional = TRUE)),
    error = function(e) NULL)
  need <- c("stg", "comm", "region", "year", "timeslicep", "timeslice")
  if (is.null(m) || !nrow(m) || !all(need %in% names(m))) return(d)
  k <- c("stg", "comm", "region", "year")
  id <- function(x, ts) do.call(paste, c(lapply(k, function(z)
    as.character(x[[z]])), list(as.character(ts)), sep = "\r"))
  to <- as.character(m$timeslice)[match(id(d, d$timeslice),
                                        id(m, m$timeslicep))]
  d <- d[!is.na(to), , drop = FALSE]
  d$timeslice <- to[!is.na(to)]
  d
}

# The members of the totals present in `base`, one row per process and cell,
# unsigned. A total with no member layer is returned as it is.
.balance_expand <- function(object, base, commodity, flt, losses = FALSE) {
  mem <- .balance_members()
  fm <- flt[setdiff(names(flt), "timeslice")]
  cols <- c("scenario", "name", "process", "partner", "comm", "region", "year",
            "timeslice", "value", "total", "loss")
  out <- list()
  for (tot in unique(as.character(base$name))) {
    m <- mem[[tot]]
    if (is.null(m)) {
      b <- base[base$name == tot, , drop = FALSE]
      b$process <- NA_character_
      b$partner <- NA_character_
      b$total <- tot
      b$loss <- FALSE
      out[[length(out) + 1L]] <- b[, cols, drop = FALSE]
      next
    }
    slices <- unique(as.character(base$timeslice[base$name == tot]))
    for (v in names(m$vars)) {
      d <- .balance_get(object, v, commodity, fm, "highest")
      pc <- m$vars[[v]]
      if (is.null(d) || !(pc %in% names(d))) next
      d <- d[, intersect(c("scenario", "name", pc, "comm", "region", "year",
                           "timeslice", "value"), names(d)), drop = FALSE]
      d <- .balance_to_slices(object, d, slices)
      if (!nrow(d)) next
      d$process <- as.character(d[[pc]])
      d$partner <- NA_character_
      d$total <- tot
      d$loss <- FALSE
      out[[length(out) + 1L]] <- d[, cols, drop = FALSE]
    }
    if (!is.null(m$route)) {
      d <- .balance_routes(object, commodity, fm, slices, m$route, losses)
      if (!is.null(d) && nrow(d)) {
        d$total <- tot
        out[[length(out) + 1L]] <- d[, cols, drop = FALSE]
      }
    }
  }
  if (!length(out)) return(NULL)
  d <- do.call(rbind, out)
  rownames(d) <- NULL
  d
}

# Largest gap, per total, between a total and the sum of its members.
.balance_gap <- function(base, d) {
  key <- c("comm", "region", "year", "timeslice")
  id <- function(x, nm) do.call(paste, c(list(nm), lapply(key, function(k)
    as.character(x[[k]])), sep = "\r"))
  a <- tapply(as.numeric(base$value), id(base, base$name), sum)
  b <- tapply(as.numeric(d$value), id(d, d$total), sum)
  all_id <- union(names(a), names(b))
  av <- a[all_id]; av[is.na(av)] <- 0
  bv <- b[all_id]; bv[is.na(bv)] <- 0
  gap <- abs(av - bv)
  tot <- sub("\r.*$", "", all_id)
  scale <- pmax(1, tapply(abs(av), tot, max)[tot])
  r <- tapply(gap / scale, tot, max)
  r[r > 1e-6]
}

# The rows of the finest geoframe level present.
.balance_one_level <- function(object, d) {
  hier <- tryCatch(.scen_geo_hierarchy(object), error = function(e) NULL)
  if (is.null(hier) || length(hier$levels) < 2L) return(d)
  here <- unique(as.character(d$region))
  for (lv in rev(hier$levels)) {
    m <- intersect(here, as.character(hier$members[[lv]]))
    if (length(m)) return(d[as.character(d$region) %in% m, , drop = FALSE])
  }
  d
}

# The solver's vBalance on the cells of the result, beside the sum of the rows
# that enter the balance. A cell the solver exports no vBalance for is zero.
.balance_check <- function(object, d, commodity, flt, timeframe, by) {
  cell <- intersect(c("scenario", "comm", by), names(d))
  key <- function(x) do.call(paste, c(lapply(cell, function(k)
    as.character(x[[k]])), sep = "\r"))
  ck <- key(d)
  out <- d[!duplicated(ck), cell, drop = FALSE]
  inb <- d$in_balance
  out$balance <- as.numeric(tapply(d$value[inb], factor(ck[inb], unique(ck)),
                                   sum))
  out$balance[is.na(out$balance)] <- 0
  vb <- .balance_get(object, "vBalance", commodity, flt, timeframe)
  out$vBalance <- 0
  if (!is.null(vb)) {
    for (k in setdiff(cell, names(vb))) vb[[k]] <- NA
    if (!("region" %in% by) && "region" %in% names(vb)) {
      vb <- .balance_one_level(object, vb)
    }
    s <- tapply(as.numeric(vb$value), key(vb), sum)
    v <- s[key(out)]
    out$vBalance[!is.na(v)] <- v[!is.na(v)]
  }
  out$residual <- out$balance - out$vBalance
  rownames(out) <- NULL
  out
}

# Sum over the dimensions not kept. `region` is summed on one geoframe level
# only: getData() returns every level a nested model reports.
.balance_aggregate <- function(object, d, by, keep, force = FALSE,
                               partner = TRUE) {
  drop <- setdiff(c("region", "year", "timeslice"), by)
  if (!nrow(d) || (!force && !length(drop) && identical(keep, names(d)))) {
    return(d)
  }
  if ("region" %in% drop) {
    d <- .balance_one_level(object, d)
    # a flow between two of the regions summed is internal to the total
    if ("partner" %in% names(d)) {
      inside <- !is.na(d$partner) & d$partner %in% unique(as.character(d$region))
      d$role[inside] <- "loss"
      d$partner <- NA_character_
    }
  }
  if (!partner && "partner" %in% names(d)) d$partner <- NA_character_
  grp <- setdiff(keep, c(drop, "value"))
  r <- d |>
    dplyr::group_by(dplyr::across(dplyr::all_of(grp))) |>
    dplyr::summarise(value = sum(value), .groups = "drop")
  as.data.frame(r, stringsAsFactors = FALSE)
}

# One row per cell, one column per variable, process or group.
.balance_wide <- function(d, by, check = NULL) {
  cell <- intersect(c("scenario", "comm", by), names(d))
  lab <- if ("name" %in% names(d)) as.character(d$name) else as.character(d$group)
  for (k in intersect(c("process", "partner"), names(d))) {
    has <- !is.na(d[[k]])
    lab[has] <- paste(lab[has], d[[k]][has], sep = ".")
  }
  twin <- tapply(as.character(d$role), lab, function(x) length(unique(x)) > 1L)
  mark <- twin[lab] | d$role == "loss"
  lab[mark] <- paste(lab[mark], d$role[mark], sep = ".")
  ck <- do.call(paste, c(d[, cell, drop = FALSE], sep = "\r"))
  rows <- unique(ck)
  colsn <- unique(lab)
  m <- matrix(0, length(rows), length(colsn), dimnames = list(NULL, colsn))
  s <- tapply(d$value, list(factor(ck, rows), factor(lab, colsn)), sum)
  m[!is.na(s)] <- s[!is.na(s)]
  inb <- tapply(d$in_balance, factor(lab, colsn), all)
  out <- d[match(rows, ck), cell, drop = FALSE]
  out <- cbind(out, as.data.frame(m[, inb, drop = FALSE], check.names = FALSE))
  out$balance <- rowSums(m[, inb, drop = FALSE])
  if (!is.null(check) && nrow(check) == nrow(out)) {
    out$vBalance <- check$vBalance
    out$residual <- out$balance - out$vBalance
  }
  if (any(!inb)) {
    out <- cbind(out, as.data.frame(m[, !inb, drop = FALSE], check.names = FALSE))
  }
  rownames(out) <- NULL
  out
}

# ---- the balance rows of the written matrix -------------------------------
#
# The rows a matrix-route run wrote for eqBal and its siblings, entry by
# entry, with the solved level of each column beside its coefficient. The
# matrix is shown as written: a variable the writer substituted is not a
# column, and the rows carry what stands for it.
.balance_matrix <- function(object, commodity, flt, run = NULL) {
  dir <- tryCatch(.matrix_check_dir(object, run), error = function(e) {
    stop(sub("^check_matrix\\(\\)", "commodity_balance(view = \"matrix\")",
             conditionMessage(e)), call. = FALSE)
  })
  need <- fp(dir, c("model_row_index.parquet", "model_col_index.parquet",
                    "model_codes.csv", "model_dim_names.csv"))
  if (any(!file.exists(need))) {
    stop("commodity_balance(view = \"matrix\"): ",
         paste(basename(need[!file.exists(need)]), collapse = ", "),
         " not found in ", dir, call. = FALSE)
  }
  f <- .mps_plain(dir)
  if (is.null(f)) {
    stop("commodity_balance(view = \"matrix\"): model.mps not found in ", dir,
         call. = FALSE)
  }
  if (isTRUE(attr(f, "tmp"))) on.exit(unlink(f), add = TRUE)
  codes <- utils::read.csv(need[3], stringsAsFactors = FALSE)
  lab <- function(x) as.character(codes$label)[match(x, codes$code)]
  dims <- c("comm", "region", "year", "timeslice", "wyear")
  eqs <- c("eqBal", "eqBalLo", "eqBalUp", "eqBalFx", "eqOutTot", "eqInpTot")

  ri <- as.data.frame(arrow::read_parquet(need[1]), stringsAsFactors = FALSE)
  ri <- ri[ri$symbol %in% eqs, , drop = FALSE]
  ri$symbol <- as.character(ri$symbol)
  ix <- intersect(paste0("i", seq_along(dims)), names(ri))
  ix <- ix[vapply(ix, function(k) !all(is.na(ri[[k]])), logical(1))]
  # the names of a row's dimensions, where the run recorded them; else the
  # order the equations declare
  rd <- fp(dir, "model_row_dim_names.csv")
  rd <- if (file.exists(rd)) utils::read.csv(rd, stringsAsFactors = FALSE) else NULL
  cell <- character()
  for (s in unique(ri$symbol)) {
    w <- which(ri$symbol == s)
    ds <- if (is.null(rd)) character() else
      as.character(rd$dim[rd$symbol == s][order(rd$position[rd$symbol == s])])
    if (!length(ds) || !all(ds %in% dims)) ds <- dims[seq_along(ix)]
    for (k in seq_along(ds)) {
      col <- paste0("i", k)
      if (!(col %in% names(ri))) next
      if (!(ds[k] %in% names(ri))) ri[[ds[k]]] <- NA_character_
      ri[[ds[k]]][w] <- lab(ri[[col]][w])
    }
    cell <- union(cell, ds)
  }
  if (!length(cell)) cell <- dims[seq_along(ix)]
  cell <- intersect(dims, cell)
  for (k in setdiff(cell, names(ri))) ri[[k]] <- NA_character_
  keep <- ri$comm %in% commodity
  for (k in intersect(names(flt), cell)) {
    if (identical(k, "wyear") && identical(flt[[k]], "mean")) next
    keep <- keep & ri[[k]] %in% as.character(flt[[k]])
  }
  ri <- ri[keep, , drop = FALSE]
  for (k in setdiff(c("ired", "bcol", "bcoef"), names(ri))) ri[[k]] <- NA
  cols <- c("equation", cell, "sense", "rhs", "written", "variable", "index",
            "coef", "level", "activity")
  if (!nrow(ri)) {
    out <- as.data.frame(stats::setNames(
      lapply(cols, function(k) if (k %in% c("rhs", "coef", "level", "activity"))
        numeric() else character()), cols), stringsAsFactors = FALSE)
    return(out)
  }
  ri$written <- ifelse(!is.na(ri$ired), "row",
                       ifelse(!is.na(ri$bcol), "bound", "substituted"))

  ci <- as.data.frame(arrow::read_parquet(need[2]), stringsAsFactors = FALSE)
  jred <- if ("jred" %in% names(ci)) ci$jred else ci$j
  dn <- utils::read.csv(need[4], stringsAsFactors = FALSE)

  # the entries of the rows kept as rows, and their right-hand sides
  sec <- .mps_sections(f)
  rows <- .mps_section(f, sec, "ROWS")
  obj_name <- rows$V2[rows$V1 == "N"][1]
  rm(rows)
  rw <- ri[ri$written == "row", , drop = FALSE]
  cc <- .mps_columns(f, sec, obj_name)
  cc <- cc[!cc$obj & cc$i %in% (rw$ired - 1L), ]
  ent <- data.frame(row = match(cc$i + 1L, ri$ired),
                    col = match(cc$j + 1L, jred), coef = cc$val)
  rm(cc)
  rhs <- .mps_section(f, sec, "RHS")
  if (!is.null(rhs) && nrow(rhs)) {
    r1 <- data.frame(r = rhs[[2]], v = rhs[[3]], stringsAsFactors = FALSE)
    if (ncol(rhs) > 4L) {
      two <- !is.na(rhs[[5]])
      r1 <- rbind(r1, data.frame(r = rhs[[4]][two], v = rhs[[5]][two],
                                 stringsAsFactors = FALSE))
    }
    v <- suppressWarnings(as.numeric(r1$v))[match(ri$ired - 1L, .mps_id(r1$r))]
    ri$rhs[!is.na(v)] <- v[!is.na(v)]
  }
  # a row written as a bound on one column
  bd <- which(ri$written == "bound")
  if (length(bd)) {
    ent <- rbind(ent, data.frame(row = bd, col = match(ri$bcol[bd], ci$j),
                                 coef = as.numeric(ri$bcoef[bd])))
  }
  # a row with no entry left is listed once, so that it is not lost
  none <- setdiff(seq_len(nrow(ri)), ent$row)
  if (length(none)) {
    ent <- rbind(ent, data.frame(row = none, col = NA_integer_, coef = NA_real_))
  }

  ent$variable <- as.character(ci$symbol)[ent$col]
  ent$index <- NA_character_
  ent$level <- NA_real_
  # a column is one weather year's, so the levels are read with the weather
  # years apart, whatever `wyear` selects among the rows
  arg0 <- list(object, merge = TRUE, process = FALSE, wyear = NULL)
  for (sym in unique(stats::na.omit(ent$variable))) {
    w <- which(ent$variable == sym)
    d <- dn$dim[dn$symbol == sym][order(dn$position[dn$symbol == sym])]
    el <- lapply(seq_along(d), function(k)
      lab(ci[[paste0("i", k)]][ent$col[w]]))
    ent$index[w] <- if (length(d)) do.call(paste, c(lapply(seq_along(d),
      function(k) paste0(d[k], "=", el[[k]])), sep = ", ")) else ""
    sol <- tryCatch(do.call(getData, c(arg0, list(name = sym))),
                    error = function(e) NULL)
    lv <- rep(0, length(w))
    if (!is.null(sol) && NROW(sol) && all(d %in% names(sol)) && length(d)) {
      key <- do.call(paste, c(lapply(d, function(k) as.character(sol[[k]])),
                              sep = "\r"))
      m <- match(do.call(paste, c(el, sep = "\r")), key)
      lv[!is.na(m)] <- as.numeric(sol$value)[m[!is.na(m)]]
    } else if (!is.null(sol) && NROW(sol) && !length(d)) {
      lv[] <- as.numeric(sol$value)[1]
    }
    ent$level[w] <- lv
  }
  ent$activity <- ent$coef * ent$level
  out <- cbind(data.frame(equation = ri$symbol[ent$row],
                          stringsAsFactors = FALSE),
               ri[ent$row, cell, drop = FALSE],
               data.frame(sense = ri$sense[ent$row], rhs = ri$rhs[ent$row],
                          written = ri$written[ent$row],
                          stringsAsFactors = FALSE),
               ent[, c("variable", "index", "coef", "level", "activity")])
  if ("year" %in% names(out)) out$year <- as.integer(out$year)
  out <- out[order(ent$row, -abs(out$activity)), , drop = FALSE]
  rownames(out) <- NULL
  # each row's activity against its right-hand side
  id <- ent$row[order(ent$row, -abs(ent$activity))]
  ch <- cbind(data.frame(equation = ri$symbol, stringsAsFactors = FALSE),
              ri[, cell, drop = FALSE],
              data.frame(sense = ri$sense, rhs = ri$rhs, written = ri$written,
                         stringsAsFactors = FALSE))
  act <- tapply(out$activity, id, sum, na.rm = TRUE)
  ch$activity <- as.numeric(act[as.character(seq_len(nrow(ri)))])
  ch$residual <- ch$activity - ch$rhs
  rownames(ch) <- NULL
  attr(out, "check") <- ch
  attr(out, "dir") <- dir
  out
}

#' Commodity balance of a solved scenario
#'
#' @description
#' The supply and use of one commodity, as the model's own balance equation
#' writes it, with `value` signed so that the rows of a
#' `(comm, region, year, timeslice)` cell sum to that cell's `vBalance`. The
#' arguments choose how far the balance is taken apart (`detail`, `group`,
#' `losses`), over which dimensions it is kept (`by`) and in which shape it
#' is returned (`view`).
#'
#' @details
#' `eqBal` is two-term -- `vBalance = vOutTot - vInpTot` -- and each level of
#' `detail` opens one more layer of it:
#'
#' * `"totals"`: `vOutTot` and `vInpTot`.
#' * `"components"`: the fourteen variables of `eqOutTot` / `eqInpTot`.
#' * `"variables"`: the variables those totals sum, such as `vTechOut` and
#'   `vTechAOut` for `vTechOutTot`, added over the processes.
#' * `"process"`: the same, one row per technology, storage, supply, trade
#'   object or rest-of-world flow, named in `process`; a flow between regions
#'   names the other region in `partner`.
#'
#' Every level sums to the same `vBalance`. The rows are the solver's own
#' output, so the sum reproduces `vBalance` to solver tolerance, and a
#' commodity whose `limtype` is `LO` may legitimately show a surplus. The
#' solver's `vBalance` is returned beside the sum: as the columns `vBalance`
#' and `residual` of the wide view, and as `attr(, "check")` of every result.
#'
#' **Trade.** A flow between regions is one variable, `vTradeIr`, on both
#' sides: the source is debited all of it and the destination credited
#' `pTradeIrEff * vTradeIr`. The import row holds what arrives; with
#' `losses = TRUE` it holds the whole flow, followed by a row of role `"loss"`
#' for what the line keeps. When `region` is not in `by`, a flow between two
#' of the regions summed is internal and, at `detail = "variables"` and
#' `"process"`, only its loss remains; `vImportTot` and `vExportTot` of the
#' coarser levels keep both sides.
#' `vTradeIrAOut` / `vTradeIrAInp` are a corridor's own auxiliary consumption,
#' not the traded commodity.
#'
#' **Losses inside a store** are not part of the balance, which holds what a
#' store takes and what it returns. `losses = TRUE` appends them as rows with
#' `in_balance = FALSE`, named by the variable each is computed from:
#' `vStorageInp` (charging, `1 - pStorageInpEff`), `vStorageOut` (discharging,
#' `1 / pStorageOutEff - 1`), `vStorageLevel` (standing, `1 - pStorageStgEff ^
#' pTimesliceShare` of the level carried into the slice). A store that holds
#' another commodity than this one is left out and named in
#' `attr(, "skipped")`. A technology converts one commodity to another, which
#' is a use of the first, not a loss.
#'
#' **The matrix view** reads the rows a matrix-route run wrote for `eqBal`,
#' `eqBalLo`, `eqBalUp`, `eqBalFx`, `eqOutTot` and `eqInpTot`: one row per
#' entry, with the coefficient, the solved level of the column and their
#' product. The matrix is shown as written. A variable the writer substituted
#' is not a column, so a row carries what stands for it (a capacity in place
#' of a fixed output, a demand in the right-hand side); a row written as a
#' bound on one column has `written = "bound"`, and one that was substituted
#' away is listed without entries. A row belongs to one weather year: `wyear`
#' selects the rows of one, and `"mean"` lists those of every weather year.
#' The whole matrix file is read, which takes memory in proportion to its
#' size; a matrix kept compressed is unpacked to a temporary file first.
#'
#' @param object a solved `scenario`.
#' @param commodity character, the commodity to balance.
#' @param region,year,timeslice optional filters, as in [getData()]. A name
#'   the scenario does not hold is an error, here and in `commodity`.
#' @param timeframe passed to [getData()]: `"highest"` (the default, native
#'   resolution), `"lowest"` (normally `ANNUAL`), `"all"`, or a calendar level
#'   such as `"HOUR"`. A roll-up keeps the identity -- it applies the weight
#'   ratio the equation applies through `pTimesliceAgg`.
#' @param detail `"components"` (default), `"totals"`, `"variables"` or
#'   `"process"`; see Details.
#' @param group logical, sum the rows by type instead of by variable:
#'   `technology`, `storage`, `supply`, `trade`, `row_trade`, `trade_aux`,
#'   `demand`, `dummy`, `emissions`, `aggregate`.
#' @param by the dimensions kept, any of `"region"`, `"year"`, `"timeslice"`;
#'   `NULL` or `character(0)` for one total. Without `"timeslice"` the balance
#'   is read at the coarsest timeframe, since slice values are weighted.
#'   Without `"region"` the regions of one geoframe level are summed. Without
#'   `"year"` the milestone years are added as they are, not weighted by the
#'   length of their periods.
#' @param losses logical, show losses: the line loss of an import as a row of
#'   the balance, and the losses inside stores beside it; see
#'   Details.
#' @param view `"long"`, one row per cell and variable; `"wide"`, one row per
#'   cell and one column per variable, process or group, then `balance`,
#'   `vBalance`, `residual` and the columns that are not part of the balance;
#'   `"matrix"`, the balance rows of the written matrix, which `timeframe`,
#'   `detail`, `group`, `by` and `losses` do not shape.
#' @param wyear `"mean"` (default), the mean over the weather years of the
#'   scenario, or one weather year; see [getData()].
#' @param run for `view = "matrix"`, the run that holds the written matrix,
#'   when it is not the one the scenario was read from.
#'
#' @return For `view = "long"`, a data.frame with `scenario`, `name` (the
#'   variable), `group`, `process`, `partner`, `comm`, the dimensions in `by`,
#'   `role` (`"source"`, `"sink"` or `"loss"`), `in_balance` and `value`,
#'   signed so that the rows with `in_balance = TRUE` sum to `vBalance`; with
#'   `group = TRUE` it has no `name`, `process` or `partner`. For
#'   `view = "wide"`, one row per cell. For `view = "matrix"`, a data.frame
#'   with `equation`, the cell, `sense`, `rhs`, `written`, `variable`, `index`
#'   (the set elements of the column), `coef`, `level` and `activity`.
#'   `attr(, "check")` holds, per cell, the sum of the rows, the solver's
#'   `vBalance` and their difference; for the matrix view, each row's
#'   activity against its right-hand side. A commodity of the scenario with
#'   no flows gives a zero-row data.frame with the same columns.
#'
#' @examples
#' \dontrun{
#' # every hour of one province and milestone
#' b <- commodity_balance(scen, "ELC", region = "R10", year = 2050)
#'
#' # the identity the table is built on
#' attr(b, "check")
#'
#' # the balance of each year in the model's variables, against vBalance
#' commodity_balance(scen, "ELC", detail = "variables", by = "year",
#'                   view = "wide")
#'
#' # every process of one region, with the losses
#' commodity_balance(scen, "ELC", region = "R10", year = 2050,
#'                   detail = "process", by = c("region", "year"),
#'                   losses = TRUE)
#'
#' # the system by type, one row per year
#' commodity_balance(scen, "ELC", detail = "process", group = TRUE,
#'                   by = "year", losses = TRUE, view = "wide")
#'
#' # the rows of the written matrix for one hour
#' commodity_balance(scen, "ELC", region = "R10", year = 2050,
#'                   timeslice = "d001_h12", view = "matrix")
#' }
#' @seealso [energy_balance()] for all energy commodities in one table,
#'   [dual_price()] for the price of the same balance row,
#'   [verify_solution()] for the identity as a check, [check_matrix()] for
#'   the written matrix as a whole, [getMix()] for the generation mix as a
#'   chart.
#' @family solving
#' @export
commodity_balance <- function(object, commodity, region = NULL, year = NULL,
                              timeslice = NULL, timeframe = "highest",
                              detail = c("components", "totals", "variables",
                                         "process"),
                              group = FALSE,
                              by = c("region", "year", "timeslice"),
                              losses = FALSE,
                              view = c("long", "wide", "matrix"),
                              wyear = "mean", run = NULL) {
  given <- c("timeframe", "detail", "group", "by", "losses")[
    c(!missing(timeframe), !missing(detail), !missing(group), !missing(by),
      !missing(losses))]
  detail <- match.arg(detail)
  view <- match.arg(view)
  if (!methods::is(object, "scenario")) {
    stop("commodity_balance() needs a solved `scenario`; got '",
         class(object)[1], "'.", call. = FALSE)
  }
  if (missing(commodity) || !length(commodity) || !is.character(commodity) ||
      any(is.na(commodity)) || any(!nzchar(commodity))) {
    stop("`commodity` names the commodity to balance, as in ",
         "commodity_balance(scen, \"ELC\").", call. = FALSE)
  }
  dims <- c("region", "year", "timeslice")
  by <- unique(as.character(by))
  if (length(bad <- setdiff(by, dims))) {
    stop("`by` keeps any of \"region\", \"year\", \"timeslice\"; got \"",
         paste(bad, collapse = "\", \""), "\".", call. = FALSE)
  }
  by <- intersect(dims, by)
  if (!is.logical(group) || length(group) != 1L || is.na(group)) {
    stop("`group` takes TRUE or FALSE.", call. = FALSE)
  }
  if (!is.logical(losses) || length(losses) != 1L || is.na(losses)) {
    stop("`losses` takes TRUE or FALSE.", call. = FALSE)
  }
  # a slice value is weighted, so the total over slices is read, not summed
  if (!("timeslice" %in% by)) timeframe <- "lowest"
  vars <- if (identical(detail, "totals")) {
    c("vOutTot", "vInpTot")
  } else {
    unname(unlist(.balance_components(), use.names = FALSE))
  }
  flt <- list()
  if (!is.null(region)) flt$region <- region
  if (!is.null(year)) flt$year <- year
  if (!is.null(timeslice)) flt$timeslice <- timeslice
  # several weather years are never added together: the mean year, or one
  if (is.null(wyear) || length(wyear) != 1L || is.na(wyear)) {
    stop("`wyear` takes \"mean\" or one weather year.", call. = FALSE)
  }
  flt$wyear <- wyear
  .balance_known(object, commodity, flt)
  if (identical(view, "matrix")) {
    # the rows are listed as written: the arguments that shape a table do nothing
    if (length(given)) {
      warning("commodity_balance(view = \"matrix\") does not use `",
              paste(given, collapse = "`, `"), "`.", call. = FALSE)
    }
    return(.balance_matrix(object, commodity, flt, run))
  }

  base <- .balance_get(object, vars, commodity, flt, timeframe)
  if (is.null(base)) {
    d <- .balance_schema(by, group)
    return(if (identical(view, "wide")) .balance_wide(d, by) else d)
  }
  for (k in setdiff(c("scenario", "comm", dims), names(base))) base[[k]] <- NA
  base <- base[, c("scenario", "name", "comm", dims, "value"), drop = FALSE]
  base$value <- as.numeric(base$value)

  gap <- NULL
  if (detail %in% c("variables", "process")) {
    d <- .balance_expand(object, base, commodity, flt, losses)
    gap <- .balance_gap(base, d)
    if (length(gap)) {
      warning("commodity_balance(): the member rows do not add up to ",
              paste(names(gap), collapse = ", "),
              "; see attr(, \"residual\").", call. = FALSE)
    }
    # the side of the balance is the total's, whatever the member is
    rl <- .balance_roles(d$total)
    rl$role[d$loss] <- "loss"
    # the partner stays until the regions are summed: it tells an internal flow
    if (identical(detail, "variables")) d$process <- NA_character_
  } else {
    d <- base
    d$process <- NA_character_
    d$partner <- NA_character_
    rl <- .balance_roles(d$name)
    if (losses && identical(detail, "components")) {
      # vImportTot whole, and what the lines keep as a row of its own
      l <- .balance_routes(object, commodity,
                           flt[setdiff(names(flt), "timeslice")],
                           unique(as.character(base$timeslice)), "dst", TRUE)
      l <- if (is.null(l)) NULL else l[l$loss, , drop = FALSE]
      if (!is.null(l) && nrow(l)) {
        l <- stats::aggregate(list(value = l$value),
                              by = l[, c("scenario", "comm", dims)], FUN = sum)
        id <- function(x) do.call(paste, c(lapply(c("comm", dims), function(k)
          as.character(x[[k]])), sep = "\r"))
        i <- match(id(l), id(d[d$name == "vImportTot", , drop = FALSE]))
        l <- l[!is.na(i), , drop = FALSE]
        w <- which(d$name == "vImportTot")[i[!is.na(i)]]
        d$value[w] <- d$value[w] - l$value
        l$name <- "vImportTot"
        l$process <- NA_character_
        l$partner <- NA_character_
        d <- rbind(d, l[, names(d), drop = FALSE])
        rl <- .balance_roles(d$name)
        rl$role[seq_len(nrow(l)) + nrow(d) - nrow(l)] <- "loss"
      }
    }
  }
  d$role <- rl$role
  d$value <- as.numeric(d$value) * rl$sign
  d$group <- .balance_group(d$name)
  d$in_balance <- TRUE
  d <- d[, .balance_cols(), drop = FALSE]
  skipped <- character(0)
  if (losses) {
    memo <- .balance_memo(object, commodity, flt,
                          unique(as.character(base$timeslice)))
    skipped <- memo$skipped
    m <- memo$rows
    if (!is.null(m) && nrow(m)) {
      if (!identical(detail, "process")) m$process <- NA_character_
      m$role <- "loss"
      m$group <- .balance_group(m$name)
      m$in_balance <- FALSE
      d <- rbind(d, m[, .balance_cols(), drop = FALSE])
    }
  }

  keep <- names(d)
  if (group) keep <- setdiff(keep, c("name", "process", "partner"))
  d <- .balance_aggregate(object, d, by, keep,
                          force = detail == "variables" || losses,
                          partner = identical(detail, "process"))

  # one block per cell, sources before sinks, so a cell reads as a balance
  ord <- intersect(c("comm", dims), names(d))
  d <- d[do.call(order, c(lapply(ord, function(k) d[[k]]),
                          list(factor(d$role, levels = c("source", "sink",
                                                         "loss")),
                               d$group),
                          lapply(intersect(c("name", "process", "partner"),
                                           names(d)), function(k) d[[k]]))), ,
         drop = FALSE]
  d <- d[, intersect(.balance_cols(), names(d)), drop = FALSE]
  rownames(d) <- NULL
  check <- .balance_check(object, d, commodity, flt, timeframe, by)
  if (identical(view, "wide")) d <- .balance_wide(d, by, check)
  attr(d, "check") <- check
  if (length(gap)) attr(d, "residual") <- gap
  if (length(skipped)) attr(d, "skipped") <- skipped
  d
}

# ---- energy balance -------------------------------------------------------

#' Energy balance of a solved scenario
#'
#' @description
#' The balances of all energy commodities in one table: production, imports and
#' exports, what each kind of plant takes and gives, losses, final consumption.
#' Rows are frames of the process scale ([getProcessScale()]), columns are
#' frames of the commodity scale ([getCommodityScale()]).
#'
#' @details
#' The rows of [commodity_balance()] are summed over the year and over the
#' processes of a frame. What takes energy is negative, what gives it is
#' positive, and every carrier sums to zero.
#'
#' Besides the flows of the process scale the balance has
#'
#' * `Surplus`: what is produced and not used, `vBalance` with the sign
#'   reversed.
#' * `NetImport`, for a `region`: what arrives from other regions less what is
#'   sent to them. Trade inside the region leaves its losses, in
#'   `Transmission`.
#' * `FromZone`, for a `region`, named after the level of the geoscale: what the
#'   region takes from a commodity that is balanced for a group of regions
#'   (`geoframe` of the commodity), less what it gives to it.
#'
#' **Plants without an energy input.** The energy of wind or sun is not a
#' commodity in most models. With `primary = TRUE` the output of such a plant,
#' less its own use, is counted as production of the plant's carrier and as its
#' input. With `primary = FALSE` the output appears at the plant alone.
#'
#' **Units.** Values in different units are not added: `unit` names the one to
#' convert to. A commodity that cannot be converted can be left out by
#' `commodity`.
#'
#' `print()` shows the table with the carriers in columns, one table per
#' scenario, region and year, with subtotals of supply and of final
#' consumption. The subtotals are not rows of the data.
#'
#' `autoplot()` draws the rows of the table as bars, the carriers in the
#' colours of energypal. Years stand beside each other, scenarios and regions
#' below.
#'
#' @param year,region optional filters. Without `region` the balance is that of
#'   all regions together; each region given has a balance of its own. A region
#'   of a coarser level of the geoscale stands for all regions in it.
#' @param unit character, the unit of the balance, `unit = "PJ"`. Not needed
#'   when all commodities have the same.
#' @param proframe,commframe frames of the process and of the commodity scale,
#'   as in [getData()]; `"process"` and `"comm"` are the objects themselves.
#' @param commodity character, the commodities to include; by default those of
#'   the kind `Energy`.
#' @param primary logical, count the output of plants without an energy input
#'   as production of their carrier; see Details.
#' @param wyear `"mean"` (default), the mean over the weather years of the
#'   scenario, or one weather year.
#'
#' @return A data.frame of class `energy_balance` with `scenario`, `region`
#'   (when asked for), `year`, the columns of `proframe` and `commframe`, `unit`
#'   and `value`. A frame of both scales gives `process.carrier` and
#'   `comm.carrier`.
#'
#' @examples
#' \dontrun{
#' energy_balance(scen, year = 2030, unit = "PJ")
#'
#' # one region, with what it takes from the others
#' energy_balance(scen, year = 2030, region = "R02", unit = "PJ")
#'
#' # plants by fuel, commodities one by one
#' energy_balance(scen, year = 2030, unit = "PJ",
#'                proframe = c("block", "flow", "carrier"), commframe = "comm")
#'
#' # two scenarios as data
#' b <- energy_balance(list(REF = scen, CAP = scen_cap), unit = "PJ")
#' as.data.frame(b)
#'
#' autoplot(b)
#' }
#' @seealso [commodity_balance()] for one commodity in the variables of the
#'   model, [setProcessScale()] to move a process to another row.
#' @family solving
#' @export
energy_balance <- function(object, year = NULL, region = NULL, unit = NULL,
                           proframe = c("block", "flow"), commframe = "carrier",
                           commodity = NULL, primary = TRUE, wyear = "mean") {
  scens <- if (methods::is(object, "scenario")) list(object) else object
  if (!is.list(scens) || !length(scens) ||
      !all(vapply(scens, methods::is, NA, "scenario"))) {
    stop("energy_balance() needs a solved `scenario` or a list of them; got '",
         class(object)[1], "'.", call. = FALSE)
  }
  if (!length(proframe) || !length(commframe)) {
    stop("`proframe` and `commframe` each name at least one frame",
         call. = FALSE)
  }
  if (!is.logical(primary) || length(primary) != 1L || is.na(primary)) {
    stop("`primary` takes TRUE or FALSE.", call. = FALSE)
  }
  if (is.null(wyear) || length(wyear) != 1L || is.na(wyear)) {
    stop("`wyear` takes \"mean\" or one weather year.", call. = FALSE)
  }
  nm <- vapply(unname(scens), function(s) s@name, "")
  given <- names(scens) %||% rep("", length(scens))
  nm[nzchar(given)] <- given[nzchar(given)]
  if (anyDuplicated(nm)) {
    stop("energy_balance(): scenarios with the same name: ",
         paste(unique(nm[duplicated(nm)]), collapse = ", "),
         ". Name the elements of the list.", call. = FALSE)
  }
  # a commodity that only some of the scenarios have is left out of the others
  has <- lapply(scens, function(s) c(as.character(s@modInp@sets$comm),
                                     .scale_tiers(s)$base))
  one <- lapply(seq_along(scens), function(i) {
    cm <- setdiff(commodity, setdiff(unlist(has), has[[i]]))
    o <- .energy_balance_one(
      scens[[i]], year = year, region = region, unit = unit,
      proframe = proframe, commframe = commframe,
      commodity = if (length(cm)) cm else commodity,
      primary = primary, wyear = wyear)
    if (NROW(o$data)) o$data$scenario <- nm[i]
    o
  })
  both <- intersect(proframe, commframe)
  name <- function(f, leaf) ifelse(f %in% both, paste0(leaf, ".", f), f)
  frames <- list(process = name(proframe, "process"),
                 commodity = name(commframe, "comm"))
  cols <- unlist(frames, use.names = FALSE)
  # members in the order of the scales, over all scenarios
  members <- lapply(stats::setNames(seq_along(cols), cols), function(i)
    unique(unlist(lapply(one, function(o) o$order[[i]]))))
  labels <- unique(do.call(rbind, lapply(one, function(o) {
    lb <- lapply(seq_along(cols), function(i) {
      k <- o$labels[[i]]
      if (nrow(k)) data.frame(column = cols[i], k, stringsAsFactors = FALSE)
    })
    do.call(rbind, lb)
  })))
  carriers <- unlist(lapply(one, `[[`, "carriers"))
  carriers <- carriers[!duplicated(names(carriers))]
  out <- do.call(rbind, lapply(one, `[[`, "data"))
  names(out)[match(paste0(".f", seq_along(cols)), names(out))] <- cols
  rank <- c(list(match(out$scenario, nm)),
            if (!is.null(region)) list(match(out$region, region)),
            list(out$year),
            lapply(cols, function(k) match(out[[k]], members[[k]])))
  out <- out[do.call(order, rank), , drop = FALSE]
  if (is.null(region)) out$region <- NULL
  rownames(out) <- NULL
  structure(out, class = c("energy_balance", "data.frame"),
            frames = frames, members = members, labels = labels,
            carriers = carriers)
}

# The balance of one scenario: `data` with the frames in columns `.f1`, `.f2`,
# ..., and for each of these the order and the labels of its members.
#' @noRd
.energy_balance_one <- function(scen, year, region, unit, proframe, commframe,
                                commodity, primary, wyear) {
  pro <- .scale_lookup(list(scen), "process")
  com <- .scale_lookup(list(scen), "commodity")
  .scale_check_frames(proframe, pro, "proframe")
  .scale_check_frames(commframe, com, "commframe")
  comm <- commodity %||% com$table$comm[com$table$kind %in% "Energy"]
  tier <- .scale_tiers(scen)
  comm <- unique(c(comm, tier$name[tier$base %in% comm]))
  if (!length(comm)) {
    stop("energy_balance(): scenario '", scen@name, "' has no commodity of the ",
         "kind Energy; see getCommodityScale().", call. = FALSE)
  }
  known <- unique(as.character(scen@modInp@sets$comm))
  if (length(known)) comm <- setdiff(comm, setdiff(
    if (is.null(commodity)) comm else tier$base, known))
  flt <- list(wyear = wyear)
  if (!is.null(year)) flt$year <- year
  .balance_known(scen, comm, c(flt, list(region = region)[!is.null(region)]),
                 "energy_balance")

  # the regions of each balance: a region with all those below it
  hier <- tryCatch(.scen_geo_hierarchy(scen), error = function(e) NULL)
  below <- function(r) {
    repeat {
      add <- setdiff(hier$family$regionp[hier$family$region %in% r], r)
      if (!length(add)) return(r)
      r <- c(r, add)
    }
  }
  parts <- lapply(stats::setNames(region, region), below)
  if (length(parts)) flt$region <- unique(unlist(parts))

  d <- do.call(commodity_balance, c(
    list(scen, comm, detail = "process", by = c("region", "year")), flt))
  if (!nrow(d)) {
    b <- .balance_get(scen, "vObjective", NULL, list(), "lowest")
    if (is.null(b)) {
      stop("energy_balance(): scenario '", scen@name, "' has no solution.",
           call. = FALSE)
    }
  }
  d <- d[c("scenario", "group", "name", "process", "partner", "comm", "region",
           "year", "value")]
  d <- .energy_balance_demand(scen, d, flt)

  # what is left over, at the level each commodity is balanced at
  at <- .comm_region_df(scen)
  vb <- .balance_get(scen, "vBalance", comm, flt, "lowest")
  if (!is.null(vb) && !is.null(at)) {
    vb <- vb[paste(vb$comm, vb$region) %in% paste(at$comm, at$region), ,
             drop = FALSE]
  }
  if (!is.null(vb) && nrow(vb)) {
    vb <- data.frame(scenario = scen@name, group = "surplus", name = "vBalance",
                     process = NA_character_, partner = NA_character_,
                     comm = as.character(vb$comm),
                     region = as.character(vb$region), year = vb$year,
                     value = -as.numeric(vb$value), stringsAsFactors = FALSE)
    d <- rbind(d, vb)
  }
  d$year <- as.integer(as.character(d$year))
  d <- .energy_balance_unit(d, .scale_units(scen)$commodity, unit)

  # rows and carriers
  i <- match(d$process, pro$table$process)
  use <- unique(c("block", "flow", "carrier", proframe))
  for (f in use) d[[paste0("p.", f)]] <- pro$table[[f]][i]
  j <- match(d$comm, com$table$comm)
  d$c.carrier <- com$table$carrier[j]
  for (f in commframe) d[[paste0("c.", f)]] <- com$table[[f]][j]
  put <- function(d, w, block, flow) {
    d$p.block[w] <- block
    d$p.flow[w] <- flow
    # a row without a member in any frame asked for is named by its flow
    f <- paste0("p.", proframe)
    none <- w & rowSums(!is.na(d[f])) == 0
    d[[f[1]]][none] <- flow
    d
  }
  none <- is.na(d$p.flow)
  d <- put(d, none & d$group == "demand", "FinalConsumption", "NotSpecified")
  d <- put(d, d$name == "vDummyImport", "Unserved", "Unserved")
  d <- put(d, d$group == "surplus" | d$name == "vDummyExport",
           "Surplus", "Surplus")
  d <- put(d, is.na(d$p.flow), "Other", "Other")
  ptpl <- .scale_template_of(NULL, .scale_stored(scen, "process"))
  ctpl <- .scale_template_of(NULL, .scale_stored(scen, "commodity"))
  if (primary) {
    # what the plants take of energy commodities that are not in the balance
    rest <- com$table$comm[com$table$kind %in% "Energy"]
    rest <- intersect(setdiff(rest, comm), known)
    more <- if (length(rest)) .balance_get(
      scen, c("vTechInp", "vTechAInp", "vStorageInp"), rest, flt, "lowest")
    if (!is.null(more)) {
      id <- lapply(intersect(c("tech", "stg"), names(more)), function(k)
        as.character(more[[k]]))
      more <- data.frame(
        process = do.call(dplyr::coalesce, id),
        carrier = com$table$carrier[match(more$comm, com$table$comm)],
        comm = as.character(more$comm),
        stringsAsFactors = FALSE)[more$value > 0, , drop = FALSE]
    }
    d <- .energy_balance_primary(d, put, commframe, ctpl, more)
  }

  # each region, or all of them
  level <- function(r) {
    k <- which(vapply(hier$levels, function(l) r %in% hier$members[[l]], NA))
    if (length(k)) max(k) else NA_integer_
  }
  lab <- list()
  if (!length(parts)) parts <- list(`NA` = NULL)
  one <- lapply(names(parts), function(r) {
    s <- parts[[r]]
    x <- if (is.null(s)) d else d[d$region %in% s, , drop = FALSE]
    if (!nrow(x)) return(NULL)
    x$region <- if (is.null(s)) NA_character_ else r
    if (!is.null(s)) {
      x <- put(x, x$group == "trade" & !x$partner %in% s, "Supply", "NetImport")
    }
    # what the rows leave open
    key <- paste(x$comm, x$year, sep = "\r")
    gap <- rowsum(x$value, key, reorder = FALSE)[, 1]
    size <- rowsum(abs(x$value), key, reorder = FALSE)[, 1]
    open <- names(gap)[abs(gap) > 1e-4 * size]
    if (length(open)) {
      y <- x[match(open, key), , drop = FALSE]
      y$value <- -gap[open]
      lv <- vapply(y$comm, function(k) {
        a <- at$region[at$comm == k]
        if (length(a)) level(a[1]) else NA_integer_
      }, 1L)
      up <- if (is.null(s)) rep(FALSE, nrow(y)) else
        !is.na(lv) & lv < level(r)
      if (any(!up)) {
        warning("energy_balance(): the rows of ",
                paste(unique(y$comm[!up]), collapse = ", "),
                " do not sum to zero in scenario '", scen@name, "'",
                if (!is.null(s)) paste0(", region ", r), call. = FALSE)
      }
      y <- y[up, , drop = FALSE]
      lv <- hier$levels[lv[up]]
      if (nrow(y)) {
        y[paste0("p.", use)] <- NA_character_
        flow <- paste0("From", toupper(substr(lv, 1, 1)), substring(lv, 2))
        lab[unique(flow)] <<- paste("From the", unique(lv))
        y <- put(y, rep(TRUE, nrow(y)), "Supply", flow)
        x <- rbind(x, y)
      }
    }
    x
  })
  d <- do.call(rbind, one)

  cols <- c(paste0("p.", proframe), paste0("c.", commframe))
  if (is.null(d)) {
    d <- data.frame(scenario = character(), region = character(),
                    year = integer(), unit = character(), value = numeric())
    for (k in cols) d[[k]] <- character()
  }
  by <- c("scenario", "region", "year", cols, "unit")
  big <- if (nrow(d)) max(abs(d$value)) else 0
  d <- d |>
    dplyr::group_by(dplyr::across(dplyr::all_of(by))) |>
    dplyr::summarise(value = sum(value), .groups = "drop") |>
    as.data.frame(stringsAsFactors = FALSE)
  d <- d[abs(d$value) > 1e-9 * big, , drop = FALSE]
  names(d)[match(cols, names(d))] <- paste0(".f", seq_along(cols))

  # members in the order of the template, then what a scale adds
  flows <- .scale_flow_block(ptpl)
  sup <- names(flows)[flows == "Supply"]
  tail <- c("Surplus", "NetImport", names(lab))
  ord <- function(f, look, known) {
    o <- unique(c(known, look$order[[f]]))
    if (f == "flow") {
      return(c(intersect(o, sup), "NetImport", names(lab), setdiff(o, sup),
               "Surplus"))
    }
    if (f == look$leaf) o <- unique(c(o, look$table[[f]]))
    c(setdiff(o, tail), "FinalConsumption", "NotSpecified", "Unserved", "Other",
      tail) |> unique()
  }
  carriers <- unique(stats::na.omit(.scale_carriers(ctpl)$carrier))
  labels <- function(look, what, tpl) {
    own <- as.data.frame(nestedscales::scale_labels(
      .quiet(.get_scale(scen, what))))[c("frame", "member", "label")]
    l <- rbind(own, if (what == "process") .scale_process_labels(tpl) else
      .scale_label_rows(tpl$commodity))
    l[!duplicated(l[c("frame", "member")]) & !is.na(l$member), , drop = FALSE]
  }
  lp <- labels(pro, "process", ptpl)
  lp$label[lp$frame == "flow" & lp$member == "Transmission"] <-
    "Transmission losses"
  extra <- c(list(NetImport = "Net import from regions"), lab)
  named <- rbind(lp[lp$frame == "flow", ], data.frame(
    frame = "flow", member = names(extra),
    label = unlist(extra, use.names = FALSE)))
  named <- named[named$member %in% c(names(extra), "NotSpecified"), ]
  lp <- rbind(lp, do.call(rbind, lapply(unique(c("flow", proframe)), function(f) {
    named$frame <- rep(f, nrow(named))
    named
  })))
  lp <- lp[!duplicated(lp[c("frame", "member")]), , drop = FALSE]
  lc <- labels(com, "commodity", ctpl)
  # a plant's carrier stands among the commodities under its own name
  own <- lc[lc$frame == "carrier" & !lc$member %in% com$table$comm, ]
  own$frame <- rep("comm", nrow(own))
  lc <- rbind(lc, own)
  pick <- function(l, f) l[l$frame == f, c("member", "label"), drop = FALSE]
  list(
    data = d,
    carriers = c(stats::setNames(com$table$carrier, com$table$comm),
                 stats::setNames(carriers, carriers)),
    order = c(
      lapply(proframe, function(f) ord(f, pro, switch(f,
        block = names(ptpl$process$block), flow = names(flows),
        carrier = carriers, NULL))),
      lapply(commframe, function(f) if (f == "comm")
        unique(c(com$table$comm, carriers)) else ord(f, com, switch(f,
          category = names(ctpl$commodity$category), carrier = carriers,
          NULL)))),
    labels = c(lapply(proframe, function(f) pick(lp, f)),
               lapply(commframe, function(f) pick(lc, f))))
}

# `vDemInp` by the demand behind it, as getData(proframe =) splits it.
#' @noRd
.energy_balance_demand <- function(scen, d, flt) {
  w <- d$name == "vDemInp"
  if (!any(w)) return(d)
  p <- do.call(getData, c(list(scen, "vDemInp", merge = TRUE,
                               comm = unique(d$comm[w]), proframe = "process",
                               timeframe = "lowest"), flt))
  if (is.null(p) || !NROW(p) || !"process" %in% names(p)) return(d)
  p <- stats::aggregate(
    list(part = as.numeric(p$value)),
    data.frame(process = as.character(p$process) |>
                 dplyr::coalesce(""), comm = as.character(p$comm),
               region = as.character(p$region), year = as.character(p$year),
               stringsAsFactors = FALSE), sum)
  p <- p[p$part != 0, , drop = FALSE]
  key <- function(x) paste(x$comm, x$region, x$year, sep = "\r")
  k <- key(p)
  p$part <- p$part / stats::ave(p$part, k, FUN = sum)
  x <- d[w, , drop = FALSE]
  hit <- key(x) %in% k
  m <- match(k, key(x))
  y <- x[m[!is.na(m)], , drop = FALSE]
  y$process <- p$process[!is.na(m)]
  y$process[!nzchar(y$process)] <- NA_character_
  y$value <- y$value * p$part[!is.na(m)]
  rbind(d[!w, , drop = FALSE], y, x[!hit, , drop = FALSE])
}

# The rows in one unit, which is also a column.
#' @noRd
.energy_balance_unit <- function(d, units, unit) {
  u <- unname(units[d$comm])
  has <- unique(u[!is.na(u)])
  who <- function(k) {
    paste(utils::head(unique(d$comm[u %in% k]), 5), collapse = ", ")
  }
  if (is.null(unit)) {
    if (length(has) > 1L) {
      stop("energy_balance(): commodities in different units: ",
           paste0(vapply(has, who, ""), " in ", has, collapse = "; "),
           ". Give `unit`, as `unit = \"PJ\"`.", call. = FALSE)
    }
    if (length(has) && anyNA(u)) {
      warning("energy_balance(): no unit declared for ", who(NA),
              "; taken to be in ", has, call. = FALSE)
    }
    d$unit <- rep(if (length(has)) has else NA_character_, nrow(d))
    return(d)
  }
  .scale_check_unit(unit)
  k <- vapply(has, function(x) tryCatch(as.numeric(convert(x, unit, 1)),
                                        error = function(e) NA_real_), 1)
  bad <- c(has[!is.finite(k)], if (anyNA(u)) NA)
  if (length(bad)) {
    stop("energy_balance(): cannot be converted to ", unit, ": ",
         paste0(vapply(bad, who, ""), ifelse(is.na(bad), " (no unit declared)",
                                             paste0(" (", bad, ")")),
                collapse = "; "),
         ". `commodity` names the ones to include.", call. = FALSE)
  }
  d$value <- d$value * k[match(u, has)]
  d$unit <- rep(unit, nrow(d))
  d
}

# Output of a plant that takes no other carrier, less its own use: production of
# the plant's carrier, and its input. `more`: what plants take of commodities
# that are not in `d` (process, carrier, comm).
#' @noRd
.energy_balance_primary <- function(d, put, commframe, tpl, more = NULL) {
  plant <- d$group %in% c("technology", "storage") &
    d$p.block %in% "Transformation" & !d$p.flow %in% "Storage"
  what <- ifelse(is.na(d$c.carrier), d$comm, d$c.carrier)
  id <- paste(d$process, what, sep = "\r")
  out <- unique(id[plant & d$value > 0])
  other <- unique(d$process[plant & d$value < 0 & !id %in% out])
  if (!is.null(more)) {
    w <- ifelse(is.na(more$carrier), more$comm, more$carrier)
    other <- c(other, more$process[!paste(more$process, w, sep = "\r") %in% out])
  }
  w <- plant & !d$process %in% other & !is.na(d$p.carrier) &
    !d$p.carrier %in% "Other" & !d$p.carrier == what
  w <- w & !is.na(w)
  if (!any(w)) return(d)
  a <- d[w, , drop = FALSE]
  k <- a$p.carrier
  carr <- .scale_carriers(tpl)
  for (f in commframe) {
    a[[paste0("c.", f)]] <- switch(
      f, kind = "Energy", category = carr$category[match(k, carr$is)],
      carrier = k, comm = k, NA_character_)
  }
  a$c.carrier <- k
  # not a balance row of the commodity put out
  a$comm <- paste0("<", k, ">")
  b <- a
  b$value <- -b$value
  for (f in intersect(c("p.sector", "p.type"), names(a))) a[[f]] <- NA
  a <- put(a, rep(TRUE, nrow(a)), "Supply", "Production")
  rbind(d, a, b)
}

# The readable names of the rows and columns of an energy balance: `row` and
# `col` of each value, `cols` in the order of the scale, `block`, and `deep`
# where the rows are parts of blocks.
#' @noRd
.energy_balance_text <- function(x) {
  fr <- attr(x, "frames", exact = TRUE)
  lb <- attr(x, "labels", exact = TRUE)
  read <- function(col) {
    v <- as.character(x[[col]])
    l <- lb$label[lb$column == col][match(v, lb$member[lb$column == col])]
    dplyr::coalesce(l, v)
  }
  text <- function(cols, none = "(none)") {
    m <- do.call(cbind, lapply(cols, read))
    if (is.null(m)) return(none)
    m <- apply(m, 1L, function(v) paste(v[!is.na(v)], collapse = " / "))
    ifelse(nzchar(m), m, none)
  }
  has <- "block" %in% fr$process
  deep <- length(fr$process) > 1L && has
  col <- text(fr$commodity)
  list(
    row = if (deep) text(setdiff(fr$process, "block"), read("block")) else
      text(fr$process),
    col = col,
    cols = unique(col[do.call(order, lapply(fr$commodity, function(k) {
      match(x[[k]], attr(x, "members", exact = TRUE)[[k]])
    }))]),
    block = if (has) as.character(x$block) else rep(NA_character_, nrow(x)),
    block_label = if (has) read("block"),
    deep = deep)
}

#' @rdname energy_balance
#' @param x,object an `energy_balance`; for `energy_balance()` a solved
#'   `scenario`, or a list of them; the names of the list name the scenarios.
#' @param digits number of decimals; by default four digits of the largest
#'   value.
#' @param ... passed to `print()` of a matrix; not used by `autoplot()`.
#' @method print energy_balance
#' @export
print.energy_balance <- function(x, digits = NULL, ...) {
  fr <- attr(x, "frames", exact = TRUE)
  need <- c(unlist(fr, use.names = FALSE), "value")
  if (is.null(fr) || !all(need %in% names(x)) || !nrow(x)) {
    print(as.data.frame(x), ...)
    return(invisible(x))
  }
  tabs <- .energy_balance_tables(x, digits)
  for (i in seq_along(tabs)) {
    cat(if (i > 1L) "\n", "Energy balance: ",
        paste(tabs[[i]]$id, collapse = ", "), "\n", sep = "")
    print(tabs[[i]]$text, quote = FALSE, right = TRUE, ...)
  }
  invisible(x)
}

# One table per scenario, region and year: `id` what it is of, `text` the
# formatted cells with a row of subtotal under each block that has one.
#' @noRd
.energy_balance_tables <- function(x, digits = NULL) {
  lb <- attr(x, "labels", exact = TRUE)
  tx <- .energy_balance_text(x)
  block <- tx$block
  deep <- tx$deep
  row <- tx$row
  col <- tx$col
  cols <- tx$cols
  if (is.null(digits)) {
    top <- max(abs(x$value))
    digits <- if (top > 0) min(6, max(0, 3 - floor(log10(top)))) else 0
  }
  num <- function(m) {
    s <- formatC(m, format = "f", digits = digits, big.mark = ",")
    z <- !grepl("[1-9]", s)
    s[z] <- sub("-", "", s[z], fixed = TRUE)
    s
  }
  id <- intersect(c("scenario", "region", "year", "unit"), names(x))
  tab <- do.call(paste, c(lapply(x[id], function(k)
    ifelse(is.na(k), "", as.character(k))), sep = "\r"))
  lapply(unique(tab), function(k) {
    w <- which(tab == k)
    h <- stats::setNames(vapply(x[id], function(v) as.character(v[w[1]]), ""),
                         id)
    key <- paste(block[w], row[w], sep = "\r")
    rows <- unique(key)
    m <- tapply(x$value[w], list(factor(key, rows),
                                 factor(col[w], intersect(cols, col[w]))), sum)
    s <- m
    s[is.na(s)] <- 0
    full <- cbind(s, Total = rowSums(s))
    empty <- cbind(is.na(m), FALSE)
    txt <- num(full)
    txt[empty] <- ""
    bl <- sub("\r.*$", "", rows)
    nm <- sub("^[^\r]*\r", "", rows)
    out <- NULL
    for (b in unique(bl)) {
      i <- which(bl == b)
      sum_up <- deep && b %in% c("Supply", "FinalConsumption")
      lab <- lb$label[lb$column == "block" & lb$member == b]
      # one row without a name of its own is the block
      alone <- sum_up && length(i) == 1L &&
        all(as.character(x$flow[w][key == rows[i]]) %in% "NotSpecified")
      p <- txt[i, , drop = FALSE]
      rownames(p) <- if (alone) lab else
        paste0(if (sum_up) "  ", nm[i])
      if (sum_up && !alone) {
        p <- rbind(p, ifelse(colSums(!empty[i, , drop = FALSE]) > 0,
                             num(colSums(full[i, , drop = FALSE])), ""))
        rownames(p)[nrow(p)] <- lab
      }
      out <- rbind(out, p)
    }
    out <- rbind(out, Sum = num(colSums(full)))
    list(id = h[!is.na(h)], text = out)
  })
}

# The colours of the columns of an energy balance: that of the member in an
# energypal palette, for a commodity that of its carrier, in shades where
# several commodities have the same.
#' @noRd
.energy_balance_colours <- function(member, carrier, palette) {
  exact <- c("exact", "alias")
  out <- .carrier_match(member, palette, accept = exact)
  own <- !is.na(carrier)
  out[own] <- .carrier_match(carrier[own], palette, accept = exact)
  out[is.na(out)] <- "#8C8C8C"
  for (b in unique(out[duplicated(out)])) {
    i <- which(out == b)
    out[i] <- energypal::energypal_gradient(b, n = length(i))
  }
  out
}

#' @rdname energy_balance
#' @param palette the energypal palette of the carriers, by default
#'   `"carriers"` where energypal is installed; `FALSE` for the ggplot2 colours.
#' @param total logical, mark the total of a row that both takes and gives
#'   energy with a dot.
#' @exportS3Method ggplot2::autoplot
autoplot.energy_balance <- function(object, palette = NULL, total = TRUE, ...) {
  check_package("ggplot2")
  fr <- attr(object, "frames", exact = TRUE)
  if (is.null(fr) ||
      !all(c(unlist(fr, use.names = FALSE), "value") %in% names(object))) {
    stop("autoplot(): the energy balance has lost its frames; plot the result ",
         "of energy_balance() or rows of it.", call. = FALSE)
  }
  if (!nrow(object)) {
    .emit("No energy balance data available.")
    return(invisible(NULL))
  }
  unit <- unique(object$unit)
  if (length(unit) > 1L) {
    stop("autoplot(): scenarios in different units: ",
         paste(unit, collapse = ", "), ". Give `unit` to energy_balance().",
         call. = FALSE)
  }
  tx <- .energy_balance_text(object)
  row <- tx$row
  if (tx$deep) {
    # one row without a name of its own is the block
    i <- object$block %in% "FinalConsumption"
    if ("flow" %in% names(object) && any(i) &&
        all(object$flow[i] %in% "NotSpecified") &&
        length(unique(row[i])) == 1L) {
      row[i] <- tx$block_label[i]
    }
  }
  ord <- do.call(order, lapply(fr$process, function(k) {
    match(object[[k]], attr(object, "members", exact = TRUE)[[k]])
  }))
  d <- data.frame(row = factor(row, rev(unique(row[ord]))),
                  carrier = factor(tx$col, tx$cols), value = object$value)
  # years beside each other, scenarios and regions below
  d$year <- object$year
  nm <- c("scenario", "region")
  nm <- nm[vapply(nm, function(k) length(unique(object[[k]])) > 1L, NA)]
  what <- do.call(paste, c(unname(lapply(nm, function(k) object[[k]])),
                           sep = ", "))
  d$panel <- if (length(nm)) factor(what, unique(what)) else ""
  by <- c("panel", "year", "row")
  d <- stats::aggregate(d["value"], d[c(by, "carrier")], sum)
  net <- stats::aggregate(
    list(value = d$value, mixed = d$value > 0, n = 1), d[by], sum)
  net <- net[net$mixed > 0 & net$mixed < net$n, , drop = FALSE]

  years <- length(unique(d$year)) > 1L
  title <- c(if (!"scenario" %in% nm) unique(object$scenario),
             if (!"region" %in% nm) unique(object$region),
             if (!years) unique(object$year))
  p <- ggplot2::ggplot(d, ggplot2::aes(x = .data$value, y = .data$row)) +
    ggplot2::geom_col(ggplot2::aes(fill = .data$carrier), orientation = "y",
                      width = 0.7, colour = "white", linewidth = 0.25,
                      position = ggplot2::position_stack(reverse = TRUE)) +
    ggplot2::geom_vline(xintercept = 0, colour = "grey30", linewidth = 0.3)
  dots <- isTRUE(total) && nrow(net) > 0L
  if (dots) {
    p <- p + ggplot2::geom_point(data = net, shape = 21, size = 2.2,
                                 fill = "grey10", colour = "white",
                                 stroke = 0.6)
  }
  palette <- .default_process_palette(palette)
  if (!is.null(palette)) {
    check_package("energypal")
    j <- match(tx$cols, tx$col)
    m <- as.character(object[[utils::tail(fr$commodity, 1)]])[j]
    own <- attr(object, "carriers", exact = TRUE)[m]
    if (!identical(utils::tail(fr$commodity, 1), "comm")) own[] <- NA
    p <- p + ggplot2::scale_fill_manual(values = stats::setNames(
      .energy_balance_colours(m, unname(own), palette), tx$cols))
  }
  if (years && length(nm)) {
    p <- p + ggplot2::facet_grid(ggplot2::vars(.data$panel),
                                 ggplot2::vars(.data$year))
  } else if (years) {
    p <- p + ggplot2::facet_wrap(ggplot2::vars(.data$year), nrow = 1)
  } else if (length(nm)) {
    p <- p + ggplot2::facet_wrap(ggplot2::vars(.data$panel))
  }
  p + ggplot2::labs(
    title = paste(c("Energy balance", if (length(title))
      paste(title, collapse = ", ")), collapse = ": "),
    x = if (is.na(unit)) "Energy" else unit, y = NULL, fill = NULL,
    caption = paste0("Left of zero: energy taken; right: energy given",
                     if (dots) ". Dot: total of the row")) +
    theme_energyRt() +
    # the first and last numbers of neighbouring panels keep apart
    ggplot2::theme(panel.spacing.x = ggplot2::unit(12, "pt"))
}

# What scenario `to` has more than scenario `from` in one year, as an energy
# balance with the changed rows only.
#' @noRd
.energy_balance_change <- function(b, from, to, year) {
  at <- attributes(b)[c("frames", "members", "labels", "carriers")]
  cols <- unlist(at$frames, use.names = FALSE)
  x <- as.data.frame(b)[b$year %in% year & b$scenario %in% c(from, to), ,
                        drop = FALSE]
  tol <- 1e-6 * max(abs(x$value), 0)
  i <- x$scenario %in% from
  x$value[i] <- -x$value[i]
  x$scenario <- to
  key <- do.call(paste, c(unname(as.list(x[setdiff(names(x), "value")])),
                          sep = "\r"))
  v <- tapply(x$value, factor(key, unique(key)), sum)
  x <- x[!duplicated(key), , drop = FALSE]
  x$value <- as.numeric(v)
  x <- x[abs(x$value) > tol, , drop = FALSE]
  x <- x[do.call(order, unname(lapply(cols, function(k) {
    match(x[[k]], at$members[[k]])
  }))), , drop = FALSE]
  rownames(x) <- NULL
  do.call(structure, c(list(x, class = c("energy_balance", "data.frame")), at))
}

# The energy balance section of a report: the plot, the tables, and a note on
# what is left out. For one scenario a table per year; for a named list, the
# baseline first, the baseline in the last year all of them have and the
# changes from it. NULL without a solution. The unit is the one asked for, or
# the one most energy commodities convert to.
#' @noRd
.energy_balance_report <- function(scen, unit = NULL, years = 4L) {
  many <- !methods::is(scen, "scenario")
  scens <- if (many) scen else list(scen)
  if (any(vapply(scens, function(s) is.null(
    .balance_get(s, "vObjective", NULL, list(), "lowest")), NA))) {
    return(NULL)
  }
  .scale_check_unit(unit)
  u <- unlist(lapply(unname(scens), function(s) {
    com <- .scale_lookup(list(s), "commodity")$table
    comm <- intersect(com$comm[com$kind %in% "Energy"],
                      as.character(s@modInp@sets$comm))
    stats::setNames(.scale_units(s)$commodity[comm], comm)
  }))
  u <- u[!duplicated(names(u))]
  comm <- names(u)
  u <- unname(u)
  has <- unique(u[!is.na(u)])
  fits <- function(to) vapply(u, function(from) !is.na(from) && is.finite(
    tryCatch(as.numeric(convert(from, to, 1)), error = function(e) NA_real_)),
    NA, USE.NAMES = FALSE)
  if (is.null(unit) && length(has)) {
    unit <- has[order(-vapply(has, function(k) sum(fits(k)), 1),
                      -vapply(has, function(k) sum(u %in% k), 1))][1]
  }
  ok <- if (is.null(unit)) rep(TRUE, length(comm)) else fits(unit)
  if (!any(ok)) return(NULL)
  b <- energy_balance(scens, unit = unit, commodity = comm[ok])
  if (!nrow(b)) return(NULL)
  yr <- sort(unique(b$year))
  shown <- unique(yr[round(seq(1, length(yr), length.out = min(
    length(yr), years)))])
  same <- last <- NULL
  if (many) {
    nm <- names(scens)
    last <- Reduce(intersect, lapply(nm, function(k) b$year[b$scenario == k]))
    last <- if (length(last)) max(last)
    tabs <- list()
    if (length(last)) {
      tabs <- .energy_balance_tables(
        b[b$scenario == nm[1] & b$year == last, , drop = FALSE])
      names(tabs) <- paste0("Energy balance, ", nm[1], ", ", last)
      for (k in nm[-1]) {
        ch <- .energy_balance_change(b, nm[1], k, last)
        if (nrow(ch)) {
          tabs[[paste0(k, " less ", nm[1], ", ", last)]] <-
            .energy_balance_tables(ch)[[1]]
        } else {
          same <- c(same, k)
        }
      }
    }
  } else {
    tabs <- .energy_balance_tables(b)
    names(tabs) <- vapply(tabs, function(k) k$id[["year"]], "")
  }
  tabs <- lapply(tabs, function(k) {
    m <- k$text
    # the indent of the parts of a block, which HTML and LaTeX would drop
    lab <- sub("^  ", "\u00a0\u00a0\u00a0", rownames(m))
    rownames(m) <- NULL
    out <- data.frame(lab, m, check.names = FALSE, stringsAsFactors = FALSE)
    names(out)[1] <- if (is.null(unit)) "Flow" else unit
    out
  })
  plot <- autoplot.energy_balance(b[b$year %in% shown, ],
                                  palette = .report_palette_name() %||% FALSE)
  note <- c(
    if (any(!ok)) paste0(
      "Left out, as their unit does not convert to ", unit, ": ",
      paste0(comm[!ok], ifelse(is.na(u[!ok]), "", paste0(" (", u[!ok], ")")),
             collapse = ", "), "."),
    if (length(shown) < length(yr)) paste0(
      "The figure shows ", length(shown), " of the ", length(yr),
      " milestone years."),
    if (many && !length(last)) "The scenarios have no milestone year in common.",
    if (length(same)) paste0(
      "The same balance as in ", nm[1], " in ", last, ": ",
      paste(same, collapse = ", "), "."))
  list(plot = plot,
       height = 1.4 + 0.24 * nlevels(plot$data$row) * length(scens),
       tables = tabs, note = paste(note, collapse = " "))
}
