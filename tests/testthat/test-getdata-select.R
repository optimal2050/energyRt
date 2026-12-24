# @covers getData .gd_class_select .gd_comm_keep apply_to_scenario_data get_process_comm depth=I

# Selection on a container. Three things used to be impossible or silently
# wrong:
#
#   * `class =` reached the ROW filter, where `.filter_object_df()` skips a
#     column it does not find -- and the `class` column is stamped after that
#     filter runs, so the call filtered nothing and looked like it worked;
#   * `comm =` is a row filter, and a slot without a `comm` column passes every
#     row, so it could not select objects at all;
#   * `merge = TRUE` kept only `.known_set_dims` as id columns, and neither
#     `cluster` nor `vintage` was in it, so a clustered or vintaged declaration
#     lost its key.

gs_repo <- function() {
  newRepository(
    "gs",
    newCommodity("ELC", unit = "GWh"),
    newCommodity("COA", unit = "PJ"),
    newDemand("DEM_A", commodity = "ELC", unit = "GWh",
              demand = data.frame(region = "R1", year = c(2020, 2030),
                                  demand = c(10, 20))),
    newDemand("DEM_B", commodity = "ELC", unit = "GWh",
              demand = data.frame(region = "R1", year = c(2020, 2030),
                                  demand = c(1, 2))),
    newSupply("SUP_COA", commodity = "COA",
              supply = data.frame(region = "R1", year = c(2020, 2030),
                                  ava.up = c(100, 200))),
    newTechnology("ECOA", input = list(comm = "COA"),
                  output = list(comm = "ELC"),
                  capacity = data.frame(region = "R1", year = 2020,
                                        stock = 5))
  )
}

test_that("class = selects object classes on a container", {
  repo <- gs_repo()
  all <- getData(repo, merge = TRUE, process = FALSE)
  expect_gt(length(unique(all$class)), 1L)

  dem <- getData(repo, class = "demand", merge = TRUE, process = FALSE)
  expect_identical(unique(dem$class), "demand")
  expect_setequal(unique(as.character(dem$dem)), c("DEM_A", "DEM_B"))

  two <- getData(repo, class = c("demand", "supply"), merge = TRUE, process = FALSE)
  expect_setequal(unique(two$class), c("demand", "supply"))
})

test_that("class = accepts all-negative and refuses mixed signs", {
  repo <- gs_repo()
  neg <- getData(repo, class = "-demand", merge = TRUE)
  expect_false("demand" %in% unique(neg$class))
  expect_gt(length(unique(neg$class)), 0L)

  expect_error(getData(repo, class = c("demand", "-supply"), merge = TRUE),
               "keep some or drop some")
})

test_that("an unknown class is refused, naming the legal set", {
  expect_error(getData(gs_repo(), class = "technolgy", merge = TRUE),
               "unknown class")
  # a legal class the container happens not to hold selects nothing
  expect_equal(nrow(getData(gs_repo(), class = "storage", merge = TRUE)), 0L)
})

test_that("class = guards a single object too", {
  dem <- newDemand("D", commodity = "ELC", unit = "GWh",
                   demand = data.frame(region = "R1", year = 2020, demand = 1))
  expect_gt(nrow(getData(dem, class = "demand", merge = TRUE)), 0L)
  expect_equal(nrow(getData(dem, class = "supply", merge = TRUE)), 0L)
})

test_that("comm = selects OBJECTS on a container, then filters rows", {
  repo <- gs_repo()
  elc <- getData(repo, comm = "ELC", merge = TRUE, process = FALSE)
  # the coal supply does not touch ELC and must be gone entirely, including its
  # `ava.up` rows, which carry no `comm` column to filter on -- before this,
  # those rows passed the row filter untouched
  expect_false("ava.up" %in% unique(elc$param))
  expect_false("SUP_COA" %in% as.character(elc[["sup"]]))
  # a technology that OUTPUTS ELC is kept, and keeps its comm-less slots
  expect_true("ECOA" %in% as.character(elc$tech))
  expect_true("stock" %in% unique(elc$param))
})

test_that("an emitted species does not select the commodity that emits it", {
  repo <- newRepository(
    "e",
    newCommodity("COA", unit = "PJ",
                 emis = data.frame(comm = "CO2", unit = "Mt/PJ", emis = 0.0946)),
    newCommodity("CO2", unit = "Mt"))
  objs <- getObjects(repo, class = "commodity")
  keep <- .gd_comm_keep(objs, "CO2", repo)
  expect_true(keep[["CO2"]])    # its own name
  expect_false(keep[["COA"]])   # only emits it; an emission is not a flow
  # and the row filter still reaches the emission factor itself
  d <- getData(repo, comm = "CO2", merge = TRUE)
  expect_equal(nrow(d), 0L)
})

test_that("a commodity object is selected by its own name", {
  repo <- gs_repo()
  objs <- getObjects(repo, class = "commodity")
  keep <- .gd_comm_keep(objs, "ELC", repo)
  expect_true(keep[["ELC"]])
  expect_false(keep[["COA"]])
})

test_that("merge = TRUE keeps cluster and vintage", {
  expect_true(all(c("cluster", "vintage") %in% .known_set_dims))
  tech <- newTechnology(
    "T", input = list(comm = "COA"), output = list(comm = "ELC"),
    capacity = data.frame(vintage = c("V1", "V2"), region = "R1",
                          year = 2020, stock = c(1, 2)))
  d <- getData(tech, merge = TRUE)
  expect_true("vintage" %in% names(d))
  expect_setequal(unique(as.character(d$vintage)), c("V1", "V2"))
})

test_that("the process walker reaches a repository and a model", {
  repo <- gs_repo()
  mod <- newModel("m", data = repo, region = "R1")
  for (x in list(repo, mod)) {
    refs <- get_process_comm(x)
    expect_true(is.list(refs))
    expect_setequal(refs$ECOA, c("COA", "ELC"))
  }
  # and a scenario still answers as before
  expect_setequal(get_process_comm(repo)$DEM_A, "ELC")
})

test_that("get_process_comm(return_list = FALSE) returns a two-column frame", {
  df <- get_process_comm(gs_repo(), return_list = FALSE)
  expect_true(is.data.frame(df))
  expect_identical(colnames(df), c("process", "comm"))
  expect_true(all(c("ECOA") %in% df$process))
  expect_setequal(df$comm[df$process == "ECOA"], c("COA", "ELC"))
})

# -----------------------------------------------------------------------------
# Variant provenance columns
# -----------------------------------------------------------------------------
# `variants = TRUE` joins `class`/`base`/`vintage`/`cluster` onto the result.
# A model with variants used to put all four on EVERY result, so a query about
# an import carried four all-NA columns. They are dropped together, and only
# when nothing matched: once one row is a variant the NAs are informative, and
# a dimension the variants do not use (a clustered technology with no vintage
# labels) is legitimately empty.

test_that("provenance columns are dropped only when nothing matched", {
  prov <- c("class", "base", "vintage", "cluster")
  tv <- data.frame(name = c("EWIN_CLa", "EWIN_CLb"), class = "technology",
                   base = "EWIN", vintage = NA_character_,
                   cluster = c("a", "b"), stringsAsFactors = FALSE)

  # nothing matched -> all four go
  x <- data.frame(imp = c("UNSERVED", "UNSERVED"), value = c(1, 2),
                  stringsAsFactors = FALSE)
  # the join keys on a process dimension; `imp` is one
  out <- .attach_variants(x, tv)
  expect_false(any(prov %in% names(out)))
  expect_identical(names(out), names(x))

  # one row matched -> all four stay, and the non-variant row reads NA
  y <- data.frame(tech = c("EWIN_CLa", "ECOA"), value = c(1, 2),
                  stringsAsFactors = FALSE)
  out <- .attach_variants(y, tv)
  expect_true(all(prov %in% names(out)))
  expect_identical(out$base, c("EWIN", NA_character_))
  # `vintage` is empty because these variants are clustered, not vintaged --
  # that is not a reason to drop the set
  expect_true(all(is.na(out$vintage)))
})

test_that("getObjects(class = ) takes a vector of classes", {
  # `.getNames()` looped per class only for `class = NULL`; a vector reached
  # the single-class branch, whose `sapply(..., class) == cls` recycles against
  # the object list. Measured before the fix on this repository: two of the six
  # objects came back for `c("demand", "supply")`, with no warning.
  repo <- gs_repo()
  dem <- names(getObjects(repo, class = "demand"))
  sup <- names(getObjects(repo, class = "supply"))
  two <- names(getObjects(repo, class = c("demand", "supply")))
  expect_setequal(dem, c("DEM_A", "DEM_B"))
  expect_setequal(sup, "SUP_COA")
  expect_setequal(two, c(dem, sup))

  # `NULL` is every class the repository carries; `character(0)` is none.
  expect_setequal(names(getObjects(repo)),
                  c("ELC", "COA", "DEM_A", "DEM_B", "SUP_COA", "ECOA"))
  expect_length(getObjects(repo, class = character(0)), 0L)

  # `getNames()` is the same selection, names only.
  expect_setequal(getNames(repo, class = c("demand", "supply")), two)
})
