# Shared functions for the binary classification experiments: data generation,
# cardinality-AR deductions, logistic regression and evaluation.
# Sourced by run_experiment.R and run_sensitivity.R; reads and writes nothing.
# Setting (paper, Section 4): x on the real line, y in {0, 1}, monotone
# threshold rule y = 1(x > theta).


# ---- Data generation ----

# Probability of observing y = 1 at x under the given error model.
# "logistic": error probability sigma(-|x - theta| / s) =
#   1 / (1 + exp(|x - theta| / s)), with s = error_params$scale;
# "constant": error probability p everywhere, with p = error_params$epsilon
#   (the paper calls it p).
success_probability <- function(x, theta, error_model, error_params) {
  error_p <- switch(error_model,
    logistic = 1 / (1 + exp(abs(x - theta) / error_params$scale)),
    constant = rep(error_params$epsilon, length(x)),
    stop("error_model must be 'logistic' or 'constant'.")
  )
  ifelse(x < theta, error_p, 1 - error_p)
}

# n distinct points x ~ Uniform(theta - 10, theta + 10) with labels from the
# error model. Returns a data frame with columns x and y.
generate_data <- function(n, theta, error_model, error_params) {
  x <- runif(n, min = theta - 10, max = theta + 10)
  # runif() has 32-bit resolution, so large samples can contain ties (one in
  # the sensitivity study); only the duplicates are redrawn, so data without
  # ties are unchanged.
  while (anyDuplicated(x)) {
    dup <- duplicated(x)
    x[dup] <- runif(sum(dup), min = theta - 10, max = theta + 10)
  }
  prob <- success_probability(x, theta, error_model, error_params)
  data.frame(x = x, y = rbinom(n, size = 1, prob = prob))
}

# Midpoints between consecutive sorted points: the prediction points.
# Deductions are constant between two consecutive points, so these suffice.
midpoints <- function(x_sorted) {
  (x_sorted[-length(x_sorted)] + x_sorted[-1]) / 2
}


# ---- Cardinality-AR ----

# Size of the repair for each split i = 1..(n + 1), from labels sorted by x.
# Split i keeps the zeros among x_1..x_{i-1} and the ones among x_i..x_n,
# i.e. it is the paper's repair R_{x_{i-1}} (x_0 = any value below x_1).
# Moving from i to i + 1 changes the size by +1 if y_i = 0, -1 if y_i = 1,
# as in the paper: |R_{x_i}| = |R_{x_{i-1}}| + 1 if y_i = 0, - 1 if y_i = 1.
repair_sizes <- function(y_sorted) {
  n_ones <- sum(y_sorted == 1)
  n_ones + c(0, cumsum(ifelse(y_sorted == 0, 1, -1)))
}

# Cardinality-AR deductions at the midpoints (Proposition 4 of the paper:
# the deductions of Proposition 3, with l and u taken over the
# cardinality-maximal repairs R^C(D)). Returns the deductions (0, 1 or NA =
# abstain), one per midpoint. O(n) after sorting.
#
# Only the leftmost (l) and rightmost (u) cardinality-maximal repairs matter.
# Split i here is the paper's repair R_{x_{i-1}} (threshold between x_{i-1}
# and x_i), so the l and u below are the paper's l + 1 and u + 1.
# Cardinality-maximal repairs are inclusion-maximal, so by Proposition 2
# repair l ends on a zero (y_{l-1} = 0) and repair u starts on a one
# (y_u = 1). At the midpoint between x_k and x_{k+1}, AR deduces:
#   0 if k <= l - 2 (a kept zero lies to the right, among x_{k+1}..x_{l-1});
#   1 if k >= u     (a kept one lies to the left, among x_u..x_k);
#   otherwise it abstains.
cardinality_ar <- function(data_sorted) {
  # Thresholds lie between consecutive points, so x must be sorted and
  # distinct (with ties, a split could separate two equal x values).
  stopifnot(!is.unsorted(data_sorted$x, strictly = TRUE))
  size <- repair_sizes(data_sorted$y)
  optimal <- which(size == max(size))
  l <- min(optimal)
  u <- max(optimal)

  k <- seq_len(nrow(data_sorted) - 1)
  as.numeric(ifelse(k <= l - 2, 0, ifelse(k >= u, 1, NA)))
}


# ---- Logistic regression ----

# Logistic regression classifier: label 1 where the fitted P(Y = 1 | x) > 0.5.
# Returns the labels, the fitted probabilities and the glm fit at x_new.
logistic_classify <- function(data, x_new) {
  # glm warns about fitted probabilities of 0 or 1 when the classes are almost
  # separated (low noise); this is harmless for classification.
  fit <- suppressWarnings(glm(y ~ x, data = data, family = binomial))
  prob <- as.numeric(predict(fit, newdata = data.frame(x = x_new),
                             type = "response"))
  list(label = as.numeric(prob > 0.5), prob = prob, fit = fit)
}


# ---- Evaluation ----

# True label: 1 above the threshold theta, 0 otherwise.
true_label <- function(x, theta = 0) as.numeric(x > theta)

# Numbers of correct deductions, errors and abstentions (NA) against the truth.
evaluate_predictions <- function(predicted, truth) {
  c(correct     = sum(predicted == truth, na.rm = TRUE),
    errors      = sum(predicted != truth, na.rm = TRUE),
    abstentions = sum(is.na(predicted)))
}

# Share of correct predictions among those made (NA = abstention, not counted);
# NA if no prediction is made.
accuracy <- function(predicted, truth) {
  e <- evaluate_predictions(predicted, truth)
  if (e[["correct"]] + e[["errors"]] == 0) return(NA_real_)
  e[["correct"]] / (e[["correct"]] + e[["errors"]])
}

# Counts of (true label, predicted label) pairs; the predicted label is
# 0, 1 or "NA" (abstention). Pairs that never occur are kept with count 0.
confusion_counts <- function(predicted, truth) {
  lab <- function(v) {
    factor(ifelse(is.na(v), "NA", v), levels = c("0", "1", "NA"))
  }
  as.data.frame(
    table(truth = factor(truth, levels = c("0", "1")),
          predicted = lab(predicted)),
    responseName = "n")
}
