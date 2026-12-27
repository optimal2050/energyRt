#' S4 class to represent weather factors
#' 
#' @name class-weather
#'
#' @inherit newWeather description
#' @inherit newWeather details
#'
#' @md
#' @slot name `r get_slot_doc("weather", "name")`
#' @slot desc `r get_slot_doc("weather", "desc")`
#' @slot units `r get_slot_doc("weather", "units")`
#' @slot geoframe `r get_slot_doc("weather", "geoframe")`
#' @slot region `r get_slot_doc("weather", "region")`
#' @slot timeframe `r get_slot_doc("weather", "timeframe")`
#' @slot defVal `r get_slot_doc("weather", "defVal")`
#' @slot cluster `r get_slot_doc("weather", "cluster")`
#' @slot weather `r get_slot_doc("weather", "weather")`
#' @slot interpolation `r get_slot_doc("weather", "interpolation")`
#' @slot misc `r get_slot_doc("weather", "misc")`
#'
#' @include class-export.R
#' @family class weather data
#' @rdname class-weather
#'
#' @export
#'
setClass("weather",
  representation(
    name = "character",
    desc = "character",
    units = "data.frame",
    geoframe = "character",
    region = "character",
    timeframe = "character",
    cluster = "data.frame",
    weather = "data.frame",
    defVal = "data.frame",
    interpolation = "data.frame",
    misc = "list"
  ),
  prototype(
    name = "",
    desc = "",
    units = data.frame(
      wval = character(),
      stringsAsFactors = FALSE
    ),
    geoframe = character(),
    region = character(),
    timeframe = character(),
    # Resource tiers: one series per grade in one object. No share columns --
    # a capacity-factor series has no capacity or activity to tie.
    cluster = data.frame(
      cluster = character(),
      desc = character(),
      region = character(),
      order = integer(),
      stringsAsFactors = FALSE
    ),
    weather = data.frame(
      cluster = character(),
      wyear = integer(),
      region = character(), #
      year = integer(),
      timeslice = character(),
      wval = numeric(),
      stringsAsFactors = FALSE
    ),
    # Per-object overrides of the catalogue's default and interpolation
    # rule, keyed by PARAMETER name (a column name of this class is
    # accepted and resolved). Empty by default: one row, zero columns,
    # so `$<-` works. See `.check_param_overrides()`.
    defVal = data.frame(row.names = 1L),
    interpolation = data.frame(row.names = 1L),
    misc = list()
  ),
  S3methods = FALSE
)
setMethod("initialize", "weather", function(.Object, ...) {
  .refuse_initialize_dots("weather", "newWeather", ...)
  .Object
})


#' Create new weather object
#'
#' @description
#' `weather` is a data-carrying class with exogenous shocks
#' used to influence operation of processes in the model.
#'
#' @details
#' Weather factors are separated from the model parameters
#' and can be added or replaced for different scenarios.
#'
#' `wyear` is the year the weather was observed in: alternative conditions for
#' the same model year. A build reads the weather years named by
#' `interpolate_model(wyear = )` or declared on the model; with several, one
#' set of capacities is operated in each of them, and costs enter the objective
#' as their weighted mean. Most series need only `wyear`.
#'
#' `year` is the model year a row applies to: the series changes along the
#' horizon, for example with better turbines. The years between the given ones
#' take the previous value, those before the first and after the last take the
#' nearest (`back.prev.forw`). Another rule is set with `interpolation`, for
#' example `list(wval = "back.inter.forw")` for a linear change; a model year
#' the rule leaves without a value is an error.
#'
#' One object uses `year` or `wyear`, not both. For a trend on top of weather
#' years, give the trend as a second weather object, with `year` and
#' `timeframe = "ANNUAL"`, and link the process to both: the factors multiply.
#'
#' @md
#' @param name `r get_slot_doc("weather", "name")`
#' @param desc `r get_slot_doc("weather", "desc")`
#' @param unit character, the object's own measure, stored in `@units$wval`.
#'   See [getUnit()].
#' @param units `r get_slot_doc("weather", "units")`
#' @param geoframe `r get_slot_doc("weather", "geoframe")`
#' @param region `r get_slot_doc("weather", "region")`
#' @param timeframe `r get_slot_doc("weather", "timeframe")`
#' @param defVal `r get_slot_doc("weather", "defVal")`
#' @param cluster `r get_slot_doc("weather", "cluster")`
#' @param weather `r get_slot_doc("weather", "weather")`
#' @param interpolation `r get_slot_doc("weather", "interpolation")`
#' @param misc `r get_slot_doc("weather", "misc")`
#'
#' @return weather object with given specifications.
#' @export
#' @rdname newWeather
#' @family weather
#'
#' @examples
#' \dontrun{
#' 
#' # use/make time resolution of the model: timetalbe
#' ttbl <- make_timetable(tsl_levels$d365_h24)
#' ttbl
#' 
#' WSOL <- newWeather(
#'   name = "WSOL",
#'   desc = "Horiontal solar PV capacity factor",
#'   timeframe = "HOUR",
#'   defVal = 0, # the hours without a row
#'   weather = data.frame(
#'     region = "R1",
#'     wyear = 2015, # the year of observation
#'     timeslice = ttbl$HOUR,
#'     wval = runif(nrow(ttbl), 0., 1) # use your data
#'   )
#' )
#'
#' # ageing of the panels: one factor per model year, linear in between
#' WAGE <- newWeather(
#'   name = "WAGE",
#'   timeframe = "ANNUAL",
#'   weather = data.frame(year = c(2025, 2050), wval = c(1, 0.9)),
#'   interpolation = list(wval = "back.inter.forw")
#' )
#' }
newWeather <- function(
    name = "",
    desc = "",
    unit = as.character(NA),
    units = data.frame(),
    geoframe = character(),
    region = character(),
    timeframe = character(),
    defVal = data.frame(),
    cluster = data.frame(),
    weather = data.frame(),
    interpolation = data.frame(),
    misc = list(),
    ...) {
  obj <- .data2slots(
    "weather",
    name,
    desc = desc,
    unit = unit,
    units = units,
    geoframe = geoframe,
    region = region,
    timeframe = timeframe,
    defVal = defVal,
    cluster = cluster,
    weather = weather,
    interpolation = interpolation,
    misc = misc,
    ...
    )
  .assert_year_or_wyear(obj)
  obj
}

#' @param object object of class weather
#'
#' @param ... slot-names with data to update (see `newWeather`)
#'
#' @rdname newWeather
#' @family update weather
#' @method update weather
#' @export
setMethod("update", "weather", function(object, ...) {
  obj <- .data2slots("weather", object, ...)
  .assert_year_or_wyear(obj)
  obj
})

# The rows of a weather object are told apart by the year the weather was
# observed in (`wyear`) or by the model year they apply to (`year`), not both.
#' @noRd
.assert_year_or_wyear <- function(w) {
  wt <- w@weather
  if (is.null(wt[["year"]]) || is.null(wt[["wyear"]]) ||
      all(is.na(wt[["year"]])) || all(is.na(wt[["wyear"]]))) {
    return(invisible(w))
  }
  stop('Weather "', w@name, '" has values in both `year` and `wyear`; use one. ',
       "`wyear` is the year the weather was observed in, chosen with ",
       "`interpolate_model(wyear = )`; `year` is the model year a row applies ",
       "to. For a trend on top of weather years, give the trend as a second ",
       "weather object with `year` and link the process to both: the factors ",
       "multiply.", call. = FALSE)
}



# ---------------------------------------------------------------------------
# (was R/weather_transform.R, merged 2026-09-20)
# ---------------------------------------------------------------------------

# ========================================================================== #
# Weather transforms: one data stream -> many derived series.
#
# A weather object may carry named functions in `@misc$transform`; a consumer
# link (technology/storage/supply `@weather` row) selects one by name in its
# `transform` column. At interpolation, each referenced (weather, transform)
# pair is materialized ONCE into an ordinary derived weather object named
# `<WEATHER>_<TRANSFORM>`, and the link is repointed to it -- the backends
# only ever see plain `pWeather` series, so all four templates are untouched.
#
# The transform contract is `function(weather, ...) -> numeric`: the first
# argument is the stream's `wval` series; `...` receives every non-structural
# column of the SAME link row as a named scalar (NA cells are not forwarded).
# Parameter columns are user-invented -- the weather link slots accept
# undeclared columns (see `.open_slots` in R/data2slots.R).
#
# One name = one series: rows that share a (weather, transform) pair must
# forward identical arguments; differing parameterizations need their own
# names. Functions resolve misc -> session registry -> built-ins, so a model
# whose transforms all live in `@misc` is self-contained when serialized.
# ========================================================================== #

.weather_transform_registry <- new.env(parent = emptyenv())

# Fallbacks when a name is absent from the object's misc and the registry.
# Deliberately assumption-free: anything resource-specific (a power curve, a
# COP curve) belongs to the modeller, in `@misc$transform`.
.builtin_weather_transforms <- list(
  identity = function(weather, ...) weather,
  scale = function(weather, wscale = 1, ...) weather * wscale
)

# Link-table columns that are NOT transform arguments: identifiers and the
# declared multiplier bounds of each class's weather slot.
.weather_link_structural <- list(
  technology = c("vintage", "cluster", "weather", "transform", "comm",
                 "wafc.lo", "wafc.up", "wafc.fx",
                 "waf.lo", "waf.up", "waf.fx",
                 "wafs.lo", "wafs.up", "wafs.fx",
                 "group", "wcinp2use", "wuse2cact", "wcact2cout",
                 "wcinp2ginp", "wginp2use"),
  storage = c("vintage", "cluster", "weather", "transform",
              "waf.lo", "waf.up", "waf.fx",
              "inp.waf.lo", "inp.waf.up", "inp.waf.fx",
              "out.waf.lo", "out.waf.up", "out.waf.fx",
              "inp.weff", "out.weff", "stg.weff"),
  supply = c("cluster", "weather", "transform",
             "wava.lo", "wava.up", "wava.fx"),
  import = c("cluster", "weather", "transform",
             "wimp.lo", "wimp.up", "wimp.fx"),
  export = c("cluster", "weather", "transform",
             "wexp.lo", "wexp.up", "wexp.fx"),
  demand = c("cluster", "weather", "transform", "wdem")
)

#' Register a weather transform for the session
#'
#' Adds a named transform to the session registry, the middle tier of the
#' lookup chain `weather@misc$transform` -> registry -> built-ins. Transforms
#' stored in a weather object's `misc$transform` list travel with the model
#' and take precedence; the registry serves interactive work and shared
#' helpers. Built-ins `identity` and `scale` (`weather * wscale`) are always
#' available.
#'
#' @param name single character, a valid object-name suffix (letters, digits,
#'   underscore, starting with a letter). The derived weather object is named
#'   `<WEATHER>_<name>`.
#' @param fun `function(weather, ...) -> numeric`: `weather` receives the
#'   stream's `wval` series; `...` receives the non-structural columns of the
#'   selecting link row as named scalars. Must return a numeric vector of the
#'   input's length.
#'
#' @return `fun`, invisibly.
#' @seealso [materialize_weather()]
#' @export
#'
#' @examples
#' register_weather_transform("power_v112",
#'   function(weather, wscale = 1, ...) {
#'     v <- data.frame(speed = c(0, 3, 7, 12, 25, 25.01),
#'                     af = c(0, 0, 0.4, 1, 1, 0))
#'     approx(v$speed, v$af, pmax(wscale * weather, 0),
#'            yleft = 0, yright = 0)$y
#'   })
register_weather_transform <- function(name, fun) {
  if (!check_name(name)) {
    stop("Transform name must be a valid object-name suffix ",
         "(letters, digits, underscore, starting with a letter): ", name)
  }
  if (!is.function(fun)) stop("`fun` must be a function")
  assign(name, fun, envir = .weather_transform_registry)
  invisible(fun)
}

# misc -> registry -> built-ins; loud miss.
.resolve_weather_transform <- function(wobj, tname) {
  tf <- wobj@misc$transform
  if (is.list(tf) && is.function(tf[[tname]])) return(tf[[tname]])
  if (exists(tname, envir = .weather_transform_registry, inherits = FALSE)) {
    return(get(tname, envir = .weather_transform_registry))
  }
  fun <- .builtin_weather_transforms[[tname]]
  if (is.function(fun)) return(fun)
  stop("Unknown weather transform \"", tname, "\" on weather object \"",
       wobj@name, "\". Store it in the object's misc$transform list, ",
       "register_weather_transform(\"", tname, "\", ...), or use a ",
       "built-in (", paste(names(.builtin_weather_transforms),
                           collapse = ", "), ").")
}

#' Materialize one weather transform
#'
#' Applies a named transform to a weather object and returns the DERIVED
#' weather object -- the same clone interpolation creates when a link selects
#' that transform. For inspection and reporting; the input object is not
#' modified.
#'
#' @param weather a `weather` object.
#' @param transform single character, the transform name; resolved
#'   `weather@misc$transform` -> session registry -> built-ins.
#' @param ... arguments forwarded to the transform function (what a link row's
#'   parameter columns would carry).
#'
#' @return a `weather` object named `<WEATHER>_<transform>` whose `wval` (and
#'   `defVal`) carry the transformed series; `misc$transform_source` records
#'   the provenance.
#' @seealso [register_weather_transform()]
#' @export
#'
#' @examples
#' w <- newWeather("W_SPEED", weather = data.frame(
#'   timeslice = c("s1", "s2"), wval = c(4, 12)))
#' w@misc$transform <- list(AF = function(weather, ...) pmin(weather / 10, 1))
#' materialize_weather(w, "AF")@weather
materialize_weather <- function(weather, transform, ...) {
  stopifnot(methods::is(weather, "weather"))
  .materialize_weather_clone(weather, transform, args = list(...))
}

.materialize_weather_clone <- function(wobj, tname, args) {
  if (!check_name(tname)) {
    stop("Weather transform name \"", tname, "\" on \"", wobj@name,
         "\" is not a valid object-name suffix (letters, digits, ",
         "underscore, starting with a letter).")
  }
  fun <- .resolve_weather_transform(wobj, tname)
  vals <- do.call(fun, c(list(wobj@weather$wval), args))
  if (!is.numeric(vals) || length(vals) != nrow(wobj@weather)) {
    stop("Weather transform \"", tname, "\" on \"", wobj@name, "\" must ",
         "return a numeric vector of the series length (",
         nrow(wobj@weather), "), got ", class(vals)[1], " of length ",
         length(vals), ".")
  }
  cl <- wobj
  # single-underscore join, the same convention as the _VIN / _CL variant
  # suffixes; collisions with declared names are checked by the caller
  cl@name <- paste0(wobj@name, "_", tname)
  cl@weather$wval <- as.numeric(vals)
  # The default fills absent slices, so it passes through the same lens.
  # It lives in the override table as `defVal$wval` since 0.92; an object
  # that declares none has nothing to transform.
  .dv <- wobj@defVal
  if (is.data.frame(.dv) && "wval" %in% names(.dv) && nrow(.dv)) {
    .v <- .dv$wval[1]
    if (!is.na(.v)) {
      cl@defVal$wval <- as.numeric(do.call(fun, c(list(.v), args)))[1]
    }
  }
  cl@misc$transform <- NULL
  cl@misc$transform_source <- list(weather = wobj@name, transform = tname,
                                   args = args)
  cl
}

# Harvest one process object's weather links: validate, register the pending
# (weather, transform, args) tuples in `state`, repoint the rows. Returns the
# modified object, or NULL when it declares no transform.
.harvest_weather_links <- function(el, state) {
  if (!methods::.hasSlot(el, "weather")) return(NULL)
  wt <- el@weather
  if (is.null(wt) || !nrow(wt) || !"transform" %in% names(wt)) return(NULL)
  act <- which(!is.na(wt$transform) & wt$transform != "")
  if (!length(act)) return(NULL)
  structural <- c(.weather_link_structural[[class(el)[1]]],
                  .weather_scaling_cols(class(el)[1]))
  for (i in act) {
    wname <- wt$weather[i]
    tname <- wt$transform[i]
    wobj <- state$wobjs[[wname]]
    if (is.null(wobj)) {
      stop(class(el)[1], " \"", el@name, "\" declares transform \"", tname,
           "\" on unknown weather object \"", wname, "\".")
    }
    args <- as.list(wt[i, setdiff(names(wt), structural), drop = FALSE])
    args <- args[!vapply(args, function(v) is.na(v), logical(1))]
    key <- paste0(wname, "_", tname)
    prior <- state$pending[[key]]
    if (is.null(prior)) {
      if (key %in% state$taken) {
        stop("Materialized weather name \"", key, "\" collides with a ",
             "declared object. Rename the transform or the object.")
      }
      state$pending[[key]] <- list(weather = wname, transform = tname,
                                   args = args)
    } else if (!identical(prior$args, args)) {
      stop("Weather transform \"", tname, "\" on \"", wname, "\" is used ",
           "with differing arguments across links. One name = one series: ",
           "give each parameterization its own transform name.")
    }
    wt$weather[i] <- key
    wt$transform[i] <- NA_character_
  }
  el@weather <- wt
  el
}

# The interpolation stage. Runs on the internal build copy of the model,
# after `expand_variants()` (each variant owns its link rows) and before
# `sets$weather` is collected, so the derived objects join the set like any
# declared weather. Non-destructive: the caller's model is untouched.
materialize_weather_transforms <- function(mod, verbose = isVerbose(2)) {
  state <- new.env(parent = emptyenv())
  state$wobjs <- list()
  state$pending <- list()

  state$taken <- character()
  collect <- function(r) {
    for (nm in names(r@data)) {
      el <- r@data[[nm]]
      if (methods::is(el, "repository")) {
        collect(el)
      } else {
        if (.hasSlot(el, "name")) state$taken <- c(state$taken, el@name)
        if (methods::is(el, "weather")) state$wobjs[[el@name]] <- el
      }
    }
  }
  for (r in mod@data) if (methods::is(r, "repository")) collect(r)

  rewrite <- function(r) {
    for (nm in names(r@data)) {
      el <- r@data[[nm]]
      if (methods::is(el, "repository")) {
        r@data[[nm]] <- rewrite(el)
      } else if (class(el)[1] %in% names(.weather_link_structural)) {
        res <- .harvest_weather_links(el, state)
        if (!is.null(res)) r@data[[nm]] <- res
      }
    }
    r
  }
  for (i in seq_along(mod@data)) {
    if (methods::is(mod@data[[i]], "repository")) {
      mod@data[[i]] <- rewrite(mod@data[[i]])
    }
  }

  if (!length(state$pending)) return(mod)
  clones <- .weather_transform_build_clones(state, verbose)
  do.call(add, c(list(mod), unname(clones)))
}

.weather_transform_build_clones <- function(state, verbose) {
  clones <- lapply(state$pending, function(p) {
    .materialize_weather_clone(state$wobjs[[p$weather]], p$transform, p$args)
  })
  if (verbose) {
    .say("Materialized ", length(clones), " weather transform(s): ",
            .brief_list(vapply(clones, slot, "", "name")))
  }
  clones
}

# Resource tiers. A `weather` object declaring `@cluster` holds one series per
# tier; each tier a process actually references is cloned into an ordinary
# weather object (`WWIN` tier `T3` -> `WWIN_CLT3`) and the link is repointed, so
# everything downstream -- `pWeather`, `mWeatherRegion(At)`, the four templates
# -- sees only plain single-series objects. Same shape as the transform pass
# above, and it runs just before it so the two compose: the cluster picks the
# series, a transform then derives from that.
#
# Readable post-expansion because `.variant_timeslice()` STAMPS each variant's
# cluster into its filtered link rows (R/variants.R) rather than blanking them,
# so `EWIN_CLT3@weather` arrives carrying `cluster = "T3"`.
materialize_weather_clusters <- function(mod, verbose = isVerbose(2),
                                         prefix = .variant_prefix_default()) {
  wobjs <- list()
  taken <- character()
  collect <- function(r) {
    for (nm in names(r@data)) {
      el <- r@data[[nm]]
      if (methods::is(el, "repository")) {
        collect(el)
      } else {
        if (.hasSlot(el, "name")) taken <<- c(taken, el@name)
        if (methods::is(el, "weather")) wobjs[[el@name]] <<- el
      }
    }
  }
  for (r in mod@data) if (methods::is(r, "repository")) collect(r)

  rosters <- lapply(wobjs, function(w) {
    dc <- .declared_clusters(w)
    if (is.null(dc)) {
      # No roster: the labels in `@weather` are not a declaration. Harvesting
      # them would make a misspelled tier a series nobody asked for.
      rows <- as.data.frame(w@weather)
      used <- if (nrow(rows) == 0L || !"cluster" %in% names(rows)) {
        character(0)
      } else {
        as.character(rows$cluster)
      }
      .assert_roster_declared(w, "cluster", used, list(weather = used))
      return(character(0))
    }
    # `unique()`: a REGION-SCOPED roster carries one row per (cluster, region),
    # so the declared labels repeat. Without it a tier would be cloned once per
    # region it exists in and the error messages would list it that many times.
    unique(as.character(dc$cluster))
  })
  if (!any(vapply(rosters, length, integer(1)) > 0L)) return(mod)

  # EVERY declared tier is materialized, not only the referenced ones: the
  # bundle itself is dropped below (it is not a series -- its rows would
  # collapse into duplicate (weather, region, year, timeslice) keys), so a tier
  # left unmaterialized would silently take its data with it.
  clustered <- names(rosters)[vapply(rosters, length, integer(1)) > 0L]
  pending <- list()                   # name -> list(weather, cluster)
  for (wn in clustered) {
    for (clu in rosters[[wn]]) {
      nm <- .variant_name(wn, NA, clu, prefix)
      if (nm %in% taken) {
        stop('Weather "', wn, '" cluster "', clu, '" would be materialized as "',
             nm, '", which the model already declares. Rename the cluster or ',
             'the existing object.', call. = FALSE)
      }
      pending[[nm]] <- list(weather = wn, cluster = clu)
    }
  }

  rewrite_el <- function(el) {
    if (!methods::.hasSlot(el, "weather")) return(NULL)
    wt <- as.data.frame(el@weather)
    if (nrow(wt) == 0L || !"weather" %in% names(wt)) return(NULL)
    clu <- if ("cluster" %in% names(wt)) as.character(wt$cluster) else
      rep(NA_character_, nrow(wt))
    changed <- FALSE
    for (i in seq_len(nrow(wt))) {
      wname <- wt$weather[i]
      if (is.na(wname) || !nzchar(wname)) next
      roster <- rosters[[wname]] %||% character(0)
      if (length(roster) == 0L) next            # unclustered: leave alone
      new <- .resolve_cluster_ref(wname, clu[i], roster, "weather",
                                  el@name, class(el)[1], prefix)
      if (identical(new, wname)) next
      wt$weather[i] <- new
      changed <- TRUE
    }
    if (!changed) return(NULL)
    el@weather <- wt
    el
  }

  # One walk: repoint the links, and drop the bundles they pointed at.
  rewrite <- function(r) {
    drop <- character()
    for (nm in names(r@data)) {
      el <- r@data[[nm]]
      if (methods::is(el, "repository")) {
        r@data[[nm]] <- rewrite(el)
      } else if (class(el)[1] %in% names(.weather_link_structural)) {
        res <- rewrite_el(el)
        if (!is.null(res)) r@data[[nm]] <- res
      } else if (methods::is(el, "weather") && el@name %in% clustered) {
        drop <- c(drop, nm)
      }
    }
    for (nm in drop) r@data[[nm]] <- NULL
    r
  }
  for (i in seq_along(mod@data)) {
    if (methods::is(mod@data[[i]], "repository")) {
      mod@data[[i]] <- rewrite(mod@data[[i]])
    }
  }

  if (!length(pending)) return(mod)
  clones <- lapply(names(pending), function(nm) {
    p <- pending[[nm]]
    .weather_cluster_clone(wobjs[[p$weather]], p$cluster, nm)
  })
  if (verbose) {
    .say("Materialized ", length(clones), " weather cluster(s): ",
            .brief_list(names(pending)))
  }
  do.call(add, c(list(mod), unname(clones)))
}

# Weather years. A weather table may hold one series per weather year, keyed by
# the integer column `wyear`; a row with no `wyear` belongs to every weather
# year. A build reads the weather years it is given: the rows of the others
# are dropped here, before the cluster and transform passes, and the column
# stays, to label the rows of `pWeather`. `wyear = NULL` reads an object
# holding a single weather year as it is, without the column, and refuses one
# holding several.
#' @noRd
select_weather_years <- function(mod, wyear = NULL, verbose = isVerbose(2)) {
  wyear <- .check_wyear(wyear)
  picked <- list()
  pick <- function(w) {
    .assert_year_or_wyear(w)
    wt <- as.data.frame(w@weather)
    if (!"wyear" %in% names(wt)) return(w)
    wy <- suppressWarnings(as.integer(wt$wyear))
    if (any(is.na(wy) & !is.na(wt$wyear))) {
      stop('Weather "', w@name, '": `wyear` must be a whole year.',
           call. = FALSE)
    }
    have <- sort(unique(wy[!is.na(wy)]))
    if (length(have) == 0L || is.null(wyear)) {
      # no weather year named: an object holding one is read as it is
      if (length(have) > 1L) {
        stop('Weather "', w@name, '" holds ', length(have),
             " weather years (", .brief_list(have), "); name the ones to ",
             "read with `interpolate_model(wyear = )`.", call. = FALSE)
      }
      if (length(have)) picked[[w@name]] <<- have
      wt <- wt[, setdiff(names(wt), "wyear"), drop = FALSE]
    } else {
      miss <- setdiff(wyear, have)
      if (length(miss)) {
        stop('Weather "', w@name, '" has no rows for weather year ',
             .brief_list(miss), " (it holds ", .brief_list(have), ").",
             call. = FALSE)
      }
      picked[[w@name]] <<- wyear
      wt <- wt[is.na(wy) | wy %in% wyear, , drop = FALSE]
      wt$wyear <- wy[is.na(wy) | wy %in% wyear]
    }
    rownames(wt) <- NULL
    w@weather <- wt
    w
  }
  rewrite <- function(r) {
    for (nm in names(r@data)) {
      el <- r@data[[nm]]
      if (methods::is(el, "repository")) {
        r@data[[nm]] <- rewrite(el)
      } else if (methods::is(el, "weather")) {
        r@data[[nm]] <- pick(el)
      }
    }
    r
  }
  for (i in seq_along(mod@data)) {
    if (methods::is(mod@data[[i]], "repository")) {
      mod@data[[i]] <- rewrite(mod@data[[i]])
    }
  }
  if (verbose && length(picked)) {
    .say("Weather year ", .brief_list(sort(unique(unlist(picked)))), ": ",
         length(picked), " weather object(s)")
  }
  mod
}

# `weatherYear =` and its short name `wyear =` are one argument: either may be
# given, and both only when they agree.
#' @noRd
.weather_year_arg <- function(weatherYear = NULL, wyear = NULL) {
  if (is.null(weatherYear)) return(wyear)
  if (!is.null(wyear) && !identical(weatherYear, wyear)) {
    stop("`weatherYear` and `wyear` disagree; `wyear` is the short name of ",
         "the same argument, pass one.", call. = FALSE)
  }
  weatherYear
}

# The weather-year table of a model, a configuration or a scenario: `year`,
# `wyear`, `weight`, as kept in the slot `weatherYear` of `config` and
# `settings`. An object saved before the slot was renamed carries `wyear`; one
# saved when the declaration was in `misc` is read from there.
#' @noRd
.wyear_tbl <- function(x) {
  if (methods::is(x, "scenario")) x <- x@settings
  else if (methods::is(x, "model")) x <- x@config
  d <- if (methods::.hasSlot(x, "weatherYear")) as.data.frame(x@weatherYear) else
    attr(x, "wyear", exact = TRUE)
  if (!is.null(d)) d <- as.data.frame(d)
  if (NROW(d)) return(d)
  old <- x@misc[["wyear"]]
  if (length(old)) {
    w <- x@misc[["wyear_weight"]]
    return(data.frame(
      year = NA_integer_, wyear = as.integer(old),
      weight = if (is.null(w)) NA_real_ else as.numeric(w[as.character(old)]),
      stringsAsFactors = FALSE))
  }
  data.frame(year = integer(), wyear = integer(), weight = numeric(),
             stringsAsFactors = FALSE)
}

# The weather years of a model, a configuration or a scenario.
#' @noRd
.wyear <- function(x) {
  sort(unique(as.integer(.wyear_tbl(x)$wyear)))
}

# `wyear` as declared on a model, brought to the table of the slot. Whole
# years; named values are weights, `c(`2019` = 1, `2020` = 3)`; a list gives
# milestones weather years of their own, `list(2019:2024, `2025` = 2025)`, held
# until the next year named where there is no unnamed element; a data frame with the columns `wyear` and optionally `year` and `weight` is
# the table itself.
#' @noRd
.wyear_declare <- function(wyear) {
  empty <- data.frame(year = integer(), wyear = integer(), weight = numeric(),
                      stringsAsFactors = FALSE)
  if (is.null(wyear) || length(wyear) == 0L) return(empty)
  if (is.data.frame(wyear)) {
    if (!"wyear" %in% names(wyear)) {
      stop("`wyear` as a table needs a column `wyear`.", call. = FALSE)
    }
    if (!nrow(wyear)) return(empty)
    d <- data.frame(
      year = if ("year" %in% names(wyear)) as.integer(wyear$year) else NA_integer_,
      wyear = .check_wyear(unique(wyear$wyear))[match(wyear$wyear, unique(wyear$wyear))],
      weight = if ("weight" %in% names(wyear)) as.numeric(wyear$weight) else NA_real_,
      stringsAsFactors = FALSE)
  } else if (is.list(wyear)) {
    nm <- names(wyear) %||% rep("", length(wyear))
    yr <- suppressWarnings(as.integer(nm))
    if (anyNA(yr[nzchar(nm)]) || anyDuplicated(nm[nzchar(nm)])) {
      stop("`wyear` as a list names milestones, each once, with their weather ",
           "years: list(2019:2024, `2025` = 2025).", call. = FALSE)
    }
    d <- do.call(rbind, lapply(seq_along(wyear), function(i) {
      w <- .check_wyear_set(wyear[[i]])
      ww <- attr(w, "weight")
      data.frame(year = if (nzchar(nm[i])) yr[i] else NA_integer_,
                 wyear = as.integer(w),
                 weight = if (is.null(ww)) NA_real_ else as.numeric(ww),
                 stringsAsFactors = FALSE)
    }))
  } else {
    w <- .check_wyear_set(wyear)
    ww <- attr(w, "weight")
    d <- data.frame(year = NA_integer_, wyear = as.integer(w),
                    weight = if (is.null(ww)) NA_real_ else as.numeric(ww),
                    stringsAsFactors = FALSE)
  }
  if (anyDuplicated(d[, c("year", "wyear")])) {
    stop("`wyear` names a weather year more than once for a milestone.",
         call. = FALSE)
  }
  if (any(!is.na(d$weight) & d$weight <= 0)) {
    stop("`wyear` weights are positive numbers.", call. = FALSE)
  }
  # weights are given for all the weather years of a milestone or for none
  k <- ifelse(is.na(d$year), "", as.character(d$year))
  part <- tapply(is.na(d$weight), k, function(z) any(z) && !all(z))
  if (any(part)) {
    stop("`wyear` gives weights to some weather years only.", call. = FALSE)
  }
  rownames(d) <- NULL
  d
}

# The two halves of a declaration: `default`, the weather years of the rows
# with no year, and `by`, those of the years named, with `by_weight` where
# weights are given.
#' @noRd
.wyear_parts <- function(tbl) {
  own <- tbl[!is.na(tbl$year), , drop = FALSE]
  def <- as.integer(tbl$wyear[is.na(tbl$year)])
  list(default = if (length(def)) def,
       by = split(as.integer(own$wyear), as.character(own$year)),
       by_weight = lapply(split(own, as.character(own$year)), function(z) {
         if (anyNA(z$weight)) NULL else stats::setNames(z$weight, z$wyear)
       }))
}

# For every milestone of a horizon, the position in `years` of the one that
# holds there, NA for none. A year belongs to the milestone whose period
# contains it; with `carry` it also holds in the later ones, up to the next.
#' @noRd
.wyear_at_milestones <- function(years, horizon, carry) {
  h <- as.data.frame(horizon@intervals)
  h <- h[order(h$mid), , drop = FALSE]
  if (!length(years)) return(rep(NA_integer_, nrow(h)))
  years <- as.integer(years)
  at <- vapply(years, function(y) {
    i <- which(h$end >= y)
    if (length(i) && (carry || h$start[i[1]] <= y)) i[1] else NA_integer_
  }, integer(1))
  if (anyNA(at)) {
    stop("`wyear` names ", .brief_list(years[is.na(at)]), ", which is not in ",
         "the model horizon (", h$start[1], "-", h$end[nrow(h)],
         ", milestones ", .brief_list(h$mid), ").", call. = FALSE)
  }
  inside <- years >= h$start[1]
  dup <- at[inside][duplicated(at[inside])]
  if (length(dup)) {
    d <- dup[1]
    stop("`wyear` names ", .brief_list(sort(years[inside & at == d])),
         " for one milestone, ", h$mid[d], " (", h$start[d], "-", h$end[d],
         "); give one of them.", call. = FALSE)
  }
  vapply(seq_len(nrow(h)), function(i) {
    j <- which(if (carry) at <= i else at == i)
    if (length(j)) j[which.max(years[j])] else NA_integer_
  }, integer(1))
}

# The declared weights of the weather years that hold for every milestone,
# named by weather year; NULL when none are given.
#' @noRd
.wyear_weights <- function(tbl) {
  d <- tbl[is.na(tbl$year) & !is.na(tbl$weight), , drop = FALSE]
  if (!NROW(d)) return(NULL)
  stats::setNames(as.numeric(d$weight), as.character(d$wyear))
}

# The weather years of each milestone of a scenario, as its `settings` hold
# them: `year`, `wyear` (the labels of the model's set), `weight`. A table
# that still has rows with no year is resolved over the milestones. NULL for a
# scenario operated in no named weather year.
#' @noRd
.scen_wyear_pairs <- function(scen) {
  d <- .wyear_tbl(scen)
  if (!nrow(d)) {
    old <- scen@misc[["milestone_wyear"]]
    return(if (is.data.frame(old)) old else NULL)
  }
  if (anyNA(d$year) || anyNA(d$weight)) {
    hz <- scen@settings@horizon
    return(.wyear_pairs(.build_wyear(NULL, d, hz), .lp_years(hz),
                        .wyear_weights(d)))
  }
  data.frame(year = as.integer(d$year), wyear = as.character(d$wyear),
             weight = as.numeric(d$weight), stringsAsFactors = FALSE)
}

# `wyear` as declared on a model: whole years, each once. Named, the names
# are the years and the values their weights, `c(`2019` = 1, `2020` = 3)`;
# the weights come back in the attribute `weight`.
#' @noRd
.check_wyear_set <- function(wyear) {
  if (is.null(wyear) || length(wyear) == 0L) return(integer())
  if (!is.null(names(wyear))) {
    w <- as.numeric(wyear)
    yr <- suppressWarnings(as.numeric(names(wyear)))
    if (anyNA(yr) || anyNA(w) || any(w <= 0)) {
      stop("`wyear` with weights is named by the weather years and holds ",
           "positive numbers, c(`2019` = 1, `2020` = 3).", call. = FALSE)
    }
    out <- .check_wyear_set(yr)
    attr(out, "weight") <- stats::setNames(w / sum(w), out)
    return(out)
  }
  if (!is.numeric(wyear) || anyNA(wyear) || any(wyear != round(wyear))) {
    stop("`wyear` declares weather years, whole numbers such as 2019:2025.",
         call. = FALSE)
  }
  if (anyDuplicated(wyear)) {
    stop("`wyear` names a weather year more than once: ",
         .brief_list(unique(wyear[duplicated(wyear)])), ".", call. = FALSE)
  }
  as.integer(wyear)
}

# The weather years a build reads: those given, else all the model declares
# (`tbl`). A year given must be one the model declares. A list assigns them by
# milestone: `list(2019:2024, `2025` = 2025)` operates the milestone 2025 in
# its own weather year and every other one in 2019 to 2024. With no unnamed
# element the others take what the model declares, and where that is nothing
# for all milestones, each year named holds until the next one. The result is
# the union over the milestones of the LP, with the assignment in the
# attributes `by` and `by_weight`; NULL when nothing is given or declared.
#' @noRd
.build_wyear <- function(wyear, tbl, horizon) {
  declared <- sort(unique(as.integer(tbl$wyear)))
  known <- function(w) {
    w <- .check_wyear(w)
    miss <- if (length(declared)) setdiff(w, declared)
    if (length(miss)) {
      stop("Weather year ", .brief_list(miss), " is not one the model declares (",
           .brief_list(declared), ").", call. = FALSE)
    }
    w
  }
  if (!is.null(wyear) && !is.list(wyear)) return(known(wyear))
  model <- .wyear_parts(tbl)
  given <- list(by = list())
  if (is.list(wyear)) {
    nm <- names(wyear) %||% rep("", length(wyear))
    given$by <- lapply(wyear[nzchar(nm)], .check_wyear)
    if (any(vapply(given$by, is.null, logical(1))) ||
        anyNA(suppressWarnings(as.integer(names(given$by)))) ||
        anyDuplicated(names(given$by))) {
      stop("`wyear` as a list names milestones, each once, with their weather ",
           "years: list(2019:2024, `2025` = 2025).", call. = FALSE)
    }
    def <- unlist(wyear[!nzchar(nm)], use.names = FALSE)
    if (length(def)) model <- list(default = known(unique(def)), by = list())
  }
  if (!length(given$by) && !length(model$by)) return(model$default)

  carry <- is.null(model$default)
  mids <- sort(as.integer(horizon@intervals$mid))
  own <- .wyear_at_milestones(names(given$by), horizon, carry)
  mod <- .wyear_at_milestones(names(model$by), horizon, carry)
  by <- byw <- list()
  none <- integer()
  for (i in which(mids %in% .lp_years(horizon))) {
    m <- as.character(mids[i])
    if (!is.na(own[i])) {
      by[[m]] <- given$by[[own[i]]]
    } else if (!is.na(mod[i])) {
      by[[m]] <- model$by[[mod[i]]]
      byw[[m]] <- model$by_weight[[mod[i]]]
    } else if (!carry) {
      by[[m]] <- model$default
    } else {
      none <- c(none, mids[i])
    }
  }
  if (length(none)) {
    first <- min(as.integer(c(names(given$by), names(model$by))))
    stop("`wyear` gives no weather years to ", .brief_list(none),
         ": the first year it names is ", first, ", and weather years are ",
         "carried forward only. Name ", none[1], " too, or give the weather ",
         "years of the others as an unnamed element: list(2019:2024, `", first,
         "` = 2025).", call. = FALSE)
  }
  out <- sort(unique(unlist(by, use.names = FALSE)))
  attr(out, "by") <- by
  attr(out, "by_weight") <- byw
  out
}

# "2025-2030: 2025; 2040-2050: 2019, 2020", the milestones operated in the same
# weather years together.
#' @noRd
.wyear_label <- function(by) {
  what <- vapply(by, function(w) paste(.draw_values(w), collapse = ", "),
                 character(1))
  run <- cumsum(c(TRUE, what[-1] != what[-length(what)]))
  paste(vapply(split(seq_along(by), run), function(i) {
    paste0(paste(unique(names(by)[range(i)]), collapse = "-"), ": ", what[i[1]])
  }, character(1)), collapse = "; ")
}

# The weather years of each milestone and their weights: `year`, `wyear`,
# `weight`. With no weather year named, every milestone has the one member
# "0" at weight 1.
#' @noRd
.wyear_pairs <- function(wyear, milestones, declared = NULL) {
  milestones <- as.integer(milestones)
  if (is.null(wyear)) {
    return(data.frame(year = milestones, wyear = "0", weight = 1,
                      stringsAsFactors = FALSE))
  }
  by <- attr(wyear, "by")
  byw <- attr(wyear, "by_weight")
  do.call(rbind, lapply(milestones, function(m) {
    yrs <- if (is.null(by)) as.integer(wyear) else by[[as.character(m)]]
    data.frame(year = m, wyear = as.character(yrs),
               weight = .build_wyear_weight(
                 yrs, byw[[as.character(m)]] %||% declared),
               stringsAsFactors = FALSE)
  }))
}

# The weights of the weather years of a build, summing to 1: the declared
# ones over the years read, equal ones without a declaration.
#' @noRd
.build_wyear_weight <- function(wyear, declared = NULL) {
  n <- max(length(wyear), 1L)
  if (is.null(wyear) || is.null(declared)) return(rep(1 / n, n))
  w <- as.numeric(declared[as.character(wyear)])
  if (anyNA(w)) return(rep(1 / n, n))
  w / sum(w)
}

# `wyear` as given to a build: NULL, or whole years, each once.
#' @noRd
.check_wyear <- function(wyear) {
  if (is.null(wyear)) return(NULL)
  if (!is.numeric(wyear) || length(wyear) == 0L || anyNA(wyear) ||
      any(wyear != round(wyear))) {
    stop("`wyear` names weather years, whole numbers such as 2019.",
         call. = FALSE)
  }
  if (anyDuplicated(wyear)) {
    stop("`wyear` names a weather year more than once: ",
         .brief_list(unique(wyear[duplicated(wyear)])), ".", call. = FALSE)
  }
  as.integer(wyear)
}

# One tier as an ordinary weather object. Rows with NO cluster are shared by
# every tier (`NA` = "every tier", as the slot documents), so a tier is its own
# rows plus the shared ones.
#' @noRd
.weather_cluster_clone <- function(w, cluster, name) {
  wt <- as.data.frame(w@weather)
  keep <- if ("cluster" %in% names(wt)) {
    cv <- as.character(wt$cluster)
    is.na(cv) | !nzchar(cv) | cv == cluster
  } else {
    rep(TRUE, nrow(wt))
  }
  wt <- wt[keep, setdiff(names(wt), "cluster"), drop = FALSE]
  rownames(wt) <- NULL
  if (nrow(wt) == 0L) {
    stop('Weather "', w@name, '" declares cluster "', cluster,
         '" but carries no rows for it.', call. = FALSE)
  }
  out <- w
  out@name <- name
  out@weather <- wt
  out@cluster <- .cluster_table(w)[0, , drop = FALSE]
  out@desc <- if (length(w@desc) && nzchar(w@desc[1]))
    paste0(w@desc[1], " [", cluster, "]") else w@desc
  out
}

# Guard used by aggregate_model_regions(): any process link naming a transform
# means the model carries streams meant for a nonlinear lens.
.assert_no_weather_transforms <- function(mod) {
  offender <- NULL
  scan <- function(r) {
    for (nm in names(r@data)) {
      el <- r@data[[nm]]
      if (methods::is(el, "repository")) {
        scan(el)
      } else if (class(el)[1] %in% names(.weather_link_structural) &&
                 methods::.hasSlot(el, "weather")) {
        wt <- el@weather
        if (!is.null(wt) && nrow(wt) && "transform" %in% names(wt) &&
            any(!is.na(wt$transform) & wt$transform != "")) {
          offender <<- c(offender, el@name)
        }
      }
    }
  }
  for (r in mod@data) if (methods::is(r, "repository")) scan(r)
  if (!is.null(offender)) {
    stop("The model declares weather transforms (",
         paste(unique(offender), collapse = ", "), "): a regional mean of ",
         "the stream does not commute with a nonlinear transform. ",
         "Interpolate/materialize the transforms first, or aggregate the ",
         "derived model.", call. = FALSE)
  }
  invisible(TRUE)
}

# weather bounds ############################################################

# A weather factor is a multiplier INSIDE its family's bound equation, e.g.
#   af.lo * cap2act * vTechCap * share * prod(waf.lo * weather) <= vTechAct
# so it constrains nothing on its own: it scales whatever bound stands on that
# side. A weather factor with no bound under it on the same side therefore
# does nothing, or something other than it reads as. What exactly depends on
# the family's defaults and on whether `.weather_bound_default()` fills the
# missing side:
#
#   pTechAf        (0, 1)    lo filled   -> fx reads as fixed, holds only
#                                           because the up default is 1
#   pTechAfs       (0, Inf)  none        -> no bound on either side
#   pTechAfc       (0, Inf)  lo and up   -> fixed
#   pStorageAf     (0, 1)    lo filled   -> same reliance on the up default
#   pSupAva        (0, Inf)  lo filled   -> a floor with no cap
#   pImportRow     (0, Inf)  none        -> no bound on either side
#   pExportRow     (0, Inf)  none        -> no bound on either side
#   pTradeIrAf     (0, 1)    lo and up   -> fixed
#
# The bound is required explicitly on every side the weather factor touches:
# an error at interpolation, a warning when the process is built.

# weather column stem -> the bound that must accompany it, by class.
#   wcol  the stem in @weather, without the `.lo`/`.up`/`.fx` suffix
#   slot  the slot holding the bound
#   bcol  the stem that must be set there
.WEATHER_BOUND_PAIRS <- list(
  technology = list(
    c(wcol = "waf",      slot = "af",      bcol = "af"),
    c(wcol = "wafs",     slot = "afs",     bcol = "afs"),
    c(wcol = "wafc",     slot = "ceff",    bcol = "afc")
  ),
  storage = list(
    c(wcol = "stg.waf",  slot = "af",      bcol = "stg.af"),
    c(wcol = "inp.waf",  slot = "af",      bcol = "inp.af"),
    c(wcol = "out.waf",  slot = "af",      bcol = "out.af")
  ),
  supply = list(
    c(wcol = "wava",     slot = "supply",  bcol = "ava")
  ),
  import = list(
    c(wcol = "wimp",     slot = "import",  bcol = "imp")
  ),
  export = list(
    c(wcol = "wexp",     slot = "export",  bcol = "exp")
  ),
  trade = list(
    c(wcol = "waf",      slot = "trade",   bcol = "af")
  )
)

# The sides a stem is set on, as a subset of c("lo", "up"). `.fx` is both, so
# `af.fx` covers a `waf.lo` and `af.lo` + `af.up` together cover a `waf.fx`.
# A column absent from a deserialised object counts as unset.
.bound_sides_set <- function(obj, slot_name, stem) {
  if (!methods::.hasSlot(obj, slot_name)) return(character())
  d <- methods::slot(obj, slot_name)
  if (!is.data.frame(d) || !nrow(d)) return(character())
  set <- function(sfx) {
    cn <- paste0(stem, ".", sfx)
    cn %in% colnames(d) && any(!is.na(d[[cn]]))
  }
  unique(c(if (set("lo") || set("fx")) "lo",
           if (set("up") || set("fx")) "up"))
}

# The sides this object sets on the weather side and leaves unset on the bound
# side. Returns a data.frame(process, class, wcol, slot, bcol, side), empty
# when the object is in order.
.weather_unbounded_sides <- function(obj) {
  cls <- class(obj)[1]
  pairs <- .WEATHER_BOUND_PAIRS[[cls]]
  empty <- data.frame(process = character(), class = character(),
                      wcol = character(), slot = character(),
                      bcol = character(), side = character(),
                      stringsAsFactors = FALSE)
  if (is.null(pairs) || !methods::.hasSlot(obj, "weather")) return(empty)
  nm <- if (methods::.hasSlot(obj, "name")) obj@name else NA_character_
  out <- lapply(pairs, function(p) {
    want <- .bound_sides_set(obj, "weather", p[["wcol"]])
    if (!length(want)) return(NULL)
    miss <- setdiff(want, .bound_sides_set(obj, p[["slot"]], p[["bcol"]]))
    if (!length(miss)) return(NULL)
    data.frame(process = nm, class = cls, wcol = p[["wcol"]],
               slot = p[["slot"]], bcol = p[["bcol"]], side = miss,
               stringsAsFactors = FALSE)
  })
  out <- Filter(Negate(is.null), out)
  if (!length(out)) return(empty)
  do.call(rbind, out)
}

# One line per (process, weather column), listing the sides left unbounded, so
# a `.fx` missing both does not print twice.
.weather_bound_lines <- function(bad) {
  k <- paste(bad$process, bad$wcol, bad$slot, bad$bcol, sep = "\r")
  vapply(split(seq_len(nrow(bad)), factor(k, levels = unique(k))), function(i) {
    sd <- bad$side[i]
    sprintf("%s@weather$%s needs %s", bad$process[i[1]], bad$wcol[i[1]],
            paste0(bad$bcol[i[1]], ".", sd, collapse = " and "))
  }, character(1), USE.NAMES = FALSE)
}

# Warning at construction: `.data2slots()` runs it for every class, so it
# covers `new*()` and `update()` alike. A warning rather than an error, because
# the bound may arrive in a later `update()`.
.warn_weather_unbounded <- function(obj) {
  bad <- .weather_unbounded_sides(obj)
  if (!nrow(bad)) return(invisible(obj))
  warning(
    "A weather factor with no bound under it:\n   ",
    paste(.weather_bound_lines(bad), collapse = "\n   "),
    "\nThe weather factor multiplies the bound, so on its own it constrains ",
    "nothing. Declare ",
    paste(unique(paste0(bad$bcol, ".", bad$side)), collapse = " / "),
    " as well (`.fx` covers both sides). Interpolation refuses this.",
    call. = FALSE
  )
  invisible(obj)
}

# Error at interpolation. Read off the objects, so it does not depend on which
# weather maps have been built.
.assert_weather_bounded <- function(scen) {
  res <- apply_to_scenario_data(
    scen = scen, classes = names(.WEATHER_BOUND_PAIRS), as_list = TRUE,
    func = function(x) {
      b <- .weather_unbounded_sides(x)
      if (!nrow(b)) return(NULL)
      o <- list(); o[[x@name]] <- b
      o
    })
  bad <- dplyr::bind_rows(res)
  if (is.null(bad) || !nrow(bad)) return(invisible(NULL))
  det <- .weather_bound_lines(bad)
  stop("Weather factor(s) with no bound on the same side: ", length(det),
       " declaration(s).\n   ",
       paste(utils::head(det, 10), collapse = "\n   "),
       if (length(det) > 10)
         sprintf("\n   ... and %d more", length(det) - 10) else "",
       "\nA weather factor multiplies its family's bound, so a weather bound ",
       "alone constrains nothing: depending on the family it leaves the ",
       "process unbounded, bounded on one side only, or bounded by accident ",
       "of a default. Declare the matching bound; `.fx` covers both sides.",
       call. = FALSE)
}

# ========================================================================== #
# Gaps in a weather series.
#
# The model code reads `pWeather` at a process's region (or the ancestor
# `mWeatherRegionAt` names) and at a timeslice or its ancestors; a cell with no
# row reads as 0. The same rule holds for every class: each cell a process
# reads must have a value, 0 included, unless the series declares the value of
# its gaps in `@defVal`.
# ========================================================================== #

# The classes that read weather.
#' @noRd
.WEATHER_READERS <- c("technology", "storage", "trade", "supply", "demand",
                      "import", "export")

# The value a weather series declares for its gaps: its own `@defVal$wval`,
# else `config@defVal$pWeather`; NULL when neither is given.
#' @noRd
.weather_gap_value <- function(obj, scen = NULL) {
  ov <- .object_overrides(obj)
  v <- ov$defVal[ov$key == "wval" & !is.na(ov$defVal)]
  if (length(v)) return(as.numeric(v[length(v)]))
  if (is.null(scen)) return(NULL)
  tab <- tryCatch(scen@settings@defVal, error = function(e) NULL)
  if (!is.data.frame(tab) || !nrow(tab) || !"pWeather" %in% names(tab)) return(NULL)
  v <- as.numeric(tab$pWeather[1])
  if (is.na(v)) NULL else v
}

# (timeslice, parent) pairs, each timeslice with itself and its ancestors.
#' @noRd
.weather_slice_ancestry <- function(scen) {
  pc <- .gds(scen, "mTimesliceParentChildE")
  if (is.null(pc) || !nrow(pc)) {
    s <- unique(as.character(unlist(scen@settings@calendar@timeframes, use.names = FALSE)))
    return(data.frame(timeslice = s, parent = s, stringsAsFactors = FALSE))
  }
  data.frame(timeslice = as.character(pc$timeslicep), parent = as.character(pc$timeslice),
             stringsAsFactors = FALSE)
}

# The timeslices of `x` with no value in `have` at them or above them.
#' @noRd
.weather_slice_gaps <- function(x, have, anc) {
  x <- x[!x %in% have]
  if (!length(x) || !length(have)) return(x)
  setdiff(x, anc$timeslice[anc$timeslice %in% x & anc$parent %in% have])
}

# The timeslices a declared `defVal` fills: those of the series' own timeframe
# with no value at them, above them or below them.
#' @noRd
.weather_slice_fill <- function(own, have, anc) {
  gap <- .weather_slice_gaps(own, have, anc)
  if (!length(gap) || !length(have)) return(gap)
  setdiff(gap, anc$parent[anc$parent %in% gap & anc$timeslice %in% have])
}

# The timeslices a series gives at one region and weather year, per
# (region, wyear): list(region, wyear, have), `have` = NA for "all of them".
#' @noRd
.weather_series_cells <- function(obj, regions, wyears) {
  w <- as.data.frame(obj@weather)
  n <- nrow(w)
  chr <- function(k) if (k %in% names(w)) as.character(w[[k]]) else rep(NA_character_, n)
  rg <- chr("region"); wy <- chr("wyear"); ts <- chr("timeslice")
  if (!length(wyears)) wyears <- NA_character_
  by_rg <- split(seq_len(n), factor(rg, levels = regions))
  any_rg <- which(is.na(rg))
  one_wy <- all(is.na(wy))
  out <- list()
  for (r in regions) {
    i <- c(by_rg[[r]], any_rg)
    for (y in wyears) {
      k <- if (one_wy || is.na(y)) i else i[is.na(wy[i]) | wy[i] == y]
      s <- unique(ts[k])
      out[[length(out) + 1L]] <- list(region = r, wyear = y,
                                      have = if (anyNA(s)) NA_character_ else s)
      if (one_wy) {
        for (y2 in setdiff(wyears, y)) {
          out[[length(out) + 1L]] <- list(region = r, wyear = y2, have = out[[length(out)]]$have)
        }
        break
      }
    }
  }
  out
}

# The rows `defVal` adds to a series: (wyear, region, timeslice), at the
# regions the series serves. NULL when nothing is declared or nothing is missing.
#' @noRd
.weather_fill_rows <- function(scen, obj, regions) {
  v <- .weather_gap_value(obj, scen)
  if (is.null(v) || !length(regions)) return(NULL)
  own <- as.character(scen@settings@calendar@timeframes[[obj@timeframe[1]]])
  if (!length(own)) return(NULL)
  anc <- .weather_slice_ancestry(scen)
  rows <- lapply(.weather_series_cells(obj, regions, as.character(scen@modInp@sets$wyear)),
                 function(g) {
    if (length(g$have) == 1L && is.na(g$have)) return(NULL)
    s <- .weather_slice_fill(own, g$have, anc)
    if (!length(s)) return(NULL)
    data.frame(wyear = g$wyear, region = g$region, timeslice = s, value = v,
               stringsAsFactors = FALSE)
  })
  rows <- Filter(Negate(is.null), rows)
  if (length(rows)) as.data.frame(data.table::rbindlist(rows)) else NULL
}

# Regions a process reads its weather at: its own, and for a trade the source
# of each route (of the route the link names).
#' @noRd
.weather_read_regions <- function(x, process_region, known, src = NA_character_) {
  if (!methods::is(x, "trade")) return(as.character(process_region[[x@name]]))
  r <- if (!is.na(src)) src else unique(as.character(x@routes$src))
  intersect(r, known)
}

# A trade's weather links with explicit routes: an empty `src` or `dst` holds
# for every route that matches the other. Of two links that give a column of
# `cols` for one weather and route, the more specific one is kept.
#' @noRd
.weather_link_routes <- function(w, routes, cols) {
  if (!nrow(w)) return(w)
  for (k in c("src", "dst")) if (!k %in% names(w)) w[[k]] <- NA_character_
  if (!anyNA(w$src) && !anyNA(w$dst)) return(w)
  rt <- unique(as.data.frame(routes)[, c("src", "dst")])
  rt <- rt[!is.na(rt$src) & !is.na(rt$dst), , drop = FALSE]
  if (!nrow(rt)) return(w)
  cols <- intersect(c(cols, paste0(cols, c(".lo", ".up", ".fx"))), names(w))
  open <- is.na(w$src) + is.na(w$dst)
  out <- lapply(order(open), function(i) {
    r <- if (open[i] == 0) w[i, c("src", "dst")] else
      rt[(is.na(w$src[i]) | rt$src == w$src[i]) & (is.na(w$dst[i]) | rt$dst == w$dst[i]), ]
    d <- w[rep(i, nrow(r)), , drop = FALSE]
    d$src <- as.character(r$src)
    d$dst <- as.character(r$dst)
    d$.open <- rep(open[i], nrow(r))
    d
  })
  out <- do.call(rbind, out)
  key <- paste(out$weather, out$src, out$dst, sep = "\r")
  for (k in cols) {
    set <- which(!is.na(out[[k]]))
    best <- tapply(out$.open[set], key[set], min)
    out[[k]][set[out$.open[set] > best[key[set]]]] <- NA
  }
  out$.open <- NULL
  rownames(out) <- NULL
  out
}

# Every (process, link column, weather, region) read of the scenario and the
# timeslices it is read at: `reads$frame` names an element of `slices`.
#   waf, *.waf, wava, efficiencies    the process's timeframe
#   wafc, wdem, wimp, wexp            the commodity's timeframe
#   wafs, a scaled parameter          the timeslices of the parameter's rows
#' @noRd
.weather_reads <- function(scen) {
  specs <- .weather_scaling_specs()
  preg <- scen@modInp@sets$process_region
  known <- .known_regions(scen)
  pf <- .process_timeframe_df(scen)
  pf <- if (is.null(pf)) character() else stats::setNames(as.character(pf$timeframe), pf$process)
  cr <- .comm_timeslice_rule(scen)
  cf <- if (is.null(cr)) character() else
    stats::setNames(as.character(cr$tables$comm_frame$timeframe), cr$tables$comm_frame$comm)
  slices <- list()
  store <- new.env(parent = emptyenv())
  # rows of parameter `pn` of one process
  prows <- function(pn, id, name) {
    if (is.null(store[[pn]])) {
      d <- .gds(scen, pn)
      d <- if (is.null(d) || !nrow(d)) list() else {
        d <- as.data.frame(d)
        split(d, as.character(d[[id]]))
      }
      store[[pn]] <- list(d)
    }
    store[[pn]][[1]][[name]]
  }
  keys <- c("weather", "transform", "vintage", "cluster", "comm", "acomm", "group",
            "region", "src", "dst", "year", "timeslice")
  res <- apply_to_scenario_data(
    scen = scen, classes = .WEATHER_READERS, as_list = TRUE,
    func = function(x) {
      w <- as.data.frame(x@weather)
      if (!nrow(w)) return(NULL)
      cls <- class(x)[1]
      sp <- specs[specs$class == cls, , drop = FALSE]
      cols <- setdiff(union(names(methods::new(cls)@weather), sp$wcol), keys)
      cols <- cols[cols %in% names(w)]
      out <- list()
      add <- function(col, weather, region, frame) {
        if (!length(region) || is.na(frame)) return(invisible())
        out[[length(out) + 1L]] <<- data.frame(
          process = x@name, class = cls, col = col, weather = weather,
          region = region, frame = frame, stringsAsFactors = FALSE)
      }
      for (col in cols) {
        stem <- sub("\\.(lo|up|fx)$", "", col)
        side <- if (identical(stem, col)) NA_character_ else sub("^.*\\.", "", col)
        tab <- if (stem == "wafs") {
          if (cls == "trade") list(param = "pTradeIrAfs", id = "trade", by = "src,dst", region = "src") else
            list(param = "pTechAfs", id = "tech", by = "", region = "region")
        } else if (col %in% sp$wcol) {
          as.list(sp[match(col, sp$wcol), c("param", "id", "by", "region")])
        }
        for (i in which(!is.na(w[[col]]) & !is.na(w$weather))) {
          wn <- as.character(w$weather[i])
          rg <- .weather_read_regions(x, preg, known,
                                      if ("src" %in% names(w)) as.character(w$src[i]) else NA_character_)
          own <- unname(pf[x@name])
          if (is.null(tab)) {
            cm <- if (stem == "wafc") as.character(w$comm[i]) else
              if (stem %in% c("wdem", "wimp", "wexp")) as.character(x@commodity)[1] else NA_character_
            add(col, wn, rg, if (is.na(cm)) own else unname(cf[cm]))
            next
          }
          d <- prows(tab$param, tab$id, x@name)
          if (is.null(d) || !nrow(d)) next
          for (b in strsplit(tab$by, ",")[[1]]) {
            if (!nzchar(b) || !b %in% names(w) || is.na(w[[b]][i])) next
            d <- d[is.na(d[[b]]) | as.character(d[[b]]) == as.character(w[[b]][i]), , drop = FALSE]
          }
          if (stem == "wafs") {
            no_bound <- (d$type == "lo" & d$value %in% 0) | (d$type == "up" & d$value %in% Inf)
            d <- d[!no_bound & (side == "fx" | as.character(d$type) == side), , drop = FALSE]
          }
          dr <- as.character(d[[tab$region]])
          for (r in rg) {
            s <- unique(as.character(d$timeslice[is.na(dr) | dr == r]))
            if (!length(s)) next
            if (anyNA(s)) { add(col, wn, r, own); s <- s[!is.na(s)] }
            if (!length(s)) next
            f <- paste(tab$param, x@name, col, i, r, sep = "\r")
            slices[[f]] <<- s
            add(col, wn, r, f)
          }
        }
      }
      if (!length(out)) return(NULL)
      stats::setNames(list(do.call(rbind, out)), x@name)
    })
  reads <- dplyr::distinct(dplyr::bind_rows(res))
  if (is.null(reads) || !nrow(reads)) return(NULL)
  tf <- setdiff(unique(reads$frame), names(slices))
  if (length(tf)) {
    fs <- .timeframe_timeslice_df(scen, tf)
    slices <- c(slices, lapply(split(as.character(fs$timeslice), fs$timeframe), unique))
  }
  list(reads = reads, slices = slices)
}

# Stop when the interpolation rule of a weather series leaves a milestone
# without a value: `forw` alone before the first year given, `back.forw`
# between two of them. A cell with a row naming no year has one everywhere.
#' @noRd
.assert_weather_milestones <- function(scen) {
  p <- scen@modInp@parameters$pWeather
  ov <- p@misc$override
  ov <- ov[!is.na(ov$rule), , drop = FALSE]
  base <- .interp_rule_at(p@interpolation, NULL)
  fills <- function(rule) {
    tok <- strsplit(rule, ".", fixed = TRUE)[[1]]
    c("back" %in% tok, any(c("inter", "prev", "next") %in% tok), "forw" %in% tok)
  }
  if (all(vapply(c(base, ov$rule), function(r) all(fills(r)), logical(1)))) {
    return(invisible(NULL))
  }
  raw <- get_data_slot(p)
  if (!NROW(raw)) return(invisible(NULL))
  raw <- as.data.frame(raw)
  rule <- ov$rule[match(as.character(raw$weather), ov$member)]
  rule[is.na(rule)] <- base
  part <- !vapply(stats::setNames(nm = unique(rule)),
                  function(r) all(fills(r)), logical(1))
  raw <- raw[part[rule], , drop = FALSE]
  if (!nrow(raw)) return(invisible(NULL))
  raw <- .expand_partial_wildcards(scen, raw, p@dimSets, pname = "pWeather")
  mids <- as.integer(scen@modInp@sets$year)
  d <- data.table::as.data.table(raw)
  given <- d[, list(years = if (anyNA(year)) NA_character_ else
                      paste(sort(unique(as.integer(year))), collapse = " ")),
             by = c("weather", "wyear", "region", "timeslice")]
  given <- as.data.frame(given[!is.na(given$years), ])
  u <- unique(given[, c("weather", "years")])
  for (i in seq_len(nrow(u))) {
    w <- as.character(u$weather[i])
    r <- ov$rule[match(w, ov$member)]
    if (is.na(r)) r <- base
    f <- fills(r)
    y <- as.integer(strsplit(u$years[i], " ", fixed = TRUE)[[1]])
    gap <- mids[!mids %in% y &
                  ((mids < min(y) & !f[1]) | (mids > max(y) & !f[3]) |
                     (mids > min(y) & mids < max(y) & !f[2]))]
    if (!length(gap)) next
    k <- given[given$weather == w & given$years == u$years[i], ][1, ]
    at <- c(region = as.character(k$region), timeslice = as.character(k$timeslice))
    at <- at[!is.na(at)]
    stop('Weather "', w, '" has no value for ', .brief_list(gap),
         if (length(at)) paste0(" (", paste(names(at), at, collapse = ", "), ")"),
         ": it gives ", .brief_list(y),
         ' and its interpolation rule "', r, '" does not fill the rest. Add ',
         "the rows, or set a rule that does: ",
         '`interpolation = list(wval = "back.prev.forw")`.', call. = FALSE)
  }
  invisible(NULL)
}

# Stop when a weather series has no value where a process reads it. Run in
# interpolate_model() once the parameters are complete and before any map reads
# them. The timeslices of a series are those of its object: `pWeather` drops
# zero values, so its rows cannot tell a gap from a 0.
#' @noRd
.assert_weather_complete <- function(scen) {
  rd <- .weather_reads(scen)
  at <- .read_map(scen, "mWeatherRegionAt")
  if (is.null(rd) || is.null(at) || !nrow(at)) return(invisible(NULL))
  at <- dplyr::distinct(data.frame(weather = as.character(at$weather), region = as.character(at$region),
                                   regionp = as.character(at$regionp), stringsAsFactors = FALSE))
  reads <- dplyr::inner_join(rd$reads, at, by = c("weather", "region"))
  if (!nrow(reads)) return(invisible(NULL))
  anc <- .weather_slice_ancestry(scen)
  wyears <- as.character(scen@modInp@sets$wyear)
  divides <- vapply(.WEFF_MAPS, function(d) if (isTRUE(d$div)) d$col else NA_character_, character(1))
  by_w <- split(reads, reads$weather)
  bad <- dplyr::bind_rows(apply_to_scenario_data(
    scen = scen, classes = "weather", as_list = TRUE,
    func = function(x) {
      nd <- by_w[[x@name]]
      if (is.null(nd)) return(NULL)
      v <- .weather_gap_value(x, scen)
      own <- as.character(scen@settings@calendar@timeframes[[x@timeframe[1]]])
      out <- list()
      done <- character()
      for (g in .weather_series_cells(x, unique(nd$regionp), wyears)) {
        if (length(g$have) == 1L && is.na(g$have)) next
        fill <- if (is.null(v)) character() else .weather_slice_fill(own, g$have, anc)
        have <- c(g$have, fill)
        here <- nd[nd$regionp == g$region, , drop = FALSE]
        for (f in unique(here$frame)) {
          key <- paste(g$region, f)
          if (key %in% done) next
          need <- rd$slices[[f]]
          gap <- .weather_slice_gaps(need, have, anc)
          k <- here[here$frame == f, , drop = FALSE]
          why <- "gap"
          if (!length(gap)) {
            # a declared 0 under an efficiency that divides
            k <- k[k$col %in% divides, , drop = FALSE]
            if (!length(fill) || !v %in% 0 || !nrow(k)) next
            gap <- .weather_slice_gaps(need, g$have, anc)
            if (!length(gap)) next
            why <- "zero"
          } else if (any(anc$parent %in% gap & anc$timeslice %in% have & anc$timeslice != anc$parent)) {
            why <- "finer"
          }
          done <- c(done, key)
          out[[length(out) + 1L]] <- data.frame(
            k[, c("process", "class", "col", "weather", "region")], why = why,
            wyear = if (length(wyears) > 1L) g$wyear else NA_character_,
            n = length(gap), of = length(need),
            slices = paste(c(utils::head(gap, 3), if (length(gap) > 3) "..."), collapse = ", "),
            stringsAsFactors = FALSE)
        }
      }
      if (!length(out)) return(NULL)
      stats::setNames(list(do.call(rbind, out)), x@name)
    }))
  if (is.null(bad) || !nrow(bad)) return(invisible(NULL))
  why <- intersect(c("zero", "finer", "gap"), bad$why)[1]
  bad <- bad[bad$why == why, , drop = FALSE]
  det <- sprintf("%s '%s', %s in %s%s: weather '%s', %d of %d timeslices (%s)",
                 bad$class, bad$process, bad$col, bad$region,
                 ifelse(is.na(bad$wyear), "", paste0(", weather year ", bad$wyear)),
                 bad$weather, bad$n, bad$of, bad$slices)
  stop(switch(why,
         zero = paste0("A weather series has a 0 value (its `defVal`) where the efficiency it ",
                       "multiplies divides:"),
         "A weather series has no value at the timeslices where a process reads it:"),
       "\n   ", paste(utils::head(det, 5), collapse = "\n   "),
       if (length(det) > 5) paste0("\n   ... and ", length(det) - 5, " more"), "\n",
       switch(why,
         zero = "Give the missing rows, or a positive `defVal`.",
         finer = paste0("The series is finer than what it multiplies. Give the weather that ",
                        "timeframe or a coarser one."),
         gap = paste0("Add the missing rows (0 is a valid value), or declare the value of the ",
                      "gaps: `defVal = 0` in `newWeather()`.")),
       call. = FALSE)
}
