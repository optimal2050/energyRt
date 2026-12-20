# Working on energyRt

Onboarding notes for contributors and coding agents. Each item below is something you would otherwise learn the hard way, and most of these failures are **silent**.

This is the canonical file; `AGENTS.md` and `.github/copilot-instructions.md` only point here. Stack-wide rules (naming, style, git policy, API principles) are in [optimal2050 CONVENTIONS.md](https://github.com/optimal2050/.github/blob/main/CONVENTIONS.md); this file adds only what is specific to energyRt.

## Layout

| Path | Contents |
|---|---|
| `R/` | package source (130 files, ~95k lines); `class-*.R` define the S4 classes |
| `glpk/ gams/ julia/ pyomo/` | solver model templates, **not shipped as files** (see below) |
| `data-raw/` | scripts that build `R/sysdata.rda` and `data/*.rda` |
| `docs/` | pkgdown build output; **never edit by hand** |

## Build and test

```r
devtools::load_all()
devtools::document()      # regenerates NAMESPACE and all of man/
devtools::test()          # tier "fast" (GLPK); see tests/TESTING.md for tiers
```

The test system (coverage matrix, `@covers` tags, tiers, fork harness, `verify_solution()`, goldens) is described in **`tests/TESTING.md`**, and the tag conventions in `tests/README.md`. The tier is set by `ENERGYRT_TEST_TIER`, one of `check < fast < cross < full` (`tests/testthat/helper-solvers.R`). The old trap of tests skipped silently by `skip_on_cran()` is gone: a plain `Rscript` run solves whenever glpsol is available. Two traps remain:

- **`testthat::test_file()` needs the package loaded first**, with `pkgload::load_all(".")`. The installed copy may be older than the source tree, and the setup files call package functions without a namespace.
- **Parallel test processes are safe**: each gets a private scenarios root in its own `tempdir()` (`tests/testthat/setup-registry.R`, fixed 2026-09-28). Two processes that share one `ENERGYRT_TEST_SCENARIOS` folder still collide, so use one folder per process. See `tests/TESTING.md`.

## Traps that fail silently

**`new()` does not construct objects.** `new("technology", name = "X")` stops with an error that names the rejected argument. Twenty-two `initialize` methods call `.refuse_initialize_dots()` (`R/zzz.R`), which refuses slot values instead of filling them; earlier versions accepted the call and silently returned an *empty* object. The real constructor is `R/data2slots.R`, reached through `newTechnology()`, `newCommodity()`, `newSupply()` and the other `new*()` functions; use those. `update()` on an existing object takes the same path.

**S3 methods on S4 classes need `@exportS3Method`.** `print` is an S4 generic whose default body is `UseMethod("print")` (`R/print.R:37`). A `#' @export` tag on `print.<class>` writes a plain `export()` to NAMESPACE, which does *not* register the method: dispatch falls through to the S4 default and prints the raw slots. Use `#' @exportS3Method print <class>`.

**A change to a solver template has no effect until `sysdata` is rebuilt.** `glpk/`, `gams/`, `julia/` and `pyomo/` are in `.Rbuildignore`; the templates ship *only* as character vectors stored in `R/sysdata.rda` by `data-raw/DATASET.R`. After changing a template, `data-raw/maps.R` or any `data-raw/*.yml` catalogue (`sets.yml`, `parameters.yml`, `mappings.yml`), run `data-raw/DATASET.R` again **from the package root** (it sources `maps.R` first, and all its paths are relative) and commit the regenerated `R/sysdata.rda`.

**The templates are split at markers found by regular expression.** The writers in `R/write_glpk.R`, `R/write_gams.R`, `R/write_jump.R` and `R/write_pyomo.R` find their split points by regex, and some stop unless the match is unique. When editing a template, do not add a line that matches `^minimize` or `^end;` (GLPK), `$include data.gms` (GAMS), `^##### decl par #####` or `^model.obj ` (Pyomo), or `^@objective` (Julia). `glpk/energyRt.mod` also holds a UUID marker near line 822 that must stay unique.

**`devtools::document()` changes far more than your edit.** It rewrites every `.Rd` file and can bring in stale documentation from unrelated work in progress. Check `git diff NAMESPACE` and `git status man/` before committing.

**The `Collate:` field in DESCRIPTION matters.** S4 needs a parent class to exist when `setClass` runs, so a new class file needs an `@include` tag for roxygen to order it correctly.

**Changing a class slot breaks saved scenarios.** `save_scenario()` and `load_scenario()` use plain `save()` and `load()`, with no `updateObject()` step, and no test fixture guards this. A few one-off upgrade shims exist (`.upgrade_summand()` in `R/class-constraint.R`, `.hasSlot()` checks in `R/class-settings.R` and `R/class-config.R`); follow that pattern if you have to add a slot.

## Conventions

- Prefer dplyr/dtplyr and the native pipe (`|>`) for data-frame work.
- **Never pipe the solve workflow.** `interpolate_model()`, `write_script()`, `solve_scenario()`, `read_solution()` and `save_scenario()` each take minutes to hours, and they are separate *because* the work is split. In a pipe, a failure in any step loses the results of all the steps before it, since nothing was assigned or saved. Assign each step on its own line:

  ```r
  # NO
  scen <- interpolate_model(mod, name = "REF", segment = "base_year") |>
    solve_scenario()

  # YES
  scen <- interpolate_model(mod, name = "REF", segment = "base_year")
  scen <- save_scenario(scen)
  scen <- solve_scenario(scen)
  scen <- save_scenario(scen)
  ```

  When a single call is really wanted, use `solve()`, which runs the whole sequence and keeps its own intermediate state. Pipes remain fine for data-frame work.
- Follow the tidyverse style guide, and do not restyle code unrelated to your change.
- A user-facing change gets a bullet at the top of `NEWS.md`: **one sentence, two at most, 250 characters at most**, describing the final state as the caller sees it. No mechanism, internal function names, measurements, timings or row counts; those belong in the code, the commit message or the report to the maintainer. To check: `awk '/^\* /{if (length($0)>250) print NR, length($0)}' NEWS.md`.
- Class and slot documentation is generated from `data-raw/classes-docs.yml` through `get_slot_doc()`; keep it in step with the `setClass` prototypes when a slot is added or renamed.
- Design notes, guides and one-off scripts do not belong in the repository; keep them in a local folder such as `dev-local/scripts`.

## Further reading

- `.github/CONTRIBUTING.md`: pull request process, build and test details, licensing.

---

*Last checked against 0.71.0.9000 (2026-08-01). Drafted with AI assistance; the maintainers are responsible for the content. Please check the commands and file references again at each release: a stale instruction is worse than none.*
