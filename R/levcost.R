# levcost.R
# Levelized cost of energy (production) for energyRt technology, scenario, and
# model objects.
#
# For a technology object the function builds a minimal single-technology
# energyRt model with unit demand, solves it with GLPK (or a user-supplied
# solver), and returns a per-year LCOE table plus an NPV-weighted scalar,
# together with a structured cost-component breakdown.s
#
# Sections, each under a `#### ... ####` heading: technology, containers and
# solved scenarios; analytic path; storage; trade; several products; policy
# costs; system.
#
# Ported and adapted from IDEEA project (ideea_levcost.R).

# ── S4 generic ─────────────────────────────────────────────────────────────────

# NB: never put a paragraph break (blank roxygen line) INSIDE an \item{}{}
# argument -- roxygen's markdown-to-Rd translation then reports "@details has
# mismatched braces or quotes". Multi-paragraph text goes AFTER \describe{}.
#' Levelized cost of commodity production
#'
#' Computes the levelized cost of energy (LCOE) for a \code{technology},
#' \code{repository}, \code{model}, or \code{scenario} object.
#'
#' \describe{
#'   \item{\code{technology}}{a minimal single-technology energyRt model is built
#'     around the technology, solved, and the LCOE derived from the resulting
#'     cost and production variables.}
#'   \item{\code{repository} / \code{model}}{give the technology \code{name}; the
#'     method selects the related commodity and supply objects from the container
#'     and prices the named technology as above; see \emph{Prices of inputs}. If
#'     an input commodity has no source in the container, it returns \code{NULL}
#'     with a message unless \code{autocomplete = TRUE} (which adds a zero-cost
#'     supply). The \code{model} method also takes the calendar, region, horizon
#'     and discount rate from the model's configuration (each overridable).}
#'   \item{\code{scenario}}{an \emph{ex-post} cost of the named process in the
#'     \emph{solved} scenario: the discounted sum of its own costs (annualised
#'     investment, fixed and variable O&M, plus attributed fuel cost) divided by
#'     its discounted output. The process may be a \code{technology},
#'     \code{storage} or \code{trade}; each reads its own solved variables
#'     (\code{vTechOut}/\code{vStorageOut}/\code{vTradeIr} and the matching
#'     \code{*Eac}/\code{*Fixom}/\code{*Varom}). For a \code{trade} the
#'     denominator is what ARRIVES, i.e. \code{vTradeIr} times the route
#'     efficiency.}
#' }
#'
#' On the \code{scenario} path, fuel is attributed from the process's own
#' input variable and priced at what the scenario paid for the commodity in
#' that year: the cost of its supplies and imports over the quantity supplied,
#' imported and made, in all regions together. A commodity the model produces
#' itself, which is the usual case for a store's charging electricity, is
#' charged at ZERO, because what it is worth is the commodity balance's dual;
#' one made in part is charged for the part bought. The scenario path therefore reports a store's OWN cost per
#' unit discharged, not its delivered cost; use \code{levcost()} on the
#' \code{storage} object with \code{price =} for the latter.
#'
#' @section Prices of inputs:
#' \code{price} sets the price of an input, for any process:
#' \code{price = c(GAS = 8, ELC = 0.05)}, or a list with one value per year of
#' the horizon. It goes before every other source. Without names it is the price
#' of the only input of a technology, of what a storage is charged with, or of
#' what a trade moves.
#'
#' In a repository or a model, an input without a \code{price}
#' \itemize{
#'   \item that another process there makes counts as free, with a message: its
#'     cost is not known before the model is solved. This is the usual case of
#'     the electricity that charges a storage;
#'   \item that is only bought costs what its cheapest \code{supply} or
#'     \code{import} does, by the mean of its rows. An import that stands for
#'     unserved demand is dearer than any real source and is not used;
#'   \item that has no source leaves a technology or a storage unpriced, unless
#'     \code{autocomplete = TRUE}. A trade is then priced without it.
#' }
#' \code{exclude} names supplies, imports and processes that are not to count as
#' sources: \code{exclude = "BIOGAS"} prices gas at its import although the
#' technology \code{BIOGAS} makes some.
#'
#' @section Several products:
#' \code{comm = c("ELC", "HEA")} gives one cost per unit of the two together,
#' with no split of the cost between them. The products are added in the unit of
#' the first one, taken from the commodities in \code{repo} or from the output
#' table of the technology; units of different kinds are an error.
#'
#' The products of an output group are made in equal shares, moved into the share
#' band of the group where it does not allow them; \code{mix} sets other shares.
#' Products outside a group are made in the ratio the technology fixes. The mix
#' priced is returned as \code{$mix}. Without \code{comm}, or with one commodity,
#' the cost of a technology with an output group is per unit of its activity.
#'
#' A repository or a model without \code{name} prices each process on those of the
#' commodities it makes, in one unit; the others are listed in
#' \code{attr(x, "unpriced")}.
#'
#' @section Policy costs:
#' \describe{
#'   \item{taxes and subsidies}{of \code{repo}, of the container or of the solved
#'     scenario are a component named after the commodity they are charged on,
#'     such as \code{CO2}, a tax and a subsidy on it added up; those on the
#'     activity or the capacity of a process are the components \code{tax} and
#'     \code{subsidy}. A levy on several commodities, or on a commodity and a
#'     capacity, of a technology is in \code{tax} or \code{subsidy} too.
#'     \code{levies = FALSE} leaves them out.}
#'   \item{user costs}{([newCosts()]), from the same places, are the component
#'     \code{user}. A cost on a variable that names no process is left out, with
#'     a message. A storage counts those on its input, its output and its
#'     capacities; a trade counts them in a solved scenario only.}
#'   \item{a rate on a commodity}{\code{tax = c(CO2 = 50)} charges the rate
#'     on what the process releases of the commodity, less what it takes in:
#'     the emissions of the fuels it burns, by the emission factors of their
#'     commodities, its outputs and its auxiliary flows. A process that takes
#'     the commodity in earns the rate. It is added to any tax the model has on
#'     the same commodity, in the component of that commodity. A burnt fuel
#'     whose commodity is not in \code{repo}, or a commodity that nothing there
#'     has, is an error. \code{subsidy = c(ELC = 20)} pays the rate on what the
#'     process makes of the commodity, in its component. Other
#'     bases need a tax or subsidy object in \code{repo}. \code{emis_costs}
#'     is the former name of \code{tax}.}
#' }
#'
#' A \emph{grouped} input is priced like any other: \code{vTechInp} carries the
#' consumption of each member commodity separately, so a multi-fuel technology
#' reports one \code{input} component covering the blend the solver chose.
#' What a group does not get is a share \emph{frontier} --
#' \code{tech_share_frontier()} skips a group in which no commodity declares an
#' explicit \code{grp.share.up} or a positive \code{grp.share.lo}, since an
#' unconstrained group has no band to report.
#'
#' @section The cost of a system:
#' \code{levcost(scen)} of a solved scenario, without \code{name}, returns the
#' total cost by component, region and process as the model counts it: the
#' discounted total is \code{vObjective}. With \code{comm} the cost is per unit of
#' the commodity delivered to demand, to exports and to other processes; several
#' commodities are added in the unit of the first one and have one cost.
#' \describe{
#'   \item{\code{scope = "supply"} (default)}{the average cost of supplying the
#'     commodity. A process's cost is of what it makes, divided between several
#'     products by their energy, and what it buys is charged at its own average
#'     cost, fuels and intermediate products alike. The capacity of a process
#'     that does not run, storage and trade losses are part of it. The
#'     auxiliary outputs of a process carry no cost, and export revenue does not
#'     lower the average cost. A cost that is of no delivered commodity is
#'     returned as \code{$unallocated}.}
#'   \item{\code{scope = "system"}}{the total cost of the system, export
#'     revenue included, divided by the same amount.}
#' }
#' The components beside those of a process are \code{retirement} (early
#' retirement), \code{trade} (flows between regions), \code{user}
#' ([newCosts()]), \code{shortfall} (storage below its target) and
#' \code{unserved} (the slack of a debug run).
#'
#' The arguments are \code{scope}, \code{by_region} (\code{TRUE} for a result per
#' region, of the total or with \code{scope = "system"}), \code{levies},
#' \code{discount} and \code{base_year} (the model's own discounting when not
#' given), \code{cache}, \code{force} and \code{verbose}. A list of scenarios
#' gives a list of results, which \code{autoplot()} draws side by side.
#'
#' @param object  A \code{technology}, \code{storage}, \code{trade},
#'   \code{repository}, \code{model} or solved \code{scenario} object, or a list
#'   of them.
#' @param comm    Character vector or \code{NULL}.  Output commodity(ies) to
#'   use for LCOE normalisation; several are priced as one product, see
#'   \emph{Several products}.  \code{NULL} uses all commodities in the
#'   resolved output group. For a solved \code{scenario} without \code{name},
#'   the commodity to price, several to price together, or a list to price each;
#'   see \emph{The cost of a system}.
#' @param name    Character. For \code{technology}, a name tag; for
#'   \code{repository}/\code{model}/\code{scenario}, the name of the
#'   process to price, or several names. A \code{scenario} without \code{name} gives the cost of
#'   the whole system.
#' @param ...     Additional arguments passed to the underlying implementation.
#'   For \code{technology} objects the most useful are:
#'   \describe{
#'     \item{\code{group}}{Character or \code{NULL}.  Output group name.}
#'     \item{\code{repo}}{A \code{repository} or list of energyRt objects
#'       (supplies, commodities, weather, taxes, subsidies, user costs) to supplement the
#'       mini-model. A tax or subsidy that reaches the technology or one of its
#'       commodities enters the cost as the component \code{tax} or
#'       \code{subsidy}; a tax on an emission needs the fuel's commodity with
#'       its emission factors in \code{repo}. The mini-model is then solved,
#'       not computed analytically. A process pays what is levied on its inputs
#'       (\code{inp}, and \code{out} at their supply), its outputs and emissions
#'       (\code{out}, \code{bal}), its activity and its capacity; a levy on the
#'       consumption of its output is the buyer's.}
#'     \item{\code{levies}}{Logical, default \code{TRUE}. \code{FALSE} leaves
#'       out the taxes and subsidies of \code{repo}, of the container or of the
#'       solved scenario. User costs, \code{tax} and \code{subsidy} stay.}
#'     \item{\code{mix}}{Named shares of the products in \code{comm}, in one unit,
#'       e.g. \code{c(ELC = 0.6, HEA = 0.4)}; see \emph{Several products}.}
#'     \item{\code{tax}, \code{subsidy}}{Named rates per unit of a
#'       commodity, e.g. \code{tax = c(CO2 = 50)}; see \emph{Policy costs}.}
#'     \item{\code{price}}{Prices of inputs, named by commodity; see
#'       \emph{Prices of inputs}. Auxiliary commodities consumed by the process
#'       (aux inputs) are priced the same way; unnamed ones are supplied at zero
#'       cost. The price of an auxiliary output of a \code{storage} or a
#'       \code{trade} is a credit, the component \code{export}; an unnamed one
#'       earns nothing.}
#'     \item{\code{exclude}}{Names of supplies, imports and processes of a
#'       \code{repository} or a \code{model} that do not count as sources of the
#'       inputs.}
#'     \item{\code{autocomplete}}{Logical, default \code{FALSE}
#'       (\code{repository}/\code{model} methods). When \code{TRUE}, input
#'       commodities without a source in the container are supplied at zero cost
#'       instead of returning \code{NULL}.}
#'     \item{\code{discount}}{Numeric (0–1), default \code{0.05}.}
#'     \item{\code{base_year}}{Integer or \code{NULL}.}
#'     \item{\code{horizon}}{A \code{horizon} object, numeric year vector, or
#'       \code{NULL} (derives from \code{@olife}).}
#'     \item{\code{calendar}}{A \code{calendar} object or \code{NULL}.}
#'     \item{\code{timeframe}}{\code{"auto"} (default), \code{"ANNUAL"} or
#'       \code{"native"}.
#'       \code{"ANNUAL"} prices the technology on a single annual time-timeslice: any
#'       weather profile is collapsed to an annual capacity factor (applied as the
#'       technology's annual availability), so capacity is sized to serve unit
#'       annual demand at that factor (textbook LCOE). \code{"native"} keeps the
#'       supplied (sub-annual) calendar and normalises by total generation --
#'       useful when the technology is analysed together with storage or
#'       transmission, where sub-annual dispatch matters; it requires a
#'       \code{calendar} holding the process's timeslices and will not choose one
#'       for you.
#'       \code{"auto"} annualizes when that collapse is sound and prices natively
#'       when it is not. It is unsound when a process carries more than one
#'       \code{@weather} factor (the annual mean of a product is not the product of
#'       the annual means, so the pair has no single annual equivalent), a weather
#'       factor on something else than the availability (\code{wcinp2use}), or has
#'       parameter rows pinned to a named sub-annual timeslice (the slice stops
#'       existing). An explicit \code{"ANNUAL"} declines in those cases rather than
#'       return a number built on an invalid collapse.}
#'     \item{\code{backstop}}{Logical, default \code{TRUE}. Enables a very
#'       expensive dummy-import slack on the output commodity balance so the
#'       mini-model always solves even when the technology cannot serve a timeslice on
#'       its own; the slack cost is excluded from the LCOE.}
#'     \item{\code{region}}{Character or \code{NULL}.}
#'     \item{\code{weather}}{A \code{weather} object, list of weather objects,
#'       or \code{NULL}.}
#'     \item{\code{frontier}}{Logical, default \code{TRUE}.  When \code{TRUE}
#'       additional solves are performed to map the production frontier for
#'       technologies with multi-commodity grouped output and share constraints
#'       (one solve per output / input corner solution).  Has no effect for
#'       single-output or unconstrained technologies (the frontier is not
#'       meaningful, so only the base solve runs).  Set \code{FALSE} to skip the
#'       extra solves. \code{FALSE} by default when \code{comm} names several
#'       products.}
#'     \item{\code{solver}}{Solver spec list, default
#'       \code{solver_options$glpk}.}
#'     \item{\code{method}}{\code{"auto"} (default), \code{"analytic"}, or
#'       \code{"solve"}. The unit-demand annual mini-model has a closed-form
#'       optimum for most technologies; \code{"auto"} computes it analytically
#'       (no solver needed) whenever the technology qualifies and falls back
#'       to the solver otherwise, with a message naming the reason.
#'       \code{"analytic"} refuses non-qualifying technologies instead of
#'       falling back; \code{"solve"} always builds and solves the mini-model.
#'       The analytic result carries the same fields (plus
#'       \code{$method = "analytic"} and \code{$frontier_vertices}, which
#'       reports EVERY corner of the input/output share polytopes with its
#'       per-activity NPV cost breakdown and an \code{optimal} flag);
#'       \code{$scenario} is \code{NULL} on this path. Not analytically
#'       representable (solver required): technology chains,
#'       \code{timeframe = "native"}, \code{afc.*} bounds, availability lower
#'       bounds, \code{optimizeRetirement}, year-varying \code{invcost},
#'       reserve- or availability-constrained supplies, taxes, subsidies, user
#'       costs and emission prices, and group
#'       substitution combined with year-varying prices or efficiencies.}
#'     \item{\code{run}}{\code{"single"} (default) or \code{"sequential"} --
#'       only meaningful for a technology declaring vintages or clusters.
#'       \code{"single"} prices every variant in one model (each in its own
#'       region, so they cannot compete); if that model does not solve it is
#'       retried with the dummy-import slack enabled and then, failing that,
#'       falls back to one model per variant. \code{"sequential"} goes straight
#'       to one model per variant, so a single non-converging variant cannot
#'       take the rest down.}
#'     \item{\code{max_failures}}{Integer, default \code{10}. Abort the
#'       sequential fallback after this many consecutive failed variant solves,
#'       to bound the time spent on a technology whose variants all fail.}
#'     \item{\code{as_scenario}}{Logical, default \code{FALSE}.  When
#'       \code{TRUE} the full solved \code{scenario} is returned with LCOE
#'       tables attached to \code{scenario@@misc}.}
#'     \item{\code{verbose}}{Logical, default \code{TRUE}.}
#'   }
#'
#' @return
#'   For \code{technology} input: a list of class \code{"levcost"} with fields:
#'   \describe{
#'     \item{\code{$levcost}}{data.frame – total levelized cost by year.}
#'     \item{\code{$levcost_npv}}{Named numeric – NPV-weighted average LCOE.}
#'     \item{\code{$cost_breakdown}}{data.frame – tidy cost components by year.
#'       Components: \code{eac}, \code{fixom}, \code{varom}, \code{input},
#'       \code{import}, \code{export} (negative, a credit), \code{tax},
#'       \code{subsidy} (negative), \code{emission}, \code{user}.}
#'     \item{\code{$cost_breakdown_npv}}{data.frame – NPV-weighted component
#'       breakdown.}
#'     \item{\code{$cost_yearly}}{data.frame – wide undiscounted cost table with
#'       activity, capacity, per-commodity outputs and inputs.}
#'     \item{\code{$levcost_per_act}}{data.frame or \code{NULL}.}
#'     \item{\code{$frontier}}{data.frame or \code{NULL} (requires
#'       \code{frontier = TRUE} and multi-commodity grouped output).}
#'     \item{\code{$mix}}{Shares of the products, when \code{comm} names
#'       several.}
#'     \item{\code{$scenario}}{The solved \code{scenario} object.}
#'   }
#'   For a list of technology objects: a named list of class
#'   \code{"levcost_list"}.
#'
#'   For a solved \code{scenario} without \code{name}: a list of class
#'   \code{"levcost_system"} with \code{$levcost}, \code{$levcost_npv},
#'   \code{$cost_breakdown}, \code{$cost_breakdown_npv} as above (costs, not costs
#'   per unit, when \code{comm} is not given), \code{$cost_yearly} (undiscounted
#'   costs, the amount delivered as \code{output}, and the \code{weight} of the
#'   year in the discounted sum), \code{$by_process}, \code{$units},
#'   \code{$scope} and \code{$unallocated}.
#'
#'   For a technology declaring \strong{vintages} and/or \strong{clusters}: a
#'   named list of class \code{"levcost_variants"} (which inherits
#'   \code{"levcost_list"}), holding one full \code{"levcost"} result per
#'   variant, keyed by variant name (\code{"PWR_VIN2030"}). Each variant is
#'   priced in its own region so the variants cannot serve each other's demand;
#'   without that isolation they compete for one unit of demand and the result
#'   silently sums across them. The stacked tables are reachable with
#'   \code{levcost(x, by_variant = )}, and \code{autoplot()} compares the
#'   variants.
#'   \code{$frontier} is \code{NULL} on this path -- the frontier corners are a
#'   per-commodity sweep, orthogonal to variants, and are not fanned out.
#'   A technology with no vintages or clusters is unaffected and still returns a
#'   single \code{"levcost"} object.
#'
#' @param by_variant for a technology or storage declaring vintages or clusters: `FALSE`
#'   (default) returns the result object; `TRUE` (= `"levcost"`), `"npv"` or
#'   `"components"` returns that per-variant table instead. Passing an existing
#'   result — `levcost(lc, by_variant = "npv")` — extracts without re-solving.
#' @param by_region `FALSE` (default) prices a process once, in one of the
#'   regions it spans. `TRUE` prices it once PER region and returns a
#'   `levcost_list` named by region — the ladder a technology whose costs or
#'   efficiency vary by region actually has. levcost() builds a single-region
#'   mini-model, so without this a multi-region process reports only its first
#'   region's cost. On a container the entries are named `<process>@<region>`.
#'   A `storage` is priced the same way. A `trade` is unaffected: it spans two regions by construction and is
#'   priced across both at once.
#' @export
#'
#' @include solve.R
#' @examples
#' \dontrun{
#' lc <- levcost(my_tech, discount = 0.07, base_year = 2025)
#' lc$levcost_npv
#' lc$cost_breakdown
#' autoplot(lc)
#' autoplot(lc, type = "npv")
#'
#' # Electricity and heat as one product, at a price of CO2
#' levcost(my_chp, comm = c("ELC", "HEA"), mix = c(ELC = 0.4, HEA = 0.6),
#'         repo = list(coal), tax = c(CO2 = 50))
#'
#' # List of technologies (each solved independently):
#' lc_list <- levcost(list(tech1, tech2), discount = 0.07)
#' autoplot(lc_list, type = "npv")
#'
#' # The cost of a solved system
#' levcost(scen)                                  # total, by component
#' levcost(scen, comm = "ELC")                    # average cost of electricity
#' levcost(scen, comm = c("ELC", "HEA"))          # of the two together
#' levcost(scen, comm = list("ELC", "HEA"))       # of each
#' levcost(scen, comm = "ELC", scope = "system")  # all costs per unit of ELC
#' autoplot(levcost(list(scen1, scen2), comm = "ELC"))
#' }
setGeneric("levcost", function(object, comm, name, ...) {
  standardGeneric("levcost")
})

# `levcost_variants` is the S3 class a variant fan-out returns; registering it
# lets levcost() dispatch on an existing result (`by_variant =` without a
# re-solve). The plain `levcost` result is registered too, so passing one back
# reports what is wrong instead of failing S4 dispatch.
setOldClass(c("levcost_variants", "levcost_list", "list"))
setOldClass(c("levcost", "list"))

# Scratch anchor for levcost mini-scenarios. Keeps them out of the project's
# scenarios store (they used to land under get_scenarios_path() and be indexed
# by refresh_registry() as real scenarios). interpolate_model(ondisk = FALSE)
# creates no directory here -- the path only anchors where the transient
# solver dir lands, and solve_scenario(transient = TRUE) deletes that.
.levcost_scratch_path <- function(name) {
  fp(tempdir(), "energyRt-levcost",
     paste0(.path_slug(name), "_", format(Sys.time(), "%Y%m%d%H%M%OS3")))
}

# Price a process once PER REGION it spans.
#
# levcost() builds a single-region mini-model whose region is synthetic
# ("REGION"), so anything region-aware is invisible to it: a technology whose
# parameters vary by region is priced at ONE of them, and a cluster scoped to a
# region matches none. Pricing region by region restores both -- each run sees
# that region's parameters and the clusters that exist there.
#
# Returns a `levcost_list` named by region, the class the container path
# already returns, so print / autoplot / report handle it unchanged.
#' @noRd
.levcost_each_region <- function(price_one, regions, what = "process") {
  regions <- unique(regions[!is.na(regions) & nzchar(regions)])
  if (length(regions) == 0L) {
    stop("`by_region = TRUE` needs a ", what, " that names its regions; this ",
         "one names none, so there is nothing to price per region.",
         call. = FALSE)
  }
  out <- lapply(regions, function(r)
    tryCatch(price_one(r),
             error = function(e) {
               warning("levcost(): region '", r, "' could not be priced: ",
                       conditionMessage(e), call. = FALSE)
               NULL
             }))
  names(out) <- regions
  out <- Filter(Negate(is.null), out)
  class(out) <- c("levcost_list", "list")
  out
}

setMethod("levcost", "technology",
  function(object, comm, name, by_variant = FALSE, by_region = FALSE, ...) {
    comm_arg <- if (missing(comm)) NULL else comm
    dots <- .levcost_retired(list(...))
    if (isTRUE(by_region)) {
      return(.levcost_each_region(
        function(r) {
          d <- dots
          d$region <- r
          res <- .levcost_with_cache("technology", object,
                                     c(list(comm = comm_arg), d),
                                     levcost_technology_)
          if (isFALSE(by_variant)) res else .levcost_by_variant(res, by_variant)
        },
        .levcost_tech_regions(object), what = "technology"))
    }
    res <- .levcost_with_cache("technology", object,
                               c(list(comm = comm_arg), dots),
                               levcost_technology_)
    if (isFALSE(by_variant)) res else .levcost_by_variant(res, by_variant)
  })

#' @rdname levcost
setMethod("levcost", "storage",
  function(object, comm, name, by_variant = FALSE, by_region = FALSE, ...) {
    comm_arg <- if (missing(comm)) NULL else comm
    dots <- .levcost_retired(list(...))
    price_in <- function(d) {
      res <- .levcost_with_cache("storage", object, c(list(comm = comm_arg), d),
                                 levcost_storage_)
      if (isFALSE(by_variant)) res else .levcost_by_variant(res, by_variant)
    }
    if (isTRUE(by_region)) {
      return(.levcost_each_region(
        function(r) { d <- dots; d$region <- r; price_in(d) },
        .levcost_tech_regions(object), what = "storage"))
    }
    price_in(dots)
  })

#' @rdname levcost
setMethod("levcost", "trade", function(object, comm, name, ...) {
  comm_arg <- if (missing(comm)) NULL else comm
  .levcost_with_cache("trade", object,
                      c(list(comm = comm_arg), .levcost_retired(list(...))),
                      levcost_trade_)
})

#' @rdname levcost
setMethod("levcost", "list", function(object, comm, name, ...) {
  if (!length(object)) stop("levcost(): the list is empty.", call. = FALSE)
  ok <- vapply(object, function(o) isS4(o) && methods::.hasSlot(o, "name"), logical(1))
  if (!all(ok)) {
    stop("levcost(): a list holds processes, repositories, models or scenarios.",
         call. = FALSE)
  }
  args <- list(...)
  if (!missing(comm)) args$comm <- comm
  if (!missing(name)) args$name <- name
  nms <- vapply(object, function(o) o@name, character(1))
  if (!is.null(names(object)))
    nms <- ifelse(nzchar(names(object)), names(object), nms)
  res <- lapply(object, function(o) do.call(levcost, c(list(o), args)))
  names(res) <- make.unique(unname(nms))
  res <- Filter(Negate(is.null), res)
  class(res) <- c("levcost_list", "list")
  res
})

# ── levcost() for containers: repository & model ─────────────────────────────

# The process classes levcost() can price, in the order a name is searched for.
.LEVCOST_CLASSES <- c("technology", "storage", "trade")

# The per-class entry point. Kept as a lookup rather than an S4 dispatch because
# the container path needs to know WHICH class it found before it decides how to
# prepare the object -- a trade must not be region-subset, for one.
.levcost_driver <- function(cls) {
  switch(cls,
         technology = levcost_technology_,
         storage    = levcost_storage_,
         trade      = levcost_trade_,
         stop("levcost(): no engine for class ", cls, call. = FALSE))
}

# A process a container cannot price. The message at each refusal is
# verbose-gated, so a sweep over every process would otherwise return a shorter
# list with no record of what it left out. The condition is not gated and
# carries the reason; unhandled, `signalCondition()` does nothing.
.levcost_unpriceable <- function(name, proc_class, reason) {
  signalCondition(structure(
    list(message = reason, call = NULL, process = name, proc_class = proc_class),
    class = c("levcost_unpriceable", "condition")))
  invisible(NULL)
}

# Every process in a container that levcost() can price, as
# list(name = , class = , object = ), optionally narrowed to `classes`.
.levcost_processes <- function(container, classes = NULL) {
  cls <- if (is.null(classes)) .LEVCOST_CLASSES else
    intersect(classes, .LEVCOST_CLASSES)
  bad <- setdiff(classes %||% character(0), .LEVCOST_CLASSES)
  if (length(bad))
    stop("levcost(): cannot price class(es) ", paste(bad, collapse = ", "),
         "; supported: ", paste(.LEVCOST_CLASSES, collapse = ", "),
         call. = FALSE)
  out <- list()
  for (cl in cls) {
    objs <- tryCatch(getObjects(container, cl), error = function(e) list())
    for (nm in names(objs))
      out[[length(out) + 1L]] <- list(name = nm, class = cl,
                                      object = objs[[nm]])
  }
  out
}

# Find a named process of any priceable class inside a repository/model/scenario.
# `classes` narrows the search, which is also how a name shared by two classes is
# disambiguated.
.levcost_find_process <- function(container, name, classes = NULL) {
  if (is.null(name) || !nzchar(name)) return(NULL)
  hits <- Filter(function(p) identical(p$name, name),
                 .levcost_processes(container, classes))
  if (!length(hits)) return(NULL)
  if (length(hits) > 1)
    stop("levcost(): '", name, "' names more than one process (",
         paste(vapply(hits, `[[`, character(1), "class"), collapse = ", "),
         "); pass classes = to choose.", call. = FALSE)
  hits[[1]]
}

# Commodities a process consumes. A trade moves its own commodity rather than
# consuming a different one, so it has no input to cover.
.levcost_input_comms <- function(tech) {
  if (inherits(tech, "trade")) return(character(0))
  ic <- character(0)
  if (.hasSlot(tech, "input") && nrow(tech@input) > 0)
    ic <- unique(as.character(tech@input$comm))
  unique(ic[!is.na(ic) & nzchar(ic)])
}

# Regions a technology spans (from its region-bearing data slots), so the caller
# can price it in one of them.
.levcost_tech_regions <- function(tech) {
  regs <- character(0)
  for (sl in methods::slotNames(tech)) {
    x <- tryCatch(methods::slot(tech, sl), error = function(e) NULL)
    if (sl == "region" && is.character(x)) regs <- c(regs, x)
    else if (is.data.frame(x) && "region" %in% names(x)) regs <- c(regs, as.character(x$region))
  }
  unique(regs[!is.na(regs) & nzchar(regs)])
}

# The LCOE mini-model is single-region; a kit technology may carry data for
# several regions. Subset every region-bearing slot to `region` (keeping
# region-agnostic NA rows) and pin the @region slot, so the mini-model declares
# exactly the one region it prices.
.levcost_subset_tech_region <- function(tech, region) {
  region <- region[1]
  for (sl in methods::slotNames(tech)) {
    x <- tryCatch(methods::slot(tech, sl), error = function(e) NULL)
    if (sl == "region" && is.character(x) && length(x) > 0) {
      methods::slot(tech, sl) <- region
    } else if (is.data.frame(x) && "region" %in% names(x) && nrow(x) > 0) {
      keep <- is.na(x$region) | as.character(x$region) == region
      methods::slot(tech, sl) <- x[keep, , drop = FALSE]
    }
  }
  # A cluster declares the regions it exists in (`@cluster$region`), so the
  # region subset above can leave the clustered slots naming a label that no
  # longer survives. Second pass, after the first has settled `@cluster`.
  cl <- tryCatch(methods::slot(tech, "cluster"), error = function(e) NULL)
  if (is.data.frame(cl) && "cluster" %in% names(cl)) {
    live <- unique(as.character(cl$cluster))
    live <- live[!is.na(live) & nzchar(live)]
    for (sl in methods::slotNames(tech)) {
      if (identical(sl, "cluster")) next
      x <- tryCatch(methods::slot(tech, sl), error = function(e) NULL)
      if (!is.data.frame(x) || !"cluster" %in% names(x) || nrow(x) == 0) next
      lab  <- as.character(x$cluster)
      keep <- is.na(lab) | !nzchar(lab) | lab %in% live
      methods::slot(tech, sl) <- x[keep, , drop = FALSE]
    }
  }
  tech
}

# The series with the value of its `@defVal` in the timeslices of its timeframe
# it gives no row for, so that they count in the annual mean.
#' @noRd
.levcost_fill_weather <- function(wobj, timeframes) {
  if (!inherits(wobj, "weather")) return(wobj)
  v <- .weather_gap_value(wobj)
  own <- if (length(wobj@timeframe)) as.character(timeframes[[wobj@timeframe[1]]])
  w <- as.data.frame(wobj@weather)
  if (is.null(v) || !length(own) || !nrow(w) || anyNA(w$timeslice) ||
      !all(w$timeslice %in% own)) return(wobj)
  by <- intersect(c("cluster", "wyear", "region", "year"), names(w))
  g <- split(seq_len(nrow(w)), do.call(paste, c(lapply(w[by], as.character), sep = "\r")))
  add <- lapply(g, function(i) {
    miss <- setdiff(own, w$timeslice[i])
    if (!length(miss)) return(NULL)
    d <- w[rep(i[1], length(miss)), , drop = FALSE]
    d$timeslice <- miss
    d$wval <- v
    d
  })
  wobj@weather <- dplyr::bind_rows(c(list(w), add))
  wobj
}

# Annual (share-weighted) capacity factor of a weather object, by region, year
# and -- when the profile is clustered -- resource cluster.
# `timeslice_share` (from the native calendar) supplies the per-timeslice weights; when
# absent a plain mean is used. Returns a data.frame(region, year, cluster, cf);
# `cluster` is NA for an unclustered profile.
#
# Grouping on the cluster is not cosmetic: a graded resource ships one series
# per grade in a single object, and averaging them gives every grade the same
# availability -- which is the one thing grading them was for.
.levcost_weather_annual_cf <- function(wobj, timeslice_share) {
  wd <- tryCatch(wobj@weather, error = function(e) NULL)
  if (is.null(wd) || nrow(wd) == 0 || !"wval" %in% names(wd))
    return(data.frame(region = character(), year = integer(),
                      cluster = character(), cf = numeric()))
  wcol <- NULL
  if (!is.null(timeslice_share) && "timeslice" %in% names(timeslice_share)) {
    wcol <- if ("share" %in% names(timeslice_share)) "share"
            else if ("weight" %in% names(timeslice_share)) "weight" else NULL
  }
  # NA-safe grouping key over region x year (weather year is often NA = all
  # years; `split()` on a factor would silently drop NA groups).
  agg_by <- function(df, wc) {
    yk  <- ifelse(is.na(df$year), "\rNA", as.character(df$year))
    ck  <- if ("cluster" %in% names(df))
             ifelse(is.na(df$cluster), "\rNA", as.character(df$cluster))
           else rep("\rNA", nrow(df))
    key <- paste(as.character(df$region), yk, ck, sep = "\r")
    do.call(rbind, lapply(split(df, key), function(d) {
      cf <- if (is.null(wc)) mean(d$wval) else sum(d$wval * d[[wc]]) / sum(d[[wc]])
      data.frame(region = d$region[1], year = d$year[1],
                 cluster = if ("cluster" %in% names(d))
                   as.character(d$cluster[1]) else NA_character_,
                 cf = cf,
                 stringsAsFactors = FALSE)
    }))
  }
  if (!is.null(wcol)) {
    m <- merge(wd, as.data.frame(timeslice_share)[, c("timeslice", wcol)], by = "timeslice")
    if (nrow(m) > 0) return(agg_by(m, wcol))
  }
  agg_by(wd, NULL)
}

# Collapse a technology's weather dependence to an annual availability factor.
# As in the model, the factor multiplies the declared availability: a side of
# @af is scaled by waf.<side> x annual CF (`fx` is both sides). The @weather slot is
# then cleared so the mini-model needs no weather object or sub-annual calendar.
# Can a process be priced on a collapsed ANNUAL timeframe?
#
# Annualization replaces the calendar with a single ANNUAL slice and rewrites
# each weather profile as one annual capacity factor. Three things make that
# substitution invalid rather than merely approximate:
#
#   * MORE THAN ONE weather factor on one process. `.levcost_weatherize_annual()`
#     scales `@af` by one annual factor per `@weather` row, and two of them
#     cannot be combined. Multiplying them does not help either: the
#     annual mean of a product is not the product of the annual means unless the
#     series are uncorrelated, so two factors have no single annual equivalent.
#   * A FACTOR ON ANYTHING BUT `waf.*`. An efficiency, a cost or another bound
#     (`wcinp2use`, `wvarom`, `wafs.up`) is not an annual availability.
#   * SUB-ANNUAL parameter rows. A row pinned to a named timeslice refers to a
#     slice the collapsed calendar no longer contains, so the model either fails
#     its domain check or silently drops the row.
#
# Returns the reasons, empty when the collapse is sound. `auto` falls back to the
# native timeframe on a non-empty result; an explicit `"ANNUAL"` declines.
#' @noRd
.levcost_annual_blockers <- function(techs) {
  if (!is.list(techs)) techs <- list(techs)
  multi <- FALSE
  sub   <- character()
  other <- character()
  for (t in techs) {
    if (methods::.hasSlot(t, "weather") && NROW(t@weather) > 1L) multi <- TRUE
    if (methods::.hasSlot(t, "weather") && NROW(t@weather) > 0L) {
      w <- t@weather
      set <- vapply(w, function(v) is.numeric(v) && any(!is.na(v)), logical(1))
      set <- grep("^w", names(w)[set], value = TRUE)
      other <- c(other, setdiff(set, c("waf.lo", "waf.up", "waf.fx")))
    }
    for (sl in methods::slotNames(t)) {
      if (sl == "weather") next
      d <- methods::slot(t, sl)
      if (!is.data.frame(d) || nrow(d) == 0) next
      for (k in intersect(c("timeslice", "slice"), names(d))) {
        v <- unique(as.character(d[[k]]))
        v <- v[!is.na(v) & nzchar(v) & v != "ANNUAL"]
        if (length(v) > 0)
          sub <- c(sub, paste0("@", sl, " (", paste(utils::head(v, 3),
                                                    collapse = ", "), ")"))
      }
    }
  }
  reasons <- character()
  if (multi)
    reasons <- c(reasons, paste0(
      "more than one @weather factor on a single process -- each would become ",
      "its own annual availability row and they collide, and the annual mean of ",
      "a product is not the product of the annual means"))
  if (length(other) > 0)
    reasons <- c(reasons, paste0(
      "a @weather factor on something else than the availability: ",
      paste(unique(other), collapse = ", ")))
  if (length(sub) > 0)
    reasons <- c(reasons, paste0(
      "sub-annual parameter rows the collapsed calendar would not contain: ",
      paste(unique(sub), collapse = "; ")))
  reasons
}

# ── Taxes and subsidies of `repo` ────────────────────────────────────────────

# The tax and subsidy objects of a `repo` argument (repository or list).
#' @noRd
.levcost_repo_levies <- function(repo) {
  objs <- if (inherits(repo, "repository")) repo@data else
    if (is.list(repo)) repo else list()
  Filter(function(o) inherits(o, "tax") || inherits(o, "subsidy"), objs)
}

.levcost_levy_table <- function(x) if (inherits(x, "tax")) "tax" else "subsidy"

# Regions a levy names, on the object or in its rate table.
#' @noRd
.levcost_levy_regions <- function(x) {
  r <- c(x@region, as.character(methods::slot(x, .levcost_levy_table(x))$region))
  unique(r[!is.na(r) & nzchar(r)])
}

# Emissions of the burnt inputs of `techs`, from the emission factors in
# `comms` (a named list of commodity objects).
#' @noRd
.levcost_emitted <- function(techs, comms) {
  burnt <- unique(unlist(lapply(techs, function(t) {
    if (!inherits(t, "technology") || !"combustion" %in% names(t@input)) return(NULL)
    t@input$comm[!is.na(t@input$combustion) & t@input$combustion != 0]
  })))
  unique(as.character(unlist(lapply(comms[intersect(burnt, names(comms))],
    function(o) o@emis$comm[!is.na(o@emis$emis) & o@emis$emis != 0]))))
}

# A levy naming, of the processes `procs`, those it targets; NULL when none, and
# unchanged when it targets no process.
#' @noRd
.levcost_levy_target <- function(x, procs, prov, class) {
  cls <- .levy_slot(x, "classes")
  cls <- cls[nzchar(cls)]
  if (length(cls) && !class %in% cls) return(NULL)
  if (!.levy_has_target(x)) return(x)
  f <- stats::setNames(lapply(.levy_target_slots, function(s) .levy_slot(x, s)),
                       .levy_target_slots)
  hit <- tryCatch(.target_filter(procs, prov, f, "levy"),
                  error = function(e) character())
  if (!length(hit)) return(NULL)
  for (s in .levy_filter_slots) methods::slot(x, s) <- character()
  x@process <- hit
  x
}

# The levies that reach the priced process, reduced to the mini-model: only the
# rates of `region`, the processes of `procs`, and commodities the process
# handles, emits, or that aggregate one of those. The mini-model's regions are
# stand-ins, so the kept rates carry no region.
#
# Returns `levies`, the names left `out`, and `comms`: the taxed commodities
# with the members of a taxed aggregate.
#' @noRd
.levcost_levies <- function(levies, techs, prov, region, flows, comms,
                            class = "technology") {
  none <- list(levies = list(), out = character(), comms = character())
  if (!length(levies)) return(none)
  procs <- vapply(techs, function(t) t@name, character(1), USE.NAMES = FALSE)
  members <- function(cm) if (is.null(comms[[cm]])) character() else
    as.character(comms[[cm]]@agg$comm)
  reach <- unique(c(flows, .levcost_emitted(techs, comms)))
  repeat {
    up <- names(comms)[vapply(names(comms), function(cm)
      any(members(cm) %in% reach), logical(1))]
    if (!length(setdiff(up, reach))) break
    reach <- union(reach, up)
  }
  one <- function(x) {
    tb <- .levcost_levy_table(x)
    .levy_validate(x, tb)
    x <- .levcost_levy_target(x, procs, prov, class)
    if (is.null(x)) return(NULL)
    if (length(x@region) && any(nzchar(x@region)) && !region %in% x@region)
      return(NULL)
    x@region <- character()
    if (methods::.hasSlot(x, "geoframe")) x@geoframe <- character()
    d <- as.data.frame(methods::slot(x, tb))
    if ("region" %in% names(d)) {
      d <- d[is.na(d$region) | d$region == region, , drop = FALSE]
      d$region <- rep(NA_character_, nrow(d))
    }
    if ("process" %in% names(d))
      d <- d[is.na(d$process) | d$process %in% procs, , drop = FALSE]
    # an activity or a capacity is levied without a commodity
    free <- Reduce(`|`, lapply(intersect(.levy_proc_only_cols, names(d)),
                               function(k) !is.na(d[[k]])), rep(FALSE, nrow(d)))
    if ("comm" %in% names(d) && any(!is.na(d$comm))) {
      d <- d[free | is.na(d$comm) | d$comm %in% reach, , drop = FALSE]
    } else {
      cm <- x@comm[nzchar(x@comm)]
      if (length(cm)) x@comm <- intersect(cm, reach)
      if (length(cm) && !length(x@comm)) {
        x@comm <- ""
        d <- d[free, , drop = FALSE]
      }
    }
    if (!nrow(d)) return(NULL)
    methods::slot(x, tb) <- d
    x
  }
  kept <- lapply(levies, one)
  gone <- vapply(kept, is.null, logical(1))
  out <- vapply(levies[gone], function(x) x@name, character(1), USE.NAMES = FALSE)
  kept <- kept[!gone]
  need <- unique(unlist(lapply(kept, function(x)
    c(x@comm, as.character(methods::slot(x, .levcost_levy_table(x))$comm)))))
  need <- intersect(need, reach)
  repeat {
    dn <- intersect(unlist(lapply(need, members)), reach)
    if (!length(setdiff(dn, need))) break
    need <- union(need, dn)
  }
  list(levies = kept, out = out, comms = need)
}

# Commodities of the mini-model with the taxed ones added: a commodity that
# only carries an emission has no limit on its balance (one process may remove
# more than it emits), and the fuels get back the factors of the taxed emissions.
#' @noRd
.levcost_levy_comms <- function(objs, need, comms, annual = TRUE) {
  if (!length(need)) return(objs)
  for (cm in setdiff(need, names(objs))) {
    o <- comms[[cm]]
    if (is.null(o)) o <- newCommodity(cm, timeframe = "ANNUAL")
    if (annual) o@timeframe <- "ANNUAL"
    o@geoframe <- character(0)
    o@limtype <- newCommodity(cm, limtype = "FREE")@limtype
    o@emis <- o@emis[0L, , drop = FALSE]
    o@agg <- o@agg[o@agg$comm %in% need, , drop = FALSE]
    objs[[cm]] <- o
  }
  for (cm in intersect(names(objs), names(comms))) {
    e <- comms[[cm]]@emis
    objs[[cm]]@emis <- e[e$comm %in% need, , drop = FALSE]
  }
  objs
}

# The levies of the processes `procs` alone, for a model that holds only them.
#' @noRd
.levcost_levies_of <- function(levies, procs) {
  Filter(Negate(is.null), lapply(levies, function(x) {
    if (!length(x@process)) return(x)
    x@process <- intersect(x@process, procs)
    if (length(x@process)) x
  }))
}

# The rest of a `repo`, as a list.
#' @noRd
.levcost_repo_rest <- function(repo) {
  if (is.null(repo)) return(NULL)
  objs <- if (inherits(repo, "repository")) repo@data else repo
  Filter(function(x) !inherits(x, "tax") && !inherits(x, "subsidy") &&
           !inherits(x, "costs"), objs)
}

# Commodities with a supply object in a repository, a model or a list.
#' @noRd
.levcost_supplied_comms <- function(x) {
  objs <- if (is.list(x) && !isS4(x)) x else if (is.null(x)) list() else
    getObjects(x, "supply")
  objs <- Filter(function(o) inherits(o, "supply"), objs)
  unique(unlist(lapply(objs, function(o) as.character(o@commodity))))
}

# The levies that reach the variant `object`, which they then name; `prov` is
# the provenance of the variants, without which only names are matched.
#' @noRd
.levcost_levies_named <- function(levies, object, prov, class) {
  Filter(Negate(is.null), lapply(levies, .levcost_levy_target,
                                 procs = object@name, prov = prov, class = class))
}

# What the buyer of an output pays is no cost of the process: a levy on the
# consumption (`inp`) of a commodity that is only sold is dropped, and one on its
# production (`out`) is charged on the processes `procs` alone, not on the slack
# that covers a slice they cannot serve.
#' @noRd
.levcost_levies_sold <- function(levies, procs, sold) {
  unlist(lapply(levies, function(x) {
    if (.levy_has_target(x) || !length(sold)) return(list(x))
    tb <- .levcost_levy_table(x)
    d <- as.data.frame(methods::slot(x, tb))
    if (!"comm" %in% names(d) || all(is.na(d$comm))) {
      cm <- x@comm[nzchar(x@comm)]
      if (!length(cm)) return(list(x))
      d <- merge(d[setdiff(names(d), "comm")], data.frame(comm = cm), by = NULL)
    }
    hit <- d$comm %in% sold
    if (!any(hit)) return(list(x))
    has <- function(d) rowSums(!is.na(d[intersect(
      c(.levy_comm_cols, .levy_proc_only_cols), names(d))])) > 0
    res <- list()
    if ("out" %in% names(d) && any(hit & !is.na(d$out))) {
      y <- x
      y@name <- paste0(x@name, "_out")
      y@process <- procs
      e <- d[hit & !is.na(d$out), , drop = FALSE]
      for (k in setdiff(intersect(c(.levy_comm_cols, .levy_proc_only_cols),
                                  names(e)), "out")) e[[k]] <- NA_real_
      methods::slot(y, tb) <- e
      res <- list(y)
      d$out[hit] <- NA_real_
    }
    if ("inp" %in% names(d)) d$inp[hit] <- NA_real_
    d <- d[has(d), , drop = FALSE]
    if (nrow(d)) {
      methods::slot(x, tb) <- d
      res <- c(list(x), res)
    }
    res
  }), recursive = FALSE)
}

# Yearly cost of `levies` (reduced to the process and to one region by
# `.levcost_levies()`) on the flows of a process. `flows` holds, by year,
#   inp, out    main commodities consumed and produced (comm, year, value)
#   ainp, emit  auxiliary commodities consumed; produced, with the emissions
#   buy         consumed commodities bought from a supply, which passes on a
#               levy on its output
#   targeted    FALSE when a levy naming processes does not reach the flows
# and a vector along `years` per activity or capacity column (`act`, `cap`, ...).
# A levy that names processes is charged on the main flows, one on a commodity
# on its totals and on those of its aggregates, as `eqTaxCost` does.
#
# Returns vectors along `years`: one named after each commodity a levy is
# charged on, a tax and a subsidy on it added up, and `tax` and `subsidy`
# (negative) for what is charged on the activity or the capacity.
#' @noRd
.levcost_levy_cost <- function(levies, flows, years, comms = list()) {
  res <- list(tax = rep(0, length(years)), subsidy = rep(0, length(years)))
  add <- function(k, v) res[[k]] <<- (res[[k]] %||% 0) + v
  none <- data.frame(comm = character(), year = integer(), value = numeric())
  tab <- function(...) do.call(rbind, c(list(none), lapply(
    Filter(function(d) !is.null(d) && nrow(d) > 0, flows[c(...)]),
    function(d) d[c("comm", "year", "value")])))
  qty <- function(d, cm) {
    d <- d[as.character(d$comm) == cm, , drop = FALSE]
    v <- tapply(d$value, factor(as.integer(d$year), levels = years), sum)
    v[is.na(v)] <- 0
    as.numeric(v)
  }
  made <- tab("out", "emit", "buy")
  used <- tab("inp", "ainp")
  net  <- rbind(tab("emit"), transform(tab("ainp"), value = -value))
  # production of a commodity, that of the members of an aggregate included
  parts <- function(cm, seen = character()) {
    a <- if (is.null(comms[[cm]])) NULL else comms[[cm]]@agg
    v <- rep(0, length(years))
    for (i in seq_len(NROW(a))) {
      k <- as.character(a$comm[i])
      if (k %in% seen || is.na(a$agg[i])) next
      v <- v + a$agg[i] * (qty(made, k) + parts(k, c(seen, cm)))
    }
    v
  }
  for (x in levies) {
    tb <- .levcost_levy_table(x)
    d <- as.data.frame(methods::slot(x, tb))
    target <- .levy_has_target(x)
    if ("timeslice" %in% names(d)) {
      by_slice <- !is.na(d$timeslice) & d$timeslice != "ANNUAL"
      if (any(by_slice))
        warning("levcost(): the rates of '", x@name, "' by timeslice are left out.",
                call. = FALSE)
      d <- d[!by_slice, , drop = FALSE]
    }
    own <- if ("comm" %in% names(d)) as.character(d$comm) else rep(NA_character_, nrow(d))
    slot_comm <- x@comm[nzchar(x@comm)]
    rate <- function(col, cm = NULL) {
      e <- d
      if (!is.null(cm)) {
        if (any(!is.na(own))) e <- d[is.na(own) | own == cm, , drop = FALSE]
        else if (length(slot_comm) && !cm %in% slot_comm) return(0)
      }
      .la_series(e, col, years, NA_character_, default = 0,
                 what = paste0("the levy '", x@name, "'"))
    }
    sgn <- if (tb == "tax") 1 else -1
    cost <- tryCatch({
      v <- list()
      for (col in intersect(c("inp", "out", "bal"), names(d))) {
        if (all(is.na(d[[col]])) || (target && isFALSE(flows$targeted))) next
        base <- if (target) tab(col) else switch(col, inp = used, out = made, bal = net)
        cms <- unique(c(own[!is.na(own)], if (all(is.na(own))) slot_comm))
        if (!length(cms)) cms <- unique(as.character(base$comm))
        for (cm in cms)
          v[[cm]] <- (v[[cm]] %||% 0) + rate(col, cm) *
            (qty(base, cm) + if (!target && col != "inp") parts(cm) else 0)
      }
      for (col in intersect(.levy_proc_only_cols, names(d)))
        if (!is.null(flows[[col]]) && any(!is.na(d[[col]])))
          v[[tb]] <- (v[[tb]] %||% 0) + rate(col) * flows[[col]]
      v
    }, levcost_analytic_unsupported = function(e) {
      warning("levcost(): '", x@name, "' is left out: ", conditionMessage(e),
              call. = FALSE)
      list()
    })
    for (k in names(cost)) add(k, sgn * cost[[k]])
  }
  res
}

# The component of each levy in the costs the solver reports by levy: the
# commodity it is charged on, or `NA` where it is charged on the activity or the
# capacity, on several commodities, or on both.
#' @noRd
.levcost_levy_comm <- function(levies) {
  out <- vapply(levies, function(x) {
    d <- as.data.frame(methods::slot(x, .levcost_levy_table(x)))
    used <- function(cols) any(vapply(intersect(cols, names(d)), function(k)
      any(!is.na(d[[k]])), logical(1)))
    cm <- if ("comm" %in% names(d)) as.character(d$comm) else character()
    cm <- unique(cm[!is.na(cm) & nzchar(cm)])
    if (!length(cm)) cm <- unique(x@comm[!is.na(x@comm) & nzchar(x@comm)])
    if (length(cm) == 1L && used(.levy_comm_cols) && !used(.levy_proc_only_cols)) cm else
      NA_character_
  }, character(1))
  stats::setNames(out, vapply(levies, function(x) x@name, character(1)))
}

# Add costs by component to a result of the storage and trade engines.
#' @noRd
.levcost_add_costs <- function(res, cost) {
  for (k in names(cost)) {
    if (all(cost[[k]] == 0)) next
    res$components[[k]] <- (res$components[[k]] %||% 0) + cost[[k]]
    res$total <- res$total + cost[[k]]
  }
  res
}

# Operational life, NA when none is declared.
#' @noRd
.levcost_olife <- function(object, region) {
  tryCatch(.la_lifespan(object, region)$olife,
           levcost_analytic_unsupported = function(e) NULL) %||% NA_real_
}

# 1 in the last year when the life of the last unit ends with the horizon,
# discounted to the year after, in which its capacity is phased out.
#' @noRd
.levcost_end_after <- function(ctx, region) {
  years <- ctx$hor_years
  out   <- rep(0, length(years))
  olife <- .levcost_olife(ctx$object, region)
  if (!is.finite(olife) || olife <= 0) return(out)
  built <- max(years[.levcost_built(years, ctx$object, region) == 1])
  after <- max(ctx$horizon@intervals$end) + 1
  if (built + olife <= after)
    out[length(out)] <- 1 / (1 + ctx$discount)^(after - max(years))
  out
}

# 1 in the years a unit is built when it is replaced at the end of its life.
#' @noRd
.levcost_built <- function(years, object, region) {
  olife <- .levcost_olife(object, region)
  k <- if (is.finite(olife) && olife > 0) floor((years - years[1]) / olife) else
    rep(0, length(years))
  as.numeric(!duplicated(k))
}

# A yearly series at the year the unit in operation was built.
#' @noRd
.levcost_at_build <- function(x, years, object, region) {
  b <- which(.levcost_built(years, object, region) == 1)
  x[b[findInterval(seq_along(years), b)]]
}

# Taxes and subsidies of a process in a solved scenario: the levies of its model
# on the solved flows, emissions and capacities, by year. `emission` is the cost
# of its emissions at the prices `emis_costs`.
#' @noRd
.levcost_scenario_levies <- function(scen, name, cls, years, sh = NULL, teff = 1,
                                     levies = TRUE, emis_costs = NULL,
                                     subsidy = NULL) {
  mod <- .scen_build_model(scen)
  lev <- if (isTRUE(levies)) c(getObjects(mod, "tax"), getObjects(mod, "subsidy"))
  ems <- .levcost_emis_taxes(emis_costs)
  if (!length(lev) && !length(ems) && !length(subsidy)) return(NULL)
  obj <- getObjects(mod, cls)[[name]]
  if (is.null(obj)) return(NULL)
  if (length(subsidy)) lev <- c(lev, .levcost_subsidy_shortcut(
    subsidy, .levcost_made_comms(obj), name))
  comms <- .levcost_comm_objects(mod)
  prov <- scen@modInp@sets$variant
  act <- if (is.null(sh)) name else sh$carrier
  # a variant that shares the activity of its base has no flows of its own
  base <- getObjects(mod, cls)[[act]] %||% obj
  .levcost_emis_known(emis_costs, list(base), comms, name)
  idx <- .LEVCOST_SCEN_VARS[[cls]]$index
  get <- function(v, own = FALSE) {
    d <- .levcost_scen_get(scen, v, idx, if (own) name else act)
    if (is.null(d) || !nrow(d)) return(NULL)
    if (own) as.data.frame(d) else as.data.frame(.levcost_share_of(d, sh))
  }
  aux <- function(d) {
    if (!is.null(d) && "acomm" %in% names(d)) d$comm <- d$acomm
    d
  }
  q <- switch(cls,
    technology = list(inp = get("vTechInp"), out = get("vTechOut"),
                      ainp = aux(get("vTechAInp")), emit = aux(get("vTechAOut")),
                      act = get("vTechAct"), cap = get("vTechCap", TRUE),
                      ncap = get("vTechNewCap", TRUE)),
    storage = list(inp = get("vStorageInp"), out = get("vStorageOut"),
                   ainp = aux(get("vStorageAInp")), emit = aux(get("vStorageAOut")),
                   stg.cap = get("vStorageStgCap", TRUE),
                   stg.ncap = get("vStorageStgNewCap", TRUE),
                   inp.cap = get("vStorageInpCap", TRUE),
                   inp.ncap = get("vStorageInpNewCap", TRUE),
                   out.cap = get("vStorageOutCap", TRUE),
                   out.ncap = get("vStorageOutNewCap", TRUE)),
    trade = {
      ir <- get("vTradeIr")
      list(inp = if (!is.null(ir)) transform(ir, region = src),
           out = if (!is.null(ir)) transform(ir, region = dst, value = value * teff),
           cap = get("vTradeCap", TRUE), ncap = get("vTradeNewCap", TRUE))
    })
  if (cls == "technology" && !is.null(q$inp)) {
    burn <- base@input[!is.na(base@input$combustion) & base@input$combustion != 0, ]
    for (i in seq_len(nrow(burn))) {
      em <- if (!is.null(comms[[burn$comm[i]]])) comms[[burn$comm[i]]]@emis
      for (k in seq_len(NROW(em))) {
        d <- q$inp[q$inp$comm == burn$comm[i], c("region", "comm", "year", "value")]
        if (!nrow(d)) next
        d$comm <- as.character(em$comm[k])
        d$value <- d$value * em$emis[k] * burn$combustion[i]
        q$emit <- rbind(q$emit[c("region", "comm", "year", "value")], d)
      }
    }
  }
  bought <- .levcost_supplied_comms(mod)
  q$buy <- do.call(rbind, lapply(
    if (cls == "trade") list() else Filter(Negate(is.null), q[c("inp", "ainp")]),
    function(d) d[d$comm %in% bought, c("region", "comm", "year", "value")]))
  regs <- if (cls == "trade") .lct_endpoints(obj) else
    unique(unlist(lapply(q, function(d) as.character(d$region))))
  flow_comms <- unique(unlist(lapply(q[c("inp", "out", "ainp", "emit")],
                                     function(d) as.character(d$comm))))
  aux_ir <- if (cls == "trade" && length(ems))
    list(ainp = aux(get("vTradeIrAInp")), emit = aux(get("vTradeIrAOut")))
  cost <- list(tax = rep(0, length(years)), subsidy = rep(0, length(years)))
  for (r in regs) {
    of <- function(x, cms) {
      if (!length(x)) return(list())
      .levcost_levies(x, list(obj), prov, r, cms, comms, class = cls)$levies
    }
    here <- of(if (length(lev)) .levcost_localize_levies(lev, r, mod), flow_comms)
    paid <- of(ems, unique(c(flow_comms, unlist(lapply(
      aux_ir, function(d) as.character(d$comm))))))
    if (!length(here) && !length(paid)) next
    by_region <- function(q) lapply(q, function(d) {
      if (is.null(d)) return(NULL)
      if ("region" %in% names(d)) d <- d[as.character(d$region) == r, , drop = FALSE]
      if ("comm" %in% names(d)) return(d)
      v <- tapply(d$value, factor(as.integer(d$year), levels = years), sum)
      v[is.na(v)] <- 0
      as.numeric(v)
    })
    f <- by_region(q)
    f$targeted <- cls != "trade"
    one <- .levcost_levy_cost(here, f, years, comms)
    for (k in names(one)) cost[[k]] <- (cost[[k]] %||% 0) + one[[k]]
    if (length(paid)) {
      one <- .levcost_levy_cost(
        paid, if (is.null(aux_ir)) f else by_region(aux_ir), years, comms)
      for (k in names(one)) cost[[k]] <- (cost[[k]] %||% 0) + one[[k]]
    }
  }
  cost
}

# Scale the availability `af` of a process by an annual weather factor.
#
# `cf`: region, year, cluster, cf (NA = any); `coef`: the waf coefficient of the
# sides `lo` and `up`, NA where the weather leaves the side alone. A side the
# process does not declare counts as 1; under a factor on both sides it takes
# the value of the declared one. `regions`: the regions of the process, one for
# an expanded cell, whose rows carry its own label.
#' @noRd
.levcost_scale_af <- function(af, cf, coef, regions = character()) {
  sides <- names(coef)[!is.na(coef)]
  both  <- length(sides) == 2L
  num   <- c("af.lo", "af.up", "af.fx")
  has   <- function(d, b) !is.na(d[[paste0("af.", b)]])
  if (nrow(af) > 0) {
    bound <- (("lo" %in% sides | has(af, "fx")) & (has(af, "lo") | has(af, "fx"))) |
      (("up" %in% sides | has(af, "fx")) & (has(af, "up") | has(af, "fx"))) |
      (both & (has(af, "lo") | has(af, "up")))
  } else {
    bound <- logical()
  }
  own  <- if (length(regions) == 1L) regions else character()
  fits <- function(a, w, also = character()) is.na(a) | is.na(w) | a == w | a %in% also
  first <- function(a, w) if (is.na(a)) w else a

  # years on both sides: put the two on the same ones
  yrs <- unique(stats::na.omit(cf$year))
  yaf <- unique(stats::na.omit(af$year[bound]))
  if (length(yrs) > 0 && length(yaf) > 0) {
    all_y <- sort(unique(c(yrs, yaf)))
    on_years <- function(d, cols) {
      key <- do.call(paste, c(lapply(d[setdiff(names(d), c("year", cols))], as.character),
                              lapply(d[cols], is.na), sep = "\r"))
      do.call(rbind, lapply(split(d, key), function(g) {
        if (anyNA(g$year)) return(g)
        out <- g[rep(1L, length(all_y)), , drop = FALSE]
        out$year <- all_y
        for (k in cols) if (!is.na(g[[k]][1])) {
          out[[k]] <- if (nrow(g) == 1L) g[[k]] else
            stats::approx(g$year, g[[k]], xout = all_y, rule = 2)$y
        }
        out
      }))
    }
    cf <- on_years(cf, "cf")
    af <- rbind(on_years(af[bound, , drop = FALSE], num), af[!bound, , drop = FALSE])
    bound <- seq_len(nrow(af)) <= nrow(af) - sum(!bound)
  }

  # with a factor on both sides, the only declared one stands for both
  if (both && any(bound) && !any(has(af, "fx")[bound])) {
    lo <- any(has(af, "lo")[bound])
    up <- any(has(af, "up")[bound])
    if (lo != up) {
      k <- if (lo) "af.lo" else "af.up"
      af$af.fx[bound] <- af[[k]][bound]
      af[[k]][bound] <- NA_real_
    }
  }

  out <- list()
  met <- logical(nrow(cf))
  for (i in seq_len(nrow(af))) {
    r <- af[i, , drop = FALSE]
    w <- if (bound[i]) which(fits(r$region, cf$region, own) & fits(r$year, cf$year) &
                               fits(r$cluster, cf$cluster)) else integer()
    if (length(w) == 0) {
      out[[length(out) + 1L]] <- r
      next
    }
    met[w] <- TRUE
    for (j in w) {
      n <- r
      n$region  <- first(r$region, cf$region[j])
      n$year    <- first(r$year, cf$year[j])
      n$cluster <- first(r$cluster, cf$cluster[j])
      k <- coef * cf$cf[j]
      k[is.na(k)] <- 1
      if (!is.na(r$af.fx) && !isTRUE(all.equal(k[["lo"]], k[["up"]]))) {
        n$af.lo <- r$af.fx
        n$af.up <- r$af.fx
        n$af.fx <- NA_real_
      }
      n$af.lo <- n$af.lo * k[["lo"]]
      n$af.up <- n$af.up * k[["up"]]
      n$af.fx <- n$af.fx * k[["up"]]
      out[[length(out) + 1L]] <- n
    }
  }
  # nothing declared where the weather applies: the factor is the bound
  for (j in which(!met)) {
    n <- af[NA_integer_, , drop = FALSE]
    n$region  <- cf$region[j]
    n$year    <- cf$year[j]
    n$cluster <- cf$cluster[j]
    k <- coef * cf$cf[j]
    if (both && isTRUE(all.equal(k[["lo"]], k[["up"]]))) n$af.fx <- k[["up"]] else {
      n$af.lo <- k[["lo"]]
      n$af.up <- k[["up"]]
    }
    out[[length(out) + 1L]] <- n
  }
  out <- do.call(rbind, out)
  rownames(out) <- NULL
  out
}

# `cluster`: the one grade this process IS, for an already-expanded cell. Such
# a cell carries no `@cluster` roster -- expansion resolved it -- so the grade
# cannot be read off the object, and without it every grade's CF would be
# written to the cell and the roster check would reject the cluster labels.
# Given it, the cell gets its own grade's CF as a plain, unkeyed availability.
.levcost_weatherize_annual <- function(tech, weather_objects, timeslice_share,
                                       cluster = NULL, verbose = TRUE) {
  wdf <- tech@weather
  if (nrow(wdf) == 0) return(tech)
  wmap <- list()
  for (w in weather_objects) if (isS4(w) && .hasSlot(w, "name")) wmap[[w@name]] <- w
  for (i in seq_len(nrow(wdf))) {
    wr    <- wdf[i, , drop = FALSE]
    wname <- as.character(wr$weather)
    wobj  <- wmap[[wname]]
    if (is.null(wobj)) {
      if (verbose) .emit("levcost(): no weather object '", wname,
                           "' for annual CF of '", tech@name, "'; skipping.")
      next
    }
    cf <- .levcost_weather_annual_cf(wobj, timeslice_share)
    if (nrow(cf) == 0) next
    # Keep only the grades this process declares. For an expanded cell
    # `@cluster` holds one label, so the cell gets its own grade's CF; for the
    # unexpanded parent every declared grade gets a row of its own. A cluster
    # named on the link row itself narrows it further.
    live <- if (is.data.frame(tech@cluster) && "cluster" %in% names(tech@cluster))
      unique(as.character(tech@cluster$cluster)) else character()
    if ("cluster" %in% names(wr) && !is.na(wr$cluster) &&
        nzchar(as.character(wr$cluster)))
      live <- as.character(wr$cluster)
    if (!is.null(cluster) && length(cluster) == 1L && !is.na(cluster) &&
        nzchar(as.character(cluster)))
      live <- as.character(cluster)
    live <- live[!is.na(live) & nzchar(live)]
    if (length(live) > 0 && any(!is.na(cf$cluster))) {
      cf <- cf[is.na(cf$cluster) | cf$cluster %in% live, , drop = FALSE]
      if (nrow(cf) == 0) next
    }
    waf <- function(b) {
      v <- wr[[paste0("waf.", b)]]
      if (is.null(v)) NA_real_ else as.numeric(v)
    }
    # the factor of each side; a bare link scales the upper one
    coef <- c(lo = waf("lo"), up = waf("up"))
    if (!is.na(waf("fx"))) coef[] <- waf("fx")
    if (all(is.na(coef))) coef[["up"]] <- 1
    # an expanded cell has no roster to validate a label against, so its grade
    # is carried by the object, not by a column
    if (!is.null(cluster)) cf$cluster <- NA_character_
    tech@af <- .levcost_scale_af(tech@af, cf, coef, regions = tech@region)
  }
  tech@weather <- tech@weather[0, , drop = FALSE]
  tech
}

# Bring a weather object DOWN to the region levcost is costing.
#
# A profile may be declared at a coarser region than the technology sits in --
# one adm1 series shared by its adm2 children (`mWeatherRegionAt`). The
# single-region mini-model levcost builds knows only the technology's own
# region, so subsetting to it would drop every row and the capacity factor
# would silently vanish: measured on a 2-child fixture, levcost came out
# 0.650514 with the profile at the parent against 0.867352 with a copy per
# child -- the same system, 33% apart, no warning.
#
# The values are identical whichever label they carry, so the nearest ancestor
# the weather serves is RELABELLED to `region`. Returns NULL when nothing
# resolves, leaving the caller's existing behaviour untouched.
#' @noRd
.levcost_localize_weather <- function(w, region, gs = NULL) {
  region <- region[1]
  if (!.hasSlot(w, "weather") || !is.data.frame(w@weather) ||
      nrow(w@weather) == 0 || !"region" %in% names(w@weather)) return(NULL)
  wr <- as.character(w@weather$region)
  if (any(is.na(wr) | wr == region)) return(NULL)   # already usable as-is
  if (is.null(gs) || !is_geoscale(gs)) return(NULL)

  h <- tryCatch(.geo_hierarchy(gs, region), error = function(e) NULL)
  if (is.null(h)) return(NULL)
  anc <- setdiff(as.character(h$region), region)
  cand <- intersect(unique(wr), anc)
  if (length(cand) == 0) return(NULL)
  if (length(cand) > 1) {                            # nearest = finest level
    cand <- cand[which.max(.geo_region_rank(h)[cand])]
  }
  keep <- wr == cand
  w@weather <- w@weather[keep, , drop = FALSE]
  w@weather$region <- region                         # relabel, values unchanged
  if (.hasSlot(w, "region") && is.character(w@region) && length(w@region) > 0)
    w@region <- region
  w
}

# A levy declared on a coarser region of the container's geoscale charges the
# regions inside it: name those of `regions` in its place.
#' @noRd
.levcost_localize_levies <- function(levies, regions, container) {
  if (!length(levies) || !length(regions)) return(levies)
  gs <- tryCatch(getGeoscale(container), error = function(e) NULL)
  if (is.null(gs) || !is_geoscale(gs)) return(levies)
  up <- lapply(regions, function(r) {
    h <- tryCatch(.geo_hierarchy(gs, r), error = function(e) NULL)
    setdiff(as.character(h$region), r)
  })
  if (!length(unlist(up))) return(levies)
  inside <- function(r) {
    k <- regions[vapply(up, function(a) r %in% a, logical(1))]
    if (length(k)) k else r
  }
  lapply(levies, function(x) {
    if (length(x@region)) x@region <- unique(unlist(lapply(x@region, inside)))
    tb <- .levcost_levy_table(x)
    d <- methods::slot(x, tb)
    if ("region" %in% names(d) && nrow(d)) {
      to <- lapply(as.character(d$region), inside)
      d <- d[rep(seq_len(nrow(d)), lengths(to)), , drop = FALSE]
      d$region <- unlist(to)
      rownames(d) <- NULL
      methods::slot(x, tb) <- d
    }
    x
  })
}

# Subset a weather object's @region slot and @weather table to a single region.
.levcost_subset_weather_region <- function(w, region) {
  region <- region[1]
  if (.hasSlot(w, "region") && is.character(w@region) && length(w@region) > 0)
    w@region <- region
  if (.hasSlot(w, "weather") && is.data.frame(w@weather) &&
      "region" %in% names(w@weather) && nrow(w@weather) > 0) {
    keep <- is.na(w@weather$region) | as.character(w@weather$region) == region
    w@weather <- w@weather[keep, , drop = FALSE]
  }
  w
}

# Shared LCOE for a technology named `name` inside a repository/model. Selects
# the related commodity, supply and weather objects from the container; if an
# input commodity has no supply, returns NULL with a message unless
# `autocomplete = TRUE` (which lets the mini-model add a zero-cost supply).

# `fuel_costs` was renamed; a call that still names it would lose its prices.
# `emis_costs` is `tax`, and is still taken under its old name.
#' @noRd
.levcost_retired <- function(args) {
  if ("fuel_costs" %in% names(args)) {
    stop("levcost(): `fuel_costs` is now `price`, e.g. price = c(GAS = 8).",
         call. = FALSE)
  }
  if ("emis_costs" %in% names(args)) {
    if ("tax" %in% names(args)) {
      stop("levcost(): `emis_costs` is now `tax`; give `tax` alone.", call. = FALSE)
    }
    message("levcost(): `emis_costs` is now `tax`, e.g. tax = c(CO2 = 50).")
    names(args)[names(args) == "emis_costs"] <- "tax"
  }
  invisible(args)
}

# `price` as a list named by commodity, one number or one per year each. Without
# names it is the price of `main`, the only input of the process `who`.
#' @noRd
.levcost_price_list <- function(price, main, who) {
  if (is.null(price) || !length(price)) return(list())
  nm <- names(price)
  if (is.null(nm) || !any(nzchar(nm))) {
    if (length(main) != 1L) {
      stop("levcost(): `price` needs names for '", who, "', which ",
           if (length(main)) paste0("takes ", paste(main, collapse = ", ")) else
             "has no input", ", e.g. price = c(", c(main, "GAS")[1], " = 8).",
           call. = FALSE)
    }
    price <- stats::setNames(list(unlist(price, use.names = FALSE)), main)
  }
  if (!all(nzchar(names(price))) || anyDuplicated(names(price))) {
    stop("levcost(): `price` needs one name for each commodity.", call. = FALSE)
  }
  price <- lapply(as.list(price), function(v) suppressWarnings(as.numeric(v)))
  bad <- !vapply(price, function(v) length(v) > 0L && all(is.finite(v)), logical(1))
  if (any(bad)) {
    stop("levcost(): `price` of ", paste(names(price)[bad], collapse = ", "),
         " is not a number.", call. = FALSE)
  }
  price
}

# The yearly price of a commodity in such a list, NULL if it is not there.
#' @noRd
.levcost_price_series <- function(price, cm, years) {
  v <- price[[cm]]
  if (is.null(v)) return(NULL)
  if (!length(v) %in% c(1L, length(years))) {
    stop("`price` must be one number, or one per year of the horizon (",
         length(years), ").", call. = FALSE)
  }
  rep_len(v, length(years))
}

# A supply of a commodity at a yearly price.
#' @noRd
.levcost_priced_supply <- function(cm, v, regions, years, base_year) {
  d <- if (length(unique(v)) == 1L) {
    data.frame(region = regions, year = as.integer(base_year), cost = v[[1]],
               stringsAsFactors = FALSE)
  } else {
    data.frame(region = rep(regions, each = length(years)),
               year = rep(as.integer(years), length(regions)),
               cost = rep(v, length(regions)), stringsAsFactors = FALSE)
  }
  newSupply(name = paste0("SUP_", cm), commodity = cm, region = regions, supply = d)
}

# Where the inputs `comms` of the process `name` come from in a repository or a
# model, without the objects named in `exclude`. A commodity another process
# makes has no price before the model is solved: it counts as free (`made`). One
# that is only bought costs what its cheapest supply or import does. An import
# is priced at the mean of its rows; a supply is kept as declared, unless its
# cost differs by cluster and `tiers` is FALSE. A source with clusters is as
# cheap as its cheapest one.
#' @noRd
.levcost_sources <- function(container, comms, name, exclude = NULL, tiers = TRUE) {
  objects <- function(cl) {
    x <- tryCatch(getObjects(container, cl), error = function(e) list())
    Filter(function(o) !o@name %in% exclude, x)
  }
  makers <- Filter(function(o) !identical(o@name, name),
                   c(objects("technology"), objects("storage")))
  made <- unlist(lapply(makers, function(o)
    setdiff(.levcost_products(o), .levcost_input_comms(o))))
  cost_of <- function(o) {
    supply <- inherits(o, "supply")
    d <- as.data.frame(if (supply) o@supply else o@import)
    d$value <- suppressWarnings(as.numeric(
      (if (supply) d$cost else d$price) %||% rep(NA_real_, nrow(d))))
    d <- d[is.finite(d$value), , drop = FALSE]
    # an import without a price is no offer, a supply without a cost is free
    if (!nrow(d)) return(if (supply) list(value = 0, one = TRUE, clusters = 1L))
    cl <- if ("cluster" %in% names(d)) as.character(d$cluster) else
      rep(NA_character_, nrow(d))
    v <- tapply(d$value, ifelse(is.na(cl), "", cl), mean)
    list(value = min(v), one = length(unique(d$value)) == 1L, clusters = length(v))
  }
  sources <- c(objects("supply"), objects("import"))
  out <- list(price = list(), supplies = list(), made = character(),
              used = character())
  for (cm in comms) {
    offers <- Filter(function(o) cm %in% as.character(o@commodity), sources)
    cost <- lapply(offers, cost_of)
    ok <- !vapply(cost, is.null, logical(1))
    offers <- offers[ok]
    cost <- cost[ok]
    k <- if (length(cost)) which.min(vapply(cost, `[[`, numeric(1), "value"))
    text <- if (length(k)) paste0(
      if (cost[[k]]$one) "" else "~", signif(cost[[k]]$value, 4),
      " (", offers[[k]]@name, ")")
    if (cm %in% made) {
      out$price[[cm]] <- 0
      out$made[cm] <- text %||% ""
    } else if (length(k)) {
      o <- offers[[k]]
      out$used[cm] <- text
      if (inherits(o, "supply") && (tiers || cost[[k]]$clusters == 1L)) {
        out$supplies[[cm]] <- o
      } else {
        out$price[[cm]] <- cost[[k]]$value
        if (inherits(o, "import") && .hasSlot(o, "weather") &&
            any(is.finite(o@weather[["wprice"]]))) {
          .say("levcost(): the price of import '", o@name, "' is taken without its ",
               "weather factor (`wprice`).")
        }
      }
    }
  }
  out
}

# What `.levcost_sources()` took from the container, and what it left out.
#' @noRd
.levcost_say_prices <- function(made, used, what) {
  if (length(used)) {
    .say("levcost(): input prices of the ", what, ": ",
         paste(names(used), used, collapse = ", "), ".")
  }
  if (length(made)) {
    offer <- made[nzchar(made)]
    .say("levcost(): ", paste(names(made), collapse = ", "), if (length(made) > 1L)
      " are" else " is", " made in the ", what, " and counted as free; ",
      "price = c(", names(made)[1], " = ...) adds the cost.",
      if (length(offer)) paste0(" Also offered: ",
                                paste(names(offer), offer, collapse = ", "), "."))
  }
}

# One un-vintaged instance of a technology: the selected cell (default the
# newest vintage / first cluster -- draw()'s defaults), with the cell's
# investment window and life kept. Used for single-instance analyses
# (cost frontiers, per-activity costs) where the variant fan is not needed.
# Returns the object unchanged when it has no variants.
#' @noRd
.levcost_instance <- function(object, vintage = NULL, cluster = NULL) {
  v <- .tech_variants(object)
  if (is.null(v)) return(object)
  cell <- .resolve_cell(v, vintage, cluster)
  .levcost_devintage(v$objects[[cell$index]], object@region)
}

# Auto-horizon for levcost mini-models. Starts at `base_year` (else the
# earliest declared vintage/window year, else the current year) and runs
# long enough for the LAST vintage to live out its olife -- a horizon that
# ends before a late vintage's investment window made that vintage price
# to zero via the backstop instead of erroring.
#' @noRd
.levcost_auto_horizon <- function(techs, base_year = NULL, verbose = TRUE) {
  if (!is.list(techs)) techs <- list(techs)
  olife_vals <- vapply(techs, function(t) {
    ol <- .lifespan_col(t, "olife")
    if (nrow(ol) == 0) NA_real_ else max(ol$olife, na.rm = TRUE)
  }, numeric(1))
  olife_val <- if (any(is.finite(olife_vals)))
    max(olife_vals, na.rm = TRUE) else NA_real_
  if (!is.finite(olife_val) || olife_val <= 0) {
    olife_val <- 20
    if (verbose) .emit("No olife found; using default horizon of 20 years.")
  }
  vin_years <- unlist(lapply(techs, function(t) {
    vt <- tryCatch(as.data.frame(t@vintage), error = function(e) NULL)
    if (!is.data.frame(vt) || nrow(vt) == 0) return(integer())
    unlist(lapply(intersect(c("vintage", "start", "end"), names(vt)),
                  function(cc) suppressWarnings(as.integer(vt[[cc]]))))
  }))
  vin_years <- vin_years[is.finite(vin_years)]
  by <- if (!is.null(base_year)) {
    as.integer(base_year)
  } else if (length(vin_years) > 0) {
    min(vin_years)
  } else {
    as.integer(format(Sys.Date(), "%Y"))
  }
  end_y <- max(by, if (length(vin_years) > 0) max(vin_years) else by) +
    as.integer(olife_val) - 1L
  hor_years <- seq(by, end_y)
  if (verbose)
    .emit("Auto-created horizon: ", min(hor_years), "–",
            max(hor_years), " (", length(hor_years),
            " years) from technology olife",
            if (length(vin_years) > 0) " and vintage windows" else "", ".")
  newHorizon(period = hor_years)
}
.levcost_container <- function(container, name, comm = NULL, autocomplete = FALSE,
                               price = NULL, exclude = NULL, verbose = TRUE,
                               classes = NULL, by_region = FALSE,
                               say_prices = isTRUE(verbose), ...) {
  what <- class(container)[1]
  if (say_prices && length(exclude)) {
    known <- unlist(lapply(c("supply", "import", "technology", "storage"),
      function(cl) names(tryCatch(getObjects(container, cl),
                                  error = function(e) list()))))
    unknown <- setdiff(exclude, known)
    if (length(unknown)) {
      .say("levcost(): nothing to exclude under ", paste(unknown, collapse = ", "),
           " in the ", what, ".")
    }
  }
  # No name: price every process the container holds that levcost() can price.
  # `classes` narrows it -- classes = "technology" is exactly the historical
  # single-class behaviour, one process at a time. Several names narrow it too.
  name <- unique(as.character(name))
  name <- name[!is.na(name) & nzchar(name)]
  if (length(name) != 1L) {
    procs <- .levcost_processes(container, classes)
    if (length(name)) {
      has <- vapply(procs, `[[`, character(1), "name")
      unknown <- setdiff(name, has)
      if (length(unknown)) {
        .say("levcost(): process(es) not found in the ", class(container)[1],
             ": ", paste(unknown, collapse = ", "), ".")
      }
      procs <- procs[order(match(has, name), na.last = NA)]
      if (!length(procs)) return(invisible(NULL))
    }
    if (!length(procs)) {
      .say("levcost(): the ", class(container)[1], " holds no ",
              "technology, storage or trade to price.")
      return(invisible(NULL))
    }
    if (length(price) && length(procs) > 1L && is.null(names(price))) {
      stop("levcost(): `price` of several processes needs names, ",
           "e.g. price = c(GAS = 8).", call. = FALSE)
    }
    skipped <- list()
    others  <- character()
    made <- used <- character()
    # A process is priced on those of `comm` it makes. Several are one product,
    # and every result is then counted in the unit of the first.
    if (length(comm) && !any(comm %in% unlist(lapply(procs, function(p)
      .levcost_products(p$object))))) {
      stop("levcost(): no process of the ", class(container)[1], " makes ",
           paste(comm, collapse = " or "), ".", call. = FALSE)
    }
    unit_f <- if (length(comm) > 1L) {
      objs <- .levcost_comm_objects(container)
      unit <- vapply(comm, function(cm) .levcost_unit_of(objs[[cm]]), character(1))
      .syscost_set_factor(comm, unit)
    }
    price_one <- function(p, mix = NULL, ...) {
      make <- comm
      if (length(comm)) {
        make <- intersect(comm, .levcost_products(p$object))
        if (!length(make)) {
          others <<- c(others, p$name)
          .levcost_unpriceable(p$name, p$class,
                               paste("does not make", paste(comm, collapse = " or ")))
          return(NULL)
        }
      }
      args <- list(...)
      if (identical(p$class, "technology")) {
        if (length(comm) > 1L) args$as_set <- TRUE
        if (setequal(names(mix), make)) args$mix <- mix
      }
      res <- do.call(.levcost_container, c(
        list(container, name = p$name, comm = make, autocomplete = autocomplete,
             price = price, exclude = exclude, verbose = verbose,
             classes = p$class, by_region = by_region, say_prices = FALSE), args))
      if (is.null(unit_f) || is.null(res) || is.na(unit[[1]])) return(res)
      .levcost_count_in(res, unit_f[[make[1]]], unit[[1]])
    }
    out <- lapply(procs, function(p)
      withCallingHandlers(
        tryCatch(price_one(p, ...),
                 error = function(e) {
                   warning("levcost(): ", p$class, " '", p$name, "' could not ",
                           "be priced: ", conditionMessage(e), call. = FALSE)
                   NULL
                 }),
        levcost_prices = function(cnd) {
          made[names(cnd$made)] <<- cnd$made
          used[names(cnd$used)] <<- cnd$used
        },
        levcost_unpriceable = function(cnd) {
          skipped[[p$name]] <<- data.frame(
            process = p$name, class = p$class,
            reason = conditionMessage(cnd), stringsAsFactors = FALSE)
        }))
    names(out) <- vapply(procs, `[[`, character(1), "name")
    if (say_prices) .levcost_say_prices(made, used, what)
    # Every process that produced nothing, with its reason where one was
    # signalled. The list is shorter than the container, and a caller that
    # cannot see the messages has to be told so.
    for (nm in names(out)[vapply(out, is.null, logical(1))]) {
      if (!is.null(skipped[[nm]])) next
      skipped[[nm]] <- data.frame(
        process = nm, class = procs[[match(nm, names(out))]]$class,
        reason = "not priced", stringsAsFactors = FALSE)
    }
    out <- Filter(Negate(is.null), out)
    # `by_region` makes each entry a per-region list; flatten to one level so
    # the result stays a plain `levcost_list`, keyed `<process>@<region>`
    if (isTRUE(by_region)) {
      flat <- list()
      for (nm in names(out)) {
        el <- out[[nm]]
        if (inherits(el, "levcost_list")) {
          for (r in names(el)) flat[[paste0(nm, "@", r)]] <- el[[r]]
        } else {
          flat[[nm]] <- el
        }
      }
      out <- flat
    }
    # `levcost_list` is the class the VARIANT path already returns, so its
    # print / autoplot / plot methods and report()'s handling of a multi-result
    # apply to this unchanged
    class(out) <- c("levcost_list", "list")
    if (length(skipped)) {
      up <- do.call(rbind, skipped)
      rownames(up) <- NULL
      attr(out, "unpriced") <- up
      up <- up[!up$process %in% others, , drop = FALSE]
      if (nrow(up)) warning(
              "levcost(): ", nrow(up), " of ", length(procs), " process(es) ",
              "could not be priced and are absent from the result: ",
              paste(utils::head(paste0(up$process, " -- ", up$reason), 3),
                    collapse = "; "),
              if (nrow(up) > 3) ", ..." else "",
              ". See attr(x, \"unpriced\"); `autocomplete = TRUE` prices an ",
              "unsupplied input at zero.", call. = FALSE)
    }
    return(out)
  }
  proc <- .levcost_find_process(container, name, classes)
  if (is.null(proc)) {
    .say("levcost(): process '", name, "' not found in the ",
            class(container)[1], ".")
    return(invisible(NULL))
  }
  tech <- proc$object
  cls  <- proc$class
  in_comms <- .levcost_input_comms(tech)
  moved <- if (identical(cls, "trade")) .levcost_products(tech)
  main <- moved %||% if (identical(cls, "storage"))
    c(in_comms, .levcost_products(tech))[1] else in_comms
  price <- .levcost_price_list(price, main, name)
  given <- names(price)
  inputs <- setdiff(unique(c(main, in_comms, .levcost_aux_comms(tech))), given)
  src <- .levcost_sources(container, inputs, name, exclude,
                          tiers = identical(cls, "technology"))
  price <- c(price, src$price)
  signalCondition(structure(
    list(message = "input prices", call = NULL, made = src$made, used = src$used),
    class = c("levcost_prices", "condition")))
  if (say_prices) .levcost_say_prices(src$made, src$used, what)
  missing  <- setdiff(in_comms, c(names(price), names(src$supplies)))
  if (length(missing) > 0 && !isTRUE(autocomplete)) {
    .say("levcost(): technology '", name, "' consumes commodity(ies) with no ",
            "supply in the ", class(container)[1], ": ",
            paste(missing, collapse = ", "), ".\n",
            "  Set autocomplete = TRUE to add zero-cost supplies, or pass e.g. ",
            "price = c(", missing[1], " = <price>).")
    .levcost_unpriceable(name, cls, paste0(
      "consumes with no supply: ", paste(missing, collapse = ", ")))
    return(invisible(NULL))
  }
  dots <- list(...)
  # the mini-model is single-region: pick one region the tech spans and subset
  # its data to it (a multi-region kit tech would otherwise reference regions the
  # mini-model has not declared, or mismatch demand rows)
  reg1 <- dots$region
  tr <- .levcost_tech_regions(tech)
  # `by_region`: one mini-model per region the process spans, rather than one
  # for its first region. A trade is excluded -- it spans two regions by
  # construction and is priced across both at once.
  if (isTRUE(by_region) && !identical(cls, "trade")) {
    rr <- if (is.null(reg1)) tr else intersect(as.character(reg1), tr)
    if (length(rr) > 1L) {
      return(.levcost_each_region(
        function(r) {
          d <- dots
          d$region <- r
          do.call(.levcost_container,
                  c(list(container = container, name = name, comm = comm,
                         autocomplete = autocomplete, price = price,
                         exclude = exclude, verbose = verbose, classes = classes,
                         by_region = FALSE, say_prices = FALSE), d))
        },
        rr, what = class(container)[1]))
    }
  }
  if (is.null(reg1)) {
    reg1 <- if (length(tr) > 0) tr[1] else NULL
  } else {
    # The container methods pass the WHOLE region set (a model hands over
    # `cfg@region`), so taking `reg1[1]` would price EVERY process as if it
    # lived in the container's first region. One that does not then has its
    # region-keyed rows -- invcost, fixom, ceff -- subset away below, and the
    # result is a levelized cost carrying fuel only: about 25x too cheap, with
    # no warning. Pick a region the process actually lives in.
    hit <- intersect(as.character(reg1), tr)
    reg1 <- if (length(hit) > 0) hit[1] else
      if (length(tr) > 0) tr[1] else reg1[1]
  }
  # A trade spans two regions by construction and its costs are charged in
  # BOTH; subsetting it to one would silently halve the capital charge.
  if (!is.null(reg1) && !identical(cls, "trade")) {
    tech <- .levcost_subset_tech_region(tech, reg1)
    dots$region <- reg1
  }
  # attach ONLY the weather object(s) this technology references (thermal techs
  # have an empty @weather slot and need none), region-subset to `reg1` so they
  # do not reference regions the single-region mini-model has not declared
  if (is.null(dots$weather)) {
    wneed <- tryCatch(unique(as.character(tech@weather$weather)), error = function(e) character(0))
    wneed <- wneed[!is.na(wneed) & nzchar(wneed)]
    if (length(wneed) > 0) {
      wall <- tryCatch(getObjects(container, "weather"), error = function(e) list())
      wsel <- wall[intersect(names(wall), wneed)]
      if (length(wsel) > 0) {
        if (!is.null(reg1)) {
          gs1 <- tryCatch(getGeoscale(container), error = function(e) NULL)
          wsel <- lapply(wsel, function(w) {
            loc <- .levcost_localize_weather(w, reg1, gs1)
            if (!is.null(loc)) loc else
              .levcost_subset_weather_region(w, region = reg1)
          })
        }
        dots$weather <- unname(wsel)
      }
    }
  }
  # the container's commodities + supplies become the levcost `repo`; of the
  # supplies of an input, the one it is priced at
  repo <- c(tryCatch(getObjects(container, "commodity"), error = function(e) list()),
            Filter(function(o) !any(as.character(o@commodity) %in% inputs),
                   tryCatch(getObjects(container, "supply"),
                            error = function(e) list())),
            unname(src$supplies))
  if (!isFALSE(dots$levies)) {
    lev <- c(tryCatch(getObjects(container, "tax"),     error = function(e) list()),
             tryCatch(getObjects(container, "subsidy"), error = function(e) list()))
    repo <- c(repo, .levcost_localize_levies(
      lev, if (identical(cls, "trade")) .lct_endpoints(tech) else dots$region,
      container))
  }
  uc <- tryCatch(getObjects(container, "costs"), error = function(e) list())
  repo <- c(repo, Filter(function(o)
    .LEVCOST_PROC_DIM[[cls]] %in% .variable_set[[o@variable]], uc))
  # container-priced processes cache under the CONTAINER's owning folder
  # (<scenario>/levcost/, models/<n>@<h8>/levcost/) unless redirected
  if (is.null(dots[["cache_dir"]])) {
    own <- .object_store_dir(container)
    if (!is.null(own)) dots$cache_dir <- fp(own, "levcost")
  }
  args <- c(list(comm = comm, repo = repo, price = if (length(price)) price,
                 verbose = verbose), dots)
  # a trade is priced across BOTH endpoints, so the single-region arguments the
  # technology path resolves above are meaningless to it
  if (identical(cls, "trade")) args$region <- NULL
  .levcost_with_cache(cls, tech, args, .levcost_driver(cls))
}

#' @rdname levcost
setMethod("levcost", "repository",
  function(object, comm, name, by_variant = FALSE, by_region = FALSE, ...) {
    comm_arg <- if (missing(comm)) NULL else comm
    name_arg <- if (missing(name)) NULL else name
    .levcost_retired(list(...))
    if (!isFALSE(list(...)$verbose)) .levcost_say_costs(getObjects(object, "costs"))
    res <- .levcost_container(object, name = name_arg, comm = comm_arg,
                              by_region = by_region, ...)
    if (isFALSE(by_variant) || inherits(res, "levcost_list")) res else
      .levcost_by_variant(res, by_variant)
  })

# The scalar rate a levelised cost is annuitised at: the cost of CAPITAL, not
# the social discount rate. Levelised cost answers "what must this unit earn per
# year to repay its investor", which is a financing question; `sdr` prices the
# system's cost stream to society and has no business here.
.levcost_model_discount <- function(cfg, default = 0.05) {
  d <- tryCatch(cfg@discount, error = function(e) NULL)
  if (is.null(d) || !is.data.frame(d) || nrow(d) == 0) return(default)
  if (!"wacc" %in% names(d)) return(default)
  v <- suppressWarnings(as.numeric(d[["wacc"]]))
  v <- v[is.finite(v) & v > 0]
  if (length(v) > 0) mean(v) else default
}

#' @rdname levcost
setMethod("levcost", "model",
          function(object, comm, name, by_variant = FALSE, by_region = FALSE, ...) {
  comm_arg <- if (missing(comm)) NULL else comm
  name_arg <- if (missing(name)) NULL else name
  cfg  <- object@config
  dots <- .levcost_retired(list(...))
  if (!isFALSE(dots$verbose)) .levcost_say_costs(getObjects(object, "costs"))
  # take calendar / region / horizon / discount from the model unless overridden
  cal <- if (!is.null(dots$calendar)) dots$calendar else {
    x <- tryCatch(cfg@calendar, error = function(e) NULL)
    if (!is.null(x) && length(x@timeframe_rank) > 1) x else NULL
  }
  reg <- if (!is.null(dots$region)) dots$region else {
    x <- tryCatch(cfg@region, error = function(e) NULL)
    if (length(x) > 0) x else NULL      # all model regions (mini-model declares them)
  }
  hor <- if (!is.null(dots$horizon)) dots$horizon else {
    x <- tryCatch(cfg@horizon, error = function(e) NULL)
    if (!is.null(x) && nrow(x@intervals) > 0) x else NULL
  }
  disc <- if (!is.null(dots$discount)) dots$discount else .levcost_model_discount(cfg)
  dots$calendar <- dots$region <- dots$horizon <- dots$discount <- NULL
  res <- do.call(.levcost_container,
                 c(list(object, name = name_arg, comm = comm_arg,
                        calendar = cal, region = reg, horizon = hor,
                        discount = disc, by_region = by_region), dots))
  if (isFALSE(by_variant) || inherits(res, "levcost_list")) res else
    .levcost_by_variant(res, by_variant)
})

#' @rdname levcost
setMethod("levcost", "scenario", function(object, comm, name, ...) {
  dots <- .levcost_retired(list(...))
  ante <- intersect(c("price", "exclude"), names(dots))
  if (length(ante)) {
    if (!isFALSE(dots$verbose)) {
      .say("levcost(): `", paste(ante, collapse = "`, `"), "` is not used for a ",
           "solved scenario, which pays its own prices.")
    }
    dots[ante] <- NULL
  }
  if (missing(name) || !length(name) || !any(nzchar(as.character(name)))) {
    dots$by_variant <- NULL
    return(do.call(.levcost_system_cached,
                   c(list(object, comm = if (missing(comm)) NULL else comm), dots)))
  }
  by_variant <- if (is.null(dots$by_variant)) FALSE else dots$by_variant
  dots$by_variant <- NULL
  res <- do.call(.levcost_scenario,
                 c(list(object, name = name,
                        comm = if (missing(comm)) NULL else comm), dots))
  # same contract as the object path: TRUE / "npv" / "components" reduce a
  # multi-variant result to its tidy table, anything else returns the object
  if (isFALSE(by_variant) || !inherits(res, "levcost_variants")) res else
    .levcost_by_variant(res, by_variant)
})

# Fuel cost of a process in a solved scenario: sum over inputs of
# vTechInp[tech, comm] x what the scenario paid for the commodity, by year.
# Which solved variables carry a class's output and costs, and which index
# column names the process. Everything class-specific about pricing a SOLVED
# scenario lives here; `.levcost_scenario()` below is otherwise class-agnostic.
#
# `deliver_eff` matters for trade only: `vTradeIr` is what LEAVES the sending
# region, so what arrives is `vTradeIr * teff`. `vStorageOut` and `vTechOut` are
# already post-efficiency.
.LEVCOST_SCEN_VARS <- list(
  technology = list(index = "tech",  out = "vTechOut",
                    eac = "vTechEac", fixom = "vTechFixom",
                    varom = "vTechVarom", inp = "vTechInp"),
  storage    = list(index = "stg",   out = "vStorageOut",
                    eac = "vStorageEac", fixom = "vStorageFixom",
                    varom = "vStorageVarom", inp = "vStorageInp"),
  trade      = list(index = "trade", out = "vTradeIr",
                    eac = "vTradeEac", fixom = "vTradeFixom",
                    varom = NULL, inp = NULL)
)

# The class of a named process in a solved scenario's model.
.levcost_scen_class <- function(scen, name) {
  mdl <- tryCatch(.scen_build_model(scen), error = function(e) NULL)
  if (is.null(mdl)) return(NULL)
  for (cl in .LEVCOST_CLASSES) {
    objs <- tryCatch(getObjects(mdl, cl), error = function(e) list())
    if (name %in% names(objs)) return(cl)
  }
  NULL
}

.levcost_scenario_fuel <- function(scen, name, cls = "technology") {
  vars <- .LEVCOST_SCEN_VARS[[cls]]
  if (is.null(vars) || is.null(vars$inp))
    return(setNames(numeric(0), character(0)))
  inp <- .levcost_scen_get(scen, vars$inp, vars$index, name)
  .levcost_scenario_fuel_(inp, scen)
}

# One solved variable as an annual data.frame, filtered to the named process by
# whichever index column its class uses.
# The part of its base's activity a capacity variant stands for: its weighted
# capacity over the group's, per region and year. NULL for any other process.
# The capacity is the discharger's for a storage; a trade's has no region.
.levcost_shared <- function(scen, name, cls = "technology") {
  pv <- tryCatch(scen@modInp@sets$variant, error = function(e) NULL)
  if (is.null(pv) || !"carrier" %in% names(pv)) return(NULL)
  i <- match(name, pv$name)
  if (is.na(i) || is.na(pv$carrier[i])) return(NULL)
  grp <- pv[pv$carrier %in% pv$carrier[i], , drop = FALSE]
  key <- c(technology = "tech", storage = "stg", trade = "trade")[[cls]]
  var <- c(technology = "vTechCap", storage = "vStorageOutCap", trade = "vTradeCap")[[cls]]
  args <- list(scen, var, merge = TRUE, process = FALSE)
  args[[key]] <- as.character(grp$name)
  cap <- tryCatch(do.call(getData, args), error = function(e) NULL)
  if (is.null(cap) || !nrow(cap)) return(NULL)
  by <- intersect(c("region", "year"), names(cap))
  cap$w <- cap$value * grp$weight[match(cap[[key]], grp$name)]
  tot <- stats::aggregate(cap["w"], cap[by], sum)
  own <- cap[cap[[key]] == name, c(by, "w"), drop = FALSE]
  m <- merge(own, tot, by = by, suffixes = c("", ".tot"))
  m$share <- ifelse(m$w.tot > 0, m$w / m$w.tot, 0)
  list(carrier = as.character(pv$carrier[i]), share = m[, c(by, "share")])
}

# The rows of a base's variable scaled to a variant's share of it.
.levcost_share_of <- function(df, sh) {
  if (is.null(sh) || is.null(df) || !nrow(df)) return(df)
  by <- intersect(c("region", "year"), names(sh$share))
  tag <- function(d) do.call(paste, unname(as.list(d[by])))
  k <- sh$share$share[match(tag(df), tag(sh$share))]
  k[is.na(k)] <- 0
  df$value <- df$value * k
  df
}

.levcost_scen_get <- function(scen, var, index, name) {
  if (is.null(var)) return(NULL)
  args <- list(scen, var, merge = TRUE, process = FALSE, timeframe = "lowest")
  args[[index]] <- name
  tryCatch(do.call(getData, args), error = function(e) NULL)
}

.levcost_scenario_fuel_ <- function(inp, scen) {
  if (is.null(inp) || !nrow(inp)) return(setNames(numeric(0), character(0)))
  price <- .levcost_paid_prices(scen, unique(as.character(inp$comm)))
  key <- paste(inp$comm, as.integer(as.character(inp$year)))
  pr <- unname(price[key])
  pr[is.na(pr)] <- 0
  a <- aggregate(inp$value * pr, list(year = as.integer(as.character(inp$year))),
                 sum, na.rm = TRUE)
  setNames(a$x, as.character(a$year))
}

# What a unit of each commodity cost the solved scenario, named "<comm> <year>":
# the cost of its supplies and imports over all that was supplied, imported and
# made, in all regions. A commodity nobody was paid for is left out.
#' @noRd
.levcost_paid_prices <- function(scen, comms) {
  annual <- function(var, comm = NULL) {
    args <- list(scen, var, merge = TRUE, process = TRUE, timeframe = "lowest",
                 wyear = "mean")
    if (!is.null(comm)) args$comm <- comm
    d <- tryCatch(as.data.frame(do.call(getData, args)), error = function(e) NULL)
    if (is.null(d) || !nrow(d)) NULL else d
  }
  total <- function(d) {
    if (is.null(d)) return(numeric(0))
    v <- tapply(d$value, paste(d$comm, as.integer(as.character(d$year))), sum)
    setNames(as.numeric(v), names(v))
  }
  products <- .syscost_products(scen)
  paid <- do.call(rbind, lapply(c("vSupCost", "vImportRowCost"), function(v) {
    d <- annual(v)
    if (is.null(d)) return(NULL)
    d$comm <- products$comm[match(as.character(d$process), products$process)]
    d[d$comm %in% comms & d$value != 0, c("comm", "year", "value"), drop = FALSE]
  }))
  if (is.null(paid) || !nrow(paid)) return(numeric(0))
  paid <- total(paid)
  bought <- unique(sub(" [^ ]*$", "", names(paid)))
  qty <- do.call(rbind, lapply(
    c("vSupOut", "vImportRow", "vTechOut", "vTechAOut"), function(v) {
      d <- annual(v, bought)
      if (is.null(d)) NULL else d[c("comm", "year", "value")]
    }))
  qty <- total(qty)[names(paid)]
  ok <- is.finite(qty) & qty > 0
  setNames(paid[ok] / qty[ok], names(paid)[ok])
}

# A scenario holds EXPANDED processes (`EWIN_VIN2035_CL01`), while the name a
# caller knows is usually the base one `getVariants()` reports. Resolve each
# given name to the processes it stands for: itself when the scenario declares
# it, otherwise every variant of that base. An unknown name is passed through so
# the caller gets the "not a technology ..." message rather than silence.
#' @noRd
.levcost_scen_names <- function(scen, name) {
  prov <- tryCatch(getVariants(scen), error = function(e) NULL)
  shared <- tryCatch(getVariants(scen, base_process = TRUE), error = function(e) NULL)
  unlist(lapply(as.character(name), function(nm) {
    # a declared name whose variants share an activity is itself a process of
    # the scenario, the one that carries it: the name still means the variants
    is_base <- !is.null(shared) && any(shared$role %in% "base" & shared$name == nm &
                                         shared$base == nm)
    if (!is_base && !is.null(.levcost_scen_class(scen, nm))) return(nm)
    if (is.null(prov) || !NROW(prov)) return(nm)
    v <- prov$name[!is.na(prov$base) & prov$base == nm]
    if (length(v)) v else nm
  }), use.names = FALSE)
}

# Ex-post levelized cost of a process in a SOLVED scenario: the discounted sum of
# the process's own costs (annualised investment `vTechEac`, `vTechFixom`,
# `vTechVarom`, plus attributed fuel cost) divided by its discounted output.
# The identity of the solution a scenario holds: its active run, when that run
# was solved and what it found. A second solve changes it, which is what
# retires an ex-post result cached under the first.
#' @noRd
.levcost_scen_run_id <- function(scen) {
  rr <- tryCatch(as.data.frame(scenario_runs(scen)), error = function(e) NULL)
  if (is.null(rr) || !nrow(rr) || !"active" %in% names(rr)) return(NULL)
  a <- rr[which(rr$active)[1], , drop = FALSE]
  if (!nrow(a) || is.na(a$run[1])) return(NULL)
  lapply(a[intersect(c("run", "started", "objective", "status"), names(a))],
         function(v) as.character(v[1]))
}

# Ex-post pricing, cached in the scenario's own `levcost/` folder: one entry
# per process, keyed on the active run and the arguments. A scenario with no
# folder, or one whose run cannot be identified, is priced without a cache.
#' @noRd
.levcost_scenario <- function(scen, name, comm = NULL, discount = NULL,
                              base_year = NULL, verbose = TRUE, ...) {
  dots <- list(...)
  compute <- function(nm = name) {
    do.call(.levcost_scenario_compute, c(
      list(scen, name = nm, comm = comm, discount = discount,
           base_year = base_year, verbose = verbose), dots))
  }
  if (is.null(name) || !length(name) || !any(nzchar(as.character(name)))) {
    return(compute())
  }
  nms <- unique(.levcost_scen_names(scen, name))
  if (length(nms) != 1L) return(compute())   # each name comes back through here

  own <- .object_store_dir(scen)
  run_id <- if (isFALSE(dots[["cache"]]) || is.null(own)) NULL else
    .levcost_scen_run_id(scen)
  dots <- dots[setdiff(names(dots), .levcost_cache_args)]
  if (is.null(run_id)) return(compute(nms))

  dir <- .levcost_cache_dir(scen, list(...)[["cache_dir"]])
  key <- rlang::hash(list(engine = "levcost/scenario", ver = 6L, run = run_id,
                          process = nms, comm = comm, discount = discount,
                          base_year = base_year,
                          args = if (length(dots)) dots[order(names(dots))]
                                 else list()))
  if (!isTRUE(list(...)[["force"]])) {
    hit <- .levcost_cache_read(dir, nms, key, verbose = FALSE)
    if (!is.null(hit)) return(hit)
  }
  res <- compute(nms)
  if (inherits(res, "levcost")) {
    .levcost_cache_write(dir, nms, key, res, class = "scenario",
                         method = "ex-post")
  }
  res
}

.levcost_scenario_compute <- function(scen, name, comm = NULL, discount = NULL,
                              base_year = NULL, verbose = TRUE, levies = TRUE,
                              tax = NULL, subsidy = NULL, ...) {
  if (is.null(name) || !length(name) || !any(nzchar(as.character(name)))) {
    .say("levcost(): please give the process `name = ` to price."); return(invisible(NULL))
  }

  # One call may name several processes, or one base that expands into many.
  # Price each and bundle them exactly as the declared-object path does, so
  # `autoplot()`, `by_variant = ` and the report plumbing see one shape.
  nms <- unique(.levcost_scen_names(scen, name))
  if (length(nms) > 1L) {
    # A variant the solver never built has no output to divide by, which is not
    # an error here -- it is the usual case for the grades that lost. Report
    # them once, rather than one message per variant.
    per_variant <- .quiet(lapply(nms, function(nm)
      .levcost_scenario(scen, name = nm, comm = comm, discount = discount,
                        base_year = base_year, verbose = FALSE,
                        levies = levies, tax = tax, subsidy = subsidy, ...)))
    names(per_variant) <- nms
    per_variant <- Filter(function(x) inherits(x, "levcost"), per_variant)
    skipped <- setdiff(nms, names(per_variant))
    if (length(skipped) && isTRUE(verbose)) {
      .say("levcost(): ", length(skipped), " of ", length(nms),
              " variant(s) were not priced -- no output in the solved ",
              "scenario: ", paste(utils::head(skipped, 5), collapse = ", "),
              if (length(skipped) > 5) ", ..." else "")
    }
    if (!length(per_variant)) return(invisible(NULL))
    if (length(per_variant) == 1L) return(per_variant[[1]])
    prov <- tryCatch(getVariants(scen), error = function(e) NULL)
    bases <- if (is.null(prov)) character(0) else
      unique(prov$base[match(names(per_variant), prov$name)])
    bases <- bases[!is.na(bases)]
    if (length(bases) == 1L && !is.null(prov)) {
      return(.levcost_variants_object(per_variant, prov, bases))
    }
    # several unrelated processes: a plain list, since `levcost_variants`
    # describes the variants of ONE base
    class(per_variant) <- c("levcost_list", "list")
    return(per_variant)
  }
  name <- nms[[1L]]
  # `@stage`, not the number of variables: `modOut` pre-populates one empty
  # `variable` per declared variable, so a failed solve has as many as a good one.
  if (!isTRUE(scen@status$interpolated) ||
      is.null(tryCatch(scen@modOut, error = function(e) NULL)) ||
      !identical(scen@modOut@stage, "solved")) {
    .say("levcost(): the scenario is not solved -- solve it first."); return(invisible(NULL))
  }
  cls <- .levcost_scen_class(scen, name)
  if (is.null(cls)) {
    .say("levcost(): process '", name, "' is not a technology, storage or ",
            "trade in the scenario's model."); return(invisible(NULL))
  }
  vars <- .LEVCOST_SCEN_VARS[[cls]]
  # a capacity variant has no activity of its own: its output, variable cost
  # and fuel are its share of the base's, by weighted capacity
  sh <- .levcost_shared(scen, name, cls)
  act <- if (is.null(sh)) name else sh$carrier
  out_all <- .levcost_share_of(.levcost_scen_get(scen, vars$out, vars$index, act), sh)
  if (NROW(out_all) && !is.null(sh)) out_all <- out_all[out_all$value != 0, , drop = FALSE]
  if (is.null(out_all) || !nrow(out_all)) {
    .say("levcost(): process '", name, "' has no output in the solved scenario."); return(invisible(NULL))
  }
  # `vTradeIr` is what LEAVES the sending region; what arrives -- the thing a
  # levelized cost is per unit OF -- is that times the route's efficiency.
  if (identical(cls, "trade")) {
    teff <- tryCatch({
      td <- getObjects(.scen_build_model(scen), "trade")[[act]]@trade
      if (NROW(td) && "teff" %in% names(td)) {
        v <- unique(stats::na.omit(as.numeric(td$teff)))
        if (length(v) == 1L) v else 1
      } else 1
    }, error = function(e) 1)
    out_all$value <- out_all$value * teff
  }
  if (!is.null(comm)) out_all <- out_all[as.character(out_all$comm) %in% comm, , drop = FALSE]
  if (!nrow(out_all)) {
    .say("levcost(): process '", name, "' does not make ",
         paste(comm, collapse = " or "), "."); return(invisible(NULL))
  }
  # several products are counted in the unit of the first
  made <- unique(as.character(out_all$comm))
  if (!is.null(comm)) made <- intersect(comm, made)
  units <- .levcost_scen_units(scen, name, cls, made)
  if (length(made) > 1L) {
    u <- .syscost_comm_units(scen, made)
    f <- if (!is.null(comm)) .syscost_set_factor(made, u) else
      stats::setNames(.syscost_factor(u, u[[1]]), made)
    if (!anyNA(f)) {
      out_all$value <- out_all$value * f[as.character(out_all$comm)]
      if (!is.na(u[[1]])) units$activity <- u[[1]]
    }
  }
  ms <- suppressWarnings(as.integer(scen@modInp@sets$year))
  ms <- ms[is.finite(ms)]; if (!length(ms)) ms <- sort(unique(as.integer(out_all$year)))
  if (is.null(base_year)) base_year <- min(ms)
  if (is.null(discount)) discount <- .levcost_model_discount(scen@settings)

  by_year <- function(df) {
    if (is.null(df) || !nrow(df)) return(setNames(numeric(0), character(0)))
    a <- aggregate(df$value, list(year = as.integer(df$year)), sum, na.rm = TRUE)
    setNames(a$x, as.character(a$year))
  }
  gy <- function(v) by_year(.levcost_scen_get(scen, v, vars$index, name))
  eac <- gy(vars$eac); fixom <- gy(vars$fixom)
  varom <- by_year(.levcost_share_of(.levcost_scen_get(scen, vars$varom, vars$index, act), sh))
  fuel <- if (is.null(sh)) .levcost_scenario_fuel(scen, name, cls) else
    .levcost_scenario_fuel_(
      .levcost_share_of(.levcost_scen_get(scen, vars$inp, vars$index, act), sh), scen)
  out  <- by_year(out_all)

  yrs <- sort(unique(as.integer(c(names(eac), names(fixom), names(varom),
                                  names(fuel), names(out)))))
  pick <- function(v, y) { x <- v[as.character(y)]; x[is.na(x)] <- 0; unname(x) }
  comp <- data.frame(
    year  = yrs,
    eac   = pick(eac, yrs),   fixom = pick(fixom, yrs),
    varom = pick(varom, yrs), fuel  = pick(fuel, yrs),
    output = pick(out, yrs), stringsAsFactors = FALSE)
  comp$total <- comp$eac + comp$fixom + comp$varom + comp$fuel
  cmps <- c(eac = "eac", fixom = "fixom", varom = "varom", input = "fuel")
  lev <- .levcost_scenario_levies(
    scen, name, cls, yrs, sh, teff = if (identical(cls, "trade")) teff else 1,
    levies = levies, emis_costs = tax, subsidy = subsidy)
  uc <- .user_cost_rows(scen)
  if (isTRUE(verbose)) .levcost_say_costs(getObjects(scen, "costs"))
  uc <- rbind(uc[uc$process %in% name, ],
              if (!is.null(sh)) .levcost_share_of(uc[uc$process %in% act, ], sh))
  if (nrow(uc)) lev$user <- pick(by_year(uc), yrs)
  for (k in names(lev)) {
    if (all(lev[[k]] == 0)) next
    comp[[k]] <- lev[[k]]
    comp$total <- comp$total + lev[[k]]
    cmps[[k]] <- k
  }
  disc <- (1 + discount)^(comp$year - base_year)
  npv_cost <- sum(comp$total / disc)
  npv_out  <- sum(comp$output / disc)
  lcoe_npv <- if (is.finite(npv_out) && npv_out > 0) npv_cost / npv_out else NA_real_

  comp$levcost <- ifelse(comp$output > 0, comp$total / comp$output, NA_real_)
  # component name "input" matches the technology levcost / autoplot convention
  breakdown <- data.frame(
    year = rep(comp$year, length(cmps)),
    component = rep(names(cmps), each = nrow(comp)),
    value = unlist(comp[cmps], use.names = FALSE), stringsAsFactors = FALSE)
  bd_npv <- aggregate(value ~ component,
    transform(breakdown, value = value / rep((1 + discount)^(comp$year - base_year),
                                              length(cmps))),
    sum)
  bd_npv$value <- bd_npv$value / npv_out
  # the yearly breakdown per unit of the year's output, as the levelized cost
  # of the year is; the totals are in `cost_yearly`
  breakdown$value <- breakdown$value /
    rep(ifelse(comp$output > 0, comp$output, NA_real_), length(cmps))

  structure(list(
    levcost = data.frame(tech = name, comm = paste(made, collapse = "+"),
                         year = comp$year, levcost = comp$levcost, stringsAsFactors = FALSE),
    levcost_npv = setNames(lcoe_npv, name),
    cost_breakdown = breakdown, cost_breakdown_npv = bd_npv,
    cost_yearly = comp,
    units = units,
    scenario = scen), class = "levcost")
}

# ── tech_share_frontier ─────────────────────────────────────────────────────────
# Standalone helper: extract feasible share ranges for ALL grouped inputs and
# outputs of a technology.  No solve required – purely geometric.
#
# Returns a data.frame with columns:
#   tech, direction ("input"/"output"), group, comm, others,
#   share_lo, share_hi           – direct per-commodity constraints
#   share_lo_eff, share_hi_eff   – effective range after intersecting all group
#                                  member constraints (the true feasible band)
#
# Only groups where at least one commodity has an explicit grp.share.up or
# grp.share.lo > 0 are included (skip fully-unconstrained groups).

#' Extract feasible share ranges for grouped inputs/outputs
#'
#' Purely geometric helper — no model solve required.  Returns the feasible
#' share band for each commodity in each constrained input or output group of
#' the technology.
#'
#' @param object A \code{technology} S4 object.
#' @return A \code{data.frame} or \code{NULL} if no constrained groups found.
#' @export
#' @examples
#' # a co-firing plant whose biomass may cover at most 30% of the fuel group
#' chp <- newTechnology(
#'   "CHP",
#'   input   = data.frame(comm = c("COA", "BIO"), unit = "MWh", group = "fuel"),
#'   output  = data.frame(comm = "ELC", unit = "MWh"),
#'   units   = data.frame(capacity = "MW", activity = "MWh"),
#'   group   = data.frame(group = "fuel", unit = "MWh"),
#'   ceff    = data.frame(comm = c("COA", "BIO"), cinp2use = c(0.40, 0.35),
#'                        grp.share.up = c(1, 0.3)),
#'   cap2act = 8760
#' )
#'
#' # the feasible share band per commodity, and what it does to efficiency
#' tech_share_frontier(chp)
tech_share_frontier <- function(object) {
  stopifnot(inherits(object, "technology"))
  tech_name <- if (nzchar(object@name)) object@name else "TECH"

  .extract_shares <- function(comms) {
    su <- setNames(rep(NA_real_, length(comms)), comms)
    sl <- setNames(rep(0,        length(comms)), comms)
    if (nrow(object@ceff) == 0) return(list(up = su, lo = sl))
    ci <- object@ceff[object@ceff$comm %in% comms, , drop = FALSE]
    if ("grp.share.up" %in% names(ci))
      for (cm in comms) {
        r <- ci[ci$comm == cm & !is.na(ci$grp.share.up), , drop = FALSE]
        if (nrow(r) > 0) su[[cm]] <- r$grp.share.up[1]
      }
    if ("grp.share.lo" %in% names(ci))
      for (cm in comms) {
        r <- ci[ci$comm == cm & !is.na(ci$grp.share.lo), , drop = FALSE]
        if (nrow(r) > 0) sl[[cm]] <- r$grp.share.lo[1]
      }
    if ("grp.share.fx" %in% names(ci))
      for (cm in comms) {
        r <- ci[ci$comm == cm & !is.na(ci$grp.share.fx), , drop = FALSE]
        if (nrow(r) > 0) { su[[cm]] <- r$grp.share.fx[1]; sl[[cm]] <- r$grp.share.fx[1] }
      }
    list(up = su, lo = sl)
  }

  .eff_range <- function(su, sl) {
    comms  <- names(su)
    hi     <- ifelse(is.finite(su), su, 1)
    lo     <- sl
    lo_eff <- setNames(numeric(length(comms)), comms)
    hi_eff <- setNames(numeric(length(comms)), comms)
    for (cm in comms) {
      others_hi_sum <- sum(hi[names(hi) != cm])
      others_lo_sum <- sum(lo[names(lo) != cm])
      raw_lo <- if (is.finite(sl[[cm]])) sl[[cm]] else 0
      raw_hi <- if (is.finite(su[[cm]])) su[[cm]] else 1
      lo_eff[[cm]] <- max(raw_lo, 1 - others_hi_sum)
      hi_eff[[cm]] <- min(raw_hi, 1 - others_lo_sum)
    }
    list(lo_eff = lo_eff, hi_eff = hi_eff)
  }

  all_rows <- list()

  # Input groups
  in_df     <- object@input
  in_groups <- character(0)
  if ("group" %in% names(in_df))
    in_groups <- unique(in_df$group[!is.na(in_df$group) & nzchar(as.character(in_df$group))])

  for (grp in in_groups) {
    gc  <- in_df$comm[!is.na(in_df$group) & as.character(in_df$group) == grp]
    sh  <- .extract_shares(gc)
    if (!any(is.finite(sh$up[gc]) | (sh$lo[gc] > 0))) next
    eff <- .eff_range(sh$up, sh$lo)
    for (cm in gc) {
      all_rows[[paste("in", grp, cm, sep = "_")]] <- data.frame(
        tech         = tech_name, direction  = "input",  group = grp, comm = cm,
        others       = paste(setdiff(gc, cm), collapse = "+"),
        n_in_group   = length(gc),
        share_lo     = if (is.finite(sh$lo[[cm]])) sh$lo[[cm]] else 0,
        share_hi     = if (is.finite(sh$up[[cm]])) sh$up[[cm]] else 1,
        share_lo_eff = max(0, eff$lo_eff[[cm]]),
        share_hi_eff = min(1, eff$hi_eff[[cm]]),
        stringsAsFactors = FALSE
      )
    }
  }

  # Output groups
  out_df     <- object@output
  out_groups <- character(0)
  if ("group" %in% names(out_df))
    out_groups <- unique(out_df$group[!is.na(out_df$group) & nzchar(as.character(out_df$group))])

  for (grp in out_groups) {
    gc  <- out_df$comm[!is.na(out_df$group) & as.character(out_df$group) == grp]
    if (length(gc) < 2) next
    sh  <- .extract_shares(gc)
    if (!any(is.finite(sh$up[gc]) | (sh$lo[gc] > 0))) next
    eff <- .eff_range(sh$up, sh$lo)
    for (cm in gc) {
      all_rows[[paste("out", grp, cm, sep = "_")]] <- data.frame(
        tech         = tech_name, direction  = "output", group = grp, comm = cm,
        others       = paste(setdiff(gc, cm), collapse = "+"),
        n_in_group   = length(gc),
        share_lo     = if (is.finite(sh$lo[[cm]])) sh$lo[[cm]] else 0,
        share_hi     = if (is.finite(sh$up[[cm]])) sh$up[[cm]] else 1,
        share_lo_eff = max(0, eff$lo_eff[[cm]]),
        share_hi_eff = min(1, eff$hi_eff[[cm]]),
        stringsAsFactors = FALSE
      )
    }
  }

  if (length(all_rows) == 0L) return(NULL)
  df <- do.call(rbind, all_rows)
  rownames(df) <- NULL
  df
}

# ── levcost_chain_ ──────────────────────────────────────────────────────────────
# Private implementation for chain LCOE: builds ONE model from an ordered list
# of technology objects, connecting intermediate commodities automatically.

levcost_chain_ <- function(
    object,
    comm        = NULL,
    repo        = NULL,
    price       = NULL,
    discount    = 0.05,
    base_year   = NULL,
    horizon     = NULL,
    calendar    = NULL,
    region      = NULL,
    levies      = TRUE,
    solver      = solver_options$glpk,
    verbose     = isVerbose(),
    ...
) {
  if (length(object) == 0) stop("`object` is an empty list.")
  if (!all(sapply(object, inherits, "technology")))
    stop("All elements of `object` must be energyRt 'technology' objects.")

  tech_names <- sapply(object, function(t) {
    nm <- t@name
    if (length(nm) == 1 && nzchar(nm)) nm else NA_character_
  })
  chain_name <- paste(tech_names, collapse = "+")

  # ── 1. Classify commodities ────────────────────────────────────────────────
  all_inputs  <- unique(unlist(lapply(object, function(t) t@input$comm)))
  all_outputs <- unique(unlist(lapply(object, function(t) t@output$comm)))

  intermediate  <- intersect(all_inputs, all_outputs)
  external_inps <- setdiff(all_inputs,  all_outputs)   # need supply
  terminal_outs <- setdiff(all_outputs, all_inputs)    # need demand

  if (verbose) {
    .emit("Chain: ", chain_name)
    if (length(intermediate)  > 0) .emit("  Intermediate:    ", paste(intermediate,  collapse = ", "))
    if (length(external_inps) > 0) .say("  External inputs: ", paste(external_inps, collapse = ", "))
    if (length(terminal_outs) > 0) .say("  Terminal outputs: ", paste(terminal_outs, collapse = ", "))
  }

  # ── 2. Resolve terminal output (normaliser) ───────────────────────────────
  if (!is.null(comm)) {
    if (!comm %in% terminal_outs)
      stop("Commodity '", comm, "' is not a terminal output of the chain.\n",
           "Terminal outputs: ", paste(terminal_outs, collapse = ", "))
    norm_comm <- comm
  } else if (length(terminal_outs) == 1) {
    norm_comm <- terminal_outs
  } else if (length(terminal_outs) == 0) {
    stop("No terminal output found (all outputs are consumed within the chain). ",
         "Check that `object` is ordered correctly.")
  } else {
    stop("Multiple terminal outputs: ", paste(terminal_outs, collapse = ", "),
         ".\nSpecify one via `comm = `.")
  }

  # ── 3. Resolve region ─────────────────────────────────────────────────────
  if (is.null(region)) {
    reg_cands <- unique(unlist(lapply(object, .levcost_tech_regions)))
    region <- if (length(reg_cands) > 0) reg_cands[1] else "REGION"
    if (verbose) {
      if (length(reg_cands) == 0)  .emit("No region found; using 'REGION'.")
      else if (length(reg_cands) > 1) .emit("Multiple regions; using '", region, "'.")
    }
  }

  # ── 4. Resolve horizon ────────────────────────────────────────────────────
  if (inherits(horizon, "horizon")) {
    hor       <- horizon
    hor_years <- sort(hor@period)
  } else if (is.numeric(horizon) || is.integer(horizon)) {
    hor_years <- sort(as.integer(horizon))
    hor       <- newHorizon(period = hor_years)
  } else {
    hor       <- .levcost_auto_horizon(object, base_year, verbose)
    hor_years <- sort(hor@period)
  }
  if (is.null(base_year)) base_year <- min(hor_years)

  # ── 5. Calendar ───────────────────────────────────────────────────────────
  if (is.null(calendar)) calendar <- newCalendar()

  # ── 6. Pull supplies / commodities from repo ──────────────────────────────
  repo_supplies <- list()
  repo_comms    <- list()
  if (!is.null(repo)) {
    objs <- if (inherits(repo, "repository")) repo@data else
      if (is.list(repo)) repo else
        stop("`repo` must be a 'repository' object or a named list.")
    for (obj in objs) {
      if (inherits(obj, "supply"))    repo_supplies[[if (nzchar(obj@commodity)) obj@commodity else obj@name]] <- obj
      if (inherits(obj, "commodity")) repo_comms[[obj@name]] <- obj
    }
  }

  lv <- .levcost_levies(
    if (isTRUE(levies)) .levcost_repo_levies(repo) else list(), object, NULL,
    region, unique(c(all_inputs, all_outputs)), repo_comms)
  lv$levies <- .levcost_levies_sold(lv$levies, unname(tech_names),
                                    setdiff(all_outputs, all_inputs))
  if (length(lv$out) && verbose)
    .emit("levcost(): not charged on the chain in region '", region, "': ",
          paste(lv$out, collapse = ", "), ".")

  # ── 7. Build commodity objects ────────────────────────────────────────────
  all_comms <- unique(c(all_inputs, all_outputs))
  commodity_objects <- list()
  for (cm in all_comms) {
    if (!is.null(repo_comms[[cm]])) {
      cm_obj <- repo_comms[[cm]]
      if (isS4(cm_obj) && .hasSlot(cm_obj, "emis") && nrow(cm_obj@emis) > 0)
        cm_obj@emis <- cm_obj@emis[0L, , drop = FALSE]
      # A screening model is one region with no hierarchy, so a commodity
      # balanced at a coarser `@geoframe` would be refused outright ("no
      # geoscale with coarser levels"). Drop the declaration, as `@emis` is
      # dropped: what is screened here is the technology, per region.
      if (isS4(cm_obj) && .hasSlot(cm_obj, "geoframe"))
        cm_obj@geoframe <- character(0)
      commodity_objects[[cm]] <- cm_obj
    } else {
      unit_val <- ""
      for (t in object) {
        in_row  <- t@input [t@input$comm  == cm, , drop = FALSE]
        out_row <- t@output[t@output$comm == cm, , drop = FALSE]
        if (nrow(in_row)  > 0 && "unit" %in% names(in_row)  && !is.na(in_row$unit[1])  && nzchar(in_row$unit[1]))  unit_val <- in_row$unit[1]
        if (nrow(out_row) > 0 && "unit" %in% names(out_row) && !is.na(out_row$unit[1]) && nzchar(out_row$unit[1])) unit_val <- out_row$unit[1]
      }
      commodity_objects[[cm]] <- newCommodity(name = cm, timeframe = "ANNUAL",
                                              unit = unit_val)
      if (verbose) .emit("Created commodity '", cm, "'.")
    }
  }

  commodity_objects <- .levcost_levy_comms(commodity_objects, lv$comms, repo_comms,
                                           annual = FALSE)

  # ── 8. Build supply objects for external inputs ───────────────────────────
  price <- .levcost_price_list(price, external_inps, chain_name)
  supply_objects <- list()
  for (cm in external_inps) {
    if (is.null(price[[cm]]) && !is.null(repo_supplies[[cm]])) {
      sup <- repo_supplies[[cm]]
      if (isS4(sup)) {
        if (.hasSlot(sup, "region") && length(sup@region) > 0) sup@region <- region
        if (.hasSlot(sup, "supply") && nrow(sup@supply) > 0 &&
            "region" %in% names(sup@supply))
          sup@supply$region <- region
      }
      supply_objects[[cm]] <- sup
    } else {
      v <- .levcost_price_series(price, cm, hor_years) %||% 0
      supply_objects[[cm]] <- .levcost_priced_supply(cm, v, region, hor_years,
                                                     base_year)
      if (verbose) .emit("Created supply for '", cm, "' (cost = ", v[[1]], ").")
    }
  }

  # ── 9. Build demands / sinks for terminal outputs ─────────────────────────
  # norm_comm → unit demand (normaliser); other terminal outputs → zero-cost supply sink
  demand_objects <- list()
  for (cm in terminal_outs) {
    if (cm == norm_comm) {
      out_unit <- ""
      for (t in object) {
        row <- t@output[t@output$comm == cm, , drop = FALSE]
        if (nrow(row) > 0 && "unit" %in% names(row) && !is.na(row$unit[1]) && nzchar(row$unit[1]))
          out_unit <- row$unit[1]
      }
      demand_objects[[cm]] <- newDemand(
        name      = paste0("DEM_", cm),
        commodity = cm,
        unit      = out_unit,
        region    = region,
        demand       = data.frame(region = region, year = as.integer(base_year),
                               demand = 1, stringsAsFactors = FALSE)
      )
      if (verbose) .emit("Created unit demand for '", cm, "'.")
    } else {
      # by-product: zero-cost supply sink keeps model feasible
      supply_objects[[cm]] <- newSupply(
        name         = paste0("SUP_", cm),
        commodity    = cm,
        region       = region,
        supply = data.frame(region = region, year = as.integer(base_year),
                                  cost = 0, stringsAsFactors = FALSE)
      )
      if (verbose) .emit("Created supply sink for by-product '", cm, "'.")
    }
  }

  # ── 10. Strip capacity constraints ────────────────────────────────────────
  cap_cols <- c("stock", "cap.lo", "cap.up", "cap.fx",
                "ncap.lo", "ncap.up", "ncap.fx", "ret.lo", "ret.up", "ret.fx")
  object <- lapply(object, function(t) {
    if (nrow(t@capacity) > 0)
      for (col in intersect(cap_cols, names(t@capacity)))
        t@capacity[[col]] <- NA_real_
    t
  })

  # ── 11. Build and solve model ─────────────────────────────────────────────
  chain_id <- paste(tech_names, collapse = "_")
  sn  <- paste0(".lc_chain_", chain_id)
  mdl <- newModel(
    name     = paste0("levcost_chain_", chain_id),
    desc     = paste0("Chain LCOE model: ", chain_name),
    data     = newRepository("repo_lc_chain",
                 c(unname(commodity_objects), unname(object),
                   unname(supply_objects), unname(demand_objects),
                   unname(lv$levies))),
    region   = region,
    discount = discount,
    calendar = calendar,
    horizon  = hor
  )
  # New mapping pipeline: interpolate in memory (unfolded, so the writers see
  # explicit rows) then solve. `solve_scenario()` writes, runs and reads the solution
  # in one call (replacing the legacy write_sc / solve_scenario / read_solution).
  # Scratch-anchored + transient: nothing lands in the project's scenarios store.
  iarg <- list(...)
  if (is.null(iarg[["path"]])) iarg$path <- .levcost_scratch_path(sn)
  scen <- do.call(interpolate_model,
                  c(list(mdl, name = sn, ondisk = FALSE, fold = FALSE), iarg))
  scen <- solve_scenario(scen, solver = solver, transient = TRUE)

  # ── 12. Extract results ───────────────────────────────────────────────────
  sfget <- function(v) tryCatch({
    d <- getData(scen, name = v, merge = TRUE, process = FALSE, drop.zeros = FALSE,
                 timeframe = "lowest", wyear = "mean")   # annual totals; see .levcost_scenario_fuel
    if (is.null(d) || nrow(d) == 0) return(NULL)
    as.data.frame(d)
  }, error = function(e) NULL)

  agg_yr <- function(df, filter_tech = NULL) {
    if (is.null(df) || nrow(df) == 0 || !"year" %in% names(df)) return(NULL)
    df$year <- as.integer(df$year)
    if (!is.null(filter_tech) && "tech" %in% names(df))
      df <- df[df$tech == filter_tech, , drop = FALSE]
    if (nrow(df) == 0) return(NULL)
    out <- aggregate(df[["value"]], by = list(year = df$year), FUN = sum, na.rm = TRUE)
    names(out)[2] <- "value"
    out
  }

  tc <- sfget("vTotalCost")
  if (is.null(tc) || nrow(tc) == 0) {
    warning("Chain LCOE solve returned no cost data.")
    return(NULL)
  }
  tc$year <- as.integer(tc$year)
  tc_agg  <- aggregate(value ~ year, data.frame(year = tc$year, value = tc$value),
                       sum, na.rm = TRUE)

  # LCOE table (cost per unit terminal output, which is 1 per year)
  lc_tbl <- data.frame(tech = chain_name, comm = norm_comm, region = region,
                        year = tc_agg$year, levcost = tc_agg$value,
                        stringsAsFactors = FALSE)
  rownames(lc_tbl) <- NULL

  # NPV LCOE
  te_npv  <- tc_agg$year - as.integer(base_year)
  dsc_tc  <- (1 + discount)^te_npv
  npv_num <- sum(ifelse(is.finite(dsc_tc) & dsc_tc > 0, tc_agg$value / dsc_tc, 0))
  npv_den <- sum(ifelse(is.finite(dsc_tc) & dsc_tc > 0, 1 / dsc_tc, 0))
  levcost_npv <- if (is.finite(npv_den) && npv_den > 0) npv_num / npv_den else NA_real_

  # Per-tech cost breakdown
  levy_vars <- if (length(lv$levies)) c(tax = "vTaxCost", subsidy = "vSubsCost")
  cost_breakdown <- do.call(rbind, c(
    lapply(tech_names, function(tn) {
      cmp <- list(eac   = agg_yr(sfget("vTechEac"),   tn),
                  fixom = agg_yr(sfget("vTechFixom"), tn),
                  varom = agg_yr(sfget("vTechVarom"), tn))
      do.call(rbind, Filter(Negate(is.null), lapply(names(cmp), function(nm) {
        d <- cmp[[nm]]
        if (is.null(d) || nrow(d) == 0) return(NULL)
        data.frame(tech = tn, chain = chain_name, comm = norm_comm, region = region,
                   year = as.integer(d$year), component = nm, value = d$value,
                   stringsAsFactors = FALSE)
      })))
    }),
    list(local({
      sup <- agg_yr(sfget("vSupCost"))
      if (is.null(sup)) return(NULL)
      data.frame(tech = "supply", chain = chain_name, comm = norm_comm, region = region,
                 year = as.integer(sup$year), component = "input", value = sup$value,
                 stringsAsFactors = FALSE)
    })),
    lapply(names(levy_vars), function(nm) {
      d <- agg_yr(sfget(levy_vars[[nm]]))
      if (is.null(d)) return(NULL)
      data.frame(tech = nm, chain = chain_name, comm = norm_comm, region = region,
                 year = as.integer(d$year), component = nm, value = d$value,
                 stringsAsFactors = FALSE)
    })
  ))
  if (!is.null(cost_breakdown)) rownames(cost_breakdown) <- NULL

  # Per-tech NPV share
  chain_breakdown <- do.call(rbind, c(
    lapply(tech_names, function(tn) {
      npv_t <- 0
      for (pn in c("vTechEac", "vTechFixom", "vTechVarom")) {
        d <- agg_yr(sfget(pn), tn)
        if (!is.null(d) && nrow(d) > 0) {
          dsc_d <- (1 + discount)^(as.integer(d$year) - as.integer(base_year))
          npv_t <- npv_t + sum(ifelse(is.finite(dsc_d) & dsc_d > 0, d$value / dsc_d, 0))
        }
      }
      data.frame(tech = tn, npv_cost = npv_t, share = NA_real_, stringsAsFactors = FALSE)
    }),
    list(local({
      sup <- agg_yr(sfget("vSupCost"))
      if (is.null(sup)) return(NULL)
      dsc_s <- (1 + discount)^(as.integer(sup$year) - as.integer(base_year))
      npv_s <- sum(ifelse(is.finite(dsc_s) & dsc_s > 0, sup$value / dsc_s, 0))
      data.frame(tech = "supply", npv_cost = npv_s, share = NA_real_, stringsAsFactors = FALSE)
    })),
    lapply(names(levy_vars), function(nm) {
      d <- agg_yr(sfget(levy_vars[[nm]]))
      if (is.null(d)) return(NULL)
      data.frame(tech = nm, npv_cost = sum(
                   d$value / (1 + discount)^(as.integer(d$year) - as.integer(base_year))),
                 share = NA_real_, stringsAsFactors = FALSE)
    })
  ))
  if (!is.null(chain_breakdown)) {
    rownames(chain_breakdown) <- NULL
    tot <- sum(chain_breakdown$npv_cost, na.rm = TRUE)
    if (is.finite(tot) && tot > 0)
      chain_breakdown$share <- chain_breakdown$npv_cost / tot
  }

  # ── 13. Return ────────────────────────────────────────────────────────────
  result <- list(
    levcost         = lc_tbl,
    levcost_npv     = setNames(levcost_npv, chain_name),
    cost_breakdown  = cost_breakdown,
    chain_breakdown = chain_breakdown,
    discount        = discount,
    base_year       = as.integer(base_year),
    tech_names      = tech_names,
    norm_comm       = norm_comm,
    scenario        = scen
  )
  class(result) <- c("levcost_chain", "levcost", "list")
  result
}

# ── Variant (vintage / cluster) support ────────────────────────────────────────
# A technology declaring vintages or clusters expands at interpolation time into
# one process per cell. The LCOE mini-model prices ONE process against a unit
# demand, so left alone the variants all compete for that single unit and the
# extraction sums across them -- a plausible-looking number that is simply wrong.
#
# Isolation is by REGION: each cell gets its own artificial region (`IND_VIN2030`)
# holding its own copy of the technology and its own unit of demand. Regions do
# not exchange commodities without an explicit trade object, so the cells cannot
# cross inside one solve. Region is also the only usable axis: `vTotalCost` has no
# `tech` dimension but is on a region x year grid (see `map_mvTotalCost()`), so a
# per-cell system cost can only be attributed regionally.

# Collapse one expanded cell to a genuinely un-vintaged process.
#
# `.tech_variants()` returns per-cell objects that still carry a one-row
# `@vintage`; left as-is `expand_variants()` inside `interpolate_model()` would
# expand them a second time and suffix the names twice.
#' @noRd
.levcost_devintage <- function(obj, region, real_region = NULL) {
  # Collapse the cell's rows to ONE region-blanked row, column by column:
  # a broadcast olife row and a window row legitimately coexist after
  # expansion, and the old `vt[1, ]` lost whichever was not first. Each
  # column is resolved independently (`.lifespan_resolve()` errors on
  # conflicting keys), preferring the broadcast (region-NA) value -- the
  # mini-model pins an artificial region, so region-specific labels
  # cannot survive here anyway.
  nv <- data.frame(vintage = NA_character_, region = NA_character_,
                   cluster = NA_character_, start = NA_integer_,
                   end = NA_integer_, olife = NA_integer_,
                   stringsAsFactors = FALSE)
  for (cc in .vintage_val_cols) {
    d <- .lifespan_resolve(obj, cc)
    if (nrow(d) == 0L) next
    v <- if (any(is.na(d$region))) {
      d[[cc]][is.na(d$region)][1]
    } else {
      d[[cc]][1]
    }
    nv[[cc]] <- if (is.na(v) || !is.finite(v)) v else as.integer(v)
  }
  obj@vintage <- nv
  if (methods::.hasSlot(obj, "cluster"))
    obj@cluster <- obj@cluster[0, , drop = FALSE]

  # Rows are already timesliced to this cell, so the selectors carry no information;
  # blanking them is what stops a second expansion.
  #
  # The `region` COLUMN moves with the pin below. The technology path gives each
  # cell its own artificial region, so a cost row left keyed to the REAL region
  # matches nothing downstream: `.la_series()` drops it for a default of 0, the
  # mini-model's parameter lookup does the same, and the cell then prices at zero
  # and reports NA. Storage and trade pin the real region, so there it is a no-op.
  #
  # `real_region` says which region the rows currently speak for. `@region` is
  # often empty (a technology with no declared region exists everywhere), so the
  # caller passes the region levcost resolved; with neither, nothing is
  # relabelled rather than guess and collide two regions' rows onto one key.
  has_reg <- methods::.hasSlot(obj, "region")
  old_reg <- if (!is.null(real_region)) as.character(real_region)
             else if (has_reg) as.character(obj@region) else character()
  old_reg <- old_reg[!is.na(old_reg) & nzchar(old_reg)]
  for (sl in methods::slotNames(obj)) {
    if (sl %in% c("vintage", "cluster")) next
    d <- methods::slot(obj, sl)
    if (!is.data.frame(d) || nrow(d) == 0) next
    touched <- FALSE
    hit <- intersect(.variant_dims, names(d))
    if (length(hit) > 0) {
      for (cc in hit) d[[cc]] <- NA_character_
      touched <- TRUE
    }
    if (has_reg && length(region) > 0 && length(old_reg) > 0 &&
        "region" %in% names(d)) {
      # Only the cell's own region is relabelled: overwriting every row would
      # promote a foreign region's row into the cell and duplicate the key.
      # An NA row is a broadcast and already applies, so it is left alone.
      rr <- as.character(d$region)
      pin <- !is.na(rr) & rr %in% old_reg
      if (any(pin)) {
        rr[pin] <- region[1]
        d$region <- rr
        touched <- TRUE
      }
    }
    if (touched) methods::slot(obj, sl) <- d
  }

  # A `trade` has no `region` slot at all -- its geography is `@routes` (src/dst)
  # and its capacity carries no region index -- so pinning one is both
  # impossible and meaningless. Technology and storage both have it.
  if (methods::.hasSlot(obj, "region")) obj@region <- region
  obj
}

#' Drop a devintaged cell's build window, keeping its lifetime
#'
#' `.levcost_devintage()` carries `start`/`end` through, and for a levelized
#' cost they are actively wrong: the question is what a unit of THIS vintage
#' costs, not whether it could have been built inside the priced horizon.
#' Left in, a vintage whose window falls outside the priced horizon cannot be
#' built at all: the mini-model goes infeasible, and the closed form prices it
#' to ZERO via the backstop -- which reads as a free technology. Both engines
#' read the window (the analytic path resolves it in `.la_eval()`), so
#' neither is safe without this. `olife` is untouched; it is what drives the
#' annuity.
#'
#' Shared by all three fan-out paths: technology, storage and trade.
#' @noRd
.levcost_unwindow <- function(obj) {
  v <- obj@vintage
  if (NROW(v) == 0) return(obj)
  for (cc in intersect(c("start", "end"), names(v))) v[[cc]] <- NA_integer_
  obj@vintage <- v
  obj
}

# One artificial region per cell, built with the same namer (and the same
# configurable `_VIN`/`_CL` prefixes) that names the processes themselves.
#' @noRd
.levcost_variant_regions <- function(region, prov,
                                     prefix = .variant_prefix_default()) {
  regs <- vapply(seq_len(nrow(prov)), function(i)
    .variant_name(region, prov$vintage[i], prov$cluster[i], prefix), character(1))

  bad <- regs[!vapply(regs, check_name, logical(1))]
  if (length(bad) > 0)
    stop("Cannot build a valid region name for variant(s): ",
         paste(unique(bad), collapse = ", "),
         ". Region names must match '^[[:alpha:]][[:alnum:]_]*$'.", call. = FALSE)
  if (anyDuplicated(regs) > 0)
    stop("Variant region names collide: ",
         paste(unique(regs[duplicated(regs)]), collapse = ", "), ".", call. = FALSE)
  if (region %in% regs)
    stop("Variant region name collides with the base region '", region, "'.",
         call. = FALSE)
  regs
}

# Replicate region-keyed rows across every region of the mini-model.
#
# The single-region path simply overwrote `region` with the one resolved value.
# With a region per variant the rows must exist in each, otherwise only the first
# cell sees the supply and the rest are unservable.
#' @noRd
# Re-point a parent model's availability table at the screening regions.
#
# Three cases, and only the first one is a plain spread:
#
#   * the table says nothing region-specific for this screening model (one row,
#     or rows keyed only by year / timeslice): give every region a copy;
#   * every screening region has its OWN row: keep them, so a region is priced
#     at its own price rather than at some average;
#   * the rows name regions this model does not have -- another region's price,
#     or a COARSER level such as a zone, since the screening model carries no
#     hierarchy: they cannot be told apart here, so screening takes the
#     cheapest. A levelized cost is an a-priori lower bound, and the
#     alternative (replicating every row into every region) wrote a repeated
#     (sup, comm, region, year, timeslice) key and interpolation stopped with
#     "multiplied a series".
#
# Rows that differ by year or timeslice are preserved in every case: the
# collapse happens WITHIN such a group, never across it.
#' @noRd
# Re-region every region-bearing slot of an object onto the mini-model's own
# regions. `@supply` was the only slot handled here, which is enough until a
# CLUSTERED object appears: a cluster declares its scope in `@cluster$region`,
# so a resource grade that exists in four regions kept naming the other eight
# and the mini-model failed its declaration check ("references undeclared
# region(s)"). Spreading, rather than subsetting, is what the surrounding code
# does: the mini-model's region is a stand-in, so one representative row per
# cluster is replicated onto it.
#' @noRd
.lc_reregion <- function(s, regions) {
  if (!isS4(s)) return(s)
  if (.hasSlot(s, "region") && length(s@region) > 0) s@region <- regions
  for (sl in methods::slotNames(s)) {
    if (identical(sl, "region")) next
    d <- tryCatch(methods::slot(s, sl), error = function(e) NULL)
    if (is.data.frame(d) && nrow(d) > 0 && "region" %in% names(d)) {
      methods::slot(s, sl) <- .levcost_spread_region(d, regions)
    }
  }
  s
}

.levcost_spread_region <- function(df, regions) {
  if (is.null(df) || nrow(df) == 0 || length(regions) == 0) return(df)
  if (!"region" %in% names(df)) return(df)
  own <- df[!is.na(df$region) & df$region %in% regions, , drop = FALSE]
  if (nrow(own) > 0 && all(regions %in% own$region)) {
    rownames(own) <- NULL
    return(own)
  }
  price <- intersect(c("cost", "price"), names(df))
  # group on DIMENSIONS only: `ava.up` and friends are values, and treating one
  # as a key would keep the duplicate rows this function exists to collapse
  grp <- intersect(c("year", "timeslice", "vintage", "cluster", "comm",
                     "group"), names(df))
  cheapest <- function(d) {
    if (nrow(d) <= 1) return(d)
    if (length(price) > 0) d[which.min(d[[price[1]]]), , drop = FALSE]
    else d[1, , drop = FALSE]
  }
  base <- if (length(grp) > 0 && nrow(unique(df[grp])) > 1) {
    key <- do.call(paste, c(lapply(grp, function(g) as.character(df[[g]])),
                            list(sep = "
")))
    do.call(rbind, lapply(split(df, key), cheapest))
  } else cheapest(df)
  out <- base[rep(seq_len(nrow(base)), times = length(regions)), , drop = FALSE]
  out$region <- rep(regions, each = nrow(base))
  rownames(out) <- NULL
  out
}

# Unit labels of an ex-post levelized cost: the currency the process declares
# and the unit of the commodity its output is counted in (the process's own
# activity unit where the commodities declare none or several). Empty where
# the model does not say.
#' @noRd
.levcost_scen_units <- function(scen, name, cls, comms) {
  mod <- tryCatch(.scen_build_model(scen), error = function(e) NULL)
  obj <- tryCatch(getObjects(mod, cls)[[name]], error = function(e) NULL)
  pick <- function(col) {
    u <- tryCatch(as.data.frame(obj@units), error = function(e) NULL)
    if (is.data.frame(u) && nrow(u) > 0 && col %in% names(u)) {
      v <- as.character(u[[col]][1])
      if (!is.na(v) && nzchar(v)) return(v)
    }
    ""
  }
  cst <- pick("currency")
  if (!nzchar(cst)) cst <- pick("costs")
  cm <- tryCatch(getObjects(mod, "commodity"), error = function(e) list())
  cu <- unlist(lapply(cm, function(z) {
    if (!as.character(z@name) %in% as.character(comms)) return(NULL)
    u <- tryCatch(getUnit(z), error = function(e) NA_character_)
    if (length(u) == 1L && !is.na(u) && nzchar(u)) as.character(u)
  }))
  cu <- unique(cu)
  list(costs = cst, activity = if (length(cu) == 1L) cu else pick("activity"))
}

# Unit labels of a technology; shared by the plain and per-variant return paths.
#' @noRd
.levcost_tech_units <- function(object, out_comms) {
  pick <- function(col) {
    if (nrow(object@units) > 0 && col %in% names(object@units)) {
      v <- object@units[[col]][1]
      if (!is.na(v) && nzchar(v)) return(v)
    }
    ""
  }
  output_units <- setNames(
    vapply(out_comms, function(cm) {
      if (nrow(object@output) > 0 && "unit" %in% names(object@output)) {
        r <- object@output$unit[object@output$comm == cm]
        if (length(r) > 0 && !is.na(r[1]) && nzchar(r[1])) return(r[1])
      }
      ""
    }, character(1)), out_comms)
  # `currency` was `costs` up to 0.91; try both, newest spelling first
  cst <- pick("currency")
  if (!nzchar(cst)) cst <- pick("costs")
  list(costs = cst, activity = pick("activity"), output = output_units)
}

# One cell's extraction turned into an ordinary `levcost` object, so every
# existing accessor and plot works per variant unchanged. Frontier fields are
# NULL: the frontier corners are a per-commodity sweep, orthogonal to variants,
# and are not fanned out per cell.
#' @noRd
.levcost_variant_result <- function(res, name, object, out_comms, discount,
                                    base_year, scen) {
  result <- list(
    levcost            = res$levcost,
    levcost_npv        = setNames(res$levcost_npv, name),
    cost_breakdown     = res$cost_breakdown,
    cost_breakdown_npv = res$cost_breakdown_npv,
    levcost_per_act    = res$levcost_per_act,
    cost_yearly        = res$cost_yearly,
    frontier           = NULL,
    levcost_by_comm    = NULL,
    levcost_by_act     = NULL,
    levcost_by_act_cbd = NULL,
    input_frontier     = tech_share_frontier(object),
    discount           = discount,
    base_year          = as.integer(base_year),
    units              = .levcost_tech_units(object, out_comms),
    scenario           = scen
  )
  class(result) <- c("levcost", "list")
  result
}

# Bundle the per-variant results. Elements are variants ONLY -- the stacked
# tables ride as attributes, because `autoplot.levcost_list()` iterates
# `names(x)` and would otherwise treat a table as another variant.
#' @noRd
.levcost_variants_object <- function(per_variant, prov, base_tech) {
  nms <- names(per_variant)
  key <- data.frame(
    tech    = base_tech,
    variant = nms,
    vintage = prov$vintage[match(nms, prov$name)],
    cluster = prov$cluster[match(nms, prov$name)],
    stringsAsFactors = FALSE
  )

  stack <- function(field) {
    parts <- Filter(Negate(is.null), lapply(nms, function(nm) {
      d <- per_variant[[nm]][[field]]
      if (is.null(d) || nrow(d) == 0) return(NULL)
      k <- key[key$variant == nm, , drop = FALSE]
      # `tech` in the per-variant table is the variant name; the key supplies
      # both the base technology and the variant, so drop the duplicate.
      d <- d[, setdiff(names(d), "tech"), drop = FALSE]
      cbind(k[rep(1L, nrow(d)), , drop = FALSE], d, row.names = NULL)
    }))
    if (length(parts) == 0) return(NULL)
    out <- do.call(rbind, parts)
    rownames(out) <- NULL
    out
  }

  npv_tbl <- do.call(rbind, lapply(nms, function(nm) {
    k <- key[key$variant == nm, , drop = FALSE]
    k$levcost_npv <- unname(per_variant[[nm]]$levcost_npv)
    k
  }))
  rownames(npv_tbl) <- NULL

  structure(
    per_variant,
    base_tech             = base_tech,
    variants              = key,
    by_variant            = stack("levcost"),
    by_variant_npv        = npv_tbl,
    by_variant_components = stack("cost_breakdown"),
    class                 = c("levcost_variants", "levcost_list", "list")
  )
}

# Per-variant tables of a levcost result. Reached through
# `levcost(x, by_variant = )` -- both on a fresh computation and on an
# already-computed `levcost_variants` object (the method below), so the
# tables never require a re-solve.
#' @noRd
.levcost_by_variant <- function(x, what = c("levcost", "npv", "components")) {
  if (isTRUE(what)) what <- "levcost"
  what <- match.arg(as.character(what), c("levcost", "npv", "components"))
  if (!inherits(x, "levcost_variants")) {
    stop("`by_variant` needs a levcost() result for a technology declaring ",
         "vintages or clusters; this one has none.", call. = FALSE)
  }
  switch(what,
    levcost    = attr(x, "by_variant"),
    npv        = attr(x, "by_variant_npv"),
    components = attr(x, "by_variant_components"))
}

#' Per-variant levelized cost tables, from an existing result
#'
#' `levcost()` on a `levcost_variants` object stacks its per-variant tables
#' without re-solving: `levcost(lc, by_variant = "npv")`.
#'
#' @rdname levcost
#' @export
setMethod("levcost", "levcost_variants",
  function(object, comm, name, by_variant = TRUE, ...) {
    .levcost_by_variant(object, by_variant)
  })

# A result from a technology with no vintages/clusters: say so, rather than
# letting S4 dispatch fail with "unable to find an inherited method".
#' @rdname levcost
#' @export
setMethod("levcost", "levcost",
  function(object, comm, name, by_variant = FALSE, ...) {
    if (isFALSE(by_variant)) {
      stop("`object` is already a levcost() result. Pass `by_variant = ` to ",
           "stack its per-variant tables, or call levcost() on the process ",
           "object to price it again.", call. = FALSE)
    }
    .levcost_by_variant(object, by_variant)
  })

#' @method print levcost_variants
#' @export
print.levcost_variants <- function(x, ...) {
  npv <- attr(x, "by_variant_npv")
  cat("Levelized cost by variant\n")
  cat("Technology: ", attr(x, "base_tech") %||% "", "\n", sep = "")
  cat("Variants:   ", length(x), "\n", sep = "")
  if (!is.null(npv)) {
    show <- npv[, intersect(c("variant", "vintage", "cluster", "levcost_npv"),
                            names(npv)), drop = FALSE]
    print(show, row.names = FALSE)
  }
  cat("\nUse levcost(x, by_variant = ) for the stacked tables, ",
      "autoplot(x) to compare.\n", sep = "")
  invisible(x)
}

# ── levcost_technology_ ─────────────────────────────────────────────────────────
# Private implementation called by setMethod("levcost", "technology", ...).

levcost_technology_ <- function(
    object,
    comm           = NULL,
    group          = NULL,
    repo           = NULL,
    price          = NULL,
    discount       = 0.05,
    base_year      = NULL,
    horizon        = NULL,
    calendar       = NULL,
    timeframe      = c("auto", "ANNUAL", "native"),
    region         = NULL,
    weather        = NULL,
    frontier       = TRUE,
    backstop       = TRUE,
    solver         = solver_options$glpk,
    method         = c("auto", "analytic", "solve"),
    run            = c("single", "sequential"),
    max_failures   = 10L,
    levies         = TRUE,
    mix            = NULL,
    tax            = NULL,
    subsidy        = NULL,
    as_scenario    = FALSE,
    verbose        = isVerbose(),
    as_set         = length(comm) > 1L,
    ...
) {
  # the corners of the share band are not part of the cost of a set
  if (isTRUE(as_set) && missing(frontier)) frontier <- FALSE
  run    <- match.arg(run)
  method <- match.arg(method)

  # ── 0. Handle list of technologies → chain LCOE ────────────────────────────
  if (is.list(object) && !inherits(object, "technology")) {
    if (length(object) == 0) stop("`object` is an empty list.")
    if (!all(sapply(object, inherits, "technology")))
      stop("All elements of `object` must be energyRt 'technology' objects.")
    if (method == "analytic")
      stop("levcost(method = \"analytic\") does not support a technology ",
           "chain; the intermediate flows need the solver.", call. = FALSE)
    if (method == "auto" && verbose)
      .emit("levcost(): a technology chain is priced with the solver.")

    return(levcost_chain_(
      object,
      comm       = comm,
      repo       = repo,
      price      = price,
      discount   = discount,
      base_year  = base_year,
      horizon    = horizon,
      calendar   = calendar,
      region     = region,
      levies     = levies,
      solver     = solver,
      verbose    = verbose,
      ...
    ))
  }

  # ── 1. Validate input ───────────────────────────────────────────────────────
  if (!inherits(object, "technology"))
    stop("`object` must be an energyRt 'technology' object or a list thereof.")
  tech_name <- if (nzchar(object@name)) object@name else "TECH"
  timeframe  <- match.arg(timeframe)
  # native timeslice shares of the supplied calendar, used to weight weather into an
  # annual capacity factor when `timeframe = "ANNUAL"` (captured before the
  # calendar is overridden to annual below).
  native_timeslice_share <- if (!is.null(calendar) && .hasSlot(calendar, "timeslice_share"))
    calendar@timeslice_share else NULL
  native_timeframes <- if (!is.null(calendar) && .hasSlot(calendar, "timeframes"))
    calendar@timeframes else NULL

  # ── 1b. Strip capacity constraints (distort unit-demand mini-model) ─────────
  if (nrow(object@capacity) > 0) {
    object <- .levcost_strip_capacity(object, verbose = verbose,
                                      what = "LCOE mini-model")
  }

  # ── 2. Resolve region ───────────────────────────────────────────────────────
  if (is.null(region)) {
    # Every region-bearing slot, which is what `by_region` already sweeps and
    # what the subsetting below tests. Reading only `@region` and `@capacity`
    # missed a technology whose regions appear in `invcost` (or any other
    # slot): it was priced in the synthetic "REGION", no region-keyed row
    # matched, and every number came back NA.
    reg_candidates <- .levcost_tech_regions(object)
    # a technology that names no region is priced where the levies apply
    reg_levy <- if (isTRUE(levies) && !length(reg_candidates))
      unlist(lapply(.levcost_repo_levies(repo), .levcost_levy_regions))
    if (length(reg_levy)) {
      region <- reg_levy[1]
      if (length(unique(reg_levy)) > 1 && verbose)
        .emit("The taxes and subsidies name several regions; using first: '",
              region, "'.")
    } else if (length(reg_candidates) == 0) {
      region <- "REGION"
      if (verbose) .emit("No region found in technology; using 'REGION'.")
    } else {
      region <- reg_candidates[1]
      if (length(reg_candidates) > 1 && verbose)
        .emit("Multiple regions in technology; using first: '", region, "'.")
    }
  } else {
    region <- region[1]
  }
  # The mini-model is single-region; subset a multi-region technology's data to
  # the resolved region so it does not reference undeclared regions.
  if (length(.levcost_tech_regions(object)) > 1)
    object <- .levcost_subset_tech_region(object, region)

  # ── 2b. Expand vintage / cluster variants ──────────────────────────────────
  # `.tech_variants()` is NULL for a plain technology, in which case everything
  # below is exactly the historical single-process path.
  vinfo <- .tech_variants(object)
  has_variants <- !is.null(vinfo)

  if (has_variants) {
    vprov  <- vinfo$prov
    reg_v  <- .levcost_variant_regions(region, vprov, .variant_prefix_default())
    # One devintaged copy per cell, each pinned to its own artificial region.
    # `.levcost_unwindow()` as on the storage and trade paths: the build window
    # is not part of what a unit of this vintage costs, and a window outside the
    # priced horizon otherwise prices the cell to zero.
    tech_objects <- Map(function(o, r)
                          .levcost_unwindow(.levcost_devintage(o, r,
                                                               real_region = region)),
                        vinfo$objects, reg_v)
    names(tech_objects) <- vapply(tech_objects, function(o) o@name, character(1))
    # Structural attributes (@input/@output/@aux/@units) are variant-invariant,
    # but @ceff is not: derive shares, commodities and units from the FIRST cell
    # so a per-vintage efficiency does not double-count rows below.
    object_struct <- tech_objects[[1]]
    reg_all <- reg_v
    if (verbose)
      .emit("Technology '", tech_name, "' has ", length(tech_objects),
              " variants; pricing each in its own region (",
              paste(utils::head(reg_v, 3), collapse = ", "),
              if (length(reg_v) > 3) ", …" else "", ").")
  } else {
    vprov         <- NULL
    reg_v         <- region
    tech_objects  <- list(object)
    object_struct <- object
    reg_all       <- region
  }
  # Everything downstream derives structure from `object`; for a vintaged
  # technology that is the first cell (see above). The full set of processes
  # goes into the model via `tech_objects`.
  object <- object_struct

  # ── 3. Resolve output group / commodities ───────────────────────────────────
  out_df       <- object@output
  if (nrow(out_df) == 0) stop("Technology '", tech_name, "' has no output commodities.")
  avail_groups <- unique(out_df$group)
  avail_groups <- avail_groups[!is.na(avail_groups) & nzchar(as.character(avail_groups))]

  if (!is.null(group)) {
    if (!(group %in% avail_groups))
      stop("Output group '", group, "' not found in technology '", tech_name, "'.\n",
           "Available groups: ", paste(avail_groups, collapse = ", "))
    out_df_grp <- out_df[out_df$group == group, , drop = FALSE]
  } else if (length(avail_groups) > 1) {
    stop("Technology '", tech_name, "' has multiple output groups: ",
         paste(avail_groups, collapse = ", "),
         ".\nSpecify one via the `group = ` parameter.")
  } else if (length(avail_groups) == 1) {
    group      <- avail_groups
    out_df_grp <- out_df[!is.na(out_df$group) & out_df$group == avail_groups, , drop = FALSE]
    if (nrow(out_df_grp) == 0) out_df_grp <- out_df
  } else {
    out_df_grp <- out_df
  }

  if (!is.null(comm)) {
    miss_comm <- setdiff(comm, out_df_grp$comm)
    if (length(miss_comm) > 0)
      stop("Commodity/ies not found in resolved output: ", paste(miss_comm, collapse = ", "),
           ".\nAvailable: ", paste(out_df_grp$comm, collapse = ", "))
    out_comms <- comm
  } else {
    out_comms <- out_df_grp$comm
  }
  all_out_comms      <- out_df_grp$comm
  has_grouped_output <- !is.null(group)

  # ── 3.5. Extract output share constraints ───────────────────────────────────
  share_up <- setNames(rep(NA_real_, length(all_out_comms)), all_out_comms)
  share_lo <- setNames(rep(0,        length(all_out_comms)), all_out_comms)
  if (has_grouped_output && nrow(object@ceff) > 0) {
    ceff_out <- object@ceff[object@ceff$comm %in% all_out_comms, , drop = FALSE]
    for (slot_name in c("grp.share.up", "grp.share.lo", "grp.share.fx")) {
      if (!slot_name %in% names(ceff_out)) next
      for (cm in all_out_comms) {
        rows <- ceff_out[ceff_out$comm == cm & !is.na(ceff_out[[slot_name]]), , drop = FALSE]
        if (nrow(rows) == 0) next
        if (slot_name == "grp.share.up") share_up[[cm]] <- rows[[slot_name]][1]
        if (slot_name == "grp.share.lo") share_lo[[cm]] <- rows[[slot_name]][1]
        if (slot_name == "grp.share.fx") { share_up[[cm]] <- rows[[slot_name]][1]
                                       share_lo[[cm]] <- rows[[slot_name]][1] }
      }
    }
  }
  band <- list(lo = share_lo, up = share_up)
  share_up <- share_up[out_comms]
  share_lo <- share_lo[out_comms]
  do_frontier <- frontier &&
    has_grouped_output &&
    length(out_comms) >= 2 &&
    any(is.finite(share_up))

  # ── 4. Collect input commodities + input group share constraints ─────────────
  in_comms <- unique(object@input$comm)
  in_df    <- object@input
  in_groups <- if ("group" %in% names(in_df))
    unique(in_df$group[!is.na(in_df$group) & nzchar(as.character(in_df$group))])
  else character(0)

  in_group_comms <- list()
  in_share_up    <- list()
  in_share_lo    <- list()
  for (.grp in in_groups) {
    .gc <- in_df$comm[!is.na(in_df$group) & as.character(in_df$group) == .grp]
    in_group_comms[[.grp]] <- .gc
    .su <- setNames(rep(NA_real_, length(.gc)), .gc)
    .sl <- setNames(rep(0,        length(.gc)), .gc)
    if (nrow(object@ceff) > 0) {
      .ci <- object@ceff[object@ceff$comm %in% .gc, , drop = FALSE]
      for (.sn in c("grp.share.up", "grp.share.lo", "grp.share.fx")) {
        if (!.sn %in% names(.ci)) next
        for (.cm in .gc) {
          .r <- .ci[.ci$comm == .cm & !is.na(.ci[[.sn]]), , drop = FALSE]
          if (nrow(.r) == 0) next
          if (.sn == "grp.share.up") .su[[.cm]] <- .r[[.sn]][1]
          if (.sn == "grp.share.lo") .sl[[.cm]] <- .r[[.sn]][1]
          if (.sn == "grp.share.fx") { .su[[.cm]] <- .r[[.sn]][1]; .sl[[.cm]] <- .r[[.sn]][1] }
        }
      }
    }
    in_share_up[[.grp]] <- .su
    in_share_lo[[.grp]] <- .sl
  }
  # these loop temporaries only exist when `in_groups` is non-empty; remove only
  # the ones actually created so a group-free tech doesn't warn (see #levcost).
  rm(list = intersect(c(".grp", ".gc", ".su", ".sl", ".sn", ".cm", ".r"), ls()))

  # ── 4.5. Auxiliary commodities (from @aux / @aeff) ───────────────────────────
  # Collect all auxiliary commodity names declared in @aux$acomm so that they
  # can be registered as commodity objects and — when consumed as inputs — also
  # get zero-cost supply objects in the mini-model.
  aux_comms <- character(0)
  if (.hasSlot(object, "aux") && nrow(object@aux) > 0 &&
      "acomm" %in% names(object@aux))
    aux_comms <- unique(na.omit(as.character(object@aux$acomm)))

  # Which aux commodities are consumed as inputs?  Look for non-NA values in
  # any of the input-type @aeff columns (cinp2ainp, act2ainp, cap2ainp, etc.).
  inp_aux_cols  <- c("cinp2ainp", "cout2ainp", "act2ainp", "cap2ainp", "ncap2ainp",
                     "stg2ainp",
                     # storage per-part capacity couplings
                     "inp.cap2ainp", "inp.ncap2ainp",
                     "stg.cap2ainp", "stg.ncap2ainp",
                     "out.cap2ainp", "out.ncap2ainp")
  aux_inp_comms <- character(0)
  if (.hasSlot(object, "aeff") && nrow(object@aeff) > 0 && length(aux_comms) > 0) {
    aeff_inp_cols <- intersect(inp_aux_cols, names(object@aeff))
    if (length(aeff_inp_cols) > 0) {
      for (.ac in aux_comms) {
        .rows <- object@aeff[!is.na(object@aeff$acomm) & object@aeff$acomm == .ac,
                              aeff_inp_cols, drop = FALSE]
        if (any(!is.na(.rows))) aux_inp_comms <- c(aux_inp_comms, .ac)
      }
    }
  }

  # ── 5. Resolve horizon ──────────────────────────────────────────────────────
  if (inherits(horizon, "horizon")) {
    hor       <- horizon
    hor_years <- sort(hor@period)
  } else if (is.numeric(horizon) || is.integer(horizon)) {
    hor_years <- sort(as.integer(horizon))
    hor       <- newHorizon(period = hor_years)
  } else {
    # ALL cells, not `object`: for a vintaged technology `object` is the
    # first cell by now, and a horizon sized to it alone ends before the
    # later vintages' windows -- which priced them to zero via the backstop
    hor       <- .levcost_auto_horizon(tech_objects, base_year, verbose)
    hor_years <- sort(hor@period)
  }
  if (is.null(base_year)) base_year <- min(hor_years)

  # ── 6. Calendar ─────────────────────────────────────────────────────────────
  # Tracked because the ANNUAL path legitimately defaults to a single-slice
  # calendar, while the native path must not: see the timeframe resolution below.
  calendar_supplied <- !is.null(calendar)
  if (is.null(calendar)) calendar <- newCalendar()

  # ── 7. Pull supplies / commodities from repo ─────────────────────────────────
  repo_supplies <- list()
  repo_comms    <- list()
  if (!is.null(repo)) {
    objs <- if (inherits(repo, "repository")) repo@data else
      if (is.list(repo)) repo else
        stop("`repo` must be a 'repository' object or a named list.")
    for (obj in objs) {
      if (inherits(obj, "supply")) {
        key <- if (nzchar(obj@commodity)) obj@commodity else obj@name
        repo_supplies[[key]] <- obj
      }
      if (inherits(obj, "commodity")) repo_comms[[obj@name]] <- obj
    }
  }

  # ── 7.5. Several products as one, and the mix they are made in ──────────────
  set <- if (isTRUE(as_set)) .levcost_set(out_comms, object, repo_comms)
  base_model_dvals <- setNames(rep(1, length(all_out_comms)), all_out_comms)
  if (!is.null(mix) && (is.null(set) || !has_grouped_output)) {
    warning("levcost(): `mix` is for several products of one output group; '",
            tech_name, "' is priced without it.", call. = FALSE)
  } else if (!is.null(set) && has_grouped_output) {
    base_model_dvals <- .levcost_set_mix(set, mix, band$lo, band$up, tech_name)
  }

  # ── 7a. Taxes and subsidies that reach the technology ───────────────────────
  # The price of an emission is charged as a tax on it, told apart by its name.
  .levcost_emis_known(tax, tech_objects, repo_comms, tech_name)
  lv <- .levcost_levies(
    c(if (isTRUE(levies)) .levcost_repo_levies(repo),
      .levcost_emis_taxes(tax, unique(c(in_comms, aux_inp_comms))),
      .levcost_subsidy_shortcut(subsidy, unique(c(all_out_comms, aux_comms)),
                                tech_name)),
    tech_objects, vprov, region, unique(c(in_comms, all_out_comms, aux_comms)),
    repo_comms)
  lv$out <- lv$out[!.levcost_is_emis(lv$out)]
  lv$levies <- .levcost_levies_sold(
    lv$levies, vapply(tech_objects, function(t) t@name, character(1), USE.NAMES = FALSE),
    setdiff(all_out_comms, c(in_comms, aux_comms)))
  if (length(lv$out) && verbose)
    .emit("levcost(): not charged on '", tech_name, "' in region '", region,
          "': ", paste(lv$out, collapse = ", "), ".")
  user_costs <- .levcost_repo_costs(repo)
  if (verbose) .levcost_say_costs(user_costs)
  user_costs <- .levcost_user_costs(
    user_costs, vapply(tech_objects, function(t) t@name, character(1), USE.NAMES = FALSE),
    vprov, region, unique(c(in_comms, all_out_comms, aux_comms)), hor_years)

  # ── 7b. Weather validation ───────────────────────────────────────────────────
  tech_has_weather <- nrow(object@weather) > 0 &&
    any(sapply(object@weather, function(col) any(nzchar(as.character(col)))))
  supply_has_weather <- any(sapply(repo_supplies, function(s) {
    nrow(s@weather) > 0 &&
      any(sapply(s@weather, function(col) any(nzchar(as.character(col)))))
  }))
  if ((tech_has_weather || supply_has_weather) && is.null(weather)) {
    who <- character(0)
    if (tech_has_weather) who <- c(who, paste0("technology '", tech_name, "'"))
    if (supply_has_weather) {
      wnames <- names(Filter(function(s) {
        nrow(s@weather) > 0 &&
          any(sapply(s@weather, function(col) any(nzchar(as.character(col)))))
      }, repo_supplies))
      who <- c(who, paste0("supply '", wnames, "'"))
    }
    stop("The following objects have a non-empty @weather slot and require a ",
         "weather object:\n  ", paste(who, collapse = "\n  "),
         "\nPlease supply one via `weather = `.")
  }
  weather_objects <- list()
  if (!is.null(weather)) {
    if (inherits(weather, "weather"))           weather_objects <- list(weather)
    else if (is.list(weather))                  weather_objects <- weather
    else stop("`weather` must be a 'weather' object or a list of 'weather' objects.")
  }

  # ── 7b. Resolve the pricing timeframe ───────────────────────────────────────
  # `auto` annualizes when the collapse is sound and prices on the native
  # calendar when it is not; an explicit `"ANNUAL"` declines rather than price
  # something the collapse would misrepresent. The cells are scanned, not the
  # parent: a per-cluster weather row is one factor per cell, which is fine.
  annual_blockers <- .levcost_annual_blockers(c(unname(tech_objects), lv$levies,
                                                user_costs))
  native_why <- ""
  if (identical(timeframe, "auto")) {
    timeframe <- if (length(annual_blockers) > 0) "native" else "ANNUAL"
    if (length(annual_blockers) > 0)
      native_why <- paste0(" It cannot be annualized: ",
                           paste(annual_blockers, collapse = "; "), ".")
    if (identical(timeframe, "native") && verbose)
      .emit("levcost(): pricing '", tech_name, "' on its native timeframe; it ",
              "cannot be annualized -- ",
              paste(annual_blockers, collapse = "; "), ".")
  } else if (identical(timeframe, "ANNUAL") && length(annual_blockers) > 0) {
    stop("levcost(timeframe = \"ANNUAL\") cannot price '", tech_name, "': ",
         paste(annual_blockers, collapse = "; "), ".",
         "
Price it with `timeframe = \"native\"` and a matching `calendar = `.",
         call. = FALSE)
  }

  # A native sub-annual process needs a calendar holding its timeslices, and
  # levcost() will not choose one: the choice changes both the problem size and
  # the numbers, so it belongs to the caller.
  if (identical(timeframe, "native") && !calendar_supplied) {
    tf_need <- unique(unlist(lapply(tech_objects, function(t)
      if (methods::.hasSlot(t, "timeframe")) as.character(t@timeframe)
      else character())))
    tf_need <- tf_need[!is.na(tf_need) & nzchar(tf_need) & tf_need != "ANNUAL"]
    if (length(tf_need) > 0 || length(weather_objects) > 0)
      stop("levcost(timeframe = \"native\") needs a `calendar = ` containing the ",
           "timeslices of '", tech_name, "'",
           if (length(tf_need) > 0)
             paste0(" (timeframe ", paste(tf_need, collapse = "/"), ")") else "",
           ". None was supplied, and levcost() does not pick one for you.", native_why,
           call. = FALSE)
  }

  # ── 7c. Annual timeframe collapse ───────────────────────────────────────────
  # `levcost` measures the cost of dispatchable generation, so by default it
  # prices the technology on an ANNUAL timeframe: any weather profile is
  # collapsed to an annual capacity factor (share-weighted mean, applied as the
  # technology's annual availability), the weather objects are dropped, and a
  # single-timeslice annual calendar is used. This sizes capacity to serve unit
  # annual demand at the technology's capacity factor (textbook LCOE) and avoids
  # the sub-annual must-run overbuild artefact. `timeframe = "native"` keeps the
  # supplied (sub-annual) calendar and normalises by total generation — useful
  # when the technology is studied together with storage or transmission.
  if (identical(timeframe, "ANNUAL")) {
    if (nrow(object@weather) > 0) {
      wobjs <- lapply(weather_objects, .levcost_subset_weather_region,
                      region = region)
      wobjs <- lapply(wobjs, .levcost_fill_weather, timeframes = native_timeframes)
      object <- .levcost_weatherize_annual(object, wobjs,
                                           native_timeslice_share, verbose = verbose)
      # The model is built from `tech_objects`, not `object` -- weatherize
      # each cell too, or the annual CF silently never reaches the solver
      # (capacity then sizes to af = 1). A variant cell is pinned to its
      # artificial region, so CF rows written for the real region are
      # relabelled to the cell's own.
      cell_cl <- if (has_variants && "cluster" %in% names(vprov))
        as.character(vprov$cluster) else rep(NA_character_, length(tech_objects))
      tech_objects <- Map(function(t, cl) {
        if (nrow(t@weather) == 0) return(t)
        t2 <- .levcost_weatherize_annual(t, wobjs, native_timeslice_share,
                                         cluster = if (is.na(cl)) NULL else cl,
                                         verbose = FALSE)
        if (has_variants && nrow(t2@af) > 0 && "region" %in% names(t2@af)) {
          hit <- !is.na(t2@af$region) & t2@af$region == region
          t2@af$region[hit] <- t2@region[1]
        }
        t2
      }, tech_objects, cell_cl)
    }
    weather_objects <- list()
    calendar <- newCalendar()          # annual, single ANNUAL timeslice
    # ... and the process's own timeframe. `get_process_timeframe()` reads
    # `@timeframe` to build the timeslice domain, so a process left declaring a
    # sub-annual timeframe is indexed at slices this calendar does not contain
    # (`pTechAfLo[...,HOUR] out of domain`). The commodity gets the same
    # treatment below; both halves are needed.
    if (methods::.hasSlot(object, "timeframe")) object@timeframe <- "ANNUAL"
    tech_objects <- lapply(tech_objects, function(t) {
      if (methods::.hasSlot(t, "timeframe")) t@timeframe <- "ANNUAL"
      t
    })
  }

  # ── 8. Auto-create commodity objects ─────────────────────────────────────────
  # Include aux_comms so auxiliary commodities referenced in @aeff are declared
  # in the mini-model commodity set even when not in @input / @output.
  all_comms_needed <- unique(c(in_comms, all_out_comms, aux_comms))
  commodity_objects <- list()
  for (cm in all_comms_needed) {
    if (!is.null(repo_comms[[cm]])) {
      cm_obj <- repo_comms[[cm]]
      if (isS4(cm_obj) && .hasSlot(cm_obj, "emis") && nrow(cm_obj@emis) > 0)
        cm_obj@emis <- cm_obj@emis[0L, , drop = FALSE]
      # On the annual timeframe every commodity must resolve to the single ANNUAL
      # timeslice; a repo commodity carrying a sub-annual timeframe would mismatch the
      # calendar (mCommTimeslice).
      if (identical(timeframe, "ANNUAL") && .hasSlot(cm_obj, "timeframe"))
        cm_obj@timeframe <- "ANNUAL"
      # A screening model is one region with no hierarchy, so a commodity
      # balanced at a coarser `@geoframe` would be refused outright ("no
      # geoscale with coarser levels"). Drop the declaration, as `@emis` is
      # dropped: what is screened here is the technology, per region.
      if (isS4(cm_obj) && .hasSlot(cm_obj, "geoframe"))
        cm_obj@geoframe <- character(0)
      commodity_objects[[cm]] <- cm_obj
    } else {
      unit_val <- ""
      in_row   <- object@input [object@input$comm  == cm, , drop = FALSE]
      out_row  <- object@output[object@output$comm == cm, , drop = FALSE]
      if (nrow(in_row)  > 0 && "unit" %in% names(in_row))  unit_val <- in_row$unit[1]
      if (nrow(out_row) > 0 && "unit" %in% names(out_row)) unit_val <- out_row$unit[1]
      commodity_objects[[cm]] <- newCommodity(
        name      = cm,
        timeframe = "ANNUAL",
        unit      = if (!is.na(unit_val)) unit_val else ""
      )
      if (verbose) .emit("Created commodity '", cm, "'.")
    }
  }
  commodity_objects <- .levcost_levy_comms(commodity_objects, lv$comms, repo_comms,
                                           annual = identical(timeframe, "ANNUAL"))
  # A levy may pay more than the output costs (a subsidy, a removed emission):
  # the output is then exactly the demand, or the model is unbounded. Joint
  # outputs keep their surplus.
  if ((length(lv$levies) || length(user_costs)) && identical(timeframe, "ANNUAL") &&
      length(all_out_comms) == 1L)
    commodity_objects[[all_out_comms]]@limtype <-
      newCommodity(all_out_comms, limtype = "FX")@limtype

  # ── 9. Auto-create supply objects ────────────────────────────────────────────
  price <- .levcost_price_list(price, in_comms, tech_name)
  supply_objects <- list()
  for (cm in in_comms) {
    if (is.null(price[[cm]]) && !is.null(repo_supplies[[cm]])) {
      # Every region-bearing slot, not just @supply: an availability-bounded
      # or clustered resource also names regions in @availability / @cluster,
      # and a leftover name fails the mini-model's declaration check.
      supply_objects[[cm]] <- .lc_reregion(repo_supplies[[cm]], reg_all)
    } else {
      v <- .levcost_price_series(price, cm, hor_years) %||% 0
      supply_objects[[cm]] <- .levcost_priced_supply(cm, v, reg_all, hor_years,
                                                     base_year)
      if (verbose) .emit("Created supply for '", cm, "' (cost = ", v[[1]], ").")
    }
  }

  # ── 9.5. Zero-cost supply for input-type auxiliary commodities ─────────────
  # Auxiliary commodities consumed as inputs (cinp2ainp, act2ainp, etc.) need a
  # supply object so the mini-model balances; reuse from repo when possible.
  for (.cm in aux_inp_comms) {
    if (!is.null(supply_objects[[.cm]])) next   # already handled in step 9
    if (is.null(price[[.cm]]) && !is.null(repo_supplies[[.cm]])) {
      supply_objects[[.cm]] <- .lc_reregion(repo_supplies[[.cm]], reg_all)
    } else {
      # priced like the inputs when `price` names the aux commodity
      # (e.g. a charging-infrastructure cost per GWh); zero otherwise
      v <- .levcost_price_series(price, .cm, hor_years) %||% 0
      supply_objects[[.cm]] <- .levcost_priced_supply(.cm, v, reg_all, hor_years,
                                                      base_year)
      if (verbose) .emit("Created aux supply for '", .cm, "' (cost = ",
                           v[[1]], ").")
    }
  }

  # ── 9.7. Analytic (no-solve) path ──────────────────────────────────────────
  # The mini-model built below is a unit-demand annual LP with a closed-form
  # optimum; `.la_eval()` mirrors it equation by equation. Anything it
  # cannot represent is refused (never approximated): `method = "auto"` then
  # falls back to the solver, `method = "analytic"` errors.
  if (method != "solve") {
    to_named <- tech_objects
    if (is.null(names(to_named)))
      names(to_named) <- vapply(to_named, function(o) o@name, character(1))
    ctx <- list(
      tech_name = tech_name, object = object, tech_objects = to_named,
      has_variants = has_variants, vprov = vprov, region = region,
      out_comms = out_comms, all_out_comms = all_out_comms, group = group,
      has_grouped_output = has_grouped_output,
      share_up = share_up, share_lo = share_lo,
      in_comms = in_comms, in_groups = in_groups,
      in_group_comms = in_group_comms,
      in_share_up = in_share_up, in_share_lo = in_share_lo,
      aux_comms = aux_comms, aux_inp_comms = aux_inp_comms,
      hor_years = hor_years, base_year = base_year, discount = discount,
      timeframe = timeframe, as_scenario = as_scenario,
      do_frontier = do_frontier, frontier = frontier,
      supply_objects = supply_objects, levies = lv$levies,
      user_costs = user_costs, base_dvals = base_model_dvals, set = set,
      comm_label = paste(out_comms, collapse = "+"),
      verbose = verbose, prices = NULL)
    blk <- character(0)
    res <- tryCatch({
      prices <- list()
      for (cm in names(supply_objects))
        prices[[cm]] <- .la_supply_price(supply_objects[[cm]], hor_years, cm)
      ctx$prices <- prices
      blk <- .levcost_analytic_blockers(ctx)
      if (length(blk) == 0) .levcost_analytic_run(ctx) else NULL
    }, levcost_analytic_unsupported = function(e) {
      blk <<- unique(c(blk, conditionMessage(e)))
      NULL
    })
    if (!is.null(res)) {
      if (verbose) .emit("Levelized cost computed analytically (no solver).")
      return(res)
    }
    if (method == "analytic")
      stop("levcost(method = \"analytic\") cannot price '", tech_name, "': ",
           paste(blk, collapse = "; "), call. = FALSE)
    if (verbose)
      .emit("levcost(): analytic path unavailable (",
              paste(blk, collapse = "; "), "); using the solver.")
  }

  # ── 9.9. Backstop slack (dummy import) ─────────────────────────────────────
  # A unit-demand mini-model can be infeasible when the technology cannot serve
  # every timeslice on its own (e.g. solar at night on a sub-annual calendar). Enable
  # the model's built-in dummy-import slack (via config `@debug`) at a very high
  # cost for each output commodity, so the balance always closes; the technology
  # is still dispatched to its physical limit (the slack is far dearer than any
  # real cost), and the slack's cost is excluded from the LCOE, which is
  # normalised by the technology's own output.
  BACKSTOP_PRICE  <- 1e6
  backstop_debug  <- NULL
  if (isTRUE(backstop) && length(all_out_comms) > 0) {
    backstop_debug <- data.frame(
      comm = all_out_comms, region = NA_character_, year = NA_integer_,
      timeslice = NA_character_, dummyImport = BACKSTOP_PRICE, dummyExport = Inf,
      stringsAsFactors = FALSE)
  }

  # ── 10. Inner helpers ────────────────────────────────────────────────────────
  make_demands_ <- function(dvals, regions = reg_all) {
    lapply(setNames(names(dvals), names(dvals)), function(cm) {
      dv       <- max(dvals[[cm]], 1e-9)
      unit_val <- ""
      out_row  <- object@output[object@output$comm == cm, , drop = FALSE]
      if (nrow(out_row) > 0 && "unit" %in% names(out_row)) unit_val <- out_row$unit[1]
      # One unit of demand PER REGION: with a variant per region, each cell then
      # faces its own unit and they cannot compete for a shared one.
      newDemand(
        name      = paste0("DEM_", cm),
        commodity = cm,
        unit      = if (!is.na(unit_val)) unit_val else "",
        region    = regions,
        demand       = data.frame(region = regions, year = as.integer(base_year),
                               demand = dv, stringsAsFactors = FALSE)
      )
    })
  }

  # `techs`/`regions` default to every variant (the combined run); the sequential
  # fallback passes one cell at a time. Supplies are re-regioned to match, or the
  # model would reference regions it does not declare.
  build_and_solve_ <- function(demand_objs, suffix = "", techs = tech_objects,
                               regions = reg_all, debug_df = backstop_debug) {
    # Re-region unconditionally: the artificial per-variant regions of a
    # vintaged or clustered technology are never the model's real ones either,
    # so `regions == reg_all` is not a reason to skip this.
    sups <- lapply(supply_objects, .lc_reregion, regions = regions)
    wobj <- lapply(weather_objects, .lc_reregion, regions = regions)
    lobj <- .levcost_levies_of(
      lv$levies, vapply(techs, function(t) t@name, character(1)))
    uobj <- .levcost_costs_of(
      user_costs, vapply(techs, function(t) t@name, character(1)))
    mdl <- newModel(
      name     = paste0("levcost_", tech_name, suffix),
      desc     = paste0("Mini model for levelized cost of '", tech_name, "'"),
      data     = newRepository("repo_lc",
                   c(unname(commodity_objects), unname(techs),
                     unname(sups), unname(demand_objs),
                     unname(wobj), unname(lobj), unname(uobj))),
      region   = regions,
      discount = discount,
      calendar = calendar,
      horizon  = hor
    )
    if (!is.null(debug_df)) mdl@config@debug <- debug_df
    sn   <- paste0(".lc_", tech_name, suffix)
    # New mapping pipeline (see levcost_chain_): interpolate in memory, unfolded,
    # then write + run + read via solve_scenario() in one call. The scenario is
    # anchored in scratch (a caller-supplied `path` in `...` wins) and solved
    # transiently, so nothing lands in the project's scenarios store.
    iarg <- list(...)
    if (is.null(iarg[["path"]])) iarg$path <- .levcost_scratch_path(sn)
    if (is.null(iarg[["verbose"]]) && !isTRUE(verbose)) iarg$verbose <- 0
    scen <- do.call(interpolate_model,
                    c(list(mdl, name = sn, ondisk = FALSE, fold = FALSE), iarg))
    tryCatch(
      solve_scenario(scen, solver = solver, transient = TRUE,
                     verbose = isTRUE(verbose)),
      error = function(e) {
        if (!grepl("Solution files not found", conditionMessage(e), fixed = TRUE))
          stop(e)
        stop("levcost(): the mini-model of '", tech_name, "' has no solution. A ",
             "credit above the cost of an output (a subsidy, a negative cost, a ",
             "removed emission under a tax) makes it unbounded.\n",
             conditionMessage(e), call. = FALSE)
      })
  }

  # ── 11. Inner closure: extract LCOE from a solved scenario ──────────────────
  comm_label <- paste(out_comms, collapse = "+")
  group_val  <- if (!is.null(group)) group else NA_character_

  # `reg_filter` / `tech_label` restrict the extraction to ONE variant. Filtering
  # to a single region is what keeps every aggregation below a single-region
  # problem, so none of it needed to learn about vintages.
  levcost_extract_ <- function(sc, dem_vals, primary_comm = NULL,
                               reg_filter = NULL, tech_label = tech_name,
                               region_label = region) {
    sfget <- function(v) tryCatch({
      d <- getData(sc, name = v, merge = TRUE, process = FALSE, drop.zeros = FALSE,
                   timeframe = "lowest", wyear = "mean")   # annual totals; see .levcost_scenario_fuel
      if (is.null(d) || nrow(d) == 0) return(NULL)
      d <- as.data.frame(d)
      if (!is.null(reg_filter) && "region" %in% names(d)) {
        d <- d[!is.na(d$region) & d$region %in% reg_filter, , drop = FALSE]
        if (nrow(d) == 0) return(NULL)
        # Report against the real region, never the artificial variant label.
        d$region <- region_label
      }
      d
    }, error = function(e) NULL)
    tech_name <- tech_label   # shadows the outer name in the tables built below

    agg_yr <- function(df) {
      if (is.null(df) || nrow(df) == 0 || !"year" %in% names(df)) return(NULL)
      df$year <- as.integer(df$year)
      out <- aggregate(df[["value"]], by = list(year = df$year), FUN = sum, na.rm = TRUE)
      names(out)[2] <- "value"; out
    }

    use_act_norm <- is.null(primary_comm) && has_grouped_output
    comm_lbl <- if (!is.null(primary_comm)) primary_comm else
                  if (use_act_norm) "activity" else comm_label

    tc <- sfget("vTotalCost")
    if (is.null(tc) || nrow(tc) == 0) {
      lc_tbl <- data.frame(tech = tech_name, group = group_val, comm = comm_lbl,
                            region = region, year = NA_integer_, levcost = NA_real_,
                            stringsAsFactors = FALSE)
      return(list(levcost = lc_tbl, levcost_npv = NA_real_,
                  cost_breakdown = NULL, cost_breakdown_npv = NULL,
                  cost_yearly = NULL, levcost_per_act = NULL, scen = sc))
    }

    # Own system cost = total minus the backstop dummy-import cost. The slack only
    # covers timeslices the technology physically cannot serve; its (deliberately
    # huge) cost is not the technology's and must not enter the LCOE.
    tc_df  <- agg_yr(as.data.frame(tc))            # year, value
    imp_yr <- agg_yr(sfget("vDummyImportCost"))
    if (!is.null(imp_yr) && nrow(imp_yr) > 0) {
      mm <- merge(tc_df, imp_yr, by = "year", all.x = TRUE, suffixes = c("", "_imp"))
      mm$value_imp[is.na(mm$value_imp)] <- 0
      tc_df <- data.frame(year = as.integer(mm$year),
                          value = mm$value - mm$value_imp, stringsAsFactors = FALSE)
    }
    tc_df$year <- as.integer(tc_df$year)

    # Resolve normaliser: the technology's OWN output, so the LCOE is cost per
    # unit the technology actually produces (not per unit of demand, part of
    # which the backstop may serve).
    norm_yr  <- NULL
    prim_dem <- 1
    if (use_act_norm) {
      act_ag <- agg_yr(sfget("vTechAct"))
      if (!is.null(act_ag) && nrow(act_ag) > 0)
        norm_yr <- setNames(act_ag$value, as.character(act_ag$year))
    } else if (!is.null(primary_comm)) {
      prim_dem <- max(dem_vals[[primary_comm]], 1e-9)
    } else {
      out_d <- sfget("vTechOut")
      if (!is.null(out_d) && "comm" %in% names(out_d))
        out_d <- out_d[out_d$comm %in% out_comms, , drop = FALSE]
      out_ag <- agg_yr(out_d)
      if (!is.null(out_ag) && nrow(out_ag) > 0 &&
          all(is.finite(out_ag$value)) && all(out_ag$value > 0))
        norm_yr <- setNames(out_ag$value, as.character(out_ag$year))
      else
        prim_dem <- max(sum(unlist(dem_vals)), 1e-9)
    }

    normalise_ <- function(yr_int, val) {
      if (!is.null(norm_yr)) {
        # unnamed: a year with a cost and no output has no entry, and its NA
        # name would become an NA row name in the tables built from this
        nrm <- unname(norm_yr[as.character(yr_int)])
        ifelse(is.finite(nrm) & nrm > 0, val / nrm, NA_real_)
      } else {
        val / prim_dem
      }
    }

    lc_tbl <- tc_df
    names(lc_tbl)[names(lc_tbl) == "value"] <- "levcost"
    lc_tbl$levcost <- normalise_(lc_tbl$year, lc_tbl$levcost)
    lc_tbl$tech  <- tech_name; lc_tbl$group <- group_val; lc_tbl$comm <- comm_lbl
    lc_tbl$region <- region
    cf <- c("tech", "group", "comm", "region", "year", "levcost")
    lc_tbl <- lc_tbl[, c(cf, setdiff(names(lc_tbl), cf)), drop = FALSE]

    # NPV LCOE
    tc_agg  <- aggregate(value ~ year,
                         data.frame(year = as.integer(tc_df$year), value = tc_df$value),
                         sum, na.rm = TRUE)
    yr_int  <- tc_agg$year
    te_npv  <- yr_int - as.integer(base_year)
    dsc_tc  <- (1 + discount)^te_npv
    npv_num <- sum(ifelse(is.finite(dsc_tc) & dsc_tc > 0, tc_agg$value / dsc_tc, 0))

    npv_act_for_act <- NULL
    if (!is.null(norm_yr)) {
      qty_yr  <- norm_yr[as.character(yr_int)]
      npv_den <- sum(ifelse(is.finite(dsc_tc) & dsc_tc > 0 & is.finite(qty_yr),
                            qty_yr / dsc_tc, 0))
      npv_act_for_act <- npv_den
    } else if (!is.null(primary_comm)) {
      cact2cout_val <- NA_real_
      if (nrow(object@ceff) > 0 && "cact2cout" %in% names(object@ceff)) {
        r <- object@ceff$cact2cout[object@ceff$comm == primary_comm &
                                   !is.na(object@ceff$cact2cout)]
        if (length(r) > 0) cact2cout_val <- as.numeric(r[1])
      }
      act_fr <- agg_yr(sfget("vTechAct"))
      if (!is.null(act_fr) && nrow(act_fr) > 0 &&
          is.finite(cact2cout_val) && cact2cout_val > 0) {
        dsc_fr  <- (1 + discount)^(act_fr$year - as.integer(base_year))
        npv_act <- sum(ifelse(is.finite(dsc_fr) & dsc_fr > 0 & is.finite(act_fr$value),
                              act_fr$value / dsc_fr, 0))
        npv_den <- npv_act * cact2cout_val
        npv_act_for_act <- npv_act
      } else {
        npv_den <- prim_dem * sum(ifelse(is.finite(dsc_tc) & dsc_tc > 0, 1 / dsc_tc, 0))
      }
    } else {
      npv_den <- prim_dem * sum(ifelse(is.finite(dsc_tc) & dsc_tc > 0, 1 / dsc_tc, 0))
    }
    lc_npv <- if (is.finite(npv_den) && npv_den > 0) npv_num / npv_den else NA_real_

    # Cost components
    param_var_cost_ <- function(pname, vname) {
      p <- sfget(pname); v <- sfget(vname)
      if (is.null(p) || is.null(v) || nrow(p) == 0 || nrow(v) == 0) return(NULL)
      jc <- intersect(c("year", "region", "tech", "timeslice"), intersect(names(p), names(v)))
      m  <- merge(p[, c(jc, "value"), drop = FALSE],
                  v[, c(jc, "value"), drop = FALSE],
                  by = jc, suffixes = c("_p", "_v"))
      if (nrow(m) == 0) return(NULL)
      agg_yr(data.frame(year = m$year, value = m$value_p * m$value_v,
                        stringsAsFactors = FALSE))
    }

    fixom_val <- agg_yr(sfget("vTechFixom"))
    varom_val <- agg_yr(sfget("vTechVarom"))
    if (is.null(fixom_val)) fixom_val <- param_var_cost_("pTechFixom", "vTechCap")
    if (is.null(varom_val)) varom_val <- param_var_cost_("pTechVarom", "vTechAct")

    cmp_raw <- list(eac = agg_yr(sfget("vTechEac")),
                    fixom = fixom_val,
                    varom = varom_val,
                    input = agg_yr(sfget("vSupCost")))
    # A process that consumes anything reports an input cost, zero included.
    # A free input is priced at zero, and `cost = 0` equals pSupCost's default,
    # so the row is pruned and no vSupCost cell exists to read it back from --
    # without this the component is absent and the LCOE looks complete.
    if (is.null(cmp_raw$input) && length(c(in_comms, aux_inp_comms)) > 0)
      cmp_raw$input <- data.frame(year = as.integer(tc_df$year), value = 0)
    # NB: vDummyImportCost is the backstop slack and is deliberately excluded — it
    # is not part of the technology's own levelized cost.
    ex <- sfget("vExportRowCost")
    if (!is.null(ex)) {
      ea <- agg_yr(ex)
      if (!is.null(ea)) { ea$value <- -ea$value; cmp_raw[["export"]] <- ea }
    }

    if (length(lv$levies)) {
      # by the commodity charged; `tax` and `subsidy` hold the rest
      of <- .levcost_levy_comm(lv$levies)
      by_comp <- function(d, rest) {
        if (is.null(d) || !nrow(d)) return(NULL)
        k <- unname(of[as.character(d$levy)])
        data.frame(comp = ifelse(is.na(k), rest, k), year = d$year,
                   value = d$value, stringsAsFactors = FALSE)
      }
      lvc <- rbind(by_comp(sfget("vTaxCost"), "tax"),
                   by_comp(sfget("vSubsCost"), "subsidy"))
      for (k in unique(lvc$comp))
        cmp_raw[[k]] <- agg_yr(lvc[lvc$comp == k, c("year", "value"), drop = FALSE])
    }
    if (length(user_costs)) cmp_raw$user <- agg_yr(sfget("vUserCosts"))

    cbd <- do.call(rbind, Filter(Negate(is.null), lapply(names(cmp_raw), function(nm) {
      d <- cmp_raw[[nm]]; if (is.null(d)) return(NULL)
      data.frame(tech = tech_name, group = group_val, comm = comm_lbl,
                 region = region, year = as.integer(d$year),
                 component = nm, value = normalise_(as.integer(d$year), d$value),
                 stringsAsFactors = FALSE)
    })))
    if (!is.null(cbd)) rownames(cbd) <- NULL

    # Wide yearly table
    cost_yearly <- data.frame(tech = tech_name, group = group_val,
                              region = region, year = as.integer(tc_df$year),
                              total = tc_df$value, stringsAsFactors = FALSE)
    for (cnm in .levcost_comp_seq(names(cmp_raw))) {
      d <- cmp_raw[[cnm]]
      if (!is.null(d) && nrow(d) > 0) {
        dd <- data.frame(year = as.integer(d$year), v__ = d$value, stringsAsFactors = FALSE)
        names(dd)[2] <- cnm
        cost_yearly <- merge(cost_yearly, dd, by = "year", all.x = TRUE)
      }
    }
    act_raw <- agg_yr(sfget("vTechAct"))
    if (!is.null(act_raw) && nrow(act_raw) > 0) {
      cost_yearly <- merge(cost_yearly,
        data.frame(year = as.integer(act_raw$year), activity = act_raw$value,
                   stringsAsFactors = FALSE), by = "year", all.x = TRUE)
    }
    cap_raw <- agg_yr(sfget("vTechCap"))
    if (!is.null(cap_raw) && nrow(cap_raw) > 0) {
      cost_yearly <- merge(cost_yearly,
        data.frame(year = as.integer(cap_raw$year), capacity = cap_raw$value,
                   stringsAsFactors = FALSE), by = "year", all.x = TRUE)
    }
    out_raw <- sfget("vTechOut")
    if (!is.null(out_raw) && nrow(out_raw) > 0) {
      out_raw$year <- as.integer(out_raw$year)
      for (cm in unique(out_raw$comm)) {
        oa <- aggregate(value ~ year, out_raw[out_raw$comm == cm, ], sum, na.rm = TRUE)
        names(oa)[2] <- paste0("out_", cm)
        cost_yearly <- merge(cost_yearly, oa, by = "year", all.x = TRUE)
      }
    }
    inp_raw <- sfget("vTechInp")
    if (!is.null(inp_raw) && nrow(inp_raw) > 0) {
      inp_raw$year <- as.integer(inp_raw$year)
      for (cm in unique(inp_raw$comm)) {
        ia <- aggregate(value ~ year, inp_raw[inp_raw$comm == cm, ], sum, na.rm = TRUE)
        names(ia)[2] <- paste0("inp_", cm)
        cost_yearly <- merge(cost_yearly, ia, by = "year", all.x = TRUE)
      }
    }
    cy_front <- c("tech", "group", "region", "year")
    cost_yearly <- cost_yearly[, c(cy_front, setdiff(names(cost_yearly), cy_front)),
                               drop = FALSE]
    rownames(cost_yearly) <- NULL

    # NPV component breakdown
    cbd_npv <- NULL
    if (is.finite(lc_npv) && is.finite(npv_den) && npv_den > 0) {
      npv_parts <- Filter(Negate(is.null), lapply(names(cmp_raw), function(nm) {
        d <- cmp_raw[[nm]]; if (is.null(d) || nrow(d) == 0) return(NULL)
        d$te_c  <- as.integer(d$year) - as.integer(base_year)
        d$dsc_c <- (1 + discount)^d$te_c
        vld_c   <- is.finite(d$value) & is.finite(d$dsc_c) & d$dsc_c > 0
        pv      <- if (any(vld_c)) sum(d$value[vld_c] / d$dsc_c[vld_c]) else NA_real_
        data.frame(tech = tech_name, group = group_val, comm = comm_lbl,
                   component = nm, value = pv / npv_den, stringsAsFactors = FALSE)
      }))
      if (length(npv_parts) > 0) {
        cbd_npv <- do.call(rbind, npv_parts)
        rownames(cbd_npv) <- NULL
      }
    }

    # Per-activity NPV breakdown (for frontier scenarios)
    cbd_npv_per_act <- NULL
    if (!is.null(npv_act_for_act) && is.finite(npv_act_for_act) && npv_act_for_act > 0) {
      if (isTRUE(all.equal(npv_act_for_act, npv_den, tolerance = 1e-9))) {
        cbd_npv_per_act <- cbd_npv
      } else {
        pa_parts <- Filter(Negate(is.null), lapply(names(cmp_raw), function(nm) {
          d <- cmp_raw[[nm]]; if (is.null(d) || nrow(d) == 0) return(NULL)
          d$te_c  <- as.integer(d$year) - as.integer(base_year)
          d$dsc_c <- (1 + discount)^d$te_c
          vld_c   <- is.finite(d$value) & is.finite(d$dsc_c) & d$dsc_c > 0
          pv      <- if (any(vld_c)) sum(d$value[vld_c] / d$dsc_c[vld_c]) else NA_real_
          data.frame(tech = tech_name, group = group_val, comm = comm_lbl,
                     component = nm, value = pv / npv_act_for_act,
                     stringsAsFactors = FALSE)
        }))
        if (length(pa_parts) > 0) {
          cbd_npv_per_act <- do.call(rbind, pa_parts)
          rownames(cbd_npv_per_act) <- NULL
        }
      }
    }

    # Per-activity LCOE (grouped-output only)
    lc_act <- NULL
    if (has_grouped_output) {
      act_ag2 <- if (!is.null(norm_yr))
        data.frame(year = as.integer(names(norm_yr)), value = unname(norm_yr),
                   stringsAsFactors = FALSE)
      else agg_yr(sfget("vTechAct"))
      if (!is.null(act_ag2) && nrow(act_ag2) > 0) {
        mrg <- merge(tc_df[, c("year", "value"), drop = FALSE], act_ag2,
                     by = "year", suffixes = c("_cost", "_act"))
        mrg$lca <- ifelse(is.finite(mrg$value_act) & mrg$value_act != 0,
                          mrg$value_cost / mrg$value_act, NA_real_)
        lc_act <- data.frame(
          tech = tech_name, group = group_val, comm = comm_lbl, region = region,
          year = as.integer(mrg$year), activity = mrg$value_act,
          cost = mrg$value_cost, levcost_per_act = mrg$lca,
          stringsAsFactors = FALSE
        )
      }
    }

    list(levcost = lc_tbl, levcost_npv = lc_npv,
         cost_breakdown = cbd, cost_breakdown_npv = cbd_npv,
         cost_breakdown_npv_per_act = cbd_npv_per_act,
         cost_yearly = cost_yearly,
         levcost_per_act = lc_act, scen = sc)
  }

  # ── 12. Base solve ───────────────────────────────────────────────────────────
  base_lcoe_dvals  <- base_model_dvals[out_comms]
  demand_objects   <- make_demands_(base_model_dvals)
  if (verbose) for (cm in all_out_comms) .emit("Created unit demand for '", cm, "'.")

  # ── 12a. Per-variant path ──────────────────────────────────────────────────
  # All cells ride in ONE model (each in its own region), then each is extracted
  # by filtering to its region. `run = "sequential"` -- or a combined run that
  # will not solve -- falls back to one model per cell, so a single bad cell
  # cannot take the rest down.
  if (has_variants) {
    okay <- function(s) !is.null(s) && isTRUE(s@status$optimal)

    scen_all <- NULL
    if (run == "single") {
      scen_all <- tryCatch(build_and_solve_(demand_objects),
                           error = function(e) {
                             if (verbose) .emit("Combined run errored: ",
                                                  conditionMessage(e)); NULL })
      if (!okay(scen_all) && is.null(backstop_debug) && length(all_out_comms) > 0) {
        # Retry once with the dummy-import slack enabled, which is the usual cure
        # for a cell that cannot serve every timeslice on its own.
        if (verbose) .emit("Combined run did not solve; retrying with dummy import.")
        retry_debug <- data.frame(
          comm = all_out_comms, region = NA_character_, year = NA_integer_,
          timeslice = NA_character_, dummyImport = BACKSTOP_PRICE, dummyExport = Inf,
          stringsAsFactors = FALSE)
        scen_all <- tryCatch(
          build_and_solve_(demand_objects, suffix = "_bs", debug_df = retry_debug),
          error = function(e) NULL)
      }
    }

    var_scens <- NULL
    if (!okay(scen_all)) {
      if (run == "single" && verbose)
        .emit("Falling back to one model per variant.")
      var_scens <- vector("list", length(tech_objects))
      names(var_scens) <- names(tech_objects)
      consecutive <- 0L
      for (i in seq_along(tech_objects)) {
        if (consecutive >= max_failures) {
          warning("Stopped after ", max_failures, " consecutive failed variant ",
                  "solves; skipped: ",
                  paste(names(tech_objects)[i:length(tech_objects)], collapse = ", "),
                  call. = FALSE)
          break
        }
        s <- tryCatch(
          build_and_solve_(
            make_demands_(base_model_dvals, regions = reg_v[i]),
            suffix = paste0("_v", i),
            techs  = tech_objects[i], regions = reg_v[i]),
          error = function(e) NULL)
        if (okay(s)) { var_scens[[i]] <- s; consecutive <- 0L }
        else consecutive <- consecutive + 1L
      }
    }

    per_variant <- list()
    for (i in seq_along(tech_objects)) {
      sc_i <- if (!is.null(var_scens)) var_scens[[i]] else scen_all
      if (!okay(sc_i)) {
        warning("Variant '", names(tech_objects)[i], "' did not solve; omitted.",
                call. = FALSE)
        next
      }
      res_i <- levcost_extract_(sc_i, base_lcoe_dvals,
                                reg_filter   = reg_v[i],
                                tech_label   = names(tech_objects)[i],
                                region_label = region)
      per_variant[[names(tech_objects)[i]]] <- .levcost_variant_result(
        res_i, name = names(tech_objects)[i], object = tech_objects[[i]],
        out_comms = out_comms, discount = discount,
        base_year = base_year, scen = sc_i) |>
        .levcost_as_set(set)
    }
    if (length(per_variant) == 0)
      stop("No variant of '", tech_name, "' produced a levelized cost.",
           call. = FALSE)

    return(.levcost_variants_object(per_variant, vprov, tech_name))
  }

  scen <- build_and_solve_(demand_objects)
  if (!isTRUE(scen@status$optimal))
    warning("Mini model for '", tech_name, "' did not solve to optimality. ",
            "LCOE results may be unreliable.")
  base_res           <- levcost_extract_(scen, base_lcoe_dvals)
  levcost_tbl        <- base_res$levcost
  levcost_npv        <- base_res$levcost_npv
  cost_breakdown     <- base_res$cost_breakdown
  cost_breakdown_npv <- base_res$cost_breakdown_npv
  cost_yearly        <- base_res$cost_yearly
  levcost_per_act    <- base_res$levcost_per_act

  # ── 12.5. Frontier solves: one per output commodity corner ──────────────────
  frontier_raw <- list()
  if (do_frontier) {
    for (prim in out_comms) {
      si      <- if (is.finite(share_up[[prim]])) share_up[[prim]] else 1 / length(out_comms)
      n_other <- length(out_comms) - 1
      dv_oth  <- if (n_other > 0) (1 - si) / n_other else 0
      dem_fr  <- setNames(rep(max(dv_oth, 1e-6), length(out_comms)), out_comms)
      dem_fr[[prim]] <- si
      dobj_fr  <- make_demands_(dem_fr)
      scen_fr  <- build_and_solve_(dobj_fr, suffix = paste0("_fr_", prim))
      if (!isTRUE(scen_fr@status$optimal))
        warning("Frontier scenario max_", prim, " for '", tech_name,
                "' did not solve to optimality.")
      fr_res <- levcost_extract_(scen_fr, dem_fr, primary_comm = prim)
      frontier_raw[[paste0("max_", prim)]] <- c(fr_res,
        list(primary_comm = prim, primary_input = NA_character_, dem_vals = dem_fr))
    }
  }

  # ── 12.7. Input frontier solves ──────────────────────────────────────────────
  if (do_frontier && length(in_groups) > 0) {
    inp_frontier_groups <- Filter(function(g) length(in_group_comms[[g]]) >= 2, in_groups)
    if (length(inp_frontier_groups) > 0) {
      original_ceff <- object@ceff
      for (prim_out in out_comms) {
        si_out  <- if (is.finite(share_up[[prim_out]])) share_up[[prim_out]] else
          1 / length(out_comms)
        n_oth   <- length(out_comms) - 1
        dv_oth  <- if (n_oth > 0) (1 - si_out) / n_oth else 0
        dem_ifr <- setNames(rep(max(dv_oth, 1e-6), length(out_comms)), out_comms)
        dem_ifr[[prim_out]] <- si_out
        dobj_ifr <- make_demands_(dem_ifr)

        for (grp in inp_frontier_groups) {
          grp_comms <- in_group_comms[[grp]]
          already_fixed <- character(0)
          if ("grp.share.fx" %in% names(original_ceff)) {
            for (cm in grp_comms) {
              rf <- original_ceff[original_ceff$comm == cm &
                !is.na(original_ceff$grp.share.fx), , drop = FALSE]
              if (nrow(rf) > 0) already_fixed <- c(already_fixed, cm)
            }
          }
          vary_comms <- setdiff(grp_comms, already_fixed)
          if (length(vary_comms) < 2) next

          for (prim_inp in vary_comms) {
            object@ceff <- original_ceff
            inp_su  <- in_share_up[[grp]][[prim_inp]]
            fx_val  <- if (is.finite(inp_su)) inp_su else 1.0
            other_comms <- setdiff(grp_comms, prim_inp)
            other_fx    <- if (length(other_comms) > 0) (1 - fx_val) / length(other_comms) else 0
            if (!"grp.share.fx" %in% names(object@ceff)) object@ceff$grp.share.fx <- NA_real_
            for (cm in grp_comms) {
              rows <- which(object@ceff$comm == cm)
              if (length(rows) > 0)
                object@ceff$grp.share.fx[rows] <- if (cm == prim_inp) fx_val else other_fx
            }
            # the corner replaces the declared bounds of the group
            for (bnd in intersect(c("grp.share.lo", "grp.share.up"), names(object@ceff)))
              object@ceff[[bnd]][object@ceff$comm %in% grp_comms] <- NA_real_
            suffix   <- paste0("_fr_", prim_out, "_", prim_inp)
            # the model is built from `tech_objects`, not from `object`
            tech_ifr <- lapply(tech_objects, function(t) {
              t@ceff <- object@ceff
              t
            })
            scen_ifr <- build_and_solve_(dobj_ifr, suffix = suffix, techs = tech_ifr)
            if (!isTRUE(scen_ifr@status$optimal))
              warning("Input frontier scenario max_", prim_out, "_max_", prim_inp,
                      " for '", tech_name, "' did not solve to optimality.")
            ifr_res <- levcost_extract_(scen_ifr, dem_ifr, primary_comm = prim_out)
            frontier_raw[[paste0("max_", prim_out, "_max_", prim_inp)]] <-
              c(ifr_res, list(primary_comm = prim_out,
                              primary_input = prim_inp,
                              dem_vals = dem_ifr))
            if (verbose) .emit("Input frontier: max_", prim_out, "_max_", prim_inp)
          }
        }
      }
      object@ceff <- original_ceff
    }
  }

  # ── 13. Frontier result assembly ─────────────────────────────────────────────
  frontier_df        <- NULL
  levcost_by_comm    <- NULL
  levcost_by_act     <- NULL
  levcost_by_act_cbd <- NULL

  if (length(frontier_raw) > 0) {
    bc_rows <- lapply(names(frontier_raw), function(sc_nm) {
      fr     <- frontier_raw[[sc_nm]]
      npv_df <- fr$cost_breakdown_npv
      if (is.null(npv_df)) return(NULL)
      npv_df$scenario      <- sc_nm
      npv_df$comm          <- fr$primary_comm
      npv_df$primary_input <- if (!is.null(fr$primary_input)) fr$primary_input else NA_character_
      npv_df
    })
    levcost_by_comm <- do.call(rbind, Filter(Negate(is.null), bc_rows))
    if (!is.null(levcost_by_comm)) rownames(levcost_by_comm) <- NULL

    act_rows <- lapply(names(frontier_raw), function(sc_nm) {
      fr     <- frontier_raw[[sc_nm]]
      lca_df <- fr$levcost_per_act
      if (is.null(lca_df) || nrow(lca_df) == 0) return(NULL)
      lca_df$te  <- lca_df$year - as.integer(base_year)
      lca_df$dsc <- (1 + discount)^lca_df$te
      vld_cost <- is.finite(lca_df$cost)     & is.finite(lca_df$dsc) & lca_df$dsc > 0
      vld_act  <- is.finite(lca_df$activity) & is.finite(lca_df$dsc) & lca_df$dsc > 0
      npv_cost <- if (any(vld_cost)) sum(lca_df$cost[vld_cost]     / lca_df$dsc[vld_cost]) else NA_real_
      npv_act  <- if (any(vld_act))  sum(lca_df$activity[vld_act]  / lca_df$dsc[vld_act])  else NA_real_
      npv_lca  <- if (is.finite(npv_act) && npv_act > 0) npv_cost / npv_act else NA_real_
      data.frame(
        tech = lca_df$tech[1], group = lca_df$group[1],
        scenario = sc_nm, primary_comm  = fr$primary_comm,
        primary_input = if (!is.null(fr$primary_input)) fr$primary_input else NA_character_,
        npv_act = npv_lca, stringsAsFactors = FALSE
      )
    })
    levcost_by_act <- do.call(rbind, Filter(Negate(is.null), act_rows))
    if (!is.null(levcost_by_act)) rownames(levcost_by_act) <- NULL

    act_cbd_rows <- lapply(names(frontier_raw), function(sc_nm) {
      fr     <- frontier_raw[[sc_nm]]
      cbd_pa <- fr$cost_breakdown_npv_per_act
      if (is.null(cbd_pa) || nrow(cbd_pa) == 0) return(NULL)
      cbd_pa$scenario      <- sc_nm
      cbd_pa$primary_comm  <- fr$primary_comm
      cbd_pa$primary_input <- if (!is.null(fr$primary_input)) fr$primary_input else NA_character_
      cbd_pa
    })
    levcost_by_act_cbd <- do.call(rbind, Filter(Negate(is.null), act_cbd_rows))
    if (!is.null(levcost_by_act_cbd)) rownames(levcost_by_act_cbd) <- NULL

    # 2D production frontier table (only for 2-output-commodity grouped techs)
    if (length(out_comms) == 2) {
      c1 <- out_comms[1]; c2 <- out_comms[2]
      sfget_fr <- function(sc, v) tryCatch({
        d <- getData(sc, name = v, merge = TRUE, process = FALSE, drop.zeros = FALSE,
                   timeframe = "lowest", wyear = "mean")   # annual totals; see .levcost_scenario_fuel
        if (is.null(d) || nrow(d) == 0) return(NULL); as.data.frame(d)
      }, error = function(e) NULL)

      out_only_names <- names(frontier_raw)[vapply(frontier_raw, function(fr)
        is.null(fr$primary_input) || is.na(fr$primary_input), logical(1))]
      fr_pts <- do.call(rbind, lapply(out_only_names, function(sc_nm) {
        fr   <- frontier_raw[[sc_nm]]
        sc   <- fr$scen
        tout <- sfget_fr(sc, "vTechOut")
        if (is.null(tout)) return(NULL)
        tout$year <- as.integer(tout$year)
        agg <- aggregate(value ~ comm + year, tout, sum, na.rm = TRUE)
        tc_f <- sfget_fr(sc, "vTotalCost")
        if (is.null(tc_f)) return(NULL)
        tc_f$year <- as.integer(tc_f$year)
        do.call(rbind, lapply(unique(agg$year), function(yr) {
          p1 <- agg$value[agg$comm == c1 & agg$year == yr]
          p2 <- agg$value[agg$comm == c2 & agg$year == yr]
          tc <- tc_f$value[tc_f$year == yr]
          data.frame(
            scenario   = sc_nm, year = yr,
            prod_comm1 = if (length(p1) > 0) p1[1] else NA_real_,
            prod_comm2 = if (length(p2) > 0) p2[1] else NA_real_,
            total_cost = if (length(tc) > 0) tc[1] else NA_real_,
            stringsAsFactors = FALSE
          )
        }))
      }))
      if (!is.null(fr_pts) && nrow(fr_pts) > 0) {
        fr_pts$tech           <- tech_name
        fr_pts$comm1          <- c1
        fr_pts$comm2          <- c2
        fr_pts$share_up_comm1 <- share_up[[c1]]
        fr_pts$share_up_comm2 <- share_up[[c2]]
        frontier_df <- fr_pts; rownames(frontier_df) <- NULL
      }
    }
  }

  # ── 13.5. Geometric share constraint segments ─────────────────────────────────
  input_frontier <- tech_share_frontier(object)

  # ── 13.9. Technology units ────────────────────────────────────────────────────
  tech_units <- .levcost_tech_units(object, out_comms)

  # ── 14. Return ────────────────────────────────────────────────────────────────
  lc_name <- tech_name
  result <- list(
    levcost            = levcost_tbl,
    levcost_npv        = setNames(levcost_npv, lc_name),
    cost_breakdown     = cost_breakdown,
    cost_breakdown_npv = cost_breakdown_npv,
    levcost_per_act    = levcost_per_act,
    cost_yearly        = cost_yearly,
    frontier           = frontier_df,
    levcost_by_comm    = levcost_by_comm,
    levcost_by_act     = levcost_by_act,
    levcost_by_act_cbd = levcost_by_act_cbd,
    input_frontier     = input_frontier,
    discount           = discount,
    base_year          = as.integer(base_year),
    units              = tech_units,
    scenario           = scen
  )
  class(result) <- c("levcost", "list")
  result <- .levcost_as_set(result, set)
  if (as_scenario) {
    keep <- setdiff(names(result), c("discount", "base_year", "units", "scenario"))
    scen@misc[keep] <- unclass(result)[keep]
    scen@misc$levcost_npv <- unname(result$levcost_npv)
    return(scen)
  }
  result
}

# ── gg_share_frontier ─────────────────────────────────────────────────────────

#' Plot feasible share-mix diagram for technology inputs/outputs
#'
#' Builds the diagonal share-mix chart from a \code{\link{tech_share_frontier}}
#' data.frame.  Returns a named list of class \code{"share_frontier_plots"} of
#' \code{ggplot2} objects, one per (direction × group).
#'
#' @param object data.frame from \code{tech_share_frontier()}.
#' @param title  Optional character string prepended to each plot title.
#' @param base_size Integer. Base font size passed to \code{theme_energyRt()}.
#' @return A list of class \code{"share_frontier_plots"}, or \code{NULL}.
#' @export
#' @examples
#' # a co-firing plant whose biomass may cover at most 30% of the fuel group
#' chp <- newTechnology(
#'   "CHP",
#'   input   = data.frame(comm = c("COA", "BIO"), unit = "MWh", group = "fuel"),
#'   output  = data.frame(comm = "ELC", unit = "MWh"),
#'   units   = data.frame(capacity = "MW", activity = "MWh"),
#'   group   = data.frame(group = "fuel", unit = "MWh"),
#'   ceff    = data.frame(comm = c("COA", "BIO"), cinp2use = c(0.40, 0.35),
#'                        grp.share.up = c(1, 0.3)),
#'   cap2act = 8760
#' )
#'
#' # one ggplot per (direction x group)
#' p <- gg_share_frontier(tech_share_frontier(chp))
#' names(p)
#' p[[1]]
gg_share_frontier <- function(object, title = NULL, base_size = 11L) {
  if (is.null(object) || nrow(object) == 0) return(NULL)
  check_package("ggplot2")

  if (!"share_lo_eff" %in% names(object)) object$share_lo_eff <- object$share_lo
  if (!"share_hi_eff" %in% names(object)) object$share_hi_eff <- object$share_hi
  if (!"n_in_group"  %in% names(object)) object$n_in_group    <- NA_integer_

  dir_cols <- c(input = "#E84B35", output = "#4E79A7")

  .diagonal_layers <- function(col) {
    list(
      ggplot2::annotate("segment",
        x = 0, xend = 1, y = 1, yend = 0,
        colour = "grey80", linewidth = 0.5, linetype = "solid"),
      ggplot2::geom_rect(
        ggplot2::aes(xmin = share_lo_eff, xmax = share_hi_eff, ymin = 0, ymax = 1),
        fill = col, alpha = 0.12),
      ggplot2::geom_segment(
        ggplot2::aes(x = share_lo_eff, xend = share_hi_eff,
                     y = 1 - share_lo_eff, yend = 1 - share_hi_eff),
        colour = col, linewidth = 2.2),
      ggplot2::geom_point(
        ggplot2::aes(x = share_lo_eff, y = 1 - share_lo_eff),
        colour = col, size = 2.5, shape = 16),
      ggplot2::geom_point(
        ggplot2::aes(x = share_hi_eff, y = 1 - share_hi_eff),
        colour = col, size = 2.5, shape = 16),
      ggplot2::geom_text(
        ggplot2::aes(x = share_lo_eff, y = 1 - share_lo_eff,
                     label = paste0(round(share_lo_eff * 100), "%")),
        hjust = 1.25, vjust = 0.5, size = 2.5, colour = col),
      ggplot2::geom_text(
        ggplot2::aes(x = share_hi_eff, y = 1 - share_hi_eff,
                     label = paste0(round(share_hi_eff * 100), "%")),
        hjust = -0.25, vjust = 0.5, size = 2.5, colour = col)
    )
  }

  .base_scales <- function(x_name, y_name) {
    list(
      ggplot2::coord_fixed(ratio = 1, xlim = c(0, 1), ylim = c(0, 1),
                           expand = TRUE, clip = "off"),
      ggplot2::scale_x_continuous(
        name = x_name, breaks = c(0, 0.25, 0.5, 0.75, 1),
        labels = function(x) paste0(round(x * 100), "%")),
      ggplot2::scale_y_continuous(
        name = y_name, breaks = c(0, 0.25, 0.5, 0.75, 1),
        labels = function(x) paste0(round(x * 100), "%")),
      theme_energyRt(base_size = base_size),
      ggplot2::theme(
        panel.grid.minor = ggplot2::element_blank(),
        strip.text       = ggplot2::element_text(size = 7),
        axis.title       = ggplot2::element_text(size = 8, face = "bold"),
        plot.title       = ggplot2::element_text(size = 8, colour = "grey30",
                                                 hjust = 0.5, face = "bold"),
        plot.margin      = ggplot2::margin(4, 8, 4, 4))
    )
  }

  all_plots <- list()
  for (dir in c("input", "output")) {
    sub_dir <- object[object$direction == dir, , drop = FALSE]
    if (nrow(sub_dir) == 0L) next
    col <- dir_cols[[dir]]
    for (grp in unique(sub_dir$group)) {
      sub <- sub_dir[sub_dir$group == grp, , drop = FALSE]
      n_g <- if (!is.na(sub$n_in_group[1])) sub$n_in_group[1] else nrow(sub)
      plot_title <- if (!is.null(title)) paste0(title, "  |  ", dir, ": ", grp)
                    else paste0(dir, ": ", grp)
      if (n_g == 2L) {
        row1 <- sub[1L, , drop = FALSE]
        p <- ggplot2::ggplot(row1) +
          .diagonal_layers(col) +
          .base_scales(x_name = row1$comm[1], y_name = row1$others[1]) +
          ggplot2::labs(title = plot_title)
      } else {
        sub$facet_lab <- paste0(sub$comm, "\nvs. ", sub$others)
        p <- ggplot2::ggplot(sub) +
          .diagonal_layers(col) +
          ggplot2::facet_wrap(~facet_lab) +
          .base_scales(x_name = "Share of commodity", y_name = "Share of rest") +
          ggplot2::labs(title = plot_title)
      }
      all_plots[[paste(dir, grp, sep = ":::")]] <- p
    }
  }
  if (length(all_plots) == 0L) return(NULL)
  n_total <- length(all_plots)
  if (n_total > 16L) all_plots <- all_plots[seq_len(16L)]
  n_panels <- length(all_plots)
  attr(all_plots, "n_per_row") <- min(n_panels, 4L)
  attr(all_plots, "n_panels")  <- n_panels
  attr(all_plots, "n_total")   <- n_total
  class(all_plots) <- c("share_frontier_plots", "list")
  all_plots
}

#' @method print share_frontier_plots
#' @export
print.share_frontier_plots <- function(x, ...) {
  if (requireNamespace("patchwork", quietly = TRUE)) {
    n_per_row <- attr(x, "n_per_row")
    if (is.null(n_per_row)) n_per_row <- min(length(x), 4L)
    print(patchwork::wrap_plots(x, ncol = n_per_row))
  } else {
    for (p in x) print(p)
  }
  invisible(x)
}

# ── autoplot / print methods ────────────────────────────────────────────────────
# autoplot() is the ggplot2 generic; energyRt registers its methods against it
# with the fully-qualified S3method(ggplot2::autoplot, <class>) form (delayed
# registration, no hard ggplot2 dependency). Users call it via library(ggplot2).

.levcost_comp_order  <- c("eac", "fixom", "varom", "retirement", "input",
                          "import", "export", "trade", "tax", "subsidy",
                          "emission", "user", "shortfall", "unserved")
# The components `x` in the order of the chart. One that is not in the list is
# a commodity a tax or a subsidy is charged on; these stand before `tax`.
#' @noRd
.levcost_comp_seq <- function(x) {
  x <- unique(as.character(x))
  x <- x[!is.na(x)]
  i <- match("tax", .levcost_comp_order)
  c(intersect(.levcost_comp_order[seq_len(i - 1L)], x),
    sort(setdiff(x, .levcost_comp_order)),
    intersect(.levcost_comp_order[i:length(.levcost_comp_order)], x))
}
# The label of each component: a commodity is named as it is.
#' @noRd
.levcost_comp_label <- function(x) {
  x <- as.character(x)
  lab <- unname(.levcost_comp_labels[x])
  lab[is.na(lab)] <- x[is.na(lab)]
  stats::setNames(lab, x)
}
# the first component of the order stands on the axis
.levcost_stack <- function() ggplot2::position_stack(reverse = TRUE)
.levcost_comp_labels <- c(eac    = "EAC (Annualised Inv.)",
                           fixom  = "Fixed O&M",
                           varom  = "Variable O&M",
                           input  = "Input cost",
                           import = "Import",
                           export = "Export (credit)",
                           tax    = "Tax",
                           subsidy = "Subsidy (credit)",
                           emission = "Emission price",
                           user = "User costs",
                           retirement = "Early retirement",
                           trade = "Trade between regions",
                           shortfall = "Storage shortfall",
                           unserved = "Unserved (slack)")

# A cost unit split at its first slash: `USD/MWh`, `USD/(MWh)`, or `USD` alone.
#' @noRd
.levcost_split_unit <- function(u) {
  p <- regmatches(u, regexec("^([^/]+)/(.+)$", u))[[1]]
  if (length(p) != 3L) return(list(cost = trimws(u), per = ""))
  list(cost = trimws(p[2]), per = trimws(gsub("^ *[(](.*)[)] *$", "\\1", p[3])))
}

# `cost_unit` as an axis label: NULL, the units of the results themselves, where
# one of them is not in it or where it names a currency alone.
#' @noRd
.levcost_axis_unit <- function(results, cost_unit = NULL) {
  if (is.null(cost_unit) || !grepl("/", cost_unit, fixed = TRUE)) return(NULL)
  if (all(vapply(results, function(lc) identical(lc$units$cost_unit, cost_unit),
                 logical(1)))) cost_unit
}

# A result in another cost unit. The numbers are converted from the currency and
# the output unit the result declares; `cost_unit` without a denominator changes
# the currency alone. A result that declares no currency takes `cost_unit` as
# the name of its unit, its numbers unchanged. Where the two units cannot be
# converted the result is returned as it is, with a warning.
#
# `$units$cost_unit` records the unit the numbers are in.
#' @noRd
.levcost_in_unit <- function(lc, cost_unit = NULL, cost_unit_comm = NULL) {
  if (is.null(cost_unit) || !nzchar(cost_unit) || is.null(lc)) return(lc)
  if (inherits(lc, "levcost_list"))
    return(.levcost_map(lc, .levcost_in_unit, cost_unit, cost_unit_comm))
  if (!inherits(lc, "levcost")) return(lc)
  u <- lc$units
  chr <- function(v) {
    v <- as.character(v)
    if (length(v) && !is.na(v[1]) && nzchar(v[1])) v[1] else ""
  }
  to <- .levcost_split_unit(cost_unit)
  to_comm <- if (!is.null(cost_unit_comm) && nzchar(cost_unit_comm))
    .levcost_split_unit(cost_unit_comm) else to
  from <- chr(u$costs)
  if (!nzchar(from)) from <- chr(u$currency)
  out_u <- if (is.data.frame(u)) character() else unlist(u$output)
  per <- function(cm) {
    v <- if (cm %in% names(out_u)) chr(out_u[[cm]]) else ""
    if (nzchar(v)) v else chr(u$activity)
  }
  if (nzchar(from)) {
    factor_of <- function(cm, to) {
      p <- per(cm)
      if (nzchar(to$per) && !nzchar(p)) return(NA_real_)
      tryCatch(convert(if (nzchar(to$per)) paste0(from, "/", p) else from,
                       if (nzchar(to$per)) paste0(to$cost, "/", to$per) else to$cost),
               error = function(e) NA_real_)
    }
    lbl <- chr(lc$levcost$comm)
    k <- factor_of(lbl, to)
    k_act <- if (is.null(lc$levcost_by_act)) k else factor_of("", to)
    cms <- unique(as.character(lc$levcost_by_comm$comm))
    k_comm <- vapply(cms, factor_of, numeric(1), to = to_comm)
    if (anyNA(c(k, k_act, k_comm))) {
      warning("levcost: cannot convert '", from,
              if (nzchar(per(lbl))) paste0("/", per(lbl)), "' to '", cost_unit,
              "'; the numbers stay in their own unit.", call. = FALSE)
      return(lc)
    }
    mul <- function(d, col, k) {
      if (!is.null(d) && col %in% names(d)) d[[col]] <- d[[col]] * k
      d
    }
    lc$levcost <- mul(lc$levcost, "levcost", k)
    lc$levcost_npv <- lc$levcost_npv * k
    lc$cost_breakdown <- mul(lc$cost_breakdown, "value", k)
    lc$cost_breakdown_npv <- mul(lc$cost_breakdown_npv, "value", k)
    lc$levcost_per_act <- mul(lc$levcost_per_act, "levcost_per_act", k_act)
    lc$levcost_by_act <- mul(lc$levcost_by_act, "npv_act", k_act)
    lc$levcost_by_act_cbd <- mul(lc$levcost_by_act_cbd, "value", k_act)
    lc$levcost_by_comm <- mul(lc$levcost_by_comm, "value",
                              unname(k_comm[as.character(lc$levcost_by_comm$comm)]))
  }
  if (is.null(u)) u <- list()
  u$costs <- to$cost
  if (nzchar(to$per)) {
    if (is.data.frame(u)) u$unit <- to$per
    u$activity <- to$per
    if (length(out_u)) u$output[] <- to$per
    if (length(out_u) && !identical(to, to_comm)) u$output[] <- to_comm$per
  }
  u$cost_unit <- cost_unit
  lc$units <- u
  lc
}

#' @method print levcost
#' @export
print.levcost <- function(x, ...) {
  cat("levcost\n")
  cat("  Technology:  ", names(x$levcost_npv), "\n", sep = "")
  cat("  NPV LCOE:    ", round(x$levcost_npv, 4), "\n", sep = "")
  if (!is.null(x$cost_breakdown_npv) && nrow(x$cost_breakdown_npv) > 0) {
    cat("  Components:  ")
    cat(paste(x$cost_breakdown_npv$component, collapse = ", "), "\n")
  }
  yr <- x$levcost$year[!is.na(x$levcost$year)]
  if (length(yr) > 0)
    cat("  Years:       ", min(yr), "\u2013", max(yr), " (", length(yr), ")\n", sep = "")
  cat("  Discount:    ", x$discount * 100, "%\n", sep = "")
  cat("  Frontier:    ", if (!is.null(x$frontier)) "yes" else "no (run with frontier=TRUE)", "\n", sep = "")
  invisible(x)
}

#' @method print levcost_list
#' @export
print.levcost_list <- function(x, ...) {
  cat("levcost_list (", length(x), " processes)\n", sep = "")
  # a process with variants is a list of its own; one of a region, named by it
  # or `<process>@<region>`, passes the region on to the names of its variants
  one <- function(v, nm) {
    if (inherits(v, "levcost_list")) {
      region <- sub("^.*@", "", nm)
      for (k in names(v))
        one(v[[k]], if (startsWith(k, region)) k else paste0(k, "@", region))
      return(invisible())
    }
    npv <- tryCatch(as.numeric(v$levcost_npv)[1], error = function(e) NA_real_)
    cat("  ", nm, ": ", round(npv, 4), "\n", sep = "")
  }
  for (nm in names(x)) one(x[[nm]], nm)
  invisible(x)
}

#' @exportS3Method ggplot2::autoplot
autoplot.levcost <- function(object,
                             type = c("components", "npv", "totals",
                                      "frontier", "input_frontier"),
                             year = NULL,
                             cost_unit = NULL,
                             cost_unit_comm = NULL,
                             ...) {
  check_package("ggplot2")
  type  <- match.arg(type)
  if (!identical(object$units$cost_unit, cost_unit))
    object <- .levcost_in_unit(object, cost_unit, cost_unit_comm)
  cost_unit <- .levcost_axis_unit(list(object), cost_unit)
  npv   <- as.numeric(object$levcost_npv)
  title <- paste0("Levelized Cost: ", names(object$levcost_npv))

  .parse_cu <- function(cu) {
    m <- regmatches(cu, regexec("^(.+)/\\((.+)\\)$", cu))[[1]]
    if (length(m) == 3) list(currency = m[2], denom = m[3])
    else list(currency = cu, denom = "")
  }
  .cost_axis_label <- function(cu, cu_comm = NULL) {
    p <- .parse_cu(cu)
    lbl <- if (nzchar(p$denom)) paste(p$currency, "per", p$denom) else p$currency
    if (!is.null(cu_comm) && nzchar(cu_comm)) {
      pc <- .parse_cu(cu_comm)
      if (nzchar(pc$denom)) lbl <- paste0(lbl, " or ", pc$denom)
    }
    lbl
  }
  if (!is.null(cost_unit) && nzchar(cost_unit)) {
    y_lbl_act  <- .cost_axis_label(cost_unit)
    y_lbl_both <- .cost_axis_label(cost_unit, cost_unit_comm)
  } else {
    # `currency` was `costs` up to 0.91; newest spelling first
    cu <- object$units$currency %||% object$units$costs %||% ""
    if (!nzchar(cu)) cu <- ""
    au <- if (!is.null(object$units$activity) && nzchar(object$units$activity)) object$units$activity else ""
    costs_lbl  <- if (nzchar(cu) && nzchar(au)) paste0(cu, " / ", au)
                  else if (nzchar(cu)) cu else ""
    # the output is not necessarily energy -- no hardwired "LCOE"
    y_lbl_act  <- if (nzchar(costs_lbl)) paste0("Levelized cost [", costs_lbl, "]") else "Levelized cost"
    y_lbl_both <- y_lbl_act
  }

  # ── frontier type ────────────────────────────────────────────────────────────
  if (type == "frontier") {
    df <- object$frontier
    if (is.null(df) || nrow(df) == 0) {
      .emit("No frontier data available. Run levcost() with frontier = TRUE ",
              "and a grouped technology with >= 2 output commodities with grp.share.up.")
      return(invisible(NULL))
    }
    yr_sel <- if (!is.null(year)) as.integer(year) else min(df$year, na.rm = TRUE)
    df_yr  <- df[df$year == yr_sel, , drop = FALSE]
    c1_lbl <- df_yr$comm1[1]; c2_lbl <- df_yr$comm2[1]
    su1    <- df_yr$share_up_comm1[1]; su2 <- df_yr$share_up_comm2[1]
    df_yr$label <- ifelse(
      df_yr$scenario == paste0("max_", c1_lbl),
      paste0("max ", c1_lbl, " (share \u2264 ", round(su1 * 100), "%)"),
      paste0("max ", c2_lbl, " (share \u2264 ", round(su2 * 100), "%)")
    )
    lca_df <- object$levcost_by_act
    df_yr$levcost_label <- sapply(df_yr$scenario, function(sc_nm) {
      if (is.null(lca_df)) return("")
      base_val  <- lca_df$npv_act[match(sc_nm, lca_df$scenario)]
      prim_comm <- sub("^max_", "", sc_nm)
      inp_rows  <- lca_df[!is.na(lca_df$primary_input) &
                          lca_df$primary_comm == prim_comm, , drop = FALSE]
      if (!is.finite(base_val)) return("")
      if (nrow(inp_rows) > 0) {
        all_vals <- c(base_val, inp_rows$npv_act[is.finite(inp_rows$npv_act)])
        lo <- min(all_vals, na.rm = TRUE); hi <- max(all_vals, na.rm = TRUE)
        if (abs(hi - lo) > 1e-6) paste0("LCOE = ", round(lo, 3), "\u2013", round(hi, 3))
        else                     paste0("levcost = ", round(base_val, 3))
      } else {
        paste0("levcost = ", round(base_val, 3))
      }
    })
    p <- ggplot2::ggplot(df_yr, ggplot2::aes(x = prod_comm1, y = prod_comm2, colour = label)) +
      ggplot2::geom_line(colour = "grey50", linewidth = 0.8,
                         data = df_yr[order(df_yr$prod_comm1), ]) +
      ggplot2::geom_point(size = 4) +
      ggplot2::geom_text(ggplot2::aes(label = levcost_label),
                         vjust = -1, size = 3, show.legend = FALSE) +
      ggplot2::scale_colour_brewer(palette = "Set1") +
      ggplot2::coord_cartesian(xlim = c(0, 1), ylim = c(0, 1)) +
      ggplot2::labs(
        title    = paste0("Production Frontier: ", names(object$levcost_npv)),
        caption  = paste0("Year ", yr_sel),
        x        = paste0("Production share of ", c1_lbl),
        y        = paste0("Production share of ", c2_lbl),
        colour   = "Operating extreme"
      ) + theme_energyRt()
    return(p)
  }

  # ── input_frontier type ───────────────────────────────────────────────────────
  if (type == "input_frontier") {
    df <- object$input_frontier
    p  <- gg_share_frontier(df, title = paste0("Share Mix: ", names(object$levcost_npv)))
    if (is.null(p)) {
      .emit("No share constraint data available. The technology may have no ",
              "grouped inputs or outputs with grp.share.up / grp.share.lo constraints.")
      return(invisible(NULL))
    }
    return(p)
  }

  # ── totals type ───────────────────────────────────────────────────────────────
  if (type == "totals") {
    df <- object$levcost
    df <- df[!is.na(df$year) & !is.na(df$levcost), ]
    npv_key <- paste0("NPV = ", signif(npv, 3))
    p <- ggplot2::ggplot(df, ggplot2::aes(x = factor(year), y = levcost)) +
      ggplot2::geom_col(fill = "#4E79A7") +
      ggplot2::geom_hline(
        data = data.frame(y = npv, key = npv_key),
        ggplot2::aes(yintercept = .data$y, linetype = .data$key),
        colour = "red") +
      ggplot2::scale_linetype_manual(
        values = stats::setNames("dashed", npv_key), name = NULL) +
      ggplot2::labs(title = title, x = "Year", y = y_lbl_act) +
      theme_energyRt() +
      ggplot2::theme(axis.text.x = ggplot2::element_text(angle = 45, hjust = 1))
    return(p)
  }

  # ── npv type ──────────────────────────────────────────────────────────────────
  if (type == "npv") {
    has_frontier_data <- !is.null(object$levcost_by_comm) &&
                         nrow(object$levcost_by_comm) > 0
    if (has_frontier_data) {
      npv_rows <- list()
      if (!is.null(object$levcost_by_act) && nrow(object$levcost_by_act) > 0) {
        has_act_cbd <- !is.null(object$levcost_by_act_cbd) &&
                       nrow(object$levcost_by_act_cbd) > 0
        for (i in seq_len(nrow(object$levcost_by_act))) {
          row_i    <- object$levcost_by_act[i, ]
          prim     <- row_i$primary_comm
          sc_nm    <- row_i$scenario
          # with the whole output in one commodity, activity is that output
          out_i <- object$levcost_by_comm
          out_i <- sum(out_i$value[out_i$scenario == sc_nm], na.rm = TRUE)
          if (isTRUE(all.equal(row_i$npv_act, out_i, tolerance = 1e-4))) next
          prim_inp <- if ("primary_input" %in% names(row_i) && !is.na(row_i$primary_input))
            row_i$primary_input else NA_character_
          lbl <- if (!is.na(prim_inp)) paste0("Activity\n(max ", prim, " + ", prim_inp, ")")
                 else paste0("Activity\n(max ", prim, ")")
          if (has_act_cbd) {
            cbd_i <- object$levcost_by_act_cbd[
              object$levcost_by_act_cbd$scenario == sc_nm, , drop = FALSE]
            if (nrow(cbd_i) > 0) {
              cbd_i$comm  <- "Activity"; cbd_i$label <- lbl
              npv_rows[[paste0("act_sc_", i)]] <- cbd_i[,
                c("tech", "group", "comm", "label", "component", "value"), drop = FALSE]
              next
            }
          }
          npv_rows[[paste0("act_sc_", i)]] <- data.frame(
            tech = row_i$tech, group = row_i$group,
            comm = "Activity", label = lbl,
            component = "total", value = row_i$npv_act, stringsAsFactors = FALSE
          )
        }
      }
      fr_df <- object$levcost_by_comm
      for (sc_nm in unique(fr_df$scenario)) {
        sub <- fr_df[fr_df$scenario == sc_nm, , drop = FALSE]
        prim_inp_c <- if ("primary_input" %in% names(sub) && !is.na(sub$primary_input[1]))
          sub$primary_input[1] else NA_character_
        sub$scenario      <- NULL
        sub$primary_input <- NULL
        lbl <- if (!is.na(prim_inp_c))
          paste0(sub$comm[1], "\n(max ", sub$comm[1], " + ", prim_inp_c, ")")
        else
          paste0(sub$comm[1], "\n(max ", sub$comm[1], ")")
        sub$label <- lbl
        npv_rows[[paste0("comm_sc_", sc_nm)]] <- sub[,
          c("tech", "group", "comm", "label", "component", "value"), drop = FALSE]
      }
      plot_df <- do.call(rbind, Filter(Negate(is.null), npv_rows))
      if (is.null(plot_df) || nrow(plot_df) == 0) {
        .emit("No NPV data to plot."); return(invisible(NULL))
      }
      rownames(plot_df) <- NULL
      comp_ord <- .levcost_comp_seq(plot_df$component)
      plot_df$component <- factor(plot_df$component,
                                  levels = c(comp_ord, setdiff(unique(plot_df$component), comp_ord)))
      plot_df$label <- factor(plot_df$label, levels = unique(plot_df$label))
      p <- ggplot2::ggplot(plot_df[plot_df$value > 0, ],
                           ggplot2::aes(x = label, y = value, fill = component)) +
        ggplot2::geom_col(position = .levcost_stack()) +
        ggplot2::geom_col(data = plot_df[!is.na(plot_df$value) & plot_df$value < 0, ],
                          ggplot2::aes(x = label, y = value, fill = component),
                          position = .levcost_stack()) +
        ggplot2::scale_fill_brewer(palette = "Set2",
                                   guide = ggplot2::guide_legend(reverse = TRUE),
                                   labels = .levcost_comp_label(levels(plot_df$component))) +
        ggplot2::labs(title = paste0("NPV LCOE breakdown: ", names(object$levcost_npv)),
                      x = NULL, y = y_lbl_both, fill = "Component") +
        theme_energyRt() +
        ggplot2::theme(axis.text.x = ggplot2::element_text(angle = 45, hjust = 1))
      return(p)
    }
    # No frontier data – use base NPV breakdown
    cbd_npv <- object$cost_breakdown_npv
    if (is.null(cbd_npv) || nrow(cbd_npv) == 0) {
      .emit("No NPV cost breakdown available.")
      return(invisible(NULL))
    }
    comp_ord <- .levcost_comp_seq(cbd_npv$component)
    cbd_npv$component <- factor(cbd_npv$component,
                                levels = c(comp_ord, setdiff(unique(cbd_npv$component), comp_ord)))
    p <- ggplot2::ggplot(cbd_npv, ggplot2::aes(x = "", y = value, fill = component)) +
      ggplot2::geom_col(position = .levcost_stack()) +
      ggplot2::scale_fill_brewer(palette = "Set2",
                                 guide = ggplot2::guide_legend(reverse = TRUE),
                                 labels = .levcost_comp_label(levels(cbd_npv$component))) +
      ggplot2::labs(title = paste0("NPV LCOE: ", names(object$levcost_npv)),
                    x = NULL, y = y_lbl_act, fill = "Component") +
      theme_energyRt()
    return(p)
  }

  # ── components type (default) ────────────────────────────────────────────────
  cbd <- object$cost_breakdown
  if (is.null(cbd) || nrow(cbd) == 0) {
    .emit("No cost breakdown data available.")
    return(invisible(NULL))
  }
  cbd <- cbd[!is.na(cbd$year), ]
  comp_ord    <- .levcost_comp_seq(cbd$component)
  cbd$component <- factor(cbd$component,
                          levels = c(comp_ord, setdiff(unique(cbd$component), comp_ord)))
  total_yr <- stats::aggregate(value ~ year, cbd, sum, na.rm = TRUE)
  npv_key <- paste0("NPV = ", signif(npv, 3))
  line_col <- stats::setNames(c("grey30", "red"),
                              c("total of the year", npv_key))
  line_lty <- stats::setNames(c("solid", "dashed"),
                              c("total of the year", npv_key))
  p <- ggplot2::ggplot(cbd[which(cbd$value != 0), ],
                       ggplot2::aes(x = factor(year), y = value, fill = component)) +
    ggplot2::geom_col(position = .levcost_stack()) +
    ggplot2::geom_line(data = data.frame(year = factor(total_yr$year), value = total_yr$value,
                                         key = "total of the year"),
                       ggplot2::aes(x = year, y = value, group = 1,
                                    colour = .data$key, linetype = .data$key),
                       inherit.aes = FALSE, linewidth = 0.7) +
    ggplot2::geom_hline(
      data = data.frame(y = npv, key = npv_key),
      ggplot2::aes(yintercept = .data$y, colour = .data$key,
                   linetype = .data$key)) +
    ggplot2::scale_colour_manual(values = line_col, name = NULL) +
    ggplot2::scale_linetype_manual(values = line_lty, name = NULL) +
    ggplot2::scale_fill_brewer(palette = "Set2",
                               guide = ggplot2::guide_legend(reverse = TRUE),
                               labels = .levcost_comp_label(levels(cbd$component))) +
    ggplot2::guides(fill = ggplot2::guide_legend(order = 1L, reverse = TRUE)) +
    ggplot2::labs(title = title, x = "Year", y = y_lbl_act, fill = "Component") +
    theme_energyRt() +
    ggplot2::theme(axis.text.x = ggplot2::element_text(angle = 45, hjust = 1)) +
    .legend_stack()
  p
}

#' @exportS3Method ggplot2::autoplot
autoplot.levcost_list <- function(object,
                                  type = c("components", "npv", "totals",
                                           "frontier", "input_frontier"),
                                  year = NULL, cost_unit = NULL,
                                  cost_unit_comm = NULL,
                                  top_n = NULL, sort = !is.null(top_n),
                                  groups = NULL, ...) {
  check_package("ggplot2")
  type <- match.arg(type)

  # Collect NPV + component breakdowns across technologies. Breakdown frames
  # carry extra columns (tech/group/comm) while the no-breakdown fallback has
  # three, so reduce every piece to the plotted columns before binding --
  # mixing shapes is exactly what a vintage with an empty solution produces.
  # A container result mixes single results with variant fan-outs (a process
  # with vintages or clusters is itself a list of results). Each variant is a
  # bar of its own; `base` keeps the process it belongs to, for `groups`.
  base <- character()
  flat <- list()
  for (nm in names(object)) {
    el <- object[[nm]]
    if (inherits(el, "levcost_variants")) {
      for (v in names(el)) {
        flat[[v]] <- el[[v]]
        base[v] <- nm
      }
    } else {
      flat[[nm]] <- el
      base[nm] <- nm
    }
  }
  flat <- lapply(flat, function(lc)
    if (identical(lc$units$cost_unit, cost_unit)) lc else .levcost_in_unit(lc, cost_unit))
  first_units <- if (length(flat)) flat[[1]]$units else NULL
  cost_unit <- .levcost_axis_unit(flat, cost_unit)
  npv_rows <- lapply(names(flat), function(nm) {
    lc  <- flat[[nm]]
    cbd <- lc$cost_breakdown_npv
    if (is.null(cbd) || nrow(cbd) == 0 ||
        !all(c("component", "value") %in% names(cbd))) {
      npv <- as.numeric(lc$levcost_npv)
      if (!length(npv)) return(NULL)
      data.frame(tech = nm, component = "total",
                 value = npv[1],
                 stringsAsFactors = FALSE)
    } else {
      cbd$tech <- nm
      cbd[, c("tech", "component", "value"), drop = FALSE]
    }
  })
  plot_df <- do.call(rbind, Filter(Negate(is.null), npv_rows))
  if (is.null(plot_df) || nrow(plot_df) == 0) {
    .emit("No NPV data available for any technology."); return(invisible(NULL))
  }
  comp_ord <- .levcost_comp_seq(plot_df$component)
  plot_df$component <- factor(plot_df$component,
                              levels = c(comp_ord, setdiff(unique(plot_df$component), comp_ord)))

  # Ordering and capping. The default keeps the list's own order (a variants
  # fan-out is in vintage order); `sort`/`top_n` are for cross-technology
  # comparisons: most expensive first, capped with a caption.
  caption <- NULL
  tot <- stats::aggregate(value ~ tech, plot_df, sum, na.rm = TRUE)
  if (isTRUE(sort)) {
    plot_df$tech <- factor(plot_df$tech,
                           levels = tot$tech[order(-tot$value)])
  } else {
    plot_df$tech <- factor(plot_df$tech, levels = unique(plot_df$tech))
  }
  if (!is.null(top_n) && is.finite(top_n) && top_n < nrow(tot)) {
    keep <- tot$tech[order(-tot$value)][seq_len(top_n)]
    plot_df <- plot_df[plot_df$tech %in% keep, , drop = FALSE]
    plot_df$tech <- droplevels(plot_df$tech)
    caption <- paste0("showing the ", top_n, " most expensive of ",
                      nrow(tot), " processes")
  }

  # `groups` (a .proc_groups() list) facets by topology group; strips carry
  # the short index, the index table maps it back to the structure
  if (!is.null(groups) && length(groups) > 0) {
    gmap <- unlist(lapply(groups, function(g)
      stats::setNames(rep(g$index %||% g$label, length(g$members)),
                      g$members)))
    plot_df$group <- unname(gmap[base[as.character(plot_df$tech)]])
    plot_df$group[is.na(plot_df$group)] <- "other"
    plot_df <- .facet_cap(plot_df, "group")
  }

  # y-axis label: an explicit `cost_unit` wins; otherwise fall back to the
  # units the levcost results carry (same contract as autoplot.levcost) --
  # every element shares the source object's units, so the first one speaks
  # for the list
  is_system <- length(flat) > 0L &&
    all(vapply(flat, inherits, logical(1), "levcost_system"))
  y_lbl <- if (is_system) .system_axis_label(flat[[1]]) else
    .levcost_cost_axis_label(cost_unit, first_units)

  # A container prices electricity in GWh beside fuel corridors in PJ. One
  # axis cannot carry both: a cost per PJ is a few hundred times a cost per
  # GWh and flattens every other bar. Each output unit gets a panel of its
  # own, named by the unit, unless `groups` or `cost_unit` already decide.
  unit_of <- vapply(flat, function(lc) {
    u <- lc$units
    v <- if (is.data.frame(u) && "unit" %in% names(u)) u$unit[1] else
      u$activity
    if (is.null(v) || !length(v) || is.na(v[1]) || !nzchar(v[1])) NA_character_
    else as.character(v[1])
  }, character(1))
  by_unit <- is.null(plot_df$group) && is.null(cost_unit) &&
    length(unique(stats::na.omit(unit_of))) > 1L
  if (by_unit) {
    cu <- unlist(lapply(flat, function(lc)
      lc$units$costs %||% lc$units$currency))
    cu <- cu[!is.na(cu) & nzchar(cu)]
    cu <- if (length(cu)) as.character(cu[1]) else "cost"
    uu <- unit_of[as.character(plot_df$tech)]
    plot_df$unit_panel <- ifelse(is.na(uu), "unit not declared",
                                 paste0(cu, " / ", uu))
    y_lbl <- "Levelized cost"
  }

  p <- ggplot2::ggplot(plot_df,
                       ggplot2::aes(x = tech, y = value, fill = component)) +
    ggplot2::geom_col(position = .levcost_stack()) +
    (if (is_system) .system_fill_scale(levels(plot_df$component)) else
      ggplot2::scale_fill_brewer(palette = "Set2",
                                 guide = ggplot2::guide_legend(reverse = TRUE),
                                 labels = .levcost_comp_label(levels(plot_df$component)))) +
    ggplot2::labs(title = if (is_system) paste0(.system_title(flat[[1]]), ", discounted") else
                    "NPV LCOE comparison",
                  x = if (is_system) NULL else "Technology",
                  y = y_lbl, fill = "Component", caption = caption) +
    theme_energyRt() +
    ggplot2::theme(axis.text.x = ggplot2::element_text(angle = 45, hjust = 1))
  if (!is.null(plot_df$group))
    p <- p + ggplot2::facet_wrap(~group, scales = "free_x")
  if (by_unit)
    p <- p + ggplot2::facet_wrap(~unit_panel, scales = "free")
  .facet_caption(p, plot_df)
}

# ── Variant figures: comparing cells across vintage / cluster / region ───────
# A variant fan-out is a GRID, but `autoplot.levcost_list()` only knows `tech`,
# so it can only put raw cell names (`PWR_VIN2030_CLT3`) on one axis. These
# helpers recover the grid so one dimension can go on x and another into facets.
# The dimensions come from the fan-out's own provenance (the `variants`
# attribute), never from parsing a cell name.

# Shared with the `levcost_list` method: an explicit `cost_unit` wins, else the
# units the result carries.
#' @noRd
.levcost_cost_axis_label <- function(cost_unit = NULL, units = NULL) {
  if (!is.null(cost_unit) && nzchar(cost_unit))
    return(paste0("Levelized cost [", cost_unit, "]"))
  cu <- if (!is.null(units$costs) && nzchar(units$costs)) units$costs else ""
  au <- if (!is.null(units$activity) && nzchar(units$activity)) units$activity else ""
  if (nzchar(cu))
    return(paste0("Levelized cost [",
                  if (nzchar(au)) paste0(cu, " / ", au) else cu, "]"))
  "Levelized Cost"
}

#' @noRd
.levcost_dim_label <- function(d) {
  lbl <- c(variant = "Variant", vintage = "Vintage", cluster = "Cluster",
           region = "Region")[d]
  unname(ifelse(is.na(lbl), d, lbl))
}

# Long NPV-component frame for one fan-out, or for a `by_region = TRUE` list of
# them. One row per (cell, component).
#' @noRd
.levcost_variants_long <- function(object) {
  one <- function(obj, region_hint = NA_character_) {
    key <- attr(obj, "variants")
    if (is.null(key) || nrow(key) == 0) return(NULL)
    parts <- lapply(names(obj), function(nm) {
      lc <- obj[[nm]]
      if (is.null(lc)) return(NULL)
      k <- key[key$variant == nm, , drop = FALSE]
      if (nrow(k) == 0) return(NULL)
      cbd <- lc$cost_breakdown_npv
      cmp <- if (is.null(cbd) || nrow(cbd) == 0 ||
                 !all(c("component", "value") %in% names(cbd))) {
        data.frame(component = "total", value = as.numeric(lc$levcost_npv),
                   stringsAsFactors = FALSE)
      } else {
        cbd[, c("component", "value"), drop = FALSE]
      }
      # the REAL region, as extraction rewrote it -- never the artificial one
      reg <- region_hint
      if (!is.null(lc$levcost) && "region" %in% names(lc$levcost) &&
          nrow(lc$levcost) > 0) {
        r <- unique(as.character(lc$levcost$region))
        r <- r[!is.na(r)]
        if (length(r) == 1L) reg <- r
      }
      data.frame(variant = nm,
                 vintage = as.character(k$vintage[1]),
                 cluster = as.character(k$cluster[1]),
                 region  = as.character(reg),
                 cmp, stringsAsFactors = FALSE)
    })
    do.call(rbind, Filter(Negate(is.null), parts))
  }

  df <- if (inherits(object, "levcost_variants")) {
    one(object)
  } else if (is.list(object) &&
             any(vapply(object, inherits, logical(1), "levcost_variants"))) {
    # `by_region = TRUE` nests region -> fan-out; the list names are the regions
    nms <- names(object)
    do.call(rbind, Filter(Negate(is.null), lapply(seq_along(object), function(i) {
      o <- object[[i]]
      if (!inherits(o, "levcost_variants")) return(NULL)
      one(o, region_hint = if (!is.null(nms)) nms[i] else NA_character_)
    })))
  } else NULL

  if (is.null(df) || nrow(df) == 0) return(NULL)
  rownames(df) <- NULL
  df
}

# Which variant dimensions actually distinguish cells. A figure keyed on a
# constant dimension says nothing, so `report()` asks this before drawing.
#' @noRd
.levcost_variant_dims <- function(df) {
  if (is.null(df) || nrow(df) == 0) return(character())
  Filter(function(d) {
    v <- unique(df[[d]][!is.na(df[[d]]) & nzchar(df[[d]])])
    length(v) > 1L
  }, intersect(c("vintage", "cluster", "region"), names(df)))
}

# `x` carries one dimension, `facet` the others; anything left over is AVERAGED,
# never summed -- a levelized cost is a rate, so adding two cells is meaningless.
# The caption says when that happened, and when panels were capped.
#' @noRd
.levcost_variant_plot <- function(df, x = "variant", facet = NULL,
                                  cost_unit = NULL, units = NULL,
                                  title = NULL, angle = NULL) {
  check_package("ggplot2")
  keep <- unique(c(x, facet))
  dims <- intersect(c("vintage", "cluster", "region"), names(df))
  drop <- setdiff(dims, keep)
  grp  <- c(keep, "component")
  fml  <- stats::as.formula(paste("value ~", paste(grp, collapse = " + ")))
  sub  <- df[, c(grp, "value"), drop = FALSE]
  collapsed <- any(stats::aggregate(fml, sub, length)$value > 1)
  d <- stats::aggregate(fml, sub, mean, na.rm = TRUE)

  comp_ord <- .levcost_comp_seq(d$component)
  d$component <- factor(d$component,
                        levels = c(comp_ord,
                                   setdiff(unique(d$component), comp_ord)))
  # a plain column name keeps aes() out of rlang territory
  d$.xv <- factor(as.character(d[[x]]), levels = unique(as.character(df[[x]])))

  if (!is.null(facet)) d <- .facet_cap(d, facet)
  n_panel <- attr(d, "n_panels")
  n_total <- attr(d, "n_total")
  if (is.null(n_panel)) n_panel <- 1L
  if (is.null(n_total)) n_total <- 1L
  d$.xv <- droplevels(d$.xv)

  cap <- character()
  if (collapsed && length(drop) > 0)
    cap <- c(cap, paste0("averaged over ", paste(drop, collapse = ", ")))
  if (!is.null(facet) && n_total > n_panel)
    cap <- c(cap, paste0("panels 1-", n_panel, " of ", n_total, ", page 1 of ",
                         attr(d, "n_pages")))

  # A cell label is long, so rotate once there are more than a handful and let
  # ggplot drop colliding labels rather than overprint them.
  n_x <- length(levels(d$.xv))
  ang <- if (!is.null(angle)) angle else
    if (identical(x, "variant") || n_x > 6L) 45 else 0

  p <- ggplot2::ggplot(d, ggplot2::aes(x = .xv, y = value, fill = component)) +
    ggplot2::geom_col(position = .levcost_stack()) +
    ggplot2::scale_x_discrete(
      guide = ggplot2::guide_axis(angle = ang, check.overlap = n_x > 12L)) +
    ggplot2::scale_fill_brewer(
      palette = "Set2",
      guide = ggplot2::guide_legend(reverse = TRUE),
      labels = .levcost_comp_label(levels(d$component))) +
    ggplot2::labs(title = title,
                  caption = if (length(cap)) paste(cap, collapse = "; ") else NULL,
                  x = .levcost_dim_label(x),
                  y = .levcost_cost_axis_label(cost_unit, units),
                  fill = "Component") +
    theme_energyRt()
  if (!is.null(facet)) {
    # the facet strips already name the dimension; the caption is left free
    # for the note on which panels are shown.
    p <- p + ggplot2::facet_wrap(facet)
  }
  attr(p, "n_panels") <- n_panel
  attr(p, "n_x") <- n_x
  p
}

#' Compare levelized cost across a technology's variant grid
#'
#' `autoplot()` for a variant fan-out -- the result of `levcost()` on a
#' technology declaring `@vintage` or `@cluster`. The fan-out is a grid, so `x`
#' and `facet` pick which dimension goes where; any dimension left out is
#' averaged, because a levelized cost is a rate and cells cannot be summed.
#'
#' @param object A `levcost_variants` object.
#' @param type `"npv"` (default) draws the variant comparison; any other value
#'   is passed to the `levcost_list` method.
#' @param x Dimension on the x axis: `"auto"` (the full cell label, same as
#'   `"variant"`), `"variant"`, `"vintage"`, `"cluster"` or `"region"`.
#' @param facet Dimensions to facet by, or `NULL`. The panel count is capped and
#'   the caption reports the cap.
#' @param cost_unit Cost unit of the figure, as `"USD/MWh"`: the numbers are
#'   converted from the units the result carries, which are the default. A result
#'   without a currency is only labelled.
#' @param angle x-label angle. By default labels rotate once they would collide.
#' @param ... Passed to the `levcost_list` method for other `type`s.
#' @returns A `ggplot` object.
#' @exportS3Method ggplot2::autoplot
autoplot.levcost_variants <- function(object,
                                      type = c("npv", "components", "totals",
                                               "frontier", "input_frontier"),
                                      x = c("auto", "variant", "vintage",
                                            "cluster", "region"),
                                      facet = NULL, cost_unit = NULL,
                                      angle = NULL, ...) {
  type <- match.arg(type)
  x    <- match.arg(x)
  if (!identical(type, "npv"))
    return(autoplot.levcost_list(object, type = type, cost_unit = cost_unit, ...))
  if (length(object) && !identical(object[[1]]$units$cost_unit, cost_unit))
    object <- .levcost_in_unit(object, cost_unit)
  cost_unit <- .levcost_axis_unit(object, cost_unit)

  # Without provenance the grid cannot be recovered -- an object built by hand,
  # or serialized before the `variants` attribute existed. Fall back to the
  # list method, which needs only the elements themselves.
  df <- .levcost_variants_long(object)
  if (is.null(df) || nrow(df) == 0)
    return(autoplot.levcost_list(object, type = "npv",
                                 cost_unit = cost_unit, ...))
  if (identical(x, "auto")) x <- "variant"
  facet <- intersect(facet, c("vintage", "cluster", "region"))
  if (length(facet) == 0) facet <- NULL
  .levcost_variant_plot(df, x = x, facet = facet, cost_unit = cost_unit,
                        units = object[[1]]$units,
                        title = attr(object, "base_tech"), angle = angle)
}

# -- plot() for the levcost S3 classes ----------------------------------------
# The S4 classes get `plot()` via `setMethod()` in R/plot.R; `levcost` and
# `levcost_list` are S3, so they need S3 methods to reach the same contract:
# whichever verb a user types works, and `autoplot()` stays the single
# implementation. The figure is printed and returned invisibly, matching the
# S4 methods.

#' @exportS3Method base::plot
plot.levcost <- function(x, y, ...) {
  .plot_via_autoplot(x, ...)
}

#' @exportS3Method base::plot
plot.levcost_list <- function(x, y, ...) {
  .plot_via_autoplot(x, ...)
}


# ---------------------------------------------------------------------------
# (was R/levcost_cache.R, merged 2026-09-21)
# ---------------------------------------------------------------------------

# =============================================================================#
# levcost_cache.R — on-disk cache for levcost() results.
#
# A levcost result is a pure function of (object content, assumptions), so it
# is cached under a key that contains everything affecting the output and
# nothing else. Cached results live WITH the object they price when that
# object is saved (`<owner>/levcost/`); results for in-memory objects are
# temporary and land in the project-level `get_levcost_cache_path()` folder
# (default `levcosts/`). Artifacts: `<name-slug>@<key8>.rds` (the levcost list
# with `$scenario` stripped) plus a `.yml` sidecar carrying the FULL key — the
# 8-character filename is an address, the sidecar is the authority.
# =============================================================================#

# Arguments that select cache behavior; stripped from the compute call.
.levcost_cache_args <- c("cache", "force", "cache_dir")

# Arguments that never affect the result and are excluded from the key.
.levcost_key_drop <- c(.levcost_cache_args, "verbose", "max_failures",
                       "as_scenario", "full_output")

# The folder an object's derived artifacts belong to, or NULL when the object
# is in-memory / unsaved (reports and levcost caches are then temporary).
.object_store_dir <- function(x) {
  if (is(x, "scenario")) {
    p <- x@path
    if (length(p) == 1L && nzchar(p) && dir.exists(p)) return(p)
    return(NULL)
  }
  if (is(x, "model") || is(x, "repository")) {
    p <- x@misc[["path"]]
    if (!is.null(p) && dir.exists(p)) return(p)
    cand <- tryCatch(
      if (is(x, "model")) .model_store_resolve(x@name, NULL) else
        .repo_store_resolve(x@name, NULL),
      error = function(e) NULL)
    if (!is.null(cand) && dir.exists(cand)) return(cand)
  }
  NULL
}

# Resolution order: explicit cache_dir > owning folder (saved objects only) >
# the project-level temporary tier.
.levcost_cache_dir <- function(owner = NULL, cache_dir = NULL) {
  if (!is.null(cache_dir)) return(cache_dir)
  own <- if (!is.null(owner)) .object_store_dir(owner) else NULL
  if (!is.null(own)) return(fp(own, "levcost"))
  get_levcost_cache_path()
}

# The cache key: engine + object content + normalized assumptions. S4 values
# in the assumptions (repo, horizon, calendar, weather objects) enter as
# content hashes; a solver option list enters as its name/lang only (never
# paths); everything else is keyed as passed, sorted by name.
.levcost_cache_key <- function(class, object, args) {
  a <- args[setdiff(names(args), .levcost_key_drop)]
  a <- if (length(a)) a[order(names(a))] else list()
  norm_one <- function(v) {
    if (isS4(v)) return(object_hash(v))
    if (is.list(v) && !is.data.frame(v)) {
      if (!is.null(v[["lang"]])) {
        return(list(name = v[["name"]], lang = v[["lang"]]))
      }
      return(lapply(v, norm_one))   # e.g. repo = list of S4 objects
    }
    v
  }
  rlang::hash(list(engine = paste0("levcost/", class), ver = 12L,
                   object = object_hash(object), args = lapply(a, norm_one)))
}

.levcost_cache_base <- function(dir, name, key) {
  fp(dir, paste0(.path_slug(name), "@", substr(key, 1, 8)))
}

# Recursively drop the solved mini-scenario(s): they are working state, large,
# and reproducible; the cached artifact is the result tables only.
.levcost_strip_scenario <- function(result) {
  if (is.list(result) && !is.data.frame(result)) {
    at <- attributes(result)
    result$scenario <- NULL
    out <- lapply(result, function(el) {
      if (is.list(el) && !is.data.frame(el)) .levcost_strip_scenario(el) else el
    })
    at$names <- names(out)   # lapply drops class and co.; restore everything
    attributes(out) <- at
    return(out)
  }
  result
}

.levcost_cache_read <- function(dir, name, key, verbose = TRUE) {
  base <- .levcost_cache_base(dir, name, key)
  rds <- paste0(base, ".rds")
  yml <- paste0(base, ".yml")
  if (!file.exists(rds) || !file.exists(yml)) return(NULL)
  side <- tryCatch(yaml::read_yaml(yml), error = function(e) NULL)
  if (is.null(side) || !identical(side$key, key)) return(NULL)
  res <- tryCatch(readRDS(rds), error = function(e) NULL)
  if (is.null(res)) return(NULL)
  if (isTRUE(verbose)) {
    .say("levcost: cached result is current: ", .show_path(rds),
            " (force = TRUE to recompute)")
  }
  res
}

.levcost_cache_write <- function(dir, name, key, result, class, method = NULL) {
  ok <- tryCatch({
    if (!dir.exists(dir)) dir.create(dir, recursive = TRUE)
    base <- .levcost_cache_base(dir, name, key)
    saveRDS(.levcost_strip_scenario(result), paste0(base, ".rds"))
    yaml::write_yaml(list(
      kind = "levcost", version = 1L, key = key, class = class,
      process = name, method = method,
      created = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
      energyRt_version = as.character(utils::packageVersion("energyRt"))
    ), paste0(base, ".yml"))
    TRUE
  }, error = function(e) {
    warning("levcost: could not write the cache entry: ",
            conditionMessage(e), call. = FALSE)
    FALSE
  })
  invisible(ok)
}

# The single integration point, called by the levcost() methods: split the
# cache arguments out of the dots, consult the cache, run the driver on a
# miss (`fun(object, <dots minus cache args>)`), and record the fresh result.
# `as_scenario` requests bypass the cache read (the cached artifact has no
# $scenario) but the computed result is still recorded.
.levcost_with_cache <- function(class, object, dots, fun) {
  cache <- dots[["cache"]] %||% TRUE
  force <- dots[["force"]] %||% FALSE
  verbose <- dots[["verbose"]] %||% TRUE
  name <- if (isS4(object) && .hasSlot(object, "name")) object@name else "levcost"
  dir <- .levcost_cache_dir(object, dots[["cache_dir"]])
  key <- .levcost_cache_key(class, object, dots)
  bypass <- isTRUE(dots[["as_scenario"]]) || isTRUE(dots[["full_output"]])
  if (isTRUE(cache) && !isTRUE(force) && !bypass) {
    hit <- .levcost_cache_read(dir, name, key, verbose = verbose)
    if (!is.null(hit)) return(hit)
  }
  res <- do.call(fun, c(list(object),
                        dots[setdiff(names(dots), .levcost_cache_args)]))
  if (isTRUE(cache) && !bypass && !is.null(res)) {
    .levcost_cache_write(dir, name, key, res, class = class,
                         method = res[["method"]] %||% dots[["method"]])
  }
  res
}

#' Clear cached levcost results
#'
#' Deletes the levcost cache entries belonging to an object (its owning
#' folder's `levcost/` for saved objects, the project-level
#' [get_levcost_cache_path()] folder otherwise), or a directory given
#' directly.
#'
#' @param x an energyRt object whose cache should be cleared, or a character
#'   path to a levcost cache directory.
#' @return the deleted directory, invisibly.
#' @export
#' @examples
#' # drop every memoized levelised cost (they are keyed on the inputs that
#' # produced them, so this is only needed after editing a scenario in place)
#' clear_levcost_cache()
clear_levcost_cache <- function(x = NULL) {
  dir <- if (is.character(x)) x else .levcost_cache_dir(x)
  if (!is.null(dir) && dir.exists(dir)) unlink(dir, recursive = TRUE)
  invisible(dir)
}

#' List cached levelized costs
#'
#' @description
#' Finds the results [levcost()] has cached, wherever they are. A result is
#' kept beside the object it was priced in -- `models/<name>/levcost/` for a
#' saved model (ex ante), `scenarios/<scenario>/levcost/` for a scenario (ex
#' post) -- and results for objects held in memory go to the project-level
#' [get_levcost_cache_path()] folder. The listing is read from the sidecars at
#' call time; nothing is kept in a registry.
#'
#' @param x `NULL` (default) lists every cached result of the open project.
#'   An energyRt object lists the results stored with it; a character path
#'   lists one cache directory.
#'
#' @return a tibble, one row per cached result: `owner_type` (`"scenario"`,
#'   `"model"`, `"repository"`, or `"project"` for the in-memory tier),
#'   `owner` (the owning folder), `process`, `class` (of what was priced; a
#'   `"scenario"` entry is an ex-post result), `method`, `size_mb`, `created`
#'   and `file` (read it with [readRDS()]).
#' @seealso [levcost()], [clear_levcost_cache()], [list_reports()]
#' @examples
#' \dontrun{
#' list_levcost()             # the whole project
#' list_levcost(scen)         # ex-post results of one scenario
#' readRDS(list_levcost()$file[1])
#' }
#' @export
list_levcost <- function(x = NULL) {
  empty <- tibble(owner_type = character(0), owner = character(0),
                  process = character(0), class = character(0),
                  method = character(0), size_mb = numeric(0),
                  created = character(0), file = character(0))
  dirs <- if (is.character(x)) {
    data.frame(type = NA_character_, dir = gsub("[\\/]+", "/", x))
  } else if (!is.null(x)) {
    own <- .object_store_dir(x)
    tp <- if (is(x, "scenario")) "scenario" else
      if (is(x, "model")) "model" else
      if (is(x, "repository")) "repository" else NA_character_
    if (is.null(own)) {
      data.frame(type = "project", dir = get_levcost_cache_path())
    } else {
      data.frame(type = tp, dir = fp(own, "levcost"))
    }
  } else {
    sc <- .report_store_dirs(get_scenarios_path(), "levcost")
    md <- .report_store_dirs(get_models_path(), "levcost")
    rp <- .report_store_dirs(get_repositories_path(), "levcost")
    data.frame(
      type = c(rep("scenario", length(sc)), rep("model", length(md)),
               rep("repository", length(rp)), "project"),
      dir = c(sc, md, rp, get_levcost_cache_path()))
  }
  dirs <- dirs[!is.na(dirs$dir) & dir.exists(dirs$dir), , drop = FALSE]
  rows <- list()
  for (i in seq_len(nrow(dirs))) {
    yml <- list.files(dirs$dir[i], pattern = "[.]yml$", full.names = TRUE)
    for (y in yml) {
      side <- tryCatch(yaml::read_yaml(y), error = function(e) NULL)
      rds <- paste0(substr(y, 1L, nchar(y) - 4L), ".rds")
      if (!identical(side$kind, "levcost") || !file.exists(rds)) next
      one <- function(v) if (is.null(v) || !length(v)) NA_character_ else
        as.character(v[1])
      rows[[length(rows) + 1L]] <- tibble(
        owner_type = dirs$type[i],
        owner = if (identical(dirs$type[i], "project")) NA_character_ else
          basename(dirname(dirs$dir[i])),
        process = one(side$process), class = one(side$class),
        method = one(side$method),
        size_mb = round(file.size(rds) / 1024^2, 3),
        created = one(side$created),
        file = gsub("[\\/]+", "/", rds))
    }
  }
  if (!length(rows)) return(empty)
  bind_rows(rows)
}

#### Analytic path ####

# Analytic (no-solve) levelized-cost path for levcost(method = "analytic"/"auto").
#
# The mini-model of `levcost_technology_()` is a unit-demand, single-technology,
# annual-calendar LP with capacity bounds stripped and every year a milestone.
# That LP has a closed-form optimum, mirrored here equation by equation from
# the GLPK template: eqTechActSng/Grp (activity <-> output), eqTechSng2Sng /
# eqTechGrp2Sng (input <-> use, per pair -- ungrouped inputs are COMPLEMENTS,
# each carries the full use; only inputs inside a @group substitute),
# eqTechAf/Afs (annual availability sizes capacity), eqTechCap (capacity =
# surviving builds; greedy build-when-needed is LP-optimal because deferral
# is weakly cheaper at a constant invcost), eqTechEac (invcost x CRF charged
# over payback|olife years from each build), eqTechFixom/Varom, eqSupCost,
# free disposal (commodity limtype defaults to "LO"), and the backstop
# (unserved years produce and cost nothing).
#
# Group shares make the LP choose a mix; the optimum is a VERTEX of the share
# polytope {sum(s) = 1, lo <= s <= up}, every vertex of which has at most one
# fractional coordinate. `.levcost_share_vertices()` enumerates them all, the
# base result takes the cost-minimal vertex, and `$frontier_vertices` reports
# every corner, not only the minimum.
#
# Anything the closed form cannot represent is REFUSED -- never approximated
# (no-auto-invention policy): cheap static checks live in
# `.levcost_analytic_blockers()`; conditions discovered mid-run raise a
# `levcost_analytic_unsupported` condition, which method = "auto" catches to
# fall back to the solver.
#
# Parity note: solved quantities are exact-zero-dropped like the GLPK csv
# writers (`<> 0` filters), because the extraction arithmetic keys its
# normaliser and NPV sums off row PRESENCE, not values.

.la_unsupported <- function(...) {
  stop(errorCondition(paste0(...),
                      class = c("levcost_analytic_unsupported", "error",
                                "condition")))
}

# ── year / region series readers ───────────────────────────────────────────────

# One value column of a slot data.frame as a per-year series, mirroring the
# model's back.inter.forw interpolation (linear inside, constant beyond) and
# region precedence (a region-specific row beats a region-NA broadcast).
.la_series <- function(df, val, years, region, default = NA_real_, what = val) {
  if (is.null(df) || nrow(df) == 0 || !val %in% names(df))
    return(rep(as.numeric(default), length(years)))
  d <- df[!is.na(df[[val]]), , drop = FALSE]
  if (nrow(d) == 0) return(rep(as.numeric(default), length(years)))
  if ("region" %in% names(d)) {
    reg <- as.character(d$region)
    d <- d[is.na(reg) | reg == region, , drop = FALSE]
    if (nrow(d) == 0) return(rep(as.numeric(default), length(years)))
    reg <- as.character(d$region)
    if (any(!is.na(reg))) d <- d[!is.na(reg), , drop = FALSE]
  }
  has_year <- "year" %in% names(d) && any(!is.na(d$year))
  if (!has_year) {
    v <- unique(as.numeric(d[[val]]))
    if (length(v) > 1)
      .la_unsupported("conflicting values of ", what)
    return(rep(v, length(years)))
  }
  if (any(is.na(d$year)))
    .la_unsupported("mixed year-specific and year-free rows for ", what)
  agg <- unique(data.frame(year = as.integer(d$year),
                           v = as.numeric(d[[val]])))
  if (anyDuplicated(agg$year) > 0)
    .la_unsupported("conflicting year rows for ", what)
  if (nrow(agg) == 1) return(rep(agg$v, length(years)))
  as.numeric(stats::approx(agg$year, agg$v, xout = years, rule = 2)$y)
}

# `.la_series` over the rows of `df` selected by one key column (comm / acomm /
# group); rows with an NA key broadcast when no keyed row exists.
.la_series_key <- function(df, key_col, key, val, years, region,
                           default = NA_real_, what = val) {
  if (is.null(df) || nrow(df) == 0 || !val %in% names(df) ||
      !key_col %in% names(df))
    return(rep(as.numeric(default), length(years)))
  d <- df[!is.na(df[[val]]), , drop = FALSE]
  k <- as.character(d[[key_col]])
  keyed <- d[!is.na(k) & k == key, , drop = FALSE]
  if (nrow(keyed) == 0) keyed <- d[is.na(k), , drop = FALSE]
  .la_series(keyed, val, years, region, default = default,
             what = paste0(what, "[", key, "]"))
}

# Per-year price of a supply object's commodity. Levcost supplies are spread
# verbatim across the (possibly artificial per-variant) regions, so the price
# is read region-agnostically; regionally differing prices are refused.
.la_supply_price <- function(sup, years, cm) {
  if (!isS4(sup) || !.hasSlot(sup, "supply") || nrow(sup@supply) == 0 ||
      !"cost" %in% names(sup@supply))
    return(rep(0, length(years)))
  d <- sup@supply[!is.na(sup@supply$cost), , drop = FALSE]
  if (nrow(d) == 0) return(rep(0, length(years)))
  has_year <- "year" %in% names(d) && any(!is.na(d$year))
  if (has_year && any(is.na(d$year)))
    .la_unsupported("mixed year rows in the supply price of '", cm, "'")
  if (!has_year) {
    v <- unique(as.numeric(d$cost))
    if (length(v) > 1)
      .la_unsupported("regionally differing supply price for '", cm, "'")
    return(rep(v, length(years)))
  }
  agg <- unique(data.frame(year = as.integer(d$year),
                           v = as.numeric(d$cost)))
  if (anyDuplicated(agg$year) > 0)
    .la_unsupported("regionally differing supply price for '", cm, "'")
  if (nrow(agg) == 1) return(rep(agg$v, length(years)))
  as.numeric(stats::approx(agg$year, agg$v, xout = years, rule = 2)$y)
}

# ── lifespan / availability ────────────────────────────────────────────────────

# start / end / olife of one (possibly devintaged) process as scalars for the
# pinned region. Post-expansion cells resolve to at most one value per region;
# anything else is not representable in a single mini-model process.
.la_lifespan <- function(cell, region) {
  out <- list()
  for (cc in .vintage_val_cols) {
    d <- .lifespan_resolve(cell, cc)
    if (nrow(d) > 0) {
      reg <- as.character(d$region)
      d <- d[is.na(reg) | reg == region, , drop = FALSE]
      reg <- as.character(d$region)
      if (any(!is.na(reg))) d <- d[!is.na(reg), , drop = FALSE]
    }
    v <- unique(d[[cc]])
    if (length(v) > 1)
      .la_unsupported("ambiguous @vintage ", cc, " for '", cell@name, "'")
    out[[cc]] <- if (length(v) == 0) NA_real_ else as.numeric(v)
  }
  out
}

# Effective annual availability: af.fx wins over the min of the upper bounds
# (af.up, afs.fx/up on the ANNUAL slice); default 1. Lower bounds and
# sub-annual rows are blocked upstream.
.la_af <- function(cell, years, region) {
  ub <- rep(1, length(years))
  fx <- rep(NA_real_, length(years))
  for (src in list(list(cell@af, "af.fx", TRUE),  list(cell@af, "af.up", FALSE),
                   list(cell@afs, "afs.fx", TRUE), list(cell@afs, "afs.up", FALSE))) {
    v <- .la_series(src[[1]], src[[2]], years, region, default = NA_real_,
                    what = paste0("@af ", src[[2]]))
    if (all(is.na(v))) next
    if (src[[3]]) fx <- ifelse(is.na(fx), v, pmin(fx, v))
    else          ub <- pmin(ub, ifelse(is.na(v), Inf, v))
  }
  has_fx <- any(!is.na(fx))
  if (has_fx) {
    if (length(unique(round(fx[!is.na(fx)], 12))) > 1)
      .la_unsupported("year-varying af.fx")
    if (any(fx > ub + 1e-9))
      .la_unsupported("af.fx above an upper availability bound")
    return(ifelse(is.na(fx), ub, fx))
  }
  ub
}

# ── share polytope vertices ────────────────────────────────────────────────────

# All vertices of {s: sum(s) = 1, lo <= s <= up}. Each vertex has at most one
# coordinate strictly between its bounds; the rest sit at lo or up.
.levcost_share_vertices <- function(lo, up) {
  nm <- names(lo)
  lo <- pmax(ifelse(is.na(lo), 0, lo), 0)
  up <- pmin(ifelse(is.na(up), 1, up), 1)
  if (any(lo > up + 1e-9))
    stop("grp.share.lo above grp.share.up for: ",
         paste(nm[lo > up + 1e-9], collapse = ", "), call. = FALSE)
  if (sum(lo) > 1 + 1e-9 || sum(up) < 1 - 1e-9)
    stop("infeasible share bounds: sum(lo) = ", round(sum(lo), 4),
         ", sum(up) = ", round(sum(up), 4), call. = FALSE)
  n <- length(lo)
  if (n > 12)
    .la_unsupported("share group with more than 12 commodities")
  seen <- new.env(parent = emptyenv())
  out <- list()
  add <- function(v) {
    key <- paste(round(v, 10), collapse = "|")
    if (is.null(seen[[key]])) {
      seen[[key]] <- TRUE
      out[[length(out) + 1L]] <<- v
    }
  }
  for (free in c(NA_integer_, seq_len(n))) {
    fixed <- if (is.na(free)) seq_len(n) else setdiff(seq_len(n), free)
    combos <- if (length(fixed) == 0) list(integer(0)) else {
      g <- rep(list(c(FALSE, TRUE)), length(fixed))
      as.list(as.data.frame(t(as.matrix(expand.grid(g)))))
    }
    for (hi in combos) {
      v <- numeric(n)
      v[fixed] <- ifelse(unlist(hi), up[fixed], lo[fixed])
      if (is.na(free)) {
        if (abs(sum(v) - 1) > 1e-9) next
      } else {
        sf <- 1 - sum(v[fixed])
        if (sf < lo[free] - 1e-9 || sf > up[free] + 1e-9) next
        v[free] <- sf
      }
      add(pmin(pmax(v, 0), 1))
    }
  }
  m <- do.call(rbind, out)
  colnames(m) <- nm
  m
}

# ── one-cell evaluation ────────────────────────────────────────────────────────

# Evaluate one process cell against a demand vector, optionally at forced
# output / input-group share vertices (NULL = pick the LP optimum). Returns
# the per-year solved series; all quantities per the template equations.
.la_eval <- function(cell, ctx, dem_vals, out_v = NULL, in_v = NULL) {
  years  <- ctx$hor_years
  ny     <- length(years)
  region <- if (length(cell@region) > 0) cell@region[1] else ctx$region

  lf <- .la_lifespan(cell, region)
  ws <- if (is.finite(lf$start)) lf$start else -Inf
  we <- if (is.finite(lf$end))   lf$end   else  Inf
  olife <- if (is.finite(lf$olife) && lf$olife > 0) lf$olife else Inf

  cap2act <- if (length(cell@cap2act) == 1 && is.finite(cell@cap2act))
    cell@cap2act else 1
  af <- .la_af(cell, years, region)

  outs_all <- unique(as.character(cell@output$comm))
  outs     <- ctx$all_out_comms
  byprod   <- setdiff(outs_all, outs)

  cc <- sapply(outs_all, function(cm)
    .la_series_key(cell@ceff, "comm", cm, "cact2cout", years, region,
                   default = 1, what = "cact2cout"))
  cc <- matrix(cc, nrow = ny, dimnames = list(NULL, outs_all))

  # `use` is eliminated against each output with the same use2cact factor;
  # differing factors would make the pair equations inconsistent.
  u2c_m <- sapply(outs, function(cm)
    .la_series_key(cell@ceff, "comm", cm, "use2cact", years, region,
                   default = 1, what = "use2cact"))
  u2c_m <- matrix(u2c_m, nrow = ny, dimnames = list(NULL, outs))
  if (length(ctx$in_comms) > 0 && ncol(u2c_m) > 1 &&
      any(abs(u2c_m - u2c_m[, 1]) > 1e-12))
    .la_unsupported("use2cact differs across output commodities")
  u2c <- u2c_m[, 1]

  dv <- pmax(unlist(dem_vals[outs]), 1e-9)          # mirror make_demands_()

  # ── output allocation ──
  # grouped >= 2: served total T* maximises backstop displacement
  # (lexicographic 1e6 >> own cost), then the mix is a cost-minimal vertex.
  if (ctx$has_grouped_output && length(outs) >= 2) {
    if (!setequal(ctx$out_comms, ctx$all_out_comms))
      .la_unsupported("comm subset of a grouped output")
    lo <- pmax(ifelse(is.na(ctx$share_lo[outs]), 0, ctx$share_lo[outs]), 0)
    up <- pmin(ifelse(is.na(ctx$share_up[outs]), 1, ctx$share_up[outs]), 1)
    # T* : largest T with sum(min(dv, up*T)) >= T and lo*T <= dv
    t_hi <- min(sum(dv), min(ifelse(lo > 0, dv / lo, Inf)))
    f <- function(T) sum(pmin(dv, up * T)) - T
    if (f(t_hi) < -1e-12) {
      bps <- sort(unique(c(dv / pmax(up, 1e-12), t_hi)))
      bps <- bps[bps <= t_hi + 1e-12]
      t_star <- 0
      prev <- 0
      for (b in bps) {
        if (f(b) >= -1e-12) { prev <- b; next }
        # root in (prev, b]: f is linear on the segment
        slope <- (f(b) - f(prev)) / (b - prev)
        t_star <- prev - f(prev) / slope
        break
      }
      if (t_star == 0 && f(prev) >= -1e-12) t_star <- prev
    } else t_star <- t_hi
    # feasible out range at T*: [max(lo*T), min(dv, up*T)], sum == T*
    o_lo <- lo * t_star
    o_up <- pmin(dv, up * t_star)
    # vertices of the out polytope, expressed as share vertices of s = out/T*
    verts <- .levcost_share_vertices(
      setNames(o_lo / t_star, outs), setNames(o_up / t_star, outs))
    if (!is.null(out_v)) {
      verts <- matrix(out_v[outs], nrow = 1, dimnames = list(NULL, outs))
    }
    out_choices <- lapply(seq_len(nrow(verts)), function(i) verts[i, ] * t_star)
  } else {
    out_choices <- list(setNames(dv, outs))
    verts <- matrix(rep(1, length(outs)) / length(outs), nrow = 1,
                    dimnames = list(NULL, outs))
  }

  # ── input-group vertex choice (independent of the output mix) ──
  prices <- ctx$prices
  in_alloc <- list()      # per group: list(sigma, totinp_per_G)
  for (g in ctx$in_groups) {
    gc <- ctx$in_group_comms[[g]]
    vlo <- ctx$in_share_lo[[g]][gc]
    vup <- ctx$in_share_up[[g]][gc]
    gverts <- .levcost_share_vertices(setNames(ifelse(is.na(vlo), 0, vlo), gc),
                                      setNames(ifelse(is.na(vup), 1, vup), gc))
    if (!is.null(in_v) && !is.null(in_v[[g]]))
      gverts <- matrix(in_v[[g]][gc], nrow = 1, dimnames = list(NULL, gc))
    c2g <- sapply(gc, function(cm)
      .la_series_key(cell@ceff, "comm", cm, "cinp2ginp", years, region,
                     default = 1, what = "cinp2ginp"))
    c2g <- matrix(c2g, nrow = ny, dimnames = list(NULL, gc))
    unit_cost <- sapply(gc, function(cm) {
      pr <- prices[[cm]]
      cv <- .la_series_key(cell@varom, "comm", cm, "cvarom", years, region,
                           default = 0, what = "cvarom")
      ax <- rep(0, ny)
      ae <- cell@aeff
      if (nrow(ae) > 0 && "cinp2ainp" %in% names(ae)) {
        rows <- ae[!is.na(ae$cinp2ainp) & !is.na(ae$comm) &
                     as.character(ae$comm) == cm, , drop = FALSE]
        for (a in unique(as.character(rows$acomm))) {
          co <- .la_series(rows[as.character(rows$acomm) == a, , drop = FALSE],
                           "cinp2ainp", years, region, default = 0)
          av <- .la_series_key(cell@varom, "acomm", a, "avarom", years, region,
                               default = 0, what = "avarom")
          pa <- if (!is.null(prices[[a]])) prices[[a]] else rep(0, ny)
          ax <- ax + co * (pa + av)
        }
      }
      (if (is.null(pr)) rep(0, ny) else pr) + cv + ax
    })
    unit_cost <- matrix(unit_cost, nrow = ny, dimnames = list(NULL, gc))
    # cost of delivering one unit of group input G at vertex sigma:
    # totinp = 1 / sum(sigma * cinp2ginp); cost = totinp * sum(sigma * unit)
    best <- NULL
    for (i in seq_len(nrow(gverts))) {
      sg   <- gverts[i, ]
      conv <- as.numeric(c2g %*% sg)
      if (any(conv <= 1e-12)) next
      cpg  <- as.numeric(unit_cost %*% sg) / conv
      tot  <- sum(cpg)          # constant-year enforced by blocker with groups
      if (is.null(best) || tot < best$tot - 1e-12)
        best <- list(sigma = sg, conv = conv, tot = tot)
    }
    if (is.null(best))
      .la_unsupported("no feasible share vertex in input group '", g, "'")
    in_alloc[[g]] <- best
  }

  g2u <- lapply(ctx$in_groups, function(g)
    .la_series_key(cell@geff, "group", g, "ginp2use", years, region,
                   default = 1, what = "ginp2use"))
  names(g2u) <- ctx$in_groups

  grouped_in <- unlist(ctx$in_group_comms, use.names = FALSE)
  free_in <- setdiff(ctx$in_comms, grouped_in)
  c2u <- lapply(free_in, function(cm)
    .la_series_key(cell@ceff, "comm", cm, "cinp2use", years, region,
                   default = 1, what = "cinp2use"))
  names(c2u) <- free_in

  # ── evaluate each output choice over the horizon, keep the cheapest ──
  eval_out <- function(out_vec) {
    outm <- matrix(0, ny, length(outs_all), dimnames = list(NULL, outs_all))
    grouped <- ctx$has_grouped_output && length(outs) >= 2
    if (grouped) {
      for (cm in outs) outm[, cm] <- out_vec[[cm]]
      act_dem <- rowSums(outm[, outs, drop = FALSE] / cc[, outs, drop = FALSE])
    } else {
      # ungrouped outputs are joint (eqTechActSng per commodity: out_c =
      # act * cact2cout_c): activity is driven by the largest per-commodity
      # requirement, the joint surplus is freely disposed
      act_dem <- do.call(pmax, lapply(outs, function(cm)
        out_vec[[cm]] / cc[, cm]))
    }

    # capacity requirement and greedy build schedule
    denom <- cap2act * af
    if (any(act_dem > 1e-12 & denom <= 1e-12))
      .la_unsupported("zero availability with positive demand")
    r_des <- ifelse(denom > 0, act_dem / denom, 0)
    cap <- numeric(ny); newcap <- numeric(ny)
    builds <- data.frame(yb = integer(), amt = numeric())
    for (i in seq_len(ny)) {
      y <- years[i]
      alive <- builds$amt[y < builds$yb + olife]
      inst <- sum(alive)
      if (r_des[i] > inst + 1e-12 && y >= ws && y <= we) {
        amt <- r_des[i] - inst
        builds <- rbind(builds, data.frame(yb = y, amt = amt))
        newcap[i] <- newcap[i] + amt
        inst <- r_des[i]
      }
      cap[i] <- inst
    }
    cap_ok <- cap * denom
    act <- pmin(act_dem, cap_ok)
    partial <- act < act_dem - 1e-9 & act > 1e-12
    if (any(partial) && grouped)
      .la_unsupported("partially served year with a grouped output")
    if (grouped) {
      scale <- ifelse(act_dem > 1e-12, act / act_dem, 0)
      for (cm in outs) outm[, cm] <- outm[, cm] * scale
    } else {
      # production, not demand: the joint surplus stays in vTechOut
      for (cm in outs) outm[, cm] <- act * cc[, cm]
    }
    for (cm in byprod) outm[, cm] <- act * cc[, cm]     # disposed surplus

    use_req <- act / u2c

    inpm <- matrix(0, ny, length(ctx$in_comms),
                   dimnames = list(NULL, ctx$in_comms))
    for (cm in free_in) inpm[, cm] <- use_req / c2u[[cm]]
    for (g in ctx$in_groups) {
      G <- use_req / g2u[[g]]
      al <- in_alloc[[g]]
      tot <- G / al$conv
      for (cm in names(al$sigma)) inpm[, cm] <- inpm[, cm] + tot * al$sigma[cm]
    }

    # auxiliary flows (eqTechAInp / eqTechAOut)
    ax_in  <- matrix(0, ny, length(ctx$aux_comms),
                     dimnames = list(NULL, ctx$aux_comms))
    ax_out <- ax_in
    ae <- cell@aeff
    if (nrow(ae) > 0 && length(ctx$aux_comms) > 0) {
      for (a in ctx$aux_comms) {
        for (spec in list(c("act2ainp", "act"), c("cap2ainp", "cap"),
                          c("ncap2ainp", "ncap"), c("act2aout", "act"),
                          c("cap2aout", "cap"), c("ncap2aout", "ncap"))) {
          col <- spec[1]
          if (!col %in% names(ae)) next
          co <- .la_series_key(ae, "acomm", a, col, years, region,
                               default = 0, what = col)
          if (all(co == 0)) next
          # capacity-type couplings are per-year coefficients (the aux
          # equation books them as each aux slice's share of the year)
          base <- switch(spec[2], act = act, ncap = newcap, cap = cap)
          tgt <- if (grepl("ainp$", col)) "in" else "out"
          if (tgt == "in") ax_in[, a] <- ax_in[, a] + co * base
          else             ax_out[, a] <- ax_out[, a] + co * base
        }
        for (spec in list(c("cinp2ainp", "in"), c("cinp2aout", "out_from_in"),
                          c("cout2ainp", "in_from_out"), c("cout2aout", "out"))) {
          col <- spec[1]
          if (!col %in% names(ae)) next
          rows <- ae[!is.na(ae[[col]]) & !is.na(ae$acomm) &
                       as.character(ae$acomm) == a, , drop = FALSE]
          for (cm in unique(as.character(rows$comm))) {
            co <- .la_series(rows[as.character(rows$comm) == cm, , drop = FALSE],
                             col, years, region, default = 0)
            flow <- if (grepl("^cinp", col)) {
              if (cm %in% colnames(inpm)) inpm[, cm] else rep(0, ny)
            } else {
              if (cm %in% colnames(outm)) outm[, cm] else rep(0, ny)
            }
            if (grepl("ainp$", col)) ax_in[, a] <- ax_in[, a] + co * flow
            else                     ax_out[, a] <- ax_out[, a] + co * flow
          }
        }
      }
    }

    # ── costs (eqCost terms the mini-model can generate) ──
    eac <- numeric(ny)
    if (nrow(builds) > 0) {
      for (b in seq_len(nrow(builds))) {
        yb <- builds$yb[b]; amt <- builds$amt[b]
        inv <- .la_series(cell@invcost, "invcost", yb, region, default = 0,
                          what = "invcost")
        if (inv == 0) next
        rate <- .la_series(cell@invcost, "wacc", yb, region,
                           default = NA_real_, what = "wacc")
        if (is.na(rate)) rate <- ctx$discount
        pb <- .la_series(cell@invcost, "payback", yb, region,
                         default = NA_real_, what = "payback")
        if (!is.na(pb) && pb == 0) pb <- NA_real_
        life <- if (!is.na(pb)) pb else olife
        ueac <- .la_series(cell@invcost, "eac", yb, region,
                           default = NA_real_, what = "eac")
        unit <- if (!is.na(ueac)) ueac else inv * .crf(rate, life)
        win  <- years >= yb & (is.infinite(life) | years < yb + life)
        eac[win] <- eac[win] + unit * amt
      }
    }
    fixom <- .la_series(cell@fixom, "fixom", years, region, default = 0,
                        what = "fixom") * cap
    varom <- .la_series(cell@varom, "varom", years, region, default = 0,
                        what = "varom") * act
    for (cm in ctx$in_comms)
      varom <- varom + .la_series_key(cell@varom, "comm", cm, "cvarom", years,
                                      region, default = 0) * inpm[, cm]
    for (cm in outs_all)
      varom <- varom + .la_series_key(cell@varom, "comm", cm, "cvarom", years,
                                      region, default = 0) * outm[, cm]
    for (a in ctx$aux_comms)
      varom <- varom + .la_series_key(cell@varom, "acomm", a, "avarom", years,
                                      region, default = 0) *
        (ax_in[, a] + ax_out[, a])

    supply <- rep(0, ny)
    for (cm in ctx$in_comms)
      if (!is.null(prices[[cm]])) supply <- supply + prices[[cm]] * inpm[, cm]
    for (a in ctx$aux_inp_comms)
      if (!is.null(prices[[a]])) supply <- supply + prices[[a]] * ax_in[, a]

    total <- eac + fixom + varom + supply
    # a year is backstop-assisted when any demanded commodity is under-served
    unserved <- rep(FALSE, ny)
    for (cm in outs)
      unserved <- unserved | (outm[, cm] < dv[[cm]] - 1e-9)

    list(years = years, act = act, cap = cap, newcap = newcap,
         out = outm, inp = inpm, ax_in = ax_in, ax_out = ax_out,
         eac = eac, fixom = fixom, varom = varom, supply = supply,
         total = total, unserved = unserved, out_vec = out_vec,
         in_alloc = in_alloc)
  }

  dsc <- (1 + ctx$discount)^(years - as.integer(ctx$base_year))
  best <- NULL
  for (ov in out_choices) {
    s <- eval_out(ov)
    npv <- sum(s$total / dsc)
    if (is.null(best) || npv < best$npv - 1e-12) best <- list(npv = npv, s = s)
  }
  best$s
}

# ── extraction (mirror of levcost_extract_ arithmetic) ─────────────────────────

# Drop exact zeros the way the GLPK csv writers do; return NULL when nothing
# remains, so component presence matches the solve path row for row.
.la_nz <- function(years, values) {
  keep <- abs(values) > 0
  if (!any(keep)) return(NULL)
  data.frame(year = as.integer(years[keep]), value = values[keep])
}

.la_extract <- function(s, ctx, dem_vals, primary_comm = NULL,
                        tech_label = ctx$tech_name,
                        region_label = ctx$region) {
  years <- s$years
  use_act_norm <- is.null(primary_comm) && ctx$has_grouped_output
  comm_lbl <- if (!is.null(primary_comm)) primary_comm else
    if (use_act_norm) "activity" else ctx$comm_label
  group_val <- if (!is.null(ctx$group)) ctx$group else NA_character_
  base_year <- as.integer(ctx$base_year)
  discount  <- ctx$discount

  # own total; a year appears when the model's vTotalCost row would be
  # nonzero -- i.e. own cost nonzero OR backstop active that year
  raw_present <- abs(s$total) > 0 | s$unserved
  if (!any(raw_present)) {
    lc_tbl <- data.frame(tech = tech_label, group = group_val, comm = comm_lbl,
                         region = region_label, year = NA_integer_,
                         levcost = NA_real_, stringsAsFactors = FALSE)
    return(list(levcost = lc_tbl, levcost_npv = NA_real_,
                cost_breakdown = NULL, cost_breakdown_npv = NULL,
                cost_yearly = NULL, levcost_per_act = NULL, scen = NULL))
  }
  tc_df <- data.frame(year = as.integer(years[raw_present]),
                      value = s$total[raw_present])

  out_sum <- rowSums(s$out[, ctx$out_comms, drop = FALSE])
  norm_yr <- NULL
  prim_dem <- 1
  if (use_act_norm) {
    act_ag <- .la_nz(years, s$act)
    if (!is.null(act_ag)) norm_yr <- setNames(act_ag$value,
                                              as.character(act_ag$year))
  } else if (!is.null(primary_comm)) {
    prim_dem <- max(dem_vals[[primary_comm]], 1e-9)
  } else {
    out_ag <- .la_nz(years, out_sum)
    if (!is.null(out_ag) && all(is.finite(out_ag$value)) &&
        all(out_ag$value > 0))
      norm_yr <- setNames(out_ag$value, as.character(out_ag$year))
    else
      prim_dem <- max(sum(unlist(dem_vals)), 1e-9)
  }
  normalise_ <- function(yr_int, val) {
    if (!is.null(norm_yr)) {
      nrm <- norm_yr[as.character(yr_int)]
      ifelse(is.finite(nrm) & nrm > 0, val / nrm, NA_real_)
    } else val / prim_dem
  }

  lc_tbl <- data.frame(tech = tech_label, group = group_val, comm = comm_lbl,
                       region = region_label, year = tc_df$year,
                       levcost = normalise_(tc_df$year, tc_df$value),
                       stringsAsFactors = FALSE)

  yr_int <- tc_df$year
  dsc_tc <- (1 + discount)^(yr_int - base_year)
  npv_num <- sum(ifelse(is.finite(dsc_tc) & dsc_tc > 0,
                        tc_df$value / dsc_tc, 0))
  npv_act_for_act <- NULL
  if (!is.null(norm_yr)) {
    qty_yr <- norm_yr[as.character(yr_int)]
    npv_den <- sum(ifelse(is.finite(dsc_tc) & dsc_tc > 0 & is.finite(qty_yr),
                          qty_yr / dsc_tc, 0))
    npv_act_for_act <- npv_den
  } else if (!is.null(primary_comm)) {
    cact2cout_val <- NA_real_
    ce <- ctx$object@ceff
    if (nrow(ce) > 0 && "cact2cout" %in% names(ce)) {
      r <- ce$cact2cout[ce$comm == primary_comm & !is.na(ce$cact2cout)]
      if (length(r) > 0) cact2cout_val <- as.numeric(r[1])
    }
    act_fr <- .la_nz(years, s$act)
    if (!is.null(act_fr) && is.finite(cact2cout_val) && cact2cout_val > 0) {
      dsc_fr <- (1 + discount)^(act_fr$year - base_year)
      npv_act <- sum(ifelse(is.finite(dsc_fr) & dsc_fr > 0 &
                              is.finite(act_fr$value),
                            act_fr$value / dsc_fr, 0))
      npv_den <- npv_act * cact2cout_val
      npv_act_for_act <- npv_act
    } else {
      npv_den <- prim_dem * sum(ifelse(is.finite(dsc_tc) & dsc_tc > 0,
                                       1 / dsc_tc, 0))
    }
  } else {
    npv_den <- prim_dem * sum(ifelse(is.finite(dsc_tc) & dsc_tc > 0,
                                     1 / dsc_tc, 0))
  }
  lc_npv <- if (is.finite(npv_den) && npv_den > 0) npv_num / npv_den else NA_real_

  cmp_raw <- list(eac    = .la_nz(years, s$eac),
                  fixom  = .la_nz(years, s$fixom),
                  varom  = .la_nz(years, s$varom),
                  input  = .la_nz(years, s$supply))
  # A process that consumes anything reports an input cost, zero included: a
  # free input is priced at zero, and `.la_nz()` drops an all-zero component,
  # which would leave the LCOE looking complete without one.
  if (is.null(cmp_raw$input) && length(c(ctx$in_comms, ctx$aux_inp_comms)) > 0)
    cmp_raw$input <- data.frame(year = as.integer(years), value = 0)

  cbd <- do.call(rbind, Filter(Negate(is.null), lapply(names(cmp_raw), function(nm) {
    d <- cmp_raw[[nm]]; if (is.null(d)) return(NULL)
    data.frame(tech = tech_label, group = group_val, comm = comm_lbl,
               region = region_label, year = d$year, component = nm,
               value = normalise_(d$year, d$value), stringsAsFactors = FALSE)
  })))
  if (!is.null(cbd)) rownames(cbd) <- NULL

  cost_yearly <- data.frame(tech = tech_label, group = group_val,
                            region = region_label, year = tc_df$year,
                            total = tc_df$value, stringsAsFactors = FALSE)
  for (cnm in names(cmp_raw)) {
    d <- cmp_raw[[cnm]]
    if (!is.null(d) && nrow(d) > 0) {
      dd <- data.frame(year = d$year, v__ = d$value)
      names(dd)[2] <- cnm
      cost_yearly <- merge(cost_yearly, dd, by = "year", all.x = TRUE)
    }
  }
  act_raw <- .la_nz(years, s$act)
  if (!is.null(act_raw))
    cost_yearly <- merge(cost_yearly,
                         data.frame(year = act_raw$year, activity = act_raw$value),
                         by = "year", all.x = TRUE)
  cap_raw <- .la_nz(years, s$cap)
  if (!is.null(cap_raw))
    cost_yearly <- merge(cost_yearly,
                         data.frame(year = cap_raw$year, capacity = cap_raw$value),
                         by = "year", all.x = TRUE)
  for (cm in colnames(s$out)) {
    oa <- .la_nz(years, s$out[, cm])
    if (is.null(oa)) next
    names(oa)[2] <- paste0("out_", cm)
    cost_yearly <- merge(cost_yearly, oa, by = "year", all.x = TRUE)
  }
  for (cm in colnames(s$inp)) {
    ia <- .la_nz(years, s$inp[, cm])
    if (is.null(ia)) next
    names(ia)[2] <- paste0("inp_", cm)
    cost_yearly <- merge(cost_yearly, ia, by = "year", all.x = TRUE)
  }
  cy_front <- c("tech", "group", "region", "year")
  cost_yearly <- cost_yearly[, c(cy_front, setdiff(names(cost_yearly), cy_front)),
                             drop = FALSE]
  rownames(cost_yearly) <- NULL

  cbd_npv <- NULL
  if (is.finite(lc_npv) && is.finite(npv_den) && npv_den > 0) {
    npv_parts <- Filter(Negate(is.null), lapply(names(cmp_raw), function(nm) {
      d <- cmp_raw[[nm]]; if (is.null(d) || nrow(d) == 0) return(NULL)
      dsc_c <- (1 + discount)^(d$year - base_year)
      vld <- is.finite(d$value) & is.finite(dsc_c) & dsc_c > 0
      pv <- if (any(vld)) sum(d$value[vld] / dsc_c[vld]) else NA_real_
      data.frame(tech = tech_label, group = group_val, comm = comm_lbl,
                 component = nm, value = pv / npv_den, stringsAsFactors = FALSE)
    }))
    if (length(npv_parts) > 0) {
      cbd_npv <- do.call(rbind, npv_parts)
      rownames(cbd_npv) <- NULL
    }
  }

  cbd_npv_per_act <- NULL
  if (!is.null(npv_act_for_act) && is.finite(npv_act_for_act) &&
      npv_act_for_act > 0) {
    if (isTRUE(all.equal(npv_act_for_act, npv_den, tolerance = 1e-9))) {
      cbd_npv_per_act <- cbd_npv
    } else {
      pa <- Filter(Negate(is.null), lapply(names(cmp_raw), function(nm) {
        d <- cmp_raw[[nm]]; if (is.null(d) || nrow(d) == 0) return(NULL)
        dsc_c <- (1 + discount)^(d$year - base_year)
        vld <- is.finite(d$value) & is.finite(dsc_c) & dsc_c > 0
        pv <- if (any(vld)) sum(d$value[vld] / dsc_c[vld]) else NA_real_
        data.frame(tech = tech_label, group = group_val, comm = comm_lbl,
                   component = nm, value = pv / npv_act_for_act,
                   stringsAsFactors = FALSE)
      }))
      if (length(pa) > 0) {
        cbd_npv_per_act <- do.call(rbind, pa)
        rownames(cbd_npv_per_act) <- NULL
      }
    }
  }

  lc_act <- NULL
  if (ctx$has_grouped_output) {
    act_ag2 <- if (!is.null(norm_yr))
      data.frame(year = as.integer(names(norm_yr)), value = unname(norm_yr))
    else .la_nz(years, s$act)
    if (!is.null(act_ag2) && nrow(act_ag2) > 0) {
      mrg <- merge(tc_df, act_ag2, by = "year", suffixes = c("_cost", "_act"))
      mrg$lca <- ifelse(is.finite(mrg$value_act) & mrg$value_act != 0,
                        mrg$value_cost / mrg$value_act, NA_real_)
      lc_act <- data.frame(
        tech = tech_label, group = group_val, comm = comm_lbl,
        region = region_label, year = mrg$year, activity = mrg$value_act,
        cost = mrg$value_cost, levcost_per_act = mrg$lca,
        stringsAsFactors = FALSE)
    }
  }

  list(levcost = lc_tbl, levcost_npv = lc_npv,
       cost_breakdown = cbd, cost_breakdown_npv = cbd_npv,
       cost_breakdown_npv_per_act = cbd_npv_per_act,
       cost_yearly = cost_yearly, levcost_per_act = lc_act,
       scen = NULL, series = s)
}

# ── applicability ──────────────────────────────────────────────────────────────

# Cheap static checks; empty result = the analytic path may be attempted.
# Conditions found mid-run raise `levcost_analytic_unsupported` instead.
.levcost_analytic_blockers <- function(ctx) {
  blk <- character(0)
  say <- function(...) blk <<- c(blk, paste0(...))
  if (isTRUE(ctx$as_scenario)) say("as_scenario = TRUE needs a solved scenario")
  if (!identical(ctx$timeframe, "ANNUAL")) say("timeframe = \"native\"")
  emis <- vapply(ctx$levies, function(x) .levcost_is_emis(x@name), logical(1))
  if (any(!emis)) say("a tax or subsidy")
  if (any(emis)) say("the price of an emission")
  if (length(ctx$user_costs)) say("a user cost")
  if (length(ctx$hor_years) > 1 && any(diff(ctx$hor_years) != 1L))
    say("non-yearly horizon grid")
  slice_ok <- function(x) all(is.na(x) | x == "ANNUAL")
  for (nm in names(ctx$tech_objects)) {
    t <- ctx$tech_objects[[nm]]
    if (isTRUE(t@optimizeRetirement)) say("optimizeRetirement")
    if (nrow(t@weather) > 0) say("unresolved @weather rows")
    ce <- t@ceff
    if (nrow(ce) > 0) {
      for (cc in c("afc.lo", "afc.up", "afc.fx"))
        if (cc %in% names(ce) && any(!is.na(ce[[cc]]))) say("@ceff ", cc)
    }
    for (sl in c("ceff", "aeff", "af", "afs", "varom", "invcost", "fixom")) {
      d <- methods::slot(t, sl)
      if (nrow(d) > 0 && "timeslice" %in% names(d) &&
          !slice_ok(as.character(d$timeslice)))
        say("sub-annual timeslice rows in @", sl)
      if (!ctx$has_variants && nrow(d) > 0) {
        for (k in c("vintage", "cluster"))
          if (k %in% names(d) && any(!is.na(d[[k]])))
            say(k, "-keyed rows in @", sl, " of an unexpanded process")
      }
    }
    for (cc in c("af.lo", "afs.lo")) {
      d <- if (cc == "af.lo") t@af else t@afs
      if (nrow(d) > 0 && cc %in% names(d) && any(!is.na(d[[cc]])))
        say("@af lower bound (", cc, ")")
    }
    inv <- t@invcost
    if (nrow(inv) > 0 && "year" %in% names(inv) &&
        length(unique(inv$year[!is.na(inv$invcost)])) > 1)
      say("year-varying invcost (build-timing choice)")
  }
  # supplies must be pure constant-or-interpolated prices
  for (cm in names(ctx$supply_objects)) {
    sup <- ctx$supply_objects[[cm]]
    if (!isS4(sup)) next
    if (.hasSlot(sup, "weather") && nrow(sup@weather) > 0)
      say("weather-dependent supply '", cm, "'")
    if (.hasSlot(sup, "reserve") && nrow(sup@reserve) > 0)
      say("reserve-constrained supply '", cm, "'")
    if (.hasSlot(sup, "supply") && nrow(sup@supply) > 0) {
      av <- sup@supply
      for (cc in intersect(c("ava.lo", "ava.up", "ava.fx"), names(av)))
        if (any(is.finite(av[[cc]]))) say("availability-bounded supply '", cm, "'")
      if ("timeslice" %in% names(av) &&
          !slice_ok(as.character(av$timeslice)))
        say("sub-annual supply price for '", cm, "'")
    }
  }
  # group substitution: the vertex choice is made once for the whole horizon,
  # which equals the LP only when the ranking cannot flip between years
  has_groups <- length(ctx$in_groups) > 0 ||
    (ctx$has_grouped_output && length(ctx$all_out_comms) >= 2)
  if (has_groups) {
    varies <- function(x) length(unique(round(x, 12))) > 1
    for (cm in names(ctx$prices)) if (varies(ctx$prices[[cm]]))
      say("year-varying price with group substitution ('", cm, "')")
    for (nm in names(ctx$tech_objects)) {
      t <- ctx$tech_objects[[nm]]
      for (sl in c("ceff", "geff", "varom")) {
        d <- methods::slot(t, sl)
        if (nrow(d) > 0 && "year" %in% names(d) && any(!is.na(d$year)))
          say("year-keyed @", sl, " rows with group substitution")
      }
    }
  }
  unique(blk)
}

# ── driver ─────────────────────────────────────────────────────────────────────

.levcost_analytic_run <- function(ctx) {
  base_dvals <- ctx$base_dvals

  if (ctx$has_variants) {
    per_variant <- list()
    for (nm in names(ctx$tech_objects)) {
      cell <- ctx$tech_objects[[nm]]
      s <- .la_eval(cell, ctx, base_dvals)
      res <- .la_extract(s, ctx, base_dvals[ctx$out_comms], tech_label = nm)
      per_variant[[nm]] <- .levcost_variant_result(
        res, name = nm, object = cell, out_comms = ctx$out_comms,
        discount = ctx$discount, base_year = ctx$base_year, scen = NULL)
      per_variant[[nm]]$method <- "analytic"
      per_variant[[nm]] <- .levcost_as_set(per_variant[[nm]], ctx$set)
    }
    if (length(per_variant) == 0)
      stop("No variant of '", ctx$tech_name, "' produced a levelized cost.",
           call. = FALSE)
    out <- .levcost_variants_object(per_variant, ctx$vprov, ctx$tech_name)
    attr(out, "method") <- "analytic"
    return(out)
  }

  cell <- ctx$tech_objects[[1]]
  s_base <- .la_eval(cell, ctx, base_dvals)
  base_res <- .la_extract(s_base, ctx, base_dvals[ctx$out_comms])

  out_comms <- ctx$out_comms
  frontier_raw <- list()
  if (ctx$do_frontier) {
    for (prim in out_comms) {
      si <- if (is.finite(ctx$share_up[[prim]])) ctx$share_up[[prim]] else
        1 / length(out_comms)
      n_other <- length(out_comms) - 1
      dv_oth <- if (n_other > 0) (1 - si) / n_other else 0
      dem_fr <- setNames(rep(max(dv_oth, 1e-6), length(out_comms)), out_comms)
      dem_fr[[prim]] <- si
      s_fr <- .la_eval(cell, ctx, dem_fr)
      fr_res <- .la_extract(s_fr, ctx, dem_fr, primary_comm = prim)
      frontier_raw[[paste0("max_", prim)]] <- c(fr_res,
        list(primary_comm = prim, primary_input = NA_character_,
             dem_vals = dem_fr))
    }
    if (length(ctx$in_groups) > 0) {
      inp_groups <- Filter(function(g) length(ctx$in_group_comms[[g]]) >= 2,
                           ctx$in_groups)
      ce0 <- ctx$object@ceff
      for (prim_out in out_comms) {
        si_out <- if (is.finite(ctx$share_up[[prim_out]]))
          ctx$share_up[[prim_out]] else 1 / length(out_comms)
        n_oth <- length(out_comms) - 1
        dv_oth <- if (n_oth > 0) (1 - si_out) / n_oth else 0
        dem_ifr <- setNames(rep(max(dv_oth, 1e-6), length(out_comms)), out_comms)
        dem_ifr[[prim_out]] <- si_out
        for (grp in inp_groups) {
          grp_comms <- ctx$in_group_comms[[grp]]
          already_fixed <- character(0)
          if ("grp.share.fx" %in% names(ce0)) {
            for (cm in grp_comms)
              if (any(ce0$comm == cm & !is.na(ce0$grp.share.fx)))
                already_fixed <- c(already_fixed, cm)
          }
          vary_comms <- setdiff(grp_comms, already_fixed)
          if (length(vary_comms) < 2) next
          for (prim_inp in vary_comms) {
            inp_su <- ctx$in_share_up[[grp]][[prim_inp]]
            fx_val <- if (is.finite(inp_su)) inp_su else 1.0
            other_comms <- setdiff(grp_comms, prim_inp)
            other_fx <- if (length(other_comms) > 0)
              (1 - fx_val) / length(other_comms) else 0
            iv <- setNames(rep(other_fx, length(grp_comms)), grp_comms)
            iv[[prim_inp]] <- fx_val
            s_ifr <- .la_eval(cell, ctx, dem_ifr,
                              in_v = setNames(list(iv), grp))
            ifr_res <- .la_extract(s_ifr, ctx, dem_ifr,
                                   primary_comm = prim_out)
            frontier_raw[[paste0("max_", prim_out, "_max_", prim_inp)]] <-
              c(ifr_res, list(primary_comm = prim_out,
                              primary_input = prim_inp, dem_vals = dem_ifr))
            if (ctx$verbose)
              .say("Input frontier: max_", prim_out, "_max_", prim_inp)
          }
        }
      }
    }
  }

  # frontier assembly (mirror of `levcost_technology_()`, section 13)
  frontier_df <- NULL
  levcost_by_comm <- NULL
  levcost_by_act <- NULL
  levcost_by_act_cbd <- NULL
  if (length(frontier_raw) > 0) {
    bc <- lapply(names(frontier_raw), function(nm) {
      fr <- frontier_raw[[nm]]
      d <- fr$cost_breakdown_npv
      if (is.null(d)) return(NULL)
      d$scenario <- nm
      d$comm <- fr$primary_comm
      d$primary_input <- fr$primary_input
      d
    })
    levcost_by_comm <- do.call(rbind, Filter(Negate(is.null), bc))
    if (!is.null(levcost_by_comm)) rownames(levcost_by_comm) <- NULL

    act_rows <- lapply(names(frontier_raw), function(nm) {
      fr <- frontier_raw[[nm]]
      lca <- fr$levcost_per_act
      if (is.null(lca) || nrow(lca) == 0) return(NULL)
      dsc <- (1 + ctx$discount)^(lca$year - as.integer(ctx$base_year))
      vc <- is.finite(lca$cost) & is.finite(dsc) & dsc > 0
      va <- is.finite(lca$activity) & is.finite(dsc) & dsc > 0
      npv_cost <- if (any(vc)) sum(lca$cost[vc] / dsc[vc]) else NA_real_
      npv_act <- if (any(va)) sum(lca$activity[va] / dsc[va]) else NA_real_
      data.frame(tech = lca$tech[1], group = lca$group[1], scenario = nm,
                 primary_comm = fr$primary_comm,
                 primary_input = fr$primary_input,
                 npv_act = if (is.finite(npv_act) && npv_act > 0)
                   npv_cost / npv_act else NA_real_,
                 stringsAsFactors = FALSE)
    })
    levcost_by_act <- do.call(rbind, Filter(Negate(is.null), act_rows))
    if (!is.null(levcost_by_act)) rownames(levcost_by_act) <- NULL

    acbd <- lapply(names(frontier_raw), function(nm) {
      fr <- frontier_raw[[nm]]
      d <- fr$cost_breakdown_npv_per_act
      if (is.null(d) || nrow(d) == 0) return(NULL)
      d$scenario <- nm
      d$primary_comm <- fr$primary_comm
      d$primary_input <- fr$primary_input
      d
    })
    levcost_by_act_cbd <- do.call(rbind, Filter(Negate(is.null), acbd))
    if (!is.null(levcost_by_act_cbd)) rownames(levcost_by_act_cbd) <- NULL

    if (length(out_comms) == 2) {
      c1 <- out_comms[1]; c2 <- out_comms[2]
      out_only <- names(frontier_raw)[vapply(frontier_raw, function(fr)
        is.na(fr$primary_input), logical(1))]
      fr_pts <- do.call(rbind, lapply(out_only, function(nm) {
        fr <- frontier_raw[[nm]]
        s <- fr$series
        keep <- abs(s$total) > 0 | s$unserved
        yrs <- s$years[keep]
        if (length(yrs) == 0) return(NULL)
        p1 <- s$out[keep, c1]; p2 <- s$out[keep, c2]
        data.frame(scenario = nm, year = as.integer(yrs),
                   prod_comm1 = ifelse(abs(p1) > 0, p1, NA_real_),
                   prod_comm2 = ifelse(abs(p2) > 0, p2, NA_real_),
                   total_cost = ifelse(abs(s$total[keep]) > 0,
                                       s$total[keep], NA_real_),
                   stringsAsFactors = FALSE)
      }))
      if (!is.null(fr_pts) && nrow(fr_pts) > 0) {
        fr_pts$tech <- ctx$tech_name
        fr_pts$comm1 <- c1
        fr_pts$comm2 <- c2
        fr_pts$share_up_comm1 <- ctx$share_up[[c1]]
        fr_pts$share_up_comm2 <- ctx$share_up[[c2]]
        frontier_df <- fr_pts
        rownames(frontier_df) <- NULL
      }
    }
  }

  # all corner solutions of every share polytope (user request: not just the
  # cost-minimal one); per-activity NPV metrics per vertex
  frontier_vertices <- NULL
  if (isTRUE(ctx$frontier)) {
    vx <- list()
    dsc <- (1 + ctx$discount)^(ctx$hor_years - as.integer(ctx$base_year))
    eval_vertex <- function(direction, shares, out_v = NULL, in_v = NULL) {
      sv <- tryCatch(.la_eval(cell, ctx, base_dvals, out_v = out_v, in_v = in_v),
                     levcost_analytic_unsupported = function(e) NULL)
      if (is.null(sv)) return(NULL)
      npv_act <- sum(sv$act / dsc)
      if (npv_act <= 0) return(NULL)
      comp <- vapply(list(sv$eac, sv$fixom, sv$varom, sv$supply),
                     function(v) sum(v / dsc) / npv_act, numeric(1))
      data.frame(direction = direction, comm = names(shares),
                 share = unname(shares),
                 levcost_npv_act = sum(sv$total / dsc) / npv_act,
                 eac = comp[1], fixom = comp[2], varom = comp[3],
                 input = comp[4], stringsAsFactors = FALSE)
    }
    if (ctx$has_grouped_output && length(ctx$all_out_comms) >= 2) {
      ov <- .levcost_share_vertices(ctx$share_lo[ctx$all_out_comms],
                                    ctx$share_up[ctx$all_out_comms])
      for (i in seq_len(nrow(ov))) {
        r <- eval_vertex("output", ov[i, ], out_v = ov[i, ])
        if (!is.null(r)) { r$vertex <- paste0("out_v", i); vx[[length(vx) + 1L]] <- r }
      }
    }
    for (g in ctx$in_groups) {
      gc <- ctx$in_group_comms[[g]]
      if (length(gc) < 2) next
      gv <- .levcost_share_vertices(ctx$in_share_lo[[g]][gc],
                                    ctx$in_share_up[[g]][gc])
      for (i in seq_len(nrow(gv))) {
        r <- eval_vertex(paste0("input:", g), gv[i, ],
                         in_v = setNames(list(gv[i, ]), g))
        if (!is.null(r)) {
          r$vertex <- paste0(g, "_v", i)
          vx[[length(vx) + 1L]] <- r
        }
      }
    }
    if (length(vx) > 0) {
      frontier_vertices <- do.call(rbind, vx)
      best <- tapply(frontier_vertices$levcost_npv_act,
                     frontier_vertices$direction, min, na.rm = TRUE)
      frontier_vertices$optimal <-
        abs(frontier_vertices$levcost_npv_act -
              best[frontier_vertices$direction]) < 1e-9
      cf <- c("vertex", "direction", "comm", "share")
      frontier_vertices <- frontier_vertices[
        , c(cf, setdiff(names(frontier_vertices), cf)), drop = FALSE]
      rownames(frontier_vertices) <- NULL
    }
  }

  result <- list(
    levcost            = base_res$levcost,
    levcost_npv        = setNames(base_res$levcost_npv, ctx$tech_name),
    cost_breakdown     = base_res$cost_breakdown,
    cost_breakdown_npv = base_res$cost_breakdown_npv,
    levcost_per_act    = base_res$levcost_per_act,
    cost_yearly        = base_res$cost_yearly,
    frontier           = frontier_df,
    levcost_by_comm    = levcost_by_comm,
    levcost_by_act     = levcost_by_act,
    levcost_by_act_cbd = levcost_by_act_cbd,
    input_frontier     = tech_share_frontier(ctx$object),
    frontier_vertices  = frontier_vertices,
    discount           = ctx$discount,
    base_year          = as.integer(ctx$base_year),
    units              = .levcost_tech_units(ctx$object, ctx$out_comms),
    scenario           = NULL,
    method             = "analytic"
  )
  class(result) <- c("levcost", "list")
  .levcost_as_set(result, ctx$set)
}

#### Storage ####

# =============================================================================
# levcost() for `storage` -- levelized cost of storage (LCOS)
# =============================================================================
# A store creates no energy: it buys at one time, sells at another, and loses
# `inp.eff * out.eff` on the way. So its levelized cost is per unit DISCHARGED,
# which makes it directly comparable with a technology's LCOE, and it depends on
# something no slot carries -- how often the store cycles. `cycles` supplies it.
#
# The unit basis is one unit delivered per cycle. Everything else follows:
#
#   level drawn per cycle = 1 / out.eff       (vStorageOut is already post-out.eff)
#   stgCap                = 1 / out.eff       (the peak level)
#   charged per cycle     = 1 / (out.eff * inp.eff)
#   outCap                = stgCap / duration (energy-to-power ratio)
#   inpCap                = outCap * inp2out, or stgCap * inp2stg
# A part with no ratio linking it is sized by its own flow: the representative
# cycle charges in one half and discharges in the other (`.lcs_half`), so
#   inpCap = charged * cycles / (cap2act * .lcs_half)   (outCap likewise).
#
#   LCOS = ( sum_part eac_part * cap_part
#          + sum_part fixom_part * cap_part
#          + cycles * (inp.varom*charged + out.varom*1 + stg.varom*stgCap)
#          + cycles * price * charged                <- the charging term
#          + sum(aux price * aux input) - sum(aux price * aux output) )
#          / (cycles * 1)
# The charging term and the auxiliary inputs are the component `input`, the
# auxiliary outputs with a price the component `export`.
#
# Both engines are implemented and must agree: `.levcost_storage_analytic()`
# evaluates the closed form above, `.levcost_storage_solve()` builds a
# representative-CYCLE mini-model (see below) and reads the solution back. The
# parity test in test-levcost-storage.R is the guard that keeps them honest.
#
# The mini-model is one cycle, weighted up to a year, rather than 8760
# timeslices: a calendar of two timeslices (CHG, DIS) with
# `year_fraction = 1/cycles` gives the CHG/DIS slices `weight = cycles` and
# `share * weight == 1`, so one modelled cycle IS a year (the top slice is
# full-year magnitude, weight 1, and carries no flows here). `cycle = "timeframe"`
# closes the cycle inside the representative period. Note `year_fraction` must be passed to BOTH
# `make_timetable()` and `newCalendar()` -- the latter validates the shares
# against its own default of 1 and errors otherwise.
#
# Flows in the solution are per-timeslice while costs are annualised by the
# timeslice weight, so annual delivered energy is `vStorageOut * weight`.
# =============================================================================

#' Scalar value of a storage ratio slot (`duration`, `inp2out`, `inp2stg`)
#'
#' A levelized cost needs a definite sizing, so a genuine range is refused: the
#' model would pick a point on it, and which point depends on the rest of the
#' system, which is exactly what a single-process metric cannot see.
#' @noRd
.lcs_ratio <- function(df, base, years, region, default = 1) {
  fx <- .la_series(df, paste0(base, ".fx"), years, region, default = NA_real_,
                   what = paste0(base, ".fx"))
  if (all(!is.na(fx))) return(fx)
  bare <- .la_series(df, base, years, region, default = NA_real_, what = base)
  if (all(!is.na(bare))) return(bare)
  lo <- .la_series(df, paste0(base, ".lo"), years, region, default = NA_real_)
  up <- .la_series(df, paste0(base, ".up"), years, region, default = NA_real_)
  if (all(!is.na(lo)) && all(!is.na(up))) {
    if (isTRUE(all.equal(lo, up))) return(lo)
    .la_unsupported(base, " is a range (", base, ".lo != ", base,
                    ".up); levcost needs a fixed ratio")
  }
  if (all(!is.na(lo)) || all(!is.na(up))) {
    .la_unsupported("one-sided ", base, " bound; levcost needs a fixed ratio")
  }
  rep(as.numeric(default), length(years))
}

#' Does this storage have a capacity variable for the given part?
#'
#' Structure follows data: a part carrying nothing but a commodity gets no
#' capacity variable, so its `invcost`/`fixom` never enter the objective. The
#' analytic path must mirror that or it would price capacity the solver never
#' builds. One predicate, shared with the mapping layer, so the two agree.
#' @noRd
.lcs_has_part <- function(object, part) {
  nzchar(.storage_part_decl(object, part))
}

# Share of the year the representative cycle charges (and discharges) in.
.lcs_half <- 0.5

# A part's cap2act (capacity -> annual flow), 8760 when not given.
.lcs_cap2act <- function(d) {
  v <- if (nrow(d) && "cap2act" %in% names(d)) suppressWarnings(as.numeric(d$cap2act[1])) else NA
  if (is.na(v)) 8760 else v
}

#' Yearly drivers of the auxiliary flows of a storage of the given size
#'
#' `flows` holds the yearly charged and discharged energy and the level, `caps`
#' the capacity of each part. New capacity counts when it is built, `pho` when
#' it ends, per unit of the reservoir (`eqStoragePhaseOut`); nothing retires
#' early here.
#' @noRd
.lcs_aux_drivers <- function(ctx, flows, caps) {
  built <- .levcost_built(ctx$hor_years, ctx$object, ctx$region)
  out <- list(cinp = flows$charged, cout = flows$delivered, stg = flows$level,
              pho = caps$stg * replace(built, 1L, 0))
  for (p in names(caps)) {
    out[[paste0(p, ".cap")]]  <- caps[[p]]
    out[[paste0(p, ".ncap")]] <- caps[[p]] * built
  }
  out
}

#' Yearly value of the auxiliary inputs (`ainp`) or outputs (`aout`)
#' @noRd
.lcs_aux_cost <- function(ctx, drivers, side = c("ainp", "aout")) {
  side  <- match.arg(side)
  years <- ctx$hor_years
  cost  <- rep(0, length(years))
  comms <- if (side == "ainp") ctx$aux_inputs else ctx$aux_outputs
  if (!length(comms)) return(cost)
  ae <- ctx$object@aeff
  base <- stats::setNames(drivers, paste0(names(drivers), "2", side))
  base <- base[intersect(names(base), names(ae))]
  if (!length(base)) return(cost)
  for (a in comms) {
    d <- ae[!is.na(ae$acomm) & as.character(ae$acomm) == a, , drop = FALSE]
    set <- rowSums(!is.na(d[, names(base), drop = FALSE])) > 0
    if ("timeslice" %in% names(d) && any(!is.na(d$timeslice[set])))
      .la_unsupported("timeslice-keyed @aeff of '", a, "'")
    use <- Reduce(`+`, lapply(names(base), function(k)
      base[[k]] * .la_series(d, k, years, ctx$region, default = 0)))
    if (any(use != 0))
      cost <- cost + use * (ctx$aux_price(a, ctx$region) %||% 0)
  }
  cost
}

#' What both engines leave out: the end of a life that ends with the horizon,
#' and the credit for the auxiliary outputs
#' @noRd
.lcs_add_aux <- function(ctx, res) {
  end <- list(pho = res$caps$stg * .levcost_end_after(ctx, ctx$region))
  .levcost_add_costs(res, list(
    input  = .lcs_aux_cost(ctx, end),
    export = -.lcs_aux_cost(ctx, .lcs_aux_flows(ctx, res), "aout")))
}

#' The drivers of the auxiliary flows of a priced storage, its end of life
#' included
#' @noRd
.lcs_aux_flows <- function(ctx, res) {
  out <- .lcs_aux_drivers(ctx, caps = res$caps,
    flows = list(charged = res$charged, delivered = res$annual_out,
                 level = ctx$cycles * res$caps$stg))
  out$pho <- out$pho + res$caps$stg * .levcost_end_after(ctx, ctx$region)
  out
}

#' Closed-form levelized cost of a storage
#' @noRd
.levcost_storage_analytic <- function(ctx) {
  object <- ctx$object
  years  <- ctx$hor_years
  region <- ctx$region
  ny     <- length(years)

  eff <- function(k) {
    v <- .la_series(object@seff, k, years, region, default = 1, what = k)
    if (any(!is.finite(v)) || any(v <= 0 | v > 1))
      .la_unsupported("@seff$", k, " outside (0, 1]")
    v
  }
  inpeff <- eff("inp.eff")
  outeff <- eff("out.eff")

  duration <- .lcs_ratio(object@duration, "duration", years, region, NA_real_)
  inp2out  <- .lcs_ratio(object@inp2out,  "inp2out",  years, region, 1)
  # legacy objects predate the slot; treat an absent slot as undeclared
  i2s_df <- tryCatch(object@inp2stg, error = function(e) data.frame())
  inp2stg <- .lcs_ratio(i2s_df, "inp2stg", years, region, NA_real_)
  if (any(duration <= 0, na.rm = TRUE)) .la_unsupported("duration must be positive")

  # unit basis: one unit delivered per cycle
  delivered <- rep(1, ny)
  stgCap    <- delivered / outeff
  charged   <- delivered / (outeff * inpeff)
  # a part no ratio links is sized by its own flow over its half of the cycle
  flow_cap <- function(e, d) e * ctx$cycles / (.lcs_cap2act(d) * .lcs_half)
  outCap    <- if (all(!is.na(duration))) stgCap / duration
               else flow_cap(delivered, object@output)
  # the ratio triangle: prefer the declared inp2out route; a storage sized by
  # its C-rate alone (inp2stg declared, inp2out not) uses inp = stg * inp2stg
  has_i2o <- nrow(object@inp2out) > 0
  inpCap  <- if (has_i2o) outCap * inp2out
             else if (!all(is.na(inp2stg))) stgCap * inp2stg
             else flow_cap(charged, object@input)
  if (has_i2o && !all(is.na(inp2stg)) &&
      any(abs(stgCap * inp2stg - outCap * inp2out) >
            1e-6 * pmax(abs(outCap * inp2out), 1e-12))) {
    warning("levcost(): storage '", object@name, "' declares both inp2out ",
            "and inp2stg and they disagree; sizing the charger by inp2out.",
            call. = FALSE)
  }

  caps <- list(out = outCap, stg = stgCap, inp = inpCap)
  for (p in c("stg", "inp"))
    if (!.lcs_has_part(object, p)) caps[[p]] <- rep(0, ny)

  life <- .la_lifespan(object, region)
  olife <- if (is.na(life$olife)) Inf else life$olife

  # annuity, per part, on that part's own capacity, at that part's own wacc
  # and payback; a part without them takes the discharger's (`out.*`), then
  # the discount rate and the operational life -- the order R/eac.R's
  # `.eac_one()` resolves the solver's pStorage{Stg,Inp}Eac in.
  part_series <- function(p, what) {
    v <- .la_series(object@invcost, paste0(p, ".", what), years, region,
                    default = NA_real_, what = paste0(p, ".", what))
    if (all(is.na(v)) && p != "out")
      v <- .la_series(object@invcost, paste0("out.", what), years, region,
                      default = NA_real_, what = paste0("out.", what))
    v
  }

  eac <- rep(0, ny)
  eac_parts <- list()
  for (p in c("out", "stg", "inp")) {
    rate <- part_series(p, "wacc")
    if (all(is.na(rate))) rate <- rep(ctx$discount, ny)
    pb <- part_series(p, "payback")
    span <- if (all(!is.na(pb)) && all(pb > 0)) pb[1] else olife
    inv <- .la_series(object@invcost, paste0(p, ".invcost"), years, region,
                      default = 0, what = paste0(p, ".invcost"))
    ue <- .la_series(object@invcost, paste0(p, ".eac"), years, region,
                     default = NA_real_, what = paste0(p, ".eac"))
    # a unit keeps the annuity of the year it was built
    unit <- .levcost_at_build(
      ifelse(!is.na(ue), ue, inv * .crf(rate, rep(span, ny))),
      years, object, region)
    eac_parts[[p]] <- unit * caps[[p]]
    eac <- eac + eac_parts[[p]]
  }

  fixom <- rep(0, ny)
  for (p in c("out", "stg", "inp")) {
    fx <- .la_series(object@fixom, paste0(p, ".fixom"), years, region,
                     default = 0, what = paste0(p, ".fixom"))
    fixom <- fixom + fx * caps[[p]]
  }

  # varom is charged per unit flowed / held, once per cycle
  inpcost <- .la_series(object@varom, "inp.varom", years, region, default = 0,
                        what = "inp.varom")
  outcost <- .la_series(object@varom, "out.varom", years, region, default = 0,
                        what = "out.varom")
  stgcost <- .la_series(object@varom, "stg.varom", years, region, default = 0,
                        what = "stg.varom")
  varom <- ctx$cycles * (inpcost * charged + outcost * delivered +
                           stgcost * stgCap)

  # the charging term: the commodity the store consumes, priced like a
  # technology's fuel. Round-trip loss shows up here AND in the denominator.
  price <- ctx$price %||% rep(0, ny)
  supply <- ctx$cycles * price * charged +
    .lcs_aux_cost(ctx, .lcs_aux_drivers(
      ctx, caps = caps,
      flows = list(charged = ctx$cycles * charged,
                   delivered = ctx$cycles * delivered,
                   level = ctx$cycles * stgCap)))

  annual_out <- ctx$cycles * delivered
  total <- eac + fixom + varom + supply

  list(years = years, total = total, annual_out = annual_out,
       components = list(eac = eac, fixom = fixom, varom = varom,
                         input = supply),
       eac_parts = eac_parts, caps = caps,
       charged = ctx$cycles * charged)
}

#' Build and solve the representative-cycle mini-model for a storage
#'
#' The store is the only path from the charging slice to the discharging one:
#' the supply is available in `CHG` only (`ava.up = 0` in `DIS`), so a unit of
#' demand placed in `DIS` can be met by nothing else. Without that restriction
#' the model would serve the demand straight from the supply and the store would
#' never be built -- a zero-cost answer that looks plausible and is wrong.
#' @noRd
.levcost_storage_solve <- function(ctx) {
  object <- ctx$object
  years  <- ctx$hor_years
  region <- ctx$region
  cycles <- ctx$cycles

  out_comm <- as.character(object@output$comm)[1]
  inp_comm <- if (nrow(object@input) > 0 && !is.na(object@input$comm[1]))
    as.character(object@input$comm)[1] else out_comm

  tt  <- make_timetable(struct = list(CYCLE = c(CHG = .lcs_half, DIS = 1 - .lcs_half)),
                        year_fraction = 1 / cycles)
  cal <- newCalendar(timetable = tt, year_fraction = 1 / cycles,
                     name = "levcost_cycle")

  # a store cannot close its cycle across a representative period that is not
  # the whole year, so the cycle is pinned to the parent timeframe whatever
  # the object declared
  object@cycle <- "timeframe"
  object@region   <- region
  object@aeff <- .levcost_drop_reused(ctx)

  big <- 1e6
  price <- rep_len(ctx$price %||% 0, length(years))
  sup <- newSupply(
    name = ".LCS_SUP", commodity = inp_comm,
    supply = data.frame(
      region = region,
      year = rep(years, 2L),
      timeslice = rep(c("CHG", "DIS"), each = length(years)),
      ava.up = rep(c(big, 0), each = length(years)),
      cost = rep(price, 2L),
      stringsAsFactors = FALSE))

  # one unit delivered per cycle, placed in the discharging slice
  dem <- newDemand(
    name = ".LCS_DEM", commodity = out_comm, region = region,
    demand = data.frame(region = region, year = rep(years, each = 1L),
                        timeslice = "DIS", demand = 1,
                        stringsAsFactors = FALSE))

  # the STORED commodity is declared too: a store whose reservoir medium is
  # neither its input nor its output (electricity into a battery stock out as
  # vehicle-km) would otherwise reference a name the mini-model never declares
  stg_comm <- tryCatch(as.character(object@storage$comm)[1],
                       error = function(e) NA_character_)
  if (length(stg_comm) != 1L || is.na(stg_comm) || !nzchar(stg_comm)) {
    stg_comm <- character(0)
  }
  aux_comm <- as.character(object@aux$acomm)
  comms <- unique(c(inp_comm, out_comm, stg_comm, aux_comm[!is.na(aux_comm)]))
  comms <- lapply(comms, function(cm)
    newCommodity(name = cm, timeframe = "CYCLE"))
  aux_sup <- .levcost_aux_supplies(ctx, region)

  repo <- do.call(newRepository, c(list(name = ".LCS_REPO"), comms, aux_sup,
                                   list(sup, dem, object)))
  mdl <- newModel(name = ".LCS", region = region, discount = ctx$discount,
                  calendar = cal, horizon = ctx$horizon, data = repo)
  # The mini-model's calendar IS one representative cycle (`year_fraction =
  # 1 / cycles`), not a sample of a larger calendar, so it has no gaps for the
  # storage chain to cross and nothing to reference: keep the gap machinery,
  # and its no-reference warning, out of an internal two-slice solve.
  .bg_prev <- options::opt("bridge_storage_gaps")
  options(energyRt.bridge_storage_gaps = TRUE)
  on.exit(options(energyRt.bridge_storage_gaps = .bg_prev), add = TRUE)
  sc <- solve(mdl, name = ".LCS_RUN", solver = ctx$solver, transient = TRUE,
              path = .levcost_scratch_path(".LCS_RUN"), verbose = FALSE)
  if (!isTRUE(sc@status$optimal))
    stop("levcost(): the storage mini-model did not solve to optimality.",
         call. = FALSE)
  sc
}

#' Pull the solved mini-model apart into the same shape the analytic path returns
#'
#' Flows are per-timeslice, costs are already annual: the cost equations carry
#' the timeslice weight, the flow variables do not. So annual delivered energy is
#' `sum(vStorageOut) * cycles`, and multiplying the costs by anything would
#' double-count. Flows are read at `timeframe = "highest"` (raw slices): the
#' timeframe roll-up annualizes with the child/top weight ratio, which is the
#' same `cycles` factor — reading "lowest" AND multiplying would double-count.
#' @noRd
.levcost_storage_extract <- function(sc, ctx) {
  years <- ctx$hor_years
  get <- function(v) tryCatch({
    d <- getData(sc, name = v, merge = TRUE, process = FALSE, drop.zeros = FALSE,
                 timeframe = "highest", wyear = "mean")
    if (is.null(d) || nrow(d) == 0) return(NULL)
    as.data.frame(d)
  }, error = function(e) NULL)
  by_year <- function(d) {
    if (is.null(d) || !"year" %in% names(d)) return(setNames(rep(0, length(years)), years))
    a <- tapply(d$value, as.integer(d$year), sum, na.rm = TRUE)
    v <- as.numeric(a[as.character(years)]); v[is.na(v)] <- 0
    setNames(v, years)
  }

  eac   <- by_year(get("vStorageEac"))
  fixom <- by_year(get("vStorageFixom"))
  varom <- by_year(get("vStorageVarom"))
  total <- by_year(get("vTotalCost"))
  # what is left is the charging energy and the auxiliary inputs
  supply <- total - eac - fixom - varom
  annual_out <- by_year(get("vStorageOut")) * ctx$cycles

  list(years = years, total = unname(total), annual_out = unname(annual_out),
       components = list(eac = unname(eac), fixom = unname(fixom),
                         varom = unname(varom), input = unname(supply)),
       caps = list(out = unname(by_year(get("vStorageOutCap"))),
                   stg = unname(by_year(get("vStorageStgCap"))),
                   inp = unname(by_year(get("vStorageInpCap")))),
       charged = unname(by_year(get("vStorageInp")) * ctx$cycles),
       scen = sc)
}

# =============================================================================
# Shared plumbing -- used by `levcost_storage_()` and `levcost_trade_()` alike
# =============================================================================

#' Blank the capacity bounds that would distort a unit-demand mini-model
#'
#' The technology path matched these names literally, which silently did nothing
#' for a storage: its columns are `out.cap.up` / `stg.stock` / `inp.ncap.fx`, so
#' `intersect()` came back empty and the bounds leaked into the mini-model. Match
#' on the suffix after an optional `part.` prefix instead.
#' @noRd
.levcost_strip_capacity <- function(object, verbose = TRUE, what = "mini-model") {
  cap <- object@capacity
  if (NROW(cap) == 0) return(object)
  bounds <- c("stock", "cap.lo", "cap.up", "cap.fx",
              "ncap.lo", "ncap.up", "ncap.fx",
              "ret.lo", "ret.up", "ret.fx")
  hit <- names(cap)[vapply(names(cap), function(nm) {
    nm %in% bounds || sub("^[a-z]+[.]", "", nm) %in% bounds
  }, logical(1))]
  if (!length(hit)) return(object)
  for (col in hit) cap[[col]] <- NA_real_
  object@capacity <- cap
  if (verbose) .emit("Capacity constraints stripped for the ", what, ".")
  object
}

#' Auxiliary commodities a storage or a trade takes in (`ainp`) or releases
#' (`aout`)
#' @noRd
.levcost_aux_comms <- function(object, side = "ainp") {
  ae <- object@aeff
  if (NROW(ae) == 0) return(character(0))
  cols <- grep(paste0("2", side, "$"), names(ae), value = TRUE)
  used <- rowSums(!is.na(ae[, cols, drop = FALSE])) > 0
  unique(stats::na.omit(as.character(ae$acomm[used])))
}

#' Auxiliary outputs that earn a credit: those named in `price`, and those
#' that are inputs too
#' @noRd
.levcost_aux_credited <- function(object, price) {
  a <- .levcost_aux_comms(object, "aout")
  a[a %in% c(names(price), .levcost_aux_comms(object))]
}

#' `@aeff` for a mini-model, without the outputs of a commodity that is an input
#' too: they would replace its supply and be credited twice
#' @noRd
.levcost_drop_reused <- function(ctx) {
  ae <- ctx$object@aeff
  k <- as.character(ae$acomm) %in% intersect(ctx$aux_inputs, ctx$aux_outputs)
  if (any(k)) ae[k, grep("2aout$", names(ae))] <- NA_real_
  ae
}

#' Prices of the inputs: a function of commodity and region
#'
#' The yearly price comes from `price`, then from a supply in `repo`: one of
#' the region, else the first of the commodity. NULL when neither has it, which
#' is reported.
#' @noRd
.levcost_aux_pricer <- function(aux_inputs, years, price, repo, what,
                                verbose = FALSE) {
  sups <- Filter(function(x) inherits(x, "supply"), repo %||% list())
  of <- function(cm) Filter(function(s) cm %in% as.character(s@commodity), sups)
  if (verbose)
    for (a in aux_inputs)
      if (!a %in% names(price) && !length(of(a)))
        .emit("levcost(): no price of '", a, "', an auxiliary input of ", what,
              "; it counts as free. Give one in `price`.")
  function(cm, region) {
    if (cm %in% names(price)) return(.levcost_price_series(price, cm, years))
    s <- of(cm)
    if (!length(s)) return(NULL)
    here <- vapply(s, function(x) {
      if (length(x@region)) return(region %in% x@region)
      r <- x@supply$region
      !length(r) || anyNA(r) || region %in% r
    }, logical(1))
    if (!any(here)) return(.la_supply_price(s[[1]], years, cm))
    .la_series(s[[which(here)[1]]]@supply, "cost", years, region, default = 0,
               what = paste0("the supply price of '", cm, "'"))
  }
}

#' Supplies of the auxiliary inputs for a mini-model, at their price by region
#' @noRd
.levcost_aux_supplies <- function(ctx, regions) {
  lapply(seq_along(ctx$aux_inputs), function(i) {
    a <- ctx$aux_inputs[i]
    newSupply(name = paste0(".LC_AUX", i), commodity = a, region = regions,
              supply = do.call(rbind, lapply(regions, function(r)
                data.frame(region = r, year = ctx$hor_years,
                           cost = ctx$aux_price(a, r) %||% 0,
                           stringsAsFactors = FALSE))))
  })
}

#' Turn per-year totals and an output series into a `levcost` object
#'
#' One assembler for both classes, and deliberately the same list shape as
#' `levcost_technology_()` returns -- every existing accessor, `autoplot()`
#' method and `report()` template reads that shape and none of them should need
#' to know which class produced it.
#' @noRd
.levcost_assemble <- function(res, name, comm, region, discount, base_year,
                              units = NULL, scen = NULL) {
  years <- as.integer(res$years)
  lc <- ifelse(is.finite(res$annual_out) & res$annual_out != 0,
               res$total / res$annual_out, NA_real_)

  levcost_tbl <- data.frame(
    tech = name, group = NA_character_, comm = comm, region = region,
    year = years, levcost = lc, stringsAsFactors = FALSE)

  te  <- years - as.integer(base_year)
  dsc <- (1 + discount)^te
  pv  <- function(x) {
    ok <- is.finite(x) & is.finite(dsc) & dsc > 0
    if (any(ok)) sum(x[ok] / dsc[ok]) else NA_real_
  }
  npv_den <- pv(res$annual_out)
  levcost_npv <- if (is.finite(npv_den) && npv_den > 0) pv(res$total) / npv_den
                 else NA_real_

  cmp <- res$components
  cost_breakdown <- do.call(rbind, lapply(names(cmp), function(nm)
    data.frame(tech = name, group = NA_character_, comm = comm, region = region,
               year = years, component = nm,
               value = ifelse(is.finite(res$annual_out) & res$annual_out != 0,
                              cmp[[nm]] / res$annual_out, NA_real_),
               stringsAsFactors = FALSE)))
  rownames(cost_breakdown) <- NULL

  cost_breakdown_npv <- if (is.finite(npv_den) && npv_den > 0)
    do.call(rbind, lapply(names(cmp), function(nm)
      data.frame(tech = name, group = NA_character_, comm = comm,
                 component = nm, value = pv(cmp[[nm]]) / npv_den,
                 stringsAsFactors = FALSE))) else NULL
  if (!is.null(cost_breakdown_npv)) rownames(cost_breakdown_npv) <- NULL

  cost_yearly <- data.frame(tech = name, group = NA_character_, region = region,
                            year = years, total = res$total,
                            stringsAsFactors = FALSE)
  for (nm in names(cmp)) cost_yearly[[nm]] <- cmp[[nm]]
  cost_yearly$activity <- res$annual_out

  result <- list(
    levcost            = levcost_tbl,
    levcost_npv        = setNames(levcost_npv, name),
    cost_breakdown     = cost_breakdown,
    cost_breakdown_npv = cost_breakdown_npv,
    levcost_per_act    = NULL,
    cost_yearly        = cost_yearly,
    frontier           = NULL,
    levcost_by_comm    = NULL,
    levcost_by_act     = NULL,
    levcost_by_act_cbd = NULL,
    input_frontier     = NULL,
    discount           = discount,
    base_year          = as.integer(base_year),
    units              = units,
    scenario           = scen
  )
  class(result) <- c("levcost", "list")
  result
}

# =============================================================================
# Driver
# =============================================================================

#' Levelized cost of storage
#'
#' Called through [levcost()] on a `storage` object. See
#' `vignette("levcost")` for the metric; the header of its section in `R/levcost.R` for
#' the algebra.
#'
#' @param object A `storage` object.
#' @param comm Commodity to price the output in. Defaults to the discharged
#'   commodity.
#' @param cycles Full charge/discharge cycles per year. A store's levelized cost
#'   is inversely proportional to how hard it is worked, and no slot carries
#'   that, so it is an argument. `365` is one cycle a day.
#' @param price Price of the charging commodity, per unit: one number, or one per
#'   year of the horizon. Named values price the auxiliary inputs too (`@aeff`,
#'   `*2ainp`), which add to the component `input`; an auxiliary output
#'   (`*2aout`) named here earns its price, the component `export` (negative).
#' @param repo Commodity, supply, tax and subsidy objects. A supply gives the
#'   price of an input that is not in `price`; without either it is `0`.
#' @param discount,base_year,horizon,region,solver,method,levies,tax,subsidy,verbose
#'   As in [levcost()] for a technology.
#' @param ... Ignored, for signature compatibility with the technology method.
#' @return A `levcost` object -- the same shape the technology method returns.
#' @keywords internal
levcost_storage_ <- function(
    object,
    comm       = NULL,
    cycles     = 365,
    price      = NULL,
    repo       = NULL,
    discount   = 0.05,
    base_year  = NULL,
    horizon    = NULL,
    region     = NULL,
    solver     = solver_options$glpk,
    method     = c("auto", "analytic", "solve"),
    levies     = TRUE,
    tax        = NULL,
    subsidy    = NULL,
    verbose    = isVerbose(),
    ...
) {
  method <- match.arg(method)
  if (!inherits(object, "storage"))
    stop("`object` must be an energyRt 'storage' object.", call. = FALSE)
  object <- .upgrade_storage_inp2stg(object)
  if (!is.numeric(cycles) || length(cycles) != 1 || !is.finite(cycles) ||
      cycles <= 0)
    stop("`cycles` must be one positive number (cycles per year).", call. = FALSE)

  name <- if (nzchar(object@name)) object@name else "STORAGE"
  out_comm <- as.character(object@output$comm)[1]
  if (is.na(out_comm) || !nzchar(out_comm))
    stop("storage '", name, "' declares no output commodity.", call. = FALSE)
  inp_comm <- if (NROW(object@input) > 0 && !is.na(object@input$comm[1]))
    as.character(object@input$comm)[1] else out_comm
  if (!is.null(comm) && !out_comm %in% comm)
    stop("storage '", name, "' delivers ", out_comm, ", not ",
         paste(comm, collapse = " or "), ".", call. = FALSE)
  comm <- out_comm

  # ── region ────────────────────────────────────────────────────────────────
  if (is.null(region)) {
    cand <- .levcost_tech_regions(object)
    region <- if (length(cand)) cand[1] else "REGION"
    if (length(cand) > 1 && verbose)
      .emit("Multiple regions in storage; using first: '", region, "'.")
  } else region <- region[1]
  if (length(.levcost_tech_regions(object)) > 1)
    object <- .levcost_subset_tech_region(object, region)

  # ── horizon ───────────────────────────────────────────────────────────────
  if (is.null(horizon))
    horizon <- .levcost_auto_horizon(object, base_year = base_year,
                                     verbose = verbose)
  hor_years <- as.integer(horizon@period)
  if (is.null(base_year)) base_year <- min(hor_years)

  # ── vintage / cluster variants ────────────────────────────────────────────
  # One cell per (vintage, cluster), each priced by a fresh call. The technology
  # path instead rides every cell in ONE model pinned to artificial regions --
  # worth it there because a technology mini-model is expensive, pointless here
  # because a storage mini-model is two timeslices.
  #
  # The horizon is resolved from the BASE object ABOVE and passed down, so it
  # spans every vintage window. Letting each cell auto-size its own would price
  # the vintages on different horizons and different discounting base years,
  # which is exactly the comparison a variant fan-out exists to make.
  price <- .levcost_price_list(price, inp_comm, name)
  lev <- if (isTRUE(levies)) .levcost_repo_levies(repo) else list()
  uc <- .levcost_repo_costs(repo)
  if (verbose) .levcost_say_costs(uc)
  costs_of <- function(o, prov) .levcost_user_costs(
    uc, o@name, prov, region, unique(c(inp_comm, out_comm)), hor_years, "storage")
  repo_comms <- .levcost_comm_objects(repo)
  .levcost_emis_known(tax, list(object), repo_comms, name)
  paid <- .levcost_subsidy_shortcut(subsidy, .levcost_made_comms(object), name)
  repo <- .levcost_repo_rest(repo)
  vfan <- .tech_variants(object)
  if (!is.null(vfan)) {
    if (verbose)
      .emit("levcost(): '", name, "' has ", length(vfan$objects),
              " vintage/cluster cells; pricing each.")
    cells <- lapply(lapply(vfan$objects, .levcost_devintage, region = region),
                    .levcost_unwindow)
    names(cells) <- vapply(cells, function(o) o@name, character(1))
    per <- lapply(cells, function(o)
      levcost_storage_(o, comm = comm, cycles = cycles, price = price,
                       repo = c(repo, .levcost_levies_named(lev, o, vfan$prov,
                                                            "storage"),
                                costs_of(o, vfan$prov)),
                       tax = tax, subsidy = subsidy,
                       discount = discount, base_year = base_year,
                       horizon = horizon, region = region, solver = solver,
                       method = method, verbose = FALSE))
    return(.levcost_variants_object(per, vfan$prov, name))
  }

  object <- .levcost_strip_capacity(object, verbose = verbose,
                                    what = "LCOS mini-model")

  aux_inputs <- .levcost_aux_comms(object)
  aux_price <- .levcost_aux_pricer(aux_inputs, hor_years, price, repo,
                                   what = paste("storage", name),
                                   verbose = verbose)
  aux_outputs <- .levcost_aux_credited(object, price)
  # the charging commodity is priced in the same way
  price <- aux_price(inp_comm, region) %||% rep(0, length(hor_years))

  # Both engines price ONE cycle and scale it by `cycles`, so a seasonal store
  # -- `cycle = "ANNUAL"`, cycling across the whole year rather than within its
  # parent timeframe -- is being asked a different question from the one it was
  # built to answer. `cycles` is then the user's declaration of how often it
  # actually cycles, which is the only sizing a single-process metric can have.
  if (.cycle_is_year(.storage_cycle(object)) && verbose)
    .emit("levcost(): '", name, "' cycles over the year; LCOS prices one ",
            "cycle scaled by cycles = ", cycles, ", not the annual cycle.")

  ctx <- list(object = object, hor_years = hor_years, region = region,
              discount = discount, cycles = cycles, price = price,
              aux_inputs = aux_inputs, aux_price = aux_price,
              aux_outputs = aux_outputs,
              horizon = horizon, solver = solver)

  # ── engines ───────────────────────────────────────────────────────────────
  run_solve <- function() {
    sc <- .levcost_storage_solve(ctx)
    .levcost_storage_extract(sc, ctx)
  }
  res <- switch(
    method,
    analytic = .levcost_storage_analytic(ctx),
    solve    = run_solve(),
    auto     = tryCatch(.levcost_storage_analytic(ctx),
                        levcost_analytic_unsupported = function(e) {
                          if (verbose)
                            .emit("levcost(): ", conditionMessage(e),
                                    " -- falling back to the solver.")
                          run_solve()
                        }))

  res <- .lcs_add_aux(ctx, res)

  # taxes and subsidies on what the store draws, delivers and is made of
  lev <- .levcost_levies(c(lev, paid), list(object), NULL, region,
                         unique(c(inp_comm, out_comm)), list(),
                         class = "storage")$levies
  if (length(lev)) {
    built <- .levcost_built(hor_years, object, region)
    flow <- function(cm, v) data.frame(comm = cm, year = hor_years, value = v)
    supplied <- inp_comm %in% .levcost_supplied_comms(repo)
    f <- list(inp = flow(inp_comm, res$charged), out = flow(out_comm, res$annual_out),
              buy = if (supplied) flow(inp_comm, res$charged))
    for (p in names(res$caps)) {
      f[[paste0(p, ".cap")]]  <- res$caps[[p]]
      f[[paste0(p, ".ncap")]] <- res$caps[[p]] * built
    }
    res <- .levcost_add_costs(res, .levcost_levy_cost(lev, f, hor_years))
  }
  for (k in names(.levcost_check_emis(tax)))
    res <- .levcost_add_costs(res, stats::setNames(list(.levcost_aux_emission(
      ctx, tax[k], repo_comms, function(ctx, side) .lcs_aux_cost(
        ctx, .lcs_aux_flows(ctx, res), side))), k))
  uc <- costs_of(object, NULL)
  if (length(uc)) {
    flows <- list(vStorageInp = list(comm = inp_comm, value = res$charged),
                  vStorageOut = list(comm = out_comm, value = res$annual_out))
    built <- .levcost_built(hor_years, object, region)
    for (p in names(res$caps)) {
      v <- paste0("vStorage", toupper(substr(p, 1, 1)), substr(p, 2, 3))
      flows[[paste0(v, "Cap")]]    <- list(comm = NA, value = res$caps[[p]])
      flows[[paste0(v, "NewCap")]] <- list(comm = NA, value = res$caps[[p]] * built)
    }
    res <- .levcost_add_costs(res, list(user = .levcost_flow_costs(
      uc, flows, hor_years, paste0("storage '", name, "'"), verbose)))
  }

  # The unit of what is discharged: the output row's own, else the activity
  # unit the store declares in `@units`. `costs` and `activity` repeat the
  # fields a technology result carries, which is what the axis labels read.
  slot_unit <- function(col) {
    u <- tryCatch(object@units[[col]], error = function(e) NULL)
    if (length(u) && !is.na(u[1]) && nzchar(as.character(u[1])))
      as.character(u[1]) else NA_character_
  }
  out_unit <- {
    u <- object@output$unit
    if (length(u) && !is.na(u[1])) as.character(u[1]) else slot_unit("activity")
  }
  units <- data.frame(comm = comm, unit = out_unit,
                      costs = slot_unit("currency"), activity = out_unit,
                      stringsAsFactors = FALSE)

  .levcost_assemble(res, name = name, comm = comm, region = region,
                    discount = discount, base_year = base_year,
                    units = units, scen = res$scen)
}

#### Trade ####

# =============================================================================
# levcost() for `trade` -- levelized cost of transmission (LCOT)
# =============================================================================
# A corridor moves a commodity between two regions and loses `teff` on the way.
# Its levelized cost is per unit ARRIVING, so it is comparable with a
# technology's LCOE and with LCOS.
#
# Two things about `trade` shape the arithmetic, and both are easy to get wrong:
#
# 1. Capacity is corridor-wide, costs are region-indexed. `vTradeNewCap` has no
#    region index while `eqTradeEac` / `eqTradeFixom` do
#    (`eqTradeEac` / `eqTradeFixom` in glpk/energyRt.mod), so BOTH endpoints pay
#    their own rate on the WHOLE capacity -- "a corridor whose two endpoints
#    each pay 100 therefore costs 200" (the `invcost` entry under `trade:` in
#    data-raw/classes-docs.yml). The numerator sums over
#    endpoints; picking one would halve the answer.
#
# 2. `@varom$varom` is a real cost and IS priced, on what is SENT. It becomes
#    `pTradeIrVarom`, which `eqExportIrCost` charges at `src`; `pTradeIrEff` is
#    applied only on arrival (`eqImportTot`), so the charge is on `sent`, not on
#    `delivered`. `@varom$markup` is NOT priced: it is a transfer the importer
#    pays and the exporter receives, so it cancels between `eqImportIrCost` and
#    `eqExportIrCost` and leaves the objective unchanged. (The dead parameter
#    `pTradeVarom`, declared in the old templates and read by no equation, was
#    never this slot -- see the `varom` entry in data-raw/classes-docs.yml.)
#
# On a unit-capacity basis:
#
#   sent      = cap2act * utilisation      (utilisation is `@trade$af.up`)
#   delivered = sent * teff
#   input     = price * sent + sum(aux price * aux input)
#   export    = sum(aux price * aux output)
#   LCOT      = (sum_endpoints(eac + fixom) + varom * sent + input - export)
#               / delivered
#
# `input` and `export` are there only when something in them has a price:
# without one the result is the cost of transport alone.
#
# Note `cap2act` on a trade is a SCALAR defaulting to 1, not the 8760 that a
# storage part carries -- with the default, capacity and annual activity are
# the same number and `utilisation` is the whole of the denominator.
# =============================================================================

#' The two regions a corridor's costs are charged in
#' @noRd
.lct_endpoints <- function(object) {
  r <- object@routes
  if (NROW(r) == 0) return(character(0))
  unique(c(as.character(r$src), as.character(r$dst)))
}

#' One direction of the corridor: the route being priced
#' @noRd
.lct_route <- function(object, route = NULL) {
  r <- object@routes
  if (NROW(r) == 0)
    stop("trade ", object@name, " declares no routes.", call. = FALSE)
  if (is.null(route))
    return(list(src = as.character(r$src)[1], dst = as.character(r$dst)[1]))
  if (length(route) != 2)
    stop("`route` must be c(src, dst).", call. = FALSE)
  hit <- as.character(r$src) == route[1] & as.character(r$dst) == route[2]
  if (!any(hit))
    stop("route ", route[1], " -> ", route[2],
         " is not among the trade's routes.", call. = FALSE)
  list(src = route[1], dst = route[2])
}

#' A src/dst-indexed series for one direction (`teff`, `af.up`)
#' @noRd
.lct_dir_series <- function(df, val, years, src, dst, default) {
  if (NROW(df) == 0 || !val %in% names(df)) return(rep(default, length(years)))
  d <- df[!is.na(df[[val]]), , drop = FALSE]
  if (NROW(d) == 0) return(rep(default, length(years)))
  if (all(c("src", "dst") %in% names(d))) {
    keep <- (is.na(d$src) | as.character(d$src) == src) &
            (is.na(d$dst) | as.character(d$dst) == dst)
    d <- d[keep, , drop = FALSE]
  }
  if (NROW(d) == 0) return(rep(default, length(years)))
  v <- unique(as.numeric(d[[val]]))
  if (length(v) > 1)
    .la_unsupported(val, " varies within the priced direction; ",
                    "levcost needs one value")
  rep(v, length(years))
}

#' The parts of the cost, `input` only when it is not zero
#' @noRd
.lct_result <- function(years, eac, fixom, varom, input, annual_out, ...) {
  cmp <- list(eac = eac, fixom = fixom, varom = varom)
  if (any(input != 0)) cmp$input <- input
  list(years = years, total = Reduce(`+`, cmp), annual_out = annual_out,
       components = cmp, ...)
}

#' Rows of a route-keyed table that belong to one route, or to every route
#' @noRd
.lct_on_route <- function(df, src, dst) {
  if (NROW(df) == 0 || !all(c("src", "dst") %in% names(df))) return(df)
  df[(is.na(df$src) | as.character(df$src) == src) &
       (is.na(df$dst) | as.character(df$dst) == dst), , drop = FALSE]
}

#' A region-keyed cost table with its region-free rows repeated for the ends
#' that are not on the priced route, which the model does not fill in itself
#' @noRd
.lct_fill_ends <- function(df, ends) {
  free <- df[is.na(df$region), , drop = FALSE]
  if (NROW(free) == 0) return(df)
  for (r in setdiff(ends, as.character(df$region))) {
    free$region <- r
    df <- rbind(df, free)
  }
  df
}

#' Yearly value of the auxiliary inputs (`ainp`) or outputs (`aout`) of one unit
#' of capacity
#'
#' The flow links are per unit SENT, at either end. `ncap2*` counts when the
#' capacity is built and `pho2*` when it reaches the end of its life, in the
#' region of the row. Nothing retires early here.
#' @noRd
.lct_aux_cost <- function(ctx, sent, built, ended, side = c("ainp", "aout")) {
  side  <- match.arg(side)
  years <- ctx$hor_years
  cost  <- rep(0, length(years))
  ae <- ctx$object@aeff
  comms <- if (side == "ainp") ctx$aux_inputs else ctx$aux_outputs
  if (!length(comms)) return(cost)
  col  <- function(k) paste0(k, "2", side)
  cols <- col(c("csrc", "cdst", "ncap", "pho"))
  for (a in comms) {
    d <- ae[!is.na(ae$acomm) & as.character(ae$acomm) == a, , drop = FALSE]
    set <- rowSums(!is.na(d[, intersect(cols, names(d)), drop = FALSE])) > 0
    if ("timeslice" %in% names(d) && any(!is.na(d$timeslice[set])))
      .la_unsupported("timeslice-keyed @aeff of '", a, "'")
    add <- function(q, r) {
      if (any(q != 0)) cost <<- cost + q * (ctx$aux_price(a, r) %||% 0)
    }
    add(sent * .lct_dir_series(d, col("csrc"), years, ctx$src, ctx$dst, 0),
        ctx$src)
    add(sent * .lct_dir_series(d, col("cdst"), years, ctx$src, ctx$dst, 0),
        ctx$dst)
    for (r in ctx$endpoints) {
      add(built * .la_series(d, col("ncap"), years, r, 0), r)
      add(ended * .la_series(d, col("pho"), years, r, 0), r)
    }
  }
  cost
}

#' What both engines leave out: the end of a life that ends with the horizon,
#' and the credit for the auxiliary outputs
#' @noRd
.lct_add_aux <- function(ctx, res) {
  end <- .levcost_end_after(ctx, ctx$endpoints[1])
  .levcost_add_costs(res, list(
    input  = .lct_aux_cost(ctx, 0, 0 * end, end),
    export = -.lct_aux_flows(ctx, "aout")))
}

#' Yearly value of all auxiliary inputs or outputs, the end of life included
#' @noRd
.lct_aux_flows <- function(ctx, side) {
  built <- .levcost_built(ctx$hor_years, ctx$object, ctx$endpoints[1])
  end   <- .levcost_end_after(ctx, ctx$endpoints[1])
  .lct_aux_cost(ctx, ctx$cap2act * ctx$utilisation, built,
                replace(built, 1L, 0) + end, side)
}

#' Closed-form levelized cost of a corridor
#' @noRd
.levcost_trade_analytic <- function(ctx) {
  object <- ctx$object
  years  <- ctx$hor_years
  ny     <- length(years)
  ends   <- ctx$endpoints

  life  <- .la_lifespan(object, ends[1])
  olife <- if (is.na(life$olife)) Inf else life$olife

  eac <- rep(0, ny); fixom <- rep(0, ny)
  for (rg in ends) {
    rate <- .la_series(object@invcost, "wacc", years, rg, default = NA_real_,
                       what = "wacc")
    if (all(is.na(rate))) rate <- rep(ctx$discount, ny)
    pb <- .la_series(object@invcost, "payback", years, rg, default = NA_real_,
                     what = "payback")
    span <- if (all(!is.na(pb)) && all(pb > 0)) pb[1] else olife
    inv <- .la_series(object@invcost, "invcost", years, rg, default = 0,
                      what = "invcost")
    ue  <- .la_series(object@invcost, "eac", years, rg, default = NA_real_,
                      what = "eac")
    # a unit keeps the annuity of the year it was built
    eac   <- eac + .levcost_at_build(
      ifelse(!is.na(ue), ue, inv * .crf(rate, rep(span, ny))),
      years, object, ends[1])
    fixom <- fixom + .la_series(object@fixom, "fixom", years, rg, default = 0,
                                what = "fixom")
  }

  # `@varom` is charged on what is SENT, not on what arrives: `eqExportIrCost`
  # multiplies `pTradeIrVarom` by `vTradeIr`, and `pTradeIrEff` is applied later,
  # on arrival (`eqImportTot`). `@markup` is deliberately not here -- it is a
  # transfer the importer pays and the exporter receives, so it nets to zero
  # over the corridor and is not part of a levelized COST.
  if (NROW(object@varom) > 0 && "timeslice" %in% names(object@varom) &&
      any(!is.na(object@varom$timeslice)))
    .la_unsupported("timeslice-keyed @varom: the closed form prices one rate ",
                    "per year")
  sent  <- ctx$cap2act * ctx$utilisation
  varom <- .lct_dir_series(object@varom, "varom", years, ctx$src, ctx$dst,
                           default = 0) * sent

  delivered <- rep(ctx$cap2act * ctx$utilisation * ctx$teff, ny)
  built <- .levcost_built(years, object, ends[1])

  .lct_result(years, eac, fixom, varom,
              input = ctx$price * sent +
                .lct_aux_cost(ctx, sent, built, replace(built, 1L, 0)),
              annual_out = delivered)
}

#' Build and solve the corridor mini-model
#'
#' A supply in the sending region, the demand in the receiving one, and the
#' corridor as the only link between them. Every end of the trade is a region of
#' the model, as each pays for the capacity. Auxiliary inputs are supplied at
#' their price at every end.
#'
#' The demand is what ONE unit of capacity delivers in a year, not one unit, so
#' the model builds `vTradeCap == 1` and its reported `vTradeEac` / `vTradeFixom`
#' ARE the per-capacity rates. A unit demand would size the corridor at
#' `1 / (cap2act * utilisation * teff)` -- for a `cap2act` of 8760 that is 2e-4,
#' which GLPK writes with about three significant digits, and dividing the costs
#' by it turned a 1e-6 write error into a 1e-3 error in the answer.
#' @noRd
.levcost_trade_solve <- function(ctx) {
  object <- ctx$object
  years  <- ctx$hor_years
  src <- ctx$src; dst <- ctx$dst
  cm  <- ctx$comm_moved

  # pin the priced direction and its utilisation, so the solver is answering
  # the same question the closed form is
  tr <- object@trade
  if (NROW(tr) > 0) {
    keep <- (is.na(tr$src) | as.character(tr$src) == src) &
            (is.na(tr$dst) | as.character(tr$dst) == dst)
    tr <- tr[keep, , drop = FALSE]
  }
  if (NROW(tr) == 0)
    tr <- object@trade[NA_integer_, , drop = FALSE]
  tr <- tr[1, , drop = FALSE]
  tr$src <- src; tr$dst <- dst
  tr$af.up <- ctx$utilisation
  tr$teff  <- ctx$teff
  for (cc in c("ava.up", "ava.lo", "ava.fx", "af.lo", "af.fx",
               "afs.up", "afs.lo", "afs.fx"))
    if (cc %in% names(tr)) tr[[cc]] <- NA_real_
  object@trade  <- tr
  object@routes <- data.frame(src = src, dst = dst, stringsAsFactors = FALSE)
  object@varom  <- .lct_on_route(object@varom, src, dst)
  object@aeff   <- .lct_on_route(.levcost_drop_reused(ctx), src, dst)
  off_route <- setdiff(ctx$endpoints, c(src, dst))
  object@invcost <- .lct_fill_ends(object@invcost, off_route)
  object@fixom   <- .lct_fill_ends(object@fixom, off_route)
  # the utilisation is given, so no weather series rates the route
  object@weather <- object@weather[0, , drop = FALSE]

  # the supply must exist in the SENDING region only: pinned by the @region
  # slot, not just by the row's region column. Left unpinned it broadcasts to
  # every model region, the demand is met locally, and the corridor -- the
  # thing being priced -- is never built at all (objective 0).
  sup <- newSupply(
    name = ".LCT_SUP", commodity = cm, region = src,
    supply = data.frame(region = src, year = years, ava.up = 1e6,
                        cost = ctx$price, stringsAsFactors = FALSE))
  unit_del <- ctx$cap2act * ctx$utilisation * ctx$teff
  dem <- newDemand(
    name = ".LCT_DEM", commodity = cm, region = dst,
    demand = data.frame(region = dst, year = years, demand = unit_del,
                        stringsAsFactors = FALSE))
  comms <- unique(c(cm, as.character(object@aux$acomm)))
  comms <- lapply(comms[!is.na(comms)], newCommodity, timeframe = "ANNUAL")
  aux_sup <- .levcost_aux_supplies(ctx, ctx$endpoints)
  repo <- do.call(newRepository, c(list(name = ".LCT_REPO"), comms, aux_sup,
                                   list(sup, dem, object)))
  mdl <- newModel(name = ".LCT", region = ctx$endpoints,
                  discount = ctx$discount,
                  horizon = ctx$horizon, data = repo)
  sc <- solve(mdl, name = ".LCT_RUN", solver = ctx$solver, transient = TRUE,
              path = .levcost_scratch_path(".LCT_RUN"), verbose = FALSE)
  if (!isTRUE(sc@status$optimal))
    stop("levcost(): the trade mini-model did not solve to optimality.",
         call. = FALSE)
  sc
}

#' Read the corridor mini-model back on the analytic engine's unit basis
#'
#' The mini-model sized itself to deliver one unit; the closed form works per
#' unit of CAPACITY. Dividing the solved costs by `vTradeCap` puts the two on
#' the same basis, so the comparison is of rates and not of sizes.
#' @noRd
.levcost_trade_extract <- function(sc, ctx) {
  years <- ctx$hor_years
  get <- function(v) tryCatch({
    d <- getData(sc, name = v, merge = TRUE, process = FALSE, drop.zeros = FALSE,
                 timeframe = "lowest", wyear = "mean")
    if (is.null(d) || nrow(d) == 0) return(NULL)
    as.data.frame(d)
  }, error = function(e) NULL)
  by_year <- function(d) {
    if (is.null(d) || !"year" %in% names(d))
      return(setNames(rep(0, length(years)), years))
    a <- tapply(d$value, as.integer(d$year), sum, na.rm = TRUE)
    v <- as.numeric(a[as.character(years)]); v[is.na(v)] <- 0
    setNames(v, years)
  }
  # the mini-model was sized so that vTradeCap == 1; costs are already rates
  cap <- by_year(get("vTradeCap"))
  if (any(abs(cap - 1) > 1e-3))
    warning("levcost(): the corridor mini-model built ",
            paste(signif(unname(cap), 4), collapse = ", "),
            " units of capacity where 1 was expected; the LCOT is scaled by ",
            "it, but something else is binding.", call. = FALSE)
  norm <- ifelse(cap > 0, 1 / cap, NA_real_)
  eac   <- unname(by_year(get("vTradeEac"))   * norm)
  fixom <- unname(by_year(get("vTradeFixom")) * norm)
  # `vExportIrCost` carries `(pTradeIrVarom - pTradeIrMarkup)` at `src` and
  # `vImportIrCost` carries `pTradeIrMarkup` at `dst`, so their SUM is
  # `pTradeIrVarom` alone: the markup cancels and only the real resource cost
  # survives -- the same quantity the closed form charges on `sent`. Reading
  # only the capacity costs used to drop this term, so a corridor with a
  # `@varom` priced below what the mini-model actually paid.
  varom <- unname((by_year(get("vExportIrCost")) +
                   by_year(get("vImportIrCost"))) * norm)
  input <- unname(by_year(get("vSupCost")) * norm)

  .lct_result(years, eac, fixom, varom, input,
              annual_out = rep(ctx$cap2act * ctx$utilisation * ctx$teff,
                               length(years)), scen = sc)
}

# =============================================================================
# Driver
# =============================================================================

#' Levelized cost of transmission
#'
#' Called through [levcost()] on a `trade` object. The metric is cost per unit
#' ARRIVING in the receiving region, summed over both endpoints' capital and
#' fixed charges -- see the header of its section in `R/levcost.R` for why both
#' endpoints pay.
#'
#' `@varom$varom` is priced, on the quantity SENT -- it becomes `pTradeIrVarom`,
#' which `eqExportIrCost` charges at `src`. `@varom$markup` is not priced: it is
#' a transfer the importer pays and the exporter receives, so it cancels
#' system-wide and leaves the objective unchanged.
#'
#' @param object A `trade` object.
#' @param comm Label for the priced commodity. Defaults to `@commodity`.
#' @param route The direction to price, as `c(src, dst)`. Defaults to the first
#'   row of `@routes`. Capacity is shared by both directions, so the full
#'   corridor capex is charged to the direction being priced.
#' @param utilisation Fraction of the corridor's capacity actually used, over
#'   the year. Defaults to `@trade$af.up` for the priced direction, then `1`.
#' @param price Price of the commodity in the sending region, per unit sent: one
#'   number, or one per year of the horizon. It is counted in the component
#'   `input`; without it, and without a supply in `repo`, the cost is that of the
#'   transmission alone. Named values price the auxiliary inputs too (`@aeff`,
#'   `*2ainp`); an auxiliary output (`*2aout`) named here earns its price, the
#'   component `export` (negative).
#' @param repo Commodity, supply, tax and subsidy objects. A supply gives the
#'   price of an input that is not in `price`.
#' @param discount,base_year,horizon,solver,method,levies,tax,subsidy,verbose As in
#'   [levcost()] for a technology.
#' @param ... Ignored, for signature compatibility with the technology method.
#' @return A `levcost` object -- the same shape the technology method returns.
#' @keywords internal
levcost_trade_ <- function(
    object,
    comm        = NULL,
    route       = NULL,
    utilisation = NULL,
    price       = NULL,
    repo        = NULL,
    discount    = 0.05,
    base_year   = NULL,
    horizon     = NULL,
    solver      = solver_options$glpk,
    method      = c("auto", "analytic", "solve"),
    levies      = TRUE,
    tax         = NULL,
    subsidy     = NULL,
    verbose     = isVerbose(),
    ...
) {
  method <- match.arg(method)
  if (!inherits(object, "trade"))
    stop("`object` must be an energyRt 'trade' object.", call. = FALSE)
  .check_trade_cap_region(object)

  name <- if (nzchar(object@name)) object@name else "TRADE"
  cm   <- as.character(object@commodity)[1]
  if (is.na(cm) || !nzchar(cm))
    stop("trade ", name, " declares no commodity.", call. = FALSE)
  if (!is.null(comm) && !cm %in% comm)
    stop("trade '", name, "' moves ", cm, ", not ", paste(comm, collapse = " or "),
         ".", call. = FALSE)
  comm <- cm

  # `@varom$varom` is priced (see the header of the section). `@varom$markup` is a
  # transfer, so it is outside a levelized cost by construction rather than by
  # omission -- say so once instead of warning about a cost that IS charged.
  vo <- object@varom
  if (verbose && NROW(vo) > 0 && "markup" %in% names(vo) &&
      any(!is.na(vo$markup)))
    .emit("levcost(): trade ", name, " sets @varom$markup; a markup is a ",
            "transfer between the two regions and cancels system-wide, so it ",
            "is not part of the levelized cost. @varom$varom is priced.")

  rt   <- .lct_route(object, route)
  ends <- .lct_endpoints(object)

  if (is.null(horizon))
    horizon <- .levcost_auto_horizon(object, base_year = base_year,
                                     verbose = verbose)
  hor_years <- as.integer(horizon@period)
  if (is.null(base_year)) base_year <- min(hor_years)

  # ── vintage / cluster variants ────────────────────────────────────────────
  # A trade cluster is a LOSS TRANCHE (see R/variants.R:35), so a fan-out here
  # prices each tranche separately -- which is the whole point of declaring
  # them. `.levcost_devintage()` blanks only `vintage`/`cluster`, never the
  # `src`/`dst` of `@routes`. The route is passed on explicitly because a cell
  # must be priced in the same direction as its parent, and the horizon is
  # resolved from the BASE object above so every cell is discounted on the same
  # span and base year -- otherwise the fan-out compares vintages priced on
  # different horizons, which is not a comparison at all.
  lev <- if (isTRUE(levies)) .levcost_repo_levies(repo) else list()
  if (verbose) for (x in .levcost_repo_costs(repo))
    .say("levcost(): the user cost '", x@name, "' on ", x@variable,
         " is not counted for trade '", name, "'.")
  repo_comms <- .levcost_comm_objects(repo)
  .levcost_emis_known(tax, list(object), repo_comms, name)
  paid <- .levcost_subsidy_shortcut(subsidy, .levcost_made_comms(object), name)
  repo <- .levcost_repo_rest(repo)
  price <- .levcost_price_list(price, cm, name)
  vfan <- .tech_variants(object)
  if (!is.null(vfan)) {
    if (verbose)
      .emit("levcost(): '", name, "' has ", length(vfan$objects),
              " vintage/cluster cells; pricing each.")
    cells <- lapply(lapply(vfan$objects, .levcost_devintage, region = ends[1]),
                    .levcost_unwindow)
    names(cells) <- vapply(cells, function(o) o@name, character(1))
    per <- lapply(cells, function(o)
      levcost_trade_(o, comm = comm, route = c(rt$src, rt$dst),
                     utilisation = utilisation, price = price,
                     repo = c(repo, .levcost_levies_named(lev, o, vfan$prov,
                                                          "trade")),
                     tax = tax, subsidy = subsidy,
                     discount = discount, base_year = base_year, horizon = horizon,
                     solver = solver, method = method, verbose = FALSE))
    return(.levcost_variants_object(per, vfan$prov, name))
  }

  object <- .levcost_strip_capacity(object, verbose = verbose,
                                    what = "LCOT mini-model")


  teff <- .lct_dir_series(object@trade, "teff", hor_years, rt$src, rt$dst,
                          default = 1)[1]
  if (!is.finite(teff) || teff <= 0 || teff > 1)
    stop("`teff` for ", rt$src, " -> ", rt$dst, " must be in (0, 1].",
         call. = FALSE)

  if (is.null(utilisation))
    utilisation <- .lct_dir_series(object@trade, "af.up", hor_years,
                                   rt$src, rt$dst, default = 1)[1]
  if (!is.finite(utilisation) || utilisation <= 0 || utilisation > 1)
    stop("`utilisation` must be in (0, 1].", call. = FALSE)

  cap2act <- if (length(object@cap2act) && is.finite(object@cap2act[1]))
    object@cap2act[1] else 1

  aux_inputs <- .levcost_aux_comms(object)
  aux_price <- .levcost_aux_pricer(aux_inputs, hor_years, price, repo,
                                   what = paste("trade", name),
                                   verbose = verbose)
  aux_outputs <- .levcost_aux_credited(object, price)
  # the commodity moved is priced in the same way, where it is sent
  price <- aux_price(cm, rt$src) %||% rep(0, length(hor_years))

  ctx <- list(object = object, hor_years = hor_years, discount = discount,
              endpoints = ends, src = rt$src, dst = rt$dst, comm_moved = cm,
              teff = teff, utilisation = utilisation, cap2act = cap2act,
              price = price, aux_inputs = aux_inputs, aux_price = aux_price,
              aux_outputs = aux_outputs,
              horizon = horizon, solver = solver)

  run_solve <- function() .levcost_trade_extract(.levcost_trade_solve(ctx), ctx)
  res <- switch(
    method,
    analytic = .levcost_trade_analytic(ctx),
    solve    = run_solve(),
    auto     = tryCatch(.levcost_trade_analytic(ctx),
                        levcost_analytic_unsupported = function(e) {
                          if (verbose)
                            .emit("levcost(): ", conditionMessage(e),
                                    " -- falling back to the solver.")
                          run_solve()
                        }))

  res <- .lct_add_aux(ctx, res)

  # taxes and subsidies by end of the corridor: the capacity pays in both, the
  # flow as consumption where it leaves and as production where it arrives
  lev <- c(lev, paid)
  if (length(lev)) {
    built <- .levcost_built(hor_years, object, ends[1])
    flow <- function(v) data.frame(comm = cm, year = hor_years, value = v)
    for (r in ends)
      res <- .levcost_add_costs(res, .levcost_levy_cost(
        .levcost_levies(lev, list(object), NULL, r, cm, list(),
                        class = "trade")$levies,
        list(targeted = FALSE,
             inp = if (r == rt$src) flow(cap2act * utilisation),
             out = if (r == rt$dst) flow(cap2act * utilisation * teff),
             cap = rep(1, length(hor_years)), ncap = built), hor_years))
  }

  for (k in names(.levcost_check_emis(tax)))
    res <- .levcost_add_costs(res, stats::setNames(list(.levcost_aux_emission(
      ctx, tax[k], repo_comms, function(ctx, side) .lct_aux_flows(ctx, side))), k))

  # The denominator's unit: the commodity's in `repo`, else the activity unit
  # the trade declares in `@units`, and NA when neither says. Without it a PJ-priced
  # fuel corridor sat in one table beside GWh-priced ones with nothing to tell
  # them apart.
  # `repo` arrives as a plain LIST of the container's commodity and supply
  # objects, the way the storage engine reads it, not as a repository.
  tr_unit <- NA_character_
  if (!is.null(repo)) {
    cs <- if (is.list(repo) && !isS4(repo)) repo else
      tryCatch(getObjects(repo, "commodity"), error = function(e) list())
    for (co in cs) {
      if (!inherits(co, "commodity")) next
      if (!identical(as.character(co@name)[1], cm)) next
      u <- tryCatch(as.character(co@units$comm)[1], error = function(e) NA_character_)
      if (length(u) == 1L && !is.na(u) && nzchar(u)) tr_unit <- u
      break
    }
  }
  own_unit <- function(col) {
    u <- tryCatch(object@units[[col]], error = function(e) NULL)
    if (length(u) && !is.na(u[1]) && nzchar(as.character(u[1])))
      as.character(u[1]) else NA_character_
  }
  if (is.na(tr_unit)) tr_unit <- own_unit("activity")
  .levcost_assemble(res, name = name, comm = comm,
                    region = paste(rt$src, rt$dst, sep = "->"),
                    discount = discount, base_year = base_year,
                    units = data.frame(comm = comm, unit = tr_unit,
                                       costs = own_unit("currency"),
                                       activity = tr_unit,
                                       stringsAsFactors = FALSE),
                    scen = res$scen)
}

#### Several products ####

# levcost() of several products together: one cost per unit of their sum, counted
# in the unit of the first one.

# The unit a commodity object declares, NA if none.
#' @noRd
.levcost_unit_of <- function(obj) {
  u <- if (is.null(obj)) NA_character_ else
    tryCatch(as.character(getUnit(obj)), error = function(e) NA_character_)
  if (length(u) != 1L || is.na(u) || !nzchar(u)) NA_character_ else u
}

# The commodity objects of a list or a container, by name.
#' @noRd
.levcost_comm_objects <- function(x) {
  objs <- if (is.null(x)) list() else if (is.list(x) && !isS4(x)) x else
    tryCatch(getObjects(x, "commodity"), error = function(e) list())
  objs <- Filter(function(o) inherits(o, "commodity"), objs)
  stats::setNames(objs, vapply(objs, function(o) as.character(o@name), character(1)))
}

# The products `comms` of a technology as one: their units, from the commodities
# in `repo_comms`, else from its output table, and `f`, what one unit of each is
# in the unit of the first.
#' @noRd
.levcost_set <- function(comms, object, repo_comms = list()) {
  unit <- vapply(comms, function(cm) {
    u <- .levcost_unit_of(repo_comms[[cm]])
    if (!is.na(u) || !"unit" %in% names(object@output)) return(u)
    u <- as.character(object@output$unit[match(cm, object@output$comm)])
    if (is.na(u) || !nzchar(u)) NA_character_ else u
  }, character(1))
  list(comms = comms, unit = unit, f = .syscost_set_factor(comms, unit))
}

# The point of the share band closest to the mix `t`: k * t cut at the bounds,
# with the k that makes the shares add up to one. Commodities with t = 0 stay at
# their lower bound unless the others cannot fill the output.
#' @noRd
.levcost_share_fit <- function(t, lo, up) {
  at <- function(k) pmin(pmax(k * t, lo), up)
  pos <- t > 0
  k <- sort(unique(c(0, lo[pos] / t[pos], up[pos] / t[pos])))
  s <- vapply(k, function(z) sum(at(z)), numeric(1))
  if (s[1] >= 1) return(at(0))
  i <- which(s >= 1 - 1e-12)[1]
  if (is.na(i)) {
    x <- at(max(k))
    room <- up - x
    return(if (sum(room) > 0) x + room * (1 - sum(x)) / sum(room) else x)
  }
  at(k[i - 1] + (1 - s[i - 1]) / (s[i] - s[i - 1]) * (k[i] - k[i - 1]))
}

# The mix at which the products of the group are made, as shares of its output:
# `mix` (shares of the set, in its unit), equal shares by default, moved into the
# band `lo`, `up` of the group. A given mix outside the band is refused.
#' @noRd
.levcost_set_mix <- function(set, mix, lo, up, tech_name) {
  lo[is.na(lo)] <- 0
  up[is.na(up)] <- 1
  up <- pmin(up, 1)
  if (any(lo > up + 1e-9) || sum(lo) > 1 + 1e-9 || sum(up) < 1 - 1e-9) {
    stop("levcost(): the output shares of '", tech_name, "' cannot add up to one.",
         call. = FALSE)
  }
  want <- stats::setNames(rep(1, length(set$comms)), set$comms)
  if (!is.null(mix)) want <- .levcost_check_mix(mix, set$comms)
  raw <- want / set$f[set$comms]
  raw <- raw / sum(raw)
  t <- stats::setNames(rep(0, length(lo)), names(lo))
  t[set$comms] <- raw
  x <- .levcost_share_fit(t, lo, up)
  if (!is.null(mix)) {
    got <- x[set$comms] / sum(x[set$comms])
    if (max(abs(got - raw)) > 1e-6) {
      stop("levcost(): '", tech_name, "' cannot make the `mix`; as shares of its ",
           "output, ", paste0(set$comms, " would be ", signif(raw, 3), " (",
                              signif(lo[set$comms], 3), " to ",
                              signif(up[set$comms], 3), ")", collapse = ", "),
           ".", call. = FALSE)
    }
  }
  x
}

#' @noRd
.levcost_check_mix <- function(mix, comms) {
  v <- unlist(mix)
  if (!is.numeric(v) || is.null(names(v)) || anyDuplicated(names(v)) ||
      !setequal(names(v), comms) || any(!is.finite(v)) || any(v < 0) || sum(v) <= 0) {
    stop("levcost(): `mix` gives a share for each of ",
         paste(comms, collapse = ", "), ", e.g. c(",
         paste0(comms, " = ", round(1 / length(comms), 2), collapse = ", "), ").",
         call. = FALSE)
  }
  v[comms] / sum(v)
}

# A result per unit of the set: every cost of the year over the sum of the
# products, from the yearly table. `$mix` is the discounted share of each.
#' @noRd
.levcost_as_set <- function(res, set) {
  y <- res$cost_yearly
  if (is.null(set) || is.null(y)) return(res)
  num <- function(v) {
    if (is.null(v)) return(rep(0, nrow(y)))
    v[is.na(v)] <- 0
    v
  }
  out <- vapply(set$comms, function(cm)
    num(y[[paste0("out_", cm)]]) * set$f[[cm]], numeric(nrow(y)))
  out <- matrix(out, nrow = nrow(y), dimnames = list(NULL, set$comms))
  amount <- rowSums(out)
  pv <- 1 / (1 + res$discount)^(y$year - res$base_year)
  den <- sum(amount * pv)
  per_year <- function(v) ifelse(amount > 0, v / amount, NA_real_)
  per_npv <- function(v) if (den > 0) sum(v * pv) / den else NA_real_
  id <- data.frame(tech = y$tech, group = y$group,
                   comm = paste(set$comms, collapse = "+"), region = y$region,
                   year = y$year, stringsAsFactors = FALSE)
  res$levcost <- data.frame(id, levcost = per_year(num(y$total)),
                            stringsAsFactors = FALSE)
  res$levcost_npv[] <- per_npv(num(y$total))
  cmp <- .levcost_comp_seq(intersect(names(y), c(
    .levcost_comp_order, as.character(res$cost_breakdown$component))))
  res$cost_breakdown <- do.call(rbind, lapply(cmp, function(k)
    data.frame(id, component = k, value = per_year(num(y[[k]])),
               stringsAsFactors = FALSE)))
  res$cost_breakdown_npv <- do.call(rbind, lapply(cmp, function(k)
    data.frame(id[1, c("tech", "group", "comm")], component = k,
               value = per_npv(num(y[[k]])), stringsAsFactors = FALSE)))
  rownames(res$cost_breakdown_npv) <- NULL
  y$output <- amount
  res$cost_yearly <- y
  res$mix <- if (den > 0) colSums(out * pv) / den
  unit <- if (is.na(set$unit[[1]])) "" else set$unit[[1]]
  res$units$activity <- unit
  res$units$output <- stats::setNames(ifelse(is.na(set$unit), "", set$unit),
                                      set$comms)
  res
}

# `fun` applied to each result of a list, a variant bundle rebuilt around them.
#' @noRd
.levcost_map <- function(lc, fun, ...) {
  at <- attributes(lc)
  out <- lapply(lc, fun, ...)
  attributes(out) <- at
  if (inherits(lc, "levcost_variants") && !is.null(at$variants))
    out <- .levcost_variants_object(
      out, data.frame(name = at$variants$variant, vintage = at$variants$vintage,
                      cluster = at$variants$cluster), at$base_tech)
  if (!is.null(at$method)) attr(out, "method") <- at$method
  out
}

# A result counted in another unit of output, `k` of which make its own.
#' @noRd
.levcost_count_in <- function(lc, k, unit) {
  if (inherits(lc, "levcost_list"))
    return(.levcost_map(lc, .levcost_count_in, k, unit))
  if (!inherits(lc, "levcost") || isTRUE(all.equal(k, 1))) return(lc)
  lc$levcost$levcost <- lc$levcost$levcost / k
  lc$levcost_npv <- lc$levcost_npv / k
  for (d in c("cost_breakdown", "cost_breakdown_npv"))
    if (!is.null(lc[[d]])) lc[[d]]$value <- lc[[d]]$value / k
  lc$units$activity <- unit
  if (is.data.frame(lc$units)) lc$units$unit <- unit else
    if (length(lc$units$output)) lc$units$output[] <- unit
  lc
}

# The main products of a process.
#' @noRd
.levcost_products <- function(object) {
  v <- if (inherits(object, "trade")) object@commodity else object@output$comm
  v <- unique(as.character(v))
  v[!is.na(v) & nzchar(v)]
}

#### Policy costs ####

# User costs (newCosts()) and emission prices in levcost().

# ---- emission prices -----------------------------------------------------

.LEVCOST_EMIS <- "EMISCOST_"

# The taxes that charge the prices `emis_costs` on the balance of an emission.
# A commodity in `consumed` is one the priced process takes in from a supply of
# the mini-model, which adds to the balance what the process takes out of it:
# the uptake is credited by a subsidy on its consumption, at the same price.
#' @noRd
.levcost_emis_taxes <- function(emis_costs, consumed = character()) {
  v <- .levcost_check_emis(emis_costs)
  c(lapply(names(v), function(cm)
      newTax(paste0(.LEVCOST_EMIS, cm), comm = cm, tax = data.frame(bal = v[[cm]]))),
    lapply(intersect(names(v), consumed), function(cm)
      newSubsidy(paste0(.LEVCOST_EMIS, cm, "_UPTAKE"), comm = cm,
                 subsidy = data.frame(inp = v[[cm]]))))
}

#' @noRd
.levcost_check_emis <- function(emis_costs, arg = "tax", eg = "CO2 = 50") {
  if (!length(emis_costs)) return(numeric())
  v <- unlist(emis_costs)
  if (!is.numeric(v) || is.null(names(v)) || any(!nzchar(names(v))) ||
      anyDuplicated(names(v)) || any(!is.finite(v))) {
    stop("levcost(): `", arg, "` gives a rate per commodity, e.g. c(", eg, ").",
         call. = FALSE)
  }
  v
}

.LEVCOST_SUBS <- "SUBSRATE_"

# Commodities a process makes: its outputs and auxiliary commodities, or what a
# trade moves.
#' @noRd
.levcost_made_comms <- function(object) {
  x <- c(if (.hasSlot(object, "output")) as.character(object@output$comm),
         if (.hasSlot(object, "aux")) as.character(object@aux$acomm),
         if (inherits(object, "trade")) as.character(object@commodity))
  unique(x[!is.na(x) & nzchar(x)])
}

# The subsidies that pay the rates `subsidy` on the production of a commodity.
# `made` are the commodities the process `name` makes: a rate on another one
# would pay nothing and is refused.
#' @noRd
.levcost_subsidy_shortcut <- function(subsidy, made, name) {
  v <- .levcost_check_emis(subsidy, "subsidy", "ELC = 20")
  miss <- setdiff(names(v), made)
  if (length(miss)) {
    stop("levcost(): ", paste(miss, collapse = ", "), " in `subsidy` is not made by '",
         name, "'. The rate is paid on production; give a subsidy object in ",
         "`repo` for another base.", call. = FALSE)
  }
  lapply(names(v), function(cm)
    newSubsidy(paste0(.LEVCOST_SUBS, cm), comm = cm,
               subsidy = data.frame(out = v[[cm]])))
}

.levcost_is_emis <- function(x) startsWith(x, .LEVCOST_EMIS)

# A price that would count as zero only because the data is not there is
# refused: a name that nothing in `comms` or on the process has, and a burnt
# fuel without its commodity object.
#' @noRd
.levcost_emis_known <- function(emis_costs, techs, comms, name) {
  v <- .levcost_check_emis(emis_costs)
  if (!length(v)) return(invisible())
  burnt <- unique(unlist(lapply(techs, function(t) {
    if (!inherits(t, "technology") || !"combustion" %in% names(t@input)) return(NULL)
    as.character(t@input$comm[!is.na(t@input$combustion) & t@input$combustion != 0])
  })))
  bare <- setdiff(burnt, names(comms))
  if (length(bare)) {
    stop("levcost(): '", name, "' burns ", paste(bare, collapse = ", "),
         ", whose emission factors are not known. Give the commodity with its ",
         "`emis` table in `repo`.", call. = FALSE)
  }
  own <- unlist(lapply(techs, function(t) c(
    if (.hasSlot(t, "input")) as.character(t@input$comm),
    if (.hasSlot(t, "output")) as.character(t@output$comm),
    if (.hasSlot(t, "aux")) as.character(t@aux$acomm))))
  known <- c(names(comms), own,
             unlist(lapply(comms, function(o) as.character(o@emis$comm))))
  miss <- setdiff(names(v), known)
  if (length(miss)) {
    stop("levcost(): ", paste(miss, collapse = ", "), " in `tax` is not a ",
         "commodity of '", name, "' nor an emission of one in `repo`.", call. = FALSE)
  }
  invisible()
}

# The price of each emission with that of the aggregates it belongs to.
#' @noRd
.levcost_emis_prices <- function(emis_costs, comms) {
  v <- .levcost_check_emis(emis_costs)
  res <- list()
  add <- function(cm, p, seen) {
    res[[cm]] <<- (res[[cm]] %||% 0) + p
    a <- if (is.null(comms[[cm]])) NULL else comms[[cm]]@agg
    for (i in seq_len(NROW(a))) {
      k <- as.character(a$comm[i])
      if (!k %in% seen && !is.na(a$agg[i])) add(k, p * a$agg[i], c(seen, k))
    }
  }
  for (cm in names(v)) add(cm, v[[cm]], cm)
  unlist(res)
}

# Yearly cost of the emissions of a storage or a trade, its auxiliary flows:
# what it releases less what it takes in. `value(ctx, side)` values one side.
#' @noRd
.levcost_aux_emission <- function(ctx, emis_costs, comms, value) {
  p <- .levcost_emis_prices(emis_costs, comms)
  ctx$aux_price <- function(cm, region) rep(p[[cm]], length(ctx$hor_years))
  ctx$aux_outputs <- intersect(.levcost_aux_comms(ctx$object, "aout"), names(p))
  ctx$aux_inputs <- intersect(.levcost_aux_comms(ctx$object, "ainp"), names(p))
  value(ctx, "aout") - value(ctx, "ainp")
}

# ---- user costs ----------------------------------------------------------

.LEVCOST_PROC_DIM <- c(technology = "tech", storage = "stg", trade = "trade")

#' @noRd
.levcost_repo_costs <- function(repo) {
  objs <- if (inherits(repo, "repository")) repo@data else
    if (is.list(repo)) repo else list()
  Filter(function(o) inherits(o, "costs"), objs)
}

# Reports the user costs on a variable without a process, which are of no
# process in particular.
#' @noRd
.levcost_say_costs <- function(costs) {
  for (x in costs) {
    if (any(.process_dims %in% .variable_set[[x@variable]])) next
    .say("levcost(): the user cost '", x@name, "' is on ", x@variable,
         ", which names no process; it is left out.")
  }
}

# The user costs that reach the processes `procs`, reduced to them, to one region
# and to the commodities `comms`: the regions of a mini-model are stand-ins, so
# the kept rows carry none, and its years are not those of the rates, which are
# interpolated here. A row naming a base stands for its variants in `prov`.
#' @noRd
.levcost_user_costs <- function(costs, procs, prov, region, comms, years,
                                class = "technology") {
  key <- .LEVCOST_PROC_DIM[[class]]
  one <- function(x) {
    if (!key %in% .variable_set[[x@variable]]) return(NULL)
    rows <- function(d, na_all) {
      if (key %in% names(d)) {
        v <- as.character(d[[key]])
        d <- do.call(rbind, lapply(procs, function(p) {
          base <- if (is.null(prov)) character() else
            as.character(prov$base[match(p, prov$name)])
          e <- d[v %in% c(p, base) | (na_all & is.na(v)), , drop = FALSE]
          if (nrow(e)) e[[key]] <- p
          e
        }))
      }
      if ("region" %in% names(d)) {
        d <- d[as.character(d$region) %in% region | (na_all & is.na(d$region)), ,
               drop = FALSE]
        d$region <- NULL
      }
      if ("comm" %in% names(d))
        d <- d[as.character(d$comm) %in% comms | (na_all & is.na(d$comm)), ,
               drop = FALSE]
      d
    }
    if (nrow(x@subset)) {
      d <- rows(as.data.frame(x@subset), TRUE)
      if ("year" %in% names(d))
        d <- d[is.na(d$year) | d$year %in% years, , drop = FALSE]
      if (!nrow(d)) return(NULL)
      d <- unique(d[, !vapply(d, function(v) all(is.na(v)), logical(1)), drop = FALSE])
      x@subset <- if (ncol(d)) d else data.frame()
    }
    if (nrow(x@mult)) {
      d <- rows(as.data.frame(x@mult), FALSE)
      if (!nrow(d)) return(NULL)
      if ("year" %in% names(d)) {
        by <- setdiff(names(d), c("year", "value"))
        g <- if (length(by)) interaction(d[by], drop = TRUE) else
          factor(rep(1, nrow(d)))
        d <- do.call(rbind, lapply(split(d, g), function(e) {
          r <- data.frame(year = years, value = .la_series(
            e, "value", years, region, what = paste0("the user cost '", x@name, "'")))
          for (b in by) r[[b]] <- e[[b]][1]
          r[c(by, "year", "value")]
        }))
        rownames(d) <- NULL
      }
      if (ncol(d) > 1) x@mult <- d else {
        x@mult <- data.frame()
        x@defVal <- d$value[1]
      }
    }
    x
  }
  Filter(Negate(is.null), lapply(costs, one))
}

# The user costs of the processes `procs` alone, for a model that holds only
# them.
#' @noRd
.levcost_costs_of <- function(costs, procs, class = "technology") {
  key <- .LEVCOST_PROC_DIM[[class]]
  Filter(Negate(is.null), lapply(costs, function(x) {
    for (s in c("subset", "mult")) {
      d <- methods::slot(x, s)
      if (!key %in% names(d)) next
      d <- d[d[[key]] %in% procs, , drop = FALSE]
      if (!nrow(d)) return(NULL)
      methods::slot(x, s) <- d
    }
    x
  }))
}

# Yearly user cost of a storage: the rate times the flow or the capacity it is
# on. `flows` holds, by variable, the commodity (NA for a capacity) and the
# yearly values. A cost on another variable is reported.
#' @noRd
.levcost_flow_costs <- function(costs, flows, years, what, verbose = TRUE) {
  total <- rep(0, length(years))
  for (x in costs) {
    f <- flows[[x@variable]]
    by_slice <- "timeslice" %in% c(names(x@subset), names(x@mult))
    if (is.null(f) || by_slice) {
      if (verbose)
        .say("levcost(): the user cost '", x@name, "' on ", x@variable,
             if (by_slice) " by timeslice", " is not counted for ", what, ".")
      next
    }
    pick <- function(d) {
      if ("comm" %in% names(d) && !is.na(f$comm))
        d <- d[is.na(d$comm) | d$comm == f$comm, , drop = FALSE]
      d
    }
    s <- pick(x@subset)
    on <- if (!nrow(x@subset)) rep(TRUE, length(years)) else
      if (!nrow(s)) rep(FALSE, length(years)) else
        if (!"year" %in% names(s) || anyNA(s$year)) rep(TRUE, length(years)) else
          years %in% s$year
    rate <- if (nrow(x@mult))
      .la_series(pick(x@mult), "value", years, NA_character_, default = 0) else
        rep(x@defVal, length(years))
    total <- total + on * rate * f$value
  }
  total
}

#### System ####

# The cost of a solved system, in total or per unit of the commodities it
# delivers. Reached from `levcost(<scenario>)` when no process is named.

# Variables of role `cost` that are no term of the total cost: the totals
# themselves, the breakdown of the user costs (`vTotalUserCosts` is the term),
# and the overnight investment, which the total carries as an annuity.
.COST_NOT_A_TERM <- c("vObjective", "vTotalCost", "vUserCosts",
                      "vTechInv", "vStorageInv", "vTradeInv")

# The solved variables that add up to `vTotalCost`.
#' @noRd
.system_cost_vars <- function(scen) {
  vs <- tryCatch(scen@modOut@variables, error = function(e) list())
  if (!length(vs)) return(character())
  is_cost <- vapply(vs, function(v) identical(
    tryCatch(v@role, error = function(e) NA_character_), "cost"), logical(1))
  setdiff(names(vs)[is_cost], .COST_NOT_A_TERM)
}

# The component of each term. A term not listed is a component of its own name.
.SYSTEM_COST_COMPONENTS <- c(
  vTechEac = "eac", vStorageEac = "eac", vTradeEac = "eac",
  vTechFixom = "fixom", vStorageFixom = "fixom", vTradeFixom = "fixom",
  vTechVarom = "varom", vStorageVarom = "varom",
  vTechRetCost = "retirement", vStorageRetCost = "retirement",
  vTradeRetCost = "retirement", vStorageShortCost = "shortfall",
  vSupCost = "input", vImportRowCost = "import", vExportRowCost = "export",
  vImportIrCost = "trade", vExportIrCost = "trade",
  vTaxCost = "tax", vSubsCost = "subsidy", vTotalUserCosts = "user",
  vDummyImportCost = "unserved", vDummyExportCost = "unserved")

.syscost_schema <- function() data.frame(
  region = character(), year = integer(), component = character(),
  process = character(), comm = character(), value = numeric(),
  stringsAsFactors = FALSE)

# One row per term, region, year and process. `comm` is filled where the cost is
# of a commodity and not of a process.
#' @noRd
.syscost_terms <- function(scen, vars = .system_cost_vars(scen)) {
  out <- lapply(vars, function(v) {
    d <- tryCatch(as.data.frame(getData(scen, v, merge = TRUE, process = TRUE)),
                  error = function(e) NULL)
    if (is.null(d) || !nrow(d)) return(NULL)
    pick <- function(k) if (k %in% names(d)) as.character(d[[k]]) else
      rep(NA_character_, nrow(d))
    cp <- unname(.SYSTEM_COST_COMPONENTS[v])
    data.frame(region = pick("region"), year = as.integer(as.character(d$year)),
               component = if (is.na(cp)) v else cp,
               process = pick("process"), comm = pick("comm"),
               value = as.numeric(d$value), stringsAsFactors = FALSE)
  })
  out <- do.call(rbind, c(list(.syscost_schema()), out))
  out[out$value != 0, , drop = FALSE]
}

# Sum of `value` over the columns not in `by`.
#' @noRd
.syscost_sum <- function(d, by) {
  d |>
    dplyr::group_by(dplyr::across(dplyr::all_of(by))) |>
    dplyr::summarise(value = sum(value), .groups = "drop") |>
    as.data.frame()
}

# ---- taxes, subsidies and user costs by process ---------------------------

# The balance of a commodity by process at its own timeslices, signed. Fuel
# emissions are of the technologies that burn; an aggregate is of the processes
# that make its members.
#' @noRd
.syscost_flows <- function(scen, comm, seen = character()) {
  d <- tryCatch(commodity_balance(scen, comm, detail = "process"),
                error = function(e) NULL)
  cols <- c("name", "process", "region", "year", "timeslice", "role", "value")
  if (is.null(d) || !nrow(d)) return(NULL)
  slices <- unique(as.character(d$timeslice))
  split_of <- function(total, rows) {
    d <<- rbind(d[d$name != total, cols, drop = FALSE], rows[, cols, drop = FALSE])
  }
  d <- d[, cols, drop = FALSE]
  if (any(d$name == "vEmsFuelTot")) {
    e <- .balance_get(scen, "vTechEmsFuel", comm, list(wyear = "mean"), "highest")
    if (!is.null(e) && nrow(e)) {
      e <- .balance_to_slices(scen, e, slices)
      e$process <- as.character(e$tech)
      e$role <- "source"
      split_of("vEmsFuelTot", e)
    }
  }
  if (any(d$name == "vAggOutTot")) {
    ag <- as.data.frame(.vs_par(scen, "pAggregateFactor"))
    ag <- ag[as.character(ag$comm) == comm & ag$value != 0 &
               !as.character(ag$commp) %in% c(seen, comm), , drop = FALSE]
    rows <- lapply(seq_len(nrow(ag)), function(i) {
      m <- .syscost_flows(scen, as.character(ag$commp[i]), c(seen, comm))
      m <- if (!is.null(m)) m[m$role == "source", , drop = FALSE]
      if (is.null(m) || !nrow(m)) return(NULL)
      m$comm <- comm
      m <- .balance_to_slices(scen, m, slices)
      m$value <- m$value * ag$value[i]
      m
    })
    rows <- do.call(rbind, lapply(rows, function(r) r[, cols, drop = FALSE]))
    if (!is.null(rows)) split_of("vAggOutTot", rows)
  }
  d$year <- as.integer(as.character(d$year))
  rownames(d) <- NULL
  d
}

# Capacities and activity a levy on a process is charged on.
.SYSCOST_LEVY_BASES <- list(
  Act = c("vTechAct"), Inp = c("vTechInp", "vStorageInp"),
  Out = c("vTechOut", "vStorageOut"),
  Cap = c("vTechCap", "vTradeCap", "vStorageStgCap"),
  Ncap = c("vTechNewCap", "vTradeNewCap", "vStorageStgNewCap"),
  InpCap = "vStorageInpCap", InpNcap = "vStorageInpNewCap",
  OutCap = "vStorageOutCap", OutNcap = "vStorageOutNewCap")

# `vTaxCost` (`side = "Tax"`) or `vSubsCost` (`"Sub"`) by process: each rate of
# the cost equation on the flow or capacity it is charged on. What the rates do
# not reproduce stays without a process. A cost charged on a commodity is the
# component of that commodity; the rest keeps the component of `total`.
#' @noRd
.syscost_levies <- function(scen, total, side = c("Tax", "Sub")) {
  side <- match.arg(side)
  if (!nrow(total)) return(total)
  sgn <- if (side == "Tax") 1 else -1
  rate <- function(p) {
    r <- .vs_par(scen, p)
    if (is.null(r) || !nrow(r)) return(NULL)
    r <- as.data.frame(r)
    r <- r[!is.na(r$value) & r$value != 0, , drop = FALSE]
    if (!nrow(r)) return(NULL)
    names(r)[names(r) == "value"] <- "rate"
    r$year <- as.integer(as.character(r$year))
    # a column that names nothing, as the timeslice of a yearly rate, holds for
    # every value of it
    r[!vapply(r, function(x) all(is.na(x)), logical(1))]
  }
  wgt <- as.data.frame(.vs_par(scen, "pTimesliceWeight"))
  names(wgt)[names(wgt) == "value"] <- "wgt"
  wgt$year <- as.integer(as.character(wgt$year))
  charge <- function(r, d, comm = NA_character_) {
    if (is.null(d) || !nrow(d)) return(NULL)
    m <- merge(r, d, by = intersect(setdiff(names(r), "rate"), names(d)))
    if (!nrow(m)) return(NULL)
    if ("timeslice" %in% names(m)) {
      m <- merge(m, wgt, by = intersect(c("year", "timeslice"), names(wgt)))
      m$value <- m$value * m$wgt
    }
    data.frame(region = as.character(m$region), year = m$year,
               process = as.character(m$process),
               comm = ifelse(is.na(m$process), comm, NA_character_),
               levied = rep(comm, nrow(m)),
               value = sgn * m$rate * m$value, stringsAsFactors = FALSE)
  }
  out <- list()
  # on a commodity: its production, its consumption or its balance
  by_comm <- Filter(Negate(is.null), lapply(
    stats::setNames(nm = c("Out", "Inp", "Bal")),
    function(k) rate(paste0("p", side, "Cost", k))))
  for (cm in unique(unlist(lapply(by_comm, function(r) as.character(r$comm))))) {
    f <- .syscost_flows(scen, cm)
    if (is.null(f)) next
    for (k in names(by_comm)) {
      r <- by_comm[[k]]
      r <- r[as.character(r$comm) == cm, setdiff(names(r), "comm"), drop = FALSE]
      d <- switch(k, Out = f[f$role == "source", , drop = FALSE],
                  Inp = transform(f[f$role == "sink", , drop = FALSE],
                                  value = -value), Bal = f)
      if (nrow(r)) out[[length(out) + 1L]] <- charge(r, d, cm)
    }
  }
  # on a process: its activity, its main flows, its capacities
  for (k in names(.SYSCOST_LEVY_BASES)) {
    r <- rate(paste0("p", side, "Proc", k))
    if (is.null(r)) next
    for (v in .SYSCOST_LEVY_BASES[[k]]) {
      d <- tryCatch(as.data.frame(getData(scen, v, merge = TRUE, process = TRUE,
                                          wyear = "mean")),
                    error = function(e) NULL)
      if (is.null(d) || !nrow(d)) next
      d <- d[intersect(names(d), c("process", "comm", "region", "year",
                                   "timeslice", "value"))]
      d$year <- as.integer(as.character(d$year))
      out[[length(out) + 1L]] <- charge(r, d)
    }
  }
  .syscost_reconcile(do.call(rbind, out), total, by = "levied")
}

# Rows by process beside the solver's `total`, whose remainder by region and
# year is a row without a process. `by` is a column of `rows` that names the
# component of a row, where it is not that of `total`.
#' @noRd
.syscost_reconcile <- function(rows, total, by = NULL) {
  cp <- total$component[1]
  key <- c("region", "year")
  tot <- .syscost_sum(total, key)
  if (is.null(rows) || !nrow(rows)) return(total)
  rows <- .syscost_sum(rows, c(key, "process", "comm", by))
  got <- .syscost_sum(rows, key)
  m <- merge(tot, got, by = key, all = TRUE, suffixes = c("", ".got"))
  m$value[is.na(m$value)] <- 0
  m$value.got[is.na(m$value.got)] <- 0
  gap <- m$value - m$value.got
  left <- abs(gap) > 1e-6 * pmax(1, abs(m$value))
  if (any(left)) {
    more <- data.frame(region = m$region[left], year = m$year[left],
                       process = NA_character_, comm = NA_character_,
                       value = gap[left], stringsAsFactors = FALSE)
    if (!is.null(by)) more[[by]] <- NA_character_
    rows <- rbind(rows, more[names(rows)])
  }
  rows$component <- cp
  if (!is.null(by)) {
    k <- as.character(rows[[by]])
    rows$component <- ifelse(is.na(k), cp, k)
  }
  rows <- rows[rows$value != 0, names(.syscost_schema()), drop = FALSE]
  rownames(rows) <- NULL
  rows
}

# `vTotalUserCosts` by process, from the variable each cost is defined on.
#' @noRd
.syscost_user <- function(scen, total) {
  if (!nrow(total)) return(total)
  d <- tryCatch(.user_cost_rows(scen), error = function(e) NULL)
  if (is.null(d) || !nrow(d)) return(total)
  .syscost_reconcile(d[c("region", "year", "process", "comm", "value")], total)
}

# ---- units ----------------------------------------------------------------

# Declared units of the commodities `comms`, NA where none.
#' @noRd
.syscost_comm_units <- function(scen, comms) {
  objs <- .levcost_comm_objects(.scen_build_model(scen))
  vapply(comms, function(cm) .levcost_unit_of(objs[[cm]]), character(1))
}

# How much of `to` one unit of each of `from` is; NA where they do not convert.
#' @noRd
.syscost_factor <- function(from, to) {
  vapply(from, function(u) {
    if (is.na(u) || is.na(to)) return(NA_real_)
    if (identical(u, to)) return(1)
    tryCatch(as.numeric(convert(1, u, to)), error = function(e) NA_real_)
  }, numeric(1), USE.NAMES = FALSE)
}

# Factors that bring the members of a set to the unit of the first one.
#' @noRd
.syscost_set_factor <- function(comms, units) {
  if (length(comms) == 1L) return(stats::setNames(1, comms))
  if (all(is.na(units))) {
    .say("levcost(): ", paste(comms, collapse = ", "),
         " declare no units and are added as they are.")
    return(stats::setNames(rep(1, length(comms)), comms))
  }
  if (anyNA(units)) {
    stop("levcost(): ", paste(comms[is.na(units)], collapse = ", "),
         " declares no unit, so it cannot be added to ",
         paste(comms[!is.na(units)], collapse = ", "), ".", call. = FALSE)
  }
  f <- .syscost_factor(units, units[[1]])
  if (anyNA(f)) {
    stop("levcost(): ", comms[1], " [", units[[1]], "] and ",
         paste0(comms[is.na(f)], " [", units[is.na(f)], "]", collapse = ", "),
         " are of different kinds and cannot be added.", call. = FALSE)
  }
  stats::setNames(f, comms)
}

# ---- flows of a year ------------------------------------------------------

# Annual flows by process, regions added (`by_region = FALSE`) or kept: what
# each process takes and makes, and the final use. A flow between regions is
# internal.
#' @noRd
.syscost_balance <- function(scen, comms, by_region = FALSE) {
  out <- lapply(comms, function(cm) {
    d <- tryCatch(suppressWarnings(commodity_balance(
      scen, cm, detail = "process",
      by = if (by_region) c("region", "year") else "year")),
      error = function(e) NULL)
    if (is.null(d) || !nrow(d)) return(NULL)
    d$region <- if (by_region) as.character(d$region) else NA_character_
    d$year <- as.integer(as.character(d$year))
    d[c("name", "process", "comm", "region", "year", "role", "value")]
  })
  d <- do.call(rbind, out)
  if (is.null(d)) return(NULL)
  d[d$value != 0, , drop = FALSE]
}

.SYSCOST_FINAL <- c("vDemInp", "vExportRow")
.SYSCOST_MAIN  <- c("vTechOut", "vStorageOut", "vSupOut", "vImportRow")
.SYSCOST_USE   <- c("vTechInp", "vTechAInp", "vStorageInp", "vStorageAInp",
                    "vTradeIrAInp")

# The commodities a process that made nothing in a year is meant to make.
#' @noRd
.syscost_products <- function(scen) {
  maps <- list(c("mTechOutComm", "tech"), c("mStorageOutComm", "stg"),
               c("mSupComm", "sup"), c("mTradeComm", "trade"),
               c("mImpComm", "imp"))
  d <- do.call(rbind, lapply(maps, function(m) {
    x <- .vs_par(scen, m[1])
    if (is.null(x) || !nrow(x) || !m[2] %in% names(x)) return(NULL)
    x <- as.data.frame(x)
    data.frame(process = as.character(x[[m[2]]]), comm = as.character(x$comm),
               stringsAsFactors = FALSE)
  }))
  if (is.null(d)) data.frame(process = character(), comm = character()) else
    unique(d)
}

# The process whose flows a capacity variant shares, itself otherwise.
#' @noRd
.syscost_carrier <- function(scen, process) {
  pv <- tryCatch(scen@modInp@sets$variant, error = function(e) NULL)
  if (is.null(pv) || !"carrier" %in% names(pv)) return(process)
  k <- as.character(pv$carrier[match(process, pv$name)])
  ifelse(is.na(k), process, k)
}

# ---- the average cost of a set of commodities ----------------------------
#
# The average cost a[g] of the commodities g of one year solves
#
#   a[g] * U[g] = sum over p of s[p, g] * (K[p] + sum over h of a[h] * I[p, h])
#
# U: all uses, I: what a process takes, K: its own cost, s: the share of g in
# its products. The set of commodities priced together is one node.

# U, s and I of one year. `flow`: one year of `.syscost_balance()`; `node`: the
# node of each commodity; `fac`: the factor of each to the unit of its node;
# `ener`: to a common energy unit, NA if none. `delivered` is what leaves a node:
# its uses without what its own makers take.
#' @noRd
.syscost_matrix <- function(flow, node, fac, ener, units, products) {
  nodes <- unique(unname(node))
  n <- length(nodes)
  flow$node <- unname(node[flow$comm])
  flow$qty <- abs(flow$value) * unname(fac[flow$comm])
  sum_by <- function(d) {
    v <- tapply(d$qty, factor(d$node, nodes), sum)
    v[is.na(v)] <- 0
    as.numeric(v)
  }
  use <- flow[flow$name %in% .SYSCOST_USE & flow$role == "sink", , drop = FALSE]
  fin <- sum_by(flow[flow$name %in% .SYSCOST_FINAL, , drop = FALSE])
  U <- sum_by(use) + fin

  # the shares of its products in what a process makes
  main <- flow[flow$name %in% .SYSCOST_MAIN & flow$role == "source" &
                 !is.na(flow$process), , drop = FALSE]
  made <- main[c("process", "comm", "value")]
  idle <- products[!products$process %in% made$process, , drop = FALSE]
  if (nrow(idle)) made <- rbind(made, data.frame(idle, value = 1))
  mixed <- character()
  S <- matrix(0, 0, n)
  if (nrow(made)) {
    made <- stats::aggregate(made["value"], made[c("process", "comm")], sum)
    made$w <- made$value
    many <- made$process %in% made$process[duplicated(made$process)]
    for (p in unique(made$process[many])) {
      i <- which(made$process == p)
      e <- ener[made$comm[i]]
      if (any(!is.na(e))) {
        made$w[i] <- ifelse(is.na(e), 0, made$value[i] * e)
      } else if (length(unique(units[made$comm[i]])) > 1L) mixed <- c(mixed, p)
    }
    S <- tapply(made$w, list(factor(made$process),
                             factor(unname(node[made$comm]), nodes)), sum)
    S[is.na(S)] <- 0
    tot <- rowSums(S)
    S <- S / ifelse(tot > 0, tot, 1)
  }

  # what the makers of g take of h
  M <- matrix(0, n, n)
  use <- use[!is.na(use$process) & use$process %in% rownames(S), , drop = FALSE]
  if (nrow(use)) {
    I <- tapply(use$qty, list(factor(use$process, rownames(S)),
                              factor(use$node, nodes)), sum)
    I[is.na(I)] <- 0
    M <- t(S) %*% I
  }
  own <- U - diag(M)
  own[own <= 1e-9 * pmax(U, 1e-12)] <- 0
  # the commodity of a process that only takes one
  snk <- flow[flow$role == "sink" & !is.na(flow$process), , drop = FALSE]
  list(nodes = nodes, S = S, M = M, U = U, final = fin, delivered = own,
       sink = stats::setNames(snk$node, snk$process), mixed = mixed)
}

# The cost of each row of `cost` (process, comm) embodied in a unit of the
# node `target` (`mult`) and in all final uses (`spread`), per unit of its value.
#' @noRd
.syscost_solve <- function(b, cost, node, carrier, target) {
  n <- length(b$nodes)
  dead <- b$delivered <= 0
  k <- match(target, b$nodes)
  none <- rep(0, nrow(cost))
  A <- diag(b$U, n) - b$M
  A[dead, ] <- 0
  diag(A)[dead] <- 1
  scale <- ifelse(dead, 1, b$U)
  inv <- tryCatch(solve(A / scale), error = function(e) {
    stop("levcost(): the average costs of the commodities do not solve: some ",
         "of them are only made from one another.", call. = FALSE)
  })
  lam <- sweep(inv, 2, scale, "/")
  # where the cost of a process enters: its products; a cost of a commodity,
  # or of a process that only takes one, enters at that commodity
  act <- carrier(cost$process)
  row <- match(act, rownames(b$S))
  W <- matrix(0, nrow(cost), n)
  has <- !is.na(row)
  W[has, ] <- b$S[row[has], , drop = FALSE]
  nd <- unname(node[cost$comm])
  lone <- !has & is.na(nd) & !is.na(act)
  nd[lone] <- unname(b$sink[act[lone]])
  j <- match(nd, b$nodes)
  put <- which(!has & !is.na(j))
  W[cbind(put, j[put])] <- 1
  W[, dead] <- 0
  list(mult = if (dead[k]) none else as.numeric(W %*% lam[k, ]),
       spread = as.numeric(W %*% crossprod(lam, b$final)))
}

# ---- the result -----------------------------------------------------------

# Weight of a year's cost in the objective, by region and year.
#' @noRd
.syscost_weights <- function(scen, discount = NULL, base_year = NULL) {
  dom <- .vs_par(scen, "mvTotalCost")
  if (is.null(dom) || !nrow(dom)) return(NULL)
  dom <- unique(dom[, c("region", "year")])
  w <- .vs_par_at(scen, "pPeriodLen", dom)
  y <- as.integer(as.character(dom$year))
  if (is.null(discount)) {
    w <- w * .vs_par_at(scen, "pDiscountFactor", dom) *
      .vs_par_at(scen, "pObjWeight", dom)
  } else {
    w <- w / (1 + discount)^(y - (base_year %||% min(y)))
  }
  data.frame(region = as.character(dom$region), year = y, w = w,
             stringsAsFactors = FALSE)
}

.syscost_solved <- function(scen) {
  isTRUE(scen@status$interpolated) &&
    identical(tryCatch(scen@modOut@stage, error = function(e) NULL), "solved")
}

# The terms of the total cost by region, year, component and process; taxes,
# subsidies and user costs with the processes that pay them.
#' @noRd
.syscost_table <- function(scen, levies = TRUE) {
  cost <- .syscost_terms(scen)
  if (!isTRUE(levies)) {
    cost <- cost[!cost$component %in% c("tax", "subsidy"), , drop = FALSE]
  }
  is_part <- function(k) cost[cost$component == k, , drop = FALSE]
  rbind(cost[!cost$component %in% c("tax", "subsidy", "user"), , drop = FALSE],
        .syscost_levies(scen, is_part("tax"), "Tax"),
        .syscost_levies(scen, is_part("subsidy"), "Sub"),
        .syscost_user(scen, is_part("user")))
}

#' Costs of a solved scenario
#'
#' The terms of the total cost of a solved scenario, by component: annualised
#' investment (`eac`), fixed and variable O&M, the cost of supply (`input`),
#' imports, exports, trade between regions, early retirement, user costs. A tax
#' or a subsidy on a commodity is a component named after that commodity; one
#' on activity or capacity is `tax` or `subsidy`. The values of a year add up to
#' `vTotalCost`.
#'
#' @param scen a solved `scenario`, a named list of them, or the result of
#'   [compare_scenarios()].
#' @param by the columns kept, any of `"region"`, `"year"`, `"component"`,
#'   `"process"`, `"comm"`; the values are summed over the others. `NULL` keeps
#'   them all.
#' @param levies logical, count taxes and subsidies.
#' @param discount logical, weight every year as the objective does (period
#'   length and discount factor); the values then add up to `vObjective`.
#' @return A data.frame with `scenario`, the columns of `by` and `value`.
#'   `process` is `NA` for a cost that is of no process, `comm` is the commodity
#'   of a supply, an import or an export.
#' @seealso [levcost()] for the cost per unit of a commodity, [getData()].
#' @examples
#' \dontrun{
#' getCosts(scen)
#' getCosts(scen, by = "component", discount = TRUE)
#' getCosts(scen, by = c("year", "process"))
#' getCosts(list(REF = scen, TAX = scen_tax), by = "component")
#' }
#' @export
getCosts <- function(scen, by = c("year", "component"), levies = TRUE,
                     discount = FALSE) {
  cols <- c("region", "year", "component", "process", "comm")
  if (length(bad <- setdiff(by, cols))) {
    stop("getCosts(): `by` takes ", paste(cols, collapse = ", "), "; not ",
         paste(bad, collapse = ", "), ".", call. = FALSE)
  }
  if (inherits(scen, "scenarios_cmp")) scen <- scen$scen
  if (is.list(scen)) {
    if (is.null(names(scen)) || any(!nzchar(names(scen)))) {
      names(scen) <- vapply(scen, function(s) s@name, character(1))
    }
    res <- lapply(scen, getCosts, by = by, levies = levies, discount = discount)
    for (nm in names(res)) res[[nm]]$scenario <- rep(nm, nrow(res[[nm]]))
    res <- do.call(rbind, res)
    rownames(res) <- NULL
    return(res)
  }
  if (!inherits(scen, "scenario")) {
    stop("getCosts(): `scen` is a scenario or a list of scenarios.", call. = FALSE)
  }
  if (!.syscost_solved(scen)) {
    stop("getCosts(): the scenario is not solved.", call. = FALSE)
  }
  d <- .syscost_table(scen, levies)
  if (isTRUE(discount)) {
    w <- .syscost_weights(scen)
    d$value <- d$value * w$w[match(paste(d$region, d$year),
                                   paste(w$region, w$year))]
    d <- d[!is.na(d$value), , drop = FALSE]
  }
  by <- if (is.null(by)) cols else intersect(cols, by)
  d <- as.data.frame(dplyr::summarise(
    dplyr::group_by(d, dplyr::across(dplyr::all_of(by))),
    value = sum(.data$value), .groups = "drop"))
  if ("component" %in% by) {
    d <- d[order(match(d$component, .levcost_comp_seq(d$component))), , drop = FALSE]
    if ("year" %in% by) d <- d[order(d$year), , drop = FALSE]
  }
  rownames(d) <- NULL
  cbind(scenario = rep(scen@name, nrow(d)), d, stringsAsFactors = FALSE)
}

# Stacked bars of cost components over `x`, a column of `d`.
#' @noRd
.syscost_plot <- function(d, x = "year", ylab = "Cost") {
  d <- d[!is.na(d$value) & d$value != 0, , drop = FALSE]
  cps <- .levcost_comp_seq(d$component)
  d$component <- factor(d$component, levels = cps)
  d$x <- factor(d[[x]])
  ggplot2::ggplot(d, ggplot2::aes(.data$x, .data$value, fill = .data$component)) +
    ggplot2::geom_col(position = .levcost_stack()) +
    .system_fill_scale(cps) +
    ggplot2::labs(x = NULL, y = ylab) +
    theme_energyRt()
}

# The axis label of a total cost in the currency of the scenario.
#' @noRd
.syscost_ylab <- function(scen) {
  u <- tryCatch(.syscost_units(scen, NULL)$costs, error = function(e) "")
  if (nzchar(u)) paste0("Cost [", u, "]") else "Cost"
}

#' @noRd
.levcost_system <- function(scen, comm = NULL, scope = c("supply", "system"),
                            by_region = FALSE, discount = NULL, base_year = NULL,
                            levies = TRUE, verbose = TRUE, ...) {
  scope <- match.arg(scope)
  if (!.syscost_solved(scen)) {
    .say("levcost(): the scenario is not solved -- solve it first.")
    return(invisible(NULL))
  }
  if (is.list(comm)) {
    lab <- vapply(comm, paste, character(1), collapse = "+")
    res <- lapply(comm, function(cm) .levcost_system(
      scen, comm = as.character(cm), scope = scope, by_region = by_region,
      discount = discount, base_year = base_year, levies = levies,
      verbose = verbose, ...))
    names(res) <- if (is.null(names(comm))) lab else
      ifelse(nzchar(names(comm)), names(comm), lab)
    class(res) <- c("levcost_list", "list")
    return(res)
  }
  if (!is.null(comm)) {
    comm <- unique(as.character(comm))
    all_comms <- as.character(scen@modInp@sets$comm)
    if (length(bad <- setdiff(comm, all_comms))) {
      stop("levcost(): not a commodity of the scenario: ",
           paste(bad, collapse = ", "), ".", call. = FALSE)
    }
    if (by_region && scope == "supply") {
      stop("levcost(): a region buys from the others, so `scope = \"supply\"` ",
           "has no cost by region; use `scope = \"system\"`.", call. = FALSE)
    }
  }
  cost <- .syscost_table(scen, levies)
  # the discount weights are by region: a year's weight is that of its cost
  wt <- .syscost_weights(scen, discount, base_year)
  cost <- merge(cost, wt, by = c("region", "year"), all.x = TRUE)
  cost$w[is.na(cost$w)] <- 0
  units <- .syscost_units(scen, comm)
  what <- if (is.null(comm)) scen@name else paste(comm, collapse = "+")

  one <- function(cost, reg = NULL) {
    if (is.null(comm)) return(.syscost_result(cost, NULL, wt, what, units, scope, reg))
    years <- sort(unique(wt$year))
    del <- vapply(years, function(y) {
      b <- .syscost_year(cx, y, reg)
      b$delivered[match(cx$target, b$nodes)]
    }, numeric(1))
    names(del) <- years
    .syscost_result(cost, del, wt, what, units, scope, reg)
  }
  cx <- if (!is.null(comm)) .syscost_context(scen, comm, units$member, by_region)
  if (!is.null(comm) && is.null(cx)) {
    .say("levcost(): the scenario has no flows.")
    return(invisible(NULL))
  }
  if (is.null(comm) || scope == "system") {
    if (by_region) {
      regs <- sort(unique(cost$region))
      res <- lapply(stats::setNames(nm = regs), function(r)
        one(cost[cost$region %in% r, , drop = FALSE], r))
      class(res) <- c("levcost_list", "list")
      return(res)
    }
    return(one(cost))
  }
  .syscost_supply(scen, cost, cx, wt, what, units)
}

# Currency and units; `member`: the factor of each commodity to the set's unit.
#' @noRd
.syscost_units <- function(scen, comm) {
  cur <- tryCatch({
    u <- unlist(lapply(c("technology", "supply", "storage"), function(cl)
      lapply(getObjects(.scen_build_model(scen), cl), function(o) {
        u <- tryCatch(as.data.frame(o@units), error = function(e) NULL)
        k <- intersect(c("currency", "costs"), names(u))
        if (NROW(u) && length(k)) as.character(u[[k[1]]][1])
      })))
    u <- unique(u[!is.na(u) & nzchar(u)])
    if (length(u) == 1L) u else ""
  }, error = function(e) "")
  if (is.null(comm)) return(list(costs = cur, activity = ""))
  u <- .syscost_comm_units(scen, comm)
  list(costs = cur, activity = if (is.na(u[[1]])) "" else u[[1]],
       member = .syscost_set_factor(comm, u))
}

# What the balances of the years are built from. `comm` is one node, in the unit
# of its first member.
#' @noRd
.syscost_context <- function(scen, comm, member, by_region = FALSE) {
  comms <- as.character(scen@modInp@sets$comm)
  flow <- .syscost_balance(scen, comms, by_region = by_region)
  if (is.null(flow)) return(NULL)
  target <- paste(comm, collapse = "+")
  node <- stats::setNames(comms, comms)
  node[comm] <- target
  fac <- stats::setNames(rep(1, length(comms)), comms)
  fac[comm] <- member[comm]
  u <- .syscost_comm_units(scen, comms)
  list(flow = flow, node = node, fac = fac, units = u, target = target,
       ener = stats::setNames(.syscost_factor(u, "PJ"), comms),
       products = .syscost_products(scen))
}

.syscost_year <- function(cx, year, region = NULL) {
  f <- cx$flow[cx$flow$year == year, , drop = FALSE]
  if (!is.null(region)) f <- f[f$region == region, , drop = FALSE]
  .syscost_matrix(f, cx$node, cx$fac, cx$ener, cx$units, cx$products)
}

# Assemble the tables of a result. `cost`: region, year, component, process,
# value, w (total cost, or the part of it that is of the set); `del`: the
# delivered amount by year, NULL for a total.
#' @noRd
.syscost_result <- function(cost, del, wt, what, units, scope, region = NULL,
                            extra = list()) {
  years <- sort(unique(wt$year))
  cps <- .levcost_comp_seq(cost$component)
  tab <- function(v) {
    m <- tapply(v, list(factor(cost$year, years), factor(cost$component, cps)), sum)
    m[is.na(m)] <- 0
    m
  }
  m <- tab(cost$value)
  mw <- tab(cost$value * cost$w)
  total <- rowSums(m)
  # a year's weight: the mean over the regions, by their cost
  if (!is.null(region)) wt <- wt[wt$region == region, , drop = FALSE]
  wy <- as.numeric(tapply(wt$w, factor(wt$year, years), mean))
  same <- as.numeric(tapply(wt$w, factor(wt$year, years),
                            function(x) diff(range(x)))) <= 1e-12 * wy
  k <- rowSums(mw) / total
  wy <- ifelse(same | !is.finite(k) | k <= 0, wy, k)
  q <- if (is.null(del)) rep(1, length(years)) else {
    v <- as.numeric(del[as.character(years)])
    ifelse(is.na(v), 0, v)
  }
  div <- ifelse(q > 0, q, NA_real_)
  npv_q <- if (is.null(del)) 1 else sum(wy * q)
  if (!is.finite(npv_q) || npv_q <= 0) npv_q <- NA_real_
  bd <- data.frame(year = rep(years, length(cps)),
                   component = rep(cps, each = length(years)),
                   value = as.numeric(m / div), stringsAsFactors = FALSE)
  yearly <- data.frame(year = years, m, total = total, check.names = FALSE)
  if (!is.null(del)) yearly$output <- q
  yearly$weight <- wy
  rownames(yearly) <- NULL
  by_p <- .syscost_sum(cost, c("year", "process", "component"))
  npv <- colSums(mw) / npv_q
  structure(c(list(
    levcost = data.frame(comm = what, year = years, levcost = as.numeric(total / div),
                         stringsAsFactors = FALSE),
    levcost_npv = stats::setNames(sum(mw) / npv_q, what),
    cost_breakdown = bd,
    cost_breakdown_npv = data.frame(component = cps, value = as.numeric(npv),
                                    stringsAsFactors = FALSE),
    cost_yearly = yearly, by_process = by_p,
    units = units[c("costs", "activity")],
    scope = if (is.null(del)) "total" else scope, region = region), extra),
    class = c("levcost_system", "levcost"))
}

#' @noRd
.syscost_supply <- function(scen, cost, cx, wt, what, units) {
  carrier <- function(p) .syscost_carrier(scen, p)
  sold <- cost$component == "export"
  parts <- list()
  del <- numeric()
  left <- list()
  mixed <- character()
  for (y in sort(unique(wt$year))) {
    cy <- cost[cost$year == y & !sold, , drop = FALSE]
    b <- .syscost_year(cx, y)
    q <- b$delivered[match(cx$target, b$nodes)]
    del[as.character(y)] <- q
    mixed <- union(mixed, b$mixed)
    if (!nrow(cy)) next
    r <- .syscost_solve(b, cy, cx$node, carrier, cx$target)
    of_set <- cy
    of_set$value <- cy$value * r$mult * q
    parts[[length(parts) + 1L]] <- of_set[of_set$value != 0, , drop = FALSE]
    rest <- cy
    rest$value <- cy$value * (1 - r$spread)
    left[[length(left) + 1L]] <-
      rest[abs(rest$value) > 1e-6 * pmax(1, abs(cy$value)), , drop = FALSE]
  }
  if (all(del <= 0)) {
    .say("levcost(): ", what, " is not delivered to a demand, an export or ",
         "another process in the solved scenario.")
    return(invisible(NULL))
  }
  if (length(mixed)) {
    .say("levcost(): the products of ", paste(mixed, collapse = ", "),
         " do not convert to one unit; its cost is divided by their numbers.")
  }
  left <- do.call(rbind, left)
  left <- if (is.null(left) || !nrow(left)) NULL else
    .syscost_sum(left, c("year", "process", "component"))
  if (!is.null(left)) {
    .say("levcost(): a cost of ", signif(sum(left$value), 4), " over the ",
         "milestone years is of no delivered commodity; see `$unallocated`.")
  }
  cost <- do.call(rbind, parts)
  .syscost_result(cost, del, wt, what, units, "supply",
                  extra = list(unallocated = left))
}

# The cached entry of a result: one per set of arguments and run of the scenario.
#' @noRd
.levcost_system_cached <- function(scen, comm = NULL, ...) {
  dots <- list(...)
  args <- dots[setdiff(names(dots), .levcost_cache_args)]
  known <- c("scope", "by_region", "discount", "base_year", "levies", "verbose")
  if (length(bad <- setdiff(names(args), known))) {
    warning("levcost(): not used for the cost of a system: ",
            paste(bad, collapse = ", "), ".", call. = FALSE)
    args <- args[intersect(names(args), known)]
  }
  compute <- function() do.call(.levcost_system, c(list(scen, comm = comm), args))
  run_id <- if (isFALSE(dots[["cache"]]) || is.null(.object_store_dir(scen))) NULL else
    .levcost_scen_run_id(scen)
  if (is.null(run_id)) return(compute())
  dir <- .levcost_cache_dir(scen, dots[["cache_dir"]])
  keyed <- args[setdiff(names(args), "verbose")]
  key <- rlang::hash(list(engine = "levcost/system", ver = 2L, run = run_id,
                          comm = comm, args = if (length(keyed)) keyed[order(names(keyed))]))
  if (!isTRUE(dots[["force"]])) {
    hit <- .levcost_cache_read(dir, "system", key, verbose = FALSE)
    if (!is.null(hit)) return(hit)
  }
  res <- compute()
  if (!is.null(res)) {
    .levcost_cache_write(dir, "system", key, res, class = "scenario",
                         method = "ex-post")
  }
  res
}

#' @method print levcost_system
#' @export
print.levcost_system <- function(x, ...) {
  num <- function(v) vapply(v, function(k) format(
    signif(k, 5), big.mark = ",", scientific = FALSE, trim = TRUE), character(1))
  unit <- x$units$costs
  if (nzchar(x$units$activity)) unit <- paste0(unit, "/", x$units$activity)
  if (nzchar(unit)) unit <- paste0(" ", unit)
  cat("levcost: ", switch(x$scope, total = "total cost of the system",
    system = "cost of the system per unit delivered",
    supply = "average cost of supply"), "\n", sep = "")
  cat("  ", if (x$scope == "total") "Scenario:    " else "Commodity:   ",
      names(x$levcost_npv), "\n", sep = "")
  if (!is.null(x$region)) cat("  Region:      ", x$region, "\n", sep = "")
  cat("  Discounted:  ", num(x$levcost_npv), unit, "\n", sep = "")
  b <- x$cost_breakdown_npv
  cat("  Components:  ", paste(b$component, num(b$value), collapse = ", "),
      "\n", sep = "")
  y <- x$levcost
  cat("  Years:       ", paste0(y$year, ": ", num(y$levcost), collapse = ", "),
      "\n", sep = "")
  invisible(x)
}

# Fill of the cost components, in the colours of the energypal `costs` palette
# where it is installed.
#' @noRd
.system_fill_scale <- function(components) {
  pal <- c(eac = "Annualised", fixom = "FixedOM", varom = "VariableOM",
           retirement = "Decommissioning", input = "Fuel", import = "Imports",
           export = "Exports", trade = "Network", tax = "Taxes",
           subsidy = "Subsidies", emission = "Carbon", user = "Other",
           unserved = "Penalty")
  col <- c(eac = "#2E6399", fixom = "#5B9BD5", varom = "#A9CCEB",
           retirement = "#6F5A8A", input = "#C55A11", import = "#BF9000",
           export = "#F2CC5C", trade = "#00897B", tax = "#7030A0",
           subsidy = "#70AD47", emission = "#3A3A3A", user = "#A6A6A6",
           shortfall = "#E377C2", unserved = "#D7191C")
  if (requireNamespace("energypal", quietly = TRUE)) {
    k <- tryCatch(.carrier_match(unname(pal), "costs"),
                  error = function(e) rep(NA_character_, length(pal)))
    col[names(pal)[!is.na(k)]] <- k[!is.na(k)]
  }
  col <- col[components]
  # a commodity: its carrier colour, or a grey of its own
  new <- which(is.na(col))
  if (length(new)) {
    col[new] <- grDevices::gray.colors(length(new), 0.25, 0.6)
    if (requireNamespace("energypal", quietly = TRUE)) {
      k <- tryCatch(.carrier_match(components[new], "carriers"),
                    error = function(e) rep(NA_character_, length(new)))
      col[new[!is.na(k)]] <- k[!is.na(k)]
    }
  }
  lab <- .levcost_comp_label(components)
  ggplot2::scale_fill_manual(values = stats::setNames(col, components),
                             labels = stats::setNames(lab, components),
                             name = "Component",
                             guide = ggplot2::guide_legend(reverse = TRUE))
}

.system_title <- function(x) switch(x$scope, total = "Total cost",
  system = "Cost of the system per unit", supply = "Average cost of supply")

# What the axis of a result measures, with its unit.
#' @noRd
.system_axis_label <- function(x) {
  what <- if (x$scope == "total") "Cost" else "Cost per unit"
  u <- x$units$costs
  if (nzchar(u) && nzchar(x$units$activity)) u <- paste0(u, "/", x$units$activity)
  if (nzchar(u)) paste0(what, " [", u, "]") else what
}

#' @exportS3Method ggplot2::autoplot
autoplot.levcost_system <- function(object, type = c("components", "npv", "totals"),
                                    cost_unit = NULL, ...) {
  check_package("ggplot2")
  type <- match.arg(type)
  object <- .levcost_in_unit(object, cost_unit)
  d <- if (type == "npv") transform(object$cost_breakdown_npv, x = "discounted") else
    transform(object$cost_breakdown, x = as.character(year))
  if (type == "totals") {
    d <- .syscost_sum(d[!is.na(d$value), , drop = FALSE], "x")
  } else {
    d <- d[!is.na(d$value) & d$value != 0, , drop = FALSE]
    cps <- .levcost_comp_seq(d$component)
    d$component <- factor(d$component, levels = cps)
  }
  if (!nrow(d)) {
    .emit("No cost breakdown data available.")
    return(invisible(NULL))
  }
  title <- paste0(.system_title(object), ": ", names(object$levcost_npv),
                  if (!is.null(object$region)) paste0(", ", object$region))
  p <- if (type == "totals") {
    ggplot2::ggplot(d, ggplot2::aes(.data$x, .data$value)) +
      ggplot2::geom_col(fill = "#4E79A7")
  } else {
    ggplot2::ggplot(d, ggplot2::aes(.data$x, .data$value, fill = .data$component)) +
      ggplot2::geom_col(position = .levcost_stack()) +
      .system_fill_scale(cps)
  }
  p + ggplot2::labs(title = title, x = NULL, y = .system_axis_label(object)) +
    theme_energyRt()
}
