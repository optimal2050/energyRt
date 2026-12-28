# Process and commodity scales

Two nested scales of a model or a scenario, beside its calendar and its
geoscale. The commodity scale says what a commodity is, the process
scale what a process does. Both are
[`NestedScale`](https://optimal2050.github.io/nestedscales/r/reference/NestedScale.html)
objects, built from the model's own objects: classes, inputs and
outputs, units and descriptions.

- commodities: `kind > category > carrier > type > comm`;

- processes: `block > flow > carrier > sector > type > process`.

`block` and `flow` are the rows of an energy balance. `sector` and
`type` cut across them, with the names of the `processes` palette of
energypal; `category`, `carrier` and `type` of a commodity are those of
its `carriers` palette. A level that has no member in the model is left
out.

`getCommodityScale()` and `getProcessScale()` return the stored scale,
or build one. `setCommodityScale()` and `setProcessScale()` build,
correct, replace or remove the stored one.

## Usage

``` r
getCommodityScale(object, template = NULL)

getProcessScale(object, template = NULL)

setCommodityScale(object, scale, map = NULL, template = NULL)

setProcessScale(object, scale, map = NULL, template = NULL)
```

## Arguments

- object:

  a `model` or a `scenario`.

- template:

  name of a shipped template, path of a YAML file, or a list read from
  one. The default is `"energy_balance"`, or the template of the stored
  scale. In the `get` functions a template builds the scale anew,
  without the stored one.

- scale:

  a finished `NestedScale` with the names of the commodities or
  processes on its lowest level, or `NULL` to remove the stored scale.
  When neither `scale` nor `map` is given, the scale is built and
  stored.

- map:

  data.frame with the corrections of single objects: the column `comm`
  or `process`, and one column for every level to correct. The levels
  above follow, and so do `sector` and `type` when the flow or the
  carrier changes. A column with another name is a new level with
  members of your own. In a scenario `process` may also name the
  declared process, for all its variants.

## Value

`getCommodityScale()` and `getProcessScale()`: a `NestedScale`;
[`as.data.frame()`](https://rdrr.io/r/base/as.data.frame.html) gives its
table. `setCommodityScale()` and `setProcessScale()`: `object` with the
scale stored.

## Details

[`interpolate_model()`](https://energyRt.org/reference/interpolate_model.md)
stores both scales in the scenario: those of the model, or the automatic
ones. In a scenario the lowest level holds the names the solver uses,
and the level `base` above them the declared process, see
[`getVariants()`](https://energyRt.org/reference/getVariants.md).
Corrections made in a scenario are kept when it is interpolated again.

An object added to the model after its scale was stored is assigned
automatically, an object that is gone is left out.

What cannot be assigned goes to `Other` and is named in a message, as is
a power plant whose carrier is not known.

`getData(proframe =, commframe =)` sums results to the frames of the
scales, see [`getData()`](https://energyRt.org/reference/getData.md).

The scales are kept in the `misc` slot of the model's `config` and of
the scenario. They are not a part of the model's inputs and do not
change its hash, unless a constraint selects its processes or
commodities by them, see
[`newConstraint()`](https://energyRt.org/reference/newConstraint.md).

## Examples

``` r
# \donttest{
mod <- build_topia(as = "model")
#> build_topia: the shipped model
#>   regions    12 of 12
#>   calendar   d365_h24, 8760 timeslices
#>   objects    57: trade 17, commodity 11, technology 9, supply 8, weather 4, import 3, storage 3, demand 1, export 1
getCommodityScale(mod)
as.data.frame(getProcessScale(mod))
#>               block              flow     carrier               sector
#> 1            Supply        Production  FossilCoal                 <NA>
#> 2            Supply        Production   FossilGas                 <NA>
#> 3            Supply        Production   Bioenergy                 <NA>
#> 4            Supply        Production   Bioenergy                 <NA>
#> 8            Supply        Production       Hydro                 <NA>
#> 5            Supply        Production     Nuclear                 <NA>
#> 9            Supply           Imports  FossilCoal                 <NA>
#> 10           Supply           Imports   FossilGas                 <NA>
#> 24           Supply           Exports    Hydrogen                 <NA>
#> 12   Transformation ElectricityPlants  FossilCoal        ElectricPower
#> 13   Transformation ElectricityPlants   FossilGas        ElectricPower
#> 19   Transformation ElectricityPlants   Bioenergy        ElectricPower
#> 17   Transformation ElectricityPlants       Hydro        ElectricPower
#> 18   Transformation ElectricityPlants       Hydro        ElectricPower
#> 16   Transformation ElectricityPlants        Wind        ElectricPower
#> 15   Transformation ElectricityPlants       Solar        ElectricPower
#> 20   Transformation ElectricityPlants  Geothermal        ElectricPower
#> 14   Transformation ElectricityPlants     Nuclear        ElectricPower
#> 22   Transformation    HydrogenPlants Electricity EnergyTransformation
#> 21   Transformation           Storage Electricity        ElectricPower
#> 23   Transformation           Storage    Hydrogen        ElectricPower
#> 39        Transfers      Transmission  FossilCoal         Transmission
#> 40        Transfers      Transmission  FossilCoal         Transmission
#> 41        Transfers      Transmission   FossilGas         Transmission
#> 25        Transfers      Transmission Electricity         Transmission
#> 26        Transfers      Transmission Electricity         Transmission
#> 27        Transfers      Transmission Electricity         Transmission
#> 28        Transfers      Transmission Electricity         Transmission
#> 29        Transfers      Transmission Electricity         Transmission
#> 30        Transfers      Transmission Electricity         Transmission
#> 31        Transfers      Transmission Electricity         Transmission
#> 32        Transfers      Transmission Electricity         Transmission
#> 33        Transfers      Transmission Electricity         Transmission
#> 34        Transfers      Transmission Electricity         Transmission
#> 35        Transfers      Transmission Electricity         Transmission
#> 36        Transfers      Transmission Electricity         Transmission
#> 37        Transfers      Transmission Electricity         Transmission
#> 38        Transfers      Transmission Electricity         Transmission
#> 42 FinalConsumption      NotSpecified Electricity                 <NA>
#> 11         Unserved          Unserved Electricity                 <NA>
#> 6         NonEnergy         Resources        <NA>                 <NA>
#> 7         NonEnergy         Resources        <NA>                 <NA>
#>                  type         process
#> 1                <NA>         SUP_COA
#> 2                <NA>         SUP_GAS
#> 3                <NA>         SUP_BIO
#> 4                <NA>         SUP_WST
#> 8                <NA>         RES_HYD
#> 5                <NA>         SUP_NUC
#> 9                <NA>         IMP_COA
#> 10               <NA>         IMP_GAS
#> 24               <NA>          EXP_H2
#> 12          CoalFired            ECOA
#> 13           GasFired            EGAS
#> 19            Biomass            EBIO
#> 17              Hydro            EHYD
#> 18              Hydro         STG_HYD
#> 16               Wind            EWIN
#> 15              Solar            ESOL
#> 20         Geothermal            EGEO
#> 14            Nuclear            ENUC
#> 22 HydrogenProduction           H2PEM
#> 21            Storage         STG_ELC
#> 23            Storage          STG_H2
#> 39               <NA>   TBD_COA_Z4_Z3
#> 40               <NA>   TBD_COA_Z4_Z5
#> 41       GasPipelines   TBD_GAS_Z2_Z3
#> 25    Interconnectors TBD_ELC_R02_R03
#> 26    Interconnectors TBD_ELC_R02_R05
#> 27    Interconnectors TBD_ELC_R04_R05
#> 28    Interconnectors TBD_ELC_R04_R06
#> 29    Interconnectors TBD_ELC_R05_R06
#> 30    Interconnectors TBD_ELC_R02_R07
#> 31    Interconnectors TBD_ELC_R03_R07
#> 32    Interconnectors TBD_ELC_R05_R07
#> 33    Interconnectors TBD_ELC_R07_R08
#> 34    Interconnectors TBD_ELC_R08_R09
#> 35    Interconnectors TBD_ELC_R06_R10
#> 36    Interconnectors TBD_ELC_R09_R10
#> 37    Interconnectors TBD_ELC_R10_R11
#> 38    Interconnectors TBD_ELC_R11_R12
#> 42               <NA>         DEM_ELC
#> 11               <NA>            VOLL
#> 6                <NA>       RES_LANDS
#> 7                <NA>       RES_LANDW

# correct one process, and add a level of your own
mod <- setProcessScale(mod, map = data.frame(process = "EBIO",
                                             flow = "CHPPlants"))
mod <- setProcessScale(mod, map = data.frame(process = c("ECOA", "EGAS"),
                                             ets = "ETS"))
getProcessScale(mod)
#> NestedScale: process
#> Description: Energy balance: processes 
#> Frames (6, coarsest first):
#>   - block (6)
#>     - flow (11)
#>       - carrier (10)  [2 member unassigned]
#>         - sector (3)  [13 member unassigned]
#>           - type (12)  [15 member unassigned]
#>             - ets (1)  [40 member unassigned]
#> Leaves: 42
#> Labels: block [label], flow [label], carrier [label], sector [label] (default: label)

# back to the automatic one
mod <- setProcessScale(mod, NULL)
# }
```
