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
#> <technology> ECOA -- Coal condensing power plant
#>   GW / PJ / MUSD | cap2act 31.536
#> 
#> input  [1 x 2, 2 empty columns hidden]
#>    comm unit
#> 1:  COA   PJ
#> 
#> output  [1 x 2, 1 empty column hidden]
#>    comm unit
#> 1:  ELC   PJ
#> 
#> aux  [1 x 2]
#>    acomm unit
#> 1:   CO2   kt
#> 
#> units  [1 x 3, 1 empty column hidden]
#>    capacity activity currency
#> 1:       GW       PJ     MUSD
#> 
#> ceff  [2 x 4, 12 empty columns hidden]
#>    comm cinp2use use2cact cact2cout
#> 1:  COA        1       NA        NA
#> 2:  ELC       NA     0.35         1
#> 
#> aeff  [1 x 3, 18 empty columns hidden]
#>    acomm comm cinp2aout
#> 1:   CO2  COA        96
#> 
#> af  [1 x 1, 9 empty columns hidden]
#>    af.up
#> 1:   0.9
#> 
#> fixom  [1 x 1, 4 empty columns hidden]
#>    fixom
#> 1:    30
#> 
#> invcost  [1 x 1, 8 empty columns hidden]
#>    invcost
#> 1:    1500
#> 
#> vintage  [1 x 1, 5 empty columns hidden]
#>    olife
#> 1:    40
```
