#' @include zzz.R utils.R
#
# `options::as_roxygen_docs()` hardcodes `@name options` / `@rdname options`,
# which would give energyRt a help topic aliased `options` -- colliding with
# `?options` from base R. Rewrite those two tags to `energyRt-options`; the rest
# of the generated page (one entry per registered option, with its default,
# `energyRt.` option name and `ENERGYRT_` environment variable) is used as-is.
#' @eval sub("^@(name|rdname) options$", "@\\1 energyRt-options", options::as_roxygen_docs())
NULL

# Naming scheme ###############################################################
# Set once here, BEFORE any `define_option()` call, rather than repeating
# `option_name=` / `envvar_name=` on every declaration. `option_spec()` resolves
# both names at definition time from these functions, so ordering matters --
# `options.R` is loaded early in `Collate:` and nothing before it declares an
# option.
#
#   R option  ->  energyRt.<name>      e.g. options(energyRt.gams_path = "C:/GAMS/48")
#   env var   ->  ENERGYRT_<NAME>      e.g. ENERGYRT_GAMS_PATH
#
# The prefix is the package's own name, which is what R packages conventionally
# use (`dplyr.summarise.inform`, `ggplot2.discrete.colour`, `readr.*`); it is
# also what someone searching `options()` for this package will look for. The
# env-var prefix is spelled out for the same reason, environment variables
# being global to the OS.
options::set_option_name_fn(function(package, option)
  paste0("energyRt.", option))

options::set_envvar_name_fn(function(package, option) {
  paste0("ENERGYRT_", toupper(gsub("[^A-Za-z0-9]", "_", option)))
})

# Toolchain paths #############################################################
# Locations of the external programs the solver backends shell out to. All
# default to `NULL`, meaning "not configured" -- each backend then falls back to
# its own discovery (see `.find_glpsol()`) or to the session
# `PATH`. Set them with `set_solver_path()` or the per-backend wrappers.

options::define_option(
  "gams_path",
  desc = paste(
    "Path to the GAMS installation directory. Prefixed to the `gams` command",
    "when solving with a GAMS backend. If unset, `gams` is resolved on the",
    "session PATH."
  ),
  default = NULL
)

# Deprecated and read by nothing: `gamstransfer` does GDX i/o in-process, so
# there is no library to locate. Kept so an existing config file carrying
# `gdxlib_path:` still loads, and removed before 1.0.
options::define_option(
  "gdxlib_path",
  desc = paste(
    "Deprecated and not read. GDX input/output goes through the",
    "`gamstransfer` package, in-process, so no library path is needed."
  ),
  default = NULL
)

options::define_option(
  "python_path",
  desc = paste(
    "Path to the Python installation or environment used by the Pyomo backend.",
    "Prefixed to the `python` command. If unset, `python` is resolved on the",
    "session PATH."
  ),
  default = NULL
)

options::define_option(
  "julia_path",
  desc = paste(
    "Path to the Julia installation used by the JuMP backend. Prefixed to the",
    "`julia` command. If unset, `julia` is resolved on the session PATH."
  ),
  default = NULL
)

options::define_option(
  "glpk_path",
  desc = paste(
    "Path to a standalone GLPK installation containing the `glpsol`",
    "executable. If unset, the glpsol R package's bundled binary is used when",
    "installed, otherwise `glpsol` is auto-detected on the session PATH --",
    "which on Windows finds the copy bundled with Rtools."
  ),
  default = NULL
)

# NEOS ########################################################################
# `neos_email` is the one option that keeps an explicit `envvar_name`: NEOS
# requires an email for job submission, `set_neos_email()` exports it with
# `Sys.setenv()`, and the Pyomo NEOS shim reads `NEOS_EMAIL` from inside the
# python subprocess (see `data-raw/solver_options.R`). Renaming it to
# `ENERGYRT_NEOS_EMAIL` would break that hand-off.
options::define_option(
  "neos_email",
  desc = paste(
    "Email address for NEOS Server job submission (required by NEOS). Read",
    "from the `NEOS_EMAIL` environment variable if the option is unset."
  ),
  default = NULL,
  envvar_name = "NEOS_EMAIL"
)

options::define_option(
  "neos_endpoint",
  desc = "XML-RPC endpoint of the NEOS Server.",
  default = "https://neos-server.org:3333"
)

# Cloud credentials are NOT options here. The `mmcloud` package owns them: it
# is what talks to the services, so defining them again would give two sources
# of truth for one token.

# Defaults ####################################################################

options::define_option(
  "solver",
  desc = paste(
    "Default solver specification, used when a scenario carries none. A named",
    "list, normally one of the `solver_options` presets."
  ),
  default = list(
    name = "glpk",
    lang = "GLPK"
  )
)

options::define_option(
  "scenarios_path",
  desc = paste(
    "Root directory for scenario folders. Scenario paths and solver working",
    "directories are built underneath it."
  ),
  default = "scenarios/"
)

options::define_option(
  "registry_file",
  desc = paste(
    "Path to the project registry CSV indexing saved models, scenarios and",
    "runs. Kept at the project root, a sibling of the scenarios/ and models/",
    "stores, so one registry spans both."
  ),
  default = "energyRt_registry.csv"
)

options::define_option(
  "models_path",
  desc = paste(
    "Root directory for the model store, a sibling of the scenarios/ store.",
    "save_model() writes one folder per model name underneath it, updated in",
    "place; the content hash lives in the entry's model.yml. Scenarios saved",
    "with the default embed_model = NULL store their model here and",
    "reference it."
  ),
  default = "models/"
)

options::define_option(
  "repositories_path",
  desc = paste(
    "Root directory for the repository store. save_repository() writes",
    "one folder per repository name underneath it, updated in place; the",
    "content hash lives in the entry's repository.yml."
  ),
  default = "repositories/"
)

options::define_option(
  "datasets_path",
  desc = paste(
    "Root directory for the dataset store. save_dataset() writes one",
    "folder per dataset name underneath it, updated in place; the content",
    "hash lives in the entry's dataset.yml."
  ),
  default = "datasets/"
)

options::define_option(
  "log_file",
  desc = paste(
    "Optional operation-log CSV. Empty (default) = logging off; a path",
    "makes interpolate_model()/solve_scenario()/solve_recursive() append one",
    "line per operation. Read it back with read_log()."
  ),
  default = ""
)

options::define_option(
  "profile_dir",
  desc = paste(
    "Directory for the interpolation profile log (interp_runs.csv,",
    "interp_stages.csv, interp_maps.csv, interp_params.csv -- per-run",
    "timing and memory tables, appended after every interpolation).",
    "Empty (default) = fall back to the operation log's directory, then",
    "to <project>/logs/ when a project registry exists; no sink = no",
    "files written."
  ),
  default = ""
)

options::define_option(
  "reports_path",
  desc = paste(
    "Default directory for rendered reports of IN-MEMORY objects (treated as",
    "temporary output). Reports of saved objects land inside the owning",
    "folder (<scenario>/reports/, <model store entry>/reports/) instead."
  ),
  default = "reports/"
)

options::define_option(
  "levcost_cache_path",
  desc = paste(
    "Default directory for cached levcost results of IN-MEMORY objects",
    "(treated as temporary). Results for saved objects are cached inside the",
    "owning folder (<owner>/levcost/) instead."
  ),
  default = "levcosts/"
)

options::define_option(
  "path_builders",
  desc = paste(
    "Named list of user functions overriding the built-in folder-name",
    "derivations (session-local; set with set_path_builder()). Hookable",
    "kinds: scenario_dir, store_entry, run_label, slug — see",
    "?path_builders for the contracts."
  ),
  default = list()
)

# Save and exchange formats ###################################################
# Two distinct roles, two distinct options. SAVE is the codec of the on-disk
# tables that outlive the session (scenario parameter/variable stores, the
# model/repository/dataset stores). EXCHANGE is the codec of the files handed to
# the JuMP / Pyomo solvers in a run folder, written once and read once.
# They pull in opposite directions -- saving trades CPU for lasting size,
# exchange wants the write and the read cheap -- so their compression defaults
# differ.

options::define_option(
  "save_format",
  desc = paste(
    "Format of the saved tables: 'arrow' (IPC), 'parquet', or 'csv';",
    "'feather' and 'ipc' mean arrow. Both support lazy filtered",
    "reads. Size depends far more on DICTIONARY ENCODING than on the",
    "container: parquet dictionary-encodes repeated strings itself, arrow",
    "only if the caller passes factors. Measured on a 543k-row table with",
    "zstd-15: plain arrow 11.8 MB, parquet 1.10 MB either way, arrow with",
    "factor columns 1.03 MB and 4.5x faster to read."
  ),
  default = "arrow"
)

options::define_option(
  "save_dictionary",
  desc = paste(
    "Dictionary-encode a stored table's SET columns (write them as factors,",
    "so Arrow stores integer codes plus one copy of each label). Only columns",
    "named by a declared set are encoded, with the set itself as the levels,",
    "so the codes mean the same thing in every table; a numeric set such as",
    "`year` is left as it is. Conversion happens at the file boundary only --",
    "`obj2mem()` converts back -- so no in-memory object holds factors and the",
    "content hashes are unaffected. Measured on full-hourly TOPIA (9 tables,",
    "22.8M rows): 21.5 MB against 200.5 MB, read 0.37 s against 2.79 s, and a",
    "merge of two 3.68M-row mappings 0.45 s against 0.69 s."
  ),
  default = TRUE
)

options::define_option(
  "save_compression",
  desc = "Compression codec of saved tables: 'zstd', 'lz4', or 'uncompressed'.",
  default = "zstd"
)

options::define_option(
  "save_compression_level",
  desc = "Compression level of saved tables (codec-dependent; ZSTD supports 1-22).",
  default = 15L
)

options::define_option(
  "exchange_format",
  desc = paste(
    "Data-exchange format for the JuMP/Pyomo solvers: 'arrow' (IPC),",
    "'parquet', or 'csv'; 'feather' and 'ipc' mean arrow. Julia's Arrow.jl",
    "reads IPC only. A solver's `export_format`/`import_format` overrides",
    "this per solve."
  ),
  default = "arrow"
)

options::define_option(
  "exchange_compression",
  desc = paste(
    "Exchange compression codec: 'zstd', 'lz4', or 'uncompressed'. Exchange",
    "files are written and read within the same solve, so the default trades",
    "size for speed."
  ),
  default = "lz4"
)

options::define_option(
  "exchange_compression_level",
  desc = paste(
    "Exchange compression level (codec-dependent; ZSTD supports 1-22).",
    "Ignored for lz4."
  ),
  default = 15L
)

# Interpolation ###############################################################

options::define_option(
  "fx_equ",
  desc = paste(
    "Write an `fx` bound as one equality row rather than a matched pair of",
    "`lo`/`up` rows."
  ),
  default = TRUE
)

options::define_option(
  "parent_levels",
  desc = paste(
    "Keep parameters at a parent geoframe or timeframe alongside the finest",
    "level, so a coarse declaration stays readable after interpolation."
  ),
  default = FALSE
)

options::define_option(
  "bridge_storage_gaps",
  desc = paste(
    "May a storage level be carried across a gap a sampled calendar leaves in",
    "the year? `FALSE` (default) closes each contiguous block of kept",
    "timeslices onto itself, so nothing crosses a gap; `TRUE` chains the",
    "blocks as if they were adjacent. A full calendar has no gaps and is",
    "unaffected either way."
  ),
  default = FALSE
)

options::define_option(
  "on_missing_input",
  desc = paste(
    "What interpolation does when a process names an input commodity the",
    "model does not declare: \"stop\", \"warn\" or \"ignore\"."
  ),
  default = "stop"
)

options::define_option(
  "threads",
  desc = paste(
    "Threads for the data.table operations interpolation runs. `0` means",
    "data.table's own default, which is half the physical cores."
  ),
  default = 0L
)

options::define_option(
  "process_column",
  desc = paste(
    "The default of `getData(process = )`: TRUE names the column of a process",
    "`process` whatever its class, FALSE keeps `tech`, `stg`, `trade`, `sup`,",
    "`dem`, `imp` and `expp`. For scripts written for the latter."
  ),
  default = TRUE
)

options::define_option(
  "map_rules",
  desc = paste(
    "Build mapping parameters from the declared rules rather than the",
    "hand-written builders."
  ),
  default = TRUE
)

options::define_option(
  "map_rules_verify",
  desc = paste(
    "Diagnostic: build each mapping BOTH ways and compare, which is slow and",
    "is for checking a rule change rather than for normal use."
  ),
  default = FALSE
)

options::define_option(
  "base_maps",
  desc = paste(
    "Diagnostic: keep the mapping tables a base interpolation produced, so a",
    "derived scenario's maps can be compared against them."
  ),
  default = FALSE
)

options::define_option(
  "base_maps_verify",
  desc = "Diagnostic: compare a derived scenario's maps against the base's.",
  default = FALSE
)

options::define_option(
  "model_checks_stop",
  desc = paste(
    "Treat a model consistency check as an error instead of a warning.",
    "A declaration that cannot bind is a reason to warn, not a reason to",
    "refuse to build, so this is off by default."
  ),
  default = FALSE
)

options::define_option(
  "mm_keep_wildcards",
  desc = paste(
    "Keep wildcard (all-NA) key rows when importing a scenario into the",
    "matrix backend, instead of expanding them to their members."
  ),
  default = FALSE
)

# Stores ######################################################################

options::define_option(
  "save_mode",
  desc = paste(
    "How a saved scenario carries its model: \"ref\" references the model in",
    "its own store, \"embed\" writes a copy inside the scenario."
  ),
  default = "ref"
)

options::define_option(
  "ondisk",
  desc = paste(
    "Where a new scenario keeps its tables: `TRUE` on disk, `FALSE` in",
    "memory, \"auto\" by the size of the model. Set for a project by",
    "`create_project()` / `open_project()`."
  ),
  default = "auto"
)

options::define_option(
  "ondisk_ram",
  desc = paste(
    "The memory a scenario may take before `ondisk = \"auto\"` puts it on",
    "disk: a share of the RAM available when it is interpolated (a number up",
    "to 1), or gigabytes (a number above 1)."
  ),
  default = 0.25
)

# `ondisk` as given by a caller: TRUE, FALSE or "auto"; NULL passes through as
# "no opinion".
#' @noRd
.as_ondisk <- function(x) {
  if (is.null(x)) return(NULL)
  if (identical(x, "auto") || isTRUE(x) || isFALSE(x)) return(x)
  stop("`ondisk` is TRUE, FALSE or \"auto\".", call. = FALSE)
}

options::define_option(
  "full_paths",
  desc = paste(
    "Show paths in full in printed output and in reports? `FALSE` (default)",
    "names the project and gives paths relative to it, to the session's",
    "temporary folder or to the user's home, and leaves the machine, the user",
    "and the command line out of reports, so that both can be shared."
  ),
  default = FALSE
)

options::define_option(
  "print_format",
  desc = paste(
    "How commodities, processes, constraints and other declared objects are",
    "printed: \"table\", the tables that carry data; \"tree\", the slots and",
    "columns as a tree; \"summary\", one entry per slot. The `format` argument",
    "of `print()` overrides it for that call."
  ),
  default = "table"
)

options::define_option(
  "ondisk_min_rows",
  desc = paste(
    "Smallest table written to its own file; a shorter one stays in",
    "scen.RData."
  ),
  default = 1e5
)

options::define_option(
  "param_ref_min_rows",
  desc = paste(
    "Smallest parameter table that is referenced from a base scenario rather",
    "than copied into a derived one."
  ),
  default = 1e6
)

options::define_option(
  "scen_file_mb_limit",
  desc = paste(
    "Size at which the saved scenario file (`scen.RData`) is reported as",
    "carrying tables that belong in the stores. Megabytes."
  ),
  default = 256
)

options::define_option(
  "lazy_hash",
  desc = paste(
    "Hash a stored object only when its size or timestamp changed. `FALSE`",
    "hashes on every save."
  ),
  default = TRUE
)

options::define_option(
  "mem_gc_full",
  desc = paste(
    "Run a full garbage collection before each memory reading in the",
    "operation log. Accurate and slow; the default reads the quick probe."
  ),
  default = FALSE
)

# Project root ################################################################
# Where a RELATIVE store path is rooted. Without it the stores would resolve
# against the working directory. The default is a per-session `tempdir()`
# directory; `open_project()` points it at a real one.
options::define_option(
  "project_root",
  desc = paste(
    "Directory a relative store path is rooted at. Defaults to a per-session",
    "directory under `tempdir()`, so nothing is written outside the session",
    "unless `open_project()` or a `set_*_path()` call says where."
  ),
  default = quote(file.path(tempdir(), "energyRt"))
)

#' Set or get the project root directory
#'
#' @param path character, directory a relative store path is rooted at.
#'
#' @return `get_project_root()` the path; `set_project_root()` the previous
#'   value, invisibly.
#'
#' @family options
#' @rdname project_root
#' @export
#' @examples
#' basename(get_project_root())
get_project_root <- function() {
  # Evaluated here, not at load: baking `tempdir()` into the declaration would
  # freeze the installing session's temp directory.
  p <- options::opt("project_root")
  if (is.language(p)) p <- eval(p)
  .fix_path(p)
}

#' @family options
#' @rdname project_root
#' @export
set_project_root <- function(path) {
  options::opt_set("project_root", path)
}

# A store path as the filesystem sees it: an absolute setting is taken as
# given, a relative one is rooted at the project.
#' @noRd
.store_path <- function(p) {
  if (!length(p) || !nzchar(p[1])) return(p)
  if (grepl("^([A-Za-z]:|[/\\]|~)", p[1])) return(p)
  fp(get_project_root(), p)
}

# Reporting ###################################################################

options::define_option(
  "verbose",
  desc = paste(
    "Verbosity level, logical or integer: `0`/`FALSE` silent, `1`/`TRUE`",
    "reports each ACTION once -- what was written, loaded or solved, and",
    "where -- and `2` and above add per-object and per-parameter detail.",
    "Test with `isVerbose(level)`. This option is the single control: a",
    "function's own `verbose` argument defaults to it, and passing one",
    "overrides it for that call."
  ),
  default = 1
)

options::define_option(
  "debug",
  desc = paste(
    "Debug level, in the same 0/1/2 form as `verbose`. Enables internal",
    "consistency warnings that are silent in normal use. Test with",
    "`isDebug(level)`."
  ),
  default = 0
)

options::define_option(
  "progress_bar",
  desc = paste(
    "Whether long-running operations display a progress bar. Set through",
    "`show_progress_bar()` / `set_progress_bar()`."
  ),
  default = TRUE
)

# Generic accessors ###########################################################

#' Get or set an energyRt option
#'
#' @description
#' Generic accessors for any option in the energyRt registry. See
#' `?energyRt-options` for the full list, or [en_config_show()] to print every
#' option together with the source its current value came from.
#'
#' Each option can be set three ways, in decreasing priority: the R option
#' (`options(energyRt.<name> = )`), the environment variable
#' (`ENERGYRT_<NAME>`), or the configuration file (see [en_config_write()]).
#'
#' @param name character, the option name *without* the `energyRt.` prefix,
#'   e.g. `"gams_path"`.
#' @param value the new value.
#' @param default value returned if the option is not defined.
#'
#' @return `get_option()` the option value; `set_option()` the previous value,
#'   invisibly.
#'
#' @family options
#' @rdname en_option
#' @export
#' @examples
#' get_option("save_format")
set_option <- function(name, value) {
  options::opt_set(name, value, env = "energyRt")
}

#' @family options
#' @rdname en_option
#' @export
get_option <- function(name, default = NULL) {
  options::opt(name, default = default, env = "energyRt")
}

# Toolchain path accessors ####################################################

# option name for each backend, keyed by the short backend name used in the
# public `set_solver_path()` / `get_solver_path()` API.
.solver_path_options <- c(
  gams   = "gams_path",
  gdxlib = "gdxlib_path",
  glpk   = "glpk_path",
  python = "python_path",
  julia  = "julia_path"
)

# Environment variables these options used before the `ENERGYRT_` prefix was
# introduced. Honoured as a deprecated fallback so existing setups keep working;
# drop after one release.
.solver_path_legacy_envvars <- c(
  gams   = "GAMS_PATH",
  gdxlib = "GDXLIB_PATH",
  glpk   = "glpk_path",
  python = "PYTHON_PATH",
  julia  = "JULIA_PATH"
)

# Shared body of every path setter: reject a non-existent directory at the point
# of the mistake rather than at solve time, and guarantee a trailing "/" so the
# value can be pasted straight onto an executable name.
.normalize_solver_path <- function(path) {
  if (is.null(path) || !nzchar(path)) {
    return(path)
  }
  if (!dir.exists(path)) {
    stop(paste0('The path "', path, '" does not exist.'), call. = FALSE)
  }
  if (!grepl("/$", path)) {
    path <- paste0(path, "/")
  }
  path
}

#' Set or get the path to a solver toolchain
#'
#' @description
#' `set_solver_path()` and `get_solver_path()` are the generic form of the
#' per-backend accessors ([set_gams_path()], [set_julia_path()], ...), which are
#' thin wrappers around them.
#'
#' Setting a path is optional. When it is unset, each backend falls back to its
#' own discovery: `glpk` uses the binary bundled by the glpsol R package when
#' that is installed, then searches the session `PATH` and well-known install
#' locations (on Windows `glpsol` is found in Rtools, which bundles GLPK),
#' while `gams`, `python` and `julia` simply invoke the bare command and
#' let the OS resolve it on `PATH`. Set a path only to override that, for
#' instance to pick between several installed GAMS versions.
#'
#' @param backend character, one of `"gams"`, `"glpk"`, `"python"` or
#'   `"julia"`. `"gdxlib"` is accepted and deprecated: nothing reads it.
#' @param path character, path to the directory containing the executable or
#'   library, or `NULL` to clear it. The directory must exist.
#'
#' @return `get_solver_path()` the configured path with a trailing `/`, or
#'   `NULL` if unset; `set_solver_path()` the path, invisibly.
#'
#' @family options
#' @family solver
#' @rdname solver_path
#' @export
#' @examples
#' \dontrun{
#' set_solver_path("gams", "C:/GAMS/win64/48.1")
#' get_solver_path("gams")
#' }
set_solver_path <- function(backend, path = NULL) {
  backend <- match.arg(backend, names(.solver_path_options))
  options::opt_set(.solver_path_options[[backend]],
                   .normalize_solver_path(path))
  invisible(path)
}

#' @family options
#' @family solver
#' @rdname solver_path
#' @export
get_solver_path <- function(backend) {
  backend <- match.arg(backend, names(.solver_path_options))
  name <- .solver_path_options[[backend]]
  res <- tryCatch(options::opt(name), error = function(e) NULL)

  # The un-prefixed environment variables (`GLPK_PATH` and friends) were read
  # until v0.90 and are not any more: only `ENERGYRT_*` is consulted. Dropping
  # them is silent by design -- those names belong to other tools as often as
  # to us, so erroring on one a user set for another program would be hostile.
  # `en_check_dependencies()` reports what energyRt can actually find.

  if (is.null(res) || !nzchar(res)) NULL else res
}

# Reporting accessors #########################################################

# Coerce whatever the user put in `energyRt.verbose` / `energyRt.debug` into a level.
.as_report_level <- function(x) {
  if (is.null(x) || length(x) != 1L || is.na(x)) {
    return(0)
  }
  if (is.logical(x)) {
    return(as.numeric(x))
  }
  suppressWarnings(res <- as.numeric(x))
  if (is.na(res)) 0 else res
}

#' Verbosity and debug level
#'
#' @description
#' Test the current reporting level. `isVerbose()` gates user-facing progress
#' messages, `isDebug()` gates internal consistency warnings that are silent in
#' normal use. Set the levels with `options(energyRt.verbose = )` /
#' `options(energyRt.debug = )`, or `set_option("verbose", )`.
#'
#' Both accept a level (`0`, `1`, `2`, ...) or a logical, which is read as
#' `1`/`0`.
#'
#' @details
#' The pipeline verbs — `interpolate_model()`, `write_model()`,
#' `solve_scenario()`, `read_solution()`, `save_scenario()` — take the same
#' level as their `verbose` argument, and a call's level wins while it runs:
#'
#' * `0` (or `FALSE`) silent;
#' * `1` (or `TRUE`) one banner with the settings of the step, the stage in
#'   progress on a line that is rewritten in place, each backend's own summary,
#'   the solver's verdict and objective;
#' * `2` a line per stage with its time, and per-object and per-parameter
#'   detail: the backend scripts' own
#'   narration (one line per parameter in Julia, per equation in Pyomo), the
#'   matrix build block by block, the import's per-symbol accounting.
#'
#' A bare `TRUE` never lowers a level already set, so `solve_model(verbose = 2)`
#' stays at 2 through the steps it drives.
#'
#' @param level numeric, the level to test against.
#'
#' @return `TRUE` if the configured level is at or above `level`.
#'
#' @family options
#' @rdname isVerbose
#' @export
#' @examples
#' isVerbose()
#' isDebug(2)
isVerbose <- function(level = 1) {
  # `options(energyRt.verbose)` was honoured until v0.90; `energyRt.verbose` is the
  # only name now. Silent for the same reason as the solver path variables: an
  # option set in a user's profile should not start raising errors.
  .as_report_level(options::opt("verbose", env = "energyRt")) >= level
}

#' @family options
#' @rdname isVerbose
#' @export
isDebug <- function(level = 1) {
  .as_report_level(options::opt("debug", env = "energyRt")) >= level
}

# Default solver ##############################################################

#' Default solver
#'
#' @description
#' Get or set the solver specification used when a scenario does not carry one
#' of its own. Normally one of the `solver_options` presets.
#'
#' @param solver a named list describing the solver, e.g. `solver_options$glpk`.
#'
#' @return `get_default_solver()` the solver list; `set_default_solver()` the
#'   previous value, invisibly.
#'
#' @family options
#' @family solver
#' @rdname default_solver
#' @export
#' @examples
#' get_default_solver()
get_default_solver <- function() {
  options::opt("solver")
}

#' @family options
#' @family solver
#' @rdname default_solver
#' @export
set_default_solver <- function(solver) {
  options::opt_set("solver", solver)
}

# Scenarios directory #########################################################

#' Set or get the directory with scenarios
#'
#' @param path character, path to the directory holding scenario folders.
#'
#' @return `get_scenarios_path()` the path; `set_scenarios_path()` the previous
#'   value, invisibly.
#'
#' @family options
#' @rdname scenarios_path
#' @export
#' @examples
#' basename(get_scenarios_path())
set_scenarios_path <- function(path = NULL) {
  options::opt_set("scenarios_path", path)
}

#' @family options
#' @rdname scenarios_path
#' @export
get_scenarios_path <- function() {
  .store_path(options::opt("scenarios_path"))
}

# Registry ####################################################################

#' Registry file and model store locations
#'
#' @description
#' `get_registry_file()` / `set_registry_file()` locate the project registry
#' CSV (see [load_registry()]). `get_models_path()` / `set_models_path()`
#' locate the model store root used by `save_model()`. Both default to the
#' project root / `models/`, siblings of [get_scenarios_path()].
#'
#' @param path character, new location.
#'
#' @return getters return the path; setters return the previous value,
#'   invisibly.
#'
#' @family options
#' @rdname registry_file
#' @export
#' @examples
#' basename(get_registry_file())
#' basename(get_models_path())
set_registry_file <- function(path = NULL) {
  options::opt_set("registry_file", path)
}

#' @family options
#' @rdname registry_file
#' @export
get_registry_file <- function() {
  .store_path(options::opt("registry_file"))
}

#' @family options
#' @rdname registry_file
#' @export
set_models_path <- function(path = NULL) {
  options::opt_set("models_path", path)
}

#' @family options
#' @rdname registry_file
#' @export
get_models_path <- function() {
  .store_path(options::opt("models_path"))
}

#' @family options
#' @rdname registry_file
#' @export
set_repositories_path <- function(path = NULL) {
  options::opt_set("repositories_path", path)
}

#' @family options
#' @rdname registry_file
#' @export
get_repositories_path <- function() {
  .store_path(options::opt("repositories_path"))
}

#' @family options
#' @rdname registry_file
#' @export
set_datasets_path <- function(path = NULL) {
  options::opt_set("datasets_path", path)
}

#' @family options
#' @rdname registry_file
#' @export
get_datasets_path <- function() {
  .store_path(options::opt("datasets_path"))
}


# Derived-artifact locations ##################################################

#' Report and levcost output locations
#'
#' @description
#' Derived artifacts live with the object they describe when that object is
#' saved: a scenario's reports render into `<scenario>/reports/` and its
#' levcost results cache into `<scenario>/levcost/`; models and repositories
#' use their store entries the same way. For IN-MEMORY objects the output is
#' considered temporary and lands in these project-level folders instead:
#' `get_reports_path()` (default `reports/`) and `get_levcost_cache_path()`
#' (default `levcosts/`).
#'
#' @param path character, new location.
#' @return getters return the path; setters return the previous value,
#'   invisibly.
#'
#' @family options
#' @rdname reports_path
#' @export
#' @examples
#' basename(get_reports_path())
#' basename(get_levcost_cache_path())
set_reports_path <- function(path = NULL) {
  options::opt_set("reports_path", path)
}

#' @family options
#' @rdname reports_path
#' @export
get_reports_path <- function() {
  .store_path(options::opt("reports_path"))
}

#' @family options
#' @rdname reports_path
#' @export
set_levcost_cache_path <- function(path = NULL) {
  options::opt_set("levcost_cache_path", path)
}

#' @family options
#' @rdname reports_path
#' @export
get_levcost_cache_path <- function() {
  .store_path(options::opt("levcost_cache_path"))
}

# Path builders ###############################################################

#' Override how folder names are derived
#'
#' @description
#' The storage layer derives every folder name through a small set of
#' seams, each of which a user function can replace for the session:
#'
#' | kind | signature | names |
#' |---|---|---|
#' | `scenario_dir` | `function(name, model, calendar, horizon)` | the scenario folder basename under [get_scenarios_path()] |
#' | `store_entry` | `function(type, name)` — type `"model"`, `"repository"` or `"dataset"` | a store entry's basename under its root |
#' | `run_label` | `function(solver)` — the solver spec list | the default solve label when `run =` is not given |
#' | `slug` | `function(parts)` — character vector | the sanitize-and-join primitive used everywhere else |
#'
#' A hook must return a single non-empty, filesystem-safe string (no path
#' separators; letters, digits, `.`/`_`/`-`); an invalid return is an
#' ERROR naming the contract — never a silent fallback. Custom scenario
#' and store folder names are fully safe: resolution goes through the
#' registry and the folder manifests, never through parsing names. The
#' run TREE (`runs/<solve>` vs `runs/<variant>/<solve>`) is structural and
#' not hookable. A custom `slug` should keep dashes out of the individual
#' parts, or folder labels become ambiguous (harmless — nothing parses
#' them — but stated). Hooks are session-local options, not stored in
#' projects.
#'
#' The default scenario folder is `<name>-<model>-<calendar>-<horizon>`. On a
#' horizon that marks a base year the last part says which segment is solved:
#' `BY<year>` in place of the horizon name for the base year, and the horizon
#' name followed by `plan` for the projection. A `scenario_dir` function
#' receives that part as `horizon`: a character vector of length two for a
#' projection, of length one otherwise.
#'
#' @param scenario_dir,store_entry,run_label,slug a function per the table
#'   (merged into the active set), or `FALSE` to remove that hook; `NULL`
#'   (default) leaves it unchanged.
#' @param kind character, one hook name to fetch (or `NULL` for the whole
#'   list).
#' @return `set_path_builder()` the previous list, invisibly;
#'   `get_path_builder()` the requested function (or `NULL`) / the list.
#'
#' @examples
#' \dontrun{
#' set_path_builder(scenario_dir = function(name, model, calendar, horizon)
#'   paste(name, calendar, sep = "."))
#' set_path_builder(scenario_dir = FALSE)   # back to the default
#' }
#' @family options
#' @rdname path_builders
#' @export
set_path_builder <- function(scenario_dir = NULL, store_entry = NULL,
                             run_label = NULL, slug = NULL) {
  hooks <- list(scenario_dir = scenario_dir, store_entry = store_entry,
                run_label = run_label, slug = slug)
  cur <- options::opt("path_builders") %||% list()
  old <- cur
  for (k in names(hooks)) {
    v <- hooks[[k]]
    if (is.null(v)) next
    if (isFALSE(v)) {
      cur[[k]] <- NULL
    } else if (is.function(v)) {
      cur[[k]] <- v
    } else {
      stop("`", k, "` must be a function (or FALSE to remove the hook).")
    }
  }
  options::opt_set("path_builders", cur)
  invisible(old)
}

#' @rdname path_builders
#' @export
get_path_builder <- function(kind = NULL) {
  cur <- options::opt("path_builders") %||% list()
  if (is.null(kind)) cur else cur[[kind]]
}

#' @param path character, the file or directory to use; `NULL` clears the
#'   setting and restores the default.
#' @family options
#' @rdname log
#' @export
set_log_file <- function(path = NULL) {
  options::opt_set("log_file", path)
}

#' @family options
#' @rdname log
#' @export
get_log_file <- function() {
  options::opt("log_file")
}

#' @description
#' `get_profile_dir()` / `set_profile_dir()` locate the interpolation
#' profile log: four CSV files (`interp_runs.csv`, `interp_stages.csv`,
#' `interp_maps.csv`, `interp_params.csv`) that every `interpolate_model()`
#' call appends its per-stage / per-map / per-parameter timing and memory
#' readings to (R heap, per-stage heap peak, OS process RSS and its
#' process-lifetime peak). When unset, the tables land next to the
#' operation log if one is set, else under `<project>/logs/` when a
#' project registry exists; with no sink resolvable nothing is written.
#'
#' @family options
#' @rdname log
#' @export
set_profile_dir <- function(path = NULL) {
  options::opt_set("profile_dir", path)
}

#' @family options
#' @rdname log
#' @export
get_profile_dir <- function() {
  options::opt("profile_dir")
}

# Save format #################################################################

#' Format of saved tables
#'
#' @description
#' Getters / setters for the codec of the tables energyRt writes to disk: a
#' scenario's parameter and variable stores, and the model / repository /
#' dataset stores. The format is the default of `format =` in [save_scenario()] and the
#' other `save_*()` functions, and applies to the tables a scenario writes when
#' it is kept on disk. `"arrow"` (Arrow IPC) and `"parquet"` both compress and
#' both support lazy, filtered reads through `open_dataset()`; parquet is
#' smaller, arrow reads faster. `"feather"`, the former name of the IPC
#' format, is still accepted and means `"arrow"`. `"csv"` is uncompressed and loses column
#' types on the round trip.
#'
#' The format is recorded in the store's manifest and is authoritative when an
#' existing store is rewritten, so changing this option never mixes codecs
#' inside one store. The stores of [save_model()], [save_repository()] and
#' [save_dataset()] follow it too: their content hash does not depend on the
#' format.
#'
#' For the files handed to a solver, see [get_exchange_format()].
#'
#' @param format one of `"arrow"`, `"parquet"`, `"csv"` (`"feather"` is
#'   deprecated and means `"arrow"`).
#' @param codec compression codec, e.g. `"zstd"`, `"lz4"`, `"uncompressed"`.
#' @param level integer compression level (ZSTD: 1-22; ignored for lz4).
#'
#' @return the option value (getters) or the previous value, invisibly (setters).
#'
#' @family options
#' @rdname save_format
#' @export
#' @examples
#' get_save_format()
get_save_format <- function() .arrow_format(options::opt("save_format"))

# A format argument of the setters: "arrow", "parquet" or "csv". "feather",
# the former name of "arrow", is accepted with a note.
#' @noRd
.format_arg <- function(format) {
  format <- tolower(format[1])
  if (format %in% c("feather", "ipc")) {
    message("The format name '", format, "' is deprecated; use 'arrow'.")
    format <- "arrow"
  }
  match.arg(format, c("arrow", "parquet", "csv"))
}

#' @family options
#' @rdname save_format
#' @export
set_save_format <- function(format = c("arrow", "parquet", "csv")) {
  format <- .format_arg(format)
  options::opt_set("save_format", format)
}

#' @family options
#' @rdname save_format
#' @export
get_save_compression <- function() options::opt("save_compression")

#' @family options
#' @rdname save_format
#' @export
set_save_compression <- function(codec = c("zstd", "lz4", "uncompressed")) {
  codec <- match.arg(codec)
  options::opt_set("save_compression", codec)
}

#' @family options
#' @rdname save_format
#' @export
get_save_compression_level <- function() {
  options::opt("save_compression_level")
}

#' @family options
#' @rdname save_format
#' @export
set_save_compression_level <- function(level = 15L) {
  options::opt_set("save_compression_level", as.integer(level))
}

#' @family options
#' @rdname save_format
#' @export
get_save_dictionary <- function() {
  isTRUE(options::opt("save_dictionary"))
}

#' @family options
#' @rdname save_format
#' @export
set_save_dictionary <- function(dictionary = TRUE) {
  stopifnot(is.logical(dictionary), length(dictionary) == 1L,
            !is.na(dictionary))
  options::opt_set("save_dictionary", dictionary)
}

# Exchange format #############################################################

#' Solver data-exchange options
#'
#' @description
#' Getters / setters for the codec of the files exchanged with the JuMP and
#' Pyomo backends: the model data written into the run's `solver/input/`, and
#' the solution written back into `solver/output/`. Julia's `Arrow.jl` reads
#' IPC only, so `"parquet"` is available on the Pyomo path and refused on the
#' Julia one.
#'
#' These files live for the duration of one solve, which is why the compression
#' default is cheaper here than for saved tables ([get_save_compression()]).
#'
#' A solver preset's `export_format` / `import_format` overrides these options
#' for that solve, and the two directions stay independent -- Arrow input with
#' CSV output is a legal combination. Setting a preset's `export_format` to
#' `"SQLite"` (Pyomo) or `"RData"` (Julia) selects the legacy exchange.
#'
#' @inheritParams set_save_format
#'
#' @return the option value (getters) or the previous value, invisibly (setters).
#'
#' @family options
#' @rdname exchange_format
#' @export
#' @examples
#' get_exchange_format()
get_exchange_format <- function() .arrow_format(options::opt("exchange_format"))

#' @family options
#' @rdname exchange_format
#' @export
set_exchange_format <- function(format = c("arrow", "parquet", "csv")) {
  format <- .format_arg(format)
  options::opt_set("exchange_format", format)
}

#' @family options
#' @rdname exchange_format
#' @export
get_exchange_compression <- function() options::opt("exchange_compression")

#' @family options
#' @rdname exchange_format
#' @export
set_exchange_compression <- function(codec = c("zstd", "lz4", "uncompressed")) {
  codec <- match.arg(codec)
  options::opt_set("exchange_compression", codec)
}

#' @family options
#' @rdname exchange_format
#' @export
get_exchange_compression_level <- function() {
  options::opt("exchange_compression_level")
}

#' @family options
#' @rdname exchange_format
#' @export
set_exchange_compression_level <- function(level = 15L) {
  options::opt_set("exchange_compression_level", as.integer(level))
}
