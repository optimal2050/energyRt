# The structure ############################################################# #
#
# `object_tree(x)` answers "what can this object carry, and what does it carry
# now" -- every slot, INCLUDING the empty ones, which is what makes it a map
# of the class rather than a view of the data. It completes the set:
#
#   show(x), print(x)       the tables that carry data, head and tail
#   print(x, full = TRUE)   every slot, the tables with every column
#   print(x, format = "tree")  the slots and columns that carry data, as a tree
#   object_tree(x)          the structure as an object, every slot, no rows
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
#' [print()] is the view for reading: `print(x)` shows the tables that carry
#' data, `print(x, full = TRUE)` every slot and column and
#' `print(x, format = "tree")` a tree of what the object holds.
#' `object_tree(x)` returns the structure as a character vector, with the
#' columns nested under their slot.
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
#' tech <- newTechnology("ECOAL",
#'                       input = data.frame(comm = "COA", unit = "PJ"),
#'                       output = data.frame(comm = "ELC", unit = "GWh"),
#'                       units = data.frame(capacity = "GW", activity = "GWh"),
#'                       ceff = data.frame(comm = "COA", cinp2use = 0.4 * 277.8),
#'                       cap2act = 8760)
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

# The tree format of `print()` -----------------------------------------------
#
# Laid out as `lobstr::tree()`, which shows an S4 object by its class alone:
# `name<type>: values`, types grey and values blue. A node is a list of
# `label`, `type`, `value` (a vector of items) and `children`.

#' @noRd
.tree_paint <- function(x, colour) {
  if (!.brief_cli() || !nzchar(x)) return(x)
  as.character(switch(colour, value = cli::col_blue(x),
                      muted = cli::col_grey(x), title = cli::style_bold(x)))
}

# The distinct values where they are few; past that a range for numbers, and
# the first ones with their number for text.
#' @noRd
.tree_values <- function(v, max_n = 5L) {
  if (is.list(v)) return(character(0))
  if (is.factor(v)) v <- as.character(v)
  u <- unique(v[!is.na(v)])
  k <- length(u)
  if (!k) return(character(0))
  if (is.numeric(u)) {
    if (k > max_n) return(.brief_range(u))
    return(vapply(u, format, character(1), digits = 6))
  }
  s <- utils::head(as.character(u), if (k > max_n) 3L else k)
  if (is.character(u)) s <- paste0('"', s, '"')
  if (k > max_n) {
    s <- c(s, sprintf("... (%s distinct)", format(k, big.mark = ",")))
  }
  s
}

#' @noRd
.tree_table <- function(d, label, full = FALSE, defaults = NULL) {
  d <- as.data.frame(d)
  used <- .table_used(d)
  show <- used | full | names(d) %in% names(defaults)
  list(label = label,
       type = sprintf("table [%s x %d]",
                      format(if (ncol(d)) nrow(d) else 0L, big.mark = ","),
                      ncol(d)),
       children = lapply(which(show), function(j) {
         k <- names(d)[j]
         note <- if (used[j]) NULL else if (k %in% names(defaults)) {
           paste("default", defaults[[k]])
         } else "unused"
         list(label = k, type = .view_type(d[[j]]),
              value = .tree_values(d[[j]]), note = note)
       }))
}

# Anything inside a list slot: a term of a constraint, an entry of `misc`.
#' @noRd
.tree_element <- function(v, label, full = FALSE, depth = 1L) {
  if (isS4(v)) {
    return(list(label = label, type = class(v)[1],
                children = if (depth < 6L)
                  .tree_nodes(v, full = full, depth = depth + 1L)))
  }
  if (is.data.frame(v)) return(.tree_table(v, label, full = full))
  if (is.list(v)) {
    nm <- names(v)
    if (is.null(nm)) nm <- rep("", length(v))
    nm[!nzchar(nm)] <- as.character(seq_along(v))[!nzchar(nm)]
    return(list(label = label, type = sprintf("list [%d]", length(v)),
                children = if (depth < 6L) lapply(seq_along(v), function(i) {
                  .tree_element(v[[i]], nm[i], full, depth + 1L)
                })))
  }
  if (is.null(v) || !is.atomic(v)) {
    return(list(label = label, type = class(v)[1]))
  }
  val <- .tree_values(v)
  list(label = label, type = .view_type(v), value = val,
       note = if (!length(val)) if (length(v)) "all" else "empty")
}

# The slots of an object as nodes. `hide` names what the root line states.
#' @noRd
.tree_nodes <- function(x, full = FALSE, show_defaults = FALSE,
                        hide = character(0), depth = 0L) {
  overrides <- if (show_defaults) {
    tryCatch(.object_overrides(x), error = function(e) NULL)
  }
  out <- list()
  for (sl in methods::slotNames(x)) {
    if (!full && sl %in% hide) next
    v <- tryCatch(methods::slot(x, sl), error = function(e) NULL)
    if (is.null(v)) next
    if (is.data.frame(v)) {
      def <- if (show_defaults) {
        .view_default_values(x, sl, names(v)[!.table_used(v)], overrides)
      }
      if (!full && !any(.table_used(v))) next
      node <- .tree_table(v, sl, full = full, defaults = def)
    } else if (is.list(v)) {
      if (!full && (sl == "misc" || !length(v))) next
      if (sl == "lhs") names(v) <- paste("term", seq_along(v))
      node <- .tree_element(v, sl, full = full, depth = depth)
    } else {
      std <- .view_scalar(.view_prototype(x, sl))
      now <- .view_scalar(v)
      if (!full && (identical(now, std) || identical(now, "(empty)"))) next
      node <- .tree_element(v, sl)
      if (identical(now, "(empty)")) {
        node$value <- NULL
        node$note <- "empty"
      } else if (show_defaults && !identical(now, std) &&
                   !identical(std, "(empty)")) {
        node$note <- paste0("(default ", std, ")")
      }
    }
    out <- c(out, list(node))
  }
  out
}

#' @noRd
.tree_lines <- function(nodes, prefix = "", width = getOption("width", 80L)) {
  utf <- isTRUE(l10n_info()[["UTF-8"]])
  mid <- if (utf) "\u251c\u2500" else "|-"
  end <- if (utf) "\u2514\u2500" else "\\-"
  bar <- if (utf) "\u2502 " else "| "
  out <- character(0)
  for (i in seq_along(nodes)) {
    nd <- nodes[[i]]
    last <- i == length(nodes)
    below <- paste0(prefix, if (last) "  " else bar)
    type <- paste0("<", nd$type, ">")
    val <- nd$value
    if (length(val) > 1L) {
      val[-length(val)] <- paste0(val[-length(val)], ",")
    }
    used <- .view_nchar(paste0(prefix, "  ", nd$label, type, ": "))
    val <- .view_wrap(val, max(20L, width - used), sep = " ")
    val <- vapply(val, .tree_paint, character(1), colour = "value",
                  USE.NAMES = FALSE)
    if (length(nd$note)) {
      note <- .tree_paint(nd$note, "muted")
      if (length(val)) val[length(val)] <- paste(val[length(val)], note) else
        val <- note
    }
    out <- c(out, paste0(prefix, if (last) end else mid, nd$label,
                         .tree_paint(type, "muted"),
                         if (length(val)) ": ", val[1][length(val) > 0L]))
    if (length(val) > 1L) {
      pad <- strrep(" ", used - .view_nchar(below))
      out <- c(out, paste0(below, pad, val[-1]))
    }
    if (length(nd$children)) {
      out <- c(out, .tree_lines(nd$children, below, width))
    }
  }
  out
}

#' @noRd
.print_tree <- function(x, full = FALSE, show_defaults = FALSE) {
  id <- if (methods::is(x, "summand")) "variable" else "name"
  nm <- tryCatch(methods::slot(x, id), error = function(e) character(0))
  nm <- nm[!is.na(nm) & nzchar(nm)]
  root <- sprintf("<%s> %s", class(x)[1],
                  if (length(nm)) nm[1] else "(unnamed)")
  cat(.tree_paint(root, "title"), "\n", sep = "")
  nodes <- .tree_nodes(x, full = full, show_defaults = show_defaults,
                       hide = id)
  if (length(nodes)) writeLines(.tree_lines(nodes)) else cat("(no data)\n")
  invisible(NULL)
}
