"""Sensitivity and runtime study for the preference experiment (supplement).

One factor at a time is varied around the paper's setting BASE; for each
setting the script generates the data (generate_data.R), runs
cardinality-CAR for every assessor, fits the Bayesian Mallows model
(run_mallows.R, only up to MAX_MALLOWS_ITEMS items) and compares the pair
frequencies of the raw data and of cardinality-CAR with the Mallows posterior
probabilities. Accuracies are measured against each assessor's central
ranking (latent_rankings.csv).

Run from any folder:  python3 run_sensitivity.py [--quick]
(--quick is a small test, a few seconds). Writes data/sensitivity/<dataset>/
(regenerated at every run) and results/sensitivity.csv: one row for the base
setting (varied_factor = "base") and one row for every other factor value.
Requires: networkx, numpy, pandas and functions.py; R with BayesMallows,
dplyr, purrr, tidyr.
"""

import argparse
import os
import shutil
import subprocess
import tempfile
import time

import networkx as nx
import numpy as np
import pandas as pd
from functions import agreement, cardinality_deduction, pair_frequencies

HERE = os.path.dirname(os.path.abspath(__file__))
DATA_DIR = os.path.join(HERE, "data", "sensitivity")
RESULTS_DIR = os.path.join(HERE, "results")
BASE = {"n_assessors": 200, "n_items": 20, "inconsistency_steps": 60,
        "comparisons_per_item": 1.5, "heterogeneity_steps": 50}
FACTORS = {          # factor: values (the other settings stay at BASE; a
                     # value equal to BASE is the base row, computed once)
    "inconsistency_steps": [0, 100, 200, 400],  # Leap&Shift steps per
                                                # comparison of an assessor
    "heterogeneity_steps": [0, 100, 200, 400],  # steps from the consensus
                                                # to each central ranking
    "n_items": [10, 20, 40, 80],
    "comparisons_per_item": [1, 1.5, 2, 2.5],
    "n_assessors": [100, 200, 300, 400],
}
MAX_MALLOWS_ITEMS = 40   # the fit at 80 items was unreliable (see supplement)
SEED = 123


# ---- Data ----

def dataset_name(n_items, steps, per_item, heterogeneity):
    """Folder name of a dataset, e.g. n20_steps60_mult1.5_base50."""
    return f"n{n_items}_steps{steps}_mult{per_item:g}_base{heterogeneity}"


def generate(n_items, steps, per_item, heterogeneity, n_assessors):
    """Generates a dataset with n_assessors assessors; returns preferences and
    latent rankings."""
    folder = os.path.join(
        DATA_DIR, dataset_name(n_items, steps, per_item, heterogeneity))
    subprocess.run(["Rscript", os.path.join(HERE, "generate_data.R"),
                    f"out={folder}", f"n_assessors={n_assessors}",
                    f"n_items={n_items}", f"inconsistency_steps={steps}",
                    f"comparisons_per_item={per_item}",
                    f"heterogeneity_steps={heterogeneity}", f"seed={SEED}",
                    "latent=TRUE"],
                   check=True, capture_output=True)
    return (pd.read_csv(os.path.join(folder, f"preferences_steps{steps}.csv")),
            pd.read_csv(os.path.join(folder, "latent_rankings.csv")))


# ---- Repairs ----

def analyse_repairs(preferences, latent, n_assessors, n_items):
    """Cardinality-CAR for every assessor. Returns a table with one row per
    assessor (accuracy, coverage, time) and all deductions."""
    rank = np.zeros((n_assessors + 1, n_items + 1), dtype=int)
    rank[latent["assessor"], latent["item"]] = latent["rank"]
    n_pairs = n_items * (n_items - 1) / 2

    def accuracy(pairs, a):   # share of pairs agreeing with a's true ranking
        return (np.mean([rank[a, t] < rank[a, b] for t, b in pairs])
                if pairs else np.nan)

    rows, deduced = [], []
    for a, group in preferences.groupby("assessor"):
        edges = list(zip(group["top_item"], group["bottom_item"]))
        start = time.perf_counter()
        frame = cardinality_deduction(group, "CAR")
        seconds = time.perf_counter() - start
        pairs = list(zip(frame["top_item"], frame["bottom_item"]))
        rows.append({"assessor": a,
                     "cyclic": not nx.is_directed_acyclic_graph(
                         nx.DiGraph(edges)),
                     "raw_accuracy": accuracy(edges, a),
                     "car_coverage": len(pairs) / n_pairs,
                     "car_accuracy": accuracy(pairs, a),
                     "car_seconds": seconds})
        deduced.append(frame)
    return pd.DataFrame(rows), pd.concat(deduced)


# ---- Mallows ----

def run_mallows(preferences, n_assessors, iterations, burnin):
    """Fits Mallows to the first n_assessors assessors with run_mallows.R.
    Returns the pair probabilities and the one-row times table."""
    with tempfile.TemporaryDirectory() as tmp:
        file = os.path.join(tmp, f"preferences_N{n_assessors}.csv")
        preferences[preferences["assessor"] <= n_assessors].to_csv(
            file, index=False)
        subprocess.run(["Rscript", os.path.join(HERE, "run_mallows.R"),
                        f"out={tmp}", f"iterations={iterations}",
                        f"burnin={burnin}", f"seed={SEED}", file],
                       check=True, capture_output=True)
        return (pd.read_csv(os.path.join(tmp, f"mallows_N{n_assessors}.csv"),
                            float_precision="round_trip"),
                pd.read_csv(os.path.join(tmp, "mallows_times.csv")).iloc[0])


# ---- One setting ----

def summarise_setting(setting, repairs, deduced, preferences, mallows,
                      mallows_times):
    """One summary row: the setting, the per-assessor means and totals of the
    first n_assessors assessors, and their agreement with Mallows."""
    n_assessors = setting["n_assessors"]
    repairs = repairs[repairs["assessor"] <= n_assessors]
    row = dict(setting,
               share_cyclic_assessors=repairs["cyclic"].mean(),
               raw_accuracy=repairs["raw_accuracy"].mean(),
               car_coverage=repairs["car_coverage"].mean(),
               car_accuracy=repairs["car_accuracy"].mean(),
               car_time_ms_per_assessor=1000 * repairs["car_seconds"].mean(),
               car_time_s=repairs["car_seconds"].sum())
    if mallows is not None:
        row["mallows_time_s"] = mallows_times["mallows_time_s"]
        for key, frame in (("raw", preferences), ("car", deduced)):
            freq = pair_frequencies(frame[frame["assessor"] <= n_assessors])
            corr, _, _ = agreement(freq, mallows)
            row[f"{key}_mallows_correlation"] = corr
    return row


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--quick", action="store_true")
    args = parser.parse_args()

    base, factors = dict(BASE), dict(FACTORS)
    iterations, burnin = 50000, 10000
    if args.quick:
        base.update(n_assessors=20, n_items=10)
        factors = {"inconsistency_steps": [20, 60],
                   "n_assessors": [10, 20]}
        iterations, burnin = 2000, 500

    settings = [dict(varied_factor="base", factor_value=np.nan, **base)]
    for factor, values in factors.items():
        for value in values:
            if value != base[factor]:
                settings.append(dict(varied_factor=factor,
                                     factor_value=value,
                                     **dict(base, **{factor: value})))

    # One dataset per distinct (items, steps, comparisons, heterogeneity),
    # generated with the largest number of assessors needed and cut to the
    # first n_assessors assessors.
    def key(s):
        return (s["n_items"], s["inconsistency_steps"],
                s["comparisons_per_item"], s["heterogeneity_steps"])
    largest = {}
    for s in settings:
        largest[key(s)] = max(largest.get(key(s), 0), s["n_assessors"])

    os.makedirs(RESULTS_DIR, exist_ok=True)
    shutil.rmtree(DATA_DIR, ignore_errors=True)
    rows = []
    for number, (k, n_max) in enumerate(largest.items(), 1):
        print(f"[{number}/{len(largest)}] {dataset_name(*k)} "
              f"({n_max} assessors)", flush=True)
        preferences, latent = generate(*k, n_max)
        repairs, deduced = analyse_repairs(preferences, latent, n_max, k[0])
        for s in [s for s in settings if key(s) == k]:
            mallows = times = None
            if k[0] <= MAX_MALLOWS_ITEMS:
                mallows, times = run_mallows(
                    preferences, s["n_assessors"], iterations, burnin)
            rows.append(summarise_setting(s, repairs, deduced, preferences,
                                          mallows, times))

    summary = pd.DataFrame(rows)
    summary.to_csv(os.path.join(RESULTS_DIR, "sensitivity.csv"),
                   index=False)
    pd.set_option("display.width", 250, "display.max_columns", 30)
    print(summary.round(3).to_string(index=False))


if __name__ == "__main__":
    main()
