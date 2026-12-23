# Report readability at scale: process-topology grouping, chart lumping,
# compact legends, and capped/scrollable tables.

.rs_skip_if_no_pandoc <- function() {
  testthat::skip_if_not_installed("rmarkdown")
  testthat::skip_if_not(rmarkdown::pandoc_available("2.0"), "pandoc >= 2.0")
}

# A "large" model in miniature: 4 process structures x n regions of
# region-prefixed technologies, all sharing 4 fuels.
.rs_big_model <- function(n_regions = 3) {
  regs <- paste0("R", seq_len(n_regions))
  fuels <- c(coal = "COA", gas = "GAS", bio = "BIO", oil = "OIL")
  objs <- list(newCommodity("ELC", unit = "GWh", timeframe = "ANNUAL"),
               newDemand("DEM_ELC", commodity = "ELC", unit = "GWh",
                         demand = data.frame(demand = 100)))
  for (f in fuels) {
    objs <- c(objs, list(
      newCommodity(f, unit = "GWh", timeframe = "ANNUAL"),
      # each fuel is supply-limited so the solution must USE several
      # process structures -- the lumping tests need a real mix
      newSupply(paste0("SUP_", f), commodity = f, unit = "GWh",
                supply = data.frame(cost = 5, ava.up = 120))))
  }
  for (r in regs) {
    for (i in seq_along(fuels)) {
      objs <- c(objs, list(newTechnology(
        paste0(r, "_", names(fuels)[i], "_pp"),
        desc = paste(names(fuels)[i], "power plant"),
        input = list(comm = fuels[[i]], unit = "GWh"),
        output = list(comm = "ELC", unit = "GWh"),
        ceff = data.frame(comm = fuels[[i]], cinp2use = 0.35 + 0.05 * i),
        invcost = data.frame(invcost = 800 + 100 * i),
        vintage = data.frame(olife = 30L), cap2act = 8.76)))
    }
  }
  newModel("RSBIG", desc = "scale fixture", region = regs,
           horizon = newHorizon(2025:2030, intervals = 3),
           data = do.call(newRepository, c(list("rs_repo"), objs)))
}

# --------------------------------------------------------------------------- #
# .mix_lump / .legend_compact (pure)
# --------------------------------------------------------------------------- #

test_that(".mix_lump lumps into Other and preserves mass", {
  f <- energyRt:::.mix_lump
  d <- data.frame(
    process = rep(c("a", "b", "c", "d", "dem"), each = 2),
    flow = rep(c(rep("generation", 4), "demand"), each = 2),
    region = rep(c("R1", "R2"), 5),
    year = 2030L,
    value = c(100, 90, 50, 45, 10, 9, 5, 4, 200, 190),
    stringsAsFactors = FALSE)
  out <- f(d, top_n = 2)
  expect_setequal(unique(out$process), c("a", "b", "Other", "dem"))
  # mass preserved per region (incl. the demand overlay untouched)
  for (r in c("R1", "R2")) {
    expect_equal(sum(out$value[out$region == r]),
                 sum(d$value[d$region == r]))
  }
  expect_equal(sum(out$value[out$process == "Other" & out$region == "R1"]),
               10 + 5)
  # identity cases
  expect_identical(f(d, top_n = NULL), d)
  expect_identical(f(d, top_n = Inf), d)
  expect_identical(f(d, top_n = 10), d)
  # collision guard
  d2 <- d
  d2$process[d2$process == "a"] <- "Other"
  out2 <- f(d2, top_n = 2)
  expect_true("Other processes" %in% out2$process)
})

test_that(".mix_lump keeps NA-valued grouping columns", {
  f <- energyRt:::.mix_lump
  d <- data.frame(process = c("a", "b", "c", "d"),
                  flow = "capacity", comm = NA_character_,
                  year = 2030L, value = c(10, 5, 2, 1),
                  stringsAsFactors = FALSE)
  out <- f(d, top_n = 1)
  expect_equal(sum(out$value), sum(d$value))   # NA comm rows not dropped
  expect_equal(out$value[out$process == "Other"], 8)
})

test_that(".legend_compact thresholds", {
  expect_length(energyRt:::.legend_compact(5), 0)
  cc <- energyRt:::.legend_compact(20)
  expect_gt(length(cc), 0)
})

# --------------------------------------------------------------------------- #
# report_tbl caps + scroll
# --------------------------------------------------------------------------- #

test_that("report_tbl scrolls in html and caps elsewhere", {
  d <- data.frame(i = 1:40, v = stats::rnorm(40))
  h <- paste(utils::capture.output(report_tbl(d, output = "html")), collapse = "\n")
  expect_match(h, "class='en-scroll'")
  expect_equal(lengths(regmatches(h, gregexpr("<tr", h))), 41L)  # 40 + head
  h2 <- paste(utils::capture.output(report_tbl(d, output = "html", scroll = FALSE)),
              collapse = "\n")
  expect_false(grepl("en-scroll", h2))
  w <- paste(utils::capture.output(report_tbl(d, output = "word", max_rows = 10)),
             collapse = "\n")
  expect_match(w, "\\.\\.\\. 30 more rows \\(of 40\\)")
  # the non-html safety cap
  big <- data.frame(i = 1:250, v = 1)
  l <- paste(utils::capture.output(report_tbl(big, output = "latex")),
             collapse = "\n")
  expect_match(l, "50 more rows \\(of 250\\)")
  # no footer when nothing dropped
  s <- paste(utils::capture.output(report_tbl(utils::head(d, 5), output = "word")),
             collapse = "\n")
  expect_false(grepl("more rows", s))
})

# --------------------------------------------------------------------------- #
# topology grouping
# --------------------------------------------------------------------------- #

test_that(".proc_groups groups region-replicated processes by structure", {
  mod <- .rs_big_model(3)
  procs <- getObjects(mod, "technology")
  expect_length(procs, 12L)
  grps <- energyRt:::.proc_groups(procs, draw = FALSE)
  expect_length(grps, 4L)                       # 4 structures, not 12
  expect_true(all(vapply(grps, function(g) g$n, integer(1)) == 3L))
  g1 <- grps[[1]]
  expect_length(g1$members, 3L)
  expect_true(g1$representative %in% g1$members)
  expect_true(is.data.frame(g1$ranges_df))
  expect_true("invcost" %in% g1$ranges_df$parameter)
  # identical member values collapse to a single number, not a range
  inv <- g1$ranges_df$range[g1$ranges_df$parameter == "invcost"]
  expect_false(grepl(" - ", inv))
  expect_true(is.data.frame(g1$detail_df) && nrow(g1$detail_df) == 3L)
  expect_match(g1$label, "-> ELC")
  # index stamped in display order
  expect_equal(vapply(grps, function(g) g$index, character(1)),
               paste0("G", seq_along(grps)))
  idx <- energyRt:::.proc_group_index_df(grps)
  expect_equal(idx$index, paste0("G", seq_along(grps)))
  expect_true(all(c("structure", "class", "n") %in% names(idx)))
})

test_that(".plot_windows_grouped labels rows by the group index", {
  skip_if_not_installed("ggplot2")
  mod <- .rs_big_model(2)
  grps <- energyRt:::.proc_groups(getObjects(mod, "technology"),
                                  draw = FALSE)
  w <- tryCatch(energyRt:::.proc_windows(mod), error = function(e) NULL)
  skip_if(is.null(w) || nrow(w) == 0, "no windows data from fixture")
  p <- energyRt:::.plot_windows_grouped(w, grps)
  expect_s3_class(p, "ggplot")
  expect_true(all(grepl("^G\\d+ \\(\\d+\\)$", levels(p$data$grp))))
  # user groups label rows by their names
  ug <- energyRt:::.report_groups_resolve(
    mod, list(Coal = "_coal_"), getObjects(mod, "technology"), draw = FALSE)
  pu <- energyRt:::.plot_windows_grouped(w, ug)
  expect_true(any(grepl("^Coal \\(", levels(pu$data$grp))))
})

test_that(".proc_groups renders one schematic per group", {
  mod <- .rs_big_model(2)
  procs <- getObjects(mod, "technology")
  grps <- energyRt:::.proc_groups(procs[1:4], draw = TRUE)
  drawn <- Filter(Negate(is.null),
                  lapply(grps, function(g) g$draw_file))
  expect_gt(length(drawn), 0)
  expect_true(all(file.exists(unlist(drawn))))
})

# --------------------------------------------------------------------------- #
# renders (pandoc-gated)
# --------------------------------------------------------------------------- #

test_that("default model report shows a sample of processes", {
  .rs_skip_if_no_pandoc()
  mod <- .rs_big_model(4)                        # 16 techs > the sample cap
  f <- suppressMessages(suppressWarnings(report(
    mod, format = "html", file = tempfile("rs_model_"), open = FALSE)))
  h <- paste(gsub("\\s+", " ", readLines(f, warn = FALSE)), collapse = " ")
  # the section headings: the table of contents lists each of them once more
  n_proc <- lengths(regmatches(h, gregexpr("_pp \\(technology\\)</h", h)))
  expect_equal(n_proc, 12L)                      # the sample, never all 16
  expect_match(h, "Sample of 12 of 16 processes")
  expect_false(grepl("Process-group index", h, fixed = TRUE))
  # pandoc figure captions: figcaption (pandoc 3) or p.caption (pandoc 2)
  expect_match(h, "figcaption|class=\"caption\"")
  expect_lt(file.size(f), 5e6)
})

test_that("report(groups=) renders named group sections", {
  .rs_skip_if_no_pandoc()
  mod <- .rs_big_model(2)
  f <- suppressMessages(suppressWarnings(report(
    mod, groups = list(Coal = "_coal_pp$", Gas = c("R1_gas_pp", "R2_gas_pp")),
    format = "html", file = tempfile("rs_grp_"), open = FALSE)))
  h <- paste(gsub("\\s+", " ", readLines(f, warn = FALSE)), collapse = " ")
  expect_match(h, "Coal \\(technology, n = 2\\)")
  expect_match(h, "Gas \\(technology, n = 2\\)")
  expect_match(h, "Ungrouped \\(sample of|Ungrouped \\(technology")
  expect_match(h, "Process-group index")
  expect_match(h, "Members")
})

test_that("misc$report_groups is the default; groups = FALSE ignores it", {
  .rs_skip_if_no_pandoc()
  mod <- .rs_big_model(2)
  mod@misc$report_groups <- list(Bio = "_bio_")
  f <- suppressMessages(suppressWarnings(report(
    mod, format = "html", file = tempfile("rs_misc_"), open = FALSE)))
  h <- paste(gsub("\\s+", " ", readLines(f, warn = FALSE)), collapse = " ")
  expect_match(h, "Bio \\(technology, n = 2\\)")
  f2 <- suppressMessages(suppressWarnings(report(
    mod, groups = FALSE, format = "html", file = tempfile("rs_nogrp_"),
    open = FALSE)))
  h2 <- paste(gsub("\\s+", " ", readLines(f2, warn = FALSE)), collapse = " ")
  expect_false(grepl("Bio (technology", h2, fixed = TRUE))
  # the spec is part of the render key: a different spec re-renders
  fb <- tempfile("rs_key_")
  suppressMessages(suppressWarnings(report(
    mod, groups = list(A = "_coal_"), format = "html", file = fb,
    open = FALSE)))
  expect_output(suppressWarnings(report(
    mod, groups = list(A = "_coal_"), format = "html", file = fb,
    open = FALSE)), "up to date")
  expect_false(any(grepl("up to date", utils::capture.output(
    suppressWarnings(report(
      mod, groups = list(B = "_gas_"), format = "html", file = fb,
      open = FALSE))))))
})

test_that("groups = 'topology' restores automatic grouping", {
  .rs_skip_if_no_pandoc()
  mod <- .rs_big_model(3)
  f <- suppressMessages(suppressWarnings(report(
    mod, groups = "topology", format = "html", file = tempfile("rs_topo_"),
    open = FALSE)))
  h <- paste(gsub("\\s+", " ", readLines(f, warn = FALSE)), collapse = " ")
  expect_match(h, "G1")
  expect_match(h, "n = 3")
  expect_match(h, "Process-group index")
})

test_that(".proc_sample is breadth-first over structures", {
  mod <- .rs_big_model(4)                        # 4 structures x 4 regions
  procs <- getObjects(mod, "technology")
  s <- energyRt:::.proc_sample(procs, 6L)
  expect_length(s, 6L)
  keys <- vapply(s, energyRt:::.proc_topology_key, character(1))
  expect_length(unique(keys), 4L)                # every structure represented
  expect_identical(energyRt:::.proc_sample(procs[1:3], 6L), procs[1:3])
})

test_that(".report_groups_resolve matches names and patterns", {
  mod <- .rs_big_model(2)
  procs <- getObjects(mod, "technology")
  g <- energyRt:::.report_groups_resolve(
    mod, list(Coal = "_coal_", One = "R1_gas_pp"), procs, draw = FALSE)
  expect_equal(vapply(g, function(x) x$index, character(1)),
               c("Coal", "One", "Ungrouped"))
  expect_setequal(g[[1]]$members, c("R1_coal_pp", "R2_coal_pp"))
  expect_equal(g[[2]]$members, "R1_gas_pp")
  expect_length(g[[3]]$members, 5L)              # the rest, all sampled
  expect_warning(energyRt:::.report_groups_resolve(
    mod, list(None = "nomatch"), procs, draw = FALSE), "matches no")
  expect_length(energyRt:::.report_groups_resolve(mod, FALSE, procs), 0L)
})

test_that("model report renders the weather CF table and heatmaps", {
  .rs_skip_if_no_pandoc()
  ts <- paste0("s1_h0", 1:4)
  objs <- list(
    newCommodity("ELC", unit = "GWh", timeframe = "ANNUAL"),
    newDemand("DEM_TS", commodity = "ELC", unit = "GWh",
              demand = data.frame(region = rep(c("R1", "R2"), each = 4),
                                  timeslice = rep(ts, 2), demand = 1:8)))
  for (i in 1:3) objs <- c(objs, list(newWeather(
    paste0("WWIN_c", i), unit = "1",
    weather = data.frame(region = rep(c("R1", "R2"), each = 4),
                         timeslice = rep(ts, 2),
                         wval = i * seq(0.1, 0.8, length.out = 8)))))
  mod <- newModel("RSW", region = c("R1", "R2"),
                  horizon = newHorizon(2025:2030, intervals = 3),
                  data = do.call(newRepository, c(list("rw_repo"), objs)))
  f <- suppressMessages(suppressWarnings(report(
    mod, format = "html", file = tempfile("rs_wh_"), open = FALSE)))
  h <- paste(gsub("\\s+", " ", readLines(f, warn = FALSE)), collapse = " ")
  expect_match(h, "Average factors")
  expect_match(h, "unweighted mean over timeslices")
})

test_that("model report renders the ex-ante levcost comparison", {
  .rs_skip_if_no_pandoc()
  mod <- .rs_big_model(2)
  f <- suppressMessages(suppressWarnings(report(
    mod, levcost = TRUE, format = "html", file = tempfile("rs_lc_"),
    open = FALSE)))
  h <- paste(readLines(f, warn = FALSE), collapse = "\n")
  expect_match(h, "Levelized costs \\(ex-ante\\)")
  expect_match(h, "most expensive first")
})

test_that("a tech datasheet from a container carries the peers chart", {
  .rs_skip_if_no_pandoc()
  mod <- .rs_big_model(2)
  nm1 <- names(getObjects(mod, "technology"))[1]
  f <- suppressMessages(suppressWarnings(report(
    mod, name = nm1, format = "html", file = tempfile("rs_peer_"),
    open = FALSE)))
  # pandoc reflows long lines: collapse whitespace before matching
  h <- paste(gsub("\\s+", " ", readLines(f, warn = FALSE)), collapse = " ")
  expect_match(h, "Levelized cost vs peers")
  # the section note is HTML text (the chart caption lives in the PNG)
  expect_match(h, "same structure, priced with the same assumptions")
})

test_that("template='full' resolves the full model template", {
  .rs_skip_if_no_pandoc()
  mod <- .rs_big_model(2)
  f <- suppressMessages(suppressWarnings(report(
    mod, template = "full", groups = "topology", format = "html",
    file = tempfile("rs_full_"), open = FALSE)))
  h <- paste(readLines(f, warn = FALSE), collapse = "\n")
  expect_match(h, "Per-member parameters")
})

test_that("template='summary' resolves the model summary", {
  .rs_skip_if_no_pandoc()
  mod <- .rs_big_model(2)
  f <- suppressMessages(suppressWarnings(report(
    mod, template = "summary", format = "html",
    file = tempfile("rs_sum_"), open = FALSE)))
  h <- paste(readLines(f, warn = FALSE), collapse = "\n")
  expect_match(h, "Model summary|Model report")
  expect_false(grepl("## Processes", h, fixed = TRUE))
  expect_false(grepl("Members", h, fixed = TRUE))
})

# --------------------------------------------------------------------------- #
# solved-scenario side (glpk-gated)
# --------------------------------------------------------------------------- #

.rs_solved <- local({
  sol <- NULL
  function() {
    if (is.null(sol)) {
      s <- interpolate_model(.rs_big_model(2), name = "rs_scen",
                             verbose = FALSE)
      sol <<- suppressMessages(solve_scenario(s, solver = "glpk"))
    }
    sol
  }
})

test_that("getMix(top_n=) lumps without losing mass", {
  skip_if_no_solver()
  sol <- .rs_solved()
  full <- getMix(sol, "generation")
  n_procs <- length(unique(full$process[full$flow != "demand"]))
  expect_gt(n_procs, 1L)                        # fixture sanity
  lumped <- getMix(sol, "generation", top_n = 1)
  expect_true("Other" %in% lumped$process)
  expect_lte(length(unique(lumped$process[lumped$flow != "demand"])), 2L)
  expect_equal(sum(lumped$value), sum(full$value))
  # per year too
  for (y in unique(full$year)) {
    expect_equal(sum(lumped$value[lumped$year == y]),
                 sum(full$value[full$year == y]))
  }
  # top_n >= process count is the identity
  expect_equal(getMix(sol, "generation", top_n = 99), full)
})

# Covers the R API: getMix()
test_that("getMix() reports a converting storage as generation", {
  skip_if_no_solver()
  sl <- paste0("s", 1:4)
  # water for half of the demand arrives in s1; the battery, filled in s1,
  # serves the rest
  mod <- newModel("mx", repo = newRepository("mx_repo",
    newCommodity("ELC", timeframe = "SL"), newCommodity("HYD", timeframe = "SL"),
    newSupply("RIV", commodity = "HYD",
              supply = data.frame(timeslice = sl, ava.up = c(10, 0, 0, 0))),
    newSupply("SUP", commodity = "ELC",
              supply = data.frame(timeslice = sl, cost = 1,
                                  ava.up = c(100, 0, 0, 0))),
    newStorage("RES", region = "R1", input = data.frame(comm = "HYD"),
               output = data.frame(comm = "ELC"),
               storage = data.frame(comm = "HYD"),
               capacity = data.frame(out.ncap.up = 10 / (8760 * 0.25)),
               vintage = data.frame(olife = 30),
               invcost = data.frame(out.invcost = 1, stg.invcost = 0)),
    newStorage("BAT", commodity = "ELC", vintage = data.frame(olife = 30),
               invcost = data.frame(out.invcost = 50, stg.invcost = 0)),
    newDemand("DEM", commodity = "ELC",
              demand = data.frame(timeslice = c("s3", "s4"), demand = 10))),
    calendar = newCalendar(timetable = make_timetable(
      struct = list(ANNUAL = "ANNUAL", SL = sl)), name = "mx_cal"),
    region = "R1", horizon = newHorizon(2025), discount = 0)
  s <- suppressMessages(suppressWarnings(interpolate_model(mod, name = "mx_s",
                                                           verbose = FALSE)))
  s <- suppressMessages(solve_scenario(s, solver = "glpk"))
  elc <- getMix(s, "generation")
  flows <- function(m, p) sort(unique(m$flow[m$process == p & m$value != 0]))
  expect_equal(flows(elc, "RES"), "generation")
  expect_gt(sum(elc$value[elc$process == "RES"]), 0)
  expect_equal(flows(elc, "BAT"), c("storage-in", "storage-out"))
  # the water side of the same plant
  hyd <- getMix(s, "generation", comm = "HYD")
  expect_equal(flows(hyd, "RES"), "consumption")
  expect_lt(sum(hyd$value[hyd$process == "RES"]), 0)
})

test_that("autoplot(scenario) builds with the default lumping", {
  skip_if_no_solver()
  skip_if_not_installed("ggplot2")
  sol <- .rs_solved()
  p <- ggplot2::autoplot(sol, "generation")
  expect_s3_class(p, "ggplot")
  b <- ggplot2::ggplot_build(p)
  expect_true(nrow(b$data[[1]]) > 0)
})

test_that("scenario report renders the ex-post levcost comparison", {
  .rs_skip_if_no_pandoc()
  skip_if_no_solver()
  sol <- .rs_solved()
  f <- suppressMessages(suppressWarnings(report(
    sol, levcost = TRUE, format = "html", file = tempfile("rs_slc_"),
    open = FALSE)))
  h <- paste(readLines(f, warn = FALSE), collapse = "\n")
  expect_match(h, "Levelized costs \\(ex-post\\)")
  expect_match(h, "most expensive first")
})

test_that("scenario summary template renders its sections", {
  .rs_skip_if_no_pandoc()
  skip_if_no_solver()
  sol <- .rs_solved()
  f <- suppressMessages(suppressWarnings(report(
    sol, template = "summary", format = "html",
    file = tempfile("rs_ssum_"), open = FALSE)))
  h <- paste(readLines(f, warn = FALSE), collapse = "\n")
  expect_match(h, "Costs \\(total over the horizon\\)")
  expect_match(h, "TOTAL")
  expect_false(grepl("Solution checks", h, fixed = TRUE))
  expect_false(grepl("Results on the map", h, fixed = TRUE))
})
