# Inline a GAMS model's `$include` files into one self-contained string

Recursively splices the contents of every `$include "file"` /
`$batinclude` directive in `main` (resolved against `base_dir`) into a
single GAMS source string. Use it to bundle a *text-mode* energyRt GAMS
scenario (model plus the `$include`d text data files) for submission to
NEOS with **no input GDX** and no local GAMS install.

Base64 of the file's own bytes. NEOS decodes the base64 and writes the
result straight to `in.gdx` in the job workspace – it does not
decompress – so a gzipped payload arrives as gzip data and GAMS reports
*"File not recognized as a GDX file"*. Measured against the live server
2026-11-26.

Size is handled by the GDX itself, not by this function:
`.write_gdx_list()` writes a COMPRESSED gdx (GAMS reads that
transparently), which is what keeps an hourly model inside NEOS's ~16 MB
job-input cap – the same data inlined as GAMS text runs to hundreds of
MB.

## Usage

``` r
neos_gdx_payload(path)
```

## Arguments

- path:

  path to a `.gdx` file.

- main:

  path to the top GAMS file (e.g. `energyRt.gms`).

- base_dir:

  directory includes are resolved against (default: dir of `main`).

- flatten:

  logical; strip the `input/` and `output/` path prefixes so the job
  runs in NEOS's flat workspace (default `TRUE`).

## Value

a single character string: the fully inlined GAMS source.

A single base64 string.

## See also

Other solver: [`en_check`](https://energyRt.org/reference/en_check.md),
[`en_check_packages()`](https://energyRt.org/reference/en_check_packages.md),
[`en_install_deps()`](https://energyRt.org/reference/en_install_deps.md),
[`en_install_python_deps()`](https://energyRt.org/reference/en_install_python_deps.md),
[`en_setup()`](https://energyRt.org/reference/en_setup.md),
[`get_default_solver()`](https://energyRt.org/reference/default_solver.md),
[`get_neos_email()`](https://energyRt.org/reference/neos_email.md),
[`neos`](https://energyRt.org/reference/neos.md),
[`neos_build_gams_text_job()`](https://energyRt.org/reference/neos_build_gams_text_job.md),
[`neos_build_gams_xml()`](https://energyRt.org/reference/neos_build_gams_xml.md),
[`neos_job`](https://energyRt.org/reference/neos_job.md),
[`set_solver_path()`](https://energyRt.org/reference/solver_path.md)
