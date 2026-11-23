# Write a scenario's model, or anything else

`write()` is [`base::write()`](https://rdrr.io/r/base/write.html)
promoted to an S4 generic so a scenario can be written with the bare
stage verb – the short form of
[`write_model()`](https://energyRt.org/reference/write_model.md), and
the spelling an object-first binding (R6, Python) uses with the receiver
on the left. Everything that is not a scenario goes to
[`base::write()`](https://rdrr.io/r/base/write.html) unchanged.

## Usage

``` r
write(x, ...)

# S4 method for class 'scenario'
write(x, ...)
```

## Arguments

- x:

  a scenario, or any object
  [`base::write()`](https://rdrr.io/r/base/write.html) accepts.

- ...:

  for a scenario, arguments passed to
  [`write_model()`](https://energyRt.org/reference/write_model.md);
  otherwise passed to
  [`base::write()`](https://rdrr.io/r/base/write.html).

## Value

For a scenario, the scenario with its model written. Otherwise what
[`base::write()`](https://rdrr.io/r/base/write.html) returns (invisibly
`NULL`).

## Details

The generic carries `...` rather than
[`base::write()`](https://rdrr.io/r/base/write.html)'s own formals,
because a scenario needs `solver` and `run`. A scenario has no `file`:
the destination is the run (`run = "<label>"`) or an external directory
(`solver.dir =`), so a `file` is refused rather than silently ignored.

## See also

[`write_model()`](https://energyRt.org/reference/write_model.md), the
long name; [`solve()`](https://rdrr.io/r/base/solve.html) to run it.

Other write scenario:
[`write_model()`](https://energyRt.org/reference/write_model.md)
