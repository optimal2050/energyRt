# Gated emitters ##############################################################
#
# Every user-facing message in the package goes through one of these, so the
# `verbose` option is the single control and no message can be unsilenceable.
# The levels are the ones `isVerbose()` reads:
#
#   level 1  an ACTION reports itself once -- what was written, loaded, solved
#            or removed, and where. On by default.
#   level 2  per-object and per-parameter detail: a carry record, a fold's row
#            counts, a region subset's membership.
#
# `warning()` and `stop()` are NOT routed here. A condition is not a message:
# it is part of the function's contract, callers can handle it, and silencing
# it would hide a problem. `packageStartupMessage()` stays as it is, since
# `suppressPackageStartupMessages()` is its established control.

#' @noRd
.say <- function(..., level = 1L) {
  if (!isVerbose(level)) return(invisible(NULL))
  .note_break()
  message(.say_fmt(.makeMessage(...), indent = if (.in_stage()) 2L else 0L))
  invisible(NULL)
}

# A note emitted while a stage line is open (`i msg`, no newline yet) would be
# appended to that line. The line is ended first, and the stage then closes on
# a line of its own.
#' @noRd
.note_break <- function() {
  if (isTRUE(.step_clock$open)) {
    cat("\n")
    .step_clock$open <- FALSE
  }
  invisible(NULL)
}

#' @noRd
.in_stage <- function() !is.null(.step_clock$msg)

# Lay a note out: `indent` spaces before every line (a note belongs to the
# stage it is printed under), and a line wider than the console is wrapped
# with a hanging indent. A line that fits is left exactly as written, so a
# preformatted table keeps its columns. Outside an interactive session nothing
# is wrapped: a log keeps one note per line, so it can be searched.
#' @noRd
.say_fmt <- function(txt, indent = 0L, width = NULL, wrap = interactive()) {
  if (!nzchar(txt)) return(txt)
  if (is.null(width)) {
    width <- tryCatch(cli::console_width(), error = function(e) 80L)
    width <- max(60L, min(100L, width))
  }
  lines <- strsplit(txt, "\n", fixed = TRUE)[[1]]
  out <- lapply(lines, function(l) {
    lead <- attr(regexpr("^ *", l), "match.length") + indent
    if (!wrap || cli::ansi_nchar(l) + indent <= width) {
      return(paste0(strrep(" ", indent), l))
    }
    strwrap(l, width = width, indent = lead, exdent = lead + 4L)
  })
  out <- paste(unlist(out), collapse = "\n")
  if (endsWith(txt, "\n")) paste0(out, "\n") else out
}

# Level-2 shorthand, so a call site reads as its level.
#' @noRd
.say2 <- function(...) .say(..., level = 2L)

# Progress written to STDOUT. `cat()` and `message()` are not interchangeable:
# `cat()` goes to stdout and is captured by `capture.output()`, `message()` to
# stderr. Narration that was written with `cat()` keeps its stream and only
# gains the gate, so anything capturing it still sees what it did.
#' @noRd
.cat <- function(..., level = 1L) {
  if (isVerbose(level)) {
    .note_break()
    cat(...)
  }
  invisible(NULL)
}

#' @noRd
.cat2 <- function(...) .cat(..., level = 2L)

# An action that puts something on disk says so once, in one shape:
#
#   Report written to <path>
#   Scenario 'BASE' written to <path>  (12 files, 3.4 MB)
#
# One emitter so the wording cannot drift between writers -- the same event was
# announced four different ways ("saved in", "written to", "Solution written
# to") before this. `what` names the thing and may carry its name or hash;
# `n`/`bytes` are the optional parenthetical.
#' @noRd
.say_written <- function(what, path, n = NULL, bytes = NULL, level = 1L,
                         verbose = NULL, t0 = NULL, note = NULL) {
  on <- if (is.null(verbose)) isVerbose(level) else isTRUE(verbose)
  if (!on) return(invisible(NULL))
  extra <- as.character(note %||% character())
  if (!is.null(n) && length(n) == 1L && !is.na(n)) {
    extra <- c(extra, paste0(n, " file", if (!identical(as.integer(n), 1L)) "s"))
  }
  if (!is.null(bytes) && length(bytes) == 1L && !is.na(bytes)) {
    extra <- c(extra, format(structure(bytes, class = "object_size"),
                             units = "auto"))
  }
  extra <- c(extra, .act_secs(t0))
  message(what, " written to ", path,
          if (length(extra)) paste0("  (", paste(extra, collapse = ", "), ")"))
  invisible(NULL)
}

# An action that takes time reports twice: an opening line when it starts, and
# a closing line with what it did and how long it took.
#
#   Loading scenario
#     project:  <project>
#     scenario: scenarios/<folder>
#   Scenario 'BASE' loaded  (on disk, 0.4s)
#
# `.act()` prints the opening line and returns the start time, which the
# closing emitters (`.say_written()`, `.say_done()`) take as `t0`.
#' @noRd
.act <- function(..., level = 1L, verbose = NULL) {
  on <- if (is.null(verbose)) isVerbose(level) else isTRUE(verbose)
  if (on) message(...)
  Sys.time()
}

#' @noRd
.act_secs <- function(t0) {
  if (is.null(t0)) return(character())
  .step_fmt_secs(as.numeric(Sys.time() - t0, units = "secs"))
}

# A store path in parts short enough to read: the project and the entry's
# folder relative to it, each on its own line. A path outside the open project
# has no relative form and is given whole, as `path`.
#' @noRd
.path_items <- function(path, label = "scenario") {
  norm <- function(p) {
    if (!length(p) || is.na(p[1]) || !nzchar(p[1])) return("")
    gsub("[\\/]+", "/", normalizePath(p[1], winslash = "/", mustWork = FALSE))
  }
  p <- norm(path)
  if (!nzchar(p)) return(character())
  root <- norm(tryCatch(get_project_root(), error = function(e) ""))
  if (nzchar(root) && startsWith(tolower(p), paste0(tolower(root), "/"))) {
    return(stats::setNames(c(root, substring(p, nchar(root) + 2L)),
                           c("project", label)))
  }
  c(path = p)
}

# The same as indented lines, to follow an opening line.
#' @noRd
.path_block <- function(path, label = "scenario") {
  it <- .path_items(path, label)
  if (!length(it)) return("")
  paste0("\n  ", format(paste0(names(it), ":")), " ", it, collapse = "")
}

#' @noRd
.fmt_bytes <- function(bytes) {
  if (is.null(bytes) || length(bytes) != 1L || is.na(bytes)) return(character())
  format(structure(bytes, class = "object_size"), units = "auto")
}

# The closing line of an action that wrote nothing: `what`, what happened to
# it, and where.
#' @noRd
.say_done <- function(what, did, path = NULL, t0 = NULL, note = NULL,
                      level = 1L, verbose = NULL) {
  on <- if (is.null(verbose)) isVerbose(level) else isTRUE(verbose)
  if (!on) return(invisible(NULL))
  extra <- c(as.character(note %||% character()), .act_secs(t0))
  message(what, " ", did, if (!is.null(path)) paste0(" ", path),
          if (length(extra)) paste0("  (", paste(extra, collapse = ", "), ")"))
  invisible(NULL)
}

# How a scenario holds its tables, for the note of a closing line.
#' @noRd
.mode_note <- function(object) {
  if (isTRUE(tryCatch(isInMemory(object), error = function(e) NA))) {
    "in memory"
  } else {
    "on disk"
  }
}

# Resolving a call's level ####################################################
#
# `verbose` is a LEVEL, and a call's level wins for its duration. The emitters
# above read the option and take no argument, which is why the level is
# published rather than threaded: see `.verbose_publish()`.
#
# What a value means:
#
#   a number    itself -- 0 silent, 1 actions, 2 per-object detail
#   TRUE        at least 1, and NEVER LESS than what is already set. A
#               composite verb hands `verbose` to the step it drives as a
#               logical (`solve_model()` -> `interpolate_model()`,
#               `.by_solve_args()`), so a bare TRUE must not demote an outer
#               `verbose = 2` to 1 on the way down.
#   FALSE       0
#   NULL / NA   whatever is set; the caller expressed no opinion
#' @noRd
.verbose_level <- function(verbose,
                           option = options::opt("verbose", env = "energyRt")) {
  cur <- .as_report_level(option)
  if (is.null(verbose) || length(verbose) != 1L || is.na(verbose)) return(cur)
  if (is.logical(verbose)) return(if (isTRUE(verbose)) max(1, cur) else 0)
  .as_report_level(verbose)
}

# Publish a call's level as the option the emitters read, and restore it when
# the CALLER returns -- the borrow-and-restore shape `interpolate_model()`
# already uses for `parent_levels`, `fx_equ` and the storage options, for the
# same stated reason: there is no argument channel into the code that reads it.
#
# `on.exit()` registers on its own frame, so the restore is registered in the
# caller's through `do.call(..., envir = )`. `after = FALSE` puts it first, so
# the level is still in force while the caller's other exit handlers run.
#
# Returns the logical the internals thread onward: every `isTRUE(verbose)` and
# `if (verbose)` gate in the package keeps receiving a logical, which a numeric
# level would silently break (`isTRUE(1)` and `isTRUE(2)` are both FALSE).
#' @noRd
.verbose_publish <- function(verbose, envir = parent.frame()) {
  lvl <- .verbose_level(verbose)
  prev <- options::opt("verbose", env = "energyRt")
  # multimod narrates per symbol ("  <set>: N members") behind its own
  # `multimod.verbose`, which nothing here ever set -- so the matrix route
  # printed its lines at every level. It is level-2 material, and borrowing the
  # option for the call is the only channel into it; multimod needs no change,
  # and an explicit `verbose =` at a `multimod::` call site still wins.
  prev_mm <- getOption("multimod.verbose")
  options(energyRt.verbose = lvl, multimod.verbose = lvl >= 2)
  do.call(base::on.exit,
          list(substitute(options(energyRt.verbose = .p, multimod.verbose = .m),
                          list(.p = prev, .m = prev_mm)),
               add = TRUE, after = FALSE),
          envir = envir)
  lvl >= 1
}

# The solve and read paths take their switch through `...`; `echo` was its
# name before `verbose`.
#' @noRd
.resolve_verbose_arg <- function(arg, default = isVerbose(), publish = TRUE,
                                 envir = parent.frame()) {
  if (!is.null(arg[["echo"]])) {
    if (is.null(arg[["verbose"]])) {
      warning("`echo` has been renamed `verbose`: pass `verbose = ` instead. ",
              "`echo` still works and will be removed in a future release.",
              call. = FALSE)
      arg[["verbose"]] <- arg[["echo"]]
    }
    arg[["echo"]] <- NULL
  }
  if (length(arg[["verbose"]]) == 0L) arg[["verbose"]] <- default
  # The level reaches the emitters through the option, and `arg$verbose` stays
  # the logical the rest of the pipeline tests.
  if (isTRUE(publish)) {
    arg[["verbose"]] <- .verbose_publish(arg[["verbose"]], envir = envir)
  }
  arg
}

# cli's alerts interpolate `{...}` in the CALLING frame, so `.envir` has to be
# forwarded or a wrapped call would look for the variables in here.
#' @noRd
.alert_info <- function(..., level = 1L, .envir = parent.frame()) {
  if (isVerbose(level)) cli::cli_alert_info(..., .envir = .envir)
  invisible(NULL)
}

#' @noRd
.alert_success <- function(..., level = 1L, .envir = parent.frame()) {
  if (isVerbose(level)) cli::cli_alert_success(..., .envir = .envir)
  invisible(NULL)
}

#' @noRd
.alert_warning <- function(..., level = 1L, .envir = parent.frame()) {
  if (isVerbose(level)) cli::cli_alert_warning(..., .envir = .envir)
  invisible(NULL)
}

#' @noRd
.alert_danger <- function(..., level = 1L, .envir = parent.frame()) {
  if (isVerbose(level)) cli::cli_alert_danger(..., .envir = .envir)
  invisible(NULL)
}

# Stage lines ##################################################################
#
# One pipeline step narrates itself as a sequence of stages:
#
#   > building maps: membership + closure          (while it runs)
#   v building maps: membership + closure (2.4s)   (when it is done)
#
# On a dynamic TTY the open line is rewritten in place; elsewhere (logs, tests,
# a non-interactive run) the two forms print as two lines. Moved here from the
# interpolation pipeline, which is where the shape was settled: every step --
# interpolate, write, solve, read -- reports in it, so the machinery belongs
# beside the emitters rather than inside one of its callers.
#
# The stage table is recorded even when quiet: a slow stage can be attributed
# after the fact, without re-running at a higher level.

# Module clock so each stage reports its own elapsed time. The currently-running
# stage is the last `>` (info) line with no matching `v` (done) line yet, so a
# user always sees which stage is in progress -- important for the slow stages
# (ob2mi, densify, the model-size summary) on large models.
.step_clock <- new.env(parent = emptyenv())

.step_fmt_secs <- function(s) {
  if (is.na(s)) "" else if (s < 60) sprintf("%.1fs", s)
  else if (s < 3600) sprintf("%dm %02ds", s %/% 60, round(s %% 60))
  else sprintf("%dh %02dm", s %/% 3600, (s %% 3600) %/% 60)
}

# TRUE when we can rewrite the current terminal line in place (interactive TTY).
# On a dynamic TTY the stage prints `> msg` with no newline and is completed in
# place as `v msg (1.4s)`; otherwise (logs, tests, non-interactive) it falls back
# to two separate lines.
.step_dyn_tty <- function() {
  tryCatch(isTRUE(cli::is_dynamic_tty()), error = function(e) interactive())
}

# Mark the currently-running stage (if any) as done, with elapsed time. On a
# dynamic TTY this overwrites the open `> msg` line in place with `v msg (time)`.
.step_done <- function(verbose = TRUE) {
  if (is.null(.step_clock$msg)) return(invisible())
  # The step that is open decides whether its tick prints: a caller's explicit
  # `verbose` can silence it, but cannot make a step show a closing line whose
  # opening line was suppressed by its own `level`.
  verbose <- isTRUE(verbose) && isTRUE(.step_clock$shown %||% TRUE)
  dt <- as.numeric(Sys.time() - .step_clock$t, units = "secs")

  # Record before printing, so a non-verbose run still accounts for the stage.
  # `peak_mb` is the PER-STAGE heap high-water mark (the mark is reset at each
  # stage start in `.step`); `rss_mb` / `peak_rss_mb` are OS process
  # memory (see `.en_rss` -- the peak is process-lifetime, a running maximum).
  m1 <- tryCatch(.en_mem(), error = function(e) NULL)
  .step_clock$stages <- c(.step_clock$stages %||% list(), list(list(
    stage = .step_clock$msg,
    secs = round(dt, 2),
    mem_mb = if (is.null(m1)) NA_real_ else m1$mem_mb,
    peak_mb = if (is.null(m1)) NA_real_ else m1$peak_mb,
    d_mem_mb = if (is.null(m1) || is.null(.step_clock$m0)) NA_real_
               else round(m1$mem_mb - .step_clock$m0$mem_mb, 1),
    rss_mb = if (is.null(m1)) NA_real_ else m1$rss_mb,
    peak_rss_mb = if (is.null(m1)) NA_real_ else m1$peak_rss_mb)))

  if (!isTRUE(verbose)) {
    .step_clock$open <- FALSE
    .step_clock$msg <- NULL
    return(invisible())
  }
  done <- paste0(.step_clock$msg, " ",
                 cli::col_grey("(", .step_fmt_secs(dt), ")"))
  if (isTRUE(.step_clock$open)) {
    # rewrite the open `> msg` line: `\r` to column 0, then `v msg (time)`. The
    # done text is always longer than `> msg`, so it fully overwrites it.
    cat("\r", cli::col_green(cli::symbol$tick), " ", done, "\n", sep = "")
  } else {
    .alert_success(done, .envir = emptyenv())
  }
  .step_clock$open <- FALSE
  .step_clock$msg <- NULL
  invisible()
}

# One pipeline-stage line. Closes the previous stage (with its elapsed time),
# then announces this one. `msg` is treated literally (no glue interpolation).
#' @param oneline when TRUE (default) and on a dynamic TTY, the stage prints on a
#'   single line completed in place. Set FALSE for stages that emit their own
#'   output while running (e.g. a progressr bar), so that output gets a clean
#'   line and the stage falls back to the two-line info/success form.
#' @noRd
# A long list of names, short enough to read: the first few, the last, and the
# total. Thirty-eight cluster names are three wrapped lines nobody reads, while
# the head and the tail are what identify the family and the order.
#' @noRd
.brief_list <- function(x, n = 3L) {
  x <- as.character(x)
  if (length(x) <= n + 1L) {
    return(paste(x, collapse = ", "))
  }
  paste0(paste(x[seq_len(n)], collapse = ", "), ", ..., ", x[length(x)],
         " (", length(x), " total)")
}

# `level` is the verbosity at which the step SHOWS. The clock runs either way,
# so a step hidden at level 1 still appears in the stage table. The step's own
# visibility is remembered, because `.step_done()` must close the step that is
# actually open: a level-2 step closing a level-1 one with its own flag would
# leave the level-1 line opened and never ticked.
.step <- function(verbose, msg, oneline = TRUE, level = 1L) {
  .step_done()                        # close prior stage with its timing
  .step_clock$t   <- Sys.time()
  .step_clock$msg <- msg
  # reset = TRUE re-arms the heap high-water mark, so this stage's closing
  # probe reports the stage's OWN peak, not the session's.
  .step_clock$m0  <- tryCatch(.en_mem(reset = TRUE), error = function(e) NULL)
  if (!isTRUE(verbose) || !isVerbose(level)) {
    .step_clock$open  <- FALSE
    .step_clock$shown <- FALSE
    return(invisible())
  }
  .step_clock$shown <- TRUE
  if (isTRUE(oneline) && .step_dyn_tty()) {
    # open the line (no newline); .step_done() completes it in place
    cat(cli::col_cyan(cli::symbol$info), " ", msg, sep = "")
    utils::flush.console()
    .step_clock$open <- TRUE
  } else {
    .alert_info(msg, .envir = emptyenv())
    .step_clock$open <- FALSE
  }
  invisible()
}

# The banner every step opens with: the step's name and the choices it resolved.
# `cli_dl` renders a definition list, which is what `interpolate_model()` has
# always printed; `items` is a named character vector.
#' @noRd
.step_banner <- function(title, items = character(), verbose = TRUE) {
  if (!isTRUE(verbose)) return(invisible())
  .step_clock$msg  <- NULL
  .step_clock$open <- FALSE
  .step_clock$t    <- Sys.time()
  cli::cli_h1(title)
  if (length(items)) cli::cli_dl(items)
  invisible()
}

# What a run is, in parts short enough to read ##################################
#
# One absolute path to a run directory is 90-130 characters and wraps, which
# makes the one thing a user needs to find -- the folder -- the hardest line to
# read. The same path in three parts, each on its own line, is shorter than the
# wrapped form and says which part is which:
#
#   project   C:/Users/.../topia
#   scenario  scenarios/BASE-TOPIA12-d365_h24
#   run       runs/mm_highs
#
# A run outside the project (an external or transient `solver.dir`) has no
# relative form, so it keeps its absolute path under `dir`.
#' @noRd
# The three parts of a run directory, from the PATH alone.
#
# `.run_banner_items()` needs a scenario; `mm_run()` is handed a directory and
# nothing else -- and that directory may belong to another project than the
# session's, which is the usual case for a detached solve. The layout is
# `<project>/scenarios/<scenario>/runs/<run>`, so the split is on those two
# fixed segments, and an unrecognised path is reported whole rather than
# guessed at.
#' @noRd
.run_dir_parts <- function(dir) {
  p <- gsub("\\\\", "/", as.character(dir)[1])
  g <- regmatches(p, regexec("^(.*)/scenarios/([^/]+)/runs/(.+)$", p))[[1]]
  if (length(g) == 4L) {
    return(c(project = g[2], scenario = g[3], run = g[4]))
  }
  c(dir = p)
}

.run_banner_items <- function(scen, arg) {
  root <- tryCatch(get_project_root(), error = function(e) NULL)
  spath <- tryCatch(scen@path, error = function(e) "")
  rdir <- arg$solver.dir %||% ""
  norm <- function(p) {
    if (!length(p) || !nzchar(p)) return("")
    gsub("\\\\", "/", normalizePath(p, winslash = "/", mustWork = FALSE))
  }
  under <- function(child, parent) {
    if (!nzchar(child) || !nzchar(parent)) return(NA_character_)
    if (!startsWith(child, paste0(parent, "/"))) return(NA_character_)
    substring(child, nchar(parent) + 2L)
  }
  nroot <- norm(root %||% "")
  nscen <- norm(spath)
  nrun <- norm(rdir)
  sc_rel <- under(nscen, nroot)
  run_rel <- under(nrun, nscen)

  sv <- scen@settings@solver
  backend <- paste0(sv$lang %||% "?",
                    if (nzchar(sv$solver %||% "")) paste0(" (", sv$solver, ")"))
  if (nzchar(sv$name %||% "")) backend <- paste0(backend, "  preset ", sv$name)

  # The files a reader goes looking for afterwards. Named, not resolved: they
  # are written by the phase this banner opens, so most do not exist yet.
  logs <- c("output/log.csv",
            if (grepl("^(glpk|cbcb|mm|multimod)$", sv$lang %||% "",
                      ignore.case = TRUE)) "solver.log",
            if (grepl("^gams$", sv$lang %||% "", ignore.case = TRUE)) {
              "energyRt.lst"
            })

  items <- c(
    project  = if (nzchar(nroot)) nroot else NULL,
    scenario = if (!is.na(sc_rel)) sc_rel else if (nzchar(nscen)) nscen,
    run      = if (!is.na(run_rel)) run_rel else NULL,
    dir      = if (is.na(run_rel) && nzchar(nrun)) nrun else NULL,
    backend  = backend,
    record   = if (isTRUE(arg$run.record)) "run.yml" else NULL,
    logs     = paste(logs, collapse = ", ")
  )
  items[!vapply(items, function(x) is.null(x) || !nzchar(x), logical(1))]
}
