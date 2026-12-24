#' An S4 class to specify a model variable
#'
#' @description
#' The counterpart of [class-parameter]: a `parameter` carries the model's input
#' data, a `variable` its solved output. Every variable declared by the model
#' has one of these, pre-populated from the baked specification when a `modOut`
#' is created and filled with solved values by `read_solution()` -- exactly as
#' `modInp@parameters` is populated from `data-raw/parameters.yml`.
#'
#' The specification itself is composed at build time in `data-raw/DATASET.R`:
#' dimensions, gating map and description come from the GAMS source via gams2x,
#' the emitted column names and the positive/free declaration are parsed out of
#' `glpk/energyRt.mod`, and `role` / `unit` / `origin` come from the
#' `data-raw/variables.yml` overlay.
#'
#' The class and its methods are not intended for direct use; read values with
#' [getData()].
#'
#' @slot name character, the variable's name in the model.
#' @slot desc character, one-line description.
#' @slot dimSets character, the variable's dimensions **as the model declares
#'   them**, duplicates preserved (`vTradeIr` is
#'   `trade, comm, region, region, year, timeslice`). Byte-identical to
#'   `.variable_set`, which `newCosts()` and `newConstraint()` consume
#'   positionally against the GAMS declaration.
#' @slot colNames character, the column names the variable is actually written
#'   out with. Differs from `dimSets` only where a dimension repeats and the
#'   writers disambiguate it -- `src`/`dst` for `vTradeIr`, `yearp` for
#'   `vTechRetiredNewCap`.
#' @slot gate character, the name of the map that gates the variable's domain
#'   (the `$`-condition), or `""` when it is unconditional.
#' @slot role character, what the variable is: `source`, `sink`, `flow`,
#'   `activity`, `balance`, `stock`, `capacity` or `cost`. A `stock` is a level
#'   at a point in time and is never summed over timeslices.
#' @slot unit character, the KIND of quantity (`commodity`, `activity`,
#'   `capacity`, `currency`), not a unit string -- real units are per-object
#'   here and are resolved against the model.
#' @slot positive logical, whether the model declares the variable non-negative.
#' @slot origin character, `solver` or `computed` (built in R by `read.R`, so
#'   never expected in solver output).
#' @slot data data.frame, the solved values.
#' @slot misc list, `path` / `inMemory` / `onDisk` when stored on disk.
#'
#' @name class-variable
#'
#' @include class-modelData.R
#' @family variable
#' @export
setClass(
  "variable",
  contains = "modelData",
  representation(
    name = "character",
    desc = "character",
    dimSets = "character",
    colNames = "character",
    gate = "character",
    role = "character",
    unit = "character",
    positive = "logical",
    origin = "character",
    data = "data.frame",
    misc = "list"
  ),
  prototype(
    name = NA_character_,
    desc = "",
    dimSets = character(),
    colNames = character(),
    gate = "",
    role = NA_character_,
    unit = NA_character_,
    positive = FALSE,
    origin = "solver",
    data = data.frame(),
    misc = list()
  )
)

# `interregional` marks a quantity carried BETWEEN regions -- two region indices,
# a relation rather than a quantity in a place. It is not "a flow": vTechOut is
# `source`, vTechInp is `sink`, vTechInv is `cost`, and every one of those is a
# flow in the ordinary sense, region-indexed, and sums across regions perfectly
# well. Only the two-index kind must never be summed spatially.
# Duplicated as `roles` in data-raw/DATASET.R, which runs before the package
# is loadable. Change both.
.VARIABLE_ROLES <- c("source", "sink", "interregional", "activity", "balance",
                     "stock", "capacity", "cost")
.VARIABLE_UNITS <- c("commodity", "activity", "capacity", "currency")

# The `@data` column skeleton. `parameter`'s builder cannot be reused: it
# selects columns out of a template frame keyed by dimension name, which turns
# a repeated `year` into `year.1` and can never produce `yearp`. Built from
# `colNames` instead, with each column's TYPE taken from the dimension it
# stands for -- `vTechRetiredNewCap`'s `yearp` column is integer because its
# dimension is `year`.
.var_skeleton <- function(colNames, dimSets) {
  if (length(colNames) != length(dimSets)) {
    stop("Variable skeleton: ", length(colNames), " column name(s) for ",
         length(dimSets), " dimension(s).")
  }
  if (anyDuplicated(colNames)) {
    stop("Variable skeleton: duplicated column name(s) ",
         paste(unique(colNames[duplicated(colNames)]), collapse = ", "),
         ". Column names disambiguate repeated dimensions and must be unique.")
  }
  cols <- lapply(dimSets, function(d) {
    if (d %in% c("year", "yearp")) integer() else character()
  })
  names(cols) <- colNames
  cols$value <- numeric()
  data.table::as.data.table(cols)
}

#' Create a `variable` object
#'
#' @param name character, the variable's name.
#' @param dimSets character, model dimensions, duplicates preserved.
#' @param colNames character, emitted column names; defaults to `dimSets` when
#'   there is nothing to disambiguate.
#' @param desc,gate,role,unit,positive,origin see [class-variable].
#' @param declared logical, `FALSE` for a variable the specification does not
#'   know about (accepted from solver output with a warning rather than
#'   dropped). Recorded in `@misc`.
#' @returns a `variable` object with an empty, correctly-typed `@data`.
#' @family variable
#' @noRd
newVariable <- function(name, dimSets = character(), colNames = NULL,
                        desc = "", gate = "", role = NA_character_,
                        unit = NA_character_, positive = FALSE,
                        origin = "solver", declared = TRUE) {
  if (!is.character(name) || length(name) != 1 || !check_name(name)) {
    stop('Wrong name: "', name, '"')
  }
  dimSets <- as.character(dimSets)
  unknown <- setdiff(dimSets, .dimSets)
  if (length(unknown)) {
    stop("Unknown dimSets: ", paste(unknown, collapse = ", "),
         "\nVariable: ", name)
  }
  if (is.null(colNames)) colNames <- .dedup2(dimSets)
  if (!is.na(role) && !role %in% .VARIABLE_ROLES) {
    stop("Variable ", name, ": unknown role '", role, "'.")
  }
  if (!is.na(unit) && !unit %in% .VARIABLE_UNITS) {
    stop("Variable ", name, ": unknown unit '", unit, "'.")
  }
  if (!origin %in% c("solver", "computed")) {
    stop("Variable ", name, ": origin must be 'solver' or 'computed'.")
  }
  new("variable",
      name = name, desc = as.character(desc), dimSets = dimSets,
      colNames = as.character(colNames), gate = as.character(gate),
      role = role, unit = unit, positive = isTRUE(positive), origin = origin,
      data = .var_skeleton(colNames, dimSets),
      misc = if (declared) list() else list(declared = FALSE))
}

# Disambiguate repeated dimensions by suffixing "2": c("year","year") ->
# c("year","year2"). The convention `newCosts()`, `newConstraint()` and the
# on-disk writer all use; previously open-coded in three places.
.dedup2 <- function(x) {
  i <- duplicated(x)
  x[i] <- paste0(x[i], 2)
  x
}

# Build every declared variable from the baked specification.
.variables_from_spec <- function() {
  spec <- tryCatch(.variables, error = function(e) NULL)
  if (is.null(spec)) return(list())
  out <- lapply(spec, function(s) {
    newVariable(s$name, dimSets = s$dimSets, colNames = s$colNames,
                desc = s$desc, gate = s$gate, role = s$role, unit = s$unit,
                positive = s$positive, origin = s$origin)
  })
  names(out) <- names(spec)
  out
}

# ---------------------------------------------------------------------------- #
# Filling a variable with solved values
# ---------------------------------------------------------------------------- #

#' Assign solved data to a variable
#'
#' The variable twin of `d2p()`. Deliberately NOT `d2p` itself: that method
#' hard-stops on a column mismatch, which is exactly what a solver whose output
#' header has drifted produces, and it carries `type`/`lo`/`up` handling that a
#' variable has no use for. Here a mismatch is a warning -- an otherwise good
#' solve should not be thrown away -- and the incoming columns are renamed onto
#' the declared ones.
#'
#' @param obj a `variable`.
#' @param data data.frame of solved values.
#' @param path character or NULL, on-disk location.
#' @returns the updated `variable`.
#' @noRd
d2v <- function(obj, data, path = NULL) {
  if (is.null(data)) return(obj)
  data <- as.data.frame(data)
  # POSITIONAL, and not through `setdiff()`: a variable with a repeated
  # dimension arrives with repeated column names -- `vTechRetiredNewCap` is
  # `(tech, region, year, year)` once the solver's disambiguating suffix is
  # normalised away -- and `setdiff()` would collapse the two `year`s, making a
  # complete 4-column table look like 3 and losing a dimension. `match()` had
  # the same flaw: it maps every duplicate onto the first occurrence.
  idx <- which(colnames(data) != "value")
  nm <- colnames(data)[idx]
  if (length(nm) != length(obj@colNames)) {
    warning("Variable ", obj@name, ": solver returned ", length(nm),
            " dimension column(s) (", paste(nm, collapse = ", "),
            "), the model declares ", length(obj@colNames), " (",
            paste(obj@colNames, collapse = ", "), "). Stored as returned.")
  } else if (!identical(nm, obj@colNames)) {
    colnames(data)[idx] <- obj@colNames
  }
  # A variable file the solver wrote with a header but no rows comes back with
  # an all-NA `value` column typed `logical` (csv sniffing / an empty Arrow
  # column). That is a zero-row table, not bad data, so type it rather than let
  # `.force_value_class_df()` reject it.
  if (is.logical(data[["value"]])) data[["value"]] <- as.numeric(data[["value"]])
  data <- .force_year_class_df(data)
  data <- .force_value_class_df(data)

  if (isOnDisk(obj)) {
    if (is.null(path)) path <- getObjPath(obj)
    if (is.null(path)) {
      stop("Path to the variable ", obj@name, " is not specified.")
    }
    obj@data <- data
    # keep the store's own codec (see d2p in R/obj2modInp.R)
    obj <- obj2disk(obj, format = .store_format(fp(path, "data")))
    obj@data <- reset_slot(obj@data)
  } else {
    obj@data <- data
  }
  obj
}

#' Write solved values into a scenario's variable
#'
#' The mirror of [update_parameter()], sharing its on-disk path resolution.
#'
#' @param scen a scenario.
#' @param variable character, the variable's name.
#' @param data data.frame of solved values.
#' @param path character or NULL.
#' @returns the updated scenario.
#' @noRd
update_variable <- function(scen, variable, data, path = NULL) {
  if (is.null(data)) return(scen)
  v <- scen@modOut@variables[[variable]]
  if (is.null(v)) stop("Unknown variable: ", variable)
  if (isOnDisk(scen)) {
    if (is.null(path)) {
      path <- .resolve_slot_path(scen@modOut, v, "variables", variable)
    }
    v <- v |> setObjPath(path) |> mark_ondisk()
  }
  scen@modOut@variables[[variable]] <- d2v(v, data, path = path)
  scen
}

# Where an element of a container's list slot lives on disk. `obj2disk()` writes
# `<container path>/<slot>/<name>`, so the slot segment is not optional.
.resolve_slot_path <- function(container, element, slot, name) {
  p <- getObjPath(element)
  if (!is.null(p)) return(p)
  p <- getObjPath(container)
  if (is.null(p)) {
    stop("Cannot resolve the on-disk path for '", name, "': no path is ",
         "recorded on the ", class(container)[1], ".")
  }
  fp(p, slot, name)
}

# ---------------------------------------------------------------------------- #
# Compatibility
#
# `modOut@variables` used to be a list of data.frames, and `$` cannot be
# intercepted on a base list, so `scen@modOut@variables$vTechCap` now yields a
# `variable`. These make the common READ patterns keep working. `merge()`,
# `rbind()` and `colnames<-` are deliberately NOT covered -- those callers
# should be found and moved to `get_data_slot()`.
# ---------------------------------------------------------------------------- #

#' @export
setMethod("$", "variable", function(x, name) get_data_slot(x)[[name]])

#' @export
setMethod("[[", "variable", function(x, i, ...) get_data_slot(x)[[i]])

#' @export
setMethod("dim", "variable", function(x) dim(get_data_slot(x)))

#' @export
setMethod("names", "variable", function(x) colnames(get_data_slot(x)))

#' @export
as.data.frame.variable <- function(x, ...) as.data.frame(get_data_slot(x), ...)

#' Get one solved variable from a scenario
#'
#' @param object a scenario.
#' @param name character, the variable's name.
#' @param data logical, return the values (default) or the `variable` object.
#' @returns a data.frame, a `variable`, or NULL if there is no such variable.
#' @family variable
#' @export
#' @examples
#' \dontrun{
#' open_project(tempdir())
#'
#' topia_elc <- topia$modules$electricity
#' mod  <- newModel("TOPIA", data = topia_elc$repo,
#'                  calendar = topia$modules$calendars$d365_h24_1dps,
#'                  region = topia_elc$regions,
#'                  horizon = topia$modules$horizons$BY2025_50_by10,
#'                  discount = 0.05)
#' mod <- setGeoscale(mod, topia_elc$geoscale)
#' scen <- solve_model(mod, name = "REF", solver = solver_options$glpk)
#'
#' # the solved values
#' get_variable(scen, "vTechCap")
#'
#' # the `variable` object itself, with its sets and units
#' get_variable(scen, "vTechCap", data = FALSE)
#' }
get_variable <- function(object, name, data = TRUE) {
  v <- tryCatch(object@modOut@variables[[name]], error = function(e) NULL)
  if (is.null(v)) return(NULL)
  if (inherits(v, "data.frame")) {
    # A scenario saved before `modOut@variables` held typed objects.
    warning("Scenario '", object@name, "' predates the `variable` class; ",
            "re-save it with save_scenario().")
    return(if (data) v else NULL)
  }
  if (data) get_data_slot(v) else v
}

# ---------------------------------------------------------------------------- #
# Duals: `modOut@duals$variables` (reduced costs) and `modOut@duals$constraints`
# (duals of the model's rows, custom constraints as `eqCns<name>`).
#
# One table per symbol: its index columns and `dual`, rows with a non-zero
# dual only; a constraint's table also carries `value`, the row activity,
# where the route returns it, and `decoded`: FALSE for the solver's own dual of
# the row, TRUE for one filled in from the reduced cost of the column the row
# was written as a bound of. Values are the solver's own: a dual carries
# the period length and the discount factor of its year.
#
# An entry is a `variable` object, which gives it the on-disk store of one.
# The store is `modOut/duals/<kind>/<name>/data`. `duals` is not among the
# slots the generic save walks (`.save_slots`), so a `modOut` deserialised
# from before the slot existed is never asked for it.
# ---------------------------------------------------------------------------- #

.DUAL_KINDS <- c("variables", "constraints")

# Read through the attributes: `@duals` on a `modOut` saved before the slot
# existed is an error.
.mo_duals <- function(mo) {
  out <- list(variables = list(), constraints = list())
  if (is.null(mo) || !isS4(mo) || !("duals" %in% names(attributes(mo)))) {
    return(out)
  }
  d <- attr(mo, "duals")
  for (k in .DUAL_KINDS) if (is.list(d[[k]])) out[[k]] <- d[[k]]
  out
}

.has_duals <- function(scen) {
  d <- tryCatch(.mo_duals(scen@modOut), error = function(e) NULL)
  !is.null(d) && (length(d$variables) + length(d$constraints)) > 0
}

.dual_entry <- function(name, data) {
  data <- as.data.frame(data)
  idx <- setdiff(names(data), c("value", "dual", "decoded"))
  for (j in idx) {
    if (is.factor(data[[j]])) data[[j]] <- as.character(data[[j]])
  }
  data <- .force_year_class_df(data)
  new("variable", name = name, colNames = idx, origin = "solver",
      data = data.table::as.data.table(data))
}

# The request: NULL (none), TRUE (all the solver returns) or constraint names.
# A custom constraint is named as declared or as its row, `eqCns<name>`.
.duals_resolve <- function(x, scen = NULL) {
  if (is.null(x) || isFALSE(x) || !length(x)) return(NULL)
  if (isTRUE(x)) return(TRUE)
  if (!is.character(x) || anyNA(x)) {
    stop("`duals = ` takes TRUE, FALSE or a character vector of constraint ",
         "names.", call. = FALSE)
  }
  cns <- if (is.null(scen)) character() else {
    names(scen@modInp@user_constraints) %||% character()
  }
  x <- ifelse(x %in% cns, paste0("eqCns", x), x)
  known <- c(names(.equation_mapping), paste0("eqCns", cns))
  bad <- setdiff(x, known)
  if (length(bad)) {
    stop("`duals = `: unknown constraint ",
         paste0("'", bad, "'", collapse = ", "),
         ". Use the name of a row of the model (`eqBal`, ...) or of a custom ",
         "constraint", if (length(cns)) paste0(" (", paste(cns, collapse = ", "), ")"),
         ".", call. = FALSE)
  }
  unique(x)
}

# What a run's `output/duals/` holds, as the solver's writer left it.
.read_duals_output <- function(solver.dir) {
  dd <- fp(solver.dir, "output", "duals")
  lf <- fp(dd, "dual_list.csv")
  if (!dir.exists(dd)) return(NULL)
  out <- list(list = NULL, variables = list(), constraints = list())
  seen <- list()
  for (k in .DUAL_KINDS) {
    for (f in list.files(fp(dd, k), full.names = TRUE)) {
      nm <- tools::file_path_sans_ext(basename(f))
      d <- .read_exchange_table(f)
      if (!"dual" %in% names(d)) next
      seen[[length(seen) + 1L]] <- data.frame(
        kind = sub("s$", "", k), name = nm, rows = nrow(d), written = nrow(d),
        missing = 0L, decoded = 0L)
      if (!nrow(d)) next
      if (k == "constraints" && !"decoded" %in% names(d)) d$decoded <- FALSE
      out[[k]][[nm]] <- .dual_entry(nm, d)
    }
  }
  # a writer that knows how many rows a symbol has, and how many came back
  # without a dual, says so; otherwise the list is what the files hold
  out$list <- if (file.exists(lf)) {
    as.data.frame(data.table::fread(lf, stringsAsFactors = FALSE))
  } else if (length(seen)) {
    do.call(rbind, seen)
  } else {
    return(NULL)
  }
  out
}

# What came back, in one line: how many constraints hold duals, and which
# returned none -- rows the matrix writer removed or turned into bounds have
# no dual, and a substituted constraint has no rows at all.
.duals_line <- function(lst, asked = NULL) {
  cn <- lst[lst$kind == "constraint", , drop = FALSE]
  vr <- lst[lst$kind == "variable", , drop = FALSE]
  none <- cn$name[cn$missing == cn$rows & cn$rows > 0]
  part <- cn$name[cn$missing > 0 & cn$missing < cn$rows]
  absent <- if (is.character(asked)) setdiff(asked, cn$name) else character()
  n_dec <- if ("decoded" %in% names(cn)) sum(cn$decoded) else 0
  few <- function(x) {
    paste0(paste(utils::head(x, 6), collapse = ", "),
           if (length(x) > 6) paste0(", ... (", length(x), ")"))
  }
  paste0(
    "Duals: ", sum(cn$written > 0), " constraint(s) in ",
    format(sum(cn$written), big.mark = ","), " row(s), reduced costs of ",
    sum(vr$written > 0), " variable(s)",
    if (n_dec > 0) paste0("; ", format(n_dec, big.mark = ","),
                          " row(s) decoded from column bounds"),
    if (length(none)) paste0("; none returned for ", few(none)),
    if (length(part)) paste0("; some rows without one in ", few(part)),
    if (length(absent)) paste0("; not in the matrix: ", few(absent)),
    ".")
}

# Entries of a store directory, as on-disk pointers.
.duals_from_store <- function(store_dir) {
  out <- list(variables = list(), constraints = list())
  for (k in .DUAL_KINDS) {
    kd <- fp(store_dir, "duals", k)
    if (!dir.exists(kd)) next
    nms <- basename(list.dirs(kd, recursive = FALSE))
    for (nm in nms[dir.exists(fp(kd, nms, "data"))]) {
      v <- new("variable", name = nm, origin = "solver")
      v <- set_ondisk_slots(v)
      v <- setObjPath(v, path = fp(kd, nm))
      out[[k]][[nm]] <- mark_ondisk(v)
    }
  }
  out
}

# Write the in-memory entries under `<store_dir>/duals/`; entries already on
# disk are repointed there.
.duals_to_disk <- function(duals, store_dir, format = get_save_format()) {
  for (k in .DUAL_KINDS) {
    for (nm in names(duals[[k]])) {
      v <- duals[[k]][[nm]]
      pth <- fp(store_dir, "duals", k, nm)
      duals[[k]][[nm]] <- if (isOnDisk(v)) {
        setObjPath(v, path = pth)
      } else {
        obj2disk(v, path = pth, format = format, verbose = FALSE)
      }
    }
  }
  duals
}

# One symbol's dual table, or NULL.
.dual_table <- function(scen, name, kind = .DUAL_KINDS) {
  d <- .mo_duals(scen@modOut)
  for (k in kind) {
    v <- d[[k]][[name]]
    if (!is.null(v)) return(as.data.frame(get_data_slot(v)))
  }
  NULL
}

# A variable's levels with its reduced cost beside them: every row that has
# either, the absent one as zero.
.variable_with_dual <- function(scen, name) {
  v <- scen@modOut@variables[[name]]
  lv <- if (is.null(v)) NULL else as.data.frame(get_data_slot(v))
  mg <- .dual_table(scen, name, "variables")
  if (is.null(lv) && is.null(mg)) return(NULL)
  if (is.null(mg) || !nrow(mg)) {
    if (is.null(lv)) return(NULL)
    lv$dual <- 0
    return(lv)
  }
  if (is.null(lv) || !nrow(lv)) {
    mg$value <- 0
    return(mg[, c(setdiff(names(mg), c("value", "dual")), "value", "dual"),
              drop = FALSE])
  }
  by <- setdiff(names(lv), "value")
  if (!setequal(by, setdiff(names(mg), "dual"))) {
    stop("Variable '", name, "': the reduced costs are indexed by (",
         paste(setdiff(names(mg), "dual"), collapse = ", "),
         "), the levels by (", paste(by, collapse = ", "), ").", call. = FALSE)
  }
  for (j in by) {
    lv[[j]] <- if (j %in% c("year", "yearp")) as.integer(lv[[j]]) else as.character(lv[[j]])
    mg[[j]] <- if (j %in% c("year", "yearp")) as.integer(mg[[j]]) else as.character(mg[[j]])
  }
  out <- merge(lv, mg, by = by, all = TRUE, sort = FALSE)
  out$value[is.na(out$value)] <- 0
  out$dual[is.na(out$dual)] <- 0
  out[, c(by, "value", "dual"), drop = FALSE]
}

# `getData()` for duals: a constraint's table by name, or a variable with
# `duals = TRUE`. `flt` holds the caller's `...`: a name that is a column
# keeps the listed members; `<column>_` is a regular expression on it.
.getdata_duals <- function(object, name, duals = FALSE, flt = list(),
                           sel = list(any = FALSE), newNames = NULL,
                           merge = FALSE, asTibble = TRUE) {
  out <- list()
  for (nm in as.character(name)) {
    parts <- lapply(names(object), function(sn) {
      sc <- object[[sn]]
      is_cns <- nm %in% names(.mo_duals(sc@modOut)$constraints)
      d <- if (is_cns) .dual_table(sc, nm, "constraints") else
        if (isTRUE(duals)) .variable_with_dual(sc, nm) else NULL
      if (is.null(d) || !nrow(d)) return(NULL)
      for (k in names(flt)) {
        col <- sub("_$", "", k)
        if (!nzchar(k) || !col %in% names(d)) next
        d <- if (endsWith(k, "_")) {
          d[grepl(paste(flt[[k]], collapse = "|"), d[[col]]), , drop = FALSE]
        } else {
          d[d[[col]] %in% flt[[k]], , drop = FALSE]
        }
      }
      pc <- .process_col(names(d))
      if (sel$any) {
        d <- if (length(pc)) {
          d[.process_match(d[[pc]], .process_expand(sel, .scen_variants(sc))), ,
            drop = FALSE]
        } else d[0, , drop = FALSE]
      }
      if (!is.null(newNames)) d <- renameSets(d, newNames)
      if (length(object) > 1L) d <- cbind(scenario = sn, d)
      d
    })
    parts <- Filter(Negate(is.null), parts)
    if (!length(parts)) next
    d <- as.data.frame(data.table::rbindlist(parts, use.names = TRUE, fill = TRUE))
    out[[nm]] <- if (isTRUE(asTibble)) tibble::as_tibble(d) else d
  }
  if (isTRUE(merge)) {
    if (length(out) > 1L) {
      stop("getData(): `merge = TRUE` joins levels; ask for one constraint, or ",
           "one variable with `duals = TRUE`, at a time.", call. = FALSE)
    }
    return(if (length(out)) out[[1]] else NULL)
  }
  out
}

# How the duals of a solve are to be read: "vertex" (simplex, or an interior
# or first-order solve finished by crossover), "interior" (barrier without
# crossover), "first-order" (PDLP without crossover) or "unknown". At a vertex
# a dual is one of the corner's prices; the others spread a degenerate price
# over the constraints that share it and carry the solver's tolerance.
.duals_basis <- function(sv) {
  sv <- sv %||% list()
  if (identical(sv$mm_solver %||% "", "cuopt") ||
      grepl("cuopt", tolower(sv$solver %||% ""))) {
    if (grepl("--crossover +1", paste(sv$gpu_solver_options, collapse = " "))) {
      return("vertex")
    }
    return(switch(as.character(as.integer(sv$gpu_method %||% 1L)),
                  "1" = "first-order", "2" = "vertex", "3" = "interior",
                  "unknown"))
  }
  if (grepl("^glpk$", sv$lang %||% "", ignore.case = TRUE)) return("vertex")
  if (!grepl("^(mm|multimod)$", sv$lang %||% "mm", ignore.case = TRUE)) {
    return("unknown")
  }
  if (identical(sv$mm_solver %||% "highs", "highs") ||
      identical(sv$mm_solver, "julia_highs")) {
    ho <- sv$highs_options %||% list()
    alg <- as.character(ho$solver %||% "")
    if (identical(ho$run_crossover, "off") && alg %in% c("ipm", "hipo", "pdlp")) {
      return(if (alg == "pdlp") "first-order" else "interior")
    }
    return("vertex")
  }
  "unknown"
}

# What a solve returned, for the run's record: the request is `duals`, this is
# `duals_returned`.
.duals_info <- function(lst, sv) {
  cn <- lst[lst$kind == "constraint", , drop = FALSE]
  vr <- lst[lst$kind == "variable", , drop = FALSE]
  list(
    solver = as.character(sv$name %||% sv$solver %||% ""),
    basis = .duals_basis(sv),
    constraints = sum(cn$written > 0),
    rows = sum(cn$written),
    decoded = if ("decoded" %in% names(cn)) sum(cn$decoded) else 0L,
    variables = sum(vr$written > 0),
    none = as.list(cn$name[cn$missing == cn$rows & cn$rows > 0]))
}

.run_record_duals <- function(solver.dir, info) {
  ry <- fp(solver.dir, "run.yml")
  if (!file.exists(ry)) return(invisible(NULL))
  rec <- tryCatch(yaml::read_yaml(ry), error = function(e) NULL)
  if (is.null(rec)) return(invisible(NULL))
  rec$duals_returned <- info
  yaml::write_yaml(rec, ry)
  invisible(ry)
}

# One line for the printed scenario, or NULL when it holds no duals.
.duals_show <- function(scen) {
  du <- tryCatch(.mo_duals(scen@modOut), error = function(e) NULL)
  if (is.null(du) || !(length(du$constraints) + length(du$variables))) return(NULL)
  info <- tryCatch(scen@modOut@misc$dual_info, error = function(e) NULL)
  if (is.null(info)) {
    run <- scen@misc$run %||% ""
    ry <- if (nzchar(run) && !is_empty(scen@path)) {
      fp(.run_dir(scen, .run_variant(scen), run), "run.yml")
    } else ""
    if (nzchar(ry) && file.exists(ry)) {
      info <- tryCatch(yaml::read_yaml(ry)$duals_returned, error = function(e) NULL)
    }
  }
  paste0(length(du$constraints), " constraint(s), ", length(du$variables),
         " variable(s)",
         if (!is.null(info$decoded) && info$decoded > 0) {
           paste0(", ", format(info$decoded, big.mark = ","), " row(s) decoded")
         },
         if (!is.null(info$basis) && !identical(info$basis, "unknown")) {
           paste0("; ", info$basis)
         })
}

#' Prices of commodities from the duals of the balance
#'
#' @description
#' The dual of the commodity balance (`eqBal`) is the change of the objective
#' per unit of the commodity in a region, year, timeslice and weather year.
#' The objective counts a timeslice's cost as many times as the slice occurs
#' in its year (its weight, above 1 on a sampled calendar), weighs each
#' weather year by its share, and sums each year's cost times the length of
#' its period, its discount factor and its objective weight. A dual carries
#' all five factors, so duals of different slices, weather years and years do
#' not compare. `dual_price()` divides them out and turns the sign, giving the
#' marginal cost of the commodity in the model's currency per unit,
#' undiscounted.
#'
#' @details
#' The scenario must have been solved with `duals = TRUE` or with `"eqBal"`
#' among the names (see [solve_scenario()]). Only rows with a non-zero dual
#' are stored, so a commodity, region, year and timeslice that is absent has a
#' zero price, or belongs to a row the solve returned no dual for (the solve
#' names those). The timeslice share is not divided out: the balance is
#' written in the units of the commodity in that timeslice. A timeslice or
#' weather year of weight zero has no price (`NA`).
#'
#' How exact a price is depends on the solve: at a vertex (simplex or
#' crossover) it is one of the corner's prices; an interior or first-order
#' solution without crossover spreads a degenerate price over the rows that
#' share it and carries the solver's tolerance. The printed scenario and the
#' run's `run.yml` (`duals_returned`) say which.
#'
#' @param scen a solved scenario holding the duals of `eqBal`.
#' @param commodity,region,year optional, keep only these.
#'
#' @return a tibble: `comm`, `region`, `year`, `timeslice`, `wyear`, `price`,
#'   and the terms it was computed from: `dual`, `period_length`,
#'   `discount_factor`, `objective_weight`, `timeslice_weight`, `wyear_weight`,
#'   and `decoded` (see [getData()]).
#'
#' @examples
#' \dontrun{
#' scen <- solve_scenario(scen, solver = solver_options$mm_highs, duals = "eqBal")
#' dual_price(scen, commodity = "ELC")
#' }
#' @seealso [getData()] for the duals themselves.
#' @family solving
#' @export
dual_price <- function(scen, commodity = NULL, region = NULL, year = NULL) {
  if (!methods::is(scen, "scenario")) {
    stop("dual_price(): `scen` must be a scenario.", call. = FALSE)
  }
  d <- .dual_table(scen, "eqBal", "constraints")
  if (is.null(d)) {
    stop("dual_price(): scenario '", scen@name, "' holds no duals of the ",
         "commodity balance (`eqBal`). Solve it with `duals = TRUE` or ",
         "`duals = \"eqBal\"`.", call. = FALSE)
  }
  if (!is.null(commodity)) d <- d[d$comm %in% commodity, , drop = FALSE]
  if (!is.null(region)) d <- d[d$region %in% region, , drop = FALSE]
  if (!is.null(year)) d <- d[d$year %in% as.integer(year), , drop = FALSE]
  dom <- data.table::as.data.table(d[, c("region", "year"), drop = FALSE])
  d$period_length <- .vs_par_at(scen, "pPeriodLen", dom)
  d$discount_factor <- .vs_par_at(scen, "pDiscountFactor", dom)
  d$objective_weight <- .vs_par_at(scen, "pObjWeight", dom)
  d$timeslice_weight <- .vs_par_at(scen, "pTimesliceWeight",
    data.table::as.data.table(d[, c("year", "timeslice"), drop = FALSE]))
  d$wyear_weight <- if ("wyear" %in% names(d)) {
    .vs_par_at(scen, "pWyearWeight",
      data.table::as.data.table(d[, c("wyear", "year"), drop = FALSE]))
  } else {
    1
  }
  w <- d$period_length * d$discount_factor * d$objective_weight *
    d$timeslice_weight * d$wyear_weight
  # a slice or weather year of weight zero is not in the objective: no price
  d$price <- ifelse(w != 0, -d$dual / w, NA_real_)
  cols <- c("comm", "region", "year", "timeslice", "wyear", "price", "dual",
            "period_length", "discount_factor", "objective_weight",
            "timeslice_weight", "wyear_weight", "decoded")
  tibble::as_tibble(d[, intersect(cols, names(d)), drop = FALSE])
}


# Duals on the GAMS route, from the GDX the run unloads: every symbol is in
# it, an equation and a variable alike with `level` and `marginal`. `want` is
# TRUE for every equation or their names; reduced costs are read for the
# variables named in `variables`. Returns what `.read_duals_output()` does.
#' @noRd
.read_duals_gdx <- function(gdx, want = TRUE, variables = NULL) {
  .load_gdxlib()
  cont <- if (is.character(gdx)) .gt("Container")$new(gdx) else gdx
  rec <- function(nm) {
    sym <- cont[nm]
    r <- as.data.frame(sym$records)
    if (is.null(r) || !nrow(r) || !"marginal" %in% names(r)) return(NULL)
    att <- c("level", "marginal", "lower", "upper", "scale")
    idx <- setdiff(names(r), att)
    dom <- vapply(sym$domain, function(x) if (is.character(x)) x else x$name,
                  character(1))
    if (length(dom) == length(idx) && !any(dom == "*")) {
      names(r)[match(idx, names(r))] <- .dedup2(dom)
      idx <- .dedup2(dom)
    }
    for (j in idx) if (is.factor(r[[j]])) r[[j]] <- as.character(r[[j]])
    list(data = r, idx = idx)
  }
  out <- list(list = NULL, variables = list(), constraints = list())
  seen <- list()
  note <- function(kind, nm, rows, written) {
    seen[[length(seen) + 1L]] <<- data.frame(
      kind = kind, name = nm, rows = rows, written = written, missing = 0L,
      decoded = 0L)
  }
  eqs <- cont$listEquations()
  if (is.character(want)) eqs <- intersect(eqs, want)
  for (nm in eqs) {
    r <- tryCatch(rec(nm), error = function(e) NULL)
    if (is.null(r)) next
    d <- r$data[r$data$marginal != 0, , drop = FALSE]
    note("constraint", nm, nrow(r$data), nrow(d))
    if (!nrow(d)) next
    d <- cbind(d[, r$idx, drop = FALSE], value = d$level, dual = d$marginal,
               decoded = FALSE)
    out$constraints[[nm]] <- .dual_entry(nm, d)
  }
  for (nm in intersect(variables %||% cont$listVariables(), cont$listVariables())) {
    r <- tryCatch(rec(nm), error = function(e) NULL)
    if (is.null(r) || !length(r$idx)) next
    d <- r$data[r$data$marginal != 0, , drop = FALSE]
    note("variable", nm, nrow(r$data), nrow(d))
    if (!nrow(d)) next
    cn <- tryCatch(.variables[[nm]]$colNames, error = function(e) NULL)
    idx <- if (length(cn) == length(r$idx)) cn else r$idx
    d <- cbind(stats::setNames(d[, r$idx, drop = FALSE], idx), dual = d$marginal)
    out$variables[[nm]] <- .dual_entry(nm, d)
  }
  if (!length(seen)) return(NULL)
  out$list <- do.call(rbind, seen)
  out
}

# The duals a run was asked for: the object's, else the run record's.
#' @noRd
.duals_asked <- function(scen, solver.dir) {
  du <- scen@misc$duals
  if (!is.null(du)) return(du)
  rec <- tryCatch(yaml::read_yaml(fp(solver.dir, "run.yml"))$duals,
                  error = function(e) NULL)
  if (!length(rec)) return(NULL)
  if (identical(rec, "all")) TRUE else as.character(unlist(rec))
}
