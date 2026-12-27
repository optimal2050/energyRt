# slice -> timeslice (v0.80 rename) -------------------------------------------
# The pre-rename `slice` column/element name was accepted with a warning until
# v0.90; it is now refused. Kept package-wide so every entry point
# (.data2slots, newCalendar timetables, constraint for.each lists, fold dims)
# refuses it the same way and names where it came from -- a renamed dimension
# that is silently accepted at one entry point and not another is worse than a
# break.
.slice_compat_env <- new.env(parent = emptyenv())

# Cached empty instance of a class, read for the SCHEMA of its data.frame slots
# (column names and types). Prototypes are empty, so one per class is cheap.
.proto_env <- new.env(parent = emptyenv())

#' @noRd
.proto <- function(class_name) {
  k <- as.character(class_name)[1]
  p <- .proto_env[[k]]
  if (is.null(p)) {
    p <- new(k)
    .proto_env[[k]] <- p
  }
  p
}

#' @noRd
.rename_slice_compat <- function(nms, where) {
  i <- !is.na(nms) & nms == "slice"
  if (any(i)) {
    stop("`slice` was renamed to `timeslice` in energyRt v0.80 and is no ",
         "longer accepted (v0.90): rename it in ", where, ".", call. = FALSE)
  }
  nms
}

#' An internal function to add data to slots of a new S4-class object or update a given one.
#'
#' @description
#' This function creates and adds data/parameters to `energyRt` classes. It is recommended to to use wrapper functions such as `newTechnology`, `newCommodity`, etc. with guided names of each class slots.
#'
# The `@units` money column was `costs` up to 0.91 and is `currency` now: the
# token always substituted money, never a cost, so `costs` named the quantity
# the formula builds by dividing. Accepted on input and normalised here, the
# same device as `.rename_slice_compat()` above, so an object stores one
# spelling. `.resolve_base_units()` also reads `costs` from an object
# serialized before the rename, which no constructor touches.
#' @noRd
.rename_units_compat <- function(nms, where) {
  i <- which(nms == "costs")
  if (!length(i) || "currency" %in% nms) return(nms)
  nms[i] <- "currency"
  nms
}

# `unit =` is the constructor shorthand for the object's own measure, which
# lives in `@units` since 0.92 -- the `comm` column for a commodity or a flow
# class, `wval` for weather, since a weather series measures no commodity. The
# argument stays because every example and vignette writes it; folding it here
# keeps the slot the only place the value is stored.
#' @noRd
.unit_arg_column <- function(class_name) {
  if (identical(as.character(class_name)[1], "weather")) "wval" else "comm"
}

# Which constructor arguments fold into which `@units` column, per class. Only
# arguments that WERE slots are listed: `currency =` reached `config@currency`
# and must keep working, while a class that never accepted it keeps rejecting
# it rather than silently absorbing it.
#' @noRd
.unit_arg_folds <- function(class_name) {
  cl <- as.character(class_name)[1]
  if (cl %in% c("config", "settings")) return(c(currency = "currency"))
  # a demand measures two of its own columns: the quantity in `@demand` and
  # the multiplier in `@scale`. Exactly one of them carries the commodity's
  # unit, which is what tells a shape from a level (see `@scale`).
  if (identical(cl, "demand")) {
    return(c(unit = .unit_arg_column(cl), scale_unit = "scale"))
  }
  c(unit = .unit_arg_column(cl))
}

# Fold `unit =` into the `units` argument, carrying the object's existing row
# forward: the data.frame path below REPLACES a slot, so without the carry
# `update(obj, unit = "PJ")` would drop a declared `currency` beside it.
# Precedence is stored row, then `unit =`, then an explicit `units =`.
#' @noRd
.fold_unit_arg <- function(arg, class_name, obj) {
  slots <- methods::getSlots(class_name)
  if (!("units" %in% names(slots))) return(arg)
  folds <- .unit_arg_folds(class_name)
  nms <- intersect(names(folds), names(arg))
  nms <- nms[!(nms %in% names(slots))]   # a real slot of that name wins
  if (!length(nms)) return(arg)
  cur <- slot(obj, "units")
  u <- if (nrow(cur) > 0) as.list(cur[1, , drop = FALSE]) else list()
  # EVERY fold-able argument of the call, not only the first: a class may
  # measure more than one of its columns. Consuming just one left the other in
  # `arg`, where it reached the slot loop and was reported as an unknown slot.
  set <- FALSE
  for (nm in nms) {
    v <- arg[[nm]]
    arg[[nm]] <- NULL
    if (length(v) != 1 || is.na(v) || !nzchar(as.character(v))) next
    u[[folds[[nm]]]] <- as.character(v)
    set <- TRUE
  }
  if (!set) return(arg)
  if (!is.null(arg[["units"]])) {
    # an explicit `units =` in the same call wins: it names the column itself
    given <- as.list(arg[["units"]])
    u[names(given)] <- given
  }
  u <- u[vapply(u, function(z) length(z) == 1, logical(1))]
  arg[["units"]] <- as.data.frame(u, stringsAsFactors = FALSE)
  arg
}

# `defVal` was a NUMERIC slot on `weather`, `tax` and `subsidy` -- the object's
# default for the one parameter family it owns -- and is the override TABLE
# since 0.92. The argument keeps its old spelling: a bare number folds into the
# table under the class's own column keys (`wval`; `inp`/`out`/`bal` for a
# levy, which is what "default for not specified sets" means). A value equal to
# the catalogue's own default records nothing, except on a weather series: there
# `defVal = 0` declares the value of the gaps, and a gap with none is an error. Measured before the fold: all three slots were inert
# -- nothing in the package read a levy's, and a weather's reached no
# parameter -- so this adds behaviour rather than changing it.
#' @noRd
.fold_defval_arg <- function(arg, class_name, obj) {
  if (!("defVal" %in% names(arg))) return(arg)
  slots <- methods::getSlots(class_name)
  if (!identical(unname(slots["defVal"]), "data.frame")) return(arg)
  v <- arg[["defVal"]]
  if (is.data.frame(v) || is.list(v)) return(arg)      # already a table
  arg[["defVal"]] <- NULL
  if (length(v) != 1 || is.na(v) || !is.numeric(v)) return(arg)
  k <- .override_keys_for(as.character(class_name)[1])
  if (is.null(k) || !length(k$canon)) return(arg)
  mi <- tryCatch(.modInp, error = function(e) NULL)
  cur <- as.list(slot(obj, "defVal"))
  for (cc in k$canon) {
    dv <- if (!is.null(mi)) mi[[k$param[[cc]]]]$defVal else NULL
    # the catalogue already says this; nothing to override
    if (class_name[1] != "weather" &&
          !is.null(dv) && length(dv) >= 1 && isTRUE(all.equal(as.numeric(dv[1]),
                                                            as.numeric(v)))) {
      next
    }
    cur[[cc]] <- as.numeric(v)
  }
  if (!length(cur)) return(arg)
  arg[["defVal"]] <- as.data.frame(cur, stringsAsFactors = FALSE)
  arg
}

#' @param class_name character, name of the class to create.
#' @param x character or object. Character string with a name to add to the `@name` slot of the object to create, or the object of `class_name` to update.
#' @param ... slot names with the data to add to the object's slots.
#' @param ignore_args character vector of arguments to drop from `...` if exist.
#' @param ignore_classes character vector of classes to drop from `...`.
#' @param update logical, if an object of class `class_name` is supplied (in `x`) then `update` must be `TRUE`, and the object will be updated with the given data in `...`. Otherwise, if the `x` is character, the `update` should be `FALSE`, and the new object will be created.
#'
#' @return created or updated object with the added/updated data in the object slots.
#' @noRd
# A column RENAMED by a release is the likeliest reason an "unknown column"
# error fires, and the generic message below cannot say so -- all it knows is
# that the column is not in the prototype. This makes the message actionable
# ("`cinp.up` is now `inp.af.up`") without loosening the check itself.
#' @noRd
.renamed_column_hint <- function(cols, class_name) {
  tbl <- switch(as.character(class_name)[1],
                storage = .storage_renamed_cols,
                NULL)
  if (is.null(tbl)) return("")
  hit <- intersect(cols, names(tbl))
  if (!length(hit)) return("")
  paste0("  Renamed in v0.80: ",
         paste(sprintf("`%s` is now `%s`", hit, tbl[hit]), collapse = ", "),
         ".")
}

# The error for columns a slot does not have: the object, the slot, the
# columns, the slot's own columns that look meant (a part-prefixed name ending
# in it, as `stock` -> `inp.stock`, or a near spelling), a renamed column's new
# name, and every column the slot accepts.
.unknown_column_msg <- function(bad, slot_name, cols, class_name, name = "") {
  cls <- as.character(class_name)[1]
  near <- unique(unlist(lapply(bad, function(b) {
    c(cols[endsWith(cols, paste0(".", b))],
      cols[agrepl(b, cols, max.distance = 1) & abs(nchar(cols) - nchar(b)) <= 1])
  })))
  paste0(
    cls, if (length(name) && nzchar(name)) paste0(' "', name, '"'), ": unknown column",
    if (length(bad) > 1) "s", " ", paste0("`", bad, "`", collapse = ", "),
    " in @", slot_name, ".",
    if (length(near)) paste0(" Did you mean ", paste0("`", near, "`", collapse = ", "), "?"),
    .renamed_column_hint(bad, class_name),
    "\n  Columns of @", slot_name, ": ", paste(cols, collapse = ", "))
}

# Slots that accept USER-DEFINED extra columns beyond the prototype. The
# weather link tables forward such columns as arguments to the transform
# function a row names in its `transform` column (see R/class-weather.R),
# so their names cannot be enumerated here. Unknown columns on any other slot
# stay an error.
# Slots whose column set is not fixed by the prototype. `@weather` takes
# user columns for a transform's extra arguments; `@defVal` and
# `@interpolation` are override tables whose columns ARE the keys, one
# per overridden parameter column, so the prototype declares none.
.open_slots <- list(
  technology = c("defVal", "interpolation", "weather"),
  storage = c("defVal", "interpolation", "weather"),
  trade = c("defVal", "interpolation", "weather"),
  supply = c("defVal", "interpolation", "weather"),
  demand = c("defVal", "interpolation"),
  import = c("defVal", "interpolation", "weather"),
  export = c("defVal", "interpolation", "weather"),
  weather = c("defVal", "interpolation"),
  tax = c("defVal", "interpolation"),
  subsidy = c("defVal", "interpolation")
)

# `defVal` and `interpolation` given as a list, `list(wval = "forw")`, are the
# one-row table of the slot: the columns are the parameters overridden.
#' @noRd
.fold_override_list <- function(arg, class_name, name = "") {
  open <- .open_slots[[as.character(class_name)[1]]]
  for (s in intersect(c("defVal", "interpolation"), intersect(names(arg), open))) {
    v <- arg[[s]]
    if (is.data.frame(v) || !is.list(v)) next
    if (!length(v)) {
      arg[[s]] <- data.frame(row.names = 1L)
      next
    }
    nm <- names(v)
    if (is.null(nm) || !all(nzchar(nm)) || anyDuplicated(nm) || any(lengths(v) != 1L)) {
      stop("`", s, "` as a list takes one value per parameter, each named once: ",
           name, "@", s, ".", call. = FALSE)
    }
    arg[[s]] <- as.data.frame(v, stringsAsFactors = FALSE, optional = TRUE)
  }
  arg
}

.data2slots <- function(
    class_name = NULL,
    x,
    ...,
    ignore_args = NULL,
    ignore_classes = NULL,
    update = !is.character(x),
    warn_nodata = TRUE) {
  # alternative names: data2class, add2slots, fit2slots, ...
  if (update) {
    if (!grepl("energyRt", attr(class(x), "package"))) {
      stop("Unknown type of the object")
    }
    if (!is.null(class_name) && (class(x) != class_name)) {
      stop(
        "In the case of update = TRUE, 'x' should be an object of class ",
        class_name
      )
    }
    # an object saved before a slot was added takes the slot's empty value
    obj <- .upgrade_missing_slots(x)
    class_name = class(obj)
    if ("name" %in% slotNames(class_name)) {
      x <- obj@name
    } else {
      x <- ""
    }
  } else {
    stopifnot(is.character(class_name))
    obj <- new(class_name)
  }
  slots <- getSlots(class_name)
  arg <- list(...)
  if (!is.null(ignore_args)) arg <- arg[!(names(arg) %in% ignore_args)]
  if (!is.null(ignore_classes)) arg <- arg[!(sapply(arg, class) %in%
                                               ignore_classes)]
  if ("name" %in% slotNames(class_name)) {
    .assert_object_name(x, what = class_name)
    obj@name <- x
  }
  if (length(arg) != 0) {
    # if (any(names(arg) == "name")) stop('Duplicated parameter "name"')
    if (is.null(names(arg)) || any(names(arg) == "")) stop("Unnamed parameters")
    if (anyDuplicated(names(arg)) != 0) {
      stop("Duplicated parameters ", names(arg)[anyDuplicated(names(arg))])
    }
    arg <- arg[!sapply(arg, is.null)]
    arg <- .fold_unit_arg(arg, class_name, obj)
    arg <- .fold_override_list(arg, class_name, x)
    arg <- .fold_defval_arg(arg, class_name, obj)
    if (any(!(names(arg) %in% names(slots)))) {
      # check consistency of the data in `...` with the object slots.
      # `warn_nodata = FALSE` is used by callers that deliberately pass a mixed
      # bag of arguments (see `update` for "config"/"horizon") and expect the
      # unknown ones to be ignored. Otherwise this is a user error: returning
      # early here would hand back an object with NONE of the supplied data
      # applied, which is far harder to notice than a failure.
      unknown <- names(arg)[!(names(arg) %in% names(slots))]
      if (warn_nodata) {
        stop('Unidentified slot(s): "', paste(unknown, collapse = '", "'),
             '" for class "', class_name, '". Valid slots: ',
             paste(names(slots), collapse = ", "))
      }
      return(obj)
    }
    # Add data from `...`, s - slot, dat - data in the argument with s-name
    for (s in names(arg)) {
      dat <- arg[[s]]
      if (slots[s] == "list") {
        # slots in "list" format
        slot(obj, s) <- dat
      } else if (slots[s] == "data.frame") {
        # slots in data.frame format
        # `olife` holds whole years or `Inf`: a numeric column, also in an
        # object saved when the column was integer
        if (is.list(dat) && "olife" %in% colnames(slot(obj, s))) {
          slot(obj, s)$olife <- as.double(slot(obj, s)$olife)
          if (is.numeric(dat$olife)) dat$olife <- trunc(as.double(dat$olife))
        }
        if (is.data.frame(dat)) {
          # data in the same (data.frame) format
          if (identical(s, "units")) {
            colnames(dat) <- .rename_units_compat(colnames(dat),
                                                  paste0(x, "@", s))
          }
          if ("timeslice" %in% colnames(slot(obj, s))) {
            colnames(dat) <- .rename_slice_compat(colnames(dat),
                                                  paste0(x, "@", s))
          }
          # The CLASS schema, not the incoming object's: an object serialised
          # before a column was added carries the old column set, and a valid
          # value for the new one would read as unknown. Missing schema columns
          # are materialised here, which upgrades such an object in passing.
          .ref <- colnames(slot(.proto(class_name), s))
          for (cc in setdiff(.ref, colnames(slot(obj, s)))) {
            slot(obj, s)[[cc]] <-
              rep(slot(.proto(class_name), s)[[cc]][NA_integer_],
                  length.out = nrow(slot(obj, s)))
          }
          if (any(!(colnames(dat) %in% colnames(slot(obj, s))))) {
            # Check column names
            .bad <- colnames(dat)[!(colnames(dat) %in% colnames(slot(obj, s)))]
            if (s %in% .open_slots[[as.character(class_name)[1]]]) {
              # open slot: keep the extra columns, typed from the data
              for (cc in .bad) {
                slot(obj, s)[[cc]] <- rep(dat[[cc]][NA_integer_],
                                          length.out = nrow(slot(obj, s)))
              }
            } else {
              stop(.unknown_column_msg(.bad, s, colnames(slot(obj, s)), class_name, x),
                   call. = FALSE)
            }
          }
          slot(obj, s) <- slot(obj, s)[0, , drop = FALSE] # initiate data.frame
          if (nrow(dat) != 0) {
            nn <- 1:nrow(dat)
            slot(obj, s)[nn, ] <- NA
            for (i in names(dat)) {
              # fill in the data column by column
              if (is.factor(slot(obj, s)[, i, drop = FALSE]) ||
                  is.factor(dat[[i]])) {
                # coerce factors to characters
                slot(obj, s)[[i]][nn] <- as.character(dat[[i]])
              } else {
                # add check of type of columns
                slot_column_class <- class(slot(obj, s)[[i]][nn])
                data_column_class <- class(dat[[i]])
                if (!any(data_column_class %in% slot_column_class)) {
                  # allow bounds-class (inheritance) format
                  if (is.numeric(slot(obj, s)[[i]][nn]) & is.numeric(dat[[i]])) {
                    # coerce-able between numeric classes, not an error
                    dat[[i]] <- as(dat[[i]], slot_column_class)
                    data_column_class <- class(dat[[i]])
                  } else {
                    # error
                    stop(
                      "Unexpected data format (", data_column_class,
                      ") in ", x, "@", s, ", column ", i,
                      ", expecting ", slot_column_class
                    )
                  }
                }
                if (!all(data_column_class %in% slot_column_class)) {
                  # not exact match, issue a warning and try to coerce
                  warning(
                    "Object '", x, "', slot '", s, "', column '", i,
                    "':\n Not exact match of the given data (",
                    data_column_class, ") and the expected format (",
                    slot_column_class, ", coercing."
                  )
                  dat[[i]] <- as(dat[[i]], slot_column_class) # try to coerce
                }
                slot(obj, s)[[i]][nn] <- dat[[i]]
              }
            }
          }
        } else if (is.list(dat)) {
          # data in list format for a data.frame slot
          # in this case length of vectors should be equal
          hh <- sapply(dat, length)
          slot(obj, s) <- slot(obj, s)[0, , drop = FALSE] # initiate/reset
          # Check: Equal length
          if (any(hh != hh[1])) {
            stop("Different length of vectors in the list ", s, ", object: ", x)
          }
          # Check: All vectors have expected, unique names
          if (is.null(names(dat)) || any(names(dat) == "")) {
            stop("Unnamed elements in the list object ", x, "@", s)
          }
          if (anyDuplicated(names(dat)) != 0) {
            stop("Duplicated names/parameters in the list ", x, "@", s)
          }
          # Check for unknown columns
          if (identical(s, "units")) {
            names(dat) <- .rename_units_compat(names(dat),
                                               paste0(x, "@", s))
          }
          if ("timeslice" %in% colnames(slot(obj, s))) {
            names(dat) <- .rename_slice_compat(names(dat),
                                               paste0(x, "@", s))
          }
          ii <- names(dat) %in% colnames(slot(obj, s))
          if (any(!ii)) {
            stop(
              "Unrecognized parameter(s) ",
              paste(names(dat[!ii]), collapse = ", "),
              " in the list ", x, "@", s
            )
          }
          if (hh[1] != 0) {
            nn <- 1:hh[1]
            slot(obj, s)[nn, ] <- NA
            for (i in names(dat)) {
              slot(obj, s)[[i]][nn] <- dat[[i]]
            }
          }
        } else if (any(colnames(slot(obj, s)) == s) && length(dat) >= 1) {
          # Bare vector shorthand for a data.frame slot that carries a column of
          # its own name: `start = 2000` instead of `start = list(start = 2000)`.
          # A vector of length > 1 fills one row per element, so
          # `vintage = c(2030, 2040)` and `cluster = c("01", "02")` work.
          nn <- seq_along(dat)
          slot(obj, s)[nn, ] <- NA
          want <- class(slot(obj, s)[1, s])
          if (all(class(dat) %in% want)) {
            slot(obj, s)[[s]][nn] <- dat
          } else if ("character" %in% want && is.numeric(dat)) {
            # label columns (e.g. `vintage`) are character, but years are
            # naturally written as numbers
            slot(obj, s)[[s]][nn] <- as.character(dat)
          } else {
            stop(
              "Unmatched data class (", class(dat), ") in ", x, "@", s,
              ". Expecting class ", want
            )
          }
        } else {
          stop("Unidentified data/argument ", s, ", object: ", x)
        }
        # Other formats
      } else if (slots[s] == "factor") {
        slot(obj, s) <- slot(obj, s)[0] # reset
        # check consistency of the factor levels
        slot_levels <- levels(slot(obj, s))
        data_levels <- as.character(dat)
        ii <- data_levels %in% slot_levels
        if (!all(ii)) {
          stop(
            "Unexpected values: ", paste(data_levels, collapse = ", "),
            " in ", x, "@", s, ". Allowed levels: ",
            paste(slot_levels, collapse = ", ")
          )
        }
        if (length(dat) != 0) slot(obj, s)[seq(along = dat)] <- dat
      } else if (slots[s] == "integer") {
        if (!is.integer(dat)) {
          if (is.numeric(dat)) {
            if (all(dat - trunc(dat) == 0)) dat <- as.integer(dat)
          } else {
            stop(
              "Unexpected data format (", class(dat), ") in 'integer' slot ",
              x, "@", s
            )
          }
        }
        slot(obj, s) <- dat
      } else if (slots[s] == "numeric") {
        if (!is.numeric(dat)) {
          stop(
            "Unexpected data format (", class(dat), ") in 'numeric' slot ",
            x, "@", s
          )
        }
        slot(obj, s) <- dat
      } else if (slots[s] == "character") {
        if (!is.character(dat)) {
          stop(
            "Unexpected data format (", class(dat), ") in 'character' slot ",
            x, "@", s
          )
        }
        # `dat` is already character here (the branch above stops otherwise), so
        # `as.character()` would only strip attributes -- including NAMES, which
        # some slots rely on (e.g. config@variantPrefix is keyed by variant
        # dimension). Assign directly to preserve them.
        slot(obj, s) <- dat
      } else if (slots[s] == "ANY") {
        # An "ANY" slot accepts any value by definition, so there is nothing to
        # check here -- the class contract (where there is one) lives in the
        # object's validity method. Used by `config@geoscale`, which cannot be
        # typed because `geoscales` is an optional dependency.
        slot(obj, s) <- dat
      } else {
        # all other formats
        if (all(class(dat) %in% class(slot(obj, s)))) {
          slot(obj, s) <- dat
        } else {
          stop(
            "Unmatched data class (", class(dat), ") in ", x, "@", s,
            ". Expecting class ", slots[s]
          )
        }
      }
    }
  }

  # Refuse rows that set the same parameter twice at the same key. NA in a
  # key column means ALL, so duplicates are an ambiguity, and the
  # interpolation join multiplies them rather than choosing one.
  .cls <- class(obj)[1]
  for (.s in slotNames(obj)) {
    .d <- slot(obj, .s)
    if (is.data.frame(.d) && nrow(.d) > 1) {
      .assert_no_conflicting_rows(.d, .cls, .s,
        name = if (methods::.hasSlot(obj, "name")) obj@name else NULL)
    }
  }

  # A weather factor needs a bound to multiply on every side it is set on.
  .warn_weather_unbounded(obj)
  if (methods::is(obj, "trade")) .check_trade_cap_region(obj)
  if (methods::is(obj, "demand")) {
    .check_demand_units(obj)
    .warn_demand_units(obj)
  }
  obj
}


# ---------------------------------------------------------------------------
# (was R/assert_conflicting_rows.R, merged 2026-09-20)
# ---------------------------------------------------------------------------

# =============================================================================#
# Conflicting rows in an object's data slots
#
# NA in a key column means "for all members of that dimension", so two rows
# with the same key both claim the same parameter cell. Nothing resolves that:
# `.interp_one_series()` left-joins the value table onto the key grid, so a
# repeated key MULTIPLIES rows and the solver silently receives a duplicated
# parameter. Caught here, at construction, instead.
#
# Keys are per PARAMETER, not per slot: within `technology@aeff`, `act2ainp` is
# keyed [acomm, region, year, timeslice] while `cinp2ainp` also keys on `comm`.
# The parameter catalogue is the source of truth; `vintage` and `cluster` are
# added because variants expand by suffixing the process NAME, so they never
# appear in a parameter's dims but are keys in the object's slots. `wyear` is
# a key of the weather table the same way: a build keeps one weather year.
# Columns that resolve to no parameter are not checked.
# =============================================================================#

.KEY_EXTRA_DIMS <- c("vintage", "cluster", "wyear")

# Key columns for one value column of one slot, or NULL when the column is not
# a catalogued parameter (declaration columns, annotations, transform args).
.slot_col_keys <- function(cls, slot_name, col, cols) {
  mp <- .param_interp_map()
  e <- mp[[paste(cls, slot_name, col, sep = "\r")]]
  if (is.null(e)) return(NULL)
  intersect(cols, c(e$dims, .KEY_EXTRA_DIMS))
}

.fmt_key <- function(row, keys) {
  paste(vapply(keys, function(k) {
    v <- row[[k]]
    paste0(k, "=", if (length(v) == 0 || is.na(v)) "ALL" else as.character(v))
  }, ""), collapse = ", ")
}

# Refuse two rows that set the same parameter at the same key.
.assert_no_conflicting_rows <- function(df, cls, slot_name, name = NULL) {
  if (!is.data.frame(df) || nrow(df) < 2) return(invisible(TRUE))
  cols <- colnames(df)
  # an unnamed object carries `character(0)`, and `TRUE && nzchar(character(0))`
  # is NA, which stops here before any row is checked
  named <- length(name) == 1L && !is.na(name) && nzchar(name)
  who <- paste0(cls, if (named) paste0(" '", name, "'") else "",
                "@", slot_name)
  # The key columns are collected with `[[`, not with `d[, keys, drop = FALSE]`:
  # that is data.frame indexing, and a data.table reads `keys` as a symbol to
  # look up in `j`, so it stops -- and every timetable, and many user tables,
  # are data.tables. `[[` means the same in both classes and copies only the
  # key columns, as the old subset did. `duplicated()` still sees a frame, so
  # a real NA and the string "NA" stay distinct.
  key_frame <- function(rows, keys) {
    d <- lapply(keys, function(k) df[[k]][rows])
    names(d) <- keys
    as.data.frame(d, stringsAsFactors = FALSE, optional = TRUE)
  }
  for (col in cols) {
    keys <- .slot_col_keys(cls, slot_name, col, cols)
    if (is.null(keys)) next
    rows <- which(!is.na(df[[col]]))
    if (length(rows) < 2) next
    kk <- if (length(keys)) key_frame(rows, keys) else
      data.frame(.all = rep(1L, length(rows)))
    dup <- duplicated(kk) | duplicated(kk, fromLast = TRUE)
    if (!any(dup)) next
    # the error path alone materialises whole rows, and it stops
    bad <- as.data.frame(df)[rows[dup], , drop = FALSE]
    g <- split(seq_len(nrow(bad)),
               do.call(paste, c(kk[dup, , drop = FALSE], sep = "|")))[[1]]
    vals <- bad[[col]][g]
    stop(
      who, ": column '", col, "' is set ", length(g),
      " times for the same key (", .fmt_key(bad[g[1], , drop = FALSE], keys),
      ").", "\n",
      "  values: ", paste(format(vals), collapse = ", "), "\n",
      "  NA in a key column means ALL members of that dimension, so these rows",
      " all claim the same cell.", "\n",
      "  Give each row a distinct ",
      if (length(keys)) paste(keys, collapse = "/") else "key",
      ", or keep one row. Left as is, the value is not chosen -- the",
      " interpolation join repeats the row once per duplicate and the solver",
      " receives a multiplied parameter.",
      call. = FALSE)
  }
  invisible(TRUE)
}
