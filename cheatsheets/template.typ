// Cheat-sheet layout. The builder (build.R) writes a .typ that imports this
// file and calls the functions below; nothing here knows about a package.
// Body sizes are relative (em) to `base`, so one number scales a sheet.

#let ink = rgb("#555555")       // narrative text
#let codeink = rgb("#2C3E50")   // code
#let muted = rgb("#5D6D7E")
#let faint = rgb("#EEF1F4")
#let codebg = rgb("#F3F5F8")
#let sans = ("Segoe UI", "Arial", "DejaVu Sans")
#let mono = ("Cascadia Mono", "Consolas", "DejaVu Sans Mono")
#let accent-st = state("accent", ink)

#let sheet(title: "", subtitle: [], pkg: "", version: "", dev: false, url: "", date: "",
           accent: ink, logo: none, ncol: 4, base: 6.8pt, seealso: (), body) = {
  let ver = pkg + " " + version + if dev { " (dev)" } else { "" }
  let see-line = if seealso.len() > 0 [See also: #seealso.map(s => link(s.at(1), s.at(0))).join([ #sym.dot.c ])]
  set document(title: pkg + " - " + title, keywords: (pkg, version),
               description: "Cheat sheet for " + ver + ", built " + date)
  // The version as a label: outlined for a development version, filled for a release.
  let ver-tag = box(inset: (x: 4pt, y: 2.2pt), radius: 2pt, baseline: 2pt,
    fill: if dev { white } else { accent }, stroke: 0.8pt + accent,
    text(size: 8pt, weight: "bold", fill: if dev { accent } else { white },
      "v" + version + if dev { " dev" } else { "" }))
  set text(font: sans, size: base, fill: ink, lang: "en")
  set par(leading: 0.36em, spacing: 0.5em)
  show raw: set text(font: mono, size: 0.91 * base)
  show link: set text(fill: accent)
  set columns(gutter: 3.2mm)
  set list(tight: true, indent: 1pt, body-indent: 3pt, marker: text(fill: accent)[•])
  set page(
    paper: "a4", flipped: true, columns: ncol,
    margin: (left: 7mm, right: 7mm, top: 17.5mm, bottom: 7mm),
    header-ascent: 18%,
    header: block(width: 100%, inset: (bottom: 2.5pt), stroke: (bottom: 1.4pt + accent),
      grid(columns: (auto, 1fr, auto), column-gutter: 6pt,
        align: (left + horizon, left + horizon, right + horizon),
        if logo != none { image(logo, height: 10.5mm) },
        stack(spacing: 5.5pt,
          [#text(size: 15pt, weight: "bold")[#pkg]#h(4pt)#text(size: 15pt, fill: accent)[#"- "#title]],
          text(size: 7.4pt, fill: muted, subtitle)),
        align(right, stack(spacing: 3.5pt, ver-tag,
          text(size: 6.4pt, fill: muted)[
            #link(url)[#url.replace(regex("^https?://"), "")] #sym.dot.c #date]))
        )),
    footer-descent: 30%,
    footer: context text(size: 5.8pt, fill: muted)[
      #show link: set text(fill: muted)
      #show link: underline.with(stroke: 0.3pt + muted, offset: 1.2pt)
      #ver #sym.dot.c #date #h(1fr) #see-line #h(10pt)
      #counter(page).display("1 / 1", both: true)],
  )
  accent-st.update(accent)
  body
}

// A full-width row of panels at the top of the current page.
#let band(widths, ..cells) = place(top, float: true, scope: "parent", clearance: 3mm,
  grid(columns: widths, column-gutter: 3.2mm, ..cells.pos()))

// Each panel records where it ends (`<pend>`), so the builder can tell a
// panel that ran past the bottom margin -- Typst lays an unbreakable block
// that fits nowhere out of the page instead of failing.
#let panel(title: [], id: "", colour: none, breakable: false, body) = context {
  let c = if colour == none { accent-st.get() } else { colour }
  let edge = 0.6pt + c.lighten(55%)
  block(width: 100%, breakable: breakable, above: 0pt, below: 3mm, {
    block(width: 100%, fill: c, inset: (x: 4pt, y: 2.4pt), radius: (top: 2pt),
      below: 0pt, sticky: true, {
        show link: set text(fill: white)   // a function link on the bar
        text(fill: white, weight: "bold", size: 1.12em, title)
      })
    block(width: 100%, inset: (x: 3.5pt, y: 3pt), above: 0pt,
      stroke: (left: edge, right: edge, bottom: edge), radius: (bottom: 2pt), {
        body
        context [#metadata((id: id, page: here().page(), y: here().position().y.pt())) <pend>]
      })
  })
}

// Comments (paragraphs, leads, notes): smaller than the code (0.91 of base).
#let comment(body) = {
  set text(size: 0.86em)
  context {
    let s = text.size
    show raw: set text(size: 0.95 * s)
    body
  }
}
#let para(body) = block(above: 0.45em, below: 0.45em, comment(body))
// A heading inside a panel, in the accent colour, with an optional remark.
#let subhead(head, body) = context block(above: 0.8em, below: 0.45em,
  comment([#text(fill: accent-st.get(), weight: "bold", head) #body]))

#let bullets(..items) = comment(list(..items.pos()))

// `py`: the Python twin -- `true` for the same name and arguments (a badge),
// or a string `alias.name(args)` when they differ (a line of its own).
#let pybadge = box(inset: (x: 1.6pt, y: 0.6pt), outset: (y: 0.4pt), radius: 1.5pt,
  fill: rgb("#306998"), text(font: mono, size: 0.72em, weight: "bold", fill: white, "py"))
#let fnsig(name, args, url, desc, py: none, pyurl: none) = context {
  let c = accent-st.get()
  block(above: 0.5em, below: 0.5em, breakable: false, {
    link(url, text(font: mono, size: 0.96em, weight: "bold", fill: c, name))
    text(font: mono, size: 0.88em, fill: muted, "(" + args + ")")
    if py == true { h(3pt); if pyurl != none { link(pyurl, pybadge) } else { pybadge } }
    if type(py) == str {
      block(above: 0.18em, below: 0pt, inset: (left: 5pt), {
        pybadge; h(2pt); text(font: mono, size: 0.88em, fill: muted, py) })
    }
    if desc != none { block(above: 0.22em, below: 0pt, inset: (left: 5pt), text(size: 0.94em, desc)) }
  })
}

#let codeblk(src, lang: "r", note: none) = {
  block(width: 100%, fill: codebg, inset: (x: 3pt, y: 2.5pt), radius: 1.5pt,
    above: 0.45em, below: if note == none { 0.5em } else { 0.2em }, breakable: false,
    text(fill: codeink, raw(src, lang: lang, block: true)))   // code chunks
  if note != none {
    block(above: 0.2em, below: 0.4em, comment(note))
  }
}

// What a snippet prints: under its code, unshaded, with a rule on the left.
#let outblk(src) = {
  block(width: 100%, inset: (left: 3pt, y: 1pt), above: 0.1em, below: 0.5em, breakable: false,
    stroke: (left: 0.8pt + muted),
    text(size: 0.92em, fill: muted, raw(src, block: true)))
}

// `call`: the drawing call, printed under the image when it takes arguments.
#let fig(path, width: 100%, height: auto, call: none, caption: none) = {
  block(above: 0.3em, below: 0.3em, align(center,
    if height == auto { image(path, width: width) }
    else { image(path, width: width, height: height, fit: "contain") }))
  if call != none {
    block(width: 100%, fill: codebg, inset: (x: 3pt, y: 1.6pt), radius: 1.5pt,
      above: 0.2em, below: 0.3em, text(fill: codeink, raw(call, lang: "r")))
  }
  if caption != none { block(above: 0.2em, below: 0.4em, text(size: 0.9em, fill: muted, caption)) }
}

#let stripe = (x, y) => if calc.even(y) { faint }

#let kvtable(columns: (auto, 1fr), ..cells) = block(above: 0.4em, below: 0.5em,
  table(columns: columns, stroke: none, inset: (x: 1.8pt, y: 1.3pt), fill: stripe, ..cells.pos()))

#let keybadge(keys) = box(inset: (x: 1.4pt, y: 0.8pt), radius: 1pt, fill: rgb("#E1E6EC"),
  text(font: mono, size: 0.8em, fill: muted, keys))

// One slot: name, type, index keys, default (for scalar slots), gloss, and a
// row per column (label, gloss, default, unit).
#let slot(name, type, short, keys: "", def: "", unit: "", rows: ()) = context {
  let c = accent-st.get()
  block(width: 100%, above: 0.55em, below: 0.55em, breakable: false, {
    text(font: mono, weight: "bold", size: 0.98em, fill: c, name)
    h(2pt)
    text(size: 0.8em, fill: muted, type)
    if keys != "" { h(3pt); keybadge(keys) }
    if def != "" { h(3pt); text(size: 0.85em, fill: muted, "= " + def + " " + unit) }
    h(4pt)
    text(size: 0.94em, short)
    if rows.len() > 0 {
      block(above: 1.6pt, below: 0pt, table(
        columns: (auto, 1fr, auto, auto), stroke: none, inset: (x: 1.6pt, y: 1.1pt), fill: stripe,
        ..rows.map(r => if r.len() == 1 {
          (table.cell(colspan: 4, fill: none, inset: (x: 1.6pt, top: 3pt, bottom: 1pt),
            text(size: 0.9em, fill: c, r.at(0))),)
        } else { (
          text(font: mono, size: 0.88em, r.at(0)),
          text(size: 0.91em, r.at(1)),
          text(size: 0.84em, fill: muted, r.at(2)),
          text(size: 0.81em, fill: muted, r.at(3)),
        ) }).flatten()))
    }
  })
}

#let vartable(rows) = block(above: 0.4em, below: 0.5em, table(
  columns: (auto, 1fr, auto), stroke: none, inset: (x: 1.6pt, y: 1.1pt), fill: stripe,
  ..rows.map(r => (
    text(font: mono, size: 0.88em, r.at(0)),
    text(size: 0.9em, r.at(1)),
    text(font: mono, size: 0.81em, fill: muted, r.at(2)),
  )).flatten()))
