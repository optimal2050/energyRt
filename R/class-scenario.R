#' An S4 class to represent scenario, an interpolated and/or solved model.
#' @name class-scenario
#' @aliases scenario
#'
#' @slot name `r get_slot_doc("scenario", "name")`
#' @slot desc `r get_slot_doc("scenario", "desc")`
#' @slot model `r get_slot_doc("scenario", "model")`
#' @slot settings `r get_slot_doc("scenario", "settings")`
#' @slot modInp `r get_slot_doc("scenario", "modInp")`
#' @slot modOut `r get_slot_doc("scenario", "modOut")`
#' @slot status `r get_slot_doc("scenario", "status")`
#' @slot inMemory `r get_slot_doc("scenario", "inMemory")`
#' @slot path `r get_slot_doc("scenario", "path")`
#' @slot misc `r get_slot_doc("scenario", "misc")`
#'
#' @include class-modOut.R class-settings.R
#' @family class scenario
#'
#' @seealso `interpolate()`, `solve()`, `add_to_registry()`, `summary()`, `newScenario()`
#'
#' @export
setClass("scenario",
  representation(
    name = "character",
    desc = "character",
    model = "model",
    # subset = list(),
    settings = "settings",
    modInp = "modInp",
    modOut = "modOut",
    # source = "list", # Model/scenario source code
    status = "list",
    inMemory = "logical", # reserved
    path = "character", # reserved
    misc = "list"
  ),
  prototype(
    # `character()`, not NULL: the slots are typed `character`, so NULL made
    # every scenario fail `validObject()` on sight
    name = character(),
    desc = character(),
    model = NULL,
    # subset = list(),
    settings = NULL,
    modInp = NULL,
    modOut = NULL,
    # source = list(), # Model source
    # solver = list(),
    status = list(
      interpolated = FALSE,
      script = FALSE,
      optimal = FALSE
    ),
    inMemory = TRUE,
    path = character(),
    misc = list()
  ),
  S3methods = FALSE
)

setMethod("initialize", "scenario", function(.Object, ...) {
  .refuse_initialize_dots("scenario", "newScenario", ...)
  .Object
})

#' Generate a new scenario object
#'
#' @param name `r get_slot_doc("scenario", "name")`
#' @param path `r get_slot_doc("scenario", "path")`
#' @param model the `model` object the scenario is built from; `NULL` leaves
#'   it unset, to be assigned later.
#' @param ... any model objects or settings to be assigned to the scenario.
#' @param env_name,registry,replace deprecated and ignored — the in-memory
#'   registry has been replaced by the persisted project registry (see
#'   [load_registry()]); scenarios are registered on [save_scenario()].
#'
#' @return A new scenario object.
#' @export
#'
#' @examples
#' # It is suggested to use `interpolate(model)` or `solve(model)` to create a new scenario.
newScenario <- function(
    name,
    model = NULL,
    path = fp(get_scenarios_path(), name),
    ...,
    env_name = NULL,
    registry = NULL,
    replace = NULL
) {
  if (!is.null(env_name) || !is.null(registry) || !is.null(replace)) {
    .say("newScenario(): the `env_name`, `registry`, and `replace` ",
            "arguments are deprecated and ignored; scenarios are registered ",
            "in the project registry on save_scenario().")
  }
  # The name becomes a solver symbol and a directory name, so it is validated
  # here as every other object's is.
  .assert_object_name(name, what = "scenario")

  scen <- new("scenario")
  scen@name <- name
  # A scenario returned by this constructor is VALID: the typed slots carry
  # empty objects of their declared classes rather than NULL. `modInp` and
  # `modOut` are built here instead of in the prototype because an empty one
  # costs 270 ms and 88 ms respectively.
  scen@desc <- character()
  scen@model <- new("model")
  scen@settings <- new("settings")
  scen@modInp <- new("modInp")
  scen@modOut <- new("modOut")
  if (!is.null(path)) {
    scen@path <- path
  }
  if (!is.null(model)) {
    # `model` is the second positional parameter, so a stray object passed
    # positionally lands here rather than in `...`. Say so, instead of letting
    # the S4 slot assignment report a type mismatch the caller did not write.
    if (!methods::is(model, "model")) {
      stop("newScenario(): `model` must be a `model` object, not a '",
           class(model)[1], "'. A model object (commodity, technology, ...) ",
           "belongs in the MODEL -- build it with `newModel()` and pass that.",
           call. = FALSE)
    }
    scen@model <- model
  }

  # `...` was documented as "model objects or settings to assign" and then
  # ignored, so `desc` and `misc` passed there vanished. Read what is
  # meaningful and refuse the rest rather than dropping it.
  arg <- list(...)
  if (length(arg) > 0) {
    nms <- names(arg)
    if (is.null(nms)) nms <- rep("", length(arg))
    for (i in seq_along(arg)) {
      v <- arg[[i]]
      if (identical(nms[i], "desc")) {
        scen@desc <- as.character(v)
      } else if (identical(nms[i], "misc")) {
        if (!is.list(v)) stop('"misc" must be a named list', call. = FALSE)
        scen@misc <- v
      } else if (methods::is(v, "settings")) {
        scen@settings <- v
      } else if (methods::is(v, "model")) {
        scen@model <- v
      } else {
        stop("newScenario(): unused argument",
             if (nzchar(nms[i])) paste0(" `", nms[i], "`") else
               paste0(" of class '", class(v)[1], "'"),
             ". A scenario takes `desc`, `misc`, a `model` or a `settings` ",
             "object; model objects are added to the MODEL, and scenarios ",
             "are normally created by `interpolate_model()`.", call. = FALSE)
      }
    }
  }
  scen
}

# summary <- function(...) UseMethod("summary")

summary.scenario <- function(object, ...) {
  scen <- object
  line <- function(key, ...) {
    cat(format(if (nzchar(key)) paste0(key, ":") else "", width = 10L), ...,
        "\n", sep = "")
  }
  line("Scenario", scen@name)
  if (length(scen@desc) && any(nzchar(scen@desc))) line("desc", scen@desc)
  if (!is.null(scen@model)) line("Model", scen@model@name)
  where <- .path_items(scen@path, "scenario")
  for (k in names(where)) line(k, where[[k]])
  interpolated <- isTRUE(scen@status$interpolated)
  line("Status", paste(.scenario_status_words(scen), collapse = ", "))
  if (interpolated) {
    line("Inputs", paste(.scenario_input_words(scen), collapse = ", "))
    if (!is.null(scen@modOut) && identical(scen@modOut@stage, "solved")) {
      vObj <- getData(scen, "vObjective", merge = TRUE)
      run <- scen@misc$run %||% ""
      line("Solution", if (isTRUE(scen@status$optimal)) "" else "NOT ", "optimal",
           if (length(vObj$value)) paste0(", objective ", format(vObj$value)),
           if (nzchar(run)) paste0("  (run ", run, ")"))
      dum <- sum(scen@modOut@variables$vDummyImportCost$value,
                 scen@modOut@variables$vDummyExportCost$value, na.rm = TRUE)
      if (abs(dum) > 0) line("Dummy", "import/export costs ", format(dum))
    } else if (is.null(scen@modOut)) {
      line("Solution", "not read")
    } else {
      status <- try(scen@modOut@stage, silent = TRUE)
      if (is(status, "try-error")) status <- "unknown"
      if (!length(status) || is.na(status[1]) || !nzchar(status[1])) {
        status <- "not solved"
      }
      line("Solution", status[1])
    }
    excl <- tryCatch(.exclude_line(scen), error = function(e) NULL)
    if (!is.null(excl)) line("Excluded", excl)
    dul <- tryCatch(.duals_show(scen), error = function(e) NULL)
    if (!is.null(dul)) line("Duals", dul)
    runs <- .scenario_run_lines(scen)
    for (i in seq_along(runs)) line(if (i == 1L) "Runs" else "", runs[i])
  }
  line("Size", format(utils::object.size(scen), units = "auto"))
}

# What a scenario object is, in words: interpolated or not, where its tables
# are, whether its folder exists, and what is sealed.
#' @noRd
.scenario_status_words <- function(scen) {
  path <- scen@path
  saved <- length(path) == 1L && nzchar(path) &&
    file.exists(fp(path, "scenario.yml"))
  st <- if (saved) .scenario_seal_state_of(scen) else list(inputs = FALSE)
  c(if (isTRUE(scen@status$interpolated)) "interpolated" else "not interpolated",
    tryCatch(.mode_note(scen), error = function(e) NULL),
    if (saved) "saved" else "not saved",
    if (isTRUE(st$inputs)) {
      if (isTRUE(st$outputs)) "inputs and outputs sealed (read-only)"
      else "inputs sealed (read-only)"
    })
}

# How the interpolated parameters are held: sparse or dense, pruned, and the
# dimensions they are folded over.
#' @noRd
.scenario_input_words <- function(scen) {
  dims <- as.character(scen@status$folded %||% character())
  c(if (is_sparse(scen)) "sparse" else "dense",
    if (isTRUE(scen@status$pruned)) "pruned",
    if (length(dims)) paste0("folded over ", paste(dims, collapse = ", "))
    else "not folded")
}

# One line per run in the scenario's folder: its name, its state, and whether
# its solution is the one the object holds. Record files only are read.
#' @noRd
.scenario_run_lines <- function(scen, max = 8L) {
  sol <- tryCatch(scenario_solutions(scen, peek = FALSE),
                  error = function(e) NULL)
  if (is.null(sol) || !nrow(sol)) return(character())
  has_sol <- !is.null(scen@modOut) && identical(scen@modOut@stage, "solved")
  state <- vapply(seq_len(nrow(sol)), function(i) {
    st <- sol$status[i]
    done <- st %in% c("solved", "finished")
    held <- isTRUE(sol$active[i]) && has_sol
    obj <- sol$objective[i]
    dur <- sol$duration_sec[i]
    extra <- c(if (!is.na(obj)) paste0("objective ", format(obj)),
               if (!is.na(dur)) .step_fmt_secs(dur))
    paste0(if (done) "solved" else st,
           if (held) ", read" else if (done) ", not read",
           if (length(extra)) paste0("  (", paste(extra, collapse = ", "), ")"))
  }, character(1))
  # a failed run says why, on a line of its own under it
  dirs <- tryCatch(.run_dirs(scen), error = function(e) NULL)
  why <- vapply(seq_len(nrow(sol)), function(i) {
    if (is.null(dirs) || sol$status[i] %in% c("solved", "finished")) return("")
    d <- dirs$dir[dirs$variant == sol$variant[i] & dirs$solve == sol$solve[i]]
    if (length(d) != 1L) return("")
    rec <- tryCatch(yaml::read_yaml(fp(d, "run.yml")), error = function(e) NULL)
    as.character(rec$reason %||% "")[1]
  }, character(1))
  out <- paste0(format(sol$run), "  ", state)
  out <- unlist(lapply(seq_along(out), function(i) {
    c(out[i], if (nzchar(why[i])) paste0("  ", why[i]))
  }))
  if (length(out) > max) {
    out <- c(out[seq_len(max)], paste0("... and ", length(out) - max, " more"))
  }
  out
}
#' Summarize a model or scenario
#'
#' Prints a concise summary of a [model][class-model] or
#' [scenario][class-scenario] object: name, description, contents and — for a
#' solved scenario — the solution status and size.
#'
#' @param object a `model` or `scenario` object.
#' @param ... additional arguments (currently unused).
#' @return The `object`, invisibly; called for its printed summary.
#' @rdname summary
#' @export
setMethod("summary", signature(object = "scenario"),
          definition = summary.scenario)
# setMethod("summary", "scenario", summary.scenario)

## show ####
#' @method show scenario
#' @export
#' @family show print summary
setMethod("show", "scenario", function(object) summary(object))


#' @export
setMethod("setHorizon", signature(obj = "scenario"),
  function(obj, ...) {
    args <- list(...)
    has_h <- sapply(args, function(x) inherits(x, "horizon"))
    if (any(has_h)) {
      if (sum(has_h) > 1) stop("Only one horizon object is allowed.")
      obj@settings@horizon <- args[[which(has_h)]]
    }
    if (!is.null(args$period) || !is.null(args$intervals)) {
      if (is.null(args$period) && is.null(args$intervals)) {
          stop("Both 'period' and 'intervals' parameters must be provided.")
      }
      obj@settings <- setHorizon(obj@settings, args$period, args$intervals)
    }
    obj
  }
)


#' @export
setMethod("getHorizon", signature(obj = "scenario"), function(obj) {
  obj@settings@horizon
})


