#' Set the GAMS directory
#'
#' @description
#' This (optional) function sets path to GAMS directory to R-options. It might be useful if for the cases when several different version (and licenses) of GAMS installed, to easily switch between them.
#' If GAMS path is not set, the default system GAMS-path (OS environment variables) is used instead.
#' GDX input/output needs no path of its own: it goes through the `gamstransfer`
#' package, in-process.
#'
#' @param path character, path to the installed GAMS distribution to use to solve models.
#' @return
#' Sets path to GAMS library in R-options
#' @rdname solver
#' @family GAMS GDX solver
#' @export
#' @examples
#' # set_gams_path("C:/GAMS/win64/32.2/")
#'
set_gams_path <- function(path = NULL) {
  set_solver_path("gams", path)
}

#' @rdname solver
#' @family GAMS GDX solver
#' @return
#' The current path to GAMS library, set in R-options
#' @export
#' @examples
#' # get_gams_path()
get_gams_path <- function() {
  get_solver_path("gams")
}

# Load the GDX shared library, once per session.
#
# The "already loaded" latch is package-private state (`.en_state`), not a user
# setting -- it used to live in a base R option (`en_gdxlib_loaded`), where it
# showed up in `options()` alongside real configuration.
# gdxtools >= 1.2.0 is a rewrite on GAMS Transfer (`gamstransfer`), which reads
# and writes GDX in-process. gdxrrw is retired, and with it both `wgdx()`'s uels
# structures and `igdx()`'s shared-library load -- so there is nothing to load
# here, and `set_gdxlib_path()` is no longer a prerequisite for GDX I/O. The
# latch is kept so the check costs one namespace lookup per session.
.load_gdxlib <- function() {
  if (isTRUE(.en_state$gdxlib_loaded)) {
    return(invisible(TRUE))
  }
  if (!requireNamespace("gamstransfer", quietly = TRUE)) {
    stop('"gamstransfer" has not been found. It is required for GDX ',
         "input/output.",
         '\n  To install: install.packages("gamstransfer")', call. = FALSE)
  }
  .en_state$gdxlib_loaded <- TRUE
  invisible(TRUE)
}

# `gamstransfer` is deliberately NOT a declared dependency: GDX I/O is opt-in
# (`solver$export_format`/`import_format` = "gdx"), it is GAMS-specific, and
# every caller is gated by `.load_gdxlib()`, which stops with an actionable
# message when the package is absent. Reach its exports through the namespace
# rather than `gamstransfer::`, so `R CMD check` sees no `::` into an
# undeclared package.
#
# gdxtools is gone with gdxrrw: since the port to GAMS Transfer nothing reads
# or writes GDX through it.
#' @noRd
.gt <- function(fn) getExportedValue("gamstransfer", fn)


# Internal functions to write GAMS model files
.write_model_GAMS <- function(arg, scen, trim = FALSE) {
  .write_inc_solver(scen, arg, "option lp = cplex;", ".gms", "cplex")
  if (is.null(scen@status$sparse)) stop("scen@status$sparse not found")
  # GAMS has no native parameter default -- an absent tuple reads as 0 -- so
  # every non-zero default must carry a row wherever an equation reads it. A
  # scenario built sparse is densified for that on the common write path
  # (`.densify_for_gams()`, R/solve.R) and reverted after, so reaching here with
  # `status$sparse` still TRUE means that step was skipped: an assertion for a
  # future caller that bypasses `.executeScenario()`, not a user-facing refusal.
  # A scenario may be FOLDED either way: the wildcards are substituted by the
  # artificial set member (apply_fold_artificial, R/solve.R) before this runs.
  if (isTRUE(scen@status$sparse)) {
    stop("GAMS writer reached with a sparse scenario. The write path ",
         "densifies one (`.densify_for_gams()`, R/solve.R); call ",
         "write_model() or solve_scenario() rather than the writer directly.",
         call. = FALSE)
  }
  # The dense (full-set) GAMS form: every value the equations read is a row,
  # materialised by `.densify_for_gams()` where the scenario was built sparse.
  # Saying the default in GAMS instead -- `pX(dims)$gate = def;`, one line for a
  # whole parameter -- was built and MEASURED 2026-11-26: on an hourly TOPIA
  # write it moved the emitted data by 0.2%, in the wrong direction, because the
  # parameters that carry a derivable gate are not the bulky ones. It also
  # cannot reach the GDX route without shipping a companion set of explicit-zero
  # keys per parameter ($loadm is compile-time, so the assignment would run last
  # and clobber the loaded values, and GAMS drops zero-valued records). Dropped
  # as a second mechanism earning nothing; the densify is the one path.
  .toGams <- function(x) .toGams0(x, FALSE)
  run_code <- scen@settings@sourceCode[["GAMS"]]

  # For downsize
  fdownsize <- names(scen@modInp@parameters)[
    sapply(scen@modInp@parameters, function(x) length(x@misc$rem_col) != 0)
  ]
  for (nn in fdownsize) {
    rmm <- scen@modInp@parameters[[nn]]@misc$rem_col
    if (scen@modInp@parameters[[nn]]@type == "bounds") {
      uuu <- paste0(nn, c("Lo", "Up"))
    } else {
      uuu <- nn
    }
    for (yy in uuu) {
      templ <- paste0("(^|[^[:alnum:]])", yy, "[(]")
      if (any(grep("^pCns", nn))) {
        for (www in seq_along(scen@modInp@user_constraints)) {
          mmm <- grep(templ, scen@modInp@user_constraints[[www]]$equation)
          if (any(mmm)) {
            scen@modInp@user_constraints[[www]]$equation[mmm] <- sapply(
              strsplit(scen@modInp@user_constraints[[www]]$equation[mmm], yy),
              .rem_col, yy, rmm
            )
          }
        }
      } else if (any(grep("^pCosts", nn))) {
        mmm <- grep(templ, scen@modInp@user_costs)
        if (any(mmm)) {
          scen@modInp@user_costs[mmm] <- sapply(
            strsplit(scen@modInp@user_costs[mmm], yy), .rem_col, yy, rmm
          )
        }
      } else {
        mmm <- grep(templ, run_code)
        if (any(mmm)) {
          run_code[mmm] <- sapply(
            strsplit(run_code[mmm], yy), .rem_col, yy, rmm
          )
        }
      }
    }
  }

  if (is.null(scen@settings@solver$export_format)) {
    scen@settings@solver$export_format <- "gms"
  }
  if (is.null(scen@settings@solver$import_format)) {
    scen@settings@solver$import_format <- "gms"
  } else {
    scen@settings@solver$import_format <- "gdx"
    scen@settings@sourceCode[["GAMS_output"]] <- c(
      scen@settings@sourceCode[["GAMS_output"]][grep(
      "^file variable_list_csv",
      scen@settings@sourceCode[["GAMS_output"]]
    ):length(scen@settings@sourceCode[["GAMS_output"]])],
    'execute_unload "output/output.gdx"')
  }
  dir.create(fp(arg$solver.dir, "input"), showWarnings = FALSE)
  dir.create(fp(arg$solver.dir, "output"), showWarnings = FALSE)
  zz_output <- file(fp(arg$solver.dir, "output.gms"), "w")
  cat(scen@settings@sourceCode[["GAMS_output"]], sep = "\n", file = zz_output)
  close(zz_output)
  # Set MEMBERS go to `sets.gms`, which the template includes right after the
  # set declarations; maps and value parameters go to `data.gms`, included
  # after the equations. GAMS domain-checks a quoted label at compile time, and
  # a folded parameter is looked up at the artificial member by label
  # (`pX(tech, 'ANYREGION', year)`), so the members must be known before the
  # equations that use them.
  zz_sets_gms <- file(fp(arg$solver.dir, "sets.gms"), "w")
  zz_data_gms <- file(fp(arg$solver.dir, "data.gms"), "w")
  .data_con <- function(type) if (type == "set") zz_sets_gms else zz_data_gms
  if (grepl("gdx", scen@settings@solver$export_format, ignore.case = TRUE)) {
    # No density guard here: both export formats are fed from the same
    # `scen@modInp@parameters`, so the assertion at the top of this function
    # covers the GDX route too and there is nothing format-specific left to
    # check. (This guard's own comment used to claim the writer densified, a
    # fossil of an earlier write-time conversion; it now really does, in
    # `.executeScenario()`.)
    # Generate gdx
    .write_gdx_list(
      dat = .get_scen_data(scen),
      gdxName = fp(arg$solver.dir, "input/data.gdx")
    )

    # Add gdx import: one $gdxin block per file
    cat("$gdxin input/data.gdx\n", file = zz_sets_gms)
    cat("$gdxin input/data.gdx\n", file = zz_data_gms)
    for (j in c("set", "map", "numpar", "bounds")) {
      for (i in names(scen@modInp@parameters)) {
        if (scen@modInp@parameters[[i]]@type == j &&
          (is.null(scen@modInp@parameters[[i]]@misc$weather) ||
           !scen@modInp@parameters[[i]]@misc$weather)) {
          if (scen@modInp@parameters[[i]]@type != "bounds") {
            cat(paste0("$loadm ", i, "\n"), file = .data_con(j))
          } else {
            cat(paste0("$loadm ", i, "Lo\n"), file = .data_con(j))
            cat(paste0("$loadm ", i, "Up\n"), file = .data_con(j))
          }
        }
      }
    }
    cat("$gdxin\n", file = zz_sets_gms)
    cat("$gdxin\n", file = zz_data_gms)
  } else if (arg$n.threads == 1) {
    .prg <- .progressor(along = names(scen@modInp@parameters))
    for (j in c("set", "map", "numpar", "bounds")) {
      for (i in names(scen@modInp@parameters)) {
        if (scen@modInp@parameters[[i]]@type == j) {
          .prg_tick(.prg, message = i)
          zz_data_tmp <- file(fp(arg$solver.dir,
                                        paste0("input/", i, ".gms")), "w")
          cat(.toGams(scen@modInp@parameters[[i]]), sep = "\n",
              file = zz_data_tmp)
          close(zz_data_tmp)
          cat(paste0("$include input/", i, ".gms\n"), file = .data_con(j))
        }
      }
    }
  } else {
  }
  close(zz_sets_gms)
  close(zz_data_gms)
  ### Model code to text
  .write_gams_project_file(arg$solver.dir)
  fn <- file(fp(arg$solver.dir, "energyRt.gms"), "w")
  zz_constrains <- file(fp(arg$solver.dir, "inc_constraints.gms"), "w")
  cat(run_code[1:grep("[$]include[[:space:]]*data.gms", run_code)], sep = "\n",
      file = fn)
  # Add parameter constraint declaration
  if (length(scen@modInp@user_constraints) > 0) {
    mps_name <- grep("^[m]Cns", names(scen@modInp@parameters), value = TRUE)
    mps_name_def <- c("set ", paste0(mps_name, "(", sapply(
      scen@modInp@parameters[mps_name],
      function(x) paste0(x@dimSets, collapse = ", ")
    ), ")"), ";")
    pps_name <- grep("^[p]Cns", names(scen@modInp@parameters), value = TRUE)
    pps_name_def <- c("parameter ", paste0(pps_name, "(", sapply(
      scen@modInp@parameters[pps_name],
      function(x) paste0(x@dimSets, collapse = ", ")
    ), ")"), ";")
    pps_name_def <- gsub("[(][)]", "", pps_name_def)
    if (length(mps_name) != 0) {
      cat(mps_name_def, sep = "\n", file = zz_constrains)
      cat("\n", sep = "\n", file = zz_constrains)
    }
    if (length(pps_name) != 0) {
      cat(pps_name_def, sep = "\n", file = zz_constrains)
      cat("\n", sep = "\n", file = zz_constrains)
    }
  }

  # Add parameter costs declaration
  {
    mps_name <- grep("^[m]Costs", names(scen@modInp@parameters), value = TRUE)
    mps_name_def <- c("set ", paste0(mps_name, "(", sapply(
      scen@modInp@parameters[mps_name],
      function(x) paste0(x@dimSets, collapse = ", ")
    ), ")"), ";")
    pps_name <- grep("^[p]Costs", names(scen@modInp@parameters), value = TRUE)
    pps_name_def <- c("parameter ", paste0(pps_name, "(", sapply(
      scen@modInp@parameters[pps_name],
      function(x) paste0(x@dimSets, collapse = ", ")
    ), ")"), ";")
    pps_name_def <- gsub("[(][)]", "", pps_name_def)
    if (length(mps_name) != 0) {
      cat(mps_name_def, sep = "\n", file = zz_constrains)
      cat("\n", sep = "\n", file = zz_constrains)
    }
    if (length(pps_name) != 0) {
      cat(pps_name_def, sep = "\n", file = zz_constrains)
      cat("\n", sep = "\n", file = zz_constrains)
    }
  }

  # Add parameter costs declaration
  {
    zz_costs <- file(fp(arg$solver.dir, "inc_costs.gms"), "w")
    mps_name <- grep("^[m]Costs", names(scen@modInp@parameters), value = TRUE)
    mps_name_def <- c("set ", paste0(mps_name, "(", sapply(
      scen@modInp@parameters[mps_name],
      function(x) paste0(x@dimSets, collapse = ", ")
    ), ")"), ";")
    pps_name <- grep("^[p]Costs", names(scen@modInp@parameters), value = TRUE)
    pps_name_def <- c("parameter ", paste0(pps_name, "(", sapply(
      scen@modInp@parameters[pps_name],
      function(x) paste0(x@dimSets, collapse = ", ")
    ), ")"), ";")
    pps_name_def <- gsub("[(][)]", "", pps_name_def)
    if (length(mps_name) != 0) {
      cat(mps_name_def, sep = "\n", file = zz_costs)
      cat("\n", sep = "\n", file = zz_costs)
    }
    if (length(pps_name) != 0) {
      cat(pps_name_def, sep = "\n", file = zz_costs)
      cat("\n", sep = "\n", file = zz_costs)
    }
    cat(c(
      "Equation\neqTotalUserCosts(region, year)\n;\n",
      scen@modInp@user_costs
    ), file = zz_costs)
  }

  # Add constraint equation
  if (length(scen@modInp@user_constraints) > 0) {
    # Declaration
    cat("equation", sapply(
      scen@modInp@user_constraints,
      function(x) x$equationDeclaration
    ),
    ";", "",
    sep = "\n", file = zz_constrains
    )
    # Body equation
    cat(sapply(scen@modInp@user_constraints, function(x) x$equation), "",
      sep = "\n", file = zz_constrains
    )
  }
  if (!is.null(scen@model@misc$additionalEquationGAMS)) {
    cat(scen@model@misc$additionalEquationGAMS$code,
      sep = "\n",
      file = zz_constrains
    )
  }
  cat(run_code[
    (grep("[$]include[[:space:]]*data.gms", run_code) + 1):length(run_code)
  ], sep = "\n", file = fn)

  # Add constraint equation to model declaration
  if (!is.null(scen@model@misc$additionalEquationGAMS)) {
    cat(scen@model@misc$additionalEquationGAMS$code,
      sep = "\n",
      file = zz_constrains
    )
  }
  close(fn)
  close(zz_constrains)
  close(zz_costs)
  .write_inc_files(arg, scen, ".gms")
  if (identical(scen@settings@solver$backend, "neos")) {
    # The solve happens on NEOS, so there is no local gams to launch -- but
    # there IS something to launch: a driver that submits, waits for the job and
    # drops the result into `output/`. Giving it a `cmdline` is what lets
    # `wait = FALSE` mean what it says, because `.executeScenario()` then runs
    # it through the same `system(cmdline, wait = )` every other backend uses,
    # in a process of its own. Without it the submission ran in the caller's
    # process and blocked however long the NEOS queue took, whatever `wait`
    # asked for.
    scen <- .neos_write_driver(scen, arg)
  } else if (is.null(scen@settings@solver$cmdline) ||
             scen@settings@solver$cmdline == "") {
    # `lo=4` logs to the file named by `lf` AND keeps the console, so the log
    # does not cost the progress a visible run shows. Measured 2026-11-28
    # against GAMS 54: both parameters are accepted and the file is written
    # (the solve itself then failed on this machine's expired licence, which is
    # a later stage than parameter parsing). The listing file stays as it is --
    # `.solver_verdict()` reads `energyRt.lst` for the verdict.
    .lg <- .solver_log_name(arg)
    .gcmd <- paste0("gams energyRt.gms",
                    if (!is.null(.lg)) paste0(" lo=4 lf=", .lg) else "")
    fpath <- get_gams_path()
    if (is.null(fpath)) {
      scen@settings@solver$cmdline <- .gcmd
    } else {
      scen@settings@solver$cmdline <-
        fp(fpath, .gcmd) |>
        str_replace_all("//", "/")
    }
  }
  scen@settings@solver$code <- c(
    "energyRt.gms", "output.gms", "inc_constraints.gms",
    "inc_solver.gms"
  )
  scen
}

.check_miss_rem_col <- function(x, nn) {
  kll <- rev(grep("[[:alnum:]]$", x))
  kll <- kll[kll != length(x)]
  if (length(kll) != 0) {
    for (i in kll) {
      x[i] <- paste0(x[i], nn, x[i + 1])
    }
    x <- x[-(kll + 1)]
  }
  x
}

.rem_col <- function(x, nn, rmm) {
  x <- .check_miss_rem_col(x, nn)
  for (i in 2:length(x)) {
    tt <- gsub("(^.|[)].*)", "", x[i])
    til <- substr(x[i], nchar(tt) + 3, nchar(x[i]))
    mm <- strsplit(tt, "[,]")[[1]][-rmm]
    if (length(mm) == 0) {
      x[i] <- paste0(nn, til)
    } else {
      x[i] <- paste0(nn, "(", paste0(mm, collapse = ", "), ")", til)
    }
  }
  return(paste0(x, collapse = ""))
}

.rem_col_sq <- function(x, nn, rmm) {
  x <- .check_miss_rem_col(x, nn)
  for (i in 2:length(x)) {
    tt <- gsub("(^.|[]].*)", "", x[i])
    til <- substr(x[i], nchar(tt) + 3, nchar(x[i]))
    mm <- strsplit(tt, "[,]")[[1]][-rmm]
    if (length(mm) == 0) {
      x[i] <- paste0(nn, til)
    } else {
      x[i] <- paste0(nn, "[", paste0(mm, collapse = ", "), "]", til)
    }
  }
  return(paste0(x, collapse = ""))
}

.rem_col_fg <- function(x, nn, rmm) {
  x <- .check_miss_rem_col(x, nn)
  for (i in 2:length(x)) {
    tt <- gsub("(^.|[}].*)", "", x[i])
    til <- substr(x[i], nchar(tt) + 3, nchar(x[i]))
    mm <- strsplit(tt, "[,]")[[1]][-rmm]
    if (length(mm) == 0) {
      x[i] <- paste0(nn, til)
    } else {
      x[i] <- paste0(nn, "{", paste0(mm, collapse = ", "), "}", til)
    }
  }
  return(paste0(x, collapse = ""))
}

# Generate GAMS code, return character string with the GAMS code
.toGams0 <- function(obj, include.def) {
  gen_gg <- function(name, dtt) {
    if (ncol(dtt) == 1) {
      ret <- paste0(name, " = ", dtt[[1]][1], ";")
    } else {
      ret <- paste0(name, '("', dtt[[1]])
      for (i in seq_len(ncol(dtt) - 2) + 1) {
        ret <- paste0(ret, '", "', dtt[[i]])
      }
      paste0(ret, '") = ', dtt[[ncol(dtt)]], ";")
    }
  }
  as_numpar <- function(dtt, name, def, include.def) {
    if (include.def) {
      add_cnd <- function(y, x) {
        if (x == "") {
          return(x)
        } else {
          return(paste(x, "and", y))
        }
      }
      add_cond2 <- ""
      if (any(obj@dimSets == "tech") && any(obj@dimSets == "comm")) {
        add_cond2 <- "(mTechInpComm(tech, comm) or mTechOutComm(tech, comm) or mTechAInp(tech, comm) or mTechAOut(tech, comm))"
        if (any(obj@dimSets == "group")) add_cond2 <- paste("not(mTechOneComm(tech, comm)) and  ", add_cond2, sep = "")
      }
      if (any(obj@dimSets == "tech") && any(obj@dimSets == "timeslice")) {
        add_cond2 <- add_cnd("mTechTimeslice(tech, timeslice)", add_cond2)
      }
      if (any(obj@dimSets == "tech") && any(obj@dimSets == "acomm")) {
        add_cond2 <- add_cnd("(mTechAInp(tech, acomm) or mTechAOut(tech, acomm))", add_cond2)
      }
      if (any(obj@dimSets == "year")) {
        add_cond2 <- add_cnd("mMidMilestone(year)", add_cond2)
      }
      if (name == "pTradeIrEff") {
        add_cond2 <- "(sum(comm$(mTradeComm(trade, comm) and mvTradeIr(trade, comm, src, dst, year, timeslice)), 1))"
      }
      if (name == "pTechGinp2use") {
        add_cond2 <- "(sum(commp$meqTechGrp2Sng(tech, region, group, commp, year, timeslice), 1) + (sum(groupp$meqTechGrp2Grp(tech, region, group, groupp, year, timeslice), 1) <> 0))"
      }
      if (name == "pTechAfUp") {
        add_cond2 <- "meqTechAfUp(tech, region, year, timeslice)"
      }

      if (add_cond2 != "") add_cond2 <- paste("(", add_cond2, ")", sep = "")
      if (nrow(dtt) == 0 || all(dtt$value == def)) { #
        return(paste(name, "(", paste(obj@dimSets, collapse = ", "),
          ")", "$"[add_cond2 != ""], add_cond2, " = ", def,
          ";",
          sep = ""
        ))
      } else {
        if (def != 0 && def != Inf) {
          fn <- paste0(
            name, "(", paste0(obj@dimSets, collapse = ", "),
            ")", "$"[add_cond2 != ""], add_cond2, " = ", def, ";"
          )
        } else {
          fn <- ""
        }
        return(c(fn, gen_gg(name, dtt[dtt$value != def, , drop = FALSE]))) #
      }
    }
    if (nrow(dtt) == 0 || all(dtt$value %in% c(0, Inf))) { #
      if (ncol(dtt) > 1) {
        return(paste0(
          name, "(",
          paste0(colnames(dtt)[-ncol(dtt)], collapse = ", "),
          ")$0 = 0;"
        ))
      }
      return(paste0(name, "$0 = 0;"))
    } else {
      return(c(gen_gg(name, dtt[dtt$value != 0 & dtt$value != Inf, , drop = FALSE]))) #
    }
  }
  obj@data <- get_data_slot(obj)
  if (obj@type == "set") {
    if (nrow(obj@data) == 0) {
      # The `1` sentinel keeps an empty ROOT set legal in GAMS, but a
      # domain-restricted child (`stg(process)`, ...) cannot take it: `1` is not
      # a member of `process`, so GAMS raises $170 Domain violation. Emitting no
      # data at all instead raises $352 Set has not been initialized, which is
      # what the sentinel was there to prevent. `$onEmpty` is the way out: an
      # empty data list both initialises the symbol and respects the domain.
      if (obj@name %in% names(.gdx_parent_domain)) {
        return(paste0("$onEmpty\nset\n", obj@name,
                      " / /;\n$offEmpty\n"))
      }
      return(paste0("set\n", obj@name, " / 1 /;\n"))
    } else {
      return(c(
        "set", paste(obj@name, " /", sep = ""),
        sort(obj@data[[1]]), "/;", ""
      ))
    }
  } else if (obj@type == "map") {
    if (nrow(obj@data) == 0) {
      return(paste0(
        obj@name, "(",
        paste0(obj@dimSets, collapse = ", "), ")$0 = NO;"
      ))
    } else {
      ret <- c("set", paste(obj@name, "(",
        paste(obj@dimSets, collapse = ", "),
        ") /",
        sep = ""
      ))
      return(c(
        ret, apply(obj@data, 1, function(x) paste(x, collapse = ".")),
        "/;", ""
      ))
    }
  } else if (obj@type == "numpar") {
    return(as_numpar(obj@data, obj@name, obj@defVal, include.def))
  } else if (obj@type == "bounds") {
    return(c(
      as_numpar(
        select(filter(obj@data, type == "lo"), -type),
        paste0(obj@name, "Lo"), obj@defVal[1], include.def
      ),
      as_numpar(
        select(filter(obj@data, type == "up"), -type),
        paste0(obj@name, "Up"), obj@defVal[2], include.def
      )
    ))
  } else {
    stop(paste0("Error: .toGams: unknown parameter type: ", obj@type, " / ", obj@name))
  }
  ret
}


# GDX exchange ####
.get_scen_data <- function(scen) {
  all_factor <- function(x) {
    for (i in colnames(x)[colnames(x) != "value"]) {
      x[[i]] <- factor(x[[i]])
    }
    x
  }
  gx <- list()
  .prg <- .progressor(along = names(scen@modInp@parameters))
  for (i in names(scen@modInp@parameters)) {
    .prg_tick(.prg, message = i)
    if (scen@modInp@parameters[[i]]@type != "bounds") {
      gx[[i]] <- all_factor(.get_data_slot(scen@modInp@parameters[[i]]))
    } else {
      prm <- .get_data_slot(scen@modInp@parameters[[i]])
      gx[[paste0(i, "Lo")]] <- all_factor(
        select(filter(prm, type == "lo"), -type)
      )
      gx[[paste0(i, "Up")]] <- all_factor(
        select(filter(prm, type == "up"), -type)
      )
    }
    gx
  }
  return(gx)
}

# The seven process classes are declared in the GAMS template as subsets of
# `process` (`tech(process)`, `stg(process)`, ...). A GDX symbol carries its own
# domain, and `$loadm tech` into a domain-restricted declaration is refused
# unless that domain matches, so these seven export with domain "process".
.gdx_parent_domain <- c(
  sup = "process", dem = "process", tech = "process", stg = "process",
  expp = "process", imp = "process", trade = "process"
)

.write_gdx_list <- function(dat, gdxName = "data.gdx") {
  # the function exports named list of sets and parameters to GDX file.
  # Gated on `gamstransfer` alone, which is the only GDX dependency left:
  # gdxtools and gdxrrw are both retired.
  .load_gdxlib()
  .cat2(" data.gdx ")
  nms <- names(dat)
  max_length <- max(nchar(nms))
  # GAMS has no NA: an NA value would be written as a number and the solve
  # would use it silently. Nothing upstream should produce one
  # (`.drop_na_value()` strips them, and the data reaching here is dense), so
  # this is a tripwire for an upstream defect, named by symbol.
  .na_sym <- names(dat)[vapply(dat, function(d) {
    v <- if (is.data.frame(d)) d[["value"]] else d
    !is.null(v) && anyNA(v)
  }, logical(1))]
  if (length(.na_sym) > 0) {
    stop("NA values in GDX symbol(s): ", paste(.na_sym, collapse = ", "),
         ". GAMS has no NA -- these would be written as numbers.",
         call. = FALSE)
  }
  # A symbol with no `value` column is a GAMS set: one dimension for a set,
  # several for a map. Domains are declared from the column names -- by NAME,
  # i.e. GAMS Transfer's "relaxed" form, which is what gdxrrw's `domains`
  # field produced -- except the seven process children, which declare
  # `process` (`.gdx_parent_domain`): the template restricts them
  # (`tech(process)`) and `$loadm` refuses a domain mismatch.
  as_df <- function(d, nm) {
    if (is.data.frame(d)) return(as.data.frame(d))
    d <- data.frame(d, stringsAsFactors = FALSE)
    colnames(d) <- nm
    d
  }
  is_set <- vapply(seq_along(dat), function(k) {
    !"value" %in% names(as_df(dat[[k]], nms[k]))
  }, logical(1))
  # the parent sets first, so a child's declaration never names a symbol the
  # container has not seen yet
  .sets <- nms[is_set]
  .parents <- unname(.gdx_parent_domain)
  .order <- c(.sets[.sets %in% .parents], .sets[!.sets %in% .parents],
              nms[!is_set])

  m <- .gt("Container")$new()
  wipe <- ""
  for (i in .order) {
    .cat2(wipe, "(", i, ")", rep(" ", max_length - nchar(i) + 1), sep = "")
    wipe <- paste0(rep("\b", max_length + 3), collapse = "")
    df <- as_df(dat[[i]], i)
    dims <- setdiff(names(df), "value")
    if ("value" %in% names(df)) {
      m$addParameter(i, domain = dims, records = df)
    } else {
      dom <- if (i %in% names(.gdx_parent_domain)) {
        unname(.gdx_parent_domain[i])
      } else {
        dims
      }
      m$addSet(i, domain = dom, records = df)
    }
  }
  # Compressed: GDX compression is internal to the format and GAMS reads it
  # transparently, so this costs a little CPU on write and is ~8x smaller on
  # disk. It is also what keeps a hourly model inside NEOS's job-input cap,
  # where the gdx travels base64-encoded (`neos_gdx_payload()`).
  m$write(gdxName, compress = TRUE)
  .cat2(wipe, sep = "")
  .cat2(rep(" ", max_length + 3), sep = "")
  .cat2(rep(" ", max_length + 3), sep = "")
  .cat2(wipe, wipe, "\b, ", format(object.size(file.size(gdxName)), "auto"),
      ", ", sep = "")
}

# `DBI`/`RSQLite` are Suggests: the SQLite exchange format is opt-in
# (`solver$export_format = "sqlite"`), and RSQLite alone adds five packages to
# an install that the default and Arrow exchange paths never touch.
#' @noRd
.check_sqlite <- function() {
  if (!requireNamespace("DBI", quietly = TRUE) ||
      !requireNamespace("RSQLite", quietly = TRUE)) {
    stop('packages "DBI" and "RSQLite" are required for the "sqlite" ',
         "exchange format.\n",
         'To install: install.packages(c("DBI", "RSQLite"))\n',
         'Or choose another format, e.g. export_format = "feather".',
         call. = FALSE)
  }
  invisible(TRUE)
}

.write_sqlite_list <- function(dat, sqlFile = "data.db") {
  .check_sqlite()
  .cat2(basename(sqlFile), " ", sep = "")
  tStart <- Sys.time()
  if (file.exists(sqlFile)) file.remove(sqlFile)
  con <- DBI::dbConnect(RSQLite::SQLite(), sqlFile)
  nms <- names(dat)
  max_length <- max(nchar(nms))
  wipe <- ""
  for (i in nms) {
    .cat2(wipe, "(", i, ")", rep(" ", max_length - nchar(i) + 1), sep = "")
    wipe <- paste0(rep("\b", max_length + 3), collapse = "")
    DBI::dbWriteTable(con, i, dat[[i]], overwrite = TRUE)
  }
  DBI::dbDisconnect(con)
  .cat2(wipe, sep = "")
  .cat2(rep(" ", max_length + 3), sep = "")
  .cat2(rep(" ", max_length + 3), sep = "")
  .cat2(wipe, wipe, "\b, ", format(object.size(file.size(sqlFile)), "auto"),
      ", ", sep = "")
}

.write_gams_project_file <- function(solver.dir) {
  # Generates GAMS-project file
  fn <- file(paste(solver.dir, "/energyRt_project.gpr", sep = ""), "w")
  cat(c(
    "[RP:MDL]", "1=", "", "[OPENWINDOW_1]",
    "FILE0=energyRt.gms",
    "FILE1=energyRt.lst",
    "FILE2=input/data.gdx",
    "FILE2=output/output.gdx",
    "", "MAXIM=1",
    "TOP=50", "LEFT=50", "HEIGHT=400", "WIDTH=400", ""
  ), sep = "\n", file = fn)
  close(fn)
}


# end ####
