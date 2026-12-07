# Fits a Bayesian Mallows model (BayesMallows; footrule distance, Bernoulli
# error model) to each preference file, and computes the posterior probability
# that item i is ranked above item j, averaged over assessors and iterations.
# Reads the preference CSVs; writes <out>/mallows_<tag>.csv (item_i, item_j,
# mallows_probability; tag = file name without "preferences_" and ".csv") and
# <out>/mallows_times.csv (one row per file: file, mallows_time_s = fit plus
# probabilities, alpha_mean = posterior mean of alpha after burn-in).
# Run from any folder (out defaults to results/ next to this script):
#   Rscript run_mallows.R [out=DIR iterations=50000 burnin=10000 seed=123]
#     data/preferences_steps20.csv data/preferences_steps60.csv
# All files are fitted in one session with a single seed, in the order given.
# Requires: BayesMallows, dplyr, purrr, tidyr.

suppressPackageStartupMessages({
  library(BayesMallows)
  library(dplyr)
  library(purrr)
  library(tidyr)
})


# ---- Parameters ----

# Folder of this script, so that it runs from any working directory.
script_dir <- function() {
  file_arg <- grep("^--file=", commandArgs(FALSE), value = TRUE)
  if (length(file_arg) == 0) return(getwd())   # sourced interactively
  dirname(normalizePath(gsub("~+~", " ", sub("^--file=", "", file_arg),
                             fixed = TRUE)))
}

options <- list(out = file.path(script_dir(), "results"),
                iterations = "50000", burnin = "10000", seed = "123")
input_files <- character(0)
for (arg in commandArgs(trailingOnly = TRUE)) {
  key_value <- strsplit(arg, "=", fixed = TRUE)[[1]]
  if (length(key_value) == 1) {
    input_files <- c(input_files, arg)
  } else if (key_value[1] %in% names(options)) {
    options[[key_value[1]]] <- key_value[2]
  } else stop("Unknown argument: ", arg)
}
if (length(input_files) == 0) stop("Give at least one preference CSV.")
N_ITERATIONS <- as.integer(options$iterations)
BURNIN       <- as.integer(options$burnin)


# ---- Functions ----

# Posterior probabilities that item_i is ranked above item_j, from posterior
# samples of the augmented rankings after burn-in. Returns item_i, item_j
# (integers) and mallows_probability.
pairwise_probabilities <- function(samples) {
  wide <- samples %>%
    filter(iteration > BURNIN) %>%
    select(iteration, any_of("assessor"), item, value) %>%
    pivot_wider(names_from = item, values_from = value)
  items <- setdiff(names(wide), c("iteration", "assessor"))

  result <- expand_grid(item_i = items, item_j = items) %>%
    filter(item_i != item_j) %>%
    mutate(mallows_probability = map2_dbl(
      item_i, item_j, ~ mean(wide[[.x]] < wide[[.y]], na.rm = TRUE)))
  # BayesMallows names items "Item 1", "Item 2", ...; keep the numbers.
  result$item_i <- as.integer(gsub("[^0-9]", "", result$item_i))
  result$item_j <- as.integer(gsub("[^0-9]", "", result$item_j))
  result
}

seconds_since <- function(t0) {
  as.numeric(difftime(Sys.time(), t0, units = "secs"))
}

# Fits the model to one preference file. Returns the pairwise probabilities
# and a one-row data frame with sizes, runtimes and the posterior mean of alpha.
fit_one <- function(file, model_options, compute_options) {
  preferences <- read.csv(file)

  t0 <- Sys.time()
  fit <- compute_mallows(data = setup_rank_data(preferences = preferences),
                         model_options = model_options,
                         compute_options = compute_options,
                         progress_report = set_progress_report(verbose = FALSE))
  fit_time <- seconds_since(t0)

  t0 <- Sys.time()
  probabilities <- pairwise_probabilities(fit$augmented_data)
  probs_time <- seconds_since(t0)

  alpha <- fit$alpha$value[fit$alpha$iteration > BURNIN]
  list(probabilities = probabilities,
       times = data.frame(file = basename(file),
                          mallows_time_s = fit_time + probs_time,
                          alpha_mean = mean(alpha)))
}


# ---- Run ----

set.seed(as.integer(options$seed))
model_options <- set_model_options(metric = "footrule",
                                   error_model = "bernoulli")
compute_options <- set_compute_options(nmc = N_ITERATIONS, burnin = BURNIN,
                                       save_aug = TRUE, aug_thinning = 50)

dir.create(options$out, showWarnings = FALSE, recursive = TRUE)
all_times <- list()
for (file in input_files) {
  tag <- sub("\\.csv$", "", sub("^preferences_", "", basename(file)))
  result <- fit_one(file, model_options, compute_options)
  write.csv(result$probabilities,
            file.path(options$out, sprintf("mallows_%s.csv", tag)),
            row.names = FALSE)
  all_times[[tag]] <- result$times
  cat(sprintf("%s: %.1f s\n", tag, result$times$mallows_time_s))
}
write.csv(do.call(rbind, all_times),
          file.path(options$out, "mallows_times.csv"), row.names = FALSE)
