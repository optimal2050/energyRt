# The tables ################################################################ #
#
# `print(x)` is the full view: every slot that carries data, printed as a
# table. It is the counterpart of `show()` (R/show.R), which summarises and
# never prints a row, and of `tree()`, which shows the structure including the
# empty slots.
#
# Rows are capped the way data.table caps them -- the head, a `---` rule, the
# tail -- because a weather series is 148,920 rows and a demand 105,120, and
# the point of `print` is to see the numbers, not to fill the console. The
# style is data.table's own: `print.data.table()` takes `nrows` and `topn`, so
# the layout is delegated rather than reimplemented, and it matches what a
# user sees everywhere else in the package.
#
#   print(x)              head and tail of each table
#   print(x, n = Inf)     every row of every table
#   print(x, n = 60)      up to 60 rows in full, then head and tail
#
# All-NA columns are dropped, as `show()` does and as `print.commodity()`
# already did: `technology@ceff` declares 16 columns of which two carry
# numbers, and printing the empty fourteen wrapped every slot over four lines.

#' @noRd
.print_rows_default <- function() {
  as.integer(getOption("energyRt.print_rows", 20L))
}

#' @noRd
.print_topn_default <- function() {
  as.integer(getOption("energyRt.print_topn", 5L))
}

# One slot's table: the name and shape, then the rows.
#' @noRd
.print_table <- function(d, nm, n = .print_rows_default(),
                         topn = .print_topn_default()) {
  d <- as.data.frame(d)
  if (!nrow(d)) return(invisible(NULL))
  keep <- names(d)[vapply(d, function(x) any(!is.na(x)), logical(1))]
  if (!length(keep)) return(invisible(NULL))
  dropped <- ncol(d) - length(keep)
  cat(sprintf("\n%s  [%s x %d%s]\n", nm, format(nrow(d), big.mark = ","),
              length(keep),
              if (dropped > 0) sprintf(", %d empty column%s hidden", dropped,
                                       if (dropped > 1) "s" else "") else ""))
  dt <- data.table::as.data.table(d[, keep, drop = FALSE])
  if (is.finite(n)) {
    print(dt, nrows = n, topn = topn, class = FALSE)
  } else {
    print(dt, nrows = nrow(dt), topn = nrow(dt), class = FALSE)
  }
  invisible(NULL)
}

# The full view, class-agnostic: the same header `show()` prints, then every
# non-empty slot as a table.
#' @noRd
.full_print <- function(x, n = .print_rows_default(),
                        topn = .print_topn_default()) {
  .brief_header(x)
  any_table <- FALSE
  for (sl in methods::slotNames(x)) {
    if (sl %in% c("name", "desc", "misc", "defVal", "interpolation")) next
    d <- tryCatch(methods::slot(x, sl), error = function(e) NULL)
    if (!is.data.frame(d) || !nrow(d)) next
    any_table <- TRUE
    .print_table(d, sl, n = n, topn = topn)
  }
  if (!any_table) cat("  (no data)\n")
  invisible(x)
}

# The classes whose `print` is the full table view.

#' @method print technology
#' @rdname print
#' @export
print.technology <- function(x, n = .print_rows_default(),
                      topn = .print_topn_default(), ...) {
  .full_print(x, n = n, topn = topn)
}

#' @method print storage
#' @rdname print
#' @export
print.storage <- function(x, n = .print_rows_default(),
                      topn = .print_topn_default(), ...) {
  .full_print(x, n = n, topn = topn)
}

#' @method print supply
#' @rdname print
#' @export
print.supply <- function(x, n = .print_rows_default(),
                      topn = .print_topn_default(), ...) {
  .full_print(x, n = n, topn = topn)
}

#' @method print demand
#' @rdname print
#' @export
print.demand <- function(x, n = .print_rows_default(),
                      topn = .print_topn_default(), ...) {
  .full_print(x, n = n, topn = topn)
}

#' @method print import
#' @rdname print
#' @export
print.import <- function(x, n = .print_rows_default(),
                      topn = .print_topn_default(), ...) {
  .full_print(x, n = n, topn = topn)
}

#' @method print export
#' @rdname print
#' @export
print.export <- function(x, n = .print_rows_default(),
                      topn = .print_topn_default(), ...) {
  .full_print(x, n = n, topn = topn)
}

#' @method print trade
#' @rdname print
#' @export
print.trade <- function(x, n = .print_rows_default(),
                      topn = .print_topn_default(), ...) {
  .full_print(x, n = n, topn = topn)
}

#' @method print weather
#' @rdname print
#' @export
print.weather <- function(x, n = .print_rows_default(),
                      topn = .print_topn_default(), ...) {
  .full_print(x, n = n, topn = topn)
}

#' @method print tax
#' @rdname print
#' @export
print.tax <- function(x, n = .print_rows_default(),
                      topn = .print_topn_default(), ...) {
  .full_print(x, n = n, topn = topn)
}

#' @method print subsidy
#' @rdname print
#' @export
print.subsidy <- function(x, n = .print_rows_default(),
                      topn = .print_topn_default(), ...) {
  .full_print(x, n = n, topn = topn)
}

#' @method print costs
#' @rdname print
#' @export
print.costs <- function(x, n = .print_rows_default(),
                      topn = .print_topn_default(), ...) {
  .full_print(x, n = n, topn = topn)
}

#' @method print horizon
#' @rdname print
#' @export
print.horizon <- function(x, n = .print_rows_default(),
                      topn = .print_topn_default(), ...) {
  .full_print(x, n = n, topn = topn)
}

