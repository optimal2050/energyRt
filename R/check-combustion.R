#' Check `combustion` of the inputs with emission factors
#'
#' Lists the technology inputs whose commodity has emission factors
#' (`commodity@emis`) and whose `combustion` is
#'
#' * 0 or not declared, so they emit nothing. `combustion` defaults to 0: an
#'   input emits only where it is declared, for example
#'   `input = list(comm = "COA", combustion = 1)`;
#' * beyond 1 or -1, so they emit, or remove, more than the fuel contains.
#'   A negative value removes the emission, as biomass with carbon capture does.
#'
#' @param x a `model` or a `scenario`.
#' @return A data frame with columns `tech`, `comm`, `combustion` (`NA` where it
#'   is not declared) and `issue` (`"not burnt"` or `"beyond 1"`), one row per
#'   input; no rows when there is nothing to report.
#' @family validation
#' @export
#' @examples
#' COA <- newCommodity("COA", unit = "PJ",
#'                     emis = list(comm = "CO2", unit = "kt/PJ", emis = 94.6))
#' ECOA <- newTechnology("ECOA", input = list(comm = "COA", unit = "PJ"),
#'                       output = list(comm = "ELC", unit = "PJ"),
#'                       units = list(capacity = "GW", activity = "PJ"),
#'                       cap2act = 31.536)
#' check_combustion(newModel("m", data = list(COA, ECOA)))
check_combustion <- function(x) {
  if (methods::is(x, "scenario")) x <- x@model
  if (!methods::is(x, "model")) {
    stop("check_combustion(): `x` must be a model or a scenario.", call. = FALSE)
  }
  none <- data.frame(tech = character(), comm = character(),
                     combustion = numeric(), issue = character(),
                     stringsAsFactors = FALSE)
  objs <- .model_objects(x)
  emits <- unlist(lapply(objs, function(o) {
    if (!methods::is(o, "commodity") || !nrow(o@emis)) return(NULL)
    v <- suppressWarnings(as.numeric(o@emis$emis))
    if (any(!is.na(v) & v != 0)) o@name
  }))
  if (!length(emits)) return(none)
  rows <- lapply(objs, function(o) {
    if (!methods::is(o, "technology") || !nrow(o@input)) return(NULL)
    inp <- o@input
    cb <- if ("combustion" %in% names(inp)) as.numeric(inp$combustion) else
      rep(NA_real_, nrow(inp))
    issue <- ifelse(is.na(cb) | cb == 0, "not burnt",
                    ifelse(abs(cb) > 1 + 1e-9, "beyond 1", NA_character_))
    hit <- inp$comm %in% emits & !is.na(issue)
    if (!any(hit)) return(NULL)
    data.frame(tech = o@name, comm = as.character(inp$comm[hit]),
               combustion = cb[hit], issue = issue[hit], stringsAsFactors = FALSE)
  })
  out <- do.call(rbind, rows)
  if (is.null(out)) return(none)
  out <- unique(out)
  out <- out[order(out$tech, out$comm), , drop = FALSE]
  rownames(out) <- NULL
  out
}

# The interpolation notes: the inputs `check_combustion()` finds, printed.
#' @noRd
.say_combustion <- function(model) {
  cb <- tryCatch(check_combustion(model), error = function(e) NULL)
  if (is.null(cb) || !nrow(cb)) return(invisible(NULL))
  far <- cb[cb$issue == "beyond 1", , drop = FALSE]
  if (nrow(far))
    .say("Inputs with a combustion beyond 1 or -1:\n  ",
         paste0(far$tech, ": ", far$comm, " (", far$combustion, ")",
                collapse = "\n  "),
         "\nThey emit, or remove, more than the fuel contains. `combustion` is ",
         "a share, not a percentage.")
  cb <- cb[cb$issue == "not burnt", , drop = FALSE]
  if (!nrow(cb)) return(invisible(NULL))
  lab <- paste0(cb$tech, ": ", cb$comm,
                ifelse(is.na(cb$combustion), " (not declared)", " (0)"))
  .say("Inputs with emission factors that are not burnt (combustion 0):\n  ",
       paste(lab, collapse = "\n  "),
       "\nThey emit nothing. Declare `combustion` on the input to count ",
       "their emissions, e.g. input = list(comm = \"COA\", combustion = 1).")
  invisible(cb)
}

# The interpolation note: an emission some process removes (negative
# `combustion`) whose balance may not go below zero, on the commodity itself or
# on an aggregate that counts it.
#' @noRd
.say_net_removal <- function(model) {
  objs <- tryCatch(.model_objects(model), error = function(e) list())
  is_c <- vapply(objs, methods::is, logical(1), "commodity")
  comms <- objs[is_c]
  names(comms) <- vapply(comms, function(o) o@name, character(1))
  fuel <- unlist(lapply(objs[!is_c], function(o) {
    if (!methods::is(o, "technology") || !nrow(o@input)) return(NULL)
    as.character(o@input$comm[!is.na(o@input$combustion) & o@input$combustion < 0])
  }))
  fuel <- intersect(fuel, names(comms))
  if (!length(fuel)) return(invisible(NULL))
  ems <- unique(unlist(lapply(comms[fuel], function(o) as.character(o@emis$comm))))
  up <- names(comms)[vapply(comms, function(o) any(o@agg$comm %in% ems), logical(1))]
  lim <- intersect(unique(c(ems, up)), names(comms))
  lim <- lim[vapply(comms[lim], function(o) !identical(as.character(o@limtype), "FREE"),
                    logical(1))]
  if (!length(lim)) return(invisible(NULL))
  .say("Removed by a process (negative combustion), with a limit on the balance: ",
       paste(sort(lim), collapse = ", "),
       "\nThe total of a region cannot go below zero, which can make the model ",
       "infeasible. Where a net removal is meant, declare the commodity with ",
       "limtype = \"FREE\".")
  invisible(lim)
}
