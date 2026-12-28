# Build a process object from a spec

Reads, validates, and evaluates the constructor call described by the
spec —
[`newTechnology()`](https://energyRt.org/reference/technology.md),
[`newStorage()`](https://energyRt.org/reference/storage.md) or
[`newTrade()`](https://energyRt.org/reference/newTrade.md) according to
the spec's `class`. Errors in the issue report stop the build (warnings
are shown).

## Usage

``` r
process_from_spec(spec, strict = FALSE)
```

## Arguments

- spec:

  Path or list (see
  [`read_process_spec()`](https://energyRt.org/reference/read_process_spec.md)).

- strict:

  Stop on warnings too? Default `FALSE`.

## Value

A `technology`, `storage` or `trade` object.

## See also

Other process spec:
[`process_spec_code()`](https://energyRt.org/reference/process_spec_code.md),
[`process_spec_issues()`](https://energyRt.org/reference/process_spec_issues.md),
[`process_to_spec()`](https://energyRt.org/reference/process_to_spec.md),
[`read_process_spec()`](https://energyRt.org/reference/read_process_spec.md)

## Examples

``` r
f <- system.file("techspec", "examples", "coal_power.yml",
                 package = "energyRt")
if (nzchar(f)) process_from_spec(f)
#> <technology> ECOA
#> Coal condensing power plant
#> GW / PJ / MUSD | cap2act 31.536
#> 
#> input  [1 x 4]
#>    comm unit
#> 1:  COA   PJ
#> unused: group, combustion
#> 
#> output  [1 x 3]
#>    comm unit
#> 1:  ELC   PJ
#> unused: group
#> 
#> aux  [1 x 2]
#>    acomm unit
#> 1:   CO2   kt
#> 
#> units  [1 x 4]
#>    capacity activity currency
#> 1:       GW       PJ     MUSD
#> unused: use
#> 
#> ceff  [2 x 16]
#>    comm cinp2use use2cact cact2cout
#> 1:  COA        1       NA        NA
#> 2:  ELC       NA     0.35         1
#> unused: vintage, cluster, region, year, timeslice, cinp2ginp, grp.share.lo,
#>   grp.share.up, grp.share.fx, afc.lo, afc.up, afc.fx
#> 
#> aeff  [1 x 21]
#>    acomm comm cinp2aout
#> 1:   CO2  COA        96
#> unused: vintage, cluster, region, year, timeslice, cinp2ainp, cout2ainp,
#>   cout2aout, act2ainp, act2aout, cap2ainp, cap2aout, ncap2ainp, ncap2aout,
#>   pho2ainp, pho2aout, ret2ainp, ret2aout
#> 
#> af  [1 x 10]
#>    af.up
#> 1:   0.9
#> unused: vintage, cluster, region, year, timeslice, af.lo, af.fx, rampup,
#>   rampdown
#> 
#> fixom  [1 x 5]
#>    fixom
#> 1:    30
#> unused: vintage, cluster, region, year
#> 
#> invcost  [1 x 9]
#>    invcost
#> 1:    1500
#> unused: vintage, cluster, region, year, wacc, payback, eac, retcost
#> 
#> vintage  [1 x 6]
#>    olife
#> 1:    40
#> unused: vintage, region, cluster, start, end
```
