#' An S4 class to specify the model set or parameter
#'
#' @description
#' Class `parameter` is used to represent the model set or parameter.
#' All parameters and sets used in the model are populated with data
#' from the model repository on the interpolation stage
#' and stored as a named list in `model@modInp@data` slot.
#' The class and related methods and functions are not
#' intended for direct use by the user.
#'
#' @slot name `r get_slot_doc("parameter", "name")`
#' @slot desc `r get_slot_doc("parameter", "desc")`
#' @slot type `r get_slot_doc("parameter", "type")`
#' @slot dimSets `r get_slot_doc("parameter", "dimSets")`
#' @slot defVal `r get_slot_doc("parameter", "defVal")`
#' @slot data `r get_slot_doc("parameter", "data")`
#' @slot interpolation `r get_slot_doc("parameter", "interpolation")`
#' @slot inClass `r get_slot_doc("parameter", "inClass")`
#' @slot misc `r get_slot_doc("parameter", "misc")`
#'
#' @name class-parameter
#'
#' @include class-model.R class-modelData.R
#' @family parameter
#' @export
#'
setClass(
  "parameter", # @parameter
  contains = "modelData",
  representation(
    name = "character", # @name name Name for GAMS
    desc = "character",
    type = "factor", # set, map, numpar, or bounds (Up / Lo /Fx)
    dimSets = "character", # @dimSets comma separated, order is matter
    defVal = "numeric", # @defVal Default value : zero value  for map,
    data = "data.frame", # @data Data for export
    # one for numpar, two for bounds
    interpolation = "character", # interpolation 'back.inter.forw'
    inClass = "data.frame",
    misc = "list"
  ),
  prototype(
    name = NULL,
    dimSets = NULL,
    type = factor(NA, c("set", "map", "numpar", "bounds")),
    defVal = NULL,
    interpolation = NULL,
    data = data.frame(),
    inClass = data.frame(
      class = character(),
      slot = character(),
      colName = character()
    ),
    # `nValues` (a cached nrow(@data)) was removed: `@data` is authoritative and
    # `nrow()` is one call. It survived as a row-count the GAMS/Pyomo/Julia
    # writers TRUNCATED `@data` to, so a stale count silently made those engines
    # write less data than GLPK for the same scenario.
    misc = list()
  ) # ,
)

# -- the interpolation rule vocabulary -------------------------------------- #
# A rule is a dot-joined set of tokens over the YEAR axis, with at most one of
# `inter`, `prev` and `next`:
#   back   extrapolate backward from the earliest anchor
#   inter  between anchors: linear
#   prev   between anchors: the value of the previous one
#   next   between anchors: the value of the next one
#   forw   extrapolate forward from the latest anchor
#
# `back`/`inter`/`prev`/`next`/`forw` is the CANONICAL spelling: it is what
# data-raw/parameters.yml stores, what `parameter@interpolation` reports and
# what the tests assert. Every alias below is accepted wherever a rule is
# given and normalised to canonical, so `bwd.mid.fwd` and `bwd.int.fwd` are
# just other ways to write `back.inter.forw`.
#
# The list is the union of what three separate definitions used to tolerate --
# this validator (canonical only), `interpolate_numpar()`'s `for|fwd|frw`
# regex and the legacy engine's literal greps -- so no rule that worked before
# stops working. A rule can still reach a parameter without passing this
# constructor, through `settings@interpolation`, which normalises too.
.interp_rule_aliases <- c(
  back = "back", bwd = "back", backward = "back",
  inter = "inter", int = "inter", mid = "inter",
  prev = "prev", "next" = "next",
  forw = "forw", forth = "forw", fwd = "forw", frw = "forw",
  forward = "forw"
)

#' Normalise an interpolation rule to its canonical spelling
#'
#' @param x character vector of rules, each a dot-joined set of direction
#'   tokens. `NA` and `""` pass through: an empty rule means "interpolate
#'   only" and is resolved downstream by `.interp_rule_token()`.
#' @returns `x` with every token replaced by its canonical spelling, in the
#'   canonical order `back.inter.forw`.
#' @noRd
.normalise_interp_rule <- function(x) {
  if (!length(x)) return(x)
  vapply(x, function(r) {
    if (is.na(r) || !nzchar(r)) return(r)
    tok <- strsplit(r, ".", fixed = TRUE)[[1]]
    tok <- tok[nzchar(tok)]
    if (!length(tok)) return("")
    hit <- .interp_rule_aliases[tok]
    if (anyNA(hit)) {
      stop("Unknown interpolation token(s) ",
           paste0("\"", tok[is.na(hit)], "\"", collapse = ", "),
           " in rule \"", r, "\". Accepted: ",
           paste(names(.interp_rule_aliases), collapse = ", "),
           call. = FALSE)
    }
    between <- intersect(c("inter", "prev", "next"), hit)
    if (length(between) > 1L) {
      stop("Interpolation rule \"", r, "\" names ",
           paste0("\"", between, "\"", collapse = " and "),
           "; the years between given ones take one of \"inter\", \"prev\" ",
           "and \"next\".", call. = FALSE)
    }
    canon <- c("back", "inter", "prev", "next", "forw")
    paste(canon[canon %in% hit], collapse = ".")
  }, character(1), USE.NAMES = FALSE)
}

setMethod("initialize", signature = "parameter",
  function(.Object,
           name,
           dimSets,
           type,
           check = NULL,
           defVal = 0,
           interpolation = "back.inter.forw",
           inClass = NULL,
           colName = NULL,
           cls = NULL,
           slot = NULL,
           dropIfEmpty = NULL,
           prune = NULL) {

    if (!is.character(name) || length(name) != 1 || !check_name(name)) {
      stop(paste('Wrong name: "', name, '"', sep = ""))
    }
    if (any(!is.character(dimSets)) || # length(dimSets) == 0 ||
      any(!(dimSets %in% .dimSets))) {
      stop("Unknown dimSets: ", dimSets, "\nParameter: ", name)
    }
    if (all(type != levels(.Object@type))) stop("Wrong type")
    if (length(check) != 0 && (length(check) != 1 || !is.function(check))) {
      stop("Wrong check function")
    }
    if (any(!is.numeric(defVal))) stop("Wrong defVal value")
    if (any(!is.character(interpolation))) stop("Wrong interpolation rule")
    # accepts every alias and stores the canonical spelling; an unknown token
    # errors with the accepted set, where this used to say "Wrong
    # interpolation rule" for anything it could not strip -- including the
    # aliases the documentation promised
    interpolation <- .normalise_interp_rule(interpolation)
    if (type == "numpar" && length(defVal) != 1) stop("Wrong defVal value")
    if (type == "bounds" && length(defVal) == 0) stop("Wrong defVal value")
    if (type == "bounds" && length(defVal) == 1) defVal <- rep(defVal, 2)
    if (type == "numpar" && length(interpolation) != 1) {
      stop("Wrong interpolation rule")
    }
    if (type == "bounds" && length(interpolation) == 0) {
      stop("Wrong interpolation rule")
    }
    if (type == "bounds" && length(interpolation) == 1) {
      interpolation <- rep(interpolation, 2)
    }
    .Object@name <- name
    .Object@dimSets <- dimSets
    .Object@type[] <- type
    if (!is.null(check)) .Object@check <- check
    .Object@defVal <- defVal
    .Object@interpolation <- interpolation
    data <- as.data.frame(array(character(), c(0, length(.dimSets)),
                                dimnames = list(character(), .dimSets)),
                          stringsAsFactors = FALSE)
    data$type <- factor(levels = c("lo", "up"))
    data$value <- numeric()
    data$year <- integer()
    data$yearp <- integer()

    if (type == "bounds") dimSets <- c(dimSets, "type")
    if (any(type == c("numpar", "bounds"))) dimSets <- c(dimSets, "value")
    .Object@data <- data[, dimSets, drop = FALSE] |> as.data.table()
    # Not `select(all_of(dimSets))`: it drops duplicated columns.
    if (any(!is_null(inClass), !is_null(cls), !is_null(slot),
             !is_null(colName) && any(colName != ""))) {
      # add the record
      if (nrow(.Object@inClass) > 0)
        .say("multiple records in parameter ", name, "@inClass")
      if (!is.null(inClass)) {
        .Object@inClass <- bind_rows(.Object@inClass, inClass)
      } else {
      .Object@inClass <- .Object@inClass |>
        add_row(
          class = cls,
          slot = slot,
          colName = colName)
      }
    }
    # Per-parameter default policy (overrides the global `drop_default` of
    # `interpolate_parameters`). `dropIfEmpty = TRUE` lets a parameter collapse
    # to empty when all its values equal the default, so an unused constraint is
    # dropped; `FALSE` keeps the default-valued rows so a structurally required
    # parameter (e.g. `pTechCap2act`) is always emitted. `NULL` (absent in the
    # spec) falls back to the global flag.
    if (!is.null(dropIfEmpty) && length(dropIfEmpty) == 1 &&
        !is.na(dropIfEmpty)) {
      .Object@misc$dropIfEmpty <- as.logical(dropIfEmpty)
    }
    # `prune: { value: v }` (parameters.yml) lets `drop_default_values()` drop rows
    # equal to `v` (lossless when `v == defVal`; absent tuples read as default).
    # The dependent variable-column removal is multimod `trim`'s cascade job.
    if (!is.null(prune)) {
      .Object@misc$prune <- prune
    }
    .Object
  }
)

#' @family parameter
#' @noRd
newParameter <- function(...) new("parameter", ...)

#' @family parameter
#' @noRd
newSet <- function(dimSets) {
  if (length(dimSets) != 1) stop("Sets must have only one dimension")
  newParameter(dimSets, dimSets, "set")
}


# .dat2par: NULL ####
setMethod(
  ".dat2par", signature(obj = "parameter", data = "NULL"),
  function(obj, data) {
    return(obj)
  }
)

# .dat2par: data.frame ####
setMethod(
  ".dat2par", signature(obj = "parameter", data = "data.frame"),
  function(obj, data) {
    if (!is.data.table(data)) { # DEBUG
    }
    if (nrow(data) > 0) {
      if (ncol(data) != ncol(obj@data) ||
        any(sort(colnames(data)) != sort(colnames(obj@data)))) {
        stop("Parameter dimensions mismatch: ", obj@name)
      }
      data <- select(data, all_of(colnames(obj@data)))
      if (any(colnames(data) == "type")) {
        if (any(!(data$type %in% c("lo", "up")))) {
          stop("Wrong type of bounds in parameter ", obj@name, "\n",
               "Expected: lo, up\nGot: ", paste(unique(data$type), collapse = ", "),
               "\nParameter: ", obj@name, "\nData:\n", head(data), "\n")
        }
        data$type <- factor(data$type, levels = c("lo", "up"))
      }
      for (i in colnames(data)[sapply(data, class) == "factor"]) {
        if (i != "type") data[[i]] <- as.character(data[[i]])
      }
      if (nrow(obj@data) > 0) {
        # per column BY NAME: comparing the two `sapply(class)` vectors
        # positionally errors on any column whose class() has two elements
        # (an ordered factor, a datetime) and names no column when it fails
        nm <- colnames(obj@data)
        cls <- function(x, k) paste(class(x[[k]]), collapse = "/")
        bad <- nm[!vapply(nm, function(k)
          identical(class(data[[k]]), class(obj@data[[k]])), logical(1))]
        if (length(bad) > 0) {
          stop("Column classes mismatch in parameter ", obj@name, ":\n",
               paste0("  ", bad, ": expected ",
                      vapply(bad, cls, character(1), x = obj@data),
                      ", got ", vapply(bad, cls, character(1), x = data),
                      collapse = "\n"), "\n")
        }
      }
      data <- drop_na(data)
      if (nrow(data) != 0) {
        if (isOnDisk(obj)) {
          # An ON-DISK parameter keeps its rows in the store, and
          # `get_data_slot()` reads the store and falls back to `@data` only
          # when that read comes back NULL -- so appending here would write
          # rows no reader ever sees. `d2p()` is the storage-aware writer: it
          # appends to the store, or parks the chunk in bulk mode where
          # `get_data_slot()` merges it. Silent before: the coarse-region rows
          # of `pWacc` were added by `.extend_rate_to_coarse()` and lost, and
          # `.eac_one()` then refused a coarse-declared invcost it could not
          # find a rate for.
          obj <- d2p(obj, as.data.frame(data), NULL)
        } else {
          obj@data <- rbindlist(list(as.data.table(obj@data),
                                     as.data.table(data)), use.names = TRUE)
        }
      }
    }
    obj@data <- .force_year_class_df(obj@data)
    obj@data <- .force_value_class_df(obj@data)
    obj
  }
)


# .dat2par: character ####
setMethod(
  ".dat2par", signature(obj = "parameter", data = "character"),
  function(obj, data) {
    if (obj@type != "set") {
      .say("Error: ", obj@name, " parameter:")
      print(head(data))
      stop("Set type of parameter is expected for the character data. \n",
           "Parameter: ", obj@name, ", data: ", head(data), "...")
    }
    if (!all(is.character(data)) ) {
      stop("Assigning non-character (", class(data),
           ") data to the character set ", obj@name)
    }
    if (length(data) == 0) {
      obj@data <- as.data.table(obj@data)
      return(obj)
    }
    obj@data <- rbindlist(list(as.data.table(obj@data), as.data.table(data)),
                          use.names = FALSE)
    if (isDebug() && ncol(obj@data) != 1)
      cli::cli_warn("Set {obj@name}: expected one column, got {ncol(obj@data)}.")
    if (isDebug() && is.factor(obj@data[[1]]))
      cli::cli_warn("Set {obj@name}: column is a factor, not character.")
    obj
  }
)

# .dat2par: numeric ####
setMethod(
  ".dat2par", signature(obj = "parameter", data = "numeric"),
  function(obj, data) {
    if (obj@type != "set") {
      stop("Set type of parameter is expected for the numeric data. \n",
           "Parameter: ", obj@name, ", data: ", head(data), "...")
    }
    if (!all(is.numeric(data))) {
      stop("Assigning non-numeric (", class(data),
           ") data to the numeric set ", obj@name)
    }
    if (length(data) == 0) {
      obj@data <- as.data.table(obj@data)
      return(obj)
    }
    obj@data <- rbindlist(list(as.data.table(obj@data), as.data.table(data)),
                          use.names = FALSE)
    obj@data <- .force_year_class_df(obj@data)
    obj@data <- .force_value_class_df(obj@data)
    obj
  }
)

.resetParameter <- function(x) {
  x@data <- x@data[0, , drop = FALSE]
  x
}


# Deprecated spelling of `get_data_slot()` (obj2modInp.R), kept because ~120 call
# sites use it. It used to read `@data` directly and truncate to the `nValues`
# row-count cache, which meant every one of those call sites saw ZERO rows for an
# on-disk parameter. Aliasing it to the on-disk-aware reader fixes that.
.get_data_slot <- function(obj) get_data_slot(obj)

setGeneric('addMultipleSet',
           function(obj, dimSets) standardGeneric("addMultipleSet"))

# mapping character ####
setMethod(
  "addMultipleSet", signature(obj = "parameter", dimSets = "character"),
  function(obj, dimSets) {
    dimSets <- dimSets[!(dimSets %in% obj@data[[1]])]
    if (length(dimSets) == 0) {
      obj
    } else {
      gg <- data.frame(dimSets)
      colnames(gg) <- obj@dimSets
      gg <- as.data.table(gg)
      .dat2par(obj, gg)
    }
  }
)

# mapping numeric ####
setMethod(
  "addMultipleSet", signature(obj = "parameter", dimSets = "numeric"),
  function(obj, dimSets) {
    dimSets <- dimSets[!(dimSets %in% obj@data[[1]])]
    if (length(dimSets) == 0) {
      obj
    } else {
      gg <- data.frame(dimSets)
      colnames(gg) <- obj@dimSets
      gg <- as.data.table(gg)
      .dat2par(obj, gg)
    }
  }
)

# print parameter ####
#' @export
#' @rdname print
setMethod("print", "modelData", function(x, ...) {
  # `get_data_slot()`, not `@data`: an on-disk object holds an empty `@data` and
  # would otherwise always print as "is empty".
  d <- get_data_slot(x)
  cls <- class(x)[1]
  if (is.null(d) || nrow(d) == 0) {
    cat(cls, ' "', x@name, '" is empty\n', sep = "")
  } else {
    cat(cls, ' "', x@name, '"\n', sep = "")
    print(d)
  }
})


