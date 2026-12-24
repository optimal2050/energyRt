# Fixture: all of TOPIA, solved once, for the sheets that show system totals.
#
# Eighteen provinces, one real day per season (96 hourly slices), milestones
# 2030, 2040, 2050, the shipped CO2_CAP lever, HiGHS: about two and a half
# minutes. The builder caches the result as it does for `topia`.
#
# Objects left behind: `TOPIA`.

loadNamespace("sf")
create_project(file.path(fixture_dir, "project"))
hor <- newHorizon(intervals = data.frame(start = c(2026, 2036, 2046),
                                          mid = c(2030, 2040, 2050),
                                          end = c(2035, 2045, 2055)),
                  force_BY_interval_to_1_year = FALSE)
kit <- build_topia(calendar = "d365_h24_1dps", horizon = hor, quiet = TRUE)
mod <- build_topia(calendar = "d365_h24_1dps", horizon = hor, as = "model",
                   quiet = TRUE)
TOPIA <- interpolate_model(mod, name = "TOPIA", kit$CO2_CAP, ondisk = FALSE)
TOPIA <- solve_model(TOPIA, solver = solver_options$mm_highs)
rm(hor, kit, mod)
