#' An S4 class to store results of a solved scenario
#'
#' @name class-modOut
#'
#' @description
#' The class is a part of the scenario object and stores the
#' results of a solved scenario. It is not intended to be used
#' as a standalone object.
#'
#' @slot sets `r get_slot_doc("modOut", "sets")`
#' @slot variables `r get_slot_doc("modOut", "variables")`
#' @slot duals `r get_slot_doc("modOut", "duals")`
#' @slot stage `r get_slot_doc("modOut", "stage")`
#' @slot solutionLogs `r get_slot_doc("modOut", "solutionLogs")`
#' @slot misc `r get_slot_doc("modOut", "misc")`
#'
#' @include class-modInp.R class-variable.R
#' @rdname class-modOut
#' @export
setClass("modOut",
  representation(
    sets = "list",
    # data = "list", # Should be removed
    variables = "list",
    duals = "list",
    stage = "character",
    solutionLogs = "data.frame",
    misc = "list"
  ),
  prototype(
    sets = list(),
    # data = list(),
    variables = list(),
    duals = list(variables = list(), constraints = list()),
    stage = character(),
    solutionLogs = data.frame(
      parameter = character(),
      value = character(),
      time = character()
    ),
    misc = list()
  ),
  S3methods = FALSE
)

setMethod("initialize", "modOut", function(.Object, ...) {
  .refuse_initialize_dots("modOut", NULL, ...)
  # Pre-populate `@variables` with one empty, correctly-typed `variable` per
  # declared variable, mirroring how `modInp`'s initialize builds `@parameters`
  # from `data-raw/parameters.yml`. `read_solution()` then fills them.
  #
  # A variable the solver skips (no non-zero values) keeps its empty skeleton,
  # so `getData()` still knows its column names -- which it could not when
  # `@variables` was a list that simply lacked the entry.
  .Object@variables <- .variables_from_spec()
  .Object
})
