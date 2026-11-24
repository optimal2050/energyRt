# =============================================================================#
# Cleaning an interpolated scenario's numbers.
#
# Two jobs, one pass:
#
#   * STRIP a value too small to be meant to exactly zero. The case this was
#     written for is `newConstraint(replace_zerros = 1e-20)`, which put a tiny
#     non-zero right-hand side into every zero-valued constraint -- including
#     the written parameter's DEFAULT, so every row of that constraint read
#     `1e-20` rather than `0`. An exact zero is a bound presolve can fix a
#     variable against; `1e-20` is not, so the solver carries the row.
#   * ROUND the value columns to `digits`, for a model whose coefficients carry
#     more precision than their source data ever had.
#
# Both are OPT-IN. Stripping changes values, and a cleanup that ran by default
# would quietly edit models; `interpolate_model()` reports what it finds
# instead (the `tiny_value` check in `validate_scenario_parameters()`), and
# this is how it is acted on.
# =============================================================================#

# The threshold below which a non-zero value is treated as noise rather than a
# quantity. Shared by the validator's advisory and `round()` so the two cannot
# disagree about what "tiny" means. `1e-12` of any unit an energy model carries
# -- GW, PJ, Mt, a monetary unit -- is not a quantity.
#' @noRd
.tiny_value_tol <- function() {
  as.numeric(getOption("energyRt.tiny_value_tol", 1e-12))
}

# The value columns of a parameter's table. `bounds` carry `value` beside a
# `type` column; every other type keeps its value in `value`.
#' @noRd
.round_value_cols <- function(d) intersect("value", colnames(d))

# One parameter's table, cleaned. Returns NULL when nothing changed, so the
# caller can leave the slot (and its on-disk file) untouched.
#' @noRd
.round_one <- function(d, digits, tol) {
  vc <- .round_value_cols(d)
  if (!length(vc) || !nrow(d)) return(NULL)
  n_zero <- 0L
  n_round <- 0L
  for (cc in vc) {
    v <- d[[cc]]
    if (!is.numeric(v)) next
    out <- v
    if (!is.null(tol) && is.finite(tol) && tol > 0) {
      hit <- !is.na(out) & out != 0 & abs(out) < tol
      if (any(hit)) {
        out[hit] <- 0
        n_zero <- n_zero + sum(hit)
      }
    }
    if (!is.null(digits)) {
      # `Inf` is a bound, not a measurement: rounding it is a no-op, but NA
      # must not become 0 through `round()`'s coercion of a non-finite.
      fin <- is.finite(out)
      r <- out
      r[fin] <- round(out[fin], digits)
      n_round <- n_round + sum(fin & r != out, na.rm = TRUE)
      out <- r
    }
    if (!identical(out, d[[cc]])) d[[cc]] <- out
  }
  if (n_zero == 0L && n_round == 0L) return(NULL)
  list(data = d, zeroed = n_zero, rounded = n_round)
}

#' Round an interpolated scenario's numbers, and strip the ones too small to mean
#'
#' @description
#' Cleans the value columns of a scenario's interpolated parameters: values
#' whose magnitude is below `tol` become exactly `0`, and `digits`, when given,
#' rounds the rest.
#'
#' @details
#' A tiny non-zero value is harder for a solver than the zero it stands for: an
#' exact zero bound lets presolve fix a variable, `1e-20` does not. The case
#' this exists for is a constraint built by an older energyRt with
#' `newConstraint(replace_zerros = 1e-20)`, whose zero right-hand sides -- and
#' whose written parameter default -- carry that value. `interpolate_model()`
#' reports such values through `validate_scenario_parameters()`'s `tiny_value`
#' check; this acts on them, on a scenario already built, with no rebuild.
#'
#' Rounding is not free: it changes the model. Both arguments are therefore
#' explicit, and what changed is reported and recorded in `@misc$rounded`.
#'
#' @param x a scenario (interpolated).
#' @param digits integer, decimal places for the value columns; `NULL` (default)
#'   leaves precision alone.
#' @param tol numeric, values with `0 < |value| < tol` become `0`. Defaults to
#'   the `energyRt.tiny_value_tol` option (`1e-12`); `NULL` or `0` strips
#'   nothing.
#' @param verbose reporting level; see [isVerbose()].
#' @param ... unused, for the generic.
#'
#' @return the scenario, with its parameters cleaned.
#' @family interpolation
#' @rdname round-scenario
#' @examples
#' \dontrun{
#' scen <- interpolate_model(mod, name = "BASE")
#' scen <- round(scen)                    # strip values below 1e-12
#' scen <- round(scen, digits = 6)        # ... and round the rest
#' }
#' @export
round_scenario <- function(x, digits = NULL, tol = .tiny_value_tol(),
                           verbose = isVerbose()) {
  stopifnot(is(x, "scenario"))
  verbose <- .verbose_publish(verbose)
  if (is.null(digits) && (is.null(tol) || !is.finite(tol) || tol <= 0)) {
    .say("round(): nothing to do -- `digits` is NULL and `tol` strips nothing.")
    return(x)
  }
  touched <- character()
  on_disk <- character()
  n_zero <- 0L
  n_round <- 0L
  for (pn in names(x@modInp@parameters)) {
    param <- x@modInp@parameters[[pn]]
    if (!isS4(param) || !(param@type %in% c("numpar", "bounds"))) next
    d <- tryCatch(get_data_slot(param), error = function(e) NULL)
    if (is.null(d) || !nrow(d)) next
    got <- .round_one(as.data.frame(d), digits, tol)
    if (is.null(got)) next
    # An on-disk parameter's data lives in its file, and `.dat2par()` writes
    # the in-memory slot -- which every reader would then ignore. Reported
    # rather than half-written: `write_model(round = )` cleans what it reads,
    # which is where the on-disk case is served.
    if (isOnDisk(param)) {
      on_disk <- c(on_disk, pn)
      next
    }
    # The slot is assigned, not fed through `.dat2par()`: that verb APPENDS
    # (`rbindlist(obj@data, data)`), so passing the cleaned table back doubled
    # every row and produced duplicate keys. It also runs `drop_na()`, which
    # would discard a folded wildcard row. Here the table is the parameter's
    # own, with the same columns and rows and only values changed, so there is
    # nothing to validate or coerce.
    param@data <- as.data.table(got$data)
    x@modInp@parameters[[pn]] <- param
    touched <- c(touched, pn)
    n_zero <- n_zero + got$zeroed
    n_round <- n_round + got$rounded
  }
  # A constraint with no `rhs` table has no `pCnsRhs*` parameter: its `defVal`
  # is a LITERAL in the compiled equation, which is the shipped TOPIA
  # `GREEN_H2` shape and the one a parameter scan cannot see.
  n_lit <- 0L
  lit_cns <- character()
  if (!is.null(tol) && is.finite(tol) && tol > 0) {
    for (nm in names(x@modInp@user_constraints)) {
      ir <- x@modInp@user_constraints[[nm]]
      if (is.null(ir$equation) || !nzchar(ir$equation)) next
      got <- .strip_tiny_literals(ir$equation, tol)
      if (got$n == 0L) next
      x@modInp@user_constraints[[nm]]$equation <- got$text
      n_lit <- n_lit + got$n
      lit_cns <- c(lit_cns, nm)
    }
  }
  if (length(on_disk)) {
    warning(length(on_disk), " on-disk parameter(s) were left as they are (",
            paste(utils::head(on_disk, 5), collapse = ", "),
            if (length(on_disk) > 5) ", ...", "). Their data is in the ",
            "scenario's store, not in memory: clean them with ",
            "`write_model(round = TRUE)`, which cleans what it reads, or ",
            "interpolate in memory.", call. = FALSE)
  }
  if (!length(touched) && !length(lit_cns)) {
    .say("round(): nothing below ", format(tol), " and nothing to round.")
    return(x)
  }
  x@misc$rounded <- list(
    digits = digits, tol = tol, parameters = touched,
    zeroed = n_zero, rounded = n_round, constraints = lit_cns,
    literals = n_lit, at = Sys.time())
  .say("round(): ", length(touched), " parameter(s) cleaned -- ", n_zero,
       " value(s) zeroed", if (!is.null(digits)) paste0(", ", n_round,
       " rounded to ", digits, " digits"),
       if (n_lit) paste0("; ", n_lit, " literal(s) in ", length(lit_cns),
                         " constraint equation(s)"), ".")
  .say2("  ", paste(utils::head(touched, 20), collapse = ", "),
        if (length(touched) > 20) " ...")
  x
}

#' @rdname round-scenario
#' @export
setMethod("round", signature(x = "scenario"),
          function(x, digits = 0) {
            # `round()`'s generic carries only `digits`, and base's default is
            # 0 -- which would silently round every coefficient to an integer.
            # The scenario method therefore reads a missing `digits` as "strip
            # only"; `round_scenario()` is the full form.
            round_scenario(x, digits = if (missing(digits)) NULL else digits)
          })

# Tiny literals in a compiled constraint's equation TEXT.
#
# A constraint with no `rhs` table puts its `defVal` into the equation as a
# literal -- `... =g= 1e-20;` -- and creates no `pCnsRhs*` parameter at all.
# That is the commonest shape (a scalar bound) and the one the shipped TOPIA
# `GREEN_H2` lever uses, so a scan of the parameters alone is blind to exactly
# the case this was written for.
#
# Literals are matched only when delimited by something that cannot be part of
# a name, so a number inside an identifier is never touched.
#' @noRd
.tiny_literal_spans <- function(txt, tol) {
  num <- "[0-9]*[.]?[0-9]+([eE][-+]?[0-9]+)?"
  pat <- paste0("(?<![A-Za-z0-9_.])", num, "(?![A-Za-z0-9_])")
  m <- gregexpr(pat, txt, perl = TRUE)[[1]]
  if (length(m) == 0L || m[1] == -1L) return(NULL)
  len <- attr(m, "match.length")
  val <- suppressWarnings(as.numeric(substring(txt, m, m + len - 1L)))
  keep <- !is.na(val) & val != 0 & abs(val) < tol
  if (!any(keep)) return(NULL)
  list(start = m[keep], len = len[keep],
       text = substring(txt, m[keep], m[keep] + len[keep] - 1L))
}

# Replace those literals with `0`. The spans are rewritten from the END, so the
# offsets of the earlier ones stay valid -- and nothing is escaped into a
# regex, which is the trap the first version of this fell into.
#' @noRd
.strip_tiny_literals <- function(txt, tol) {
  sp <- .tiny_literal_spans(txt, tol)
  if (is.null(sp)) return(list(text = txt, n = 0L))
  for (i in order(sp$start, decreasing = TRUE)) {
    txt <- paste0(substr(txt, 1L, sp$start[i] - 1L), "0",
                  substring(txt, sp$start[i] + sp$len[i]))
  }
  list(text = txt, n = length(sp$start))
}
