# =========================================================================== #
# Documentation for the shipped datasets that have no single owning module.
# The datasets themselves are built in data-raw/ (see each @source).
# =========================================================================== #

#' Catalogue of the model vocabulary
#'
#' Every set, parameter and variable the package can emit, with its dimensions
#' and the mapping that gates it. This is the reference the interpolation and
#' the writers are built against, and what
#' `tests/coverage/parameter-matrix.csv` is checked against.
#'
#' @format A data.frame of 613 rows and 5 columns:
#' \describe{
#'   \item{name}{character. The set, parameter or variable name.}
#'   \item{description}{character. One-line description.}
#'   \item{type}{character. One of `set` (279), `parameter` (241) or
#'     `variable` (93).}
#'   \item{dim}{character. Comma-separated dimensions, `""` for a plain set.}
#'   \item{map}{character. The mapping that restricts the domain, `""` if the
#'     full cross-product applies.}
#' }
#' @source Built by `data-raw/maps.R`; the `variable` rows' `dim` and `map` are
#'   re-attached by name in `data-raw/DATASET.R`.
#' @examples
#' table(model_structure$type)
#' head(model_structure[model_structure$type == "variable", ])
"model_structure"

#' Solver presets
#'
#' Ready-made solver configurations to pass to [solve_scenario()] as
#' `solver = solver_options[["<name>"]]`. The name encodes the route and the
#' algorithm: a bare backend (`glpk`), `pyomo_*` for the Python route, `mm_*`
#' for the multimod matrix route, and a `_barrier` suffix for the interior-point
#' method rather than simplex. The matrix presets name the matrix writer, the
#' solver and the place: `mm_cuopt_wsl` (cuOpt on a local GPU through WSL),
#' `mm_cuopt_wsl_py` (the same through cuOpt's Python interface: a solution at
#' any status, PDLP warm starts through `gpu_save_warm_start` and
#' `gpu_warm_start`). `mmcloud` sends the matrix to a GPU solve service,
#' which chooses the solver (`mm_solver = "auto"`; currently cuOpt PDLP);
#' `gpu_*` settings set on it are passed on. It needs the 'mmcloud' package,
#' which is not public yet, and an API token, both checked when the preset is
#' chosen. Its `service` names where the matrix goes: `"default"` leaves the
#' choice to 'mmcloud', or one of `mmcloud::cloud_services()`; and `service_args`, a list, is passed to
#' `mmcloud::cloud_solve_mps()` as it is: the other services and their
#' settings are described there. A job that ends without a solution, or that
#' the service refuses, leaves the scenario not solved with a warning. The
#' service stops a solve that shows the signature of an infeasible model and
#' reports it as suspected infeasible: the preset's `watchdog = "infeasibility"`;
#' `watchdog = character()` lets such a solve run on to its time limit. The
#' matrix's size goes with the job, so the service sends it to a GPU with
#' enough memory by its own estimate; `min_vram_gb` (GB) or `gpu_class`
#' (`"V1"` any card, `"V2"` above 16 GB, `"V3"` above 48 GB, ...) replaces that
#' estimate, e.g. `solver_options$mmcloud$gpu_class <- "V3"`. `NA` (the
#' default) leaves it to the service. `rounds` (default 1) allows that many
#' rounds of `gpu_time_limit` each: a round that reaches its limit is queued
#' again and continues where it stopped, on the GPU that ran it, with PDLP in
#' its Stable2 mode, the only mode cuOpt resumes. `mmcloud_fast1` and
#' `mmcloud_stable3` are the same preset with PDLP in its Fast1 or Stable3
#' mode (`gpu_solver_options = "--pdlp_solver_mode 3"` or `"4"`): a single
#' round runs in that mode; a later round continues in Stable2, from the saved
#' state where cuOpt accepts it and afresh where it does not. The run's matrix check, when it was made, goes with the
#' job as numbers for the service's solve statistics. `diagnostics` (`TRUE`
#' by default) asks for per-equation tables while it solves (by equation,
#' variable and year, the worst rows and columns, how duals and values move),
#' named from the run's matrix index, which is sent with the job; they come
#' back into the run's `diagnostics/` folder. `FALSE` sends no index.
#'
#' The `julia_*` presets call Julia directly, building a JuMP model in a Julia
#' subprocess, and so reach the solvers Julia's HiGHS build carries and the R
#' and Python builds do not: `julia_highs_hipo` (HiGHS's own parallel interior
#' point method, a threaded CPU factorisation, named explicitly so it is not
#' restarted with IPX), with `_xover` for a vertex solution and `_bs3` for
#' scaled bounds, `julia_highs_ipx` for the older interior point method, and
#' `julia_highs_pdlp` / `julia_highs_hipdlp` for the first-order methods. The R
#' `highs` build is compiled without amd, blas, metis and rcm and silently
#' reverts to `choose` when asked for `hipo`.
#'
#' These entries are data only -- selecting one does not check that the solver
#' is installed.
#'
#' @format A named list of solver settings objects.
#' @source `data-raw/solver_options.R`
#' @seealso [solve_scenario()]
#' @examples
#' names(solver_options)
#' solver_options[["glpk"]]
"solver_options"
