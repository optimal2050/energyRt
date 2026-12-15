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
    expect_lt(length(sh(repo[[nm]])), 12L, label = nm)
  }
  # every declaration class, and no slot prints a row
  for (nm in c("ECOA", "EWIN", "ESOL", "STG_ELC", "SUP_COA", "ELC",
               "IMP_COA", "EXP_H2", "TBD_ELC_R02_R03")) {
    expect_lt(length(sh(repo[[nm]])), 20L, label = nm)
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
test_that("the summary names the slots that carry data, and their shape", {
  skip_if_no_topia()
  repo <- topia$modules$electricity$repo
  txt <- paste(sh(repo[["EWIN"]]), collapse = "\n")
  # the variant dimensions belong in the header
  expect_match(txt, "vintages 3")
  expect_match(txt, "clusters 3")
  # a large table is summarised by rows, values and the dimensions it spans
  expect_match(txt, "capacity")
  expect_match(txt, "over .*region\\(12\\)")
  # the weather series states its row count rather than printing it
  wt <- paste(sh(repo[["WWIN"]]), collapse = "\n")
  expect_match(wt, "148,920 rows")
  expect_match(wt, "timeslice\\(8760\\)")
})

# @covers show
test_that("all-NA columns are left out", {
  skip_if_no_topia()
  # ECOA@ceff carries 16 columns of which two hold numbers; the empty ones
  # are what made the old output four wrapped lines per slot
  txt <- paste(sh(topia$modules$electricity$repo[["ECOA"]]), collapse = "\n")
  expect_match(txt, "cinp2use 0.4")
  expect_false(grepl("grp.share", txt))
  expect_false(grepl("afc.lo", txt))
})

# @covers show
test_that("an empty object says so rather than printing nothing", {
  expect_match(paste(sh(newTechnology("EMPTY")), collapse = "\n"),
               "no data")
})
