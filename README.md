# A Bifocal View of Inconsistency: When Logic Meets Statistics

[![DOI](https://zenodo.org/badge/github/1487134403.svg)](https://doi.org/10.5281/zenodo.24939987)

Code for the paper *A Bifocal View of Inconsistency: When Logic Meets
Statistics* (AAAI-27). It compares statistical error models with logical
repair semantics (ABox Repair, AR, and Closed ABox Repair, CAR) on the same
data, in two settings: binary classification on the real line (logistic
regression vs. cardinality-AR) and pairwise preferences (inclusion-/cardinality-AR
and -CAR for each assessor vs. a Bayesian Mallows model fitted across all
assessors). It reproduces every figure and number of the paper and its
supplement.

Supplementary material: [supplement/supplement.pdf](supplement/supplement.pdf)

## Repository layout

```
run_all.sh                      runs everything, in order
binary_classification/
  functions.R                   data generation, cardinality-AR, logistic
                                regression, evaluation
  run_experiment.R              main experiment: Figure 1, Figures S1-S2
  run_sensitivity.R             sensitivity and runtime study (Table S1)
  plots/                        figures (PDF)
  results/                      results (CSV)
pairwise_comparisons/
  generate_data.R               synthetic preferences (Leap&Shift)
  run_mallows.R                 Bayesian Mallows model (BayesMallows)
  functions.py                  repair semantics, pair frequencies, agreement
  run_experiment.py             main experiment: data, Mallows, four semantics
  run_sensitivity.py            sensitivity and runtime study (Table S2)
  make_plots.py                 all preference figures
  data/                         generated preference data (CSV)
  plots/                        figures (PDF)
  results/                      results (CSV)
requirements.txt                Python packages
R_sessionInfo.txt               R version and packages used
```

## Requirements

- **Python 3.11** with the packages in [requirements.txt](requirements.txt):
  `pip install -r requirements.txt`
- **R 4.4** with the package versions in [R_sessionInfo.txt](R_sessionInfo.txt):

  ```sh
  Rscript -e 'install.packages("remotes")' -e '
    remotes::install_version("BayesMallows", "2.2.6")
    remotes::install_version("dplyr", "1.1.4")
    remotes::install_version("ggplot2", "3.5.2")
    remotes::install_version("patchwork", "1.3.1")
    remotes::install_version("purrr", "1.0.4")
    remotes::install_version("tidyr", "1.3.1")'
  ```

  Other BayesMallows versions may give slightly different posterior samples.
  The binary figures use the cairo device, which on macOS needs
  [XQuartz](https://www.xquartz.org).
- **rsvg-convert** (librsvg), for the preference figures: `brew install librsvg`
  (macOS), `sudo apt install librsvg2-bin` (Debian/Ubuntu),
  `sudo dnf install librsvg2-tools` (Fedora) or
  `conda install -c conda-forge librsvg`.

## How to run

Everything (about 20 minutes):

```sh
sh run_all.sh
```

Or one script at a time, in this order, from any folder:

```sh
Rscript binary_classification/run_experiment.R    # about 2 seconds
Rscript binary_classification/run_sensitivity.R   # about 11 minutes
python3 pairwise_comparisons/run_experiment.py    # about 1.5 minutes
python3 pairwise_comparisons/run_sensitivity.py   # about 6.5 minutes
python3 pairwise_comparisons/make_plots.py        # a few seconds
```

`run_sensitivity.py --quick` is a test that runs in a few seconds. All seeds
are fixed, so every result except the runtimes is reproduced exactly.

## Where the paper's numbers come from

| Numbers | Source |
|---|---|
| Classification counts in Section 6 and Figure 1 (constant error, high inconsistency: cardinality-AR 195 correct, 5 abstentions, 0 errors; logistic regression 182 correct, 18 errors) | console output of `binary_classification/run_experiment.R` |
| Accuracies with logistic error, high inconsistency (98.5% cardinality-AR vs. 97.5% logistic regression) | console output of `binary_classification/run_experiment.R`, case `logistic_high` |
| Preference data in Section 6 (200 assessors, 20 items, central rankings 50 Leap&Shift steps from the identity, Poisson(30) comparisons per assessor, 20 / 60 / 100 steps per comparison) | default options of `pairwise_comparisons/generate_data.R` |
| Correlations with Mallows in Figure 2 | console output of `pairwise_comparisons/run_experiment.py`; recomputable from `pairwise_comparisons/results/pair_frequencies.csv` |
| Table S1 (classification sensitivity and runtimes) | `binary_classification/results/sensitivity.csv` |
| Table S2 (preference sensitivity and runtimes) | `pairwise_comparisons/results/sensitivity.csv` |
| Mallows runtimes and posterior mean of alpha (supplement) | `pairwise_comparisons/results/mallows_times.csv` |

## Figures

| Figure | Content | Script | Output files |
|---|---|---|---|
| Figure 1 | Logistic regression vs. cardinality-AR, constant error, high inconsistency | `binary_classification/run_experiment.R` | `binary_classification/plots/constant_high.pdf` |
| Figure 2 | Mallows probabilities vs. relative frequencies (raw data, cardinality-CAR) | `pairwise_comparisons/make_plots.py` | `pairwise_comparisons/plots/preferences_mallows.pdf` |
| Figure S1 | Binary labels and predictions, all four cases | `binary_classification/run_experiment.R` | `binary_classification/plots/{constant,logistic}_{low,high}.pdf` |
| Figure S2 | Confusion matrices, all four cases | `binary_classification/run_experiment.R` | `binary_classification/plots/{constant,logistic}_{low,high}_confusion.pdf` |
| Figure S3 | Deduced pairs per assessor, four semantics | `pairwise_comparisons/make_plots.py` | `pairwise_comparisons/plots/deductions_per_assessor.pdf` |
| Figure S4 | Cardinality-AR vs. cardinality-CAR relative frequencies | `pairwise_comparisons/make_plots.py` | `pairwise_comparisons/plots/car_vs_ar.pdf` |
| Figure S5 | Sensitivity: agreement with Mallows | `pairwise_comparisons/make_plots.py` | `pairwise_comparisons/plots/sensitivity_agreement.pdf` |
| Figure S6 | Sensitivity: runtimes of cardinality-CAR and Mallows | `pairwise_comparisons/make_plots.py` | `pairwise_comparisons/plots/sensitivity_runtime.pdf` |

## Paper notation in the code

| Paper | Code |
|---|---|
| Propositions 2-4 (inclusion-maximal repairs, inclusion- and cardinality-AR deductions on binary data) | `cardinality_ar()` in `binary_classification/functions.R` |
| Proposition 5: CAR = AR deductions plus safe(P) | `cardinality_deduction()`, `inclusion_deduction()` in `pairwise_comparisons/functions.py` |
| safe(P) = {(i, j) in P^+ \ P : (j, i) not in P^+} | `_safe_pairs()` |
| Cardinality-maximal repairs (complements of the MFAS of P) and cardinality-AR | `_cardinality_repairs()`, `_cardinality_ar_edges()` |

## Mallows model

`run_mallows.R` fits a Bayesian Mallows model with BayesMallows 2.2.6
(footrule distance, Bernoulli error model, default priors; 50,000 iterations,
burn-in 10,000, thinning 50). The posterior probability that item i is ranked
above item j is the share of post-burn-in augmented rankings, over all
assessors, that rank i above j. BayesMallows has the exact normalising
constant of the footrule distance up to 50 items, so the Mallows model is not
fitted at 80 items.

## Results files

- `binary_classification/results/<case>_confusion.csv`: the counts in the confusion matrices (Figure S2).
- `binary_classification/results/sensitivity.csv`: Table S1, means and standard deviations over 100 replicates per setting.
- `pairwise_comparisons/results/mallows_times.csv`: runtime and posterior mean of alpha for each Mallows fit.
- `pairwise_comparisons/results/deductions_per_assessor.csv`: number of deduced pairs per dataset, semantic and assessor (Figure S3).
- `pairwise_comparisons/results/pair_frequencies.csv`: Mallows probability and raw, cardinality-AR and cardinality-CAR relative frequencies per dataset and item pair (Figures 2 and S4).
- `pairwise_comparisons/results/sensitivity.csv`: Table S2, one row per setting; the first row is the base setting.

In the code, the error parameters p and s of the paper are called `epsilon`
and `scale`, and inconsistency levels 1, 2 and 3 are 20, 60 and 100
Leap&Shift steps per comparison.

## Runtimes

The runtimes reported in the paper, the supplement and here were measured on
an Apple M3 (8 cores, 16 GB) with macOS 26.6, R 4.4.2 and Python 3.11.11. The
CP-SAT solver uses all available cores, so repair runtimes depend on the
machine and the number of cores.

## License

The code is released under the MIT license; see [LICENSE](LICENSE).
