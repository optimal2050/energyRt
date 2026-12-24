* energyRt 0.71
* Energy Systems Modeling Toolbox for R
* https://energyRt.org

$include inc1.gms

OPTION RESLIM=50000, PROFILE=0, SOLVEOPT=REPLACE;
OPTION ITERLIM=999999, LIMROW=0, LIMCOL=0, SOLPRINT=OFF;
*OPTION RESLIM=50000, PROFILE=1, SOLVEOPT=REPLACE;
*OPTION ITERLIM=999999, LIMROW=10000, LIMCOL=10000, SOLPRINT=ON;

* start log file
file log_stat / 'output/log.csv'/;
log_stat.lp = 1;
put log_stat;
put "parameter,value,time"/;
put '"model language",gams,"' GYear(JNow):0:0 "-" GMonth(JNow):0:0 "-" GDay(JNow):0:0 " " GHour(JNow):0:0 ":" GMinute(JNow):0:0 ":" GSecond(JNow):0:0'"'/;
put '"model definition",,"' GYear(JNow):0:0 "-" GMonth(JNow):0:0 "-" GDay(JNow):0:0 " " GHour(JNow):0:0 ":" GMinute(JNow):0:0 ":" GSecond(JNow):0:0'"'/;

* Main sets
sets
comm   commodity
region region
year   year
timeslice  time timeslices
process any process - see the subsets below
sup(process)    supply
dem(process)    demand
tech(process)   technology
stg(process)    storage
trade(process)  trade between regions
expp(process)   export to the rest of the world (ROW)
imp(process)    import from the ROW
group  group of input or output commodities in technology
weather weather
levy   tax or subsidy instrument
tier   storage level-target tier
wyear  weather year
;

alias (tech, techp), (stg, stgp), (trade, tradep), (region, regionp), (year, yearp), (year, yeare), (year, yearn);
alias (timeslice, timeslicep), (timeslice, timeslicepp), (group, groupp), (comm, commp), (comm, acomm), (comm, comme), (sup, supp);
alias (region, src), (region, dst), (region, region2), (year, year2), (timeslice, timeslice2);

* Set MEMBERS are included here, ahead of the equations. GAMS domain-checks a
* quoted label at compile time, and a folded parameter is looked up at the
* artificial member by its quoted label (pX(tech, ANYREGION, year)), so the
* members must be known before the equations that use them. Maps and value
* parameters are included after the equations (data.gms).
$include sets.gms

* Mapping sets
sets
mCommReg(comm, region)        Commodity to region mapping (to filter out unused cases)
mSameRegion(region, region)   The same region (used in GLPK)
mSameTimeslice(timeslice, timeslice)      The same timeslice (used in GLPK)
*! technology:input
mMilestoneFirst(year)          First period milestone
mMilestoneLast(year)           Last period milestone
mMilestoneNext(year, year)     Next period milestone
mMilestoneHasNext(year)        Is there next period milestone
mStartMilestone(year, year)    Start of the period
mEndMilestone(year, year)      End of the period
mMidMilestone(year)            Milestone year
mWyearYear(wyear, year)        Weather years of a milestone
mCommTimeslice(comm, timeslice)        Commodity to timeslice
mCommTimesliceOrParent(comm, timeslice, timeslice)
mTechRetirement(tech)          Early retirement option
mTechRetCost(tech, region, year)  Costs of early retirement
mTechUpgrade(tech, tech)       Upgrade technology (not implemented yet)
mTechInpComm(tech, comm)       Input commodity
mTechOutComm(tech, comm)       Output commodity
mTechInpGroup(tech, group)     Group input
mTechOutGroup(tech, group)     Group output
mTechOneComm(tech, comm)       Commodity without group
*
mTechGroupComm(tech, group, comm)  Mapping between commodity-groups and commodities
* Aux input comm map
mTechAInp(tech, comm)            Auxiliary input
* Aux output comm map
mTechAOut(tech, comm)            Auxiliary output
*
mTechNew(tech, region, year)     Technologies available for investment
mTechSpan(tech, region, year)    Availability of each technology by regions and milestone years
mTechTimeslice(tech, timeslice)          Technology to timeslice-level
* Supply
mSupTimeslice(sup, timeslice)             Supply to timeslices-level
mSupComm(sup, comm)               Supplied commodities
mSupSpan(sup, region)             Supply in regions
* Demand
mDemComm(dem, comm)               Demand commodities
* Ballance
mUpComm(comm)  Commodity balance type TOTAL SUPPLY <= TOTAL DEMAND
mLoComm(comm)  Commodity balance type TOTAL SUPPLY >= TOTAL DEMAND
mFxComm(comm)  Commodity balance type TOTAL SUPPLY == TOTAL DEMAND
* Storage
mStorageFullYear(stg)              Mapping of storage with joint timeslice
mStorageComm(stg, comm)            Mapping of storage technology and respective commodity
* The three storage commodity ROLES -- what fills the store, what it releases,
* and what it HOLDS. All default from @commodity, so for a storage written the
* old way the three are identical to mStorageComm above.
mStorageInpComm(stg, comm)         Storage input commodity (the charging side)
mStorageOutComm(stg, comm)         Storage output commodity (the discharging side)
mStorageStgComm(stg, comm)         Storage stored commodity (the level)
mStorageAInp(stg, comm)            Aux-commodity input to storage
mStorageAOut(stg, comm)            Aux-commodity output from storage
mStorageNew(stg, region, year)     Storage available for investment
mStorageSpan(stg, region, year)    Storage set showing if the storage may exist in the year and region
*mStorageOMCost(stg, region, year)  drop
mStorageFixom(stg, region, year)   add
mStorageVarom(stg, region, year)   add
mStorageShortCost(stg, region, year)   Storage with a level target (shortfall cost)
mStorageEac(stg, region, year)
mTimesliceNext(timeslice, timeslice)           Next timeslice
mTimesliceFYearNext(timeslice, timeslice)      Next timeslice joint
* Trade and the ROW
mTradeTimeslice(trade, timeslice)          Trade to timeslice
mTradeComm(trade, comm)            Trade commodities
mTradeRoutes(trade, region, region)
mTradeIrAInp(trade, comm)          Auxiliary  input commodity in source region
mTradeIrAOut(trade, comm)          Auxiliary output commodity in source region
mExpComm(expp, comm)               Export commodities
mImpComm(imp, comm)                Import commodities
mExpTimeslice(expp, timeslice)             Export to timeslice
mImpTimeslice(imp, timeslice)              Import to timeslice
* Mapping for Salvage (temporary)
mDiscountZero(region)
mTimesliceParentChildE(timeslice, timeslice)   Child timeslice or the same
mTimesliceParentChild(timeslice, timeslice)    Child timeslice not the same
mTimesliceFamily(timeslice, timeslice)         Immediate timeslice parent-child (one level) [agg-rewrite]
* [nested-regions] spatial twin of mTimesliceFamily. No pRegionAgg counterpart:
* regional quantities are extensive and simply add up. Empty without a geoscale.
mRegionFamily(region, region)      Immediate region parent-child (one level) [nested-regions]
mCommRegion(comm, region)          Region level a commodity is balanced at [nested-regions]
*
mTradeRoutes(trade, region, region)
mTradeSpan(trade, year)
mTradeNew(trade, year)
mTradeOlifeInf(trade)
mTradeEac(trade, region, year)
mTradeCapacityVariable(trade)
mTradeInv(trade, region, year)
mTradeFixom(trade, region, year)
mAggregateFactor(comm, comm)
;

* Parameter
parameters
* Fraction of a year of selected time timeslices
pYearFraction(year)   fraction of sum of sampled timeslices in year -- experimental
* Technology parameters
pTechOlife(tech, region)                           Operational life of technologies
pTechVariantWeight(tech)                           Weight of a capacity variant in the effective capacity of its base
pTradeVariantWeight(trade)                         Weight of a capacity variant in the effective capacity of its base trade
pStorageVariantWeight(stg)                         Weight of a capacity variant in the effective capacities of its base storage
pTechCinp2ginp(tech, comm, region, year, timeslice)    Commodity input to group input
pTechGinp2use(tech, group, region, year, timeslice)    Group input into use
pTechCinp2use(tech, comm, region, year, timeslice)     Commodity input to use
pTechUse2cact(tech, comm, region, year, timeslice)     Use to commodity activity
pTechCact2cout(tech, comm, region, year, timeslice)    Commodity activity to commodity output
pTechEmisComm(tech, comm)                          Combustion factor for input commodity (from 0 to 1)
* Auxiliary input commodities
pTechAct2AInp(tech, comm, region, year, timeslice)     Activity to aux-commodity input
pTechCap2AInp(tech, comm, region, year, timeslice)     Capacity to aux-commodity input
pTechNCap2AInp(tech, comm, region, year, timeslice)     New capacity to aux-commodity input
pTechPho2AInp(tech, comm, region, year, timeslice)      Technology end-of-life aux input
pTechPho2AOut(tech, comm, region, year, timeslice)      Technology end-of-life aux output
pTechRet2AInp(tech, comm, region, year, timeslice)      Technology early-retirement aux input
pTechRet2AOut(tech, comm, region, year, timeslice)      Technology early-retirement aux output
pStoragePho2AInp(stg, comm, region, year, timeslice)    Storage end-of-life aux input
pStoragePho2AOut(stg, comm, region, year, timeslice)    Storage end-of-life aux output
pStorageRet2AInp(stg, comm, region, year, timeslice)    Storage early-retirement aux input
pStorageRet2AOut(stg, comm, region, year, timeslice)    Storage early-retirement aux output
pTechCinp2AInp(tech, comm, comm, region, year, timeslice)    Commodity input to aux-commodity input
pTechCout2AInp(tech, comm, comm, region, year, timeslice)    Commodity output to aux-commodity input
* Aux output comm map
pTechAct2AOut(tech, comm, region, year, timeslice)     Activity to aux-commodity output
pTechCap2AOut(tech, comm, region, year, timeslice)     Capacity to aux-commodity output
pTechNCap2AOut(tech, comm, region, year, timeslice)     New capacity to aux-commodity output
pTechCinp2AOut(tech, comm, comm, region, year, timeslice)     Commodity to aux-commodity output
pTechCout2AOut(tech, comm, comm, region, year, timeslice)     Commodity-output to aux-commodity input
*
pTechFixom(tech, region, year)                      Fixed Operating and maintenance (O&M) costs (per unit of capacity)
pTechVarom(tech, region, year, timeslice)               Variable O&M costs (per unit of acticity)
pTechInvcost(tech, region, year)                    Overnight Investment costs (per unit of capacity)
pTechEac(tech, region, year)                        Equivalent annual (investment) cost
pTechRetCost(tech, region, year)                    Early retirement costs
pTechShareLo(tech, comm, region, year, timeslice)       Lower bound of the share of the commodity in total group input or output
pTechShareUp(tech, comm, region, year, timeslice)       Upper bound of the share of the commodity in total group input or output
pTechAfLo(tech, region, year, timeslice)                Lower bound on availability factor by timeslices
pTechAfUp(tech, region, year, timeslice)                Upper bound on availability factor by timeslices
pTechRampUp(tech, region, year, timeslice)              Ramp Up on availability factor
pTechRampDown(tech, region, year, timeslice)            Ramp Down on availability
pTechAfsLo(tech, region, year, timeslice)               Lower bound on availability factor by groups of timeslices
pTechAfsUp(tech, region, year, timeslice)               Upper bound on availability factor by groups of timeslices
pTechAfcLo(tech, comm, region, year, timeslice)         Lower bound for commodity output
pTechAfcUp(tech, comm, region, year, timeslice)         Upper bound for commodity output
pTechStock(tech, region, year)                      Technology capacity stock
pTechStockNew(tech, region, year)                   Exogenous capacity commissioned at this milestone
pTechStockSurv(tech, region, year)                  Share of the previous milestone stock that the schedule keeps
pTechCapUp(tech, region, year)                      Upper bound on technology capacity
pTechCapLo(tech, region, year)                      Lower bound on technology capacity
pTechNewCapUp(tech, region, year)                   Upper bound on new technology capacity
pTechNewCapLo(tech, region, year)                   Lower bound on new technology capacity
pTechRetUp(tech, region, year)                      Upper bound on early retirement
pTechRetLo(tech, region, year)                      Lower bound on early retirement
pTechCap2act(tech)                                  Technology capacity units to activity units conversion factor
pTechCvarom(tech, comm, region, year, timeslice)        Commodity-specific variable costs (per unit of commodity input or output)
pTechAvarom(tech, comm, region, year, timeslice)        Auxilary Commodity-specific variable costs (per unit of commodity input or output)
* Rates
* pXPayback narrows the annuity to a cost-recovery period shorter than the
* operational life; pXOlife still governs when capacity operates. Used in
* eqTechEac / eqStorageEac / eqTradeEac below (ported from GLPK 2026-08-19).
pWacc(region, year)                                 Weighted average cost of capital (can be region and year specific)
pSdr(region, year)                                  Social discount rate (can be region and year specific)
pTechWacc(tech, region, year)                       Technology-specific cost of capital
pStorageOutWacc(stg, region, year)                     Storage-specific cost of capital
pTradeWacc(trade, region, year)                     Trade-specific cost of capital
pTechPayback(tech, region, year)                    Cost-recovery period of a technology
pStorageOutPayback(stg, region, year)                  Cost-recovery period of a storage
pTradePayback(trade, region, year)                  Cost-recovery period of a trade
pDiscountFactor(region, year)                       Discount factor (cumulative)
pObjWeight(region, year)                            Objective weight (year quality x region priority)
pDiscountFactorMileStone(region, year)              Discount factor (cumulative) sum for MileStone
* Supply
pSupCost(sup, comm, region, year, timeslice)            Costs of supply (price per unit)
pSupAvaUp(sup, comm, region, year, timeslice)           Upper bound for supply
pSupAvaLo(sup, comm, region, year, timeslice)           Lower bound for supply
pSupReserveUp(sup, comm, region)                    Upper constraint on cumulative supply
pSupReserveLo(sup, comm, region)                    Lower constraint on cumulative supply
* Demand
pDemand(dem, comm, region, year, timeslice)             Exogenous demand
pDemScale(dem, region, year)                            Demand scale by year
* Emissions
pEmissionFactor(comm, comm)                         Emission factor
* Dummy import
pDummyImportCost(comm, region, year, timeslice)         Dummy costs parameters (for debugging)
pDummyExportCost(comm, region, year, timeslice)         Dummy costs parameters (for debuging)
* Taxes and subsidies
pTaxCostInp(levy, comm, region, year, timeslice)              Commodity taxes for input
pTaxCostOut(levy, comm, region, year, timeslice)              Commodity taxes for output
pTaxCostBal(levy, comm, region, year, timeslice)              Commodity taxes for balance
pSubCostInp(levy, comm, region, year, timeslice)              Commodity subsidies for input
pSubCostOut(levy, comm, region, year, timeslice)              Commodity subsidies for output
pSubCostBal(levy, comm, region, year, timeslice)              Commodity subsidies for balance
pTaxProcAct(levy, process, region, year, timeslice)        Process tax per unit of activity
pTaxProcInp(levy, process, comm, region, year, timeslice)  Process tax per unit consumed
pTaxProcOut(levy, process, comm, region, year, timeslice)  Process tax per unit produced
pTaxProcCap(levy, process, region, year)                   Process tax per unit of capacity
pTaxProcNcap(levy, process, region, year)                  Process tax per unit of new capacity
pTaxProcInpCap(levy, process, region, year)                Process tax per unit of storage charger capacity
pTaxProcInpNcap(levy, process, region, year)               Process tax per unit of new storage charger capacity
pTaxProcOutCap(levy, process, region, year)                Process tax per unit of storage discharger capacity
pTaxProcOutNcap(levy, process, region, year)               Process tax per unit of new storage discharger capacity
pSubProcAct(levy, process, region, year, timeslice)        Process subsidy per unit of activity
pSubProcInp(levy, process, comm, region, year, timeslice)  Process subsidy per unit consumed
pSubProcOut(levy, process, comm, region, year, timeslice)  Process subsidy per unit produced
pSubProcCap(levy, process, region, year)                   Process subsidy per unit of capacity
pSubProcNcap(levy, process, region, year)                  Process subsidy per unit of new capacity
pSubProcInpCap(levy, process, region, year)                Process subsidy per unit of storage charger capacity
pSubProcInpNcap(levy, process, region, year)               Process subsidy per unit of new storage charger capacity
pSubProcOutCap(levy, process, region, year)                Process subsidy per unit of storage discharger capacity
pSubProcOutNcap(levy, process, region, year)               Process subsidy per unit of new storage discharger capacity
* Aggregation
pAggregateFactor(comm, comm)                        Aggregation factor of commodities
* System parameters
pPeriodLen(year)        Length of milestone-year-period
pWyearWeight(wyear, year)   Weight of a weather year in a milestone
pTimesliceShare(timeslice)      Timeslice share in year
pTimesliceWeight(year, timeslice)     Timeslice weight
pTimesliceAgg(year, timeslice, timeslice)   Intensive timeslice aggregation weight (parent from child) [agg-rewrite]
ordYear(year)           ord year (used in GLPK-MathProg)
cardYear(year)          card year (used in GLPK-MathProg)
;

* Storage technology parameters
parameters
pStorageInpEff(stg, comm, region, year, timeslice)      Storage input efficiency
pStorageOutEff(stg, comm, region, year, timeslice)      Storage output efficiency
pStorageStgEff(stg, comm, region, year, timeslice)      Storage time-efficiency (annual)
pStorageOutStock(stg, region, year)                    Storage capacity stock
pStorageOutStockNew(stg, region, year)    Exogenous capacity commissioned at this milestone
pStorageOutStockSurv(stg, region, year)   Share of the previous milestone stock that the schedule keeps
pStorageOutCapUp(stg, region, year)                    Upper bound on storage capacity
pStorageInpCap2act(stg)                             Storage charging capacity to annual flow
pStorageOutCap2act(stg)                             Storage discharging capacity to annual flow
pStorageInpStock(stg, region, year)                 Storage exogenous charging capacity
pStorageInpStockNew(stg, region, year)    Exogenous capacity commissioned at this milestone
pStorageInpStockSurv(stg, region, year)   Share of the previous milestone stock that the schedule keeps
pStorageInpInvcost(stg, region, year)               Storage investment cost per unit of charging capacity
pStorageInpFixom(stg, region, year)                 Storage fixed OM cost per unit of charging capacity
pStorageInpEac(stg, region, year)                   Storage annualised charging-capacity investment cost
pStorageInpCapLo(stg, region, year)                 Lower bound on storage charging capacity
pStorageInpCapUp(stg, region, year)                 Upper bound on storage charging capacity
pStorageInpNewCapLo(stg, region, year)              Lower bound on new storage charging capacity
pStorageInpNewCapUp(stg, region, year)              Upper bound on new storage charging capacity
pStorageInp2outLo(stg, region, year)                Lower bound on the charge-to-discharge ratio
pStorageInp2outUp(stg, region, year)                Upper bound on the charge-to-discharge ratio
pStorageInp2stgLo(stg, region, year)                Lower bound on the charging C-rate (1 per hour)
pStorageInp2stgUp(stg, region, year)                Upper bound on the charging C-rate (1 per hour)
pStorageStgStock(stg, region, year)                 Storage exogenous energy capacity
pStorageStgStockNew(stg, region, year)    Exogenous capacity commissioned at this milestone
pStorageStgStockSurv(stg, region, year)   Share of the previous milestone stock that the schedule keeps
pStorageStgInvcost(stg, region, year)               Storage investment cost per unit of energy capacity
pStorageStgFixom(stg, region, year)                 Storage fixed OM cost per unit of energy capacity
pStorageStgEac(stg, region, year)                   Storage annualised energy-capacity investment cost
pStorageStgCapLo(stg, region, year)                 Lower bound on storage energy capacity
pStorageStgCapUp(stg, region, year)                 Upper bound on storage energy capacity
pStorageStgNewCapLo(stg, region, year)              Lower bound on new storage energy capacity
pStorageStgNewCapUp(stg, region, year)              Upper bound on new storage energy capacity
pStorageOutCapLo(stg, region, year)                    Lower bound on storage capacity
pStorageOutNewCapUp(stg, region, year)                 Upper bound on new storage capacity
pStorageOutNewCapLo(stg, region, year)                 Lower bound on new storage capacity
pStorageOutRetUp(stg, region, year)                    Upper bound on early retirement
pStorageOutRetLo(stg, region, year)                    Lower bound on early retirement
pStorageOlife(stg, region)                          Storage operational life
pStorageCostStore(stg, region, year, timeslice)         Storing costs per stored amount (annual)
pStorageCostInp(stg, region, year, timeslice)           Storage input costs
pStorageCostOut(stg, region, year, timeslice)           Storage output costs
pStorageTargetCost(stg, tier, region, year, timeslice)  Storage level-target shortfall cost per unit short (annual)
pStorageOutFixom(stg, region, year)                    Storage fixed O&M costs
pStorageOutInvcost(stg, region, year)                  Storage investment costs
pStorageOutEac(stg, region, year)                      Storage equivalent annual costs
pStorageOutRetCost(stg, region, year)                  Storage early retirement costs

* Symmetry fill for the charging and storing parts -- declared, not used by
* any equation (storage retirement has no equation in any back-end).
pStorageInpRetUp(stg, region, year)                    Upper bound on early retirement of charging capacity
pStorageInpRetLo(stg, region, year)                    Lower bound on early retirement of charging capacity
pStorageInpWacc(stg, region, year)                     Storage charging-side cost of capital
pStorageInpPayback(stg, region, year)                  Cost-recovery period of charging capacity
pStorageInpRetCost(stg, region, year)                  Charging-capacity early retirement costs
pStorageStgRetUp(stg, region, year)                    Upper bound on early retirement of energy capacity
pStorageStgRetLo(stg, region, year)                    Lower bound on early retirement of energy capacity
pStorageStgWacc(stg, region, year)                     Storage energy-side cost of capital
pStorageStgPayback(stg, region, year)                  Cost-recovery period of energy capacity
pStorageStgRetCost(stg, region, year)                  Energy-capacity early retirement costs
pStorageDurationLo(stg, region, year)               Storage energy-to-power ratio, hours, lower bound
pStorageDurationUp(stg, region, year)               Storage energy-to-power ratio, hours, upper bound
pStorageAfLo(stg, region, year, timeslice)              Storage availability factor lower bound (minimum charging level)
pStorageAfUp(stg, region, year, timeslice)              Storage availability factor upper bound (maximum charging level)
pStorageTarget(stg, tier, region, year, timeslice)      Storage level target (soft floor) per tier, share of capacity
*pStorageAfsLo(tech, region, year, timeslice)           add parameter and eq?
*pStorageAfsUp(tech, region, year, timeslice)           add parameter and eq?
pStorageInpAfUp(stg, comm, region, year, timeslice)      Storage input upper bound
pStorageInpAfLo(stg, comm, region, year, timeslice)      Storage input lower bound
pStorageOutAfUp(stg, comm, region, year, timeslice)      Storage output upper bound
pStorageOutAfLo(stg, comm, region, year, timeslice)      Storage output lower bound
pStorageNCap2Stg(stg, comm, region, year, timeslice)    Initial storage charge level for new investment
pStorageStartLevel(stg, comm, region, year, timeslice)      Initial storage charge level for stock
pStorageStg2AInp(stg, comm, region, year, timeslice)    Storage level to auxilary input
pStorageStg2AOut(stg, comm, region, year, timeslice)    Storage level output
pStorageCinp2AInp(stg, comm, region, year, timeslice)   Storage input to auxilary input
pStorageCinp2AOut(stg, comm, region, year, timeslice)   Storage input to auxilary output
pStorageCout2AInp(stg, comm, region, year, timeslice)   Storage output to auxilary input
pStorageCout2AOut(stg, comm, region, year, timeslice)   Storage output to auxilary output
pStorageOutCap2AInp(stg, comm, region, year, timeslice)   Storage discharging capacity to auxilary input
pStorageOutCap2AOut(stg, comm, region, year, timeslice)   Storage discharging capacity to auxilary output
pStorageOutNCap2AInp(stg, comm, region, year, timeslice)  Storage new discharging capacity to auxilary input
pStorageOutNCap2AOut(stg, comm, region, year, timeslice)  Storage new discharging capacity to auxilary output
pStorageInpCap2AInp(stg, comm, region, year, timeslice)   Storage charging capacity to auxilary input
pStorageInpCap2AOut(stg, comm, region, year, timeslice)   Storage charging capacity to auxilary output
pStorageInpNCap2AInp(stg, comm, region, year, timeslice)  Storage new charging capacity to auxilary input
pStorageInpNCap2AOut(stg, comm, region, year, timeslice)  Storage new charging capacity to auxilary output
pStorageStgCap2AInp(stg, comm, region, year, timeslice)   Storage energy capacity to auxilary input
pStorageStgCap2AOut(stg, comm, region, year, timeslice)   Storage energy capacity to auxilary output
pStorageStgNCap2AInp(stg, comm, region, year, timeslice)  Storage new energy capacity to auxilary input
pStorageStgNCap2AOut(stg, comm, region, year, timeslice)  Storage new energy capacity to auxilary output
;
* Trade parameters
parameters
pTradeIrEff(trade, region, region, year, timeslice)     Inter-regional trade efficiency
pTradeIrUp(trade, region, region, year, timeslice)      Upper bound on trade flow
pTradeIrLo(trade, region, region, year, timeslice)      Lower bound on trade flow
pTradeIrAfUp(trade, region, region, year, timeslice)    Upper availability factor of trade flow
pTradeIrAfLo(trade, region, region, year, timeslice)    Lower availability factor of trade flow
pTradeIrAfsUp(trade, region, region, year, timeslice)   Upper availability factor of trade flow over a timeframe
pTradeIrAfsLo(trade, region, region, year, timeslice)   Lower availability factor of trade flow over a timeframe
pTradeWeatherAfUp(weather, trade, region, region)   Weather factor of a trade route rating
pTradeWeatherAfLo(weather, trade, region, region)   Weather factor of a trade route rating
pTradeWeatherAfsUp(weather, trade, region, region)   Weather factor of a trade route rating
pTradeWeatherAfsLo(weather, trade, region, region)   Weather factor of a trade route rating
pTradeIrVarom(trade, region, region, year, timeslice)    Costs of trade flow
pTradeIrMarkup(trade, region, region, year, timeslice)  Markup of trade flow
* Aux input and output
pTradeIrCsrc2Ainp(trade, comm, region, region, year, timeslice)   Auxiliary input commodity in source region
pTradeIrCsrc2Aout(trade, comm, region, region, year, timeslice)   Auxiliary output commodity in source region
pTradeIrCdst2Ainp(trade, comm, region, region, year, timeslice)   Auxiliary input commodity in destination region
pTradeIrCdst2Aout(trade, comm, region, region, year, timeslice)   Auxiliary output commodity in destination region
pTradeNCap2AInp(trade, comm, region, year, timeslice)   New trade capacity to aux-commodity input
pTradeNCap2AOut(trade, comm, region, year, timeslice)   New trade capacity to aux-commodity output
pTradePho2AInp(trade, comm, region, year, timeslice)    Trade end-of-life aux input
pTradePho2AOut(trade, comm, region, year, timeslice)    Trade end-of-life aux output
pTradeRet2AInp(trade, comm, region, year, timeslice)    Trade early-retirement aux input
pTradeRet2AOut(trade, comm, region, year, timeslice)    Trade early-retirement aux output
pExportRowRes(expp)                                  Upper bound on cumulative export to the ROW
pExportRowUp(expp, region, year, timeslice)              Upper bound on export to the ROW
pExportRowLo(expp, region, year, timeslice)              Lower bound on export to the ROW
pExportRowPrice(expp, region, year, timeslice)           Export prices to the ROW
pImportRowRes(imp)                                   Upper bound on cumulative import to the ROW
pImportRowUp(imp, region, year, timeslice)               Upper bount on import from the ROW
pImportRowLo(imp, region, year, timeslice)               Lower bound on import from the ROW
pImportRowPrice(imp, region, year, timeslice)            Import prices from the ROW
pTradeStock(trade, year)                             Existing capacity
pTradeStockNew(trade, year)    Exogenous capacity commissioned at this milestone
pTradeStockSurv(trade, year)   Share of the previous milestone stock that the schedule keeps
pTradeCapUp(trade, year)                             Upper bound on trade capacity
pTradeCapLo(trade, year)                             Lower bound on trade capacity
pTradeNewCapUp(trade, year)                          Upper bound on new trade capacity
pTradeNewCapLo(trade, year)                          Lower bound on new trade capacity
pTradeRetUp(trade, year)                             Upper bound on early retirement
pTradeRetLo(trade, year)                             Lower bound on early retirement
pTradeOlife(trade)                                   Operational life
pTradeInvcost(trade, region, year)                   Overnight investment costs
pTradeEac(trade, region, year)                       Equivalent annual costs
pTradeRetCost(trade, region, year)                   Early retirement costs
pTradeFixom(trade, region, year)                             Fixed O&M costs
* [removed] pTradeVarom -- a dead parameter no equation ever read. NOT the
* `trade@varom` slot, which IS priced, as pTradeIrVarom (see eqExportIrCost).
pTradeCap2Act(trade)                                 Capacity to activity factor
;

* Weather mapping
sets
mWeatherTimeslice(weather, timeslice)
mWeatherRegion(weather, region)
* (weather, region, regionp): the region whose pWeather series a process
* operating in `region` reads. Identity where the weather is declared at the
* region that uses it; a coarser regionp lets ONE series serve every child.
mWeatherRegionAt(weather, region, region)
mSupWeatherLo(weather, sup)
mSupWeatherUp(weather, sup)
mImpWeatherLo(weather, imp)
mImpWeatherUp(weather, imp)
mExpWeatherLo(weather, expp)
mExpWeatherUp(weather, expp)
mDemWeather(weather, dem)
mTechWeatherAfLo(weather, tech)
mTechWeatherAfUp(weather, tech)
mTechWeatherAfsLo(weather, tech)
mTechWeatherAfsUp(weather, tech)
mTechWeatherAfcLo(weather, tech, comm)
mTechWeatherAfcUp(weather, tech, comm)
mTechWeatherCinp2use(weather, tech, comm)
mTradeWeatherIrEff(weather, trade, src, dst)
mStorageWeatherStgEff(weather, stg)
mStorageWeatherOutEff(weather, stg)
mStorageWeatherInpEff(weather, stg)
mTechWeatherGinp2use(weather, tech, group)
mTechWeatherCinp2ginp(weather, tech, comm)
mTechWeatherCact2cout(weather, tech, comm)
mTechWeatherUse2cact(weather, tech, comm)
mStorageWeatherAfLo(weather, stg)
mStorageWeatherAfUp(weather, stg)
mStorageWeatherInpAfUp(weather, stg)
mStorageWeatherInpAfLo(weather, stg)
mStorageWeatherOutAfUp(weather, stg)
mStorageWeatherOutAfLo(weather, stg)
;
* Weather parameter
parameters
pWeather(weather, wyear, region, year, timeslice)          weather factors
pSupWeatherUp(weather, sup)                     weather factor for supply upper value (ava.up)
pSupWeatherLo(weather, sup)                     weather factor for supply lower value (ava.lo)
pImpWeatherUp(weather, imp)                     weather factor for import upper value (imp.up)
pImpWeatherLo(weather, imp)                     weather factor for import lower value (imp.lo)
pExpWeatherUp(weather, expp)                    weather factor for export upper value (exp.up)
pExpWeatherLo(weather, expp)                    weather factor for export lower value (exp.lo)
pDemWeather(weather, dem)                       weather factor for demand
pTechWeatherAfLo(weather, tech)                 weather factor for technology availability lower value (af.lo)
pTechWeatherAfUp(weather, tech)                 weather factor for technology availability upper value (af.up)
pTechWeatherAfsLo(weather, tech)                weather factor for technology availability lower value (af.lo)
pTechWeatherAfsUp(weather, tech)                weather factor for technology availability upper value (afs.lo)
pTechWeatherAfcLo(weather, tech, comm)          weather factor for technology availability lower value (afs.lo)
pTechWeatherAfcUp(weather, tech, comm)          weather factor for commodity availability upper value (afc.lo)
pTechWeatherCinp2use(weather, tech, comm)       weather factor for the input-to-use efficiency (cinp2use)
pTradeWeatherIrEff(weather, trade, src, dst)  weather factor for wteff
pStorageWeatherStgEff(weather, stg)  weather factor for stg.weff
pStorageWeatherOutEff(weather, stg)  weather factor for out.weff
pStorageWeatherInpEff(weather, stg)  weather factor for inp.weff
pTechWeatherGinp2use(weather, tech, group)  weather factor for wginp2use
pTechWeatherCinp2ginp(weather, tech, comm)  weather factor for wcinp2ginp
pTechWeatherCact2cout(weather, tech, comm)  weather factor for wcact2cout
pTechWeatherUse2cact(weather, tech, comm)  weather factor for wuse2cact
pStorageWeatherAfLo(weather, stg)               weather factor for storage availability lower value (af.lo)
pStorageWeatherAfUp(weather, stg)               weather factor for storage availability upper value (af.up)
pStorageWeatherInpAfUp(weather, stg)             weather factor for storage commodity input upper value (inp.af.up)
pStorageWeatherInpAfLo(weather, stg)             weather factor for storage commodity input lower value (inp.af.lo)
pStorageWeatherOutAfUp(weather, stg)             weather factor for storage commodity output upper value (out.af.up)
pStorageWeatherOutAfLo(weather, stg)             weather factor for storage commodity output lower value (out.af.lo)
;

sets
mvSupCost(sup, region, year)
mvTechInp(tech, comm, region, year, timeslice)
mvSupReserve(sup, comm, region)
mvTechRetiredNewCap(tech, region, year, year)

mvTechRetiredStock(tech, region, year)
mvTechPhaseOut(tech, region, year)
mvStoragePhaseOut(stg, region, year)
mvTradePhaseOut(trade, year)
mTechPho2AInp(tech, comm, region, year, timeslice)
mTechPho2AOut(tech, comm, region, year, timeslice)
mTechRet2AInp(tech, comm, region, year, timeslice)
mTechRet2AOut(tech, comm, region, year, timeslice)
mStoragePho2AInp(stg, comm, region, year, timeslice)
mStoragePho2AOut(stg, comm, region, year, timeslice)
mStorageRet2AInp(stg, comm, region, year, timeslice)
mStorageRet2AOut(stg, comm, region, year, timeslice)
mvStorageRetiredStock(stg, region, year)
mvStorageRetiredNewCap(stg, region, year, year)
mStorageRetCost(stg, region, year)
mStorageInpRetLo(stg, region, year)
mStorageInpRetFx(stg, region, year)
mStorageInpRetUp(stg, region, year)
mStorageStgRetLo(stg, region, year)
mStorageStgRetFx(stg, region, year)
mStorageStgRetUp(stg, region, year)
mvTradeRetiredStock(trade, year)
mvTradeRetiredNewCap(trade, year, year)
mTradeRetCost(trade, region, year)
*meqTechRetUp(tech, region, year)
*meqTechRetLo(tech, region, year)
mvTechAct(tech, region, year, timeslice)
mvTechInp(tech, comm, region, year, timeslice)
mvTechInpCommSameTimeslice(tech, comm, region, year, timeslice)
mvTechOut(tech, comm, region, year, timeslice)
mvTechAInp(tech, comm, region, year, timeslice)
mvTechAOut(tech, comm, region, year, timeslice)
meqTechAInp(tech, comm, region, year, timeslice)
meqTechAOut(tech, comm, region, year, timeslice)
mvDemInp(comm, region, year, timeslice)
mvBalance(comm, region, year, timeslice)
mvInpTot(comm, region, year, timeslice)
mvOutTot(comm, region, year, timeslice)

mTechCapLo(tech, region, year)
mTechCapFx(tech, region, year)
mTechCapUp(tech, region, year)
mTechNewCapLo(tech, region, year)
mTechNewCapFx(tech, region, year)
mTechNewCapUp(tech, region, year)
mTechRetLo(tech, region, year)
mTechRetFx(tech, region, year)
mTechRetUp(tech, region, year)

mvStorageAInp(stg, comm, region, year, timeslice)
mvStorageAOut(stg, comm, region, year, timeslice)
meqStorageAInp(stg, comm, region, year, timeslice)
meqStorageAOut(stg, comm, region, year, timeslice)
mvStorageLevel(stg, comm, region, year, timeslice)
* Flow domains follow their OWN commodity, the level follows what is stored.
mvStorageInp(stg, comm, region, year, timeslice)   Storage input flow domain
mvStorageOut(stg, comm, region, year, timeslice)   Storage output flow domain
meqStorageLevel(stg, comm, region, year, timeslicep, timeslice)
mStorageStg2AOut(stg, comm, region, year, timeslice)
mStorageCinp2AOut(stg, comm, region, year, timeslice)
mStorageCout2AOut(stg, comm, region, year, timeslice)
mStorageOutCap2AOut(stg, comm, region, year, timeslice)
mStorageOutNCap2AOut(stg, comm, region, year, timeslice)
mStorageInpCap2AInp(stg, comm, region, year, timeslice)
mStorageInpCap2AOut(stg, comm, region, year, timeslice)
mStorageInpNCap2AInp(stg, comm, region, year, timeslice)
mStorageInpNCap2AOut(stg, comm, region, year, timeslice)
mStorageStgCap2AInp(stg, comm, region, year, timeslice)
mStorageStgCap2AOut(stg, comm, region, year, timeslice)
mStorageStgNCap2AInp(stg, comm, region, year, timeslice)
mStorageStgNCap2AOut(stg, comm, region, year, timeslice)
mStorageStg2AInp(stg, comm, region, year, timeslice)
mStorageCinp2AInp(stg, comm, region, year, timeslice)
mStorageCout2AInp(stg, comm, region, year, timeslice)
mStorageOutCap2AInp(stg, comm, region, year, timeslice)
mStorageOutNCap2AInp(stg, comm, region, year, timeslice)

mStorageInpCap(stg, region, year)
mStorageNoInpCap(stg, region, year)
mStorageInpNew(stg, region, year)
mStorageInpCapLo(stg, region, year)
mStorageInpCapFx(stg, region, year)
mStorageInpCapUp(stg, region, year)
mStorageInpNewCapLo(stg, region, year)
mStorageInpNewCapFx(stg, region, year)
mStorageInpNewCapUp(stg, region, year)
mStorageInpFixom(stg, region, year)
mStorageInpEac(stg, region, year)
mStorageInp2outLo(stg, region, year)
mStorageInp2outFx(stg, region, year)
mStorageInp2outUp(stg, region, year)
mStorageInpStgCap(stg, region, year)
mStorageOutCap(stg, region, year)
mStorageOutNew(stg, region, year)
mStorageInpOutCap(stg, region, year)
mStorageInp2stgLo(stg, region, year)
mStorageInp2stgFx(stg, region, year)
mStorageInp2stgUp(stg, region, year)
mStorageStgCap(stg, region, year)
mStorageStgNew(stg, region, year)
mStorageStgCapLo(stg, region, year)
mStorageStgCapFx(stg, region, year)
mStorageStgCapUp(stg, region, year)
mStorageStgNewCapLo(stg, region, year)
mStorageStgNewCapFx(stg, region, year)
mStorageStgNewCapUp(stg, region, year)
mStorageStgFixom(stg, region, year)
mStorageStgEac(stg, region, year)
mStorageDurationLo(stg, region, year)
mStorageDurationFx(stg, region, year)
mStorageDurationUp(stg, region, year)
mStorageOutCapLo(stg, region, year)
mStorageOutCapFx(stg, region, year)
mStorageOutCapUp(stg, region, year)
mStorageOutNewCapLo(stg, region, year)
mStorageOutNewCapFx(stg, region, year)
mStorageOutNewCapUp(stg, region, year)
mStorageOutRetLo(stg, region, year)
mStorageOutRetFx(stg, region, year)
mStorageOutRetUp(stg, region, year)

mvTradeIr(trade, comm, region, region, year, timeslice)
mTradeIrCsrc2Ainp(trade, comm, region, region, year, timeslice)
mTradeIrCdst2Ainp(trade, comm, region, region, year, timeslice)
mTradeIrCsrc2Aout(trade, comm, region, region, year, timeslice)
mTradeIrCdst2Aout(trade, comm, region, region, year, timeslice)
* retired: trade costs are vTradeEac + vTradeFixom + eqImport/ExportIrCost
*mvTradeCost(region, year)
*mvTradeRowCost(region, year)
mExportRowCost(expp, region, year)
mImportRowCost(imp, region, year)
*mvTradeIrCost(region, year)
mImportIrCost(trade, region, year)
mExportIrCost(trade, region, year)
mvTotalCost(region, year)
mvTotalUserCosts(region, year)

mTradeCapLo(trade, year)
mTradeCapFx(trade, year)
mTradeCapUp(trade, year)
mTradeNewCapLo(trade, year)
mTradeNewCapFx(trade, year)
mTradeNewCapUp(trade, year)
mTradeRetLo(trade, year)
mTradeRetFx(trade, year)
mTradeRetUp(trade, year)
;

* Endogenous variables
positive variables
*@ mTechNew(tech, region, year)
vTechNewCap(tech, region, year)                      New capacity
*@ mvTechRetiredStock(tech, region, year)
vTechStockCap(tech, region, year)                       Surviving exogenous (legacy) capacity
vTechStockPhaseOut(tech, region, year)                  Exogenous capacity leaving on the schedule
*@ mvTechRetiredStock(tech, region, year)
vTechRetiredStock(tech, region, year)            Early retired stock
*@ mvTechRetiredNewCap(tech, region, year, year)
vTechRetiredNewCap(tech, region, year, year)         Early retired new capacity
vTechPhaseOut(tech, region, year)                    Capacity reaching end of life
vStoragePhaseOut(stg, region, year)                  Storage capacity reaching end of life
vStorageStockPhaseOut(stg, region, year)             Exogenous storage capacity leaving on the schedule
* Activity and intput-output
*@ mTechSpan(tech, region, year)
vTechCap(tech, region, year)                         Total capacity of the technology
*@ mvTechAct(tech, region, year, timeslice)
vTechAct(tech, region, year, timeslice, wyear)                  Activity level of technology
*@ mvTechInp(tech, comm, region, year, timeslice)
vTechInp(tech, comm, region, year, timeslice, wyear)            Input level
*@ mvTechOut(tech, comm, region, year, timeslice)
vTechOut(tech, comm, region, year, timeslice, wyear)            Commodity output from technology - tech timeframe
* Auxiliary input & output
*@ mvTechAInp(tech, comm, region, year, timeslice)
vTechAInp(tech, comm, region, year, timeslice, wyear)           Auxiliary commodity input
*@ mvTechAOut(tech, comm, region, year, timeslice)
vTechAOut(tech, comm, region, year, timeslice, wyear)           Auxiliary commodity output
* Storage and trade retirement / legacy-fleet variables. These are
* NON-NEGATIVE, as GLPK declares them: a free retirement variable can go
* negative, which un-retires capacity and creates it from nothing.
vStorageOutStockCap(stg, region, year)    Surviving exogenous (legacy) capacity
vStorageOutRetiredStock(stg, region, year)        Early retired storage Out stock
vStorageOutRetiredNewCap(stg, region, year, year) Early retired new storage Out capacity
vStorageInpStockCap(stg, region, year)    Surviving exogenous (legacy) capacity
vStorageInpRetiredStock(stg, region, year)        Early retired storage Inp stock
vStorageInpRetiredNewCap(stg, region, year, year) Early retired new storage Inp capacity
vStorageStgStockCap(stg, region, year)    Surviving exogenous (legacy) capacity
vStorageStgRetiredStock(stg, region, year)        Early retired storage Stg stock
vStorageStgRetiredNewCap(stg, region, year, year) Early retired new storage Stg capacity
vTradeStockCap(trade, year)    Surviving exogenous (legacy) capacity
vTradePhaseOut(trade, year)    Trade capacity reaching end of life
vTradeStockPhaseOut(trade, year)    Exogenous trade capacity leaving on the schedule
vTradeRetiredStock(trade, year)                     Early retired trade stock
vTradeRetiredNewCap(trade, year, year)              Early retired new trade capacity
;
variables
*@ mTechInv(tech, region, year)
vTechInv(tech, region, year)                         Overnight investment costs
*@ mTechEac(tech, region, year)
vTechEac(tech, region, year)                         Annualized investment costs
*@ mTechRetCost(tech, region, year)
vTechRetCost(tech, region, year)                     Early retirement costs
vStorageRetCost(stg, region, year)                  Storage early retirement costs
vTradeRetCost(trade, region, year)                  Trade early retirement costs
* mTechOMCost(tech, region, year)
* vTechOMCost(tech, region, year)                      Sum of all operational costs is equal vTechFixom + vTechVarom (AVarom + CVarom + ActVarom)
*@ mTechFixom(tech, region, year)
vTechFixom(tech, region, year)                       Fixed O&M costs
*@ mTechVarom(tech, region, year)
vTechVarom(tech, region, year)                 Variable O&M costs (AVarom + CVarom + ActVarom)
;
positive variables
* Supply
*@ mSupAva(sup, comm, region, year, timeslice)
vSupOut(sup, comm, region, year, timeslice, wyear)              Output of supply
*@ mvSupReserve(sup, comm, region)
vSupReserve(sup, comm, region)                       Cumulative supply (weighted)
;
variables
*@ mvSupCost(sup, region, year)
vSupCost(sup, region, year)                          Supply costs (weighted)
;
positive variables
* Demand
*@ mvDemInp(comm, region, year, timeslice)
vDemInp(comm, region, year, timeslice, wyear)                   Input to demand
;
variables
* Emission
*@ mEmsFuelTot(comm, region, year, timeslice)
vEmsFuelTot(comm, region, year, timeslice, wyear)               Total emissions from fuels combustion (technologies)
;
variables
* Ballance
*@ mvBalance(comm, region, year, timeslice)
vBalance(comm, region, year, timeslice, wyear)                  Net commodity balance (all sources)
*@ mvOutTot(comm, region, year, timeslice)
vOutTot(comm, region, year, timeslice, wyear)                   Total commodity output (all processes) (weighted)
;
positive variables
*@ mvInpTot(comm, region, year, timeslice)
vInpTot(comm, region, year, timeslice, wyear)                   Total commodity input (all processes) (weighted)
* [agg-rewrite] vInp2Lo/vOut2Lo retired (up-aggregation in eqInpTot/eqOutTot)
*@ mvInp2Lo(comm, region, year, timeslice, timeslice)
* vInp2Lo(comm, region, year, timeslice, timeslice)            Desagregation of timeslices for input parent to (grand)child
*@ mvOut2Lo(comm, region, year, timeslice, timeslice)
* vOut2Lo(comm, region, year, timeslice, timeslice)            Desagregation of timeslices for output parent to (grand)child
*@ mSupOutTot(comm, region, year, timeslice)
vSupOutTot(comm, region, year, timeslice, wyear)                Total commodity supply (weighted)
*@ mTechInpTot(comm, region, year, timeslice)
vTechInpTot(comm, region, year, timeslice, wyear)               Total commodity (main & aux) input to technologies (weighted)
*@ mTechOutTot(comm, region, year, timeslice)
vTechOutTot(comm, region, year, timeslice, wyear)               Total commodity (main & aux) output from technologies (weighted)
*@ mStorageInpTot(comm, region, year, timeslice)
vStorageInpTot(comm, region, year, timeslice, wyear)            Total commodity (main & aux) input to storage (weighted)
*@ mStorageOutTot(comm, region, year, timeslice)
vStorageOutTot(comm, region, year, timeslice, wyear)            Total commodity (main & aux) output from storage (weighted)
*@ mvStorageAInp(stg, comm, region, year, timeslice)
vStorageAInp(stg, comm, region, year, timeslice, wyear)         Aux-commodity input to storage
*@ mvStorageAOut(stg, comm, region, year, timeslice)
vStorageAOut(stg, comm, region, year, timeslice, wyear)         Aux-commodity input from storage
;
variable
* Costs variable
*@ mvTotalCost(region, year)
vTotalCost(region, year)                             Regional annual total costs (weighted)
vObjective                                           Objective costs
;
positive variables
* Dummy import
*@ mDummyImport(comm, region, year, timeslice)
vDummyImport(comm, region, year, timeslice, wyear)               Dummy import (for debugging)
*@ mDummyExport(comm, region, year, timeslice)
vDummyExport(comm, region, year, timeslice, wyear)               Dummy export (for debugging)
;
variable
* Taxes
*@ mTaxCost(levy, region, year)
vTaxCost(levy, region, year)                         Total tax levies (tax costs)
* Subsidies
*@ mSubCost(levy, region, year)
vSubsCost(levy, region, year)                        Total subsidies (substracted from costs)
*@ mAggOut(comm, region, year, timeslice)
vAggOutTot(comm, region, year, timeslice, wyear)                Aggregated commodity output (weighted)
*@ mDummyImportCost(comm, region, year)
vDummyImportCost(comm, region, year)   Dummy import costs (weighted)
*@ mDummyExportCost(comm, region, year)
vDummyExportCost(comm, region, year)   Dummy export costs (weighted)
;
* Reserves
positive variable
*@ mvStorageLevel(stg, comm, region, year, timeslice)
vStorageInp(stg, comm, region, year, timeslice, wyear)          Storage input
*@ mvStorageLevel(stg, comm, region, year, timeslice)
vStorageOut(stg, comm, region, year, timeslice, wyear)          Storage output
*@ mvStorageLevel(stg, comm, region, year, timeslice)
vStorageLevel(stg, comm, region, year, timeslice, wyear)        Storage level
*@ meqStorageTarget(stg, tier, comm, region, year, timeslice)
vStorageShort(stg, tier, comm, region, year, timeslice, wyear)        Storage level shortfall below the target
*@ mStorageNew(stg, region, year)
vStorageInv(stg, region, year)                       Storage investments
*@ mStorageEac(stg, region, year)
vStorageEac(stg, region, year)                       Storage EAC investments
vStorageStgCap(stg, region, year)                       Storage energy (storing) capacity -- the anchor
*@ mStorageOutCap(stg, region, year)
vStorageOutCap(stg, region, year)                       Storage discharging (output) capacity
vStorageInpCap(stg, region, year)                       Storage charging (input) capacity
vStorageInpNewCap(stg, region, year)                    Storage new charging (input) capacity
vStorageStgNewCap(stg, region, year)                    Storage new energy (storing) capacity
*@ mStorageOutNew(stg, region, year)
vStorageOutNewCap(stg, region, year)                    Storage new discharging (output) capacity
;
variable
* mStorageOMCost(stg, region, year)
*vStorageOMCost(stg, region, year)                    Storage O&M costs (weighted)
*@ mStorageFixom(stg, region, year)
vStorageFixom(stg, region, year)                     Storage fixed O&M costs
*@ mStorageVarom(stg, region, year)
vStorageVarom(stg, region, year)                     Storage variable O&M costs
*@ mStorageShortCost(stg, region, year)
vStorageShortCost(stg, region, year)                 Storage level shortfall costs (weighted)
;

* Trade and Row variables
positive variables
*@ mImport(comm, region, year, timeslice)
vImportTot(comm, region, year, timeslice, wyear)                Total regional import (Ir + ROW) (weighted)
*@ mExport(comm, region, year, timeslice)
vExportTot(comm, region, year, timeslice, wyear)                Total regional export (Ir + ROW) (weighted)
*@ mvTradeIr(trade, comm, region, region, year, timeslice)
vTradeIr(trade, comm, region, region, year, timeslice, wyear)   Total physical trade flows between regions
*@ mvTradeIrAInp(trade, comm, region, year, timeslice)
vTradeIrAInp(trade, comm, region, year, timeslice, wyear)       Trade auxilari input
*@ mvTradeIrAInpTot(comm, region, year, timeslice)
vTradeIrAInpTot(comm, region, year, timeslice, wyear)           Trade total auxilari input (weighted)
*@ mvTradeIrAOut(trade, comm, region, year, timeslice)
vTradeIrAOut(trade, comm, region, year, timeslice, wyear)       Trade auxilari output
*@ mvTradeIrAOutTot(comm, region, year, timeslice)
vTradeIrAOutTot(comm, region, year, timeslice, wyear)           Trade auxilari output total (weighted)
*@ mExpComm(expp, comm)
vExportRowCum(expp, comm)                            Cumulative export to the ROW
*@ mExportRow(expp, comm, region, year, timeslice)
vExportRow(expp, comm, region, year, timeslice, wyear)          Export to the ROW
*@ mImpComm(imp, comm)
vImportRowCum(imp, comm)                             Cumulative import from the ROW
*@ mImportRow(imp, comm, region, year, timeslice)
vImportRow(imp, comm, region, year, timeslice, wyear)           Import from the ROW
;
variable
* mvTradeCost(region, year)
*vTradeCost(region, year)                             Total trade costs (weighted)
*@ mTradeEac(trade, region, year)
vTradeEac(trade, region, year)                       Annualized investments in Interregional trade capacity
*@ mTradeFixom(trade, region, year)
vTradeFixom(trade, region, year)                     Interregional trade fixed O&M costs
*mvTradeIrCost(region, year)
*vTradeIrCost(region, year)                           Interregional trade variable costs and markups
*@ mImportIrCost(trade, region, year)
vImportIrCost(trade, region, year)                     Import costs from other regions
*@ mExportIrCost(trade, region, year)
vExportIrCost(trade, region, year)                    Credits (revenue) for export to other regions
*@ mImportRowCost(imp, region, year)
vImportRowCost(imp, region, year)                    Import costs from the ROW
*@ mExportRowCost(expp, region, year)
vExportRowCost(expp, region, year)                   Credits for export to the ROW
;
positive variables
*@ mTradeSpan(trade, year)
vTradeCap(trade, year)                               Trade capacity
*@ mTradeEac(trade, region, year)
vTradeInv(trade, region, year)                       Investment in trade capacity (overnight)
*@ mTradeNew(trade, year)
vTradeNewCap(trade, year)                            New trade capacity
;
variable
* a user cost term may be NEGATIVE (a subsidy), and eqTotalUserCosts is an equality -- bounding this at 0 made such a model infeasible
*@ mvTotalUserCosts(region, year)
vTotalUserCosts(region, year)                        Total additional costs (set by user)
;

********************************************************************************
* Mapping to drop unised variables and parameters, speed-up the model generation
* (especially in GLPK)
********************************************************************************
sets
mTechInv(tech, region, year)
mTechInpTot(comm, region, year, timeslice)               Total technology input  mapp
mTechInpCommSameTimeslice(tech, comm)
mTechInpCommAgg(tech, comm)
mTechInpCommAggTimeslice(tech, comm, timeslice, timeslicep)
mTechAInpCommSameTimeslice(tech, comm)
mTechAInpCommAgg(tech, comm)
mTechAInpCommAggTimeslice(tech, comm, timeslice, timeslicep)
mTechOutTot(comm, region, year, timeslice)               Total technology output mapp
mTechOutCommSameTimeslice(tech, comm)
mTechOutCommAgg(tech, comm)
mTechOutCommAggTimeslice(tech, comm, timeslice, timeslicep)
mTechProcAggRegion(tech, comm, region, regionp)  Coarse technology: its region and the finer commodity regions beneath it
mStorageProcAggRegion(stg, comm, region, regionp)  Coarse storage: its region and the finer commodity regions beneath it
mTechProcAggTimeslice(tech, comm, timeslice, timeslicep)  Coarse technology: its timeslice and the finer commodity timeslices beneath it
mTechAOutCommSameTimeslice(tech, comm)
mTechAOutCommAgg(tech, comm)
mTechAOutCommAggTimeslice(tech, comm, timeslice, timeslicep)
mTechEac(tech, region, year)
*mTechOMCost(tech, region, year)  depreciate
mTechFixom(tech, region, year)   added
mTechVarom(tech, region, year)   added
mSupOutTot(comm, region, year, timeslice)
mEmsFuelTot(comm, region, year, timeslice)
mTechEmsFuel(tech, comm, comm, region, year, timeslice)
mDummyImport(comm, region, year, timeslice)
mDummyExport(comm, region, year, timeslice)
mDummyImportCost(comm, region, year)
mDummyExportCost(comm, region, year)
mTradeIr(trade, region, region, year, timeslice)
mvTradeIrAInp(trade, comm, region, year, timeslice)
mvTradeIrAInpTot(comm, region, year, timeslice)
mvTradeIrAOut(trade, comm, region, year, timeslice)
mvTradeIrAOutTot(comm, region, year, timeslice)
mImportRow(imp, comm, region, year, timeslice)
mImportRowUp(imp, comm, region, year, timeslice)
mImportRowCumUp(imp, comm)
mExportRow(expp, comm, region, year, timeslice)
mExportRowUp(expp, comm, region, year, timeslice)
mExportRowCumUp(expp, comm)
mExport(comm, region, year, timeslice)
mImport(comm, region, year, timeslice)
mStorageInpTot(comm, region, year, timeslice)
mStorageInpCommSameTimeslice(stg, comm)
mStorageInpCommAgg(stg, comm)
mStorageInpCommAggTimeslice(stg, comm, timeslice, timeslicep)
mStorageAInpCommSameTimeslice(stg, comm)
mStorageAInpCommAgg(stg, comm)
mStorageAInpCommAggTimeslice(stg, comm, timeslice, timeslicep)
mStorageOutTot(comm, region, year, timeslice)
mStorageOutCommSameTimeslice(stg, comm)
mStorageOutCommAgg(stg, comm)
mStorageOutCommAggTimeslice(stg, comm, timeslice, timeslicep)
mStorageAOutCommSameTimeslice(stg, comm)
mStorageAOutCommAgg(stg, comm)
mStorageAOutCommAggTimeslice(stg, comm, timeslice, timeslicep)
mTaxCost(levy, region, year)
mSubCost(levy, region, year)
mAggOut(comm, region, year, timeslice)
mTechAfUp(tech, region, year, timeslice)
mTechFullYear(tech)
mTechRampUp(tech, region, year, timeslice, timeslicep)
mTechRampDown(tech, region, year, timeslice, timeslicep)
*mTechCommTimesliceTimesliceP(tech, comm, timeslice, timeslicep)
mTechCommOutTimesliceTimesliceP(tech, comm, timeslice, timeslicep)
mTechCommAOutTimesliceTimesliceP(tech, comm, timeslice, timeslicep)
mTechOlifeInf(tech, region)
mTechVariant(tech, tech)                     The second technology is a capacity variant of the first (its base)
mTradeVariant(trade, trade)                  The second trade is a capacity variant of the first (its base)
mStorageVariant(stg, stg)                    The second storage is a capacity variant of the first (its base)
mTechCohort(tech, region, year, year)        Capacity built in the first year stands in the second
mTechEacCohort(tech, region, year, year)     Capacity built in the first year pays its annuity in the second
mStorageOlifeInf(stg, region)
mTechAfcUp(tech, comm, region, year, timeslice)
mSupAvaUp(sup, comm, region, year, timeslice)
mSupAva(sup, comm, region, year, timeslice)
mSupReserveUp(sup, comm, region)
;

sets
meqTechRetiredNewCap(tech, region, year)
meqStorageRetiredNewCap(stg, region, year)
meqTradeRetiredNewCap(trade, year)
meqTechSng2Sng(tech, region, comm, comm, year, timeslice)
meqTechGrp2Sng(tech, region, group, comm, year, timeslice)
meqTechSng2Grp(tech, region, comm, group, year, timeslice)
meqTechGrp2Grp(tech, region, group, group, year, timeslice)
meqTechShareInpLo(tech, region, group, comm, year, timeslice)
meqTechShareInpFx(tech, region, group, comm, year, timeslice)
meqTechShareInpUp(tech, region, group, comm, year, timeslice)
meqTechShareOutLo(tech, region, group, comm, year, timeslice)
meqTechShareOutFx(tech, region, group, comm, year, timeslice)
meqTechShareOutUp(tech, region, group, comm, year, timeslice)
meqTechAfLo(tech, region, year, timeslice)
meqTechAfUp(tech, region, year, timeslice)
meqTechAfFx(tech, region, year, timeslice)
meqTechAfsLo(tech, region, year, timeslice)
meqTechAfsFx(tech, region, year, timeslice)
meqTechAfsUp(tech, region, year, timeslice)
meqTechActSng(tech, comm, region, year, timeslice)
meqTechActGrp(tech, group, region, year, timeslice)
meqTechAfcOutLo(tech, region, comm, year, timeslice)
meqTechAfcOutFx(tech, region, comm, year, timeslice)
meqTechAfcOutUp(tech, region, comm, year, timeslice)
meqTechAfcInpLo(tech, region, comm, year, timeslice)
meqTechAfcInpFx(tech, region, comm, year, timeslice)
meqTechAfcInpUp(tech, region, comm, year, timeslice)
meqSupAvaLo(sup, comm, region, year, timeslice)
meqSupAvaFx(sup, comm, region, year, timeslice)
meqSupReserveLo(sup, comm, region)
meqSupReserveFx(sup, comm, region)
meqStorageAfLo(stg, comm, region, year, timeslice)
meqStorageAfFx(stg, comm, region, year, timeslice)
meqStorageAfUp(stg, comm, region, year, timeslice)
meqStorageTarget(stg, tier, comm, region, year, timeslice)
meqStorageInpUp(stg, comm, region, year, timeslice)
meqStorageInpLo(stg, comm, region, year, timeslice)
meqStorageInpFx(stg, comm, region, year, timeslice)
meqStorageOutUp(stg, comm, region, year, timeslice)
meqStorageOutLo(stg, comm, region, year, timeslice)
meqStorageOutFx(stg, comm, region, year, timeslice)
meqTradeFlowUp(trade, comm, region, region, year, timeslice)
meqTradeFlowLo(trade, comm, region, region, year, timeslice)
meqTradeFlowFx(trade, comm, region, region, year, timeslice)
meqTradeIrAfUp(trade, comm, region, region, year, timeslice)
meqTradeIrAfLo(trade, comm, region, region, year, timeslice)
meqTradeIrAfFx(trade, comm, region, region, year, timeslice)
meqTradeIrAfsUp(trade, region, region, year, timeslice)
meqTradeIrAfsLo(trade, region, region, year, timeslice)
meqTradeIrAfsFx(trade, region, region, year, timeslice)
mTradeWeatherAfLo(weather, trade, region, region)
mTradeWeatherAfUp(weather, trade, region, region)
mTradeWeatherAfsLo(weather, trade, region, region)
mTradeWeatherAfsUp(weather, trade, region, region)
meqExportRowLo(expp, comm, region, year, timeslice)
meqExportRowFx(expp, comm, region, year, timeslice)
meqImportRowUp(imp, comm, region, year, timeslice)
meqImportRowLo(imp, comm, region, year, timeslice)
meqImportRowFx(imp, comm, region, year, timeslice)
meqTradeCapFlow(trade, comm, year, timeslice)
meqBalLo(comm, region, year, timeslice)
meqBalUp(comm, region, year, timeslice)
meqBalFx(comm, region, year, timeslice)
mTechAct2AInp(tech, comm, region, year, timeslice)
mTechCap2AInp(tech, comm, region, year, timeslice)
mTechNCap2AInp(tech, comm, region, year, timeslice)
mTechCinp2AInp(tech, comm, comm, region, year, timeslice)
mTechCout2AInp(tech, comm, comm, region, year, timeslice)
mTechAct2AOut(tech, comm, region, year, timeslice)
mTechCap2AOut(tech, comm, region, year, timeslice)
mTechNCap2AOut(tech, comm, region, year, timeslice)
mTechCinp2AOut(tech, comm, comm, region, year, timeslice)
mTechCout2AOut(tech, comm, comm, region, year, timeslice)
;

$include inc2.gms

********************************************************************************
* Equations
********************************************************************************
********************************************************************************
** Technology
********************************************************************************

********************************************************************************
*** Activity Input & Output
********************************************************************************
Equations
* Input & Output of ungrouped (single) commodities
eqTechSng2Sng(tech, region, comm, commp, year, timeslice, wyear)      Technology input to output
eqTechGrp2Sng(tech, region, group, commp, year, timeslice, wyear)     Technology group input to output
eqTechSng2Grp(tech, region, comm, groupp, year, timeslice, wyear)     Technology input to group output
eqTechGrp2Grp(tech, region, group, groupp, year, timeslice, wyear)    Technology group input to group output
;

eqTechSng2Sng(tech, region, comm, commp, year, timeslice, wyear)$(meqTechSng2Sng(tech, region, comm, commp, year, timeslice) and mWyearYear(wyear, year))..
  vTechOut(tech, commp, region, year, timeslice, wyear)
   =e=
   (pTechUse2cact(tech, commp, region, year, timeslice)
               * prod(weather$mTechWeatherUse2cact(weather, tech, commp), pTechWeatherUse2cact(weather, tech, commp)
                  * sum(region2$mWeatherRegionAt(weather, region, region2),
                        sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, region2, year, timeslicepp)))))
   * (pTechCact2cout(tech, commp, region, year, timeslice)
               * prod(weather$mTechWeatherCact2cout(weather, tech, commp), pTechWeatherCact2cout(weather, tech, commp)
                  * sum(region2$mWeatherRegionAt(weather, region, region2),
                        sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, region2, year, timeslicepp)))))
   * (
     pTechCinp2use(tech, comm, region, year, timeslice)
             * prod(weather$mTechWeatherCinp2use(weather, tech, comm), pTechWeatherCinp2use(weather, tech, comm)
                  * sum(region2$mWeatherRegionAt(weather, region, region2),
                        sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, region2, year, timeslicepp))))
     * vTechInp(tech, comm, region, year, timeslice, wyear)$mvTechInp(tech, comm, region, year, timeslice)
* a technology COARSER than this input draws it at the regions beneath its own
     + sum(regionp$mTechProcAggRegion(tech, comm, region, regionp),
           pTechCinp2use(tech, comm, region, year, timeslice)
             * prod(weather$mTechWeatherCinp2use(weather, tech, comm), pTechWeatherCinp2use(weather, tech, comm)
                  * sum(region2$mWeatherRegionAt(weather, region, region2),
                        sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, region2, year, timeslicepp))))
           * vTechInp(tech, comm, regionp, year, timeslice, wyear))
* ... and the TIME twin: pTimesliceAgg renormalises the intensive rate
     + sum(timeslicep$mTechProcAggTimeslice(tech, comm, timeslice, timeslicep),
           pTimesliceAgg(year, timeslice, timeslicep)
           * pTechCinp2use(tech, comm, region, year, timeslice)
             * prod(weather$mTechWeatherCinp2use(weather, tech, comm), pTechWeatherCinp2use(weather, tech, comm)
                  * sum(region2$mWeatherRegionAt(weather, region, region2),
                        sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, region2, year, timeslicepp))))
           * vTechInp(tech, comm, region, year, timeslicep, wyear))
   )
;

eqTechGrp2Sng(tech, region, group, commp, year, timeslice, wyear)$(meqTechGrp2Sng(tech, region, group, commp, year, timeslice) and mWyearYear(wyear, year))..
   (pTechGinp2use(tech, group, region, year, timeslice)
               * prod(weather$mTechWeatherGinp2use(weather, tech, group), pTechWeatherGinp2use(weather, tech, group)
                  * sum(region2$mWeatherRegionAt(weather, region, region2),
                        sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, region2, year, timeslicepp))))) *
   sum(comm$mTechGroupComm(tech, group, comm),
           (vTechInp(tech, comm, region, year, timeslice, wyear) *
           (pTechCinp2ginp(tech, comm, region, year, timeslice)
               * prod(weather$mTechWeatherCinp2ginp(weather, tech, comm), pTechWeatherCinp2ginp(weather, tech, comm)
                  * sum(region2$mWeatherRegionAt(weather, region, region2),
                        sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, region2, year, timeslicepp))))))$mvTechInp(tech, comm, region, year, timeslice)
* a process COARSER than this input draws it at the finer cells beneath its own
         + sum(regionp$mTechProcAggRegion(tech, comm, region, regionp),
               vTechInp(tech, comm, regionp, year, timeslice, wyear)
               * (pTechCinp2ginp(tech, comm, region, year, timeslice)
               * prod(weather$mTechWeatherCinp2ginp(weather, tech, comm), pTechWeatherCinp2ginp(weather, tech, comm)
                  * sum(region2$mWeatherRegionAt(weather, region, region2),
                        sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, region2, year, timeslicepp))))))
         + sum(timeslicep$mTechProcAggTimeslice(tech, comm, timeslice, timeslicep),
               pTimesliceAgg(year, timeslice, timeslicep)
               * vTechInp(tech, comm, region, year, timeslicep, wyear)
               * (pTechCinp2ginp(tech, comm, region, year, timeslice)
               * prod(weather$mTechWeatherCinp2ginp(weather, tech, comm), pTechWeatherCinp2ginp(weather, tech, comm)
                  * sum(region2$mWeatherRegionAt(weather, region, region2),
                        sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, region2, year, timeslicepp))))))
   )
   =e=
   vTechOut(tech, commp, region, year, timeslice, wyear) /
           (pTechUse2cact(tech, commp, region, year, timeslice)
               * prod(weather$mTechWeatherUse2cact(weather, tech, commp), pTechWeatherUse2cact(weather, tech, commp)
                  * sum(region2$mWeatherRegionAt(weather, region, region2),
                        sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, region2, year, timeslicepp))))) /
           (pTechCact2cout(tech, commp, region, year, timeslice)
               * prod(weather$mTechWeatherCact2cout(weather, tech, commp), pTechWeatherCact2cout(weather, tech, commp)
                  * sum(region2$mWeatherRegionAt(weather, region, region2),
                        sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, region2, year, timeslicepp)))));


eqTechSng2Grp(tech, region, comm, groupp, year, timeslice, wyear)$(meqTechSng2Grp(tech, region, comm, groupp, year, timeslice) and mWyearYear(wyear, year))..
   (vTechInp(tech, comm, region, year, timeslice, wyear)
    * pTechCinp2use(tech, comm, region, year, timeslice)
             * prod(weather$mTechWeatherCinp2use(weather, tech, comm), pTechWeatherCinp2use(weather, tech, comm)
                  * sum(region2$mWeatherRegionAt(weather, region, region2),
                        sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, region2, year, timeslicepp))))
   )$mvTechInp(tech, comm, region, year, timeslice)
   + sum(regionp$mTechProcAggRegion(tech, comm, region, regionp),
         vTechInp(tech, comm, regionp, year, timeslice, wyear)
         * pTechCinp2use(tech, comm, region, year, timeslice)
             * prod(weather$mTechWeatherCinp2use(weather, tech, comm), pTechWeatherCinp2use(weather, tech, comm)
                  * sum(region2$mWeatherRegionAt(weather, region, region2),
                        sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, region2, year, timeslicepp)))))
   + sum(timeslicep$mTechProcAggTimeslice(tech, comm, timeslice, timeslicep),
         pTimesliceAgg(year, timeslice, timeslicep)
         * vTechInp(tech, comm, region, year, timeslicep, wyear)
         * pTechCinp2use(tech, comm, region, year, timeslice)
             * prod(weather$mTechWeatherCinp2use(weather, tech, comm), pTechWeatherCinp2use(weather, tech, comm)
                  * sum(region2$mWeatherRegionAt(weather, region, region2),
                        sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, region2, year, timeslicepp)))))
   =e=
    sum(commp$mTechGroupComm(tech, groupp, commp),
           (vTechOut(tech, commp, region, year, timeslice, wyear) /
           (pTechUse2cact(tech, commp, region, year, timeslice)
               * prod(weather$mTechWeatherUse2cact(weather, tech, commp), pTechWeatherUse2cact(weather, tech, commp)
                  * sum(region2$mWeatherRegionAt(weather, region, region2),
                        sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, region2, year, timeslicepp))))) /
           (pTechCact2cout(tech, commp, region, year, timeslice)
               * prod(weather$mTechWeatherCact2cout(weather, tech, commp), pTechWeatherCact2cout(weather, tech, commp)
                  * sum(region2$mWeatherRegionAt(weather, region, region2),
                        sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, region2, year, timeslicepp))))))$mvTechOut(tech, commp, region, year, timeslice)
   );

eqTechGrp2Grp(tech, region, group, groupp, year, timeslice, wyear)$(meqTechGrp2Grp(tech, region, group, groupp, year, timeslice) and mWyearYear(wyear, year))..
   (pTechGinp2use(tech, group, region, year, timeslice)
               * prod(weather$mTechWeatherGinp2use(weather, tech, group), pTechWeatherGinp2use(weather, tech, group)
                  * sum(region2$mWeatherRegionAt(weather, region, region2),
                        sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, region2, year, timeslicepp))))) *
   sum(comm$mTechGroupComm(tech, group, comm),
           (vTechInp(tech, comm, region, year, timeslice, wyear) *
           (pTechCinp2ginp(tech, comm, region, year, timeslice)
               * prod(weather$mTechWeatherCinp2ginp(weather, tech, comm), pTechWeatherCinp2ginp(weather, tech, comm)
                  * sum(region2$mWeatherRegionAt(weather, region, region2),
                        sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, region2, year, timeslicepp))))))$mvTechInp(tech, comm, region, year, timeslice)
* a process COARSER than this input draws it at the finer cells beneath its own
         + sum(regionp$mTechProcAggRegion(tech, comm, region, regionp),
               vTechInp(tech, comm, regionp, year, timeslice, wyear)
               * (pTechCinp2ginp(tech, comm, region, year, timeslice)
               * prod(weather$mTechWeatherCinp2ginp(weather, tech, comm), pTechWeatherCinp2ginp(weather, tech, comm)
                  * sum(region2$mWeatherRegionAt(weather, region, region2),
                        sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, region2, year, timeslicepp))))))
         + sum(timeslicep$mTechProcAggTimeslice(tech, comm, timeslice, timeslicep),
               pTimesliceAgg(year, timeslice, timeslicep)
               * vTechInp(tech, comm, region, year, timeslicep, wyear)
               * (pTechCinp2ginp(tech, comm, region, year, timeslice)
               * prod(weather$mTechWeatherCinp2ginp(weather, tech, comm), pTechWeatherCinp2ginp(weather, tech, comm)
                  * sum(region2$mWeatherRegionAt(weather, region, region2),
                        sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, region2, year, timeslicepp))))))
   )
   =e=
   sum(commp$mTechGroupComm(tech, groupp, commp),
           (vTechOut(tech, commp, region, year, timeslice, wyear) /
           (pTechUse2cact(tech, commp, region, year, timeslice)
               * prod(weather$mTechWeatherUse2cact(weather, tech, commp), pTechWeatherUse2cact(weather, tech, commp)
                  * sum(region2$mWeatherRegionAt(weather, region, region2),
                        sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, region2, year, timeslicepp))))) /
           (pTechCact2cout(tech, commp, region, year, timeslice)
               * prod(weather$mTechWeatherCact2cout(weather, tech, commp), pTechWeatherCact2cout(weather, tech, commp)
                  * sum(region2$mWeatherRegionAt(weather, region, region2),
                        sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, region2, year, timeslicepp))))))$mvTechOut(tech, commp, region, year, timeslice)
   );

********************************************************************************
*** Shares for grouped commodities
********************************************************************************
Equations
* Input Share LO
eqTechShareInpLo(tech, region, group, comm, year, timeslice, wyear)    Technology lower bound on input share
eqTechShareInpFx(tech, region, group, comm, year, timeslice, wyear)    Technology fixed on input share
* Input Share UP
eqTechShareInpUp(tech, region, group, comm, year, timeslice, wyear)    Technology upper bound on input share
* Output Share LO
eqTechShareOutLo(tech, region, group, comm, year, timeslice, wyear)    Technology lower bound on output share
eqTechShareOutFx(tech, region, group, comm, year, timeslice, wyear)    Technology fixed on output share
* Output Share UP
eqTechShareOutUp(tech, region, group, comm, year, timeslice, wyear)    Technology upper bound on output share
;

* Lower bound on Input Share
eqTechShareInpLo(tech, region, group, comm, year, timeslice, wyear)$(meqTechShareInpLo(tech, region, group, comm, year, timeslice) and mWyearYear(wyear, year))..
                  vTechInp(tech, comm, region, year, timeslice, wyear)$mvTechInp(tech, comm, region, year, timeslice)
                  + sum(regionp$mTechProcAggRegion(tech, comm, region, regionp),
                        vTechInp(tech, comm, regionp, year, timeslice, wyear))
                  + sum(timeslicep$mTechProcAggTimeslice(tech, comm, timeslice, timeslicep),
                        pTimesliceAgg(year, timeslice, timeslicep)
                        * vTechInp(tech, comm, region, year, timeslicep, wyear))
                  =g=
                  pTechShareLo(tech, comm, region, year, timeslice) *
                  sum(commp$mTechGroupComm(tech, group, commp),
                          vTechInp(tech, commp, region, year, timeslice, wyear)$mvTechInp(tech, commp, region, year, timeslice)
                  + sum(regionp$mTechProcAggRegion(tech, commp, region, regionp),
                        vTechInp(tech, commp, regionp, year, timeslice, wyear))
                  + sum(timeslicep$mTechProcAggTimeslice(tech, commp, timeslice, timeslicep),
                        pTimesliceAgg(year, timeslice, timeslicep)
                        * vTechInp(tech, commp, region, year, timeslicep, wyear))
                  );

* TechShareInp fixed (lo = up)
eqTechShareInpFx(tech, region, group, comm, year, timeslice, wyear)$(meqTechShareInpFx(tech, region, group, comm, year, timeslice) and mWyearYear(wyear, year))..
                  vTechInp(tech, comm, region, year, timeslice, wyear)$mvTechInp(tech, comm, region, year, timeslice)
                  + sum(regionp$mTechProcAggRegion(tech, comm, region, regionp),
                        vTechInp(tech, comm, regionp, year, timeslice, wyear))
                  + sum(timeslicep$mTechProcAggTimeslice(tech, comm, timeslice, timeslicep),
                        pTimesliceAgg(year, timeslice, timeslicep)
                        * vTechInp(tech, comm, region, year, timeslicep, wyear))
                  =e=
                  pTechShareLo(tech, comm, region, year, timeslice) *
                  sum(commp$mTechGroupComm(tech, group, commp),
                          vTechInp(tech, commp, region, year, timeslice, wyear)$mvTechInp(tech, commp, region, year, timeslice)
                  + sum(regionp$mTechProcAggRegion(tech, commp, region, regionp),
                        vTechInp(tech, commp, regionp, year, timeslice, wyear))
                  + sum(timeslicep$mTechProcAggTimeslice(tech, commp, timeslice, timeslicep),
                        pTimesliceAgg(year, timeslice, timeslicep)
                        * vTechInp(tech, commp, region, year, timeslicep, wyear))
                  );

* Upper bound on Input Share
eqTechShareInpUp(tech, region, group, comm, year, timeslice, wyear)$(meqTechShareInpUp(tech, region, group, comm, year, timeslice) and mWyearYear(wyear, year))..
                  vTechInp(tech, comm, region, year, timeslice, wyear)$mvTechInp(tech, comm, region, year, timeslice)
                  + sum(regionp$mTechProcAggRegion(tech, comm, region, regionp),
                        vTechInp(tech, comm, regionp, year, timeslice, wyear))
                  + sum(timeslicep$mTechProcAggTimeslice(tech, comm, timeslice, timeslicep),
                        pTimesliceAgg(year, timeslice, timeslicep)
                        * vTechInp(tech, comm, region, year, timeslicep, wyear))
                  =l=
                  pTechShareUp(tech, comm, region, year, timeslice) *
                  sum(commp$mTechGroupComm(tech, group, commp),
                          vTechInp(tech, commp, region, year, timeslice, wyear)$mvTechInp(tech, commp, region, year, timeslice)
                  + sum(regionp$mTechProcAggRegion(tech, commp, region, regionp),
                        vTechInp(tech, commp, regionp, year, timeslice, wyear))
                  + sum(timeslicep$mTechProcAggTimeslice(tech, commp, timeslice, timeslicep),
                        pTimesliceAgg(year, timeslice, timeslicep)
                        * vTechInp(tech, commp, region, year, timeslicep, wyear))
                  );

* Lower bound on Output Share
eqTechShareOutLo(tech, region, group, comm, year, timeslice, wyear)$(meqTechShareOutLo(tech, region, group, comm, year, timeslice) and mWyearYear(wyear, year))..
                  vTechOut(tech, comm, region, year, timeslice, wyear)
                  =g=
                  pTechShareLo(tech, comm, region, year, timeslice) *
                  sum(commp$mTechGroupComm(tech, group, commp),
                          vTechOut(tech, commp, region, year, timeslice, wyear)$mvTechOut(tech, commp, region, year, timeslice)
                  );

* TechShareOut fixed (lo = up)
eqTechShareOutFx(tech, region, group, comm, year, timeslice, wyear)$(meqTechShareOutFx(tech, region, group, comm, year, timeslice) and mWyearYear(wyear, year))..
                  vTechOut(tech, comm, region, year, timeslice, wyear)
                  =e=
                  pTechShareLo(tech, comm, region, year, timeslice) *
                  sum(commp$mTechGroupComm(tech, group, commp),
                          vTechOut(tech, commp, region, year, timeslice, wyear)$mvTechOut(tech, commp, region, year, timeslice)
                  );

* Upper bound on Output Share
eqTechShareOutUp(tech, region, group, comm, year, timeslice, wyear)$(meqTechShareOutUp(tech, region, group, comm, year, timeslice) and mWyearYear(wyear, year))..
                  vTechOut(tech, comm, region, year, timeslice, wyear)
                  =l=
                  pTechShareUp(tech, comm, region, year, timeslice) *
                  sum(commp$mTechGroupComm(tech, group, commp),
                          vTechOut(tech, commp, region, year, timeslice, wyear)$mvTechOut(tech, commp, region, year, timeslice)
                  );

********************************************************************************
*** Auxiliary input & output
********************************************************************************
equation
eqTechAInp(tech, comm, region, year, timeslice, wyear)   Technology auxiliary commodity input
eqTechAOut(tech, comm, region, year, timeslice, wyear)   Technology auxiliary commodity output
;

* Aux flow at the AUX COMMODITY's slice (`timeslice`); the technology's own
* slices are `timeslicep` (self or children, mCommTimesliceOrParent). Capacity-
* type terms are per-YEAR coefficients booked as the slice's share of the year;
* flow-type terms are summed over the child slices (intensive weight
* pTimesliceAgg, 1 on a full calendar). No coefficient is a division.
eqTechAInp(tech, comm, region, year, timeslice, wyear)$(meqTechAInp(tech, comm, region, year, timeslice) and mWyearYear(wyear, year))..
  vTechAInp(tech, comm, region, year, timeslice, wyear)$mvTechAInp(tech, comm, region, year, timeslice)
* A process COARSER than this aux commodity draws/emits it in every finer cell
* beneath its own: the variables live there, the equation and its coefficients
* here. The sum is empty for every process at its commodity's level.
  + sum(regionp$(mTechProcAggRegion(tech, comm, region, regionp) and
                 mvTechAInp(tech, comm, regionp, year, timeslice)),
        vTechAInp(tech, comm, regionp, year, timeslice, wyear)) =e=
  pTimesliceShare(timeslice) * (
  (vTechCap(tech, region, year) *
    pTechCap2AInp(tech, comm, region, year, timeslice))$mTechCap2AInp(tech, comm, region, year, timeslice) +
  (vTechNewCap(tech, region, year) *
    pTechNCap2AInp(tech, comm, region, year, timeslice))$mTechNCap2AInp(tech, comm, region, year, timeslice) +
  (vTechPhaseOut(tech, region, year)$mvTechPhaseOut(tech, region, year) *
    pTechPho2AInp(tech, comm, region, year, timeslice))$mTechPho2AInp(tech, comm, region, year, timeslice) +
  (( vTechRetiredStock(tech, region, year)$mvTechRetiredStock(tech, region, year)
     + sum(yearp$mvTechRetiredNewCap(tech, region, yearp, year),
           vTechRetiredNewCap(tech, region, yearp, year)) ) *
    pTechRet2AInp(tech, comm, region, year, timeslice))$mTechRet2AInp(tech, comm, region, year, timeslice)
  ) +
  sum(timeslicep$mCommTimesliceOrParent(comm, timeslice, timeslicep),
      pTimesliceAgg(year, timeslice, timeslicep) * (
      (vTechAct(tech, region, year, timeslicep, wyear) *
        pTechAct2AInp(tech, comm, region, year, timeslicep))$mTechAct2AInp(tech, comm, region, year, timeslicep) +
      sum(commp$mTechCinp2AInp(tech, comm, commp, region, year, timeslicep),
          pTechCinp2AInp(tech, comm, commp, region, year, timeslicep) *
             vTechInp(tech, commp, region, year, timeslicep, wyear)) +
      sum(commp$mTechCout2AInp(tech, comm, commp, region, year, timeslicep),
          pTechCout2AInp(tech, comm, commp, region, year, timeslicep) *
             vTechOut(tech, commp, region, year, timeslicep, wyear))));

* Aux flow at the AUX COMMODITY's slice (`timeslice`); the technology's own
* slices are `timeslicep` (self or children, mCommTimesliceOrParent). Capacity-
* type terms are per-YEAR coefficients booked as the slice's share of the year;
* flow-type terms are summed over the child slices (intensive weight
* pTimesliceAgg, 1 on a full calendar). No coefficient is a division.
eqTechAOut(tech, comm, region, year, timeslice, wyear)$(meqTechAOut(tech, comm, region, year, timeslice) and mWyearYear(wyear, year))..
  vTechAOut(tech, comm, region, year, timeslice, wyear)$mvTechAOut(tech, comm, region, year, timeslice)
* A process COARSER than this aux commodity draws/emits it in every finer cell
* beneath its own: the variables live there, the equation and its coefficients
* here. The sum is empty for every process at its commodity's level.
  + sum(regionp$(mTechProcAggRegion(tech, comm, region, regionp) and
                 mvTechAOut(tech, comm, regionp, year, timeslice)),
        vTechAOut(tech, comm, regionp, year, timeslice, wyear)) =e=
  pTimesliceShare(timeslice) * (
  (vTechCap(tech, region, year) *
    pTechCap2AOut(tech, comm, region, year, timeslice))$mTechCap2AOut(tech, comm, region, year, timeslice) +
  (vTechNewCap(tech, region, year) *
    pTechNCap2AOut(tech, comm, region, year, timeslice))$mTechNCap2AOut(tech, comm, region, year, timeslice) +
  (vTechPhaseOut(tech, region, year)$mvTechPhaseOut(tech, region, year) *
    pTechPho2AOut(tech, comm, region, year, timeslice))$mTechPho2AOut(tech, comm, region, year, timeslice) +
  (( vTechRetiredStock(tech, region, year)$mvTechRetiredStock(tech, region, year)
     + sum(yearp$mvTechRetiredNewCap(tech, region, yearp, year),
           vTechRetiredNewCap(tech, region, yearp, year)) ) *
    pTechRet2AOut(tech, comm, region, year, timeslice))$mTechRet2AOut(tech, comm, region, year, timeslice)
  ) +
  sum(timeslicep$mCommTimesliceOrParent(comm, timeslice, timeslicep),
      pTimesliceAgg(year, timeslice, timeslicep) * (
      (vTechAct(tech, region, year, timeslicep, wyear) *
        pTechAct2AOut(tech, comm, region, year, timeslicep))$mTechAct2AOut(tech, comm, region, year, timeslicep) +
      sum(commp$mTechCinp2AOut(tech, comm, commp, region, year, timeslicep),
          pTechCinp2AOut(tech, comm, commp, region, year, timeslicep) *
             vTechInp(tech, commp, region, year, timeslicep, wyear)) +
      sum(commp$mTechCout2AOut(tech, comm, commp, region, year, timeslicep),
          pTechCout2AOut(tech, comm, commp, region, year, timeslicep) *
             vTechOut(tech, commp, region, year, timeslicep, wyear))));

********************************************************************************
*** Availability
********************************************************************************
Equation
* Availability factor LO
eqTechAfLo(tech, region, year, timeslice, wyear) Technology availability factor lower bound
* Availability factor UP
eqTechAfUp(tech, region, year, timeslice, wyear) Technology availability factor upper bound
* Availability factor FX
eqTechAfFx(tech, region, year, timeslice, wyear) Technology availability factor fixed
* Availability sum factor LO
eqTechAfsLo(tech, region, year, timeslice, wyear) Technology availability factor for sum of timeslices lower bound
eqTechAfsFx(tech, region, year, timeslice, wyear) Technology availability factor for sum of timeslices fixed
* Availability sum factor UP
eqTechAfsUp(tech, region, year, timeslice, wyear) Technology availability factor for sum of timeslices upper bound
* Ramp Up factor
eqTechRampUp(tech, region, year, timeslice, timeslicep, wyear) Technology ramp up
* Ramp Down factor
eqTechRampDown(tech, region, year, timeslice, timeslicep, wyear) Technology ramp down
;

* Availability factor LO
eqTechAfLo(tech, region, year, timeslice, wyear)$(meqTechAfLo(tech, region, year, timeslice) and mWyearYear(wyear, year))..
         pTechAfLo(tech, region, year, timeslice) *
*         pYearFraction(year) *
         pTechCap2act(tech) *
         vTechCap(tech, region, year) *
         pTimesliceShare(timeslice)  *
         prod(weather$mTechWeatherAfLo(weather, tech),
              pTechWeatherAfLo(weather, tech) *
              sum(regionp$mWeatherRegionAt(weather, region, regionp),
                  sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, regionp, year, timeslicepp)))
              )
         =l=
         vTechAct(tech, region, year, timeslice, wyear);

* Availability factor UP
eqTechAfUp(tech, region, year, timeslice, wyear)$(meqTechAfUp(tech, region, year, timeslice) and mWyearYear(wyear, year))..
         vTechAct(tech, region, year, timeslice, wyear)
         =l=
         pTechAfUp(tech, region, year, timeslice) *
*         pYearFraction(year) *
         pTechCap2act(tech) *
         vTechCap(tech, region, year) *
         pTimesliceShare(timeslice) *
         prod(weather$mTechWeatherAfUp(weather, tech),
              pTechWeatherAfUp(weather, tech) *
              sum(regionp$mWeatherRegionAt(weather, region, regionp),
                  sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, regionp, year, timeslicepp)))
              );

* Availability factor FX (af.lo = af.up, same weather factors)
eqTechAfFx(tech, region, year, timeslice, wyear)$(meqTechAfFx(tech, region, year, timeslice) and mWyearYear(wyear, year))..
         vTechAct(tech, region, year, timeslice, wyear)
         =e=
         pTechAfLo(tech, region, year, timeslice) *
         pTechCap2act(tech) *
         vTechCap(tech, region, year) *
         pTimesliceShare(timeslice) *
         prod(weather$mTechWeatherAfLo(weather, tech),
              pTechWeatherAfLo(weather, tech) *
              sum(regionp$mWeatherRegionAt(weather, region, regionp),
                  sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, regionp, year, timeslicepp)))
              );

* Availability factor for sum LO
eqTechAfsLo(tech, region, year, timeslice, wyear)$(meqTechAfsLo(tech, region, year, timeslice) and mWyearYear(wyear, year))..
         pTechAfsLo(tech, region, year, timeslice) *
*         pYearFraction(year) *
         pTechCap2act(tech) *
         vTechCap(tech, region, year) *
         pTimesliceShare(timeslice)  *
         prod(weather$mTechWeatherAfsLo(weather, tech),
              pTechWeatherAfsLo(weather, tech) *
              sum(regionp$mWeatherRegionAt(weather, region, regionp),
                  sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, regionp, year, timeslicepp)))
              )
         =l=
         sum(timeslicep$mTimesliceParentChildE(timeslice, timeslicep),
             pTimesliceAgg(year, timeslice, timeslicep) *
             vTechAct(tech, region, year, timeslicep, wyear)$mvTechAct(tech, region, year, timeslicep));

* TechAfs fixed (lo = up)
eqTechAfsFx(tech, region, year, timeslice, wyear)$(meqTechAfsFx(tech, region, year, timeslice) and mWyearYear(wyear, year))..
         pTechAfsLo(tech, region, year, timeslice) *
*         pYearFraction(year) *
         pTechCap2act(tech) *
         vTechCap(tech, region, year) *
         pTimesliceShare(timeslice)  *
         prod(weather$mTechWeatherAfsLo(weather, tech),
              pTechWeatherAfsLo(weather, tech) *
              sum(regionp$mWeatherRegionAt(weather, region, regionp),
                  sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, regionp, year, timeslicepp)))
              )
         =e=
         sum(timeslicep$mTimesliceParentChildE(timeslice, timeslicep),
             pTimesliceAgg(year, timeslice, timeslicep) *
             vTechAct(tech, region, year, timeslicep, wyear)$mvTechAct(tech, region, year, timeslicep));

* Availability factor for sum UP
eqTechAfsUp(tech, region, year, timeslice, wyear)$(meqTechAfsUp(tech, region, year, timeslice) and mWyearYear(wyear, year))..
         sum(timeslicep$mTimesliceParentChildE(timeslice, timeslicep),
         pTimesliceAgg(year, timeslice, timeslicep) *
         vTechAct(tech, region, year, timeslicep, wyear)$mvTechAct(tech, region, year, timeslicep))
         =l=
         pTechAfsUp(tech, region, year, timeslice) *
*         pYearFraction(year) *
         pTechCap2act(tech) *
         vTechCap(tech, region, year) *
         pTimesliceShare(timeslice) *  prod(weather$mTechWeatherAfsUp(weather, tech),
            pTechWeatherAfsUp(weather, tech) * sum(regionp$mWeatherRegionAt(weather, region, regionp),
                  sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, regionp, year, timeslicepp))));

* Ramp Up factor - new mapping
eqTechRampUp(tech, region, year, timeslice, timeslicep, wyear)$(mTechRampUp(tech, region, year, timeslice, timeslicep) and mWyearYear(wyear, year))..
* the row is in activity per slice, as the availability rows are: the rate form
* (each activity over its share) times the share of `timeslice`
         vTechAct(tech, region, year, timeslicep, wyear)
           * pTimesliceShare(timeslice) / pTimesliceShare(timeslicep)
         - vTechAct(tech, region, year, timeslice, wyear)
         =l=
         pTimesliceShare(timeslice) * pTimesliceShare(timeslice) * pTechCap2act(tech)
*         * pYearFraction(year)
         / pTechRampUp(tech, region, year, timeslice)
*         * pYearFraction(year)
         * vTechCap(tech, region, year);

* Ramp Down factor - new mapping
eqTechRampDown(tech, region, year, timeslice, timeslicep, wyear)$(mTechRampDown(tech, region, year, timeslice, timeslicep) and mWyearYear(wyear, year))..
* the row is in activity per slice, as the availability rows are: the rate form
* (each activity over its share) times the share of `timeslice`
         vTechAct(tech, region, year, timeslice, wyear)
         - vTechAct(tech, region, year, timeslicep, wyear)
           * pTimesliceShare(timeslice) / pTimesliceShare(timeslicep)
         =l=
         pTimesliceShare(timeslice) * pTimesliceShare(timeslice) * pTechCap2act(tech)
*         * pYearFraction(year)
         / pTechRampDown(tech, region, year, timeslice)
*         * pYearFraction(year)
         * vTechCap(tech, region, year);

********************************************************************************
*** Connect activity with output
********************************************************************************
Equation
* Connect activity with output
eqTechActSng(tech, comm, region, year, timeslice, wyear)  Technology activity to commodity output
eqTechActGrp(tech, group, region, year, timeslice, wyear) Technology activity to group output
;

* Connect activity with output
eqTechActSng(tech, comm, region, year, timeslice, wyear)$(meqTechActSng(tech, comm, region, year, timeslice) and mWyearYear(wyear, year))..
  vTechAct(tech, region, year, timeslice, wyear) =e=
                 vTechOut(tech, comm, region, year, timeslice, wyear) /
                 (pTechCact2cout(tech, comm, region, year, timeslice)
               * prod(weather$mTechWeatherCact2cout(weather, tech, comm), pTechWeatherCact2cout(weather, tech, comm)
                  * sum(region2$mWeatherRegionAt(weather, region, region2),
                        sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, region2, year, timeslicepp)))));

eqTechActGrp(tech, group, region, year, timeslice, wyear)$(meqTechActGrp(tech, group, region, year, timeslice) and mWyearYear(wyear, year))..
    vTechAct(tech, region, year, timeslice, wyear) =e=
         sum(comm$mTechGroupComm(tech, group, comm),
                 (vTechOut(tech, comm, region, year, timeslice, wyear) /
                 (pTechCact2cout(tech, comm, region, year, timeslice)
               * prod(weather$mTechWeatherCact2cout(weather, tech, comm), pTechWeatherCact2cout(weather, tech, comm)
                  * sum(region2$mWeatherRegionAt(weather, region, region2),
                        sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, region2, year, timeslicepp))))))$mvTechOut(tech, comm, region, year, timeslice)
         );

********************************************************************************
*** Availability commodity factor
********************************************************************************
Equation
* Availability commodity factor LO output equations
eqTechAfcOutLo(tech, region, comm, year, timeslice, wyear) Technology commodity availability factor lower bound
eqTechAfcOutFx(tech, region, comm, year, timeslice, wyear) Technology commodity availability factor fixed
* Availability commodity factor UP output equations
eqTechAfcOutUp(tech, region, comm, year, timeslice, wyear) Technology commodity availability factor upper bound
* Availability commodity factor LO input equations
eqTechAfcInpLo(tech, region, comm, year, timeslice, wyear) Technology commodity availability factor lower bound
eqTechAfcInpFx(tech, region, comm, year, timeslice, wyear) Technology commodity availability factor fixed
* Availability commodity factor UP input equations
eqTechAfcInpUp(tech, region, comm, year, timeslice, wyear) Technology commodity availability factor upper bound
;

* Availability commodity factor LO output equations
eqTechAfcOutLo(tech, region, comm, year, timeslice, wyear)$(meqTechAfcOutLo(tech, region, comm, year, timeslice) and mWyearYear(wyear, year))..
         (pTechCact2cout(tech, comm, region, year, timeslice)
               * prod(weather$mTechWeatherCact2cout(weather, tech, comm), pTechWeatherCact2cout(weather, tech, comm)
                  * sum(region2$mWeatherRegionAt(weather, region, region2),
                        sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, region2, year, timeslicepp))))) *
         pTechAfcLo(tech, comm, region, year, timeslice) *
*         pYearFraction(year) *
         pTechCap2act(tech) *
         vTechCap(tech, region, year) *
         pTimesliceShare(timeslice) * prod(weather$mTechWeatherAfcLo(weather, tech, comm),
            pTechWeatherAfcLo(weather, tech, comm) * sum(regionp$mWeatherRegionAt(weather, region, regionp),
                  sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, regionp, year, timeslicepp))))
         =l=
         vTechOut(tech, comm, region, year, timeslice, wyear);

* TechAfcOut fixed (lo = up)
eqTechAfcOutFx(tech, region, comm, year, timeslice, wyear)$(meqTechAfcOutFx(tech, region, comm, year, timeslice) and mWyearYear(wyear, year))..
         (pTechCact2cout(tech, comm, region, year, timeslice)
               * prod(weather$mTechWeatherCact2cout(weather, tech, comm), pTechWeatherCact2cout(weather, tech, comm)
                  * sum(region2$mWeatherRegionAt(weather, region, region2),
                        sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, region2, year, timeslicepp))))) *
         pTechAfcLo(tech, comm, region, year, timeslice) *
*         pYearFraction(year) *
         pTechCap2act(tech) *
         vTechCap(tech, region, year) *
         pTimesliceShare(timeslice) * prod(weather$mTechWeatherAfcLo(weather, tech, comm),
            pTechWeatherAfcLo(weather, tech, comm) * sum(regionp$mWeatherRegionAt(weather, region, regionp),
                  sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, regionp, year, timeslicepp))))
         =e=
         vTechOut(tech, comm, region, year, timeslice, wyear);

* Availability commodity factor UP output equations
eqTechAfcOutUp(tech, region, comm, year, timeslice, wyear)$(meqTechAfcOutUp(tech, region, comm, year, timeslice) and mWyearYear(wyear, year))..
         vTechOut(tech, comm, region, year, timeslice, wyear)
         =l=
         (pTechCact2cout(tech, comm, region, year, timeslice)
               * prod(weather$mTechWeatherCact2cout(weather, tech, comm), pTechWeatherCact2cout(weather, tech, comm)
                  * sum(region2$mWeatherRegionAt(weather, region, region2),
                        sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, region2, year, timeslicepp))))) *
         pTechAfcUp(tech, comm, region, year, timeslice) *
*         pYearFraction(year) *
         pTechCap2act(tech) *
         vTechCap(tech, region, year) *
         pTimesliceShare(timeslice) *  prod(weather$mTechWeatherAfcUp(weather, tech, comm),
            pTechWeatherAfcUp(weather, tech, comm) * sum(regionp$mWeatherRegionAt(weather, region, regionp),
                  sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, regionp, year, timeslicepp))));

* Availability commodity factor LO input equations
eqTechAfcInpLo(tech, region, comm, year, timeslice, wyear)$(meqTechAfcInpLo(tech, region, comm, year, timeslice) and mWyearYear(wyear, year))..
         pTechAfcLo(tech, comm, region, year, timeslice) *
*         pYearFraction(year) *
         pTechCap2act(tech) *
         vTechCap(tech, region, year) *
         pTimesliceShare(timeslice)  *  prod(weather$mTechWeatherAfcLo(weather, tech, comm),
            pTechWeatherAfcLo(weather, tech, comm) * sum(regionp$mWeatherRegionAt(weather, region, regionp),
                  sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, regionp, year, timeslicepp))))
         =l=
         vTechInp(tech, comm, region, year, timeslice, wyear);

* TechAfcInp fixed (lo = up)
eqTechAfcInpFx(tech, region, comm, year, timeslice, wyear)$(meqTechAfcInpFx(tech, region, comm, year, timeslice) and mWyearYear(wyear, year))..
         pTechAfcLo(tech, comm, region, year, timeslice) *
*         pYearFraction(year) *
         pTechCap2act(tech) *
         vTechCap(tech, region, year) *
         pTimesliceShare(timeslice)  *  prod(weather$mTechWeatherAfcLo(weather, tech, comm),
            pTechWeatherAfcLo(weather, tech, comm) * sum(regionp$mWeatherRegionAt(weather, region, regionp),
                  sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, regionp, year, timeslicepp))))
         =e=
         vTechInp(tech, comm, region, year, timeslice, wyear);

* Availability commodity factor UP input equations
eqTechAfcInpUp(tech, region, comm, year, timeslice, wyear)$(meqTechAfcInpUp(tech, region, comm, year, timeslice) and mWyearYear(wyear, year))..
         vTechInp(tech, comm, region, year, timeslice, wyear)
         =l=
         pTechAfcUp(tech, comm, region, year, timeslice) *
*         pYearFraction(year) *
         pTechCap2act(tech) *
         vTechCap(tech, region, year) *
         pTimesliceShare(timeslice)  *  prod(weather$mTechWeatherAfcUp(weather, tech, comm),
            pTechWeatherAfcUp(weather, tech, comm) * sum(regionp$mWeatherRegionAt(weather, region, regionp),
                  sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, regionp, year, timeslicepp))));

********************************************************************************
*** Capacity and costs equations
********************************************************************************
Equation
* Capacity equations
eqTechCap(tech, region, year)        Technology capacity
eqTechCapLo(tech, region, year)      Technology capacity lower bound
eqTechCapFx(tech, region, year)      Technology capacity fixed
eqTechCapUp(tech, region, year)      Technology capacity upper bound
eqTechNewCapLo(tech, region, year)   Lower bound on new capacity
eqTechNewCapFx(tech, region, year)   Lower bound on new capacity fixed
eqTechNewCapUp(tech, region, year)   Upper bound on new capacity
eqTechStockCap(tech, region, year)        Recursive balance of the legacy fleet
eqTechStockPhaseOut(tech, region, year)   Legacy capacity leaving on the exogenous schedule
eqTechRetiredNewCap(tech, region, year)   Retirement of new capacity
eqTechRetLo(tech, region, year)    Lower bound on economic retirement of capacity
eqTechRetFx(tech, region, year)    Lower bound on economic retirement of capacity fixed
eqTechRetUp(tech, region, year)    Upper bound on economic retirement of capacity
eqTechEac(tech, region, year)             Technology Equivalent Annual Cost (EAC)
* Investment equation
eqTechInv(tech, region, year)             Technology overnight investment costs
* Aggregated annual costs
eqTechFixom(tech, region, year)        Technology fixed costs
eqTechVarom(tech, region, year)   Technology variable costs
eqTechRetCost(tech, region, year)  Costs of retired capacity of technology
eqTechPhaseOut(tech, region, year)   Capacity reaching the end of its operational life
eqStoragePhaseOut(stg, region, year) Storage capacity reaching the end of its operational life
eqStorageStockPhaseOut(stg, region, year) Exogenous storage capacity leaving on the schedule
eqStorageOutStockCap(stg, region, year)   Recursive balance of the exogenous (legacy) fleet
eqStorageOutRetiredNewCap(stg, region, year)   Retirement of new storage Out capacity
eqStorageOutRetUp(stg, region, year)           Upper bound on retirement of storage Out capacity
eqStorageOutRetLo(stg, region, year)           Lower bound on retirement of storage Out capacity
eqStorageOutRetFx(stg, region, year)           Lower bound on retirement of storage Out capacity fixed
eqStorageInpStockCap(stg, region, year)   Recursive balance of the exogenous (legacy) fleet
eqStorageInpRetiredNewCap(stg, region, year)   Retirement of new storage Inp capacity
eqStorageInpRetUp(stg, region, year)           Upper bound on retirement of storage Inp capacity
eqStorageInpRetLo(stg, region, year)           Lower bound on retirement of storage Inp capacity
eqStorageInpRetFx(stg, region, year)           Lower bound on retirement of storage Inp capacity fixed
eqStorageStgStockCap(stg, region, year)   Recursive balance of the exogenous (legacy) fleet
eqStorageStgRetiredNewCap(stg, region, year)   Retirement of new storage Stg capacity
eqStorageStgRetUp(stg, region, year)           Upper bound on retirement of storage Stg capacity
eqStorageStgRetLo(stg, region, year)           Lower bound on retirement of storage Stg capacity
eqStorageStgRetFx(stg, region, year)           Lower bound on retirement of storage Stg capacity fixed
eqStorageRetCost(stg, region, year)  Costs of retired storage capacity
eqTradeStockCap(trade, year)   Recursive balance of the exogenous (legacy) fleet
eqTradePhaseOut(trade, year)   Trade capacity reaching the end of its operational life
eqTradeStockPhaseOut(trade, year) Exogenous trade capacity leaving on the schedule
eqTradeRetiredNewCap(trade, year)    Retirement of new trade capacity
eqTradeRetUp(trade, year)            Upper bound on retirement of trade capacity
eqTradeRetLo(trade, year)            Lower bound on retirement of trade capacity
eqTradeRetFx(trade, year)            Lower bound on retirement of trade capacity fixed
eqTradeRetCost(trade, region, year)  Costs of retired trade capacity
;

* Capacity equations
eqTechCap(tech, region, year)$mTechSpan(tech, region, year)..
         vTechCap(tech, region, year)
         =e=
         vTechStockCap(tech, region, year) +
         sum(yearp$mTechCohort(tech, region, yearp, year),
                 pPeriodLen(yearp) * vTechNewCap(tech, region, yearp)
                 - sum(yeare$(mvTechRetiredNewCap(tech, region, yearp, yeare)
                              and
                              ordYear(year) >= ordYear(yeare)),
                       vTechRetiredNewCap(tech, region, yearp, yeare)
                       * pPeriodLen(yeare)
                       )
         )
* a base technology: the weighted capacity of its variants
         + sum(techp$(mTechVariant(tech, techp) and mTechSpan(techp, region, year)),
               pTechVariantWeight(techp) * vTechCap(techp, region, year));

eqTechCapLo(tech, region, year)$mTechCapLo(tech, region, year)..
        vTechCap(tech, region, year) =g= pTechCapLo(tech, region, year);

* TechCap fixed (lo = up)
eqTechCapFx(tech, region, year)$mTechCapFx(tech, region, year)..
        vTechCap(tech, region, year) =e= pTechCapLo(tech, region, year);

eqTechCapUp(tech, region, year)$mTechCapUp(tech, region, year)..
        vTechCap(tech, region, year) =l= pTechCapUp(tech, region, year);

eqTechNewCapLo(tech, region, year)$mTechNewCapLo(tech, region, year)..
        vTechNewCap(tech, region, year) =g= pTechNewCapLo(tech, region, year);

* TechNewCap fixed (lo = up)
eqTechNewCapFx(tech, region, year)$mTechNewCapFx(tech, region, year)..
        vTechNewCap(tech, region, year) =e= pTechNewCapLo(tech, region, year);

eqTechNewCapUp(tech, region, year)$mTechNewCapUp(tech, region, year)..
        vTechNewCap(tech, region, year) =l= pTechNewCapUp(tech, region, year);


eqTechRetiredNewCap(tech, region, year)$meqTechRetiredNewCap(tech, region, year)..
    sum(yearp$mvTechRetiredNewCap(tech, region, year, yearp),
         vTechRetiredNewCap(tech, region, year, yearp) * pPeriodLen(yearp))
         =l=
         vTechNewCap(tech, region, year) * pPeriodLen(year);

* The legacy fleet, as a recursive balance. `pTechStockSurv` thins whatever is
* ACTUALLY standing (post-retirement), so a declining schedule can never demand
* more capacity than exists and can never block early retirement -- the defect
* of the cumulative form this replaces. `vTechRetiredStock` is now a direct
* decision variable; vTechStockCap >= 0 is what keeps it inside the fleet.
eqTechStockCap(tech, region, year)$mTechSpan(tech, region, year)..
         vTechStockCap(tech, region, year) =e=
         pTechStockSurv(tech, region, year) *
         sum(yearp$(mMilestoneNext(yearp, year) and mTechSpan(tech, region, yearp)),
             vTechStockCap(tech, region, yearp))
         + (pTechStockNew(tech, region, year) + pTechStock(tech, region, year)$mMilestoneFirst(year))
         - vTechRetiredStock(tech, region, year)$mvTechRetiredStock(tech, region, year)
           * pPeriodLen(year);

* What the schedule actually removed -- reported, and the driver of pho2a*.
eqTechStockPhaseOut(tech, region, year)$mvTechPhaseOut(tech, region, year)..
         vTechStockPhaseOut(tech, region, year) * pPeriodLen(year) =e=
         (1 - pTechStockSurv(tech, region, year)) *
         sum(yearp$(mMilestoneNext(yearp, year) and mTechSpan(tech, region, yearp)),
             vTechStockCap(tech, region, yearp));

eqTechRetUp(tech, region, year)$mTechRetUp(tech, region, year)..
         vTechRetiredStock(tech, region, year)$mvTechRetiredStock(tech, region, year)
         + sum(yearp$mvTechRetiredNewCap(tech, region, yearp, year),
               vTechRetiredNewCap(tech, region, yearp, year))
         =l= pTechRetUp(tech, region, year);

eqTechRetLo(tech, region, year)$mTechRetLo(tech, region, year)..
         vTechRetiredStock(tech, region, year)$mvTechRetiredStock(tech, region, year)
         + sum(yearp$mvTechRetiredNewCap(tech, region, yearp, year),
               vTechRetiredNewCap(tech, region, yearp, year))
         =g= pTechRetLo(tech, region, year);

* TechRet fixed (lo = up)
eqTechRetFx(tech, region, year)$mTechRetFx(tech, region, year)..
         vTechRetiredStock(tech, region, year)$mvTechRetiredStock(tech, region, year)
         + sum(yearp$mvTechRetiredNewCap(tech, region, yearp, year),
               vTechRetiredNewCap(tech, region, yearp, year))
         =e= pTechRetLo(tech, region, year);

* Costs of early retirement
eqTechRetCost(tech, region, year)$mTechRetCost(tech, region, year)..
         vTechRetCost(tech, region, year) =e=
* retired stock
        pTechRetCost(tech, region, year) * vTechRetiredStock(tech, region, year)$mvTechRetiredStock(tech, region, year)
* technology endogenous retirement of new capacity, built in previous periods
* !!! check year & yearp placement/sum in the vTechRetiredNewCap
        + sum((yearp)$mvTechRetiredNewCap(tech, region, yearp, year),
              pTechRetCost(tech, region, year)
              * vTechRetiredNewCap(tech, region, yearp, year)$mvTechRetiredNewCap(tech, region, yearp, year)
              );

* End-of-life departure = capacity that left between milestones, minus what left
* because it was retired early. `max(0, dStock)` covers exogenous stock that
* APPEARS mid-horizon -- an inflow, not a phase-out; without it the residual
* goes negative and the model is infeasible.
eqTechPhaseOut(tech, region, year)$mvTechPhaseOut(tech, region, year)..
    vTechPhaseOut(tech, region, year) * pPeriodLen(year) =e=
    sum(yearp$(mMilestoneNext(yearp, year) and mTechSpan(tech, region, yearp)),
        vTechCap(tech, region, yearp))
    - vTechCap(tech, region, year)
    + vTechNewCap(tech, region, year)$mTechNew(tech, region, year) * pPeriodLen(year)
    - ( vTechRetiredStock(tech, region, year)$mvTechRetiredStock(tech, region, year)
        + sum(yearp$mvTechRetiredNewCap(tech, region, yearp, year),
              vTechRetiredNewCap(tech, region, yearp, year))
      ) * pPeriodLen(year)
    + (pTechStockNew(tech, region, year) + pTechStock(tech, region, year)$mMilestoneFirst(year));

eqStoragePhaseOut(stg, region, year)$mvStoragePhaseOut(stg, region, year)..
    vStoragePhaseOut(stg, region, year) * pPeriodLen(year) =e=
    sum(yearp$(mMilestoneNext(yearp, year) and mStorageSpan(stg, region, yearp)),
        vStorageStgCap(stg, region, yearp))
    - vStorageStgCap(stg, region, year)
    + vStorageStgNewCap(stg, region, year)$mStorageStgNew(stg, region, year) * pPeriodLen(year)
    - ( vStorageStgRetiredStock(stg, region, year)$mvStorageRetiredStock(stg, region, year)
        + sum(yearp$mvStorageRetiredNewCap(stg, region, yearp, year),
              vStorageStgRetiredNewCap(stg, region, yearp, year))
      ) * pPeriodLen(year)
    + (pStorageStgStockNew(stg, region, year) + pStorageStgStock(stg, region, year)$mMilestoneFirst(year));

eqStorageStockPhaseOut(stg, region, year)$mvStoragePhaseOut(stg, region, year)..
         vStorageStockPhaseOut(stg, region, year) * pPeriodLen(year) =e=
         (1 - pStorageStgStockSurv(stg, region, year)) *
         sum(yearp$(mMilestoneNext(yearp, year) and mStorageSpan(stg, region, yearp)),
             vStorageStgStockCap(stg, region, yearp));


* --- storage Out part: early retirement ---
eqStorageOutRetiredNewCap(stg, region, year)$meqStorageRetiredNewCap(stg, region, year)..
    sum(yearp$mvStorageRetiredNewCap(stg, region, year, yearp),
         vStorageOutRetiredNewCap(stg, region, year, yearp) * pPeriodLen(yearp))
         =l=
         vStorageOutNewCap(stg, region, year) * pPeriodLen(year);

eqStorageOutStockCap(stg, region, year)$mStorageOutCap(stg, region, year)..
         vStorageOutStockCap(stg, region, year) =e=
         pStorageOutStockSurv(stg, region, year) *
         sum(yearp$(mMilestoneNext(yearp, year) and mStorageOutCap(stg, region, yearp)),
             vStorageOutStockCap(stg, region, yearp))
         + (pStorageOutStockNew(stg, region, year) + pStorageOutStock(stg, region, year)$mMilestoneFirst(year))
         - vStorageOutRetiredStock(stg, region, year)$mvStorageRetiredStock(stg, region, year)
           * pPeriodLen(year);

eqStorageOutRetUp(stg, region, year)$mStorageOutRetUp(stg, region, year)..
         vStorageOutRetiredStock(stg, region, year)$mvStorageRetiredStock(stg, region, year)
         + sum(yearp$mvStorageRetiredNewCap(stg, region, yearp, year),
               vStorageOutRetiredNewCap(stg, region, yearp, year))
         =l= pStorageOutRetUp(stg, region, year);

eqStorageOutRetLo(stg, region, year)$mStorageOutRetLo(stg, region, year)..
         vStorageOutRetiredStock(stg, region, year)$mvStorageRetiredStock(stg, region, year)
         + sum(yearp$mvStorageRetiredNewCap(stg, region, yearp, year),
               vStorageOutRetiredNewCap(stg, region, yearp, year))
         =g= pStorageOutRetLo(stg, region, year);

* StorageOutRet fixed (lo = up)
eqStorageOutRetFx(stg, region, year)$mStorageOutRetFx(stg, region, year)..
         vStorageOutRetiredStock(stg, region, year)$mvStorageRetiredStock(stg, region, year)
         + sum(yearp$mvStorageRetiredNewCap(stg, region, yearp, year),
               vStorageOutRetiredNewCap(stg, region, yearp, year))
         =e= pStorageOutRetLo(stg, region, year);

* --- storage Inp part: early retirement ---
eqStorageInpRetiredNewCap(stg, region, year)$meqStorageRetiredNewCap(stg, region, year)..
    sum(yearp$mvStorageRetiredNewCap(stg, region, year, yearp),
         vStorageInpRetiredNewCap(stg, region, year, yearp) * pPeriodLen(yearp))
         =l=
         vStorageInpNewCap(stg, region, year) * pPeriodLen(year);

eqStorageInpStockCap(stg, region, year)$mStorageInpCap(stg, region, year)..
         vStorageInpStockCap(stg, region, year) =e=
         pStorageInpStockSurv(stg, region, year) *
         sum(yearp$(mMilestoneNext(yearp, year) and mStorageInpCap(stg, region, yearp)),
             vStorageInpStockCap(stg, region, yearp))
         + (pStorageInpStockNew(stg, region, year) + pStorageInpStock(stg, region, year)$mMilestoneFirst(year))
         - vStorageInpRetiredStock(stg, region, year)$mvStorageRetiredStock(stg, region, year)
           * pPeriodLen(year);

eqStorageInpRetUp(stg, region, year)$mStorageInpRetUp(stg, region, year)..
         vStorageInpRetiredStock(stg, region, year)$mvStorageRetiredStock(stg, region, year)
         + sum(yearp$mvStorageRetiredNewCap(stg, region, yearp, year),
               vStorageInpRetiredNewCap(stg, region, yearp, year))
         =l= pStorageInpRetUp(stg, region, year);

eqStorageInpRetLo(stg, region, year)$mStorageInpRetLo(stg, region, year)..
         vStorageInpRetiredStock(stg, region, year)$mvStorageRetiredStock(stg, region, year)
         + sum(yearp$mvStorageRetiredNewCap(stg, region, yearp, year),
               vStorageInpRetiredNewCap(stg, region, yearp, year))
         =g= pStorageInpRetLo(stg, region, year);

* StorageInpRet fixed (lo = up)
eqStorageInpRetFx(stg, region, year)$mStorageInpRetFx(stg, region, year)..
         vStorageInpRetiredStock(stg, region, year)$mvStorageRetiredStock(stg, region, year)
         + sum(yearp$mvStorageRetiredNewCap(stg, region, yearp, year),
               vStorageInpRetiredNewCap(stg, region, yearp, year))
         =e= pStorageInpRetLo(stg, region, year);

* --- storage Stg part: early retirement ---
eqStorageStgRetiredNewCap(stg, region, year)$meqStorageRetiredNewCap(stg, region, year)..
    sum(yearp$mvStorageRetiredNewCap(stg, region, year, yearp),
         vStorageStgRetiredNewCap(stg, region, year, yearp) * pPeriodLen(yearp))
         =l=
         vStorageStgNewCap(stg, region, year) * pPeriodLen(year);

eqStorageStgStockCap(stg, region, year)$mStorageStgCap(stg, region, year)..
         vStorageStgStockCap(stg, region, year) =e=
         pStorageStgStockSurv(stg, region, year) *
         sum(yearp$(mMilestoneNext(yearp, year) and mStorageStgCap(stg, region, yearp)),
             vStorageStgStockCap(stg, region, yearp))
         + (pStorageStgStockNew(stg, region, year) + pStorageStgStock(stg, region, year)$mMilestoneFirst(year))
         - vStorageStgRetiredStock(stg, region, year)$mvStorageRetiredStock(stg, region, year)
           * pPeriodLen(year);

eqStorageStgRetUp(stg, region, year)$mStorageStgRetUp(stg, region, year)..
         vStorageStgRetiredStock(stg, region, year)$mvStorageRetiredStock(stg, region, year)
         + sum(yearp$mvStorageRetiredNewCap(stg, region, yearp, year),
               vStorageStgRetiredNewCap(stg, region, yearp, year))
         =l= pStorageStgRetUp(stg, region, year);

eqStorageStgRetLo(stg, region, year)$mStorageStgRetLo(stg, region, year)..
         vStorageStgRetiredStock(stg, region, year)$mvStorageRetiredStock(stg, region, year)
         + sum(yearp$mvStorageRetiredNewCap(stg, region, yearp, year),
               vStorageStgRetiredNewCap(stg, region, yearp, year))
         =g= pStorageStgRetLo(stg, region, year);

* StorageStgRet fixed (lo = up)
eqStorageStgRetFx(stg, region, year)$mStorageStgRetFx(stg, region, year)..
         vStorageStgRetiredStock(stg, region, year)$mvStorageRetiredStock(stg, region, year)
         + sum(yearp$mvStorageRetiredNewCap(stg, region, yearp, year),
               vStorageStgRetiredNewCap(stg, region, yearp, year))
         =e= pStorageStgRetLo(stg, region, year);

* One retirement-cost variable per storage, summed over the three parts --
* the shape eqStorageEac uses for the annuity.
eqStorageRetCost(stg, region, year)$mStorageRetCost(stg, region, year)..
         vStorageRetCost(stg, region, year) =e=
        pStorageOutRetCost(stg, region, year)
        * (vStorageOutRetiredStock(stg, region, year)$mvStorageRetiredStock(stg, region, year)
           + sum(yearp$mvStorageRetiredNewCap(stg, region, yearp, year),
                 vStorageOutRetiredNewCap(stg, region, yearp, year)))
        +
        pStorageInpRetCost(stg, region, year)
        * (vStorageInpRetiredStock(stg, region, year)$mvStorageRetiredStock(stg, region, year)
           + sum(yearp$mvStorageRetiredNewCap(stg, region, yearp, year),
                 vStorageInpRetiredNewCap(stg, region, yearp, year)))
        +
        pStorageStgRetCost(stg, region, year)
        * (vStorageStgRetiredStock(stg, region, year)$mvStorageRetiredStock(stg, region, year)
           + sum(yearp$mvStorageRetiredNewCap(stg, region, yearp, year),
                 vStorageStgRetiredNewCap(stg, region, yearp, year)));

* --- trade: early retirement (capacity carries no region) ---
eqTradeRetiredNewCap(trade, year)$meqTradeRetiredNewCap(trade, year)..
    sum(yearp$mvTradeRetiredNewCap(trade, year, yearp),
         vTradeRetiredNewCap(trade, year, yearp) * pPeriodLen(yearp))
         =l= vTradeNewCap(trade, year) * pPeriodLen(year);

eqTradeStockCap(trade, year)$mTradeSpan(trade, year)..
         vTradeStockCap(trade, year) =e=
         pTradeStockSurv(trade, year) *
         sum(yearp$(mMilestoneNext(yearp, year) and mTradeSpan(trade, yearp)),
             vTradeStockCap(trade, yearp))
         + (pTradeStockNew(trade, year) + pTradeStock(trade, year)$mMilestoneFirst(year))
         - vTradeRetiredStock(trade, year)$mvTradeRetiredStock(trade, year)
           * pPeriodLen(year);

eqTradePhaseOut(trade, year)$mvTradePhaseOut(trade, year)..
    vTradePhaseOut(trade, year) * pPeriodLen(year) =e=
    sum(yearp$(mMilestoneNext(yearp, year) and mTradeSpan(trade, yearp)),
        vTradeCap(trade, yearp))
    - vTradeCap(trade, year)
    + vTradeNewCap(trade, year) * pPeriodLen(year)
    - ( vTradeRetiredStock(trade, year)$mvTradeRetiredStock(trade, year)
        + sum(yearp$mvTradeRetiredNewCap(trade, yearp, year),
              vTradeRetiredNewCap(trade, yearp, year))
      ) * pPeriodLen(year)
    + (pTradeStockNew(trade, year) + pTradeStock(trade, year)$mMilestoneFirst(year));

eqTradeStockPhaseOut(trade, year)$mvTradePhaseOut(trade, year)..
    vTradeStockPhaseOut(trade, year) * pPeriodLen(year) =e=
    (1 - pTradeStockSurv(trade, year)) *
    sum(yearp$(mMilestoneNext(yearp, year) and mTradeSpan(trade, yearp)),
        vTradeStockCap(trade, yearp));

eqTradeRetUp(trade, year)$mTradeRetUp(trade, year)..
         vTradeRetiredStock(trade, year)$mvTradeRetiredStock(trade, year)
         + sum(yearp$mvTradeRetiredNewCap(trade, yearp, year),
               vTradeRetiredNewCap(trade, yearp, year))
         =l= pTradeRetUp(trade, year);

eqTradeRetLo(trade, year)$mTradeRetLo(trade, year)..
         vTradeRetiredStock(trade, year)$mvTradeRetiredStock(trade, year)
         + sum(yearp$mvTradeRetiredNewCap(trade, yearp, year),
               vTradeRetiredNewCap(trade, yearp, year))
         =g= pTradeRetLo(trade, year);

* TradeRet fixed (lo = up)
eqTradeRetFx(trade, year)$mTradeRetFx(trade, year)..
         vTradeRetiredStock(trade, year)$mvTradeRetiredStock(trade, year)
         + sum(yearp$mvTradeRetiredNewCap(trade, yearp, year),
               vTradeRetiredNewCap(trade, yearp, year))
         =e= pTradeRetLo(trade, year);

eqTradeRetCost(trade, region, year)$mTradeRetCost(trade, region, year)..
         vTradeRetCost(trade, region, year) =e=
         pTradeRetCost(trade, region, year)
         * (vTradeRetiredStock(trade, year)$mvTradeRetiredStock(trade, year)
            + sum(yearp$mvTradeRetiredNewCap(trade, yearp, year),
                  vTradeRetiredNewCap(trade, yearp, year)));


* Technology Equivalent Annual Cost (EAC)
* [eac-fix] vintaged new-capacity form active (pTechEac applies to NEW capacity only)
eqTechEac(tech, region, year)$mTechEac(tech, region, year)..
         vTechEac(tech, region, year)
* rewritten to include EAC for existing capacity
         =e=
*        the annuity is charged over the cost-recovery period: the payback
*        where one is set, otherwise the operational life (mTechEacCohort)
         sum(yearp$mTechEacCohort(tech, region, yearp, year),
*             vTechNewCap is an annual build rate; pPeriodLen(yearp) converts
*             it to the vintage's standing capacity (same accumulation as
*             eqTechCap), so the annuity is charged per unit standing.
              pTechEac(tech, region, yearp)
              * (
                pPeriodLen(yearp) * vTechNewCap(tech, region, yearp)
                - sum(yeare$(mvTechRetiredNewCap(tech, region, yearp, yeare)
                             and
                             ordYear(year) >= ordYear(yeare)
                             ),
                       vTechRetiredNewCap(tech, region, yearp, yeare)
                       * pPeriodLen(yeare)
                       )
                )
              );
* [moved] * [eac-fix] simplified "EAC for existing capacity" form disa

* Investment equation
eqTechInv(tech, region, year)$mTechInv(tech, region, year)..
        vTechInv(tech, region, year)
        =e=
*        pYearFraction(year) *
        pTechInvcost(tech, region, year) * vTechNewCap(tech, region, year);


* [moved] * Annual O&M costs
* Fixed O&M costs
*mTechFixom(tech, region, year) = mTechSpan(tech, region, year);
eqTechFixom(tech, region, year)$mTechFixom(tech, region, year)..
        vTechFixom(tech, region, year)
        =e=
        pTechFixom(tech, region, year) * vTechCap(tech, region, year);

* Variable O&M costs
*mTechVarom(tech, region, year) = mTechSpan(tech, region, year);
eqTechVarom(tech, region, year)$mTechVarom(tech, region, year)..
        vTechVarom(tech, region, year)
        =e=
        sum(timeslice$mTechTimeslice(tech, timeslice),
            pTechVarom(tech, region, year, timeslice)
            * pTimesliceWeight(year, timeslice)
            * sum(wyear$mWyearYear(wyear, year), pWyearWeight(wyear, year) * vTechAct(tech, region, year, timeslice, wyear))
            +
            sum(comm$mTechInpComm(tech, comm),
                pTechCvarom(tech, comm, region, year, timeslice)
                * pTimesliceWeight(year, timeslice)
                * sum(wyear$mWyearYear(wyear, year), pWyearWeight(wyear, year) * vTechInp(tech, comm, region, year, timeslice, wyear)))
            +
            sum((comm, regionp)$mTechProcAggRegion(tech, comm, region, regionp),
                pTechCvarom(tech, comm, region, year, timeslice)
                * pTimesliceWeight(year, timeslice)
                * sum(wyear$mWyearYear(wyear, year), pWyearWeight(wyear, year) * vTechInp(tech, comm, regionp, year, timeslice, wyear)))
            +
            sum((comm, timeslicep)$mTechProcAggTimeslice(tech, comm, timeslice, timeslicep),
                pTechCvarom(tech, comm, region, year, timeslice)
                * pTimesliceWeight(year, timeslicep)
                * sum(wyear$mWyearYear(wyear, year), pWyearWeight(wyear, year) * vTechInp(tech, comm, region, year, timeslicep, wyear)))
            +
            sum(comm$mTechOutComm(tech, comm),
                pTechCvarom(tech, comm, region, year, timeslice)
                * pTimesliceWeight(year, timeslice)
                * sum(wyear$mWyearYear(wyear, year), pWyearWeight(wyear, year) * vTechOut(tech, comm, region, year, timeslice, wyear)))
        )
* aux flows sit at their commodity's slices, not the technology's
        +
        sum((comm, timeslice)$mvTechAOut(tech, comm, region, year, timeslice),
            pTechAvarom(tech, comm, region, year, timeslice)
            * pTimesliceWeight(year, timeslice)
            * sum(wyear$mWyearYear(wyear, year), pWyearWeight(wyear, year) * vTechAOut(tech, comm, region, year, timeslice, wyear)))
        +
        sum((comm, timeslice)$mvTechAInp(tech, comm, region, year, timeslice),
            pTechAvarom(tech, comm, region, year, timeslice)
            * pTimesliceWeight(year, timeslice)
            * sum(wyear$mWyearYear(wyear, year), pWyearWeight(wyear, year) * vTechAInp(tech, comm, region, year, timeslice, wyear)));


**************************************
** Supply
**************************************
Equation
eqSupAvaUp(sup, comm, region, year, timeslice, wyear)  Supply availability upper bound
eqSupAvaLo(sup, comm, region, year, timeslice, wyear)  Supply availability lower bound
eqSupAvaFx(sup, comm, region, year, timeslice, wyear)  Supply availability fixed
eqSupReserve(sup, comm, region)             Cumulative supply (use of reserve)
eqSupReserveUp(sup, comm, region)           Cumulative supply upper constraint
eqSupReserveLo(sup, comm, region)           Cumulative supply lower constraint
eqSupReserveFx(sup, comm, region)           Cumulative supply lower constraint fixed
eqSupCost(sup, region, year)                Supply costs
;

eqSupAvaUp(sup, comm, region, year, timeslice, wyear)$(mSupAvaUp(sup, comm, region, year, timeslice) and mWyearYear(wyear, year))..
         vSupOut(sup, comm, region, year, timeslice, wyear)
         =l=
         pSupAvaUp(sup, comm, region, year, timeslice)
         * prod(weather$mSupWeatherUp(weather, sup),
                pSupWeatherUp(weather, sup)
                * sum(regionp$mWeatherRegionAt(weather, region, regionp),
                  sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, regionp, year, timeslicepp))));

eqSupAvaLo(sup, comm, region, year, timeslice, wyear)$(meqSupAvaLo(sup, comm, region, year, timeslice) and mWyearYear(wyear, year))..
         vSupOut(sup, comm, region, year, timeslice, wyear)
         =g=
         pSupAvaLo(sup, comm, region, year, timeslice)
         * prod(weather$mSupWeatherLo(weather, sup),
                pSupWeatherLo(weather, sup)
                * sum(regionp$mWeatherRegionAt(weather, region, regionp),
                  sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, regionp, year, timeslicepp))));

* SupAva fixed (lo = up)
eqSupAvaFx(sup, comm, region, year, timeslice, wyear)$(meqSupAvaFx(sup, comm, region, year, timeslice) and mWyearYear(wyear, year))..
         vSupOut(sup, comm, region, year, timeslice, wyear)
         =e=
         pSupAvaLo(sup, comm, region, year, timeslice)
         * prod(weather$mSupWeatherLo(weather, sup),
                pSupWeatherLo(weather, sup)
                * sum(regionp$mWeatherRegionAt(weather, region, regionp),
                  sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, regionp, year, timeslicepp))));

eqSupReserve(sup, comm, region)$mvSupReserve(sup, comm, region)..
         vSupReserve(sup, comm, region)
         =e=
         sum((year, timeslice)$mSupAva(sup, comm, region, year, timeslice),
             pPeriodLen(year) * pTimesliceWeight(year, timeslice)
             * sum(wyear$mWyearYear(wyear, year), pWyearWeight(wyear, year) * vSupOut(sup, comm, region, year, timeslice, wyear))
*              / pYearFraction(year)
         );

eqSupReserveUp(sup, comm, region)$mSupReserveUp(sup, comm, region)..
         vSupReserve(sup, comm, region) =l= pSupReserveUp(sup, comm, region);

eqSupReserveLo(sup, comm, region)$meqSupReserveLo(sup, comm, region)..
         vSupReserve(sup, comm, region) =g= pSupReserveLo(sup, comm, region);

* SupReserve fixed (lo = up)
eqSupReserveFx(sup, comm, region)$meqSupReserveFx(sup, comm, region)..
         vSupReserve(sup, comm, region) =e= pSupReserveLo(sup, comm, region);

eqSupCost(sup, region, year)$mvSupCost(sup, region, year)..
         vSupCost(sup, region, year)
         =e=
         sum((comm, timeslice)$mSupAva(sup, comm, region, year, timeslice),
             pSupCost(sup, comm, region, year, timeslice)
             * pTimesliceWeight(year, timeslice)
             * sum(wyear$mWyearYear(wyear, year), pWyearWeight(wyear, year) * vSupOut(sup, comm, region, year, timeslice, wyear)));

**************************************
** Demand
**************************************
Equation
eqDemInp(comm, region, year, timeslice, wyear)  Demand equation
;

eqDemInp(comm, region, year, timeslice, wyear)$(mvDemInp(comm, region, year, timeslice) and mWyearYear(wyear, year))..
         vDemInp(comm, region, year, timeslice, wyear)
         =e=
         sum(dem$mDemComm(dem, comm),
             pDemand(dem, comm, region, year, timeslice)
             * pDemScale(dem, region, year)
             * prod(weather$mDemWeather(weather, dem),
                    pDemWeather(weather, dem)
                    * sum(regionp$mWeatherRegionAt(weather, region, regionp),
                      sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, regionp, year, timeslicepp)))));

********************************************************************************
** Emission & Aggregating commodity equation
********************************************************************************
Equation
eqAggOutTot(comm, region, year, timeslice, wyear)         Aggregating-commodity output (weighted)
eqEmsFuelTot(comm, region, year, timeslice, wyear)        Total emissions from commodity consumption (weighted)
;

eqAggOutTot(comm, region, year, timeslice, wyear)$(mAggOut(comm, region, year, timeslice) and mWyearYear(wyear, year))..
         vAggOutTot(comm, region, year, timeslice, wyear)
         =e=
         sum(commp$mAggregateFactor(comm, commp),
             pAggregateFactor(comm, commp)
             * sum(timeslicep$(mvOutTot(comm, region, year, timeslicep)
                           and
                           mTimesliceParentChildE(timeslice, timeslicep)
                           and mCommTimeslice(commp, timeslicep)
                           ),
                    pTimesliceAgg(year, timeslice, timeslicep) *
                    vOutTot(commp, region, year, timeslicep, wyear)$mvOutTot(commp, region, year, timeslicep)
                    )
            );

eqEmsFuelTot(comm, region, year, timeslice, wyear)$(mEmsFuelTot(comm, region, year, timeslice) and mWyearYear(wyear, year))..
     vEmsFuelTot(comm, region, year, timeslice, wyear)
         =e=
         sum(commp$(pEmissionFactor(comm, commp) > 0),
             pEmissionFactor(comm, commp)
             * sum(tech$mTechInpComm(tech, commp),
                   pTechEmisComm(tech, commp)
                   * sum(timeslicep$mCommTimesliceOrParent(comm, timeslice, timeslicep),
                         pTimesliceAgg(year, timeslice, timeslicep) *
                         vTechInp(tech, commp, region, year, timeslicep, wyear)$mTechEmsFuel(
                                  tech, comm, commp, region, year, timeslicep)
                         )
                  )
           );
*          ) * pTimesliceWeight(year, timeslice);

********************************************************************************
** Storage
********************************************************************************
********************************************************************************
*** Input & Output
********************************************************************************
Equations
* [rename] eqStorageStore -> eqStorageLevel, vStorageStore -> vStorageLevel
* (with mvStorageStore/meqStorageStore following) 2026-08-19. The level is a
* STATE, not a flow -- summing it over timeslices is meaningless -- and the old
* name read as a verb. The rename was already flagged here before it was made.
* eqStorageLevelPS / eqStorageLevelFY were placeholders for splitting the
* parent-timeslice and full-year storage cycles into separate equations. That
* split never happened: the choice lives entirely in meqStorageLevel, which
* picks mTimesliceNext or mTimesliceFYearNext per storage (see @fullYear).
eqStorageLevel(stg, comm, region, year, timeslicep, timeslice, wyear)  Storage level
eqStorageAfLo(stg, comm, region, year, timeslice, wyear)   Storage availability factor lower
eqStorageAfFx(stg, comm, region, year, timeslice, wyear)   Storage availability factor lower fixed
eqStorageAfUp(stg, comm, region, year, timeslice, wyear)   Storage availability factor upper
eqStorageTarget(stg, tier, comm, region, year, timeslice, wyear) Storage level target (soft floor)
* [rename] eqStorageClear -> eqStorageOutLevel 2026-08-19. "Clear" said nothing;
* the equation bounds vStorageOut by the level available. It takes no Lo/Up
* suffix because that marks a PAIRED bound (a .lo and .up from one parameter) --
* cf. eqTradeCapFlow, eqTechRetUp/Lo. There is no "discharge at least the
* level". The dead eqStorageClean placeholder alongside it is removed.
eqStorageOutLevel(stg, comm, region, year, timeslice, wyear)  Storage output limited by the level
eqStorageAInp(stg, comm, region, year, timeslice, wyear)   Storage aux-commodity input
eqStorageAOut(stg, comm, region, year, timeslice, wyear)   Storage aux-commodity output
eqStorageInpUp(stg, comm, region, year, timeslice, wyear)  Storage input upper constraint
eqStorageInpLo(stg, comm, region, year, timeslice, wyear)  Storage input lower constraint
eqStorageInpFx(stg, comm, region, year, timeslice, wyear)  Storage input lower constraint fixed
eqStorageOutUp(stg, comm, region, year, timeslice, wyear)  Storage output upper constraint
eqStorageOutLo(stg, comm, region, year, timeslice, wyear)  Storage output lower constraint
eqStorageOutFx(stg, comm, region, year, timeslice, wyear)  Storage output lower constraint fixed
;

* Aux flow at the AUX COMMODITY's slice, as eqTechAInp: the part-capacity
* terms are per-YEAR (x pTimesliceShare), the flows (level, charge, discharge)
* are summed over the storage's own child slices with pTimesliceAgg. Each flow
* follows its OWN role's commodity set; the capacity terms sit outside the sums.
eqStorageAInp(stg, comm, region, year, timeslice, wyear)$(meqStorageAInp(stg, comm, region, year, timeslice) and mWyearYear(wyear, year))..
  vStorageAInp(stg, comm, region, year, timeslice, wyear)$mvStorageAInp(stg, comm, region, year, timeslice)
* A process COARSER than this aux commodity draws/emits it in every finer cell
* beneath its own: the variables live there, the equation and its coefficients
* here. The sum is empty for every process at its commodity's level.
  + sum(regionp$(mStorageProcAggRegion(stg, comm, region, regionp) and
                 mvStorageAInp(stg, comm, regionp, year, timeslice)),
        vStorageAInp(stg, comm, regionp, year, timeslice, wyear)) =e=
  pTimesliceShare(timeslice) * (
    (pStorageOutCap2AInp(stg, comm, region, year, timeslice)
       * vStorageOutCap(stg, region, year)
    )$mStorageOutCap2AInp(stg, comm, region, year, timeslice)
    +
    (pStorageOutNCap2AInp(stg, comm, region, year, timeslice)
       * vStorageOutNewCap(stg, region, year)
    )$mStorageOutNCap2AInp(stg, comm, region, year, timeslice)
    +
    (pStorageInpCap2AInp(stg, comm, region, year, timeslice)
       * vStorageInpCap(stg, region, year)
    )$mStorageInpCap2AInp(stg, comm, region, year, timeslice)
    +
    (pStorageInpNCap2AInp(stg, comm, region, year, timeslice)
       * vStorageInpNewCap(stg, region, year)
    )$mStorageInpNCap2AInp(stg, comm, region, year, timeslice)
    +
    (pStorageStgCap2AInp(stg, comm, region, year, timeslice)
       * vStorageStgCap(stg, region, year)
    )$mStorageStgCap2AInp(stg, comm, region, year, timeslice)
    +
    (pStorageStgNCap2AInp(stg, comm, region, year, timeslice)
       * vStorageStgNewCap(stg, region, year)
    )$mStorageStgNCap2AInp(stg, comm, region, year, timeslice)
    +
    (pStoragePho2AInp(stg, comm, region, year, timeslice)
       * vStoragePhaseOut(stg, region, year)$mvStoragePhaseOut(stg, region, year)
    )$mStoragePho2AInp(stg, comm, region, year, timeslice)
    +
    (pStorageRet2AInp(stg, comm, region, year, timeslice)
       * ( vStorageOutRetiredStock(stg, region, year)$mvStorageRetiredStock(stg, region, year)
         + sum(yearp$mvStorageRetiredNewCap(stg, region, yearp, year),
               vStorageOutRetiredNewCap(stg, region, yearp, year)) )
    )$mStorageRet2AInp(stg, comm, region, year, timeslice)
  ) +
  sum(timeslicep$mCommTimesliceOrParent(comm, timeslice, timeslicep),
      pTimesliceAgg(year, timeslice, timeslicep) * (
      sum(commp$mStorageStgComm(stg, commp),
          (pStorageStg2AInp(stg, comm, region, year, timeslicep)
           * vStorageLevel(stg, commp, region, year, timeslicep, wyear)
          )$mStorageStg2AInp(stg, comm, region, year, timeslicep))
      + sum(commp$mStorageInpComm(stg, commp),
          (pStorageCinp2AInp(stg, comm, region, year, timeslicep)
           * vStorageInp(stg, commp, region, year, timeslicep, wyear)
          )$mStorageCinp2AInp(stg, comm, region, year, timeslicep))
      + sum(commp$mStorageOutComm(stg, commp),
          (pStorageCout2AInp(stg, comm, region, year, timeslicep)
           * vStorageOut(stg, commp, region, year, timeslicep, wyear)
          )$mStorageCout2AInp(stg, comm, region, year, timeslicep))));

* Aux flow at the AUX COMMODITY's slice, as eqTechAInp: the part-capacity
* terms are per-YEAR (x pTimesliceShare), the flows (level, charge, discharge)
* are summed over the storage's own child slices with pTimesliceAgg. Each flow
* follows its OWN role's commodity set; the capacity terms sit outside the sums.
eqStorageAOut(stg, comm, region, year, timeslice, wyear)$(meqStorageAOut(stg, comm, region, year, timeslice) and mWyearYear(wyear, year))..
  vStorageAOut(stg, comm, region, year, timeslice, wyear)$mvStorageAOut(stg, comm, region, year, timeslice)
* A process COARSER than this aux commodity draws/emits it in every finer cell
* beneath its own: the variables live there, the equation and its coefficients
* here. The sum is empty for every process at its commodity's level.
  + sum(regionp$(mStorageProcAggRegion(stg, comm, region, regionp) and
                 mvStorageAOut(stg, comm, regionp, year, timeslice)),
        vStorageAOut(stg, comm, regionp, year, timeslice, wyear)) =e=
  pTimesliceShare(timeslice) * (
    (pStorageOutCap2AOut(stg, comm, region, year, timeslice)
       * vStorageOutCap(stg, region, year)
    )$mStorageOutCap2AOut(stg, comm, region, year, timeslice)
    +
    (pStorageOutNCap2AOut(stg, comm, region, year, timeslice)
       * vStorageOutNewCap(stg, region, year)
    )$mStorageOutNCap2AOut(stg, comm, region, year, timeslice)
    +
    (pStorageInpCap2AOut(stg, comm, region, year, timeslice)
       * vStorageInpCap(stg, region, year)
    )$mStorageInpCap2AOut(stg, comm, region, year, timeslice)
    +
    (pStorageInpNCap2AOut(stg, comm, region, year, timeslice)
       * vStorageInpNewCap(stg, region, year)
    )$mStorageInpNCap2AOut(stg, comm, region, year, timeslice)
    +
    (pStorageStgCap2AOut(stg, comm, region, year, timeslice)
       * vStorageStgCap(stg, region, year)
    )$mStorageStgCap2AOut(stg, comm, region, year, timeslice)
    +
    (pStorageStgNCap2AOut(stg, comm, region, year, timeslice)
       * vStorageStgNewCap(stg, region, year)
    )$mStorageStgNCap2AOut(stg, comm, region, year, timeslice)
    +
    (pStoragePho2AOut(stg, comm, region, year, timeslice)
       * vStoragePhaseOut(stg, region, year)$mvStoragePhaseOut(stg, region, year)
    )$mStoragePho2AOut(stg, comm, region, year, timeslice)
    +
    (pStorageRet2AOut(stg, comm, region, year, timeslice)
       * ( vStorageOutRetiredStock(stg, region, year)$mvStorageRetiredStock(stg, region, year)
         + sum(yearp$mvStorageRetiredNewCap(stg, region, yearp, year),
               vStorageOutRetiredNewCap(stg, region, yearp, year)) )
    )$mStorageRet2AOut(stg, comm, region, year, timeslice)
  ) +
  sum(timeslicep$mCommTimesliceOrParent(comm, timeslice, timeslicep),
      pTimesliceAgg(year, timeslice, timeslicep) * (
      sum(commp$mStorageStgComm(stg, commp),
          (pStorageStg2AOut(stg, comm, region, year, timeslicep)
           * vStorageLevel(stg, commp, region, year, timeslicep, wyear)
          )$mStorageStg2AOut(stg, comm, region, year, timeslicep))
      + sum(commp$mStorageInpComm(stg, commp),
          (pStorageCinp2AOut(stg, comm, region, year, timeslicep)
           * vStorageInp(stg, commp, region, year, timeslicep, wyear)
          )$mStorageCinp2AOut(stg, comm, region, year, timeslicep))
      + sum(commp$mStorageOutComm(stg, commp),
          (pStorageCout2AOut(stg, comm, region, year, timeslicep)
           * vStorageOut(stg, commp, region, year, timeslicep, wyear)
          )$mStorageCout2AOut(stg, comm, region, year, timeslicep))));

* timeslicep == timeslice[-1]
eqStorageLevel(stg, comm, region, year, timeslicep, timeslice, wyear)$(meqStorageLevel(stg, comm, region, year, timeslicep, timeslice) and mWyearYear(wyear, year))..
  vStorageLevel(stg, comm, region, year, timeslice, wyear)
  =e=
  pStorageStartLevel(stg, comm, region, year, timeslice)
  + (pStorageNCap2Stg(stg, comm, region, year, timeslice)
     * vStorageStgNewCap(stg, region, year)
    )$mStorageStgNew(stg, region, year)
  +
*  sum(timeslicep$(mCommTimeslice(comm, timeslicep) and mTimesliceNext(timeslicep, timeslice)),
* [multi-commodity] the level is kept in `comm`, but what fills and empties it
* need not be the same thing (ELC in, H2 held, ELC out). Each side sums over its
* OWN role's commodities, and inpeff/outeff become cross-commodity conversion
* factors. With one commodity all three sets coincide, each sum has a single term
* and this is the previous equation exactly.
  sum(commp$mvStorageInp(stg, commp, region, year, timeslicep),
      (pStorageInpEff(stg, commp, region, year, timeslicep)
               * prod(weather$mStorageWeatherInpEff(weather, stg), pStorageWeatherInpEff(weather, stg)
                  * sum(region2$mWeatherRegionAt(weather, region, region2),
                        sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslicep), pWeather(weather, wyear, region2, year, timeslicepp)))))
      * vStorageInp(stg, commp, region, year, timeslicep, wyear))
* a storage COARSER than its charging commodity draws it at the regions beneath
* its own; the efficiency is read at the FINE region with its own variable
  + sum((commp, regionp)$mStorageProcAggRegion(stg, commp, region, regionp),
        (pStorageInpEff(stg, commp, region, year, timeslicep)
               * prod(weather$mStorageWeatherInpEff(weather, stg), pStorageWeatherInpEff(weather, stg)
                  * sum(region2$mWeatherRegionAt(weather, region, region2),
                        sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslicep), pWeather(weather, wyear, region2, year, timeslicepp)))))
        * vStorageInp(stg, commp, regionp, year, timeslicep, wyear))
  + ((pStorageStgEff(stg, comm, region, year, timeslice)
               * prod(weather$mStorageWeatherStgEff(weather, stg), pStorageWeatherStgEff(weather, stg)
                  * sum(region2$mWeatherRegionAt(weather, region, region2),
                        sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, region2, year, timeslicepp))))) ** pTimesliceShare(timeslice))
    * vStorageLevel(stg, comm, region, year, timeslicep, wyear)
  - sum(commp$mvStorageOut(stg, commp, region, year, timeslicep),
        vStorageOut(stg, commp, region, year, timeslicep, wyear)
        / (pStorageOutEff(stg, commp, region, year, timeslicep)
               * prod(weather$mStorageWeatherOutEff(weather, stg), pStorageWeatherOutEff(weather, stg)
                  * sum(region2$mWeatherRegionAt(weather, region, region2),
                        sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslicep), pWeather(weather, wyear, region2, year, timeslicepp))))))
*        )
;

eqStorageAfLo(stg, comm, region, year, timeslice, wyear)$(meqStorageAfLo(stg, comm, region, year, timeslice) and mWyearYear(wyear, year))..
    vStorageLevel(stg, comm, region, year, timeslice, wyear)
    =g=
    pStorageAfLo(stg, region, year, timeslice) *
      (vStorageStgCap(stg, region, year)$mStorageStgCap(stg, region, year))
      * prod(weather$mStorageWeatherAfLo(weather, stg),
             pStorageWeatherAfLo(weather, stg)
             * sum(regionp$mWeatherRegionAt(weather, region, regionp),
                  sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, regionp, year, timeslicepp))));

* StorageAf fixed (lo = up)
eqStorageAfFx(stg, comm, region, year, timeslice, wyear)$(meqStorageAfFx(stg, comm, region, year, timeslice) and mWyearYear(wyear, year))..
    vStorageLevel(stg, comm, region, year, timeslice, wyear)
    =e=
    pStorageAfLo(stg, region, year, timeslice) *
      (vStorageStgCap(stg, region, year)$mStorageStgCap(stg, region, year))
      * prod(weather$mStorageWeatherAfLo(weather, stg),
             pStorageWeatherAfLo(weather, stg)
             * sum(regionp$mWeatherRegionAt(weather, region, regionp),
                  sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, regionp, year, timeslicepp))));

eqStorageAfUp(stg, comm, region, year, timeslice, wyear)$(meqStorageAfUp(stg, comm, region, year, timeslice) and mWyearYear(wyear, year))..
    vStorageLevel(stg, comm, region, year, timeslice, wyear)
    =l=
    pStorageAfUp(stg, region, year, timeslice) *
      (vStorageStgCap(stg, region, year)$mStorageStgCap(stg, region, year))
      * prod(weather$mStorageWeatherAfUp(weather, stg),
             pStorageWeatherAfUp(weather, stg)
             * sum(regionp$mWeatherRegionAt(weather, region, regionp),
                  sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, regionp, year, timeslicepp))));

* Soft floor, one row per tier: the level may fall below each tier's target and
* each shortfall is priced in eqStorageShortCost, so the tier prices stack. Same
* capacity term as eqStorageAfLo, no weather factor.
eqStorageTarget(stg, tier, comm, region, year, timeslice, wyear)$(meqStorageTarget(stg, tier, comm, region, year, timeslice) and mWyearYear(wyear, year))..
    vStorageLevel(stg, comm, region, year, timeslice, wyear)
    + vStorageShort(stg, tier, comm, region, year, timeslice, wyear)
    =g=
    pStorageTarget(stg, tier, region, year, timeslice) *
      (vStorageStgCap(stg, region, year)$mStorageStgCap(stg, region, year));

* Draw only from what was ALREADY stored. This is stricter than the level's own
* non-negativity, which would also permit discharging energy charged in the SAME
* timeslice (pass-through) and would carry the decay factor; this does neither.
eqStorageOutLevel(stg, comm, region, year, timeslice, wyear)$(mvStorageLevel(stg, comm, region, year, timeslice) and mWyearYear(wyear, year))..
  sum(commp$mvStorageOut(stg, commp, region, year, timeslice),
      vStorageOut(stg, commp, region, year, timeslice, wyear)
      / (pStorageOutEff(stg, commp, region, year, timeslice)
               * prod(weather$mStorageWeatherOutEff(weather, stg), pStorageWeatherOutEff(weather, stg)
                  * sum(region2$mWeatherRegionAt(weather, region, region2),
                        sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, region2, year, timeslicepp))))))
*   * pStorageDuration(stg)
   =l=
   vStorageLevel(stg, comm, region, year, timeslice, wyear);

* Input constraints
eqStorageInpUp(stg, comm, region, year, timeslice, wyear)$(meqStorageInpUp(stg, comm, region, year, timeslice) and mWyearYear(wyear, year))..
  vStorageInp(stg, comm, region, year, timeslice, wyear) =l=
*    pStorageDuration(stg) *
    (vStorageInpCap(stg, region, year)$mStorageInpCap(stg, region, year)
     + (pStorageInp2outUp(stg, region, year)
        * vStorageOutCap(stg, region, year)
       )$mStorageNoInpCap(stg, region, year))
*   [rate] capacity is per HOUR, not per timeslice -- see pStorageInpCap2act
    * pStorageInpCap2act(stg) * pTimesliceShare(timeslice)
    * pStorageInpAfUp(stg, comm, region, year, timeslice)
*         * pTimesliceShare(timeslice) *
    * prod(weather$mStorageWeatherInpAfUp(weather, stg),
           pStorageWeatherInpAfUp(weather, stg)
           * sum(regionp$mWeatherRegionAt(weather, region, regionp),
                  sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, regionp, year, timeslicepp))));

eqStorageInpLo(stg, comm, region, year, timeslice, wyear)$(meqStorageInpLo(stg, comm, region, year, timeslice) and mWyearYear(wyear, year))..
  vStorageInp(stg, comm, region, year, timeslice, wyear) =g=
*    pStorageDuration(stg) *
    (vStorageInpCap(stg, region, year)$mStorageInpCap(stg, region, year)
     + (pStorageInp2outLo(stg, region, year)
        * vStorageOutCap(stg, region, year)
       )$mStorageNoInpCap(stg, region, year))
*   [rate] capacity is per HOUR, not per timeslice -- see pStorageInpCap2act
    * pStorageInpCap2act(stg) * pTimesliceShare(timeslice)
    * pStorageInpAfLo(stg, comm, region, year, timeslice)
*    * pTimesliceShare(timeslice)
    * prod(weather$mStorageWeatherInpAfLo(weather, stg),
           pStorageWeatherInpAfLo(weather, stg)
           * sum(regionp$mWeatherRegionAt(weather, region, regionp),
                  sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, regionp, year, timeslicepp))));

* StorageInp fixed (lo = up)
eqStorageInpFx(stg, comm, region, year, timeslice, wyear)$(meqStorageInpFx(stg, comm, region, year, timeslice) and mWyearYear(wyear, year))..
  vStorageInp(stg, comm, region, year, timeslice, wyear) =e=
*    pStorageDuration(stg) *
    (vStorageInpCap(stg, region, year)$mStorageInpCap(stg, region, year)
     + (pStorageInp2outLo(stg, region, year)
        * vStorageOutCap(stg, region, year)
       )$mStorageNoInpCap(stg, region, year))
*   [rate] capacity is per HOUR, not per timeslice -- see pStorageInpCap2act
    * pStorageInpCap2act(stg) * pTimesliceShare(timeslice)
    * pStorageInpAfLo(stg, comm, region, year, timeslice)
*    * pTimesliceShare(timeslice)
    * prod(weather$mStorageWeatherInpAfLo(weather, stg),
           pStorageWeatherInpAfLo(weather, stg)
           * sum(regionp$mWeatherRegionAt(weather, region, regionp),
                  sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, regionp, year, timeslicepp))));

* Output constraints
eqStorageOutUp(stg, comm, region, year, timeslice, wyear)$(meqStorageOutUp(stg, comm, region, year, timeslice) and mWyearYear(wyear, year))..
  vStorageOut(stg, comm, region, year, timeslice, wyear) =l=
*    pStorageDuration(stg) *
    vStorageOutCap(stg, region, year)
    * pStorageOutCap2act(stg) * pTimesliceShare(timeslice)
    * pStorageOutAfUp(stg, comm, region, year, timeslice)
    * prod(weather$mStorageWeatherOutAfUp(weather, stg),
           pStorageWeatherOutAfUp(weather, stg)
           * sum(regionp$mWeatherRegionAt(weather, region, regionp),
                  sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, regionp, year, timeslicepp))));

eqStorageOutLo(stg, comm, region, year, timeslice, wyear)$(meqStorageOutLo(stg, comm, region, year, timeslice) and mWyearYear(wyear, year))..
  vStorageOut(stg, comm, region, year, timeslice, wyear)  =g=
*    pStorageDuration(stg) *
    vStorageOutCap(stg, region, year)
    * pStorageOutCap2act(stg) * pTimesliceShare(timeslice)
    * pStorageOutAfLo(stg, comm, region, year, timeslice)
    * prod(weather$mStorageWeatherOutAfLo(weather, stg),
           pStorageWeatherOutAfLo(weather, stg)
           * sum(regionp$mWeatherRegionAt(weather, region, regionp),
                  sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, regionp, year, timeslicepp))));

* StorageOut fixed (lo = up)
eqStorageOutFx(stg, comm, region, year, timeslice, wyear)$(meqStorageOutFx(stg, comm, region, year, timeslice) and mWyearYear(wyear, year))..
  vStorageOut(stg, comm, region, year, timeslice, wyear)  =e=
*    pStorageDuration(stg) *
    vStorageOutCap(stg, region, year)
    * pStorageOutCap2act(stg) * pTimesliceShare(timeslice)
    * pStorageOutAfLo(stg, comm, region, year, timeslice)
    * prod(weather$mStorageWeatherOutAfLo(weather, stg),
           pStorageWeatherOutAfLo(weather, stg)
           * sum(regionp$mWeatherRegionAt(weather, region, regionp),
                  sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, regionp, year, timeslicepp))));

********************************************************************************
*** Capacity and costs for storage
********************************************************************************
Equation
* Capacity equations
eqStorageOutCap(stg, region, year)       Storage capacity
eqStorageInpCap(stg, region, year)      Storage charging capacity accounting
eqStorageInpCapLo(stg, region, year)    Storage charging capacity lower bound
eqStorageInpCapFx(stg, region, year)    Storage charging capacity fixed
eqStorageInpCapUp(stg, region, year)    Storage charging capacity upper bound
eqStorageInpNewCapLo(stg, region, year) Storage new charging capacity lower bound
eqStorageInpNewCapFx(stg, region, year) Storage new charging capacity fixed
eqStorageInpNewCapUp(stg, region, year) Storage new charging capacity upper bound
eqStorageInp2outLo(stg, region, year)   Storage charge-to-discharge ratio lower bound
eqStorageInp2outFx(stg, region, year)   Storage charge-to-discharge ratio fixed
eqStorageInp2outUp(stg, region, year)   Storage charge-to-discharge ratio upper bound
eqStorageInp2stgLo(stg, region, year)   Storage charging C-rate lower bound
eqStorageInp2stgFx(stg, region, year)   Storage charging C-rate fixed
eqStorageInp2stgUp(stg, region, year)   Storage charging C-rate upper bound
eqStorageStgCap(stg, region, year)      Storage energy capacity accounting
eqStorageStgCapLo(stg, region, year)    Storage energy capacity lower bound
eqStorageStgCapFx(stg, region, year)    Storage energy capacity fixed
eqStorageStgCapUp(stg, region, year)    Storage energy capacity upper bound
eqStorageStgNewCapLo(stg, region, year) Storage new energy capacity lower bound
eqStorageStgNewCapFx(stg, region, year) Storage new energy capacity fixed
eqStorageStgNewCapUp(stg, region, year) Storage new energy capacity upper bound
eqStorageDurationLo(stg, region, year)  Storage energy-to-power ratio lower bound
eqStorageDurationFx(stg, region, year)  Storage energy-to-power ratio fixed
eqStorageDurationUp(stg, region, year)  Storage energy-to-power ratio upper bound
eqStorageOutCapLo(stg, region, year)     Storage capacity lower bound
eqStorageOutCapFx(stg, region, year)     Storage capacity fixed
eqStorageOutCapUp(stg, region, year)     Storage capacity upper bound
eqStorageOutNewCapLo(stg, region, year)  Storage new capacity lower bound
eqStorageOutNewCapFx(stg, region, year)  Storage new capacity fixed
eqStorageOutNewCapUp(stg, region, year)  Storage new capacity upper bound
* Investment equation
eqStorageInv(stg, region, year)       Storage overnight investment costs
eqStorageEac(stg, region, year)       Storage equivalent annual cost
* Aggregated annual costs
* eqStorageCost(stg, region, year)      Storage total costs
eqStorageFixom(stg, region, year)     Storage fixed costs
eqStorageVarom(stg, region, year)    Storage variable costs
eqStorageShortCost(stg, region, year)    Storage level shortfall costs
* Constrain capacity
;

* Capacity equation
eqStorageOutCap(stg, region, year)$mStorageOutCap(stg, region, year)..
         vStorageOutCap(stg, region, year)
         =e=
         vStorageOutStockCap(stg, region, year) +
         sum(yearp$(ordYear(year) >= ordYear(yearp)
                    and
                    (mStorageOlifeInf(stg, region)
                      or
                     ordYear(year) < pStorageOlife(stg, region) + ordYear(yearp)
                     )
                    and
                     mStorageOutNew(stg, region, yearp)
                 ),
                 pPeriodLen(yearp) * vStorageOutNewCap(stg, region, yearp)
                 - sum(yeare$(mvStorageRetiredNewCap(stg, region, yearp, yeare)
                              and ordYear(year) >= ordYear(yeare)),
                       vStorageOutRetiredNewCap(stg, region, yearp, yeare)
                       * pPeriodLen(yeare))
         )
* a base storage: the weighted capacity of its variants
         + sum(stgp$(mStorageVariant(stg, stgp) and mStorageOutCap(stgp, region, year)),
               pStorageVariantWeight(stgp) * vStorageOutCap(stgp, region, year));

* [2c] The CHARGING side has its own capacity, in power, rated independently
* of the discharger. Where the charging part carries no data this block emits
* nothing and the input bounds inline inp2out * output capacity instead.
eqStorageInpCap(stg, region, year)$mStorageInpCap(stg, region, year)..
  vStorageInpCap(stg, region, year)
  =e=
  vStorageInpStockCap(stg, region, year) + sum(yearp$(ordYear(year) >= ordYear(yearp)
        and (mStorageOlifeInf(stg, region)
             or ordYear(year) < pStorageOlife(stg, region) + ordYear(yearp))
        and mStorageInpNew(stg, region, yearp)),
      pPeriodLen(yearp) * vStorageInpNewCap(stg, region, yearp)
        - sum(yeare$(mvStorageRetiredNewCap(stg, region, yearp, yeare)
                    and ordYear(year) >= ordYear(yeare)),
              vStorageInpRetiredNewCap(stg, region, yearp, yeare)
              * pPeriodLen(yeare)))
* a base storage: the weighted capacity of its variants
         + sum(stgp$(mStorageVariant(stg, stgp) and mStorageInpCap(stgp, region, year)),
               pStorageVariantWeight(stgp) * vStorageInpCap(stgp, region, year));

eqStorageInpCapLo(stg, region, year)$mStorageInpCapLo(stg, region, year)..
  vStorageInpCap(stg, region, year) =g= pStorageInpCapLo(stg, region, year);

* StorageInpCap fixed (lo = up)
eqStorageInpCapFx(stg, region, year)$mStorageInpCapFx(stg, region, year)..
  vStorageInpCap(stg, region, year) =e= pStorageInpCapLo(stg, region, year);

eqStorageInpCapUp(stg, region, year)$mStorageInpCapUp(stg, region, year)..
  vStorageInpCap(stg, region, year) =l= pStorageInpCapUp(stg, region, year);

eqStorageInpNewCapLo(stg, region, year)$mStorageInpNewCapLo(stg, region, year)..
  vStorageInpNewCap(stg, region, year) =g= pStorageInpNewCapLo(stg, region, year);

* StorageInpNewCap fixed (lo = up)
eqStorageInpNewCapFx(stg, region, year)$mStorageInpNewCapFx(stg, region, year)..
  vStorageInpNewCap(stg, region, year) =e= pStorageInpNewCapLo(stg, region, year);

eqStorageInpNewCapUp(stg, region, year)$mStorageInpNewCapUp(stg, region, year)..
  vStorageInpNewCap(stg, region, year) =l= pStorageInpNewCapUp(stg, region, year);

* The inp2out LINK: charging capacity per unit of discharging capacity.
eqStorageInp2outLo(stg, region, year)$mStorageInp2outLo(stg, region, year)..
  vStorageInpCap(stg, region, year) =g= pStorageInp2outLo(stg, region, year) * vStorageOutCap(stg, region, year);

* StorageInp2out fixed (lo = up)
eqStorageInp2outFx(stg, region, year)$mStorageInp2outFx(stg, region, year)..
  vStorageInpCap(stg, region, year) =e= pStorageInp2outLo(stg, region, year) * vStorageOutCap(stg, region, year);

eqStorageInp2outUp(stg, region, year)$mStorageInp2outUp(stg, region, year)..
  vStorageInpCap(stg, region, year) =l= pStorageInp2outUp(stg, region, year) * vStorageOutCap(stg, region, year);

* The inp2stg LINK (charging C-rate, 1 per hour): charging capacity per unit
* of storing (energy) capacity. No binding default -- emitted only where a
* finite bound is declared and both capacity variables exist.
eqStorageInp2stgLo(stg, region, year)$mStorageInp2stgLo(stg, region, year)..
  vStorageInpCap(stg, region, year) =g= pStorageInp2stgLo(stg, region, year) * vStorageStgCap(stg, region, year);

* StorageInp2stg fixed (lo = up)
eqStorageInp2stgFx(stg, region, year)$mStorageInp2stgFx(stg, region, year)..
  vStorageInpCap(stg, region, year) =e= pStorageInp2stgLo(stg, region, year) * vStorageStgCap(stg, region, year);

eqStorageInp2stgUp(stg, region, year)$mStorageInp2stgUp(stg, region, year)..
  vStorageInpCap(stg, region, year) =l= pStorageInp2stgUp(stg, region, year) * vStorageStgCap(stg, region, year);

* [2c] The STORING side's own capacity, in ENERGY. Emitted only where the
* storing part carries data; elsewhere the af bounds inline duration * power.
eqStorageStgCap(stg, region, year)$mStorageStgCap(stg, region, year)..
  vStorageStgCap(stg, region, year)
  =e=
  vStorageStgStockCap(stg, region, year) + sum(yearp$(ordYear(year) >= ordYear(yearp)
        and (mStorageOlifeInf(stg, region)
             or ordYear(year) < pStorageOlife(stg, region) + ordYear(yearp))
        and mStorageStgNew(stg, region, yearp)),
      pPeriodLen(yearp) * vStorageStgNewCap(stg, region, yearp)
        - sum(yeare$(mvStorageRetiredNewCap(stg, region, yearp, yeare)
                    and ordYear(year) >= ordYear(yeare)),
              vStorageStgRetiredNewCap(stg, region, yearp, yeare)
              * pPeriodLen(yeare)))
* a base storage: the weighted capacity of its variants
         + sum(stgp$(mStorageVariant(stg, stgp) and mStorageStgCap(stgp, region, year)),
               pStorageVariantWeight(stgp) * vStorageStgCap(stgp, region, year));

eqStorageStgCapLo(stg, region, year)$mStorageStgCapLo(stg, region, year)..
  vStorageStgCap(stg, region, year) =g= pStorageStgCapLo(stg, region, year);

* StorageStgCap fixed (lo = up)
eqStorageStgCapFx(stg, region, year)$mStorageStgCapFx(stg, region, year)..
  vStorageStgCap(stg, region, year) =e= pStorageStgCapLo(stg, region, year);

eqStorageStgCapUp(stg, region, year)$mStorageStgCapUp(stg, region, year)..
  vStorageStgCap(stg, region, year) =l= pStorageStgCapUp(stg, region, year);

eqStorageStgNewCapLo(stg, region, year)$mStorageStgNewCapLo(stg, region, year)..
  vStorageStgNewCap(stg, region, year) =g= pStorageStgNewCapLo(stg, region, year);

* StorageStgNewCap fixed (lo = up)
eqStorageStgNewCapFx(stg, region, year)$mStorageStgNewCapFx(stg, region, year)..
  vStorageStgNewCap(stg, region, year) =e= pStorageStgNewCapLo(stg, region, year);

eqStorageStgNewCapUp(stg, region, year)$mStorageStgNewCapUp(stg, region, year)..
  vStorageStgNewCap(stg, region, year) =l= pStorageStgNewCapUp(stg, region, year);

* The duration LINK, in hours. `.fx` collapses these two onto each other.
eqStorageDurationLo(stg, region, year)$mStorageDurationLo(stg, region, year)..
  vStorageStgCap(stg, region, year) =g= pStorageDurationLo(stg, region, year) * vStorageOutCap(stg, region, year);

* StorageDuration fixed (lo = up)
eqStorageDurationFx(stg, region, year)$mStorageDurationFx(stg, region, year)..
  vStorageStgCap(stg, region, year) =e= pStorageDurationLo(stg, region, year) * vStorageOutCap(stg, region, year);

eqStorageDurationUp(stg, region, year)$mStorageDurationUp(stg, region, year)..
  vStorageStgCap(stg, region, year) =l= pStorageDurationUp(stg, region, year) * vStorageOutCap(stg, region, year);

eqStorageOutCapLo(stg, region, year)$mStorageOutCapLo(stg, region, year)..
         vStorageOutCap(stg, region, year) =g= pStorageOutCapLo(stg, region, year);

* StorageOutCap fixed (lo = up)
eqStorageOutCapFx(stg, region, year)$mStorageOutCapFx(stg, region, year)..
         vStorageOutCap(stg, region, year) =e= pStorageOutCapLo(stg, region, year);

eqStorageOutCapUp(stg, region, year)$mStorageOutCapUp(stg, region, year)..
          vStorageOutCap(stg, region, year) =l= pStorageOutCapUp(stg, region, year);

eqStorageOutNewCapLo(stg, region, year)$mStorageOutNewCapLo(stg, region, year)..
          vStorageOutNewCap(stg, region, year) =g= pStorageOutNewCapLo(stg, region, year);

* StorageOutNewCap fixed (lo = up)
eqStorageOutNewCapFx(stg, region, year)$mStorageOutNewCapFx(stg, region, year)..
          vStorageOutNewCap(stg, region, year) =e= pStorageOutNewCapLo(stg, region, year);

eqStorageOutNewCapUp(stg, region, year)$mStorageOutNewCapUp(stg, region, year)..
          vStorageOutNewCap(stg, region, year) =l= pStorageOutNewCapUp(stg, region, year);

* Investment equation
eqStorageInv(stg, region, year)$mStorageNew(stg, region, year)..
         vStorageInv(stg, region, year)
         =e=
         (pStorageOutInvcost(stg, region, year) *
          vStorageOutNewCap(stg, region, year))$mStorageOutNew(stg, region, year)
*        [2c] the storing side's capital cost is per unit of ENERGY and rides on
*        the same investment variable; absent data, the term does not exist.
         + (pStorageStgInvcost(stg, region, year)
            * vStorageStgNewCap(stg, region, year)
           )$mStorageStgNew(stg, region, year)
         + (pStorageInpInvcost(stg, region, year)
            * vStorageInpNewCap(stg, region, year)
           )$mStorageInpNew(stg, region, year);

* EAC equation
* [eac-fix] vintaged new-capacity form active (pStorageOutEac applies to NEW capacity only)
eqStorageEac(stg, region, year)$mStorageEac(stg, region, year)..
         vStorageEac(stg, region, year)
         =e=
         sum(yearp$(mStorageNew(stg, region, yearp)
                    and ordYear(year) >= ordYear(yearp)
*                  [payback] see eqTechEac.
                    and (
                         (pStorageOutPayback(stg, region, yearp) > 0
                          and ordYear(year) < pStorageOutPayback(stg, region, yearp) + ordYear(yearp))
                         or
                         (pStorageOutPayback(stg, region, yearp) <= 0
                          and (mStorageOlifeInf(stg, region)
                               or ordYear(year) < pStorageOlife(stg, region) + ordYear(yearp)
                               )
                          )
                         )
*                  [eac-fix] the `pStorageOutInvcost <> 0` guard was REMOVED from the summation
*                  condition below. It dropped the annuity entirely when a user supplied
*                  `@invcost$eac` without `invcost` (pre-annuitised capex),
*                  so the storage was built for FREE -- silently, with an OPTIMAL solve.
*                  eqTechEac / eqTradeEac never carried it. pStorageOutEac defaults to 0, so a
*                  vintage with no capital cost now contributes a zero-coefficient term instead
*                  of being dropped from the sum.
                    ),
*           New-cap variables are annual build rates; pPeriodLen(yearp)
*           converts to the vintage's standing capacity (same accumulation
*           as the cap equations).
            pPeriodLen(yearp)
            * ((pStorageOutEac(stg, region, yearp)
             * vStorageOutNewCap(stg, region, yearp))$mStorageOutNew(stg, region, yearp)
             + (pStorageStgEac(stg, region, yearp)
                * vStorageStgNewCap(stg, region, yearp)
               )$mStorageStgNew(stg, region, yearp)
             + (pStorageInpEac(stg, region, yearp)
                * vStorageInpNewCap(stg, region, yearp)
               )$mStorageInpNew(stg, region, yearp))
         );
* [moved] * [eac-fix] simplified "EAC for existing capacity" form disa


* [moved] * Fixed and Variable O&M costs
* Storage fixed costs
*!!!eqStorageFixom(stg, region, year)$mStorageFixom(stg, region, year)..
eqStorageFixom(stg, region, year)$mStorageFixom(stg, region, year)..
         vStorageFixom(stg, region, year)
         =e=
         (pStorageOutFixom(stg, region, year) * vStorageOutCap(stg, region, year)
         )$mStorageOutCap(stg, region, year)
         + (pStorageStgFixom(stg, region, year)
            * vStorageStgCap(stg, region, year)
           )$mStorageStgFixom(stg, region, year)
         + (pStorageInpFixom(stg, region, year)
            * vStorageInpCap(stg, region, year)
           )$mStorageInpFixom(stg, region, year);

* Storage variable costs
eqStorageVarom(stg, region, year)$mStorageVarom(stg, region, year)..
          vStorageVarom(stg, region, year)
          =e=
          sum(comm$mStorageInpComm(stg, comm),
             sum(timeslice$mCommTimeslice(comm, timeslice),
                 pStorageCostInp(stg, region, year, timeslice)
                    * pTimesliceWeight(year, timeslice)
                    * sum(wyear$mWyearYear(wyear, year), pWyearWeight(wyear, year) * vStorageInp(stg, comm, region, year, timeslice, wyear))))
          + sum((comm, regionp)$mStorageProcAggRegion(stg, comm, region, regionp),
             sum(timeslice$mCommTimeslice(comm, timeslice),
                 pStorageCostInp(stg, region, year, timeslice)
                    * pTimesliceWeight(year, timeslice)
                    * sum(wyear$mWyearYear(wyear, year), pWyearWeight(wyear, year) * vStorageInp(stg, comm, regionp, year, timeslice, wyear))))
          + sum(comm$mStorageOutComm(stg, comm),
             sum(timeslice$mCommTimeslice(comm, timeslice),
                 pStorageCostOut(stg, region, year, timeslice)
                    * pTimesliceWeight(year, timeslice)
                    * sum(wyear$mWyearYear(wyear, year), pWyearWeight(wyear, year) * vStorageOut(stg, comm, region, year, timeslice, wyear))))
          + sum(comm$mStorageStgComm(stg, comm),
             sum(timeslice$mCommTimeslice(comm, timeslice),
                 pStorageCostStore(stg, region, year, timeslice)
                    * pTimesliceWeight(year, timeslice)
                    * sum(wyear$mWyearYear(wyear, year), pWyearWeight(wyear, year) * vStorageLevel(stg, comm, region, year, timeslice, wyear))
             )
         );

* Storage level shortfall costs (the price of the soft floor in eqStorageTarget)
eqStorageShortCost(stg, region, year)$mStorageShortCost(stg, region, year)..
          vStorageShortCost(stg, region, year)
          =e=
          sum(comm$mStorageStgComm(stg, comm),
             sum((tier, timeslice)$meqStorageTarget(stg, tier, comm, region, year, timeslice),
                 pStorageTargetCost(stg, tier, region, year, timeslice)
                    * pTimesliceWeight(year, timeslice)
                    * sum(wyear$mWyearYear(wyear, year), pWyearWeight(wyear, year) * vStorageShort(stg, tier, comm, region, year, timeslice, wyear))
             )
         );

********************************************************************************
** Interregional and ROW Trade equations
********************************************************************************
********************************************************************************
*** Trade Flows
********************************************************************************
equation
eqImportTot(comm, region, year, timeslice, wyear)             Import equation (Ir & ROW)
eqExportTot(comm, region, year, timeslice, wyear)             Export equation (Ir & ROW)
eqTradeFlowUp(trade, comm, region, region, year, timeslice, wyear)   Trade upper bound
eqTradeFlowLo(trade, comm, region, region, year, timeslice, wyear)   Trade lower bound
eqTradeFlowFx(trade, comm, region, region, year, timeslice, wyear)   Trade fixed
eqTradeIrAfUp(trade, comm, region, region, year, timeslice, wyear)   Trade upper bound relative to capacity
eqTradeIrAfLo(trade, comm, region, region, year, timeslice, wyear)   Trade lower bound relative to capacity
eqTradeIrAfFx(trade, comm, region, region, year, timeslice, wyear)   Trade fixed relative to capacity
eqTradeIrAfsUp(trade, region, region, year, timeslice, wyear)   Trade upper bound over a timeframe relative to capacity
eqTradeIrAfsLo(trade, region, region, year, timeslice, wyear)   Trade lower bound over a timeframe relative to capacity
eqTradeIrAfsFx(trade, region, region, year, timeslice, wyear)   Trade fixed over a timeframe relative to capacity
*eqCostTrade(region, year)                         Total trade costs
*eqCostRowTrade(region, year)                      Costs of trade with the Rest of the World (ROW)
* eqCostIrTrade(region, year)                       Costs of import
eqExportRowUp(expp, comm, region, year, timeslice, wyear)    Export to the ROW upper constraint
eqExportRowLo(expp, comm, region, year, timeslice, wyear)    Export to the ROW lower constraint
eqExportRowFx(expp, comm, region, year, timeslice, wyear)    Export to the ROW lower constraint fixed
eqExportRowCum(expp, comm)                 Cumulative export to the ROW
eqExportRowResUp(expp, comm)                      Cumulative export to the ROW upper constraint
eqExportRowCost(expp, region, year)               Export to the ROW costs equation
eqImportRowUp(imp, comm, region, year, timeslice, wyear)     Import from the ROW upper constraint
eqImportRowLo(imp, comm, region, year, timeslice, wyear)     Import of the ROW lower constraint
eqImportRowFx(imp, comm, region, year, timeslice, wyear)     Import of the ROW lower constraint fixed
eqImportRowCum(imp, comm)                 Cumulative import from the ROW
eqImportRowResUp(imp, comm)                       Cumulative import from the ROW upper constraint
eqImportRowCost(imp, region, year)                Import from the ROW costs equation
eqTradeCap(trade, year)                           Trade capacity
eqTradeCapLo(trade, year)                         Trade capacity lower bound
eqTradeCapFx(trade, year)                         Trade capacity fixed
eqTradeCapUp(trade, year)                         Trade capacity upper bound
eqTradeNewCapLo(trade, year)                      Trade new capacity lower bound
eqTradeNewCapFx(trade, year)                      Trade new capacity fixed
eqTradeNewCapUp(trade, year)                      Trade new capacity upper bound
eqTradeCapFlow(trade, comm, year, timeslice, wyear)          Trade capacity to activity
eqTradeInv(trade, region, year)                   Trade overnight investment costs
eqTradeEac(trade, region, year)                   Trade equivalent annual costs
eqTradeFixom(trade, region, year)                 Trade fixed costs
eqImportIrCost(trade, region, year)               Interregional trade import costs
eqExportIrCost(trade, region, year)               Interregional trade export costs
;

* [moved] * rewritten (dropped sum(timeslicep$mCommTimesliceOrParent..

eqImportTot(comm, dst, year, timeslice, wyear)$(mImport(comm, dst, year, timeslice) and mWyearYear(wyear, year))..
  vImportTot(comm, dst, year, timeslice, wyear) =e=
    sum(trade$mTradeComm(trade, comm),
      sum(src$mTradeRoutes(trade, src, dst),
          ((pTradeIrEff(trade, src, dst, year, timeslice)
               * prod(weather$mTradeWeatherIrEff(weather, trade, src, dst), pTradeWeatherIrEff(weather, trade, src, dst)
                  * sum(region2$mWeatherRegionAt(weather, src, region2),
                        sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, region2, year, timeslicepp)))))
           * vTradeIr(trade, comm, src, dst, year, timeslice, wyear)
          )$mvTradeIr(trade, comm, src, dst, year, timeslice)
      )
    )
*    ) * pTimesliceWeight(year, timeslice)
    +
    sum(imp$mImpComm(imp, comm),
          vImportRow(imp, comm, dst, year, timeslice, wyear)$mImportRow(imp, comm, dst, year, timeslice)
    );
*    ) * pTimesliceWeight(year, timeslice);

* [moved] * rewritten (dropped sum(timeslicep$mCommTimesliceOrParent..

eqExportTot(comm, src, year, timeslice, wyear)$(mExport(comm, src, year, timeslice) and mWyearYear(wyear, year))..

  vExportTot(comm, src, year, timeslice, wyear)
  =e=
  sum(trade$mTradeComm(trade, comm),
      sum(dst$mTradeRoutes(trade, src, dst),
          vTradeIr(trade, comm, src, dst, year, timeslice, wyear)$mvTradeIr(trade, comm, src, dst, year, timeslice)
      )
  )
*  ) * pTimesliceWeight(year, timeslice)
  +
  sum(expp$mExpComm(expp, comm),
      vExportRow(expp, comm, src, year, timeslice, wyear)$mExportRow(expp, comm, src, year, timeslice)
  );
*  ) * pTimesliceWeight(year, timeslice);

eqTradeFlowUp(trade, comm, src, dst, year, timeslice, wyear)$(meqTradeFlowUp(trade, comm, src, dst, year, timeslice) and mWyearYear(wyear, year))..
      vTradeIr(trade, comm, src, dst, year, timeslice, wyear) =l= pTradeIrUp(trade, src, dst, year, timeslice);

eqTradeFlowLo(trade, comm, src, dst, year, timeslice, wyear)$(meqTradeFlowLo(trade, comm, src, dst, year, timeslice) and mWyearYear(wyear, year))..
      vTradeIr(trade, comm, src, dst, year, timeslice, wyear) =g= pTradeIrLo(trade, src, dst, year, timeslice);

* TradeFlow fixed (lo = up)
eqTradeFlowFx(trade, comm, src, dst, year, timeslice, wyear)$(meqTradeFlowFx(trade, comm, src, dst, year, timeslice) and mWyearYear(wyear, year))..
      vTradeIr(trade, comm, src, dst, year, timeslice, wyear) =e= pTradeIrLo(trade, src, dst, year, timeslice);

* Relative flow bounds: a fraction of the object own capacity rather than an
* absolute quantity, so one trade object carrying several routes can rate each
* of them. Gated, hence absent unless af is declared.
eqTradeIrAfUp(trade, comm, src, dst, year, timeslice, wyear)$(meqTradeIrAfUp(trade, comm, src, dst, year, timeslice) and mWyearYear(wyear, year))..
      vTradeIr(trade, comm, src, dst, year, timeslice, wyear) =l= pTradeIrAfUp(trade, src, dst, year, timeslice) * pTradeCap2Act(trade) * vTradeCap(trade, year) * pTimesliceShare(timeslice) *
         prod(weather$mTradeWeatherAfUp(weather, trade, src, dst),
              pTradeWeatherAfUp(weather, trade, src, dst) *
              sum(regionp$mWeatherRegionAt(weather, src, regionp),
                  sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, regionp, year, timeslicepp))));

eqTradeIrAfLo(trade, comm, src, dst, year, timeslice, wyear)$(meqTradeIrAfLo(trade, comm, src, dst, year, timeslice) and mWyearYear(wyear, year))..
      vTradeIr(trade, comm, src, dst, year, timeslice, wyear) =g= pTradeIrAfLo(trade, src, dst, year, timeslice) * pTradeCap2Act(trade) * vTradeCap(trade, year) * pTimesliceShare(timeslice) *
         prod(weather$mTradeWeatherAfLo(weather, trade, src, dst),
              pTradeWeatherAfLo(weather, trade, src, dst) *
              sum(regionp$mWeatherRegionAt(weather, src, regionp),
                  sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, regionp, year, timeslicepp))));

* TradeIrAf fixed (lo = up)
eqTradeIrAfFx(trade, comm, src, dst, year, timeslice, wyear)$(meqTradeIrAfFx(trade, comm, src, dst, year, timeslice) and mWyearYear(wyear, year))..
      vTradeIr(trade, comm, src, dst, year, timeslice, wyear) =e= pTradeIrAfLo(trade, src, dst, year, timeslice) * pTradeCap2Act(trade) * vTradeCap(trade, year) * pTimesliceShare(timeslice) *
         prod(weather$mTradeWeatherAfLo(weather, trade, src, dst),
              pTradeWeatherAfLo(weather, trade, src, dst) *
              sum(regionp$mWeatherRegionAt(weather, src, regionp),
                  sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, regionp, year, timeslicepp))));

* TradeIrAfs: a route's flow over a timeframe, relative to capacity
eqTradeIrAfsUp(trade, src, dst, year, timeslice, wyear)$(meqTradeIrAfsUp(trade, src, dst, year, timeslice) and mWyearYear(wyear, year))..
      sum((comm, timeslicep)$(mTimesliceParentChildE(timeslice, timeslicep) and mvTradeIr(trade, comm, src, dst, year, timeslicep)),
         pTimesliceAgg(year, timeslice, timeslicep) * vTradeIr(trade, comm, src, dst, year, timeslicep, wyear))
      =l= pTradeIrAfsUp(trade, src, dst, year, timeslice) * pTradeCap2Act(trade) * vTradeCap(trade, year) * pTimesliceShare(timeslice) *
         prod(weather$mTradeWeatherAfsUp(weather, trade, src, dst),
              pTradeWeatherAfsUp(weather, trade, src, dst) *
              sum(regionp$mWeatherRegionAt(weather, src, regionp),
                  sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, regionp, year, timeslicepp))));

eqTradeIrAfsLo(trade, src, dst, year, timeslice, wyear)$(meqTradeIrAfsLo(trade, src, dst, year, timeslice) and mWyearYear(wyear, year))..
      sum((comm, timeslicep)$(mTimesliceParentChildE(timeslice, timeslicep) and mvTradeIr(trade, comm, src, dst, year, timeslicep)),
         pTimesliceAgg(year, timeslice, timeslicep) * vTradeIr(trade, comm, src, dst, year, timeslicep, wyear))
      =g= pTradeIrAfsLo(trade, src, dst, year, timeslice) * pTradeCap2Act(trade) * vTradeCap(trade, year) * pTimesliceShare(timeslice) *
         prod(weather$mTradeWeatherAfsLo(weather, trade, src, dst),
              pTradeWeatherAfsLo(weather, trade, src, dst) *
              sum(regionp$mWeatherRegionAt(weather, src, regionp),
                  sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, regionp, year, timeslicepp))));

eqTradeIrAfsFx(trade, src, dst, year, timeslice, wyear)$(meqTradeIrAfsFx(trade, src, dst, year, timeslice) and mWyearYear(wyear, year))..
      sum((comm, timeslicep)$(mTimesliceParentChildE(timeslice, timeslicep) and mvTradeIr(trade, comm, src, dst, year, timeslicep)),
         pTimesliceAgg(year, timeslice, timeslicep) * vTradeIr(trade, comm, src, dst, year, timeslicep, wyear))
      =e= pTradeIrAfsLo(trade, src, dst, year, timeslice) * pTradeCap2Act(trade) * vTradeCap(trade, year) * pTimesliceShare(timeslice) *
         prod(weather$mTradeWeatherAfsLo(weather, trade, src, dst),
              pTradeWeatherAfsLo(weather, trade, src, dst) *
              sum(regionp$mWeatherRegionAt(weather, src, regionp),
                  sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, regionp, year, timeslicepp))));

* [moved] eqCostTrade(region, year)$mvTradeCost(region, year)..

* Import (IR)
eqImportIrCost(trade, region, year)$mImportIrCost(trade, region, year)..
  vImportIrCost(trade, region, year)
  =e=
    sum((src)$mTradeRoutes(trade, src, region),
        sum(comm$mTradeComm(trade, comm),
            sum(timeslice$mTradeTimeslice(trade, timeslice),
                ((pTradeIrMarkup(trade, src, region, year, timeslice)
                  ) * sum(wyear$mWyearYear(wyear, year), pWyearWeight(wyear, year) * vTradeIr(trade, comm, src, region, year, timeslice, wyear)) * pTimesliceWeight(year, timeslice)
                )$mvTradeIr(trade, comm, src, region, year, timeslice)
            )
        )
    );

* Export (IR)
eqExportIrCost(trade, region, year)$mExportIrCost(trade, region, year)..
  vExportIrCost(trade, region, year)
  =e=
    sum((dst)$mTradeRoutes(trade, region, dst),
        sum(comm$mTradeComm(trade, comm),
            sum(timeslice$mTradeTimeslice(trade, timeslice),
                ((pTradeIrVarom(trade, region, dst, year, timeslice)
                  - pTradeIrMarkup(trade, region, dst, year, timeslice)
                  ) * sum(wyear$mWyearYear(wyear, year), pWyearWeight(wyear, year) * vTradeIr(trade, comm, region, dst, year, timeslice, wyear)) * pTimesliceWeight(year, timeslice)
                 )$mvTradeIr(trade, comm, region, dst, year, timeslice)
            )
        )
    );

eqExportRowUp(expp, comm, region, year, timeslice, wyear)$(mExportRowUp(expp, comm, region, year, timeslice) and mWyearYear(wyear, year))..
  vExportRow(expp, comm, region, year, timeslice, wyear)
  =l=
  pExportRowUp(expp, region, year, timeslice)
         * prod(weather$mExpWeatherUp(weather, expp),
                pExpWeatherUp(weather, expp)
                * sum(regionp$mWeatherRegionAt(weather, region, regionp),
                  sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, regionp, year, timeslicepp))));

eqExportRowLo(expp, comm, region, year, timeslice, wyear)$(meqExportRowLo(expp, comm, region, year, timeslice) and mWyearYear(wyear, year))..
  vExportRow(expp, comm, region, year, timeslice, wyear)
  =g=
  pExportRowLo(expp, region, year, timeslice)
         * prod(weather$mExpWeatherLo(weather, expp),
                pExpWeatherLo(weather, expp)
                * sum(regionp$mWeatherRegionAt(weather, region, regionp),
                  sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, regionp, year, timeslicepp))));

* ExportRow fixed (lo = up)
eqExportRowFx(expp, comm, region, year, timeslice, wyear)$(meqExportRowFx(expp, comm, region, year, timeslice) and mWyearYear(wyear, year))..
  vExportRow(expp, comm, region, year, timeslice, wyear)
  =e=
  pExportRowLo(expp, region, year, timeslice)
         * prod(weather$mExpWeatherLo(weather, expp),
                pExpWeatherLo(weather, expp)
                * sum(regionp$mWeatherRegionAt(weather, region, regionp),
                  sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, regionp, year, timeslicepp))));

eqExportRowCum(expp, comm)$mExpComm(expp, comm)..
  vExportRowCum(expp, comm)
  =e=
  sum((region, year, timeslice)$mExportRow(expp, comm, region, year, timeslice),
      pPeriodLen(year) * pTimesliceWeight(year, timeslice)
      * sum(wyear$mWyearYear(wyear, year), pWyearWeight(wyear, year) * vExportRow(expp, comm, region, year, timeslice, wyear))
  );

eqExportRowResUp(expp, comm)$mExportRowCumUp(expp, comm)..
  vExportRowCum(expp, comm) =l= pExportRowRes(expp);

*
eqExportRowCost(expp, region, year)$mExportRowCost(expp, region, year)..
  vExportRowCost(expp, region, year)
  =e=
  - sum((comm, timeslice)$mExportRow(expp, comm, region, year, timeslice),
      pExportRowPrice(expp, region, year, timeslice) * pTimesliceWeight(year, timeslice)
      * sum(wyear$mWyearYear(wyear, year), pWyearWeight(wyear, year) * vExportRow(expp, comm, region, year, timeslice, wyear))
  );

eqImportRowUp(imp, comm, region, year, timeslice, wyear)$(mImportRowUp(imp, comm, region, year, timeslice) and mWyearYear(wyear, year))..
  vImportRow(imp, comm, region, year, timeslice, wyear)  =l= pImportRowUp(imp, region, year, timeslice)
         * prod(weather$mImpWeatherUp(weather, imp),
                pImpWeatherUp(weather, imp)
                * sum(regionp$mWeatherRegionAt(weather, region, regionp),
                  sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, regionp, year, timeslicepp))));

eqImportRowLo(imp, comm, region, year, timeslice, wyear)$(meqImportRowLo(imp, comm, region, year, timeslice) and mWyearYear(wyear, year))..
  vImportRow(imp, comm, region, year, timeslice, wyear)  =g= pImportRowLo(imp, region, year, timeslice)
         * prod(weather$mImpWeatherLo(weather, imp),
                pImpWeatherLo(weather, imp)
                * sum(regionp$mWeatherRegionAt(weather, region, regionp),
                  sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, regionp, year, timeslicepp))));

* ImportRow fixed (lo = up)
eqImportRowFx(imp, comm, region, year, timeslice, wyear)$(meqImportRowFx(imp, comm, region, year, timeslice) and mWyearYear(wyear, year))..
  vImportRow(imp, comm, region, year, timeslice, wyear)  =e= pImportRowLo(imp, region, year, timeslice)
         * prod(weather$mImpWeatherLo(weather, imp),
                pImpWeatherLo(weather, imp)
                * sum(regionp$mWeatherRegionAt(weather, region, regionp),
                  sum(timeslicepp$mTimesliceParentChildE(timeslicepp, timeslice), pWeather(weather, wyear, regionp, year, timeslicepp))));

eqImportRowCum(imp, comm)$mImpComm(imp, comm)..
  vImportRowCum(imp, comm)
  =e=
  sum((region, year, timeslice)$mImportRow(imp, comm, region, year, timeslice),
      pPeriodLen(year) * pTimesliceWeight(year, timeslice)
      * sum(wyear$mWyearYear(wyear, year), pWyearWeight(wyear, year) * vImportRow(imp, comm, region, year, timeslice, wyear))
  );

eqImportRowResUp(imp, comm)$mImportRowCumUp(imp, comm)..
  vImportRowCum(imp, comm) =l= pImportRowRes(imp);

* mapping? $mImpComm(imp, region)
eqImportRowCost(imp, region, year)$mImportRowCost(imp, region, year)..
  vImportRowCost(imp, region, year)
  =e=
  sum((comm, timeslice)$mImportRow(imp, comm, region, year, timeslice),
      pImportRowPrice(imp, region, year, timeslice) * pTimesliceWeight(year, timeslice)
      * sum(wyear$mWyearYear(wyear, year), pWyearWeight(wyear, year) * vImportRow(imp, comm, region, year, timeslice, wyear))
  );

********************************************************************************
*** Trade IR capacity equations
********************************************************************************

* Capacity to activity constraint
eqTradeCapFlow(trade, comm, year, timeslice, wyear)$(meqTradeCapFlow(trade, comm, year, timeslice) and mWyearYear(wyear, year))..
         pTimesliceShare(timeslice) * pTradeCap2Act(trade) * vTradeCap(trade, year) =g=
                 sum((src, dst)$mvTradeIr(trade, comm, src, dst, year, timeslice),
                     vTradeIr(trade, comm, src, dst, year, timeslice, wyear)
                     );

* Capacity equation
eqTradeCap(trade, year)$mTradeSpan(trade, year)..
         vTradeCap(trade, year)
         =e=
         vTradeStockCap(trade, year) +
         sum(yearp$(mTradeNew(trade, yearp) and  ordYear(year) >= ordYear(yearp) and
                    (ordYear(year) < pTradeOlife(trade) + ordYear(yearp) or mTradeOlifeInf(trade))),
             pPeriodLen(yearp) * vTradeNewCap(trade, yearp)
             - sum(yeare$(mvTradeRetiredNewCap(trade, yearp, yeare)
                          and ordYear(year) >= ordYear(yeare)),
                   vTradeRetiredNewCap(trade, yearp, yeare)
                   * pPeriodLen(yeare))
             )
* a base trade: the weighted capacity of its variants
         + sum(tradep$(mTradeVariant(trade, tradep) and mTradeSpan(tradep, year)),
               pTradeVariantWeight(tradep) * vTradeCap(tradep, year));

eqTradeCapLo(trade, year)$mTradeCapLo(trade, year)..
        vTradeCap(trade, year) =g= pTradeCapLo(trade, year);

* TradeCap fixed (lo = up)
eqTradeCapFx(trade, year)$mTradeCapFx(trade, year)..
        vTradeCap(trade, year) =e= pTradeCapLo(trade, year);

eqTradeCapUp(trade, year)$mTradeCapUp(trade, year)..
        vTradeCap(trade, year) =l= pTradeCapUp(trade, year);

eqTradeNewCapLo(trade, year)$mTradeNewCapLo(trade, year)..
        vTradeNewCap(trade, year) =g= pTradeNewCapLo(trade, year);

* TradeNewCap fixed (lo = up)
eqTradeNewCapFx(trade, year)$mTradeNewCapFx(trade, year)..
        vTradeNewCap(trade, year) =e= pTradeNewCapLo(trade, year);

eqTradeNewCapUp(trade, year)$mTradeNewCapUp(trade, year)..
        vTradeNewCap(trade, year) =l= pTradeNewCapUp(trade, year);

* Investment equation
eqTradeInv(trade, region, year)$mTradeInv(trade, region, year)..
        vTradeInv(trade, region, year) =e=
                  pTradeInvcost(trade, region, year) * vTradeNewCap(trade, year);

* EAC equation
* [eac-fix] vintaged new-capacity form active (pTradeEac applies to NEW capacity only)
eqTradeEac(trade, region, year)$mTradeEac(trade, region, year)..
         vTradeEac(trade, region, year)
         =e=
         sum(yearp$(mTradeNew(trade, yearp) and  ordYear(year) >= ordYear(yearp) and
*           [payback] see eqTechEac.
            ((pTradePayback(trade, region, yearp) > 0
              and ordYear(year) < pTradePayback(trade, region, yearp) + ordYear(yearp))
             or
             (pTradePayback(trade, region, yearp) <= 0
              and (ordYear(year) < pTradeOlife(trade) + ordYear(yearp)
                   or mTradeOlifeInf(trade))))),
*               vTradeNewCap is an annual build rate; pPeriodLen(yearp)
*               converts to the vintage's standing capacity.
                pTradeEac(trade, region, yearp) * pPeriodLen(yearp)
                * vTradeNewCap(trade, yearp));
* [moved] * [eac-fix] simplified "EAC for existing capacity" form disa


* Fixed O&M costs
eqTradeFixom(trade, region, year)$mTradeFixom(trade, region, year)..
         vTradeFixom(trade, region, year)
         =e=
         pTradeFixom(trade, region, year) * vTradeCap(trade, year);

********************************************************************************
*** Auxiliary input & output equations
********************************************************************************
equation
eqTradeIrAInp(trade, comm, region, year, timeslice, wyear) Trade auxiliary commodity input
eqTradeIrAOut(trade, comm, region, year, timeslice, wyear) Trade auxiliary commodity output
eqTradeIrAInpTot(comm, region, year, timeslice, wyear) Trade auxiliary commodity input
eqTradeIrAOutTot(comm, region, year, timeslice, wyear) Trade auxiliary commodity output
;

eqTradeIrAInp(trade, comm, region, year, timeslice, wyear)$(mvTradeIrAInp(trade, comm, region, year, timeslice) and mWyearYear(wyear, year))..
  vTradeIrAInp(trade, comm, region, year, timeslice, wyear)
  =e=
  sum(dst$mTradeIrCsrc2Ainp(trade, comm, region, dst, year, timeslice),
      pTradeIrCsrc2Ainp(trade, comm, region, dst, year, timeslice)
      * sum(commp$(mTradeComm(trade, commp)
                     and mvTradeIr(trade, commp, region, dst, year, timeslice)),
            vTradeIr(trade, commp, region, dst, year, timeslice, wyear)
        )
  ) +
  sum(src$mTradeIrCdst2Ainp(trade, comm, src, region, year, timeslice),
      pTradeIrCdst2Ainp(trade, comm, src, region, year, timeslice)
      * sum(commp$(mTradeComm(trade, commp)
                     and mvTradeIr(trade, commp, src, region, year, timeslice)),
            vTradeIr(trade, commp, src, region, year, timeslice, wyear)
        )
  ) +
* capacity terms land in the region the row names, per year x share
  pTimesliceShare(timeslice) * (
    vTradeNewCap(trade, year)$mTradeNew(trade, year) *
      pTradeNCap2AInp(trade, comm, region, year, timeslice) +
    vTradePhaseOut(trade, year)$mvTradePhaseOut(trade, year) *
      pTradePho2AInp(trade, comm, region, year, timeslice) +
    ( vTradeRetiredStock(trade, year)$mvTradeRetiredStock(trade, year)
      + sum(yearp$mvTradeRetiredNewCap(trade, yearp, year),
            vTradeRetiredNewCap(trade, yearp, year)) ) *
      pTradeRet2AInp(trade, comm, region, year, timeslice)
  );

eqTradeIrAOut(trade, comm, region, year, timeslice, wyear)$(mvTradeIrAOut(trade, comm, region, year, timeslice) and mWyearYear(wyear, year))..
  vTradeIrAOut(trade, comm, region, year, timeslice, wyear)
  =e=
  sum(dst$mTradeIrCsrc2Aout(trade, comm, region, dst, year, timeslice),
      pTradeIrCsrc2Aout(trade, comm, region, dst, year, timeslice)
      * sum(commp$(mTradeComm(trade, commp)
                     and mvTradeIr(trade, commp, region, dst, year, timeslice)),
            vTradeIr(trade, commp, region, dst, year, timeslice, wyear)
        )
  ) +
  sum(src$mTradeIrCdst2Aout(trade, comm, src, region, year, timeslice),
      pTradeIrCdst2Aout(trade, comm, src, region, year, timeslice)
      * sum(commp$(mTradeComm(trade, commp)
                     and mvTradeIr(trade, commp, src, region, year, timeslice)),
            vTradeIr(trade, commp, src, region, year, timeslice, wyear)
        )
  ) +
* capacity terms land in the region the row names, per year x share
  pTimesliceShare(timeslice) * (
    vTradeNewCap(trade, year)$mTradeNew(trade, year) *
      pTradeNCap2AOut(trade, comm, region, year, timeslice) +
    vTradePhaseOut(trade, year)$mvTradePhaseOut(trade, year) *
      pTradePho2AOut(trade, comm, region, year, timeslice) +
    ( vTradeRetiredStock(trade, year)$mvTradeRetiredStock(trade, year)
      + sum(yearp$mvTradeRetiredNewCap(trade, yearp, year),
            vTradeRetiredNewCap(trade, yearp, year)) ) *
      pTradeRet2AOut(trade, comm, region, year, timeslice)
  );

eqTradeIrAInpTot(comm, region, year, timeslice, wyear)$(mvTradeIrAInpTot(comm, region, year, timeslice) and mWyearYear(wyear, year))..
  vTradeIrAInpTot(comm, region, year, timeslice, wyear)
  =e=
*  pTimesliceWeight(year, timeslice) *
  sum((trade, timeslicep)$(mCommTimesliceOrParent(comm, timeslice, timeslicep)
                       and mvTradeIrAInp(trade, comm, region, year, timeslicep)
                       ),
      pTimesliceAgg(year, timeslice, timeslicep) *
      vTradeIrAInp(trade, comm, region, year, timeslicep, wyear)
  );

eqTradeIrAOutTot(comm, region, year, timeslice, wyear)$(mvTradeIrAOutTot(comm, region, year, timeslice) and mWyearYear(wyear, year))..
  vTradeIrAOutTot(comm, region, year, timeslice, wyear)
  =e=
*  pTimesliceWeight(year, timeslice) *
  sum((trade, timeslicep)$(mCommTimesliceOrParent(comm, timeslice, timeslicep)
                       and mvTradeIrAOut(trade, comm, region, year, timeslicep)
                       ),
      pTimesliceAgg(year, timeslice, timeslicep) *
      vTradeIrAOut(trade, comm, region, year, timeslicep, wyear)
  );

********************************************************************************
*** Balance equations & dummy import & export
********************************************************************************
Equation
eqBalUp(comm, region, year, timeslice, wyear)   Commodity balance <= 0 (e.g. upper limit - deficit is allowed)
eqBalLo(comm, region, year, timeslice, wyear)   Commodity balance >= 0 (e.g. lower limit - excess is allowed)
eqBalFx(comm, region, year, timeslice, wyear)   Commodity balance == 0 (neither excess nor deficit is allowed)
eqBal(comm, region, year, timeslice, wyear)     Commodity balance
eqOutTot(comm, region, year, timeslice, wyear)     Total commodity output
eqInpTot(comm, region, year, timeslice, wyear)     Total commodity input
* [agg-rewrite] eqInp2Lo/eqOut2Lo retired (up-aggregation in eqInpTot/eqOutTot)
* eqInp2Lo(comm, region, year, timeslice)         From commodity timeslice to lo level
* eqOut2Lo(comm, region, year, timeslice)         From commodity timeslice to lo level
eqSupOutTot(comm, region, year, timeslice, wyear)      Supply total output
eqTechInpTot(comm, region, year, timeslice, wyear)     Technology total input
eqTechOutTot(comm, region, year, timeslice, wyear)     Technology total output
eqStorageInpTot(comm, region, year, timeslice, wyear)  Storage total input
eqStorageOutTot(comm, region, year, timeslice, wyear)  Storage total output
;

eqBalLo(comm, region, year, timeslice, wyear)$(meqBalLo(comm, region, year, timeslice) and mWyearYear(wyear, year))..
  vBalance(comm, region, year, timeslice, wyear) =g= 0;

eqBalUp(comm, region, year, timeslice, wyear)$(meqBalUp(comm, region, year, timeslice) and mWyearYear(wyear, year))..
  vBalance(comm, region, year, timeslice, wyear) =l= 0;

eqBalFx(comm, region, year, timeslice, wyear)$(meqBalFx(comm, region, year, timeslice) and mWyearYear(wyear, year))..
  vBalance(comm, region, year, timeslice, wyear) =e= 0;

eqBal(comm, region, year, timeslice, wyear)$(mvBalance(comm, region, year, timeslice) and mWyearYear(wyear, year))..
  vBalance(comm, region, year, timeslice, wyear)
* pTimesliceWeight(year, timeslice)
  =e=
  vOutTot(comm, region, year, timeslice, wyear)$mvOutTot(comm, region, year, timeslice)
  -
  vInpTot(comm, region, year, timeslice, wyear)$mvInpTot(comm, region, year, timeslice);

* [agg-rewrite] eqBalanceRY/vBalanceRY retired (dead reporting)

eqOutTot(comm, region, year, timeslice, wyear)$(mvOutTot(comm, region, year, timeslice) and mWyearYear(wyear, year))..
         vOutTot(comm, region, year, timeslice, wyear)
         =e=
           vDummyImport(comm, region, year, timeslice, wyear)$mDummyImport(comm, region, year, timeslice)
         + vSupOutTot(comm, region, year, timeslice, wyear)$mSupOutTot(comm, region, year, timeslice)
         + vEmsFuelTot(comm, region, year, timeslice, wyear)$mEmsFuelTot(comm, region, year, timeslice)
         + vAggOutTot(comm, region, year, timeslice, wyear)$mAggOut(comm, region, year, timeslice)
         + vTechOutTot(comm, region, year, timeslice, wyear)$mTechOutTot(comm, region, year, timeslice)
         + vStorageOutTot(comm, region, year, timeslice, wyear)$mStorageOutTot(comm, region, year, timeslice)
         + vImportTot(comm, region, year, timeslice, wyear)$mImport(comm, region, year, timeslice)
         + vTradeIrAOutTot(comm, region, year, timeslice, wyear)$mvTradeIrAOutTot(comm, region, year, timeslice)
* [agg-rewrite] UP-aggregation of immediately-finer children (replaces mOutSub/vOut2Lo)
         + sum(timeslicep$(mTimesliceFamily(timeslice, timeslicep)
               and
               mvOutTot(comm, region, year, timeslicep)
              ),
              pTimesliceAgg(year, timeslice, timeslicep) * vOutTot(comm, region, year, timeslicep, wyear)
           )
* [nested-regions] UP-aggregation of the immediately-finer region level. Plain
* sum: regional quantities are extensive, unlike the intensive timeslice values above.
         + sum(regionp$(mRegionFamily(region, regionp)
               and
               mvOutTot(comm, regionp, year, timeslice)
               and
               mCommTimeslice(comm, timeslice)
              ),
              vOutTot(comm, regionp, year, timeslice, wyear)
           );

* [agg-rewrite] eqOutTotRY/vOutTotRY retired (dead reporting)

* [agg-rewrite] eqOut2Lo removed (up-aggregation in eqOutTot; vOut2Lo retired)
* [moved] eqOut2Lo(comm, region, year, timeslice)$mOut2Lo(comm, region

eqInpTot(comm, region, year, timeslice, wyear)$(mvInpTot(comm, region, year, timeslice) and mWyearYear(wyear, year))..
        vInpTot(comm, region, year, timeslice, wyear)
        =e=
         vDemInp(comm, region, year, timeslice, wyear)$mvDemInp(comm, region, year, timeslice)
        + vDummyExport(comm, region, year, timeslice, wyear)$mDummyExport(comm, region, year, timeslice)
        + vTechInpTot(comm, region, year, timeslice, wyear)$mTechInpTot(comm, region, year, timeslice)
        + vStorageInpTot(comm, region, year, timeslice, wyear)$mStorageInpTot(comm, region, year, timeslice)
        + vExportTot(comm, region, year, timeslice, wyear)$mExport(comm, region, year, timeslice)
        + vTradeIrAInpTot(comm, region, year, timeslice, wyear)$mvTradeIrAInpTot(comm, region, year, timeslice)
* [agg-rewrite] UP-aggregation of immediately-finer children (replaces mInpSub/vInp2Lo)
        + sum(timeslicep$(mTimesliceFamily(timeslice, timeslicep)
                    and
                    mvInpTot(comm, region, year, timeslicep)
            ),
            pTimesliceAgg(year, timeslice, timeslicep) * vInpTot(comm, region, year, timeslicep, wyear)
        )
* [nested-regions] UP-aggregation of the immediately-finer region level (plain
* sum -- extensive quantities).
        + sum(regionp$(mRegionFamily(region, regionp)
                    and
                    mvInpTot(comm, regionp, year, timeslice)
                    and
                    mCommTimeslice(comm, timeslice)
            ),
            vInpTot(comm, regionp, year, timeslice, wyear)
        );

* [agg-rewrite] eqInpTotRY/vInpTotRY retired (dead reporting)

* [agg-rewrite] eqInp2Lo removed (up-aggregation in eqInpTot; vInp2Lo retired)
* [moved] eqInp2Lo(comm, region, year, timeslice)$mInp2Lo(comm, region

eqSupOutTot(comm, region, year, timeslice, wyear)$(mSupOutTot(comm, region, year, timeslice) and mWyearYear(wyear, year))..
          vSupOutTot(comm, region, year, timeslice, wyear)
          =e=
          sum(sup$(mSupComm(sup, comm)
                   and mSupAva(sup, comm, region, year, timeslice)),
              vSupOut(sup, comm, region, year, timeslice, wyear)
          );

* the sum removed since supply-timeframe is fixed to the commodity's timeframe
*              sum(timeslicep$(mCommTimesliceOrParent(comm, timeslice, timeslicep)
*                          and mSupAva(sup, comm, region, year, timeslicep)
*                         ),
*                  vSupOut(sup, comm, region, year, timeslicep)
*              )
*          );

*$ontext
eqTechInpTot(comm, region, year, timeslice, wyear)$(mTechInpTot(comm, region, year, timeslice) and mWyearYear(wyear, year))..
        vTechInpTot(comm, region, year, timeslice, wyear)
        =e=
*        pTimesliceWeight(year, timeslice) *
        sum(tech$mTechInpCommSameTimeslice(tech, comm),
            vTechInp(tech, comm, region, year, timeslice, wyear)$mvTechInp(tech, comm, region, year, timeslice)
        )
        +
*        pTimesliceWeight(year, timeslice) *
        sum(tech$mTechInpCommAgg(tech, comm),
            sum(timeslicep$mTechInpCommAggTimeslice(tech, comm, timeslicep, timeslice),
                pTimesliceAgg(year, timeslice, timeslicep) *
                vTechInp(tech, comm, region, year, timeslicep, wyear)$mvTechInp(tech, comm, region, year, timeslicep)
            )
        )
        +
*        pTimesliceWeight(year, timeslice) *
        sum(tech$mTechAInpCommSameTimeslice(tech, comm),
            vTechAInp(tech, comm, region, year, timeslice, wyear)$mvTechAInp(tech, comm, region, year, timeslice)
        )
        +
*        pTimesliceWeight(year, timeslice) *
        sum(tech$mTechAInpCommAgg(tech, comm),
            sum(timeslicep$mTechAInpCommAggTimeslice(tech, comm, timeslicep, timeslice),
            pTimesliceAgg(year, timeslice, timeslicep) *
            vTechAInp(tech, comm, region, year, timeslicep, wyear)$mvTechAInp(tech, comm, region, year, timeslicep)
            )
        );

eqTechOutTot(comm, region, year, timeslice, wyear)$(mTechOutTot(comm, region, year, timeslice) and mWyearYear(wyear, year))..
        vTechOutTot(comm, region, year, timeslice, wyear)
        =e=
*        pTimesliceWeight(year, timeslice) *
        sum(tech$mTechOutCommSameTimeslice(tech, comm),
            vTechOut(tech, comm, region, year, timeslice, wyear)$mvTechOut(tech, comm, region, year, timeslice)
        )
        +
*        pTimesliceWeight(year, timeslice) *
        sum(tech$mTechOutCommAgg(tech, comm),
            sum(timeslicep$mTechOutCommAggTimeslice(tech, comm, timeslicep, timeslice),
                pTimesliceAgg(year, timeslice, timeslicep) *
                vTechOut(tech, comm, region, year, timeslicep, wyear)$mvTechOut(tech, comm, region, year, timeslicep)
            )
        )
        +
*        pTimesliceWeight(year, timeslice) *
        sum(tech$mTechAOutCommSameTimeslice(tech, comm),
            vTechAOut(tech, comm, region, year, timeslice, wyear)$mvTechAOut(tech, comm, region, year, timeslice)
        )
        +
*        pTimesliceWeight(year, timeslice) *
        sum(tech$mTechAOutCommAgg(tech, comm),
            sum(timeslicep$mTechAOutCommAggTimeslice(tech, comm, timeslicep, timeslice),
                pTimesliceAgg(year, timeslice, timeslicep) *
                vTechAOut(tech, comm, region, year, timeslicep, wyear)$mvTechAOut(tech, comm, region, year, timeslicep)
            )
        );

* [agg-rewrite] eqTechOutRY/vTechOutRY retired (dead reporting)

eqStorageInpTot(comm, region, year, timeslice, wyear)$(mStorageInpTot(comm, region, year, timeslice) and mWyearYear(wyear, year))..
        vStorageInpTot(comm, region, year, timeslice, wyear)
        =e=
        sum(stg$mStorageInpCommSameTimeslice(stg, comm),
            vStorageInp(stg, comm, region, year, timeslice, wyear)$mvStorageInp(stg, comm, region, year, timeslice)
        )
        +
        sum(stg$mStorageInpCommAgg(stg, comm),
            sum(timeslicep$mStorageInpCommAggTimeslice(stg, comm, timeslicep, timeslice),
                pTimesliceAgg(year, timeslice, timeslicep) *
                vStorageInp(stg, comm, region, year, timeslicep, wyear)$mvStorageInp(stg, comm, region, year, timeslicep)
            )
        )
        +
        sum(stg$mStorageAInpCommSameTimeslice(stg, comm),
            vStorageAInp(stg, comm, region, year, timeslice, wyear)$mvStorageAInp(stg, comm, region, year, timeslice)
        )
        +
        sum(stg$mStorageAInpCommAgg(stg, comm),
            sum(timeslicep$mStorageAInpCommAggTimeslice(stg, comm, timeslicep, timeslice),
                pTimesliceAgg(year, timeslice, timeslicep) *
                vStorageAInp(stg, comm, region, year, timeslicep, wyear)$mvStorageAInp(stg, comm, region, year, timeslicep)
            )
        );

eqStorageOutTot(comm, region, year, timeslice, wyear)$(mStorageOutTot(comm, region, year, timeslice) and mWyearYear(wyear, year))..
        vStorageOutTot(comm, region, year, timeslice, wyear)
        =e=
        sum(stg$mStorageOutCommSameTimeslice(stg, comm),
            vStorageOut(stg, comm, region, year, timeslice, wyear)$mvStorageOut(stg, comm, region, year, timeslice)
        )
        +
        sum(stg$mStorageOutCommAgg(stg, comm),
            sum(timeslicep$mStorageOutCommAggTimeslice(stg, comm, timeslicep, timeslice),
                pTimesliceAgg(year, timeslice, timeslicep) *
                vStorageOut(stg, comm, region, year, timeslicep, wyear)$mvStorageOut(stg, comm, region, year, timeslicep)
            )
        )
        +
        sum(stg$mStorageAOutCommSameTimeslice(stg, comm),
            vStorageAOut(stg, comm, region, year, timeslice, wyear)$mvStorageAOut(stg, comm, region, year, timeslice)
        )
        +
        sum(stg$mStorageAOutCommAgg(stg, comm),
            sum(timeslicep$mStorageAOutCommAggTimeslice(stg, comm, timeslicep, timeslice),
                pTimesliceAgg(year, timeslice, timeslicep) *
                vStorageAOut(stg, comm, region, year, timeslicep, wyear)$mvStorageAOut(stg, comm, region, year, timeslicep)
            )
        );

**********************************************
** Objective and aggregated costs equations
**********************************************
Equation
eqDummyImportCost(comm, region, year)   Dummy import costs (weighted)
eqDummyExportCost(comm, region, year)   Dummy export costs (weighted)
eqTaxCost(levy, region, year)       Levy taxes (weighted)
eqSubsCost(levy, region, year)      Levy subsidy (weighted)
eqCost(region, year)                Total costs (weighted)
eqObjective                         Objective equation NPV of total costs
;



* dummy import (to debug infesibility)
eqDummyImportCost(comm, region, year)$mDummyImportCost(comm, region, year)..
        vDummyImportCost(comm, region, year)
        =e=
        sum(timeslice$mDummyImport(comm, region, year, timeslice),
            pTimesliceWeight(year, timeslice)
            * pDummyImportCost(comm, region, year, timeslice)
            * sum(wyear$mWyearYear(wyear, year), pWyearWeight(wyear, year) * vDummyImport(comm, region, year, timeslice, wyear))$mDummyImport(comm, region, year, timeslice)
            );

* dummy export (to debug infesibility)
eqDummyExportCost(comm, region, year)$mDummyExportCost(comm, region, year)..
        vDummyExportCost(comm, region, year)
        =e=
        sum(timeslice$mDummyExport(comm, region, year, timeslice),
            pTimesliceWeight(year, timeslice)
            * pDummyExportCost(comm, region, year, timeslice)
            * sum(wyear$mWyearYear(wyear, year), pWyearWeight(wyear, year) * vDummyExport(comm, region, year, timeslice, wyear))$mDummyExport(comm, region, year, timeslice)
            );

* tax levies
eqTaxCost(levy, region, year)$mTaxCost(levy, region, year)..
         vTaxCost(levy, region, year)
         =e=
         sum((comm, timeslice)$(mvOutTot(comm, region, year, timeslice) and mCommTimeslice(comm, timeslice) and pTaxCostOut(levy, comm, region, year, timeslice) <> 0),
             pTaxCostOut(levy, comm, region, year, timeslice)
             * pTimesliceWeight(year, timeslice)
             * sum(wyear$mWyearYear(wyear, year), pWyearWeight(wyear, year) * vOutTot(comm, region, year, timeslice, wyear))
             )
       + sum((comm, timeslice)$(mvInpTot(comm, region, year, timeslice) and mCommTimeslice(comm, timeslice) and pTaxCostInp(levy, comm, region, year, timeslice) <> 0),
             pTaxCostInp(levy, comm, region, year, timeslice)
             * pTimesliceWeight(year, timeslice)
             * sum(wyear$mWyearYear(wyear, year), pWyearWeight(wyear, year) * vInpTot(comm, region, year, timeslice, wyear))
             )
       + sum((comm, timeslice)$(mvBalance(comm, region, year, timeslice) and mCommTimeslice(comm, timeslice) and pTaxCostBal(levy, comm, region, year, timeslice) <> 0),
             pTaxCostBal(levy, comm, region, year, timeslice)
             * pTimesliceWeight(year, timeslice)
             * sum(wyear$mWyearYear(wyear, year), pWyearWeight(wyear, year) * vBalance(comm, region, year, timeslice, wyear))
             )
       + sum((tech, timeslice)$(mvTechAct(tech, region, year, timeslice) and pTaxProcAct(levy, tech, region, year, timeslice) <> 0),
             pTaxProcAct(levy, tech, region, year, timeslice)
             * pTimesliceWeight(year, timeslice)
             * sum(wyear$mWyearYear(wyear, year), pWyearWeight(wyear, year) * vTechAct(tech, region, year, timeslice, wyear))
             )
       + sum((tech, comm, timeslice)$(mvTechInp(tech, comm, region, year, timeslice) and pTaxProcInp(levy, tech, comm, region, year, timeslice) <> 0),
             pTaxProcInp(levy, tech, comm, region, year, timeslice)
             * pTimesliceWeight(year, timeslice)
             * sum(wyear$mWyearYear(wyear, year), pWyearWeight(wyear, year) * vTechInp(tech, comm, region, year, timeslice, wyear))
             )
       + sum((tech, comm, timeslice)$(mvTechOut(tech, comm, region, year, timeslice) and pTaxProcOut(levy, tech, comm, region, year, timeslice) <> 0),
             pTaxProcOut(levy, tech, comm, region, year, timeslice)
             * pTimesliceWeight(year, timeslice)
             * sum(wyear$mWyearYear(wyear, year), pWyearWeight(wyear, year) * vTechOut(tech, comm, region, year, timeslice, wyear))
             )
       + sum((tech)$(mTechSpan(tech, region, year) and pTaxProcCap(levy, tech, region, year) <> 0),
             pTaxProcCap(levy, tech, region, year)
             * vTechCap(tech, region, year)
             )
       + sum((tech)$(mTechNew(tech, region, year) and pTaxProcNcap(levy, tech, region, year) <> 0),
             pTaxProcNcap(levy, tech, region, year)
             * vTechNewCap(tech, region, year)
             )
       + sum((trade)$(mTradeSpan(trade, year) and pTaxProcCap(levy, trade, region, year) <> 0),
             pTaxProcCap(levy, trade, region, year)
             * vTradeCap(trade, year)
             )
       + sum((trade)$(mTradeNew(trade, year) and pTaxProcNcap(levy, trade, region, year) <> 0),
             pTaxProcNcap(levy, trade, region, year)
             * vTradeNewCap(trade, year)
             )
       + sum((stg, comm, timeslice)$(mStorageInpComm(stg, comm) and mCommTimeslice(comm, timeslice) and pTaxProcInp(levy, stg, comm, region, year, timeslice) <> 0),
             pTaxProcInp(levy, stg, comm, region, year, timeslice)
             * pTimesliceWeight(year, timeslice)
             * sum(wyear$mWyearYear(wyear, year), pWyearWeight(wyear, year) * vStorageInp(stg, comm, region, year, timeslice, wyear))
             )
       + sum((stg, comm, timeslice)$(mStorageOutComm(stg, comm) and mCommTimeslice(comm, timeslice) and pTaxProcOut(levy, stg, comm, region, year, timeslice) <> 0),
             pTaxProcOut(levy, stg, comm, region, year, timeslice)
             * pTimesliceWeight(year, timeslice)
             * sum(wyear$mWyearYear(wyear, year), pWyearWeight(wyear, year) * vStorageOut(stg, comm, region, year, timeslice, wyear))
             )
       + sum((stg)$(mStorageStgCap(stg, region, year) and pTaxProcCap(levy, stg, region, year) <> 0),
             pTaxProcCap(levy, stg, region, year)
             * vStorageStgCap(stg, region, year)
             )
       + sum((stg)$(mStorageStgNew(stg, region, year) and pTaxProcNcap(levy, stg, region, year) <> 0),
             pTaxProcNcap(levy, stg, region, year)
             * vStorageStgNewCap(stg, region, year)
             )
       + sum((stg)$(mStorageInpCap(stg, region, year) and pTaxProcInpCap(levy, stg, region, year) <> 0),
             pTaxProcInpCap(levy, stg, region, year)
             * vStorageInpCap(stg, region, year)
             )
       + sum((stg)$(mStorageInpNew(stg, region, year) and pTaxProcInpNcap(levy, stg, region, year) <> 0),
             pTaxProcInpNcap(levy, stg, region, year)
             * vStorageInpNewCap(stg, region, year)
             )
       + sum((stg)$(mStorageOutCap(stg, region, year) and pTaxProcOutCap(levy, stg, region, year) <> 0),
             pTaxProcOutCap(levy, stg, region, year)
             * vStorageOutCap(stg, region, year)
             )
       + sum((stg)$(mStorageOutNew(stg, region, year) and pTaxProcOutNcap(levy, stg, region, year) <> 0),
             pTaxProcOutNcap(levy, stg, region, year)
             * vStorageOutNewCap(stg, region, year)
             );

* subsidies
eqSubsCost(levy, region, year)$mSubCost(levy, region, year)..
        vSubsCost(levy, region, year)
        =e=
      - sum((comm, timeslice)$(mvOutTot(comm, region, year, timeslice) and mCommTimeslice(comm, timeslice) and pSubCostOut(levy, comm, region, year, timeslice) <> 0),
            pSubCostOut(levy, comm, region, year, timeslice)
            * pTimesliceWeight(year, timeslice)
            * sum(wyear$mWyearYear(wyear, year), pWyearWeight(wyear, year) * vOutTot(comm, region, year, timeslice, wyear))
        )
      - sum((comm, timeslice)$(mvInpTot(comm, region, year, timeslice) and mCommTimeslice(comm, timeslice) and pSubCostInp(levy, comm, region, year, timeslice) <> 0),
            pSubCostInp(levy, comm, region, year, timeslice)
            * pTimesliceWeight(year, timeslice)
            * sum(wyear$mWyearYear(wyear, year), pWyearWeight(wyear, year) * vInpTot(comm, region, year, timeslice, wyear))
        )
      - sum((comm, timeslice)$(mvBalance(comm, region, year, timeslice) and mCommTimeslice(comm, timeslice) and pSubCostBal(levy, comm, region, year, timeslice) <> 0),
            pSubCostBal(levy, comm, region, year, timeslice)
            * pTimesliceWeight(year, timeslice)
            * sum(wyear$mWyearYear(wyear, year), pWyearWeight(wyear, year) * vBalance(comm, region, year, timeslice, wyear)))
       - sum((tech, timeslice)$(mvTechAct(tech, region, year, timeslice) and pSubProcAct(levy, tech, region, year, timeslice) <> 0),
             pSubProcAct(levy, tech, region, year, timeslice)
             * pTimesliceWeight(year, timeslice)
             * sum(wyear$mWyearYear(wyear, year), pWyearWeight(wyear, year) * vTechAct(tech, region, year, timeslice, wyear))
             )
       - sum((tech, comm, timeslice)$(mvTechInp(tech, comm, region, year, timeslice) and pSubProcInp(levy, tech, comm, region, year, timeslice) <> 0),
             pSubProcInp(levy, tech, comm, region, year, timeslice)
             * pTimesliceWeight(year, timeslice)
             * sum(wyear$mWyearYear(wyear, year), pWyearWeight(wyear, year) * vTechInp(tech, comm, region, year, timeslice, wyear))
             )
       - sum((tech, comm, timeslice)$(mvTechOut(tech, comm, region, year, timeslice) and pSubProcOut(levy, tech, comm, region, year, timeslice) <> 0),
             pSubProcOut(levy, tech, comm, region, year, timeslice)
             * pTimesliceWeight(year, timeslice)
             * sum(wyear$mWyearYear(wyear, year), pWyearWeight(wyear, year) * vTechOut(tech, comm, region, year, timeslice, wyear))
             )
       - sum((tech)$(mTechSpan(tech, region, year) and pSubProcCap(levy, tech, region, year) <> 0),
             pSubProcCap(levy, tech, region, year)
             * vTechCap(tech, region, year)
             )
       - sum((tech)$(mTechNew(tech, region, year) and pSubProcNcap(levy, tech, region, year) <> 0),
             pSubProcNcap(levy, tech, region, year)
             * vTechNewCap(tech, region, year)
             )
       - sum((trade)$(mTradeSpan(trade, year) and pSubProcCap(levy, trade, region, year) <> 0),
             pSubProcCap(levy, trade, region, year)
             * vTradeCap(trade, year)
             )
       - sum((trade)$(mTradeNew(trade, year) and pSubProcNcap(levy, trade, region, year) <> 0),
             pSubProcNcap(levy, trade, region, year)
             * vTradeNewCap(trade, year)
             )
       - sum((stg, comm, timeslice)$(mStorageInpComm(stg, comm) and mCommTimeslice(comm, timeslice) and pSubProcInp(levy, stg, comm, region, year, timeslice) <> 0),
             pSubProcInp(levy, stg, comm, region, year, timeslice)
             * pTimesliceWeight(year, timeslice)
             * sum(wyear$mWyearYear(wyear, year), pWyearWeight(wyear, year) * vStorageInp(stg, comm, region, year, timeslice, wyear))
             )
       - sum((stg, comm, timeslice)$(mStorageOutComm(stg, comm) and mCommTimeslice(comm, timeslice) and pSubProcOut(levy, stg, comm, region, year, timeslice) <> 0),
             pSubProcOut(levy, stg, comm, region, year, timeslice)
             * pTimesliceWeight(year, timeslice)
             * sum(wyear$mWyearYear(wyear, year), pWyearWeight(wyear, year) * vStorageOut(stg, comm, region, year, timeslice, wyear))
             )
       - sum((stg)$(mStorageStgCap(stg, region, year) and pSubProcCap(levy, stg, region, year) <> 0),
             pSubProcCap(levy, stg, region, year)
             * vStorageStgCap(stg, region, year)
             )
       - sum((stg)$(mStorageStgNew(stg, region, year) and pSubProcNcap(levy, stg, region, year) <> 0),
             pSubProcNcap(levy, stg, region, year)
             * vStorageStgNewCap(stg, region, year)
             )
       - sum((stg)$(mStorageInpCap(stg, region, year) and pSubProcInpCap(levy, stg, region, year) <> 0),
             pSubProcInpCap(levy, stg, region, year)
             * vStorageInpCap(stg, region, year)
             )
       - sum((stg)$(mStorageInpNew(stg, region, year) and pSubProcInpNcap(levy, stg, region, year) <> 0),
             pSubProcInpNcap(levy, stg, region, year)
             * vStorageInpNewCap(stg, region, year)
             )
       - sum((stg)$(mStorageOutCap(stg, region, year) and pSubProcOutCap(levy, stg, region, year) <> 0),
             pSubProcOutCap(levy, stg, region, year)
             * vStorageOutCap(stg, region, year)
             )
       - sum((stg)$(mStorageOutNew(stg, region, year) and pSubProcOutNcap(levy, stg, region, year) <> 0),
             pSubProcOutNcap(levy, stg, region, year)
             * vStorageOutNewCap(stg, region, year)
             );
*==============================================================================*
eqCost(region, year)$mvTotalCost(region, year)..
        vTotalCost(region, year)
        =e=
* supply costs
        + sum(sup$mvSupCost(sup, region, year), vSupCost(sup, region, year)$mvSupCost(sup, region, year))
* technology capital costs
        + sum(tech$mTechEac(tech, region, year), vTechEac(tech, region, year)$mTechEac(tech, region, year))
* technology endogenous retirement
        + sum(tech$mTechRetCost(tech, region, year), vTechRetCost(tech, region, year)$mTechRetCost(tech, region, year))
        + sum(stg$mStorageRetCost(stg, region, year), vStorageRetCost(stg, region, year)$mStorageRetCost(stg, region, year))
        + sum(trade$mTradeRetCost(trade, region, year), vTradeRetCost(trade, region, year)$mTradeRetCost(trade, region, year))
* technology fixed O&M costs
        + sum(tech$mTechFixom(tech, region, year), vTechFixom(tech, region, year)$mTechFixom(tech, region, year))
* technology variable O&M costs
        + sum(tech$mTechVarom(tech, region, year), vTechVarom(tech, region, year)$mTechVarom(tech, region, year))
* storage capital costs
        + sum(stg$mStorageEac(stg, region, year), vStorageEac(stg, region, year)$mStorageEac(stg, region, year))
* storage fixed O&M costs
        + sum(stg$mStorageFixom(stg, region, year), vStorageFixom(stg, region, year)$mStorageFixom(stg, region, year))
* storage variable O&M costs
        + sum(stg$mStorageVarom(stg, region, year), vStorageVarom(stg, region, year)$mStorageVarom(stg, region, year))
* storage level shortfall costs
        + sum(stg$mStorageShortCost(stg, region, year), vStorageShortCost(stg, region, year)$mStorageShortCost(stg, region, year))
* RoW import costs/credits
        + sum(imp$mImportRowCost(imp, region, year), vImportRowCost(imp, region, year)$mImportRowCost(imp, region, year))
* RoW export credit/costs
        + sum(expp$mExportRowCost(expp, region, year), vExportRowCost(expp, region, year)$mExportRowCost(expp, region, year))
* IR trade capital costs
        + sum(trade$mTradeEac(trade, region, year), vTradeEac(trade, region, year)$mTradeEac(trade, region, year))
* IR trade fixed O&M costs
        + sum(trade$mTradeFixom(trade, region, year), vTradeFixom(trade, region, year)$mTradeFixom(trade, region, year))
* IR trade import costs
        + sum(trade$mImportIrCost(trade, region, year), vImportIrCost(trade, region, year)$mImportIrCost(trade, region, year))
* IR trade export costs
        + sum(trade$mExportIrCost(trade, region, year), vExportIrCost(trade, region, year)$mExportIrCost(trade, region, year))
* commodity taxes
        + sum(levy$mTaxCost(levy, region, year), vTaxCost(levy, region, year)$mTaxCost(levy, region, year))
* commodity subsidies
        + sum(levy$mSubCost(levy, region, year), vSubsCost(levy, region, year)$mSubCost(levy, region, year))
* custom user costs
        + vTotalUserCosts(region, year)$mvTotalUserCosts(region, year)
* "dummy" import costs for debugging
        + sum((comm)$mDummyImportCost(comm, region, year), vDummyImportCost(comm, region, year)$mDummyImportCost(comm, region, year))
* "dummy" export costs for debugging
        + sum((comm)$mDummyExportCost(comm, region, year), vDummyExportCost(comm, region, year)$mDummyExportCost(comm, region, year))
;

eqObjective..
   vObjective =e=
         sum((region, year)$mvTotalCost(region, year),
*           pDiscountFactorMileStone(region, year) *
            vTotalCost(region, year) * pPeriodLen(year) * pDiscountFactor(region, year)
            * pObjWeight(region, year));

$include inc_constraints.gms

$include inc_costs.gms

model energyRt / all / ;

put log_stat;
put '"load data",,"' GYear(JNow):0:0 "-" GMonth(JNow):0:0 "-" GDay(JNow):0:0 " " GHour(JNow):0:0 ":" GMinute(JNow):0:0 ":" GSecond(JNow):0:0'"'/;


$include data.gms

$include inc3.gms

put log_stat;
put '"solver",,"' GYear(JNow):0:0 "-" GMonth(JNow):0:0 "-" GDay(JNow):0:0 " " GHour(JNow):0:0 ":" GMinute(JNow):0:0 ":" GSecond(JNow):0:0'"'/;

$include inc_solver.gms

Solve energyRt minimizing vObjective using LP;
*$ontext

put log_stat;
put '"solution status",' energyRt.Modelstat:0:0 ',"' GYear(JNow):0:0 "-" GMonth(JNow):0:0 "-" GDay(JNow):0:0 " " GHour(JNow):0:0 ":" GMinute(JNow):0:0 ":" GSecond(JNow):0:0'"'/;
put '"export results",,"' GYear(JNow):0:0 "-" GMonth(JNow):0:0 "-" GDay(JNow):0:0 " " GHour(JNow):0:0 ":" GMinute(JNow):0:0 ":" GSecond(JNow):0:0'"'/;

$include inc4.gms

$include output.gms

$include inc5.gms


put log_stat;
put 'done,,"' GYear(JNow):0:0 "-" GMonth(JNow):0:0 "-" GDay(JNow):0:0 " " GHour(JNow):0:0 ":" GMinute(JNow):0:0 ":" GSecond(JNow):0:0 '"'/;
putclose;
*$offtext
