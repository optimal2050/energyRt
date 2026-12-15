# =========================================================================== #
# `print()` is the TABLE view, the counterpart of `show()`'s summary.
#
# Rows are capped in the data.table manner -- head, a `---` rule, tail -- with
# `n = Inf` to dump everything. A weather series is 148,920 rows and a demand
# 105,120, so an uncapped default would fill the console; the point of `print`
# is to see the numbers, not to scroll.
# =========================================================================== #

pr <- function(x, ...) utils::capture.output(print(x, ...))

skip_if_no_topia <- function() {
  skip_if_not(exists("topia") && !is.null(topia$modules$electricity),
              "topia dataset unavailable")
}

# @covers print
test_that("print shows tables where show shows a summary", {
  skip_if_no_topia()
  o <- topia$modules$electricity$repo[["EWIN"]]
  s <- utils::capture.output(methods::show(o))
  p <- pr(o)
  expect_lt(length(s), 12L)        # the summary stays on one screen
  expect_gt(length(p), length(s))  # the tables are the fuller view
  # a table's own shape is stated, and its rows are there
  expect_true(any(grepl("capacity  \\[34 x", p)))
  expect_true(any(grepl("2015", p)))
})

# @covers print
test_that("rows are capped head and tail, and n = Inf dumps everything", {
  skip_if_no_topia()
  w <- topia$modules$electricity$repo[["WWIN"]]
  p <- pr(w)
  expect_lt(length(p), 60L)
  # the data.table rule between head and tail, and the true size in the header
  expect_true(any(grepl("^ *---", p)))
  expect_true(any(grepl("148,920 x", p)))
  # the last row of the series is reachable without dumping it
  expect_true(any(grepl("148920:", p)))
  # and the dump is available on request
  expect_gt(length(pr(w, n = Inf)), 100000L / 5)
})

# @covers print
test_that("n controls the cap", {
  skip_if_no_topia()
  o <- topia$modules$electricity$repo[["EWIN"]]
  expect_lt(length(pr(o, n = 6, topn = 2)), length(pr(o, n = 40)))
})

# @covers print
test_that("all-NA columns are hidden and counted", {
  skip_if_no_topia()
  p <- pr(topia$modules$electricity$repo[["ECOA"]])
  txt <- paste(p, collapse = "\n")
  # ECOA@ceff declares 16 columns; comm, cinp2use and use2cact
  # carry values, the other thirteen do not
  expect_match(txt, "ceff  \\[2 x 3, 13 empty columns hidden\\]")
  expect_false(grepl("grp.share", txt))
})

# @covers print
test_that("every declaration class has a print method of its own", {
  skip_if_no_topia()
  for (k in c("technology", "storage", "supply", "demand", "import",
              "export", "trade", "weather", "tax", "subsidy", "costs",
              "horizon")) {
    expect_false(is.null(utils::getS3method("print", k, optional = TRUE)),
                 label = k)
  }
})

# @covers print
test_that("print does not fall through to the default slot dump", {
  skip_if_no_topia()
  repo <- topia$modules$electricity$repo
  for (nm in c("STG_ELC", "WWIN", "IMP_COA", "EXP_H2",
               "TBD_ELC_R02_R03")) {
    p <- pr(repo[[nm]])
    expect_false(any(grepl('^An object of class', p)), label = nm)
    expect_false(any(grepl('^Slot "', p)), label = nm)
  }
})

# @covers print
test_that("an object with no data says so", {
  expect_match(paste(pr(newTechnology("EMPTY2")), collapse = "\n"),
               "no data")
})
