# User costs (newCosts()) and emission prices in levcost().

# ---- emission prices -----------------------------------------------------

.LEVCOST_EMIS <- "EMISCOST_"

# The taxes that charge the prices `emis_costs` on the balance of an emission.
#' @noRd
.levcost_emis_taxes <- function(emis_costs) {
  v <- .levcost_check_emis(emis_costs)
  lapply(names(v), function(cm)
    newTax(paste0(.LEVCOST_EMIS, cm), comm = cm, tax = data.frame(bal = v[[cm]])))
}

#' @noRd
.levcost_check_emis <- function(emis_costs) {
  if (!length(emis_costs)) return(numeric())
  v <- unlist(emis_costs)
  if (!is.numeric(v) || is.null(names(v)) || any(!nzchar(names(v))) ||
      anyDuplicated(names(v)) || any(!is.finite(v))) {
    stop("levcost(): `emis_costs` gives a price per emission, e.g. c(CO2 = 50).",
         call. = FALSE)
  }
  v
}

.levcost_is_emis <- function(x) startsWith(x, .LEVCOST_EMIS)

# A price that would count as zero only because the data is not there is
# refused: a name that nothing in `comms` or on the process has, and a burnt
# fuel without its commodity object.
#' @noRd
.levcost_emis_known <- function(emis_costs, techs, comms, name) {
  v <- .levcost_check_emis(emis_costs)
  if (!length(v)) return(invisible())
  burnt <- unique(unlist(lapply(techs, function(t) {
    if (!inherits(t, "technology") || !"combustion" %in% names(t@input)) return(NULL)
    as.character(t@input$comm[!is.na(t@input$combustion) & t@input$combustion != 0])
  })))
  bare <- setdiff(burnt, names(comms))
  if (length(bare)) {
    stop("levcost(): '", name, "' burns ", paste(bare, collapse = ", "),
         ", whose emission factors are not known. Give the commodity with its ",
         "`emis` table in `repo`.", call. = FALSE)
  }
  own <- unlist(lapply(techs, function(t) c(
    if (.hasSlot(t, "input")) as.character(t@input$comm),
    if (.hasSlot(t, "output")) as.character(t@output$comm),
    if (.hasSlot(t, "aux")) as.character(t@aux$acomm))))
  known <- c(names(comms), own,
             unlist(lapply(comms, function(o) as.character(o@emis$comm))))
  miss <- setdiff(names(v), known)
  if (length(miss)) {
    stop("levcost(): ", paste(miss, collapse = ", "), " in `emis_costs` is not an ",
         "emission of '", name, "' nor of a commodity in `repo`.", call. = FALSE)
  }
  invisible()
}

# The price of each emission with that of the aggregates it belongs to.
#' @noRd
.levcost_emis_prices <- function(emis_costs, comms) {
  v <- .levcost_check_emis(emis_costs)
  res <- list()
  add <- function(cm, p, seen) {
    res[[cm]] <<- (res[[cm]] %||% 0) + p
    a <- if (is.null(comms[[cm]])) NULL else comms[[cm]]@agg
    for (i in seq_len(NROW(a))) {
      k <- as.character(a$comm[i])
      if (!k %in% seen && !is.na(a$agg[i])) add(k, p * a$agg[i], c(seen, k))
    }
  }
  for (cm in names(v)) add(cm, v[[cm]], cm)
  unlist(res)
}

# Yearly cost of the emissions of a storage or a trade, its auxiliary flows:
# what it releases less what it takes in. `value(ctx, side)` values one side.
#' @noRd
.levcost_aux_emission <- function(ctx, emis_costs, comms, value) {
  p <- .levcost_emis_prices(emis_costs, comms)
  ctx$aux_price <- function(cm, region) rep(p[[cm]], length(ctx$hor_years))
  ctx$aux_outputs <- intersect(.levcost_aux_comms(ctx$object, "aout"), names(p))
  ctx$aux_inputs <- intersect(.levcost_aux_comms(ctx$object, "ainp"), names(p))
  value(ctx, "aout") - value(ctx, "ainp")
}

# ---- user costs ----------------------------------------------------------

.LEVCOST_PROC_DIM <- c(technology = "tech", storage = "stg", trade = "trade")

#' @noRd
.levcost_repo_costs <- function(repo) {
  objs <- if (inherits(repo, "repository")) repo@data else
    if (is.list(repo)) repo else list()
  Filter(function(o) inherits(o, "costs"), objs)
}

# Reports the user costs on a variable without a process, which are of no
# process in particular.
#' @noRd
.levcost_say_costs <- function(costs) {
  for (x in costs) {
    if (any(.process_dims %in% .variable_set[[x@variable]])) next
    .say("levcost(): the user cost '", x@name, "' is on ", x@variable,
         ", which names no process; it is left out.")
  }
}

# The user costs that reach the processes `procs`, reduced to them, to one region
# and to the commodities `comms`: the regions of a mini-model are stand-ins, so
# the kept rows carry none, and its years are not those of the rates, which are
# interpolated here. A row naming a base stands for its variants in `prov`.
#' @noRd
.levcost_user_costs <- function(costs, procs, prov, region, comms, years,
                                class = "technology") {
  key <- .LEVCOST_PROC_DIM[[class]]
  one <- function(x) {
    if (!key %in% .variable_set[[x@variable]]) return(NULL)
    rows <- function(d, na_all) {
      if (key %in% names(d)) {
        v <- as.character(d[[key]])
        d <- do.call(rbind, lapply(procs, function(p) {
          base <- if (is.null(prov)) character() else
            as.character(prov$base[match(p, prov$name)])
          e <- d[v %in% c(p, base) | (na_all & is.na(v)), , drop = FALSE]
          if (nrow(e)) e[[key]] <- p
          e
        }))
      }
      if ("region" %in% names(d)) {
        d <- d[as.character(d$region) %in% region | (na_all & is.na(d$region)), ,
               drop = FALSE]
        d$region <- NULL
      }
      if ("comm" %in% names(d))
        d <- d[as.character(d$comm) %in% comms | (na_all & is.na(d$comm)), ,
               drop = FALSE]
      d
    }
    if (nrow(x@subset)) {
      d <- rows(as.data.frame(x@subset), TRUE)
      if ("year" %in% names(d))
        d <- d[is.na(d$year) | d$year %in% years, , drop = FALSE]
      if (!nrow(d)) return(NULL)
      d <- unique(d[, !vapply(d, function(v) all(is.na(v)), logical(1)), drop = FALSE])
      x@subset <- if (ncol(d)) d else data.frame()
    }
    if (nrow(x@mult)) {
      d <- rows(as.data.frame(x@mult), FALSE)
      if (!nrow(d)) return(NULL)
      if ("year" %in% names(d)) {
        by <- setdiff(names(d), c("year", "value"))
        g <- if (length(by)) interaction(d[by], drop = TRUE) else
          factor(rep(1, nrow(d)))
        d <- do.call(rbind, lapply(split(d, g), function(e) {
          r <- data.frame(year = years, value = .la_series(
            e, "value", years, region, what = paste0("the user cost '", x@name, "'")))
          for (b in by) r[[b]] <- e[[b]][1]
          r[c(by, "year", "value")]
        }))
        rownames(d) <- NULL
      }
      if (ncol(d) > 1) x@mult <- d else {
        x@mult <- data.frame()
        x@defVal <- d$value[1]
      }
    }
    x
  }
  Filter(Negate(is.null), lapply(costs, one))
}

# The user costs of the processes `procs` alone, for a model that holds only
# them.
#' @noRd
.levcost_costs_of <- function(costs, procs, class = "technology") {
  key <- .LEVCOST_PROC_DIM[[class]]
  Filter(Negate(is.null), lapply(costs, function(x) {
    for (s in c("subset", "mult")) {
      d <- methods::slot(x, s)
      if (!key %in% names(d)) next
      d <- d[d[[key]] %in% procs, , drop = FALSE]
      if (!nrow(d)) return(NULL)
      methods::slot(x, s) <- d
    }
    x
  }))
}

# Yearly user cost of a storage: the rate times the flow or the capacity it is
# on. `flows` holds, by variable, the commodity (NA for a capacity) and the
# yearly values. A cost on another variable is reported.
#' @noRd
.levcost_flow_costs <- function(costs, flows, years, what, verbose = TRUE) {
  total <- rep(0, length(years))
  for (x in costs) {
    f <- flows[[x@variable]]
    by_slice <- "timeslice" %in% c(names(x@subset), names(x@mult))
    if (is.null(f) || by_slice) {
      if (verbose)
        .say("levcost(): the user cost '", x@name, "' on ", x@variable,
             if (by_slice) " by timeslice", " is not counted for ", what, ".")
      next
    }
    pick <- function(d) {
      if ("comm" %in% names(d) && !is.na(f$comm))
        d <- d[is.na(d$comm) | d$comm == f$comm, , drop = FALSE]
      d
    }
    s <- pick(x@subset)
    on <- if (!nrow(x@subset)) rep(TRUE, length(years)) else
      if (!nrow(s)) rep(FALSE, length(years)) else
        if (!"year" %in% names(s) || anyNA(s$year)) rep(TRUE, length(years)) else
          years %in% s$year
    rate <- if (nrow(x@mult))
      .la_series(pick(x@mult), "value", years, NA_character_, default = 0) else
        rep(x@defVal, length(years))
    total <- total + on * rate * f$value
  }
  total
}
