# R/ml_modules.R
# Data, plots, and grading for the machine learning modules (Modules 8-15).
#
# Each graded draw-and-compute exercise is one `spec` list (ML_SPECS$<name>)
# consumed by sketch_exercise_ui()/sketch_exercise_server() in
# R/tutor_utils.R -- see that function's notes for every field. Each spec's
# check() is a plain function of the exercise state, so it can be tested
# without running the app (R/test_ml_modules.R does exactly that).
#
# The ml_viz_*() functions are the look-only visuals, drawn at knit time.
# ml_mountain_server() wires the one interactive visual (the climbing car).
#
# All data here is small and made up for teaching; none of it is real
# measurement data.

library(ggplot2)

# Course colors (the Mountain palette). Teal carries the data, Night is the
# second series, Sun marks what the student placed (their line, clicks,
# sketch) or the one thing to look at. Alarm red only marks a real problem
# (a leak between training and test pixels). Text on plots says these
# names ("teal", "dark", "orange"), so reword it if a role changes.
ML_DATA <- "#237485"      # Deep teal: main series
ML_DATA2 <- "#1C2B2E"     # Night: second series, text
ML_MARK <- "#F2A33A"      # Sun: the student's marks, "look here"
ML_SUN_DARK <- "#B8650C"  # a third category when one is needed
ML_RIDGE <- "#5EA3AC"
ML_MIST <- "#A8D1CF"
ML_PALE <- "#CFE3DF"
ML_HAZE <- "#E4E2D2"
ML_HAZE_DARK <- "#B9B5A0"
ML_SOFT <- "#3E5357"      # secondary text, guide lines, arrows
ML_PAPER <- "#FBF8EA"     # page background
ML_ALARM <- "#B83A2E"
ML_KUDZU <- ML_DATA
ML_NOT <- ML_DATA2
ML_CATS <- c(ML_DATA, ML_SUN_DARK, ML_DATA2, ML_RIDGE, ML_MARK)  # categories with no other meaning
ML_TIMES <- "×"

ml_theme <- function(base_size = 13) {
  theme_minimal(base_size = base_size) +
    theme(
      panel.grid.minor = element_blank(), panel.grid.major = element_line(color = ML_HAZE),
      plot.background = element_rect(fill = ML_PAPER, color = NA),
      plot.title = element_text(face = "bold", color = ML_DATA2), axis.text = element_text(color = ML_SOFT),
      plot.subtitle = element_text(color = ML_SOFT),
      legend.position = "bottom"
    )
}

ml_blank_theme <- function(base_size = 13) {
  theme_void(base_size = base_size) +
    theme(plot.title = element_text(face = "bold", color = ML_DATA2), plot.subtitle = element_text(color = ML_SOFT), plot.background = element_rect(fill = ML_PAPER, color = NA), legend.position = "bottom")
}

ml_pass <- function(message, summary = NULL) list(passed = TRUE, message = message, summary = summary)
ml_fail <- function(message, summary = NULL) list(passed = FALSE, message = message, summary = summary)

# TRUE when every entered value is within `tol` of its target.
ml_close <- function(values, targets, tol = 0.01) {
  length(values) == length(targets) && !anyNA(values) && all(abs(values - targets) <= tol)
}

ml_rows_off <- function(values, targets, tol) which(is.na(values) | abs(values - targets) > tol)

ml_class_label <- function(v) ifelse(v == 1, "Kudzu", "Not kudzu")

# Draws a straight line through two clicked points (or a vertical line).
ml_line_layer <- function(p, color = ML_MARK, linetype = "solid") {
  if (nrow(p) < 2) return(NULL)
  dx <- p$x[2] - p$x[1]
  if (abs(dx) < 1e-9) return(geom_vline(xintercept = p$x[1], color = color, linetype = linetype, linewidth = 1))
  b <- (p$y[2] - p$y[1]) / dx
  geom_abline(intercept = p$y[1] - b * p$x[1], slope = b, color = color, linetype = linetype, linewidth = 1)
}

# ggplot doesn't wrap long titles or subtitles; these wrap them to fit the
# plot's width so nothing is cut off at the edge.
ml_wrap_text <- function(s, chars) {
  if (is.null(s) || !is.character(s)) return(s)
  lines <- strsplit(s, "
", fixed = TRUE)[[1]]
  paste(unlist(lapply(lines, function(l) if (nchar(l) == 0) "" else strwrap(l, chars))), collapse = "
")
}

# width_px: the plot's width in pixels at Shiny's 72 dpi.
ml_fit_labels <- function(g, width_px) {
  if (!inherits(g, "ggplot")) return(g)
  l <- ggplot2::get_labs(g)
  g + labs(title = ml_wrap_text(l$title, floor(width_px / 10)), subtitle = ml_wrap_text(l$subtitle, floor(width_px / 7.8)))
}

# For the look-only visuals drawn at knit time (fig.width in inches).
ml_show <- function(g, width_in = 8) ml_fit_labels(g, width_in * 72)

# ===========================================================================
# Module 8: weighted sums (linear models)
# ===========================================================================

ML_LINE <- data.frame(x = 1:6, y = c(3, 4, 4, 6, 9, 8))
ML_LINE_FIT <- lm(y ~ x, data = ML_LINE)
ML_LINE_BEST_SSE <- sum(resid(ML_LINE_FIT)^2)
ML_LINE_PASS_RATIO <- 1.3

# The student's line, from their first two clicks, with its intercept and
# slope rounded to 2 decimals (the same numbers shown under the plot, so the
# student's hand calculations and the grader agree exactly).
ml_line_from_points <- function(p) {
  if (nrow(p) < 2) return(NULL)
  dx <- p$x[2] - p$x[1]
  if (abs(dx) < 0.2) return(NULL)
  b <- round((p$y[2] - p$y[1]) / dx, 2)
  a <- round(p$y[1] - b * p$x[1], 2)
  list(a = a, b = b)
}

ml_line_render <- function(st) {
  g <- ggplot(ML_LINE, aes(x, y)) +
    coord_fixed(xlim = c(0, 7), ylim = c(0, 11), expand = FALSE) +
    scale_x_continuous(breaks = 0:7) +
    scale_y_continuous(breaks = 0:11) +
    ml_theme()
  ln <- ml_line_from_points(st$points)
  subtitle <- "Click two spots to place your line."
  if (!is.null(ln)) {
    pred <- ln$a + ln$b * ML_LINE$x
    if (isTRUE(st$revealed)) {
      r <- abs(ML_LINE$y - pred)
      left <- ML_LINE$x > 3.5
      sq <- data.frame(
        xmin = ifelse(left, ML_LINE$x - r, ML_LINE$x), xmax = ifelse(left, ML_LINE$x, ML_LINE$x + r),
        ymin = pmin(ML_LINE$y, pred), ymax = pmax(ML_LINE$y, pred)
      )
      g <- g + geom_rect(data = sq, aes(xmin = xmin, xmax = xmax, ymin = ymin, ymax = ymax), inherit.aes = FALSE, fill = ML_RIDGE, alpha = 0.3, color = ML_RIDGE)
    }
    g <- g + geom_abline(intercept = ln$a, slope = ln$b, color = ML_MARK, linewidth = 1.1)
    subtitle <- sprintf("Your line: prediction = %.2f + %.2f %s x", ln$a, ln$b, ML_TIMES)
    if (isTRUE(st$revealed)) subtitle <- paste0(subtitle, sprintf("\nTotal area of the teal squares = %.2f", sum((ML_LINE$y - pred)^2)))
  } else if (nrow(st$points) >= 2) {
    subtitle <- "Your two points need different x positions -- click again."
  }
  if (isTRUE(st$passed)) {
    g <- g + geom_abline(intercept = coef(ML_LINE_FIT)[1], slope = coef(ML_LINE_FIT)[2], linetype = "dashed", linewidth = 0.9)
    subtitle <- paste0(subtitle, sprintf("\nDashed: lm()'s line, total %.2f", ML_LINE_BEST_SSE))
  }
  g + geom_point(size = 3) +
    geom_point(data = st$points, aes(x, y), shape = 4, size = 4, stroke = 1.3, color = ML_MARK) +
    labs(subtitle = subtitle, x = "x (for example, rainfall)", y = "y (for example, flow)")
}

ml_line_check <- function(st) {
  ln <- ml_line_from_points(st$points)
  if (is.null(ln)) return(ml_fail("First place your line: click two spots on the plot, at two different x positions."))
  m <- st$tables[[1]]
  pred <- ln$a + ln$b * ML_LINE$x
  summary <- sprintf("Student's line: prediction = %.2f + %.2f * x", ln$a, ln$b)
  pv <- m[1:6, 3]
  mv <- m[1:6, 4]
  sv <- m[1:6, 5]
  tv <- m[7, 5]
  if (anyNA(c(pv, mv, sv, tv))) return(ml_fail("Fill in every empty cell -- all six rows, plus the total at the bottom.", summary))
  bad <- ml_rows_off(pv, pred, 0.06)
  if (length(bad) > 0) {
    return(ml_fail(sprintf(
      "Check your prediction for x = %s. Use your line's equation, shown under the plot: prediction = intercept + slope %s x.",
      paste(ML_LINE$x[bad], collapse = ", "), ML_TIMES
    ), summary))
  }
  bad <- ml_rows_off(mv, ML_LINE$y - pv, 0.06)
  if (length(bad) > 0) {
    flipped <- all(abs(mv[bad] - (pv[bad] - ML_LINE$y[bad])) <= 0.06)
    return(ml_fail(if (flipped) {
      "Your misses have the wrong sign: the miss is the real y minus your prediction, so a point above your line has a positive miss."
    } else {
      sprintf("Check the miss for x = %s: real y minus your prediction.", paste(ML_LINE$x[bad], collapse = ", "))
    }, summary))
  }
  bad <- which(abs(sv - mv^2) > 0.06 + 0.12 * abs(mv))
  if (length(bad) > 0) {
    return(ml_fail(sprintf("Check miss squared for x = %s. Squaring a negative miss gives a positive number.", paste(ML_LINE$x[bad], collapse = ", ")), summary))
  }
  if (abs(tv - sum(sv)) > 0.1 + 0.01 * abs(sum(sv))) return(ml_fail("The total should be the sum of the whole miss-squared column.", summary))
  sse <- sum((ML_LINE$y - pred)^2)
  if (sse > ML_LINE_PASS_RATIO * ML_LINE_BEST_SSE) {
    return(ml_fail(sprintf(
      "Your table is right, and your line's total is %.2f. A line with a clearly smaller total exists. The teal squares on the plot show each miss squared -- which ones are biggest? Move your line to shrink them (click two new spots), then update the table.",
      sse
    ), summary))
  }
  ml_pass(sprintf(
    "Nice -- your line's total is %.2f, close to the smallest total any line can get, %.2f. That line is the one lm() finds (dashed): prediction = %.2f + %.2f %s x. That is all lm() does: out of every possible line, it picks the one with the smallest total of squared misses.",
    sse, ML_LINE_BEST_SSE, coef(ML_LINE_FIT)[1], coef(ML_LINE_FIT)[2], ML_TIMES
  ), summary)
}

ML_SPECS <- list()

ML_SPECS$best_line <- list(
  mode = "points", max_points = 2,
  plot_width = 470, plot_height = 520,
  tables = list(list(
    caption = "Your line, point by point (round to 2 decimals)",
    data = data.frame(
      x = c(as.character(1:6), "Total"),
      y = c(as.character(ML_LINE$y), ""),
      `your prediction` = c(rep(NA, 6), ""),
      `miss (y - prediction)` = c(rep(NA, 6), ""),
      `miss squared` = rep(NA, 7),
      check.names = FALSE, stringsAsFactors = FALSE
    )
  )),
  render = ml_line_render,
  check = ml_line_check
)

# --- logistic regression ----------------------------------------------------
ML_LOGIT <- data.frame(pixel = 1:4, b1 = c(1, 2, 3, 0.5), b2 = c(1, 1, 0, 4), truth = c(0, 1, 1, 0))
ML_LOGIT_EXTRA <- data.frame(b1 = c(0.5, 1.5, 2.5, 2.8, 1.0, 3.2), b2 = c(0.5, 0.3, 1.5, 2.5, 1.8, 1.2), truth = c(0, 0, 1, 1, 0, 1))
ml_logit_score <- function(b1, b2) -4 + 2 * b1 + b2
ML_LOGIT$score <- ml_logit_score(ML_LOGIT$b1, ML_LOGIT$b2)
ML_LOGIT$prob <- round(plogis(ML_LOGIT$score), 2)
ML_LOGIT$pred <- as.numeric(ML_LOGIT$prob > 0.5)

ml_logit_render <- function(st) {
  all_px <- rbind(ML_LOGIT[, c("b1", "b2", "truth")], ML_LOGIT_EXTRA)
  all_px$class <- ml_class_label(all_px$truth)
  g <- ggplot(all_px, aes(b1, b2))
  if (isTRUE(st$passed)) {
    grid <- expand.grid(b1 = seq(0, 3.5, length.out = 80), b2 = seq(0, 5, length.out = 80))
    grid$kudzu <- ml_logit_score(grid$b1, grid$b2) > 0
    g <- g + geom_raster(data = grid, aes(fill = kudzu), alpha = 0.12, show.legend = FALSE) +
      scale_fill_manual(values = c(`TRUE` = ML_KUDZU, `FALSE` = ML_NOT)) +
      geom_abline(intercept = 4, slope = -2, linetype = "dashed")
  }
  g <- g + ml_line_layer(st$points) +
    geom_point(aes(color = class, shape = class), size = 3.5) +
    geom_text(data = ML_LOGIT, aes(label = pixel), nudge_x = 0.13, nudge_y = 0.18, fontface = "bold") +
    geom_point(data = st$points, aes(x, y), shape = 4, size = 4, stroke = 1.3, color = ML_MARK, inherit.aes = FALSE) +
    scale_color_manual(values = c(Kudzu = ML_KUDZU, `Not kudzu` = ML_NOT)) +
    coord_cartesian(xlim = c(0, 3.5), ylim = c(0, 5), expand = FALSE) +
    labs(x = "band 1", y = "band 2", color = NULL, shape = NULL,
         subtitle = if (nrow(st$points) < 2) "Click two spots on the boundary to draw it." else "Your boundary (orange). Click again to move it.") +
    ml_theme()
  g
}

ml_logit_check <- function(st) {
  m <- st$tables[[1]]
  count <- st$tables[[2]][1, 2]
  if (anyNA(m[, 5:7]) || is.na(count)) return(ml_fail("Fill in every empty cell in both tables first."))
  bad <- ml_rows_off(m[, 5], ML_LOGIT$score, 0.01)
  if (length(bad) > 0) return(ml_fail(sprintf("Check the score for pixel %s: score = -4 + 2 %s band 1 + 1 %s band 2.", paste(bad, collapse = ", "), ML_TIMES, ML_TIMES)))
  bad <- ml_rows_off(m[, 6], ML_LOGIT$prob, 0.02)
  if (length(bad) > 0) return(ml_fail(sprintf("Check the probability for pixel %s -- look its score up in the score-to-probability table above.", paste(bad, collapse = ", "))))
  bad <- ml_rows_off(m[, 7], ML_LOGIT$pred, 0)
  if (length(bad) > 0) return(ml_fail(sprintf("Check pixel %s's prediction: the model says kudzu (1) when the probability is above 0.5, and not kudzu (0) otherwise.", paste(bad, collapse = ", "))))
  if (count != sum(ML_LOGIT$pred != ML_LOGIT$truth)) return(ml_fail("Recount: compare each pixel's prediction with whether it really is kudzu."))
  p <- st$points
  if (nrow(p) < 2) return(ml_fail("Your table is right. Now draw the boundary: click two spots where the model is exactly on the fence."))
  s <- ml_logit_score(p$x, p$y)
  summary <- sprintf("Scores at the student's two boundary points: %.2f and %.2f", s[1], s[2])
  if (sqrt(diff(p$x)^2 + diff(p$y)^2) < 1) return(ml_fail("Your table is right. Put your two boundary points farther apart, so the line's direction is clear.", summary))
  off <- which(abs(s) > 0.35)
  if (length(off) > 0) {
    return(ml_fail(sprintf(
      "Your table is right. For the boundary: one of your points has a score of %.2f, but every point on the boundary has a score of exactly 0 (probability 0.5). Try picking a band 1 value and working out which band 2 value makes the score 0.",
      s[off[1]]
    ), summary))
  }
  ml_pass("Right. The boundary is every point where the score is 0, so it's a straight line: logistic regression always splits the data with a straight line (here, band 2 = 4 - 2 x band 1). Pixel 4 sits on the kudzu side even though it isn't kudzu -- a straight boundary can't bend around it.", summary)
}

ML_SPECS$logistic <- list(
  mode = "points", max_points = 2,
  plot_width = 520, plot_height = 470,
  tables = list(
    list(
      caption = "Score and probability for four pixels",
      data = data.frame(
        pixel = as.character(1:4), `band 1` = ML_LOGIT$b1, `band 2` = ML_LOGIT$b2,
        `really kudzu? (1 = yes)` = ML_LOGIT$truth,
        score = NA, probability = NA, `model says kudzu? (1 = yes)` = NA,
        check.names = FALSE
      )
    ),
    list(
      caption = "Checking the model",
      data = data.frame(question = "How many of these 4 pixels does the model get wrong?", answer = NA)
    )
  ),
  render = ml_logit_render,
  check = ml_logit_check
)

# --- Module 8 visuals ------------------------------------------------------
ml_viz_line_parts <- function() {
  ggplot() +
    geom_abline(intercept = 1, slope = 0.5, color = ML_DATA, linewidth = 1.2) +
    geom_point(aes(x = 0, y = 1), size = 3) +
    annotate("label", x = 0.25, y = 1.55, label = "intercept = 1\n(prediction when x = 0)", hjust = 0, size = 3.6) +
    annotate("segment", x = 4, xend = 6, y = 3, yend = 3, linetype = "dashed") +
    annotate("segment", x = 6, xend = 6, y = 3, yend = 4, linetype = "dashed") +
    annotate("text", x = 5, y = 2.7, label = "over 2", size = 3.6) +
    annotate("text", x = 6.15, y = 3.5, label = "up 1", hjust = 0, size = 3.6) +
    annotate("label", x = 6.6, y = 2.2, label = "slope = 1 / 2 = 0.5", size = 3.6) +
    coord_cartesian(xlim = c(0, 8), ylim = c(0, 5)) +
    labs(title = "A straight line is just two numbers", subtitle = "prediction = intercept + slope x input", x = "input (x)", y = "prediction") +
    ml_theme()
}

ml_viz_outlier <- function() {
  d1 <- ML_LINE
  d2 <- ML_LINE
  d2$y[6] <- 20
  f1 <- coef(lm(y ~ x, d1))
  f2 <- coef(lm(y ~ x, d2))
  d <- rbind(cbind(d1, panel = "Original data"), cbind(d2, panel = "One point moved way up"))
  lines <- data.frame(panel = c("Original data", "One point moved way up"), a = c(f1[1], f2[1]), b = c(f1[2], f2[2]))
  ggplot(d, aes(x, y)) +
    geom_abline(data = lines, aes(intercept = a, slope = b), color = ML_DATA, linewidth = 1) +
    geom_point(size = 2.5) +
    facet_wrap(~panel) +
    labs(title = "One unusual point can drag the whole line", subtitle = sprintf("Slope goes from %.1f to %.1f. Squaring makes that one big miss count enormously.", f1[2], f2[2])) +
    ml_theme()
}

ml_viz_bowl <- function() {
  slopes <- seq(0, 2.4, length.out = 200)
  a <- coef(ML_LINE_FIT)[1]
  sse <- sapply(slopes, function(b) sum((ML_LINE$y - (a + b * ML_LINE$x))^2))
  ggplot(data.frame(slope = slopes, sse = sse), aes(slope, sse)) +
    geom_line(linewidth = 1.1, color = ML_DATA) +
    annotate("point", x = coef(ML_LINE_FIT)[2], y = ML_LINE_BEST_SSE, shape = 21, size = 3.5, fill = ML_MARK, color = ML_DATA2) +
    annotate("text", x = coef(ML_LINE_FIT)[2], y = ML_LINE_BEST_SSE + 12, label = "one lowest point:\nlm()'s answer", size = 3.6) +
    labs(title = "Total squared miss, for every slope", subtitle = "A single smooth bowl. There are no side valleys, so the best line is always found.", x = "slope", y = "total of squared misses") +
    ml_theme()
}

ml_viz_neuron <- function() {
  nodes <- data.frame(x = c(0, 0, 0, 2, 3.6), y = c(2, 1, 0, 1, 1), label = c("rain today", "rain yesterday", "temperature", "add up\n(+ intercept)", "prediction"))
  edges <- data.frame(x = c(0, 0, 0, 2), y = c(2, 1, 0, 1), xend = c(2, 2, 2, 3.6), yend = c(1, 1, 1, 1))
  ggplot() +
    geom_segment(data = edges, aes(x = x, y = y, xend = xend, yend = yend), arrow = arrow(length = unit(0.2, "cm")), color = ML_SOFT) +
    geom_label(data = nodes, aes(x, y, label = label), size = 3.6) +
    annotate("text", x = c(1, 1, 1), y = c(1.62, 1.12, 0.38), label = c(paste(ML_TIMES, "weight 1"), paste(ML_TIMES, "weight 2"), paste(ML_TIMES, "weight 3")), size = 3.3, color = ML_DATA) +
    coord_cartesian(xlim = c(-0.6, 4.2), ylim = c(-0.4, 2.4)) +
    labs(title = "A linear model, drawn as a diagram", subtitle = "Each input is multiplied by its weight, and the results are added. Keep this picture -- a neural network is many of these.") +
    ml_blank_theme()
}

# A 2-input, 2-hidden-node, 1-output network with every weight on its arrow,
# for Module 10's worked example and "Try it together" steps.
# w_hidden: list(H1 = c(from I1, from I2), H2 = c(...)); w_out: c(from H1, from H2).
ml_viz_small_net <- function(inputs, w_hidden, w_out, title = NULL) {
  n <- data.frame(name = c("I1", "I2", "H1", "H2", "Out"), x = c(0, 0, 1.6, 1.6, 3.2), y = c(2, 0.5, 2, 0.5, 1.25))
  n$label <- c(sprintf("I1 = %s", format(inputs[1])), sprintf("I2 = %s", format(inputs[2])), "H1", "H2", "Output")
  e <- data.frame(
    from = c("I1", "I2", "I1", "I2", "H1", "H2"),
    to = c("H1", "H1", "H2", "H2", "Out", "Out"),
    w = c(w_hidden[[1]][1], w_hidden[[1]][2], w_hidden[[2]][1], w_hidden[[2]][2], w_out[1], w_out[2])
  )
  e$x <- n$x[match(e$from, n$name)]
  e$y <- n$y[match(e$from, n$name)]
  e$xend <- n$x[match(e$to, n$name)]
  e$yend <- n$y[match(e$to, n$name)]
  # Labels sit well past the point where the input arrows cross, close to the
  # node each arrow goes into, so it's clear which arrow a weight belongs to.
  frac <- ifelse(substr(e$from, 1, 1) == "I", 0.74, 0.35)
  e$lx <- e$x + frac * (e$xend - e$x)
  e$ly <- e$y + frac * (e$yend - e$y)
  ggplot() +
    geom_segment(data = e, aes(x = x, y = y, xend = xend, yend = yend), color = ML_SOFT, arrow = arrow(length = unit(0.18, "cm"))) +
    geom_label(data = e, aes(x = lx, y = ly, label = paste0("w = ", w)), size = 3.4, color = ML_DATA, fill = "white", linewidth = 0, label.padding = unit(0.12, "lines")) +
    geom_point(data = n, aes(x, y), shape = 21, size = 20, fill = "white", color = "black") +
    geom_text(data = n, aes(x, y, label = label), size = 3.5) +
    annotate("text", x = c(0, 1.6, 3.2), y = 2.75, label = c("Inputs", "Hidden layer (ReLU)", "Output"), fontface = "bold", size = 4) +
    coord_cartesian(xlim = c(-0.5, 3.7), ylim = c(0, 2.95)) +
    labs(title = title) +
    ml_blank_theme()
}

# "Try it together" steps for Module 10's forward pass (guided_steps_ui()).
# Numbers differ from both the worked example (I1 = 1, I2 = 3) and the graded
# exercise (I1 = 2, I2 = 1, three hidden nodes).
ML_GUIDED <- list()
ML_GUIDED$forward_pass <- list(
  list(type = "number", answer = 3,
       prompt = "Start with **H1**. Find the arrow from **I1** into H1. What is **I1 × its weight**?",
       hint = "I1 is 3, and the arrow from I1 into H1 has weight 1.",
       success = "Right: 3 × 1 = 3."),
  list(type = "number", answer = 5,
       prompt = "Now the arrow from **I2** into H1. Add **I2 × its weight** to the 3 you just found. What is **H1's weighted sum**?",
       hint = "I2 is 1, and its arrow into H1 has weight 2. So add 1 × 2 to the 3 from step 1.",
       success = "Right: 3 + 1 × 2 = 5."),
  list(type = "number", answer = 5,
       prompt = "Apply ReLU to H1's weighted sum. What is **H1 after ReLU**?",
       hint = "ReLU keeps a positive number as it is, and turns a negative number into 0. Is 5 positive or negative?",
       success = "Right: 5 is positive, so ReLU leaves it as 5."),
  list(type = "number", answer = -5,
       prompt = "Now **H2**, both arrows at once. What is **H2's weighted sum**?",
       hint = "Use the two arrows going into H2: I1 × (-2), plus I2 × 1. Watch the negative weight.",
       success = "Right: 3 × (-2) + 1 × 1 = -5."),
  list(type = "number", answer = 0,
       prompt = "What is **H2 after ReLU**?",
       hint = "H2's weighted sum is negative. What does ReLU do to a negative number?",
       success = "Right: ReLU turns the negative -5 into 0. H2 is switched off."),
  list(type = "number", answer = 2.5,
       prompt = "Now the output. Multiply each hidden node's **after-ReLU** value by its weight into the output, then add. What is the **output**?",
       hint = "H1 is 5 and its arrow into the output has weight 0.5. H2 is 0 and its weight is 1. So 5 × 0.5 + 0 × 1.",
       success = "Right: 5 × 0.5 + 0 × 1 = 2.5."),
  list(type = "number", answer = -2.5,
       prompt = "Last one. What would the output be **without ReLU**? Use the weighted sums (5 and -5) instead of the after-ReLU values.",
       hint = "Same calculation as the last step, but with H2 = -5 instead of 0: 5 × 0.5 + (-5) × 1.",
       success = "Right: 5 × 0.5 + (-5) × 1 = -2.5. With ReLU the output was 2.5, so switching H2 off changed the answer completely. You're ready to do a bigger network on your own.")
)

# Gradient descent: loss = (weight - 2)^2, slope = 2 x (weight - 2), starting
# at 6 (right of the bottom, unlike the worked example, which starts left of
# it) with step size 0.25. The graded exercise uses (weight - 3)^2 + 1 from 0.
ML_GUIDED$gradient <- list(
  list(type = "number", answer = 8,
       prompt = "The weight starts at **6**. What is the **slope** there? Use slope = 2 × (weight - 2).",
       hint = "Put 6 in for the weight: 2 × (6 - 2).",
       success = "Right: 2 × (6 - 2) = 8. The slope is positive, so the loss goes up to the right. Downhill is to the left."),
  list(type = "number", answer = 2,
       prompt = "With a step size of **0.25**, what is the **change**? Use change = step size × slope.",
       hint = "Multiply the step size by the slope you just found: 0.25 × 8.",
       success = "Right: 0.25 × 8 = 2."),
  list(type = "number", answer = 4,
       prompt = "What is the **new weight**? Use new weight = weight - change.",
       hint = "Start from 6 and take away the change: 6 - 2.",
       success = "Right: 6 - 2 = 4. The weight moved left, toward the bottom at 2."),
  list(type = "number", answer = 3,
       prompt = "Now take one more whole step from weight 4, with the same step size. What is the **new weight** after step 2?",
       hint = "Slope at 4: 2 × (4 - 2) = 4. Change: 0.25 × 4 = 1. New weight: 4 - 1.",
       success = "Right: 4 - 1 = 3. This step was smaller than the first one, because the slope flattens out near the bottom."),
  list(type = "number", answer = -2,
       prompt = "Last one: go back to weight 6, but this time use a much bigger step size of **1**. What would the new weight be after one step?",
       hint = "The slope at 6 is still 8. Change: 1 × 8 = 8. New weight: 6 - 8.",
       success = "Right: 6 - 8 = -2. The bottom is at 2, and the weight jumped right past it to the other side. A step size that's too big overshoots.")
)

# Module 10 "How it works" picture: the worked example's bowl, with the slope
# drawn at the starting weight and an arrow showing which way the step goes.
ml_viz_downhill <- function() {
  d <- data.frame(w = seq(-0.5, 9.5, length.out = 300))
  d$loss <- (d$w - 5)^2
  tangent <- data.frame(w = c(0, 2))
  tangent$loss <- 16 - 8 * (tangent$w - 1)
  ggplot(d, aes(w, loss)) +
    geom_line(linewidth = 1.1) +
    geom_line(data = tangent, color = ML_DATA2, linewidth = 1, linetype = "dashed") +
    annotate("point", x = 1, y = 16, size = 3.5, color = ML_DATA2) +
    annotate("segment", x = 1.2, y = 9, xend = 3.2, yend = 9, color = ML_DATA, linewidth = 1, arrow = arrow(length = unit(0.25, "cm"))) +
    annotate("text", x = 1.35, y = 21.5, label = "slope here is negative\n(the loss goes down to the right)", hjust = 0, size = 3.5, color = ML_DATA2) +
    annotate("text", x = 3.4, y = 9, label = "so the step moves\nthe weight right,\ntoward the bottom", hjust = 0, size = 3.5, color = ML_DATA) +
    annotate("point", x = 5, y = 0, shape = 24, size = 3.5, fill = ML_MARK) +
    annotate("text", x = 5, y = 2.6, label = "bottom:\nlowest loss", vjust = 0, size = 3.5) +
    coord_cartesian(ylim = c(0, 25)) +
    labs(title = "One step downhill", subtitle = "Loss = (weight - 5)², starting at weight 1", x = "weight", y = "loss") +
    ml_theme()
}

# The climbing car: steps are answered by moving the sliders above them.
ML_CAR_CHOICES <- c("It reached the top (the orange triangle)" = "top", "It stopped on a side hill" = "side")
ML_GUIDED$car <- list(
  list(type = "choice", answer = "top", choices = ML_CAR_CHOICES,
       prompt = "Set the **starting position to 6** and the **step size to 1**. Where does the car end up?",
       hint = "Move the two sliders above, then read the plot's title.",
       success = "Right. From 6, with steps of 1, every step is uphill until the top."),
  list(type = "choice", answer = "side", choices = ML_CAR_CHOICES,
       prompt = "Now set the **starting position to 2** and the **step size to 0.5**. Where does it end up this time?",
       hint = "Move both sliders, then read the plot's title. Compare where the car is to the orange triangle.",
       success = "Right. Starting at 2, the car climbs the small hill near 3, then stops: one step either way is downhill."),
  list(type = "choice", answer = "top", choices = ML_CAR_CHOICES,
       prompt = "Keep the start at 2, and make the **step size 1.5**. What happens?",
       hint = "Change only the step size slider, then read the title.",
       success = "Right. Big steps can hop right over a small hill."),
  list(type = "choice", answer = "side", choices = ML_CAR_CHOICES,
       prompt = "So are bigger steps always better? Keep the step size at **1.5** and move the **start to 6**.",
       hint = "Move only the starting position slider, then read the title.",
       success = "Right: this time the big steps land it on a side hill. Changing the step size helps sometimes and hurts other times."),
  list(type = "choice", answer = "top", choices = ML_CAR_CHOICES,
       prompt = "Keep those settings and tick **Start from 6 places and keep the best**. What happens now?",
       hint = "Tick the checkbox under the sliders, then read the title.",
       success = "Right. Some starting spots get stuck, but at least one reaches the top, and keeping the best one finds it.")
)

# Training curves: read off the plot above the steps (ml_viz_training_curves()).
ML_GUIDED$curves <- list(
  list(type = "choice", answer = "falls", choices = c("It keeps falling" = "falls", "It falls, then rises" = "rises", "It stays flat" = "flat"),
       prompt = "Follow the **teal** line (training data) from left to right. What does it do?",
       hint = "Look only at the teal line. Is it ever going up?",
       success = "Right. The more the network trains, the better it fits the data it's learning from."),
  list(type = "choice", answer = "rises", choices = c("It keeps falling" = "falls", "It falls, then rises" = "rises", "It stays flat" = "flat"),
       prompt = "Now follow the **dark** line (validation data, which the network never learns from). What does it do?",
       hint = "Look only at the dark line, all the way to the right edge.",
       success = "Right. After a while, the network starts memorizing the training data, and it gets worse on new data."),
  list(type = "number", answer = 22, tol = 4,
       prompt = "At about which **epoch** (training round) is the dark validation error lowest?",
       hint = "Find the lowest point of the dark line, then read straight down to the x-axis.",
       success = "Right, around epoch 22. After that, the dark line climbs while the teal one keeps falling."),
  list(type = "choice", answer = "e22", choices = c("The weights from epoch 60, the last one" = "e60", "The weights from epoch 22" = "e22", "The weights from epoch 1" = "e1"),
       prompt = "Training ran for 60 epochs. Which weights should you keep?",
       hint = "Which epoch did best on the data the network never learned from?",
       success = "Right. Keeping the weights from where validation error was lowest is called **early stopping**.")
)

# When to use a neural network: walk one case through the questions.
ML_GUIDED$when <- list(
  list(type = "choice", answer = "few", choices = c("Thousands or more" = "many", "Only a few hundred" = "few"),
       prompt = "**Case:** a county has 300 days of stream data (rain and flow), and wants to know how much each extra mm of rain adds to flow. First question: how many labeled examples are there?",
       hint = "Each day is one example. How many days are there?",
       success = "Right: 300 is small for a neural network, which usually needs thousands of examples or more."),
  list(type = "choice", answer = "yes", choices = c("Yes" = "yes", "No" = "no"),
       prompt = "Second question: do they need a simple explanation, like \"each mm of rain adds this much flow\"?",
       hint = "Read the case again: what exactly do they want to know?",
       success = "Right. A neural network's many weights can't give a simple per-mm answer like that."),
  list(type = "choice", answer = "linear", choices = c("A neural network" = "nn", "A linear model, like lm()" = "linear"),
       prompt = "So which fits this case better?",
       hint = "Few examples, and they need a simple explanation. Which model handles both well?",
       success = "Right. A linear model works well with a few hundred rows, and its slope is exactly the \"per mm\" answer they want.")
)

# Small lasso solver (coordinate descent on standardized predictors), only
# for drawing the lasso path picture -- avoids adding glmnet as a dependency.
ml_lasso_path <- function(X, y, lambdas) {
  X <- scale(X)
  y <- y - mean(y)
  n <- nrow(X)
  soft <- function(z, g) sign(z) * pmax(abs(z) - g, 0)
  b <- rep(0, ncol(X))
  out <- matrix(NA, length(lambdas), ncol(X), dimnames = list(NULL, colnames(X)))
  for (li in seq_along(lambdas)) {
    for (it in 1:300) {
      for (j in seq_len(ncol(X))) {
        r <- y - X %*% b + X[, j] * b[j]
        b[j] <- soft(sum(X[, j] * r) / n, lambdas[li])
      }
    }
    out[li, ] <- b
  }
  out
}

ml_viz_lasso <- function() {
  set.seed(3)
  n <- 80
  rain_today <- rgamma(n, 2, 1)
  rain_yesterday <- 0.6 * rain_today + rgamma(n, 1.5, 1.5)
  rain_2days <- 0.5 * rain_yesterday + rgamma(n, 1.5, 1.5)
  temperature <- rnorm(n, 20, 5)
  wind <- rnorm(n)
  flow <- 3 * rain_today + 1.5 * rain_yesterday + 0.4 * rain_2days - 0.1 * temperature + rnorm(n, 0, 1.5)
  X <- cbind(`rain today` = rain_today, `rain yesterday` = rain_yesterday, `rain 2 days ago` = rain_2days, temperature = temperature, wind = wind)
  lambdas <- seq(0, 4, length.out = 60)
  path <- ml_lasso_path(X, flow, lambdas)
  d <- data.frame(penalty = rep(lambdas, ncol(path)), weight = as.vector(path), predictor = rep(colnames(path), each = length(lambdas)))
  ggplot(d, aes(penalty, weight, color = predictor)) +
    geom_hline(yintercept = 0, color = ML_SOFT) +
    geom_line(linewidth = 1.1) +
    scale_color_manual(values = ML_CATS) +
    labs(title = "Lasso: turning up the penalty", subtitle = "As the penalty grows, weak predictors' weights hit exactly 0 and drop out.\nThe strongest predictor lasts longest.", x = "penalty strength", y = "weight (on a standardized scale)", color = NULL) +
    ml_theme()
}

ml_viz_mixed <- function() {
  set.seed(5)
  sites <- data.frame(site = paste("Gauge", LETTERS[1:4]), base = c(2, 5, 3.5, 7))
  d <- do.call(rbind, lapply(seq_len(nrow(sites)), function(i) {
    rain <- runif(8, 0, 4)
    data.frame(site = sites$site[i], rain = rain, flow = sites$base[i] + 1.5 * rain + rnorm(8, 0, 0.5))
  }))
  ggplot(d, aes(rain, flow, color = site)) +
    geom_point(size = 2.3) +
    geom_smooth(method = "lm", formula = y ~ x, se = FALSE, fullrange = TRUE) +
    scale_color_manual(values = ML_CATS) +
    labs(title = "Grouped data: four gauges", subtitle = "Each gauge has its own baseline, but the effect of rain is similar.\nA mixed-effects model estimates the shared effect and each group's offset.", x = "rainfall", y = "flow", color = NULL) +
    ml_theme()
}

# --- Module 8 "Try it together" steps (guided_steps_ui()) -------------------
# Numbers differ from each topic's worked example and graded exercise.
ML_KINDS_CHOICES <- c("Supervised learning" = "supervised", "Unsupervised learning" = "unsupervised", "Reinforcement learning" = "reinforcement")
ML_GUIDED$kinds <- list(
  list(type = "choice", answer = "supervised", choices = ML_KINDS_CHOICES,
       prompt = "A field crew labeled 500 trees as **healthy** or **sick**. You want to predict which of the park's other trees are sick. Which kind of learning is that?",
       hint = "Do the examples come with the answer attached?",
       success = "Right: every example has its answer (healthy or sick), so the model can learn from them. That's supervised."),
  list(type = "choice", answer = "reinforcement", choices = ML_KINDS_CHOICES,
       prompt = "A program controls a reservoir's gates. It tries different settings and gets a reward each day it keeps the water level in the safe range. Which kind?",
       hint = "Nobody gives it the right answer. What does it learn from instead?",
       success = "Right: it learns by trial and error, from rewards. That's reinforcement learning."),
  list(type = "choice", answer = "unsupervised", choices = ML_KINDS_CHOICES,
       prompt = "You have water chemistry from 200 lakes, with no labels, and you want to see whether the lakes fall into natural types. Which kind?",
       hint = "Is there an answer to learn from, or are you looking for structure in the data itself?",
       success = "Right: no labels, just looking for groups. That's unsupervised.")
)

# lm(): three points (1, 4), (2, 4), (3, 8). Line A = 1 + 2x (total 3);
# line B = 2 + 1.5x (total 3.5). The exercise uses six points (ML_LINE).
ML_GUIDED$least_squares <- list(
  list(type = "number", answer = 5,
       prompt = "Three points: (1, 4), (2, 4) and (3, 8). Line A is **prediction = 1 + 2 × x**. What does it predict at **x = 2**?",
       hint = "Put 2 in for x: 1 + 2 × 2.",
       success = "Right: 1 + 2 × 2 = 5."),
  list(type = "number", answer = -1,
       prompt = "The real y at x = 2 is 4. What is the **miss** there (real y minus prediction)?",
       hint = "4 - 5.",
       success = "Right: -1. The point is 1 below the line."),
  list(type = "number", answer = 3,
       prompt = "The misses at x = 1, 2 and 3 are 1, -1 and 1. **Square** each one and add them up. What's line A's **total of squared misses**?",
       hint = "1² + (-1)² + 1². A negative number squared is positive.",
       success = "Right: 1 + 1 + 1 = 3."),
  list(type = "choice", answer = "a", choices = c("Line A (total 3)" = "a", "Line B (total 3.5)" = "b"),
       prompt = "Line B, **prediction = 2 + 1.5 × x**, has a total of 3.5 on the same points. Between these two, which line would `lm()` prefer?",
       hint = "`lm()` wants the smallest total of squared misses.",
       success = "Right: A's total is smaller. `lm()` does the same comparison over every possible line, and keeps the one with the smallest total.")
)

# Logistic regression: score = -6 + 2 x band 1 + 3 x band 2. The worked
# example uses -3 + 1 x band 1 + 2 x band 2; the exercise -4 + 2 x band 1 + band 2.
ML_GUIDED$logistic <- list(
  list(type = "number", answer = 1,
       prompt = "A model says **score = -6 + 2 × band 1 + 3 × band 2**. A pixel has band 1 = 2 and band 2 = 1. What is its **score**?",
       hint = "-6 + 2 × 2 + 3 × 1.",
       success = "Right: -6 + 4 + 3 = 1."),
  list(type = "number", answer = 0.73, tol = 0.01,
       prompt = "Look the score up in the score-to-probability table above. What is the **probability** of kudzu?",
       hint = "Find a score of 1 in the top row, and read the number under it.",
       success = "Right: a score of 1 means a probability of 0.73."),
  list(type = "choice", answer = "yes", choices = c("Yes (1)" = "yes", "No (0)" = "no"),
       prompt = "Does the model say this pixel **is kudzu**?",
       hint = "The model says kudzu when the probability is above 0.5.",
       success = "Right: 0.73 is above 0.5, so the model says kudzu."),
  list(type = "number", answer = 2,
       prompt = "Now find a point on the **decision boundary**, where the score is exactly 0. Set band 1 = 0. What must band 2 be?",
       hint = "-6 + 2 × 0 + 3 × band 2 = 0, so 3 × band 2 = 6.",
       success = "Right: band 2 = 2, so (0, 2) is on the boundary. With band 1 = 3, band 2 = 0, so (3, 0) is on it too."),
  list(type = "choice", answer = "line", choices = c("A straight line" = "line", "A curve" = "curve", "A circle" = "circle"),
       prompt = "What shape is the boundary through (0, 2) and (3, 0)?",
       hint = "The score is a weighted sum. Where a weighted sum equals 0 is always the same shape.",
       success = "Right: logistic regression's boundary is always a straight line.")
)

# Lasso: read the small weight table shown above the steps in course.Rmd.
ML_GUIDED$lasso <- list(
  list(type = "choice", answer = "wind", choices = c("rain today" = "today", "rain yesterday" = "yesterday", "wind" = "wind"),
       prompt = "Which predictor **drops out first** as the penalty goes up?",
       hint = "Which weight is the first to reach 0?",
       success = "Right: wind's weight is already 0 at a penalty of 1. It was the weakest predictor."),
  list(type = "number", answer = 1,
       prompt = "At a penalty of 2, **how many** predictors are still in the model?",
       hint = "Count the weights in the penalty-2 column that aren't 0.",
       success = "Right: only rain today is left, and even its weight has shrunk."),
  list(type = "choice", answer = "ridge", choices = c("Lasso" = "lasso", "Ridge" = "ridge"),
       prompt = "Which method would have kept **all three** predictors, just with smaller weights?",
       hint = "One method shrinks weights toward 0 but never all the way.",
       success = "Right: ridge shrinks every weight but keeps every predictor."),
  list(type = "choice", answer = "under", choices = c("Overfitting" = "over", "Underfitting" = "under"),
       prompt = "Suppose the penalty is so strong that even rain today drops out, so the model predicts the same flow every day. What's that called?",
       hint = "Is the model fitting the noise, or missing real signal?",
       success = "Right: it's ignoring real signal, which is underfitting. The usual fix is to try several penalties and keep the one that does best on held-out data.")
)

# Mixed effects: grouped readings.
ML_GUIDED$mixed <- list(
  list(type = "choice", answer = "yes", choices = c("Yes: by stream" = "yes", "No: every row is separate" = "no"),
       prompt = "A study measures water temperature at **8 streams**, every day for a year. Do the rows come in groups?",
       hint = "Are some rows more alike than others because of where they were measured?",
       success = "Right: readings from the same stream are more alike than readings from different streams."),
  list(type = "choice", answer = "offset", choices = c("That stream's own offset" = "offset", "The effect shared by all streams" = "shared"),
       prompt = "Stream 3 is about 4 °C colder than the others, every day. In a mixed-effects model, what is that 4 °C?",
       hint = "Is it true of every stream, or just one?",
       success = "Right: it belongs to one stream, so it's that stream's offset."),
  list(type = "choice", answer = "shared", choices = c("That stream's own offset" = "offset", "The effect shared by all streams" = "shared"),
       prompt = "At every stream, the water warms about 0.3 °C for each 1 °C rise in air temperature. Which part of the model is that?",
       hint = "Is it true of every stream, or just one?",
       success = "Right: it holds at every stream, so it's the shared effect.")
)

# When to use a linear model: a hump-shaped case it can't fit.
ML_GUIDED$when8 <- list(
  list(type = "choice", answer = "hump", choices = c("It rises steadily" = "steady", "It rises, then falls" = "hump"),
       prompt = "**Case:** a survey finds a wildflower is rare in dry soil, common in medium soil moisture, and rare again in very wet soil. As soil moisture goes up, what does the flower's abundance do?",
       hint = "Follow it from dry, to medium, to very wet.",
       success = "Right: up, then back down. That's a hump."),
  list(type = "choice", answer = "no", choices = c("Yes" = "yes", "No" = "no"),
       prompt = "Can a single straight line follow that pattern?",
       hint = "A straight line can go up, or down, but how many times can it change direction?",
       success = "Right: a straight line can't rise and then come back down."),
  list(type = "choice", answer = "not_as_is", choices = c("A plain linear model, as is" = "as_is", "Not a plain linear model: use one that can bend, or add a bend by hand" = "not_as_is"),
       prompt = "So what fits this case?",
       hint = "Think about the shape problem you just found.",
       success = "Right. A plain linear model would miss the hump. A tree-based model (Module 9) finds bends on its own, or you can build the bend into a linear model by hand.")
)

# ===========================================================================
# Module 9: trees
# ===========================================================================

ML_TREE <- data.frame(
  summer = c(0.80, 0.85, 0.70, 0.75, 0.90, 0.80, 0.70, 0.30, 0.25, 0.40),
  winter = c(0.20, 0.35, 0.25, 0.45, 0.30, 0.75, 0.85, 0.20, 0.35, 0.15),
  truth = c(1, 1, 1, 1, 1, 0, 0, 0, 0, 0)
)
ML_TREE_BEST <- 2

# For a split, the kudzu / not-kudzu counts on each side (side 1 = left of
# or below the line, side 2 = right of or above it).
ml_tree_counts <- function(direction, value) {
  v <- if (identical(direction, "summer")) ML_TREE$summer else ML_TREE$winter
  side1 <- v < value
  matrix(c(sum(ML_TREE$truth[side1] == 1), sum(ML_TREE$truth[side1] == 0),
           sum(ML_TREE$truth[!side1] == 1), sum(ML_TREE$truth[!side1] == 0)), nrow = 2, byrow = TRUE)
}

ml_tree_render <- function(st) {
  d <- ML_TREE
  d$class <- ml_class_label(d$truth)
  g <- ggplot(d, aes(summer, winter))
  if (nrow(st$points) > 0 && !is.null(st$choice)) {
    v <- if (st$choice == "summer") st$points$x[1] else st$points$y[1]
    g <- g + if (st$choice == "summer") geom_vline(xintercept = v, color = ML_MARK, linewidth = 1.2) else geom_hline(yintercept = v, color = ML_MARK, linewidth = 1.2)
  }
  if (isTRUE(st$passed)) {
    g <- g + annotate("segment", x = 0.55, xend = 1, y = 0.6, yend = 0.6, linetype = "dashed") +
      annotate("text", x = 0.97, y = 0.63, label = "second split", hjust = 1, size = 3.5)
  }
  g + geom_point(aes(color = class, shape = class), size = 3.8) +
    geom_point(data = st$points, aes(x, y), shape = 4, size = 4, stroke = 1.3, color = ML_MARK) +
    scale_color_manual(values = c(Kudzu = ML_KUDZU, `Not kudzu` = ML_NOT)) +
    coord_cartesian(xlim = c(0, 1), ylim = c(0, 1), expand = FALSE) +
    labs(x = "summer greenness", y = "winter greenness", color = NULL, shape = NULL,
         subtitle = if (is.null(st$choice)) "Choose a direction below, then click where the split goes." else "Click to move your split.") +
    ml_theme()
}

ml_tree_check <- function(st) {
  if (is.null(st$choice)) return(ml_fail("Choose which way your split line goes (below the plot), then click on the plot to place it."))
  if (nrow(st$points) == 0) return(ml_fail("Click on the plot to place your split line."))
  v <- if (st$choice == "summer") st$points$x[1] else st$points$y[1]
  counts <- ml_tree_counts(st$choice, v)
  summary <- sprintf("Student's split: %s greenness at %.2f", st$choice, v)
  m <- st$tables[[1]][, 2:3]
  q <- st$tables[[2]][, 2]
  if (anyNA(m) || anyNA(q)) return(ml_fail("Fill in every empty cell in both tables.", summary))
  if (!all(m == counts)) return(ml_fail("Recount each side of your line: how many kudzu and how many not-kudzu pixels are on each side?", summary))
  mistakes <- sum(apply(counts, 1, min))
  if (q[1] != mistakes) return(ml_fail("Check your total mistakes: each side predicts whichever class it has more of, so every pixel of the other class on that side is a mistake.", summary))
  if (mistakes > ML_TREE_BEST) {
    return(ml_fail(sprintf("Your counts are right, and this split leaves %d mistakes. A different split leaves fewer. Try the other direction, or another position.", mistakes), summary))
  }
  if (q[2] != 0) return(ml_fail("Your first split is the best one. For the second question: inside the side that still has mistakes, could one more line in the other direction separate the two classes completely?", summary))
  ml_pass("Right -- the best first split leaves 2 mistakes, and one more split in the other direction gets to 0 (dashed). That's all a decision tree is: the best single split, then the best split inside each side, and so on. Notice it picks each split for what it does right now, without planning ahead.", summary)
}

ML_SPECS$tree_split <- list(
  mode = "points", max_points = 1,
  plot_width = 500, plot_height = 470,
  choice = list(label = "Which way does your split line go?", choices = c(
    "Up and down: split on summer greenness" = "summer",
    "Side to side: split on winter greenness" = "winter"
  )),
  tables = list(
    list(caption = "Count each side of your line", data = data.frame(
      side = c("Left of / below your line", "Right of / above your line"), `kudzu pixels` = NA, `not-kudzu pixels` = NA, check.names = FALSE
    )),
    list(caption = "Mistakes", data = data.frame(
      question = c("Total mistakes, if each side predicts whichever class it has more of",
                   "Now imagine one more split, in the other direction, inside the side that still has mistakes. What's the fewest mistakes you could get?"),
      answer = NA
    ))
  ),
  render = ml_tree_render,
  check = ml_tree_check
)

# --- forest vote and out-of-bag error ---------------------------------------
ML_FOREST_NODES <- data.frame(
  tree = c(1, 1, 1, 1, 1, 2, 2, 2, 2, 2, 3, 3, 3, 3, 3),
  x = c(1.3, 0.7, 2.3, 0, 1.4, 5.8, 5.0, 6.9, 4.3, 5.7, 9.5, 8.9, 10.4, 9.7, 11.1),
  y = c(3, 2, 2, 1, 1, 3, 2, 2, 1, 1, 3, 2, 2, 1, 1),
  label = c("Summer > 0.6?", "Winter < 0.5?", "Not kudzu", "Kudzu", "Not kudzu",
            "Winter < 0.5?", "Summer > 0.5?", "Not kudzu", "Kudzu", "Not kudzu",
            "Summer > 0.8?", "Kudzu", "Winter < 0.3?", "Kudzu", "Not kudzu"),
  leaf = c(FALSE, FALSE, TRUE, TRUE, TRUE, FALSE, FALSE, TRUE, TRUE, TRUE, FALSE, TRUE, FALSE, TRUE, TRUE)
)
ML_FOREST_EDGES <- data.frame(
  from = c(1, 1, 2, 2, 6, 6, 7, 7, 11, 11, 13, 13),
  to = c(2, 3, 4, 5, 7, 8, 9, 10, 12, 13, 14, 15),
  answer = rep(c("yes", "no"), 6)
)
ML_FOREST_LEAVES <- ML_FOREST_NODES[ML_FOREST_NODES$leaf, ]
ML_FOREST_LEAVES$label <- paste0("tree ", ML_FOREST_LEAVES$tree, ": '", ML_FOREST_LEAVES$label, "' leaf at x = ", ML_FOREST_LEAVES$x)
rownames(ML_FOREST_LEAVES) <- NULL
# Pixel P (summer 0.75, winter 0.40): tree 1 -> yes, yes -> Kudzu (x 0);
# tree 2 -> yes, yes -> Kudzu (x 4.3); tree 3 -> no, no -> Not kudzu (x 11.1).
ML_FOREST_P_LEAVES <- which(ML_FOREST_LEAVES$x %in% c(0, 4.3, 11.1))
ML_FOREST_VOTES <- matrix(c(1, 1, 0, 1, 0, 0, 1, 0), nrow = 2, byrow = TRUE)
ML_FOREST_OOB <- data.frame(vote = c(1, 0, 0, 0), right = c(1, 1, 0, 1))
ML_FOREST_OOB_ERROR <- 0.25

ml_forest_render <- function(st) {
  n <- ML_FOREST_NODES
  e <- ML_FOREST_EDGES
  e$x <- n$x[e$from]
  e$y <- n$y[e$from]
  e$xend <- n$x[e$to]
  e$yend <- n$y[e$to]
  picked <- ML_FOREST_LEAVES[st$selected, , drop = FALSE]
  n$fill <- ifelse(!n$leaf, "question", ifelse(n$label == "Kudzu", "Kudzu", "Not kudzu"))
  ggplot() +
    geom_segment(data = e, aes(x = x, y = y, xend = xend, yend = yend), color = ML_SOFT) +
    geom_text(data = e, aes(x = (x + xend) / 2, y = (y + yend) / 2, label = answer), size = 3.2, color = ML_SOFT, nudge_y = 0.08) +
    geom_point(data = picked, aes(x, y), shape = 21, size = 15, fill = ML_MARK, color = ML_DATA2, stroke = 1.2) +
    geom_label(data = n, aes(x, y, label = label, fill = fill), size = 3.3, linewidth = 0.2, show.legend = FALSE) +
    scale_fill_manual(values = c(question = "white", Kudzu = ML_PALE, `Not kudzu` = ML_HAZE)) +
    annotate("text", x = c(1.2, 5.5, 9.9), y = 3.45, label = c("Tree 1", "Tree 2", "Tree 3"), fontface = "bold", size = 4.2) +
    coord_cartesian(xlim = c(-0.7, 11.8), ylim = c(0.6, 3.6)) +
    labs(subtitle = "Click the leaf where pixel P ends up in each tree (click again to unselect).") +
    ml_blank_theme()
}

ml_forest_check <- function(st) {
  votes <- st$tables[[1]][, 2:5]
  oob <- st$tables[[2]]
  if (anyNA(votes) || anyNA(oob[1:4, 6:7]) || is.na(oob[5, 7])) return(ml_fail("Fill in every empty cell in both tables (use 1 for kudzu and 0 for not kudzu)."))
  if (!setequal(st$selected, ML_FOREST_P_LEAVES)) {
    return(ml_fail("Check the leaves you've selected on the plot: start at the top of each tree with pixel P's numbers (summer 0.75, winter 0.40), follow yes or no at each question, and select the leaf you land on -- one per tree."))
  }
  if (!all(votes[1, ] == ML_FOREST_VOTES[1, ])) return(ml_fail("Check pixel P's row: each tree's vote is the leaf you landed on, and the forest says whatever most trees say."))
  if (!all(votes[2, ] == ML_FOREST_VOTES[2, ])) return(ml_fail("Check pixel Q's row (summer 0.85, winter 0.60): trace it down each tree the same way you did P."))
  if (!all(oob[1:4, 6] == ML_FOREST_OOB$vote)) return(ml_fail("Check the out-of-bag votes: for each row, only count the trees that did NOT train on it, and take their majority."))
  if (!all(oob[1:4, 7] == ML_FOREST_OOB$right)) return(ml_fail("Check the 'right?' column: compare each out-of-bag vote with whether the row is really kudzu."))
  if (abs(oob[5, 7] - ML_FOREST_OOB_ERROR) > 0.01) return(ml_fail("The out-of-bag error is the share of rows the out-of-bag vote gets wrong -- as a decimal, like 0.5."))
  ml_pass("Right. The forest calls P kudzu (2 votes to 1) even though tree 3 disagrees -- many slightly different trees voting is steadier than any one tree. And out-of-bag error is a free check: each tree is graded only on rows it never trained on, so it works like a test set you didn't have to set aside.")
}

ML_SPECS$forest <- list(
  mode = "toggle", candidates = ML_FOREST_LEAVES, toggle_radius = 0.05,
  plot_width = 700, plot_height = 330,
  tables = list(
    list(caption = "Votes (1 = kudzu, 0 = not kudzu)", data = data.frame(
      pixel = c("P (summer 0.75, winter 0.40)", "Q (summer 0.85, winter 0.60)"),
      `tree 1` = NA, `tree 2` = NA, `tree 3` = NA, `forest says` = NA, check.names = FALSE
    )),
    list(caption = "Out-of-bag check: each tree's prediction for rows it did NOT train on", data = data.frame(
      row = c("A", "B", "C", "D", "Out-of-bag error (share wrong)"),
      `really kudzu?` = c("1", "0", "1", "0", ""),
      `tree 1` = c("(trained on it)", "0", "(trained on it)", "0", ""),
      `tree 2` = c("1", "(trained on it)", "(trained on it)", "0", ""),
      `tree 3` = c("1", "0", "0", "(trained on it)", ""),
      `out-of-bag vote` = c(NA, NA, NA, NA, ""),
      `right? (1 = yes)` = c(NA, NA, NA, NA, NA),
      check.names = FALSE, stringsAsFactors = FALSE
    ))
  ),
  render = ml_forest_render,
  check = ml_forest_check
)

# --- Module 9 visuals ------------------------------------------------------
ml_viz_checkerboard <- function() {
  set.seed(9)
  d <- expand.grid(i = 1:6, j = 1:6)
  d$a <- (d$i - 0.5) / 6 + runif(36, -0.03, 0.03)
  d$b <- (d$j - 0.5) / 6 + runif(36, -0.03, 0.03)
  d$class <- ml_class_label(as.numeric(xor(d$a > 0.5, d$b > 0.5)))
  ggplot(d, aes(a, b, color = class, shape = class)) +
    geom_vline(xintercept = 0.5, linetype = "dashed") +
    geom_hline(yintercept = 0.5, linetype = "dashed") +
    geom_point(size = 3) +
    scale_color_manual(values = c(Kudzu = ML_KUDZU, `Not kudzu` = ML_NOT)) +
    coord_fixed() +
    labs(title = "When the best first move looks useless", subtitle = "Either dashed split alone leaves each side half and half -- no improvement,\nso a tree may not pick it. Both splits together are perfect.", x = "feature 1", y = "feature 2", color = NULL, shape = NULL) +
    ml_theme()
}

ml_viz_boosting <- function() {
  set.seed(2)
  x <- seq(0, 10, length.out = 40)
  y <- 2 + sin(x / 1.5) * 3 + rnorm(40, 0, 0.4)
  stump <- function(x, r) {
    cuts <- sort(unique(x))[-1]
    sse <- sapply(cuts, function(cc) sum((r[x < cc] - mean(r[x < cc]))^2) + sum((r[x >= cc] - mean(r[x >= cc]))^2))
    cc <- cuts[which.min(sse)]
    ifelse(x < cc, mean(r[x < cc]), mean(r[x >= cc]))
  }
  pred <- rep(mean(y), 40)
  out <- list()
  for (k in 1:12) {
    pred <- pred + 0.7 * stump(x, y - pred)
    if (k %in% c(1, 3, 12)) out[[length(out) + 1]] <- data.frame(x = x, y = y, pred = pred, stage = sprintf("After %d small tree%s", k, if (k > 1) "s" else ""))
  }
  d <- do.call(rbind, out)
  d$stage <- factor(d$stage, levels = unique(d$stage))
  ggplot(d, aes(x, y)) +
    geom_point(color = ML_SOFT, size = 1.5) +
    geom_step(aes(y = pred), color = ML_DATA, linewidth = 1) +
    facet_wrap(~stage) +
    labs(title = "Boosting: each new tree fixes what's still wrong", subtitle = "Tree 2 is fit to tree 1's leftover misses, tree 3 to what's left after that, and so on.", x = "input", y = "outcome") +
    ml_theme()
}

ml_viz_importance <- function() {
  d <- data.frame(variable = c("summer greenness", "winter greenness", "elevation", "distance to road", "slope"), drop = c(0.21, 0.18, 0.04, 0.03, 0.01))
  ggplot(d, aes(drop, reorder(variable, drop))) +
    geom_col(fill = ML_DATA, width = 0.6) +
    labs(title = "Variable importance by shuffling", subtitle = "Shuffle one column so it's useless, and see how much accuracy drops.\nA big drop means the model leaned on that column.", x = "drop in accuracy when this column is shuffled", y = NULL) +
    ml_theme()
}

ml_viz_shap <- function() {
  steps <- data.frame(term = c("average pixel", "summer greenness = 0.85", "winter greenness = 0.20", "elevation = 120 m", "distance to road = 40 m", "this pixel"),
                      change = c(0.30, 0.32, 0.25, -0.05, 0.06, NA))
  steps$end <- cumsum(ifelse(is.na(steps$change), 0, steps$change))
  steps$start <- c(0, head(steps$end, -1))
  steps$start[1] <- 0
  steps$end[nrow(steps)] <- steps$end[nrow(steps) - 1]
  steps$start[nrow(steps)] <- 0
  steps$kind <- c("base", ifelse(steps$change[2:5] > 0, "pushes toward kudzu", "pushes away"), "total")
  steps$pos <- seq_len(nrow(steps))
  ggplot(steps) +
    geom_rect(aes(xmin = start, xmax = end, ymin = pos - 0.35, ymax = pos + 0.35, fill = kind)) +
    scale_y_reverse(breaks = steps$pos, labels = steps$term) +
    scale_fill_manual(values = c(base = ML_HAZE_DARK, `pushes toward kudzu` = ML_KUDZU, `pushes away` = ML_NOT, total = ML_MARK)) +
    labs(title = "SHAP: why the model scored one pixel the way it did", subtitle = "Start from the average prediction, then each variable pushes it up or down. Illustrative numbers.", x = "predicted chance of kudzu", y = NULL, fill = NULL) +
    ml_theme()
}

# The forest exercise's three trees with nothing selected, for Module 9's
# "How it works" picture.
ml_viz_forest_trees <- function() {
  ml_forest_render(list(selected = integer(0))) +
    labs(subtitle = "The three trees used in this topic. Follow yes or no at each question.")
}

# --- Module 9 "Try it together" steps (guided_steps_ui()) -------------------
# Trees: two candidate splits of 12 pixels, given in the prompts. Split A
# leaves 1 mistake, split B 4. The exercise has its own 10 pixels.
ML_GUIDED$tree <- list(
  list(type = "number", answer = 1,
       prompt = "**Split A**, at summer greenness 0.6. Left of it: **1 kudzu, 6 not kudzu**. How many mistakes on the left side?",
       hint = "The left side predicts whichever it has more of (not kudzu). Every kudzu pixel there is a mistake.",
       success = "Right: 1. The left side says \"not kudzu\", so its 1 kudzu pixel is a mistake."),
  list(type = "number", answer = 1,
       prompt = "Right of split A: **5 kudzu, 0 not kudzu**. What's split A's **total** mistakes, both sides together?",
       hint = "The right side has no mistakes. Add that to the left side's 1.",
       success = "Right: 1 + 0 = 1."),
  list(type = "number", answer = 4,
       prompt = "**Split B**, at winter greenness 0.4. Below it: **5 kudzu, 3 not kudzu**. Above it: **1 kudzu, 3 not kudzu**. What's split B's total mistakes?",
       hint = "On each side, the mistakes are the smaller of the two counts: 3 below, and 1 above.",
       success = "Right: 3 + 1 = 4."),
  list(type = "choice", answer = "a", choices = c("Split A" = "a", "Split B" = "b"),
       prompt = "Which split would a decision tree choose first?",
       hint = "It picks the split with the fewest mistakes.",
       success = "Right: A leaves fewer mistakes. The tree tries every possible split like this and keeps the best one.")
)

# Forest: pixel S (summer 0.55, winter 0.25) through the exercise's three
# trees votes 0, 1, 1 (P in the exercise votes 1, 1, 0).
ML_GUIDED$forest <- list(
  list(type = "number", answer = 0,
       prompt = "Pixel **S** has summer greenness **0.55** and winter greenness **0.25**. Trace it down **tree 1**. What's its vote (1 = kudzu, 0 = not kudzu)?",
       hint = "Tree 1 asks: Summer > 0.6? S's summer is 0.55.",
       success = "Right: 0.55 isn't above 0.6, so S goes \"no\" and lands in Not kudzu."),
  list(type = "number", answer = 1,
       prompt = "Now **tree 2**. What's its vote?",
       hint = "Tree 2 asks Winter < 0.5? first (0.25: yes), then Summer > 0.5? (0.55: yes).",
       success = "Right: yes, then yes, which lands in Kudzu."),
  list(type = "number", answer = 1,
       prompt = "Now **tree 3**. What's its vote?",
       hint = "Tree 3 asks Summer > 0.8? first (no), then Winter < 0.3? (0.25: yes).",
       success = "Right: no, then yes, which lands in Kudzu."),
  list(type = "choice", answer = "kudzu", choices = c("Kudzu" = "kudzu", "Not kudzu" = "not"),
       prompt = "What does the **forest** say about S?",
       hint = "The votes were 0, 1 and 1. The forest goes with the majority.",
       success = "Right: 2 votes to 1 for kudzu."),
  list(type = "choice", answer = "wrong", choices = c("Right" = "right", "Wrong" = "wrong"),
       prompt = "Out-of-bag check: training row **H** is really kudzu. Trees 2 and 3 trained on it; tree 1 says **0**. Is H's out-of-bag vote right or wrong?",
       hint = "Only tree 1 didn't train on H, so tree 1's vote is the out-of-bag vote. Compare it with the truth.",
       success = "Right: tree 1 says 0, but H is really kudzu, so it's wrong."),
  list(type = "number", answer = 0.4, tol = 0.01,
       prompt = "Out of 5 training rows, the out-of-bag vote got **2** wrong. What's the **out-of-bag error**, as a decimal?",
       hint = "The share wrong: 2 out of 5.",
       success = "Right: 2 / 5 = 0.4.")
)

# Boosting: real values 5, 9 and 13.
ML_GUIDED$boosting <- list(
  list(type = "number", answer = -4,
       prompt = "Three sites really have values **5, 9 and 13**. The first tree predicts the average, **9**, for all three. What's the leftover miss for the first site (real minus predicted)?",
       hint = "5 - 9.",
       success = "Right: -4. The leftovers for the three sites are -4, 0 and 4."),
  list(type = "number", answer = 6,
       prompt = "The second tree is fit to those leftovers, and predicts **-3, 0 and 3**. Add it to the first tree. What's the new prediction for the first site?",
       hint = "The first tree's 9, plus the second tree's -3.",
       success = "Right: 9 + (-3) = 6. Closer to the real 5 than 9 was."),
  list(type = "number", answer = -1,
       prompt = "What's the first site's leftover miss **now**?",
       hint = "Real minus the new prediction: 5 - 6.",
       success = "Right: -1. The next tree would be fit to leftovers of -1, 0 and 1."),
  list(type = "choice", answer = "boost", choices = c("Boosting" = "boost", "A random forest" = "forest"),
       prompt = "Which method builds its trees one after another like this, each fixing what's still wrong?",
       hint = "In the other method, each tree is grown on its own and they vote.",
       success = "Right: boosting. A forest's trees are independent and vote; boosting's trees form a chain.")
)

# Importance and SHAP.
ML_GUIDED$importance <- list(
  list(type = "number", answer = 0.15, tol = 0.005,
       prompt = "A model is right **0.85** of the time. Shuffle the **elevation** column, and it drops to **0.70**. How much did accuracy drop?",
       hint = "0.85 - 0.70.",
       success = "Right: 0.15."),
  list(type = "number", answer = 0.01, tol = 0.005,
       prompt = "Shuffle the **wind** column instead, and accuracy is **0.84**. How much did it drop?",
       hint = "0.85 - 0.84.",
       success = "Right: 0.01, almost nothing."),
  list(type = "choice", answer = "elevation", choices = c("Elevation" = "elevation", "Wind" = "wind"),
       prompt = "Which column does the model lean on more?",
       hint = "Which one hurt accuracy more when it was made useless?",
       success = "Right: elevation. Shuffling it cost much more accuracy."),
  list(type = "number", answer = 0.5, tol = 0.005,
       prompt = "SHAP for one pixel: the average prediction is **0.40**. Summer greenness pushes it **up 0.20**, and elevation pushes it **down 0.10**. What's this pixel's prediction?",
       hint = "Start at 0.40, add 0.20, take away 0.10.",
       success = "Right: 0.40 + 0.20 - 0.10 = 0.50."),
  list(type = "choice", answer = "no", choices = c("Yes" = "yes", "No" = "no"),
       prompt = "Does elevation's high importance show that elevation **causes** the outcome?",
       hint = "Importance measures what the model uses to predict. Is that the same as what causes what?",
       success = "Right: importance is not cause. Elevation might go along with something else that matters.")
)

# When to use a tree model: a case that needs predictions beyond the data.
ML_GUIDED$when9 <- list(
  list(type = "choice", answer = "no", choices = c("Yes" = "yes", "No: the coming winters are warmer" = "no"),
       prompt = "**Case:** a team has 40 years of winter temperatures and the date each lake's ice melted. They want to predict ice-melt dates for future winters, which are expected to be warmer than any on record. Are those future winters inside the range of the training data?",
       hint = "Compare the future winters with the warmest winter in the 40 years.",
       success = "Right: they're warmer than anything the model will have seen."),
  list(type = "choice", answer = "same", choices = c("About the same date as for the warmest winters it saw" = "same", "An even earlier date, extending the trend" = "extend"),
       prompt = "For a winter warmer than any it trained on, what will a random forest predict?",
       hint = "Each leaf predicts an average of training rows. Can an average go past the most extreme value?",
       success = "Right: it stops at what it has seen, so it can't predict an even earlier melt."),
  list(type = "choice", answer = "not_forest", choices = c("A random forest" = "forest", "Not a forest: a model that can extend a steady trend, like a linear model" = "not_forest"),
       prompt = "So which fits this case better?",
       hint = "The whole point is predicting beyond the record.",
       success = "Right. Trees can't extrapolate. If the trend is steady, a linear model can extend it (with care, since no model has seen those winters either).")
)

# ===========================================================================
# Module 10: neural networks -- how they learn
# ===========================================================================

ML_NN_NODES <- data.frame(
  name = c("I1", "I2", "H1", "H2", "H3", "O"),
  x = c(0, 0, 1.6, 1.6, 1.6, 3.2),
  y = c(2.5, 0.5, 3, 1.5, 0, 1.5)
)
ML_NN_EDGES <- data.frame(
  from = c("I1", "I2", "I1", "I2", "I1", "I2", "H1", "H2", "H3"),
  to = c("H1", "H1", "H2", "H2", "H3", "H3", "O", "O", "O"),
  w = c(0.5, 1, -1, 0.5, 1, -1, 1, 2, 1.5)
)
ML_NN_INPUT <- c(I1 = 2, I2 = 1)
ML_NN_SUMS <- c(H1 = 0.5 * 2 + 1 * 1, H2 = -1 * 2 + 0.5 * 1, H3 = 1 * 2 - 1 * 1)
ML_NN_RELU <- pmax(ML_NN_SUMS, 0)
ML_NN_OUT <- sum(c(1, 2, 1.5) * ML_NN_RELU)
ML_NN_OUT_LINEAR <- sum(c(1, 2, 1.5) * ML_NN_SUMS)
ML_NN_CANDIDATES <- data.frame(x = 1.6, y = c(3, 1.5, 0), label = c("H1", "H2", "H3"))

ml_nn_render <- function(st) {
  n <- ML_NN_NODES
  e <- ML_NN_EDGES
  e$x <- n$x[match(e$from, n$name)]
  e$y <- n$y[match(e$from, n$name)]
  e$xend <- n$x[match(e$to, n$name)]
  e$yend <- n$y[match(e$to, n$name)]
  frac <- ifelse(substr(e$from, 1, 1) == "I", 0.72, 0.35)
  e$lx <- e$x + frac * (e$xend - e$x)
  e$ly <- e$y + frac * (e$yend - e$y)
  t1 <- st$tables[[1]]
  out_val <- st$tables[[2]][1, 2]
  fmt <- function(v) ifelse(is.na(v), "?", format(round(v, 2)))
  n$label <- c(sprintf("I1 = %d", ML_NN_INPUT[1]), sprintf("I2 = %d", ML_NN_INPUT[2]),
               sprintf("H1\n= %s", fmt(t1[1, 3])), sprintf("H2\n= %s", fmt(t1[2, 3])), sprintf("H3\n= %s", fmt(t1[3, 3])),
               sprintf("Output\n= %s", fmt(out_val)))
  n$off <- n$name %in% ML_NN_CANDIDATES$label[st$selected]
  ggplot() +
    geom_segment(data = e, aes(x = x, y = y, xend = xend, yend = yend), color = ML_SOFT, arrow = arrow(length = unit(0.18, "cm"))) +
    geom_label(data = e, aes(x = lx, y = ly, label = paste0("w = ", w)), size = 3.2, color = ML_DATA, fill = "white", linewidth = 0, label.padding = unit(0.12, "lines")) +
    geom_point(data = n, aes(x, y, fill = off), shape = 21, size = 22, color = "black") +
    geom_text(data = n, aes(x, y, label = label), size = 3.5) +
    scale_fill_manual(values = c(`TRUE` = "#bbbbbb", `FALSE` = "white"), guide = "none") +
    annotate("text", x = c(0, 1.6, 3.2), y = 3.75, label = c("Inputs", "Hidden layer (ReLU)", "Output"), fontface = "bold", size = 4) +
    coord_cartesian(xlim = c(-0.5, 3.7), ylim = c(-0.5, 3.95)) +
    labs(subtitle = "Click the hidden node(s) that ReLU switches off (they turn gray). Node values fill in from your table.") +
    ml_blank_theme()
}

ml_nn_check <- function(st) {
  t1 <- st$tables[[1]]
  t2 <- st$tables[[2]]
  if (anyNA(t1[, 2:3]) || anyNA(t2[, 2])) return(ml_fail("Fill in every empty cell in both tables first."))
  bad <- ml_rows_off(t1[, 2], ML_NN_SUMS, 0.01)
  if (length(bad) > 0) {
    return(ml_fail(sprintf("Check the weighted sum for %s: multiply each input by the weight on its arrow into that node, then add. Watch the negative weights.", paste(names(ML_NN_SUMS)[bad], collapse = ", "))))
  }
  bad <- ml_rows_off(t1[, 3], ML_NN_RELU, 0.01)
  if (length(bad) > 0) return(ml_fail(sprintf("Check 'after ReLU' for %s: ReLU keeps a positive number as it is and turns a negative number into 0.", paste(names(ML_NN_RELU)[bad], collapse = ", "))))
  if (abs(t2[1, 2] - ML_NN_OUT) > 0.01) return(ml_fail("Check the output: multiply each hidden node's after-ReLU value by its weight into the output, then add."))
  if (abs(t2[2, 2] - ML_NN_OUT_LINEAR) > 0.01) return(ml_fail("Check the no-ReLU output: same calculation, but use the weighted sums (including the negative one) instead of the after-ReLU values."))
  if (!setequal(ML_NN_CANDIDATES$label[st$selected], names(ML_NN_RELU)[ML_NN_RELU == 0 & ML_NN_SUMS != 0])) {
    return(ml_fail("Your numbers are right. On the diagram, select exactly the hidden node(s) that ReLU switched off -- the ones whose weighted sum was negative."))
  }
  ml_pass(sprintf(
    "Exactly. With ReLU the output is %.1f; without it, %.1f. Here's the surprise: without ReLU, this whole network simplifies to output = 0 %s I1 + 0.5 %s I2 -- just a straight-line model like Module 8's, no matter how many nodes you add. ReLU switching nodes off is what lets a network bend.",
    ML_NN_OUT, ML_NN_OUT_LINEAR, ML_TIMES, ML_TIMES
  ))
}

ML_SPECS$forward_pass <- list(
  mode = "toggle", candidates = ML_NN_CANDIDATES, toggle_radius = 0.09,
  plot_width = 640, plot_height = 430,
  tables = list(
    list(caption = "Hidden layer", data = data.frame(
      node = c("H1", "H2", "H3"), `weighted sum (I1 x weight + I2 x weight)` = NA, `after ReLU` = NA, check.names = FALSE
    )),
    list(caption = "Output", data = data.frame(
      quantity = c("Output (use the after-ReLU values)", "Output if there were no ReLU (use the weighted sums)"), value = NA
    ))
  ),
  render = ml_nn_render,
  check = ml_nn_check
)

# --- gradient descent -------------------------------------------------------
ml_gd_error <- function(w) (w - 3)^2 + 1
ml_gd_run <- function(rate, steps) {
  w <- 0
  rows <- list()
  for (s in seq_len(steps)) {
    slope <- 2 * (w - 3)
    change <- rate * slope
    rows[[s]] <- c(w, slope, change, w - change)
    w <- w - change
  }
  do.call(rbind, rows)
}
ML_GD_SMALL <- ml_gd_run(0.25, 4)
ML_GD_BIG <- ml_gd_run(1.1, 2)

ml_gd_render <- function(st) {
  curve <- data.frame(w = seq(-2, 8, length.out = 300))
  curve$err <- ml_gd_error(curve$w)
  g <- ggplot(curve, aes(w, err)) + geom_line(linewidth = 1.8, color = ML_HAZE_DARK)
  if (nrow(st$points) > 0) {
    g <- g + geom_vline(xintercept = st$points$x[1], linetype = "dotted", color = ML_MARK, linewidth = 1.3) +
      annotate("label", x = st$points$x[1], y = 24, label = "your guess", fill = ML_MARK, color = ML_DATA2, size = 3.5)
  }
  add_path <- function(g, ws, color) {
    ws <- c(0, ws)
    ws <- ws[!is.na(ws)]
    if (length(ws) < 2) return(g)
    d <- data.frame(w = ws, err = ml_gd_error(ws))
    g + geom_path(data = d, color = color, arrow = arrow(length = unit(0.2, "cm")), linewidth = 0.8) + geom_point(data = d, color = color, size = 2.5)
  }
  if (length(st$tables) > 0 && isTRUE(st$locked)) {
    g <- add_path(g, st$tables[[1]][, 5], ML_DATA)
    g <- add_path(g, st$tables[[2]][, 5], ML_DATA2)
  }
  g + coord_cartesian(xlim = c(-2, 8), ylim = c(0, 27)) +
    labs(x = "weight", y = "error", subtitle = if (isTRUE(st$locked)) "Teal: step size 0.25. Dark: step size 1.1. Points appear as you fill in the new weights." else "Click where you think the weight will be after 4 steps, then lock it in.") +
    ml_theme()
}

ml_gd_check <- function(st) {
  # Table columns: 1 step, 2 weight now, 3 slope, 4 change, 5 new weight.
  # ML_GD_SMALL/BIG columns: 1 weight, 2 slope, 3 change, 4 new weight.
  a <- st$tables[[1]][, 2:5, drop = FALSE]
  b <- st$tables[[2]][, 2:5, drop = FALSE]
  guess <- if (nrow(st$points) > 0) st$points$x[1] else NULL
  summary <- if (is.null(guess)) NULL else sprintf("Student's locked-in guess for the weight after 4 steps: %.2f", guess)
  if (anyNA(a[2:4, 1]) || anyNA(a[, 2:4]) || anyNA(b[2, 1]) || anyNA(b[, 2:4])) return(ml_fail("Fill in every empty cell in both tables.", summary))
  tol <- function(v) 0.01 + 0.01 * abs(v)
  for (s in 1:4) {
    if (s > 1 && abs(a[s, 1] - ML_GD_SMALL[s, 1]) > tol(ML_GD_SMALL[s, 1])) return(ml_fail(sprintf("Step %d of the first table: the weight at the start of a step is the new weight from the step before.", s), summary))
    if (abs(a[s, 2] - ML_GD_SMALL[s, 2]) > tol(ML_GD_SMALL[s, 2])) return(ml_fail(sprintf("Step %d of the first table: check the slope, 2 %s (weight - 3). It's negative while the weight is below 3.", s, ML_TIMES), summary))
    if (abs(a[s, 3] - ML_GD_SMALL[s, 3]) > tol(ML_GD_SMALL[s, 3])) return(ml_fail(sprintf("Step %d of the first table: the change is the step size (0.25) %s the slope.", s, ML_TIMES), summary))
    if (abs(a[s, 4] - ML_GD_SMALL[s, 4]) > tol(ML_GD_SMALL[s, 4])) return(ml_fail(sprintf("Step %d of the first table: new weight = weight - change. Subtracting a negative change moves the weight up.", s), summary))
  }
  for (s in 1:2) {
    if (s > 1 && abs(b[s, 1] - ML_GD_BIG[s, 1]) > tol(ML_GD_BIG[s, 1])) return(ml_fail("Second table, step 2: start from the new weight you got in step 1.", summary))
    if (any(abs(b[s, 2:4] - ML_GD_BIG[s, 2:4]) > tol(ML_GD_BIG[s, 2:4]))) return(ml_fail(sprintf("Second table, step %d: same three calculations as before, with a step size of 1.1.", s), summary))
  }
  ml_pass(sprintf(
    "Right. With a step size of 0.25 the weight creeps toward the bottom of the bowl (3): %.2f after 4 steps%s. With 1.1 it jumps clear past the bottom to %.1f, then even farther the other way to %.2f -- too big a step, and training bounces around or blows up instead of settling.",
    ML_GD_SMALL[4, 4], if (!is.null(guess)) sprintf(" (you guessed %.2f)", guess) else "", ML_GD_BIG[1, 4], ML_GD_BIG[2, 4]
  ), summary)
}

ML_SPECS$gradient <- list(
  mode = "points", max_points = 1, lock = TRUE,
  lock_check = function(st) if (nrow(st$points) == 0) "Click on the plot first: where do you think the weight will be after 4 steps?" else NULL,
  locked_message = "Locked in. Now work through the two tables -- your steps will appear on the plot as you go.",
  plot_width = 600, plot_height = 380,
  tables = list(
    list(caption = "Step size 0.25 (start at weight 0)", data = data.frame(
      step = 1:4, `weight now` = c(0, NA, NA, NA), `slope = 2 x (weight - 3)` = NA, `change = 0.25 x slope` = NA, `new weight = weight - change` = NA, check.names = FALSE
    )),
    list(caption = "Step size 1.1 (start at weight 0)", data = data.frame(
      step = 1:2, `weight now` = c(0, NA), `slope = 2 x (weight - 3)` = NA, `change = 1.1 x slope` = NA, `new weight = weight - change` = NA, check.names = FALSE
    ))
  ),
  render = ml_gd_render,
  check = ml_gd_check
)

# --- the climbing car (interactive visual, not graded) ---------------------
ml_mountain_f <- function(x) 7 * exp(-(x - 8)^2 / 12) + 0.9 * sin(2.6 * x) + 0.15 * x

ml_mountain_climb <- function(x0, step) {
  x <- x0
  path <- x
  for (i in 1:500) {
    cand <- c(x - step, x + step)
    cand <- cand[cand >= 0 & cand <= 12]
    best <- cand[which.max(ml_mountain_f(cand))]
    if (ml_mountain_f(best) <= ml_mountain_f(x)) break
    x <- best
    path <- c(path, x)
  }
  path
}

ml_mountain_plot <- function(start, step, restarts) {
  xs <- seq(0, 12, length.out = 600)
  top <- xs[which.max(ml_mountain_f(xs))]
  starts <- if (isTRUE(restarts)) c(start, 1.5, 4.5, 7, 10.5, 11.8) else start
  runs <- lapply(starts, function(s) ml_mountain_climb(s, step))
  finals <- sapply(runs, function(p) tail(p, 1))
  best_run <- which.max(ml_mountain_f(finals))
  path <- runs[[if (isTRUE(restarts)) best_run else 1]]
  final <- tail(path, 1)
  stuck <- ml_mountain_f(top) - ml_mountain_f(final) > 0.3
  g <- ggplot(data.frame(x = xs, y = ml_mountain_f(xs)), aes(x, y)) +
    geom_area(fill = ML_MIST) +
    geom_line(linewidth = 1)
  if (isTRUE(restarts)) {
    g <- g + geom_point(data = data.frame(x = finals, y = ml_mountain_f(finals)), shape = 1, size = 3.5, color = ML_DATA2)
  }
  g + geom_point(data = data.frame(x = path, y = ml_mountain_f(path)), color = ML_DATA, size = 1.5) +
    annotate("point", x = top, y = ml_mountain_f(top), shape = 24, size = 4, fill = ML_MARK) +
    annotate("point", x = final, y = ml_mountain_f(final), shape = 22, size = 6, fill = ML_DATA2) +
    annotate("label", x = final, y = ml_mountain_f(final) + 1.1, label = "car", size = 3.6) +
    labs(
      title = if (stuck) "The car stopped on a side hill" else "The car reached the top",
      subtitle = sprintf(
        "Each move: look one step left and one step right, and drive to whichever is higher. Stop when neither is higher.\n%s",
        if (isTRUE(restarts)) "Open circles: where each of the 6 starting spots ended up. The car shown is the best of them." else "Orange triangle: the true top."
      ),
      x = "position (a model's settings)", y = "height (how good the model is)"
    ) +
    coord_cartesian(ylim = c(0, 11)) +
    ml_theme()
}

ml_mountain_server <- function(input, output) {
  output$ml_mountain_plot <- shiny::renderPlot({
    ml_fit_labels(ml_mountain_plot(input$ml_mountain_start, input$ml_mountain_step, input$ml_mountain_restarts), 640)
  }, width = 640, height = 380)
}

ml_viz_relu <- function() {
  d <- data.frame(x = seq(-3, 3, length.out = 200))
  d$y <- pmax(d$x, 0)
  ggplot(d, aes(x, y)) +
    geom_line(linewidth = 1.3, color = ML_DATA) +
    labs(title = "ReLU: the bend between layers", subtitle = "Negative in, 0 out. Positive in, unchanged out.", x = "weighted sum going into a node", y = "what the node passes on") +
    ml_theme()
}

# show_stop = FALSE leaves off the "stop here" line, so students can find the
# lowest validation point themselves (Module 10's "Try it together").
ml_viz_training_curves <- function(show_stop = TRUE) {
  ep <- 1:60
  d <- rbind(
    data.frame(epoch = ep, error = 8 * exp(-ep / 12) + 0.4, set = "training data"),
    # The linear term is steep enough that validation error really is lowest
    # at epoch 22, where the dashed "stop here" line is drawn.
    data.frame(epoch = ep, error = 8 * exp(-ep / 12) + 1 + 0.11 * pmax(ep - 22, 0) + 0.001 * pmax(ep - 22, 0)^2, set = "validation data")
  )
  g <- ggplot(d, aes(epoch, error, color = set)) +
    geom_line(linewidth = 1.2)
  if (show_stop) {
    g <- g + geom_vline(xintercept = 22, linetype = "dashed") +
      annotate("text", x = 23, y = 7, label = "stop here:\nvalidation error\nis lowest", hjust = 0, size = 3.6)
  }
  g + scale_color_manual(values = c(`training data` = ML_DATA, `validation data` = ML_DATA2)) +
    scale_x_continuous(breaks = seq(0, 60, 10)) +
    labs(title = "Training curves", subtitle = if (show_stop) "Error on the training data keeps falling. Error on held-out validation data turns back up\nonce the network starts memorizing." else "Teal: error on the training data. Dark: error on held-out validation data.", x = "training rounds (epochs)", y = "error", color = NULL) +
    ml_theme()
}

# ===========================================================================
# Module 11: neural networks for images
# ===========================================================================

ML_SEPIA_W <- matrix(c(0.393, 0.769, 0.189, 0.349, 0.686, 0.168, 0.272, 0.534, 0.131), nrow = 3, byrow = TRUE)
ml_sepia_raw <- function(rgb) as.vector(ML_SEPIA_W %*% rgb)
ml_sepia <- function(rgb) pmin(round(ml_sepia_raw(rgb)), 255)

ML_PICTURE <- local({
  pal <- list(
    sky = c(135, 206, 235), sun = c(255, 215, 0), cloud = c(245, 245, 245), cloud2 = c(225, 225, 225),
    haze = c(170, 170, 170), tree = c(34, 85, 34), grass = c(80, 160, 60), red = c(200, 30, 40),
    rock = c(128, 128, 128), purple = c(120, 60, 170), soil = c(110, 80, 50)
  )
  layout <- c("sky", "sky", "sun", "sky",
              "cloud", "sky", "haze", "cloud2",
              "tree", "grass", "red", "grass",
              "rock", "grass", "purple", "soil")
  d <- data.frame(row = rep(1:4, each = 4), col = rep(1:4, 4), name = layout)
  rgbm <- t(sapply(layout, function(n) pal[[n]]))
  d$R <- rgbm[, 1]
  d$G <- rgbm[, 2]
  d$B <- rgbm[, 3]
  raw <- t(apply(rgbm, 1, ml_sepia_raw))
  d$sR <- pmin(round(raw[, 1]), 255)
  d$sG <- pmin(round(raw[, 2]), 255)
  d$sB <- pmin(round(raw[, 3]), 255)
  d$caps <- raw[, 1] > 255
  d$x <- d$col
  d$y <- 5 - d$row
  rownames(d) <- NULL
  d
})
ML_SEPIA_TABLE_CELLS <- c(11, 10, 5)
ML_SEPIA_CANDIDATES <- data.frame(x = ML_PICTURE$x, y = ML_PICTURE$y, label = sprintf("row %d, column %d", ML_PICTURE$row, ML_PICTURE$col))

ml_sepia_render <- function(st) {
  d <- ML_PICTURE
  d$orig <- grDevices::rgb(d$R, d$G, d$B, maxColorValue = 255)
  s <- d
  s$x <- s$x + 5
  s$fill <- "#e6e6e6"
  s$txt <- "?"
  m <- st$tables[[1]]
  for (k in seq_along(ML_SEPIA_TABLE_CELLS)) {
    v <- m[k, 5:7]
    if (!anyNA(v) && all(v >= 0 & v <= 255)) {
      s$fill[ML_SEPIA_TABLE_CELLS[k]] <- grDevices::rgb(v[1], v[2], v[3], maxColorValue = 255)
      s$txt[ML_SEPIA_TABLE_CELLS[k]] <- ""
    }
  }
  if (isTRUE(st$passed)) {
    s$fill <- grDevices::rgb(d$sR, d$sG, d$sB, maxColorValue = 255)
    s$txt <- ""
  }
  picked <- d[st$selected, , drop = FALSE]
  ggplot() +
    geom_tile(data = d, aes(x, y), fill = d$orig, color = "white", width = 0.95, height = 0.95) +
    geom_tile(data = s, aes(x, y), fill = s$fill, color = "white", width = 0.95, height = 0.95) +
    geom_text(data = s, aes(x, y, label = txt), color = ML_SOFT, size = 5) +
    geom_tile(data = picked, aes(x, y), fill = NA, color = "black", linewidth = 1.6, width = 0.88, height = 0.88) +
    geom_text(data = picked, aes(x, y), label = "cap", fontface = "bold", size = 3.6) +
    annotate("text", x = c(2.5, 7.5), y = 4.85, label = c("Original", "Your sepia"), fontface = "bold", size = 4.3) +
    annotate("text", x = 0.3, y = 4:1, label = paste("row", 1:4), size = 3.2, hjust = 1) +
    annotate("text", x = 1:4, y = 0.3, label = paste("col", 1:4), size = 3.2) +
    coord_fixed(xlim = c(-0.6, 9.6), ylim = c(0, 5.1)) +
    labs(subtitle = "Click every pixel in the original whose new red value would go over 255 (click again to unselect).") +
    ml_blank_theme()
}

ml_sepia_check <- function(st) {
  m <- st$tables[[1]]
  if (anyNA(m[, 5:7])) return(ml_fail("Fill in all nine new color values first (rounded to whole numbers)."))
  target <- as.matrix(ML_PICTURE[ML_SEPIA_TABLE_CELLS, c("sR", "sG", "sB")])
  for (k in seq_along(ML_SEPIA_TABLE_CELLS)) {
    off <- which(abs(m[k, 5:7] - target[k, ]) > 1)
    if (length(off) > 0) {
      over <- any(m[k, 5:7] > 255)
      return(ml_fail(if (over) {
        "Colors can't go above 255: any value the recipe pushes over 255 is capped at 255."
      } else {
        sprintf("Check the %s row (new %s). Each new value is the three original values, each times its weight, added up.", c("red flower", "grass", "cloud")[k], paste(c("R", "G", "B")[off], collapse = " and "))
      }))
    }
  }
  correct <- which(ML_PICTURE$caps)
  missing <- setdiff(correct, st$selected)
  extra <- setdiff(st$selected, correct)
  if (length(missing) > 0 || length(extra) > 0) {
    return(ml_fail(sprintf(
      "Your table is right. On the picture, %s. A color only goes over when 0.393 %s R + 0.769 %s G + 0.189 %s B is more than 255 -- green counts most, so check any pale or bright pixel you're unsure of.",
      paste(c(if (length(missing) > 0) sprintf("%d pixel%s that go%s over %s not selected", length(missing), if (length(missing) > 1) "s" else "", if (length(missing) > 1) "" else "es", if (length(missing) > 1) "are" else "is"),
              if (length(extra) > 0) sprintf("%d selected pixel%s won't go over", length(extra), if (length(extra) > 1) "s" else "")), collapse = ", and "),
      ML_TIMES, ML_TIMES, ML_TIMES
    )))
  }
  ml_pass("Right -- the whole picture is now sepia. The light gray looks bright but stays under 255, while the sky just barely goes over. Notice what you did: every pixel went through the same small set of weights, with a cap at the end. That's one layer of a neural network, applied to each pixel on its own. A CNN adds the next idea: looking at each pixel's neighbors too.")
}

ML_SPECS$sepia <- list(
  mode = "toggle", candidates = ML_SEPIA_CANDIDATES, toggle_radius = 0.05,
  plot_width = 660, plot_height = 380,
  tables = list(list(
    caption = "New color for three pixels (round to whole numbers; cap at 255)",
    data = data.frame(
      pixel = c("Red flower (row 3, col 3)", "Grass (row 3, col 2)", "Cloud (row 2, col 1)"),
      R = ML_PICTURE$R[ML_SEPIA_TABLE_CELLS], G = ML_PICTURE$G[ML_SEPIA_TABLE_CELLS], B = ML_PICTURE$B[ML_SEPIA_TABLE_CELLS],
      `new R` = NA, `new G` = NA, `new B` = NA, check.names = FALSE
    )
  )),
  render = ml_sepia_render,
  check = ml_sepia_check
)

# --- learn the sepia weights with lm() (an ordinary code exercise) ----------
ML_SEPIA_PAIRS <- local({
  set.seed(11)
  d <- data.frame(R = sample(20:150, 12), G = sample(20:150, 12), B = sample(20:150, 12))
  d$new_R <- round(0.393 * d$R + 0.769 * d$G + 0.189 * d$B)
  d
})

evaluate_learn_sepia_exercise <- function(user_code, result, envir, stage) {
  uses_lm <- grepl("lm\\s*\\(", user_code)
  co <- if (is.numeric(result)) result else NULL
  has <- !is.null(co) && all(c("R", "G", "B") %in% names(co))
  right <- has && isTRUE(all.equal(unname(co[c("R", "G", "B")]), c(0.393, 0.769, 0.189), tolerance = 0.03))
  passed <- uses_lm && right
  msg <- if (passed) {
    sprintf("That's it -- lm() recovered the recipe: about %.3f, %.3f and %.3f, from nothing but before-and-after pixels. Finding weights from examples is exactly what training a network means; a real network just has far more weights.", co["R"], co["G"], co["B"])
  } else if (identical(stage, "error_check")) {
    "That code doesn't run yet. Replace FIXME with a formula: the column you want to predict, then ~, then the columns that predict it, joined with +."
  } else if (!uses_lm) {
    "Fit the model with lm(), then print coef(model)."
  } else if (!is.null(co) && "new_R" %in% names(co)) {
    "new_R is on the right of ~, so it's being used as a predictor. Which column are you trying to predict?"
  } else if (!has) {
    "The model should use all three of R, G and B as predictors."
  } else {
    "Close, but those aren't the recipe's weights yet. Check the formula predicts new_R from R, G and B."
  }
  list(passed = passed, message = msg)
}

# --- the sliding window -----------------------------------------------------
ML_KERNEL_IMG <- matrix(c(10, 10, 10, 90, 90,
                          10, 10, 10, 90, 90,
                          10, 10, 90, 90, 90,
                          10, 90, 90, 90, 90,
                          10, 90, 90, 90, 90), 5, byrow = TRUE)
ML_KERNEL <- matrix(c(-1, 0, 1), 3, 3, byrow = TRUE)
ML_KERNEL_OUT <- local({
  out <- matrix(NA, 3, 3)
  for (i in 1:3) for (j in 1:3) out[i, j] <- sum(ML_KERNEL_IMG[i:(i + 2), j:(j + 2)] * ML_KERNEL)
  out
})
ML_KERNEL_EDGE <- 150
ML_KERNEL_TABLE_CELLS <- rbind(c(1, 2), c(2, 2), c(2, 3), c(3, 3))
ML_KERNEL_CANDIDATES <- data.frame(x = 11 + rep(0:2, 3), y = rep(3:1, each = 3), r = rep(1:3, each = 3), c = rep(1:3, 3))
ML_KERNEL_CANDIDATES$label <- sprintf("output row %d, column %d", ML_KERNEL_CANDIDATES$r, ML_KERNEL_CANDIDATES$c)

ml_kernel_render <- function(st) {
  img <- data.frame(x = rep(1:5, 5) - 0.5, y = rep(5:1, each = 5) - 1, v = as.vector(t(ML_KERNEL_IMG)))
  img$x <- img$x - 0.5
  ker <- data.frame(x = 6.5 + rep(0:2, 3), y = rep(3:1, each = 3), v = as.vector(t(ML_KERNEL)))
  out <- ML_KERNEL_CANDIDATES
  out$v <- NA
  m <- st$tables[[1]]
  for (k in seq_len(nrow(ML_KERNEL_TABLE_CELLS))) {
    idx <- which(out$r == ML_KERNEL_TABLE_CELLS[k, 1] & out$c == ML_KERNEL_TABLE_CELLS[k, 2])
    out$v[idx] <- m[k, 2]
  }
  if (isTRUE(st$passed)) out$v <- as.vector(t(ML_KERNEL_OUT))
  out$txt <- ifelse(is.na(out$v), "?", format(out$v))
  out$fill <- ifelse(is.na(out$v), "#f2f2f2", grDevices::gray(0.1 + 0.85 * pmin(pmax(out$v, 0), 240) / 240))
  out$tcol <- ifelse(!is.na(out$v) & out$v < 120, "white", "black")
  picked <- out[st$selected, , drop = FALSE]
  ggplot() +
    geom_tile(data = img, aes(x, y), fill = grDevices::gray(img$v / 100), color = "white") +
    geom_text(data = img, aes(x, y, label = v), color = ifelse(img$v < 50, "white", "black"), size = 3.6) +
    geom_tile(data = ker, aes(x, y), fill = ML_PALE, color = "white") +
    geom_text(data = ker, aes(x, y, label = v), size = 4.2, color = ML_DATA) +
    geom_tile(data = out, aes(x, y), fill = out$fill, color = "white") +
    geom_text(data = out, aes(x, y, label = txt), color = out$tcol, size = 3.8) +
    geom_tile(data = picked, aes(x, y), fill = NA, color = ML_MARK, linewidth = 1.8, width = 0.9, height = 0.9) +
    annotate("text", x = c(2, 7.5, 12), y = c(4.9, 3.9, 3.9), label = c("Image (5 x 5)", "Window (3 x 3)", "Output (3 x 3)"), fontface = "bold", size = 4) +
    coord_fixed(xlim = c(-0.6, 13.6), ylim = c(-0.6, 5.2)) +
    labs(subtitle = sprintf("Click the output cells you predict will be strong edges (%d or more). Click again to unselect.", ML_KERNEL_EDGE)) +
    ml_blank_theme()
}

ml_kernel_check <- function(st) {
  m <- st$tables[[1]]
  if (anyNA(m[, 2])) return(ml_fail("Fill in all four output values first."))
  target <- ML_KERNEL_OUT[ML_KERNEL_TABLE_CELLS]
  bad <- which(abs(m[, 2] - target) > 0.5)
  if (length(bad) > 0) {
    return(ml_fail(sprintf(
      "Check %s. Output row r, column c uses the 3 x 3 patch of the image whose top-left corner is image row r, column c: multiply each of its 9 numbers by the window number in the same position, then add all 9.",
      paste(sprintf("output row %d, column %d", ML_KERNEL_TABLE_CELLS[bad, 1], ML_KERNEL_TABLE_CELLS[bad, 2]), collapse = " and ")
    )))
  }
  correct <- which(as.vector(t(ML_KERNEL_OUT)) >= ML_KERNEL_EDGE)
  if (!setequal(st$selected, correct)) {
    return(ml_fail(sprintf("Your four values are right. Now check your selected cells: which output cells are %d or more? You may need to work out the other five, or reason about where the window straddles the dark-to-bright boundary.", ML_KERNEL_EDGE)))
  }
  ml_pass("Right. The window gives a big number only where dark pixels sit on its left and bright ones on its right -- along the boundary -- and 0 where everything under it is the same. A CNN learns the numbers in windows like this one, and stacks many of them: early windows find edges, later ones combine edges into shapes, like the outline of a kudzu patch.")
}

ML_SPECS$kernel <- list(
  mode = "toggle", candidates = ML_KERNEL_CANDIDATES, toggle_radius = 0.045,
  plot_width = 700, plot_height = 330,
  tables = list(list(
    caption = "Compute four output cells",
    data = data.frame(`output cell` = sprintf("row %d, column %d", ML_KERNEL_TABLE_CELLS[, 1], ML_KERNEL_TABLE_CELLS[, 2]), value = NA, check.names = FALSE)
  )),
  render = ml_kernel_render,
  check = ml_kernel_check
)

# --- Module 11 visuals -----------------------------------------------------
ml_viz_unet_yolo <- function() {
  set.seed(4)
  g <- expand.grid(x = 1:20, y = 1:14)
  patch1 <- (g$x - 6)^2 / 12 + (g$y - 9)^2 / 8 < 1
  patch2 <- (g$x - 14)^2 / 10 + (g$y - 5)^2 / 6 < 1
  g$kudzu <- patch1 | patch2
  g$base <- ifelse(g$kudzu, "#3a7d2c", sample(c("#a7b98a", "#b9c79c", "#9fae80"), nrow(g), replace = TRUE))
  a <- g
  a$panel <- "U-Net: a label for every pixel"
  a$fill <- ifelse(a$kudzu, ML_MARK, a$base)
  b <- g
  b$panel <- "YOLO: a box around each object"
  b$fill <- b$base
  d <- rbind(a, b)
  boxes <- data.frame(panel = "YOLO: a box around each object", xmin = c(2, 10.5), xmax = c(10, 17.5), ymin = c(6, 2.5), ymax = c(12, 7.5), lab = c("kudzu 0.94", "kudzu 0.88"))
  ggplot(d, aes(x, y)) +
    geom_tile(fill = d$fill) +
    geom_rect(data = boxes, aes(xmin = xmin, xmax = xmax, ymin = ymin, ymax = ymax), inherit.aes = FALSE, fill = NA, color = ML_MARK, linewidth = 1.2) +
    geom_label(data = boxes, aes(x = xmin + 1.8, y = ymax + 0.6, label = lab), inherit.aes = FALSE, size = 3) +
    facet_wrap(~panel) +
    coord_fixed() +
    labs(title = "Same image, two kinds of answer", subtitle = "U-Net outputs a map (good for measuring area). YOLO outputs boxes (good for counting and finding).") +
    ml_blank_theme()
}

ml_viz_diffusion <- function() {
  set.seed(8)
  d <- ML_PICTURE
  steps <- c(1, 0.66, 0.33, 0)
  out <- do.call(rbind, lapply(seq_along(steps), function(k) {
    a <- steps[k]
    noise <- matrix(runif(16 * 3, 0, 255), ncol = 3)
    col <- (1 - a) * cbind(d$R, d$G, d$B) + a * noise
    data.frame(x = d$x, y = d$y, fill = grDevices::rgb(col[, 1], col[, 2], col[, 3], maxColorValue = 255), step = sprintf("step %d", k))
  }))
  ggplot(out, aes(x, y)) +
    geom_tile(fill = out$fill, color = "white") +
    facet_wrap(~step, nrow = 1) +
    coord_fixed() +
    labs(title = "Diffusion models: from noise to a picture", subtitle = "The model is trained to remove a little noise at a time. Start from pure noise, repeat, and a new image appears.") +
    ml_blank_theme()
}

# --- Module 11 "Try it together" steps (guided_steps_ui()) ------------------
# Numbers differ from both the worked examples and the graded exercises.

# A grayscale filter, for the "learn the recipe" steps: gray = 0.299 R +
# 0.587 G + 0.114 B (the usual brightness recipe). Rounded to 1 decimal, so
# lm() recovers the weights to 3 decimals. course.Rmd copies it to globalenv
# as `gray_pairs`.
ML_GRAY_PAIRS <- local({
  set.seed(12)
  d <- data.frame(R = sample(20:230, 10), G = sample(20:230, 10), B = sample(20:230, 10))
  d$gray <- round(0.299 * d$R + 0.587 * d$G + 0.114 * d$B, 1)
  d
})

ML_GUIDED$sepia <- list(
  list(type = "number", answer = 86.46, tol = 0.01,
       prompt = "An orange pixel is (R, G, B) = (220, 120, 30). The new R starts with 0.393 × R. What is **0.393 × 220**?",
       hint = "Multiply 0.393 by 220.",
       success = "Right: 0.393 × 220 = 86.46."),
  list(type = "number", answer = 184,
       prompt = "Now the whole **new R**: 0.393 × 220 + 0.769 × 120 + 0.189 × 30. Round to a whole number.",
       hint = "86.46 + 0.769 × 120 + 0.189 × 30 = 86.46 + 92.28 + 5.67. Then round.",
       success = "Right: 86.46 + 92.28 + 5.67 = 184.41, so 184. That's under 255, so no cap."),
  list(type = "number", answer = 164,
       prompt = "The **new G** uses the second row of the recipe: 0.349 × R + 0.686 × G + 0.168 × B. What is it for (220, 120, 30)? Round to a whole number.",
       hint = "0.349 × 220 + 0.686 × 120 + 0.168 × 30 = 76.78 + 82.32 + 5.04.",
       success = "Right: 164.14, so 164. Same three inputs, different weights: each output color is its own weighted sum."),
  list(type = "choice", answer = "gray", choices = c("Light gray (200, 200, 200)" = "gray", "Purple (150, 100, 250)" = "purple", "Red (230, 60, 60)" = "red"),
       prompt = "Which of these pixels gets its **new R capped** at 255?",
       hint = "Green has the biggest weight (0.769) in the new-R recipe. Work out the new R for the one with the most green, or use the gray shortcut: new R = 1.351 × v.",
       success = "Right: 1.351 × 200 = 270.2, over 255. The purple pixel's big blue value barely counts (183.1), and the red one has little green (147.87).")
)

ML_GUIDED$learn_recipe <- list(
  list(type = "choice", answer = "gray", choices = c("gray" = "gray", "R" = "R", "R, G and B" = "rgb"),
       prompt = "`gray_pairs` holds 10 pixels' colors (`R`, `G`, `B`) and the brightness a grayscale filter gave each one (`gray`). In `lm(gray ~ R + G + B, data = gray_pairs)`, which column is being **predicted**?",
       hint = "The column on the left of `~` is the outcome.",
       success = "Right: `gray` is the outcome, and R, G and B are the predictors. lm() will find one weight for each."),
  list(type = "code", answer = "R + G + B",
       template = "model <- lm(gray ~ ___, data = gray_pairs)\nround(coef(model), 3)",
       prompt = "Fill in the blank so the model uses all three colors as predictors, and run it.",
       hint = "List the three predictor columns after `~`, joined with `+`.",
       success = "That's the grayscale recipe, found from nothing but before-and-after pixels."),
  list(type = "number", answer = 0.587, tol = 0.002,
       prompt = "What weight did lm() find for **G**?",
       hint = "Read the number under `G` in the output.",
       success = "Right: about 0.587."),
  list(type = "choice", answer = "G", choices = c("Red" = "R", "Green" = "G", "Blue" = "B"),
       prompt = "So which color counts most toward how bright a pixel looks?",
       hint = "Which of the three weights is biggest?",
       success = "Right: green, by far. Our eyes are most sensitive to green, and the filter was built to match. lm() didn't know that; it just read it off the data.")
)

ML_GUIDED$window <- list(
  list(type = "choice", answer = "r3", choices = c("Rows 3-5, columns 1-3" = "r3", "Rows 1-3, columns 3-5" = "r1", "Rows 2-4, columns 2-4" = "r2"),
       prompt = "A 3 × 3 window slides across a 5 × 5 image. Which image rows and columns does **output row 3, column 1** use?",
       hint = "The patch's top-left corner is image row 3, column 1. Count 3 rows down and 3 columns across from there.",
       success = "Right: rows 3-5, columns 1-3."),
  list(type = "number", answer = 0,
       prompt = "Here is that patch:\n\n```\n30  30  30\n30  30  30\n70  70  70\n```\n\nUse the left-to-right window from above (-1 on the left, 0 in the middle, 1 on the right). What is the output? (Shortcut: right column's sum minus left column's sum.)",
       hint = "Right column: 30 + 30 + 70. Left column: 30 + 30 + 70. Subtract.",
       success = "Right: 130 - 130 = 0."),
  list(type = "choice", answer = "updown", choices = c("The brightness changes from top to bottom, not left to right" = "updown", "The patch has no bright pixels" = "dark", "The window made a mistake" = "mistake"),
       prompt = "There's clearly an edge in that patch. Why did the window give 0?",
       hint = "Compare the left column with the right column. Then compare the top row with the bottom row.",
       success = "Right. This window only reacts when brightness changes from left to right. This edge runs the other way."),
  list(type = "number", answer = 120,
       prompt = "Now use a window that has **-1 on the whole top row, 0 in the middle row and 1 on the whole bottom row**. What is its output for the same patch? (Shortcut: bottom row's sum minus top row's sum.)",
       hint = "Bottom row: 70 + 70 + 70. Top row: 30 + 30 + 30. Subtract.",
       success = "Right: 210 - 90 = 120. A different window finds a different kind of edge. An image network learns many windows like these, each one finding its own pattern.")
)

ML_GUIDED$find <- list(
  list(type = "number", answer = 2300, tol = 0.5,
       prompt = "A pixel-labeling model (like U-Net) marks **23 pixels** of a drone image as kudzu. Each pixel covers 10 m × 10 m = **100 m²**. What is the kudzu area, in m²?",
       hint = "Each kudzu pixel adds 100 m². Multiply.",
       success = "Right: 23 × 100 = 2,300 m². Counting labeled pixels is how a pixel-labeling model measures area."),
  list(type = "number", answer = 20, tol = 0.5,
       prompt = "A box-drawing model (like YOLO) puts a box **4 pixels wide and 5 pixels tall** around one patch. How many pixels does the box cover?",
       hint = "A box's pixel count is its width times its height.",
       success = "Right: 4 × 5 = 20 pixels."),
  list(type = "number", answer = 600, tol = 0.5,
       prompt = "Inside that box, the pixel-labeling model says only **14** pixels are kudzu. If you used the box as the patch's area, how many m² too much would you report?",
       hint = "The box has 20 pixels but only 14 are kudzu. Each extra pixel is 100 m².",
       success = "Right: (20 - 14) × 100 = 600 m² too much. A box always includes ground around the patch."),
  list(type = "choice", answer = "boxes", choices = c("Boxes: one per patch" = "boxes", "A label for every pixel" = "pixels"),
       prompt = "Now the question is **how many separate kudzu patches** are along a highway. Which output answers that most directly?",
       hint = "Which output gives you one thing per patch, ready to count?",
       success = "Right: count the boxes. Use pixel labels for area, boxes for finding and counting.")
)

ML_GUIDED$when11 <- list(
  list(type = "choice", answer = "no", choices = c("Yes: shapes and textures matter here" = "yes", "No: it's a table of numbers, one row per site" = "no"),
       prompt = "**Case:** a team has a spreadsheet with one row per stream site: water temperature, pH, canopy cover and whether trout were found. Is there an **image** here, where neighboring pixels and shapes matter?",
       hint = "Look at what one row is. Is anything arranged in a grid, with neighbors?",
       success = "Right: it's a table. Its columns have no neighbors to look at."),
  list(type = "choice", answer = "few", choices = c("Plenty" = "plenty", "Too few to train an image network" = "few"),
       prompt = "**Second case:** another team has **15** drone photos, each with every pigweed plant outlined by hand. Is that enough labeled data to train an image network from scratch?",
       hint = "Image networks learn millions of weights. How many examples does that take?",
       success = "Right: 15 is far too few. They'd need thousands, or a pretrained network they can adapt with a few hundred."),
  list(type = "choice", answer = "first", choices = c("The stream table: no" = "first", "The drone photos: no" = "second"),
       prompt = "Which case is a poor fit for an image network **however much data it has**?",
       hint = "One problem can be fixed by collecting more labels. The other can't.",
       success = "Right. The trout table has no image structure, so a linear model or a random forest fits it better. The drone project is a good fit once it has enough labels.")
)

# ===========================================================================
# Module 12: neural networks for sequences
# ===========================================================================

ML_BUCKET_RAIN <- c(16, 0, 24, 0, 0, 8)
ML_BUCKET <- local({
  s <- 0
  rows <- list()
  for (t in seq_along(ML_BUCKET_RAIN)) {
    inflow <- 0.5 * ML_BUCKET_RAIN[t]
    kept <- 0.5 * s
    flow <- 0.5 * s
    after <- kept + inflow
    rows[[t]] <- c(s, inflow, kept, flow, after)
    s <- after
  }
  m <- do.call(rbind, rows)
  colnames(m) <- c("before", "in", "kept", "flow", "after")
  m
})
ML_BUCKET_PEAK <- which.max(ML_BUCKET[, "flow"])

ml_bucket_render <- function(st) {
  g <- ggplot() +
    geom_col(data = data.frame(step = 1:6, rain = ML_BUCKET_RAIN / 4), aes(step, rain), fill = ML_MIST, width = 0.5, alpha = 0.7) +
    geom_text(data = data.frame(step = 1:6, rain = ML_BUCKET_RAIN), aes(step, rain / 4 + 0.35, label = paste0("rain ", rain)), size = 3.3, color = ML_DATA)
  if (nrow(st$points) > 0) {
    g <- g + geom_line(data = st$points, aes(x, y), color = ML_MARK, linetype = "dashed", linewidth = 1.3) +
      geom_point(data = st$points, aes(x, y), color = ML_MARK, size = 2.5)
  }
  if (length(st$tables) > 0 && isTRUE(st$locked)) {
    f <- st$tables[[1]][, 6]
    d <- data.frame(step = 1:6, flow = f)[!is.na(f), ]
    if (nrow(d) > 0) g <- g + geom_line(data = d, aes(step, flow), color = ML_DATA, linewidth = 1.2) + geom_point(data = d, aes(step, flow), color = ML_DATA, size = 2.8)
  }
  g + scale_x_continuous(breaks = 1:6) +
    coord_cartesian(xlim = c(0.5, 6.5), ylim = c(0, 10)) +
    labs(x = "time step", y = "flow out",
         subtitle = if (isTRUE(st$locked)) "Orange dashed: your sketch. Teal: the flow you calculate." else "Sketch the flow you expect: click once above each time step (at least 4), then lock it in.") +
    ml_theme()
}

ml_bucket_check <- function(st) {
  m <- st$tables[[1]]
  peak <- st$tables[[2]][1, 2]
  summary <- if (nrow(st$points) > 0) sprintf("Student's locked-in sketch of flow by step: %s", paste(sprintf("step %d: %.1f", st$points$x, st$points$y), collapse = ", ")) else NULL
  if (anyNA(m[2:6, 3]) || anyNA(m[, 4:7]) || is.na(peak)) return(ml_fail("Fill in every empty cell in both tables.", summary))
  cols <- c("storage before", "water in", "kept", "flow out", "storage after")
  for (t in 1:6) {
    entered <- m[t, 3:7]
    target <- ML_BUCKET[t, ]
    if (t == 1) entered[1] <- 0
    off <- which(abs(entered - target) > 0.01)
    if (length(off) > 0) {
      hint <- switch(cols[off[1]],
        "storage before" = "storage before a step is the storage after the step before it",
        "water in" = "water in is 0.5 x that step's rain (the input gate lets half in)",
        "kept" = "kept is 0.5 x the storage before (the forget gate keeps half)",
        "flow out" = "flow out is the other half of the storage before -- what the forget gate lets go",
        "storage after" = "storage after = kept + water in")
      return(ml_fail(sprintf("Check step %d, '%s': %s.", t, cols[off[1]], hint), summary))
    }
  }
  if (peak != ML_BUCKET_PEAK) return(ml_fail("Check the last question: look down your flow-out column. Which step's flow is biggest?", summary))
  ml_pass(sprintf(
    "Right. The heaviest rain is at step 3, but the highest flow is at step %d -- the bucket remembers. That memory is what an LSTM carries from step to step: the forget gate is your bucket's leak (how much storage is let go each step), and the input gate decides how much new water gets in. In a real LSTM the gates aren't fixed at 0.5: they're learned, and they change depending on the input.",
    ML_BUCKET_PEAK
  ), summary)
}

ML_SPECS$bucket <- list(
  mode = "points", snap_x = 1:6, lock = TRUE,
  lock_check = function(st) if (nrow(st$points) < 4) "Sketch at least 4 time steps first: click above a step at the flow you expect." else NULL,
  locked_message = "Locked in. Now work through the table -- your calculated flow will appear in teal.",
  plot_width = 600, plot_height = 360,
  tables = list(
    list(caption = "The bucket, one step at a time (forget gate keeps 0.5, input gate lets in 0.5)", data = data.frame(
      step = 1:6, rain = ML_BUCKET_RAIN, `storage before` = c(0, NA, NA, NA, NA, NA),
      `water in = 0.5 x rain` = NA, `kept = 0.5 x storage before` = NA, `flow out = 0.5 x storage before` = NA,
      `storage after = kept + water in` = NA, check.names = FALSE
    )),
    list(caption = "Reading the result", data = data.frame(question = "Which step has the highest flow out?", answer = NA))
  ),
  render = ml_bucket_render,
  check = ml_bucket_check
)

# --- attention ---------------------------------------------------------------
ML_ATTN <- data.frame(day = 1:5, score = c(1, 4, 2, 2, 1), flow = c(3, 8, 5, 4, 2))
ML_ATTN$weight <- ML_ATTN$score / sum(ML_ATTN$score)
ML_ATTN_AVG <- sum(ML_ATTN$weight * ML_ATTN$flow)

ml_attn_render <- function(st) {
  g <- ggplot() + geom_hline(yintercept = 0, color = ML_SOFT)
  if (nrow(st$points) > 0) {
    g <- g + geom_col(data = st$points, aes(x, y), fill = ML_MARK, width = 0.55, alpha = 0.85) +
      geom_text(data = st$points, aes(x, y + 0.025, label = sprintf("%.2f", y)), size = 3.4)
  }
  if (isTRUE(st$passed)) g <- g + geom_point(data = ML_ATTN, aes(day, weight), shape = 23, size = 3, fill = ML_DATA2)
  g + scale_x_continuous(breaks = 1:5, labels = paste0(1:5, " day", c("", "s", "s", "s", "s"), " ago")) +
    coord_cartesian(xlim = c(0.5, 5.5), ylim = c(0, 0.6)) +
    labs(x = NULL, y = "attention weight", subtitle = "Draw each day's weight as a bar: click above the day at the height of its weight.") +
    ml_theme()
}

ml_attn_check <- function(st) {
  w <- st$tables[[1]][, 4]
  t2 <- st$tables[[2]][, 2]
  if (anyNA(w) || anyNA(t2)) return(ml_fail("Fill in every empty cell in both tables first."))
  if (abs(t2[1] - sum(ML_ATTN$score)) > 0.01) return(ml_fail("The total score is all five attention scores added up."))
  bad <- ml_rows_off(w, ML_ATTN$weight, 0.01)
  if (length(bad) > 0) return(ml_fail(sprintf("Check the weight for %s: weight = that day's score / the total score. The five weights should add up to 1.", paste(sprintf("%d day(s) ago", bad), collapse = ", "))))
  if (abs(t2[2] - ML_ATTN_AVG) > 0.02) return(ml_fail("Check the weighted average: multiply each day's weight by that day's flow, then add the five results."))
  drawn <- st$points
  if (nrow(drawn) < 5) return(ml_fail("Your numbers are right. Now draw all five weights as bars on the plot."))
  bad <- which(abs(drawn$y - ML_ATTN$weight[match(drawn$x, ML_ATTN$day)]) > 0.035)
  if (length(bad) > 0) return(ml_fail(sprintf("Your numbers are right. Redraw the bar for %s at the height of its weight -- the number above each bar shows where you clicked.", paste(sprintf("%d day(s) ago", drawn$x[bad]), collapse = ", "))))
  ml_pass(sprintf(
    "Right: a prediction of %.1f, leaning mostly on 2 days ago. That's attention: the model scores how relevant each earlier step is, turns the scores into weights that add to 1, and takes a weighted average. Real transformers learn the scores (and squash them with a function called softmax), and do this for every step at once.",
    ML_ATTN_AVG
  ))
}

ML_SPECS$attention <- list(
  mode = "points", snap_x = 1:5,
  plot_width = 560, plot_height = 340,
  tables = list(
    list(caption = "Turning scores into weights", data = data.frame(
      day = paste0(1:5, " day", c("", "s", "s", "s", "s"), " ago"), `attention score` = ML_ATTN$score, `flow that day` = ML_ATTN$flow,
      `weight = score / total score` = NA, check.names = FALSE
    )),
    list(caption = "Today's prediction", data = data.frame(
      quantity = c("Total of the five scores", "Weighted average flow (add up weight x flow)"), value = NA
    ))
  ),
  render = ml_attn_render,
  check = ml_attn_check
)

# --- Module 12 visuals ------------------------------------------------------
ml_viz_forecast <- function() {
  set.seed(12)
  past <- data.frame(day = 1:30, flow = 20 + 6 * sin((1:30) / 4) + rnorm(30, 0, 1.2))
  fut <- data.frame(day = 31:44)
  fut$flow <- 20 + 6 * sin(fut$day / 4)
  fut$spread <- 1.5 + 0.55 * (fut$day - 30)
  ggplot() +
    geom_ribbon(data = fut, aes(day, ymin = flow - spread, ymax = flow + spread), fill = ML_DATA, alpha = 0.2) +
    geom_line(data = past, aes(day, flow), linewidth = 1) +
    geom_line(data = fut, aes(day, flow), color = ML_DATA, linewidth = 1, linetype = "dashed") +
    geom_vline(xintercept = 30.5, color = ML_SOFT) +
    annotate("text", x = 30, y = 32, label = "today", hjust = 1, size = 3.6) +
    labs(title = "A forecast and its uncertainty", subtitle = "The further ahead, the wider the band: small errors compound step after step.", x = "day", y = "flow") +
    ml_theme()
}

# --- Module 12 "Try it together" steps (guided_steps_ui()) ------------------
# Numbers differ from both the worked examples and the graded exercises.

ML_GUIDED$bucket <- list(
  list(type = "number", answer = 4,
       prompt = "Same bucket (keep half, let half the rain in), now with rain of **8, 4 and 0**. The bucket starts empty. At step 1, what is the **water in** (0.5 × rain)?",
       hint = "Half of step 1's rain: 0.5 × 8.",
       success = "Right: 0.5 × 8 = 4."),
  list(type = "number", answer = 0,
       prompt = "What is step 1's **flow out** (0.5 × storage before)?",
       hint = "The bucket started empty. What is half of the storage before step 1?",
       success = "Right: 0. The rain only just got in, so nothing leaves yet. Storage after step 1 is 0 + 4 = 4."),
  list(type = "number", answer = 4,
       prompt = "What is step 2's **storage before**?",
       hint = "Each step's storage before is the previous step's storage after.",
       success = "Right: 4, carried over from step 1. That carried-over number is the bucket's memory."),
  list(type = "number", answer = 2,
       prompt = "What is step 2's **flow out**?",
       hint = "0.5 × storage before = 0.5 × 4.",
       success = "Right: 2. Step 1's rain is leaving now, one step late."),
  list(type = "number", answer = 4,
       prompt = "What is step 2's **storage after** (kept + water in)? Step 2's rain is 4.",
       hint = "Kept = 0.5 × 4 = 2. Water in = 0.5 × 4 = 2. Add them.",
       success = "Right: 2 + 2 = 4."),
  list(type = "number", answer = 2,
       prompt = "Step 3 has **no rain**. What is its flow out?",
       hint = "Storage before step 3 is step 2's storage after, 4. Take half.",
       success = "Right: 0.5 × 4 = 2. Water is still flowing out on a dry day, because the bucket remembers earlier rain. A model that only sees today's rain (0) can't know that.")
)

ML_GUIDED$lstm <- list(
  list(type = "number", answer = 12,
       prompt = "An LSTM's memory is **20** before today. Today's input (rain) is **10**. The forget gate is **0.6** and the input gate is **0.3**. How much memory is **kept** (forget gate × memory before)?",
       hint = "0.6 × 20.",
       success = "Right: 0.6 × 20 = 12."),
  list(type = "number", answer = 3,
       prompt = "How much of today's input gets **in** (input gate × input)?",
       hint = "0.3 × 10.",
       success = "Right: 0.3 × 10 = 3."),
  list(type = "number", answer = 15,
       prompt = "What is the **memory after** today (kept + in)?",
       hint = "Add the two numbers you just found.",
       success = "Right: 12 + 3 = 15. Same shape as the bucket, with different gate values."),
  list(type = "choice", answer = "low", choices = c("Forget gate 0.2" = "low", "Forget gate 0.9" = "high"),
       prompt = "Over a long dry spell (no input at all), which forget gate makes the memory **fade faster**?",
       hint = "Each step keeps forget gate × memory. Try both on a memory of 100.",
       success = "Right: 0.2 keeps only a fifth each step (100, 20, 4, ...). With 0.9, memory fades slowly (100, 90, 81, ...)."),
  list(type = "choice", answer = "learned", choices = c("You choose them, like the bucket's 0.5" = "chosen", "They're learned from data, and change with the input" = "learned", "They're always 0.5" = "half"),
       prompt = "In a real LSTM, where do the gate values come from?",
       hint = "What's different between your bucket and an LSTM?",
       success = "Right. Each gate is set by a small neuron, so its weights are learned in training, and the gate can open wider in a storm than on a dry day.")
)

ML_GUIDED$attention <- list(
  list(type = "number", answer = 5,
       prompt = "To predict today, a model gives three earlier days these **scores**: 1 day ago **2**, 2 days ago **2**, 3 days ago **1**. What is the **total score**?",
       hint = "Add the three scores.",
       success = "Right: 2 + 2 + 1 = 5."),
  list(type = "number", answer = 0.4,
       prompt = "What is the **weight** for 1 day ago (score / total)?",
       hint = "2 / 5.",
       success = "Right: 2 / 5 = 0.4. The weights are 0.4, 0.4 and 0.2, and they add up to 1."),
  list(type = "number", answer = 8,
       prompt = "The flows on those days were **4** (1 day ago), **9** (2 days ago) and **14** (3 days ago). What is the **weighted average flow** (add up weight × flow)?",
       hint = "0.4 × 4 + 0.4 × 9 + 0.2 × 14.",
       success = "Right: 1.6 + 3.6 + 2.8 = 8.0."),
  list(type = "choice", answer = "same", choices = c("They'd double too" = "double", "They'd stay the same" = "same", "They'd add up to 2" = "two"),
       prompt = "If every score were **doubled** (4, 4, 2), what would happen to the weights?",
       hint = "The total doubles too. What's 4 / 10?",
       success = "Right: 4 / 10 is still 0.4. Only how the scores compare to each other matters, which is why the weights always add up to 1.")
)

ML_GUIDED$forecast <- list(
  list(type = "number", answer = 5,
       prompt = "A forecast's uncertainty band reaches **2 + 1.5 × (days ahead)** above and below the forecast. How far does it reach **2 days** ahead?",
       hint = "2 + 1.5 × 2.",
       success = "Right: 2 + 3 = 5, so the forecast could be off by 5 either way."),
  list(type = "number", answer = 11,
       prompt = "How far does it reach **6 days** ahead?",
       hint = "2 + 1.5 × 6.",
       success = "Right: 2 + 9 = 11. More than twice as uncertain as 2 days ahead."),
  list(type = "number", answer = 4,
       prompt = "A reservoir manager can only act on a forecast that's off by **8 or less**. What is the **most days ahead** they can trust it?",
       hint = "Try 3, 4 and 5 days: which is the last one where 2 + 1.5 × days is 8 or less?",
       success = "Right: 4 days ahead reaches 2 + 6 = 8. At 5 days it's 9.5, too wide."),
  list(type = "choice", answer = "feedback", choices = c("Each day's prediction is fed back in, so its error carries into the next" = "feedback", "The model gets lazier further out" = "lazy", "Weather is random after 4 days" = "random"),
       prompt = "Why does the band keep widening?",
       hint = "Where do the inputs for day 2 of the forecast come from?",
       success = "Right. The model uses its own predictions as inputs, so small errors build up step after step.")
)

ML_GUIDED$when12 <- list(
  list(type = "choice", answer = "short", choices = c("Long enough" = "long", "Too short to train a sequence network" = "short"),
       prompt = "**Case:** a new stream sensor has recorded water temperature every hour for **6 weeks**. Is that long enough to train an LSTM or a transformer?",
       hint = "These networks need many years of patterns: seasons, storms, droughts.",
       success = "Right: 6 weeks hasn't seen a single full season. A simple model with lagged columns (yesterday's and the day before's temperature) will do as well."),
  list(type = "choice", answer = "no", choices = c("Yes" = "yes", "No: the river changed" = "no"),
       prompt = "**Second case:** a team has **30 years** of daily flow, but a large reservoir was finished upstream last year. Will the next few years behave like the 30 years the model learns from?",
       hint = "What does a reservoir do to how fast rain reaches the gauge?",
       success = "Right: the reservoir changes how the river responds to rain, so the old patterns no longer hold."),
  list(type = "choice", answer = "retrain", choices = c("Use all 30 years as is: more data is always better" = "asis", "Treat its forecasts with caution, and retrain as data from after the reservoir builds up" = "retrain"),
       prompt = "So what should the team do?",
       hint = "Can more years of the old river teach the model about the new one?",
       success = "Right. Sequence models assume the future behaves like the past, so check that before trusting one.")
)

# ===========================================================================
# Module 13: data as points in space
# ===========================================================================

ML_NB_POINTS <- data.frame(
  label = c("K1", "K2", "K3", "F1", "F2", "F3", "D1", "D2"),
  x = c(3.2, 4.6, 5.8, 4.9, 6.2, 5.4, 3.0, 1.8),
  y = c(2.5, 3.9, 4.6, 2.6, 1.8, 1.1, 3.6, 4.4),
  class = c("Kudzu", "Kudzu", "Kudzu", "Forest", "Forest", "Forest", "Field", "Field")
)
ML_NB_NEW <- c(4, 3)
ML_NB_POINTS$dist <- sqrt((ML_NB_POINTS$x - ML_NB_NEW[1])^2 + (ML_NB_POINTS$y - ML_NB_NEW[2])^2)
ML_NB_NEAREST <- order(ML_NB_POINTS$dist)[1:3]
ML_NB_TABLE <- c(2, 4, 7, 3)

ml_nb_render <- function(st) {
  d <- ML_NB_POINTS
  picked <- d[st$selected, , drop = FALSE]
  g <- ggplot(d, aes(x, y))
  if (nrow(picked) > 0) g <- g + geom_segment(data = picked, aes(x = ML_NB_NEW[1], y = ML_NB_NEW[2], xend = x, yend = y), linetype = "dashed", color = ML_SOFT)
  g + geom_point(data = picked, aes(x, y), shape = 21, size = 9, fill = "#FBEBD2", color = ML_MARK) +
    geom_point(aes(color = class, shape = class), size = 3.5) +
    geom_text(aes(label = label), nudge_y = 0.22, size = 3.4) +
    annotate("point", x = ML_NB_NEW[1], y = ML_NB_NEW[2], shape = 8, size = 5, stroke = 1.3) +
    annotate("text", x = ML_NB_NEW[1], y = ML_NB_NEW[2] - 0.3, label = "new pixel (4, 3)", size = 3.4) +
    scale_color_manual(values = c(Kudzu = ML_KUDZU, Forest = ML_DATA2, Field = ML_SUN_DARK)) +
    coord_fixed(xlim = c(0.8, 7), ylim = c(0.5, 5.2)) +
    scale_x_continuous(breaks = 1:7) +
    scale_y_continuous(breaks = 1:5) +
    labs(x = "embedding number A", y = "embedding number B", color = NULL, shape = NULL, subtitle = "Click the new pixel's 3 nearest neighbors (click again to unselect).") +
    ml_theme()
}

ml_nb_check <- function(st) {
  m <- st$tables[[1]][, 4]
  if (anyNA(m)) return(ml_fail("Fill in all four distances first (2 decimals)."))
  target <- ML_NB_POINTS$dist[ML_NB_TABLE]
  bad <- ml_rows_off(m, target, 0.02)
  if (length(bad) > 0) {
    return(ml_fail(sprintf("Check the distance to %s: subtract the A values and square it, subtract the B values and square it, add those two, then take the square root.", paste(ML_NB_POINTS$label[ML_NB_TABLE][bad], collapse = ", "))))
  }
  if (!setequal(st$selected, ML_NB_NEAREST)) {
    return(ml_fail("Your distances are right. Check which 3 points you've selected on the plot: are they the 3 closest? Two of them are nearly tied -- your table can settle it."))
  }
  if (is.null(st$choice)) return(ml_fail("Last step: choose the new pixel's label below."))
  if (st$choice != "kudzu") return(ml_fail("Look at the labels of the 3 neighbors you selected. Which label do most of them have?"))
  ml_pass("Right: 2 of its 3 nearest neighbors are kudzu, so it's labeled kudzu. That's nearest-neighbor classification, and it only works because the embedding puts similar places close together. With the real data, it's the same calculation with 64 numbers instead of 2.")
}

ML_SPECS$neighbors <- list(
  mode = "toggle", candidates = ML_NB_POINTS[, c("x", "y", "label")], toggle_radius = 0.05,
  plot_width = 560, plot_height = 430,
  tables = list(list(
    caption = "Distance from the new pixel (4, 3), rounded to 2 decimals",
    data = data.frame(point = ML_NB_POINTS$label[ML_NB_TABLE], A = ML_NB_POINTS$x[ML_NB_TABLE], B = ML_NB_POINTS$y[ML_NB_TABLE], `distance to new pixel` = NA, check.names = FALSE)
  )),
  choice = list(label = "With 3 nearest neighbors, what's the new pixel's label?", choices = c("Kudzu" = "kudzu", "Forest" = "forest", "Field" = "field")),
  render = ml_nb_render,
  check = ml_nb_check
)

# --- change detection ---------------------------------------------------------
ML_CHANGE <- data.frame(
  pixel = paste0("P", 1:6),
  a17 = c(1.0, 2.0, 4.0, 3.0, 5.0, 1.5), b17 = c(1.0, 3.0, 1.0, 2.0, 3.0, 4.0),
  a25 = c(1.3, 3.2, 4.6, 4.8, 5.0, 3.0), b25 = c(1.4, 4.6, 1.8, 4.4, 3.5, 6.0),
  x = c(1, 2, 3, 1, 2, 3), y = c(2, 2, 2, 1, 1, 1)
)
ML_CHANGE$dist <- sqrt((ML_CHANGE$a25 - ML_CHANGE$a17)^2 + (ML_CHANGE$b25 - ML_CHANGE$b17)^2)
ML_CHANGE_CUTOFF <- 1.5
ML_CHANGE_CANDIDATES <- data.frame(x = ML_CHANGE$x, y = ML_CHANGE$y, label = ML_CHANGE$pixel)

ml_change_render <- function(st) {
  d <- ML_CHANGE
  d$state <- ifelse(seq_len(nrow(d)) %in% st$selected, "changed", "not marked")
  d$txt <- if (isTRUE(st$passed)) sprintf("%s\nmoved %.1f", d$pixel, d$dist) else d$pixel
  ggplot(d, aes(x, y)) +
    geom_tile(aes(fill = state), color = "white", linewidth = 2, width = 0.95, height = 0.95) +
    geom_text(aes(label = txt), size = 4) +
    scale_fill_manual(values = c(changed = ML_MARK, `not marked` = ML_PALE), drop = FALSE) +
    coord_fixed() +
    labs(fill = NULL, subtitle = "The map: click each pixel that changed (moved more than 1.5). Click again to unselect.") +
    ml_blank_theme()
}

ml_change_check <- function(st) {
  m <- st$tables[[1]][, 6]
  if (anyNA(m)) return(ml_fail("Fill in all six distances first."))
  bad <- ml_rows_off(m, ML_CHANGE$dist, 0.02)
  if (length(bad) > 0) return(ml_fail(sprintf("Check the distance for %s: the same distance formula as before, between that pixel's 2017 and 2025 positions.", paste(ML_CHANGE$pixel[bad], collapse = ", "))))
  correct <- which(ML_CHANGE$dist > ML_CHANGE_CUTOFF)
  if (!setequal(st$selected, correct)) return(ml_fail("Your distances are right. Now mark exactly the pixels on the map that moved more than 1.5."))
  ml_pass("Right. Comparing the same pixel's embedding in two years turns 'did this place change?' into a distance. The catch: a big move only says the place looks different -- new kudzu, a timber harvest, or a cloudy year can all move a pixel. Someone still has to check what changed.")
}

ML_SPECS$change <- list(
  mode = "toggle", candidates = ML_CHANGE_CANDIDATES, toggle_radius = 0.18,
  plot_width = 470, plot_height = 330,
  tables = list(list(
    caption = "How far each pixel's embedding moved from 2017 to 2025 (2 decimals)",
    data = data.frame(pixel = ML_CHANGE$pixel, `2017 A` = ML_CHANGE$a17, `2017 B` = ML_CHANGE$b17, `2025 A` = ML_CHANGE$a25, `2025 B` = ML_CHANGE$b25, `distance moved` = NA, check.names = FALSE)
  )),
  render = ml_change_render,
  check = ml_change_check
)

# --- Module 13 visuals ------------------------------------------------------
ml_viz_pca <- function() {
  set.seed(13)
  a <- rnorm(120)
  d <- data.frame(band1 = a + rnorm(120, 0, 0.35), band2 = 0.8 * a + rnorm(120, 0, 0.35))
  p <- prcomp(d)
  ctr <- colMeans(d)
  v <- p$rotation
  s <- p$sdev * 2.2
  arrows <- data.frame(x = ctr[1], y = ctr[2], xend = ctr[1] + v[1, ] * s, yend = ctr[2] + v[2, ] * s, lab = c("PC1: most of the spread", "PC2: what's left"), row.names = NULL)
  ggplot(d, aes(band1, band2)) +
    geom_point(color = ML_RIDGE, alpha = 0.7) +
    geom_segment(data = arrows, aes(x = x, y = y, xend = xend, yend = yend), inherit.aes = FALSE, arrow = arrow(length = unit(0.25, "cm")), color = ML_DATA2, linewidth = 1.2) +
    geom_label(data = arrows, aes(x = xend, y = yend, label = lab), inherit.aes = FALSE, size = 3.4, hjust = 0.2) +
    coord_fixed() +
    labs(title = "PCA: turning the axes", subtitle = sprintf("Two correlated bands mostly say the same thing. PC1 alone keeps %.0f%% of the spread.", 100 * p$sdev[1]^2 / sum(p$sdev^2))) +
    ml_theme()
}

ml_viz_kmeans <- function() {
  set.seed(21)
  centers <- rbind(c(1, 1), c(1.4, 4.2), c(5, 2.5))
  d <- do.call(rbind, lapply(1:3, function(k) data.frame(a = rnorm(25, centers[k, 1], 0.45), b = rnorm(25, centers[k, 2], 0.45))))
  good <- kmeans(d, centers = centers, algorithm = "Lloyd", iter.max = 50)
  bad <- kmeans(d, centers = rbind(c(4.6, 2.2), c(5.4, 2.8), c(1.2, 2.6)), algorithm = "Lloyd", iter.max = 50)
  out <- rbind(
    cbind(d, group = factor(good$cluster), run = sprintf("Start A: total spread %.0f", good$tot.withinss)),
    cbind(d, group = factor(bad$cluster), run = sprintf("Start B: total spread %.0f", bad$tot.withinss))
  )
  ggplot(out, aes(a, b, color = group)) +
    geom_point(size = 2) +
    facet_wrap(~run) +
    scale_color_manual(values = c(ML_DATA, ML_SUN_DARK, ML_DATA2), guide = "none") +
    coord_fixed() +
    labs(title = "k-means can get stuck too", subtitle = "Same data, same k = 3, different starting points. Start B settles on a worse grouping and stops,\nlike the car on a side hill. The usual fix: run it from many starts and keep the best.") +
    ml_theme()
}


# --- Module 13 "Try it together" steps (guided_steps_ui()) ------------------
# Numbers differ from both the worked examples and the graded exercises.

ML_GUIDED$distance <- list(
  list(type = "number", answer = 6,
       prompt = "Two pixels have embedding numbers (A, B) of **(1, 2)** and **(7, 10)**. What is the **difference in A**?",
       hint = "7 - 1.",
       success = "Right: 6. Squared, that's 36."),
  list(type = "number", answer = 100,
       prompt = "The difference in B is 10 - 2 = 8. What is the **sum of the squared differences** (6² + 8²)?",
       hint = "36 + 64.",
       success = "Right: 100."),
  list(type = "number", answer = 10,
       prompt = "What is the **distance** (the square root of that sum)?",
       hint = "What number times itself is 100?",
       success = "Right: √100 = 10."),
  list(type = "code", answer = "^2",
       template = "p <- c(1, 2)\nq <- c(7, 10)\nsqrt(sum((q - p)___))",
       prompt = "R can do all of that in one line: subtract, square, add up, then take the square root. Fill in the blank to **square** the differences, and run it.",
       hint = "In R, `^2` squares a number.",
       success = "Right: 10, the same distance. With 64 numbers per pixel, `p` and `q` would just be longer, and the line wouldn't change."),
  list(type = "choice", answer = "field", choices = c("Field" = "field", "Kudzu" = "kudzu", "Forest" = "forest"),
       prompt = "A new pixel's 3 nearest neighbors are labeled **field, kudzu and field**. What's its label?",
       hint = "Which label do most of the 3 neighbors have?",
       success = "Right: 2 of 3 say field. It's a majority vote, the same idea as a random forest's trees voting.")
)

ML_GUIDED$pca <- list(
  list(type = "number", answer = 20,
       prompt = "PCA on four bands finds four new axes. The **spread** along them is **9, 6, 3 and 2**. What is the **total spread**?",
       hint = "Add the four numbers.",
       success = "Right: 20. PCA doesn't add or lose any spread; it only divides it up differently."),
  list(type = "number", answer = 45, tol = 0.5,
       prompt = "What **percent** of the total spread does PC1 keep (9 out of 20)?",
       hint = "9 / 20, times 100.",
       success = "Right: 45%."),
  list(type = "number", answer = 75, tol = 0.5,
       prompt = "A plot of PC1 against PC2 shows what **percent** of the spread?",
       hint = "(9 + 6) / 20, times 100.",
       success = "Right: 75%. The other 25% is in directions the plot can't show."),
  list(type = "number", answer = 5.8,
       prompt = "Each component is a **weighted sum** of the bands. In a two-band example, PC1 = **0.6 × band 1 + 0.8 × band 2**. Where does a pixel with band 1 = **3** and band 2 = **5** sit along PC1?",
       hint = "0.6 × 3 + 0.8 × 5.",
       success = "Right: 1.8 + 4 = 5.8. That's the pixel's position along the new axis."),
  list(type = "choice", answer = "most", choices = c("Most of it" = "most", "About half" = "half", "Hardly any" = "none"),
       prompt = "Two bands are nearly copies of each other, like the two in the plot above. About how much of their spread will PC1 keep?",
       hint = "If two bands say nearly the same thing, how many directions do you need to describe them?",
       success = "Right. When bands say nearly the same thing, one blended axis captures most of it. That's how PCA can shrink 64 correlated numbers down to a handful.")
)

ML_GUIDED$kmeans <- list(
  list(type = "choice", answer = "c2", choices = c("The center at 2" = "c2", "The center at 7" = "c7"),
       prompt = "Six pixels have one embedding number each: **2, 3, 7, 12, 13 and 17**. Run k-means with k = 2, with the centers starting at **2** and **7**.\n\nRound 1, assign: which center is the point **3** closest to?",
       hint = "How far is 3 from 2? How far from 7?",
       success = "Right: 3 is 1 away from 2, and 4 away from 7."),
  list(type = "number", answer = 4,
       prompt = "How many points join the center at **7**?",
       hint = "Check 7, 12, 13 and 17: is each one closer to 7 or to 2?",
       success = "Right: 7, 12, 13 and 17. The center at 2 gets just 2 and 3."),
  list(type = "number", answer = 12.25,
       prompt = "Round 1, move: each center moves to the **mean** of its points. Where does the center that started at 7 move to?",
       hint = "(7 + 12 + 13 + 17) / 4.",
       success = "Right: 49 / 4 = 12.25. The other center moves to (2 + 3) / 2 = 2.5."),
  list(type = "choice", answer = "left", choices = c("The left group (center 2.5)" = "left", "The right group (center 12.25)" = "right"),
       prompt = "Round 2, assign: point **7** is now 4.5 from the center at 2.5, and 5.25 from the center at 12.25. Which group does it join?",
       hint = "Which distance is smaller?",
       success = "Right: it switches groups. The centers move again, to 4 and 14, and then nothing changes, so k-means stops with {2, 3, 7} and {12, 13, 17}."),
  list(type = "code", answer = "c(2, 7)",
       template = "x <- c(2, 3, 7, 12, 13, 17)\nfit <- kmeans(x, centers = ___)\nfit$centers",
       prompt = "R's `kmeans()` runs all the rounds for you. Fill in the two starting centers you used, and run it.",
       hint = "Combine the two starting centers, 2 and 7, with `c()`, in that order.",
       success = "R lands on the same two centers, 4 and 14. With real embeddings, `x` would have 64 columns, and the code would be the same.")
)

ML_GUIDED$change13 <- list(
  list(type = "number", answer = 0.9,
       prompt = "A pixel's embedding was **(3, 2)** in 2017 and **(3.9, 3.2)** in 2025. How much did A change?",
       hint = "3.9 - 3.",
       success = "Right: 0.9. B changed by 3.2 - 2 = 1.2."),
  list(type = "number", answer = 2.25,
       prompt = "What is the sum of the squared changes (0.9² + 1.2²)?",
       hint = "0.81 + 1.44.",
       success = "Right: 2.25."),
  list(type = "number", answer = 1.5,
       prompt = "How far did the pixel move?",
       hint = "The square root of 2.25.",
       success = "Right: √2.25 = 1.5."),
  list(type = "choice", answer = "no", choices = c("Changed" = "yes", "Not changed" = "no"),
       prompt = "Pixels that moved **more than 1.5** count as changed. Does this one?",
       hint = "Is 1.5 more than 1.5?",
       success = "Right: exactly 1.5 is not *more* than 1.5. A pixel right on the line is worth a second look, though."),
  list(type = "code", answer = "y2017",
       template = "y2017 <- c(3, 2)\ny2025 <- c(3.9, 3.2)\nsqrt(sum((y2025 - ___)^2))",
       prompt = "Same thing in R. Fill in the blank and run it.",
       hint = "Subtract the 2017 position from the 2025 position.",
       success = "1.5 again. Run that line for every pixel, and you have a change map.")
)

ML_GUIDED$when13 <- list(
  list(type = "choice", answer = "no", choices = c("Yes: find the number that tracks greenness" = "yes", "No: single embedding numbers have no simple meaning" = "no"),
       prompt = "**Case:** a manager wants to know which of the 64 embedding numbers measures **leaf greenness**. Can the embedding answer that?",
       hint = "Who chose what each of the 64 numbers means?",
       success = "Right. The foundation model learned the numbers, and they only make sense together. To study greenness, use a measured band or a greenness index instead."),
  list(type = "choice", answer = "no", choices = c("Yes" = "yes", "No: k-means prefers round, similar-sized groups" = "no"),
       prompt = "**Second case:** a county's pixels form one long, curved band in the embedding, not round clumps. Is k-means a good way to split them into groups?",
       hint = "k-means assigns each point to its nearest center. What happens along a long, curved band?",
       success = "Right. k-means always makes k groups, whatever the shape, so it will chop the band into pieces."),
  list(type = "choice", answer = "yes", choices = c("Yes: k-means (maybe after PCA) can suggest groups to look at" = "yes", "No: you need labels first" = "no"),
       prompt = "**Third case:** a team has the 64 numbers for 5,000 stream sites and **no labels**. They want to group similar sites to plan where to sample. Good fit?",
       hint = "Which method from this module needs no labels?",
       success = "Right. With no labels yet, k-means is a reasonable first look, as long as someone then checks what each group really is.")
)

# ===========================================================================
# Module 14: training and validation
# ===========================================================================

ML_OVERFIT <- data.frame(level = 1:6, train = c(9, 6, 4, 2.5, 1.2, 0.4), test = c(10, 7, 5.5, 6.5, 9, 13))
ML_OVERFIT$gap <- ML_OVERFIT$test - ML_OVERFIT$train
ML_OVERFIT_BEST <- which.min(ML_OVERFIT$test)

ml_overfit_render <- function(st) {
  g <- ggplot(ML_OVERFIT, aes(level, train)) +
    geom_line(color = ML_DATA, linewidth = 1.2) +
    geom_point(color = ML_DATA, size = 2.5) +
    annotate("text", x = 5.2, y = 2.2, label = "training error", color = ML_DATA, size = 3.6)
  if (nrow(st$points) > 0) {
    g <- g + geom_line(data = st$points, aes(x, y), color = ML_MARK, linetype = "dashed", linewidth = 1.3) +
      geom_point(data = st$points, aes(x, y), color = ML_MARK, size = 2.5)
  }
  if (isTRUE(st$locked)) {
    g <- g + geom_line(aes(y = test), color = ML_DATA2, linewidth = 1.2) + geom_point(aes(y = test), color = ML_DATA2, size = 2.5) +
      annotate("text", x = 5.5, y = 12, label = "real test error", color = ML_DATA2, size = 3.6)
  }
  g + scale_x_continuous(breaks = 1:6, labels = c("1\n(simple)", 2:5, "6\n(complex)")) +
    coord_cartesian(ylim = c(0, 14)) +
    labs(x = "model complexity", y = "error (RMSE)",
         subtitle = if (isTRUE(st$locked)) "Orange dashed: your sketch. Dark: the real test error." else "Sketch what you expect the error on NEW data to look like: click above each level (at least 4), then lock it in.") +
    ml_theme()
}

ml_overfit_check <- function(st) {
  m <- st$tables[[1]][, 4]
  best <- st$tables[[2]][1, 2]
  sk <- st$points
  summary <- if (nrow(sk) > 0) sprintf("Student's locked-in sketch of test error: %s", paste(sprintf("level %d: %.1f", sk$x, sk$y), collapse = ", ")) else NULL
  if (anyNA(m) || is.na(best)) return(ml_fail("Fill in every empty cell in both tables.", summary))
  bad <- ml_rows_off(m, ML_OVERFIT$gap, 0.01)
  if (length(bad) > 0) return(ml_fail(sprintf("Check the gap for level %s: test error minus training error.", paste(bad, collapse = ", ")), summary))
  if (best != ML_OVERFIT_BEST) return(ml_fail("Which level has the lowest TEST error? (Not training error -- that one just keeps falling.)", summary))
  sketch_best <- if (nrow(sk) > 0) sk$x[which.min(sk$y)] else NA
  ml_pass(sprintf(
    "Right: level %d. Training error falls every time the model gets more complex, but test error falls and then climbs, and the gap keeps widening. That widening gap is overfitting: the model is learning the training data's noise. %s",
    ML_OVERFIT_BEST,
    if (is.na(sketch_best)) "" else if (sketch_best == ML_OVERFIT_BEST) "Your sketch put the lowest point in the right place, too." else sprintf("Your sketch put the lowest point at level %d -- compare its shape with the dark curve.", sketch_best)
  ), summary)
}

ML_SPECS$overfit <- list(
  mode = "points", snap_x = 1:6, lock = TRUE,
  lock_check = function(st) if (nrow(st$points) < 4) "Sketch at least 4 levels first: click above a level at the error you expect on new data." else NULL,
  locked_message = "Locked in. The real test error is now on the plot (dark line), and the table is below.",
  plot_width = 600, plot_height = 380,
  tables = list(
    list(caption = "Training vs. test error", data = data.frame(
      level = 1:6, `training error` = ML_OVERFIT$train, `test error` = ML_OVERFIT$test, `gap = test - training` = NA, check.names = FALSE
    )),
    list(caption = "Choosing a model", data = data.frame(question = "Which complexity level would you choose?", answer = NA))
  ),
  render = ml_overfit_render,
  check = ml_overfit_check
)

# --- spatial blocks ------------------------------------------------------------
ML_BLOCKS <- local({
  off <- expand.grid(dx = c(-0.4, 0, 0.4), dy = c(-0.25, 0.25))
  centers <- rbind(c(2, 2), c(6, 4.5), c(8.5, 1.5))
  d <- do.call(rbind, lapply(1:3, function(k) data.frame(x = centers[k, 1] + off$dx, y = centers[k, 2] + off$dy)))
  d$label <- paste("pixel", seq_len(nrow(d)))
  d
})
ML_BLOCKS_BUFFER <- 1
ML_BLOCKS_TABLE <- data.frame(random = c(0.97, 0.98, 0.96), block = c(0.81, 0.74, 0.78))

ml_blocks_violations <- function(sel) {
  if (length(sel) == 0) return(data.frame())
  test <- ML_BLOCKS[sel, ]
  train <- ML_BLOCKS[-sel, ]
  if (nrow(train) == 0) return(data.frame())
  pairs <- expand.grid(i = seq_len(nrow(test)), j = seq_len(nrow(train)))
  dd <- sqrt((test$x[pairs$i] - train$x[pairs$j])^2 + (test$y[pairs$i] - train$y[pairs$j])^2)
  close <- dd < ML_BLOCKS_BUFFER
  data.frame(x = test$x[pairs$i][close], y = test$y[pairs$i][close], xend = train$x[pairs$j][close], yend = train$y[pairs$j][close])
}

ml_blocks_render <- function(st) {
  d <- ML_BLOCKS
  d$set <- ifelse(seq_len(nrow(d)) %in% st$selected, "test", "training")
  g <- ggplot(d, aes(x, y))
  if (isTRUE(st$revealed)) {
    v <- ml_blocks_violations(st$selected)
    if (nrow(v) > 0) g <- g + geom_segment(data = v, aes(x = x, y = y, xend = xend, yend = yend), color = ML_ALARM, linewidth = 1)
  }
  g + geom_point(aes(color = set, shape = set), size = 4) +
    scale_color_manual(values = c(test = ML_MARK, training = ML_DATA)) +
    coord_fixed(xlim = c(0, 10), ylim = c(0, 6)) +
    labs(x = "east (km)", y = "north (km)", color = NULL, shape = NULL,
         subtitle = sprintf("%d of %d pixels in the test set. Click pixels to move them between training and test.%s",
                            length(st$selected), nrow(d), if (isTRUE(st$revealed)) "\nRed lines: test pixels closer than 1 km to a training pixel." else "")) +
    ml_theme()
}

ml_blocks_check <- function(st) {
  t1 <- st$tables[[1]][, 5]
  gap <- st$tables[[2]][1, 2]
  n <- length(st$selected)
  share <- n / nrow(ML_BLOCKS)
  if (share < 0.25 || share > 0.45) return(ml_fail(sprintf("Your test set has %d of %d pixels. Aim for roughly a third of the data: between %d and %d pixels.", n, nrow(ML_BLOCKS), ceiling(0.25 * nrow(ML_BLOCKS)), floor(0.45 * nrow(ML_BLOCKS)))))
  v <- ml_blocks_violations(st$selected)
  if (nrow(v) > 0) return(ml_fail(sprintf("%d test pixel(s) sit within 1 km of a training pixel (red lines on the plot). Neighbors look almost identical, so the model would effectively be tested on data it has already seen. Which groups of pixels could you hold out completely?", length(unique(paste(v$x, v$y))))))
  if (anyNA(t1) || is.na(gap)) return(ml_fail("Your test set is good. Now fill in the table."))
  targets <- colMeans(ML_BLOCKS_TABLE)
  bad <- ml_rows_off(t1, targets, 0.01)
  if (length(bad) > 0) return(ml_fail(sprintf("Check the mean for the %s split: add its three fold scores and divide by 3.", c("random", "block")[bad[1]])))
  if (abs(gap - (targets[1] - targets[2])) > 0.01) return(ml_fail("The gap is the random split's mean minus the block split's mean."))
  ml_pass(sprintf(
    "Right. Holding out a whole cluster means every test pixel is genuinely new ground. The random split scores about %.2f higher, but only because its test pixels have near-twins in the training data. The block split's %.2f is the honest estimate of how the model will do on a new site.",
    targets[1] - targets[2], targets[2]
  ))
}

ML_SPECS$blocks <- list(
  mode = "toggle", candidates = ML_BLOCKS, toggle_radius = 0.035,
  plot_width = 600, plot_height = 400,
  tables = list(
    list(caption = "Accuracy in three folds (each fold holds out a different part of the data)", data = data.frame(
      split = c("Random split", "Block split"), `fold 1` = ML_BLOCKS_TABLE$random[1], `fold 2` = c(ML_BLOCKS_TABLE$random[2], ML_BLOCKS_TABLE$block[2]),
      `fold 3` = c(ML_BLOCKS_TABLE$random[3], ML_BLOCKS_TABLE$block[3]), mean = NA, check.names = FALSE
    )),
    list(caption = "Comparing", data = data.frame(question = "How much higher does the random split's mean look? (random mean - block mean)", answer = NA))
  ),
  render = ml_blocks_render,
  check = ml_blocks_check
)
ML_SPECS$blocks$tables[[1]]$data$`fold 1`[2] <- ML_BLOCKS_TABLE$block[1]

# --- Module 14 visuals ------------------------------------------------------
ml_viz_cv <- function() {
  d <- expand.grid(chunk = 1:5, fold = 1:5)
  d$role <- ifelse(d$chunk == d$fold, "test", "train")
  ggplot(d, aes(chunk, fold, fill = role)) +
    geom_tile(color = "white", linewidth = 1.5) +
    scale_fill_manual(values = c(test = ML_MARK, train = ML_DATA)) +
    scale_y_reverse(breaks = 1:5, labels = paste("round", 1:5)) +
    scale_x_continuous(breaks = 1:5, labels = paste("part", 1:5)) +
    labs(title = "5-fold cross-validation", subtitle = "Split the data into 5 parts. Each round, test on one part and train on the rest.\nEvery row gets tested exactly once; report the average score.", x = NULL, y = NULL, fill = NULL) +
    ml_theme()
}

ml_viz_splits <- function() {
  set.seed(14)
  centers <- rbind(c(2, 2), c(6, 4.5), c(8.5, 1.5), c(3.5, 5))
  d <- do.call(rbind, lapply(1:4, function(k) data.frame(x = rnorm(10, centers[k, 1], 0.5), y = rnorm(10, centers[k, 2], 0.4), patch = k)))
  a <- d
  a$role <- sample(c("test", "train", "train", "train"), nrow(d), replace = TRUE)
  a$panel <- "Random split"
  b <- d
  b$role <- ifelse(b$patch == 2, "test", "train")
  b$panel <- "Spatial split: leave one infestation out"
  out <- rbind(a, b)
  ggplot(out, aes(x, y, color = role, shape = role)) +
    geom_point(size = 2.5) +
    facet_wrap(~panel) +
    scale_color_manual(values = c(test = ML_MARK, train = ML_DATA)) +
    coord_fixed() +
    labs(title = "Random vs. spatial split", subtitle = "With a random split, every test pixel has training neighbors a few meters away.\nHolding out a whole patch asks the real question: does it work somewhere new?", x = NULL, y = NULL, color = NULL, shape = NULL) +
    ml_theme()
}


# --- Module 14 "Try it together" steps (guided_steps_ui()) ------------------
# Numbers differ from both the worked examples and the graded exercises.

ML_GUIDED$complexity <- list(
  list(type = "number", answer = 9,
       prompt = "Three trees were fit to the same data, with depth **2, 5 and 12**. Their training errors are **8, 4 and 1**, and their test errors are **9, 6 and 10**. What is the **gap** (test - training) for the depth-12 tree?",
       hint = "10 - 1.",
       success = "Right: 9. The depth-2 tree's gap is only 1."),
  list(type = "choice", answer = "d5", choices = c("Depth 2" = "d2", "Depth 5" = "d5", "Depth 12" = "d12"),
       prompt = "Which tree would you choose?",
       hint = "Choose by the error on new data.",
       success = "Right: depth 5 has the lowest test error, 6."),
  list(type = "choice", answer = "d2", choices = c("Depth 2" = "d2", "Depth 5" = "d5", "Depth 12" = "d12"),
       prompt = "Which tree is **underfitting**?",
       hint = "Underfitting means too simple: the error is high everywhere, even on the training data.",
       success = "Right: depth 2 misses even on its own training data (error 8). It's too simple to capture the pattern. Depth 12 is the one overfitting."),
  list(type = "choice", answer = "no", choices = c("Yes" = "yes", "No: the test data helped choose, so it's no longer new" = "no"),
       prompt = "Someone tried **30** depths and kept the one with the best score on the **test** data. Is that best score still an honest estimate for new data?",
       hint = "Did the test data play any part in choosing the model?",
       success = "Right. The best of 30 tries is a little lucky. That's why choosing is done on validation data, and the test data is kept for one final score.")
)

ML_GUIDED$cv <- list(
  list(type = "number", answer = 40,
       prompt = "You have **200** rows and run **5-fold** cross-validation. How many rows are in each part?",
       hint = "200 / 5.",
       success = "Right: 40."),
  list(type = "number", answer = 160,
       prompt = "In each round, how many rows does the model **train** on?",
       hint = "Everything except the one part being tested.",
       success = "Right: 160 to train on, 40 to test on."),
  list(type = "number", answer = 1,
       prompt = "Across all 5 rounds, how many times is each row **tested**?",
       hint = "Each part takes one turn as the test part.",
       success = "Right: exactly once. Every row gets a turn as new data."),
  list(type = "code", answer = "mean",
       template = "folds <- c(0.82, 0.88, 0.79, 0.85, 0.86)\n___(folds)",
       prompt = "The five rounds scored **0.82, 0.88, 0.79, 0.85 and 0.86** (accuracy). Fill in the blank with the R function that averages them, and run it.",
       hint = "R's function for the average has the same name as the word in statistics.",
       success = "Right: 0.84. A single split could have reported anything from 0.79 to 0.88.")
)

ML_GUIDED$leak <- list(
  list(type = "choice", answer = "twins", choices = c("Near-twins: the same fish is on both sides" = "twins", "A column gives away the answer" = "column", "Data prepared using all rows" = "prep"),
       prompt = "**Case 1:** each fish was measured 3 times, and the rows were split into training and test at random. Which kind of leakage is this?",
       hint = "Where do one fish's three rows end up?",
       success = "Right. The model can recognize a fish it has already seen, so the test is easier than real new fish."),
  list(type = "choice", answer = "column", choices = c("Near-twins" = "twins", "A column gives away the answer" = "column", "Data prepared using all rows" = "prep"),
       prompt = "**Case 2:** a kudzu model includes a column 'crew notes mention kudzu'.",
       hint = "Would that column exist for a site nobody has visited yet?",
       success = "Right. That column only exists because someone already found kudzu. A new site won't have it."),
  list(type = "choice", answer = "prep", choices = c("Near-twins" = "twins", "A column gives away the answer" = "column", "Data prepared using all rows" = "prep"),
       prompt = "**Case 3:** a flow model's inputs were rescaled using the mean of all 20 years. Then the data were split: early years for training, later years for testing.",
       hint = "Which years did the mean use?",
       success = "Right. The rescaling peeked at the test years. Work out the mean from the training years only."),
  list(type = "choice", answer = "byfish", choices = c("Use a bigger test set" = "bigger", "Split by fish: all of one fish's rows go on the same side" = "byfish", "Measure each fish more times" = "more"),
       prompt = "Back to case 1. How would you fix the split?",
       hint = "The trouble is one fish ending up on both sides.",
       success = "Right. Then every test fish is truly new. Holding out whole areas, coming up next, is the same idea for pixels.")
)

ML_GUIDED$space_time <- list(
  list(type = "number", answer = 0.78,
       prompt = "Two pixels sit at **(1, 1)** km and **(1.6, 1.5)** km. How far apart are they, in km? (2 decimals)",
       hint = "√(0.6² + 0.5²) = √(0.36 + 0.25).",
       success = "Right: √0.61 ≈ 0.78 km."),
  list(type = "choice", answer = "no", choices = c("Yes" = "yes", "No: they're closer than 1 km, so they're near-twins" = "no"),
       prompt = "One of them is in the test set and the other is in training. The rule is that no test pixel may be within 1 km of a training pixel. Is this test honest?",
       hint = "Compare the distance with 1 km.",
       success = "Right. At 0.78 km, the test pixel has a near-twin in training."),
  list(type = "number", answer = 0.73,
       prompt = "A block split's three folds scored **0.70, 0.76 and 0.73**. What's the mean?",
       hint = "(0.70 + 0.76 + 0.73) / 3.",
       success = "Right: 2.19 / 3 = 0.73."),
  list(type = "number", answer = 0.18,
       prompt = "A random split of the same data averaged **0.91**. How much higher does the random split look?",
       hint = "0.91 - 0.73.",
       success = "Right: 0.18. That's how much the near-twins were flattering the model."),
  list(type = "choice", answer = "later", choices = c("0.90, from the random split" = "random", "0.78, from testing on later years" = "later"),
       prompt = "Time works the same way. A kudzu model scores **0.90** on a random split of 2015-2024, and **0.78** when trained on 2015-2021 and tested on 2022-2024. Which number tells you how it will map **next year**?",
       hint = "Next year, will the model have seen any data from the year it's mapping?",
       success = "Right. Testing on later years matches how the model will be used.")
)

ML_GUIDED$loop <- list(
  list(type = "number", answer = 0.12,
       prompt = "A model scored six sites: **0.93, 0.38, 0.57, 0.12, 0.49 and 0.71**. How far is the score 0.38 from 0.5?",
       hint = "0.5 - 0.38.",
       success = "Right: 0.12."),
  list(type = "choice", answer = "unsure", choices = c("0.93, 0.71 and 0.57" = "high", "0.49, 0.57 and 0.38" = "unsure", "0.12, 0.38 and 0.49" = "low"),
       prompt = "The crew can check **3** sites. Which 3 will teach the model the most?",
       hint = "Which scores are closest to 0.5, where the model is least sure?",
       success = "Right: 0.49 (0.01 from 0.5), 0.57 (0.07) and 0.38 (0.12)."),
  list(type = "choice", answer = "relabel", choices = c("Leave it out, since the model was wrong there" = "drop", "Record it as not kudzu, and refit with it" = "relabel"),
       prompt = "Later, a visit to the 0.93 site finds **no kudzu**. What should happen to that site?",
       hint = "Which labels teach a model the most: the ones it already gets right, or its mistakes?",
       success = "Right. The model's mistakes are some of the most useful labels. That's the relabel and refit steps of the loop."),
  list(type = "choice", answer = "again", choices = c("Done: the model is finished" = "done", "Predict again, and choose the next sites to check" = "again"),
       prompt = "After refitting, what comes next?",
       hint = "Is the loop a straight line or a circle?",
       success = "Right: it's a loop. Each pass, the model gets a little better where it was weakest.")
)

# ===========================================================================
# Module 15: evaluating a classifier
# ===========================================================================

ML_SCORES <- data.frame(
  score = c(0.92, 0.85, 0.71, 0.55, 0.38, 0.66, 0.47, 0.30, 0.18, 0.08),
  truth = c(1, 1, 1, 1, 1, 0, 0, 0, 0, 0)
)

ml_confusion <- function(cutoff) {
  flag <- ML_SCORES$score >= cutoff
  c(TP = sum(flag & ML_SCORES$truth == 1), FP = sum(flag & ML_SCORES$truth == 0),
    FN = sum(!flag & ML_SCORES$truth == 1), TN = sum(!flag & ML_SCORES$truth == 0))
}

ml_threshold_render <- function(st) {
  d <- ML_SCORES
  d$class <- ml_class_label(d$truth)
  d$row <- ifelse(d$truth == 1, 1, 0)
  g <- ggplot(d, aes(score, row))
  if (nrow(st$points) > 0) {
    cut <- st$points$x[1]
    g <- g + annotate("rect", xmin = cut, xmax = 1, ymin = -0.5, ymax = 1.5, fill = ML_MARK, alpha = 0.3) +
      geom_vline(xintercept = cut, color = ML_DATA2, linewidth = 1.2) +
      annotate("text", x = cut + 0.01, y = 1.42, label = sprintf("cutoff %.2f: flag everything to the right", cut), hjust = 0, size = 3.5)
  }
  g + geom_point(aes(color = class, shape = class), size = 4.5) +
    geom_text(aes(label = format(score)), nudge_y = -0.22, size = 3.2) +
    scale_y_continuous(breaks = c(0, 1), labels = c("really not kudzu", "really kudzu")) +
    scale_color_manual(values = c(Kudzu = ML_KUDZU, `Not kudzu` = ML_NOT)) +
    coord_cartesian(xlim = c(0, 1), ylim = c(-0.5, 1.5)) +
    labs(x = "model's score", y = NULL, color = NULL, shape = NULL, subtitle = "Click on the score line to set your cutoff.") +
    ml_theme()
}

ml_threshold_check <- function(st) {
  if (nrow(st$points) == 0) return(ml_fail("Click on the plot to set your cutoff first."))
  cut <- st$points$x[1]
  summary <- sprintf("Student's cutoff: %.3f", cut)
  cm <- ml_confusion(cut)
  counts <- st$tables[[1]][, 2]
  rates <- st$tables[[2]][, 2]
  if (anyNA(counts) || anyNA(rates)) return(ml_fail("Fill in every empty cell in both tables.", summary))
  if (cm["TP"] + cm["FP"] == 0) return(ml_fail("At that cutoff nothing gets flagged, so precision can't even be computed. Move the cutoff left.", summary))
  bad <- which(counts != cm)
  if (length(bad) > 0) return(ml_fail(sprintf("Recount %s for your cutoff: flagged means a score at or above the cutoff.", paste(names(cm)[bad], collapse = ", ")), summary))
  target <- c((cm["TP"] + cm["TN"]) / 10, cm["TP"] / (cm["TP"] + cm["FP"]), cm["TP"] / (cm["TP"] + cm["FN"]))
  bad <- ml_rows_off(rates, target, 0.01)
  if (length(bad) > 0) return(ml_fail(sprintf("Check %s, using your four counts and the formula in that row.", paste(c("accuracy", "precision", "recall")[bad], collapse = " and ")), summary))
  if (cm["TP"] < 4) return(ml_fail(sprintf("Your table is right, but this cutoff only catches %d of the 5 kudzu patches. The crew needs at least 4 -- move the cutoff.", cm["TP"]), summary))
  if (cm["FP"] > 1) return(ml_fail(sprintf("Your table is right, and you catch %d kudzu patches -- but the crew would also visit %d sites with no kudzu. You can still catch 4 with fewer wasted trips. Try moving the cutoff up.", cm["TP"], cm["FP"]), summary))
  ml_pass("Right: catching 4 of 5 kudzu patches costs one wasted trip. Precision 0.8 and recall 0.8. Notice that the model didn't change at all -- only the cutoff did. Choosing it is a decision about what mistakes cost, not a math fact.", summary)
}

ML_SPECS$threshold <- list(
  mode = "points", max_points = 1,
  plot_width = 640, plot_height = 300,
  tables = list(
    list(caption = "Counts at your cutoff", data = data.frame(
      count = c("TP: kudzu, flagged", "FP: not kudzu, flagged", "FN: kudzu, missed", "TN: not kudzu, not flagged"), value = NA
    )),
    list(caption = "Rates at your cutoff (2 decimals)", data = data.frame(
      measure = c("Accuracy = (TP + TN) / 10", "Precision = TP / (TP + FP)", "Recall = TP / (TP + FN)"), value = NA
    ))
  ),
  render = ml_threshold_render,
  check = ml_threshold_check
)

# --- ROC curve ---------------------------------------------------------------------
ML_ROC_CUTS <- c(0.8, 0.5, 0.2)
ML_ROC <- t(sapply(ML_ROC_CUTS, function(cc) {
  cm <- ml_confusion(cc)
  c(TP = unname(cm["TP"]), FP = unname(cm["FP"]), TPR = unname(cm["TP"]) / 5, FPR = unname(cm["FP"]) / 5)
}))
ML_AUC <- mean(outer(ML_SCORES$score[ML_SCORES$truth == 1], ML_SCORES$score[ML_SCORES$truth == 0], ">"))

ml_roc_render <- function(st) {
  g <- ggplot() +
    geom_abline(intercept = 0, slope = 1, linetype = "dashed", color = ML_SOFT) +
    annotate("text", x = 0.72, y = 0.62, label = "guessing", angle = 45, color = ML_SOFT, size = 3.5)
  if (isTRUE(st$passed)) {
    curve <- rbind(c(0, 0), ML_ROC[order(ML_ROC[, "FPR"], ML_ROC[, "TPR"]), c("FPR", "TPR")], c(1, 1))
    cd <- data.frame(FPR = curve[, 1], TPR = curve[, 2])
    g <- g + geom_area(data = cd, aes(FPR, TPR), fill = ML_DATA, alpha = 0.15) +
      geom_line(data = cd, aes(FPR, TPR), color = ML_DATA, linewidth = 1.1) +
      annotate("text", x = 0.6, y = 0.3, label = sprintf("area under the curve = %.2f", ML_AUC), size = 4)
  }
  g + geom_point(data = st$points, aes(x, y), shape = 21, size = 3.8, fill = ML_MARK, color = ML_DATA2) +
    coord_fixed(xlim = c(0, 1), ylim = c(0, 1)) +
    labs(x = "false positive rate (FPR)", y = "true positive rate (TPR)", subtitle = "Plot your three (FPR, TPR) points: click at each one.") +
    ml_theme()
}

ml_roc_check <- function(st) {
  m <- st$tables[[1]]
  if (anyNA(m[, 2:5])) return(ml_fail("Fill in every empty cell in the table first."))
  for (col in 1:4) {
    bad <- ml_rows_off(m[, col + 1], ML_ROC[, col], 0.01)
    if (length(bad) > 0) {
      hint <- c(TP = "count the kudzu with a score at or above the cutoff",
                FP = "count the not-kudzu with a score at or above the cutoff",
                TPR = "TPR = TP / 5 (there are 5 real kudzu)",
                FPR = "FPR = FP / 5 (there are 5 real not-kudzu)")[col]
      return(ml_fail(sprintf("Check %s for cutoff %s: %s.", colnames(ML_ROC)[col], paste(ML_ROC_CUTS[bad], collapse = " and "), hint)))
    }
  }
  p <- st$points
  if (nrow(p) < 3) return(ml_fail("Your table is right. Now plot all three points on the chart."))
  hit <- sapply(seq_len(nrow(ML_ROC)), function(k) any(sqrt((p$x - ML_ROC[k, "FPR"])^2 + (p$y - ML_ROC[k, "TPR"])^2) < 0.06))
  if (!all(hit)) return(ml_fail(sprintf("Your table is right. Check where you plotted the point for cutoff %s: FPR goes across, TPR goes up.", paste(ML_ROC_CUTS[!hit], collapse = " and "))))
  ml_pass(sprintf(
    "Right. Joining the points gives the ROC curve: every cutoff's trade-off at once. The area under it, %.2f, is the chance the model scores a random kudzu pixel higher than a random non-kudzu one. 0.5 is guessing, 1 is perfect.",
    ML_AUC
  ))
}

ML_SPECS$roc <- list(
  mode = "points", max_points = 3,
  plot_width = 470, plot_height = 470,
  tables = list(list(
    caption = "Three cutoffs (same 10 pixels as the last exercise)",
    data = data.frame(cutoff = ML_ROC_CUTS, TP = NA, FP = NA, `TPR = TP / 5` = NA, `FPR = FP / 5` = NA, check.names = FALSE)
  )),
  render = ml_roc_render,
  check = ml_roc_check
)


# --- Module 15 "Try it together" steps (guided_steps_ui()) ------------------
# Numbers differ from both the worked examples and the graded exercises.

ML_GUIDED$confusion <- list(
  list(type = "number", answer = 16,
       prompt = "A forest has **400** sites, and **20** of them have kudzu. A model flags **30** sites, and **16** of those really have kudzu. How many **true positives** (TP: kudzu, flagged) are there?",
       hint = "How many flagged sites really have kudzu?",
       success = "Right: 16."),
  list(type = "number", answer = 14,
       prompt = "How many **false positives** (FP: flagged, but no kudzu)?",
       hint = "30 flagged, and 16 of them have kudzu.",
       success = "Right: 30 - 16 = 14 false alarms."),
  list(type = "number", answer = 4,
       prompt = "How many **false negatives** (FN: kudzu, but missed)?",
       hint = "20 kudzu sites in all, and 16 were caught.",
       success = "Right: 20 - 16 = 4 misses."),
  list(type = "number", answer = 366,
       prompt = "How many **true negatives** (TN: no kudzu, not flagged)?",
       hint = "Everything else: 400 - 16 - 14 - 4.",
       success = "Right: 366. The four counts add up to all 400 sites."),
  list(type = "number", answer = 0.955, tol = 0.002,
       prompt = "What is the model's **accuracy**, (TP + TN) / 400? (3 decimals)",
       hint = "(16 + 366) / 400.",
       success = "Right: 382 / 400 = 0.955."),
  list(type = "number", answer = 0.95, tol = 0.002,
       prompt = "A lazy 'model' says **not kudzu** for every site. What's its accuracy?",
       hint = "It's right on every site without kudzu: 380 of the 400.",
       success = "Right: 0.950. That's almost the same as the real model's 0.955, and the lazy one never finds a single patch. Accuracy barely notices the 16 patches the real model caught.")
)

ML_GUIDED$cutoff <- list(
  list(type = "number", answer = 3,
       prompt = "Eight sites. The kudzu sites scored **0.95, 0.75, 0.65 and 0.3**. The sites without kudzu scored **0.8, 0.5, 0.25 and 0.1**. With a cutoff of **0.6**, how many true positives (TP) are there?",
       hint = "Count the kudzu sites scoring 0.6 or more.",
       success = "Right: 0.95, 0.75 and 0.65."),
  list(type = "number", answer = 1,
       prompt = "How many false positives (FP)?",
       hint = "Count the sites without kudzu scoring 0.6 or more.",
       success = "Right: just the 0.8 site."),
  list(type = "number", answer = 0.75,
       prompt = "What is the **precision**, TP / (TP + FP)?",
       hint = "3 / (3 + 1).",
       success = "Right: 0.75. Three of every four trips find kudzu."),
  list(type = "number", answer = 0.75,
       prompt = "What is the **recall**, TP / (TP + FN)?",
       hint = "The one kudzu site missed is the one at 0.3, so FN = 1.",
       success = "Right: 3 / 4 = 0.75. Three of the four kudzu sites are caught."),
  list(type = "number", answer = 0.57,
       prompt = "Lower the cutoff to **0.2**. Now all 4 kudzu sites are flagged, and so are the 0.8, 0.5 and 0.25 sites. What is the precision now? (2 decimals)",
       hint = "4 / (4 + 3).",
       success = "Right: 4 / 7 ≈ 0.57. Recall went up to 1, and precision went down."),
  list(type = "choice", answer = "trade", choices = c("Raises both precision and recall" = "both", "Raises recall and lowers precision" = "trade", "Changes the model" = "model"),
       prompt = "So lowering the cutoff...",
       hint = "Compare the two cutoffs: recall went from 0.75 to 1, and precision from 0.75 to 0.57.",
       success = "Right. The model didn't change; only the cutoff moved. Every cutoff is a trade between misses and false alarms.")
)

ML_GUIDED$calibration <- list(
  list(type = "number", answer = 0.3,
       prompt = "Of **60** pixels the model scored about **0.3**, **18** really have kudzu. What share is that?",
       hint = "18 / 60.",
       success = "Right: 0.3."),
  list(type = "choice", answer = "yes", choices = c("Yes" = "yes", "No" = "no"),
       prompt = "Is the model calibrated around a score of 0.3?",
       hint = "Does a score of 0.3 match how often kudzu really turned up?",
       success = "Right: a score of 0.3 really does mean kudzu about 30% of the time."),
  list(type = "number", answer = 0.6,
       prompt = "Of **80** pixels scored about **0.9**, **48** really have kudzu. What share is that?",
       hint = "48 / 80.",
       success = "Right: 0.6."),
  list(type = "choice", answer = "over", choices = c("Calibrated" = "cal", "Too confident: 0.9 really means about 60%" = "over", "Not confident enough" = "under"),
       prompt = "So around a score of 0.9, the model is...",
       hint = "Compare the score, 0.9, with the share that really had kudzu.",
       success = "Right. Its high scores are too high. Adding up those scores to estimate infested area would overestimate it."),
  list(type = "choice", answer = "yes", choices = c("Yes" = "yes", "No" = "no"),
       prompt = "Can its scores still be used to **rank** pixels, from most to least likely kudzu?",
       hint = "Which pixels had kudzu more often: the ones scored 0.9, or the ones scored 0.3?",
       success = "Right: 0.9 pixels still had kudzu more often (60%) than 0.3 pixels (30%). The ranking holds; only the exact numbers are off.")
)

ML_GUIDED$roc15 <- list(
  list(type = "number", answer = 0.75,
       prompt = "Back to the eight sites (kudzu scored **0.95, 0.75, 0.65, 0.3**; no kudzu scored **0.8, 0.5, 0.25, 0.1**). At a cutoff of **0.6**, TP = 3. What is the **true positive rate**, TP / 4?",
       hint = "3 / 4.",
       success = "Right: 0.75."),
  list(type = "number", answer = 0.25,
       prompt = "FP = 1. What is the **false positive rate**, FP / 4?",
       hint = "1 / 4.",
       success = "Right: 0.25. So this cutoff's point on the ROC curve is (0.25, 0.75): 0.25 across, 0.75 up."),
  list(type = "number", answer = 16,
       prompt = "AUC is the chance that a random kudzu site outscores a random site without kudzu. With 4 of each, how many **pairs** (one kudzu site, one without) are there?",
       hint = "4 × 4.",
       success = "Right: 16 pairs."),
  list(type = "number", answer = 12,
       prompt = "In how many of those 16 pairs does the **kudzu** site have the higher score?",
       hint = "One kudzu site at a time: 0.95 beats all 4; 0.75 beats 3 (all but 0.8). Now do 0.65 and 0.3.",
       success = "Right: 4 + 3 + 3 + 2 = 12."),
  list(type = "number", answer = 0.75,
       prompt = "What is the AUC (pairs the kudzu site wins / all pairs)?",
       hint = "12 / 16.",
       success = "Right: 0.75. A random kudzu site outscores a random site without kudzu three times out of four.")
)

ML_GUIDED$report <- list(
  list(type = "choice", answer = "yes", choices = c("Yes" = "yes", "No" = "no"),
       prompt = "**Case:** a model sorts ponds into fish / no fish. About half the ponds have fish, and both mistakes cost about the same. Is accuracy a fair summary?",
       hint = "Accuracy misleads when one class is rare, or when one mistake costs much more. Is either true here?",
       success = "Right. With balanced classes and equal costs, accuracy is fine."),
  list(type = "choice", answer = "spatial", choices = c("0.95, from a random split of neighboring pixels" = "random", "0.90, from leaving one infestation out" = "spatial"),
       prompt = "**Second case:** model A has recall 0.95 on a random split of neighboring pixels. Model B has recall 0.90 when tested by leaving one infestation out. Which recall do you trust more?",
       hint = "Which test is closer to how the model will be used, on a patch it has never seen?",
       success = "Right. A score is only as honest as the split behind it (Module 14)."),
  list(type = "choice", answer = "pr", choices = c("Nothing: accuracy says it all" = "nothing", "Precision and recall, since accuracy hides how the rare class does" = "pr"),
       prompt = "**Third case:** a manager asks for 'the accuracy' of a kudzu model. Kudzu covers 3% of the sites. What should you add?",
       hint = "What accuracy would a model get by saying 'not kudzu' everywhere?",
       success = "Right. A model that never finds kudzu would already score 97%, so accuracy alone can't show whether this one does.")
)

# Wrap every exercise plot's title and subtitle to its plot width.
for (nm in names(ML_SPECS)) {
  ML_SPECS[[nm]]$render <- local({
    draw <- ML_SPECS[[nm]]$render
    w <- ML_SPECS[[nm]]$plot_width
    function(st) ml_fit_labels(draw(st), w)
  })
}
