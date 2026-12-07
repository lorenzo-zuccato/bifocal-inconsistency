"""Figures of the preference experiments (PDF, text converted to outlines).

Run from any folder, after run_experiment.py and run_sensitivity.py:
  python3 make_plots.py             # all figures -> plots/*.pdf
Every figure checks that its values lie inside the axis limits, so that no
point is clipped silently.
Requires: matplotlib, pandas; rsvg-convert (librsvg) to write the PDFs.
Figures (see README):
  preferences_mallows.pdf     Figure 2: Mallows vs. relative frequencies
  deductions_per_assessor.pdf supplement: deductions per assessor
  car_vs_ar.pdf               supplement: cardinality-AR vs. -CAR frequencies
  sensitivity_agreement.pdf   supplement: agreement with Mallows
  sensitivity_runtime.pdf     supplement: runtimes
"""

import os
import subprocess
import tempfile

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt
import pandas as pd

HERE = os.path.dirname(os.path.abspath(__file__))
OUT_DIR = os.path.join(HERE, "plots")
RESULTS_DIR = os.path.join(HERE, "results")
SINGLE, DOUBLE = 3.3, 6.9      # column widths in inches
BLUE, VERMILLION, GREY = "#0072B2", "#D55E00", "#B0B0B0"   # Okabe-Ito
LIMITS = (0.25, 1.02)   # scatter limits; checked by check_within()
CORRELATION_LIMITS = (0.3, 1)
TICKS = [0.4, 0.6, 0.8, 1]
TICK_LABELS = ["0.4", "0.6", "0.8", "1"]
LEVELS = {20: "Low", 60: "Medium", 100: "High"}
SEMANTICS = ["inclusion-AR", "cardinality-AR", "inclusion-CAR",
             "cardinality-CAR"]
SEMANTIC_LABELS = ["Incl.\nAR", "Card.\nAR", "Incl.\nCAR", "Card.\nCAR"]
SEMANTIC_COLOURS = [BLUE, BLUE, VERMILLION, VERMILLION]   # AR, CAR

matplotlib.rcParams.update({
    "svg.fonttype": "path",   # text as outlines: no fonts in the PDFs
    "font.family": "sans-serif",
    "font.sans-serif": ["Helvetica", "Arial", "DejaVu Sans"],
    "font.size": 9, "axes.labelsize": 9, "axes.titlesize": 9,
    "xtick.labelsize": 9, "ytick.labelsize": 9, "legend.fontsize": 9,
    "axes.linewidth": 0.5, "lines.linewidth": 1, "xtick.major.width": 0.5,
    "ytick.major.width": 0.5, "axes.spines.top": False,
    "axes.spines.right": False, "legend.frameon": False,
    "savefig.bbox": "tight", "savefig.pad_inches": 0.02,
})


def save(fig, name):
    """Saves plots/<name> as PDF, through SVG with the text converted to
    outlines (AAAI forbids CID fonts in figures), using rsvg-convert."""
    os.makedirs(OUT_DIR, exist_ok=True)
    path = os.path.join(OUT_DIR, name)
    with tempfile.TemporaryDirectory() as tmp:
        svg = os.path.join(tmp, "figure.svg")
        fig.savefig(svg)
        subprocess.run(["rsvg-convert", "-f", "pdf", "-o", path, svg],
                       check=True)
    plt.close(fig)
    print("saved", os.path.join("plots", name))


def check_within(values, limits, what):
    """Stops if a value to plot lies outside the axis limits (it would be
    clipped from the figure without warning)."""
    outside = values[(values < limits[0]) | (values > limits[1])]
    if len(outside) > 0:
        raise ValueError(f"{what}: {len(outside)} value(s) outside the axis "
                         f"limits {limits}, e.g. {outside.iloc[0]:.3f}.")


def read(name):
    return pd.read_csv(os.path.join(RESULTS_DIR, name),
                       float_precision="round_trip")


def varied(sensitivity, factor):
    """Rows of sensitivity.csv in which factor varies, with the base row,
    sorted by the factor; the x values are in column factor."""
    rows = sensitivity["varied_factor"].isin([factor, "base"])
    return sensitivity[rows].sort_values(factor)


# ---- Figure 2: Mallows vs. relative frequencies ----

def scatter_panel(ax):
    ax.plot(LIMITS, LIMITS, "--", color="black", lw=0.5, zorder=1)
    ax.set_xlim(LIMITS)
    ax.set_ylim(LIMITS)
    ax.set_xticks(TICKS)
    ax.set_xticklabels(TICK_LABELS)
    ax.set_yticks(TICKS)
    ax.set_yticklabels(TICK_LABELS)
    ax.set_aspect("equal")


def figure_preferences():
    freq = read("pair_frequencies.csv")
    fig, axes = plt.subplots(1, 3, figsize=(SINGLE, 1.8), sharex=True,
                             sharey=True, constrained_layout=True)
    for ax, (steps, title) in zip(axes, LEVELS.items()):
        columns = ["mallows_probability", "raw_frequency", "car_frequency"]
        d = freq[freq["inconsistency_steps"] == steps].dropna(subset=columns)
        for column in columns:
            check_within(d[column], LIMITS, f"Figure 2, {column}")
        scatter_panel(ax)
        ax.scatter(d["mallows_probability"], d["raw_frequency"], s=3.5,
                   color=GREY, lw=0, alpha=0.8, zorder=3)
        ax.scatter(d["mallows_probability"], d["car_frequency"], s=3.5,
                   color=BLUE, lw=0, alpha=0.6, zorder=4)
        r_raw = d["mallows_probability"].corr(d["raw_frequency"])
        r_car = d["mallows_probability"].corr(d["car_frequency"])
        # Correlation with Mallows, raw data / cardinality-CAR, under the
        # title (as in the caption of Figure 2).
        ax.set_title(f"{title}\n{r_raw:.2f} / {r_car:.2f}", pad=2,
                     linespacing=1.1)
    axes[0].set_ylabel("Relative frequency")
    fig.supxlabel("Mallows posterior probability", fontsize=9)
    handles = [plt.Line2D([], [], marker="o", ls="", color=c, ms=4)
               for c in (GREY, BLUE)]
    fig.legend(handles, ["raw data", "card-CAR"], loc="outside upper center",
               ncol=2, handletextpad=0.1, columnspacing=1.0)
    save(fig, "preferences_mallows.pdf")


# ---- Supplement ----

def figure_deductions():
    # All assessors are shown; in the paper's data every assessor has at
    # least one deduction under every semantic.
    counts = read("deductions_per_assessor.csv")
    fig, axes = plt.subplots(1, 3, figsize=(DOUBLE, 2.3), sharey=True,
                             constrained_layout=True)
    for ax, (steps, title) in zip(axes, LEVELS.items()):
        d = counts[counts["inconsistency_steps"] == steps]
        boxes = ax.boxplot(
            [d[d["semantic"] == s]["n_deduced"] for s in SEMANTICS],
            tick_labels=SEMANTIC_LABELS, widths=0.6, patch_artist=True,
            flierprops={"marker": "o", "ms": 2, "mew": 0.5},
            medianprops={"color": "black", "lw": 1},
            boxprops={"lw": 0.5}, whiskerprops={"lw": 0.5},
            capprops={"lw": 0.5})
        for box, colour in zip(boxes["boxes"], SEMANTIC_COLOURS):
            box.set_facecolor(colour)
            box.set_alpha(0.6)
        ax.set_title(f"{title} inconsistency")
    axes[0].set_ylabel("Deduced pairs per assessor")
    save(fig, "deductions_per_assessor.pdf")


def figure_car_vs_ar():
    freq = read("pair_frequencies.csv")
    fig, axes = plt.subplots(1, 3, figsize=(DOUBLE, 2.5), sharex=True,
                             sharey=True, constrained_layout=True)
    for ax, (steps, title) in zip(axes, LEVELS.items()):
        d = freq[freq["inconsistency_steps"] == steps].dropna(
            subset=["ar_frequency", "car_frequency"])
        for column in ("ar_frequency", "car_frequency"):
            check_within(d[column], LIMITS, f"card-AR vs card-CAR, {column}")
        scatter_panel(ax)
        ax.scatter(d["ar_frequency"], d["car_frequency"], s=6,
                   color=BLUE, lw=0, alpha=0.7, zorder=3)
        r = d["ar_frequency"].corr(d["car_frequency"])
        ax.text(0.03, 0.97, f"r = {r:.2f}", va="top",
                transform=ax.transAxes)
        ax.set_title(f"{title} inconsistency")
        ax.set_xlabel("Relative frequency (card-AR)")
    axes[0].set_ylabel("Relative frequency (card-CAR)")
    save(fig, "car_vs_ar.pdf")


def figure_agreement():
    s = read("sensitivity.csv").dropna(subset=["raw_mallows_correlation"])
    labels = {"inconsistency_steps": "Inconsistency (steps)",
              "heterogeneity_steps": "Heterogeneity (steps)",
              "n_items": "Items",
              "comparisons_per_item": "Comparisons per item",
              "n_assessors": "Assessors"}
    fig, axes = plt.subplots(2, 3, figsize=(DOUBLE, 3.6), sharey=True,
                             constrained_layout=True)
    for ax, (factor, label) in zip(axes.flat, labels.items()):
        d = varied(s, factor)
        for column in ("raw_mallows_correlation", "car_mallows_correlation"):
            check_within(d[column], CORRELATION_LIMITS,
                         f"agreement figure, {column}")
        ax.plot(d[factor], d["raw_mallows_correlation"], "o--",
                color=GREY, ms=3.5, mfc="white", label="raw data")
        ax.plot(d[factor], d["car_mallows_correlation"], "s-",
                color=BLUE, ms=3.5, label="card-CAR")
        ax.set_xlabel(label)
        # On the two "steps" axes the base point (60, 50) has no tick label,
        # which would run into the label 100.
        ticks = d[d["varied_factor"] == factor][factor] \
            if factor.endswith("_steps") else d[factor]
        ax.set_xticks(ticks)
        ax.set_ylim(CORRELATION_LIMITS)
    for ax in axes[:, 0]:
        ax.set_ylabel("Correlation with Mallows")
    handles, names = axes[0, 0].get_legend_handles_labels()
    axes[1, 2].axis("off")
    axes[1, 2].legend(handles, names, loc="center left")
    save(fig, "sensitivity_agreement.pdf")


def figure_runtime():
    s = read("sensitivity.csv")
    fig, axes = plt.subplots(1, 3, figsize=(DOUBLE, 2.2),
                             constrained_layout=True)
    for ax, (factor, label) in zip(axes, [
            ("n_assessors", "Assessors"), ("n_items", "Items"),
            ("comparisons_per_item", "Comparisons per item")]):
        d = varied(s, factor)
        x = d[factor]
        if factor == "n_items":
            ax.plot(x, d["car_time_ms_per_assessor"], "s-", color=BLUE,
                    ms=3.5)
            ax.set_xscale("log")
            ax.minorticks_off()
            ax.set_ylabel("card-CAR (ms per assessor)")
        else:
            ax.plot(x, d["car_time_s"], "s-", color=BLUE, ms=3.5,
                    label="card-CAR")
            ax.plot(x, d["mallows_time_s"], "o--", color=VERMILLION,
                    ms=3.5, mfc="white", label="Mallows")
            ax.set_ylabel("Time (s)")
            ax.legend(loc="upper left" if factor == "n_assessors"
                      else "center right")
        ax.set_xlabel(label)
        ax.set_xticks(x)
        ax.set_xticklabels([f"{v:g}" for v in x])
        ax.set_ylim(bottom=0)
    save(fig, "sensitivity_runtime.pdf")


if __name__ == "__main__":
    figure_preferences()
    figure_deductions()
    figure_car_vs_ar()
    figure_agreement()
    figure_runtime()
