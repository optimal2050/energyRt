# Weather factors on efficiencies, as the model code forms them: each
# efficiency is multiplied by the product, over the weather series linked to
# its process, of coefficient x series, the series read at the region given by
# `mWeatherRegionAt` (the source region for a trade) and at the timeslice or its
# nearest ancestor that holds it. R code that recomputes flows from a solution
# applies the same factor through `.weff_factor()`.

#' @noRd
.WEFF_BASE <- list(
  pTechCinp2use  = list(coef = "pTechWeatherCinp2use",  by = c("tech", "comm"),  region = "region"),
  pTechUse2cact  = list(coef = "pTechWeatherUse2cact",  by = c("tech", "comm"),  region = "region"),
  pTechCact2cout = list(coef = "pTechWeatherCact2cout", by = c("tech", "comm"),  region = "region"),
  pTechCinp2ginp = list(coef = "pTechWeatherCinp2ginp", by = c("tech", "comm"),  region = "region"),
  pTechGinp2use  = list(coef = "pTechWeatherGinp2use",  by = c("tech", "group"), region = "region"),
  pStorageInpEff = list(coef = "pStorageWeatherInpEff", by = "stg",              region = "region"),
  pStorageOutEff = list(coef = "pStorageWeatherOutEff", by = "stg",              region = "region"),
  pStorageStgEff = list(coef = "pStorageWeatherStgEff", by = "stg",              region = "region"),
  pTradeIrEff    = list(coef = "pTradeWeatherIrEff",    by = c("trade", "src", "dst"), region = "src")
)

# The weather factor of efficiency `base` at each row of `d`, 1 where no series
# is linked. `d` carries the efficiency's key columns, `year`, `timeslice` and,
# where it has one, `wyear`; without `wyear` the factor is the weighted mean
# over the weather years of the row's year (`pWyearWeight`).
#   get  function(name) returning a parameter's rows as a data.frame, or NULL
#' @noRd
.weff_factor <- function(get, base, d) {
  out <- rep(1, nrow(d))
  spec <- .WEFF_BASE[[base]]
  if (is.null(spec) || !nrow(d)) return(out)
  lk <- get(spec$coef)
  if (is.null(lk) || !nrow(lk)) return(out)
  chr <- function(x) {
    x <- as.data.frame(x, stringsAsFactors = FALSE)
    for (j in setdiff(names(x), "value")) x[[j]] <- as.character(x[[j]])
    x
  }
  lk <- chr(lk)
  need <- c(spec$by, spec$region, "year", "timeslice")
  if (!all(need %in% names(d))) return(out)
  x <- chr(d[, intersect(c(need, "wyear"), names(d)), drop = FALSE])
  x$.id <- seq_len(nrow(x))
  names(lk)[names(lk) == "value"] <- ".coef"
  x <- dplyr::inner_join(x, lk[, c("weather", spec$by, ".coef")], by = spec$by,
                         relationship = "many-to-many")
  if (!nrow(x)) return(out)
  # without a weather year on the row, average over the year's weather years
  if (!"wyear" %in% names(x)) {
    wyy <- get("pWyearWeight")
    if (is.null(wyy) || !nrow(wyy)) {
      wyy <- get("mWyearYear")
      if (is.null(wyy) || !nrow(wyy)) return(out)
      wyy <- chr(wyy); wyy$value <- 1
    }
    wyy <- chr(wyy)
    names(wyy)[names(wyy) == "value"] <- ".wyw"
    x <- dplyr::inner_join(x, wyy[, c("wyear", "year", ".wyw")], by = "year",
                           relationship = "many-to-many")
  } else {
    x$.wyw <- 1
  }
  names(x)[names(x) == spec$region] <- ".reg"
  at <- get("mWeatherRegionAt")
  pw <- get("pWeather")
  ser <- rep(0, nrow(x))
  if (!is.null(at) && nrow(at) && !is.null(pw) && nrow(pw)) {
    at <- chr(at)
    names(at)[names(at) == "region"] <- ".reg"
    pw <- chr(pw)
    names(pw)[names(pw) == "region"] <- "regionp"
    names(pw)[names(pw) == "timeslice"] <- "parent"
    names(pw)[names(pw) == "value"] <- "wval"
    x$.row <- seq_len(nrow(x))
    y <- dplyr::inner_join(x[, c(".row", "weather", ".reg", "year", "timeslice", "wyear")],
                           at[, c("weather", ".reg", "regionp")], by = c("weather", ".reg"),
                           relationship = "many-to-many")
    pc <- get("mTimesliceParentChildE")
    anc <- if (is.null(pc) || !nrow(pc)) {
      data.frame(timeslice = unique(y$timeslice), parent = unique(y$timeslice),
                 stringsAsFactors = FALSE)
    } else {
      data.frame(timeslice = as.character(pc$timeslicep), parent = as.character(pc$timeslice),
                 stringsAsFactors = FALSE)
    }
    y <- dplyr::inner_join(y, anc, by = "timeslice", relationship = "many-to-many")
    by <- intersect(c("weather", "wyear", "regionp", "year", "parent"), names(pw))
    # a key the series leaves empty holds at every member of it
    by <- by[vapply(by, function(k) !anyNA(pw[[k]]), logical(1))]
    y <- dplyr::inner_join(y, pw[, c(by, "wval")], by = by, relationship = "many-to-many")
    if (nrow(y)) {
      s <- tapply(y$wval, y$.row, sum)
      ser[as.integer(names(s))] <- as.numeric(s)
    }
  }
  x$.f <- x$.coef * ser
  # product over the linked series, per row and weather year
  pr <- stats::aggregate(list(.f = x$.f), by = list(.id = x$.id, wyear = x$wyear, .wyw = x$.wyw),
                         FUN = prod)
  # weighted mean over the weather years (one year: the factor itself)
  num <- tapply(pr$.f * pr$.wyw, pr$.id, sum)
  den <- tapply(pr$.wyw, pr$.id, sum)
  f <- as.numeric(num / den)
  out[as.integer(names(num))] <- f
  out
}
