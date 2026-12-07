# Main experiment: logistic regression vs. cardinality-AR on synthetic data,
# for two error models (logistic, constant) at low and high inconsistency.
# Reads nothing; writes plots/<case>.pdf (predictions, Figure 1 and the
# supplement), plots/<case>_confusion.pdf and results/<case>_confusion.csv
# (confusion matrices, supplement), and prints the counts.
# Run from any folder:  Rscript run_experiment.R [case ...]
# with case such as constant_high (default: all four).
# Requires: ggplot2, dplyr, patchwork and the cairo graphics device (XQuartz
# on macOS).

suppressPackageStartupMessages({
  library(ggplot2)
  library(dplyr)
  library(patchwork)
})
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

N_POINTS <- 201   # observed points, uniform on [THETA - 10, THETA + 10]
THETA    <- 0     # true threshold
SEED     <- 123
OUT_DIR  <- file.path(HERE, "plots")
RESULTS_DIR <- file.path(HERE, "results")

# Error parameters (paper, Section 6): scale = s of the logistic error,
# epsilon = p of the constant error.
ERROR_PARAMS <- list(
  logistic = list(low = list(scale = 1),     high = list(scale = 3)),
  constant = list(low = list(epsilon = 0.1), high = list(epsilon = 0.4))
)

# Cases to run, named <error model>_<level>; command-line arguments override.
ALL_CASES <- c("logistic_low", "logistic_high", "constant_low", "constant_high")
CASES <- if (length(commandArgs(trailingOnly = TRUE)) > 0) {
  commandArgs(trailingOnly = TRUE)
} else ALL_CASES


# ---- Computation ----

# Runs both approaches on one case; returns data, predictions and counts.
run_case <- function(error_model, level) {
  # The seed is reset for every case on purpose: the four cases share the
  # same x values and differ only in the error model and its parameters.
  set.seed(SEED)
  params <- ERROR_PARAMS[[error_model]][[level]]
  data <- generate_data(N_POINTS, THETA, error_model, params) %>%
    arrange(x)

  x_pred <- midpoints(data$x)
  truth  <- true_label(x_pred, THETA)

  logistic <- logistic_classify(data, x_pred)
  ar       <- cardinality_ar(data)

  list(error_model = error_model, level = level, data = data,
       x_pred = x_pred, truth = truth, logistic = logistic, ar = ar,
       summary = rbind(
         `cardinality-AR`      = evaluate_predictions(ar, truth),
         `logistic regression` = evaluate_predictions(logistic$label, truth)))
}


# ---- Plotting ----

# Okabe-Ito colours (colour-blind safe). Regions are labelled directly and
# every mark has its own shape or line type, so the figure reads in grayscale.
LAB_REGION <- c("0", "1", "NA")
LAB_DATA   <- c("Observed 0", "Observed 1")
LAB_LINE   <- "True threshold"
LAB_CURVE  <- "Fitted P(Y = 1)"   # written next to the curve, not in legend
FILL_REGION <- setNames(c("#E8F3FB", "#FAE0B4", "#B8B8B8"), LAB_REGION)
COL_DATA    <- setNames(c("#0072B2", "#D55E00"), LAB_DATA)
SHAPE_DATA  <- setNames(c(16, 17), LAB_DATA)
LINETYPE    <- setNames("dashed", LAB_LINE)
FIG_WIDTH   <- 3.3   # inches: half of a double-column figure
FIG_HEIGHT  <- 2.75
CONFUSION_WIDTH  <- 3.25   # inches: both confusion matrices, one column
CONFUSION_HEIGHT <- 2.2
BASE_SIZE   <- 9     # pt; minimum text size at the printed size
X_LIMITS    <- THETA + c(-10, 10)
Y_LIMITS    <- c(-0.15, 1.35)
Y_REGION_LABEL <- 1.22   # height of the "0" / "NA" / "1" labels

# Style of the matplotlib figures of pairwise_comparisons/make_plots.py:
# Helvetica 9 pt everywhere, black left and bottom axes of 0.5 pt, ticks of
# 3.5 pt, centred titles. ggplot line widths are in units of 0.75 pt * .pt,
# so LINE_05 below is 0.5 pt and LINE_1 is 1 pt.
LINE_05 <- 0.5 / (0.75 * .pt)
LINE_1  <- 1 / (0.75 * .pt)
POINT_SIZE <- 0.55     # about 1.9 pt across, as the matplotlib points (s = 3.5)
LEGEND_POINT <- 1.5    # about 4 pt across, as the matplotlib legend markers
paper_theme <- theme_classic(base_size = BASE_SIZE, base_family = "Helvetica") +
  theme(legend.title = element_blank(), panel.grid = element_blank(),
        axis.line = element_line(colour = "black", linewidth = LINE_05),
        axis.ticks = element_line(colour = "black", linewidth = LINE_05),
        axis.ticks.length = unit(3.5, "pt"),
        text = element_text(size = BASE_SIZE, colour = "black"),
        axis.text = element_text(size = BASE_SIZE, colour = "black"),
        legend.text = element_text(size = BASE_SIZE),
        plot.title = element_text(size = BASE_SIZE, hjust = 0.5,
                                  margin = margin(b = 2)))

# Regions of the line where logistic regression predicts 0 / 1: the cutoff is
# where the fitted P(Y = 1 | x) crosses 0.5. Returns xmin, xmax, region.
logistic_regions <- function(fit) {
  cutoff <- -coef(fit)[[1]] / coef(fit)[[2]]
  stopifnot(coef(fit)[[2]] > 0)   # label 1 on the right, as in the model
  data.frame(xmin = c(-Inf, cutoff), xmax = c(cutoff, Inf),
             region = factor(LAB_REGION[1:2], levels = LAB_REGION))
}

# Regions of the line with AR deduction 0 / NA / 1, read off the deductions at
# the midpoints: a run of equal deductions spans from its first sorted data
# point to the data point after its last midpoint. Returns xmin, xmax, region.
ar_regions <- function(x_sorted, deduction) {
  label <- ifelse(is.na(deduction), "NA", deduction)
  runs  <- rle(label)
  last  <- cumsum(runs$lengths)
  first <- last - runs$lengths + 1
  data.frame(xmin = c(-Inf, x_sorted[first[-1]]),
             xmax = c(x_sorted[last[-length(last)] + 1], Inf),
             region = factor(LAB_REGION[match(runs$values, LAB_REGION)],
                             levels = LAB_REGION))
}

# One prediction panel: shaded predicted regions with their labels, observed
# data, the true threshold and, if given, the fitted curve. Returns a ggplot.
prediction_panel <- function(data, regions, title, curve = NULL) {
  observed <- data.frame(x = data$x, y = data$y,
                         lab = factor(LAB_DATA[data$y + 1], levels = LAB_DATA))
  # Labels sit above the data, at the middle of each region within the plot.
  labels <- transform(
    regions, x = (pmax(xmin, X_LIMITS[1]) + pmin(xmax, X_LIMITS[2])) / 2)
  jitter <- position_jitter(height = 0.04, width = 0, seed = 1)

  p <- ggplot() +
    geom_rect(data = regions, aes(xmin = xmin, xmax = xmax, fill = region),
              ymin = -Inf, ymax = Inf) +
    geom_vline(data = data.frame(xintercept = THETA),
               aes(xintercept = xintercept, linetype = LAB_LINE[1]),
               linewidth = LINE_05, key_glyph = "path") +
    geom_point(data = observed, aes(x, y, colour = lab, shape = lab),
               position = jitter, size = POINT_SIZE, alpha = 0.8) +
    geom_label(data = labels, aes(x, Y_REGION_LABEL, label = region),
               size = BASE_SIZE / .pt, fill = "white", label.size = 0,
               label.r = unit(0, "pt"), label.padding = unit(1, "pt")) +
    scale_fill_manual(values = FILL_REGION, limits = LAB_REGION,
                      guide = "none") +
    scale_colour_manual(values = COL_DATA, limits = LAB_DATA) +
    scale_shape_manual(values = SHAPE_DATA, limits = LAB_DATA) +
    scale_linetype_manual(values = LINETYPE, limits = LAB_LINE) +
    scale_x_continuous(  # true minus sign, as in matplotlib
      labels = scales::label_number(style_negative = "minus")) +
    scale_y_continuous(breaks = 0:1) +
    coord_cartesian(xlim = X_LIMITS, ylim = Y_LIMITS, expand = FALSE) +
    labs(x = "x", y = "Label", title = title) + paper_theme

  if (!is.null(curve)) {
    # The curve is labelled directly, below its right end, so that the
    # legend fits in one row.
    label_y <- min(curve$y[curve$x >= X_LIMITS[2] - 4][1], 0.85) - 0.08
    p <- p + geom_line(data = curve, aes(x, y), linewidth = LINE_1) +
      annotate("text", x = X_LIMITS[2] - 0.4, y = label_y, label = LAB_CURVE,
               hjust = 1, vjust = 1, size = BASE_SIZE / .pt,
               family = "Helvetica")
  }
  p
}

# Logistic fit evaluated on a grid over the x range; columns x and y.
logistic_curve <- function(fit) {
  curve <- data.frame(x = seq(X_LIMITS[1], X_LIMITS[2], length.out = 200))
  curve$y <- predict(fit, newdata = curve, type = "response")
  curve
}

# Figure for one case: logistic regression above cardinality-AR, same x axis,
# one shared legend, counts in the panel titles. Returns a patchwork.
plot_case <- function(r) {
  count <- function(method, what) r$summary[method, what]
  plural <- function(n, word) {
    sprintf("%d %s%s", n, word, if (n == 1) "" else "s")
  }
  p_logistic <- prediction_panel(
    r$data, logistic_regions(r$logistic$fit),
    sprintf("Logistic regression: %d correct, %s",
            count("logistic regression", "correct"),
            plural(count("logistic regression", "errors"), "error")),
    curve = logistic_curve(r$logistic$fit)) +
    # Legend entries: the data first, with markers of 4 pt as in the
    # matplotlib legends.
    guides(colour = guide_legend(order = 1,
                                 override.aes = list(size = LEGEND_POINT)),
           shape = guide_legend(order = 1),
           linetype = guide_legend(order = 2)) +
    theme(axis.title.x = element_blank(), axis.text.x = element_blank(),
          axis.ticks.x = element_blank())
  p_ar <- prediction_panel(
    r$data, ar_regions(r$data$x, r$ar),
    sprintf("Cardinality-AR: %d correct, %s, %s",
            count("cardinality-AR", "correct"),
            plural(count("cardinality-AR", "abstentions"), "abstention"),
            plural(count("cardinality-AR", "errors"), "error"))) +
    guides(colour = "none", shape = "none", linetype = "none")

  # The legend (from the logistic panel, which has every entry) gets its own
  # row above both panels and their titles, as in the matplotlib figures.
  (guide_area() / p_logistic / p_ar) +
    plot_layout(guides = "collect",
                heights = unit(c(12, 1, 1), c("pt", "null", "null"))) &
    theme(legend.position = "top", legend.box = "horizontal",
          legend.margin = margin(0, 0, 0, 0),
          legend.spacing.x = unit(6, "pt"), legend.key.size = unit(10, "pt"),
          legend.key.spacing.x = unit(6, "pt"),
          legend.text = element_text(margin = margin(l = 1)))
}

# Confusion matrix of one method (true vs. predicted label, with an NA =
# abstention column), for the supplement. One colour scale, 0 to n points.
# show_y = FALSE drops the y axis (for the right-hand matrix).
confusion_plot <- function(predicted, truth, title, show_y = TRUE) {
  counts <- confusion_counts(predicted, truth)
  p <- ggplot(counts, aes(predicted, truth, fill = n)) +
    geom_tile(colour = "grey60", linewidth = LINE_05) +
    geom_text(aes(label = n, colour = n > 150), size = BASE_SIZE / .pt) +
    scale_colour_manual(values = c("TRUE" = "white", "FALSE" = "black"),
                        guide = "none") +
    scale_fill_gradient(low = "white", high = "#08306B",
                        limits = c(0, length(truth)), name = "Count",
                        breaks = c(0, 100, 200)) +
    scale_x_discrete(labels = c("0", "1", "NA\n(abstain)"),
                     expand = c(0, 0)) +
    scale_y_discrete(expand = c(0, 0)) +
    labs(x = "Predicted label", y = "True label", title = title) +
    paper_theme +
    theme(legend.title = element_text(size = BASE_SIZE, vjust = 0.8),
          axis.line = element_blank(), plot.margin = margin(2, 3, 2, 3))
  if (!show_y) {
    p <- p + theme(axis.title.y = element_blank(),
                   axis.text.y = element_blank(),
                   axis.ticks.y = element_blank())
  }
  p
}

# Both confusion matrices side by side, with one shared colour bar below.
# (In ggplot2 3.5 a horizontal colour bar is 5 key widths long.)
plot_confusion_matrices <- function(r) {
  (confusion_plot(r$logistic$label, r$truth, "Logistic regression") |
     confusion_plot(r$ar, r$truth, "Cardinality-AR", show_y = FALSE)) +
    plot_layout(guides = "collect") &
    theme(legend.position = "bottom",
          legend.key.height = unit(6, "pt"), legend.key.width = unit(14, "pt"),
          legend.margin = margin(0, 0, 0, 0))
}

# Confusion counts of both methods, one row per method and cell.
confusion_table <- function(r) {
  rbind(cbind(method = "logistic regression",
              confusion_counts(r$logistic$label, r$truth)),
        cbind(method = "cardinality-AR", confusion_counts(r$ar, r$truth)))
}

# Saves a plot as PDF with embedded fonts (cairo); stops if no file is written.
save_pdf <- function(plot, file, width, height) {
  ggsave(file, plot, width = width, height = height, device = cairo_pdf)
  if (!file.exists(file) || file.size(file) == 0) {
    stop("Could not write ", file, " (is the cairo device available?)")
  }
}


# ---- Run ----

dir.create(OUT_DIR, showWarnings = FALSE, recursive = TRUE)
dir.create(RESULTS_DIR, showWarnings = FALSE, recursive = TRUE)
for (case in CASES) {
  parts <- strsplit(case, "_")[[1]]
  r <- run_case(parts[1], parts[2])
  cat(sprintf("\nError model: %s, inconsistency: %s\n", parts[1], parts[2]))
  print(r$summary)
  save_pdf(plot_case(r), file.path(OUT_DIR, paste0(case, ".pdf")),
           FIG_WIDTH, FIG_HEIGHT)
  save_pdf(plot_confusion_matrices(r),
           file.path(OUT_DIR, paste0(case, "_confusion.pdf")),
           CONFUSION_WIDTH, CONFUSION_HEIGHT)
  write.csv(confusion_table(r),
            file.path(RESULTS_DIR, paste0(case, "_confusion.csv")),
            row.names = FALSE)
}
cat("\nPlots saved in binary_classification/plots/, confusion counts in",
    "binary_classification/results/\n")
