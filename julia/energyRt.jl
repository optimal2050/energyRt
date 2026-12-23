# energyRt 0.71
# Energy Systems Modeling Toolbox for R
# https://energyRt.org

# Narration tiers, set by energyRt's writer (R/write_jump.R):
#   verbose  -- the phase lines (version, start, solver, objective)
#   verbose2 -- one line per equation as it is declared (190 of them)
verbose = true
verbose2 = true
en_project  = "_EN_PROJECT_"
en_scenario = "_EN_SCENARIO_"
en_sdir     = "_EN_SDIR_"
en_run      = "_EN_RUN_"
en_solver   = "_EN_SOLVER_"
en_options  = "_EN_OPTIONS_"
en_files    = "_EN_FILES_"
en_version  = "_EN_VERSION_"
en_n_par = _EN_N_PAR_
en_n_var = _EN_N_VAR_
en_n_eq = _EN_N_EQ_
say(args...) = verbose && print(args...)
sayln(args...) = verbose && println(args...)

using Dates

using Printf
using ProgressMeter

# --------------------------------------------------------------------------- #
# Narration. Three levels, resolved by energyRt's writer (R/write_jump.R):
#
#   verbose = false            silent
#   verbose = true             the task block, one phase line each, progress bars
#   verbose2 = true            one line per parameter / equation instead of a bar
#
# A JuMP build is minutes of silence otherwise, which reads as a hung process;
# the bar is the only thing that distinguishes slow from stuck. The per-item
# trace stays available at level 2, because the question it answers -- WHICH
# equation is slow -- a bar cannot.
# --------------------------------------------------------------------------- #
en_t0 = time()
en_times = Dict{String,Float64}()     # per item, for the closing summary
en_stages = Vector{Tuple{String,Float64,Float64}}()   # name, secs, rss GB
en_item = Ref("")
en_item_t = Ref(0.0)
en_prog = Ref{Any}(nothing)
en_phase = Ref("")
en_phase_t = Ref(0.0)
en_open = Ref(false)

en_rss_gb() = Sys.maxrss() / 2^30

# Section rules, all ending in the same column: "== <label> ====...".
function en_rule(label)
    verbose || return nothing
    # a section boundary closes whatever phase is still open: a phase with no
    # bar leaves its label line open for its elapsed time, and a rule printed
    # onto it reads "  objective     == solving ===".
    en_end_phase()
    println("== ", label, " ", "="^max(4, 70 - length(label)))
    flush(stdout)
    return nothing
end

function en_task()
    verbose || return nothing
    println()
    en_rule(string("julia: ", en_scenario, " / ", en_run))
    for (k, v) in (("project", en_project), ("scenario", en_sdir),
                   ("run", en_run), ("solver", en_solver),
                   ("options", en_options), ("files", en_files))
        isempty(v) || @printf("  %-9s %s\n", k, v)
    end
    isempty(en_version) ||
        @printf("  %-9s %s\n", "energyRt", en_version)
    @printf("  %-9s %s\n", "julia", string(VERSION))
    @printf("  %-9s %s\n", "started", Dates.format(now(), "HH:MM:SS"))
    println()
    flush(stdout)
    return nothing
end

# One label field, fixed width. The name of an equation family carries its
# whole index signature -- `eqTechGrp2Sng(tech, region, group, commp, year,
# timeslice)` -- which says nothing a progress line needs, so it is cut at
# the bracket; what is left is truncated only if it still does not fit.
en_name(s::AbstractString) = first(split(s, "("))
function en_fit(s::AbstractString, w::Int = 34)
    length(s) <= w ? rpad(s, w) : string(first(s, w - 1), "…")
end

# Close the running phase, then open `name`. `n` arms a progress bar; a phase
# with no count (the variable block, the objective) is one line with its time.
# `stream = true` for a phase whose own output follows (the solver writes
# its log straight to the OS): no label is printed, because the section rule
# above already names it and a line left open would have the solver's first
# line land on it. Its time is reported when the phase closes.
function en_begin_phase(name::String; n::Int = 0, stream::Bool = false)
    en_end_phase()
    en_phase[] = name
    en_phase_t[] = time()
    if verbose && !verbose2 && n > 0
        # `output = stdout`: ProgressMeter writes to stderr by default, and
        # the rules and phase lines go to stdout -- two streams interleave,
        # which put "== building the model ==" after the bars it heads.
        # `barlen` is fixed: left unset the bar takes the terminal's width at
        # each redraw, and a console resized mid-build (Windows redraws the
        # whole line) leaves a collapsed or wrapped bar behind.
        en_prog[] = Progress(n; desc = en_fit("  " * name),
                             barglyphs = BarGlyphs(' ', '⠿',
                                 ['⠁', '⠃', '⠇', '⠧', '⠷'], ' ', ' '),
                             barlen = 20,
                             color = :normal, showspeed = false,
                             output = stdout)
    else
        en_prog[] = nothing
        if verbose && !stream
            @printf("  %-14s", name)
            flush(stdout)
        end
        en_open[] = verbose && !stream
    end
    return nothing
end

function en_end_phase()
    en_flush_item()
    isempty(en_phase[]) && return nothing
    dt = time() - en_phase_t[]
    push!(en_stages, (en_phase[], dt, en_rss_gb()))
    if en_prog[] !== nothing
        finish!(en_prog[])
        en_prog[] = nothing
    elseif verbose
        if en_open[]
            @printf(" %7.2fs\n", dt)
        else
            @printf("  %-14s %7.2fs\n", en_phase[], dt)
        end
        flush(stdout)
    end
    en_phase[] = ""
    return nothing
end

# One item (a parameter, an equation family). `en_begin` closes the previous
# one, which is how a group of declarations sharing a timestamp still reports
# each member: the same shape as the R side's stage lines.
function en_begin(name::String)
    en_flush_item()
    en_item[] = name
    en_item_t[] = time()
    return nothing
end

function en_flush_item()
    isempty(en_item[]) && return nothing
    dt = time() - en_item_t[]
    en_times[en_item[]] = get(en_times, en_item[], 0.0) + dt
    if verbose2
        @printf("  %-54s %7.2fs\n", en_item[], dt)
    elseif en_prog[] !== nothing
        # What was just loaded, in the bar's own label. The field and the bar
        # are both a fixed width, so the bar's left edge stays put and the
        # whole line keeps one length whatever the terminal's width is.
        next!(en_prog[]; desc = en_fit(string("  ", en_phase[], "  ",
                                              en_name(en_item[]))))
    end
    en_item[] = ""
    return nothing
end

# What the build spent its time and memory on. The top items are the point:
# on a large model one equation family or one parameter is usually most of it.
function en_summary(status = "", objective = nothing)
    verbose || return nothing
    en_end_phase()
    println()
    en_rule("summary")
    for (nm, dt, rss) in en_stages
        @printf("  %-22s %8.2fs   %6.2f GB\n", nm, dt, rss)
    end
    top = sort(collect(en_times), by = x -> -x[2])
    n = min(5, length(top))
    if n > 0
        println("  slowest:")
        for i in 1:n
            @printf("    %-50s %7.2fs\n", top[i][1], top[i][2])
        end
    end
    @printf("  %-22s %8.2fs   %6.2f GB peak\n", "total", time() - en_t0,
            en_rss_gb())
    isempty(status) || @printf("  %-22s %s\n", "status", status)
    objective === nothing || @printf("  %-22s %s\n", "objective", objective)
    println()
    return nothing
end

include("inc1.jl")
flog = open("output/log.csv", "w")
println(flog, "parameter,value,time")
println(
    flog,
    "\"model language\",JULIA,\"",
    Dates.format(now(), "yyyy-mm-dd HH:MM:SS"),
    "\"",
)
using JuMP
println(flog, "\"load data\",,\"", Dates.format(now(), "yyyy-mm-dd HH:MM:SS"), "\"")
en_task()
en_rule("building the model")
en_begin_phase("parameters"; n = en_n_par)
include("data.jl")
include("inc2.jl")

# Mappings used as a filter over a whole set, once per constraint row, cost
# O(rows x |set|). Grouping the mapping once makes the iteration sparse, as the
# GAMS `$` restriction these were transliterated from already is.
function _group(mapping, driver, val, key)
    # Order follows `driver`, the set the unindexed filter scanned, so each sum
    # accumulates its terms in the original sequence; floating point addition is
    # not associative.
    order = Dict(x => i for (i, x) in enumerate(driver))
    ix = Dict()
    for item in mapping
        k = length(key) == 1 ? item[key[1]] : Tuple(item[i] for i in key)
        push!(get!(() -> [], ix, k), item[val])
    end
    for (_, v) in ix
        sort!(v, by = x -> order[x])
    end
    return ix
end

mTimesliceFamily_ix = _group(mTimesliceFamily, timeslice, 2, (1,));
mRegionFamily_ix = _group(mRegionFamily, region, 2, (1,));
mTechInpCommSameTimeslice_ix = _group(mTechInpCommSameTimeslice, tech, 1, (2,));
mTechInpCommAgg_ix = _group(mTechInpCommAgg, tech, 1, (2,));
mTechAInpCommSameTimeslice_ix = _group(mTechAInpCommSameTimeslice, tech, 1, (2,));
mTechAInpCommAgg_ix = _group(mTechAInpCommAgg, tech, 1, (2,));
mTechOutCommSameTimeslice_ix = _group(mTechOutCommSameTimeslice, tech, 1, (2,));
mTechOutCommAgg_ix = _group(mTechOutCommAgg, tech, 1, (2,));
mTechAOutCommSameTimeslice_ix = _group(mTechAOutCommSameTimeslice, tech, 1, (2,));
mTechAOutCommAgg_ix = _group(mTechAOutCommAgg, tech, 1, (2,));
mTechInpCommAggTimeslice_ix = _group(mTechInpCommAggTimeslice, timeslice, 3, (1, 2, 4));
mTechAInpCommAggTimeslice_ix = _group(mTechAInpCommAggTimeslice, timeslice, 3, (1, 2, 4));
mTechOutCommAggTimeslice_ix = _group(mTechOutCommAggTimeslice, timeslice, 3, (1, 2, 4));
mTechAOutCommAggTimeslice_ix = _group(mTechAOutCommAggTimeslice, timeslice, 3, (1, 2, 4));
mTechProcAggRegion_ix = _group(mTechProcAggRegion, region, 4, (1, 2, 3));
mStorageProcAggRegion_ix = _group(mStorageProcAggRegion, region, 4, (1, 2, 3));
mTechProcAggTimeslice_ix = _group(mTechProcAggTimeslice, timeslice, 4, (1, 2, 3));

# Indices for the remaining domain-restriction filters; see _group.
mAggregateFactor_ix = _group(mAggregateFactor, comm, 2, (1,));
mCommTimesliceOrParent_ix = _group(mCommTimesliceOrParent, timeslice, 3, (1, 2,));
mCommTimeslice_ix = _group(mCommTimeslice, timeslice, 2, (1,));
mDemComm_ix = _group(mDemComm, dem, 1, (2,));
mDummyExportCost_ix = _group(mDummyExportCost, comm, 1, (2, 3,));
mDummyExport_ix = _group(mDummyExport, timeslice, 4, (1, 2, 3,));
mDummyImportCost_ix = _group(mDummyImportCost, comm, 1, (2, 3,));
mDummyImport_ix = _group(mDummyImport, timeslice, 4, (1, 2, 3,));
mExpComm_ix = _group(mExpComm, expp, 1, (2,));
mExportIrCost_ix = _group(mExportIrCost, trade, 1, (2, 3,));
mExportRowCost_ix = _group(mExportRowCost, expp, 1, (2, 3,));
mImpComm_ix = _group(mImpComm, imp, 1, (2,));
mImportIrCost_ix = _group(mImportIrCost, trade, 1, (2, 3,));
mImportRowCost_ix = _group(mImportRowCost, imp, 1, (2, 3,));
mStorageAInpCommAggTimeslice_ix = _group(mStorageAInpCommAggTimeslice, timeslice, 3, (1, 2, 4,));
mStorageAInpCommAgg_ix = _group(mStorageAInpCommAgg, stg, 1, (2,));
mStorageAInpCommSameTimeslice_ix = _group(mStorageAInpCommSameTimeslice, stg, 1, (2,));
mStorageAOutCommAggTimeslice_ix = _group(mStorageAOutCommAggTimeslice, timeslice, 3, (1, 2, 4,));
mStorageAOutCommAgg_ix = _group(mStorageAOutCommAgg, stg, 1, (2,));
mStorageAOutCommSameTimeslice_ix = _group(mStorageAOutCommSameTimeslice, stg, 1, (2,));
mStorageEac_ix = _group(mStorageEac, stg, 1, (2, 3,));
mStorageFixom_ix = _group(mStorageFixom, stg, 1, (2, 3,));
mStorageInpCommAggTimeslice_ix = _group(mStorageInpCommAggTimeslice, timeslice, 3, (1, 2, 4,));
mStorageInpCommAgg_ix = _group(mStorageInpCommAgg, stg, 1, (2,));
mStorageInpCommSameTimeslice_ix = _group(mStorageInpCommSameTimeslice, stg, 1, (2,));
mStorageInpComm_ix = _group(mStorageInpComm, comm, 2, (1,));
mStorageOutCommAggTimeslice_ix = _group(mStorageOutCommAggTimeslice, timeslice, 3, (1, 2, 4,));
mStorageOutCommAgg_ix = _group(mStorageOutCommAgg, stg, 1, (2,));
mStorageOutCommSameTimeslice_ix = _group(mStorageOutCommSameTimeslice, stg, 1, (2,));
mStorageOutComm_ix = _group(mStorageOutComm, comm, 2, (1,));
mStorageRetCost_ix = _group(mStorageRetCost, stg, 1, (2, 3,));
mStorageStgComm_ix = _group(mStorageStgComm, comm, 2, (1,));
mStorageVarom_ix = _group(mStorageVarom, stg, 1, (2, 3,));
mStorageShortCost_ix = _group(mStorageShortCost, stg, 1, (2, 3,));
# tiers per (stg, comm, region, year): `_group` lists a tier once per timeslice
meqStorageTarget_ix = Dict(k => unique(v) for (k, v) in _group(meqStorageTarget, tier, 2, (1, 3, 4, 5,)));
meqStorageTargetS_ix = _group(meqStorageTarget, timeslice, 6, (1, 2, 3, 4, 5,));
mSubCost_ix = _group(mSubCost, levy, 1, (2, 3,));
mTaxCost_ix = _group(mTaxCost, levy, 1, (2, 3,));
mTechEac_ix = _group(mTechEac, tech, 1, (2, 3,));
mTechFixom_ix = _group(mTechFixom, tech, 1, (2, 3,));
mTechGroupComm_ix = _group(mTechGroupComm, comm, 3, (1, 2,));
mTechInpComm_ix0_1 = _group(mTechInpComm, tech, 1, (2,));
mTechInpComm_ix1_0 = _group(mTechInpComm, comm, 2, (1,));
mTechOutComm_ix = _group(mTechOutComm, comm, 2, (1,));
mTechRetCost_ix = _group(mTechRetCost, tech, 1, (2, 3,));
mTechTimeslice_ix = _group(mTechTimeslice, timeslice, 2, (1,));
mTechVarom_ix = _group(mTechVarom, tech, 1, (2, 3,));
mTimesliceParentChildE_ix = _group(mTimesliceParentChildE, timeslice, 2, (1,));
# the slice and its ancestors: a weather is read at the level it is given
mTimesliceAncestorE_ix = _group(mTimesliceParentChildE, timeslice, 1, (2,));
mTradeComm_ix = _group(mTradeComm, comm, 2, (1,));
mTradeEac_ix = _group(mTradeEac, trade, 1, (2, 3,));
mTradeFixom_ix = _group(mTradeFixom, trade, 1, (2, 3,));
mTradeIrCdst2Ainp_ix = _group(mTradeIrCdst2Ainp, region, 3, (1, 2, 4, 5, 6,));
mTradeIrCdst2Aout_ix = _group(mTradeIrCdst2Aout, region, 3, (1, 2, 4, 5, 6,));
mTradeIrCsrc2Ainp_ix = _group(mTradeIrCsrc2Ainp, region, 4, (1, 2, 3, 5, 6,));
mTradeIrCsrc2Aout_ix = _group(mTradeIrCsrc2Aout, region, 4, (1, 2, 3, 5, 6,));
mTradeRetCost_ix = _group(mTradeRetCost, trade, 1, (2, 3,));
mTradeRoutes_ix1_02 = _group(mTradeRoutes, region, 2, (1, 3,));
mTradeRoutes_ix2_01 = _group(mTradeRoutes, region, 3, (1, 2,));
mTradeTimeslice_ix = _group(mTradeTimeslice, timeslice, 2, (1,));
mvStorageOut_ix = _group(mvStorageOut, comm, 2, (1, 3, 4, 5,));
mvStorageRetiredNewCap_ix = _group(mvStorageRetiredNewCap, year, 3, (1, 2, 4,));
mvSupCost_ix = _group(mvSupCost, sup, 1, (2, 3,));
mvTechAInp_ix = _group(mvTechAInp, comm, 2, (1, 3, 4, 5,));
mvTechAOut_ix = _group(mvTechAOut, comm, 2, (1, 3, 4, 5,));
mvTechAInp_ix3 = Dict(); for (t, c, r, y, s) in mvTechAInp; push!(get!(() -> [], mvTechAInp_ix3, (t, r, y)), (c, s)); end
mvTechAOut_ix3 = Dict(); for (t, c, r, y, s) in mvTechAOut; push!(get!(() -> [], mvTechAOut_ix3, (t, r, y)), (c, s)); end
mvTechRetiredNewCap_ix2_013 = _group(mvTechRetiredNewCap, year, 3, (1, 2, 4,));
mvTechRetiredNewCap_ix3_012 = _group(mvTechRetiredNewCap, year, 4, (1, 2, 3,));
mvTotalCost_ix = _group(mvTotalCost, year, 2, (1,));



# A weather-dependent process carries one weather variate, or a handful; the
# `weather` set reaches thousands on models with per-cluster profiles. The
# equations below transliterate a GAMS `$` domain restriction, which GAMS
# iterates sparsely, so evaluating it as a filter over the whole set makes
# constraint construction O(rows x |weather|). Grouping each mapping once
# restores sparse iteration.
function _weather_index(mapping)
    # Order follows `weather` iteration order, the one the unindexed filter
    # produced, so each product keeps its factors in their original sequence;
    # floating point multiplication is not associative.
    order = Dict(w => i for (i, w) in enumerate(weather))
    ix = Dict()
    for item in mapping
        key = length(item) == 2 ? item[2] : Tuple(item[2:end])
        push!(get!(() -> [], ix, key), item[1])
    end
    for (_, v) in ix
        sort!(v, by = w -> order[w])
    end
    return ix
end

# The weather product of a coefficient linked through `ix` at `key`: each
# linked series, times its coefficient, read at the region and the nearest
# ancestor timeslice that hold it; 1 when nothing is linked.
function _weather_prod(ix, key, coef, coefdef, wy, r, y, s)
    k = key isa Tuple ? key : (key,)
    prod(
        (haskey(coef, (w, k...)) ? coef[(w, k...)] : coefdef) *
        sum(
            sum((haskey(pWeather, (w, wy, rw, y, sw)) ? pWeather[(w, wy, rw, y, sw)] : pWeatherDef)
                for sw in get(mTimesliceAncestorE_ix, s, ()); init = 0)
            for rw in get(mWeatherRegionAt_ix, (w, r), ()); init = 0)
        for w in get(ix, key, ()); init = 1)
end

# (weather, region) -> the region whose pWeather series to read. `_group`
# rather than `_weather_index`: that helper keys on everything AFTER the
# weather name and emits the weather, which is the wrong way round here.
mWeatherRegionAt_ix = _group(mWeatherRegionAt, region, 3, (1, 2,));

mTechWeatherAfLo_ix = _weather_index(mTechWeatherAfLo);
mTechWeatherAfUp_ix = _weather_index(mTechWeatherAfUp);
mTechWeatherAfsLo_ix = _weather_index(mTechWeatherAfsLo);
mTechWeatherAfsUp_ix = _weather_index(mTechWeatherAfsUp);
mTradeWeatherAfLo_ix = _weather_index(mTradeWeatherAfLo);
mTradeWeatherAfUp_ix = _weather_index(mTradeWeatherAfUp);
mTradeWeatherAfsLo_ix = _weather_index(mTradeWeatherAfsLo);
mTradeWeatherAfsUp_ix = _weather_index(mTradeWeatherAfsUp);
mTechWeatherAfcLo_ix = _weather_index(mTechWeatherAfcLo);
mTechWeatherAfcUp_ix = _weather_index(mTechWeatherAfcUp);
mSupWeatherLo_ix = _weather_index(mSupWeatherLo);
mSupWeatherUp_ix = _weather_index(mSupWeatherUp);
mImpWeatherLo_ix = _weather_index(mImpWeatherLo);
mImpWeatherUp_ix = _weather_index(mImpWeatherUp);
mExpWeatherLo_ix = _weather_index(mExpWeatherLo);
mExpWeatherUp_ix = _weather_index(mExpWeatherUp);
mDemWeather_ix = _weather_index(mDemWeather);
mTechWeatherCinp2use_ix = _weather_index(mTechWeatherCinp2use);
mTradeWeatherIrEff_ix = _weather_index(mTradeWeatherIrEff);
mStorageWeatherStgEff_ix = _weather_index(mStorageWeatherStgEff);
mStorageWeatherOutEff_ix = _weather_index(mStorageWeatherOutEff);
mStorageWeatherInpEff_ix = _weather_index(mStorageWeatherInpEff);
mTechWeatherGinp2use_ix = _weather_index(mTechWeatherGinp2use);
mTechWeatherCinp2ginp_ix = _weather_index(mTechWeatherCinp2ginp);
mTechWeatherCact2cout_ix = _weather_index(mTechWeatherCact2cout);
mTechWeatherUse2cact_ix = _weather_index(mTechWeatherUse2cact);
mStorageWeatherAfLo_ix = _weather_index(mStorageWeatherAfLo);
mStorageWeatherAfUp_ix = _weather_index(mStorageWeatherAfUp);
mStorageWeatherInpAfLo_ix = _weather_index(mStorageWeatherInpAfLo);
mStorageWeatherInpAfUp_ix = _weather_index(mStorageWeatherInpAfUp);
mStorageWeatherOutAfLo_ix = _weather_index(mStorageWeatherOutAfLo);
mStorageWeatherOutAfUp_ix = _weather_index(mStorageWeatherOutAfUp);

model = Model();
en_begin_phase("variables"; n = en_n_var)
en_begin("vTechInv")
@variable(model, vTechInv[mTechInv]);
en_begin("vTechEac")
@variable(model, vTechEac[mTechEac]);
en_begin("vTechRetCost")
@variable(model, vTechRetCost[mTechRetCost]);
en_begin("vTechFixom")
@variable(model, vTechFixom[mTechFixom]);
en_begin("vTechVarom")
@variable(model, vTechVarom[mTechVarom]);
en_begin("vSupCost")
@variable(model, vSupCost[mvSupCost]);
en_begin("vEmsFuelTot")
@variable(model, vEmsFuelTot[mEmsFuelTot, wyear]);
en_begin("vBalance")
@variable(model, vBalance[mvBalance, wyear]);
en_begin("vTotalCost")
@variable(model, vTotalCost[mvTotalCost]);
en_begin("vObjective")
@variable(model, vObjective);
en_begin("vTaxCost")
@variable(model, vTaxCost[mTaxCost]);
en_begin("vSubsCost")
@variable(model, vSubsCost[mSubCost]);
en_begin("vAggOutTot")
@variable(model, vAggOutTot[mAggOut, wyear]);
en_begin("vDummyImportCost")
@variable(model, vDummyImportCost[mDummyImportCost]);
en_begin("vDummyExportCost")
@variable(model, vDummyExportCost[mDummyExportCost]);
en_begin("vStorageFixom")
@variable(model, vStorageFixom[mStorageFixom]);
en_begin("vStorageVarom")
@variable(model, vStorageVarom[mStorageVarom]);
en_begin("vStorageShortCost")
@variable(model, vStorageShortCost[mStorageShortCost]);
en_begin("vTradeEac")
@variable(model, vTradeEac[mTradeEac]);
en_begin("vTradeFixom")
@variable(model, vTradeFixom[mTradeFixom]);
en_begin("vImportIrCost")
@variable(model, vImportIrCost[mImportIrCost]);
en_begin("vExportIrCost")
@variable(model, vExportIrCost[mExportIrCost]);
en_begin("vImportRowCost")
@variable(model, vImportRowCost[mImportRowCost]);
en_begin("vExportRowCost")
@variable(model, vExportRowCost[mExportRowCost]);
en_begin("vTechNewCap")
@variable(model, vTechNewCap[mTechNew] >= 0);
en_begin("vTechStockCap")
@variable(model, vTechStockCap[mTechSpan] >= 0);
en_begin("vTechStockPhaseOut")
@variable(model, vTechStockPhaseOut[mvTechPhaseOut] >= 0);
en_begin("vTechRetiredStock")
@variable(model, vTechRetiredStock[mvTechRetiredStock] >= 0);
en_begin("vTechRetiredNewCap")
@variable(model, vTechRetiredNewCap[mvTechRetiredNewCap] >= 0);
en_begin("vTechPhaseOut")
@variable(model, vTechPhaseOut[mvTechPhaseOut] >= 0);
en_begin("vStoragePhaseOut")
@variable(model, vStoragePhaseOut[mvStoragePhaseOut] >= 0);
en_begin("vStorageStockPhaseOut")
@variable(model, vStorageStockPhaseOut[mvStoragePhaseOut] >= 0);
en_begin("vStorageOutStockCap")
@variable(model, vStorageOutStockCap[mStorageOutCap] >= 0);
en_begin("vStorageOutRetiredStock")
@variable(model, vStorageOutRetiredStock[mvStorageRetiredStock] >= 0);
en_begin("vStorageOutRetiredNewCap")
@variable(model, vStorageOutRetiredNewCap[mvStorageRetiredNewCap] >= 0);
en_begin("vStorageInpStockCap")
@variable(model, vStorageInpStockCap[mStorageInpCap] >= 0);
en_begin("vStorageInpRetiredStock")
@variable(model, vStorageInpRetiredStock[mvStorageRetiredStock] >= 0);
en_begin("vStorageInpRetiredNewCap")
@variable(model, vStorageInpRetiredNewCap[mvStorageRetiredNewCap] >= 0);
en_begin("vStorageStgStockCap")
@variable(model, vStorageStgStockCap[mStorageStgCap] >= 0);
en_begin("vStorageStgRetiredStock")
@variable(model, vStorageStgRetiredStock[mvStorageRetiredStock] >= 0);
en_begin("vStorageStgRetiredNewCap")
@variable(model, vStorageStgRetiredNewCap[mvStorageRetiredNewCap] >= 0);
en_begin("vStorageRetCost")
@variable(model, vStorageRetCost[mStorageRetCost]);
en_begin("vTradeStockCap")
@variable(model, vTradeStockCap[mTradeSpan] >= 0);
en_begin("vTradePhaseOut")
@variable(model, vTradePhaseOut[mvTradePhaseOut] >= 0);
en_begin("vTradeStockPhaseOut")
@variable(model, vTradeStockPhaseOut[mvTradePhaseOut] >= 0);
en_begin("vTradeRetiredStock")
@variable(model, vTradeRetiredStock[mvTradeRetiredStock] >= 0);
en_begin("vTradeRetiredNewCap")
@variable(model, vTradeRetiredNewCap[mvTradeRetiredNewCap] >= 0);
en_begin("vTradeRetCost")
@variable(model, vTradeRetCost[mTradeRetCost]);
en_begin("vTechCap")
@variable(model, vTechCap[mTechSpan] >= 0);
en_begin("vTechAct")
@variable(model, vTechAct[mvTechAct, wyear] >= 0);
en_begin("vTechInp")
@variable(model, vTechInp[mvTechInp, wyear] >= 0);
en_begin("vTechOut")
@variable(model, vTechOut[mvTechOut, wyear] >= 0);
en_begin("vTechAInp")
@variable(model, vTechAInp[mvTechAInp, wyear] >= 0);
en_begin("vTechAOut")
@variable(model, vTechAOut[mvTechAOut, wyear] >= 0);
en_begin("vSupOut")
@variable(model, vSupOut[mSupAva, wyear] >= 0);
en_begin("vSupReserve")
@variable(model, vSupReserve[mvSupReserve] >= 0);
en_begin("vDemInp")
@variable(model, vDemInp[mvDemInp, wyear] >= 0);
en_begin("vOutTot")
@variable(model, vOutTot[mvOutTot, wyear]);
en_begin("vInpTot")
@variable(model, vInpTot[mvInpTot, wyear] >= 0);
# [agg-rewrite] vInp2Lo/vOut2Lo retired (up-aggregation in eqInpTot/eqOutTot)
en_begin("vSupOutTot")
@variable(model, vSupOutTot[mSupOutTot, wyear] >= 0);
en_begin("vTechInpTot")
@variable(model, vTechInpTot[mTechInpTot, wyear] >= 0);
en_begin("vTechOutTot")
@variable(model, vTechOutTot[mTechOutTot, wyear] >= 0);
en_begin("vStorageInpTot")
@variable(model, vStorageInpTot[mStorageInpTot, wyear] >= 0);
en_begin("vStorageOutTot")
@variable(model, vStorageOutTot[mStorageOutTot, wyear] >= 0);
en_begin("vStorageAInp")
@variable(model, vStorageAInp[mvStorageAInp, wyear] >= 0);
en_begin("vStorageAOut")
@variable(model, vStorageAOut[mvStorageAOut, wyear] >= 0);
en_begin("vDummyImport")
@variable(model, vDummyImport[mDummyImport, wyear] >= 0);
en_begin("vDummyExport")
@variable(model, vDummyExport[mDummyExport, wyear] >= 0);
en_begin("vStorageInp")
@variable(model, vStorageInp[mvStorageInp, wyear] >= 0);
en_begin("vStorageOut")
@variable(model, vStorageOut[mvStorageOut, wyear] >= 0);
en_begin("vStorageLevel")
@variable(model, vStorageLevel[mvStorageLevel, wyear] >= 0);
en_begin("vStorageShort")
@variable(model, vStorageShort[meqStorageTarget, wyear] >= 0);
en_begin("vStorageInv")
@variable(model, vStorageInv[mStorageNew] >= 0);
en_begin("vStorageEac")
@variable(model, vStorageEac[mStorageEac] >= 0);
en_begin("vStorageOutCap")
@variable(model, vStorageOutCap[mStorageOutCap] >= 0);
en_begin("vStorageStgCap")
@variable(model, vStorageStgCap[mStorageStgCap] >= 0);
en_begin("vStorageInpCap")
@variable(model, vStorageInpCap[mStorageInpCap] >= 0);
en_begin("vStorageInpNewCap")
@variable(model, vStorageInpNewCap[mStorageInpNew] >= 0);
en_begin("vStorageStgNewCap")
@variable(model, vStorageStgNewCap[mStorageStgNew] >= 0);
en_begin("vStorageOutNewCap")
@variable(model, vStorageOutNewCap[mStorageOutNew] >= 0);
en_begin("vImportTot")
@variable(model, vImportTot[mImport, wyear] >= 0);
en_begin("vExportTot")
@variable(model, vExportTot[mExport, wyear] >= 0);
en_begin("vTradeIr")
@variable(model, vTradeIr[mvTradeIr, wyear] >= 0);
en_begin("vTradeIrAInp")
@variable(model, vTradeIrAInp[mvTradeIrAInp, wyear] >= 0);
en_begin("vTradeIrAInpTot")
@variable(model, vTradeIrAInpTot[mvTradeIrAInpTot, wyear] >= 0);
en_begin("vTradeIrAOut")
@variable(model, vTradeIrAOut[mvTradeIrAOut, wyear] >= 0);
en_begin("vTradeIrAOutTot")
@variable(model, vTradeIrAOutTot[mvTradeIrAOutTot, wyear] >= 0);
en_begin("vExportRowCum")
@variable(model, vExportRowCum[mExpComm] >= 0);
en_begin("vExportRow")
@variable(model, vExportRow[mExportRow, wyear] >= 0);
en_begin("vImportRowCum")
@variable(model, vImportRowCum[mImpComm] >= 0);
en_begin("vImportRow")
@variable(model, vImportRow[mImportRow, wyear] >= 0);
en_begin("vTradeCap")
@variable(model, vTradeCap[mTradeSpan] >= 0);
en_begin("vTradeInv")
@variable(model, vTradeInv[mTradeEac] >= 0);
en_begin("vTradeNewCap")
@variable(model, vTradeNewCap[mTradeNew] >= 0);
# a user cost term may be NEGATIVE (a subsidy), and eqTotalUserCosts is an equality -- bounding this at 0 made such a model infeasible
en_begin("vTotalUserCosts")
@variable(model, vTotalUserCosts[mvTotalUserCosts]);
# eqTechSng2Sng(tech, region, comm, commp, year, timeslice)$meqTechSng2Sng(tech, region, comm, commp, year, timeslice)
en_begin_phase("constraints"; n = en_n_eq)
en_begin("eqTechSng2Sng(tech, region, comm, commp, year, timeslice)")
@constraint(
    model,
    [(t, r, c, cp, y, s) in meqTechSng2Sng, wy in wyear; (wy, y) in mWyearYear],
    (
        if (t, c, r, y, s) in mvTechInp
            vTechInp[(t, c, r, y, s), wy] * (
                if haskey(pTechCinp2use, (t, c, r, y, s))
                    pTechCinp2use[(t, c, r, y, s)]
                else
                    pTechCinp2useDef
                end * _weather_prod(mTechWeatherCinp2use_ix, (t, c), pTechWeatherCinp2use, pTechWeatherCinp2useDef, wy, r, y, s)
            )
        else
            0
        end
    ) +
    sum(
        vTechInp[(t, c, rp, y, s), wy] * (
            if haskey(pTechCinp2use, (t, c, r, y, s))
                pTechCinp2use[(t, c, r, y, s)]
            else
                pTechCinp2useDef
            end * _weather_prod(mTechWeatherCinp2use_ix, (t, c), pTechWeatherCinp2use, pTechWeatherCinp2useDef, wy, r, y, s)
        ) for rp in get(mTechProcAggRegion_ix, (t, c, r), ())
    ) +
    sum(
        (
            if haskey(pTimesliceAgg, (y, s, sp))
                pTimesliceAgg[(y, s, sp)]
            else
                pTimesliceAggDef
            end
        ) * vTechInp[(t, c, r, y, sp), wy] * (
            if haskey(pTechCinp2use, (t, c, r, y, s))
                pTechCinp2use[(t, c, r, y, s)]
            else
                pTechCinp2useDef
            end * _weather_prod(mTechWeatherCinp2use_ix, (t, c), pTechWeatherCinp2use, pTechWeatherCinp2useDef, wy, r, y, s)
        ) for sp in get(mTechProcAggTimeslice_ix, (t, c, s), ())
    ) ==
    (vTechOut[(t, cp, r, y, s), wy]) / (
        (
            if haskey(pTechUse2cact, (t, cp, r, y, s))
                pTechUse2cact[(t, cp, r, y, s)]
            else
                pTechUse2cactDef
            end * _weather_prod(mTechWeatherUse2cact_ix, (t, cp), pTechWeatherUse2cact, pTechWeatherUse2cactDef, wy, r, y, s)
        ) * (
            if haskey(pTechCact2cout, (t, cp, r, y, s))
                pTechCact2cout[(t, cp, r, y, s)]
            else
                pTechCact2coutDef
            end * _weather_prod(mTechWeatherCact2cout_ix, (t, cp), pTechWeatherCact2cout, pTechWeatherCact2coutDef, wy, r, y, s)
        )
    )
);
en_flush_item()
# eqTechGrp2Sng(tech, region, group, commp, year, timeslice)$meqTechGrp2Sng(tech, region, group, commp, year, timeslice)
en_begin("eqTechGrp2Sng(tech, region, group, commp, year, timeslice)")
@constraint(
    model,
    [(t, r, g, cp, y, s) in meqTechGrp2Sng, wy in wyear; (wy, y) in mWyearYear],
    (
        if haskey(pTechGinp2use, (t, g, r, y, s))
            pTechGinp2use[(t, g, r, y, s)]
        else
            pTechGinp2useDef
        end * _weather_prod(mTechWeatherGinp2use_ix, (t, g), pTechWeatherGinp2use, pTechWeatherGinp2useDef, wy, r, y, s)
    ) * sum(
        (
            if (t, c, r, y, s) in mvTechInp
                (
                    vTechInp[(t, c, r, y, s), wy] * (
                        if haskey(pTechCinp2ginp, (t, c, r, y, s))
                            pTechCinp2ginp[(t, c, r, y, s)]
                        else
                            pTechCinp2ginpDef
                        end * _weather_prod(mTechWeatherCinp2ginp_ix, (t, c), pTechWeatherCinp2ginp, pTechWeatherCinp2ginpDef, wy, r, y, s)
                    )
                )
            else
                0
            end
        ) +
        sum(
            vTechInp[(t, c, rp, y, s), wy] * (
                if haskey(pTechCinp2ginp, (t, c, r, y, s))
                    pTechCinp2ginp[(t, c, r, y, s)]
                else
                    pTechCinp2ginpDef
                end * _weather_prod(mTechWeatherCinp2ginp_ix, (t, c), pTechWeatherCinp2ginp, pTechWeatherCinp2ginpDef, wy, r, y, s)
            ) for rp in get(mTechProcAggRegion_ix, (t, c, r), ())
        ) +
        sum(
            (
                if haskey(pTimesliceAgg, (y, s, sp))
                    pTimesliceAgg[(y, s, sp)]
                else
                    pTimesliceAggDef
                end
            ) * vTechInp[(t, c, r, y, sp), wy] * (
                if haskey(pTechCinp2ginp, (t, c, r, y, s))
                    pTechCinp2ginp[(t, c, r, y, s)]
                else
                    pTechCinp2ginpDef
                end * _weather_prod(mTechWeatherCinp2ginp_ix, (t, c), pTechWeatherCinp2ginp, pTechWeatherCinp2ginpDef, wy, r, y, s)
            ) for sp in get(mTechProcAggTimeslice_ix, (t, c, s), ())
        ) for c in get(mTechGroupComm_ix, (t, g), ())
    ) ==
    (vTechOut[(t, cp, r, y, s), wy]) / (
        (
            if haskey(pTechUse2cact, (t, cp, r, y, s))
                pTechUse2cact[(t, cp, r, y, s)]
            else
                pTechUse2cactDef
            end * _weather_prod(mTechWeatherUse2cact_ix, (t, cp), pTechWeatherUse2cact, pTechWeatherUse2cactDef, wy, r, y, s)
        ) * (
            if haskey(pTechCact2cout, (t, cp, r, y, s))
                pTechCact2cout[(t, cp, r, y, s)]
            else
                pTechCact2coutDef
            end * _weather_prod(mTechWeatherCact2cout_ix, (t, cp), pTechWeatherCact2cout, pTechWeatherCact2coutDef, wy, r, y, s)
        )
    )
);
en_flush_item()
# eqTechSng2Grp(tech, region, comm, groupp, year, timeslice)$meqTechSng2Grp(tech, region, comm, groupp, year, timeslice)
en_begin("eqTechSng2Grp(tech, region, comm, groupp, year, timeslice)")
@constraint(
    model,
    [(t, r, c, gp, y, s) in meqTechSng2Grp, wy in wyear; (wy, y) in mWyearYear],
    vTechInp[(t, c, r, y, s), wy] * (
        if haskey(pTechCinp2use, (t, c, r, y, s))
            pTechCinp2use[(t, c, r, y, s)]
        else
            pTechCinp2useDef
        end * _weather_prod(mTechWeatherCinp2use_ix, (t, c), pTechWeatherCinp2use, pTechWeatherCinp2useDef, wy, r, y, s)
    ) == sum(
        (
            if (t, cp, r, y, s) in mvTechOut
                (
                    (vTechOut[(t, cp, r, y, s), wy]) / (
                        (
                            if haskey(pTechUse2cact, (t, cp, r, y, s))
                                pTechUse2cact[(t, cp, r, y, s)]
                            else
                                pTechUse2cactDef
                            end * _weather_prod(mTechWeatherUse2cact_ix, (t, cp), pTechWeatherUse2cact, pTechWeatherUse2cactDef, wy, r, y, s)
                        ) * (
                            if haskey(pTechCact2cout, (t, cp, r, y, s))
                                pTechCact2cout[(t, cp, r, y, s)]
                            else
                                pTechCact2coutDef
                            end * _weather_prod(mTechWeatherCact2cout_ix, (t, cp), pTechWeatherCact2cout, pTechWeatherCact2coutDef, wy, r, y, s)
                        )
                    )
                )
            else
                0
            end
        ) for cp in get(mTechGroupComm_ix, (t, gp), ())
    )
);
en_flush_item()
# eqTechGrp2Grp(tech, region, group, groupp, year, timeslice)$meqTechGrp2Grp(tech, region, group, groupp, year, timeslice)
en_begin("eqTechGrp2Grp(tech, region, group, groupp, year, timeslice)")
@constraint(
    model,
    [(t, r, g, gp, y, s) in meqTechGrp2Grp, wy in wyear; (wy, y) in mWyearYear],
    (
        if haskey(pTechGinp2use, (t, g, r, y, s))
            pTechGinp2use[(t, g, r, y, s)]
        else
            pTechGinp2useDef
        end * _weather_prod(mTechWeatherGinp2use_ix, (t, g), pTechWeatherGinp2use, pTechWeatherGinp2useDef, wy, r, y, s)
    ) * sum(
        (
            if (t, c, r, y, s) in mvTechInp
                (
                    vTechInp[(t, c, r, y, s), wy] * (
                        if haskey(pTechCinp2ginp, (t, c, r, y, s))
                            pTechCinp2ginp[(t, c, r, y, s)]
                        else
                            pTechCinp2ginpDef
                        end * _weather_prod(mTechWeatherCinp2ginp_ix, (t, c), pTechWeatherCinp2ginp, pTechWeatherCinp2ginpDef, wy, r, y, s)
                    )
                )
            else
                0
            end
        ) +
        sum(
            vTechInp[(t, c, rp, y, s), wy] * (
                if haskey(pTechCinp2ginp, (t, c, r, y, s))
                    pTechCinp2ginp[(t, c, r, y, s)]
                else
                    pTechCinp2ginpDef
                end * _weather_prod(mTechWeatherCinp2ginp_ix, (t, c), pTechWeatherCinp2ginp, pTechWeatherCinp2ginpDef, wy, r, y, s)
            ) for rp in get(mTechProcAggRegion_ix, (t, c, r), ())
        ) +
        sum(
            (
                if haskey(pTimesliceAgg, (y, s, sp))
                    pTimesliceAgg[(y, s, sp)]
                else
                    pTimesliceAggDef
                end
            ) * vTechInp[(t, c, r, y, sp), wy] * (
                if haskey(pTechCinp2ginp, (t, c, r, y, s))
                    pTechCinp2ginp[(t, c, r, y, s)]
                else
                    pTechCinp2ginpDef
                end * _weather_prod(mTechWeatherCinp2ginp_ix, (t, c), pTechWeatherCinp2ginp, pTechWeatherCinp2ginpDef, wy, r, y, s)
            ) for sp in get(mTechProcAggTimeslice_ix, (t, c, s), ())
        ) for c in get(mTechGroupComm_ix, (t, g), ())
    ) == sum(
        (
            if (t, cp, r, y, s) in mvTechOut
                (
                    (vTechOut[(t, cp, r, y, s), wy]) / (
                        (
                            if haskey(pTechUse2cact, (t, cp, r, y, s))
                                pTechUse2cact[(t, cp, r, y, s)]
                            else
                                pTechUse2cactDef
                            end * _weather_prod(mTechWeatherUse2cact_ix, (t, cp), pTechWeatherUse2cact, pTechWeatherUse2cactDef, wy, r, y, s)
                        ) * (
                            if haskey(pTechCact2cout, (t, cp, r, y, s))
                                pTechCact2cout[(t, cp, r, y, s)]
                            else
                                pTechCact2coutDef
                            end * _weather_prod(mTechWeatherCact2cout_ix, (t, cp), pTechWeatherCact2cout, pTechWeatherCact2coutDef, wy, r, y, s)
                        )
                    )
                )
            else
                0
            end
        ) for cp in get(mTechGroupComm_ix, (t, gp), ())
    )
);
en_flush_item()
# eqTechShareInpLo(tech, region, group, comm, year, timeslice)$meqTechShareInpLo(tech, region, group, comm, year, timeslice)
en_begin("eqTechShareInpLo(tech, region, group, comm, year, timeslice)")
@constraint(
    model,
    [(t, r, g, c, y, s) in meqTechShareInpLo, wy in wyear; (wy, y) in mWyearYear],
    (
        if (t, c, r, y, s) in mvTechInp
            vTechInp[(t, c, r, y, s), wy]
        else
            0
        end
    ) +
    sum(vTechInp[(t, c, rp, y, s), wy] for rp in get(mTechProcAggRegion_ix, (t, c, r), ())) +
    sum(
        (
            if haskey(pTimesliceAgg, (y, s, sp))
                pTimesliceAgg[(y, s, sp)]
            else
                pTimesliceAggDef
            end
        ) * vTechInp[(t, c, r, y, sp), wy]
        for sp in get(mTechProcAggTimeslice_ix, (t, c, s), ())
    ) >=
    (
        if haskey(pTechShareLo, (t, c, r, y, s))
            pTechShareLo[(t, c, r, y, s)]
        else
            pTechShareLoDef
        end
    ) * sum(
        (
        if (t, cp, r, y, s) in mvTechInp
            vTechInp[(t, cp, r, y, s), wy]
        else
            0
        end
    ) +
    sum(vTechInp[(t, cp, rp, y, s), wy] for rp in get(mTechProcAggRegion_ix, (t, cp, r), ())) +
    sum(
        (
            if haskey(pTimesliceAgg, (y, s, sp))
                pTimesliceAgg[(y, s, sp)]
            else
                pTimesliceAggDef
            end
        ) * vTechInp[(t, cp, r, y, sp), wy]
        for sp in get(mTechProcAggTimeslice_ix, (t, cp, s), ())
    ) for cp in get(mTechGroupComm_ix, (t, g), ())
    )
);
en_begin("eqTechShareInpFx(tech, region, group, comm, year, timeslice)")
@constraint(
    model,
    [(t, r, g, c, y, s) in meqTechShareInpFx, wy in wyear; (wy, y) in mWyearYear],
    (
        if (t, c, r, y, s) in mvTechInp
            vTechInp[(t, c, r, y, s), wy]
        else
            0
        end
    ) +
    sum(vTechInp[(t, c, rp, y, s), wy] for rp in get(mTechProcAggRegion_ix, (t, c, r), ())) +
    sum(
        (
            if haskey(pTimesliceAgg, (y, s, sp))
                pTimesliceAgg[(y, s, sp)]
            else
                pTimesliceAggDef
            end
        ) * vTechInp[(t, c, r, y, sp), wy]
        for sp in get(mTechProcAggTimeslice_ix, (t, c, s), ())
    ) ==
    (
        if haskey(pTechShareLo, (t, c, r, y, s))
            pTechShareLo[(t, c, r, y, s)]
        else
            pTechShareLoDef
        end
    ) * sum(
        (
        if (t, cp, r, y, s) in mvTechInp
            vTechInp[(t, cp, r, y, s), wy]
        else
            0
        end
    ) +
    sum(vTechInp[(t, cp, rp, y, s), wy] for rp in get(mTechProcAggRegion_ix, (t, cp, r), ())) +
    sum(
        (
            if haskey(pTimesliceAgg, (y, s, sp))
                pTimesliceAgg[(y, s, sp)]
            else
                pTimesliceAggDef
            end
        ) * vTechInp[(t, cp, r, y, sp), wy]
        for sp in get(mTechProcAggTimeslice_ix, (t, cp, s), ())
    ) for cp in get(mTechGroupComm_ix, (t, g), ())
    )
);
en_flush_item()
# eqTechShareInpUp(tech, region, group, comm, year, timeslice)$meqTechShareInpUp(tech, region, group, comm, year, timeslice)
en_begin("eqTechShareInpUp(tech, region, group, comm, year, timeslice)")
@constraint(
    model,
    [(t, r, g, c, y, s) in meqTechShareInpUp, wy in wyear; (wy, y) in mWyearYear],
    (
        if (t, c, r, y, s) in mvTechInp
            vTechInp[(t, c, r, y, s), wy]
        else
            0
        end
    ) +
    sum(vTechInp[(t, c, rp, y, s), wy] for rp in get(mTechProcAggRegion_ix, (t, c, r), ())) +
    sum(
        (
            if haskey(pTimesliceAgg, (y, s, sp))
                pTimesliceAgg[(y, s, sp)]
            else
                pTimesliceAggDef
            end
        ) * vTechInp[(t, c, r, y, sp), wy]
        for sp in get(mTechProcAggTimeslice_ix, (t, c, s), ())
    ) <=
    (
        if haskey(pTechShareUp, (t, c, r, y, s))
            pTechShareUp[(t, c, r, y, s)]
        else
            pTechShareUpDef
        end
    ) * sum(
        (
        if (t, cp, r, y, s) in mvTechInp
            vTechInp[(t, cp, r, y, s), wy]
        else
            0
        end
    ) +
    sum(vTechInp[(t, cp, rp, y, s), wy] for rp in get(mTechProcAggRegion_ix, (t, cp, r), ())) +
    sum(
        (
            if haskey(pTimesliceAgg, (y, s, sp))
                pTimesliceAgg[(y, s, sp)]
            else
                pTimesliceAggDef
            end
        ) * vTechInp[(t, cp, r, y, sp), wy]
        for sp in get(mTechProcAggTimeslice_ix, (t, cp, s), ())
    ) for cp in get(mTechGroupComm_ix, (t, g), ())
    )
);
en_flush_item()
# eqTechShareOutLo(tech, region, group, comm, year, timeslice)$meqTechShareOutLo(tech, region, group, comm, year, timeslice)
en_begin("eqTechShareOutLo(tech, region, group, comm, year, timeslice)")
@constraint(
    model,
    [(t, r, g, c, y, s) in meqTechShareOutLo, wy in wyear; (wy, y) in mWyearYear],
    vTechOut[(t, c, r, y, s), wy] >=
    (
        if haskey(pTechShareLo, (t, c, r, y, s))
            pTechShareLo[(t, c, r, y, s)]
        else
            pTechShareLoDef
        end
    ) * sum(
        (
            if (t, cp, r, y, s) in mvTechOut
                vTechOut[(t, cp, r, y, s), wy]
            else
                0
            end
        ) for cp in get(mTechGroupComm_ix, (t, g), ())
    )
);
en_begin("eqTechShareOutFx(tech, region, group, comm, year, timeslice)")
@constraint(
    model,
    [(t, r, g, c, y, s) in meqTechShareOutFx, wy in wyear; (wy, y) in mWyearYear],
    vTechOut[(t, c, r, y, s), wy] ==
    (
        if haskey(pTechShareLo, (t, c, r, y, s))
            pTechShareLo[(t, c, r, y, s)]
        else
            pTechShareLoDef
        end
    ) * sum(
        (
            if (t, cp, r, y, s) in mvTechOut
                vTechOut[(t, cp, r, y, s), wy]
            else
                0
            end
        ) for cp in get(mTechGroupComm_ix, (t, g), ())
    )
);
en_flush_item()
# eqTechShareOutUp(tech, region, group, comm, year, timeslice)$meqTechShareOutUp(tech, region, group, comm, year, timeslice)
en_begin("eqTechShareOutUp(tech, region, group, comm, year, timeslice)")
@constraint(
    model,
    [(t, r, g, c, y, s) in meqTechShareOutUp, wy in wyear; (wy, y) in mWyearYear],
    vTechOut[(t, c, r, y, s), wy] <=
    (
        if haskey(pTechShareUp, (t, c, r, y, s))
            pTechShareUp[(t, c, r, y, s)]
        else
            pTechShareUpDef
        end
    ) * sum(
        (
            if (t, cp, r, y, s) in mvTechOut
                vTechOut[(t, cp, r, y, s), wy]
            else
                0
            end
        ) for cp in get(mTechGroupComm_ix, (t, g), ())
    )
);
en_flush_item()
# eqTechAInp(tech, comm, region, year, timeslice)$mvTechAInp(tech, comm, region, year, timeslice)
# aux flow at the AUX COMMODITY's slice s; capacity terms are per year x share,
# flow terms are summed over the technology's own slices sp (self or children)
en_begin("eqTechAInp(tech, comm, region, year, timeslice)")
@constraint(
    model,
    [(t, c, r, y, s) in meqTechAInp, wy in wyear; (wy, y) in mWyearYear],
    # a process coarser than this aux commodity holds the flow in the finer
    # cells beneath its own; the sum is empty at the commodity's own level
    (if (t, c, r, y, s) in mvTechAInp; vTechAInp[(t, c, r, y, s), wy]; else; 0; end) +
    sum(vTechAInp[(t, c, rp, y, s), wy] for rp in get(mTechProcAggRegion_ix, (t, c, r), ())
        if (t, c, rp, y, s) in mvTechAInp; init = 0) ==
    (if haskey(pTimesliceShare, (s)) pTimesliceShare[(s)] else pTimesliceShareDef end) * (
        (if (t, c, r, y, s) in mTechCap2AInp; vTechCap[(t, r, y)] * (if haskey(pTechCap2AInp, (t, c, r, y, s)) pTechCap2AInp[(t, c, r, y, s)] else pTechCap2AInpDef end); else; 0; end) +
        (if (t, c, r, y, s) in mTechNCap2AInp; vTechNewCap[(t, r, y)] * (if haskey(pTechNCap2AInp, (t, c, r, y, s)) pTechNCap2AInp[(t, c, r, y, s)] else pTechNCap2AInpDef end); else; 0; end) +
        (if (t, c, r, y, s) in mTechPho2AInp; (if (t, r, y) in mvTechPhaseOut; vTechPhaseOut[(t, r, y)]; else; 0; end) * (if haskey(pTechPho2AInp, (t, c, r, y, s)) pTechPho2AInp[(t, c, r, y, s)] else pTechPho2AInpDef end); else; 0; end) +
        (if (t, c, r, y, s) in mTechRet2AInp; ((if (t, r, y) in mvTechRetiredStock; vTechRetiredStock[(t, r, y)]; else; 0; end) + sum(vTechRetiredNewCap[(t, r, yp, y)] for yp in get(mvTechRetiredNewCap_ix2_013, (t, r, y), ()); init = 0)) * (if haskey(pTechRet2AInp, (t, c, r, y, s)) pTechRet2AInp[(t, c, r, y, s)] else pTechRet2AInpDef end); else; 0; end)
    ) +
    sum(
        (if haskey(pTimesliceAgg, (y, s, sp)) pTimesliceAgg[(y, s, sp)] else pTimesliceAggDef end) * (
            (if (t, c, r, y, sp) in mTechAct2AInp; vTechAct[(t, r, y, sp), wy] * (if haskey(pTechAct2AInp, (t, c, r, y, sp)) pTechAct2AInp[(t, c, r, y, sp)] else pTechAct2AInpDef end); else; 0; end) +
            sum((if haskey(pTechCinp2AInp, (t, c, cp, r, y, sp)) pTechCinp2AInp[(t, c, cp, r, y, sp)] else pTechCinp2AInpDef end) * vTechInp[(t, cp, r, y, sp), wy] for cp in comm if (t, c, cp, r, y, sp) in mTechCinp2AInp; init = 0) +
            sum((if haskey(pTechCout2AInp, (t, c, cp, r, y, sp)) pTechCout2AInp[(t, c, cp, r, y, sp)] else pTechCout2AInpDef end) * vTechOut[(t, cp, r, y, sp), wy] for cp in comm if (t, c, cp, r, y, sp) in mTechCout2AInp; init = 0)
        ) for sp in get(mCommTimesliceOrParent_ix, (c, s), ());
        init = 0
    )
);
en_flush_item()
# eqTechAOut(tech, comm, region, year, timeslice)$mvTechAOut(tech, comm, region, year, timeslice)
# aux flow at the AUX COMMODITY's slice s; capacity terms are per year x share,
# flow terms are summed over the technology's own slices sp (self or children)
en_begin("eqTechAOut(tech, comm, region, year, timeslice)")
@constraint(
    model,
    [(t, c, r, y, s) in meqTechAOut, wy in wyear; (wy, y) in mWyearYear],
    # a process coarser than this aux commodity holds the flow in the finer
    # cells beneath its own; the sum is empty at the commodity's own level
    (if (t, c, r, y, s) in mvTechAOut; vTechAOut[(t, c, r, y, s), wy]; else; 0; end) +
    sum(vTechAOut[(t, c, rp, y, s), wy] for rp in get(mTechProcAggRegion_ix, (t, c, r), ())
        if (t, c, rp, y, s) in mvTechAOut; init = 0) ==
    (if haskey(pTimesliceShare, (s)) pTimesliceShare[(s)] else pTimesliceShareDef end) * (
        (if (t, c, r, y, s) in mTechCap2AOut; vTechCap[(t, r, y)] * (if haskey(pTechCap2AOut, (t, c, r, y, s)) pTechCap2AOut[(t, c, r, y, s)] else pTechCap2AOutDef end); else; 0; end) +
        (if (t, c, r, y, s) in mTechNCap2AOut; vTechNewCap[(t, r, y)] * (if haskey(pTechNCap2AOut, (t, c, r, y, s)) pTechNCap2AOut[(t, c, r, y, s)] else pTechNCap2AOutDef end); else; 0; end) +
        (if (t, c, r, y, s) in mTechPho2AOut; (if (t, r, y) in mvTechPhaseOut; vTechPhaseOut[(t, r, y)]; else; 0; end) * (if haskey(pTechPho2AOut, (t, c, r, y, s)) pTechPho2AOut[(t, c, r, y, s)] else pTechPho2AOutDef end); else; 0; end) +
        (if (t, c, r, y, s) in mTechRet2AOut; ((if (t, r, y) in mvTechRetiredStock; vTechRetiredStock[(t, r, y)]; else; 0; end) + sum(vTechRetiredNewCap[(t, r, yp, y)] for yp in get(mvTechRetiredNewCap_ix2_013, (t, r, y), ()); init = 0)) * (if haskey(pTechRet2AOut, (t, c, r, y, s)) pTechRet2AOut[(t, c, r, y, s)] else pTechRet2AOutDef end); else; 0; end)
    ) +
    sum(
        (if haskey(pTimesliceAgg, (y, s, sp)) pTimesliceAgg[(y, s, sp)] else pTimesliceAggDef end) * (
            (if (t, c, r, y, sp) in mTechAct2AOut; vTechAct[(t, r, y, sp), wy] * (if haskey(pTechAct2AOut, (t, c, r, y, sp)) pTechAct2AOut[(t, c, r, y, sp)] else pTechAct2AOutDef end); else; 0; end) +
            sum((if haskey(pTechCinp2AOut, (t, c, cp, r, y, sp)) pTechCinp2AOut[(t, c, cp, r, y, sp)] else pTechCinp2AOutDef end) * vTechInp[(t, cp, r, y, sp), wy] for cp in comm if (t, c, cp, r, y, sp) in mTechCinp2AOut; init = 0) +
            sum((if haskey(pTechCout2AOut, (t, c, cp, r, y, sp)) pTechCout2AOut[(t, c, cp, r, y, sp)] else pTechCout2AOutDef end) * vTechOut[(t, cp, r, y, sp), wy] for cp in comm if (t, c, cp, r, y, sp) in mTechCout2AOut; init = 0)
        ) for sp in get(mCommTimesliceOrParent_ix, (c, s), ());
        init = 0
    )
);
en_flush_item()
# eqTechAfLo(tech, region, year, timeslice)$meqTechAfLo(tech, region, year, timeslice)
en_begin("eqTechAfLo(tech, region, year, timeslice)")
@constraint(
    model,
    [(t, r, y, s) in meqTechAfLo, wy in wyear; (wy, y) in mWyearYear],
    (
        if haskey(pTechAfLo, (t, r, y, s))
            pTechAfLo[(t, r, y, s)]
        else
            pTechAfLoDef
        end
    ) *
    (
        if haskey(pTechCap2act, (t))
            pTechCap2act[(t)]
        else
            pTechCap2actDef
        end
    ) *
    vTechCap[(t, r, y)] *
    (
        if haskey(pTimesliceShare, (s))
            pTimesliceShare[(s)]
        else
            pTimesliceShareDef
        end
    ) *
    prod(
        (
            if haskey(pTechWeatherAfLo, (wth1, t))
                pTechWeatherAfLo[(wth1, t)]
            else
                pTechWeatherAfLoDef
            end
        ) * (
            sum(
                sum((haskey(pWeather, (wth1, wy, rw, y, sw)) ? pWeather[(wth1, wy, rw, y, sw)] : pWeatherDef) for sw in get(mTimesliceAncestorE_ix, s, ()); init = 0) for rw in get(mWeatherRegionAt_ix, (wth1, r), ())
            ; init = 0)
        ) for wth1 in get(mTechWeatherAfLo_ix, t, ())
    ; init = 1) <= vTechAct[(t, r, y, s), wy]
);
en_flush_item()
# eqTechAfUp(tech, region, year, timeslice)$meqTechAfUp(tech, region, year, timeslice)
en_begin("eqTechAfUp(tech, region, year, timeslice)")
@constraint(
    model,
    [(t, r, y, s) in meqTechAfUp, wy in wyear; (wy, y) in mWyearYear],
    vTechAct[(t, r, y, s), wy] <=
    (
        if haskey(pTechAfUp, (t, r, y, s))
            pTechAfUp[(t, r, y, s)]
        else
            pTechAfUpDef
        end
    ) *
    (
        if haskey(pTechCap2act, (t))
            pTechCap2act[(t)]
        else
            pTechCap2actDef
        end
    ) *
    vTechCap[(t, r, y)] *
    (
        if haskey(pTimesliceShare, (s))
            pTimesliceShare[(s)]
        else
            pTimesliceShareDef
        end
    ) *
    prod(
        (
            if haskey(pTechWeatherAfUp, (wth1, t))
                pTechWeatherAfUp[(wth1, t)]
            else
                pTechWeatherAfUpDef
            end
        ) * (
            sum(
                sum((haskey(pWeather, (wth1, wy, rw, y, sw)) ? pWeather[(wth1, wy, rw, y, sw)] : pWeatherDef) for sw in get(mTimesliceAncestorE_ix, s, ()); init = 0) for rw in get(mWeatherRegionAt_ix, (wth1, r), ())
            ; init = 0)
        ) for wth1 in get(mTechWeatherAfUp_ix, t, ())
    ; init = 1)
);
en_flush_item()
# eqTechAfFx(tech, region, year, timeslice)$meqTechAfFx(tech, region, year, timeslice)
en_begin("eqTechAfFx(tech, region, year, timeslice)")
@constraint(
    model,
    [(t, r, y, s) in meqTechAfFx, wy in wyear; (wy, y) in mWyearYear],
    vTechAct[(t, r, y, s), wy] ==
    (
        if haskey(pTechAfLo, (t, r, y, s))
            pTechAfLo[(t, r, y, s)]
        else
            pTechAfLoDef
        end
    ) *
    (
        if haskey(pTechCap2act, (t))
            pTechCap2act[(t)]
        else
            pTechCap2actDef
        end
    ) *
    vTechCap[(t, r, y)] *
    (
        if haskey(pTimesliceShare, (s))
            pTimesliceShare[(s)]
        else
            pTimesliceShareDef
        end
    ) *
    prod(
        (
            if haskey(pTechWeatherAfLo, (wth1, t))
                pTechWeatherAfLo[(wth1, t)]
            else
                pTechWeatherAfLoDef
            end
        ) * (
            sum(
                sum((haskey(pWeather, (wth1, wy, rw, y, sw)) ? pWeather[(wth1, wy, rw, y, sw)] : pWeatherDef) for sw in get(mTimesliceAncestorE_ix, s, ()); init = 0) for rw in get(mWeatherRegionAt_ix, (wth1, r), ())
            ; init = 0)
        ) for wth1 in get(mTechWeatherAfLo_ix, t, ())
    ; init = 1)
);
en_flush_item()
# eqTechAfsLo(tech, region, year, timeslice)$meqTechAfsLo(tech, region, year, timeslice)
en_begin("eqTechAfsLo(tech, region, year, timeslice)")
@constraint(
    model,
    [(t, r, y, s) in meqTechAfsLo, wy in wyear; (wy, y) in mWyearYear],
    (
        if haskey(pTechAfsLo, (t, r, y, s))
            pTechAfsLo[(t, r, y, s)]
        else
            pTechAfsLoDef
        end
    ) *
    (
        if haskey(pTechCap2act, (t))
            pTechCap2act[(t)]
        else
            pTechCap2actDef
        end
    ) *
    vTechCap[(t, r, y)] *
    (
        if haskey(pTimesliceShare, (s))
            pTimesliceShare[(s)]
        else
            pTimesliceShareDef
        end
    ) *
    prod(
        (
            if haskey(pTechWeatherAfsLo, (wth1, t))
                pTechWeatherAfsLo[(wth1, t)]
            else
                pTechWeatherAfsLoDef
            end
        ) * (
            sum(
                sum((haskey(pWeather, (wth1, wy, rw, y, sw)) ? pWeather[(wth1, wy, rw, y, sw)] : pWeatherDef) for sw in get(mTimesliceAncestorE_ix, s, ()); init = 0) for rw in get(mWeatherRegionAt_ix, (wth1, r), ())
            ; init = 0)
        ) for wth1 in get(mTechWeatherAfsLo_ix, t, ())
    ; init = 1) <= sum(
        (
            if haskey(pTimesliceAgg, (y, s, sp))
                pTimesliceAgg[(y, s, sp)]
            else
                pTimesliceAggDef
            end
        ) * (
            if (t, r, y, sp) in mvTechAct
                vTechAct[(t, r, y, sp), wy]
            else
                0
            end
        ) for sp in get(mTimesliceParentChildE_ix, s, ())
    )
);
en_begin("eqTechAfsFx(tech, region, year, timeslice)")
@constraint(
    model,
    [(t, r, y, s) in meqTechAfsFx, wy in wyear; (wy, y) in mWyearYear],
    (
        if haskey(pTechAfsLo, (t, r, y, s))
            pTechAfsLo[(t, r, y, s)]
        else
            pTechAfsLoDef
        end
    ) *
    (
        if haskey(pTechCap2act, (t))
            pTechCap2act[(t)]
        else
            pTechCap2actDef
        end
    ) *
    vTechCap[(t, r, y)] *
    (
        if haskey(pTimesliceShare, (s))
            pTimesliceShare[(s)]
        else
            pTimesliceShareDef
        end
    ) *
    prod(
        (
            if haskey(pTechWeatherAfsLo, (wth1, t))
                pTechWeatherAfsLo[(wth1, t)]
            else
                pTechWeatherAfsLoDef
            end
        ) * (
            sum(
                sum((haskey(pWeather, (wth1, wy, rw, y, sw)) ? pWeather[(wth1, wy, rw, y, sw)] : pWeatherDef) for sw in get(mTimesliceAncestorE_ix, s, ()); init = 0) for rw in get(mWeatherRegionAt_ix, (wth1, r), ())
            ; init = 0)
        ) for wth1 in get(mTechWeatherAfsLo_ix, t, ())
    ; init = 1) == sum(
        (
            if haskey(pTimesliceAgg, (y, s, sp))
                pTimesliceAgg[(y, s, sp)]
            else
                pTimesliceAggDef
            end
        ) * (
            if (t, r, y, sp) in mvTechAct
                vTechAct[(t, r, y, sp), wy]
            else
                0
            end
        ) for sp in get(mTimesliceParentChildE_ix, s, ())
    )
);
en_flush_item()
# eqTechAfsUp(tech, region, year, timeslice)$meqTechAfsUp(tech, region, year, timeslice)
en_begin("eqTechAfsUp(tech, region, year, timeslice)")
@constraint(
    model,
    [(t, r, y, s) in meqTechAfsUp, wy in wyear; (wy, y) in mWyearYear],
    sum(
        (
            if haskey(pTimesliceAgg, (y, s, sp))
                pTimesliceAgg[(y, s, sp)]
            else
                pTimesliceAggDef
            end
        ) * (
            if (t, r, y, sp) in mvTechAct
                vTechAct[(t, r, y, sp), wy]
            else
                0
            end
        ) for sp in get(mTimesliceParentChildE_ix, s, ())
    ) <=
    (
        if haskey(pTechAfsUp, (t, r, y, s))
            pTechAfsUp[(t, r, y, s)]
        else
            pTechAfsUpDef
        end
    ) *
    (
        if haskey(pTechCap2act, (t))
            pTechCap2act[(t)]
        else
            pTechCap2actDef
        end
    ) *
    vTechCap[(t, r, y)] *
    (
        if haskey(pTimesliceShare, (s))
            pTimesliceShare[(s)]
        else
            pTimesliceShareDef
        end
    ) *
    prod(
        (
            if haskey(pTechWeatherAfsUp, (wth1, t))
                pTechWeatherAfsUp[(wth1, t)]
            else
                pTechWeatherAfsUpDef
            end
        ) * (
            sum(
                sum((haskey(pWeather, (wth1, wy, rw, y, sw)) ? pWeather[(wth1, wy, rw, y, sw)] : pWeatherDef) for sw in get(mTimesliceAncestorE_ix, s, ()); init = 0) for rw in get(mWeatherRegionAt_ix, (wth1, r), ())
            ; init = 0)
        ) for wth1 in get(mTechWeatherAfsUp_ix, t, ())
    ; init = 1)
);
en_flush_item()
# eqTechRampUp(tech, region, year, timeslice, timeslicep)$mTechRampUp(tech, region, year, timeslice, timeslicep)
en_begin("eqTechRampUp(tech, region, year, timeslice, timeslicep)")
@constraint(
    model,
    [(t, r, y, s, sp) in mTechRampUp, wy in wyear; (wy, y) in mWyearYear],
    (vTechAct[(t, r, y, sp), wy]) * ((
        if haskey(pTimesliceShare, (s))
            pTimesliceShare[(s)]
        else
            pTimesliceShareDef
        end
    )) / ((
        if haskey(pTimesliceShare, (sp))
            pTimesliceShare[(sp)]
        else
            pTimesliceShareDef
        end
    )) - (vTechAct[(t, r, y, s), wy]) <=
    (
        (
            if haskey(pTimesliceShare, (s))
                pTimesliceShare[(s)]
            else
                pTimesliceShareDef
            end
        ) *
        (
            if haskey(pTimesliceShare, (s))
                pTimesliceShare[(s)]
            else
                pTimesliceShareDef
            end
        ) *
        (
            if haskey(pTechCap2act, (t))
                pTechCap2act[(t)]
            else
                pTechCap2actDef
            end
        ) *
        vTechCap[(t, r, y)]
    ) / ((
        if haskey(pTechRampUp, (t, r, y, s))
            pTechRampUp[(t, r, y, s)]
        else
            pTechRampUpDef
        end
    ))
);
en_flush_item()
# eqTechRampDown(tech, region, year, timeslice, timeslicep)$mTechRampDown(tech, region, year, timeslice, timeslicep)
en_begin("eqTechRampDown(tech, region, year, timeslice, timeslicep)")
@constraint(
    model,
    [(t, r, y, s, sp) in mTechRampDown, wy in wyear; (wy, y) in mWyearYear],
    (vTechAct[(t, r, y, s), wy]) - (vTechAct[(t, r, y, sp), wy]) * ((
        if haskey(pTimesliceShare, (s))
            pTimesliceShare[(s)]
        else
            pTimesliceShareDef
        end
    )) / ((
        if haskey(pTimesliceShare, (sp))
            pTimesliceShare[(sp)]
        else
            pTimesliceShareDef
        end
    )) <=
    (
        (
            if haskey(pTimesliceShare, (s))
                pTimesliceShare[(s)]
            else
                pTimesliceShareDef
            end
        ) *
        (
            if haskey(pTimesliceShare, (s))
                pTimesliceShare[(s)]
            else
                pTimesliceShareDef
            end
        ) *
        (
            if haskey(pTechCap2act, (t))
                pTechCap2act[(t)]
            else
                pTechCap2actDef
            end
        ) *
        vTechCap[(t, r, y)]
    ) / ((
        if haskey(pTechRampDown, (t, r, y, s))
            pTechRampDown[(t, r, y, s)]
        else
            pTechRampDownDef
        end
    ))
);
en_flush_item()
# eqTechActSng(tech, comm, region, year, timeslice)$meqTechActSng(tech, comm, region, year, timeslice)
en_begin("eqTechActSng(tech, comm, region, year, timeslice)")
@constraint(
    model,
    [(t, c, r, y, s) in meqTechActSng, wy in wyear; (wy, y) in mWyearYear],
    vTechAct[(t, r, y, s), wy] ==
    (vTechOut[(t, c, r, y, s), wy]) / ((
        if haskey(pTechCact2cout, (t, c, r, y, s))
            pTechCact2cout[(t, c, r, y, s)]
        else
            pTechCact2coutDef
        end * _weather_prod(mTechWeatherCact2cout_ix, (t, c), pTechWeatherCact2cout, pTechWeatherCact2coutDef, wy, r, y, s)
    ))
);
en_flush_item()
# eqTechActGrp(tech, group, region, year, timeslice)$meqTechActGrp(tech, group, region, year, timeslice)
en_begin("eqTechActGrp(tech, group, region, year, timeslice)")
@constraint(
    model,
    [(t, g, r, y, s) in meqTechActGrp, wy in wyear; (wy, y) in mWyearYear],
    vTechAct[(t, r, y, s), wy] == sum(
        (
            if (t, c, r, y, s) in mvTechOut
                (
                    (vTechOut[(t, c, r, y, s), wy]) / ((
                        if haskey(pTechCact2cout, (t, c, r, y, s))
                            pTechCact2cout[(t, c, r, y, s)]
                        else
                            pTechCact2coutDef
                        end * _weather_prod(mTechWeatherCact2cout_ix, (t, c), pTechWeatherCact2cout, pTechWeatherCact2coutDef, wy, r, y, s)
                    ))
                )
            else
                0
            end
        ) for c in get(mTechGroupComm_ix, (t, g), ())
    )
);
en_flush_item()
# eqTechAfcOutLo(tech, region, comm, year, timeslice)$meqTechAfcOutLo(tech, region, comm, year, timeslice)
en_begin("eqTechAfcOutLo(tech, region, comm, year, timeslice)")
@constraint(
    model,
    [(t, r, c, y, s) in meqTechAfcOutLo, wy in wyear; (wy, y) in mWyearYear],
    (
        if haskey(pTechCact2cout, (t, c, r, y, s))
            pTechCact2cout[(t, c, r, y, s)]
        else
            pTechCact2coutDef
        end * _weather_prod(mTechWeatherCact2cout_ix, (t, c), pTechWeatherCact2cout, pTechWeatherCact2coutDef, wy, r, y, s)
    ) *
    (
        if haskey(pTechAfcLo, (t, c, r, y, s))
            pTechAfcLo[(t, c, r, y, s)]
        else
            pTechAfcLoDef
        end
    ) *
    (
        if haskey(pTechCap2act, (t))
            pTechCap2act[(t)]
        else
            pTechCap2actDef
        end
    ) *
    vTechCap[(t, r, y)] *
    (
        if haskey(pTimesliceShare, (s))
            pTimesliceShare[(s)]
        else
            pTimesliceShareDef
        end
    ) *
    prod(
        (
            if haskey(pTechWeatherAfcLo, (wth1, t, c))
                pTechWeatherAfcLo[(wth1, t, c)]
            else
                pTechWeatherAfcLoDef
            end
        ) * (
            sum(
                sum((haskey(pWeather, (wth1, wy, rw, y, sw)) ? pWeather[(wth1, wy, rw, y, sw)] : pWeatherDef) for sw in get(mTimesliceAncestorE_ix, s, ()); init = 0) for rw in get(mWeatherRegionAt_ix, (wth1, r), ())
            ; init = 0)
        ) for wth1 in get(mTechWeatherAfcLo_ix, (t, c), ())
    ; init = 1) <= vTechOut[(t, c, r, y, s), wy]
);
en_begin("eqTechAfcOutFx(tech, region, comm, year, timeslice)")
@constraint(
    model,
    [(t, r, c, y, s) in meqTechAfcOutFx, wy in wyear; (wy, y) in mWyearYear],
    (
        if haskey(pTechCact2cout, (t, c, r, y, s))
            pTechCact2cout[(t, c, r, y, s)]
        else
            pTechCact2coutDef
        end * _weather_prod(mTechWeatherCact2cout_ix, (t, c), pTechWeatherCact2cout, pTechWeatherCact2coutDef, wy, r, y, s)
    ) *
    (
        if haskey(pTechAfcLo, (t, c, r, y, s))
            pTechAfcLo[(t, c, r, y, s)]
        else
            pTechAfcLoDef
        end
    ) *
    (
        if haskey(pTechCap2act, (t))
            pTechCap2act[(t)]
        else
            pTechCap2actDef
        end
    ) *
    vTechCap[(t, r, y)] *
    (
        if haskey(pTimesliceShare, (s))
            pTimesliceShare[(s)]
        else
            pTimesliceShareDef
        end
    ) *
    prod(
        (
            if haskey(pTechWeatherAfcLo, (wth1, t, c))
                pTechWeatherAfcLo[(wth1, t, c)]
            else
                pTechWeatherAfcLoDef
            end
        ) * (
            sum(
                sum((haskey(pWeather, (wth1, wy, rw, y, sw)) ? pWeather[(wth1, wy, rw, y, sw)] : pWeatherDef) for sw in get(mTimesliceAncestorE_ix, s, ()); init = 0) for rw in get(mWeatherRegionAt_ix, (wth1, r), ())
            ; init = 0)
        ) for wth1 in get(mTechWeatherAfcLo_ix, (t, c), ())
    ; init = 1) == vTechOut[(t, c, r, y, s), wy]
);
en_flush_item()
# eqTechAfcOutUp(tech, region, comm, year, timeslice)$meqTechAfcOutUp(tech, region, comm, year, timeslice)
en_begin("eqTechAfcOutUp(tech, region, comm, year, timeslice)")
@constraint(
    model,
    [(t, r, c, y, s) in meqTechAfcOutUp, wy in wyear; (wy, y) in mWyearYear],
    vTechOut[(t, c, r, y, s), wy] <=
    (
        if haskey(pTechCact2cout, (t, c, r, y, s))
            pTechCact2cout[(t, c, r, y, s)]
        else
            pTechCact2coutDef
        end * _weather_prod(mTechWeatherCact2cout_ix, (t, c), pTechWeatherCact2cout, pTechWeatherCact2coutDef, wy, r, y, s)
    ) *
    (
        if haskey(pTechAfcUp, (t, c, r, y, s))
            pTechAfcUp[(t, c, r, y, s)]
        else
            pTechAfcUpDef
        end
    ) *
    (
        if haskey(pTechCap2act, (t))
            pTechCap2act[(t)]
        else
            pTechCap2actDef
        end
    ) *
    vTechCap[(t, r, y)] *
    (
        if haskey(pTimesliceShare, (s))
            pTimesliceShare[(s)]
        else
            pTimesliceShareDef
        end
    ) *
    prod(
        (
            if haskey(pTechWeatherAfcUp, (wth1, t, c))
                pTechWeatherAfcUp[(wth1, t, c)]
            else
                pTechWeatherAfcUpDef
            end
        ) * (
            sum(
                sum((haskey(pWeather, (wth1, wy, rw, y, sw)) ? pWeather[(wth1, wy, rw, y, sw)] : pWeatherDef) for sw in get(mTimesliceAncestorE_ix, s, ()); init = 0) for rw in get(mWeatherRegionAt_ix, (wth1, r), ())
            ; init = 0)
        ) for wth1 in get(mTechWeatherAfcUp_ix, (t, c), ())
    ; init = 1)
);
en_flush_item()
# eqTechAfcInpLo(tech, region, comm, year, timeslice)$meqTechAfcInpLo(tech, region, comm, year, timeslice)
en_begin("eqTechAfcInpLo(tech, region, comm, year, timeslice)")
@constraint(
    model,
    [(t, r, c, y, s) in meqTechAfcInpLo, wy in wyear; (wy, y) in mWyearYear],
    (
        if haskey(pTechAfcLo, (t, c, r, y, s))
            pTechAfcLo[(t, c, r, y, s)]
        else
            pTechAfcLoDef
        end
    ) *
    (
        if haskey(pTechCap2act, (t))
            pTechCap2act[(t)]
        else
            pTechCap2actDef
        end
    ) *
    vTechCap[(t, r, y)] *
    (
        if haskey(pTimesliceShare, (s))
            pTimesliceShare[(s)]
        else
            pTimesliceShareDef
        end
    ) *
    prod(
        (
            if haskey(pTechWeatherAfcLo, (wth1, t, c))
                pTechWeatherAfcLo[(wth1, t, c)]
            else
                pTechWeatherAfcLoDef
            end
        ) * (
            sum(
                sum((haskey(pWeather, (wth1, wy, rw, y, sw)) ? pWeather[(wth1, wy, rw, y, sw)] : pWeatherDef) for sw in get(mTimesliceAncestorE_ix, s, ()); init = 0) for rw in get(mWeatherRegionAt_ix, (wth1, r), ())
            ; init = 0)
        ) for wth1 in get(mTechWeatherAfcLo_ix, (t, c), ())
    ; init = 1) <= vTechInp[(t, c, r, y, s), wy]
);
en_begin("eqTechAfcInpFx(tech, region, comm, year, timeslice)")
@constraint(
    model,
    [(t, r, c, y, s) in meqTechAfcInpFx, wy in wyear; (wy, y) in mWyearYear],
    (
        if haskey(pTechAfcLo, (t, c, r, y, s))
            pTechAfcLo[(t, c, r, y, s)]
        else
            pTechAfcLoDef
        end
    ) *
    (
        if haskey(pTechCap2act, (t))
            pTechCap2act[(t)]
        else
            pTechCap2actDef
        end
    ) *
    vTechCap[(t, r, y)] *
    (
        if haskey(pTimesliceShare, (s))
            pTimesliceShare[(s)]
        else
            pTimesliceShareDef
        end
    ) *
    prod(
        (
            if haskey(pTechWeatherAfcLo, (wth1, t, c))
                pTechWeatherAfcLo[(wth1, t, c)]
            else
                pTechWeatherAfcLoDef
            end
        ) * (
            sum(
                sum((haskey(pWeather, (wth1, wy, rw, y, sw)) ? pWeather[(wth1, wy, rw, y, sw)] : pWeatherDef) for sw in get(mTimesliceAncestorE_ix, s, ()); init = 0) for rw in get(mWeatherRegionAt_ix, (wth1, r), ())
            ; init = 0)
        ) for wth1 in get(mTechWeatherAfcLo_ix, (t, c), ())
    ; init = 1) == vTechInp[(t, c, r, y, s), wy]
);
en_flush_item()
# eqTechAfcInpUp(tech, region, comm, year, timeslice)$meqTechAfcInpUp(tech, region, comm, year, timeslice)
en_begin("eqTechAfcInpUp(tech, region, comm, year, timeslice)")
@constraint(
    model,
    [(t, r, c, y, s) in meqTechAfcInpUp, wy in wyear; (wy, y) in mWyearYear],
    vTechInp[(t, c, r, y, s), wy] <=
    (
        if haskey(pTechAfcUp, (t, c, r, y, s))
            pTechAfcUp[(t, c, r, y, s)]
        else
            pTechAfcUpDef
        end
    ) *
    (
        if haskey(pTechCap2act, (t))
            pTechCap2act[(t)]
        else
            pTechCap2actDef
        end
    ) *
    vTechCap[(t, r, y)] *
    (
        if haskey(pTimesliceShare, (s))
            pTimesliceShare[(s)]
        else
            pTimesliceShareDef
        end
    ) *
    prod(
        (
            if haskey(pTechWeatherAfcUp, (wth1, t, c))
                pTechWeatherAfcUp[(wth1, t, c)]
            else
                pTechWeatherAfcUpDef
            end
        ) * (
            sum(
                sum((haskey(pWeather, (wth1, wy, rw, y, sw)) ? pWeather[(wth1, wy, rw, y, sw)] : pWeatherDef) for sw in get(mTimesliceAncestorE_ix, s, ()); init = 0) for rw in get(mWeatherRegionAt_ix, (wth1, r), ())
            ; init = 0)
        ) for wth1 in get(mTechWeatherAfcUp_ix, (t, c), ())
    ; init = 1)
);
en_flush_item()
# eqTechCap(tech, region, year)$mTechSpan(tech, region, year)
en_begin("eqTechCap(tech, region, year)")
@constraint(
    model,
    [(t, r, y) in mTechSpan],
    vTechCap[(t, r, y)] ==
    vTechStockCap[(t, r, y)] + sum(
        (
            if haskey(pPeriodLen, (yp))
                pPeriodLen[(yp)]
            else
                pPeriodLenDef
            end
        ) * vTechNewCap[(t, r, yp)] - sum(
            vTechRetiredNewCap[(t, r, yp, ye)] * (
                if haskey(pPeriodLen, (ye))
                    pPeriodLen[(ye)]
                else
                    pPeriodLenDef
                end
            ) for ye in year if
            ((t, r, yp, ye) in mvTechRetiredNewCap && ordYear[(y)] >= ordYear[(ye)])
        ) for yp in year if (t, r, yp, y) in mTechCohort;
        init = 0
    ) + sum(
        # a base technology: the weighted capacity of its variants
        (
            if haskey(pTechVariantWeight, (tp))
                pTechVariantWeight[(tp)]
            else
                pTechVariantWeightDef
            end
        ) * vTechCap[(tp, r, y)] for
        tp in tech if ((t, tp) in mTechVariant && (tp, r, y) in mTechSpan);
        init = 0
    )
);
en_flush_item()
# eqTechCapLo(tech, region, year)$mTechCapLo(tech, region, year)
en_begin("eqTechCapLo(tech, region, year)")
@constraint(
    model,
    [(t, r, y) in mTechCapLo],
    vTechCap[(t, r, y)] >= (
        if haskey(pTechCapLo, (t, r, y))
            pTechCapLo[(t, r, y)]
        else
            pTechCapLoDef
        end
    )
);
en_begin("eqTechCapFx(tech, region, year)")
@constraint(
    model,
    [(t, r, y) in mTechCapFx],
    vTechCap[(t, r, y)] == (
        if haskey(pTechCapLo, (t, r, y))
            pTechCapLo[(t, r, y)]
        else
            pTechCapLoDef
        end
    )
);
en_flush_item()
# eqTechCapUp(tech, region, year)$mTechCapUp(tech, region, year)
en_begin("eqTechCapUp(tech, region, year)")
@constraint(
    model,
    [(t, r, y) in mTechCapUp],
    vTechCap[(t, r, y)] <= (
        if haskey(pTechCapUp, (t, r, y))
            pTechCapUp[(t, r, y)]
        else
            pTechCapUpDef
        end
    )
);
en_flush_item()
# eqTechNewCapLo(tech, region, year)$mTechNewCapLo(tech, region, year)
en_begin("eqTechNewCapLo(tech, region, year)")
@constraint(
    model,
    [(t, r, y) in mTechNewCapLo],
    vTechNewCap[(t, r, y)] >=
    (
        if haskey(pTechNewCapLo, (t, r, y))
            pTechNewCapLo[(t, r, y)]
        else
            pTechNewCapLoDef
        end
    )
);
en_begin("eqTechNewCapFx(tech, region, year)")
@constraint(
    model,
    [(t, r, y) in mTechNewCapFx],
    vTechNewCap[(t, r, y)] ==
    (
        if haskey(pTechNewCapLo, (t, r, y))
            pTechNewCapLo[(t, r, y)]
        else
            pTechNewCapLoDef
        end
    )
);
en_flush_item()
# eqTechNewCapUp(tech, region, year)$mTechNewCapUp(tech, region, year)
en_begin("eqTechNewCapUp(tech, region, year)")
@constraint(
    model,
    [(t, r, y) in mTechNewCapUp],
    vTechNewCap[(t, r, y)] <=
    (
        if haskey(pTechNewCapUp, (t, r, y))
            pTechNewCapUp[(t, r, y)]
        else
            pTechNewCapUpDef
        end
    )
);
en_flush_item()
# eqTechRetiredNewCap(tech, region, year)$meqTechRetiredNewCap(tech, region, year)
en_begin("eqTechRetiredNewCap(tech, region, year)")
@constraint(
    model,
    [(t, r, y) in meqTechRetiredNewCap],
    sum(
        vTechRetiredNewCap[(t, r, y, yp)] * (
            if haskey(pPeriodLen, (yp))
                pPeriodLen[(yp)]
            else
                pPeriodLenDef
            end
        ) for yp in get(mvTechRetiredNewCap_ix3_012, (t, r, y), ())
    ) <= vTechNewCap[(t, r, y)] * (
        if haskey(pPeriodLen, (y))
            pPeriodLen[(y)]
        else
            pPeriodLenDef
        end
    )
);
en_flush_item()
# eqTechStockCap(tech, region, year)$mTechSpan(tech, region, year)
# The legacy fleet as a recursive balance: pTechStockSurv thins whatever is
# ACTUALLY standing, so a declining schedule can never block early retirement.
en_begin("eqTechStockCap(tech, region, year)")
@constraint(
    model,
    [(t, r, y) in mTechSpan],
    vTechStockCap[(t, r, y)] ==
    (if haskey(pTechStockSurv, (t, r, y)); pTechStockSurv[(t, r, y)]; else; pTechStockSurvDef; end) *
    sum(vTechStockCap[(t, r, yp)] for yp in year
        if ((yp, y) in mMilestoneNext && (t, r, yp) in mTechSpan)) +
    ((if haskey(pTechStockNew, (t, r, y)); pTechStockNew[(t, r, y)]; else; pTechStockNewDef; end) + (if y in mMilestoneFirst && haskey(pTechStock, (t, r, y)); pTechStock[(t, r, y)]; else; 0; end)) -
    (if (t, r, y) in mvTechRetiredStock; vTechRetiredStock[(t, r, y)]; else; 0; end) *
    (if haskey(pPeriodLen, (y)); pPeriodLen[(y)]; else; pPeriodLenDef; end)
);
en_flush_item()
# eqTechStockPhaseOut(tech, region, year)$mvTechPhaseOut(tech, region, year)
en_begin("eqTechStockPhaseOut(tech, region, year)")
@constraint(
    model,
    [(t, r, y) in mvTechPhaseOut],
    vTechStockPhaseOut[(t, r, y)] * (if haskey(pPeriodLen, (y)); pPeriodLen[(y)]; else; pPeriodLenDef; end) ==
    (1 - (if haskey(pTechStockSurv, (t, r, y)); pTechStockSurv[(t, r, y)]; else; pTechStockSurvDef; end)) *
    sum(vTechStockCap[(t, r, yp)] for yp in year
        if ((yp, y) in mMilestoneNext && (t, r, yp) in mTechSpan))
);
en_flush_item()
# eqTechRetUp(tech, region, year)$mTechRetUp(tech, region, year)
en_begin("eqTechRetUp(tech, region, year)")
@constraint(
    model,
    [(t, r, y) in mTechRetUp],
    (
        if (t, r, y) in mvTechRetiredStock
            vTechRetiredStock[(t, r, y)]
        else
            0
        end
    ) + sum(
        vTechRetiredNewCap[(t, r, yp, y)] for
        yp in year if (t, r, yp, y) in mvTechRetiredNewCap
    ) <= (
        if haskey(pTechRetUp, (t, r, y))
            pTechRetUp[(t, r, y)]
        else
            pTechRetUpDef
        end
    )
);
en_flush_item()
# eqTechRetLo(tech, region, year)$mTechRetLo(tech, region, year)
en_begin("eqTechRetLo(tech, region, year)")
@constraint(
    model,
    [(t, r, y) in mTechRetLo],
    (
        if (t, r, y) in mvTechRetiredStock
            vTechRetiredStock[(t, r, y)]
        else
            0
        end
    ) + sum(
        vTechRetiredNewCap[(t, r, yp, y)] for
        yp in year if (t, r, yp, y) in mvTechRetiredNewCap
    ) >= (
        if haskey(pTechRetLo, (t, r, y))
            pTechRetLo[(t, r, y)]
        else
            pTechRetLoDef
        end
    )
);
en_begin("eqTechRetFx(tech, region, year)")
@constraint(
    model,
    [(t, r, y) in mTechRetFx],
    (
        if (t, r, y) in mvTechRetiredStock
            vTechRetiredStock[(t, r, y)]
        else
            0
        end
    ) + sum(
        vTechRetiredNewCap[(t, r, yp, y)] for
        yp in year if (t, r, yp, y) in mvTechRetiredNewCap
    ) == (
        if haskey(pTechRetLo, (t, r, y))
            pTechRetLo[(t, r, y)]
        else
            pTechRetLoDef
        end
    )
);
en_flush_item()
# eqTechPhaseOut(t, region, year)
en_begin("eqTechPhaseOut(...)")
@constraint(
    model,
    [(t, r, y) in mvTechPhaseOut],
    vTechPhaseOut[(t, r, y)] * (
        if haskey(pPeriodLen, (y))
            pPeriodLen[(y)]
        else
            pPeriodLenDef
        end
    ) == sum(
        vTechCap[(t, r, yp)] for
        yp in year if ((yp, y) in mMilestoneNext && (t, r, yp) in mTechSpan)
    ) - vTechCap[(t, r, y)] + (if (t, r, y) in mTechNew
        vTechNewCap[(t, r, y)]
    else
        0
    end) * (
        if haskey(pPeriodLen, (y))
            pPeriodLen[(y)]
        else
            pPeriodLenDef
        end
    ) - (
        (if (t, r, y) in mvTechRetiredStock; vTechRetiredStock[(t, r, y)]; else; 0; end)
        + sum(
            vTechRetiredNewCap[(t, r, yp, y)] for
            yp in year if (t, r, yp, y) in mvTechRetiredNewCap
        )
    ) * (
        if haskey(pPeriodLen, (y))
            pPeriodLen[(y)]
        else
            pPeriodLenDef
        end
    ) + ((if haskey(pTechStockNew, (t, r, y)); pTechStockNew[(t, r, y)]; else; pTechStockNewDef; end) + (if y in mMilestoneFirst && haskey(pTechStock, (t, r, y)); pTechStock[(t, r, y)]; else; 0; end))
);
en_flush_item()
# eqStoragePhaseOut(st1, region, year)
en_begin("eqStoragePhaseOut(...)")
@constraint(
    model,
    [(st1, r, y) in mvStoragePhaseOut],
    vStoragePhaseOut[(st1, r, y)] * (
        if haskey(pPeriodLen, (y))
            pPeriodLen[(y)]
        else
            pPeriodLenDef
        end
    ) == sum(
        vStorageStgCap[(st1, r, yp)] for
        yp in year if ((yp, y) in mMilestoneNext && (st1, r, yp) in mStorageSpan)
    ) - vStorageStgCap[(st1, r, y)] + (if (st1, r, y) in mStorageStgNew
        vStorageStgNewCap[(st1, r, y)]
    else
        0
    end) * (
        if haskey(pPeriodLen, (y))
            pPeriodLen[(y)]
        else
            pPeriodLenDef
        end
    ) - (
        (if (st1, r, y) in mvStorageRetiredStock; vStorageStgRetiredStock[(st1, r, y)]; else; 0; end)
        + sum(
            vStorageStgRetiredNewCap[(st1, r, yp, y)] for
            yp in year if (st1, r, yp, y) in mvStorageRetiredNewCap
        )
    ) * (
        if haskey(pPeriodLen, (y))
            pPeriodLen[(y)]
        else
            pPeriodLenDef
        end
    ) + ((if haskey(pStorageStgStockNew, (st1, r, y)); pStorageStgStockNew[(st1, r, y)]; else; pStorageStgStockNewDef; end) + (if y in mMilestoneFirst && haskey(pStorageStgStock, (st1, r, y)); pStorageStgStock[(st1, r, y)]; else; 0; end))
);
# eqStorageStockPhaseOut -- what the schedule actually removed.
en_flush_item()
en_begin("eqStorageStockPhaseOut")
@constraint(
    model,
    [(st1, r, y) in mvStoragePhaseOut],
    vStorageStockPhaseOut[(st1, r, y)] * (if haskey(pPeriodLen, (y)); pPeriodLen[(y)]; else; pPeriodLenDef; end) ==
    (1 - (if haskey(pStorageStgStockSurv, (st1, r, y)); pStorageStgStockSurv[(st1, r, y)]; else; pStorageStgStockSurvDef; end)) *
    sum(vStorageStgStockCap[(st1, r, yp)] for yp in year
        if ((yp, y) in mMilestoneNext && (st1, r, yp) in mStorageSpan))
);
en_flush_item()
en_flush_item()
# eqStorageOutRetiredNewCap(stg, region, year)
en_begin("eqStorageOutRetiredNewCap(stg, region, year)")
@constraint(
    model,
    [(st1, r, y) in meqStorageRetiredNewCap],
    sum(
        vStorageOutRetiredNewCap[(st1, r, y, yp)] * (
            if haskey(pPeriodLen, (yp))
                pPeriodLen[(yp)]
            else
                pPeriodLenDef
            end
        ) for
        yp in year if (st1, r, y, yp) in mvStorageRetiredNewCap
    ) <= (
        if (st1, r, y) in mStorageOutNew
            vStorageOutNewCap[(st1, r, y)]
        else
            0
        end
    ) * (
        if haskey(pPeriodLen, (y))
            pPeriodLen[(y)]
        else
            pPeriodLenDef
        end
    )
);
en_flush_item()
# eqStorageOutStockCap -- the legacy fleet as a recursive balance.
en_begin("eqStorageOutStockCap")
@constraint(
    model,
    [(st1, r, y) in mStorageOutCap],
    vStorageOutStockCap[(st1, r, y)] ==
    (if haskey(pStorageOutStockSurv, (st1, r, y)); pStorageOutStockSurv[(st1, r, y)]; else; pStorageOutStockSurvDef; end) *
    sum(vStorageOutStockCap[(st1, r, yp)] for yp in year
        if ((yp, y) in mMilestoneNext && (st1, r, yp) in mStorageOutCap)) +
    ((if haskey(pStorageOutStockNew, (st1, r, y)); pStorageOutStockNew[(st1, r, y)]; else; pStorageOutStockNewDef; end) + (if y in mMilestoneFirst && haskey(pStorageOutStock, (st1, r, y)); pStorageOutStock[(st1, r, y)]; else; 0; end)) -
    (if (st1, r, y) in mvStorageRetiredStock; vStorageOutRetiredStock[(st1, r, y)]; else; 0; end) * (if haskey(pPeriodLen, (y)); pPeriodLen[(y)]; else; pPeriodLenDef; end)
);
en_flush_item()
# eqStorageOutRetUp(stg, region, year)
en_begin("eqStorageOutRetUp(stg, region, year)")
@constraint(
    model,
    [(st1, r, y) in mStorageOutRetUp],
    (
        if (st1, r, y) in mvStorageRetiredStock
            vStorageOutRetiredStock[(st1, r, y)]
        else
            0
        end
    ) + sum(
        vStorageOutRetiredNewCap[(st1, r, yp, y)] for
        yp in year if (st1, r, yp, y) in mvStorageRetiredNewCap
    ) <= (
        if haskey(pStorageOutRetUp, (st1, r, y))
            pStorageOutRetUp[(st1, r, y)]
        else
            pStorageOutRetUpDef
        end
    )
);
en_flush_item()
# eqStorageOutRetLo(stg, region, year)
en_begin("eqStorageOutRetLo(stg, region, year)")
@constraint(
    model,
    [(st1, r, y) in mStorageOutRetLo],
    (
        if (st1, r, y) in mvStorageRetiredStock
            vStorageOutRetiredStock[(st1, r, y)]
        else
            0
        end
    ) + sum(
        vStorageOutRetiredNewCap[(st1, r, yp, y)] for
        yp in year if (st1, r, yp, y) in mvStorageRetiredNewCap
    ) >= (
        if haskey(pStorageOutRetLo, (st1, r, y))
            pStorageOutRetLo[(st1, r, y)]
        else
            pStorageOutRetLoDef
        end
    )
);
en_begin("eqStorageOutRetFx(stg, region, year)")
@constraint(
    model,
    [(st1, r, y) in mStorageOutRetFx],
    (
        if (st1, r, y) in mvStorageRetiredStock
            vStorageOutRetiredStock[(st1, r, y)]
        else
            0
        end
    ) + sum(
        vStorageOutRetiredNewCap[(st1, r, yp, y)] for
        yp in year if (st1, r, yp, y) in mvStorageRetiredNewCap
    ) == (
        if haskey(pStorageOutRetLo, (st1, r, y))
            pStorageOutRetLo[(st1, r, y)]
        else
            pStorageOutRetLoDef
        end
    )
);
en_flush_item()
# eqStorageInpRetiredNewCap(stg, region, year)
en_begin("eqStorageInpRetiredNewCap(stg, region, year)")
@constraint(
    model,
    [(st1, r, y) in meqStorageRetiredNewCap],
    sum(
        vStorageInpRetiredNewCap[(st1, r, y, yp)] * (
            if haskey(pPeriodLen, (yp))
                pPeriodLen[(yp)]
            else
                pPeriodLenDef
            end
        ) for
        yp in year if (st1, r, y, yp) in mvStorageRetiredNewCap
    ) <= (
        if (st1, r, y) in mStorageInpNew
            vStorageInpNewCap[(st1, r, y)]
        else
            0
        end
    ) * (
        if haskey(pPeriodLen, (y))
            pPeriodLen[(y)]
        else
            pPeriodLenDef
        end
    )
);
en_flush_item()
# eqStorageInpStockCap -- the legacy fleet as a recursive balance.
en_begin("eqStorageInpStockCap")
@constraint(
    model,
    [(st1, r, y) in mStorageInpCap],
    vStorageInpStockCap[(st1, r, y)] ==
    (if haskey(pStorageInpStockSurv, (st1, r, y)); pStorageInpStockSurv[(st1, r, y)]; else; pStorageInpStockSurvDef; end) *
    sum(vStorageInpStockCap[(st1, r, yp)] for yp in year
        if ((yp, y) in mMilestoneNext && (st1, r, yp) in mStorageInpCap)) +
    ((if haskey(pStorageInpStockNew, (st1, r, y)); pStorageInpStockNew[(st1, r, y)]; else; pStorageInpStockNewDef; end) + (if y in mMilestoneFirst && haskey(pStorageInpStock, (st1, r, y)); pStorageInpStock[(st1, r, y)]; else; 0; end)) -
    (if (st1, r, y) in mvStorageRetiredStock; vStorageInpRetiredStock[(st1, r, y)]; else; 0; end) * (if haskey(pPeriodLen, (y)); pPeriodLen[(y)]; else; pPeriodLenDef; end)
);
en_flush_item()
# eqStorageInpRetUp(stg, region, year)
en_begin("eqStorageInpRetUp(stg, region, year)")
@constraint(
    model,
    [(st1, r, y) in mStorageInpRetUp],
    (
        if (st1, r, y) in mvStorageRetiredStock
            vStorageInpRetiredStock[(st1, r, y)]
        else
            0
        end
    ) + sum(
        vStorageInpRetiredNewCap[(st1, r, yp, y)] for
        yp in year if (st1, r, yp, y) in mvStorageRetiredNewCap
    ) <= (
        if haskey(pStorageInpRetUp, (st1, r, y))
            pStorageInpRetUp[(st1, r, y)]
        else
            pStorageInpRetUpDef
        end
    )
);
en_flush_item()
# eqStorageInpRetLo(stg, region, year)
en_begin("eqStorageInpRetLo(stg, region, year)")
@constraint(
    model,
    [(st1, r, y) in mStorageInpRetLo],
    (
        if (st1, r, y) in mvStorageRetiredStock
            vStorageInpRetiredStock[(st1, r, y)]
        else
            0
        end
    ) + sum(
        vStorageInpRetiredNewCap[(st1, r, yp, y)] for
        yp in year if (st1, r, yp, y) in mvStorageRetiredNewCap
    ) >= (
        if haskey(pStorageInpRetLo, (st1, r, y))
            pStorageInpRetLo[(st1, r, y)]
        else
            pStorageInpRetLoDef
        end
    )
);
en_begin("eqStorageInpRetFx(stg, region, year)")
@constraint(
    model,
    [(st1, r, y) in mStorageInpRetFx],
    (
        if (st1, r, y) in mvStorageRetiredStock
            vStorageInpRetiredStock[(st1, r, y)]
        else
            0
        end
    ) + sum(
        vStorageInpRetiredNewCap[(st1, r, yp, y)] for
        yp in year if (st1, r, yp, y) in mvStorageRetiredNewCap
    ) == (
        if haskey(pStorageInpRetLo, (st1, r, y))
            pStorageInpRetLo[(st1, r, y)]
        else
            pStorageInpRetLoDef
        end
    )
);
en_flush_item()
# eqStorageStgRetiredNewCap(stg, region, year)
en_begin("eqStorageStgRetiredNewCap(stg, region, year)")
@constraint(
    model,
    [(st1, r, y) in meqStorageRetiredNewCap],
    sum(
        vStorageStgRetiredNewCap[(st1, r, y, yp)] * (
            if haskey(pPeriodLen, (yp))
                pPeriodLen[(yp)]
            else
                pPeriodLenDef
            end
        ) for
        yp in year if (st1, r, y, yp) in mvStorageRetiredNewCap
    ) <= (
        if (st1, r, y) in mStorageStgNew
            vStorageStgNewCap[(st1, r, y)]
        else
            0
        end
    ) * (
        if haskey(pPeriodLen, (y))
            pPeriodLen[(y)]
        else
            pPeriodLenDef
        end
    )
);
en_flush_item()
# eqStorageStgStockCap -- the legacy fleet as a recursive balance.
en_begin("eqStorageStgStockCap")
@constraint(
    model,
    [(st1, r, y) in mStorageStgCap],
    vStorageStgStockCap[(st1, r, y)] ==
    (if haskey(pStorageStgStockSurv, (st1, r, y)); pStorageStgStockSurv[(st1, r, y)]; else; pStorageStgStockSurvDef; end) *
    sum(vStorageStgStockCap[(st1, r, yp)] for yp in year
        if ((yp, y) in mMilestoneNext && (st1, r, yp) in mStorageStgCap)) +
    ((if haskey(pStorageStgStockNew, (st1, r, y)); pStorageStgStockNew[(st1, r, y)]; else; pStorageStgStockNewDef; end) + (if y in mMilestoneFirst && haskey(pStorageStgStock, (st1, r, y)); pStorageStgStock[(st1, r, y)]; else; 0; end)) -
    (if (st1, r, y) in mvStorageRetiredStock; vStorageStgRetiredStock[(st1, r, y)]; else; 0; end) * (if haskey(pPeriodLen, (y)); pPeriodLen[(y)]; else; pPeriodLenDef; end)
);
en_flush_item()
# eqStorageStgRetUp(stg, region, year)
en_begin("eqStorageStgRetUp(stg, region, year)")
@constraint(
    model,
    [(st1, r, y) in mStorageStgRetUp],
    (
        if (st1, r, y) in mvStorageRetiredStock
            vStorageStgRetiredStock[(st1, r, y)]
        else
            0
        end
    ) + sum(
        vStorageStgRetiredNewCap[(st1, r, yp, y)] for
        yp in year if (st1, r, yp, y) in mvStorageRetiredNewCap
    ) <= (
        if haskey(pStorageStgRetUp, (st1, r, y))
            pStorageStgRetUp[(st1, r, y)]
        else
            pStorageStgRetUpDef
        end
    )
);
en_flush_item()
# eqStorageStgRetLo(stg, region, year)
en_begin("eqStorageStgRetLo(stg, region, year)")
@constraint(
    model,
    [(st1, r, y) in mStorageStgRetLo],
    (
        if (st1, r, y) in mvStorageRetiredStock
            vStorageStgRetiredStock[(st1, r, y)]
        else
            0
        end
    ) + sum(
        vStorageStgRetiredNewCap[(st1, r, yp, y)] for
        yp in year if (st1, r, yp, y) in mvStorageRetiredNewCap
    ) >= (
        if haskey(pStorageStgRetLo, (st1, r, y))
            pStorageStgRetLo[(st1, r, y)]
        else
            pStorageStgRetLoDef
        end
    )
);
en_begin("eqStorageStgRetFx(stg, region, year)")
@constraint(
    model,
    [(st1, r, y) in mStorageStgRetFx],
    (
        if (st1, r, y) in mvStorageRetiredStock
            vStorageStgRetiredStock[(st1, r, y)]
        else
            0
        end
    ) + sum(
        vStorageStgRetiredNewCap[(st1, r, yp, y)] for
        yp in year if (st1, r, yp, y) in mvStorageRetiredNewCap
    ) == (
        if haskey(pStorageStgRetLo, (st1, r, y))
            pStorageStgRetLo[(st1, r, y)]
        else
            pStorageStgRetLoDef
        end
    )
);
en_flush_item()
# eqStorageRetCost(stg, region, year)
en_begin("eqStorageRetCost(stg, region, year)")
@constraint(
    model,
    [(st1, r, y) in mStorageRetCost],
    vStorageRetCost[(st1, r, y)] ==
    (
        if haskey(pStorageOutRetCost, (st1, r, y))
            pStorageOutRetCost[(st1, r, y)]
        else
            pStorageOutRetCostDef
        end
    ) * (
        (
            if (st1, r, y) in mvStorageRetiredStock
                vStorageOutRetiredStock[(st1, r, y)]
            else
                0
            end
        ) + sum(
            vStorageOutRetiredNewCap[(st1, r, yp, y)] for
            yp in year if (st1, r, yp, y) in mvStorageRetiredNewCap
        )
    ) +
    (
        if haskey(pStorageInpRetCost, (st1, r, y))
            pStorageInpRetCost[(st1, r, y)]
        else
            pStorageInpRetCostDef
        end
    ) * (
        (
            if (st1, r, y) in mvStorageRetiredStock
                vStorageInpRetiredStock[(st1, r, y)]
            else
                0
            end
        ) + sum(
            vStorageInpRetiredNewCap[(st1, r, yp, y)] for
            yp in year if (st1, r, yp, y) in mvStorageRetiredNewCap
        )
    ) +
    (
        if haskey(pStorageStgRetCost, (st1, r, y))
            pStorageStgRetCost[(st1, r, y)]
        else
            pStorageStgRetCostDef
        end
    ) * (
        (
            if (st1, r, y) in mvStorageRetiredStock
                vStorageStgRetiredStock[(st1, r, y)]
            else
                0
            end
        ) + sum(
            vStorageStgRetiredNewCap[(st1, r, yp, y)] for
            yp in year if (st1, r, yp, y) in mvStorageRetiredNewCap
        )
    )
);
en_flush_item()
# eqTradeRetiredNewCap(trade, year)
en_begin("eqTradeRetiredNewCap(trade, year)")
@constraint(
    model,
    [(t1, y) in meqTradeRetiredNewCap],
    sum(
        vTradeRetiredNewCap[(t1, y, yp)] * (
            if haskey(pPeriodLen, (yp))
                pPeriodLen[(yp)]
            else
                pPeriodLenDef
            end
        ) for
        yp in year if (t1, y, yp) in mvTradeRetiredNewCap
    ) <= (
        if (t1, y) in mTradeNew
            vTradeNewCap[(t1, y)]
        else
            0
        end
    ) * (
        if haskey(pPeriodLen, (y))
            pPeriodLen[(y)]
        else
            pPeriodLenDef
        end
    )
);
en_flush_item()
# eqTradeStockCap -- the legacy fleet as a recursive balance.
en_begin("eqTradeStockCap")
@constraint(
    model,
    [(t1, y) in mTradeSpan],
    vTradeStockCap[(t1, y)] ==
    (if haskey(pTradeStockSurv, (t1, y)); pTradeStockSurv[(t1, y)]; else; pTradeStockSurvDef; end) *
    sum(vTradeStockCap[(t1, yp)] for yp in year
        if ((yp, y) in mMilestoneNext && (t1, yp) in mTradeSpan)) +
    ((if haskey(pTradeStockNew, (t1, y)); pTradeStockNew[(t1, y)]; else; pTradeStockNewDef; end) + (if y in mMilestoneFirst && haskey(pTradeStock, (t1, y)); pTradeStock[(t1, y)]; else; 0; end)) -
    (if (t1, y) in mvTradeRetiredStock; vTradeRetiredStock[(t1, y)]; else; 0; end) * (if haskey(pPeriodLen, (y)); pPeriodLen[(y)]; else; pPeriodLenDef; end)
);
# eqTradePhaseOut -- end-of-life departure, read off the capacity balance.
en_flush_item()
en_begin("eqTradePhaseOut")
@constraint(
    model,
    [(t1, y) in mvTradePhaseOut],
    vTradePhaseOut[(t1, y)] * (if haskey(pPeriodLen, (y)); pPeriodLen[(y)]; else; pPeriodLenDef; end) ==
    sum(vTradeCap[(t1, yp)] for yp in year
        if ((yp, y) in mMilestoneNext && (t1, yp) in mTradeSpan)) -
    vTradeCap[(t1, y)] + (if (t1, y) in mTradeNew; vTradeNewCap[(t1, y)]; else; 0; end) * (if haskey(pPeriodLen, (y)); pPeriodLen[(y)]; else; pPeriodLenDef; end) -
    ((if (t1, y) in mvTradeRetiredStock; vTradeRetiredStock[(t1, y)]; else; 0; end) +
     sum(vTradeRetiredNewCap[(t1, yp, y)] for yp in year
         if (t1, yp, y) in mvTradeRetiredNewCap)) * (if haskey(pPeriodLen, (y)); pPeriodLen[(y)]; else; pPeriodLenDef; end) +
    ((if haskey(pTradeStockNew, (t1, y)); pTradeStockNew[(t1, y)]; else; pTradeStockNewDef; end) + (if y in mMilestoneFirst && haskey(pTradeStock, (t1, y)); pTradeStock[(t1, y)]; else; 0; end))
);
en_flush_item()
# eqTradeStockPhaseOut -- what the schedule actually removed.
en_begin("eqTradeStockPhaseOut")
@constraint(
    model,
    [(t1, y) in mvTradePhaseOut],
    vTradeStockPhaseOut[(t1, y)] * (if haskey(pPeriodLen, (y)); pPeriodLen[(y)]; else; pPeriodLenDef; end) ==
    (1 - (if haskey(pTradeStockSurv, (t1, y)); pTradeStockSurv[(t1, y)]; else; pTradeStockSurvDef; end)) *
    sum(vTradeStockCap[(t1, yp)] for yp in year
        if ((yp, y) in mMilestoneNext && (t1, yp) in mTradeSpan))
);
en_flush_item()
en_flush_item()
# eqTradeRetUp(trade, year)
en_begin("eqTradeRetUp(trade, year)")
@constraint(
    model,
    [(t1, y) in mTradeRetUp],
    (
        if (t1, y) in mvTradeRetiredStock
            vTradeRetiredStock[(t1, y)]
        else
            0
        end
    ) + sum(
        vTradeRetiredNewCap[(t1, yp, y)] for
        yp in year if (t1, yp, y) in mvTradeRetiredNewCap
    ) <= (
        if haskey(pTradeRetUp, (t1, y))
            pTradeRetUp[(t1, y)]
        else
            pTradeRetUpDef
        end
    )
);
en_flush_item()
# eqTradeRetLo(trade, year)
en_begin("eqTradeRetLo(trade, year)")
@constraint(
    model,
    [(t1, y) in mTradeRetLo],
    (
        if (t1, y) in mvTradeRetiredStock
            vTradeRetiredStock[(t1, y)]
        else
            0
        end
    ) + sum(
        vTradeRetiredNewCap[(t1, yp, y)] for
        yp in year if (t1, yp, y) in mvTradeRetiredNewCap
    ) >= (
        if haskey(pTradeRetLo, (t1, y))
            pTradeRetLo[(t1, y)]
        else
            pTradeRetLoDef
        end
    )
);
en_begin("eqTradeRetFx(trade, year)")
@constraint(
    model,
    [(t1, y) in mTradeRetFx],
    (
        if (t1, y) in mvTradeRetiredStock
            vTradeRetiredStock[(t1, y)]
        else
            0
        end
    ) + sum(
        vTradeRetiredNewCap[(t1, yp, y)] for
        yp in year if (t1, yp, y) in mvTradeRetiredNewCap
    ) == (
        if haskey(pTradeRetLo, (t1, y))
            pTradeRetLo[(t1, y)]
        else
            pTradeRetLoDef
        end
    )
);
en_flush_item()
# eqTradeRetCost(trade, region, year)
en_begin("eqTradeRetCost(trade, region, year)")
@constraint(
    model,
    [(t1, r, y) in mTradeRetCost],
    vTradeRetCost[(t1, r, y)] == (
        if haskey(pTradeRetCost, (t1, r, y))
            pTradeRetCost[(t1, r, y)]
        else
            pTradeRetCostDef
        end
    ) * (
        (
            if (t1, y) in mvTradeRetiredStock
                vTradeRetiredStock[(t1, y)]
            else
                0
            end
        ) + sum(
            vTradeRetiredNewCap[(t1, yp, y)] for
            yp in year if (t1, yp, y) in mvTradeRetiredNewCap
        )
    )
);
en_flush_item()
# eqTechRetCost(tech, region, year)$mTechRetCost(tech, region, year)
en_begin("eqTechRetCost(tech, region, year)")
@constraint(
    model,
    [(t, r, y) in mTechRetCost],
    vTechRetCost[(t, r, y)] ==
    (
        if haskey(pTechRetCost, (t, r, y))
            pTechRetCost[(t, r, y)]
        else
            pTechRetCostDef
        end
    ) * (
        if (t, r, y) in mvTechRetiredStock
            vTechRetiredStock[(t, r, y)]
        else
            0
        end
    ) + sum(
        (
            if haskey(pTechRetCost, (t, r, y))
                pTechRetCost[(t, r, y)]
            else
                pTechRetCostDef
            end
        ) * (
            if (t, r, yp, y) in mvTechRetiredNewCap
                vTechRetiredNewCap[(t, r, yp, y)]
            else
                0
            end
        ) for yp in get(mvTechRetiredNewCap_ix2_013, (t, r, y), ())
    )
);
en_flush_item()
# eqTechEac(tech, region, year)$mTechSpan(tech, region, year)
en_begin("eqTechEac(tech, region, year)")
# [eac-fix] vintaged new-capacity form (pTechEac applies to NEW capacity only)
# vTechNewCap is an annual build rate; pPeriodLen[yp] converts it to the
# vintage's standing capacity (the same accumulation as eqTechCap).
@constraint(
    model,
    [(t, r, y) in mTechEac],
    vTechEac[(t, r, y)] == sum(
        (
            if haskey(pTechEac, (t, r, yp))
                pTechEac[(t, r, yp)]
            else
                pTechEacDef
            end
        ) * (
            (
                if haskey(pPeriodLen, (yp))
                    pPeriodLen[(yp)]
                else
                    pPeriodLenDef
                end
            ) * vTechNewCap[(t, r, yp)] - sum(
                vTechRetiredNewCap[(t, r, yp, ye)] * (
                    if haskey(pPeriodLen, (ye))
                        pPeriodLen[(ye)]
                    else
                        pPeriodLenDef
                    end
                ) for ye in year if
                ((t, r, yp, ye) in mvTechRetiredNewCap && ordYear[(y)] >= ordYear[(ye)]);
                init = 0
            )
        # the annuity is charged over the cost-recovery period: the payback
        # where one is set, otherwise the operational life (mTechEacCohort)
        ) for yp in year if (t, r, yp, y) in mTechEacCohort;
        init = 0
    )
);
en_flush_item()
# eqTechInv(tech, region, year)$mTechInv(tech, region, year)
en_begin("eqTechInv(tech, region, year)")
@constraint(
    model,
    [(t, r, y) in mTechInv],
    vTechInv[(t, r, y)] ==
    (
        if haskey(pTechInvcost, (t, r, y))
            pTechInvcost[(t, r, y)]
        else
            pTechInvcostDef
        end
    ) * vTechNewCap[(t, r, y)]
);
en_flush_item()
# eqTechFixom(tech, region, year)$mTechFixom(tech, region, year)
en_begin("eqTechFixom(tech, region, year)")
@constraint(
    model,
    [(t, r, y) in mTechFixom],
    vTechFixom[(t, r, y)] == (
        if haskey(pTechFixom, (t, r, y))
            pTechFixom[(t, r, y)]
        else
            pTechFixomDef
        end
    ) * vTechCap[(t, r, y)]
);
en_flush_item()
# eqTechVarom(tech, region, year)$mTechVarom(tech, region, year)
en_begin("eqTechVarom(tech, region, year)")
@constraint(
    model,
    [(t, r, y) in mTechVarom],
    vTechVarom[(t, r, y)] == sum(
        (
            if haskey(pTechVarom, (t, r, y, s))
                pTechVarom[(t, r, y, s)]
            else
                pTechVaromDef
            end
        ) *
        (
            if haskey(pTimesliceWeight, (y, s))
                pTimesliceWeight[(y, s)]
            else
                pTimesliceWeightDef
            end
        ) *
        sum((haskey(pWyearWeight, (wy, y)) ? pWyearWeight[(wy, y)] : pWyearWeightDef) * vTechAct[(t, r, y, s), wy] for wy in wyear if (wy, y) in mWyearYear; init = 0) +
        sum(
            (
                if haskey(pTechCvarom, (t, c, r, y, s))
                    pTechCvarom[(t, c, r, y, s)]
                else
                    pTechCvaromDef
                end
            ) *
            (
                if haskey(pTimesliceWeight, (y, s))
                    pTimesliceWeight[(y, s)]
                else
                    pTimesliceWeightDef
                end
            ) *
            (
                if (t, c, r, y, s) in mvTechInp
                    sum((haskey(pWyearWeight, (wy, y)) ? pWyearWeight[(wy, y)] : pWyearWeightDef) * vTechInp[(t, c, r, y, s), wy] for wy in wyear if (wy, y) in mWyearYear; init = 0)
                else
                    0
                end
            ) +
            sum(
                (
                    if haskey(pTechCvarom, (t, c, r, y, s))
                        pTechCvarom[(t, c, r, y, s)]
                    else
                        pTechCvaromDef
                    end
                ) * (
                    if haskey(pTimesliceWeight, (y, s))
                        pTimesliceWeight[(y, s)]
                    else
                        pTimesliceWeightDef
                    end
                ) * sum((haskey(pWyearWeight, (wy, y)) ? pWyearWeight[(wy, y)] : pWyearWeightDef) * vTechInp[(t, c, rp, y, s), wy] for wy in wyear if (wy, y) in mWyearYear; init = 0) for
                rp in get(mTechProcAggRegion_ix, (t, c, r), ())
            ) +
            sum(
                (
                    if haskey(pTechCvarom, (t, c, r, y, s))
                        pTechCvarom[(t, c, r, y, s)]
                    else
                        pTechCvaromDef
                    end
                ) * (
                    if haskey(pTimesliceWeight, (y, sp))
                        pTimesliceWeight[(y, sp)]
                    else
                        pTimesliceWeightDef
                    end
                ) * sum((haskey(pWyearWeight, (wy, y)) ? pWyearWeight[(wy, y)] : pWyearWeightDef) * vTechInp[(t, c, r, y, sp), wy] for wy in wyear if (wy, y) in mWyearYear; init = 0) for
                sp in get(mTechProcAggTimeslice_ix, (t, c, s), ())
            ) for c in get(mTechInpComm_ix1_0, t, ())
        ) +
        sum(
            (
                if haskey(pTechCvarom, (t, c, r, y, s))
                    pTechCvarom[(t, c, r, y, s)]
                else
                    pTechCvaromDef
                end
            ) *
            (
                if haskey(pTimesliceWeight, (y, s))
                    pTimesliceWeight[(y, s)]
                else
                    pTimesliceWeightDef
                end
            ) *
            sum((haskey(pWyearWeight, (wy, y)) ? pWyearWeight[(wy, y)] : pWyearWeightDef) * vTechOut[(t, c, r, y, s), wy] for wy in wyear if (wy, y) in mWyearYear; init = 0) for c in get(mTechOutComm_ix, t, ())
        ) for s in get(mTechTimeslice_ix, t, ())
    ) +
    # aux flows sit at their commodity's slices, not the technology's
    sum(
        (if haskey(pTechAvarom, (t, c, r, y, s)) pTechAvarom[(t, c, r, y, s)] else pTechAvaromDef end) *
        (if haskey(pTimesliceWeight, (y, s)) pTimesliceWeight[(y, s)] else pTimesliceWeightDef end) *
        sum((haskey(pWyearWeight, (wy, y)) ? pWyearWeight[(wy, y)] : pWyearWeightDef) * vTechAOut[(t, c, r, y, s), wy] for wy in wyear if (wy, y) in mWyearYear; init = 0) for (c, s) in get(mvTechAOut_ix3, (t, r, y), ());
        init = 0
    ) +
    sum(
        (if haskey(pTechAvarom, (t, c, r, y, s)) pTechAvarom[(t, c, r, y, s)] else pTechAvaromDef end) *
        (if haskey(pTimesliceWeight, (y, s)) pTimesliceWeight[(y, s)] else pTimesliceWeightDef end) *
        sum((haskey(pWyearWeight, (wy, y)) ? pWyearWeight[(wy, y)] : pWyearWeightDef) * vTechAInp[(t, c, r, y, s), wy] for wy in wyear if (wy, y) in mWyearYear; init = 0) for (c, s) in get(mvTechAInp_ix3, (t, r, y), ());
        init = 0
    )
);
en_flush_item()
# eqSupAvaUp(sup, comm, region, year, timeslice)$mSupAvaUp(sup, comm, region, year, timeslice)
en_begin("eqSupAvaUp(sup, comm, region, year, timeslice)")
@constraint(
    model,
    [(s1, c, r, y, s) in mSupAvaUp, wy in wyear; (wy, y) in mWyearYear],
    vSupOut[(s1, c, r, y, s), wy] <=
    (
        if haskey(pSupAvaUp, (s1, c, r, y, s))
            pSupAvaUp[(s1, c, r, y, s)]
        else
            pSupAvaUpDef
        end
    ) * prod(
        (
            if haskey(pSupWeatherUp, (wth1, s1))
                pSupWeatherUp[(wth1, s1)]
            else
                pSupWeatherUpDef
            end
        ) * (
            sum(
                sum((haskey(pWeather, (wth1, wy, rw, y, sw)) ? pWeather[(wth1, wy, rw, y, sw)] : pWeatherDef) for sw in get(mTimesliceAncestorE_ix, s, ()); init = 0) for rw in get(mWeatherRegionAt_ix, (wth1, r), ())
            ; init = 0)
        ) for wth1 in get(mSupWeatherUp_ix, s1, ())
    ; init = 1)
);
en_flush_item()
# eqSupAvaLo(sup, comm, region, year, timeslice)$meqSupAvaLo(sup, comm, region, year, timeslice)
en_begin("eqSupAvaLo(sup, comm, region, year, timeslice)")
@constraint(
    model,
    [(s1, c, r, y, s) in meqSupAvaLo, wy in wyear; (wy, y) in mWyearYear],
    vSupOut[(s1, c, r, y, s), wy] >=
    (
        if haskey(pSupAvaLo, (s1, c, r, y, s))
            pSupAvaLo[(s1, c, r, y, s)]
        else
            pSupAvaLoDef
        end
    ) * prod(
        (
            if haskey(pSupWeatherLo, (wth1, s1))
                pSupWeatherLo[(wth1, s1)]
            else
                pSupWeatherLoDef
            end
        ) * (
            sum(
                sum((haskey(pWeather, (wth1, wy, rw, y, sw)) ? pWeather[(wth1, wy, rw, y, sw)] : pWeatherDef) for sw in get(mTimesliceAncestorE_ix, s, ()); init = 0) for rw in get(mWeatherRegionAt_ix, (wth1, r), ())
            ; init = 0)
        ) for wth1 in get(mSupWeatherLo_ix, s1, ())
    ; init = 1)
);
en_begin("eqSupAvaFx(sup, comm, region, year, timeslice)")
@constraint(
    model,
    [(s1, c, r, y, s) in meqSupAvaFx, wy in wyear; (wy, y) in mWyearYear],
    vSupOut[(s1, c, r, y, s), wy] ==
    (
        if haskey(pSupAvaLo, (s1, c, r, y, s))
            pSupAvaLo[(s1, c, r, y, s)]
        else
            pSupAvaLoDef
        end
    ) * prod(
        (
            if haskey(pSupWeatherLo, (wth1, s1))
                pSupWeatherLo[(wth1, s1)]
            else
                pSupWeatherLoDef
            end
        ) * (
            sum(
                sum((haskey(pWeather, (wth1, wy, rw, y, sw)) ? pWeather[(wth1, wy, rw, y, sw)] : pWeatherDef) for sw in get(mTimesliceAncestorE_ix, s, ()); init = 0) for rw in get(mWeatherRegionAt_ix, (wth1, r), ())
            ; init = 0)
        ) for wth1 in get(mSupWeatherLo_ix, s1, ())
    ; init = 1)
);
en_flush_item()
# eqSupReserve(sup, comm, region)$mvSupReserve(sup, comm, region)
en_begin("eqSupReserve(sup, comm, region)")
@constraint(
    model,
    [(s1, c, r) in mvSupReserve],
    vSupReserve[(s1, c, r)] == sum(
        (
            if haskey(pPeriodLen, (y))
                pPeriodLen[(y)]
            else
                pPeriodLenDef
            end
        ) *
        (
            if haskey(pTimesliceWeight, (y, s))
                pTimesliceWeight[(y, s)]
            else
                pTimesliceWeightDef
            end
        ) *
        sum((haskey(pWyearWeight, (wy, y)) ? pWyearWeight[(wy, y)] : pWyearWeightDef) * vSupOut[(s1, c, r, y, s), wy] for wy in wyear if (wy, y) in mWyearYear; init = 0) for y in year for
        s in timeslice if (s1, c, r, y, s) in mSupAva
    )
);
en_flush_item()
# eqSupReserveUp(sup, comm, region)$mSupReserveUp(sup, comm, region)
en_begin("eqSupReserveUp(sup, comm, region)")
@constraint(
    model,
    [(s1, c, r) in mSupReserveUp],
    vSupReserve[(s1, c, r)] <= (
        if haskey(pSupReserveUp, (s1, c, r))
            pSupReserveUp[(s1, c, r)]
        else
            pSupReserveUpDef
        end
    )
);
en_flush_item()
# eqSupReserveLo(sup, comm, region)$meqSupReserveLo(sup, comm, region)
en_begin("eqSupReserveLo(sup, comm, region)")
@constraint(
    model,
    [(s1, c, r) in meqSupReserveLo],
    vSupReserve[(s1, c, r)] >= (
        if haskey(pSupReserveLo, (s1, c, r))
            pSupReserveLo[(s1, c, r)]
        else
            pSupReserveLoDef
        end
    )
);
en_begin("eqSupReserveFx(sup, comm, region)")
@constraint(
    model,
    [(s1, c, r) in meqSupReserveFx],
    vSupReserve[(s1, c, r)] == (
        if haskey(pSupReserveLo, (s1, c, r))
            pSupReserveLo[(s1, c, r)]
        else
            pSupReserveLoDef
        end
    )
);
en_flush_item()
# eqSupCost(sup, region, year)$mvSupCost(sup, region, year)
en_begin("eqSupCost(sup, region, year)")
@constraint(
    model,
    [(s1, r, y) in mvSupCost],
    vSupCost[(s1, r, y)] == sum(
        (
            if haskey(pSupCost, (s1, c, r, y, s))
                pSupCost[(s1, c, r, y, s)]
            else
                pSupCostDef
            end
        ) *
        (
            if haskey(pTimesliceWeight, (y, s))
                pTimesliceWeight[(y, s)]
            else
                pTimesliceWeightDef
            end
        ) *
        sum((haskey(pWyearWeight, (wy, y)) ? pWyearWeight[(wy, y)] : pWyearWeightDef) * vSupOut[(s1, c, r, y, s), wy] for wy in wyear if (wy, y) in mWyearYear; init = 0) for c in comm for
        s in timeslice if (s1, c, r, y, s) in mSupAva
    )
);
en_flush_item()
# eqDemInp(comm, region, year, timeslice)$mvDemInp(comm, region, year, timeslice)
en_begin("eqDemInp(comm, region, year, timeslice)")
@constraint(
    model,
    [(c, r, y, s) in mvDemInp, wy in wyear; (wy, y) in mWyearYear],
    vDemInp[(c, r, y, s), wy] == sum((
        if haskey(pDemand, (d, c, r, y, s))
            pDemand[(d, c, r, y, s)]
        else
            pDemandDef
        end
    ) * (
        if haskey(pDemScale, (d, r, y))
            pDemScale[(d, r, y)]
        else
            pDemScaleDef
        end
    ) * prod(
        (
            if haskey(pDemWeather, (wth1, d))
                pDemWeather[(wth1, d)]
            else
                pDemWeatherDef
            end
        ) * (
            sum(
                sum((haskey(pWeather, (wth1, wy, rw, y, sw)) ? pWeather[(wth1, wy, rw, y, sw)] : pWeatherDef) for sw in get(mTimesliceAncestorE_ix, s, ()); init = 0) for rw in get(mWeatherRegionAt_ix, (wth1, r), ())
            ; init = 0)
        ) for wth1 in get(mDemWeather_ix, d, ())
    ; init = 1) for d in get(mDemComm_ix, c, ()))
);
en_flush_item()
# eqAggOutTot(comm, region, year, timeslice)$mAggOut(comm, region, year, timeslice)
en_begin("eqAggOutTot(comm, region, year, timeslice)")
@constraint(
    model,
    [(c, r, y, s) in mAggOut, wy in wyear; (wy, y) in mWyearYear],
    vAggOutTot[(c, r, y, s), wy] == sum(
        (
            if haskey(pAggregateFactor, (c, cp))
                pAggregateFactor[(c, cp)]
            else
                pAggregateFactorDef
            end
        ) * sum(
            (
                if haskey(pTimesliceAgg, (y, s, sp))
                    pTimesliceAgg[(y, s, sp)]
                else
                    pTimesliceAggDef
                end
            ) * (
                if (cp, r, y, sp) in mvOutTot
                    vOutTot[(cp, r, y, sp), wy]
                else
                    0
                end
            ) for sp in timeslice if (
                (c, r, y, sp) in mvOutTot &&
                (s, sp) in mTimesliceParentChildE &&
                (cp, sp) in mCommTimeslice
            )
        ) for cp in get(mAggregateFactor_ix, c, ())
    )
);
en_flush_item()
# eqEmsFuelTot(comm, region, year, timeslice)$mEmsFuelTot(comm, region, year, timeslice)
en_begin("eqEmsFuelTot(comm, region, year, timeslice)")
@constraint(
    model,
    [(c, r, y, s) in mEmsFuelTot, wy in wyear; (wy, y) in mWyearYear],
    vEmsFuelTot[(c, r, y, s), wy] == sum(
        (
            if haskey(pEmissionFactor, (c, cp))
                pEmissionFactor[(c, cp)]
            else
                pEmissionFactorDef
            end
        ) * sum(
            (
                if haskey(pTechEmisComm, (t, cp))
                    pTechEmisComm[(t, cp)]
                else
                    pTechEmisCommDef
                end
            ) * sum(
                (
                    if haskey(pTimesliceAgg, (y, s, sp))
                        pTimesliceAgg[(y, s, sp)]
                    else
                        pTimesliceAggDef
                    end
                ) * (
                    if (t, c, cp, r, y, sp) in mTechEmsFuel
                        vTechInp[(t, cp, r, y, sp), wy]
                    else
                        0
                    end
                ) for sp in get(mCommTimesliceOrParent_ix, (c, s), ())
            ) for t in get(mTechInpComm_ix0_1, cp, ())
        ) for cp in comm if ((
            if haskey(pEmissionFactor, (c, cp))
                pEmissionFactor[(c, cp)]
            else
                pEmissionFactorDef
            end
        ) > 0)
    )
);
en_flush_item()
# eqStorageAInp(stg, comm, region, year, timeslice)$mvStorageAInp(stg, comm, region, year, timeslice)
# aux flow at the AUX COMMODITY's slice s: part capacities are per year x share,
# level/charge/discharge summed over the storage's own slices sp; each flow
# follows its OWN role's commodity set
en_begin("eqStorageAInp(stg, comm, region, year, timeslice)")
@constraint(
    model,
    [(st1, c, r, y, s) in meqStorageAInp, wy in wyear; (wy, y) in mWyearYear],
    # a process coarser than this aux commodity holds the flow in the finer
    # cells beneath its own; the sum is empty at the commodity's own level
    (if (st1, c, r, y, s) in mvStorageAInp; vStorageAInp[(st1, c, r, y, s), wy]; else; 0; end) +
    sum(vStorageAInp[(st1, c, rp, y, s), wy] for rp in get(mStorageProcAggRegion_ix, (st1, c, r), ())
        if (st1, c, rp, y, s) in mvStorageAInp; init = 0) ==
    (if haskey(pTimesliceShare, (s)) pTimesliceShare[(s)] else pTimesliceShareDef end) * (
        (if (st1, c, r, y, s) in mStorageOutCap2AInp; (if haskey(pStorageOutCap2AInp, (st1, c, r, y, s)) pStorageOutCap2AInp[(st1, c, r, y, s)] else pStorageOutCap2AInpDef end) * vStorageOutCap[(st1, r, y)]; else; 0; end) +
        (if (st1, c, r, y, s) in mStorageOutNCap2AInp; (if haskey(pStorageOutNCap2AInp, (st1, c, r, y, s)) pStorageOutNCap2AInp[(st1, c, r, y, s)] else pStorageOutNCap2AInpDef end) * vStorageOutNewCap[(st1, r, y)]; else; 0; end) +
        (if (st1, c, r, y, s) in mStorageInpCap2AInp; (if haskey(pStorageInpCap2AInp, (st1, c, r, y, s)) pStorageInpCap2AInp[(st1, c, r, y, s)] else pStorageInpCap2AInpDef end) * vStorageInpCap[(st1, r, y)]; else; 0; end) +
        (if (st1, c, r, y, s) in mStorageInpNCap2AInp; (if haskey(pStorageInpNCap2AInp, (st1, c, r, y, s)) pStorageInpNCap2AInp[(st1, c, r, y, s)] else pStorageInpNCap2AInpDef end) * vStorageInpNewCap[(st1, r, y)]; else; 0; end) +
        (if (st1, c, r, y, s) in mStorageStgCap2AInp; (if haskey(pStorageStgCap2AInp, (st1, c, r, y, s)) pStorageStgCap2AInp[(st1, c, r, y, s)] else pStorageStgCap2AInpDef end) * vStorageStgCap[(st1, r, y)]; else; 0; end) +
        (if (st1, c, r, y, s) in mStorageStgNCap2AInp; (if haskey(pStorageStgNCap2AInp, (st1, c, r, y, s)) pStorageStgNCap2AInp[(st1, c, r, y, s)] else pStorageStgNCap2AInpDef end) * vStorageStgNewCap[(st1, r, y)]; else; 0; end) +
        (if (st1, c, r, y, s) in mStoragePho2AInp; (if haskey(pStoragePho2AInp, (st1, c, r, y, s)) pStoragePho2AInp[(st1, c, r, y, s)] else pStoragePho2AInpDef end) * (if (st1, r, y) in mvStoragePhaseOut; vStoragePhaseOut[(st1, r, y)]; else; 0; end); else; 0; end) +
        (if (st1, c, r, y, s) in mStorageRet2AInp; (if haskey(pStorageRet2AInp, (st1, c, r, y, s)) pStorageRet2AInp[(st1, c, r, y, s)] else pStorageRet2AInpDef end) * ((if (st1, r, y) in mvStorageRetiredStock; vStorageOutRetiredStock[(st1, r, y)]; else; 0; end) + sum(vStorageOutRetiredNewCap[(st1, r, yp, y)] for yp in get(mvStorageRetiredNewCap_ix, (st1, r, y), ()); init = 0)); else; 0; end)
    ) +
    sum(
        (if haskey(pTimesliceAgg, (y, s, sp)) pTimesliceAgg[(y, s, sp)] else pTimesliceAggDef end) * (
            sum((if (st1, c, r, y, sp) in mStorageStg2AInp; (if haskey(pStorageStg2AInp, (st1, c, r, y, sp)) pStorageStg2AInp[(st1, c, r, y, sp)] else pStorageStg2AInpDef end) * vStorageLevel[(st1, cp, r, y, sp), wy]; else; 0; end) for cp in get(mStorageStgComm_ix, st1, ()); init = 0) +
            sum((if (st1, c, r, y, sp) in mStorageCinp2AInp; (if haskey(pStorageCinp2AInp, (st1, c, r, y, sp)) pStorageCinp2AInp[(st1, c, r, y, sp)] else pStorageCinp2AInpDef end) * vStorageInp[(st1, cp, r, y, sp), wy]; else; 0; end) for cp in get(mStorageInpComm_ix, st1, ()); init = 0) +
            sum((if (st1, c, r, y, sp) in mStorageCout2AInp; (if haskey(pStorageCout2AInp, (st1, c, r, y, sp)) pStorageCout2AInp[(st1, c, r, y, sp)] else pStorageCout2AInpDef end) * vStorageOut[(st1, cp, r, y, sp), wy]; else; 0; end) for cp in get(mStorageOutComm_ix, st1, ()); init = 0)
        ) for sp in get(mCommTimesliceOrParent_ix, (c, s), ());
        init = 0
    )
);
en_flush_item()
# eqStorageAOut(stg, comm, region, year, timeslice)$mvStorageAOut(stg, comm, region, year, timeslice)
# aux flow at the AUX COMMODITY's slice s: part capacities are per year x share,
# level/charge/discharge summed over the storage's own slices sp; each flow
# follows its OWN role's commodity set
en_begin("eqStorageAOut(stg, comm, region, year, timeslice)")
@constraint(
    model,
    [(st1, c, r, y, s) in meqStorageAOut, wy in wyear; (wy, y) in mWyearYear],
    # a process coarser than this aux commodity holds the flow in the finer
    # cells beneath its own; the sum is empty at the commodity's own level
    (if (st1, c, r, y, s) in mvStorageAOut; vStorageAOut[(st1, c, r, y, s), wy]; else; 0; end) +
    sum(vStorageAOut[(st1, c, rp, y, s), wy] for rp in get(mStorageProcAggRegion_ix, (st1, c, r), ())
        if (st1, c, rp, y, s) in mvStorageAOut; init = 0) ==
    (if haskey(pTimesliceShare, (s)) pTimesliceShare[(s)] else pTimesliceShareDef end) * (
        (if (st1, c, r, y, s) in mStorageOutCap2AOut; (if haskey(pStorageOutCap2AOut, (st1, c, r, y, s)) pStorageOutCap2AOut[(st1, c, r, y, s)] else pStorageOutCap2AOutDef end) * vStorageOutCap[(st1, r, y)]; else; 0; end) +
        (if (st1, c, r, y, s) in mStorageOutNCap2AOut; (if haskey(pStorageOutNCap2AOut, (st1, c, r, y, s)) pStorageOutNCap2AOut[(st1, c, r, y, s)] else pStorageOutNCap2AOutDef end) * vStorageOutNewCap[(st1, r, y)]; else; 0; end) +
        (if (st1, c, r, y, s) in mStorageInpCap2AOut; (if haskey(pStorageInpCap2AOut, (st1, c, r, y, s)) pStorageInpCap2AOut[(st1, c, r, y, s)] else pStorageInpCap2AOutDef end) * vStorageInpCap[(st1, r, y)]; else; 0; end) +
        (if (st1, c, r, y, s) in mStorageInpNCap2AOut; (if haskey(pStorageInpNCap2AOut, (st1, c, r, y, s)) pStorageInpNCap2AOut[(st1, c, r, y, s)] else pStorageInpNCap2AOutDef end) * vStorageInpNewCap[(st1, r, y)]; else; 0; end) +
        (if (st1, c, r, y, s) in mStorageStgCap2AOut; (if haskey(pStorageStgCap2AOut, (st1, c, r, y, s)) pStorageStgCap2AOut[(st1, c, r, y, s)] else pStorageStgCap2AOutDef end) * vStorageStgCap[(st1, r, y)]; else; 0; end) +
        (if (st1, c, r, y, s) in mStorageStgNCap2AOut; (if haskey(pStorageStgNCap2AOut, (st1, c, r, y, s)) pStorageStgNCap2AOut[(st1, c, r, y, s)] else pStorageStgNCap2AOutDef end) * vStorageStgNewCap[(st1, r, y)]; else; 0; end) +
        (if (st1, c, r, y, s) in mStoragePho2AOut; (if haskey(pStoragePho2AOut, (st1, c, r, y, s)) pStoragePho2AOut[(st1, c, r, y, s)] else pStoragePho2AOutDef end) * (if (st1, r, y) in mvStoragePhaseOut; vStoragePhaseOut[(st1, r, y)]; else; 0; end); else; 0; end) +
        (if (st1, c, r, y, s) in mStorageRet2AOut; (if haskey(pStorageRet2AOut, (st1, c, r, y, s)) pStorageRet2AOut[(st1, c, r, y, s)] else pStorageRet2AOutDef end) * ((if (st1, r, y) in mvStorageRetiredStock; vStorageOutRetiredStock[(st1, r, y)]; else; 0; end) + sum(vStorageOutRetiredNewCap[(st1, r, yp, y)] for yp in get(mvStorageRetiredNewCap_ix, (st1, r, y), ()); init = 0)); else; 0; end)
    ) +
    sum(
        (if haskey(pTimesliceAgg, (y, s, sp)) pTimesliceAgg[(y, s, sp)] else pTimesliceAggDef end) * (
            sum((if (st1, c, r, y, sp) in mStorageStg2AOut; (if haskey(pStorageStg2AOut, (st1, c, r, y, sp)) pStorageStg2AOut[(st1, c, r, y, sp)] else pStorageStg2AOutDef end) * vStorageLevel[(st1, cp, r, y, sp), wy]; else; 0; end) for cp in get(mStorageStgComm_ix, st1, ()); init = 0) +
            sum((if (st1, c, r, y, sp) in mStorageCinp2AOut; (if haskey(pStorageCinp2AOut, (st1, c, r, y, sp)) pStorageCinp2AOut[(st1, c, r, y, sp)] else pStorageCinp2AOutDef end) * vStorageInp[(st1, cp, r, y, sp), wy]; else; 0; end) for cp in get(mStorageInpComm_ix, st1, ()); init = 0) +
            sum((if (st1, c, r, y, sp) in mStorageCout2AOut; (if haskey(pStorageCout2AOut, (st1, c, r, y, sp)) pStorageCout2AOut[(st1, c, r, y, sp)] else pStorageCout2AOutDef end) * vStorageOut[(st1, cp, r, y, sp), wy]; else; 0; end) for cp in get(mStorageOutComm_ix, st1, ()); init = 0)
        ) for sp in get(mCommTimesliceOrParent_ix, (c, s), ());
        init = 0
    )
);
en_flush_item()
# eqStorageLevel(stg, comm, region, year, timeslicep, timeslice)$meqStorageLevel(stg, comm, region, year, timeslicep, timeslice)
en_begin("eqStorageLevel(stg, comm, region, year, timeslicep, timeslice)")
@constraint(
    model,
    [(st1, c, r, y, sp, s) in meqStorageLevel, wy in wyear; (wy, y) in mWyearYear],
    vStorageLevel[(st1, c, r, y, s), wy] ==
    (
        if haskey(pStorageStartLevel, (st1, c, r, y, s))
            pStorageStartLevel[(st1, c, r, y, s)]
        else
            pStorageStartLevelDef
        end
    ) +
    (
        if (st1, r, y) in mStorageStgNew
            (
                (
                    if haskey(pStorageNCap2Stg, (st1, c, r, y, s))
                        pStorageNCap2Stg[(st1, c, r, y, s)]
                    else
                        pStorageNCap2StgDef
                    end
                ) * vStorageStgNewCap[(st1, r, y)]
            )
        else
            0
        end
    ) +
    sum(
        (
            if haskey(pStorageInpEff, (st1, ci, r, y, sp))
                pStorageInpEff[(st1, ci, r, y, sp)]
            else
                pStorageInpEffDef
            end * _weather_prod(mStorageWeatherInpEff_ix, st1, pStorageWeatherInpEff, pStorageWeatherInpEffDef, wy, r, y, sp)
        ) * vStorageInp[(st1, ci, r, y, sp), wy] for
        ci in comm if (st1, ci, r, y, sp) in mvStorageInp;
        init = 0
    ) +
    # a storage COARSER than its charging commodity draws it at the regions
    # beneath its own; the efficiency is read at the FINE region
    sum(
        sum(
            (
                if haskey(pStorageInpEff, (st1, ci, r, y, sp))
                    pStorageInpEff[(st1, ci, r, y, sp)]
                else
                    pStorageInpEffDef
                end * _weather_prod(mStorageWeatherInpEff_ix, st1, pStorageWeatherInpEff, pStorageWeatherInpEffDef, wy, r, y, sp)
            ) * vStorageInp[(st1, ci, rp, y, sp), wy] for
            rp in get(mStorageProcAggRegion_ix, (st1, ci, r), ());
            init = 0
        ) for ci in comm;
        init = 0
    ) +
    (
        ((
            if haskey(pStorageStgEff, (st1, c, r, y, s))
                pStorageStgEff[(st1, c, r, y, s)]
            else
                pStorageStgEffDef
            end * _weather_prod(mStorageWeatherStgEff_ix, st1, pStorageWeatherStgEff, pStorageWeatherStgEffDef, wy, r, y, s)
        ))^((
            if haskey(pTimesliceShare, (s))
                pTimesliceShare[(s)]
            else
                pTimesliceShareDef
            end
        ))
    ) * vStorageLevel[(st1, c, r, y, sp), wy] -
    sum(
        (vStorageOut[(st1, co, r, y, sp), wy]) / ((
            if haskey(pStorageOutEff, (st1, co, r, y, sp))
                pStorageOutEff[(st1, co, r, y, sp)]
            else
                pStorageOutEffDef
            end * _weather_prod(mStorageWeatherOutEff_ix, st1, pStorageWeatherOutEff, pStorageWeatherOutEffDef, wy, r, y, sp)
        )) for co in get(mvStorageOut_ix, (st1, r, y, sp), ());
        init = 0
    )
);
en_flush_item()
# eqStorageAfLo(stg, comm, region, year, timeslice)$meqStorageAfLo(stg, comm, region, year, timeslice)
en_begin("eqStorageAfLo(stg, comm, region, year, timeslice)")
@constraint(
    model,
    [(st1, c, r, y, s) in meqStorageAfLo, wy in wyear; (wy, y) in mWyearYear],
    vStorageLevel[(st1, c, r, y, s), wy] >=
    (
        if haskey(pStorageAfLo, (st1, r, y, s))
            pStorageAfLo[(st1, r, y, s)]
        else
            pStorageAfLoDef
        end
    ) *
    vStorageStgCap[(st1, r, y)] *
    prod(
        (
            if haskey(pStorageWeatherAfLo, (wth1, st1))
                pStorageWeatherAfLo[(wth1, st1)]
            else
                pStorageWeatherAfLoDef
            end
        ) * (
            sum(
                sum((haskey(pWeather, (wth1, wy, rw, y, sw)) ? pWeather[(wth1, wy, rw, y, sw)] : pWeatherDef) for sw in get(mTimesliceAncestorE_ix, s, ()); init = 0) for rw in get(mWeatherRegionAt_ix, (wth1, r), ())
            ; init = 0)
        ) for wth1 in get(mStorageWeatherAfLo_ix, st1, ())
    ; init = 1)
);
en_begin("eqStorageAfFx(stg, comm, region, year, timeslice)")
@constraint(
    model,
    [(st1, c, r, y, s) in meqStorageAfFx, wy in wyear; (wy, y) in mWyearYear],
    vStorageLevel[(st1, c, r, y, s), wy] ==
    (
        if haskey(pStorageAfLo, (st1, r, y, s))
            pStorageAfLo[(st1, r, y, s)]
        else
            pStorageAfLoDef
        end
    ) *
    vStorageStgCap[(st1, r, y)] *
    prod(
        (
            if haskey(pStorageWeatherAfLo, (wth1, st1))
                pStorageWeatherAfLo[(wth1, st1)]
            else
                pStorageWeatherAfLoDef
            end
        ) * (
            sum(
                sum((haskey(pWeather, (wth1, wy, rw, y, sw)) ? pWeather[(wth1, wy, rw, y, sw)] : pWeatherDef) for sw in get(mTimesliceAncestorE_ix, s, ()); init = 0) for rw in get(mWeatherRegionAt_ix, (wth1, r), ())
            ; init = 0)
        ) for wth1 in get(mStorageWeatherAfLo_ix, st1, ())
    ; init = 1)
);
en_flush_item()
# eqStorageAfUp(stg, comm, region, year, timeslice)$meqStorageAfUp(stg, comm, region, year, timeslice)
en_begin("eqStorageAfUp(stg, comm, region, year, timeslice)")
@constraint(
    model,
    [(st1, c, r, y, s) in meqStorageAfUp, wy in wyear; (wy, y) in mWyearYear],
    vStorageLevel[(st1, c, r, y, s), wy] <=
    (
        if haskey(pStorageAfUp, (st1, r, y, s))
            pStorageAfUp[(st1, r, y, s)]
        else
            pStorageAfUpDef
        end
    ) *
    vStorageStgCap[(st1, r, y)] *
    prod(
        (
            if haskey(pStorageWeatherAfUp, (wth1, st1))
                pStorageWeatherAfUp[(wth1, st1)]
            else
                pStorageWeatherAfUpDef
            end
        ) * (
            sum(
                sum((haskey(pWeather, (wth1, wy, rw, y, sw)) ? pWeather[(wth1, wy, rw, y, sw)] : pWeatherDef) for sw in get(mTimesliceAncestorE_ix, s, ()); init = 0) for rw in get(mWeatherRegionAt_ix, (wth1, r), ())
            ; init = 0)
        ) for wth1 in get(mStorageWeatherAfUp_ix, st1, ())
    ; init = 1)
);
en_flush_item()
# eqStorageTarget(stg, tier, comm, region, year, timeslice)$meqStorageTarget(stg, tier, comm, region, year, timeslice)
# Soft floor, one row per tier; each tier's shortfall is priced in
# eqStorageShortCost, so the prices stack. Same capacity term as eqStorageAfLo,
# no weather factor.
en_begin("eqStorageTarget(stg, tier, comm, region, year, timeslice)")
@constraint(
    model,
    [(st1, tr, c, r, y, s) in meqStorageTarget, wy in wyear; (wy, y) in mWyearYear],
    vStorageLevel[(st1, c, r, y, s), wy] + vStorageShort[(st1, tr, c, r, y, s), wy] >=
    (
        if haskey(pStorageTarget, (st1, tr, r, y, s))
            pStorageTarget[(st1, tr, r, y, s)]
        else
            pStorageTargetDef
        end
    ) *
    vStorageStgCap[(st1, r, y)]
);
en_flush_item()
# eqStorageOutLevel(stg, comm, region, year, timeslice)$mvStorageLevel(stg, comm, region, year, timeslice)
en_begin("eqStorageOutLevel(stg, comm, region, year, timeslice)")
@constraint(
    model,
    [(st1, c, r, y, s) in mvStorageLevel, wy in wyear; (wy, y) in mWyearYear],
    sum(
        (vStorageOut[(st1, co, r, y, s), wy]) / ((
            if haskey(pStorageOutEff, (st1, co, r, y, s))
                pStorageOutEff[(st1, co, r, y, s)]
            else
                pStorageOutEffDef
            end * _weather_prod(mStorageWeatherOutEff_ix, st1, pStorageWeatherOutEff, pStorageWeatherOutEffDef, wy, r, y, s)
        )) for co in get(mvStorageOut_ix, (st1, r, y, s), ());
        init = 0
    ) <= vStorageLevel[(st1, c, r, y, s), wy]
);
en_flush_item()
# eqStorageInpUp(stg, comm, region, year, timeslice)$meqStorageInpUp(stg, comm, region, year, timeslice)
en_begin("eqStorageInpUp(stg, comm, region, year, timeslice)")
@constraint(
    model,
    [(st1, c, r, y, s) in meqStorageInpUp, wy in wyear; (wy, y) in mWyearYear],
    vStorageInp[(st1, c, r, y, s), wy] <=
    (
        # [2c] the charging side is its own variable where it carries data;
        # elsewhere inp2out is inlined onto the output capacity.
        if (st1, r, y) in mStorageInpCap
            vStorageInpCap[(st1, r, y)]
        else
            (
        if haskey(pStorageInp2outUp, (st1, r, y))
            pStorageInp2outUp[(st1, r, y)]
        else
            pStorageInp2outUpDef
        end
    ) * vStorageOutCap[(st1, r, y)]
        end
    ) *
    # [rate] capacity is per HOUR, not per timeslice
    (
        if haskey(pStorageInpCap2act, (st1))
            pStorageInpCap2act[(st1)]
        else
            pStorageInpCap2actDef
        end
    ) *
    (
        if haskey(pTimesliceShare, (s))
            pTimesliceShare[(s)]
        else
            pTimesliceShareDef
        end
    ) *
    (
        if haskey(pStorageInpAfUp, (st1, c, r, y, s))
            pStorageInpAfUp[(st1, c, r, y, s)]
        else
            pStorageInpAfUpDef
        end
    ) *
    prod(
        (
            if haskey(pStorageWeatherInpAfUp, (wth1, st1))
                pStorageWeatherInpAfUp[(wth1, st1)]
            else
                pStorageWeatherInpAfUpDef
            end
        ) * (
            sum(
                sum((haskey(pWeather, (wth1, wy, rw, y, sw)) ? pWeather[(wth1, wy, rw, y, sw)] : pWeatherDef) for sw in get(mTimesliceAncestorE_ix, s, ()); init = 0) for rw in get(mWeatherRegionAt_ix, (wth1, r), ())
            ; init = 0)
        ) for wth1 in get(mStorageWeatherInpAfUp_ix, st1, ())
    ; init = 1)
);
en_flush_item()
# eqStorageInpLo(stg, comm, region, year, timeslice)$meqStorageInpLo(stg, comm, region, year, timeslice)
en_begin("eqStorageInpLo(stg, comm, region, year, timeslice)")
@constraint(
    model,
    [(st1, c, r, y, s) in meqStorageInpLo, wy in wyear; (wy, y) in mWyearYear],
    vStorageInp[(st1, c, r, y, s), wy] >=
    (
        # [2c] the charging side is its own variable where it carries data;
        # elsewhere inp2out is inlined onto the output capacity.
        if (st1, r, y) in mStorageInpCap
            vStorageInpCap[(st1, r, y)]
        else
            (
        if haskey(pStorageInp2outLo, (st1, r, y))
            pStorageInp2outLo[(st1, r, y)]
        else
            pStorageInp2outLoDef
        end
    ) * vStorageOutCap[(st1, r, y)]
        end
    ) *
    # [rate] capacity is per HOUR, not per timeslice
    (
        if haskey(pStorageInpCap2act, (st1))
            pStorageInpCap2act[(st1)]
        else
            pStorageInpCap2actDef
        end
    ) *
    (
        if haskey(pTimesliceShare, (s))
            pTimesliceShare[(s)]
        else
            pTimesliceShareDef
        end
    ) *
    (
        if haskey(pStorageInpAfLo, (st1, c, r, y, s))
            pStorageInpAfLo[(st1, c, r, y, s)]
        else
            pStorageInpAfLoDef
        end
    ) *
    prod(
        (
            if haskey(pStorageWeatherInpAfLo, (wth1, st1))
                pStorageWeatherInpAfLo[(wth1, st1)]
            else
                pStorageWeatherInpAfLoDef
            end
        ) * (
            sum(
                sum((haskey(pWeather, (wth1, wy, rw, y, sw)) ? pWeather[(wth1, wy, rw, y, sw)] : pWeatherDef) for sw in get(mTimesliceAncestorE_ix, s, ()); init = 0) for rw in get(mWeatherRegionAt_ix, (wth1, r), ())
            ; init = 0)
        ) for wth1 in get(mStorageWeatherInpAfLo_ix, st1, ())
    ; init = 1)
);
en_begin("eqStorageInpFx(stg, comm, region, year, timeslice)")
@constraint(
    model,
    [(st1, c, r, y, s) in meqStorageInpFx, wy in wyear; (wy, y) in mWyearYear],
    vStorageInp[(st1, c, r, y, s), wy] ==
    (
        # [2c] the charging side is its own variable where it carries data;
        # elsewhere inp2out is inlined onto the output capacity.
        if (st1, r, y) in mStorageInpCap
            vStorageInpCap[(st1, r, y)]
        else
            (
        if haskey(pStorageInp2outLo, (st1, r, y))
            pStorageInp2outLo[(st1, r, y)]
        else
            pStorageInp2outLoDef
        end
    ) * vStorageOutCap[(st1, r, y)]
        end
    ) *
    # [rate] capacity is per HOUR, not per timeslice
    (
        if haskey(pStorageInpCap2act, (st1))
            pStorageInpCap2act[(st1)]
        else
            pStorageInpCap2actDef
        end
    ) *
    (
        if haskey(pTimesliceShare, (s))
            pTimesliceShare[(s)]
        else
            pTimesliceShareDef
        end
    ) *
    (
        if haskey(pStorageInpAfLo, (st1, c, r, y, s))
            pStorageInpAfLo[(st1, c, r, y, s)]
        else
            pStorageInpAfLoDef
        end
    ) *
    prod(
        (
            if haskey(pStorageWeatherInpAfLo, (wth1, st1))
                pStorageWeatherInpAfLo[(wth1, st1)]
            else
                pStorageWeatherInpAfLoDef
            end
        ) * (
            sum(
                sum((haskey(pWeather, (wth1, wy, rw, y, sw)) ? pWeather[(wth1, wy, rw, y, sw)] : pWeatherDef) for sw in get(mTimesliceAncestorE_ix, s, ()); init = 0) for rw in get(mWeatherRegionAt_ix, (wth1, r), ())
            ; init = 0)
        ) for wth1 in get(mStorageWeatherInpAfLo_ix, st1, ())
    ; init = 1)
);
en_flush_item()
# eqStorageOutUp(stg, comm, region, year, timeslice)$meqStorageOutUp(stg, comm, region, year, timeslice)
en_begin("eqStorageOutUp(stg, comm, region, year, timeslice)")
@constraint(
    model,
    [(st1, c, r, y, s) in meqStorageOutUp, wy in wyear; (wy, y) in mWyearYear],
    vStorageOut[(st1, c, r, y, s), wy] <=
    vStorageOutCap[(st1, r, y)] *
    (
        if haskey(pStorageOutCap2act, (st1))
            pStorageOutCap2act[(st1)]
        else
            pStorageOutCap2actDef
        end
    ) *
    (
        if haskey(pTimesliceShare, (s))
            pTimesliceShare[(s)]
        else
            pTimesliceShareDef
        end
    ) *
    (
        if haskey(pStorageOutAfUp, (st1, c, r, y, s))
            pStorageOutAfUp[(st1, c, r, y, s)]
        else
            pStorageOutAfUpDef
        end
    ) *
    prod(
        (
            if haskey(pStorageWeatherOutAfUp, (wth1, st1))
                pStorageWeatherOutAfUp[(wth1, st1)]
            else
                pStorageWeatherOutAfUpDef
            end
        ) * (
            sum(
                sum((haskey(pWeather, (wth1, wy, rw, y, sw)) ? pWeather[(wth1, wy, rw, y, sw)] : pWeatherDef) for sw in get(mTimesliceAncestorE_ix, s, ()); init = 0) for rw in get(mWeatherRegionAt_ix, (wth1, r), ())
            ; init = 0)
        ) for wth1 in get(mStorageWeatherOutAfUp_ix, st1, ())
    ; init = 1)
);
en_flush_item()
# eqStorageOutLo(stg, comm, region, year, timeslice)$meqStorageOutLo(stg, comm, region, year, timeslice)
en_begin("eqStorageOutLo(stg, comm, region, year, timeslice)")
@constraint(
    model,
    [(st1, c, r, y, s) in meqStorageOutLo, wy in wyear; (wy, y) in mWyearYear],
    vStorageOut[(st1, c, r, y, s), wy] >=
    vStorageOutCap[(st1, r, y)] *
    (
        if haskey(pStorageOutCap2act, (st1))
            pStorageOutCap2act[(st1)]
        else
            pStorageOutCap2actDef
        end
    ) *
    (
        if haskey(pTimesliceShare, (s))
            pTimesliceShare[(s)]
        else
            pTimesliceShareDef
        end
    ) *
    (
        if haskey(pStorageOutAfLo, (st1, c, r, y, s))
            pStorageOutAfLo[(st1, c, r, y, s)]
        else
            pStorageOutAfLoDef
        end
    ) *
    prod(
        (
            if haskey(pStorageWeatherOutAfLo, (wth1, st1))
                pStorageWeatherOutAfLo[(wth1, st1)]
            else
                pStorageWeatherOutAfLoDef
            end
        ) * (
            sum(
                sum((haskey(pWeather, (wth1, wy, rw, y, sw)) ? pWeather[(wth1, wy, rw, y, sw)] : pWeatherDef) for sw in get(mTimesliceAncestorE_ix, s, ()); init = 0) for rw in get(mWeatherRegionAt_ix, (wth1, r), ())
            ; init = 0)
        ) for wth1 in get(mStorageWeatherOutAfLo_ix, st1, ())
    ; init = 1)
);
en_begin("eqStorageOutFx(stg, comm, region, year, timeslice)")
@constraint(
    model,
    [(st1, c, r, y, s) in meqStorageOutFx, wy in wyear; (wy, y) in mWyearYear],
    vStorageOut[(st1, c, r, y, s), wy] ==
    vStorageOutCap[(st1, r, y)] *
    (
        if haskey(pStorageOutCap2act, (st1))
            pStorageOutCap2act[(st1)]
        else
            pStorageOutCap2actDef
        end
    ) *
    (
        if haskey(pTimesliceShare, (s))
            pTimesliceShare[(s)]
        else
            pTimesliceShareDef
        end
    ) *
    (
        if haskey(pStorageOutAfLo, (st1, c, r, y, s))
            pStorageOutAfLo[(st1, c, r, y, s)]
        else
            pStorageOutAfLoDef
        end
    ) *
    prod(
        (
            if haskey(pStorageWeatherOutAfLo, (wth1, st1))
                pStorageWeatherOutAfLo[(wth1, st1)]
            else
                pStorageWeatherOutAfLoDef
            end
        ) * (
            sum(
                sum((haskey(pWeather, (wth1, wy, rw, y, sw)) ? pWeather[(wth1, wy, rw, y, sw)] : pWeatherDef) for sw in get(mTimesliceAncestorE_ix, s, ()); init = 0) for rw in get(mWeatherRegionAt_ix, (wth1, r), ())
            ; init = 0)
        ) for wth1 in get(mStorageWeatherOutAfLo_ix, st1, ())
    ; init = 1)
);
en_flush_item()
# eqStorageOutCap(stg, region, year)$mStorageOutCap(stg, region, year)
en_begin("eqStorageOutCap(stg, region, year)")
@constraint(
    model,
    [(st1, r, y) in mStorageOutCap],
    vStorageOutCap[(st1, r, y)] ==
    vStorageOutStockCap[(st1, r, y)] +
    sum(
        (
            if haskey(pPeriodLen, (yp))
                pPeriodLen[(yp)]
            else
                pPeriodLenDef
            end
        ) * vStorageOutNewCap[(st1, r, yp)] - sum(
            vStorageOutRetiredNewCap[(st1, r, yp, ye)] * (
                if haskey(pPeriodLen, (ye))
                    pPeriodLen[(ye)]
                else
                    pPeriodLenDef
                end
            ) for ye in year if
            ((st1, r, yp, ye) in mvStorageRetiredNewCap && ordYear[(y)] >= ordYear[(ye)])
        ) for yp in year if (
            ordYear[(y)] >= ordYear[(yp)] &&
            (
                (st1, r) in mStorageOlifeInf ||
                ordYear[(y)] < (
                    if haskey(pStorageOlife, (st1, r))
                        pStorageOlife[(st1, r)]
                    else
                        pStorageOlifeDef
                    end
                ) + ordYear[(yp)]
            ) &&
            (st1, r, yp) in mStorageOutNew
        )
    ) + sum(
        # a base storage: the weighted capacity of its variants
        (
            if haskey(pStorageVariantWeight, (st1p))
                pStorageVariantWeight[(st1p)]
            else
                pStorageVariantWeightDef
            end
        ) * vStorageOutCap[(st1p, r, y)] for
        st1p in stg if ((st1, st1p) in mStorageVariant && (st1p, r, y) in mStorageOutCap);
        init = 0
    )
);
en_flush_item()
# eqStorageInpCap(stg, region, year)$mStorageInpCap(stg, region, year)
# [2c] the CHARGING side, rated independently of the discharger.
en_begin("eqStorageInpCap(stg, region, year)")
@constraint(
    model,
    [(st1, r, y) in mStorageInpCap],
    vStorageInpCap[(st1, r, y)] ==
    vStorageInpStockCap[(st1, r, y)] +
    sum(
        (
        if haskey(pPeriodLen, (yp))
            pPeriodLen[(yp)]
        else
            pPeriodLenDef
        end
    ) * vStorageInpNewCap[(st1, r, yp)] - sum(
            vStorageInpRetiredNewCap[(st1, r, yp, ye)] * (
                if haskey(pPeriodLen, (ye))
                    pPeriodLen[(ye)]
                else
                    pPeriodLenDef
                end
            ) for ye in year if
            ((st1, r, yp, ye) in mvStorageRetiredNewCap && ordYear[(y)] >= ordYear[(ye)])
        ) for yp in year if
        (st1, r, yp) in mStorageInpNew && ordYear[(y)] >= ordYear[(yp)] && (
            (st1, r) in mStorageOlifeInf ||
            ordYear[(y)] < (
        if haskey(pStorageOlife, (st1, r))
            pStorageOlife[(st1, r)]
        else
            pStorageOlifeDef
        end
    ) + ordYear[(yp)]
        );
        init = 0
    ) + sum(
        # a base storage: the weighted capacity of its variants
        (
            if haskey(pStorageVariantWeight, (st1p))
                pStorageVariantWeight[(st1p)]
            else
                pStorageVariantWeightDef
            end
        ) * vStorageInpCap[(st1p, r, y)] for
        st1p in stg if ((st1, st1p) in mStorageVariant && (st1p, r, y) in mStorageInpCap);
        init = 0
    )
);
en_flush_item()
en_begin("eqStorageInpCapLo(stg, region, year)")
@constraint(model, [(st1, r, y) in mStorageInpCapLo],
    vStorageInpCap[(st1, r, y)] >= (
        if haskey(pStorageInpCapLo, (st1, r, y))
            pStorageInpCapLo[(st1, r, y)]
        else
            pStorageInpCapLoDef
        end
    ));
en_begin("eqStorageInpCapFx(stg, region, year)")
@constraint(model, [(st1, r, y) in mStorageInpCapFx],
    vStorageInpCap[(st1, r, y)] == (
        if haskey(pStorageInpCapLo, (st1, r, y))
            pStorageInpCapLo[(st1, r, y)]
        else
            pStorageInpCapLoDef
        end
    ));
en_flush_item()
en_begin("eqStorageInpCapUp(stg, region, year)")
@constraint(model, [(st1, r, y) in mStorageInpCapUp],
    vStorageInpCap[(st1, r, y)] <= (
        if haskey(pStorageInpCapUp, (st1, r, y))
            pStorageInpCapUp[(st1, r, y)]
        else
            pStorageInpCapUpDef
        end
    ));
en_flush_item()
en_begin("eqStorageInpNewCapLo(stg, region, year)")
@constraint(model, [(st1, r, y) in mStorageInpNewCapLo],
    vStorageInpNewCap[(st1, r, y)] >= (
        if haskey(pStorageInpNewCapLo, (st1, r, y))
            pStorageInpNewCapLo[(st1, r, y)]
        else
            pStorageInpNewCapLoDef
        end
    ));
en_begin("eqStorageInpNewCapFx(stg, region, year)")
@constraint(model, [(st1, r, y) in mStorageInpNewCapFx],
    vStorageInpNewCap[(st1, r, y)] == (
        if haskey(pStorageInpNewCapLo, (st1, r, y))
            pStorageInpNewCapLo[(st1, r, y)]
        else
            pStorageInpNewCapLoDef
        end
    ));
en_flush_item()
en_begin("eqStorageInpNewCapUp(stg, region, year)")
@constraint(model, [(st1, r, y) in mStorageInpNewCapUp],
    vStorageInpNewCap[(st1, r, y)] <= (
        if haskey(pStorageInpNewCapUp, (st1, r, y))
            pStorageInpNewCapUp[(st1, r, y)]
        else
            pStorageInpNewCapUpDef
        end
    ));
# The inp2out LINK: charging capacity per unit of discharging capacity.
en_flush_item()
en_begin("eqStorageInp2outLo(stg, region, year)")
@constraint(model, [(st1, r, y) in mStorageInp2outLo],
    vStorageInpCap[(st1, r, y)] >= (
        if haskey(pStorageInp2outLo, (st1, r, y))
            pStorageInp2outLo[(st1, r, y)]
        else
            pStorageInp2outLoDef
        end
    ) * vStorageOutCap[(st1, r, y)]);
en_begin("eqStorageInp2outFx(stg, region, year)")
@constraint(model, [(st1, r, y) in mStorageInp2outFx],
    vStorageInpCap[(st1, r, y)] == (
        if haskey(pStorageInp2outLo, (st1, r, y))
            pStorageInp2outLo[(st1, r, y)]
        else
            pStorageInp2outLoDef
        end
    ) * vStorageOutCap[(st1, r, y)]);
en_flush_item()
en_begin("eqStorageInp2outUp(stg, region, year)")
@constraint(model, [(st1, r, y) in mStorageInp2outUp],
    vStorageInpCap[(st1, r, y)] <= (
        if haskey(pStorageInp2outUp, (st1, r, y))
            pStorageInp2outUp[(st1, r, y)]
        else
            pStorageInp2outUpDef
        end
    ) * vStorageOutCap[(st1, r, y)]);
# The inp2stg LINK (charging C-rate, 1/h): charging capacity per unit of
# storing (energy) capacity. No binding default -- the maps carry only rows
# with a declared finite bound where both capacity variables exist.
en_flush_item()
en_begin("eqStorageInp2stgLo(stg, region, year)")
@constraint(model, [(st1, r, y) in mStorageInp2stgLo],
    vStorageInpCap[(st1, r, y)] >= (
        if haskey(pStorageInp2stgLo, (st1, r, y))
            pStorageInp2stgLo[(st1, r, y)]
        else
            pStorageInp2stgLoDef
        end
    ) * vStorageStgCap[(st1, r, y)]);
en_begin("eqStorageInp2stgFx(stg, region, year)")
@constraint(model, [(st1, r, y) in mStorageInp2stgFx],
    vStorageInpCap[(st1, r, y)] == (
        if haskey(pStorageInp2stgLo, (st1, r, y))
            pStorageInp2stgLo[(st1, r, y)]
        else
            pStorageInp2stgLoDef
        end
    ) * vStorageStgCap[(st1, r, y)]);
en_flush_item()
en_begin("eqStorageInp2stgUp(stg, region, year)")
@constraint(model, [(st1, r, y) in mStorageInp2stgUp],
    vStorageInpCap[(st1, r, y)] <= (
        if haskey(pStorageInp2stgUp, (st1, r, y))
            pStorageInp2stgUp[(st1, r, y)]
        else
            pStorageInp2stgUpDef
        end
    ) * vStorageStgCap[(st1, r, y)]);
# eqStorageStgCap(stg, region, year)$mStorageStgCap(stg, region, year)
# [2c] the STORING side's own capacity, in ENERGY. Exists only where the storing
# part carries data; elsewhere the af bounds inline duration * output capacity.
en_flush_item()
en_begin("eqStorageStgCap(stg, region, year)")
@constraint(
    model,
    [(st1, r, y) in mStorageStgCap],
    vStorageStgCap[(st1, r, y)] ==
    vStorageStgStockCap[(st1, r, y)] +
    sum(
        (
            if haskey(pPeriodLen, (yp))
                pPeriodLen[(yp)]
            else
                pPeriodLenDef
            end
        ) * vStorageStgNewCap[(st1, r, yp)] - sum(
            vStorageStgRetiredNewCap[(st1, r, yp, ye)] * (
                if haskey(pPeriodLen, (ye))
                    pPeriodLen[(ye)]
                else
                    pPeriodLenDef
                end
            ) for ye in year if
            ((st1, r, yp, ye) in mvStorageRetiredNewCap && ordYear[(y)] >= ordYear[(ye)])
        ) for yp in year if
        (st1, r, yp) in mStorageStgNew && ordYear[(y)] >= ordYear[(yp)] && (
            (st1, r) in mStorageOlifeInf ||
            ordYear[(y)] < (
                if haskey(pStorageOlife, (st1, r))
                    pStorageOlife[(st1, r)]
                else
                    pStorageOlifeDef
                end
            ) + ordYear[(yp)]
        );
        init = 0
    ) + sum(
        # a base storage: the weighted capacity of its variants
        (
            if haskey(pStorageVariantWeight, (st1p))
                pStorageVariantWeight[(st1p)]
            else
                pStorageVariantWeightDef
            end
        ) * vStorageStgCap[(st1p, r, y)] for
        st1p in stg if ((st1, st1p) in mStorageVariant && (st1p, r, y) in mStorageStgCap);
        init = 0
    )
);
# eqStorageStgCapLo / Up
en_flush_item()
en_begin("eqStorageStgCapLo(stg, region, year)")
@constraint(model, [(st1, r, y) in mStorageStgCapLo],
    vStorageStgCap[(st1, r, y)] >= (
        if haskey(pStorageStgCapLo, (st1, r, y))
            pStorageStgCapLo[(st1, r, y)]
        else
            pStorageStgCapLoDef
        end
    ));
en_begin("eqStorageStgCapFx(stg, region, year)")
@constraint(model, [(st1, r, y) in mStorageStgCapFx],
    vStorageStgCap[(st1, r, y)] == (
        if haskey(pStorageStgCapLo, (st1, r, y))
            pStorageStgCapLo[(st1, r, y)]
        else
            pStorageStgCapLoDef
        end
    ));
en_flush_item()
en_begin("eqStorageStgCapUp(stg, region, year)")
@constraint(model, [(st1, r, y) in mStorageStgCapUp],
    vStorageStgCap[(st1, r, y)] <= (
        if haskey(pStorageStgCapUp, (st1, r, y))
            pStorageStgCapUp[(st1, r, y)]
        else
            pStorageStgCapUpDef
        end
    ));
en_flush_item()
en_begin("eqStorageStgNewCapLo(stg, region, year)")
@constraint(model, [(st1, r, y) in mStorageStgNewCapLo],
    vStorageStgNewCap[(st1, r, y)] >= (
        if haskey(pStorageStgNewCapLo, (st1, r, y))
            pStorageStgNewCapLo[(st1, r, y)]
        else
            pStorageStgNewCapLoDef
        end
    ));
en_begin("eqStorageStgNewCapFx(stg, region, year)")
@constraint(model, [(st1, r, y) in mStorageStgNewCapFx],
    vStorageStgNewCap[(st1, r, y)] == (
        if haskey(pStorageStgNewCapLo, (st1, r, y))
            pStorageStgNewCapLo[(st1, r, y)]
        else
            pStorageStgNewCapLoDef
        end
    ));
en_flush_item()
en_begin("eqStorageStgNewCapUp(stg, region, year)")
@constraint(model, [(st1, r, y) in mStorageStgNewCapUp],
    vStorageStgNewCap[(st1, r, y)] <= (
        if haskey(pStorageStgNewCapUp, (st1, r, y))
            pStorageStgNewCapUp[(st1, r, y)]
        else
            pStorageStgNewCapUpDef
        end
    ));
# The duration LINK, in hours. `.fx` collapses these two onto each other.
en_flush_item()
en_begin("eqStorageDurationLo(stg, region, year)")
@constraint(model, [(st1, r, y) in mStorageDurationLo],
    vStorageStgCap[(st1, r, y)] >= (
        if haskey(pStorageDurationLo, (st1, r, y))
            pStorageDurationLo[(st1, r, y)]
        else
            pStorageDurationLoDef
        end
    ) * vStorageOutCap[(st1, r, y)]);
en_begin("eqStorageDurationFx(stg, region, year)")
@constraint(model, [(st1, r, y) in mStorageDurationFx],
    vStorageStgCap[(st1, r, y)] == (
        if haskey(pStorageDurationLo, (st1, r, y))
            pStorageDurationLo[(st1, r, y)]
        else
            pStorageDurationLoDef
        end
    ) * vStorageOutCap[(st1, r, y)]);
en_flush_item()
en_begin("eqStorageDurationUp(stg, region, year)")
@constraint(model, [(st1, r, y) in mStorageDurationUp],
    vStorageStgCap[(st1, r, y)] <= (
        if haskey(pStorageDurationUp, (st1, r, y))
            pStorageDurationUp[(st1, r, y)]
        else
            pStorageDurationUpDef
        end
    ) * vStorageOutCap[(st1, r, y)]);
# eqStorageOutCapLo(stg, region, year)$mStorageOutCapLo(stg, region, year)
en_flush_item()
en_begin("eqStorageOutCapLo(stg, region, year)")
@constraint(
    model,
    [(st1, r, y) in mStorageOutCapLo],
    vStorageOutCap[(st1, r, y)] >= (
        if haskey(pStorageOutCapLo, (st1, r, y))
            pStorageOutCapLo[(st1, r, y)]
        else
            pStorageOutCapLoDef
        end
    )
);
en_begin("eqStorageOutCapFx(stg, region, year)")
@constraint(
    model,
    [(st1, r, y) in mStorageOutCapFx],
    vStorageOutCap[(st1, r, y)] == (
        if haskey(pStorageOutCapLo, (st1, r, y))
            pStorageOutCapLo[(st1, r, y)]
        else
            pStorageOutCapLoDef
        end
    )
);
en_flush_item()
# eqStorageOutCapUp(stg, region, year)$mStorageOutCapUp(stg, region, year)
en_begin("eqStorageOutCapUp(stg, region, year)")
@constraint(
    model,
    [(st1, r, y) in mStorageOutCapUp],
    vStorageOutCap[(st1, r, y)] <= (
        if haskey(pStorageOutCapUp, (st1, r, y))
            pStorageOutCapUp[(st1, r, y)]
        else
            pStorageOutCapUpDef
        end
    )
);
en_flush_item()
# eqStorageOutNewCapLo(stg, region, year)$mStorageOutNewCapLo(stg, region, year)
en_begin("eqStorageOutNewCapLo(stg, region, year)")
@constraint(
    model,
    [(st1, r, y) in mStorageOutNewCapLo],
    vStorageOutNewCap[(st1, r, y)] >=
    (
        if haskey(pStorageOutNewCapLo, (st1, r, y))
            pStorageOutNewCapLo[(st1, r, y)]
        else
            pStorageOutNewCapLoDef
        end
    )
);
en_begin("eqStorageOutNewCapFx(stg, region, year)")
@constraint(
    model,
    [(st1, r, y) in mStorageOutNewCapFx],
    vStorageOutNewCap[(st1, r, y)] ==
    (
        if haskey(pStorageOutNewCapLo, (st1, r, y))
            pStorageOutNewCapLo[(st1, r, y)]
        else
            pStorageOutNewCapLoDef
        end
    )
);
en_flush_item()
# eqStorageOutNewCapUp(stg, region, year)$mStorageOutNewCapUp(stg, region, year)
en_begin("eqStorageOutNewCapUp(stg, region, year)")
@constraint(
    model,
    [(st1, r, y) in mStorageOutNewCapUp],
    vStorageOutNewCap[(st1, r, y)] <=
    (
        if haskey(pStorageOutNewCapUp, (st1, r, y))
            pStorageOutNewCapUp[(st1, r, y)]
        else
            pStorageOutNewCapUpDef
        end
    )
);
en_flush_item()
# eqStorageInv(stg, region, year)$mStorageNew(stg, region, year)
en_begin("eqStorageInv(stg, region, year)")
@constraint(
    model,
    [(st1, r, y) in mStorageNew],
    vStorageInv[(st1, r, y)] ==
    (if (st1, r, y) in mStorageOutNew
    (
        if haskey(pStorageOutInvcost, (st1, r, y))
            pStorageOutInvcost[(st1, r, y)]
        else
            pStorageOutInvcostDef
        end
    ) * vStorageOutNewCap[(st1, r, y)]
    else
        0
    end) +
    # [2c] the storing side's capital cost is per unit of ENERGY; absent data
    # the (st1, r, y) tuple is not in mStorageStgNew and the term is zero.
    (
        if (st1, r, y) in mStorageStgNew
            (
        if haskey(pStorageStgInvcost, (st1, r, y))
            pStorageStgInvcost[(st1, r, y)]
        else
            pStorageStgInvcostDef
        end
    ) * vStorageStgNewCap[(st1, r, y)]
        else
            0
        end
    ) +
    (
        if (st1, r, y) in mStorageInpNew
            (
        if haskey(pStorageInpInvcost, (st1, r, y))
            pStorageInpInvcost[(st1, r, y)]
        else
            pStorageInpInvcostDef
        end
    ) * vStorageInpNewCap[(st1, r, y)]
        else
            0
        end
    )
);
en_flush_item()
# eqStorageEac(stg, region, year)$mStorageEac(stg, region, year)
en_begin("eqStorageEac(stg, region, year)")
@constraint(
    model,
    [(st1, r, y) in mStorageEac],
    # [eac-fix] vintaged new-capacity form (pStorageOutEac applies to NEW capacity only)
    # New-cap variables are annual build rates; pPeriodLen[yp] converts to the
    # vintage's standing capacity (the same accumulation as the cap equations).
    vStorageEac[(st1, r, y)] == sum(
        (
            if haskey(pPeriodLen, (yp))
                pPeriodLen[(yp)]
            else
                pPeriodLenDef
            end
        ) * (
        (if (st1, r, yp) in mStorageOutNew
        (
            if haskey(pStorageOutEac, (st1, r, yp))
                pStorageOutEac[(st1, r, yp)]
            else
                pStorageOutEacDef
            end
        ) * vStorageOutNewCap[(st1, r, yp)]
        else
            0
        end) +
        # [2c] the storing side annuitises separately, on the same lifetime.
        (
            if (st1, r, yp) in mStorageStgNew
                (
                    if haskey(pStorageStgEac, (st1, r, yp))
                        pStorageStgEac[(st1, r, yp)]
                    else
                        pStorageStgEacDef
                    end
                ) * vStorageStgNewCap[(st1, r, yp)]
            else
                0
            end
        ) +
        (
            if (st1, r, yp) in mStorageInpNew
                (
                    if haskey(pStorageInpEac, (st1, r, yp))
                        pStorageInpEac[(st1, r, yp)]
                    else
                        pStorageInpEacDef
                    end
                ) * vStorageInpNewCap[(st1, r, yp)]
            else
                0
            end
        )) for yp in year if (
            (st1, r, yp) in mStorageNew &&
            ordYear[(y)] >= ordYear[(yp)] &&
            # [payback] see eqTechEac.
            (
                ((
                    if haskey(pStorageOutPayback, (st1, r, yp))
                        pStorageOutPayback[(st1, r, yp)]
                    else
                        pStorageOutPaybackDef
                    end
                ) > 0 && ordYear[(y)] < (
                    if haskey(pStorageOutPayback, (st1, r, yp))
                        pStorageOutPayback[(st1, r, yp)]
                    else
                        pStorageOutPaybackDef
                    end
                ) + ordYear[(yp)]) ||
                ((
                    if haskey(pStorageOutPayback, (st1, r, yp))
                        pStorageOutPayback[(st1, r, yp)]
                    else
                        pStorageOutPaybackDef
                    end
                ) <= 0 && (
                    (st1, r) in mStorageOlifeInf ||
                    ordYear[(y)] < (
                        if haskey(pStorageOlife, (st1, r))
                            pStorageOlife[(st1, r)]
                        else
                            pStorageOlifeDef
                        end
                    ) + ordYear[(yp)]
                ))
            )
            # [eac-fix] the `pStorageOutInvcost != 0` guard was REMOVED from the condition
            # below. It dropped the annuity entirely when a user supplied `@invcost$eac`
            # without `invcost` (pre-annuitised capex), so the storage
            # was built for FREE -- silently, with an OPTIMAL solve. eqTechEac / eqTradeEac
            # never carried it. pStorageOutEac defaults to 0, so a vintage with no capital cost
            # now contributes a zero-coefficient term instead of being dropped from the sum.
        );
        init = 0
    )
);
en_flush_item()
# eqStorageFixom(stg, region, year)$mStorageFixom(stg, region, year)
en_begin("eqStorageFixom(stg, region, year)")
@constraint(
    model,
    [(st1, r, y) in mStorageFixom],
    vStorageFixom[(st1, r, y)] ==
    (if (st1, r, y) in mStorageOutCap
    (
        if haskey(pStorageOutFixom, (st1, r, y))
            pStorageOutFixom[(st1, r, y)]
        else
            pStorageOutFixomDef
        end
    ) * vStorageOutCap[(st1, r, y)]
    else
        0
    end) +
    (
        if (st1, r, y) in mStorageStgFixom
            (
        if haskey(pStorageStgFixom, (st1, r, y))
            pStorageStgFixom[(st1, r, y)]
        else
            pStorageStgFixomDef
        end
    ) * vStorageStgCap[(st1, r, y)]
        else
            0
        end
    ) +
    (
        if (st1, r, y) in mStorageInpFixom
            (
        if haskey(pStorageInpFixom, (st1, r, y))
            pStorageInpFixom[(st1, r, y)]
        else
            pStorageInpFixomDef
        end
    ) * vStorageInpCap[(st1, r, y)]
        else
            0
        end
    )
);
en_flush_item()
# eqStorageVarom(stg, region, year)$mStorageVarom(stg, region, year)
en_begin("eqStorageVarom(stg, region, year)")
@constraint(
    model,
    [(st1, r, y) in mStorageVarom],
    vStorageVarom[(st1, r, y)] ==
# [multi-commodity] one sum per role: the charge cost runs over the input
# commodities, the discharge cost over the outputs, the holding cost over the
# stored one. A single-commodity storage has all three sets equal.
    sum(
        sum(
            (
                if haskey(pStorageCostInp, (st1, r, y, s))
                    pStorageCostInp[(st1, r, y, s)]
                else
                    pStorageCostInpDef
                end
            ) *
            (
                if haskey(pTimesliceWeight, (y, s))
                    pTimesliceWeight[(y, s)]
                else
                    pTimesliceWeightDef
                end
            ) *
            sum((haskey(pWyearWeight, (wy, y)) ? pWyearWeight[(wy, y)] : pWyearWeightDef) * vStorageInp[(st1, c, r, y, s), wy] for wy in wyear if (wy, y) in mWyearYear; init = 0) for s in get(mCommTimeslice_ix, c, ());
            init = 0
        ) for c in get(mStorageInpComm_ix, st1, ());
        init = 0
    ) +
    sum(
        sum(
            sum(
                (
                    if haskey(pStorageCostInp, (st1, r, y, s))
                        pStorageCostInp[(st1, r, y, s)]
                    else
                        pStorageCostInpDef
                    end
                ) * (
                    if haskey(pTimesliceWeight, (y, s))
                        pTimesliceWeight[(y, s)]
                    else
                        pTimesliceWeightDef
                    end
                ) * sum((haskey(pWyearWeight, (wy, y)) ? pWyearWeight[(wy, y)] : pWyearWeightDef) * vStorageInp[(st1, c, rp, y, s), wy] for wy in wyear if (wy, y) in mWyearYear; init = 0) for
                s in get(mCommTimeslice_ix, c, ());
                init = 0
            ) for rp in get(mStorageProcAggRegion_ix, (st1, c, r), ());
            init = 0
        ) for c in get(mStorageInpComm_ix, st1, ());
        init = 0
    ) +
    sum(
        sum(
            (
                if haskey(pStorageCostOut, (st1, r, y, s))
                    pStorageCostOut[(st1, r, y, s)]
                else
                    pStorageCostOutDef
                end
            ) *
            (
                if haskey(pTimesliceWeight, (y, s))
                    pTimesliceWeight[(y, s)]
                else
                    pTimesliceWeightDef
                end
            ) *
            sum((haskey(pWyearWeight, (wy, y)) ? pWyearWeight[(wy, y)] : pWyearWeightDef) * vStorageOut[(st1, c, r, y, s), wy] for wy in wyear if (wy, y) in mWyearYear; init = 0) for s in get(mCommTimeslice_ix, c, ());
            init = 0
        ) for c in get(mStorageOutComm_ix, st1, ());
        init = 0
    ) +
    sum(
        sum(
            (
                if haskey(pStorageCostStore, (st1, r, y, s))
                    pStorageCostStore[(st1, r, y, s)]
                else
                    pStorageCostStoreDef
                end
            ) *
            (
                if haskey(pTimesliceWeight, (y, s))
                    pTimesliceWeight[(y, s)]
                else
                    pTimesliceWeightDef
                end
            ) *
            sum((haskey(pWyearWeight, (wy, y)) ? pWyearWeight[(wy, y)] : pWyearWeightDef) * vStorageLevel[(st1, c, r, y, s), wy] for wy in wyear if (wy, y) in mWyearYear; init = 0) for s in get(mCommTimeslice_ix, c, ());
            init = 0
        ) for c in get(mStorageStgComm_ix, st1, ());
        init = 0
    )
);
en_flush_item()
# eqStorageShortCost(stg, region, year)$mStorageShortCost(stg, region, year)
en_begin("eqStorageShortCost(stg, region, year)")
@constraint(
    model,
    [(st1, r, y) in mStorageShortCost],
    vStorageShortCost[(st1, r, y)] ==
    sum(
        sum(
            (
                if haskey(pStorageTargetCost, (st1, tr, r, y, s))
                    pStorageTargetCost[(st1, tr, r, y, s)]
                else
                    pStorageTargetCostDef
                end
            ) *
            (
                if haskey(pTimesliceWeight, (y, s))
                    pTimesliceWeight[(y, s)]
                else
                    pTimesliceWeightDef
                end
            ) *
            sum((haskey(pWyearWeight, (wy, y)) ? pWyearWeight[(wy, y)] : pWyearWeightDef) * vStorageShort[(st1, tr, c, r, y, s), wy] for wy in wyear if (wy, y) in mWyearYear; init = 0) for tr in get(meqStorageTarget_ix, (st1, c, r, y), ()) for s in get(meqStorageTargetS_ix, (st1, tr, c, r, y), ());
            init = 0
        ) for c in get(mStorageStgComm_ix, st1, ());
        init = 0
    )
);
en_flush_item()
# Route indexes keyed by endpoint. `mTradeRoutes` is sparse (one entry per
# existing corridor), so mapping an endpoint to its routes lets eqImportTot and
# eqExportTot below visit only routes that exist, instead of iterating
# `trade x region` and filtering.
_routesByDst = Dict{Any,Vector{Tuple{Any,Any}}}()
_routesBySrc = Dict{Any,Vector{Tuple{Any,Any}}}()
_routesByTrade = Dict{Any,Vector{Tuple{Any,Any}}}()
for (_t1, _s0, _d0) in mTradeRoutes
    push!(get!(_routesByDst, _d0, Tuple{Any,Any}[]), (_t1, _s0))
    push!(get!(_routesBySrc, _s0, Tuple{Any,Any}[]), (_t1, _d0))
    push!(get!(_routesByTrade, _t1, Tuple{Any,Any}[]), (_s0, _d0))
end
_noRoutes = Tuple{Any,Any}[]

# eqImportTot(comm, dst, year, timeslice)$mImport(comm, dst, year, timeslice)
en_begin("eqImportTot(comm, dst, year, timeslice)")
@constraint(
    model,
    [(c, dst, y, s) in mImport, wy in wyear; (wy, y) in mWyearYear],
    vImportTot[(c, dst, y, s), wy] ==
    sum(
        (
                if (t1, c, src, dst, y, s) in mvTradeIr
                    (
                        (
                            if haskey(pTradeIrEff, (t1, src, dst, y, s))
                                pTradeIrEff[(t1, src, dst, y, s)]
                            else
                                pTradeIrEffDef
                            end * _weather_prod(mTradeWeatherIrEff_ix, (t1, src, dst), pTradeWeatherIrEff, pTradeWeatherIrEffDef, wy, src, y, s)
                        ) * vTradeIr[(t1, c, src, dst, y, s), wy]
                    )
                else
                    0
                end
            ) for (t1, src) in get(_routesByDst, dst, _noRoutes) if
            (t1, c) in mTradeComm;
        init = 0
    ) + sum((
        if (i, c, dst, y, s) in mImportRow
            vImportRow[(i, c, dst, y, s), wy]
        else
            0
        end
    ) for i in get(mImpComm_ix, c, ()))
);
en_flush_item()
# eqExportTot(comm, src, year, timeslice)$mExport(comm, src, year, timeslice)
en_begin("eqExportTot(comm, src, year, timeslice)")
@constraint(
    model,
    [(c, src, y, s) in mExport, wy in wyear; (wy, y) in mWyearYear],
    vExportTot[(c, src, y, s), wy] ==
    sum(
        (
                if (t1, c, src, dst, y, s) in mvTradeIr
                    vTradeIr[(t1, c, src, dst, y, s), wy]
                else
                    0
                end
            ) for (t1, dst) in get(_routesBySrc, src, _noRoutes) if
            (t1, c) in mTradeComm;
        init = 0
    ) + sum((
        if (e, c, src, y, s) in mExportRow
            vExportRow[(e, c, src, y, s), wy]
        else
            0
        end
    ) for e in get(mExpComm_ix, c, ()))
);
en_flush_item()
# eqTradeFlowUp(trade, comm, src, dst, year, timeslice)$meqTradeFlowUp(trade, comm, src, dst, year, timeslice)
en_begin("eqTradeFlowUp(trade, comm, src, dst, year, timeslice)")
@constraint(
    model,
    [(t1, c, src, dst, y, s) in meqTradeFlowUp, wy in wyear; (wy, y) in mWyearYear],
    vTradeIr[(t1, c, src, dst, y, s), wy] <= (
        if haskey(pTradeIrUp, (t1, src, dst, y, s))
            pTradeIrUp[(t1, src, dst, y, s)]
        else
            pTradeIrUpDef
        end
    )
);
en_flush_item()
# eqTradeFlowLo(trade, comm, src, dst, year, timeslice)$meqTradeFlowLo(trade, comm, src, dst, year, timeslice)
en_begin("eqTradeFlowLo(trade, comm, src, dst, year, timeslice)")
@constraint(
    model,
    [(t1, c, src, dst, y, s) in meqTradeFlowLo, wy in wyear; (wy, y) in mWyearYear],
    vTradeIr[(t1, c, src, dst, y, s), wy] >= (
        if haskey(pTradeIrLo, (t1, src, dst, y, s))
            pTradeIrLo[(t1, src, dst, y, s)]
        else
            pTradeIrLoDef
        end
    )
);
en_begin("eqTradeFlowFx(trade, comm, src, dst, year, timeslice)")
@constraint(
    model,
    [(t1, c, src, dst, y, s) in meqTradeFlowFx, wy in wyear; (wy, y) in mWyearYear],
    vTradeIr[(t1, c, src, dst, y, s), wy] == (
        if haskey(pTradeIrLo, (t1, src, dst, y, s))
            pTradeIrLo[(t1, src, dst, y, s)]
        else
            pTradeIrLoDef
        end
    )
);
en_flush_item()
# eqTradeIrAfUp(trade, comm, src, dst, year, timeslice)$meqTradeIrAfUp(trade, comm, src, dst, year, timeslice)
# Relative flow bound: a fraction of the object's own capacity rather than an
# absolute quantity, so one trade object carrying several routes can rate each
# of them. Gated, hence empty unless `af` is declared.
en_begin("eqTradeIrAfUp(trade, comm, src, dst, year, timeslice)")
@constraint(
    model,
    [(t1, c, src, dst, y, s) in meqTradeIrAfUp, wy in wyear; (wy, y) in mWyearYear],
    vTradeIr[(t1, c, src, dst, y, s), wy] <= (
        if haskey(pTradeIrAfUp, (t1, src, dst, y, s))
            pTradeIrAfUp[(t1, src, dst, y, s)]
        else
            pTradeIrAfUpDef
        end
    ) *
    (
        if haskey(pTradeCap2Act, (t1))
            pTradeCap2Act[(t1)]
        else
            pTradeCap2ActDef
        end
    ) *
    vTradeCap[(t1, y)] *
    (
        if haskey(pTimesliceShare, (s))
            pTimesliceShare[(s)]
        else
            pTimesliceShareDef
        end
    ) *
    prod(
        (
            if haskey(pTradeWeatherAfUp, (wth1, t1, src, dst))
                pTradeWeatherAfUp[(wth1, t1, src, dst)]
            else
                pTradeWeatherAfUpDef
            end
        ) * (
            sum(
                sum((haskey(pWeather, (wth1, wy, rw, y, sw)) ? pWeather[(wth1, wy, rw, y, sw)] : pWeatherDef) for sw in get(mTimesliceAncestorE_ix, s, ()); init = 0) for rw in get(mWeatherRegionAt_ix, (wth1, src), ())
            ; init = 0)
        ) for wth1 in get(mTradeWeatherAfUp_ix, (t1, src, dst), ())
    ; init = 1)
);
en_flush_item()
# eqTradeIrAfLo(trade, comm, src, dst, year, timeslice)$meqTradeIrAfLo(trade, comm, src, dst, year, timeslice)
# Relative flow bound: a fraction of the object's own capacity rather than an
# absolute quantity, so one trade object carrying several routes can rate each
# of them. Gated, hence empty unless `af` is declared.
en_begin("eqTradeIrAfLo(trade, comm, src, dst, year, timeslice)")
@constraint(
    model,
    [(t1, c, src, dst, y, s) in meqTradeIrAfLo, wy in wyear; (wy, y) in mWyearYear],
    vTradeIr[(t1, c, src, dst, y, s), wy] >= (
        if haskey(pTradeIrAfLo, (t1, src, dst, y, s))
            pTradeIrAfLo[(t1, src, dst, y, s)]
        else
            pTradeIrAfLoDef
        end
    ) *
    (
        if haskey(pTradeCap2Act, (t1))
            pTradeCap2Act[(t1)]
        else
            pTradeCap2ActDef
        end
    ) *
    vTradeCap[(t1, y)] *
    (
        if haskey(pTimesliceShare, (s))
            pTimesliceShare[(s)]
        else
            pTimesliceShareDef
        end
    ) *
    prod(
        (
            if haskey(pTradeWeatherAfLo, (wth1, t1, src, dst))
                pTradeWeatherAfLo[(wth1, t1, src, dst)]
            else
                pTradeWeatherAfLoDef
            end
        ) * (
            sum(
                sum((haskey(pWeather, (wth1, wy, rw, y, sw)) ? pWeather[(wth1, wy, rw, y, sw)] : pWeatherDef) for sw in get(mTimesliceAncestorE_ix, s, ()); init = 0) for rw in get(mWeatherRegionAt_ix, (wth1, src), ())
            ; init = 0)
        ) for wth1 in get(mTradeWeatherAfLo_ix, (t1, src, dst), ())
    ; init = 1)
);
en_begin("eqTradeIrAfFx(trade, comm, src, dst, year, timeslice)")
@constraint(
    model,
    [(t1, c, src, dst, y, s) in meqTradeIrAfFx, wy in wyear; (wy, y) in mWyearYear],
    vTradeIr[(t1, c, src, dst, y, s), wy] == (
        if haskey(pTradeIrAfLo, (t1, src, dst, y, s))
            pTradeIrAfLo[(t1, src, dst, y, s)]
        else
            pTradeIrAfLoDef
        end
    ) *
    (
        if haskey(pTradeCap2Act, (t1))
            pTradeCap2Act[(t1)]
        else
            pTradeCap2ActDef
        end
    ) *
    vTradeCap[(t1, y)] *
    (
        if haskey(pTimesliceShare, (s))
            pTimesliceShare[(s)]
        else
            pTimesliceShareDef
        end
    ) *
    prod(
        (
            if haskey(pTradeWeatherAfLo, (wth1, t1, src, dst))
                pTradeWeatherAfLo[(wth1, t1, src, dst)]
            else
                pTradeWeatherAfLoDef
            end
        ) * (
            sum(
                sum((haskey(pWeather, (wth1, wy, rw, y, sw)) ? pWeather[(wth1, wy, rw, y, sw)] : pWeatherDef) for sw in get(mTimesliceAncestorE_ix, s, ()); init = 0) for rw in get(mWeatherRegionAt_ix, (wth1, src), ())
            ; init = 0)
        ) for wth1 in get(mTradeWeatherAfLo_ix, (t1, src, dst), ())
    ; init = 1)
);
en_begin("eqTradeIrAfsUp(trade, src, dst, year, timeslice)")
@constraint(
    model,
    [(t1, src, dst, y, s) in meqTradeIrAfsUp, wy in wyear; (wy, y) in mWyearYear],
    sum(
        (
            if haskey(pTimesliceAgg, (y, s, sp))
                pTimesliceAgg[(y, s, sp)]
            else
                pTimesliceAggDef
            end
        ) * vTradeIr[(t1, c, src, dst, y, sp), wy]
        for c in comm for sp in get(mTimesliceParentChildE_ix, s, ()) if (t1, c, src, dst, y, sp) in mvTradeIr
    ) <=
    (
        if haskey(pTradeIrAfsUp, (t1, src, dst, y, s))
            pTradeIrAfsUp[(t1, src, dst, y, s)]
        else
            pTradeIrAfsUpDef
        end
    ) *
    (
        if haskey(pTradeCap2Act, (t1))
            pTradeCap2Act[(t1)]
        else
            pTradeCap2ActDef
        end
    ) *
    vTradeCap[(t1, y)] *
    (
        if haskey(pTimesliceShare, (s))
            pTimesliceShare[(s)]
        else
            pTimesliceShareDef
        end
    ) *
    prod(
        (
            if haskey(pTradeWeatherAfsUp, (wth1, t1, src, dst))
                pTradeWeatherAfsUp[(wth1, t1, src, dst)]
            else
                pTradeWeatherAfsUpDef
            end
        ) * (
            sum(
                sum((haskey(pWeather, (wth1, wy, rw, y, sw)) ? pWeather[(wth1, wy, rw, y, sw)] : pWeatherDef) for sw in get(mTimesliceAncestorE_ix, s, ()); init = 0) for rw in get(mWeatherRegionAt_ix, (wth1, src), ())
            ; init = 0)
        ) for wth1 in get(mTradeWeatherAfsUp_ix, (t1, src, dst), ())
    ; init = 1)
);
en_begin("eqTradeIrAfsLo(trade, src, dst, year, timeslice)")
@constraint(
    model,
    [(t1, src, dst, y, s) in meqTradeIrAfsLo, wy in wyear; (wy, y) in mWyearYear],
    sum(
        (
            if haskey(pTimesliceAgg, (y, s, sp))
                pTimesliceAgg[(y, s, sp)]
            else
                pTimesliceAggDef
            end
        ) * vTradeIr[(t1, c, src, dst, y, sp), wy]
        for c in comm for sp in get(mTimesliceParentChildE_ix, s, ()) if (t1, c, src, dst, y, sp) in mvTradeIr
    ) >=
    (
        if haskey(pTradeIrAfsLo, (t1, src, dst, y, s))
            pTradeIrAfsLo[(t1, src, dst, y, s)]
        else
            pTradeIrAfsLoDef
        end
    ) *
    (
        if haskey(pTradeCap2Act, (t1))
            pTradeCap2Act[(t1)]
        else
            pTradeCap2ActDef
        end
    ) *
    vTradeCap[(t1, y)] *
    (
        if haskey(pTimesliceShare, (s))
            pTimesliceShare[(s)]
        else
            pTimesliceShareDef
        end
    ) *
    prod(
        (
            if haskey(pTradeWeatherAfsLo, (wth1, t1, src, dst))
                pTradeWeatherAfsLo[(wth1, t1, src, dst)]
            else
                pTradeWeatherAfsLoDef
            end
        ) * (
            sum(
                sum((haskey(pWeather, (wth1, wy, rw, y, sw)) ? pWeather[(wth1, wy, rw, y, sw)] : pWeatherDef) for sw in get(mTimesliceAncestorE_ix, s, ()); init = 0) for rw in get(mWeatherRegionAt_ix, (wth1, src), ())
            ; init = 0)
        ) for wth1 in get(mTradeWeatherAfsLo_ix, (t1, src, dst), ())
    ; init = 1)
);
en_begin("eqTradeIrAfsFx(trade, src, dst, year, timeslice)")
@constraint(
    model,
    [(t1, src, dst, y, s) in meqTradeIrAfsFx, wy in wyear; (wy, y) in mWyearYear],
    sum(
        (
            if haskey(pTimesliceAgg, (y, s, sp))
                pTimesliceAgg[(y, s, sp)]
            else
                pTimesliceAggDef
            end
        ) * vTradeIr[(t1, c, src, dst, y, sp), wy]
        for c in comm for sp in get(mTimesliceParentChildE_ix, s, ()) if (t1, c, src, dst, y, sp) in mvTradeIr
    ) ==
    (
        if haskey(pTradeIrAfsLo, (t1, src, dst, y, s))
            pTradeIrAfsLo[(t1, src, dst, y, s)]
        else
            pTradeIrAfsLoDef
        end
    ) *
    (
        if haskey(pTradeCap2Act, (t1))
            pTradeCap2Act[(t1)]
        else
            pTradeCap2ActDef
        end
    ) *
    vTradeCap[(t1, y)] *
    (
        if haskey(pTimesliceShare, (s))
            pTimesliceShare[(s)]
        else
            pTimesliceShareDef
        end
    ) *
    prod(
        (
            if haskey(pTradeWeatherAfsLo, (wth1, t1, src, dst))
                pTradeWeatherAfsLo[(wth1, t1, src, dst)]
            else
                pTradeWeatherAfsLoDef
            end
        ) * (
            sum(
                sum((haskey(pWeather, (wth1, wy, rw, y, sw)) ? pWeather[(wth1, wy, rw, y, sw)] : pWeatherDef) for sw in get(mTimesliceAncestorE_ix, s, ()); init = 0) for rw in get(mWeatherRegionAt_ix, (wth1, src), ())
            ; init = 0)
        ) for wth1 in get(mTradeWeatherAfsLo_ix, (t1, src, dst), ())
    ; init = 1)
);
en_flush_item()
# eqImportIrCost(trade, region, year)$mImportIrCost(trade, region, year)
en_begin("eqImportIrCost(trade, region, year)")
@constraint(
    model,
    [(t1, r, y) in mImportIrCost],
    vImportIrCost[(t1, r, y)] == sum(
        sum(
            sum(
                (
                    if (t1, c, src, r, y, s) in mvTradeIr
                        (
                            (
                                (
                                    if haskey(pTradeIrMarkup, (t1, src, r, y, s))
                                        pTradeIrMarkup[(t1, src, r, y, s)]
                                    else
                                        pTradeIrMarkupDef
                                    end
                                )
                            ) *
                            sum((haskey(pWyearWeight, (wy, y)) ? pWyearWeight[(wy, y)] : pWyearWeightDef) * vTradeIr[(t1, c, src, r, y, s), wy] for wy in wyear if (wy, y) in mWyearYear; init = 0) *
                            (
                                if haskey(pTimesliceWeight, (y, s))
                                    pTimesliceWeight[(y, s)]
                                else
                                    pTimesliceWeightDef
                                end
                            )
                        )
                    else
                        0
                    end
                ) for s in get(mTradeTimeslice_ix, t1, ())
            ) for c in get(mTradeComm_ix, t1, ())
        ) for src in get(mTradeRoutes_ix1_02, (t1, r), ())
    )
);
en_flush_item()
# eqExportIrCost(trade, region, year)$mExportIrCost(trade, region, year)
en_begin("eqExportIrCost(trade, region, year)")
@constraint(
    model,
    [(t1, r, y) in mExportIrCost],
    vExportIrCost[(t1, r, y)] ==
    sum(
        sum(
            sum(
                (
                    if (t1, c, r, dst, y, s) in mvTradeIr
                        (
                            (
                                (
                                    if haskey(pTradeIrVarom, (t1, r, dst, y, s))
                                        pTradeIrVarom[(t1, r, dst, y, s)]
                                    else
                                        pTradeIrVaromDef
                                    end
                                ) - (
                                    if haskey(pTradeIrMarkup, (t1, r, dst, y, s))
                                        pTradeIrMarkup[(t1, r, dst, y, s)]
                                    else
                                        pTradeIrMarkupDef
                                    end
                                )
                            ) *
                            sum((haskey(pWyearWeight, (wy, y)) ? pWyearWeight[(wy, y)] : pWyearWeightDef) * vTradeIr[(t1, c, r, dst, y, s), wy] for wy in wyear if (wy, y) in mWyearYear; init = 0) *
                            (
                                if haskey(pTimesliceWeight, (y, s))
                                    pTimesliceWeight[(y, s)]
                                else
                                    pTimesliceWeightDef
                                end
                            )
                        )
                    else
                        0
                    end
                ) for s in get(mTradeTimeslice_ix, t1, ())
            ) for c in get(mTradeComm_ix, t1, ())
        ) for dst in get(mTradeRoutes_ix2_01, (t1, r), ())
    )
);
en_flush_item()
# eqExportRowUp(expp, comm, region, year, timeslice)$mExportRowUp(expp, comm, region, year, timeslice)
en_begin("eqExportRowUp(expp, comm, region, year, timeslice)")
@constraint(
    model,
    [(e, c, r, y, s) in mExportRowUp, wy in wyear; (wy, y) in mWyearYear],
    vExportRow[(e, c, r, y, s), wy] <= (
        if haskey(pExportRowUp, (e, r, y, s))
            pExportRowUp[(e, r, y, s)]
        else
            pExportRowUpDef
        end
    ) * prod(
        (
            if haskey(pExpWeatherUp, (wth1, e))
                pExpWeatherUp[(wth1, e)]
            else
                pExpWeatherUpDef
            end
        ) * (
            sum(
                sum((haskey(pWeather, (wth1, wy, rw, y, sw)) ? pWeather[(wth1, wy, rw, y, sw)] : pWeatherDef) for sw in get(mTimesliceAncestorE_ix, s, ()); init = 0) for rw in get(mWeatherRegionAt_ix, (wth1, r), ())
            ; init = 0)
        ) for wth1 in get(mExpWeatherUp_ix, e, ())
    ; init = 1)
);
en_flush_item()
# eqExportRowLo(expp, comm, region, year, timeslice)$meqExportRowLo(expp, comm, region, year, timeslice)
en_begin("eqExportRowLo(expp, comm, region, year, timeslice)")
@constraint(
    model,
    [(e, c, r, y, s) in meqExportRowLo, wy in wyear; (wy, y) in mWyearYear],
    vExportRow[(e, c, r, y, s), wy] >= (
        if haskey(pExportRowLo, (e, r, y, s))
            pExportRowLo[(e, r, y, s)]
        else
            pExportRowLoDef
        end
    ) * prod(
        (
            if haskey(pExpWeatherLo, (wth1, e))
                pExpWeatherLo[(wth1, e)]
            else
                pExpWeatherLoDef
            end
        ) * (
            sum(
                sum((haskey(pWeather, (wth1, wy, rw, y, sw)) ? pWeather[(wth1, wy, rw, y, sw)] : pWeatherDef) for sw in get(mTimesliceAncestorE_ix, s, ()); init = 0) for rw in get(mWeatherRegionAt_ix, (wth1, r), ())
            ; init = 0)
        ) for wth1 in get(mExpWeatherLo_ix, e, ())
    ; init = 1)
);
en_begin("eqExportRowFx(expp, comm, region, year, timeslice)")
@constraint(
    model,
    [(e, c, r, y, s) in meqExportRowFx, wy in wyear; (wy, y) in mWyearYear],
    vExportRow[(e, c, r, y, s), wy] == (
        if haskey(pExportRowLo, (e, r, y, s))
            pExportRowLo[(e, r, y, s)]
        else
            pExportRowLoDef
        end
    ) * prod(
        (
            if haskey(pExpWeatherLo, (wth1, e))
                pExpWeatherLo[(wth1, e)]
            else
                pExpWeatherLoDef
            end
        ) * (
            sum(
                sum((haskey(pWeather, (wth1, wy, rw, y, sw)) ? pWeather[(wth1, wy, rw, y, sw)] : pWeatherDef) for sw in get(mTimesliceAncestorE_ix, s, ()); init = 0) for rw in get(mWeatherRegionAt_ix, (wth1, r), ())
            ; init = 0)
        ) for wth1 in get(mExpWeatherLo_ix, e, ())
    ; init = 1)
);
en_flush_item()
# eqExportRowCum(expp, comm)$mExpComm(expp, comm)
en_begin("eqExportRowCum(expp, comm)")
@constraint(
    model,
    [(e, c) in mExpComm],
    vExportRowCum[(e, c)] == sum(
        (
            if haskey(pPeriodLen, (y))
                pPeriodLen[(y)]
            else
                pPeriodLenDef
            end
        ) *
        (
            if haskey(pTimesliceWeight, (y, s))
                pTimesliceWeight[(y, s)]
            else
                pTimesliceWeightDef
            end
        ) *
        sum((haskey(pWyearWeight, (wy, y)) ? pWyearWeight[(wy, y)] : pWyearWeightDef) * vExportRow[(e, c, r, y, s), wy] for wy in wyear if (wy, y) in mWyearYear; init = 0) for r in region for y in year for
        s in timeslice if (e, c, r, y, s) in mExportRow
    )
);
en_flush_item()
# eqExportRowResUp(expp, comm)$mExportRowCumUp(expp, comm)
en_begin("eqExportRowResUp(expp, comm)")
@constraint(
    model,
    [(e, c) in mExportRowCumUp],
    vExportRowCum[(e, c)] <= (
        if haskey(pExportRowRes, (e))
            pExportRowRes[(e)]
        else
            pExportRowResDef
        end
    )
);
en_flush_item()
# eqExportRowCost(expp, region, year)$mExportRowCost(expp, region, year)
en_begin("eqExportRowCost(expp, region, year)")
@constraint(
    model,
    [(e, r, y) in mExportRowCost],
    vExportRowCost[(e, r, y)] ==
    -sum(
        (
            if haskey(pExportRowPrice, (e, r, y, s))
                pExportRowPrice[(e, r, y, s)]
            else
                pExportRowPriceDef
            end
        ) *
        (
            if haskey(pTimesliceWeight, (y, s))
                pTimesliceWeight[(y, s)]
            else
                pTimesliceWeightDef
            end
        ) *
        sum((haskey(pWyearWeight, (wy, y)) ? pWyearWeight[(wy, y)] : pWyearWeightDef) * vExportRow[(e, c, r, y, s), wy] for wy in wyear if (wy, y) in mWyearYear; init = 0) for c in comm for
        s in timeslice if (e, c, r, y, s) in mExportRow
    )
);
en_flush_item()
# eqImportRowUp(imp, comm, region, year, timeslice)$mImportRowUp(imp, comm, region, year, timeslice)
en_begin("eqImportRowUp(imp, comm, region, year, timeslice)")
@constraint(
    model,
    [(i, c, r, y, s) in mImportRowUp, wy in wyear; (wy, y) in mWyearYear],
    vImportRow[(i, c, r, y, s), wy] <= (
        if haskey(pImportRowUp, (i, r, y, s))
            pImportRowUp[(i, r, y, s)]
        else
            pImportRowUpDef
        end
    ) * prod(
        (
            if haskey(pImpWeatherUp, (wth1, i))
                pImpWeatherUp[(wth1, i)]
            else
                pImpWeatherUpDef
            end
        ) * (
            sum(
                sum((haskey(pWeather, (wth1, wy, rw, y, sw)) ? pWeather[(wth1, wy, rw, y, sw)] : pWeatherDef) for sw in get(mTimesliceAncestorE_ix, s, ()); init = 0) for rw in get(mWeatherRegionAt_ix, (wth1, r), ())
            ; init = 0)
        ) for wth1 in get(mImpWeatherUp_ix, i, ())
    ; init = 1)
);
en_flush_item()
# eqImportRowLo(imp, comm, region, year, timeslice)$meqImportRowLo(imp, comm, region, year, timeslice)
en_begin("eqImportRowLo(imp, comm, region, year, timeslice)")
@constraint(
    model,
    [(i, c, r, y, s) in meqImportRowLo, wy in wyear; (wy, y) in mWyearYear],
    vImportRow[(i, c, r, y, s), wy] >= (
        if haskey(pImportRowLo, (i, r, y, s))
            pImportRowLo[(i, r, y, s)]
        else
            pImportRowLoDef
        end
    ) * prod(
        (
            if haskey(pImpWeatherLo, (wth1, i))
                pImpWeatherLo[(wth1, i)]
            else
                pImpWeatherLoDef
            end
        ) * (
            sum(
                sum((haskey(pWeather, (wth1, wy, rw, y, sw)) ? pWeather[(wth1, wy, rw, y, sw)] : pWeatherDef) for sw in get(mTimesliceAncestorE_ix, s, ()); init = 0) for rw in get(mWeatherRegionAt_ix, (wth1, r), ())
            ; init = 0)
        ) for wth1 in get(mImpWeatherLo_ix, i, ())
    ; init = 1)
);
en_begin("eqImportRowFx(imp, comm, region, year, timeslice)")
@constraint(
    model,
    [(i, c, r, y, s) in meqImportRowFx, wy in wyear; (wy, y) in mWyearYear],
    vImportRow[(i, c, r, y, s), wy] == (
        if haskey(pImportRowLo, (i, r, y, s))
            pImportRowLo[(i, r, y, s)]
        else
            pImportRowLoDef
        end
    ) * prod(
        (
            if haskey(pImpWeatherLo, (wth1, i))
                pImpWeatherLo[(wth1, i)]
            else
                pImpWeatherLoDef
            end
        ) * (
            sum(
                sum((haskey(pWeather, (wth1, wy, rw, y, sw)) ? pWeather[(wth1, wy, rw, y, sw)] : pWeatherDef) for sw in get(mTimesliceAncestorE_ix, s, ()); init = 0) for rw in get(mWeatherRegionAt_ix, (wth1, r), ())
            ; init = 0)
        ) for wth1 in get(mImpWeatherLo_ix, i, ())
    ; init = 1)
);
en_flush_item()
# eqImportRowCum(imp, comm)$mImpComm(imp, comm)
en_begin("eqImportRowCum(imp, comm)")
@constraint(
    model,
    [(i, c) in mImpComm],
    vImportRowCum[(i, c)] == sum(
        (
            if haskey(pPeriodLen, (y))
                pPeriodLen[(y)]
            else
                pPeriodLenDef
            end
        ) *
        (
            if haskey(pTimesliceWeight, (y, s))
                pTimesliceWeight[(y, s)]
            else
                pTimesliceWeightDef
            end
        ) *
        sum((haskey(pWyearWeight, (wy, y)) ? pWyearWeight[(wy, y)] : pWyearWeightDef) * vImportRow[(i, c, r, y, s), wy] for wy in wyear if (wy, y) in mWyearYear; init = 0) for r in region for y in year for
        s in timeslice if (i, c, r, y, s) in mImportRow
    )
);
en_flush_item()
# eqImportRowResUp(imp, comm)$mImportRowCumUp(imp, comm)
en_begin("eqImportRowResUp(imp, comm)")
@constraint(
    model,
    [(i, c) in mImportRowCumUp],
    vImportRowCum[(i, c)] <= (
        if haskey(pImportRowRes, (i))
            pImportRowRes[(i)]
        else
            pImportRowResDef
        end
    )
);
en_flush_item()
# eqImportRowCost(imp, region, year)$mImportRowCost(imp, region, year)
en_begin("eqImportRowCost(imp, region, year)")
@constraint(
    model,
    [(i, r, y) in mImportRowCost],
    vImportRowCost[(i, r, y)] == sum(
        (
            if haskey(pImportRowPrice, (i, r, y, s))
                pImportRowPrice[(i, r, y, s)]
            else
                pImportRowPriceDef
            end
        ) *
        (
            if haskey(pTimesliceWeight, (y, s))
                pTimesliceWeight[(y, s)]
            else
                pTimesliceWeightDef
            end
        ) *
        sum((haskey(pWyearWeight, (wy, y)) ? pWyearWeight[(wy, y)] : pWyearWeightDef) * vImportRow[(i, c, r, y, s), wy] for wy in wyear if (wy, y) in mWyearYear; init = 0) for c in comm for
        s in timeslice if (i, c, r, y, s) in mImportRow
    )
);
en_flush_item()
# eqTradeCapFlow(trade, comm, year, timeslice)$meqTradeCapFlow(trade, comm, year, timeslice)
en_begin("eqTradeCapFlow(trade, comm, year, timeslice)")
@constraint(
    model,
    [(t1, c, y, s) in meqTradeCapFlow, wy in wyear; (wy, y) in mWyearYear],
    (
        if haskey(pTimesliceShare, (s))
            pTimesliceShare[(s)]
        else
            pTimesliceShareDef
        end
    ) *
    (
        if haskey(pTradeCap2Act, (t1))
            pTradeCap2Act[(t1)]
        else
            pTradeCap2ActDef
        end
    ) *
    vTradeCap[(t1, y)] >= sum(
        vTradeIr[(t1, c, src, dst, y, s), wy] for
        (src, dst) in get(_routesByTrade, t1, _noRoutes) if
        (t1, c, src, dst, y, s) in mvTradeIr;
        init = 0
    )
);
en_flush_item()
# eqTradeCap(trade, year)$mTradeSpan(trade, year)
en_begin("eqTradeCap(trade, year)")
@constraint(
    model,
    [(t1, y) in mTradeSpan],
    vTradeCap[(t1, y)] ==
    vTradeStockCap[(t1, y)] +
    sum(
        (
            if haskey(pPeriodLen, (yp))
                pPeriodLen[(yp)]
            else
                pPeriodLenDef
            end
        ) * vTradeNewCap[(t1, yp)] - sum(
            vTradeRetiredNewCap[(t1, yp, ye)] * (
                if haskey(pPeriodLen, (ye))
                    pPeriodLen[(ye)]
                else
                    pPeriodLenDef
                end
            ) for ye in year if
            ((t1, yp, ye) in mvTradeRetiredNewCap && ordYear[(y)] >= ordYear[(ye)])
        ) for yp in year if (
            (t1, yp) in mTradeNew &&
            ordYear[(y)] >= ordYear[(yp)] &&
            (
                ordYear[(y)] < (
                    if haskey(pTradeOlife, (t1))
                        pTradeOlife[(t1)]
                    else
                        pTradeOlifeDef
                    end
                ) + ordYear[(yp)] || t1 in mTradeOlifeInf
            )
        );
        init = 0
    ) + sum(
        # a base trade: the weighted capacity of its variants
        (
            if haskey(pTradeVariantWeight, (t1p))
                pTradeVariantWeight[(t1p)]
            else
                pTradeVariantWeightDef
            end
        ) * vTradeCap[(t1p, y)] for
        t1p in trade if ((t1, t1p) in mTradeVariant && (t1p, y) in mTradeSpan);
        init = 0
    )
);
en_flush_item()
# eqTradeCapLo(trade, year)$mTradeCapLo(trade, year)
en_begin("eqTradeCapLo(trade, year)")
@constraint(
    model,
    [(t1, y) in mTradeCapLo],
    vTradeCap[(t1, y)] >= (
        if haskey(pTradeCapLo, (t1, y))
            pTradeCapLo[(t1, y)]
        else
            pTradeCapLoDef
        end
    )
);
en_begin("eqTradeCapFx(trade, year)")
@constraint(
    model,
    [(t1, y) in mTradeCapFx],
    vTradeCap[(t1, y)] == (
        if haskey(pTradeCapLo, (t1, y))
            pTradeCapLo[(t1, y)]
        else
            pTradeCapLoDef
        end
    )
);
en_flush_item()
# eqTradeCapUp(trade, year)$mTradeCapUp(trade, year)
en_begin("eqTradeCapUp(trade, year)")
@constraint(
    model,
    [(t1, y) in mTradeCapUp],
    vTradeCap[(t1, y)] <= (
        if haskey(pTradeCapUp, (t1, y))
            pTradeCapUp[(t1, y)]
        else
            pTradeCapUpDef
        end
    )
);
en_flush_item()
# eqTradeNewCapLo(trade, year)$mTradeNewCapLo(trade, year)
en_begin("eqTradeNewCapLo(trade, year)")
@constraint(
    model,
    [(t1, y) in mTradeNewCapLo],
    vTradeNewCap[(t1, y)] >= (
        if haskey(pTradeNewCapLo, (t1, y))
            pTradeNewCapLo[(t1, y)]
        else
            pTradeNewCapLoDef
        end
    )
);
en_begin("eqTradeNewCapFx(trade, year)")
@constraint(
    model,
    [(t1, y) in mTradeNewCapFx],
    vTradeNewCap[(t1, y)] == (
        if haskey(pTradeNewCapLo, (t1, y))
            pTradeNewCapLo[(t1, y)]
        else
            pTradeNewCapLoDef
        end
    )
);
en_flush_item()
# eqTradeNewCapUp(trade, year)$mTradeNewCapUp(trade, year)
en_begin("eqTradeNewCapUp(trade, year)")
@constraint(
    model,
    [(t1, y) in mTradeNewCapUp],
    vTradeNewCap[(t1, y)] <= (
        if haskey(pTradeNewCapUp, (t1, y))
            pTradeNewCapUp[(t1, y)]
        else
            pTradeNewCapUpDef
        end
    )
);
en_flush_item()
# eqTradeInv(trade, region, year)$mTradeInv(trade, region, year)
en_begin("eqTradeInv(trade, region, year)")
@constraint(
    model,
    [(t1, r, y) in mTradeInv],
    vTradeInv[(t1, r, y)] ==
    (
        if haskey(pTradeInvcost, (t1, r, y))
            pTradeInvcost[(t1, r, y)]
        else
            pTradeInvcostDef
        end
    ) * vTradeNewCap[(t1, y)]
);
en_flush_item()
# eqTradeEac(trade, region, year)$mTradeEac(trade, region, year)
en_begin("eqTradeEac(trade, region, year)")
@constraint(
    model,
    [(t1, r, y) in mTradeEac],
    # [eac-fix] vintaged new-capacity form (pTradeEac applies to NEW capacity only)
    # vTradeNewCap is an annual build rate; pPeriodLen[yp] converts it to the
    # vintage's standing capacity (the same accumulation as eqTradeCap).
    vTradeEac[(t1, r, y)] == sum(
        (
            if haskey(pTradeEac, (t1, r, yp))
                pTradeEac[(t1, r, yp)]
            else
                pTradeEacDef
            end
        ) * (
            if haskey(pPeriodLen, (yp))
                pPeriodLen[(yp)]
            else
                pPeriodLenDef
            end
        ) * vTradeNewCap[(t1, yp)] for yp in year if (
            (t1, yp) in mTradeNew &&
            ordYear[(y)] >= ordYear[(yp)] &&
            # [payback] see eqTechEac.
            (
                ((
                    if haskey(pTradePayback, (t1, r, yp))
                        pTradePayback[(t1, r, yp)]
                    else
                        pTradePaybackDef
                    end
                ) > 0 && ordYear[(y)] < (
                    if haskey(pTradePayback, (t1, r, yp))
                        pTradePayback[(t1, r, yp)]
                    else
                        pTradePaybackDef
                    end
                ) + ordYear[(yp)]) ||
                ((
                    if haskey(pTradePayback, (t1, r, yp))
                        pTradePayback[(t1, r, yp)]
                    else
                        pTradePaybackDef
                    end
                ) <= 0 && (
                    ordYear[(y)] < (
                        if haskey(pTradeOlife, (t1))
                            pTradeOlife[(t1)]
                        else
                            pTradeOlifeDef
                        end
                    ) + ordYear[(yp)] || t1 in mTradeOlifeInf
                ))
            )
        );
        init = 0
    )
);
en_flush_item()
# eqTradeFixom(trade, region, year)$mTradeFixom(trade, region, year)
en_begin("eqTradeFixom(trade, region, year)")
@constraint(
    model,
    [(t1, r, y) in mTradeFixom],
    vTradeFixom[(t1, r, y)] ==
    (
        if haskey(pTradeFixom, (t1, r, y))
            pTradeFixom[(t1, r, y)]
        else
            pTradeFixomDef
        end
    ) * vTradeCap[(t1, y)]
);
en_flush_item()
# eqTradeIrAInp(trade, comm, region, year, timeslice)$mvTradeIrAInp(trade, comm, region, year, timeslice)
en_begin("eqTradeIrAInp(trade, comm, region, year, timeslice)")
@constraint(
    model,
    [(t1, c, r, y, s) in mvTradeIrAInp, wy in wyear; (wy, y) in mWyearYear],
    vTradeIrAInp[(t1, c, r, y, s), wy] ==
    sum(
        (
            if haskey(pTradeIrCsrc2Ainp, (t1, c, r, dst, y, s))
                pTradeIrCsrc2Ainp[(t1, c, r, dst, y, s)]
            else
                pTradeIrCsrc2AinpDef
            end
        ) * sum(vTradeIr[(t1, cp, r, dst, y, s), wy] for cp in comm
              if ((t1, cp) in mTradeComm && (t1, cp, r, dst, y, s) in mvTradeIr))
        for dst in get(mTradeIrCsrc2Ainp_ix, (t1, c, r, y, s), ())
    ) + sum(
        (
            if haskey(pTradeIrCdst2Ainp, (t1, c, src, r, y, s))
                pTradeIrCdst2Ainp[(t1, c, src, r, y, s)]
            else
                pTradeIrCdst2AinpDef
            end
        ) * sum(vTradeIr[(t1, cp, src, r, y, s), wy] for cp in comm
              if ((t1, cp) in mTradeComm && (t1, cp, src, r, y, s) in mvTradeIr))
        for src in get(mTradeIrCdst2Ainp_ix, (t1, c, r, y, s), ())
    ) +
    # capacity terms land in the region the row names, per year x share
    (if haskey(pTimesliceShare, (s)) pTimesliceShare[(s)] else pTimesliceShareDef end) * (
        (if (t1, y) in mTradeNew; vTradeNewCap[(t1, y)]; else; 0; end) * (if haskey(pTradeNCap2AInp, (t1, c, r, y, s)) pTradeNCap2AInp[(t1, c, r, y, s)] else pTradeNCap2AInpDef end) +
        (if (t1, y) in mvTradePhaseOut; vTradePhaseOut[(t1, y)]; else; 0; end) * (if haskey(pTradePho2AInp, (t1, c, r, y, s)) pTradePho2AInp[(t1, c, r, y, s)] else pTradePho2AInpDef end) +
        ((if (t1, y) in mvTradeRetiredStock; vTradeRetiredStock[(t1, y)]; else; 0; end) + sum(vTradeRetiredNewCap[(t1, yp, y)] for yp in year if (t1, yp, y) in mvTradeRetiredNewCap; init = 0)) * (if haskey(pTradeRet2AInp, (t1, c, r, y, s)) pTradeRet2AInp[(t1, c, r, y, s)] else pTradeRet2AInpDef end)
    )
);
en_flush_item()
# eqTradeIrAOut(trade, comm, region, year, timeslice)$mvTradeIrAOut(trade, comm, region, year, timeslice)
en_begin("eqTradeIrAOut(trade, comm, region, year, timeslice)")
@constraint(
    model,
    [(t1, c, r, y, s) in mvTradeIrAOut, wy in wyear; (wy, y) in mWyearYear],
    vTradeIrAOut[(t1, c, r, y, s), wy] ==
    sum(
        (
            if haskey(pTradeIrCsrc2Aout, (t1, c, r, dst, y, s))
                pTradeIrCsrc2Aout[(t1, c, r, dst, y, s)]
            else
                pTradeIrCsrc2AoutDef
            end
        ) * sum(vTradeIr[(t1, cp, r, dst, y, s), wy] for cp in comm
              if ((t1, cp) in mTradeComm && (t1, cp, r, dst, y, s) in mvTradeIr))
        for dst in get(mTradeIrCsrc2Aout_ix, (t1, c, r, y, s), ())
    ) + sum(
        (
            if haskey(pTradeIrCdst2Aout, (t1, c, src, r, y, s))
                pTradeIrCdst2Aout[(t1, c, src, r, y, s)]
            else
                pTradeIrCdst2AoutDef
            end
        ) * sum(vTradeIr[(t1, cp, src, r, y, s), wy] for cp in comm
              if ((t1, cp) in mTradeComm && (t1, cp, src, r, y, s) in mvTradeIr))
        for src in get(mTradeIrCdst2Aout_ix, (t1, c, r, y, s), ())
    ) +
    # capacity terms land in the region the row names, per year x share
    (if haskey(pTimesliceShare, (s)) pTimesliceShare[(s)] else pTimesliceShareDef end) * (
        (if (t1, y) in mTradeNew; vTradeNewCap[(t1, y)]; else; 0; end) * (if haskey(pTradeNCap2AOut, (t1, c, r, y, s)) pTradeNCap2AOut[(t1, c, r, y, s)] else pTradeNCap2AOutDef end) +
        (if (t1, y) in mvTradePhaseOut; vTradePhaseOut[(t1, y)]; else; 0; end) * (if haskey(pTradePho2AOut, (t1, c, r, y, s)) pTradePho2AOut[(t1, c, r, y, s)] else pTradePho2AOutDef end) +
        ((if (t1, y) in mvTradeRetiredStock; vTradeRetiredStock[(t1, y)]; else; 0; end) + sum(vTradeRetiredNewCap[(t1, yp, y)] for yp in year if (t1, yp, y) in mvTradeRetiredNewCap; init = 0)) * (if haskey(pTradeRet2AOut, (t1, c, r, y, s)) pTradeRet2AOut[(t1, c, r, y, s)] else pTradeRet2AOutDef end)
    )
);
en_flush_item()
# eqTradeIrAInpTot(comm, region, year, timeslice)$mvTradeIrAInpTot(comm, region, year, timeslice)
en_begin("eqTradeIrAInpTot(comm, region, year, timeslice)")
@constraint(
    model,
    [(c, r, y, s) in mvTradeIrAInpTot, wy in wyear; (wy, y) in mWyearYear],
    vTradeIrAInpTot[(c, r, y, s), wy] == sum(
        (
            if haskey(pTimesliceAgg, (y, s, sp))
                pTimesliceAgg[(y, s, sp)]
            else
                pTimesliceAggDef
            end
        ) * vTradeIrAInp[(t1, c, r, y, sp), wy] for t1 in trade for sp in timeslice if
        ((c, s, sp) in mCommTimesliceOrParent && (t1, c, r, y, sp) in mvTradeIrAInp)
    )
);
en_flush_item()
# eqTradeIrAOutTot(comm, region, year, timeslice)$mvTradeIrAOutTot(comm, region, year, timeslice)
en_begin("eqTradeIrAOutTot(comm, region, year, timeslice)")
@constraint(
    model,
    [(c, r, y, s) in mvTradeIrAOutTot, wy in wyear; (wy, y) in mWyearYear],
    vTradeIrAOutTot[(c, r, y, s), wy] == sum(
        (
            if haskey(pTimesliceAgg, (y, s, sp))
                pTimesliceAgg[(y, s, sp)]
            else
                pTimesliceAggDef
            end
        ) * vTradeIrAOut[(t1, c, r, y, sp), wy] for t1 in trade for sp in timeslice if
        ((c, s, sp) in mCommTimesliceOrParent && (t1, c, r, y, sp) in mvTradeIrAOut)
    )
);
en_flush_item()
# eqBalLo(comm, region, year, timeslice)$meqBalLo(comm, region, year, timeslice)
en_begin("eqBalLo(comm, region, year, timeslice)")
@constraint(model, [(c, r, y, s) in meqBalLo, wy in wyear; (wy, y) in mWyearYear], vBalance[(c, r, y, s), wy] >= 0);
en_flush_item()
# eqBalUp(comm, region, year, timeslice)$meqBalUp(comm, region, year, timeslice)
en_begin("eqBalUp(comm, region, year, timeslice)")
@constraint(model, [(c, r, y, s) in meqBalUp, wy in wyear; (wy, y) in mWyearYear], vBalance[(c, r, y, s), wy] <= 0);
en_flush_item()
# eqBalFx(comm, region, year, timeslice)$meqBalFx(comm, region, year, timeslice)
en_begin("eqBalFx(comm, region, year, timeslice)")
@constraint(model, [(c, r, y, s) in meqBalFx, wy in wyear; (wy, y) in mWyearYear], vBalance[(c, r, y, s), wy] == 0);
en_flush_item()
# eqBal(comm, region, year, timeslice)$mvBalance(comm, region, year, timeslice)
en_begin("eqBal(comm, region, year, timeslice)")
@constraint(
    model,
    [(c, r, y, s) in mvBalance, wy in wyear; (wy, y) in mWyearYear],
    vBalance[(c, r, y, s), wy] ==
    (
        if (c, r, y, s) in mvOutTot
            vOutTot[(c, r, y, s), wy]
        else
            0
        end
    ) - (
        if (c, r, y, s) in mvInpTot
            vInpTot[(c, r, y, s), wy]
        else
            0
        end
    )
);
en_flush_item()
# [agg-rewrite] eqBalanceRY/vBalanceRY retired (dead reporting: weighted timeslice-sum, unused)
# eqOutTot(comm, region, year, timeslice)$mvOutTot(comm, region, year, timeslice)
en_begin("eqOutTot(comm, region, year, timeslice)")
@constraint(
    model,
    [(c, r, y, s) in mvOutTot, wy in wyear; (wy, y) in mWyearYear],
    vOutTot[(c, r, y, s), wy] ==
    (
        if (c, r, y, s) in mDummyImport
            vDummyImport[(c, r, y, s), wy]
        else
            0
        end
    ) +
    (
        if (c, r, y, s) in mSupOutTot
            vSupOutTot[(c, r, y, s), wy]
        else
            0
        end
    ) +
    (
        if (c, r, y, s) in mEmsFuelTot
            vEmsFuelTot[(c, r, y, s), wy]
        else
            0
        end
    ) +
    (
        if (c, r, y, s) in mAggOut
            vAggOutTot[(c, r, y, s), wy]
        else
            0
        end
    ) +
    (
        if (c, r, y, s) in mTechOutTot
            vTechOutTot[(c, r, y, s), wy]
        else
            0
        end
    ) +
    (
        if (c, r, y, s) in mStorageOutTot
            vStorageOutTot[(c, r, y, s), wy]
        else
            0
        end
    ) +
    (
        if (c, r, y, s) in mImport
            vImportTot[(c, r, y, s), wy]
        else
            0
        end
    ) +
    (
        if (c, r, y, s) in mvTradeIrAOutTot
            vTradeIrAOutTot[(c, r, y, s), wy]
        else
            0
        end
    ) +
    # [agg-rewrite] UP-aggregation of the immediately-finer children's totals
    # (pTimesliceAgg renormalizes intensive values); replaces old mOutSub/vOut2Lo.
    sum(
        (
            if haskey(pTimesliceAgg, (y, s, sp))
                pTimesliceAgg[(y, s, sp)]
            else
                pTimesliceAggDef
            end
        ) * vOutTot[(c, r, y, sp), wy]
        for sp in get(mTimesliceFamily_ix, s, ()) if (c, r, y, sp) in mvOutTot;
        init = 0
    ) +
    # [nested-regions] up-aggregation of the immediately-finer region level.
    # Plain sum: regional quantities are extensive, unlike the intensive
    # timeslice values above.
    sum(
        vOutTot[(c, rp, y, s), wy]
        for rp in get(mRegionFamily_ix, r, ()) if
        ((c, rp, y, s) in mvOutTot && (c, s) in mCommTimeslice);
        init = 0
    )
);
en_flush_item()
# [agg-rewrite] eqOutTotRY/vOutTotRY retired (dead reporting)
# [agg-rewrite] eqOut2Lo removed: down-disaggregation of coarse output is
# replaced by up-aggregation in eqOutTot (vOut2Lo retired). Mirrors GLPK.
# eqInpTot(comm, region, year, timeslice)$mvInpTot(comm, region, year, timeslice)
en_begin("eqInpTot(comm, region, year, timeslice)")
@constraint(
    model,
    [(c, r, y, s) in mvInpTot, wy in wyear; (wy, y) in mWyearYear],
    vInpTot[(c, r, y, s), wy] ==
    (
        if (c, r, y, s) in mvDemInp
            vDemInp[(c, r, y, s), wy]
        else
            0
        end
    ) +
    (
        if (c, r, y, s) in mDummyExport
            vDummyExport[(c, r, y, s), wy]
        else
            0
        end
    ) +
    (
        if (c, r, y, s) in mTechInpTot
            vTechInpTot[(c, r, y, s), wy]
        else
            0
        end
    ) +
    (
        if (c, r, y, s) in mStorageInpTot
            vStorageInpTot[(c, r, y, s), wy]
        else
            0
        end
    ) +
    (
        if (c, r, y, s) in mExport
            vExportTot[(c, r, y, s), wy]
        else
            0
        end
    ) +
    (
        if (c, r, y, s) in mvTradeIrAInpTot
            vTradeIrAInpTot[(c, r, y, s), wy]
        else
            0
        end
    ) +
    # [agg-rewrite] UP-aggregation of the immediately-finer children's totals;
    # replaces old mInpSub/vInp2Lo down-disaggregation collector.
    sum(
        (
            if haskey(pTimesliceAgg, (y, s, sp))
                pTimesliceAgg[(y, s, sp)]
            else
                pTimesliceAggDef
            end
        ) * vInpTot[(c, r, y, sp), wy]
        for sp in get(mTimesliceFamily_ix, s, ()) if (c, r, y, sp) in mvInpTot;
        init = 0
    ) +
    # [nested-regions] up-aggregation of the immediately-finer region level.
    # Plain sum: regional quantities are extensive, unlike the intensive
    # timeslice values above.
    sum(
        vInpTot[(c, rp, y, s), wy]
        for rp in get(mRegionFamily_ix, r, ()) if
        ((c, rp, y, s) in mvInpTot && (c, s) in mCommTimeslice);
        init = 0
    )
);
en_flush_item()
# [agg-rewrite] eqInpTotRY/vInpTotRY retired (dead reporting)
# [agg-rewrite] eqInp2Lo removed: down-disaggregation of coarse input is
# replaced by up-aggregation in eqInpTot (vInp2Lo retired). Mirrors GLPK.
# `vSupOut` is declared over `mSupAva`, which carries the REGION. Gating this
# sum on `mSupComm` alone indexes a region-restricted supply outside its own
# domain: harmless in GLPK/GAMS (full-cube declarations, presolved away) and a
# hard KeyError in Julia/Pyomo, which declare variables over their maps.
# eqSupOutTot(comm, region, year, timeslice)$mSupOutTot(comm, region, year, timeslice)
en_begin("eqSupOutTot(comm, region, year, timeslice)")
@constraint(
    model,
    [(c, r, y, s) in mSupOutTot, wy in wyear; (wy, y) in mWyearYear],
    vSupOutTot[(c, r, y, s), wy] ==
    sum(vSupOut[(s1, c, r, y, s), wy] for s1 in sup
        if ((s1, c) in mSupComm && (s1, c, r, y, s) in mSupAva))
);
en_flush_item()
# eqTechInpTot(comm, region, year, timeslice)$mTechInpTot(comm, region, year, timeslice)
en_begin("eqTechInpTot(comm, region, year, timeslice)")
@constraint(
    model,
    [(c, r, y, s) in mTechInpTot, wy in wyear; (wy, y) in mWyearYear],
    vTechInpTot[(c, r, y, s), wy] ==
    sum(
        (
            if (t, c, r, y, s) in mvTechInp
                vTechInp[(t, c, r, y, s), wy]
            else
                0
            end
        ) for t in get(mTechInpCommSameTimeslice_ix, c, ())
    ) +
    sum(
        sum(
            (
                if haskey(pTimesliceAgg, (y, s, sp))
                    pTimesliceAgg[(y, s, sp)]
                else
                    pTimesliceAggDef
                end
            ) * (
                if (t, c, r, y, sp) in mvTechInp
                    vTechInp[(t, c, r, y, sp), wy]
                else
                    0
                end
            ) for sp in get(mTechInpCommAggTimeslice_ix, (t, c, s), ())
        ) for t in get(mTechInpCommAgg_ix, c, ())
    ) +
    sum(
        (
            if (t, c, r, y, s) in mvTechAInp
                vTechAInp[(t, c, r, y, s), wy]
            else
                0
            end
        ) for t in get(mTechAInpCommSameTimeslice_ix, c, ())
    ) +
    sum(
        sum(
            (
                if haskey(pTimesliceAgg, (y, s, sp))
                    pTimesliceAgg[(y, s, sp)]
                else
                    pTimesliceAggDef
                end
            ) * (
                if (t, c, r, y, sp) in mvTechAInp
                    vTechAInp[(t, c, r, y, sp), wy]
                else
                    0
                end
            ) for sp in get(mTechAInpCommAggTimeslice_ix, (t, c, s), ())
        ) for t in get(mTechAInpCommAgg_ix, c, ())
    )
);
en_flush_item()
# eqTechOutTot(comm, region, year, timeslice)$mTechOutTot(comm, region, year, timeslice)
en_begin("eqTechOutTot(comm, region, year, timeslice)")
@constraint(
    model,
    [(c, r, y, s) in mTechOutTot, wy in wyear; (wy, y) in mWyearYear],
    vTechOutTot[(c, r, y, s), wy] ==
    sum(
        (
            if (t, c, r, y, s) in mvTechOut
                vTechOut[(t, c, r, y, s), wy]
            else
                0
            end
        ) for t in get(mTechOutCommSameTimeslice_ix, c, ())
    ) +
    sum(
        sum(
            (
                if haskey(pTimesliceAgg, (y, s, sp))
                    pTimesliceAgg[(y, s, sp)]
                else
                    pTimesliceAggDef
                end
            ) * (
                if (t, c, r, y, sp) in mvTechOut
                    vTechOut[(t, c, r, y, sp), wy]
                else
                    0
                end
            ) for sp in get(mTechOutCommAggTimeslice_ix, (t, c, s), ())
        ) for t in get(mTechOutCommAgg_ix, c, ())
    ) +
    sum(
        (
            if (t, c, r, y, s) in mvTechAOut
                vTechAOut[(t, c, r, y, s), wy]
            else
                0
            end
        ) for t in get(mTechAOutCommSameTimeslice_ix, c, ())
    ) +
    sum(
        sum(
            (
                if haskey(pTimesliceAgg, (y, s, sp))
                    pTimesliceAgg[(y, s, sp)]
                else
                    pTimesliceAggDef
                end
            ) * (
                if (t, c, r, y, sp) in mvTechAOut
                    vTechAOut[(t, c, r, y, sp), wy]
                else
                    0
                end
            ) for sp in get(mTechAOutCommAggTimeslice_ix, (t, c, s), ())
        ) for t in get(mTechAOutCommAgg_ix, c, ())
    )
);
en_flush_item()
# [agg-rewrite] eqTechOutRY/vTechOutRY retired (dead reporting)
# eqStorageInpTot(comm, region, year, timeslice)$mStorageInpTot(comm, region, year, timeslice)
en_begin("eqStorageInpTot(comm, region, year, timeslice)")
@constraint(
    model,
    [(c, r, y, s) in mStorageInpTot, wy in wyear; (wy, y) in mWyearYear],
    vStorageInpTot[(c, r, y, s), wy] ==
    sum(
        (
            if (st1, c, r, y, s) in mvStorageInp
                vStorageInp[(st1, c, r, y, s), wy]
            else
                0
            end
        ) for st1 in get(mStorageInpCommSameTimeslice_ix, c, ())
    ) +
    sum(
        sum(
            (
                if haskey(pTimesliceAgg, (y, s, sp))
                    pTimesliceAgg[(y, s, sp)]
                else
                    pTimesliceAggDef
                end
            ) * (
                if (st1, c, r, y, sp) in mvStorageInp
                    vStorageInp[(st1, c, r, y, sp), wy]
                else
                    0
                end
            ) for sp in get(mStorageInpCommAggTimeslice_ix, (st1, c, s), ())
        ) for st1 in get(mStorageInpCommAgg_ix, c, ())
    ) +
    sum(
        (
            if (st1, c, r, y, s) in mvStorageAInp
                vStorageAInp[(st1, c, r, y, s), wy]
            else
                0
            end
        ) for st1 in get(mStorageAInpCommSameTimeslice_ix, c, ())
    ) +
    sum(
        sum(
            (
                if haskey(pTimesliceAgg, (y, s, sp))
                    pTimesliceAgg[(y, s, sp)]
                else
                    pTimesliceAggDef
                end
            ) * (
                if (st1, c, r, y, sp) in mvStorageAInp
                    vStorageAInp[(st1, c, r, y, sp), wy]
                else
                    0
                end
            ) for sp in get(mStorageAInpCommAggTimeslice_ix, (st1, c, s), ())
        ) for st1 in get(mStorageAInpCommAgg_ix, c, ())
    )
);
en_flush_item()
# eqStorageOutTot(comm, region, year, timeslice)$mStorageOutTot(comm, region, year, timeslice)
en_begin("eqStorageOutTot(comm, region, year, timeslice)")
@constraint(
    model,
    [(c, r, y, s) in mStorageOutTot, wy in wyear; (wy, y) in mWyearYear],
    vStorageOutTot[(c, r, y, s), wy] ==
    sum(
        (
            if (st1, c, r, y, s) in mvStorageOut
                vStorageOut[(st1, c, r, y, s), wy]
            else
                0
            end
        ) for st1 in get(mStorageOutCommSameTimeslice_ix, c, ())
    ) +
    sum(
        sum(
            (
                if haskey(pTimesliceAgg, (y, s, sp))
                    pTimesliceAgg[(y, s, sp)]
                else
                    pTimesliceAggDef
                end
            ) * (
                if (st1, c, r, y, sp) in mvStorageOut
                    vStorageOut[(st1, c, r, y, sp), wy]
                else
                    0
                end
            ) for sp in get(mStorageOutCommAggTimeslice_ix, (st1, c, s), ())
        ) for st1 in get(mStorageOutCommAgg_ix, c, ())
    ) +
    sum(
        (
            if (st1, c, r, y, s) in mvStorageAOut
                vStorageAOut[(st1, c, r, y, s), wy]
            else
                0
            end
        ) for st1 in get(mStorageAOutCommSameTimeslice_ix, c, ())
    ) +
    sum(
        sum(
            (
                if haskey(pTimesliceAgg, (y, s, sp))
                    pTimesliceAgg[(y, s, sp)]
                else
                    pTimesliceAggDef
                end
            ) * (
                if (st1, c, r, y, sp) in mvStorageAOut
                    vStorageAOut[(st1, c, r, y, sp), wy]
                else
                    0
                end
            ) for sp in get(mStorageAOutCommAggTimeslice_ix, (st1, c, s), ())
        ) for st1 in get(mStorageAOutCommAgg_ix, c, ())
    )
);
en_flush_item()
# eqDummyImportCost(comm, region, year)$mDummyImportCost(comm, region, year)
en_begin("eqDummyImportCost(comm, region, year)")
@constraint(
    model,
    [(c, r, y) in mDummyImportCost],
    vDummyImportCost[(c, r, y)] == sum(
        (
            if haskey(pTimesliceWeight, (y, s))
                pTimesliceWeight[(y, s)]
            else
                pTimesliceWeightDef
            end
        ) *
        (
            if haskey(pDummyImportCost, (c, r, y, s))
                pDummyImportCost[(c, r, y, s)]
            else
                pDummyImportCostDef
            end
        ) *
        (
            if (c, r, y, s) in mDummyImport
                sum((haskey(pWyearWeight, (wy, y)) ? pWyearWeight[(wy, y)] : pWyearWeightDef) * vDummyImport[(c, r, y, s), wy] for wy in wyear if (wy, y) in mWyearYear; init = 0)
            else
                0
            end
        ) for s in get(mDummyImport_ix, (c, r, y), ())
    )
);
en_flush_item()
# eqDummyExportCost(comm, region, year)$mDummyExportCost(comm, region, year)
en_begin("eqDummyExportCost(comm, region, year)")
@constraint(
    model,
    [(c, r, y) in mDummyExportCost],
    vDummyExportCost[(c, r, y)] == sum(
        (
            if haskey(pTimesliceWeight, (y, s))
                pTimesliceWeight[(y, s)]
            else
                pTimesliceWeightDef
            end
        ) *
        (
            if haskey(pDummyExportCost, (c, r, y, s))
                pDummyExportCost[(c, r, y, s)]
            else
                pDummyExportCostDef
            end
        ) *
        (
            if (c, r, y, s) in mDummyExport
                sum((haskey(pWyearWeight, (wy, y)) ? pWyearWeight[(wy, y)] : pWyearWeightDef) * vDummyExport[(c, r, y, s), wy] for wy in wyear if (wy, y) in mWyearYear; init = 0)
            else
                0
            end
        ) for s in get(mDummyExport_ix, (c, r, y), ())
    )
);
en_flush_item()
# eqTaxCost(levy, region, year)$mTaxCost(levy, region, year)
en_begin("eqTaxCost(levy, region, year)")
@constraint(
    model,
    [(lv, r, y) in mTaxCost],
    vTaxCost[(lv, r, y)] ==
    sum(
        (
            if haskey(pTaxCostOut, (lv, c, r, y, s))
                pTaxCostOut[(lv, c, r, y, s)]
            else
                pTaxCostOutDef
            end
        ) *
        (
            if haskey(pTimesliceWeight, (y, s))
                pTimesliceWeight[(y, s)]
            else
                pTimesliceWeightDef
            end
        ) *
        sum((haskey(pWyearWeight, (wy, y)) ? pWyearWeight[(wy, y)] : pWyearWeightDef) * vOutTot[(c, r, y, s), wy] for wy in wyear if (wy, y) in mWyearYear; init = 0) for
        c in comm, s in timeslice if ((c, r, y, s) in mvOutTot && (c, s) in mCommTimeslice && (if haskey(pTaxCostOut, (lv, c, r, y, s)) pTaxCostOut[(lv, c, r, y, s)] else pTaxCostOutDef end) != 0)
    ) +
    sum(
        (
            if haskey(pTaxCostInp, (lv, c, r, y, s))
                pTaxCostInp[(lv, c, r, y, s)]
            else
                pTaxCostInpDef
            end
        ) *
        (
            if haskey(pTimesliceWeight, (y, s))
                pTimesliceWeight[(y, s)]
            else
                pTimesliceWeightDef
            end
        ) *
        sum((haskey(pWyearWeight, (wy, y)) ? pWyearWeight[(wy, y)] : pWyearWeightDef) * vInpTot[(c, r, y, s), wy] for wy in wyear if (wy, y) in mWyearYear; init = 0) for
        c in comm, s in timeslice if ((c, r, y, s) in mvInpTot && (c, s) in mCommTimeslice && (if haskey(pTaxCostInp, (lv, c, r, y, s)) pTaxCostInp[(lv, c, r, y, s)] else pTaxCostInpDef end) != 0)
    ) +
    sum(
        (
            if haskey(pTaxCostBal, (lv, c, r, y, s))
                pTaxCostBal[(lv, c, r, y, s)]
            else
                pTaxCostBalDef
            end
        ) *
        (
            if haskey(pTimesliceWeight, (y, s))
                pTimesliceWeight[(y, s)]
            else
                pTimesliceWeightDef
            end
        ) *
        sum((haskey(pWyearWeight, (wy, y)) ? pWyearWeight[(wy, y)] : pWyearWeightDef) * vBalance[(c, r, y, s), wy] for wy in wyear if (wy, y) in mWyearYear; init = 0) for
        c in comm, s in timeslice if ((c, r, y, s) in mvBalance && (c, s) in mCommTimeslice && (if haskey(pTaxCostBal, (lv, c, r, y, s)) pTaxCostBal[(lv, c, r, y, s)] else pTaxCostBalDef end) != 0)
    )
    + sum(
        (if haskey(pTaxProcAct, (lv, t, r, y, s)) pTaxProcAct[(lv, t, r, y, s)] else pTaxProcActDef end) *
        (if haskey(pTimesliceWeight, (y, s)) pTimesliceWeight[(y, s)] else pTimesliceWeightDef end) *
        sum((haskey(pWyearWeight, (wy, y)) ? pWyearWeight[(wy, y)] : pWyearWeightDef) * vTechAct[(t, r, y, s), wy] for wy in wyear if (wy, y) in mWyearYear; init = 0) for
        t in tech, s in timeslice if ((t, r, y, s) in mvTechAct && (if haskey(pTaxProcAct, (lv, t, r, y, s)) pTaxProcAct[(lv, t, r, y, s)] else pTaxProcActDef end) != 0)
    )
    + sum(
        (if haskey(pTaxProcInp, (lv, t, c, r, y, s)) pTaxProcInp[(lv, t, c, r, y, s)] else pTaxProcInpDef end) *
        (if haskey(pTimesliceWeight, (y, s)) pTimesliceWeight[(y, s)] else pTimesliceWeightDef end) *
        sum((haskey(pWyearWeight, (wy, y)) ? pWyearWeight[(wy, y)] : pWyearWeightDef) * vTechInp[(t, c, r, y, s), wy] for wy in wyear if (wy, y) in mWyearYear; init = 0) for
        t in tech, c in comm, s in timeslice if ((t, c, r, y, s) in mvTechInp && (if haskey(pTaxProcInp, (lv, t, c, r, y, s)) pTaxProcInp[(lv, t, c, r, y, s)] else pTaxProcInpDef end) != 0)
    )
    + sum(
        (if haskey(pTaxProcOut, (lv, t, c, r, y, s)) pTaxProcOut[(lv, t, c, r, y, s)] else pTaxProcOutDef end) *
        (if haskey(pTimesliceWeight, (y, s)) pTimesliceWeight[(y, s)] else pTimesliceWeightDef end) *
        sum((haskey(pWyearWeight, (wy, y)) ? pWyearWeight[(wy, y)] : pWyearWeightDef) * vTechOut[(t, c, r, y, s), wy] for wy in wyear if (wy, y) in mWyearYear; init = 0) for
        t in tech, c in comm, s in timeslice if ((t, c, r, y, s) in mvTechOut && (if haskey(pTaxProcOut, (lv, t, c, r, y, s)) pTaxProcOut[(lv, t, c, r, y, s)] else pTaxProcOutDef end) != 0)
    )
    + sum(
        (if haskey(pTaxProcCap, (lv, t, r, y)) pTaxProcCap[(lv, t, r, y)] else pTaxProcCapDef end) *
        vTechCap[(t, r, y)] for
        t in tech if ((t, r, y) in mTechSpan && (if haskey(pTaxProcCap, (lv, t, r, y)) pTaxProcCap[(lv, t, r, y)] else pTaxProcCapDef end) != 0)
    )
    + sum(
        (if haskey(pTaxProcNcap, (lv, t, r, y)) pTaxProcNcap[(lv, t, r, y)] else pTaxProcNcapDef end) *
        vTechNewCap[(t, r, y)] for
        t in tech if ((t, r, y) in mTechNew && (if haskey(pTaxProcNcap, (lv, t, r, y)) pTaxProcNcap[(lv, t, r, y)] else pTaxProcNcapDef end) != 0)
    )
    + sum(
        (if haskey(pTaxProcCap, (lv, t1, r, y)) pTaxProcCap[(lv, t1, r, y)] else pTaxProcCapDef end) *
        vTradeCap[(t1, y)] for
        t1 in trade if ((t1, y) in mTradeSpan && (if haskey(pTaxProcCap, (lv, t1, r, y)) pTaxProcCap[(lv, t1, r, y)] else pTaxProcCapDef end) != 0)
    )
    + sum(
        (if haskey(pTaxProcNcap, (lv, t1, r, y)) pTaxProcNcap[(lv, t1, r, y)] else pTaxProcNcapDef end) *
        vTradeNewCap[(t1, y)] for
        t1 in trade if ((t1, y) in mTradeNew && (if haskey(pTaxProcNcap, (lv, t1, r, y)) pTaxProcNcap[(lv, t1, r, y)] else pTaxProcNcapDef end) != 0)
    )
    + sum(
        (if haskey(pTaxProcInp, (lv, st1, c, r, y, s)) pTaxProcInp[(lv, st1, c, r, y, s)] else pTaxProcInpDef end) *
        (if haskey(pTimesliceWeight, (y, s)) pTimesliceWeight[(y, s)] else pTimesliceWeightDef end) *
        sum((haskey(pWyearWeight, (wy, y)) ? pWyearWeight[(wy, y)] : pWyearWeightDef) * vStorageInp[(st1, c, r, y, s), wy] for wy in wyear if (wy, y) in mWyearYear; init = 0) for
        st1 in stg, c in comm, s in timeslice if ((st1, c) in mStorageInpComm && (c, s) in mCommTimeslice && (if haskey(pTaxProcInp, (lv, st1, c, r, y, s)) pTaxProcInp[(lv, st1, c, r, y, s)] else pTaxProcInpDef end) != 0)
    )
    + sum(
        (if haskey(pTaxProcOut, (lv, st1, c, r, y, s)) pTaxProcOut[(lv, st1, c, r, y, s)] else pTaxProcOutDef end) *
        (if haskey(pTimesliceWeight, (y, s)) pTimesliceWeight[(y, s)] else pTimesliceWeightDef end) *
        sum((haskey(pWyearWeight, (wy, y)) ? pWyearWeight[(wy, y)] : pWyearWeightDef) * vStorageOut[(st1, c, r, y, s), wy] for wy in wyear if (wy, y) in mWyearYear; init = 0) for
        st1 in stg, c in comm, s in timeslice if ((st1, c) in mStorageOutComm && (c, s) in mCommTimeslice && (if haskey(pTaxProcOut, (lv, st1, c, r, y, s)) pTaxProcOut[(lv, st1, c, r, y, s)] else pTaxProcOutDef end) != 0)
    )
    + sum(
        (if haskey(pTaxProcCap, (lv, st1, r, y)) pTaxProcCap[(lv, st1, r, y)] else pTaxProcCapDef end) *
        vStorageStgCap[(st1, r, y)] for
        st1 in stg if ((st1, r, y) in mStorageStgCap && (if haskey(pTaxProcCap, (lv, st1, r, y)) pTaxProcCap[(lv, st1, r, y)] else pTaxProcCapDef end) != 0)
    )
    + sum(
        (if haskey(pTaxProcNcap, (lv, st1, r, y)) pTaxProcNcap[(lv, st1, r, y)] else pTaxProcNcapDef end) *
        vStorageStgNewCap[(st1, r, y)] for
        st1 in stg if ((st1, r, y) in mStorageStgNew && (if haskey(pTaxProcNcap, (lv, st1, r, y)) pTaxProcNcap[(lv, st1, r, y)] else pTaxProcNcapDef end) != 0)
    )
    + sum(
        (if haskey(pTaxProcInpCap, (lv, st1, r, y)) pTaxProcInpCap[(lv, st1, r, y)] else pTaxProcInpCapDef end) *
        vStorageInpCap[(st1, r, y)] for
        st1 in stg if ((st1, r, y) in mStorageInpCap && (if haskey(pTaxProcInpCap, (lv, st1, r, y)) pTaxProcInpCap[(lv, st1, r, y)] else pTaxProcInpCapDef end) != 0)
    )
    + sum(
        (if haskey(pTaxProcInpNcap, (lv, st1, r, y)) pTaxProcInpNcap[(lv, st1, r, y)] else pTaxProcInpNcapDef end) *
        vStorageInpNewCap[(st1, r, y)] for
        st1 in stg if ((st1, r, y) in mStorageInpNew && (if haskey(pTaxProcInpNcap, (lv, st1, r, y)) pTaxProcInpNcap[(lv, st1, r, y)] else pTaxProcInpNcapDef end) != 0)
    )
    + sum(
        (if haskey(pTaxProcOutCap, (lv, st1, r, y)) pTaxProcOutCap[(lv, st1, r, y)] else pTaxProcOutCapDef end) *
        vStorageOutCap[(st1, r, y)] for
        st1 in stg if ((st1, r, y) in mStorageOutCap && (if haskey(pTaxProcOutCap, (lv, st1, r, y)) pTaxProcOutCap[(lv, st1, r, y)] else pTaxProcOutCapDef end) != 0)
    )
    + sum(
        (if haskey(pTaxProcOutNcap, (lv, st1, r, y)) pTaxProcOutNcap[(lv, st1, r, y)] else pTaxProcOutNcapDef end) *
        vStorageOutNewCap[(st1, r, y)] for
        st1 in stg if ((st1, r, y) in mStorageOutNew && (if haskey(pTaxProcOutNcap, (lv, st1, r, y)) pTaxProcOutNcap[(lv, st1, r, y)] else pTaxProcOutNcapDef end) != 0)
    )
);
en_flush_item()
# eqSubsCost(levy, region, year)$mSubCost(levy, region, year)
en_begin("eqSubsCost(levy, region, year)")
@constraint(
    model,
    [(lv, r, y) in mSubCost],
    vSubsCost[(lv, r, y)] ==
    -sum(
        (
            if haskey(pSubCostOut, (lv, c, r, y, s))
                pSubCostOut[(lv, c, r, y, s)]
            else
                pSubCostOutDef
            end
        ) *
        (
            if haskey(pTimesliceWeight, (y, s))
                pTimesliceWeight[(y, s)]
            else
                pTimesliceWeightDef
            end
        ) *
        sum((haskey(pWyearWeight, (wy, y)) ? pWyearWeight[(wy, y)] : pWyearWeightDef) * vOutTot[(c, r, y, s), wy] for wy in wyear if (wy, y) in mWyearYear; init = 0) for
        c in comm, s in timeslice if ((c, r, y, s) in mvOutTot && (c, s) in mCommTimeslice && (if haskey(pSubCostOut, (lv, c, r, y, s)) pSubCostOut[(lv, c, r, y, s)] else pSubCostOutDef end) != 0)
    ) - sum(
        (
            if haskey(pSubCostInp, (lv, c, r, y, s))
                pSubCostInp[(lv, c, r, y, s)]
            else
                pSubCostInpDef
            end
        ) *
        (
            if haskey(pTimesliceWeight, (y, s))
                pTimesliceWeight[(y, s)]
            else
                pTimesliceWeightDef
            end
        ) *
        sum((haskey(pWyearWeight, (wy, y)) ? pWyearWeight[(wy, y)] : pWyearWeightDef) * vInpTot[(c, r, y, s), wy] for wy in wyear if (wy, y) in mWyearYear; init = 0) for
        c in comm, s in timeslice if ((c, r, y, s) in mvInpTot && (c, s) in mCommTimeslice && (if haskey(pSubCostInp, (lv, c, r, y, s)) pSubCostInp[(lv, c, r, y, s)] else pSubCostInpDef end) != 0)
    ) - sum(
        (
            if haskey(pSubCostBal, (lv, c, r, y, s))
                pSubCostBal[(lv, c, r, y, s)]
            else
                pSubCostBalDef
            end
        ) *
        (
            if haskey(pTimesliceWeight, (y, s))
                pTimesliceWeight[(y, s)]
            else
                pTimesliceWeightDef
            end
        ) *
        sum((haskey(pWyearWeight, (wy, y)) ? pWyearWeight[(wy, y)] : pWyearWeightDef) * vBalance[(c, r, y, s), wy] for wy in wyear if (wy, y) in mWyearYear; init = 0) for
        c in comm, s in timeslice if ((c, r, y, s) in mvBalance && (c, s) in mCommTimeslice && (if haskey(pSubCostBal, (lv, c, r, y, s)) pSubCostBal[(lv, c, r, y, s)] else pSubCostBalDef end) != 0)
    )
    - sum(
        (if haskey(pSubProcAct, (lv, t, r, y, s)) pSubProcAct[(lv, t, r, y, s)] else pSubProcActDef end) *
        (if haskey(pTimesliceWeight, (y, s)) pTimesliceWeight[(y, s)] else pTimesliceWeightDef end) *
        sum((haskey(pWyearWeight, (wy, y)) ? pWyearWeight[(wy, y)] : pWyearWeightDef) * vTechAct[(t, r, y, s), wy] for wy in wyear if (wy, y) in mWyearYear; init = 0) for
        t in tech, s in timeslice if ((t, r, y, s) in mvTechAct && (if haskey(pSubProcAct, (lv, t, r, y, s)) pSubProcAct[(lv, t, r, y, s)] else pSubProcActDef end) != 0)
    )
    - sum(
        (if haskey(pSubProcInp, (lv, t, c, r, y, s)) pSubProcInp[(lv, t, c, r, y, s)] else pSubProcInpDef end) *
        (if haskey(pTimesliceWeight, (y, s)) pTimesliceWeight[(y, s)] else pTimesliceWeightDef end) *
        sum((haskey(pWyearWeight, (wy, y)) ? pWyearWeight[(wy, y)] : pWyearWeightDef) * vTechInp[(t, c, r, y, s), wy] for wy in wyear if (wy, y) in mWyearYear; init = 0) for
        t in tech, c in comm, s in timeslice if ((t, c, r, y, s) in mvTechInp && (if haskey(pSubProcInp, (lv, t, c, r, y, s)) pSubProcInp[(lv, t, c, r, y, s)] else pSubProcInpDef end) != 0)
    )
    - sum(
        (if haskey(pSubProcOut, (lv, t, c, r, y, s)) pSubProcOut[(lv, t, c, r, y, s)] else pSubProcOutDef end) *
        (if haskey(pTimesliceWeight, (y, s)) pTimesliceWeight[(y, s)] else pTimesliceWeightDef end) *
        sum((haskey(pWyearWeight, (wy, y)) ? pWyearWeight[(wy, y)] : pWyearWeightDef) * vTechOut[(t, c, r, y, s), wy] for wy in wyear if (wy, y) in mWyearYear; init = 0) for
        t in tech, c in comm, s in timeslice if ((t, c, r, y, s) in mvTechOut && (if haskey(pSubProcOut, (lv, t, c, r, y, s)) pSubProcOut[(lv, t, c, r, y, s)] else pSubProcOutDef end) != 0)
    )
    - sum(
        (if haskey(pSubProcCap, (lv, t, r, y)) pSubProcCap[(lv, t, r, y)] else pSubProcCapDef end) *
        vTechCap[(t, r, y)] for
        t in tech if ((t, r, y) in mTechSpan && (if haskey(pSubProcCap, (lv, t, r, y)) pSubProcCap[(lv, t, r, y)] else pSubProcCapDef end) != 0)
    )
    - sum(
        (if haskey(pSubProcNcap, (lv, t, r, y)) pSubProcNcap[(lv, t, r, y)] else pSubProcNcapDef end) *
        vTechNewCap[(t, r, y)] for
        t in tech if ((t, r, y) in mTechNew && (if haskey(pSubProcNcap, (lv, t, r, y)) pSubProcNcap[(lv, t, r, y)] else pSubProcNcapDef end) != 0)
    )
    - sum(
        (if haskey(pSubProcCap, (lv, t1, r, y)) pSubProcCap[(lv, t1, r, y)] else pSubProcCapDef end) *
        vTradeCap[(t1, y)] for
        t1 in trade if ((t1, y) in mTradeSpan && (if haskey(pSubProcCap, (lv, t1, r, y)) pSubProcCap[(lv, t1, r, y)] else pSubProcCapDef end) != 0)
    )
    - sum(
        (if haskey(pSubProcNcap, (lv, t1, r, y)) pSubProcNcap[(lv, t1, r, y)] else pSubProcNcapDef end) *
        vTradeNewCap[(t1, y)] for
        t1 in trade if ((t1, y) in mTradeNew && (if haskey(pSubProcNcap, (lv, t1, r, y)) pSubProcNcap[(lv, t1, r, y)] else pSubProcNcapDef end) != 0)
    )
    - sum(
        (if haskey(pSubProcInp, (lv, st1, c, r, y, s)) pSubProcInp[(lv, st1, c, r, y, s)] else pSubProcInpDef end) *
        (if haskey(pTimesliceWeight, (y, s)) pTimesliceWeight[(y, s)] else pTimesliceWeightDef end) *
        sum((haskey(pWyearWeight, (wy, y)) ? pWyearWeight[(wy, y)] : pWyearWeightDef) * vStorageInp[(st1, c, r, y, s), wy] for wy in wyear if (wy, y) in mWyearYear; init = 0) for
        st1 in stg, c in comm, s in timeslice if ((st1, c) in mStorageInpComm && (c, s) in mCommTimeslice && (if haskey(pSubProcInp, (lv, st1, c, r, y, s)) pSubProcInp[(lv, st1, c, r, y, s)] else pSubProcInpDef end) != 0)
    )
    - sum(
        (if haskey(pSubProcOut, (lv, st1, c, r, y, s)) pSubProcOut[(lv, st1, c, r, y, s)] else pSubProcOutDef end) *
        (if haskey(pTimesliceWeight, (y, s)) pTimesliceWeight[(y, s)] else pTimesliceWeightDef end) *
        sum((haskey(pWyearWeight, (wy, y)) ? pWyearWeight[(wy, y)] : pWyearWeightDef) * vStorageOut[(st1, c, r, y, s), wy] for wy in wyear if (wy, y) in mWyearYear; init = 0) for
        st1 in stg, c in comm, s in timeslice if ((st1, c) in mStorageOutComm && (c, s) in mCommTimeslice && (if haskey(pSubProcOut, (lv, st1, c, r, y, s)) pSubProcOut[(lv, st1, c, r, y, s)] else pSubProcOutDef end) != 0)
    )
    - sum(
        (if haskey(pSubProcCap, (lv, st1, r, y)) pSubProcCap[(lv, st1, r, y)] else pSubProcCapDef end) *
        vStorageStgCap[(st1, r, y)] for
        st1 in stg if ((st1, r, y) in mStorageStgCap && (if haskey(pSubProcCap, (lv, st1, r, y)) pSubProcCap[(lv, st1, r, y)] else pSubProcCapDef end) != 0)
    )
    - sum(
        (if haskey(pSubProcNcap, (lv, st1, r, y)) pSubProcNcap[(lv, st1, r, y)] else pSubProcNcapDef end) *
        vStorageStgNewCap[(st1, r, y)] for
        st1 in stg if ((st1, r, y) in mStorageStgNew && (if haskey(pSubProcNcap, (lv, st1, r, y)) pSubProcNcap[(lv, st1, r, y)] else pSubProcNcapDef end) != 0)
    )
    - sum(
        (if haskey(pSubProcInpCap, (lv, st1, r, y)) pSubProcInpCap[(lv, st1, r, y)] else pSubProcInpCapDef end) *
        vStorageInpCap[(st1, r, y)] for
        st1 in stg if ((st1, r, y) in mStorageInpCap && (if haskey(pSubProcInpCap, (lv, st1, r, y)) pSubProcInpCap[(lv, st1, r, y)] else pSubProcInpCapDef end) != 0)
    )
    - sum(
        (if haskey(pSubProcInpNcap, (lv, st1, r, y)) pSubProcInpNcap[(lv, st1, r, y)] else pSubProcInpNcapDef end) *
        vStorageInpNewCap[(st1, r, y)] for
        st1 in stg if ((st1, r, y) in mStorageInpNew && (if haskey(pSubProcInpNcap, (lv, st1, r, y)) pSubProcInpNcap[(lv, st1, r, y)] else pSubProcInpNcapDef end) != 0)
    )
    - sum(
        (if haskey(pSubProcOutCap, (lv, st1, r, y)) pSubProcOutCap[(lv, st1, r, y)] else pSubProcOutCapDef end) *
        vStorageOutCap[(st1, r, y)] for
        st1 in stg if ((st1, r, y) in mStorageOutCap && (if haskey(pSubProcOutCap, (lv, st1, r, y)) pSubProcOutCap[(lv, st1, r, y)] else pSubProcOutCapDef end) != 0)
    )
    - sum(
        (if haskey(pSubProcOutNcap, (lv, st1, r, y)) pSubProcOutNcap[(lv, st1, r, y)] else pSubProcOutNcapDef end) *
        vStorageOutNewCap[(st1, r, y)] for
        st1 in stg if ((st1, r, y) in mStorageOutNew && (if haskey(pSubProcOutNcap, (lv, st1, r, y)) pSubProcOutNcap[(lv, st1, r, y)] else pSubProcOutNcapDef end) != 0)
    )
);
en_flush_item()
# eqCost(region, year)$mvTotalCost(region, year)
en_begin("eqCost(region, year)")
@constraint(
    model,
    [(r, y) in mvTotalCost],
    vTotalCost[(r, y)] ==
    + sum((if (s1, r, y) in mvSupCost
        vSupCost[(s1, r, y)]
    else
        0
    end) for s1 in get(mvSupCost_ix, (r, y), ()))
    +sum((if (t, r, y) in mTechEac
        vTechEac[(t, r, y)]
    else
        0
    end) for t in get(mTechEac_ix, (r, y), ()))
    +sum((if (t, r, y) in mTechRetCost
        vTechRetCost[(t, r, y)]
    else
        0
    end) for t in get(mTechRetCost_ix, (r, y), ()))
    +sum((if (st1, r, y) in mStorageRetCost
        vStorageRetCost[(st1, r, y)]
    else
        0
    end) for st1 in get(mStorageRetCost_ix, (r, y), ()))
    +sum((if (t1, r, y) in mTradeRetCost
        vTradeRetCost[(t1, r, y)]
    else
        0
    end) for t1 in get(mTradeRetCost_ix, (r, y), ()))
    +sum((if (t, r, y) in mTechFixom
        vTechFixom[(t, r, y)]
    else
        0
    end) for t in get(mTechFixom_ix, (r, y), ()))
    +sum((if (t, r, y) in mTechVarom
        vTechVarom[(t, r, y)]
    else
        0
    end) for t in get(mTechVarom_ix, (r, y), ()))
    +sum((if (st1, r, y) in mStorageEac
        vStorageEac[(st1, r, y)]
    else
        0
    end) for st1 in get(mStorageEac_ix, (r, y), ()))
    +sum(
        (if (st1, r, y) in mStorageFixom
            vStorageFixom[(st1, r, y)]
        else
            0
        end) for st1 in get(mStorageFixom_ix, (r, y), ())
    )
    + sum((if (st1,r,y) in mStorageVarom; vStorageVarom[(st1,r,y)]; else 0; end;) for st1 in get(mStorageVarom_ix, (r, y), ()))
    + sum((if (st1,r,y) in mStorageShortCost; vStorageShortCost[(st1,r,y)]; else 0; end;) for st1 in get(mStorageShortCost_ix, (r, y), ()))
    + sum((if (i,r,y) in mImportRowCost; vImportRowCost[(i,r,y)]; else 0; end;) for i in get(mImportRowCost_ix, (r, y), ()))
    + sum((if (e,r,y) in mExportRowCost; vExportRowCost[(e,r,y)]; else 0; end;) for e in get(mExportRowCost_ix, (r, y), ()))
    + sum((if (t1,r,y) in mTradeEac; vTradeEac[(t1,r,y)]; else 0; end;) for t1 in get(mTradeEac_ix, (r, y), ()))
    + sum((if (t1,r,y) in mTradeFixom; vTradeFixom[(t1,r,y)]; else 0; end;) for t1 in get(mTradeFixom_ix, (r, y), ()))
    + sum((if (t1,r,y) in mImportIrCost; vImportIrCost[(t1,r,y)]; else 0; end;) for t1 in get(mImportIrCost_ix, (r, y), ()))
    + sum((if (t1,r,y) in mExportIrCost; vExportIrCost[(t1,r,y)]; else 0; end;) for t1 in get(mExportIrCost_ix, (r, y), ()))
    + sum((if (lv,r,y) in mTaxCost; vTaxCost[(lv,r,y)]; else 0; end;) for lv in get(mTaxCost_ix, (r, y), ()))
    + sum((if (lv,r,y) in mSubCost; vSubsCost[(lv,r,y)]; else 0; end;) for lv in get(mSubCost_ix, (r, y), ()))
    + (if (r,y) in mvTotalUserCosts; vTotalUserCosts[(r,y)]; else 0; end;)
    + sum((if (c,r,y) in mDummyImportCost; vDummyImportCost[(c,r,y)]; else 0; end;) for c in get(mDummyImportCost_ix, (r, y), ()))
    + sum((if (c,r,y) in mDummyExportCost; vDummyExportCost[(c,r,y)]; else 0; end;) for c in get(mDummyExportCost_ix, (r, y), ()))
);
en_flush_item()
# eqObjective
en_begin("eqObjective")
@constraint(
    model,
    vObjective == sum(
        vTotalCost[(r, y)] *
        (
            if haskey(pPeriodLen, (y))
                pPeriodLen[(y)]
            else
                pPeriodLenDef
            end
        ) *
        (
            if haskey(pDiscountFactor, (r, y))
                pDiscountFactor[(r, y)]
            else
                pDiscountFactorDef
            end
        ) *
        (
            if haskey(pObjWeight, (r, y))
                pObjWeight[(r, y)]
            else
                pObjWeightDef
            end
        ) for r in region for y in get(mvTotalCost_ix, r, ())
    )
);
en_flush_item()
println(flog, "\"solver\",,\"", Dates.format(now(), "yyyy-mm-dd HH:MM:SS"), "\"")
en_begin_phase("objective")
@objective(model, Min, vObjective)
include("inc_constraints.jl")
include("inc_costs.jl")
include("inc_solver.jl")
# using Cbc
# set_optimizer(model, Cbc.Optimizer)
include("inc3.jl")
# The solver's own log is the thing to watch on a long solve, so it streams
# at level 1; at level 0 nothing prints, which a solver left to its own
# defaults would ignore.
verbose || set_silent(model)
en_rule("solving")
en_begin_phase("solver"; stream = true)
optimize!(model)
hh = "-100"
if termination_status(model) == MOI.OPTIMAL
    hh = "1"
end
# The solver's own termination status. A run can stop non-OPTIMAL yet still
# carry a usable solution (time limit, tolerance violation), which "-100" alone
# cannot distinguish from no solution at all.
println(
    flog,
    "\"termination status\",\"",
    termination_status(model),
    "\",\"",
    Dates.format(now(), "yyyy-mm-dd HH:MM:SS"),
    "\"",
)
println(
    flog,
    "\"solution status\",",
    hh,
    ",\"",
    Dates.format(now(), "yyyy-mm-dd HH:MM:SS"),
    "\"",
)
# The build's own account of itself: per-phase time and peak RSS, the
# slowest items, and the verdict. `has_values` guards the objective the way
# the output block below does -- a first-order or time-limited run can stop
# with no primal solution at all.
en_summary(string(termination_status(model)),
           has_values(model) ? objective_value(model) : nothing)
include("inc4.jl")
println(flog, "\"export results\",,\"", Dates.format(now(), "yyyy-mm-dd HH:MM:SS"), "\"")

# Print solution. output.jl calls JuMP.value() unguarded; first-order methods
# (pdlp/hipdlp) and time-limited runs can terminate with result_count == 0,
# where value() raises instead of returning a status.
if has_values(model)
    include("output.jl")
else
    println(
        flog,
        "\"no primal solution\",\"",
        termination_status(model),
        "\",\"",
        Dates.format(now(), "yyyy-mm-dd HH:MM:SS"),
        "\"",
    )
end
include("inc5.jl")
println(flog, "\"done\",,\"", Dates.format(now(), "yyyy-mm-dd HH:MM:SS"), "\"")
# The closing rule: everything below it is the calling session again.
en_rule(string("julia: finished ", Dates.format(now(), "HH:MM:SS")))
sayln()
