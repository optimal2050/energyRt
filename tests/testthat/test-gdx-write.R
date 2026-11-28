# @covers .write_gdx_list .load_gdxlib .gt depth=S

# `export_format = "gdx"` used to go through gdxrrw: `wgdx()` took the uels
# structures `.df2uels()` built, and `igdx()` loaded the GDX shared library
# first. gdxtools >= 1.2.0 is a rewrite on GAMS Transfer -- it exports neither
# `wgdx` nor a working `igdx` -- and gdxrrw is retired, so the writer went
# through a GAMS Transfer container instead. What must not drift is the DOMAIN
# each symbol declares: the template restricts the seven process classes
# (`tech(process)`, `stg(process)`, ...), and `$loadm` refuses a symbol whose
# domain does not match. That refusal is a GAMS-side error, invisible to a
# suite with no GAMS licence, so it is asserted here against the written file.

.gdxw_scen <- function(name) {
  path <- file.path(tempdir(), paste0("gdxw-", name), name)
  unlink(dirname(path), recursive = TRUE)
  # interpolated sparse, as a user's scenario is: the write path materialises
  # the defaults for GAMS, so what lands in the GDX is the dense data either way
  suppressWarnings(suppressMessages(
    interpolate_model(sp_tech(c(100, 100, 100), optret = FALSE, name = "gdxw"),
                      name = name, path = path)))
}

.gdxw_dom <- function(sym) {
  paste(vapply(sym$domain,
               function(x) if (is.character(x)) x else x$name, ""),
        collapse = ",")
}

test_that("the GDX writer declares the domains GAMS asks for", {
  skip_if_not_installed("gamstransfer")

  sc <- .gdxw_scen("GDXW")
  on.exit(unlink(dirname(dirname(sc@path)), recursive = TRUE), add = TRUE)

  w <- suppressWarnings(suppressMessages(
    write_model(sc, solver = solver_options$gams_gdx_cbc, run = "gdx")))
  f <- file.path(sc@path, "runs", "gdx", "input", "data.gdx")
  expect_true(file.exists(f))
  expect_gt(file.size(f), 1000)

  # Written COMPRESSED. That is a flag inside the GDX header (offset 0x1E), not
  # a wrapper: the file is still a GDX and GAMS reads it with no decompression
  # step, which is why every other GAMS route is unaffected. It is also what
  # keeps an hourly model inside NEOS's ~16 MB job-input cap, where the gdx
  # travels base64-encoded -- gzipping the whole file instead produces a stream
  # GAMS rejects with "File not recognized as a GDX file".
  hdr <- readBin(f, "raw", n = 32L)
  expect_identical(rawToChar(hdr[20:26]), "GAMSGDX")
  expect_identical(as.integer(hdr[31]), 1L)

  m <- getExportedValue("gamstransfer", "Container")$new(f)
  syms <- m$listSymbols()
  expect_gt(length(syms), 100L)

  # the seven process children: each declares `process`, whatever its own name
  kids <- intersect(c("tech", "stg", "sup", "dem", "imp", "expp", "trade"), syms)
  expect_gt(length(kids), 2L)
  for (nm in kids) {
    expect_identical(.gdxw_dom(m[nm]), "process",
                     info = paste("domain of set", nm))
  }

  # a parameter declares its dimension columns, in order
  pars <- Filter(function(n) inherits(m[n], "Parameter"), syms)
  expect_gt(length(pars), 20L)
  for (nm in utils::head(pars, 20)) {
    s1 <- m[nm]
    if (s1$numberRecords == 0L) next
    dims <- setdiff(names(s1$records), "value")
    expect_identical(.gdxw_dom(s1), paste(dims, collapse = ","),
                     info = paste("domain of parameter", nm))
  }
})

test_that("an explicit zero survives the GDX round trip", {
  skip_if_not_installed("gamstransfer")

  sc <- .gdxw_scen("GDXZ")
  on.exit(unlink(dirname(dirname(sc@path)), recursive = TRUE), add = TRUE)
  suppressWarnings(suppressMessages(
    write_model(sc, solver = solver_options$gams_gdx_cbc, run = "gdx")))
  f <- file.path(sc@path, "runs", "gdx", "input", "data.gdx")

  m <- getExportedValue("gamstransfer", "Container")$new(f)
  pars <- Filter(function(n) inherits(m[n], "Parameter"), m$listSymbols())
  zeros <- vapply(pars, function(n) {
    r <- m[n]$records
    !is.null(r) && "value" %in% names(r) && any(r$value == 0)
  }, logical(1))
  # the written data carries explicit zeros -- a sparse scenario reaches the
  # GDX through the write-time densify, which materialises them. Dropping them
  # is what the old `wgdx(squeeze = FALSE)` guarded against, and GAMS Transfer
  # must do the same
  expect_true(any(zeros))
})

test_that("GDX I/O no longer needs a shared library or gdxrrw", {
  skip_if_not_installed("gamstransfer")
  # `igdx()` is deprecated in gdxtools >= 1.2.0 and gdxrrw is retired, so the
  # gate checks for `gamstransfer` and nothing else -- in particular it must not
  # depend on set_gdxlib_path() being set.
  .en_state$gdxlib_loaded <- NULL
  expect_true(.load_gdxlib())
  expect_true(isTRUE(.en_state$gdxlib_loaded))
  expect_false("gdxrrw" %in% loadedNamespaces())
})

# The two NEOS/GAMS preset families differ in their exchange formats, and the
# difference is load-bearing in `.neos_call_solver()`: with `import_format`
# unset the GAMS template writes one csv per variable and the branch collects
# those; set to gdx it `execute_unload`s one output.gdx and the branch collects
# that instead. Setting a format on the text family, or dropping one from the
# gdx family, silently breaks collection on a route that needs a network and a
# NEOS account to exercise -- so the shapes are pinned here.
test_that("the NEOS/GAMS preset families keep their exchange formats", {
  text_fam <- c("neos_gams_cplex", "neos_gams_cplex_barrier", "neos_gams_cbc")
  gdx_fam  <- c("neos_gams_gdx_cplex", "neos_gams_gdx_cplex_barrier",
                "neos_gams_gdx_cbc")
  expect_true(all(c(text_fam, gdx_fam) %in% names(solver_options)))

  for (nm in text_fam) {
    s <- solver_options[[nm]]
    expect_identical(s$name, nm)
    expect_identical(toupper(s$lang), "GAMS")
    expect_identical(s$backend, "neos")
    # no local GAMS or GDX library: data inlined as text, solution back as csv
    expect_null(s$export_format)
    expect_null(s$import_format)
  }
  for (nm in gdx_fam) {
    s <- solver_options[[nm]]
    expect_identical(s$name, nm)
    expect_identical(toupper(s$lang), "GAMS")
    expect_identical(s$backend, "neos")
    # gdx BOTH ways; the writer refuses a sparse scenario for either
    expect_true(grepl("gdx", s$export_format, ignore.case = TRUE))
    expect_true(grepl("gdx", s$import_format, ignore.case = TRUE))
  }
})
