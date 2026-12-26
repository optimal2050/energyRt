# The tables ################################################################ #
#
# Every slot that carries data, printed as a table: the columns in use, the
# first and last rows, and the names of the unused columns below it.
#
# Rows are capped the way data.table caps them -- the head, a `---` rule, the
# tail -- because a weather series is 148,920 rows and a demand 105,120, and
# the point is to see the numbers, not to fill the console. The style is
# data.table's own: `print.data.table()` takes `nrows` and `topn`, so the
# layout is delegated rather than reimplemented, and it matches what a user
# sees everywhere else in the package.
#
#   print(x)               5 first and 5 last rows of a table above 10 rows
#   print(x, n = 60)       up to 60 rows in full, then head and tail
#   print(x, n = Inf)      every row of every table
#   print(x, full = TRUE)  every slot and column, up to 100 rows in full
#
# All-NA columns are dropped unless `full = TRUE`: `technology@ceff` declares
# 16 columns of which two carry numbers, and printing the empty fourteen
# wraps every slot over four lines.

#' @noRd
.print_rows_default <- function(full = FALSE) {
  n <- getOption("energyRt.print_rows", 10L)
  if (full) max(100, n) else n
}

#' @noRd
.print_topn_default <- function() {
  as.integer(getOption("energyRt.print_topn", 5L))
}

# Which columns of a table hold at least one value.
#' @noRd
.table_used <- function(d) {
  vapply(as.data.frame(d), function(z) length(z) > 0L && any(!is.na(z)),
         logical(1), USE.NAMES = FALSE)
}

# One slot's table: its name and the shape of the slot, the rows, then the
# names of the columns not printed and, on request, the defaults that apply.
# Returns whether anything was printed.
#' @noRd
.print_table <- function(d, nm, n = .print_rows_default(full),
                         topn = .print_topn_default(), full = FALSE,
                         defaults = NULL) {
  d <- as.data.frame(d)
  used <- .table_used(d)
  if (!full && !any(used)) return(FALSE)
  head1 <- if (ncol(d)) {
    sprintf("%s  [%s x %d]", nm, format(nrow(d), big.mark = ","), ncol(d))
  } else {
    paste0(nm, "  (empty)")
  }
  cat("\n", if (.brief_cli()) cli::style_bold(head1) else head1, "\n", sep = "")
  keep <- if (full && nrow(d)) rep(TRUE, ncol(d)) else used
  if (any(keep)) {
    dt <- data.table::as.data.table(d[, keep, drop = FALSE])
    # `print.data.table()` cuts at `topn` whenever it is given, whatever
    # `nrows` says, so it is passed only for a table above the cap
    if (nrow(dt) > n) {
      print(dt, nrows = n, topn = topn, class = FALSE)
    } else {
      print(dt, nrows = Inf, class = FALSE)
    }
  }
  .print_names("unused", names(d)[!keep])
  .print_names("defaults", defaults)
  TRUE
}

# `label: a, b, c`, broken between items.
#' @noRd
.print_names <- function(label, items) {
  if (!length(items)) return(invisible(NULL))
  k <- length(items)
  items[-k] <- paste0(items[-k], ",")
  items[1] <- paste0(label, ": ", items[1])
  l <- .view_wrap(items, getOption("width", 80L) - 2L, sep = " ")
  l[-1] <- paste0("  ", l[-1])
  cat(l, sep = "\n")
  invisible(NULL)
}

# The `print` methods. The arguments are documented in R/print.R.

#' @method print technology
#' @rdname print
#' @export
print.technology <- function(x, format = get_option("print_format"),
                             full = FALSE, show_defaults = FALSE,
                             n = .print_rows_default(full),
                             topn = .print_topn_default(), ...) {
  .print_object(x, format = format, full = full,
                show_defaults = show_defaults, n = n, topn = topn)
}

#' @method print storage
#' @rdname print
#' @export
print.storage <- function(x, format = get_option("print_format"),
                          full = FALSE, show_defaults = FALSE,
                          n = .print_rows_default(full),
                          topn = .print_topn_default(), ...) {
  .print_object(x, format = format, full = full,
                show_defaults = show_defaults, n = n, topn = topn)
}

#' @method print supply
#' @rdname print
#' @export
print.supply <- function(x, format = get_option("print_format"),
                         full = FALSE, show_defaults = FALSE,
                         n = .print_rows_default(full),
                         topn = .print_topn_default(), ...) {
  .print_object(x, format = format, full = full,
                show_defaults = show_defaults, n = n, topn = topn)
}

#' @method print demand
#' @rdname print
#' @export
print.demand <- function(x, format = get_option("print_format"),
                         full = FALSE, show_defaults = FALSE,
                         n = .print_rows_default(full),
                         topn = .print_topn_default(), ...) {
  .print_object(x, format = format, full = full,
                show_defaults = show_defaults, n = n, topn = topn)
}

#' @method print import
#' @rdname print
#' @export
print.import <- function(x, format = get_option("print_format"),
                         full = FALSE, show_defaults = FALSE,
                         n = .print_rows_default(full),
                         topn = .print_topn_default(), ...) {
  .print_object(x, format = format, full = full,
                show_defaults = show_defaults, n = n, topn = topn)
}

#' @method print export
#' @rdname print
#' @export
print.export <- function(x, format = get_option("print_format"),
                         full = FALSE, show_defaults = FALSE,
                         n = .print_rows_default(full),
                         topn = .print_topn_default(), ...) {
  .print_object(x, format = format, full = full,
                show_defaults = show_defaults, n = n, topn = topn)
}

#' @method print trade
#' @rdname print
#' @export
print.trade <- function(x, format = get_option("print_format"),
                        full = FALSE, show_defaults = FALSE,
                        n = .print_rows_default(full),
                        topn = .print_topn_default(), ...) {
  .print_object(x, format = format, full = full,
                show_defaults = show_defaults, n = n, topn = topn)
}

#' @method print weather
#' @rdname print
#' @export
print.weather <- function(x, format = get_option("print_format"),
                          full = FALSE, show_defaults = FALSE,
                          n = .print_rows_default(full),
                          topn = .print_topn_default(), ...) {
  .print_object(x, format = format, full = full,
                show_defaults = show_defaults, n = n, topn = topn)
}

#' @method print tax
#' @rdname print
#' @export
print.tax <- function(x, format = get_option("print_format"),
                      full = FALSE, show_defaults = FALSE,
                      n = .print_rows_default(full),
                      topn = .print_topn_default(), ...) {
  .print_object(x, format = format, full = full,
                show_defaults = show_defaults, n = n, topn = topn)
}

#' @method print subsidy
#' @rdname print
#' @export
print.subsidy <- function(x, format = get_option("print_format"),
                          full = FALSE, show_defaults = FALSE,
                          n = .print_rows_default(full),
                          topn = .print_topn_default(), ...) {
  .print_object(x, format = format, full = full,
                show_defaults = show_defaults, n = n, topn = topn)
}

#' @method print costs
#' @rdname print
#' @export
print.costs <- function(x, format = get_option("print_format"),
                        full = FALSE, show_defaults = FALSE,
                        n = .print_rows_default(full),
                        topn = .print_topn_default(), ...) {
  .print_object(x, format = format, full = full,
                show_defaults = show_defaults, n = n, topn = topn)
}

#' @method print horizon
#' @rdname print
#' @export
print.horizon <- function(x, format = get_option("print_format"),
                          full = FALSE, show_defaults = FALSE,
                          n = .print_rows_default(full),
                          topn = .print_topn_default(), ...) {
  .print_object(x, format = format, full = full,
                show_defaults = show_defaults, n = n, topn = topn)
}

#' @method print commodity
#' @rdname print
#' @export
print.commodity <- function(x, format = get_option("print_format"),
                            full = FALSE, show_defaults = FALSE,
                            n = .print_rows_default(full),
                            topn = .print_topn_default(), ...) {
  .print_object(x, format = format, full = full,
                show_defaults = show_defaults, n = n, topn = topn)
}

#' @method print constraint
#' @rdname print
#' @export
print.constraint <- function(x, format = get_option("print_format"),
                             full = FALSE, show_defaults = FALSE,
                             n = .print_rows_default(full),
                             topn = .print_topn_default(), ...) {
  .print_object(x, format = format, full = full,
                show_defaults = show_defaults, n = n, topn = topn)
}

#' @method print summand
#' @rdname print
#' @export
print.summand <- function(x, format = get_option("print_format"),
                          full = FALSE, show_defaults = FALSE,
                          n = .print_rows_default(full),
                          topn = .print_topn_default(), ...) {
  .print_object(x, format = format, full = full,
                show_defaults = show_defaults, n = n, topn = topn)
}
