# R/test_ml_modules.R
# Checks every machine-learning draw-and-compute exercise without running the
# app: for each spec in ML_SPECS, a fully correct state must pass, an empty
# state and a realistic wrong state must fail, and render() must build a plot
# for both. Also builds every look-only visual and the climbing-car plot, and
# runs the sepia lm() code-exercise grader.
#
# Run from the r-tutor-app folder:
#   Rscript R/test_ml_modules.R

source("R/ml_modules.R")

failures <- character(0)
expect <- function(ok, what) {
  if (!isTRUE(ok)) failures <<- c(failures, what)
  cat(if (isTRUE(ok)) "  ok   " else "  FAIL ", what, "\n", sep = "")
}

blank_tables <- function(spec) {
  lapply(spec$tables, function(tb) matrix(NA_real_, nrow(tb$data), ncol(tb$data)))
}

state <- function(spec, points = data.frame(x = numeric(0), y = numeric(0)), selected = integer(0),
                  tables = blank_tables(spec), choice = NULL, locked = FALSE, revealed = FALSE, passed = FALSE) {
  list(points = points, selected = selected, tables = tables, choice = choice, locked = locked, revealed = revealed, passed = passed)
}

builds <- function(g) {
  ok <- tryCatch({
    grDevices::png(tempfile(fileext = ".png"), width = 700, height = 500)
    on.exit(grDevices::dev.off(), add = TRUE)
    print(g)
    TRUE
  }, error = function(e) {
    cat("    error: ", conditionMessage(e), "\n", sep = "")
    FALSE
  })
  ok
}

# Correct and wrong states for each exercise ---------------------------------
cases <- list()

cases$best_line <- local({
  sp <- ML_SPECS$best_line
  pts <- data.frame(x = c(1, 6), y = c(1.467 + 1.2, 1.467 + 7.2))
  ln <- ml_line_from_points(pts)
  pred <- ln$a + ln$b * ML_LINE$x
  t <- blank_tables(sp)
  t[[1]][1:6, 3] <- pred
  t[[1]][1:6, 4] <- ML_LINE$y - pred
  t[[1]][1:6, 5] <- (ML_LINE$y - pred)^2
  t[[1]][7, 5] <- sum((ML_LINE$y - pred)^2)
  # wrong: a flat line with a correctly filled table -- right table, bad line
  wp <- data.frame(x = c(1, 6), y = c(5, 5))
  wl <- ml_line_from_points(wp)
  wpred <- wl$a + wl$b * ML_LINE$x
  w <- blank_tables(sp)
  w[[1]][1:6, 3] <- wpred
  w[[1]][1:6, 4] <- ML_LINE$y - wpred
  w[[1]][1:6, 5] <- (ML_LINE$y - wpred)^2
  w[[1]][7, 5] <- sum((ML_LINE$y - wpred)^2)
  list(right = state(sp, points = pts, tables = t), wrong = state(sp, points = wp, tables = w))
})

cases$logistic <- local({
  sp <- ML_SPECS$logistic
  t <- blank_tables(sp)
  t[[1]][, 5] <- ML_LOGIT$score
  t[[1]][, 6] <- ML_LOGIT$prob
  t[[1]][, 7] <- ML_LOGIT$pred
  t[[2]][1, 2] <- 1
  pts <- data.frame(x = c(0.2, 1.8), y = c(3.6, 0.4))
  w <- t
  w[[2]][1, 2] <- 0
  list(right = state(sp, points = pts, tables = t), wrong = state(sp, points = pts, tables = w))
})

cases$tree_split <- local({
  sp <- ML_SPECS$tree_split
  t <- blank_tables(sp)
  t[[1]][, 2:3] <- ml_tree_counts("summer", 0.55)
  t[[2]][, 2] <- c(2, 0)
  # wrong: a winter split with correct counts -- leaves 3 mistakes
  w <- blank_tables(sp)
  w[[1]][, 2:3] <- ml_tree_counts("winter", 0.6)
  w[[2]][, 2] <- c(3, 0)
  list(right = state(sp, points = data.frame(x = 0.55, y = 0.5), tables = t, choice = "summer"),
       wrong = state(sp, points = data.frame(x = 0.5, y = 0.6), tables = w, choice = "winter"))
})

cases$forest <- local({
  sp <- ML_SPECS$forest
  t <- blank_tables(sp)
  t[[1]][, 2:5] <- ML_FOREST_VOTES
  t[[2]][1:4, 6] <- ML_FOREST_OOB$vote
  t[[2]][1:4, 7] <- ML_FOREST_OOB$right
  t[[2]][5, 7] <- ML_FOREST_OOB_ERROR
  # wrong: picked the 'Kudzu' leaf in tree 3 instead of the one P reaches
  wrong_sel <- c(ML_FOREST_P_LEAVES[1:2], which(ML_FOREST_LEAVES$x == 8.9))
  list(right = state(sp, selected = ML_FOREST_P_LEAVES, tables = t), wrong = state(sp, selected = wrong_sel, tables = t))
})

cases$forward_pass <- local({
  sp <- ML_SPECS$forward_pass
  t <- blank_tables(sp)
  t[[1]][, 2] <- ML_NN_SUMS
  t[[1]][, 3] <- ML_NN_RELU
  t[[2]][, 2] <- c(ML_NN_OUT, ML_NN_OUT_LINEAR)
  # wrong: forgot ReLU (negative sum passed on)
  w <- t
  w[[1]][, 3] <- ML_NN_SUMS
  list(right = state(sp, selected = 2L, tables = t), wrong = state(sp, selected = 2L, tables = w))
})

cases$gradient <- local({
  sp <- ML_SPECS$gradient
  t <- blank_tables(sp)
  t[[1]][2:4, 2] <- ML_GD_SMALL[2:4, 1]
  t[[1]][, 3:5] <- ML_GD_SMALL[, 2:4]
  t[[2]][2, 2] <- ML_GD_BIG[2, 1]
  t[[2]][, 3:5] <- ML_GD_BIG[, 2:4]
  # wrong: added the change instead of subtracting it
  w <- t
  w[[1]][1, 5] <- ML_GD_SMALL[1, 1] + ML_GD_SMALL[1, 3]
  pts <- data.frame(x = 2.5, y = 3)
  list(right = state(sp, points = pts, tables = t, locked = TRUE), wrong = state(sp, points = pts, tables = w, locked = TRUE))
})

cases$sepia <- local({
  sp <- ML_SPECS$sepia
  t <- blank_tables(sp)
  t[[1]][, 5:7] <- as.matrix(ML_PICTURE[ML_SEPIA_TABLE_CELLS, c("sR", "sG", "sB")])
  caps <- which(ML_PICTURE$caps)
  # wrong: also selected the light-gray haze pixel, which stays under 255
  haze <- which(ML_PICTURE$name == "haze")
  list(right = state(sp, selected = caps, tables = t), wrong = state(sp, selected = sort(c(caps, haze)), tables = t))
})

cases$kernel <- local({
  sp <- ML_SPECS$kernel
  t <- blank_tables(sp)
  t[[1]][, 2] <- ML_KERNEL_OUT[ML_KERNEL_TABLE_CELLS]
  sel <- which(as.vector(t(ML_KERNEL_OUT)) >= ML_KERNEL_EDGE)
  # wrong: window applied flipped (sign error)
  w <- t
  w[[1]][, 2] <- -ML_KERNEL_OUT[ML_KERNEL_TABLE_CELLS]
  list(right = state(sp, selected = sel, tables = t), wrong = state(sp, selected = sel, tables = w))
})

cases$bucket <- local({
  sp <- ML_SPECS$bucket
  t <- blank_tables(sp)
  t[[1]][2:6, 3] <- ML_BUCKET[2:6, 1]
  t[[1]][, 4:7] <- ML_BUCKET[, 2:5]
  t[[2]][1, 2] <- ML_BUCKET_PEAK
  # wrong: peak flow placed at the step with the most rain
  w <- t
  w[[2]][1, 2] <- 3
  pts <- data.frame(x = 1:6, y = c(1, 3, 6, 4, 2, 2))
  list(right = state(sp, points = pts, tables = t, locked = TRUE), wrong = state(sp, points = pts, tables = w, locked = TRUE))
})

cases$attention <- local({
  sp <- ML_SPECS$attention
  t <- blank_tables(sp)
  t[[1]][, 4] <- ML_ATTN$weight
  t[[2]][, 2] <- c(sum(ML_ATTN$score), ML_ATTN_AVG)
  pts <- data.frame(x = 1:5, y = ML_ATTN$weight)
  # wrong: plain average instead of weighted
  w <- t
  w[[2]][2, 2] <- mean(ML_ATTN$flow)
  list(right = state(sp, points = pts, tables = t), wrong = state(sp, points = pts, tables = w))
})

cases$neighbors <- local({
  sp <- ML_SPECS$neighbors
  t <- blank_tables(sp)
  t[[1]][, 4] <- ML_NB_POINTS$dist[ML_NB_TABLE]
  # wrong: D1 instead of K2 (the near tie)
  wrong_sel <- sort(c(setdiff(ML_NB_NEAREST, 2), 7))
  list(right = state(sp, selected = sort(ML_NB_NEAREST), tables = t, choice = "kudzu"),
       wrong = state(sp, selected = wrong_sel, tables = t, choice = "kudzu"))
})

cases$change <- local({
  sp <- ML_SPECS$change
  t <- blank_tables(sp)
  t[[1]][, 6] <- ML_CHANGE$dist
  sel <- which(ML_CHANGE$dist > ML_CHANGE_CUTOFF)
  list(right = state(sp, selected = sel, tables = t), wrong = state(sp, selected = sel[-1], tables = t))
})

cases$overfit <- local({
  sp <- ML_SPECS$overfit
  t <- blank_tables(sp)
  t[[1]][, 4] <- ML_OVERFIT$gap
  t[[2]][1, 2] <- ML_OVERFIT_BEST
  # wrong: chose the level with the lowest training error
  w <- t
  w[[2]][1, 2] <- 6
  pts <- data.frame(x = 1:6, y = c(10, 8, 6, 5, 4, 3))
  list(right = state(sp, points = pts, tables = t, locked = TRUE), wrong = state(sp, points = pts, tables = w, locked = TRUE))
})

cases$blocks <- local({
  sp <- ML_SPECS$blocks
  t <- blank_tables(sp)
  means <- colMeans(ML_BLOCKS_TABLE)
  t[[1]][, 5] <- means
  t[[2]][1, 2] <- means[1] - means[2]
  # wrong: a random-looking test set that splits clusters
  list(right = state(sp, selected = 1:6, tables = t), wrong = state(sp, selected = c(1, 3, 8, 10, 14, 16), tables = t))
})

cases$threshold <- local({
  sp <- ML_SPECS$threshold
  cut <- 0.5
  cm <- ml_confusion(cut)
  t <- blank_tables(sp)
  t[[1]][, 2] <- cm
  t[[2]][, 2] <- c((cm["TP"] + cm["TN"]) / 10, cm["TP"] / (cm["TP"] + cm["FP"]), cm["TP"] / (cm["TP"] + cm["FN"]))
  # wrong: a very low cutoff with a correct table -- too many wasted trips
  wc <- 0.25
  wm <- ml_confusion(wc)
  w <- blank_tables(sp)
  w[[1]][, 2] <- wm
  w[[2]][, 2] <- c((wm["TP"] + wm["TN"]) / 10, wm["TP"] / (wm["TP"] + wm["FP"]), wm["TP"] / (wm["TP"] + wm["FN"]))
  list(right = state(sp, points = data.frame(x = cut, y = 0.5), tables = t), wrong = state(sp, points = data.frame(x = wc, y = 0.5), tables = w))
})

cases$roc <- local({
  sp <- ML_SPECS$roc
  t <- blank_tables(sp)
  t[[1]][, 2:5] <- ML_ROC
  pts <- data.frame(x = ML_ROC[, "FPR"], y = ML_ROC[, "TPR"])
  # wrong: TPR and FPR swapped when plotting
  list(right = state(sp, points = pts, tables = t), wrong = state(sp, points = data.frame(x = pts$y, y = pts$x), tables = t))
})

# Run them ---------------------------------------------------------------------
expect(setequal(names(cases), names(ML_SPECS)), "every spec has a test case")

for (nm in names(ML_SPECS)) {
  cat("\n", nm, "\n", sep = "")
  sp <- ML_SPECS[[nm]]
  cs <- cases[[nm]]
  empty <- state(sp)
  r0 <- tryCatch(sp$check(empty), error = function(e) list(passed = NA, message = conditionMessage(e)))
  expect(identical(r0$passed, FALSE), "empty state fails")
  r1 <- tryCatch(sp$check(cs$right), error = function(e) list(passed = NA, message = conditionMessage(e)))
  expect(isTRUE(r1$passed), paste("correct state passes --", substr(r1$message, 1, 90)))
  r2 <- tryCatch(sp$check(cs$wrong), error = function(e) list(passed = NA, message = conditionMessage(e)))
  expect(identical(r2$passed, FALSE), paste("wrong state fails --", substr(r2$message, 1, 90)))
  expect(builds(sp$render(empty)), "renders empty")
  done <- cs$right
  done$locked <- TRUE
  done$revealed <- TRUE
  done$passed <- TRUE
  expect(builds(sp$render(done)), "renders finished")
  expect(is.character(r1$message) && nchar(r1$message) > 0, "has a message")
}

cat("\nvisuals\n")
viz <- c("ml_viz_line_parts", "ml_viz_outlier", "ml_viz_bowl", "ml_viz_neuron", "ml_viz_lasso", "ml_viz_mixed",
         "ml_viz_checkerboard", "ml_viz_boosting", "ml_viz_importance", "ml_viz_shap", "ml_viz_relu",
         "ml_viz_training_curves", "ml_viz_unet_yolo", "ml_viz_diffusion", "ml_viz_forecast", "ml_viz_pca",
         "ml_viz_kmeans", "ml_viz_cv", "ml_viz_splits")
for (v in viz) expect(builds(get(v)()), v)
expect(builds(ml_mountain_plot(2, 0.5, FALSE)), "mountain plot, one start")
expect(builds(ml_mountain_plot(2, 0.5, TRUE)), "mountain plot, restarts")
expect(abs(tail(ml_mountain_climb(2, 0.5), 1) - 7.9) > 1, "car from 2 stops on a side hill")

cat("\nsepia lm() code exercise\n")
env <- new.env()
assign("sepia_pairs", ML_SEPIA_PAIRS, envir = env)
good_code <- "model <- lm(new_R ~ R + G + B, data = sepia_pairs)\ncoef(model)"
good <- eval(parse(text = good_code), envir = env)
expect(isTRUE(evaluate_learn_sepia_exercise(good_code, good, env, "check")$passed), "right formula passes")
bad_code <- "model <- lm(R ~ new_R + G + B, data = sepia_pairs)\ncoef(model)"
bad <- eval(parse(text = bad_code), envir = env)
expect(identical(evaluate_learn_sepia_exercise(bad_code, bad, env, "check")$passed, FALSE), "flipped formula fails")

cat("\n")
if (length(failures) > 0) {
  cat(length(failures), "FAILED:\n", paste("-", failures, collapse = "\n"), "\n")
  quit(status = 1)
} else {
  cat("All machine learning exercise checks passed.\n")
}
