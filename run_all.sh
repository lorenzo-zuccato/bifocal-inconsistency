#!/bin/sh
# Reproduces every result and figure of the paper and its supplement:
# binary classification first, then pairwise comparisons.
# Run from any folder:  sh run_all.sh
# Takes about 20 minutes on an Apple M3 computer (see README.md).
set -e
ROOT=$(cd "$(dirname "$0")" && pwd)
start=$(date +%s)

echo "=== Binary classification ==="
Rscript "$ROOT/binary_classification/run_experiment.R"   # Figure 1
Rscript "$ROOT/binary_classification/run_sensitivity.R"  # sensitivity study

echo "=== Pairwise comparisons ==="
python3 "$ROOT/pairwise_comparisons/run_experiment.py"   # main experiment
python3 "$ROOT/pairwise_comparisons/run_sensitivity.py"  # sensitivity study
python3 "$ROOT/pairwise_comparisons/make_plots.py"       # all figures

elapsed=$(( $(date +%s) - start ))
printf "\nDone in %d min %d s.\n" $((elapsed / 60)) $((elapsed % 60))
