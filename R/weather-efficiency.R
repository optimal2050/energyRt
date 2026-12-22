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
  spec <- .WEFF_BASE[[base]]
  if (is.null(spec) || !nrow(d)) return(rep(1, nrow(d)))
  lk <- get(spec$coef)
  if (is.null(lk) || !nrow(lk)) return(rep(1, nrow(d)))
  lk <- as.data.frame(lk, stringsAsFactors = FALSE)
  names(lk)[names(lk) == "value"] <- ".coef"
  .weather_series_factor(get, d, lk, spec$by, spec$region)
}
