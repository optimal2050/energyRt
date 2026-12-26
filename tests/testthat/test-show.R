# =========================================================================== #
# What the console prints.
#
# Typing an object at the prompt calls `show()`, not `print()`. Before these
# methods only `model`, `repository` and `scenario` had one, so every other
# class fell through to R's default slot dump and the package's `print.*`
# methods were unreachable at the prompt: a calendar whose own `print` gives
# 4 lines dumped 1,646, a weather object 20,052.
# =========================================================================== #

sh <- function(x) utils::capture.output(methods::show(x))

skip_if_no_topia <- function() {
  skip_if_not(exists("topia") && !is.null(topia$modules$electricity),
              "topia dataset unavailable")
}

# @covers show
test_that("the console output is bounded, whatever the object's size", {
  skip_if_no_topia()
  repo <- topia$modules$electricity$repo
  # the 148,920-row weather series and the 105,120-row demand are the cases
  # that made the prompt unusable
  for (nm in c("WWIN", "WSOL", "DEM_ELC")) {
    expect_lt(length(sh(repo[[nm]])), 60L, label = nm)
  }
  # every declaration class: at most ten rows of a table, whatever its size
  for (nm in c("ECOA", "EWIN", "ESOL", "STG_ELC", "SUP_COA", "ELC",
               "IMP_COA", "EXP_H2", "TBD_ELC_R02_R03")) {
    expect_lt(length(sh(repo[[nm]])), 130L, label = nm)
  }
  # a calendar: 4 lines at every size, where the dump grew with the timeslices
  for (nm in c("d365_h24_1dps", "d365_h24_1dpm", "d365_h24_3dpm",
               "d365_h24_1wps", "d365_h24_1wpm", "d365_h24")) {
    expect_lt(length(sh(en_calendars[[nm]])), 10L, label = nm)
  }
})

# @covers show
test_that("show no longer falls through to the default slot dump", {
  skip_if_no_topia()
  repo <- topia$modules$electricity$repo
  for (nm in c("ECOA", "STG_ELC", "WWIN", "SUP_COA", "TBD_ELC_R02_R03")) {
    txt <- sh(repo[[nm]])
    # R's default S4 display opens with this and labels every slot
    expect_false(any(grepl('^An object of class', txt)), label = nm)
    expect_false(any(grepl('^Slot "', txt)), label = nm)
  }
})

# @covers show
test_that("the header is on stdout, so capture.output and knitr see it", {
  skip_if_no_topia()
  # cli writes on a connection utils::capture.output() cannot see; the header is
  # emitted with cat() for exactly this reason
  txt <- sh(topia$modules$electricity$repo[["ECOA"]])
  expect_match(txt[1], "ECOA")
  expect_match(txt[1], "technology")
  # and nothing is written to stderr
  expect_silent(invisible(utils::capture.output(
    methods::show(topia$modules$electricity$repo[["ECOA"]]))))
})

# @covers show
test_that("the tables name their slot and state its shape", {
  skip_if_no_topia()
  repo <- topia$modules$electricity$repo
  txt <- paste(sh(repo[["EWIN"]]), collapse = "\n")
  # the variant dimensions belong in the header
  expect_match(txt, "vintages 3")
  expect_match(txt, "clusters 3")
  expect_match(txt, "capacity  \\[34 x 14\\]")
  # the weather series states its row count rather than printing it
  wt <- paste(sh(repo[["WWIN"]]), collapse = "\n")
  expect_match(wt, "weather  \\[148,920 x")
})

# @covers show
test_that("all-NA columns are named below the table, not printed in it", {
  skip_if_no_topia()
  # ECOA@ceff carries 16 columns, of which `comm` and two values are in use
  txt <- sh(topia$modules$electricity$repo[["ECOA"]])
  i <- grep("^ceff  \\[2 x 16\\]", txt)
  expect_length(i, 1L)
  expect_match(txt[i + 1L], "^ +comm cinp2use use2cact$")
  expect_match(txt[i + 4L], "^unused: vintage, cluster, region")
  expect_equal(sum(grepl("grp.share.lo", txt, fixed = TRUE)), 1L)
})

# @covers show
test_that("an empty object says so rather than printing nothing", {
  expect_match(paste(sh(newTechnology("EMPTY")), collapse = "\n"),
               "no data")
})

# @covers show
test_that("a slot that only names things, and the lifetimes, are shown", {
  skip_if_no_topia()
  txt <- sh(topia$modules$electricity$repo[["ECOA"]])
  # `output` carries a commodity and a unit, no number
  expect_match(txt[grep("^output  ", txt) + 2L], "ELC  GWh")
  expect_match(txt[grep("^vintage  ", txt) + 1L], "olife")
  # a slot that is not a table, where it differs from the prototype
  expect_true(any(grepl("^optimizeRetirement: TRUE", txt)))
  expect_false(any(grepl("^fullYear", txt)))
})

# @covers show
test_that("the output fits the console and nothing is cut", {
  skip_if_no_topia()
  repo <- topia$modules$electricity$repo
  for (w in c(80L, 140L)) {
    withr::local_options(width = w)
    for (nm in names(repo)) {
      expect_lte(max(nchar(sh(repo[[nm]]))), w, label = paste(nm, w))
    }
  }
  long <- paste(rep("description", 20), collapse = " ")
  withr::local_options(width = 60)
  txt <- sh(newTechnology("LONG", desc = long))
  expect_lte(max(nchar(txt)), 60L)
  expect_equal(sum(lengths(regmatches(txt, gregexpr("description", txt)))), 20L)
})

# @covers show
test_that("a commodity, a constraint and its terms use the same view", {
  skip_if_no_topia()
  coa <- sh(topia$modules$electricity$repo[["COA"]])
  expect_match(coa[1], "<commodity> COA")
  expect_match(coa[grep("^emis  ", coa) + 2L], "CO2 kt/PJ +95")

  cn <- newConstraint("CAPLIM", desc = "", eq = "<=", defVal = 0,
                      for.each = data.frame(year = c(2030, 2050)),
                      rhs = data.frame(year = c(2030, 2050), rhs = c(10, 20)),
                      list(variable = "vTechCap",
                           mult = data.frame(year = c(2030, 2050),
                                             value = c(-2, -1)),
                           for.sum = list(tech = c("ECOA", "EGAS"))))
  txt <- sh(cn)
  expect_match(txt[1], "<constraint> CAPLIM")
  expect_true(any(grepl("relation <= | defVal 0", txt, fixed = TRUE)))
  expect_true(any(grepl("^rhs  \\[2 x 2\\]", txt)))
  expect_true(any(grepl("^term 1: vTechCap, .*sum over: tech ECOA, EGAS", txt)))
  expect_true(any(grepl("^term 1 mult  \\[2 x 2\\]", txt)))
  # a range with negative ends stays readable
  expect_true(any(grepl("mult -2..-1", txt, fixed = TRUE)))
  expect_match(sh(cn@lhs[[1]])[1], "<summand> vTechCap")
})
