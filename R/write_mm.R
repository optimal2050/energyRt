# Write the model as an MPS matrix built by multimod (`lang = "mm"`).
#
# Unlike the other writers this emits no model script: multimod assembles the
# LP straight from the AST and `highs` writes the matrix. The row and column
# names in that MPS are POSITIONAL (`c0`, `r0`), which is why it is small, so
# the `_col_index` / `_row_index` / `_dim_names` files written beside it are the
# only way back to (symbol, index tuple) and must travel with the `.mps`.
#
# Both the local and the cloud route consume those files, so the matrix is
# handed on as files rather than as an in-memory LP: a scenario is serialised
# into the store, and a large LP on `@misc` would be written out with it.

.write_model_MM <- function(arg, scen) {
  .need_multimod("solver lang = 'mm'")

  # `read_solution()` derives the per-variable extension from `import_format`
  # and falls back to "csv" when it is unset (R/read.R:307-315, :428-430), while
  # `multimod::write_energyrt_output()` writes `.arrow`. Recording the format
  # here is what keeps the reader and the writer agreeing.
  scen@settings@solver <- .resolve_exchange_formats(scen@settings@solver)
  scen@settings@solver$export_format <- "feather"
  scen@settings@solver$import_format <- "feather"

  dir.create(fp(arg$solver.dir, "output"), recursive = TRUE,
             showWarnings = FALSE)

  # The artificial-member substitution must not have run: it replaces the fold
  # wildcards with `ANY*` / year `0` labels in the DATA while the equations read
  # from the GAMS template still gate on the real dims, so the folded lookups
  # match nothing. The symptom is a smaller matrix that solves to Optimal at
  # objective 0 rather than an error, which is why this is checked rather than
  # trusted.
  if (length(scen@misc$fold_artificial) > 0) {
    stop("This scenario carries artificial fold members (",
         paste(scen@misc$fold_artificial, collapse = ", "),
         "), which the 'mm' route cannot read: its equations come from the ",
         "GAMS template and index the real dimensions.\n",
         "  `.fold_code_block()` returns NA for 'mm' so the substitution is ",
         "skipped; something re-enabled it.", call. = FALSE)
  }

  # folded numeric parameters stay folded when this multimod can look them up;
  # the tables are not copied into the model: multimod reads them from the
  # scenario's store or the dataset store as the matrix is built, through a
  # memo of `data_cache_gb` gigabytes (a preset field; 32 by default)
  sv0 <- scen@settings@solver
  op <- options(energyRt.mm_keep_wildcards = .mm_reads_wildcards(),
                multimod.data_cache_gb = sv0$data_cache_gb %||% 32)
  # multimod narrates the import and the matrix build per symbol and per block
  # -- several hundred lines on a real model, and the trace that says WHICH
  # block a slow build is in. Level-2 detail: level 1 gets this step's own line
  # and the import's one-line summary.
  m <- multimod_from_energyRt(scen, inMemory = isTRUE(sv0$import_in_memory),
                              verbose = isVerbose(2))
  options(op)

  # The matrix is built block by block and streamed to the file, so the LP
  # is never held in memory. The solver preset may carry `engine` ("native",
  # the default, or "r"), `presolve` (default TRUE: the doubleton
  # substitution applied as the entries pass through) and `threads` for
  # multimod's writer. `on_empty_row` defaults to "user_constraints": a
  # `^eqCns` row with no coefficients reads `0 <op> rhs`, binds nothing, and
  # still solves to Optimal, so it is refused rather than written.
  # `substitute` names the definition equations substituted while the matrix
  # is built (their rows and the defined columns are never written); by
  # default the activity and output definitions and the per-process totals,
  # `character()` for none.
  sv <- scen@settings@solver
  op <- options(multimod.engine = sv$engine %||% "native")
  if (!is.null(sv$threads)) op <- c(op, options(multimod.threads = sv$threads))
  on.exit(options(op), add = TRUE)
  wargs <- list(m, fp(arg$solver.dir, "model.mps"),
                index_dir = arg$solver.dir, format = "parquet",
                stream = TRUE, presolve = isTRUE(sv$presolve %||% TRUE),
                verbose = isVerbose(2))
  sub <- .mm_substitute(sv, m)
  # a cumulative variable all of whose limits are left out (`exclude = `) is
  # only reported: its definition is substituted, so the sum over the horizon
  # is not a row, and the decoder still returns the variable
  if (!is.null(sub)) sub <- union(sub, .exclude_definitions(arg$exclude, m))
  # a constraint whose dual is asked for by name stays a row
  if (!is.null(sub) && is.character(arg$duals)) sub <- setdiff(sub, arg$duals)
  if (!is.null(sub)) wargs$substitute <- sub
  if (!is.null(arg$duals)) .mm_write_row_dim_names(m, scen, arg$solver.dir)
  .mm_write_weights(scen, arg$solver.dir)
  # single-entry rows written as column bounds, and the columns they fix at
  # zero dropped, when the installed multimod can; `singletons = FALSE` in the
  # preset keeps them as rows
  if ("singletons" %in% names(formals(multimod::write_mps)) &&
      isTRUE(wargs$presolve) && !isFALSE(sv$singletons)) {
    wargs$singletons <- TRUE
  }
  # columns proportional to each other within a block of rows (the vintages
  # of a plant in the hours of a balance) written on their sum, when the
  # installed multimod can; `aggregate = FALSE` in the preset keeps them apart
  if ("aggregate" %in% names(formals(multimod::write_mps)) &&
      isTRUE(wargs$presolve) && !isFALSE(sv$aggregate)) {
    wargs$aggregate <- TRUE
  }
  if (isVerbose(1) && !isVerbose(2)) {
    # level 1 follows the build by its phases: multimod narrates them among
    # several hundred per-symbol lines, of which only the time-stamped ones
    # and the pass summaries are passed on
    wargs$verbose <- TRUE
    phase <- "^[[][0-9]{2}:[0-9]{2}:[0-9]{2}[]] |^(single-entry rows|doubletons) pass "
    utils::capture.output(
      wres <- withCallingHandlers(
        do.call(multimod::write_mps, wargs),
        message = function(m) {
          txt <- sub("[\r\n]+$", "", conditionMessage(m))
          if (grepl(phase, txt)) {
            # the file's full path is in the banner already
            txt <- sub(" (MPS|matrix) [A-Za-z]:?/[^ ]*model[.]mps", " \\1", txt)
            .say(sub(" plus index tables in .*(, [0-9]+ s)$", "\\1", txt))
          }
          invokeRestart("muffleMessage")
        }),
      file = nullfile())
  } else {
    wres <- do.call(multimod::write_mps, wargs)
  }

  # The matrix is on disk: nothing of it is needed through the solve. The
  # model, multimod's memo and the scenario's tables that are persisted
  # elsewhere go, and the heap the build used is collected.
  rm(m)
  if ("clear_data_cache" %in% getNamespaceExports("multimod")) {
    multimod::clear_data_cache()
  }
  scen <- .shed_persisted_tables(scen)
  gc(FALSE)

  # The solve arguments and a driver beside the matrix, so the solve can run in
  # a process of its own: `solve(wait = FALSE)` launches the driver through the
  # same `system()` call every other backend uses, and the same file solves a
  # staged model by hand. A solve service is the same: the driver sends the
  # matrix and waits in that process, and running it again resumes the job.
  a <- .mm_solve_args(sv, arg$solver.dir, scen@name)
  # the size of the matrix, as the writer counted it (a multimod that reports
  # it): a solve service sends a job only to a GPU it fits
  size <- if (is.list(wres)) wres[intersect(c("n_rows", "n_cols", "nnz"), names(wres))]
  if (length(size)) a$size <- size
  if (a$where %in% c("local", "wsl") || !is.null(a$service)) {
    keep <- c("solver", "where", "control", "service", "service_urgency",
              "service_poll", "service_max_wait", "service_gpu", "service_rounds",
              "service_diagnostics", "service_keep_state", "service_args",
              "label", "size")
    yaml::write_yaml(a[intersect(keep, names(a))],
                     fp(arg$solver.dir, "solve.yml"))
    writeLines(.mm_driver_lines(), fp(arg$solver.dir, "solve.R"))
    scen@settings@solver$cmdline <- paste(
      shQuote(fp(R.home("bin"), "Rscript")), "--vanilla solve.R")
  } else {
    scen@settings@solver$cmdline <- ""
  }
  scen@settings@solver$code <- .mm_matrix_files()
  scen
}

# The index column names of each constraint, in index order, beside the
# matrix: the row index holds positions only. A row's index is its gating
# map's, so the names are that map's columns.
#' @noRd
.mm_write_row_dim_names <- function(m, scen, solver.dir) {
  rows <- lapply(names(m$equations), function(nm) {
    dom <- m$equations[[nm]]$domain
    # maps joined by `and`: the first one indexes the rows, the others filter
    while (is.list(dom) && is.null(dom$name) && identical(dom$op, "and")) dom <- dom$lhs
    dn <- if (is.character(dom)) dom[1] else dom$name
    if (is.null(dn) || is.na(dn) || !nzchar(dn)) return(NULL)
    p <- scen@modInp@parameters[[dn]]
    if (is.null(p)) return(NULL)
    cols <- tryCatch(names(get_lazy_data(p, slot = "data")),
                     error = function(e) NULL)
    cols <- setdiff(as.character(cols %||% p@dimSets), "value")
    if (!length(cols)) return(NULL)
    # dimensions the equation declares beyond its map's (`wyear`) follow it
    decl <- tryCatch(vapply(m$equations[[nm]]$dims, function(d) {
      if (is.character(d)) d[1] else as.character(d$name)[1]
    }, character(1)), error = function(e) character())
    if (length(decl) > length(cols)) {
      cols <- c(cols, unname(decl[seq.int(length(cols) + 1L, length(decl))]))
    }
    data.frame(symbol = nm, position = seq_along(cols), dim = cols)
  })
  rows <- do.call(rbind, rows)
  if (is.null(rows)) rows <- data.frame(symbol = character(), position = integer(), dim = character())
  utils::write.csv(rows, fp(solver.dir, "model_row_dim_names.csv"),
                   row.names = FALSE)
}

# The weights the objective puts on a year's costs, beside the matrix: a dual
# carries them, so a reader of the duals without the scenario (a solve
# service's diagnostics) divides them out with this. A cost in region r, year
# y, timeslice s and weather year w enters the objective times
# pPeriodLen[y] * pDiscountFactor[r, y] * pObjWeight[r, y] *
# pTimesliceWeight[y, s] * pWyearWeight[w, y]. Long form: parameter, region,
# year, timeslice, wyear, value; a parameter's explicit rows, and a row with
# no keys for its default.
#' @noRd
.mm_write_weights <- function(scen, solver.dir) {
  pars <- c("pPeriodLen", "pDiscountFactor", "pObjWeight", "pTimesliceWeight",
            "pWyearWeight")
  keys <- c("region", "year", "timeslice", "wyear")
  out <- lapply(pars, function(nm) {
    d <- .vs_par(scen, nm)
    dv <- .vs_defval(scen, nm)
    rows <- NULL
    if (!is.null(d) && nrow(d) > 0) {
      d <- as.data.frame(d)
      rows <- data.frame(parameter = rep(nm, nrow(d)))
      for (k in keys) rows[[k]] <- if (k %in% names(d)) as.character(d[[k]]) else ""
      rows$value <- as.numeric(d$value)
    }
    def <- if (!is.na(dv)) {
      data.frame(parameter = nm, region = "", year = "", timeslice = "", wyear = "", value = dv)
    }
    rbind(def, rows)
  })
  utils::write.csv(do.call(rbind, out), fp(solver.dir, "model_weights.csv"),
                   row.names = FALSE)
}

# The definitions of the cumulative variables that no limit reads any more,
# given the excluded equations. A reserve has three limits; the cumulative
# import and export one each.
#' @noRd
.exclude_definitions <- function(excluded, m) {
  excluded <- as.character(excluded %||% character())
  defs <- c(
    if (all(c("eqSupReserveUp", "eqSupReserveLo", "eqSupReserveFx") %in% excluded)) "eqSupReserve",
    if ("eqImportRowResUp" %in% excluded) "eqImportRowCum",
    if ("eqExportRowResUp" %in% excluded) "eqExportRowCum")
  intersect(defs, names(m$equations))
}

# The matrix and the three files that decode it.
.mm_matrix_files <- function() {
  c("model.mps", "model_col_index.parquet", "model_row_index.parquet",
    "model_dim_names.csv")
}

# Does the installed multimod look parameters up on their explicit columns when
# some index columns are wildcards (NA)?
.mm_reads_wildcards <- function() {
  exists(".mx_param_wildcard", envir = asNamespace("multimod"), inherits = FALSE)
}

#' Definition equations to substitute while multimod builds the matrix
#'
#' The preset's `substitute` field, or by default those of the activity and
#' output definitions, the per-process totals and, when the installed
#' multimod composes definitions that roll up their own variable, the
#' commodity output and input totals the model holds; `character()` turns it
#' off. NULL when the installed multimod's `write_mps()` has no `substitute`
#' argument (it then builds every row).
#' @keywords internal
#' @noRd
.mm_substitute <- function(sv, m) {
  if (!"substitute" %in% names(formals(multimod::write_mps))) {
    if (length(sv$substitute)) {
      warning("The installed multimod cannot substitute equations; `substitute` is ignored.",
              call. = FALSE)
    }
    return(NULL)
  }
  if (!is.null(sv$substitute)) return(as.character(sv$substitute))
  # each total is used by one other equation, so substituting it moves its
  # entries there and adds none; the commodity totals roll up finer
  # timeslices and regions and move their entries into the balances. Order
  # matters: the totals they sum are substituted first.
  defs <- c("eqTechAfFx", "eqTechActSng", "eqTechOutTot", "eqTechInpTot",
            "eqStorageInpTot", "eqStorageOutTot", "eqSupOutTot", "eqImportTot",
            "eqExportTot", "eqDemInp")
  if (.mm_substitutes_rollups()) defs <- c(defs, "eqOutTot", "eqInpTot")
  intersect(defs, names(m$equations))
}

# multimod composes a definition that refers to its own variable at finer
# tuples (the commodity totals' roll-ups)?
.mm_substitutes_rollups <- function() {
  exists(".mx_subst_materialise", envir = asNamespace("multimod"), inherits = FALSE)
}

# Check of a written matrix (`lang = "mm"`): the `.mps` and its two index files
# are read back and the structure and the numbers are reported. Findings that
# make the matrix unsolvable or ambiguous are "hard" and stop `write_model()`;
# the others are reported.

# Line numbers of the section headers of an MPS file. A header is the only
# line that does not start with a blank; the file is scanned as raw chunks.
#' @noRd
.mps_sections <- function(file, chunk = 2^25) {
  con <- file(file, "rb")
  on.exit(close(con), add = TRUE)
  nl_b <- as.raw(10L)
  skip_b <- as.raw(c(32L, 13L, 10L, 42L, 9L))
  line <- 0
  tail <- raw()
  name <- character()
  at <- numeric()
  take <- function(buf, nl) {
    starts <- c(1, nl[-length(nl)] + 1)
    h <- which(!(buf[starts] %in% skip_b))
    for (k in h) {
      txt <- rawToChar(buf[starts[k]:(nl[k] - 1)])
      name <<- c(name, strsplit(trimws(txt), "[ \t]+")[[1]][1])
      at <<- c(at, line + k)
    }
  }
  repeat {
    new <- readBin(con, "raw", chunk)
    if (!length(new)) break
    buf <- c(tail, new)
    nl <- which(buf == nl_b)
    if (!length(nl)) {
      tail <- buf
      next
    }
    take(buf, nl)
    line <- line + length(nl)
    last <- nl[length(nl)]
    tail <- if (last < length(buf)) buf[(last + 1):length(buf)] else raw()
  }
  if (length(tail)) take(c(tail, nl_b), length(tail) + 1)
  stats::setNames(at, name)
}

# The data lines of one section, or NULL when the file has no such section.
#' @noRd
.mps_section <- function(file, sec, which) {
  k <- match(which, names(sec))
  if (is.na(k) || k == length(sec)) return(NULL)
  n <- sec[[k + 1L]] - sec[[k]] - 1
  if (n < 1) return(NULL)
  data.table::fread(file, skip = sec[[k]], nrows = n, header = FALSE,
                    fill = TRUE, showProgress = FALSE)
}

# The COLUMNS section as numbers: column, row, value, and whether the entry is
# in the objective row. Read in slices, because the names are strings while
# they are parsed and a large section holds hundreds of millions of them.
#' @noRd
.mps_columns <- function(file, sec, obj_name, slice = 4e7) {
  k <- match("COLUMNS", names(sec))
  first <- sec[[k]]
  n <- sec[[k + 1L]] - first - 1
  out <- list()
  done <- 0
  while (done < n) {
    take <- min(slice, n - done)
    cc <- data.table::fread(file, skip = first + done, nrows = take,
                            header = FALSE, fill = TRUE, showProgress = FALSE)
    done <- done + take
    if (ncol(cc) > 3L) {
      # two entries on a line
      two <- cc[!is.na(cc[[5L]]), c(1L, 4L, 5L), with = FALSE]
      data.table::setnames(two, c("V1", "V2", "V3"))
      cc <- data.table::rbindlist(list(cc[, 1:3, with = FALSE], two))
    }
    cc <- cc[cc$V2 != "'MARKER'"]
    out[[length(out) + 1L]] <- data.table::data.table(
      j = .mps_id(cc$V1), i = .mps_id(cc$V2),
      val = suppressWarnings(as.numeric(cc$V3)), obj = cc$V2 == obj_name)
    rm(cc)
    gc(FALSE)
  }
  data.table::rbindlist(out)
}

# The matrix of a run folder as a plain file the readers can scan: the `.mps`
# where it stands, else the `.mps.gz` unpacked to a temporary file, marked
# with `attr(, "tmp")` for the caller to remove. NULL when there is neither.
#' @noRd
.mps_plain <- function(dir) {
  f <- fp(dir, "model.mps")
  if (file.exists(f)) return(f)
  gz <- paste0(f, ".gz")
  if (!file.exists(gz)) return(NULL)
  tmp <- tempfile("model_", fileext = ".mps")
  inp <- gzfile(gz, "rb")
  on.exit(close(inp), add = TRUE)
  out <- file(tmp, "wb")
  on.exit(close(out), add = TRUE)
  repeat {
    b <- readBin(inp, "raw", 2^24)
    if (!length(b)) break
    writeBin(b, out)
  }
  structure(tmp, tmp = TRUE)
}

# A positional name (`r12`, `c7`) to its number; NA for anything else.
#' @noRd
.mps_id <- function(x) suppressWarnings(as.integer(substring(x, 2L)))

# The kept rows of an index file, in the order the matrix numbers them.
#' @noRd
.matrix_index <- function(file, red, cols) {
  have <- names(arrow::ParquetFileReader$create(file)$GetSchema())
  d <- data.table::as.data.table(
    arrow::read_parquet(file, col_select = dplyr::all_of(intersect(c(cols, red), have))))
  if (red %in% names(d)) {
    d <- d[!is.na(d[[red]])]
    d <- d[order(d[[red]])]
  }
  d
}

#' @noRd
.matrix_check <- function(dir, small = 1e-4, large = 1e6, top = 8L) {
  t0 <- Sys.time()
  fr <- fp(dir, "model_row_index.parquet")
  fc <- fp(dir, "model_col_index.parquet")
  f <- .mps_plain(dir)
  if (isTRUE(attr(f, "tmp"))) on.exit(unlink(f), add = TRUE)
  miss <- c(if (is.null(f)) "model.mps", basename(c(fr, fc)[!file.exists(c(fr, fc))]))
  if (length(miss)) {
    stop("check_matrix(): ", paste(miss, collapse = ", "),
         " not found in ", dir, call. = FALSE)
  }
  hard <- character()
  soft <- character()
  num <- function(x) format(x, big.mark = ",", scientific = FALSE, trim = TRUE)
  sci <- .matrix_check_sci

  sec <- .mps_sections(f)
  rows <- .mps_section(f, sec, "ROWS")
  if (is.null(rows) || !"COLUMNS" %in% names(sec)) {
    stop("check_matrix(): ", f, " has no ROWS or COLUMNS section.", call. = FALSE)
  }
  obj_name <- rows$V2[rows$V1 == "N"][1]
  rows <- rows[rows$V1 != "N"]
  m <- nrow(rows)
  sense <- rows$V1
  positional <- identical(.mps_id(rows$V2), seq_len(m) - 1L)
  rm(rows)

  ri <- .matrix_index(fr, "ired", c("symbol", "sense", "rhs", "shift"))
  ci <- .matrix_index(fc, "jred", c("symbol", "lo", "up"))
  # proportional columns written on their sum: one free column and the
  # equality that defines it per group, after the model's own, not in the index
  fa <- fp(dir, "model_aggregated.parquet")
  if (file.exists(fa)) {
    g <- length(unique(arrow::read_parquet(fa, col_select = "group")$group))
    more <- function(d, vals) {
      vals <- vals[intersect(names(vals), names(d))]
      data.table::rbindlist(list(d, data.table::as.data.table(vals)[rep(1L, g)]),
                            fill = TRUE)
    }
    ri <- more(ri, list(symbol = "(sum)", sense = "==", rhs = 0, shift = 0))
    ci <- more(ci, list(symbol = "(sum)", lo = -Inf, up = Inf))
  }
  n <- nrow(ci)
  if (!positional) {
    hard <- c(hard, "the rows of the matrix are not numbered r0, r1, ... in order")
  }
  if (nrow(ri) != m) {
    hard <- c(hard, paste0("the matrix has ", num(m), " rows, the row index ",
                           num(nrow(ri))))
  }

  cc <- .mps_columns(f, sec, obj_name)
  is_obj <- cc$obj
  val <- cc$val
  j <- cc$j
  i <- cc$i
  rm(cc)
  n_bad <- sum(!is.finite(val))
  if (n_bad) {
    hard <- c(hard, paste0(num(n_bad), " coefficient(s) that are not finite"))
  }
  if (anyNA(j) || any(j >= n)) {
    hard <- c(hard, paste0("the matrix names a column beyond the ", num(n),
                           " of the column index"))
  }
  consistent <- positional && nrow(ri) == m && !anyNA(j) && all(j < n) &&
    !anyNA(i[!is_obj]) && all(i[!is_obj] < m)

  out <- list(dir = dir, rows = m, columns = n, nonzeros = sum(!is_obj),
              objective_entries = sum(is_obj))
  tables <- list()
  if (consistent) {
    obj <- numeric(n)
    obj[j[is_obj] + 1L] <- val[is_obj]
    e <- data.table::data.table(i = i[!is_obj], j = j[!is_obj], a = abs(val[!is_obj]))
    rm(i, j, val, is_obj)
    if (anyDuplicated(e, by = c("i", "j"))) {
      hard <- c(hard, "an entry is written twice for the same row and column")
    }
    rs <- as.character(ri$symbol)
    cs <- as.character(ci$symbol)
    fin <- e[is.finite(e$a) & e$a > 0]
    ext <- fin[, list(n = .N, min = min(a), max = max(a)),
               by = list(equation = rs[i + 1L], variable = cs[j + 1L])]
    rm(fin)
    out$zeros <- sum(e$a == 0, na.rm = TRUE)
    out$coef_min <- min(ext$min)
    out$coef_max <- max(ext$max)
    out$coef_orders <- round(log10(out$coef_max / out$coef_min), 1)
    out$below_small <- sum(e$a > 0 & e$a < small, na.rm = TRUE)
    out$above_large <- sum(e$a > large, na.rm = TRUE)
    tables$smallest <- as.data.frame(utils::head(ext[order(ext$min)], top))
    tables$largest <- as.data.frame(utils::head(ext[order(-ext$max)], top))

    # right-hand sides
    rhs <- numeric(m)
    rh <- .mps_section(f, sec, "RHS")
    if (!is.null(rh)) {
      rh <- rh[rh$V2 != obj_name]
      rhs[.mps_id(rh$V2) + 1L] <- as.numeric(rh$V3)
    }
    nzr <- which(rhs != 0)
    out$rhs_nonzero <- length(nzr)
    if (length(nzr)) {
      out$rhs_min <- min(abs(rhs[nzr]))
      out$rhs_max <- max(abs(rhs[nzr]))
      out$rhs_above_large <- sum(abs(rhs[nzr]) > large)
      rt <- data.table::data.table(equation = rs[nzr], v = abs(rhs[nzr]))
      rt <- rt[, list(n = .N, min = min(v), max = max(v)), by = "equation"]
      tables$rhs <- as.data.frame(utils::head(rt[order(-rt$max)], top))
    }

    # rows
    rc <- tabulate(e$i + 1L, m)
    er <- which(rc == 0L)
    bad <- er[(sense[er] == "E" & rhs[er] != 0) | (sense[er] == "L" & rhs[er] < 0) |
                (sense[er] == "G" & rhs[er] > 0)]
    out$empty_rows <- length(er)
    if (length(bad)) {
      hard <- c(hard, paste0(num(length(bad)), " row(s) with no entries and a ",
                             "right-hand side they cannot meet (",
                             .preview_chr(unique(rs[bad])), ")"))
    }
    by_eq <- data.table::data.table(equation = rs, n = rc)
    by_eq <- by_eq[, list(rows = .N, nonzeros = sum(n), densest = max(n)), by = "equation"]
    tables$densest <- as.data.frame(utils::head(by_eq[order(-by_eq$densest)], top))
    out$densest_row <- max(rc)
    one <- e[rc[e$i + 1L] == 1L]
    one <- one[, list(rows = .N, pins = sum(sense[i + 1L] == "E" & rhs[i + 1L] == 0)),
               by = list(equation = rs[i + 1L], variable = cs[j + 1L])]
    out$single_entry_rows <- sum(one$rows)
    out$pinned_to_zero <- sum(one$pins)
    tables$single_entry <- as.data.frame(utils::head(one[order(-one$rows)], top))

    # the index against the file
    if ("sense" %in% names(ri)) {
      s2 <- c(`==` = "E", `=` = "E", `<=` = "L", `>=` = "G", E = "E", L = "L",
              G = "G")[as.character(ri$sense)]
      d <- sum(s2 != sense, na.rm = TRUE)
      if (d) hard <- c(hard, paste0(num(d), " row(s) whose sense differs from the row index"))
    }
    if ("rhs" %in% names(ri)) {
      # the entries of a column fixed at a value are written on the
      # right-hand side: the index keeps what they moved there as `shift`
      want <- if ("shift" %in% names(ri)) ri$rhs + ri$shift else ri$rhs
      d <- sum(abs(want - rhs) > 1e-9 * pmax(1, abs(rhs)), na.rm = TRUE)
      if (d) hard <- c(hard, paste0(num(d), " row(s) whose right-hand side differs from the row index"))
    }

    # columns
    nc <- tabulate(e$j + 1L, n)
    out$empty_columns <- sum(nc == 0L)
    out$empty_objective_columns <- sum(nc == 0L & obj != 0)
    lo <- numeric(n)
    up <- rep(Inf, n)
    bd <- .mps_section(f, sec, "BOUNDS")
    if (!is.null(bd)) {
      bj <- .mps_id(bd$V3) + 1L
      bv <- if (ncol(bd) > 3L) suppressWarnings(as.numeric(bd$V4)) else rep(NA_real_, nrow(bd))
      tp <- bd$V1
      lo[bj[tp %in% c("FR", "MI")]] <- -Inf
      lo[bj[tp == "LO"]] <- bv[tp == "LO"]
      up[bj[tp == "UP"]] <- bv[tp == "UP"]
      lo[bj[tp == "FX"]] <- bv[tp == "FX"]
      up[bj[tp == "FX"]] <- bv[tp == "FX"]
      out$bounds <- as.list(table(tp))
    }
    d <- sum(lo > up, na.rm = TRUE)
    if (d) hard <- c(hard, paste0(num(d), " column(s) with a lower bound above the upper bound"))
    rm(e)

    if (out$coef_orders > 8) {
      soft <- c(soft, paste0("coefficients span ", out$coef_orders, " orders of magnitude"))
    }
    if (isTRUE(out$rhs_above_large > 0)) {
      soft <- c(soft, paste0(num(out$rhs_above_large), " right-hand side(s) above ",
                             sci(large)))
    }
    if (out$pinned_to_zero) {
      soft <- c(soft, paste0(num(out$pinned_to_zero), " rows pin a column to zero"))
    }
    if (out$empty_objective_columns) {
      soft <- c(soft, paste0(num(out$empty_objective_columns),
                             " objective column(s) in no constraint"))
    }
    if (out$zeros) soft <- c(soft, paste0(num(out$zeros), " explicit zero(s)"))
  }
  out$hard <- hard
  out$soft <- soft
  out$seconds <- round(as.numeric(difftime(Sys.time(), t0, units = "secs")), 1)
  out$tables <- tables
  class(out) <- "matrix_check"
  out
}

# A magnitude in two digits: 6.9e-4, 5e8.
#' @noRd
.matrix_check_sci <- function(v) {
  s <- format(signif(v, 2), scientific = TRUE)
  s <- sub("e[+]0+$", "", s)
  s <- sub("e[+]0*", "e", s)
  sub("e-0*", "e-", s)
}

# The one line of a check.
#' @noRd
.matrix_check_line <- function(x) {
  num <- function(v) format(v, big.mark = ",", scientific = FALSE, trim = TRUE)
  sci <- .matrix_check_sci
  nz <- if (x$nonzeros >= 1e6) paste0(round(x$nonzeros / 1e6, 1), "M") else num(x$nonzeros)
  paste0(
    "Matrix check: ", num(x$rows), " rows, ", num(x$columns), " columns, ", nz,
    " non-zeros",
    if (!is.null(x$coef_min)) {
      paste0("; coefficients ", sci(x$coef_min), " to ", sci(x$coef_max), " (",
             x$coef_orders, " orders)")
    },
    if (!is.null(x$rhs_max)) paste0("; rhs up to ", sci(x$rhs_max)),
    if (length(x$soft)) paste0("; ", paste(x$soft, collapse = "; ")),
    "  (", .step_fmt_secs(x$seconds), ")")
}

#' @exportS3Method print matrix_check
print.matrix_check <- function(x, ...) {
  cat(.matrix_check_line(x), "\n", sep = "")
  if (length(x$hard)) cat("Not solvable as written: ", paste(x$hard, collapse = "; "), "\n", sep = "")
  what <- c(smallest = "Smallest coefficients", largest = "Largest coefficients",
            rhs = "Largest right-hand sides", single_entry = "Rows with one entry",
            densest = "Densest rows")
  for (k in intersect(names(what), names(x$tables))) {
    if (!NROW(x$tables[[k]])) next
    cat("\n", what[[k]], ":\n", sep = "")
    print(x$tables[[k]], row.names = FALSE)
  }
  invisible(x)
}

#' Check a written matrix
#'
#' Reads back the matrix of a run written on the matrix route (`lang = "mm"`)
#' and reports its structure and its numbers. `write_model()` runs the check
#' after the matrix is written and stops when the matrix cannot be solved as
#' written; `check_matrix = FALSE` in the solver options turns that off. A
#' file above `check_matrix_max_gb` (4 by default) is not checked unless the
#' options say `check_matrix = TRUE`.
#'
#' Stopping findings: row or column counts, senses or right-hand sides that
#' disagree with the index files; a coefficient that is not finite; an entry
#' written twice; a row with no entries whose right-hand side cannot be met; a
#' lower bound above an upper bound.
#'
#' Reported findings: coefficients spanning more than eight orders of
#' magnitude, right-hand sides above `large`, single-entry rows that fix a
#' column at zero, objective columns that are in no constraint, explicit
#' zeros.
#'
#' The whole matrix is held in memory while it is checked.
#'
#' @param x a scenario, or the folder of a run holding `model.mps` and its
#'   index files.
#' @param run the run to check when the scenario has more than one; the run
#'   the scenario holds by default.
#' @param small,large thresholds for the counts of small and large numbers.
#' @param verbose `FALSE` returns the result without printing it.
#'
#' @return an object of class `matrix_check`, invisibly: the counts, the
#'   findings (`hard`, `soft`) and `tables` by equation and variable. Its
#'   print method shows the tables.
#' @seealso [audit_coefficients()], [check_feasibility()]
#' @export
#' @examples
#' \dontrun{
#' mod <- build_topia("Z3", as = "model")
#' scen <- interpolate_model(mod, name = "REF")
#' scen <- write_model(scen, solver = solver_options$mm_highs)
#' chk <- check_matrix(scen)
#' chk$tables$largest
#' }
check_matrix <- function(x, run = NULL, small = 1e-4, large = 1e6,
                         verbose = isVerbose()) {
  dir <- if (is.character(x)) x else .matrix_check_dir(x, run)
  res <- .matrix_check(dir, small = small, large = large)
  if (.verbose_level(verbose) >= 1) print(res)
  invisible(res)
}

# The run folder of a scenario that holds a written matrix.
#' @noRd
.matrix_check_dir <- function(scen, run = NULL) {
  stopifnot(is(scen, "scenario"))
  d <- .run_dirs(scen)
  d <- d[file.exists(fp(d$dir, "model.mps")) |
           file.exists(fp(d$dir, "model.mps.gz")), , drop = FALSE]
  if (!nrow(d)) {
    stop("check_matrix(): scenario '", scen@name, "' has no run with a written ",
         "matrix. write_model() with an `mm_*` solver writes one.", call. = FALSE)
  }
  id <- vapply(seq_len(nrow(d)), function(k) .run_id(d$variant[k], d$solve[k]),
               character(1))
  want <- run %||% scen@misc$run %||% ""
  if (nzchar(want)) {
    k <- which(id == want | d$solve == want)
    if (length(k) != 1L) {
      stop("check_matrix(): run '", want, "' has no written matrix. Runs with one: ",
           paste(id, collapse = ", "), ".", call. = FALSE)
    }
    return(d$dir[k])
  }
  if (nrow(d) > 1L) {
    stop("check_matrix(): several runs hold a matrix (", paste(id, collapse = ", "),
         "); give `run = `.", call. = FALSE)
  }
  d$dir[1]
}

# The check `write_model()` runs on the matrix it has just written. Returns
# the reason to stop, or NULL.
#' @noRd
.matrix_check_written <- function(scen, dir) {
  sv <- scen@settings@solver
  if (isFALSE(sv$check_matrix)) return(NULL)
  # the check holds the matrix in memory: above `check_matrix_max_gb` (4 by
  # default) it runs only when the preset asks for it with `check_matrix = TRUE`
  gb <- file.size(fp(dir, "model.mps")) / 2^30
  max_gb <- as.numeric(sv$check_matrix_max_gb %||% 4)
  if (!isTRUE(sv$check_matrix) && isTRUE(gb > max_gb)) {
    .say("Matrix check skipped: the file is ", format(round(gb, 1), nsmall = 1),
         " Gb (limit ", max_gb, "). check_matrix() runs it on the written run.")
    return(NULL)
  }
  res <- .matrix_check(dir)
  rec <- unclass(res)
  rec$tables <- lapply(res$tables, as.list)
  rec$dir <- NULL
  yaml::write_yaml(rec, fp(dir, "matrix_check.yml"))
  .say(.matrix_check_line(res))
  if (isVerbose(2)) print(res)
  first_order <- any(grepl("cuopt|pdlp", c(sv$name, sv$solver, sv$lang),
                           ignore.case = TRUE))
  if (first_order && isTRUE(res$coef_orders > 8)) {
    .say("Coefficients span ", res$coef_orders, " orders of magnitude: a ",
         "first-order solver (PDLP) may converge slowly.")
  }
  if (!length(res$hard)) return(NULL)
  paste0("The written matrix cannot be solved as it is: ",
         paste(res$hard, collapse = "; "),
         ". check_matrix() on the run folder shows the detail.")
}
