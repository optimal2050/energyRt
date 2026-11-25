# The structure ############################################################# #
#
# `object_tree(x)` answers "what can this object carry, and what does it carry
# now" -- every slot, INCLUDING the empty ones, which is what makes it a map
# of the class rather than a view of the data. It completes the trio:
#
#   show(x)          a one-screen summary; slots that carry data, no rows
#   print(x)         the tables, head and tail
#   object_tree(x)   the structure, every slot, no rows
#
# The shape follows the sibling packages -- `timescales::calendar_tree()` and
# `geoscales::geoscale_tree()` -- so the three read alike: a header, then one
# box-drawn line per slot carrying its type, its dimensions and a note, with
# the columns nested one level under a table.
#
# The name: `calendar_tree()` and `geoscale_tree()` are suffixed because each
# of those packages has one class. energyRt has two dozen, so this is one
# generic over all of them, and `object` is what the package's conventions
# call the first argument of every verb.

#' @noRd
.TREE_MID <- "├─ "   # |-
#' @noRd
.TREE_END <- "└─ "   # L-
#' @noRd
.TREE_BAR <- "│  "        # |
#' @noRd
.TREE_SUB_MID <- "├─ "
#' @noRd
.TREE_SUB_END <- "└─ "

# The type and extent of whatever a slot holds.
#' @noRd
.tree_type <- function(v) {
  if (is.data.frame(v)) {
    return(sprintf("data.frame [%s x %d]", format(nrow(v), big.mark = ","),
                   ncol(v)))
  }
  if (is.list(v)) return(sprintf("list [%d]", length(v)))
  cls <- switch(class(v)[1], character = "chr", numeric = "num",
                integer = "int", logical = "lgl", class(v)[1])
  sprintf("%s [%d]", cls, length(v))
}

# What a non-table slot shows: its value, where that is short enough to be
# worth reading.
#' @noRd
.tree_scalar <- function(v) {
  if (is.list(v) || is.data.frame(v)) return("")
  if (!length(v)) return("")
  s <- paste(utils::head(as.character(v), 4), collapse = ", ")
  if (length(v) > 4) s <- paste0(s, ", …")
  if (nchar(s) > 46) s <- paste0(substr(s, 1L, 45L), "…")
  s
}

# One column of a table: whether it locates a value or is one, and a compact
# reading of what it holds.
#' @noRd
.tree_column <- function(d, k) {
  x <- d[[k]]
  is_dim <- k %in% .BRIEF_DIMS
  if (all(is.na(x))) return(list(tag = if (is_dim) "dim" else "val",
                                 note = "empty"))
  if (is_dim) {
    u <- unique(as.character(x[!is.na(x)]))
    note <- if (length(u) > 4) sprintf("%d members", length(u)) else
      paste(u, collapse = ", ")
    return(list(tag = "dim", note = note))
  }
  list(tag = "val", note = .brief_range(x))
}

#' The structure of an energyRt object
#'
#' @description
#' Every slot of an object, including the empty ones, with its type, its
#' extent and what it holds -- a map of what the class can carry and what this
#' instance does. No rows are printed, whatever the object's size.
#'
#' @details
#' One of three views, each with its own job:
#'
#' * `show(x)`, which is what the console prints: a one-screen summary of the
#'   slots that carry data.
#' * [print()], which prints the tables, head and tail, with `n = Inf` to dump
#'   them in full.
#' * `object_tree(x)`, the structure, which is this.
#'
#' The layout follows `timescales::calendar_tree()` and
#' `geoscales::geoscale_tree()`, so the three packages read alike.
#'
#' @param object an energyRt object.
#' @param empty logical, show the slots that carry nothing. `TRUE` by default:
#'   the empty slots are what tell a reader what the class accepts.
#' @param ... unused, for the generic.
#'
#' @return A character vector of class `en_tree`, printed one line per slot.
#' @examples
#' tech <- newTechnology("ECOAL", input = data.frame(comm = "COA"),
#'                       output = data.frame(comm = "ELC"))
#' object_tree(tech)
#' object_tree(tech, empty = FALSE)
#' @family reporting
#' @export
object_tree <- function(object, empty = TRUE, ...) {
  if (!isS4(object)) {
    stop("object_tree() describes an energyRt object; got ",
         class(object)[1], ".", call. = FALSE)
  }
  nm <- tryCatch(methods::slot(object, "name"), error = function(e) NULL)
  head1 <- sprintf("<%s> %s", class(object)[1],
                   if (length(nm)) nm[1] else "(unnamed)")

  sl <- methods::slotNames(object)
  keep <- sl
  if (!isTRUE(empty)) {
    keep <- sl[vapply(sl, function(s) {
      v <- tryCatch(methods::slot(object, s), error = function(e) NULL)
      # `[1 x 0]` is what `defVal` and `interpolation` look like: a row and
      # no columns carries nothing
      if (is.data.frame(v)) return(nrow(v) > 0L && ncol(v) > 0L)
      length(v) > 0L
    }, logical(1))]
  }
  if (!length(keep)) return(structure(head1, class = c("en_tree",
                                                       "character")))

  wid <- max(nchar(keep))
  # one width for every nested column name, so the dim/val tags line up down
  # the whole tree rather than jumping per slot
  cw <- 0L
  for (s in keep) {
    v <- tryCatch(methods::slot(object, s), error = function(e) NULL)
    if (!is.data.frame(v) || !nrow(v) || !ncol(v)) next
    cc <- names(v)[vapply(v, function(z) any(!is.na(z)), logical(1))]
    if (length(cc)) cw <- max(cw, max(nchar(cc)))
  }
  out <- head1
  for (i in seq_along(keep)) {
    s <- keep[i]
    last <- i == length(keep)
    v <- tryCatch(methods::slot(object, s), error = function(e) NULL)
    note <- if (is.data.frame(v)) {
      if (!nrow(v)) {
        # an empty table's COLUMNS are the information: they say what may be
        # declared here
        cc <- names(v)
        paste0("empty: ", paste(utils::head(cc, 5), collapse = ", "),
               if (length(cc) > 5) ", …" else "")
      } else ""
    } else .tree_scalar(v)
    out <- c(out, sprintf("%s%-*s %-22s %s",
                          if (last) .TREE_END else .TREE_MID,
                          wid, s, .tree_type(v), note))
    if (!is.data.frame(v) || !nrow(v)) next
    cc <- names(v)
    # a column that is entirely NA in a non-empty table says nothing
    cc <- cc[vapply(v, function(x) any(!is.na(x)), logical(1))]
    if (!length(cc)) next
    for (j in seq_along(cc)) {
      d <- .tree_column(as.data.frame(v), cc[j])
      out <- c(out, sprintf("%s%s%-*s %-5s %s",
                            if (last) "   " else .TREE_BAR,
                            if (j == length(cc)) .TREE_SUB_END else
                              .TREE_SUB_MID,
                            cw, cc[j], d$tag, d$note))
    }
  }
  structure(out, class = c("en_tree", "character"))
}

#' @method print en_tree
#' @export
print.en_tree <- function(x, ...) {
  y <- unclass(x)
  if (length(y) && .brief_cli()) y[1] <- cli::style_bold(y[1])
  # `writeLines`, not `cat(sep=)` plus a terminator: that pair emitted
  # one line more than the tree has entries
  writeLines(y)
  invisible(x)
}
