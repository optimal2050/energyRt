# class ######################################################################
#' An S4 class to represent technology
#'
#' @name class-technology
#'
#' @description
#' Technology of a technological process in the model is used to convert input
#' commodities into output commodities with consumption or production of auxiliary
#' commodities linked to other parameters or variables of the technology.
#' A broad set of parameters provides flexibility to model various technological
#' processes, including efficiency, availability, costs, and exogenous
#' shocks (weather factors).
#' @md
#'
#' @slot name `r get_slot_doc("technology", "name")`
#' @slot desc `r get_slot_doc("technology", "desc")`
#' @slot input `r get_slot_doc("technology", "input")`
#' @slot output `r get_slot_doc("technology", "output")`
#' @slot aux `r get_slot_doc("technology", "aux")`
#' @slot units `r get_slot_doc("technology", "units")`
#' @slot group `r get_slot_doc("technology", "group")`
#' @slot cap2act `r get_slot_doc("technology", "cap2act")`
#' @slot geff `r get_slot_doc("technology", "geff")`
#' @slot ceff `r get_slot_doc("technology", "ceff")`
#' @slot aeff `r get_slot_doc("technology", "aeff")`
#' @slot af `r get_slot_doc("technology", "af")`
#' @slot afs `r get_slot_doc("technology", "afs")`
#' @slot weather `r get_slot_doc("technology", "weather")`
#' @slot fixom `r get_slot_doc("technology", "fixom")`
#' @slot varom `r get_slot_doc("technology", "varom")`
#' @slot invcost `r get_slot_doc("technology", "invcost")`
#' @slot cluster `r get_slot_doc("technology", "cluster")`
#' @slot vintage `r get_slot_doc("technology", "vintage")`
#' @slot capacity `r get_slot_doc("technology", "capacity")`
#' @slot optimizeRetirement `r get_slot_doc("technology", "optimizeRetirement")`
#' @slot fullYear `r get_slot_doc("technology", "fullYear")`
#' @slot timeframe `r get_slot_doc("technology", "timeframe")`
#' @slot geoframe `r get_slot_doc("technology", "geoframe")`
#' @slot region `r get_slot_doc("technology", "region")`
#' @slot defVal `r get_slot_doc("technology", "defVal")`
#' @slot interpolation `r get_slot_doc("technology", "interpolation")`
#' @slot misc `r get_slot_doc("technology", "misc")`
#'
#' @rdname class-technology
#' @include class-supply.R
#' @family technology process class
#' @export
setClass("technology",
  representation(
    # General information
    name = "character",
    desc = "character",
    input = "data.frame",
    output = "data.frame",
    aux = "data.frame",
    units = "data.frame",
    group = "data.frame",
    cap2act = "numeric",
    # Performance parameters
    geff = "data.frame",
    ceff = "data.frame",
    aeff = "data.frame",
    af = "data.frame",
    afs = "data.frame",
    weather = "data.frame",
    # Costs
    fixom = "data.frame",
    varom = "data.frame",
    invcost = "data.frame",
    # Market
    cluster = "data.frame",
    vintage = "data.frame",
    capacity = "data.frame",
    optimizeRetirement = "logical",
    # upgrade.technology = "character",
    fullYear = "logical",
    timeframe = "character",
    geoframe = "character",
    region = "character",
    defVal = "data.frame",
    interpolation = "data.frame",
    misc = "list"
  ),
  prototype(
    name = "",
    desc = "",
    input = data.frame(
      comm = character(),
      unit = character(),
      group = character(),
      combustion = numeric(),
      stringsAsFactors = FALSE
    ),
    output = data.frame(
      comm = character(),
      unit = character(),
      group = character(),
      stringsAsFactors = FALSE
    ),
    aux = data.frame(
      acomm = character(),
      unit = character(),
      stringsAsFactors = FALSE
    ),
    units = data.frame(
      capacity = character(),
      use = character(),
      activity = character(),
      currency = character(),
      stringsAsFactors = FALSE
    ),
    group = data.frame(
      group = character(),
      desc = character(),
      unit = character(),
      stringsAsFactors = FALSE
    ),
    cap2act = 1,
    # group efficiency
    geff = data.frame(
      vintage = character(),
      cluster = character(),
      region = character(),
      year = integer(),
      timeslice = character(),
      group = character(),
      ginp2use = numeric(),
      stringsAsFactors = FALSE
    ),
    # commodity efficiency
    ceff = data.frame(
      vintage = character(),
      cluster = character(),
      region = character(),
      year = integer(),
      timeslice = character(),
      comm = character(),
      cinp2use = numeric(),
      use2cact = numeric(),
      cact2cout = numeric(),
      cinp2ginp = numeric(),
      grp.share.lo = numeric(),
      grp.share.up = numeric(),
      grp.share.fx = numeric(),
      afc.lo = numeric(),
      afc.up = numeric(),
      afc.fx = numeric(),
      stringsAsFactors = FALSE
    ),
    # Auxilary parameter
    aeff = data.frame(
      vintage = character(),
      cluster = character(),
      acomm = character(),
      comm = character(),
      region = character(),
      year = integer(),
      timeslice = character(),
      cinp2ainp = numeric(),
      cinp2aout = numeric(),
      cout2ainp = numeric(),
      cout2aout = numeric(),
      act2ainp = numeric(),
      act2aout = numeric(),
      cap2ainp = numeric(),
      cap2aout = numeric(),
      ncap2ainp = numeric(),
      ncap2aout = numeric(),
      # --- end of life -------------------------------------------------
      # `pho2a*` fires when capacity reaches the END OF ITS LIFE, `ret2a*` when
      # it is retired EARLY. They are separate because the recovery differs:
      # a plant scrapped early is largely intact, a worn-out one is not.
      #
      # Both multiply the per-year retirement/phase-out FLOW, so the charge
      # lands ONCE -- in the milestone where the capacity disappears -- exactly
      # as `ncap2ainp` lands once at construction. Multiplying a standing
      # quantity instead would recur every year.
      #
      # AUX TIMESLICE: every aux flow sits at the AUX COMMODITY's timeslices.
      # The capacity-type couplings (cap, ncap, pho, ret) are PER-YEAR
      # coefficients, booked into each aux slice as its share of the year, so
      # `timeslice = NA` gives the annual total on any calendar; the flow-type
      # couplings (act, cinp, cout) are summed over the process's own slices
      # inside each aux slice.
      pho2ainp = numeric(),
      pho2aout = numeric(),
      ret2ainp = numeric(),
      ret2aout = numeric(),
      # storage part
      stringsAsFactors = FALSE
    ),
    af = data.frame(
      vintage = character(),
      cluster = character(),
      region = character(),
      year = integer(),
      timeslice = character(),
      af.lo = numeric(),
      af.up = numeric(),
      af.fx = numeric(),
      rampup = numeric(),
      rampdown = numeric(),
      stringsAsFactors = FALSE
    ),
    afs = data.frame(
      vintage = character(),
      cluster = character(),
      region = character(),
      year = integer(),
      timeslice = character(),
      afs.lo = numeric(),
      afs.up = numeric(),
      afs.fx = numeric(),
      stringsAsFactors = FALSE
    ),
    weather = data.frame(
      vintage = character(),
      cluster = character(),
      weather = character(),
      unit = character(),
      transform = character(),
      comm = character(),
      group = character(),
      wafc.lo = numeric(),
      wafc.up = numeric(),
      wafc.fx = numeric(),
      waf.lo = numeric(),
      waf.up = numeric(),
      waf.fx = numeric(),
      wafs.lo = numeric(),
      wafs.up = numeric(),
      wafs.fx = numeric(),
      wcinp2use = numeric(),
      wuse2cact = numeric(),
      wcact2cout = numeric(),
      wcinp2ginp = numeric(),
      wginp2use = numeric(),
      stringsAsFactors = FALSE
    ),
    fixom = data.frame(
      vintage = character(),
      cluster = character(),
      region = character(),
      year = integer(),
      fixom = numeric(),
      stringsAsFactors = FALSE
    ),
    varom = data.frame(
      vintage = character(),
      cluster = character(),
      region = character(),
      year = integer(),
      timeslice = character(),
      comm = character(),
      acomm = character(),
      varom = numeric(),
      cvarom = numeric(),
      avarom = numeric(),
      stringsAsFactors = FALSE
    ),
    # `wacc` overrides the model-wide rate when annuitising this technology;
    # `payback` shortens the cost-recovery period below `@vintage$olife`; `eac`
    # supplies the annuity directly, bypassing both.
    invcost = data.frame(
      vintage = character(),
      cluster = character(),
      region = character(),
      year = integer(),
      invcost = numeric(),
      wacc = numeric(),
      payback = numeric(),
      eac = numeric(),
      retcost = numeric(),
      stringsAsFactors = FALSE
    ),
    # Cluster declaration. A cluster is a parallel sub-process of the same
    # technology -- a resource class, geography or fleet type -- with its own
    # capacity, availability and costs. This slot declares WHAT the clusters are
    # and WHERE they exist; the per-cluster data lives in the `cluster` column of
    # the variant-varying slots (@capacity, @invcost, @afs, @weather, ...), the
    # same way @group declares input groups whose data lives in @input$group.
    #
    # Optional. When empty, cluster labels are harvested from those columns
    # (backward compatible). When populated it is AUTHORITATIVE: a label used in
    # a slot but not declared here is an error rather than a silent extra
    # variant, and `region` restricts where the cluster exists (NA = everywhere).
    cluster = data.frame(
      cluster = character(),
      desc = character(),
      region = character(),
      cap.share.fx = numeric(),
      act.share.lo = numeric(),
      act.share.up = numeric(),
      act.share.fx = numeric(),
      order = integer(),
      stringsAsFactors = FALSE
    ),
    # Lifespan / vintage table. Replaces the former `start`, `end` and `olife`
    # slots: one row per (vintage, region, cluster) giving that variant's
    # investment window and operational life.
    #   vintage = NA -> un-vintaged technology (a single variant)
    #   region  = NA -> all regions
    #   cluster = NA -> all clusters
    # `start`/`end` are the user-defined investment window and may overlap
    # across vintages: NA `start` = all years up to `end`, NA `end` = all
    # years from `start` on, both NA = the full model horizon. The
    # selector columns are character so that the reserved "TOTAL" token
    # (group-aggregate bounds) can be used in either.
    vintage = data.frame(
      vintage = character(),
      region = character(),
      cluster = character(),
      start = integer(),
      end = integer(),
      olife = numeric(),  # `Inf`: never retires
      stringsAsFactors = FALSE
    ),
    capacity = data.frame(
      vintage = character(),
      cluster = character(),
      region = character(),
      year = integer(),
      stock = numeric(),
      cap.lo = numeric(),
      cap.up = numeric(),
      cap.fx = numeric(),
      ncap.lo = numeric(),
      ncap.up = numeric(),
      ncap.fx = numeric(),
      ret.lo = numeric(),
      ret.up = numeric(),
      ret.fx = numeric(),
      stringsAsFactors = FALSE
    ),
    # The prototype carries the SAME defaults as `newTechnology()`, because an
    # object restored from an older scenario has its missing slots filled from
    # here: with `optimizeRetirement = TRUE` an upgraded technology retired
    # endogenously while a newly built one did not, and `fullYear` arriving as
    # `logical(0)` breaks the bare `if (tech@fullYear)` in
    # `R/interpolation-support.R`. `storage` already pairs them this way.
    optimizeRetirement = FALSE,
    fullYear = TRUE,
    # upgrade.technology = character(),
    geoframe = character(),
    region = character(),
    timeframe = character(),
    # Per-object overrides of the catalogue's default and interpolation
    # rule, keyed by PARAMETER name (a column name of this class is
    # accepted and resolved). Empty by default: one row, zero columns,
    # so `$<-` works. See `.check_param_overrides()`.
    defVal = data.frame(row.names = 1L),
    interpolation = data.frame(row.names = 1L),
    misc = list()
  ),
  # validity = .check_technology_data_frame,
  S3methods = FALSE
)

setMethod("initialize", "technology", function(.Object, ...) {
  .refuse_initialize_dots("technology", "newTechnology", ...)
  .Object
})

# constructor ###############################################################
#' @title Create a new "technology" object.
#' @name newTechnology
#' @description
#' This function initializes and returns an S4 object of class `technology`,
#' representing a specific technology with given attributes.
#' The function has the same arguments as slot-names in the `technology` class.
#' Every argument has a specific format as described below and in the class
#' documentation.
#'
#' @param name `r get_slot_doc("technology", "name")`
#' @param desc `r get_slot_doc("technology", "desc")`
#' @param input `r get_slot_doc("technology", "input")`
#' @param output `r get_slot_doc("technology", "output")`
#' @param group `r get_slot_doc("technology", "group")`
#' @param aux `r get_slot_doc("technology", "aux")`
#' @param units `r get_slot_doc("technology", "units")`
#' @param cap2act `r get_slot_doc("technology", "cap2act")`
#' @param geff `r get_slot_doc("technology", "geff")`
#' @param ceff `r get_slot_doc("technology", "ceff")`
#' @param aeff `r get_slot_doc("technology", "aeff")`
#' @param af `r get_slot_doc("technology", "af")`
#' @param afs `r get_slot_doc("technology", "afs")`
#' @param weather `r get_slot_doc("technology", "weather")`
#' @param capacity `r get_slot_doc("technology", "capacity")`
#' @param invcost `r get_slot_doc("technology", "invcost")`
#' @param fixom `r get_slot_doc("technology", "fixom")`
#' @param varom `r get_slot_doc("technology", "varom")`
#' @param cluster `r get_slot_doc("technology", "cluster")`
#' @param vintage `r get_slot_doc("technology", "vintage")`
#' @param olife deprecated, use the `olife` column of `vintage`.
#' @param geoframe `r get_slot_doc("technology", "geoframe")`
#' @param region `r get_slot_doc("technology", "region")`
#' @param start deprecated, use the `start` column of `vintage`.
#' @param end deprecated, use the `end` column of `vintage`.
#' @param timeframe `r get_slot_doc("technology", "timeframe")`
#' @param fullYear `r get_slot_doc("technology", "fullYear")`
#' @param optimizeRetirement `r get_slot_doc("technology", "optimizeRetirement")`
#' @param misc `r get_slot_doc("technology", "misc")`
#' @param shared_activity `TRUE` (default): vintages of a cluster that differ
#'   only on the capacity side share one activity, carried by a base
#'   technology; `FALSE`: every variant keeps its own activity; a character
#'   vector of vintage or cluster labels: those variants keep their own
#'   activity and the others share. Kept in `misc$shared_activity`;
#'   `options(energyRt.shared_activity = FALSE)` switches sharing off for
#'   every technology.
#'
#' @family technology process
#' @rdname technology
#'
#' @return An object of class technology.
#' @export
#' @inherit draw examples
#' @examples
#' ECOAL <- newTechnology(
#'   name = "ECOAL", # name, used in sets, no white spaces or special characters
#'   desc = "Generic coal power plant", # any description of the technology
#'   input = data.frame(
#'     comm = "COAL", # name of input commodity
#'     unit = "MMBtu", # unit of the input commodity
#'     # share of the input burnt (0-1, default 0); emissions follow the
#'     # commodity's emission factors only where it is declared
#'     combustion = 1
#'   ),
#'   output = data.frame(
#'     comm = "ELC", # name of output commodity
#'     unit = "MWh" # unit of the output commodity
#'   ),
#'   units = data.frame( # units of capacity, activity and costs
#'     capacity = "MW", activity = "MWh", currency = "USD"
#'   ),
#'   aux = data.frame(
#'     acomm = c("NOx", "SO2", "Hg"), # names of auxilary commodities
#'     unit = c("kg", "kg", "g") # units
#'   ),
#'   # Capacity to activity ration: 8760 MWh output a year per MW of capacity
#'   cap2act = 8760,
#'   ceff = data.frame( # efficiency parameters for the main commodities
#'     comm = "COAL",
#'     # efficiency, 1/10 MWh per MMBtu, inverse heat rate
#'     # check: 1 / convert(10, "MMBtu", "MWh") ~= 34% efficiency
#'     cinp2use = 1 / 10
#'   ),
#'   aeff = data.frame( # paramaters for the auxilary commodities
#'     acomm = c("NOx", "SO2", "Hg"),
#'     act2aout = c(0.1, 0.2, 0.3) # emission factors, linked to activity
#'   ),
#'   af = data.frame( # availability (capacity) factor by time timeslices
#'     af.up = 0.95 # maximum 95% per hour
#'   ),
#'   afs = data.frame( # availability factor by timeframes
#'     timeslice = "ANNUAL", # annual availability factor
#'     afs.lo = 0.40, # at least 40% per year
#'     afs.up = 0.85 # maximum 85% per year
#'   ),
#'   fixom = data.frame( # fixed operational and maintenance cost
#'     region = c("R1", "R2", NA), # regions, NA - all other regions
#'     fixom = c(100, 200, 150) # $ per MW a year
#'   ),
#'   varom = data.frame( # variable operational and maintenance cost
#'     region = c("R1", "R2"), # regions
#'     varom = c(1, 2) # $1 and $2 per MWh
#'   ),
#'   invcost = data.frame( # investment cost
#'     year = c(2020, 2030, 2040), # to differentiate by years
#'     invcost = c(1000, 900, 800) # $1000, $900, $800 per MW
#'   ),
#'   vintage = data.frame( # investment window and operational life
#'     start = 2020, # can be installed from 2020
#'     end = 2040, # can be installed until 2040
#'     olife = 30 # operational life, years
#'   ),
#'   capacity = data.frame( # existing capacity
#'     year = c(2020, 2030, 2040), # to differentiate by years
#'     region = c("R1"), # exists only in R1
#'     stock = c(300, 200, 100) # age-based exogenous retirement
#'   ),
#'   # regions where the technology can be installed
#'   region = c("R1", "R2", "R5", "R7"),
#' )
#' draw(ECOAL)
#'
newTechnology <- function(
    name = "",
    desc = "",
    input = data.frame(),
    output = data.frame(),
    group = data.frame(),
    aux = data.frame(),
    units = data.frame(),
    cap2act = as.numeric(1),
    geff = data.frame(),
    ceff = data.frame(),
    aeff = data.frame(),
    af = data.frame(),
    afs = data.frame(),
    weather = data.frame(),
    # stock = data.frame(),
    capacity = data.frame(),
    invcost = data.frame(),
    fixom = data.frame(),
    varom = data.frame(),
    cluster = data.frame(),
    vintage = data.frame(),
    olife = data.frame(),
    geoframe = character(),
    region = character(),
    start = data.frame(),
    end = data.frame(),
    timeframe = character(),
    fullYear = TRUE,
    optimizeRetirement = FALSE,
    # upgrade.technology = character(),
    misc = list(),
    shared_activity = TRUE,
    ...) {
  args <- list(
    desc = desc,
    input = input,
    output = output,
    group = group,
    aux = aux,
    units = units,
    cap2act = cap2act,
    geff = geff,
    ceff = ceff,
    aeff = aeff,
    af = af,
    afs = afs,
    weather = weather,
    capacity = capacity,
    invcost = invcost,
    fixom = fixom,
    varom = varom,
    cluster = cluster,
    vintage = vintage,
    olife = olife,
    geoframe = geoframe,
    region = region,
    start = start,
    end = end,
    timeframe = timeframe,
    fullYear = fullYear,
    optimizeRetirement = optimizeRetirement,
    # upgrade.technology = upgrade.technology,
    misc = misc,
    ...
  )
  # fold the deprecated `start`/`end`/`olife` arguments into `vintage`
  args <- .tech_lifespan_args(args)
  obj <- do.call(.data2slots, c(list("technology", name), args))
  if (missing(shared_activity) && !is.null(obj@misc$shared_activity)) {
    shared_activity <- obj@misc$shared_activity
  }
  .set_shared_activity(obj, shared_activity)
}

# `shared_activity` of a technology, kept in `misc`: TRUE (nothing stored),
# FALSE, or the vintage / cluster labels whose variants keep their own activity
.set_shared_activity <- function(obj, value) {
  ok <- (is.logical(value) && length(value) == 1L && !is.na(value)) ||
    (is.character(value) && length(value) > 0L && !anyNA(value))
  if (!ok) {
    stop("technology '", obj@name, "': shared_activity must be TRUE, FALSE, ",
         "or the vintage or cluster labels to keep apart.", call. = FALSE)
  }
  if (is.character(value)) {
    known <- c(as.character(obj@vintage[["vintage"]]),
               as.character(obj@cluster[["cluster"]]))
    bad <- setdiff(value, known)
    if (length(bad)) {
      stop("technology '", obj@name, "': shared_activity names ",
           paste(bad, collapse = ", "), ", not a vintage or cluster of it.",
           call. = FALSE)
    }
  }
  obj@misc$shared_activity <- if (isTRUE(value)) NULL else value
  obj
}

# methods ###################################################################
#' @title Update a "technology" object.
#' @param object object of class technology
#'
#' @param ... slot-names with data to update (see `newTechnology`)
#'
#' @rdname technology
#' @family update technology process
#' @method update technology
#' @export
setMethod("update", "technology", function(object, ...) {
  # fold the deprecated `start`/`end`/`olife` arguments into `vintage` before
  # they reach `.data2slots()`, which no longer knows those slot names
  args <- .tech_lifespan_args(list(...))
  shared <- args$shared_activity
  args$shared_activity <- NULL
  object <- do.call(.data2slots, c(list("technology", object), args))
  if (is.null(shared)) shared <- object@misc$shared_activity %||% TRUE
  .set_shared_activity(object, shared)
})

# internal functions ########################################################
# get names of data.frame slots
.technology_data_frame <- function() {
  # get technology slot data.frame names
  g <- getClass("technology")
  names(g@slots)[sapply(names(g@slots), function(z) g@slots[[z]] == "data.frame")]
}

# table commodity_type and checks
checkInpOut <- function(tech) {
  ctype <- data.frame(
    type = factor(NULL, c("input", "output", "aux")),
    group = character(),
    comb = numeric(),
    unit = character(),
    stringsAsFactors = FALSE
  )
  # Define type commodity
  icomm <- tech@input$comm
  ocomm <- tech@output$comm
  acomm <- tech@aux$acomm
  comm <- c(icomm, ocomm, acomm)
  ctype[seq(along = comm), ] <- NA
  rownames(ctype) <- comm
  ctype[icomm, "type"] <- "input"
  ctype[ocomm, "type"] <- "output"
  ctype[acomm, "type"] <- "aux"
  ctype[icomm, c("group", "unit")] <- tech@input[, c("group", "unit")]
  ctype[ocomm, c("group", "unit")] <- tech@output[, c("group", "unit")]
  ctype[["comb"]] <- rep(0, nrow(ctype))
  tech@input$combustion[is.na(tech@input$combustion)] <- 0
  ctype[tech@input$comm, "comb"] <- tech@input$combustion
  aux <- data.frame(
    input = logical(),
    output = logical(),
    stringsAsFactors = FALSE
  )
  if (length(acomm)) {
    aux[seq(along = acomm), ] <- FALSE
    rownames(aux) <- acomm
  }
  #  Check type
  # ! have to realised
  if (length(icomm) == 0 && length(ocomm) == 0) {
    warnings("There is no input & output commodity")
  }

  # Define technology type by parameter
  for (i in comm) {
    # Group ?
    # `intersect`, not a literal set: an object deserialised from a store
    # written before these columns were renamed carries the old names, and a
    # hard selection errors with "undefined columns selected" rather than
    # simply finding nothing to check.
    gcols <- intersect(c("cinp2ginp", "grp.share.lo", "grp.share.up",
                         "grp.share.fx"), names(tech@ceff))
    if (length(gcols) &&
        any(!is.na(tech@ceff[tech@ceff$comm == i, gcols]))) {
      if (is.na(ctype[i, "group"])) {
        stop('Wrong commodity "', tech@name, '": "', i, '"')
      }
    }
    # Not group ?
    if (any(!is.na(tech@ceff[tech@ceff$comm == i, "cinp2use"]))) {
      if (!is.na(ctype[i, "group"])) {
        stop('Wrong commodity "', tech@name, '": "', i, '"')
      }
    }
    # Input ?
    if (any(!is.na(tech@ceff[
      tech@ceff$comm == i,

      c("cinp2use", "cinp2ginp")
    ]))) {
      if (ctype[i, "type"] != "input") {
        stop('Wrong commodity "', tech@name, '": "', i, '"')
      }
    }
    # Output ?
    if (any(!is.na(tech@ceff[tech@ceff$comm == i, c(
      "use2cact", "cact2cout" # , "afc.lo", "afc.up", "afc.fx"
    )]))) {
      if (ctype[i, "type"] != "output") {
        stop('Wrong commodity "', tech@name, '": "', i, '"')
      }
    }
    # Aux ?
    if (any(!is.na(tech@aeff[tech@aeff$acomm == i, c(
      "act2ainp", "act2aout",
      "cap2ainp", "cap2aout", "ncap2ainp", "ncap2aout"
    )])) ||
      any(!is.na(tech@aeff[tech@aeff$acomm == i, c(
        "cinp2ainp",
        "cinp2aout", "cout2ainp", "cout2aout"
      )]))) {
      if (ctype[i, "type"] != "aux") {
        stop('Wrong commodity "', tech@name, '": "', i, '"')
      }
    }
  }
  for (i in acomm) {
    aux[i, "input"] <- (any(!is.na(
      tech@aeff[tech@aeff$acomm == i, c("act2ainp", "cap2ainp", "ncap2ainp")]
    )) ||
      any(!is.na(tech@aeff[tech@aeff$acomm == i, c("cinp2ainp", "cout2ainp")])))
    aux[i, "output"] <- (any(!is.na(
      tech@aeff[tech@aeff$acomm == i, c("act2aout", "cap2aout", "ncap2aout")]
    )) ||
      any(!is.na(tech@aeff[tech@aeff$acomm == i, c("cinp2aout", "cout2aout")])))
  }
  gtype <- data.frame(
    type = factor(NULL, c("input", "output")),
    stringsAsFactors = FALSE
  )

  # Define type group
  group <- unique(c(
    tech@geff$group, tech@geff$geff,
    tech@group$group, tech@group$geff,
    tech@input$group, tech@output$group
  ))
  group <- group[!is.na(group)]
  if (length(group) != 0) {
    if (any(is.na(c(tech@group$group, tech@group$geff)))) {
      stop('There is NA group in technology "', tech@name, '"')
    }
    gtype[seq(along = group), ] <- NA
    rownames(gtype) <- group
    for (i in unique(tech@geff$group)) {
      if (any(!is.na(tech@geff[tech@geff$group == i, "ginp2use"]))) {
        if (!is.na(gtype[i, "type"]) && gtype[i, "type"] == "output") {
          stop('Wrong group in technology "', tech@name, '": "', i, '"')
        }
        gtype[i, "type"] <- "input"
      }
    }
    for (i in group) {
      jj <- rownames(ctype)[!is.na(ctype$group) & ctype$group == i]
      if (length(jj) != 0) {
        if (any(ctype[jj, "type"] == "input")) {
          if (!is.na(gtype[i, "type"]) && gtype[i, "type"] == "output") {
            stop('Wrong group in technology "', tech@name, '": "', i, '"')
          }
          gtype[i, "type"] <- "input"
        }
        if (any(ctype[jj, "type"] == "output")) {
          if (!is.na(gtype[i, "type"]) && gtype[i, "type"] == "input") {
            stop('Wrong group in technology "', tech@name, '": "', i, '"')
          }
          gtype[i, "type"] <- "output"
        }
      }
    }
    if (any(is.na(gtype[, "type"]))) {
      stop(
        'Wrong group in technology "', tech@name, '": "',
        paste(rownames(gtype)[is.na(gtype[, "type"])], collapse = '", "'), '"'
      )
    }
  }
  fcmd <- c(tech@ceff$comm, tech@aeff$comm[!is.na(tech@aeff$comm)], tech@aeff$acomm)
  fcmd <- fcmd[!(fcmd %in% c(tech@input$comm, tech@output$comm, tech@aux$acomm))]
  if (length(fcmd) != 0) {
    stop(
      'Unknow commodity in technology (there is not definition in input, output or aux) "',
      tech@name, '": ', paste(fcmd, collapse = '", "'), '"'
    )
  }
  list(comm = ctype, group = gtype, aux = aux)
}
