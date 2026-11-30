# =========================================================================== #
# Process investment / operating windows.
#
# `.proc_windows()` reads `@vintage` for the investment window and
# `@capacity$stock` for exogenous capacity. Getting only the first meant a
# process whose window closes before the horizon -- `end = year - 1`, the way a
# converted model says "not investable" -- produced build_start > build_end and
# was drawn backwards, while its stock was not drawn at all.
# =========================================================================== #

pw_horizon <- function() newHorizon(2020:2050, intervals = 5)

pw_model <- function() {
  h <- pw_horizon()
  hs <- min(h@intervals$mid)
  newModel(
    name = "pw", desc = "", region = "R1", horizon = h,
    repo = newRepository(
      "pw_repo",
      # exogenous: window shut before the horizon, capacity given as stock
      newTechnology("T_STOCK", input = list(comm = "C"),
                    output = list(comm = "E"),
                    capacity = data.frame(region = "R1", year = c(2020, 2030),
                                          stock = c(10, 8)),
                    vintage = data.frame(end = hs - 1L), cap2act = 1),
      # investable with a finite life
      newTechnology("T_30", input = list(comm = "C"), output = list(comm = "E"),
                    invcost = data.frame(invcost = 100),
                    vintage = data.frame(olife = 30), cap2act = 1),
      # investable with no life at all -> mTechOlifeInf
      newTechnology("T_INF", input = list(comm = "C"), output = list(comm = "E"),
                    invcost = data.frame(invcost = 100), cap2act = 1)))
}

pw <- function() energyRt:::.proc_windows(pw_model(), horizon = pw_horizon())

test_that("a window that closes before the horizon is empty, never inverted", {
  w <- pw()
  expect_false(any(!is.na(w$build_start) & !is.na(w$build_end) &
                     w$build_end < w$build_start))
  r <- w[w$process == "T_STOCK", ]
  expect_true(is.na(r$build_start))
  expect_true(is.na(r$build_end))
  # and with no investment window there is no new-capacity tail either
  expect_true(is.na(r$oper_end))
})

test_that("exogenous stock is reported over the years it is declared for", {
  r <- pw()[pw()$process == "T_STOCK", ]
  expect_equal(r$stock_start, 2020)
  expect_equal(r$stock_end, 2030)
})

test_that("a process without stock reports none", {
  w <- pw()
  expect_true(all(is.na(w$stock_start[w$process %in% c("T_30", "T_INF")])))
})

test_that("a finite life runs the tail past the last build year", {
  r <- pw()[pw()$process == "T_30", ]
  expect_equal(r$oper_end, r$build_end + 30)
})

test_that("no olife is an infinite life, not a zero one", {
  h <- pw_horizon()
  r <- pw()[pw()$process == "T_INF", ]
  # runs to the end of the horizon rather than collapsing onto the build year
  expect_equal(r$oper_end, max(h@intervals$end))
  expect_gt(r$oper_end, r$build_end)
})

test_that("the plot builds, and every drawn segment runs forwards", {
  skip_if_not_installed("ggplot2")
  p <- plot_process_windows(pw_model())
  expect_s3_class(p, "ggplot")
  b <- ggplot2::ggplot_build(p)
  seg <- do.call(rbind, lapply(b$data, function(d) {
    if (!all(c("x", "xend") %in% names(d))) return(NULL)
    d[is.finite(d$x) & is.finite(d$xend), c("x", "xend"), drop = FALSE]
  }))
  expect_gt(nrow(seg), 0)
  expect_true(all(seg$xend >= seg$x))
  # the exogenous process contributes a bar even though it has no vintage window
  expect_true(any(seg$x == 2020 & seg$xend == 2030))
})

# --------------------------------------------------------------------------- #
# One window per VINTAGE. The resolver returns rows keyed by
# (vintage, region, cluster) and the reader took the first value, so a vintaged
# process showed only its earliest cohort -- which is the STOCK vintage, the
# one cohort that by construction cannot be built. Every investable vintage was
# hidden and the chart read as "no investment window from the base year on"
# (TOPIA's EWIN, ESOL, H2ELC and STG_ELC, 2026-11-29).
# --------------------------------------------------------------------------- #

pw_vintaged <- function() {
  h <- newHorizon(c(2025, 2030, 2040, 2050))
  newModel(
    name = "pwv", desc = "", region = "R1", horizon = h,
    repo = newRepository(
      "pwv_repo",
      newTechnology(
        "EWIN", input = list(comm = "C"), output = list(comm = "E"),
        cap2act = 1,
        # the stock cohort plus two investable ones, as TOPIA declares them
        capacity = data.frame(vintage = "2015", region = "R1", year = 2025,
                              stock = 3),
        vintage = data.frame(vintage = c("2015", "2030", "2045"),
                             start = c(2015, 2030, 2045),
                             end = c(2020, 2040, 2050),
                             olife = c(25, 30, 30))),
      newTechnology("ECOA", input = list(comm = "C"), output = list(comm = "E"),
                    cap2act = 1, invcost = data.frame(invcost = 100),
                    vintage = data.frame(start = 2010, end = 2030, olife = 30))
    ))
}

test_that("a vintaged process gets one window per vintage", {
  mod <- pw_vintaged()
  w <- energyRt:::.proc_windows(mod, horizon = mod@config@horizon)
  ew <- w[w$process == "EWIN", , drop = FALSE]
  expect_equal(nrow(ew), 3L)
  expect_setequal(as.character(ew$vintage), c("2015", "2030", "2045"))
  # each cohort keeps its OWN window, not the first one's
  expect_equal(ew$build_start[ew$vintage == "2030"], 2030)
  expect_equal(ew$build_end[ew$vintage == "2030"], 2040)
  expect_equal(ew$build_start[ew$vintage == "2045"], 2045)
  # ... and its own operating tail, end + olife
  expect_equal(ew$oper_end[ew$vintage == "2030"], 2070)
  # an un-vintaged process is unchanged, and keeps its bare name as the label
  co <- w[w$process == "ECOA", , drop = FALSE]
  expect_equal(nrow(co), 1L)
  expect_equal(co$label, "ECOA")
})

test_that("the stock bar is drawn on the vintage that declares the stock", {
  mod <- pw_vintaged()
  w <- energyRt:::.proc_windows(mod, horizon = mod@config@horizon)
  ew <- w[w$process == "EWIN", , drop = FALSE]
  expect_equal(ew$stock_start[ew$vintage == "2015"], 2025)
  # the investable cohorts own no stock
  expect_true(all(is.na(ew$stock_start[ew$vintage != "2015"])))
})

test_that("the label names the vintage only where a process has several", {
  mod <- pw_vintaged()
  w <- energyRt:::.proc_windows(mod, horizon = mod@config@horizon)
  expect_setequal(w$label[w$process == "EWIN"],
                  c("EWIN [2015]", "EWIN [2030]", "EWIN [2045]"))
  expect_equal(w$label[w$process == "ECOA"], "ECOA")
  # and the plot keys its y axis on the label, so the bars are distinguishable
  p <- plot_process_windows(mod, horizon = mod@config@horizon)
  expect_s3_class(p, "ggplot")
  expect_equal(length(unique(as.character(p$data$label))), 4L)
})
