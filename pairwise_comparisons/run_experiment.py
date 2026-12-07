"""Main preference experiment (Figure 2 and the supplement).

Generates the three preference datasets (inconsistency levels 1-3 of the
paper, called low, medium and high in the figures: 20, 60 and 100 Leap&Shift
steps per comparison), fits the Bayesian Mallows model with Bernoulli error,
applies the four repair semantics (inclusion-/cardinality-AR and -CAR) to
every assessor and compares the pair frequencies with the Mallows posterior
probabilities.

Run from any folder:  python3 run_experiment.py
Writes data/preferences_steps<k>.csv and results/
  mallows_times.csv             Mallows runtime and mean alpha per dataset
  deductions_per_assessor.csv   deductions per assessor and semantic
  pair_frequencies.csv          Mallows probability and frequency of each
                                method, per pair
and prints the correlation of each method with Mallows. The Mallows output
of run_mallows.R is kept in a temporary folder; its probabilities are the
mallows_probability column of pair_frequencies.csv.
Requires: pandas and functions.py; R with BayesMallows, dplyr, purrr, tidyr.
"""

import os
import subprocess
import tempfile

import pandas as pd
from functions import agreement, deduce_preferences, pair_frequencies

HERE = os.path.dirname(os.path.abspath(__file__))
DATA_DIR = os.path.join(HERE, "data")
RESULTS_DIR = os.path.join(HERE, "results")
STEPS = [20, 60, 100]
SEMANTICS = {"inclusion-AR": ("AR", "inclusion"),
             "cardinality-AR": ("AR", "cardinality"),
             "inclusion-CAR": ("CAR", "inclusion"),
             "cardinality-CAR": ("CAR", "cardinality")}
# Methods compared with Mallows, and their column in pair_frequencies.csv.
COMPARED = {"raw": "raw_frequency", "cardinality-AR": "ar_frequency",
            "cardinality-CAR": "car_frequency"}


def read_csv(path):
    # round_trip parsing reproduces the floats written by R exactly
    return pd.read_csv(path, float_precision="round_trip")


def main():
    os.makedirs(RESULTS_DIR, exist_ok=True)
    files = [os.path.join(DATA_DIR, f"preferences_steps{k}.csv")
             for k in STEPS]
    subprocess.run(["Rscript", os.path.join(HERE, "generate_data.R"),
                    f"out={DATA_DIR}",
                    "inconsistency_steps=" + ",".join(map(str, STEPS))],
                   check=True)
    mallows = {}
    with tempfile.TemporaryDirectory() as tmp:
        subprocess.run(["Rscript", os.path.join(HERE, "run_mallows.R"),
                        f"out={tmp}"] + files, check=True)
        for k in STEPS:
            mallows[k] = read_csv(os.path.join(tmp, f"mallows_steps{k}.csv"))
        times = read_csv(os.path.join(tmp, "mallows_times.csv"))
    assert list(times["file"]) == [os.path.basename(f) for f in files]
    times.insert(0, "inconsistency_steps", STEPS)
    times.drop(columns="file").to_csv(
        os.path.join(RESULTS_DIR, "mallows_times.csv"), index=False)

    counts, frequencies, agreements = [], [], []
    for k, file in zip(STEPS, files):
        preferences = read_csv(file)
        assessors = sorted(preferences["assessor"].unique())

        freq = {"raw": pair_frequencies(preferences)}
        for name, (semantic, repair_type) in SEMANTICS.items():
            print(f"steps {k}: {name}", flush=True)
            deduced = deduce_preferences(preferences, semantic, repair_type)
            per_assessor = deduced.groupby("assessor").size()
            counts.append(pd.DataFrame({
                "inconsistency_steps": k, "semantic": name,
                "assessor": assessors,
                "n_deduced": per_assessor.reindex(assessors,
                                                  fill_value=0).values}))
            freq[name] = pair_frequencies(deduced)

        # One row per pair i < j: Mallows and the frequency of each method.
        table = mallows[k][mallows[k]["item_i"] < mallows[k]["item_j"]]
        for name, column in COMPARED.items():
            table = table.merge(
                freq[name].rename(columns={"frequency": column}),
                on=["item_i", "item_j"], how="left")
            corr, gap, n_compared = agreement(freq[name], mallows[k])
            agreements.append({"inconsistency_steps": k, "method": name,
                               "correlation": corr, "mean_abs_gap": gap,
                               "n_pairs_compared": n_compared})
        table.insert(0, "inconsistency_steps", k)
        frequencies.append(table)

    pd.concat(counts).to_csv(
        os.path.join(RESULTS_DIR, "deductions_per_assessor.csv"), index=False)
    pd.concat(frequencies).to_csv(
        os.path.join(RESULTS_DIR, "pair_frequencies.csv"), index=False)
    print(pd.DataFrame(agreements).round(4).to_string(index=False))


if __name__ == "__main__":
    main()
