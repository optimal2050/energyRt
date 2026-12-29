#### methods for drawing schematic representation of processes

#' Draw a schematic representation of a process, a commodity or a weather
#'
#' A generic method for drawing a schematic representation of
#' processes-type classes, commodities and weather factors.
#'
#' @param object The object to draw: `technology`, `storage`, `trade`, `demand`, `supply`,
#' `export`, `import`, `commodity`, or `weather`.
#' @param ... Additional arguments passed to the specific method. The `trade`
#'   method takes `region` (alias `node`), the node to draw the trade process
#'   for, defaulting to the first node in the trade object.
#'
#' @family draw
#' @rdname draw
#' @return displays a schematic representation of the object, returns `NULL`.
#'
#' @export
setGeneric("draw", function(object, ...) standardGeneric("draw"))

## Constants ####
keys <- c(
  "region", "year", "timeslice", "comm", "acomm",
  # "value",
  "lab_par", "lab_txt",
  "tech", "group", "weather", "unit", "io", "parameter"
)

# fixing "no visible binding for global variable" warnings
utils::globalVariables(
  c(
    "value", "parameter", "comm", "acomm", "unit", "weather",
    "lab_par", "lab_txt", "lab_waf", "lab_wcinp", "lab_wafs",
    "lab_wafc", "lab_waf", "lab_wafs", "lab_par", "lab_txt",
    "ioname", "iotype", "group", "waf.fx", "waf.lo", "waf.up",
    "wafs.fx", "wafs.lo", "wafs.up", "wafc.fx", "wafc.lo", "wafc.up",
    "ainp", "aout", "wacinp.fx", "wacinp.lo", "wacinp.up",
    "wacout.fx", "wacout.lo", "wacout.up", "wacact.fx", "wacact.lo",
    "inp.waf.fx", "inp.waf.lo", "inp.waf.up", "out.waf.fx", "out.waf.lo", "out.waf.up",
    "src", "dst", "region", "year", "timeslice",
    "cap2act", "duration", "cap2use",
    "io", "na.omit", "grp.share.lo", "grp.share.up", "grp.share.fx",
    "val_lbl", "where", "ginp2use", "desc", "x", "y", "lab"
  )
)

# Arrow label: centred HORIZONTALLY on the arrow, sitting just ABOVE the line,
# over a semi-transparent white pad. The pad separates the label from ghost
# boxes and from neighbouring arrows on a technology with many flows.
#
# `y_line` is the ARROW's own y; this function works out where the text has to
# sit so the PAD's bottom edge clears the line by `gap`. Callers used to pass
# the text centre and guess the offset as `font_in_npc(10) * 0.34` -- but
# `font_in_npc()` returns a device-independent constant while `grobHeight()` is
# device-dependent, so the pad cleared a 7x4.2in figure by ~0.1mm and overlapped
# the line outright on a taller one. Measuring the pad here instead makes the
# clearance real on any device.
# `side` clamps long labels away from the process box: a label is centred
# on the arrow while it fits, but once wider than the arrow span it is
# shifted OUTWARD (left for input arrows, right for output arrows) so its
# inner edge never crosses the box edge at `x1`/`x0`. Overflow at the
# canvas edge is the accepted degradation.
#' @noRd
.draw_arrow_label <- function(label, x0, x1, y_line, fontsize = 10,
                              pad_alpha = 0.75, col = "black",
                              gap = grid::unit(0.8, "mm"), lwd = 2,
                              side = c("centre", "input", "output")) {
  side <- match.arg(side)
  if (length(label) == 0L || is.na(label) || !nzchar(label)) return(invisible(NULL))
  cx <- (x0 + x1) / 2
  tg0 <- grid::textGrob(label, gp = grid::gpar(fontsize = fontsize, col = col))
  pad_h <- grid::grobHeight(tg0) + grid::unit(1.0, "mm")
  # clamp: keep the label's inner edge clear of the box side of the arrow
  w_npc <- grid::convertWidth(grid::grobWidth(tg0) + grid::unit(1.6, "mm"),
                              "npc", valueOnly = TRUE)
  margin <- 0.005
  if (side == "input") {
    # box edge is at x1 (arrow points right into the box)
    inner <- cx + w_npc / 2
    if (inner > x1 - margin) cx <- x1 - margin - w_npc / 2
  } else if (side == "output") {
    # box edge is at x0 (arrow leaves the box to the right)
    inner <- cx - w_npc / 2
    if (inner < x0 + margin) cx <- x0 + margin + w_npc / 2
  }
  # half the arrow's own stroke, so `gap` is measured from the line's EDGE
  half_lwd <- grid::unit(lwd / 96 / 2, "inches")

  y <- grid::unit(y_line, "npc") + half_lwd + gap + 0.5 * pad_h
  grid::grid.rect(
    x = grid::unit(cx, "npc"), y = y,
    width  = grid::grobWidth(tg0) + grid::unit(1.6, "mm"),
    height = pad_h,
    gp = grid::gpar(fill = grDevices::rgb(1, 1, 1, pad_alpha), col = NA)
  )
  grid::grid.text(label, x = grid::unit(cx, "npc"), y = y,
                  just = c("centre", "centre"),
                  gp = grid::gpar(fontsize = fontsize, col = col))
  invisible(NULL)
}

## draw.technology ####
# One technology, one figure. This is the original `draw.technology()` body,
# unchanged except that it now forwards `...` (and therefore `newpage`) to
# `draw_process()`. `draw.technology()` below wraps it to handle vintages.
.draw_technology_one <- function(object, ..., .ghost = FALSE) {
  # commodities given after the technology tell which inputs emit when burnt
  dots <- list(...)
  is_comm <- vapply(dots, function(d) methods::is(d, "commodity"), logical(1))
  comms <- dots[is_comm]
  combustion <- .draw_combustion(object, comms)
  dots <- dots[!is_comm]
  com_inp <- object@input |>
    mutate(io = "cinp", .before = 1) |>
    rowwise() |>
    mutate(
      lab_txt = make_label(
        comm,
        in_brackets = unit,
        return_name_if_empty = TRUE,
        two_lines = FALSE
      )
    ) |>
    # add technology parameters
    left_join(object@ceff, by = "comm") |>
    pivot_longer(
      cols = matches("2"), # non-grouped-comm-params have "2" in their names
      names_to = "parameter",
      values_to = "value"
    ) |>
    filter(!grepl("cact|out", parameter)) |>
    group_by(io, comm) |>
    filter(!is.na(value) | (all(is.na(value)) & row_number() == 1)) |>
    ungroup()

  com_out <- object@output |>
    mutate(io = "cout", .before = 1) |>
    rowwise() |>
    mutate(
      lab_txt = make_label(
        comm,
        in_brackets = unit,
        return_name_if_empty = TRUE,
        two_lines = FALSE
      )
    ) |>
    # add technology parameters
    left_join(object@ceff, by = "comm") |>
    pivot_longer(
      cols = matches("2"), # non-grouped-comm-params have "2" in their names
      names_to = "parameter",
      values_to = "value"
    ) |>
    filter(grepl("cact|out", parameter)) |>
    group_by(io, comm) |>
    filter((!is.na(value)) |
      (all(is.na(value)) & row_number() == 1)) |>
    ungroup()

  com_par <- bind_rows(com_inp, com_out)


  # parameter-labels for grouped commodities
  gcom_inp <- com_inp |> filter(!is.na(group))
  gcom_out <- com_out |> filter(!is.na(group))
  gcom_par <- bind_rows(gcom_inp, gcom_out)


  if (nrow(gcom_par) > 0) {
    gcom_par <- gcom_par |>
      group_by(
        across(
          any_of(c("comm", "acomm", "group", "unit", "io", "parameter"))
        )
      ) |>
      summarise(
        val_lbl = make_label(
          paste0(unique(parameter), ":"),
          in_brackets = format_value_range(value),
          two_lines = if_else(all(grepl("use2cact", parameter)), TRUE, FALSE),
          bracket_type = NULL
        ),
        smin = if_else(all(is.na(grp.share.lo)) & all(is.na(grp.share.fx)),
                       0,
                       min(grp.share.lo, grp.share.fx, Inf, na.rm = TRUE)
        ),
        smax = if_else(all(is.na(grp.share.up)) & all(is.na(grp.share.fx)),
                       1,
                       max(grp.share.up, grp.share.fx, -Inf, na.rm = TRUE)
        ),
        share_lbl = paste0(
          paste0(
            format_number(smin),
            ",",
            format_number(smax)
          )
        ),
        lab_par = make_label(
          val_lbl,
          in_brackets = if_else(all(grepl("use2cact", parameter)),
            NA,
            share_lbl
          ),
          two_lines = TRUE,
          bracket_type = "square"
        ),
        .groups = "drop"
      ) |>
      rowwise() |>
      mutate(
        lab_par = if_else(
          grepl("use2cact", parameter),
          val_lbl,
          lab_par
        ),
        lab_txt = make_label(
          comm,
          in_brackets = unit,
          return_name_if_empty = TRUE,
          two_lines = FALSE
        )
      ) |>
      select(-val_lbl, -share_lbl) |>
      select(-any_of(c("region", "year", "timeslice")))
    gcom_par$lab_par
    gcom_par
  }

  # parameter-labels for non-grouped commodities
  # Group WITHOUT region/year/timeslice: one label per commodity+parameter, with
  # the value collapsed to a number or a range. Grouping by region produced one
  # label per region (36 for `E_CCGT` on the European model).
  ccom_par <- com_par |>
    filter(is.na(group)) |>
    group_by(across(
      any_of(setdiff(keys, c("region", "year", "timeslice")))
    )) |>
    summarise(
      lab_par = make_label(
        paste0(unique(parameter), ":"),
        in_brackets = format_value_range(value),
        two_lines = FALSE, bracket_type = NULL
      ),
      .groups = "drop"
    ) |>
    select(-any_of(c("region", "year", "timeslice")))
  ccom_par

  # auxiliary inputs ####
  aux_tbl <- object@aux |>
    full_join(object@aeff, by = "acomm")
  # a flow declared at a rate of 0 only is drawn, at 0; a zero beside another
  # rate of the same flow is not
  rate <- rowSums(abs(as.matrix(select(aux_tbl, matches("ainp|aout")))), na.rm = TRUE)
  zero_aux <- setdiff(aux_tbl$acomm, aux_tbl$acomm[rate != 0])

  ainp <- aux_tbl |>
    select(
      # any_of(c("acomm", "comm", "region", "year", "timeslice", "unit")),
      any_of(c(keys)),
      matches("ainp")
    ) |>
    rowwise() |>
    mutate(
      declared = any(!is.na(c_across(matches("ainp")))),
      ainp = sum(abs(c_across(matches("ainp"))), na.rm = TRUE)
    ) |>
    filter(ainp != 0 | (declared & acomm %in% zero_aux)) |>
    # drop numeric columns columns with all NAs
    select(-where(~ all(is.na(.)) & is.numeric(.)), -ainp, -declared) |>
    mutate(io = "ainp", .before = 1)
  ainp

  # aux outputs ####
  aout <- aux_tbl |>
    select(
      # any_of(c("acomm", "comm", "region", "year", "timeslice", "unit")),
      any_of(c(keys)),
      matches("aout")
    ) |>
    rowwise() |>
    mutate(
      declared = any(!is.na(c_across(matches("aout")))),
      aout = sum(abs(c_across(matches("aout"))), na.rm = TRUE)
    ) |>
    filter(aout != 0 | (declared & acomm %in% zero_aux)) |>
    # drop numeric columns columns with all NAs
    select(-where(~ all(is.na(.)) & is.numeric(.)), -aout, -declared) |>
    mutate(io = "aout", .before = 1)
  aout

  # aux combined
  aux <- bind_rows(ainp, aout)
  if (nrow(aux) > 0) {
    aux <- aux |>
      pivot_longer(
        cols = -any_of(c(keys)),
        names_to = "parameter",
        values_to = "value"
      ) |>
      filter(!is.na(value)) |>
      group_by(io, acomm, comm, unit, parameter) |>
      summarise(
        # One coupling can carry many rows -- a value per vintage, cluster,
        # region, year or timeslice -- and the diagram has room for one label,
        # so collapse them to a value or a range, as `ccom_par` does above.
        lab_par = make_label(
          paste0(unique(parameter), ":"),
          in_brackets = format_value_range(value),
          two_lines = FALSE,
          bracket_type = NULL
        ),
        .groups = "keep"
      ) |>
      mutate(
        lab_txt = make_label(
          acomm,
          in_brackets = unit,
          return_name_if_empty = TRUE,
          two_lines = FALSE
        ),
        lab_par = if_else(is.na(comm),
          lab_par,
          make_label(lab_par, in_brackets = comm, two_lines = TRUE)
        )
      ) |>
      ungroup()
  }

  # emissions of the burnt inputs, from the commodities given to draw()
  ems <- .draw_emissions(comms, combustion)
  if (nrow(ems) > 0) aux <- bind_rows(aux, ems)

  aux

  # weather factors
  wea <- object@weather |>
    rowwise() |>
    mutate(
      lab_wafc = if_else(
        !is.na(wafc.fx),
        # create a label with the fixed value, ignore the lo and up values
        make_label("wafc.fx:", in_brackets = wafc.fx, two_lines = FALSE),
        # "A",
        # create a label with the lo and up values
        # NA
        if_else(!is.na(wafc.lo) & !is.na(wafc.up),
          paste0("wafc.lo: ", wafc.lo, "\n", "wafc.up: ", wafc.up),
          if_else(!is.na(wafc.lo),
            # create a label with the lo value
            paste0("wafc.lo: ", wafc.lo),
            # create a label with the up value
            if_else(!is.na(wafc.up),
              paste0("wafc.up: ", wafc.up),
              # if all values are NA, return NA
              NA_character_
            )
          )
        )
      )
    ) |>
    select(-wafc.lo, -wafc.up, -wafc.fx) |>
    mutate(
      lab_waf = if_else(
        !is.na(waf.fx),
        make_label("waf.fx:", in_brackets = waf.fx, two_lines = FALSE),
        if_else(!is.na(waf.lo) & !is.na(waf.up),
          paste0("waf.lo: ", waf.lo, "\n", "waf.up: ", waf.up),
          if_else(!is.na(waf.lo),
            paste0("waf.lo: ", waf.lo),
            if_else(!is.na(waf.up),
              paste0("waf.up: ", waf.up),
              NA_character_
            )
          )
        )
      )
    ) |>
    select(-waf.lo, -waf.up, -waf.fx) |>
    mutate(
      lab_wafs = if_else(
        !is.na(wafs.fx),
        make_label("wafs.fx:", in_brackets = wafs.fx, two_lines = FALSE),
        if_else(!is.na(wafs.lo) & !is.na(wafs.up),
          paste0("wafs.lo: ", wafs.lo, "\n", "wafs.up: ", wafs.up),
          if_else(!is.na(wafs.lo),
            paste0("wafs.lo: ", wafs.lo),
            if_else(!is.na(wafs.up),
              paste0("wafs.up: ", wafs.up),
              NA_character_
            )
          )
        )
      )
    ) |>
    select(-wafs.lo, -wafs.up, -wafs.fx) |>
    rowwise() |>
    mutate(
      lab_txt = if_else(
        is.na(comm),
        weather,
        make_label(weather, in_brackets = comm, two_lines = FALSE)
      ),
      lab_par = if_else(
        all(is.na(c(lab_wafc, lab_waf, lab_wafs))),
        NA_character_,
        paste(na.omit(c(lab_wafc, lab_waf, lab_wafs)), collapse = "\n")
      )
    ) |>
    select(-lab_wafc, -lab_waf, -lab_wafs) |>
    mutate(
      io = "winp"
    )
  # one arrow per series: a row that only scales an efficiency carries no bound
  # label, and its `comm` names the efficiency's commodity, not the arrow's
  if (nrow(wea) > 0) {
    wea <- wea |>
      ungroup() |>
      mutate(lab_txt = if_else(is.na(lab_par), weather, lab_txt)) |>
      group_by(weather, io) |>
      summarise(
        lab_txt = dplyr::first(lab_txt[order(is.na(lab_par))]),
        lab_par = if (all(is.na(lab_par))) NA_character_ else
          paste(unique(stats::na.omit(lab_par)), collapse = "\n"),
        .groups = "drop"
      )
  }
  wea

  geff <- object@geff |>
    pivot_longer(
      cols = ginp2use,
      names_to = "parameter",
      values_to = "value"
    ) |>
    filter(!is.na(value)) |>
    group_by(across(any_of(keys))) |>
    summarise(
      lab_par = make_label(
        paste0(parameter, ":"),
        # NULL,
        in_brackets = value,
        two_lines = T
      ),
      .groups = "drop"
    ) |>
    mutate(
      io = "ginp",
      lab_txt = NA_character_
    )
  geff

  # an efficiency scaled by a weather series names the series on its label
  wl <- .draw_weff_links(object@weather)
  if (nrow(wl)) {
    wea <- .draw_weff_series(wea, wl)
    gcom_par <- .draw_weff_label(gcom_par, wl)
    ccom_par <- .draw_weff_label(ccom_par, wl)
    geff <- .draw_weff_label(geff, wl)
  }


  # a grouped output shows the range of its share also without `cact2cout`
  if (nrow(gcom_par) > 0) {
    g_out <- filter(gcom_par, io == "cout")
    bare <- g_out |>
      filter(!comm %in% g_out$comm[grepl("cout", g_out$parameter)]) |>
      filter(!duplicated(comm))
    if (nrow(bare) > 0) {
      bare$parameter <- "cact2cout"
      bare$lab_par <- vapply(bare$comm, function(k) {
        d <- object@ceff[object@ceff$comm %in% k, , drop = FALSE]
        lo <- stats::na.omit(c(d$grp.share.lo, d$grp.share.fx))
        up <- stats::na.omit(c(d$grp.share.up, d$grp.share.fx))
        paste0("[", format_number(if (length(lo)) min(lo) else 0), ",",
               format_number(if (length(up)) max(up) else 1), "]")
      }, character(1))
      gcom_par <- bind_rows(gcom_par, bare)
    }
  }

  # inputs to draw_process ####
  grouped_com_inputs <- gcom_par |>
    bind_rows(geff) |>
    filter(grepl("inp", io)) |>
    select(io, comm, group, parameter, lab_par) |>
    rename(ioname = comm, iotype = io) |>
    unique()


  single_com_inputs <- ccom_par |>
    filter(grepl("inp", io)) |>
    select(io, comm, parameter, lab_par) |>
    rename(ioname = comm, iotype = io) |>
    unique()

  aux_inputs <- aux |>
    filter(grepl("inp", io)) |>
    select(any_of(c(
      "io", "acomm", "parameter", "lab_par"
    ))) |>
    rename(ioname = acomm, iotype = io) |>
    unique()

  weather_factors <- wea |>
    select(io, weather, lab_par) |>
    rename(ioname = weather, iotype = io) |>
    unique()

  # outputs to draw_process ####
  grouped_com_outputs <- gcom_par |>
    filter(grepl("out", io)) |>
    select(any_of(c(
      "comm", "value", "lab_txt", "lab_par", "group", "unit",
      "io", "parameter", "lab_par"
    ))) |>
    rename(ioname = comm, iotype = io) |>
    unique()

  single_com_outputs <- ccom_par |>
    select(any_of(c(
      "comm", "value", "lab_txt", "lab_par", "group", "unit",
      "io", "parameter", "lab_par"
    ))) |>
    filter(grepl("out", io)) |>
    rename(ioname = comm, iotype = io) |>
    unique()

  aux_outputs <- aux |>
    filter(grepl("out", io)) |>
    select(any_of(c(
      "io", "acomm", "parameter", "lab_par"
    ))) |>
    rename(ioname = acomm, iotype = io) |>
    unique()


  # arrow_labels (all inputs and outputs) ####
  arrow_labels_tb <- data.table()
  if (nrow(gcom_par) > 0) {
    arrow_labels_tb <- rbindlist(
      list(
        arrow_labels_tb,
        gcom_par |> select(any_of(c("comm", "lab_txt"))) |> unique() |> rename(ioname = comm)
      ),
      use.names = TRUE, fill = TRUE
    )
  }
  if (nrow(ccom_par) > 0) {
    arrow_labels_tb <- rbindlist(
      list(
        arrow_labels_tb,
        ccom_par |> select(any_of(c("comm", "lab_txt"))) |> unique() |> rename(ioname = comm)
      ),
      use.names = TRUE, fill = TRUE
    )
  }
  if (nrow(aux) > 0) {
    arrow_labels_tb <- rbindlist(
      list(
        arrow_labels_tb,
        aux |> select(any_of(c("acomm", "lab_txt"))) |> unique() |> rename(ioname = acomm)
      ),
      use.names = TRUE, fill = TRUE
    )
  }
  if (nrow(wea) > 0) {
    arrow_labels_tb <- rbindlist(
      list(
        arrow_labels_tb,
        wea |> select(any_of(c("weather", "lab_txt"))) |> unique() |> rename(ioname = weather)
      ),
      use.names = TRUE, fill = TRUE
    )
  }


  # cap2act ####
  cap2act_label <- paste0("cap2act: ", object@cap2act)

  stopifnot(length(unique(arrow_labels_tb$ioname)) == nrow(arrow_labels_tb))
  arrow_labels <- arrow_labels_tb$lab_txt
  names(arrow_labels) <- arrow_labels_tb$ioname
  stopifnot(length(arrow_labels) == nrow(arrow_labels_tb))

  # A ghost is a shape, not a caption. Fading alone leaves every title and
  # commodity label legible, so three vintages stack three overlapping titles on
  # top of each other and the figure becomes unreadable. Keep the box and the
  # arrows -- they carry the "how many, and where does the selected one sit"
  # signal -- and drop the text.
  if (isTRUE(.ghost)) {
    arrow_labels <- NULL
    cap2act_label <- NULL
  }

  # Ghost arrows extend well beyond the box on both sides, so with several
  # vintages they cross each other and the selected figure's own arrows -- the
  # one thing the reader is meant to follow. Ghosts keep their box (which is
  # what carries "how many, and where in the sequence") and drop the flows.
  gh <- isTRUE(.ghost)
  try(
    do.call(draw_process, c(list(
      process_name = if (gh) "" else object@name,
      process_desc = if (gh) "" else object@desc,
      grouped_com_inputs = grouped_com_inputs,
      single_com_inputs = single_com_inputs,
      aux_inputs = aux_inputs,
      weather_factors = weather_factors,
      grouped_com_outputs = grouped_com_outputs,
      single_com_outputs = single_com_outputs,
      aux_outputs = aux_outputs,
      arrow_labels = arrow_labels,
      center_label = if (gh) NULL else {
        paste(c(cap2act_label,
                .draw_stock(object@capacity, retire = object@optimizeRetirement),
                .draw_units(object@units)),
              collapse = "\n")
      },
      show_iuao_labels = !gh,
      show_inputs = !gh, show_outputs = !gh,
      show_use_bar = !gh, show_act_bar = !gh,
      combustion = if (gh) NULL else combustion
    ), dots))
  )
} # end of .draw_technology_one

# -- variants: vintages and clusters ----------------------------------------- #
# A vintaged technology is N technologies after expansion, so the figure shows
# ONE of them in full and the rest as faded, slightly smaller "ghosts" behind:
# earlier vintages drift left, later ones right. A glance then tells you how
# many vintages exist and whether the one in front is the first, in the middle,
# or the last.
#
# Ghosts need no change to the drawing code. `R/draw.R` never sets `alpha`, so
# pushing a viewport with `gpar(alpha = ...)` fades every grob inside it,
# including the hardcoded colours.
#
# CLUSTERS ARE NOT DRAWN THE SAME WAY, and deliberately so. Vintages are the
# same plant at different build years -- mutually exclusive selves, which is
# exactly what a fan of past/future ghosts says. Clusters are parallel
# sub-processes that coexist in the same year and compete with each other.
# Fanning them too would say the wrong thing, and would also swamp the figure:
# the real IDEEA wind technology is 11 clusters x 4 vintages = 44 cells, and its
# 11 cluster boxes are visually IDENTICAL (they differ only in which land
# commodity and which weather series they name). So the cluster axis is drawn as
# an index -- a tick rail, or a deck edge -- not as more boxes. See
# `.draw_cluster_axis()`.

# Every expanded cell of one process, with each axis' levels in declared order.
# Returns NULL when there is nothing to show (no variants, or a single cell).
# Class-neutral: technology, storage and trade carry both axes; supply, demand,
# import and export carry clusters only.
#' @noRd
.process_variants <- function(object) {
  lev <- function(dim) {
    tryCatch(as.character(.variant_levels(object, dim)), error = function(e) character())
  }
  vins <- lev("vintage")
  clus <- lev("cluster")
  if (length(vins) < 2L && length(clus) < 2L) return(NULL)
  ex <- tryCatch(.expand_one_process(object), error = function(e) NULL)
  if (is.null(ex) || is.null(ex$provenance) || length(ex$objects) < 2L) {
    return(NULL)
  }
  prov <- ex$provenance
  prov$vintage <- as.character(prov$vintage)
  prov$cluster <- as.character(prov$cluster)
  # Order cells by (vintage, cluster) as DECLARED -- `.variant_levels()` already
  # returns the intended order (sorted years; the declared `order` column for
  # clusters), so ranking by `match()` rather than re-sorting keeps a
  # best-to-worst cluster ranking from being shuffled back to alphabetical.
  ord <- order(match(prov$vintage, vins), match(prov$cluster, clus))
  list(objects = ex$objects[ord], prov = prov[ord, , drop = FALSE],
       vintages = if (length(vins)) vins else NULL,
       clusters = if (length(clus)) clus else NULL)
}
#' @noRd
.tech_variants <- .process_variants

# Box geometry of each class's figure: what its draw method hands to
# `draw_process()`, read again by the variant wrapper to place the ghost boxes,
# the vintage stamps and the cluster deck. A technology takes `box_width` as an
# argument (height `.draw_ratio` x width); the shares become the shape of the
# box through the drawing area, see `.draw_area()`.
#' @noRd
.draw_geom <- list(
  storage = c(w = 0.46, h = 0.56),
  trade = c(w = 0.46, h = 0.56),
  supply = c(w = 0.25, h = 0.56),
  demand = c(w = 0.25, h = 0.56),
  export = c(w = 0.25, h = 0.56),
  import = c(w = 0.25, h = 0.56),
  commodity = c(w = 0.46, h = 0.56),
  weather = c(w = 0.46, h = 0.56)
)

# Default width of the box of one object. A supply or import with a weather
# factor has labels on both sides, and three quarters of the width of a
# technology.
#' @noRd
.draw_width <- function(object) {
  cl <- class(object)[1]
  # an object saved by an earlier version may lack the slot
  if (cl %in% c("supply", "import") && methods::.hasSlot(object, "weather") &&
      nrow(object@weather) > 0) {
    return(0.75 * .draw_geom$trade[["w"]])
  }
  if (is.null(.draw_geom[[cl]])) 0.46 else .draw_geom[[cl]][["w"]]
}

# Combustion factors of a technology's inputs, named by commodity; NULL when
# nothing burns. An input is marked when its `combustion` is declared and not 0
# (the default is 0). A commodity given to `draw()` without emission factors is
# not marked.
#' @noRd
.draw_combustion <- function(object, comms = list()) {
  inp <- object@input
  if (nrow(inp) == 0) return(NULL)
  v <- stats::setNames(as.numeric(inp$combustion), inp$comm)
  if (length(comms)) {
    emits <- vapply(comms, function(cm) nrow(cm@emis) > 0, logical(1))
    names(emits) <- vapply(comms, function(cm) cm@name, character(1))
    known <- names(v) %in% names(emits)
    v[known][!emits[names(v)[known]]] <- 0
  }
  v <- v[!is.na(v) & v != 0]
  if (length(v)) v else NULL
}

# Emission arrows of the burnt inputs: one aux-output row per emitted commodity
# and input, its factor the commodity's `emis` times the input's combustion
# factor. Only commodities given to `draw()` are known; none gives no rows. A
# factor unit `x/y` (e.g. "kt/PJ") gives the emission its flow unit `x`.
#' @noRd
.draw_emissions <- function(comms, combustion) {
  none <- data.frame(io = character(), acomm = character(), comm = character(),
                     unit = character(), parameter = character(),
                     lab_par = character(), lab_txt = character())
  if (is.null(combustion) || !length(comms)) return(none)
  rows <- lapply(comms, function(cm) {
    if (!cm@name %in% names(combustion) || nrow(cm@emis) == 0) return(NULL)
    unit <- if (is.null(cm@emis$unit)) NA_character_ else as.character(cm@emis$unit)
    data.frame(acomm = as.character(cm@emis$comm), comm = cm@name,
               value = as.numeric(cm@emis$emis) * combustion[[cm@name]],
               funit = unit)
  })
  rows <- do.call(rbind, rows)
  if (is.null(rows) || !nrow(rows)) return(none)
  rows |>
    group_by(acomm, comm) |>
    summarise(
      lab_par = make_label("emis:", in_brackets = paste0(
        format_value_range(value),
        if (any(!is.na(funit) & nzchar(funit))) {
          paste0(" ", paste(unique(funit[!is.na(funit)]), collapse = "/"))
        } else ""),
        two_lines = FALSE, bracket_type = NULL),
      unit = {
        fu <- unique(funit[!is.na(funit) & grepl("/", funit, fixed = TRUE)])
        if (length(fu)) sub("/.*$", "", fu[1]) else NA_character_
      },
      .groups = "drop"
    ) |>
    rowwise() |>
    mutate(
      io = "aout", parameter = "emis",
      lab_par = make_label(lab_par, in_brackets = comm, two_lines = TRUE),
      lab_txt = make_label(acomm, in_brackets = unit,
                           return_name_if_empty = TRUE, two_lines = FALSE)
    ) |>
    ungroup() |>
    select(io, acomm, comm, unit, parameter, lab_par, lab_txt)
}

# The weather links on a technology's efficiencies: one row per efficiency,
# commodity or group, and series (`wcinp2use` ... `wginp2use` in `@weather`).
#' @noRd
.draw_weff_links <- function(weather) {
  none <- data.frame(parameter = character(), key = character(), weather = character(),
                     value = numeric(), stringsAsFactors = FALSE)
  cols <- intersect(c("wcinp2use", "wuse2cact", "wcact2cout", "wcinp2ginp", "wginp2use"),
                    names(weather))
  if (!length(cols) || !nrow(weather)) return(none)
  rows <- lapply(cols, function(cl) {
    w <- weather[!is.na(weather[[cl]]), , drop = FALSE]
    if (!nrow(w)) return(NULL)
    key <- if (cl == "wginp2use") w[["group"]] else w[["comm"]]
    data.frame(parameter = sub("^w", "", cl), key = as.character(key),
               weather = as.character(w$weather), value = as.numeric(w[[cl]]),
               stringsAsFactors = FALSE)
  })
  rows <- do.call(rbind, rows)
  if (is.null(rows)) none else rows
}

# Append " x <series>" to the label of each efficiency a series scales; where
# the range of a share follows the value, on a line of its own between the two.
#' @noRd
.draw_weff_label <- function(tbl, links) {
  if (is.null(tbl) || !nrow(tbl) || !all(c("parameter", "lab_par") %in% names(tbl))) return(tbl)
  key <- if (all(tbl$parameter %in% "ginp2use") && "group" %in% names(tbl)) tbl$group else
    if ("comm" %in% names(tbl)) tbl$comm else rep(NA_character_, nrow(tbl))
  key[tbl$parameter %in% "ginp2use" & "group" %in% names(tbl)] <-
    tbl$group[tbl$parameter %in% "ginp2use"]
  for (i in seq_len(nrow(tbl))) {
    w <- links$weather[links$parameter == tbl$parameter[i] & links$key %in% key[i]]
    if (!length(w)) next
    by <- paste0("\u00d7 ", paste(unique(w), collapse = " \u00d7 "))
    lab <- strsplit(tbl$lab_par[i], "\n[", fixed = TRUE)[[1]]
    tbl$lab_par[i] <- if (length(lab) == 2L) paste0(lab[1], "\n", by, "\n[", lab[2]) else
      paste(tbl$lab_par[i], by)
  }
  tbl
}

# The label of a series' own arrow: a line per efficiency it scales, with the
# coefficient and the commodity or group, `wcinp2use: 1 (COA)`.
#' @noRd
.draw_weff_series <- function(wea, links) {
  for (i in seq_len(nrow(wea))) {
    l <- links[links$weather == wea$weather[i], , drop = FALSE]
    if (!nrow(l)) next
    id <- paste0("w", l$parameter, "|", l$key)
    lines <- vapply(unique(id), function(k) {
      r <- l[id == k, , drop = FALSE]
      paste0("w", r$parameter[1], ": ", format_value_range(r$value),
             if (!is.na(r$key[1])) paste0(" (", r$key[1], ")"))
    }, "")
    wea$lab_par[i] <- paste(c(stats::na.omit(wea$lab_par[i]), lines), collapse = "\n")
  }
  wea
}

# The combustion mark: a circle of radius `size` inches (an absolute size, so
# it keeps its proportion to the arrows and labels on any figure size) centred
# on (x, y) in npc, with a flame fitted inside, filled in `flame`; `label` is
# the combustion factor, printed under the arrow. With `icon = FALSE` the
# circle carries no flame and its fill tells the factor `value`: white to red
# over (0, 1], brown-red above 1, purple below 0.
#' @noRd
.draw_flame_in <- 0.09

#' @noRd
.draw_flame <- function(x, y, size = .draw_flame_in, label = NULL, icon = TRUE,
                        value = 1, col = "red3", flame = col) {
  at <- function(v, d) grid::unit(v, "npc") + grid::unit(d * size, "inches")
  fill <- if (icon) {
    "white"
  } else if (value < 0) {
    "purple3"
  } else if (value > 1) {
    "#7A2A12"
  } else {
    grDevices::rgb(grDevices::colorRamp(c("white", col))(value),
                   maxColorValue = 255)
  }
  grid::grid.circle(x, y, r = grid::unit(size, "inches"),
    gp = grid::gpar(fill = fill, col = col, lwd = 1.2))
  if (!icon) {
    if (!is.null(label)) {
      grid::grid.text(label, x = at(x, -1.2), y = at(y, -1.7), just = "right",
        gp = grid::gpar(fontsize = 6, col = col))
    }
    return(invisible(NULL))
  }
  ox <- c(.05, .33, .52, .48, .25, 0, -.25, -.48, -.52, -.38, -.22, -.14)
  oy <- c(.74, .36, -.02, -.4, -.62, -.68, -.62, -.4, -.02, .3, .12, .48)
  grid::grid.xspline(at(x, ox), at(y, oy), shape = -0.5, open = FALSE,
    gp = grid::gpar(fill = flame, col = NA))
  ix <- c(0, .22, .2, 0, -.2, -.22)
  iy <- c(.12, -.2, -.46, -.58, -.46, -.2)
  grid::grid.xspline(at(x, ix), at(y, iy), shape = -0.5, open = FALSE,
    gp = grid::gpar(fill = "white", col = NA))
  if (!is.null(label)) {
    grid::grid.text(label, x = at(x, -1.2), y = at(y, -1.7), just = "right",
      gp = grid::gpar(fontsize = 6, col = col))
  }
}

# Height of a process box over the width of the widest one (technology,
# storage, trade); every class shares the height.
#' @noRd
.draw_ratio <- 0.56 / 0.46

# One mark tying a set of flows inside the box, spanning y0..y1 at x. `dir`
# is the side the flows come from (+1 the left, -1 the right). "rounded" is a
# bracket with rounded corners, "bars" a translucent bar; "flow" draws
# nothing here, its lines are drawn by `.draw_flow()`.
#' @noRd
.draw_bracket <- function(x, y0, y1, dir = 1, style = "rounded", col = "red3") {
  if (identical(style, "bars")) {
    grid::grid.lines(c(x, x), c(y0, y1),
      gp = grid::gpar(col = col, lwd = 4.5, lineend = "round", alpha = 0.55))
  } else if (identical(style, "rounded")) {
    rad <- min(0.012, (y1 - y0) / 2)
    a <- seq(0, pi / 2, length.out = 12)
    grid::grid.lines(
      x = c(x - dir * rad, x - dir * rad + dir * rad * sin(a),
            x - dir * rad + dir * rad * sin(rev(a)), x - dir * rad),
      y = c(y1, y1 - rad + rad * cos(a), y0 + rad - rad * cos(rev(a)), y0),
      gp = grid::gpar(col = col, lwd = 1.4, lineend = "round",
                      linejoin = "round"))
  }
  invisible(NULL)
}

# A flow line of the "flow" style: a smooth curve leaving and arriving
# horizontally.
#' @noRd
.draw_flow <- function(x0, y0, x1, y1, col = "red3") {
  m <- (x0 + x1) / 2
  grid::grid.bezier(c(x0, m, m, x1), c(y0, y0, y1, y1),
    gp = grid::gpar(col = col, lwd = 1.5, alpha = 0.7))
}

# A named node on the flow lines (`use`, `act`).
#' @noRd
.draw_flow_node <- function(x, y, label, col = "red3") {
  grid::grid.circle(x, y, r = grid::unit(0.006, "snpc"),
    gp = grid::gpar(fill = col, col = NA))
  grid::grid.text(label, x, y - 0.025, gp = grid::gpar(fontsize = 6, col = "grey35"))
}

# Width over height of the box of a technology, storage, trade or weather: in
# a tall figure, and in one wider than `.draw_wide_from` times its height.
#' @noRd
.draw_ratios <- c(tall = 0.8, wide = 1.5)
#' @noRd
.draw_wide_from <- 1.25

# The shape of the drawing area, as width over height, that gives the box its
# `ratio`: the box takes the shares `box_width` and `box_height` of the area.
# One number for a given `ratio`; for the default two, tall and wide, to
# choose from by the shape of the figure; or "fill". A box narrower by default
# (`width`, see `.draw_width()`) keeps its height next to the others; `width`
# NULL is a circle.
#' @noRd
.draw_area <- function(area = "auto", ratio = NULL, box_width = 0.46,
                       box_height = 0.56, width = 0.46) {
  if (!is.character(area) || length(area) != 1L || !area %in% c("auto", "fill")) {
    stop("`area` must be \"auto\" or \"fill\".", call. = FALSE)
  }
  if (!is.null(ratio)) {
    if (!is.numeric(ratio) || length(ratio) != 1L || !is.finite(ratio) ||
        ratio <= 0) {
      stop("`ratio` must be a positive number, the width of the box over its ",
           "height.", call. = FALSE)
    }
    if (identical(area, "fill")) {
      stop("`ratio` sets the shape of the box, `area = \"fill\"` leaves it to ",
           "the figure: give one of them.", call. = FALSE)
    }
  }
  if (identical(area, "fill")) return("fill")
  if (is.null(width)) {
    ratio <- 1
  } else if (is.null(ratio)) {
    ratio <- .draw_ratios * width / 0.46
  }
  ratio * box_height / box_width
}

# The drawing area of one figure, centred in the current viewport: a
# rectangle of the shape `area` (see `.draw_area()`), as large as the viewport
# allows. The box is placed in shares of it. The size is that of a grob
# measured in the viewport it is drawn in: a figure recorded on one device and
# replayed on another, or resized, is laid out for the new size.
#' @noRd
.draw_area_viewport <- function(area) {
  size <- grid::grob(area = area, cl = "draw_area")
  grid::viewport(width = grid::grobWidth(size), height = grid::grobHeight(size))
}

# Width and height of the drawing area in inches, in the current viewport.
#' @noRd
.draw_area_size <- function(area) {
  w <- grid::convertWidth(grid::unit(1, "npc"), "inches", valueOnly = TRUE)
  h <- grid::convertHeight(grid::unit(1, "npc"), "inches", valueOnly = TRUE)
  if (identical(area, "fill")) return(c(w, h))
  if (length(area) > 1L) {
    area <- area[[if (w / h > .draw_wide_from) "wide" else "tall"]]
  }
  c(min(w, area * h), min(h, w / area))
}

#' @exportS3Method grid::widthDetails
#' @noRd
widthDetails.draw_area <- function(x) {
  grid::unit(.draw_area_size(x$area)[1], "inches")
}

#' @exportS3Method grid::heightDetails
#' @noRd
heightDetails.draw_area <- function(x) {
  grid::unit(.draw_area_size(x$area)[2], "inches")
}

# What a capacity table says about the existing stock and its retirement, one
# line each: the stock, the retirement bounds, and whether early retirement
# is optimised. `prefix` picks a storage part (`"inp."`, `"stg."`, `"out."`).
# Nothing when there is no stock, no bound and retirement is off.
#' @noRd
.draw_stock <- function(capacity, prefix = "", retire = FALSE) {
  val <- function(k) {
    v <- capacity[[paste0(prefix, k)]]
    v <- unique(v[!is.na(v)])
    if (!length(v)) return(NULL)
    if (length(v) == 1) return(format(signif(v, 4)))
    paste0(format(signif(min(v), 4)), "-", format(signif(max(v), 4)))
  }
  stock <- val("stock")
  ret <- unlist(lapply(c("ret.lo", "ret.up", "ret.fx"), function(k) {
    v <- val(k)
    if (is.null(v)) NULL else paste0(k, ": ", v)
  }))
  if (is.null(stock) && !length(ret) && !isTRUE(retire)) return(character(0))
  c(if (!is.null(stock)) paste0("stock: ", stock),
    if (length(ret)) paste(ret, collapse = ", "),
    paste0("retirement: ", if (isTRUE(retire)) "on" else "off"))
}

# The units declared in `@units`, one line: "capacity: GW, activity: PJ,
# currency: MUSD"; nothing when none is declared.
#' @noRd
.draw_units <- function(units) {
  if (!is.data.frame(units) || !nrow(units)) return(character(0))
  u <- vapply(names(units), function(k) {
    v <- unique(as.character(units[[k]]))
    v <- v[!is.na(v) & nzchar(v)]
    if (length(v)) paste0(k, ": ", paste(v, collapse = "/")) else NA_character_
  }, character(1))
  u <- u[!is.na(u)]
  if (length(u)) paste(u, collapse = ", ") else character(0)
}

# "name: value" lines, one per column of `d` matching `pattern` that holds a
# value (several values give a range); NULL when there is none.
#' @noRd
.draw_par_lines <- function(d, pattern) {
  if (is.null(d) || nrow(d) == 0) return(NULL)
  l <- unlist(lapply(grep(pattern, names(d), value = TRUE), function(p) {
    v <- d[[p]][!is.na(d[[p]])]
    if (!length(v)) return(NULL)
    make_label(paste0(p, ":"), in_brackets = v, two_lines = FALSE,
               bracket_type = "square")
  }))
  if (length(l)) paste(l, collapse = "\n") else NULL
}

# Weather arrows of a process: one row per weather series named in the
# `@weather` slot, labelled with its factor columns (those matching `pattern`).
#' @noRd
.draw_weather_rows <- function(wea, pattern) {
  if (is.null(wea) || nrow(wea) == 0) return(NULL)
  do.call(rbind, lapply(unique(wea$weather), function(w) {
    lab <- .draw_par_lines(wea[wea$weather == w, , drop = FALSE], pattern)
    data.frame(ioname = w, iotype = "winp", group = NA_character_,
               lab_par = if (is.null(lab)) "" else lab, lab_txt = w,
               parameter = "weather", stringsAsFactors = FALSE)
  }))
}

# The same, for a class whose objects may have been saved before the slot existed.
#' @noRd
.draw_link_rows <- function(object, pattern) {
  if (!methods::.hasSlot(object, "weather")) return(NULL)
  .draw_weather_rows(object@weather, pattern)
}

# A ghost: the bare box of a member, no title, flows or labels. Technologies
# draw their own (same result through `.draw_technology_one(.ghost = TRUE)`);
# every other class uses this.
#' @noRd
.draw_ghost_box <- function(box_width, box_height) {
  draw_process(
    process_name = "", process_desc = "",
    show_inputs = FALSE, show_outputs = FALSE,
    show_use_bar = FALSE, show_act_bar = FALSE, show_iuao_labels = FALSE,
    box_width = box_width, box_height = box_height,
    newpage = FALSE
  )
}

# Which level of ONE axis is selected: NULL = `default`, else a level name or a
# 1-based index into `levels`.
#' @noRd
.resolve_axis_pick <- function(sel, levels, dim = "vintage",
                               default = length(levels)) {
  if (is.null(sel)) return(default)
  if (is.numeric(sel)) {
    i <- as.integer(sel)[1]
    if (is.na(i) || i < 1L || i > length(levels)) {
      stop("`", dim, "` index ", i, " is out of range; the object has ",
           length(levels), " ", dim, "s.", call. = FALSE)
    }
    return(i)
  }
  i <- match(as.character(sel)[1], levels)
  if (is.na(i)) {
    stop("Unknown ", dim, " '", as.character(sel)[1], "'. Available: ",
         paste(levels, collapse = ", "), ".", call. = FALSE)
  }
  i
}

# Kept for the single-axis callers (and their tests): a vintage with no
# selection means the LAST one, i.e. the newest.
#' @noRd
.resolve_vintage_pick <- function(vintage, levels) {
  .resolve_axis_pick(vintage, levels, "vintage", default = length(levels))
}

# Resolve a (vintage, cluster) CELL. The axes are resolved independently and
# then intersected, which is the whole point: selecting a vintage used to mean
# "the first row of the cross product carrying that vintage", leaving every
# other cluster of that vintage unreachable by name.
#
# Defaults differ by axis and both are deliberate: the newest vintage (the one
# a modeller is usually building now) and the FIRST cluster in declared order
# (declarations rank clusters best-resource-first).
#' @noRd
.resolve_cell <- function(v, vintage = NULL, cluster = NULL) {
  vi <- if (is.null(v$vintages)) NA_character_ else
    v$vintages[.resolve_axis_pick(vintage, v$vintages, "vintage",
                                  default = length(v$vintages))]
  ci <- if (is.null(v$clusters)) NA_character_ else
    v$clusters[.resolve_axis_pick(cluster, v$clusters, "cluster", default = 1L)]
  hit <- (is.na(vi) | v$prov$vintage %in% vi) &
    (is.na(ci) | v$prov$cluster %in% ci)
  i <- which(hit)
  if (length(i) == 0L) {
    # Not reachable through the public arguments -- the grid is a full cross
    # product -- but a wrong answer here would be silent, so refuse instead.
    stop("No variant of '", v$prov$base[1], "' has vintage '", vi,
         "' and cluster '", ci, "'.", call. = FALSE)
  }
  list(index = i[1], vintage = vi, cluster = ci)
}

#' Geometry of the faded "ghost" vintages behind a drawn technology
#'
#' Collects the ghost-stack settings of [draw()] into one object, so the
#' drawing methods keep a short signature. Pass either this constructor or a
#' plain named list: `draw(x, ghost = list(drift = 0.2))` is merged onto the
#' defaults. Unknown names are an error in both forms -- misspelling a flat
#' argument used to be swallowed silently by `...` and forwarded downstream.
#'
#' @param alpha opacity of the nearest ghost; further ones fade towards
#'   `alpha_min`.
#' @param alpha_min opacity of the furthest ghost.
#' @param scale,drift,rise geometry of the ghost stack, all describing the
#'   FURTHEST ghost rather than a per-step increment: its size relative to the
#'   selected figure, and how far it is offset horizontally and vertically (in
#'   npc). Intermediate ghosts interpolate. Defining the total extent this way
#'   keeps a technology with thirty annual vintages inside the viewport -- a
#'   per-step offset would put it off-canvas. `rise` defaults to 0: with ghost
#'   arrows suppressed there is nothing for a vertical offset to clear, so the
#'   stack reads better as a flat fan.
#' @param stamp label each ghost with its vintage. The first, last and selected
#'   vintages are always stamped; intermediate ones only when the spacing
#'   leaves room, so a dense stack does not turn into overlapping text.
#'
#' @return a list of class `ghost_options`.
#' @family draw
#' @export
#' @examples
#' ghost_options(drift = 0.25, stamp = FALSE)
ghost_options <- function(alpha = 0.45, alpha_min = 0.12, scale = 0.72,
                          drift = 0.17, rise = 0, stamp = TRUE) {
  structure(
    list(alpha = alpha, alpha_min = alpha_min, scale = scale,
         drift = drift, rise = rise, stamp = stamp),
    class = "ghost_options"
  )
}

# Accept a `ghost_options()` object or a plain list of overrides.
#' @noRd
.as_ghost_options <- function(x) {
  if (inherits(x, "ghost_options")) return(x)
  if (is.null(x)) return(ghost_options())
  if (!is.list(x)) {
    stop("`ghost` must be a `ghost_options()` object or a named list.",
         call. = FALSE)
  }
  d <- ghost_options()
  if (length(x) == 0L) return(d)
  if (is.null(names(x)) || any(!nzchar(names(x)))) {
    stop("`ghost` must be NAMED: e.g. ghost = list(drift = 0.2).", call. = FALSE)
  }
  bad <- setdiff(names(x), names(d))
  if (length(bad)) {
    stop("Unknown ghost option(s): ", paste(bad, collapse = ", "),
         ". Valid: ", paste(names(d), collapse = ", "), ".", call. = FALSE)
  }
  structure(utils::modifyList(unclass(d), x), class = "ghost_options")
}

#' @rdname draw
#' @param vintage which vintage to draw in full for a vintaged technology,
#'   storage or trade: a level name, an index, `NULL` (the default, the newest
#'   one), or `"all"` to lay every vintage out side by side at full detail.
#'   Other vintages are drawn as faded ghosts behind the selected one -- earlier
#'   to the left, later to the right.
#' @param cluster which cluster to draw, in the same forms as `vintage`, for a
#'   clustered technology, storage, trade, supply, demand, import, export,
#'   commodity or weather.
#'   The default `NULL` takes the FIRST declared cluster, declarations ranking
#'   clusters best-resource-first. Clusters are not fanned out like vintages:
#'   they coexist rather than succeed one another, and a process can carry
#'   dozens, so the axis is drawn as an index (see `cluster_style`). Each
#'   member is drawn with its own values; the family is never merged into one
#'   label.
#' @param cluster_style how to show the cluster axis: `"rail"` (the default) a
#'   row of joined ticks in the colour of the border, the selection the
#'   darkest (of more than ten clusters, the ends and those around the
#'   selection, with dots for the rest), `"deck"` slivers at the box edge
#'   suggesting a stack of cards (not for a commodity or a weather), or
#'   `"none"`.
#' @param variant_name whether the title carries the vintage and the cluster
#'   drawn, the name the solver uses (`EGAS_VIN2035`). `FALSE` (the default)
#'   writes the name of the object; the vintage and the cluster are marked
#'   under the box.
#' @param ghost geometry of the ghost stack: a [ghost_options()] object, or a
#'   named list of overrides.
#' @param max_facets refuse to lay out more than this many panels for
#'   `vintage = "all"` / `cluster = "all"`. A full 11 x 4 grid is unreadable, and
#'   silently drawing it is worse than saying so.
#' @param route,node for a trade, the view to draw (passed in `...`). The
#'   default is one route, with both of its ends: `route` is an index into
#'   `@routes` (the first one when not given) or `c(src, dst)`. `node` (alias
#'   `region`) draws the view from one region instead: every route arriving at
#'   it and leaving it.
#' @param icons for a technology (passed in `...`): how an input that is
#'   burnt (`combustion` in `@input`) is marked where its arrow meets the box.
#'   `TRUE` (the default) draws a flame in a circle, `FALSE` a circle whose
#'   fill tells the factor: white to red over (0, 1], brown-red above 1,
#'   purple below 0. A factor other than 1 is printed under the arrow; a
#'   factor of 0 is not marked. A commodity given after the technology,
#'   `draw(tech, COA)`, marks its input when it carries emission factors
#'   and unmarks it when it has none. For a commodity: the same mark where
#'   its emissions (`@emis`) leave, which arise when it is burnt.
#' @param brackets for a technology: when to draw the marks tying the flows
#'   inside the box, around the grouped inputs, all inputs (`use`), all outputs
#'   (`act`) and the grouped outputs. `"auto"` (the default) marks a side with
#'   more than one commodity in `@input` or `@output`, `"all"` (or `TRUE`) one
#'   commodity too, `"none"` (or `FALSE`) nothing.
#' @param bracket_style for a technology: `"rounded"` (the default) draws
#'   brackets, `"bars"` translucent bars, `"flow"` lines from each input through
#'   its group to `use`, on to `act` and out to each output.
#' @param headers for a technology: the names of the columns inside the box.
#'   `"auto"` (the default) writes `inp` and `use` when the technology has an
#'   `@input`, `act` and `out` when it has an `@output`; `"all"` (or `TRUE`)
#'   writes the four of them, `"none"` (or `FALSE`) nothing.
#' @param ratio width of the box over its height. By default the box of a
#'   technology, storage, trade or weather is 0.8, or 1.5 in a figure more than
#'   1.25 times as wide as high. A supply, demand, import and export have the
#'   same height and about half the width, or three quarters of it when a
#'   weather factor enters a supply or import. A number sets the ratio in any
#'   figure. A commodity is always a circle.
#' @param area `"auto"` (the default) draws the box in its `ratio`, as large as
#'   the figure allows; `"fill"` takes the whole figure, and the box the shape
#'   that `box_width` and `box_height` give it.
#' @param label_size size of the labels inside the box, in points, 6 by default
#'   (8 for a commodity and a weather).
#'   A larger one suits a figure printed small; the box may need a larger
#'   `box_width` to hold them.
#' @param box_width,box_height the largest width and height of the process box,
#'   as shares of the width and the height of the figure. The defaults depend
#'   on the class. The shape of the box is set by `ratio`.
draw.technology <- function(object, ..., vintage = NULL, cluster = NULL,
                            ghost = ghost_options(),
                            cluster_style = c("rail", "deck", "none"),
                            brackets = "auto",
                            bracket_style = c("rounded", "bars", "flow"),
                            headers = "auto",
                            box_width = 0.46, box_height = box_width * .draw_ratio,
                            max_facets = 24L) {
  # checked here: an error inside the drawing is reported, not raised
  if (length(brackets) == 1L && brackets %in% c("rounded", "bars", "flow")) {
    stop("`brackets` takes \"auto\", \"all\" or \"none\"; the style is ",
         "`bracket_style = \"", brackets, "\"`.", call. = FALSE)
  }
  brackets <- .draw_when(brackets, "brackets")
  headers <- .draw_when(headers, "headers")
  bracket_style <- match.arg(bracket_style)
  .draw_variants(
    object,
    draw_one = function(o, ...) {
      .draw_technology_one(o, ..., brackets = brackets,
                           bracket_style = bracket_style, headers = headers,
                           box_width = box_width, box_height = box_height)
    },
    draw_ghost = function(o, ...) {
      .draw_technology_one(o, ..., box_width = box_width,
                           box_height = box_height, .ghost = TRUE)
    },
    ...,
    vintage = vintage, cluster = cluster, ghost = ghost,
    cluster_style = match.arg(cluster_style), max_facets = max_facets,
    box_width = box_width, box_height = box_height
  )
}

# "auto", "all" or "none"; TRUE reads as "all", FALSE as "none".
#' @noRd
.draw_when <- function(x, arg) {
  if (isTRUE(x)) return("all")
  if (isFALSE(x)) return("none")
  ok <- c("auto", "all", "none")
  if (!is.character(x) || length(x) != 1L || !x %in% ok) {
    stop("`", arg, "` must be \"auto\", \"all\", \"none\", TRUE or FALSE.",
         call. = FALSE)
  }
  x
}

# The variant layer of every process figure: pick one member of the family to
# draw in full, fan the other vintages behind it as ghosts, and index the
# clusters on a rail or deck -- or, for `"all"`, lay the members out as panels.
# `draw_one(member, ...)` draws one expanded member and must forward `...` to
# `draw_process()` (`newpage = FALSE` composes it into the current viewport);
# `draw_ghost` draws a ghost member, by default the bare box of the given
# geometry. An object without variants is drawn by `draw_one()` alone.
#' @noRd
.draw_variants <- function(object, draw_one, ..., draw_ghost = NULL,
                           vintage = NULL, cluster = NULL,
                           ghost = ghost_options(),
                           cluster_style = c("rail", "deck", "none"),
                           max_facets = 24L, area = "auto", ratio = NULL,
                           variant_name = FALSE,
                           box_width = 0.46, box_height = box_width * .draw_ratio) {
  if (!isTRUE(variant_name) && !isFALSE(variant_name)) {
    stop("`variant_name` must be TRUE or FALSE.", call. = FALSE)
  }
  gh <- .as_ghost_options(ghost)
  cluster_style <- match.arg(cluster_style)
  # checked here: an error inside the drawing is reported, not raised
  area <- .draw_area(area, ratio, box_width, box_height,
                     if (!methods::is(object, "commodity")) .draw_width(object))
  if (is.null(draw_ghost)) {
    draw_ghost <- function(o, ...) .draw_ghost_box(box_width, box_height)
  }

  v <- if (class(object)[1] %in% c("commodity", "weather")) {
    .data_variants(object)
  } else {
    .process_variants(object)
  }
  if (is.null(v)) {
    if (!is.null(ratio) && isFALSE(list(...)$newpage)) {
      # in a viewport of the caller the box keeps the ratio asked for
      grid::pushViewport(.draw_area_viewport(area))
      on.exit(grid::popViewport(1), add = TRUE)
    }
    return(draw_one(object, ..., area = area))
  }
  v$objects <- Map(function(o, vin, clu) {
    o@name <- if (variant_name) .variant_name(object@name, vin, clu) else object@name
    o
  }, v$objects, v$prov$vintage, v$prov$cluster)

  is_all <- function(x) is.character(x) && identical(as.character(x)[1], "all")
  if (is_all(vintage) || is_all(cluster)) {
    return(.draw_variants_facet(v, draw_one, ..., facet_vintage = is_all(vintage),
                                facet_cluster = is_all(cluster),
                                vintage = if (is_all(vintage)) NULL else vintage,
                                cluster = if (is_all(cluster)) NULL else cluster,
                                max_facets = max_facets, area = area,
                                stamp_y = if (!variant_name) 0.5 - box_height / 2))
  }

  cell <- .resolve_cell(v, vintage, cluster)

  # The ghost fan is the VINTAGE MARGINAL through the selected cell: the cells
  # sharing its cluster. Fanning the whole cross product instead is what made a
  # 4 x 11 technology draw 44 boxes and stamp "VIN2020" eleven times over.
  keep <- if (is.na(cell$cluster)) seq_len(nrow(v$prov)) else
    which(v$prov$cluster == cell$cluster)
  objs <- v$objects[keep]
  levels <- v$prov$vintage[keep]
  pick <- match(cell$index, keep)
  n <- length(objs)

  # Fraction of the way from the selected figure to the furthest ghost. Every
  # geometric property is interpolated on this, so the stack always spans
  # exactly `drift` / `rise` however many vintages there are.
  far <- max(abs(seq_len(n) - pick))
  frac <- function(k) if (far == 0) 0 else k / far

  geom <- function(i) {
    k <- abs(i - pick)
    f <- frac(k)
    s <- sign(i - pick)
    list(
      k = k,
      # earlier vintages sit down-left, later ones up-right
      x = 0.5 + s * gh$drift * f,
      y = 0.5 + s * gh$rise * f,
      size = 1 - (1 - gh$scale) * f,
      alpha = gh$alpha - (gh$alpha - gh$alpha_min) * f
    )
  }

  grid::grid.newpage()
  grid::pushViewport(.draw_area_viewport(area))
  on.exit(grid::popViewport(1), add = TRUE)
  # Back to front: the furthest ghosts first, the selected variant last, so the
  # painter's algorithm leaves the selection on top and fully opaque.
  for (i in order(-abs(seq_len(n) - pick))) {
    g <- geom(i)
    if (g$k == 0L) next
    grid::pushViewport(grid::viewport(
      x = grid::unit(g$x, "npc"), y = grid::unit(g$y, "npc"),
      width = grid::unit(g$size, "npc"), height = grid::unit(g$size, "npc"),
      gp = grid::gpar(alpha = g$alpha)
    ))
    draw_ghost(objs[[i]], ..., newpage = FALSE)
    grid::popViewport()
  }
  # The deck goes between the ghosts and the selection: it belongs to the
  # selected box, so it must sit above the fan but below the box it edges.
  if (identical(cluster_style, "deck") && !is.na(cell$cluster)) {
    .draw_cluster_deck(v$clusters, match(cell$cluster, v$clusters),
                       box_width = box_width, box_height = box_height)
  }
  draw_one(objs[[pick]], ..., newpage = FALSE)

  stamp_y <- NULL
  if (isTRUE(gh$stamp) && n > 1L) {
    stamp_y <- .draw_vintage_stamps(levels, pick, vapply(seq_len(n), function(i) {
      g <- geom(i); c(g$x, g$y, g$size, sign(i - pick))
    }, numeric(4)), box_width = box_width, box_height = box_height)$y
  }
  if (!is.na(cell$cluster)) {
    .draw_cluster_axis(v$clusters, match(cell$cluster, v$clusters),
                       style = cluster_style, below = stamp_y,
                       box_width = box_width,
                       col = .draw_border(object, list(...)$box_border))
  }
  invisible(TRUE)
}

# Vintage labels along the stack. The first, last and selected are always
# stamped; intermediate ones only when the gap between successive stamps is
# wide enough for the text, so thirty annual vintages show three labels rather
# than thirty overlapping ones.
# A vintage's label, in the same form the solver set member takes: the variant
# prefix followed by the level, so a figure and a set listing read alike. The
# level already carrying the prefix (someone naming a vintage "VIN2020") is left
# alone rather than doubled.
#' @noRd
.vintage_stamp_label <- function(level, prefix = NULL) {
  p <- sub("^_", "", (prefix %||% .variant_prefix_default())[["vintage"]])
  l <- as.character(level)
  ifelse(startsWith(toupper(l), toupper(p)), toupper(l), paste0(p, l))
}

#' @noRd
.draw_vintage_stamps <- function(levels, pick, xyzs, min_gap = 0.075,
                                 box_width = 0.46, prefix = NULL,
                                 box_height = box_width * .draw_ratio) {
  n <- length(levels)
  x <- xyzs[1, ]; y <- xyzs[2, ]; size <- xyzs[3, ]; side <- xyzs[4, ]

  # The SELECTED vintage's label sits within its box's x-interval (anchored at
  # the left edge, reading rightwards like a title). Ghost labels hang OUTWARDS
  # past the edge they peek from -- past to the left, future to the right.
  #
  # Ghosts deliberately do not line up with any particular box: with many
  # vintages their edges are a fraction of a millimetre apart, so precise
  # pointing is impossible and not the point. The labels only need to say "the
  # sequence runs from here to here, and the selection sits in it".
  half <- 0.5 * box_width * size
  bottom <- y - 0.5 * box_height * size
  at <- ifelse(side < 0, x - half, x + half)
  at[pick] <- x[pick] - half[pick]
  hjust <- ifelse(side > 0, "left", "right")   # ghosts read outwards
  hjust[pick] <- "left"                         # the selection reads inwards
  lab_y <- bottom - 0.028

  # Thin on the box CENTRES, not on the anchor corners. Anchors are
  # left-of-box for past vintages and right-of-box for future ones, so a corner
  # metric makes the two neighbours either side of the selection look far apart
  # when their boxes almost coincide -- which let VIN2036 sit next to VIN2035
  # saying nothing.
  must <- unique(c(1L, pick, n))
  keep <- must
  if (n > 2L) {
    placed <- x[must]
    for (i in setdiff(seq_len(n), must)) {
      if (min(abs(x[i] - placed)) >= min_gap) {
        keep <- c(keep, i)
        placed <- c(placed, x[i])
      }
    }
  }
  txt <- .vintage_stamp_label(levels, prefix)
  for (i in sort(unique(keep))) {
    sel <- identical(i, pick)
    grid::grid.text(
      txt[i],
      x = grid::unit(at[i], "npc"), y = grid::unit(lab_y[i], "npc"),
      just = c(hjust[i], "top"),
      gp = grid::gpar(fontsize = if (sel) 9 else 8,
                      fontface = if (sel) "bold" else "plain",
                      col = if (sel) "grey15" else "grey45")
    )
  }
  # `y` is the lowest text baseline actually used, so the cluster axis can be
  # anchored below the stamps instead of guessing a clearance.
  invisible(list(keep = sort(unique(keep)), y = min(lab_y[keep])))
}

# -- the cluster axis -------------------------------------------------------- #
# A cluster's label, in the same form the solver set member takes -- the mirror
# of `.vintage_stamp_label()`, doubling guard included, so a level someone wrote
# as "CL03" is not stamped "CLCL03".
#' @noRd
.cluster_stamp_label <- function(level, prefix = NULL) {
  p <- sub("^_", "", (prefix %||% .variant_prefix_default())[["cluster"]])
  l <- as.character(level)
  ifelse(startsWith(toupper(l), toupper(p)), toupper(l), paste0(p, l))
}

# The default: one tick per cluster in a centred band, the selection filled and
# taller, with a caption naming it and giving its position. The ticks carry no
# text of their own. More than ten clusters are cut to nine places by
# `.rail_places()`, with dots for the ones left out.
#' @noRd
.draw_cluster_rail <- function(levels, pick, y, width = 0.34, prefix = NULL,
                               col = "royalblue4") {
  n <- length(levels)
  if (n < 2L) return(invisible(NULL))
  if (!grid::is.unit(y)) y <- grid::unit(y, "npc")
  places <- .rail_places(n, pick)
  k <- length(places)
  # Ticks are spaced across the band, but capped so a 2-cluster rail does not
  # become two marks half a page apart.
  span <- min(width, 0.03 * k)
  x <- seq(0.5 - span / 2, 0.5 + span / 2, length.out = k)
  step <- span / (k - 1L)
  tw <- min(grid::unit(2.2, "mm"), grid::unit(step * 0.6, "npc"))
  # the selection in the colour of the box's border, the others in a tint of
  # it, joined by a line
  tint <- grDevices::colorRampPalette(c("white", col))(101)[41]
  dots <- is.na(places)
  joined <- which(!dots[-k] & !dots[-1L])
  grid::grid.segments(x0 = grid::unit(x[joined], "npc"), y0 = y,
                      x1 = grid::unit(x[joined + 1L], "npc"), y1 = y,
                      gp = grid::gpar(col = tint, lwd = 1))
  if (any(dots)) {
    grid::grid.circle(
      x = grid::unit(as.vector(outer(c(-0.28, 0, 0.28) * step, x[dots], "+")),
                     "npc"),
      y = y, r = grid::unit(0.3, "mm"),
      gp = grid::gpar(fill = tint, col = NA))
  }
  for (i in which(!dots)) {
    sel <- places[i] == pick
    grid::grid.rect(
      x = grid::unit(x[i], "npc"), y = y,
      width = tw,
      height = grid::unit(if (sel) 3.4 else 2.0, "mm"),
      gp = grid::gpar(fill = if (sel) col else tint, col = NA)
    )
  }
  grid::grid.text(
    paste0(.cluster_stamp_label(levels[pick], prefix), "  (", pick, " of ", n, ")"),
    x = grid::unit(0.5, "npc"),
    y = y - max(grid::unit(0.035, "npc"), grid::unit(7, "pt")),
    just = c("centre", "top"),
    gp = grid::gpar(fontsize = 8, col = "grey45")
  )
  invisible(NULL)
}

# The clusters shown on the rail, in order, `NA` where some are left out. Up to
# `most` clusters are all shown. Of more, `size` places are used: the selection
# near its position in the sequence, its neighbours, and both ends.
#' @noRd
.rail_places <- function(n, pick, most = 10L, size = 9L) {
  if (n <= most) return(seq_len(n))
  before <- pick - 1L
  after <- n - pick
  left <- if (before <= 3L) before else if (after <= 3L) size - 1L - after else
    min(max(round(before / (n - 1) * (size - 1L)), 3L), size - 4L)
  right <- size - 1L - left
  c(if (before <= left) seq_len(before) else
      c(1L, NA, pick - rev(seq_len(left - 2L))),
    pick,
    if (after <= right) pick + seq_len(after) else
      c(pick + seq_len(right - 2L), NA, n))
}

# The alternative: slivers peeking from the box's LOWER-RIGHT CORNER, like the
# edge of a deck of cards seen at an angle.
#
# Two constraints shape this. Whole offset rectangles are out: the vintage fan
# already occupies the space to the right, and a full ghost box there would sit
# on top of it. Full-HEIGHT slivers are out too: commodity arrows leave the
# box's right edge at whatever height their flow sits, and a full-height sliver
# is guaranteed to be crossed by one. Restricting them to the lower part of the
# edge clears the arrows in the common case, at the cost of a smaller hint.
#
# The residual overlap with a right-hand ghost is inherent to putting anything
# to the right of the box, and is the reason `"rail"` is the default.
#' @noRd
.draw_cluster_deck <- function(levels, pick, box_width = 0.46, max_slivers = 4L,
                               frac = 0.34, box_height = box_width * .draw_ratio) {
  n <- length(levels)
  if (n < 2L) return(invisible(NULL))
  k <- min(n - 1L, max_slivers)
  h <- box_height
  bottom <- 0.5 - h / 2
  for (i in seq_len(k)) {
    off <- 0.008 * i
    grid::grid.rect(
      x = grid::unit(0.5 + box_width / 2 + off, "npc"),
      y = grid::unit(bottom - off, "npc"),
      width = grid::unit(0.006, "npc"), height = grid::unit(h * frac, "npc"),
      just = c("left", "bottom"),
      gp = grid::gpar(fill = "grey80", col = "grey60", lwd = 0.5)
    )
  }
  invisible(NULL)
}

# Draw the cluster axis in the requested style, below the vintage stamps.
#' @noRd
.draw_cluster_axis <- function(levels, pick, style = "rail", below = NULL,
                               box_width = 0.46, prefix = NULL,
                               col = "royalblue4") {
  if (identical(style, "none") || length(levels) < 2L) return(invisible(NULL))
  if (identical(style, "deck")) {
    # the slivers themselves are drawn earlier (under the box); only the
    # caption belongs down here
    y <- .cluster_axis_y(below)
    grid::grid.text(
      paste0(.cluster_stamp_label(levels[pick], prefix),
             "  (", pick, " of ", length(levels), ")"),
      x = grid::unit(0.5, "npc"), y = grid::unit(y, "npc"),
      just = c("centre", "top"),
      gp = grid::gpar(fontsize = 8, col = "grey45")
    )
    return(invisible(NULL))
  }
  # Under the vintage labels by the height of their text and half a tick, in
  # points: a long rail reaches below the label of the selected vintage.
  y <- grid::unit(.cluster_axis_y(below), "npc")
  if (!is.null(below) && is.finite(below)) {
    y <- min(y, grid::unit(below, "npc") - grid::unit(16, "pt"))
  }
  .draw_cluster_rail(levels, pick, y = y, prefix = prefix, col = col)
}

# Where the cluster axis sits: clear of the vintage stamps when there are any,
# else clear of the box. Floored so a wide `box_width` cannot push it off-page.
#' @noRd
.cluster_axis_y <- function(below = NULL, gap = 0.045, floor = 0.04) {
  y <- if (is.null(below) || !is.finite(below)) 0.14 else below - gap
  max(y, floor)
}

# `vintage = "all"` / `cluster = "all"`: every selected variant at full detail,
# vintages across the columns and clusters down the rows. An axis that was not
# given "all" is pinned to its selected level, so `cluster = "all"` alone gives
# one row per cluster of a single vintage rather than the whole cross product.
# `stamp_y`: the lower edge of the boxes, npc, to write each member under it.
#' @noRd
.draw_variants_facet <- function(v, draw_one, ..., facet_vintage = FALSE,
                                 facet_cluster = FALSE,
                                 vintage = NULL, cluster = NULL,
                                 max_facets = 24L, area = .draw_area(),
                                 stamp_y = NULL) {
  cols <- if (facet_vintage || is.null(v$vintages)) v$vintages else
    v$vintages[.resolve_axis_pick(vintage, v$vintages, "vintage",
                                  default = length(v$vintages))]
  rows <- if (facet_cluster || is.null(v$clusters)) v$clusters else
    v$clusters[.resolve_axis_pick(cluster, v$clusters, "cluster", default = 1L)]
  nc <- max(length(cols), 1L)
  nr <- max(length(rows), 1L)

  if (nr * nc > max_facets) {
    stop(nr * nc, " panels (", nr, " cluster(s) x ", nc, " vintage(s)) exceeds ",
         "`max_facets` = ", max_facets, ". Fix one axis to a single level, or ",
         "raise `max_facets` if you really want them all.", call. = FALSE)
  }

  grid::grid.newpage()
  grid::pushViewport(grid::viewport(
    layout = grid::grid.layout(nrow = nr, ncol = nc)))
  on.exit(grid::popViewport(1), add = TRUE)
  for (r in seq_len(nr)) {
    for (cc in seq_len(nc)) {
      hit <- (is.null(cols) | v$prov$vintage %in% cols[cc]) &
        (is.null(rows) | v$prov$cluster %in% rows[r])
      i <- which(hit)
      if (length(i) == 0L) next
      grid::pushViewport(grid::viewport(layout.pos.row = r, layout.pos.col = cc))
      grid::pushViewport(.draw_area_viewport(area))
      draw_one(v$objects[[i[1]]], ..., newpage = FALSE)
      if (!is.null(stamp_y)) {
        grid::grid.text(
          paste(c(if (!is.null(cols)) .vintage_stamp_label(cols[cc]),
                  if (!is.null(rows)) .cluster_stamp_label(rows[r])),
                collapse = ", "),
          y = grid::unit(stamp_y, "npc") - grid::unit(6, "pt"),
          just = "top", gp = grid::gpar(fontsize = 7, fontface = "bold"))
      }
      grid::popViewport(2)
    }
  }
  invisible(TRUE)
}
#' Draw a schematic representation of a technology
#'
#' @export
#' @family draw technology
#' @rdname draw
#'
#' @include generics.R
#'
#' @examples
#' TECH01 <- newTechnology(
#'   "TECH01",
#'   desc = "Technology Description",
#'   input = data.frame(
#'     comm = c("COM1", "COM2", "COM5", "COM7", "COM8", "COM9"),
#'     group = c("1", "1", NA, "2", "2", "2"),
#'     unit = c("unit1", "unit2", "unit5", "unit7", "unit8", "unit9")
#'   ),
#'   output = data.frame(
#'     comm = c("COM3", "COM4", "COM6"),
#'     group = c("3", NA, "3"),
#'     unit = c("unit3", "unit4", "unit6")
#'   ),
#'   units = data.frame(capacity = "GW", activity = "GWh", currency = "MUSD"),
#'   group = data.frame(
#'     group = c("1", "2", "3"),
#'     desc = c("Group1", "Group2", "Group3"),
#'     unit = "unit"
#'   ),
#'   aux = data.frame(
#'     acomm = c("AUX1", "AUX2", "AUX3", "AUX4"),
#'     unit = c("unit1", "unit2", "unit3", "unit4")
#'   ),
#'   region = c("R1", "R2", "R3"),
#'   geff = data.frame(
#'     group = c("1", "2"),
#'     ginp2use = c(0.12, 0.789)
#'   ),
#'   ceff = data.frame(
#'     comm = c("COM1", "COM2", "COM5", "COM7", "COM8", "COM9", "COM3", "COM4", "COM6"),
#'     cinp2ginp = c(.1, .2, NA, .7, .8, .9, rep(NA, 3)),
#'     cinp2use = c(NA, NA, .5, NA, NA, NA, rep(NA, 3)),
#'     use2cact = c(rep(NA, 6), .36, .4, .36),
#'     cact2cout = c(rep(NA, 6), .3, NA, .6),
#'     grp.share.lo = c(.01, .02, NA, .07, .08, .0, .03, NA, .06),
#'     grp.share.up = c(.91, .92, NA, .97, .98, 1, .83, NA, .96)
#'   ),
#'   aeff = data.frame(
#'     acomm = c("AUX1", "AUX2", "AUX3", "AUX4"),
#'     comm = c(NA, "COM1", NA, "COM3"),
#'     act2ainp = c(1, NA, NA, NA),
#'     cinp2aout = c(NA, 2, NA, NA),
#'     cap2aout = c(NA, NA, 3, NA),
#'     cout2aout = c(NA, NA, NA, 4)
#'   ),
#'   af = data.frame(af.up = 1),
#'   weather = data.frame(
#'     weather = "WEATHER_CF1",
#'     waf.up = .99
#'   )
#' )
#' draw(TECH01)
setMethod("draw", "technology", function(object, ...) {
  draw.technology(object, ...)
})

## draw.storage ####
draw.storage <- function(object, ..., vintage = NULL, cluster = NULL,
                         ghost = ghost_options(),
                         cluster_style = c("rail", "deck", "none"),
                         max_facets = 24L,
    box_width = .draw_geom$storage[["w"]],
    box_height = .draw_geom$storage[["h"]]) {
  .draw_variants(object, function(o, ...) {
    .draw_storage_one(o, ..., box_width = box_width, box_height = box_height)
  }, ...,
                 vintage = vintage, cluster = cluster, ghost = ghost,
                 cluster_style = match.arg(cluster_style), max_facets = max_facets,
                 box_width = box_width, box_height = box_height)
}

# One storage (one member of a vintaged/clustered family), one figure.
#' @noRd
.draw_storage_one <- function(object, ...,
    box_width = .draw_geom$storage[["w"]],
    box_height = .draw_geom$storage[["h"]]) {
  object <- .upgrade_storage_inp2stg(object)
  # A storage has three commodity ROLES rather than one `@commodity`: what fills
  # it, what it holds, and what it releases. For a battery all three are the same
  # and the figure is unchanged; for a hydrogen store or a reservoir they differ,
  # and each arrow now carries the commodity that actually flows along it.
  .role <- function(r, fallback = TRUE) {
    v <- tryCatch(as.character(methods::slot(object, r)$comm),
                  error = function(e) character())
    v <- unique(v[!is.na(v) & nzchar(v)])
    if (length(v) || !fallback) return(v)
    for (alt in c("storage", "input", "output")) {
      v <- tryCatch(as.character(methods::slot(object, alt)$comm),
                    error = function(e) character())
      v <- unique(v[!is.na(v) & nzchar(v)])
      if (length(v)) return(v)
    }
    character()
  }
  comm_inp <- .role("input")
  comm_out <- .role("output")
  comm_stg <- .role("storage")
  comm_all <- unique(c(comm_inp, comm_stg, comm_out))
  keys <- c(
    "region", "year", "timeslice", "comm", "acomm",
    # "value",
    "lab_par", "lab_txt",
    "tech", "group", "weather", "unit", "io", "parameter"
  )
  # An arrow exists because the storage HAS that commodity role, not because it
  # has an efficiency for it. This used to be one frame -- `comm_all` cross-joined
  # with `@seff`, then split by whether the parameter name contained "inp"/"out"
  # -- which got both halves wrong:
  #
  #   * `@seff` is optional and its prototype has zero rows, so `cross_join()`
  #     collapsed the frame to nothing and a storage without efficiencies drew NO
  #     arrows at all (the box and centre label still rendered, which is what made
  #     it look like a layout bug rather than an empty edge table);
  #   * splitting on the parameter name ignored the roles, so every commodity got
  #     BOTH an input and an output arrow. Invisible for a battery, where all
  #     three roles are the same commodity; wrong for a store that holds one thing
  #     and exchanges another (H2 in, ELC out).
  #
  # So: the roles decide the rows, `@seff` only decorates them.
  eff_label <- function(param) {
    v <- object@seff[[param]] # NULL when the column is absent
    v <- unique(v[!is.na(v)])
    if (!length(v)) {
      return(NA_character_)
    }
    make_label(
      paste0(param, ":"),
      in_brackets = v,
      two_lines = FALSE,
      bracket_type = "square"
    )
  }

  # `iotype`/`ioname`/`parameter`/`lab_par` are what `draw_process()` reads; see
  # `single_com_inputs` in `draw.technology()`, which has the same shape.
  role_rows <- function(comms, param, iotype) {
    if (!length(comms)) {
      return(NULL)
    }
    data.frame(
      ioname = comms,
      iotype = iotype,
      parameter = param,
      lab_par = eff_label(param),
      lab_txt = comms,
      group = NA_character_,
      stringsAsFactors = FALSE
    )
  }

  com_inp <- role_rows(comm_inp, "inp.eff", "cinp")
  com_out <- role_rows(comm_out, "out.eff", "cout")
  # the efficiencies now live in the part boxes; a grey in-box arrow label
  # would duplicate them and clip the charger/discharger boxes
  if (!is.null(com_inp)) com_inp$lab_par <- NA_character_
  if (!is.null(com_out)) com_out$lab_par <- NA_character_

  # `duration` is deliberately NOT carried here: `@duration` is a data.frame, so
  # `mutate(duration = object@duration)` only works while it has exactly one row,
  # and nothing downstream reads the column -- only `stg_par$lab_par` is used.
  stg_par <- role_rows(comm_stg, "stg.eff", "stg")

  # Names the arrow labels are looked up by (`arrow_labels`, below).
  com_txt <- data.frame(
    comm = comm_all,
    lab_txt = comm_all,
    stringsAsFactors = FALSE
  )

  # aux
  aux <- object@aux |>
    full_join(object@aeff, by = "acomm") |>
    pivot_longer(
      cols = matches("2a(inp|out)$"),
      names_to = "parameter",
      values_to = "value"
    ) |>
    filter(!is.na(value)) |>
    group_by(parameter, acomm, unit) |>
    summarize(
      lab_par = make_label(
        paste0(unique(parameter), ":"),
        in_brackets = value,
        two_lines = FALSE,
        bracket_type = "square"
      ),
      .groups = "drop"
    ) |>
    mutate(
      iotype = if_else(grepl("ainp$", parameter), "ainp", "aout"),
      ioname = acomm,
      lab_txt = if_else(is.na(unit) | unit == "", acomm,
                        paste0(acomm, " (", unit, ")"))
    )
  aux_inputs <- aux |> filter(iotype == "ainp")
  aux_outputs <- aux |> filter(iotype == "aout")


  wea <- .draw_weather_rows(object@weather, "^(inp|stg|out)[.]w(af|eff)")

  # part boxes ####
  #
  # The three parts as inner boxes -- charger | reservoir | discharger --
  # each listing only its SET parameters. A part's box is drawn when it has
  # anything to say or is materialised (structure follows data: only a
  # priced/bounded part gets its own capacity variable; the discharger's
  # always exists, so its box always draws).
  .vals <- function(df, col) {
    v <- df[[col]]
    v <- unique(v[!is.na(v)])
    if (!length(v)) return(NULL)
    if (length(v) > 3) return(paste0(length(v), " values"))
    paste(signif(v, 5), collapse = "/")
  }
  .part_lines <- function(part) {
    eff_col <- c(inp = "inp.eff", stg = "stg.eff", out = "out.eff")[[part]]
    varom_col <- c(inp = "inp.varom", stg = "stg.varom", out = "out.varom")[[part]]
    out <- character(0)
    add <- function(lbl, v) {
      if (!is.null(v)) out <<- c(out, paste0(lbl, ": ", v))
    }
    if (part != "stg") {
      add("cap2act", .vals(methods::slot(object, c(inp = "input", out = "output")[[part]]),
                            "cap2act"))
    }
    add(eff_col, .vals(object@seff, eff_col))
    add(paste0(part, ".invcost"), .vals(object@invcost, paste0(part, ".invcost")))
    add(paste0(part, ".eac"), .vals(object@invcost, paste0(part, ".eac")))
    add(paste0(part, ".fixom"), .vals(object@fixom, paste0(part, ".fixom")))
    add(varom_col, .vals(object@varom, varom_col))
    for (b in c("cap.lo", "cap.up", "cap.fx",
                "ncap.lo", "ncap.up", "ncap.fx")) {
      cn <- paste0(part, ".", b)
      add(cn, .vals(object@capacity, cn))
    }
    if (part == "stg") add("ncap2stg", .vals(object@aeff, "ncap2stg"))
    # availability: a per-timeslice profile compresses to a slice count
    af_cols <- paste0(part, ".", c("af.lo", "af.up", "af.fx"))
    af <- object@af
    if (nrow(af) > 0) {
      set_cols <- af_cols[vapply(af_cols, function(k)
        !is.null(af[[k]]) && any(!is.na(af[[k]])), logical(1))]
      if (length(set_cols)) {
        has <- rowSums(!is.na(af[, set_cols, drop = FALSE])) > 0
        sliced <- "timeslice" %in% names(af) && any(!is.na(af$timeslice[has]))
        if (sliced) {
          add("af", paste0(sum(has), " slices"))
        } else {
          for (k in set_cols) add(k, .vals(af, k))
        }
      }
    }
    out
  }

  # ratio links: `.fx` (or the bare shorthand), else a lo-up band. A fully
  # OPENED ratio (lo <= 0 and up >= 1e6) is a deliberate "switched off" --
  # drawing "0-1e+06" is noise, so it gets no link.
  .ratio_label <- function(nm) {
    df <- tryCatch(methods::slot(object, nm), error = function(e) NULL)
    if (is.null(df) || !is.data.frame(df) || nrow(df) == 0) return(NA_character_)
    cv <- function(k) {
      v <- df[[k]]
      if (is.null(v)) numeric(0) else v[!is.na(v)]
    }
    vals <- unique(signif(c(cv(paste0(nm, ".fx")), cv(nm)), 4))
    if (!length(vals)) {
      lo <- unique(signif(cv(paste0(nm, ".lo")), 4))
      up <- unique(signif(cv(paste0(nm, ".up")), 4))
      if (!length(lo) && !length(up)) return(NA_character_)
      if ((!length(lo) || all(lo <= 0)) && (!length(up) || all(up >= 1e6))) {
        return(NA_character_)
      }
      vals <- paste0(if (length(lo)) paste(lo, collapse = "/") else "0", "-",
                     if (length(up)) paste(up, collapse = "/") else "Inf")
    }
    paste0(nm, ": ", paste(vals, collapse = ", "))
  }
  part_links <- list(
    list(from = "inp", to = "stg", label = .ratio_label("inp2stg")),
    list(from = "stg", to = "out", label = .ratio_label("duration")),
    list(from = "inp", to = "out", label = .ratio_label("inp2out")))

  # a declared (non-opened) ratio is information about its end parts, so it
  # forces their boxes even when the parts carry nothing else
  linked <- unique(unlist(lapply(part_links, function(lk)
    if (!is.na(lk$label)) c(lk$from, lk$to) else NULL)))
  parts <- list(
    list(id = "inp", slot = 1L, title = "charger",    lines = .part_lines("inp")),
    list(id = "stg", slot = 2L, title = "reservoir",  lines = .part_lines("stg")),
    list(id = "out", slot = 3L, title = "discharger", lines = .part_lines("out")))
  for (k in seq_along(parts)) {
    parts[[k]]$stock <- .draw_stock(object@capacity, paste0(parts[[k]]$id, "."),
                                    retire = object@optimizeRetirement)
  }
  # every storage has a reservoir in the model, so its box is always drawn.
  # One that nothing sizes -- no stock, capacity bound or price of its own and
  # no link to the discharger (duration) or the charger (inp2stg) -- is refused
  # at interpolation; its box says so.
  stg_cols <- function(df) {
    k <- grep("^stg[.]", colnames(df), value = TRUE)
    length(k) > 0 && any(!is.na(as.matrix(df[, k, drop = FALSE])))
  }
  stg_sized <- identical(.storage_part_decl(object, "stg"), "sized") ||
    stg_cols(object@capacity) || stg_cols(object@invcost) ||
    stg_cols(object@fixom)
  # the initial charge is drawn as a filled level in the reservoir: its share
  # of the reservoir's capacity where a stock or a fixed / upper bound gives
  # one, a nominal quarter otherwise
  start <- .vals(object@startLevel, "startLevel")
  if (!is.null(start)) {
    num <- function(df, k) {
      v <- if (k %in% colnames(df)) suppressWarnings(as.numeric(df[[k]])) else NULL
      v[!is.na(v) & v > 0]
    }
    cap <- c(num(object@capacity, "stg.stock"), num(object@capacity, "stg.cap.fx"),
             num(object@capacity, "stg.cap.up"))
    lev <- num(object@startLevel, "startLevel")
    parts[[2]]$level <- list(
      share = if (length(cap) && length(lev)) min(1, max(lev) / max(cap)) else NA_real_,
      label = paste0("startLevel: ", start))
  }
  # the priced floors on the level: one line per tier, at the target's share
  # of the reservoir
  tgt <- object@target
  if (nrow(tgt) > 0 && any(!is.na(tgt$stg.af.target))) {
    tgt <- tgt[!is.na(tgt$stg.af.target), , drop = FALSE]
    tier <- ifelse(is.na(tgt$tier), "1", as.character(tgt$tier))
    parts[[2]]$targets <- lapply(unique(tier), function(k) {
      d <- tgt[tier == k, , drop = FALSE]
      cost <- .vals(d, "stg.af.cost")
      list(share = min(1, max(0, max(d$stg.af.target))),
           label = paste0(
             if (length(unique(tier)) > 1) paste0("target ", k, ": ") else "target: ",
             .vals(d, "stg.af.target"),
             if (is.null(cost)) " (no cost)" else paste0(" @ ", cost)))
    })
  }
  if (!stg_sized) {
    parts[[2]]$warn <- c("not determined:", "give stg.* (stock,",
                         "bound or price)", "or duration /", "inp2stg")
  }
  keep <- vapply(parts, function(p)
    p$id %in% c("out", "stg") ||
      length(p$lines) > 0 || p$id %in% linked ||
      .lcs_has_part(object, p$id),
    logical(1))
  part_boxes <- parts[keep]

  center_labels <- paste0("cycle: ", .storage_cycle(object))

  # arrow_label ####
  arrow_labels <- c(com_txt$lab_txt, aux$lab_txt, wea$lab_txt)
  names(arrow_labels) <- c(com_txt$comm, aux$acomm, wea$ioname)

  draw_process(
    ...,
    process_name = object@name,
    process_desc = object@desc,
    single_com_inputs = com_inp,
    single_com_outputs = com_out,
    aux_inputs = aux_inputs,
    aux_outputs = aux_outputs,
    weather_factors = wea,
    arrow_labels = arrow_labels,
    center_label = center_labels,
    part_boxes = part_boxes,
    part_links = part_links,
    show_use_bar = FALSE,
    show_act_bar = FALSE,
    show_iuao_labels = FALSE,
    box_width = box_width,
    box_height = box_height
  )
}
#' @export
#'
#' @family draw storage
#' @rdname draw
#'
#' @examples
#' STG_ELC <- newStorage(
#'   name = "STG_ELC", # used in sets
#'   desc = "Electricity storage (battery)", # for own reference
#'   commodity = "ELECTRICITY", # must match the commodity name in the model
#'   units = list(capacity = "GW", activity = "GWh", currency = "MUSD"),
#'   aux = data.frame(
#'     acomm = "LITHIUM", # auxiliary commodity for battery production
#'     unit = "ton" # unit of the auxiliary commodity
#'   ),
#'   start = data.frame(
#'     start = 2020 # the first year of the process is available for installation
#'   ),
#'   end = data.frame(
#'     end = 2030 # last year of the process is available for installation
#'   ),
#'   olife = data.frame(
#'     olife = 20 # operational life of the storage in years
#'   ),
#'   seff = data.frame(
#'     stg.eff = 0.999, # storage efficiency
#'     inp.eff = 0.9, # charging efficiency
#'     out.eff = 0.9 # discharging efficiency
#'   ),
#'   aeff = data.frame(
#'     acomm = "LITHIUM", # track lithium use for battery production
#'     # lithium per unit of NEW energy (reservoir) capacity -- `stg.` couples
#'     # the storing part; the bare `ncap2ainp` coupled only the discharger
#'     stg.ncap2ainp = convert(4 * 250, "Wh/kg", "GWh/kt")
#'   ),
#'   af = data.frame(
#'     # stg.af.lo = 0., # minimum state of charge
#'     stg.af.up = 1. # maximum state of charge
#'   ),
#'   fixom = data.frame(
#'     # region = "R1",
#'     # year = 2020,
#'     out.fixom = 0.9 # fixed operation and maintenance cost
#'   ),
#'   duration = 4, # four-hours of storage
#'   invcost = data.frame(
#'     region = c("R1", NA), # region R1 and all other regions
#'     out.invcost = c(1e3, 1.1e3), # discharger cost, MUSD/GW
#'     stg.invcost = c(120, 130) # reservoir cost, MUSD/GWh (materialises stg)
#'   ),
#'   cycle = "ANNUAL", # one storage cycle over the year
#'   weather = data.frame(
#'     weather = "AMBIENT_TEMP", # weather factor for capacity factor
#'     stg.waf.up = 1 # affects upper boundary of capacity factor
#'     # stg.waf.lo = 0.9 # affects lower boundary of capacity factor
#'   )
#'   # region = c("R1", "R2", "R3"),
#' )
#' draw(STG_ELC)
#'
#' @exportMethod draw
setMethod("draw", "storage", draw.storage)


## draw.supply ####
draw.supply <- function(object, ..., cluster = NULL,
                        cluster_style = c("rail", "deck", "none"),
                        max_facets = 24L,
    box_width = .draw_width(object),
    box_height = .draw_geom$supply[["h"]]) {
  .draw_variants(object, function(o, ...) {
    .draw_supply_one(o, ..., box_width = box_width, box_height = box_height)
  }, ..., cluster = cluster,
                 cluster_style = match.arg(cluster_style), max_facets = max_facets,
                 box_width = box_width, box_height = box_height)
}

# One supply (one cluster of a tiered resource), one figure.
#' @noRd
.draw_supply_one <- function(object, ...,
    box_width = .draw_geom$supply[["w"]],
    box_height = .draw_geom$supply[["h"]]) {
  if (nrow(object@supply) == 0) {
    sup_par <- data.frame(
      lab_par = "",
      lab_txt = "",
      iotype = "cout",
      ioname = object@commodity,
      group = NA_character_,
      parameter = "sup"
    )
  } else {
    sup_par <- object@supply |>
      pivot_longer(
        cols = matches("ava|cost"),
        names_to = "parameter",
        values_to = "value"
      ) |>
      filter(!is.na(value)) |>
      group_by(parameter) |>
      summarize(
        lab_par = make_label(
          paste0(unique(parameter), ":"),
          in_brackets = value,
          two_lines = FALSE,
          bracket_type = "square"
        ),
        .groups = "drop"
      ) |>
      mutate(
        iotype = "cout",
        ioname = object@commodity,
        group = NA_character_
      ) |>
      group_by(ioname, iotype, group) |>
      summarize(
        lab_par = paste0(lab_par, collapse = "\n"),
        .groups = "drop"
      ) |>
      mutate(
        lab_txt = make_label(
          ioname,
          in_brackets = getUnit(object),
          return_name_if_empty = TRUE,
          two_lines = FALSE
        ),
        parameter = "sup"
      )
  }

  arrow_labels <- make_label(
    object@commodity,
    in_brackets = getUnit(object),
    return_name_if_empty = TRUE,
    two_lines = FALSE
  )
  names(arrow_labels) <- object@commodity

  # reserve
  if (nrow(object@reserve) > 0) {
    res_par <- object@reserve |>
      pivot_longer(
        cols = matches("res"),
        names_to = "parameter",
        values_to = "value"
      ) |>
      filter(!is.na(value)) |>
      group_by(parameter) |>
      summarize(
        lab_par = make_label(
          paste0(unique(parameter), ":"),
          in_brackets = value,
          two_lines = FALSE,
          bracket_type = "square"
        ),
        .groups = "drop"
      ) |>
      mutate(
        iotype = "cinp",
        ioname = object@commodity,
        group = NA_character_,
        lab_txt = make_label(
          object@commodity,
          in_brackets = getUnit(object),
          return_name_if_empty = TRUE,
          two_lines = FALSE
        )
      ) |>
      mutate(
        iotype = "cout",
        ioname = object@commodity,
        group = NA_character_
      ) |>
      group_by(ioname, iotype, group) |>
      summarize(
        lab_par = paste0(lab_par, collapse = "\n"),
        .groups = "drop"
      ) |>
      mutate(
        lab_txt = make_label(
          ioname,
          in_brackets = getUnit(object),
          return_name_if_empty = TRUE,
          two_lines = FALSE
        ),
        parameter = "sup"
      )
    res_par
  } else {
    res_par <- list(
      lab_par = NULL,
      lab_txt = NULL
    )
  }

  # weather factors, as `draw.technology()` draws them -- a supply's weather
  # slot carries `wava.*` (absolute bounds) rather than the technology's
  # `waf.*` / `wafc.*` / `wafs.*`
  wea <- object@weather
  if (nrow(wea) > 0) {
    wea <- wea |>
      rowwise() |>
      mutate(
        lab_par = if_else(
          !is.na(wava.fx),
          make_label("wava.fx:", in_brackets = wava.fx, two_lines = FALSE),
          if_else(!is.na(wava.lo) & !is.na(wava.up),
            paste0("wava.lo: ", wava.lo, "\n", "wava.up: ", wava.up),
            if_else(!is.na(wava.lo),
              paste0("wava.lo: ", wava.lo),
              if_else(!is.na(wava.up),
                paste0("wava.up: ", wava.up),
                NA_character_
              )
            )
          )
        ),
        lab_txt = weather
      ) |>
      ungroup() |>
      mutate(ioname = weather, iotype = "winp") |>
      select(ioname, iotype, lab_par, lab_txt) |>
      unique()
  } else {
    wea <- NULL
  }

  if (!is.null(wea)) {
    arrow_labels <- c(arrow_labels, stats::setNames(wea$lab_txt, wea$ioname))
  }

  dots <- list(...)
  if (is.null(dots$box_open)) dots$box_open <- "left"
  do.call(draw_process, c(dots, list(
    process_name = object@name,
    process_desc = object@desc,
    single_com_outputs = sup_par,
    weather_factors = wea,
    center_label = res_par$lab_par,
    arrow_labels = arrow_labels,
    show_inputs = !is.null(wea),
    show_outputs = TRUE,
    show_use_bar = FALSE,
    show_act_bar = FALSE,
    show_iuao_labels = FALSE,
    box_width = box_width,
    box_height = box_height
  )))
}
#' @family draw supply
#' @rdname draw
#'
#' @export
#'
#' @examples
#' SUP_COA <- newSupply(
#'   name = "SUP_COA",
#'   desc = "Coal supply",
#'   commodity = "COA",
#'   unit = "PJ",
#'   reserve = data.frame(
#'     region = c("R1", "R2", "R3"),
#'     res.up = c(2e5, 1e4, 3e6) # total reserves/deposits
#'   ),
#'   supply = data.frame(
#'     region = c("R1", "R2", "R3"),
#'     year = NA_integer_,
#'     timeslice = "ANNUAL",
#'     ava.up = c(1e3, 1e2, 2e2), # annual availability
#'     cost = c(10, 20, 30) # cost of the resource (currency per unit)
#'   ),
#'   region = c("R1", "R2", "R3")
#' )
#' draw(SUP_COA)
setMethod("draw", "supply", draw.supply)

## draw.demand ####
draw.demand <- function(object, ..., cluster = NULL,
                        cluster_style = c("rail", "deck", "none"),
                        max_facets = 24L,
    box_width = .draw_geom$demand[["w"]],
    box_height = .draw_geom$demand[["h"]]) {
  .draw_variants(object, function(o, ...) {
    .draw_demand_one(o, ..., box_width = box_width, box_height = box_height)
  }, ..., cluster = cluster,
                 cluster_style = match.arg(cluster_style), max_facets = max_facets,
                 box_width = box_width, box_height = box_height)
}

# One demand (one cluster of a clustered demand), one figure.
#' @noRd
.draw_demand_one <- function(object, ...,
    box_width = .draw_geom$demand[["w"]],
    box_height = .draw_geom$demand[["h"]]) {
  dem_par <- object@demand |>
    pivot_longer(
      cols = matches("demand"),
      names_to = "parameter",
      values_to = "value"
    ) |>
    filter(!is.na(value)) |>
    group_by(parameter) |>
    summarize(
      lab_par = make_label(
        paste0(unique(parameter), ":"),
        in_brackets = value,
        two_lines = FALSE,
        bracket_type = "square"
      ),
      .groups = "drop"
    ) |>
    mutate(
      iotype = "cinp",
      ioname = object@commodity,
      group = NA_character_,
      lab_txt = make_label(
        object@commodity,
        in_brackets = getUnit(object),
        return_name_if_empty = TRUE,
        two_lines = FALSE
      )
    ) |>
    group_by(ioname, iotype, group) |>
    summarize(
      lab_par = paste0(lab_par, collapse = "\n"),
      .groups = "drop"
    ) |>
    mutate(
      lab_txt = make_label(
        ioname,
        in_brackets = getUnit(object),
        return_name_if_empty = TRUE,
        two_lines = FALSE
      ),
      parameter = "demand"
    )
  dem_par

  arrow_labels <- make_label(
    object@commodity,
    in_brackets = getUnit(object),
    return_name_if_empty = TRUE,
    two_lines = FALSE
  )
  names(arrow_labels) <- object@commodity

  dem_wea <- .draw_weather_rows(object@weather, "^wdem")
  if (!is.null(dem_wea)) {
    arrow_labels <- c(arrow_labels,
                      stats::setNames(dem_wea$lab_txt, dem_wea$ioname))
  }

  draw_process(
    ...,
    process_name = object@name,
    process_desc = object@desc,
    single_com_inputs = dem_par,
    weather_factors = dem_wea,
    center_label = .draw_par_lines(object@scale, "^scale$"),
    arrow_labels = arrow_labels,
    show_inputs = TRUE,
    show_outputs = FALSE,
    show_use_bar = FALSE,
    show_act_bar = FALSE,
    show_iuao_labels = FALSE,
    box_width = box_width,
    box_height = box_height
  )
}

#' @family draw demand
#' @rdname draw
#'
#' @examples
#' DSTEEL <- newDemand(
#'   name = "DSTEEL",
#'   desc = "Steel demand",
#'   commodity = "STEEL",
#'   unit = "Mt",
#'   demand = data.frame(
#'     region = "TOPIA", # NA for every region
#'     year = c(2020, 2030, 2050),
#'     timeslice = "ANNUAL",
#'     demand = c(100, 200, 300)
#'   ),
#'   region = "TOPIA", # optional, to narrow the specification of the demand
#' )
#' draw(DSTEEL)
#' @exportMethod draw
setMethod(
  "draw", signature(object = "demand"),
  function(object, ...) draw.demand(object, ...)
)

## draw.export ####
draw.export <- function(object, ..., cluster = NULL,
                        cluster_style = c("rail", "deck", "none"),
                        max_facets = 24L,
    box_width = .draw_geom$export[["w"]],
    box_height = .draw_geom$export[["h"]]) {
  .draw_variants(object, function(o, ...) {
    .draw_export_one(o, ..., box_width = box_width, box_height = box_height)
  }, ..., cluster = cluster,
                 cluster_style = match.arg(cluster_style), max_facets = max_facets,
                 box_width = box_width, box_height = box_height)
}

# One export (one cluster of a clustered export), one figure.
#' @noRd
.draw_export_one <- function(object, ...,
    box_width = .draw_geom$export[["w"]],
    box_height = .draw_geom$export[["h"]]) {

  # key columns

  # export parameters
  exp_par <-
    object@export |>
    pivot_longer(
      cols = matches("exp|price"),
      names_to = "parameter",
      values_to = "value"
    ) |>
    filter(!is.na(value)) |>
    group_by(parameter) |>
    summarize(
      lab_par = make_label(
        paste0(unique(parameter), ":"),
        in_brackets = value,
        two_lines = FALSE,
        bracket_type = "square"
      ),
      .groups = "drop"
    ) |>
    mutate(
      iotype = "cinp",
      ioname = object@commodity,
      group = NA_character_,
    ) |>
    group_by(ioname, iotype, group) |>
    summarize(
      lab_par = paste0(lab_par, collapse = "\n"),
      .groups = "drop"
    ) |>
    mutate(
      lab_txt = make_label(
        ioname,
        in_brackets = getUnit(object),
        return_name_if_empty = TRUE,
        two_lines = FALSE
      ),
      parameter = "exp"
    )
  exp_par


  # arrow_label ####
  arrow_labels <- make_label(
    object@commodity,
    in_brackets = getUnit(object),
    return_name_if_empty = TRUE,
    two_lines = FALSE
  )
  names(arrow_labels) <- object@commodity

  exp_wea <- .draw_link_rows(object, "^w(exp|price)")
  if (!is.null(exp_wea)) {
    arrow_labels <- c(arrow_labels, stats::setNames(exp_wea$lab_txt, exp_wea$ioname))
  }

  draw_process(
    ...,
    process_name = object@name,
    process_desc = object@desc,
    single_com_inputs = exp_par,
    weather_factors = exp_wea,
    center_label = .draw_par_lines(object@reserve, "^res[.]"),
    arrow_labels = arrow_labels,
    show_inputs = TRUE,
    show_outputs = FALSE,
    show_use_bar = FALSE,
    show_act_bar = FALSE,
    show_iuao_labels = FALSE,
    box_width = box_width,
    box_height = box_height
  )
}
#' @exportMethod draw
#' @family draw export
#' @rdname draw
#'
#' @return
#' A figure with a schematic representation of the export process.
#' @export
#' @examples
#' EXPOIL <- newExport(
#'   name = "EXPOIL", # used in sets
#'   desc = "Oil export from the model to RoW", # for own reference
#'   commodity = "OIL", # must match the commodity name in the model
#'   unit = "Mtoe", # for own reference
#'   exp = data.frame(
#'     region = rep(c("R1", "R2"), each = 2), # export region(s)
#'     year = rep(c(2020, 2050)), # export years
#'     price = 500, # export price in MUSD/Mtoe (USD/t),
#'     exp.up = rep(c(1e3, 1e4), each = 2), # upper bound for export in each year
#'     exp.lo = rep(c(5e2, 0), each = 2) # lower bound for export in each year
#'   )
#' )
#' draw(EXPOIL)
setMethod("draw", "export", draw.export)

## draw.import ####
draw.import <- function(object, ..., cluster = NULL,
                        cluster_style = c("rail", "deck", "none"),
                        max_facets = 24L,
    box_width = .draw_width(object),
    box_height = .draw_geom$import[["h"]]) {
  .draw_variants(object, function(o, ...) {
    .draw_import_one(o, ..., box_width = box_width, box_height = box_height)
  }, ..., cluster = cluster,
                 cluster_style = match.arg(cluster_style), max_facets = max_facets,
                 box_width = box_width, box_height = box_height)
}

# One import (one cluster of a clustered import), one figure.
#' @noRd
.draw_import_one <- function(object, ...,
    box_width = .draw_geom$import[["w"]],
    box_height = .draw_geom$import[["h"]]) {
  # key columns
  # import parameters
  imp_par <-
    object@import |>
    pivot_longer(
      cols = matches("imp|price"),
      names_to = "parameter",
      values_to = "value"
    ) |>
    filter(!is.na(value)) |>
    group_by(parameter) |>
    summarize(
      lab_par = make_label(
        paste0(unique(parameter), ":"),
        in_brackets = value,
        two_lines = FALSE,
        bracket_type = "square"
      ),
      .groups = "drop"
    ) |>
    mutate(
      iotype = "cout",
      ioname = object@commodity,
      group = NA_character_,
    ) |>
    group_by(ioname, iotype, group) |>
    summarize(
      lab_par = paste0(lab_par, collapse = "\n"),
      .groups = "drop"
    ) |>
    mutate(
      lab_txt = make_label(
        ioname,
        in_brackets = getUnit(object),
        return_name_if_empty = TRUE,
        two_lines = FALSE
      ),
      parameter = "imp"
    )
  imp_par


  # arrow_label ####
  arrow_labels <- make_label(
    object@commodity,
    in_brackets = getUnit(object),
    return_name_if_empty = TRUE,
    two_lines = FALSE
  )
  names(arrow_labels) <- object@commodity

  imp_wea <- .draw_link_rows(object, "^w(imp|price)")
  if (!is.null(imp_wea)) {
    arrow_labels <- c(arrow_labels, stats::setNames(imp_wea$lab_txt, imp_wea$ioname))
  }

  dots <- list(...)
  if (is.null(dots$box_open)) dots$box_open <- "left"
  do.call(draw_process, c(dots, list(
    process_name = object@name,
    process_desc = object@desc,
    single_com_outputs = imp_par,
    weather_factors = imp_wea,
    center_label = .draw_par_lines(object@reserve, "^res[.]"),
    arrow_labels = arrow_labels,
    show_inputs = !is.null(imp_wea),
    show_outputs = TRUE,
    show_use_bar = FALSE,
    show_act_bar = FALSE,
    box_width = box_width,
    box_height = box_height
  )))
}
#' @return
#' A figure with a schematic representation of the import process.
#' @exportMethod draw
#' @family draw import
#' @rdname draw
#'
#' @export
#'
#' @examples
#' IMPOIL <- newImport(
#'   name = "IMPOIL", # used in sets
#'   desc = "Oil import to the model to RoW", # for own reference
#'   commodity = "OIL", # must match the commodity name in the model
#'   unit = "Mtoe", # for own reference
#'   imp = data.frame(
#'     region = rep(c("R1", "R2"), each = 2), # import region(s)
#'     year = rep(c(2020, 2050)), # import years
#'     price = 600, # import price in MUSD/Mtoe (USD/t),
#'     imp.up = rep(c(1e4, 1e6), each = 2), # upper bound for import in each year
#'     imp.lo = rep(c(1e4, 1e5), each = 2) # lower bound for import in each year
#'   )
#' )
#' draw(IMPOIL)
setMethod("draw", "import", draw.import)

## draw.trade ####
draw.trade <- function(object, ..., vintage = NULL, cluster = NULL,
                       ghost = ghost_options(),
                       cluster_style = c("rail", "deck", "none"),
                       max_facets = 24L,
    box_width = .draw_geom$trade[["w"]],
    box_height = .draw_geom$trade[["h"]]) {
  .draw_variants(object, function(o, ...) {
    .draw_trade_one(o, ..., box_width = box_width, box_height = box_height)
  }, ...,
                 vintage = vintage, cluster = cluster, ghost = ghost,
                 cluster_style = match.arg(cluster_style), max_facets = max_facets,
                 box_width = box_width, box_height = box_height)
}

# One trade (one vintage or loss tranche of a family). The default view is one
# `route` (an index into `@routes`, or `c(src, dst)`): the commodity enters at
# the source and leaves at the destination, with every auxiliary flow named by
# the region it belongs to. `node` (alias `region`) gives the view from one
# region instead: every route arriving at it and leaving it.
#' @noRd
.draw_trade_one <- function(object, ..., route = NULL, node = NULL,
                            region = NULL,
                            box_width = .draw_geom$trade[["w"]],
                            box_height = .draw_geom$trade[["h"]]) {
  if (!is.null(region)) node <- region
  routes <- unique(object@routes[, c("src", "dst"), drop = FALSE])
  by_node <- !is.null(node)
  if (!by_node && nrow(routes) > 0) {
    if (is.null(route)) route <- 1L
    if (is.character(route)) {
      stopifnot(length(route) == 2L)
      i <- which(routes$src == route[1] & routes$dst == route[2])
      if (!length(i)) {
        stop("trade '", object@name, "' has no route ", route[1], " -> ",
             route[2], call. = FALSE)
      }
      route <- i[1]
    }
    if (route < 1 || route > nrow(routes)) {
      stop("trade '", object@name, "' has ", nrow(routes), " route(s)",
           call. = FALSE)
    }
    r_src <- routes$src[route]
    r_dst <- routes$dst[route]
  }
  arrow <- " \u2192 "
  # a row of a route-keyed table belongs to a route when its ends match or
  # are left open
  on_route <- function(d, s, e) {
    (is.na(d$src) | d$src == s) & (is.na(d$dst) | d$dst == e)
  }
  par_lines <- function(d, cols) {
    d <- d[, intersect(cols, names(d)), drop = FALSE]
    l <- vapply(names(d), function(p) {
      v <- d[[p]][!is.na(d[[p]])]
      if (!length(v)) return(NA_character_)
      make_label(paste0(p, ":"), in_brackets = v, two_lines = FALSE,
                 bracket_type = "square")
    }, character(1))
    l <- l[!is.na(l)]
    if (!length(l)) return("")
    paste(l, collapse = "\n")
  }
  io_row <- function(ioname, iotype, lab_par, lab_txt, parameter) {
    data.frame(ioname = ioname, iotype = iotype, group = NA_character_,
               lab_par = lab_par, lab_txt = lab_txt, parameter = parameter,
               stringsAsFactors = FALSE)
  }
  # `reactance` and `resistance` are not drawn
  trade_cols <- c(paste0(rep(c("ava", "af", "afs"), each = 3),
                         c(".lo", ".up", ".fx")), "teff")
  comm_row <- function(s, e, side) {
    nm <- make_label(object@commodity, in_brackets = if (side == "inp") s else e,
                     two_lines = FALSE)
    # in the route view the parameters sit on the delivery side only
    lab <- if (by_node || side == "out") {
      l <- c(
        par_lines(object@trade[on_route(object@trade, s, e), , drop = FALSE],
                  trade_cols),
        par_lines(object@varom[on_route(object@varom, s, e), , drop = FALSE],
                  c("varom", "markup")))
      paste(l[nzchar(l)], collapse = "\n")
    } else {
      ""
    }
    io_row(nm, if (side == "inp") "cinp" else "cout", lab, nm,
           paste0("trade_", side))
  }
  if (by_node) {
    r_in <- routes[routes$dst == node, , drop = FALSE]
    r_out <- routes[routes$src == node, , drop = FALSE]
    inp_par <- do.call(rbind, lapply(seq_len(nrow(r_in)), function(i) {
      comm_row(r_in$src[i], r_in$dst[i], "inp")
    }))
    out_par <- do.call(rbind, lapply(seq_len(nrow(r_out)), function(i) {
      comm_row(r_out$src[i], r_out$dst[i], "out")
    }))
  } else if (nrow(routes) > 0) {
    inp_par <- comm_row(r_src, r_dst, "inp")
    out_par <- comm_row(r_src, r_dst, "out")
  } else {
    inp_par <- out_par <- NULL
  }

  # auxiliary flows: `csrc2*` belong to the source region, `cdst2*` to the
  # destination, the capacity links to the `region` of their row
  aux <- NULL
  if (nrow(object@aeff) > 0) {
    aux <- object@aeff |>
      pivot_longer(cols = matches("2a(inp|out)$"), names_to = "parameter",
                   values_to = "value") |>
      filter(!is.na(value)) |>
      left_join(object@aux, by = "acomm") |>
      mutate(
        flow = grepl("^c(src|dst)2", parameter),
        at = case_when(grepl("^csrc2", parameter) ~ src,
                       grepl("^cdst2", parameter) ~ dst,
                       TRUE ~ region)
      )
    if (by_node) {
      aux <- aux |>
        filter(is.na(at) | at == node) |>
        mutate(where = if_else(flow & !is.na(src) & !is.na(dst),
                               paste0(src, arrow, dst), NA_character_))
    } else {
      aux <- aux[!aux$flow | on_route(aux, r_src, r_dst), , drop = FALSE] |>
        mutate(where = at)
    }
    aux <- aux |>
      mutate(ioname = if_else(is.na(where), acomm,
                              paste0(acomm, ", ", where))) |>
      group_by(ioname, parameter, unit) |>
      summarize(
        lab_par = make_label(paste0(unique(parameter), ":"),
                             in_brackets = value, two_lines = FALSE,
                             bracket_type = "square"),
        .groups = "drop"
      ) |>
      rowwise() |>
      mutate(
        iotype = if_else(grepl("ainp$", parameter), "ainp", "aout"),
        group = NA_character_,
        lab_txt = make_label(ioname, in_brackets = unit,
                             return_name_if_empty = TRUE, two_lines = FALSE)
      ) |>
      ungroup()
  }
  aux_inp <- if (is.null(aux)) NULL else filter(aux, iotype == "ainp")
  aux_out <- if (is.null(aux)) NULL else filter(aux, iotype == "aout")
  if (!is.null(aux_inp) && nrow(aux_inp) == 0) aux_inp <- NULL
  if (!is.null(aux_out) && nrow(aux_out) == 0) aux_out <- NULL

  # weather factors on the route's (or the node's routes') availability
  wea <- object@weather
  if (nrow(wea) > 0) {
    keep <- if (by_node) {
      is.na(wea$src) | is.na(wea$dst) | wea$src == node | wea$dst == node
    } else {
      on_route(wea, r_src, r_dst)
    }
    wea <- wea[keep, , drop = FALSE]
  }
  if (nrow(wea) > 0) {
    waf_cols <- grep("^wafs?[.]|^wteff$", names(wea), value = TRUE)
    wea <- do.call(rbind, lapply(unique(wea$weather), function(w) {
      io_row(w, "winp", par_lines(wea[wea$weather == w, , drop = FALSE], waf_cols),
             w, "weather")
    }))
  } else {
    wea <- NULL
  }

  center_label <- paste0("cap2act: ", object@cap2act)
  if (by_node) {
    all_nodes <- unique(c(object@routes$src, object@routes$dst))
    center_label <- paste0(center_label, "\n", make_label(
      "Nodes:", in_brackets = paste0(all_nodes, collapse = ", "),
      two_lines = FALSE, bracket_type = "square"))
  } else if (nrow(routes) > 1) {
    center_label <- paste0(center_label, "\nroute ", route, " of ", nrow(routes))
  }
  # costs of the ends in view: each end of a route pays its own
  ends <- if (by_node) node else if (nrow(routes) > 0) c(r_src, r_dst) else NULL
  end_cost <- function(d, col) {
    v <- d[[col]]
    if (is.null(v)) return(NULL)
    k <- !is.na(v) & (is.na(d$region) | d$region %in% ends)
    if (!any(k)) return(NULL)
    r <- ifelse(is.na(d$region[k]), "", as.character(d$region[k]))
    l <- vapply(unique(r), function(i) {
      x <- signif(range(v[k][r == i]), 5)
      paste0(paste(unique(x), collapse = "-"), if (nzchar(i)) paste0(" (", i, ")"))
    }, character(1))
    paste0(col, ": ", paste(l, collapse = ", "))
  }
  center_label <- c(
    center_label,
    end_cost(object@invcost, "invcost"),
    end_cost(object@invcost, "eac"),
    end_cost(object@fixom, "fixom"),
    .draw_par_lines(object@capacity, "^n?cap[.](lo|up|fx)$"))

  rows <- list(inp_par, out_par, aux_inp, aux_out, wea)
  arrow_labels <- unlist(lapply(rows, function(d) d$lab_txt))
  names(arrow_labels) <- unlist(lapply(rows, function(d) d$ioname))
  arrow_labels <- arrow_labels[!duplicated(names(arrow_labels))]

  draw_process(
    ...,
    process_name = if (by_node) {
      paste0(object@name, ", node: ", node)
    } else if (nrow(routes) > 0) {
      paste0(object@name, ", route: ", r_src, arrow, r_dst)
    } else {
      object@name
    },
    process_desc = object@desc,
    single_com_inputs = inp_par,
    single_com_outputs = out_par,
    aux_inputs = aux_inp,
    aux_outputs = aux_out,
    weather_factors = wea,
    arrow_labels = arrow_labels,
    center_label = paste(c(center_label,
                           .draw_stock(object@capacity,
                                       retire = object@optimizeRetirement)),
                         collapse = "\n"),
    show_use_bar = FALSE,
    show_act_bar = FALSE,
    show_iuao_labels = FALSE,
    box_width = box_width,
    box_height = box_height
  )
}
#' @export
#'
#' @exportMethod draw
#' @family draw trade
#' @rdname draw
#' @examples
#' PIPELINE2 <- newTrade(
#'   name = "PIPELINE2",
#'   desc = "Some transport pipeline",
#'   commodity = "OIL",
#'   units = list(capacity = "Mt/year", activity = "Mt", currency = "MUSD"),
#'   routes = data.frame(
#'     src = c("R1", "R1", "R2", "R3"),
#'     dst = c("R2", "R3", "R3", "R2")
#'   ),
#'   trade = data.frame(
#'     src = c("R1", "R1", "R2", "R3"),
#'     dst = c("R2", "R3", "R3", "R2"),
#'     teff = c(0.912, 0.913, 0.923, 0.932)
#'   ),
#'   aux = data.frame(
#'     acomm = c("ELC", "CH4"),
#'     unit = c("MWh", "kt")
#'   ),
#'   aeff = data.frame(
#'     acomm = c("ELC", "CH4", "ELC", "CH4"),
#'     src = c("R1", "R1", "R2", "R3"),
#'     dst = c("R2", "R2", "R3", "R2"),
#'     csrc2ainp = c(.5, NA, .3, NA),
#'     cdst2ainp = c(.4, NA, .6, NA),
#'     csrc2aout = c(NA, .1, NA, .2)
#'   ),
#'   olife = list(olife = 60)
#' )
#' draw(PIPELINE2) # the first route
#' draw(PIPELINE2, route = c("R3", "R2"))
#' draw(PIPELINE2, node = "R2") # every route arriving at and leaving R2
setMethod("draw", "trade", draw.trade)

## draw.commodity, draw.weather ####
# The tiers of a commodity or a weather, one object per declared cluster, in
# the form `.process_variants()` returns. NULL with fewer than two clusters.
#' @noRd
.data_variants <- function(object) {
  clus <- tryCatch(as.character(.variant_levels(object, "cluster")),
                   error = function(e) character())
  if (length(clus) < 2L) return(NULL)
  objs <- lapply(clus, function(k) {
    for (s in methods::slotNames(object)) {
      d <- methods::slot(object, s)
      if (!is.data.frame(d) || !"cluster" %in% names(d) || !nrow(d)) next
      cl <- as.character(d$cluster)
      # a row without a cluster holds for every tier but the roster
      keep <- if (s == "cluster") cl %in% k else is.na(cl) | cl %in% k
      methods::slot(object, s) <- d[keep, , drop = FALSE]
    }
    object
  })
  list(objects = objs,
       prov = data.frame(base = object@name, vintage = NA_character_,
                         cluster = clus, stringsAsFactors = FALSE),
       vintages = NULL, clusters = clus)
}

# Opens the drawing area of one figure, as `draw_process()` does; the caller
# pops the viewport.
#' @noRd
.draw_open_area <- function(newpage = TRUE, area = .draw_area(), background = "white") {
  if (isTRUE(newpage)) {
    grid::grid.newpage()
    if (!is.null(background) && !is.na(background)) {
      grid::grid.rect(gp = grid::gpar(fill = background, col = NA))
    }
    grid::pushViewport(.draw_area_viewport(area))
  } else {
    grid::pushViewport(grid::viewport())
  }
}

# Name and description above a shape whose top edge is at `y` (npc).
#' @noRd
.draw_title <- function(name, desc, y, name_size = 14, desc_size = 10) {
  y <- grid::unit(y, "npc") + grid::unit(0.4 * desc_size, "pt")
  desc <- desc[!is.na(desc) & nzchar(desc)]
  if (length(desc)) {
    grid::grid.text(desc[1], y = y, just = c("centre", "bottom"),
                    gp = grid::gpar(fontsize = desc_size))
    y <- y + grid::unit(1.25 * desc_size, "pt")
  }
  grid::grid.text(name, y = y, just = c("centre", "bottom"),
                  gp = grid::gpar(fontsize = name_size))
}

# "name: value" of a character slot; nothing when it is not set.
#' @noRd
.draw_slot_line <- function(name, value) {
  value <- unique(as.character(value))
  value <- value[!is.na(value) & nzchar(value)]
  if (!length(value)) return(character(0))
  paste0(name, ": ", paste(value, collapse = ", "))
}

# One row per commodity of `@emis` or `@agg`: the arrow's label (with the unit
# of that commodity, a side of the rate's unit) and the factor under it.
#' @noRd
.draw_comm_factors <- function(d, value, side) {
  if (!is.data.frame(d) || !nrow(d)) return(NULL)
  d <- d[!is.na(d$comm) & !is.na(d[[value]]), , drop = FALSE]
  if (!nrow(d)) return(NULL)
  num <- function(x) {
    format(signif(x, 4), scientific = FALSE, drop0trailing = TRUE, trim = TRUE)
  }
  do.call(rbind, lapply(unique(as.character(d$comm)), function(cm) {
    x <- d[as.character(d$comm) == cm, , drop = FALSE]
    rate <- unique(as.character(x$unit))
    rate <- rate[!is.na(rate) & nzchar(rate)]
    own <- if (length(rate) == 1L && grepl("/", rate, fixed = TRUE)) {
      trimws(if (side == "left") sub("/.*$", "", rate) else sub("^.*?/", "", rate))
    }
    data.frame(
      name = cm,
      label = make_label(cm, in_brackets = own, return_name_if_empty = TRUE),
      factor = paste(c(paste(unique(num(range(x[[value]]))), collapse = "-"),
                       if (length(rate) == 1L) rate), collapse = " "),
      stringsAsFactors = FALSE)
  }))
}

# The members of an aggregate: a small circle per commodity on an arc left of
# the circle of radius `r` (inches, centred on a `w` x `h` canvas), joined to
# it by a line, with the weight on its left. No arrow: an aggregate adds up the
# output of its members and takes nothing from them. Past `max_members` the
# last circle stands for the rest.
#' @noRd
.draw_members <- function(d, r, w, h, fill, col, lwd, fontsize,
                          max_members = 8L) {
  if (is.null(d)) return(invisible(NULL))
  name <- d$name
  weight <- paste("x", d$factor)
  if (length(name) > max_members) {
    more <- length(name) - max_members + 1L
    name <- c(name[seq_len(max_members - 1L)], paste0("+", more))
    weight <- c(weight[seq_len(max_members - 1L)], "")
  }
  n <- length(name)
  gap <- 0.25 * r
  size <- max(grid::convertWidth(grid::stringWidth(name), "in", valueOnly = TRUE) *
                fontsize / grid::get.gpar("fontsize")[[1]]) / 2 + 0.04
  size <- max(size, 0.2 * r)
  # the arc spans 120 degrees at most and stays on the canvas: circles that do
  # not fit get smaller, with their text
  step <- function(s) 2 * asin(min(1, 1.1 * s / (r + gap + s)))
  half_of <- function(s) min(pi / 3, (n - 1) * max(step(s), pi / 7.2) / 2)
  full <- size
  size <- min(size, 0.36 * r)
  while (n > 1L && ((n - 1) * step(size) > 2 * pi / 3 ||
                      (r + gap + size) * sin(half_of(size)) + size > 0.49 * h)) {
    size <- 0.95 * size
    if (size < 0.05 * r) break
  }
  fontsize <- fontsize * size / full
  half <- half_of(size)
  ang <- if (n > 1L) seq(half, -half, length.out = n) else 0
  dist <- r + gap + size
  for (i in seq_len(n)) {
    at <- function(k) c(0.5 - k * cos(ang[i]) / w, 0.5 + k * sin(ang[i]) / h)
    grid::grid.lines(c(at(r)[1], at(r + gap)[1]), c(at(r)[2], at(r + gap)[2]),
                     gp = grid::gpar(col = col, lwd = lwd))
    xy <- at(dist)
    grid::grid.circle(xy[1], xy[2], grid::unit(size / min(w, h), "snpc"),
                      gp = grid::gpar(fill = fill, col = col, lwd = lwd))
    grid::grid.text(name[i], xy[1], xy[2], gp = grid::gpar(fontsize = fontsize))
    grid::grid.text(weight[i], xy[1] - (size + 0.04) / w, xy[2], just = "right",
                    gp = grid::gpar(fontsize = fontsize, col = "grey25"))
  }
  invisible(NULL)
}

# fill and border of a commodity and of an aggregate (`@agg`)
.draw_comm_col <- list(comm = c(fill = "#FEF5E7", border = "#B9770E"),
                       agg = c(fill = "#F4ECF7", border = "#7D3C98"))

# Border colour of the box of one object: the one given, or its class's.
#' @noRd
.draw_border <- function(object, given = NULL) {
  if (!is.null(given)) return(given)
  switch(class(object)[1],
    commodity = .draw_comm_col[[if (nrow(object@agg)) "agg" else "comm"]][["border"]],
    weather = "darkgreen",
    "royalblue4")
}

# One commodity (one tier of it): a circle with its basic parameters, the
# commodities it adds up as small circles on the left, its emissions leaving
# on the right.
#' @noRd
.draw_commodity_one <- function(object, newpage = TRUE,
                                area = .draw_area(width = NULL),
                                box_width = .draw_geom$commodity[["w"]],
                                box_height = .draw_geom$commodity[["h"]],
                                arrow_length = 0.175,
                                box_fill = NULL, box_border = NULL,
                                box_lwd = 3,
                                process_name_fontsize = 14,
                                process_desc_fontsize = 10,
                                label_size = 8,
                                arrow_emis_color = "#FF4500",
                                icons = TRUE,
                                fig_background = "white") {
  .draw_open_area(newpage, area, fig_background)
  on.exit(grid::popViewport(1))
  w <- grid::convertWidth(grid::unit(1, "npc"), "in", valueOnly = TRUE)
  h <- grid::convertHeight(grid::unit(1, "npc"), "in", valueOnly = TRUE)
  # the largest circle within the box
  r <- min(box_width * w, box_height * h) / 2
  # an aggregate has its own colours, its members those of a commodity
  col <- .draw_comm_col[[if (nrow(object@agg)) "agg" else "comm"]]
  member <- .draw_comm_col$comm
  if (!is.null(box_fill)) col[["fill"]] <- member[["fill"]] <- box_fill
  if (!is.null(box_border)) col[["border"]] <- member[["border"]] <- box_border

  # heights (inches from the centre) at which `n` flows meet the circle
  dy_of <- function(n) {
    if (n < 2L) numeric(n) else seq(0.65, -0.65, length.out = n) * r
  }
  # `mark` is the width (npc) of the sign the arrows start with
  arrows <- function(d, dir, col, lty = "solid", mark = 0) {
    if (is.null(d)) return(invisible(NULL))
    n <- nrow(d)
    dy <- dy_of(n)
    for (i in seq_len(n)) {
      edge <- 0.5 + dir * sqrt(r^2 - dy[i]^2) / w
      far <- 0.5 + dir * (r / w + mark + arrow_length)
      y <- 0.5 + dy[i] / h
      x <- if (dir < 0) c(far, edge) else c(edge, far)
      grid::grid.lines(
        x = x, y = c(y, y),
        arrow = grid::arrow(type = "closed", angle = 15,
                            length = grid::unit(0.15, "inches")),
        gp = grid::gpar(col = col, fill = col, lwd = 2, lty = lty))
      # labels keep to the part of the arrow outside the circle's width
      x_lab <- 0.5 + dir * (r / w + mark + c(0, arrow_length))
      .draw_arrow_label(d$label[i], x0 = min(x_lab), x1 = max(x_lab), y_line = y,
                        side = if (dir < 0) "input" else "output")
      # the factor under the arrow, moved outward when it is the longer one
      fw <- grid::convertWidth(grid::grobWidth(grid::textGrob(
        d$factor[i], gp = grid::gpar(fontsize = label_size))), "npc", valueOnly = TRUE)
      grid::grid.text(
        d$factor[i],
        x = 0.5 + dir * (r / w + mark + max(arrow_length, fw + 0.02) / 2),
        y = grid::unit(y, "npc") - grid::unit(3, "pt"),
        just = c("centre", "top"),
        gp = grid::gpar(fontsize = label_size, col = "grey25"))
    }
  }
  .draw_members(.draw_comm_factors(object@agg, "agg", "right"), r, w, h,
                fill = member[["fill"]], col = member[["border"]], lwd = box_lwd / 2,
                fontsize = label_size)
  emis <- .draw_comm_factors(object@emis, "emis", "left")
  arrows(emis, 1, arrow_emis_color, lty = "22", mark = .draw_flame_in / w)

  # in shares of the area, as the arrows: a resized figure keeps them together
  grid::grid.circle(r = grid::unit(r / min(w, h), "snpc"),
                    gp = grid::gpar(fill = col[["fill"]], col = col[["border"]],
                                    lwd = box_lwd))
  # `@emis` is emitted when the commodity is burnt: the combustion mark sits
  # where each emission leaves the border
  for (y in dy_of(NROW(emis))) {
    .draw_flame(0.5 + sqrt(r^2 - y^2) / w, 0.5 + y / h, icon = isTRUE(icons),
                col = arrow_emis_color, flame = arrow_emis_color)
  }
  .draw_title(object@name, object@desc, 0.5 + r / h,
              process_name_fontsize, process_desc_fontsize)
  txt <- c(.draw_slot_line("unit", getUnit(object)),
           .draw_slot_line("timeframe", object@timeframe),
           .draw_slot_line("geoframe", object@geoframe),
           .draw_slot_line("limtype", object@limtype))
  grid::grid.text(paste(txt, collapse = "\n"),
                  gp = grid::gpar(fontsize = label_size, lineheight = 1.2))
  invisible(NULL)
}

# The values of a dimension as one string: numbers in order, a run of three or
# more consecutive ones as `first:last`. NULL when there are none.
#' @noRd
.draw_values <- function(x) {
  x <- unique(x[!is.na(x) & nzchar(as.character(x))])
  if (!length(x)) return(NULL)
  if (!is.numeric(x)) return(as.character(x))
  x <- sort(x)
  run <- split(x, cumsum(c(TRUE, diff(x) != 1)))
  unlist(lapply(run, function(v) {
    if (length(v) > 2L) paste0(v[1], ":", v[length(v)]) else as.character(v)
  }), use.names = FALSE)
}

# "name: a, b, c" broken over lines no wider than `width` (npc). Past
# `max_lines` the line ends with "..." and the number of values.
#' @noRd
.draw_vector_lines <- function(name, value, width, fontsize, max_lines = 3L,
                               fontface = "plain") {
  value <- .draw_values(value)
  if (is.null(value)) return(character(0))
  fits <- function(s) {
    grid::convertWidth(grid::grobWidth(grid::textGrob(
      s, gp = grid::gpar(fontsize = fontsize, fontface = fontface))),
      "npc", valueOnly = TRUE) <= width
  }
  n <- length(value)
  end <- paste0("... (", n, ")")
  lines <- character(0)
  line <- paste0(name, ":")
  for (k in seq_len(n)) {
    item <- paste0(value[k], if (k < n) ",")
    last <- length(lines) == max_lines - 1L
    if (fits(paste(line, item, if (last && k < n) end))) {
      line <- paste(line, item)
    } else if (last) {
      return(c(lines, paste(line, end)))
    } else {
      lines <- c(lines, line)
      line <- item
    }
  }
  c(lines, line)
}

# One weather (one tier of it): a rectangle pointed on the right, with its
# parameters, and the regions, weather years and years its series cover.
#' @noRd
.draw_weather_one <- function(object, newpage = TRUE, area = .draw_area(),
                              box_width = .draw_geom$weather[["w"]],
                              box_height = .draw_geom$weather[["h"]],
                              box_fill = "#EEF6EC", box_border = "darkgreen",
                              box_lwd = 3,
                              process_name_fontsize = 14,
                              process_desc_fontsize = 10,
                              label_size = 8,
                              fig_background = "white") {
  .draw_open_area(newpage, area, fig_background)
  on.exit(grid::popViewport(1))
  l <- 0.5 - box_width / 2
  r <- 0.5 + box_width / 2
  b <- 0.5 - box_height / 2
  t <- 0.5 + box_height / 2
  # the point takes a quarter of the width; the text keeps to the rectangle
  neck <- r - 0.25 * box_width
  pad <- 0.04 * box_width
  grid::grid.polygon(
    x = c(l, neck, r, neck, l), y = c(b, b, 0.5, t, t),
    gp = grid::gpar(fill = box_fill, col = box_border, lwd = box_lwd,
                    linejoin = "mitre"))
  .draw_title(object@name, object@desc, t,
              process_name_fontsize, process_desc_fontsize)

  d <- as.data.frame(object@weather)
  val <- d$wval[is.finite(d$wval)]
  vec <- function(name, value) {
    .draw_vector_lines(name, value, width = neck - l - pad, fontsize = label_size,
                       fontface = "bold")
  }
  txt <- c(
    .draw_slot_line("unit", getUnit(object)),
    .draw_slot_line("timeframe", object@timeframe),
    .draw_slot_line("geoframe", object@geoframe),
    if (length(val)) make_label("wval:", val, bracket_type = "square"),
    vec("region", if (any(!is.na(d$region))) d$region else object@region),
    vec("wyear", d$wyear),
    vec("year", d$year))
  if (length(txt)) {
    grid::grid.text(paste(txt, collapse = "\n"), x = l + pad, just = "left",
                    gp = grid::gpar(fontsize = label_size, lineheight = 1.2,
                                    fontface = "bold", col = "black"))
  }
  invisible(NULL)
}

draw.commodity <- function(object, ..., cluster = NULL,
                           cluster_style = c("rail", "none"),
                           max_facets = 24L,
    box_width = .draw_geom$commodity[["w"]],
    box_height = .draw_geom$commodity[["h"]]) {
  .draw_variants(object, function(o, ...) {
    .draw_commodity_one(o, ..., box_width = box_width, box_height = box_height)
  }, ..., cluster = cluster,
                 cluster_style = match.arg(cluster_style), max_facets = max_facets,
                 box_width = box_width, box_height = box_height)
}
#' @return
#' For a commodity, a circle with its unit, `timeframe`, `geoframe` and
#' `limtype`, in another color for an aggregate. The commodities it adds up
#' (`@agg`) are small circles on the
#' left with their weights: no arrow, as nothing is taken from them. Its
#' emissions (`@emis`) leave on the right with the combustion mark, as they arise
#' when it is burnt. The factor is under each arrow.
#' @exportMethod draw
#' @family draw commodity
#' @rdname draw
#'
#' @examples
#' COA <- newCommodity("COA",
#'   desc = "Steam coal", unit = "PJ", timeframe = "ANNUAL",
#'   emis = data.frame(comm = "CO2", unit = "kt/PJ", emis = 94.6)
#' )
#' draw(COA)
setMethod("draw", "commodity", draw.commodity)

draw.weather <- function(object, ..., cluster = NULL,
                         cluster_style = c("rail", "none"),
                         max_facets = 24L,
    box_width = .draw_geom$weather[["w"]],
    box_height = .draw_geom$weather[["h"]]) {
  .draw_variants(object, function(o, ...) {
    .draw_weather_one(o, ..., box_width = box_width, box_height = box_height)
  }, ..., cluster = cluster,
                 cluster_style = match.arg(cluster_style), max_facets = max_facets,
                 box_width = box_width, box_height = box_height)
}
#' @return
#' For a weather, a rectangle pointed on the right with its unit, `timeframe`,
#' `geoframe`, the range of `wval`, and the regions, weather years (`wyear`)
#' and model years (`year`) of its rows. `autoplot()` shows the series.
#' @exportMethod draw
#' @family draw weather
#' @rdname draw
#'
#' @examples
#' WSOL <- newWeather("WSOL",
#'   desc = "Solar capacity factor", timeframe = "HOUR",
#'   weather = data.frame(
#'     region = "R1",
#'     timeslice = sprintf("h%02d", 0:23),
#'     wval = round(pmax(0, sin((0:23 - 6) / 12 * pi)), 2)
#'   )
#' )
#' draw(WSOL)
setMethod("draw", "weather", draw.weather)

## draw.weather ####

#' An internal function to create a character string with a label
#'
#' @param name A character string with the name as the first part of the label
#' @param in_brackets A character string with the content to put in brackets
#' @param make_range A logical value to indicate if the content should be
#' formatted as a range
#' @param two_lines A logical value to indicate if the label should be in
#' two lines
#' @param return_name_if_empty A logical value to return the name if the content
#' of the brackets is NA or empty.
#' @param bracket_type A character string with the type of brackets to use,
#'  one of "round", "square", "curly", "angle", or NULL
#' @noRd
#' @return A character string with the label
make_label <- function(
    name,
    in_brackets = NULL,
    make_range = TRUE,
    two_lines = FALSE,
    return_name_if_empty = FALSE,
    bracket_type = "round", # "round", "square", "curly", "angle", or NULL
    comma = ",") {


  if (is.null(bracket_type)) {
    bracket <- c("", "")
  } else {
    bracket <- switch(bracket_type,
      "round" = c("(", ")"),
      "square" = c("[", "]"),
      "curly" = c("{", "}"),
      "angle" = c("<", ">"),
      "comma" = c(",", ""),
    )
  }
  in_brackets <- in_brackets[!is.na(in_brackets)]
  in_brackets <- in_brackets[in_brackets != ""]
  if (is_empty(in_brackets)) {
    if (isTRUE(return_name_if_empty)) return(name)
    return("")
  }
  if (is.numeric(in_brackets)) {
    if (length(unique(in_brackets)) > 1) {
      in_brackets <- paste0(
        bracket[1],
        format_number(min(in_brackets)),
        comma,
        format_number(max(in_brackets)),
        bracket[2]
      ) |>
        prettyNum(digits = 2, big.mark = "")
    } else {
      in_brackets <- unique(in_brackets) |> format_number()
    }
  } else {
    in_brackets <- unique(in_brackets)
    if (isDebug() && length(in_brackets) > 1)
      cli::cli_warn("Expected one bracketed expression, got {length(in_brackets)}.")
    if (is.null(in_brackets) || is.na(in_brackets)) {
      in_brackets <- NULL
    } else {
      in_brackets <- paste0(bracket[1], in_brackets, bracket[2])
    }
  }

  if (two_lines) {
    label <- paste0(name, "\n", in_brackets)
  } else {
    label <- paste0(name, " ", in_brackets)
  }
  label
}


# draw_process ####

#' An internal function to draw a process
#'
#' @param process_name A character string with the name of the process
#' @param process_desc A character string with the description of the process
#' @param grouped_com_inputs A data frame with the grouped commodity inputs' labels
#' @param single_com_inputs A data frame with the single commodity inputs' labels
#' @param aux_inputs A data frame with the auxiliary inputs' labels
#' @param weather_factors A data frame with the weather factors' labels
#' @param grouped_com_outputs A data frame with the grouped commodity outputs' labels
#' @param single_com_outputs A data frame with the single commodity outputs' labels
#' @param arrow_weather_color A character string with the color of the weather arrows
#' @param arrow_labels A named character vector with the labels of the arrows
#' @param center_label A character string with the label of the cap2act arrow
#' @param part_boxes optional list of inner part boxes (used by the storage
#'   method): each `list(id, title, lines, slot)` draws a small box inside the
#'   process box with its own parameter lines; slots 1..3 read
#'   charger | reservoir | discharger.
#' @param part_links optional list of `list(from, to, label)` links between
#'   part boxes (the storage ratio triangle); links with an empty label are
#'   skipped.
#' @param box_width A numeric value with the width of the process box
#' @param box_height A numeric value with the height of the process box
#' @param box_fill A character string with the fill color of the process box
#' @param box_border A character string with the border color of the process box
#' @param box_lwd A numeric value with the line width of the process box
#' @param process_name_fontsize A numeric value with the font size of the process name
#' @param process_desc_fontsize A numeric value with the font size of the process description
#' @param label_size size of the labels inside the box, in points. The column
#'   headers and the letters of the groups follow it.
#' @param arrow_comm_color A character string with the color of the commodity arrows
#' @param arrow_aux_color A character string with the color of the auxiliary arrows
#' @param arrow_emis_color A character string with the color of the combustion
#'   mark (circle and flame) and of the emission arrows of burnt inputs (drawn
#'   when an emitting commodity is passed to `draw()`)
#'
#' @noRd
# Gap between the inner part boxes, npc.
.draw_part_gap <- 0.012

# Width the widest of the part boxes needs for its lines, npc.
#' @noRd
.draw_part_width <- function(part_boxes, lab_w, cex = 1) {
  max(vapply(part_boxes, function(b) max(
    lab_w(b$title, 7.5 * cex),
    lab_w(c(b$lines, b$stock, b$warn, b$level$label,
            vapply(b$targets, function(t) t$label, character(1))), 5.5 * cex)),
    numeric(1))) + 0.014
}

# Lines of parameters a part box has room for.
#' @noRd
.draw_part_max_lines <- function(box_height, cex = 1) {
  pt <- function(p) grid::convertHeight(grid::unit(p, "pt"), "npc",
                                        valueOnly = TRUE)
  lines_y <- max(0.04, pt(8 * cex + 3))
  max(8L, as.integer((box_height * 0.5 * 0.75 - lines_y) / pt(5.5 * cex * 1.1)))
}

# The values of the flows, each added to the box of the part that drives it:
# the prefix of the parameter, or the capacity `pho2*` and `ret2*` count.
#' @noRd
.draw_part_flows <- function(part_boxes, flows, col) {
  rows <- do.call(rbind, Map(function(d, k) {
    if (is.null(d) || nrow(d) == 0) return(NULL)
    txt <- strsplit(as.character(d$lab_par), "\n", fixed = TRUE)
    data.frame(text = unlist(txt), name = rep(d$ioname, lengths(txt)), col = k)
  }, flows, col))
  rows <- rows[!is.na(rows$text) & nzchar(rows$text), , drop = FALSE]
  if (is.null(rows) || nrow(rows) == 0) return(part_boxes)
  part <- c(cinp = "inp", inp = "inp", stg = "stg", pho = "stg",
            cout = "out", out = "out", ret = "out")[
              sub("^([a-z]+).*$", "\\1", rows$text)]
  lapply(part_boxes, function(b) {
    b$flows <- rows[part %in% b$id, , drop = FALSE]
    b
  })
}

# Inner part boxes for multi-part processes (storage): up to three fixed
# slots -- charger | reservoir | discharger -- inside the main box, each a
# small rounded box with a bold title and its own parameter lines.
# `part_links` draws labelled bracket links under the row (the ratio
# triangle); slots are fixed by declaration order so position encodes the
# role even when a part is absent (its slot stays empty). Coordinates are
# npc within the caller's viewport, matching draw_process()'s main box.
.draw_part_boxes <- function(part_boxes, part_links, box_width, box_height,
                             box_border, cex = 1,
                             span = 0.5 + c(-1, 1) * (box_width / 2 - 0.015)) {
  if (is.null(part_boxes) || length(part_boxes) == 0) return(invisible(NULL))
  ids <- vapply(part_boxes, function(b) b$id, character(1))
  slots <- vapply(part_boxes, function(b) as.integer(b$slot %||% NA_integer_),
                  integer(1))
  if (anyNA(slots)) slots <- seq_along(ids)
  slot_of <- stats::setNames(slots, ids)
  n_slots <- max(3L, slots)
  l <- span[1]
  r <- span[2]
  gap <- .draw_part_gap
  w <- (r - l - (n_slots - 1) * gap) / n_slots
  y_mid <- 0.5 + 0.05          # leave room for the link brackets below
  h <- box_height * 0.5
  slot_x <- function(i) l + (i - 1) * (w + gap) + w / 2
  # heights that follow the text: on a small figure a fixed share of its height
  # is less than a line
  pt <- function(p) grid::convertHeight(grid::unit(p, "pt"), "npc",
                                        valueOnly = TRUE)
  line_h <- pt(5.5 * cex * 1.1)
  title_y <- max(0.02, pt(3.5 * cex + 2))
  lines_y <- max(0.04, pt(8 * cex + 3))
  # one size for the three titles, and one for the lines, that fits the parts
  fit <- function(txt, size, face = "plain") {
    txt <- as.character(unlist(txt))
    txt <- unlist(strsplit(txt[!is.na(txt) & nzchar(txt)], "\n", fixed = TRUE))
    if (!length(txt)) return(size)
    width <- max(vapply(txt, function(s) grid::convertWidth(
      grid::grobWidth(grid::textGrob(s, gp = gpar(fontsize = size,
                                                  fontface = face))),
      "npc", valueOnly = TRUE), numeric(1)))
    size * min(1, (w - 0.012) / width)
  }
  title_size <- fit(lapply(part_boxes, `[[`, "title"), 7 * cex, "bold")
  line_size <- fit(lapply(part_boxes, `[[`, "lines"), 5.5 * cex)
  stock_size <- fit(lapply(part_boxes, `[[`, "stock"), 5.5 * cex)

  for (k in seq_along(part_boxes)) {
    b <- part_boxes[[k]]
    cx <- slot_x(slot_of[[b$id]])
    undetermined <- length(b$warn) > 0
    grid::grid.roundrect(
      x = cx, y = y_mid, width = w, height = h,
      r = grid::unit(0.8, "mm"),
      gp = gpar(fill = grDevices::rgb(1, 1, 1, 0.65),
                col = if (undetermined) "red3" else box_border,
                lty = if (undetermined) "dashed" else "solid",
                lwd = 1))
    grid::grid.text(b$title, x = cx, y = y_mid + h / 2 - title_y,
                    gp = gpar(fontsize = title_size, fontface = "bold"))
    if (!is.null(b$level)) {
      share <- if (is.na(b$level$share)) 0.25 else b$level$share
      inset <- 0.003
      top <- y_mid - h / 2 + inset + share * (h - 2 * inset)
      if (share > 0) {
        grid::grid.rect(
          x = cx, y = y_mid - h / 2 + inset, width = w - 2 * inset,
          height = top - (y_mid - h / 2 + inset), just = c("centre", "bottom"),
          gp = gpar(fill = grDevices::adjustcolor("#6FA8DC", alpha.f = 0.45),
                    col = NA))
      }
      grid::grid.lines(
        x = c(cx - w / 2 + inset, cx + w / 2 - inset), y = c(top, top),
        gp = gpar(col = "#3D7AB8", lwd = 1,
                  lty = if (is.na(b$level$share)) "dashed" else "solid"))
      grid::grid.text(b$level$label, x = cx, y = top + 0.004,
                      just = c("centre", "bottom"),
                      gp = gpar(fontsize = 5.5 * cex, col = "#2B5F94"))
    }
    for (tg in b$targets) {
      inset <- 0.003
      y_tg <- y_mid - h / 2 + inset + tg$share * (h - 2 * inset)
      grid::grid.lines(
        x = c(cx - w / 2 + inset, cx + w / 2 - inset), y = c(y_tg, y_tg),
        gp = gpar(col = "darkorange3", lwd = 1, lty = "22"))
      grid::grid.text(tg$label, x = cx, y = y_tg + 0.004,
                      just = c("centre", "bottom"),
                      gp = gpar(fontsize = 5.5 * cex, col = "darkorange4"))
    }
    if (length(b$stock)) {
      grid::grid.text(paste(b$stock, collapse = "\n"), x = cx,
                      y = y_mid - h / 2 - 0.006, just = c("centre", "top"),
                      gp = gpar(fontsize = stock_size, lineheight = 1.1))
    }
    lines <- b$lines
    if (undetermined) {
      grid::grid.text(
        paste(b$warn, collapse = "\n"),
        x = cx, y = y_mid - h / 2 + 0.012, just = c("centre", "bottom"),
        gp = gpar(fontsize = 5.5 * cex, lineheight = 1.1, col = "red3"))
    }
    col <- rep("black", length(lines))
    size <- rep(line_size, length(lines))
    if (NROW(b$flows)) {
      # with the name of the flow where it fits, in the color of its arrow
      width <- function(s) max(vapply(s, function(k) grid::convertWidth(
        grid::grobWidth(grid::textGrob(k, gp = gpar(fontsize = 5.5 * cex))),
        "npc", valueOnly = TRUE), numeric(1)))
      txt <- paste0(b$flows$text, " (", b$flows$name, ")")
      if (width(txt) > w - 0.012) txt <- b$flows$text
      lines <- c(lines, txt)
      col <- c(col, b$flows$col)
      size <- c(size, rep(5.5 * cex * min(1, (w - 0.012) / width(txt)),
                          length(txt)))
    }
    max_lines <- .draw_part_max_lines(box_height, cex)
    if (length(lines) > max_lines) {
      lines <- c(lines[seq_len(max_lines - 1L)], "...")
    }
    k <- seq_along(lines)
    if (length(lines)) {
      grid::grid.text(
        lines, x = cx - w / 2 + 0.006,
        # in points below the edge: the lines keep their distance in a figure
        # resized after drawing
        y = grid::unit(y_mid + h / 2, "npc") -
          max(grid::unit(0.04, "npc"), grid::unit(8 * cex + 3, "pt")) -
          grid::unit((k - 1) * 5.5 * cex * 1.1, "pt"),
        just = c("left", "top"),
        gp = gpar(fontsize = size[k], col = col[k]))
    }
  }

  # Link brackets: down from the FROM slot, across, up to the TO slot; each
  # subsequent link one step deeper so the labels never overlap.
  # the links start below the stock lines written under the boxes
  stock_h <- stats::setNames(vapply(part_boxes, function(b) {
    n <- sum(lengths(strsplit(as.character(b$stock), "\n", fixed = TRUE)))
    if (n == 0) 0 else 0.012 + n * line_h
  }, numeric(1)), ids)
  depth0 <- max(0.022, pt(7 * cex)) + max(0, stock_h)
  step <- max(0.026, pt(7.5 * cex))
  li <- 0L
  for (lk in part_links) {
    if (is.null(lk$label) || is.na(lk$label) || !nzchar(lk$label)) next
    i <- slot_of[lk$from]
    j <- slot_of[lk$to]
    if (is.na(i) || is.na(j)) next
    li <- li + 1L
    y_top <- y_mid - h / 2
    y_lk <- y_top - depth0 - step * (li - 1L)
    xa <- slot_x(i); xb <- slot_x(j)
    grid::grid.segments(
      x0 = c(xa, xa, xb), y0 = c(y_top - stock_h[[lk$from]], y_lk, y_lk),
      x1 = c(xa, xb, xb), y1 = c(y_lk, y_lk, y_top - stock_h[[lk$to]]),
      gp = gpar(col = box_border, lwd = 0.8, lty = "solid"))
    grid::grid.text(lk$label, x = (xa + xb) / 2, y = y_lk + max(0.009, pt(3.2 * cex)),
                    gp = gpar(fontsize = 5.5 * cex), just = "center")
  }
  invisible(TRUE)
}

# Breaks the lines of a label wider than `width` after a comma; `lab_w`
# measures a text.
#' @noRd
.draw_wrap <- function(label, width, lab_w) {
  rows <- strsplit(label, "\n", fixed = TRUE)[[1]]
  rows <- lapply(rows, function(row) {
    out <- character(0)
    for (part in strsplit(row, ", ", fixed = TRUE)[[1]]) {
      last <- length(out)
      if (last && lab_w(paste0(out[last], ", ", part)) <= width) {
        out[last] <- paste0(out[last], ", ", part)
      } else {
        if (last) out[last] <- paste0(out[last], ",")
        out <- c(out, part)
      }
    }
    if (length(out)) out else ""
  })
  paste(unlist(rows), collapse = "\n")
}

draw_process <- function(
    process_name = "Process",
    process_desc = "Process Description",
    # inputs
    grouped_com_inputs = NULL,
    single_com_inputs = NULL,
    aux_inputs = NULL,
    weather_factors = NULL,
    # combustion factors of the inputs that burn, named by commodity
    combustion = NULL,
    # TRUE marks a burnt input with a flame, FALSE with a circle filled by
    # its combustion factor
    icons = TRUE,
    # the marks tying the flows inside a technology: on a side with several
    # commodities ("auto"), with any ("all"), or never ("none")
    brackets = c("auto", "all", "none"),
    # "rounded" brackets, translucent "bars", or "flow" lines running through
    # the group, use and act nodes
    bracket_style = c("rounded", "bars", "flow"),
    # the column names inp, use, act, out: of the sides with a commodity
    # ("auto"), all four ("all"), or none
    headers = c("auto", "all", "none"),
    # outputs
    grouped_com_outputs = NULL,
    single_com_outputs = NULL,
    aux_outputs = NULL,
    # labels
    arrow_labels = NULL,
    center_label = NULL,
    # inner part boxes (storage): list of list(id, title, lines, slot) and
    # list of list(from, to, label) links -- see .draw_part_boxes(). When
    # given, center_label moves to the top of the box to clear the row.
    part_boxes = NULL,
    part_links = NULL,
    show_inputs = any(
      !is.null(c(
        grouped_com_inputs, single_com_inputs,
        aux_inputs, weather_factors
      )),
      na.rm = T
    ),
    show_outputs = any(!is.null(c(grouped_com_outputs, single_com_outputs)),
      na.rm = T
    ),
    show_use_bar = any(
      !is.null(c(
        grouped_com_inputs, single_com_inputs,
        aux_inputs, weather_factors
      )),
      na.rm = T
    ),
    show_act_bar = any(!is.null(c(grouped_com_outputs, single_com_outputs)),
      na.rm = T
    ),
    show_iuao_labels = FALSE,
    show_all = NULL,
    # draw parameters
    box_width = 0.46,
    box_height = box_width * .draw_ratio,
    arrow_length = 0.175,
    box_fill = rgb(220 / 255, 230 / 255, 242 / 255),
    box_border = "royalblue4",
    box_lwd = 3,
    process_name_fontsize = 14,
    process_desc_fontsize = 10,
    label_size = 6,
    font_spacing = .06,
    fig_background = "white",
    arrow_comm_color = "red3",
    arrow_aux_color = "royalblue4",
    arrow_weather_color = "forestgreen",
    arrow_emis_color = "#FF4500",
    # Corner radius of the process box, in npc. 0 (the default) draws the plain
    # rectangle. Rounding preserves the bounding box, so no label inside moves;
    # keep it small, because `inp`/`out` sit only 0.02 npc in from the vertical
    # edges and a larger radius starts cutting into them.
    box_round = 0,
    # Which vertical edge of the box carries no border. "auto" (the default)
    # drops the border on a side that has NO ARROWS, derived from
    # `show_inputs`/`show_outputs`: a supply or import is open on the left, a
    # demand or export on the right, and a technology/storage/trade -- which
    # flows both ways -- stays fully closed. The open edge makes the box read as
    # a flow entering or leaving the system rather than a sealed container.
    # "none" always draws the closed rectangle; "left" / "right" open that
    # edge whatever the arrows (a supply stays open on the left when a weather
    # arrow enters there: the resource still comes from outside the model).
    # NB an open edge implies a straight outline, so `box_round` is ignored
    # while one is open (a corner radius only makes sense on a closed shape).
    box_open = c("auto", "none", "left", "right"),
    # `newpage = FALSE` draws into whatever viewport is already current instead
    # of clearing the device. That is what lets several processes be composed on
    # one figure -- the faded "ghost" vintages behind a selected one, and the
    # `vintage = "all"` facet layout. It also suppresses the background rect,
    # which would otherwise paint over anything already drawn.
    newpage = TRUE,
    # the drawing area on a page of its own: see `.draw_area()`
    area = .draw_area(box_width = box_width, box_height = box_height)) {
  box_open <- match.arg(box_open)
  brackets <- match.arg(brackets)
  bracket_style <- match.arg(bracket_style)
  headers <- match.arg(headers)
  # commodities of `@input` and `@output`; the emissions and the auxiliary
  # flows are not among them
  n_comm <- function(...) length(unique(stats::na.omit(unlist(
    lapply(list(...), function(d) as.character(d$ioname))))))
  n_cinp <- n_comm(grouped_com_inputs, single_com_inputs)
  n_cout <- n_comm(grouped_com_outputs, single_com_outputs)
  marked <- function(n) switch(brackets, auto = n > 1L, all = n > 0L, none = FALSE)
  mark_use <- isTRUE(show_use_bar) && marked(n_cinp)
  mark_act <- isTRUE(show_act_bar) && marked(n_cout)
  # the flow lines run through both sides
  flow <- identical(bracket_style, "flow") && (mark_use || mark_act)
  if (flow) mark_use <- mark_act <- TRUE
  # The "use" and "act" bracket abscissae are pure geometry. They are read
  # again by the use2cact label, which is drawn whether or not either bracket
  # was, so they cannot live inside the blocks that draw them.
  use_x <- 0.5 - box_width * 0.00
  act_x <- 0.5 + box_width * 0.2
  result <- tryCatch(
    {

      if (isTRUE(show_all)) {
        show_inputs <- TRUE
        show_outputs <- TRUE
        show_use_bar <- TRUE
        show_act_bar <- TRUE
        show_iuao_labels <- TRUE
        headers <- "all"
      }

      if (isTRUE(newpage)) {
        grid::grid.newpage()
        if (!is.null(fig_background) && !is.na(fig_background)) {
          grid::grid.rect(
            x = 0.5, y = 0.5,
            width = 1, height = 1,
            gp = grid::gpar(fill = fig_background, col = NA)
          )
        }
      }
      # Set a viewport. On a page of its own the figure takes the drawing
      # area `area` asks for; composed into a caller's viewport it takes that
      # viewport, which the caller has shaped the same way.
      vp <- if (isTRUE(newpage)) .draw_area_viewport(area) else grid::viewport()
      grid::pushViewport(vp)
      # Pop exactly the one viewport pushed above, not `popViewport(0)` -- that
      # unwinds the WHOLE stack, including any viewport the caller pushed, which
      # is what previously made this function impossible to compose.
      on.exit(grid::popViewport(1))

      # Columns inside the box, placed from the measured width of the labels
      # they must clear: the input group bracket and `use` to the right of the
      # input labels, the output group bracket and `act` to the left of the
      # output labels.
      lab_w <- function(lab, fontsize = label_size) {
        lab <- lab[!is.na(lab) & nzchar(lab)]
        if (!length(lab)) return(0)
        max(vapply(lab, function(s) grid::convertWidth(grid::grobWidth(
          grid::textGrob(s, gp = gpar(fontsize = fontsize))), "npc",
          valueOnly = TRUE), numeric(1)))
      }
      # the labels inside the box start and end at these abscissae, clear of
      # the border on a figure of any size
      pad <- max(0.02 * box_width, grid::convertWidth(
        grid::unit(box_lwd * 0.375 + 2.5, "pt"), "npc", valueOnly = TRUE))
      lab_l <- 0.5 - box_width / 2 + pad
      lab_r <- 0.5 + box_width / 2 - pad
      # headers and group letters follow the size of the labels
      head_size <- label_size * 8 / 6
      circle_r <- 0.07 * label_size / 6
      circle_w <- grid::convertWidth(grid::unit(circle_r, "inches"), "npc",
                                     valueOnly = TRUE)
      flame_r <- grid::convertWidth(grid::unit(.draw_flame_in, "inches"), "npc",
                                    valueOnly = TRUE)
      inp_lab_x <- function(lab, ioname = NULL) {
        burns <- !is.null(combustion) && !is.null(ioname) &&
          ioname %in% names(combustion)
        lab_l + (if (burns) flame_r * 0.8 else 0) + lab_w(lab) + 0.006
      }
      out_lab_x <- function(lab) lab_r - lab_w(lab) - 0.006
      g_in <- grouped_com_inputs
      g_out <- grouped_com_outputs
      group_w <- function(d, skip) {
        if (is.null(d) || !all(c("lab_par", "parameter") %in% names(d))) return(0)
        lab_w(as.character(d$lab_par[d$parameter != skip]))
      }
      w_gin <- group_w(g_in, "ginp2use")
      w_gout <- group_w(g_out, "use2cact")
      shift_in <- if (is.null(combustion)) 0 else flame_r * 0.8
      # a group whose flows print nothing has its bracket at the box edge,
      # leaving the middle of the box to the labels of `use` and `act`
      gin_x <- if (w_gin > 0) {
        min(max(0.5 - box_width * 0.23,
                lab_l + shift_in + w_gin + 0.014),
            0.5 - 0.07)
      } else {
        lab_l + shift_in + 0.03
      }
      gout_x <- if (w_gout > 0) {
        max(min(0.5 + box_width * 0.25,
                lab_r - w_gout - 0.014),
            0.5 + 0.07)
      } else {
        lab_r - 0.03
      }
      if (flow) {
        # room for the curves between the labels and the group nodes
        gin_x <- gin_x + 0.03
        gout_x <- gout_x - 0.03
      }
      # `use` clears the `ginp2use` label, printed to the right of its circle
      w_g2u <- if (is.null(g_in) || !"parameter" %in% names(g_in)) 0 else
        lab_w(as.character(g_in$lab_par[g_in$parameter %in% "ginp2use"]))
      if (w_gin > 0) use_x <- max(use_x, gin_x + 0.04)
      if (w_g2u > 0) use_x <- max(use_x, gin_x + circle_w + w_g2u + 0.02)
      if (w_gout > 0) act_x <- min(act_x, gout_x - 0.04)
      # both brackets clear the labels of the ungrouped commodities too
      single_w <- function(d) if (is.null(d) || !"lab_par" %in% names(d)) 0 else
        lab_w(as.character(d$lab_par))
      w_sin <- single_w(single_com_inputs)
      w_sout <- single_w(single_com_outputs)
      if (w_sin > 0) use_x <- max(use_x, lab_l + shift_in + w_sin + 0.02)
      if (w_sout > 0) act_x <- min(act_x, lab_r - w_sout - 0.02)
      if (flow || identical(headers, "none")) show_iuao_labels <- FALSE
      # Labels of a box without inner columns and with a commodity on one side
      # only: made smaller where the two sides would meet
      side_size <- label_size
      if (!show_iuao_labels && (n_cinp == 0L || n_cout == 0L)) {
        w_left <- max(w_sin, single_w(aux_inputs), single_w(weather_factors))
        w_right <- max(w_sout, single_w(aux_outputs))
        gap <- if (w_left > 0 && w_right > 0) lab_w("n") else 0
        side_size <- label_size *
          min(1, (lab_r - lab_l) / max(w_left + w_right + gap, 1e-6))
      }
      # The headers in the order they stand, those of a side without a
      # commodity left out. They keep a gap between them: `use` and `act` move
      # apart, within what `inp` and `out` leave at the edges.
      heads <- if (show_iuao_labels) {
        c(if (n_cinp > 0L || identical(headers, "all")) c("inp", "use"),
          if (n_cout > 0L || identical(headers, "all")) c("act", "out"))
      }
      head_w <- vapply(c(inp = "inp", use = "use", act = "act", out = "out"),
                       function(h) if (h %in% heads) lab_w(h, head_size) else 0,
                       numeric(1))
      head_gap <- if (length(heads)) lab_w("n", head_size) else 0
      shrink <- min(1, (lab_r - lab_l) /
                      (sum(head_w) + max(0, length(heads) - 1) * head_gap))
      header_size <- head_size * shrink
      head_w <- head_w * shrink
      head_gap <- head_gap * shrink
      apart <- max(0.04 * shrink,
                   if (all(c("use", "act") %in% heads))
                     (head_w[["use"]] + head_w[["act"]]) / 2 + head_gap,
                   # the names under the nodes of the flow lines
                   if (flow) (lab_w("use", 6) + lab_w("act", 6)) / 2 + lab_w("n", 6))
      if (act_x - use_x < apart) {
        mid <- (use_x + act_x) / 2
        use_x <- mid - apart / 2
        act_x <- mid + apart / 2
      }
      if (length(heads)) {
        use_min <- lab_l + head_w[["inp"]] + head_gap + head_w[["use"]] / 2
        act_max <- lab_r - head_w[["out"]] - head_gap - head_w[["act"]] / 2
        if (use_x < use_min) {
          use_x <- use_min
          act_x <- max(act_x, use_x + apart)
        }
        if (act_x > act_max) {
          act_x <- act_max
          use_x <- min(use_x, act_x - apart)
        }
      }
      # The row of inner part boxes is centred, with equal margins for the
      # values of the arrows whether or not there are any, so its place does
      # not depend on the flows. Where the margins do not fit, the row takes
      # the width of the box and each value goes into the box of its part,
      # unless the lines are too many for it and the values fit beside.
      part_span <- 0.5 + c(-1, 1) * (box_width / 2 - 0.015)
      if (!is.null(part_boxes)) {
        cex <- label_size / 6
        room <- max(single_w(aux_inputs), single_w(aux_outputs),
                    single_w(weather_factors), w_sin, w_sout)
        part_w <- .draw_part_width(part_boxes, lab_w, cex)
        # the row between margins of `room`, or NULL where parts of width `w`
        # do not fit
        row_between <- function(room, w) {
          span <- c(lab_l + room + 0.01, lab_r - room - 0.01)
          if (diff(span) >= 3 * w + 2 * .draw_part_gap) span
        }
        span <- row_between(
          max(room, lab_w("stg.ncap2ainp: 0.00")),
          max(part_w, lab_w("stg.invcost: 000/000", 5.5 * cex) + 0.014))
        if (is.null(span)) {
          filled <- .draw_part_flows(
            part_boxes,
            list(aux_inputs, aux_outputs, weather_factors),
            c(arrow_aux_color, arrow_aux_color, arrow_weather_color))
          rows <- max(vapply(filled, function(b)
            length(b$lines) + NROW(b$flows), numeric(1)))
          if (rows > .draw_part_max_lines(box_height, cex)) {
            span <- row_between(room, part_w)
          }
        }
        if (!is.null(span)) {
          part_span <- span
        } else {
          part_boxes <- filled
          no_value <- function(d) {
            if (!is.null(d) && nrow(d) > 0) d$lab_par <- NA_character_
            d
          }
          aux_inputs <- no_value(aux_inputs)
          aux_outputs <- no_value(aux_outputs)
          weather_factors <- no_value(weather_factors)
        }
      }

      # NB this IGNORES `fontsize` and returns the constant `font_spacing`. It
      # is a layout nudge, not a font metric -- do not use it to clear something
      # whose size grid measures for real (a grob height in npc changes with the
      # device; this does not). That mismatch is what made arrow-label pads
      # touch their arrows; see `.draw_arrow_label()`.
      font_in_npc <- function(fontsize) {
        font_spacing
      }

      # The label at the bottom of the box: its place, and the height the
      # brackets stop at. A line wider than the box is broken after a comma.
      bracket_min <- 0.5 - box_height / 2
      in_npc <- function(pt) grid::convertHeight(grid::unit(pt, "pt"), "npc",
                                                 valueOnly = TRUE)
      if (!is.null(center_label)) {
        center_label <- .draw_wrap(center_label, lab_r - lab_l, lab_w)
        # a block of more than two lines (stock, retirement) stands on the
        # bottom edge; a shorter one keeps its place above it
        tall <- lengths(strsplit(center_label, "\n", fixed = TRUE)) > 2
        center_h <- grid::convertHeight(grid::grobHeight(grid::textGrob(
          center_label, gp = gpar(fontsize = label_size, lineheight = 1.1))),
          "npc", valueOnly = TRUE)
        # the text height leaves out the tails below the last line
        center_gap <- in_npc(0.25 * label_size + 2.5)
        center_just <- "center"
        if (!is.null(part_boxes)) {
          # the bottom belongs to the link brackets of the parts; the label
          # moves just under the top edge of the main box
          center_y <- 0.5 + box_height / 2 - max(0.03, center_h / 2 + center_gap)
        } else if (tall) {
          center_y <- 0.5 - box_height / 2 + center_gap
          center_just <- c("centre", "bottom")
          bracket_min <- center_y + center_h + in_npc(3)
        } else {
          center_y <- 0.5 - box_height / 2 + max(0.05, center_h / 2 + center_gap)
          bracket_min <- center_y + center_h / 2 + in_npc(3)
        }
      }
      # lower end of a bracket whose lowest flow is at `y`
      bracket_end <- function(end, y) min(max(end, bracket_min), y - in_npc(3))

      spacing_bw_titles <- 0.2 * font_in_npc(
        max(process_name_fontsize, process_desc_fontsize)
      )

      # Which vertical edge is open: the side with no arrows on it.
      open_side <- if (box_open %in% c("none", "left", "right")) box_open else {
        if (!isTRUE(show_inputs) && isTRUE(show_outputs)) "left"
        else if (isTRUE(show_inputs) && !isTRUE(show_outputs)) "right"
        else "none"
      }

      # Process box. Rounding keeps the same bounding box, so nothing inside
      # moves -- but `inp` sits only 0.02 npc in from the left edge (and `out`
      # mirrors it), so a radius much past that starts eating those labels.
      if (identical(open_side, "none")) {
        # Closed box: ONE grob, exactly as before. Kept on its own path so the
        # common case is byte-for-byte unchanged.
        if (box_round > 0) {
          grid::grid.roundrect(
            x = 0.5, y = 0.5,
            width = box_width,
            height = box_height,
            r = grid::unit(box_round, "npc"),
            gp = gpar(fill = box_fill, col = box_border, lty = "solid",
                      lwd = box_lwd)
          )
        } else {
          grid::grid.rect(
            x = 0.5, y = 0.5,
            width = box_width,
            height = box_height,
            gp = gpar(fill = box_fill, col = box_border, lty = "solid",
                      lwd = box_lwd)
          )
        }
      } else {
        # Open edge: fill with no border, then stroke the three closed edges.
        # Top and bottom span the full width, so only the vertical edge is
        # missing and the box keeps its exact footprint.
        l <- 0.5 - box_width / 2; r <- 0.5 + box_width / 2
        b <- 0.5 - box_height / 2; t <- 0.5 + box_height / 2
        grid::grid.rect(
          x = 0.5, y = 0.5, width = box_width, height = box_height,
          gp = gpar(fill = box_fill, col = NA)
        )
        keep_x <- if (identical(open_side, "left")) r else l
        grid::grid.segments(
          x0 = c(l, l, keep_x), y0 = c(t, b, b),
          x1 = c(r, r, keep_x), y1 = c(t, b, t),
          gp = gpar(col = box_border, lty = "solid", lwd = box_lwd)
        )
      }

      # Process description subtitle
      if (!is_empty(process_desc) && process_desc != "") {
        txt_x <- 0.5 + box_height / 2 +
          max(spacing_bw_titles + font_in_npc(process_desc_fontsize) / 2,
              in_npc(0.5 * process_desc_fontsize + 3))
        grid::grid.text(
          process_desc,
          x = 0.5,
          y = txt_x,
          gp = gpar(fontsize = process_desc_fontsize, just = c("center", "bottom"))
        )
      } else {
        txt_x <- 0.5 + box_height / 2
      }

      # Process label
      name_y <- txt_x + spacing_bw_titles *
        max(process_name_fontsize, process_desc_fontsize) /
        min(process_name_fontsize, process_desc_fontsize) +
        font_in_npc(process_desc_fontsize) / 2
      # clear of the description, or of the box, on a small figure, as far as
      # the top of the drawing area allows
      clear_y <- txt_x + in_npc(
        0.55 * process_name_fontsize +
          if (txt_x > 0.5 + box_height / 2) 0.6 * process_desc_fontsize else 3)
      grid::grid.text(
        process_name,
        x = 0.5,
        y = max(name_y, min(clear_y, 1 - in_npc(0.55 * process_name_fontsize))),
        gp = gpar(fontsize = process_name_fontsize)
      )


      # headers hang a fixed distance under the top edge, whatever the figure size
      # (0.72 of the font size is the height of its tallest letters)
      y_inp_use_act <- grid::unit(0.5 + box_height / 2, "npc") -
        grid::unit(0.72 * head_size + 2, "pt")
      if (show_iuao_labels) {
        header <- function(label, x, just = c("centre", "bottom")) {
          grid::grid.text(label = label, x = x, y = y_inp_use_act, just = just,
                          gp = gpar(fontsize = header_size))
        }
        if ("inp" %in% heads) {
          header("inp", lab_l, c("left", "bottom"))
          header("use", use_x)
        }
        if ("out" %in% heads) {
          header("act", act_x)
          header("out", lab_r, c("right", "bottom"))
        }
      }

      # Inputs ####

      if (show_inputs) {
        # combine all inputs
        inputs <- bind_rows(
          grouped_com_inputs,
          single_com_inputs,
          aux_inputs,
          weather_factors
        )

        if (is.null(inputs[["group"]])) inputs$group <- NA_character_

        # arrow colors
        inputs <- inputs |>
          filter(!is.na(ioname)) |>
          mutate(
            arrow_color = case_when(
              grepl("cinp", iotype) ~ arrow_comm_color,
              grepl("ainp", iotype) ~ arrow_aux_color,
              grepl("winp", iotype) ~ arrow_weather_color
            ),
            order = ifelse(grepl("winp", iotype), 1,
              ifelse(grepl("ainp", iotype), 2,
                ifelse(is.na(group), 3, 4)
              )
            )
          ) |>
          arrange(order, desc(group), desc(ioname))

        # One arrow per commodity: a commodity carrying several inp-side
        # parameters (e.g. cinp2use + cinp2ginp) must not draw twice; its
        # parameter labels stack into one multi-line in-box label.
        inputs <- inputs |>
          group_by(ioname) |>
          mutate(lab_par = paste(unique(lab_par[!is.na(lab_par)]),
                                 collapse = "\n")) |>
          slice_head(n = 1) |>
          ungroup() |>
          arrange(order, desc(group), desc(ioname))
        # inputs

        if (is.null(inputs[["label_hjust"]])) inputs$label_hjust <- 0
        if (is.null(inputs[["label_vjust"]])) inputs$label_vjust <- 0
        if (is.null(inputs[["label_font"]])) inputs$label_font <- side_size
        if (is.null(inputs[["x"]])) inputs$x <- NA
        if (is.null(inputs[["y"]])) inputs$y <- NA

        n_inputs <- nrow(inputs)
        inp_coords <- list() # Store coordinates where arrows touch the box

        if (length(n_inputs) > 0) {
          for (i in seq_len(n_inputs)) {
            # x and y position of the input on the process box
            x_pos <- 0.5 - box_width * 0.5
            y_pos <- 0.5 + (i - (n_inputs + 1) / 2) * (box_height / (n_inputs + 1))
            inputs$x[i] <- x_pos
            inputs$y[i] <- y_pos

            # a burnt input carries the combustion mark on the border; its
            # arrow ends at the mark
            burns <- !is.null(combustion) && grepl("cinp", inputs$iotype[i]) &&
              inputs$ioname[i] %in% names(combustion)

            # draw arrow i
            grid::grid.lines(
              x = c(0.5 - 0.5 * box_width - arrow_length,
                    if (burns) x_pos - flame_r else x_pos),
              y = c(y_pos, y_pos),
              arrow = grid::arrow(
                type = "closed", angle = 15,
                length = grid::unit(0.15, "inches"),
                ends = "last"
              ),
              gp = gpar(col = inputs$arrow_color[i], fill = inputs$arrow_color[i],
                        lwd = 2)
            )
            if (burns) {
              cf <- combustion[[inputs$ioname[i]]]
              .draw_flame(x_pos, y_pos, icon = isTRUE(icons), value = cf,
                          col = arrow_emis_color, flame = arrow_emis_color,
                          label = if (cf != 1) {
                            format(signif(cf, 3), scientific = FALSE,
                                   drop0trailing = TRUE)
                          })
            }

            # Centred along the arrow, sitting just above the line
            .draw_arrow_label(
              arrow_labels[inputs$ioname[i]],
              x0 = 0.5 - 0.5 * box_width - arrow_length, x1 = x_pos,
              y_line = y_pos, side = "input"
            )


            # Add label near the dot, inside the box
            grid::grid.text(
              inputs$lab_par[i],
              x = lab_l + inputs$label_hjust[i] +
                if (burns) flame_r * 0.8 else 0,
              y = y_pos + inputs$label_vjust[i] + .00,
              just = "left",
              gp = gpar(fontsize = inputs$label_font[i])
            )
          } # end for (i in seq_len(n_inputs))

          inp_arrow_spacing <- diff(inputs$y) |> mean(na.rm = TRUE)
          if (is.nan(inp_arrow_spacing) | is.na(inp_arrow_spacing)) {
            inp_arrow_spacing <- 0.1
          }

          # Draw grouping brackets for inputs
          ginp <- inputs |> filter(!is.na(group))

          if (nrow(ginp) > 1) {
            for (g in unique(ginp$group)) {
              ii <- which(ginp$group == g)
              if (length(ii) == 1) {
                warning("Group with only one input", ginp$ioname[ii])
                next
              }

              # at the box edge the bracket keeps to its own rows, as below
              reach <- if (w_gin > 0) 0.4 else 0.25
              y1 <- bracket_end(min(ginp$y[ii]) - reach * inp_arrow_spacing,
                                min(ginp$y[ii]))
              y2 <- max(ginp$y[ii]) + reach * inp_arrow_spacing
              bracket_x <- gin_x

              # group bracket ####
              if (!identical(brackets, "none")) {
                .draw_bracket(bracket_x, y1, y2, dir = 1, style = bracket_style,
                              col = arrow_comm_color)
              }
              if (flow) {
                for (j in ii) {
                  .draw_flow(inp_lab_x(ginp$lab_par[j], ginp$ioname[j]),
                             ginp$y[j], bracket_x, (y1 + y2) / 2,
                             arrow_comm_color)
                }
                .draw_flow(bracket_x, (y1 + y2) / 2, use_x, 0.5, arrow_comm_color)
              }

              # group circle ####
              circle_y <- (y1 + y2) / 2
              circle_x <- bracket_x
              grid::grid.circle(
                x = circle_x, y = circle_y, r = grid::unit(circle_r, "inches"),
                gp = gpar(fill = "white", col = "red3", lwd = 1.0)
              )
              # group number ####
              grid::grid.text(
                label = g,
                x = circle_x,
                y = circle_y,
                gp = gpar(fontsize = head_size)
              )

              # ginp2use ####
              ginp2use <- grouped_com_inputs |>
                filter(group == g, parameter == "ginp2use")
              if (nrow(ginp2use) == 1) {
                grid::grid.text(
                  label = ginp2use$lab_par,
                  x = circle_x + circle_w + 0.006,
                  y = circle_y,
                  just = "left",
                  gp = gpar(fontsize = label_size)
                )
              } else if (nrow(ginp2use) > 1) {
                stop("More than one ginp2use labels for group", g)
              }
            } # end for (g in unique(ginp$group))
            # Add 'ginp' label
            if (show_iuao_labels) header("ginp", bracket_x)
          } # end of groups

          ## "use" bracket #####
          # A weather-driven generator has no `cinp` row at all (it consumes
          # nothing but an aux commodity), and `range()` of nothing is
          # Inf/-Inf with a warning -- there is no bracket to draw.
          cinp <- inputs |> filter(grepl("cinp", iotype))
          if (mark_use && nrow(cinp) > 0) {
            y_use <- range(cinp$y, na.rm = TRUE) + 0.4 * inp_arrow_spacing * c(-1, 1)
            y_use[1] <- bracket_end(y_use[1], min(cinp$y, na.rm = TRUE))

            .draw_bracket(use_x, y_use[1], y_use[2], dir = 1,
                          style = bracket_style, col = arrow_comm_color)
            if (flow) {
              for (j in seq_len(nrow(cinp))) {
                grouped <- !is.na(cinp$group[j]) &&
                  sum(ginp$group == cinp$group[j]) > 1
                if (!grouped) {
                  .draw_flow(inp_lab_x(cinp$lab_par[j], cinp$ioname[j]),
                             cinp$y[j], use_x, 0.5, arrow_comm_color)
                }
              }
            }
          }
        } # end of (length(n_inputs) > 0)
      } # end of show_inputs

      # Outputs ####
      if (show_outputs) {
        # combine all outputs
        outputs <- bind_rows(
          grouped_com_outputs,
          single_com_outputs,
          aux_outputs
        )

        if (is.null(outputs[["group"]])) outputs$group <- NA_character_

        # arrow colors
        outputs <- outputs |>
          filter(!is.na(ioname)) |>
          mutate(
            arrow_color = case_when(
              parameter %in% "emis" ~ arrow_emis_color,
              grepl("cout", iotype) ~ arrow_comm_color,
              grepl("aout", iotype) ~ arrow_aux_color
            ),
            # emissions of burnt inputs come last, under the aux outputs
            order = ifelse(parameter %in% "emis", 0,
              ifelse(grepl("aout", iotype), 1,
                if_else(is.na(group), 2, 3)
              )
            )
          ) |>
          arrange(order, desc(group), desc(ioname))

        if (is.null(outputs[["label_hjust"]])) outputs$label_hjust <- 0
        if (is.null(outputs[["label_vjust"]])) outputs$label_vjust <- 0
        if (is.null(outputs[["label_font"]])) outputs$label_font <- side_size
        if (is.null(outputs[["x"]])) outputs$x <- NA
        if (is.null(outputs[["y"]])) outputs$y <- NA

        out_coms <- outputs$ioname |> unique()
        # A grouped output's use2cact keeps its row (one arrow per output);
        # its value is already printed at the group bracket, so the arrow
        # label is left empty.
        out_pars <- outputs |>
          filter(grepl("out|teff|^emis$", parameter) |
            (!is.na(group) & parameter == "use2cact") |
            (is.na(group) & grepl("cinp2use|use2cact|imp|sup|trade", parameter))) |>
          mutate(lab_par = if_else(!is.na(group) & parameter == "use2cact",
                                   NA_character_, as.character(lab_par)))
        n_outputs <- length(out_coms)

        # One arrow per commodity: a commodity carrying several out-side
        # parameters (e.g. use2cact + cact2cout) must not draw twice; its
        # parameter labels stack into one multi-line in-box label. Keep
        # out_coms order so arrows stay inside the act bracket.
        out_pars <- out_pars |>
          group_by(ioname) |>
          mutate(lab_par = paste(unique(lab_par[!is.na(lab_par)]),
                                 collapse = "\n")) |>
          slice_head(n = 1) |>
          ungroup()
        out_pars <- out_pars[match(out_coms, out_pars$ioname), , drop = FALSE]
        out_pars <- out_pars[!is.na(out_pars$ioname), , drop = FALSE]

        if (length(n_outputs) > 0) {
          stopifnot(nrow(out_pars) == n_outputs)

          for (i in seq_len(n_outputs)) {
            ii <- which(outputs$ioname == out_coms[i]) # can be several parameters

            # x and y position of the output on the process box
            x_pos <- 0.5 + box_width * 0.5
            y_pos <- 0.5 + (i - (n_outputs + 1) / 2) * (box_height / (n_outputs + 1))
            outputs$x[ii] <- x_pos
            outputs$y[ii] <- y_pos

            # draw arrow o; an emission of a burnt input has a dashed shaft
            # under a solid head
            x_end <- 0.5 + 0.5 * box_width + arrow_length
            is_emis <- out_pars$parameter[i] %in% "emis"
            if (is_emis) {
              grid::grid.lines(
                x = c(x_pos, x_end), y = c(y_pos, y_pos),
                gp = gpar(col = out_pars$arrow_color[i], lwd = 2, lty = "21",
                          lineend = "butt")
              )
            }
            grid::grid.lines(
              x = c(if (is_emis) x_end - 0.001 else x_pos, x_end),
              y = c(y_pos, y_pos),
              arrow = grid::arrow(
                type = "closed", angle = 15,
                length = grid::unit(0.15, "inches"),
                ends = "last"
              ),
              gp = gpar(col = out_pars$arrow_color[i], fill = out_pars$arrow_color[i],
                        lwd = 2)
            )

            # Centred along the arrow, sitting just above the line
            .draw_arrow_label(
              arrow_labels[out_pars$ioname[i]],
              x0 = x_pos, x1 = 0.5 + 0.5 * box_width + arrow_length,
              y_line = y_pos, side = "output"
            )

            # Add label near the dot, inside the box
            grid::grid.text(
              out_pars$lab_par[i],
              x = lab_r + out_pars$label_hjust[i],
              y = y_pos + out_pars$label_vjust[i] + .00,
              just = "right",
              gp = gpar(fontsize = out_pars$label_font[i])
            )
          } # end for (i in seq_len(n_outputs))

          # the arrows leave from under the border: the edge is stroked again
          # over their starts
          if (n_outputs > 0 && !identical(open_side, "right")) {
            grid::grid.lines(
              x = rep(0.5 + box_width / 2, 2),
              y = c(0.5 - box_height / 2 + box_round,
                    0.5 + box_height / 2 - box_round),
              gp = gpar(col = box_border, lty = "solid", lwd = box_lwd,
                        lineend = "butt")
            )
          }

          out_arrow_spacing <- diff(unique(outputs$y)) |> mean(na.rm = TRUE)
          if (is.na(out_arrow_spacing)) out_arrow_spacing <- 0.1

          # Draw grouping brackets for outputs
          gout <- outputs |>
            filter(!is.na(group)) |>
            select(group, ioname, y, lab_txt, lab_par, parameter, x, y)

          if (nrow(gout) > 1) {
            for (g in unique(gout$group)) {
              ii <- which(gout$group == g)
              if (length(ii) == 1) {
                warning("Group with only one output", gout$ioname[ii])
                next
              }

              # at the box edge the bracket shares the column with the labels
              # of the neighbouring outputs, so it keeps to its own rows
              reach <- if (w_gout > 0) 0.4 else 0.25
              y1 <- bracket_end(
                min(gout$y[ii], na.rm = TRUE) - reach * out_arrow_spacing,
                min(gout$y[ii], na.rm = TRUE))
              y2 <- max(gout$y[ii], na.rm = TRUE) + reach * out_arrow_spacing
              bracket_x <- gout_x

              # group bracket ####
              if (!identical(brackets, "none")) {
                .draw_bracket(bracket_x, y1, y2, dir = -1, style = bracket_style,
                              col = arrow_comm_color)
              }
              if (flow) {
                .draw_flow(act_x, 0.5, bracket_x, (y1 + y2) / 2, arrow_comm_color)
                for (j in ii[!duplicated(gout$ioname[ii])]) {
                  labs <- gout$lab_par[gout$ioname == gout$ioname[j] &
                                         gout$parameter != "use2cact"]
                  .draw_flow(bracket_x, (y1 + y2) / 2, out_lab_x(labs),
                             gout$y[j], arrow_comm_color)
                }
              }

              # group circle ####
              circle_y <- (y1 + y2) / 2
              circle_x <- bracket_x
              grid::grid.circle(
                x = circle_x, y = circle_y, r = grid::unit(circle_r, "inches"),
                gp = gpar(fill = "white", col = "red3", lwd = 1.0)
              )
              # group number ####
              grid::grid.text(
                label = g,
                x = circle_x,
                y = circle_y,
                gp = gpar(fontsize = head_size)
              )
            }
          } # end of groups

          ## "act" bracket ####
          cout <- outputs |>
            filter(grepl("cout", iotype))
          if (mark_act && nrow(cout) > 0) {
            y_act <- range(cout$y, na.rm = TRUE) + 0.42 * out_arrow_spacing * c(-1, 1)
            y_act[1] <- bracket_end(y_act[1], min(cout$y, na.rm = TRUE))
            .draw_bracket(act_x, y_act[1], y_act[2], dir = -1,
                          style = bracket_style, col = arrow_comm_color)
            if (flow) {
              # the process line: use to act, then on to each output
              if (n_cinp > 0L) {
                .draw_flow(use_x, 0.5, act_x, 0.5, arrow_comm_color)
              }
              for (j in which(!duplicated(cout$ioname))) {
                grouped <- !is.na(cout$group[j]) &&
                  length(unique(gout$ioname[gout$group == cout$group[j]])) > 1
                if (!grouped) {
                  labs <- cout$lab_par[cout$ioname == cout$ioname[j]]
                  .draw_flow(act_x, 0.5, out_lab_x(labs), cout$y[j],
                             arrow_comm_color)
                }
              }
              if (n_cinp > 0L) {
                .draw_flow_node(use_x, 0.5, "use", arrow_comm_color)
              }
              .draw_flow_node(act_x, 0.5, "act", arrow_comm_color)
            }
          } # end of show_act_bar

          ## use2cact labels ####
          if (show_act_bar && show_use_bar &&
            any(grepl("use2cact", outputs$parameter))) {
            use2cact <- outputs |>
              filter(grepl("use2cact", parameter)) |>
              filter(!is.na(group))

            use2cact_x <- (act_x + use_x) / 2

            if (nrow(use2cact) > 0) {
              for (com in unique(use2cact$ioname)) {
                ii <- which(use2cact$ioname == com)

                grid::grid.text(
                  label = use2cact$lab_par[ii],
                  x = use2cact_x,
                  y = use2cact$y[ii],
                  just = "center",
                  gp = gpar(fontsize = label_size)
                )
              } # end of for loop
            } # end of (nrow(use2cact) > 0)
          } # end of show_act_bar && show_use_bar
        } # end of (length(n_outputs) > 0)
      } # end of show_outputs

      # inner part boxes (storage) ####
      if (!is.null(part_boxes)) {
        .draw_part_boxes(part_boxes, part_links, box_width, box_height,
                         box_border, cex = label_size / 6, span = part_span)
      }

      # cap2act ####
      if (!is.null(center_label)) {
        grid::grid.text(
          label = center_label, x = 0.5, y = center_y, just = center_just,
          gp = gpar(fontsize = label_size, lineheight = 1.1)
        )
      } # end of cap2act

      return(invisible(TRUE))
    },
    error = function(e) {
      .emit("Error in draw_process: ", e)
      # `on.exit()` above already pops the viewport this function pushed; do not
      # unwind the caller's stack as well.
      return(invisible(FALSE))
    }
  )
} # end of draw_process

# # dev.off()
# if (F) {
#   "#DCE6F2"
#   "#F0FFF0"
#   "#E6E6FA"
#   "#F0F8FF"
#   "#228B22"
#   "#FFD700"
#   "#556B2F" # Dark Olive Green
#   "#6B8E23"
#   "#808000"
#   "#556B2F"
#   "#B8860B" # Dark Goldenrod
#   "#DAA520"
#   "#708090"
#   "#2F4F4F"
#   "#FF6347"
#   "#FF4500"
#   "#FFA07A"
#   "#FFA500"
#   "#FFD700"
#   "#FF8C00"
# }



# Function to shorten a string
shorten_string <- function(string, n, add_number = NULL) {
  if (nchar(string) > n) {
    # Subtract 2 from n to account for the ".."
    shortened <- substr(string, 1, n)
    if (nchar(string) > n) {
      if (!is.null(add_number)) {
        shortened <- paste0(shortened, "..(", add_number, ")")
      } else {
        shortened <- paste0(shortened, "..")
      }
    }
    return(shortened)
  } else {
    return(string)
  }
}


# Collapse a parameter's values to ONE display string.
#
# A technology grouped by carrier spans many regions, so `@ceff` carries a row
# per region and a naive label prints one entry per region -- 36 of them for
# `E_CCGT` on the 41-node European model, which is unreadable and was never the
# intent. Identical values collapse to a single number; genuinely differing ones
# collapse to a `min-max` range, so the spread stays visible without the list.
#
# @param x numeric vector
# @param accuracy passed to `format_number()`
# @param tol values within this of each other count as identical
# @return a length-1 character, or NA if nothing to show
#' @keywords internal
format_value_range <- function(x, accuracy = .01, tol = 1e-8) {
  x <- suppressWarnings(as.numeric(x))
  x <- x[!is.na(x) & !is.nan(x)]
  if (!length(x)) return(NA_character_)
  if (diff(range(x)) <= tol) return(as.character(format_number(x[1], accuracy)))
  paste0(format_number(min(x), accuracy), "-", format_number(max(x), accuracy))
}

format_number <- function(x, accuracy = .01) {
  sapply(x, function(value) {
    if (is.na(value) || is.nan(value) || is.infinite(value)) {
      return(value)
    } else if (value == 0) {
      "0"
    } else if (value == 1) {
      "1"
    } else if (abs(value) >= 1e4) {
      # For large numbers, show fewer digits with scale suffix
      scales::label_scientific(accuracy = 0)(value)
    } else if (abs(value) < accuracy) {
      # For smaller numbers, allow more precision
      scales::label_scientific(accuracy = accuracy)(value)
    } else {
      scales::label_number(accuracy = accuracy, big.mark = "")(value)
    }
  })
}
