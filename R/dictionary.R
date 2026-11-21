# =============================================================================
# Dictionary encoding of set columns
# =============================================================================
#
# A stored table's set columns repeat a handful of labels over millions of
# rows -- `"ECOA"`, `"R01"`, `"d001_h00"`. Written as factors they reach Arrow
# as DICTIONARY columns: integer codes plus one copy of each label.
#
# Measured on full-hourly TOPIA, 9 largest tables, 22,836,392 rows
# (`dev-local/arrow-benchmark`): 21.5 MB against 200.5 MB as plain IPC and
# 40.6 MB as parquet; read 0.37 s against 2.79 s; and a `full_join` of two
# 3.68M-row mappings 0.45 s against 0.69 s.
#
# Two rules make the codes trustworthy rather than merely small:
#
#   * the LEVELS ARE THE DECLARED SET, not the table's distinct values, so a
#     code means the same thing in every table of the problem and a join
#     compares integers rather than harmonising two level sets;
#   * only a column NAMED BY A SET is encoded, and only when it is character --
#     which leaves `year` as the integer it already is.
#
# And the conversion lives at the FILE BOUNDARY only: `data2disk()` encodes on
# the way out, `obj2mem()` decodes on the way in. No in-memory object holds a
# factor, so `dataset_hash()` / `model_hash()` are unaffected -- they run
# `.dataset_canonical()`, which reduces a frame to class plus values, and a
# factor column there would change the digest and silently break base
# matching.
# =============================================================================

# The sets of a problem, as a named list of character vectors, from whatever
# the caller has in hand: a scenario, a modInp, or the list itself.
.dict_sets <- function(x) {
  if (is.null(x)) return(NULL)
  s <- if (is.list(x) && !isS4(x)) {
    x
  } else if (is(x, "scenario")) {
    tryCatch(x@modInp@sets, error = function(e) NULL)
  } else if (.hasSlot(x, "sets")) {
    tryCatch(x@sets, error = function(e) NULL)
  } else {
    NULL
  }
  if (!length(s) || !is.list(s)) return(NULL)
  s[vapply(s, function(v) is.character(v) && length(v) > 0, logical(1))]
}

#' Dictionary-encode a table's set columns, or undo it
#'
#' @description
#' `en_characters_to_factors()` converts every column named by a declared set
#' to a factor whose levels are that set; `en_factors_to_characters()` converts
#' factor columns back to character. The pair is what the storage layer uses at
#' the file boundary (see the `storage_dictionary` option), and it is exported
#' because a caller reading a store directly -- rather than through
#' [getData()] or [obj2mem()] -- has to do the same.
#'
#' @details
#' Only a column whose NAME is a set of the problem is encoded, and only when
#' it is character, so a numeric set such as `year` is left alone. The levels
#' are the declared set rather than the column's distinct values, so the codes
#' mean the same thing in every table and a join between two tables compares
#' integer codes instead of reconciling two level sets. A value outside the
#' declared set would become `NA`, so it is kept as a level instead and
#' reported once.
#'
#' @param x a data.frame (or data.table/tibble).
#' @param scenario a scenario, a `modInp`, or a named list of sets. For
#'   `en_factors_to_characters()` it is optional and only narrows which columns
#'   are converted; `NULL` converts every factor column.
#' @param verbose logical, report values found outside their declared set.
#'
#' @return `x` with the set columns converted. The class of the input is kept.
#'
#' @examples
#' \dontrun{
#' d <- getData(scen, "pDemand", merge = TRUE)
#' f <- en_characters_to_factors(d, scen)   # region, timeslice as dictionaries
#' en_factors_to_characters(f)              # back again
#' }
#' @family storage
#' @export
en_characters_to_factors <- function(x, scenario, verbose = isVerbose()) {
  if (is.null(x) || !is.data.frame(x) || !nrow(x)) return(x)
  sets <- .dict_sets(scenario)
  if (!length(sets)) return(x)
  cols <- intersect(names(sets), names(x))
  if (!length(cols)) return(x)
  outside <- character()
  for (j in cols) {
    if (!is.character(x[[j]])) next
    lv <- as.character(sets[[j]])
    extra <- setdiff(unique(x[[j]]), c(lv, NA_character_))
    if (length(extra)) {
      # a label the set does not declare would be dropped to NA by factor();
      # keeping it as a level loses nothing and the caller is told
      outside <- c(outside, j)
      lv <- c(lv, extra)
    }
    x[[j]] <- factor(x[[j]], levels = lv)
  }
  if (length(outside) && isTRUE(verbose)) {
    .say("dictionary: ", paste(unique(outside), collapse = ", "),
         " carried value(s) their declared set does not list; kept as levels.")
  }
  x
}

#' @rdname en_characters_to_factors
#' @family storage
#' @export
en_factors_to_characters <- function(x, scenario = NULL) {
  if (is.null(x) || !is.data.frame(x) || !ncol(x)) return(x)
  cols <- names(x)[vapply(x, is.factor, logical(1))]
  if (!length(cols)) return(x)
  sets <- .dict_sets(scenario)
  if (length(sets)) cols <- intersect(cols, names(sets))
  for (j in cols) x[[j]] <- as.character(x[[j]])
  x
}

# Every process name of a problem, across the process-class id dimensions.
# `getData(process = TRUE)` renames whichever of those a table carries to
# `process` (R/get_data.R:643), so two results about different classes line up
# only if their `process` factor shares one level set -- which is the whole
# point of asking for factors there.
.process_levels <- function(x) {
  sets <- .dict_sets(x)
  if (!length(sets)) return(NULL)
  lv <- unique(unlist(sets[intersect(.process_dims, names(sets))],
                      use.names = FALSE))
  if (!length(lv)) NULL else as.character(lv)
}
