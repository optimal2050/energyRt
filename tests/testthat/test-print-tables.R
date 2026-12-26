# =========================================================================== #
# `print()` and its options: the tables that carry data by default, as at the
# prompt; every slot and column with `full`, the default values with
# `show_defaults`, a tree or one line per slot with `format`.
#
# Rows are capped in the data.table manner -- head, a `---` rule, tail -- with
# `n = Inf` to dump everything. A weather series is 148,920 rows and a demand
# 105,120, so an uncapped default would fill the console.
# =========================================================================== #

pr <- function(x, ...) utils::capture.output(print(x, ...))

skip_if_no_topia <- function() {
  skip_if_not(exists("topia") && !is.null(topia$modules$electricity),
              "topia dataset unavailable")
}

# @covers print
test_that("print is what the console shows, and a summary has no rows", {
  skip_if_no_topia()
  o <- topia$modules$electricity$repo[["EWIN"]]
  s <- utils::capture.output(methods::show(o))
  p <- pr(o)
  expect_identical(p, s)
  # a table's own shape is stated, and its rows are there
  expect_true(any(grepl("capacity  \\[34 x", p)))
  expect_true(any(grepl("2015", p)))
  # the summary: one entry per slot, no rows
  z <- pr(o, format = "summary")
  expect_lt(length(z), 30L)
  expect_true(any(grepl("^slot +rows +applies to +values", z)))
  expect_true(any(grepl("^capacity +34 ", z)))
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
  # 12 rows: cut to 5 and 5 by default, whole under a larger cap
  o <- topia$modules$electricity$repo[["SUP_COA"]]
  row6 <- function(p) any(grepl("^ *6: +S2 +Z4 +2030", p))
  expect_false(row6(pr(o)))
  expect_true(row6(pr(o, n = 12)))
  expect_true(row6(pr(o, full = TRUE)))
  withr::local_options(energyRt.print_rows = 12)
  expect_true(row6(pr(o)))
  expect_lt(length(pr(o, n = 6, topn = 2)), length(pr(o, n = 6)))
})

# @covers print
test_that("full prints the all-NA columns in the table", {
  skip_if_no_topia()
  o <- topia$modules$electricity$repo[["ECOA"]]
  withr::local_options(width = 200)
  below <- function(p) {
    i <- grep("^ceff  \\[2 x 16\\]", p)
    p[i + 0:4]
  }
  expect_match(below(pr(o))[5], "^unused: .*grp.share.lo")
  p <- below(pr(o, full = TRUE))
  expect_match(p[2], "grp.share.lo")
  expect_false(any(grepl("unused", p)))
})

# @covers print
test_that("every declaration class has a print method of its own", {
  skip_if_no_topia()
  for (k in c("technology", "storage", "supply", "demand", "import",
              "export", "trade", "weather", "tax", "subsidy", "costs",
              "horizon", "commodity", "constraint", "summand")) {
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

# @covers print
test_that("full lists every slot and every column", {
  skip_if_no_topia()
  repo <- topia$modules$electricity$repo
  for (nm in c("ECOA", "STG_HYD", "SUP_COA", "DEM_ELC", "IMP_COA", "EXP_H2",
               "TBD_ELC_R02_R03", "WWIN", "COA")) {
    o <- energyRt:::.upgrade_missing_slots(repo[[nm]])
    # as stored: `topia` holds objects older than some slots
    p <- pr(repo[[nm]], full = TRUE)
    txt <- paste(p, collapse = "\n")
    for (sl in methods::slotNames(o)) {
      expect_true(any(grepl(paste0("^", sl, "(:|  )"), p)),
                  label = paste(nm, sl))
      v <- methods::slot(o, sl)
      if (!is.data.frame(v)) next
      for (k in names(v)) {
        expect_true(grepl(k, txt, fixed = TRUE), label = paste(nm, sl, k))
      }
    }
  }
})

# @covers print
test_that("show_defaults gives the catalogue's default of an unset column", {
  tech <- newTechnology("DFLT", input = data.frame(comm = "GAS"),
                        af = data.frame(af.lo = 0.2))
  p <- pr(tech, show_defaults = TRUE)
  # a set column, and a bound without a default, have none
  expect_true("defaults: af.up 1, rampup Inf, rampdown Inf" %in% p)
  txt <- paste(p, collapse = " ")
  # slots without data only with `full`
  expect_false(grepl("ginp2use", txt))
  cp <- energyRt:::.col_param
  cp <- cp[cp$class == "technology" & cp$slot == "aeff" & !is.na(cp$defVal), ]
  full <- pr(tech, full = TRUE, show_defaults = TRUE)
  for (i in seq_len(nrow(cp))) {
    expect_true(any(grepl(paste(cp$column[i], format(cp$defVal[i])), full,
                          fixed = TRUE)), label = cp$column[i])
  }
})

# @covers print
test_that("a default set on the object replaces the catalogue's", {
  tech <- newTechnology("OVR", af = data.frame(af.lo = 0.2))
  tech@defVal <- data.frame(af.up = 0.9)
  p <- pr(tech, show_defaults = TRUE)
  expect_true(any(grepl("af.up 0.9 (set here)", p, fixed = TRUE)))
  # and the override itself is one of the tables
  expect_true(any(grepl("^defVal  \\[1 x 1\\]", pr(tech))))
})

# @covers print
test_that("a row count in place of a flag is refused", {
  expect_error(print(newTechnology("BAD"), full = 6), "`full` is TRUE or FALSE")
  expect_error(print(newTechnology("BAD"), show_defaults = NA),
               "`show_defaults` is TRUE or FALSE")
  expect_error(print(newTechnology("BAD"), 6), "`format`.* is one of")
})

# @covers print
test_that("the tree shows slots, columns and values", {
  skip_if_no_topia()
  repo <- topia$modules$electricity$repo
  p <- pr(repo[["ECOA"]], format = "tree")
  expect_identical(p[1], "<technology> ECOA")
  expect_true(any(grepl("ceff<table [2 x 16]>", p, fixed = TRUE)))
  expect_true(any(grepl("comm<chr>: \"COA\", \"ELC\"", p, fixed = TRUE)))
  expect_true(any(grepl("stock<num>: 0.3..8", p, fixed = TRUE)))
  # unused columns and empty slots only with `full`
  expect_false(any(grepl("grp.share.lo|geff", p)))
  f <- pr(repo[["ECOA"]], format = "tree", full = TRUE)
  expect_true(any(grepl("grp.share.lo<num>: unused", f, fixed = TRUE)))
  for (sl in methods::slotNames("technology")) {
    expect_true(any(grepl(paste0("^\\S*", sl, "<"), f)), label = sl)
  }
  # the length does not follow the rows
  expect_lt(length(pr(repo[["WWIN"]], format = "tree")), 30L)
})

# @covers print
test_that("the tree reaches the terms of a constraint and the defaults", {
  cn <- newConstraint("CAPLIM", desc = "", eq = "<=", defVal = 0,
                      for.each = data.frame(year = 2030),
                      rhs = data.frame(year = 2030, rhs = 10),
                      list(variable = "vTechCap",
                           for.sum = list(tech = c("ECOA", "EGAS"))))
  p <- pr(cn, format = "tree")
  expect_true(any(grepl("term 1<summand>", p, fixed = TRUE)))
  expect_true(any(grepl("tech<chr>: \"ECOA\", \"EGAS\"", p, fixed = TRUE)))

  tech <- newTechnology("OVR2", af = data.frame(af.lo = 0.2))
  tech@defVal <- data.frame(af.up = 0.9)
  p <- pr(tech, format = "tree", show_defaults = TRUE)
  expect_true(any(grepl("af.up<num>: default 0.9 (set here)", p, fixed = TRUE)))
  expect_true(any(grepl("rampup<num>: default Inf", p, fixed = TRUE)))
})

# @covers print
test_that("the tree is coloured where the console is, and fits it", {
  skip_if_no_topia()
  o <- topia$modules$electricity$repo[["EWIN"]]
  withr::local_options(cli.num_colors = 1L, width = 60)
  plain <- pr(o, format = "tree")
  expect_false(any(cli::ansi_has_any(plain)))
  expect_lte(max(nchar(plain)), 60L)
  withr::local_options(cli.num_colors = 256L)
  col <- pr(o, format = "tree")
  expect_true(any(cli::ansi_has_any(col)))
  # colour changes nothing else
  expect_identical(as.character(cli::ansi_strip(col)), plain)
})

# @covers print show
test_that("the option sets the format, at the prompt too", {
  tech <- newTechnology("OPT", input = data.frame(comm = "GAS"))
  sh <- function(x) utils::capture.output(methods::show(x))
  expect_identical(sh(tech), pr(tech, format = "table"))
  for (f in c("tree", "summary", "table")) {
    withr::local_options(energyRt.print_format = f)
    expect_identical(sh(tech), pr(tech, format = f), label = f)
    expect_identical(pr(tech), pr(tech, format = f), label = f)
  }
  # an argument overrides it
  withr::local_options(energyRt.print_format = "tree")
  expect_false(identical(pr(tech, format = "table"), pr(tech)))
  withr::local_options(energyRt.print_format = "trees")
  expect_error(sh(tech), "print_format")
})
