# Sensitivity and runtime study: cardinality-AR vs. logistic regression,
# varying n and the noise level.
# Reads nothing; writes results/sensitivity.csv (one row per setting: means
# and standard deviations over the replicates).
# Run from any folder:  Rscript run_sensitivity.R [reps] [out_dir]
# (default 100 replicates per setting, results/ next to this script; 20
# replicates for a quick test).
# Requires: dplyr.

suppressPackageStartupMessages(library(dplyr))
# Folder of this script, so that it runs from any working directory.
script_dir <- function() {
  file_arg <- grep("^--file=", commandArgs(FALSE), value = TRUE)
  if (length(file_arg) == 0) return(getwd())   # sourced interactively
  dirname(normalizePath(gsub("~+~", " ", sub("^--file=", "", file_arg),
                             fixed = TRUE)))
}
HERE <- script_dir()
source(file.path(HERE, "functions.R"))


# ---- Parameters ----

args       <- commandArgs(trailingOnly = TRUE)
N_REPS     <- if (length(args) >= 1) as.integer(args[1]) else 100
OUT_DIR    <- if (length(args) >= 2) args[2] else file.path(HERE, "results")
THETA      <- 0                                 # true threshold
TIMING_REPS <- 100   # calls averaged in each runtime measurement
N_GRID     <- c(50, 100, 201, 500, 1000, 5000)  # sample sizes
NOISE_GRID <- list(
  constant = c(0.05, 0.1, 0.25, 0.4),           # p     (paper: 0.1, 0.4)
  logistic = c(0.5, 1, 2, 3)                    # s     (paper: 1, 3)
)
# Replicate r always uses set.seed(r), whatever the model, noise level and n:
# results are reproducible and settings are compared on the same random numbers.


# ---- One replicate ----

seconds <- function() proc.time()[["elapsed"]]

# Calls f() TIMING_REPS times; returns the result of the last call and the
# mean time per call in ms. proc.time() only resolves whole milliseconds,
# which is too coarse to time a single call.
time_per_call <- function(f) {
  t0 <- seconds()
  for (r in seq_len(TIMING_REPS)) result <- f()
  list(result = result, ms = 1000 * (seconds() - t0) / TIMING_REPS)
}

# One simulated data set: coverage and accuracy of each method, and runtimes
# in milliseconds (mean per call over TIMING_REPS calls). Returns a one-row
# data frame.
run_replicate <- function(error_model, noise_level, n, replicate) {
  set.seed(replicate)
  error_params <- if (error_model == "constant") list(epsilon = noise_level)
                  else list(scale = noise_level)
  raw <- generate_data(n, THETA, error_model, error_params)

  # AR timing includes the sort.
  ar_run <- time_per_call(function() {
    d <- raw[order(raw$x), ]
    list(d = d, ar = cardinality_ar(d))
  })
  d  <- ar_run$result$d
  ar <- ar_run$result$ar

  x_pred <- midpoints(d$x)
  truth  <- true_label(x_pred, THETA)

  logistic_run <- time_per_call(function() logistic_classify(d, x_pred))
  logistic <- logistic_run$result

  # Logistic labels restricted to the points where AR deduces a label.
  logistic_on_ar_points <- ifelse(is.na(ar), NA, logistic$label)

  data.frame(
    error_model = error_model, noise_level = noise_level, n = n,
    replicate = replicate,
    ar_coverage = mean(!is.na(ar)),
    ar_accuracy = accuracy(ar, truth),
    logistic_accuracy = accuracy(logistic$label, truth),
    logistic_accuracy_on_ar_points = accuracy(logistic_on_ar_points, truth),
    ar_time_ms = ar_run$ms, logistic_time_ms = logistic_run$ms
  )
}


# ---- Summary ----

# Mean over replicates for each setting (error model x noise level x n);
# also the standard deviation for coverage and accuracies.
summarise_replicates <- function(res) {
  res %>%
    group_by(error_model, noise_level, n) %>%
    summarise(
      ar_coverage_mean = mean(ar_coverage), ar_coverage_sd = sd(ar_coverage),
      ar_accuracy_mean = mean(ar_accuracy, na.rm = TRUE),
      ar_accuracy_sd = sd(ar_accuracy, na.rm = TRUE),
      logistic_accuracy_mean = mean(logistic_accuracy),
      logistic_accuracy_sd = sd(logistic_accuracy),
      logistic_accuracy_on_ar_points_mean =
        mean(logistic_accuracy_on_ar_points, na.rm = TRUE),
      logistic_accuracy_on_ar_points_sd =
        sd(logistic_accuracy_on_ar_points, na.rm = TRUE),
      ar_time_ms_mean = mean(ar_time_ms),
      logistic_time_ms_mean = mean(logistic_time_ms),
      .groups = "drop")
}


# ---- Run ----

# One row per run; replicate varies fastest, then n, then noise, then model.
grid <- do.call(rbind, lapply(names(NOISE_GRID), function(error_model) {
  expand.grid(replicate = seq_len(N_REPS), n = N_GRID,
              noise_level = NOISE_GRID[[error_model]],
              error_model = error_model, stringsAsFactors = FALSE)
}))
cat(sprintf("Running %d simulations (%d settings x %d replicates)...\n",
            nrow(grid), nrow(grid) / N_REPS, N_REPS))
replicates <- bind_rows(lapply(seq_len(nrow(grid)), function(i) {
  with(grid[i, ], run_replicate(error_model, noise_level, n, replicate))
}))
summary_table <- summarise_replicates(replicates)

dir.create(OUT_DIR, showWarnings = FALSE, recursive = TRUE)
write.csv(summary_table, file.path(OUT_DIR, "sensitivity.csv"),
          row.names = FALSE)

options(width = 100)
cat("\nMeans over replicates (runtimes in ms per call):\n")
print(as.data.frame(summary_table %>% select(
  error_model, noise_level, n, ar_coverage_mean, ar_accuracy_mean,
  logistic_accuracy_mean, logistic_accuracy_on_ar_points_mean,
  ar_time_ms_mean, logistic_time_ms_mean)), digits = 3)
