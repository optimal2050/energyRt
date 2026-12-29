# ============================================================================ #
# build_topia() -- TOPIA instances cut from the shipped data files.
#
# `vignettes/topia-build.Rmd` generates the model files; this reads those files
# and selects from them. It authors nothing -- no newTechnology(), no cost, no
# corridor -- so the vignette stays the only place a TOPIA object is declared,
# and `build_topia()` with every argument at its default returns the shipped
# kit UNCHANGED. That identity is the drift gate, and it holds because each
# step below returns its input untouched when its argument is at the default,
# rather than because the default is a special case.
#
# Arguments that are not built yet are REFUSED, not ignored: a case that asks
# for one must fail rather than come back quietly wrong.
# ============================================================================ #

# The four levers, in the order the shipped kit carries them.
#' @noRd
.TB_LEVERS <- c("CO2_CAP", "CT_CO2", "EARLY_RET", "GREEN_H2", "FINANCE")

# preset -> the arguments it stands for. A preset is sugar: it expands and
# says so, so it cannot hide a choice.
#' @noRd
.TB_PRESETS <- list(
  full   = list(),
  island = list(regions = "R01"),
  zone   = list(regions = "Z3"),
  # the one that has to be quick: a single province, a day per season, and
  # the two plants that make the trade-off visible
  tiny   = list(regions = "R01", calendar = "d365_h24_1dps",
                techs = c("EGAS", "ESOL"))
)

#' @noRd
.tb_kit <- function() {
  k <- .topia_ds()$modules$electricity
  if (is.null(k) || !methods::is(k$repo, "repository")) {
    stop("the TOPIA dataset carries no electricity model; rebuild it with ",
         "`source(\"data-raw/topia_assemble.R\")`.", call. = FALSE)
  }
  k
}

# Refuse an argument whose step is not built yet, naming it.
#' @noRd
.tb_todo <- function(asked, arg, ...) {
  if (!isTRUE(asked)) return(invisible(NULL))
  stop("build_topia(", arg, " = ) is not built yet: ", paste0(...),
       ". It is refused rather than ignored -- a model that quietly kept the ",
       "default would be wrong in a way nothing downstream could see.",
       call. = FALSE)
}

# Which provinces a request stands for.
#
# Accepts codes at ANY geoframe -- a zone or the nation expands to the
# provinces beneath it, so a request never cuts a zone in half by accident --
# or an integer for the first n in canonical order. The result is always in
# the model's own order, whatever order it was asked in.
#' @noRd
.tb_resolve_regions <- function(x, all_r, gs,
                                arg = "build_topia(regions = )") {
  if (is.null(x)) return(all_r)
  if (is.numeric(x)) {
    n <- suppressWarnings(as.integer(x))
    if (length(n) != 1L || is.na(n) || n < 1L || n > length(all_r)) {
      stop(arg, " as a count must be one whole number ",
           "between 1 and ", length(all_r), "; got: ",
           paste(x, collapse = ", "), call. = FALSE)
    }
    return(all_r[seq_len(n)])
  }
  check_package("geoscales")
  x <- as.character(x)
  frames <- geoscales::geoscale_geoframes(gs)
  fine <- frames[length(frames)]
  lt <- as.data.frame(geoscales::geoscale_leaftable(gs))
  atoms <- as.character(lt[[fine]])
  out <- character(0)
  for (code in x) {
    f <- frames[vapply(frames, function(n) code %in% as.character(lt[[n]]),
                       logical(1))]
    if (!length(f)) {
      stop(arg, ": \"", code, "\" is not a code at any ",
           "geoframe of this geoscale. Known: ",
           paste(vapply(frames, function(n)
             paste0(n, " ", paste(unique(stats::na.omit(as.character(lt[[n]]))),
                                  collapse = "/")), character(1)),
             collapse = "; "), call. = FALSE)
    }
    out <- c(out, atoms[as.character(lt[[f[1]]]) == code])
  }
  all_r[all_r %in% unique(out)]
}

# The one repository a model's `@data` stands for.
#' @noRd
.tb_repo_of <- function(mod, name = "topia") {
  d <- mod@data
  if (length(d) == 1L) d[[1]] else
    do.call(newRepository, c(list(name = name), unname(d)))
}

# The levers, narrowed to the provinces that survived.
#
# They are NOT in the repository, so `subset_model_regions()` never sees them
# and two of the four would otherwise reach a smaller model still shaped for
# twelve provinces:
#
#   GREEN_H2  `for.each` names every (region, year, timeslice) -- 315,360 rows
#             -- and the ones naming a dropped province reference a region the
#             model no longer declares.
#   CO2_CAP   the cap is a per-province allowance times the province count, so
#             the shipped 60,000/30,000 is twelve allowances. Left alone on a
#             three-province model it is four times the emissions it is meant
#             to bind and simply never binds.
#
# The rescaling is by COUNT, because that is how the lever was built; it is
# not a measured share of emissions or demand, and a case that needs one
# should say so rather than inherit this.
#
#   FINANCE   the volumes of the money sources are national, rescaled by the
#             same count.
#   CT_CO2    `region` is NA, the wildcard -- unchanged.
#   EARLY_RET `for.each` is year x tech, a per-province ceiling -- unchanged.
#' @noRd
.tb_levers <- function(kit, which, keep, n_all) {
  if (isFALSE(which)) return(list())
  nms <- .TB_LEVERS
  if (is.character(which)) {
    unknown <- setdiff(which, nms)
    if (length(unknown)) {
      stop("build_topia(levers = ): unknown lever(s) ",
           paste(unknown, collapse = ", "), ". TOPIA ships: ",
           paste(nms, collapse = ", "), call. = FALSE)
    }
    nms <- nms[nms %in% which]
  } else if (!isTRUE(which)) {
    stop("build_topia(levers = ) takes TRUE, FALSE, or lever names.",
         call. = FALSE)
  }
  lv <- kit[nms]
  if (length(keep) == n_all) return(lv)

  if (!is.null(lv$GREEN_H2)) {
    fe <- lv$GREEN_H2@for.each
    if (is.data.frame(fe) && "region" %in% names(fe)) {
      lv$GREEN_H2@for.each <- fe[as.character(fe$region) %in% keep, ,
                                 drop = FALSE]
    }
  }
  if (!is.null(lv$CO2_CAP)) {
    r <- lv$CO2_CAP@rhs
    if (is.data.frame(r) && "rhs" %in% names(r)) {
      r$rhs <- r$rhs * length(keep) / n_all
      lv$CO2_CAP@rhs <- r
    }
  }
  # the volumes of the money sources are national: a part of the country
  # takes its share of them
  if (!is.null(lv$FINANCE)) {
    for (nm in names(lv$FINANCE@data)) {
      o <- lv$FINANCE@data[[nm]]
      if (methods::is(o, "supply") && "ava.up" %in% names(o@supply)) {
        o@supply$ava.up <- o@supply$ava.up * length(keep) / n_all
        lv$FINANCE@data[[nm]] <- o
      }
    }
  }
  lv
}

# What was built, at the call site: the size trade-off is a choice, so it is
# reported where the choice is made rather than discovered at solve time.
#' @noRd
.tb_report <- function(kit, cal, head, n_all) {
  ob <- getObject(kit$repo)
  cls <- sort(table(vapply(ob, function(o) class(o)[1], character(1))),
              decreasing = TRUE)
  reg <- as.character(kit$regions)
  notes <- .tb_state$notes
  cal_note <- notes[["calendar"]]
  if (is.null(cal_note)) {
    cal_note <- paste0(length(.tb_leaves(cal)), " timeslices")
  }
  rows <- list(
    regions = paste0(length(reg), " of ", n_all,
                     if (length(reg) <= 6L) {
                       paste0(" (", paste(reg, collapse = ", "), ")")
                     }),
    calendar = paste0(cal@name, ", ", paste(cal_note, collapse = "; ")),
    techs = notes[["techs"]],
    objects = paste0(length(ob), ": ",
                     paste(sprintf("%s %d", names(cls), as.integer(cls)),
                           collapse = ", ")),
    dropped = notes[["dropped"]],
    changed = notes[["changed"]]
  )
  rows <- rows[lengths(rows) > 0L]
  pad <- strrep(" ", 2L + 9L + 2L)
  body <- vapply(names(rows), function(k) {
    paste0("  ", formatC(k, width = -9L), "  ",
           paste(rows[[k]], collapse = paste0("\n", pad)))
  }, character(1))
  .say(paste(c(paste0("build_topia: ", head), body), collapse = "\n"))
}

# Notes of one build_topia() call, by row of its report.
.tb_state <- new.env(parent = emptyenv())

#' @noRd
.tb_note <- function(row, ...) {
  .tb_state$notes[[row]] <- c(.tb_state$notes[[row]], paste0(...))
  invisible(NULL)
}

# --- the commodity graph ---------------------------------------------------- #
# Read off the objects, because the repository ships FLAT and nothing else
# records which commodity feeds which process.
#
# The column is not always `comm`: a technology names its auxiliary commodity
# in `acomm`, which is where `LANDS` and `LANDW` live. Reading only `comm`
# leaves solar and wind looking like they consume nothing, and the land pools
# then look unused and get dropped out from under them.
#' @noRd
.tb_vals <- function(o, sl, cols) {
  v <- tryCatch(methods::slot(o, sl), error = function(e) NULL)
  if (!is.data.frame(v) && !is.list(v)) return(character(0))
  cc <- intersect(cols, names(v))
  if (!length(cc)) return(character(0))
  out <- unique(unlist(lapply(v[cc], as.character), use.names = FALSE))
  out[!is.na(out) & nzchar(out)]
}

# What a process takes IN (an aux draw is a draw: land is consumed).
#' @noRd
.tb_in <- function(o) {
  if (methods::is(o, "technology"))
    return(unique(c(.tb_vals(o, "input", "comm"),
                    .tb_vals(o, "aux", c("acomm", "comm")),
                    .tb_vals(o, "aeff", "acomm"))))
  if (methods::is(o, "storage")) return(.tb_vals(o, "input", "comm"))
  if (methods::is(o, c("demand"))) return(.tb_own(o))
  if (methods::is(o, "export")) return(.tb_own(o))
  if (methods::is(o, "trade")) return(.tb_own(o))
  character(0)
}

# What a process puts OUT.
#' @noRd
.tb_out <- function(o) {
  if (methods::is(o, "technology")) return(.tb_vals(o, "output", "comm"))
  if (methods::is(o, "storage")) return(.tb_vals(o, "output", "comm"))
  if (methods::is(o, "supply") || methods::is(o, "import")) return(.tb_own(o))
  if (methods::is(o, "trade")) return(.tb_own(o))
  character(0)
}

# The object's own `@commodity`, where the class has one.
#' @noRd
.tb_own <- function(o) {
  v <- tryCatch(as.character(methods::slot(o, "commodity")),
                error = function(e) character(0))
  v[!is.na(v) & nzchar(v)]
}

#' @noRd
.tb_touches <- function(o) unique(c(.tb_in(o), .tb_out(o), .tb_own(o)))

# The weather series a process names.
#' @noRd
.tb_wrefs <- function(o) .tb_vals(o, "weather", "weather")

# A storage that puts out something else than it takes in converts it, as a
# technology does: a reservoir plant, water in and electricity out. A battery
# or a hydrogen store returns what it was given.
#' @noRd
.tb_converts <- function(o) {
  if (!methods::is(o, "storage")) return(FALSE)
  !setequal(.tb_in(o), .tb_out(o))
}

# What `techs` selects among.
#' @noRd
.tb_is_plant <- function(o) methods::is(o, "technology") || .tb_converts(o)

# Structural keywords: a VRE plant is one that declares a weather series, a
# thermal one is one that burns its input. Neither is a list kept here.
#' @noRd
.tb_keyword <- function(ob, kw) {
  tech <- Filter(.tb_is_plant, ob)
  hit <- switch(kw,
    vre = vapply(tech, function(o) length(.tb_wrefs(o)) > 0L, logical(1)),
    thermal = vapply(tech, function(o) {
      v <- tryCatch(methods::slot(o, "input"), error = function(e) NULL)
      is.data.frame(v) && "combustion" %in% names(v) &&
        any(!is.na(v$combustion) & v$combustion != 0)
    }, logical(1)),
    stop("build_topia(techs = ): unknown keyword \"", kw, "\". Built: ",
         "\"vre\" (declares a weather series), \"thermal\" (burns its ",
         "input).", call. = FALSE))
  names(tech)[hit]
}

# Resolve `techs` / `modules` to the names they keep, or NULL for "all".
#
# A selection is either all positive or all negative; mixing them has no
# meaning that is not ambiguous, so it is refused rather than guessed.
#' @noRd
.tb_select <- function(x, universe, arg, expand = identity,
                       call = "build_topia", have = "TOPIA has") {
  if (is.null(x)) return(NULL)
  x <- as.character(x)
  neg <- startsWith(x, "-")
  if (any(neg) && !all(neg)) {
    stop(call, "(", arg, " = ): keep some or drop some, not both -- ",
         "got ", paste(x, collapse = ", "), ".", call. = FALSE)
  }
  bare <- sub("^-", "", x)
  named <- unique(unlist(lapply(bare, expand), use.names = FALSE))
  unknown <- setdiff(named, universe)
  if (length(unknown)) {
    stop(call, "(", arg, " = ): unknown ", arg, " ",
         paste(unknown, collapse = ", "), ". ", have, ": ",
         paste(universe, collapse = ", "), ".", call. = FALSE)
  }
  if (all(neg)) setdiff(universe, named) else named
}

# Everything that is still reachable, to a fixpoint.
#
# Dropping a process orphans whatever existed only to feed it, and the orphans
# orphan more: drop every coal burner and `SUP_COA`, `IMP_COA`, the coal
# corridors and the commodity `COA` itself all have nothing left to do. Doing
# that by hand is where a hand-cut kit ends up with a plant and no fuel, or a
# commodity nothing balances.
#' @noRd
.tb_closure <- function(ob, keep) {
  repeat {
    k <- ob[keep]
    # Who REALLY takes a commodity out of the system and who really puts one
    # in. A storage and a corridor do neither: one time-shifts, the other
    # moves. Counting them makes a commodity keep itself alive -- `STG_H2`
    # both consumes and produces `H2`, a coal corridor sits on both ends of
    # `COA` -- and that cycle props up a supply whose last real consumer is
    # gone, which is how a kit ends up with a fuel nothing burns. A storage
    # that converts is a plant and counts as one.
    real <- Filter(function(o)
      .tb_is_plant(o) || methods::is(o, "demand") ||
      methods::is(o, "supply") || methods::is(o, "import") ||
      methods::is(o, "export"), k)
    consumed <- unique(unlist(lapply(real, .tb_in), use.names = FALSE))
    produced <- unique(unlist(lapply(real, .tb_out), use.names = FALSE))
    # A commodity is reachable through its EMISSIONS too, and that is the only
    # way `CO2` is reachable at all: nothing takes it in or puts it out, it is
    # declared on `COA` and `GAS` as `@emis`. Judged on flows alone it looks
    # orphaned, and dropping it takes the carbon cap and the tax with it.
    wanted <- unique(c(
      unlist(lapply(
        Filter(function(o) !methods::is(o, "commodity") &&
                           !methods::is(o, "weather"), k),
        .tb_touches), use.names = FALSE),
      unlist(lapply(k, function(o) .tb_vals(o, "emis", "comm")),
             use.names = FALSE)))
    wref <- unique(unlist(lapply(k, .tb_wrefs), use.names = FALSE))

    drop <- character(0)
    for (nm in keep) {
      o <- ob[[nm]]
      own <- .tb_own(o)
      gone <- if (methods::is(o, "supply") || methods::is(o, "import")) {
        !any(own %in% consumed)          # a source for something nothing takes
      } else if (methods::is(o, "export")) {
        !any(own %in% produced)          # a sink for something nothing makes
      } else if (methods::is(o, "trade")) {
        !any(own %in% consumed) || !any(own %in% produced)
      } else if (.tb_converts(o)) {
        FALSE                            # a plant, like a technology
      } else if (methods::is(o, "storage")) {
        c2 <- .tb_vals(o, "input", "comm")
        !any(c2 %in% consumed) || !any(c2 %in% produced)
      } else if (methods::is(o, "weather")) {
        !nm %in% wref
      } else if (methods::is(o, "commodity")) {
        !nm %in% wanted
      } else FALSE
      if (gone) drop <- c(drop, nm)
    }
    if (!length(drop)) break
    keep <- setdiff(keep, drop)
  }
  keep
}

# Every character value an object holds, however deep.
#
# A constraint keeps its terms nested -- `@lhs` is a list of terms, each a
# list whose `for.sum` is another list naming the processes summed over -- so
# a one-level scan never sees `H2PEM` and the lever survives a selection that
# removed it. `unique()` per column keeps the 315,360-row `for.each` cheap.
#' @noRd
.tb_chars <- function(x) {
  # A constraint's terms are S4 `summand` objects, and `is.list()` is FALSE
  # for S4 -- recursion that does not say so stops at the term and never sees
  # the processes it sums over.
  if (isS4(x)) {
    return(unique(unlist(lapply(methods::slotNames(x), function(sl)
      .tb_chars(tryCatch(methods::slot(x, sl), error = function(e) NULL))),
      use.names = FALSE)))
  }
  if (is.data.frame(x)) {
    cc <- Filter(function(z) is.character(z) || is.factor(z), as.list(x))
    return(unique(unlist(lapply(cc, function(z) unique(as.character(z))),
                         use.names = FALSE)))
  }
  if (is.list(x)) {
    return(unique(unlist(lapply(x, .tb_chars), use.names = FALSE)))
  }
  if (is.character(x) || is.factor(x)) return(unique(as.character(x)))
  character(0)
}

# A lever naming a process that is gone cannot be honoured.
#
# `GREEN_H2` sums over `H2PEM` and the renewable plants by name; with any of
# them dropped the constraint references a process the model does not declare
# and the model is refused before it is ever interpolated. The lever goes
# with them, and says so.
#' @noRd
.tb_drop_levers <- function(lv, gone, quiet) {
  if (!length(gone) || !length(lv)) return(lv)
  hits <- vapply(lv, function(o) {
    vals <- unique(unlist(lapply(methods::slotNames(o), function(sl)
      .tb_chars(tryCatch(methods::slot(o, sl), error = function(e) NULL))),
      use.names = FALSE))
    any(gone %in% vals)
  }, logical(1))
  if (any(hits)) {
    .tb_note("dropped", "levers ", paste(names(lv)[hits], collapse = ", "),
             " (name a process that is gone)")
  }
  lv[!hits]
}

# --- time ------------------------------------------------------------------ #

# A calendar by name, from TOPIA's own two or from the shipped catalogue.
#' @noRd
.tb_resolve_calendar <- function(x, ds) {
  if (methods::is(x, "calendar")) return(.upgrade_calendar(x))
  if (is.list(x)) {
    stop("build_topia(calendar = ) does not take a per-milestone list yet. ",
         "Build the model and use `setCalendar(mod, cal, years = )`, which ",
         "is what that form would call.", call. = FALSE)
  }
  x <- as.character(x)[1]
  cal <- .upgrade_calendar(
    ds$modules$calendars[[x]] %||% energyRt::en_calendars[[x]])
  if (is.null(cal)) {
    stop("build_topia(calendar = ): unknown calendar \"", x, "\". TOPIA ",
         "ships ", paste(names(ds$modules$calendars), collapse = ", "),
         "; the catalogue adds ",
         paste(setdiff(names(energyRt::en_calendars),
                       names(ds$modules$calendars)), collapse = ", "), ".",
         call. = FALSE)
  }
  cal
}

# The timeslices a calendar carries at its finest frame -- where the measured
# series and the demand curve are keyed.
#' @noRd
.tb_leaves <- function(cal) {
  tf <- cal@timeframes
  as.character(tf[[length(tf)]])
}

# Re-key the series and the demand curve onto a cheaper calendar.
#
# Only a SAMPLE of the model calendar is accepted -- one whose timeslices are
# a subset of its own. That is not a restriction invented here: the measured
# wind and solar grades exist on `d365_h24` and its samples alone, and a
# calendar with its own timeslice names (`s4_h24`, a typical-day calendar with
# no series at all) would leave every clustered technology with no weather row
# and running unbounded. Refusing is the point; the silent version of this is
# a renewable fleet with no ceiling.
#
# Nothing is authored: the shipped objects are kept and their data slot is
# replaced with the rows that survive, so a weather series keeps its name, its
# units and its timeframe.
#' @noRd
.tb_retime <- function(ob, cal, model_cal, quiet) {
  if (identical(cal@name, model_cal@name)) return(ob)
  leaf <- .tb_leaves(cal)
  full <- .tb_leaves(model_cal)
  if (!all(leaf %in% full)) {
    stop("build_topia(calendar = \"", cal@name, "\"): its timeslices are ",
         "not a sample of \"", model_cal@name, "\"'s, so the shipped series ",
         "do not match it. ", sum(!leaf %in% full), " of ", length(leaf),
         " are unknown (e.g. ",
         paste(utils::head(setdiff(leaf, full), 3), collapse = ", "),
         "). Samples of the hourly year -- ",
         paste(grep("^d365_h24", names(energyRt::en_calendars), value = TRUE),
               collapse = ", "),
         " -- keep the parent's timeslice names and do match.",
         call. = FALSE)
  }
  # what a full year of the parent calendar carries, to hold the totals fixed
  wfull <- as.data.frame(model_cal@timeslice_share)
  wsamp <- as.data.frame(cal@timeslice_share)
  wf <- stats::setNames(wfull$weight, as.character(wfull$timeslice))
  ws <- stats::setNames(wsamp$weight, as.character(wsamp$timeslice))

  cut <- function(df, col) {
    if (!is.data.frame(df) || !nrow(df) || !"timeslice" %in% names(df))
      return(df)
    df[as.character(df$timeslice) %in% leaf, , drop = FALSE]
  }
  shapes <- .tb_demand_shapes(ob)
  for (nm in names(ob)) {
    o <- ob[[nm]]
    if (methods::is(o, "weather")) {
      d <- cut(o@weather)
      if (!nrow(d)) {
        stop("build_topia(calendar = \"", cal@name, "\"): the series \"", nm,
             "\" has no row left on it.", call. = FALSE)
      }
      if (nm %in% shapes) {
        # a demand's shape: its weighted sum over the year is what the annual
        # energy rests on, so it is held per region and weather year
        f <- o@weather
        key <- function(x) paste(x$region, x$year,
                                 if (is.null(x$wyear)) NA else x$wyear,
                                 sep = "\r")
        tot <- tapply(f$wval * wf[as.character(f$timeslice)], key(f), sum)
        cur <- tapply(d$wval * ws[as.character(d$timeslice)], key(d), sum)
        r <- as.numeric(tot[key(d)]) / as.numeric(cur[key(d)])
        r[!is.finite(r)] <- 1
        d$wval <- d$wval * r
      }
      o@weather <- d
      ob[[nm]] <- o
    } else if (methods::is(o, "demand")) {
      d <- o@demand
      # a table naming no timeslice is a level and holds on any calendar
      if (is.data.frame(d) && nrow(d) && "timeslice" %in% names(d) &&
          !all(is.na(d$timeslice))) {
        # The annual energy is held FIXED: a sample is a cheaper view of the
        # same year, not a smaller year, and cases are only comparable if the
        # demand they must meet is the same. Scaling per (region, year) keeps
        # the shape the sample does carry.
        # a table naming no year is one shape for all of them
        yk <- function(y) ifelse(is.na(y), "(all)", as.character(y))
        key <- factor(paste(d$region, yk(d$year), sep = "\r"))
        tot <- tapply(d$demand * wf[as.character(d$timeslice)], key, sum)
        dc <- cut(d)
        if (!nrow(dc)) {
          stop("build_topia(calendar = \"", cal@name, "\"): \"", nm,
               "\" has no row left on it.", call. = FALSE)
        }
        keyc <- factor(paste(dc$region, yk(dc$year), sep = "\r"),
                       levels = levels(key))
        cur <- tapply(dc$demand * ws[as.character(dc$timeslice)], keyc, sum)
        f <- as.numeric(tot[as.character(keyc)]) /
             as.numeric(cur[as.character(keyc)])
        f[!is.finite(f)] <- 1
        dc$demand <- dc$demand * f
        o@demand <- dc
        ob[[nm]] <- o
      }
    }
  }
  .tb_note("calendar", length(leaf), " of ", length(full),
           " timeslices, annual energy held fixed")
  ob
}

# Weather series a demand multiplies in: the shape of its load.
#' @noRd
.tb_demand_shapes <- function(ob) {
  unique(unlist(lapply(ob, function(o) {
    if (methods::is(o, "demand")) as.character(o@weather$weather)
  }), use.names = FALSE))
}

# ---- where the series come from -------------------------------------------
#
# `weather` and `demand` take the name of a shipped dataset or a data frame
# shaped like the matching element of `topia_profiles()`, so the output of one
# is the input of the other. Nothing is authored: the frames are written into
# the shipped objects' data slots, which keeps each series' name, units and
# timeframe.
#
# A dataset NAME is fetched at the model's own calendar, so the re-timing
# below applies to it unchanged. A set that was not built for that calendar is
# refused, naming the calendars it does cover.

#' @noRd
.tb_unbind <- function(x) {
  for (k in intersect(c("region", "timeslice"), names(x))) {
    x[[k]] <- .plain_codes(x[[k]])
  }
  x
}

# A frame the caller supplies is used as given, matched to the model by its
# region and timeslice labels; code columns go on as plain strings.
#' @noRd
.tb_source <- function(x, what, regions, model_cal, ds, wyear = NULL) {
  if (is.null(x) && !is.null(wyear) && what == "weather") {
    return(topia_profiles(regions, calendar = model_cal@name,
                          wyear = wyear)[[what]])
  }
  if (is.null(x)) return(NULL)
  if (is.data.frame(x)) return(.tb_unbind(x))
  if (!is.character(x) || length(x) != 1L) {
    stop("build_topia(", what, " = ): give the name of a shipped dataset or ",
         "a data.frame shaped like topia_profiles()$", what, ".",
         call. = FALSE)
  }
  tbl <- ds[[what]]
  sets <- unique(unlist(lapply(tbl, function(v)
    unique(as.character(v$dataset))), use.names = FALSE))
  if (!x %in% sets) {
    stop("build_topia(", what, " = \"", x, "\"): TOPIA ships ",
         paste0("\"", sets, "\"", collapse = ", "), ".", call. = FALSE)
  }
  have <- .topia_calendars(tbl, x)
  if (!model_cal@name %in% have) {
    stop("build_topia(", what, " = \"", x, "\"): that set is built for ",
         paste0("\"", have, "\"", collapse = ", "), ", not for the model's ",
         "calendar \"", model_cal@name, "\", so its timeslices do not match ",
         "the shipped objects. Pass the frame itself to use it.",
         call. = FALSE)
  }
  topia_profiles(regions, calendar = model_cal@name, dataset = x,
                 wyear = if (is.null(wyear)) 2025 else wyear)[[what]]
}

# Replace the weather series and the demand curve in place.
#
# A weather frame must cover every (cluster, region) pair the object's roster
# declares: a clustered technology left with no weather row runs unbounded,
# which no later step can see.
#
# A demand frame carrying `load` is a relative shape and is scaled to the
# annual energy the shipped object already holds, per region and year. One
# carrying `demand` is taken as given. The invariant is
# `sum(demand * weight) = annual` -- WEIGHT, not share: share is the fraction
# of the year one occurrence covers and is the same on every calendar.
#' @noRd
.tb_reprofile <- function(ob, w, d, model_cal, quiet) {
  if (is.null(w) && is.null(d)) return(ob)
  tsh <- as.data.frame(model_cal@timeslice_share)
  wt <- stats::setNames(tsh$weight, as.character(tsh$timeslice))
  cls <- vapply(ob, function(x) class(x)[1], character(1))

  if (!is.null(w)) {
    need <- c("resource", "region", "timeslice", "wval")
    if (!all(need %in% names(w))) {
      stop("build_topia(weather = ): the frame needs columns ",
           paste(need, collapse = ", "), "; missing ",
           paste(setdiff(need, names(w)), collapse = ", "), ".",
           call. = FALSE)
    }
    if (is.null(w$cluster)) w$cluster <- NA_character_
    unknown <- setdiff(unique(as.character(w$timeslice)), names(wt))
    if (length(unknown)) {
      stop("build_topia(weather = ): ", length(unknown), " timeslice(s) are ",
           "not in the model's calendar \"", model_cal@name, "\" (e.g. ",
           paste(utils::head(unknown, 3), collapse = ", "), ").",
           call. = FALSE)
    }
    for (nm in names(ob)[cls == "weather"]) {
      src <- w[as.character(w$resource) == nm, , drop = FALSE]
      if (!nrow(src)) next
      rost <- ob[[nm]]@cluster
      if (nrow(rost)) {
        want <- paste(rost$cluster, rost$region)
        got <- paste(as.character(src$cluster), as.character(src$region))
        miss <- setdiff(want, got)
        if (length(miss)) {
          stop("build_topia(weather = ): \"", nm, "\" declares ",
               nrow(rost), " (cluster, region) pair(s) and the frame covers ",
               nrow(rost) - length(miss), ". Missing e.g. ",
               paste(utils::head(miss, 3), collapse = "; "),
               ". A set without grades needs `clusters = FALSE`.",
               call. = FALSE)
        }
      }
      src$year <- if (is.null(src$year)) NA_integer_ else src$year
      ob[[nm]]@weather <-
        src[, c("cluster", if (!is.null(src$wyear)) "wyear", "region", "year",
                "timeslice", "wval")]
    }
    .tb_note("changed", "weather replaced: ", nrow(w), " rows")
  }

  if (!is.null(d)) {
    dn <- names(ob)[cls == "demand"]
    for (nm in dn) {
      o <- ob[[nm]]
      cur <- o@demand
      src <- d
      if (!all(c("region", "timeslice") %in% names(src))) {
        stop("build_topia(demand = ): the frame needs columns region, ",
             "timeslice and either load (a relative shape) or demand.",
             call. = FALSE)
      }
      unknown <- setdiff(unique(as.character(src$timeslice)), names(wt))
      if (length(unknown)) {
        stop("build_topia(demand = ): ", length(unknown), " timeslice(s) are ",
             "not in the model's calendar \"", model_cal@name, "\" (e.g. ",
             paste(utils::head(unknown, 3), collapse = ", "), ").",
             call. = FALSE)
      }
      shp <- as.character(o@weather$weather)
      if (!is.null(src$load) && length(shp)) {
        # the shape lives in the weather series the demand multiplies in,
        # relative to the average hour; the table keeps the level
        wts <- wt[as.character(src$timeslice)]
        mu <- tapply(src$load * wts, as.character(src$region), sum) /
          tapply(wts, as.character(src$region), sum)
        for (sn in shp) {
          ob[[sn]]@weather <- data.frame(
            cluster = NA_character_, region = as.character(src$region),
            year = NA_integer_, timeslice = as.character(src$timeslice),
            wval = src$load / as.numeric(mu[as.character(src$region)]),
            stringsAsFactors = FALSE)
        }
        next
      }
      if (!is.null(src$load)) {
        # a table naming no year is one shape for all of them
        yk <- function(y) ifelse(is.na(y), "(all)", as.character(y))
        ann <- tapply(cur$demand * wt[as.character(cur$timeslice)],
                      list(as.character(cur$region), yk(cur$year)), sum)
        den <- tapply(src$load * wt[as.character(src$timeslice)],
                      as.character(src$region), sum)
        yrs <- unique(cur$year)
        yrs <- c(sort(yrs), if (anyNA(yrs)) NA_integer_)
        src <- do.call(rbind, lapply(yrs, function(y) {
          r <- as.character(src$region)
          data.frame(region = r, year = y, timeslice = as.character(src$timeslice),
                     demand = as.numeric(ann[cbind(r, yk(y))]) *
                       src$load / as.numeric(den[r]),
                     stringsAsFactors = FALSE)
        }))
      } else if (is.null(src$demand)) {
        stop("build_topia(demand = ): the frame carries neither `load` ",
             "(a relative shape) nor `demand`.", call. = FALSE)
      }
      if (is.null(src$year)) src$year <- sort(unique(cur$year))[1]
      if (is.null(src$cluster)) src$cluster <- NA_character_
      o@demand <- src[, c("cluster", "region", "year", "timeslice", "demand")]
      # a table given in full carries its own shape
      o@weather <- o@weather[0, , drop = FALSE]
      ob[[nm]] <- o
    }
    .tb_note("changed", "demand replaced: ", nrow(d),
             " rows, annual energy per region held fixed")
  }
  ob
}

# ---- capping the vintages -------------------------------------------------- #
#
# A vintage is a separately investable cohort that keeps its build year's
# characteristics for its whole life. Disjoint INVESTMENT windows do not make
# that cheap: the hourly variables are indexed on the OPERATING span, so every
# cohort still alive in a year carries its own `vTechAct` / `vTechOut` per
# region, year and timeslice. Measured on the shipped model at 101 slices,
# EWIN's hourly rows run 1,632 / 3,264 / 3,264 / 4,896 over the four
# milestones where one un-vintaged member would hold 1,632 throughout, and
# collapsing every cohort takes the whole model's gating-map rows down by 22%.
# That is what this buys. Clusters, a fixed partition present in every year,
# are worth a third of it.
#
# The merge arithmetic is each column's declared SPACE recast rule
# (`.get_recast_rule()`, generated from `data-raw/parameters.yml`). That is
# the axis to read: on it a quantity is `sum` and a rate is `weighted_mean`,
# which is what merging cohorts asks for, whereas the TIME axis declares
# nothing as `sum` because a timeslice value is a rate. So `capacity` adds up,
# `invcost` / `fixom` / `*eff` / `duration` average by capacity, and a `copy`
# column must already agree.
#
# Two things the rule table cannot answer, decided here:
#
#   * the `@vintage` slot's own `start` / `end` / `olife` are declared `copy`,
#     which can only refuse -- cohorts differ there by construction. Merging
#     windows takes the UNION: `start` the earliest, `end` the latest (`NA`,
#     meaning unbounded, wins over any year), `olife` the capacity-weighted
#     mean, rounded.
#   * `k > 1` splits the ordered vintages into `k` contiguous blocks and
#     merges within each, labelling a block by its earliest year. Vintages are
#     ordered in time, so blocks are the partition; there is nothing to
#     cluster, which is why this needs no silhouette, unlike `max_clusters` in
#     `aggregate_model_regions()`.
#
# `k = 1` relabels to `NA`, not to one named year: a single row labelled
# "2030" still mints `ESOL_VIN2030_CL01` at interpolation and saves nothing.
# An un-vintaged member is one whose `@vintage` carries a single `NA` row.

# Key columns are matched, not merged. Everything else must carry a declared
# rule, and an undeclared column is refused only when it actually has to
# merge -- `technology@weather`'s `waf*` bounds have no declaration and no
# per-vintage rows in the shipped model, so they are carried.
#' @noRd
.TB_AX_KEYS <- c("vintage", "cluster", "region", "year", "timeslice",
                  "comm", "acomm", "weather", "unit", "transform", "group",
                  "tier", "src", "dst", "order")

# An object's `@vintage` rows that actually name a vintage.
#' @noRd
.tb_vin_table <- function(o) {
  if (!"vintage" %in% methods::slotNames(o)) return(data.frame())
  d <- tryCatch(methods::slot(o, "vintage"), error = function(e) NULL)
  if (!is.data.frame(d) || !nrow(d) || !"vintage" %in% names(d)) {
    return(data.frame())
  }
  d[!is.na(d$vintage), , drop = FALSE]
}

# `max_vintages = 2` or `list(EWIN = 2, all = 1)`, the key shape
# `max_clusters` uses. Returns one cap per vintaged object, or an empty list
# when nothing was asked.
#' @noRd
.tb_vin_spec <- function(max_vintages, ob) {
  if (is.null(max_vintages)) return(list())
  nvin <- vapply(ob, function(o) {
    length(unique(as.character(.tb_vin_table(o)$vintage)))
  }, integer(1))
  vin <- names(nvin)[nvin > 1L]
  mk <- function(v) {
    if (!is.numeric(v) || length(v) != 1L || is.na(v) || v < 1 ||
        v != round(v)) {
      stop("build_topia(max_vintages = ): a cap must be one whole number ",
           ">= 1, per process. Got: ", .tb_chars(v), ".", call. = FALSE)
    }
    as.integer(v)
  }
  if (!is.list(max_vintages)) {
    return(stats::setNames(rep(list(mk(max_vintages)), length(vin)), vin))
  }
  nms <- names(max_vintages)
  if (!length(max_vintages) || is.null(nms) || any(!nzchar(nms))) {
    stop("build_topia(max_vintages = ): every entry of a list must be ",
         "named, by process or \"all\".", call. = FALSE)
  }
  out <- list()
  if ("all" %in% nms) {
    out <- stats::setNames(rep(list(mk(max_vintages[["all"]])), length(vin)),
                           vin)
  }
  for (g in setdiff(nms, "all")) {
    if (!g %in% names(ob)) {
      stop("build_topia(max_vintages = ) names \"", g, "\", which is not a ",
           "process of this model.", call. = FALSE)
    }
    if (!g %in% vin) {
      stop("build_topia(max_vintages = ) names \"", g, "\", which declares ",
           "no vintages to cap. Vintaged here: ",
           paste(vin, collapse = ", "), ".", call. = FALSE)
    }
    out[[g]] <- mk(max_vintages[[g]])
  }
  out
}

# Old label -> new label, from contiguous blocks of the ordered vintages.
# NULL when the cap is not binding.
#' @noRd
.tb_vin_map <- function(labels, k) {
  u <- unique(as.character(labels))
  num <- suppressWarnings(as.numeric(u))
  u <- if (anyNA(num)) sort(u) else u[order(num)]
  if (k >= length(u)) return(NULL)
  if (k == 1L) return(stats::setNames(rep(NA_character_, length(u)), u))
  blk <- as.integer(cut(seq_along(u), breaks = k, labels = FALSE))
  new <- vapply(blk, function(b) u[which(blk == b)[1]], character(1))
  stats::setNames(new, u)
}

# One capacity-ish weight per vintage, for every `weighted_mean`. `NA` where
# the cohort declares no fleet, which is the normal case for an INVESTABLE
# vintage -- only a stock cohort carries capacity rows.
#
# That asymmetry is why a weight is used only when EVERY merged cohort has
# one. Measured on the shipped model: `ESOL`'s 2015 cohort holds 12 GW of
# stock while 2030 and 2045 hold none, so a capacity weight gave the merged
# `invcost` the 2015 value of 650 -- the oldest and dearest cohort -- and
# priced all new solar at it, discarding 450 and 350 entirely. A partial
# weight is not an average. Where any cohort is unweighted they weigh the
# same.
#' @noRd
.tb_vin_weights <- function(o, labels) {
  w <- stats::setNames(rep(NA_real_, length(labels)), labels)
  d <- tryCatch(methods::slot(o, "capacity"), error = function(e) NULL)
  if (is.data.frame(d) && nrow(d) && "vintage" %in% names(d)) {
    cc <- intersect(c("stock", "out.stock", "stg.stock", "cap.up",
                      "out.cap.up", "stg.cap.up"), names(d))
    for (v in labels) {
      x <- d[!is.na(d$vintage) & as.character(d$vintage) == v, , drop = FALSE]
      if (!nrow(x) || !length(cc)) next
      for (c0 in cc) {
        s <- suppressWarnings(sum(as.numeric(x[[c0]]), na.rm = TRUE))
        if (is.finite(s) && s > 0) { w[[v]] <- s; break }
      }
    }
  }
  w[!is.na(w) & w <= 0] <- NA_real_
  w
}

# One rule, one column, one group. Shared by both variant axes.
#' @noRd
.tb_ax_apply <- function(x, rule, w, what) {
  if (!is.numeric(x)) {
    u <- unique(x[!is.na(x)])
    if (length(u) > 1L) {
      stop("build_topia(): ", what, " merges members that ",
           "disagree (", paste(utils::head(as.character(u), 4),
                               collapse = ", "),
           ") and is not numeric, so there is nothing to average.",
           call. = FALSE)
    }
    return(if (length(u)) u[1] else x[1])
  }
  ok <- !is.na(x)
  if (!any(ok)) return(x[1])
  switch(rule,
    # A quantity declared for some cohorts and not others totals the declared
    # ones: an undeclared stock is no stock. On a ceiling that is the tighter
    # reading, and it is the one a cap should take.
    sum = sum(x[ok]),
    mean = mean(x[ok]),
    weighted_mean = {
      ww <- w[ok]
      if (!length(ww) || anyNA(ww) || !is.finite(sum(ww)) || sum(ww) <= 0) {
        mean(x[ok])
      } else sum(x[ok] * ww) / sum(ww)
    },
    copy = {
      u <- unique(x[ok])
      if (length(u) > 1L) {
        stop("build_topia(): ", what, " is declared `copy` but the ",
             "merged members disagree (",
             paste(signif(u, 6), collapse = ", "), "). A `copy` column ",
             "has no merge arithmetic: merge fewer members, or equalise ",
             "it in the model.", call. = FALSE)
      }
      u[1]
    },
    stop("build_topia(): ", what, " is declared `", rule,
         "`, which has no merge arithmetic along a variant axis.",
         call. = FALSE)
  )
}

# One data slot, relabelled and merged. Rows already generic (`vintage` NA)
# take part in the group-by rather than being set aside, so the result can
# never carry two rows with one key -- which is what would break
# interpolation.
#' @noRd
.tb_ax_slot <- function(d, cls, sl, axis, map, wrow, nm) {
  cn <- names(d)
  old <- as.character(d[[axis]])
  d[[axis]] <- ifelse(is.na(old), NA_character_, unname(map[old]))
  keys <- intersect(.TB_AX_KEYS, cn)
  vals <- setdiff(cn, keys)
  gid <- if (length(keys)) {
    do.call(paste, c(lapply(d[keys], as.character), list(sep = "|")))
  } else rep("1", nrow(d))
  if (!anyDuplicated(gid) || !length(vals)) return(d)
  rule <- .get_recast_rule(cls, sl, vals, axis = "space")
  sp <- split(seq_len(nrow(d)), gid)
  out <- d[vapply(sp, function(i) i[1], integer(1)), , drop = FALSE]
  for (j in seq_along(sp)) {
    i <- sp[[j]]
    if (length(i) == 1L) next
    for (v in vals) {
      x <- d[[v]][i]
      if (all(is.na(x))) next
      r <- rule[[v]]
      if (is.na(r)) {
        stop("build_topia(): ", nm, "@", sl, "$", v,
             " has to merge ", length(i), " members and carries no declared ",
             "recast rule, so there is no arithmetic for it. Declare one in ",
             "data-raw/parameters.yml, or merge fewer members.",
             call. = FALSE)
      }
      out[[v]][j] <- .tb_ax_apply(x, r, wrow[i], paste0(nm, "@", sl, "$", v))
    }
  }
  rownames(out) <- NULL
  out
}

# The `@vintage` slot: the union of the windows it merges.
#' @noRd
.tb_vin_window <- function(d, map, w) {
  old <- as.character(d$vintage)
  d$vintage <- ifelse(is.na(old), NA_character_, unname(map[old]))
  keys <- intersect(c("vintage", "cluster", "region"), names(d))
  gid <- do.call(paste, c(lapply(d[keys], as.character), list(sep = "|")))
  sp <- split(seq_len(nrow(d)), gid)
  out <- d[vapply(sp, function(i) i[1], integer(1)), , drop = FALSE]
  for (j in seq_along(sp)) {
    i <- sp[[j]]
    if (length(i) == 1L) next
    # `NA` is unbounded, and unbounded wins at either end.
    if ("start" %in% names(d)) {
      out$start[j] <- if (anyNA(d$start[i])) d$start[NA_integer_][1] else {
        min(d$start[i])
      }
    }
    if ("end" %in% names(d)) {
      out$end[j] <- if (anyNA(d$end[i])) d$end[NA_integer_][1] else {
        max(d$end[i])
      }
    }
    if ("olife" %in% names(d)) {
      x <- d$olife[i]
      out$olife[j] <- if (all(is.na(x))) x[1] else {
        round(.tb_ax_apply(x, "weighted_mean", unname(w[old[i]]),
                            "@vintage$olife"))
      }
    }
  }
  rownames(out) <- NULL
  out
}

# The driver: every vintaged object the spec names, capped in place.
#' @noRd
.tb_vin_cap <- function(ob, spec, quiet) {
  said <- character(0)
  for (nm in names(spec)) {
    o <- ob[[nm]]
    cls <- class(o)[1]
    labels <- unique(as.character(.tb_vin_table(o)$vintage))
    map <- .tb_vin_map(labels, spec[[nm]])
    if (is.null(map)) next
    w <- .tb_vin_weights(o, labels)
    for (sl in methods::slotNames(o)) {
      d <- tryCatch(methods::slot(o, sl), error = function(e) NULL)
      if (!is.data.frame(d) || !nrow(d) || !"vintage" %in% names(d)) next
      methods::slot(o, sl) <- if (identical(sl, "vintage")) {
        .tb_vin_window(d, map, w)
      } else {
        .tb_ax_slot(d, cls, sl, "vintage", map,
                    unname(w[as.character(d$vintage)]), nm)
      }
    }
    ob[[nm]] <- o
    said <- c(said, paste0(nm, " ", length(labels), "->",
                           length(unique(map))))
  }
  if (length(said)) {
    .tb_note("changed", "vintages capped: ", paste(said, collapse = ", "))
  }
  ob
}

# ---- dropping the weather clusters ----------------------------------------- #
#
# A cluster is a parallel sub-process -- a resource class, a fleet type -- with
# its own series, ceiling and costs. Unlike a vintage it does not accumulate:
# it is a fixed partition of each region, present in every year, so it
# multiplies the hourly columns once and never grows. Collapsing it is
# therefore worth about a third of what a vintage cap is worth, and is here
# for the simplest-possible TOPIA rather than for speed alone.
#
# WHICH clusters, read off the model instead of named: the labels of a
# clustered `weather` object, within its own chain -- the series, the process
# that reads it, and the land pool and land supply behind that process
# (`.agg_wx_closure()`). On the shipped model the chains are `WWIN`, `EWIN`,
# `LANDW`, `RES_LANDW` and `WSOL`, `ESOL`. Labels are compared inside a chain
# only: `01` is the exposed coast for wind and the fixed tilt for solar.
#
# What it deliberately LEAVES: `SUP_COA` / `SUP_GAS` / `SUP_BIO`'s `S1`/`S2`
# /`S3`. Those are a supply cost curve, not weather -- open cast, shallow
# seam, deep seam, each with its own price -- and flattening them would
# remove the fuel-price ladder the scenarios turn on while looking like a
# simplification of the renewables.
#
# The arithmetic is the same declared space rule as the vintage cap, so
# `RES_LANDW@supply$ava.up` sums (the region keeps all its land) while
# `WWIN@weather$wval` and `EWIN@aeff$cap2ainp` average. The `@cluster` roster
# is emptied rather than merged: an un-clustered object declares no roster at
# all, which is what `ECOA` looks like.

# The cluster labels any weather series is declared on.
#' @noRd
.tb_cl_weather_labels <- function(ob) {
  out <- character(0)
  for (o in ob) {
    if (!methods::is(o, "weather")) next
    for (sl in c("cluster", "weather")) {
      d <- tryCatch(methods::slot(o, sl), error = function(e) NULL)
      if (!is.data.frame(d) || !nrow(d) || !"cluster" %in% names(d)) next
      out <- c(out, as.character(d$cluster))
    }
  }
  unique(out[!is.na(out) & nzchar(out)])
}

# One weight per `(cluster, region)`: the potential or the fleet declared for
# it anywhere in the chain, which is what makes a merged series a
# resource-weighted average rather than a plain mean of grades of very
# unequal size. On the shipped model R01 carries 200 units of `01` land and
# 130 of `02`, so its merged wind series is (200 `01` + 130 `02`) / 330.
#' @noRd
.tb_cl_weights <- function(ob) {
  cell <- function(sl, cols) {
    acc <- list()
    for (o in ob) {
      d <- tryCatch(methods::slot(o, sl), error = function(e) NULL)
      if (!is.data.frame(d) || !nrow(d) || !"cluster" %in% names(d)) next
      cc <- intersect(cols, names(d))
      if (!length(cc)) next
      rg <- if ("region" %in% names(d)) as.character(d$region) else
        rep(NA_character_, nrow(d))
      k <- paste(as.character(d$cluster), rg, sep = "|")
      v <- suppressWarnings(as.numeric(d[[cc[1]]]))
      ok <- !is.na(v) & is.finite(v) & v > 0
      for (i in which(ok)) acc[[k[i]]] <- c(acc[[k[i]]], v[i])
    }
    # the mean, not the sum: a potential repeated over years is one potential
    vapply(acc, mean, numeric(1))
  }
  pot <- cell("supply", c("ava.up", "ava.fx"))
  # The fleet is only a fallback, and the two are never added: a land area and
  # a capacity in GW are different quantities, and summing them made R01's
  # merged wind series 0.962949 where its land weights give 0.962939.
  flt <- cell("capacity", c("stock", "cap.up", "out.stock", "stg.stock"))
  c(pot, flt[setdiff(names(flt), names(pot))])
}

# The weight of one row, from its own cluster and region: the cell's weight
# when both are known, else the cluster's total across regions, else NA so
# `.tb_ax_apply()` falls back to equal weights.
#' @noRd
.tb_cl_row_weight <- function(cl, rg, wt) {
  if (!length(wt)) return(rep(NA_real_, length(cl)))
  key <- paste(cl, rg, sep = "|")
  w <- unname(wt[key])
  nm <- names(wt)
  pre <- sub("\\|.*$", "", nm)
  for (i in which(is.na(w))) {
    if (is.na(cl[i])) next
    j <- pre == cl[i]
    if (any(j)) w[i] <- sum(wt[j])
  }
  w
}

# Every weather-driven cluster collapsed to one member per resource and
# region.
#' @noRd
.tb_cl_drop <- function(ob, quiet) {
  labs <- list()
  wts <- list()
  for (nm in names(ob)) {
    if (nm %in% names(labs) || !methods::is(ob[[nm]], "weather")) next
    if (!length(.tb_cl_weather_labels(ob[nm]))) next
    chain <- .agg_wx_closure(ob, nm)
    labs[chain] <- list(.tb_cl_weather_labels(ob[chain]))
    wts[chain] <- list(.tb_cl_weights(ob[chain]))
  }
  if (!length(labs)) return(ob)
  said <- character(0)
  for (nm in intersect(names(ob), names(labs))) {
    o <- ob[[nm]]
    wt <- wts[[nm]]
    cls <- class(o)[1]
    # every cluster this object declares; it is collapsed only when all of
    # them are weather's, so a supply cost curve is never touched
    own <- character(0)
    for (sl in methods::slotNames(o)) {
      d <- tryCatch(methods::slot(o, sl), error = function(e) NULL)
      if (!is.data.frame(d) || !nrow(d) || !"cluster" %in% names(d)) next
      own <- c(own, as.character(d$cluster))
    }
    own <- unique(own[!is.na(own) & nzchar(own)])
    if (!length(own) || !all(own %in% labs[[nm]])) next
    map <- stats::setNames(rep(NA_character_, length(own)), own)
    for (sl in methods::slotNames(o)) {
      d <- tryCatch(methods::slot(o, sl), error = function(e) NULL)
      if (!is.data.frame(d) || !nrow(d) || !"cluster" %in% names(d)) next
      if (identical(sl, "cluster")) {
        # the roster goes: one member per region is no partition at all
        methods::slot(o, sl) <- d[0, , drop = FALSE]
        next
      }
      rg <- if ("region" %in% names(d)) as.character(d$region) else
        rep(NA_character_, nrow(d))
      w <- .tb_cl_row_weight(as.character(d$cluster), rg, wt)
      methods::slot(o, sl) <- .tb_ax_slot(d, cls, sl, "cluster", map, w, nm)
    }
    ob[[nm]] <- o
    said <- c(said, paste0(nm, " ", length(own), "->1"))
  }
  if (length(said)) {
    .tb_note("changed", "clusters dropped: ", paste(said, collapse = ", "))
  }
  ob
}

# ---- pinning or freeing a storage ratio ------------------------------------ #
#
# `@duration` and `@inp2out` are the two ratios that decide a store's shape:
# energy per unit of discharge power, and charger size per unit of discharge
# power. They share one bound vocabulary -- `.fx` ties the ratio, `.lo`/`.up`
# let the model choose within a range, the bare column is shorthand for `.fx`
# -- so one implementation serves both.
#
# "free" is written as an open range, so that the object says it; an empty slot
# links nothing either.
#
# The unit of `duration` is ENERGY PER POWER in the model's own units, which
# is hours only where energy is GWh and power GW -- TOPIA's `cap2act` of 8760
# makes that so, and a PJ model would want `hours * 0.0036` instead.
#
# The shipped model pins both: `STG_ELC` carries `duration.fx = 4` (a 4-hour
# battery), `STG_H2` `duration.fx = 200`, and both declare `inp2out.fx = 1`,
# so both run symmetric.
# Freeing a ratio only changes the answer where the side it sizes is priced --
# `@storage$invcost`'s `stg.invcost` for the reservoir, the charging side for
# `inp2out` -- otherwise the model has nothing to trade off and the LP is free
# to pick any value in the range.

# One spec entry per storage object: `4`, `c(0, 12)`, `"free"`, or a list
# keyed by object with an optional "all".
#' @noRd
.tb_stg_spec <- function(x, ob, arg) {
  if (is.null(x)) return(list())
  stg <- names(Filter(function(o) methods::is(o, "storage"), ob))
  ok <- function(v) {
    if (is.character(v)) {
      if (length(v) != 1L || !identical(v, "free")) {
        stop("build_topia(", arg, " = ): the only word accepted is ",
             "\"free\"; give a number to pin the ratio, or two for a range.",
             call. = FALSE)
      }
      return("free")
    }
    if (!is.numeric(v) || !length(v) %in% c(1L, 2L) || anyNA(v) ||
        any(v < 0)) {
      stop("build_topia(", arg, " = ): give one non-negative number to pin ",
           "the ratio, two for a range, or \"free\". Got: ", .tb_chars(v),
           ".", call. = FALSE)
    }
    if (length(v) == 2L && v[1] > v[2]) {
      stop("build_topia(", arg, " = ): the range is (lo, up) and ", v[1],
           " > ", v[2], ".", call. = FALSE)
    }
    v
  }
  # one value for every storage means the stores: the reservoir of a plant is
  # its site, and changes only when it is named
  every <- stg[!vapply(ob[stg], .tb_converts, logical(1))]
  if (!is.list(x)) {
    return(stats::setNames(rep(list(ok(x)), length(every)), every))
  }
  nms <- names(x)
  if (!length(x) || is.null(nms) || any(!nzchar(nms))) {
    stop("build_topia(", arg, " = ): every entry of a list must be named, ",
         "by storage or \"all\".", call. = FALSE)
  }
  out <- list()
  if ("all" %in% nms) {
    out <- stats::setNames(rep(list(ok(x[["all"]])), length(every)), every)
  }
  for (g in setdiff(nms, "all")) {
    if (!g %in% stg) {
      stop("build_topia(", arg, " = ) names \"", g, "\", which is not a ",
           "storage of this model. Storages here: ",
           paste(stg, collapse = ", "), ".", call. = FALSE)
    }
    out[[g]] <- ok(x[[g]])
  }
  out
}

# The slot rewritten to one wildcard row carrying the asked-for bound. What
# was declared is REPLACED: the argument exists to override it.
#' @noRd
.tb_stg_row <- function(d, col, v) {
  cn <- colnames(d)
  row <- stats::setNames(
    vector("list", length(cn)), cn)
  for (k in cn) row[[k]] <- if (k %in% c("vintage", "cluster", "region")) {
    NA_character_
  } else if (identical(k, "year")) NA_integer_ else NA_real_
  row <- as.data.frame(row, stringsAsFactors = FALSE)
  if (identical(v, "free")) {
    # an open range
    row[[paste0(col, ".lo")]] <- 0
  } else if (length(v) == 1L) {
    row[[paste0(col, ".fx")]] <- v
  } else {
    row[[paste0(col, ".lo")]] <- v[1]
    row[[paste0(col, ".up")]] <- v[2]
  }
  row[, cn, drop = FALSE]
}

# Every storage the spec names, its ratio pinned, ranged or freed.
#' @noRd
.tb_stg_bound <- function(ob, spec, sl, col, quiet) {
  said <- character(0)
  for (nm in names(spec)) {
    o <- ob[[nm]]
    d <- tryCatch(methods::slot(o, sl), error = function(e) NULL)
    if (!is.data.frame(d)) next
    methods::slot(o, sl) <- .tb_stg_row(d, col, spec[[nm]])
    ob[[nm]] <- o
    v <- spec[[nm]]
    said <- c(said, paste0(nm, " ", if (identical(v, "free")) "free" else
      paste(v, collapse = "-")))
  }
  if (length(said)) {
    .tb_note("changed", col, ": ", paste(said, collapse = ", "))
  }
  ob
}

# --- thermal limits ---------------------------------------------------------- #
# The shipped steam plants are bounded in every hour: nuclear runs at a fixed
# output, coal and the solid-fuel plant carry ramp times and a minimum load,
# which coal has in the base year only.
# `thermal_limits = FALSE` writes the hourly availability below in their
# place, which leaves the plants free to follow the load; the bounds summed
# over a parent timeslice (`afs`) are not touched. One entry per plant: the
# `af` columns it keeps, everything else in the slot cleared.
.TB_THERMAL_FREE <- list(ENUC = list(af.lo = 0.7), ECOA = list(), EBIO = list())

#' @noRd
.tb_thermal_free <- function(ob) {
  said <- character(0)
  for (nm in intersect(names(.TB_THERMAL_FREE), names(ob))) {
    o <- ob[[nm]]
    keep <- .TB_THERMAL_FREE[[nm]]
    d <- o@af[0, , drop = FALSE]
    if (length(keep)) {
      d[1L, ] <- NA
      for (k in names(keep)) d[[k]] <- keep[[k]]
    }
    if (identical(d, o@af)) next
    o@af <- d
    ob[[nm]] <- o
    said <- c(said, nm)
  }
  if (length(said)) {
    .tb_note("changed", "hourly limits lifted: ", paste(said, collapse = ", "))
  }
  ob
}

#' TOPIA instances, cut from the shipped model
#'
#' @description
#' The dataset ships ONE model: twelve provinces, hourly, 57 objects. This cuts
#' smaller cases from it -- one province, one zone, a sample across zones --
#' in a single call, resolving as it goes the things that are tedious and
#' error-prone to do by hand.
#'
#' @details
#' `build_topia()` authors nothing. Every object it returns was declared in
#' *TOPIA I: building the model*, which generates the shipped data files; this
#' selects from them. A technology TOPIA does not declare cannot be asked for,
#' and new processes are added to the article rather than here.
#'
#' With every argument at its default the result is `topia$modules$electricity`
#' **unchanged**, which is what `tests/testthat/test-topia-build.R` pins.
#'
#' `regions` takes codes at any geoframe. A zone code expands to the provinces
#' beneath it, so a request never cuts a zone in half by accident -- which
#' matters because `COA` and `GAS` balance at the zone, and a subset that
#' splits one is refused by [subset_model_regions()] rather than averaged.
#'
#' Selecting processes pulls a **dependency closure** behind it: drop every
#' coal burner and `COA`, `SUP_COA`, `IMP_COA` and both coal corridors go too,
#' because nothing is left to use them. A storage and a corridor are not
#' counted as consumers or producers while deciding this -- one time-shifts
#' and the other moves, so counting them lets a commodity keep itself alive
#' after its last real user is gone. The reservoir plant `STG_HYD` is counted:
#' it turns water into electricity. `CO2` is reachable only as an emission
#' declared on `COA` and `GAS`, and is kept on that basis. A lever naming a
#' process that is gone goes with it, since it would otherwise reference what
#' the model does not declare.
#'
#' A cheaper `calendar` re-keys the series and the demand curve onto it, and
#' the **annual energy is held fixed**: a sample is a cheaper view of the same
#' year, not a smaller year, and two cases are only comparable if the demand
#' they must meet is the same. Only a sample of the model calendar is
#' accepted. The measured wind and solar grades exist on `d365_h24` and its
#' samples alone, so a calendar with timeslice names of its own -- `s4_h24`,
#' a typical-day calendar no series is shipped for -- would leave every
#' clustered technology with no weather row and running unbounded.
#'
#' The two levers that carry a spatial shape are narrowed with the model:
#' `GREEN_H2`, whose `for.each` names every province, and `CO2_CAP`, whose cap
#' is a per-province allowance times the province count and so is rescaled by
#' the count kept. The volumes of `FINANCE`'s money sources are national and
#' shrink by the same count. `CT_CO2` and `EARLY_RET` have no province
#' dimension.
#'
#' `layout` chooses which of the four pictures the model is drawn on. The
#' corridor network is the SAME on all four -- fourteen corridors frozen in
#' `data-raw/topia_links.R`, not derived from any one layout -- so a layout
#' changes the map and nothing the model solves.
#'
#' @param preset one of `"full"`, `"island"` (`R01`, no wire and no domestic
#'   fuel) or `"zone"` (`Z3`, carrying the nuclear station and the reservoir).
#'   A preset expands to the arguments below and reports what it chose.
#' @param regions province codes, zone codes, the nation code, or a count for
#'   the first *n* in canonical order. `NULL` keeps all twelve.
#' @param layout `"squares"`, `"honeycomb"` (the default, and the one the
#'   shipped model carries), `"island"` or `"continent"`.
#' @param level the geoframe the model's own regions are. Only `"province"` is
#'   built so far.
#' @param techs which technologies to keep, or to drop with a leading `-`
#'   (`c("-EBIO", "-H2PEM")`). The reservoir hydropower plant `STG_HYD`, a
#'   storage that turns water into electricity, is selected here too. Two
#'   keywords are derived from the objects rather than listed: `"vre"` is a
#'   plant declaring a weather series, `"thermal"` one that burns its input.
#'   Keeps and drops cannot be mixed.
#' @param modules which of the article's nine sub-repositories to keep, or to
#'   drop with a leading `-`: `commodities`, `supply`, `weather`,
#'   `generators`, `storage`, `hydrogen`, `transmission`, `fuel_trade`,
#'   `demand`. `modules = "-hydrogen"` strips in one word the chain the
#'   article declares across three sections.
#' @param calendar a calendar name or object. It must be a **sample** of the
#'   model's own -- its timeslices a subset of `d365_h24`'s -- which every
#'   shipped sample of it is (`d365_h24_1dps`, `d365_h24_1dpm`,
#'   `d365_h24_3dpm`, `d365_h24_1wps`, `d365_h24_1wpm`). Anything else is
#'   refused, naming the slices that do not match.
#' @param horizon `"BY2025_50_by10"` (the default), `"BY2025_2050_by5"`,
#'   `"BY2025"`, or a `horizon` object.
#' @param weather,demand the name of the shipped dataset (`"sample"`) or a
#'   `data.frame` shaped like the matching element of [topia_profiles()] or
#'   [topia_simulate()] -- so the output of one is the input of the other. The
#'   frames are written into the shipped objects, which keeps each series'
#'   name, units and timeframe. A weather frame must cover every
#'   `(cluster, region)` pair the object's roster declares; a demand frame
#'   carrying `load` is a relative shape and is scaled to the annual energy
#'   the shipped object holds, one carrying `demand` is taken as given.
#'   The shape of a demand is the weather series it multiplies in (`WLOAD`),
#'   so a `load` frame is written there and the demand table keeps the level.
#' @param weatherYear,wyear the weather years of the model (`wyear` is the
#'   short name), of those [topia_profiles()]
#'   holds. `NULL` (the default) is the shipped model, on 2025. One year puts
#'   that year's wind, sun, inflow and load shape in its place; several are
#'   written into the weather objects side by side and declared on the model
#'   (`as = "model"`), or returned as the kit's `wyear` for [newModel()].
#' @param clusters `TRUE` (the default) keeps the measured grades as
#'   shipped. `FALSE` collapses every weather-driven cluster to one
#'   member per resource and region -- the wind grades and the solar
#'   types -- merging each column by its declared space rule, so the
#'   region keeps all its land and its series becomes the
#'   resource-weighted average of the grades it replaces. The fuel
#'   supply tiers are NOT touched: they are a cost curve rather than a
#'   resource class. A cluster count per family is not built yet.
#' @param max_vintages a ceiling on the number of vintages each
#'   vintaged process keeps: one whole number, or a list keyed by
#'   process with an optional `"all"` entry (`list(EWIN = 2, all = 1)`),
#'   the key shape [aggregate_model_regions()]'s `max_clusters` uses.
#'   `NULL`, the default, keeps every vintage as shipped. The ordered
#'   vintages are split into that many contiguous blocks and merged
#'   within each, by the declared space recast rule of every column --
#'   capacities add up, costs and efficiencies average by capacity -- so
#'   a cap changes the model's numbers and not only its size. `1` leaves
#'   one un-vintaged member per process, which is where the saving is:
#'   the hourly variables are indexed on a cohort's operating span, so
#'   every live vintage carries its own activity per region, year and
#'   timeslice.
#' @param storage_duration,storage_inp2out the two ratios that decide a
#'   store's shape: energy per unit of discharge power, and charger size
#'   per unit of discharge power. `NULL` (the default) keeps what the
#'   model declares -- the shipped stores pin `duration` and run
#'   symmetric. A number pins the ratio (`.fx`), two numbers give it a
#'   range for the model to choose within, and `"free"` unpins it. Each
#'   takes a list keyed by storage with an optional `"all"` entry. A single
#'   value and `"all"` leave the reservoir of `STG_HYD` as it is; name it to
#'   change it.
#'   `"free"` writes an open range.
#' @param thermal_limits `TRUE` (the default) keeps the hourly limits of the
#'   steam plants as shipped: nuclear at a fixed output, coal and the
#'   solid-fuel plant with ramp times and a minimum load, which coal has in
#'   the base year only. `FALSE` lifts them,
#'   so coal and the solid-fuel plant dispatch freely between zero and full
#'   output and nuclear between 70% and full output; the annual load-factor
#'   caps stay.
#' @param levers `TRUE` for all five, `FALSE` for none, or names.
#' @param as `"kit"` (the named list the dataset itself uses, so the two are
#'   interchangeable), `"model"` (a ready [newModel()] with the geoscale set),
#'   or `"repository"`.
#' @param quiet `TRUE` suppresses the report of what was built, whatever
#'   `verbose` says.
#' @param verbose logical; the report is a note like any other of the
#'   package, so `verbose = FALSE` and the `verbose` option silence it too.
#' @param boundary_prices passed to [subset_model_regions()] to price the
#'   corridors a subset cuts.
#' @param name the name of the model returned with `as = "model"`. Every
#'   instance is `"TOPIA"` by default; give each its own name before saving
#'   more than one to a project, where a model is stored by name.
#' @return A kit (named list), a `model`, or a `repository`.
#' @seealso [topia] for the dataset, [subset_model_regions()] and
#'   [aggregate_model_regions()] for the reduction verbs this sits beside.
#' @export
#' @examples
#' \dontrun{
#' # the shipped model, unchanged
#' identical(build_topia(), topia$modules$electricity)
#'
#' # one zone, ready to interpolate
#' mod <- build_topia("Z3", as = "model")
#'
#' # the island, by name
#' kit <- build_topia(preset = "island")
#' }
build_topia <- function(regions = NULL,
                        preset = NULL,
                        layout = "honeycomb",
                        level = "province",
                        calendar = "d365_h24",
                        horizon = "BY2025_50_by10",
                        techs = NULL,
                        modules = NULL,
                        clusters = TRUE,
                        max_vintages = NULL,
                        storage_duration = NULL,
                        storage_inp2out = NULL,
                        thermal_limits = TRUE,
                        demand = NULL,
                        weather = NULL,
                        weatherYear = NULL, wyear = NULL,
                        levers = TRUE,
                        as = c("kit", "model", "repository"),
                        boundary_prices = NULL,
                        quiet = FALSE,
                        verbose = isVerbose(),
                        name = "TOPIA") {
  as <- match.arg(as)
  wyear <- .weather_year_arg(weatherYear, wyear)
  stopifnot(is.character(name), length(name) == 1L, nzchar(name))
  verbose <- .verbose_publish(if (isTRUE(quiet)) FALSE else verbose)
  ds <- .topia_ds()
  kit <- .tb_kit()
  head <- ""
  .tb_state$notes <- list()
  on.exit(.tb_state$notes <- NULL, add = TRUE)

  # -- presets: expand and say so -------------------------------------------
  if (!is.null(preset)) {
    preset <- as.character(preset)[1]
    if (!preset %in% names(.TB_PRESETS)) {
      stop("build_topia(preset = ): unknown preset \"", preset,
           "\". Built so far: ", paste(names(.TB_PRESETS), collapse = ", "),
           ".", call. = FALSE)
    }
    args <- .TB_PRESETS[[preset]]
    given <- list(regions = regions, techs = techs)
    for (a in names(args)) {
      if (!is.null(given[[a]])) {
        stop("build_topia(): give `preset` or `", a, "`, not both -- preset ",
             "\"", preset, "\" already sets ", a, " = ",
             paste(args[[a]], collapse = ", "), ".", call. = FALSE)
      }
    }
    if (!is.null(args$regions)) regions <- args$regions
    if (!is.null(args$techs)) techs <- args$techs
    if (!is.null(args$calendar)) calendar <- args$calendar
    head <- paste0("preset \"", preset, "\"")
    if (!is.null(args$techs)) {
      .tb_note("techs", paste(args$techs, collapse = ", "))
    }
  }

  # -- not built yet, refused rather than ignored ---------------------------
  .tb_todo(!identical(level, "province"), "level",
           "coarsening to zone or nation aggregates the source tables")
  .tb_todo(!is.logical(clusters), "clusters",
           "a cluster count per family re-grades the measured series; ",
           "`clusters = FALSE` collapses them to one member instead")
  .tb_todo(is.numeric(demand), "demand",
           "a multiplier rescales the year; a dataset name or a frame is ",
           "accepted instead")

  # -- processes --------------------------------------------------------------
  ob <- getObject(kit$repo)
  all_n <- names(ob)
  keep_n <- all_n
  gone <- character(0)

  if (!is.null(techs) || !is.null(modules)) {
    if (is.null(kit$groups)) {
      stop("this TOPIA dataset predates `modules`/`techs`: it carries no ",
           "`groups`. Rebuild it with ",
           "`source(\"data-raw/topia_assemble.R\")`.", call. = FALSE)
    }
    # modules first, coarsely: the nine sub-repositories the article builds
    # the model from, carried over by `data-raw/topia_model.R` rather than
    # re-derived here.
    if (!is.null(modules)) {
      g <- .tb_select(modules, names(kit$groups), "modules")
      keep_n <- intersect(keep_n, unlist(kit$groups[g], use.names = FALSE))
    }
    # then technologies, finely, within what survived
    if (!is.null(techs)) {
      tech_n <- names(Filter(.tb_is_plant, ob))
      sel <- .tb_select(techs, tech_n, "techs",
                        expand = function(b)
                          if (b %in% tech_n) b else .tb_keyword(ob, b))
      keep_n <- setdiff(keep_n, setdiff(tech_n, sel))
    }
    keep_n <- .tb_closure(ob, keep_n)
    gone <- setdiff(all_n, keep_n)
    if (!length(keep_n)) {
      stop("build_topia(): that selection leaves nothing.", call. = FALSE)
    }
    if (length(gone)) {
      .tb_note("dropped", length(gone), " by selection: ",
               paste(utils::head(gone, 8), collapse = ", "),
               if (length(gone) > 8) ", ...")
    }
  }

  # -- variants: vintages and clusters --------------------------------------
  # Before the space and time steps, and independent of both: a merge along
  # either variant axis stays inside one object and touches no other axis.
  # `rewritten` is what tells the identity path below that the shipped
  # objects can no longer be handed back as they are.
  vin_spec <- .tb_vin_spec(max_vintages, ob)
  rewritten <- FALSE
  if (length(vin_spec)) {
    ob2 <- .tb_vin_cap(ob, vin_spec, quiet)
    rewritten <- !identical(ob2, ob)
    ob <- ob2
  }
  if (isFALSE(clusters)) {
    ob2 <- .tb_cl_drop(ob, quiet)
    rewritten <- rewritten || !identical(ob2, ob)
    ob <- ob2
  }
  for (.sp in list(list(storage_duration, "duration", "storage_duration"),
                   list(storage_inp2out, "inp2out", "storage_inp2out"))) {
    sp <- .tb_stg_spec(.sp[[1]], ob, .sp[[3]])
    if (!length(sp)) next
    ob2 <- .tb_stg_bound(ob, sp, .sp[[2]], .sp[[2]], quiet)
    rewritten <- rewritten || !identical(ob2, ob)
    ob <- ob2
  }
  if (!isTRUE(thermal_limits) && !isFALSE(thermal_limits)) {
    stop("build_topia(thermal_limits = ) takes TRUE or FALSE.", call. = FALSE)
  }
  if (isFALSE(thermal_limits)) {
    ob2 <- .tb_thermal_free(ob)
    rewritten <- rewritten || !identical(ob2, ob)
    ob <- ob2
  }

  # -- space ----------------------------------------------------------------
  if (!layout %in% names(ds$geoscales)) {
    stop("build_topia(layout = ): unknown layout \"", layout, "\". TOPIA ",
         "ships: ", paste(names(ds$geoscales), collapse = ", "), ".",
         call. = FALSE)
  }
  gs <- ds$geoscales[[layout]]
  all_r <- as.character(kit$regions)
  keep <- .tb_resolve_regions(regions, all_r, gs)
  if (!length(keep)) {
    stop("build_topia(regions = ) selected nothing.", call. = FALSE)
  }

  cal <- .tb_resolve_calendar(calendar, ds)
  model_cal <- .upgrade_calendar(ds$modules$calendars[[kit$calendar]])
  hor <- if (methods::is(horizon, "horizon")) horizon else {
    h <- ds$modules$horizons[[as.character(horizon)[1]]]
    if (is.null(h)) {
      stop("build_topia(horizon = ): unknown horizon \"", horizon,
           "\". TOPIA ships: ",
           paste(names(ds$modules$horizons), collapse = ", "), ".",
           call. = FALSE)
    }
    h
  }

  # Replacing the series runs BEFORE re-timing, so a dataset fetched at the
  # model's calendar is sampled by the same path as the shipped one.
  if (!is.null(wyear)) {
    if (!is.numeric(wyear) || anyNA(wyear) || anyDuplicated(wyear)) {
      stop("build_topia(wyear = ) takes weather years, such as ",
           "c(2019, 2022, 2025).", call. = FALSE)
    }
    wyear <- sort(as.integer(wyear))
    # the shipped objects already hold 2025
    if (identical(wyear, 2025L) && is.null(weather)) wyear <- NULL
  }
  # the objects still hold every region here; the cut to `keep` comes later
  src_w <- .tb_source(weather, "weather", all_r, model_cal, ds, wyear)
  src_d <- .tb_source(demand, "demand", keep, model_cal, ds)
  reprofiled <- !is.null(src_w) || !is.null(src_d)
  if (reprofiled) ob <- .tb_reprofile(ob, src_w, src_d, model_cal, quiet)

  retimed <- !identical(cal@name, model_cal@name)
  if (retimed) {
    ob <- .tb_retime(ob, cal, model_cal, quiet)
    if (!length(gone)) gone <- character(0)
  }

  base_repo <- if (!length(gone) && !retimed && !reprofiled &&
                   !rewritten) kit$repo else
    do.call(newRepository, c(list(name = "topia"), unname(ob[keep_n])))

  whole <- length(keep) == length(all_r)
  if (whole && identical(gs, kit$geoscale) && !length(gone) && !retimed &&
      !reprofiled && !rewritten) {
    # Nothing to cut: the shipped objects are returned as they are, which is
    # what makes the default an identity rather than a rebuild.
    repo <- kit$repo
    geo <- kit$geoscale
    mod <- NULL
  } else {
    mod <- newModel(name = "TOPIA", currency = "MUSD", region = all_r,
                    calendar = cal, horizon = hor, discount = 0.05,
                    data = base_repo)
    mod <- setGeoscale(mod, gs)
    if (!whole) {
      # The reduction verb does the surgery: it drops the corridors that leave
      # the subset, prunes the weather objects the dropped provinces owned
      # (and the references to them), refuses a cut that splits a zone, and
      # filters the geoscale.
      # Its own one-line summary is silenced; the counts go into the report.
      .en_state$spatial_sample <- NULL
      mod <- .quiet(
        subset_model_regions(mod, keep, boundary_prices = boundary_prices,
                             verbose = FALSE))
      ss <- .en_state$spatial_sample
      if (!is.null(ss) && (ss$objects > 0L || ss$routes > 0L)) {
        .tb_note("dropped", ss$objects, " object", if (ss$objects != 1L) "s",
                 " and ", ss$routes, " trade route",
                 if (ss$routes != 1L) "s", " outside the regions",
                 if (ss$orphans > 0L) {
                   paste0(" (", ss$orphans, " left with nothing to do)")
                 })
      }
    }
    repo <- .tb_repo_of(mod)
    geo <- mod@config@geoscale
  }

  lv <- .tb_levers(kit, levers, keep, length(all_r))
  lv <- .tb_drop_levers(lv, gone, quiet)

  grp <- kit$groups
  if (!is.null(grp) && length(gone)) {
    grp <- lapply(grp, function(g) g[g %in% keep_n])
    grp <- grp[lengths(grp) > 0L]
  }
  out <- c(list(regions = keep),
           if (is.null(grp)) NULL else list(groups = grp),
           list(calendar = cal@name, repo = repo, geoscale = geo),
           if (length(wyear) > 1L) list(wyear = wyear),
           lv)
  if (!is.null(wyear)) {
    .tb_note("changed", "weather year", if (length(wyear) > 1L) "s", " ",
             paste(wyear, collapse = ", "))
  }

  if (!nzchar(head)) {
    head <- if (is.null(mod)) "the shipped model" else "selection"
  }
  .tb_report(out, cal, head, length(all_r))

  switch(as,
    kit = out,
    repository = repo,
    model = {
      if (is.null(mod)) {
        mod <- newModel(name = "TOPIA", currency = "MUSD", region = keep,
                        calendar = cal, horizon = hor, discount = 0.05,
                        data = repo)
        mod <- setGeoscale(mod, geo)
      }
      mod@name <- name
      if (length(wyear) > 1L) mod@config@weatherYear <- .wyear_declare(wyear)
      mod
    })
}
