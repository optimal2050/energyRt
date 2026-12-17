fvTechInv = open("output/vTechInv.csv", "w");

println(fvTechInv, "tech,region,year,value");

for (t, r, y) in mTechInv
    if JuMP.value(vTechInv[(t, r, y)]) != 0
        println(fvTechInv, t, ",", r, ",", y, ",", JuMP.value(vTechInv[(t, r, y)]))
    end
end;

close(fvTechInv);

fvTechEac = open("output/vTechEac.csv", "w");

println(fvTechEac, "tech,region,year,value");

for (t, r, y) in mTechEac
    if JuMP.value(vTechEac[(t, r, y)]) != 0
        println(fvTechEac, t, ",", r, ",", y, ",", JuMP.value(vTechEac[(t, r, y)]))
    end
end;

close(fvTechEac);

fvTechRetCost = open("output/vTechRetCost.csv", "w");

println(fvTechRetCost, "tech,region,year,value");

for (t, r, y) in mTechRetCost
    if JuMP.value(vTechRetCost[(t, r, y)]) != 0
        println(fvTechRetCost, t, ",", r, ",", y, ",", JuMP.value(vTechRetCost[(t, r, y)]))
    end
end;

close(fvTechRetCost);

fvTechFixom = open("output/vTechFixom.csv", "w");

println(fvTechFixom, "tech,region,year,value");

for (t, r, y) in mTechFixom
    if JuMP.value(vTechFixom[(t, r, y)]) != 0
        println(fvTechFixom, t, ",", r, ",", y, ",", JuMP.value(vTechFixom[(t, r, y)]))
    end
end;

close(fvTechFixom);

fvTechVarom = open("output/vTechVarom.csv", "w");

println(fvTechVarom, "tech,region,year,value");

for (t, r, y) in mTechVarom
    if JuMP.value(vTechVarom[(t, r, y)]) != 0
        println(fvTechVarom, t, ",", r, ",", y, ",", JuMP.value(vTechVarom[(t, r, y)]))
    end
end;

close(fvTechVarom);

fvSupCost = open("output/vSupCost.csv", "w");

println(fvSupCost, "sup,region,year,value");

for (s1, r, y) in mvSupCost
    if JuMP.value(vSupCost[(s1, r, y)]) != 0
        println(fvSupCost, s1, ",", r, ",", y, ",", JuMP.value(vSupCost[(s1, r, y)]))
    end
end;

close(fvSupCost);

fvEmsFuelTot = open("output/vEmsFuelTot.csv", "w");

println(fvEmsFuelTot, "comm,region,year,timeslice,wyear,value");

for (c, r, y, s) in mEmsFuelTot, wy in wyear
    if JuMP.value(vEmsFuelTot[(c, r, y, s), wy]) != 0
        println(
            fvEmsFuelTot,
            c,
            ",",
            r,
            ",",
            y,
            ",",
            s,
            ",",
            wy,
            ",",
            JuMP.value(vEmsFuelTot[(c, r, y, s), wy]),
        )
    end
end;

close(fvEmsFuelTot);

fvBalance = open("output/vBalance.csv", "w");

println(fvBalance, "comm,region,year,timeslice,wyear,value");

for (c, r, y, s) in mvBalance, wy in wyear
    if JuMP.value(vBalance[(c, r, y, s), wy]) != 0
        println(
            fvBalance,
            c,
            ",",
            r,
            ",",
            y,
            ",",
            s,
            ",",
            wy,
            ",",
            JuMP.value(vBalance[(c, r, y, s), wy]),
        )
    end
end;

close(fvBalance);

# [agg-rewrite] vBalanceRY output retired

fvTotalCost = open("output/vTotalCost.csv", "w");

println(fvTotalCost, "region,year,value");

for (r, y) in mvTotalCost
    if JuMP.value(vTotalCost[(r, y)]) != 0
        println(fvTotalCost, r, ",", y, ",", JuMP.value(vTotalCost[(r, y)]))
    end
end;

close(fvTotalCost);

fvObjective = open("output/vObjective.csv", "w");
println(fvObjective, "value");
println(fvObjective, JuMP.value(vObjective));
close(fvObjective);

fvTaxCost = open("output/vTaxCost.csv", "w");

println(fvTaxCost, "levy,region,year,value");

for (lv, r, y) in mTaxCost
    if JuMP.value(vTaxCost[(lv, r, y)]) != 0
        println(fvTaxCost, lv, ",", r, ",", y, ",", JuMP.value(vTaxCost[(lv, r, y)]))
    end
end;

close(fvTaxCost);

fvSubsCost = open("output/vSubsCost.csv", "w");

println(fvSubsCost, "levy,region,year,value");

for (lv, r, y) in mSubCost
    if JuMP.value(vSubsCost[(lv, r, y)]) != 0
        println(fvSubsCost, lv, ",", r, ",", y, ",", JuMP.value(vSubsCost[(lv, r, y)]))
    end
end;

close(fvSubsCost);

fvAggOutTot = open("output/vAggOutTot.csv", "w");

println(fvAggOutTot, "comm,region,year,timeslice,wyear,value");

for (c, r, y, s) in mAggOut, wy in wyear
    if JuMP.value(vAggOutTot[(c, r, y, s), wy]) != 0
        println(
            fvAggOutTot,
            c,
            ",",
            r,
            ",",
            y,
            ",",
            s,
            ",",
            wy,
            ",",
            JuMP.value(vAggOutTot[(c, r, y, s), wy]),
        )
    end
end;

close(fvAggOutTot);

fvDummyImportCost = open("output/vDummyImportCost.csv", "w");

println(fvDummyImportCost, "comm,region,year,value");

for (c, r, y) in mDummyImportCost
    if JuMP.value(vDummyImportCost[(c, r, y)]) != 0
        println(
            fvDummyImportCost,
            c,
            ",",
            r,
            ",",
            y,
            ",",
            JuMP.value(vDummyImportCost[(c, r, y)]),
        )
    end
end;

close(fvDummyImportCost);

fvDummyExportCost = open("output/vDummyExportCost.csv", "w");

println(fvDummyExportCost, "comm,region,year,value");

for (c, r, y) in mDummyExportCost
    if JuMP.value(vDummyExportCost[(c, r, y)]) != 0
        println(
            fvDummyExportCost,
            c,
            ",",
            r,
            ",",
            y,
            ",",
            JuMP.value(vDummyExportCost[(c, r, y)]),
        )
    end
end;

close(fvDummyExportCost);

fvStorageFixom = open("output/vStorageFixom.csv", "w");

println(fvStorageFixom, "stg,region,year,value");

for (st1, r, y) in mStorageFixom
    if JuMP.value(vStorageFixom[(st1, r, y)]) != 0
        println(
            fvStorageFixom,
            st1,
            ",",
            r,
            ",",
            y,
            ",",
            JuMP.value(vStorageFixom[(st1, r, y)]),
        )
    end
end;

close(fvStorageFixom);

fvStorageVarom = open("output/vStorageVarom.csv", "w");

println(fvStorageVarom, "stg,region,year,value");

for (st1, r, y) in mStorageVarom
    if JuMP.value(vStorageVarom[(st1, r, y)]) != 0
        println(
            fvStorageVarom,
            st1,
            ",",
            r,
            ",",
            y,
            ",",
            JuMP.value(vStorageVarom[(st1, r, y)]),
        )
    end
end;

close(fvStorageVarom);

fvStorageShortCost = open("output/vStorageShortCost.csv", "w");
println(fvStorageShortCost, "stg,region,year,value");
for (st1, r, y) in mStorageShortCost
    if JuMP.value(vStorageShortCost[(st1, r, y)]) != 0
        println(
            fvStorageShortCost,
            st1,
            ",",
            r,
            ",",
            y,
            ",",
            JuMP.value(vStorageShortCost[(st1, r, y)]),
        )
    end
end;
close(fvStorageShortCost);

fvTradeEac = open("output/vTradeEac.csv", "w");

println(fvTradeEac, "trade,region,year,value");

for (t1, r, y) in mTradeEac
    if JuMP.value(vTradeEac[(t1, r, y)]) != 0
        println(fvTradeEac, t1, ",", r, ",", y, ",", JuMP.value(vTradeEac[(t1, r, y)]))
    end
end;

close(fvTradeEac);

fvTradeFixom = open("output/vTradeFixom.csv", "w");

println(fvTradeFixom, "trade,region,year,value");

for (t1, r, y) in mTradeFixom
    if JuMP.value(vTradeFixom[(t1, r, y)]) != 0
        println(fvTradeFixom, t1, ",", r, ",", y, ",", JuMP.value(vTradeFixom[(t1, r, y)]))
    end
end;

close(fvTradeFixom);

fvImportIrCost = open("output/vImportIrCost.csv", "w");

println(fvImportIrCost, "trade,region,year,value");

for (t1, r, y) in mImportIrCost
    if JuMP.value(vImportIrCost[(t1, r, y)]) != 0
        println(
            fvImportIrCost,
            t1,
            ",",
            r,
            ",",
            y,
            ",",
            JuMP.value(vImportIrCost[(t1, r, y)]),
        )
    end
end;

close(fvImportIrCost);

fvExportIrCost = open("output/vExportIrCost.csv", "w");

println(fvExportIrCost, "trade,region,year,value");

for (t1, r, y) in mExportIrCost
    if JuMP.value(vExportIrCost[(t1, r, y)]) != 0
        println(
            fvExportIrCost,
            t1,
            ",",
            r,
            ",",
            y,
            ",",
            JuMP.value(vExportIrCost[(t1, r, y)]),
        )
    end
end;

close(fvExportIrCost);

fvImportRowCost = open("output/vImportRowCost.csv", "w");

println(fvImportRowCost, "imp,region,year,value");

for (i, r, y) in mImportRowCost
    if JuMP.value(vImportRowCost[(i, r, y)]) != 0
        println(
            fvImportRowCost,
            i,
            ",",
            r,
            ",",
            y,
            ",",
            JuMP.value(vImportRowCost[(i, r, y)]),
        )
    end
end;

close(fvImportRowCost);

fvExportRowCost = open("output/vExportRowCost.csv", "w");

println(fvExportRowCost, "expp,region,year,value");

for (e, r, y) in mExportRowCost
    if JuMP.value(vExportRowCost[(e, r, y)]) != 0
        println(
            fvExportRowCost,
            e,
            ",",
            r,
            ",",
            y,
            ",",
            JuMP.value(vExportRowCost[(e, r, y)]),
        )
    end
end;

close(fvExportRowCost);

fvTechNewCap = open("output/vTechNewCap.csv", "w");
println(fvTechNewCap, "tech,region,year,value");
for (t, r, y) in mTechNew
    if JuMP.value(vTechNewCap[(t, r, y)]) != 0
        println(fvTechNewCap, t, ",", r, ",", y, ",", JuMP.value(vTechNewCap[(t, r, y)]))
    end
end;
close(fvTechNewCap);

fvTechStockCap = open("output/vTechStockCap.csv", "w");
println(fvTechStockCap, "tech,region,year,value");
for (t, r, y) in mTechSpan
    if JuMP.value(vTechStockCap[(t, r, y)]) != 0
        println(fvTechStockCap, t, ",", r, ",", y, ",", JuMP.value(vTechStockCap[(t, r, y)]));
    end;
end;
close(fvTechStockCap);

fvTechStockPhaseOut = open("output/vTechStockPhaseOut.csv", "w");
println(fvTechStockPhaseOut, "tech,region,year,value");
for (t, r, y) in mvTechPhaseOut
    if JuMP.value(vTechStockPhaseOut[(t, r, y)]) != 0
        println(fvTechStockPhaseOut, t, ",", r, ",", y, ",", JuMP.value(vTechStockPhaseOut[(t, r, y)]));
    end;
end;
close(fvTechStockPhaseOut);

fvTechRetiredStock = open("output/vTechRetiredStock.csv", "w");
println(fvTechRetiredStock, "tech,region,year,value");
for (t, r, y) in mvTechRetiredStock
    if JuMP.value(vTechRetiredStock[(t, r, y)]) != 0
        println(
            fvTechRetiredStock,
            t,
            ",",
            r,
            ",",
            y,
            ",",
            JuMP.value(vTechRetiredStock[(t, r, y)]),
        )
    end
end;
close(fvTechRetiredStock);

fvTechRetiredNewCap = open("output/vTechRetiredNewCap.csv", "w");
println(fvTechRetiredNewCap, "tech,region,year,yearp,value");
for (t, r, y, yp) in mvTechRetiredNewCap
    if JuMP.value(vTechRetiredNewCap[(t, r, y, yp)]) != 0
        println(
            fvTechRetiredNewCap,
            t,
            ",",
            r,
            ",",
            y,
            ",",
            yp,
            ",",
            JuMP.value(vTechRetiredNewCap[(t, r, y, yp)]),
        )
    end
end;
close(fvTechRetiredNewCap);

fvTechCap = open("output/vTechCap.csv", "w");
println(fvTechCap, "tech,region,year,value");
for (t, r, y) in mTechSpan
    if JuMP.value(vTechCap[(t, r, y)]) != 0
        println(fvTechCap, t, ",", r, ",", y, ",", JuMP.value(vTechCap[(t, r, y)]))
    end
end;
close(fvTechCap);

fvTechAct = open("output/vTechAct.csv", "w");
println(fvTechAct, "tech,region,year,timeslice,wyear,value");
for (t, r, y, s) in mvTechAct, wy in wyear
    if JuMP.value(vTechAct[(t, r, y, s), wy]) != 0
        println(
            fvTechAct,
            t,
            ",",
            r,
            ",",
            y,
            ",",
            s,
            ",",
            wy,
            ",",
            JuMP.value(vTechAct[(t, r, y, s), wy]),
        )
    end
end;
close(fvTechAct);

fvTechInp = open("output/vTechInp.csv", "w");
println(fvTechInp, "tech,comm,region,year,timeslice,wyear,value");
for (t, c, r, y, s) in mvTechInp, wy in wyear
    if JuMP.value(vTechInp[(t, c, r, y, s), wy]) != 0
        println(
            fvTechInp,
            t,
            ",",
            c,
            ",",
            r,
            ",",
            y,
            ",",
            s,
            ",",
            wy,
            ",",
            JuMP.value(vTechInp[(t, c, r, y, s), wy]),
        )
    end
end;
close(fvTechInp);

fvTechOut = open("output/vTechOut.csv", "w");
println(fvTechOut, "tech,comm,region,year,timeslice,wyear,value");
for (t, c, r, y, s) in mvTechOut, wy in wyear
    if JuMP.value(vTechOut[(t, c, r, y, s), wy]) != 0
        println(
            fvTechOut,
            t,
            ",",
            c,
            ",",
            r,
            ",",
            y,
            ",",
            s,
            ",",
            wy,
            ",",
            JuMP.value(vTechOut[(t, c, r, y, s), wy]),
        )
    end
end;
close(fvTechOut);

# [agg-rewrite] vTechOutRY output retired
fvTechAInp = open("output/vTechAInp.csv", "w");
println(fvTechAInp, "tech,comm,region,year,timeslice,wyear,value");
for (t, c, r, y, s) in mvTechAInp, wy in wyear
    if JuMP.value(vTechAInp[(t, c, r, y, s), wy]) != 0
        println(
            fvTechAInp,
            t,
            ",",
            c,
            ",",
            r,
            ",",
            y,
            ",",
            s,
            ",",
            wy,
            ",",
            JuMP.value(vTechAInp[(t, c, r, y, s), wy]),
        )
    end
end;
close(fvTechAInp);

fvTechAOut = open("output/vTechAOut.csv", "w");
println(fvTechAOut, "tech,comm,region,year,timeslice,wyear,value");
for (t, c, r, y, s) in mvTechAOut, wy in wyear
    if JuMP.value(vTechAOut[(t, c, r, y, s), wy]) != 0
        println(
            fvTechAOut,
            t,
            ",",
            c,
            ",",
            r,
            ",",
            y,
            ",",
            s,
            ",",
            wy,
            ",",
            JuMP.value(vTechAOut[(t, c, r, y, s), wy]),
        )
    end
end;
close(fvTechAOut);

fvSupOut = open("output/vSupOut.csv", "w");
println(fvSupOut, "sup,comm,region,year,timeslice,wyear,value");
for (s1, c, r, y, s) in mSupAva, wy in wyear
    if JuMP.value(vSupOut[(s1, c, r, y, s), wy]) != 0
        println(
            fvSupOut,
            s1,
            ",",
            c,
            ",",
            r,
            ",",
            y,
            ",",
            s,
            ",",
            wy,
            ",",
            JuMP.value(vSupOut[(s1, c, r, y, s), wy]),
        )
    end
end;
close(fvSupOut);

fvSupReserve = open("output/vSupReserve.csv", "w");
println(fvSupReserve, "sup,comm,region,value");
for (s1, c, r) in mvSupReserve
    if JuMP.value(vSupReserve[(s1, c, r)]) != 0
        println(fvSupReserve, s1, ",", c, ",", r, ",", JuMP.value(vSupReserve[(s1, c, r)]))
    end
end;
close(fvSupReserve);

fvDemInp = open("output/vDemInp.csv", "w");
println(fvDemInp, "comm,region,year,timeslice,wyear,value");
for (c, r, y, s) in mvDemInp, wy in wyear
    if JuMP.value(vDemInp[(c, r, y, s), wy]) != 0
        println(fvDemInp, c, ",", r, ",", y, ",", s, ",", wy, ",", JuMP.value(vDemInp[(c, r, y, s), wy]))
    end
end;
close(fvDemInp);

fvOutTot = open("output/vOutTot.csv", "w");
println(fvOutTot, "comm,region,year,timeslice,wyear,value");
for (c, r, y, s) in mvOutTot, wy in wyear
    if JuMP.value(vOutTot[(c, r, y, s), wy]) != 0
        println(fvOutTot, c, ",", r, ",", y, ",", s, ",", wy, ",", JuMP.value(vOutTot[(c, r, y, s), wy]))
    end
end;
close(fvOutTot);

# [agg-rewrite] vOutTotRY output retired
fvInpTot = open("output/vInpTot.csv", "w");
println(fvInpTot, "comm,region,year,timeslice,wyear,value");
for (c, r, y, s) in mvInpTot, wy in wyear
    if JuMP.value(vInpTot[(c, r, y, s), wy]) != 0
        println(fvInpTot, c, ",", r, ",", y, ",", s, ",", wy, ",", JuMP.value(vInpTot[(c, r, y, s), wy]))
    end
end;
close(fvInpTot);

# [agg-rewrite] vInpTotRY output retired
# [agg-rewrite] vInp2Lo/vOut2Lo output extraction removed (variables retired)
fvSupOutTot = open("output/vSupOutTot.csv", "w");
println(fvSupOutTot, "comm,region,year,timeslice,wyear,value");
for (c, r, y, s) in mSupOutTot, wy in wyear
    if JuMP.value(vSupOutTot[(c, r, y, s), wy]) != 0
        println(
            fvSupOutTot,
            c,
            ",",
            r,
            ",",
            y,
            ",",
            s,
            ",",
            wy,
            ",",
            JuMP.value(vSupOutTot[(c, r, y, s), wy]),
        )
    end
end;
close(fvSupOutTot);

fvTechInpTot = open("output/vTechInpTot.csv", "w");
println(fvTechInpTot, "comm,region,year,timeslice,wyear,value");
for (c, r, y, s) in mTechInpTot, wy in wyear
    if JuMP.value(vTechInpTot[(c, r, y, s), wy]) != 0
        println(
            fvTechInpTot,
            c,
            ",",
            r,
            ",",
            y,
            ",",
            s,
            ",",
            wy,
            ",",
            JuMP.value(vTechInpTot[(c, r, y, s), wy]),
        )
    end
end;
close(fvTechInpTot);

fvTechOutTot = open("output/vTechOutTot.csv", "w");
println(fvTechOutTot, "comm,region,year,timeslice,wyear,value");
for (c, r, y, s) in mTechOutTot, wy in wyear
    if JuMP.value(vTechOutTot[(c, r, y, s), wy]) != 0
        println(
            fvTechOutTot,
            c,
            ",",
            r,
            ",",
            y,
            ",",
            s,
            ",",
            wy,
            ",",
            JuMP.value(vTechOutTot[(c, r, y, s), wy]),
        )
    end
end;
close(fvTechOutTot);

fvStorageInpTot = open("output/vStorageInpTot.csv", "w");
println(fvStorageInpTot, "comm,region,year,timeslice,wyear,value");
for (c, r, y, s) in mStorageInpTot, wy in wyear
    if JuMP.value(vStorageInpTot[(c, r, y, s), wy]) != 0
        println(
            fvStorageInpTot,
            c,
            ",",
            r,
            ",",
            y,
            ",",
            s,
            ",",
            wy,
            ",",
            JuMP.value(vStorageInpTot[(c, r, y, s), wy]),
        )
    end
end;
close(fvStorageInpTot);

fvStorageOutTot = open("output/vStorageOutTot.csv", "w");
println(fvStorageOutTot, "comm,region,year,timeslice,wyear,value");
for (c, r, y, s) in mStorageOutTot, wy in wyear
    if JuMP.value(vStorageOutTot[(c, r, y, s), wy]) != 0
        println(
            fvStorageOutTot,
            c,
            ",",
            r,
            ",",
            y,
            ",",
            s,
            ",",
            wy,
            ",",
            JuMP.value(vStorageOutTot[(c, r, y, s), wy]),
        )
    end
end;
close(fvStorageOutTot);

fvStorageAInp = open("output/vStorageAInp.csv", "w");
println(fvStorageAInp, "stg,comm,region,year,timeslice,wyear,value");
for (st1, c, r, y, s) in mvStorageAInp, wy in wyear
    if JuMP.value(vStorageAInp[(st1, c, r, y, s), wy]) != 0
        println(
            fvStorageAInp,
            st1,
            ",",
            c,
            ",",
            r,
            ",",
            y,
            ",",
            s,
            ",",
            wy,
            ",",
            JuMP.value(vStorageAInp[(st1, c, r, y, s), wy]),
        )
    end
end;
close(fvStorageAInp);

fvStorageAOut = open("output/vStorageAOut.csv", "w");
println(fvStorageAOut, "stg,comm,region,year,timeslice,wyear,value");
for (st1, c, r, y, s) in mvStorageAOut, wy in wyear
    if JuMP.value(vStorageAOut[(st1, c, r, y, s), wy]) != 0
        println(
            fvStorageAOut,
            st1,
            ",",
            c,
            ",",
            r,
            ",",
            y,
            ",",
            s,
            ",",
            wy,
            ",",
            JuMP.value(vStorageAOut[(st1, c, r, y, s), wy]),
        )
    end
end;
close(fvStorageAOut);

fvDummyImport = open("output/vDummyImport.csv", "w");
println(fvDummyImport, "comm,region,year,timeslice,wyear,value");
for (c, r, y, s) in mDummyImport, wy in wyear
    if JuMP.value(vDummyImport[(c, r, y, s), wy]) != 0
        println(
            fvDummyImport,
            c,
            ",",
            r,
            ",",
            y,
            ",",
            s,
            ",",
            wy,
            ",",
            JuMP.value(vDummyImport[(c, r, y, s), wy]),
        )
    end
end;
close(fvDummyImport);

fvDummyExport = open("output/vDummyExport.csv", "w");
println(fvDummyExport, "comm,region,year,timeslice,wyear,value");
for (c, r, y, s) in mDummyExport, wy in wyear
    if JuMP.value(vDummyExport[(c, r, y, s), wy]) != 0
        println(
            fvDummyExport,
            c,
            ",",
            r,
            ",",
            y,
            ",",
            s,
            ",",
            wy,
            ",",
            JuMP.value(vDummyExport[(c, r, y, s), wy]),
        )
    end
end;
close(fvDummyExport);

fvStorageInp = open("output/vStorageInp.csv", "w");
println(fvStorageInp, "stg,comm,region,year,timeslice,wyear,value");
for (st1, c, r, y, s) in mvStorageInp, wy in wyear
    if JuMP.value(vStorageInp[(st1, c, r, y, s), wy]) != 0
        println(
            fvStorageInp,
            st1,
            ",",
            c,
            ",",
            r,
            ",",
            y,
            ",",
            s,
            ",",
            wy,
            ",",
            JuMP.value(vStorageInp[(st1, c, r, y, s), wy]),
        )
    end
end;
close(fvStorageInp);

fvStorageOut = open("output/vStorageOut.csv", "w");
println(fvStorageOut, "stg,comm,region,year,timeslice,wyear,value");
for (st1, c, r, y, s) in mvStorageOut, wy in wyear
    if JuMP.value(vStorageOut[(st1, c, r, y, s), wy]) != 0
        println(
            fvStorageOut,
            st1,
            ",",
            c,
            ",",
            r,
            ",",
            y,
            ",",
            s,
            ",",
            wy,
            ",",
            JuMP.value(vStorageOut[(st1, c, r, y, s), wy]),
        )
    end
end;
close(fvStorageOut);

fvStorageLevel = open("output/vStorageLevel.csv", "w");
println(fvStorageLevel, "stg,comm,region,year,timeslice,wyear,value");
for (st1, c, r, y, s) in mvStorageLevel, wy in wyear
    if JuMP.value(vStorageLevel[(st1, c, r, y, s), wy]) != 0
        println(
            fvStorageLevel,
            st1,
            ",",
            c,
            ",",
            r,
            ",",
            y,
            ",",
            s,
            ",",
            wy,
            ",",
            JuMP.value(vStorageLevel[(st1, c, r, y, s), wy]),
        )
    end
end;
close(fvStorageLevel);

fvStorageShort = open("output/vStorageShort.csv", "w");
println(fvStorageShort, "stg,tier,comm,region,year,timeslice,wyear,value");
for (st1, tr, c, r, y, s) in meqStorageTarget, wy in wyear
    if JuMP.value(vStorageShort[(st1, tr, c, r, y, s), wy]) != 0
        println(
            fvStorageShort,
            st1,
            ",",
            tr,
            ",",
            c,
            ",",
            r,
            ",",
            y,
            ",",
            s,
            ",",
            wy,
            ",",
            JuMP.value(vStorageShort[(st1, tr, c, r, y, s), wy]),
        )
    end
end;
close(fvStorageShort);

fvStorageInv = open("output/vStorageInv.csv", "w");
println(fvStorageInv, "stg,region,year,value");
for (st1, r, y) in mStorageNew
    if JuMP.value(vStorageInv[(st1, r, y)]) != 0
        println(
            fvStorageInv,
            st1,
            ",",
            r,
            ",",
            y,
            ",",
            JuMP.value(vStorageInv[(st1, r, y)]),
        )
    end
end;
close(fvStorageInv);

fvStorageEac = open("output/vStorageEac.csv", "w");
println(fvStorageEac, "stg,region,year,value");
for (st1, r, y) in mStorageEac
    if JuMP.value(vStorageEac[(st1, r, y)]) != 0
        println(
            fvStorageEac,
            st1,
            ",",
            r,
            ",",
            y,
            ",",
            JuMP.value(vStorageEac[(st1, r, y)]),
        )
    end
end;
close(fvStorageEac);

fvStorageInpCap = open("output/vStorageInpCap.csv", "w");
println(fvStorageInpCap, "stg,region,year,value");
for (st1, r, y) in mStorageInpCap
    if JuMP.value(vStorageInpCap[(st1, r, y)]) != 0
        println(
            fvStorageInpCap,
            st1,
            ",",
            r,
            ",",
            y,
            ",",
            JuMP.value(vStorageInpCap[(st1, r, y)]),
        )
    end
end;
close(fvStorageInpCap);

fvStorageInpNewCap = open("output/vStorageInpNewCap.csv", "w");
println(fvStorageInpNewCap, "stg,region,year,value");
for (st1, r, y) in mStorageInpNew
    if JuMP.value(vStorageInpNewCap[(st1, r, y)]) != 0
        println(
            fvStorageInpNewCap,
            st1,
            ",",
            r,
            ",",
            y,
            ",",
            JuMP.value(vStorageInpNewCap[(st1, r, y)]),
        )
    end
end;
close(fvStorageInpNewCap);

fvStorageStgCap = open("output/vStorageStgCap.csv", "w");
println(fvStorageStgCap, "stg,region,year,value");
for (st1, r, y) in mStorageStgCap
    if JuMP.value(vStorageStgCap[(st1, r, y)]) != 0
        println(
            fvStorageStgCap,
            st1,
            ",",
            r,
            ",",
            y,
            ",",
            JuMP.value(vStorageStgCap[(st1, r, y)]),
        )
    end
end;
close(fvStorageStgCap);

fvStorageStgNewCap = open("output/vStorageStgNewCap.csv", "w");
println(fvStorageStgNewCap, "stg,region,year,value");
for (st1, r, y) in mStorageStgNew
    if JuMP.value(vStorageStgNewCap[(st1, r, y)]) != 0
        println(
            fvStorageStgNewCap,
            st1,
            ",",
            r,
            ",",
            y,
            ",",
            JuMP.value(vStorageStgNewCap[(st1, r, y)]),
        )
    end
end;
close(fvStorageStgNewCap);

fvStorageCap = open("output/vStorageOutCap.csv", "w");
println(fvStorageCap, "stg,region,year,value");
for (st1, r, y) in mStorageOutCap
    if JuMP.value(vStorageOutCap[(st1, r, y)]) != 0
        println(
            fvStorageCap,
            st1,
            ",",
            r,
            ",",
            y,
            ",",
            JuMP.value(vStorageOutCap[(st1, r, y)]),
        )
    end
end;
close(fvStorageCap);

fvStorageNewCap = open("output/vStorageOutNewCap.csv", "w");
println(fvStorageNewCap, "stg,region,year,value");
for (st1, r, y) in mStorageOutNew
    if JuMP.value(vStorageOutNewCap[(st1, r, y)]) != 0
        println(
            fvStorageNewCap,
            st1,
            ",",
            r,
            ",",
            y,
            ",",
            JuMP.value(vStorageOutNewCap[(st1, r, y)]),
        )
    end
end;
close(fvStorageNewCap);

fvImportTot = open("output/vImportTot.csv", "w");
println(fvImportTot, "comm,region,year,timeslice,wyear,value");
for (c, r, y, s) in mImport, wy in wyear
    if JuMP.value(vImportTot[(c, r, y, s), wy]) != 0
        println(
            fvImportTot,
            c,
            ",",
            r,
            ",",
            y,
            ",",
            s,
            ",",
            wy,
            ",",
            JuMP.value(vImportTot[(c, r, y, s), wy]),
        )
    end
end;
close(fvImportTot);

fvExportTot = open("output/vExportTot.csv", "w");
println(fvExportTot, "comm,region,year,timeslice,wyear,value");
for (c, r, y, s) in mExport, wy in wyear
    if JuMP.value(vExportTot[(c, r, y, s), wy]) != 0
        println(
            fvExportTot,
            c,
            ",",
            r,
            ",",
            y,
            ",",
            s,
            ",",
            wy,
            ",",
            JuMP.value(vExportTot[(c, r, y, s), wy]),
        )
    end
end;
close(fvExportTot);

fvTradeIr = open("output/vTradeIr.csv", "w");
println(fvTradeIr, "trade,comm,src,dst,year,timeslice,wyear,value");
for (t1, c, r, rp, y, s) in mvTradeIr, wy in wyear
    if JuMP.value(vTradeIr[(t1, c, r, rp, y, s), wy]) != 0
        println(
            fvTradeIr,
            t1,
            ",",
            c,
            ",",
            r,
            ",",
            rp,
            ",",
            y,
            ",",
            s,
            ",",
            wy,
            ",",
            JuMP.value(vTradeIr[(t1, c, r, rp, y, s), wy]),
        )
    end
end;
close(fvTradeIr);

fvTradeIrAInp = open("output/vTradeIrAInp.csv", "w");
println(fvTradeIrAInp, "trade,comm,region,year,timeslice,wyear,value");
for (t1, c, r, y, s) in mvTradeIrAInp, wy in wyear
    if JuMP.value(vTradeIrAInp[(t1, c, r, y, s), wy]) != 0
        println(
            fvTradeIrAInp,
            t1,
            ",",
            c,
            ",",
            r,
            ",",
            y,
            ",",
            s,
            ",",
            wy,
            ",",
            JuMP.value(vTradeIrAInp[(t1, c, r, y, s), wy]),
        )
    end
end;
close(fvTradeIrAInp);

fvTradeIrAInpTot = open("output/vTradeIrAInpTot.csv", "w");
println(fvTradeIrAInpTot, "comm,region,year,timeslice,wyear,value");
for (c, r, y, s) in mvTradeIrAInpTot, wy in wyear
    if JuMP.value(vTradeIrAInpTot[(c, r, y, s), wy]) != 0
        println(
            fvTradeIrAInpTot,
            c,
            ",",
            r,
            ",",
            y,
            ",",
            s,
            ",",
            wy,
            ",",
            JuMP.value(vTradeIrAInpTot[(c, r, y, s), wy]),
        )
    end
end;
close(fvTradeIrAInpTot);

fvTradeIrAOut = open("output/vTradeIrAOut.csv", "w");
println(fvTradeIrAOut, "trade,comm,region,year,timeslice,wyear,value");
for (t1, c, r, y, s) in mvTradeIrAOut, wy in wyear
    if JuMP.value(vTradeIrAOut[(t1, c, r, y, s), wy]) != 0
        println(
            fvTradeIrAOut,
            t1,
            ",",
            c,
            ",",
            r,
            ",",
            y,
            ",",
            s,
            ",",
            wy,
            ",",
            JuMP.value(vTradeIrAOut[(t1, c, r, y, s), wy]),
        )
    end
end;
close(fvTradeIrAOut);

fvTradeIrAOutTot = open("output/vTradeIrAOutTot.csv", "w");
println(fvTradeIrAOutTot, "comm,region,year,timeslice,wyear,value");
for (c, r, y, s) in mvTradeIrAOutTot, wy in wyear
    if JuMP.value(vTradeIrAOutTot[(c, r, y, s), wy]) != 0
        println(
            fvTradeIrAOutTot,
            c,
            ",",
            r,
            ",",
            y,
            ",",
            s,
            ",",
            wy,
            ",",
            JuMP.value(vTradeIrAOutTot[(c, r, y, s), wy]),
        )
    end
end;
close(fvTradeIrAOutTot);

fvExportRowCum = open("output/vExportRowCum.csv", "w");
println(fvExportRowCum, "expp,comm,value");
for (e, c) in mExpComm
    if JuMP.value(vExportRowCum[(e, c)]) != 0
        println(fvExportRowCum, e, ",", c, ",", JuMP.value(vExportRowCum[(e, c)]))
    end
end;
close(fvExportRowCum);

fvExportRow = open("output/vExportRow.csv", "w");
println(fvExportRow, "expp,comm,region,year,timeslice,wyear,value");
for (e, c, r, y, s) in mExportRow, wy in wyear
    if JuMP.value(vExportRow[(e, c, r, y, s), wy]) != 0
        println(
            fvExportRow,
            e,
            ",",
            c,
            ",",
            r,
            ",",
            y,
            ",",
            s,
            ",",
            wy,
            ",",
            JuMP.value(vExportRow[(e, c, r, y, s), wy]),
        )
    end
end;
close(fvExportRow);

fvImportRowCum = open("output/vImportRowCum.csv", "w");
println(fvImportRowCum, "imp,comm,value");
for (i, c) in mImpComm
    if JuMP.value(vImportRowCum[(i, c)]) != 0
        println(fvImportRowCum, i, ",", c, ",", JuMP.value(vImportRowCum[(i, c)]))
    end
end;
close(fvImportRowCum);

fvImportRow = open("output/vImportRow.csv", "w");
println(fvImportRow, "imp,comm,region,year,timeslice,wyear,value");
for (i, c, r, y, s) in mImportRow, wy in wyear
    if JuMP.value(vImportRow[(i, c, r, y, s), wy]) != 0
        println(
            fvImportRow,
            i,
            ",",
            c,
            ",",
            r,
            ",",
            y,
            ",",
            s,
            ",",
            wy,
            ",",
            JuMP.value(vImportRow[(i, c, r, y, s), wy]),
        )
    end
end;
close(fvImportRow);

fvTradeCap = open("output/vTradeCap.csv", "w");
println(fvTradeCap, "trade,year,value");
for (t1, y) in mTradeSpan
    if JuMP.value(vTradeCap[(t1, y)]) != 0
        println(fvTradeCap, t1, ",", y, ",", JuMP.value(vTradeCap[(t1, y)]))
    end
end;
close(fvTradeCap);

fvTradeInv = open("output/vTradeInv.csv", "w");
println(fvTradeInv, "trade,region,year,value");
for (t1, r, y) in mTradeEac
    if JuMP.value(vTradeInv[(t1, r, y)]) != 0
        println(fvTradeInv, t1, ",", r, ",", y, ",", JuMP.value(vTradeInv[(t1, r, y)]))
    end
end;
close(fvTradeInv);

fvTradeNewCap = open("output/vTradeNewCap.csv", "w");
println(fvTradeNewCap, "trade,year,value");
for (t1, y) in mTradeNew
    if JuMP.value(vTradeNewCap[(t1, y)]) != 0
        println(fvTradeNewCap, t1, ",", y, ",", JuMP.value(vTradeNewCap[(t1, y)]))
    end
end;
close(fvTradeNewCap);

fvTotalUserCosts = open("output/vTotalUserCosts.csv", "w");
println(fvTotalUserCosts, "region,year,value");
for (r, y) in mvTotalUserCosts
    if JuMP.value(vTotalUserCosts[(r, y)]) != 0
        println(fvTotalUserCosts, r, ",", y, ",", JuMP.value(vTotalUserCosts[(r, y)]))
    end
end;
close(fvTotalUserCosts);

fvStorageOutStockCap = open("output/vStorageOutStockCap.csv", "w");
println(fvStorageOutStockCap, "stg,region,year,value");
for (st1, r, y) in mStorageOutCap
    if JuMP.value(vStorageOutStockCap[(st1, r, y)]) != 0
        println(fvStorageOutStockCap, st1, ",", r, ",", y, ",", JuMP.value(vStorageOutStockCap[(st1, r, y)]))
    end
end;
close(fvStorageOutStockCap);
fvStorageOutRetiredStock = open("output/vStorageOutRetiredStock.csv", "w");
println(fvStorageOutRetiredStock, "stg,region,year,value");
for (st1, r, y) in mvStorageRetiredStock
    if JuMP.value(vStorageOutRetiredStock[(st1, r, y)]) != 0
        println(fvStorageOutRetiredStock, st1, ",", r, ",", y, ",", JuMP.value(vStorageOutRetiredStock[(st1, r, y)]))
    end
end;
close(fvStorageOutRetiredStock);
fvStorageOutRetiredNewCap = open("output/vStorageOutRetiredNewCap.csv", "w");
println(fvStorageOutRetiredNewCap, "stg,region,year,yearp,value");
for (st1, r, y, yp) in mvStorageRetiredNewCap
    if JuMP.value(vStorageOutRetiredNewCap[(st1, r, y, yp)]) != 0
        println(fvStorageOutRetiredNewCap, st1, ",", r, ",", y, ",", yp, ",", JuMP.value(vStorageOutRetiredNewCap[(st1, r, y, yp)]))
    end
end;
close(fvStorageOutRetiredNewCap);
fvStorageInpStockCap = open("output/vStorageInpStockCap.csv", "w");
println(fvStorageInpStockCap, "stg,region,year,value");
for (st1, r, y) in mStorageInpCap
    if JuMP.value(vStorageInpStockCap[(st1, r, y)]) != 0
        println(fvStorageInpStockCap, st1, ",", r, ",", y, ",", JuMP.value(vStorageInpStockCap[(st1, r, y)]))
    end
end;
close(fvStorageInpStockCap);
fvStorageInpRetiredStock = open("output/vStorageInpRetiredStock.csv", "w");
println(fvStorageInpRetiredStock, "stg,region,year,value");
for (st1, r, y) in mvStorageRetiredStock
    if JuMP.value(vStorageInpRetiredStock[(st1, r, y)]) != 0
        println(fvStorageInpRetiredStock, st1, ",", r, ",", y, ",", JuMP.value(vStorageInpRetiredStock[(st1, r, y)]))
    end
end;
close(fvStorageInpRetiredStock);
fvStorageInpRetiredNewCap = open("output/vStorageInpRetiredNewCap.csv", "w");
println(fvStorageInpRetiredNewCap, "stg,region,year,yearp,value");
for (st1, r, y, yp) in mvStorageRetiredNewCap
    if JuMP.value(vStorageInpRetiredNewCap[(st1, r, y, yp)]) != 0
        println(fvStorageInpRetiredNewCap, st1, ",", r, ",", y, ",", yp, ",", JuMP.value(vStorageInpRetiredNewCap[(st1, r, y, yp)]))
    end
end;
close(fvStorageInpRetiredNewCap);
fvStorageStgStockCap = open("output/vStorageStgStockCap.csv", "w");
println(fvStorageStgStockCap, "stg,region,year,value");
for (st1, r, y) in mStorageStgCap
    if JuMP.value(vStorageStgStockCap[(st1, r, y)]) != 0
        println(fvStorageStgStockCap, st1, ",", r, ",", y, ",", JuMP.value(vStorageStgStockCap[(st1, r, y)]))
    end
end;
close(fvStorageStgStockCap);
fvStorageStgRetiredStock = open("output/vStorageStgRetiredStock.csv", "w");
println(fvStorageStgRetiredStock, "stg,region,year,value");
for (st1, r, y) in mvStorageRetiredStock
    if JuMP.value(vStorageStgRetiredStock[(st1, r, y)]) != 0
        println(fvStorageStgRetiredStock, st1, ",", r, ",", y, ",", JuMP.value(vStorageStgRetiredStock[(st1, r, y)]))
    end
end;
close(fvStorageStgRetiredStock);
fvStorageStgRetiredNewCap = open("output/vStorageStgRetiredNewCap.csv", "w");
println(fvStorageStgRetiredNewCap, "stg,region,year,yearp,value");
for (st1, r, y, yp) in mvStorageRetiredNewCap
    if JuMP.value(vStorageStgRetiredNewCap[(st1, r, y, yp)]) != 0
        println(fvStorageStgRetiredNewCap, st1, ",", r, ",", y, ",", yp, ",", JuMP.value(vStorageStgRetiredNewCap[(st1, r, y, yp)]))
    end
end;
close(fvStorageStgRetiredNewCap);
fvStorageRetCost = open("output/vStorageRetCost.csv", "w");
println(fvStorageRetCost, "stg,region,year,value");
for (st1, r, y) in mStorageRetCost
    if JuMP.value(vStorageRetCost[(st1, r, y)]) != 0
        println(fvStorageRetCost, st1, ",", r, ",", y, ",", JuMP.value(vStorageRetCost[(st1, r, y)]))
    end
end;
close(fvStorageRetCost);
fvTradeStockCap = open("output/vTradeStockCap.csv", "w");
println(fvTradeStockCap, "trade,year,value");
for (t1, y) in mTradeSpan
    if JuMP.value(vTradeStockCap[(t1, y)]) != 0
        println(fvTradeStockCap, t1, ",", y, ",", JuMP.value(vTradeStockCap[(t1, y)]))
    end
end;
close(fvTradeStockCap);

fvTradePhaseOut = open("output/vTradePhaseOut.csv", "w");
println(fvTradePhaseOut, "trade,year,value");
for (t1, y) in mvTradePhaseOut
    if JuMP.value(vTradePhaseOut[(t1, y)]) != 0
        println(fvTradePhaseOut, t1, ",", y, ",", JuMP.value(vTradePhaseOut[(t1, y)]))
    end
end;
close(fvTradePhaseOut);

fvTradeStockPhaseOut = open("output/vTradeStockPhaseOut.csv", "w");
println(fvTradeStockPhaseOut, "trade,year,value");
for (t1, y) in mvTradePhaseOut
    if JuMP.value(vTradeStockPhaseOut[(t1, y)]) != 0
        println(fvTradeStockPhaseOut, t1, ",", y, ",", JuMP.value(vTradeStockPhaseOut[(t1, y)]))
    end
end;
close(fvTradeStockPhaseOut);
fvTradeRetiredStock = open("output/vTradeRetiredStock.csv", "w");
println(fvTradeRetiredStock, "trade,year,value");
for (t1, y) in mvTradeRetiredStock
    if JuMP.value(vTradeRetiredStock[(t1, y)]) != 0
        println(fvTradeRetiredStock, t1, ",", y, ",", JuMP.value(vTradeRetiredStock[(t1, y)]))
    end
end;
close(fvTradeRetiredStock);
fvTradeRetiredNewCap = open("output/vTradeRetiredNewCap.csv", "w");
println(fvTradeRetiredNewCap, "trade,year,yearp,value");
for (t1, y, yp) in mvTradeRetiredNewCap
    if JuMP.value(vTradeRetiredNewCap[(t1, y, yp)]) != 0
        println(fvTradeRetiredNewCap, t1, ",", y, ",", yp, ",", JuMP.value(vTradeRetiredNewCap[(t1, y, yp)]))
    end
end;
close(fvTradeRetiredNewCap);
fvTradeRetCost = open("output/vTradeRetCost.csv", "w");
println(fvTradeRetCost, "trade,region,year,value");
for (t1, r, y) in mTradeRetCost
    if JuMP.value(vTradeRetCost[(t1, r, y)]) != 0
        println(fvTradeRetCost, t1, ",", r, ",", y, ",", JuMP.value(vTradeRetCost[(t1, r, y)]))
    end
end;
close(fvTradeRetCost);
fvTechPhaseOut = open("output/vTechPhaseOut.csv", "w");
println(fvTechPhaseOut, "tech,region,year,value");
for (t, r, y) in mvTechPhaseOut
    if JuMP.value(vTechPhaseOut[(t, r, y)]) != 0
        println(fvTechPhaseOut, t, ",", r, ",", y, ",", JuMP.value(vTechPhaseOut[(t, r, y)]))
    end
end;
close(fvTechPhaseOut);
fvStoragePhaseOut = open("output/vStoragePhaseOut.csv", "w");
println(fvStoragePhaseOut, "stg,region,year,value");
for (st1, r, y) in mvStoragePhaseOut
    if JuMP.value(vStoragePhaseOut[(st1, r, y)]) != 0
        println(fvStoragePhaseOut, st1, ",", r, ",", y, ",", JuMP.value(vStoragePhaseOut[(st1, r, y)]))
    end
end;
close(fvStoragePhaseOut);

fvStorageStockPhaseOut = open("output/vStorageStockPhaseOut.csv", "w");
println(fvStorageStockPhaseOut, "stg,region,year,value");
for (st1, r, y) in mvStoragePhaseOut
    if JuMP.value(vStorageStockPhaseOut[(st1, r, y)]) != 0
        println(fvStorageStockPhaseOut, st1, ",", r, ",", y, ",", JuMP.value(vStorageStockPhaseOut[(st1, r, y)]))
    end
end;
close(fvStorageStockPhaseOut);
vrb_list = open("output/variable_list.csv", "w");
println(vrb_list, "value");
println(vrb_list, "vTechInv");
println(vrb_list, "vTechEac");
println(vrb_list, "vTechRetCost");
println(vrb_list, "vTechPhaseOut");
println(vrb_list, "vStoragePhaseOut");
println(vrb_list, "vStorageStockPhaseOut");
println(vrb_list, "vStorageOutStockCap");
println(vrb_list, "vStorageOutRetiredStock");
println(vrb_list, "vStorageOutRetiredNewCap");
println(vrb_list, "vStorageInpStockCap");
println(vrb_list, "vStorageInpRetiredStock");
println(vrb_list, "vStorageInpRetiredNewCap");
println(vrb_list, "vStorageStgStockCap");
println(vrb_list, "vStorageStgRetiredStock");
println(vrb_list, "vStorageStgRetiredNewCap");
println(vrb_list, "vStorageRetCost");
println(vrb_list, "vTradeStockCap");
println(vrb_list, "vTradePhaseOut");
println(vrb_list, "vTradeStockPhaseOut");
println(vrb_list, "vTradeRetiredStock");
println(vrb_list, "vTradeRetiredNewCap");
println(vrb_list, "vTradeRetCost");
println(vrb_list, "vTechFixom");
println(vrb_list, "vTechVarom");
println(vrb_list, "vSupCost");
println(vrb_list, "vEmsFuelTot");
println(vrb_list, "vBalance");
println(vrb_list, "vTotalCost");
println(vrb_list, "vObjective");
println(vrb_list, "vTaxCost");
println(vrb_list, "vSubsCost");
println(vrb_list, "vAggOutTot");
println(vrb_list, "vDummyImportCost");
println(vrb_list, "vDummyExportCost");
println(vrb_list, "vStorageFixom");
println(vrb_list, "vStorageVarom");
println(vrb_list, "vStorageShortCost");
println(vrb_list, "vTradeEac");
println(vrb_list, "vTradeFixom");
println(vrb_list, "vImportIrCost");
println(vrb_list, "vExportIrCost");
println(vrb_list, "vImportRowCost");
println(vrb_list, "vExportRowCost");
println(vrb_list, "vTechNewCap");
println(vrb_list, "vTechStockCap");
println(vrb_list, "vTechStockPhaseOut");
println(vrb_list, "vTechRetiredStock");
println(vrb_list, "vTechRetiredNewCap");
println(vrb_list, "vTechCap");
println(vrb_list, "vTechAct");
println(vrb_list, "vTechInp");
println(vrb_list, "vTechOut");
println(vrb_list, "vTechAInp");
println(vrb_list, "vTechAOut");
println(vrb_list, "vSupOut");
println(vrb_list, "vSupReserve");
println(vrb_list, "vDemInp");
println(vrb_list, "vOutTot");
println(vrb_list, "vInpTot");
println(vrb_list, "vSupOutTot");
println(vrb_list, "vTechInpTot");
println(vrb_list, "vTechOutTot");
println(vrb_list, "vStorageInpTot");
println(vrb_list, "vStorageOutTot");
println(vrb_list, "vStorageAInp");
println(vrb_list, "vStorageAOut");
println(vrb_list, "vDummyImport");
println(vrb_list, "vDummyExport");
println(vrb_list, "vStorageInp");
println(vrb_list, "vStorageOut");
println(vrb_list, "vStorageLevel");
println(vrb_list, "vStorageShort");
println(vrb_list, "vStorageInv");
println(vrb_list, "vStorageEac");
println(vrb_list, "vStorageOutCap");
println(vrb_list, "vStorageStgCap");
println(vrb_list, "vStorageStgNewCap");
println(vrb_list, "vStorageInpCap");
println(vrb_list, "vStorageInpNewCap");
println(vrb_list, "vStorageOutNewCap");
println(vrb_list, "vImportTot");
println(vrb_list, "vExportTot");
println(vrb_list, "vTradeIr");
println(vrb_list, "vTradeIrAInp");
println(vrb_list, "vTradeIrAInpTot");
println(vrb_list, "vTradeIrAOut");
println(vrb_list, "vTradeIrAOutTot");
println(vrb_list, "vExportRowCum");
println(vrb_list, "vExportRow");
println(vrb_list, "vImportRowCum");
println(vrb_list, "vImportRow");
println(vrb_list, "vTradeCap");
println(vrb_list, "vTradeInv");
println(vrb_list, "vTradeNewCap");
println(vrb_list, "vTotalUserCosts");

close(vrb_list);
raw_data = open("output/raw_data_set.csv", "w");
println(raw_data, "set,value");
for rr in comm
    println(raw_data, "comm,", rr)
end
for rr in region
    println(raw_data, "region,", rr)
end
for rr in year
    println(raw_data, "year,", rr)
end
for rr in timeslice
    println(raw_data, "timeslice,", rr)
end
for rr in sup
    println(raw_data, "sup,", rr)
end
for rr in dem
    println(raw_data, "dem,", rr)
end
for rr in tech
    println(raw_data, "tech,", rr)
end
for rr in stg
    println(raw_data, "stg,", rr)
end
for rr in trade
    println(raw_data, "trade,", rr)
end
for rr in expp
    println(raw_data, "expp,", rr)
end
for rr in imp
    println(raw_data, "imp,", rr)
end
for rr in group
    println(raw_data, "group,", rr)
end
for rr in weather
    println(raw_data, "weather,", rr)
end
for rr in levy
    println(raw_data, "levy,", rr)
end
for rr in tier
    println(raw_data, "tier,", rr)
end
for rr in wyear
    println(raw_data, "wyear,", rr)
end

close(raw_data);
