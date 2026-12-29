# Cheat-sheet builder: YAML spec -> Typst (PDF) + standalone HTML.
#
# Usage (from the package root or anywhere):
#   Rscript cheatsheets/build.R              # every *.yml in cheatsheets/
#   Rscript cheatsheets/build.R technology   # one sheet
#   Rscript cheatsheets/build.R --publish    # also write the site files:
#     pkgdown/assets/cheatsheets/<pkg>-cheatsheet-<sheet>.pdf (also copied
#     into the built site, if there is one), vignettes/articles/cheatsheets/
#     <sheet>.htm and the generated vignettes/articles/cheatsheet-<sheet>.Rmd
#
# Output for review goes to cheatsheets/_build/ (git-ignored).
#
# The spec holds the layout and the short prose. Signatures, slot columns,
# defaults, units and model variables are read from the package itself, and a
# name the package no longer has stops the build. Snippets marked `eval`
# (the default) and every figure are run against the package loaded from
# source, so the code on a sheet is the code that works.

suppressPackageStartupMessages({
  library(yaml)
})

# ---------------------------------------------------------------- locations --
.this_file <- function() {
  f <- grep("^--file=", commandArgs(FALSE), value = TRUE)
  if (length(f)) return(normalizePath(sub("^--file=", "", f[1]), "/"))
  normalizePath("cheatsheets/build.R", "/", mustWork = TRUE)
}
cs_dir <- dirname(.this_file())
pkg_root <- dirname(cs_dir)
build_dir <- file.path(cs_dir, "_build")
dir.create(file.path(build_dir, "fig"), recursive = TRUE, showWarnings = FALSE)

desc <- read.dcf(file.path(pkg_root, "DESCRIPTION"))
pkg <- unname(desc[1, "Package"])
pkg_version <- unname(desc[1, "Version"])
# A fourth version component of 9000 or more marks a development version.
pkg_dev <- isTRUE(unclass(package_version(pkg_version))[[1]][4] >= 9000)
ver_label <- paste0(pkg, " ", pkg_version, if (pkg_dev) " (dev)")
pkg_url <- trimws(strsplit(unname(desc[1, "URL"]), ",")[[1]][1])
ref_url <- function(topic) paste0(sub("/$", "", pkg_url), "/reference/", topic, ".html")
# The PDF carries the package name: `<pkg>-cheatsheet.pdf` for a sheet named
# after the package, `<pkg>-cheatsheet-<sheet>.pdf` otherwise.
pdf_name <- function(sheet) {
  if (identical(sheet, pkg)) paste0(pkg, "-cheatsheet.pdf") else paste0(pkg, "-cheatsheet-", sheet, ".pdf")
}

quarto_bin <- function() {
  q <- Sys.getenv("QUARTO_PATH", "")
  if (nzchar(q)) return(q)
  q <- Sys.which("quarto")
  if (nzchar(q)) return(unname(q))
  stop("quarto not found: set QUARTO_PATH or put quarto on PATH")
}

# ------------------------------------------------------------- the package --
# `CS_LOAD_ALL` (paths separated by `;`): other packages to load from source
# first, in place of their installed copies.
for (p in strsplit(Sys.getenv("CS_LOAD_ALL", ""), ";", fixed = TRUE)[[1]]) {
  if (nzchar(p)) suppressMessages(pkgload::load_all(p, quiet = TRUE, helpers = FALSE))
}
suppressMessages(pkgload::load_all(pkg_root, quiet = TRUE, export_all = FALSE,
                                   helpers = FALSE))
ns <- asNamespace(pkg)
exports <- getNamespaceExports(ns)
classes_doc <- get0(".classes", envir = ns, inherits = FALSE)
col_param <- get0(".col_param", envir = ns, inherits = FALSE)
model_vars <- tryCatch(getExportedValue(pkg, "model_structure"), error = function(e) NULL)

# Rd index: alias -> topic file + title.
rd_index <- local({
  files <- list.files(file.path(pkg_root, "man"), "\\.Rd$", full.names = TRUE)
  rows <- lapply(files, function(f) {
    rd <- tools::parse_Rd(f, permissive = TRUE)
    tags <- vapply(rd, function(x) attr(x, "Rd_tag"), "")
    txt <- function(tag) {
      x <- rd[tags == tag]
      if (!length(x)) return("")
      s <- paste(unlist(lapply(x, function(e) as.character(e))), collapse = "")
      s <- gsub("\\\\[a-zA-Z]+\\{([^{}]*)\\}", "\\1", s)
      trimws(gsub("\\s+", " ", s))
    }
    aliases <- unlist(lapply(rd[tags == "\\alias"], as.character))
    data.frame(alias = trimws(aliases),
               topic = sub("\\.Rd$", "", basename(f)),
               title = txt("\\title"))
  })
  do.call(rbind, rows)
})

# --------------------------------------------------------- the Python twin --
# A package with python/src/<pkg>/__init__.py has a Python binding. Its
# `__all__` lists the names; the top-level `def`s of the module files give
# their parameters. A function line on a sheet gets a `py` badge when the
# binding has the same name and every argument the line shows; `py: name`
# names a different Python function, `py_args:` lists its arguments when they
# differ (shown on a line of their own), `py: false` drops it.
py_dir <- file.path(pkg_root, "python", "src", pkg)
py_all <- character()
py_defs <- list()
if (file.exists(file.path(py_dir, "__init__.py"))) {
  init <- paste(readLines(file.path(py_dir, "__init__.py"), warn = FALSE), collapse = "\n")
  blk <- regmatches(init, regexpr("__all__\\s*=\\s*\\[[^]]*\\]", init))
  if (length(blk)) {
    py_all <- gsub("[\"']", "", regmatches(blk, gregexpr("[\"'][A-Za-z_][A-Za-z0-9_]*[\"']", blk))[[1]])
  }
  py_params <- function(s) {
    # drop bracketed parts (type hints, default tuples), then split on commas
    repeat {
      s2 <- gsub("\\[[^][]*\\]|\\([^()]*\\)|\\{[^{}]*\\}", "", s)
      if (identical(s2, s)) break
      s <- s2
    }
    p <- trimws(strsplit(s, ",", fixed = TRUE)[[1]])
    p <- sub("\\s*[:=].*$", "", p)
    p <- ifelse(grepl("^\\*\\*?[A-Za-z_]", p), "...", p)
    setdiff(p[nzchar(p)], c("*", "/", "self"))
  }
  for (f in list.files(py_dir, "\\.py$", full.names = TRUE)) {
    src <- paste(readLines(f, warn = FALSE), collapse = "\n")
    hits <- regmatches(src, gregexpr("(?ms)^def\\s+[A-Za-z_][A-Za-z0-9_]*\\s*\\(.*?\\)\\s*(->[^:\n]*)?:\\s*$",
                                     src, perl = TRUE))[[1]]
    for (h in hits) {
      nm <- sub("(?s)^def\\s+([A-Za-z0-9_]+).*$", "\\1", h, perl = TRUE)
      body <- sub("(?s)^def\\s+[A-Za-z0-9_]+\\s*\\((.*)\\)\\s*(->[^:\n]*)?:\\s*$", "\\1", h, perl = TRUE)
      if (is.null(py_defs[[nm]])) py_defs[[nm]] <- py_params(body)
    }
  }
}
if (length(py_all)) {
  message(sprintf("Python twin: %d exported names, %d of them with a signature read",
                  length(py_all), sum(py_all %in% names(py_defs))))
}
py_alias <- pkg
py_url <- NULL
py_missing <- new.env()

# ------------------------------------------------------------------ markup --
# Spec prose uses a small inline syntax: `code`, **bold**, *italic*,
# [text](https://...).
# A code span naming an export as `fun()` links to its reference page.
tokens <- function(x) {
  x <- paste(x, collapse = " ")
  out <- list()
  re <- "\\[[^]]+\\]\\(https?://[^)[:space:]]+\\)|`([^`]+)`|\\*\\*([^*]+)\\*\\*|\\*([^*]+)\\*"
  while (nzchar(x)) {
    m <- regexpr(re, x, perl = TRUE)
    if (m < 0) { out[[length(out) + 1]] <- list("t", x); break }
    if (m > 1) out[[length(out) + 1]] <- list("t", substr(x, 1, m - 1))
    hit <- regmatches(x, m)
    if (startsWith(hit, "[")) {
      cut <- regexpr("](", hit, fixed = TRUE)
      out[[length(out) + 1]] <- list("l", substr(hit, 2, cut - 1), substr(hit, cut + 2, nchar(hit) - 1))
      x <- substr(x, m + attr(m, "match.length"), nchar(x))
      next
    }
    kind <- if (startsWith(hit, "`")) "c" else if (startsWith(hit, "**")) "b" else "i"
    inner <- switch(kind, c = substr(hit, 2, nchar(hit) - 1),
                    b = substr(hit, 3, nchar(hit) - 2),
                    i = substr(hit, 2, nchar(hit) - 1))
    out[[length(out) + 1]] <- list(kind, inner)
    x <- substr(x, m + attr(m, "match.length"), nchar(x))
  }
  out
}
fun_link <- function(code) {
  f <- sub("\\(.*$", "", code)
  if (grepl("\\(\\)$", code) && f %in% exports) {
    a <- rd_index[rd_index$alias == f, ]
    if (nrow(a)) return(ref_url(a$topic[1]))
  }
  NULL
}
mentioned <- new.env()
note_fun <- function(f) if (f %in% exports) assign(f, TRUE, envir = mentioned)

typ_str <- function(x) {
  x <- gsub("\\\\", "\\\\\\\\", x)
  x <- gsub("\"", "\\\\\"", x)
  x <- gsub("\n", "\\\\n", x)
  paste0("\"", x, "\"")
}
md_typ <- function(x) {
  if (is.null(x) || !length(x)) return("[]")
  parts <- vapply(tokens(x), function(t) {
    switch(t[[1]],
      t = paste0("#", typ_str(t[[2]])),
      b = {   # a bold `**fun()**` links to its help page, in the text colour
        u <- fun_link(t[[2]])
        if (!is.null(u)) note_fun(sub("\\(.*$", "", t[[2]]))
        r <- paste0("#strong(", typ_str(t[[2]]), ")")
        if (is.null(u)) r else paste0("#link(", typ_str(u), ")[#text(fill: ink)[", r, "]]")
      },
      i = paste0("#emph(", typ_str(t[[2]]), ")"),
      l = paste0("#link(", typ_str(t[[3]]), ")[#", typ_str(t[[2]]), "]"),
      c = {
        u <- fun_link(t[[2]])
        if (!is.null(u)) note_fun(sub("\\(.*$", "", t[[2]]))
        r <- paste0("#raw(", typ_str(t[[2]]), ")")
        if (is.null(u)) r else paste0("#link(", typ_str(u), ")[", r, "]")
      })
  }, "")
  paste0("[", paste(parts, collapse = ""), "]")
}
html_esc <- function(x) {
  x <- gsub("&", "&amp;", x, fixed = TRUE)
  x <- gsub("<", "&lt;", x, fixed = TRUE)
  gsub(">", "&gt;", x, fixed = TRUE)
}
# text of an attribute: a quote would end it
attr_esc <- function(x) gsub("\"", "&quot;", html_esc(x), fixed = TRUE)
md_html <- function(x) {
  if (is.null(x) || !length(x)) return("")
  paste(vapply(tokens(x), function(t) {
    s <- html_esc(t[[2]])
    switch(t[[1]], t = s, i = paste0("<i>", s, "</i>"),
      b = {
        u <- fun_link(t[[2]])
        if (is.null(u)) paste0("<b>", s, "</b>")
        else paste0("<a style=\"color:inherit\" href=\"", u, "\"><b>", s, "</b></a>")
      },
      l = paste0("<a href=\"", t[[3]], "\">", s, "</a>"),
      c = {
        u <- fun_link(t[[2]])
        if (is.null(u)) paste0("<code>", s, "</code>")
        else paste0("<a href=\"", u, "\"><code>", s, "</code></a>")
      })
  }, ""), collapse = "")
}

# ---------------------------------------------------------- evaluation env --
eval_env <- NULL
eval_dir <- NULL

# `fixture: <name>`: objects made by cheatsheets/fixtures/<name>.R (a solve,
# say), shared by every sheet that names it. The script runs once and its
# objects are cached in _build/fixtures/<name>/, keyed on the script and the
# package sources and data; it gets `fixture_dir` (its own folder) to work in, and so
# does the sheet's setup. Fixture code is not on the sheet and covers nothing.
fixture_mem <- new.env()
load_fixture <- function(name) {
  if (!is.null(fixture_mem[[name]])) return(fixture_mem[[name]])
  src <- file.path(cs_dir, "fixtures", paste0(name, ".R"))
  if (!file.exists(src)) stop("fixture `", name, "`: no file ", src, call. = FALSE)
  fx_dir <- file.path(build_dir, "fixtures", name)
  inputs <- c(src, file.path(pkg_root, "DESCRIPTION"),
              list.files(file.path(pkg_root, c("R", "data")), full.names = TRUE))
  key <- paste(unname(tools::md5sum(inputs)), collapse = "")
  rds <- file.path(fx_dir, "objects.rds")
  key_file <- file.path(fx_dir, "key.txt")
  if (file.exists(rds) && file.exists(key_file) && identical(readLines(key_file), key)) {
    objs <- readRDS(rds)
  } else {
    message("  fixture `", name, "`: running ", basename(src), " (cached afterwards)")
    unlink(fx_dir, recursive = TRUE)
    dir.create(fx_dir, recursive = TRUE)
    env <- new.env(parent = globalenv())
    env$fixture_dir <- normalizePath(fx_dir, "/")
    old <- setwd(fx_dir)
    on.exit(setwd(old))
    t0 <- Sys.time()
    utils::capture.output(suppressMessages(sys.source(src, envir = env)))
    message(sprintf("  fixture `%s`: %.0f s", name, as.numeric(Sys.time() - t0, units = "secs")))
    objs <- as.list(env, all.names = FALSE)
    saveRDS(objs, rds)
    writeLines(key, key_file)
  }
  objs$fixture_dir <- normalizePath(fx_dir, "/")
  assign(name, objs, envir = fixture_mem)
  objs
}

reset_eval <- function(setup, fixture = NULL) {
  eval_dir <<- file.path(tempdir(), paste0("cs_", as.integer(Sys.time())))
  dir.create(eval_dir, showWarnings = FALSE)
  eval_env <<- new.env(parent = globalenv())
  for (fx in unlist(fixture)) list2env(load_fixture(fx), envir = eval_env)
  if (!is.null(setup)) {
    run_code(setup, "setup")
    # the setup is not shown on the sheet, so its calls do not count as covered
    rm(list = ls(mentioned), envir = mentioned)
  }
}
run_code <- function(code, where) {
  exprs <- tryCatch(parse(text = code, keep.source = FALSE),
                    error = function(e) stop(where, ": does not parse\n", conditionMessage(e)))
  for (f in intersect(all.names(exprs), exports)) note_fun(f)
  old <- setwd(eval_dir)
  on.exit(setwd(old))
  val <- NULL
  for (e in exprs) {
    tryCatch(utils::capture.output(val <- suppressMessages(eval(e, eval_env))),
      error = function(err) stop(where, ": snippet failed at `",
                                 paste(deparse(e)[1], collapse = ""), "`\n",
                                 conditionMessage(err), call. = FALSE))
  }
  invisible(val)   # the last value: a figure prints it when it is a ggplot
}
parse_only <- function(code, where) {
  exprs <- tryCatch(parse(text = code, keep.source = FALSE),
                    error = function(e) stop(where, ": does not parse\n", conditionMessage(e)))
  for (f in intersect(all.names(exprs), exports)) note_fun(f)
}

# ------------------------------------------------------------- item kinds --
# Each resolver returns list(typ = <Typst code>, html = <HTML>).

item_text <- function(it, where) {
  # `head:` starts the line with a heading in the accent colour
  if (!is.null(it$head)) {
    return(list(typ = paste0("#subhead(", md_typ(it$head), ", ", if (nzchar(it$text)) md_typ(it$text) else "[]", ")"),
                html = paste0("<p><b style=\"color:var(--accent)\">", md_html(it$head), "</b> ", md_html(it$text), "</p>")))
  }
  list(typ = paste0("#para(", md_typ(it$text), ")"),
       html = paste0("<p>", md_html(it$text), "</p>"))
}

# `side:` lists of items set side by side, in columns of equal width or in the
# proportions of `widths:`.
item_side <- function(it, where) {
  cols <- lapply(it$side, function(cl) lapply(cl, resolve_item, where = where))
  cell <- function(k) vapply(cols, function(cl) paste(vapply(cl, `[[`, "", k), collapse = "\n"), "")
  w <- if (is.null(it$widths)) rep(1, length(cols)) else unlist(it$widths)
  if (length(w) != length(cols)) stop(where, ": `widths` needs one number per column", call. = FALSE)
  list(typ = sprintf("#grid(columns: (%s), column-gutter: 4mm, %s)", paste0(w, "fr", collapse = ", "),
                     paste0("[", cell("typ"), "]", collapse = ", ")),
       html = sprintf("<div class=\"gallery\" style=\"--gc:%d%s\">%s</div>", length(cols),
                      if (is.null(it$widths)) "" else paste0(";--gt:", paste0("minmax(0,", w, "fr)", collapse = " ")),
                      paste0("<div>", cell("html"), "</div>", collapse = "")))
}

item_bullets <- function(it, where) {
  b <- unlist(it$bullets)
  list(typ = paste0("#bullets(", paste(vapply(b, md_typ, ""), collapse = ", "), ")"),
       html = paste0("<ul>", paste0("<li>", vapply(b, md_html, ""), "</li>", collapse = ""), "</ul>"))
}

fmt_default <- function(v) {
  if (is.character(v) && length(v) == 1) return(paste0("\"", v, "\""))
  s <- paste(deparse(v), collapse = "")
  if (nchar(s) > 14) "…" else s
}

item_fn <- function(it, where) {
  f <- it$fn
  # an S3 method (`autoplot.scenario`) is documented but not exported: it is
  # accepted when it has an Rd alias, and counts its generic as covered
  is_method <- !f %in% exports && is.function(get0(f, envir = ns, inherits = FALSE)) &&
    f %in% rd_index$alias && sub("\\..*$", "", f) %in% exports
  if (!f %in% exports && !is_method) stop(where, ": `", f, "` is not exported by ", pkg)
  note_fun(if (is_method) sub("\\..*$", "", f) else f)
  a <- rd_index[rd_index$alias == f, ]
  if (!nrow(a)) stop(where, ": `", f, "` has no Rd topic")
  fm <- formals(get(f, envir = ns))
  if (!is.null(it$sig)) {
    sig <- it$sig
  } else {
    nm <- names(fm)
    keep <- if (is.null(it$args)) nm else unlist(it$args)
    bad <- setdiff(setdiff(keep, "..."), nm)
    if (length(bad)) stop(where, ": `", f, "` has no argument(s) ", paste(bad, collapse = ", "))
    parts <- vapply(keep, function(n) {
      if (n == "...") return("...")
      no_default <- is.name(fm[[n]]) && !nzchar(as.character(fm[[n]]))
      names_only <- if (is.null(it$names_only)) isTRUE(sheet_names_only) else isTRUE(it$names_only)
      if (no_default || names_only) n
      else paste0(n, " = ", fmt_default(fm[[n]]))
    }, "")
    more <- length(setdiff(nm, keep)) > 0 && !"..." %in% keep
    sig <- paste0(paste(parts, collapse = ", "), if (more) ", …")
  }
  # `note: ''` drops the description line (for self-explanatory constructors)
  title <- if (!is.null(it$note)) it$note else a$title[1]
  u <- ref_url(a$topic[1])

  # the Python twin
  py_typ <- "none"
  py_html <- ""
  if (length(py_all) && !isFALSE(it[["py"]])) {
    pyname <- if (is.character(it[["py"]])) it[["py"]] else f
    if (!pyname %in% py_all) {
      if (is.character(it[["py"]])) stop(where, ": `", pyname, "` is not in the Python `__all__`", call. = FALSE)
      assign(f, TRUE, envir = py_missing)
    } else {
      shown <- if (!is.null(it$sig)) {
        trimws(sub("\\s*=.*$", "", strsplit(it$sig, ",", fixed = TRUE)[[1]]))
      } else if (is.null(it$args)) names(fm) else unlist(it$args)
      shown <- setdiff(shown, c("...", "…", ""))
      pp <- py_defs[[pyname]]
      if (!is.null(it$py_args)) {
        bad <- if (is.null(pp)) character() else setdiff(setdiff(unlist(it$py_args), "..."), pp)
        if (length(bad)) stop(where, ": Python `", pyname, "` has no argument(s) ", paste(bad, collapse = ", "), call. = FALSE)
        txt <- sprintf("%s.%s(%s)", py_alias, pyname, paste(unlist(it$py_args), collapse = ", "))
        py_typ <- typ_str(txt)
        py_html <- sprintf("<div class=\"pyline\"><span class=\"py\">py</span><code>%s</code></div>", html_esc(txt))
      } else {
        bad <- if (is.null(pp)) character() else setdiff(shown, pp)
        if (length(bad)) {
          stop(where, ": Python `", pyname, "` lacks argument(s) ", paste(bad, collapse = ", "),
               " -- give `py_args:` (or `py: false`)", call. = FALSE)
        }
        if (pyname == f) {
          py_typ <- "true"
          py_html <- if (is.null(py_url)) " <span class=\"py\">py</span>" else sprintf(" <a class=\"py\" href=\"%s\">py</a>", py_url)
        } else {
          txt <- sprintf("%s.%s()", py_alias, pyname)
          py_typ <- typ_str(txt)
          py_html <- sprintf("<div class=\"pyline\"><span class=\"py\">py</span><code>%s</code></div>", html_esc(txt))
        }
      }
    }
  }
  inline <- py_typ == "true"
  list(typ = sprintf("#fnsig(%s, %s, %s, %s, py: %s, pyurl: %s)", typ_str(f), typ_str(sig), typ_str(u),
                     if (nzchar(title)) md_typ(title) else "none", py_typ,
                     if (is.null(py_url)) "none" else typ_str(py_url)),
       html = sprintf("<div class=\"fn\"><a href=\"%s\"><code class=\"fname\">%s</code></a><code class=\"fargs\">(%s)</code>%s%s<div class=\"fdesc\">%s</div></div>",
                      u, html_esc(f), html_esc(sig), if (inline) py_html else "",
                      if (!inline) py_html else "", md_html(title)))
}

item_code <- function(it, where) {
  code <- sub("\n+$", "", it$code)
  lang <- if (is.null(it$lang)) "r" else it$lang   # `lang: text` for non-R blocks
  val <- NULL
  if (lang == "r") {
    if (isFALSE(it$eval)) parse_only(code, where) else val <- run_code(code, where)
  }
  # `output: <n>` prints the snippet's last value under it, n lines at most,
  # `output_width` characters wide (tibbles fit their columns to it).
  out <- NULL
  if (!is.null(it$output)) {
    if (isFALSE(it$eval)) stop(where, ": `output` needs an evaluated snippet", call. = FALSE)
    old <- options(width = if (is.null(it$output_width)) 52L else as.integer(it$output_width),
                   pillar.advice = FALSE, pillar.min_title_chars = 4)
    on.exit(options(old), add = TRUE)
    out <- utils::capture.output(print(val))
    out <- out[!grepl("^# ℹ|^# Use `print", out)]   # tibble footers
    n <- as.integer(it$output)
    if (length(out) > n) out <- c(out[seq_len(n)], "…")
    out <- paste(out, collapse = "\n")
  }
  note <- if (is.null(it$note)) "none" else md_typ(it$note)
  # the note goes under the output when there is one
  typ <- if (is.null(out)) {
    sprintf("#codeblk(%s, lang: %s, note: %s)", typ_str(code), typ_str(lang), note)
  } else {
    paste0(sprintf("#codeblk(%s, lang: %s)", typ_str(code), typ_str(lang)), "\n",
           sprintf("#outblk(%s)", typ_str(out)),
           if (!is.null(it$note)) paste0("\n#block(above: 0.1em, below: 0.5em, comment(", note, "))") else "")
  }
  list(typ = typ,
       html = paste0("<pre><code class=\"r\">", html_esc(code), "</code></pre>",
                     if (!is.null(out)) paste0("<pre class=\"out\">", html_esc(out), "</pre>") else "",
                     if (!is.null(it$note)) paste0("<div class=\"cnote\">", md_html(it$note), "</div>") else ""))
}

fig_count <- 0L
item_figure <- function(it, where) {
  fig_count <<- fig_count + 1L
  base <- if (is.null(it$id)) sprintf("%s-%02d", current_sheet, fig_count) else it$id
  png <- file.path(build_dir, "fig", paste0(base, ".png"))
  w <- if (is.null(it$w)) 7 else it$w
  h <- if (is.null(it$h)) 4.5 else it$h
  # `across: <n>`: the n drawings of the code side by side, each on a canvas of
  # `w` by `h`
  n <- if (is.null(it$across)) 1L else as.integer(it$across)
  pages <- if (n > 1) file.path(build_dir, "fig", sprintf("%s-%d.png", base, seq_len(n))) else png
  unlink(pages)
  ragg::agg_png(if (n > 1) file.path(build_dir, "fig", paste0(base, "-%d.png")) else png, width = w, height = h, units = "in", res = 300, background = "white")
  tryCatch({
    val <- run_code(it$figure, where)
    if (inherits(val, "ggplot")) print(val)   # autoplot() returns, it does not draw
  }, finally = grDevices::dev.off())
  if (!all(file.exists(pages))) stop(where, ": `across: ", n, "` needs ", n, " drawings", call. = FALSE)
  raw <- magick::image_append(magick::image_read(pages))
  if (n > 1) unlink(pages)
  img <- magick::image_trim(raw, fuzz = 2)
  # draw() reports its own errors and returns, leaving a blank device: a
  # figure that trims to almost nothing failed.
  if (min(magick::image_info(img)$width, magick::image_info(img)$height) < 60) {
    stop(where, ": figure `", it$figure, "` came out empty", call. = FALSE)
  }
  # `trim: false` keeps the whole canvas, so that figures of one size placed
  # in a row stay at one scale and in line; `trim: height` cuts the empty rows
  # only, so that figures of one `w` keep one scale whatever is under the box
  img <- if (isFALSE(it$trim)) raw else if (identical(it$trim, "height")) {
    ink <- which(rowSums(as.integer(magick::image_data(raw, "gray"))[, , 1] < 250) > 0)
    rows <- c(max(min(ink) - 24L, 1L), min(max(ink) + 24L, magick::image_info(raw)$height))
    magick::image_crop(raw, sprintf("%dx%d+0+%d", magick::image_info(raw)$width, diff(rows) + 1L, rows[1] - 1L))
  } else magick::image_border(img, "white", "24x24")
  magick::image_write(img, png)
  width <- if (is.null(it$width)) "100%" else it$width
  b64 <- base64enc::base64encode(png)
  cap <- if (is.null(it$caption)) "none" else md_typ(it$caption)
  height <- if (is.null(it$height)) "auto" else it$height
  # The figure's last call is printed under it when it takes arguments beyond
  # the object (`draw(PP, vintage = "2035")`); a bare `draw(PP)` is not.
  # `show_call: false` turns it off, `show_call: true` prints a bare call too.
  exprs <- parse(text = it$figure, keep.source = FALSE)
  last <- exprs[[length(exprs)]]
  call_txt <- if (!isFALSE(it$show_call) && !isTRUE(it$show_code) && is.call(last) &&
                    (length(last) > 2 || isTRUE(it$show_call))) {
    paste(deparse(last, width.cutoff = 500L), collapse = "")
  }
  res <- list(typ = sprintf("#fig(%s, width: %s, height: %s, call: %s, caption: %s)",
                            typ_str(paste0("fig/", base, ".png")), width, height,
                            if (is.null(call_txt)) "none" else typ_str(call_txt), cap),
              html = paste0("<figure><img alt=\"", attr_esc(if (is.null(it$alt)) it$figure else it$alt),
                            "\" src=\"data:image/png;base64,", b64, "\">",
                            if (!is.null(call_txt)) paste0("<pre class=\"call\"><code class=\"r\">",
                                                           html_esc(call_txt), "</code></pre>") else "",
                            if (!is.null(it$caption)) paste0("<figcaption>", md_html(it$caption), "</figcaption>") else "",
                            "</figure>"))
  # `show_code: true` prints the figure's code under it (already evaluated).
  if (isTRUE(it$show_code)) {
    code <- sub("\n+$", "", it$figure)
    # the closing `draw()` is dropped unless `show_draw: true`
    if (!isTRUE(it$show_draw)) code <- sub("\n\\s*draw\\([^\n]*\\)\\s*$", "", code)
    note <- if (is.null(it$note)) "none" else md_typ(it$note)
    # `lead:` text between the figure and its code
    if (!is.null(it$lead)) {
      res$typ <- paste0(res$typ, "\n#para(", md_typ(it$lead), ")")
      res$html <- paste0(res$html, "<p>", md_html(it$lead), "</p>")
    }
    res$typ <- paste0(res$typ, "\n", sprintf("#codeblk(%s, note: %s)", typ_str(code), note))
    code_html <- paste0("<pre><code class=\"r\">", html_esc(code), "</code></pre>",
                        if (!is.null(it$note)) paste0("<div class=\"cnote\">", md_html(it$note), "</div>") else "")
    # `beside: <share>`: the code, under the caption, on the right of the
    # figure, which takes this share of the width
    if (!is.null(it$beside)) {
      cap_t <- if (is.null(it$caption)) "" else sprintf("#para(%s)\n", md_typ(it$caption))
      cap_h <- if (is.null(it$caption)) "" else paste0("<p>", md_html(it$caption), "</p>")
      res$typ <- sprintf("#grid(columns: (%sfr, %sfr), column-gutter: 3pt, [#fig(%s, width: 100%%, height: %s, call: none, caption: none)], [%s#codeblk(%s, note: %s)])",
                         it$beside, 1 - it$beside, typ_str(paste0("fig/", base, ".png")), height,
                         cap_t, typ_str(code), note)
      res$html <- sprintf("<div style=\"display:grid;grid-template-columns:minmax(0,%sfr) minmax(0,%sfr);gap:4px\"><figure><img alt=\"%s\" src=\"data:image/png;base64,%s\"></figure><div>%s%s</div></div>",
                          it$beside, 1 - it$beside, attr_esc(if (is.null(it$alt)) it$figure else it$alt),
                          b64, cap_h, code_html)
    } else {
      # one cell of a gallery
      res$html <- paste0("<div class=\"figcode\">", res$html, code_html, "</div>")
    }
  }
  res
}

# A figure kept as a file: `image:` is a path under cheatsheets/ (SVG or PNG).
item_image <- function(it, where) {
  src <- file.path(cs_dir, it$image)
  if (!file.exists(src)) stop(where, ": no file `", it$image, "`", call. = FALSE)
  ext <- tolower(tools::file_ext(src))
  mime <- switch(ext, svg = "image/svg+xml", png = "image/png",
                 stop(where, ": `image` must be an .svg or .png file", call. = FALSE))
  file.copy(src, file.path(build_dir, "fig", basename(src)), overwrite = TRUE)
  width <- if (is.null(it$width)) "100%" else it$width
  height <- if (is.null(it$height)) "auto" else it$height
  cap <- if (is.null(it$caption)) "none" else md_typ(it$caption)
  list(typ = sprintf("#fig(%s, width: %s, height: %s, call: none, caption: %s)",
                     typ_str(paste0("fig/", basename(src))), width, height, cap),
       html = paste0("<figure><img alt=\"", attr_esc(if (is.null(it$alt)) it$image else it$alt),
                     "\" src=\"data:", mime, ";base64,", base64enc::base64encode(src), "\">",
                     if (!is.null(it$caption)) paste0("<figcaption>", md_html(it$caption), "</figcaption>") else "",
                     "</figure>"))
}

# `covers: [class@slot, ...]`: slots a table or text on the sheet explains,
# checked to exist and counted for `full_class`; draws nothing.
item_covers <- function(it, where) {
  for (cs in unlist(it$covers)) {
    p <- strsplit(cs, "@", fixed = TRUE)[[1]]
    if (length(p) != 2 || !any(classes_doc$class == p[1] & classes_doc$slotname == p[2])) {
      stop(where, ": `covers` names no slot `", cs, "`", call. = FALSE)
    }
    assign(cs, TRUE, envir = covered_slots)
  }
  list(typ = "", html = "")
}

# The classes carrying a slot, from the class catalogue: `has_slot: cluster`.
item_has_slot <- function(it, where) {
  cls <- unique(classes_doc$class[classes_doc$slotname == it$has_slot])
  cls <- setdiff(cls, c("summand", "config", "settings", "modInp", "modOut"))
  if (!length(cls)) stop(where, ": no class has a `", it$has_slot, "` slot")
  txt <- paste0(if (is.null(it$label)) paste0("`@", it$has_slot, "` on: ") else it$label,
                paste0("`", cls, "`", collapse = ", "))
  list(typ = paste0("#para(", md_typ(txt), ")"), html = paste0("<p>", md_html(txt), "</p>"))
}

# A grid of figures: `gallery:` is a list of figure items, `ncol` columns.
item_gallery <- function(it, where) {
  figs <- lapply(seq_along(it$gallery), function(i) {
    f <- it$gallery[[i]]
    if (is.null(f$w)) f$w <- it$w
    if (is.null(f$h)) f$h <- it$h
    if (is.null(f$height)) f$height <- it$height
    if (is.null(f$trim)) f$trim <- it$trim
    if (is.null(f$show_call)) f$show_call <- it$show_call
    item_figure(f, paste0(where, " gallery #", i))
  })
  ncol <- if (is.null(it$ncol)) 2L else as.integer(it$ncol)
  # `equal_scale: true` makes the columns as wide as their figures (`w`), so
  # that one row of canvases of one height is printed at one scale
  w <- vapply(it$gallery, function(f) {
    as.numeric(if (!is.null(f$w)) f$w else if (!is.null(it$w)) it$w else 7)
  }, numeric(1))
  # `widths:` sets the proportions of the columns directly
  if (!is.null(it$widths)) w <- unlist(it$widths)
  equal <- (isTRUE(it$equal_scale) || !is.null(it$widths)) && length(w) == ncol
  cols <- if (equal) paste0("(", paste0(w, "fr", collapse = ", "), ")") else ncol
  grid_css <- if (equal) {
    paste0(";--gt:", paste0("minmax(0,", w, "fr)", collapse = " "))
  } else ""
  list(typ = sprintf("#grid(columns: %s, column-gutter: 3pt, row-gutter: 2pt, %s)", cols,
                     paste0("[", vapply(figs, `[[`, "", "typ"), "]", collapse = ", ")),
       html = sprintf("<div class=\"gallery\" style=\"--gc:%d%s\">%s</div>", ncol, grid_css,
                      paste(vapply(figs, `[[`, "", "html"), collapse = "")))
}

item_table <- function(it, where) {
  rows <- it$table
  ncol <- length(rows[[1]])
  cells_t <- unlist(lapply(rows, function(r) vapply(r, md_typ, "")))
  cells_h <- vapply(rows, function(r) paste0("<tr>", paste0("<td>", vapply(r, md_html, ""), "</td>", collapse = ""), "</tr>"), "")
  cols <- if (is.null(it$columns)) paste0("(auto, ", paste(rep("1fr", ncol - 1), collapse = ", "), ")") else it$columns
  # `small: true` sets the table in the size of the comments
  typ <- sprintf("kvtable(columns: %s, %s)", cols, paste(cells_t, collapse = ", "))
  list(typ = if (isTRUE(it$small)) paste0("#comment(", typ, ")") else paste0("#", typ),
       html = paste0("<table class=\"kv\"", if (isTRUE(it$small)) " style=\"font-size:12px\"", ">",
                     paste(cells_h, collapse = ""), "</table>"))
}

# A slot of a class, with its columns read from the class catalogue and the
# defaults/units from the column-parameter table. Every non-key column needs a
# gloss in the spec (`cols:`), and a gloss for a column the class does not
# have is an error: the sheet cannot drift from the class definition.
# Bound triplets (x.lo / x.up / x.fx) share one row and one gloss, keyed `x`.
key_cols <- c(vintage = "v", cluster = "c", region = "r", year = "y", timeslice = "t")
unit_short <- function(u) {
  if (is.null(u) || !length(u) || is.na(u) || !nzchar(u)) return("")
  u <- gsub("\\{capacity\\}", "cap", u)
  u <- gsub("\\{activity\\}", "act", u)
  u <- gsub("\\{currency\\}", "cur", u)
  u <- gsub("\\{group\\}", "grp", u)
  u <- gsub("\\{([a-z]+)\\}", "\\1", u)
  sub("^fraction$", "frac", u)
}
fmt_def <- function(v) {
  if (is.null(v) || !length(v) || is.na(v)) return("–")
  if (is.infinite(v)) return(if (v > 0) "∞" else "-∞")
  format(v, trim = TRUE)
}
first_sentence <- function(x) sub("^(.*?[.;])\\s.*$", "\\1", gsub("\\s+", " ", x), perl = TRUE)
covered_slots <- new.env()
item_slot <- function(it, where) {
  cls <- if (is.null(it$class)) current_class else it$class
  s <- it$slot
  cd <- classes_doc[classes_doc$class == cls & classes_doc$slotname == s, ]
  if (!nrow(cd)) stop(where, ": class `", cls, "` has no slot `", s, "`")
  assign(paste0(cls, "@", s), TRUE, envir = covered_slots)
  type <- cd$type[1]
  cols <- as.character(na.omit(cd$col.name))
  cp <- col_param[col_param$class == cls & col_param$slot == s, ]
  gl <- it$cols
  if (is.null(gl)) gl <- list()
  rows <- list()
  keys <- character()
  top_def <- top_unit <- ""
  if (length(cols)) {
    # A slot's own label column (`vintage` in @vintage) is a value, not a key.
    key_here <- setdiff(intersect(names(key_cols), cols), s)
    keys <- unname(key_cols[key_here])
    vals <- setdiff(cols, key_here)
    stem <- ifelse(grepl("\\.(lo|up|fx)$", vals), sub("\\.(lo|up|fx)$", "", vals), vals)
    for (st in unique(stem)) {
      members <- vals[stem == st]
      # a plain value plus its bounds (duration, duration.lo, ...) reads
      # `duration[.lo/up/fx]`; bounds alone read `af.lo/up/fx`
      sfx <- ifelse(members == st, "", sub("^.*\\.", "", members))
      members <- members[order(match(sfx, c("", "lo", "up", "fx")))]
      sfx <- ifelse(members == st, "", sub("^.*\\.", "", members))
      bounds <- paste(sfx[nzchar(sfx)], collapse = "/")
      label <- if (length(members) == 1) {
        members
      } else if (any(!nzchar(sfx))) {
        paste0(st, "[.", bounds, "]")
      } else {
        paste0(st, ".", bounds)
      }
      g <- gl[[st]]
      if (is.null(g) && isTRUE(it$only)) next
      if (is.null(g)) {
        if (!isTRUE(it$auto_gloss)) {
          stop(where, ": no gloss for `", cls, "@", s, "$", st, "` -- add it under `cols:`", call. = FALSE)
        }
        g <- first_sentence(cd$col.description[match(members[1], cd$col.name)])
      }
      in_cp <- members %in% cp$column
      def <- if (any(in_cp)) {
        paste(vapply(members, function(m) fmt_def(cp$defVal[match(m, cp$column)]), ""), collapse = "/")
      } else ""
      un <- unit_short(cp$unit[match(members[1], cp$column)])
      rows[[length(rows) + 1]] <- list(label = label, gloss = g, def = def, unit = un, stem = st)
    }
    stale <- setdiff(names(gl), unique(stem))
    if (length(stale)) {
      stop(where, ": `", cls, "@", s, "` has no column(s) ", paste(stale, collapse = ", "), call. = FALSE)
    }
    # Optional sub-groups of columns, each under a header row; columns in no
    # group come first. Every grouped name must be a column of the slot.
    if (!is.null(it$col_groups)) {
      stems <- vapply(rows, `[[`, "", "stem")
      grouped <- unlist(lapply(it$col_groups, function(g) unlist(g$cols)))
      bad <- setdiff(grouped, stems)
      if (length(bad)) stop(where, ": col_groups name no column(s) ", paste(bad, collapse = ", "), call. = FALSE)
      out <- rows[!stems %in% grouped]
      for (g in it$col_groups) {
        out[[length(out) + 1]] <- list(header = g$title, note = g$note)
        out <- c(out, rows[match(unlist(g$cols), stems)])
      }
      rows <- out
    }
  } else {
    one <- cp[is.na(cp$column), ]
    if (nrow(one)) {
      top_def <- fmt_def(one$defVal[1])
      top_unit <- unit_short(one$unit[1])
    }
  }
  short <- it$short
  if (is.null(short)) {
    if (!isTRUE(it$auto_gloss)) stop(where, ": `", cls, "@", s, "` needs `short:`", call. = FALSE)
    short <- first_sentence(cd$description[1])
  }
  type_short <- c(data.frame = "df", character = "chr", numeric = "num", logical = "lgl", list = "list")
  ty <- if (type %in% names(type_short)) type_short[[type]] else type
  header_text <- function(r) paste0("**", r$header, "**", if (!is.null(r$note)) paste0(" — ", r$note) else "")
  rt <- vapply(rows, function(r) {
    if (!is.null(r$header)) return(sprintf("(%s,)", md_typ(header_text(r))))
    sprintf("(%s, %s, %s, %s)", typ_str(r$label), md_typ(r$gloss), typ_str(r$def), typ_str(r$unit))
  }, "")
  typ <- sprintf("#slot(%s, %s, %s, keys: %s, def: %s, unit: %s, rows: (%s))",
                 typ_str(s), typ_str(ty), md_typ(short),
                 typ_str(paste(keys, collapse = "")), typ_str(top_def), typ_str(top_unit),
                 if (length(rt)) paste0(paste(rt, collapse = ", "), ",") else "")
  rh <- vapply(rows, function(r) {
    if (!is.null(r$header)) return(sprintf("<tr class=\"sub\"><td colspan=\"4\">%s</td></tr>", md_html(header_text(r))))
    sprintf("<tr><td><code>%s</code></td><td>%s</td><td class=\"def\">%s</td><td class=\"unit\">%s</td></tr>",
            html_esc(r$label), md_html(r$gloss), html_esc(r$def), html_esc(r$unit))
  }, "")
  html <- sprintf("<div class=\"slot\"><div class=\"shead\"><code class=\"sname\">%s</code> <span class=\"stype\">%s</span>%s%s <span class=\"sdesc\">%s</span></div>%s</div>",
                  html_esc(s), ty,
                  if (length(keys)) paste0(" <span class=\"keys\">", paste(keys, collapse = ""), "</span>") else "",
                  if (nzchar(top_def)) paste0(" <span class=\"def\">", html_esc(top_def), " ", html_esc(top_unit), "</span>") else "",
                  md_html(short),
                  if (length(rh)) paste0("<table class=\"cols\">", paste(rh, collapse = ""), "</table>") else "")
  list(typ = typ, html = html)
}

# Model variables matching a regular expression, from `model_structure`.
item_vars <- function(it, where) {
  mv <- model_vars[model_vars$type == "variable" & grepl(it$vars, model_vars$name), ]
  if (!is.null(it$drop)) mv <- mv[!grepl(it$drop, mv$name), ]
  if (!nrow(mv)) stop(where, ": no model variable matches `", it$vars, "`")
  d <- sub("\\s*variable$", "", mv$description)
  if (!is.null(it$desc)) {
    over <- unlist(it$desc)
    hit <- mv$name %in% names(over)
    d[hit] <- over[mv$name[hit]]
  }
  dims <- strsplit(gsub("\\s", "", mv$dim), ",")
  abbr <- c(region = "r", year = "y", timeslice = "t", comm = "c", acomm = "c")
  dims <- vapply(dims, function(x) {
    x <- x[!x %in% c("tech", "stg", "trade", "imp", "expp", "sup", "dem")]
    if (!all(x %in% names(abbr))) return(paste(ifelse(x %in% names(abbr), abbr[x], x), collapse = ","))
    x <- abbr[x]
    paste(x, collapse = "")
  }, "")
  rt <- sprintf("(%s, %s, %s)", typ_str(mv$name), typ_str(d), typ_str(dims))
  list(typ = sprintf("#vartable((%s,))", paste(rt, collapse = ", ")),
       html = paste0("<table class=\"cols\">",
                     paste0("<tr><td><code>", mv$name, "</code></td><td>", html_esc(d),
                            "</td><td class=\"unit\">", dims, "</td></tr>", collapse = ""), "</table>"))
}

# Model parameters matching a regular expression, from `model_structure`,
# joined with the column-parameter catalogue: which slot column feeds each,
# its default and unit. `show:` picks the columns (default name, from, def,
# dims); `desc:` overrides descriptions. A sheet with `full_params: true`
# fails unless every value parameter (`p*`) is shown somewhere on it.
shown_params <- new.env()
item_params <- function(it, where) {
  mp <- model_vars[model_vars$type == "parameter" & grepl(it$params, model_vars$name), ]
  if (!is.null(it$drop)) mp <- mp[!grepl(it$drop, mp$name), ]
  if (!nrow(mp)) stop(where, ": no model parameter matches `", it$params, "`")
  for (n in mp$name) assign(n, TRUE, envir = shown_params)
  show <- if (is.null(it$show)) c("name", "from", "def", "dims") else unlist(it$show)
  bad <- setdiff(show, c("name", "from", "desc", "def", "unit", "dims"))
  if (length(bad)) stop(where, ": `show` has unknown column(s) ", paste(bad, collapse = ", "), call. = FALSE)
  cp <- if (is.null(col_param)) NULL else as.data.frame(col_param)
  # a bound column (af.lo) feeds pTechAf with bound "lo": the model calls it pTechAfLo
  cp$key <- ifelse(is.na(cp$bound) | cp$bound == "", cp$parameter,
                   paste0(cp$parameter, c(lo = "Lo", up = "Up", fx = "Fx")[cp$bound]))
  src <- vapply(mp$name, function(n) {
    r <- cp[!is.na(cp$key) & cp$key == n, , drop = FALSE]
    if (!nrow(r)) return("")
    paste(unique(paste0(r$slot, ifelse(is.na(r$column), "", paste0("$", r$column)))), collapse = ", ")
  }, "")
  def <- vapply(mp$name, function(n) {
    r <- cp[!is.na(cp$key) & cp$key == n, , drop = FALSE]
    if (!nrow(r)) "" else paste(unique(vapply(r$defVal, fmt_def, "")), collapse = "/")
  }, "")
  unit <- vapply(mp$name, function(n) {
    r <- cp[!is.na(cp$key) & cp$key == n, , drop = FALSE]
    if (!nrow(r)) "" else unit_short(r$unit[1])
  }, "")
  d <- mp$description
  if (!is.null(it$desc)) {
    over <- unlist(it$desc)
    stale <- setdiff(names(over), mp$name)
    if (length(stale)) stop(where, ": `desc` names no matched parameter ", paste(stale, collapse = ", "), call. = FALSE)
    d[match(names(over), mp$name)] <- over
  }
  abbr <- c(region = "r", year = "y", timeslice = "t", comm = "c", acomm = "c", group = "g",
            vintage = "v", cluster = "k", src = "s", dst = "d")
  dims <- vapply(strsplit(gsub("\\s", "", mp$dim), ","), function(x) {
    x <- x[!x %in% c("tech", "stg", "trade", "imp", "expp", "sup", "dem", "weather")]
    # known dimensions as letters run together; with an unknown one, comma-separated
    if (all(x %in% names(abbr))) paste(abbr[x], collapse = "") else
      paste(ifelse(x %in% names(abbr), abbr[x], x), collapse = ",")
  }, "")
  cells <- list(name = mp$name, from = src, desc = d, def = def, unit = unit, dims = dims)
  code_cols <- c("name", "from")
  rows_t <- vapply(seq_len(nrow(mp)), function(i) paste(vapply(show, function(s) {
    v <- cells[[s]][i]
    if (s %in% code_cols && nzchar(v)) sprintf("raw(%s)", typ_str(v)) else sprintf("[#%s]", typ_str(v))
  }, ""), collapse = ", "), "")
  cols <- if (is.null(it$columns)) {
    paste0("(", paste(vapply(show, function(s) if (s %in% c("desc", "from")) "1fr" else "auto", ""), collapse = ", "), ")")
  } else it$columns
  head_t <- paste(sprintf("[*%s*]", show), collapse = ", ")
  list(typ = sprintf("#kvtable(columns: %s, %s, %s)", cols, head_t, paste(rows_t, collapse = ", ")),
       html = paste0("<table class=\"cols\"><tr>", paste0("<th>", show, "</th>", collapse = ""), "</tr>",
                     paste0("<tr>", vapply(seq_len(nrow(mp)), function(i) paste0(vapply(show, function(s) {
                       v <- html_esc(cells[[s]][i])
                       if (s %in% code_cols && nzchar(v)) paste0("<td><code>", v, "</code></td>") else paste0("<td>", v, "</td>")
                     }, ""), collapse = ""), ""), "</tr>", collapse = ""), "</table>"))
}

# ------------------------------------------------------------- equations --
# A sheet with `model: <expression>` (evaluated after the setup; a multimod
# model) can show the model's equations. `equations: <regex>` is a catalogue
# table of the matching ones: `show:` picks the columns (default name, desc;
# also vars, the variables an equation ties); `drop:` and `desc:` as for
# `params:`. `equation: <name>` typesets one, its conditions dropped;
# `maps: where` lists them under the equation as placeholders, `maps: inline`
# leaves them in place. A sheet with `full_equations: true` fails unless every
# equation of the model is in a catalogue table on it.
sheet_model <- NULL
sheet_math <- FALSE
shown_eqs <- new.env()
need_model <- function(where) {
  if (is.null(sheet_model)) stop(where, ": the sheet has no `model:`", call. = FALSE)
  if (!is.function(get0("equation_latex", envir = asNamespace("multimod"), inherits = FALSE))) {
    stop(where, ": this multimod has no equation_latex(); a newer one is needed", call. = FALSE)
  }
}
eq_variables <- function(eq) {
  out <- character()
  walk <- function(x) {
    if (inherits(x, "mm_variable")) out <<- c(out, x$name)
    if (is.list(x) && !is.data.frame(x)) for (e in x) walk(e)
  }
  walk(eq$lhs)
  walk(eq$rhs)
  unique(out)
}
item_equations <- function(it, where) {
  need_model(where)
  nm <- names(sheet_model$equations)
  nm <- nm[grepl(it$equations, nm)]
  if (!is.null(it$drop)) nm <- nm[!grepl(it$drop, nm)]
  if (!length(nm)) stop(where, ": no equation matches `", it$equations, "`", call. = FALSE)
  for (n in nm) assign(n, TRUE, envir = shown_eqs)
  show <- if (is.null(it$show)) c("name", "desc") else unlist(it$show)
  bad <- setdiff(show, c("name", "desc", "vars"))
  if (length(bad)) stop(where, ": `show` has unknown column(s) ", paste(bad, collapse = ", "), call. = FALSE)
  d <- vapply(nm, function(n) {
    x <- sheet_model$equations[[n]]$desc
    if (is.null(x) || !length(x) || is.na(x)) "" else as.character(x)[1]
  }, "")
  if (!is.null(it$desc)) {
    over <- unlist(it$desc)
    stale <- setdiff(names(over), nm)
    if (length(stale)) stop(where, ": `desc` names no matched equation ", paste(stale, collapse = ", "), call. = FALSE)
    d[match(names(over), nm)] <- over
  }
  if (any(!nzchar(d))) stop(where, ": no description for ", paste(nm[!nzchar(d)], collapse = ", "),
                            "; give one under `desc:`", call. = FALSE)
  vars <- lapply(nm, function(n) eq_variables(sheet_model$equations[[n]]))
  # Bounds come in families (`eqTechAfLo`, `eqTechAfUp`): one row each, named
  # `eqTechAfLo/Up`, unless `pairs: false`. The row takes the first member's
  # description without its "lower"/"upper", or that member's `desc:`.
  stem <- sub("(Lo|Up|Fx)$", "", nm)
  suf <- substring(nm, nchar(stem) + 1L)
  fam <- ifelse(nzchar(suf), stem, "")
  paired <- !isFALSE(it$pairs) & nzchar(fam) & fam %in% fam[duplicated(fam)]
  key <- ifelse(paired, paste0(stem, "\r"), nm)
  first <- !duplicated(key)
  own <- if (is.null(it$desc)) character() else names(unlist(it$desc))
  rows <- lapply(which(first), function(i) {
    m <- which(key == key[i])
    if (length(m) == 1L) return(list(name = nm[i], desc = d[[i]], vars = vars[[i]]))
    dd <- if (nm[i] %in% own) d[[i]] else {
      x <- gsub("\\s+", " ", trimws(gsub("(?i)\\b(lower|upper)\\b", "", d[[i]], perl = TRUE)))
      x <- sub("\\b(bound|constraint)$", "\\1s", x)
      paste0(toupper(substring(x, 1, 1)), substring(x, 2))
    }
    list(name = paste0(stem[i], paste(suf[m], collapse = "/")), desc = dd, vars = unique(unlist(vars[m])))
  })
  nm <- vapply(rows, `[[`, "", "name")
  # `strip:` a regular expression removed from the descriptions (the word the
  # panel title already says)
  if (!is.null(it$strip)) {
    rows <- lapply(rows, function(r) {
      x <- trimws(sub(it$strip, "", r$desc))
      r$desc <- paste0(toupper(substring(x, 1, 1)), substring(x, 2))
      r
    })
  }
  cells <- list(name = nm, desc = vapply(rows, `[[`, "", "desc"),
                vars = vapply(rows, function(r) paste(r$vars, collapse = " "), ""))
  code_cols <- c("name", "vars")
  rows_t <- vapply(seq_along(nm), function(i) paste(vapply(show, function(s) {
    v <- cells[[s]][i]
    if (s %in% code_cols && nzchar(v)) sprintf("raw(%s)", typ_str(v)) else sprintf("[#%s]", typ_str(v))
  }, ""), collapse = ", "), "")
  cols <- if (is.null(it$columns)) {
    paste0("(", paste(vapply(show, function(s) if (s == "name") "auto" else "1fr", ""), collapse = ", "), ")")
  } else it$columns
  list(typ = sprintf("#kvtable(columns: %s, %s)", cols, paste(rows_t, collapse = ", ")),
       html = paste0("<table class=\"cols\">",
                     paste0("<tr>", vapply(seq_along(nm), function(i) paste0(vapply(show, function(s) {
                       v <- html_esc(cells[[s]][i])
                       if (s %in% code_cols && nzchar(v)) paste0("<td><code>", v, "</code></td>") else paste0("<td>", v, "</td>")
                     }, ""), collapse = ""), ""), "</tr>", collapse = ""), "</table>"))
}
item_equation <- function(it, where) {
  need_model(where)
  eq <- sheet_model$equations[[it$equation]]
  if (is.null(eq)) stop(where, ": the model has no equation `", it$equation, "`", call. = FALSE)
  maps <- if (is.null(it$maps)) "drop" else it$maps
  if (!maps %in% c("drop", "where", "inline")) stop(where, ": `maps` is drop, where or inline", call. = FALSE)
  p <- multimod::equation_latex(eq, model = sheet_model, maps = maps,
                                max_len = if (is.null(it$max_len)) 90 else it$max_len)
  sheet_math <<- TRUE
  # Names are words, not products of letters: set them as text (variables
  # bold, parameters sans, maps mono) so they keep their letter spacing.
  as_words <- function(x) {
    x <- gsub("\\\\bm\\{\\\\mathit\\{([^{}]*)\\}\\}", "\\\\textbf{\\1}", x)
    x <- gsub("\\\\mathsf\\{([^{}]*)\\}", "\\\\textsf{\\1}", x)
    gsub("\\\\mathit\\{([^{}]*)\\}", "\\\\texttt{\\1}", x)
  }
  p$body <- as_words(p$body)
  p$where[] <- as_words(p$where)
  desc <- if (!is.null(it$note)) it$note else p$desc
  # "for h, r, y in mTechSpan": the indices the equation runs over and the map
  # that says where it exists
  idx <- gsub("\\\\[a-zA-Z]+\\{([^{}]*)\\}", "\\1", p$index)
  dom <- if (inherits(eq$domain, "mm_mapping")) eq$domain$name else ""
  over <- if (!nzchar(idx)) "" else paste0("for ", gsub(",", ", ", idx), if (nzchar(dom)) paste0(" in ", dom))
  body <- paste0("\\begin{aligned}\n", p$body, "\n\\end{aligned}")
  wh <- if (length(p$where)) paste0(names(p$where), " := ", p$where) else character()
  list(typ = sprintf("#eqn(%s, %s, %s, %s, where: (%s))", typ_str(it$equation), md_typ(desc), typ_str(over),
                     typ_str(body), if (length(wh)) paste0(vapply(wh, typ_str, ""), ",", collapse = " ") else ""),
       html = paste0("<div class=\"eqn\"><div class=\"eqh\"><code>", it$equation, "</code> <em>", md_html(desc),
                     "</em>", if (nzchar(over)) paste0(" <span class=\"eqd\">", html_esc(over), "</span>") else "",
                     "</div><div class=\"eqb\">\\[", html_esc(body), "\\]</div>",
                     if (length(wh)) paste0("<div class=\"eqw\">where ",
                                            paste0("\\(", html_esc(wh), "\\)", collapse = "<br>"), "</div>") else "",
                     "</div>"))
}

resolve_item <- function(it, where) {
  kinds <- c("side", "text", "bullets", "fn", "code", "figure", "image", "gallery", "table", "slot", "vars", "params", "has_slot",
             "covers", "equations", "equation")
  kind <- intersect(kinds, names(it))
  if (length(kind) != 1) stop(where, ": an item needs exactly one of ", paste(kinds, collapse = "/"))
  switch(kind, side = item_side(it, where), text = item_text(it, where), bullets = item_bullets(it, where),
         fn = item_fn(it, where), code = item_code(it, where),
         figure = item_figure(it, where), image = item_image(it, where),
         gallery = item_gallery(it, where),
         table = item_table(it, where), has_slot = item_has_slot(it, where),
         covers = item_covers(it, where),
         slot = item_slot(it, where), vars = item_vars(it, where),
         params = item_params(it, where), equations = item_equations(it, where),
         equation = item_equation(it, where))
}

colour_typ <- function(x) if (is.null(x)) "none" else sprintf("rgb(%s)", typ_str(x))

resolve_panel <- function(p, where) {
  where <- paste0(where, " / ", p$title)
  items <- lapply(seq_along(p$items), function(i) resolve_item(p$items[[i]], paste0(where, " #", i)))
  body_t <- paste(vapply(items, `[[`, "", "typ"), collapse = "\n")
  body_h <- paste(vapply(items, `[[`, "", "html"), collapse = "\n")
  # `break: page` with `columns: n` starts the new page with n columns
  page_brk <- if (is.null(p$columns)) "#pagebreak()\n" else
    sprintf("#set page(columns: %d)\n", as.integer(p$columns))
  brk <- if (is.null(p$`break`)) "" else switch(p$`break`, column = "#colbreak()\n", page = page_brk,
                                                stop(where, ": break must be column or page"))
  list(typ = sprintf("%s#panel(title: %s, id: %s, colour: %s, breakable: %s)[\n%s\n]\n",
                     brk, md_typ(p$title), typ_str(p$title), colour_typ(p$colour),
                     tolower(isTRUE(p$breakable)), body_t),
       html = sprintf("<section class=\"panel\"%s><div class=\"ph\">%s</div>%s</section>",
                      if (is.null(p$colour)) "" else sprintf(" style=\"--pc:%s\"", p$colour),
                      md_html(p$title), body_h))
}

# ------------------------------------------------------- stack and see also --
# `stack.yml` (next to this file, the same in every repo) gives, for each
# package of the stack, the page its sheets start at.
# `see_also:` in a spec names other sheets of this package (by file name) or
# packages of the stack; an unknown name stops the build.
stack_cfg <- local({
  f <- file.path(cs_dir, "stack.yml")
  if (file.exists(f)) yaml::read_yaml(f) else list(sheets = list())
})
stack_url <- function(p) { u <- stack_cfg$sheets[[p]]; if (is.null(u)) "" else u }
see_also <- function(names) {
  lapply(unlist(names), function(n) {
    f <- file.path(cs_dir, paste0(n, ".yml"))
    if (file.exists(f) && n != "stack") {
      list(title = yaml::read_yaml(f)$title,
           url = paste0(sub("/$", "", pkg_url), "/articles/cheatsheet-", n, ".html"))
    } else if (n %in% names(stack_cfg$sheets)) {
      list(title = n, url = stack_url(n))
    } else stop(current_sheet, ": see_also names `", n, "`, neither a sheet here nor a package in stack.yml", call. = FALSE)
  })
}
see_also_typ <- function(see) {
  paste0("(", paste0("(", vapply(see, function(s) typ_str(s$title), ""), ", ",
                     vapply(see, function(s) typ_str(s$url), ""), "),", collapse = " "), ")")
}
foot_html <- function(see) {
  sa <- vapply(see, function(s) paste0("<a href=\"", s$url, "\">", html_esc(s$title), "</a>"), "")
  c("<footer class=\"cs-foot\">",
    if (length(sa)) paste0("<span class=\"cs-see\">See also: ", paste(sa, collapse = " &middot; "), "</span>"),
    "</footer>")
}

# ----------------------------------------------------------------- a sheet --
current_sheet <- NULL
current_class <- NULL
sheet_names_only <- FALSE

# `$` on a list partial-matches: `p$break` reads `breakable`, `it$w` reads
# `width` when `w` is absent. Every named list of a spec is given a class
# whose `$` matches exactly.
`$.cs_exact` <- function(x, name) x[[name, exact = TRUE]]
exact_lists <- function(x) {
  if (!is.list(x)) return(x)
  x <- lapply(x, exact_lists)
  if (!is.null(names(x))) class(x) <- "cs_exact"
  x
}

build_sheet <- function(spec_file) {
  spec <- exact_lists(yaml::read_yaml(spec_file))
  current_sheet <<- tools::file_path_sans_ext(basename(spec_file))
  current_class <<- spec$class
  sheet_names_only <<- isTRUE(spec$names_only)
  fig_count <<- 0L
  rm(list = ls(mentioned), envir = mentioned)
  rm(list = ls(covered_slots), envir = covered_slots)
  rm(list = ls(py_missing), envir = py_missing)
  rm(list = ls(shown_params), envir = shown_params)
  # `py_alias: ts` names the module on Python lines; the badge links to the
  # Python docs, a sibling of the R site (`.../r/` -> `.../python/`)
  py_alias <<- if (is.null(spec$py_alias)) pkg else spec$py_alias
  py_url <<- if (!length(py_all)) NULL else if (!is.null(spec$py_url)) spec$py_url else
    if (grepl("/r/?$", pkg_url)) sub("/r/?$", "/python/", pkg_url) else NULL
  message("== ", current_sheet)
  reset_eval(spec$setup, spec$fixture)
  where <- current_sheet
  rm(list = ls(shown_eqs), envir = shown_eqs)
  sheet_math <<- FALSE
  sheet_model <<- if (is.null(spec$model)) NULL else run_code(spec$model, paste0(where, " / model"))
  if (!is.null(spec$model) && is.null(sheet_model$equations)) {
    stop(where, ": `model:` gives no model with equations", call. = FALSE)
  }

  # Bands span the full page width (top of the page they open); panels flow
  # through the page columns.
  band_t <- band_h <- character()
  for (b in spec$bands) {
    # a cell is a panel, or a `stack:` of panels one under another
    cells <- lapply(b$panels, function(p) {
      if (is.null(p$stack)) return(resolve_panel(p, where))
      s <- lapply(p$stack, resolve_panel, where = where)
      list(typ = paste(vapply(s, `[[`, "", "typ"), collapse = "\n"),
           html = paste0("<div>", paste(vapply(s, `[[`, "", "html"), collapse = ""), "</div>"))
    })
    widths <- if (is.null(b$widths)) rep("1fr", length(cells)) else unlist(b$widths)
    band_t <- c(band_t, sprintf("#band((%s), %s)", paste(widths, collapse = ", "),
                                paste0("[", vapply(cells, `[[`, "", "typ"), "]", collapse = ", ")))
    band_h <- c(band_h, sprintf("<div class=\"band\" style=\"--bw:%s\">%s</div>",
                                paste(widths, collapse = " "),
                                paste(vapply(cells, `[[`, "", "html"), collapse = "")))
  }
  flow <- lapply(spec$panels, resolve_panel, where = where)

  file.copy(file.path(cs_dir, "template.typ"), build_dir, overwrite = TRUE)
  logo <- file.path(pkg_root, "man", "figures", "logo.png")
  has_logo <- file.exists(logo)
  if (has_logo) file.copy(logo, file.path(build_dir, "logo.png"), overwrite = TRUE)
  accent <- if (is.null(spec$accent)) "#2C3E50" else spec$accent
  ncol <- if (is.null(spec$columns)) 4L else as.integer(spec$columns)

  see <- see_also(spec$see_also)
  # Math needs a Typst package (fetched once, then cached): only sheets that
  # typeset an equation import it.
  if (sheet_math) file.copy(file.path(cs_dir, "template-math.typ"), build_dir, overwrite = TRUE)
  typ <- c(
    "#import \"template.typ\": *",
    if (sheet_math) "#import \"template-math.typ\": *",
    sprintf("#show: sheet.with(title: %s, subtitle: %s, pkg: %s, version: %s, dev: %s, url: %s, date: %s, accent: rgb(%s), logo: %s, ncol: %d, base: %spt, seealso: %s)",
            typ_str(spec$title), md_typ(spec$subtitle), typ_str(pkg), typ_str(pkg_version),
            if (pkg_dev) "true" else "false",
            typ_str(pkg_url), typ_str(format(Sys.Date())), typ_str(accent),
            if (has_logo) "\"logo.png\"" else "none", ncol,
            if (is.null(spec$base)) "6.8" else format(spec$base),
            see_also_typ(see)),
    band_t,
    # `panels_on_new_page: true`: the bands keep the first page
    if (isTRUE(spec$panels_on_new_page)) "#pagebreak()",
    vapply(flow, `[[`, "", "typ")
  )
  typ_file <- file.path(build_dir, paste0(current_sheet, ".typ"))
  writeLines(enc2utf8(typ), typ_file, useBytes = TRUE)

  pdf <- file.path(build_dir, pdf_name(current_sheet))
  unlink(pdf)
  res <- suppressWarnings(system2(quarto_bin(), c("typst", "compile", "--root", shQuote(build_dir),
                                  shQuote(typ_file), shQuote(pdf)), stdout = TRUE, stderr = TRUE))
  if (!file.exists(pdf) || !is.null(attr(res, "status"))) {
    stop(current_sheet, ": typst failed\n", paste(res, collapse = "\n"), call. = FALSE)
  }
  if (length(res)) message(paste(res, collapse = "\n"))
  pages <- pdftools::pdf_info(pdf)$pages
  max_pages <- if (is.null(spec$pages)) 2L else as.integer(spec$pages)
  # A panel that does not fit is laid out past the bottom margin and its end
  # marker is clamped to the last line of the page area: A4 landscape is
  # 595.28 pt tall, the margin 7 mm = 19.84 pt, the panel inset 3 pt. A panel
  # ending on that line is reported (a legitimate one leaves a gap).
  ends <- suppressWarnings(system2(quarto_bin(), c("typst", "query", "--root", shQuote(build_dir),
                                   shQuote(typ_file), shQuote("<pend>"), "--field", "value"),
                                   stdout = TRUE, stderr = TRUE))
  ends <- paste(ends, collapse = "")
  ends <- regmatches(ends, regexpr("\\[\\{.*\\}\\]", ends))
  if (!length(ends)) stop(current_sheet, ": typst query returned no panel markers", call. = FALSE)
  ends <- jsonlite::fromJSON(ends)
  overflow <- ends[ends$y > 595.28 - 19.84 - 3 - 0.3, , drop = FALSE]
  unlink(Sys.glob(file.path(build_dir, paste0(current_sheet, "-p*.png"))))
  png_pat <- file.path(build_dir, paste0(current_sheet, "-p{p}.png"))
  suppressWarnings(system2(quarto_bin(), c("typst", "compile", "--root", shQuote(build_dir), "--ppi", "110",
                          shQuote(typ_file), shQuote(png_pat)), stdout = TRUE, stderr = TRUE))

  # HTML: one body, wrapped either as a standalone page or as a fragment for a
  # pkgdown article (no logo or title: the site supplies them).
  css <- paste(readLines(file.path(cs_dir, "template.css"), warn = FALSE), collapse = "\n")
  logo_tag <- if (has_logo) sprintf("<img class=\"logo\" alt=\"%s logo\" src=\"data:image/png;base64,%s\">",
                                    pkg, base64enc::base64encode(logo)) else ""
  body <- function(standalone, pdf_href) {
    head <- if (standalone) {
      sprintf("<header>%s<div class=\"titles\"><h1>%s <span>- %s</span></h1><p>%s</p></div><div class=\"meta\"><a href=\"%s\">PDF</a> &middot; <span class=\"cs-ver\">%s</span> &middot; %s &middot; <a href=\"%s\">%s</a></div></header>",
              logo_tag, pkg, html_esc(spec$title), md_html(spec$subtitle), pdf_href,
              ver_label, format(Sys.Date()), pkg_url, sub("^https?://", "", pkg_url))
    } else {
      sprintf("<div class=\"cs-sub\"><p>%s</p><span><a class=\"cs-pdf\" href=\"%s\">PDF, A4, %s</a> &middot; <span class=\"cs-ver\">%s</span> &middot; %s</span></div>",
              md_html(spec$subtitle), pdf_href,
              if (pages == 1) "one page" else paste(pages, "pages"), ver_label, format(Sys.Date()))
    }
    c(sprintf("<div class=\"cs\" style=\"--accent:%s\">", accent), head,
      "<div class=\"cs-main\">", band_h, "<div class=\"flow\">", vapply(flow, `[[`, "", "html"),
      "</div>", foot_html(see), "</div></div>")
  }
  # Equations are LaTeX in the page, typeset in the browser.
  math_js <- if (sheet_math) c(
    "<script>window.MathJax = {tex: {macros: {bm: ['\\\\boldsymbol{#1}', 1]}}, chtml: {displayAlign: 'left'}};</script>",
    "<script async src=\"https://cdn.jsdelivr.net/npm/mathjax@3/es5/tex-chtml.js\"></script>")
  html <- c("<!doctype html>", "<html lang=\"en\"><head><meta charset=\"utf-8\">",
            "<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">",
            sprintf("<title>%s - %s</title>", pkg, html_esc(spec$title)), math_js,
            sprintf("<style>%s</style></head><body class=\"cs-page\">", css),
            body(TRUE, pdf_name(current_sheet)), "</body></html>")
  writeLines(enc2utf8(html), file.path(build_dir, paste0(current_sheet, ".html")), useBytes = TRUE)
  # pkgdown's article column is narrow and carries a TOC sidebar; on a page
  # holding a sheet, widen the column and drop the sidebar.
  page_css <- paste(
    ".template-article:has(.cs) { max-width: 1680px; }",
    ".template-article:has(.cs) > .row > main { flex: 0 0 100%; max-width: 100%; }",
    ".template-article:has(.cs) > .row > aside { display: none; }",
    sep = "\n")
  fragment <- c(math_js, sprintf("<style>%s\n%s</style>", css, page_css),
                body(FALSE, paste0("../cheatsheets/", pdf_name(current_sheet))))
  writeLines(enc2utf8(fragment), file.path(build_dir, paste0(current_sheet, "-fragment.html")), useBytes = TRUE)

  # coverage
  funs <- sort(ls(mentioned))
  cov <- c(sprintf("%s: %d page(s) of %d allowed, %d exported functions on the sheet",
                   current_sheet, pages, max_pages, length(funs)),
           paste0("  ", paste(funs, collapse = " ")))
  # `full_class: true` = every slot of `class`; a list names several classes.
  full <- if (isTRUE(spec$full_class)) current_class else
    if (is.character(unlist(spec$full_class))) unlist(spec$full_class) else character()
  miss <- character()
  for (fc in full) {
    all_slots <- unique(classes_doc$slotname[classes_doc$class == fc])
    m <- setdiff(paste0(fc, "@", all_slots), ls(covered_slots))
    miss <- c(miss, m)
    cov <- c(cov, sprintf("  %s slots covered: %d of %d%s", fc,
                          length(all_slots) - length(m), length(all_slots),
                          if (length(m)) paste0("; missing: ", paste(sub("^.*@", "", m), collapse = ", ")) else ""))
  }
  if (isTRUE(spec$full_params)) {
    all_p <- model_vars$name[model_vars$type == "parameter" & grepl("^p", model_vars$name)]
    mp <- setdiff(all_p, ls(shown_params))
    cov <- c(cov, sprintf("  parameters shown: %d of %d%s", length(all_p) - length(mp), length(all_p),
                          if (length(mp)) paste0("; missing: ", paste(mp, collapse = ", ")) else ""))
    miss <- c(miss, mp)
  }
  if (isTRUE(spec$full_equations)) {
    all_e <- names(sheet_model$equations)
    me <- setdiff(all_e, ls(shown_eqs))
    cov <- c(cov, sprintf("  equations shown: %d of %d%s", length(all_e) - length(me), length(all_e),
                          if (length(me)) paste0("; missing: ", paste(me, collapse = ", ")) else ""))
    miss <- c(miss, me)
  }
  if (length(py_all)) {
    nopy <- sort(ls(py_missing))
    cov <- c(cov, sprintf("  Python twin: %d function line(s) without one%s", length(nopy),
                          if (length(nopy)) paste0(": ", paste(nopy, collapse = " ")) else ""))
  }
  writeLines(cov, file.path(build_dir, paste0(current_sheet, "-coverage.txt")))
  message(paste(cov, collapse = "\n"))
  if (pages > max_pages) stop(current_sheet, ": ", pages, " pages, ", max_pages, " allowed", call. = FALSE)
  if (length(miss)) {
    stop(current_sheet, ": `full_class`/`full_params`/`full_equations` sheet misses ",
         paste(miss, collapse = ", "), call. = FALSE)
  }
  if (nrow(overflow)) {
    stop(current_sheet, ": panel(s) run off the page: ",
         paste(sprintf("\"%s\" (page %d)", overflow$id, overflow$page), collapse = "; "),
         call. = FALSE)
  }
  if (publish) publish_sheet(spec, pdf)
  invisible(funs)
}

# `--publish`: the PDF to pkgdown/assets/cheatsheets/ (served at the site
# root), the HTML fragment next to a generated article that includes it. The
# fragment is `.htm`: vignettes/.gitignore drops `*.html` (knitted output).
# pkgdown copies pkgdown/assets/ only in init_site(), so a partial site build
# would leave the PDF out; it is also copied into an existing built site.
site_dir <- function() {
  cfg <- Filter(file.exists, file.path(pkg_root, c("_pkgdown.yml", "pkgdown/_pkgdown.yml")))
  dest <- if (length(cfg)) yaml::read_yaml(cfg[1])[["destination"]]
  file.path(pkg_root, if (is.null(dest)) "docs" else dest)
}
publish_sheet <- function(spec, pdf) {
  assets <- file.path(pkg_root, "pkgdown", "assets", "cheatsheets")
  art_dir <- file.path(pkg_root, "vignettes", "articles")
  dir.create(assets, recursive = TRUE, showWarnings = FALSE)
  dir.create(file.path(art_dir, "cheatsheets"), recursive = TRUE, showWarnings = FALSE)
  file.copy(pdf, file.path(assets, basename(pdf)), overwrite = TRUE)
  site <- site_dir()
  if (dir.exists(site)) {
    dir.create(file.path(site, "cheatsheets"), showWarnings = FALSE)
    file.copy(pdf, file.path(site, "cheatsheets", basename(pdf)), overwrite = TRUE)
  }
  file.copy(file.path(build_dir, paste0(current_sheet, "-fragment.html")),
            file.path(art_dir, "cheatsheets", paste0(current_sheet, ".htm")), overwrite = TRUE)
  rmd <- c("---",
           sprintf("title: \"Cheat sheet: %s\"", spec$title),
           sprintf("description: >\n  %s", gsub("`", "", spec$subtitle)),
           "---",
           "",
           "<!-- Generated by cheatsheets/build.R --publish; edit cheatsheets/*.yml instead. -->",
           "",
           "```{r, echo = FALSE}",
           sprintf("htmltools::includeHTML(\"cheatsheets/%s.htm\")", current_sheet),
           "```")
  writeLines(rmd, file.path(art_dir, paste0("cheatsheet-", current_sheet, ".Rmd")))
  # The first page, reduced, for the gallery.
  thumb <- file.path(assets, "thumb", paste0(current_sheet, ".webp"))
  dir.create(dirname(thumb), showWarnings = FALSE)
  img <- magick::image_read(file.path(build_dir, paste0(current_sheet, "-p1.png")))
  magick::image_write(magick::image_resize(img, "1100x"), thumb, format = "webp", quality = 80)
  if (dir.exists(site)) {
    dir.create(file.path(site, "cheatsheets", "thumb"), showWarnings = FALSE)
    file.copy(thumb, file.path(site, "cheatsheets", "thumb", basename(thumb)), overwrite = TRUE)
  }
  message("  published: pkgdown/assets/cheatsheets/", basename(pdf),
          ", vignettes/articles/cheatsheet-", current_sheet, ".Rmd")
}

# The gallery: one page with a card per sheet, grouped as `gallery.yml` says
# (`title`, `intro`, `groups:` each with `title` and `sheets`; `stack: <title>`
# adds link cards for the other packages of stack.yml). Every sheet belongs to
# exactly one group. Written by `--publish` as vignettes/articles/cheatsheets.Rmd.
write_gallery <- function() {
  f <- file.path(cs_dir, "gallery.yml")
  if (!file.exists(f)) return(invisible())
  g <- yaml::read_yaml(f)
  listed <- unlist(lapply(g$groups, `[[`, "sheets"))
  have <- sub("\\.yml$", "", setdiff(list.files(cs_dir, "\\.yml$"), c("stack.yml", "gallery.yml")))
  if (anyDuplicated(listed) || !setequal(listed, have)) {
    stop("gallery.yml: sheets in no group: ", paste(setdiff(have, listed), collapse = ", "),
         "; listed without a spec or twice: ",
         paste(c(setdiff(listed, have), listed[duplicated(listed)]), collapse = ", "), call. = FALSE)
  }
  assets <- file.path(pkg_root, "pkgdown", "assets", "cheatsheets")
  card <- function(n) {
    spec <- yaml::read_yaml(file.path(cs_dir, paste0(n, ".yml")))
    page <- paste0("cheatsheet-", n, ".html")
    img <- if (file.exists(file.path(assets, "thumb", paste0(n, ".webp")))) {
      sprintf("<a class=\"csg-img\" href=\"%s\"><img loading=\"lazy\" alt=\"%s, first page\" src=\"../cheatsheets/thumb/%s.webp\"></a>",
              page, html_esc(spec$title), n)
    } else ""
    sprintf("<div class=\"csg-card\" style=\"--accent:%s\">%s<a class=\"csg-t\" href=\"%s\">%s</a><div class=\"csg-s\">%s</div><a class=\"csg-pdf\" href=\"../cheatsheets/%s\">PDF</a></div>",
            if (is.null(spec$accent)) "#566573" else spec$accent, img, page, html_esc(spec$title),
            md_html(spec$subtitle), pdf_name(n))
  }
  # Each group is a Markdown heading, so the site lists it in the page menu.
  raw <- function(x) c("```{=html}", x, "```", "")
  groups <- unlist(lapply(g$groups, function(gr) {
    c(paste("##", gr$title), "",
      raw(paste0("<div class=\"csg-grid\">", paste(vapply(unlist(gr$sheets), card, ""), collapse = ""), "</div>")))
  }))
  others <- setdiff(names(stack_cfg$sheets), pkg)
  stack <- if (!is.null(g$stack) && length(others)) {
    c(paste("##", g$stack), "",
      raw(paste0("<div class=\"csg-grid\">",
           paste(sprintf("<div class=\"csg-card csg-link\"><a class=\"csg-t\" href=\"%s\">%s</a><div class=\"csg-s\">Cheat sheet of the %s package</div></div>",
                         unlist(stack_cfg$sheets[others]), others, others), collapse = ""), "</div>")))
  }
  css <- paste(
    ".template-article:has(.csg-grid) { max-width: 1680px; }",
    "@media (min-width: 768px) {",
    "  .template-article:has(.csg-grid) > .row > main { flex: 1 1 0; width: auto; max-width: none; }",
    "  .template-article:has(.csg-grid) > .row > aside { flex: 0 0 210px; width: 210px; }",
    "}",
    ".csg-grid { display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); gap: 18px; }",
    "@media (max-width: 900px) { .csg-grid { grid-template-columns: repeat(2, minmax(0, 1fr)); } }",
    "@media (max-width: 560px) { .csg-grid { grid-template-columns: minmax(0, 1fr); } }",
    ".csg-card { display: flex; flex-direction: column; border: 1px solid var(--bs-border-color, #d5d8dc); border-top: 4px solid var(--accent, #566573); border-radius: 6px; overflow: hidden; }",
    ".csg-card:hover { box-shadow: 0 2px 10px rgba(0, 0, 0, .18); }",
    ".csg-img img { display: block; width: 100%; aspect-ratio: 1.414; object-fit: cover; object-position: top; background: #fff; border-bottom: 1px solid var(--bs-border-color, #d5d8dc); }",
    ".csg-t { font-weight: 600; padding: 8px 12px 2px; text-decoration: none; }",
    ".csg-s { font-size: .84em; opacity: .8; padding: 0 12px 6px; flex: 1; }",
    ".csg-pdf { font-size: .8em; padding: 0 12px 10px; }",
    ".csg-link .csg-t { padding-top: 12px; }",
    sep = "\n")
  art_dir <- file.path(pkg_root, "vignettes", "articles")
  rmd <- c("---", sprintf("title: \"%s\"", g$title), "---", "",
           "<!-- Generated by cheatsheets/build.R --publish; edit cheatsheets/gallery.yml instead. -->", "",
           raw(sprintf("<style>%s</style>", css)),
           if (!is.null(g$intro)) c(gsub("`", "", g$intro), ""), groups, stack)
  writeLines(enc2utf8(rmd), file.path(art_dir, "cheatsheets.Rmd"), useBytes = TRUE)
  message("  published: vignettes/articles/cheatsheets.Rmd (", length(listed), " sheets)")
}

# -------------------------------------------------------------------- main --
args <- commandArgs(trailingOnly = TRUE)
publish <- "--publish" %in% args
args <- setdiff(args, "--publish")
specs <- if (length(args)) {
  file.path(cs_dir, paste0(sub("\\.yml$", "", args), ".yml"))
} else {
  setdiff(list.files(cs_dir, "\\.yml$", full.names = TRUE), file.path(cs_dir, c("stack.yml", "gallery.yml")))
}
all_funs <- character()
for (s in specs) all_funs <- union(all_funs, build_sheet(s))
if (publish) write_gallery()
if (length(specs) > 1) {
  is_fun <- vapply(exports, function(e) is.function(get(e, envir = ns)), TRUE)
  left <- setdiff(exports[is_fun], all_funs)
  writeLines(sort(left), file.path(build_dir, "not-on-any-sheet.txt"))
  message(sprintf("== all sheets: %d exported functions covered, %d not on any sheet (_build/not-on-any-sheet.txt)",
                  length(all_funs), length(left)))
}
