#' Set the path to Julia installation
#'
#' @param path character. Path to Julia installation. If NULL, the system path is returned.
#'
#' @return
#' Sets the path to Julia installation in the energyRt environment options and
#' returns NULL.
#' @export
#' 
#' @rdname solver
#' @family solver julia
#'
#' @examples
#' \dontrun{
#' set_julia_path("C:/Program Files/Julia-1.10.1/bin/")
#' get_julia_path()
#' }
set_julia_path <- function(path = NULL) {
  set_solver_path("julia", path)
}

#' @export
#' @return character. Path to Julia installation.
#' @rdname solver
#' @family solver julia
get_julia_path <- function() {
  get_solver_path("julia")
}

# Functions to write Julia/JuMP model and data files
# Arrow.jl reads and writes the IPC ("feather") format only -- it has no
# parquet reader or writer. Refuse a parquet request loudly: served silently as
# feather, R would then look for `output/<var>.parquet`, find nothing, and read
# the scenario back empty.
.assert_julia_arrow_format <- function(fmt, what) {
  if (identical(tolower(fmt), "parquet")) {
    stop("The Julia/JuMP backend cannot exchange parquet: Arrow.jl reads and ",
         "writes IPC only. Set `", what, "` to \"feather\" (or use the Pyomo ",
         "backend, which supports parquet).", call. = FALSE)
  }
  invisible(TRUE)
}

# An R logical as a Julia literal, for the flags substituted into the
# generated script.
#' @noRd
.jl_bool <- function(x) if (isTRUE(x)) "true" else "false"

# The task block substituted into the generated Julia: what is being solved,
# where, with what, and which files to read afterwards. The paths are split
# into project / scenario / run for the same reason the R banner splits them --
# one absolute path to a run directory wraps and becomes the hardest line to
# read.
#
# `_EN_N_EQ_` is the number of equation families the template declares, counted
# from the template itself rather than guessed, so the progress bar's total is
# right for whatever this version of the model emits. `_EN_N_PAR_` is filled in
# later, once the data script has been written and the parameters counted.
#' @noRd
.jl_task_block <- function(run_code, arg, scen) {
  it <- .run_banner_items(scen, arg)
  # `.run_banner_items()` drops what it has nothing to say about, so a run in a
  # transient or external directory carries no `run` entry at all -- `[[` on a
  # missing name is an error, not an empty string.
  item <- function(k) if (k %in% names(it)) as.character(it[[k]]) else ""
  sv <- scen@settings@solver
  opts <- c(if (nzchar(sv$solver %||% "")) sv$solver,
            if (length(sv$inc3)) "attributes set (inc3)",
            if (!is.null(sv$threads)) paste0("threads ", sv$threads))
  sub1 <- function(code, key, value) {
    sub(paste0("_EN_", key, "_"), gsub("\\\\", "/", as.character(value %||% "")),
        code, fixed = TRUE)
  }
  run_code <- sub1(run_code, "PROJECT", item("project"))
  run_code <- sub1(run_code, "SCENARIO", scen@name)
  run_code <- sub1(run_code, "SDIR", item("scenario"))
  run_code <- sub1(run_code, "RUN", if (nzchar(item("run"))) item("run") else item("dir"))
  run_code <- sub1(run_code, "SOLVER", paste0("JuMP / ", sv$name %||% "?"))
  run_code <- sub1(run_code, "OPTIONS", paste(opts, collapse = ", "))
  run_code <- sub1(run_code, "FILES", item("logs"))
  run_code <- sub1(run_code, "VERSION",
                   as.character(utils::packageVersion("energyRt")))
  # The bar totals are counted from the template itself rather than guessed,
  # so they are right for whatever this version of the model declares. The
  # item names say which phase they belong to: variables are `v*`, equation
  # families `eq*`.
  items <- trimws(run_code)[startsWith(trimws(run_code), "en_begin(")]
  n_var <- sum(startsWith(items, 'en_begin("v'))
  n_eq <- sum(startsWith(items, 'en_begin("eq')) +
    length(scen@modInp@user_constraints) + 1L   # + the custom-cost block
  run_code <- sub1(run_code, "N_VAR", n_var)
  sub1(run_code, "N_EQ", n_eq)
}

.write_model_JuMP <- function(arg, scen) {
  # Arrow in and out unless the preset asks for the legacy RData bundle;
  # `exchange_format` supplies the default (R/exchange.R).
  scen@settings@solver <- .resolve_exchange_formats(scen@settings@solver)
  run_code <- scen@settings@sourceCode[["JuMP"]]
  run_codeout <- scen@settings@sourceCode[["JuMPOutput"]]
  # The generated script narrates in two tiers and declares both flags open;
  # resolve them from the level this call runs at. `verbose` is the task block,
  # the phase lines and the progress bars; `verbose2` replaces the bars with one
  # line per parameter and per equation -- 190 equations' worth, which is
  # level-2 detail, and the only way to see WHICH declaration is slow.
  run_code <- sub("^verbose = true$",
                  paste0("verbose = ", .jl_bool(isTRUE(arg$verbose))), run_code)
  run_code <- sub("^verbose2 = true$",
                  paste0("verbose2 = ", .jl_bool(isVerbose(2))), run_code)
  # The task the script prints before it starts: a solve is minutes of output
  # and the first question afterwards is always which run produced it.
  run_code <- .jl_task_block(run_code, arg, scen)
  # For downsize (rename?)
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
      templ <- paste0("[(]if haskey[(]", yy, "[,]")
      if (any(grep("^pCns", nn))) {
        for (www in seq_along(scen@modInp@user_constraints)) {
          mmm <- grep(templ, scen@modInp@user_constraints[[www]]$equation)
          if (any(mmm)) {
            scen@modInp@user_constraints[[www]]$equation[mmm] <-
              sapply(
                strsplit(scen@modInp@user_constraints[[www]]$equation[mmm], yy),
                .rem_jump, yy, rmm
              )
          }
        }
      } else if (any(grep("^pCosts", nn))) {
        mmm <- grep(templ, scen@modInp@user_costs)
        if (any(mmm)) {
          scen@modInp@user_costs[mmm] <-
            sapply(
              strsplit(scen@modInp@user_costs[mmm], yy),
              .rem_jump, yy, rmm
            )
        }
      } else {
        mmm <- grep(templ, run_code)
        if (any(mmm)) {
          xx <- run_code[mmm]
          ww <- strsplit(xx, templ)[[1]]
          dd <- ww[2]
          gsub("; end[)].*", "", dd)
          run_code[mmm] <- sapply(
            strsplit(run_code[mmm], templ),
            .rem_jump, yy, rmm
          )
        }
      }
    }
  }
  dir.create(fp(arg$solver.dir, "output"), showWarnings = FALSE)
  zz_data_julia <- file(fp(arg$solver.dir, "data.jl"), "w")
  zz_data_constr <- file(fp(arg$solver.dir, "inc_constraints.jl"), "w")
  zz_data_costs <- file(fp(arg$solver.dir, "/inc_costs.jl"), "w")

  # The solver's own log, on by default. The optimizer-attribute block is the
  # only hook a JuMP solve has for it, so `with_solver_log()` becomes the way
  # to name a different log rather than the only way to get one. Appended as a
  # further element -- `.write_inc_files()` writes `inc3` one line per element
  # -- and skipped when the preset already names a `log_file`, so an explicit
  # one wins. The attribute is the solver's own: a solver without one gets no
  # line (`.jump_log_line()` is NULL), since an unknown attribute stops it.
  .jlog <- .solver_log_name(arg)
  if (!is.null(.jlog) &&
      !any(grepl("log_file", scen@settings@solver$inc3, fixed = TRUE))) {
    scen@settings@solver$inc3 <- c(
      scen@settings@solver$inc3,
      .jump_log_line(.jlog, scen@settings@solver$solver))
  }
  .write_inc_solver(
    scen, arg,
    "using Cbc\nset_optimizer(model, Cbc.Optimizer)\n",
    ".jl", "Cbc"
  )
  dat <- list()
  .prg <- .progressor(along = names(scen@modInp@parameters))
  for (i in names(scen@modInp@parameters)) {
    .prg_tick(.prg, message = i)
    tmp <- .get_data_slot(scen@modInp@parameters[[i]])
    colnames(tmp) <- gsub("[.]1", "p", colnames(tmp))
    if (scen@modInp@parameters[[i]]@type != "bounds") {
      dat[[i]] <- tmp
    } else {
      tmp <- .get_data_slot(scen@modInp@parameters[[i]])
      dat[[paste0(i, "Up")]] <- select(filter(tmp, type == "up"), -type)
      dat[[paste0(i, "Lo")]] <- select(filter(tmp, type == "lo"), -type)
    }
  }
  # data.tables - > data.frames to avoid warning:
  # ┌ Warning: Conversion of RData.RExtPtr to Julia is not implemented
  # └ @ RData C:\Users\...\.julia\packages\RData\L5u8v\src\convert.jl:198
  dat <- lapply(dat, function(x) {
    if (is.data.table(x)) as.data.frame(x) else x
    })

  # Data exchange: Arrow IPC/feather (one file per table in `input/`, read in
  # Julia via Arrow.jl) by default, else the legacy single `data.RData` (read
  # via RData.jl). Arrow.jl reads IPC only, so a `parquet` request is refused
  # here rather than silently served as feather -- the two sides would then
  # disagree about the extension and the solve would read nothing.
  .ex_fmt <- scen@settings@solver$export_format
  .use_arrow <- .is_arrow_exchange(.ex_fmt)
  if (.use_arrow) .assert_julia_arrow_format(.ex_fmt, "export_format")
  if (.use_arrow) {
    in_dir <- fp(arg$solver.dir, "input")
    dir.create(in_dir, showWarnings = FALSE, recursive = TRUE)
    .check_exchange_path_len(
      in_dir, names(dat)[vapply(dat, function(d) nrow(d) > 0L, logical(1))],
      "feather")
    for (i in names(dat)) {
      # An empty table is never read by the generated code (see .toJuliaHead),
      # so writing it is pure overhead -- on a TOPIA-size model most tables
      # are empty.
      if (!nrow(dat[[i]])) next
      .write_exchange_table(dat[[i]], fp(in_dir, i), format = "feather")
    }
    cat(paste(
      # A missing Arrow.jl otherwise fails as a bare `ArgumentError: Package
      # Arrow not found`, which says nothing about how to proceed.
      'if Base.find_package("Arrow") === nothing',
      '    error("energyRt: the Julia package `Arrow` is required to read " *',
      '          "the model data. Install it with en_install_julia_pkgs() " *',
      '          "in R, or select the legacy exchange with " *',
      '          "solver_options\\$julia_highs_rdata.")',
      "end",
      "using Arrow",
      "using DataFrames",
      "dt = Dict{String, DataFrame}()",
      'for _f in readdir("input")',
      '    endswith(_f, ".arrow") || continue',
      '    dt[replace(_f, ".arrow" => "")] = DataFrame(Arrow.Table(joinpath("input", _f)))',
      "end\n", sep = "\n"),
      file = zz_data_julia)
  } else {
    save("dat", file = fp(arg$solver.dir, "data.RData"))
    cat('using RData\nusing DataFrames\ndt = load("data.RData")["dat"]\n',
      sep = "\n", file = zz_data_julia
    )
  }
  # Each parameter announces itself to the narration layer, which either ticks
  # the progress bar (level 1) or prints the name with its own elapsed time
  # (level 2). `en_begin()` closes the previous item, so the call goes BEFORE
  # the block it times; the phase's last item is closed by `en_end_phase()`.
  # This replaces an unconditional `println` per parameter -- ~200 lines of
  # console on a real model, with no way to turn it off.
  .n_par <- 0L
  for (j in c("set", "map", "numpar", "bounds")) {
    for (i in names(scen@modInp@parameters)) {
      if (scen@modInp@parameters[[i]]@type == j) {
        .n_par <- .n_par + 1L
        cat(paste0('en_begin("', i, '")\n'), file = zz_data_julia)
        # add here the line: sizehint!(PARAMETER, nrow(dt["PARAMETER"])
        cat(.toJuliaHead(scen@modInp@parameters[[i]]),
          sep = "\n", file = zz_data_julia
        )
      }
    }
  }
  close(zz_data_julia)
  # the parameters are counted while they are written, so the bar's total
  # is what this scenario actually loads
  run_code <- sub("_EN_N_PAR_", .n_par, run_code, fixed = TRUE)
  # constraints whose dual is asked for get their names as containers
  .dual_named <- list()
  if (!is.null(arg$duals)) {
    .nm <- .jump_name_constraints(run_code, arg$duals)
    run_code <- .nm$code
    .dual_named <- .nm$named
  }
  # Mod begin
  zz_mod <- file(fp(arg$solver.dir, "energyRt.jl"), "w")
  nobj <- grep("^[@]objective", run_code)[1] - 1
  cat(run_code[1:nobj], sep = "\n", file = zz_mod)
  # Add constraint
  if (length(scen@modInp@user_constraints) > 0) {
    for (i in seq_along(scen@modInp@user_constraints)) {
      eqt <- scen@modInp@user_constraints[[i]]
      .cl <- c(paste0('en_begin("', eqt$equationDeclaration2Model, '")'),
               .equation.from.gams.to.julia(eqt$equation))
      if (!is.null(arg$duals)) {
        .nm <- .jump_name_constraints(.cl, arg$duals)
        .cl <- .nm$code
        .dual_named <- c(.dual_named, .nm$named)
      }
      cat(.cl, sep = "\n", file = zz_data_constr)
    }
  }
  close(zz_data_constr)
  # Add costs
  {
    cat('en_begin("custom costs")\n', file = zz_data_costs)
    cat(.equation.from.gams.to.julia(scen@modInp@user_costs),
      sep = "\n", file = zz_data_costs
    )
  }
  close(zz_data_costs)
  cat(run_code[-(1:nobj)], sep = "\n", file = zz_mod)
  close(zz_mod)
  zz_modout <- file(fp(arg$solver.dir, "/output.jl"), "w")
  # Arrow solution output: write each variable DIRECTLY as Arrow IPC (no CSV
  # round-trip). Inject a `_VarFile` helper (a drop-in for the CSV file handle:
  # the unchanged `println(fv, ...)` / `close(fv)` calls accumulate rows and emit
  # `output/<var>.arrow` on close) and retarget only the per-variable
  # `open("output/v<Name>.csv")` to `open_var(...)`. Meta files (variable_list /
  # raw_data_set / log) keep streaming CSV. CSV output is unchanged when not Arrow.
  .im_fmt <- scen@settings@solver$import_format
  if (.is_arrow_exchange(.im_fmt)) {
    .assert_julia_arrow_format(.im_fmt, "import_format")
    cat(.jump_arrow_output_helpers(), sep = "\n", file = zz_modout)
    run_codeout <- gsub(
      'open\\("output/(v[A-Z][A-Za-z0-9_]*)\\.csv", "w"\\)',
      'open_var("output/\\1.csv")', run_codeout
    )
  }
  cat(run_codeout, sep = "\n", file = zz_modout)
  if (!is.null(arg$duals)) {
    for (k in .DUAL_KINDS) {
      dir.create(fp(arg$solver.dir, "output", "duals", k), recursive = TRUE,
                 showWarnings = FALSE)
    }
    cat(.jump_dual_output(.dual_named, run_codeout, scen), sep = "\n",
        file = zz_modout)
  }
  close(zz_modout)
  .write_inc_files(arg, scen, ".jl")
  if (is.null(scen@settings@solver$cmdline) || scen@settings@solver$cmdline == "") {
    #   # "julia energyRt.jl"
    fpath <- get_julia_path()
    if (!is.null(fpath)) {
      scen@settings@solver$cmdline <- fp(fpath, "julia energyRt.jl")
    } else {
      scen@settings@solver$cmdline <- "julia energyRt.jl"
    }
  }
  scen@settings@solver$code <- c(
    "energyRt.jl", "output.jl", "inc_constraints.jl",
    "inc_costs.jl", "inc_solver.jl"
  )
  scen
}

.rem_jump <- function(x, nn, rmm) {
  for (i in 2:length(x)) {
    # Split for end
    hdd <- gsub("; end[)].*", "", x[i])
    tll <- gsub(paste0(".* ", nn, "Def; end[)]"), "", x[i])
    argsss <- gsub("(^[ ][(]|[)].*)", "", hdd)
    x[i] <- paste0(
      "(if haskey(", nn, ",", paste0(strsplit(hdd, argsss)[[1]],
        collapse = paste0(strsplit(argsss, ",")[[1]][-rmm], collapse = ",")
      ),
      "; end)", tll
    )
  }
  return(paste0(x, collapse = ""))
}

.toJuliaHead <- function(obj) {
  as_numpar <- function(data, name, name2, def) {
    # add here the line: sizehint!(PARAMETER, nrow(dt["PARAMETER"])
    if (ncol(obj@data) == 1) {
      return(c(
        paste0("# ", name),
        paste0(name, " = ", data$value)
      ))
    } else {
      data <- data[data$value != Inf & data$value != def, ]
      rtt <- paste0("# ", name, name2, "\n", name, "Def = ", def, ";\n")
      if (nrow(data) == 0) {
        # No `sizehint!` here: it would index `dt[name]`, and a table with no
        # rows is not written at all (see .write_model_JuMP), so the key is
        # absent and the lookup would throw a KeyError.
        return(paste0(rtt, name, " = Dict()"))
      }
      colnames(data) <- gsub("[.]1", "p", colnames(data))
      return(c(
        rtt,
        paste0(name, " = Dict()"),
        paste0('sizehint!(', name, ', nrow(dt["', name, '"]))'),
        paste0('for i in 1:nrow(dt["', name, '"])'),
        paste0(
          "    ", name, "[(",
          paste0('dt["', name, '"][i, :', colnames(data)[-ncol(data)], "]",
            collapse = ", "
          ),
          ')] = dt["', name, '"][i, :value]'
        ), "end"
      ))
    }
  }
  obj@data <- get_data_slot(obj)
  if (obj@type == "map" || obj@type == "set") {
    ret <- paste0("# ", obj@name)
    if (ncol(obj@data) > 1) ret <-
        paste0(ret, "(", paste0(obj@dimSets, collapse = ", "), ")")
    if (nrow(obj@data) == 0) {
      return(c(ret, paste0(obj@name, " = []")))
    } else {
      colnames(obj@data) <- gsub("[.]1", "p", colnames(obj@data))
      return(c(
        ret, paste0(obj@name, " = Set()"),
        paste0("sizehint!(", obj@name, ', nrow(dt["', obj@name, '"]))'),
        paste0('for i in 1:nrow(dt["', obj@name, '"])'),
        paste0(
          "    push!(", obj@name, ", (",
          paste0('dt["', obj@name, '"][i, :',
            colnames(obj@data), "]",
            collapse = ", "
          ), "))"
        ), "end"
      ))
    }
  } else if (obj@type == "numpar") {
    return(
      as_numpar(
        obj@data,
        obj@name,
        paste0("(", paste0(obj@dimSets, collapse = ", "), ")"),
        obj@defVal
        )
      )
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
      "Error: .toJuliaHead: unknown parameter type: ",
      obj@type, " / ", obj@name
    ))
  }
}

# Translate GAMS constraints to Julia/JuMP ####
# Make vector .alias_set (from gams to alias) and set_alias


## Function
.get_julia_loop_fast <- function(set_loop, set_cond, add_cond = NULL) {
  if (!is.null(set_cond) && substr(set_cond, 1, 1) == "(") {
    set_cond <- sub("^[(]", "", sub("[)]$", "", set_cond))
  }
  set_loop <- sub("^[(]", "", sub("[)]$", "", set_loop))
  xx <- .generate_loop_julia(set_loop, set_cond)
  rs <- xx$first
  if (!is.null(xx$end) || !is.null(add_cond)) {
    rs <- paste0(rs, " ", paste0(xx$end, add_cond, collapse = " && "))
  }
  rs <- paste0(rs, "")
  rs
}
names(.alias_set) <- .set_al
.aliasName <- function(x) {
  if (!all(x %in% .set_al)) {
    cat("Unknown .set_al\n")
    stop("Unknown set")
  }
  .alias_set[x]
}


.generate_loop_julia <- function(set_num, set_loop) {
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

  if (length(cnd_slice) != 0) {
    fl <- names(cnd_slice)[sapply(cnd_slice, length) == 1]
    if (length(fl) != 0) {
      for (i in fl) {
        names(set_num2)[names(set_num2) == names(cnd_slice[[i]])] <- i
      }
      cnd_slice <- cnd_slice[!(names(cnd_slice) %in% fl)]
    }
    hh <- NULL
    for (i in names(set_num2)) {
      if (i %in% fl) hh <- c(hh, i) else hh <- c(hh, .removeEndSet(i))
    }
    rs <- paste0("for ", set_num2, " in ", hh, collapse = " ")
  } else {
    rs <- paste0("for ", set_num2, " in ",
                 .removeEndSet(names(set_num2)), collapse = " ")
  }


  if (length(cnd_slice) != 0) {
    rs <- paste0(rs, " if ", paste0(
      paste0("(", c(lapply(cnd_slice, paste0, collapse = ", "),
      recursive = TRUE
    ), ") in ", names(cnd_slice)), collapse = " && "))
  }
  list(first = NULL, end = rs)
}

.get_julia_loop_fast2 <- function(tx) {
  if (any(grep("[$]", tx))) {
    beg <- gsub("[$].*", "", tx)
    end <- substr(tx, nchar(beg) + 2, nchar(tx))
  } else {
    beg <- tx
    end <- NULL
  }
  .get_julia_loop_fast(beg, end)
}

.get.bracket.julia <- function(tmp) {
  brk0 <- gsub("[^)(]", "", tmp)
  brk <- cumsum(c("(" = 1, ")" = -1)[strsplit(brk0, "")[[1]]])
  k <- seq_along(brk)[brk == 0][1]
  end <- sub(paste0("^", paste0(paste0("[", names(brk)[1:(k - 1)], "]"),
                                rep("[^)(]*", k - 1), collapse = ""),
                    names(brk)[k]), "", tmp)
  list(beg = substr(tmp, 1, nchar(tmp) - nchar(end)), end = end)
}

.handle.sum.julia <- function(tmp) {
  hh <- .get.bracket.julia(tmp)
  a1 <- sub("^[(]", "", sub("[)]$", "", hh$beg))
  a2 <- a1
  while (substr(a2, 1, 1) != ",") {
    a2 <- gsub("^([[:alnum:]]|[+]|[-]|[*]|[$])*", "", a2)
    if (substr(a2, 1, 1) == "(") {
      a2 <- .get.bracket.julia(a2)$end
    }
  }
  paste0(
    "(", .eqt.to.julia(substr(a2, 2, nchar(a2))),
    .get_julia_loop_fast2(substr(a1, 1, nchar(a1) - nchar(a2))), ")",
    .eqt.to.julia(hh$end)
  )
}
.eqt.to.julia <- function(tmp) {
  rs <- ""
  while (nchar(tmp) != 0) {
    tmp <- gsub("^[ ]*", "", tmp)
    if (substr(tmp, 1, 4) == "sum(") {
      rs <- paste0(rs, "sum", .handle.sum.julia(substr(tmp, 4, nchar(tmp))))
      tmp <- ""
    # changing pattern to include scientific numbers
      # "+ sum(techp$(mCnsBASN_battery_moderate_0_cn_4(techp) and mTechNew(techp, region, year)), -1 * vTechNewCap(techp, region, year)) =e= 1e-20;"
    } else if (any(grep("^([.[:digit:]_]([eE][-+]?\\d+)?|[+]\\s*|[-]\\s*|[ ]|[*])", tmp))) {
      a3 <- gsub("^([.[:digit:]_]([eE][-+]?\\d+)?|[+]\\s*|[-]\\s*|[ ]|[*])", "", tmp)
      rs <- paste0(rs, substr(tmp, 1, nchar(tmp) - nchar(a3)))
      tmp <- a3
    } else if (substr(tmp, 1, 1) %in% c("m", "v", "p")) {
      a1 <- sub("^[[:alnum:]_]*", "", tmp)
      vrb <- substr(tmp, 1, nchar(tmp) - nchar(a1))
      a2 <- .get.bracket.julia(a1)
      arg <- paste0("(", paste0(.aliasName(
        strsplit(gsub("[() ]", "", a2$beg), ",")[[1]]), collapse = ", "), ")")
      if (nchar(arg) == 0) {
        vrb2 <- paste0(vrb)
      } else {
        vrb2 <- paste0(vrb, "[", arg, "]")
        if (substr(tmp, 1, 1) == "p") {
          if (arg == "()") vrb2 <- vrb else vrb2 <-
              paste0("(if haskey(", vrb, ",", arg, "); ", vrb2,
                     "; else ", vrb, "Def; end)")
        }
      }
      if (nchar(a2$end) > 1 && substr(a2$end, 1, 1) == "$") {
        # There are condition
        rs <- paste0(
          rs, "(if ", arg, " in ", gsub("([$]|[(].*)", "", a2$end),
          "; ", vrb2, "; else 0;end)",
          .eqt.to.julia(gsub("^[^)]*[)]", "", a2$end))
        )
        tmp <- ""
      } else {
        rs <- paste0(rs, vrb2, .eqt.to.julia(a2$end))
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
.equation.from.gams.to.julia <- function(eqt) {
  declaration <- gsub("[.][.].*", "", eqt)
  rs <- "@constraint(model, "
  if (nchar(declaration) != nchar(gsub("[($].*", "", declaration))) {
    rs <- paste0(rs, paste0(
      "[(", paste0(.aliasName(
        strsplit(gsub("(.*[(]|[)]|[[:blank:]]*)", "", declaration), ",")[[1]]),
        collapse = ", "),
      ") in ", gsub("[(].*", "", gsub(".*[$]", "", declaration)),
      "], "
    ))
  }
  rs <- paste0(rs, .eqt.to.julia(gsub(".*[.][.][ ]*", "", eqt)))
  .jump_wyear_refs(rs)
}

# An operating variable is a container over two axes, the tuples of its map
# and the weather years: `vTechAct[(t, r, y, s), wy]`. The translation above
# writes one tuple, `vTechAct[(t, r, y, s, wy)]`; its last index is moved out.
#' @noRd
.jump_wyear_refs <- function(code) {
  ov <- names(.variable_set)[vapply(.variable_set, function(d) "wyear" %in% d,
                                    logical(1))]
  if (!length(ov)) return(code)
  gsub(paste0("(?<![A-Za-z0-9_])(", paste(ov, collapse = "|"),
              ")\\[\\(([^()\\[\\]]*), ([A-Za-z0-9_]+)\\)\\]"),
       "\\1[(\\2), \\3]", code, perl = TRUE)
}

# Julia `_VarFile` helper for DIRECT per-variable Arrow solution output. A drop-in
# for the CSV file handle: `open_var()` replaces `open(..., "w")`; the unchanged
# `println(vf, ...)` / `close(vf)` calls (dispatched on `_VarFile`) accumulate rows
# and write `output/<var>.arrow` on close, in the codec `exchange_compression`
# names. The first `println` (the CSV header string) sets the column names; row
# `println`s drop the interleaved "," separators. Empty variables emit a typed
# 0-row table. Injected by `.write_model_JuMP` only when the solution is
# imported as Arrow.
.jump_arrow_output_helpers <- function(
    compression = get_exchange_compression()) {
  # Arrow.jl spells the codec as a Symbol and takes `nothing` for none; it has
  # no compression-level argument (`exchange_compression_level` is R-side only).
  compress <- switch(tolower(compression),
    uncompressed = "nothing",
    lz4 = ":lz4",
    zstd = ":zstd",
    stop("Unsupported exchange compression for Arrow.jl: '", compression,
         "'. Use \"zstd\", \"lz4\", or \"uncompressed\".", call. = FALSE)
  )
  c(
    "using Arrow, DataFrames",
    "mutable struct _VarFile",
    "    base::String",
    "    header::Vector{String}",
    "    rows::Vector{Vector{Any}}",
    "end",
    'open_var(csvpath::String) = _VarFile(replace(csvpath, ".csv" => ""), String[], Vector{Any}[])',
    "function Base.println(vf::_VarFile, args...)",
    "    if isempty(vf.header)",
    '        vf.header = String.(split(args[1], ","))',
    "    else",
    '        push!(vf.rows, collect(Any, Iterators.filter(a -> a != ",", args)))',
    "    end",
    "end",
    "function Base.close(vf::_VarFile)",
    "    n = length(vf.rows)",
    "    cols = Pair{Symbol, Any}[]",
    "    for (i, c) in enumerate(vf.header)",
    '        col = n == 0 ? (c == "value" ? Float64[] : String[]) : [vf.rows[r][i] for r in 1:n]',
    "        push!(cols, Symbol(c) => col)",
    "    end",
    paste0('    Arrow.write(vf.base * ".arrow", DataFrame(cols); compress = ',
           compress, ')'),
    "end",
    ""
  )
}


# Duals on the JuMP route ----------------------------------------------------
#
# The template declares its constraints anonymously,
# `@constraint(model, [(t, r, y) in mTechCapUp], ...)`, after a line
# `en_begin("eqTechCapUp(...)")`. A constraint whose dual is wanted is given
# its name as the container's, `@constraint(model, eqTechCapUp[(t, r, y) in
# mTechCapUp], ...)`, which changes nothing in the problem. A scalar
# constraint has no container and is left alone.
#
# Returns the code and, by constraint, its index expression as written.
#' @noRd
.jump_name_constraints <- function(code, duals) {
  txt <- paste(code, collapse = "\n")
  at <- gregexpr('en_begin\\("eq[A-Za-z0-9_]+[("]', txt)[[1]]
  named <- list()
  if (at[1] < 0) return(list(code = code, named = named))
  len <- attr(at, "match.length")
  # from the last to the first, so an insertion does not move what is ahead
  for (k in rev(seq_along(at))) {
    nm <- sub('^en_begin\\("', "", sub('[("]$', "", substr(txt, at[k], at[k] + len[k] - 1L)))
    if (is.character(duals) && !nm %in% duals) next
    stop_at <- if (k < length(at)) at[k + 1L] - 1L else nchar(txt)
    seg <- substr(txt, at[k], stop_at)
    m <- regexpr("@constraint\\(\\s*model,\\s*\\[", seg)
    if (m < 0) next
    open_br <- at[k] + m + attr(m, "match.length") - 2L
    depth <- 0L
    close_br <- NA_integer_
    ch <- strsplit(substr(txt, open_br, min(open_br + 2000L, stop_at)), "")[[1]]
    for (j in seq_along(ch)) {
      if (ch[j] == "[") depth <- depth + 1L
      if (ch[j] == "]") {
        depth <- depth - 1L
        if (depth == 0L) { close_br <- open_br + j - 1L; break }
      }
    }
    if (is.na(close_br)) next
    named[[nm]] <- gsub("\\s+", " ", trimws(substr(txt, open_br + 1L, close_br - 1L)))
    txt <- paste0(substr(txt, 1L, open_br - 1L), nm, substr(txt, open_br, nchar(txt)))
  }
  list(code = strsplit(txt, "\n", fixed = TRUE)[[1]], named = rev(named))
}

# The Julia statements that write the duals after the solve, in the layout
# `read_solution()` reads (see `.glpk_dual_output()`): one loop per named
# constraint over its own index expression, and each variable's level block of
# the output template read with `JuMP.reduced_cost()`.
#' @noRd
.jump_dual_output <- function(named, out_code, scen) {
  out <- c("", "if JuMP.has_duals(model)")
  for (nm in names(named)) {
    ix <- named[[nm]]
    cond <- if (grepl(";", ix, fixed = TRUE)) trimws(sub("^[^;]*;", "", ix)) else ""
    head <- trimws(sub(";.*$", "", ix))
    # iterators after the map's tuple run over plain sets:
    # `(t, r, y, s) in meqTechAfUp, wy in wyear`
    more <- character()
    more_rx <- ",\\s*([A-Za-z0-9_]+)\\s+in\\s+([A-Za-z0-9_]+)\\s*$"
    while (grepl("^\\(", head) && grepl(more_rx, head)) {
      it <- regmatches(head, regexec(more_rx, head))[[1]]
      more <- c(stats::setNames(it[2], it[3]), more)
      head <- trimws(sub(more_rx, "", head))
    }
    tup <- trimws(sub("\\s+in\\s+.*$", "", head))
    set <- trimws(sub("^.*?\\s+in\\s+", "", head))
    vars <- trimws(strsplit(gsub("[()]", "", tup), ",")[[1]])
    p <- scen@modInp@parameters[[set]]
    cols <- if (is.null(p)) NULL else {
      tryCatch(setdiff(names(get_lazy_data(p, slot = "data")), "value"),
               error = function(e) NULL)
    }
    if (length(cols) != length(vars)) cols <- paste0("i", seq_along(vars))
    cols <- .dedup2(sub("[.][0-9]+$", "", cols))
    cols <- c(cols, names(more))
    vars <- c(vars, unname(more))
    ref <- paste(c(tup, unname(more)), collapse = ", ")
    loop <- paste(c(paste(tup, "in", set), paste(more, "in", names(more))[nzchar(more)]),
                  collapse = ", ")
    fh <- paste0("fd", nm)
    out <- c(out,
      sprintf('    %s = open("output/duals/constraints/%s.csv", "w");', fh, nm),
      sprintf('    println(%s, "%s,value,dual,decoded");', fh, paste(cols, collapse = ",")),
      sprintf("    for %s", loop),
      if (nzchar(cond)) sprintf("        (%s) || continue", cond),
      sprintf("        _d = JuMP.dual(%s[%s])", nm, ref),
      "        if _d != 0",
      sprintf('            println(%s, %s, ",", JuMP.value(%s[%s]), ",", _d, ",FALSE")',
              fh, paste(vars, collapse = ', ",", '), nm, ref),
      "        end",
      "    end;",
      sprintf("    close(%s);", fh))
  }
  # variables: the template's blocks, from `fvX = open(...)` to `close(fvX);`
  op <- grep('^fv[A-Za-z0-9_]+ = open(_var)?\\("output/v[A-Za-z0-9_]+[.]csv"', out_code)
  for (k in op) {
    v <- sub('^fv([A-Za-z0-9_]+) = .*$', "v\\1", out_code[k])
    cl <- which(out_code == paste0("close(f", v, ");"))
    cl <- cl[cl > k][1]
    if (is.na(cl)) next
    blk <- out_code[k:cl]
    if (!any(grepl("^for ", blk))) next
    blk <- sub("open_var\\(\"output/(v[A-Za-z0-9_]+)[.]csv\"\\)",
               "open(\"output/\\1.csv\", \"w\")", blk)
    blk <- sub(paste0("output/", v, ".csv"), paste0("output/duals/variables/", v, ".csv"),
               blk, fixed = TRUE)
    blk <- sub(',value");$', ',dual");', blk)
    blk <- gsub(paste0("JuMP.value(", v, "["), paste0("JuMP.reduced_cost(", v, "["),
                blk, fixed = TRUE)
    blk <- gsub(paste0("f", v), paste0("fr", v), blk, fixed = TRUE)
    out <- c(out, paste0("    ", blk[nzchar(blk)]))
  }
  c(out, "end", "")
}
