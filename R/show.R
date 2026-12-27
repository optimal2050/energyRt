# What the console shows ##################################################### #
#
# One renderer, `.print_object()`, serves the prompt and `print()` for every
# declaration class. Typing an object calls `show()`, which takes no options;
# the options belong to `print()`:
#
#   x, print(x)                    header, then the tables that carry data:
#                                  used columns, first and last rows, and the
#                                  names of the unused columns below
#   print(x, full = TRUE)          every slot, and the tables with every column
#   print(x, show_defaults = TRUE) the defaults of the columns left unset
#   print(x, format = "tree")      slots and columns as a tree
#   print(x, format = "summary")   one entry per slot
#
# The option `print_format` sets the format where none is given, so it is the
# one the prompt uses.
#
# The renderer is CLASS-AGNOSTIC: it reads the slots. The tables themselves are
# printed by `.print_table()` (R/print-tables.R), the tree by `.print_tree()`
# (R/object-tree.R).

# Columns `object_tree()` tags as dimensions.
#' @noRd
.BRIEF_DIMS <- c("vintage", "cluster", "region", "year", "timeslice", "comm",
                 "acomm", "comm2", "weather", "src", "dst", "slice", "unit",
                 "transform", "group", "tier", "desc", "order", "type",
                 "parameter", "variable", "label", "name", "commodity")

# Columns that locate a value: the `applies to` side of the slot table. Units
# and descriptions are attributes and go with the values.
#' @noRd
.VIEW_KEYS <- c("comm", "acomm", "comm2", "commodity", "group", "vintage",
                "cluster", "region", "src", "dst", "year", "wyear",
                "timeslice", "slice", "weather", "process", "tier",
                "property", "parameter", "variable", "name")

# Slots the header states; the slot table repeats them only with `full`.
#' @noRd
.VIEW_IN_HEADER <- c("name", "desc", "units", "region", "cap2act")

# A value column as one number or a range, at reader precision.
#' @noRd
.brief_range <- function(x) {
  if (is.character(x) || is.factor(x) || is.logical(x)) {
    u <- unique(as.character(x[!is.na(x)]))
    if (!length(u)) return("")
    return(paste(utils::head(u, 3), collapse = ","))
  }
  v <- suppressWarnings(as.numeric(x))
  v <- v[!is.na(v)]
  if (!length(v)) return("")
  if (length(unique(v)) == 1L) return(format(v[1], digits = 4))
  paste0(format(min(v), digits = 4), "..", format(max(v), digits = 4))
}

# The identity facts: where it applies, which variants it has, its units.
#' @noRd
.brief_header_bits <- function(x) {
  bits <- character(0)
  rg <- tryCatch(methods::slot(x, "region"), error = function(e) character(0))
  if (length(rg)) {
    bits <- c(bits, if (length(rg) > 4) {
      sprintf("regions %d (%s..%s)", length(rg), rg[1], rg[length(rg)])
    } else paste("regions", paste(rg, collapse = ",")))
  }
  for (k in c("vintage", "cluster")) {
    d <- tryCatch(methods::slot(x, k), error = function(e) NULL)
    if (!is.data.frame(d) || !nrow(d) || !k %in% names(d)) next
    u <- unique(as.character(d[[k]]))
    u <- u[!is.na(u)]
    if (length(u)) {
      bits <- c(bits, sprintf("%ss %d (%s)", k, length(u),
                              paste(c(utils::head(u, 3),
                                      if (length(u) > 3) "..."),
                                    collapse = ",")))
    }
  }
  if (methods::is(x, "commodity")) {
    u <- tryCatch(getUnit(x), error = function(e) NA_character_)
    if (length(u) && !is.na(u[1])) bits <- c(bits, paste("unit:", u[1]))
    if (!is.null(x@misc$color)) {
      bits <- c(bits, paste("color:", paste(x@misc$color, collapse = ",")))
    }
    img <- object_image(x)
    if (!identical(img$status, "none")) {
      bits <- c(bits, sprintf("image: %s (%s)", img$path, img$status))
    }
  } else {
    un <- tryCatch(methods::slot(x, "units"), error = function(e) NULL)
    if (is.data.frame(un) && nrow(un)) {
      u <- unlist(un[1, ], use.names = FALSE)
      u <- unique(u[!is.na(u)])
      if (length(u)) bits <- c(bits, paste(u, collapse = " / "))
    }
  }
  c2a <- tryCatch(methods::slot(x, "cap2act"), error = function(e) NULL)
  if (length(c2a) == 1L && !is.na(c2a) && nzchar(as.character(c2a))) {
    bits <- c(bits, paste("cap2act", c2a))
  }
  if (methods::is(x, "constraint")) {
    bits <- c(bits, paste("relation", as.character(x@eq)),
              paste("defVal", format(x@defVal)))
  }
  if (methods::is(x, "summand")) {
    bits <- c(bits, paste("defVal", format(x@defVal)))
  }
  bits
}

# cli is used for emphasis only, and only where it degrades: a non-TTY gets
# the same text without the escapes.
#' @noRd
.brief_cli <- function() {
  isTRUE(getOption("energyRt.show_cli", TRUE)) &&
    requireNamespace("cli", quietly = TRUE)
}

# Text layout ----------------------------------------------------------------

#' @noRd
.view_nchar <- function(x) nchar(x, type = "width")

# Items filled into lines of `width`, broken between items, and inside an item
# only where it is wider than the line. A word wider than the line stays whole.
#' @noRd
.view_wrap <- function(items, width, sep = ", ") {
  out <- character(0)
  cur <- ""
  for (it in items) {
    if (nzchar(cur) &&
          .view_nchar(cur) + .view_nchar(sep) + .view_nchar(it) <= width) {
      cur <- paste0(cur, sep, it)
      next
    }
    if (nzchar(cur)) out <- c(out, cur)
    if (.view_nchar(it) > width) {
      p <- strwrap(it, width = width + 1L)
      out <- c(out, p[-length(p)])
      it <- p[length(p)]
    }
    cur <- it
  }
  if (nzchar(cur)) c(out, cur) else out
}

# A cell is a list of groups, each a character vector of items and starting on
# a line of its own. Items that contain a comma are separated by semicolons.
#' @noRd
.view_sep <- function(items) if (any(grepl(", ", items, fixed = TRUE))) "; " else ", "

#' @noRd
.view_cell <- function(cell, width) {
  unlist(lapply(cell, function(g) .view_wrap(g, width, .view_sep(g))))
}

# The width a cell needs to stay unwrapped.
#' @noRd
.view_natural <- function(cell) {
  if (!length(cell)) return(0L)
  max(0L, vapply(cell, function(g) {
    if (!length(g)) 0L else
      as.integer(.view_nchar(paste(g, collapse = .view_sep(g))))
  }, integer(1)))
}

#' @noRd
.view_labelled <- function(label, items) {
  if (!length(items)) return(NULL)
  items[1] <- paste0(label, ": ", items[1])
  list(items)
}

#' @noRd
.view_pad <- function(x, width, right = FALSE) {
  gap <- strrep(" ", pmax(0L, width - .view_nchar(x)))
  if (right) paste0(gap, x) else paste0(x, gap)
}

# The slot table. `entries` carry `slot`, `type`, `rows`, `keys`, `values`.
#' @noRd
.view_layout <- function(entries, full = FALSE,
                         width = getOption("width", 80L)) {
  get <- function(k) vapply(entries, function(e) e[[k]], character(1))
  lead <- list(slot = get("slot"))
  if (full) lead$type <- get("type")
  lead$rows <- get("rows")
  w <- mapply(function(v, h) max(.view_nchar(c(v, h))), lead, names(lead))

  room <- max(30L, width - sum(w) - 2L * (length(w) + 1L))
  kn <- max(.view_nchar("applies to"),
            vapply(entries, function(e) .view_natural(e$keys), integer(1)))
  vn <- max(.view_nchar("values"),
            vapply(entries, function(e) .view_natural(e$values), integer(1)))
  if (kn + vn > room) {
    kn <- min(kn, max(as.integer(0.42 * room), room - vn))
    vn <- room - kn
  }

  line <- function(lead_cells, k, v) {
    cells <- mapply(function(x, n) .view_pad(x, w[[n]], right = n == "rows"),
                    lead_cells, names(w))
    sub("\\s+$", "", paste(c(cells, .view_pad(k, kn), v), collapse = "  "))
  }
  blank <- rep("", length(w))
  out <- c(line(names(w), "applies to", "values"),
           line(strrep("-", w), strrep("-", kn), strrep("-", vn)))
  for (i in seq_along(entries)) {
    k <- .view_cell(entries[[i]]$keys, kn)
    v <- .view_cell(entries[[i]]$values, vn)
    n <- max(1L, length(k), length(v))
    k <- c(k, rep("", n - length(k)))
    v <- c(v, rep("", n - length(v)))
    first <- vapply(lead, function(z) z[i], character(1))
    for (j in seq_len(n)) {
      out <- c(out, line(if (j == 1L) first else blank, k[j], v[j]))
    }
  }
  out
}

# Slot content ---------------------------------------------------------------

# The members of a set where they are few, their number where they are many.
#' @noRd
.view_members <- function(x, label = NULL, max_n = 4L) {
  u <- unique(x)
  u <- as.character(u[!is.na(u)])
  s <- if (length(u) > max_n) {
    sprintf("(%s)", format(length(u), big.mark = ","))
  } else {
    paste(u, collapse = ", ")
  }
  if (is.null(label)) {
    if (length(u) > max_n) paste("comm", s) else s
  } else {
    paste(label, s)
  }
}

#' @noRd
.view_value <- function(x, label) {
  if (is.list(x)) return(sprintf("%s (list)", label))
  if (is.character(x) || is.factor(x) || is.logical(x)) {
    return(.view_members(x, label))
  }
  paste(label, .brief_range(x))
}

# Which columns of a slot locate a value. A constraint, a summand and a cost
# term are keyed by the sets of the model, so there every column but the
# number itself is one.
#' @noRd
.view_is_key <- function(x, sl, cols) {
  if (sl %in% c("units", "defVal", "interpolation")) {
    return(rep(FALSE, length(cols)))
  }
  if (any(vapply(c("constraint", "summand", "costs"),
                 function(k) methods::is(x, k), logical(1)))) {
    return(!cols %in% c("rhs", "value"))
  }
  # `weather` and `group` are both a slot and a set; a set column is never
  # the value of its slot
  cols %in% .VIEW_KEYS
}

# The defaults in force for the columns of one slot, named by column: the
# catalogue's, replaced by the object's own `@defVal`. A column without a
# default is left out.
#' @noRd
.view_default_values <- function(x, sl, cols, overrides = NULL) {
  cls <- class(x)[1]
  cp <- .col_param
  cp <- cp[cp$class == cls & cp$slot == sl & cp$column %in% cols &
             !is.na(cp$defVal), , drop = FALSE]
  val <- stats::setNames(vapply(cp$defVal, format, character(1), digits = 4),
                         cp$column)
  if (!is.null(overrides) && nrow(overrides)) {
    k <- .override_keys_for(cls)
    for (i in which(!is.na(overrides$defVal))) {
      key <- overrides$key[i]
      cc <- k$column[[key]]
      if (!identical(k$slot[[key]], sl) || !cc %in% cols) next
      val[[cc]] <- paste(format(overrides$defVal[i], digits = 4), "(set here)")
    }
  }
  val[intersect(cols, names(val))]
}

#' @noRd
.view_defaults <- function(x, sl, cols, overrides = NULL) {
  val <- .view_default_values(x, sl, cols, overrides)
  if (length(val)) paste(names(val), val) else character(0)
}

#' @noRd
.view_table_entry <- function(x, sl, d, full, show_defaults, overrides) {
  d <- as.data.frame(d)
  set <- vapply(d, function(z) nrow(d) > 0L && any(!is.na(z)), logical(1))
  set <- as.logical(set)
  if (!full && !any(set)) return(NULL)
  cc <- names(d)
  key <- .view_is_key(x, sl, cc)
  # the commodity comes first and unlabelled
  ks <- cc[key & set]
  ks <- c(intersect("comm", ks), setdiff(ks, "comm"))
  keys <- vapply(ks, function(k) {
    .view_members(d[[k]], if (k != "comm") k)
  }, character(1), USE.NAMES = FALSE)
  vals <- vapply(cc[!key & set], function(k) .view_value(d[[k]], k),
                 character(1), USE.NAMES = FALSE)
  keys <- if (length(keys)) list(keys)
  vals <- if (length(vals)) list(vals)
  if (full) {
    keys <- c(keys, .view_labelled("unset", cc[key & !set]))
    vals <- c(vals, .view_labelled("unset", cc[!key & !set]))
  }
  if (show_defaults) {
    vals <- c(vals, .view_labelled(
      "default", .view_defaults(x, sl, cc[!key & !set], overrides)))
  }
  if (full && !ncol(d)) vals <- list("(empty)")
  list(slot = sl, type = "table",
       rows = format(if (ncol(d)) nrow(d) else 0L, big.mark = ","),
       keys = keys, values = vals)
}

#' @noRd
.view_type <- function(v) {
  if (is.list(v)) return("list")
  switch(class(v)[1], character = "chr", numeric = "num", integer = "int",
         logical = "lgl", factor = "fct", class(v)[1])
}

#' @noRd
.view_scalar <- function(v) {
  v <- if (is.factor(v)) as.character(v) else v
  if (!length(v) || all(is.na(v))) return("(empty)")
  if (is.character(v) && !any(nzchar(v[!is.na(v)]))) return("(empty)")
  if (is.numeric(v) && length(v) > 4L) {
    return(sprintf("%s (%d values)", .brief_range(v), length(v)))
  }
  if (length(v) > 6L) {
    v <- c(utils::head(as.character(v), 6), sprintf("... (%d)", length(v)))
  }
  paste(if (is.numeric(v)) vapply(v, format, character(1), digits = 6) else v,
        collapse = ", ")
}

# The class prototype's value of a slot, i.e. what an untouched object holds.
#' @noRd
.view_prototype <- function(x, sl) {
  tryCatch(methods::slot(methods::getClass(class(x)[1])@prototype, sl),
           error = function(e) NULL)
}

#' @noRd
.view_scalar_entry <- function(x, sl, v, full, show_defaults) {
  now <- .view_scalar(v)
  std <- .view_scalar(.view_prototype(x, sl))
  if (!full && (identical(now, std) || identical(now, "(empty)"))) return(NULL)
  vals <- list(now)
  if (show_defaults && !identical(now, std) && !identical(std, "(empty)")) {
    vals <- c(vals, .view_labelled("default", std))
  }
  list(slot = sl, type = .view_type(v), rows = "", keys = NULL, values = vals)
}

# The sets a summand sums over, one item per set; NA means all its members.
#' @noRd
.view_sets <- function(l) {
  if (!length(l)) return(character(0))
  nm <- names(l)
  if (is.null(nm)) nm <- rep("", length(l))
  vapply(seq_along(l), function(i) {
    v <- l[[i]]
    if (is.null(v) || (is.atomic(v) && all(is.na(v)))) {
      return(paste(nm[i], "(all)"))
    }
    if (!is.atomic(v)) return(paste(nm[i], sprintf("(%s)", class(v)[1])))
    .view_members(v, nm[i])
  }, character(1))
}

# A constraint's terms, one entry each.
#' @noRd
.view_terms <- function(lhs) {
  lapply(seq_along(lhs), function(i) {
    s <- lhs[[i]]
    vals <- c(paste(s@variable, collapse = ", "),
              paste("defVal", format(s@defVal)))
    if (nrow(s@mult)) {
      d <- as.data.frame(s@mult)
      vals <- c(vals, if ("value" %in% names(d))
        paste("mult", .brief_range(d$value)) else "mult")
    }
    for (k in c("timeframe", "geoframe", "process_", "classes", "vintage",
                "vintage_", "cluster", "cluster_")) {
      v <- .view_scalar(methods::slot(s, k))
      if (!identical(v, "(empty)")) vals <- c(vals, paste(k, v))
    }
    vals <- c(vals, .summand_groups_text(s))
    list(slot = paste("term", i), type = "term", rows = "",
         keys = .view_labelled("sum over", .view_sets(s@for.sum)),
         values = list(vals))
  })
}

#' @noRd
.view_entries <- function(x, full = FALSE, show_defaults = FALSE,
                          tables = TRUE) {
  overrides <- if (show_defaults) {
    tryCatch(.object_overrides(x), error = function(e) NULL)
  }
  # `units` is the header's for a process; a constraint's `defVal` too
  skip <- .VIEW_IN_HEADER
  if (methods::is(x, "constraint")) skip <- c(skip, "eq", "defVal")
  if (methods::is(x, "summand")) skip <- c(skip, "variable", "defVal")
  out <- list()
  for (sl in methods::slotNames(x)) {
    if (!full && sl %in% skip) next
    v <- tryCatch(methods::slot(x, sl), error = function(e) NULL)
    if (is.null(v)) next
    if (is.data.frame(v)) {
      if (!tables) next
      e <- .view_table_entry(x, sl, v, full, show_defaults, overrides)
    } else if (sl == "lhs") {
      out <- c(out, .view_terms(v))
      next
    } else if (sl %in% c("for.sum", .summand_group_slots)) {
      if (!length(v) && !full) next
      e <- list(slot = sl, type = "list", rows = "",
                keys = if (length(v)) list(.view_sets(v)),
                values = if (!length(v)) list("(empty)"))
    } else if (is.list(v)) {
      if (!full) next
      nm <- names(v)
      e <- list(slot = sl, type = "list", rows = "", keys = NULL,
                values = list(if (!length(v)) "(empty)" else
                  if (is.null(nm)) sprintf("%d entries", length(v)) else nm))
    } else {
      e <- .view_scalar_entry(x, sl, v, full, show_defaults)
    }
    if (!is.null(e)) out <- c(out, list(e))
  }
  out
}

# The header: class and name, the description, the identity facts.
#' @noRd
.view_header <- function(x, width = getOption("width", 80L)) {
  grab <- function(s) {
    v <- tryCatch(as.character(methods::slot(x, s)),
                  error = function(e) character(0))
    v <- v[!is.na(v) & nzchar(v)]
    if (length(v)) v[1] else ""
  }
  nm <- grab(if (methods::is(x, "summand")) "variable" else "name")
  head1 <- sprintf("<%s> %s", class(x)[1], if (nzchar(nm)) nm else "(unnamed)")
  # `cat`, not `cli_text`: cli writes on a connection `capture.output()` and
  # knitr do not see. `style_bold()` returns a string, so the styling stays on
  # stdout and degrades to plain text where colour is off.
  cat(if (.brief_cli()) cli::style_bold(head1) else head1, "\n", sep = "")
  ds <- grab("desc")
  if (nzchar(ds)) cat(strwrap(ds, width = width), sep = "\n")
  bits <- .brief_header_bits(x)
  if (length(bits)) cat(.view_wrap(bits, width, " | "), sep = "\n")
  invisible(NULL)
}

# The renderer ---------------------------------------------------------------

.PRINT_FORMATS <- c("table", "tree", "summary")

#' @noRd
.print_format <- function(format) {
  if (is.character(format) && length(format) == 1L &&
        format %in% .PRINT_FORMATS) return(format)
  stop("`format`, or the option `print_format`, is one of ",
       paste0('"', .PRINT_FORMATS, '"', collapse = ", "), ".", call. = FALSE)
}

#' @noRd
.print_object <- function(x, format = get_option("print_format"),
                          full = FALSE, show_defaults = FALSE,
                          n = .print_rows_default(full),
                          topn = .print_topn_default(), ...) {
  format <- .print_format(format)
  for (k in c("full", "show_defaults")) {
    v <- get(k, inherits = FALSE)
    if (!isTRUE(v) && !isFALSE(v)) {
      stop("`", k, "` is TRUE or FALSE; the rows of the tables are capped ",
           "with `n`.", call. = FALSE)
    }
  }
  object <- x
  # an object stored before a slot existed lacks it
  x <- .upgrade_missing_slots(x)
  if (format == "tree") {
    .print_tree(x, full = full, show_defaults = show_defaults)
    return(invisible(object))
  }
  data <- format == "table"
  .view_header(x)
  entries <- .view_entries(x, full = full, show_defaults = show_defaults,
                           tables = !data)
  # with the tables, the other slots are facts under the header
  if (data) for (e in entries) .print_fact(e)
  own <- tryCatch(x@misc$shared_activity, error = function(e) NULL)
  if (isFALSE(own)) cat("shared activity: off\n")
  if (is.character(own)) {
    cat("shared activity: apart ", paste(own, collapse = ", "), "\n", sep = "")
  }
  shown <- length(entries) > 0L
  if (data) {
    shown <- .print_object_tables(x, full = full, n = n, topn = topn,
                                  show_defaults = show_defaults) || shown
  } else if (shown) {
    cat("\n")
    cat(.view_layout(entries, full = full), sep = "\n")
  }
  if (!shown) cat("(no data)\n")
  invisible(object)
}

# A slot that is not a table, or a term of a constraint, as `name: value`.
#' @noRd
.print_fact <- function(e) {
  val <- unlist(lapply(e$values, function(g) paste(g, collapse = ", ")))
  if (length(val) > 1L) val <- c(val[1], sprintf("(%s)", val[-1]))
  key <- unlist(lapply(e$keys, paste, collapse = "; "))
  txt <- paste(c(if (length(val)) paste(val, collapse = " "), key),
               collapse = "; ")
  cat(strwrap(paste0(e$slot, ": ", txt), exdent = 2L,
              width = getOption("width", 80L) + 1L), sep = "\n")
  invisible(NULL)
}

# Every table of the object, and those of a constraint's terms. Returns
# whether any was printed.
#' @noRd
.print_object_tables <- function(x, full = FALSE, n, topn,
                                 show_defaults = FALSE) {
  overrides <- if (show_defaults) {
    tryCatch(.object_overrides(x), error = function(e) NULL)
  }
  shown <- FALSE
  for (sl in methods::slotNames(x)) {
    d <- tryCatch(methods::slot(x, sl), error = function(e) NULL)
    if (is.data.frame(d)) {
      def <- if (show_defaults) {
        unset <- names(d)[!.table_used(d)]
        .view_defaults(x, sl, unset, overrides)
      }
      shown <- .print_table(d, sl, n = n, topn = topn, full = full,
                            defaults = def) || shown
    } else if (sl == "lhs") {
      for (i in seq_along(d)) {
        m <- d[[i]]@mult
        if (!ncol(m)) next
        shown <- .print_table(m, paste("term", i, "mult"), n = n, topn = topn,
                              full = full) || shown
      }
    }
  }
  shown
}

# The classes the console serves. Registered one by one rather than in a
# loop: a loop works under `load_all()` but relies on the method table being
# captured into the installed package's lazy-load database, which is not
# worth betting the console on.
#
# `calendar` and `config` keep a `print` of their own, so their `show`
# forwards to it.

#' @method show technology
#' @export
setMethod("show", "technology", function(object) .print_object(object))

#' @method show storage
#' @export
setMethod("show", "storage", function(object) .print_object(object))

#' @method show supply
#' @export
setMethod("show", "supply", function(object) .print_object(object))

#' @method show demand
#' @export
setMethod("show", "demand", function(object) .print_object(object))

#' @method show import
#' @export
setMethod("show", "import", function(object) .print_object(object))

#' @method show export
#' @export
setMethod("show", "export", function(object) .print_object(object))

#' @method show trade
#' @export
setMethod("show", "trade", function(object) .print_object(object))

#' @method show weather
#' @export
setMethod("show", "weather", function(object) .print_object(object))

#' @method show tax
#' @export
setMethod("show", "tax", function(object) .print_object(object))

#' @method show subsidy
#' @export
setMethod("show", "subsidy", function(object) .print_object(object))

#' @method show costs
#' @export
setMethod("show", "costs", function(object) .print_object(object))

#' @method show horizon
#' @export
setMethod("show", "horizon", function(object) .print_object(object))

#' @method show calendar
#' @export
setMethod("show", "calendar", function(object) print(object))

#' @method show commodity
#' @export
setMethod("show", "commodity", function(object) .print_object(object))

#' @method show config
#' @export
setMethod("show", "config", function(object) print(object))

#' @method show constraint
#' @export
setMethod("show", "constraint", function(object) .print_object(object))

#' @method show summand
#' @export
setMethod("show", "summand", function(object) .print_object(object))
