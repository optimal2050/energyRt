## Source this script to recreate the package's /data files
library(tidyverse)
library(data.table)
source("data-raw/maps.R")

.modelCode <- list(
  GAMS = readLines("gams/energyRt.gms"),
  JuMP = readLines("julia/energyRt.jl"),
  JuMPOutput = readLines("julia/energyRtOutput.jl"),
  PYOMOConcrete = readLines("pyomo/energyRtConcrete.py"),
  PYOMOConcreteOutput = readLines("pyomo/energyRtConcreteOutput.py"),
  GLPK = readLines("glpk/energyRt.mod"),
  GAMS_output = readLines("gams/output.gms"),
  checkGAMS = readLines("gams/check.gms"),
  checkJULIA = readLines("julia/check.jl"),
  checkPYOMO = readLines("pyomo/check.py"),
  checkGLPK = readLines("glpk/check.mod")
)

# data, visible to user ####

# The currency datasets (`currency_codes`, `currency_fx`, `currency_deflator`)
# and the `Currency` block of `convert_data` are NOT built here: they come from
# a network pull, and a run of this script must not silently reach for one or
# replace rates a release was built on. They are rebuilt deliberately:
#
#   source("data-raw/currency.R"); currency_fetch(); currency_write()
#
# `currency_fetch()` refreshes the cached series in data-raw/currency/ (see the
# FETCHED stamp there for the pull date and the licence); `currency_write()`
# rebuilds from the cache alone. Re-freezing the rates moves every
# cross-currency answer, so it belongs in its own commit with a NEWS bullet.
# usethis::use_data(topia_continent, topia_island,
#                   topia_honeycomb, topia_squares,
#                   internal = FALSE, overwrite = TRUE)
# NOTE: saved further below, after `.variable_set` is corrected -- the `dim`
# column of its variable rows is derived from it.

# Internal data ####

# One file per kind of model symbol. The concatenation order IS `.modInp`'s key
# order, and that order sets the written matrix column order, so it must stay
# sets -> parameters -> mappings.
.parameters <- yaml::read_yaml("data-raw/parameters.yml")
# `columns:` declares the data columns no parameter owns; `recast:` is read by
# recast_rules.R into .defRecast and `unit:` by col_param.R into .col_param.
# None of the three belongs to the model catalogue.
.parameters$columns <- NULL
.parameters <- lapply(.parameters, function(e) {
  e$recast <- NULL
  e$unit <- NULL
  e
})
.modInp <- c(
  yaml::read_yaml("data-raw/sets.yml"),
  .parameters,
  yaml::read_yaml("data-raw/mappings.yml")
)
stopifnot(!anyDuplicated(names(.modInp)))

# The column <-> parameter relation, as data: which parameter owns each value
# column of each slot, and which columns no parameter owns. The one place that
# resolves class inheritance and `colAlias`; both `.param_interp_map()` and the
# recast contract read it rather than re-deriving it.
source("data-raw/col_param.R")

# The recast contract: R/recast-rules.R from the recast rules of
# parameters.yml, over the columns `.col_param` resolved. Kept separate so it
# can be regenerated on its own.
source("data-raw/recast_rules.R")

# all names of sets used in parameter@dimSet and variable@dimSets
.dimSets <- c(
  "horizon", # test
  "tech", "techp", "dem", "sup", "weather", "acomm", "comm", "commp",
  "group", "region", "regionp", "src", "dst",
  "year", "yearp", "timeslice", "timeslicep", "stg", "stgp", "expp", "imp", "trade", "tradep",
  "process", # union of the seven process classes; parent of tech/stg/... in GAMS
  "costs", # custom-cost object names; the `vUserCosts` dimension
  "levy", # tax/subsidy object names; one shared label space for both classes
  "tier", # storage level-target tiers (storage@target$tier)
  "wyear", # weather years; one member, "0" when the scenario names none
  # members of the process and commodity scales, filled on request
  "progroup", "commgroup"
)

# `.variable_set` (data-raw/maps.R) derives dims from `.variable_mapping` by
# stripping everything outside the parentheses. A SCALAR variable has no
# parentheses, so both gsubs are no-ops and the "dimension" comes back as the
# variable's own name -- `.variable_set$vObjective == "vObjective"`. Corrected
# here rather than in maps.R, which gams2x overwrites.
.variable_set <- lapply(.variable_mapping, function(x) {
  if (!grepl("(", x, fixed = TRUE)) return(character(0))
  strsplit(gsub("[ ]*[)].*$", "", gsub("^[^(]*[(][ ]*", "", x)),
           "[ ]*[,][ ]*")[[1]]
})
stopifnot(all(unlist(.variable_set) %in% .dimSets))

# A value column must not be named after a set dimension: `.col_param` would
# then treat an index as data. `year` is excluded by name in col_param.R.
stopifnot(!any(.col_param$column %in% .dimSets))

# DIMENSION NAMES, as distinct from dimension SETS.
#
# Six variables index the same set twice -- `vTradeIr` carries two `region`
# dimensions (the endpoints of a route) and the five `*RetiredNewCap` variables
# carry two `year`s (the milestone capacity was built in, and the one it is
# retired in). `.variable_set` reports the SET, which is what domain lookups
# need, but two dimensions cannot share an index NAME: the constraint generator
# emitted `sum((trade, comm, region, region, timeslice), ...)` and GLPK refused
# it with "duplicate dummy index r not allowed". So none of the six could appear
# in a custom constraint at all, and `for.sum` had no way to address one
# endpoint rather than the other.
#
# `.variable_dim` gives every position a distinct, meaningful name. It is
# identical to `.variable_set` except for those six, and the names chosen are
# the ones the rest of the package already uses for the same positions --
# `src` / `dst` in the map specs, the `@trade` slot columns and `getData()`
# output; `vintage` for a build milestone.
.variable_dim <- .variable_set
local({
  fix <- list(
    vTradeIr                 = c("trade", "comm", "src", "dst", "year", "timeslice",
                                 "wyear"),
    vTechRetiredNewCap       = c("tech", "region", "vintage", "year"),
    vTradeRetiredNewCap      = c("trade", "vintage", "year"),
    vStorageOutRetiredNewCap = c("stg", "region", "vintage", "year"),
    vStorageInpRetiredNewCap = c("stg", "region", "vintage", "year"),
    vStorageStgRetiredNewCap = c("stg", "region", "vintage", "year")
  )
  for (v in names(fix)) {
    if (is.null(.variable_set[[v]])) next
    stopifnot(length(fix[[v]]) == length(.variable_set[[v]]))
    .variable_dim[[v]] <<- fix[[v]]
  }
  # Every variable that repeats a set must be listed above, or it stays broken
  # in custom constraints -- fail loudly here rather than at solve time.
  bad <- names(.variable_set)[vapply(.variable_set, function(x)
    any(duplicated(x)), logical(1))]
  miss <- setdiff(bad, names(fix))
  if (length(miss)) {
    stop("variables repeat a dimension set but have no `.variable_dim` entry: ",
         paste(miss, collapse = ", "))
  }
  # ... and no variable may repeat a DIM name, which is the whole point.
  bad2 <- names(.variable_dim)[vapply(.variable_dim, function(x)
    any(duplicated(x)), logical(1))]
  if (length(bad2)) {
    stop("`.variable_dim` still repeats a name for: ",
         paste(bad2, collapse = ", "))
  }
})

# Set that each dimension NAME draws its members from, for the positions where
# the two differ. Domain lookups key on this.
.dim_set <- local({
  out <- character()
  for (v in names(.variable_dim)) {
    d <- .variable_dim[[v]]; st <- .variable_set[[v]]
    out[d[d != st]] <- st[d != st]
  }
  out[!duplicated(names(out))]
})

# `model_structure` (built in maps.R) inherits the same phantom in its variable
# `dim` column. It also has a worse problem: it takes `name` from
# `.variable_description` but `dim`/`map` positionally from `.variable_set` /
# `.variable_mapping`, and those two carry the same 69 names in a DIFFERENT
# ORDER -- so every variable's dims and gating map were attached to the wrong
# variable. Rebuilt here by name, and saved after the correction.
local({
  ii <- model_structure$type == "variable"
  nms <- model_structure$name[ii]
  model_structure$dim[ii] <<- vapply(
    .variable_set[nms], function(x) paste(x, collapse = ", "), character(1))
  model_structure$map[ii] <<- vapply(nms, function(n) {
    x <- .variable_mapping[[n]]
    if (!grepl("$", x, fixed = TRUE)) return("")
    gsub("[,]", ", ", gsub("[ ]", "", sub(".*[$]", "", x)))
  }, character(1))
})
usethis::use_data(model_structure, internal = FALSE, overwrite = TRUE)

# ---------------------------------------------------------------------------- #
# Variable facts that live ONLY in the solver templates
#
# Two things about a variable exist nowhere in `.variable_mapping`: the column
# names it is actually written out with, and whether it is declared positive or
# free. Both are parsed from the GLPK template (the reference writer) rather
# than hand-maintained, so they cannot drift from the model.
#
# The emitted header is the reason this matters: `.variable_set$vTradeIr` says
# `region, region` while the writer emits `src, dst`, and `vTechRetiredNewCap`
# is `year, year` against an emitted `year, yearp`. Those two namings have never
# been reconciled; the cross-check below turns any further divergence into a
# build error.
# ---------------------------------------------------------------------------- #

.variable_colnames <- local({
  ln <- .modelCode$GLPK
  # printf "tech,region,year,value\n" > "output/vTechCap.csv";
  i <- grep('^printf "[^"]*value\\\\n" > "output/v[A-Za-z0-9]+[.]csv";$', ln)
  hd <- sub('^printf "([^"]*)\\\\n".*$', "\\1", ln[i])
  nm <- sub('^.*output/(v[A-Za-z0-9]+)[.]csv.*$', "\\1", ln[i])
  out <- lapply(strsplit(hd, ",", fixed = TRUE), setdiff, "value")
  names(out) <- nm
  # printf "value\n%s\n",vObjective > "output/vObjective.csv";  -- the scalar
  j <- grep('^printf "value\\\\n%s\\\\n",[A-Za-z0-9]+ > "output/v[A-Za-z0-9]+[.]csv";$', ln)
  for (k in j) out[[sub('^.*output/(v[A-Za-z0-9]+)[.]csv.*$', "\\1", ln[k])]] <-
    character(0)
  out
})

.variable_positive <- local({
  ln <- grep("^var v[A-Za-z0-9]+", .modelCode$GLPK, value = TRUE)
  nm <- sub("^var (v[A-Za-z0-9]+).*$", "\\1", ln)
  stats::setNames(grepl(">=[ ]*0[ ]*;$", ln), nm)
})

# Every declared variable must be accounted for in both, and the emitted header
# must line up with the model dims -- same arity, and each column either the dim
# itself or a known alias of it.
local({
  .alias <- list(year = "yearp", region = c("src", "dst", "regionp"),
                 comm = c("commp", "acomm"), timeslice = "timeslicep", tech = "techp",
                 stg = "stgp", trade = "tradep")
  miss <- setdiff(names(.variable_mapping), names(.variable_colnames))
  if (length(miss)) {
    stop("No output header found in the GLPK template for: ",
         paste(miss, collapse = ", "))
  }
  miss <- setdiff(names(.variable_mapping), names(.variable_positive))
  if (length(miss)) {
    stop("No `var` declaration found in the GLPK template for: ",
         paste(miss, collapse = ", "))
  }
  for (v in names(.variable_mapping)) {
    d <- .variable_set[[v]]
    cn <- .variable_colnames[[v]]
    if (length(d) != length(cn)) {
      stop("Variable ", v, ": the GLPK output header has ", length(cn),
           " column(s) (", paste(cn, collapse = ", "), ") but the model ",
           "declares ", length(d), " dimension(s) (",
           paste(d, collapse = ", "), ").")
    }
    if (length(d) == 0) next # scalar variable: nothing to line up
    ok <- cn == d | mapply(function(a, b) b %in% .alias[[a]], d, cn,
                           SIMPLIFY = TRUE, USE.NAMES = FALSE)
    if (!all(ok)) {
      stop("Variable ", v, ": output column(s) ",
           paste(cn[!ok], collapse = ", "), " are neither the model dimension ",
           paste(d[!ok], collapse = ", "), " nor a known alias of it.")
    }
  }
})

# Every backend must emit the SAME output header. The cross-check above only
# asks that each column be the model dimension or *a* known alias of it, and
# `regionp` is a listed alias of `region` -- which is why Pyomo and JuMP went on
# emitting `trade,comm,region,regionp,...` for `vTradeIr` long after GAMS and
# GLPK had moved to `src,dst`. Consumers read whichever backend produced the
# file, so the headers must agree exactly, not merely be defensible. GLPK is
# the reference because `.variable_colnames` is parsed from it.
#
# Each parser keys on the output FILE name, never on the file handle: JuMP
# writes `fvStorageCap = open("output/vStorageOutCap.csv", ...)`, so the two
# differ for some variables.
local({
  glpk <- function(ln) {
    i <- grep('^printf "[^"]*value\\\\n" > "output/v[A-Za-z0-9]+[.]csv";$', ln)
    stats::setNames(sub('^printf "([^"]*)\\\\n".*$', "\\1", ln[i]),
                    sub('^.*output/(v[A-Za-z0-9]+)[.]csv.*$', "\\1", ln[i]))
  }
  pyomo <- function(ln) {
    i <- grep('^f = open\\("output/v[A-Za-z0-9]+[.]csv", "w"\\)$', ln)
    nm <- sub('^.*output/(v[A-Za-z0-9]+)[.]csv.*$', "\\1", ln[i])
    ok <- grepl('^f[.]write\\("', ln[i + 1])
    stats::setNames(sub('^f[.]write\\("([^"]*)\\\\n"\\)$', "\\1", ln[i + 1])[ok],
                    nm[ok])
  }
  jump <- function(ln) {
    o <- grep('^f[A-Za-z0-9]+ = open\\("output/v[A-Za-z0-9]+[.]csv", "w"\\);$', ln)
    map <- stats::setNames(sub('^.*output/(v[A-Za-z0-9]+)[.]csv.*$', "\\1", ln[o]),
                           sub('^(f[A-Za-z0-9]+) = .*$', "\\1", ln[o]))
    # a header is a lone quoted string; data rows pass several arguments
    p <- grep('^println\\([A-Za-z0-9_]+, "[^"]*"\\);$', ln)
    h <- sub('^println\\([A-Za-z0-9_]+, "([^"]*)"\\);$', "\\1", ln[p])
    hh <- sub('^println\\(([A-Za-z0-9_]+),.*$', "\\1", ln[p])
    ok <- hh %in% names(map) & grepl("value$", h)
    stats::setNames(h[ok], unname(map[hh[ok]]))
  }
  gams <- function(ln) {
    d <- grep("^file (v[A-Za-z0-9]+)_csv / 'output/v[A-Za-z0-9]+[.]csv'/;$", ln)
    map <- stats::setNames(sub("^.*'output/(v[A-Za-z0-9]+)[.]csv'.*$", "\\1", ln[d]),
                           sub("^file (v[A-Za-z0-9]+)_csv .*$", "\\1", ln[d]))
    i <- grep('^put (v[A-Za-z0-9]+)_csv;$', ln)
    s <- sub('^put (v[A-Za-z0-9]+)_csv;$', "\\1", ln[i])
    ok <- grepl('^put "', ln[i + 1]) & s %in% names(map)
    stats::setNames(sub('^put "([^"]*)"/;$', "\\1", ln[i + 1])[ok],
                    unname(map[s[ok]]))
  }

  ref <- glpk(.modelCode$GLPK)
  got <- list(Pyomo = pyomo(.modelCode$PYOMOConcreteOutput),
              JuMP  = jump(.modelCode$JuMPOutput),
              GAMS  = gams(.modelCode$GAMS_output))
  bad <- character()
  for (k in names(got)) {
    miss <- setdiff(names(ref), names(got[[k]]))
    if (length(miss)) {
      bad <- c(bad, paste0(k, ": no output header found for ",
                           paste(miss, collapse = ", ")))
    }
    sh <- intersect(names(ref), names(got[[k]]))
    for (v in sh[ref[sh] != got[[k]][sh]]) {
      bad <- c(bad, paste0(v, ": GLPK emits \"", ref[[v]], "\" but ", k,
                           " emits \"", got[[k]][[v]], "\""))
    }
  }
  if (length(bad)) {
    stop("backend output headers disagree with the GLPK reference:\n  ",
         paste(bad, collapse = "\n  "))
  }
})

# ---------------------------------------------------------------------------- #
# `.variables` -- the composed variable specification
#
# The counterpart of `.modInp` for parameters: a plain named list that
# `modOut`'s initialize turns into `variable` objects. Composed from the
# generated tables plus the `variables.yml` overlay, and the overlay is required
# to be TOTAL so it cannot quietly fall behind the model.
# ---------------------------------------------------------------------------- #

# ---------------------------------------------------------------------------- #
# Recast rules for the solution variables: how a RESULT combines when it is
# rolled up. Defaults from `role`; `variables.yml` overrides per variable.
#
# DUPLICATE of `.VARIABLE_RECAST_BY_ROLE` in R/recast.R, for the same reason the
# role list above is duplicated -- this script runs before the package is
# loadable. The validation below catches a drift, loudly.
#
# `sum` on the time axis means "sum at the child/target weight ratio", which is
# what `.aggregate_timeframe_df()` already does: a per-slice solved value is
# already scaled by `share` (`eqTechAfUp` bounds vTechAct by
# `cap * cap2act * pTimesliceShare[s]`), and `Sum(share * weight) == 1`, so the
# annual total is `Sum(value * weight)`. It is a plain sum between full
# calendars, where every weight is 1.
#
# NA means "not indexed on this axis": measured, no `cost` or `capacity`
# variable has a timeslice dimension, so the time rule is only decided for the
# 33 that do.
recast_by_role <- list(
  source        = c(space = "sum",          time = "sum"),
  sink          = c(space = "sum",          time = "sum"),
  activity      = c(space = "sum",          time = "sum"),
  balance       = c(space = "sum",          time = "sum"),
  # a level is a snapshot: never summed over slices, and the closing one is
  # what the next period carries forward
  stock         = c(space = "sum",          time = "last"),
  capacity      = c(space = "sum",          time = NA),
  cost          = c(space = "sum",          time = NA),
  # a flow between two members of the aggregated group stops being a transfer;
  # one crossing the new border survives and is summed
  interregional = c(space = "sum_external", time = "sum")
)
space_rules <- c("sum", "weighted_mean", "copy", "sum_external")
time_rules <- c("sum", "weighted_mean", "copy", "last")

.variables <- local({
  ov <- yaml::read_yaml("data-raw/variables.yml")

  computed <- names(ov)[vapply(ov, function(x)
    identical(x$origin, "computed"), logical(1))]
  extra <- setdiff(names(ov), c(names(.variable_mapping), computed))
  if (length(extra)) {
    stop("data-raw/variables.yml has entries that are not declared in the ",
         "model and are not marked `origin: computed`: ",
         paste(extra, collapse = ", "))
  }
  missed <- setdiff(names(.variable_mapping), names(ov))
  if (length(missed)) {
    stop("data-raw/variables.yml is missing an entry for: ",
         paste(missed, collapse = ", "))
  }

  # DUPLICATE of `.VARIABLE_ROLES` in R/class-variable.R -- this script runs
  # before the package is loadable, so it cannot read it. Keep the two in step;
  # the validation below is what catches a drift, loudly.
  roles <- c("source", "sink", "interregional", "activity", "balance",
             "stock", "capacity", "cost")
  units <- c("commodity", "activity", "capacity", "currency")

  out <- lapply(names(ov), function(v) {
    o <- ov[[v]]
    if (!o$role %in% roles) {
      stop("Variable ", v, ": unknown role '", o$role, "'. One of: ",
           paste(roles, collapse = ", "))
    }
    if (!o$unit %in% units) {
      stop("Variable ", v, ": unknown unit '", o$unit, "'. One of: ",
           paste(units, collapse = ", "))
    }
    computed_here <- identical(o$origin, "computed")
    dims <- if (computed_here) as.character(o$dimSets) else .variable_set[[v]]
    # recast: the role default, overridden per variable
    rc <- o$recast %||% list()
    rsp <- rc$space %||% unname(recast_by_role[[o$role]]["space"])
    rtm <- rc$time %||% unname(recast_by_role[[o$role]]["time"])
    # a role default that cannot apply falls to NA: three of the four
    # `stock` variables carry no timeslice (vExportRowCum,
    # vImportRowCum, vSupReserve), and `capacity`/`cost` carry none at
    # all. An EXPLICIT rule on an unindexed axis stays an error below.
    if (is.null(rc$time) && !("timeslice" %in% dims)) rtm <- NA
    if (is.null(rc$space) && !("region" %in% dims)) rsp <- NA
    if (!is.na(rsp) && !rsp %in% space_rules) {
      stop("Variable ", v, ": unknown space recast rule '", rsp,
           "'. One of: ", paste(space_rules, collapse = ", "))
    }
    if (!is.na(rtm) && !rtm %in% time_rules) {
      stop("Variable ", v, ": unknown time recast rule '", rtm,
           "'. One of: ", paste(time_rules, collapse = ", "))
    }
    # a rule on an axis the variable is not indexed on is a mistake, not a
    # harmless extra: it would never fire and would read as if it had
    if (!is.null(rc$time) && !("timeslice" %in% dims)) {
      stop("Variable ", v, " has no timeslice dimension, so a time recast ",
           "rule ('", rtm, "') can never apply.")
    }
    list(
      name = v,
      # `desc`: the generated description, except for the computed variables,
      # which no generated table knows about.
      desc = if (computed_here) o$desc else
        as.character(.variable_description[[v]]),
      # RAW model dims, duplicates preserved. Byte-identical to `.variable_set`
      # by construction -- `class-costs.R` / `class-constraint.R` consume it
      # positionally against the `.variable_mapping` string.
      dimSets = dims,
      # The column names the variable is actually written out with; differs from
      # `dimSets` only where a dim repeats (src/dst, year/yearp).
      colNames = if (computed_here) dims else .variable_colnames[[v]],
      # The `$`-condition gating map, "" when the variable is unconditional.
      gate = if (computed_here) "" else {
        x <- .variable_mapping[[v]]
        if (!grepl("$", x, fixed = TRUE)) "" else
          sub("[ ]*[(].*$", "", trimws(sub(".*[$]", "", x)))
      },
      role = o$role,
      unit = o$unit,
      positive = if (computed_here) FALSE else
        unname(.variable_positive[[v]]),
      origin = if (computed_here) "computed" else "solver",
      recast_space = rsp,
      recast_time = rtm
    )
  })
  names(out) <- names(ov)
  out
})

# The computed variables may use dimensions the solver never sees.
stopifnot(all(unlist(lapply(.variables, `[[`, "dimSets")) %in% .dimSets))

.set_dimSets <- .set_set # drop after renaming in gams2x

# Roxygen docs ####
# write/edit .yaml files in data-raw/
yaml_to_df <- function(yaml_content) {

  # Recursive helper function to process slots and extract relevant information
  process_slot <- function(class_name, slot_name, slot_data) {
    result <- list()

    # Extract common attributes: description and type
    description <- slot_data$description
    slot_type <- slot_data$type

    # Handle data.frame type with nested columns
    if (slot_type == "data.frame" && !is.null(slot_data$columns)) {
      # Process columns for data.frame
      for (col_name in names(slot_data$columns)) {
        col_data <- slot_data$columns[[col_name]]
        result[[length(result) + 1]] <- tibble(
          class = class_name,
          slotname = slot_name,
          description = description,
          type = slot_type,
          col.name = col_name,
          col.type = col_data$type,
          col.description = col_data$description
        )
      }
    } else {
      # Non data.frame slot, populate basic fields
      result[[length(result) + 1]] <- tibble(
        class = class_name,
        slotname = slot_name,
        description = description,
        type = slot_type,
        col.name = NA,
        col.type = NA,
        col.description = NA
      )
    }

    return(bind_rows(result))
  }

  # Parse the YAML content using yaml::read_yaml
  parsed_yaml <- yaml::read_yaml(yaml_content)

  # Initialize an empty list to store results
  all_results <- list()

  for (class_name in names(parsed_yaml$class)) {
    class_data <- parsed_yaml$class[[class_name]]

    # Process each slot within the technology
    for (slot_name in names(class_data)) {
      slot_data <- class_data[[slot_name]]

      # Call process_slot for each item
      all_results[[length(all_results) + 1]] <- process_slot(class_name, slot_name, slot_data)
    }
  }

  final_df <- bind_rows(all_results)

  return(final_df)
}

# classes
.classes <- yaml_to_df("data-raw/classes-docs.yml") |> as.data.frame()

# mapping specification (recipe-driven creation of m*/meq* mapping parameters)
# Regenerate the skeleton with: source("data-raw/make_mapping_spec.R"); make_mapping_spec()
.mapping_spec <- yaml::read_yaml("data-raw/mapping_spec.yml")

# .set_set,
usethis::use_data(
  .dimSets,
  .modInp,
  .col_param,
  .classes,
  .set_dimSets,
  .set_description,
  .parameter_set,
  .parameter_description,
  .variable_set,
  .variable_dim,
  .dim_set,
  .variable_description,
  .variable_mapping,
  .variables,
  .equation_mapping,
  .equation_set,
  .equation_description,
  .equation_variable,
  .mapping_spec,
  .modelCode,
  internal = T, overwrite = TRUE,
  compress = "xz"
)
