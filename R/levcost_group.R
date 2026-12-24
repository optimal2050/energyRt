# levcost() of several products together: one cost per unit of their sum, counted
# in the unit of the first one.

# The unit a commodity object declares, NA if none.
#' @noRd
.levcost_unit_of <- function(obj) {
  u <- if (is.null(obj)) NA_character_ else
    tryCatch(as.character(getUnit(obj)), error = function(e) NA_character_)
  if (length(u) != 1L || is.na(u) || !nzchar(u)) NA_character_ else u
}

# The commodity objects of a list or a container, by name.
#' @noRd
.levcost_comm_objects <- function(x) {
  objs <- if (is.null(x)) list() else if (is.list(x) && !isS4(x)) x else
    tryCatch(getObjects(x, "commodity"), error = function(e) list())
  objs <- Filter(function(o) inherits(o, "commodity"), objs)
  stats::setNames(objs, vapply(objs, function(o) as.character(o@name), character(1)))
}

# The products `comms` of a technology as one: their units, from the commodities
# in `repo_comms`, else from its output table, and `f`, what one unit of each is
# in the unit of the first.
#' @noRd
.levcost_set <- function(comms, object, repo_comms = list()) {
  unit <- vapply(comms, function(cm) {
    u <- .levcost_unit_of(repo_comms[[cm]])
    if (!is.na(u) || !"unit" %in% names(object@output)) return(u)
    u <- as.character(object@output$unit[match(cm, object@output$comm)])
    if (is.na(u) || !nzchar(u)) NA_character_ else u
  }, character(1))
  list(comms = comms, unit = unit, f = .syscost_set_factor(comms, unit))
}

# The point of the share band closest to the mix `t`: k * t cut at the bounds,
# with the k that makes the shares add up to one. Commodities with t = 0 stay at
# their lower bound unless the others cannot fill the output.
#' @noRd
.levcost_share_fit <- function(t, lo, up) {
  at <- function(k) pmin(pmax(k * t, lo), up)
  pos <- t > 0
  k <- sort(unique(c(0, lo[pos] / t[pos], up[pos] / t[pos])))
  s <- vapply(k, function(z) sum(at(z)), numeric(1))
  if (s[1] >= 1) return(at(0))
  i <- which(s >= 1 - 1e-12)[1]
  if (is.na(i)) {
    x <- at(max(k))
    room <- up - x
    return(if (sum(room) > 0) x + room * (1 - sum(x)) / sum(room) else x)
  }
  at(k[i - 1] + (1 - s[i - 1]) / (s[i] - s[i - 1]) * (k[i] - k[i - 1]))
}

# The mix at which the products of the group are made, as shares of its output:
# `mix` (shares of the set, in its unit), equal shares by default, moved into the
# band `lo`, `up` of the group. A given mix outside the band is refused.
#' @noRd
.levcost_set_mix <- function(set, mix, lo, up, tech_name) {
  lo[is.na(lo)] <- 0
  up[is.na(up)] <- 1
  up <- pmin(up, 1)
  if (any(lo > up + 1e-9) || sum(lo) > 1 + 1e-9 || sum(up) < 1 - 1e-9) {
    stop("levcost(): the output shares of '", tech_name, "' cannot add up to one.",
         call. = FALSE)
  }
  want <- stats::setNames(rep(1, length(set$comms)), set$comms)
  if (!is.null(mix)) want <- .levcost_check_mix(mix, set$comms)
  raw <- want / set$f[set$comms]
  raw <- raw / sum(raw)
  t <- stats::setNames(rep(0, length(lo)), names(lo))
  t[set$comms] <- raw
  x <- .levcost_share_fit(t, lo, up)
  if (!is.null(mix)) {
    got <- x[set$comms] / sum(x[set$comms])
    if (max(abs(got - raw)) > 1e-6) {
      stop("levcost(): '", tech_name, "' cannot make the `mix`; as shares of its ",
           "output, ", paste0(set$comms, " would be ", signif(raw, 3), " (",
                              signif(lo[set$comms], 3), " to ",
                              signif(up[set$comms], 3), ")", collapse = ", "),
           ".", call. = FALSE)
    }
  }
  x
}

#' @noRd
.levcost_check_mix <- function(mix, comms) {
  v <- unlist(mix)
  if (!is.numeric(v) || is.null(names(v)) || anyDuplicated(names(v)) ||
      !setequal(names(v), comms) || any(!is.finite(v)) || any(v < 0) || sum(v) <= 0) {
    stop("levcost(): `mix` gives a share for each of ",
         paste(comms, collapse = ", "), ", e.g. c(",
         paste0(comms, " = ", round(1 / length(comms), 2), collapse = ", "), ").",
         call. = FALSE)
  }
  v[comms] / sum(v)
}

# A result per unit of the set: every cost of the year over the sum of the
# products, from the yearly table. `$mix` is the discounted share of each.
#' @noRd
.levcost_as_set <- function(res, set) {
  y <- res$cost_yearly
  if (is.null(set) || is.null(y)) return(res)
  num <- function(v) {
    if (is.null(v)) return(rep(0, nrow(y)))
    v[is.na(v)] <- 0
    v
  }
  out <- vapply(set$comms, function(cm)
    num(y[[paste0("out_", cm)]]) * set$f[[cm]], numeric(nrow(y)))
  out <- matrix(out, nrow = nrow(y), dimnames = list(NULL, set$comms))
  amount <- rowSums(out)
  pv <- 1 / (1 + res$discount)^(y$year - res$base_year)
  den <- sum(amount * pv)
  per_year <- function(v) ifelse(amount > 0, v / amount, NA_real_)
  per_npv <- function(v) if (den > 0) sum(v * pv) / den else NA_real_
  id <- data.frame(tech = y$tech, group = y$group,
                   comm = paste(set$comms, collapse = "+"), region = y$region,
                   year = y$year, stringsAsFactors = FALSE)
  res$levcost <- data.frame(id, levcost = per_year(num(y$total)),
                            stringsAsFactors = FALSE)
  res$levcost_npv[] <- per_npv(num(y$total))
  cmp <- intersect(.levcost_comp_order, names(y))
  res$cost_breakdown <- do.call(rbind, lapply(cmp, function(k)
    data.frame(id, component = k, value = per_year(num(y[[k]])),
               stringsAsFactors = FALSE)))
  res$cost_breakdown_npv <- do.call(rbind, lapply(cmp, function(k)
    data.frame(id[1, c("tech", "group", "comm")], component = k,
               value = per_npv(num(y[[k]])), stringsAsFactors = FALSE)))
  rownames(res$cost_breakdown_npv) <- NULL
  y$output <- amount
  res$cost_yearly <- y
  res$mix <- if (den > 0) colSums(out * pv) / den
  unit <- if (is.na(set$unit[[1]])) "" else set$unit[[1]]
  res$units$activity <- unit
  res$units$output <- stats::setNames(ifelse(is.na(set$unit), "", set$unit),
                                      set$comms)
  res
}

# `fun` applied to each result of a list, a variant bundle rebuilt around them.
#' @noRd
.levcost_map <- function(lc, fun, ...) {
  at <- attributes(lc)
  out <- lapply(lc, fun, ...)
  attributes(out) <- at
  if (inherits(lc, "levcost_variants") && !is.null(at$variants))
    out <- .levcost_variants_object(
      out, data.frame(name = at$variants$variant, vintage = at$variants$vintage,
                      cluster = at$variants$cluster), at$base_tech)
  if (!is.null(at$method)) attr(out, "method") <- at$method
  out
}

# A result counted in another unit of output, `k` of which make its own.
#' @noRd
.levcost_count_in <- function(lc, k, unit) {
  if (inherits(lc, "levcost_list"))
    return(.levcost_map(lc, .levcost_count_in, k, unit))
  if (!inherits(lc, "levcost") || isTRUE(all.equal(k, 1))) return(lc)
  lc$levcost$levcost <- lc$levcost$levcost / k
  lc$levcost_npv <- lc$levcost_npv / k
  for (d in c("cost_breakdown", "cost_breakdown_npv"))
    if (!is.null(lc[[d]])) lc[[d]]$value <- lc[[d]]$value / k
  lc$units$activity <- unit
  if (is.data.frame(lc$units)) lc$units$unit <- unit else
    if (length(lc$units$output)) lc$units$output[] <- unit
  lc
}

# The main products of a process.
#' @noRd
.levcost_products <- function(object) {
  v <- if (inherits(object, "trade")) object@commodity else object@output$comm
  v <- unique(as.character(v))
  v[!is.na(v) & nzchar(v)]
}
