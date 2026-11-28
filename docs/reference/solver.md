# Set the GAMS directory

This (optional) function sets path to GAMS directory to R-options. It
might be useful if for the cases when several different version (and
licenses) of GAMS installed, to easily switch between them. If GAMS path
is not set, the default system GAMS-path (OS environment variables) is
used instead. GDX input/output needs no path of its own: it goes through
the `gamstransfer` package, in-process.

## Usage

``` r
set_gams_path(path = NULL)

get_gams_path()

set_glpk_path(path = NULL)

get_glpk_path()

set_julia_path(path = NULL)

get_julia_path()

set_python_path(path = NULL)

get_python_path()
```

## Arguments

- path:

  character path to the python installation. If NULL, the global
  operation path is used.

## Value

Sets path to GAMS library in R-options

The current path to GAMS library, set in R-options

sets the path to the GLPK library in R options and returns NULL.

returns the path to the GLPK library.

Sets the path to Julia installation in the energyRt environment options
and returns NULL.

character. Path to Julia installation.

Writes or reads the path to python installation or environment to/from
`energyRt` options.

## Details

By default energyRt uses the GLPK binary bundled by the glpsol R package
when it is installed, and otherwise auto-detects the `glpsol` executable
on the session `PATH` (via
[`base::Sys.which()`](https://rdrr.io/r/base/Sys.which.html)). On
Windows the latter picks up the copy **bundled with Rtools** (Rtools
ships the GLPK dev kit), so an Rtools user needs no separate install.
Use `set_glpk_path()` only to point at a standalone GLPK installation,
which then takes precedence over auto-detection.

## Examples

``` r
# set_gams_path("C:/GAMS/win64/32.2/")

# get_gams_path()
if (FALSE) { # \dontrun{
set_glpk_path("/usr/local/bin/glpk") # Linux & Mac
set_glpk_path("C:/Program Files/glpk/bin") # Windows
get_glpk_path()
} # }
if (FALSE) { # \dontrun{
set_julia_path("C:/Program Files/Julia-1.10.1/bin/")
get_julia_path()
} # }
if (FALSE) { # \dontrun{
set_python_path("C:/Python3")
set_python_path()
get_python_path()
} # }
```
