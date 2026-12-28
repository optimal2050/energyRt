# =============================================================================#
# solve.R -- solver framework (write / run / read) + the interp_mod pipeline
# entry points solve_model()/solve_scenario() (merged here from the former solve_new.R).
# The shared framework (.executeScenario) is also used by the archived legacy
# entry points (depreciated/R/solve_legacy.R). The public names
# interpolate_model()/solve_model()/solve_scenario()/`solve` are defined in this
# file; the shim layer that once held them went at the deprecation sunset.
# =============================================================================#

# ---- "smart" path helpers ----------------------------------------------------

# Consult a user path-builder hook (see ?path_builders) or run the default.
# A hook's return is VALIDATED — one non-empty, filesystem-safe string —
# and an invalid return errors naming the contract: a broken hook must be
# heard, never silently papered over.
.path_hook <- function(kind, default, ...) {
  fn <- tryCatch(get_path_builder(kind), error = function(e) NULL)
  if (!is.function(fn)) return(default(...))
  out <- fn(...)
  if (!is.character(out) || length(out) != 1L || is.na(out) ||
      !nzchar(out) || grepl("[/\\\\]", out) ||
      grepl("[^A-Za-z0-9._-]", out)) {
    stop("The `", kind, "` path builder must return one non-empty, ",
         "filesystem-safe string (letters, digits, '.', '_', '-'; no path ",
         "separators); got ",
         if (is.character(out) && length(out) == 1L && !is.na(out))
           paste0("'", out, "'") else paste0("<", class(out)[1], ">"),
         ". See ?path_builders.", call. = FALSE)
  }
  out
}

# Build a filesystem-safe slug from parts, dropping empty/NA and
# duplicate components (e.g. when the scenario and model share a name).
# Parts are joined by "-", which VALID OBJECT NAMES cannot contain (see
# check_name(): letters, digits, underscore) — so the separator is
# unambiguous and underscores inside names pass through VERBATIM
# ("s4_h24" stays "s4_h24"). Unsafe characters inside a part collapse to
# "_", never to the separator. Overridable via the `slug` path builder
# (which receives the RAW parts and does its own sanitizing).
.path_slug <- function(..., sep = "-") {
  raw <- unlist(list(...), use.names = FALSE)
  raw <- trimws(as.character(raw[!is.na(raw)]))
  raw <- raw[nzchar(raw)]
  if (!length(raw)) return("") # nothing to slug; callers have fallbacks
  .path_hook("slug", function(parts) {
    parts <- gsub("[^A-Za-z0-9_]+", "_", parts) # path-safe, "_" preserved
    parts <- gsub("(^-+)|(-+$)", "", parts)
    parts <- parts[nzchar(parts)]
    parts <- parts[!duplicated(parts)] # drop repeats (e.g. scenario==model)
    paste(parts, collapse = sep)
  }, raw)
}

# Smart solver-directory name: {backend}_{solver}_{method}. Prefers an explicit
# `solver$name` (curated, e.g. "julia_highs"); otherwise derives from the
# backend (solver$backend or solver$lang), solver, and method (solver$method or
# inferred from a "barrier"/"simplex" hint). Overridable via the `run_label`
# path builder (receives the solver spec list, possibly NULL).
.solver_dir_name <- function(solver) {
  .path_hook("run_label", function(solver) {
    if (is.null(solver)) {
      return("")
    }
    if (!is.null(solver$name) && nzchar(solver$name)) {
      return(solver$name)
    }
    method <- solver$method
    if (is.null(method) || !nzchar(method)) {
      hint <- paste(c(solver$name, names(solver)), collapse = " ")
      method <- if (grepl("barrier", hint, ignore.case = TRUE)) {
        "barrier"
      } else if (grepl("simplex", hint, ignore.case = TRUE)) {
        "simplex"
      } else {
        NULL
      }
    }
    backend <- solver$backend
    if (is.null(backend) || !nzchar(backend)) backend <- solver$lang
    nm <- .path_slug(backend, solver$solver, method)
    if (!nzchar(nm)) "solver" else nm
  }, solver)
}

# Smart scenario-folder name: {scenario}-{model}-{calendar}-{horizon}.
# Empty and duplicate components are dropped. Overridable via the
# `scenario_dir` path builder.
.scenario_dir_name <- function(scenario_name, model_name = "",
                               calendar_name = "", horizon_name = "") {
  .path_hook("scenario_dir", function(scenario_name, model_name,
                                      calendar_name, horizon_name) {
    nm <- .path_slug(scenario_name, model_name, calendar_name, horizon_name)
    if (!nzchar(nm)) as.character(scenario_name)[1] else nm
  }, scenario_name, model_name, calendar_name, horizon_name)
}

# Map the deprecated tmp.* argument names onto the current vocabulary.
# `tmp.dir` -> `solver.dir`, `tmp.del` -> `transient`; `tmp.path`/`tmp.name`
# (never documented, reachable only via `...`) are dropped.
.solver_dir_aliases <- function(arg) {
  if (!is.null(arg[["tmp.dir"]])) {
    rlang::warn(
      "The `tmp.dir` argument is deprecated; use `solver.dir`.",
      .frequency = "once", .frequency_id = "energyRt-tmp.dir-deprecated")
    if (is.null(arg[["solver.dir"]])) arg[["solver.dir"]] <- arg[["tmp.dir"]]
    arg[["tmp.dir"]] <- NULL
  }
  if (!is.null(arg[["tmp.del"]])) {
    rlang::warn(
      "The `tmp.del` argument is deprecated; use `transient`.",
      .frequency = "once", .frequency_id = "energyRt-tmp.del-deprecated")
    if (is.null(arg[["transient"]])) arg[["transient"]] <- arg[["tmp.del"]]
    arg[["tmp.del"]] <- NULL
  }
  if (!is.null(arg[["tmp.path"]]) || !is.null(arg[["tmp.name"]])) {
    warning("`tmp.path`/`tmp.name` are no longer supported; pass the full ",
            "directory as `solver.dir`.", call. = FALSE)
    arg[["tmp.path"]] <- NULL
    arg[["tmp.name"]] <- NULL
  }
  arg
}

# Resolve the solver working directory for a solve/write. Three modes:
#   - arg$solver.dir set: EXTERNAL mode — honored verbatim, no run record;
#   - arg$transient: throwaway timestamp dir under <scen>/solver/, deleted
#     after the solve, no run record;
#   - default: the run's directory runs/[<variant>/]<label>/solver, with a
#     run.yml record (run.record = TRUE). The label is arg$run.label or the
#     solver dir name; run.conflict = "overwrite"|"suffix"|"error" governs an
#     existing recorded run under the same label.
# Nothing is derived from stored paths: the run dir always comes from
# (scen@path, variant, label) via .run_dir().
.resolve_solver_dir <- function(scen = NULL, arg = NULL) {
  arg$run.record <- FALSE

  # external mode
  if (!is.null(arg[["solver.dir"]]) && length(arg[["solver.dir"]]) > 0) {
    arg[["solver.dir"]] <- .one_solver_dir(
      gsub("[\\/]+", "/", arg[["solver.dir"]]), "`solver.dir`")
    return(arg)
  }

  if (is.null(scen) || is_empty(scen@path)) {
    stop("Cannot resolve a solver directory without a scenario path; ",
         "pass `solver.dir` explicitly.")
  }

  # transient: throwaway dir, deleted after the solve
  if (isTRUE(arg[["transient"]])) {
    ts <- format(Sys.time(), "%Y%m%d%H%M%S%Z", tz = "UTC")
    arg[["solver.dir"]] <- gsub("[\\/]+", "/", fp(scen@path, "solver", ts))
    return(arg)
  }

  # recorded run
  label <- if (!is_empty(arg[["run.label"]])) {
    arg[["run.label"]]
  } else {
    .solver_dir_name(arg[["solver"]])
  }
  if (!nzchar(label)) label <- format(Sys.time(), "%Y%m%d%H%M%S%Z", tz = "UTC")
  variant <- .run_variant(scen)
  conflict <- arg[["run.conflict"]] %||% "overwrite"
  run_dir <- .run_dir(scen, variant, label)
  if (conflict != "overwrite" && file.exists(fp(run_dir, "run.yml"))) {
    if (conflict == "error") {
      stop("Run '", .run_id(variant, label), "' already exists in '",
           scen@path, "'. Pass run.conflict = \"overwrite\" or ",
           "\"suffix\", or a different `run` label.")
    }
    # "suffix": first free -2, -3, ... variant of the label
    k <- 2L
    repeat {
      cand <- paste0(label, "-", k)
      cand_dir <- .run_dir(scen, variant, cand)
      if (!file.exists(fp(cand_dir, "run.yml"))) {
        label <- cand
        run_dir <- cand_dir
        break
      }
      k <- k + 1L
    }
  }
  arg$run.dir <- run_dir
  arg$run.label <- label
  arg$run.variant <- variant
  arg$run.record <- TRUE
  arg[["solver.dir"]] <- .one_solver_dir(
    .run_solver_dir(run_dir),
    paste0("the run directory for variant '", variant, "' / label '",
           paste(label, collapse = "', '"), "'"))
  arg
}

# One directory, or a refusal that names what produced more than one. A vector
# here reaches `dir.exists()` and every path join downstream, where it surfaces
# as a condition-length error or silently writes to the first element.
.one_solver_dir <- function(x, what) {
  if (length(x) == 1L && !is.na(x) && nzchar(x)) {
    return(x)
  }
  stop("The solver directory resolved to ", length(x), " value(s) from ", what,
       if (length(x) > 1L) {
         paste0(": ", paste(utils::head(as.character(x), 3), collapse = ", "),
                if (length(x) > 3L) ", ..." else "")
       } else {
         ""
       },
       ".\n  Pass one `solver.dir`, or one `run` label.", call. = FALSE)
}

# Deprecated former name of .resolve_solver_dir() (internal; kept because
# archived scripts in depreciated/ reference it).
get_tmp_dir <- function(scen = NULL, arg = NULL) {
  .Deprecated(".resolve_solver_dir")
  .resolve_solver_dir(scen, arg)
}

####### Internal functions ##########
.executeScenario <- function(
    scen,
    ...
    ) {
  arg <- .solver_dir_aliases(list(...))
  if (is_empty(arg[["read.solution"]])) arg[["read.solution"]] <- FALSE
  if (is_empty(arg[["write"]])) arg[["write"]] <- FALSE

  arg <- .resolve_verbose_arg(arg)
  # `ondisk = "auto"`: a scenario that has outgrown its allowance moves to
  # disk before the write reads it
  scen <- .mem_guard(scen)
  if (is_empty(arg[["solver"]])) {
    if (is_empty(scen@settings@solver)) {
      arg[["solver"]] <- get_default_solver()
      scen@settings@solver <- arg[["solver"]]
    } else {
      arg[["solver"]] <- scen@settings@solver
    }
  } else if (is.character(arg[["solver"]])) {
    scen@settings@solver <- list(name = arg[["solver"]], lang = arg[["solver"]])
    arg[["solver"]] <- scen@settings@solver
  } else if (is.list(arg[["solver"]])) {
    scen@settings@solver <- arg[["solver"]]
  }
  # a preset that sends the solve to a service needs its transport and a token:
  # checked now, before the model is written
  .check_service_ready(scen@settings@solver)
  # The two should be the same object by now; a mismatch means one of the
  # branches above failed to keep them in sync. Reported only under
  # `options(energyRt.debug = 1)` -- this used to drop into `browser()`, which halts
  # non-interactive and batch solves.
  if (isDebug() && !identical(scen@settings@solver, arg[["solver"]])) {
    cli::cli_warn(
      "Solver settings disagree: `scen@settings@solver` != the solver argument."
    )
  }
  if (is_empty(arg$open.folder)) arg$open.folder <- FALSE
  if (is_empty(arg$show.output.on.console)) arg$show.output.on.console <- FALSE
  if (is_empty(arg$read.solution)) arg$read.solution <- TRUE
  if (is_empty(arg$transient)) arg$transient <- arg$read.solution
  if (is_empty(arg$wait)) {
    if (is_empty(scen@settings@solver$wait)) {
      arg$wait <- TRUE
    } else {
      arg$wait <- scen@settings@solver$wait
    }
  }
  # `invisible` keeps its own default. It used to be forced to follow `wait`,
  # which made `wait = FALSE` also mean "show the console" -- two unrelated
  # choices moving together, and on Windows the console is how a detached run
  # is watched, so it is worth setting on its own.
  scen@settings@solver$wait <- arg$wait
  if (is_empty(arg$invisible)) {
    if (is_empty(scen@settings@solver$invisible)) {
      arg$invisible <- TRUE
    } else {
      arg$invisible <- scen@settings@solver$invisible
    }
  }
  scen@settings@solver$invisible <- arg$invisible
  # The solver's own log. Resolved here, beside `wait` and `invisible` and on
  # the same three tiers, so every writer reads one answer; mirrored onto the
  # spec so it reaches `solver.csv` and `run.yml`. Each backend is asked to log
  # NATIVELY rather than having its console redirected: showing and saving the
  # same stream at once needs `tee`, which is not portable, and `verbose =
  # FALSE` already discards the console. So a log and a visible console are
  # independent, and a detached run leaves one even though its console goes
  # with the child.
  if (is_empty(arg$log)) {
    arg$log <- if (is_empty(scen@settings@solver$log)) {
      TRUE
    } else {
      scen@settings@solver$log
    }
  }
  scen@settings@solver$log <- arg$log
  # `run` is historically the "run the solver" switch. A character value is the
  # run (solve) label instead: solve into runs/<variant>/<label>/ (layout 3).
  if (is.character(arg[["run"]]) && length(arg[["run"]]) == 1L && nzchar(arg[["run"]])) {
    arg$run.label <- arg[["run"]]
    arg[["run"]] <- TRUE
  }
  if (is_empty(arg[["run"]])) arg[["run"]] <- TRUE
  if (is_empty(arg$n.threads)) arg$n.threads <- 1

  arg <- .resolve_solver_dir(scen, arg)

  if (is.null(scen)) {
    if (arg$interpolate | arg$write) {
      stop("scenario object not found")
    }
  } else {
    if (isTRUE(arg$run.record)) {
      # recorded run: the directory is derived from (path, variant, run) on
      # demand — no stored dir path
      scen@misc$variant <- arg$run.variant
      scen@misc$run <- arg$run.label
      scen@misc$solver.dir <- NULL
      scen@misc$tmp.dir <- NULL
    } else {
      # external or transient dir: remember it (it is not derivable)
      scen@misc$solver.dir <- arg$solver.dir
      scen@misc$tmp.dir <- NULL
    }
    tmp_name <- scen@name
  }


  # interpolate
  if (isTRUE(arg$interpolate)) {
    scen <- energyRt::interpolate(scen, ...)
    arg$write <- TRUE
    arg$interpolate <- FALSE
  }

  # `write = "auto"` -- what solve_scenario() passes -- means decide from the
  # run record rather than from an argument: this is how solve() resumes a
  # scenario that has already been written. The interpolate branch above has
  # had its say first, because a freshly built problem must always be written.
  # the limits this run leaves out of the written model: resolved before the
  # run record is consulted, since they are part of the problem's identity
  if (is_empty(arg$exclude)) arg$exclude <- scen@settings@solver$exclude
  arg$exclude <- .exclude_resolve(arg$exclude, scen)
  scen@misc$excluded <- if (length(arg$exclude)) arg$exclude else NULL
  if (is.null(arg$duals)) arg$duals <- scen@settings@solver$duals
  if (is.null(arg$duals)) arg$duals <- TRUE
  arg$duals <- .duals_resolve(arg$duals, scen)
  scen@misc$duals <- arg$duals
  # `continue = TRUE` goes on from the job a solve service already ran for
  # this run: the matrix the run holds is the one the service holds, so nothing
  # is written again. A run with no such job, or one written for a problem
  # that has since changed, has nothing to go on from.
  if (isTRUE(arg$continue)) {
    arg$write <- .run_continuable(scen, arg)
    scen <- .restore_write_settings(scen, arg)
  }
  if (identical(arg$write, "auto")) {
    arg$write <- !.run_resumable(scen, arg)
    if (!isTRUE(arg$write)) {
      scen <- .restore_write_settings(scen, arg)
      if (isTRUE(arg$verbose)) {
        .lbl <- paste0("'", arg$run.label %||% basename(arg$run.dir %||% ""), "'",
                       if (nzchar(arg$solver.dir %||% "")) paste0(": ", arg$solver.dir))
        if (isTRUE(arg[["run"]])) {
          .say("Reusing the model already written in ", .lbl)
        } else {
          .say("The model is already written in ", .lbl,
               "; not written again (overwrite = TRUE writes it)")
        }
      }
    }
  }

  # A record is due (the disjunction of the two branches that write one below):
  # claim the run directory BEFORE the write phase. Both of the claim's
  # refusals -- sealed outputs, and a run another process is still solving --
  # used to fire after the files were on disk, so a refused write had already
  # written, and the live-run refusal had already overwritten that run's matrix
  # and `solver.csv` on its way to protecting it.
  rec_prev <- NULL
  if (isTRUE(arg$run.record) && (isTRUE(arg[["run"]]) || isTRUE(arg$write))) {
    rec_prev <- .run_record_claim(scen, arg)
  }

  # write
  if (is.null(arg$solver.dir) || length(arg$solver.dir) == 0) {
    stop("tmp.dir is not specified")
  }
  # `&&`, not `&`: this check only concerns the SKIP-the-write path, so with
  # `write = TRUE` it must short-circuit rather than evaluate dir.exists()
  # at all. With `&` a non-scalar solver.dir made the condition a vector
  # and R stopped with "the condition has length > 1" on a call the check
  # does not even apply to.
  if (!isTRUE(arg$write) && !dir.exists(arg$solver.dir)) {
    stop(paste(
      "tmp.dir does not exist:\n  ",
      arg$solver.dir, "\n  ",
      "hint: run 'write_model' for the specified solver and 'tmp.dir'"
      ))
  }
  if (arg$write) {
    # A folded scenario keeps its wildcards as NA in the value parameters; the
    # model source must index the artificial set member instead. Do it HERE, on
    # the common write path, so every caller gets it -- `write_model()` reaches
    # this function without passing through `solve_scenario()`, and writing a
    # folded scenario without the substitution emits a model whose every folded
    # lookup misses and silently takes the parameter default (0 for costs and
    # discount rates; Inf for the afs upper bound, which at least fails loudly
    # as `-Inf * vTechCap` under JuMP). Idempotent: the set member is added only
    # if absent, NA->member touches only NAs, and re-indexing an already
    # substituted position rewrites it to the same literal.
    # GAMS: the `year` wildcard is materialised first. Its member would be a
    # `0` label in the year set, which the storage equations rank with
    # `ord(year)`; the other dims are inert there (every equation is map-gated)
    # and their members are known at compile time via `sets.gms`.
    # `NA` means the route takes the folded parameters as they are and resolves
    # the wildcards itself (`mm`); substituting here would desynchronise its
    # model text from its data. See `.fold_code_block()`.
    .blk_w <- .fold_code_block(scen@settings@solver$lang)
    # The substitution below rewrites an on-disk scenario's own tables and the
    # revert after the write puts the wildcard back. A write that stops in
    # between would leave the member in the store, where a later build reads
    # it as a year or region no equation indexes: every folded lookup misses.
    .fold_open <- !is.na(.blk_w)
    on.exit(if (.fold_open) {
      try(revert_fold_artificial(scen, dims = names(.fold_any)), silent = TRUE)
    }, add = TRUE)
    # GAMS has no parameter default, so a scenario built with the default
    # `sparse = TRUE` has to carry a row wherever an equation reads a non-zero
    # default. Materialise them here rather than refusing the write and making
    # the user re-interpolate. BEFORE the fold substitution below: afterwards a
    # folded lookup indexes the artificial literal, and defaults materialised at
    # explicit members would be dead while the real gap stayed open. Reverted
    # after the write (`:revert`), so the caller's scenario is unchanged.
    if (identical(.blk_w, "GAMS") && isTRUE(scen@status$sparse)) {
      .step(arg$verbose, "densify: materialising defaults for GAMS",
            oneline = FALSE)
      scen <- .densify_for_gams(scen, verbose = arg$verbose)
      .step_done(arg$verbose)
    }
    if (!is.na(.blk_w)) {
      if (.blk_w == "GAMS") {
        scen <- unfold_parameters(scen, dims = "year",
                                           types = c("numpar", "bounds"))
      }
      scen <- apply_fold_artificial(scen, backends = .blk_w)
    }
    dir.create(arg$solver.dir, recursive = TRUE, showWarnings = FALSE)
    # `round = TRUE` strips values too small to be meant; `round = <digits>`
    # also rounds. Applied to the scenario the writers are about to read, so a
    # model already built can be cleaned without rebuilding it. Off by default:
    # it changes values, and `validate_scenario_parameters()` reports what it
    # finds rather than editing silently.
    if (!is_empty(arg$round) && !identical(arg$round, FALSE)) {
      scen <- round_scenario(
        scen, digits = if (is.numeric(arg$round)) arg$round else NULL,
        tol = arg$round_tol %||% .tiny_value_tol(),
        verbose = arg$verbose)
    }
    # The write step narrates like every other step: a banner naming what it
    # resolved, then one stage line. The two `cat()`s this replaces printed
    # "Writing files: " WITHOUT a newline, so a backend's own output landed
    # glued to the end of it.
    .write_t0 <- Sys.time()
    .step_banner(paste0("write_model: ", scen@name),
                 .run_banner_items(scen, arg), verbose = arg$verbose,
                 rule = TRUE)
    .excl <- NULL
    if (length(arg$exclude)) {
      .excl <- .exclude_apply(scen, arg$exclude)
      scen <- .excl$scen
      .xr <- .excl$rows[.excl$rows > 0L]
      if (length(.xr)) {
        .say("Excluded from the written model: ",
             paste0(names(.xr), " (", trimws(format(.xr, big.mark = ",")),
                    " row", ifelse(.xr == 1L, "", "s"), ")", collapse = ", "))
      } else {
        .say("Nothing to exclude: the scenario declares none of ",
             paste(arg$exclude, collapse = ", "), ".")
      }
    }
    # duals of an earlier solve in this run folder are not this solve's
    unlink(fp(arg$solver.dir, "output", "duals"), recursive = TRUE)
    .step(arg$verbose, paste0("writing ", scen@settings@solver$lang %||% "",
                              " files"), oneline = FALSE)
    if (any(grep("^gams$", scen@settings@solver$lang, ignore.case = TRUE))) {
      scen <- .write_model_GAMS(arg, scen, trim = FALSE)
    } else if (any(grep("^(glpk|cbcb)$", scen@settings@solver$lang,
      ignore.case = TRUE
    ))) {
      scen <- .write_model_GLPK_CBC(arg, scen)
    } else if (any(grep("^pyomo", scen@settings@solver$lang, ignore.case = TRUE))) {
      scen <- .write_model_PYOMO(arg, scen)
    } else if (any(grep("^jump$", scen@settings@solver$lang, ignore.case = TRUE))) {
      scen <- .write_model_JuMP(arg, scen)
    } else if (any(grep("^(mm|multimod)$", scen@settings@solver$lang,
      ignore.case = TRUE
    ))) {
      scen <- .write_model_MM(arg, scen)
      .mx_stop <- .matrix_check_written(scen, arg$solver.dir)
      if (!is.null(.mx_stop)) {
        if (isTRUE(arg$run.record)) {
          .run_record_start(scen, arg, status = "written", prev = rec_prev)
          .run_record_finish(scen, arg, status = "failed", reason = .mx_stop)
        }
        stop(.mx_stop, call. = FALSE)
      }
    } else {
      stop("Unknown solver ", scen@settings@solver$lang)
    }

    if (!is.null(.excl)) {
      scen <- .exclude_restore(scen, .excl$kept, .excl$kept_constraints)
    }

    ## Write solver parameter
    nn <- grep("^(inc[1-5]|files|code_files|code[[:digit:]]*)$",
      names(scen@settings@solver),
      value = TRUE, invert = TRUE
    )
    tmp <- data.frame(
      name = nn,
      value = sapply(
        scen@settings@solver[nn],
        function(x) paste0(c(x, recursive = TRUE), collapse = " ")
      ),
      stringsAsFactors = FALSE
    )
    tmp <- rbind(tmp, data.frame(
      name = paste0("code", seq_along(scen@settings@solver$code)),
      value = scen@settings@solver$code, stringsAsFactors = FALSE
    ))
    # Named `solver.csv`, not `solver`: with the run folder flattened this file
    # sits where layout 3 kept the `solver/` DIRECTORY, and two things of the
    # same name in the same place is a trap even though `dir.exists()` tells
    # them apart. `.read_solver_meta()` still reads the old name.
    write.csv(tmp, file = fp(arg$solver.dir, "solver.csv"), row.names = FALSE)

    .step_done(arg$verbose)
    if (isTRUE(arg$verbose)) {
      .ff <- list.files(arg$solver.dir, recursive = TRUE, full.names = TRUE)
      # the banner above already gave the project and the scenario: the run
      # folder is named relative to them, the whole path only outside a project
      .rel <- .run_banner_items(scen, arg)
      .say_written("Model files",
                   if ("run" %in% names(.rel)) .rel[["run"]] else arg$solver.dir,
                   n = length(.ff),
                   bytes = sum(file.size(.ff), na.rm = TRUE),
                   note = scen@settings@solver$export_format,
                   t0 = .write_t0)
    }
    scen@status$script <- TRUE
    # The artificial member belongs to the WRITTEN files only: put the NA
    # wildcard back so the returned scenario reads, and re-writes, as folded.
    scen <- revert_fold_artificial(scen)
    .fold_open <- FALSE
    # :revert -- and the materialised defaults belong to the written files only
    # too. The scenario the caller gets back is the sparse one it handed in, so
    # `status$sparse` stays true, a later write to another backend sees the
    # sparse data, and `.problem_fingerprint()` below hashes the row counts a
    # fresh interpolation would reproduce.
    scen <- .revert_densify_for_gams(scen)
  }
  record <- isTRUE(arg$run.record) && isTRUE(arg[["run"]])
  if (record) {
    .run_record_start(scen, arg, prev = rec_prev)
  } else if (isTRUE(arg$run.record) && isTRUE(arg$write)) {
    # The write stage is a stage: record it so the directory is addressable by
    # label and solve() can resume from it.
    .run_record_start(scen, arg, status = "written", prev = rec_prev)
  }
  # Did the solve happen in THIS process? `.call_solver()` answers, because it
  # is where the branch is taken; nothing downstream can tell by looking.
  in_process <- FALSE
  if (isTRUE(arg[["run"]])) {
    if (record) {
      # finalize the run record on error/interrupt before rethrowing, so a
      # crashed solve never leaves a stale `running` record behind
      in_process <- tryCatch(
        .call_solver(arg, scen),
        error = function(e) {
          .run_record_finish(scen, arg, status = "failed", reason = e)
          stop(e)
        },
        interrupt = function(e) {
          .run_record_finish(scen, arg, status = "interrupted")
          stop("Solver run interrupted", call. = FALSE)
        }
      )
    } else {
      in_process <- .call_solver(arg, scen)
    }
  }
  # A matrix solve that ended without values (infeasible, unbounded, a service
  # job cancelled or failed): nothing to read; the verdict goes on the record.
  unsolved <- attr(in_process, "unsolved")
  if (!is.null(unsolved)) {
    scen@status$optimal <- FALSE
    if (isTRUE(arg$verbose)) .say("Not solved: ", sub("^not solved: ", "", unsolved))
  }
  if (isTRUE(arg$read.solution) && isTRUE(arg[["run"]]) && is.null(unsolved)) {
    .step(arg$verbose, "reading the solution", oneline = FALSE)
    scen <- read_solution(scen, solver.dir = arg$solver.dir,
                          verbose = arg$verbose, .announce = FALSE)
    .step_done(arg$verbose)
    # The one line a solve closes with: the verdict and the number that backs
    # it, which is the pair `.run_record_finish()` is about to write.
    #
    # `@modOut` is NULL on a scenario that never reached a solution (the slot's
    # prototype), so the stage is read the way `.run_record_finish()` reads it:
    # narration must not be the thing that fails a solve.
    if (isTRUE(arg$verbose)) {
      .obj <- .rec_objective(scen)
      .stg <- tryCatch(
        if (length(scen@modOut@stage)) scen@modOut@stage[1] else "",
        error = function(e) "")
      .say(if (isTRUE(scen@status$optimal)) "Optimal" else {
             paste0("NOT optimal", if (nzchar(.stg)) paste0(" (", .stg, ")"))
           },
           if (is.finite(.obj$value)) {
             paste0(", objective ", format(.obj$value, big.mark = ",",
                                           digits = 10))
           })
    }
  }
  # A truly detached solve is not finished when this returns: the record stays
  # `running` for the process that owns it to close, or for the pid check to
  # find it gone. Stamping "finished" here would mark a solve complete at the
  # moment it was launched.
  #
  # The exception is a backend that solved in this session anyway -- `mm` or
  # `mmcloud` with no command to launch, `neos` with `wait = TRUE` -- which has
  # finished by the time we are here, so its record must close. Only
  # `.call_solver()` can tell the two apart, and it says so: a COMPLETE
  # `output/` cannot, because a solver that finishes faster than this function
  # reaches the test (glpsol on a unit model takes ~0.03s) then looks like the
  # exception and gets its detached record stamped from the wrong process.
  if (record && isTRUE(in_process) && !is.null(unsolved)) {
    .run_record_finish(scen, arg, status = "failed", reason = unsolved)
  } else if (record && isTRUE(in_process)) {
    status <- if (!isTRUE(arg$read.solution)) {
      "finished" # solver ran; solution not read, so optimality is unknown
    } else if (isTRUE(scen@status$optimal)) {
      "solved"
    } else {
      "not-optimal"
    }
    .run_record_finish(scen, arg, status = status)
  }

  # on disk: the folder records the stage that just ran
  if (isTRUE(arg$run.record)) scen <- .persist_stage(scen)
  return(scen)
}

.call_solver <- function(arg, scen) {
  HOMEDIR <- getwd()
  if (!arg[["run"]]) {
    return(invisible(FALSE))
  }
  # The solver's own output follows, so this stage takes the two-line form: a
  # stage rewritten in place would be overwritten by the solver's first line.
  .step(arg$verbose, paste0("solving with ",
                            scen@settings@solver$solver %||%
                              scen@settings@solver$lang %||% "the solver"),
        oneline = FALSE)

  # Remote backend: submit to NEOS instead of running a local solver process.
  # The WRITE phase already produced the model in arg$solver.dir; .neos_call_solver
  # submits it, waits, and drops the returned solution CSVs into tmp.dir/output/
  # so read_solution() is unchanged. (Pyomo-on-NEOS is NOT here: it is an
  # ordinary local `python` run whose remoteness lives inside the generated .py.)
  # `wait = FALSE` falls through to the generic launch below, where `neos.R` --
  # written beside the model -- submits and waits for the job in a process of
  # its own and closes the run record itself. With no command there is nothing
  # to launch and the submission stays here whatever `wait` says, which is the
  # same rule the matrix route follows.
  if (identical(scen@settings@solver$backend, "neos") &&
      (isTRUE(arg$wait) || !nzchar(scen@settings@solver$cmdline %||% ""))) {
    rs <- .neos_call_solver(arg, scen)
    if (rs != 0) stop(paste("NEOS solve error code", rs))
    .step_done(arg$verbose)
    return(invisible(TRUE))
  }

  # Matrix backend: the model is solved through an MPS file -- written by
  # multimod in the write phase (lang = "mm") or by Pyomo (lang = "PYOMO") --
  # by multimod::solve_mps(), in this process, on a local GPU or a rented one,
  # and decoded into tmp.dir/output/ so read_solution() is unchanged.
  # `backend = "mmcloud"` is how earlier versions stored a cloud preset.
  # `wait = FALSE` cannot be honoured in this process, so a detached run falls
  # through to the generic launch below and `solve.R` -- written beside the
  # matrix -- does the solve and the decode in a process of its own. With no
  # command (a rented machine) there is nothing to launch and the solve stays
  # here whatever `wait` says.
  if (isTRUE(scen@settings@solver$backend %in% c("mm", "mmcloud")) &&
      (isTRUE(arg$wait) || !nzchar(scen@settings@solver$cmdline %||% ""))) {
    rs <- .solve_matrix(arg, scen)
    if (rs != 0) stop(paste("Matrix solve error code", rs))
    .step_done(arg$verbose)
    return(invisible(structure(TRUE, unsolved = attr(rs, "unsolved"))))
  }

  # Restore the working directory on EVERY exit path, not just the two handlers
  # below -- an early `return()` used to leave the session sitting in the solver
  # run folder.
  on.exit(setwd(HOMEDIR), add = TRUE)

  tryCatch(
    {
      setwd(arg$solver.dir)
      if (.Platform$OS.type == "windows") {
        # No `cmd /k` prefix: `system()` on Windows already runs its argument
        # through cmd.exe, so wrapping another one opened a SECOND console that
        # `/k` then kept alive after the solver exited -- two windows for one
        # `invisible = FALSE` solve. `invisible = FALSE` alone gives the single
        # console it asks for, and what `/k` kept a window open to read now
        # outlives the window in the run's `solver.log`.
        # A detached solve with a console of its own, in a session somebody
        # is sitting at: the window stays after the solver ends, to be read
        # and closed by hand.
        keep_console <- !isTRUE(arg$wait) && !isTRUE(arg$invisible) &&
          interactive()
        rs <- system(
          if (keep_console) {
            .solver_console_cmd(scen@settings@solver$cmdline,
                                paste("energyRt", scen@name))
          } else {
            scen@settings@solver$cmdline
          },
          # the launcher of a kept console is not the window to show
          invisible = if (keep_console) TRUE else arg$invisible,
          wait = arg$wait,
          # `verbose = FALSE` silences the solver's own console output too
          # NB a DETACHED child keeps the caller's console on Windows whatever
          # this says: measured 2026-11-26, neither `ignore.stdout`,
          # `invisible` nor `show.output.on.console` suppresses a
          # `wait = FALSE` child's output. A driver that should stay quiet has
          # to be told so itself -- see `.neos_write_driver()`.
          ignore.stdout = !isTRUE(arg$verbose)
        )
      } else {
        rs <- system(scen@settings@solver$cmdline,
          wait = arg$wait,
          # `verbose = FALSE` silences the solver's own console output too
          ignore.stdout = !isTRUE(arg$verbose)
        )
      }
      setwd(HOMEDIR)
    },
    interrupt = function(x) {
      if (arg$transient) unlink(arg$solver.dir, recursive = TRUE)
      setwd(HOMEDIR)
      stop("Solver has been interrupted")
    },
    error = function(x) {
      if (arg$transient) unlink(arg$solver.dir, recursive = TRUE)
      setwd(HOMEDIR)
      stop(x)
    }
  )
  if (rs != 0) stop(paste("Solution error code", rs))
  .step_done(arg$verbose)
  # The generic launch waited iff it was asked to; `wait = FALSE` returned as
  # soon as the process started and the solve is still someone else's.
  invisible(isTRUE(arg$wait))
}

# A command that opens ONE console window for `cmdline` and leaves it open
# when the command ends: `start` gives the window, `cmd /k` keeps it. The
# outer quotes around the command are the ones `cmd` strips, so quotes inside
# it survive.
#' @noRd
.solver_console_cmd <- function(cmdline, title = "energyRt") {
  title <- gsub("[^A-Za-z0-9 _.-]", "_", paste(title, collapse = " "))
  paste0('cmd /c start "', title, '" cmd /k "',
         paste(cmdline, collapse = " "), '"')
}

# Submit a written GAMS scenario to NEOS and stage the results for read_solution.
# Returns 0 on a "Normal" completion, non-zero otherwise. Requires env var
# NEOS_EMAIL. Uses TEXT data (inlined `$include`s, no gdx) so no local GAMS/gdx
# library is needed. Fields on the solver option: $neos_solver (NEOS solver name,
# default $solver or CPLEX), $neos_category (default "milp"), $neos_max_wait.
.neos_run_dir <- function(dir, s, name = "", verbose = TRUE) {
  if (!identical(toupper(s$lang), "GAMS")) {
    stop("backend = 'neos' is currently supported only for GAMS solver options ",
         "(e.g. solver_options$neos_gams_cplex). For Python use ",
         "solver_options$neos_pyomo_cplex (an ordinary local run that submits ",
         "to NEOS itself).", call. = FALSE)
  }
  email <- get_neos_email()
  if (is.null(email)) {
    stop("No NEOS email set. Use set_neos_email('you@example.com') or set the ",
         "NEOS_EMAIL environment variable.", call. = FALSE)
  }
  gms <- file.path(dir, "energyRt.gms")
  if (!file.exists(gms)) stop("NEOS: 'energyRt.gms' not found in ", dir)

  # Inline model + text data into one self-contained .gms (flat NEOS workspace).
  model <- neos_gams_inline(gms, dir, flatten = TRUE)

  # With `export_format = "gdx"` the data is NOT in the inlined text: it sits in
  # input/data.gdx, which travels in the job's own `<gdx>` field, gzipped. That
  # is what makes an hourly model submittable at all -- the same data inlined as
  # GAMS text is an order of magnitude larger than its GDX.
  gdxf <- fp(dir, "input", "data.gdx")
  gdx <- if (file.exists(gdxf)) neos_gdx_payload(gdxf) else ""
  nb <- nchar(model, type = "bytes") + nchar(gdx, type = "bytes")
  if (nb > 16777216L) {
    stop(sprintf(paste0("NEOS job input is %.1f MB (model %.1f + gdx %.1f), ",
      "over the ~16 MB cap. Write with `export_format = \"gdx\"` if the data ",
      "is still inlined as text, else reduce the model (sample the calendar / ",
      "prune) before submitting."),
      nb / 1e6, nchar(model, type = "bytes") / 1e6,
      nchar(gdx, type = "bytes") / 1e6), call. = FALSE)
  }
  if (verbose && nzchar(gdx)) {
    cat(sprintf("  input gdx: %.2f MB compressed\n",
                nchar(gdx, type = "bytes") / 1e6))
  }

  xml <- neos_build_gams_xml(
    model = model, email = email,
    solver = s$neos_solver %||% s$solver %||% "CPLEX",
    category = s$neos_category %||% "milp",
    gdx = gdx, wantgdx = "yes", wantlst = "yes",
    comments = paste0("energyRt ", name))

  if (verbose) cat("Submitting to NEOS ...\n")
  h <- neos_submit_job(xml, timeout = 300)
  if (verbose) cat("  NEOS job ", h$job, "\n", sep = "")
  .neos_record_job(dir, h)
  neos_wait(h$job, h$password, poll = 5,
            max_wait = s$neos_max_wait %||% 1800, verbose = isTRUE(verbose))
  cc <- neos_completion_code(h$job, h$password)
  if (verbose) cat("  NEOS completion: ", cc, "\n", sep = "")

  # Fetch the returned workspace zip; copy its solution CSVs into tmp.dir/output/
  # (the model wrote them flat since we flattened `output/`), which is exactly
  # where read_solution() looks (variable_list.csv, log.csv, per-variable CSVs).
  zb <- neos_get_output_file(h$job, h$password, "solver-output.zip", timeout = 300)
  zf <- file.path(dir, "neos-output.zip")
  ux <- file.path(dir, "_neos_unzip")
  unlink(ux, recursive = TRUE); dir.create(ux, showWarnings = FALSE)
  # A job that failed on the server has no workspace: the reply is a short
  # text, not an archive, and the server's account of the job is the only
  # explanation there is.
  is_zip <- length(zb) > 4L && identical(zb[1:2], charToRaw("PK"))
  if (!is_zip || !identical(cc, "Normal")) {
    rf <- file.path(dir, "neos-results.txt")
    res <- .neos_save_results(h, rf)
    if (!is_zip) {
      unlink(zf)
      stop("NEOS job ", h$job, " returned no output (completion: ", cc, ").",
           if (length(res)) {
             paste0("\nNEOS reported:\n",
                    paste0("  ", utils::tail(res, 25L), collapse = "\n"),
                    "\nFull text: ", rf)
           } else {
             "\nNEOS gave no account of the job."
           },
           call. = FALSE)
    }
    if (verbose) cat("  NEOS results: ", rf, "\n", sep = "")
  }
  writeBin(zb, zf)
  utils::unzip(zf, exdir = ux)
  # Clear `output/` first. `file.copy(overwrite = TRUE)` only replaces what the
  # NEW payload contains, so a per-variable CSV (or log.csv) from a PREVIOUS
  # solve of the same scenario survives and is read back as part of this one --
  # a stale mixture that looks like a complete solution.
  outdir <- file.path(dir, "output")
  unlink(outdir, recursive = TRUE)
  dir.create(outdir, showWarnings = FALSE, recursive = TRUE)
  csvs <- list.files(ux, pattern = "\\.csv$", full.names = TRUE, recursive = TRUE)
  if (length(csvs)) file.copy(csvs, outdir, overwrite = TRUE)

  # Which artefact IS the solution depends on the exchange format. With
  # `import_format` unset the template writes one csv per variable, and those
  # are it. With `import_format = "gdx"` it `execute_unload`s the solution to
  # output.gdx and writes only variable_list.csv / log.csv beside it
  # (R/write_gams.R), so the gdx carries the values and the csvs are just the
  # index -- and it is several times smaller than the per-variable csvs while
  # also carrying the marginals. `read_solution()` opens
  # <solver.dir>/output/output.gdx, which is where the flattened workspace's
  # own output.gdx has to land.
  if (grepl("gdx", as.character(s$import_format %||% ""), ignore.case = TRUE)) {
    og <- list.files(ux, pattern = "^output\\.gdx$", full.names = TRUE,
                     recursive = TRUE)
    if (!length(og)) {
      stop("NEOS job ", h$job, " returned no output.gdx (completion: ", cc,
           "). See the .lst in ", ux, call. = FALSE)
    }
    file.copy(og[1], file.path(outdir, "output.gdx"), overwrite = TRUE)
  } else if (!length(csvs)) {
    stop("NEOS job ", h$job, " returned no CSV output (completion: ", cc,
         "). See the .lst in ", ux, call. = FALSE)
  }

  if (identical(cc, "Normal")) 0L else 1L
}

# The handle of the submitted job, kept beside the model so the job can still
# be queried (`neos_final_results()`, `neos_get_output_file()`) after the
# session that submitted it is gone.
#' @noRd
.neos_record_job <- function(dir, h) {
  f <- fp(dir, "neos.yml")
  a <- if (file.exists(f)) yaml::read_yaml(f) else list()
  a$job <- h$job
  a$job_password <- h$password
  a$submitted <- format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
  yaml::write_yaml(a, f)
  invisible(f)
}

# The server's own account of a job, written to `file`; its non-empty lines are
# returned, `character()` when the server gives none.
#' @noRd
.neos_save_results <- function(h, file) {
  res <- tryCatch(neos_final_results(h$job, h$password),
                  error = function(e) "")
  res <- unlist(strsplit(res, "\r?\n"))
  res <- res[nzchar(trimws(res))]
  if (length(res)) writeLines(res, file)
  res
}

# The in-process route: submit, wait for the job and collect the result in the
# caller's own process. `.neos_run_dir()` needs no scenario -- only the run
# directory and the solver spec -- which is what lets the same code run in a
# detached child (`.neos_solve_only()`).
#' @noRd
.neos_call_solver <- function(arg, scen) {
  .neos_run_dir(arg$solver.dir, scen@settings@solver, scen@name, arg$verbose)
}

# Beside the model: a spec the child can read, and a one-line driver to run.
#
# The email is deliberately NOT written here. It is personal data, and a run
# directory gets copied, archived and sometimes committed; the child inherits
# it through the environment instead, which `set_neos_email()` already
# populates for exactly this reason (the Pyomo/NEOS shim reads it the same
# way). `--vanilla` drops `.Renviron` and the profiles but keeps the inherited
# process environment, so exporting it here is what reaches the child.
#' @noRd
.neos_write_driver <- function(scen, arg) {
  s <- scen@settings@solver
  email <- get_neos_email()
  if (!is.null(email)) Sys.setenv(NEOS_EMAIL = email)
  yaml::write_yaml(
    list(lang = s$lang %||% "GAMS",
         neos_solver = s$neos_solver %||% s$solver %||% "CPLEX",
         neos_category = s$neos_category %||% "milp",
         neos_max_wait = s$neos_max_wait %||% 1800,
         import_format = s$import_format %||% "",
         name = scen@name,
         # Whether the child narrates. A detached child keeps the caller's
         # console on Windows whatever `system()` is told (measured: neither
         # `ignore.stdout`, `invisible` nor `show.output.on.console` suppresses
         # a `wait = FALSE` child), so the only place this can be decided is
         # inside the child. `invisible = TRUE` asks for no console of its own,
         # which on a detached run means no output.
         verbose = isTRUE(arg$verbose) && !isTRUE(arg$invisible)),
    fp(arg$solver.dir, "neos.yml"))
  # `.mm_load_line()` is not matrix-specific: it emits `pkgload::load_all()`
  # for a dev tree and `library()` for an installed package, which is the
  # difference between a child that can see `.neos_solve_only()` and one that
  # cannot.
  writeLines(
    c(.mm_load_line(),
      paste0("energyRt:::.neos_solve_only(",
             deparse(gsub("[\\\\/]+", "/", arg$solver.dir)), ")")),
    fp(arg$solver.dir, "neos.R"))
  scen@settings@solver$cmdline <- paste(
    shQuote(fp(R.home("bin"), "Rscript")), "--vanilla neos.R")
  scen
}

# The child's whole job: submit, wait for NEOS, collect, and close the run
# record the parent left open -- the record is the only channel back, since the
# parent returned as soon as the launch succeeded. Mirrors `mm_run()`, which
# does the same for a detached matrix solve.
#' @noRd
.neos_solve_only <- function(dir) {
  a <- yaml::read_yaml(fp(dir, "neos.yml"))
  writeLines(as.character(Sys.getpid()), fp(dir, "neos.pid"))
  # Claim the record for THIS process. A detached run otherwise carries the
  # launcher's pid, which says nothing about the job, so `.get_pid_state()`
  # answers `unknown` and the busy guard blocks the run until someone clears
  # it. With the child's own pid a killed child reads as `dead` instead.
  .run_record_own(dir)
  spec <- list(lang = a$lang, neos_solver = a$neos_solver,
               neos_category = a$neos_category,
               neos_max_wait = a$neos_max_wait,
               import_format = a$import_format)
  rs <- tryCatch(.neos_run_dir(dir, spec, a$name %||% "",
                               verbose = isTRUE(a$verbose)),
                 error = function(e) {
                   .emit("NEOS: ", conditionMessage(e))
                   1L
                 })
  # `finished`, not `solved`: the solver ran, but nothing has read the solution
  # into a scenario, so optimality is not established here. `read_solution()`
  # promotes it when it reads. An objective is not available without decoding,
  # which is the reader's job.
  .run_record_close(dir, if (identical(rs, 0L)) "finished" else "not-optimal")
  invisible(rs)
}

# NEW version ####

# =============================================================================#
# Solve model / scenario objects via the interpolate_model() mapping pipeline.
# (Merged from the former solve_new.R.) solve_model()/solve_scenario() build
# the interpolated scenario with interpolate_model() and reuse the
# write/run/read framework above (.executeScenario()).
# =============================================================================#



# Finalise an `interp_mod()`-built scenario so the write / solve framework can
# run on it: attach the solver source-code templates and flag the scenario as
# interpolated. Mirrors the tail of `interpolate()`.
.finalize_interp <- function(scen, check = TRUE) {
  if (is_empty(scen@settings@sourceCode)) {
    scen@settings@sourceCode <- .modelCode
  }
  scen@status$interpolated <- TRUE
  scen@status$script <- FALSE
  if (isTRUE(check)) scen <- .check_scen_par(scen)
  scen
}

# What a scenario's INPUTS are, whatever solves them: the model, the sets and
# the row count of every parameter.
#' @noRd
.inputs_parts <- function(scen) {
  mh <- tryCatch(scen@model@misc$hash %||% model_hash(scen@model),
                 error = function(e) "")
  P <- scen@modInp@parameters
  nm <- sort(names(P))
  rows <- vapply(nm, function(n) {
    tryCatch(as.integer(.ms_rows(P[[n]])), error = function(e) NA_integer_)
  }, integer(1))
  # the groups count where they were asked for
  rows <- rows[!(nm %in% c("progroup", "commgroup", "mProGroup", "mCommGroup") &
                   rows %in% 0L)]
  list(model = mh, rows = rows)
}

# The identity of the inputs a scenario was interpolated to. Taken once, when
# the scenario is built, and carried in `@misc$inputs_id`; a run records the
# one it was written from, so a run of earlier inputs can be told from a run
# of these. Empty for a scenario built before it was kept.
#' @noRd
.inputs_id <- function(scen) {
  as.character(scen@misc$inputs_id %||% "")[1]
}

#' @noRd
.inputs_stamp <- function(scen) {
  inp <- .inputs_parts(scen)
  parts <- list(
    model = as.character(inp$model)[1],
    sets = .sets_text(scen),
    rows = .rows_text(inp$rows))
  parts$groups <- tryCatch(.scale_groups_used(scen), error = function(e) NULL)
  scen@misc$inputs_id <- rlang::hash(parts)
  scen
}

# The sets of a scenario as plain strings, one per set, and the row counts as
# one. Two builds of the same model hold sets that are `identical()` and
# still serialise differently, so a hash of the objects themselves would tell
# every build from every other.
#' @noRd
.sets_text <- function(scen) {
  st <- scen@modInp@sets
  unlist(lapply(st[sort(names(st))], function(x) {
    paste(as.character(unlist(x, use.names = FALSE)), collapse = "\r")
  }))
}

#' @noRd
.rows_text <- function(rows) paste(names(rows), rows, collapse = "\r")

# The exchange formats as the writer of the solver's language sets them. A
# preset may leave `import_format` / `export_format` empty and the writer fills
# them while it writes, so the fingerprint recorded with a written run carries
# the filled values. Resolved here the same way, a preset that leaves them
# empty fingerprints to the run it wrote and the run is resumed, not written
# again.
#' @noRd
.fingerprint_formats <- function(sv) {
  if (!is.list(sv)) return(sv)
  blk <- .fold_code_block(sv$lang %||% character())
  if (is.na(blk)) {
    sv$export_format <- "arrow"
    sv$import_format <- "arrow"
  } else if (blk %in% c("JuMP", "PYOMOConcrete")) {
    sv <- .resolve_exchange_formats(sv)
  } else if (blk == "GAMS") {
    # the GAMS writer: none named -> gms; any other name -> gdx. A value it
    # has already set (gms, gdx) stays, so a written run resolves to itself.
    sv$export_format <- sv$export_format %||% "gms"
    im <- sv$import_format
    sv$import_format <- if (is.null(im)) "gms" else
      if (tolower(im) %in% c("gms", "gdx")) im else "gdx"
  }
  sv$export_format <- .arrow_format(sv$export_format)
  sv$import_format <- .arrow_format(sv$import_format)
  sv
}

# A cheap fingerprint of the PROBLEM a run was written from.
#
# `model_hash()` covers every declared value, so what the shape adds is the
# interpolation settings -- sparse / fold / prune, the calendar, the horizon, a
# geoscale cut -- which change the sets or the row counts rather than the model.
# Row counts come from each parameter's saved dimension stamp where there is
# one (`.ms_rows()`), so no parameter data is read and the whole thing is cheap
# enough to compute on every write.
.problem_fingerprint <- function(scen) {
  inp <- .inputs_parts(scen)
  mh <- inp$model
  rows <- inp$rows
  # The backend is part of the identity too. A different preset usually lands
  # in a different run (the label is the preset name), but the SAME preset with
  # a different method or backend would otherwise resume onto files written for
  # the other one. Only the stable identity fields are hashed -- never
  # `cmdline`, which carries local paths, nor `code`, which is provenance.
  #
  # `substitute` and `presolve` are here because the WRITER reads them
  # (R/write_mm.R): they decide which equations are substituted away and
  # whether multimod presolves while streaming, so the same scenario under a
  # different value of either writes a different matrix. Resuming onto files
  # written with the other value would solve a different problem.
  sv <- .fingerprint_formats(scen@settings@solver)
  keep <- c("name", "lang", "solver", "method", "backend",
            "import_format", "export_format", "substitute", "presolve")
  parts <- list(model = as.character(mh)[1],
                sets = .sets_text(scen),
                rows = .rows_text(rows),
                solver = vapply(keep, function(k) {
                  paste(as.character(sv[[k]] %||% ""), collapse = " ")
                }, character(1)))
  # the limits left out of the written model: the same scenario without them
  # is another problem. Absent when nothing is excluded, so the fingerprint of
  # a run written before this existed still matches.
  ex <- as.character(scen@misc$excluded %||% character())
  if (length(ex)) parts$excluded <- sort(ex)
  # a request for duals changes how the matrix is written
  du <- scen@misc$duals
  if (!is.null(du)) parts$duals <- if (isTRUE(du)) "all" else sort(du)
  rlang::hash(parts)
}

# The write stage does not only emit files: every writer also sets
# `settings@solver$cmdline` -- and for GAMS and the matrix route the exchange
# formats -- which is what `.call_solver()` then runs. Resuming skips that, so
# the configuration is restored from what the write itself persisted: the
# identity from the run's own `solver.csv` (via .solver_identity(), the source
# `import_solution(restore_solver=)` already trusts) and the command from
# `run.yml`. `$code` is deliberately not restored -- it is provenance written
# into solver.csv and nothing in the package consumes it (R/read.R:552).
.restore_write_settings <- function(scen, arg) {
  idn <- tryCatch(.solver_identity(arg$solver.dir), error = function(e) NULL)
  for (k in names(idn)) {
    if (is_empty(scen@settings@solver[[k]])) {
      scen@settings@solver[[k]] <- idn[[k]]
    }
  }
  rec <- tryCatch(yaml::read_yaml(fp(arg$run.dir, "run.yml")),
                  error = function(e) NULL)
  cl <- as.character(rec$cmdline %||% "")
  if (length(cl) == 1L && nzchar(cl)) scen@settings@solver$cmdline <- cl
  scen
}

# May `solve(continue = TRUE)` go on from this run? It answers the `write`
# flag, FALSE, or stops with the reason: the run must hold the handle of a job
# sent to a solve service, and its fingerprint must still be this problem's.
.run_continuable <- function(scen, arg) {
  rd <- arg$run.dir
  label <- arg$run.label %||% basename(rd %||% "")
  no <- function(why) {
    stop("continue = TRUE: run '", label, "' ", why, call. = FALSE)
  }
  if (is_empty(rd) || !dir.exists(rd)) no("does not exist; solve it first")
  if (!file.exists(fp(rd, "cloud_job.yml"))) {
    no("has no job on a solve service to go on from")
  }
  rec <- tryCatch(yaml::read_yaml(fp(rd, "run.yml")), error = function(e) NULL)
  want <- as.character(rec$fingerprint %||% "")
  if (nzchar(want) && !identical(want, .problem_fingerprint(scen))) {
    no("was written for a different problem; solve the scenario again")
  }
  FALSE
}

# May `solve()` skip the write and run what is already in the run directory?
#
# Only for a run that was WRITTEN and not yet solved, and only when its
# fingerprint still matches this problem. A mismatch, a missing fingerprint (a
# run written before fingerprints were kept) or any other status all answer
# FALSE, so the cost of not knowing is a wasted write rather than a solve of a
# model the caller has since changed.
.run_resumable <- function(scen, arg) {
  rd <- arg$run.dir
  if (is_empty(rd)) return(FALSE)
  ry <- fp(rd, "run.yml")
  if (!file.exists(ry)) return(FALSE)
  rec <- tryCatch(yaml::read_yaml(ry), error = function(e) NULL)
  if (is.null(rec)) return(FALSE)
  # the solve stage resumes a run only while it is written; the write stage
  # (write_model) also keeps one that has been solved since
  ok <- arg$resume_status %||% "written"
  if (!as.character(rec$status %||% "") %in% ok) return(FALSE)
  want <- as.character(rec$fingerprint %||% "")
  if (!nzchar(want)) return(FALSE)
  identical(want, .problem_fingerprint(scen))
}

# Load on-disk parameter data back into the in-memory `@data` slots so the
# `write_*` helpers (which read `@data` directly) see the full model. No-op for
# an in-memory scenario. The parameter store on disk is left untouched.
.materialize_modInp <- function(scen) {
  if (!isOnDisk(scen@modInp)) {
    return(scen)
  }
  for (nm in names(scen@modInp@parameters)) {
    p <- scen@modInp@parameters[[nm]]
    if (!isOnDisk(p)) next
    d <- get_data_slot(p) # reads from the on-disk parameter store
    if (is.null(d)) d <- p@data
    # Normalise column classes after the parquet/csv round-trip: an all-NA folded
    # column (region/timeslice) comes back as `vctrs_unspecified` and a whole-number
    # value narrows to integer, so force the in-memory classes (character dims,
    # integer year, numeric value) to match an in-memory build exactly.
    p@data <- force_cols_classes(d)
    scen@modInp@parameters[[nm]] <- mark_inMemory(p)
  }
  scen@modInp <- mark_inMemory(scen@modInp)
  scen
}

#' Solve a model or an interpolated scenario
#'
#' `solve_model()` interpolates a model with [interpolate_model()] and solves
#' it (an already-interpolated scenario passed to it is solved as-is; an
#' un-interpolated one is interpolated first). `solve_scenario()` solves a
#' scenario that was already interpolated with [interpolate_model()] and
#' errors otherwise. Both reuse the write / run / read framework
#' (`.executeScenario()`); all solver backends (GLPK/GMPL, GAMS, Pyomo, JuMP,
#' and the `mm` matrix route) work unchanged.
#'
#' @param object a model object (`solve_model()`) or an interpolated scenario
#'   object (`solve_scenario()`).
#' @param name character name of the scenario to create / return.
#' @param kvl logical or `NULL`; what the caller expects of Kirchhoff's
#'   voltage law. It GUARDS rather than builds -- the cycle constraints are
#'   baked in at interpolation time, so this is the last chance to notice that
#'   a solve is about to differ from what was asked for. `NULL` reports what
#'   the scenario actually carries.
#' @param a,b the `solve()` S4 signature: `a` the model, `b` the scenario name.
#' @param solver a character or list with solver settings. When `NULL`, the
#'   scenario's own solver settings or `get_default_solver()` are used.
#' @param ondisk,fold passed to [interpolate_model()]. `ondisk = NULL` takes the
#'   `ondisk` option; `fold = FALSE` keeps the parameters unfolded.
#' @param solver.dir character, an EXTERNAL solver working directory. When
#'   set, the solve runs there verbatim and records no run; the default
#'   (`NULL`) solves into the scenario's own run directory
#'   `runs/[<variant>/]<label>/`.
#' @param transient logical, use a throwaway timestamp directory deleted
#'   after the run (no run record).
#' @param wait logical. `TRUE` (default) blocks until the solver exits.
#'   `FALSE` launches it detached and returns at once, leaving the run record
#'   at `status: "running"` for the solver's process to close; collect the
#'   result later with [read_solution()] (`save = TRUE` to keep it). Detached
#'   solving works for the backends that launch a solver process -- GLPK,
#'   GAMS, Pyomo and JuMP -- and is refused together with `read.solution =
#'   TRUE`, `transient = TRUE` or an external `solver.dir`, none of which can
#'   be honoured once the call returns before the solve does.
#' @param invisible logical; whether the launched solver is kept from having a
#'   console of its own. `FALSE` (the default of `solve_scenario()`) lets it
#'   show one, `TRUE` hides it, and `NULL` (the default of `solve_model()`)
#'   takes the solver preset's own `$invisible`, and `TRUE` when it sets
#'   none. It is independent of `wait`: on Windows a detached solver's console
#'   is how the run is watched, so `wait = FALSE, invisible = FALSE` is the
#'   combination that shows its progress. In an interactive session that
#'   window stays open after the solver ends, to be read and closed by hand.
#' @param exclude limits to leave out of the written model: `"cumulative"`
#'   (supply reserves and the cumulative import and export limits),
#'   constraint names among `eqSupReserveUp`, `eqSupReserveLo`,
#'   `eqSupReserveFx`, `eqImportRowResUp`, `eqExportRowResUp`, or the names
#'   of the scenario's custom constraints (see [newConstraint()]). Excluding one
#'   side of a reserve also excludes a fixed reserve. The scenario and its
#'   limits are not changed: the rows are not written, the run records what
#'   was excluded, and [verify_solution()] reports each excluded limit the
#'   solution exceeds (check `excluded_limits`). A solver preset may carry
#'   `exclude` too.
#' @param duals the duals to keep from the solve: `NULL` (default) takes the
#'   solver preset's `duals`, and `TRUE` when the preset has none; `TRUE` the
#'   dual of every constraint and the reduced cost of every variable the
#'   solver returns; `FALSE` none; or a character vector of constraint
#'   names (`"eqBal"`, the name of a custom constraint), with which the
#'   reduced costs are kept too. They are stored in `modOut@duals` and read
#'   with [getData()]: a constraint by its name, a variable with
#'   `duals = TRUE`. On the matrix route (`mm_*` presets) a constraint
#'   named here is not substituted. A row the matrix writer turns into a
#'   bound on a variable gets its dual from that variable's reduced cost
#'   (marked `decoded`); a row it removes returns none. The solve reports
#'   which constraints came back without one, and a preset with
#'   `presolve = FALSE` writes every row. The GLPK, JuMP and Pyomo routes return the duals of every row; a GAMS run returns them with GDX output (`gams_gdx_*` presets). A solver preset
#'   may carry `duals` too.
#' @param round clean the values on the way out: `FALSE` (default) writes them
#'   as they are, `TRUE` snaps every value whose magnitude is below
#'   `round_tol` to exactly `0`, and a number additionally rounds to that many
#'   digits. It runs on the scenario the writers are about to read, so a model
#'   already built -- or stored on disk, which [round_scenario()] declines --
#'   is cleaned without rebuilding it. Off by default because it changes
#'   values; `validate_scenario_parameters()` reports a tiny value rather than
#'   editing it.
#' @param round_tol the magnitude below which `round` snaps a value to zero;
#'   `NULL` takes `getOption("energyRt.tiny_value_tol")`, 1e-12.
#' @param log where the solver's own log is kept, beside the run record:
#'   `TRUE` (the default) writes `solver.log`, a string names the file instead,
#'   and `FALSE` asks the backend not to log. `NULL` takes the solver preset's
#'   own `$log` and `TRUE` when it sets none. The solver is asked to log
#'   natively rather than having its console redirected, so the log and a
#'   visible console are not alternatives.
#' @param tmp.dir,tmp.del deprecated aliases of `solver.dir` / `transient`.
#' @param continue logical, for a run solved on a solve service: go on from
#'   the job the service ran for it instead of writing and sending the matrix
#'   again. A job that stopped at its time limit runs its next round from where
#'   it stopped; one that finished with its solver state kept (`keep_state` on
#'   the preset) is followed by a job that starts from that solved point; any
#'   other is run once more from the start. The solver settings are the first
#'   job's; the preset's GPU and time limit apply. The new solution replaces
#'   the run's. A run with no such job is refused. See [mm_run()].
#' @param force logical, re-solve a scenario already solved to optimal; and
#'   claim a run whose `running` record this session cannot verify -- a
#'   detached solve it cannot see, a record from another machine, one written
#'   before process ids were kept. It does NOT claim a run whose process is
#'   alive on this host: that solver is still writing the directory, so solve
#'   into another run (`run = "<label>"`) or wait for it. In `solve_model()`
#'   on an interpolated scenario, `force = TRUE` also interpolates it again
#'   from its own model and settings; without it the scenario goes to
#'   `solve_scenario()` as it is.
#' @param variant character (`solve_scenario()` only): declare the scenario's
#'   interpolated problem an OWN-PROBLEM VARIANT of this name. Its solves
#'   land in `runs/<variant>/<solve>/`, and [save_scenario()] stores the
#'   variant's problem (`modInp`, settings snapshot, `variant.yml`) under
#'   `runs/<variant>/` — once, shared by all its solves — leaving the
#'   scenario-level (base) problem untouched. Switch between problems with
#'   [read_solution()] (`run = "<variant>/<solve>"` vs `run = "<solve>"`).
#' @param ... for `solve_model()`, arguments are routed to
#'   [interpolate_model()] (settings / calendar / horizon / model data) or to
#'   the solver run (`solver.dir`, `transient`, `force`, `read.solution`,
#'   `wait`, `verbose`, `run`, `run.conflict`, `n.threads`, ...). For
#'   `solve_scenario()`, arguments are passed to `.executeScenario()`. Set
#'   `verbose = FALSE` for a quiet run: it silences both the progress messages
#'   and the solver's own console output.
#'
#'   `run` doubles as the run label: `TRUE`/`FALSE` keeps its historical
#'   meaning (run the solver or only write the script), while a character
#'   value names the run — the solve lands in `<scenario>/runs/<run>/` (or
#'   `runs/<variant>/<run>/` for an own-problem variant) with a `run.yml`
#'   provenance record (default label: the solver directory name, e.g.
#'   `"glpk"`). `run.conflict` controls an existing recorded run under the
#'   same label: `"overwrite"` (default), `"suffix"` (append `-2`, `-3`,
#'   ...), `"error"`. See [scenario_runs()] to list runs and
#'   [read_solution()] to switch between them.
#'
#' @seealso [interpolate_model()], [read_solution()]
#' @return a scenario object with the solution.
#' @rdname solve_model
#' @export
#' @examples
#' \dontrun{
#' open_project(tempdir())
#'
#' topia_elc <- topia$modules$electricity
#' mod  <- newModel("TOPIA", data = topia_elc$repo,
#'                  calendar = topia$modules$calendars$d365_h24_1dps,
#'                  region = topia_elc$regions,
#'                  horizon = topia$modules$horizons$BY2025_50_by10,
#'                  discount = 0.05)
#' mod <- setGeoscale(mod, topia_elc$geoscale)
#' scen <- solve_model(mod, name = "REF", solver = solver_options$glpk)
#'
#' sum(getData(scen, "vObjective", merge = TRUE)$value)
#'
#' # or in two steps, which is what you want when the inputs need inspecting
#' # before the solver sees them
#' scen <- interpolate_model(mod, name = "BASE2")
#' scen <- solve_scenario(scen, solver = solver_options$glpk)
#' }
#' @family solving
solve_model <- function(object, name = NULL, solver = NULL,
                        ondisk = NULL, fold = FALSE, invisible = NULL, ...) {
  if (inherits(object, "scenario")) {
    # `...` carries both interpolation and solver arguments. They are routed
    # apart, or an interpolation knob is handed to the solver and the build
    # it was meant to change happens without it.
    .dots <- list(...)
    .is_solve <- names(.dots) %in% .solve_arg_names()
    .interp_args <- .dots[!.is_solve]
    .solve_args <- .dots[.is_solve]
    # `verbose` belongs to both steps
    .v <- .dots[["verbose"]] %||% .dots[["echo"]]

    .again <- isTRUE(object@status$interpolated) && isTRUE(.dots[["force"]])
    if (.again && identical(object@misc$base_year$mode, "separate")) {
      stop("Scenario '", object@name, "' is a projection built on a separate ",
           "base year, which `force = TRUE` cannot rebuild from the scenario ",
           "alone. Re-interpolate it with interpolate_model().", call. = FALSE)
    }
    if (.again) {
      # rebuilt from its own model and settings, in the mode it is in
      .say("Scenario '", object@name, "': force = TRUE, interpolating again")
      if (!is.null(.v)) .interp_args$verbose <- .v
      object <- do.call(interpolate_model, c(
        list(object@model, object@settings, name = object@name,
             ondisk = isOnDisk(object), overwrite = TRUE, fold = fold),
        .interp_args))
    } else if (!isTRUE(object@status$interpolated)) {
      if (!is.null(.v)) .interp_args$verbose <- .v
      # settings the scenario was given (newScenario(<settings>)) go with it;
      # the empty ones a bare scenario holds would override the model's
      .own <- if (!identical(object@settings, methods::new("settings"))) {
        list(object@settings)
      }
      object <- do.call(interpolate_model, c(
        list(object@model), .own,
        list(name = object@name, ondisk = ondisk, fold = fold),
        .interp_args))
    } else if (length(.interp_args)) {
      # Already built. An interpolation argument now can only be honoured by
      # rebuilding, so rather than solve something other than what was asked
      # for, say which knob disagrees and stop. Matching values are no
      # disagreement and pass straight through.
      .rec <- object@misc$base_year %||% list()
      # The record keys the base year by what it IS, the arguments by what to
      # do -- so they are compared through a map, not by name. Anything the
      # record cannot speak for (a calendar, a horizon) differs by definition:
      # it could only be honoured by rebuilding.
      .key <- c(base_year_capacity = "capacity",
                base_year_relax = "relax",
                base_year_scenario = "scenario")
      .differs <- vapply(names(.interp_args), function(k) {
        kk <- if (k %in% names(.key)) .key[[k]] else NA_character_
        if (is.na(kk) || !kk %in% names(.rec)) return(TRUE)
        .was <- .rec[[kk]]
        .now <- .interp_args[[k]]
        if (identical(k, "base_year_scenario")) {
          # a source is recorded by name; accept a name or the object itself
          .now <- if (is(.now, "scenario")) .now@name else as.character(.now)
          .was <- as.character(.was %||% "")
        }
        !isTRUE(all.equal(.was, .now))
      }, logical(1))
      if (any(.differs)) {
        stop("`", paste(names(.interp_args)[.differs], collapse = "`, `"),
             "` differ", if (sum(.differs) == 1L) "s" else "",
             " from what scenario '", object@name, "' was interpolated with",
             if (length(.rec$capacity) && !is.na(.rec$capacity))
               paste0(" (base_year_capacity = \"", .rec$capacity, "\")")
             else "",
             ". An interpolated scenario cannot adopt a build argument at ",
             "solve time. Re-interpolate with interpolate_model(), or call ",
             "solve_model() on the model.", call. = FALSE)
      }
    }
    if (isTRUE(object@status$interpolated) && !.again &&
        !identical(.v, FALSE) && !identical(.v, 0)) {
      .say("Scenario '", object@name, "' is already interpolated with the ",
           "same parameters; passing it to solve_scenario(). Use ",
           "force = TRUE to interpolate it again.")
    }
    return(do.call(solve_scenario,
                   c(list(object = object, name = name %||% object@name,
                          solver = solver, invisible = invisible),
                     .solve_args)))
  }
  if (!inherits(object, "model")) {
    stop("`solve_model()` expects a model or scenario object. ",
         "Use `solve_scenario()` for an interpolated scenario.")
  }
  dots <- list(...)
  # Arguments that belong to the solver run rather than to interpolation
  # (tmp.dir/tmp.del are the deprecated aliases of solver.dir/transient).
  # `echo` is the pre-0.93 name of `verbose` and is listed so it reaches the
  # solver run, where `.resolve_verbose_arg()` accepts it with a warning
  # instead of it being taken for an interpolation argument.
  is_solve <- names(dots) %in% .solve_arg_names()
  iarg <- dots[!is_solve]
  sarg <- dots[is_solve]
  # `verbose` belongs to both steps
  v <- dots[["verbose"]] %||% dots[["echo"]]
  if (!is.null(v)) iarg$verbose <- v

  scen <- do.call(
    interpolate_model,
    c(list(object = object, name = name, ondisk = ondisk, fold = fold), iarg)
  )

  do.call(solve_scenario,
          c(list(object = scen, solver = solver, invisible = invisible), sarg))
}

#' @rdname solve_model
#' @export
solve_scenario <- function(object, name = object@name,
                           solver = NULL, solver.dir = NULL,
                       transient = FALSE, force = FALSE, kvl = NULL,
                       variant = NULL, wait = TRUE, invisible = FALSE,
                       log = NULL, round = FALSE, round_tol = NULL, ...,
                       tmp.dir = NULL, tmp.del = NULL, exclude = NULL,
                       duals = NULL, continue = FALSE) {
  if (!is.null(variant)) {
    # own-problem variant: the interpolated problem in `object` belongs to this
    # named variant — its solves land in runs/<variant>/<solve>/ and
    # save_scenario() stores its modInp under runs/<variant>/modInp/
    stopifnot(is.character(variant), length(variant) == 1L)
    object@misc$variant <- if (nzchar(variant)) variant else NULL
  }
  .log_t0 <- Sys.time()
  if (!is.null(tmp.dir)) {
    rlang::warn(
      "The `tmp.dir` argument is deprecated; use `solver.dir`.",
      .frequency = "once", .frequency_id = "energyRt-tmp.dir-deprecated")
    if (is.null(solver.dir)) solver.dir <- tmp.dir
  }
  if (!is.null(tmp.del)) {
    rlang::warn(
      "The `tmp.del` argument is deprecated; use `transient`.",
      .frequency = "once", .frequency_id = "energyRt-tmp.del-deprecated")
    transient <- tmp.del
  }
  if (!inherits(object, "scenario")) {
    stop("`solve_scenario()` expects a scenario built by `interpolate_model()`. ",
         "Use `solve_model()` for a model object.")
  }
  if (!isTRUE(object@status$interpolated)) {
    stop("Scenario is not interpolated. Build it with `interpolate_model()` ",
         "or call `solve_model()` on the model.")
  }
  # `kvl` here GUARDS rather than builds -- the cycle constraints are baked in at
  # interpolation time, so this is the last chance to notice that a solve is
  # about to differ from what was asked for. KVL changes the answer, and the
  # difference is silent otherwise: a scenario built without it simply solves
  # the transport relaxation and reports nothing unusual.
  .kvl_guard(object, kvl)
  if (isTRUE(object@status$optimal) && !isTRUE(force) && !isTRUE(continue)) {
    .say("The scenario is already solved to optimal.\n",
            "Use 'force = TRUE' to solve it again.")
    return(object)
  }

  scen <- .finalize_interp(object)
  scen@name <- name

  # The parameter data is NOT loaded into memory before writing. Every writer
  # reads each parameter through get_data_slot(), which serves an on-disk store
  # transparently -- `.sm_to_glpk()` (R/write_glpk.R) and the GAMS, Pyomo and
  # JuMP equivalents all open with `obj@data <- get_data_slot(obj)` -- and the
  # `mm` route hands multimod the store to stream as it builds the matrix,
  # then sheds the tables. Materialising first changes no written byte and
  # doubles the live scenario.

  arg <- list(...)
  arg$interpolate <- FALSE
  # "auto": write unless this run already holds this very problem, written and
  # not yet solved. Resolved in .executeScenario(), once the run directory is
  # known. An explicit `write` in `...` still wins.
  if (is_empty(arg[["write"]])) arg$write <- "auto"
  # `run` names the run. It used to double as a logical meaning
  # run-or-only-write, which is what made "write without solving" and "name
  # this run" one argument with two unrelated senses. The logical still works
  # and warns; writing without solving is write_model()'s job.
  if (is.logical(arg[["run"]])) {
    .en_deprecate_once("solve_scenario_run_logical", paste0(
      "`run` is the run's LABEL; a logical is deprecated. Pass ",
      "`run = \"<label>\"` to name the run, and use `write_model()` to ",
      "write without solving. The logical form will be removed before 1.0."))
  }
  arg$force <- force
  if (!is.null(solver)) arg[["solver"]] <- solver
  if (!is.null(solver.dir)) arg$solver.dir <- solver.dir
  arg$transient <- transient
  arg$round <- round
  arg$round_tol <- round_tol
  arg$exclude <- exclude
  arg$duals <- duals
  arg$continue <- isTRUE(continue)
  arg$wait <- wait
  # `NULL` leaves the chain in `.executeScenario()` intact: this argument, then
  # the preset's own `$invisible`, then TRUE. Declared rather than left to
  # `...` because it is the only way to watch a detached solve, and `...` gave
  # it no name to find. NB the formal shadows `base::invisible()` inside this
  # function -- return values here are plain.
  if (!is.null(invisible)) arg$invisible <- invisible
  # Same chain as `invisible`: this argument, then the preset's own `$log`,
  # then TRUE. A detached solve is the case it matters most for -- the console
  # goes with the child process, the log does not.
  if (!is.null(log)) arg$log <- log
  # A detached solve returns before the solver has written anything, so the
  # three things that assume a finished directory are refused rather than
  # silently reinterpreted. Each is a different mistake and says so.
  if (!isTRUE(wait)) {
    if (isTRUE(arg$read.solution)) {
      stop("`read.solution = TRUE` cannot be honoured with `wait = FALSE`: ",
           "the solver has written nothing when this call returns. Collect ",
           "the run later with read_solution(scenario, run, save = TRUE).",
           call. = FALSE)
    }
    if (isTRUE(transient)) {
      stop("`transient = TRUE` deletes the solver directory when this call ",
           "returns, which with `wait = FALSE` is while the solver is still ",
           "using it.", call. = FALSE)
    }
    if (!is.null(solver.dir)) {
      stop("`solver.dir` turns off the run record (external mode), and a ",
           "detached solve with no record cannot be tracked or collected. ",
           "Drop `solver.dir`, or solve with `wait = TRUE`.", call. = FALSE)
    }
  }
  # read.solution follows `wait` unless the caller set it: there is nothing to
  # read when the solver has only just been launched
  if (is.null(arg$read.solution)) arg$read.solution <- isTRUE(wait)
  arg$scen <- scen

  scen <- do.call(.executeScenario, arg)

  if (isTRUE(transient)) {
    # The internally resolved throwaway dir is not in `arg` (resolution happens
    # inside .executeScenario) but survives on the returned scenario.
    td <- if (!is.null(solver.dir)) solver.dir else scen@misc[["solver.dir"]]
    if (!is.null(td)) {
      unlink(td, recursive = TRUE)
      scen@misc[["solver.dir"]] <- NULL
      # transient dirs are <scen>/solver/<UTC stamp> and its only tenants;
      # drop the wrapper once empty so the scenario folder stays clean
      parent <- dirname(td)
      if (identical(basename(parent), "solver") && dir.exists(parent) &&
          !length(list.files(parent, all.files = TRUE, no.. = TRUE))) {
        unlink(parent, recursive = TRUE)
      }
    }
  }
  sv <- scen@settings@solver
  .en_log("solve", scen@name,
          status = if (isTRUE(scen@status$optimal)) "optimal" else
            "not-optimal",
          duration = difftime(Sys.time(), .log_t0, units = "secs"),
          run = scen@misc$run %||% "",
          variant = .run_variant(scen),
          solver = paste0(sv$name %||% "", "/", sv$lang %||% ""),
          transient = isTRUE(transient),
          objective = tryCatch(
            round(as.numeric(get_variable(scen, "vObjective",
                                          data = TRUE)$value[1]), 4),
            error = function(e) NA_real_))
  scen
}

# ---- S4 method layer ---------------------------------------------------------
# The `solve` generic''s methods, dispatching onto the canonical
# solve_model() / solve_scenario(). These are LIVE API and live beside the
# implementations: they used to sit in R/legacy_api_shims.R, which is deleted
# wholesale at the deprecation sunset -- taking these with it.

# `b` is the scenario NAME -- that is what the `b = "character"` signatures
# below exist for. Both methods used to discard it, so `solve(mod, "RUNME")`
# silently produced a scenario called whatever the model was called. Passing
# `name =` as well as `b` is an error from R itself ("matched by multiple
# actual arguments"), which is the right answer to asking twice.
.solve_model_method <- function(a, b, ...) {
  if (missing(b)) solve_model(a, ...) else solve_model(a, name = b, ...)
}
.solve_scenario_method <- function(a, b, ...) {
  if (missing(b)) solve_scenario(a, ...) else solve_scenario(a, name = b, ...)
}

#' @rdname solve_model
#' @export
setMethod("solve", signature(a = "model", b = "character"), .solve_model_method)
setMethod("solve", signature(a = "model", b = "missing"),   .solve_model_method)
setMethod("solve", signature(a = "scenario", b = "character"),
          .solve_scenario_method)
setMethod("solve", signature(a = "scenario", b = "missing"),
          .solve_scenario_method)
setMethod("solve", signature(a = "missing", b = "missing"), function(...) {
  arg <- list(...)
  if (is.null(arg$obj)) return(do.call(NextMethod, arg))
  if (is(arg$obj, "scenario")) return(do.call(solve_scenario, arg))
  if (is(arg$obj, "model"))    return(do.call(solve_model, arg))
  NextMethod(arg)
})

utils::globalVariables(c("value", "limit", "excess"))

# Limits left out of the written model (`exclude = `) ##########################
#
# A limit is an equation that compares a variable with a parameter and is gated
# by a mapping of its own: written with that mapping empty, the backend builds
# no row for it, while the variable and its definition stay. The scenario is
# not changed; the mappings are swapped for the write and put back.

# The equations a keyword stands for.
#' @noRd
.exclude_classes <- function() {
  list(cumulative = c("eqSupReserveUp", "eqSupReserveLo", "eqSupReserveFx",
                      "eqImportRowResUp", "eqExportRowResUp"))
}

# Each excludable equation with the mapping that gates it, the variable it
# limits, the parameter holding the limit and the side of the limit.
#' @noRd
.exclude_table <- function() {
  data.frame(
    equation = c("eqSupReserveUp", "eqSupReserveLo", "eqSupReserveFx",
                 "eqImportRowResUp", "eqExportRowResUp"),
    map = c("mSupReserveUp", "meqSupReserveLo", "meqSupReserveFx",
            "mImportRowCumUp", "mExportRowCumUp"),
    variable = c("vSupReserve", "vSupReserve", "vSupReserve",
                 "vImportRowCum", "vExportRowCum"),
    parameter = c("pSupReserve", "pSupReserve", "pSupReserve",
                  "pImportRowRes", "pExportRowRes"),
    side = c("up", "lo", "fx", "up", "up"),
    stringsAsFactors = FALSE
  )
}

# `exclude` as given, to equation names. A fixed limit is both of its sides,
# so excluding either side excludes it.
#' @noRd
.exclude_resolve <- function(x, scen = NULL) {
  if (is_empty(x) || isFALSE(x)) return(character())
  cls <- .exclude_classes()
  known <- .exclude_table()$equation
  cns <- if (is.null(scen)) character() else .exclude_constraints(scen)
  if (!is.character(x) || anyNA(x)) {
    stop("`exclude = ` takes a character vector: \"",
         paste(names(cls), collapse = "\", \""), "\", equation names (",
         paste(known, collapse = ", "), ") or names of the scenario's ",
         "constraints.", call. = FALSE)
  }
  both <- intersect(x, intersect(cns, c(names(cls), known)))
  if (length(both)) {
    stop("`exclude = `: ", paste0("'", both, "'", collapse = ", "),
         " names a constraint of the scenario and a built-in limit alike. ",
         "Rename the constraint.", call. = FALSE)
  }
  bad <- setdiff(x, c(names(cls), known, cns))
  if (length(bad)) {
    stop("`exclude = `: unknown ", paste0("'", bad, "'", collapse = ", "),
         ". It takes \"", paste(names(cls), collapse = "\", \""),
         "\", equation names (", paste(known, collapse = ", "), ")",
         if (length(cns)) {
           paste0(" or a constraint of the scenario (",
                  paste(cns, collapse = ", "), ")")
         } else {
           "; the scenario has no constraints to name"
         }, ".", call. = FALSE)
  }
  eq <- c(unlist(cls[intersect(x, names(cls))], use.names = FALSE),
          intersect(x, known))
  if (any(c("eqSupReserveUp", "eqSupReserveLo") %in% eq)) {
    eq <- c(eq, "eqSupReserveFx")
  }
  c(known[known %in% eq], cns[cns %in% x])
}

# The scenario's own constraints, by name.
#' @noRd
.exclude_constraints <- function(scen) {
  as.character(names(scen@modInp@user_constraints))
}

# The parameters interpolation made for one constraint: its row set, its
# right-hand side, and the numbered membership maps and coefficient tables.
#' @noRd
.exclude_constraint_symbols <- function(scen, name) {
  p <- names(scen@modInp@parameters)
  numbered <- function(prefix) {
    p[startsWith(p, prefix) &
        grepl("^[0-9]+$", substring(p, nchar(prefix) + 1L))]
  }
  c(intersect(paste0(c("mCnsForEach", "pCnsRhs"), name), p),
    numbered(paste0("mCns", name, "_")),
    numbered(paste0("pCnsMult", name, "_")))
}

# The gating mappings of `eqs` swapped for empty copies held in memory.
# Returns the scenario, the mappings as they were, and the rows left out.
#' @noRd
.exclude_apply <- function(scen, eqs) {
  tb <- .exclude_table()
  tb <- tb[tb$equation %in% eqs, , drop = FALSE]
  kept <- list()
  rows <- stats::setNames(integer(nrow(tb)), tb$equation)
  for (k in seq_len(nrow(tb))) {
    m <- tb$map[k]
    p <- scen@modInp@parameters[[m]]
    if (is.null(p)) next
    kept[[m]] <- p
    rows[[k]] <- NROW(get_data_slot(p, optional = TRUE))
    p0 <- p
    p0@data <- utils::head(as.data.frame(p@data), 0L)
    for (f in c("rule", "rule_rows", "rule_members", "path", "param_ref",
                "onDisk", ".pending_chunks")) {
      p0@misc[[f]] <- NULL
    }
    scen@modInp@parameters[[m]] <- mark_inMemory(p0)
  }
  # A constraint leaves with its own parameters: the writers that declare a
  # constraint's symbols only while a constraint remains would otherwise write
  # data for symbols they no longer declare.
  cns <- intersect(eqs, .exclude_constraints(scen))
  kept_cns <- list(order = names(scen@modInp@parameters),
                   constraints = scen@modInp@user_constraints,
                   parameters = list())
  for (nm in cns) {
    sym <- .exclude_constraint_symbols(scen, nm)
    fe <- scen@modInp@parameters[[paste0("mCnsForEach", nm)]]
    rows[[nm]] <- if (is.null(fe)) 1L else NROW(get_data_slot(fe, optional = TRUE))
    kept_cns$parameters[sym] <- scen@modInp@parameters[sym]
    scen@modInp@parameters[sym] <- NULL
    scen@modInp@user_constraints[[nm]] <- NULL
  }
  list(scen = scen, kept = kept, rows = rows,
       kept_constraints = if (length(cns)) kept_cns else NULL)
}

#' @noRd
.exclude_restore <- function(scen, kept, kept_constraints = NULL) {
  for (m in names(kept)) scen@modInp@parameters[[m]] <- kept[[m]]
  if (!is.null(kept_constraints)) {
    p <- scen@modInp@parameters
    p[names(kept_constraints$parameters)] <- kept_constraints$parameters
    ord <- kept_constraints$order
    scen@modInp@parameters <- p[c(intersect(ord, names(p)),
                                  setdiff(names(p), ord))]
    scen@modInp@user_constraints <- kept_constraints$constraints
  }
  scen
}

# What the solution a scenario holds was solved without: from the object, or
# from the record of the run it holds.
#' @noRd
.excluded_of <- function(scen) {
  # the record of the run the object holds says it for that run; an object
  # without one carries what its own solve excluded
  run <- scen@misc$run %||% ""
  ry <- if (nzchar(run) && !is_empty(scen@path)) fp(scen@path, "runs", run, "run.yml") else ""
  if (nzchar(ry) && file.exists(ry)) {
    rec <- tryCatch(yaml::read_yaml(ry), error = function(e) NULL)
    if (!is.null(rec)) return(as.character(unlist(rec$excluded) %||% character()))
  }
  as.character(scen@misc$excluded %||% character())
}

# The excluded limits against the solution: one row per limit, with the value
# reached and by how much the limit is exceeded (0 when it holds).
#' @noRd
.exclude_compare <- function(scen, eqs = .excluded_of(scen)) {
  tb <- .exclude_table()
  tb <- tb[tb$equation %in% eqs, , drop = FALSE]
  out <- list()
  for (k in seq_len(nrow(tb))) {
    dom <- .vs_par(scen, tb$map[k])
    lim <- .vs_par(scen, tb$parameter[k])
    if (is.null(dom) || !nrow(dom) || is.null(lim) || !nrow(lim)) next
    dom <- data.table::as.data.table(dom)
    dom <- dom[, setdiff(names(dom), c("value", "type")), with = FALSE]
    lim <- data.table::as.data.table(lim)
    sides <- if (identical(tb$side[k], "fx")) c("lo", "up") else tb$side[k]
    for (sd in sides) {
      l <- .vs_par_bound(lim, sd)
      by_l <- intersect(names(dom), setdiff(names(l), "value"))
      d <- merge(dom, l, by = by_l)
      if (!nrow(d)) next
      data.table::setnames(d, "value", "limit")
      v <- .vs_var(scen, tb$variable[k])
      if (is.null(v) || !nrow(v)) {
        d[, value := 0]
      } else {
        by_v <- intersect(names(dom), names(v))
        d <- merge(d, v[, c(by_v, "value"), with = FALSE], by = by_v, all.x = TRUE)
        d[is.na(value), value := 0]
      }
      d[, excess := if (identical(sd, "up")) pmax(value - limit, 0) else pmax(limit - value, 0)]
      d[, `:=`(equation = tb$equation[k], side = sd)]
      out[[length(out) + 1L]] <- d[is.finite(limit)]
    }
  }
  for (nm in intersect(eqs, .exclude_constraints(scen))) {
    d <- tryCatch(.exclude_compare_constraint(scen, nm), error = function(e) NULL)
    if (!is.null(d) && nrow(d)) out[[length(out) + 1L]] <- d[is.finite(limit)]
  }
  if (!length(out)) return(NULL)
  data.table::rbindlist(out, fill = TRUE)
}

# A constraint left out of the model against the solution ######################
#
# The compiled equation is read as written and evaluated on the solution, so
# the figure is the one the solver would have been held to: every row of the
# constraint with its left-hand side, its right-hand side and the excess.

# `s` cut at each top-level occurrence of the characters `at`; a piece starts
# with the character that cut it. The sign of a number's exponent does not cut.
#' @noRd
.cns_cut <- function(s, at) {
  ch <- strsplit(s, "", fixed = TRUE)[[1]]
  if (!length(ch)) return(character())
  depth <- cumsum((ch == "(") - (ch == ")"))
  i <- which(depth == 0L & ch %in% at)
  i <- i[!(i > 2L & ch[pmax(i - 1L, 1L)] %in% c("e", "E") &
             grepl("[0-9.]", ch[pmax(i - 2L, 1L)]))]
  from <- c(1L, i)
  to <- c(i - 1L, length(ch))
  ok <- to >= from
  trimws(mapply(function(a, b) paste(ch[a:b], collapse = ""),
                from[ok], to[ok]))
}

# "name(a, b)" or "name" as list(name, args).
#' @noRd
.cns_ref <- function(x) {
  x <- trimws(x)
  if (!grepl("(", x, fixed = TRUE)) return(list(name = x, args = character()))
  if (!endsWith(x, ")")) stop("unreadable reference: ", x)
  at <- regexpr("(", x, fixed = TRUE)
  list(name = trimws(substr(x, 1L, at - 1L)),
       args = trimws(strsplit(substr(x, at + 1L, nchar(x) - 1L), ",",
                              fixed = TRUE)[[1]]))
}

# "c1 and c2", bare or in one pair of brackets, as a list of references.
#' @noRd
.cns_conditions <- function(x) {
  x <- trimws(x)
  if (!nzchar(x)) return(list())
  if (startsWith(x, "(") && endsWith(x, ")")) x <- substr(x, 2L, nchar(x) - 1L)
  lapply(strsplit(x, "[[:space:]]+and[[:space:]]+")[[1]], .cns_ref)
}

# One term of a left-hand side: its sign and literal factor, its variable, the
# coefficient parameters and the conditions on the sum.
#' @noRd
.cns_term <- function(tx) {
  tx <- trimws(tx)
  lit <- 1
  if (startsWith(tx, "+")) {
    tx <- trimws(substring(tx, 2L))
  } else if (startsWith(tx, "-")) {
    lit <- -1
    tx <- trimws(substring(tx, 2L))
  }
  cnd <- list()
  if (startsWith(tx, "sum(")) {
    if (!endsWith(tx, ")")) stop("unreadable sum: ", tx)
    parts <- .cns_cut(substr(tx, 5L, nchar(tx) - 1L), ",")
    if (length(parts) != 2L) stop("unreadable sum: ", tx)
    idx <- parts[1]
    at <- regexpr("$", idx, fixed = TRUE)
    if (at > 0L) cnd <- .cns_conditions(substring(idx, at + 1L))
    tx <- trimws(substring(parts[2], 2L))
  }
  var <- NULL
  par <- list()
  for (f in trimws(strsplit(tx, "*", fixed = TRUE)[[1]])) {
    num <- suppressWarnings(as.numeric(f))
    if (!is.na(num)) {
      lit <- lit * num
    } else if (startsWith(f, "v")) {
      if (!is.null(var)) stop("two variables in one term: ", tx)
      at <- regexpr("$", f, fixed = TRUE)
      if (at > 0L) {
        cnd <- c(cnd, .cns_conditions(substring(f, at + 1L)))
        f <- substr(f, 1L, at - 1L)
      }
      var <- .cns_ref(f)
    } else {
      par[[length(par) + 1L]] <- .cns_ref(f)
    }
  }
  if (is.null(var)) stop("no variable in term: ", tx)
  list(lit = lit, var = var, par = par, cnd = cnd)
}

# A parameter or mapping of the scenario with its index columns named as the
# equation names them.
#' @noRd
.cns_table <- function(scen, ref, value = FALSE) {
  d <- .vs_par(scen, ref$name)
  if (is.null(d)) stop("'", ref$name, "' is not in the scenario")
  d <- data.table::copy(d)
  idx <- setdiff(names(d), c("value", "type"))
  if (length(idx) != length(ref$args) || anyDuplicated(ref$args)) {
    stop("'", ref$name, "' does not match its indices")
  }
  data.table::setnames(d, idx, ref$args)
  d <- d[, c(ref$args, if (value) "value"), with = FALSE]
  if (!value) d <- unique(d)
  d
}

# `x` joined with `y` on the columns they share; every pairing when they share
# none. Key columns of differing type are compared as text.
#' @noRd
.cns_join <- function(x, y, all.x = FALSE) {
  by <- intersect(names(x), setdiff(names(y), "value"))
  if (!length(by)) {
    x <- data.table::copy(x)
    y <- data.table::copy(y)
    x[, .cns_k := 1L]
    y[, .cns_k := 1L]
    out <- merge(x, y, by = ".cns_k", allow.cartesian = TRUE)
    out[, .cns_k := NULL]
    return(out)
  }
  for (j in by) {
    if (!identical(class(x[[j]]), class(y[[j]]))) {
      x <- data.table::copy(x)
      y <- data.table::copy(y)
      data.table::set(x, j = j, value = as.character(x[[j]]))
      data.table::set(y, j = j, value = as.character(y[[j]]))
    }
  }
  merge(x, y, by = by, all.x = all.x, allow.cartesian = TRUE)
}

# The value of one term on the rows `fe` of the constraint: a table keyed by
# the row columns the term depends on, with the term's value in `term`.
#' @noRd
.cns_term_value <- function(scen, tm, fe) {
  fe_cols <- setdiff(names(fe), c(".cns_row", "value"))
  v <- .vs_var(scen, tm$var$name)
  if (is.null(v) || !nrow(v)) return(NULL)
  v <- data.table::copy(v)
  idx <- setdiff(names(v), "value")
  if (length(idx) != length(tm$var$args) || anyDuplicated(tm$var$args)) {
    stop("'", tm$var$name, "' does not match its indices")
  }
  data.table::setnames(v, idx, tm$var$args)
  for (cn in tm$cnd) {
    v <- .cns_join(v, .cns_table(scen, cn))
    if (!nrow(v)) return(NULL)
  }
  for (pr in tm$par) {
    p <- .cns_table(scen, pr, value = TRUE)
    data.table::setnames(p, "value", ".cns_par")
    outer <- setdiff(pr$args, names(v))
    if (length(outer)) {
      if (!all(outer %in% fe_cols)) stop("'", pr$name, "' has an unbound index")
      v <- .cns_join(v, unique(fe[, outer, with = FALSE]))
    }
    v <- .cns_join(v, p, all.x = TRUE)
    dv <- .vs_defval(scen, pr$name)
    v[is.na(.cns_par), .cns_par := if (is.na(dv)) 0 else dv]
    v[, value := value * .cns_par]
    v[, .cns_par := NULL]
  }
  keep <- intersect(names(v), fe_cols)
  v[, list(term = tm$lit * sum(value)), by = keep]
}

# One row per row of the constraint `name`: its index, the right-hand side
# (`limit`), the left-hand side the solution gives (`value`) and the `excess`.
#' @noRd
.exclude_compare_constraint <- function(scen, name) {
  ir <- scen@modInp@user_constraints[[name]]
  if (is.null(ir) || !nzchar(ir$equation %||% "")) return(NULL)
  st <- .split_gams_statement(ir$equation)
  op <- regmatches(st$body, regexpr("=[lge]=", st$body))
  if (length(op) != 1L) stop("no relation in the constraint")
  at <- regexpr(op, st$body, fixed = TRUE)
  lhs <- trimws(substr(st$body, 1L, at - 1L))
  rhs <- trimws(substring(st$body, at + 3L))
  hd <- regexpr("$", st$header, fixed = TRUE)
  fe <- if (hd > 0L) {
    .cns_table(scen, .cns_ref(substring(st$header, hd + 1L)))
  } else {
    data.table::data.table(.cns_row = 1L)
  }
  if (!nrow(fe)) return(NULL)
  fe[, value := 0]
  for (tx in .cns_cut(lhs, c("+", "-"))) {
    tv <- .cns_term_value(scen, .cns_term(tx), fe)
    if (is.null(tv) || !nrow(tv)) next
    if (length(setdiff(names(tv), "term"))) {
      fe <- .cns_join(fe, tv, all.x = TRUE)
    } else {
      fe[, term := tv$term[1]]
    }
    fe[!is.na(term), value := value + term]
    fe[, term := NULL]
  }
  num <- suppressWarnings(as.numeric(rhs))
  if (!is.na(num)) {
    fe[, limit := num]
  } else {
    pr <- .cns_ref(rhs)
    p <- .cns_table(scen, pr, value = TRUE)
    data.table::setnames(p, "value", "limit")
    fe <- .cns_join(fe, p, all.x = TRUE)
    dv <- .vs_defval(scen, pr$name)
    fe[is.na(limit), limit := dv]
  }
  fe[, excess := switch(op,
                        "=l=" = pmax(value - limit, 0),
                        "=g=" = pmax(limit - value, 0),
                        abs(value - limit))]
  fe[, `:=`(equation = name,
            side = c("=l=" = "up", "=g=" = "lo", "=e=" = "fx")[[op]])]
  if (".cns_row" %in% names(fe)) fe[, .cns_row := NULL]
  fe[]
}

utils::globalVariables(c(".cns_k", ".cns_par", ".cns_row", "term"))

# verify_solution(): the limits left out of the model, reported, never failed.
#' @noRd
.vs_check_excluded <- function(ctx) {
  eqs <- .excluded_of(ctx$scen)
  if (!length(eqs)) return(.vs_skip("no limit was excluded from this run"))
  cmp <- .exclude_compare(ctx$scen, eqs)
  if (is.null(cmp)) return(.vs_skip("the excluded limits declare no finite value"))
  tol <- ctx$tol_abs + ctx$tol_rel * pmax(abs(cmp$limit), abs(cmp$value))
  over <- cmp[cmp$excess > tol]
  list(status = "ok", n = nrow(cmp), violations = NULL,
       report = if (nrow(over)) as.data.frame(over) else NULL,
       stats = .vs_stats(cmp$excess, cmp$value, cmp$limit))
}

# One line for the printed scenario and the solve: what was excluded and how
# many of the limits the solution exceeds.
#' @noRd
.exclude_line <- function(scen) {
  eqs <- .excluded_of(scen)
  if (!length(eqs)) return(NULL)
  cmp <- tryCatch(.exclude_compare(scen, eqs), error = function(e) NULL)
  if (is.null(cmp) || is.null(scen@modOut) || !identical(scen@modOut@stage, "solved")) {
    return(paste(eqs, collapse = ", "))
  }
  tol <- 1e-6 * pmax(1, abs(cmp$limit))
  n <- cmp[, list(limits = .N, exceeded = sum(excess > tol[.I])), by = "equation"]
  rest <- setdiff(eqs, n$equation)
  cns <- rest %in% .exclude_constraints(scen)
  paste(c(sprintf("%s (%d limit%s, %d exceeded)", n$equation, n$limits,
                  ifelse(n$limits == 1L, "", "s"), n$exceeded),
          if (any(!cns)) paste0(rest[!cns], " (no limits declared)"),
          if (any(cns)) paste0(rest[cns], " (not evaluated)")),
        collapse = "; ")
}
