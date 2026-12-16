# What the console shows ##################################################### #
#
# Typing an object at the prompt calls `show()`, NOT `print()`. Before this
# file only `model`, `repository` and `scenario` defined one, so every other
# class fell through to R's default S4 slot dump -- and the package's dozen
# `print.*` methods were unreachable at the prompt. Measured: a calendar whose
# own `print` gives 4 lines dumped 534 (and 1,646 for `d365_h24`), a
# technology 162 against 103, a weather object 20,052.
#
# The three verbs, kept apart:
#
#   show(x)   the compact summary below: what the slots carry, not their rows.
#             Bounded by construction -- no slot ever prints a row, so a
#             148,920-row weather series is four lines.
#   print(x)  the tables (see R/print.R), head and tail in the data.table
#             manner, `n = Inf` to dump everything.
#   tree(x)   the structure, every slot including the empty ones.
#
# The summary is CLASS-AGNOSTIC: it reads the slots, so one function serves
# technology, storage, supply, demand, trade, weather and the rest, including
# the twelve classes that had no method of their own.

# Columns that say WHERE a value applies rather than what it is. They are
# never listed as values; they appear in the `over` clause with their member
# counts, which is what tells the reader the shape of the table.
#' @noRd
.BRIEF_DIMS <- c("vintage", "cluster", "region", "year", "timeslice", "comm",
                 "acomm", "comm2", "weather", "src", "dst", "slice", "unit",
                 "transform", "group", "tier", "desc", "order", "type",
                 "parameter", "variable", "label", "name", "commodity")

# Slots the header already covers, or that carry no information for a reader.
#' @noRd
.BRIEF_SKIP <- c("name", "desc", "units", "misc", "defVal", "interpolation",
                 "vintage", "cluster", "region", "cap2act")

# The value columns of a table: everything that is not a dimension and is not
# entirely NA. Dropping all-NA columns is the single biggest saving on a
# process -- `technology@ceff` carries 16 columns of which two hold numbers.
#' @noRd
.brief_values <- function(d) {
  cc <- setdiff(names(d), .BRIEF_DIMS)
  cc[vapply(d[cc], function(x) any(!is.na(x)), logical(1))]
}

# The dimensions that actually vary, with how many members each has.
#' @noRd
.brief_over <- function(d) {
  cc <- intersect(.BRIEF_DIMS, names(d))
  n <- vapply(cc, function(k) length(unique(d[[k]][!is.na(d[[k]])])),
              integer(1))
  cc <- cc[n > 1L]
  if (!length(cc)) return("")
  paste(sprintf("%s(%d)", cc, n[cc]), collapse = " x ")
}

# A value column as one number or a range, at reader precision.
#' @noRd
.brief_range <- function(x) {
  if (is.character(x) || is.factor(x)) {
    u <- unique(as.character(x[!is.na(x)]))
    if (!length(u)) return("")
    return(paste(utils::head(u, 3), collapse = ","))
  }
  v <- suppressWarnings(as.numeric(x))
  v <- v[is.finite(v)]
  if (!length(v)) return("")
  if (length(unique(v)) == 1L) return(format(v[1], digits = 4))
  paste0(format(min(v), digits = 4), "-", format(max(v), digits = 4))
}

# One line for one slot. A single row, or a couple of rows with one or two
# value columns, print inline; anything larger is summarised by its row count,
# its value columns and the dimensions it spans.
#' @noRd
.brief_slot <- function(d, nm) {
  v <- .brief_values(d)
  if (!length(v)) return(NULL)
  pairs <- paste(sprintf("%s %s", v,
                         vapply(v, function(k) .brief_range(d[[k]]),
                                character(1))), collapse = "  ")
  body <- if (nrow(d) == 1L) {
    pairs
  } else if (nrow(d) <= 3L && length(v) <= 2L) {
    paste0(pairs, "   [", nrow(d), " rows]")
  } else {
    over <- .brief_over(d)
    sprintf("%s rows   %s%s", format(nrow(d), big.mark = ","), pairs,
            if (nzchar(over)) paste0("   over ", over) else "")
  }
  sprintf("  %-10s %s", nm, body)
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
                              paste(utils::head(u, 3), collapse = ",")))
    }
  }
  un <- tryCatch(methods::slot(x, "units"), error = function(e) NULL)
  if (is.data.frame(un) && nrow(un)) {
    u <- unlist(un[1, ], use.names = FALSE)
    u <- unique(u[!is.na(u)])
    if (length(u)) bits <- c(bits, paste(u, collapse = " / "))
  }
  c2a <- tryCatch(methods::slot(x, "cap2act"), error = function(e) NULL)
  if (length(c2a) == 1L && !is.na(c2a) && nzchar(as.character(c2a))) {
    bits <- c(bits, paste("cap2act", c2a))
  }
  bits
}

# The header both `show()` and `print()` open with: `<class> NAME -- desc`,
# then the identity facts.
#' @noRd
.brief_header <- function(x) {
  cl <- class(x)[1]
  nm <- tryCatch(methods::slot(x, "name"), error = function(e) character(0))
  ds <- tryCatch(methods::slot(x, "desc"), error = function(e) character(0))
  head1 <- sprintf("<%s> %s", cl, if (length(nm)) nm[1] else "(unnamed)")
  if (length(ds) && nzchar(ds[1])) {
    # one line, whatever the description: a horizon's runs to 80 characters
    # and wrapped the header in two
    d1 <- ds[1]
    room <- max(20L, 78L - nchar(head1) - 4L)
    if (nchar(d1) > room) d1 <- paste0(substr(d1, 1L, room - 1L), "…")
    head1 <- paste0(head1, " -- ", d1)
  }
  # `cat`, not `cli_text`: cli writes on a connection `capture.output()` does
  # not see, so the header went missing from tests, knitr chunks and reports.
  # `style_bold()` returns a string, so the styling survives on stdout and
  # degrades to plain text where colour is off.
  cat(if (.brief_cli()) cli::style_bold(head1) else head1, "\n", sep = "")
  bits <- .brief_header_bits(x)
  if (length(bits)) cat("  ", paste(bits, collapse = " | "), "\n", sep = "")
  invisible(NULL)
}

#' A one-screen summary of what an object carries
#'
#' @description
#' What the console prints for an energyRt object. It states which slots carry
#' data, which columns inside them hold values, over which dimensions and in
#' what range -- and never prints a row, so the output is bounded whatever the
#' object's size.
#'
#' @details
#' Use [print()] for the tables and `tree()` for the structure including empty
#' slots.
#'
#' @param x the object.
#' @return `x`, invisibly; called for the side effect.
#' @noRd
.brief_show <- function(x) {
  .brief_header(x)

  lines <- character(0)
  for (sl in methods::slotNames(x)) {
    if (sl %in% .BRIEF_SKIP) next
    d <- tryCatch(methods::slot(x, sl), error = function(e) NULL)
    if (!is.data.frame(d) || !nrow(d)) next
    l <- .brief_slot(as.data.frame(d), sl)
    if (!is.null(l)) lines <- c(lines, l)
  }
  own <- tryCatch(x@misc$shared_activity, error = function(e) NULL)
  if (isFALSE(own)) lines <- c(lines, "  shared activity: off")
  if (is.character(own)) {
    lines <- c(lines, paste0("  shared activity: apart ", paste(own, collapse = ", ")))
  }
  if (length(lines)) {
    cat("\n")
    cat(lines, sep = "\n")
    cat("\n")
  } else {
    cat("  (no data)\n")
  }
  invisible(x)
}

# cli is used for emphasis only, and only where it degrades: a non-TTY gets
# the same text without the escapes.
#' @noRd
.brief_cli <- function() {
  isTRUE(getOption("energyRt.show_cli", TRUE)) &&
    requireNamespace("cli", quietly = TRUE)
}

# The classes the console serves. Registered one by one rather than in a
# loop: a loop works under `load_all()` but relies on the method table being
# captured into the installed package's lazy-load database, which is not
# worth betting the console on.
#
# `calendar`, `commodity`, `config`, `constraint` and `summand` keep their own
# compact `print`, which is already the right brief form, so their `show`
# forwards to it. Everything else gets the class-agnostic summary.

#' @method show technology
#' @export
setMethod("show", "technology", function(object) .brief_show(object))

#' @method show storage
#' @export
setMethod("show", "storage", function(object) .brief_show(object))

#' @method show supply
#' @export
setMethod("show", "supply", function(object) .brief_show(object))

#' @method show demand
#' @export
setMethod("show", "demand", function(object) .brief_show(object))

#' @method show import
#' @export
setMethod("show", "import", function(object) .brief_show(object))

#' @method show export
#' @export
setMethod("show", "export", function(object) .brief_show(object))

#' @method show trade
#' @export
setMethod("show", "trade", function(object) .brief_show(object))

#' @method show weather
#' @export
setMethod("show", "weather", function(object) .brief_show(object))

#' @method show tax
#' @export
setMethod("show", "tax", function(object) .brief_show(object))

#' @method show subsidy
#' @export
setMethod("show", "subsidy", function(object) .brief_show(object))

#' @method show costs
#' @export
setMethod("show", "costs", function(object) .brief_show(object))

#' @method show horizon
#' @export
setMethod("show", "horizon", function(object) .brief_show(object))

#' @method show calendar
#' @export
setMethod("show", "calendar", function(object) print(object))

#' @method show commodity
#' @export
setMethod("show", "commodity", function(object) print(object))

#' @method show config
#' @export
setMethod("show", "config", function(object) print(object))

#' @method show constraint
#' @export
setMethod("show", "constraint", function(object) print(object))

#' @method show summand
#' @export
setMethod("show", "summand", function(object) print(object))
