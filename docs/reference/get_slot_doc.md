# Retrieve slot details in rd-format

Retrieve slot details in rd-format

## Usage

``` r
get_slot_doc(class_name = "technology", slot_name = "ceff", col_names = TRUE)
```

## Arguments

- class_name:

  character, name of class.

- slot_name:

  character, name of slot to retrieve.

- col_names:

  logical, if columns information should be returned for data.frame
  slots.

## Value

character, roxygen2 formatted string with slot details.

## Examples

``` r
slotNames("technology")
#>  [1] "name"               "desc"               "input"             
#>  [4] "output"             "aux"                "units"             
#>  [7] "group"              "cap2act"            "geff"              
#> [10] "ceff"               "aeff"               "af"                
#> [13] "afs"                "weather"            "fixom"             
#> [16] "varom"              "invcost"            "cluster"           
#> [19] "vintage"            "capacity"           "optimizeRetirement"
#> [22] "fullYear"           "timeframe"          "geoframe"          
#> [25] "region"             "defVal"             "interpolation"     
#> [28] "misc"              
energyRt:::get_slot_doc("technology", "input") |> cat()
#> data.frame. Main commodities input. Main commodities are linked to the process capacity and activity. Their parameters are defined in the `ceff` slot.
#>   \describe{
#>     \item{comm}{character. Name of the input commodity.}
#>     \item{unit}{character. Unit of the input commodity.}
#>     \item{group}{character. Name of input-commodities-group.}
#>     \item{combustion}{numeric. Share of the input burnt, from 0 to 1, for the emissions of its commodity (`emis`). Default 0: an input emits only when declared. Negative where the process removes the emission, as biomass with carbon capture does; net removal in a region needs the emission commodity to have `limtype = "FREE"`.
#> }
#>  }
energyRt:::get_slot_doc("technology", "capacity") |> cat()
#> data.frame. Capacity of the installed technology (in units of capacity).
#>   \describe{
#>     \item{vintage}{character. Vintage label selecting the technology variant this row applies to, NA for every vintage. See the `vintage` slot.}
#>     \item{cluster}{character. Cluster label selecting the technology variant this row applies to, NA for every cluster. See the `cluster` slot.}
#>     \item{region}{character. Region name to apply the parameter, NA for every region.}
#>     \item{year}{integer. Year to apply the parameter, required, values between specified years will be interpolated.}
#>     \item{stock}{numeric. Predefined capacity of the technology in units of capacity, default is 0. This parameter also defines the exogenous capacity retirement (age-based), or exogenous capacity additions, not optimized by the model, and not included in investment costs.
#> }
#>     \item{cap.lo}{numeric. Lower bound on the total capacity (preexisting stock and new installations), ignored if NA.}
#>     \item{cap.up}{numeric. Upper bound on the total capacity (preexisting stock and new installations), ignored if NA.}
#>     \item{cap.fx}{numeric. Fixed total capacity (preexisting stock and new installations), ignored if NA. This parameter overrides `cap.lo` and `cap.up`.}
#>     \item{ncap.lo}{numeric. Lower bound on the new capacity (new installations) per year, ignored if NA.}
#>     \item{ncap.up}{numeric. Upper bound on the new capacity (new installations) per year, ignored if NA.}
#>     \item{ncap.fx}{numeric. Fixed new capacity (new installations) per year, ignored if NA. This parameter overrides `ncap.lo` and `ncap.up`.}
#>     \item{ret.lo}{numeric. Lower bound on the capacity retirement (age-based) per year, ignored if NA.}
#>     \item{ret.up}{numeric. Upper bound on the capacity retirement (age-based) per year, ignored if NA.}
#>     \item{ret.fx}{numeric. Fixed capacity retirement (age-based) per year, ignored if NA. This parameter overrides `ret.lo` and `ret.up`.}
#>  }
energyRt:::get_slot_doc("demand", "demand") |> cat()
#> data.frame. Specification of the demand.
#>   \describe{
#>     \item{region}{character. Name of region for the demand value. NA for every region.}
#>     \item{year}{integer. Year of the demand. NA for every year.}
#>     \item{timeslice}{character. Name of the timeslice for the demand value. NA for every timeslice.}
#>     \item{demand}{numeric. Value of the demand.}
#>     \item{cluster}{character. Cluster label of the row (see `@cluster`), NA for the whole demand.
#> }
#>  }
energyRt:::get_slot_doc("commodity", "agg") |> cat()
#> data.frame. Makes this commodity a weighted sum of others, a total to report, tax or limit (greenhouse gases in CO2 equivalent). Its output is the sum of `agg` times the output of each member: all that is produced or emitted, before any of it is captured or used. The members keep their own balances, and using the aggregate takes nothing from them. The `timeframe` and the `geoframe` must be those of the coarsest member, or coarser: the aggregate is computed at its own level, from the totals of the members there.
#> 
#>   \describe{
#>     \item{cluster}{character. Tier this row applies to, NA for every tier. See the `cluster` slot: grades of one commodity differ in exactly this kind of data (carbon content, heat value), so a row may be shared or per tier.
#> }
#>     \item{comm}{character. Name of a commodity being aggregated.}
#>     \item{unit}{character. Unit of the aggregation coefficient, as a RATE: THIS commodity's unit over the member's, e.g. "kt/t". Members may each be in a different measure (H2 in kg or GWh, CH4 in PJ, NO3 in t), so the denominator varies by row while the numerator must agree with this commodity's `@units$comm`. Reported as declared; nothing is converted.
#> }
#>     \item{agg}{numeric. weight of the commodity in the aggregation, must be set for all aggregated commodities.
#> }
#>  }
```
