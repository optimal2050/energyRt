# energyRt 0.71
# Energy Systems Modeling Toolbox for R
# https://energyRt.org

verbose = True
verbose2 = True
# The solver's own log file, filled in by the writer: "" means do not log.
# How it is asked for depends on the solver interface, and the writer knows
# which: `log_option` names the solver option that takes the file, for an
# interface without a `logfile=` argument; "" means `logfile=` is passed.
log_file = ""
log_option = ""
import datetime, sys


def say(*a, **k):
    """Phase narration, gated by `verbose` (energyRt level >= 1)."""
    if verbose:
        print(*a, **k)

say("start time: " + str(datetime.datetime.now().strftime("%H:%M:%S")) + "\n")
flog = open("output/log.csv", "w")
flog.write("parameter,value,time\n")
flog.write(
    '"model language",PyomoConcrete,"'
    + str(datetime.datetime.now().strftime("%H:%M:%S"))
    + '"\n'
)
flog.write('"load data",,"' + str(datetime.datetime.now().strftime("%H:%M:%S")) + '"\n')
import time

seconds = time.time()
import itertools
from pyomo.environ import *
from pyomo.opt import SolverFactory
import pyomo.environ as pyo


class toPar:
    def __init__(self, val, default):
        self.default = default
        self.val = val

    def get(self, key):
        if key in self.val:
            return self.val[key]
        return self.default


exec(open("inc1.py").read())
model = ConcreteModel()
import pandas as pd

# Data source: "sqlite" (input/data.db), "arrow" (input/<name>.arrow) or
# "parquet" (input/<name>.parquet). The R writer (energyRt) rewrites this line
# at write time from the solver's export_format. A table with no rows is not
# written at all -- the model code never reads those -- so a missing table
# reads back as empty rather than failing.
_DATA_FORMAT = "sqlite"
if _DATA_FORMAT == "sqlite":
    import sqlite3

    _con = sqlite3.connect("input/data.db")

    def _read_tbl(name):
        try:
            return pd.read_sql_query(f'SELECT * FROM "{name}"', _con)
        except Exception:
            return pd.DataFrame()

else:
    import os

    try:
        if _DATA_FORMAT == "parquet":
            import pyarrow.parquet as _pq

            _ext, _reader = ".parquet", _pq.read_table
        else:
            import pyarrow.feather as _feather

            _ext, _reader = ".arrow", _feather.read_feather
    except ImportError:
        raise SystemExit(
            "energyRt: the Python package 'pyarrow' is required to read the "
            "model data in the Arrow exchange format.\n"
            "  Install it with en_install_python_deps() in R, or select the "
            "legacy exchange with solver_options$pyomo_cbc_sqlite "
            '(or solver$export_format <- "SQLite").'
        )

    def _read_tbl(name):
        path = "input/" + name + _ext
        if not os.path.exists(path):
            return pd.DataFrame()
        tbl = _reader(path)
        return tbl.to_pandas() if hasattr(tbl, "to_pandas") else tbl


def read_set(name):
    tbl = _read_tbl(name)
    if tbl.shape[1] > 1:
        return tbl.to_records(index=False).tolist()
    else:
        return list(tbl.iloc[:, 0])


def read_dict(name):
    tbl = _read_tbl(name)
    if tbl.shape[1] > 2:
        idx = pd.MultiIndex.from_frame(tbl.drop(columns="value"))
    else:
        idx = tbl.iloc[:, 0].tolist()
    tbl = pd.DataFrame(tbl.value.tolist(), index=idx, columns=["value"])
    return tbl.to_dict()["value"]


say("loading model parameters...")
##### decl par #####
sys.stdout.flush()

# A weather-dependent process carries one weather variate, or a handful; the
# `weather` set reaches thousands on models with per-cluster profiles. The
# equations below transliterate a GAMS `$` domain restriction, which GAMS
# iterates sparsely, so evaluating it as a filter over the whole set makes
# constraint construction O(rows x |weather|). Grouping each mapping once
# restores sparse iteration.
def _weather_index(mapping):
    """{key: [wth, ...]} following `weather` iteration order.

    `weather` is a set, so that order is the one the unindexed filter produced.
    Preserving it keeps each product's factors in their original sequence, which
    matters because floating point multiplication is not associative.
    """
    order = {w: i for i, w in enumerate(weather)}
    ix = {}
    for item in mapping:
        key = item[1:]
        ix.setdefault(key[0] if len(key) == 1 else key, []).append(item[0])
    for k in ix:
        ix[k].sort(key=order.__getitem__)
    return ix


mTechWeatherAfLo_ix = _weather_index(mTechWeatherAfLo)
mTechWeatherAfUp_ix = _weather_index(mTechWeatherAfUp)
mTechWeatherAfsLo_ix = _weather_index(mTechWeatherAfsLo)
mTechWeatherAfsUp_ix = _weather_index(mTechWeatherAfsUp)
mTradeWeatherAfLo_ix = _weather_index(mTradeWeatherAfLo)
mTradeWeatherAfUp_ix = _weather_index(mTradeWeatherAfUp)
mTradeWeatherAfsLo_ix = _weather_index(mTradeWeatherAfsLo)
mTradeWeatherAfsUp_ix = _weather_index(mTradeWeatherAfsUp)
mTechWeatherAfcLo_ix = _weather_index(mTechWeatherAfcLo)
mTechWeatherAfcUp_ix = _weather_index(mTechWeatherAfcUp)
mSupWeatherLo_ix = _weather_index(mSupWeatherLo)
mSupWeatherUp_ix = _weather_index(mSupWeatherUp)
mImpWeatherLo_ix = _weather_index(mImpWeatherLo)
mImpWeatherUp_ix = _weather_index(mImpWeatherUp)
mExpWeatherLo_ix = _weather_index(mExpWeatherLo)
mExpWeatherUp_ix = _weather_index(mExpWeatherUp)
mDemWeather_ix = _weather_index(mDemWeather)
mTechWeatherCinp2use_ix = _weather_index(mTechWeatherCinp2use)
mTradeWeatherIrEff_ix = _weather_index(mTradeWeatherIrEff)
mStorageWeatherStgEff_ix = _weather_index(mStorageWeatherStgEff)
mStorageWeatherOutEff_ix = _weather_index(mStorageWeatherOutEff)
mStorageWeatherInpEff_ix = _weather_index(mStorageWeatherInpEff)
mTechWeatherGinp2use_ix = _weather_index(mTechWeatherGinp2use)
mTechWeatherCinp2ginp_ix = _weather_index(mTechWeatherCinp2ginp)
mTechWeatherCact2cout_ix = _weather_index(mTechWeatherCact2cout)
mTechWeatherUse2cact_ix = _weather_index(mTechWeatherUse2cact)


def _weather_prod(ix, key, coef, wy, r, y, s):
    """The weather product of a coefficient linked through `ix` at `key`: each
    linked series, times its coefficient, read at the region and the nearest
    ancestor timeslice that hold it; 1 when nothing is linked."""
    k = key if isinstance(key, tuple) else (key,)
    p = 1
    for w in ix.get(key, ()):
        p *= coef.get((w,) + k) * sum(
            sum(pWeather.get((w, wy, rw, y, sw)) for sw in mTimesliceAncestorE_ix.get(s, ()))
            for rw in mWeatherRegionAt_ix.get((w, r), ()))
    return p
mStorageWeatherAfLo_ix = _weather_index(mStorageWeatherAfLo)
mStorageWeatherAfUp_ix = _weather_index(mStorageWeatherAfUp)
mStorageWeatherInpAfLo_ix = _weather_index(mStorageWeatherInpAfLo)
mStorageWeatherInpAfUp_ix = _weather_index(mStorageWeatherInpAfUp)
mStorageWeatherOutAfLo_ix = _weather_index(mStorageWeatherOutAfLo)
mStorageWeatherOutAfUp_ix = _weather_index(mStorageWeatherOutAfUp)


# Mappings used as a filter over a whole set, once per constraint row, cost
# O(rows x |set|). Grouping the mapping once makes the iteration sparse, as the
# GAMS `$` restriction these were transliterated from already is.
def _group(mapping, driver, val, key):
    """{key: [member, ...]} following `driver` iteration order.

    `val` is the tuple position of the member being iterated and `key` the
    positions that select it. Order follows `driver` -- the set the unindexed
    filter scanned -- so each sum accumulates its terms in the original
    sequence; floating point addition is not associative.
    """
    order = {x: i for i, x in enumerate(driver)}
    ix = {}
    for item in mapping:
        k = tuple(item[i] for i in key)
        ix.setdefault(k[0] if len(k) == 1 else k, []).append(item[val])
    for k in ix:
        ix[k].sort(key=order.__getitem__)
    return ix


mTimesliceFamily_ix = _group(mTimesliceFamily, timeslice, 1, (0,))
# (weather, region) -> the region whose pWeather series to read. `_group`
# rather than `_weather_index`: that helper keys on everything AFTER the
# weather name and emits the weather, which is the wrong way round here.
mWeatherRegionAt_ix = _group(mWeatherRegionAt, region, 2, (0, 1,))

mRegionFamily_ix = _group(mRegionFamily, region, 1, (0,))
mTechInpCommSameTimeslice_ix = _group(mTechInpCommSameTimeslice, tech, 0, (1,))
mTechInpCommAgg_ix = _group(mTechInpCommAgg, tech, 0, (1,))
mTechAInpCommSameTimeslice_ix = _group(mTechAInpCommSameTimeslice, tech, 0, (1,))
mTechAInpCommAgg_ix = _group(mTechAInpCommAgg, tech, 0, (1,))
mTechInpCommAggTimeslice_ix = _group(mTechInpCommAggTimeslice, timeslice, 2, (0, 1, 3))
mTechAInpCommAggTimeslice_ix = _group(
    mTechAInpCommAggTimeslice, timeslice, 2, (0, 1, 3))
mTechOutCommSameTimeslice_ix = _group(mTechOutCommSameTimeslice, tech, 0, (1,))
mTechOutCommAgg_ix = _group(mTechOutCommAgg, tech, 0, (1,))
mTechAOutCommSameTimeslice_ix = _group(mTechAOutCommSameTimeslice, tech, 0, (1,))
mTechAOutCommAgg_ix = _group(mTechAOutCommAgg, tech, 0, (1,))
mTechOutCommAggTimeslice_ix = _group(mTechOutCommAggTimeslice, timeslice, 2, (0, 1, 3))
mTechProcAggRegion_ix = _group(mTechProcAggRegion, region, 3, (0, 1, 2))
mStorageProcAggRegion_ix = _group(mStorageProcAggRegion, region, 3, (0, 1, 2))
mTechProcAggTimeslice_ix = _group(mTechProcAggTimeslice, timeslice, 3, (0, 1, 2))
mTechAOutCommAggTimeslice_ix = _group(
    mTechAOutCommAggTimeslice, timeslice, 2, (0, 1, 3))


# Indices for the remaining domain-restriction filters; see _group.
mAggregateFactor_ix = _group(mAggregateFactor, comm, 1, (0,))
mCommTimesliceOrParent_ix = _group(mCommTimesliceOrParent, timeslice, 2, (0, 1,))
mCommTimeslice_ix = _group(mCommTimeslice, timeslice, 1, (0,))
mDummyExportCost_ix = _group(mDummyExportCost, comm, 0, (1, 2,))
mDummyExport_ix = _group(mDummyExport, timeslice, 3, (0, 1, 2,))
mDummyImportCost_ix = _group(mDummyImportCost, comm, 0, (1, 2,))
mDummyImport_ix = _group(mDummyImport, timeslice, 3, (0, 1, 2,))
mExpComm_ix = _group(mExpComm, expp, 0, (1,))
mExportIrCost_ix = _group(mExportIrCost, trade, 0, (1, 2,))
mExportRowCost_ix = _group(mExportRowCost, expp, 0, (1, 2,))
mExportRow_ix = _group(mExportRow, timeslice, 4, (0, 1, 2, 3,))
mImpComm_ix = _group(mImpComm, imp, 0, (1,))
mImportIrCost_ix = _group(mImportIrCost, trade, 0, (1, 2,))
mImportRowCost_ix = _group(mImportRowCost, imp, 0, (1, 2,))
mImportRow_ix = _group(mImportRow, timeslice, 4, (0, 1, 2, 3,))
mStorageAInpCommAggTimeslice_ix = _group(mStorageAInpCommAggTimeslice, timeslice, 2, (0, 1, 3,))
mStorageAInpCommAgg_ix = _group(mStorageAInpCommAgg, stg, 0, (1,))
mStorageAInpCommSameTimeslice_ix = _group(mStorageAInpCommSameTimeslice, stg, 0, (1,))
mStorageAOutCommAggTimeslice_ix = _group(mStorageAOutCommAggTimeslice, timeslice, 2, (0, 1, 3,))
mStorageAOutCommAgg_ix = _group(mStorageAOutCommAgg, stg, 0, (1,))
mStorageAOutCommSameTimeslice_ix = _group(mStorageAOutCommSameTimeslice, stg, 0, (1,))
mStorageEac_ix = _group(mStorageEac, stg, 0, (1, 2,))
mStorageFixom_ix = _group(mStorageFixom, stg, 0, (1, 2,))
mStorageInpCommAggTimeslice_ix = _group(mStorageInpCommAggTimeslice, timeslice, 2, (0, 1, 3,))
mStorageInpCommAgg_ix = _group(mStorageInpCommAgg, stg, 0, (1,))
mStorageInpCommSameTimeslice_ix = _group(mStorageInpCommSameTimeslice, stg, 0, (1,))
mStorageInpComm_ix = _group(mStorageInpComm, comm, 1, (0,))
mStorageOutCommAggTimeslice_ix = _group(mStorageOutCommAggTimeslice, timeslice, 2, (0, 1, 3,))
mStorageOutCommAgg_ix = _group(mStorageOutCommAgg, stg, 0, (1,))
mStorageOutCommSameTimeslice_ix = _group(mStorageOutCommSameTimeslice, stg, 0, (1,))
mStorageOutComm_ix = _group(mStorageOutComm, comm, 1, (0,))
mStorageRetCost_ix = _group(mStorageRetCost, stg, 0, (1, 2,))
mStorageStgComm_ix = _group(mStorageStgComm, comm, 1, (0,))
mStorageVarom_ix = _group(mStorageVarom, stg, 0, (1, 2,))
mStorageShortCost_ix = _group(mStorageShortCost, stg, 0, (1, 2,))
# tiers per (stg, comm, region, year): `_group` lists a tier once per timeslice
meqStorageTarget_ix = {
    k: list(dict.fromkeys(v))
    for k, v in _group(meqStorageTarget, tier, 1, (0, 2, 3, 4,)).items()
}
meqStorageTargetS_ix = _group(meqStorageTarget, timeslice, 5, (0, 1, 2, 3, 4,))
mSubCost_ix = _group(mSubCost, levy, 0, (1, 2,))
mSupAva_ix = _group(mSupAva, timeslice, 4, (0, 1, 2, 3,))
mTaxCost_ix = _group(mTaxCost, levy, 0, (1, 2,))
mTechCinp2AInp_ix = _group(mTechCinp2AInp, comm, 2, (0, 1, 3, 4, 5,))
mTechCinp2AOut_ix = _group(mTechCinp2AOut, comm, 2, (0, 1, 3, 4, 5,))
mTechCout2AInp_ix = _group(mTechCout2AInp, comm, 2, (0, 1, 3, 4, 5,))
mTechCout2AOut_ix = _group(mTechCout2AOut, comm, 2, (0, 1, 3, 4, 5,))
mTechEac_ix = _group(mTechEac, tech, 0, (1, 2,))
mTechFixom_ix = _group(mTechFixom, tech, 0, (1, 2,))
mTechGroupComm_ix = _group(mTechGroupComm, comm, 2, (0, 1,))
mTechInpComm_ix0_1 = _group(mTechInpComm, tech, 0, (1,))
mTechInpComm_ix1_0 = _group(mTechInpComm, comm, 1, (0,))
mTechOutComm_ix = _group(mTechOutComm, comm, 1, (0,))
mTechRetCost_ix = _group(mTechRetCost, tech, 0, (1, 2,))
mTechTimeslice_ix = _group(mTechTimeslice, timeslice, 1, (0,))
mTechVarom_ix = _group(mTechVarom, tech, 0, (1, 2,))
mTimesliceParentChildE_ix = _group(mTimesliceParentChildE, timeslice, 1, (0,))
# the slice and its ancestors: a weather is read at the level it is given
mTimesliceAncestorE_ix = _group(mTimesliceParentChildE, timeslice, 0, (1,))
mTradeComm_ix = _group(mTradeComm, comm, 1, (0,))
mTradeEac_ix = _group(mTradeEac, trade, 0, (1, 2,))
mTradeFixom_ix = _group(mTradeFixom, trade, 0, (1, 2,))
mTradeIrCdst2Ainp_ix = _group(mTradeIrCdst2Ainp, region, 2, (0, 1, 3, 4, 5,))
mTradeIrCdst2Aout_ix = _group(mTradeIrCdst2Aout, region, 2, (0, 1, 3, 4, 5,))
mTradeIrCsrc2Ainp_ix = _group(mTradeIrCsrc2Ainp, region, 3, (0, 1, 2, 4, 5,))
mTradeIrCsrc2Aout_ix = _group(mTradeIrCsrc2Aout, region, 3, (0, 1, 2, 4, 5,))
mTradeRetCost_ix = _group(mTradeRetCost, trade, 0, (1, 2,))
mTradeRoutes_ix1_02 = _group(mTradeRoutes, region, 1, (0, 2,))
mTradeRoutes_ix2_01 = _group(mTradeRoutes, region, 2, (0, 1,))
mTradeTimeslice_ix = _group(mTradeTimeslice, timeslice, 1, (0,))
mvStorageInp_ix = _group(mvStorageInp, comm, 1, (0, 2, 3, 4,))
mvStorageOut_ix = _group(mvStorageOut, comm, 1, (0, 2, 3, 4,))
mvStorageRetiredNewCap_ix2_013 = _group(mvStorageRetiredNewCap, year, 2, (0, 1, 3,))
mvStorageRetiredNewCap_ix3_012 = _group(mvStorageRetiredNewCap, year, 3, (0, 1, 2,))
mvSupCost_ix = _group(mvSupCost, sup, 0, (1, 2,))
mvTechAInp_ix = _group(mvTechAInp, comm, 1, (0, 2, 3, 4,))
mvTechAOut_ix = _group(mvTechAOut, comm, 1, (0, 2, 3, 4,))
mvTechAInp_ix3 = {}
for (t, c, r, y, s) in mvTechAInp:
    mvTechAInp_ix3.setdefault((t, r, y), []).append((c, s))
mvTechAOut_ix3 = {}
for (t, c, r, y, s) in mvTechAOut:
    mvTechAOut_ix3.setdefault((t, r, y), []).append((c, s))
mvTechRetiredNewCap_ix2_013 = _group(mvTechRetiredNewCap, year, 2, (0, 1, 3,))
mvTechRetiredNewCap_ix3_012 = _group(mvTechRetiredNewCap, year, 3, (0, 1, 2,))
mvTotalCost_ix = _group(mvTotalCost, year, 1, (0,))
mvTradeRetiredNewCap_ix1_02 = _group(mvTradeRetiredNewCap, year, 1, (0, 2,))
mvTradeRetiredNewCap_ix2_01 = _group(mvTradeRetiredNewCap, year, 2, (0, 1,))

import gc
import os

# Building the model allocates tens of millions of components and produces
# almost no cyclic garbage, so every generational pass walks a growing live set
# to no purpose. freeze() moves what is already loaded out of the collector's
# reach; disable() stops the passes for the build itself.
gc.freeze()
gc.disable()

say("Building Pyomo model")
say(
    "variables... "
    + str(datetime.datetime.now().strftime("%H:%M:%S"))
    + " ("
    + str(round(time.time() - seconds, 2))
    + " s)"
)
model.vTechInv = Var(mTechInv, doc="Overnight investment costs")
model.vTechEac = Var(mTechEac, doc="Annualized investment costs")
model.vTechRetCost = Var(mTechRetCost, doc="Early retirement costs")
model.vTechFixom = Var(mTechFixom, doc="Fixed O&M costs")
model.vTechVarom = Var(
    mTechVarom, doc="Variable O&M costs (AVarom + CVarom + ActVarom)"
)
model.vSupCost = Var(mvSupCost, doc="Supply costs (weighted)")
model.vEmsFuelTot = Var(
    mEmsFuelTot, wyear, doc="Total emissions from fuels combustion (technologies)"
)
model.vBalance = Var(mvBalance, wyear, doc="Net commodity balance (all sources)")
model.vTotalCost = Var(mvTotalCost, doc="Regional annual total costs (weighted)")
model.vObjective = Var(doc="Objective costs")
model.vTaxCost = Var(mTaxCost, doc="Total tax levies (tax costs)")
model.vSubsCost = Var(mSubCost, doc="Total subsidies (substracted from costs)")
model.vAggOutTot = Var(mAggOut, wyear, doc="Aggregated commodity output (weighted)")
model.vDummyImportCost = Var(mDummyImportCost, doc="Dummy import costs (weighted)")
model.vDummyExportCost = Var(mDummyExportCost, doc="Dummy export costs (weighted)")
model.vStorageFixom = Var(mStorageFixom, doc="Storage fixed O&M costs")
model.vStorageVarom = Var(mStorageVarom, doc="Storage variable O&M costs")
model.vStorageShortCost = Var(
    mStorageShortCost, doc="Storage level shortfall costs (weighted)"
)
model.vTradeEac = Var(
    mTradeEac, doc="Annualized investments in Interregional trade capacity"
)
model.vTradeFixom = Var(mTradeFixom, doc="Interregional trade fixed O&M costs")
model.vImportIrCost = Var(mImportIrCost, doc="Import costs from other regions")
model.vExportIrCost = Var(
    mExportIrCost, doc="Credits (revenue) for export to other regions"
)
model.vImportRowCost = Var(mImportRowCost, doc="Import costs from the ROW")
model.vExportRowCost = Var(mExportRowCost, doc="Credits for export to the ROW")
model.vTechNewCap = Var(mTechNew, domain=pyo.NonNegativeReals, doc="New capacity")
model.vTechStockCap = Var(
    mTechSpan, domain=pyo.NonNegativeReals,
    doc="Surviving exogenous (legacy) capacity"
)
model.vTechStockPhaseOut = Var(
    mvTechPhaseOut, domain=pyo.NonNegativeReals,
    doc="Exogenous capacity leaving on the schedule"
)
model.vTechRetiredStock = Var(
    mvTechRetiredStock, domain=pyo.NonNegativeReals, doc="Early retired stock"
)
model.vTechRetiredNewCap = Var(
    mvTechRetiredNewCap, domain=pyo.NonNegativeReals, doc="Early retired new capacity"
)
model.vTechPhaseOut = Var(
    mvTechPhaseOut, domain=pyo.NonNegativeReals, doc="Capacity reaching end of life"
)
model.vStoragePhaseOut = Var(
    mvStoragePhaseOut, domain=pyo.NonNegativeReals, doc="Storage capacity reaching end of life"
)
model.vStorageStockPhaseOut = Var(
    mvStoragePhaseOut, domain=pyo.NonNegativeReals,
    doc="Exogenous storage capacity leaving on the schedule"
)
model.vStorageOutStockCap = Var(
    mStorageOutCap, domain=pyo.NonNegativeReals,
    doc="Surviving exogenous (legacy) capacity"
)
model.vStorageOutRetiredStock = Var(
    mvStorageRetiredStock, domain=pyo.NonNegativeReals, doc="Early retired storage discharging stock"
)
model.vStorageOutRetiredNewCap = Var(
    mvStorageRetiredNewCap, domain=pyo.NonNegativeReals, doc="Early retired new storage discharging capacity"
)
model.vStorageInpStockCap = Var(
    mStorageInpCap, domain=pyo.NonNegativeReals,
    doc="Surviving exogenous (legacy) capacity"
)
model.vStorageInpRetiredStock = Var(
    mvStorageRetiredStock, domain=pyo.NonNegativeReals, doc="Early retired storage charging stock"
)
model.vStorageInpRetiredNewCap = Var(
    mvStorageRetiredNewCap, domain=pyo.NonNegativeReals, doc="Early retired new storage charging capacity"
)
model.vStorageStgStockCap = Var(
    mStorageStgCap, domain=pyo.NonNegativeReals,
    doc="Surviving exogenous (legacy) capacity"
)
model.vStorageStgRetiredStock = Var(
    mvStorageRetiredStock, domain=pyo.NonNegativeReals, doc="Early retired storage energy stock"
)
model.vStorageStgRetiredNewCap = Var(
    mvStorageRetiredNewCap, domain=pyo.NonNegativeReals, doc="Early retired new storage energy capacity"
)
model.vStorageRetCost = Var(mStorageRetCost, doc="Storage early retirement costs")
model.vTradeStockCap = Var(
    mTradeSpan, domain=pyo.NonNegativeReals,
    doc="Surviving exogenous (legacy) capacity"
)
model.vTradePhaseOut = Var(
    mvTradePhaseOut, domain=pyo.NonNegativeReals,
    doc="Trade capacity reaching end of life"
)
model.vTradeStockPhaseOut = Var(
    mvTradePhaseOut, domain=pyo.NonNegativeReals,
    doc="Exogenous trade capacity leaving on the schedule"
)
model.vTradeRetiredStock = Var(
    mvTradeRetiredStock, domain=pyo.NonNegativeReals, doc="Early retired trade stock"
)
model.vTradeRetiredNewCap = Var(
    mvTradeRetiredNewCap, domain=pyo.NonNegativeReals, doc="Early retired new trade capacity"
)
model.vTradeRetCost = Var(mTradeRetCost, doc="Trade early retirement costs")
model.vTechCap = Var(
    mTechSpan, domain=pyo.NonNegativeReals, doc="Total capacity of the technology"
)
model.vTechAct = Var(
    mvTechAct, wyear, domain=pyo.NonNegativeReals, doc="Activity level of technology"
)
model.vTechInp = Var(mvTechInp, wyear, domain=pyo.NonNegativeReals, doc="Input level")
model.vTechOut = Var(
    mvTechOut, wyear,
    domain=pyo.NonNegativeReals,
    doc="Commodity output from technology - tech timeframe",
)
model.vTechAInp = Var(
    mvTechAInp, wyear, domain=pyo.NonNegativeReals, doc="Auxiliary commodity input"
)
model.vTechAOut = Var(
    mvTechAOut, wyear, domain=pyo.NonNegativeReals, doc="Auxiliary commodity output"
)
model.vSupOut = Var(mSupAva, wyear, domain=pyo.NonNegativeReals, doc="Output of supply")
model.vSupReserve = Var(
    mvSupReserve, domain=pyo.NonNegativeReals, doc="Cumulative supply (weighted)"
)
model.vDemInp = Var(mvDemInp, wyear, domain=pyo.NonNegativeReals, doc="Input to demand")
model.vOutTot = Var(
    mvOutTot, wyear,
    doc="Total commodity output (all processes) (weighted)",
)
model.vInpTot = Var(
    mvInpTot, wyear,
    domain=pyo.NonNegativeReals,
    doc="Total commodity input (all processes) (weighted)",
)
# [agg-rewrite] vInp2Lo/vOut2Lo retired (up-aggregation in eqInpTot/eqOutTot)
model.vSupOutTot = Var(
    mSupOutTot, wyear, domain=pyo.NonNegativeReals, doc="Total commodity supply (weighted)"
)
model.vTechInpTot = Var(
    mTechInpTot, wyear,
    domain=pyo.NonNegativeReals,
    doc="Total commodity (main & aux) input to technologies (weighted)",
)
model.vTechOutTot = Var(
    mTechOutTot, wyear,
    domain=pyo.NonNegativeReals,
    doc="Total commodity (main & aux) output from technologies (weighted)",
)
model.vStorageInpTot = Var(
    mStorageInpTot, wyear,
    domain=pyo.NonNegativeReals,
    doc="Total commodity (main & aux) input to storage (weighted)",
)
model.vStorageOutTot = Var(
    mStorageOutTot, wyear,
    domain=pyo.NonNegativeReals,
    doc="Total commodity (main & aux) output from storage (weighted)",
)
model.vStorageAInp = Var(
    mvStorageAInp, wyear, domain=pyo.NonNegativeReals, doc="Aux-commodity input to storage"
)
model.vStorageAOut = Var(
    mvStorageAOut, wyear, domain=pyo.NonNegativeReals, doc="Aux-commodity input from storage"
)
model.vDummyImport = Var(
    mDummyImport, wyear, domain=pyo.NonNegativeReals, doc="Dummy import (for debugging)"
)
model.vDummyExport = Var(
    mDummyExport, wyear, domain=pyo.NonNegativeReals, doc="Dummy export (for debugging)"
)
model.vStorageInp = Var(
    mvStorageInp, wyear, domain=pyo.NonNegativeReals, doc="Storage input"
)
model.vStorageOut = Var(
    mvStorageOut, wyear, domain=pyo.NonNegativeReals, doc="Storage output"
)
model.vStorageLevel = Var(
    mvStorageLevel, wyear, domain=pyo.NonNegativeReals, doc="Storage level"
)
model.vStorageShort = Var(
    meqStorageTarget, wyear, domain=pyo.NonNegativeReals,
    doc="Storage level shortfall below the target"
)
model.vStorageInv = Var(
    mStorageNew, domain=pyo.NonNegativeReals, doc="Storage investments"
)
model.vStorageEac = Var(
    mStorageEac, domain=pyo.NonNegativeReals, doc="Storage EAC investments"
)
model.vStorageOutCap = Var(
    mStorageOutCap, domain=pyo.NonNegativeReals,
    doc="Storage discharging (output) capacity"
)
model.vStorageStgCap = Var(
    mStorageStgCap, domain=pyo.NonNegativeReals,
    doc="Storage energy (storing) capacity"
)
model.vStorageInpCap = Var(
    mStorageInpCap, domain=pyo.NonNegativeReals,
    doc="Storage charging (input) capacity"
)
model.vStorageInpNewCap = Var(
    mStorageInpNew, domain=pyo.NonNegativeReals,
    doc="Storage new charging (input) capacity"
)
model.vStorageStgNewCap = Var(
    mStorageStgNew, domain=pyo.NonNegativeReals,
    doc="Storage new energy (storing) capacity"
)
model.vStorageOutNewCap = Var(
    mStorageOutNew, domain=pyo.NonNegativeReals,
    doc="Storage new discharging (output) capacity"
)
model.vImportTot = Var(
    mImport, wyear,
    domain=pyo.NonNegativeReals,
    doc="Total regional import (Ir + ROW) (weighted)",
)
model.vExportTot = Var(
    mExport, wyear,
    domain=pyo.NonNegativeReals,
    doc="Total regional export (Ir + ROW) (weighted)",
)
model.vTradeIr = Var(
    mvTradeIr, wyear,
    domain=pyo.NonNegativeReals,
    doc="Total physical trade flows between regions",
)
model.vTradeIrAInp = Var(
    mvTradeIrAInp, wyear, domain=pyo.NonNegativeReals, doc="Trade auxilari input"
)
model.vTradeIrAInpTot = Var(
    mvTradeIrAInpTot, wyear,
    domain=pyo.NonNegativeReals,
    doc="Trade total auxilari input (weighted)",
)
model.vTradeIrAOut = Var(
    mvTradeIrAOut, wyear, domain=pyo.NonNegativeReals, doc="Trade auxilari output"
)
model.vTradeIrAOutTot = Var(
    mvTradeIrAOutTot, wyear,
    domain=pyo.NonNegativeReals,
    doc="Trade auxilari output total (weighted)",
)
model.vExportRowCum = Var(
    mExpComm, domain=pyo.NonNegativeReals, doc="Cumulative export to the ROW"
)
model.vExportRow = Var(mExportRow, wyear, domain=pyo.NonNegativeReals, doc="Export to the ROW")
model.vImportRowCum = Var(
    mImpComm, domain=pyo.NonNegativeReals, doc="Cumulative import from the ROW"
)
model.vImportRow = Var(
    mImportRow, wyear, domain=pyo.NonNegativeReals, doc="Import from the ROW"
)
model.vTradeCap = Var(mTradeSpan, domain=pyo.NonNegativeReals, doc="Trade capacity")
model.vTradeInv = Var(
    mTradeEac,
    domain=pyo.NonNegativeReals,
    doc="Investment in trade capacity (overnight)",
)
model.vTradeNewCap = Var(
    mTradeNew, domain=pyo.NonNegativeReals, doc="New trade capacity"
)
# a user cost term may be NEGATIVE (a subsidy), and eqTotalUserCosts is an equality -- bounding this at 0 made such a model infeasible
model.vTotalUserCosts = Var(
    mvTotalUserCosts,
    domain=pyo.Reals,
    doc="Total additional costs (set by user)",
)
exec(open("inc2.py").read())
say(
    "equations... "
    + str(datetime.datetime.now().strftime("%H:%M:%S"))
    + " ("
    + str(round(time.time() - seconds, 2))
    + " s)"
)
# eqTechSng2Sng(tech, region, comm, commp, year, timeslice)$meqTechSng2Sng(tech, region, comm, commp, year, timeslice)
if verbose2:
    print("eqTechSng2Sng ", end="")
sys.stdout.flush()
model.eqTechSng2Sng = Constraint(
    [(*k, wy) for k in meqTechSng2Sng for wy in wyear if (wy, k[4]) in mWyearYear],
    rule=lambda model, t, r, c, cp, y, s, wy: (
        model.vTechInp[t, c, r, y, s, wy] * pTechCinp2use.get((t, c, r, y, s)) * _weather_prod(mTechWeatherCinp2use_ix, (t, c), pTechWeatherCinp2use, wy, r, y, s)
        if (t, c, r, y, s) in mvTechInp
        else 0
    )
    # a technology COARSER than this input draws it at the regions beneath its own
    + sum(
        model.vTechInp[t, c, rp, y, s, wy] * pTechCinp2use.get((t, c, r, y, s)) * _weather_prod(mTechWeatherCinp2use_ix, (t, c), pTechWeatherCinp2use, wy, r, y, s)
        for rp in mTechProcAggRegion_ix.get((t, c, r), ())
    )
    # ... and the TIME twin: pTimesliceAgg renormalises the intensive rate
    + sum(
        pTimesliceAgg.get((y, s, sp))
        * model.vTechInp[t, c, r, y, sp, wy]
        * pTechCinp2use.get((t, c, r, y, s)) * _weather_prod(mTechWeatherCinp2use_ix, (t, c), pTechWeatherCinp2use, wy, r, y, s)
        for sp in mTechProcAggTimeslice_ix.get((t, c, s), ())
    )
    == (model.vTechOut[t, cp, r, y, s, wy])
    / ((pTechUse2cact.get((t, cp, r, y, s)) * _weather_prod(mTechWeatherUse2cact_ix, (t, cp), pTechWeatherUse2cact, wy, r, y, s)) * (pTechCact2cout.get((t, cp, r, y, s)) * _weather_prod(mTechWeatherCact2cout_ix, (t, cp), pTechWeatherCact2cout, wy, r, y, s))),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTechGrp2Sng(tech, region, group, commp, year, timeslice)$meqTechGrp2Sng(tech, region, group, commp, year, timeslice)
if verbose2:
    print("eqTechGrp2Sng ", end="")
sys.stdout.flush()
model.eqTechGrp2Sng = Constraint(
    [(*k, wy) for k in meqTechGrp2Sng for wy in wyear if (wy, k[4]) in mWyearYear],
    rule=lambda model, t, r, g, cp, y, s, wy: (pTechGinp2use.get((t, g, r, y, s)) * _weather_prod(mTechWeatherGinp2use_ix, (t, g), pTechWeatherGinp2use, wy, r, y, s))
    * sum(
        (
            (model.vTechInp[t, c, r, y, s, wy] * (pTechCinp2ginp.get((t, c, r, y, s)) * _weather_prod(mTechWeatherCinp2ginp_ix, (t, c), pTechWeatherCinp2ginp, wy, r, y, s)))
            if (t, c, r, y, s) in mvTechInp
            else 0
        )
        # a process COARSER than this input draws it at the finer cells beneath
        + sum(
            model.vTechInp[t, c, rp, y, s, wy] * (pTechCinp2ginp.get((t, c, r, y, s)) * _weather_prod(mTechWeatherCinp2ginp_ix, (t, c), pTechWeatherCinp2ginp, wy, r, y, s))
            for rp in mTechProcAggRegion_ix.get((t, c, r), ())
        )
        + sum(
            pTimesliceAgg.get((y, s, sp))
            * model.vTechInp[t, c, r, y, sp, wy]
            * (pTechCinp2ginp.get((t, c, r, y, s)) * _weather_prod(mTechWeatherCinp2ginp_ix, (t, c), pTechWeatherCinp2ginp, wy, r, y, s))
            for sp in mTechProcAggTimeslice_ix.get((t, c, s), ())
        )
        for c in mTechGroupComm_ix.get((t, g), ())
    )
    == (model.vTechOut[t, cp, r, y, s, wy])
    / ((pTechUse2cact.get((t, cp, r, y, s)) * _weather_prod(mTechWeatherUse2cact_ix, (t, cp), pTechWeatherUse2cact, wy, r, y, s)) * (pTechCact2cout.get((t, cp, r, y, s)) * _weather_prod(mTechWeatherCact2cout_ix, (t, cp), pTechWeatherCact2cout, wy, r, y, s))),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTechSng2Grp(tech, region, comm, groupp, year, timeslice)$meqTechSng2Grp(tech, region, comm, groupp, year, timeslice)
if verbose2:
    print("eqTechSng2Grp ", end="")
sys.stdout.flush()
model.eqTechSng2Grp = Constraint(
    [(*k, wy) for k in meqTechSng2Grp for wy in wyear if (wy, k[4]) in mWyearYear],
    rule=lambda model, t, r, c, gp, y, s, wy: (
        model.vTechInp[t, c, r, y, s, wy] * pTechCinp2use.get((t, c, r, y, s)) * _weather_prod(mTechWeatherCinp2use_ix, (t, c), pTechWeatherCinp2use, wy, r, y, s)
        if (t, c, r, y, s) in mvTechInp
        else 0
    )
    + sum(
        model.vTechInp[t, c, rp, y, s, wy] * pTechCinp2use.get((t, c, r, y, s)) * _weather_prod(mTechWeatherCinp2use_ix, (t, c), pTechWeatherCinp2use, wy, r, y, s)
        for rp in mTechProcAggRegion_ix.get((t, c, r), ())
    )
    + sum(
        pTimesliceAgg.get((y, s, sp))
        * model.vTechInp[t, c, r, y, sp, wy]
        * pTechCinp2use.get((t, c, r, y, s)) * _weather_prod(mTechWeatherCinp2use_ix, (t, c), pTechWeatherCinp2use, wy, r, y, s)
        for sp in mTechProcAggTimeslice_ix.get((t, c, s), ())
    )
    == sum(
        (
            (
                (model.vTechOut[t, cp, r, y, s, wy])
                / (
                    (pTechUse2cact.get((t, cp, r, y, s)) * _weather_prod(mTechWeatherUse2cact_ix, (t, cp), pTechWeatherUse2cact, wy, r, y, s))
                    * (pTechCact2cout.get((t, cp, r, y, s)) * _weather_prod(mTechWeatherCact2cout_ix, (t, cp), pTechWeatherCact2cout, wy, r, y, s))
                )
            )
            if (t, cp, r, y, s) in mvTechOut
            else 0
        )
        for cp in mTechGroupComm_ix.get((t, gp), ())
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTechGrp2Grp(tech, region, group, groupp, year, timeslice)$meqTechGrp2Grp(tech, region, group, groupp, year, timeslice)
if verbose2:
    print("eqTechGrp2Grp ", end="")
sys.stdout.flush()
model.eqTechGrp2Grp = Constraint(
    [(*k, wy) for k in meqTechGrp2Grp for wy in wyear if (wy, k[4]) in mWyearYear],
    rule=lambda model, t, r, g, gp, y, s, wy: (pTechGinp2use.get((t, g, r, y, s)) * _weather_prod(mTechWeatherGinp2use_ix, (t, g), pTechWeatherGinp2use, wy, r, y, s))
    * sum(
        (
            (model.vTechInp[t, c, r, y, s, wy] * (pTechCinp2ginp.get((t, c, r, y, s)) * _weather_prod(mTechWeatherCinp2ginp_ix, (t, c), pTechWeatherCinp2ginp, wy, r, y, s)))
            if (t, c, r, y, s) in mvTechInp
            else 0
        )
        # a process COARSER than this input draws it at the finer cells beneath
        + sum(
            model.vTechInp[t, c, rp, y, s, wy] * (pTechCinp2ginp.get((t, c, r, y, s)) * _weather_prod(mTechWeatherCinp2ginp_ix, (t, c), pTechWeatherCinp2ginp, wy, r, y, s))
            for rp in mTechProcAggRegion_ix.get((t, c, r), ())
        )
        + sum(
            pTimesliceAgg.get((y, s, sp))
            * model.vTechInp[t, c, r, y, sp, wy]
            * (pTechCinp2ginp.get((t, c, r, y, s)) * _weather_prod(mTechWeatherCinp2ginp_ix, (t, c), pTechWeatherCinp2ginp, wy, r, y, s))
            for sp in mTechProcAggTimeslice_ix.get((t, c, s), ())
        )
        for c in mTechGroupComm_ix.get((t, g), ())
    )
    == sum(
        (
            (
                (model.vTechOut[t, cp, r, y, s, wy])
                / (
                    (pTechUse2cact.get((t, cp, r, y, s)) * _weather_prod(mTechWeatherUse2cact_ix, (t, cp), pTechWeatherUse2cact, wy, r, y, s))
                    * (pTechCact2cout.get((t, cp, r, y, s)) * _weather_prod(mTechWeatherCact2cout_ix, (t, cp), pTechWeatherCact2cout, wy, r, y, s))
                )
            )
            if (t, cp, r, y, s) in mvTechOut
            else 0
        )
        for cp in mTechGroupComm_ix.get((t, gp), ())
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTechShareInpLo(tech, region, group, comm, year, timeslice)$meqTechShareInpLo(tech, region, group, comm, year, timeslice)
if verbose2:
    print("eqTechShareInpLo ", end="")
sys.stdout.flush()
model.eqTechShareInpLo = Constraint(
    [(*k, wy) for k in meqTechShareInpLo for wy in wyear if (wy, k[4]) in mWyearYear],
    rule=lambda model, t, r, g, c, y, s, wy: (model.vTechInp[t, c, r, y, s, wy] if (t, c, r, y, s) in mvTechInp else 0)
        + sum(
            model.vTechInp[t, c, rp, y, s, wy]
            for rp in mTechProcAggRegion_ix.get((t, c, r), ())
        )
        + sum(
            pTimesliceAgg.get((y, s, sp)) * model.vTechInp[t, c, r, y, sp, wy]
            for sp in mTechProcAggTimeslice_ix.get((t, c, s), ())
        )
    >= pTechShareLo.get((t, c, r, y, s))
    * sum(
        (model.vTechInp[t, cp, r, y, s, wy] if (t, cp, r, y, s) in mvTechInp else 0)
        + sum(
            model.vTechInp[t, cp, rp, y, s, wy]
            for rp in mTechProcAggRegion_ix.get((t, cp, r), ())
        )
        + sum(
            pTimesliceAgg.get((y, s, sp)) * model.vTechInp[t, cp, r, y, sp, wy]
            for sp in mTechProcAggTimeslice_ix.get((t, cp, s), ())
        )
        for cp in mTechGroupComm_ix.get((t, g), ())
    ),
)
model.eqTechShareInpFx = Constraint(
    [(*k, wy) for k in meqTechShareInpFx for wy in wyear if (wy, k[4]) in mWyearYear],
    rule=lambda model, t, r, g, c, y, s, wy: (model.vTechInp[t, c, r, y, s, wy] if (t, c, r, y, s) in mvTechInp else 0)
        + sum(
            model.vTechInp[t, c, rp, y, s, wy]
            for rp in mTechProcAggRegion_ix.get((t, c, r), ())
        )
        + sum(
            pTimesliceAgg.get((y, s, sp)) * model.vTechInp[t, c, r, y, sp, wy]
            for sp in mTechProcAggTimeslice_ix.get((t, c, s), ())
        )
    == pTechShareLo.get((t, c, r, y, s))
    * sum(
        (model.vTechInp[t, cp, r, y, s, wy] if (t, cp, r, y, s) in mvTechInp else 0)
        + sum(
            model.vTechInp[t, cp, rp, y, s, wy]
            for rp in mTechProcAggRegion_ix.get((t, cp, r), ())
        )
        + sum(
            pTimesliceAgg.get((y, s, sp)) * model.vTechInp[t, cp, r, y, sp, wy]
            for sp in mTechProcAggTimeslice_ix.get((t, cp, s), ())
        )
        for cp in mTechGroupComm_ix.get((t, g), ())
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTechShareInpUp(tech, region, group, comm, year, timeslice)$meqTechShareInpUp(tech, region, group, comm, year, timeslice)
if verbose2:
    print("eqTechShareInpUp ", end="")
sys.stdout.flush()
model.eqTechShareInpUp = Constraint(
    [(*k, wy) for k in meqTechShareInpUp for wy in wyear if (wy, k[4]) in mWyearYear],
    rule=lambda model, t, r, g, c, y, s, wy: (model.vTechInp[t, c, r, y, s, wy] if (t, c, r, y, s) in mvTechInp else 0)
        + sum(
            model.vTechInp[t, c, rp, y, s, wy]
            for rp in mTechProcAggRegion_ix.get((t, c, r), ())
        )
        + sum(
            pTimesliceAgg.get((y, s, sp)) * model.vTechInp[t, c, r, y, sp, wy]
            for sp in mTechProcAggTimeslice_ix.get((t, c, s), ())
        )
    <= pTechShareUp.get((t, c, r, y, s))
    * sum(
        (model.vTechInp[t, cp, r, y, s, wy] if (t, cp, r, y, s) in mvTechInp else 0)
        + sum(
            model.vTechInp[t, cp, rp, y, s, wy]
            for rp in mTechProcAggRegion_ix.get((t, cp, r), ())
        )
        + sum(
            pTimesliceAgg.get((y, s, sp)) * model.vTechInp[t, cp, r, y, sp, wy]
            for sp in mTechProcAggTimeslice_ix.get((t, cp, s), ())
        )
        for cp in mTechGroupComm_ix.get((t, g), ())
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTechShareOutLo(tech, region, group, comm, year, timeslice)$meqTechShareOutLo(tech, region, group, comm, year, timeslice)
if verbose2:
    print("eqTechShareOutLo ", end="")
sys.stdout.flush()
model.eqTechShareOutLo = Constraint(
    [(*k, wy) for k in meqTechShareOutLo for wy in wyear if (wy, k[4]) in mWyearYear],
    rule=lambda model, t, r, g, c, y, s, wy: model.vTechOut[t, c, r, y, s, wy]
    >= pTechShareLo.get((t, c, r, y, s))
    * sum(
        (model.vTechOut[t, cp, r, y, s, wy] if (t, cp, r, y, s) in mvTechOut else 0)
        for cp in mTechGroupComm_ix.get((t, g), ())
    ),
)
model.eqTechShareOutFx = Constraint(
    [(*k, wy) for k in meqTechShareOutFx for wy in wyear if (wy, k[4]) in mWyearYear],
    rule=lambda model, t, r, g, c, y, s, wy: model.vTechOut[t, c, r, y, s, wy]
    == pTechShareLo.get((t, c, r, y, s))
    * sum(
        (model.vTechOut[t, cp, r, y, s, wy] if (t, cp, r, y, s) in mvTechOut else 0)
        for cp in mTechGroupComm_ix.get((t, g), ())
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTechShareOutUp(tech, region, group, comm, year, timeslice)$meqTechShareOutUp(tech, region, group, comm, year, timeslice)
if verbose2:
    print("eqTechShareOutUp ", end="")
sys.stdout.flush()
model.eqTechShareOutUp = Constraint(
    [(*k, wy) for k in meqTechShareOutUp for wy in wyear if (wy, k[4]) in mWyearYear],
    rule=lambda model, t, r, g, c, y, s, wy: model.vTechOut[t, c, r, y, s, wy]
    <= pTechShareUp.get((t, c, r, y, s))
    * sum(
        (model.vTechOut[t, cp, r, y, s, wy] if (t, cp, r, y, s) in mvTechOut else 0)
        for cp in mTechGroupComm_ix.get((t, g), ())
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTechAInp(tech, comm, region, year, timeslice)$mvTechAInp(tech, comm, region, year, timeslice)
# aux flow at the AUX COMMODITY's slice s; capacity terms are per year x share,
# flow terms are summed over the technology's own slices sp (self or children)
if verbose2:
    print("eqTechAInp ", end="")
sys.stdout.flush()
model.eqTechAInp = Constraint(
    [(*k, wy) for k in meqTechAInp for wy in wyear if (wy, k[3]) in mWyearYear],
    # a process coarser than this aux commodity holds the flow in the finer
    # cells beneath its own; the sum is empty at the commodity's own level
    rule=lambda model, t, c, r, y, s, wy: (model.vTechAInp[t, c, r, y, s, wy] if (t, c, r, y, s) in mvTechAInp else 0)
    + sum(model.vTechAInp[t, c, rp, y, s, wy]
          for rp in mTechProcAggRegion_ix.get((t, c, r), ())
          if (t, c, rp, y, s) in mvTechAInp)
    == pTimesliceShare.get((s)) * (
        ((model.vTechCap[t, r, y] * pTechCap2AInp.get((t, c, r, y, s))) if (t, c, r, y, s) in mTechCap2AInp else 0)
        + ((model.vTechNewCap[t, r, y] * pTechNCap2AInp.get((t, c, r, y, s))) if (t, c, r, y, s) in mTechNCap2AInp else 0)
        + (((model.vTechPhaseOut[t, r, y] if (t, r, y) in mvTechPhaseOut else 0) * pTechPho2AInp.get((t, c, r, y, s))) if (t, c, r, y, s) in mTechPho2AInp else 0)
        + ((((model.vTechRetiredStock[t, r, y] if (t, r, y) in mvTechRetiredStock else 0) + sum(model.vTechRetiredNewCap[t, r, yp, y] for yp in year if (t, r, yp, y) in mvTechRetiredNewCap)) * pTechRet2AInp.get((t, c, r, y, s))) if (t, c, r, y, s) in mTechRet2AInp else 0)
    )
    + sum(
        pTimesliceAgg.get((y, s, sp)) * (
            ((model.vTechAct[t, r, y, sp, wy] * pTechAct2AInp.get((t, c, r, y, sp))) if (t, c, r, y, sp) in mTechAct2AInp else 0)
            + sum(pTechCinp2AInp.get((t, c, cp, r, y, sp)) * model.vTechInp[t, cp, r, y, sp, wy] for cp in mTechCinp2AInp_ix.get((t, c, r, y, sp), ()))
            + sum(pTechCout2AInp.get((t, c, cp, r, y, sp)) * model.vTechOut[t, cp, r, y, sp, wy] for cp in mTechCout2AInp_ix.get((t, c, r, y, sp), ()))
        )
        for sp in mCommTimesliceOrParent_ix.get((c, s), ())
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTechAOut(tech, comm, region, year, timeslice)$mvTechAOut(tech, comm, region, year, timeslice)
# aux flow at the AUX COMMODITY's slice s; capacity terms are per year x share,
# flow terms are summed over the technology's own slices sp (self or children)
if verbose2:
    print("eqTechAOut ", end="")
sys.stdout.flush()
model.eqTechAOut = Constraint(
    [(*k, wy) for k in meqTechAOut for wy in wyear if (wy, k[3]) in mWyearYear],
    # a process coarser than this aux commodity holds the flow in the finer
    # cells beneath its own; the sum is empty at the commodity's own level
    rule=lambda model, t, c, r, y, s, wy: (model.vTechAOut[t, c, r, y, s, wy] if (t, c, r, y, s) in mvTechAOut else 0)
    + sum(model.vTechAOut[t, c, rp, y, s, wy]
          for rp in mTechProcAggRegion_ix.get((t, c, r), ())
          if (t, c, rp, y, s) in mvTechAOut)
    == pTimesliceShare.get((s)) * (
        ((model.vTechCap[t, r, y] * pTechCap2AOut.get((t, c, r, y, s))) if (t, c, r, y, s) in mTechCap2AOut else 0)
        + ((model.vTechNewCap[t, r, y] * pTechNCap2AOut.get((t, c, r, y, s))) if (t, c, r, y, s) in mTechNCap2AOut else 0)
        + (((model.vTechPhaseOut[t, r, y] if (t, r, y) in mvTechPhaseOut else 0) * pTechPho2AOut.get((t, c, r, y, s))) if (t, c, r, y, s) in mTechPho2AOut else 0)
        + ((((model.vTechRetiredStock[t, r, y] if (t, r, y) in mvTechRetiredStock else 0) + sum(model.vTechRetiredNewCap[t, r, yp, y] for yp in year if (t, r, yp, y) in mvTechRetiredNewCap)) * pTechRet2AOut.get((t, c, r, y, s))) if (t, c, r, y, s) in mTechRet2AOut else 0)
    )
    + sum(
        pTimesliceAgg.get((y, s, sp)) * (
            ((model.vTechAct[t, r, y, sp, wy] * pTechAct2AOut.get((t, c, r, y, sp))) if (t, c, r, y, sp) in mTechAct2AOut else 0)
            + sum(pTechCinp2AOut.get((t, c, cp, r, y, sp)) * model.vTechInp[t, cp, r, y, sp, wy] for cp in mTechCinp2AOut_ix.get((t, c, r, y, sp), ()))
            + sum(pTechCout2AOut.get((t, c, cp, r, y, sp)) * model.vTechOut[t, cp, r, y, sp, wy] for cp in mTechCout2AOut_ix.get((t, c, r, y, sp), ()))
        )
        for sp in mCommTimesliceOrParent_ix.get((c, s), ())
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTechAfLo(tech, region, year, timeslice)$meqTechAfLo(tech, region, year, timeslice)
if verbose2:
    print("eqTechAfLo ", end="")
sys.stdout.flush()
model.eqTechAfLo = Constraint(
    [(*k, wy) for k in meqTechAfLo for wy in wyear if (wy, k[2]) in mWyearYear],
    rule=lambda model, t, r, y, s, wy: pTechAfLo.get((t, r, y, s))
    * pTechCap2act.get((t))
    * model.vTechCap[t, r, y]
    * pTimesliceShare.get((s))
    * prod(
        pTechWeatherAfLo.get((wth1, t)) * sum(sum(pWeather.get((wth1, wy, rw, y, sw)) for sw in mTimesliceAncestorE_ix.get(s, ())) for rw in mWeatherRegionAt_ix.get((wth1, r), ()))
        for wth1 in mTechWeatherAfLo_ix.get(t, ())
    )
    <= model.vTechAct[t, r, y, s, wy],
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTechAfUp(tech, region, year, timeslice)$meqTechAfUp(tech, region, year, timeslice)
if verbose2:
    print("eqTechAfUp ", end="")
sys.stdout.flush()
model.eqTechAfUp = Constraint(
    [(*k, wy) for k in meqTechAfUp for wy in wyear if (wy, k[2]) in mWyearYear],
    rule=lambda model, t, r, y, s, wy: model.vTechAct[t, r, y, s, wy]
    <= pTechAfUp.get((t, r, y, s))
    * pTechCap2act.get((t))
    * model.vTechCap[t, r, y]
    * pTimesliceShare.get((s))
    * prod(
        pTechWeatherAfUp.get((wth1, t)) * sum(sum(pWeather.get((wth1, wy, rw, y, sw)) for sw in mTimesliceAncestorE_ix.get(s, ())) for rw in mWeatherRegionAt_ix.get((wth1, r), ()))
        for wth1 in mTechWeatherAfUp_ix.get(t, ())
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTechAfFx(tech, region, year, timeslice)$meqTechAfFx(tech, region, year, timeslice)
if verbose2:
    print("eqTechAfFx ", end="")
sys.stdout.flush()
model.eqTechAfFx = Constraint(
    [(*k, wy) for k in meqTechAfFx for wy in wyear if (wy, k[2]) in mWyearYear],
    rule=lambda model, t, r, y, s, wy: model.vTechAct[t, r, y, s, wy]
    == pTechAfLo.get((t, r, y, s))
    * pTechCap2act.get((t))
    * model.vTechCap[t, r, y]
    * pTimesliceShare.get((s))
    * prod(
        pTechWeatherAfLo.get((wth1, t)) * sum(sum(pWeather.get((wth1, wy, rw, y, sw)) for sw in mTimesliceAncestorE_ix.get(s, ())) for rw in mWeatherRegionAt_ix.get((wth1, r), ()))
        for wth1 in mTechWeatherAfLo_ix.get(t, ())
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTechAfsLo(tech, region, year, timeslice)$meqTechAfsLo(tech, region, year, timeslice)
if verbose2:
    print("eqTechAfsLo ", end="")
sys.stdout.flush()
model.eqTechAfsLo = Constraint(
    [(*k, wy) for k in meqTechAfsLo for wy in wyear if (wy, k[2]) in mWyearYear],
    rule=lambda model, t, r, y, s, wy: pTechAfsLo.get((t, r, y, s))
    * pTechCap2act.get((t))
    * model.vTechCap[t, r, y]
    * pTimesliceShare.get((s))
    * prod(
        pTechWeatherAfsLo.get((wth1, t)) * sum(sum(pWeather.get((wth1, wy, rw, y, sw)) for sw in mTimesliceAncestorE_ix.get(s, ())) for rw in mWeatherRegionAt_ix.get((wth1, r), ()))
        for wth1 in mTechWeatherAfsLo_ix.get(t, ())
    )
    <= sum(
        pTimesliceAgg.get((y, s, sp))
        * (model.vTechAct[t, r, y, sp, wy] if (t, r, y, sp) in mvTechAct else 0)
        for sp in mTimesliceParentChildE_ix.get(s, ())
    ),
)
model.eqTechAfsFx = Constraint(
    [(*k, wy) for k in meqTechAfsFx for wy in wyear if (wy, k[2]) in mWyearYear],
    rule=lambda model, t, r, y, s, wy: pTechAfsLo.get((t, r, y, s))
    * pTechCap2act.get((t))
    * model.vTechCap[t, r, y]
    * pTimesliceShare.get((s))
    * prod(
        pTechWeatherAfsLo.get((wth1, t)) * sum(sum(pWeather.get((wth1, wy, rw, y, sw)) for sw in mTimesliceAncestorE_ix.get(s, ())) for rw in mWeatherRegionAt_ix.get((wth1, r), ()))
        for wth1 in mTechWeatherAfsLo_ix.get(t, ())
    )
    == sum(
        pTimesliceAgg.get((y, s, sp))
        * (model.vTechAct[t, r, y, sp, wy] if (t, r, y, sp) in mvTechAct else 0)
        for sp in mTimesliceParentChildE_ix.get(s, ())
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTechAfsUp(tech, region, year, timeslice)$meqTechAfsUp(tech, region, year, timeslice)
if verbose2:
    print("eqTechAfsUp ", end="")
sys.stdout.flush()
model.eqTechAfsUp = Constraint(
    [(*k, wy) for k in meqTechAfsUp for wy in wyear if (wy, k[2]) in mWyearYear],
    rule=lambda model, t, r, y, s, wy: sum(
        pTimesliceAgg.get((y, s, sp))
        * (model.vTechAct[t, r, y, sp, wy] if (t, r, y, sp) in mvTechAct else 0)
        for sp in mTimesliceParentChildE_ix.get(s, ())
    )
    <= pTechAfsUp.get((t, r, y, s))
    * pTechCap2act.get((t))
    * model.vTechCap[t, r, y]
    * pTimesliceShare.get((s))
    * prod(
        pTechWeatherAfsUp.get((wth1, t)) * sum(sum(pWeather.get((wth1, wy, rw, y, sw)) for sw in mTimesliceAncestorE_ix.get(s, ())) for rw in mWeatherRegionAt_ix.get((wth1, r), ()))
        for wth1 in mTechWeatherAfsUp_ix.get(t, ())
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTechRampUp(tech, region, year, timeslice, timeslicep)$mTechRampUp(tech, region, year, timeslice, timeslicep)
if verbose2:
    print("eqTechRampUp ", end="")
sys.stdout.flush()
model.eqTechRampUp = Constraint(
    [(*k, wy) for k in mTechRampUp for wy in wyear if (wy, k[2]) in mWyearYear],
    rule=lambda model, t, r, y, s, sp, wy: (model.vTechAct[t, r, y, sp, wy])
    * (pTimesliceShare.get((s)))
    / (pTimesliceShare.get((sp)))
    - (model.vTechAct[t, r, y, s, wy])
    <= (
        pTimesliceShare.get((s))
        * pTimesliceShare.get((s))
        * pTechCap2act.get((t))
        * model.vTechCap[t, r, y]
    )
    / (pTechRampUp.get((t, r, y, s))),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTechRampDown(tech, region, year, timeslice, timeslicep)$mTechRampDown(tech, region, year, timeslice, timeslicep)
if verbose2:
    print("eqTechRampDown ", end="")
sys.stdout.flush()
model.eqTechRampDown = Constraint(
    [(*k, wy) for k in mTechRampDown for wy in wyear if (wy, k[2]) in mWyearYear],
    rule=lambda model, t, r, y, s, sp, wy: (model.vTechAct[t, r, y, s, wy])
    - (model.vTechAct[t, r, y, sp, wy])
    * (pTimesliceShare.get((s)))
    / (pTimesliceShare.get((sp)))
    <= (
        pTimesliceShare.get((s))
        * pTimesliceShare.get((s))
        * pTechCap2act.get((t))
        * model.vTechCap[t, r, y]
    )
    / (pTechRampDown.get((t, r, y, s))),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTechActSng(tech, comm, region, year, timeslice)$meqTechActSng(tech, comm, region, year, timeslice)
if verbose2:
    print("eqTechActSng ", end="")
sys.stdout.flush()
model.eqTechActSng = Constraint(
    [(*k, wy) for k in meqTechActSng for wy in wyear if (wy, k[3]) in mWyearYear],
    rule=lambda model, t, c, r, y, s, wy: model.vTechAct[t, r, y, s, wy]
    == (model.vTechOut[t, c, r, y, s, wy]) / ((pTechCact2cout.get((t, c, r, y, s)) * _weather_prod(mTechWeatherCact2cout_ix, (t, c), pTechWeatherCact2cout, wy, r, y, s))),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTechActGrp(tech, group, region, year, timeslice)$meqTechActGrp(tech, group, region, year, timeslice)
if verbose2:
    print("eqTechActGrp ", end="")
sys.stdout.flush()
model.eqTechActGrp = Constraint(
    [(*k, wy) for k in meqTechActGrp for wy in wyear if (wy, k[3]) in mWyearYear],
    rule=lambda model, t, g, r, y, s, wy: model.vTechAct[t, r, y, s, wy]
    == sum(
        (
            ((model.vTechOut[t, c, r, y, s, wy]) / ((pTechCact2cout.get((t, c, r, y, s)) * _weather_prod(mTechWeatherCact2cout_ix, (t, c), pTechWeatherCact2cout, wy, r, y, s))))
            if (t, c, r, y, s) in mvTechOut
            else 0
        )
        for c in mTechGroupComm_ix.get((t, g), ())
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTechAfcOutLo(tech, region, comm, year, timeslice)$meqTechAfcOutLo(tech, region, comm, year, timeslice)
if verbose2:
    print("eqTechAfcOutLo ", end="")
sys.stdout.flush()
model.eqTechAfcOutLo = Constraint(
    [(*k, wy) for k in meqTechAfcOutLo for wy in wyear if (wy, k[3]) in mWyearYear],
    rule=lambda model, t, r, c, y, s, wy: (pTechCact2cout.get((t, c, r, y, s)) * _weather_prod(mTechWeatherCact2cout_ix, (t, c), pTechWeatherCact2cout, wy, r, y, s))
    * pTechAfcLo.get((t, c, r, y, s))
    * pTechCap2act.get((t))
    * model.vTechCap[t, r, y]
    * pTimesliceShare.get((s))
    * prod(
        pTechWeatherAfcLo.get((wth1, t, c)) * sum(sum(pWeather.get((wth1, wy, rw, y, sw)) for sw in mTimesliceAncestorE_ix.get(s, ())) for rw in mWeatherRegionAt_ix.get((wth1, r), ()))
        for wth1 in mTechWeatherAfcLo_ix.get((t, c), ())
    )
    <= model.vTechOut[t, c, r, y, s, wy],
)
model.eqTechAfcOutFx = Constraint(
    [(*k, wy) for k in meqTechAfcOutFx for wy in wyear if (wy, k[3]) in mWyearYear],
    rule=lambda model, t, r, c, y, s, wy: (pTechCact2cout.get((t, c, r, y, s)) * _weather_prod(mTechWeatherCact2cout_ix, (t, c), pTechWeatherCact2cout, wy, r, y, s))
    * pTechAfcLo.get((t, c, r, y, s))
    * pTechCap2act.get((t))
    * model.vTechCap[t, r, y]
    * pTimesliceShare.get((s))
    * prod(
        pTechWeatherAfcLo.get((wth1, t, c)) * sum(sum(pWeather.get((wth1, wy, rw, y, sw)) for sw in mTimesliceAncestorE_ix.get(s, ())) for rw in mWeatherRegionAt_ix.get((wth1, r), ()))
        for wth1 in mTechWeatherAfcLo_ix.get((t, c), ())
    )
    == model.vTechOut[t, c, r, y, s, wy],
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTechAfcOutUp(tech, region, comm, year, timeslice)$meqTechAfcOutUp(tech, region, comm, year, timeslice)
if verbose2:
    print("eqTechAfcOutUp ", end="")
sys.stdout.flush()
model.eqTechAfcOutUp = Constraint(
    [(*k, wy) for k in meqTechAfcOutUp for wy in wyear if (wy, k[3]) in mWyearYear],
    rule=lambda model, t, r, c, y, s, wy: model.vTechOut[t, c, r, y, s, wy]
    <= (pTechCact2cout.get((t, c, r, y, s)) * _weather_prod(mTechWeatherCact2cout_ix, (t, c), pTechWeatherCact2cout, wy, r, y, s))
    * pTechAfcUp.get((t, c, r, y, s))
    * pTechCap2act.get((t))
    * model.vTechCap[t, r, y]
    * pTimesliceShare.get((s))
    * prod(
        pTechWeatherAfcUp.get((wth1, t, c)) * sum(sum(pWeather.get((wth1, wy, rw, y, sw)) for sw in mTimesliceAncestorE_ix.get(s, ())) for rw in mWeatherRegionAt_ix.get((wth1, r), ()))
        for wth1 in mTechWeatherAfcUp_ix.get((t, c), ())
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTechAfcInpLo(tech, region, comm, year, timeslice)$meqTechAfcInpLo(tech, region, comm, year, timeslice)
if verbose2:
    print("eqTechAfcInpLo ", end="")
sys.stdout.flush()
model.eqTechAfcInpLo = Constraint(
    [(*k, wy) for k in meqTechAfcInpLo for wy in wyear if (wy, k[3]) in mWyearYear],
    rule=lambda model, t, r, c, y, s, wy: pTechAfcLo.get((t, c, r, y, s))
    * pTechCap2act.get((t))
    * model.vTechCap[t, r, y]
    * pTimesliceShare.get((s))
    * prod(
        pTechWeatherAfcLo.get((wth1, t, c)) * sum(sum(pWeather.get((wth1, wy, rw, y, sw)) for sw in mTimesliceAncestorE_ix.get(s, ())) for rw in mWeatherRegionAt_ix.get((wth1, r), ()))
        for wth1 in mTechWeatherAfcLo_ix.get((t, c), ())
    )
    <= model.vTechInp[t, c, r, y, s, wy],
)
model.eqTechAfcInpFx = Constraint(
    [(*k, wy) for k in meqTechAfcInpFx for wy in wyear if (wy, k[3]) in mWyearYear],
    rule=lambda model, t, r, c, y, s, wy: pTechAfcLo.get((t, c, r, y, s))
    * pTechCap2act.get((t))
    * model.vTechCap[t, r, y]
    * pTimesliceShare.get((s))
    * prod(
        pTechWeatherAfcLo.get((wth1, t, c)) * sum(sum(pWeather.get((wth1, wy, rw, y, sw)) for sw in mTimesliceAncestorE_ix.get(s, ())) for rw in mWeatherRegionAt_ix.get((wth1, r), ()))
        for wth1 in mTechWeatherAfcLo_ix.get((t, c), ())
    )
    == model.vTechInp[t, c, r, y, s, wy],
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTechAfcInpUp(tech, region, comm, year, timeslice)$meqTechAfcInpUp(tech, region, comm, year, timeslice)
if verbose2:
    print("eqTechAfcInpUp ", end="")
sys.stdout.flush()
model.eqTechAfcInpUp = Constraint(
    [(*k, wy) for k in meqTechAfcInpUp for wy in wyear if (wy, k[3]) in mWyearYear],
    rule=lambda model, t, r, c, y, s, wy: model.vTechInp[t, c, r, y, s, wy]
    <= pTechAfcUp.get((t, c, r, y, s))
    * pTechCap2act.get((t))
    * model.vTechCap[t, r, y]
    * pTimesliceShare.get((s))
    * prod(
        pTechWeatherAfcUp.get((wth1, t, c)) * sum(sum(pWeather.get((wth1, wy, rw, y, sw)) for sw in mTimesliceAncestorE_ix.get(s, ())) for rw in mWeatherRegionAt_ix.get((wth1, r), ()))
        for wth1 in mTechWeatherAfcUp_ix.get((t, c), ())
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTechCap(tech, region, year)$mTechSpan(tech, region, year)
if verbose2:
    print("eqTechCap ", end="")
sys.stdout.flush()
model.eqTechCap = Constraint(
    mTechSpan,
    rule=lambda model, t, r, y: model.vTechCap[t, r, y]
    == model.vTechStockCap[t, r, y]
    + sum(
        pPeriodLen.get((yp)) * model.vTechNewCap[t, r, yp]
        - sum(
            model.vTechRetiredNewCap[t, r, yp, ye] * pPeriodLen.get((ye))
            for ye in year
            if (
                (t, r, yp, ye) in mvTechRetiredNewCap
                and ordYear.get((y)) >= ordYear.get((ye))
            )
        )
        for yp in year
        if (t, r, yp, y) in mTechCohort
    )
    # a base technology: the weighted capacity of its variants
    + sum(
        pTechVariantWeight.get((tp)) * model.vTechCap[tp, r, y]
        for tp in tech
        if (t, tp) in mTechVariant and (tp, r, y) in mTechSpan
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTechCapLo(tech, region, year)$mTechCapLo(tech, region, year)
if verbose2:
    print("eqTechCapLo ", end="")
sys.stdout.flush()
model.eqTechCapLo = Constraint(
    mTechCapLo,
    rule=lambda model, t, r, y: model.vTechCap[t, r, y] >= pTechCapLo.get((t, r, y)),
)
model.eqTechCapFx = Constraint(
    mTechCapFx,
    rule=lambda model, t, r, y: model.vTechCap[t, r, y] == pTechCapLo.get((t, r, y)),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTechCapUp(tech, region, year)$mTechCapUp(tech, region, year)
if verbose2:
    print("eqTechCapUp ", end="")
sys.stdout.flush()
model.eqTechCapUp = Constraint(
    mTechCapUp,
    rule=lambda model, t, r, y: model.vTechCap[t, r, y] <= pTechCapUp.get((t, r, y)),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTechNewCapLo(tech, region, year)$mTechNewCapLo(tech, region, year)
if verbose2:
    print("eqTechNewCapLo ", end="")
sys.stdout.flush()
model.eqTechNewCapLo = Constraint(
    mTechNewCapLo,
    rule=lambda model, t, r, y: model.vTechNewCap[t, r, y]
    >= pTechNewCapLo.get((t, r, y)),
)
model.eqTechNewCapFx = Constraint(
    mTechNewCapFx,
    rule=lambda model, t, r, y: model.vTechNewCap[t, r, y]
    == pTechNewCapLo.get((t, r, y)),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTechNewCapUp(tech, region, year)$mTechNewCapUp(tech, region, year)
if verbose2:
    print("eqTechNewCapUp ", end="")
sys.stdout.flush()
model.eqTechNewCapUp = Constraint(
    mTechNewCapUp,
    rule=lambda model, t, r, y: model.vTechNewCap[t, r, y]
    <= pTechNewCapUp.get((t, r, y)),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTechRetiredNewCap(tech, region, year)$meqTechRetiredNewCap(tech, region, year)
if verbose2:
    print("eqTechRetiredNewCap ", end="")
sys.stdout.flush()
model.eqTechRetiredNewCap = Constraint(
    meqTechRetiredNewCap,
    rule=lambda model, t, r, y: sum(
        model.vTechRetiredNewCap[t, r, y, yp] * pPeriodLen.get((yp))
        for yp in mvTechRetiredNewCap_ix3_012.get((t, r, y), ())
    )
    <= model.vTechNewCap[t, r, y] * pPeriodLen.get((y)),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTechStockCap -- the legacy fleet as a recursive balance. `pTechStockSurv`
# thins whatever is ACTUALLY standing, so a declining schedule can never demand
# more capacity than exists and can never block early retirement -- the defect
# of the cumulative form this replaces.
if verbose2:
    print("eqTechStockCap ", end="")
sys.stdout.flush()
model.eqTechStockCap = Constraint(
    mTechSpan,
    rule=lambda model, t, r, y: model.vTechStockCap[t, r, y]
    == pTechStockSurv.get((t, r, y))
    * sum(
        model.vTechStockCap[t, r, yp]
        for yp in year
        if ((yp, y) in mMilestoneNext and (t, r, yp) in mTechSpan)
    )
    + (pTechStockNew.get((t, r, y)) + (pTechStock.get((t, r, y)) if y in mMilestoneFirst else 0))
    - (model.vTechRetiredStock[t, r, y] if (t, r, y) in mvTechRetiredStock else 0)
    * pPeriodLen.get((y)),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTechStockPhaseOut -- what the schedule actually removed.
if verbose2:
    print("eqTechStockPhaseOut ", end="")
sys.stdout.flush()
model.eqTechStockPhaseOut = Constraint(
    mvTechPhaseOut,
    rule=lambda model, t, r, y: model.vTechStockPhaseOut[t, r, y] * pPeriodLen.get((y))
    == (1 - pTechStockSurv.get((t, r, y)))
    * sum(
        model.vTechStockCap[t, r, yp]
        for yp in year
        if ((yp, y) in mMilestoneNext and (t, r, yp) in mTechSpan)
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTechRetUp(tech, region, year)$mTechRetUp(tech, region, year)
if verbose2:
    print("eqTechRetUp ", end="")
sys.stdout.flush()
model.eqTechRetUp = Constraint(
    mTechRetUp,
    rule=lambda model, t, r, y: (
        model.vTechRetiredStock[t, r, y] if (t, r, y) in mvTechRetiredStock else 0
    )
    + sum(
        model.vTechRetiredNewCap[t, r, yp, y]
        for yp in mvTechRetiredNewCap_ix2_013.get((t, r, y), ())
    )
    <= pTechRetUp.get((t, r, y)),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTechRetLo(tech, region, year)$mTechRetLo(tech, region, year)
if verbose2:
    print("eqTechRetLo ", end="")
sys.stdout.flush()
model.eqTechRetLo = Constraint(
    mTechRetLo,
    rule=lambda model, t, r, y: (
        model.vTechRetiredStock[t, r, y] if (t, r, y) in mvTechRetiredStock else 0
    )
    + sum(
        model.vTechRetiredNewCap[t, r, yp, y]
        for yp in mvTechRetiredNewCap_ix2_013.get((t, r, y), ())
    )
    >= pTechRetLo.get((t, r, y)),
)
model.eqTechRetFx = Constraint(
    mTechRetFx,
    rule=lambda model, t, r, y: (
        model.vTechRetiredStock[t, r, y] if (t, r, y) in mvTechRetiredStock else 0
    )
    + sum(
        model.vTechRetiredNewCap[t, r, yp, y]
        for yp in mvTechRetiredNewCap_ix2_013.get((t, r, y), ())
    )
    == pTechRetLo.get((t, r, y)),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqStorageOutRetiredNewCap(stg, region, year)$meqStorageRetiredNewCap
model.eqStorageOutRetiredNewCap = Constraint(
    meqStorageRetiredNewCap,
    rule=lambda model, st1, r, y: (
        sum(
            model.vStorageOutRetiredNewCap[st1, r, y, yp] * pPeriodLen.get((yp))
            for yp in mvStorageRetiredNewCap_ix3_012.get((st1, r, y), ())
        )
        <= model.vStorageOutNewCap[st1, r, y] * pPeriodLen.get((y))
        if (st1, r, y) in mStorageOutNew
        else pyo.Constraint.Skip
    ),
)
# eqStorageOutStockCap -- the legacy fleet as a recursive balance.
model.eqStorageOutStockCap = Constraint(
    mStorageOutCap,
    rule=lambda model, st1, r, y: model.vStorageOutStockCap[st1, r, y]
    == pStorageOutStockSurv.get((st1, r, y))
    * sum(
        model.vStorageOutStockCap[st1, r, yp]
        for yp in year
        if ((yp, y) in mMilestoneNext and (st1, r, yp) in mStorageOutCap)
    )
    + (pStorageOutStockNew.get((st1, r, y)) + (pStorageOutStock.get((st1, r, y)) if y in mMilestoneFirst else 0))
    - (model.vStorageOutRetiredStock[st1, r, y] if (st1, r, y) in mvStorageRetiredStock else 0)
    * pPeriodLen.get((y)),
)
# eqStorageOutRetUp(stg, region, year)$mStorageOutRetUp
model.eqStorageOutRetUp = Constraint(
    mStorageOutRetUp,
    rule=lambda model, st1, r, y: (
        model.vStorageOutRetiredStock[st1, r, y]
        if (st1, r, y) in mvStorageRetiredStock
        else 0
    )
    + sum(
        model.vStorageOutRetiredNewCap[st1, r, yp, y]
        for yp in mvStorageRetiredNewCap_ix2_013.get((st1, r, y), ())
    )
    <= pStorageOutRetUp.get((st1, r, y)),
)
# eqStorageOutRetLo(stg, region, year)$mStorageOutRetLo
model.eqStorageOutRetLo = Constraint(
    mStorageOutRetLo,
    rule=lambda model, st1, r, y: (
        model.vStorageOutRetiredStock[st1, r, y]
        if (st1, r, y) in mvStorageRetiredStock
        else 0
    )
    + sum(
        model.vStorageOutRetiredNewCap[st1, r, yp, y]
        for yp in mvStorageRetiredNewCap_ix2_013.get((st1, r, y), ())
    )
    >= pStorageOutRetLo.get((st1, r, y)),
)
model.eqStorageOutRetFx = Constraint(
    mStorageOutRetFx,
    rule=lambda model, st1, r, y: (
        model.vStorageOutRetiredStock[st1, r, y]
        if (st1, r, y) in mvStorageRetiredStock
        else 0
    )
    + sum(
        model.vStorageOutRetiredNewCap[st1, r, yp, y]
        for yp in mvStorageRetiredNewCap_ix2_013.get((st1, r, y), ())
    )
    == pStorageOutRetLo.get((st1, r, y)),
)
# eqStorageInpRetiredNewCap(stg, region, year)$meqStorageRetiredNewCap
model.eqStorageInpRetiredNewCap = Constraint(
    meqStorageRetiredNewCap,
    rule=lambda model, st1, r, y: (
        sum(
            model.vStorageInpRetiredNewCap[st1, r, y, yp] * pPeriodLen.get((yp))
            for yp in mvStorageRetiredNewCap_ix3_012.get((st1, r, y), ())
        )
        <= model.vStorageInpNewCap[st1, r, y] * pPeriodLen.get((y))
        if (st1, r, y) in mStorageInpNew
        else pyo.Constraint.Skip
    ),
)
# eqStorageInpStockCap -- the legacy fleet as a recursive balance.
model.eqStorageInpStockCap = Constraint(
    mStorageInpCap,
    rule=lambda model, st1, r, y: model.vStorageInpStockCap[st1, r, y]
    == pStorageInpStockSurv.get((st1, r, y))
    * sum(
        model.vStorageInpStockCap[st1, r, yp]
        for yp in year
        if ((yp, y) in mMilestoneNext and (st1, r, yp) in mStorageInpCap)
    )
    + (pStorageInpStockNew.get((st1, r, y)) + (pStorageInpStock.get((st1, r, y)) if y in mMilestoneFirst else 0))
    - (model.vStorageInpRetiredStock[st1, r, y] if (st1, r, y) in mvStorageRetiredStock else 0)
    * pPeriodLen.get((y)),
)
# eqStorageInpRetUp(stg, region, year)$mStorageInpRetUp
model.eqStorageInpRetUp = Constraint(
    mStorageInpRetUp,
    rule=lambda model, st1, r, y: (
        model.vStorageInpRetiredStock[st1, r, y]
        if (st1, r, y) in mvStorageRetiredStock
        else 0
    )
    + sum(
        model.vStorageInpRetiredNewCap[st1, r, yp, y]
        for yp in mvStorageRetiredNewCap_ix2_013.get((st1, r, y), ())
    )
    <= pStorageInpRetUp.get((st1, r, y)),
)
# eqStorageInpRetLo(stg, region, year)$mStorageInpRetLo
model.eqStorageInpRetLo = Constraint(
    mStorageInpRetLo,
    rule=lambda model, st1, r, y: (
        model.vStorageInpRetiredStock[st1, r, y]
        if (st1, r, y) in mvStorageRetiredStock
        else 0
    )
    + sum(
        model.vStorageInpRetiredNewCap[st1, r, yp, y]
        for yp in mvStorageRetiredNewCap_ix2_013.get((st1, r, y), ())
    )
    >= pStorageInpRetLo.get((st1, r, y)),
)
model.eqStorageInpRetFx = Constraint(
    mStorageInpRetFx,
    rule=lambda model, st1, r, y: (
        model.vStorageInpRetiredStock[st1, r, y]
        if (st1, r, y) in mvStorageRetiredStock
        else 0
    )
    + sum(
        model.vStorageInpRetiredNewCap[st1, r, yp, y]
        for yp in mvStorageRetiredNewCap_ix2_013.get((st1, r, y), ())
    )
    == pStorageInpRetLo.get((st1, r, y)),
)
# eqStorageStgRetiredNewCap(stg, region, year)$meqStorageRetiredNewCap
model.eqStorageStgRetiredNewCap = Constraint(
    meqStorageRetiredNewCap,
    rule=lambda model, st1, r, y: (
        sum(
            model.vStorageStgRetiredNewCap[st1, r, y, yp] * pPeriodLen.get((yp))
            for yp in mvStorageRetiredNewCap_ix3_012.get((st1, r, y), ())
        )
        <= model.vStorageStgNewCap[st1, r, y] * pPeriodLen.get((y))
        if (st1, r, y) in mStorageStgNew
        else pyo.Constraint.Skip
    ),
)
# eqStorageStgStockCap -- the legacy fleet as a recursive balance.
model.eqStorageStgStockCap = Constraint(
    mStorageStgCap,
    rule=lambda model, st1, r, y: model.vStorageStgStockCap[st1, r, y]
    == pStorageStgStockSurv.get((st1, r, y))
    * sum(
        model.vStorageStgStockCap[st1, r, yp]
        for yp in year
        if ((yp, y) in mMilestoneNext and (st1, r, yp) in mStorageStgCap)
    )
    + (pStorageStgStockNew.get((st1, r, y)) + (pStorageStgStock.get((st1, r, y)) if y in mMilestoneFirst else 0))
    - (model.vStorageStgRetiredStock[st1, r, y] if (st1, r, y) in mvStorageRetiredStock else 0)
    * pPeriodLen.get((y)),
)
# eqStorageStgRetUp(stg, region, year)$mStorageStgRetUp
model.eqStorageStgRetUp = Constraint(
    mStorageStgRetUp,
    rule=lambda model, st1, r, y: (
        model.vStorageStgRetiredStock[st1, r, y]
        if (st1, r, y) in mvStorageRetiredStock
        else 0
    )
    + sum(
        model.vStorageStgRetiredNewCap[st1, r, yp, y]
        for yp in mvStorageRetiredNewCap_ix2_013.get((st1, r, y), ())
    )
    <= pStorageStgRetUp.get((st1, r, y)),
)
# eqStorageStgRetLo(stg, region, year)$mStorageStgRetLo
model.eqStorageStgRetLo = Constraint(
    mStorageStgRetLo,
    rule=lambda model, st1, r, y: (
        model.vStorageStgRetiredStock[st1, r, y]
        if (st1, r, y) in mvStorageRetiredStock
        else 0
    )
    + sum(
        model.vStorageStgRetiredNewCap[st1, r, yp, y]
        for yp in mvStorageRetiredNewCap_ix2_013.get((st1, r, y), ())
    )
    >= pStorageStgRetLo.get((st1, r, y)),
)
model.eqStorageStgRetFx = Constraint(
    mStorageStgRetFx,
    rule=lambda model, st1, r, y: (
        model.vStorageStgRetiredStock[st1, r, y]
        if (st1, r, y) in mvStorageRetiredStock
        else 0
    )
    + sum(
        model.vStorageStgRetiredNewCap[st1, r, yp, y]
        for yp in mvStorageRetiredNewCap_ix2_013.get((st1, r, y), ())
    )
    == pStorageStgRetLo.get((st1, r, y)),
)
# eqStorageRetCost(stg, region, year)$mStorageRetCost
model.eqStorageRetCost = Constraint(
    mStorageRetCost,
    rule=lambda model, st1, r, y: model.vStorageRetCost[st1, r, y]
    == pStorageOutRetCost.get((st1, r, y))
    * (
        (
            model.vStorageOutRetiredStock[st1, r, y]
            if (st1, r, y) in mvStorageRetiredStock
            else 0
        )
        + sum(
            model.vStorageOutRetiredNewCap[st1, r, yp, y]
            for yp in mvStorageRetiredNewCap_ix2_013.get((st1, r, y), ())
        )
    )
    + pStorageInpRetCost.get((st1, r, y))
    * (
        (
            model.vStorageInpRetiredStock[st1, r, y]
            if (st1, r, y) in mvStorageRetiredStock
            else 0
        )
        + sum(
            model.vStorageInpRetiredNewCap[st1, r, yp, y]
            for yp in mvStorageRetiredNewCap_ix2_013.get((st1, r, y), ())
        )
    )
    + pStorageStgRetCost.get((st1, r, y))
    * (
        (
            model.vStorageStgRetiredStock[st1, r, y]
            if (st1, r, y) in mvStorageRetiredStock
            else 0
        )
        + sum(
            model.vStorageStgRetiredNewCap[st1, r, yp, y]
            for yp in mvStorageRetiredNewCap_ix2_013.get((st1, r, y), ())
        )
    ),
)
# eqTradeRetiredNewCap(trade, year)$meqTradeRetiredNewCap
model.eqTradeRetiredNewCap = Constraint(
    meqTradeRetiredNewCap,
    rule=lambda model, t1, y: (
        sum(
            model.vTradeRetiredNewCap[t1, y, yp] * pPeriodLen.get((yp))
            for yp in mvTradeRetiredNewCap_ix2_01.get((t1, y), ())
        )
        <= model.vTradeNewCap[t1, y] * pPeriodLen.get((y))
        if (t1, y) in mTradeNew
        else pyo.Constraint.Skip
    ),
)
# eqTradeStockCap -- the legacy fleet as a recursive balance.
model.eqTradeStockCap = Constraint(
    mTradeSpan,
    rule=lambda model, t1, y: model.vTradeStockCap[t1, y]
    == pTradeStockSurv.get((t1, y))
    * sum(
        model.vTradeStockCap[t1, yp]
        for yp in year
        if ((yp, y) in mMilestoneNext and (t1, yp) in mTradeSpan)
    )
    + (pTradeStockNew.get((t1, y)) + (pTradeStock.get((t1, y)) if y in mMilestoneFirst else 0))
    - (model.vTradeRetiredStock[t1, y] if (t1, y) in mvTradeRetiredStock else 0)
    * pPeriodLen.get((y)),
)
# eqTradePhaseOut -- end-of-life departure, read off the capacity balance.
model.eqTradePhaseOut = Constraint(
    mvTradePhaseOut,
    rule=lambda model, t1, y: model.vTradePhaseOut[t1, y] * pPeriodLen.get((y))
    == sum(
        model.vTradeCap[t1, yp]
        for yp in year
        if ((yp, y) in mMilestoneNext and (t1, yp) in mTradeSpan)
    )
    - model.vTradeCap[t1, y]
    + (model.vTradeNewCap[t1, y] if (t1, y) in mTradeNew else 0)
    * pPeriodLen.get((y))
    - (
        (model.vTradeRetiredStock[t1, y] if (t1, y) in mvTradeRetiredStock else 0)
        + sum(
            model.vTradeRetiredNewCap[t1, yp, y]
            for yp in mvTradeRetiredNewCap_ix1_02.get((t1, y), ())
        )
    )
    * pPeriodLen.get((y))
    + (pTradeStockNew.get((t1, y)) + (pTradeStock.get((t1, y)) if y in mMilestoneFirst else 0)),
)
# eqTradeStockPhaseOut -- what the schedule actually removed.
model.eqTradeStockPhaseOut = Constraint(
    mvTradePhaseOut,
    rule=lambda model, t1, y: model.vTradeStockPhaseOut[t1, y] * pPeriodLen.get((y))
    == (1 - pTradeStockSurv.get((t1, y)))
    * sum(
        model.vTradeStockCap[t1, yp]
        for yp in year
        if ((yp, y) in mMilestoneNext and (t1, yp) in mTradeSpan)
    ),
)
# eqTradeRetUp(trade, year)$mTradeRetUp
model.eqTradeRetUp = Constraint(
    mTradeRetUp,
    rule=lambda model, t1, y: (
        model.vTradeRetiredStock[t1, y] if (t1, y) in mvTradeRetiredStock else 0
    )
    + sum(
        model.vTradeRetiredNewCap[t1, yp, y]
        for yp in mvTradeRetiredNewCap_ix1_02.get((t1, y), ())
    )
    <= pTradeRetUp.get((t1, y)),
)
# eqTradeRetLo(trade, year)$mTradeRetLo
model.eqTradeRetLo = Constraint(
    mTradeRetLo,
    rule=lambda model, t1, y: (
        model.vTradeRetiredStock[t1, y] if (t1, y) in mvTradeRetiredStock else 0
    )
    + sum(
        model.vTradeRetiredNewCap[t1, yp, y]
        for yp in mvTradeRetiredNewCap_ix1_02.get((t1, y), ())
    )
    >= pTradeRetLo.get((t1, y)),
)
model.eqTradeRetFx = Constraint(
    mTradeRetFx,
    rule=lambda model, t1, y: (
        model.vTradeRetiredStock[t1, y] if (t1, y) in mvTradeRetiredStock else 0
    )
    + sum(
        model.vTradeRetiredNewCap[t1, yp, y]
        for yp in mvTradeRetiredNewCap_ix1_02.get((t1, y), ())
    )
    == pTradeRetLo.get((t1, y)),
)
# eqTradeRetCost(trade, region, year)$mTradeRetCost
model.eqTradeRetCost = Constraint(
    mTradeRetCost,
    rule=lambda model, t1, r, y: model.vTradeRetCost[t1, r, y]
    == pTradeRetCost.get((t1, r, y))
    * (
        (model.vTradeRetiredStock[t1, y] if (t1, y) in mvTradeRetiredStock else 0)
        + sum(
            model.vTradeRetiredNewCap[t1, yp, y]
            for yp in mvTradeRetiredNewCap_ix1_02.get((t1, y), ())
        )
    ),
)
# eqTechPhaseOut -- end-of-life departure, read off the capacity balance.
# `pTechStockNew` covers exogenous stock APPEARING mid-horizon: an inflow, not
# a phase-out. Without it the residual goes negative and the model is infeasible.
model.eqTechPhaseOut = Constraint(
    mvTechPhaseOut,
    rule=lambda model, t, r, y: model.vTechPhaseOut[t, r, y] * pPeriodLen.get((y))
    == sum(
        model.vTechCap[t, r, yp]
        for yp in year
        if ((yp, y) in mMilestoneNext and (t, r, yp) in mTechSpan)
    )
    - model.vTechCap[t, r, y]
    + (model.vTechNewCap[t, r, y] if (t, r, y) in mTechNew else 0)
    * pPeriodLen.get((y))
    - (
        (model.vTechRetiredStock[t, r, y] if (t, r, y) in mvTechRetiredStock else 0)
        + sum(
            model.vTechRetiredNewCap[t, r, yp, y]
            for yp in mvTechRetiredNewCap_ix2_013.get((t, r, y), ())
        )
    )
    * pPeriodLen.get((y))
    + (pTechStockNew.get((t, r, y)) + (pTechStock.get((t, r, y)) if y in mMilestoneFirst else 0)),
)
# eqStoragePhaseOut -- end-of-life departure, read off the capacity balance.
# `max(0, dStock)` covers exogenous stock APPEARING mid-horizon: an inflow, not
# a phase-out. Without it the residual goes negative and the model is infeasible.
model.eqStoragePhaseOut = Constraint(
    mvStoragePhaseOut,
    rule=lambda model, st1, r, y: model.vStoragePhaseOut[st1, r, y] * pPeriodLen.get((y))
    == sum(
        model.vStorageStgCap[st1, r, yp]
        for yp in year
        if ((yp, y) in mMilestoneNext and (st1, r, yp) in mStorageSpan)
    )
    - model.vStorageStgCap[st1, r, y]
    + (model.vStorageStgNewCap[st1, r, y] if (st1, r, y) in mStorageStgNew else 0)
    * pPeriodLen.get((y))
    - (
        (model.vStorageStgRetiredStock[st1, r, y] if (st1, r, y) in mvStorageRetiredStock else 0)
        + sum(
            model.vStorageStgRetiredNewCap[st1, r, yp, y]
            for yp in mvStorageRetiredNewCap_ix2_013.get((st1, r, y), ())
        )
    )
    * pPeriodLen.get((y))
    + (pStorageStgStockNew.get((st1, r, y)) + (pStorageStgStock.get((st1, r, y)) if y in mMilestoneFirst else 0)),
)
# eqStorageStockPhaseOut -- what the schedule actually removed.
model.eqStorageStockPhaseOut = Constraint(
    mvStoragePhaseOut,
    rule=lambda model, st1, r, y: model.vStorageStockPhaseOut[st1, r, y]
    * pPeriodLen.get((y))
    == (1 - pStorageStgStockSurv.get((st1, r, y)))
    * sum(
        model.vStorageStgStockCap[st1, r, yp]
        for yp in year
        if ((yp, y) in mMilestoneNext and (st1, r, yp) in mStorageSpan)
    ),
)
# eqTechRetCost(tech, region, year)$mTechRetCost(tech, region, year)
if verbose2:
    print("eqTechRetCost ", end="")
sys.stdout.flush()
model.eqTechRetCost = Constraint(
    mTechRetCost,
    rule=lambda model, t, r, y: model.vTechRetCost[t, r, y]
    == pTechRetCost.get((t, r, y))
    * (model.vTechRetiredStock[t, r, y] if (t, r, y) in mvTechRetiredStock else 0)
    + sum(
        pTechRetCost.get((t, r, y))
        * (
            model.vTechRetiredNewCap[t, r, yp, y]
            if (t, r, yp, y) in mvTechRetiredNewCap
            else 0
        )
        for yp in mvTechRetiredNewCap_ix2_013.get((t, r, y), ())
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTechEac(tech, region, year)$mTechSpan(tech, region, year)
if verbose2:
    print("eqTechEac ", end="")
sys.stdout.flush()
# [eac-fix] vintaged new-capacity form (pTechEac applies to NEW capacity only);
# reverted from the simplified pTechEac*vTechCap (which charged annuity on stock too).
# vTechNewCap is an annual build rate; pPeriodLen[yp] converts it to the
# vintage's standing capacity (the same accumulation as eqTechCap).
model.eqTechEac = Constraint(
    mTechEac,
    rule=lambda model, t, r, y: model.vTechEac[t, r, y]
    == sum(
        pTechEac.get((t, r, yp))
        * (
            pPeriodLen.get((yp)) * model.vTechNewCap[t, r, yp]
            - sum(
                model.vTechRetiredNewCap[t, r, yp, ye] * pPeriodLen.get((ye))
                for ye in year
                if (
                    (t, r, yp, ye) in mvTechRetiredNewCap
                    and ordYear.get((y)) >= ordYear.get((ye))
                )
            )
        )
        for yp in year
        # the annuity is charged over the cost-recovery period: the payback
        # where one is set, otherwise the operational life (mTechEacCohort)
        if (t, r, yp, y) in mTechEacCohort
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTechInv(tech, region, year)$mTechInv(tech, region, year)
if verbose2:
    print("eqTechInv ", end="")
sys.stdout.flush()
model.eqTechInv = Constraint(
    mTechInv,
    rule=lambda model, t, r, y: model.vTechInv[t, r, y]
    == pTechInvcost.get((t, r, y)) * model.vTechNewCap[t, r, y],
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTechFixom(tech, region, year)$mTechFixom(tech, region, year)
if verbose2:
    print("eqTechFixom ", end="")
sys.stdout.flush()
model.eqTechFixom = Constraint(
    mTechFixom,
    rule=lambda model, t, r, y: model.vTechFixom[t, r, y]
    == pTechFixom.get((t, r, y)) * model.vTechCap[t, r, y],
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTechVarom(tech, region, year)$mTechVarom(tech, region, year)
if verbose2:
    print("eqTechVarom ", end="")
sys.stdout.flush()
model.eqTechVarom = Constraint(
    mTechVarom,
    rule=lambda model, t, r, y: model.vTechVarom[t, r, y]
    == sum(
        pTechVarom.get((t, r, y, s))
        * pTimesliceWeight.get((y, s))
        * sum(pWyearWeight.get((wy, y)) * model.vTechAct[t, r, y, s, wy] for wy in wyear if (wy, y) in mWyearYear)
        + sum(
            pTechCvarom.get((t, c, r, y, s))
            * pTimesliceWeight.get((y, s))
            * (sum(pWyearWeight.get((wy, y)) * model.vTechInp[t, c, r, y, s, wy] for wy in wyear if (wy, y) in mWyearYear) if (t, c, r, y, s) in mvTechInp else 0)
            + sum(
                pTechCvarom.get((t, c, r, y, s))
                * pTimesliceWeight.get((y, s))
                * sum(pWyearWeight.get((wy, y)) * model.vTechInp[t, c, rp, y, s, wy] for wy in wyear if (wy, y) in mWyearYear)
                for rp in mTechProcAggRegion_ix.get((t, c, r), ())
            )
            + sum(
                pTechCvarom.get((t, c, r, y, s))
                * pTimesliceWeight.get((y, sp))
                * sum(pWyearWeight.get((wy, y)) * model.vTechInp[t, c, r, y, sp, wy] for wy in wyear if (wy, y) in mWyearYear)
                for sp in mTechProcAggTimeslice_ix.get((t, c, s), ())
            )
            for c in mTechInpComm_ix1_0.get(t, ())
        )
        + sum(
            pTechCvarom.get((t, c, r, y, s))
            * pTimesliceWeight.get((y, s))
            * sum(pWyearWeight.get((wy, y)) * model.vTechOut[t, c, r, y, s, wy] for wy in wyear if (wy, y) in mWyearYear)
            for c in mTechOutComm_ix.get(t, ())
        )
        for s in mTechTimeslice_ix.get(t, ())
    )
    # aux flows sit at their commodity's slices, not the technology's
    + sum(
        pTechAvarom.get((t, c, r, y, s))
        * pTimesliceWeight.get((y, s))
        * sum(pWyearWeight.get((wy, y)) * model.vTechAOut[t, c, r, y, s, wy] for wy in wyear if (wy, y) in mWyearYear)
        for (c, s) in mvTechAOut_ix3.get((t, r, y), ())
    )
    + sum(
        pTechAvarom.get((t, c, r, y, s))
        * pTimesliceWeight.get((y, s))
        * sum(pWyearWeight.get((wy, y)) * model.vTechAInp[t, c, r, y, s, wy] for wy in wyear if (wy, y) in mWyearYear)
        for (c, s) in mvTechAInp_ix3.get((t, r, y), ())
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqSupAvaUp(sup, comm, region, year, timeslice)$mSupAvaUp(sup, comm, region, year, timeslice)
if verbose2:
    print("eqSupAvaUp ", end="")
sys.stdout.flush()
model.eqSupAvaUp = Constraint(
    [(*k, wy) for k in mSupAvaUp for wy in wyear if (wy, k[3]) in mWyearYear],
    rule=lambda model, s1, c, r, y, s, wy: model.vSupOut[s1, c, r, y, s, wy]
    <= pSupAvaUp.get((s1, c, r, y, s))
    * prod(
        pSupWeatherUp.get((wth1, s1)) * sum(sum(pWeather.get((wth1, wy, rw, y, sw)) for sw in mTimesliceAncestorE_ix.get(s, ())) for rw in mWeatherRegionAt_ix.get((wth1, r), ()))
        for wth1 in mSupWeatherUp_ix.get(s1, ())
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqSupAvaLo(sup, comm, region, year, timeslice)$meqSupAvaLo(sup, comm, region, year, timeslice)
if verbose2:
    print("eqSupAvaLo ", end="")
sys.stdout.flush()
model.eqSupAvaLo = Constraint(
    [(*k, wy) for k in meqSupAvaLo for wy in wyear if (wy, k[3]) in mWyearYear],
    rule=lambda model, s1, c, r, y, s, wy: model.vSupOut[s1, c, r, y, s, wy]
    >= pSupAvaLo.get((s1, c, r, y, s))
    * prod(
        pSupWeatherLo.get((wth1, s1)) * sum(sum(pWeather.get((wth1, wy, rw, y, sw)) for sw in mTimesliceAncestorE_ix.get(s, ())) for rw in mWeatherRegionAt_ix.get((wth1, r), ()))
        for wth1 in mSupWeatherLo_ix.get(s1, ())
    ),
)
model.eqSupAvaFx = Constraint(
    [(*k, wy) for k in meqSupAvaFx for wy in wyear if (wy, k[3]) in mWyearYear],
    rule=lambda model, s1, c, r, y, s, wy: model.vSupOut[s1, c, r, y, s, wy]
    == pSupAvaLo.get((s1, c, r, y, s))
    * prod(
        pSupWeatherLo.get((wth1, s1)) * sum(sum(pWeather.get((wth1, wy, rw, y, sw)) for sw in mTimesliceAncestorE_ix.get(s, ())) for rw in mWeatherRegionAt_ix.get((wth1, r), ()))
        for wth1 in mSupWeatherLo_ix.get(s1, ())
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqSupReserve(sup, comm, region)$mvSupReserve(sup, comm, region)
if verbose2:
    print("eqSupReserve ", end="")
sys.stdout.flush()
model.eqSupReserve = Constraint(
    mvSupReserve,
    rule=lambda model, s1, c, r: model.vSupReserve[s1, c, r]
    == sum(
        pPeriodLen.get((y)) * pTimesliceWeight.get((y, s)) * sum(pWyearWeight.get((wy, y)) * model.vSupOut[s1, c, r, y, s, wy] for wy in wyear if (wy, y) in mWyearYear)
        for y in year
        for s in mSupAva_ix.get((s1, c, r, y), ())
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqSupReserveUp(sup, comm, region)$mSupReserveUp(sup, comm, region)
if verbose2:
    print("eqSupReserveUp ", end="")
sys.stdout.flush()
model.eqSupReserveUp = Constraint(
    mSupReserveUp,
    rule=lambda model, s1, c, r: model.vSupReserve[s1, c, r]
    <= pSupReserveUp.get((s1, c, r)),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqSupReserveLo(sup, comm, region)$meqSupReserveLo(sup, comm, region)
if verbose2:
    print("eqSupReserveLo ", end="")
sys.stdout.flush()
model.eqSupReserveLo = Constraint(
    meqSupReserveLo,
    rule=lambda model, s1, c, r: model.vSupReserve[s1, c, r]
    >= pSupReserveLo.get((s1, c, r)),
)
model.eqSupReserveFx = Constraint(
    meqSupReserveFx,
    rule=lambda model, s1, c, r: model.vSupReserve[s1, c, r]
    == pSupReserveLo.get((s1, c, r)),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqSupCost(sup, region, year)$mvSupCost(sup, region, year)
if verbose2:
    print("eqSupCost ", end="")
sys.stdout.flush()
model.eqSupCost = Constraint(
    mvSupCost,
    rule=lambda model, s1, r, y: model.vSupCost[s1, r, y]
    == sum(
        pSupCost.get((s1, c, r, y, s))
        * pTimesliceWeight.get((y, s))
        * sum(pWyearWeight.get((wy, y)) * model.vSupOut[s1, c, r, y, s, wy] for wy in wyear if (wy, y) in mWyearYear)
        for c in comm
        for s in mSupAva_ix.get((s1, c, r, y), ())
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqDemInp(comm, region, year, timeslice)$mvDemInp(comm, region, year, timeslice)
if verbose2:
    print("eqDemInp ", end="")
sys.stdout.flush()
model.eqDemInp = Constraint(
    [(*k, wy) for k in mvDemInp for wy in wyear if (wy, k[2]) in mWyearYear],
    rule=lambda model, c, r, y, s, wy: model.vDemInp[c, r, y, s, wy]
    == sum(
        pDemand.get((d, c, r, y, s))
        * pDemScale.get((d, r, y))
        * prod(
            pDemWeather.get((wth1, d)) * sum(sum(pWeather.get((wth1, wy, rw, y, sw)) for sw in mTimesliceAncestorE_ix.get(s, ())) for rw in mWeatherRegionAt_ix.get((wth1, r), ()))
            for wth1 in mDemWeather_ix.get(d, ())
        )
        for d in dem
        if (d, c) in mDemComm
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqAggOutTot(comm, region, year, timeslice)$mAggOut(comm, region, year, timeslice)
if verbose2:
    print("eqAggOutTot ", end="")
sys.stdout.flush()
model.eqAggOutTot = Constraint(
    [(*k, wy) for k in mAggOut for wy in wyear if (wy, k[2]) in mWyearYear],
    rule=lambda model, c, r, y, s, wy: model.vAggOutTot[c, r, y, s, wy]
    == sum(
        pAggregateFactor.get((c, cp))
        * sum(
            pTimesliceAgg.get((y, s, sp))
            * (model.vOutTot[cp, r, y, sp, wy] if (cp, r, y, sp) in mvOutTot else 0)
            for sp in timeslice
            if (
                (c, r, y, sp) in mvOutTot
                and (s, sp) in mTimesliceParentChildE
                and (cp, sp) in mCommTimeslice
            )
        )
        for cp in mAggregateFactor_ix.get(c, ())
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqEmsFuelTot(comm, region, year, timeslice)$mEmsFuelTot(comm, region, year, timeslice)
if verbose2:
    print("eqEmsFuelTot ", end="")
sys.stdout.flush()
model.eqEmsFuelTot = Constraint(
    [(*k, wy) for k in mEmsFuelTot for wy in wyear if (wy, k[2]) in mWyearYear],
    rule=lambda model, c, r, y, s, wy: model.vEmsFuelTot[c, r, y, s, wy]
    == sum(
        pEmissionFactor.get((c, cp))
        * sum(
            pTechEmisComm.get((t, cp))
            * sum(
                pTimesliceAgg.get((y, s, sp))
                * (
                    model.vTechInp[t, cp, r, y, sp, wy]
                    if (t, c, cp, r, y, sp) in mTechEmsFuel
                    else 0
                )
                for sp in mCommTimesliceOrParent_ix.get((c, s), ())
            )
            for t in mTechInpComm_ix0_1.get(cp, ())
        )
        for cp in comm
        if (pEmissionFactor.get((c, cp)) > 0)
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqStorageAInp(stg, comm, region, year, timeslice)$mvStorageAInp(stg, comm, region, year, timeslice)
# aux flow at the AUX COMMODITY's slice s: part capacities are per year x share,
# level/charge/discharge summed over the storage's own slices sp; each flow
# follows its OWN role's commodity set
if verbose2:
    print("eqStorageAInp ", end="")
sys.stdout.flush()
model.eqStorageAInp = Constraint(
    [(*k, wy) for k in meqStorageAInp for wy in wyear if (wy, k[3]) in mWyearYear],
    # a process coarser than this aux commodity holds the flow in the finer
    # cells beneath its own; the sum is empty at the commodity's own level
    rule=lambda model, st1, c, r, y, s, wy: (model.vStorageAInp[st1, c, r, y, s, wy] if (st1, c, r, y, s) in mvStorageAInp else 0)
    + sum(model.vStorageAInp[st1, c, rp, y, s, wy]
          for rp in mStorageProcAggRegion_ix.get((st1, c, r), ())
          if (st1, c, rp, y, s) in mvStorageAInp)
    == pTimesliceShare.get((s)) * (
        ((pStorageOutCap2AInp.get((st1, c, r, y, s)) * model.vStorageOutCap[st1, r, y]) if (st1, c, r, y, s) in mStorageOutCap2AInp else 0)
        + ((pStorageOutNCap2AInp.get((st1, c, r, y, s)) * model.vStorageOutNewCap[st1, r, y]) if (st1, c, r, y, s) in mStorageOutNCap2AInp else 0)
        + ((pStorageInpCap2AInp.get((st1, c, r, y, s)) * model.vStorageInpCap[st1, r, y]) if (st1, c, r, y, s) in mStorageInpCap2AInp else 0)
        + ((pStorageInpNCap2AInp.get((st1, c, r, y, s)) * model.vStorageInpNewCap[st1, r, y]) if (st1, c, r, y, s) in mStorageInpNCap2AInp else 0)
        + ((pStorageStgCap2AInp.get((st1, c, r, y, s)) * model.vStorageStgCap[st1, r, y]) if (st1, c, r, y, s) in mStorageStgCap2AInp else 0)
        + ((pStorageStgNCap2AInp.get((st1, c, r, y, s)) * model.vStorageStgNewCap[st1, r, y]) if (st1, c, r, y, s) in mStorageStgNCap2AInp else 0)
        + ((pStoragePho2AInp.get((st1, c, r, y, s)) * (model.vStoragePhaseOut[st1, r, y] if (st1, r, y) in mvStoragePhaseOut else 0)) if (st1, c, r, y, s) in mStoragePho2AInp else 0)
        + ((pStorageRet2AInp.get((st1, c, r, y, s)) * ((model.vStorageOutRetiredStock[st1, r, y] if (st1, r, y) in mvStorageRetiredStock else 0) + sum(model.vStorageOutRetiredNewCap[st1, r, yp, y] for yp in year if (st1, r, yp, y) in mvStorageRetiredNewCap))) if (st1, c, r, y, s) in mStorageRet2AInp else 0)
    )
    + sum(
        pTimesliceAgg.get((y, s, sp)) * (
            sum(((pStorageStg2AInp.get((st1, c, r, y, sp)) * model.vStorageLevel[st1, cp, r, y, sp, wy]) if (st1, c, r, y, sp) in mStorageStg2AInp else 0) for cp in mStorageStgComm_ix.get(st1, ()))
            + sum(((pStorageCinp2AInp.get((st1, c, r, y, sp)) * model.vStorageInp[st1, cp, r, y, sp, wy]) if (st1, c, r, y, sp) in mStorageCinp2AInp else 0) for cp in mStorageInpComm_ix.get(st1, ()))
            + sum(((pStorageCout2AInp.get((st1, c, r, y, sp)) * model.vStorageOut[st1, cp, r, y, sp, wy]) if (st1, c, r, y, sp) in mStorageCout2AInp else 0) for cp in mStorageOutComm_ix.get(st1, ()))
        )
        for sp in mCommTimesliceOrParent_ix.get((c, s), ())
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqStorageAOut(stg, comm, region, year, timeslice)$mvStorageAOut(stg, comm, region, year, timeslice)
# aux flow at the AUX COMMODITY's slice s: part capacities are per year x share,
# level/charge/discharge summed over the storage's own slices sp; each flow
# follows its OWN role's commodity set
if verbose2:
    print("eqStorageAOut ", end="")
sys.stdout.flush()
model.eqStorageAOut = Constraint(
    [(*k, wy) for k in meqStorageAOut for wy in wyear if (wy, k[3]) in mWyearYear],
    # a process coarser than this aux commodity holds the flow in the finer
    # cells beneath its own; the sum is empty at the commodity's own level
    rule=lambda model, st1, c, r, y, s, wy: (model.vStorageAOut[st1, c, r, y, s, wy] if (st1, c, r, y, s) in mvStorageAOut else 0)
    + sum(model.vStorageAOut[st1, c, rp, y, s, wy]
          for rp in mStorageProcAggRegion_ix.get((st1, c, r), ())
          if (st1, c, rp, y, s) in mvStorageAOut)
    == pTimesliceShare.get((s)) * (
        ((pStorageOutCap2AOut.get((st1, c, r, y, s)) * model.vStorageOutCap[st1, r, y]) if (st1, c, r, y, s) in mStorageOutCap2AOut else 0)
        + ((pStorageOutNCap2AOut.get((st1, c, r, y, s)) * model.vStorageOutNewCap[st1, r, y]) if (st1, c, r, y, s) in mStorageOutNCap2AOut else 0)
        + ((pStorageInpCap2AOut.get((st1, c, r, y, s)) * model.vStorageInpCap[st1, r, y]) if (st1, c, r, y, s) in mStorageInpCap2AOut else 0)
        + ((pStorageInpNCap2AOut.get((st1, c, r, y, s)) * model.vStorageInpNewCap[st1, r, y]) if (st1, c, r, y, s) in mStorageInpNCap2AOut else 0)
        + ((pStorageStgCap2AOut.get((st1, c, r, y, s)) * model.vStorageStgCap[st1, r, y]) if (st1, c, r, y, s) in mStorageStgCap2AOut else 0)
        + ((pStorageStgNCap2AOut.get((st1, c, r, y, s)) * model.vStorageStgNewCap[st1, r, y]) if (st1, c, r, y, s) in mStorageStgNCap2AOut else 0)
        + ((pStoragePho2AOut.get((st1, c, r, y, s)) * (model.vStoragePhaseOut[st1, r, y] if (st1, r, y) in mvStoragePhaseOut else 0)) if (st1, c, r, y, s) in mStoragePho2AOut else 0)
        + ((pStorageRet2AOut.get((st1, c, r, y, s)) * ((model.vStorageOutRetiredStock[st1, r, y] if (st1, r, y) in mvStorageRetiredStock else 0) + sum(model.vStorageOutRetiredNewCap[st1, r, yp, y] for yp in year if (st1, r, yp, y) in mvStorageRetiredNewCap))) if (st1, c, r, y, s) in mStorageRet2AOut else 0)
    )
    + sum(
        pTimesliceAgg.get((y, s, sp)) * (
            sum(((pStorageStg2AOut.get((st1, c, r, y, sp)) * model.vStorageLevel[st1, cp, r, y, sp, wy]) if (st1, c, r, y, sp) in mStorageStg2AOut else 0) for cp in mStorageStgComm_ix.get(st1, ()))
            + sum(((pStorageCinp2AOut.get((st1, c, r, y, sp)) * model.vStorageInp[st1, cp, r, y, sp, wy]) if (st1, c, r, y, sp) in mStorageCinp2AOut else 0) for cp in mStorageInpComm_ix.get(st1, ()))
            + sum(((pStorageCout2AOut.get((st1, c, r, y, sp)) * model.vStorageOut[st1, cp, r, y, sp, wy]) if (st1, c, r, y, sp) in mStorageCout2AOut else 0) for cp in mStorageOutComm_ix.get(st1, ()))
        )
        for sp in mCommTimesliceOrParent_ix.get((c, s), ())
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqStorageLevel(stg, comm, region, year, timeslicep, timeslice)$meqStorageLevel(stg, comm, region, year, timeslicep, timeslice)
if verbose2:
    print("eqStorageLevel ", end="")
sys.stdout.flush()
model.eqStorageLevel = Constraint(
    [(*k, wy) for k in meqStorageLevel for wy in wyear if (wy, k[3]) in mWyearYear],
    rule=lambda model, st1, c, r, y, sp, s, wy: model.vStorageLevel[st1, c, r, y, s, wy]
    == pStorageStartLevel.get((st1, c, r, y, s))
    + (
        (pStorageNCap2Stg.get((st1, c, r, y, s)) * model.vStorageStgNewCap[st1, r, y])
        if (st1, r, y) in mStorageStgNew
        else 0
    )
    # [multi-commodity] the level is kept in `c`, but what fills and empties it need
    # not be the same thing (ELC in, H2 held, ELC out), so each side sums over its
    # OWN role's commodities. With one commodity all three sets coincide, each sum
    # has a single term and this is the previous equation exactly.
    + sum(
        (pStorageInpEff.get((st1, ci, r, y, sp)) * _weather_prod(mStorageWeatherInpEff_ix, st1, pStorageWeatherInpEff, wy, r, y, sp)) * model.vStorageInp[st1, ci, r, y, sp, wy]
        for ci in mvStorageInp_ix.get((st1, r, y, sp), ())
    )
    # a storage COARSER than its charging commodity draws it at the regions
    # beneath its own; the efficiency is read at the FINE region
    + sum(
        sum(
            (pStorageInpEff.get((st1, ci, r, y, sp)) * _weather_prod(mStorageWeatherInpEff_ix, st1, pStorageWeatherInpEff, wy, r, y, sp))
            * model.vStorageInp[st1, ci, rp, y, sp, wy]
            for rp in mStorageProcAggRegion_ix.get((st1, ci, r), ())
        )
        for ci in mStorageInpComm_ix.get(st1, ())
    )
    + (((pStorageStgEff.get((st1, c, r, y, s)) * _weather_prod(mStorageWeatherStgEff_ix, st1, pStorageWeatherStgEff, wy, r, y, s))) ** (pTimesliceShare.get((s))))
    * model.vStorageLevel[st1, c, r, y, sp, wy]
    - sum(
        (model.vStorageOut[st1, co, r, y, sp, wy])
        / ((pStorageOutEff.get((st1, co, r, y, sp)) * _weather_prod(mStorageWeatherOutEff_ix, st1, pStorageWeatherOutEff, wy, r, y, sp)))
        for co in mvStorageOut_ix.get((st1, r, y, sp), ())
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqStorageAfLo(stg, comm, region, year, timeslice)$meqStorageAfLo(stg, comm, region, year, timeslice)
if verbose2:
    print("eqStorageAfLo ", end="")
sys.stdout.flush()
model.eqStorageAfLo = Constraint(
    [(*k, wy) for k in meqStorageAfLo for wy in wyear if (wy, k[3]) in mWyearYear],
    rule=lambda model, st1, c, r, y, s, wy: model.vStorageLevel[st1, c, r, y, s, wy]
    >= pStorageAfLo.get((st1, r, y, s))
    * model.vStorageStgCap[st1, r, y]
    * prod(
        pStorageWeatherAfLo.get((wth1, st1)) * sum(sum(pWeather.get((wth1, wy, rw, y, sw)) for sw in mTimesliceAncestorE_ix.get(s, ())) for rw in mWeatherRegionAt_ix.get((wth1, r), ()))
        for wth1 in mStorageWeatherAfLo_ix.get(st1, ())
    ),
)
model.eqStorageAfFx = Constraint(
    [(*k, wy) for k in meqStorageAfFx for wy in wyear if (wy, k[3]) in mWyearYear],
    rule=lambda model, st1, c, r, y, s, wy: model.vStorageLevel[st1, c, r, y, s, wy]
    == pStorageAfLo.get((st1, r, y, s))
    * model.vStorageStgCap[st1, r, y]
    * prod(
        pStorageWeatherAfLo.get((wth1, st1)) * sum(sum(pWeather.get((wth1, wy, rw, y, sw)) for sw in mTimesliceAncestorE_ix.get(s, ())) for rw in mWeatherRegionAt_ix.get((wth1, r), ()))
        for wth1 in mStorageWeatherAfLo_ix.get(st1, ())
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqStorageAfUp(stg, comm, region, year, timeslice)$meqStorageAfUp(stg, comm, region, year, timeslice)
if verbose2:
    print("eqStorageAfUp ", end="")
sys.stdout.flush()
model.eqStorageAfUp = Constraint(
    [(*k, wy) for k in meqStorageAfUp for wy in wyear if (wy, k[3]) in mWyearYear],
    rule=lambda model, st1, c, r, y, s, wy: model.vStorageLevel[st1, c, r, y, s, wy]
    <= pStorageAfUp.get((st1, r, y, s))
    * model.vStorageStgCap[st1, r, y]
    * prod(
        pStorageWeatherAfUp.get((wth1, st1)) * sum(sum(pWeather.get((wth1, wy, rw, y, sw)) for sw in mTimesliceAncestorE_ix.get(s, ())) for rw in mWeatherRegionAt_ix.get((wth1, r), ()))
        for wth1 in mStorageWeatherAfUp_ix.get(st1, ())
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqStorageTarget(stg, tier, comm, region, year, timeslice)$meqStorageTarget(stg, tier, comm, region, year, timeslice)
# Soft floor, one row per tier; each tier's shortfall is priced in
# eqStorageShortCost, so the prices stack. Same capacity term as eqStorageAfLo,
# no weather factor.
if verbose2:
    print("eqStorageTarget ", end="")
sys.stdout.flush()
model.eqStorageTarget = Constraint(
    [(*k, wy) for k in meqStorageTarget for wy in wyear if (wy, k[4]) in mWyearYear],
    rule=lambda model, st1, tr, c, r, y, s, wy: model.vStorageLevel[st1, c, r, y, s, wy]
    + model.vStorageShort[st1, tr, c, r, y, s, wy]
    >= pStorageTarget.get((st1, tr, r, y, s))
    * model.vStorageStgCap[st1, r, y],
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqStorageOutLevel(stg, comm, region, year, timeslice)$mvStorageLevel(stg, comm, region, year, timeslice)
if verbose2:
    print("eqStorageOutLevel ", end="")
sys.stdout.flush()
model.eqStorageOutLevel = Constraint(
    [(*k, wy) for k in mvStorageLevel for wy in wyear if (wy, k[3]) in mWyearYear],
    rule=lambda model, st1, c, r, y, s, wy: sum(
        (model.vStorageOut[st1, co, r, y, s, wy])
        / ((pStorageOutEff.get((st1, co, r, y, s)) * _weather_prod(mStorageWeatherOutEff_ix, st1, pStorageWeatherOutEff, wy, r, y, s)))
        for co in mvStorageOut_ix.get((st1, r, y, s), ())
    )
    <= model.vStorageLevel[st1, c, r, y, s, wy],
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqStorageInpUp(stg, comm, region, year, timeslice)$meqStorageInpUp(stg, comm, region, year, timeslice)
if verbose2:
    print("eqStorageInpUp ", end="")
sys.stdout.flush()
model.eqStorageInpUp = Constraint(
    [(*k, wy) for k in meqStorageInpUp for wy in wyear if (wy, k[3]) in mWyearYear],
    rule=lambda model, st1, c, r, y, s, wy: model.vStorageInp[st1, c, r, y, s, wy]
    <= (
        # [2c] the charging side is its own variable where it carries data;
        # elsewhere inp2out is inlined onto the output capacity.
        model.vStorageInpCap[st1, r, y]
        if (st1, r, y) in mStorageInpCap
        else pStorageInp2outUp.get((st1, r, y)) * model.vStorageOutCap[st1, r, y]
    )
    # [rate] capacity is per HOUR, not per timeslice
    * pStorageInpCap2act.get((st1))
    * pTimesliceShare.get((s))
    * pStorageInpAfUp.get((st1, c, r, y, s))
    * prod(
        pStorageWeatherInpAfUp.get((wth1, st1)) * sum(sum(pWeather.get((wth1, wy, rw, y, sw)) for sw in mTimesliceAncestorE_ix.get(s, ())) for rw in mWeatherRegionAt_ix.get((wth1, r), ()))
        for wth1 in mStorageWeatherInpAfUp_ix.get(st1, ())
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqStorageInpLo(stg, comm, region, year, timeslice)$meqStorageInpLo(stg, comm, region, year, timeslice)
if verbose2:
    print("eqStorageInpLo ", end="")
sys.stdout.flush()
model.eqStorageInpLo = Constraint(
    [(*k, wy) for k in meqStorageInpLo for wy in wyear if (wy, k[3]) in mWyearYear],
    rule=lambda model, st1, c, r, y, s, wy: model.vStorageInp[st1, c, r, y, s, wy]
    >= (
        # [2c] the charging side is its own variable where it carries data;
        # elsewhere inp2out is inlined onto the output capacity.
        model.vStorageInpCap[st1, r, y]
        if (st1, r, y) in mStorageInpCap
        else pStorageInp2outLo.get((st1, r, y)) * model.vStorageOutCap[st1, r, y]
    )
    # [rate] capacity is per HOUR, not per timeslice
    * pStorageInpCap2act.get((st1))
    * pTimesliceShare.get((s))
    * pStorageInpAfLo.get((st1, c, r, y, s))
    * prod(
        pStorageWeatherInpAfLo.get((wth1, st1)) * sum(sum(pWeather.get((wth1, wy, rw, y, sw)) for sw in mTimesliceAncestorE_ix.get(s, ())) for rw in mWeatherRegionAt_ix.get((wth1, r), ()))
        for wth1 in mStorageWeatherInpAfLo_ix.get(st1, ())
    ),
)
model.eqStorageInpFx = Constraint(
    [(*k, wy) for k in meqStorageInpFx for wy in wyear if (wy, k[3]) in mWyearYear],
    rule=lambda model, st1, c, r, y, s, wy: model.vStorageInp[st1, c, r, y, s, wy]
    == (
        # [2c] the charging side is its own variable where it carries data;
        # elsewhere inp2out is inlined onto the output capacity.
        model.vStorageInpCap[st1, r, y]
        if (st1, r, y) in mStorageInpCap
        else pStorageInp2outLo.get((st1, r, y)) * model.vStorageOutCap[st1, r, y]
    )
    # [rate] capacity is per HOUR, not per timeslice
    * pStorageInpCap2act.get((st1))
    * pTimesliceShare.get((s))
    * pStorageInpAfLo.get((st1, c, r, y, s))
    * prod(
        pStorageWeatherInpAfLo.get((wth1, st1)) * sum(sum(pWeather.get((wth1, wy, rw, y, sw)) for sw in mTimesliceAncestorE_ix.get(s, ())) for rw in mWeatherRegionAt_ix.get((wth1, r), ()))
        for wth1 in mStorageWeatherInpAfLo_ix.get(st1, ())
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqStorageOutUp(stg, comm, region, year, timeslice)$meqStorageOutUp(stg, comm, region, year, timeslice)
if verbose2:
    print("eqStorageOutUp ", end="")
sys.stdout.flush()
model.eqStorageOutUp = Constraint(
    [(*k, wy) for k in meqStorageOutUp for wy in wyear if (wy, k[3]) in mWyearYear],
    rule=lambda model, st1, c, r, y, s, wy: model.vStorageOut[st1, c, r, y, s, wy]
    <= model.vStorageOutCap[st1, r, y]
    * pStorageOutCap2act.get((st1))
    * pTimesliceShare.get((s))
    * pStorageOutAfUp.get((st1, c, r, y, s))
    * prod(
        pStorageWeatherOutAfUp.get((wth1, st1)) * sum(sum(pWeather.get((wth1, wy, rw, y, sw)) for sw in mTimesliceAncestorE_ix.get(s, ())) for rw in mWeatherRegionAt_ix.get((wth1, r), ()))
        for wth1 in mStorageWeatherOutAfUp_ix.get(st1, ())
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqStorageOutLo(stg, comm, region, year, timeslice)$meqStorageOutLo(stg, comm, region, year, timeslice)
if verbose2:
    print("eqStorageOutLo ", end="")
sys.stdout.flush()
model.eqStorageOutLo = Constraint(
    [(*k, wy) for k in meqStorageOutLo for wy in wyear if (wy, k[3]) in mWyearYear],
    rule=lambda model, st1, c, r, y, s, wy: model.vStorageOut[st1, c, r, y, s, wy]
    >= model.vStorageOutCap[st1, r, y]
    * pStorageOutCap2act.get((st1))
    * pTimesliceShare.get((s))
    * pStorageOutAfLo.get((st1, c, r, y, s))
    * prod(
        pStorageWeatherOutAfLo.get((wth1, st1)) * sum(sum(pWeather.get((wth1, wy, rw, y, sw)) for sw in mTimesliceAncestorE_ix.get(s, ())) for rw in mWeatherRegionAt_ix.get((wth1, r), ()))
        for wth1 in mStorageWeatherOutAfLo_ix.get(st1, ())
    ),
)
model.eqStorageOutFx = Constraint(
    [(*k, wy) for k in meqStorageOutFx for wy in wyear if (wy, k[3]) in mWyearYear],
    rule=lambda model, st1, c, r, y, s, wy: model.vStorageOut[st1, c, r, y, s, wy]
    == model.vStorageOutCap[st1, r, y]
    * pStorageOutCap2act.get((st1))
    * pTimesliceShare.get((s))
    * pStorageOutAfLo.get((st1, c, r, y, s))
    * prod(
        pStorageWeatherOutAfLo.get((wth1, st1)) * sum(sum(pWeather.get((wth1, wy, rw, y, sw)) for sw in mTimesliceAncestorE_ix.get(s, ())) for rw in mWeatherRegionAt_ix.get((wth1, r), ()))
        for wth1 in mStorageWeatherOutAfLo_ix.get(st1, ())
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqStorageOutCap(stg, region, year)$mStorageSpan(stg, region, year)
if verbose2:
    print("eqStorageOutCap ", end="")
sys.stdout.flush()
model.eqStorageOutCap = Constraint(
    mStorageOutCap,
    rule=lambda model, st1, r, y: model.vStorageOutCap[st1, r, y]
    == model.vStorageOutStockCap[st1, r, y]
    + sum(
        pPeriodLen.get((yp)) * model.vStorageOutNewCap[st1, r, yp]
        - sum(
            model.vStorageOutRetiredNewCap[st1, r, yp, ye] * pPeriodLen.get((ye))
            for ye in year
            if (
                (st1, r, yp, ye) in mvStorageRetiredNewCap
                and ordYear.get((y)) >= ordYear.get((ye))
            )
        )
        for yp in year
        if (
            ordYear.get((y)) >= ordYear.get((yp))
            and (
                (st1, r) in mStorageOlifeInf
                or ordYear.get((y)) < pStorageOlife.get((st1, r)) + ordYear.get((yp))
            )
            and (st1, r, yp) in mStorageOutNew
        )
    )
    # a base storage: the weighted capacity of its variants
    + sum(
        pStorageVariantWeight.get((st1p)) * model.vStorageOutCap[st1p, r, y]
        for st1p in stg
        if (st1, st1p) in mStorageVariant and (st1p, r, y) in mStorageOutCap
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqStorageOutCapLo(stg, region, year)$mStorageOutCapLo(stg, region, year)
if verbose2:
    print("eqStorageOutCapLo ", end="")
sys.stdout.flush()
# eqStorageInpCap -- the CHARGING side, rated independently of the discharger.
model.eqStorageInpCap = Constraint(
    mStorageInpCap,
    rule=lambda model, st1, r, y: model.vStorageInpCap[st1, r, y]
    == model.vStorageInpStockCap[st1, r, y]
    + sum(
        pPeriodLen.get((yp)) * model.vStorageInpNewCap[st1, r, yp]
        - sum(
            model.vStorageInpRetiredNewCap[st1, r, yp, ye] * pPeriodLen.get((ye))
            for ye in year
            if (
                (st1, r, yp, ye) in mvStorageRetiredNewCap
                and ordYear.get((y)) >= ordYear.get((ye))
            )
        )
        for yp in year
        if (st1, r, yp) in mStorageInpNew
        and ordYear.get((y)) >= ordYear.get((yp))
        and (
            (st1, r) in mStorageOlifeInf
            or ordYear.get((y)) < pStorageOlife.get((st1, r)) + ordYear.get((yp))
        )
    )
    # a base storage: the weighted capacity of its variants
    + sum(
        pStorageVariantWeight.get((st1p)) * model.vStorageInpCap[st1p, r, y]
        for st1p in stg
        if (st1, st1p) in mStorageVariant and (st1p, r, y) in mStorageInpCap
    ),
)
model.eqStorageInpCapLo = Constraint(
    mStorageInpCapLo,
    rule=lambda model, st1, r, y: model.vStorageInpCap[st1, r, y]
    >= pStorageInpCapLo.get((st1, r, y)),
)
model.eqStorageInpCapFx = Constraint(
    mStorageInpCapFx,
    rule=lambda model, st1, r, y: model.vStorageInpCap[st1, r, y]
    == pStorageInpCapLo.get((st1, r, y)),
)
model.eqStorageInpCapUp = Constraint(
    mStorageInpCapUp,
    rule=lambda model, st1, r, y: model.vStorageInpCap[st1, r, y]
    <= pStorageInpCapUp.get((st1, r, y)),
)
model.eqStorageInpNewCapLo = Constraint(
    mStorageInpNewCapLo,
    rule=lambda model, st1, r, y: model.vStorageInpNewCap[st1, r, y]
    >= pStorageInpNewCapLo.get((st1, r, y)),
)
model.eqStorageInpNewCapFx = Constraint(
    mStorageInpNewCapFx,
    rule=lambda model, st1, r, y: model.vStorageInpNewCap[st1, r, y]
    == pStorageInpNewCapLo.get((st1, r, y)),
)
model.eqStorageInpNewCapUp = Constraint(
    mStorageInpNewCapUp,
    rule=lambda model, st1, r, y: model.vStorageInpNewCap[st1, r, y]
    <= pStorageInpNewCapUp.get((st1, r, y)),
)
# The inp2out LINK: charging capacity per unit of discharging capacity.
model.eqStorageInp2outLo = Constraint(
    mStorageInp2outLo,
    rule=lambda model, st1, r, y: model.vStorageInpCap[st1, r, y]
    >= pStorageInp2outLo.get((st1, r, y)) * model.vStorageOutCap[st1, r, y],
)
model.eqStorageInp2outFx = Constraint(
    mStorageInp2outFx,
    rule=lambda model, st1, r, y: model.vStorageInpCap[st1, r, y]
    == pStorageInp2outLo.get((st1, r, y)) * model.vStorageOutCap[st1, r, y],
)
model.eqStorageInp2outUp = Constraint(
    mStorageInp2outUp,
    rule=lambda model, st1, r, y: model.vStorageInpCap[st1, r, y]
    <= pStorageInp2outUp.get((st1, r, y)) * model.vStorageOutCap[st1, r, y],
)
# The inp2stg LINK (charging C-rate, 1/h): charging capacity per unit of
# storing (energy) capacity. No binding default -- the maps carry only rows
# with a declared finite bound where both capacity variables exist.
model.eqStorageInp2stgLo = Constraint(
    mStorageInp2stgLo,
    rule=lambda model, st1, r, y: model.vStorageInpCap[st1, r, y]
    >= pStorageInp2stgLo.get((st1, r, y)) * model.vStorageStgCap[st1, r, y],
)
model.eqStorageInp2stgFx = Constraint(
    mStorageInp2stgFx,
    rule=lambda model, st1, r, y: model.vStorageInpCap[st1, r, y]
    == pStorageInp2stgLo.get((st1, r, y)) * model.vStorageStgCap[st1, r, y],
)
model.eqStorageInp2stgUp = Constraint(
    mStorageInp2stgUp,
    rule=lambda model, st1, r, y: model.vStorageInpCap[st1, r, y]
    <= pStorageInp2stgUp.get((st1, r, y)) * model.vStorageStgCap[st1, r, y],
)
# eqStorageStgCap -- the STORING side's own capacity, in ENERGY. Exists only
# where the storing part carries data; elsewhere the af bounds inline duration.
model.eqStorageStgCap = Constraint(
    mStorageStgCap,
    rule=lambda model, st1, r, y: model.vStorageStgCap[st1, r, y]
    == model.vStorageStgStockCap[st1, r, y]
    + sum(
        pPeriodLen.get((yp)) * model.vStorageStgNewCap[st1, r, yp]
        - sum(
            model.vStorageStgRetiredNewCap[st1, r, yp, ye] * pPeriodLen.get((ye))
            for ye in year
            if (
                (st1, r, yp, ye) in mvStorageRetiredNewCap
                and ordYear.get((y)) >= ordYear.get((ye))
            )
        )
        for yp in year
        if (st1, r, yp) in mStorageStgNew
        and ordYear.get((y)) >= ordYear.get((yp))
        and (
            (st1, r) in mStorageOlifeInf
            or ordYear.get((y)) < pStorageOlife.get((st1, r)) + ordYear.get((yp))
        )
    )
    # a base storage: the weighted capacity of its variants
    + sum(
        pStorageVariantWeight.get((st1p)) * model.vStorageStgCap[st1p, r, y]
        for st1p in stg
        if (st1, st1p) in mStorageVariant and (st1p, r, y) in mStorageStgCap
    ),
)
model.eqStorageStgCapLo = Constraint(
    mStorageStgCapLo,
    rule=lambda model, st1, r, y: model.vStorageStgCap[st1, r, y]
    >= pStorageStgCapLo.get((st1, r, y)),
)
model.eqStorageStgCapFx = Constraint(
    mStorageStgCapFx,
    rule=lambda model, st1, r, y: model.vStorageStgCap[st1, r, y]
    == pStorageStgCapLo.get((st1, r, y)),
)
model.eqStorageStgCapUp = Constraint(
    mStorageStgCapUp,
    rule=lambda model, st1, r, y: model.vStorageStgCap[st1, r, y]
    <= pStorageStgCapUp.get((st1, r, y)),
)
model.eqStorageStgNewCapLo = Constraint(
    mStorageStgNewCapLo,
    rule=lambda model, st1, r, y: model.vStorageStgNewCap[st1, r, y]
    >= pStorageStgNewCapLo.get((st1, r, y)),
)
model.eqStorageStgNewCapFx = Constraint(
    mStorageStgNewCapFx,
    rule=lambda model, st1, r, y: model.vStorageStgNewCap[st1, r, y]
    == pStorageStgNewCapLo.get((st1, r, y)),
)
model.eqStorageStgNewCapUp = Constraint(
    mStorageStgNewCapUp,
    rule=lambda model, st1, r, y: model.vStorageStgNewCap[st1, r, y]
    <= pStorageStgNewCapUp.get((st1, r, y)),
)
# The duration LINK, in hours. `.fx` collapses these two onto each other.
model.eqStorageDurationLo = Constraint(
    mStorageDurationLo,
    rule=lambda model, st1, r, y: model.vStorageStgCap[st1, r, y]
    >= pStorageDurationLo.get((st1, r, y)) * model.vStorageOutCap[st1, r, y],
)
model.eqStorageDurationFx = Constraint(
    mStorageDurationFx,
    rule=lambda model, st1, r, y: model.vStorageStgCap[st1, r, y]
    == pStorageDurationLo.get((st1, r, y)) * model.vStorageOutCap[st1, r, y],
)
model.eqStorageDurationUp = Constraint(
    mStorageDurationUp,
    rule=lambda model, st1, r, y: model.vStorageStgCap[st1, r, y]
    <= pStorageDurationUp.get((st1, r, y)) * model.vStorageOutCap[st1, r, y],
)
model.eqStorageOutCapLo = Constraint(
    mStorageOutCapLo,
    rule=lambda model, st1, r, y: model.vStorageOutCap[st1, r, y]
    >= pStorageOutCapLo.get((st1, r, y)),
)
model.eqStorageOutCapFx = Constraint(
    mStorageOutCapFx,
    rule=lambda model, st1, r, y: model.vStorageOutCap[st1, r, y]
    == pStorageOutCapLo.get((st1, r, y)),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqStorageOutCapUp(stg, region, year)$mStorageOutCapUp(stg, region, year)
if verbose2:
    print("eqStorageOutCapUp ", end="")
sys.stdout.flush()
model.eqStorageOutCapUp = Constraint(
    mStorageOutCapUp,
    rule=lambda model, st1, r, y: model.vStorageOutCap[st1, r, y]
    <= pStorageOutCapUp.get((st1, r, y)),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqStorageOutNewCapLo(stg, region, year)$mStorageOutNewCapLo(stg, region, year)
if verbose2:
    print("eqStorageOutNewCapLo ", end="")
sys.stdout.flush()
model.eqStorageOutNewCapLo = Constraint(
    mStorageOutNewCapLo,
    rule=lambda model, st1, r, y: model.vStorageOutNewCap[st1, r, y]
    >= pStorageOutNewCapLo.get((st1, r, y)),
)
model.eqStorageOutNewCapFx = Constraint(
    mStorageOutNewCapFx,
    rule=lambda model, st1, r, y: model.vStorageOutNewCap[st1, r, y]
    == pStorageOutNewCapLo.get((st1, r, y)),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqStorageOutNewCapUp(stg, region, year)$mStorageOutNewCapUp(stg, region, year)
if verbose2:
    print("eqStorageOutNewCapUp ", end="")
sys.stdout.flush()
model.eqStorageOutNewCapUp = Constraint(
    mStorageOutNewCapUp,
    rule=lambda model, st1, r, y: model.vStorageOutNewCap[st1, r, y]
    <= pStorageOutNewCapUp.get((st1, r, y)),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqStorageInv(stg, region, year)$mStorageNew(stg, region, year)
if verbose2:
    print("eqStorageInv ", end="")
sys.stdout.flush()
model.eqStorageInv = Constraint(
    mStorageNew,
    rule=lambda model, st1, r, y: model.vStorageInv[st1, r, y]
    == (pStorageOutInvcost.get((st1, r, y)) * model.vStorageOutNewCap[st1, r, y]
        if (st1, r, y) in mStorageOutNew else 0)
    # [2c] the storing side's capital cost is per unit of ENERGY.
    + (
        pStorageStgInvcost.get((st1, r, y)) * model.vStorageStgNewCap[st1, r, y]
        if (st1, r, y) in mStorageStgNew
        else 0
    )
    + (
        pStorageInpInvcost.get((st1, r, y)) * model.vStorageInpNewCap[st1, r, y]
        if (st1, r, y) in mStorageInpNew
        else 0
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqStorageEac(stg, region, year)$mStorageEac(stg, region, year)
if verbose2:
    print("eqStorageEac ", end="")
sys.stdout.flush()
# [eac-fix] vintaged new-capacity form (pStorageOutEac applies to NEW capacity only).
# New-cap variables are annual build rates; pPeriodLen[yp] converts to the
# vintage's standing capacity (the same accumulation as the cap equations).
model.eqStorageEac = Constraint(
    mStorageEac,
    rule=lambda model, st1, r, y: model.vStorageEac[st1, r, y]
    == sum(
        pPeriodLen.get((yp))
        * (
            (pStorageOutEac.get((st1, r, yp)) * model.vStorageOutNewCap[st1, r, yp]
             if (st1, r, yp) in mStorageOutNew else 0)
            # [2c] the storing side annuitises separately, same lifetime.
            + (
                pStorageStgEac.get((st1, r, yp))
                * model.vStorageStgNewCap[st1, r, yp]
                if (st1, r, yp) in mStorageStgNew
                else 0
            )
            + (
                pStorageInpEac.get((st1, r, yp))
                * model.vStorageInpNewCap[st1, r, yp]
                if (st1, r, yp) in mStorageInpNew
                else 0
            )
        )
        for yp in year
        if (
            (st1, r, yp) in mStorageNew
            and ordYear.get((y)) >= ordYear.get((yp))
            # [payback] see eqTechEac.
            and (
                (
                    pStorageOutPayback.get((st1, r, yp)) > 0
                    and ordYear.get((y))
                    < pStorageOutPayback.get((st1, r, yp)) + ordYear.get((yp))
                )
                or (
                    pStorageOutPayback.get((st1, r, yp)) <= 0
                    and (
                        (st1, r) in mStorageOlifeInf
                        or ordYear.get((y))
                        < pStorageOlife.get((st1, r)) + ordYear.get((yp))
                    )
                )
            )
            # [eac-fix] the `pStorageOutInvcost <> 0` guard was REMOVED from the summation
            # condition below. It dropped the annuity entirely when a user supplied
            # `@invcost$eac` without `invcost` (pre-annuitised capex),
            # so the storage was built for FREE -- silently, with an OPTIMAL solve.
            # eqTechEac / eqTradeEac never carried it. pStorageOutEac defaults to 0, so a
            # vintage with no capital cost now contributes a zero-coefficient term instead
            # of being dropped from the sum.
        )
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqStorageFixom(stg, region, year)$mStorageFixom(stg, region, year)
if verbose2:
    print("eqStorageFixom ", end="")
sys.stdout.flush()
model.eqStorageFixom = Constraint(
    mStorageFixom,
    rule=lambda model, st1, r, y: model.vStorageFixom[st1, r, y]
    == (pStorageOutFixom.get((st1, r, y)) * model.vStorageOutCap[st1, r, y]
        if (st1, r, y) in mStorageOutCap else 0)
    + (
        pStorageStgFixom.get((st1, r, y)) * model.vStorageStgCap[st1, r, y]
        if (st1, r, y) in mStorageStgFixom
        else 0
    )
    + (
        pStorageInpFixom.get((st1, r, y)) * model.vStorageInpCap[st1, r, y]
        if (st1, r, y) in mStorageInpFixom
        else 0
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqStorageVarom(stg, region, year)$mStorageVarom(stg, region, year)
if verbose2:
    print("eqStorageVarom ", end="")
sys.stdout.flush()
model.eqStorageVarom = Constraint(
    mStorageVarom,
    rule=lambda model, st1, r, y: model.vStorageVarom[st1, r, y]
    # [multi-commodity] one sum per role: charge cost over the input commodities,
    # discharge cost over the outputs, holding cost over the stored one.
    ==
    sum(
        sum(
            pStorageCostInp.get((st1, r, y, s))
            * pTimesliceWeight.get((y, s))
            * sum(pWyearWeight.get((wy, y)) * model.vStorageInp[st1, c, r, y, s, wy] for wy in wyear if (wy, y) in mWyearYear)
            for s in mCommTimeslice_ix.get(c, ())
        )
        for c in mStorageInpComm_ix.get(st1, ())
    )
    + sum(
        sum(
            sum(
                pStorageCostInp.get((st1, r, y, s))
                * pTimesliceWeight.get((y, s))
                * sum(pWyearWeight.get((wy, y)) * model.vStorageInp[st1, c, rp, y, s, wy] for wy in wyear if (wy, y) in mWyearYear)
                for s in mCommTimeslice_ix.get(c, ())
            )
            for rp in mStorageProcAggRegion_ix.get((st1, c, r), ())
        )
        for c in mStorageInpComm_ix.get(st1, ())
    )
    +
    sum(
        sum(
            pStorageCostOut.get((st1, r, y, s))
            * pTimesliceWeight.get((y, s))
            * sum(pWyearWeight.get((wy, y)) * model.vStorageOut[st1, c, r, y, s, wy] for wy in wyear if (wy, y) in mWyearYear)
            for s in mCommTimeslice_ix.get(c, ())
        )
        for c in mStorageOutComm_ix.get(st1, ())
    )
    +
    sum(
        sum(
            pStorageCostStore.get((st1, r, y, s))
            * pTimesliceWeight.get((y, s))
            * sum(pWyearWeight.get((wy, y)) * model.vStorageLevel[st1, c, r, y, s, wy] for wy in wyear if (wy, y) in mWyearYear)
            for s in mCommTimeslice_ix.get(c, ())
        )
        for c in mStorageStgComm_ix.get(st1, ())
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqStorageShortCost(stg, region, year)$mStorageShortCost(stg, region, year)
if verbose2:
    print("eqStorageShortCost ", end="")
sys.stdout.flush()
model.eqStorageShortCost = Constraint(
    mStorageShortCost,
    rule=lambda model, st1, r, y: model.vStorageShortCost[st1, r, y]
    == sum(
        sum(
            pStorageTargetCost.get((st1, tr, r, y, s))
            * pTimesliceWeight.get((y, s))
            * sum(pWyearWeight.get((wy, y)) * model.vStorageShort[st1, tr, c, r, y, s, wy] for wy in wyear if (wy, y) in mWyearYear)
            for tr in meqStorageTarget_ix.get((st1, c, r, y), ())
            for s in meqStorageTargetS_ix.get((st1, tr, c, r, y), ())
        )
        for c in mStorageStgComm_ix.get(st1, ())
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# Route indexes keyed by endpoint. `mTradeRoutes` is sparse (one entry per
# existing corridor), so mapping an endpoint to its routes lets eqImportTot and
# eqExportTot below visit only routes that exist, instead of iterating
# `trade x region` and filtering.
_routesByDst = {}
_routesBySrc = {}
_routesByTrade = {}
for _t1, _s0, _d0 in mTradeRoutes:
    _routesByDst.setdefault(_d0, []).append((_t1, _s0))
    _routesBySrc.setdefault(_s0, []).append((_t1, _d0))
    _routesByTrade.setdefault(_t1, []).append((_s0, _d0))

# eqImportTot(comm, dst, year, timeslice)$mImport(comm, dst, year, timeslice)
if verbose2:
    print("eqImportTot ", end="")
sys.stdout.flush()
model.eqImportTot = Constraint(
    [(*k, wy) for k in mImport for wy in wyear if (wy, k[2]) in mWyearYear],
    rule=lambda model, c, dst, y, s, wy: model.vImportTot[c, dst, y, s, wy]
    == sum(
        (
            (
                (pTradeIrEff.get((t1, src, dst, y, s)) * _weather_prod(mTradeWeatherIrEff_ix, (t1, src, dst), pTradeWeatherIrEff, wy, src, y, s))
                * model.vTradeIr[t1, c, src, dst, y, s, wy]
            )
            if (t1, c, src, dst, y, s) in mvTradeIr
            else 0
        )
        for (t1, src) in _routesByDst.get(dst, ())
        if (t1, c) in mTradeComm
    )
    + sum(
        (model.vImportRow[i, c, dst, y, s, wy] if (i, c, dst, y, s) in mImportRow else 0)
        for i in mImpComm_ix.get(c, ())
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqExportTot(comm, src, year, timeslice)$mExport(comm, src, year, timeslice)
if verbose2:
    print("eqExportTot ", end="")
sys.stdout.flush()
model.eqExportTot = Constraint(
    [(*k, wy) for k in mExport for wy in wyear if (wy, k[2]) in mWyearYear],
    rule=lambda model, c, src, y, s, wy: model.vExportTot[c, src, y, s, wy]
    == sum(
        (
            model.vTradeIr[t1, c, src, dst, y, s, wy]
            if (t1, c, src, dst, y, s) in mvTradeIr
            else 0
        )
        for (t1, dst) in _routesBySrc.get(src, ())
        if (t1, c) in mTradeComm
    )
    + sum(
        (model.vExportRow[e, c, src, y, s, wy] if (e, c, src, y, s) in mExportRow else 0)
        for e in mExpComm_ix.get(c, ())
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTradeFlowUp(trade, comm, src, dst, year, timeslice)$meqTradeFlowUp(trade, comm, src, dst, year, timeslice)
if verbose2:
    print("eqTradeFlowUp ", end="")
sys.stdout.flush()
model.eqTradeFlowUp = Constraint(
    [(*k, wy) for k in meqTradeFlowUp for wy in wyear if (wy, k[4]) in mWyearYear],
    rule=lambda model, t1, c, src, dst, y, s, wy: model.vTradeIr[t1, c, src, dst, y, s, wy]
    <= pTradeIrUp.get((t1, src, dst, y, s)),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTradeFlowLo(trade, comm, src, dst, year, timeslice)$meqTradeFlowLo(trade, comm, src, dst, year, timeslice)
if verbose2:
    print("eqTradeFlowLo ", end="")
sys.stdout.flush()
model.eqTradeFlowLo = Constraint(
    [(*k, wy) for k in meqTradeFlowLo for wy in wyear if (wy, k[4]) in mWyearYear],
    rule=lambda model, t1, c, src, dst, y, s, wy: model.vTradeIr[t1, c, src, dst, y, s, wy]
    >= pTradeIrLo.get((t1, src, dst, y, s)),
)
model.eqTradeFlowFx = Constraint(
    [(*k, wy) for k in meqTradeFlowFx for wy in wyear if (wy, k[4]) in mWyearYear],
    rule=lambda model, t1, c, src, dst, y, s, wy: model.vTradeIr[t1, c, src, dst, y, s, wy]
    == pTradeIrLo.get((t1, src, dst, y, s)),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTradeIrAfUp(trade, comm, src, dst, year, timeslice)$meqTradeIrAfUp(trade, comm, src, dst, year, timeslice)
# Relative flow bound: a fraction of the object's own capacity rather than an
# absolute quantity, so one trade object carrying several routes can rate each
# of them. Gated, hence empty unless `af` is declared.
if verbose2:
    print("eqTradeIrAfUp ", end="")
sys.stdout.flush()
model.eqTradeIrAfUp = Constraint(
    [(*k, wy) for k in meqTradeIrAfUp for wy in wyear if (wy, k[4]) in mWyearYear],
    rule=lambda model, t1, c, src, dst, y, s, wy: model.vTradeIr[t1, c, src, dst, y, s, wy]
    <= pTradeIrAfUp.get((t1, src, dst, y, s))
    * pTradeCap2Act.get((t1))
    * model.vTradeCap[t1, y]
    * pTimesliceShare.get((s))
    * prod(
        pTradeWeatherAfUp.get((wth1, t1, src, dst)) * sum(sum(pWeather.get((wth1, wy, rw, y, sw)) for sw in mTimesliceAncestorE_ix.get(s, ())) for rw in mWeatherRegionAt_ix.get((wth1, src), ()))
        for wth1 in mTradeWeatherAfUp_ix.get((t1, src, dst), ())
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTradeIrAfLo(trade, comm, src, dst, year, timeslice)$meqTradeIrAfLo(trade, comm, src, dst, year, timeslice)
# Relative flow bound: a fraction of the object's own capacity rather than an
# absolute quantity, so one trade object carrying several routes can rate each
# of them. Gated, hence empty unless `af` is declared.
if verbose2:
    print("eqTradeIrAfLo ", end="")
sys.stdout.flush()
model.eqTradeIrAfLo = Constraint(
    [(*k, wy) for k in meqTradeIrAfLo for wy in wyear if (wy, k[4]) in mWyearYear],
    rule=lambda model, t1, c, src, dst, y, s, wy: model.vTradeIr[t1, c, src, dst, y, s, wy]
    >= pTradeIrAfLo.get((t1, src, dst, y, s))
    * pTradeCap2Act.get((t1))
    * model.vTradeCap[t1, y]
    * pTimesliceShare.get((s))
    * prod(
        pTradeWeatherAfLo.get((wth1, t1, src, dst)) * sum(sum(pWeather.get((wth1, wy, rw, y, sw)) for sw in mTimesliceAncestorE_ix.get(s, ())) for rw in mWeatherRegionAt_ix.get((wth1, src), ()))
        for wth1 in mTradeWeatherAfLo_ix.get((t1, src, dst), ())
    ),
)
model.eqTradeIrAfFx = Constraint(
    [(*k, wy) for k in meqTradeIrAfFx for wy in wyear if (wy, k[4]) in mWyearYear],
    rule=lambda model, t1, c, src, dst, y, s, wy: model.vTradeIr[t1, c, src, dst, y, s, wy]
    == pTradeIrAfLo.get((t1, src, dst, y, s))
    * pTradeCap2Act.get((t1))
    * model.vTradeCap[t1, y]
    * pTimesliceShare.get((s))
    * prod(
        pTradeWeatherAfLo.get((wth1, t1, src, dst)) * sum(sum(pWeather.get((wth1, wy, rw, y, sw)) for sw in mTimesliceAncestorE_ix.get(s, ())) for rw in mWeatherRegionAt_ix.get((wth1, src), ()))
        for wth1 in mTradeWeatherAfLo_ix.get((t1, src, dst), ())
    ),
)
model.eqTradeIrAfsUp = Constraint(
    [(*k, wy) for k in meqTradeIrAfsUp for wy in wyear if (wy, k[3]) in mWyearYear],
    rule=lambda model, t1, src, dst, y, s, wy: sum(
        pTimesliceAgg.get((y, s, sp)) * model.vTradeIr[t1, c, src, dst, y, sp, wy]
        for c in comm
        for sp in mTimesliceParentChildE_ix.get(s, ())
        if (t1, c, src, dst, y, sp) in mvTradeIr
    )
    <= pTradeIrAfsUp.get((t1, src, dst, y, s))
    * pTradeCap2Act.get((t1))
    * model.vTradeCap[t1, y]
    * pTimesliceShare.get((s))
    * prod(
        pTradeWeatherAfsUp.get((wth1, t1, src, dst)) * sum(sum(pWeather.get((wth1, wy, rw, y, sw)) for sw in mTimesliceAncestorE_ix.get(s, ())) for rw in mWeatherRegionAt_ix.get((wth1, src), ()))
        for wth1 in mTradeWeatherAfsUp_ix.get((t1, src, dst), ())
    ),
)
model.eqTradeIrAfsLo = Constraint(
    [(*k, wy) for k in meqTradeIrAfsLo for wy in wyear if (wy, k[3]) in mWyearYear],
    rule=lambda model, t1, src, dst, y, s, wy: sum(
        pTimesliceAgg.get((y, s, sp)) * model.vTradeIr[t1, c, src, dst, y, sp, wy]
        for c in comm
        for sp in mTimesliceParentChildE_ix.get(s, ())
        if (t1, c, src, dst, y, sp) in mvTradeIr
    )
    >= pTradeIrAfsLo.get((t1, src, dst, y, s))
    * pTradeCap2Act.get((t1))
    * model.vTradeCap[t1, y]
    * pTimesliceShare.get((s))
    * prod(
        pTradeWeatherAfsLo.get((wth1, t1, src, dst)) * sum(sum(pWeather.get((wth1, wy, rw, y, sw)) for sw in mTimesliceAncestorE_ix.get(s, ())) for rw in mWeatherRegionAt_ix.get((wth1, src), ()))
        for wth1 in mTradeWeatherAfsLo_ix.get((t1, src, dst), ())
    ),
)
model.eqTradeIrAfsFx = Constraint(
    [(*k, wy) for k in meqTradeIrAfsFx for wy in wyear if (wy, k[3]) in mWyearYear],
    rule=lambda model, t1, src, dst, y, s, wy: sum(
        pTimesliceAgg.get((y, s, sp)) * model.vTradeIr[t1, c, src, dst, y, sp, wy]
        for c in comm
        for sp in mTimesliceParentChildE_ix.get(s, ())
        if (t1, c, src, dst, y, sp) in mvTradeIr
    )
    == pTradeIrAfsLo.get((t1, src, dst, y, s))
    * pTradeCap2Act.get((t1))
    * model.vTradeCap[t1, y]
    * pTimesliceShare.get((s))
    * prod(
        pTradeWeatherAfsLo.get((wth1, t1, src, dst)) * sum(sum(pWeather.get((wth1, wy, rw, y, sw)) for sw in mTimesliceAncestorE_ix.get(s, ())) for rw in mWeatherRegionAt_ix.get((wth1, src), ()))
        for wth1 in mTradeWeatherAfsLo_ix.get((t1, src, dst), ())
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqImportIrCost(trade, region, year)$mImportIrCost(trade, region, year)
if verbose2:
    print("eqImportIrCost ", end="")
sys.stdout.flush()
model.eqImportIrCost = Constraint(
    mImportIrCost,
    rule=lambda model, t1, r, y: model.vImportIrCost[t1, r, y]
    == sum(
        sum(
            sum(
                (
                    (
                        (
                            pTradeIrMarkup.get((t1, src, r, y, s))
                        )
                        * sum(pWyearWeight.get((wy, y)) * model.vTradeIr[t1, c, src, r, y, s, wy] for wy in wyear if (wy, y) in mWyearYear)
                        * pTimesliceWeight.get((y, s))
                    )
                    if (t1, c, src, r, y, s) in mvTradeIr
                    else 0
                )
                for s in mTradeTimeslice_ix.get(t1, ())
            )
            for c in mTradeComm_ix.get(t1, ())
        )
        for src in mTradeRoutes_ix1_02.get((t1, r), ())
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqExportIrCost(trade, region, year)$mExportIrCost(trade, region, year)
if verbose2:
    print("eqExportIrCost ", end="")
sys.stdout.flush()
model.eqExportIrCost = Constraint(
    mExportIrCost,
    rule=lambda model, t1, r, y: model.vExportIrCost[t1, r, y]
    == sum(
        sum(
            sum(
                (
                    (
                        (
                            pTradeIrVarom.get((t1, r, dst, y, s))
                            - pTradeIrMarkup.get((t1, r, dst, y, s))
                        )
                        * sum(pWyearWeight.get((wy, y)) * model.vTradeIr[t1, c, r, dst, y, s, wy] for wy in wyear if (wy, y) in mWyearYear)
                        * pTimesliceWeight.get((y, s))
                    )
                    if (t1, c, r, dst, y, s) in mvTradeIr
                    else 0
                )
                for s in mTradeTimeslice_ix.get(t1, ())
            )
            for c in mTradeComm_ix.get(t1, ())
        )
        for dst in mTradeRoutes_ix2_01.get((t1, r), ())
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqExportRowUp(expp, comm, region, year, timeslice)$mExportRowUp(expp, comm, region, year, timeslice)
if verbose2:
    print("eqExportRowUp ", end="")
sys.stdout.flush()
model.eqExportRowUp = Constraint(
    [(*k, wy) for k in mExportRowUp for wy in wyear if (wy, k[3]) in mWyearYear],
    rule=lambda model, e, c, r, y, s, wy: model.vExportRow[e, c, r, y, s, wy]
    <= pExportRowUp.get((e, r, y, s))
    * prod(
        pExpWeatherUp.get((wth1, e)) * sum(sum(pWeather.get((wth1, wy, rw, y, sw)) for sw in mTimesliceAncestorE_ix.get(s, ())) for rw in mWeatherRegionAt_ix.get((wth1, r), ()))
        for wth1 in mExpWeatherUp_ix.get(e, ())
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqExportRowLo(expp, comm, region, year, timeslice)$meqExportRowLo(expp, comm, region, year, timeslice)
if verbose2:
    print("eqExportRowLo ", end="")
sys.stdout.flush()
model.eqExportRowLo = Constraint(
    [(*k, wy) for k in meqExportRowLo for wy in wyear if (wy, k[3]) in mWyearYear],
    rule=lambda model, e, c, r, y, s, wy: model.vExportRow[e, c, r, y, s, wy]
    >= pExportRowLo.get((e, r, y, s))
    * prod(
        pExpWeatherLo.get((wth1, e)) * sum(sum(pWeather.get((wth1, wy, rw, y, sw)) for sw in mTimesliceAncestorE_ix.get(s, ())) for rw in mWeatherRegionAt_ix.get((wth1, r), ()))
        for wth1 in mExpWeatherLo_ix.get(e, ())
    ),
)
model.eqExportRowFx = Constraint(
    [(*k, wy) for k in meqExportRowFx for wy in wyear if (wy, k[3]) in mWyearYear],
    rule=lambda model, e, c, r, y, s, wy: model.vExportRow[e, c, r, y, s, wy]
    == pExportRowLo.get((e, r, y, s))
    * prod(
        pExpWeatherLo.get((wth1, e)) * sum(sum(pWeather.get((wth1, wy, rw, y, sw)) for sw in mTimesliceAncestorE_ix.get(s, ())) for rw in mWeatherRegionAt_ix.get((wth1, r), ()))
        for wth1 in mExpWeatherLo_ix.get(e, ())
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqExportRowCum(expp, comm)$mExpComm(expp, comm)
if verbose2:
    print("eqExportRowCum ", end="")
sys.stdout.flush()
model.eqExportRowCum = Constraint(
    mExpComm,
    rule=lambda model, e, c: model.vExportRowCum[e, c]
    == sum(
        pPeriodLen.get((y)) * pTimesliceWeight.get((y, s)) * sum(pWyearWeight.get((wy, y)) * model.vExportRow[e, c, r, y, s, wy] for wy in wyear if (wy, y) in mWyearYear)
        for r in region
        for y in year
        for s in mExportRow_ix.get((e, c, r, y), ())
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqExportRowResUp(expp, comm)$mExportRowCumUp(expp, comm)
if verbose2:
    print("eqExportRowResUp ", end="")
sys.stdout.flush()
model.eqExportRowResUp = Constraint(
    mExportRowCumUp,
    rule=lambda model, e, c: model.vExportRowCum[e, c] <= pExportRowRes.get((e)),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqExportRowCost(expp, region, year)$mExportRowCost(expp, region, year)
if verbose2:
    print("eqExportRowCost ", end="")
sys.stdout.flush()
model.eqExportRowCost = Constraint(
    mExportRowCost,
    rule=lambda model, e, r, y: model.vExportRowCost[e, r, y]
    == -sum(
        pExportRowPrice.get((e, r, y, s))
        * pTimesliceWeight.get((y, s))
        * sum(pWyearWeight.get((wy, y)) * model.vExportRow[e, c, r, y, s, wy] for wy in wyear if (wy, y) in mWyearYear)
        for c in comm
        for s in mExportRow_ix.get((e, c, r, y), ())
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqImportRowUp(imp, comm, region, year, timeslice)$mImportRowUp(imp, comm, region, year, timeslice)
if verbose2:
    print("eqImportRowUp ", end="")
sys.stdout.flush()
model.eqImportRowUp = Constraint(
    [(*k, wy) for k in mImportRowUp for wy in wyear if (wy, k[3]) in mWyearYear],
    rule=lambda model, i, c, r, y, s, wy: model.vImportRow[i, c, r, y, s, wy]
    <= pImportRowUp.get((i, r, y, s))
    * prod(
        pImpWeatherUp.get((wth1, i)) * sum(sum(pWeather.get((wth1, wy, rw, y, sw)) for sw in mTimesliceAncestorE_ix.get(s, ())) for rw in mWeatherRegionAt_ix.get((wth1, r), ()))
        for wth1 in mImpWeatherUp_ix.get(i, ())
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqImportRowLo(imp, comm, region, year, timeslice)$meqImportRowLo(imp, comm, region, year, timeslice)
if verbose2:
    print("eqImportRowLo ", end="")
sys.stdout.flush()
model.eqImportRowLo = Constraint(
    [(*k, wy) for k in meqImportRowLo for wy in wyear if (wy, k[3]) in mWyearYear],
    rule=lambda model, i, c, r, y, s, wy: model.vImportRow[i, c, r, y, s, wy]
    >= pImportRowLo.get((i, r, y, s))
    * prod(
        pImpWeatherLo.get((wth1, i)) * sum(sum(pWeather.get((wth1, wy, rw, y, sw)) for sw in mTimesliceAncestorE_ix.get(s, ())) for rw in mWeatherRegionAt_ix.get((wth1, r), ()))
        for wth1 in mImpWeatherLo_ix.get(i, ())
    ),
)
model.eqImportRowFx = Constraint(
    [(*k, wy) for k in meqImportRowFx for wy in wyear if (wy, k[3]) in mWyearYear],
    rule=lambda model, i, c, r, y, s, wy: model.vImportRow[i, c, r, y, s, wy]
    == pImportRowLo.get((i, r, y, s))
    * prod(
        pImpWeatherLo.get((wth1, i)) * sum(sum(pWeather.get((wth1, wy, rw, y, sw)) for sw in mTimesliceAncestorE_ix.get(s, ())) for rw in mWeatherRegionAt_ix.get((wth1, r), ()))
        for wth1 in mImpWeatherLo_ix.get(i, ())
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqImportRowCum(imp, comm)$mImpComm(imp, comm)
if verbose2:
    print("eqImportRowCum ", end="")
sys.stdout.flush()
model.eqImportRowCum = Constraint(
    mImpComm,
    rule=lambda model, i, c: model.vImportRowCum[i, c]
    == sum(
        pPeriodLen.get((y)) * pTimesliceWeight.get((y, s)) * sum(pWyearWeight.get((wy, y)) * model.vImportRow[i, c, r, y, s, wy] for wy in wyear if (wy, y) in mWyearYear)
        for r in region
        for y in year
        for s in mImportRow_ix.get((i, c, r, y), ())
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqImportRowResUp(imp, comm)$mImportRowCumUp(imp, comm)
if verbose2:
    print("eqImportRowResUp ", end="")
sys.stdout.flush()
model.eqImportRowResUp = Constraint(
    mImportRowCumUp,
    rule=lambda model, i, c: model.vImportRowCum[i, c] <= pImportRowRes.get((i)),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqImportRowCost(imp, region, year)$mImportRowCost(imp, region, year)
if verbose2:
    print("eqImportRowCost ", end="")
sys.stdout.flush()
model.eqImportRowCost = Constraint(
    mImportRowCost,
    rule=lambda model, i, r, y: model.vImportRowCost[i, r, y]
    == sum(
        pImportRowPrice.get((i, r, y, s))
        * pTimesliceWeight.get((y, s))
        * sum(pWyearWeight.get((wy, y)) * model.vImportRow[i, c, r, y, s, wy] for wy in wyear if (wy, y) in mWyearYear)
        for c in comm
        for s in mImportRow_ix.get((i, c, r, y), ())
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTradeCapFlow(trade, comm, year, timeslice)$meqTradeCapFlow(trade, comm, year, timeslice)
if verbose2:
    print("eqTradeCapFlow ", end="")
sys.stdout.flush()
model.eqTradeCapFlow = Constraint(
    [(*k, wy) for k in meqTradeCapFlow for wy in wyear if (wy, k[2]) in mWyearYear],
    rule=lambda model, t1, c, y, s, wy: pTimesliceShare.get((s))
    * pTradeCap2Act.get((t1))
    * model.vTradeCap[t1, y]
    >= sum(
        model.vTradeIr[t1, c, src, dst, y, s, wy]
        for (src, dst) in _routesByTrade.get(t1, ())
        if (t1, c, src, dst, y, s) in mvTradeIr
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTradeCap(trade, year)$mTradeSpan(trade, year)
if verbose2:
    print("eqTradeCap ", end="")
sys.stdout.flush()
model.eqTradeCap = Constraint(
    mTradeSpan,
    rule=lambda model, t1, y: model.vTradeCap[t1, y]
    == model.vTradeStockCap[t1, y]
    + sum(
        pPeriodLen.get((yp)) * model.vTradeNewCap[t1, yp]
        - sum(
            model.vTradeRetiredNewCap[t1, yp, ye] * pPeriodLen.get((ye))
            for ye in year
            if (
                (t1, yp, ye) in mvTradeRetiredNewCap
                and ordYear.get((y)) >= ordYear.get((ye))
            )
        )
        for yp in year
        if (
            (t1, yp) in mTradeNew
            and ordYear.get((y)) >= ordYear.get((yp))
            and (
                ordYear.get((y)) < pTradeOlife.get((t1)) + ordYear.get((yp))
                or t1 in mTradeOlifeInf
            )
        )
    )
    # a base trade: the weighted capacity of its variants
    + sum(
        pTradeVariantWeight.get((t1p)) * model.vTradeCap[t1p, y]
        for t1p in trade
        if (t1, t1p) in mTradeVariant and (t1p, y) in mTradeSpan
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTradeCapLo(trade, year)$mTradeCapLo(trade, year)
if verbose2:
    print("eqTradeCapLo ", end="")
sys.stdout.flush()
model.eqTradeCapLo = Constraint(
    mTradeCapLo,
    rule=lambda model, t1, y: model.vTradeCap[t1, y] >= pTradeCapLo.get((t1, y)),
)
model.eqTradeCapFx = Constraint(
    mTradeCapFx,
    rule=lambda model, t1, y: model.vTradeCap[t1, y] == pTradeCapLo.get((t1, y)),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTradeCapUp(trade, year)$mTradeCapUp(trade, year)
if verbose2:
    print("eqTradeCapUp ", end="")
sys.stdout.flush()
model.eqTradeCapUp = Constraint(
    mTradeCapUp,
    rule=lambda model, t1, y: model.vTradeCap[t1, y] <= pTradeCapUp.get((t1, y)),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTradeNewCapLo(trade, year)$mTradeNewCapLo(trade, year)
if verbose2:
    print("eqTradeNewCapLo ", end="")
sys.stdout.flush()
model.eqTradeNewCapLo = Constraint(
    mTradeNewCapLo,
    rule=lambda model, t1, y: model.vTradeNewCap[t1, y]
    >= pTradeNewCapLo.get((t1, y)),
)
model.eqTradeNewCapFx = Constraint(
    mTradeNewCapFx,
    rule=lambda model, t1, y: model.vTradeNewCap[t1, y]
    == pTradeNewCapLo.get((t1, y)),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTradeNewCapUp(trade, year)$mTradeNewCapUp(trade, year)
if verbose2:
    print("eqTradeNewCapUp ", end="")
sys.stdout.flush()
model.eqTradeNewCapUp = Constraint(
    mTradeNewCapUp,
    rule=lambda model, t1, y: model.vTradeNewCap[t1, y]
    <= pTradeNewCapUp.get((t1, y)),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTradeInv(trade, region, year)$mTradeInv(trade, region, year)
if verbose2:
    print("eqTradeInv ", end="")
sys.stdout.flush()
model.eqTradeInv = Constraint(
    mTradeInv,
    rule=lambda model, t1, r, y: model.vTradeInv[t1, r, y]
    == pTradeInvcost.get((t1, r, y)) * model.vTradeNewCap[t1, y],
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTradeEac(trade, region, year)$mTradeEac(trade, region, year)
if verbose2:
    print("eqTradeEac ", end="")
sys.stdout.flush()
# [eac-fix] vintaged new-capacity form (pTradeEac applies to NEW capacity only);
# vTradeNewCap has no region index.
model.eqTradeEac = Constraint(
    mTradeEac,
    rule=lambda model, t1, r, y: model.vTradeEac[t1, r, y]
    == sum(
        pTradeEac.get((t1, r, yp)) * pPeriodLen.get((yp)) * model.vTradeNewCap[t1, yp]
        for yp in year
        if (
            (t1, yp) in mTradeNew
            and ordYear.get((y)) >= ordYear.get((yp))
            # [payback] see eqTechEac.
            and (
                (
                    pTradePayback.get((t1, r, yp)) > 0
                    and ordYear.get((y))
                    < pTradePayback.get((t1, r, yp)) + ordYear.get((yp))
                )
                or (
                    pTradePayback.get((t1, r, yp)) <= 0
                    and (
                        ordYear.get((y)) < pTradeOlife.get((t1)) + ordYear.get((yp))
                        or t1 in mTradeOlifeInf
                    )
                )
            )
        )
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTradeFixom(trade, region, year)$mTradeFixom(trade, region, year)
if verbose2:
    print("eqTradeFixom ", end="")
sys.stdout.flush()
model.eqTradeFixom = Constraint(
    mTradeFixom,
    rule=lambda model, t1, r, y: model.vTradeFixom[t1, r, y]
    == pTradeFixom.get((t1, r, y)) * model.vTradeCap[t1, y],
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTradeIrAInp(trade, comm, region, year, timeslice)$mvTradeIrAInp(trade, comm, region, year, timeslice)
if verbose2:
    print("eqTradeIrAInp ", end="")
sys.stdout.flush()
model.eqTradeIrAInp = Constraint(
    [(*k, wy) for k in mvTradeIrAInp for wy in wyear if (wy, k[3]) in mWyearYear],
    rule=lambda model, t1, c, r, y, s, wy: model.vTradeIrAInp[t1, c, r, y, s, wy]
    == sum(
        pTradeIrCsrc2Ainp.get((t1, c, r, dst, y, s))
        * sum(
            model.vTradeIr[t1, cp, r, dst, y, s, wy]
            for cp in comm
            if ((t1, cp) in mTradeComm and (t1, cp, r, dst, y, s) in mvTradeIr)
        )
        for dst in mTradeIrCsrc2Ainp_ix.get((t1, c, r, y, s), ())
    )
    + sum(
        pTradeIrCdst2Ainp.get((t1, c, src, r, y, s))
        * sum(
            model.vTradeIr[t1, cp, src, r, y, s, wy]
            for cp in comm
            if ((t1, cp) in mTradeComm and (t1, cp, src, r, y, s) in mvTradeIr)
        )
        for src in mTradeIrCdst2Ainp_ix.get((t1, c, r, y, s), ())
    )
    # capacity terms land in the region the row names, per year x share
    + pTimesliceShare.get((s)) * (
        (model.vTradeNewCap[t1, y] if (t1, y) in mTradeNew else 0) * pTradeNCap2AInp.get((t1, c, r, y, s))
        + (model.vTradePhaseOut[t1, y] if (t1, y) in mvTradePhaseOut else 0) * pTradePho2AInp.get((t1, c, r, y, s))
        + ((model.vTradeRetiredStock[t1, y] if (t1, y) in mvTradeRetiredStock else 0) + sum(model.vTradeRetiredNewCap[t1, yp, y] for yp in year if (t1, yp, y) in mvTradeRetiredNewCap)) * pTradeRet2AInp.get((t1, c, r, y, s))
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTradeIrAOut(trade, comm, region, year, timeslice)$mvTradeIrAOut(trade, comm, region, year, timeslice)
if verbose2:
    print("eqTradeIrAOut ", end="")
sys.stdout.flush()
model.eqTradeIrAOut = Constraint(
    [(*k, wy) for k in mvTradeIrAOut for wy in wyear if (wy, k[3]) in mWyearYear],
    rule=lambda model, t1, c, r, y, s, wy: model.vTradeIrAOut[t1, c, r, y, s, wy]
    == sum(
        pTradeIrCsrc2Aout.get((t1, c, r, dst, y, s))
        * sum(
            model.vTradeIr[t1, cp, r, dst, y, s, wy]
            for cp in comm
            if ((t1, cp) in mTradeComm and (t1, cp, r, dst, y, s) in mvTradeIr)
        )
        for dst in mTradeIrCsrc2Aout_ix.get((t1, c, r, y, s), ())
    )
    + sum(
        pTradeIrCdst2Aout.get((t1, c, src, r, y, s))
        * sum(
            model.vTradeIr[t1, cp, src, r, y, s, wy]
            for cp in comm
            if ((t1, cp) in mTradeComm and (t1, cp, src, r, y, s) in mvTradeIr)
        )
        for src in mTradeIrCdst2Aout_ix.get((t1, c, r, y, s), ())
    )
    # capacity terms land in the region the row names, per year x share
    + pTimesliceShare.get((s)) * (
        (model.vTradeNewCap[t1, y] if (t1, y) in mTradeNew else 0) * pTradeNCap2AOut.get((t1, c, r, y, s))
        + (model.vTradePhaseOut[t1, y] if (t1, y) in mvTradePhaseOut else 0) * pTradePho2AOut.get((t1, c, r, y, s))
        + ((model.vTradeRetiredStock[t1, y] if (t1, y) in mvTradeRetiredStock else 0) + sum(model.vTradeRetiredNewCap[t1, yp, y] for yp in year if (t1, yp, y) in mvTradeRetiredNewCap)) * pTradeRet2AOut.get((t1, c, r, y, s))
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTradeIrAInpTot(comm, region, year, timeslice)$mvTradeIrAInpTot(comm, region, year, timeslice)
if verbose2:
    print("eqTradeIrAInpTot ", end="")
sys.stdout.flush()
model.eqTradeIrAInpTot = Constraint(
    [(*k, wy) for k in mvTradeIrAInpTot for wy in wyear if (wy, k[2]) in mWyearYear],
    rule=lambda model, c, r, y, s, wy: model.vTradeIrAInpTot[c, r, y, s, wy]
    == sum(
        pTimesliceAgg.get((y, s, sp)) * model.vTradeIrAInp[t1, c, r, y, sp, wy]
        for t1 in trade
        for sp in timeslice
        if ((c, s, sp) in mCommTimesliceOrParent and (t1, c, r, y, sp) in mvTradeIrAInp)
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTradeIrAOutTot(comm, region, year, timeslice)$mvTradeIrAOutTot(comm, region, year, timeslice)
if verbose2:
    print("eqTradeIrAOutTot ", end="")
sys.stdout.flush()
model.eqTradeIrAOutTot = Constraint(
    [(*k, wy) for k in mvTradeIrAOutTot for wy in wyear if (wy, k[2]) in mWyearYear],
    rule=lambda model, c, r, y, s, wy: model.vTradeIrAOutTot[c, r, y, s, wy]
    == sum(
        pTimesliceAgg.get((y, s, sp)) * model.vTradeIrAOut[t1, c, r, y, sp, wy]
        for t1 in trade
        for sp in timeslice
        if ((c, s, sp) in mCommTimesliceOrParent and (t1, c, r, y, sp) in mvTradeIrAOut)
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqBalLo(comm, region, year, timeslice)$meqBalLo(comm, region, year, timeslice)
if verbose2:
    print("eqBalLo ", end="")
sys.stdout.flush()
model.eqBalLo = Constraint(
    [(*k, wy) for k in meqBalLo for wy in wyear if (wy, k[2]) in mWyearYear], rule=lambda model, c, r, y, s, wy: model.vBalance[c, r, y, s, wy] >= 0
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqBalUp(comm, region, year, timeslice)$meqBalUp(comm, region, year, timeslice)
if verbose2:
    print("eqBalUp ", end="")
sys.stdout.flush()
model.eqBalUp = Constraint(
    [(*k, wy) for k in meqBalUp for wy in wyear if (wy, k[2]) in mWyearYear], rule=lambda model, c, r, y, s, wy: model.vBalance[c, r, y, s, wy] <= 0
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqBalFx(comm, region, year, timeslice)$meqBalFx(comm, region, year, timeslice)
if verbose2:
    print("eqBalFx ", end="")
sys.stdout.flush()
model.eqBalFx = Constraint(
    [(*k, wy) for k in meqBalFx for wy in wyear if (wy, k[2]) in mWyearYear], rule=lambda model, c, r, y, s, wy: model.vBalance[c, r, y, s, wy] == 0
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqBal(comm, region, year, timeslice)$mvBalance(comm, region, year, timeslice)
if verbose2:
    print("eqBal ", end="")
sys.stdout.flush()
model.eqBal = Constraint(
    [(*k, wy) for k in mvBalance for wy in wyear if (wy, k[2]) in mWyearYear],
    rule=lambda model, c, r, y, s, wy: model.vBalance[c, r, y, s, wy]
    == (model.vOutTot[c, r, y, s, wy] if (c, r, y, s) in mvOutTot else 0)
    - (model.vInpTot[c, r, y, s, wy] if (c, r, y, s) in mvInpTot else 0),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# [agg-rewrite] eqBalanceRY/vBalanceRY retired (dead reporting)
# eqOutTot(comm, region, year, timeslice)$mvOutTot(comm, region, year, timeslice)
if verbose2:
    print("eqOutTot ", end="")
sys.stdout.flush()
model.eqOutTot = Constraint(
    [(*k, wy) for k in mvOutTot for wy in wyear if (wy, k[2]) in mWyearYear],
    rule=lambda model, c, r, y, s, wy: model.vOutTot[c, r, y, s, wy]
    == (model.vDummyImport[c, r, y, s, wy] if (c, r, y, s) in mDummyImport else 0)
    + (model.vSupOutTot[c, r, y, s, wy] if (c, r, y, s) in mSupOutTot else 0)
    + (model.vEmsFuelTot[c, r, y, s, wy] if (c, r, y, s) in mEmsFuelTot else 0)
    + (model.vAggOutTot[c, r, y, s, wy] if (c, r, y, s) in mAggOut else 0)
    + (model.vTechOutTot[c, r, y, s, wy] if (c, r, y, s) in mTechOutTot else 0)
    + (model.vStorageOutTot[c, r, y, s, wy] if (c, r, y, s) in mStorageOutTot else 0)
    + (model.vImportTot[c, r, y, s, wy] if (c, r, y, s) in mImport else 0)
    + (model.vTradeIrAOutTot[c, r, y, s, wy] if (c, r, y, s) in mvTradeIrAOutTot else 0)
    # [agg-rewrite] up-aggregation of immediately-finer children (replaces vOut2Lo)
    + sum(
        pTimesliceAgg.get((y, s, sp)) * model.vOutTot[c, r, y, sp, wy]
        for sp in mTimesliceFamily_ix.get(s, ())
        if (c, r, y, sp) in mvOutTot
    )
    # [nested-regions] up-aggregation of the immediately-finer region level.
    # Plain sum: regional quantities are extensive, unlike the intensive
    # timeslice values above.
    + sum(
        model.vOutTot[c, rp, y, s, wy]
        for rp in mRegionFamily_ix.get(r, ())
        if (c, rp, y, s) in mvOutTot and (c, s) in mCommTimeslice
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# [agg-rewrite] eqOutTotRY/vOutTotRY retired (dead reporting)
# [agg-rewrite] eqOut2Lo removed: replaced by up-aggregation in eqOutTot
# (vOut2Lo retired). Mirrors GLPK.
# eqInpTot(comm, region, year, timeslice)$mvInpTot(comm, region, year, timeslice)
if verbose2:
    print("eqInpTot ", end="")
sys.stdout.flush()
model.eqInpTot = Constraint(
    [(*k, wy) for k in mvInpTot for wy in wyear if (wy, k[2]) in mWyearYear],
    rule=lambda model, c, r, y, s, wy: model.vInpTot[c, r, y, s, wy]
    == (model.vDemInp[c, r, y, s, wy] if (c, r, y, s) in mvDemInp else 0)
    + (model.vDummyExport[c, r, y, s, wy] if (c, r, y, s) in mDummyExport else 0)
    + (model.vTechInpTot[c, r, y, s, wy] if (c, r, y, s) in mTechInpTot else 0)
    + (model.vStorageInpTot[c, r, y, s, wy] if (c, r, y, s) in mStorageInpTot else 0)
    + (model.vExportTot[c, r, y, s, wy] if (c, r, y, s) in mExport else 0)
    + (model.vTradeIrAInpTot[c, r, y, s, wy] if (c, r, y, s) in mvTradeIrAInpTot else 0)
    # [agg-rewrite] up-aggregation of immediately-finer children (replaces vInp2Lo)
    + sum(
        pTimesliceAgg.get((y, s, sp)) * model.vInpTot[c, r, y, sp, wy]
        for sp in mTimesliceFamily_ix.get(s, ())
        if (c, r, y, sp) in mvInpTot
    )
    # [nested-regions] up-aggregation of the immediately-finer region level.
    # Plain sum: regional quantities are extensive, unlike the intensive
    # timeslice values above.
    + sum(
        model.vInpTot[c, rp, y, s, wy]
        for rp in mRegionFamily_ix.get(r, ())
        if (c, rp, y, s) in mvInpTot and (c, s) in mCommTimeslice
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# [agg-rewrite] eqInpTotRY/vInpTotRY retired (dead reporting)
# [agg-rewrite] eqInp2Lo removed: replaced by up-aggregation in eqInpTot
# (vInp2Lo retired). Mirrors GLPK.
# eqSupOutTot(comm, region, year, timeslice)$mSupOutTot(comm, region, year, timeslice)
if verbose2:
    print("eqSupOutTot ", end="")
sys.stdout.flush()
# `vSupOut` is declared over `mSupAva`, which carries the REGION. Gating this
# sum on `mSupComm` alone indexes a region-restricted supply outside its own
# domain: harmless in GLPK/GAMS (full-cube declarations, presolved away) and a
# hard KeyError in Julia/Pyomo, which declare variables over their maps.
model.eqSupOutTot = Constraint(
    [(*k, wy) for k in mSupOutTot for wy in wyear if (wy, k[2]) in mWyearYear],
    rule=lambda model, c, r, y, s, wy: model.vSupOutTot[c, r, y, s, wy]
    == sum(
        model.vSupOut[s1, c, r, y, s, wy]
        for s1 in sup
        if ((s1, c) in mSupComm and (s1, c, r, y, s) in mSupAva)
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTechInpTot(comm, region, year, timeslice)$mTechInpTot(comm, region, year, timeslice)
if verbose2:
    print("eqTechInpTot ", end="")
sys.stdout.flush()
model.eqTechInpTot = Constraint(
    [(*k, wy) for k in mTechInpTot for wy in wyear if (wy, k[2]) in mWyearYear],
    rule=lambda model, c, r, y, s, wy: model.vTechInpTot[c, r, y, s, wy]
    == sum(
        (model.vTechInp[t, c, r, y, s, wy] if (t, c, r, y, s) in mvTechInp else 0)
        for t in mTechInpCommSameTimeslice_ix.get(c, ())
    )
    + sum(
        sum(
            pTimesliceAgg.get((y, s, sp))
            * (model.vTechInp[t, c, r, y, sp, wy] if (t, c, r, y, sp) in mvTechInp else 0)
            for sp in mTechInpCommAggTimeslice_ix.get((t, c, s), ())
        )
        for t in mTechInpCommAgg_ix.get(c, ())
    )
    + sum(
        (model.vTechAInp[t, c, r, y, s, wy] if (t, c, r, y, s) in mvTechAInp else 0)
        for t in mTechAInpCommSameTimeslice_ix.get(c, ())
    )
    + sum(
        sum(
            pTimesliceAgg.get((y, s, sp))
            * (model.vTechAInp[t, c, r, y, sp, wy] if (t, c, r, y, sp) in mvTechAInp else 0)
            for sp in mTechAInpCommAggTimeslice_ix.get((t, c, s), ())
        )
        for t in mTechAInpCommAgg_ix.get(c, ())
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTechOutTot(comm, region, year, timeslice)$mTechOutTot(comm, region, year, timeslice)
if verbose2:
    print("eqTechOutTot ", end="")
sys.stdout.flush()
model.eqTechOutTot = Constraint(
    [(*k, wy) for k in mTechOutTot for wy in wyear if (wy, k[2]) in mWyearYear],
    rule=lambda model, c, r, y, s, wy: model.vTechOutTot[c, r, y, s, wy]
    == sum(
        (model.vTechOut[t, c, r, y, s, wy] if (t, c, r, y, s) in mvTechOut else 0)
        for t in mTechOutCommSameTimeslice_ix.get(c, ())
    )
    + sum(
        sum(
            pTimesliceAgg.get((y, s, sp))
            * (model.vTechOut[t, c, r, y, sp, wy] if (t, c, r, y, sp) in mvTechOut else 0)
            for sp in mTechOutCommAggTimeslice_ix.get((t, c, s), ())
        )
        for t in mTechOutCommAgg_ix.get(c, ())
    )
    + sum(
        (model.vTechAOut[t, c, r, y, s, wy] if (t, c, r, y, s) in mvTechAOut else 0)
        for t in mTechAOutCommSameTimeslice_ix.get(c, ())
    )
    + sum(
        sum(
            pTimesliceAgg.get((y, s, sp))
            * (model.vTechAOut[t, c, r, y, sp, wy] if (t, c, r, y, sp) in mvTechAOut else 0)
            for sp in mTechAOutCommAggTimeslice_ix.get((t, c, s), ())
        )
        for t in mTechAOutCommAgg_ix.get(c, ())
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# [agg-rewrite] eqTechOutRY/vTechOutRY retired (dead reporting)
# eqStorageInpTot(comm, region, year, timeslice)$mStorageInpTot(comm, region, year, timeslice)
if verbose2:
    print("eqStorageInpTot ", end="")
sys.stdout.flush()
model.eqStorageInpTot = Constraint(
    [(*k, wy) for k in mStorageInpTot for wy in wyear if (wy, k[2]) in mWyearYear],
    rule=lambda model, c, r, y, s, wy: model.vStorageInpTot[c, r, y, s, wy]
    == sum(
        (model.vStorageInp[st1, c, r, y, s, wy] if (st1, c, r, y, s) in mvStorageInp else 0)
        for st1 in mStorageInpCommSameTimeslice_ix.get(c, ())
    )
    + sum(
        sum(
            pTimesliceAgg.get((y, s, sp))
            * (model.vStorageInp[st1, c, r, y, sp, wy] if (st1, c, r, y, sp) in mvStorageInp else 0)
            for sp in mStorageInpCommAggTimeslice_ix.get((st1, c, s), ())
        )
        for st1 in mStorageInpCommAgg_ix.get(c, ())
    )
    + sum(
        (model.vStorageAInp[st1, c, r, y, s, wy] if (st1, c, r, y, s) in mvStorageAInp else 0)
        for st1 in mStorageAInpCommSameTimeslice_ix.get(c, ())
    )
    + sum(
        sum(
            pTimesliceAgg.get((y, s, sp))
            * (model.vStorageAInp[st1, c, r, y, sp, wy] if (st1, c, r, y, sp) in mvStorageAInp else 0)
            for sp in mStorageAInpCommAggTimeslice_ix.get((st1, c, s), ())
        )
        for st1 in mStorageAInpCommAgg_ix.get(c, ())
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqStorageOutTot(comm, region, year, timeslice)$mStorageOutTot(comm, region, year, timeslice)
if verbose2:
    print("eqStorageOutTot ", end="")
sys.stdout.flush()
model.eqStorageOutTot = Constraint(
    [(*k, wy) for k in mStorageOutTot for wy in wyear if (wy, k[2]) in mWyearYear],
    rule=lambda model, c, r, y, s, wy: model.vStorageOutTot[c, r, y, s, wy]
    == sum(
        (model.vStorageOut[st1, c, r, y, s, wy] if (st1, c, r, y, s) in mvStorageOut else 0)
        for st1 in mStorageOutCommSameTimeslice_ix.get(c, ())
    )
    + sum(
        sum(
            pTimesliceAgg.get((y, s, sp))
            * (model.vStorageOut[st1, c, r, y, sp, wy] if (st1, c, r, y, sp) in mvStorageOut else 0)
            for sp in mStorageOutCommAggTimeslice_ix.get((st1, c, s), ())
        )
        for st1 in mStorageOutCommAgg_ix.get(c, ())
    )
    + sum(
        (model.vStorageAOut[st1, c, r, y, s, wy] if (st1, c, r, y, s) in mvStorageAOut else 0)
        for st1 in mStorageAOutCommSameTimeslice_ix.get(c, ())
    )
    + sum(
        sum(
            pTimesliceAgg.get((y, s, sp))
            * (model.vStorageAOut[st1, c, r, y, sp, wy] if (st1, c, r, y, sp) in mvStorageAOut else 0)
            for sp in mStorageAOutCommAggTimeslice_ix.get((st1, c, s), ())
        )
        for st1 in mStorageAOutCommAgg_ix.get(c, ())
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqDummyImportCost(comm, region, year)$mDummyImportCost(comm, region, year)
if verbose2:
    print("eqDummyImportCost ", end="")
sys.stdout.flush()
model.eqDummyImportCost = Constraint(
    mDummyImportCost,
    rule=lambda model, c, r, y: model.vDummyImportCost[c, r, y]
    == sum(
        pTimesliceWeight.get((y, s))
        * pDummyImportCost.get((c, r, y, s))
        * (sum(pWyearWeight.get((wy, y)) * model.vDummyImport[c, r, y, s, wy] for wy in wyear if (wy, y) in mWyearYear) if (c, r, y, s) in mDummyImport else 0)
        for s in mDummyImport_ix.get((c, r, y), ())
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqDummyExportCost(comm, region, year)$mDummyExportCost(comm, region, year)
if verbose2:
    print("eqDummyExportCost ", end="")
sys.stdout.flush()
model.eqDummyExportCost = Constraint(
    mDummyExportCost,
    rule=lambda model, c, r, y: model.vDummyExportCost[c, r, y]
    == sum(
        pTimesliceWeight.get((y, s))
        * pDummyExportCost.get((c, r, y, s))
        * (sum(pWyearWeight.get((wy, y)) * model.vDummyExport[c, r, y, s, wy] for wy in wyear if (wy, y) in mWyearYear) if (c, r, y, s) in mDummyExport else 0)
        for s in mDummyExport_ix.get((c, r, y), ())
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqTaxCost(levy, region, year)$mTaxCost(levy, region, year)
if verbose2:
    print("eqTaxCost ", end="")
sys.stdout.flush()
model.eqTaxCost = Constraint(
    mTaxCost,
    rule=lambda model, lv, r, y: model.vTaxCost[lv, r, y]
    == sum(
        pTaxCostOut.get((lv, c, r, y, s))
        * pTimesliceWeight.get((y, s))
        * sum(pWyearWeight.get((wy, y)) * model.vOutTot[c, r, y, s, wy] for wy in wyear if (wy, y) in mWyearYear)
        for c in comm
        for s in timeslice
        if ((c, r, y, s) in mvOutTot and (c, s) in mCommTimeslice and pTaxCostOut.get((lv, c, r, y, s)) != 0)
    )
    + sum(
        pTaxCostInp.get((lv, c, r, y, s))
        * pTimesliceWeight.get((y, s))
        * sum(pWyearWeight.get((wy, y)) * model.vInpTot[c, r, y, s, wy] for wy in wyear if (wy, y) in mWyearYear)
        for c in comm
        for s in timeslice
        if ((c, r, y, s) in mvInpTot and (c, s) in mCommTimeslice and pTaxCostInp.get((lv, c, r, y, s)) != 0)
    )
    + sum(
        pTaxCostBal.get((lv, c, r, y, s))
        * pTimesliceWeight.get((y, s))
        * sum(pWyearWeight.get((wy, y)) * model.vBalance[c, r, y, s, wy] for wy in wyear if (wy, y) in mWyearYear)
        for c in comm
        for s in timeslice
        if ((c, r, y, s) in mvBalance and (c, s) in mCommTimeslice and pTaxCostBal.get((lv, c, r, y, s)) != 0)
    )
    + sum(
        pTaxProcAct.get((lv, t, r, y, s))
        * pTimesliceWeight.get((y, s))
        * sum(pWyearWeight.get((wy, y)) * model.vTechAct[t, r, y, s, wy] for wy in wyear if (wy, y) in mWyearYear)
        for t in tech
        for s in timeslice
        if ((t, r, y, s) in mvTechAct and pTaxProcAct.get((lv, t, r, y, s)) != 0)
    )
    + sum(
        pTaxProcInp.get((lv, t, c, r, y, s))
        * pTimesliceWeight.get((y, s))
        * sum(pWyearWeight.get((wy, y)) * model.vTechInp[t, c, r, y, s, wy] for wy in wyear if (wy, y) in mWyearYear)
        for t in tech
        for c in comm
        for s in timeslice
        if ((t, c, r, y, s) in mvTechInp and pTaxProcInp.get((lv, t, c, r, y, s)) != 0)
    )
    + sum(
        pTaxProcOut.get((lv, t, c, r, y, s))
        * pTimesliceWeight.get((y, s))
        * sum(pWyearWeight.get((wy, y)) * model.vTechOut[t, c, r, y, s, wy] for wy in wyear if (wy, y) in mWyearYear)
        for t in tech
        for c in comm
        for s in timeslice
        if ((t, c, r, y, s) in mvTechOut and pTaxProcOut.get((lv, t, c, r, y, s)) != 0)
    )
    + sum(
        pTaxProcCap.get((lv, t, r, y))
        * model.vTechCap[t, r, y]
        for t in tech
        if ((t, r, y) in mTechSpan and pTaxProcCap.get((lv, t, r, y)) != 0)
    )
    + sum(
        pTaxProcNcap.get((lv, t, r, y))
        * model.vTechNewCap[t, r, y]
        for t in tech
        if ((t, r, y) in mTechNew and pTaxProcNcap.get((lv, t, r, y)) != 0)
    )
    + sum(
        pTaxProcCap.get((lv, t1, r, y))
        * model.vTradeCap[t1, y]
        for t1 in trade
        if ((t1, y) in mTradeSpan and pTaxProcCap.get((lv, t1, r, y)) != 0)
    )
    + sum(
        pTaxProcNcap.get((lv, t1, r, y))
        * model.vTradeNewCap[t1, y]
        for t1 in trade
        if ((t1, y) in mTradeNew and pTaxProcNcap.get((lv, t1, r, y)) != 0)
    )
    + sum(
        pTaxProcInp.get((lv, st1, c, r, y, s))
        * pTimesliceWeight.get((y, s))
        * sum(pWyearWeight.get((wy, y)) * model.vStorageInp[st1, c, r, y, s, wy] for wy in wyear if (wy, y) in mWyearYear)
        for st1 in stg
        for c in comm
        for s in timeslice
        if ((st1, c) in mStorageInpComm and (c, s) in mCommTimeslice and pTaxProcInp.get((lv, st1, c, r, y, s)) != 0)
    )
    + sum(
        pTaxProcOut.get((lv, st1, c, r, y, s))
        * pTimesliceWeight.get((y, s))
        * sum(pWyearWeight.get((wy, y)) * model.vStorageOut[st1, c, r, y, s, wy] for wy in wyear if (wy, y) in mWyearYear)
        for st1 in stg
        for c in comm
        for s in timeslice
        if ((st1, c) in mStorageOutComm and (c, s) in mCommTimeslice and pTaxProcOut.get((lv, st1, c, r, y, s)) != 0)
    )
    + sum(
        pTaxProcCap.get((lv, st1, r, y))
        * model.vStorageStgCap[st1, r, y]
        for st1 in stg
        if ((st1, r, y) in mStorageStgCap and pTaxProcCap.get((lv, st1, r, y)) != 0)
    )
    + sum(
        pTaxProcNcap.get((lv, st1, r, y))
        * model.vStorageStgNewCap[st1, r, y]
        for st1 in stg
        if ((st1, r, y) in mStorageStgNew and pTaxProcNcap.get((lv, st1, r, y)) != 0)
    )
    + sum(
        pTaxProcInpCap.get((lv, st1, r, y))
        * model.vStorageInpCap[st1, r, y]
        for st1 in stg
        if ((st1, r, y) in mStorageInpCap and pTaxProcInpCap.get((lv, st1, r, y)) != 0)
    )
    + sum(
        pTaxProcInpNcap.get((lv, st1, r, y))
        * model.vStorageInpNewCap[st1, r, y]
        for st1 in stg
        if ((st1, r, y) in mStorageInpNew and pTaxProcInpNcap.get((lv, st1, r, y)) != 0)
    )
    + sum(
        pTaxProcOutCap.get((lv, st1, r, y))
        * model.vStorageOutCap[st1, r, y]
        for st1 in stg
        if ((st1, r, y) in mStorageOutCap and pTaxProcOutCap.get((lv, st1, r, y)) != 0)
    )
    + sum(
        pTaxProcOutNcap.get((lv, st1, r, y))
        * model.vStorageOutNewCap[st1, r, y]
        for st1 in stg
        if ((st1, r, y) in mStorageOutNew and pTaxProcOutNcap.get((lv, st1, r, y)) != 0)
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqSubsCost(levy, region, year)$mSubCost(levy, region, year)
if verbose2:
    print("eqSubsCost ", end="")
sys.stdout.flush()
model.eqSubsCost = Constraint(
    mSubCost,
    rule=lambda model, lv, r, y: model.vSubsCost[lv, r, y]
    == -sum(
        pSubCostOut.get((lv, c, r, y, s))
        * pTimesliceWeight.get((y, s))
        * sum(pWyearWeight.get((wy, y)) * model.vOutTot[c, r, y, s, wy] for wy in wyear if (wy, y) in mWyearYear)
        for c in comm
        for s in timeslice
        if ((c, r, y, s) in mvOutTot and (c, s) in mCommTimeslice and pSubCostOut.get((lv, c, r, y, s)) != 0)
    )
    - sum(
        pSubCostInp.get((lv, c, r, y, s))
        * pTimesliceWeight.get((y, s))
        * sum(pWyearWeight.get((wy, y)) * model.vInpTot[c, r, y, s, wy] for wy in wyear if (wy, y) in mWyearYear)
        for c in comm
        for s in timeslice
        if ((c, r, y, s) in mvInpTot and (c, s) in mCommTimeslice and pSubCostInp.get((lv, c, r, y, s)) != 0)
    )
    - sum(
        pSubCostBal.get((lv, c, r, y, s))
        * pTimesliceWeight.get((y, s))
        * sum(pWyearWeight.get((wy, y)) * model.vBalance[c, r, y, s, wy] for wy in wyear if (wy, y) in mWyearYear)
        for c in comm
        for s in timeslice
        if ((c, r, y, s) in mvBalance and (c, s) in mCommTimeslice and pSubCostBal.get((lv, c, r, y, s)) != 0)
    )
    - sum(
        pSubProcAct.get((lv, t, r, y, s))
        * pTimesliceWeight.get((y, s))
        * sum(pWyearWeight.get((wy, y)) * model.vTechAct[t, r, y, s, wy] for wy in wyear if (wy, y) in mWyearYear)
        for t in tech
        for s in timeslice
        if ((t, r, y, s) in mvTechAct and pSubProcAct.get((lv, t, r, y, s)) != 0)
    )
    - sum(
        pSubProcInp.get((lv, t, c, r, y, s))
        * pTimesliceWeight.get((y, s))
        * sum(pWyearWeight.get((wy, y)) * model.vTechInp[t, c, r, y, s, wy] for wy in wyear if (wy, y) in mWyearYear)
        for t in tech
        for c in comm
        for s in timeslice
        if ((t, c, r, y, s) in mvTechInp and pSubProcInp.get((lv, t, c, r, y, s)) != 0)
    )
    - sum(
        pSubProcOut.get((lv, t, c, r, y, s))
        * pTimesliceWeight.get((y, s))
        * sum(pWyearWeight.get((wy, y)) * model.vTechOut[t, c, r, y, s, wy] for wy in wyear if (wy, y) in mWyearYear)
        for t in tech
        for c in comm
        for s in timeslice
        if ((t, c, r, y, s) in mvTechOut and pSubProcOut.get((lv, t, c, r, y, s)) != 0)
    )
    - sum(
        pSubProcCap.get((lv, t, r, y))
        * model.vTechCap[t, r, y]
        for t in tech
        if ((t, r, y) in mTechSpan and pSubProcCap.get((lv, t, r, y)) != 0)
    )
    - sum(
        pSubProcNcap.get((lv, t, r, y))
        * model.vTechNewCap[t, r, y]
        for t in tech
        if ((t, r, y) in mTechNew and pSubProcNcap.get((lv, t, r, y)) != 0)
    )
    - sum(
        pSubProcCap.get((lv, t1, r, y))
        * model.vTradeCap[t1, y]
        for t1 in trade
        if ((t1, y) in mTradeSpan and pSubProcCap.get((lv, t1, r, y)) != 0)
    )
    - sum(
        pSubProcNcap.get((lv, t1, r, y))
        * model.vTradeNewCap[t1, y]
        for t1 in trade
        if ((t1, y) in mTradeNew and pSubProcNcap.get((lv, t1, r, y)) != 0)
    )
    - sum(
        pSubProcInp.get((lv, st1, c, r, y, s))
        * pTimesliceWeight.get((y, s))
        * sum(pWyearWeight.get((wy, y)) * model.vStorageInp[st1, c, r, y, s, wy] for wy in wyear if (wy, y) in mWyearYear)
        for st1 in stg
        for c in comm
        for s in timeslice
        if ((st1, c) in mStorageInpComm and (c, s) in mCommTimeslice and pSubProcInp.get((lv, st1, c, r, y, s)) != 0)
    )
    - sum(
        pSubProcOut.get((lv, st1, c, r, y, s))
        * pTimesliceWeight.get((y, s))
        * sum(pWyearWeight.get((wy, y)) * model.vStorageOut[st1, c, r, y, s, wy] for wy in wyear if (wy, y) in mWyearYear)
        for st1 in stg
        for c in comm
        for s in timeslice
        if ((st1, c) in mStorageOutComm and (c, s) in mCommTimeslice and pSubProcOut.get((lv, st1, c, r, y, s)) != 0)
    )
    - sum(
        pSubProcCap.get((lv, st1, r, y))
        * model.vStorageStgCap[st1, r, y]
        for st1 in stg
        if ((st1, r, y) in mStorageStgCap and pSubProcCap.get((lv, st1, r, y)) != 0)
    )
    - sum(
        pSubProcNcap.get((lv, st1, r, y))
        * model.vStorageStgNewCap[st1, r, y]
        for st1 in stg
        if ((st1, r, y) in mStorageStgNew and pSubProcNcap.get((lv, st1, r, y)) != 0)
    )
    - sum(
        pSubProcInpCap.get((lv, st1, r, y))
        * model.vStorageInpCap[st1, r, y]
        for st1 in stg
        if ((st1, r, y) in mStorageInpCap and pSubProcInpCap.get((lv, st1, r, y)) != 0)
    )
    - sum(
        pSubProcInpNcap.get((lv, st1, r, y))
        * model.vStorageInpNewCap[st1, r, y]
        for st1 in stg
        if ((st1, r, y) in mStorageInpNew and pSubProcInpNcap.get((lv, st1, r, y)) != 0)
    )
    - sum(
        pSubProcOutCap.get((lv, st1, r, y))
        * model.vStorageOutCap[st1, r, y]
        for st1 in stg
        if ((st1, r, y) in mStorageOutCap and pSubProcOutCap.get((lv, st1, r, y)) != 0)
    )
    - sum(
        pSubProcOutNcap.get((lv, st1, r, y))
        * model.vStorageOutNewCap[st1, r, y]
        for st1 in stg
        if ((st1, r, y) in mStorageOutNew and pSubProcOutNcap.get((lv, st1, r, y)) != 0)
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqCost(region, year)$mvTotalCost(region, year)
if verbose2:
    print("eqCost ", end="")
sys.stdout.flush()
model.eqCost = Constraint(
    mvTotalCost,
    rule=lambda model, r, y: model.vTotalCost[r, y]
    == +sum(
        (model.vSupCost[s1, r, y] if (s1, r, y) in mvSupCost else 0)
        for s1 in mvSupCost_ix.get((r, y), ())
    )
    + sum(
        (model.vTechEac[t, r, y] if (t, r, y) in mTechEac else 0)
        for t in mTechEac_ix.get((r, y), ())
    )
    + sum(
        (model.vTechRetCost[t, r, y] if (t, r, y) in mTechRetCost else 0)
        for t in mTechRetCost_ix.get((r, y), ())
    )
    + sum(
        (model.vStorageRetCost[st1, r, y] if (st1, r, y) in mStorageRetCost else 0)
        for st1 in mStorageRetCost_ix.get((r, y), ())
    )
    + sum(
        (model.vTradeRetCost[t1, r, y] if (t1, r, y) in mTradeRetCost else 0)
        for t1 in mTradeRetCost_ix.get((r, y), ())
    )
    + sum(
        (model.vTechFixom[t, r, y] if (t, r, y) in mTechFixom else 0)
        for t in mTechFixom_ix.get((r, y), ())
    )
    + sum(
        (model.vTechVarom[t, r, y] if (t, r, y) in mTechVarom else 0)
        for t in mTechVarom_ix.get((r, y), ())
    )
    + sum(
        (model.vStorageEac[st1, r, y] if (st1, r, y) in mStorageEac else 0)
        for st1 in mStorageEac_ix.get((r, y), ())
    )
    + sum(
        (model.vStorageFixom[st1, r, y] if (st1, r, y) in mStorageFixom else 0)
        for st1 in mStorageFixom_ix.get((r, y), ())
    )
    + sum(
        (model.vStorageVarom[st1, r, y] if (st1, r, y) in mStorageVarom else 0)
        for st1 in mStorageVarom_ix.get((r, y), ())
    )
    + sum(
        (model.vStorageShortCost[st1, r, y] if (st1, r, y) in mStorageShortCost else 0)
        for st1 in mStorageShortCost_ix.get((r, y), ())
    )
    + sum(
        (model.vImportRowCost[i, r, y] if (i, r, y) in mImportRowCost else 0)
        for i in mImportRowCost_ix.get((r, y), ())
    )
    + sum(
        (model.vExportRowCost[e, r, y] if (e, r, y) in mExportRowCost else 0)
        for e in mExportRowCost_ix.get((r, y), ())
    )
    + sum(
        (model.vTradeEac[t1, r, y] if (t1, r, y) in mTradeEac else 0)
        for t1 in mTradeEac_ix.get((r, y), ())
    )
    + sum(
        (model.vTradeFixom[t1, r, y] if (t1, r, y) in mTradeFixom else 0)
        for t1 in mTradeFixom_ix.get((r, y), ())
    )
    + sum(
        (model.vImportIrCost[t1, r, y] if (t1, r, y) in mImportIrCost else 0)
        for t1 in mImportIrCost_ix.get((r, y), ())
    )
    + sum(
        (model.vExportIrCost[t1, r, y] if (t1, r, y) in mExportIrCost else 0)
        for t1 in mExportIrCost_ix.get((r, y), ())
    )
    + sum(
        (model.vTaxCost[lv, r, y] if (lv, r, y) in mTaxCost else 0)
        for lv in mTaxCost_ix.get((r, y), ())
    )
    + sum(
        (model.vSubsCost[lv, r, y] if (lv, r, y) in mSubCost else 0)
        for lv in mSubCost_ix.get((r, y), ())
    )
    + (model.vTotalUserCosts[r, y] if (r, y) in mvTotalUserCosts else 0)
    + sum(
        (model.vDummyImportCost[c, r, y] if (c, r, y) in mDummyImportCost else 0)
        for c in mDummyImportCost_ix.get((r, y), ())
    )
    + sum(
        (model.vDummyExportCost[c, r, y] if (c, r, y) in mDummyExportCost else 0)
        for c in mDummyExportCost_ix.get((r, y), ())
    ),
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
# eqObjective
if verbose2:
    print("eqObjective ", end="")
sys.stdout.flush()
model.eqObjective = Constraint(
    rule=lambda model: model.vObjective
    == sum(
        model.vTotalCost[r, y] * pPeriodLen.get((y)) * pDiscountFactor.get((r, y))
        * pObjWeight.get((r, y))
        for r in region
        for y in mvTotalCost_ix.get(r, ())
    )
)
if verbose2:
    print(
        datetime.datetime.now().strftime("%H:%M:%S"),
        " (",
        round(time.time() - seconds, 2),
        " s)",
        sep="",
    )
model.obj = Objective(rule=lambda model: model.vObjective, sense=minimize)
exec(open("inc3.py").read())
model.fornontriv = Var(domain=pyo.NonNegativeReals)
model.eqnontriv = Constraint(rule=lambda model: model.fornontriv == 0)
exec(open("inc_constraints.py").read())
exec(open("inc_costs.py").read())
exec(open("inc_solver.py").read())
# opt = SolverFactory('cplex');
try:
    exec(open("inc4.py").read())
except SystemExit as _exc:
    # A preset may stop here rather than solve -- writing a matrix, for
    # instance. Flush the log it has written so far (SystemExit would discard
    # the buffer) and skip teardown for the reason given at the end of the file.
    flog.flush()
    sys.stdout.flush()
    sys.stderr.flush()
    os._exit(_exc.code if isinstance(_exc.code, int) else 0)
flog.write('"solver",,"' + str(datetime.datetime.now().strftime("%H:%M:%S")) + '"\n')
say("solving... ")
if log_file and log_option:
    opt.options[log_option] = log_file
    slv = opt.solve(model, tee=True)
elif log_file:
    slv = opt.solve(model, tee=True, logfile=log_file)
else:
    slv = opt.solve(model, tee=True)
say(
    "done "
    + str(datetime.datetime.now().strftime("%H:%M:%S"))
    + " ("
    + str(round(time.time() - seconds, 2))
    + " s)"
)
flog.write(
    '"solution status",'
    + str((slv.solver.status == SolverStatus.ok) * 1)
    + ',"'
    + str(datetime.datetime.now().strftime("%H:%M:%S"))
    + '"\n'
)
flog.write(
    '"export results",,"' + str(datetime.datetime.now().strftime("%H:%M:%S")) + '"\n'
)
exec(open("inc5.py").read())
exec(open("output.py").read())
flog.write('"done",,"' + str(datetime.datetime.now().strftime("%H:%M:%S")) + '"\n')
flog.close()
# Every file this script produces is written and closed above. Interpreter
# teardown would now walk the whole model to free memory the process is about to
# return to the OS regardless, which costs minutes at full-year scale and
# changes nothing on disk.
sys.stdout.flush()
sys.stderr.flush()
os._exit(0)
