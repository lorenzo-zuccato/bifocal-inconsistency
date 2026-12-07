# Generates synthetic pairwise preference data: N assessors compare items 1..n,
# at several inconsistency levels (Leap&Shift steps per comparison; paper,
# Section 6: 20, 60, 100 steps = inconsistency levels 1-3).
# Reads nothing; writes <out>/preferences_steps<k>.csv (assessor, top_item,
# bottom_item) for each level k, and <out>/latent_rankings.csv if latent=TRUE.
# Run from any folder:  Rscript generate_data.R [option=value ...]
# Options (paper's values by default): n_assessors=200 n_items=20
# inconsistency_steps=20,60,100 comparisons_per_item=1.5
# heterogeneity_steps=50 seed=123 out=<data/ next to this script> latent=FALSE
# Items are 1..n; a ranking r has r[i] = rank of item i (1 = best).
# Requires: base R only.


# ---- Leap&Shift ----

# One Leap&Shift step: a random item moves to a new rank at most
# leap_size away, and the items in between shift by one. Returns a ranking.
leap_and_shift <- function(rank, leap_size) {
  n_items <- length(rank)
  u <- sample.int(n_items, 1)
  rank_u <- rank[u]
  reachable <- max(1, rank_u - leap_size):min(n_items, rank_u + leap_size)
  candidates <- setdiff(reachable, rank_u)
  if (length(candidates) == 0) return(rank)

  new_rank_u <- candidates[sample.int(length(candidates), 1)]
  new_rank <- rank
  if (new_rank_u > rank_u) {
    moved <- rank > rank_u & rank <= new_rank_u
    new_rank[moved] <- rank[moved] - 1
  } else {
    moved <- rank < rank_u & rank >= new_rank_u
    new_rank[moved] <- rank[moved] + 1
  }
  new_rank[u] <- new_rank_u
  new_rank
}

# Applies `steps` Leap&Shift steps to a ranking.
repeat_leap_and_shift <- function(rank, leap_size, steps) {
  for (j in seq_len(steps)) rank <- leap_and_shift(rank, leap_size)
  rank
}


# ---- Data generation ----

# Central rankings of the N assessors: `steps` Leap&Shift steps from the
# consensus ranking `rho` (the identity in the paper). More steps make the
# assessors more different from each other.
generate_assessor_rankings <- function(rho, N, leap_size, steps) {
  lapply(seq_len(N), function(i) repeat_leap_and_shift(rho, leap_size, steps))
}

# For each assessor, a random set of item pairs to compare; the number of
# comparisons m_j is Poisson(n * mult) (Poisson(30) in the paper: n = 20,
# mult = 1.5); pairs are drawn uniformly, with repetition. Returns a list of 2-column matrices
# (NULL if an assessor has no comparison).
generate_pairs <- function(N, n, mult) {
  pairs_list <- vector("list", N)
  for (i in seq_len(N)) {
    n_comparisons <- rpois(1, lambda = n * mult)
    if (n_comparisons > 0) {
      pairs_list[[i]] <- t(replicate(n_comparisons, sample.int(n, 2)))
    }
  }
  pairs_list
}

# Comparison outcomes: each comparison is decided by the assessor's central
# ranking after `steps` further Leap&Shift steps (more steps = more cycles).
# Identical duplicate comparisons are dropped; contradictory ones (2-cycles)
# are kept. Returns a data frame (assessor, top_item, bottom_item).
generate_preferences <- function(assessor_rankings, pairs_list, leap_size,
                                 steps) {
  rows <- list()
  for (i in seq_along(assessor_rankings)) {
    pairs <- pairs_list[[i]]
    if (is.null(pairs)) next
    for (j in seq_len(nrow(pairs))) {
      moved <- repeat_leap_and_shift(assessor_rankings[[i]], leap_size, steps)
      item1 <- pairs[j, 1]
      item2 <- pairs[j, 2]
      top_first <- moved[item1] < moved[item2]
      rows[[length(rows) + 1]] <- c(i, if (top_first) c(item1, item2)
                                       else c(item2, item1))
    }
  }
  preferences <- as.data.frame(do.call(rbind, rows))
  names(preferences) <- c("assessor", "top_item", "bottom_item")
  unique(preferences)
}

# The whole data generation: rankings and pairs are drawn once and shared by
# all values in `steps`; returns the assessor rankings and one preference
# data frame per value of `steps` (named by the value).
generate_datasets <- function(N, n, steps, mult, base_steps, seed) {
  set.seed(seed)
  leap_size <- floor(n / 5)
  assessor_rankings <- generate_assessor_rankings(1:n, N, leap_size, base_steps)
  pairs_list <- generate_pairs(N, n, mult)
  preferences <- lapply(steps, function(s) {
    generate_preferences(assessor_rankings, pairs_list, leap_size, s)
  })
  names(preferences) <- steps
  list(assessor_rankings = assessor_rankings, preferences = preferences)
}


# ---- Run ----

# Folder of this script, so that it runs from any working directory.
script_dir <- function() {
  file_arg <- grep("^--file=", commandArgs(FALSE), value = TRUE)
  if (length(file_arg) == 0) return(getwd())   # sourced interactively
  dirname(normalizePath(gsub("~+~", " ", sub("^--file=", "", file_arg),
                             fixed = TRUE)))
}

options <- list(n_assessors = "200", n_items = "20",
                inconsistency_steps = "20,60,100",
                comparisons_per_item = "1.5", heterogeneity_steps = "50",
                seed = "123", out = file.path(script_dir(), "data"),
                latent = "FALSE")
for (arg in commandArgs(trailingOnly = TRUE)) {
  key_value <- strsplit(arg, "=", fixed = TRUE)[[1]]
  if (length(key_value) != 2 || !key_value[1] %in% names(options)) {
    stop("Unknown argument: ", arg)
  }
  options[[key_value[1]]] <- key_value[2]
}

steps <- as.integer(strsplit(options$inconsistency_steps, ",")[[1]])
data <- generate_datasets(N = as.integer(options$n_assessors),
                          n = as.integer(options$n_items), steps = steps,
                          mult = as.numeric(options$comparisons_per_item),
                          base_steps = as.integer(options$heterogeneity_steps),
                          seed = as.integer(options$seed))

dir.create(options$out, showWarnings = FALSE, recursive = TRUE)
for (s in steps) {
  write.csv(data$preferences[[as.character(s)]],
            file.path(options$out, sprintf("preferences_steps%d.csv", s)),
            row.names = FALSE)
}
if (as.logical(options$latent)) {
  rankings <- data$assessor_rankings
  n_items <- length(rankings[[1]])
  write.csv(data.frame(assessor = rep(seq_along(rankings), each = n_items),
                       item = rep(seq_len(n_items), length(rankings)),
                       rank = unlist(rankings)),
            file.path(options$out, "latent_rankings.csv"), row.names = FALSE)
}
cat("Wrote", length(steps), "data set(s)\n")
