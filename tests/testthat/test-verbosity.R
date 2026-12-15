# @covers .verbose_level .verbose_publish .resolve_verbose_arg .step .step_done .step_banner .import_summary_line depth=I

# `verbose` is a LEVEL, and a call's level wins while it runs.
#
# It used to be two channels that disagreed: the gated emitters (`.say`,
# `.cat`, `.say2`, `.alert_*`) read `options(energyRt.verbose)` and take no
# argument, so a call's `verbose = FALSE` silenced only its own
# `if (arg$verbose) cat()` lines, and `verbose = 2` could not raise detail at
# all. The level is therefore PUBLISHED as that option for the call's duration,
# and `verbose` itself stays the logical every `isTRUE(verbose)` gate in the
# package tests -- a numeric would silently switch all 94 of them off, since
# `isTRUE(1)` and `isTRUE(2)` are both FALSE.

vb_with <- function(level, code) {
  op <- options(energyRt.verbose = level)
  on.exit(options(op), add = TRUE)
  force(code)
}

vb_level <- function() {
  energyRt:::.as_report_level(options::opt("verbose", env = "energyRt"))
}

test_that("a number is itself, FALSE is 0, and TRUE never lowers the level", {
  vb_with(1, {
    expect_equal(.verbose_level(0), 0)
    expect_equal(.verbose_level(2), 2)
    expect_equal(.verbose_level(FALSE), 0)
    expect_equal(.verbose_level(TRUE), 1)
    # no opinion expressed -> whatever is set
    expect_equal(.verbose_level(NULL), 1)
    expect_equal(.verbose_level(NA), 1)
  })
  # the case that makes `verbose = 2` work end to end: the composite verbs hand
  # `verbose` down as a LOGICAL, so a bare TRUE must not demote an outer 2
  vb_with(2, {
    expect_equal(.verbose_level(TRUE), 2)
    expect_equal(.verbose_level(FALSE), 0)   # ... but FALSE still silences
    expect_equal(.verbose_level(1), 1)       # ... and an explicit 1 lowers it
  })
})

test_that("a published level is in force inside the call and restored after", {
  f <- function(verbose) {
    v <- .verbose_publish(verbose)
    list(level = vb_level(), logical = v, mm = getOption("multimod.verbose"))
  }
  vb_with(1, {
    got <- f(2)
    expect_equal(got$level, 2)
    expect_true(got$logical)
    expect_true(got$mm)            # multimod's own option is borrowed too
    expect_equal(vb_level(), 1)    # and both are restored
  })
  vb_with(1, {
    got <- f(FALSE)
    expect_equal(got$level, 0)
    expect_false(got$logical)
    expect_false(got$mm)
    expect_equal(vb_level(), 1)
  })
})

test_that("the level is restored when the call fails", {
  g <- function() { .verbose_publish(0); stop("boom") }
  vb_with(1, {
    expect_error(g(), "boom")
    expect_equal(vb_level(), 1)
  })
})

test_that("a level reaches the emitters, which take no argument", {
  h <- function(verbose) {
    .verbose_publish(verbose)
    .say("action")
    .say2("detail")
    invisible()
  }
  vb_with(1, {
    expect_output(h(2), "action\ndetail")
    expect_output(h(1), "action")
    # the defect this closes: `.say2()` consulted the option alone, so a call
    # could not raise detail
    expect_false(any(grepl("detail", utils::capture.output(h(1)))))
    expect_silent(h(0))
  })
})

test_that("`verbose` through `...` is resolved and published", {
  k <- function(...) {
    arg <- .resolve_verbose_arg(list(...))
    list(verbose = arg$verbose, level = vb_level())
  }
  vb_with(1, {
    expect_equal(k(verbose = 2)$level, 2)
    expect_true(k(verbose = 2)$verbose)        # a LOGICAL onward
    expect_equal(k(verbose = FALSE)$level, 0)
    expect_false(k(verbose = FALSE)$verbose)
    expect_equal(vb_level(), 1)
  })
  # `echo` is the pre-0.90 spelling and still works, with one warning
  vb_with(1, expect_warning(k(echo = FALSE), "renamed"))
})

# -----------------------------------------------------------------------------
# Stage lines
# -----------------------------------------------------------------------------

test_that("a stage is accounted for even when it is not printed", {
  .interp_stages_reset()
  expect_silent({ .step(FALSE, "quiet stage"); .step_done(FALSE) })
  st <- .step_stages()
  expect_true(is.data.frame(st))
  expect_true("quiet stage" %in% st$stage)
  expect_true(is.numeric(st$secs))
})

test_that("a printed stage names itself and closes with its time", {
  .interp_stages_reset()
  # a stage has a line of its own at level 2
  vb_with(2, {
    out <- utils::capture.output({ .step(TRUE, "loud stage"); .step_done(TRUE) })
  })
  expect_match(out, "^loud stage \\([0-9.]+s\\)$", all = FALSE)
})

test_that("at level 1 a console that cannot redraw keeps the stage as a line", {
  .interp_stages_reset()
  local_mocked_bindings(.step_dyn_tty = function() FALSE)
  vb_with(1, {
    out <- utils::capture.output({ .step(TRUE, "plain stage"); .step_done(TRUE) })
  })
  expect_length(out, 1L)
  expect_match(out, "plain stage$")
})

test_that("the import reports itself in one line", {
  log <- list(
    sets = list(a = list(status = "populated"), b = list(status = "empty")),
    parameters = list(p1 = list(status = "linked", n_rows = 10, resolvable = TRUE),
                      p2 = list(status = "linked", n_rows = 0, resolvable = FALSE)),
    mappings = list(m1 = list(status = "linked", n_rows = 5, resolvable = TRUE)))
  ln <- .import_summary_line(log)
  expect_length(ln, 1L)
  expect_match(ln, "2/2 parameters")
  expect_match(ln, "1/1 mappings")
  expect_match(ln, "1/2 sets")
  expect_match(ln, "15 rows")
  expect_match(ln, "2 symbols with data, 1 at their defaults")
})

# -----------------------------------------------------------------------------
# What the generated backend scripts narrate
# -----------------------------------------------------------------------------
# Pyomo's template declared `verbose = True` with 232 prints behind it and
# nothing ever set it; Julia's had no flag at all, and energyRt INJECTED one
# `println` per parameter into the data script. Both now carry two tiers, and
# the level a write runs at decides them. GLPK and GAMS narrate only into their
# own files (314 of GLPK's 314 `printf`s redirect), so they have nothing here.

vb_written <- function(preset, level, run) {
  path <- file.path(tempdir(), "vb-gen", paste0("vb", run))
  unlink(dirname(path), recursive = TRUE)
  sc <- suppressWarnings(suppressMessages(
    interpolate_model(sp_tech(c(100, 100, 100), optret = FALSE, name = "vbgen"),
                      name = "vbgen", path = path, verbose = FALSE)))
  s <- suppressWarnings(suppressMessages(
    write_model(sc, solver = solver_options[[preset]], run = run,
                verbose = level)))
  d <- file.path(s@path, "runs", run)
  fs <- list.files(d, full.names = TRUE, recursive = TRUE)
  lapply(stats::setNames(nm = basename(fs)), function(f) {
    readLines(fs[basename(fs) == f][1], warn = FALSE)
  })
}

test_that("the Pyomo script's two tiers follow the level", {
  skip_on_cran()
  flags <- function(lvl, run) {
    ln <- vb_written("pyomo_highs", lvl, run)[["energyRt.py"]]
    grep("^verbose2? = ", ln, value = TRUE)
  }
  expect_identical(flags(FALSE, "pyf"), c("verbose = False", "verbose2 = False"))
  expect_identical(flags(TRUE, "pyt"), c("verbose = True", "verbose2 = False"))
  expect_identical(flags(2, "py2"), c("verbose = True", "verbose2 = True"))
})

test_that("the Julia script's two tiers follow the level", {
  skip_on_cran()
  got <- function(lvl, run) {
    w <- vb_written("julia_highs", lvl, run)
    list(flags = grep("^verbose2? = ", w[["energyRt.jl"]], value = TRUE),
         # every parameter announces itself to the narration layer, at every
         # level: the flags above decide whether that becomes a bar tick or a
         # printed line. (It used to be the WRITER that omitted the call below
         # level 2, which left the bar no total to count against.)
         hooks = sum(startsWith(w[["data.jl"]] %||% character(), 'en_begin("')),
         totals = grep("^en_n_(par|var|eq) = ", w[["energyRt.jl"]],
                       value = TRUE))
  }
  g1 <- got(TRUE, "jlt")
  expect_identical(g1$flags, c("verbose = true", "verbose2 = false"))
  g2 <- got(2, "jl2")
  expect_identical(g2$flags, c("verbose = true", "verbose2 = true"))

  # the hooks are the same either way, and there are as many as there are
  # parameters -- the bar's total is counted, not guessed
  expect_gt(g1$hooks, 50L)
  expect_equal(g1$hooks, g2$hooks)
  n_par <- as.integer(sub(".*= ", "", grep("en_n_par", g1$totals, value = TRUE)))
  expect_equal(n_par, g1$hooks)
  # and the equation/variable totals are non-zero, read off the template
  for (k in c("en_n_var", "en_n_eq")) {
    expect_gt(as.integer(sub(".*= ", "", grep(k, g1$totals, value = TRUE))), 50L)
  }
})

# ---- a run directory is reported in three parts ---------------------------- #
# `mm_run()` is handed a directory and nothing else, so it cannot use
# `.run_banner_items()`, which needs a scenario. A run path is long enough to
# wrap a terminal, and the directory may belong to another project than the
# session's -- the usual case for a detached solve.

# @covers mm_run
test_that("a run directory splits into project, scenario and run", {
  p <- .run_dir_parts(paste0("C:/Users/x/Documents/R/IDEEA-dev/projects/",
                             "electricity-pooled/scenarios/",
                             "REF_r1-IDEEA_ELE_reg1-d365_h24-Y2025_2060/",
                             "runs/mm_cuopt_wsl"))
  expect_named(p, c("project", "scenario", "run"))
  expect_equal(unname(p["run"]), "mm_cuopt_wsl")
  expect_equal(unname(p["scenario"]),
               "REF_r1-IDEEA_ELE_reg1-d365_h24-Y2025_2060")
  expect_match(unname(p["project"]), "electricity-pooled$")
  # backslashes are normalised, since this is a Windows path on the way in
  b <- .run_dir_parts(paste0("D:", "\\", "proj", "\\", "scenarios", "\\",
                             "S1", "\\", "runs", "\\", "glpk"))
  expect_equal(unname(b["run"]), "glpk")
})

# @covers mm_run
test_that("a path outside the layout is reported whole, not guessed at", {
  p <- .run_dir_parts("D:/scratch/odd/place")
  expect_named(p, "dir")
  expect_equal(unname(p), "D:/scratch/odd/place")
  # a scenarios/ with no runs/ is not the layout either
  q <- .run_dir_parts("D:/proj/scenarios/S1")
  expect_named(q, "dir")
})

# ---- the progress bars ----------------------------------------------------- #
# The item being loaded is named ON the bar, in a fixed-width label, with
# `barlen` left unset so the bar fills whatever the terminal leaves after it.
# That pair is what makes it work: an EXPLICIT barlen is reduced by any growth
# in the label (ProgressMeter holds the total width constant), so a long name
# squeezed the bar to nothing. The index signature is dropped --
# `eqTechGrp2Sng(tech, region, group, commp, year, timeslice)` is 55
# characters and says nothing a progress line needs.

# @covers write_model
test_that("the Julia bar names its item on the bar itself", {
  skip_on_cran()
  w <- vb_written("julia_highs", TRUE, "jlbar")
  jl <- w[["energyRt.jl"]]
  one <- paste(jl, collapse = "|")
  # the label carries phase and item, through `desc`
  expect_true(any(grepl("next!(en_prog[]; desc = en_fit(", jl, fixed = TRUE)))
  expect_true(any(grepl("en_name(en_item[])", jl, fixed = TRUE)))
  # the signature is cut at the bracket, and the field has a fixed width
  expect_true(any(grepl("en_name(s::AbstractString) = first(split(s,", jl,
                        fixed = TRUE)))
  expect_match(one, "en_fit.*w::Int = 34")
  # the bar has a fixed length, so the line does not follow the console width
  expect_true(any(grepl("barlen = 20", jl, fixed = TRUE)))
  # the solver's log follows the section rule with no label line between
  expect_false(any(grepl('@printf("  %-14s\\n", name)', jl, fixed = TRUE)))
  # the hand-back to the calling session is ruled off
  expect_true(any(grepl('en_rule(string("julia: finished "', jl, fixed = TRUE)))
  # black and white
  expect_true(any(grepl("color = :normal", jl, fixed = TRUE)))
  expect_false(any(grepl(":cyan", jl, fixed = TRUE)))
  # the name is not pushed onto a second line any more
  expect_false(any(grepl("showvalues", jl, fixed = TRUE)))
  # the bar's glyphs: a filled run, a leading edge, an empty run, and no
  # delimiters -- `BarGlyphs(" <fill><edge><empty> ")`
  expect_true(any(grepl("barglyphs = BarGlyphs(", jl, fixed = TRUE)))
  # the phases run on with no blank line between them
  expect_false(any(grepl("verbose && println()", jl, fixed = TRUE)))
})

# @covers write_model
test_that("the Julia preamble states the package version and the build", {
  skip_on_cran()
  jl <- vb_written("julia_highs", TRUE, "jlver")[["energyRt.jl"]]
  one <- paste(jl, collapse = "|")
  # the version is substituted at write time, not left as a placeholder
  expect_false(any(grepl("_EN_VERSION_", jl, fixed = TRUE)))
  expect_match(one, paste0('"energyRt", en_version'), fixed = TRUE)
  expect_match(one, paste0('en_version  = "',
                           as.character(utils::packageVersion("energyRt"))),
               fixed = TRUE)
  # the sections are ruled off, all from one helper so they end in the same
  # column -- the banner, the build, the solve and the summary
  for (r in c('en_rule(string("julia: "', 'en_rule("building the model")',
              'en_rule("solving")', 'en_rule("summary")')) {
    expect_true(any(grepl(r, jl, fixed = TRUE)), label = r)
  }
  # a rule closes any open phase, or it lands on that phase's label line
  i <- grep("function en_rule(label)", jl, fixed = TRUE)
  expect_length(i, 1L)
  expect_true(any(grepl("en_end_phase()", jl[i:(i + 8)],
                        fixed = TRUE)))
  # the bars share the rules' stream, or the two interleave in a log
  expect_true(any(grepl("output = stdout", jl, fixed = TRUE)))
})
