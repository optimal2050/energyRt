# Shared helpers for report templates: one exported implementation used by
# shipped and user-authored templates alike. Every emitter takes an explicit
# `output` argument (auto-detected from the knitr context by default), which
# also makes the helpers unit-testable outside a render.

#' Report template helpers
#'
#' Exported building blocks for `report()` templates. The shipped templates
#' in `inst/templates/` are built on these, and custom user templates should
#' call them (namespace-qualified, e.g. `energyRt::report_tbl(...)`) instead
#' of re-implementing formatting: they render the same content correctly for
#' the three supported outputs -- HTML, Word (`docx`), and LaTeX/PDF.
#'
#' Word must be told apart from LaTeX explicitly: `knitr::is_latex_output()`
#' is `FALSE` for docx, but so is `is_html_output()`, and raw TeX emitted in
#' an "else" branch is silently discarded by pandoc's docx writer. Emitters
#' therefore branch on the three-value `output` returned by [report_output()].
#'
#' @param output character, one of `"html"`, `"word"`, `"latex"`. Defaults to
#'   auto-detection via [report_output()]; pass explicitly in tests.
#' @param default character, the output assumed when no knitr/pandoc context
#'   is available (e.g. interactive use or tests).
#' @param x character or numeric value to escape / format.
#' @param digits integer, significant digits for numeric formatting.
#' @param path character, path to an image file.
#' @param paths character vector of image paths (missing files dropped).
#' @param frac numeric, width as a fraction of the text/line width.
#' @param frac_total numeric, total line-width fraction a row of images
#'   spans.
#' @param gap numeric, fraction of the line width between row images.
#' @param p a ggplot object.
#' @param w_in,h_in numeric, plot size in inches.
#' @param dpi integer, raster resolution.
#' @param title,note,caption character, section / table headings.
#' @param df data.frame to render as a table.
#' @param max_rows integer or `NULL`: cap the printed rows with a
#'   "... K more rows" footer. `NULL` prints all rows in HTML and caps
#'   PDF/Word at a 200-row safety limit.
#' @param scroll logical (HTML only): render tables over 15 rows inside a
#'   scrollable box with a sticky header.
#' @param align character or `NULL`: the alignment of each column, `"l"`,
#'   `"c"` or `"r"`; by default numbers stand right, text left. In LaTeX the
#'   columns of an aligned table do not wrap.
#' @param name,desc character, object name and description for the page
#'   header.
#' @param image_file character or `NULL`, optional header image (logo).
#'
#' @return `report_output()` returns the output id invisibly-testable as a
#'   character scalar; `report_layout()` returns a named list of sizing
#'   constants; `report_plot_png()` returns the path to the rendered png;
#'   the `cat()`-based emitters (`report_img`, `report_sec`, `report_tbl`,
#'   `report_css`, `report_header`) return `invisible(NULL)` and are meant
#'   for `results='asis'` chunks.
#'
#' @examples
#' report_esc("a & b", output = "html")
#' report_fmt_val(1234.5678)
#' report_layout()$dpi
#'
#' @name report_helpers
NULL

#' @describeIn report_helpers Detect the current render target:
#'   `"html"`, `"word"`, or `"latex"`. Outside a knitr/pandoc context the
#'   `default` is returned.
#' @export
report_output <- function(default = c("html", "word", "latex")) {
  default <- match.arg(default)
  to <- knitr::pandoc_to()
  if (is.null(to)) return(default)
  if (identical(to, "docx")) return("word")
  if (knitr::is_html_output()) return("html")
  "latex"
}

#' @describeIn report_helpers Setup-chunk boilerplate: chunk options
#'   (`echo`/`warning`/`message` off) and the per-output `knitr.kable.NA`
#'   placeholder. Returns the detected output invisibly, so templates can
#'   open with `fmt <- energyRt::report_setup()`.
#' @export
report_setup <- function(default = c("html", "word", "latex")) {
  output <- report_output(default)
  knitr::opts_chunk$set(echo = FALSE, warning = FALSE, message = FALSE)
  options(knitr.kable.NA = if (output == "latex") "--" else "\u2014")
  invisible(output)
}

#' @describeIn report_helpers The one sizing system: named fractions of the
#'   text width shared by all outputs, plus the raster `dpi`.
#' @export
report_layout <- function() {
  list(
    hdr_img = 0.33,  # header image column
    side    = 0.45,  # schematic column in the two-column body
    main    = 0.52,  # table column in the two-column body
    lc_main = 0.55,  # levcost components plot
    lc_side = 0.43,  # frontier plot next to it
    panel   = 0.30,  # one share-mix panel
    dpi     = 150    # every rasterised ggplot
  )
}

# Safe HTML / TeX escaping (internal branches of report_esc)
.report_html_esc <- function(x) {
  if (is.null(x) || !nzchar(x)) return("")
  x <- gsub("&", "&amp;",  x, fixed = TRUE)
  x <- gsub("<", "&lt;",   x, fixed = TRUE)
  x <- gsub(">", "&gt;",   x, fixed = TRUE)
  x <- gsub('"', "&quot;", x, fixed = TRUE)
  x
}

.report_tex_esc <- function(x) {
  if (is.null(x) || !nzchar(x)) return("")
  x <- gsub("\\", "\a", x, fixed = TRUE)   # placeholder: braces come later
  x <- gsub("{",  "\\{",  x, fixed = TRUE)
  x <- gsub("}",  "\\}",  x, fixed = TRUE)
  x <- gsub("&",  "\\&",  x, fixed = TRUE)
  x <- gsub("%",  "\\%",  x, fixed = TRUE)
  x <- gsub("$",  "\\$",  x, fixed = TRUE)
  x <- gsub("#",  "\\#",  x, fixed = TRUE)
  x <- gsub("_",  "\\_",  x, fixed = TRUE)
  x <- gsub("~",  "\\textasciitilde{}", x, fixed = TRUE)
  x <- gsub("^",  "\\textasciicircum{}", x, fixed = TRUE)
  x <- gsub("\a", "\\textbackslash{}", x, fixed = TRUE)
  x
}

#' @describeIn report_helpers Escape a string for the current output (TeX
#'   escaping for `"latex"`, HTML escaping otherwise -- Word content goes
#'   through pandoc markdown, where HTML entities are safe).
#' @export
report_esc <- function(x, output = report_output()) {
  if (output == "latex") .report_tex_esc(x) else .report_html_esc(x)
}

#' @describeIn report_helpers Fixed-notation value formatting -- never
#'   scientific (no `"1.2e+03"`); `"--"` for missing.
#' @export
report_fmt_val <- function(x, digits = 4L) {
  if (is.null(x) || all(is.na(x))) return("--")
  formatC(as.numeric(x)[1], digits = digits, format = "fg")
}

#' @describeIn report_helpers Emit an image at a fraction of the line width;
#'   the ONLY way images enter a report page. With a `caption` the image
#'   is a pandoc markdown figure (`![caption](path)` alone in a paragraph):
#'   `<figure>`/`<figcaption>` in HTML, a numbered `figure` environment in
#'   LaTeX, a captioned figure in Word.
#' @export
report_img <- function(path, frac = 1, output = report_output(),
                       caption = NULL) {
  if (is.null(path) || !file.exists(path)) return(invisible(NULL))
  p <- gsub("\\\\", "/", path)
  if (!is.null(caption) && nzchar(caption)) {
    # markdown escaping only: pandoc renders the caption per format
    cap <- gsub("([\\[\\]])", "\\\\\\1", caption)
    cat("\n![", cap, "](", p, "){width=", round(frac * 100), "%}\n\n",
        sep = "")
    return(invisible(NULL))
  }
  if (output == "html") {
    cat("<img src='", p, "' style='width:", round(frac * 100),
        "%;height:auto' />\n", sep = "")
  } else if (output == "word") {
    cat("![](", p, "){width=", round(frac * 100), "%}\n\n", sep = "")
  } else {
    cat("\\includegraphics[width=", frac,
        "\\linewidth,keepaspectratio]{", p, "}\n", sep = "")
  }
  invisible(NULL)
}

#' @describeIn report_helpers Emit a ROW of images (logos, banners, badges)
#'   spanning `frac_total` of the line width, split evenly with `gap`
#'   between them. Missing files are dropped silently; a single image is
#'   capped at half of `frac_total` so a lone logo does not span the page.
#' @export
report_img_row <- function(paths, frac_total = 1, gap = 0.02,
                           output = report_output()) {
  paths <- as.character(paths %||% character(0))
  paths <- paths[nzchar(paths) & file.exists(paths)]
  n <- length(paths)
  if (n == 0) return(invisible(NULL))
  w <- (frac_total - gap * (n - 1)) / n
  if (n == 1) w <- min(w, frac_total / 2)
  w <- max(w, 0.01)
  pp <- gsub("\\\\", "/", paths)
  if (output == "html") {
    cat("<div style='display:flex;gap:", round(gap * 100),
        "%;align-items:center;width:", round(frac_total * 100),
        "%'>\n", sep = "")
    for (p in pp) {
      cat("<img src='", p, "' style='width:", round(100 / n),
          "%;height:auto;object-fit:contain' />\n", sep = "")
    }
    cat("</div>\n")
  } else if (output == "word") {
    # one markdown paragraph = one row
    cat(paste0("![](", pp, "){width=", round(w * 100), "%}",
               collapse = " "), "\n\n", sep = "")
  } else {
    for (i in seq_len(n)) {
      cat("\\includegraphics[width=", signif(w, 3),
          "\\linewidth,keepaspectratio]{", pp[i], "}", sep = "")
      if (i < n) cat("\\hfill\n")
    }
    cat("\\par\n")
  }
  invisible(NULL)
}

#' @describeIn report_helpers Emit a page break: an always-break `<div>` for
#'   HTML (honoured when printing), `\newpage` for LaTeX, and a raw
#'   `{=openxml}` block for Word. Call from a `results='asis'` chunk.
#' @export
report_pagebreak <- function(output = report_output()) {
  if (output == "html") {
    cat("\n<div style='page-break-after: always;'></div>\n")
  } else if (output == "word") {
    # pandoc raw-attribute fenced block; the fence must sit at column 0
    cat("\n```{=openxml}\n",
        "<w:p><w:r><w:br w:type=\"page\"/></w:r></w:p>\n",
        "```\n", sep = "")
  } else {
    cat("\n\\newpage\n")
  }
  invisible(NULL)
}

#' @param base numeric, figure height in inches for a single panel row.
#' @param per_row numeric, inches added for every further panel row.
#' @param max numeric, cap on the returned height in inches.
#' @describeIn report_helpers Figure height (inches) from a ggplot's facet
#'   layout: `base` for one panel row, `per_row` more for every further
#'   row, capped at `max`. Non-ggplot input returns `base`.
#' @export
report_fig_height <- function(p, base = 3.2, per_row = 1.5, max = 9) {
  rows <- 1L
  if (inherits(p, "ggplot")) {
    rows <- tryCatch({
      lay <- ggplot2::ggplot_build(p)$layout$layout
      if (is.data.frame(lay) && "ROW" %in% names(lay))
        max(1L, max(lay$ROW, na.rm = TRUE)) else 1L
    }, error = function(e) 1L)
  }
  min(max, base + per_row * (rows - 1L))
}

#' @describeIn report_helpers Rasterise a ggplot at `dpi` and return the png
#'   path (uniform pipeline for all three formats; avoids knitr fig options,
#'   which docx partly rejects). `h_in = NULL` sizes by the facet layout
#'   via [report_fig_height()].
#' @export
report_plot_png <- function(p, w_in, h_in = NULL, dpi = 150) {
  if (is.null(h_in)) h_in <- report_fig_height(p)
  tmp <- tempfile(fileext = ".png")
  grDevices::png(tmp, width = round(w_in * dpi), height = round(h_in * dpi),
                 res = dpi, bg = "white")
  print(p)
  grDevices::dev.off()
  tmp
}

# Colour a report figure by energy carrier.
#
# energypal's palette is keyed on carrier NAMES ("Coal", "Natural Gas", ...),
# so it belongs on a plot whose discrete variable is a fuel, a commodity or a
# technology -- and nowhere near one whose variable is a region. Applied
# blindly, every level of a twelve-region plot misses the palette and the
# figure comes out in one `unmapped_color`, which is worse than the default
# hues. So the levels are matched first and the palette is used only when most
# of them are carriers.
#
# `options(energyRt.report_palette = "none")` turns it off; any other value is
# passed to energypal as the palette name ("carriers" by default).
#' @noRd
.report_energy_palette <- function(p, min_share = 0.5) {
  pal <- .report_palette_name()
  if (is.null(pal)) return(p)
  if (!inherits(p, "ggplot")) return(p)

  # a scale the figure set for itself wins: replacing it would both override a
  # deliberate choice and make ggplot2 warn
  has_scale <- function(aes_name) {
    sc <- tryCatch(p$scales$scales, error = function(e) NULL)
    if (!length(sc)) return(FALSE)
    any(vapply(sc, function(s)
      aes_name %in% tryCatch(s$aesthetics, error = function(e) character()),
      logical(1)))
  }

  # the levels behind an aesthetic, read off the mapping and the data without
  # building the plot (ggplot_build() on every figure would be costly)
  levels_of <- function(aes_name) {
    maps <- c(list(tryCatch(p$mapping, error = function(e) NULL)),
              lapply(tryCatch(p$layers, error = function(e) list()),
                     function(l) tryCatch(l$mapping, error = function(e) NULL)))
    datas <- c(list(tryCatch(p$data, error = function(e) NULL)),
               lapply(tryCatch(p$layers, error = function(e) list()),
                      function(l) tryCatch(l$data, error = function(e) NULL)))
    for (i in seq_along(maps)) {
      m <- maps[[i]]
      if (is.null(m) || !aes_name %in% names(m)) next
      nm <- tryCatch(rlang::as_label(m[[aes_name]]),
                     error = function(e) NA_character_)
      if (is.na(nm)) next
      for (d in c(datas[i], datas[1])) {
        if (is.data.frame(d) && nm %in% names(d)) {
          v <- unique(as.character(d[[nm]]))
          return(v[!is.na(v) & nzchar(v)])
        }
      }
    }
    character()
  }

  # share of levels energypal recognises as carriers
  matched <- function(v) {
    if (!length(v)) return(0)
    mean(!is.na(.carrier_match(v, pal)))
  }

  for (a in c("fill", "colour")) {
    if (has_scale(a)) next
    v <- levels_of(a)
    if (!length(v) || matched(v) < min_share) next
    sc <- tryCatch(
      if (a == "fill") energypal::scale_fill_energy(palette = pal)
      else energypal::scale_colour_energy(palette = pal),
      error = function(e) NULL)
    if (!is.null(sc)) p <- p + sc
  }
  p
}

# The energypal palette of the report figures, NULL when it is turned off or
# energypal is not installed.
#' @noRd
.report_palette_name <- function() {
  pal <- getOption("energyRt.report_palette", "carriers")
  if (is.null(pal) || identical(pal, "none")) return(NULL)
  if (!requireNamespace("energypal", quietly = TRUE)) return(NULL)
  pal
}

# The figure width, in inches, that fills a line of a report.
.REPORT_LINE_IN <- 10

# The share of the asked size a report figure is drawn at.
.REPORT_FIG_DRAW <- 0.9

# Every page of a paged figure. `draw(page)` returns the plot of one page;
# a figure of one page is returned as it is, one of several as a
# `report_pages` list that report_fig() emits in turn.
#' @noRd
.report_pages <- function(draw) {
  p <- draw(1L)
  n <- attr(p, "n_pages") %||% 1L
  if (is.null(p) || n <= 1L) return(p)
  structure(c(list(p), lapply(seq_len(n)[-1L], draw)),
            class = "report_pages")
}

#' @describeIn report_helpers Emit a ggplot as a report figure: in-plot
#'   `title`/`subtitle` are dropped (the document names the figure), the
#'   height follows the facet layout unless `h_in` is given, and `caption`
#'   becomes a pandoc figure caption. `NULL` plots emit nothing. A figure of
#'   several pages is emitted page by page, the caption numbered.
#' @export
report_fig <- function(p, w_in = 7, h_in = NULL, caption = NULL, frac = 1,
                       dpi = 150, output = report_output()) {
  if (is.null(p)) return(invisible(NULL))
  if (inherits(p, "report_pages")) {
    p <- Filter(Negate(is.null), unclass(p))
    for (i in seq_along(p)) {
      report_fig(p[[i]], w_in = w_in, h_in = h_in, frac = frac, dpi = dpi,
                 output = output,
                 caption = if (!is.null(caption))
                   paste0(caption, " (", i, " of ", length(p), ")"))
    }
    return(invisible(NULL))
  }
  if (inherits(p, "ggplot")) {
    # the legend of every report figure is on the right
    p <- .report_energy_palette(p) +
      ggplot2::labs(title = NULL, subtitle = NULL) +
      ggplot2::theme(legend.position = "right",
                     legend.direction = "vertical")
  }
  # shown at its own width relative to a full line of `.REPORT_LINE_IN`, so a
  # narrow figure is not blown up to the line and figures keep one text size
  frac <- frac * min(1, w_in / .REPORT_LINE_IN)
  # drawn smaller than asked by the same measure, so that its text is not
  # shrunk with it
  if (is.null(h_in)) h_in <- report_fig_height(p)
  report_img(report_plot_png(p, w_in * .REPORT_FIG_DRAW, h_in * .REPORT_FIG_DRAW,
                             dpi = dpi),
             frac, output = output, caption = caption)
}

#' @describeIn report_helpers Section divider + bold title (+ gray note);
#'   Word gets a markdown heading.
#' @export
report_sec <- function(title, note = NULL, output = report_output()) {
  if (output == "html") {
    cat("\n<hr class='en-rule-thin' />\n")
    cat("<p><strong>", .report_html_esc(title), "</strong>", sep = "")
    if (!is.null(note) && nzchar(note))
      cat(" <span class='en-gray'><small>", .report_html_esc(note),
          "</small></span>", sep = "")
    cat("</p>\n")
  } else if (output == "word") {
    cat("\n## ", title, if (!is.null(note) && nzchar(note))
      paste0(" (", note, ")") else "", "\n\n", sep = "")
  } else {
    cat("\n\\vspace{8pt}\n")
    cat("\\textcolor{en_blue}{\\rule{\\linewidth}{0.6pt}}\\par\\vspace{2pt}\n")
    cat("\\textbf{\\small ", .report_tex_esc(title), "}", sep = "")
    if (!is.null(note) && nzchar(note))
      cat(" \\textcolor{en_gray}{\\small ", .report_tex_esc(note), "}",
          sep = "")
    cat("\\par\\vspace{2pt}\n")
  }
  invisible(NULL)
}

# PDF and Word cannot scroll: a table that forgets to pass max_rows is
# still hard-capped there, so a 1,000-row inventory can never take over a
# printed report. HTML shows all rows (scrolled) unless max_rows is given.
.report_tbl_hard_cap <- 200L

#' @describeIn report_helpers One table pipeline: prune empty columns, round
#'   numerics, `kable` per format. kable does the escaping (single-escaped,
#'   never double). Large tables stay readable: in HTML a table with more
#'   than 15 rows renders inside a scrollable box with a sticky header
#'   (`scroll = FALSE` disables); `max_rows` caps the printed rows with a
#'   "... K more rows (of N)" footer -- PDF/Word additionally enforce a
#'   200-row safety cap when `max_rows` is not given.
#' @export
report_tbl <- function(df, caption = NULL, digits = 4L,
                       output = report_output(),
                       max_rows = NULL, scroll = TRUE, align = NULL) {
  if (is.null(df) || nrow(df) == 0) return(invisible(NULL))
  keep <- vapply(df, function(x) {
    if (is.character(x)) any(!is.na(x) & nzchar(x)) else any(!is.na(x))
  }, logical(1))
  df <- df[, keep, drop = FALSE]
  if (ncol(df) == 0) return(invisible(NULL))
  if (!is.null(align)) align <- rep_len(align, length(keep))[keep]
  for (i in seq_along(df)) {
    if (is.numeric(df[[i]])) df[[i]] <- signif(df[[i]], digits)
  }
  n_all <- nrow(df)
  cap_at <- if (output == "html") max_rows else
    max_rows %||% .report_tbl_hard_cap
  if (!is.null(cap_at) && is.finite(cap_at) && n_all > cap_at) {
    df <- utils::head(df, cap_at)
  }
  n_more <- n_all - nrow(df)
  if (!output %in% c("html", "word")) {
    # LaTeX: the caption and the note belong to the table itself
    .report_tbl_latex(df, caption,
                      if (n_more > 0) {
                        paste0("... ", n_more, " more rows (of ", n_all, ")")
                      }, align)
    return(invisible(NULL))
  }
  if (!is.null(caption) && nzchar(caption)) {
    if (output == "html") {
      cat("<p class='en-tbl-cap'><strong>", .report_html_esc(caption),
          "</strong></p>\n", sep = "")
    } else {
      cat("**", caption, "**\n\n", sep = "")
    }
  }
  wrap <- output == "html" && isTRUE(scroll) && nrow(df) > 15
  if (wrap) cat("<div class='en-scroll'>\n")
  k <- if (output == "html") {
    knitr::kable(df, format = "html", row.names = FALSE, align = align,
                 table.attr = "class='kable-table'")
  } else {
    knitr::kable(df, format = "pipe", row.names = FALSE, align = align)
  }
  cat(k, sep = "\n")
  cat("\n")
  if (wrap) cat("</div>\n")
  if (n_more > 0) {
    note <- paste0("... ", n_more, " more rows (of ", n_all, ")")
    if (output == "html") {
      cat("<p class='en-gray'><small>", .report_html_esc(note),
          "</small></p>\n", sep = "")
    } else {
      cat("*", note, "*\n\n", sep = "")
    }
  }
  invisible(NULL)
}

# One table in LaTeX. A `longtable`: it carries a numbered caption, breaks
# across pages and does not float away from its heading. Every line of the
# output starts with a LaTeX command or environment, which pandoc passes
# through both at the top level and inside a LaTeX environment (the two-column
# layout of a process page); a fenced raw block is not read inside one.
#
# Width: the natural width is estimated in characters. A table wider than the
# line is set in a smaller size, and if the smallest size is still too wide,
# its long text columns become paragraph columns that share the room left by
# the others and wrap.
#' @noRd
.report_tbl_latex <- function(df, caption = NULL, note = NULL,
                              align = NULL) {
  nc <- ncol(df)
  is_num <- vapply(df, is.numeric, logical(1))
  shown <- lapply(df, function(x) {
    x <- if (is.numeric(x)) format(x) else as.character(x)
    x[is.na(x)] <- "--"
    x
  })
  w <- pmax(nchar(names(df)),
            vapply(shown, function(x) max(nchar(x), 0L), numeric(1)))
  natural <- sum(w) + 3 * nc
  # characters a line holds at each size, column padding counted in `natural`
  sizes <- c(normalsize = 78, small = 86, footnotesize = 96, scriptsize = 112,
             tiny = 132)
  align <- align %||% ifelse(is_num, "r", "l")
  wrap <- rep(FALSE, nc)
  # the long text columns, which can wrap
  cand <- which(!is_num & w > 20)
  if (!length(cand) && any(!is_num)) {
    cand <- which(!is_num)[which.max(w[!is_num])]
  }
  # a single column wraps only when it is wider than the line
  if (nc == 1L && natural <= sizes[["normalsize"]]) cand <- integer()
  # columns the caller has aligned stay on one line
  if (!is.null(align)) cand <- integer()
  fixed <- sum(w[setdiff(seq_len(nc), cand)]) + 3 * nc
  # The largest size at which the table fits as it is, or fits once its long
  # columns wrap with a readable width each: wrapping is preferred to shrinking.
  size <- "tiny"
  wrapped <- length(cand) > 0L
  for (s in names(sizes)) {
    if (natural <= sizes[[s]]) {
      size <- s
      wrapped <- FALSE
      break
    }
    if (length(cand) && fixed + 12 * length(cand) <= sizes[[s]]) {
      size <- s
      break
    }
  }
  room <- sizes[[size]]
  if (wrapped && natural > room) {
    left <- max(room - fixed, 12 * length(cand))
    frac <- w[cand] / sum(w[cand]) * left / room
    align[cand] <- sprintf(">{\\raggedright\\arraybackslash}p{%.3f\\linewidth}",
                           frac)
    wrap[cand] <- TRUE
  }
  for (i in which(!is_num)) {
    x <- as.character(df[[i]])
    x[is.na(x)] <- "--"
    x <- vapply(x, .report_tex_esc, character(1), USE.NAMES = FALSE)
    # a path or a mangled name has no space to break at
    if (wrap[i]) x <- gsub("(/|\\\\_|,|;)", "\\1\\\\allowbreak{}", x)
    # a row that opens with a bracket is read as the argument of the rule or
    # line break before it
    if (i == 1L) x <- sub("^([(\\[])", "{}\\1", x)
    df[[i]] <- x
  }
  has_cap <- !is.null(caption) && nzchar(caption)
  k <- knitr::kable(
    df, format = "latex", booktabs = TRUE, longtable = TRUE, linesep = "",
    row.names = FALSE, escape = FALSE, align = align,
    col.names = vapply(names(df), .report_tex_esc, character(1),
                       USE.NAMES = FALSE),
    caption = if (has_cap) .report_tex_esc(caption)
  )
  k <- paste(as.character(k), collapse = "\n")
  # kable labels a captioned table after its chunk, so several tables of one
  # chunk would share a label; nothing refers to them
  k <- gsub("\\\\label\\{tab:[^}]*\\}", "", k)
  # no page break between the caption and the table
  k <- sub("(\\\\caption\\{[^\n]*\\})\\\\\\\\", "\\1\\\\\\\\*", k)
  cat("\n\\begingroup\\", size, "\n",
      if (size %in% c("scriptsize", "tiny")) "\\setlength{\\tabcolsep}{3pt}\n",
      "\\setlength{\\LTleft}{0pt}\\setlength{\\LTright}{\\fill}",
      "\\setlength{\\LTcapwidth}{\\linewidth}\n",
      "\\captionsetup{justification=raggedright,singlelinecheck=false}\n",
      sep = "")
  cat(k, "\n", sep = "")
  # a longtable takes a table number even without a caption
  if (!has_cap) cat("\\addtocounter{table}{-1}\n")
  if (!is.null(note) && nzchar(note)) {
    cat("\n\\noindent\\emph{", .report_tex_esc(note), "}\\par\n", sep = "")
  }
  cat("\n\\endgroup\n\n")
  invisible(NULL)
}

#' @describeIn report_helpers Emit the shared report stylesheet (HTML only;
#'   a no-op for Word and LaTeX).
#' @export
report_css <- function(output = report_output()) {
  if (output != "html") return(invisible(NULL))
  cat("<style>
body       { font-family: Arial, sans-serif; font-size: 13px; margin: 20px; }
h1, h2     { color: #1f497d; }
.en-gray  { color: #808080; }
.en-rule      { border: none; border-top: 2px solid #1f497d; margin: 8px 0 4px; }
.en-rule-thin { border: none; border-top: 1px solid #1f497d; margin: 6px 0 4px; }
.en-two-col   { display: flex; gap: 20px; align-items: flex-start; }
.en-col-main  { flex: 0 0 52%; min-width: 0; }
.en-col-side  { flex: 0 0 45%; min-width: 0; }
.en-kp-table  { border-collapse: collapse; font-size: 12px; }
.en-kp-table td { padding: 2px 12px 2px 0; vertical-align: top; }
.en-kp-table td:first-child { font-family: monospace; }
table.kable-table { border-collapse: collapse; font-size: 11px; margin: 4px 0 8px; }
table.kable-table th { border-top: 1.5px solid #333; border-bottom: 1px solid #888;
                       padding: 3px 12px 3px 4px; text-align: left; }
table.kable-table td { border: none; padding: 2px 12px 2px 4px; }
table.kable-table tbody tr:last-child td { border-bottom: 1.5px solid #333; }
table.kable-table tbody tr:nth-child(odd) { background: #f7f7f7; }
.en-scroll { max-height: 320px; overflow-y: auto;
              border-bottom: 1.5px solid #333; margin: 4px 0 8px; }
.en-scroll table.kable-table { margin: 0; }
.en-scroll table.kable-table thead th { position: sticky; top: 0;
              background: #fff; z-index: 1; }
.en-scroll table.kable-table tbody tr:last-child td { border-bottom: none; }
body { counter-reset: en-fig en-tbl; }
figure { margin: 10px 0 16px; }
figure img { max-width: 100%; height: auto; }
figcaption, p.en-tbl-cap { font-size: 12px; font-style: italic; color: #404040;
                           margin: 6px 0 4px; }
p.en-tbl-cap strong { font-weight: normal; }
figcaption::before { counter-increment: en-fig; content: 'Figure ' counter(en-fig) '. ';
                     font-weight: bold; font-style: normal; color: #1f497d; }
p.en-tbl-cap::before { counter-increment: en-tbl; content: 'Table ' counter(en-tbl) '. ';
                       font-weight: bold; font-style: normal; color: #1f497d; }
</style>\n")
  invisible(NULL)
}

#' @describeIn report_helpers Page header: name + description on the left,
#'   optional image (logo) on the right.
#' @export
report_header <- function(name, desc = "", image_file = NULL,
                          frac = report_layout()$hdr_img,
                          output = report_output()) {
  if (is.null(desc) || is.na(desc)) desc <- ""
  has_img <- !is.null(image_file) && nzchar(image_file) &&
    file.exists(image_file)
  if (output == "html") {
    cat("<div class='en-two-col'>\n<div style='flex:1;min-width:0'>\n")
    cat("<h1 style='margin:0 0 4px'>", .report_html_esc(name), "</h1>\n",
        sep = "")
    if (nzchar(desc))
      cat("<p class='en-gray' style='margin:2px 0 8px 0'>",
          .report_html_esc(desc), "</p>\n", sep = "")
    cat("</div>\n")
    if (has_img) {
      cat("<div style='flex:0 0 ", round(frac * 100), "%;min-width:0'>\n",
          sep = "")
      report_img(image_file, 1, output = output)
      cat("</div>\n")
    }
    cat("</div>\n<hr class='en-rule' />\n")
  } else if (output == "word") {
    cat("# ", name, "\n\n", sep = "")
    if (nzchar(desc)) cat("*", desc, "*\n\n", sep = "")
    if (has_img) report_img(image_file, frac + 0.1, output = output)
  } else {
    txt_w <- if (has_img) 1 - frac - 0.03 else 1
    cat("\\begin{minipage}[t]{", txt_w, "\\textwidth}\n", sep = "")
    cat("{\\Large\\bfseries\\color{en_blue} ", .report_tex_esc(name),
        "}\\par\n", sep = "")
    if (nzchar(desc))
      cat("{\\small\\color{en_gray} ", .report_tex_esc(desc), "}\\par\n",
          sep = "")
    cat("\\end{minipage}")
    if (has_img) {
      cat("\\hfill\n\\begin{minipage}[t]{", frac, "\\textwidth}\n", sep = "")
      cat("\\vspace{0pt}\\raggedleft\n")
      report_img(image_file, 1, output = output)
      cat("\\end{minipage}\n")
    }
    cat("\n\\vspace{4pt}\n")
    cat("\\textcolor{en_blue}{\\rule{\\textwidth}{1.5pt}}\\par\\vspace{4pt}\n")
  }
  invisible(NULL)
}
