# @covers getData.scenario .process_selection .process_match .variant_names depth=S backends=glpk

# The id column of a process in getData(): one name for every class, and
# selection by the name of a process, of the base of its variants, or by
# patterns.

gp_solved <- local({
  s <- NULL
  function() {
    if (is.null(s)) {
      s <<- vt_solve(vt_interp(vt_model(
        newTechnology("EWIN", output = list(comm = "ELC"),
                      invcost = data.frame(vintage = c("2020", "2025"),
                                           invcost = c(150, 140)),
                      afs = data.frame(timeslice = "ANNUAL", afs.up = 0.4),
                      vintage = data.frame(vintage = c("2020", "2025"),
                                           start = c(2020, 2025),
                                           end = c(2024, Inf), olife = 25L),
                      cap2act = 1),
        name = "gp"), name = "gp"))
    }
    s
  }
})
gp_get <- function(...) {
  as.data.frame(suppressMessages(getData(gp_solved(), ..., merge = TRUE)))
}

test_that("the default names every class's column `process`", {
  skip_if_no_solver()
  for (v in list(c("vTechCap", "tech"), c("pSupCost", "sup"),
                 c("pDemand", "dem"))) {
    a <- gp_get(v[1])
    b <- gp_get(v[1], process = FALSE)
    expect_gt(nrow(a), 0L)
    expect_true("process" %in% names(a) && !v[2] %in% names(a), info = v[1])
    expect_true(v[2] %in% names(b) && !"process" %in% names(b), info = v[1])
    names(b)[names(b) == v[2]] <- "process"
    expect_equal(a, b, info = v[1])
  }
  both <- gp_get(c("pTechOlife", "pSupCost"))
  expect_true(all(c("ECOA", "SUP_COA") %in% both$process))
  expect_false(anyNA(both$process))
})

test_that("a filter by the model's own column holds under the default", {
  skip_if_no_solver()
  expect_equal(nrow(gp_get("vTechCap", tech_ = "2025$")), 0L)
  d <- gp_get("vTechCap", tech = "EWIN_VIN2020")
  expect_identical(unique(d$process), "EWIN_VIN2020")
  # a parameter is read whole, so the filter is applied in memory
  expect_gt(length(unique(gp_get("pTechOlife")$process)), 1L)
  d <- gp_get("pTechOlife", tech_ = "2025$")
  expect_identical(unique(d$process), "EWIN_VIN2025")
})

test_that("a name selects a process, or all the variants of a base", {
  skip_if_no_solver()
  expect_setequal(gp_get("pTechOlife", process = "EWIN")$process,
                  c("EWIN_VIN2020", "EWIN_VIN2025"))
  # only the first is built
  expect_setequal(gp_get("vTechCap", process = "EWIN")$process, "EWIN_VIN2020")
  expect_setequal(gp_get("pTechOlife", process = "EWIN_VIN2020")$process,
                  "EWIN_VIN2020")
  expect_setequal(gp_get("pTechOlife", process = c("ECOA", "EWIN"))$process,
                  c("ECOA", "EWIN_VIN2020", "EWIN_VIN2025"))
  # every table without a process is left out
  d <- suppressWarnings(getData(gp_solved(), process = "ECOA"))
  expect_true(length(d) > 0 && all(vapply(d, function(x)
    identical(unique(as.character(x$process)), "ECOA"), NA)))
})

test_that("patterns are alternatives, and narrow a selection by name", {
  skip_if_no_solver()
  expect_setequal(gp_get("pTechOlife", process_ = c("^ECOA", "2020$"))$process,
                  c("ECOA", "EWIN_VIN2020"))
  expect_setequal(gp_get("pTechOlife", process = "EWIN",
                         process_ = "2025")$process, "EWIN_VIN2025")
})

test_that("an unknown name is said, and an invalid `process` refused", {
  skip_if_no_solver()
  expect_warning(d <- getData(gp_solved(), "vTechCap", process = "NOPE",
                              merge = TRUE), "no process 'NOPE'")
  expect_equal(nrow(d), 0L)
  expect_error(getData(gp_solved(), "vTechCap", process = NA), "TRUE, FALSE or")
  expect_error(getData(gp_solved(), "vTechCap", process = 1), "TRUE, FALSE or")
})

test_that("a user's own new name of the column wins", {
  skip_if_no_solver()
  d <- gp_get("vTechCap", newNames = c(tech = "plant"))
  expect_true("plant" %in% names(d) && !"process" %in% names(d))
})

test_that("the option restores the class columns", {
  skip_if_no_solver()
  withr::local_options(energyRt.process_column = FALSE)
  expect_true("tech" %in% names(gp_get("vTechCap")))
  expect_true("process" %in% names(gp_get("vTechCap", process = TRUE)))
})

test_that("a model and an object follow the same rules", {
  mod <- vt_model(name = "gpm")
  d <- getData(mod, merge = TRUE)
  expect_true("process" %in% names(d) && !any(.process_dims %in% names(d)))
  # a commodity is not a process
  coa <- newCommodity("COA", emis = list(comm = "CO2", emis = 0.09))
  expect_true("comm" %in% names(getData(coa, "emis")[[1]]))
  expect_length(getData(coa, process = "COA"), 0L)
  expect_setequal(getData(mod, process = c("ECOA", "SUP_COA"), merge = TRUE)$process,
                  c("ECOA", "SUP_COA"))
  expect_setequal(getData(mod, process_ = c("^ECO", "^DEM"), merge = TRUE)$process,
                  c("ECOA", "DEM_ELC"))
  expect_warning(getData(mod, process = "NOPE", merge = TRUE), "no process 'NOPE'")
  expect_true("tech" %in% names(getData(mod, "invcost", merge = TRUE, process = FALSE)))
})
