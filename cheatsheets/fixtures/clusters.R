# plot_clusters(): members of a supply, a commodity and a user, one box or circle
# per member. For the sheets on clusters.
# who trades with whom: clusters of a process (one balance) or of a
# commodity (a balance each)
plot_clusters <- function(left, comm, right, cost, colours = c("royalblue4", "#B9770E")) {
  ys <- function(n) if (n == 1L) 2 else 3:1
  box <- function(x, lab, sub = "") data.frame(x = x, y = ys(length(lab)), lab = lab, sub = sub)
  l <- box(0, left, cost); m <- box(3.1, comm); r <- box(6.2, right)
  link <- function(a, b, xa, xb) {
    i <- if (nrow(a) == nrow(b)) cbind(seq_len(nrow(a)), seq_len(nrow(b))) else
      as.matrix(expand.grid(seq_len(nrow(a)), seq_len(nrow(b))))
    data.frame(x = xa, y = a$y[i[, 1]], xend = xb, yend = b$y[i[, 2]])
  }
  one <- nrow(m) == 1L
  rad <- if (one) 0.62 else 0.42
  seg <- rbind(link(l, m, 1.05, 3.1 - rad * 1.75), link(m, r, 3.1 + rad * 1.75, 5.15))
  # several arrows into one circle end around its left side
  if (one) {
    th <- (seg$y - 2) * 0.6
    into <- seg$x < 3
    seg$xend[into] <- 3.1 - 1.75 * rad * cos(th[into])
    seg$yend[into] <- 2 + 1.05 * rad * sin(th[into])
  }
  a <- seq(0, 2 * pi, length.out = 90)
  circ <- do.call(rbind, lapply(seq_len(nrow(m)), function(i) data.frame(
    x = 3.1 + 1.67 * rad * cos(a), y = m$y[i] + rad * sin(a), g = i)))
  boxes <- rbind(l, r)
  ggplot2::ggplot() +
    ggplot2::geom_segment(data = seg, ggplot2::aes(x, y, xend = xend, yend = yend), colour = "#CC0000",
      linewidth = 0.6, arrow = grid::arrow(length = grid::unit(2, "mm"), type = "closed", angle = 18)) +
    ggplot2::geom_rect(data = boxes, ggplot2::aes(xmin = x - 1.03, xmax = x + 1.03, ymin = y - 0.33, ymax = y + 0.33),
      fill = "#DCE6F2", colour = colours[1], linewidth = 0.7) +
    ggplot2::geom_polygon(data = circ, ggplot2::aes(x, y, group = g), fill = "#FEF5E7",
      colour = colours[2], linewidth = 0.8) +
    ggplot2::geom_text(data = boxes, ggplot2::aes(x, y + ifelse(sub == "", 0, 0.1), label = lab), size = 2.9) +
    ggplot2::geom_text(data = boxes, ggplot2::aes(x, y - 0.16, label = sub), size = 2.1, colour = "grey35") +
    ggplot2::geom_text(data = m, ggplot2::aes(x, y, label = lab), size = if (one) 3.8 else 2.6) +
    ggplot2::coord_cartesian(xlim = c(-1.1, 7.3), ylim = c(0.55, 3.45), expand = FALSE) +
    ggplot2::theme_void()
}
