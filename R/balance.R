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

.balance_schema <- function() {
  data.frame(scenario = character(), name = character(), comm = character(),
             region = character(), year = integer(), timeslice = character(),
             role = character(), value = numeric(), stringsAsFactors = FALSE)
}

#' Commodity balance of a solved scenario
#'
#' @description
#' The supply and use of one commodity, as the model's own balance equation
#' writes it: one row per variable per `(comm, region, year, timeslice)` cell,
#' with `value` signed by the variable's role, so the rows of a cell sum to
#' that cell's `vBalance`.
#'
#' @details
#' `eqBal` is two-term -- `vBalance = vOutTot - vInpTot` -- and the detail sits
#' one layer below, in `eqOutTot` / `eqInpTot`. `detail = "components"` returns
#' those fourteen variables, `detail = "totals"` the two; both sum to the same
#' `vBalance`. The rows are the solver's own output, so the sum reproduces
#' `vBalance` to solver tolerance rather than exactly, and a commodity whose
#' `limtype` is `LO` may legitimately show a surplus.
#'
#' Three things the balance does not say, each because the model does not put
#' it there:
#'
#' * **Losses do not appear as a row.** `vImportTot` is already net of a
#'   corridor's efficiency and `vStorageOutTot` of a store's round trip, so a
#'   loss row would double-count what these terms have already netted out.
#' * **Interregional and rest-of-world flows share two variables.**
#'   `vImportTot` and `vExportTot` carry both, so summing a balance over
#'   regions nets the interregional pair away -- the system balance, in which
#'   trade no longer appears.
#' * **`vTradeIrAOutTot` / `vTradeIrAInpTot` are a corridor's own auxiliary
#'   consumption**, not the traded commodity.
#'
#' @param object a solved `scenario`.
#' @param commodity character, the commodity to balance.
#' @param region,year,timeslice optional filters, as in [getData()].
#' @param timeframe passed to [getData()]: `"highest"` (the default, native
#'   resolution), `"lowest"` (normally `ANNUAL`), `"all"`, or a calendar level
#'   such as `"HOUR"`. A roll-up keeps the identity -- it applies the weight
#'   ratio the equation applies through `pTimesliceAgg`.
#' @param detail `"components"`, the fourteen `eqOutTot` / `eqInpTot`
#'   variables, or `"totals"`, just `vOutTot` and `vInpTot`.
#'
#' @return a data.frame with one row per cell and variable: `scenario`,
#'   `name` (the variable), `comm`, `region`, `year`, `timeslice`, `role`
#'   (`"source"` or `"sink"`) and `value`, signed so that sinks are negative
#'   and `sum(value)` over a cell is that cell's `vBalance`. A commodity with
#'   no flows gives a zero-row data.frame with the same columns.
#'
#' @examples
#' \dontrun{
#' # every hour of one province and milestone
#' b <- commodity_balance(scen, "ELC", region = "R10", year = 2050)
#'
#' # the identity the table is built on
#' library(dplyr)
#' b |>
#'   group_by(comm, region, year, timeslice) |>
#'   summarise(balance = sum(value), .groups = "drop")
#'
#' # the annual budget instead
#' commodity_balance(scen, "ELC", region = "R10", timeframe = "lowest")
#' }
#' @seealso [dual_price()] for the price of the same balance row,
#'   [verify_solution()] for the identity as a check, [getMix()] for the
#'   generation mix as a chart.
#' @family solving
#' @export
commodity_balance <- function(object, commodity, region = NULL, year = NULL,
                              timeslice = NULL, timeframe = "highest",
                              detail = c("components", "totals")) {
  detail <- match.arg(detail)
  if (!methods::is(object, "scenario")) {
    stop("commodity_balance() needs a solved `scenario`; got '",
         class(object)[1], "'.", call. = FALSE)
  }
  if (missing(commodity) || !length(commodity) || !is.character(commodity) ||
      any(is.na(commodity)) || any(!nzchar(commodity))) {
    stop("`commodity` names the commodity to balance, as in ",
         "commodity_balance(scen, \"ELC\").", call. = FALSE)
  }
  vars <- if (identical(detail, "totals")) {
    c("vOutTot", "vInpTot")
  } else {
    unname(unlist(.balance_components(), use.names = FALSE))
  }

  # the filters travel as getData()'s set arguments, and only when given: a
  # NULL `region` must mean "every region", not "a region named NULL"
  arg <- list(object, vars, comm = commodity, merge = TRUE,
              timeframe = timeframe)
  if (!is.null(region)) arg$region <- region
  if (!is.null(year)) arg$year <- year
  if (!is.null(timeslice)) arg$timeslice <- timeslice
  d <- do.call(getData, arg)
  if (is.null(d) || !NROW(d) || !"name" %in% names(d)) return(.balance_schema())

  rl <- .balance_roles(d$name)
  d$role <- rl$role
  d$value <- as.numeric(d$value) * rl$sign
  d <- d[, intersect(names(.balance_schema()), names(d)), drop = FALSE]
  # one block per cell, sources before sinks, so a cell reads as a balance
  ord <- intersect(c("comm", "region", "year", "timeslice"), names(d))
  d <- d[do.call(order, c(lapply(ord, function(k) d[[k]]),
                          list(factor(d$role, levels = c("source", "sink")),
                               d$name))), , drop = FALSE]
  rownames(d) <- NULL
  d
}
