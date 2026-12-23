# The mTechVarom domain (value_on_window) must treat a NA key as a PER-ROW
# wildcard: one technology's year-NA varom row beside another's year-keyed
# rows makes the `year` column mixed, and a column-level fully-NA test
# silently dropped the NA rows from the window join -- the flat-varom
# technology's O&M (or a negative-varom credit) vanished from the LP while
# its pTechVarom values sat in the store looking correct.

test_that("a year-NA varom row survives the window join beside year-keyed rows", {
  A <- newTechnology(
    "TKEY", output = list(comm = "ELC"),
    varom = data.frame(year = c(2020, 2030), varom = c(2, 3)),
    invcost = data.frame(invcost = 100),
    vintage = data.frame(olife = 30L), cap2act = 1)
  B <- newTechnology(
    "TFLAT", output = list(comm = "ELC"),
    varom = data.frame(varom = -5),   # flat year-NA row -- the credit shape
    invcost = data.frame(invcost = 100),
    vintage = data.frame(olife = 30L), cap2act = 1)
  sc <- vt_interp(vt_model(A, B, name = "vw"), "vw")

  m <- as.data.frame(get_data_slot(sc@modInp@parameters$mTechVarom))
  expect_true("TKEY" %in% m$tech)
  # dropped before the row-wise wildcard fix:
  expect_true("TFLAT" %in% m$tech)
  # the window supplies the wildcarded years -- every milestone is covered
  expect_setequal(unique(m$year[m$tech == "TFLAT"]),
                  unique(m$year[m$tech == "TKEY"]))

  p <- as.data.frame(get_data_slot(sc@modInp@parameters$pTechVarom))
  expect_true(all(p$value[p$tech == "TFLAT"] == -5))
})

test_that("costs per commodity and per auxiliary flow alone reach the objective", {
  skip_if_no_solver()
  mk <- function(...) newTechnology(
    "TX", input = list(comm = "COA"), output = list(comm = "ELC"),
    aux = list(acomm = "SO2"), aeff = list(acomm = "SO2", act2aout = 2),
    invcost = data.frame(invcost = 10), olife = 30, cap2act = 1, ...)
  cost <- function(nm, ...) {
    sc <- vt_solve(vt_interp(vt_model(mk(...), newCommodity("SO2"), name = nm), nm))
    v <- function(n) {
      d <- getData(sc, n, merge = TRUE)
      if (is.null(d)) 0 else sum(d$value)
    }
    act <- getData(sc, "vTechAct", tech = "TX", merge = TRUE)
    c(varom = v("vTechVarom"), act = sum(act$value))
  }
  a <- cost("cv", varom = data.frame(comm = "ELC", cvarom = 0.5))
  expect_gt(a[["act"]], 0)
  expect_equal(a[["varom"]], 0.5 * a[["act"]], tolerance = 1e-6)
  b <- cost("av", varom = data.frame(acomm = "SO2", avarom = 0.25))
  expect_equal(b[["varom"]], 0.25 * 2 * b[["act"]], tolerance = 1e-6)
})
