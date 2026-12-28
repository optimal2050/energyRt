# energyRt 0.71
# Energy Systems Modeling Toolbox for R
# https://energyRt.org

printf "parameter,value,time\n" > "output/log.csv";
printf  '"model language",glpk,"%s"\n', time2str(gmtime(), "%Y-%m-%d %M:%H:S %TZ") >> "output/log.csv";
printf  '"model definition",,"%s"\n', time2str(gmtime(), "%Y-%m-%d %M:%H:S %TZ") >> "output/log.csv";
set comm;
set region;
set year;
set timeslice;
set process;
set sup;
set dem;
set tech;
set stg;
set trade;
set expp;
set imp;
set group;
set weather;
set levy;
set tier;
set wyear;
# groups of processes and commodities, by the members of their scales; filled on
# request, interpolate_model(group_sets = ), and read by no equation
set progroup default {};
set commgroup default {};
set FORIF;



set mCommReg dimen 2;
set mSameRegion dimen 2;
set mSameTimeslice dimen 2;
set mMilestoneFirst dimen 1;
set mMilestoneLast dimen 1;
set mMilestoneNext dimen 2;
set mMilestoneHasNext dimen 1;
set mStartMilestone dimen 2;
set mEndMilestone dimen 2;
set mMidMilestone dimen 1;
set mWyearYear dimen 2;
set mProGroup dimen 2 default {1..0, 1..0};
set mCommGroup dimen 2 default {1..0, 1..0};
set mCommTimeslice dimen 2;
set mCommTimesliceOrParent dimen 3;
set mTechRetirement dimen 1;
set mTechRetCost dimen 3;
set mTechUpgrade dimen 2;
set mTechInpComm dimen 2;
set mTechOutComm dimen 2;
set mTechInpGroup dimen 2;
set mTechOutGroup dimen 2;
set mTechOneComm dimen 2;
set mTechGroupComm dimen 3;
set mTechAInp dimen 2;
set mTechAOut dimen 2;
set mTechNew dimen 3;
set mTechSpan dimen 3;
set mTechTimeslice dimen 2;
set mSupTimeslice dimen 2;
set mSupComm dimen 2;
set mSupSpan dimen 2;
set mDemComm dimen 2;
set mUpComm dimen 1;
set mLoComm dimen 1;
set mFxComm dimen 1;
set mStorageFullYear dimen 1;
set mStorageComm dimen 2;
# The three storage commodity ROLES: what fills the store, what it releases,
# and what it HOLDS. All default from @commodity, so for a storage written the
# old way the three are identical to mStorageComm above.
set mStorageInpComm dimen 2;
set mStorageOutComm dimen 2;
set mStorageStgComm dimen 2;
set mStorageAInp dimen 2;
set mStorageAOut dimen 2;
set mStorageNew dimen 3;
set mStorageSpan dimen 3;
set mStorageFixom dimen 3;
set mStorageVarom dimen 3;
set mStorageShortCost dimen 3;
set mStorageEac dimen 3;
set mTimesliceNext dimen 2;
set mTimesliceFYearNext dimen 2;
set mTradeTimeslice dimen 2;
set mTradeComm dimen 2;
set mTradeRoutes dimen 3;
set mTradeIrAInp dimen 2;
set mTradeIrAOut dimen 2;
set mExpComm dimen 2;
set mImpComm dimen 2;
set mExpTimeslice dimen 2;
set mImpTimeslice dimen 2;
set mDiscountZero dimen 1;
set mTimesliceParentChildE dimen 2;
set mTimesliceParentChild dimen 2;
# [agg-rewrite] immediate parent->child (parent, child); drives the UP-aggregation
# of commodity totals between adjacent timeslice levels (replaces *2Lo disaggregation).
set mTimesliceFamily dimen 2;
# [nested-regions] spatial twin of mTimesliceFamily: immediate parent->child region
# pair (parent, child), one level only. Drives the UP-aggregation of commodity
# totals between adjacent geo-levels. Empty unless a geoscale is attached.
# No pRegionAgg counterpart: regional quantities are extensive, so this is a
# plain sum, whereas timeslice values are intensive rates and need pTimesliceAgg.
set mRegionFamily dimen 2;
# [nested-regions] the region level a commodity is BALANCED at (its @geoframe).
# Restricts mvBalance only -- totals stay available at finer levels so the
# family term above can sum them. Also guards region sums that would otherwise
# double-count a coarse commodity (see eqTaxCost/eqSubsCost).
set mCommRegion dimen 2;
set mTradeSpan dimen 2;
set mTradeNew dimen 2;
set mTradeOlifeInf dimen 1;
set mTradeEac dimen 3;
set mTradeCapacityVariable dimen 1;
set mTradeInv dimen 3;
set mTradeFixom dimen 3;
set mAggregateFactor dimen 2;
set mWeatherTimeslice dimen 2;
set mWeatherRegion dimen 2;
# (weather, region, regionp): the region whose pWeather series a process
# operating in `region` reads. Identity for a weather declared where it is
# used; a coarser `regionp` lets ONE series serve every child region instead
# of being copied per child. Exactly one regionp per (weather, region).
set mWeatherRegionAt dimen 3;
set mSupWeatherLo dimen 2;
set mSupWeatherUp dimen 2;
set mImpWeatherLo dimen 2;
set mImpWeatherUp dimen 2;
set mExpWeatherLo dimen 2;
set mExpWeatherUp dimen 2;
set mDemWeather dimen 2;
set mTechWeatherAfLo dimen 2;
set mTechWeatherAfUp dimen 2;
set mTechWeatherAfsLo dimen 2;
set mTechWeatherAfsUp dimen 2;
set mTradeWeatherAfLo dimen 4;
set mTradeWeatherAfUp dimen 4;
set mTradeWeatherAfsLo dimen 4;
set mTradeWeatherAfsUp dimen 4;
set mTechWeatherAfcLo dimen 3;
set mTechWeatherAfcUp dimen 3;
set mTechWeatherCinp2use dimen 3;
set mTradeWeatherIrEff dimen 4;
set mStorageWeatherStgEff dimen 2;
set mStorageWeatherOutEff dimen 2;
set mStorageWeatherInpEff dimen 2;
set mTechWeatherGinp2use dimen 3;
set mTechWeatherCinp2ginp dimen 3;
set mTechWeatherCact2cout dimen 3;
set mTechWeatherUse2cact dimen 3;
set mStorageWeatherAfLo dimen 2;
set mStorageWeatherAfUp dimen 2;
set mStorageWeatherInpAfUp dimen 2;
set mStorageWeatherInpAfLo dimen 2;
set mStorageWeatherOutAfUp dimen 2;
set mStorageWeatherOutAfLo dimen 2;

# A weather-dependent process carries one weather variate, or a handful, while
# `weather` reaches thousands on models with per-cluster profiles. Filtering the
# whole set inside each constraint makes generation O(rows x |weather|);
# grouping the mapping once makes it O(1) per row. Membership order follows the
# mapping, not `weather`, so a process with two or more variates multiplies its
# factors in a different order than before -- equal to the last bit, not
# bit-identical.
set mTechWeatherAfLo_ix{t in tech} := setof{(w, k) in mTechWeatherAfLo: k == t} w;
set mTechWeatherAfUp_ix{t in tech} := setof{(w, k) in mTechWeatherAfUp: k == t} w;
set mTechWeatherAfsLo_ix{t in tech} := setof{(w, k) in mTechWeatherAfsLo: k == t} w;
set mTechWeatherAfsUp_ix{t in tech} := setof{(w, k) in mTechWeatherAfsUp: k == t} w;
set mTradeWeatherAfLo_ix{t1 in trade, a in region, b in region} := setof{(w, k, i, j) in mTradeWeatherAfLo: k == t1 and i == a and j == b} w;
set mTradeWeatherAfUp_ix{t1 in trade, a in region, b in region} := setof{(w, k, i, j) in mTradeWeatherAfUp: k == t1 and i == a and j == b} w;
set mTradeWeatherAfsLo_ix{t1 in trade, a in region, b in region} := setof{(w, k, i, j) in mTradeWeatherAfsLo: k == t1 and i == a and j == b} w;
set mTradeWeatherAfsUp_ix{t1 in trade, a in region, b in region} := setof{(w, k, i, j) in mTradeWeatherAfsUp: k == t1 and i == a and j == b} w;
set mSupWeatherLo_ix{s1 in sup} := setof{(w, k) in mSupWeatherLo: k == s1} w;
set mSupWeatherUp_ix{s1 in sup} := setof{(w, k) in mSupWeatherUp: k == s1} w;
set mImpWeatherLo_ix{i1 in imp} := setof{(w, k) in mImpWeatherLo: k == i1} w;
set mImpWeatherUp_ix{i1 in imp} := setof{(w, k) in mImpWeatherUp: k == i1} w;
set mExpWeatherLo_ix{e1 in expp} := setof{(w, k) in mExpWeatherLo: k == e1} w;
set mExpWeatherUp_ix{e1 in expp} := setof{(w, k) in mExpWeatherUp: k == e1} w;
set mDemWeather_ix{d1 in dem} := setof{(w, k) in mDemWeather: k == d1} w;
# the slice and its ancestors: a weather is read at the level it is given
set mTimesliceAncestorE_ix{s in timeslice} := setof{(p, c) in mTimesliceParentChildE: c == s} p;
set mStorageWeatherAfLo_ix{st1 in stg} := setof{(w, k) in mStorageWeatherAfLo: k == st1} w;
set mStorageWeatherAfUp_ix{st1 in stg} := setof{(w, k) in mStorageWeatherAfUp: k == st1} w;
set mStorageWeatherInpAfLo_ix{st1 in stg} := setof{(w, k) in mStorageWeatherInpAfLo: k == st1} w;
set mStorageWeatherInpAfUp_ix{st1 in stg} := setof{(w, k) in mStorageWeatherInpAfUp: k == st1} w;
set mStorageWeatherOutAfLo_ix{st1 in stg} := setof{(w, k) in mStorageWeatherOutAfLo: k == st1} w;
set mStorageWeatherOutAfUp_ix{st1 in stg} := setof{(w, k) in mStorageWeatherOutAfUp: k == st1} w;

set mvSupCost dimen 3;
set mvTechInp dimen 5;
set mvSupReserve dimen 3;
set mvTechRetiredNewCap dimen 4;
set mvTechRetiredStock dimen 3;
set mvTechPhaseOut dimen 3;
set mvStoragePhaseOut dimen 3;
set mvTradePhaseOut dimen 2;
set mTechPho2AInp dimen 5;
set mTechPho2AOut dimen 5;
set mTechRet2AInp dimen 5;
set mTechRet2AOut dimen 5;
set mStoragePho2AInp dimen 5;
set mStoragePho2AOut dimen 5;
set mStorageRet2AInp dimen 5;
set mStorageRet2AOut dimen 5;
set mvTechAct dimen 4;
set mvTechInpCommSameTimeslice dimen 5;
set mvTechOut dimen 5;
set mvTechAInp dimen 5;
set meqTechAInp dimen 5;
set meqTechAOut dimen 5;
set meqStorageAInp dimen 5;
set meqStorageAOut dimen 5;
set mvTechAOut dimen 5;
set mvDemInp dimen 4;
set mvBalance dimen 4;
set mvInpTot dimen 4;
set mvOutTot dimen 4;
set mTechCapLo dimen 3;
set mTechCapFx dimen 3;
set mTechCapUp dimen 3;
set mTechNewCapLo dimen 3;
set mTechNewCapFx dimen 3;
set mTechNewCapUp dimen 3;
set mTechRetLo dimen 3;
set mTechRetFx dimen 3;
set mTechRetUp dimen 3;
set mvStorageAInp dimen 5;
set mvStorageAOut dimen 5;
set mvStorageLevel dimen 5;
# Flow domains follow their OWN commodity, the level follows what is stored.
set mvStorageInp dimen 5;
set mvStorageOut dimen 5;
set meqStorageLevel dimen 6;
set mStorageStg2AOut dimen 5;
set mStorageCinp2AOut dimen 5;
set mStorageCout2AOut dimen 5;
set mStorageOutCap2AOut dimen 5;
set mStorageOutNCap2AOut dimen 5;
set mStorageInpCap2AInp dimen 5;
set mStorageInpCap2AOut dimen 5;
set mStorageInpNCap2AInp dimen 5;
set mStorageInpNCap2AOut dimen 5;
set mStorageStgCap2AInp dimen 5;
set mStorageStgCap2AOut dimen 5;
set mStorageStgNCap2AInp dimen 5;
set mStorageStgNCap2AOut dimen 5;
set mStorageStg2AInp dimen 5;
set mStorageCinp2AInp dimen 5;
set mStorageCout2AInp dimen 5;
set mStorageOutCap2AInp dimen 5;
set mStorageOutNCap2AInp dimen 5;
set mStorageInpCap dimen 3;
set mStorageNoInpCap dimen 3;
set mStorageInpNew dimen 3;
set mStorageInpCapLo dimen 3;
set mStorageInpCapFx dimen 3;
set mStorageInpCapUp dimen 3;
set mStorageInpNewCapLo dimen 3;
set mStorageInpNewCapFx dimen 3;
set mStorageInpNewCapUp dimen 3;
set mStorageInpFixom dimen 3;
set mStorageInpEac dimen 3;
set mStorageInp2outLo dimen 3;
set mStorageInp2outFx dimen 3;
set mStorageInp2outUp dimen 3;
set mStorageInpStgCap dimen 3;
set mStorageOutCap dimen 3;
set mStorageOutNew dimen 3;
set mStorageInpOutCap dimen 3;
set mStorageInp2stgLo dimen 3;
set mStorageInp2stgFx dimen 3;
set mStorageInp2stgUp dimen 3;
set mStorageStgCap dimen 3;
set mStorageStgNew dimen 3;
set mStorageStgCapLo dimen 3;
set mStorageStgCapFx dimen 3;
set mStorageStgCapUp dimen 3;
set mStorageStgNewCapLo dimen 3;
set mStorageStgNewCapFx dimen 3;
set mStorageStgNewCapUp dimen 3;
set mStorageStgFixom dimen 3;
set mStorageStgEac dimen 3;
set mStorageDurationLo dimen 3;
set mStorageDurationFx dimen 3;
set mStorageDurationUp dimen 3;
set mStorageOutCapLo dimen 3;
set mStorageOutCapFx dimen 3;
set mStorageOutCapUp dimen 3;
set mStorageOutNewCapLo dimen 3;
set mStorageOutNewCapFx dimen 3;
set mStorageOutNewCapUp dimen 3;
set mStorageOutRetLo dimen 3;
set mStorageOutRetFx dimen 3;
set mStorageOutRetUp dimen 3;
set mvStorageRetiredStock dimen 3;
set mvStorageRetiredNewCap dimen 4;
set meqStorageRetiredNewCap dimen 3;
set mStorageRetCost dimen 3;
set mStorageInpRetLo dimen 3;
set mStorageInpRetFx dimen 3;
set mStorageInpRetUp dimen 3;
set mStorageStgRetLo dimen 3;
set mStorageStgRetFx dimen 3;
set mStorageStgRetUp dimen 3;
set mvTradeRetiredStock dimen 2;
set mvTradeRetiredNewCap dimen 3;
set meqTradeRetiredNewCap dimen 2;
set mTradeRetCost dimen 3;
set mvTradeIr dimen 6;
set mTradeIrCsrc2Ainp dimen 6;
set mTradeIrCdst2Ainp dimen 6;
set mTradeIrCsrc2Aout dimen 6;
set mTradeIrCdst2Aout dimen 6;
set mExportRowCost dimen 3;
set mImportRowCost dimen 3;
set mImportIrCost dimen 3;
set mExportIrCost dimen 3;
set mvTotalCost dimen 2;
set mvTotalUserCosts dimen 2;
set mTradeCapLo dimen 2;
set mTradeCapFx dimen 2;
set mTradeCapUp dimen 2;
set mTradeNewCapLo dimen 2;
set mTradeNewCapFx dimen 2;
set mTradeNewCapUp dimen 2;
set mTradeRetLo dimen 2;
set mTradeRetFx dimen 2;
set mTradeRetUp dimen 2;
set mTechInv dimen 3;
set mTechInpTot dimen 4;
set mTechInpCommSameTimeslice dimen 2;
set mTechInpCommAgg dimen 2;
set mTechInpCommAggTimeslice dimen 4;
set mTechAInpCommSameTimeslice dimen 2;
set mTechAInpCommAgg dimen 2;
set mTechAInpCommAggTimeslice dimen 4;
set mTechOutTot dimen 4;
set mTechOutCommSameTimeslice dimen 2;
set mTechOutCommAgg dimen 2;
set mTechOutCommAggTimeslice dimen 4;
set mTechProcAggRegion dimen 4;
set mStorageProcAggRegion dimen 4;
set mTechProcAggTimeslice dimen 4;
set mTechAOutCommSameTimeslice dimen 2;
set mTechAOutCommAgg dimen 2;
set mTechAOutCommAggTimeslice dimen 4;

# A mapping used as a filter over a whole set, once per constraint row, costs
# O(rows x |set|) to generate. Grouping it once is O(|owner| x |mapping|) and
# costs nothing at all when the mapping is empty. The 4-dimensional
# mTech*CommAggTimeslice scans are deliberately left as they are: an indexed set
# over tech x comm x timeslice is larger than the scan it would replace.
set mTimesliceFamily_ix{s in timeslice} :=
    setof{(a, b) in mTimesliceFamily: a == s} b;
set mRegionFamily_ix{r in region} := setof{(a, b) in mRegionFamily: a == r} b;
set mTechInpCommSameTimeslice_ix{c in comm} := setof{(a, b) in mTechInpCommSameTimeslice: b == c} a;
set mTechInpCommAgg_ix{c in comm} := setof{(a, b) in mTechInpCommAgg: b == c} a;
set mTechAInpCommSameTimeslice_ix{c in comm} := setof{(a, b) in mTechAInpCommSameTimeslice: b == c} a;
set mTechAInpCommAgg_ix{c in comm} := setof{(a, b) in mTechAInpCommAgg: b == c} a;
set mTechOutCommSameTimeslice_ix{c in comm} := setof{(a, b) in mTechOutCommSameTimeslice: b == c} a;
set mTechOutCommAgg_ix{c in comm} := setof{(a, b) in mTechOutCommAgg: b == c} a;
set mTechAOutCommSameTimeslice_ix{c in comm} := setof{(a, b) in mTechAOutCommSameTimeslice: b == c} a;
set mTechAOutCommAgg_ix{c in comm} := setof{(a, b) in mTechAOutCommAgg: b == c} a;

set mTechEac dimen 3;
set mTechFixom dimen 3;
set mTechVarom dimen 3;
set mSupOutTot dimen 4;
set mEmsFuelTot dimen 4;
set mTechEmsFuel dimen 6;
set mDummyImport dimen 4;
set mDummyExport dimen 4;
set mDummyImportCost dimen 3;
set mDummyExportCost dimen 3;
set mTradeIr dimen 5;
set mvTradeIrAInp dimen 5;
set mvTradeIrAInpTot dimen 4;
set mvTradeIrAOut dimen 5;
set mvTradeIrAOutTot dimen 4;
set mImportRow dimen 5;
set mImportRowUp dimen 5;
set mImportRowCumUp dimen 2;
set mExportRow dimen 5;
set mExportRowUp dimen 5;
set mExportRowCumUp dimen 2;
set mExport dimen 4;
set mImport dimen 4;
set mStorageInpTot dimen 4;
set mStorageInpCommSameTimeslice dimen 2;
set mStorageInpCommAgg dimen 2;
set mStorageInpCommAggTimeslice dimen 4;
set mStorageAInpCommSameTimeslice dimen 2;
set mStorageAInpCommAgg dimen 2;
set mStorageAInpCommAggTimeslice dimen 4;
set mStorageOutTot dimen 4;
set mStorageOutCommSameTimeslice dimen 2;
set mStorageOutCommAgg dimen 2;
set mStorageOutCommAggTimeslice dimen 4;
set mStorageAOutCommSameTimeslice dimen 2;
set mStorageAOutCommAgg dimen 2;
set mStorageAOutCommAggTimeslice dimen 4;
set mTaxCost dimen 3;
set mSubCost dimen 3;
set mAggOut dimen 4;
set mTechAfUp dimen 4;
set mTechFullYear dimen 1;
set mTechRampUp dimen 5;
set mTechRampDown dimen 5;
set mTechCommOutTimesliceTimesliceP dimen 4;
set mTechCommAOutTimesliceTimesliceP dimen 4;
set mTechOlifeInf dimen 2;
set mTechCohort dimen 4;
set mTechVariant dimen 2;
set mTradeVariant dimen 2;
set mStorageVariant dimen 2;
set mTechEacCohort dimen 4;
set mStorageOlifeInf dimen 2;
set mTechAfcUp dimen 5;
set mSupAvaUp dimen 5;
set mSupAva dimen 5;
set mSupReserveUp dimen 3;
set meqTechRetiredNewCap dimen 3;
set meqTechSng2Sng dimen 6;
set meqTechGrp2Sng dimen 6;
set meqTechSng2Grp dimen 6;
set meqTechGrp2Grp dimen 6;
set meqTechShareInpLo dimen 6;
set meqTechShareInpFx dimen 6;
set meqTechShareInpUp dimen 6;
set meqTechShareOutLo dimen 6;
set meqTechShareOutFx dimen 6;
set meqTechShareOutUp dimen 6;
set meqTechAfLo dimen 4;
set meqTechAfUp dimen 4;
set meqTechAfFx dimen 4;
set meqTechAfsLo dimen 4;
set meqTechAfsFx dimen 4;
set meqTechAfsUp dimen 4;
set meqTechActSng dimen 5;
set meqTechActGrp dimen 5;
set meqTechAfcOutLo dimen 5;
set meqTechAfcOutFx dimen 5;
set meqTechAfcOutUp dimen 5;
set meqTechAfcInpLo dimen 5;
set meqTechAfcInpFx dimen 5;
set meqTechAfcInpUp dimen 5;
set meqSupAvaLo dimen 5;
set meqSupAvaFx dimen 5;
set meqSupReserveLo dimen 3;
set meqSupReserveFx dimen 3;
set meqStorageAfLo dimen 5;
set meqStorageAfFx dimen 5;
set meqStorageAfUp dimen 5;
set meqStorageTarget dimen 6;
set meqStorageInpUp dimen 5;
set meqStorageInpLo dimen 5;
set meqStorageInpFx dimen 5;
set meqStorageOutUp dimen 5;
set meqStorageOutLo dimen 5;
set meqStorageOutFx dimen 5;
set meqTradeFlowUp dimen 6;
set meqTradeFlowLo dimen 6;
set meqTradeFlowFx dimen 6;
set meqTradeIrAfUp dimen 6;
set meqTradeIrAfLo dimen 6;
set meqTradeIrAfFx dimen 6;
set meqTradeIrAfsUp dimen 5;
set meqTradeIrAfsLo dimen 5;
set meqTradeIrAfsFx dimen 5;
set meqExportRowLo dimen 5;
set meqExportRowFx dimen 5;
set meqImportRowUp dimen 5;
set meqImportRowLo dimen 5;
set meqImportRowFx dimen 5;
set meqTradeCapFlow dimen 4;
set meqBalLo dimen 4;
set meqBalUp dimen 4;
set meqBalFx dimen 4;
set mTechAct2AInp dimen 5;
set mTechCap2AInp dimen 5;
set mTechNCap2AInp dimen 5;
set mTechCinp2AInp dimen 6;
set mTechCout2AInp dimen 6;
set mTechAct2AOut dimen 5;
set mTechCap2AOut dimen 5;
set mTechNCap2AOut dimen 5;
set mTechCinp2AOut dimen 6;
set mTechCout2AOut dimen 6;




param pYearFraction{year};
param pTechOlife{tech, region};
param pTechVariantWeight{tech};
param pTradeVariantWeight{trade};
param pStorageVariantWeight{stg};
param pTechCinp2ginp{tech, comm, region, year, timeslice};
param pTechGinp2use{tech, group, region, year, timeslice};
param pTechCinp2use{tech, comm, region, year, timeslice};
param pTechUse2cact{tech, comm, region, year, timeslice};
param pTechCact2cout{tech, comm, region, year, timeslice};
param pTechEmisComm{tech, comm};
param pTechAct2AInp{tech, comm, region, year, timeslice};
param pTechCap2AInp{tech, comm, region, year, timeslice};
param pTechNCap2AInp{tech, comm, region, year, timeslice};
param pTechPho2AInp{tech, comm, region, year, timeslice};
param pTechPho2AOut{tech, comm, region, year, timeslice};
param pTechRet2AInp{tech, comm, region, year, timeslice};
param pTechRet2AOut{tech, comm, region, year, timeslice};
param pTechCinp2AInp{tech, comm, comm, region, year, timeslice};
param pTechCout2AInp{tech, comm, comm, region, year, timeslice};
param pTechAct2AOut{tech, comm, region, year, timeslice};
param pTechCap2AOut{tech, comm, region, year, timeslice};
param pTechNCap2AOut{tech, comm, region, year, timeslice};
param pTechCinp2AOut{tech, comm, comm, region, year, timeslice};
param pTechCout2AOut{tech, comm, comm, region, year, timeslice};
param pTechFixom{tech, region, year};
param pTechVarom{tech, region, year, timeslice};
param pTechInvcost{tech, region, year};
param pTechEac{tech, region, year};
param pTechRetCost{tech, region, year};
param pTechShareLo{tech, comm, region, year, timeslice};
param pTechShareUp{tech, comm, region, year, timeslice};
param pTechAfLo{tech, region, year, timeslice};
param pTechAfUp{tech, region, year, timeslice};
param pTechRampUp{tech, region, year, timeslice};
param pTechRampDown{tech, region, year, timeslice};
param pTechAfsLo{tech, region, year, timeslice};
param pTechAfsUp{tech, region, year, timeslice};
param pTechAfcLo{tech, comm, region, year, timeslice};
param pTechAfcUp{tech, comm, region, year, timeslice};
param pTechStock{tech, region, year};
param pTechStockNew{tech, region, year};
param pTechStockSurv{tech, region, year};
param pTechCapUp{tech, region, year};
param pTechCapLo{tech, region, year};
param pTechNewCapUp{tech, region, year};
param pTechNewCapLo{tech, region, year};
param pTechRetUp{tech, region, year};
param pTechRetLo{tech, region, year};
param pTechCap2act{tech};
param pTechCvarom{tech, comm, region, year, timeslice};
param pTechAvarom{tech, comm, region, year, timeslice};
param pWacc{region, year};
param pSdr{region, year};
param pTechWacc{tech, region, year};
param pStorageOutWacc{stg, region, year};
param pTradeWacc{trade, region, year};
param pTechPayback{tech, region, year};
param pStorageOutPayback{stg, region, year};
param pTradePayback{trade, region, year};
param pDiscountFactor{region, year};
param pObjWeight{region, year};
param pDiscountFactorMileStone{region, year};
param pSupCost{sup, comm, region, year, timeslice};
param pSupAvaUp{sup, comm, region, year, timeslice};
param pSupAvaLo{sup, comm, region, year, timeslice};
param pSupReserveUp{sup, comm, region};
param pSupReserveLo{sup, comm, region};
param pDemand{dem, comm, region, year, timeslice};
param pDemScale{dem, region, year};
param pEmissionFactor{comm, comm};
param pDummyImportCost{comm, region, year, timeslice};
param pDummyExportCost{comm, region, year, timeslice};
param pTaxCostInp{levy, comm, region, year, timeslice};
param pTaxCostOut{levy, comm, region, year, timeslice};
param pTaxCostBal{levy, comm, region, year, timeslice};
param pSubCostInp{levy, comm, region, year, timeslice};
param pSubCostOut{levy, comm, region, year, timeslice};
param pSubCostBal{levy, comm, region, year, timeslice};
param pTaxProcAct{levy, process, region, year, timeslice};
param pTaxProcInp{levy, process, comm, region, year, timeslice};
param pTaxProcOut{levy, process, comm, region, year, timeslice};
param pTaxProcCap{levy, process, region, year};
param pTaxProcNcap{levy, process, region, year};
param pTaxProcInpCap{levy, process, region, year};
param pTaxProcInpNcap{levy, process, region, year};
param pTaxProcOutCap{levy, process, region, year};
param pTaxProcOutNcap{levy, process, region, year};
param pSubProcAct{levy, process, region, year, timeslice};
param pSubProcInp{levy, process, comm, region, year, timeslice};
param pSubProcOut{levy, process, comm, region, year, timeslice};
param pSubProcCap{levy, process, region, year};
param pSubProcNcap{levy, process, region, year};
param pSubProcInpCap{levy, process, region, year};
param pSubProcInpNcap{levy, process, region, year};
param pSubProcOutCap{levy, process, region, year};
param pSubProcOutNcap{levy, process, region, year};
param pAggregateFactor{comm, comm};
param pPeriodLen{year};
param pWyearWeight{wyear, year};
param pTimesliceShare{timeslice};
param pTimesliceWeight{year, timeslice};
# [agg-rewrite] intensive aggregation weight (year, coarse parent, immediate child)
# = pTimesliceWeight[year,child] / pTimesliceWeight[year,parent]; renormalizes under timeslice sampling.
param pTimesliceAgg{year, timeslice, timeslice};
param ordYear{year};
param cardYear{year};
param pStorageInpEff{stg, comm, region, year, timeslice};
param pStorageOutEff{stg, comm, region, year, timeslice};
param pStorageStgEff{stg, comm, region, year, timeslice};
param pStorageOutStock{stg, region, year};
param pStorageOutStockNew{stg, region, year};
param pStorageOutStockSurv{stg, region, year};
param pStorageOutCapUp{stg, region, year};
param pStorageOutCapLo{stg, region, year};
param pStorageOutNewCapUp{stg, region, year};
param pStorageOutNewCapLo{stg, region, year};
param pStorageOutRetUp{stg, region, year};
param pStorageOutRetLo{stg, region, year};
param pStorageOlife{stg, region};
param pStorageCostStore{stg, region, year, timeslice};
param pStorageCostInp{stg, region, year, timeslice};
param pStorageCostOut{stg, region, year, timeslice};
param pStorageTargetCost{stg, tier, region, year, timeslice};
param pStorageOutFixom{stg, region, year};
param pStorageOutInvcost{stg, region, year};
param pStorageOutEac{stg, region, year};
param pStorageOutRetCost{stg, region, year};
# Symmetry fill for the charging and storing parts: the discharging part
# has always had these. Declared but NOT used by any equation -- storage
# retirement has no equation in any back-end, for any part. Declaring them
# keeps the .dat readable; giving them meaning is a separate change.
param pStorageInpRetUp{stg, region, year};
param pStorageInpRetLo{stg, region, year};
param pStorageInpWacc{stg, region, year};
param pStorageInpPayback{stg, region, year};
param pStorageInpRetCost{stg, region, year};
param pStorageStgRetUp{stg, region, year};
param pStorageStgRetLo{stg, region, year};
param pStorageStgWacc{stg, region, year};
param pStorageStgPayback{stg, region, year};
param pStorageStgRetCost{stg, region, year};
param pStorageInpCap2act{stg};
param pStorageOutCap2act{stg};
param pStorageInpStock{stg, region, year};
param pStorageInpStockNew{stg, region, year};
param pStorageInpStockSurv{stg, region, year};
param pStorageInpInvcost{stg, region, year};
param pStorageInpFixom{stg, region, year};
param pStorageInpEac{stg, region, year};
param pStorageInpCapLo{stg, region, year};
param pStorageInpCapUp{stg, region, year};
param pStorageInpNewCapLo{stg, region, year};
param pStorageInpNewCapUp{stg, region, year};
param pStorageInp2outLo{stg, region, year};
param pStorageInp2outUp{stg, region, year};
param pStorageInp2stgLo{stg, region, year};
param pStorageInp2stgUp{stg, region, year};
param pStorageStgStock{stg, region, year};
param pStorageStgStockNew{stg, region, year};
param pStorageStgStockSurv{stg, region, year};
param pStorageStgInvcost{stg, region, year};
param pStorageStgFixom{stg, region, year};
param pStorageStgEac{stg, region, year};
param pStorageStgCapLo{stg, region, year};
param pStorageStgCapUp{stg, region, year};
param pStorageStgNewCapLo{stg, region, year};
param pStorageStgNewCapUp{stg, region, year};
param pStorageDurationLo{stg, region, year};
param pStorageDurationUp{stg, region, year};
param pStorageAfLo{stg, region, year, timeslice};
param pStorageAfUp{stg, region, year, timeslice};
param pStorageTarget{stg, tier, region, year, timeslice};
param pStorageInpAfUp{stg, comm, region, year, timeslice};
param pStorageInpAfLo{stg, comm, region, year, timeslice};
param pStorageOutAfUp{stg, comm, region, year, timeslice};
param pStorageOutAfLo{stg, comm, region, year, timeslice};
param pStorageNCap2Stg{stg, comm, region, year, timeslice};
param pStorageStartLevel{stg, comm, region, year, timeslice};
param pStorageStg2AInp{stg, comm, region, year, timeslice};
param pStorageStg2AOut{stg, comm, region, year, timeslice};
param pStorageCinp2AInp{stg, comm, region, year, timeslice};
param pStorageCinp2AOut{stg, comm, region, year, timeslice};
param pStorageCout2AInp{stg, comm, region, year, timeslice};
param pStorageCout2AOut{stg, comm, region, year, timeslice};
param pStorageOutCap2AInp{stg, comm, region, year, timeslice};
param pStorageOutCap2AOut{stg, comm, region, year, timeslice};
param pStorageOutNCap2AInp{stg, comm, region, year, timeslice};
param pStorageInpCap2AInp{stg, comm, region, year, timeslice};
param pStorageInpCap2AOut{stg, comm, region, year, timeslice};
param pStorageInpNCap2AInp{stg, comm, region, year, timeslice};
param pStorageInpNCap2AOut{stg, comm, region, year, timeslice};
param pStorageStgCap2AInp{stg, comm, region, year, timeslice};
param pStorageStgCap2AOut{stg, comm, region, year, timeslice};
param pStorageStgNCap2AInp{stg, comm, region, year, timeslice};
param pStorageStgNCap2AOut{stg, comm, region, year, timeslice};
param pStoragePho2AInp{stg, comm, region, year, timeslice};
param pStoragePho2AOut{stg, comm, region, year, timeslice};
param pStorageRet2AInp{stg, comm, region, year, timeslice};
param pStorageRet2AOut{stg, comm, region, year, timeslice};
param pStorageOutNCap2AOut{stg, comm, region, year, timeslice};
param pTradeIrEff{trade, region, region, year, timeslice};
param pTradeIrUp{trade, region, region, year, timeslice};
param pTradeIrLo{trade, region, region, year, timeslice};
param pTradeIrAfUp{trade, region, region, year, timeslice};
param pTradeIrAfLo{trade, region, region, year, timeslice};
param pTradeIrAfsUp{trade, region, region, year, timeslice};
param pTradeIrAfsLo{trade, region, region, year, timeslice};
param pTradeWeatherAfUp{weather, trade, region, region};
param pTradeWeatherAfLo{weather, trade, region, region};
param pTradeWeatherAfsUp{weather, trade, region, region};
param pTradeWeatherAfsLo{weather, trade, region, region};
param pTradeIrVarom{trade, region, region, year, timeslice};
param pTradeIrMarkup{trade, region, region, year, timeslice};
param pTradeIrCsrc2Ainp{trade, comm, region, region, year, timeslice};
param pTradeIrCsrc2Aout{trade, comm, region, region, year, timeslice};
param pTradeIrCdst2Ainp{trade, comm, region, region, year, timeslice};
param pTradeIrCdst2Aout{trade, comm, region, region, year, timeslice};
param pTradeNCap2AInp{trade, comm, region, year, timeslice};
param pTradeNCap2AOut{trade, comm, region, year, timeslice};
param pTradePho2AInp{trade, comm, region, year, timeslice};
param pTradePho2AOut{trade, comm, region, year, timeslice};
param pTradeRet2AInp{trade, comm, region, year, timeslice};
param pTradeRet2AOut{trade, comm, region, year, timeslice};
param pExportRowRes{expp};
param pExportRowUp{expp, region, year, timeslice};
param pExportRowLo{expp, region, year, timeslice};
param pExportRowPrice{expp, region, year, timeslice};
param pImportRowRes{imp};
param pImportRowUp{imp, region, year, timeslice};
param pImportRowLo{imp, region, year, timeslice};
param pImportRowPrice{imp, region, year, timeslice};
param pTradeStock{trade, year};
param pTradeStockNew{trade, year};
param pTradeStockSurv{trade, year};
param pTradeCapUp{trade, year};
param pTradeCapLo{trade, year};
param pTradeNewCapUp{trade, year};
param pTradeNewCapLo{trade, year};
param pTradeRetUp{trade, year};
param pTradeRetLo{trade, year};
param pTradeOlife{trade};
param pTradeInvcost{trade, region, year};
param pTradeEac{trade, region, year};
param pTradeRetCost{trade, region, year};
param pTradeFixom{trade, region, year};
# [removed] pTradeVarom -- a dead parameter no equation ever read. NOT the
# `trade@varom` slot, which IS priced, as pTradeIrVarom (see eqExportIrCost).
param pTradeCap2Act{trade};
param pWeather{weather, wyear, region, year, timeslice};
param pSupWeatherUp{weather, sup};
param pSupWeatherLo{weather, sup};
param pImpWeatherUp{weather, imp};
param pImpWeatherLo{weather, imp};
param pExpWeatherUp{weather, expp};
param pExpWeatherLo{weather, expp};
param pDemWeather{weather, dem};
param pTechWeatherAfLo{weather, tech};
param pTechWeatherAfUp{weather, tech};
param pTechWeatherAfsLo{weather, tech};
param pTechWeatherAfsUp{weather, tech};
param pTechWeatherAfcLo{weather, tech, comm};
param pTechWeatherAfcUp{weather, tech, comm};
param pTechWeatherCinp2use{weather, tech, comm};
param pTradeWeatherIrEff{weather, trade, region, region};
param pStorageWeatherStgEff{weather, stg};
param pStorageWeatherOutEff{weather, stg};
param pStorageWeatherInpEff{weather, stg};
param pTechWeatherGinp2use{weather, tech, group};
param pTechWeatherCinp2ginp{weather, tech, comm};
param pTechWeatherCact2cout{weather, tech, comm};
param pTechWeatherUse2cact{weather, tech, comm};
param pStorageWeatherAfLo{weather, stg};
param pStorageWeatherAfUp{weather, stg};
param pStorageWeatherInpAfUp{weather, stg};
param pStorageWeatherInpAfLo{weather, stg};
param pStorageWeatherOutAfUp{weather, stg};
param pStorageWeatherOutAfLo{weather, stg};
param ORD{year};



var vTechInv{tech, region, year};
var vTechEac{tech, region, year};
var vTechRetCost{tech, region, year};
var vTechFixom{tech, region, year};
var vTechVarom{tech, region, year};
var vSupCost{sup, region, year};
var vEmsFuelTot{comm, region, year, timeslice, wyear};
var vBalance{comm, region, year, timeslice, wyear};
var vTotalCost{region, year};
var vObjective;
var vTaxCost{levy, region, year};
var vSubsCost{levy, region, year};
var vAggOutTot{comm, region, year, timeslice, wyear};
var vDummyImportCost{comm, region, year};
var vDummyExportCost{comm, region, year};
var vStorageFixom{stg, region, year};
var vStorageVarom{stg, region, year};
var vStorageShortCost{stg, region, year};
var vTradeEac{trade, region, year};
var vTradeFixom{trade, region, year};
var vImportIrCost{trade, region, year};
var vExportIrCost{trade, region, year};
var vImportRowCost{imp, region, year};
var vExportRowCost{expp, region, year};




var vTechNewCap{tech, region, year} >= 0;
var vTechRetiredStock{tech, region, year} >= 0;
var vTechRetiredNewCap{tech, region, year, year} >= 0;
var vTechPhaseOut{tech, region, year} >= 0;
var vTechStockCap{tech, region, year} >= 0;
var vTechStockPhaseOut{tech, region, year} >= 0;
var vStoragePhaseOut{stg, region, year} >= 0;
var vStorageStockPhaseOut{stg, region, year} >= 0;
var vStorageOutStockCap{stg, region, year} >= 0;
var vStorageOutRetiredStock{stg, region, year} >= 0;
var vStorageOutRetiredNewCap{stg, region, year, year} >= 0;
var vStorageInpStockCap{stg, region, year} >= 0;
var vStorageInpRetiredStock{stg, region, year} >= 0;
var vStorageInpRetiredNewCap{stg, region, year, year} >= 0;
var vStorageStgStockCap{stg, region, year} >= 0;
var vStorageStgRetiredStock{stg, region, year} >= 0;
var vStorageStgRetiredNewCap{stg, region, year, year} >= 0;
var vStorageRetCost{stg, region, year};
var vTradeStockCap{trade, year} >= 0;
var vTradePhaseOut{trade, year} >= 0;
var vTradeStockPhaseOut{trade, year} >= 0;
var vTradeRetiredStock{trade, year} >= 0;
var vTradeRetiredNewCap{trade, year, year} >= 0;
var vTradeRetCost{trade, region, year};
var vTechCap{tech, region, year} >= 0;
var vTechAct{tech, region, year, timeslice, wyear} >= 0;
var vTechInp{tech, comm, region, year, timeslice, wyear} >= 0;
var vTechOut{tech, comm, region, year, timeslice, wyear} >= 0;
var vTechAInp{tech, comm, region, year, timeslice, wyear} >= 0;
var vTechAOut{tech, comm, region, year, timeslice, wyear} >= 0;
var vSupOut{sup, comm, region, year, timeslice, wyear} >= 0;
var vSupReserve{sup, comm, region} >= 0;
var vDemInp{comm, region, year, timeslice, wyear} >= 0;
var vOutTot{comm, region, year, timeslice, wyear};
var vInpTot{comm, region, year, timeslice, wyear} >= 0;
# [agg-rewrite] vInp2Lo/vOut2Lo removed: coarse-level flows are no longer split DOWN
# to native timeslices. They now feed the commodity total at their OWN (coarse) balance
# level, and finer levels aggregate UP (see eqOutTot/eqInpTot, mTimesliceFamily/pTimesliceAgg).
# var vInp2Lo{comm, region, year, timeslice, timeslice} >= 0;
# var vOut2Lo{comm, region, year, timeslice, timeslice} >= 0;
var vSupOutTot{comm, region, year, timeslice, wyear} >= 0;
var vTechInpTot{comm, region, year, timeslice, wyear} >= 0;
var vTechOutTot{comm, region, year, timeslice, wyear} >= 0;
var vStorageInpTot{comm, region, year, timeslice, wyear} >= 0;
var vStorageOutTot{comm, region, year, timeslice, wyear} >= 0;
var vStorageAInp{stg, comm, region, year, timeslice, wyear} >= 0;
var vStorageAOut{stg, comm, region, year, timeslice, wyear} >= 0;
var vDummyImport{comm, region, year, timeslice, wyear} >= 0;
var vDummyExport{comm, region, year, timeslice, wyear} >= 0;
var vStorageInp{stg, comm, region, year, timeslice, wyear} >= 0;
var vStorageOut{stg, comm, region, year, timeslice, wyear} >= 0;
var vStorageLevel{stg, comm, region, year, timeslice, wyear} >= 0;
var vStorageShort{stg, tier, comm, region, year, timeslice, wyear} >= 0;
var vStorageInv{stg, region, year} >= 0;
var vStorageEac{stg, region, year} >= 0;
var vStorageOutCap{stg, region, year} >= 0;
var vStorageStgCap{stg, region, year} >= 0;
var vStorageInpCap{stg, region, year} >= 0;
var vStorageInpNewCap{stg, region, year} >= 0;
var vStorageStgNewCap{stg, region, year} >= 0;
var vStorageOutNewCap{stg, region, year} >= 0;
var vImportTot{comm, region, year, timeslice, wyear} >= 0;
var vExportTot{comm, region, year, timeslice, wyear} >= 0;
var vTradeIr{trade, comm, region, region, year, timeslice, wyear} >= 0;
var vTradeIrAInp{trade, comm, region, year, timeslice, wyear} >= 0;
var vTradeIrAInpTot{comm, region, year, timeslice, wyear} >= 0;
var vTradeIrAOut{trade, comm, region, year, timeslice, wyear} >= 0;
var vTradeIrAOutTot{comm, region, year, timeslice, wyear} >= 0;
var vExportRowCum{expp, comm} >= 0;
var vExportRow{expp, comm, region, year, timeslice, wyear} >= 0;
var vImportRowCum{imp, comm} >= 0;
var vImportRow{imp, comm, region, year, timeslice, wyear} >= 0;
var vTradeCap{trade, year} >= 0;
var vTradeInv{trade, region, year} >= 0;
var vTradeNewCap{trade, year} >= 0;
# a user cost term may be NEGATIVE (a subsidy), and eqTotalUserCosts is an equality -- bounding this at 0 made such a model infeasible
var vTotalUserCosts{region, year};




# Guid for add equation and add mapping & parameter to constrain
# 22b584bd-a17a-4fa0-9cd9-f603ab684e47
s.t.  eqTechSng2Sng{(t, r, c, cp, y, s) in meqTechSng2Sng, wy in wyear: (wy,y) in mWyearYear}: sum{FORIF: (t,c,r,y,s) in mvTechInp} (vTechInp[t,c,r,y,s,wy]*pTechCinp2use[t,c,r,y,s]*prod{(wth1,wtt,wcc) in mTechWeatherCinp2use: wtt == t and wcc == c}(pTechWeatherCinp2use[wth1,t,c]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw]))))+sum{rp in region:((t,c,r,rp) in mTechProcAggRegion)}(vTechInp[t,c,rp,y,s,wy]*pTechCinp2use[t,c,r,y,s]*prod{(wth1,wtt,wcc) in mTechWeatherCinp2use: wtt == t and wcc == c}(pTechWeatherCinp2use[wth1,t,c]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw]))))+sum{sp in timeslice:((t,c,s,sp) in mTechProcAggTimeslice)}(pTimesliceAgg[y,s,sp]*vTechInp[t,c,r,y,sp,wy]*pTechCinp2use[t,c,r,y,s]*prod{(wth1,wtt,wcc) in mTechWeatherCinp2use: wtt == t and wcc == c}(pTechWeatherCinp2use[wth1,t,c]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw]))))  =  (vTechOut[t,cp,r,y,s,wy]) / ((pTechUse2cact[t,cp,r,y,s]*prod{(wth1,wk1,wk2) in mTechWeatherUse2cact: wk1 == t and wk2 == cp}(pTechWeatherUse2cact[wth1,t,cp]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw]))))*(pTechCact2cout[t,cp,r,y,s]*prod{(wth1,wk1,wk2) in mTechWeatherCact2cout: wk1 == t and wk2 == cp}(pTechWeatherCact2cout[wth1,t,cp]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw])))));

s.t.  eqTechGrp2Sng{(t, r, g, cp, y, s) in meqTechGrp2Sng, wy in wyear: (wy,y) in mWyearYear}: (pTechGinp2use[t,g,r,y,s]*prod{(wth1,wk1,wk2) in mTechWeatherGinp2use: wk1 == t and wk2 == g}(pTechWeatherGinp2use[wth1,t,g]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw]))))*sum{c in comm:((t,g,c) in mTechGroupComm)}(sum{FORIF: (t,c,r,y,s) in mvTechInp} ((vTechInp[t,c,r,y,s,wy]*(pTechCinp2ginp[t,c,r,y,s]*prod{(wth1,wk1,wk2) in mTechWeatherCinp2ginp: wk1 == t and wk2 == c}(pTechWeatherCinp2ginp[wth1,t,c]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw]))))))+sum{rp in region:((t,c,r,rp) in mTechProcAggRegion)}(vTechInp[t,c,rp,y,s,wy]*(pTechCinp2ginp[t,c,r,y,s]*prod{(wth1,wk1,wk2) in mTechWeatherCinp2ginp: wk1 == t and wk2 == c}(pTechWeatherCinp2ginp[wth1,t,c]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw])))))+sum{sp in timeslice:((t,c,s,sp) in mTechProcAggTimeslice)}(pTimesliceAgg[y,s,sp]*vTechInp[t,c,r,y,sp,wy]*(pTechCinp2ginp[t,c,r,y,s]*prod{(wth1,wk1,wk2) in mTechWeatherCinp2ginp: wk1 == t and wk2 == c}(pTechWeatherCinp2ginp[wth1,t,c]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw]))))))  =  (vTechOut[t,cp,r,y,s,wy]) / ((pTechUse2cact[t,cp,r,y,s]*prod{(wth1,wk1,wk2) in mTechWeatherUse2cact: wk1 == t and wk2 == cp}(pTechWeatherUse2cact[wth1,t,cp]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw]))))*(pTechCact2cout[t,cp,r,y,s]*prod{(wth1,wk1,wk2) in mTechWeatherCact2cout: wk1 == t and wk2 == cp}(pTechWeatherCact2cout[wth1,t,cp]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw])))));

s.t.  eqTechSng2Grp{(t, r, c, gp, y, s) in meqTechSng2Grp, wy in wyear: (wy,y) in mWyearYear}: sum{FORIF: (t,c,r,y,s) in mvTechInp} (vTechInp[t,c,r,y,s,wy]*pTechCinp2use[t,c,r,y,s]*prod{(wth1,wtt,wcc) in mTechWeatherCinp2use: wtt == t and wcc == c}(pTechWeatherCinp2use[wth1,t,c]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw]))))+sum{rp in region:((t,c,r,rp) in mTechProcAggRegion)}(vTechInp[t,c,rp,y,s,wy]*pTechCinp2use[t,c,r,y,s]*prod{(wth1,wtt,wcc) in mTechWeatherCinp2use: wtt == t and wcc == c}(pTechWeatherCinp2use[wth1,t,c]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw]))))+sum{sp in timeslice:((t,c,s,sp) in mTechProcAggTimeslice)}(pTimesliceAgg[y,s,sp]*vTechInp[t,c,r,y,sp,wy]*pTechCinp2use[t,c,r,y,s]*prod{(wth1,wtt,wcc) in mTechWeatherCinp2use: wtt == t and wcc == c}(pTechWeatherCinp2use[wth1,t,c]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw]))))  =  sum{cp in comm:((t,gp,cp) in mTechGroupComm)}(sum{FORIF: (t,cp,r,y,s) in mvTechOut} (((vTechOut[t,cp,r,y,s,wy]) / ((pTechUse2cact[t,cp,r,y,s]*prod{(wth1,wk1,wk2) in mTechWeatherUse2cact: wk1 == t and wk2 == cp}(pTechWeatherUse2cact[wth1,t,cp]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw]))))*(pTechCact2cout[t,cp,r,y,s]*prod{(wth1,wk1,wk2) in mTechWeatherCact2cout: wk1 == t and wk2 == cp}(pTechWeatherCact2cout[wth1,t,cp]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw]))))))));

s.t.  eqTechGrp2Grp{(t, r, g, gp, y, s) in meqTechGrp2Grp, wy in wyear: (wy,y) in mWyearYear}: (pTechGinp2use[t,g,r,y,s]*prod{(wth1,wk1,wk2) in mTechWeatherGinp2use: wk1 == t and wk2 == g}(pTechWeatherGinp2use[wth1,t,g]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw]))))*sum{c in comm:((t,g,c) in mTechGroupComm)}(sum{FORIF: (t,c,r,y,s) in mvTechInp} ((vTechInp[t,c,r,y,s,wy]*(pTechCinp2ginp[t,c,r,y,s]*prod{(wth1,wk1,wk2) in mTechWeatherCinp2ginp: wk1 == t and wk2 == c}(pTechWeatherCinp2ginp[wth1,t,c]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw]))))))+sum{rp in region:((t,c,r,rp) in mTechProcAggRegion)}(vTechInp[t,c,rp,y,s,wy]*(pTechCinp2ginp[t,c,r,y,s]*prod{(wth1,wk1,wk2) in mTechWeatherCinp2ginp: wk1 == t and wk2 == c}(pTechWeatherCinp2ginp[wth1,t,c]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw])))))+sum{sp in timeslice:((t,c,s,sp) in mTechProcAggTimeslice)}(pTimesliceAgg[y,s,sp]*vTechInp[t,c,r,y,sp,wy]*(pTechCinp2ginp[t,c,r,y,s]*prod{(wth1,wk1,wk2) in mTechWeatherCinp2ginp: wk1 == t and wk2 == c}(pTechWeatherCinp2ginp[wth1,t,c]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw]))))))  =  sum{cp in comm:((t,gp,cp) in mTechGroupComm)}(sum{FORIF: (t,cp,r,y,s) in mvTechOut} (((vTechOut[t,cp,r,y,s,wy]) / ((pTechUse2cact[t,cp,r,y,s]*prod{(wth1,wk1,wk2) in mTechWeatherUse2cact: wk1 == t and wk2 == cp}(pTechWeatherUse2cact[wth1,t,cp]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw]))))*(pTechCact2cout[t,cp,r,y,s]*prod{(wth1,wk1,wk2) in mTechWeatherCact2cout: wk1 == t and wk2 == cp}(pTechWeatherCact2cout[wth1,t,cp]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw]))))))));

s.t.  eqTechShareInpLo{(t, r, g, c, y, s) in meqTechShareInpLo, wy in wyear: (wy,y) in mWyearYear}: sum{FORIF: (t,c,r,y,s) in mvTechInp} (vTechInp[t,c,r,y,s,wy])+sum{rp in region:((t,c,r,rp) in mTechProcAggRegion)}(vTechInp[t,c,rp,y,s,wy])+sum{sp in timeslice:((t,c,s,sp) in mTechProcAggTimeslice)}(pTimesliceAgg[y,s,sp]*vTechInp[t,c,r,y,sp,wy]) >= pTechShareLo[t,c,r,y,s]*sum{cp in comm:((t,g,cp) in mTechGroupComm)}(sum{FORIF: (t,cp,r,y,s) in mvTechInp} (vTechInp[t,cp,r,y,s,wy])+sum{rp in region:((t,cp,r,rp) in mTechProcAggRegion)}(vTechInp[t,cp,rp,y,s,wy])+sum{sp in timeslice:((t,cp,s,sp) in mTechProcAggTimeslice)}(pTimesliceAgg[y,s,sp]*vTechInp[t,cp,r,y,sp,wy]));
s.t.  eqTechShareInpFx{(t, r, g, c, y, s) in meqTechShareInpFx, wy in wyear: (wy,y) in mWyearYear}: sum{FORIF: (t,c,r,y,s) in mvTechInp} (vTechInp[t,c,r,y,s,wy])+sum{rp in region:((t,c,r,rp) in mTechProcAggRegion)}(vTechInp[t,c,rp,y,s,wy])+sum{sp in timeslice:((t,c,s,sp) in mTechProcAggTimeslice)}(pTimesliceAgg[y,s,sp]*vTechInp[t,c,r,y,sp,wy]) = pTechShareLo[t,c,r,y,s]*sum{cp in comm:((t,g,cp) in mTechGroupComm)}(sum{FORIF: (t,cp,r,y,s) in mvTechInp} (vTechInp[t,cp,r,y,s,wy])+sum{rp in region:((t,cp,r,rp) in mTechProcAggRegion)}(vTechInp[t,cp,rp,y,s,wy])+sum{sp in timeslice:((t,cp,s,sp) in mTechProcAggTimeslice)}(pTimesliceAgg[y,s,sp]*vTechInp[t,cp,r,y,sp,wy]));

s.t.  eqTechShareInpUp{(t, r, g, c, y, s) in meqTechShareInpUp, wy in wyear: (wy,y) in mWyearYear}: sum{FORIF: (t,c,r,y,s) in mvTechInp} (vTechInp[t,c,r,y,s,wy])+sum{rp in region:((t,c,r,rp) in mTechProcAggRegion)}(vTechInp[t,c,rp,y,s,wy])+sum{sp in timeslice:((t,c,s,sp) in mTechProcAggTimeslice)}(pTimesliceAgg[y,s,sp]*vTechInp[t,c,r,y,sp,wy]) <= pTechShareUp[t,c,r,y,s]*sum{cp in comm:((t,g,cp) in mTechGroupComm)}(sum{FORIF: (t,cp,r,y,s) in mvTechInp} (vTechInp[t,cp,r,y,s,wy])+sum{rp in region:((t,cp,r,rp) in mTechProcAggRegion)}(vTechInp[t,cp,rp,y,s,wy])+sum{sp in timeslice:((t,cp,s,sp) in mTechProcAggTimeslice)}(pTimesliceAgg[y,s,sp]*vTechInp[t,cp,r,y,sp,wy]));

s.t.  eqTechShareOutLo{(t, r, g, c, y, s) in meqTechShareOutLo, wy in wyear: (wy,y) in mWyearYear}: vTechOut[t,c,r,y,s,wy]  >=  pTechShareLo[t,c,r,y,s]*sum{cp in comm:((t,g,cp) in mTechGroupComm)}(sum{FORIF: (t,cp,r,y,s) in mvTechOut} (vTechOut[t,cp,r,y,s,wy]));
s.t.  eqTechShareOutFx{(t, r, g, c, y, s) in meqTechShareOutFx, wy in wyear: (wy,y) in mWyearYear}: vTechOut[t,c,r,y,s,wy]  =  pTechShareLo[t,c,r,y,s]*sum{cp in comm:((t,g,cp) in mTechGroupComm)}(sum{FORIF: (t,cp,r,y,s) in mvTechOut} (vTechOut[t,cp,r,y,s,wy]));

s.t.  eqTechShareOutUp{(t, r, g, c, y, s) in meqTechShareOutUp, wy in wyear: (wy,y) in mWyearYear}: vTechOut[t,c,r,y,s,wy] <=  pTechShareUp[t,c,r,y,s]*sum{cp in comm:((t,g,cp) in mTechGroupComm)}(sum{FORIF: (t,cp,r,y,s) in mvTechOut} (vTechOut[t,cp,r,y,s,wy]));

s.t.  eqTechAInp{(t, c, r, y, s) in meqTechAInp, wy in wyear: (wy,y) in mWyearYear}: sum{FORIF: (t,c,r,y,s) in mvTechAInp} (vTechAInp[t,c,r,y,s,wy])+sum{rp in region:((t,c,r,rp) in mTechProcAggRegion and (t,c,rp,y,s) in mvTechAInp)}(vTechAInp[t,c,rp,y,s,wy])  =  pTimesliceShare[s]*(sum{FORIF: (t,c,r,y,s) in mTechCap2AInp} ((vTechCap[t,r,y]*pTechCap2AInp[t,c,r,y,s]))+sum{FORIF: (t,c,r,y,s) in mTechNCap2AInp} ((vTechNewCap[t,r,y]*pTechNCap2AInp[t,c,r,y,s]))+sum{FORIF: (t,c,r,y,s) in mTechPho2AInp} ((sum{FORIF: (t,r,y) in mvTechPhaseOut} (vTechPhaseOut[t,r,y])*pTechPho2AInp[t,c,r,y,s]))+sum{FORIF: (t,c,r,y,s) in mTechRet2AInp} (((sum{FORIF: (t,r,y) in mvTechRetiredStock} (vTechRetiredStock[t,r,y])+sum{yp in year:((t,r,yp,y) in mvTechRetiredNewCap)}(vTechRetiredNewCap[t,r,yp,y]))*pTechRet2AInp[t,c,r,y,s])))+sum{sp in timeslice:((c,s,sp) in mCommTimesliceOrParent)}(pTimesliceAgg[y,s,sp]*(sum{FORIF: (t,c,r,y,sp) in mTechAct2AInp} ((vTechAct[t,r,y,sp,wy]*pTechAct2AInp[t,c,r,y,sp]))+sum{cp in comm:((t,c,cp,r,y,sp) in mTechCinp2AInp)}(pTechCinp2AInp[t,c,cp,r,y,sp]*vTechInp[t,cp,r,y,sp,wy])+sum{cp in comm:((t,c,cp,r,y,sp) in mTechCout2AInp)}(pTechCout2AInp[t,c,cp,r,y,sp]*vTechOut[t,cp,r,y,sp,wy])));

s.t.  eqTechAOut{(t, c, r, y, s) in meqTechAOut, wy in wyear: (wy,y) in mWyearYear}: sum{FORIF: (t,c,r,y,s) in mvTechAOut} (vTechAOut[t,c,r,y,s,wy])+sum{rp in region:((t,c,r,rp) in mTechProcAggRegion and (t,c,rp,y,s) in mvTechAOut)}(vTechAOut[t,c,rp,y,s,wy])  =  pTimesliceShare[s]*(sum{FORIF: (t,c,r,y,s) in mTechCap2AOut} ((vTechCap[t,r,y]*pTechCap2AOut[t,c,r,y,s]))+sum{FORIF: (t,c,r,y,s) in mTechNCap2AOut} ((vTechNewCap[t,r,y]*pTechNCap2AOut[t,c,r,y,s]))+sum{FORIF: (t,c,r,y,s) in mTechPho2AOut} ((sum{FORIF: (t,r,y) in mvTechPhaseOut} (vTechPhaseOut[t,r,y])*pTechPho2AOut[t,c,r,y,s]))+sum{FORIF: (t,c,r,y,s) in mTechRet2AOut} (((sum{FORIF: (t,r,y) in mvTechRetiredStock} (vTechRetiredStock[t,r,y])+sum{yp in year:((t,r,yp,y) in mvTechRetiredNewCap)}(vTechRetiredNewCap[t,r,yp,y]))*pTechRet2AOut[t,c,r,y,s])))+sum{sp in timeslice:((c,s,sp) in mCommTimesliceOrParent)}(pTimesliceAgg[y,s,sp]*(sum{FORIF: (t,c,r,y,sp) in mTechAct2AOut} ((vTechAct[t,r,y,sp,wy]*pTechAct2AOut[t,c,r,y,sp]))+sum{cp in comm:((t,c,cp,r,y,sp) in mTechCinp2AOut)}(pTechCinp2AOut[t,c,cp,r,y,sp]*vTechInp[t,cp,r,y,sp,wy])+sum{cp in comm:((t,c,cp,r,y,sp) in mTechCout2AOut)}(pTechCout2AOut[t,c,cp,r,y,sp]*vTechOut[t,cp,r,y,sp,wy])));

s.t.  eqTechAfLo{(t, r, y, s) in meqTechAfLo, wy in wyear: (wy,y) in mWyearYear}: pTechAfLo[t,r,y,s]*pTechCap2act[t]*vTechCap[t,r,y]*pTimesliceShare[s]*prod{wth1 in mTechWeatherAfLo_ix[t]}(pTechWeatherAfLo[wth1,t]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw]))) <=  vTechAct[t,r,y,s,wy];

s.t.  eqTechAfUp{(t, r, y, s) in meqTechAfUp, wy in wyear: (wy,y) in mWyearYear}: vTechAct[t,r,y,s,wy] <=  pTechAfUp[t,r,y,s]*pTechCap2act[t]*vTechCap[t,r,y]*pTimesliceShare[s]*prod{wth1 in mTechWeatherAfUp_ix[t]}(pTechWeatherAfUp[wth1,t]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw])));

s.t.  eqTechAfFx{(t, r, y, s) in meqTechAfFx, wy in wyear: (wy,y) in mWyearYear}: vTechAct[t,r,y,s,wy] =  pTechAfLo[t,r,y,s]*pTechCap2act[t]*vTechCap[t,r,y]*pTimesliceShare[s]*prod{wth1 in mTechWeatherAfLo_ix[t]}(pTechWeatherAfLo[wth1,t]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw])));

s.t.  eqTechAfsLo{(t, r, y, s) in meqTechAfsLo, wy in wyear: (wy,y) in mWyearYear}: pTechAfsLo[t,r,y,s]*pTechCap2act[t]*vTechCap[t,r,y]*pTimesliceShare[s]*prod{wth1 in mTechWeatherAfsLo_ix[t]}(pTechWeatherAfsLo[wth1,t]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw]))) <=  sum{sp in timeslice:((s,sp) in mTimesliceParentChildE)}(pTimesliceAgg[y,s,sp]*sum{FORIF: (t,r,y,sp) in mvTechAct} (vTechAct[t,r,y,sp,wy]));
s.t.  eqTechAfsFx{(t, r, y, s) in meqTechAfsFx, wy in wyear: (wy,y) in mWyearYear}: pTechAfsLo[t,r,y,s]*pTechCap2act[t]*vTechCap[t,r,y]*pTimesliceShare[s]*prod{wth1 in mTechWeatherAfsLo_ix[t]}(pTechWeatherAfsLo[wth1,t]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw]))) =  sum{sp in timeslice:((s,sp) in mTimesliceParentChildE)}(pTimesliceAgg[y,s,sp]*sum{FORIF: (t,r,y,sp) in mvTechAct} (vTechAct[t,r,y,sp,wy]));

s.t.  eqTechAfsUp{(t, r, y, s) in meqTechAfsUp, wy in wyear: (wy,y) in mWyearYear}: sum{sp in timeslice:((s,sp) in mTimesliceParentChildE)}(pTimesliceAgg[y,s,sp]*sum{FORIF: (t,r,y,sp) in mvTechAct} (vTechAct[t,r,y,sp,wy])) <= pTechAfsUp[t,r,y,s]*pTechCap2act[t]*vTechCap[t,r,y]*pTimesliceShare[s]*prod{wth1 in mTechWeatherAfsUp_ix[t]}(pTechWeatherAfsUp[wth1,t]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw])));

s.t.  eqTechRampUp{(t, r, y, s, sp) in mTechRampUp, wy in wyear: (wy,y) in mWyearYear}: (vTechAct[t,r,y,sp,wy]) * (pTimesliceShare[s]) / (pTimesliceShare[sp])-(vTechAct[t,r,y,s,wy]) <=  (pTimesliceShare[s]*pTimesliceShare[s]*pTechCap2act[t]*vTechCap[t,r,y]) / (pTechRampUp[t,r,y,s]);

s.t.  eqTechRampDown{(t, r, y, s, sp) in mTechRampDown, wy in wyear: (wy,y) in mWyearYear}: (vTechAct[t,r,y,s,wy])-(vTechAct[t,r,y,sp,wy]) * (pTimesliceShare[s]) / (pTimesliceShare[sp]) <=  (pTimesliceShare[s]*pTimesliceShare[s]*pTechCap2act[t]*vTechCap[t,r,y]) / (pTechRampDown[t,r,y,s]);

s.t.  eqTechActSng{(t, c, r, y, s) in meqTechActSng, wy in wyear: (wy,y) in mWyearYear}: vTechAct[t,r,y,s,wy]  =  (vTechOut[t,c,r,y,s,wy]) / ((pTechCact2cout[t,c,r,y,s]*prod{(wth1,wk1,wk2) in mTechWeatherCact2cout: wk1 == t and wk2 == c}(pTechWeatherCact2cout[wth1,t,c]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw])))));

s.t.  eqTechActGrp{(t, g, r, y, s) in meqTechActGrp, wy in wyear: (wy,y) in mWyearYear}: vTechAct[t,r,y,s,wy]  =  sum{c in comm:((t,g,c) in mTechGroupComm)}(sum{FORIF: (t,c,r,y,s) in mvTechOut} (((vTechOut[t,c,r,y,s,wy]) / ((pTechCact2cout[t,c,r,y,s]*prod{(wth1,wk1,wk2) in mTechWeatherCact2cout: wk1 == t and wk2 == c}(pTechWeatherCact2cout[wth1,t,c]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw]))))))));

s.t.  eqTechAfcOutLo{(t, r, c, y, s) in meqTechAfcOutLo, wy in wyear: (wy,y) in mWyearYear}: (pTechCact2cout[t,c,r,y,s]*prod{(wth1,wk1,wk2) in mTechWeatherCact2cout: wk1 == t and wk2 == c}(pTechWeatherCact2cout[wth1,t,c]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw]))))*pTechAfcLo[t,c,r,y,s]*pTechCap2act[t]*vTechCap[t,r,y]*pTimesliceShare[s]*prod{(wth1,wtt,wcc) in mTechWeatherAfcLo: wtt == t and wcc == c}(pTechWeatherAfcLo[wth1,t,c]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw]))) <=  vTechOut[t,c,r,y,s,wy];
s.t.  eqTechAfcOutFx{(t, r, c, y, s) in meqTechAfcOutFx, wy in wyear: (wy,y) in mWyearYear}: (pTechCact2cout[t,c,r,y,s]*prod{(wth1,wk1,wk2) in mTechWeatherCact2cout: wk1 == t and wk2 == c}(pTechWeatherCact2cout[wth1,t,c]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw]))))*pTechAfcLo[t,c,r,y,s]*pTechCap2act[t]*vTechCap[t,r,y]*pTimesliceShare[s]*prod{(wth1,wtt,wcc) in mTechWeatherAfcLo: wtt == t and wcc == c}(pTechWeatherAfcLo[wth1,t,c]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw]))) =  vTechOut[t,c,r,y,s,wy];

s.t.  eqTechAfcOutUp{(t, r, c, y, s) in meqTechAfcOutUp, wy in wyear: (wy,y) in mWyearYear}: vTechOut[t,c,r,y,s,wy] <=  (pTechCact2cout[t,c,r,y,s]*prod{(wth1,wk1,wk2) in mTechWeatherCact2cout: wk1 == t and wk2 == c}(pTechWeatherCact2cout[wth1,t,c]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw]))))*pTechAfcUp[t,c,r,y,s]*pTechCap2act[t]*vTechCap[t,r,y]*pTimesliceShare[s]*prod{(wth1,wtt,wcc) in mTechWeatherAfcUp: wtt == t and wcc == c}(pTechWeatherAfcUp[wth1,t,c]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw])));

s.t.  eqTechAfcInpLo{(t, r, c, y, s) in meqTechAfcInpLo, wy in wyear: (wy,y) in mWyearYear}: pTechAfcLo[t,c,r,y,s]*pTechCap2act[t]*vTechCap[t,r,y]*pTimesliceShare[s]*prod{(wth1,wtt,wcc) in mTechWeatherAfcLo: wtt == t and wcc == c}(pTechWeatherAfcLo[wth1,t,c]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw]))) <=  vTechInp[t,c,r,y,s,wy];
s.t.  eqTechAfcInpFx{(t, r, c, y, s) in meqTechAfcInpFx, wy in wyear: (wy,y) in mWyearYear}: pTechAfcLo[t,c,r,y,s]*pTechCap2act[t]*vTechCap[t,r,y]*pTimesliceShare[s]*prod{(wth1,wtt,wcc) in mTechWeatherAfcLo: wtt == t and wcc == c}(pTechWeatherAfcLo[wth1,t,c]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw]))) =  vTechInp[t,c,r,y,s,wy];

s.t.  eqTechAfcInpUp{(t, r, c, y, s) in meqTechAfcInpUp, wy in wyear: (wy,y) in mWyearYear}: vTechInp[t,c,r,y,s,wy] <=  pTechAfcUp[t,c,r,y,s]*pTechCap2act[t]*vTechCap[t,r,y]*pTimesliceShare[s]*prod{(wth1,wtt,wcc) in mTechWeatherAfcUp: wtt == t and wcc == c}(pTechWeatherAfcUp[wth1,t,c]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw])));

s.t.  eqTechCap{(t, r, y) in mTechSpan}: vTechCap[t,r,y]  =  vTechStockCap[t,r,y]+sum{yp in year:((t,r,yp,y) in mTechCohort)}(pPeriodLen[yp]*vTechNewCap[t,r,yp]-sum{ye in year:(((t,r,yp,ye) in mvTechRetiredNewCap and ordYear[y] >= ordYear[ye]))}(vTechRetiredNewCap[t,r,yp,ye]*pPeriodLen[ye]))+sum{tp in tech:((t,tp) in mTechVariant and (tp,r,y) in mTechSpan)}(pTechVariantWeight[tp]*vTechCap[tp,r,y]);

s.t.  eqTechCapLo{(t, r, y) in mTechCapLo}: vTechCap[t,r,y]  >=  pTechCapLo[t,r,y];
s.t.  eqTechCapFx{(t, r, y) in mTechCapFx}: vTechCap[t,r,y]  =  pTechCapLo[t,r,y];

s.t.  eqTechCapUp{(t, r, y) in mTechCapUp}: vTechCap[t,r,y] <=  pTechCapUp[t,r,y];

s.t.  eqTechNewCapLo{(t, r, y) in mTechNewCapLo}: vTechNewCap[t,r,y]  >=  pTechNewCapLo[t,r,y];
s.t.  eqTechNewCapFx{(t, r, y) in mTechNewCapFx}: vTechNewCap[t,r,y]  =  pTechNewCapLo[t,r,y];

s.t.  eqTechNewCapUp{(t, r, y) in mTechNewCapUp}: vTechNewCap[t,r,y] <=  pTechNewCapUp[t,r,y];

s.t.  eqTechRetiredNewCap{(t, r, y) in meqTechRetiredNewCap}: sum{yp in year:((t,r,y,yp) in mvTechRetiredNewCap)}(vTechRetiredNewCap[t,r,y,yp]*pPeriodLen[yp]) <=  vTechNewCap[t,r,y]*pPeriodLen[y];

s.t.  eqTechRetUp{(t, r, y) in mTechRetUp}: sum{FORIF: (t,r,y) in mvTechRetiredStock} (vTechRetiredStock[t,r,y])+sum{yp in year:((t,r,yp,y) in mvTechRetiredNewCap)}(vTechRetiredNewCap[t,r,yp,y]) <=  pTechRetUp[t,r,y];

s.t.  eqTechRetLo{(t, r, y) in mTechRetLo}: sum{FORIF: (t,r,y) in mvTechRetiredStock} (vTechRetiredStock[t,r,y])+sum{yp in year:((t,r,yp,y) in mvTechRetiredNewCap)}(vTechRetiredNewCap[t,r,yp,y])  >=  pTechRetLo[t,r,y];
s.t.  eqTechRetFx{(t, r, y) in mTechRetFx}: sum{FORIF: (t,r,y) in mvTechRetiredStock} (vTechRetiredStock[t,r,y])+sum{yp in year:((t,r,yp,y) in mvTechRetiredNewCap)}(vTechRetiredNewCap[t,r,yp,y])  =  pTechRetLo[t,r,y];

s.t.  eqTechRetCost{(t, r, y) in mTechRetCost}: vTechRetCost[t,r,y]  =  pTechRetCost[t,r,y]*sum{FORIF: (t,r,y) in mvTechRetiredStock} (vTechRetiredStock[t,r,y])+sum{yp in year:((t,r,yp,y) in mvTechRetiredNewCap)}(pTechRetCost[t,r,y]*sum{FORIF: (t,r,yp,y) in mvTechRetiredNewCap} (vTechRetiredNewCap[t,r,yp,y]));

s.t.  eqTechPhaseOut{(t, r, y) in mvTechPhaseOut}: vTechPhaseOut[t,r,y]*pPeriodLen[y]  =  sum{yp in year:(((yp,y) in mMilestoneNext and (t,r,yp) in mTechSpan))}(vTechCap[t,r,yp])-vTechCap[t,r,y]+sum{FORIF: (t,r,y) in mTechNew} (vTechNewCap[t,r,y])*pPeriodLen[y]-(sum{FORIF: (t,r,y) in mvTechRetiredStock} (vTechRetiredStock[t,r,y])+sum{yp in year:((t,r,yp,y) in mvTechRetiredNewCap)}(vTechRetiredNewCap[t,r,yp,y]))*pPeriodLen[y]+(pTechStockNew[t,r,y]+sum{FORIF: y in mMilestoneFirst}(pTechStock[t,r,y]));

s.t.  eqTechStockCap{(t, r, y) in mTechSpan}: vTechStockCap[t,r,y]  =  pTechStockSurv[t,r,y]*sum{yp in year:(((yp,y) in mMilestoneNext and (t,r,yp) in mTechSpan))}(vTechStockCap[t,r,yp])+(pTechStockNew[t,r,y]+sum{FORIF: y in mMilestoneFirst}(pTechStock[t,r,y]))-sum{FORIF: (t,r,y) in mvTechRetiredStock} (vTechRetiredStock[t,r,y])*pPeriodLen[y];

s.t.  eqTechStockPhaseOut{(t, r, y) in mvTechPhaseOut}: vTechStockPhaseOut[t,r,y]*pPeriodLen[y]  =  (1-pTechStockSurv[t,r,y])*sum{yp in year:(((yp,y) in mMilestoneNext and (t,r,yp) in mTechSpan))}(vTechStockCap[t,r,yp]);

s.t.  eqStoragePhaseOut{(st1, r, y) in mvStoragePhaseOut}: vStoragePhaseOut[st1,r,y]*pPeriodLen[y]  =  sum{yp in year:(((yp,y) in mMilestoneNext and (st1,r,yp) in mStorageSpan))}(vStorageStgCap[st1,r,yp])-vStorageStgCap[st1,r,y]+sum{FORIF: (st1,r,y) in mStorageStgNew} (vStorageStgNewCap[st1,r,y])*pPeriodLen[y]-(sum{FORIF: (st1,r,y) in mvStorageRetiredStock} (vStorageStgRetiredStock[st1,r,y])+sum{yp in year:((st1,r,yp,y) in mvStorageRetiredNewCap)}(vStorageStgRetiredNewCap[st1,r,yp,y]))*pPeriodLen[y]+(pStorageStgStockNew[st1,r,y]+sum{FORIF: y in mMilestoneFirst}(pStorageStgStock[st1,r,y]));

s.t.  eqStorageStockPhaseOut{(st1, r, y) in mvStoragePhaseOut}: vStorageStockPhaseOut[st1,r,y]*pPeriodLen[y]  =  (1-pStorageStgStockSurv[st1,r,y])*sum{yp in year:(((yp,y) in mMilestoneNext and (st1,r,yp) in mStorageSpan))}(vStorageStgStockCap[st1,r,yp]);

s.t.  eqStorageOutRetiredNewCap{(st1, r, y) in meqStorageRetiredNewCap}: sum{yp in year:((st1,r,y,yp) in mvStorageRetiredNewCap)}(vStorageOutRetiredNewCap[st1,r,y,yp]*pPeriodLen[yp]) <=  vStorageOutNewCap[st1,r,y]*pPeriodLen[y];

s.t.  eqStorageOutStockCap{(st1, r, y) in mStorageOutCap}: vStorageOutStockCap[st1,r,y]  =  pStorageOutStockSurv[st1,r,y]*sum{yp in year:(((yp,y) in mMilestoneNext and (st1,r,yp) in mStorageOutCap))}(vStorageOutStockCap[st1,r,yp])+(pStorageOutStockNew[st1,r,y]+sum{FORIF: y in mMilestoneFirst}(pStorageOutStock[st1,r,y]))-sum{FORIF: (st1,r,y) in mvStorageRetiredStock} (vStorageOutRetiredStock[st1,r,y])*pPeriodLen[y];

s.t.  eqStorageOutRetUp{(st1, r, y) in mStorageOutRetUp}: sum{FORIF: (st1,r,y) in mvStorageRetiredStock} (vStorageOutRetiredStock[st1,r,y])+sum{yp in year:((st1,r,yp,y) in mvStorageRetiredNewCap)}(vStorageOutRetiredNewCap[st1,r,yp,y]) <=  pStorageOutRetUp[st1,r,y];

s.t.  eqStorageOutRetLo{(st1, r, y) in mStorageOutRetLo}: sum{FORIF: (st1,r,y) in mvStorageRetiredStock} (vStorageOutRetiredStock[st1,r,y])+sum{yp in year:((st1,r,yp,y) in mvStorageRetiredNewCap)}(vStorageOutRetiredNewCap[st1,r,yp,y])  >=  pStorageOutRetLo[st1,r,y];
s.t.  eqStorageOutRetFx{(st1, r, y) in mStorageOutRetFx}: sum{FORIF: (st1,r,y) in mvStorageRetiredStock} (vStorageOutRetiredStock[st1,r,y])+sum{yp in year:((st1,r,yp,y) in mvStorageRetiredNewCap)}(vStorageOutRetiredNewCap[st1,r,yp,y])  =  pStorageOutRetLo[st1,r,y];

s.t.  eqStorageInpRetiredNewCap{(st1, r, y) in meqStorageRetiredNewCap}: sum{yp in year:((st1,r,y,yp) in mvStorageRetiredNewCap)}(vStorageInpRetiredNewCap[st1,r,y,yp]*pPeriodLen[yp]) <=  vStorageInpNewCap[st1,r,y]*pPeriodLen[y];

s.t.  eqStorageInpStockCap{(st1, r, y) in mStorageInpCap}: vStorageInpStockCap[st1,r,y]  =  pStorageInpStockSurv[st1,r,y]*sum{yp in year:(((yp,y) in mMilestoneNext and (st1,r,yp) in mStorageInpCap))}(vStorageInpStockCap[st1,r,yp])+(pStorageInpStockNew[st1,r,y]+sum{FORIF: y in mMilestoneFirst}(pStorageInpStock[st1,r,y]))-sum{FORIF: (st1,r,y) in mvStorageRetiredStock} (vStorageInpRetiredStock[st1,r,y])*pPeriodLen[y];

s.t.  eqStorageInpRetUp{(st1, r, y) in mStorageInpRetUp}: sum{FORIF: (st1,r,y) in mvStorageRetiredStock} (vStorageInpRetiredStock[st1,r,y])+sum{yp in year:((st1,r,yp,y) in mvStorageRetiredNewCap)}(vStorageInpRetiredNewCap[st1,r,yp,y]) <=  pStorageInpRetUp[st1,r,y];

s.t.  eqStorageInpRetLo{(st1, r, y) in mStorageInpRetLo}: sum{FORIF: (st1,r,y) in mvStorageRetiredStock} (vStorageInpRetiredStock[st1,r,y])+sum{yp in year:((st1,r,yp,y) in mvStorageRetiredNewCap)}(vStorageInpRetiredNewCap[st1,r,yp,y])  >=  pStorageInpRetLo[st1,r,y];
s.t.  eqStorageInpRetFx{(st1, r, y) in mStorageInpRetFx}: sum{FORIF: (st1,r,y) in mvStorageRetiredStock} (vStorageInpRetiredStock[st1,r,y])+sum{yp in year:((st1,r,yp,y) in mvStorageRetiredNewCap)}(vStorageInpRetiredNewCap[st1,r,yp,y])  =  pStorageInpRetLo[st1,r,y];

s.t.  eqStorageStgRetiredNewCap{(st1, r, y) in meqStorageRetiredNewCap}: sum{yp in year:((st1,r,y,yp) in mvStorageRetiredNewCap)}(vStorageStgRetiredNewCap[st1,r,y,yp]*pPeriodLen[yp]) <=  vStorageStgNewCap[st1,r,y]*pPeriodLen[y];

s.t.  eqStorageStgStockCap{(st1, r, y) in mStorageStgCap}: vStorageStgStockCap[st1,r,y]  =  pStorageStgStockSurv[st1,r,y]*sum{yp in year:(((yp,y) in mMilestoneNext and (st1,r,yp) in mStorageStgCap))}(vStorageStgStockCap[st1,r,yp])+(pStorageStgStockNew[st1,r,y]+sum{FORIF: y in mMilestoneFirst}(pStorageStgStock[st1,r,y]))-sum{FORIF: (st1,r,y) in mvStorageRetiredStock} (vStorageStgRetiredStock[st1,r,y])*pPeriodLen[y];

s.t.  eqStorageStgRetUp{(st1, r, y) in mStorageStgRetUp}: sum{FORIF: (st1,r,y) in mvStorageRetiredStock} (vStorageStgRetiredStock[st1,r,y])+sum{yp in year:((st1,r,yp,y) in mvStorageRetiredNewCap)}(vStorageStgRetiredNewCap[st1,r,yp,y]) <=  pStorageStgRetUp[st1,r,y];

s.t.  eqStorageStgRetLo{(st1, r, y) in mStorageStgRetLo}: sum{FORIF: (st1,r,y) in mvStorageRetiredStock} (vStorageStgRetiredStock[st1,r,y])+sum{yp in year:((st1,r,yp,y) in mvStorageRetiredNewCap)}(vStorageStgRetiredNewCap[st1,r,yp,y])  >=  pStorageStgRetLo[st1,r,y];
s.t.  eqStorageStgRetFx{(st1, r, y) in mStorageStgRetFx}: sum{FORIF: (st1,r,y) in mvStorageRetiredStock} (vStorageStgRetiredStock[st1,r,y])+sum{yp in year:((st1,r,yp,y) in mvStorageRetiredNewCap)}(vStorageStgRetiredNewCap[st1,r,yp,y])  =  pStorageStgRetLo[st1,r,y];

s.t.  eqStorageRetCost{(st1, r, y) in mStorageRetCost}: vStorageRetCost[st1,r,y]  =  pStorageOutRetCost[st1,r,y]*(sum{FORIF: (st1,r,y) in mvStorageRetiredStock} (vStorageOutRetiredStock[st1,r,y])+sum{yp in year:((st1,r,yp,y) in mvStorageRetiredNewCap)}(vStorageOutRetiredNewCap[st1,r,yp,y]))+pStorageInpRetCost[st1,r,y]*(sum{FORIF: (st1,r,y) in mvStorageRetiredStock} (vStorageInpRetiredStock[st1,r,y])+sum{yp in year:((st1,r,yp,y) in mvStorageRetiredNewCap)}(vStorageInpRetiredNewCap[st1,r,yp,y]))+pStorageStgRetCost[st1,r,y]*(sum{FORIF: (st1,r,y) in mvStorageRetiredStock} (vStorageStgRetiredStock[st1,r,y])+sum{yp in year:((st1,r,yp,y) in mvStorageRetiredNewCap)}(vStorageStgRetiredNewCap[st1,r,yp,y]));

s.t.  eqTradeRetiredNewCap{(t1, y) in meqTradeRetiredNewCap}: sum{yp in year:((t1,y,yp) in mvTradeRetiredNewCap)}(vTradeRetiredNewCap[t1,y,yp]*pPeriodLen[yp]) <=  vTradeNewCap[t1,y]*pPeriodLen[y];

s.t.  eqTradeStockCap{(t1, y) in mTradeSpan}: vTradeStockCap[t1,y]  =  pTradeStockSurv[t1,y]*sum{yp in year:(((yp,y) in mMilestoneNext and (t1,yp) in mTradeSpan))}(vTradeStockCap[t1,yp])+(pTradeStockNew[t1,y]+sum{FORIF: y in mMilestoneFirst}(pTradeStock[t1,y]))-sum{FORIF: (t1,y) in mvTradeRetiredStock} (vTradeRetiredStock[t1,y])*pPeriodLen[y];

s.t.  eqTradePhaseOut{(t1, y) in mvTradePhaseOut}: vTradePhaseOut[t1,y]*pPeriodLen[y]  =  sum{yp in year:(((yp,y) in mMilestoneNext and (t1,yp) in mTradeSpan))}(vTradeCap[t1,yp])-vTradeCap[t1,y]+vTradeNewCap[t1,y]*pPeriodLen[y]-(sum{FORIF: (t1,y) in mvTradeRetiredStock} (vTradeRetiredStock[t1,y])+sum{yp in year:((t1,yp,y) in mvTradeRetiredNewCap)}(vTradeRetiredNewCap[t1,yp,y]))*pPeriodLen[y]+(pTradeStockNew[t1,y]+sum{FORIF: y in mMilestoneFirst}(pTradeStock[t1,y]));

s.t.  eqTradeStockPhaseOut{(t1, y) in mvTradePhaseOut}: vTradeStockPhaseOut[t1,y]*pPeriodLen[y]  =  (1-pTradeStockSurv[t1,y])*sum{yp in year:(((yp,y) in mMilestoneNext and (t1,yp) in mTradeSpan))}(vTradeStockCap[t1,yp]);

s.t.  eqTradeRetUp{(t1, y) in mTradeRetUp}: sum{FORIF: (t1,y) in mvTradeRetiredStock} (vTradeRetiredStock[t1,y])+sum{yp in year:((t1,yp,y) in mvTradeRetiredNewCap)}(vTradeRetiredNewCap[t1,yp,y]) <=  pTradeRetUp[t1,y];

s.t.  eqTradeRetLo{(t1, y) in mTradeRetLo}: sum{FORIF: (t1,y) in mvTradeRetiredStock} (vTradeRetiredStock[t1,y])+sum{yp in year:((t1,yp,y) in mvTradeRetiredNewCap)}(vTradeRetiredNewCap[t1,yp,y])  >=  pTradeRetLo[t1,y];
s.t.  eqTradeRetFx{(t1, y) in mTradeRetFx}: sum{FORIF: (t1,y) in mvTradeRetiredStock} (vTradeRetiredStock[t1,y])+sum{yp in year:((t1,yp,y) in mvTradeRetiredNewCap)}(vTradeRetiredNewCap[t1,yp,y])  =  pTradeRetLo[t1,y];

s.t.  eqTradeRetCost{(t1, r, y) in mTradeRetCost}: vTradeRetCost[t1,r,y]  =  pTradeRetCost[t1,r,y]*(sum{FORIF: (t1,y) in mvTradeRetiredStock} (vTradeRetiredStock[t1,y])+sum{yp in year:((t1,yp,y) in mvTradeRetiredNewCap)}(vTradeRetiredNewCap[t1,yp,y]));

# [eac-fix] pTechEac applies to NEW capacity only. Reverted from the simplified
# "pEac*total-capacity" rewrite (which charged annuity on pre-existing stock too)
# back to the legacy vintaged form: sum over still-alive new-capacity vintages.
# OLD: s.t.  eqTechEac{(t, r, y) in mTechSpan}: vTechEac[t,r,y]  =  pTechEac[t,r,y]*vTechCap[t,r,y];
# [payback] The annuity is charged over the COST-RECOVERY period: pTechPayback
# where the user set one, otherwise the operational life as before. Written as a
# boolean disjunction rather than if-then-else, which in MathProg is a numeric
# expression and cannot stand where a logical one is expected. eqTechCap keeps
# pTechOlife -- the technical life still governs when capacity operates.
# vTechNewCap is an annual build rate; pPeriodLen[yp] converts it to the
# vintage's standing capacity (the same accumulation as eqTechCap), so the
# annuity is charged per MW standing, not per MW/yr of build rate.
s.t.  eqTechEac{(t, r, y) in mTechEac}: vTechEac[t,r,y]  =  sum{yp in year:((t,r,yp,y) in mTechEacCohort)}(pTechEac[t,r,yp]*(pPeriodLen[yp]*vTechNewCap[t,r,yp]-sum{ye in year:(((t,r,yp,ye) in mvTechRetiredNewCap and ordYear[y] >= ordYear[ye]))}(vTechRetiredNewCap[t,r,yp,ye]*pPeriodLen[ye])));

s.t.  eqTechInv{(t, r, y) in mTechInv}: vTechInv[t,r,y]  =  pTechInvcost[t,r,y]*vTechNewCap[t,r,y];

s.t.  eqTechFixom{(t, r, y) in mTechFixom}: vTechFixom[t,r,y]  =  pTechFixom[t,r,y]*vTechCap[t,r,y];

s.t.  eqTechVarom{(t, r, y) in mTechVarom}: vTechVarom[t,r,y]  =  sum{s in timeslice:((t,s) in mTechTimeslice)}(pTechVarom[t,r,y,s]*pTimesliceWeight[y,s]*sum{wy in wyear: (wy,y) in mWyearYear}(pWyearWeight[wy,y]*vTechAct[t,r,y,s,wy])+sum{c in comm:((t,c) in mTechInpComm)}(pTechCvarom[t,c,r,y,s]*pTimesliceWeight[y,s]*sum{wy in wyear: (wy,y) in mWyearYear}(pWyearWeight[wy,y]*vTechInp[t,c,r,y,s,wy]))+sum{c in comm:((t,c) in mTechOutComm)}(pTechCvarom[t,c,r,y,s]*pTimesliceWeight[y,s]*sum{wy in wyear: (wy,y) in mWyearYear}(pWyearWeight[wy,y]*vTechOut[t,c,r,y,s,wy]))+sum{c in comm, rp in region:((t,c,r,rp) in mTechProcAggRegion)}(pTechCvarom[t,c,r,y,s]*pTimesliceWeight[y,s]*(sum{FORIF: (t,c,rp,y,s) in mvTechInp} (sum{wy in wyear: (wy,y) in mWyearYear}(pWyearWeight[wy,y]*vTechInp[t,c,rp,y,s,wy]))+sum{FORIF: (t,c,rp,y,s) in mvTechOut} (sum{wy in wyear: (wy,y) in mWyearYear}(pWyearWeight[wy,y]*vTechOut[t,c,rp,y,s,wy]))))+sum{c in comm, sp in timeslice:((t,c,s,sp) in mTechProcAggTimeslice)}(pTechCvarom[t,c,r,y,s]*pTimesliceWeight[y,sp]*sum{FORIF: (t,c,r,y,sp) in mvTechInp} (sum{wy in wyear: (wy,y) in mWyearYear}(pWyearWeight[wy,y]*vTechInp[t,c,r,y,sp,wy]))))+sum{c in comm,s in timeslice:((t,c,r,y,s) in mvTechAOut)}(pTechAvarom[t,c,r,y,s]*pTimesliceWeight[y,s]*sum{wy in wyear: (wy,y) in mWyearYear}(pWyearWeight[wy,y]*vTechAOut[t,c,r,y,s,wy]))+sum{c in comm,s in timeslice:((t,c,r,y,s) in mvTechAInp)}(pTechAvarom[t,c,r,y,s]*pTimesliceWeight[y,s]*sum{wy in wyear: (wy,y) in mWyearYear}(pWyearWeight[wy,y]*vTechAInp[t,c,r,y,s,wy]));

s.t.  eqSupAvaUp{(s1, c, r, y, s) in mSupAvaUp, wy in wyear: (wy,y) in mWyearYear}: vSupOut[s1,c,r,y,s,wy] <=  pSupAvaUp[s1,c,r,y,s]*prod{wth1 in mSupWeatherUp_ix[s1]}(pSupWeatherUp[wth1,s1]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw])));

s.t.  eqSupAvaLo{(s1, c, r, y, s) in meqSupAvaLo, wy in wyear: (wy,y) in mWyearYear}: vSupOut[s1,c,r,y,s,wy]  >=  pSupAvaLo[s1,c,r,y,s]*prod{wth1 in mSupWeatherLo_ix[s1]}(pSupWeatherLo[wth1,s1]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw])));
s.t.  eqSupAvaFx{(s1, c, r, y, s) in meqSupAvaFx, wy in wyear: (wy,y) in mWyearYear}: vSupOut[s1,c,r,y,s,wy]  =  pSupAvaLo[s1,c,r,y,s]*prod{wth1 in mSupWeatherLo_ix[s1]}(pSupWeatherLo[wth1,s1]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw])));

s.t.  eqSupReserve{(s1, c, r) in mvSupReserve}: vSupReserve[s1,c,r]  =  sum{y in year,s in timeslice:((s1,c,r,y,s) in mSupAva)}(pPeriodLen[y]*pTimesliceWeight[y,s]*sum{wy in wyear: (wy,y) in mWyearYear}(pWyearWeight[wy,y]*vSupOut[s1,c,r,y,s,wy]));

s.t.  eqSupReserveUp{(s1, c, r) in mSupReserveUp}: vSupReserve[s1,c,r] <=  pSupReserveUp[s1,c,r];

s.t.  eqSupReserveLo{(s1, c, r) in meqSupReserveLo}: vSupReserve[s1,c,r]  >=  pSupReserveLo[s1,c,r];
s.t.  eqSupReserveFx{(s1, c, r) in meqSupReserveFx}: vSupReserve[s1,c,r]  =  pSupReserveLo[s1,c,r];

s.t.  eqSupCost{(s1, r, y) in mvSupCost}: vSupCost[s1,r,y]  =  sum{c in comm,s in timeslice:((s1,c,r,y,s) in mSupAva)}(pSupCost[s1,c,r,y,s]*pTimesliceWeight[y,s]*sum{wy in wyear: (wy,y) in mWyearYear}(pWyearWeight[wy,y]*vSupOut[s1,c,r,y,s,wy]));

s.t.  eqDemInp{(c, r, y, s) in mvDemInp, wy in wyear: (wy,y) in mWyearYear}: vDemInp[c,r,y,s,wy]  =  sum{d in dem:((d,c) in mDemComm)}(pDemand[d,c,r,y,s]*pDemScale[d,r,y]*prod{wth1 in mDemWeather_ix[d]}(pDemWeather[wth1,d]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw]))));

s.t.  eqAggOutTot{(c, r, y, s) in mAggOut, wy in wyear: (wy,y) in mWyearYear}: vAggOutTot[c,r,y,s,wy]  =  sum{cp in comm:((c,cp) in mAggregateFactor)}(pAggregateFactor[c,cp]*sum{FORIF: (cp,r,y,s) in mvOutTot} (vOutTot[cp,r,y,s,wy]));

s.t.  eqEmsFuelTot{(c, r, y, s) in mEmsFuelTot, wy in wyear: (wy,y) in mWyearYear}: vEmsFuelTot[c,r,y,s,wy]  =  sum{cp in comm:((pEmissionFactor[c,cp]>0))}(pEmissionFactor[c,cp]*sum{t in tech:((t,cp) in mTechInpComm)}(pTechEmisComm[t,cp]*sum{sp in timeslice:((c,s,sp) in mCommTimesliceOrParent)}(pTimesliceAgg[y,s,sp]*sum{FORIF: (t,c,cp,r,y,sp) in mTechEmsFuel} (vTechInp[t,cp,r,y,sp,wy]))));

s.t.  eqStorageAInp{(st1, c, r, y, s) in meqStorageAInp, wy in wyear: (wy,y) in mWyearYear}: sum{FORIF: (st1,c,r,y,s) in mvStorageAInp} (vStorageAInp[st1,c,r,y,s,wy])+sum{rp in region:((st1,c,r,rp) in mStorageProcAggRegion and (st1,c,rp,y,s) in mvStorageAInp)}(vStorageAInp[st1,c,rp,y,s,wy])  =  pTimesliceShare[s]*(sum{FORIF: (st1,c,r,y,s) in mStorageOutCap2AInp} ((pStorageOutCap2AInp[st1,c,r,y,s]*vStorageOutCap[st1,r,y]))+sum{FORIF: (st1,c,r,y,s) in mStorageOutNCap2AInp} ((pStorageOutNCap2AInp[st1,c,r,y,s]*vStorageOutNewCap[st1,r,y]))+sum{FORIF: (st1,c,r,y,s) in mStorageInpCap2AInp} ((pStorageInpCap2AInp[st1,c,r,y,s]*vStorageInpCap[st1,r,y]))+sum{FORIF: (st1,c,r,y,s) in mStorageInpNCap2AInp} ((pStorageInpNCap2AInp[st1,c,r,y,s]*vStorageInpNewCap[st1,r,y]))+sum{FORIF: (st1,c,r,y,s) in mStorageStgCap2AInp} ((pStorageStgCap2AInp[st1,c,r,y,s]*vStorageStgCap[st1,r,y]))+sum{FORIF: (st1,c,r,y,s) in mStorageStgNCap2AInp} ((pStorageStgNCap2AInp[st1,c,r,y,s]*vStorageStgNewCap[st1,r,y]))+sum{FORIF: (st1,c,r,y,s) in mStoragePho2AInp} ((pStoragePho2AInp[st1,c,r,y,s]*sum{FORIF: (st1,r,y) in mvStoragePhaseOut} (vStoragePhaseOut[st1,r,y])))+sum{FORIF: (st1,c,r,y,s) in mStorageRet2AInp} ((pStorageRet2AInp[st1,c,r,y,s]*(sum{FORIF: (st1,r,y) in mvStorageRetiredStock} (vStorageOutRetiredStock[st1,r,y])+sum{yp in year:((st1,r,yp,y) in mvStorageRetiredNewCap)}(vStorageOutRetiredNewCap[st1,r,yp,y])))))+sum{sp in timeslice:((c,s,sp) in mCommTimesliceOrParent)}(pTimesliceAgg[y,s,sp]*(sum{cp in comm:((st1,cp) in mStorageStgComm)}(sum{FORIF: (st1,c,r,y,sp) in mStorageStg2AInp} ((pStorageStg2AInp[st1,c,r,y,sp]*vStorageLevel[st1,cp,r,y,sp,wy])))+sum{cp in comm:((st1,cp) in mStorageInpComm)}(sum{FORIF: (st1,c,r,y,sp) in mStorageCinp2AInp} ((pStorageCinp2AInp[st1,c,r,y,sp]*vStorageInp[st1,cp,r,y,sp,wy])))+sum{cp in comm:((st1,cp) in mStorageOutComm)}(sum{FORIF: (st1,c,r,y,sp) in mStorageCout2AInp} ((pStorageCout2AInp[st1,c,r,y,sp]*vStorageOut[st1,cp,r,y,sp,wy])))));

s.t.  eqStorageAOut{(st1, c, r, y, s) in meqStorageAOut, wy in wyear: (wy,y) in mWyearYear}: sum{FORIF: (st1,c,r,y,s) in mvStorageAOut} (vStorageAOut[st1,c,r,y,s,wy])+sum{rp in region:((st1,c,r,rp) in mStorageProcAggRegion and (st1,c,rp,y,s) in mvStorageAOut)}(vStorageAOut[st1,c,rp,y,s,wy])  =  pTimesliceShare[s]*(sum{FORIF: (st1,c,r,y,s) in mStorageOutCap2AOut} ((pStorageOutCap2AOut[st1,c,r,y,s]*vStorageOutCap[st1,r,y]))+sum{FORIF: (st1,c,r,y,s) in mStorageOutNCap2AOut} ((pStorageOutNCap2AOut[st1,c,r,y,s]*vStorageOutNewCap[st1,r,y]))+sum{FORIF: (st1,c,r,y,s) in mStorageInpCap2AOut} ((pStorageInpCap2AOut[st1,c,r,y,s]*vStorageInpCap[st1,r,y]))+sum{FORIF: (st1,c,r,y,s) in mStorageInpNCap2AOut} ((pStorageInpNCap2AOut[st1,c,r,y,s]*vStorageInpNewCap[st1,r,y]))+sum{FORIF: (st1,c,r,y,s) in mStorageStgCap2AOut} ((pStorageStgCap2AOut[st1,c,r,y,s]*vStorageStgCap[st1,r,y]))+sum{FORIF: (st1,c,r,y,s) in mStorageStgNCap2AOut} ((pStorageStgNCap2AOut[st1,c,r,y,s]*vStorageStgNewCap[st1,r,y]))+sum{FORIF: (st1,c,r,y,s) in mStoragePho2AOut} ((pStoragePho2AOut[st1,c,r,y,s]*sum{FORIF: (st1,r,y) in mvStoragePhaseOut} (vStoragePhaseOut[st1,r,y])))+sum{FORIF: (st1,c,r,y,s) in mStorageRet2AOut} ((pStorageRet2AOut[st1,c,r,y,s]*(sum{FORIF: (st1,r,y) in mvStorageRetiredStock} (vStorageOutRetiredStock[st1,r,y])+sum{yp in year:((st1,r,yp,y) in mvStorageRetiredNewCap)}(vStorageOutRetiredNewCap[st1,r,yp,y])))))+sum{sp in timeslice:((c,s,sp) in mCommTimesliceOrParent)}(pTimesliceAgg[y,s,sp]*(sum{cp in comm:((st1,cp) in mStorageStgComm)}(sum{FORIF: (st1,c,r,y,sp) in mStorageStg2AOut} ((pStorageStg2AOut[st1,c,r,y,sp]*vStorageLevel[st1,cp,r,y,sp,wy])))+sum{cp in comm:((st1,cp) in mStorageInpComm)}(sum{FORIF: (st1,c,r,y,sp) in mStorageCinp2AOut} ((pStorageCinp2AOut[st1,c,r,y,sp]*vStorageInp[st1,cp,r,y,sp,wy])))+sum{cp in comm:((st1,cp) in mStorageOutComm)}(sum{FORIF: (st1,c,r,y,sp) in mStorageCout2AOut} ((pStorageCout2AOut[st1,c,r,y,sp]*vStorageOut[st1,cp,r,y,sp,wy])))));

s.t.  eqStorageLevel{(st1, c, r, y, sp, s) in meqStorageLevel, wy in wyear: (wy,y) in mWyearYear}: vStorageLevel[st1,c,r,y,s,wy]  =  pStorageStartLevel[st1,c,r,y,s]+sum{FORIF: (st1,r,y) in mStorageStgNew} ((pStorageNCap2Stg[st1,c,r,y,s]*vStorageStgNewCap[st1,r,y]))+sum{ci in comm:((st1,ci,r,y,sp) in mvStorageInp)}((pStorageInpEff[st1,ci,r,y,sp]*prod{(wth1,wk1) in mStorageWeatherInpEff: wk1 == st1}(pStorageWeatherInpEff[wth1,st1]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[sp]}(pWeather[wth1,wy,rw,y,sw]))))*vStorageInp[st1,ci,r,y,sp,wy])+sum{ci in comm, rp in region:((st1,ci,r,rp) in mStorageProcAggRegion)}((pStorageInpEff[st1,ci,rp,y,sp]*prod{(wth1,wk1) in mStorageWeatherInpEff: wk1 == st1}(pStorageWeatherInpEff[wth1,st1]*sum{rw in region:((wth1,rp,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[sp]}(pWeather[wth1,wy,rw,y,sw]))))*vStorageInp[st1,ci,rp,y,sp,wy])+(((pStorageStgEff[st1,c,r,y,s]*prod{(wth1,wk1) in mStorageWeatherStgEff: wk1 == st1}(pStorageWeatherStgEff[wth1,st1]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw])))))^(pTimesliceShare[s]))*vStorageLevel[st1,c,r,y,sp,wy]-sum{co in comm:((st1,co,r,y,sp) in mvStorageOut)}((vStorageOut[st1,co,r,y,sp,wy]) / ((pStorageOutEff[st1,co,r,y,sp]*prod{(wth1,wk1) in mStorageWeatherOutEff: wk1 == st1}(pStorageWeatherOutEff[wth1,st1]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[sp]}(pWeather[wth1,wy,rw,y,sw]))))));

# [duration] now a BOUND on (stg, region, year): AfLo takes the LOWER ratio,
# AfUp the UPPER. defVal [1,1] keeps a storage that says nothing tied at 1 h.
s.t.  eqStorageAfLo{(st1, c, r, y, s) in meqStorageAfLo, wy in wyear: (wy,y) in mWyearYear}: vStorageLevel[st1,c,r,y,s,wy]  >=  pStorageAfLo[st1,r,y,s]*(sum{FORIF: (st1,r,y) in mStorageStgCap} (vStorageStgCap[st1,r,y]))*prod{wth1 in mStorageWeatherAfLo_ix[st1]}(pStorageWeatherAfLo[wth1,st1]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw])));
s.t.  eqStorageAfFx{(st1, c, r, y, s) in meqStorageAfFx, wy in wyear: (wy,y) in mWyearYear}: vStorageLevel[st1,c,r,y,s,wy]  =  pStorageAfLo[st1,r,y,s]*(sum{FORIF: (st1,r,y) in mStorageStgCap} (vStorageStgCap[st1,r,y]))*prod{wth1 in mStorageWeatherAfLo_ix[st1]}(pStorageWeatherAfLo[wth1,st1]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw])));

s.t.  eqStorageAfUp{(st1, c, r, y, s) in meqStorageAfUp, wy in wyear: (wy,y) in mWyearYear}: vStorageLevel[st1,c,r,y,s,wy] <=  pStorageAfUp[st1,r,y,s]*(sum{FORIF: (st1,r,y) in mStorageStgCap} (vStorageStgCap[st1,r,y]))*prod{wth1 in mStorageWeatherAfUp_ix[st1]}(pStorageWeatherAfUp[wth1,st1]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw])));

# Soft floor, one row per tier: the level may fall below each tier's target and
# each shortfall is priced in eqStorageShortCost, so the tier prices stack. Same
# capacity term as eqStorageAfLo, no weather factor.
s.t.  eqStorageTarget{(st1, tr, c, r, y, s) in meqStorageTarget, wy in wyear: (wy,y) in mWyearYear}: vStorageLevel[st1,c,r,y,s,wy]+vStorageShort[st1,tr,c,r,y,s,wy]  >=  pStorageTarget[st1,tr,r,y,s]*(sum{FORIF: (st1,r,y) in mStorageStgCap} (vStorageStgCap[st1,r,y]));

# [rename] eqStorageClear -> eqStorageOutLevel. Draw only from what was ALREADY
# stored: stricter than the level's non-negativity, which would also permit
# discharging energy charged in the SAME timeslice. No Lo/Up suffix -- that marks
# a paired bound, and this one has no partner (cf. eqTradeCapFlow).
s.t.  eqStorageOutLevel{(st1, c, r, y, s) in mvStorageLevel, wy in wyear: (wy,y) in mWyearYear}: sum{co in comm:((st1,co,r,y,s) in mvStorageOut)}((vStorageOut[st1,co,r,y,s,wy]) / ((pStorageOutEff[st1,co,r,y,s]*prod{(wth1,wk1) in mStorageWeatherOutEff: wk1 == st1}(pStorageWeatherOutEff[wth1,st1]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw])))))) <=  vStorageLevel[st1,c,r,y,s,wy];

s.t.  eqStorageInpUp{(st1, c, r, y, s) in meqStorageInpUp, wy in wyear: (wy,y) in mWyearYear}: vStorageInp[st1,c,r,y,s,wy] <=  (sum{FORIF: (st1,r,y) in mStorageInpCap} (vStorageInpCap[st1,r,y])+sum{FORIF: (st1,r,y) in mStorageNoInpCap} (pStorageInp2outUp[st1,r,y]*vStorageOutCap[st1,r,y]))*pStorageInpCap2act[st1]*pTimesliceShare[s]*pStorageInpAfUp[st1,c,r,y,s]*prod{wth1 in mStorageWeatherInpAfUp_ix[st1]}(pStorageWeatherInpAfUp[wth1,st1]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw])));

s.t.  eqStorageInpLo{(st1, c, r, y, s) in meqStorageInpLo, wy in wyear: (wy,y) in mWyearYear}: vStorageInp[st1,c,r,y,s,wy]  >=  (sum{FORIF: (st1,r,y) in mStorageInpCap} (vStorageInpCap[st1,r,y])+sum{FORIF: (st1,r,y) in mStorageNoInpCap} (pStorageInp2outLo[st1,r,y]*vStorageOutCap[st1,r,y]))*pStorageInpCap2act[st1]*pTimesliceShare[s]*pStorageInpAfLo[st1,c,r,y,s]*prod{wth1 in mStorageWeatherInpAfLo_ix[st1]}(pStorageWeatherInpAfLo[wth1,st1]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw])));
s.t.  eqStorageInpFx{(st1, c, r, y, s) in meqStorageInpFx, wy in wyear: (wy,y) in mWyearYear}: vStorageInp[st1,c,r,y,s,wy]  =  (sum{FORIF: (st1,r,y) in mStorageInpCap} (vStorageInpCap[st1,r,y])+sum{FORIF: (st1,r,y) in mStorageNoInpCap} (pStorageInp2outLo[st1,r,y]*vStorageOutCap[st1,r,y]))*pStorageInpCap2act[st1]*pTimesliceShare[s]*pStorageInpAfLo[st1,c,r,y,s]*prod{wth1 in mStorageWeatherInpAfLo_ix[st1]}(pStorageWeatherInpAfLo[wth1,st1]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw])));

s.t.  eqStorageOutUp{(st1, c, r, y, s) in meqStorageOutUp, wy in wyear: (wy,y) in mWyearYear}: vStorageOut[st1,c,r,y,s,wy] <=  vStorageOutCap[st1,r,y]*pStorageOutCap2act[st1]*pTimesliceShare[s]*pStorageOutAfUp[st1,c,r,y,s]*prod{wth1 in mStorageWeatherOutAfUp_ix[st1]}(pStorageWeatherOutAfUp[wth1,st1]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw])));

s.t.  eqStorageOutLo{(st1, c, r, y, s) in meqStorageOutLo, wy in wyear: (wy,y) in mWyearYear}: vStorageOut[st1,c,r,y,s,wy]  >=  vStorageOutCap[st1,r,y]*pStorageOutCap2act[st1]*pTimesliceShare[s]*pStorageOutAfLo[st1,c,r,y,s]*prod{wth1 in mStorageWeatherOutAfLo_ix[st1]}(pStorageWeatherOutAfLo[wth1,st1]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw])));
s.t.  eqStorageOutFx{(st1, c, r, y, s) in meqStorageOutFx, wy in wyear: (wy,y) in mWyearYear}: vStorageOut[st1,c,r,y,s,wy]  =  vStorageOutCap[st1,r,y]*pStorageOutCap2act[st1]*pTimesliceShare[s]*pStorageOutAfLo[st1,c,r,y,s]*prod{wth1 in mStorageWeatherOutAfLo_ix[st1]}(pStorageWeatherOutAfLo[wth1,st1]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw])));

s.t.  eqStorageOutCap{(st1, r, y) in mStorageOutCap}: vStorageOutCap[st1,r,y]  =  vStorageOutStockCap[st1,r,y]+sum{yp in year:((ordYear[y] >= ordYear[yp] and ((st1,r) in mStorageOlifeInf or ordYear[y]<pStorageOlife[st1,r]+ordYear[yp]) and (st1,r,yp) in mStorageOutNew))}(pPeriodLen[yp]*vStorageOutNewCap[st1,r,yp]-sum{ye in year:(((st1,r,yp,ye) in mvStorageRetiredNewCap and ordYear[y] >= ordYear[ye]))}(vStorageOutRetiredNewCap[st1,r,yp,ye]*pPeriodLen[ye]))+sum{st1p in stg:((st1,st1p) in mStorageVariant and (st1p,r,y) in mStorageOutCap)}(pStorageVariantWeight[st1p]*vStorageOutCap[st1p,r,y]);

# [2c] The STORING side's own capacity, in ENERGY. It exists only where the
# storing part carries data (mStorageStgCap); everywhere else the af bounds above
# use `duration * vStorageOutCap` and this block emits nothing -- which is what
# keeps a storage written the old way at its previous row and column count.
# [2c] The CHARGING side's own capacity, in power, rated independently of the
# discharger. Exists only where the charging part carries data; elsewhere the
# input bounds inline `inp2out * vStorageOutCap`, which at the default of 1 is
# the previous model.
s.t.  eqStorageInpCap{(st1, r, y) in mStorageInpCap}: vStorageInpCap[st1,r,y]  =  vStorageInpStockCap[st1,r,y]+sum{yp in year:((ordYear[y] >= ordYear[yp] and ((st1,r) in mStorageOlifeInf or ordYear[y]<pStorageOlife[st1,r]+ordYear[yp]) and (st1,r,yp) in mStorageInpNew))}(pPeriodLen[yp]*vStorageInpNewCap[st1,r,yp]-sum{ye in year:(((st1,r,yp,ye) in mvStorageRetiredNewCap and ordYear[y] >= ordYear[ye]))}(vStorageInpRetiredNewCap[st1,r,yp,ye]*pPeriodLen[ye]))+sum{st1p in stg:((st1,st1p) in mStorageVariant and (st1p,r,y) in mStorageInpCap)}(pStorageVariantWeight[st1p]*vStorageInpCap[st1p,r,y]);

s.t.  eqStorageInpCapLo{(st1, r, y) in mStorageInpCapLo}: vStorageInpCap[st1,r,y]  >=  pStorageInpCapLo[st1,r,y];
s.t.  eqStorageInpCapFx{(st1, r, y) in mStorageInpCapFx}: vStorageInpCap[st1,r,y]  =  pStorageInpCapLo[st1,r,y];

s.t.  eqStorageInpCapUp{(st1, r, y) in mStorageInpCapUp}: vStorageInpCap[st1,r,y] <=  pStorageInpCapUp[st1,r,y];

s.t.  eqStorageInpNewCapLo{(st1, r, y) in mStorageInpNewCapLo}: vStorageInpNewCap[st1,r,y]  >=  pStorageInpNewCapLo[st1,r,y];
s.t.  eqStorageInpNewCapFx{(st1, r, y) in mStorageInpNewCapFx}: vStorageInpNewCap[st1,r,y]  =  pStorageInpNewCapLo[st1,r,y];

s.t.  eqStorageInpNewCapUp{(st1, r, y) in mStorageInpNewCapUp}: vStorageInpNewCap[st1,r,y] <=  pStorageInpNewCapUp[st1,r,y];

# The inp2out LINK: charging capacity per unit of discharging capacity.
s.t.  eqStorageInp2outLo{(st1, r, y) in mStorageInp2outLo}: vStorageInpCap[st1,r,y]  >=  pStorageInp2outLo[st1,r,y]*vStorageOutCap[st1,r,y];
s.t.  eqStorageInp2outFx{(st1, r, y) in mStorageInp2outFx}: vStorageInpCap[st1,r,y]  =  pStorageInp2outLo[st1,r,y]*vStorageOutCap[st1,r,y];

s.t.  eqStorageInp2outUp{(st1, r, y) in mStorageInp2outUp}: vStorageInpCap[st1,r,y] <=  pStorageInp2outUp[st1,r,y]*vStorageOutCap[st1,r,y];

# The inp2stg LINK (charging C-rate, 1/h): charging capacity per unit of
# storing (energy) capacity. No binding default -- emitted only where a finite
# bound is declared and both capacity variables exist (mStorageInpStgCap).
s.t.  eqStorageInp2stgLo{(st1, r, y) in mStorageInp2stgLo}: vStorageInpCap[st1,r,y]  >=  pStorageInp2stgLo[st1,r,y]*vStorageStgCap[st1,r,y];
s.t.  eqStorageInp2stgFx{(st1, r, y) in mStorageInp2stgFx}: vStorageInpCap[st1,r,y]  =  pStorageInp2stgLo[st1,r,y]*vStorageStgCap[st1,r,y];

s.t.  eqStorageInp2stgUp{(st1, r, y) in mStorageInp2stgUp}: vStorageInpCap[st1,r,y] <=  pStorageInp2stgUp[st1,r,y]*vStorageStgCap[st1,r,y];

s.t.  eqStorageStgCap{(st1, r, y) in mStorageStgCap}: vStorageStgCap[st1,r,y]  =  vStorageStgStockCap[st1,r,y]+sum{yp in year:((ordYear[y] >= ordYear[yp] and ((st1,r) in mStorageOlifeInf or ordYear[y]<pStorageOlife[st1,r]+ordYear[yp]) and (st1,r,yp) in mStorageStgNew))}(pPeriodLen[yp]*vStorageStgNewCap[st1,r,yp]-sum{ye in year:(((st1,r,yp,ye) in mvStorageRetiredNewCap and ordYear[y] >= ordYear[ye]))}(vStorageStgRetiredNewCap[st1,r,yp,ye]*pPeriodLen[ye]))+sum{st1p in stg:((st1,st1p) in mStorageVariant and (st1p,r,y) in mStorageStgCap)}(pStorageVariantWeight[st1p]*vStorageStgCap[st1p,r,y]);

s.t.  eqStorageStgCapLo{(st1, r, y) in mStorageStgCapLo}: vStorageStgCap[st1,r,y]  >=  pStorageStgCapLo[st1,r,y];
s.t.  eqStorageStgCapFx{(st1, r, y) in mStorageStgCapFx}: vStorageStgCap[st1,r,y]  =  pStorageStgCapLo[st1,r,y];

s.t.  eqStorageStgCapUp{(st1, r, y) in mStorageStgCapUp}: vStorageStgCap[st1,r,y] <=  pStorageStgCapUp[st1,r,y];

s.t.  eqStorageStgNewCapLo{(st1, r, y) in mStorageStgNewCapLo}: vStorageStgNewCap[st1,r,y]  >=  pStorageStgNewCapLo[st1,r,y];
s.t.  eqStorageStgNewCapFx{(st1, r, y) in mStorageStgNewCapFx}: vStorageStgNewCap[st1,r,y]  =  pStorageStgNewCapLo[st1,r,y];

s.t.  eqStorageStgNewCapUp{(st1, r, y) in mStorageStgNewCapUp}: vStorageStgNewCap[st1,r,y] <=  pStorageStgNewCapUp[st1,r,y];

# The duration LINK, in hours: energy capacity per unit of output (power)
# capacity. `.fx` collapses these two rows onto each other and pins the ratio;
# `.lo`/`.up` let the model choose it. Emitted only where vStorageStgCap exists.
s.t.  eqStorageDurationLo{(st1, r, y) in mStorageDurationLo}: vStorageStgCap[st1,r,y]  >=  pStorageDurationLo[st1,r,y]*vStorageOutCap[st1,r,y];
s.t.  eqStorageDurationFx{(st1, r, y) in mStorageDurationFx}: vStorageStgCap[st1,r,y]  =  pStorageDurationLo[st1,r,y]*vStorageOutCap[st1,r,y];

s.t.  eqStorageDurationUp{(st1, r, y) in mStorageDurationUp}: vStorageStgCap[st1,r,y] <=  pStorageDurationUp[st1,r,y]*vStorageOutCap[st1,r,y];

s.t.  eqStorageOutCapLo{(st1, r, y) in mStorageOutCapLo}: vStorageOutCap[st1,r,y]  >=  pStorageOutCapLo[st1,r,y];
s.t.  eqStorageOutCapFx{(st1, r, y) in mStorageOutCapFx}: vStorageOutCap[st1,r,y]  =  pStorageOutCapLo[st1,r,y];

s.t.  eqStorageOutCapUp{(st1, r, y) in mStorageOutCapUp}: vStorageOutCap[st1,r,y] <=  pStorageOutCapUp[st1,r,y];

s.t.  eqStorageOutNewCapLo{(st1, r, y) in mStorageOutNewCapLo}: vStorageOutNewCap[st1,r,y]  >=  pStorageOutNewCapLo[st1,r,y];
s.t.  eqStorageOutNewCapFx{(st1, r, y) in mStorageOutNewCapFx}: vStorageOutNewCap[st1,r,y]  =  pStorageOutNewCapLo[st1,r,y];

s.t.  eqStorageOutNewCapUp{(st1, r, y) in mStorageOutNewCapUp}: vStorageOutNewCap[st1,r,y] <=  pStorageOutNewCapUp[st1,r,y];

s.t.  eqStorageInv{(st1, r, y) in mStorageNew}: vStorageInv[st1,r,y]  =  sum{FORIF: (st1,r,y) in mStorageOutNew} (pStorageOutInvcost[st1,r,y]*vStorageOutNewCap[st1,r,y])+sum{FORIF: (st1,r,y) in mStorageStgNew} (pStorageStgInvcost[st1,r,y]*vStorageStgNewCap[st1,r,y])+sum{FORIF: (st1,r,y) in mStorageInpNew} (pStorageInpInvcost[st1,r,y]*vStorageInpNewCap[st1,r,y]);

# [eac-fix] reverted to legacy vintaged new-capacity form (see eqTechEac).
# OLD: s.t.  eqStorageEac{(st1, r, y) in mStorageEac}: vStorageEac[st1,r,y]  =  pStorageOutEac[st1,r,y]*vStorageOutCap[st1,r,y];
# [payback] see eqTechEac.
# [eac-fix] the `pStorageOutInvcost <> 0` guard was REMOVED from the summation
# condition below. It dropped the annuity entirely when a user supplied
# `@invcost$eac` without `invcost` (pre-annuitised capex),
# so the storage was built for FREE -- silently, with an OPTIMAL solve.
# eqTechEac / eqTradeEac never carried it. pStorageOutEac defaults to 0, so a
# vintage with no capital cost now contributes a zero-coefficient term instead
# of being dropped from the sum.
s.t.  eqStorageEac{(st1, r, y) in mStorageEac}: vStorageEac[st1,r,y]  =  sum{yp in year:(((st1,r,yp) in mStorageNew and ordYear[y] >= ordYear[yp] and ((pStorageOutPayback[st1,r,yp] > 0 and ordYear[y]<pStorageOutPayback[st1,r,yp]+ordYear[yp]) or (pStorageOutPayback[st1,r,yp] <= 0 and ((st1,r) in mStorageOlifeInf or ordYear[y]<pStorageOlife[st1,r]+ordYear[yp])))))}(pPeriodLen[yp]*(sum{FORIF: (st1,r,yp) in mStorageOutNew} (pStorageOutEac[st1,r,yp]*vStorageOutNewCap[st1,r,yp])+sum{FORIF: (st1,r,yp) in mStorageStgNew} (pStorageStgEac[st1,r,yp]*vStorageStgNewCap[st1,r,yp])+sum{FORIF: (st1,r,yp) in mStorageInpNew} (pStorageInpEac[st1,r,yp]*vStorageInpNewCap[st1,r,yp])));

s.t.  eqStorageFixom{(st1, r, y) in mStorageFixom}: vStorageFixom[st1,r,y]  =  sum{FORIF: (st1,r,y) in mStorageOutCap} (pStorageOutFixom[st1,r,y]*vStorageOutCap[st1,r,y])+sum{FORIF: (st1,r,y) in mStorageStgFixom} (pStorageStgFixom[st1,r,y]*vStorageStgCap[st1,r,y])+sum{FORIF: (st1,r,y) in mStorageInpFixom} (pStorageInpFixom[st1,r,y]*vStorageInpCap[st1,r,y]);

s.t.  eqStorageVarom{(st1, r, y) in mStorageVarom}: vStorageVarom[st1,r,y]  =  sum{c in comm:((st1,c) in mStorageInpComm)}(sum{s in timeslice:((c,s) in mCommTimeslice)}(pStorageCostInp[st1,r,y,s]*pTimesliceWeight[y,s]*sum{wy in wyear: (wy,y) in mWyearYear}(pWyearWeight[wy,y]*vStorageInp[st1,c,r,y,s,wy])))+sum{c in comm, rp in region:((st1,c,r,rp) in mStorageProcAggRegion)}(sum{s in timeslice:((c,s) in mCommTimeslice)}(pStorageCostInp[st1,r,y,s]*pTimesliceWeight[y,s]*sum{wy in wyear: (wy,y) in mWyearYear}(pWyearWeight[wy,y]*vStorageInp[st1,c,rp,y,s,wy])))+sum{c in comm:((st1,c) in mStorageOutComm)}(sum{s in timeslice:((c,s) in mCommTimeslice)}(pStorageCostOut[st1,r,y,s]*pTimesliceWeight[y,s]*sum{wy in wyear: (wy,y) in mWyearYear}(pWyearWeight[wy,y]*vStorageOut[st1,c,r,y,s,wy])))+sum{c in comm:((st1,c) in mStorageStgComm)}(sum{s in timeslice:((c,s) in mCommTimeslice)}(pStorageCostStore[st1,r,y,s]*pTimesliceWeight[y,s]*sum{wy in wyear: (wy,y) in mWyearYear}(pWyearWeight[wy,y]*vStorageLevel[st1,c,r,y,s,wy])));

s.t.  eqStorageShortCost{(st1, r, y) in mStorageShortCost}: vStorageShortCost[st1,r,y]  =  sum{c in comm:((st1,c) in mStorageStgComm)}(sum{tr in tier, s in timeslice:((st1,tr,c,r,y,s) in meqStorageTarget)}(pStorageTargetCost[st1,tr,r,y,s]*pTimesliceWeight[y,s]*sum{wy in wyear: (wy,y) in mWyearYear}(pWyearWeight[wy,y]*vStorageShort[st1,tr,c,r,y,s,wy])));

s.t.  eqImportTot{(c, dst, y, s) in mImport, wy in wyear: (wy,y) in mWyearYear}: vImportTot[c,dst,y,s,wy]  =  sum{(t1,src,d0) in mTradeRoutes: d0 == dst and ((t1,c) in mTradeComm)}((sum{FORIF: (t1,c,src,dst,y,s) in mvTradeIr} (((pTradeIrEff[t1,src,dst,y,s]*prod{(wth1,wk1,wk2,wk3) in mTradeWeatherIrEff: wk1 == t1 and wk2 == src and wk3 == dst}(pTradeWeatherIrEff[wth1,t1,src,dst]*sum{rw in region:((wth1,src,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw]))))*vTradeIr[t1,c,src,dst,y,s,wy]))))+sum{i in imp:((i,c) in mImpComm)}(sum{FORIF: (i,c,dst,y,s) in mImportRow} (vImportRow[i,c,dst,y,s,wy]));

s.t.  eqExportTot{(c, src, y, s) in mExport, wy in wyear: (wy,y) in mWyearYear}: vExportTot[c,src,y,s,wy]  =  sum{(t1,s0,dst) in mTradeRoutes: s0 == src and ((t1,c) in mTradeComm)}((sum{FORIF: (t1,c,src,dst,y,s) in mvTradeIr} (vTradeIr[t1,c,src,dst,y,s,wy])))+sum{e in expp:((e,c) in mExpComm)}(sum{FORIF: (e,c,src,y,s) in mExportRow} (vExportRow[e,c,src,y,s,wy]));

s.t.  eqTradeFlowUp{(t1, c, src, dst, y, s) in meqTradeFlowUp, wy in wyear: (wy,y) in mWyearYear}: vTradeIr[t1,c,src,dst,y,s,wy] <=  pTradeIrUp[t1,src,dst,y,s];

s.t.  eqTradeFlowLo{(t1, c, src, dst, y, s) in meqTradeFlowLo, wy in wyear: (wy,y) in mWyearYear}: vTradeIr[t1,c,src,dst,y,s,wy]  >=  pTradeIrLo[t1,src,dst,y,s];
s.t.  eqTradeFlowFx{(t1, c, src, dst, y, s) in meqTradeFlowFx, wy in wyear: (wy,y) in mWyearYear}: vTradeIr[t1,c,src,dst,y,s,wy]  =  pTradeIrLo[t1,src,dst,y,s];

# Relative flow bounds: the same limit as above, but as a fraction of the
# object's own capacity rather than an absolute quantity, so one trade object
# carrying several routes can rate each of them. Gated, hence empty unless
# `af` is declared.
s.t.  eqTradeIrAfUp{(t1, c, src, dst, y, s) in meqTradeIrAfUp, wy in wyear: (wy,y) in mWyearYear}: vTradeIr[t1,c,src,dst,y,s,wy] <=  pTradeIrAfUp[t1,src,dst,y,s]*pTradeCap2Act[t1]*vTradeCap[t1,y]*pTimesliceShare[s]*prod{wth1 in mTradeWeatherAfUp_ix[t1,src,dst]}(pTradeWeatherAfUp[wth1,t1,src,dst]*sum{rw in region:((wth1,src,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw])));

s.t.  eqTradeIrAfLo{(t1, c, src, dst, y, s) in meqTradeIrAfLo, wy in wyear: (wy,y) in mWyearYear}: vTradeIr[t1,c,src,dst,y,s,wy]  >=  pTradeIrAfLo[t1,src,dst,y,s]*pTradeCap2Act[t1]*vTradeCap[t1,y]*pTimesliceShare[s]*prod{wth1 in mTradeWeatherAfLo_ix[t1,src,dst]}(pTradeWeatherAfLo[wth1,t1,src,dst]*sum{rw in region:((wth1,src,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw])));
s.t.  eqTradeIrAfFx{(t1, c, src, dst, y, s) in meqTradeIrAfFx, wy in wyear: (wy,y) in mWyearYear}: vTradeIr[t1,c,src,dst,y,s,wy]  =  pTradeIrAfLo[t1,src,dst,y,s]*pTradeCap2Act[t1]*vTradeCap[t1,y]*pTimesliceShare[s]*prod{wth1 in mTradeWeatherAfLo_ix[t1,src,dst]}(pTradeWeatherAfLo[wth1,t1,src,dst]*sum{rw in region:((wth1,src,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw])));
s.t.  eqTradeIrAfsUp{(t1, src, dst, y, s) in meqTradeIrAfsUp, wy in wyear: (wy,y) in mWyearYear}: sum{c in comm, sp in timeslice:(((s,sp) in mTimesliceParentChildE and (t1,c,src,dst,y,sp) in mvTradeIr))}(pTimesliceAgg[y,s,sp]*vTradeIr[t1,c,src,dst,y,sp,wy])  <=  pTradeIrAfsUp[t1,src,dst,y,s]*pTradeCap2Act[t1]*vTradeCap[t1,y]*pTimesliceShare[s]*prod{wth1 in mTradeWeatherAfsUp_ix[t1,src,dst]}(pTradeWeatherAfsUp[wth1,t1,src,dst]*sum{rw in region:((wth1,src,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw])));
s.t.  eqTradeIrAfsLo{(t1, src, dst, y, s) in meqTradeIrAfsLo, wy in wyear: (wy,y) in mWyearYear}: sum{c in comm, sp in timeslice:(((s,sp) in mTimesliceParentChildE and (t1,c,src,dst,y,sp) in mvTradeIr))}(pTimesliceAgg[y,s,sp]*vTradeIr[t1,c,src,dst,y,sp,wy])  >=  pTradeIrAfsLo[t1,src,dst,y,s]*pTradeCap2Act[t1]*vTradeCap[t1,y]*pTimesliceShare[s]*prod{wth1 in mTradeWeatherAfsLo_ix[t1,src,dst]}(pTradeWeatherAfsLo[wth1,t1,src,dst]*sum{rw in region:((wth1,src,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw])));
s.t.  eqTradeIrAfsFx{(t1, src, dst, y, s) in meqTradeIrAfsFx, wy in wyear: (wy,y) in mWyearYear}: sum{c in comm, sp in timeslice:(((s,sp) in mTimesliceParentChildE and (t1,c,src,dst,y,sp) in mvTradeIr))}(pTimesliceAgg[y,s,sp]*vTradeIr[t1,c,src,dst,y,sp,wy])  =  pTradeIrAfsLo[t1,src,dst,y,s]*pTradeCap2Act[t1]*vTradeCap[t1,y]*pTimesliceShare[s]*prod{wth1 in mTradeWeatherAfsLo_ix[t1,src,dst]}(pTradeWeatherAfsLo[wth1,t1,src,dst]*sum{rw in region:((wth1,src,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw])));

s.t.  eqImportIrCost{(t1, r, y) in mImportIrCost}: vImportIrCost[t1,r,y]  =  sum{src in region:((t1,src,r) in mTradeRoutes)}(sum{c in comm:((t1,c) in mTradeComm)}(sum{s in timeslice:((t1,s) in mTradeTimeslice)}(sum{FORIF: (t1,c,src,r,y,s) in mvTradeIr} (((pTradeIrMarkup[t1,src,r,y,s])*sum{wy in wyear: (wy,y) in mWyearYear}(pWyearWeight[wy,y]*vTradeIr[t1,c,src,r,y,s,wy])*pTimesliceWeight[y,s])))));

s.t.  eqExportIrCost{(t1, r, y) in mExportIrCost}: vExportIrCost[t1,r,y]  =  sum{dst in region:((t1,r,dst) in mTradeRoutes)}(sum{c in comm:((t1,c) in mTradeComm)}(sum{s in timeslice:((t1,s) in mTradeTimeslice)}(sum{FORIF: (t1,c,r,dst,y,s) in mvTradeIr} (((pTradeIrVarom[t1,r,dst,y,s]-pTradeIrMarkup[t1,r,dst,y,s])*sum{wy in wyear: (wy,y) in mWyearYear}(pWyearWeight[wy,y]*vTradeIr[t1,c,r,dst,y,s,wy])*pTimesliceWeight[y,s])))));

s.t.  eqExportRowUp{(e, c, r, y, s) in mExportRowUp, wy in wyear: (wy,y) in mWyearYear}: vExportRow[e,c,r,y,s,wy] <=  pExportRowUp[e,r,y,s]*prod{wth1 in mExpWeatherUp_ix[e]}(pExpWeatherUp[wth1,e]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw])));

s.t.  eqExportRowLo{(e, c, r, y, s) in meqExportRowLo, wy in wyear: (wy,y) in mWyearYear}: vExportRow[e,c,r,y,s,wy]  >=  pExportRowLo[e,r,y,s]*prod{wth1 in mExpWeatherLo_ix[e]}(pExpWeatherLo[wth1,e]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw])));
s.t.  eqExportRowFx{(e, c, r, y, s) in meqExportRowFx, wy in wyear: (wy,y) in mWyearYear}: vExportRow[e,c,r,y,s,wy]  =  pExportRowLo[e,r,y,s]*prod{wth1 in mExpWeatherLo_ix[e]}(pExpWeatherLo[wth1,e]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw])));

s.t.  eqExportRowCum{(e, c) in mExpComm}: vExportRowCum[e,c]  =  sum{r in region,y in year,s in timeslice:((e,c,r,y,s) in mExportRow)}(pPeriodLen[y]*pTimesliceWeight[y,s]*sum{wy in wyear: (wy,y) in mWyearYear}(pWyearWeight[wy,y]*vExportRow[e,c,r,y,s,wy]));

s.t.  eqExportRowResUp{(e, c) in mExportRowCumUp}: vExportRowCum[e,c] <=  pExportRowRes[e];

s.t.  eqExportRowCost{(e, r, y) in mExportRowCost}: vExportRowCost[e,r,y]  =  -sum{c in comm,s in timeslice:((e,c,r,y,s) in mExportRow)}(pExportRowPrice[e,r,y,s]*pTimesliceWeight[y,s]*sum{wy in wyear: (wy,y) in mWyearYear}(pWyearWeight[wy,y]*vExportRow[e,c,r,y,s,wy]));

s.t.  eqImportRowUp{(i, c, r, y, s) in mImportRowUp, wy in wyear: (wy,y) in mWyearYear}: vImportRow[i,c,r,y,s,wy] <=  pImportRowUp[i,r,y,s]*prod{wth1 in mImpWeatherUp_ix[i]}(pImpWeatherUp[wth1,i]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw])));

s.t.  eqImportRowLo{(i, c, r, y, s) in meqImportRowLo, wy in wyear: (wy,y) in mWyearYear}: vImportRow[i,c,r,y,s,wy]  >=  pImportRowLo[i,r,y,s]*prod{wth1 in mImpWeatherLo_ix[i]}(pImpWeatherLo[wth1,i]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw])));
s.t.  eqImportRowFx{(i, c, r, y, s) in meqImportRowFx, wy in wyear: (wy,y) in mWyearYear}: vImportRow[i,c,r,y,s,wy]  =  pImportRowLo[i,r,y,s]*prod{wth1 in mImpWeatherLo_ix[i]}(pImpWeatherLo[wth1,i]*sum{rw in region:((wth1,r,rw) in mWeatherRegionAt)}(sum{sw in mTimesliceAncestorE_ix[s]}(pWeather[wth1,wy,rw,y,sw])));

s.t.  eqImportRowCum{(i, c) in mImpComm}: vImportRowCum[i,c]  =  sum{r in region,y in year,s in timeslice:((i,c,r,y,s) in mImportRow)}(pPeriodLen[y]*pTimesliceWeight[y,s]*sum{wy in wyear: (wy,y) in mWyearYear}(pWyearWeight[wy,y]*vImportRow[i,c,r,y,s,wy]));

s.t.  eqImportRowResUp{(i, c) in mImportRowCumUp}: vImportRowCum[i,c] <=  pImportRowRes[i];

s.t.  eqImportRowCost{(i, r, y) in mImportRowCost}: vImportRowCost[i,r,y]  =  sum{c in comm,s in timeslice:((i,c,r,y,s) in mImportRow)}(pImportRowPrice[i,r,y,s]*pTimesliceWeight[y,s]*sum{wy in wyear: (wy,y) in mWyearYear}(pWyearWeight[wy,y]*vImportRow[i,c,r,y,s,wy]));

s.t.  eqTradeCapFlow{(t1, c, y, s) in meqTradeCapFlow, wy in wyear: (wy,y) in mWyearYear}: pTimesliceShare[s]*pTradeCap2Act[t1]*vTradeCap[t1,y]  >=  sum{(tt,src,dst) in mTradeRoutes: tt == t1 and ((t1,c,src,dst,y,s) in mvTradeIr)}(vTradeIr[t1,c,src,dst,y,s,wy]);

s.t.  eqTradeCap{(t1, y) in mTradeSpan}: vTradeCap[t1,y]  =  vTradeStockCap[t1,y]+sum{yp in year:(((t1,yp) in mTradeNew and ordYear[y] >= ordYear[yp] and (ordYear[y]<pTradeOlife[t1]+ordYear[yp] or t1 in mTradeOlifeInf)))}(pPeriodLen[yp]*vTradeNewCap[t1,yp]-sum{ye in year:(((t1,yp,ye) in mvTradeRetiredNewCap and ordYear[y] >= ordYear[ye]))}(vTradeRetiredNewCap[t1,yp,ye]*pPeriodLen[ye]))+sum{t1p in trade:((t1,t1p) in mTradeVariant and (t1p,y) in mTradeSpan)}(pTradeVariantWeight[t1p]*vTradeCap[t1p,y]);

s.t.  eqTradeCapLo{(t1, y) in mTradeCapLo}: vTradeCap[t1,y]  >=  pTradeCapLo[t1,y];
s.t.  eqTradeCapFx{(t1, y) in mTradeCapFx}: vTradeCap[t1,y]  =  pTradeCapLo[t1,y];

s.t.  eqTradeCapUp{(t1, y) in mTradeCapUp}: vTradeCap[t1,y] <=  pTradeCapUp[t1,y];

s.t.  eqTradeNewCapLo{(t1, y) in mTradeNewCapLo}: vTradeNewCap[t1,y]  >=  pTradeNewCapLo[t1,y];
s.t.  eqTradeNewCapFx{(t1, y) in mTradeNewCapFx}: vTradeNewCap[t1,y]  =  pTradeNewCapLo[t1,y];

s.t.  eqTradeNewCapUp{(t1, y) in mTradeNewCapUp}: vTradeNewCap[t1,y] <=  pTradeNewCapUp[t1,y];

s.t.  eqTradeInv{(t1, r, y) in mTradeInv}: vTradeInv[t1,r,y]  =  pTradeInvcost[t1,r,y]*vTradeNewCap[t1,y];

# [eac-fix] reverted to legacy vintaged new-capacity form (see eqTechEac).
# OLD: s.t.  eqTradeEac{(t1, r, y) in mTradeEac}: vTradeEac[t1,r,y]  =  pTradeEac[t1,r,y]*vTradeCap[t1,y];
# [payback] see eqTechEac. pTradePayback is region-indexed while vTradeNewCap is
# not, so each region amortises its own share of one corridor on its own schedule.
s.t.  eqTradeEac{(t1, r, y) in mTradeEac}: vTradeEac[t1,r,y]  =  sum{yp in year:(((t1,yp) in mTradeNew and ordYear[y] >= ordYear[yp] and ((pTradePayback[t1,r,yp] > 0 and ordYear[y]<pTradePayback[t1,r,yp]+ordYear[yp]) or (pTradePayback[t1,r,yp] <= 0 and (ordYear[y]<pTradeOlife[t1]+ordYear[yp] or t1 in mTradeOlifeInf)))))}(pTradeEac[t1,r,yp]*pPeriodLen[yp]*vTradeNewCap[t1,yp]);

s.t.  eqTradeFixom{(t1, r, y) in mTradeFixom}: vTradeFixom[t1,r,y]  =  pTradeFixom[t1,r,y]*vTradeCap[t1,y];

s.t.  eqTradeIrAInp{(t1, c, r, y, s) in mvTradeIrAInp, wy in wyear: (wy,y) in mWyearYear}: vTradeIrAInp[t1,c,r,y,s,wy]  =  sum{dst in region:((t1,c,r,dst,y,s) in mTradeIrCsrc2Ainp)}(pTradeIrCsrc2Ainp[t1,c,r,dst,y,s]*sum{cp in comm:(((t1,cp) in mTradeComm and (t1,cp,r,dst,y,s) in mvTradeIr))}(vTradeIr[t1,cp,r,dst,y,s,wy]))+sum{src in region:((t1,c,src,r,y,s) in mTradeIrCdst2Ainp)}(pTradeIrCdst2Ainp[t1,c,src,r,y,s]*sum{cp in comm:(((t1,cp) in mTradeComm and (t1,cp,src,r,y,s) in mvTradeIr))}(vTradeIr[t1,cp,src,r,y,s,wy]))+pTimesliceShare[s]*(sum{FORIF: (t1,y) in mTradeNew} (vTradeNewCap[t1,y])*pTradeNCap2AInp[t1,c,r,y,s]+sum{FORIF: (t1,y) in mvTradePhaseOut} (vTradePhaseOut[t1,y])*pTradePho2AInp[t1,c,r,y,s]+(sum{FORIF: (t1,y) in mvTradeRetiredStock} (vTradeRetiredStock[t1,y])+sum{yp in year:((t1,yp,y) in mvTradeRetiredNewCap)}(vTradeRetiredNewCap[t1,yp,y]))*pTradeRet2AInp[t1,c,r,y,s]);

s.t.  eqTradeIrAOut{(t1, c, r, y, s) in mvTradeIrAOut, wy in wyear: (wy,y) in mWyearYear}: vTradeIrAOut[t1,c,r,y,s,wy]  =  sum{dst in region:((t1,c,r,dst,y,s) in mTradeIrCsrc2Aout)}(pTradeIrCsrc2Aout[t1,c,r,dst,y,s]*sum{cp in comm:(((t1,cp) in mTradeComm and (t1,cp,r,dst,y,s) in mvTradeIr))}(vTradeIr[t1,cp,r,dst,y,s,wy]))+sum{src in region:((t1,c,src,r,y,s) in mTradeIrCdst2Aout)}(pTradeIrCdst2Aout[t1,c,src,r,y,s]*sum{cp in comm:(((t1,cp) in mTradeComm and (t1,cp,src,r,y,s) in mvTradeIr))}(vTradeIr[t1,cp,src,r,y,s,wy]))+pTimesliceShare[s]*(sum{FORIF: (t1,y) in mTradeNew} (vTradeNewCap[t1,y])*pTradeNCap2AOut[t1,c,r,y,s]+sum{FORIF: (t1,y) in mvTradePhaseOut} (vTradePhaseOut[t1,y])*pTradePho2AOut[t1,c,r,y,s]+(sum{FORIF: (t1,y) in mvTradeRetiredStock} (vTradeRetiredStock[t1,y])+sum{yp in year:((t1,yp,y) in mvTradeRetiredNewCap)}(vTradeRetiredNewCap[t1,yp,y]))*pTradeRet2AOut[t1,c,r,y,s]);

s.t.  eqTradeIrAInpTot{(c, r, y, s) in mvTradeIrAInpTot, wy in wyear: (wy,y) in mWyearYear}: vTradeIrAInpTot[c,r,y,s,wy]  =  sum{t1 in trade,sp in timeslice:(((c,s,sp) in mCommTimesliceOrParent and (t1,c,r,y,sp) in mvTradeIrAInp))}(pTimesliceAgg[y,s,sp]*vTradeIrAInp[t1,c,r,y,sp,wy]);

s.t.  eqTradeIrAOutTot{(c, r, y, s) in mvTradeIrAOutTot, wy in wyear: (wy,y) in mWyearYear}: vTradeIrAOutTot[c,r,y,s,wy]  =  sum{t1 in trade,sp in timeslice:(((c,s,sp) in mCommTimesliceOrParent and (t1,c,r,y,sp) in mvTradeIrAOut))}(pTimesliceAgg[y,s,sp]*vTradeIrAOut[t1,c,r,y,sp,wy]);

s.t.  eqBalLo{(c, r, y, s) in meqBalLo, wy in wyear: (wy,y) in mWyearYear}: vBalance[c,r,y,s,wy]  >=  0;

s.t.  eqBalUp{(c, r, y, s) in meqBalUp, wy in wyear: (wy,y) in mWyearYear}: vBalance[c,r,y,s,wy] <=  0;

s.t.  eqBalFx{(c, r, y, s) in meqBalFx, wy in wyear: (wy,y) in mWyearYear}: vBalance[c,r,y,s,wy]  =  0;

s.t.  eqBal{(c, r, y, s) in mvBalance, wy in wyear: (wy,y) in mWyearYear}: vBalance[c,r,y,s,wy]  =  sum{FORIF: (c,r,y,s) in mvOutTot} (vOutTot[c,r,y,s,wy])-sum{FORIF: (c,r,y,s) in mvInpTot} (vInpTot[c,r,y,s,wy]);

# [agg-rewrite] eqBalanceRY/vBalanceRY retired (dead reporting: weighted timeslice-sum, unused)

# [agg-rewrite] eqOutTot: process totals native to timeslice s + UP-aggregation of the
# immediately-finer children's totals (pTimesliceAgg renormalizes the intensive values).
# The final term replaces the old mOutSub/vOut2Lo down-disaggregation collector.
# OLD:
# s.t.  eqOutTot{(c, r, y, s) in mvOutTot}: vOutTot[c,r,y,s]  =  sum{FORIF: (c,r,y,s) in mDummyImport} (vDummyImport[c,r,y,s])+sum{FORIF: (c,r,y,s) in mSupOutTot} (vSupOutTot[c,r,y,s])+sum{FORIF: (c,r,y,s) in mEmsFuelTot} (vEmsFuelTot[c,r,y,s])+sum{FORIF: (c,r,y,s) in mAggOut} (vAggOutTot[c,r,y,s])+sum{FORIF: (c,r,y,s) in mTechOutTot} (vTechOutTot[c,r,y,s])+sum{FORIF: (c,r,y,s) in mStorageOutTot} (vStorageOutTot[c,r,y,s])+sum{FORIF: (c,r,y,s) in mImport} (vImportTot[c,r,y,s])+sum{FORIF: (c,r,y,s) in mvTradeIrAOutTot} (vTradeIrAOutTot[c,r,y,s])+sum{FORIF: (c,r,y,s) in mOutSub} (sum{sp in timeslice:(((sp,s) in mTimesliceParentChild and (c,r,y,sp,s) in mvOut2Lo))}(vOut2Lo[c,r,y,sp,s]));
s.t.  eqOutTot{(c, r, y, s) in mvOutTot, wy in wyear: (wy,y) in mWyearYear}: vOutTot[c,r,y,s,wy]  =  sum{FORIF: (c,r,y,s) in mDummyImport} (vDummyImport[c,r,y,s,wy])+sum{FORIF: (c,r,y,s) in mSupOutTot} (vSupOutTot[c,r,y,s,wy])+sum{FORIF: (c,r,y,s) in mEmsFuelTot} (vEmsFuelTot[c,r,y,s,wy])+sum{FORIF: (c,r,y,s) in mAggOut} (vAggOutTot[c,r,y,s,wy])+sum{FORIF: (c,r,y,s) in mTechOutTot} (vTechOutTot[c,r,y,s,wy])+sum{FORIF: (c,r,y,s) in mStorageOutTot} (vStorageOutTot[c,r,y,s,wy])+sum{FORIF: (c,r,y,s) in mImport} (vImportTot[c,r,y,s,wy])+sum{FORIF: (c,r,y,s) in mvTradeIrAOutTot} (vTradeIrAOutTot[c,r,y,s,wy])+sum{sp in mTimesliceFamily_ix[s]:((c,r,y,sp) in mvOutTot)}(pTimesliceAgg[y,s,sp]*vOutTot[c,r,y,sp,wy])+sum{rp in mRegionFamily_ix[r]:((c,rp,y,s) in mvOutTot and (c,s) in mCommTimeslice)}(vOutTot[c,rp,y,s,wy]);

# [agg-rewrite] eqOutTotRY/vOutTotRY retired (dead reporting)

# [agg-rewrite] eqOut2Lo removed: down-disaggregation of coarse output is replaced by
# up-aggregation in eqOutTot. Coarse output now lands in vOutTot at its own balance level.
# s.t.  eqOut2Lo{(c, r, y, s) in mOut2Lo}: sum{sp in timeslice:((c,r,y,s,sp) in mvOut2Lo)}(vOut2Lo[c,r,y,s,sp])  =  sum{FORIF: (c,r,y,s) in mSupOutTot} (vSupOutTot[c,r,y,s])+sum{FORIF: (c,r,y,s) in mEmsFuelTot} (vEmsFuelTot[c,r,y,s])+sum{FORIF: (c,r,y,s) in mAggOut} (vAggOutTot[c,r,y,s])+sum{FORIF: (c,r,y,s) in mTechOutTot} (vTechOutTot[c,r,y,s])+sum{FORIF: (c,r,y,s) in mStorageOutTot} (vStorageOutTot[c,r,y,s])+sum{FORIF: (c,r,y,s) in mImport} (vImportTot[c,r,y,s])+sum{FORIF: (c,r,y,s) in mvTradeIrAOutTot} (vTradeIrAOutTot[c,r,y,s]);

# [agg-rewrite] eqInpTot: process totals native to timeslice s + UP-aggregation of the
# immediately-finer children's totals. Final term replaces old mInpSub/vInp2Lo collector.
# OLD:
# s.t.  eqInpTot{(c, r, y, s) in mvInpTot}: vInpTot[c,r,y,s]  =  sum{FORIF: (c,r,y,s) in mvDemInp} (vDemInp[c,r,y,s])+sum{FORIF: (c,r,y,s) in mDummyExport} (vDummyExport[c,r,y,s])+sum{FORIF: (c,r,y,s) in mTechInpTot} (vTechInpTot[c,r,y,s])+sum{FORIF: (c,r,y,s) in mStorageInpTot} (vStorageInpTot[c,r,y,s])+sum{FORIF: (c,r,y,s) in mExport} (vExportTot[c,r,y,s])+sum{FORIF: (c,r,y,s) in mvTradeIrAInpTot} (vTradeIrAInpTot[c,r,y,s])+sum{FORIF: (c,r,y,s) in mInpSub} (sum{sp in timeslice:(((sp,s) in mTimesliceParentChild and (c,r,y,sp,s) in mvInp2Lo))}(vInp2Lo[c,r,y,sp,s]));
s.t.  eqInpTot{(c, r, y, s) in mvInpTot, wy in wyear: (wy,y) in mWyearYear}: vInpTot[c,r,y,s,wy]  =  sum{FORIF: (c,r,y,s) in mvDemInp} (vDemInp[c,r,y,s,wy])+sum{FORIF: (c,r,y,s) in mDummyExport} (vDummyExport[c,r,y,s,wy])+sum{FORIF: (c,r,y,s) in mTechInpTot} (vTechInpTot[c,r,y,s,wy])+sum{FORIF: (c,r,y,s) in mStorageInpTot} (vStorageInpTot[c,r,y,s,wy])+sum{FORIF: (c,r,y,s) in mExport} (vExportTot[c,r,y,s,wy])+sum{FORIF: (c,r,y,s) in mvTradeIrAInpTot} (vTradeIrAInpTot[c,r,y,s,wy])+sum{sp in mTimesliceFamily_ix[s]:((c,r,y,sp) in mvInpTot)}(pTimesliceAgg[y,s,sp]*vInpTot[c,r,y,sp,wy])+sum{rp in mRegionFamily_ix[r]:((c,rp,y,s) in mvInpTot and (c,s) in mCommTimeslice)}(vInpTot[c,rp,y,s,wy]);

# [agg-rewrite] eqInpTotRY/vInpTotRY retired (dead reporting)

# [agg-rewrite] eqInp2Lo removed: down-disaggregation of coarse input is replaced by
# up-aggregation in eqInpTot. Coarse input now lands in vInpTot at its own balance level.
# s.t.  eqInp2Lo{(c, r, y, s) in mInp2Lo}: sum{sp in timeslice:((c,r,y,s,sp) in mvInp2Lo)}(vInp2Lo[c,r,y,s,sp])  =  sum{FORIF: (c,r,y,s) in mTechInpTot} (vTechInpTot[c,r,y,s])+sum{FORIF: (c,r,y,s) in mStorageInpTot} (vStorageInpTot[c,r,y,s])+sum{FORIF: (c,r,y,s) in mExport} (vExportTot[c,r,y,s])+sum{FORIF: (c,r,y,s) in mvTradeIrAInpTot} (vTradeIrAInpTot[c,r,y,s]);

s.t.  eqSupOutTot{(c, r, y, s) in mSupOutTot, wy in wyear: (wy,y) in mWyearYear}: vSupOutTot[c,r,y,s,wy]  =  sum{s1 in sup:(((s1,c) in mSupComm and (s1,c,r,y,s) in mSupAva))}(vSupOut[s1,c,r,y,s,wy]);

s.t.  eqTechInpTot{(c, r, y, s) in mTechInpTot, wy in wyear: (wy,y) in mWyearYear}: vTechInpTot[c,r,y,s,wy]  =  sum{t in mTechInpCommSameTimeslice_ix[c]}(sum{FORIF: (t,c,r,y,s) in mvTechInp} (vTechInp[t,c,r,y,s,wy]))+sum{t in mTechInpCommAgg_ix[c]}(sum{sp in timeslice:((t,c,sp,s) in mTechInpCommAggTimeslice)}(pTimesliceAgg[y,s,sp]*sum{FORIF: (t,c,r,y,sp) in mvTechInp} (vTechInp[t,c,r,y,sp,wy])))+sum{t in mTechAInpCommSameTimeslice_ix[c]}(sum{FORIF: (t,c,r,y,s) in mvTechAInp} (vTechAInp[t,c,r,y,s,wy]))+sum{t in mTechAInpCommAgg_ix[c]}(sum{sp in timeslice:((t,c,sp,s) in mTechAInpCommAggTimeslice)}(pTimesliceAgg[y,s,sp]*sum{FORIF: (t,c,r,y,sp) in mvTechAInp} (vTechAInp[t,c,r,y,sp,wy])));

s.t.  eqTechOutTot{(c, r, y, s) in mTechOutTot, wy in wyear: (wy,y) in mWyearYear}: vTechOutTot[c,r,y,s,wy]  =  sum{t in mTechOutCommSameTimeslice_ix[c]}(sum{FORIF: (t,c,r,y,s) in mvTechOut} (vTechOut[t,c,r,y,s,wy]))+sum{t in mTechOutCommAgg_ix[c]}(sum{sp in timeslice:((t,c,sp,s) in mTechOutCommAggTimeslice)}(pTimesliceAgg[y,s,sp]*sum{FORIF: (t,c,r,y,sp) in mvTechOut} (vTechOut[t,c,r,y,sp,wy])))+sum{t in mTechAOutCommSameTimeslice_ix[c]}(sum{FORIF: (t,c,r,y,s) in mvTechAOut} (vTechAOut[t,c,r,y,s,wy]))+sum{t in mTechAOutCommAgg_ix[c]}(sum{sp in timeslice:((t,c,sp,s) in mTechAOutCommAggTimeslice)}(pTimesliceAgg[y,s,sp]*sum{FORIF: (t,c,r,y,sp) in mvTechAOut} (vTechAOut[t,c,r,y,sp,wy])));

# [agg-rewrite] eqTechOutRY/vTechOutRY retired (dead reporting)

s.t.  eqStorageInpTot{(c, r, y, s) in mStorageInpTot, wy in wyear: (wy,y) in mWyearYear}: vStorageInpTot[c,r,y,s,wy]  =  sum{st1 in stg:((st1,c) in mStorageInpCommSameTimeslice)}(sum{FORIF: (st1,c,r,y,s) in mvStorageInp} (vStorageInp[st1,c,r,y,s,wy]))+sum{st1 in stg:((st1,c) in mStorageInpCommAgg)}(sum{sp in timeslice:((st1,c,sp,s) in mStorageInpCommAggTimeslice)}(pTimesliceAgg[y,s,sp]*sum{FORIF: (st1,c,r,y,sp) in mvStorageInp} (vStorageInp[st1,c,r,y,sp,wy])))+sum{st1 in stg:((st1,c) in mStorageAInpCommSameTimeslice)}(sum{FORIF: (st1,c,r,y,s) in mvStorageAInp} (vStorageAInp[st1,c,r,y,s,wy]))+sum{st1 in stg:((st1,c) in mStorageAInpCommAgg)}(sum{sp in timeslice:((st1,c,sp,s) in mStorageAInpCommAggTimeslice)}(pTimesliceAgg[y,s,sp]*sum{FORIF: (st1,c,r,y,sp) in mvStorageAInp} (vStorageAInp[st1,c,r,y,sp,wy])));

s.t.  eqStorageOutTot{(c, r, y, s) in mStorageOutTot, wy in wyear: (wy,y) in mWyearYear}: vStorageOutTot[c,r,y,s,wy]  =  sum{st1 in stg:((st1,c) in mStorageOutCommSameTimeslice)}(sum{FORIF: (st1,c,r,y,s) in mvStorageOut} (vStorageOut[st1,c,r,y,s,wy]))+sum{st1 in stg:((st1,c) in mStorageOutCommAgg)}(sum{sp in timeslice:((st1,c,sp,s) in mStorageOutCommAggTimeslice)}(pTimesliceAgg[y,s,sp]*sum{FORIF: (st1,c,r,y,sp) in mvStorageOut} (vStorageOut[st1,c,r,y,sp,wy])))+sum{st1 in stg:((st1,c) in mStorageAOutCommSameTimeslice)}(sum{FORIF: (st1,c,r,y,s) in mvStorageAOut} (vStorageAOut[st1,c,r,y,s,wy]))+sum{st1 in stg:((st1,c) in mStorageAOutCommAgg)}(sum{sp in timeslice:((st1,c,sp,s) in mStorageAOutCommAggTimeslice)}(pTimesliceAgg[y,s,sp]*sum{FORIF: (st1,c,r,y,sp) in mvStorageAOut} (vStorageAOut[st1,c,r,y,sp,wy])));

s.t.  eqDummyImportCost{(c, r, y) in mDummyImportCost}: vDummyImportCost[c,r,y]  =  sum{s in timeslice:((c,r,y,s) in mDummyImport)}(pTimesliceWeight[y,s]*pDummyImportCost[c,r,y,s]*sum{FORIF: (c,r,y,s) in mDummyImport} (sum{wy in wyear: (wy,y) in mWyearYear}(pWyearWeight[wy,y]*vDummyImport[c,r,y,s,wy])));

s.t.  eqDummyExportCost{(c, r, y) in mDummyExportCost}: vDummyExportCost[c,r,y]  =  sum{s in timeslice:((c,r,y,s) in mDummyExport)}(pTimesliceWeight[y,s]*pDummyExportCost[c,r,y,s]*sum{FORIF: (c,r,y,s) in mDummyExport} (sum{wy in wyear: (wy,y) in mWyearYear}(pWyearWeight[wy,y]*vDummyExport[c,r,y,s,wy])));

s.t.  eqTaxCost{(lv, r, y) in mTaxCost}: vTaxCost[lv,r,y]  =  sum{c in comm, s in timeslice:(((c,r,y,s) in mvOutTot and (c,s) in mCommTimeslice and pTaxCostOut[lv,c,r,y,s] <> 0))}(pTaxCostOut[lv,c,r,y,s]*pTimesliceWeight[y,s]*sum{wy in wyear: (wy,y) in mWyearYear}(pWyearWeight[wy,y]*vOutTot[c,r,y,s,wy]))+sum{c in comm, s in timeslice:(((c,r,y,s) in mvInpTot and (c,s) in mCommTimeslice and pTaxCostInp[lv,c,r,y,s] <> 0))}(pTaxCostInp[lv,c,r,y,s]*pTimesliceWeight[y,s]*sum{wy in wyear: (wy,y) in mWyearYear}(pWyearWeight[wy,y]*vInpTot[c,r,y,s,wy]))+sum{c in comm, s in timeslice:(((c,r,y,s) in mvBalance and (c,s) in mCommTimeslice and pTaxCostBal[lv,c,r,y,s] <> 0))}(pTaxCostBal[lv,c,r,y,s]*pTimesliceWeight[y,s]*sum{wy in wyear: (wy,y) in mWyearYear}(pWyearWeight[wy,y]*vBalance[c,r,y,s,wy]))+sum{t in tech, s in timeslice:(((t,r,y,s) in mvTechAct and pTaxProcAct[lv,t,r,y,s] <> 0))}(pTaxProcAct[lv,t,r,y,s]*pTimesliceWeight[y,s]*sum{wy in wyear: (wy,y) in mWyearYear}(pWyearWeight[wy,y]*vTechAct[t,r,y,s,wy]))+sum{t in tech, c in comm, s in timeslice:(((t,c,r,y,s) in mvTechInp and pTaxProcInp[lv,t,c,r,y,s] <> 0))}(pTaxProcInp[lv,t,c,r,y,s]*pTimesliceWeight[y,s]*sum{wy in wyear: (wy,y) in mWyearYear}(pWyearWeight[wy,y]*vTechInp[t,c,r,y,s,wy]))+sum{t in tech, c in comm, s in timeslice:(((t,c,r,y,s) in mvTechOut and pTaxProcOut[lv,t,c,r,y,s] <> 0))}(pTaxProcOut[lv,t,c,r,y,s]*pTimesliceWeight[y,s]*sum{wy in wyear: (wy,y) in mWyearYear}(pWyearWeight[wy,y]*vTechOut[t,c,r,y,s,wy]))+sum{t in tech:(((t,r,y) in mTechSpan and pTaxProcCap[lv,t,r,y] <> 0))}(pTaxProcCap[lv,t,r,y]*vTechCap[t,r,y])+sum{t in tech:(((t,r,y) in mTechNew and pTaxProcNcap[lv,t,r,y] <> 0))}(pTaxProcNcap[lv,t,r,y]*vTechNewCap[t,r,y])+sum{t1 in trade:(((t1,y) in mTradeSpan and pTaxProcCap[lv,t1,r,y] <> 0))}(pTaxProcCap[lv,t1,r,y]*vTradeCap[t1,y])+sum{t1 in trade:(((t1,y) in mTradeNew and pTaxProcNcap[lv,t1,r,y] <> 0))}(pTaxProcNcap[lv,t1,r,y]*vTradeNewCap[t1,y])+sum{st1 in stg, c in comm, s in timeslice:(((st1,c) in mStorageInpComm and (c,s) in mCommTimeslice and pTaxProcInp[lv,st1,c,r,y,s] <> 0))}(pTaxProcInp[lv,st1,c,r,y,s]*pTimesliceWeight[y,s]*sum{wy in wyear: (wy,y) in mWyearYear}(pWyearWeight[wy,y]*vStorageInp[st1,c,r,y,s,wy]))+sum{st1 in stg, c in comm, s in timeslice:(((st1,c) in mStorageOutComm and (c,s) in mCommTimeslice and pTaxProcOut[lv,st1,c,r,y,s] <> 0))}(pTaxProcOut[lv,st1,c,r,y,s]*pTimesliceWeight[y,s]*sum{wy in wyear: (wy,y) in mWyearYear}(pWyearWeight[wy,y]*vStorageOut[st1,c,r,y,s,wy]))+sum{st1 in stg:(((st1,r,y) in mStorageStgCap and pTaxProcCap[lv,st1,r,y] <> 0))}(pTaxProcCap[lv,st1,r,y]*vStorageStgCap[st1,r,y])+sum{st1 in stg:(((st1,r,y) in mStorageStgNew and pTaxProcNcap[lv,st1,r,y] <> 0))}(pTaxProcNcap[lv,st1,r,y]*vStorageStgNewCap[st1,r,y])+sum{st1 in stg:(((st1,r,y) in mStorageInpCap and pTaxProcInpCap[lv,st1,r,y] <> 0))}(pTaxProcInpCap[lv,st1,r,y]*vStorageInpCap[st1,r,y])+sum{st1 in stg:(((st1,r,y) in mStorageInpNew and pTaxProcInpNcap[lv,st1,r,y] <> 0))}(pTaxProcInpNcap[lv,st1,r,y]*vStorageInpNewCap[st1,r,y])+sum{st1 in stg:(((st1,r,y) in mStorageOutCap and pTaxProcOutCap[lv,st1,r,y] <> 0))}(pTaxProcOutCap[lv,st1,r,y]*vStorageOutCap[st1,r,y])+sum{st1 in stg:(((st1,r,y) in mStorageOutNew and pTaxProcOutNcap[lv,st1,r,y] <> 0))}(pTaxProcOutNcap[lv,st1,r,y]*vStorageOutNewCap[st1,r,y]);

s.t.  eqSubsCost{(lv, r, y) in mSubCost}: vSubsCost[lv,r,y]  =  -sum{c in comm, s in timeslice:(((c,r,y,s) in mvOutTot and (c,s) in mCommTimeslice and pSubCostOut[lv,c,r,y,s] <> 0))}(pSubCostOut[lv,c,r,y,s]*pTimesliceWeight[y,s]*sum{wy in wyear: (wy,y) in mWyearYear}(pWyearWeight[wy,y]*vOutTot[c,r,y,s,wy]))-sum{c in comm, s in timeslice:(((c,r,y,s) in mvInpTot and (c,s) in mCommTimeslice and pSubCostInp[lv,c,r,y,s] <> 0))}(pSubCostInp[lv,c,r,y,s]*pTimesliceWeight[y,s]*sum{wy in wyear: (wy,y) in mWyearYear}(pWyearWeight[wy,y]*vInpTot[c,r,y,s,wy]))-sum{c in comm, s in timeslice:(((c,r,y,s) in mvBalance and (c,s) in mCommTimeslice and pSubCostBal[lv,c,r,y,s] <> 0))}(pSubCostBal[lv,c,r,y,s]*pTimesliceWeight[y,s]*sum{wy in wyear: (wy,y) in mWyearYear}(pWyearWeight[wy,y]*vBalance[c,r,y,s,wy]))-sum{t in tech, s in timeslice:(((t,r,y,s) in mvTechAct and pSubProcAct[lv,t,r,y,s] <> 0))}(pSubProcAct[lv,t,r,y,s]*pTimesliceWeight[y,s]*sum{wy in wyear: (wy,y) in mWyearYear}(pWyearWeight[wy,y]*vTechAct[t,r,y,s,wy]))-sum{t in tech, c in comm, s in timeslice:(((t,c,r,y,s) in mvTechInp and pSubProcInp[lv,t,c,r,y,s] <> 0))}(pSubProcInp[lv,t,c,r,y,s]*pTimesliceWeight[y,s]*sum{wy in wyear: (wy,y) in mWyearYear}(pWyearWeight[wy,y]*vTechInp[t,c,r,y,s,wy]))-sum{t in tech, c in comm, s in timeslice:(((t,c,r,y,s) in mvTechOut and pSubProcOut[lv,t,c,r,y,s] <> 0))}(pSubProcOut[lv,t,c,r,y,s]*pTimesliceWeight[y,s]*sum{wy in wyear: (wy,y) in mWyearYear}(pWyearWeight[wy,y]*vTechOut[t,c,r,y,s,wy]))-sum{t in tech:(((t,r,y) in mTechSpan and pSubProcCap[lv,t,r,y] <> 0))}(pSubProcCap[lv,t,r,y]*vTechCap[t,r,y])-sum{t in tech:(((t,r,y) in mTechNew and pSubProcNcap[lv,t,r,y] <> 0))}(pSubProcNcap[lv,t,r,y]*vTechNewCap[t,r,y])-sum{t1 in trade:(((t1,y) in mTradeSpan and pSubProcCap[lv,t1,r,y] <> 0))}(pSubProcCap[lv,t1,r,y]*vTradeCap[t1,y])-sum{t1 in trade:(((t1,y) in mTradeNew and pSubProcNcap[lv,t1,r,y] <> 0))}(pSubProcNcap[lv,t1,r,y]*vTradeNewCap[t1,y])-sum{st1 in stg, c in comm, s in timeslice:(((st1,c) in mStorageInpComm and (c,s) in mCommTimeslice and pSubProcInp[lv,st1,c,r,y,s] <> 0))}(pSubProcInp[lv,st1,c,r,y,s]*pTimesliceWeight[y,s]*sum{wy in wyear: (wy,y) in mWyearYear}(pWyearWeight[wy,y]*vStorageInp[st1,c,r,y,s,wy]))-sum{st1 in stg, c in comm, s in timeslice:(((st1,c) in mStorageOutComm and (c,s) in mCommTimeslice and pSubProcOut[lv,st1,c,r,y,s] <> 0))}(pSubProcOut[lv,st1,c,r,y,s]*pTimesliceWeight[y,s]*sum{wy in wyear: (wy,y) in mWyearYear}(pWyearWeight[wy,y]*vStorageOut[st1,c,r,y,s,wy]))-sum{st1 in stg:(((st1,r,y) in mStorageStgCap and pSubProcCap[lv,st1,r,y] <> 0))}(pSubProcCap[lv,st1,r,y]*vStorageStgCap[st1,r,y])-sum{st1 in stg:(((st1,r,y) in mStorageStgNew and pSubProcNcap[lv,st1,r,y] <> 0))}(pSubProcNcap[lv,st1,r,y]*vStorageStgNewCap[st1,r,y])-sum{st1 in stg:(((st1,r,y) in mStorageInpCap and pSubProcInpCap[lv,st1,r,y] <> 0))}(pSubProcInpCap[lv,st1,r,y]*vStorageInpCap[st1,r,y])-sum{st1 in stg:(((st1,r,y) in mStorageInpNew and pSubProcInpNcap[lv,st1,r,y] <> 0))}(pSubProcInpNcap[lv,st1,r,y]*vStorageInpNewCap[st1,r,y])-sum{st1 in stg:(((st1,r,y) in mStorageOutCap and pSubProcOutCap[lv,st1,r,y] <> 0))}(pSubProcOutCap[lv,st1,r,y]*vStorageOutCap[st1,r,y])-sum{st1 in stg:(((st1,r,y) in mStorageOutNew and pSubProcOutNcap[lv,st1,r,y] <> 0))}(pSubProcOutNcap[lv,st1,r,y]*vStorageOutNewCap[st1,r,y]);

s.t.  eqCost{(r, y) in mvTotalCost}: vTotalCost[r,y]  =  +sum{s1 in sup:((s1,r,y) in mvSupCost)}(sum{FORIF: (s1,r,y) in mvSupCost} (vSupCost[s1,r,y]))+sum{t in tech:((t,r,y) in mTechEac)}(sum{FORIF: (t,r,y) in mTechEac} (vTechEac[t,r,y]))+sum{t in tech:((t,r,y) in mTechRetCost)}(sum{FORIF: (t,r,y) in mTechRetCost} (vTechRetCost[t,r,y]))+sum{st1 in stg:((st1,r,y) in mStorageRetCost)}(sum{FORIF: (st1,r,y) in mStorageRetCost} (vStorageRetCost[st1,r,y]))+sum{t1 in trade:((t1,r,y) in mTradeRetCost)}(sum{FORIF: (t1,r,y) in mTradeRetCost} (vTradeRetCost[t1,r,y]))+sum{t in tech:((t,r,y) in mTechFixom)}(sum{FORIF: (t,r,y) in mTechFixom} (vTechFixom[t,r,y]))+sum{t in tech:((t,r,y) in mTechVarom)}(sum{FORIF: (t,r,y) in mTechVarom} (vTechVarom[t,r,y]))+sum{st1 in stg:((st1,r,y) in mStorageEac)}(sum{FORIF: (st1,r,y) in mStorageEac} (vStorageEac[st1,r,y]))+sum{st1 in stg:((st1,r,y) in mStorageFixom)}(sum{FORIF: (st1,r,y) in mStorageFixom} (vStorageFixom[st1,r,y]))+sum{st1 in stg:((st1,r,y) in mStorageVarom)}(sum{FORIF: (st1,r,y) in mStorageVarom} (vStorageVarom[st1,r,y]))+sum{st1 in stg:((st1,r,y) in mStorageShortCost)}(sum{FORIF: (st1,r,y) in mStorageShortCost} (vStorageShortCost[st1,r,y]))+sum{i in imp:((i,r,y) in mImportRowCost)}(sum{FORIF: (i,r,y) in mImportRowCost} (vImportRowCost[i,r,y]))+sum{e in expp:((e,r,y) in mExportRowCost)}(sum{FORIF: (e,r,y) in mExportRowCost} (vExportRowCost[e,r,y]))+sum{t1 in trade:((t1,r,y) in mTradeEac)}(sum{FORIF: (t1,r,y) in mTradeEac} (vTradeEac[t1,r,y]))+sum{t1 in trade:((t1,r,y) in mTradeFixom)}(sum{FORIF: (t1,r,y) in mTradeFixom} (vTradeFixom[t1,r,y]))+sum{t1 in trade:((t1,r,y) in mImportIrCost)}(sum{FORIF: (t1,r,y) in mImportIrCost} (vImportIrCost[t1,r,y]))+sum{t1 in trade:((t1,r,y) in mExportIrCost)}(sum{FORIF: (t1,r,y) in mExportIrCost} (vExportIrCost[t1,r,y]))+sum{lv in levy:((lv,r,y) in mTaxCost)}(sum{FORIF: (lv,r,y) in mTaxCost} (vTaxCost[lv,r,y]))+sum{lv in levy:((lv,r,y) in mSubCost)}(sum{FORIF: (lv,r,y) in mSubCost} (vSubsCost[lv,r,y]))+sum{FORIF: (r,y) in mvTotalUserCosts} (vTotalUserCosts[r,y])+sum{c in comm:((c,r,y) in mDummyImportCost)}(sum{FORIF: (c,r,y) in mDummyImportCost} (vDummyImportCost[c,r,y]))+sum{c in comm:((c,r,y) in mDummyExportCost)}(sum{FORIF: (c,r,y) in mDummyExportCost} (vDummyExportCost[c,r,y]));

s.t.  eqObjective: vObjective  =  sum{r in region,y in year:((r,y) in mvTotalCost)}(vTotalCost[r,y]*pPeriodLen[y]*pDiscountFactor[r,y]*pObjWeight[r,y]);


printf  '"solver",,"%s"\n', time2str(gmtime(), "%Y-%m-%d %M:%H:S %TZ") >> "output/log.csv";
minimize vObjective2 : vObjective;

solve;


printf  '"solution status",1,"%s"\n', time2str(gmtime(), "%Y-%m-%d %M:%H:S %TZ") >> "output/log.csv";
printf  '"export results",,"%s"\n', time2str(gmtime(), "%Y-%m-%d %M:%H:S %TZ") >> "output/log.csv";
printf "tech,region,year,value\n" > "output/vTechNewCap.csv";
for{(t, r, y) in mTechNew : vTechNewCap[t,r,y] <> 0} {
  printf "%s,%s,%s,%.10g\n", t,r,y,vTechNewCap[t,r,y] >> "output/vTechNewCap.csv";
}
printf "tech,region,year,value\n" > "output/vTechRetiredStock.csv";
for{(t, r, y) in mvTechRetiredStock : vTechRetiredStock[t,r,y] <> 0} {
  printf "%s,%s,%s,%.10g\n", t,r,y,vTechRetiredStock[t,r,y] >> "output/vTechRetiredStock.csv";
}
printf "tech,region,year,yearp,value\n" > "output/vTechRetiredNewCap.csv";
for{(t, r, y, yp) in mvTechRetiredNewCap : vTechRetiredNewCap[t,r,y,yp] <> 0} {
  printf "%s,%s,%s,%s,%.10g\n", t,r,y,yp,vTechRetiredNewCap[t,r,y,yp] >> "output/vTechRetiredNewCap.csv";
}
printf "stg,region,year,value\n" > "output/vStorageOutStockCap.csv";
for{(st1, r, y) in mStorageOutCap : vStorageOutStockCap[st1,r,y] <> 0} {
  printf "%s,%s,%s,%.10g\n", st1,r,y,vStorageOutStockCap[st1,r,y] >> "output/vStorageOutStockCap.csv";
}
printf "stg,region,year,value\n" > "output/vStorageOutRetiredStock.csv";
for{(st1, r, y) in mvStorageRetiredStock : vStorageOutRetiredStock[st1,r,y] <> 0} {
  printf "%s,%s,%s,%.10g\n", st1,r,y,vStorageOutRetiredStock[st1,r,y] >> "output/vStorageOutRetiredStock.csv";
}
printf "stg,region,year,yearp,value\n" > "output/vStorageOutRetiredNewCap.csv";
for{(st1, r, y, yp) in mvStorageRetiredNewCap : vStorageOutRetiredNewCap[st1,r,y,yp] <> 0} {
  printf "%s,%s,%s,%s,%.10g\n", st1,r,y,yp,vStorageOutRetiredNewCap[st1,r,y,yp] >> "output/vStorageOutRetiredNewCap.csv";
}
printf "stg,region,year,value\n" > "output/vStorageInpStockCap.csv";
for{(st1, r, y) in mStorageInpCap : vStorageInpStockCap[st1,r,y] <> 0} {
  printf "%s,%s,%s,%.10g\n", st1,r,y,vStorageInpStockCap[st1,r,y] >> "output/vStorageInpStockCap.csv";
}
printf "stg,region,year,value\n" > "output/vStorageInpRetiredStock.csv";
for{(st1, r, y) in mvStorageRetiredStock : vStorageInpRetiredStock[st1,r,y] <> 0} {
  printf "%s,%s,%s,%.10g\n", st1,r,y,vStorageInpRetiredStock[st1,r,y] >> "output/vStorageInpRetiredStock.csv";
}
printf "stg,region,year,yearp,value\n" > "output/vStorageInpRetiredNewCap.csv";
for{(st1, r, y, yp) in mvStorageRetiredNewCap : vStorageInpRetiredNewCap[st1,r,y,yp] <> 0} {
  printf "%s,%s,%s,%s,%.10g\n", st1,r,y,yp,vStorageInpRetiredNewCap[st1,r,y,yp] >> "output/vStorageInpRetiredNewCap.csv";
}
printf "stg,region,year,value\n" > "output/vStorageStgStockCap.csv";
for{(st1, r, y) in mStorageStgCap : vStorageStgStockCap[st1,r,y] <> 0} {
  printf "%s,%s,%s,%.10g\n", st1,r,y,vStorageStgStockCap[st1,r,y] >> "output/vStorageStgStockCap.csv";
}
printf "stg,region,year,value\n" > "output/vStorageStgRetiredStock.csv";
for{(st1, r, y) in mvStorageRetiredStock : vStorageStgRetiredStock[st1,r,y] <> 0} {
  printf "%s,%s,%s,%.10g\n", st1,r,y,vStorageStgRetiredStock[st1,r,y] >> "output/vStorageStgRetiredStock.csv";
}
printf "stg,region,year,yearp,value\n" > "output/vStorageStgRetiredNewCap.csv";
for{(st1, r, y, yp) in mvStorageRetiredNewCap : vStorageStgRetiredNewCap[st1,r,y,yp] <> 0} {
  printf "%s,%s,%s,%s,%.10g\n", st1,r,y,yp,vStorageStgRetiredNewCap[st1,r,y,yp] >> "output/vStorageStgRetiredNewCap.csv";
}
printf "stg,region,year,value\n" > "output/vStorageRetCost.csv";
for{(st1, r, y) in mStorageRetCost : vStorageRetCost[st1,r,y] <> 0} {
  printf "%s,%s,%s,%.10g\n", st1,r,y,vStorageRetCost[st1,r,y] >> "output/vStorageRetCost.csv";
}
printf "trade,year,value\n" > "output/vTradePhaseOut.csv";
for{(t1, y) in mvTradePhaseOut : vTradePhaseOut[t1,y] <> 0} {
  printf "%s,%s,%.10g\n", t1,y,vTradePhaseOut[t1,y] >> "output/vTradePhaseOut.csv";
}
printf "trade,year,value\n" > "output/vTradeStockPhaseOut.csv";
for{(t1, y) in mvTradePhaseOut : vTradeStockPhaseOut[t1,y] <> 0} {
  printf "%s,%s,%.10g\n", t1,y,vTradeStockPhaseOut[t1,y] >> "output/vTradeStockPhaseOut.csv";
}
printf "trade,year,value\n" > "output/vTradeStockCap.csv";
for{(t1, y) in mTradeSpan : vTradeStockCap[t1,y] <> 0} {
  printf "%s,%s,%.10g\n", t1,y,vTradeStockCap[t1,y] >> "output/vTradeStockCap.csv";
}
printf "trade,year,value\n" > "output/vTradeRetiredStock.csv";
for{(t1, y) in mvTradeRetiredStock : vTradeRetiredStock[t1,y] <> 0} {
  printf "%s,%s,%.10g\n", t1,y,vTradeRetiredStock[t1,y] >> "output/vTradeRetiredStock.csv";
}
printf "trade,year,yearp,value\n" > "output/vTradeRetiredNewCap.csv";
for{(t1, y, yp) in mvTradeRetiredNewCap : vTradeRetiredNewCap[t1,y,yp] <> 0} {
  printf "%s,%s,%s,%.10g\n", t1,y,yp,vTradeRetiredNewCap[t1,y,yp] >> "output/vTradeRetiredNewCap.csv";
}
printf "trade,region,year,value\n" > "output/vTradeRetCost.csv";
for{(t1, r, y) in mTradeRetCost : vTradeRetCost[t1,r,y] <> 0} {
  printf "%s,%s,%s,%.10g\n", t1,r,y,vTradeRetCost[t1,r,y] >> "output/vTradeRetCost.csv";
}
printf "tech,region,year,value\n" > "output/vTechPhaseOut.csv";
for{(t, r, y) in mvTechPhaseOut : vTechPhaseOut[t,r,y] <> 0} {
  printf "%s,%s,%s,%.10g\n", t,r,y,vTechPhaseOut[t,r,y] >> "output/vTechPhaseOut.csv";
}
printf "stg,region,year,value\n" > "output/vStorageStockPhaseOut.csv";
for{(st1, r, y) in mvStoragePhaseOut : vStorageStockPhaseOut[st1,r,y] <> 0} {
  printf "%s,%s,%s,%.10g\n", st1,r,y,vStorageStockPhaseOut[st1,r,y] >> "output/vStorageStockPhaseOut.csv";
}
printf "stg,region,year,value\n" > "output/vStoragePhaseOut.csv";
for{(st1, r, y) in mvStoragePhaseOut : vStoragePhaseOut[st1,r,y] <> 0} {
  printf "%s,%s,%s,%.10g\n", st1,r,y,vStoragePhaseOut[st1,r,y] >> "output/vStoragePhaseOut.csv";
}
printf "tech,region,year,value\n" > "output/vTechStockCap.csv";
for{(t, r, y) in mTechSpan : vTechStockCap[t,r,y] <> 0} {
  printf "%s,%s,%s,%.10g\n", t,r,y,vTechStockCap[t,r,y] >> "output/vTechStockCap.csv";
}
printf "tech,region,year,value\n" > "output/vTechStockPhaseOut.csv";
for{(t, r, y) in mvTechPhaseOut : vTechStockPhaseOut[t,r,y] <> 0} {
  printf "%s,%s,%s,%.10g\n", t,r,y,vTechStockPhaseOut[t,r,y] >> "output/vTechStockPhaseOut.csv";
}
printf "tech,region,year,value\n" > "output/vTechCap.csv";
for{(t, r, y) in mTechSpan : vTechCap[t,r,y] <> 0} {
  printf "%s,%s,%s,%.10g\n", t,r,y,vTechCap[t,r,y] >> "output/vTechCap.csv";
}
printf "tech,region,year,timeslice,wyear,value\n" > "output/vTechAct.csv";
for{(t, r, y, s) in mvTechAct, wy in wyear : vTechAct[t,r,y,s,wy] <> 0} {
  printf "%s,%s,%s,%s,%s,%.10g\n", t,r,y,s,wy,vTechAct[t,r,y,s,wy] >> "output/vTechAct.csv";
}
printf "tech,comm,region,year,timeslice,wyear,value\n" > "output/vTechInp.csv";
for{(t, c, r, y, s) in mvTechInp, wy in wyear : vTechInp[t,c,r,y,s,wy] <> 0} {
  printf "%s,%s,%s,%s,%s,%s,%.10g\n", t,c,r,y,s,wy,vTechInp[t,c,r,y,s,wy] >> "output/vTechInp.csv";
}
printf "tech,comm,region,year,timeslice,wyear,value\n" > "output/vTechOut.csv";
for{(t, c, r, y, s) in mvTechOut, wy in wyear : vTechOut[t,c,r,y,s,wy] <> 0} {
  printf "%s,%s,%s,%s,%s,%s,%.10g\n", t,c,r,y,s,wy,vTechOut[t,c,r,y,s,wy] >> "output/vTechOut.csv";
}
printf "tech,comm,region,year,timeslice,wyear,value\n" > "output/vTechAInp.csv";
for{(t, c, r, y, s) in mvTechAInp, wy in wyear : vTechAInp[t,c,r,y,s,wy] <> 0} {
  printf "%s,%s,%s,%s,%s,%s,%.10g\n", t,c,r,y,s,wy,vTechAInp[t,c,r,y,s,wy] >> "output/vTechAInp.csv";
}
printf "tech,comm,region,year,timeslice,wyear,value\n" > "output/vTechAOut.csv";
for{(t, c, r, y, s) in mvTechAOut, wy in wyear : vTechAOut[t,c,r,y,s,wy] <> 0} {
  printf "%s,%s,%s,%s,%s,%s,%.10g\n", t,c,r,y,s,wy,vTechAOut[t,c,r,y,s,wy] >> "output/vTechAOut.csv";
}
printf "tech,region,year,value\n" > "output/vTechInv.csv";
for{(t, r, y) in mTechInv : vTechInv[t,r,y] <> 0} {
  printf "%s,%s,%s,%.10g\n", t,r,y,vTechInv[t,r,y] >> "output/vTechInv.csv";
}
printf "tech,region,year,value\n" > "output/vTechEac.csv";
for{(t, r, y) in mTechEac : vTechEac[t,r,y] <> 0} {
  printf "%s,%s,%s,%.10g\n", t,r,y,vTechEac[t,r,y] >> "output/vTechEac.csv";
}
printf "tech,region,year,value\n" > "output/vTechRetCost.csv";
for{(t, r, y) in mTechRetCost : vTechRetCost[t,r,y] <> 0} {
  printf "%s,%s,%s,%.10g\n", t,r,y,vTechRetCost[t,r,y] >> "output/vTechRetCost.csv";
}
printf "tech,region,year,value\n" > "output/vTechFixom.csv";
for{(t, r, y) in mTechFixom : vTechFixom[t,r,y] <> 0} {
  printf "%s,%s,%s,%.10g\n", t,r,y,vTechFixom[t,r,y] >> "output/vTechFixom.csv";
}
printf "tech,region,year,value\n" > "output/vTechVarom.csv";
for{(t, r, y) in mTechVarom : vTechVarom[t,r,y] <> 0} {
  printf "%s,%s,%s,%.10g\n", t,r,y,vTechVarom[t,r,y] >> "output/vTechVarom.csv";
}
printf "sup,comm,region,year,timeslice,wyear,value\n" > "output/vSupOut.csv";
for{(s1, c, r, y, s) in mSupAva, wy in wyear : vSupOut[s1,c,r,y,s,wy] <> 0} {
  printf "%s,%s,%s,%s,%s,%s,%.10g\n", s1,c,r,y,s,wy,vSupOut[s1,c,r,y,s,wy] >> "output/vSupOut.csv";
}
printf "sup,comm,region,value\n" > "output/vSupReserve.csv";
for{(s1, c, r) in mvSupReserve : vSupReserve[s1,c,r] <> 0} {
  printf "%s,%s,%s,%.10g\n", s1,c,r,vSupReserve[s1,c,r] >> "output/vSupReserve.csv";
}
printf "sup,region,year,value\n" > "output/vSupCost.csv";
for{(s1, r, y) in mvSupCost : vSupCost[s1,r,y] <> 0} {
  printf "%s,%s,%s,%.10g\n", s1,r,y,vSupCost[s1,r,y] >> "output/vSupCost.csv";
}
printf "comm,region,year,timeslice,wyear,value\n" > "output/vDemInp.csv";
for{(c, r, y, s) in mvDemInp, wy in wyear : vDemInp[c,r,y,s,wy] <> 0} {
  printf "%s,%s,%s,%s,%s,%.10g\n", c,r,y,s,wy,vDemInp[c,r,y,s,wy] >> "output/vDemInp.csv";
}
printf "comm,region,year,timeslice,wyear,value\n" > "output/vEmsFuelTot.csv";
for{(c, r, y, s) in mEmsFuelTot, wy in wyear : vEmsFuelTot[c,r,y,s,wy] <> 0} {
  printf "%s,%s,%s,%s,%s,%.10g\n", c,r,y,s,wy,vEmsFuelTot[c,r,y,s,wy] >> "output/vEmsFuelTot.csv";
}
printf "comm,region,year,timeslice,wyear,value\n" > "output/vBalance.csv";
for{(c, r, y, s) in mvBalance, wy in wyear : vBalance[c,r,y,s,wy] <> 0} {
  printf "%s,%s,%s,%s,%s,%.10g\n", c,r,y,s,wy,vBalance[c,r,y,s,wy] >> "output/vBalance.csv";
}
printf "comm,region,year,timeslice,wyear,value\n" > "output/vOutTot.csv";
for{(c, r, y, s) in mvOutTot, wy in wyear : vOutTot[c,r,y,s,wy] <> 0} {
  printf "%s,%s,%s,%s,%s,%.10g\n", c,r,y,s,wy,vOutTot[c,r,y,s,wy] >> "output/vOutTot.csv";
}
printf "comm,region,year,timeslice,wyear,value\n" > "output/vInpTot.csv";
for{(c, r, y, s) in mvInpTot, wy in wyear : vInpTot[c,r,y,s,wy] <> 0} {
  printf "%s,%s,%s,%s,%s,%.10g\n", c,r,y,s,wy,vInpTot[c,r,y,s,wy] >> "output/vInpTot.csv";
}
# [agg-rewrite] vInp2Lo/vOut2Lo output writers removed (variables retired).
# printf "comm,region,year,timeslice,timeslicep,value\n" > "output/vInp2Lo.csv";
# for{(c, r, y, s, sp) in mvInp2Lo : vInp2Lo[c,r,y,s,sp] <> 0} {
#   printf "%s,%s,%s,%s,%s,%.10g\n", c,r,y,s,sp,vInp2Lo[c,r,y,s,sp] >> "output/vInp2Lo.csv";
# }
# printf "comm,region,year,timeslice,timeslicep,value\n" > "output/vOut2Lo.csv";
# for{(c, r, y, s, sp) in mvOut2Lo : vOut2Lo[c,r,y,s,sp] <> 0} {
#   printf "%s,%s,%s,%s,%s,%.10g\n", c,r,y,s,sp,vOut2Lo[c,r,y,s,sp] >> "output/vOut2Lo.csv";
# }
printf "comm,region,year,timeslice,wyear,value\n" > "output/vSupOutTot.csv";
for{(c, r, y, s) in mSupOutTot, wy in wyear : vSupOutTot[c,r,y,s,wy] <> 0} {
  printf "%s,%s,%s,%s,%s,%.10g\n", c,r,y,s,wy,vSupOutTot[c,r,y,s,wy] >> "output/vSupOutTot.csv";
}
printf "comm,region,year,timeslice,wyear,value\n" > "output/vTechInpTot.csv";
for{(c, r, y, s) in mTechInpTot, wy in wyear : vTechInpTot[c,r,y,s,wy] <> 0} {
  printf "%s,%s,%s,%s,%s,%.10g\n", c,r,y,s,wy,vTechInpTot[c,r,y,s,wy] >> "output/vTechInpTot.csv";
}
printf "comm,region,year,timeslice,wyear,value\n" > "output/vTechOutTot.csv";
for{(c, r, y, s) in mTechOutTot, wy in wyear : vTechOutTot[c,r,y,s,wy] <> 0} {
  printf "%s,%s,%s,%s,%s,%.10g\n", c,r,y,s,wy,vTechOutTot[c,r,y,s,wy] >> "output/vTechOutTot.csv";
}
printf "comm,region,year,timeslice,wyear,value\n" > "output/vStorageInpTot.csv";
for{(c, r, y, s) in mStorageInpTot, wy in wyear : vStorageInpTot[c,r,y,s,wy] <> 0} {
  printf "%s,%s,%s,%s,%s,%.10g\n", c,r,y,s,wy,vStorageInpTot[c,r,y,s,wy] >> "output/vStorageInpTot.csv";
}
printf "comm,region,year,timeslice,wyear,value\n" > "output/vStorageOutTot.csv";
for{(c, r, y, s) in mStorageOutTot, wy in wyear : vStorageOutTot[c,r,y,s,wy] <> 0} {
  printf "%s,%s,%s,%s,%s,%.10g\n", c,r,y,s,wy,vStorageOutTot[c,r,y,s,wy] >> "output/vStorageOutTot.csv";
}
printf "stg,comm,region,year,timeslice,wyear,value\n" > "output/vStorageAInp.csv";
for{(st1, c, r, y, s) in mvStorageAInp, wy in wyear : vStorageAInp[st1,c,r,y,s,wy] <> 0} {
  printf "%s,%s,%s,%s,%s,%s,%.10g\n", st1,c,r,y,s,wy,vStorageAInp[st1,c,r,y,s,wy] >> "output/vStorageAInp.csv";
}
printf "stg,comm,region,year,timeslice,wyear,value\n" > "output/vStorageAOut.csv";
for{(st1, c, r, y, s) in mvStorageAOut, wy in wyear : vStorageAOut[st1,c,r,y,s,wy] <> 0} {
  printf "%s,%s,%s,%s,%s,%s,%.10g\n", st1,c,r,y,s,wy,vStorageAOut[st1,c,r,y,s,wy] >> "output/vStorageAOut.csv";
}
printf "region,year,value\n" > "output/vTotalCost.csv";
for{(r, y) in mvTotalCost : vTotalCost[r,y] <> 0} {
  printf "%s,%s,%.10g\n", r,y,vTotalCost[r,y] >> "output/vTotalCost.csv";
}
printf "comm,region,year,timeslice,wyear,value\n" > "output/vDummyImport.csv";
for{(c, r, y, s) in mDummyImport, wy in wyear : vDummyImport[c,r,y,s,wy] <> 0} {
  printf "%s,%s,%s,%s,%s,%.10g\n", c,r,y,s,wy,vDummyImport[c,r,y,s,wy] >> "output/vDummyImport.csv";
}
printf "comm,region,year,timeslice,wyear,value\n" > "output/vDummyExport.csv";
for{(c, r, y, s) in mDummyExport, wy in wyear : vDummyExport[c,r,y,s,wy] <> 0} {
  printf "%s,%s,%s,%s,%s,%.10g\n", c,r,y,s,wy,vDummyExport[c,r,y,s,wy] >> "output/vDummyExport.csv";
}
printf "levy,region,year,value\n" > "output/vTaxCost.csv";
for{(lv, r, y) in mTaxCost : vTaxCost[lv,r,y] <> 0} {
  printf "%s,%s,%s,%.10g\n", lv,r,y,vTaxCost[lv,r,y] >> "output/vTaxCost.csv";
}
printf "levy,region,year,value\n" > "output/vSubsCost.csv";
for{(lv, r, y) in mSubCost : vSubsCost[lv,r,y] <> 0} {
  printf "%s,%s,%s,%.10g\n", lv,r,y,vSubsCost[lv,r,y] >> "output/vSubsCost.csv";
}
printf "comm,region,year,timeslice,wyear,value\n" > "output/vAggOutTot.csv";
for{(c, r, y, s) in mAggOut, wy in wyear : vAggOutTot[c,r,y,s,wy] <> 0} {
  printf "%s,%s,%s,%s,%s,%.10g\n", c,r,y,s,wy,vAggOutTot[c,r,y,s,wy] >> "output/vAggOutTot.csv";
}
printf "comm,region,year,value\n" > "output/vDummyImportCost.csv";
for{(c, r, y) in mDummyImportCost : vDummyImportCost[c,r,y] <> 0} {
  printf "%s,%s,%s,%.10g\n", c,r,y,vDummyImportCost[c,r,y] >> "output/vDummyImportCost.csv";
}
printf "comm,region,year,value\n" > "output/vDummyExportCost.csv";
for{(c, r, y) in mDummyExportCost : vDummyExportCost[c,r,y] <> 0} {
  printf "%s,%s,%s,%.10g\n", c,r,y,vDummyExportCost[c,r,y] >> "output/vDummyExportCost.csv";
}
printf "stg,comm,region,year,timeslice,wyear,value\n" > "output/vStorageInp.csv";
for{(st1, c, r, y, s) in mvStorageInp, wy in wyear : vStorageInp[st1,c,r,y,s,wy] <> 0} {
  printf "%s,%s,%s,%s,%s,%s,%.10g\n", st1,c,r,y,s,wy,vStorageInp[st1,c,r,y,s,wy] >> "output/vStorageInp.csv";
}
printf "stg,comm,region,year,timeslice,wyear,value\n" > "output/vStorageOut.csv";
for{(st1, c, r, y, s) in mvStorageOut, wy in wyear : vStorageOut[st1,c,r,y,s,wy] <> 0} {
  printf "%s,%s,%s,%s,%s,%s,%.10g\n", st1,c,r,y,s,wy,vStorageOut[st1,c,r,y,s,wy] >> "output/vStorageOut.csv";
}
printf "stg,comm,region,year,timeslice,wyear,value\n" > "output/vStorageLevel.csv";
for{(st1, c, r, y, s) in mvStorageLevel, wy in wyear : vStorageLevel[st1,c,r,y,s,wy] <> 0} {
  printf "%s,%s,%s,%s,%s,%s,%.10g\n", st1,c,r,y,s,wy,vStorageLevel[st1,c,r,y,s,wy] >> "output/vStorageLevel.csv";
}
printf "stg,tier,comm,region,year,timeslice,wyear,value\n" > "output/vStorageShort.csv";
for{(st1, tr, c, r, y, s) in meqStorageTarget, wy in wyear : vStorageShort[st1,tr,c,r,y,s,wy] <> 0} {
  printf "%s,%s,%s,%s,%s,%s,%s,%.10g\n", st1,tr,c,r,y,s,wy,vStorageShort[st1,tr,c,r,y,s,wy] >> "output/vStorageShort.csv";
}
printf "stg,region,year,value\n" > "output/vStorageInv.csv";
for{(st1, r, y) in mStorageNew : vStorageInv[st1,r,y] <> 0} {
  printf "%s,%s,%s,%.10g\n", st1,r,y,vStorageInv[st1,r,y] >> "output/vStorageInv.csv";
}
printf "stg,region,year,value\n" > "output/vStorageEac.csv";
for{(st1, r, y) in mStorageEac : vStorageEac[st1,r,y] <> 0} {
  printf "%s,%s,%s,%.10g\n", st1,r,y,vStorageEac[st1,r,y] >> "output/vStorageEac.csv";
}
printf "stg,region,year,value\n" > "output/vStorageInpCap.csv";
for{(st1, r, y) in mStorageInpCap : vStorageInpCap[st1,r,y] <> 0} {
  printf "%s,%s,%s,%.10g\n", st1,r,y,vStorageInpCap[st1,r,y] >> "output/vStorageInpCap.csv";
}
printf "stg,region,year,value\n" > "output/vStorageInpNewCap.csv";
for{(st1, r, y) in mStorageInpNew : vStorageInpNewCap[st1,r,y] <> 0} {
  printf "%s,%s,%s,%.10g\n", st1,r,y,vStorageInpNewCap[st1,r,y] >> "output/vStorageInpNewCap.csv";
}
printf "stg,region,year,value\n" > "output/vStorageStgCap.csv";
for{(st1, r, y) in mStorageStgCap : vStorageStgCap[st1,r,y] <> 0} {
  printf "%s,%s,%s,%.10g\n", st1,r,y,vStorageStgCap[st1,r,y] >> "output/vStorageStgCap.csv";
}
printf "stg,region,year,value\n" > "output/vStorageStgNewCap.csv";
for{(st1, r, y) in mStorageStgNew : vStorageStgNewCap[st1,r,y] <> 0} {
  printf "%s,%s,%s,%.10g\n", st1,r,y,vStorageStgNewCap[st1,r,y] >> "output/vStorageStgNewCap.csv";
}
printf "stg,region,year,value\n" > "output/vStorageOutCap.csv";
for{(st1, r, y) in mStorageOutCap : vStorageOutCap[st1,r,y] <> 0} {
  printf "%s,%s,%s,%.10g\n", st1,r,y,vStorageOutCap[st1,r,y] >> "output/vStorageOutCap.csv";
}
printf "stg,region,year,value\n" > "output/vStorageOutNewCap.csv";
for{(st1, r, y) in mStorageOutNew : vStorageOutNewCap[st1,r,y] <> 0} {
  printf "%s,%s,%s,%.10g\n", st1,r,y,vStorageOutNewCap[st1,r,y] >> "output/vStorageOutNewCap.csv";
}
printf "stg,region,year,value\n" > "output/vStorageFixom.csv";
for{(st1, r, y) in mStorageFixom : vStorageFixom[st1,r,y] <> 0} {
  printf "%s,%s,%s,%.10g\n", st1,r,y,vStorageFixom[st1,r,y] >> "output/vStorageFixom.csv";
}
printf "stg,region,year,value\n" > "output/vStorageVarom.csv";
for{(st1, r, y) in mStorageVarom : vStorageVarom[st1,r,y] <> 0} {
  printf "%s,%s,%s,%.10g\n", st1,r,y,vStorageVarom[st1,r,y] >> "output/vStorageVarom.csv";
}
printf "stg,region,year,value\n" > "output/vStorageShortCost.csv";
for{(st1, r, y) in mStorageShortCost : vStorageShortCost[st1,r,y] <> 0} {
  printf "%s,%s,%s,%.10g\n", st1,r,y,vStorageShortCost[st1,r,y] >> "output/vStorageShortCost.csv";
}
printf "comm,region,year,timeslice,wyear,value\n" > "output/vImportTot.csv";
for{(c, r, y, s) in mImport, wy in wyear : vImportTot[c,r,y,s,wy] <> 0} {
  printf "%s,%s,%s,%s,%s,%.10g\n", c,r,y,s,wy,vImportTot[c,r,y,s,wy] >> "output/vImportTot.csv";
}
printf "comm,region,year,timeslice,wyear,value\n" > "output/vExportTot.csv";
for{(c, r, y, s) in mExport, wy in wyear : vExportTot[c,r,y,s,wy] <> 0} {
  printf "%s,%s,%s,%s,%s,%.10g\n", c,r,y,s,wy,vExportTot[c,r,y,s,wy] >> "output/vExportTot.csv";
}
printf "trade,comm,src,dst,year,timeslice,wyear,value\n" > "output/vTradeIr.csv";
for{(t1, c, src, dst, y, s) in mvTradeIr, wy in wyear : vTradeIr[t1,c,src,dst,y,s,wy] <> 0} {
  printf "%s,%s,%s,%s,%s,%s,%s,%.10g\n", t1,c,src,dst,y,s,wy,vTradeIr[t1,c,src,dst,y,s,wy] >> "output/vTradeIr.csv";
}
printf "trade,comm,region,year,timeslice,wyear,value\n" > "output/vTradeIrAInp.csv";
for{(t1, c, r, y, s) in mvTradeIrAInp, wy in wyear : vTradeIrAInp[t1,c,r,y,s,wy] <> 0} {
  printf "%s,%s,%s,%s,%s,%s,%.10g\n", t1,c,r,y,s,wy,vTradeIrAInp[t1,c,r,y,s,wy] >> "output/vTradeIrAInp.csv";
}
printf "comm,region,year,timeslice,wyear,value\n" > "output/vTradeIrAInpTot.csv";
for{(c, r, y, s) in mvTradeIrAInpTot, wy in wyear : vTradeIrAInpTot[c,r,y,s,wy] <> 0} {
  printf "%s,%s,%s,%s,%s,%.10g\n", c,r,y,s,wy,vTradeIrAInpTot[c,r,y,s,wy] >> "output/vTradeIrAInpTot.csv";
}
printf "trade,comm,region,year,timeslice,wyear,value\n" > "output/vTradeIrAOut.csv";
for{(t1, c, r, y, s) in mvTradeIrAOut, wy in wyear : vTradeIrAOut[t1,c,r,y,s,wy] <> 0} {
  printf "%s,%s,%s,%s,%s,%s,%.10g\n", t1,c,r,y,s,wy,vTradeIrAOut[t1,c,r,y,s,wy] >> "output/vTradeIrAOut.csv";
}
printf "comm,region,year,timeslice,wyear,value\n" > "output/vTradeIrAOutTot.csv";
for{(c, r, y, s) in mvTradeIrAOutTot, wy in wyear : vTradeIrAOutTot[c,r,y,s,wy] <> 0} {
  printf "%s,%s,%s,%s,%s,%.10g\n", c,r,y,s,wy,vTradeIrAOutTot[c,r,y,s,wy] >> "output/vTradeIrAOutTot.csv";
}
printf "expp,comm,value\n" > "output/vExportRowCum.csv";
for{(e, c) in mExpComm : vExportRowCum[e,c] <> 0} {
  printf "%s,%s,%.10g\n", e,c,vExportRowCum[e,c] >> "output/vExportRowCum.csv";
}
printf "expp,comm,region,year,timeslice,wyear,value\n" > "output/vExportRow.csv";
for{(e, c, r, y, s) in mExportRow, wy in wyear : vExportRow[e,c,r,y,s,wy] <> 0} {
  printf "%s,%s,%s,%s,%s,%s,%.10g\n", e,c,r,y,s,wy,vExportRow[e,c,r,y,s,wy] >> "output/vExportRow.csv";
}
printf "imp,comm,value\n" > "output/vImportRowCum.csv";
for{(i, c) in mImpComm : vImportRowCum[i,c] <> 0} {
  printf "%s,%s,%.10g\n", i,c,vImportRowCum[i,c] >> "output/vImportRowCum.csv";
}
printf "imp,comm,region,year,timeslice,wyear,value\n" > "output/vImportRow.csv";
for{(i, c, r, y, s) in mImportRow, wy in wyear : vImportRow[i,c,r,y,s,wy] <> 0} {
  printf "%s,%s,%s,%s,%s,%s,%.10g\n", i,c,r,y,s,wy,vImportRow[i,c,r,y,s,wy] >> "output/vImportRow.csv";
}
printf "trade,region,year,value\n" > "output/vTradeEac.csv";
for{(t1, r, y) in mTradeEac : vTradeEac[t1,r,y] <> 0} {
  printf "%s,%s,%s,%.10g\n", t1,r,y,vTradeEac[t1,r,y] >> "output/vTradeEac.csv";
}
printf "trade,region,year,value\n" > "output/vTradeFixom.csv";
for{(t1, r, y) in mTradeFixom : vTradeFixom[t1,r,y] <> 0} {
  printf "%s,%s,%s,%.10g\n", t1,r,y,vTradeFixom[t1,r,y] >> "output/vTradeFixom.csv";
}
printf "trade,region,year,value\n" > "output/vImportIrCost.csv";
for{(t1, r, y) in mImportIrCost : vImportIrCost[t1,r,y] <> 0} {
  printf "%s,%s,%s,%.10g\n", t1,r,y,vImportIrCost[t1,r,y] >> "output/vImportIrCost.csv";
}
printf "trade,region,year,value\n" > "output/vExportIrCost.csv";
for{(t1, r, y) in mExportIrCost : vExportIrCost[t1,r,y] <> 0} {
  printf "%s,%s,%s,%.10g\n", t1,r,y,vExportIrCost[t1,r,y] >> "output/vExportIrCost.csv";
}
printf "imp,region,year,value\n" > "output/vImportRowCost.csv";
for{(i, r, y) in mImportRowCost : vImportRowCost[i,r,y] <> 0} {
  printf "%s,%s,%s,%.10g\n", i,r,y,vImportRowCost[i,r,y] >> "output/vImportRowCost.csv";
}
printf "expp,region,year,value\n" > "output/vExportRowCost.csv";
for{(e, r, y) in mExportRowCost : vExportRowCost[e,r,y] <> 0} {
  printf "%s,%s,%s,%.10g\n", e,r,y,vExportRowCost[e,r,y] >> "output/vExportRowCost.csv";
}
printf "trade,year,value\n" > "output/vTradeCap.csv";
for{(t1, y) in mTradeSpan : vTradeCap[t1,y] <> 0} {
  printf "%s,%s,%.10g\n", t1,y,vTradeCap[t1,y] >> "output/vTradeCap.csv";
}
printf "trade,region,year,value\n" > "output/vTradeInv.csv";
for{(t1, r, y) in mTradeEac : vTradeInv[t1,r,y] <> 0} {
  printf "%s,%s,%s,%.10g\n", t1,r,y,vTradeInv[t1,r,y] >> "output/vTradeInv.csv";
}
printf "trade,year,value\n" > "output/vTradeNewCap.csv";
for{(t1, y) in mTradeNew : vTradeNewCap[t1,y] <> 0} {
  printf "%s,%s,%.10g\n", t1,y,vTradeNewCap[t1,y] >> "output/vTradeNewCap.csv";
}
printf "region,year,value\n" > "output/vTotalUserCosts.csv";
for{(r, y) in mvTotalUserCosts : vTotalUserCosts[r,y] <> 0} {
  printf "%s,%s,%.10g\n", r,y,vTotalUserCosts[r,y] >> "output/vTotalUserCosts.csv";
}
printf "value\n%s\n",vObjective > "output/vObjective.csv";


printf "value\n" > "output/variable_list.csv";
    printf "vTechInv\n" >> "output/variable_list.csv";
    printf "vTechEac\n" >> "output/variable_list.csv";
    printf "vTechRetCost\n" >> "output/variable_list.csv";
    printf "vTechFixom\n" >> "output/variable_list.csv";
    printf "vTechVarom\n" >> "output/variable_list.csv";
    printf "vSupCost\n" >> "output/variable_list.csv";
    printf "vEmsFuelTot\n" >> "output/variable_list.csv";
    printf "vBalance\n" >> "output/variable_list.csv";
    printf "vTotalCost\n" >> "output/variable_list.csv";
    printf "vObjective\n" >> "output/variable_list.csv";
    printf "vTaxCost\n" >> "output/variable_list.csv";
    printf "vSubsCost\n" >> "output/variable_list.csv";
    printf "vAggOutTot\n" >> "output/variable_list.csv";
    printf "vDummyImportCost\n" >> "output/variable_list.csv";
    printf "vDummyExportCost\n" >> "output/variable_list.csv";
    printf "vStorageFixom\n" >> "output/variable_list.csv";
    printf "vStorageVarom\n" >> "output/variable_list.csv";
    printf "vStorageShortCost\n" >> "output/variable_list.csv";
    printf "vTradeEac\n" >> "output/variable_list.csv";
    printf "vTradeFixom\n" >> "output/variable_list.csv";
    printf "vImportIrCost\n" >> "output/variable_list.csv";
    printf "vExportIrCost\n" >> "output/variable_list.csv";
    printf "vImportRowCost\n" >> "output/variable_list.csv";
    printf "vExportRowCost\n" >> "output/variable_list.csv";
    printf "vTechNewCap\n" >> "output/variable_list.csv";
    printf "vTechRetiredStock\n" >> "output/variable_list.csv";
    printf "vTechRetiredNewCap\n" >> "output/variable_list.csv";
    printf "vTechPhaseOut\n" >> "output/variable_list.csv";
    printf "vTechStockCap\n" >> "output/variable_list.csv";
    printf "vTechStockPhaseOut\n" >> "output/variable_list.csv";
    printf "vStoragePhaseOut\n" >> "output/variable_list.csv";
    printf "vStorageStockPhaseOut\n" >> "output/variable_list.csv";
    printf "vStorageOutStockCap\n" >> "output/variable_list.csv";
    printf "vStorageOutRetiredStock\n" >> "output/variable_list.csv";
    printf "vStorageOutRetiredNewCap\n" >> "output/variable_list.csv";
    printf "vStorageInpStockCap\n" >> "output/variable_list.csv";
    printf "vStorageInpRetiredStock\n" >> "output/variable_list.csv";
    printf "vStorageInpRetiredNewCap\n" >> "output/variable_list.csv";
    printf "vStorageStgStockCap\n" >> "output/variable_list.csv";
    printf "vStorageStgRetiredStock\n" >> "output/variable_list.csv";
    printf "vStorageStgRetiredNewCap\n" >> "output/variable_list.csv";
    printf "vStorageRetCost\n" >> "output/variable_list.csv";
    printf "vTradeStockCap\n" >> "output/variable_list.csv";
    printf "vTradePhaseOut\n" >> "output/variable_list.csv";
    printf "vTradeStockPhaseOut\n" >> "output/variable_list.csv";
    printf "vTradeRetiredStock\n" >> "output/variable_list.csv";
    printf "vTradeRetiredNewCap\n" >> "output/variable_list.csv";
    printf "vTradeRetCost\n" >> "output/variable_list.csv";
    printf "vTechCap\n" >> "output/variable_list.csv";
    printf "vTechAct\n" >> "output/variable_list.csv";
    printf "vTechInp\n" >> "output/variable_list.csv";
    printf "vTechOut\n" >> "output/variable_list.csv";
    printf "vTechAInp\n" >> "output/variable_list.csv";
    printf "vTechAOut\n" >> "output/variable_list.csv";
    printf "vSupOut\n" >> "output/variable_list.csv";
    printf "vSupReserve\n" >> "output/variable_list.csv";
    printf "vDemInp\n" >> "output/variable_list.csv";
    printf "vOutTot\n" >> "output/variable_list.csv";
    printf "vInpTot\n" >> "output/variable_list.csv";
# [agg-rewrite] vInp2Lo/vOut2Lo retired
#    printf "vInp2Lo\n" >> "output/variable_list.csv";
#    printf "vOut2Lo\n" >> "output/variable_list.csv";
    printf "vSupOutTot\n" >> "output/variable_list.csv";
    printf "vTechInpTot\n" >> "output/variable_list.csv";
    printf "vTechOutTot\n" >> "output/variable_list.csv";
    printf "vStorageInpTot\n" >> "output/variable_list.csv";
    printf "vStorageOutTot\n" >> "output/variable_list.csv";
    printf "vStorageAInp\n" >> "output/variable_list.csv";
    printf "vStorageAOut\n" >> "output/variable_list.csv";
    printf "vDummyImport\n" >> "output/variable_list.csv";
    printf "vDummyExport\n" >> "output/variable_list.csv";
    printf "vStorageInp\n" >> "output/variable_list.csv";
    printf "vStorageOut\n" >> "output/variable_list.csv";
    printf "vStorageLevel\n" >> "output/variable_list.csv";
    printf "vStorageShort\n" >> "output/variable_list.csv";
    printf "vStorageInv\n" >> "output/variable_list.csv";
    printf "vStorageEac\n" >> "output/variable_list.csv";
    printf "vStorageOutCap\n" >> "output/variable_list.csv";
    printf "vStorageStgCap\n" >> "output/variable_list.csv";
    printf "vStorageStgNewCap\n" >> "output/variable_list.csv";
    printf "vStorageInpCap\n" >> "output/variable_list.csv";
    printf "vStorageInpNewCap\n" >> "output/variable_list.csv";
    printf "vStorageOutNewCap\n" >> "output/variable_list.csv";
    printf "vImportTot\n" >> "output/variable_list.csv";
    printf "vExportTot\n" >> "output/variable_list.csv";
    printf "vTradeIr\n" >> "output/variable_list.csv";
    printf "vTradeIrAInp\n" >> "output/variable_list.csv";
    printf "vTradeIrAInpTot\n" >> "output/variable_list.csv";
    printf "vTradeIrAOut\n" >> "output/variable_list.csv";
    printf "vTradeIrAOutTot\n" >> "output/variable_list.csv";
    printf "vExportRowCum\n" >> "output/variable_list.csv";
    printf "vExportRow\n" >> "output/variable_list.csv";
    printf "vImportRowCum\n" >> "output/variable_list.csv";
    printf "vImportRow\n" >> "output/variable_list.csv";
    printf "vTradeCap\n" >> "output/variable_list.csv";
    printf "vTradeInv\n" >> "output/variable_list.csv";
    printf "vTradeNewCap\n" >> "output/variable_list.csv";
    printf "vTotalUserCosts\n" >> "output/variable_list.csv";


printf "set,value\n" > "output/raw_data_set.csv";
for {c in comm} {
    printf "comm,%s\n", c >> "output/raw_data_set.csv";
}
for {r in region} {
    printf "region,%s\n", r >> "output/raw_data_set.csv";
}
for {y in mMidMilestone} {
    printf "year,%s\n", y >> "output/raw_data_set.csv";
}
for {s in timeslice} {
    printf "timeslice,%s\n", s >> "output/raw_data_set.csv";
}
for {s1 in sup} {
    printf "sup,%s\n", s1 >> "output/raw_data_set.csv";
}
for {d in dem} {
    printf "dem,%s\n", d >> "output/raw_data_set.csv";
}
for {t in tech} {
    printf "tech,%s\n", t >> "output/raw_data_set.csv";
}
for {st1 in stg} {
    printf "stg,%s\n", st1 >> "output/raw_data_set.csv";
}
for {t1 in trade} {
    printf "trade,%s\n", t1 >> "output/raw_data_set.csv";
}
for {e in expp} {
    printf "expp,%s\n", e >> "output/raw_data_set.csv";
}
for {i in imp} {
    printf "imp,%s\n", i >> "output/raw_data_set.csv";
}
for {g in group} {
    printf "group,%s\n", g >> "output/raw_data_set.csv";
}
for {wth1 in weather} {
    printf "weather,%s\n", wth1 >> "output/raw_data_set.csv";
}
for {lv in levy} {
    printf "levy,%s\n", lv >> "output/raw_data_set.csv";
}
for {tr in tier} {
    printf "tier,%s\n", tr >> "output/raw_data_set.csv";
}
for {wy in wyear} {
    printf "wyear,%s\n", wy >> "output/raw_data_set.csv";
}
printf  '"done",,"%s"\n', time2str(gmtime(), "%Y-%m-%d %M:%H:S %TZ") >> "output/log.csv";
end;
