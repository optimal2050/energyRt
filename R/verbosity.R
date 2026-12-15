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
  .emit(.say_fmt(.makeMessage(...), indent = if (.in_stage()) 2L else 0L))
  .note_resume()
  invisible(NULL)
}

# The one channel every line goes out on: plain standard output, as `print()`
# uses. The `verbose` level is the control; `suppressMessages()` is not.
#' @noRd
.emit <- function(...) {
  cat(.makeMessage(...), "\n", sep = "")
  invisible(NULL)
}

# Run `expr` with nothing reported: the level is 0 while it runs, and messages
# of other packages are muffled. The package's own lines are printed, not
# signalled, so `suppressMessages()` alone does not silence an inner call.
#' @noRd
.quiet <- function(expr) {
  op <- options(energyRt.verbose = 0)
  on.exit(options(op), add = TRUE)
  suppressMessages(expr)
}

# The widest a rule is drawn.
.RULE_WIDTH <- 70L

# A horizontal rule the width of the console, with an optional title.
#' @noRd
.rule_line <- function(title = NULL) {
  width <- max(20L, min(.RULE_WIDTH, getOption("width", 80L)))
  if (is.null(title)) return(strrep("-", width))
  head <- paste0("== ", title, " ")
  paste0(head, strrep("=", max(3L, width - nchar(head))))
}

# A note emitted while a stage line is open (`i msg`, no newline yet) would be
# appended to that line. The line is ended first, and the stage then closes on
# a line of its own.
#' @noRd
.note_break <- function() {
  if (identical(.step_clock$mode, "line")) {
    if ((.step_clock$drawn %||% 0L) > 0L) {
      .step_line_clear()
      .step_clock$redraw <- TRUE
    }
  } else if (isTRUE(.step_clock$open)) {
    .step_out("\n")
    .step_clock$open <- FALSE
  }
  invisible(NULL)
}

# The rewritten stage line is put back under a note that interrupted it.
#' @noRd
.note_resume <- function() {
  if (isTRUE(.step_clock$redraw)) {
    .step_clock$redraw <- FALSE
    if (identical(.step_clock$mode, "line") && !is.null(.step_clock$msg)) {
      .step_line_draw()
    }
  }
  invisible(NULL)
}

# A note is indented under its stage only where stages have lines of their own.
#' @noRd
.in_stage <- function() {
  !is.null(.step_clock$msg) && identical(.step_clock$mode, "full")
}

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

# One line of a step's settings block: the key padded so the values of the
# block start in one column.
#' @noRd
.say_setting <- function(key, ..., level = 1L) {
  if (!isVerbose(level)) return(invisible(NULL))
  .note_break()
  .emit(paste0(
    if (.in_stage()) "  ",
    formatC(paste0(key, ":"), width = -.SETTING_KEY_WIDTH), " ",
    .makeMessage(...)
  ))
  .note_resume()
  invisible(NULL)
}
.SETTING_KEY_WIDTH <- 10L

# A processing note: what was done, under a capitalised label.
#' @noRd
.say_act <- function(label, ..., level = 1L) {
  if (!isVerbose(level)) return(invisible(NULL))
  .note_break()
  txt <- .say_fmt(
    paste0(label, ": ", .makeMessage(...)),
    indent = if (.in_stage()) 2L else 0L
  )
  .emit(txt)
  .note_resume()
  invisible(NULL)
}

# The line between a step's settings and its processing.
#' @noRd
.say_rule <- function(level = 1L) {
  if (!isVerbose(level)) return(invisible(NULL))
  .note_break()
  .emit(.rule_line())
  .note_resume()
  invisible(NULL)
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
    .note_resume()
  }
  invisible(NULL)
}

#' @noRd
.cat2 <- function(...) .cat(..., level = 2L)

# An action that puts something on disk says so once, in one shape:
#
#   Report written to <path>
#   Scenario 'REF' written to <path>  (12 files, 3.4 MB)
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
  .note_break()
  .emit(what, " written to ", .show_path(path),
          if (length(extra)) paste0("  (", paste(extra, collapse = ", "), ")"))
  invisible(NULL)
}

# An action that takes time reports twice: an opening line when it starts, and
# a closing line with what it did and how long it took.
#
#   Loading scenario
#     project:  <project>
#     scenario: scenarios/<folder>
#   Scenario 'REF' loaded  (on disk, 0.4s)
#
# `.act()` prints the opening line and returns the start time, which the
# closing emitters (`.say_written()`, `.say_done()`) take as `t0`.
#' @noRd
.act <- function(..., level = 1L, verbose = NULL) {
  on <- if (is.null(verbose)) isVerbose(level) else isTRUE(verbose)
  if (on) {
    .note_break()
    .emit(...)
  }
  Sys.time()
}

#' @noRd
.act_secs <- function(t0) {
  if (is.null(t0)) return(character())
  .step_fmt_secs(as.numeric(Sys.time() - t0, units = "secs"))
}

# Paths in what is printed and reported ########################################
#
# Output is short by default, so that it can be shared: a project is named,
# not located, and a path is given relative to the project, the session's
# temporary folder or the user's home. `options(energyRt.full_paths = TRUE)`
# shows every path whole; `full_paths = ` on a function does so for one call.
# Errors and warnings always give the whole path.

#' @noRd
.full_paths <- function(x = NULL) {
  isTRUE(x %||% tryCatch(options::opt("full_paths", env = "energyRt"),
                         error = function(e) FALSE))
}

# `full_paths = ` of a call, for the duration of the calling function.
#' @noRd
.full_paths_set <- function(x, envir = parent.frame()) {
  if (is.null(x)) return(invisible(NULL))
  old <- options(energyRt.full_paths = isTRUE(x))
  do.call(on.exit, list(substitute(options(old), list(old = old)), add = TRUE),
          envir = envir)
  invisible(NULL)
}

#' @noRd
.norm_path <- function(p) {
  if (!length(p) || is.na(p[1]) || !nzchar(p[1])) return("")
  sub("/$", "", gsub("[\\/]+", "/", normalizePath(p[1], winslash = "/",
                                                 mustWork = FALSE)))
}

# The project as output names it: its folder name, or its path in full.
#' @noRd
.project_label <- function(root = NULL) {
  root <- .norm_path(root %||% tryCatch(get_project_root(), error = function(e) ""))
  if (!nzchar(root)) return("")
  if (.full_paths()) root else basename(root)
}

# A path as output shows it. Short form: relative to the open project, else
# `<tempdir>/...` or `~/...`; a path under none of them is given whole.
#' @noRd
.show_path <- function(path) {
  if (!length(path) || is.na(path[1]) || !nzchar(path[1])) return(path)
  if (.full_paths()) return(path)
  # a path already given relative to something is left as it is
  if (!grepl("^([A-Za-z]:|/|\\\\|~)", path[1])) return(path)
  p <- .norm_path(path)
  under <- function(parent) {
    parent <- .norm_path(parent)
    if (!nzchar(parent)) return(NULL)
    if (identical(tolower(p), tolower(parent))) return("")
    if (!startsWith(tolower(p), paste0(tolower(parent), "/"))) return(NULL)
    substring(p, nchar(parent) + 2L)
  }
  rel <- under(tryCatch(get_project_root(), error = function(e) ""))
  if (!is.null(rel)) return(if (nzchar(rel)) rel else ".")
  rel <- under(tempdir())
  if (!is.null(rel)) return(paste0("<tempdir>", if (nzchar(rel)) "/", rel))
  home <- Sys.getenv("USERPROFILE", Sys.getenv("HOME", ""))
  rel <- under(home)
  if (!is.null(rel)) return(paste0("~", if (nzchar(rel)) "/", rel))
  p
}

# A store path in parts short enough to read: the project and the entry's
# folder relative to it, each on its own line. A path outside the open project
# has no relative form and is given as `path`.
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
    return(stats::setNames(c(.project_label(root), substring(p, nchar(root) + 2L)),
                           c("project", label)))
  }
  c(path = .show_path(p))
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
  .note_break()
  .emit(what, " ", did, if (!is.null(path)) paste0(" ", .show_path(path)),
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
#               `.solve_arg_names()`), so a bare TRUE must not demote an outer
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
  if (isVerbose(level)) {
    .note_break()
    cli::cli_alert_info(..., .envir = .envir)
    .note_resume()
  }
  invisible(NULL)
}

#' @noRd
.alert_success <- function(..., level = 1L, .envir = parent.frame()) {
  if (isVerbose(level)) {
    .note_break()
    cli::cli_alert_success(..., .envir = .envir)
    .note_resume()
  }
  invisible(NULL)
}

#' @noRd
.alert_warning <- function(..., level = 1L, .envir = parent.frame()) {
  if (isVerbose(level)) {
    .note_break()
    cli::cli_alert_warning(..., .envir = .envir)
    .note_resume()
  }
  invisible(NULL)
}

#' @noRd
.alert_danger <- function(..., level = 1L, .envir = parent.frame()) {
  if (isVerbose(level)) {
    .note_break()
    cli::cli_alert_danger(..., .envir = .envir)
    .note_resume()
  }
  invisible(NULL)
}

# Stage lines ##################################################################
#
# One pipeline step narrates itself as a sequence of stages. What a stage
# prints depends on the level:
#
#   level 1  one line, rewritten in place by each stage and gone when the last
#            one closes: `(9/24) building maps: value`. Only where the console
#            can rewrite a line; a log gets no stage lines. A stage that shows
#            a progress bar keeps its line, as the heading of the bar.
#   level 2  a line per stage, closed with its time:
#            `building maps: value (2.4s)`.
#
# The stage table is recorded at every level: a slow stage can be attributed
# after the fact, without re-running at a higher level.

.step_clock <- new.env(parent = emptyenv())

.step_fmt_secs <- function(s) {
  if (is.na(s)) "" else if (s < 60) sprintf("%.1fs", s)
  else if (s < 3600) sprintf("%dm %02ds", s %/% 60, round(s %% 60))
  else sprintf("%dh %02dm", s %/% 3600, (s %% 3600) %/% 60)
}

# TRUE when the current terminal line can be rewritten in place.
.step_dyn_tty <- function() {
  tryCatch(isTRUE(cli::is_dynamic_tty()), error = function(e) interactive())
}

# The number of stages a run expects, for the `(k/N)` counter. Unset, the
# stage line carries no counter. A run that meets more stages than it planned
# raises `N` with `k`.
#' @noRd
.step_plan <- function(n) {
  .step_clock$k <- 0L
  .step_clock$n <- if (is.null(n)) NULL else as.integer(n)
  invisible()
}

# A stage that turns out to be needed after the plan was made.
#' @noRd
.step_plan_more <- function(n = 1L) {
  if (!is.null(.step_clock$n)) .step_clock$n <- .step_clock$n + as.integer(n)
  invisible()
}

# Stage lines are written, not signalled: they rewrite themselves in place.
# Standard output, as `.emit()` uses.
#' @noRd
.step_out <- function(...) {
  cat(..., sep = "")
  utils::flush.console()
  invisible()
}

#' @noRd
.step_label <- function() {
  paste0(
    if (!is.null(.step_clock$n)) {
      sprintf("(%d/%d) ", .step_clock$k, .step_clock$n)
    },
    .step_clock$msg
  )
}

#' @noRd
.step_line_draw <- function() {
  txt <- .step_label()
  width <- tryCatch(cli::console_width(), error = function(e) 80L) - 1L
  if (nchar(txt) > width) txt <- substr(txt, 1L, width)
  pad <- max(0L, (.step_clock$drawn %||% 0L) - nchar(txt))
  .step_out("\r", txt, strrep(" ", pad))
  .step_clock$drawn <- nchar(txt)
  invisible()
}

#' @noRd
.step_line_clear <- function() {
  n <- .step_clock$drawn %||% 0L
  if (n > 0L) {
    .step_out("\r", strrep(" ", n), "\r")
  }
  .step_clock$drawn <- 0L
  invisible()
}

# Close the running stage: record it, and finish what it printed.
.step_done <- function(verbose = TRUE) {
  if (is.null(.step_clock$msg)) return(invisible())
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

  mode <- .step_clock$mode %||% "none"
  if (identical(mode, "line")) {
    .step_line_clear()
  } else if (identical(mode, "full")) {
    took <- paste0("(", .step_fmt_secs(dt), ")")
    if (isTRUE(.step_clock$open)) {
      .step_out(" ", took, "\n")
    } else if (isTRUE(verbose)) {
      .step_out(.step_clock$msg, " ", took, "\n")
    }
  }
  .step_clock$open <- FALSE
  .step_clock$mode <- NULL
  .step_clock$redraw <- FALSE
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

# `level` is kept for the call sites that name it; every stage shows on the
# level-1 line and has its own line at level 2.
# `draw = FALSE` keeps the stage off the level-1 line: the stage that resolves
# the settings prints them, and a line drawn and cleared in between would
# split the settings block.
.step <- function(verbose, msg, oneline = TRUE, level = 1L, draw = TRUE) {
  .step_done()                        # close prior stage with its timing
  .step_clock$t   <- Sys.time()
  .step_clock$msg <- msg
  # reset = TRUE re-arms the heap high-water mark, so this stage's closing
  # probe reports the stage's OWN peak, not the session's.
  .step_clock$m0  <- tryCatch(.en_mem(reset = TRUE), error = function(e) NULL)
  if (!is.null(.step_clock$n)) {
    .step_clock$k <- (.step_clock$k %||% 0L) + 1L
    if (.step_clock$k > .step_clock$n) .step_clock$n <- .step_clock$k
  }
  .step_clock$open <- FALSE
  .step_clock$mode <- "none"
  if (!isTRUE(verbose) || !isVerbose(1L)) return(invisible())
  if (isVerbose(2L)) {
    .step_clock$mode <- "full"
    if (isTRUE(oneline)) {
      # left open; `.step_done()` appends the time
      .step_out(msg)
      .step_clock$open <- TRUE
    } else {
      .step_out(msg, "\n")
    }
  } else if (!isTRUE(draw)) {
    .step_clock$mode <- "none"
  } else if (!isTRUE(oneline)) {
    # the stage draws a progress bar of its own: a kept line names it
    .step_clock$mode <- "head"
    .step_out(.step_label(), "\n")
  } else if (.step_dyn_tty()) {
    .step_clock$mode <- "line"
    .step_line_draw()
  } else {
    # a log or a console that cannot redraw keeps the stage as a plain line
    .step_clock$mode <- "head"
    .step_out(.step_label(), "\n")
  }
  invisible()
}

# The banner every step opens with: the step's name and the choices it resolved.
# `cli_dl` renders a definition list, which is what `interpolate_model()` has
# always printed; `items` is a named character vector.
#' @noRd
.step_banner <- function(title, items = character(), verbose = TRUE,
                         rule = FALSE) {
  if (!isTRUE(verbose)) return(invisible())
  .step_clock$msg  <- NULL
  .step_clock$open <- FALSE
  .step_clock$mode <- NULL
  .step_clock$drawn <- 0L
  .step_clock$redraw <- FALSE
  .step_clock$t    <- Sys.time()
  .step_plan(NULL)
  .emit("")
  .emit(.rule_line(title))
  if (length(items)) {
    if (!is.null(names(items))) {
      items <- paste(formatC(paste0(names(items), ":"),
                             width = -.SETTING_KEY_WIDTH), items)
    }
    .emit(paste(items, collapse = "\n"))
  }
  if (isTRUE(rule)) .emit(.rule_line())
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
#   scenario  scenarios/REF-TOPIA12-d365_h24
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
    project  = if (nzchar(nroot)) .project_label(nroot) else NULL,
    scenario = if (!is.na(sc_rel)) sc_rel else if (nzchar(nscen)) .show_path(nscen),
    run      = if (!is.na(run_rel)) run_rel else NULL,
    dir      = if (is.na(run_rel) && nzchar(nrun)) .show_path(nrun) else NULL,
    backend  = backend,
    record   = if (isTRUE(arg$run.record)) "run.yml" else NULL,
    logs     = paste(logs, collapse = ", ")
  )
  items[!vapply(items, function(x) is.null(x) || !nzchar(x), logical(1))]
}
