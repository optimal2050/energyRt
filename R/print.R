# print methods for the energyRt classes ##############################


#' Print methods for the energyRt classes
#'
#' @description
#' Typing an object, or `print(x)`, prints a header and the table of each slot
#' that carries data: the columns in use, the first and last rows, and below it
#' the names of the unused columns. The numbers beside the name of a slot are
#' its rows and all its columns. The arguments show the whole structure of the
#' class and the default values, or print a tree or a summary in place of the
#' tables.
#'
#' @details
#' `format`, `full`, `show_defaults`, `n` and `topn` are for the declaration
#' classes: commodity, technology, storage, supply, demand, import, export,
#' trade, weather, tax, subsidy, costs, constraint and horizon. The output uses
#' the width of the console, `getOption("width")`.
#'
#' The defaults are those of the package, or the object's own where its
#' `defVal` slot sets one, marked `(set here)`. The `config` of a model can
#' replace a package default, which the object alone does not show.
#'
#' @param x the object to print.
#' @param format how the slots are shown:
#'   * `"table"`: the table of each slot;
#'   * `"tree"`: the slots, their columns and the values, or the range, of each
#'     column, as a tree in the manner of `lobstr::tree()`, in colour where the
#'     console has it;
#'   * `"summary"`: one entry per slot, with its rows, the sets its values apply
#'     to, and the values as a number or a range.
#'
#'   The default is the option `print_format`, `"table"` unless set, which also
#'   decides what typing an object prints: `set_option("print_format", "tree")`,
#'   or `options(energyRt.print_format = "tree")` in `.Rprofile`.
#' @param full logical, show every slot, those without data included, and every
#'   column.
#' @param show_defaults logical, show the default values of the unused columns,
#'   in the slots shown.
#' @param n in the `"table"` format, a table with more rows than `n` is cut to its first and last rows;
#'   `Inf` prints every row. The default is `getOption("energyRt.print_rows")`,
#'   or 10, and at least 100 with `full = TRUE`.
#' @param topn number of rows at each end of a table that is cut. The default
#'   is `getOption("energyRt.print_topn")`, or 5.
#' @param ... passed to the dispatched print method.
#'
#' @seealso [object_tree()] for the structure as an object.
#' @md
#'
#' @examples
#' # the tables that carry data
#' tech <- newTechnology(
#'   "ECOAL",
#'   desc    = "Coal power plant",
#'   input   = data.frame(comm = "COA", unit = "MWh"),
#'   output  = data.frame(comm = "ELC", unit = "MWh"),
#'   units   = data.frame(capacity = "MW", activity = "MWh", currency = "kUSD"),
#'   ceff    = data.frame(comm = "COA", cinp2use = 0.4),
#'   invcost = data.frame(invcost = 2000),
#'   olife   = data.frame(olife = 30),
#'   cap2act = 8760
#' )
#' print(tech)
#'
#' # as a tree, and as a summary
#' print(tech, format = "tree")
#' print(tech, format = "summary")
#'
#' # the format of every object printed from here on
#' old <- set_option("print_format", "tree")
#' tech
#' set_option("print_format", "table")
#'
#' # every slot and column of the class, with the default values
#' print(tech, full = TRUE, show_defaults = TRUE)
#'
#' # a model lists its data, calendar, regions and horizon
#' topia_elc <- topia$modules$electricity
#' mod <- newModel("TOPIA", data = topia_elc$repo,
#'                 calendar = topia$modules$calendars$d365_h24_1dps,
#'                 region = topia_elc$regions,
#'                 horizon = topia$modules$horizons$BY2025_50_by10)
#' mod <- setGeoscale(mod, topia_elc$geoscale)
#' print(mod)
#'
#' # the configuration object behind it
#' print(mod@config)
#' @include class-model.R class-modInp.R
#' @export
#'
setGeneric("print", function(x, ...) UseMethod("print"))

# Print modInp ####
#' @export
setMethod("print", "modInp", function(x, ...) {
  if (length(x@parameters) == 0) {
    cat("There is no data\n")
  } else {
    for (i in 1:length(x@parameters)) {
      print(x@parameters[[i]])
    }
  }
})

#------------------------------------------------------------------------------
#' @method print model
#' @rdname print
#' @export
print.model <- function(x, ...) {
  # print model
  if_print_data_frame <- function(x, sl) {
    if (nrow(slot(x, sl)) != 0) {
      cat("\n", sl, "\n")
      print(slot(x, sl))
      cat("\n")
    }
  }
  cat("Name: ", x@name, "\n")
  if (length(x@desc) != 0 && x@desc != "") cat("desc: ", x@desc, "\n")
  #   }
  # }
}

#' @export
setMethod("print", "model", function(x, ...) {
  print.model(x, ...)
})

#' @export
setMethod("show", "model", function(object) {
  print(object)
})

#------------------------------------------------------------------------------

#' @method print scenario
#' @rdname print
#' @export
print.scenario <- function(x, ...) {
  cat("Name: ", x@name, "\n")
  if (length(x@desc) != 0 && x@desc != "") cat("desc: ", x@desc, "\n")
  if (!is.null(x@model)) {
    cat("Model:\n")
    print(x@model)
  }
}

#------------------------------------------------------------------------------

#------------------------------------------------------------------------------

#------------------------------------------------------------------------------
#' @method print config
#' @rdname print
#' @export
print.config <- function(x, ...) {
  # print model
  if_print_data_frame <- function(x, sl) {
    if (nrow(slot(x, sl)) != 0) {
      cat("\n", sl, "\n")
      print(slot(x, sl))
      cat("\n")
    }
  }
  if_print_data_frame(x, "debug")
  if_print_data_frame(x, "discount")
  if_print_data_frame(x, "defVal")
  if_print_data_frame(x, "interpolation")
}
