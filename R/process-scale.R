# =========================================================================== #
# Commodity and process scales.
#
# Two nested scales beside the calendar and the geoscale: what a commodity is
# (kind > category > carrier > type) and what a process does (rows of an energy
# balance, with energypal's sectors and process types across them). Plain
# `nestedscales::NestedScale` objects, built from the model's own objects and a
# template (`inst/scales/`), kept in `@misc` of the config and of the scenario.
# `@misc` is outside the content hash, so a scale does not change a model.
# =========================================================================== #

#' @include utils.R process-groups.R
NULL

# -- template ----------------------------------------------------------------

# A template by name (a file of `inst/scales/`), by path, or as a list.
#' @noRd
.scale_template <- function(template = NULL) {
  template <- template %||% "energy_balance"
  if (is.character(template) && length(template) == 1L && !is.na(template)) {
    f <- if (file.exists(template) && !dir.exists(template)) template else
      system.file("scales", paste0(template, ".yml"), package = "energyRt")
    if (!nzchar(f)) {
      known <- sub("[.]yml$", "", list.files(
        system.file("scales", package = "energyRt"), pattern = "[.]yml$"))
      stop("unknown scale template '", template, "'. Give the path of a YAML ",
           "file, or one of: ", paste(known, collapse = ", "), call. = FALSE)
    }
    template <- yaml::read_yaml(f)
  }
  if (!is.list(template) || !is.list(template$commodity)) {
    stop("a scale template needs a `commodity` section; see ",
         "system.file(\"scales\", \"energy_balance.yml\", ",
         "package = \"energyRt\")", call. = FALSE)
  }
  template
}

# The carriers of a template: one row per member a commodity can be given, with
# the members above it. `is` is the member, `label` its readable name.
#' @noRd
.scale_carriers <- function(tpl) {
  row <- function(is, category = NA, carrier = NA, type = NA, kind = "Energy") {
    data.frame(is = is, kind = kind, category = category, carrier = carrier,
               type = type, stringsAsFactors = FALSE)
  }
  ct <- tpl$commodity$category
  out <- lapply(names(ct), function(g) {
    lapply(names(ct[[g]]$carrier), function(k) {
      rbind(row(k, g, k),
            do.call(rbind, lapply(unlist(ct[[g]]$carrier[[k]]$type),
                                  function(ty) row(ty, g, k, ty))))
    })
  })
  kinds <- setdiff(names(tpl$commodity$kind), "Energy")
  out <- do.call(rbind, c(unlist(out, recursive = FALSE),
                          lapply(kinds, function(k) row(k, kind = k))))
  # `Other` is a carrier and a kind: the kind is meant by `kind =` only
  out[!duplicated(out$is), , drop = FALSE]
}

# -- what a name or a description stands for ---------------------------------

# Codes of the template: the whole name, or its parts between `_`.
#' @noRd
.scale_by_code <- function(x, tpl, parts = FALSE) {
  code <- tpl$commodity$code
  key <- toupper(unlist(code, use.names = FALSE))
  val <- rep(names(code), lengths(code))
  if (!parts) return(val[match(toupper(x), key)])
  hit <- rep(NA_character_, length(x))
  todo <- grep("_", x, fixed = TRUE)
  for (i in todo) {
    p <- val[match(toupper(strsplit(x[i], "_", fixed = TRUE)[[1]]), key)]
    p <- unique(p[!is.na(p)])
    if (length(p) == 1L) hit[i] <- p
  }
  hit
}

#' @noRd
.scale_by_word <- function(x, tpl) {
  hit <- rep(NA_character_, length(x))
  for (w in tpl$commodity$word) {
    i <- is.na(hit) & !is.na(x) & grepl(w$pattern, x, ignore.case = TRUE,
                                        perl = TRUE)
    hit[i] <- w$is
  }
  hit
}

# energypal's own names and aliases, compared whole: no fuzzy and no partial
# match. NA without energypal, or where the template has no such member.
#' @noRd
.scale_by_energypal <- function(x, known) {
  if (!requireNamespace("energypal", quietly = TRUE)) {
    return(rep(NA_character_, length(x)))
  }
  m <- .carrier_match(x, "carriers", accept = c("exact", "canonical", "alias"),
                      what = "matched")
  ifelse(m %in% known, m, NA_character_)
}

# The physical dimension of a unit in `convert_data`, NA when it has none.
#' @noRd
.scale_unit_is <- function(unit, dimension) {
  ref <- c(Energy = "PJ", Mass = "kt", Area = "km2", Volume = "m3")[[dimension]]
  vapply(unit, function(u) {
    if (is.na(u) || !nzchar(u)) return(FALSE)
    v <- tryCatch(suppressWarnings(suppressMessages(convert(u, ref, 1))),
                  error = function(e) NA_real_)
    length(v) == 1L && is.numeric(v) && is.finite(v)
  }, NA, USE.NAMES = FALSE)
}

#' @noRd
.scale_by_unit <- function(unit, rules) {
  hit <- rep(NA_character_, length(unit))
  for (r in rules) {
    i <- which(is.na(hit) & !is.na(unit))
    if (!length(i)) break
    ok <- if (!is.null(r$pattern)) {
      grepl(r$pattern, unit[i], ignore.case = TRUE, perl = TRUE)
    } else {
      .scale_unit_is(unit[i], r$dimension)
    }
    hit[i[ok]] <- r$kind
  }
  hit
}

# -- commodities --------------------------------------------------------------

#' @noRd
.scale_chr <- function(o, sl, col = NULL) {
  if (!methods::.hasSlot(o, sl)) return(character())
  v <- methods::slot(o, sl)
  if (!is.null(col)) v <- if (is.data.frame(v)) v[[col]] else NULL
  v <- as.character(v)
  unique(v[!is.na(v) & nzchar(v)])
}

# Main inputs and outputs of an object, auxiliary flows left out.
#' @noRd
.scale_flows <- function(o) {
  own <- .scale_chr(o, "commodity")
  inp <- .scale_chr(o, "input", "comm")
  out <- .scale_chr(o, "output", "comm")
  switch(class(o)[1],
    technology = list(inp = inp, out = out),
    storage = list(inp = if (length(inp)) inp else own,
                   out = if (length(out)) out else own),
    supply = , import = list(inp = character(), out = own),
    demand = , export = list(inp = own, out = character()),
    trade = list(inp = own, out = own),
    list(inp = character(), out = character())
  )
}

# Auxiliary inputs (`side = "inp"`) or outputs (`"out"`) of an object: the
# commodities an `...2ainp` or `...2aout` column of `@aeff` gives a value.
#' @noRd
.scale_aux <- function(o, side = c("inp", "out")) {
  a <- if (methods::.hasSlot(o, "aeff")) methods::slot(o, "aeff")
  if (!is.data.frame(a) || !nrow(a) || is.null(a$acomm)) return(character())
  col <- grep(paste0("2a", match.arg(side), "$"), names(a), value = TRUE)
  i <- rowSums(!is.na(a[col])) > 0
  unique(as.character(a$acomm[i]))
}

# A commodity made from one carrier and turned back into the same one is that
# carrier (a direct-current or a high-voltage level of electricity).
#' @noRd
.scale_by_conversion <- function(nm, is, flows, known) {
  hit <- rep(NA_character_, length(nm))
  carrier <- known$carrier[match(is, known$is)]
  for (i in which(is.na(is))) {
    from <- unlist(lapply(flows, function(f) if (nm[i] %in% f$out) f$inp))
    to <- unlist(lapply(flows, function(f) if (nm[i] %in% f$inp) f$out))
    from <- unique(carrier[match(setdiff(from, nm[i]), nm)])
    to <- unique(carrier[match(setdiff(to, nm[i]), nm)])
    if (length(from) == 1L && !is.na(from) && identical(from, to)) hit[i] <- from
  }
  hit
}

# One row per commodity: its members in every frame and, in `by`, what gave
# them. The first rule that answers decides.
#' @noRd
.classify_commodities <- function(objs, tpl) {
  cls <- vapply(objs, function(o) class(o)[1], "")
  cm <- objs[cls == "commodity"]
  cm <- cm[!duplicated(vapply(cm, function(o) o@name, ""))]
  known <- .scale_carriers(tpl)
  one <- function(x) if (length(x)) x[[1]] else NA_character_
  nm <- vapply(cm, function(o) o@name, "")
  dsc <- vapply(cm, function(o) one(.scale_chr(o, "desc")), "")
  unit <- vapply(cm, function(o) one(.scale_chr(o, "units", "comm")), "")

  is <- by <- rep(NA_character_, length(nm))
  put <- function(hit, how) {
    i <- which(is.na(is) & !is.na(hit))
    is[i] <<- hit[i]
    by[i] <<- how
  }
  emitted <- unique(unlist(lapply(cm, .scale_chr, "emis", "comm")))
  put(ifelse(nm %in% emitted, "Emission", NA_character_), "emission factor")
  put(.scale_by_unit(unit, tpl$commodity$unit$before), "unit")
  put(.scale_by_code(nm, tpl), "code")
  put(.scale_by_energypal(nm, known$is), "energypal")
  put(.scale_by_word(dsc, tpl), "description")
  put(.scale_by_energypal(dsc, known$is), "energypal")

  fl <- lapply(objs, .scale_flows)
  tech <- cls == "technology"
  used <- unique(unlist(lapply(fl[cls != "demand"], `[[`, "inp")))
  wanted <- unique(unlist(lapply(fl[cls == "demand"], `[[`, "inp")))
  # made by a technology and used as an auxiliary input only: the service of an
  # infrastructure (refuelling, charging), whatever its unit
  aux <- unique(unlist(lapply(objs[tech], .scale_aux, "inp")))
  made <- unique(unlist(lapply(fl[tech], `[[`, "out")))
  put(ifelse(nm %in% setdiff(intersect(aux, made), c(used, wanted)), "Service",
             NA_character_), "use")
  # given off as an auxiliary output and taken by nothing: an emission or a loss
  off <- unique(unlist(lapply(objs[tech], .scale_aux, "out")))
  put(ifelse(nm %in% setdiff(off, c(used, wanted, aux, made)), "Emission",
             NA_character_), "use")
  put(.scale_by_code(nm, tpl, parts = TRUE), "code")
  put(.scale_by_conversion(nm, is, fl[tech], known), "use")

  # a commodity made for demand only is a service, unless its unit says energy
  late <- .scale_by_unit(ifelse(is.na(is), unit, NA), tpl$commodity$unit$after)
  put(ifelse(is.na(late) & nm %in% setdiff(wanted, used), "Service",
             NA_character_), "use")
  energy <- is.na(is) & late %in% "Energy"
  put(ifelse(late %in% "Energy", "Other", late), "unit")

  out <- known[match(is, known$is), c("kind", "category", "carrier", "type")]
  # `Other` found by an energy unit is the carrier, else the kind
  none <- is.na(is)
  out$kind[none] <- "Other"
  by[none] <- "none"
  out <- data.frame(out, comm = nm, by = by, stringsAsFactors = FALSE)
  out$infrastructure <- nm %in% setdiff(intersect(aux, made), c(used, wanted)) &
    out$kind %in% "Service"
  out$unit <- unit
  out$desc <- dsc
  out$known <- !(none | energy)
  rownames(out) <- NULL
  out
}

# The commodity table as a nested scale.
#' @noRd
.commodity_scale <- function(tab, tpl, extra = character()) {
  carr <- .scale_carriers(tpl)
  .scale_build(
    tab, "comm", c("kind", "category", "carrier", "type", extra),
    order = list(kind = names(tpl$commodity$kind),
                 category = names(tpl$commodity$category),
                 carrier = unique(carr$carrier), type = unique(carr$type)),
    labels = .scale_label_rows(tpl$commodity), tpl = tpl)
}

# Readable names of the members of the commodity frames.
#' @noRd
.scale_label_rows <- function(sec) {
  ct <- sec$category
  carr <- unlist(lapply(unname(ct), function(g)
    lapply(g$carrier, function(k) k$label)))
  rbind(
    data.frame(frame = "kind", member = names(sec$kind),
               label = unlist(sec$kind, use.names = FALSE)),
    data.frame(frame = "category", member = names(ct),
               label = vapply(ct, function(g) g$label, "", USE.NAMES = FALSE)),
    data.frame(frame = "carrier", member = names(carr), label = unname(carr)))
}

# -- processes ----------------------------------------------------------------

# flow -> block, and sector -> type, of a template.
#' @noRd
.scale_flow_block <- function(tpl) {
  b <- tpl$process$block
  stats::setNames(rep(names(b), lengths(lapply(b, `[[`, "flow"))),
                  unlist(lapply(b, function(x) names(x$flow)), use.names = FALSE))
}

# The first row of the template's words that occurs in one of the `texts`, in
# the order the texts are given; `flow` keeps to the rows of that flow.
#' @noRd
.scale_sector_word <- function(texts, tpl, flow = NULL) {
  for (x in texts[!is.na(texts)]) for (w in tpl$process$word) {
    if (!is.null(flow) && !identical(w$flow, flow)) next
    if (grepl(w$pattern, x, ignore.case = TRUE, perl = TRUE)) return(w)
  }
  NULL
}

# Sector and type of a flow, by the carrier of its input or output.
#' @noRd
.scale_assign <- function(flow, inp, out, tpl) {
  a <- if (!is.na(flow)) tpl$process$assign[[flow]]
  ty <- a$type
  if (is.list(ty)) {
    k <- if (identical(a$by, "out")) out else inp
    ty <- if (!is.na(k)) ty[[k]]
  }
  c(sector = a$sector %||% NA_character_, type = ty %||% NA_character_)
}

# One row per declared process: its members in every frame. `ctab` is the
# commodity table (`.classify_commodities()`, with the user's corrections).
#' @noRd
.classify_processes <- function(objs, ctab, tpl) {
  sec <- tpl$process
  cls <- vapply(objs, function(o) class(o)[1], "")
  objs <- objs[cls %in% c("technology", "storage", names(sec$class))]
  nm <- vapply(objs, function(o) o@name, "")
  objs <- objs[!duplicated(nm)]
  block <- .scale_flow_block(tpl)
  primary <- setdiff(.scale_carriers(tpl)$is,
                     c(names(tpl$commodity$kind), "Electricity", "Heat",
                       "Hydrogen"))
  carr <- .scale_carriers(tpl)
  energy <- carr[carr$kind == "Energy", ]

  one <- function(o) {
    f <- .scale_flows(o)
    ii <- ctab[match(f$inp, ctab$comm), , drop = FALSE]
    oo <- ctab[match(f$out, ctab$comm), , drop = FALSE]
    desc <- .scale_chr(o, "desc")
    cl <- class(o)[1]
    first <- function(x) if (length(x)) x[[1]] else NA_character_
    ci <- first(ii$carrier[!is.na(ii$carrier)])
    co <- first(oo$carrier[!is.na(oo$carrier)])
    word <- NULL
    by <- "class"
    sector <- function(sv) {
      if (any(grepl(sec$transport_unit, sv$unit, ignore.case = TRUE,
                    perl = TRUE))) {
        word <<- .scale_sector_word(c(sv$desc, desc), tpl, "Transport")
        return("Transport")
      }
      word <<- .scale_sector_word(c(sv$desc, desc), tpl)
      word$flow %||% "NotSpecified"
    }

    converts <- cl == "technology" ||
      (cl == "storage" && !setequal(f$inp, f$out))
    flow <- NULL
    if (!converts) {
      own <- if (nrow(ii)) ii else oo
      kind <- first(own$kind)
      if (cl %in% c("supply", "import") && length(desc) &&
          any(grepl(sec$unserved, c(o@name, desc), ignore.case = TRUE,
                    perl = TRUE))) {
        flow <- "Unserved"
        by <- "description"
      } else if (identical(kind, "Energy")) {
        flow <- sec$class[[cl]]
        if (identical(flow, "sector")) flow <- sector(own[0, ])
      } else {
        flow <- if (is.na(kind)) "Other" else sec$kind[[kind]]
      }
      ci <- first(own$carrier)
    } else {
      by <- "outputs"
      has_out <- c(oo$kind, oo$carrier)
      has_inp <- c(ii$kind, ii$carrier)
      key <- function(d) unique(paste(d$carrier, d$type)[d$kind %in% "Energy"])
      same <- length(key(oo)) > 0 && setequal(key(ii), key(oo))
      for (r in sec$technology) {
        if (!all(unlist(r$out) %in% has_out) ||
            !all(unlist(r[["in"]]) %in% has_inp)) next
        if (isTRUE(r$same) && !same) next
        if (isTRUE(r$infrastructure) &&
            !any(oo$infrastructure %in% TRUE)) next
        flow <- r$flow
        break
      }
      if (identical(flow, "sector")) {
        flow <- sector(oo[oo$kind %in% "Service", , drop = FALSE])
      }
      # nothing burnt or converted, or a generic resource: the carrier is in the
      # description, of the process or of what it takes
      generic <- ci %in% unlist(sec$generic)
      if ((is.na(ci) || generic) &&
          isTRUE(block[[flow %||% "Other"]] == "Transformation")) {
        w <- energy[match(.scale_by_word(c(desc, ii$desc), tpl), energy$is), ]
        w <- w[w$is %in% primary, ]
        if (generic) {
          w <- w[w$category %in% energy$category[match(ci, energy$is)], ]
        }
        if (nrow(w)) {
          ci <- w$carrier[1]
          by <- "outputs, description"
        }
      }
    }
    flow <- flow %||% "Other"
    st <- .scale_assign(flow, ci, co, tpl)
    if (is.na(st[["type"]]) && !is.null(word$type)) st[["type"]] <- word$type
    c(flow = flow, carrier = ci, st, out_carrier = co, by = by)
  }
  out <- do.call(rbind, lapply(objs, one))
  if (is.null(out)) return(NULL)
  out <- data.frame(block = unname(block[out[, "flow"]]), out,
                    process = vapply(objs, function(o) o@name, ""),
                    stringsAsFactors = FALSE)
  out$known <- !(out$flow %in% "Other" |
                   (out$flow %in% "ElectricityPlants" & is.na(out$carrier)))
  rownames(out) <- NULL
  out
}

# The process table as a nested scale; `base` is the declared object above the
# solver's names of a scenario.
#' @noRd
.process_scale <- function(tab, tpl, extra = character()) {
  sec <- tpl$process
  frames <- c("block", "flow", "carrier", "sector", "type", extra, "base")
  flows <- .scale_flow_block(tpl)
  carr <- unlist(lapply(unname(tpl$commodity$category), `[[`, "carrier"),
                 recursive = FALSE)
  .scale_build(
    tab, "process", frames,
    order = list(block = names(sec$block), flow = names(flows),
                 carrier = names(carr), sector = names(sec$sector),
                 type = unlist(lapply(sec$sector, `[[`, "type"))),
    labels = .scale_process_labels(tpl), tpl = tpl)
}

# Readable names of the members of the process frames.
#' @noRd
.scale_process_labels <- function(tpl) {
  sec <- tpl$process
  lab <- function(frame, x) {
    x <- lapply(x, function(v) if (is.list(v)) v$label else v)
    data.frame(frame = frame, member = names(x),
               label = unlist(x, use.names = FALSE), stringsAsFactors = FALSE)
  }
  sub <- function(x, k) unlist(lapply(unname(x), `[[`, k), recursive = FALSE)
  rbind(lab("block", sec$block), lab("flow", sub(sec$block, "flow")),
        lab("carrier", sub(tpl$commodity$category, "carrier")),
        lab("sector", sec$sector))
}

# -- a scale of a model or a scenario -----------------------------------------

.scale_defs <- list(
  commodity = list(slot = "commodityScale", leaf = "comm", what = "commodity",
                   frames = c("kind", "category", "carrier", "type")),
  process = list(slot = "processScale", leaf = "process", what = "process",
                 frames = c("block", "flow", "carrier", "sector", "type"))
)

#' @noRd
.scale_stored <- function(x, what) {
  key <- .scale_defs[[what]]$slot
  if (methods::is(x, "scenario")) x@misc[[key]] else x@config@misc[[key]]
}

#' @noRd
.scale_store <- function(x, what, scale) {
  key <- .scale_defs[[what]]$slot
  if (methods::is(x, "scenario")) x@misc[[key]] <- scale else
    x@config@misc[[key]] <- scale
  x
}

#' @noRd
.scale_check_object <- function(x) {
  if (!methods::is(x, "model") && !methods::is(x, "scenario")) {
    stop("a model or a scenario is expected, not an object of class '",
         class(x)[1], "'", call. = FALSE)
  }
  invisible(x)
}

#' @noRd
.scale_meta <- function(s) attr(s, "meta", exact = TRUE)

# A stored scale over the automatic table: its members replace the assigned
# ones, objects it does not have keep theirs, and objects that are gone are left
# out. `extra` are its own levels; a scale built elsewhere keeps to its frames.
# `corrected = TRUE` takes only the members that somebody assigned.
#' @noRd
.scale_overlay <- function(tab, s, what, corrected = FALSE) {
  def <- .scale_defs[[what]]
  st <- as.data.frame(s)
  own <- nestedscales::scale_frames(s)
  leaf <- nestedscales::scale_leaf_column(s)
  own <- setdiff(own, c(leaf, "base"))
  i <- match(tab[[def$leaf]], st[[leaf]])
  by <- .scale_meta(s)$assigned
  if (corrected && !is.null(by)) {
    i[!tab[[def$leaf]] %in% by$member[by$by %in% c("map", "given")]] <- NA
  }
  hit <- !is.na(i)
  built <- !is.null(.scale_meta(s)$template)
  for (f in union(if (built) def$frames, own)) {
    if (is.null(tab[[f]])) tab[[f]] <- NA_character_
    tab[[f]][hit] <- if (f %in% own) st[[f]][i[hit]] else NA_character_
  }
  tab$by[hit] <- if (is.null(by)) "given" else
    by$by[match(tab[[def$leaf]][hit], by$member)]
  tab$known[hit] <- if (is.null(by)) TRUE else
    by$known[match(tab[[def$leaf]][hit], by$member)]
  attr(tab, "extra") <- union(attr(tab, "extra"), setdiff(own, def$frames))
  attr(tab, "frames") <- if (!built) own
  # what a scale built elsewhere says of itself
  attr(tab, "given") <- if (!built) {
    list(name = .scale_meta(s)$name, desc = .scale_meta(s)$desc,
         labels = nestedscales::scale_labels(s))
  }
  tab
}

# The table behind a scale. `stored = FALSE` leaves the scale of `x` itself out;
# a scenario still starts from the scales of its model.
#' @noRd
.scale_table <- function(x, what, tpl, stored = TRUE, model = NULL) {
  scen <- methods::is(x, "scenario")
  mod <- model %||% (if (scen) x@model else x)
  objs <- .collect_model_objects(mod)
  if (what == "commodity") {
    tab <- .classify_commodities(objs, tpl)
  } else {
    tab <- .classify_processes(objs, .scale_table(x, "commodity", tpl,
                                                  model = model), tpl)
  }
  if (is.null(tab) || !nrow(tab)) return(NULL)
  if (scen && !is.null(s <- .scale_stored(mod, what))) {
    tab <- .scale_overlay(tab, s, what)
  }
  if (scen && what == "process") tab <- .scale_variants(tab, x)
  if (stored && !is.null(s <- .scale_stored(x, what))) {
    tab <- .scale_overlay(tab, s, what)
  }
  tab
}

# The declared processes of `tab` replaced by the solver's, with the declared
# object in `base`.
#' @noRd
.scale_variants <- function(tab, scen) {
  nm <- unique(as.character(scen@modInp@sets$process))
  if (!length(nm)) return(tab)
  tv <- .scen_variants(scen)
  base <- nm
  if (!is.null(tv)) {
    i <- match(nm, tv$name)
    base[!is.na(i)] <- as.character(tv$base)[i[!is.na(i)]]
  }
  keep <- attributes(tab)
  keep <- keep[intersect(names(keep), c("extra", "frames", "given"))]
  i <- match(base, tab$process)
  tab <- tab[i, , drop = FALSE]
  tab$process <- nm
  tab$base <- base
  none <- is.na(i)
  tab$block[none] <- tab$flow[none] <- "Other"
  tab$by[none] <- "none"
  tab$known[none] <- FALSE
  rownames(tab) <- NULL
  for (a in names(keep)) attr(tab, a) <- keep[[a]]
  tab
}

# The nested scale of a table.
#' @noRd
.scale_from_table <- function(tab, what, tpl, source = NULL) {
  build <- if (what == "commodity") .commodity_scale else .process_scale
  tpl$source <- source %||% tpl$source
  build(tab, tpl, extra = attr(tab, "extra"))
}

# Frames without a member are left out, rows follow the order of the template.
#' @noRd
.scale_build <- function(tab, leaf, frames, order, labels, tpl) {
  given <- attr(tab, "given")
  if (!is.null(given)) {
    frames <- c(attr(tab, "frames"), intersect("base", names(tab)))
    labels <- given$labels
  }
  frames <- frames[vapply(frames, function(f) any(!is.na(tab[[f]])), NA)]
  key <- lapply(intersect(names(order), names(tab)), function(f)
    match(tab[[f]], order[[f]]))
  tab <- tab[do.call(base::order, c(key, list(seq_len(nrow(tab))))), ,
             drop = FALSE]
  # a model with one carrier has a level that contains the one above it
  s <- suppressWarnings(nestedscales::scale_from_leaftable(
    tab[c(frames, leaf)], frames = frames, leaf = leaf,
    name = given$name %||% (if (leaf == "comm") "commodity" else leaf),
    desc = given$desc %||% paste0(tpl$desc %||% tpl$name, ": ",
                  if (leaf == "comm") "commodities" else "processes"),
    template = if (is.null(given)) tpl$source,
    assigned = data.frame(member = tab[[leaf]], by = tab$by, known = tab$known,
                          stringsAsFactors = FALSE)))
  have <- unlist(lapply(frames, function(f)
    paste(f, nestedscales::scale_members(s, f))))
  labels <- labels[paste(labels$frame, labels$member) %in% have, , drop = FALSE]
  if (nrow(labels)) s <- nestedscales::attach_labels_scale(s, labels)
  s
}

# Corrections of single objects, one row each.
#' @noRd
.scale_apply_map <- function(tab, map, what, tpl) {
  def <- .scale_defs[[what]]
  fail <- function(...) stop("`map`: ", ..., call. = FALSE)
  if (!is.data.frame(map) || !def$leaf %in% names(map)) {
    fail("a data.frame with the column `", def$leaf, "` is expected")
  }
  map <- as.data.frame(lapply(map, as.character), stringsAsFactors = FALSE,
                       check.names = FALSE)
  id <- map[[def$leaf]]
  if (anyNA(id) || anyDuplicated(id)) {
    fail("every `", def$leaf, "` is given once: ",
         paste(unique(id[duplicated(id) | is.na(id)]), collapse = ", "))
  }
  bad <- setdiff(id, c(tab[[def$leaf]], tab$base))
  if (length(bad)) {
    fail("no such ", def$what, " in the model: ", paste(bad, collapse = ", "))
  }
  frames <- attr(tab, "frames") %||% def$frames
  own <- setdiff(names(map), c(def$leaf, frames))
  bad <- intersect(own, c(setdiff(names(tab), attr(tab, "extra")), "leaf",
                          def$frames))
  if (length(bad)) {
    fail("not a name for a new level: ", paste(bad, collapse = ", "))
  }
  template <- is.null(attr(tab, "frames"))
  for (k in seq_len(nrow(map))) {
    # a variant's own row wins over the row of its declared object
    i <- which(tab[[def$leaf]] == id[k])
    if (!is.null(tab$base)) {
      i <- union(i, which(tab$base == id[k] & !tab[[def$leaf]] %in% id))
    }
    new <- unlist(map[k, intersect(names(map), frames), drop = FALSE])
    new <- new[!is.na(new) & nzchar(new)]
    if (template && length(new)) {
      fix <- if (what == "commodity") .scale_fix_commodity else .scale_fix_process
      for (j in i) {
        v <- tryCatch(fix(new, tab[j, ], tpl),
                      error = function(e) fail(id[k], ": ", conditionMessage(e)))
        tab[j, names(v)] <- as.list(v)
      }
    } else {
      for (f in names(new)) tab[[f]][i] <- new[[f]]
    }
    for (f in own) {
      if (is.null(tab[[f]])) tab[[f]] <- NA_character_
      tab[[f]][i] <- map[[f]][k]
    }
    tab$by[i] <- "map"
    if (length(new)) tab$known[i] <- TRUE
  }
  attr(tab, "extra") <- union(attr(tab, "extra"), own)
  if (!template) attr(tab, "frames") <- union(frames, own)
  tab
}

# The members a correction gives a commodity: the finest one named decides those
# above it, and the finer ones are cleared.
#' @noRd
.scale_fix_commodity <- function(new, row, tpl) {
  frames <- .scale_defs$commodity$frames
  if (!is.na(new["kind"]) && length(new) == 1L) {
    if (!new[["kind"]] %in% names(tpl$commodity$kind)) {
      stop("the template has no kind '", new[["kind"]], "'")
    }
    if (new[["kind"]] != "Energy" || !row$kind %in% "Energy") {
      return(c(new, category = NA, carrier = NA, type = NA))
    }
    return(new)
  }
  known <- .scale_carriers(tpl)
  for (f in names(new)) if (!new[[f]] %in% known[[f]]) {
    stop("the template has no ", f, " '", new[[f]], "'")
  }
  for (f in names(new)) known <- known[known[[f]] %in% new[[f]], , drop = FALSE]
  if (!nrow(known)) {
    stop("the template does not have together: ", paste(new, collapse = ", "))
  }
  known <- unlist(known[1, frames])
  last <- max(match(names(new), frames))
  known[seq_along(known) > last] <- NA
  known
}

# The same for a process. A new flow or carrier looks sector and type up again.
#' @noRd
.scale_fix_process <- function(new, row, tpl) {
  sec <- tpl$process
  block <- .scale_flow_block(tpl)
  types <- lapply(sec$sector, function(z) unlist(z$type))
  has <- .scale_template_members(tpl, "process")
  for (f in names(new)) if (!new[[f]] %in% has[[f]]) {
    stop("the template has no ", f, " '", new[[f]], "'")
  }
  get <- function(f) if (f %in% names(new)) new[[f]] else row[[f]]
  out <- c(flow = get("flow"), carrier = get("carrier"))
  out["block"] <- block[[out[["flow"]]]]
  if ("block" %in% names(new) && new[["block"]] != out[["block"]]) {
    stop("the flow '", out[["flow"]], "' belongs to '", out[["block"]],
         "', not to '", new[["block"]], "'")
  }
  st <- c(sector = row$sector, type = row$type)
  if (any(c("flow", "carrier") %in% names(new))) {
    st <- .scale_assign(out[["flow"]], out[["carrier"]], row$out_carrier, tpl)
  }
  if ("sector" %in% names(new)) {
    if (!identical(new[["sector"]], st[["sector"]])) st[["type"]] <- NA
    st["sector"] <- new[["sector"]]
  }
  if ("type" %in% names(new)) {
    at <- names(types)[vapply(types, function(z) new[["type"]] %in% z, NA)]
    if ("sector" %in% names(new) && !new[["sector"]] %in% at) {
      stop("the type '", new[["type"]], "' belongs to '", at[1], "', not to '",
           new[["sector"]], "'")
    }
    st <- c(sector = if (st["sector"] %in% at) st[["sector"]] else at[1],
            type = new[["type"]])
  }
  c(out, st)
}

# Template of a call: the one asked for, that of a stored scale, or the default.
# `source` is what the scale remembers: the name of a shipped template, the
# content of any other.
#' @noRd
.scale_template_of <- function(template, s = NULL) {
  ask <- template %||% (if (!is.null(s)) .scale_meta(s)$template)
  tpl <- .scale_template(ask)
  shipped <- is.null(ask) || (is.character(ask) && !file.exists(ask))
  tpl$source <- if (shipped) ask %||% "energy_balance" else tpl
  tpl
}

#' @noRd
.scale_need <- function(tab, what) {
  if (is.null(tab)) {
    stop("the model has no ", if (what == "commodity") "commodities" else
      "processes", call. = FALSE)
  }
  tab
}

# Both scales of a scenario, as the interpolation leaves them: those of the
# model (or already the scenario's own) over the automatic ones. `given`: the
# scales of the scenario that is interpolated again, whose corrections carry
# over. They feed no parameter, so a failure is a warning.
#' @noRd
.scen_scales <- function(scen, model = scen@model, given = NULL) {
  for (what in names(.scale_defs)) {
    s <- tryCatch({
      old <- .scale_stored(scen, what) %||%
        given[[.scale_defs[[what]]$slot]] %||% .scale_stored(model, what)
      tpl <- .scale_template_of(NULL, old)
      tab <- .scale_table(scen, what, tpl, model = model)
      again <- given[[.scale_defs[[what]]$slot]]
      if (!is.null(tab) && !is.null(again)) {
        tab <- .scale_overlay(tab, again, what, corrected = TRUE)
      }
      if (!is.null(tab)) {
        .scale_say_unknown(.scale_from_table(tab, what, tpl), what, level = 2L)
      }
    }, error = function(e) {
      warning("the ", what, " scale is not built: ", conditionMessage(e),
              call. = FALSE)
      NULL
    })
    if (!is.null(s)) scen <- .scale_store(scen, what, s)
  }
  scen
}

#' @noRd
.scale_say_unknown <- function(s, what, level = 1L) {
  a <- .scale_meta(s)$assigned
  nm <- a$member[!a$known]
  if (length(nm)) {
    .say(length(nm), " of ", nrow(a), " ",
         if (what == "commodity") "commodities" else "processes",
         " not assigned in full: ",
         paste(utils::head(nm, 10), collapse = ", "),
         if (length(nm) > 10) ", ...",
         ". `map` of set", if (what == "commodity") "Commodity" else "Process",
         "Scale() assigns them.", level = level)
  }
  invisible(s)
}

#' @noRd
.get_scale <- function(x, what, template = NULL) {
  .scale_check_object(x)
  s <- if (is.null(template)) .scale_stored(x, what)
  tpl <- .scale_template_of(template, s)
  tab <- .scale_need(.scale_table(x, what, tpl, stored = is.null(template)),
                     what)
  if (!is.null(s) && setequal(tab[[.scale_defs[[what]]$leaf]],
                              as.data.frame(s)[[nestedscales::scale_leaf_column(s)]])) {
    return(s)
  }
  .scale_say_unknown(.scale_from_table(tab, what, tpl), what)
}

#' @noRd
.set_scale <- function(x, what, scale, map, template, drop) {
  .scale_check_object(x)
  def <- .scale_defs[[what]]
  if (drop) {
    if (!is.null(map)) {
      stop("`scale = NULL` removes the stored scale; `map` has no use with it",
           call. = FALSE)
    }
    return(.scale_store(x, what, NULL))
  }
  if (!is.null(scale)) {
    if (!inherits(scale, "nestedscales::NestedScale")) {
      stop("`scale` is a NestedScale, or NULL to remove the stored one",
           call. = FALSE)
    }
    x <- .scale_store(x, what, scale)
  }
  # corrections add to what is stored; without them the scale is built anew
  old <- if (!is.null(scale) || !is.null(map)) .scale_stored(x, what)
  tpl <- .scale_template_of(template, old)
  tab <- .scale_need(.scale_table(x, what, tpl, stored = !is.null(old)), what)
  if (!is.null(scale)) {
    leaves <- as.data.frame(scale)[[nestedscales::scale_leaf_column(scale)]]
    if (!any(tab[[def$leaf]] %in% leaves)) {
      stop("no ", def$what, " of the model is in `scale`; its lowest level ",
           "holds their names", call. = FALSE)
    }
  }
  if (!is.null(map)) tab <- .scale_apply_map(tab, map, what, tpl)
  s <- .scale_from_table(tab, what, tpl)
  .scale_say_unknown(s, what)
  .scale_store(x, what, s)
}

#' Process and commodity scales
#'
#' @description
#' Two nested scales of a model or a scenario, beside its calendar and its
#' geoscale. The commodity scale says what a commodity is, the process scale
#' what a process does. Both are [`NestedScale`][nestedscales::NestedScale]
#' objects, built from the model's own objects: classes, inputs and outputs,
#' units and descriptions.
#'
#' * commodities: `kind > category > carrier > type > comm`;
#' * processes: `block > flow > carrier > sector > type > process`.
#'
#' `block` and `flow` are the rows of an energy balance. `sector` and `type` cut
#' across them, with the names of the `processes` palette of energypal;
#' `category`, `carrier` and `type` of a commodity are those of its `carriers`
#' palette. A level that has no member in the model is left out.
#'
#' `getCommodityScale()` and `getProcessScale()` return the stored scale, or
#' build one. `setCommodityScale()` and `setProcessScale()` build, correct,
#' replace or remove the stored one.
#'
#' @details
#' [interpolate_model()] stores both scales in the scenario: those of the model,
#' or the automatic ones. In a scenario the lowest level holds the names the solver uses, and the level
#' `base` above them the declared process, see [getVariants()]. Corrections made in
#' a scenario are kept when it is interpolated again.
#'
#' An object added to the model after its scale was stored is assigned
#' automatically, an object that is gone is left out.
#'
#' What cannot be assigned goes to `Other` and is named in a message, as is a
#' power plant whose carrier is not known.
#'
#' `getData(proframe =, commframe =)` sums results to the frames of the scales,
#' see [getData()].
#'
#' The scales are kept in the `misc` slot of the model's `config` and of the
#' scenario. They are not a part of the model's inputs and do not change its
#' hash, unless a constraint selects its processes or commodities by them, see
#' [newConstraint()].
#'
#' @param object a `model` or a `scenario`.
#' @param template name of a shipped template, path of a YAML file, or a list
#'   read from one. The default is `"energy_balance"`, or the template of the
#'   stored scale. In the `get` functions a template builds the scale anew,
#'   without the stored one.
#' @param scale a finished `NestedScale` with the names of the commodities or
#'   processes on its lowest level, or `NULL` to remove the stored scale. When
#'   neither `scale` nor `map` is given, the scale is built and stored.
#' @param map data.frame with the corrections of single objects: the column
#'   `comm` or `process`, and one column for every level to correct. The levels
#'   above follow, and so do `sector` and `type` when the flow or the carrier
#'   changes. A column with another name is a new level with members of your own.
#'   In a scenario `process` may also name the declared process, for all its
#'   variants.
#'
#' @return `getCommodityScale()` and `getProcessScale()`: a `NestedScale`;
#'   `as.data.frame()` gives its table. `setCommodityScale()` and
#'   `setProcessScale()`: `object` with the scale stored.
#' @family process model
#' @name process_scale
#' @examples
#' \donttest{
#' mod <- build_topia(as = "model")
#' getCommodityScale(mod)
#' as.data.frame(getProcessScale(mod))
#'
#' # correct one process, and add a level of your own
#' mod <- setProcessScale(mod, map = data.frame(process = "EBIO",
#'                                              flow = "CHPPlants"))
#' mod <- setProcessScale(mod, map = data.frame(process = c("ECOA", "EGAS"),
#'                                              ets = "ETS"))
#' getProcessScale(mod)
#'
#' # back to the automatic one
#' mod <- setProcessScale(mod, NULL)
#' }
NULL

#' @rdname process_scale
#' @export
getCommodityScale <- function(object, template = NULL) {
  .get_scale(object, "commodity", template)
}

#' @rdname process_scale
#' @export
getProcessScale <- function(object, template = NULL) {
  .get_scale(object, "process", template)
}

#' @rdname process_scale
#' @export
setCommodityScale <- function(object, scale, map = NULL, template = NULL) {
  drop <- !missing(scale) && is.null(scale)
  .set_scale(object, "commodity", if (!missing(scale)) scale, map, template,
             drop)
}

#' @rdname process_scale
#' @export
setProcessScale <- function(object, scale, map = NULL, template = NULL) {
  drop <- !missing(scale) && is.null(scale)
  .set_scale(object, "process", if (!missing(scale)) scale, map, template, drop)
}

# -- results by a frame: getData(proframe =, commframe =, unit =) --------------

# The table of a scale over several scenarios (the runs or the base year of one)
# and the order of the members of each frame.
#' @noRd
.scale_lookup <- function(scens, what) {
  def <- .scale_defs[[what]]
  ss <- lapply(scens, function(x) .quiet(.get_scale(x, what)))
  tab <- unique(dplyr::bind_rows(lapply(ss, as.data.frame)))
  # a clustered commodity is one member of the scale, the solver has its tiers
  if (what == "commodity") {
    tab <- dplyr::bind_rows(c(list(tab), lapply(scens, function(x) {
      v <- .scale_tiers(x)
      i <- match(v$base, tab$comm)
      v <- v[!is.na(i), , drop = FALSE]
      out <- tab[i[!is.na(i)], , drop = FALSE]
      out$comm <- v$name
      out
    })))
  }
  tab <- tab[!duplicated(tab[[def$leaf]]), , drop = FALSE]
  fr <- unique(c(def$frames, unlist(lapply(ss, nestedscales::scale_frames))))
  ord <- lapply(stats::setNames(fr, fr), function(f) {
    unique(unlist(lapply(ss, function(s) {
      if (f %in% nestedscales::scale_frames(s)) nestedscales::scale_members(s, f)
    })))
  })
  for (f in setdiff(fr, names(tab))) tab[[f]] <- NA_character_
  list(table = tab, leaf = def$leaf, frames = fr, order = ord)
}

# A scale as a group of a constraint reads it: the table, with the declared
# object of a tier or a variant in `base`, the frames, and the members of the
# template, which a model need not have.
#' @noRd
.scale_groups <- function(x, what) {
  tpl <- .scale_template_of(NULL, .scale_stored(x, what))
  if (methods::is(x, "scenario")) {
    look <- .scale_lookup(list(x), what)
  } else {
    tab <- as.data.frame(.quiet(.get_scale(x, what)))
    def <- .scale_defs[[what]]
    look <- list(table = tab, leaf = def$leaf,
                 frames = unique(c(def$frames, setdiff(names(tab), def$leaf))))
  }
  tab <- look$table
  for (f in setdiff(look$frames, names(tab))) tab[[f]] <- NA_character_
  if (what == "commodity") {
    v <- if (methods::is(x, "scenario")) .scale_tiers(x)
    tab$base <- dplyr::coalesce(as.character(v$base[match(tab$comm, v$name)]),
                                tab$comm)
  }
  look$table <- tab
  look$known <- .scale_template_members(tpl, what)
  look
}

#' @noRd
.scale_template_members <- function(tpl, what) {
  if (what == "commodity") {
    return(as.list(.scale_carriers(tpl)[.scale_defs$commodity$frames]))
  }
  sec <- tpl$process
  block <- .scale_flow_block(tpl)
  list(block = names(sec$block), flow = names(block),
       carrier = .scale_carriers(tpl)$carrier, sector = names(sec$sector),
       type = unlist(lapply(sec$sector, `[[`, "type"), use.names = FALSE))
}

# The objects in a group: in any of the members of a frame, in all frames.
#' @noRd
.scale_group <- function(look, group, arg, label) {
  frames <- setdiff(look$frames, "base")
  bad <- setdiff(names(group), frames)
  if (length(bad)) {
    stop(label, ": unknown frame in `", arg, "`: ", paste(bad, collapse = ", "),
         ". Use one or more of: ", paste(frames, collapse = ", "), ".",
         call. = FALSE)
  }
  tab <- look$table
  keep <- rep(TRUE, nrow(tab))
  for (f in names(group)) {
    has <- unique(tab[[f]][!is.na(tab[[f]])])
    bad <- setdiff(group[[f]], c(has, look$known[[f]]))
    if (length(bad)) {
      stop(label, ": `", arg, "` has no ", f, " '",
           paste(bad, collapse = "', '"), "'. The model has: ",
           paste(has, collapse = ", "), ".", call. = FALSE)
    }
    keep <- keep & tab[[f]] %in% group[[f]]
  }
  tab[[look$leaf]][keep]
}

# `interpolate_model(group_sets = )`: NULL for none, TRUE for all frames, or the
# names of frames.
#' @noRd
.group_sets_arg <- function(x) {
  if (is.null(x) || isFALSE(x)) return(NULL)
  if (isTRUE(x)) return(TRUE)
  if (!is.character(x) || !length(x) || anyNA(x) || !all(nzchar(x))) {
    stop("`group_sets` takes TRUE, FALSE or names of frames, as ",
         "c(\"flow\", \"carrier\").", call. = FALSE)
  }
  unique(x)
}

# The groups of both scales as sets of the solver's model: `progroup` with
# `mProGroup`, `commgroup` with `mCommGroup`.
#' @noRd
.scen_group_sets <- function(scen, frames, fmp) {
  scen@misc$group_sets <- frames
  if (is.null(frames)) return(scen)
  look <- lapply(stats::setNames(nm = names(.scale_defs)), .scale_groups,
                 x = scen)
  has <- lapply(look, function(l) setdiff(l$frames, "base"))
  if (!isTRUE(frames)) {
    bad <- setdiff(frames, unlist(has))
    if (length(bad)) {
      stop("`group_sets`: unknown frame ", paste(bad, collapse = ", "),
           ". Use one or more of: ",
           paste(unique(unlist(has)), collapse = ", "), ".", call. = FALSE)
    }
  }
  for (what in names(look)) {
    process <- what == "process"
    set <- if (process) "progroup" else "commgroup"
    leaf <- look[[what]]$leaf
    known <- as.character(scen@modInp@sets[[leaf]])
    tab <- look[[what]]$table
    tab <- tab[tab[[leaf]] %in% known, , drop = FALSE]
    d <- do.call(rbind, lapply(
      if (isTRUE(frames)) has[[what]] else intersect(frames, has[[what]]),
      function(f) {
        i <- !is.na(tab[[f]])
        if (!any(i)) return(NULL)
        data.frame(group = paste0(f, "_", tab[[f]][i]),
                   leaf = tab[[leaf]][i], stringsAsFactors = FALSE)
      }))
    if (!NROW(d)) next
    # a name every solver language reads without quotes
    nm <- gsub("[^A-Za-z0-9_]", "_", d$group)
    two <- unique(data.frame(nm, d$group))
    if (anyDuplicated(two$nm)) {
      stop("`group_sets`: groups with the same name for the solver, ",
           two$nm[duplicated(two$nm)][1], ": ",
           paste(two$d.group[two$nm == two$nm[duplicated(two$nm)][1]],
                 collapse = ", "), ".", call. = FALSE)
    }
    d <- unique(data.frame(nm, d$leaf, stringsAsFactors = FALSE))
    names(d) <- c(set, leaf)
    scen@modInp@sets[[set]] <- unique(d[[set]])
    scen@modInp@parameters[[set]] <- d2p(scen@modInp@parameters[[set]],
                                         scen@modInp@sets[[set]], fmp(set))
    scen <- update_parameter(scen, if (process) "mProGroup" else "mCommGroup", d)
  }
  scen
}

# Whether constraints among `args` take groups from a scale that differs between
# the two models.
#' @noRd
.scales_matter <- function(object, model, args) {
  if (!methods::is(object, "model")) return(FALSE)
  objs <- unlist(lapply(args, function(a) {
    if (methods::is(a, "repository")) a@data else list(a)
  }), recursive = FALSE)
  grouped <- vapply(objs, function(o) methods::is(o, "constraint") &&
    any(vapply(o@lhs, function(s) length(.summand_groups(s)) > 0, NA)), NA)
  tab <- function(m, w) {
    s <- .scale_stored(m, w)
    if (!is.null(s)) as.data.frame(s)
  }
  any(grouped) && !all(vapply(names(.scale_defs), function(w)
    identical(tab(object, w), tab(model, w)), NA))
}

# What the groups in the constraints of a model or a scenario stand for: one
# text per term, NULL without groups.
#' @noRd
.scale_groups_used <- function(x) {
  mod <- if (methods::is(x, "scenario")) x@model else x
  objs <- .collect_model_objects(mod)
  objs <- objs[vapply(objs, methods::is, NA, "constraint")]
  look <- list()
  out <- unlist(lapply(objs, function(o) lapply(o@lhs, function(sm) {
    g <- .summand_groups(sm)
    lapply(names(g), function(arg) {
      what <- if (arg == "proframe") "process" else "commodity"
      if (is.null(look[[what]])) look[[what]] <<- .scale_groups(x, what)
      paste(c(o@name, arg, sort(.scale_group(look[[what]], g[[arg]], arg,
                                             o@name))), collapse = "\r")
    })
  })), use.names = FALSE)
  out
}

# The names the solver has for the tiers of clustered commodities.
#' @noRd
.scale_tiers <- function(scen) {
  objs <- .collect_model_objects(scen)
  objs <- objs[vapply(objs, methods::is, NA, "commodity")]
  prefix <- .variant_prefix(scen)
  out <- lapply(objs, function(o) {
    cl <- unique(.declared_clusters(o)$cluster)
    if (!length(cl)) return(NULL)
    nm <- vapply(cl, function(k) .variant_name(o@name, NA, k, prefix), "")
    data.frame(name = unname(nm), base = o@name, stringsAsFactors = FALSE)
  })
  out <- do.call(rbind, c(list(data.frame(name = character(),
                                          base = character())), out))
  # a scenario interpolated without tiers has none
  known <- as.character(scen@modInp@sets$comm)
  if (length(known)) out <- out[out$name %in% known, , drop = FALSE]
  rownames(out) <- NULL
  out
}

#' @noRd
.scale_check_frames <- function(frames, look, arg) {
  if (is.null(frames)) return(NULL)
  if (!is.character(frames) || anyNA(frames) || anyDuplicated(frames)) {
    stop("`", arg, "` is the names of frames, each given once", call. = FALSE)
  }
  bad <- setdiff(frames, c(look$frames, look$leaf))
  if (length(bad)) {
    stop("Unknown '", arg, "' = '", paste(bad, collapse = "', '"),
         "'. Use one or more of: ",
         paste(c(look$frames, look$leaf), collapse = ", "), call. = FALSE)
  }
  frames
}

# Declared units of a scenario: those of commodities, and of processes by what
# they measure (`capacity`, `activity`; `stock` is the unit of what is stored).
#' @noRd
.scale_units <- function(scen) {
  objs <- .collect_model_objects(scen)
  cls <- vapply(objs, function(o) class(o)[1], "")
  cm <- objs[cls == "commodity"]
  comm <- stats::setNames(vapply(cm, .levcost_unit_of, ""),
                          vapply(cm, function(o) o@name, ""))
  v <- .scale_tiers(scen)
  comm <- c(comm, stats::setNames(comm[v$base], v$name))
  pr <- objs[cls %in% c("technology", "storage", "trade")]
  one <- function(o, k) .object_units(o, k) %||% NA_character_
  nm <- vapply(pr, function(o) o@name, "")
  col <- function(k) {
    stats::setNames(vapply(pr, one, "", k = k), nm)
  }
  stock <- vapply(pr, function(o) {
    u <- unname(comm[.scale_chr(o, "commodity")])
    if (length(u) && !is.na(u[1])) u[1] else one(o, "activity")
  }, "")
  list(commodity = comm, capacity = col("capacity"), activity = col("activity"),
       stock = stats::setNames(stock, nm),
       currency = .model_currency(scen@model) %||% NA_character_)
}

# The unit of every row of a result table; NA where the model does not say.
#' @noRd
.scale_row_units <- function(df, var, units, base) {
  kind <- .variables[[var]]$unit %||% ""
  if (identical(kind, "currency")) return(rep(units$currency, nrow(df)))
  if ("comm" %in% names(df)) {
    return(unname(units$commodity[as.character(df$comm)]))
  }
  pc <- .process_col(names(df))
  if (identical(kind, "commodity")) kind <- "stock"
  if (!length(pc) || is.null(units[[kind]])) {
    return(rep(NA_character_, nrow(df)))
  }
  p <- as.character(df[[pc]])
  b <- unname(base[p])
  unname(units[[kind]][ifelse(is.na(b), p, b)])
}

#' @noRd
.scale_check_unit <- function(unit) {
  if (is.null(unit)) return(invisible())
  ok <- is.character(unit) && length(unit) == 1L && !is.na(unit) &&
    !is.null(tryCatch(.find_unit(unit)$coef, error = function(e) NULL))
  if (!ok) {
    stop("`unit` is one unit that convert() knows, as \"PJ\"", call. = FALSE)
  }
  invisible()
}

#' @noRd
.apply_scale_frames <- function(ll, scens, proframe, commframe, unit) {
  .scale_check_unit(unit)
  cache <- list()
  of <- function(sc) {
    if (is.null(cache[[sc]])) {
      own <- scens[names(scens) == sc]
      pro <- .scale_lookup(own, "process")
      com <- if (length(commframe)) .scale_lookup(own, "commodity")
      base <- pro$table[["base"]] %||% pro$table$process
      cache[[sc]] <<- list(
        pro = pro, com = com, units = .scale_units(own[[1]]),
        base = stats::setNames(base, pro$table$process))
      .scale_check_frames(proframe, pro, "proframe")
      if (!is.null(com)) .scale_check_frames(commframe, com, "commframe")
    }
    cache[[sc]]
  }
  lapply(ll, function(df) {
    if (!nrow(df) || !"value" %in% names(df)) return(df)
    .scale_frame_df(df, of(as.character(df$scenario[1])), proframe, commframe,
                    unit)
  })
}

# One result table to the frames asked for.
#' @noRd
.scale_frame_df <- function(df, use, proframe, commframe, unit) {
  var <- as.character(df$name[1])
  solved <- !is.null(.variables[[var]])
  if (solved) {
    df$unit <- .scale_row_units(df, var, use$units, use$base)
    if (!is.null(unit)) {
      for (u in setdiff(unique(df$unit), c(NA, unit))) {
        f <- tryCatch(as.numeric(convert(u, unit, 1)),
                      error = function(e) NA_real_)
        if (!is.finite(f)) next
        i <- df$unit %in% u
        df$value[i] <- df$value[i] * f
        df$unit[i] <- unit
      }
    }
  }

  # the members beside each object, in the place of its column
  rank <- list()
  add <- function(df, id, frames, look, other) {
    new <- setdiff(frames, look$leaf)
    keep <- !solved || look$leaf %in% frames
    if (identical(look$leaf, "process") && (length(new) || !keep)) {
      drop <- if (keep) intersect(new, "base") else
        c("class", "base", "vintage", "cluster")
      df <- df[setdiff(names(df), drop)]
    }
    at <- match(id, names(df))
    i <- match(as.character(df[[id]]), look$table[[look$leaf]])
    cols <- lapply(new, function(f) look$table[[f]][i])
    names(cols) <- ifelse(new %in% c(other, setdiff(names(df), id)),
                          paste0(look$leaf, ".", new), new)
    rank[names(cols)] <<- look$order[new]
    # the object itself follows its groups
    out <- c(as.list(df)[seq_len(at - 1L)], cols,
             as.list(df)[seq_along(df) > at | (keep & seq_along(df) == at)])
    as.data.frame(out, stringsAsFactors = FALSE, check.names = FALSE)
  }
  pc <- .process_col(names(df))
  by_pro <- length(proframe) > 0 && length(pc) > 0
  by_com <- length(commframe) > 0 && "comm" %in% names(df)
  if (!by_pro && !by_com) return(df)
  absorbed <- attr(df, "absorbed")
  asked <- df
  if (by_pro) df <- add(df, pc, proframe, use$pro, commframe)
  if (by_com) df <- add(df, "comm", commframe, use$com, proframe)
  if (!solved) return(df)

  # sum what is in one unit
  by <- setdiff(names(df), c("value", "unit"))
  key <- dplyr::group_indices(
    dplyr::group_by(df[by], dplyr::across(dplyr::everything())))
  .scale_check_units(df, key, by, var, unit, c(names(rank), "comm", pc))
  first <- !duplicated(key)
  out <- df[first, , drop = FALSE]
  # one unit unknown leaves that of the sum unknown
  gap <- unique(key[is.na(df$unit)])
  part <- intersect(gap, key[!is.na(df$unit)])
  if (length(part)) {
    what <- if ("comm" %in% names(asked)) asked$comm else asked[[pc]]
    warning("getData(): '", var, "' adds values whose unit the model does not ",
            "say: ", paste(unique(what[key %in% part & is.na(df$unit)]),
                           collapse = ", "), call. = FALSE)
  }
  out$value <- as.numeric(rowsum(df$value, key, reorder = FALSE))
  out$unit[key[first] %in% gap] <- NA_character_
  ord <- lapply(by, function(k) {
    if (is.null(rank[[k]])) out[[k]] else match(out[[k]], rank[[k]])
  })
  out <- out[do.call(order, unname(ord)), , drop = FALSE]
  rownames(out) <- NULL
  if (!is.null(absorbed)) attr(out, "absorbed") <- absorbed
  out
}

# Stop where values in different units would be added.
#' @noRd
.scale_check_units <- function(df, key, by, var, unit, ids) {
  known <- !is.na(df$unit)
  u <- unique(data.frame(key = key[known], unit = df$unit[known]))
  mix <- u$key[duplicated(u$key)]
  if (!length(mix)) return(invisible())
  where <- df[match(mix[1], key), intersect(by, ids), drop = FALSE]
  where <- where[, !vapply(where, is.na, NA), drop = FALSE]
  stop("getData(): '", var, "' would add ",
       paste(sort(unique(u$unit[u$key %in% mix[1]])), collapse = " and "),
       if (length(where)) paste0(" in ", paste(names(where), unlist(where),
                                               collapse = ", ", sep = " = ")),
       ". ", if (is.null(unit)) "Give `unit`, as `unit = \"PJ\"`, or keep" else
         paste0("Not all of it can be converted to ", unit, "; keep"),
       " the objects apart, as `commframe = \"comm\"`.", call. = FALSE)
}

# `vDemInp` by the demand behind it, in a column `dem`: the demand of each as
# the model reads it gives its part.
#' @noRd
.split_demand <- function(ll, scens) {
  for (i in seq_along(ll)) {
    df <- ll[[i]]
    if (!nrow(df) || !identical(as.character(df$name[1]), "vDemInp") ||
        "dem" %in% names(df)) next
    scen <- scens[[match(as.character(df$scenario[1]), names(scens))]]
    df <- .split_demand_df(df, scen)
    if ("dem" %in% names(df)) {
      at <- match("comm", names(df))
      df <- df[append(setdiff(names(df), "dem"), "dem", at - 1L)]
    }
    ll[[i]] <- df
  }
  ll
}

#' @noRd
.split_demand_df <- function(df, scen) {
  old <- as.list(.feas_env)
  on.exit({
    rm(list = ls(.feas_env, all.names = TRUE), envir = .feas_env)
    list2env(old, .feas_env)
  })
  .feas_env$scen <- scen
  .feas_env$read <- NULL
  map <- .feas_par(scen@modInp, "mDemComm")
  if (is.null(map)) return(df)
  map <- unique(data.frame(dem = as.character(map$dem),
                           comm = as.character(map$comm)))
  several <- unique(map$comm[duplicated(map$comm)])
  many <- as.character(df$comm) %in% several
  a <- df[!many, , drop = FALSE]
  a$dem <- map$dem[match(as.character(a$comm), map$comm)]
  if (!any(many)) return(a)

  b <- df[many, , drop = FALSE]
  d <- .demand_by_wyear(scen@modInp)
  d <- d[d$comm %in% several, , drop = FALSE]
  by <- intersect(c("comm", "region", "year", "timeslice", "wyear"), names(b))
  by <- by[vapply(by, function(k) !anyNA(d[[k]]), NA)]
  k <- do.call(paste, c(d[by], sep = "\r"))
  all <- rowsum(d$value, k)
  d$.part <- d$value / all[k, 1]
  d <- d[is.finite(d$.part), c("dem", by, ".part"), drop = FALSE]
  if (anyDuplicated(d[c("dem", by)])) {
    d <- stats::aggregate(d[".part"], d[c("dem", by)], sum)
  }
  key <- b
  for (j in by) key[[j]] <- as.character(key[[j]])
  m <- match(do.call(paste, c(d[by], sep = "\r")),
             do.call(paste, c(key[by], sep = "\r")))
  d <- d[!is.na(m), , drop = FALSE]
  m <- m[!is.na(m)]
  out <- b[m, , drop = FALSE]
  out$value <- out$value * d$.part
  out$dem <- d$dem
  # nothing demanded: no parts to give
  rest <- b[!seq_len(nrow(b)) %in% m, , drop = FALSE]
  rest$dem <- rep(NA_character_, nrow(rest))
  out <- rbind(a, out, rest)
  rownames(out) <- NULL
  out
}
