# =========================================================================== #
# Every example states its units: the constructor calls of the cheat sheets,
# the articles, the README and the help examples are read, not run. A
# commodity, a supply, a demand, an import and an export name `unit` (or
# `units`), a technology, a storage and a trade `units`, and a technology also
# the `unit` of its `input` and `output`.
# =========================================================================== #

eu_need <- c(
  newCommodity = "unit", newSupply = "unit", newDemand = "unit",
  newImport = "unit", newExport = "unit", newTechnology = "units",
  newStorage = "units", newTrade = "units", newACLine = "units",
  newDCLink = "units")

# What the calls in `txt` leave out, one string per call.
eu_missing <- function(txt, where) {
  if (!any(grepl(paste(names(eu_need), collapse = "|"), txt))) return(character())
  exprs <- tryCatch(parse(text = txt, keep.source = FALSE), error = function(e) NULL)
  if (is.null(exprs)) return(paste0(where, ": does not parse"))
  out <- character()
  walk <- function(x) {
    if (!is.call(x)) return(invisible())
    f <- if (is.name(x[[1]])) as.character(x[[1]]) else ""
    if (f %in% names(eu_need)) {
      miss <- if (!any(c(eu_need[[f]], "units") %in% names(x))) eu_need[[f]]
      if (f == "newTechnology") {
        for (io in intersect(c("input", "output"), names(x))) {
          if (is.call(x[[io]]) && !"unit" %in% names(x[[io]])) {
            miss <- c(miss, paste0(io, "$unit"))
          }
        }
      }
      if (length(miss)) {
        nm <- if ("name" %in% names(x)) x$name else if (length(x) > 1) x[[2]]
        out <<- c(out, paste0(where, ": ", f, "(", deparse(nm)[1], ") lacks ",
                              paste(miss, collapse = ", ")))
      }
    }
    for (i in seq_along(x)) if (!identical(x[[i]], quote(expr = ))) walk(x[[i]])
  }
  for (e in as.list(exprs)) walk(e)
  out
}

eu_root <- test_path("..", "..")
eu_files <- function(dir, pattern) {
  list.files(file.path(eu_root, dir), pattern, full.names = TRUE)
}
eu_read <- function(f) readLines(f, warn = FALSE, encoding = "UTF-8")

test_that("the check sees a missing unit", {
  expect_length(eu_missing('newSupply("S", commodity = "A", unit = "PJ")', "x"), 0L)
  expect_match(eu_missing('newSupply("S", commodity = "A")', "x"), "lacks unit")
  expect_match(
    eu_missing('newTechnology("T", units = u, output = list(comm = "A"))', "x"),
    "lacks output\\$unit")
})

test_that("the code of the cheat sheets states its units", {
  sheets <- eu_files("cheatsheets", "[.]yml$")
  skip_if(!length(sheets), "no cheat sheets in this copy")
  miss <- character()
  for (f in sheets) {
    L <- eu_read(f)
    depth <- nchar(sub("[^ ].*$", "", L))
    for (i in grep("^ *(- )?(code|figure|setup): *[|>]", L)) {
      own <- nchar(sub("^( *(- )?).*$", "\\1", L[i]))
      after <- seq_along(L) > i
      end <- which(after & nzchar(trimws(L)) & depth <= own)
      end <- if (length(end)) end[1] - 1L else length(L)
      if (end > i) {
        miss <- c(miss, eu_missing(L[(i + 1L):end], paste0(basename(f), ":", i)))
      }
    }
  }
  expect_identical(miss, character())
})

test_that("the code of the articles and the README states its units", {
  docs <- c(eu_files("vignettes", "[.]Rmd$"), eu_files("vignettes/articles", "[.]Rmd$"),
            eu_files(".", "^README[.]R?md$"))
  docs <- docs[!grepl("^cheatsheet", basename(docs))]
  skip_if(!length(docs), "no articles in this copy")
  miss <- character()
  for (f in docs) {
    L <- eu_read(f)
    fence <- grep("^ *```", L)
    for (k in which(grepl("^ *``` ?[{]?r", L[fence]))) {
      if (k == length(fence) || fence[k + 1L] - fence[k] < 2L) next
      miss <- c(miss, eu_missing(L[(fence[k] + 1L):(fence[k + 1L] - 1L)],
                                 paste0(basename(f), ":", fence[k])))
    }
  }
  expect_identical(miss, character())
})

test_that("the help examples state their units", {
  src <- eu_files("R", "[.]R$")
  skip_if(!any(basename(src) == "draw.R"), "no sources in this copy")
  miss <- character()
  for (f in src) {
    L <- eu_read(f)
    for (i in grep("^#' *@examples", L)) {
      end <- i
      while (end < length(L) && grepl("^#'", L[end + 1L]) &&
             !grepl("^#' *@", L[end + 1L])) end <- end + 1L
      if (end == i) next
      txt <- sub("^#' ?", "", L[(i + 1L):end])
      txt <- gsub("\\%", "%", sub("^[\\](dontrun|donttest)[{]", "{", txt), fixed = TRUE)
      miss <- c(miss, eu_missing(txt, paste0(basename(f), ":", i)))
    }
  }
  # the example of `getUnit()` shows an object without a unit
  miss <- miss[!grepl("^units[.]R:.*newCommodity", miss)]
  expect_identical(miss, character())
})
