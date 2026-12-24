# Fixture: three solved TOPIA scenarios for the results sheets.
#
# Zone Z3 (provinces R04-R06), one real day per season (96 hourly slices),
# milestones 2030, 2040, 2050 (periods 2026-35, 2036-45, 2046-55), HiGHS. BASE has no
# policy; CO2CAP adds the shipped CO2_CAP lever at interpolation, CO2TAX the
# carbon tax CT_CO2. The builder
# runs this once and caches the result in _build/fixtures/, keyed on this file
# and the package sources.
#
# Objects left behind: `kit`, `mod`, `BASE`, `CO2CAP`, `CO2TAX`.

# sf first: cutting a geoscale without it drops the geometry's sfc class and
# the maps of the cut model fail.
loadNamespace("sf")
create_project(file.path(fixture_dir, "project"))
hor <- newHorizon(intervals = data.frame(start = c(2026, 2036, 2046),
                                          mid = c(2030, 2040, 2050),
                                          end = c(2035, 2045, 2055)),
                  force_BY_interval_to_1_year = FALSE)
kit <- build_topia("Z3", calendar = "d365_h24_1dps", horizon = hor, quiet = TRUE)
mod <- build_topia("Z3", calendar = "d365_h24_1dps", horizon = hor,
                   as = "model", quiet = TRUE)
BASE <- interpolate_model(mod, name = "BASE", ondisk = FALSE)
BASE <- solve_model(BASE, solver = solver_options$mm_highs)
CO2CAP <- interpolate_model(mod, name = "CO2CAP", kit$CO2_CAP, ondisk = FALSE)
CO2CAP <- solve_model(CO2CAP, solver = solver_options$mm_highs)
CO2TAX <- interpolate_model(mod, name = "CO2TAX", kit$CT_CO2, ondisk = FALSE)
CO2TAX <- solve_model(CO2TAX, solver = solver_options$mm_highs)
