# An R logical as a Python literal, for the flags substituted into the
# generated script.
#' @noRd
.py_bool <- function(x) if (isTRUE(x)) "True" else "False"

#' Set or get python installation path to be used to solve models
#'
#' @param path character path to the python installation. If NULL, the global operation path is used.
#'
#' @return
#' Writes or reads the path to python installation or environment
#' to/from `energyRt` options.
#' @export
#' @rdname solver
#' @family solver python
#'
#' @examples
#' \dontrun{
#' set_python_path("C:/Python3")
#' set_python_path()
#' get_python_path()
#' }
set_python_path <- function(path = NULL) {
  set_solver_path("python", path)
}

#' @export
#' @rdname solver
#' @family solver python
get_python_path <- function() {
  get_solver_path("python")
}

# Functions to write PYOMO model and data files
.write_model_PYOMO <- function(arg, scen) {
  # Arrow in and out unless the preset asks for the legacy SQLite database;
  # `exchange_format` supplies the default (R/exchange.R).
  scen@settings@solver <- .resolve_exchange_formats(scen@settings@solver)
  AbstractModel <- any(grep("abstract", scen@settings@solver$lang, ignore.case = TRUE))
  if (AbstractModel) {
    # RETIRED. The Abstract template fell behind on three separate refactors --
    # the agg-rewrite (it still declared `mBalanceRY`, removed everywhere else),
    # the eac-fix (flat `pXEac * vXCap` instead of the vintaged form), and
    # vintaging/payback, which `R/eac.R` records as impossible "without a bigger
    # change". No shipped solver option selected it, so nothing exercised it and
    # it rotted silently.
    #
    # If an AbstractModel is ever wanted, GENERATE it from the Concrete template
    # the way mosox is generated from GLPK -- do not hand-maintain a sixth copy.
    stop("The Pyomo-Abstract back-end has been retired: it was several ",
         "refactors behind and unreachable (no solver option selected it).
",
         "  Use a Concrete Pyomo option instead, e.g. ",
         "`solver_options$pyomo_glpk` or `$pyomo_cbc`.
",
         call. = FALSE)
  } else {
    run_code <- scen@settings@sourceCode[["PYOMOConcrete"]]
    run_codeout <- scen@settings@sourceCode[["PYOMOConcreteOutput"]]
    # The generated script narrates in two tiers and declares both flags open;
    # resolve them from the level this call is running at, the same `gsub` on
    # `run_code` as `_DATA_FORMAT` below. `verbose` is the phase markers,
    # `verbose2` one line per equation and variable as it is declared -- 116
    # equations' worth, which is level-2 detail.
    run_code <- sub("^verbose = True$",
                    paste0("verbose = ", .py_bool(isTRUE(arg$verbose))),
                    run_code)
    run_code <- sub("^verbose2 = True$",
                    paste0("verbose2 = ", .py_bool(isVerbose(2))), run_code)
    # The solver's own log, the same substitution: by `logfile=` or by a
    # solver option, as the solver interface takes it, and not at all for an
    # interface that takes neither (see `.pyomo_log()`).
    .plog <- .pyomo_log(scen@settings@solver, .solver_log_name(arg))
    run_code <- sub('^log_file = ""$',
                    paste0('log_file = "', .plog$file, '"'), run_code)
    run_code <- sub('^log_option = ""$',
                    paste0('log_option = "', .plog$option, '"'), run_code)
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
        templ <- paste0("(^|[^[:alnum:]])", yy, "[.]get[(][(]")
        if (any(grep("^pCns", nn))) {
          for (www in seq_along(scen@modInp@user_constraints)) {
            mmm <- grep(templ, scen@modInp@user_constraints[[www]]$equation)
            if (any(mmm)) {
              scen@modInp@user_constraints[[www]]$equation[mmm] <-
                sapply(
                  strsplit(
                    scen@modInp@user_constraints[[www]]$equation[mmm],
                    paste0(yy, "[.]get[(][(]")
                  ),
                  .rem_col_pyomo_concrete, yy, rmm
                )
            }
          }
        } else if (any(grep("^pCosts", nn))) {
          mmm <- grep(templ, scen@modInp@user_costs)
          if (any(mmm)) {
            scen@modInp@user_costs[mmm] <-
              sapply(
                strsplit(scen@modInp@user_costs[mmm], yy),
                .rem_col, yy, rmm
              )
          }
        } else {
          mmm <- grep(templ, run_code)
          if (any(mmm)) {
            run_code[mmm] <- sapply(
              strsplit(run_code[mmm], paste0(yy, "[.]get[(][(]")),
              .rem_col_pyomo_concrete, yy, rmm
            )
          }
        }
      }
    }
  }
  dir.create(fp(arg$solver.dir, "input"), showWarnings = FALSE,
             recursive = TRUE)
  dir.create(fp(arg$solver.dir, "output"), showWarnings = FALSE,
             recursive = TRUE)
  .ex_fmt <- scen@settings@solver$export_format
  SQLite <- !is.null(.ex_fmt) && tolower(.ex_fmt) == "sqlite"
  use_arrow_in <- .is_arrow_exchange(.ex_fmt)
  # Both SQLite and Arrow load data through read_set()/read_dict() (.toPyomSQLite
  # code-gen); the default (per-parameter .py) path inlines dicts via .toPyomo.
  use_readfn <- SQLite || use_arrow_in
  if (SQLite) {
    ### Generate SQLite file
    .write_sqlite_list(
      dat = .drop_empty_tables(.get_scen_data(scen)),
      sqlFile = fp(arg$solver.dir, "input/data.db")
    )
  } else if (use_arrow_in) {
    # One Arrow file per table in input/; read_set/read_dict (energyRtConcrete
    # .py) read them per `_DATA_FORMAT`. Coerce factors to plain strings so
    # pyarrow returns the labels (not categorical codes). pyarrow reads parquet
    # as happily as IPC, so an explicit `parquet` request is honoured here.
    .in_fmt <- if (identical(tolower(.ex_fmt), "parquet")) "parquet" else "feather"
    .dat <- .drop_empty_tables(.get_scen_data(scen))
    .check_exchange_path_len(fp(arg$solver.dir, "input"), names(.dat), .in_fmt)
    for (.i in names(.dat)) {
      .d <- as.data.frame(.dat[[.i]])
      .d[] <- lapply(.d, function(x) if (is.factor(x)) as.character(x) else x)
      .write_exchange_table(.d, fp(arg$solver.dir, paste0("input/", .i)),
                            format = .in_fmt)
    }
    run_code <- gsub('_DATA_FORMAT = "sqlite"',
                     paste0('_DATA_FORMAT = "', .in_fmt, '"'),
                     run_code, fixed = TRUE)
  }
  .write_inc_solver(scen, arg, "opt = SolverFactory('cplex');", ".py", "cplex")
  # Add constraint
  zz_mod <- file(fp(arg$solver.dir, "/energyRt.py"), "w")
  zz_constr <- file(fp(arg$solver.dir, "/inc_constraints.py"), "w")
  zz_costs <- file(fp(arg$solver.dir, "/inc_costs.py"), "w")
  npar <- grep("^##### decl par #####", run_code)[1]
  cat(run_code[1:npar], sep = "\n", file = zz_mod)
  if (!AbstractModel) {
    cat('exec(open("data.py").read())\n', file = zz_mod)
    zz_inp_file <- file(fp(arg$solver.dir, "data.py"), "w")
  }
  if (AbstractModel) {
    f1 <- grep("^m(Costs|Cns)", names(scen@modInp@parameters), invert = TRUE)
    f2 <- grep("^mCns", names(scen@modInp@parameters))
    f3 <- grep("^mCosts", names(scen@modInp@parameters))
    cat(.generate.pyomo.par(scen@modInp@parameters[f1]),
      sep = "\n",
      file = zz_mod
    )
    if (length(f2) > 0) {
      cat(.generate.pyomo.par(scen@modInp@parameters[f2]),
        sep = "\n",
        file = zz_constr
      )
    }
    if (length(f3) > 0) {
      cat(.generate.pyomo.par(scen@modInp@parameters[f3]),
        sep = "\n",
        file = zz_costs
      )
    }
  }
  if (AbstractModel) {
    zz_data_pyomo <- file(fp(arg$solver.dir, "data.dat"), "w")
  }
  file_w <- c()
  .prg <- .progressor(along = names(scen@modInp@parameters))
  for (j in c("set", "map", "numpar", "bounds")) {
    for (i in names(scen@modInp@parameters)) {
      if (scen@modInp@parameters[[i]]@type == j) {
        .prg_tick(.prg, message = i)
        if (AbstractModel) {
          cat(.toPyomoAbstractModel(scen@modInp@parameters[[i]]),
            sep = "\n", file = zz_data_pyomo
          )
        } else {
          if (any(grep("^.Cns", i))) {
            if (use_readfn) {
              cat(.toPyomSQLite(scen@modInp@parameters[[i]]),
                sep = "\n",
                file = zz_constr
              )
              ## SQLite import
            } else {
              cat(.toPyomo(scen@modInp@parameters[[i]]),
                sep = "\n",
                file = zz_constr
              )
            }
          } else if (any(grep("^.Costs", i))) {
            if (use_readfn) {
              cat(.toPyomSQLite(scen@modInp@parameters[[i]]),
                sep = "\n",
                file = zz_costs
              )
              ## SQLite import
            } else {
              cat(.toPyomo(scen@modInp@parameters[[i]]),
                sep = "\n",
                file = zz_costs
              )
            }
          } else {
            if (use_readfn) {
              cat(.toPyomSQLite(scen@modInp@parameters[[i]]),
                sep = "\n",
                file = zz_inp_file
              )
              ## SQLite import
            } else {
              tfl <- paste0("input/", scen@modInp@parameters[[i]]@name, ".py")
              cat(paste0('exec(open("', tfl, '").read())\n'),
                  file = zz_inp_file)
              zz_tfl <- file(fp(arg$solver.dir, tfl), "w")
              cat(.toPyomo(scen@modInp@parameters[[i]]),
                sep = "\n", file = zz_tfl
              )
              close(zz_tfl)
            }
          }
        }
      }
    }
  }
  if (AbstractModel) try(close(zz_data_pyomo))
  if (!AbstractModel) try(close(zz_inp_file))
  npar2 <- (grep("^model[.]obj ", run_code)[1] - 1)
  cat(run_code[npar:npar2], sep = "\n", file = zz_mod)
  ## Add constraint equation
  if (length(scen@modInp@user_constraints) > 0) {
    cat("\n", file = zz_constr)
    for (i in seq_along(scen@modInp@user_constraints)) {
      eqt <- scen@modInp@user_constraints[[i]]
      if (AbstractModel) {
        cat(.equation.from.gams.to.pyomo.AbstractModel(eqt$equation),
          sep = "\n", file = zz_constr
        )
      } else {
        cat(.equation.from.gams.to.pyomo(eqt$equation),
          sep = "\n", file = zz_constr
        )
      }
    }
  }
  ## Add costs equation
  {
    cat("\n", file = zz_costs)
    if (AbstractModel) {
      cat(.equation.from.gams.to.pyomo.AbstractModel(
        scen@modInp@user_costs
      ), sep = "\n", file = zz_costs)
    } else {
      cat(.equation.from.gams.to.pyomo(
        scen@modInp@user_costs
      ), sep = "\n", file = zz_costs)
    }
  }
  cat(run_code[-(1:npar2)], sep = "\n", file = zz_mod)
  if (AbstractModel) {
    cat('f = open("output/raw_data_set.csv","w");\n', file = zz_mod)
    cat("f.write('set,value\\n')\n", file = zz_mod)
    for (tmp in scen@modInp@parameters[
      sapply(scen@modInp@parameters, function(x) x@type == "set")
    ]) {
      cat("for i in instance.", tmp@name, ":\n    f.write('", tmp@name,
        ",' + str(i) + '\\n')\n",
        sep = "", file = zz_mod
      )
    }
    cat("f.close()\n", file = zz_mod)
  }
  close(zz_mod)
  # the suffixes that bring the duals back, declared before the solve
  if (!is.null(arg$duals) && !AbstractModel) {
    cat(.pyomo_dual_suffixes(), sep = "\n", file = zz_constr)
  }
  close(zz_constr)
  close(zz_costs)
  zz_modout <- file(fp(arg$solver.dir, "/output.py"), "w")
  # Arrow solution output: write each variable DIRECTLY as Arrow IPC (no CSV
  # round-trip). Inject a `_VarFile` class (a drop-in for the CSV file handle: the
  # unchanged `f.write(...)` / `f.close()` calls accumulate rows and emit
  # `output/<var>.arrow` on close) and retarget the per-variable
  # `open("output/v<Name>.csv")` (Concrete) / `open("output/" + str(v) + ".csv")`
  # (Abstract) to `open_var(...)`. Meta files (variable_list / raw_data_set / log)
  # keep streaming CSV. CSV output is unchanged when not Arrow.
  .im_fmt <- scen@settings@solver$import_format
  if (.is_arrow_exchange(.im_fmt)) {
    cat(.pyomo_arrow_output_helpers(format = .im_fmt), sep = "\n",
        file = zz_modout)
    run_codeout <- gsub(
      'open\\("output/(v[A-Z][A-Za-z0-9_]*)\\.csv", "w"\\)',
      'open_var("output/\\1.csv")', run_codeout
    )
    run_codeout <- gsub(
      'open\\("output/" \\+ str\\(v\\) \\+ "\\.csv", "w"\\)',
      'open_var("output/" + str(v) + ".csv")', run_codeout
    )
  }
  cat(run_codeout, sep = "\n", file = zz_modout)
  if (!is.null(arg$duals)) {
    if (AbstractModel) {
      warning("`duals` is not available with a Pyomo abstract model; none ",
              "are written.", call. = FALSE)
    } else {
      for (k in .DUAL_KINDS) {
        dir.create(fp(arg$solver.dir, "output", "duals", k), recursive = TRUE,
                   showWarnings = FALSE)
      }
      cat(.pyomo_dual_output(run_code, scen, arg$duals), sep = "\n",
          file = zz_modout)
    }
  }
  close(zz_modout)
  .write_inc_files(arg, scen, ".py")
  if (is.null(scen@settings@solver$cmdline) || scen@settings@solver$cmdline == "") {
    fpath <- get_python_path()
    if (!is.null(fpath)) {
      scen@settings@solver$cmdline <- fp(fpath, "python energyRt.py")
    } else {
      scen@settings@solver$cmdline <- "python energyRt.py"
    }
  }
  scen@settings@solver$code <- c(
    "energyRt.py", "output.py", "inc_constraints.py",
    "inc_costs.py", "inc_solver.py"
  )
  scen
}

.rem_col_pyomo_concrete <- function(x, nn, rmm) {
  for (i in 2:length(x)) {
    tt <- gsub("[)][)].*", "", x[i])
    til <- substr(x[i], nchar(tt) + 3, nchar(x[i]))
    mm <- strsplit(tt, "[,]")[[1]][-rmm]
    if (length(mm) == 0) {
      x[i] <- paste0(nn, til)
    } else {
      x[i] <- paste0(nn, ".get((", paste0(mm, collapse = ", "), "))", til)
    }
  }
  return(paste0(x, collapse = ""))
}

# Generate PYOMO code, return character vector
.toPyomo <- function(obj) {
  as_numpar <- function(data, name, name2, def) {
    # no infinity literal in a Pyomo coefficient; see `.glpk_default()` in
    # write_glpk.R for why the substitute is unreachable and fail-closed.
    # BOTH signs: a floor's `defVal = -Inf` reached the emitted source as the
    # bare token `-Inf`, which Python has no binding for, so importing
    # `inc_constraints.py` died with a NameError.
    if (def == Inf || def == -Inf) def <- 0
    if (ncol(obj@data) == 1) {
      if (nrow(obj@data) == 1) def <- obj@data[[1]]
      return(paste0("# ", name, name2, "\n", name, " = toPar(set(), ",
                    def, ")\n"))
    } else {
      data <- data[data$value != Inf & data$value != def, ]
      if (nrow(data) == 0) {
        rtt <- paste0("# ", name, name2, "\n", name, " = toPar(set(), ",
                      def, ")\n")
        return(rtt)
      }
      rtt <- paste0("# ", name, name2, "\ntmp = {} \n")
      kk <- paste0("tmp[('", data[[1]])
      for (i in seq_len(ncol(data) - 2) + 1) {
        kk <- paste0(kk, "', '", data[[i]])
      }
      kk <- paste0(kk, "')] = ", data[["value"]])
      kk <- c(
        rtt, paste0(kk, collapse = "\n"), "\n\n",
        paste0(name, " = toPar(tmp, ", def, ")\n")
      )
      return(kk)
    }
  }
  obj@data <- get_data_slot(obj)
  if (obj@type == "set") {
    tmp <- ""
    if (nrow(obj@data) > 0) {
      tmp <- paste0("['", paste0(sort(obj@data[[1]]), collapse = "', '"), "']")
    }
    return(c(paste0("# ", obj@name), paste0("\n", obj@name, " = set(", tmp, ");")))
  } else if (obj@type == "map") {
    ret <- paste0("# ", obj@name, "(", paste0(obj@dimSets, collapse = ", "), ")")
    if (nrow(obj@data) == 0) {
      return(c(ret, paste0("\n", obj@name, " = set();")))
    } else {
      return(c(ret, paste0(
        "\n", obj@name, " = set([",
        paste0(paste0("('", apply(
          obj@data, 1,
          function(x) paste(x, collapse = "', '")
        ), "')"), collapse = ",\n"), "]);"
      )))
    }
  } else if (obj@type == "numpar") {
    return(as_numpar(
      obj@data, obj@name, gsub(
        "[(][)]", "",
        paste0("(", paste0(obj@dimSets, collapse = ", "), ")")
      ),
      obj@defVal
    ))
  } else if (obj@type == "bounds") {
    hh <- gsub("[(][)]", "",
               paste0("(", paste0(obj@dimSets, collapse = ", "), ")")
               )
    return(c(
      as_numpar(
        select(filter(obj@data, type == "lo"), -type),
        paste(obj@name, "Lo", sep = ""), hh, obj@defVal[1]
      ),
      as_numpar(
        select(filter(obj@data, type == "up"), -type),
        paste(obj@name, "Up", sep = ""), hh, obj@defVal[2]
      )
    ))
  } else {
    stop(paste0(
      "Error: .toPyomo: unknown parameter type: ",
      obj@type, " / ", obj@name
    ))
  }
}

.toPyomoAbstractModel <- function(obj) {
  as_numpar <- function(data, name, name2, def) {
    if (ncol(obj@data) == 1) {
      if (nrow(data) != 0) def <- data$value
      return(paste0("# ", name, "\nparam ", name, " := ", def, ";\n"))
    } else {
      data <- data[data$value != Inf & data$value != def, ]
      rtt <- paste0("# ", name, name2, "\nparam ", name, " default ", def, " := ")
      if (nrow(data) == 0) {
        return(paste0("# ", name, name2, " no data except default\n"))
      }
      kk <- paste0("  ", data[[1]])
      for (i in seq_len(ncol(data) - 2) + 1) {
        kk <- paste0(kk, " ", data[[i]])
      }
      kk <- paste0(kk, " ", data[["value"]])
      kk <- c(rtt, paste0(kk, collapse = "\n"), "\n;\n")
      return(kk)
    }
  }
  obj@data <- get_data_slot(obj)
  if (obj@type == "set") {
    tmp <- ""
    if (nrow(obj@data) > 0) {
      tmp <- paste0("\n  ", sort(obj@data[[1]]), collapse = "")
    }
    return(c(paste0("# ", obj@name), paste0("\nset ", obj@name, " := ", tmp, ";")))
  } else if (obj@type == "map") {
    ret <- paste0("# ", obj@name, "(", paste0(obj@dimSets, collapse = ", "), ")")
    if (nrow(obj@data) == 0) {
      return(c(ret, paste0("set ", obj@name, " := ;")))
    } else {
      return(c(ret, paste0("set ", obj@name, " := \n", paste0(paste0("  ", apply(
        obj@data, 1,
        function(x) paste(x, collapse = " ")
      ), "\n"), collapse = ""), ";")))
    }
  } else if (obj@type == "numpar") {
    return(as_numpar(
      obj@data, obj@name,
      paste0("(", paste0(obj@dimSets, collapse = ", "), ")"), obj@defVal
    ))
  } else if (obj@type == "bounds") {
    hh <- paste0("(", paste0(obj@dimSets, collapse = ", "), ")")
    return(c(
      as_numpar(
        select(filter(obj@data, type == "lo"), -type),
        paste(obj@name, "Lo", sep = ""), hh, obj@defVal[1]
      ),
      as_numpar(
        select(filter(obj@data, type == "up"), -type),
        paste(obj@name, "Up", sep = ""), hh, obj@defVal[2]
      )
    ))
  } else {
    stop(paste0(
      "Error: .toPyomoAbstractModel: unknown parameter type: ",
      obj@type, " / ", obj@name
    ))
  }
}

.toPyomSQLite <- function(obj) {
  as_numpar <- function(data, name, name2, def) {
    # no infinity literal in a Pyomo coefficient; see `.glpk_default()` in
    # write_glpk.R for why the substitute is unreachable and fail-closed.
    # BOTH signs: a floor's `defVal = -Inf` reached the emitted source as the
    # bare token `-Inf`, which Python has no binding for, so importing
    # `inc_constraints.py` died with a NameError.
    if (def == Inf || def == -Inf) def <- 0
    if (ncol(obj@data) == 1) {
      stop(".toPyomSQLite: check @data in ", obj@name)
    } else {
      data <- data[data$value != Inf & data$value != def, , drop = F]
      if (nrow(data) == 0) {
        rtt <- paste0("# ", name, name2, "\n", name, " = toPar(set(), ",
                      def, ")\n")
        return(rtt)
      }
      rtt <- paste0("# ", name, name2, "\n")
      kk <- paste0(name, ' = toPar(read_dict("', name, '"), ',
                   def, ")\n")
      return(kk)
    }
  }
  obj@data <- get_data_slot(obj)
  if (obj@type == "set") {
    tmp <- ""
    if (nrow(obj@data) > 0) {
      tmp <- paste0("read_set('", obj@name, "')")
    }
    return(c(paste0("# ", obj@name),
             paste0("\n", obj@name, " = set(", tmp, ")")))
  } else if (obj@type == "map") {
    ret <- paste0("# ", obj@name, "(", paste0(obj@dimSets, collapse = ", "), ")")
    if (nrow(obj@data) == 0) {
      return(c(ret, paste0("\n", obj@name, " = set();")))
    } else {
      tmp <- paste0("read_set('", obj@name, "')")
      return(c(ret, paste0("\n", obj@name, " = set(", tmp, ")")))
    }
  } else if (obj@type == "numpar") {
    return(as_numpar(
      obj@data,
      obj@name,
      paste0("(", paste0(obj@dimSets, collapse = ", "), ")"),
      obj@defVal
    ))
  } else if (obj@type == "bounds") {
    hh <- paste0("(", paste0(obj@dimSets, collapse = ", "), ")")
    return(c(
      as_numpar(
        select(filter(obj@data, type == "lo"), -type),
        paste(obj@name, "Lo", sep = ""), hh, obj@defVal[1]
      ),
      as_numpar(
        select(filter(obj@data, type == "up"), -type),
        paste(obj@name, "Up", sep = ""), hh, obj@defVal[2]
      )
    ))
  } else {
    stop(paste0("Error: .toPyomo: unknown parameter type: ",
                obj@type, " / ", obj@name))
  }
}

.generate.pyomo.par <- function(param) {
  decl <- NULL
  # Generate set declaration
  for (tmp in param[sapply(param, function(x) x@type == "set")]) {
    decl <- c(decl, paste0("model.", tmp@name, " = Set();"))
  }
  # Generate map declaration
  for (tmp in param[sapply(param, function(x) x@type == "map")]) {
    decl <- c(decl, paste0(
      "model.", tmp@name, " = Set(within = ",
      paste0("model.", .removeEndSet(tmp@dimSets), collapse = "*"),
      ");"
    ))
  }
  value_or_zero <- function(x) {
    if (x == Inf || x == -Inf) {
      return(0)
    }
    return(x)
  }
  # Generate numpar parameter declaration
  for (tmp in param[sapply(param, function(x) x@type == "numpar")]) {
    decl <- c(
      decl,
      paste0(
        "model.", tmp@name, " = Param(",
        paste0("model.", .removeEndSet(tmp@dimSets), collapse = "*"),
        ", default = ", value_or_zero(tmp@defVal), ");"
      )
    )
  }
  # Generate bounds parameter declaration
  for (tmp in param[sapply(param, function(x) x@type == "bounds")]) {
    decl <- c(
      decl,
      paste0(
        "model.", tmp@name, "Lo = Param(",
        paste0("model.", .removeEndSet(tmp@dimSets), collapse = "*"),
        ", default = ",
        value_or_zero(tmp@defVal[1]), ");"
      ),
      paste0(
        "model.", tmp@name, "Up = Param(",
        paste0("model.", .removeEndSet(tmp@dimSets), collapse = "*"),
        ", default = ",
        value_or_zero(tmp@defVal[2]), ");"
      )
    )
  }
  decl <- gsub("[(]model.,", "(", decl)
  decl
}

# Translate GAMS constraints to Pyomo ####

## Function
.get_pyomo_loop_fast <- function(set_loop, set_cond, add_cond = NULL) {
  if (!is.null(set_cond) && substr(set_cond, 1, 1) == "(") {
    set_cond <- sub("^[(]", "", sub("[)]$", "", set_cond))
  }
  set_loop <- sub("^[(]", "", sub("[)]$", "", set_loop))
  xx <- .generate_loop_pyomo(set_loop, set_cond)
  rs <- xx$first
  if (!is.null(xx$end) || !is.null(add_cond)) {
    rs <- paste0(rs, " ", paste0(xx$end, add_cond, collapse = " and "))
  }
  rs <- paste0(rs, "")
  rs
}

.generate_loop_pyomo <- function(set_num, set_loop) {

  # Consdition split and divet by subset
  while (!is.null(set_loop) && substr(set_loop, 1, 1) == "(" &&
         substr(set_loop, nchar(set_loop), nchar(set_loop)) == ")") {
    set_loop <- substr(set_loop, 2, nchar(set_loop) - 1)
  }
  while (!is.null(set_num) && substr(set_num, 1, 1) == "(" &&
         substr(set_num, nchar(set_num), nchar(set_num)) == ")") {
    set_num <- substr(set_num, 2, nchar(set_num) - 1)
  }
  cnd <- gsub(" ", "", strsplit(set_loop, "and ")[[1]])
  cnd_slice <- strsplit(gsub("(.*[(]|[)]| )", "",
                             strsplit(set_loop, "and ")[[1]]), ",")
  cnd_slice <- lapply(cnd_slice, .aliasName)
  names(cnd_slice) <- gsub("[(].*", "", cnd)
  cnd0 <- gsub("[(].*", "", cnd)

  set_num1 <- strsplit(gsub("[[:blank:]]", "", set_num), ",")[[1]]
  set_num2 <- .aliasName(set_num1)
  names(set_num2) <- set_num1
  rs <- paste0(
    "(", paste0(set_num2, collapse = ", "), ") in ",
    "itertools.product"[length(set_num2) > 1],
    "(", paste0("", .removeEndSet(names(set_num2)), collapse = ","), ")"
  )
  if (length(cnd_slice) != 0) {
    # A condition map over ONE index is folded into the comprehension's source
    # (iterate the map, do not filter the full set). Only maps whose index is
    # one of the loop's own sets can be: `kk[ff]` is NA otherwise, and the
    # rename below was then a silent no-op that dropped the condition from the
    # source AND from the filter. Those stay in `cnd_slice` as `if ... in ...`.
    ff <- character(0)
    kk <- seq_along(set_num2)
    names(kk) <- set_num2
    fl <- (sapply(cnd_slice, length) == 1)
    if (any(fl)) {
      ff <- c(cnd_slice[fl], recursive = TRUE)
      ff <- ff[!duplicated(ff)]
      names(ff) <- gsub("[.].*", "", names(ff))
      ff <- ff[!is.na(kk[ff])]
    }
    if (length(ff) > 0) {
      names(set_num2) <- .removeEndSet(names(set_num2))
      names(set_num2)[kk[ff]] <- names(ff)
      rs <- paste0(
        "(", paste0(set_num2, collapse = ", "), ") in ",
        "itertools.product"[length(set_num2) > 1],
        "(", paste0("", names(set_num2), collapse = ","), ")"
      )
      cnd_slice <- cnd_slice[!(names(cnd_slice) %in% names(ff))]
    }
    if (length(cnd_slice) != 0) {
      iii <- c(lapply(cnd_slice, paste0, collapse = ", "), recursive = TRUE)
      iii[grep(",", iii)] <- paste0("(", iii[grep(",", iii)], ")")
      rs <- paste0(rs, " if ", paste0(paste0(iii, " in ", names(cnd_slice)),
                                      collapse = " and "))
    }
  }
  list(first = NULL, end = rs)
}

.get_pyomo_loop_fast2 <- function(tx) {
  if (any(grep("[$]", tx))) {
    beg <- gsub("[$].*", "", tx)
    end <- substr(tx, nchar(beg) + 2, nchar(tx))
  } else {
    beg <- tx
    end <- NULL
  }
  .get_pyomo_loop_fast(beg, end)
}

.get.bracket.pyomo <- function(tmp) {
  brk0 <- gsub("[^)(]", "", tmp)
  brk <- cumsum(c("(" = 1, ")" = -1)[strsplit(brk0, "")[[1]]])
  k <- seq_along(brk)[brk == 0][1]
  end <- sub(paste0("^", paste0(paste0("[", names(brk)[1:(k - 1)], "]"),
                                rep("[^)(]*", k - 1), collapse = ""),
                    names(brk)[k]), "", tmp)
  list(beg = substr(tmp, 1, nchar(tmp) - nchar(end)), end = end)
}

.handle.sum.pyomo <- function(tmp) {
  hh <- .get.bracket.pyomo(tmp)
  a1 <- sub("^[(]", "", sub("[)]$", "", hh$beg))
  a2 <- a1
  while (substr(a2, 1, 1) != ",") {
    a2 <- gsub("^([[:alnum:]]|[+]|[-]|[*]|[$])*", "", a2)
    if (substr(a2, 1, 1) == "(") {
      a2 <- .get.bracket.pyomo(a2)$end
    }
  }
  paste0(
    "(", .eqt.to.pyomo(substr(a2, 2, nchar(a2))), " for ",
    .get_pyomo_loop_fast2(substr(a1, 1, nchar(a1) - nchar(a2))), ")",
    .eqt.to.pyomo(hh$end)
  )
}
.eqt.to.pyomo <- function(tmp) {
  rs <- ""
  while (nchar(tmp) != 0) {
    tmp <- gsub("^[ ]*", "", tmp)
    if (substr(tmp, 1, 4) == "sum(") {
      rs <- paste0(rs, "sum", .handle.sum.pyomo(substr(tmp, 4, nchar(tmp))))
      tmp <- ""
    # changing pattern to include scientific numbers
    } else if (any(grep("^([.[:digit:]_]([eE][-+]?\\d+)?|[+]\\s*|[-]\\s*|[ ]|[*])",
                        tmp))) {
      a3 <- gsub("^([.[:digit:]_]([eE][-+]?\\d+)?|[+]\\s*|[-]\\s*|[ ]|[*])",
                 "", tmp)
      rs <- paste0(rs, substr(tmp, 1, nchar(tmp) - nchar(a3)))
      tmp <- a3
    } else if (substr(tmp, 1, 1) %in% c("m", "v", "p")) {
      a1 <- sub("^[[:alnum:]_]*", "", tmp)
      vrb <- paste0("model.", substr(tmp, 1, nchar(tmp) - nchar(a1)))
      a2 <- .get.bracket.pyomo(a1)
      arg <- paste0("", paste0(.aliasName(
        strsplit(gsub("[() ]", "", a2$beg), ",")[[1]]), collapse = ", "), "")
      if (nchar(a2$end) > 1 && substr(a2$end, 1, 1) == "$") {
        # There are condition
        arg2 <- arg
        if (any(grep(",", arg2))) arg2 <- paste0("(", arg2, ")")
        rs <- paste0(
          rs, "(", vrb, "[", arg, "] ", "if ", arg2, " in model.",
          gsub("([$]|[(].*)", "", a2$end),
          " else 0)", .eqt.to.pyomo(gsub("^[^)]*[)]", "", a2$end))
        )
        tmp <- ""
      } else {
        rs <- paste0(
          rs, vrb, "[", arg, "]",
          .eqt.to.pyomo(a2$end)
        )
        tmp <- ""
      }
    } else if (substr(tmp, 1, 1) == "=") {
      rs <- paste0(rs, c("g" = ">=", "e" = "==", "l" = "<=")[substr(tmp, 2, 2)])
      tmp <- substr(tmp, 4, nchar(tmp))
    } else if (substr(tmp, 1, 1) == ";") {
      rs <- paste0(rs, ");")
      tmp <- substr(tmp, 2, nchar(tmp))
    } else {
      stop("Cannot parse the equation template; unrecognised token at: ",
           substr(tmp, 1, 40), call. = FALSE)
    }
  }
  rs
}

# equation declaration
.equation.from.gams.to.pyomo <- function(eqt) {
  declaration <- gsub("[.][.].*", "", eqt)
  rs <- paste0("model.", gsub("[$.(].*", "", eqt), " = Constraint(")

  if (nchar(declaration) != nchar(gsub("[($].*", "", declaration))) {
    rs <- paste0(
      rs, "", gsub("[(].*", "", gsub(".*[$]", "", declaration)),
      ", rule = lambda model, ",
      paste0(.aliasName(
        strsplit(gsub("(.*[(]|[)]|[[:blank:]]*)", "", declaration), ",")[[1]]),
        collapse = ", "
      ), " : "
    )
  } else {
    rs <- paste0(rs, "rule = lambda model : ")
  }
  rs <- paste0(rs, "model.fornontriv + ",
               .eqt.to.pyomo(gsub(".*[.][.][ ]*", "", eqt)))
  # Change parameter notation
  spl <- strsplit(rs, "model[.]p")[[1]]
  if (length(spl) > 1) {
    cnd <- grep("^[[:alnum:]_]*[[]", spl[-1]) + 1
    rst <- sub("[^]]*[]]", "", spl[cnd])
    frs <- substr(spl[cnd], 1, nchar(spl[cnd]) - nchar(rst))
    spl[cnd] <- paste0(gsub("[]]", "))", gsub("[[]", ".get((", frs)), rst)
    rs <- paste0(spl, collapse = "p")
  }
  spl <- strsplit(rs, "model[.]m")[[1]]
  if (length(spl) > 1) {
    cnd <- grep("^[[:alnum:]_]*[[]", spl[-1]) + 1
    rst <- sub("[^]]*[]]", "", spl[cnd])
    frs <- substr(spl[cnd], 1, nchar(spl[cnd]) - nchar(rst))
    spl[cnd] <- paste0(gsub("[]]", ")]", gsub("[[]", "[(", frs)), rst)
    rs <- paste0(spl, collapse = "m")
  }
  rs
}

# Generate vector .alias_set (from gams to alias) and set_alias


## Function
.get_pyomo.jump_loop_fast <- function(set_loop, set_cond, add_cond = NULL) {
  if (!is.null(set_cond) && substr(set_cond, 1, 1) == "(") {
    set_cond <- sub("^[(]", "", sub("[)]$", "", set_cond))
  }
  set_loop <- sub("^[(]", "", sub("[)]$", "", set_loop))
  xx <- .generate_loop_pyomo.jump(set_loop, set_cond)
  rs <- xx$first
  if (!is.null(xx$end) || !is.null(add_cond)) {
    rs <- paste0(rs, " ", paste0(xx$end, add_cond, collapse = " and "))
  }
  rs <- paste0(rs, "")
  rs
}

.generate_loop_pyomo.jump <- function(set_num, set_loop) {

  # Consdition split and divet by subset
  while (!is.null(set_loop) && substr(set_loop, 1, 1) == "(" &&
         substr(set_loop, nchar(set_loop), nchar(set_loop)) == ")") {
    set_loop <- substr(set_loop, 2, nchar(set_loop) - 1)
  }
  while (!is.null(set_num) && substr(set_num, 1, 1) == "(" &&
         substr(set_num, nchar(set_num), nchar(set_num)) == ")") {
    set_num <- substr(set_num, 2, nchar(set_num) - 1)
  }
  cnd <- gsub(" ", "", strsplit(set_loop, "and ")[[1]])
  cnd_slice <- strsplit(gsub("(.*[(]|[)]| )", "",
                             strsplit(set_loop, "and ")[[1]]), ",")
  cnd_slice <- lapply(cnd_slice, .aliasName)
  names(cnd_slice) <- gsub("[(].*", "", cnd)
  cnd0 <- gsub("[(].*", "", cnd)

  set_num1 <- strsplit(gsub("[[:blank:]]", "", set_num), ",")[[1]]
  set_num2 <- .aliasName(set_num1)
  names(set_num2) <- set_num1
  rs <- paste0("(",
               paste0(set_num2, collapse = ", "), ") in (",
               paste0("model.", .removeEndSet(names(set_num2)), collapse = "*"),
               ")")
  if (length(cnd_slice) != 0) {
    fl <- (sapply(cnd_slice, length) == 1)
    if (any(fl)) {
      ff <- c(cnd_slice[fl], recursive = TRUE)
      ff <- ff[!duplicated(ff)]
      names(ff) <- gsub("[.].*", "", names(ff))
      kk <- seq_along(set_num2)
      names(kk) <- set_num2
      names(set_num2) <- .removeEndSet(names(set_num2))
      names(set_num2)[kk[ff]] <- names(ff)
      rs <- paste0("(", paste0(set_num2, collapse = ", "), ") in (",
                   paste0("model.", names(set_num2), collapse = "*"), ")")
      cnd_slice <- cnd_slice[!(names(cnd_slice) %in% names(ff))]
      if (length(cnd_slice) != 0) {
        iii <- c(lapply(cnd_slice, paste0, collapse = ", "), recursive = TRUE)
        iii[grep(",", iii)] <- paste0("(", iii[grep(",", iii)], ")")
        rs <- paste0(rs, " if ",
                     paste0(paste0(iii, " in model.", names(cnd_slice)),
                            collapse = " and "))
      }
    } else {
      iii <- c(lapply(cnd_slice, paste0, collapse = ", "), recursive = TRUE)
      iii[grep(",", iii)] <- paste0("(", iii[grep(",", iii)], ")")
      rs <- paste0(rs, " if ",
                   paste0(paste0(iii, " in model.", names(cnd_slice)),
                          collapse = " and "))
    }
  }
  list(first = NULL, end = rs)
}

.get_pyomo.jump_loop_fast2 <- function(tx) {
  if (any(grep("[$]", tx))) {
    beg <- gsub("[$].*", "", tx)
    end <- substr(tx, nchar(beg) + 2, nchar(tx))
  } else {
    beg <- tx
    end <- NULL
  }
  .get_pyomo.jump_loop_fast(beg, end)
}

.get.bracket.pyomo.jump <- function(tmp) {
  brk0 <- gsub("[^)(]", "", tmp)
  brk <- cumsum(c("(" = 1, ")" = -1)[strsplit(brk0, "")[[1]]])
  k <- seq_along(brk)[brk == 0][1]
  end <- sub(paste0("^", paste0(paste0("[", names(brk)[1:(k - 1)], "]"),
                                rep("[^)(]*", k - 1), collapse = ""), names(brk)[k]), "", tmp)
  list(beg = substr(tmp, 1, nchar(tmp) - nchar(end)), end = end)
}

.handle.sum.pyomo.jump <- function(tmp) {
  hh <- .get.bracket.pyomo.jump(tmp)
  a1 <- sub("^[(]", "", sub("[)]$", "", hh$beg))
  a2 <- a1
  while (substr(a2, 1, 1) != ",") {
    a2 <- gsub("^([[:alnum:]]|[+]|[-]|[*]|[$])*", "", a2)
    if (substr(a2, 1, 1) == "(") {
      a2 <- .get.bracket.pyomo.jump(a2)$end
    }
  }
  paste0(
    "(", .eqt.to.pyomo.jump(substr(a2, 2, nchar(a2))),
    " for ",
    .get_pyomo.jump_loop_fast2(substr(a1, 1, nchar(a1) - nchar(a2))), ")",
    .eqt.to.pyomo.jump(hh$end)
  )
}

.eqt.to.pyomo.jump <- function(tmp) {
  rs <- ""
  while (nchar(tmp) != 0) {
    tmp <- gsub("^[ ]*", "", tmp)
    if (substr(tmp, 1, 4) == "sum(") {
      rs <- paste0(rs, "sum", .handle.sum.pyomo.jump(substr(tmp, 4, nchar(tmp))))
      tmp <- ""
    } else if (any(grep("^([.[:digit:]]|[+]|[-]|[ ]|[*])", tmp))) {
      a3 <- gsub("^([.[:digit:]_]|[+]|[-]|[ ]|[*])*", "", tmp)
      rs <- paste0(rs, substr(tmp, 1, nchar(tmp) - nchar(a3)))
      tmp <- a3
    } else if (substr(tmp, 1, 1) %in% c("m", "v", "p")) {
      a1 <- sub("^[[:alnum:]_]*", "", tmp)
      vrb <- paste0("model.", substr(tmp, 1, nchar(tmp) - nchar(a1)))
      a2 <- .get.bracket.pyomo.jump(a1)
      arg <- paste0("", paste0(
        .aliasName(strsplit(gsub("[() ]", "", a2$beg), ",")[[1]]),
        collapse = ", "), "")
      if (nchar(a2$end) > 1 && substr(a2$end, 1, 1) == "$") {
        # There are condition
        arg2 <- arg
        if (any(grep(",", arg2))) arg2 <- paste0("(", arg2, ")")
        rs <- paste0(
          rs, "(", vrb, "[", arg, "] ", "if ", arg2, " in model.",
          gsub("([$]|[(].*)", "", a2$end),
          " else 0)", .eqt.to.pyomo.jump(gsub("^[^)]*[)]", "", a2$end))
        )
        tmp <- ""
      } else {
        rs <- paste0(
          rs, vrb, "[", arg, "]",
          .eqt.to.pyomo.jump(a2$end)
        )
        tmp <- ""
      }
    } else if (substr(tmp, 1, 1) == "=") {
      rs <- paste0(rs, c("g" = ">=", "e" = "==", "l" = "<=")[substr(tmp, 2, 2)])
      tmp <- substr(tmp, 4, nchar(tmp))
    } else if (substr(tmp, 1, 1) == ";") {
      rs <- paste0(rs, ");")
      tmp <- substr(tmp, 2, nchar(tmp))
    } else {
      stop("Cannot parse the equation template; unrecognised token at: ",
           substr(tmp, 1, 40), call. = FALSE)
    }
  }
  rs
}

# equation declaration
.equation.from.gams.to.pyomo.AbstractModel <- function(eqt) {
  declaration <- gsub("[.][.].*", "", eqt)
  rs <- paste0("model.", gsub("[$.(].*", "", eqt), " = Constraint(")

  if (nchar(declaration) != nchar(gsub("[($].*", "", declaration))) {
    rs <- paste0(
      rs, "model.", gsub("[(].*", "", gsub(".*[$]", "", declaration)),
      ", rule = lambda model, ",
      paste0(.aliasName(
        strsplit(gsub("(.*[(]|[)]|[[:blank:]]*)", "", declaration), ",")[[1]]),
        collapse = ", "
      ), " : "
    )
  } else {
    rs <- paste0(rs, "rule = lambda model : ")
  }
  rs <- paste0(rs, "model.fornontriv + ",
               gsub("[[][]]", "",
                    .eqt.to.pyomo.jump(gsub(".*[.][.][ ]*", "", eqt))))
  rs
}

# Python `_VarFile` helper for DIRECT per-variable Arrow solution output. A drop-in
# for the CSV file handle: `open_var()` replaces `open(..., "w")`; the unchanged
# `f.write(s)` / `f.close()` calls accumulate rows (the first write is the CSV
# header line) and write `output/<var>.<ext>` on close in the format and codec
# the exchange options name, typing the `value` column float64, year/yearp
# int64, and the dimension columns string. Injected by `.write_model_PYOMO`
# only when the solution is imported as Arrow.
.pyomo_arrow_output_helpers <- function(
    format = get_exchange_format(),
    compression = get_exchange_compression(),
    level = get_exchange_compression_level()) {
  parquet <- identical(tolower(format), "parquet")
  compression <- tolower(compression)
  # `compression_level` is a zstd-only argument in pyarrow, as in arrow's R API
  lvl <- if (identical(compression, "zstd")) {
    paste0(", compression_level=", as.integer(level))
  } else {
    ""
  }
  writer <- if (parquet) {
    paste0('        _pq.write_table(_pa.table(arrs, names=self.header), ',
           'self.base + ".parquet", compression="', compression, '"', lvl, ')')
  } else {
    paste0('        _feather.write_feather(_pa.table(arrs, names=self.header), ',
           'self.base + ".arrow", compression="', compression, '"', lvl, ')')
  }
  c(
    # The data loader (energyRtConcrete.py) has already imported pyarrow and
    # exits with an actionable message if it is missing; by the time the
    # solution is written the dependency is known to be present.
    "import pyarrow as _pa",
    if (parquet) "import pyarrow.parquet as _pq" else
      "import pyarrow.feather as _feather",
    "",
    "",
    "class _VarFile:",
    "    def __init__(self, csvpath):",
    "        self.base = csvpath[:-4]",
    "        self.header = None",
    "        self.rows = []",
    "",
    "    def write(self, s):",
    "        for line in s.splitlines():",
    "            if not line:",
    "                continue",
    '            parts = line.split(",")',
    "            if self.header is None:",
    "                self.header = parts",
    "            else:",
    "                self.rows.append(parts)",
    "",
    "    def close(self):",
    "        def _f(v):",
    "            try:",
    "                return float(v)",
    "            except (ValueError, TypeError):",
    "                return None",
    "        arrs = []",
    "        for i, c in enumerate(self.header):",
    "            vals = [r[i] for r in self.rows]",
    '            if c == "value":',
    "                arrs.append(_pa.array([_f(v) for v in vals], type=_pa.float64()))",
    '            elif c in ("year", "yearp"):',
    "                arrs.append(_pa.array([int(v) for v in vals], type=_pa.int64()))",
    "            else:",
    "                arrs.append(_pa.array([str(v) for v in vals], type=_pa.string()))",
    writer,
    "",
    "",
    "def open_var(csvpath):",
    "    return _VarFile(csvpath)",
    ""
  )
}


# Duals on the Pyomo route ---------------------------------------------------
#
# Pyomo returns duals and reduced costs through two suffixes declared on the
# model before the solve (`.pyomo_dual_suffixes()`); the constraints are
# components of the model under their own names, so the statements written
# after the solve (`.pyomo_dual_output()`) walk them. The layout is the one
# `read_solution()` reads (see `.glpk_dual_output()`).
#' @noRd
.pyomo_dual_suffixes <- function() {
  c("model.dual = Suffix(direction=Suffix.IMPORT)",
    "model.rc = Suffix(direction=Suffix.IMPORT)")
}

# The column names of a map's table, for the header of a dual file.
#' @noRd
.dual_map_cols <- function(scen, map) {
  p <- scen@modInp@parameters[[map]]
  if (is.null(p)) return(NULL)
  cols <- tryCatch(setdiff(names(get_lazy_data(p, slot = "data")), "value"),
                   error = function(e) NULL)
  if (!length(cols)) return(NULL)
  .dedup2(sub("[.][0-9]+$", "", cols))
}

#' @noRd
.pyomo_dual_output <- function(code, scen, duals) {
  txt <- paste(code, collapse = "\n")
  m <- regmatches(txt, gregexpr(
    "model[.](eq[A-Za-z0-9_]+) = Constraint\\(\\s*([A-Za-z0-9_]+)\\s*,", txt))[[1]]
  cn <- sub("^model[.](eq[A-Za-z0-9_]+) = .*$", "\\1", m)
  st <- sub("^.*Constraint\\(\\s*([A-Za-z0-9_]+)\\s*,$", "\\1", m)
  cols <- lapply(st, function(s) .dual_map_cols(scen, s))
  names(cols) <- cn
  # a row indexed by its map and by the weather years of its milestone:
  # `Constraint([(*k, wy) for k in meqX for wy in wyear if ...],`
  wy_rx <- paste0("model[.](eq[A-Za-z0-9_]+) = Constraint\\(\\s*\\[\\(\\*k, wy\\) for k in ",
                  "([A-Za-z0-9_]+) for wy in wyear")
  for (w in regmatches(txt, gregexpr(wy_rx, txt))[[1]]) {
    p <- regmatches(w, regexec(wy_rx, w))[[1]]
    mc <- .dual_map_cols(scen, p[3])
    if (!is.null(mc)) cols[[p[2]]] <- c(mc, "wyear")
  }
  for (nm in names(scen@modInp@user_constraints)) {
    cols[[paste0("eqCns", nm)]] <- .dual_map_cols(scen, paste0("mCnsForEach", nm))
  }
  cols <- cols[!vapply(cols, is.null, logical(1))]
  vcols <- lapply(.variables, function(s) s$colNames)
  vcols <- vcols[vapply(vcols, length, integer(1)) > 0L]
  dict <- function(x) {
    paste0("{", paste0('"', names(x), '": "',
                       vapply(x, paste, character(1), collapse = ","), '"',
                       collapse = ", "), "}")
  }
  c("",
    paste0("_en_ccols = ", dict(cols)),
    paste0("_en_vcols = ", dict(vcols)),
    paste0("_en_want = ", if (is.character(duals)) {
      paste0("{", paste0('"', duals, '"', collapse = ", "), "}")
    } else "None"),
    "def _en_dual_table(comp, suffix, path, cols, with_value):",
    "    rows = []",
    "    for _i in comp:",
    "        _d = suffix.get(comp[_i], 0) or 0",
    "        if _d == 0:",
    "            continue",
    "        _k = _i if isinstance(_i, tuple) else (_i,)",
    "        _r = [str(_x) for _x in _k]",
    "        if with_value:",
    "            _r.append(repr(float(pyo.value(comp[_i].body))))",
    "        _r.append(repr(float(_d)))",
    "        if with_value:",
    "            _r.append('FALSE')",
    "        rows.append(','.join(_r))",
    "    if not rows:",
    "        return",
    "    _n = len(rows[0].split(',')) - (3 if with_value else 1)",
    "    _h = cols if cols and len(cols.split(',')) == _n else ','.join('i%d' % (_j + 1) for _j in range(_n))",
    "    with open(path, 'w') as _f:",
    "        _f.write(_h + (',value,dual,decoded' if with_value else ',dual') + '\\n')",
    "        _f.write('\\n'.join(rows) + '\\n')",
    "if hasattr(model, 'dual') and len(model.dual) > 0:",
    "    for _c in model.component_objects(Constraint, active=True):",
    "        if not _c.is_indexed() or (_en_want is not None and _c.name not in _en_want):",
    "            continue",
    "        _en_dual_table(_c, model.dual, 'output/duals/constraints/' + _c.name + '.csv', _en_ccols.get(_c.name), True)",
    "    for _v in model.component_objects(Var, active=True):",
    "        if not _v.is_indexed():",
    "            continue",
    "        _en_dual_table(_v, model.rc, 'output/duals/variables/' + _v.name + '.csv', _en_vcols.get(_v.name), False)",
    "")
}
