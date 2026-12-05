// Typeset equations for a cheat sheet: LaTeX in, through the mitex package.
// Imported only by sheets that show one.
#import "@preview/mitex:0.2.7": mitex, mi
#import "template.typ": accent-st, mono, muted

// Scale a block down to the width it has; never up.
#let fit(body) = layout(size => {
  let w = measure(body).width
  if w > size.width {
    let k = size.width / w * 100%
    scale(x: k, y: k, origin: top + left, reflow: true, body)
  } else { body }
})

// One equation: name and gloss, the indices it runs over, the body, and the
// definitions of its placeholders if any.
#let eqn(name, desc, over, body, where: ()) = context {
  let c = accent-st.get()
  block(width: 100%, above: 0.6em, below: 0.7em, breakable: false, {
    text(font: mono, weight: "bold", size: 0.98em, fill: c, name)
    h(3pt)
    text(size: 0.92em, style: "italic", desc)
    if over != "" { h(3pt); text(font: mono, size: 0.8em, fill: muted, over) }
    show math.equation: set align(left)
    show math.equation: set block(above: 0.45em, below: 0.3em)
    fit(mitex(body))
    if where.len() > 0 {
      set text(size: 0.86em, fill: muted)
      for w in where { block(above: 0.25em, below: 0.25em, fit(mi(w))) }
    }
  })
}
