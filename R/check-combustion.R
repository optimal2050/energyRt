#' Inputs with emission factors that are not burnt
#'
#' Lists the technology inputs whose commodity has emission factors
#' (`commodity@emis`) but whose `combustion` is 0 or not declared, so they emit
#' nothing. `combustion` defaults to 0: an input emits only where it is
#' declared, for example `input = list(comm = "COA", combustion = 1)`.
#'
#' @param x a `model` or a `scenario`.
#' @return A data frame with columns `tech`, `comm` and `combustion` (`0`, or
#'   `NA` where it is not declared), one row per input; no rows when every
#'   emitting input is burnt.
#' @family validation
#' @export
#' @examples
#' COA <- newCommodity("COA", emis = list(comm = "CO2", emis = 0.0946))
#' ECOA <- newTechnology("ECOA", input = list(comm = "COA"),
#'                       output = list(comm = "ELC"), cap2act = 1)
#' check_combustion(newModel("m", data = list(COA, ECOA)))
check_combustion <- function(x) {
  if (methods::is(x, "scenario")) x <- x@model
  if (!methods::is(x, "model")) {
    stop("check_combustion(): `x` must be a model or a scenario.", call. = FALSE)
  }
  none <- data.frame(tech = character(), comm = character(),
                     combustion = numeric(), stringsAsFactors = FALSE)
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
    hit <- inp$comm %in% emits & (is.na(cb) | cb == 0)
    if (!any(hit)) return(NULL)
    data.frame(tech = o@name, comm = as.character(inp$comm[hit]),
               combustion = cb[hit], stringsAsFactors = FALSE)
  })
  out <- do.call(rbind, rows)
  if (is.null(out)) return(none)
  out <- unique(out)
  out <- out[order(out$tech, out$comm), , drop = FALSE]
  rownames(out) <- NULL
  out
}

# The interpolation note: the inputs `check_combustion()` finds, printed.
#' @noRd
.say_combustion <- function(model) {
  cb <- tryCatch(check_combustion(model), error = function(e) NULL)
  if (is.null(cb) || !nrow(cb)) return(invisible(NULL))
  lab <- paste0(cb$tech, ": ", cb$comm,
                ifelse(is.na(cb$combustion), " (not declared)", " (0)"))
  .say("Inputs with emission factors that are not burnt (combustion 0):\n  ",
       paste(lab, collapse = "\n  "),
       "\nThey emit nothing. Declare `combustion` on the input to count ",
       "their emissions, e.g. input = list(comm = \"COA\", combustion = 1).")
  invisible(cb)
}
