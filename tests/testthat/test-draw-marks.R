# =========================================================================== #
# draw(): what each class writes and marks.
#
# The combustion mark and its two styles, the bracket styles, the box size,
# the demand's scale and weather link, the reserves of an export and an
# import, a supply's weather link, and the storage reservoir: always drawn,
# flagged when nothing sizes it, with the start level, the level targets and
# the stock lines.
# =========================================================================== #

dm_text <- function(expr) {
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off(), add = TRUE)
  grid::grid.newpage()
  force(expr)
  out <- character()
  walk <- function(x) {
    if (inherits(x, "text")) out <<- c(out, as.character(x$label))
    if (!is.null(x$children)) for (ch in x$children) walk(ch)
  }
  walk(grid::grid.grab())
  out
}
dm_has <- function(txt, s) any(grepl(s, txt, fixed = TRUE))

# Grob names of one figure.
dm_grobs <- function(expr) {
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off(), add = TRUE)
  grid::grid.newpage()
  force(expr)
  sub("[.][0-9]+$", "", grid::grid.ls(print = FALSE)$name)
}

dm_tech <- function(combustion = c(1, 0.5, 0)) {
  newTechnology("ECOA",
    input = data.frame(comm = c("COA", "BIO", "WAT"), unit = c("PJ", "PJ", "kt"),
                       group = c("f", "f", NA), combustion = combustion),
    output = data.frame(comm = c("ELC", "HEAT"), unit = "PJ", group = "o"),
    ceff = data.frame(comm = c("COA", "BIO", "WAT", "ELC", "HEAT"),
                      cinp2ginp = c(0.4, 0.35, NA, NA, NA),
                      cinp2use = c(NA, NA, 0.1, NA, NA),
                      cact2cout = c(NA, NA, NA, 1, 0.5)))
}

test_that("a burnt input is marked, and the factor is written when not 1", {
  none <- dm_grobs(draw(dm_tech(rep(NA_real_, 3))))
  two <- dm_grobs(draw(dm_tech()))
  # a mark is a circle and two splines; COA and BIO burn, WAT (0) does not
  expect_equal(sum(two == "GRID.xspline") - sum(none == "GRID.xspline"), 4L)
  expect_equal(sum(two == "GRID.circle") - sum(none == "GRID.circle"), 2L)
  txt <- dm_text(draw(dm_tech()))
  expect_true("0.5" %in% txt)
  expect_false("1" %in% txt)
})

test_that("icons = FALSE fills the circle instead of drawing a flame", {
  flat <- dm_grobs(draw(dm_tech(), icons = FALSE))
  none <- dm_grobs(draw(dm_tech(rep(NA_real_, 3))))
  expect_equal(sum(flat == "GRID.xspline"), sum(none == "GRID.xspline"))
  expect_equal(sum(flat == "GRID.circle") - sum(none == "GRID.circle"), 2L)
})

test_that("an input is marked as burnt only where combustion is declared", {
  bare <- dm_tech(rep(NA_real_, 3))
  coa <- newCommodity("COA", emis = data.frame(comm = "CO2", emis = 94))
  wat <- newCommodity("WAT")
  none <- dm_grobs(draw(bare))
  # combustion defaults to 0: an emitting commodity does not mark an input
  with <- dm_grobs(draw(bare, coa, wat))
  expect_equal(sum(with == "GRID.circle"), sum(none == "GRID.circle"))
  burnt <- dm_grobs(draw(dm_tech(c(1, NA, NA)), coa, wat))
  expect_equal(sum(burnt == "GRID.circle") - sum(none == "GRID.circle"), 1L)
  # a declared factor on a commodity without emission factors is not marked
  declared <- dm_grobs(draw(dm_tech(c(1, NA, 1)), wat))
  expect_equal(sum(declared == "GRID.circle") - sum(none == "GRID.circle"), 1L)
})

test_that("a series that scales an efficiency is labelled on both ends", {
  tec <- newTechnology("ECOF",
    input = data.frame(comm = c("COA", "BIO", "GAS"), group = c("f", "f", NA)),
    output = data.frame(comm = "ELC"), group = data.frame(group = "f"),
    geff = data.frame(group = "f", ginp2use = 0.4),
    ceff = data.frame(comm = c("COA", "BIO", "GAS"), cinp2ginp = c(1, 1, NA),
                      cinp2use = c(NA, NA, 1), grp.share.up = c(NA, 0.3, NA)),
    weather = data.frame(weather = c("WT", "WT"), comm = c("BIO", "GAS"),
                         wcinp2ginp = c(0.5, NA), wcinp2use = c(NA, 1)))
  txt <- dm_text(draw(tec))
  expect_true(dm_has(txt, "wcinp2use: 1 (GAS)"))
  expect_true(dm_has(txt, "wcinp2ginp: 0.50 (BIO)"))
  expect_true("cinp2ginp: 1\n\u00d7 WT\n[0,0.30]" %in% txt)
  expect_true("cinp2use: 1 \u00d7 WT" %in% txt)
})

test_that("a grouped output shows its share, with or without cact2cout", {
  chp <- function(...) newTechnology("ECHP", input = data.frame(comm = "COA"),
    output = data.frame(comm = c("ELC", "HEA"), group = "o"),
    group = data.frame(group = "o"),
    ceff = data.frame(comm = c("ELC", "HEA"), use2cact = c(0.35, 2.1),
                      grp.share.up = c(NA, 0.7), ...))
  txt <- dm_text(draw(chp()))
  expect_true(all(c("[0,1]", "[0,0.70]") %in% txt))
  txt <- dm_text(draw(chp(cact2cout = 1)))
  expect_true("cact2cout: 1\n[0,0.70]" %in% txt)
  expect_false("[0,0.70]" %in% txt)
})

test_that("label_size sets the labels inside the box and what follows them", {
  sizes <- function(...) {
    grDevices::pdf(NULL)
    on.exit(grDevices::dev.off(), add = TRUE)
    grid::grid.newpage()
    draw(dm_tech(), ...)
    out <- list()
    walk <- function(x) {
      if (inherits(x, "text")) out[[as.character(x$label)[1]]] <<- x$gp$fontsize
      if (!is.null(x$children)) for (ch in x$children) walk(ch)
    }
    walk(grid::grid.grab())
    out
  }
  six <- sizes()
  nine <- sizes(label_size = 9)
  expect_equal(c(six[["inp"]], nine[["inp"]]), c(8, 12))
  lab <- grep("cinp2", names(six), value = TRUE)[1]
  expect_equal(c(six[[lab]], nine[[lab]]), c(6, 9))
})

test_that("a technology writes a value without brackets, whatever the flow", {
  coa <- newCommodity("COA", emis = data.frame(comm = "CO2", emis = 94))
  tec <- newTechnology("ECOA",
    input = data.frame(comm = "COA", combustion = 1),
    output = data.frame(comm = "ELC"),
    ceff = data.frame(comm = "COA", cinp2use = 0.4),
    aux = data.frame(acomm = "WAT"),
    aeff = data.frame(acomm = "WAT", act2ainp = 1.5))
  txt <- dm_text(draw(tec, coa))
  expect_true(all(c("cinp2use: 0.40", "act2ainp: 1.50") %in% txt))
  expect_true(dm_has(txt, "emis: 94.00"))
  expect_false(any(grepl("[][]", txt)))
})

test_that("an auxiliary flow declared at 0 is drawn, a filler 0 is not", {
  tec <- newTechnology("ECOA",
    input = data.frame(comm = "COA"), output = data.frame(comm = "ELC"),
    aux = data.frame(acomm = c("WAT", "SOX", "NOX")),
    aeff = data.frame(acomm = c("WAT", "SOX"), act2ainp = c(0, 0),
                      act2aout = c(NA, 0.5)))
  txt <- dm_text(draw(tec))
  expect_true("act2ainp: 0" %in% txt)
  expect_equal(sum(txt == "act2ainp: 0"), 1L)   # not for SOX
  expect_true("act2aout: 0.50" %in% txt)
  expect_false("NOX" %in% txt)                       # no rate declared
})

test_that("every bracket style draws, and flow lines drop the column headers", {
  for (b in c("rounded", "bars", "flow")) {
    expect_silent(dm_text(draw(dm_tech(), bracket_style = b)))
  }
  rounded <- dm_text(draw(dm_tech()))
  flow <- dm_text(draw(dm_tech(), bracket_style = "flow"))
  expect_true(all(c("inp", "ginp", "use", "act", "out") %in% rounded))
  expect_false(any(c("inp", "ginp", "out") %in% flow))
  expect_true(all(c("use", "act") %in% flow))
  expect_true(any(grepl("bezier", dm_grobs(draw(dm_tech(), bracket_style = "flow")))))
  expect_false(any(grepl("bezier", dm_grobs(draw(dm_tech())))))
  expect_error(draw(dm_tech(), brackets = "bars"), "bracket_style = \"bars\"")
})

test_that("brackets mark a side with several commodities, unless told otherwise", {
  tec <- function(inp, out) newTechnology("T",
    input = if (length(inp)) data.frame(comm = inp) else data.frame(),
    output = data.frame(comm = out))
  marks <- function(...) sum(dm_grobs(draw(...)) == "GRID.lines")
  one <- tec("A", "X")
  none <- marks(one, brackets = "none")
  expect_equal(marks(one), none)
  expect_equal(marks(one, brackets = "all") - none, 2L)       # use and act
  expect_equal(marks(one, brackets = TRUE), marks(one, brackets = "all"))
  two <- tec(c("A", "B"), "X")
  expect_equal(marks(two) - marks(two, brackets = FALSE), 1L) # use
  both <- tec(c("A", "B"), c("X", "Y"))
  expect_equal(marks(both) - marks(both, brackets = FALSE), 2L)
  # one commodity on each side: no flow lines, so the headers stay
  expect_true("use" %in% dm_text(draw(one, bracket_style = "flow")))
  expect_error(draw(one, brackets = "some"), "`brackets` must be")
})

test_that("the headers follow the flows of the technology", {
  heads <- function(...) intersect(c("inp", "use", "act", "out"), dm_text(draw(...)))
  plant <- newTechnology("T", input = data.frame(comm = "A"),
                         output = data.frame(comm = "X"))
  wind <- newTechnology("W", output = data.frame(comm = "X"),
                        weather = data.frame(weather = "WW", waf.fx = 1))
  expect_equal(heads(plant), c("inp", "use", "act", "out"))
  expect_equal(heads(wind), c("act", "out"))
  expect_equal(heads(wind, headers = "all"), c("inp", "use", "act", "out"))
  expect_length(heads(plant, headers = FALSE), 0L)
  expect_error(draw(plant, headers = 1), "`headers` must be")
})

test_that("the box keeps its ratio, tall or wide by the shape of the figure", {
  skip_if_not_installed("png")
  # the size of the box in pixels, read off the rendered fill
  box <- function(w, h, ..., recorded = NULL) {
    file <- tempfile(fileext = ".png")
    on.exit(unlink(file), add = TRUE)
    if (!is.null(recorded)) {
      # drawn on a device of another size, then replayed on this one
      grDevices::pdf(NULL, recorded[1], recorded[2])
      grDevices::dev.control("enable")
      draw(dm_tech(rep(NA_real_, 3)), ...)
      plot <- grDevices::recordPlot()
      grDevices::dev.off()
    }
    grDevices::png(file, width = w, height = h, res = 72)
    if (is.null(recorded)) {
      draw(dm_tech(rep(NA_real_, 3)), ...)
    } else {
      grDevices::replayPlot(plot)
    }
    grDevices::dev.off()
    img <- png::readPNG(file)
    fill <- abs(img[, , 1] - 220 / 255) < 0.02 & abs(img[, , 2] - 230 / 255) < 0.02 &
      abs(img[, , 3] - 242 / 255) < 0.02
    c(diff(range(which(colSums(fill) > 0))), diff(range(which(rowSums(fill) > 0))))
  }
  ratio <- function(b) b[1] / b[2]
  expect_equal(ratio(box(600, 600)), 0.8, tolerance = 0.02)
  expect_equal(ratio(box(400, 900)), 0.8, tolerance = 0.02)
  expect_equal(ratio(box(800, 600)), 1.5, tolerance = 0.02)
  expect_equal(ratio(box(900, 400)), 1.5, tolerance = 0.02)
  # a given ratio does not depend on the figure, nor on the size of the box
  for (size in list(c(900, 400), c(500, 700))) {
    expect_equal(ratio(box(size[1], size[2], ratio = 1.2)), 1.2, tolerance = 0.02)
    expect_equal(ratio(box(size[1], size[2], ratio = 0.8, box_width = 0.6,
                           box_height = 0.8)), 0.8, tolerance = 0.02)
  }
  expect_equal(ratio(box(600, 600, area = "fill", box_width = 0.5,
                         box_height = 0.4)), 0.5 / 0.4, tolerance = 0.03)
  expect_error(box(600, 600, area = "wide"), "`area` must be")
  expect_error(box(600, 600, ratio = -1), "`ratio` must be")
  expect_error(box(600, 600, ratio = 1, area = "fill"), "give one of them")
  # a figure replayed at another size is laid out for that size
  for (arg in list(list(), list(area = "fill"), list(ratio = 1.2))) {
    now <- function(...) do.call(box, c(list(...), arg))
    expect_equal(now(900, 400, recorded = c(5, 5)), now(900, 400), tolerance = 0.01)
    expect_equal(now(400, 600, recorded = c(9, 4)), now(400, 600), tolerance = 0.01)
  }
})

test_that("the labels of a small figure stay inside the box and apart", {
  tec <- newTechnology("T", input = data.frame(comm = "A"),
    output = data.frame(comm = "X"), cap2act = 8760,
    ceff = data.frame(comm = c("A", "X"), cinp2use = c(0.4, NA),
                      cact2cout = c(NA, 0.55)),
    units = list(capacity = "GW", activity = "GWh", currency = "MUSD"))
  # left and right end of a text, in inches
  spans <- function(w, h) {
    grDevices::pdf(NULL, width = w, height = h)
    on.exit(grDevices::dev.off(), add = TRUE)
    draw(tec)
    grid::grid.force()
    found <- grid::grid.ls(viewports = TRUE, fullNames = TRUE, print = FALSE)
    size <- .draw_area_size(.draw_area())
    texts <- Filter(function(g) inherits(g, "text"),
                    lapply(unique(found$name[found$type == "grobListing"]),
                           function(n) grid::grid.get(sub("^.*\\[(.*)\\]$", "\\1", n))))
    grid::pushViewport(.draw_area_viewport(.draw_area()))
    out <- lapply(texts, function(g) {
      x <- grid::convertX(g$x, "inches", valueOnly = TRUE)[1]
      width <- grid::convertWidth(grid::grobWidth(g), "inches", valueOnly = TRUE)
      left <- x - width * grid::resolveHJust(g$just, g$hjust)
      c(left, left + width)
    })
    names(out) <- vapply(texts, function(g) paste(g$label, collapse = "\n"),
                         character(1))
    list(text = out, box = size[1] * (0.5 + c(-1, 1) * 0.46 / 2))
  }
  for (size in list(c(3, 3), c(2.4, 2.4), c(4.5, 3))) {
    s <- spans(size[1], size[2])
    inside <- s$text[grepl("inp|use|act|out|MUSD", names(s$text))]
    expect_gte(length(inside), 7L)
    for (k in names(inside)) {
      expect_gt(inside[[k]][1], s$box[1] + 0.03)
      expect_lt(inside[[k]][2], s$box[2] - 0.03)
    }
    expect_gt(s$text$act[1] - s$text$use[2], 0.03)
    expect_gt(s$text$use[1] - s$text$inp[2], 0.03)
    expect_gt(s$text$out[1] - s$text$act[2], 0.03)
  }
})

test_that("a commodity and a storage resized after drawing keep their layout", {
  skip_if_not_installed("png")
  picture <- function(object, recorded = NULL) {
    file <- tempfile(fileext = ".png")
    on.exit(unlink(file), add = TRUE)
    if (!is.null(recorded)) {
      grDevices::pdf(NULL, recorded[1], recorded[2])
      grDevices::dev.control("enable")
      draw(object)
      plot <- grDevices::recordPlot()
      grDevices::dev.off()
    }
    grDevices::png(file, width = 700, height = 432, res = 96)
    if (is.null(recorded)) draw(object) else grDevices::replayPlot(plot)
    grDevices::dev.off()
    png::readPNG(file)[, , 1:3]
  }
  coal <- newCommodity("COA", emis = data.frame(comm = "CO2", emis = 94.6))
  bat <- newStorage("BAT", commodity = "ELC", duration = 4,
    seff = data.frame(stg.eff = 0.9), invcost = data.frame(stg.invcost = 120),
    fixom = data.frame(stg.fixom = 5))
  differs <- abs(picture(coal) - picture(coal, recorded = c(12, 9))) > 0.2
  expect_lt(mean(differs), 0.002)
  # the lines of a storage part are as far apart in a figure half the size
  grDevices::pdf(NULL, 7, 4.5)
  on.exit(grDevices::dev.off(), add = TRUE)
  draw(bat)
  found <- grid::grid.ls(print = FALSE)$name
  lines <- Filter(function(g) inherits(g, "text") && "stg.eff: 0.9" %in% g$label,
                  lapply(unique(found), grid::grid.get))[[1]]
  step <- function() -diff(grid::convertY(lines$y, "pt", valueOnly = TRUE))
  full <- step()
  grid::pushViewport(grid::viewport(width = 0.5, height = 0.5))
  expect_length(full, 2L)
  expect_equal(step(), full)
})

test_that("a supply with a weather factor is three quarters of a technology", {
  sup <- newSupply("S", commodity = "A", supply = data.frame(ava.up = 1))
  wet <- update(sup, weather = data.frame(weather = "W", wava.up = 1))
  imp <- newImport("I", commodity = "A", imp = data.frame(imp.up = 1),
                   weather = data.frame(weather = "W", wimp.up = 1))
  dem <- newDemand("D", commodity = "A", demand = data.frame(demand = 1),
                   weather = data.frame(weather = "W", wdem = 1))
  expect_equal(.draw_width(sup), 0.25)
  expect_equal(.draw_width(wet), 0.75 * 0.46)
  expect_equal(.draw_width(imp), 0.75 * 0.46)
  expect_equal(.draw_width(dem), 0.25)
  # the box keeps the height of a technology
  high <- .draw_area(width = 0.46, box_width = 0.46)
  for (o in list(sup, wet)) {
    w <- .draw_width(o)
    expect_equal(.draw_area(width = w, box_width = w), high)
  }
})

test_that("a demand shows its scale and its weather link", {
  dem <- newDemand("DEM", commodity = "ELC",
    demand = data.frame(demand = 55), unit = "GWh",
    scale = data.frame(year = c(2025, 2050), scale = c(1, 1.5)),
    weather = data.frame(weather = "WLOAD", wdem = 1))
  txt <- dm_text(draw(dem))
  expect_true(dm_has(txt, "scale: [1,1.50]"))
  expect_true("WLOAD" %in% txt)
  expect_true(dm_has(txt, "wdem: 1"))
})

test_that("export and import show their reserve, a supply its weather link", {
  ex <- newExport("EXP", commodity = "H2",
    exp = data.frame(exp.up = 10), reserve = data.frame(res.up = 100))
  txt <- dm_text(draw(ex))
  expect_true("H2" %in% txt)
  expect_true(dm_has(txt, "res.up: 100"))
  im <- newImport("IMP", commodity = "OIL",
    imp = data.frame(imp.up = 10), reserve = data.frame(res.up = 100))
  expect_true(dm_has(dm_text(draw(im)), "res.up: 100"))
  sup <- newSupply("SUP", commodity = "GAS", supply = data.frame(ava.up = 100),
    weather = data.frame(weather = "RIVER", wava.up = 1))
  txt <- dm_text(draw(sup))
  expect_true("RIVER" %in% txt)
  expect_true(dm_has(txt, "wava.up: 1"))
  # the weather arrow does not close the box: a supply stays open on the left
  expect_equal(sum(dm_grobs(draw(sup)) == "GRID.segments"), 1L)
})

test_that("the reservoir is always drawn and flagged when nothing sizes it", {
  bare <- newStorage("BAT", commodity = "ELC",
                     seff = data.frame(inp.eff = 0.9, out.eff = 0.95))
  txt <- dm_text(draw(bare))
  expect_true("reservoir" %in% txt)
  expect_true(dm_has(txt, "not determined"))
  free <- newStorage("BAT", commodity = "ELC",
                     invcost = data.frame(stg.invcost = 0))
  expect_false(dm_has(dm_text(draw(free)), "not determined"))
  linked <- newStorage("BAT", commodity = "ELC",
                       invcost = data.frame(out.invcost = 300),
                       duration = data.frame(duration = 4))
  expect_false(dm_has(dm_text(draw(linked)), "not determined"))
})

test_that("the reservoir shows the start level, the targets and the stock", {
  stg <- newStorage("HYDRO", commodity = "WAT",
    capacity = data.frame(stg.stock = 200, out.stock = 3, out.ret.up = 1),
    startLevel = data.frame(startLevel = 120),
    target = data.frame(tier = c("1", "2"), stg.af.target = c(0.5, 0.2),
                        stg.af.cost = c(10, 100)))
  txt <- dm_text(draw(stg))
  expect_true("startLevel: 120" %in% txt)
  expect_true("target 1: 0.5 @ 10" %in% txt)
  expect_true("target 2: 0.2 @ 100" %in% txt)
  expect_true("stock: 200\nretirement: off" %in% txt)
  expect_true("stock: 3\nret.up: 1\nretirement: off" %in% txt)
})

test_that("a storage labels every weather factor, its first fill and cap2act", {
  stg <- newStorage("BAT", commodity = "ELC", duration = 4,
    input = data.frame(comm = "ELC", cap2act = 24),
    aux = data.frame(acomm = "LI"),
    aeff = data.frame(acomm = "LI", stg.ncap2ainp = 0.5, ncap2stg = 0.25),
    weather = data.frame(weather = c("W1", "W2"), out.waf.up = c(1, NA),
                         inp.weff = c(NA, 1)))
  txt <- dm_text(draw(stg))
  for (s in c("out.waf.up: 1", "inp.weff: 1", "ncap2stg: 0.25", "cap2act: 24"))
    expect_true(dm_has(txt, s), info = s)
  # the first fill is no auxiliary flow
  expect_equal(sum(txt == "LI"), 1L)
})

test_that("the parts of a storage keep their place whatever its flows are", {
  labels <- function(object, ...) {
    grDevices::pdf(NULL, width = 7, height = 6)
    on.exit(grDevices::dev.off(), add = TRUE)
    grid::grid.newpage()
    draw(object, area = "fill", ...)
    g <- grid::grid.grab()
    walk <- function(x) if (inherits(x, "text")) list(x) else
      unlist(lapply(x$children, walk), recursive = FALSE)
    walk(g)
  }
  at <- function(txt, pattern) {
    k <- Filter(function(x) any(grepl(pattern, x$label)), txt)[[1]]
    list(x = as.numeric(k$x)[1], col = k$gp$col[grep(pattern, k$label)[1]],
         label = grep(pattern, k$label, value = TRUE)[1])
  }
  bare <- newStorage("BAT", commodity = "ELC", duration = 4,
                     seff = data.frame(inp.eff = 0.9),
                     af = data.frame(out.af.lo = 0, out.af.up = 1))
  full <- update(bare,
    aux = data.frame(acomm = c("LIT", "LIS")),
    aeff = data.frame(acomm = c("LIT", "LIS"), stg.ncap2ainp = c(0.5, NA),
                      pho2aout = c(NA, 0.4)),
    weather = data.frame(weather = "W1", out.waf.lo = 1, out.waf.up = 1))
  parts <- c("charger", "reservoir", "discharger")
  for (w in c(0.4, 0.85)) {
    b <- labels(bare, box_width = w)
    f <- labels(full, box_width = w)
    x <- vapply(parts, function(p) at(f, paste0("^", p))$x, numeric(1))
    expect_equal(vapply(parts, function(p) at(b, paste0("^", p))$x, numeric(1)), x)
    expect_equal(unname(x[2]), 0.5)
    inp <- at(f, "stg.ncap2ainp")
    if (w == 0.85) {
      # beside the arrow
      expect_equal(inp$label, "stg.ncap2ainp: 0.50")
      expect_lt(inp$x, x[["charger"]])
    } else {
      # in the box of its part, in the color of the arrow
      expect_gt(inp$x, x[["charger"]])
      expect_equal(inp$col, "royalblue4")
      expect_gt(at(f, "pho2aout")$x, x[["charger"]])
      expect_lt(at(f, "pho2aout")$x, x[["discharger"]])
      expect_gt(at(f, "out.waf.up")$x, x[["reservoir"]])
      expect_equal(at(f, "out.waf.up")$col, "forestgreen")
    }
  }
  # too many lines for the boxes: the values stay beside the arrows
  crowd <- update(full,
    aux = data.frame(acomm = paste0("A", 1:25)),
    aeff = data.frame(acomm = paste0("A", 1:25), stg.cap2ainp = 1))
  f <- labels(crowd, box_width = 0.55)
  expect_lt(at(f, "stg.cap2ainp")$x, at(f, "^charger")$x)
  f <- labels(full, box_width = 0.55)
  expect_gt(at(f, "stg.ncap2ainp")$x, at(f, "^charger")$x)
})

test_that("a technology writes its stock and retirement at the bottom", {
  tec <- newTechnology("ECOA",
    input = data.frame(comm = "COA"), output = data.frame(comm = "ELC"),
    capacity = data.frame(year = c(2025, 2040), stock = c(12, 4),
                          ret.up = c(NA, 2)),
    optimizeRetirement = TRUE)
  txt <- dm_text(draw(tec))
  expect_true(dm_has(txt, "stock: 4-12\nret.up: 2\nretirement: on"))
  plain <- newTechnology("ECOA", input = data.frame(comm = "COA"),
                         output = data.frame(comm = "ELC"))
  expect_false(dm_has(dm_text(draw(plain)), "retirement"))
})
