setGeneric("ob2mi", function(scen, obj, extra_params) standardGeneric("ob2mi"))
setGeneric("d2p", function(obj, data, path) standardGeneric("d2p"))

# Returns the WHOLE materialised data slot. Every writer reads a parameter's
# data through here: they used to truncate to the `@misc$nValues` row-count
# cache instead, so a stale count silently made an engine write less data than
# GLPK, which never truncated.
get_data_slot <- function(obj, optional = FALSE, dedup = TRUE) {
  data <- NULL
  if (isOnDisk(obj)) {
    data <- get_lazy_data(obj, "data", optional = optional)
    # The csv/parquet round-trip loses column types: an all-NA column (e.g. a
    # folded `region`/`timeslice`, or a map built on a region-wildcard parameter)
    # comes back as `logical`, which then breaks type-sensitive joins in the
    # fold / unfold passes. Restore the canonical classes on every on-disk read.
    if (!is.null(data) && nrow(data) > 0) {
      # A dictionary-encoded set column collects as a FACTOR, while the
      # in-memory contract for a set is character (R/dictionary.R) -- without
      # the decode a reader can tell the storage modes apart by class alone.
      #
      # It runs BEFORE `force_cols_classes()`, not after: `limtype` IS a factor
      # in memory and the parquet round-trip loses that, so the canonical
      # classes must have the last word. Decoding afterwards would strip the
      # factor this line is meant to restore.
      data <- en_factors_to_characters(data)
      data <- force_cols_classes(data)
    }
  }
  if (is.null(data)) {
    data <- obj@data
  }
  # A map defined by a rule (R/map-rules.R) holds no table: its tuples are
  # enumerated here, so every reader sees them as it would see the table.
  if ((is.null(data) || nrow(data) == 0) && !is.null(obj@misc$rule) &&
      length(.pending_chunks(obj)) == 0) {
    return(.rule_tuples(obj@misc$rule))
  }
  # In bulk mode `d2p()` parks chunks in `@misc$.pending_chunks` instead of
  # rebuilding the accumulated table on every write (see there). Readers always
  # get the complete, de-duplicated view; `.flush_pending_parameters()` makes it
  # permanent once the object loop is done. `dedup = FALSE` is for `d2p()`
  # itself, which must not pay for the merge it is deferring.
  if (dedup) {
    pend <- .pending_chunks(obj)
    if (length(pend) > 0) {
      data <- unique(rbindlist(c(list(data), pend),
        use.names = TRUE, ignore.attr = TRUE
      ))
    } else if (isTRUE(obj@misc[[".dedup_pending"]]) &&
               !is.null(data) && nrow(data) > 0) {
      data <- unique(data)
    }
  }
  return(data)
}

# d2p: data.frame ####
# The method adds data in data.frame format to the parameter object.
# If the parameter is on-disk, it will be added to the existing data on disk.
setMethod(
  "d2p",
  signature(obj = "parameter", data = "data.frame", path = "character"),
  function(obj, data, path = NULL) {


    if (is.null(data)) {
      return(obj)
    }
    if (nrow(data) == 0) {
      return(obj)
    }
    if (!is.null(path)) {
      obj <- setObjPath(obj, path) |> mark_ondisk()
    }

    # check column number
    if (ncol(data) != ncol(obj@data)) {
      stop(
        "Parameter dimensions mismatch: ", obj@name,
        "\nExpected: ", paste(colnames(obj@data), collapse = ", "),
        "\nGot: ", paste(colnames(data), collapse = ", "),
        "\nParameter: ", obj@name, "\nData:\n", head(data), "\n"
      )
    }

    # check column names
    if (any(sort(colnames(data)) != sort(colnames(obj@data)))) {
      stop(
        "Parameter columns mismatch: ", obj@name,
        "\nExpected: ", paste(colnames(obj@data), collapse = ", "),
        "\nGot: ", paste(colnames(data), collapse = ", "),
        "\nParameter: ", obj@name, "\nData:\n", head(data), "\n"
      )
    }

    # check bounds values
    if (any(colnames(data) == "type")) {
      if (any(!(data$type %in% c("lo", "up")))) {
        stop(
          "Unrecognized type of bounds in parameter ", obj@name, "\n",
          "Expected: lo, up\nGot: ", paste(unique(data$type), collapse = ", "),
          "\nParameter: ", obj@name, "\nData:\n", head(data), "\n"
        )
      }
      data$type <- factor(data$type, levels = c("lo", "up"))
    }

    # order columns
    if (!isTRUE(attr(data, "en_cols_forced"))) data <- force_cols_classes(data)
    data <- as.data.table(data)[, colnames(obj@data), with = FALSE]


    # check for class mismatch
    if (isInMemory(obj) && any(sapply(data, class) != sapply(obj@data, class))) {
      stop(
        "Column classes mismatch: ", obj@name, "\n",
        "Expected: ", paste(sapply(obj@data, class), collapse = ", "),
        "\nGot: ", paste(sapply(data, class), collapse = ", "),
        "\nParameter: ", obj@name, "\nData:\n", head(data), "\n"
      )
    }

    # check for NA values
    if (any(is.na(data$value))) {
      stop(
        "NA values in parameter ", obj@name, "\n",
        "Parameter: ", obj@name, "\nData:\n", head(data), "\n"
      )
    }

    # combine existing data with new data. This is a PROBE: on the first write
    # of an on-disk parameter the store does not exist yet (while the object's
    # onDisk bookkeeping already records dims), so a missing dataset is normal
    # here — hence optional, never the moved-folder error.
    #
    # Only the NEW chunk is de-duplicated here, and the accumulated table is
    # left alone. De-duplicating (and re-coercing) the whole accumulated table
    # on EVERY write made interpolation quadratic in the number of objects:
    # a 26-region model writing ~58M weather rows over 1,113 objects spent most
    # of its interpolation inside this one `unique()`. Set union is
    # associative, so a single `unique()` per parameter once the object loop is
    # done -- `.dedup_pending_parameters()`, called from `interpolate_model()`
    # -- yields the identical table. Readers are covered in the meantime by the
    # `.dedup_pending` branch of `get_data_slot()`.
    #
    # `data_exist` needs no class coercion: every chunk is normalised on the
    # way in (`force_cols_classes()` above) and `get_data_slot()` normalises
    # on-disk reads. The on-disk branch keeps the eager behaviour -- it pays a
    # parquet round-trip per call anyway, so the dedup is not what costs there.
    if (isTRUE(getOption("energyRt.bulk_param_write", FALSE))) {
      # BULK MODE (the object loop of `interpolate_model()`): park the chunk and
      # return. Appending is O(chunk) instead of O(accumulated), which is what
      # takes the loop from quadratic to linear in the number of objects.
      # `get_data_slot()` merges pending chunks for any reader in the meantime,
      # and `.flush_pending_parameters()` collapses them once the loop ends.
      # The on-disk path parks too — the eager branch below pays a FULL Arrow
      # read-append-rewrite per call, quadratic in writes-per-parameter; the
      # flush performs one disk write per parameter instead. The store path is
      # kept for the flush when the object does not carry one yet.
      if (isOnDisk(obj) && !is.null(path) && is.null(getObjPath(obj))) {
        obj@misc[[".pending_path"]] <- path
      }
      # The chunks live in a per-interpolation store, not in the object:
      # appending to a list held in `@misc` copied the whole list on every
      # write, quadratic in the number of writes per parameter. The object
      # carries only its key, set on its first bulk write.
      key <- obj@misc[[".pending_key"]]
      if (is.null(key)) {
        key <- .pending_new_key()
        obj@misc[[".pending_key"]] <- key
      }
      .pending_add(key, data)
      return(obj)
    }
    data_exist <- get_data_slot(obj, optional = TRUE, dedup = FALSE)
    if (isOnDisk(obj)) {
      data <- rbindlist(list(force_cols_classes(data_exist), data),
        use.names = TRUE,
        ignore.attr = TRUE # workaround for NA values in csv files
      )
      data <- unique(data)
    } else {
      data <- rbindlist(list(data_exist, unique(data)),
        use.names = TRUE,
        ignore.attr = TRUE # workaround for NA values in csv files
      )
      data <- unique(data)
    }

    if (isOnDisk(obj)) {
      if (is.null(path)) {
        path <- getObjPath(obj)
        if (is.null(path)) {
          stop("Path to the parameter ", obj@name, " is not specified.")
        }
      }
      # write data to disk in the store's own codec (or `save_format` for a
      # store that does not exist yet)
      obj <- .param_ref_clear(obj)
      obj@data <- data
      obj <- obj2disk(obj, format = .store_format(fp(path, "data")))
      obj@data <- reset_slot(obj@data)
    } else {
      # assign data to the parameter
      obj <- .param_ref_clear(obj)
      obj@data <- data
    }
    return(obj)
  }
)

# d2p: character ####
setMethod(
  "d2p",
  signature(obj = "parameter", data = "character", path = "character"),
  function(obj, data, path = NULL) {

    if (is.null(data)) {
      return(obj)
    }
    if (length(data) == 0) {
      return(obj)
    }
    if (!is.null(path)) {
      obj <- setObjPath(obj, path) |> mark_ondisk()
    }

    if (obj@type != "set") {
      .say("Error: ", obj@name, " parameter:")
      print(head(data))
      stop(
        "Set type of parameter is expected for the character data. \n",
        "Parameter: ", obj@name, ", data: ", head(data), "..."
      )
    }
    if (!all(is.character(data))) {
      stop(
        "Assigning non-character (", class(data),
        ") data to the character set ", obj@name
      )
    }
    if (length(data) == 0) {
      obj@data <- as.data.table(obj@data)
      return(obj)
    }
    if (any(is.na(data))) {
      stop(
        "NA values in parameter ", obj@name, "\n",
        "Parameter: ", obj@name, "\nData:\n", head(data), "\n"
      )
    }
    if (any(data == "")) {
      stop(
        "Empty values in parameter ", obj@name, "\n",
        "Parameter: ", obj@name, "\nData:\n", head(data), "\n"
      )
    }
    if (any(data == " ")) {
      stop(
        "Empty values in parameter ", obj@name, "\n",
        "Parameter: ", obj@name, "\nData:\n", head(data), "\n"
      )
    }
    if (isOnDisk(obj)) {
      if (is.null(path)) {
        stop("Path to the parameter ", obj@name, " is not specified.")
      }

      # load data from disk
      data_exist <- get_data_slot(obj) |>
        force_cols_classes() # doesn't work for query

      # combine existing data with new data
      data <- rbindlist(
        list(as.data.table(data_exist), as.data.table(data)),
        use.names = FALSE # avoid step of assignment of column name
      ) |>
        unique()

      # write data to disk (see the numeric method: keep the store's codec)
      obj@data <- data
      obj <- obj2disk(obj, path = path,
                      format = .store_format(fp(path, "data")))
      obj@data <- reset_slot(obj@data)
    } else {
      obj@data <- rbindlist(
        list(as.data.table(obj@data), as.data.table(data)),
        use.names = FALSE
      ) |>
        unique()
    }


    if (isDebug() && ncol(obj@data) != 1)
      cli::cli_warn("Set {obj@name}: expected one column, got {ncol(obj@data)}.")
    if (isDebug() && is.factor(obj@data[[1]]))
      cli::cli_warn("Set {obj@name}: column is a factor, not character.")
    obj
  }
)

# d2p: NULL path (in-memory) ####
# Delegates to the `character`-path methods, whose bodies already handle a
# NULL path (in-memory assignment). Registering these signatures lets the
# mapping engine and interp pipeline run in memory (`path = NULL`).
setMethod(
  "d2p",
  signature(obj = "parameter", data = "data.frame", path = "NULL"),
  function(obj, data, path = NULL) {
    getMethod("d2p", c("parameter", "data.frame", "character"))(obj, data, NULL)
  }
)

setMethod(
  "d2p",
  signature(obj = "parameter", data = "character", path = "NULL"),
  function(obj, data, path = NULL) {
    getMethod("d2p", c("parameter", "character", "character"))(obj, data, NULL)
  }
)

#' Update parameter in the scenario by adding data to it
#'
#' @param object scenario object
#' @param param character, name of the parameter to update
#' @param data data.frame, data to update the parameter with
#' @param path character, path to the parameter on disk,
#' if NULL, the function will try to create the path from the path to
#' parameters in `scen@modInp@parameters` and the name of the parameter.
#'
#' @returns the updated `scenario` object, invisibly.
#' @export
#' @examples
#' \donttest{
#' topia_elc <- topia$modules$electricity
#' mod  <- newModel("TOPIA", data = topia_elc$repo,
#'                  calendar = topia$modules$calendars$d365_h24_1dps,
#'                  region = topia_elc$regions,
#'                  horizon = topia$modules$horizons$BY2025_50_by10,
#'                  discount = 0.05)
#' mod <- setGeoscale(mod, topia_elc$geoscale)
#' scen <- interpolate_model(mod, name = "EX")
#'
#' # write one parameter back after editing it outside the model. The data
#' # must carry exactly the parameter's own columns -- `getData()` adds the
#' # scenario name and the variant provenance, which are not part of it.
#' af <- as.data.frame(getData(scen, "pTechAf", merge = TRUE))
#' af <- af[, c("tech", "region", "year", "timeslice", "type", "value")]
#' af$value <- af$value * 0.98
#'
#' scen <- update_parameter(scen, "pTechAf", af)
#' }
update_parameter <- function(object, param, data, path = NULL) {

  if (is.null(data)) {
    return(object)
  }
  if (!inherits(data, "data.frame")) {
    stop("Data must be a data.frame, not ", class(data))
  }
  if (nrow(data) == 0) {
    return(object)
  }

  if (isOnDisk(object)) {
    if (is.null(path)) {
      # check if the path exists in the parameter
      path <- getObjPath(object@modInp@parameters[[param]])
      if (is.null(path)) {
        path <- getObjPath(object@modInp)
        if (is.null(path)) {
          stop(
            "Cannot create path to the parameter ", param, ".",
            "The path to the parameters is not specified in the scenario."
          )
        } else {
          # `<object>/modInp` + the slot name + the parameter name. `obj2disk()`
          # writes each parameter to `<modInp path>/parameters/<name>`, so the
          # `parameters` segment is not optional -- without it this fallback
          # pointed at a directory that never exists, and it fires exactly when
          # the parameter was empty and so had no path of its own.
          path <- fp(path, "parameters", param)
        }
      }
    }
    # set the path to the parameter and mark it as on disk
    object@modInp@parameters[[param]] <- object@modInp@parameters[[param]] |>
      setObjPath(path) |>
      mark_ondisk()
  }
  # update the parameter with the new data
  object@modInp@parameters[[param]] <- object@modInp@parameters[[param]] |>
    d2p(data, path = path)

  return(object)
}

# Pack the wide bounds columns (<colName>.lo / .up / .fx) of an object slot into
# the long (type, value) format expected by the interpolation engine. Only the
# `id_cols` that are present in the slot are carried; rows with NA bound values
# are dropped. Returns NULL when the slot has no finite bound, so callers can
# skip empty parameters. Mirrors the bounds branch of `make_data_param()`.
.pack_bounds_long <- function(slot_df, colName, id_cols) {
  if (is.null(slot_df) || nrow(slot_df) == 0) {
    return(NULL)
  }
  slot_df <- as.data.frame(slot_df)
  bound_cols <- paste0(colName, c(".lo", ".up", ".fx"))
  present <- intersect(bound_cols, colnames(slot_df))
  if (length(present) == 0) {
    return(NULL)
  }
  keep <- intersect(id_cols, colnames(slot_df))
  out <- slot_df |>
    select(all_of(c(keep, present))) |>
    pivot_longer(
      cols = all_of(present),
      names_to = "type",
      values_to = "value",
      names_prefix = paste0(colName, "."),
      values_drop_na = TRUE
    ) |>
    filter(!is.na(value))
  out <- .expand_fx_bounds(out)
  if (nrow(out) == 0) {
    return(NULL)
  }
  as.data.frame(out)
}

# Expand fixed bounds: a `type == "fx"` row means the bound is fixed
# (lower == upper == value). The stored `type` factor carries only levels
# lo/up, and the downstream bound maps select on lo/up (their `types` lists
# include "fx" defensively), so materialise each fx row into a `lo` and an `up`
# row here, while `type` is still a plain character column.
.expand_fx_bounds <- function(dat) {
  if (is.null(dat) || !"type" %in% colnames(dat) || nrow(dat) == 0) {
    return(dat)
  }
  fx <- as.character(dat$type) == "fx"
  fx[is.na(fx)] <- FALSE
  if (!any(fx)) {
    return(dat)
  }
  # the other rows, then the fx rows as `lo`, then as `up`
  k <- sum(fx)
  out <- dat[c(which(!fx), which(fx), which(fx)), , drop = FALSE]
  out$type <- c(as.character(dat$type)[!fx], rep.int(c("lo", "up"), c(k, k)))
  rownames(out) <- NULL
  out
}


# ob2mi: scenario, ... ####
# =============================================================================#
## commodity ####
# =============================================================================#
setMethod(
  "ob2mi",
  signature(scen = "scenario", obj = "commodity", extra_params = "list"),
  function(scen, obj, extra_params = list()) {

    obj@name <- toString(obj@name)

    ## pEmissionFactor ####
    # comm = emission commodity (e.g. CO2), commp = fuel being consumed
    # (matches legacy obj2modInp.R orientation).
    dat <- data.table(
      comm = obj@emis$comm,
      commp = obj@name,
      value = as.numeric(obj@emis$emis)
    ) |>
      force_cols_classes()
    scen <- update_parameter(scen, "pEmissionFactor", dat)

    ## pAggregateFactor ####
    dat <- data.table(
      comm = obj@name,
      commp = obj@agg$comm,
      value = as.numeric(obj@agg$agg)
    ) |>
      force_cols_classes()
    scen <- update_parameter(scen, "pAggregateFactor", dat)

    ## mUpComm | mLoComm | mFxComm; none for "FREE" ####
    if (obj@limtype == "UP") {
      param <- "mUpComm"
    } else if (obj@limtype == "LO") {
      param <- "mLoComm"
    } else if (obj@limtype == "FX") {
      param <- "mFxComm"
    } else if (obj@limtype == "FREE") {
      param <- NULL
    } else {
      stop("Unrecognized commodity type: ", obj@limtype, " in ", obj@name)
    }
    if (!is.null(param)) {
      scen <- update_parameter(scen, param, data.table(comm = obj@name))
    }

    ## mCommTimeslice ####
    comm_timeframe <- obj@timeframe
    if (is_empty(comm_timeframe)) {
      comm_timeframe <- scen@settings@calendar@default_timeframe
    }
    com_timeslice <- scen@settings@calendar@timeframes[[comm_timeframe]]
    dat <- data.table(
      comm = obj@name,
      timeslice = com_timeslice
    ) |>
      force_cols_classes()
    scen <- update_parameter(scen, "mCommTimeslice", dat)

    scen
  }
)

# =============================================================================#
## demand ####
# =============================================================================#
setMethod(
  "ob2mi",
  signature(scen = "scenario", obj = "demand", extra_params = "list"),
  function(scen, obj, extra_params = list()) {
    dem <- obj
    dem@name <- toString(dem@name)


    # check if only one commodity is specified
    if (length(dem@commodity) != 1) {
      stop(
        "Demand must have exactly one commodity. ", dem@name, " has ",
        length(dem@commodity), " commodities: ",
        paste(dem@commodity, collapse = ", ")
      )
    }

    # check if commodity is not NA
    if (is.na(dem@commodity)) {
      stop("Demand commodity in ", dem@name, " is NA.")
    }

    # check if commodity is in the list of commodities
    if (!(dem@commodity %in% scen@modInp@sets$comm)) {
      stop(
        'Commodity "', dem@commodity, '" used in demand "', dem@name,
        '" is not declared in the model.'
      )
    }


    ## pDemand ####
    dat <- data.table(
      dem = dem@name,
      comm = dem@commodity,
      region = dem@demand$region,
      year = dem@demand$year,
      timeslice = dem@demand$timeslice,
      value = as.numeric(dem@demand$demand)
    ) |>
      force_cols_classes()

    if (length(dem@region) != 0) {
      # filter out unused regions
      if (any(!(dem@region %in% .known_regions(scen)))) {
        stop(
          'Region "', dem@region, '" used in demand "', dem@name,
          '" is not declared in the model.'
        )
      }
      # NB: `dat` has a column named `dem` (the demand name), which would shadow
      # the `dem` object inside data.table's NSE, so `dem@region` must be taken
      # into a local first.
      dem_regions <- dem@region
      # An NA region row is a wildcard: "every region in the object's scope",
      # exactly as export/import treat it. Expand it BEFORE the scope filter —
      # a bare `region %in% dem_regions` deleted the wildcard (NA %in% x is
      # FALSE) and the demand vanished without a trace. The filter still
      # applies afterwards, restricting explicit rows to the declared scope.
      dat <- .expand_na_region(dat, dem_regions)
      dat <- dat[region %in% dem_regions]
    }
    scen <- update_parameter(scen, "pDemand", dat)

    ## pDemScale ####
    # `@scale` is a parameter of its own, multiplied with `pDemand` in
    # `eqDemInp`, so the demand table stays the same in every year.
    .check_demand_units(dem)
    sc <- .demand_scale(dem)
    if (!is.null(sc)) {
      if ("timeslice" %in% names(sc)) {
        stop("Demand '", dem@name, "': `@scale` carries a `timeslice` column. ",
             "The slot scales a level by year and region; it does not ",
             "re-shape a year.", call. = FALSE)
      }
      dat <- data.table(dem = dem@name, region = as.character(sc$region),
                        year = as.integer(sc$year),
                        value = as.numeric(sc$scale)) |>
        force_cols_classes()
      scen <- update_parameter(scen, "pDemScale", dat)
    }

    ## pDemWeather ####
    # a demand saved before the slot existed has no link
    wt <- if (methods::.hasSlot(dem, "weather")) as.data.frame(dem@weather) else NULL
    if (NROW(wt) && "weather" %in% names(wt)) {
      wd <- if ("wdem" %in% names(wt)) as.numeric(wt$wdem) else rep(NA_real_, nrow(wt))
      # a link row with no multiplier reads the series as it is
      wd[is.na(wd)] <- 1
      dat <- data.table(weather = as.character(wt$weather), dem = dem@name,
                        value = wd)
      dat <- dat[!is.na(weather) & nzchar(weather)]
      if (nrow(dat)) {
        scen <- update_parameter(scen, "pDemWeather", force_cols_classes(dat))
      }
    }

    scen
  }
)

# =============================================================================#
## export ####
# =============================================================================#
setMethod(
  "ob2mi",
  signature(scen = "scenario", obj = "export", extra_params = "list"),
  function(scen, obj, extra_params = list()) {
    exp <- obj
    exp@name <- toString(exp@name)
    if (length(exp@commodity) != 1) {
      stop(
        "Export must have exactly one commodity. ", exp@name, " has ",
        length(exp@commodity), " commodities: ",
        paste(exp@commodity, collapse = ", ")
      )
    }
    if (is.na(exp@commodity)) {
      stop("Export commodity in ", exp@name, " is NA.")
    }
    if (!(exp@commodity %in% scen@modInp@sets$comm)) {
      stop(
        'Commodity "', exp@commodity, '" used in export "', exp@name,
        '" is not declared in the model.'
      )
    }


    ## pExportRowPrice ####
    # scen@modInp@parameters$pExportRowPrice@data
    dat <- data.table(
      expp = exp@name,
      # comm = exp@commodity,
      region = exp@export$region,
      year = exp@export$year,
      timeslice = exp@export$timeslice,
      value = as.numeric(exp@export$price)
    ) |>
      force_cols_classes()
    # A NA region means "all regions the export operates in". The export class
    # has no explicit @region slot yet, so get_region() returns nothing and we
    # fall back to all model regions.
    dat <- .expand_na_region(dat, c(get_region(exp), .model_regions(scen)))
    scen <- update_parameter(scen, "pExportRowPrice", dat)

    ## pExportRowRes ####
    # scen@modInp@parameters$pExportRowRes@data
    # `@reserve` is a data.frame since 0.85 (so it can carry a `cluster` column
    # and be split across price steps), but the parameter is still ONE value per
    # object: `pExportRowRes{expp}` caps the cumulative flow summed over every region,
    # year and timeslice. After variant expansion each step IS its own object, so
    # one value per object is exactly right.
    res <- as.data.frame(exp@reserve)
    if (nrow(res) && "res.up" %in% names(res)) {
      v <- res$res.up[!is.na(res$res.up) & is.finite(res$res.up)]
      if (length(v)) {
        dat <- data.table(expp = exp@name, value = as.numeric(v[1]))
        scen <- update_parameter(scen, "pExportRowRes", dat)
      }
    }

    ## pExportRow ####
    # scen@modInp@parameters$pExportRow@data
    dat <- .pack_bounds_long(exp@export, "exp", c("region", "year", "timeslice"))
    if (!is.null(dat)) {
      dat <- data.table(expp = exp@name, dat) |>
        .force_year_class_df()
      dat <- .expand_na_region(dat, c(get_region(exp), .model_regions(scen)))
      scen <- update_parameter(scen, "pExportRow", dat)
    }

    ## pExpWeather ####
    # an object saved before the slot existed has no link
    dat <- if (methods::.hasSlot(exp, "weather")) .pack_bounds_long(exp@weather, "wexp", c("weather"))
    if (!is.null(dat)) {
      dat$expp <- exp@name
      scen <- update_parameter(scen, "pExpWeather", force_cols_classes(dat))
    }


    scen
  }
)

# =============================================================================#
## import ####
# =============================================================================#
setMethod(
  "ob2mi",
  signature(scen = "scenario", obj = "import", extra_params = "list"),
  function(scen, obj, extra_params = list()) {
    imp <- obj
    imp@name <- toString(imp@name)
    if (length(imp@commodity) != 1) {
      stop(
        "Import must have exactly one commodity. ", imp@name, " has ",
        length(imp@commodity), " commodities: ",
        paste(imp@commodity, collapse = ", ")
      )
    }
    if (is.na(imp@commodity)) {
      stop("Import commodity in ", imp@name, " is NA.")
    }
    if (!(imp@commodity %in% scen@modInp@sets$comm)) {
      stop(
        'Commodity "', imp@commodity, '" used in import "', imp@name,
        '" is not declared in the model.'
      )
    }

    ## pImportRowPrice ####
    # scen@modInp@parameters$pImportRowPrice@data
    dat <- data.table(
      imp = imp@name,
      region = imp@import$region,
      year = imp@import$year,
      timeslice = imp@import$timeslice,
      value = as.numeric(imp@import$price)
    ) |>
      .force_year_class_df()
    # A NA region means "all regions the import operates in". The import class
    # has no explicit @region slot yet, so get_region() returns nothing and we
    # fall back to all model regions.
    dat <- .expand_na_region(dat, c(get_region(imp), .model_regions(scen)))
    scen <- update_parameter(scen, "pImportRowPrice", dat)

    ## pImportRowRes ####
    # scen@modInp@parameters$pImportRowRes@data
    # `@reserve` is a data.frame since 0.85 (so it can carry a `cluster` column
    # and be split across price steps), but the parameter is still ONE value per
    # object: `pImportRowRes{imp}` caps the cumulative flow summed over every region,
    # year and timeslice. After variant expansion each step IS its own object, so
    # one value per object is exactly right.
    res <- as.data.frame(imp@reserve)
    if (nrow(res) && "res.up" %in% names(res)) {
      v <- res$res.up[!is.na(res$res.up) & is.finite(res$res.up)]
      if (length(v)) {
        dat <- data.table(imp = imp@name, value = as.numeric(v[1]))
        scen <- update_parameter(scen, "pImportRowRes", dat)
      }
    }

    ## pImportRow ####
    # scen@modInp@parameters$pImportRow@data
    dat <- .pack_bounds_long(imp@import, "imp", c("region", "year", "timeslice"))
    if (!is.null(dat)) {
      dat <- data.table(imp = imp@name, dat) |>
        .force_year_class_df()
      dat <- .expand_na_region(dat, c(get_region(imp), .model_regions(scen)))
      scen <- update_parameter(scen, "pImportRow", dat)
    }

    ## pImpWeather ####
    # an object saved before the slot existed has no link
    dat <- if (methods::.hasSlot(imp, "weather")) .pack_bounds_long(imp@weather, "wimp", c("weather"))
    if (!is.null(dat)) {
      dat$imp <- imp@name
      scen <- update_parameter(scen, "pImpWeather", force_cols_classes(dat))
    }



    scen
  }
)

# =============================================================================#
## supply ####
# =============================================================================#
setMethod(
  "ob2mi",
  signature(scen = "scenario", obj = "supply", extra_params = "list"),
  function(scen, obj, extra_params = list()) {
    sup <- obj
    sup@name <- toString(sup@name)
    if (length(sup@commodity) != 1) {
      stop(
        "Supply must have exactly one commodity. ", sup@name, " has ",
        length(sup@commodity), " commodities: ",
        paste(sup@commodity, collapse = ", ")
      )
    }
    if (is.na(sup@commodity)) {
      stop("Supply commodity in ", sup@name, " is NA.")
    }
    if (!(sup@commodity %in% scen@modInp@sets$comm)) {
      stop(
        'Commodity "', sup@commodity, '" used in supply "', sup@name,
        '" is not declared in the model.'
      )
    }


    ## pSupCost ####
    # scen@modInp@parameters$pSupCost@data
    dat <- data.table(
      sup = sup@name,
      comm = sup@commodity,
      region = sup@supply$region,
      year = sup@supply$year,
      timeslice = sup@supply$timeslice,
      value = as.numeric(sup@supply$cost)
    ) |>
      force_cols_classes()
    # rows with unset cost (NA) carry only availability bounds (e.g. free
    # land/resource supplies) -- no cost data to interpolate
    dat <- dat[!is.na(dat$value), , drop = FALSE]
    if (nrow(dat) > 0) scen <- update_parameter(scen, "pSupCost", dat)

    dat <- .pack_bounds_long(sup@reserve, "res", c("region"))
    if (!is.null(dat)) {
      dat <- data.table(sup = sup@name, comm = sup@commodity, dat) |>
        force_cols_classes()
      scen <- update_parameter(scen, "pSupReserve", dat)
    }

    dat <- .pack_bounds_long(sup@supply, "ava", c("region", "year", "timeslice"))
    if (!is.null(dat)) {
      dat <- data.table(sup = sup@name, comm = sup@commodity, dat) |>
        force_cols_classes()
      scen <- update_parameter(scen, "pSupAva", dat)
    }





    ## pSupReserve ####
    # scen@modInp@parameters$pSupReserve@data
    dat <- data.table(
      sup = sup@name,
      comm = sup@commodity,
      region = sup@reserve$region,
      type = sup@reserve$type,
      value = as.numeric(sup@reserve$value)
    ) |>
      force_cols_classes()
    scen <- update_parameter(scen, "pSupReserve", dat)



    ## pSupWeather ####
    # scen@modInp@parameters$pSupWeather@data
    dat <- .pack_bounds_long(sup@weather, "wava", c("weather"))
    if (!is.null(dat)) {
      dat$sup <- sup@name
      dat <- force_cols_classes(dat)
      scen <- update_parameter(scen, "pSupWeather", dat)
    }

    scen
  }
)

# =============================================================================#
## weather ####
# =============================================================================#
setMethod(
  "ob2mi",
  signature(scen = "scenario", obj = "weather", extra_params = "list"),
  function(scen, obj, extra_params = list()) {
  wth <- obj
  wth@name <- toString(wth@name)
  if (length(wth@timeframe) == 0) {
    stop("Weather object must have a timeframe.")
  }

  ## pWeather ####
  # scen@modInp@parameters$pWeather@data
  # the build left the rows of the weather years it reads, labelled in
  # `wyear` (`select_weather_years()`); a row naming none, and a table without
  # the column, belongs to every weather year of the scenario
  dat <- data.table(
    weather = wth@name,
    wyear = if ("wyear" %in% names(wth@weather)) {
      as.character(wth@weather$wyear)
    } else {
      NA_character_
    },
    region = wth@weather$region,
    year = wth@weather$year,
    timeslice = wth@weather$timeslice,
    value = as.numeric(wth@weather$wval)
  ) |>
    force_cols_classes()
  wy_all <- is.na(dat$wyear)
  if (any(wy_all)) {
    members <- as.character(scen@modInp@sets$wyear)
    every <- dat[wy_all][rep(seq_len(sum(wy_all)), times = length(members))]
    every[, wyear := rep(members, each = sum(wy_all))]
    dat <- rbind(dat[!wy_all], every)
  }
  # A row leaving `region` NA is a wildcard, and it is the obvious way to write
  # a region-agnostic profile. Resolve it to the object's OWN scope -- the same
  # `.weather_scope()` the two weather maps use -- not to every region: left NA
  # here, `unfold_parameters()` has no `weather` key in `.region_allowed()` and
  # falls back to the whole region set, which in a multi-level model means
  # every coarse level as well. The maps meanwhile read `@region`, so the
  # parameter claimed the series where the maps said it did not live.
  dat <- .expand_na_region(dat, .weather_scope(
    wth, .weather_region_span(scen), .scen_geo_hierarchy(scen)))
  # the gaps take the value the series declares; a 0 needs no row
  if (!(.weather_gap_value(wth, scen) %||% 0) %in% 0) {
    fill <- .weather_fill_rows(scen, wth, .weather_served(scen, wth))
    if (!is.null(fill)) {
      fill$weather <- wth@name
      dat <- rbind(dat, force_cols_classes(data.table(fill)), fill = TRUE)
    }
  }
  scen <- update_parameter(scen, "pWeather", dat)

  scen
})

# =============================================================================#
## technology ####
# =============================================================================#
setMethod(
  "ob2mi",
  signature(scen = "scenario", obj = "technology", extra_params = "list"),
  function(scen, obj, extra_params = list()) {
    for (s in slotNames(obj)) {
      if (s %in% c("name", "timeframe", "commodity", "region", "misc")) {next}
      slot_info <- get_slot_meta(class(obj), s)
      if (is_empty(slot_info)) {next}
      slot_data <- get_lazy_data(obj, s)
      for (p in slot_info) {
        # @vintage rows are keyed by (vintage, cluster), which are not
        # dimSets of any lifespan parameter: resolve to one row per key
        # first, so dropping the keys cannot fabricate duplicate
        # (tech, region) rows -- conflicting keys error instead
        pdat <- if (identical(s, "vintage")) {
          .lifespan_resolve_df(as.data.frame(slot_data), p$colName,
                               obj@name)
        } else slot_data
        dat <- make_data_param(
          scen = scen,
          obj_name = obj@name,
          slot_data = pdat,
          par_meta = p,
          class_col = "tech"
          # par_name = p$name,
        )
        # a column declared in hours feeds a parameter that is a fraction of
        # the year
        if (p$name %in% .HOUR_DECLARED_PARAMS && NROW(dat) > 0 &&
            !is.null(dat[["value"]])) {
          dat[["value"]] <- .declared_to_param(p$name, dat[["value"]])
        }
        scen <- update_parameter(scen, p$name, dat)
      }
    }

    return(scen)
  }
)

# =============================================================================#
## storage ####
# =============================================================================#
setMethod(
  "ob2mi",
  signature(scen = "scenario", obj = "storage", extra_params = "list"),
  function(scen, obj, extra_params = list()) {
    # Which commodity a `comm`-dimensioned parameter belongs to. A storage now
    # has THREE roles (input / stored / output) instead of one `@commodity`, so
    # this has to pick the right one rather than inject one scalar. Keyed off the
    # parameter name, which already says which side it is about:
    #   pStorageInpEff, pStorageCostInp, pStorageInpAf*, pStorageWeatherInpAf*
    #   pStorageOutEff, pStorageCostOut, pStorageOutAf*, pStorageWeatherOutAf*
    #   everything else (StgEff, CostStore, StartLevel, NCap2Stg) -> the LEVEL
    # For a storage written with a bare `commodity =` all three roles hold the
    # same commodity, so this reproduces the old behaviour exactly.
    .role_comm <- function(pname) {
      pick <- if (grepl("inp", pname, ignore.case = TRUE)) {
        "input"
      } else if (grepl("out", pname, ignore.case = TRUE)) {
        "output"
      } else {
        "storage"
      }
      .get <- function(role) {
        cm <- tryCatch(as.character(methods::slot(obj, role)$comm),
                       error = function(e) character())
        unique(cm[!is.na(cm) & nzchar(cm)])
      }
      cm <- .get(pick)
      if (length(cm)) return(cm)
      # a role naming nothing falls back to one that does, so a partially
      # specified storage still resolves instead of erroring
      for (alt in c("storage", "input", "output")) {
        cm <- .get(alt)
        if (length(cm)) return(cm)
      }
      character()
    }
    for (s in slotNames(obj)) {
      if (s %in% c("name", "timeframe", "commodity", "region")) {next}
      slot_info <- get_slot_meta(class(obj), s)
      if (is_empty(slot_info)) {next}
      slot_data <- get_lazy_data(obj, s)
      if (identical(s, "target")) slot_data <- .storage_tier_labels(slot_data)
      for (p in slot_info) {
        #
        # Per-parameter COPY. Assigning back into `slot_data` made the first
        # parameter's commodity stick for every later one bound to the same
        # slot: `@seff` feeds pStorageInpEff, pStorageOutEff and pStorageStgEff,
        # so whichever was processed first stamped `comm` and the other two
        # silently inherited it. Harmless while all three roles held the same
        # commodity -- and wrong the moment they differ, which is the whole
        # point of the roles: an EV storing kWh and selling km had its km-per-kWh
        # `out.eff` filed under electricity, where nothing reads it, so the motor
        # ran at the default efficiency of 1.
        pdat0 <- slot_data
        if ("comm" %in% p$dimSets && is.null(pdat0$comm)) {
          .cm <- .role_comm(p$name)
          if (length(.cm)) {
            pdat0 <- pdat0 |> mutate(comm = .cm, .before = 1)
          }
        }
        pdat <- if (identical(s, "vintage")) {
          .lifespan_resolve_df(as.data.frame(pdat0), p$colName,
                               obj@name)
        } else pdat0
        dat <- make_data_param(
          scen = scen,
          obj_name = obj@name,
          slot_data = pdat,
          par_meta = p,
          class_col = "stg"
        )
        scen <- update_parameter(scen, p$name, dat)
      }
    }
    return(scen)
  }
)

# =============================================================================#
## trade ####
# =============================================================================#
setMethod(
  "ob2mi",
  signature(scen = "scenario", obj = "trade", extra_params = "list"),
  function(scen, obj, extra_params = list()) {
    for (s in slotNames(obj)) {
      if (s %in% c("name", "timeframe", "commodity", "region")) {next}
      slot_info <- get_slot_meta(class(obj), s)
      if (is_empty(slot_info)) {next}
      slot_data <- get_lazy_data(obj, s)
      for (p in slot_info) {
        pdat <- if (identical(s, "vintage")) {
          rs <- .lifespan_resolve_df(as.data.frame(slot_data), p$colName,
                                     obj@name)
          # pTradeOlife has no region dimension: a per-region lifespan on
          # a trade would silently collapse -- refuse it instead
          if (!"region" %in% p$dimSets && any(!is.na(rs$region))) {
            stop("trade '", obj@name, "' declares a per-region `",
                 p$colName, "` in `@vintage`, but `", p$name,
                 "` carries no region dimension; drop the region key",
                 call. = FALSE)
          }
          rs
        } else if (identical(s, "weather")) {
          .weather_link_routes(as.data.frame(slot_data), obj@routes, p$colName)
        } else slot_data
        dat <- make_data_param(
          scen = scen,
          obj_name = obj@name,
          slot_data = pdat,
          par_meta = p,
          class_col = "trade"
        )
        scen <- update_parameter(scen, p$name, dat)
      }
    }
    return(scen)
  }
)

# =============================================================================#
## tax ####
# =============================================================================#
setMethod(
  "ob2mi",
  signature(scen = "scenario", obj = "tax", extra_params = "list"),
  function(scen, obj, extra_params = list()) {
    # Routing (which rate column reaches which parameter) is not expressible in
    # the declarative `get_slot_meta()` mapping: `inp`/`out` belong to the
    # commodity parameters or to the process parameters depending on whether
    # the instrument carries process targeting, and feeding both would charge
    # one unit of flow twice. See R/levy.R.
    scen <- .levy_emit(scen, obj, "tax")
    return(scen)
  }
)

# =============================================================================#
## sub ####
# =============================================================================#
setMethod(
  "ob2mi",
  signature(scen = "scenario", obj = "subsidy", extra_params = "list"),
  function(scen, obj, extra_params = list()) {
    # Routing (which rate column reaches which parameter) is not expressible in
    # the declarative `get_slot_meta()` mapping: `inp`/`out` belong to the
    # commodity parameters or to the process parameters depending on whether
    # the instrument carries process targeting, and feeding both would charge
    # one unit of flow twice. See R/levy.R.
    scen <- .levy_emit(scen, obj, "subsidy")
    return(scen)
  }
)

# =============================================================================#
## constraint (user-defined) ####
# =============================================================================#
# A custom constraint compiles to the solver-agnostic GAMS-string IR
# (`scen@modInp@user_constraints[[name]]`) plus its supporting `pCns*`/`mCns*`
# parameters; the writers (write_glpk / write_jump / write_pyomo / write_gams)
# translate that IR per backend. Codegen reuses the proven `.getSetEquation`
# engine. Unlike the per-object methods above, this runs AFTER the mapping
# pipeline (via `.interp_user_constraints()` in interp.R), because a constraint
# references variable domain maps (e.g. mTechNew) that must already exist.
#
# `approxim` (the engine's set-value/calendar context) is taken from
# `extra_params$approxim` when supplied, else rebuilt here from `scen` -- same
# shape the settings builder uses. (Retiring `approxim` + the engine's legacy
# timeslice-ancestry/*RY timeslice handling in favour of mTimesliceFamily/pTimesliceAgg + a
# per-summand `timeframe` is deferred.)
setMethod(
  "ob2mi",
  signature(scen = "scenario", obj = "constraint", extra_params = "list"),
  function(scen, obj, extra_params = list()) {
    approxim <- extra_params$approxim
    if (is.null(approxim)) approxim <- .constraint_approxim(scen)

    # Upgrade any summand serialized before the `timeframe` slot existed, so
    # `.getSetEquation` can read `@timeframe` without erroring on old models.
    obj@lhs <- lapply(obj@lhs, .upgrade_summand)

    approxim$milestone_wyear <- .scen_wyear_pairs(scen)
    scen@modInp <- .getSetEquation(scen@modInp, obj, approxim)
    scen
  }
)

# =============================================================================#
## costs (custom cost terms in the objective) ####
# =============================================================================#
# Mirrors the `constraint` method: compiled AFTER the variable domain maps by
# `.interp_user_constraints`, never in the generic ob2mi loop. `.getCostEquation`
# (R/class-costs.R) appends the pCosts*/mCosts* parameters and the term of the
# vTotalUserCosts equation to `modInp@user_costs`; the write step assembles
# eqTotalUserCosts from those terms (R/write.R).
setMethod(
  "ob2mi",
  signature(scen = "scenario", obj = "costs", extra_params = "list"),
  function(scen, obj, extra_params = list()) {
    approxim <- extra_params$approxim
    if (is.null(approxim)) approxim <- .constraint_approxim(scen)
    scen@modInp <- .getCostEquation(scen@modInp, obj, approxim)
    scen
  }
)

# Set-value / calendar context the constraint IR engine needs, derived directly
# from `scen` (mirrors the `approxim` the settings builder assembles).
.constraint_approxim <- function(scen) {
  ss <- scen@settings
  mid <- as.integer(scen@modInp@sets$year)
  growth <- if (length(mid) > 0) c(diff(mid), 1L) else integer(0)
  names(growth) <- as.character(mid)
  out <- list(
    region = .model_regions(scen),
    # Pruned region hierarchy, so a summand's `geoframe` can be resolved to the
    # regions of that level (the spatial twin of `calendar@timeframes`).
    # NULL when no geoscale is attached.
    geo_hierarchy = .scen_geo_hierarchy(scen),
    # variant provenance (name, class, base, vintage, cluster), so a summand's
    # `vintage` / `cluster` filter resolves by JOIN rather than by parsing the
    # mangled variant name -- the separator is user-configurable. NULL when no
    # process has variants.
    variant = scen@modInp@sets$variant,
    year = ss@horizon@period,
    timeslice = scen@modInp@sets$timeslice,
    calendar = ss@calendar,
    solver = NULL,
    mileStoneYears = mid,
    mileStoneForGrowth = growth,
    fullsets = TRUE,
    optimizeRetirement = ss@optimizeRetirement
  )
  # the scales behind `proframe` / `commframe`, read when a term asks for one
  scales <- list()
  out$scale <- function(what) {
    if (is.null(scales[[what]])) scales[[what]] <<- .scale_groups(scen, what)
    scales[[what]]
  }
  # entity set members: `.getCostEquation` filters a cost's `subset`/`mult`
  # columns against these (a missing set would silently empty the map)
  for (nm in c("comm", "tech", "stg", "trade", "sup", "dem", "expp", "imp",
               "group", "weather")) {
    out[[nm]] <- scen@modInp@sets[[nm]]
  }
  out
}

# The unwired ob2mi("horizon") and ob2mi("calendar") methods were archived to
# depreciated/R/ob2mi-horizon-calendar.R (never dispatched; ob2mi("horizon") was
# the sole consumer of the `fn` list in depreciated/R/fn.R). Horizon/calendar
# parameters are built by ob2mi("settings") below and the `calendar` recipe.

# =============================================================================#
## settings ####
# =============================================================================#


# =============================================================================#
# Add settings ####
# =============================================================================#
setMethod(
  "ob2mi",
  signature(scen = "scenario", obj = "settings", extra_params = "list"),
  function(scen, obj, extra_params = list()) {
    # Settings -> modInp parameters. Relocated verbatim from the legacy
    # `.obj2modInp(modInp, settings, approxim)` method (R/obj2modInp.R) so the
    # interpolation pipeline no longer depends on it. The original variable names
    # are kept so the body stays identical to the legacy source: `app` is the
    # settings object, `obj` the modInp, `approxim` the interpolation context
    # assembled by `.interp_settings_params()` and passed via `extra_params`.
    app      <- obj
    approxim <- extra_params$approxim
    obj      <- scen@modInp

    clean_list <- c(
      "mTimesliceParentChild", "mTimesliceParentChildE", "mTimesliceNext",
      "mTimesliceFYearNext", "pWacc", "pSdr", "pTimesliceShare", "pDummyImportCost",
      "pDummyExportCost",
      "pTimesliceWeight",
      # "mStartMilestone", "mEndMilestone",
      "mMilestoneLast", "mMilestoneFirst", "mMilestoneNext",
      "mMilestoneHasNext", "mSameTimeslice", "mSameRegion", "ordYear",
      "pYearFraction",
      "cardYear", "pPeriodLen", "pDiscountFactor" #, "mDiscountZero"
    )
    for (i in clean_list) {
      obj@parameters[[i]] <- .resetParameter(obj@parameters[[i]])
    }
    obj <- .drop_config_param(obj)
    # Rates declared at a coarse geoscale level are inherited by the regions
    # below them -- a region's own rows override -- BEFORE the region filter
    # would drop them. The coarse rows are interpolated on their own below: a
    # process declared at the coarse region annuitises at that rate.
    .rate_inh <- .inherit_rates(
      as.data.frame(app@discount),
      .geo_hierarchy(tryCatch(getGeoscale(app), error = function(e) NULL), approxim$region),
      as.character(approxim$region))
    app@discount <- .rate_inh$rates
    app <- .filter_data_in_slots(app, approxim$region, "region")
    obj@parameters[["mTimesliceParentChild"]] <- .dat2par(
      obj@parameters[["mTimesliceParentChild"]],
      data.table(
        timeslice = as.character(approxim$calendar@timeslice_ancestry$parent),
        timeslicep = as.character(approxim$calendar@timeslice_ancestry$child),
        stringsAsFactors = FALSE
      )
    )
    obj@parameters[["mTimesliceParentChildE"]] <- .dat2par(
      obj@parameters[["mTimesliceParentChildE"]],
      data.table(
        timeslice = as.character(c(app@calendar@timeslice_share$timeslice,
                               approxim$calendar@timeslice_ancestry$parent)),
        timeslicep = as.character(c(app@calendar@timeslice_share$timeslice,
                                approxim$calendar@timeslice_ancestry$child)),
        stringsAsFactors = FALSE
      )
    )
    if (length(approxim$calendar@next_in_timeframe) != 0) {
      obj@parameters[["mTimesliceNext"]] <-
        .dat2par(obj@parameters[["mTimesliceNext"]],
                 approxim$calendar@next_in_timeframe)
      obj@parameters[["mTimesliceFYearNext"]] <-
        .dat2par(obj@parameters[["mTimesliceFYearNext"]],
                 approxim$calendar@next_in_year)
    }
    # The model's two rates: `wacc` annuitises investment (R/eac.R), `sdr`
    # discounts the objective (pDiscountFactor, below). `@discount` carries both
    # columns on every row -- `.discount_arg_to_rates()` expanded the `discount`
    # shorthand and rejected partial rows -- so neither needs a fallback here.
    # Interpolated over ANNUAL years, not milestones: the pDiscountFactor
    # cumprod below compounds year by year.
    approxim_no_mileStone_Year <- approxim
    approxim_no_mileStone_Year$mileStoneYears <- NULL
    pSdr <- .interp_numpar(app@discount, "sdr",
                           obj@parameters[["pSdr"]], approxim_no_mileStone_Year,
                           all.val = TRUE
    )
    pWacc <- .interp_numpar(app@discount, "wacc",
                            obj@parameters[["pWacc"]], approxim_no_mileStone_Year,
                            all.val = TRUE
    )
    if (nrow(.rate_inh$coarse) > 0L) {
      .apx_c <- approxim_no_mileStone_Year
      .apx_c$region <- unique(as.character(.rate_inh$coarse$region))
      pSdr <- rbind(pSdr, .interp_numpar(.rate_inh$coarse, "sdr", obj@parameters[["pSdr"]],
                                         .apx_c, all.val = TRUE))
      pWacc <- rbind(pWacc, .interp_numpar(.rate_inh$coarse, "wacc", obj@parameters[["pWacc"]],
                                           .apx_c, all.val = TRUE))
    }
    for (.r in list(list("pSdr", pSdr), list("pWacc", pWacc))) {
      obj@parameters[[.r[[1]]]] <-
        .dat2par(obj@parameters[[.r[[1]]]],
                 filter(.r[[2]], year %in% obj@parameters$year@data$year))
    }
    approxim_comm <- approxim
    approxim_comm[["comm"]] <- approxim$all_comm
    obj@parameters[["pTimesliceShare"]] <- .dat2par(
      obj@parameters[["pTimesliceShare"]],
      data.table(
        timeslice = approxim$calendar@timeslice_share$timeslice,
        value = approxim$calendar@timeslice_share$share
      )
    )
    approxim_comm$timeslice <- approxim$calendar@timeslice_share$timeslice

    data.table::setNumericRounding(2) # ignore small differences in 'unique' function
    # add pTimesliceWeight from calendar@misc$pTimesliceWeight o @timeslice_share$weight
    if (!is_null(approxim$calendar@misc$pTimesliceWeight)) {

      pTimesliceWeight_tmp <- data.table(
        year = approxim$calendar@misc$pTimesliceWeight$year,
        timeslice = approxim$calendar@misc$pTimesliceWeight$timeslice,
        value = approxim$calendar@misc$pTimesliceWeight$weight
      )
      if (is_null(pTimesliceWeight_tmp[["value"]])) {
        if (is_null(pTimesliceWeight_tmp[["weight"]])) {
          stop("No timeslice weight in calendar@misc$pTimesliceWeight$value or @timeslice_share$weight")
        }
        pTimesliceWeight_tmp <- rename(pTimesliceWeight_tmp, value = weight)
      }
    } else {
      pTimesliceWeight_tmp <- lapply(approxim$year, function(x) {
        data.table(
          year = x,
          timeslice = approxim$calendar@timeslice_share$timeslice,
          value = approxim$calendar@timeslice_share$weight
        )
      }) |> rbindlist()
    }

    # calculate timeslice weights for "parent" timeframes
    # requirements: weights are given for the lowest level time-timeslices
    # approxim$calendar@timeslice_share |>
    #   select(-weight) |>
    #   left_join(, by = "timeslice")

    a <- pTimesliceWeight_tmp |>
      # On a multi-level calendar a child has several ancestors, and the weights
      # carry one row per year, so the pairing is many-to-many by construction.
      left_join(approxim$calendar@timeslice_ancestry, by = c("timeslice" = "child"),
                relationship = "many-to-many") |>
      left_join(select(approxim$calendar@timeslice_share, -weight),
                by = c("parent" = "timeslice")) |>
      rename(weight = value) |>
      filter(!is.na(parent))

    # (timeframe, ancestor, finest timeslice) of every timetable row
    b <-
      as.data.frame(approxim$calendar@timetable)[
        , .calendar_frames(approxim$calendar), drop = FALSE] |>
      mutate(timeslice = .calendar_leaves(approxim$calendar)) |>
      pivot_longer(cols = -timeslice, names_to = "timeframe",
                   values_to = "parent") |>
      as.data.table() |>
      select(timeframe, parent, timeslice) |>
      arrange(timeframe, parent, timeslice)

    ab <- left_join(a, b, by = c("timeslice", "parent")) |>
      group_by(year, parent) |>
      summarise(value = weighted.mean(weight, w = share)) |>
      rename(timeslice = parent) |>
      as.data.table()

    # The top (ANNUAL) slice is full-year magnitude (weight = 1) by the
    # timeframe contract; the descendant mean reproduces the sub-annual
    # 1/year_fraction instead, so recomputation never overrides the top
    # row (a differing pair would both survive the unique() below).
    .top_ts <- as.character(approxim$calendar@timeslice_share$timeslice[1])
    ab <- ab[timeslice != .top_ts]

    pTimesliceWeight_tmp <- rbind(pTimesliceWeight_tmp, ab) |>
      filter(year %in% approxim$mileStoneYears) |>
      unique()

    obj@parameters[["pTimesliceWeight"]] <- .dat2par(
      obj@parameters[["pTimesliceWeight"]],
      pTimesliceWeight_tmp
    )
    # agg-rewrite: intensive timeslice-aggregation weight pTimesliceAgg[year, parent, child]
    # = pTimesliceWeight[year, child] / pTimesliceWeight[year, parent], over SELF
    # pairs plus ALL ancestor-descendant pairs (@timeslice_ancestry). Immediate
    # pairs drive the one-level roll-up in eqOutTot/eqInpTot; the transitive and
    # self pairs serve the cross-into-coarser sums (eqEmsFuelTot, the *Tot Agg
    # branches, eqAggOutTot, eqTradeIrA*Tot, eqTechAfs*), whose pairing sets are
    # self-or-descendant. The ratio is 1 on a full calendar and everywhere
    # sub-annual; 1/year_fraction where the parent is the top (ANNUAL) slice.
    .agg_pairs <- rbind(
      data.table(
        parent = as.character(approxim$calendar@timeslice_share$timeslice),
        child = as.character(approxim$calendar@timeslice_share$timeslice)),
      data.table(
        parent = as.character(approxim$calendar@timeslice_ancestry$parent),
        child = as.character(approxim$calendar@timeslice_ancestry$child))
    ) |> unique()
    pTimesliceAgg_tmp <- dplyr::as_tibble(.agg_pairs) |>
      dplyr::transmute(timeslice = as.character(parent),
                       timeslicep = as.character(child)) |>
      # Joined on the child alone: each (parent, child) pair must fan out across
      # every year before `w_parent` is attached by (year, timeslice) below.
      dplyr::left_join(dplyr::rename(pTimesliceWeight_tmp,
                                     timeslicep = timeslice, w_child = value),
                       by = "timeslicep", relationship = "many-to-many") |>
      dplyr::left_join(dplyr::rename(pTimesliceWeight_tmp, w_parent = value),
                       by = c("year", "timeslice")) |>
      dplyr::filter(!is.na(w_child) & !is.na(w_parent) & w_parent != 0) |>
      dplyr::transmute(year, timeslice, timeslicep, value = w_child / w_parent) |>
      as.data.table()
    obj@parameters[["pTimesliceAgg"]] <- .dat2par(
      obj@parameters[["pTimesliceAgg"]], pTimesliceAgg_tmp)
    rm(pTimesliceAgg_tmp)
    rm(a, b, ab, pTimesliceWeight_tmp)

    if (nrow(app@horizon@intervals) == 0) { # ???
      app <- setHorizon(app,
                        horizon = app@horizon@period,
                        intervals = rep(1, length(app@horizon@period)))
    }
    obj@parameters[["mMilestoneLast"]] <- .dat2par(
      obj@parameters[["mMilestoneLast"]],
      data.table(year = max(.lp_years(app@horizon)))
    )
    obj@parameters[["mMilestoneFirst"]] <- .dat2par(
      obj@parameters[["mMilestoneFirst"]],
      data.table(year = min(.lp_years(app@horizon)))
    )
    obj@parameters[["mMilestoneNext"]] <- .dat2par(
      obj@parameters[["mMilestoneNext"]],
      data.table(year = utils::head(.lp_years(app@horizon), -1L),
                 yearp = utils::tail(.lp_years(app@horizon), -1L))
    )
    obj@parameters[["mMilestoneHasNext"]] <- .dat2par(
      obj@parameters[["mMilestoneHasNext"]],
      data.table(year = utils::head(.lp_years(app@horizon), -1L))
    )

    obj@parameters[["mSameTimeslice"]] <- .dat2par(
      obj@parameters[["mSameTimeslice"]],
      data.table(timeslice = app@calendar@timeslice_share$timeslice,
                 timeslicep = app@calendar@timeslice_share$timeslice)
    )
    obj@parameters[["mSameRegion"]] <- .dat2par(
      obj@parameters[["mSameRegion"]],
      data.table(region = app@region,
                 regionp = app@region)
    )
    tmp <- .get_data_slot(obj@parameters$year)
    tmp$value <- tmp$year - min(tmp$year) + 1
    obj@parameters[["ordYear"]] <- .dat2par(obj@parameters[["ordYear"]], tmp)
    obj@parameters[["cardYear"]] <- .dat2par(obj@parameters[["cardYear"]],
                                             tmp[nrow(tmp), , drop = FALSE])

    # The year column and the length column must come from the SAME interval
    # rows. The horizon lists every milestone, including the base year whose
    # interval is one year long, so pairing solved years against all intervals
    # recycles -- and the projection's first milestone silently inherits the
    # base year's length. Filter the rows once, then read both from it.
    .iv <- as.data.frame(app@horizon@intervals)
    .iv <- .iv[as.integer(.iv$mid) %in% .lp_years(app@horizon), ,
               drop = FALSE]
    obj@parameters[["pPeriodLen"]] <- .dat2par(
      obj@parameters[["pPeriodLen"]],
      data.table(year = as.integer(.iv$mid),
                 value = as.integer(.iv$end - .iv$start + 1),
                 stringsAsFactors = FALSE)
    )
    # Cumulative discount factor for the objective -- built from the SOCIAL
    # discount rate. The financing rate (`wacc`) never enters here; it is spent
    # in R/eac.R annuitising investment.
    pSdr <- pSdr[sort(pSdr$year, index.return = TRUE)$ix, , drop = FALSE]
    pDiscountFactor <- pSdr[0, , drop = FALSE]
    for (l in unique(pSdr$region)) {
      dd <- pSdr[pSdr$region == l, , drop = FALSE]
      if (!app@discountFirstYear) dd$value[which.min(dd$year)] <- 0
      dd$value <- cumprod(1 / (1 + dd$value))
      pDiscountFactor <- rbind(pDiscountFactor, dd)
    }
    # The base year's factor is 1 and equals `defVal`, so `prune = TRUE`
    # drops the parameter entirely -- the objective then reads the default,
    # which IS the computed value. An absent pDiscountFactor on a base-year
    # scenario is pruning working, not a missing declaration.
    obj@parameters[["pDiscountFactor"]] <-
      .dat2par(obj@parameters[["pDiscountFactor"]],
               filter(pDiscountFactor, year %in% obj@parameters$year@data$year)
      )
    # `pObjWeight` -- the objective's weight on each `(region, year)` cost
    # cell: the product of `horizon@intervals$weight` (the year half) and
    # `config@objectiveWeights` (the region half). Built here beside
    # `pDiscountFactor` and deliberately NOT folded into it -- `cfg@discount`
    # feeds `levcost()`'s own discounting as well as the objective, so a
    # weight placed there would silently corrupt every levelised cost while
    # the objective still looked right. See R/objective-weights.R.
    #
    # NULL when nothing is declared: no rows are written and every backend
    # reads the `defVal` of 1, so an unweighted model is bit-identical to one
    # built before the weight existed.
    .ow <- .obj_weight_cells(app, app@region,
                             .get_data_slot(obj@parameters$year)$year)
    if (!is.null(.ow) && NROW(.ow)) {
      obj@parameters[["pObjWeight"]] <-
        .dat2par(obj@parameters[["pObjWeight"]], .ow)
    }

    # `pYearFraction` is the fraction of the year a milestone's timeslices
    # cover: 1 on a full calendar, less where the year is solved on a SAMPLE
    # of one (0.5 for two of four seasons).
    #
    # It used to be filled from `settings@yearFraction` -- a slot deprecated
    # as "experimental, unwired" (interpolation.R warns on any attempt to set
    # it) whose one-row prototype `(year = NA, fraction = 1)` was RECYCLED
    # across the year rows rather than joined on `year`. So it read 1 for
    # every year however the calendar was sampled, and a second row would
    # have misaligned the years silently. The calendar is where the number
    # lives, and with a calendar per milestone each year has its own.
    pYearFraction <- .get_data_slot(obj@parameters$year)
    .yfd <- tryCatch(.year_fraction_df(scen), error = function(e) NULL)
    if (!is.null(.yfd)) {
      v <- .yfd$fraction[match(as.integer(pYearFraction$year),
                               as.integer(.yfd$year))]
      v[!is.finite(v)] <- 1
      pYearFraction$value <- v
    } else {
      pYearFraction$value <- 1
    }
    obj@parameters[["pYearFraction"]] <-
      .dat2par(obj@parameters[["pYearFraction"]], pYearFraction)
    scen@modInp <- obj
    scen
  }
)

# =============================================================================#
# functions ####
# =============================================================================#
force_cols_classes <- function(dtf) {
  # Runs once per parameter chunk (hundreds of thousands of small tables per
  # interpolation): columns are looked up by name once, read with `.subset2()`
  # for lists and data frames, and only the present ones are tested.
  col <- if (is.list(dtf)) .subset2 else function(x, i) x[[i]]
  nm <- names(dtf)
  year_vars <- c("year", "yearp", "start", "end", "olife")
  force_class <- "integer"
  for (y in year_vars[year_vars %in% nm]) {
    if (!inherits(col(dtf, y), force_class)) {
      dtf[[y]] <- as(col(dtf, y), force_class)
    }
  }
  string_vars <- c(
    "comm", "commp",
    "timeslice", "timeslicep",
    "region", "regionp",
    "exp", "expp",
    "stg", "stgp",
    "group",
    "tech", "techp",
    "dem", "comm", "sup", "trade", "weather",
    # a label inside the model, unlike the milestone `year`
    "wyear"
  )

  for (s in unique(string_vars[string_vars %in% nm])) {
    if (!inherits(col(dtf, s), "character")) {
      dtf[[s]] <- as.character(col(dtf, s))
    }
  }

  # The `value` column is always numeric (double): source slots may declare it
  # as integer (e.g. trade `olife = integer()`), which would otherwise clash
  # with the numeric `value` column of the target parameter in `d2p`.
  if ("value" %in% nm && !inherits(col(dtf, "value"), "numeric")) {
    dtf[["value"]] <- as.numeric(col(dtf, "value"))
  }

  # The bounds `type` column is a factor (levels lo, up) in memory but round-trips
  # through CSV as plain character; restore the factor so an on-disk parameter is
  # byte-identical to an in-memory one.
  if ("type" %in% nm && !is.factor(col(dtf, "type"))) {
    dtf[["type"]] <- factor(as.character(col(dtf, "type")), levels = c("lo", "up"))
  }

  # a data frame becomes a table of its own copied columns (as
  # `as.data.table()` does, at a fraction of the per-call cost)
  if (is.data.frame(dtf) && !is.data.table(dtf)) {
    return(data.table::setDT(data.table::copy(as.list(dtf))))
  }
  as.data.table(dtf)
}

# Store of the chunks `d2p()` parks in bulk mode: one environment per parameter
# object, keyed by `@misc$.pending_key`, inside `.step_clock` (dropped at the
# start of every interpolation). Appending to an environment copies nothing.
.pending_store <- function() {
  st <- .step_clock$pending
  if (is.null(st)) {
    st <- new.env(parent = emptyenv())
    st$.n <- 0L
    .step_clock$pending <- st
  }
  st
}
.pending_new_key <- function() {
  st <- .pending_store()
  st$.n <- st$.n + 1L
  key <- paste0("k", st$.n)
  e <- new.env(parent = emptyenv())
  e$n <- 0L
  assign(key, e, envir = st)
  key
}
.pending_add <- function(key, chunk) {
  e <- get(key, envir = .pending_store())
  e$n <- e$n + 1L
  assign(as.character(e$n), chunk, envir = e)
  invisible()
}
# The parked chunks of a parameter, in write order (legacy `@misc` list first).
.pending_chunks <- function(obj) {
  old <- obj@misc[[".pending_chunks"]]
  key <- obj@misc[[".pending_key"]]
  st <- .step_clock$pending
  if (is.null(key) || is.null(st) || !exists(key, envir = st, inherits = FALSE)) {
    return(old)
  }
  e <- get(key, envir = st)
  if (e$n == 0L) return(old)
  c(old, unname(mget(as.character(seq_len(e$n)), envir = e)))
}
.pending_drop <- function(obj) {
  key <- obj@misc[[".pending_key"]]
  st <- .step_clock$pending
  if (!is.null(key) && !is.null(st) && exists(key, envir = st, inherits = FALSE)) {
    rm(list = key, envir = st)
  }
  invisible()
}

# Merge the chunks `d2p()` parked in bulk mode into each parameter's `@data`.
#
# In bulk mode `d2p()` appends to `@misc$.pending_chunks` rather than rebuilding
# (and re-de-duplicating) the accumulated table on every write -- doing that per
# write is what made the object loop quadratic in the number of objects. Set
# union is associative, so collapsing once here reproduces exactly the table the
# eager path produced. Called by `interpolate_model()` after the object loop;
# a no-op when nothing is pending.
.flush_pending_parameters <- function(scen) {
  for (nm in names(scen@modInp@parameters)) {
    p <- scen@modInp@parameters[[nm]]
    pend <- .pending_chunks(p)
    if (length(pend) == 0 && !isTRUE(p@misc[[".dedup_pending"]]) &&
        is.null(p@misc[[".pending_key"]])) next
    if (length(pend) > 0) {
      if (isOnDisk(p)) {
        # one disk write per parameter: existing store content + all parked
        # chunks, deduplicated once (set union is associative, so this equals
        # the eager per-write result)
        base <- get_data_slot(p, optional = TRUE, dedup = FALSE)
        full <- unique(rbindlist(
          c(if (!is.null(base) && nrow(base) > 0) list(force_cols_classes(base)),
            pend),
          use.names = TRUE, ignore.attr = TRUE))
        pth <- getObjPath(p)
        if (is.null(pth)) pth <- p@misc[[".pending_path"]]
        if (is.null(pth)) {
          stop("on-disk parameter '", nm, "' has no store path at flush",
               call. = FALSE)
        }
        p <- .param_ref_clear(p)
        p@data <- full
        p <- obj2disk(p, format = .store_format(fp(pth, "data")))
        p@data <- reset_slot(p@data)
      } else {
        p <- .param_ref_clear(p)
        p@data <- unique(rbindlist(c(list(p@data), pend),
          use.names = TRUE, ignore.attr = TRUE
        ))
      }
    } else if (!isOnDisk(p) && !is.null(p@data) && nrow(p@data) > 0) {
      p@data <- unique(p@data)
    }
    .pending_drop(p)
    p@misc[[".pending_chunks"]] <- NULL
    p@misc[[".pending_key"]] <- NULL
    p@misc[[".pending_path"]] <- NULL
    p@misc[[".dedup_pending"]] <- NULL
    scen@modInp@parameters[[nm]] <- p
  }

  # Post-condition. Bulk mode parks chunks in `@misc$.pending_chunks`; if any
  # survive this flush the scenario ships with unmaterialised `@data`, which
  # writes out as a model with missing parameters and solves to OPTIMAL with
  # objective 0 -- silently. Assert instead of hoping.
  .left <- names(scen@modInp@parameters)[vapply(
    scen@modInp@parameters,
    function(p) length(.pending_chunks(p)) > 0L, logical(1))]
  if (length(.left) > 0L) {
    stop("interpolation left ", length(.left),
         " parameter(s) unmaterialised after the final flush: ",
         paste(utils::head(.left, 10), collapse = ", "),
         if (length(.left) > 10L) ", ..." else "",
         "\n  Their `@data` is still parked in `@misc$.pending_chunks`, so the ",
         "model would be written out with those parameters empty.",
         call. = FALSE)
  }
  scen
}

# =============================================================================#
# .expand_na_region: materialise wildcard (NA) region rows of a collected
# parameter to explicit regions.
#
# A NA in the `region` column means "applies to every operative region of the
# object". Such rows are expanded to one row per region in `regs` (the object's
# regions, or all model regions when the object declares none). Rows that
# already carry an explicit region win at the same non-region key, so a NA
# wildcard never overrides or duplicates a region the user set explicitly.
# =============================================================================#
.expand_na_region <- function(dat, regs) {
  if (is.null(dat) || !"region" %in% colnames(dat) || nrow(dat) == 0) {
    return(dat)
  }
  na_rows <- is.na(dat$region)
  if (!any(na_rows)) {
    return(dat)
  }
  regs <- unique(as.character(regs))
  regs <- regs[!is.na(regs) & nzchar(regs)]
  if (length(regs) == 0) {
    return(dat)
  }
  was_dt <- data.table::is.data.table(dat)
  dat <- as.data.frame(dat)
  key <- setdiff(colnames(dat), c("region", "value", "type"))
  explicit <- dat[!na_rows, , drop = FALSE]
  wild <- dat[na_rows, setdiff(colnames(dat), "region"), drop = FALSE]
  grid <- dplyr::cross_join(wild, data.frame(region = regs,
                                             stringsAsFactors = FALSE))
  # Explicit region rows win over a wildcard at the same full key.
  if (nrow(explicit) > 0) {
    grid <- dplyr::anti_join(grid, explicit, by = c(key, "region"))
  }
  out <- dplyr::bind_rows(explicit, grid[, colnames(dat), drop = FALSE])
  if (was_dt) data.table::as.data.table(out) else out
}

# =============================================================================#
# Set operations of base R without the generic checks of `intersect()` /
# `setdiff()`: same result (unique, in the order of `x`) for character
# vectors, a fraction of the cost on the per-object path below.
.isect <- function(x, y) x[!duplicated(x) & match(x, y, 0L) > 0L]
.sdiff <- function(x, y) x[!duplicated(x) & match(x, y, 0L) == 0L]

# Rows with a non-missing `value`; the table itself when none is missing.
.drop_na_value <- function(dat) {
  if (anyNA(dat$value)) dat[!is.na(dat$value), , drop = FALSE] else dat
}

make_data_param <- function(
    scen,
    obj_name,
    slot_data,
    par_meta,
    class_col = NULL
  ) {


  if (!inherits(slot_data, "data.frame")) {
    slot_data <- data.frame(value = slot_data)
    short_name <- "value"
  } else {
    short_name <- par_meta$colName
  }

  # A slot data.frame deserialised under an older class version can lack the
  # column this parameter reads -- `@invcost$eac` and `@invcost$payback` are
  # exactly that case for objects built before they existed. `rename()` (numpar)
  # and `pivot_longer()` (bounds) both error on a missing column, but an absent
  # column just means the user set nothing, so return the empty schema.
  .wanted <- if (par_meta$type == "bounds") {
    paste0(par_meta$colName, c(".lo", ".up", ".fx"))
  } else {
    short_name
  }
  if (!any(.wanted %in% names(slot_data))) {
    return(.empty_param_data(scen@modInp@parameters[[par_meta$name]]))
  }

  # HOT PATH: this function runs once per (object x slot x parameter) --
  # hundreds of thousands of calls on tiny tables per interpolation -- so it is
  # written in base subsetting. The dplyr verbs it replaces spent their time in
  # per-call tidyselect/DataMask setup, ~2/3 of the whole ob2mi stage on the
  # 41-node vintaged model. Selection order, melt row order (row-major, as
  # pivot_longer) and the filter/unique sequence reproduce the verb chain
  # exactly.
  dim_sets <- scen@modInp@parameters[[par_meta$name]]@dimSets

  # add the object-name key column (constant). Appended, not prepended: the
  # closing dim_sets reorder fixes every column position, so the intermediate
  # position is free and the data.frame() constructor is avoided.
  .prepend_class_col <- function(dat) {
    if (is.null(class_col) || !is.null(dat[[class_col]])) return(dat)
    dat[[class_col]] <- rep.int(obj_name, nrow(dat))
    dat
  }

  # first-occurrence dedup in row order, radix instead of the column-pasting
  # duplicated.data.frame
  .dedup <- function(dat) {
    if (nrow(dat) < 2L) return(dat)
    if (isTRUE(getOption("energyRt.bulk_param_write", FALSE))) return(dat)
    dat[!duplicated(data.table::as.data.table(dat)), , drop = FALSE]
  }

  if (par_meta$type == "bounds") {
    bound_names <- paste0(par_meta$colName, c(".lo", ".up", ".fx"))

    keep <- .isect(c(dim_sets, bound_names), names(slot_data))
    dat <- slot_data[, keep, drop = FALSE]

    dat <- .prepend_class_col(dat)

    # dimension columns absent from the slot data (e.g. objects saved under an
    # older class version without a `timeslice` column) are unset -> NA wildcard
    for (m in .sdiff(dim_sets, names(dat))) {
      dat[[m]] <- rep(NA, nrow(dat))
    }

    # Pack RAW (sparse) bounds in long format with `type` in {lo, up, fx}:
    # row-major melt, one long row per (source row x present bound column).
    present <- .isect(bound_names, names(dat))
    id_cols <- .sdiff(names(dat), present)
    n <- nrow(dat)
    k <- length(present)
    long <- dat[rep(seq_len(n), each = k), id_cols, drop = FALSE]
    long$type <- rep.int(
      substring(present, nchar(par_meta$colName) + 2L), n)
    # rbind stacks the k bound columns; column-major read = row-major melt
    long$value <- as.vector(do.call(rbind, unname(dat[present])))
    rownames(long) <- NULL
    dat <- long

    # fixed (fx) bounds -> explicit lo + up rows (see .expand_fx_bounds)
    dat <- .expand_fx_bounds(dat)

    dat <- force_cols_classes(
      dat[, c(dim_sets, "type", "value"), drop = FALSE])

  } else {
    # Pack RAW (sparse) numeric values. Interpolation is deferred to
    # `interpolate_parameters`.
    keep <- .isect(c(dim_sets, short_name), names(slot_data))
    dat <- slot_data[, keep, drop = FALSE]
    names(dat)[names(dat) == short_name] <- "value"
    dat <- .dedup(.drop_na_value(dat))

    dat <- .prepend_class_col(dat)

    # dimension columns absent from the slot data (e.g. objects saved under an
    # older class version without a `timeslice` column) are unset -> NA wildcard
    for (m in .sdiff(dim_sets, names(dat))) {
      dat[[m]] <- rep(NA, nrow(dat))
    }

    dat <- force_cols_classes(
      dat[, c(dim_sets, "value"), drop = FALSE])
  }

  dat <- .dedup(.drop_na_value(dat))
  rownames(dat) <- NULL
  # classes are already the canonical ones; d2p() need not coerce again
  attr(dat, "en_cols_forced") <- TRUE

  dat
}
# =============================================================================#
# `.modInp` is baked package data, so the scan below is a pure function of its
# arguments; ob2mi calls it once per (object x slot) and the linear pass over
# ~500 registry entries added up. Process-lifetime cache, keyed on the args.
.slot_meta_cache <- new.env(parent = emptyenv())

get_slot_meta <- function(class = NULL,
                          slot = NULL,
                          type = NULL,
                          # type = "bounds",
                          # type = "numpar",
                          dimSets = NULL,
                          colName = NULL,
                          return_names = NULL,
                          flat = length(return_names) == 1,
                          ...
                          ) {

  .enc <- function(v) if (is.null(v)) "<NULL>" else paste(v, collapse = ",")
  .key <- paste(.enc(class), .enc(slot), .enc(type), .enc(dimSets),
                .enc(colName), .enc(return_names), isTRUE(flat), sep = "|")
  .hit <- .slot_meta_cache[[.key]]
  if (!is.null(.hit)) return(.hit)

  ll <- list()
  for (x in .modInp) {
    if (!is.null(class) && !any(x$class %in% class)) {next}
    if (!is.null(slot) && !any(x$slot %in% slot)) {next}
    if (!is.null(type) && !any(x$type %in% type)) {next}
    if (!is.null(dimSets) && !all(dimSets %in% x$dimSets)) {next}
    if (!is.null(colName) && !any(x$colName %in% colName)) {next}
    x_name <- x$name
    if (!is.null(return_names)) {
      if (length(return_names) > 1 || isFALSE(flat)) {
        x <- x[names(x) %in% return_names]
      } else {
        if (!return_names %in% names(x)) {
          warning(
            paste("Slot", x_name, "does not have a name", return_names)
          )
        } else {
          x <- x[[return_names]]
        }
      }

    }
    ll[[x_name]] <- x
  }
  .slot_meta_cache[[.key]] <- ll
  ll
}

# =============================================================================#



