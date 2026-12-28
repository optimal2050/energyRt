# Create new model object

Create new model object

## Usage

``` r
newModel(name = "", desc = "", ...)

# S4 method for class 'model'
setHorizon(obj, ...)

# S4 method for class 'model'
getHorizon(obj)
```

## Arguments

- name:

  name of the model

- desc:

  free-text description of the model.

- ...:

  configuration parameters (see class config) and model elements
  (classes commodity, technology, etc.). `weatherYear = 2019:2025` (or
  `wyear =`) declares the weather years of the model, whose series the
  `weather` objects hold in the `wyear` column of their tables; named,
  `c("2019" = 1, "2020" = 3)`, the values are their weights. A list
  gives them by milestone: `list("2025" = 2025, "2040" = 2019:2020)`
  holds 2025 for the milestones before 2040, and an unnamed element
  covers every milestone not named. See `interpolate_model(wyear = )`.

- obj:

  a `model` object (the `setHorizon` / `getHorizon` methods).

## Value

model object containing model elements (`@data`) and configuration
(`@config`)

## Examples

``` r
if (FALSE) { # \dontrun{
mod <- newModel(
  name = "MyModel",
  desc = "My first model",
  data = model_repository,
  discount = 0.05,
  horizon = newHorizon(period = 2020:2050,
                       intervals = rep(5, 10)),
  calendar = en_calendars$d365_h24
  )
} # }
```
