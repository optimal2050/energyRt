# =========================================================================== #
# `object_tree()` is the STRUCTURE view: every slot, including the empty ones,
# which is what makes it a map of the class rather than a view of the data.
#
# The trio, each with its own job:
#   show(x)          the summary the console prints
#   print(x)         the tables, head and tail
#   object_tree(x)   this
# =========================================================================== #

skip_if_no_topia <- function() {
  skip_if_not(exists("topia") && !is.null(topia$modules$electricity),
              "topia dataset unavailable")
}

# @covers object_tree
test_that("the tree lists every slot, empty ones included", {
  skip_if_no_topia()
  o <- topia$modules$electricity$repo[["ECOA"]]
  t <- object_tree(o)
  # a line for the header plus at least one per slot
  expect_gte(length(t), length(methods::slotNames(o)) + 1L)
  txt <- paste(t, collapse = "\n")
  # the slots ECOA does not use are the point: they say what may be declared
  expect_match(txt, "geff\\s+data.frame \\[0 x 7\\]")
  expect_match(txt, "empty: vintage, cluster, region, year, timeslice")
  # and the ones it does
  expect_match(txt, "capacity\\s+data.frame \\[24 x 14\\]")
})

# @covers object_tree
test_that("empty = FALSE keeps only what carries something", {
  skip_if_no_topia()
  o <- topia$modules$electricity$repo[["EGEO"]]
  full <- object_tree(o)
  lean <- object_tree(o, empty = FALSE)
  expect_lt(length(lean), length(full))
  txt <- paste(lean, collapse = "\n")
  expect_false(grepl("empty:", txt))
  # `defVal` and `interpolation` are [1 x 0] -- a row and no columns carries
  # nothing, so they go too
  expect_false(grepl("defVal", txt))
  expect_false(grepl("interpolation", txt))
  # what EGEO does declare stays
  expect_match(txt, "af.fx")
  expect_match(txt, "cap.up")
})

# @covers object_tree
test_that("a column is marked as a dimension or as a value", {
  skip_if_no_topia()
  txt <- paste(object_tree(topia$modules$electricity$repo[["ECOA"]]),
               collapse = "\n")
  expect_match(txt, "comm\\s+dim")        # where the value applies
  expect_match(txt, "cinp2use\\s+val")    # the value itself
  # a large dimension is counted, not listed
  w <- paste(object_tree(topia$modules$electricity$repo[["WWIN"]]),
             collapse = "\n")
  expect_match(w, "timeslice\\s+dim\\s+8760 members")
})

# @covers object_tree
test_that("no rows are printed, whatever the object's size", {
  skip_if_no_topia()
  # the 148,920-row series and the 105,120-row demand
  for (nm in c("WWIN", "DEM_ELC")) {
    t <- object_tree(topia$modules$electricity$repo[[nm]])
    expect_lt(length(t), 30L, label = nm)
  }
})

# @covers object_tree
test_that("the tree is a character vector with its own print method", {
  skip_if_no_topia()
  t <- object_tree(topia$modules$electricity$repo[["EGEO"]])
  expect_s3_class(t, "en_tree")
  expect_type(unclass(t), "character")
  # printed one line per entry, and the header is on stdout
  out <- utils::capture.output(print(t))
  expect_equal(length(out), length(t))
  expect_match(out[1], "EGEO")
})

# @covers object_tree
test_that("a non-S4 object is refused", {
  expect_error(object_tree(data.frame(a = 1)), "energyRt object")
  expect_error(object_tree(1:3), "energyRt object")
})

# @covers object_tree
test_that("it works on every declaration class", {
  skip_if_no_topia()
  repo <- topia$modules$electricity$repo
  for (nm in c("ECOA", "EWIN", "STG_ELC", "SUP_COA", "ELC", "DEM_ELC",
               "IMP_COA", "EXP_H2", "TBD_ELC_R02_R03", "WWIN", "LANDW")) {
    t <- object_tree(repo[[nm]])
    expect_s3_class(t, "en_tree")
    expect_match(t[1], nm, fixed = TRUE)
  }
})
