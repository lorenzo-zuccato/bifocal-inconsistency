# A Bifocal View of Inconsistency: When Logic Meets Statistics

Code for the paper *A Bifocal View of Inconsistency: When Logic Meets
Statistics* (AAAI-27, Main Technical Track). It compares statistical error
models with logical repair-based semantics (ABox Repair, AR, and Closed ABox
Repair, CAR) on the same data, in
two settings: binary classification on the real line (logistic regression vs.
cardinality-AR) and pairwise preferences (inclusion-/cardinality-AR and
inclusion-/cardinality-CAR applied to each
assessor vs. a Bayesian Mallows model fitted across all assessors). The
repository reproduces every figure and number of the paper and of its
supplementary material.

## Repository layout

```
run_all.sh                      runs everything, in order
binary_classification/
  functions.R                   data generation, cardinality-AR (O(n) after
                                sorting), logistic regression, evaluation
  run_experiment.R              main experiment: Figure 1, supplement
                                figures, counts printed to the console
  run_sensitivity.R             sensitivity and runtime study (supplement)
  plots/                        figures (PDF)
  results/                      confusion counts, sensitivity results (CSV)
pairwise_comparisons/
  generate_data.R               synthetic preferences (Leap&Shift)
  run_mallows.R                 Bayesian Mallows model (BayesMallows)
  functions.py                  repair semantics (inclusion-/cardinality-AR
                                and CAR), pair frequencies, agreement
  run_experiment.py             main experiment: data, Mallows, four semantics
  run_sensitivity.py            sensitivity and runtime study (supplement)
  make_plots.py                 all preference figures
  data/                         generated preference data (CSV)
  plots/                        figures (PDF)
  results/                      results (CSV)
requirements.txt                Python packages
R_sessionInfo.txt               R version and packages used
```

`pairwise_comparisons/data/` holds the three datasets of the main experiment
(`preferences_steps<k>.csv`, k = 20, 60, 100 Leap&Shift steps per
comparison; columns `assessor`, `top_item`, `bottom_item`) and, in
`data/sensitivity/<dataset>/`, the datasets of the sensitivity study with the
assessors' central rankings (`latent_rankings.csv`: `assessor`, `item`, `rank`,
1 = best). `data/sensitivity/` is deleted and regenerated at every run of
`run_sensitivity.py`. Its folder names are short: `n20_steps60_mult1.5_base50`
means `n_items` = 20, `inconsistency_steps` = 60, `comparisons_per_item` = 1.5,
`heterogeneity_steps` = 50.

## Requirements

- **Python 3.11** with the packages in [requirements.txt](requirements.txt):
  `pip install -r requirements.txt`
- **R 4.4** with the package versions in [R_sessionInfo.txt](R_sessionInfo.txt).
  Install these exact versions with:

  ```sh
  Rscript -e 'install.packages("remotes")' -e '
    remotes::install_version("BayesMallows", "2.2.6")
    remotes::install_version("dplyr", "1.1.4")
    remotes::install_version("ggplot2", "3.5.2")
    remotes::install_version("patchwork", "1.3.1")
    remotes::install_version("purrr", "1.0.4")
    remotes::install_version("tidyr", "1.3.1")'
  ```

  Other versions of BayesMallows may give slightly different posterior
  samples. The binary-classification figures use the cairo graphics device,
  which on macOS needs [XQuartz](https://www.xquartz.org).
- **rsvg-convert** (librsvg), used to write the preference figures as PDFs with
  the text converted to outlines:
  - macOS: `brew install librsvg`
  - Debian/Ubuntu: `sudo apt install librsvg2-bin`
  - Fedora: `sudo dnf install librsvg2-tools`
  - conda: `conda install -c conda-forge librsvg`

## How to run

Everything (about 20 minutes):

```sh
sh run_all.sh
```

Or one script at a time, in this order. All scripts find their own files, so
they can be run from any folder; the commands below start from the repository
root.

```sh
Rscript binary_classification/run_experiment.R    # about 2 seconds
Rscript binary_classification/run_sensitivity.R   # about 11 minutes
python3 pairwise_comparisons/run_experiment.py    # about 1.5 minutes
python3 pairwise_comparisons/run_sensitivity.py   # about 6.5 minutes
python3 pairwise_comparisons/make_plots.py        # a few seconds
```

`run_experiment.R` accepts case names, e.g.
`Rscript binary_classification/run_experiment.R constant_high`;
`run_sensitivity.R` accepts the number of replicates (default 100) and an
output folder; `run_sensitivity.py --quick` is a small test that runs in a few
seconds. `run_experiment.py` and `run_sensitivity.py` call `generate_data.R`
and `run_mallows.R` through `Rscript`. All seeds are fixed, so every result is
reproduced exactly, except the runtimes.

## Where the paper's numbers come from

| Numbers | Source |
|---|---|
| Classification counts in Section 6 and Figure 1 (constant error, high inconsistency: cardinality-AR 195 correct, 5 abstentions, 0 errors; logistic regression 182 correct, 18 errors) | console output of `binary_classification/run_experiment.R` (table "correct / errors / abstentions" for each case) |
| Accuracies with logistic error, high inconsistency (98.5% cardinality-AR vs. 97.5% logistic regression) | console output of `binary_classification/run_experiment.R`, case `logistic_high`: correct / 200 prediction points |
| Preference data in Section 6 (N = 200 assessors, n = 20 items, central rankings 50 Leap&Shift steps from the identity, m_j ~ Poisson(30) comparisons per assessor, 20 / 60 / 100 steps per comparison) | default options of `pairwise_comparisons/generate_data.R` (Poisson(30) = Poisson(n x `comparisons_per_item`) with `comparisons_per_item` = 1.5) |
| Correlations with Mallows in Figure 2 | console output of `pairwise_comparisons/run_experiment.py`; they can be recomputed from `pairwise_comparisons/results/pair_frequencies.csv` |
| Classification sensitivity and runtime table (supplement) | `binary_classification/results/sensitivity.csv` |
| Preference sensitivity and runtime table (supplement) | `pairwise_comparisons/results/sensitivity.csv` |
| Mallows runtimes and posterior mean of alpha (supplement) | `pairwise_comparisons/results/mallows_times.csv` |

## Figures

| Figure | Content | Script | Output file |
|---|---|---|---|
| Paper, Figure 1 | Logistic regression vs. cardinality-AR, constant error, high inconsistency | `binary_classification/run_experiment.R` | `binary_classification/plots/constant_high.pdf` |
| Paper, Figure 2 | Mallows posterior probabilities vs. relative frequencies (raw data, cardinality-CAR) | `pairwise_comparisons/make_plots.py` | `pairwise_comparisons/plots/preferences_mallows.pdf` |
| Supplement | Logistic error, high inconsistency | `binary_classification/run_experiment.R` | `binary_classification/plots/logistic_high.pdf` |
| Supplement | Confusion matrices, high inconsistency | `binary_classification/run_experiment.R` | `binary_classification/plots/constant_high_confusion.pdf`, `binary_classification/plots/logistic_high_confusion.pdf` |
| Supplement | Deduced pairs per assessor, four semantics | `pairwise_comparisons/make_plots.py` | `pairwise_comparisons/plots/deductions_per_assessor.pdf` |
| Supplement | Cardinality-AR vs. cardinality-CAR relative frequencies | `pairwise_comparisons/make_plots.py` | `pairwise_comparisons/plots/car_vs_ar.pdf` |
| Supplement | Sensitivity: agreement with Mallows | `pairwise_comparisons/make_plots.py` | `pairwise_comparisons/plots/sensitivity_agreement.pdf` |
| Supplement | Sensitivity: runtimes of cardinality-CAR and Mallows | `pairwise_comparisons/make_plots.py` | `pairwise_comparisons/plots/sensitivity_runtime.pdf` |

`run_experiment.R` also writes the low-inconsistency cases
(`constant_low*.pdf`, `logistic_low*.pdf`), which are not in the paper.
`make_plots.py` reads the CSV files in `pairwise_comparisons/results/` and
stops with an error if a value would fall outside the axis limits. The box
plots of deduced pairs include every assessor; in these data every assessor
has at least one deduction under every semantic.

## Paper notation in the code

| Paper | Code |
|---|---|
| Binary data D, sorted x_1 < ... < x_n; repairs R_{x_i} (Section 4) | `binary_classification/functions.R`: split i of `repair_sizes()` is R_{x_{i-1}} |
| Proposition 2 (inclusion-maximal repairs), Propositions 3 and 4 (inclusion- and cardinality-AR deductions) | `cardinality_ar()` in `binary_classification/functions.R`, O(n) after sorting |
| Error parameters s (logistic) and p (constant) | `scale` and `epsilon` in `binary_classification/` |
| Preference edge set P, transitive closure P^+ = clc(P) (Section 5) | `_closure()` in `pairwise_comparisons/functions.py` |
| safe(P) = {(i, j) in P^+ \ P : (j, i) not in P^+}, the pairs between different SCCs | `_safe_pairs()` |
| Cardinality-maximal repairs (complements of the MFAS of P) and cardinality-AR | `_cardinality_repairs()`, `_cardinality_ar_edges()` |
| Inclusion-AR (one feasibility check per pair) | `_inclusion_ar_deducible()` |
| Proposition 5: CAR = AR deductions plus safe(P), for inclusion and cardinality | `cardinality_deduction()`, `inclusion_deduction()` |

## Mallows model

`run_mallows.R` fits a Bayesian Mallows model with BayesMallows 2.2.6:
footrule distance, Bernoulli error model for the pairwise preferences,
BayesMallows' default priors, one MCMC chain of 50,000 iterations with a
burn-in of 10,000, and the augmented rankings saved every 50 iterations
(thinning 50). The posterior probability that item i is ranked above item j
is the share of post-burn-in augmented rankings, over all assessors, that
rank i above j. All fits of one call of `run_mallows.R` share a single seed
(123) and are run in the order given.

## Results files

### binary_classification/results/

`<case>_confusion.csv` (written by `run_experiment.R`, e.g.
`constant_high_confusion.csv`): the counts shown in the confusion-matrix
figures, one row per method and cell. Columns: `method` (logistic regression
or cardinality-AR), `truth` (true label, 0 or 1), `predicted` (0, 1 or NA =
abstention), `n` (number of prediction points).

`sensitivity.csv`: one row per setting (`error_model`, `noise_level`, `n`).
For every setting, 100 data sets are simulated (seeds 1 to 100,
`set.seed(replicate)`); the `_mean` and `_sd` columns are the mean and
standard deviation over these replicates.

| Column | Meaning |
|---|---|
| `error_model` | `constant` (every label flipped with probability p) or `logistic` (error probability sigma(-\|x\| / s) = 1 / (1 + exp(\|x\| / s))) |
| `noise_level` | p for the constant model, s for the logistic model (paper: p = 0.1, 0.4 and s = 1, 3); in the code, `epsilon` and `scale` |
| `n` | number of observed points |
| `ar_coverage_mean`, `_sd` | share of the prediction points (midpoints between observed points) where cardinality-AR deduces a label |
| `ar_accuracy_mean`, `_sd` | accuracy of cardinality-AR on the points where it deduces a label |
| `logistic_accuracy_mean`, `_sd` | accuracy of logistic regression on all prediction points |
| `logistic_accuracy_on_ar_points_mean`, `_sd` | accuracy of logistic regression on the points where cardinality-AR deduces a label |
| `ar_time_ms_mean` | runtime of cardinality-AR, including sorting (ms; mean per call over 100 calls, then over replicates) |
| `logistic_time_ms_mean` | runtime of logistic regression (ms; same) |

### pairwise_comparisons/results/

The three datasets of the main experiment differ in inconsistency:
`inconsistency_steps` = 20 (low), 60 (medium) and 100 (high) Leap&Shift
steps per comparison. These are the inconsistency levels 1, 2 and 3 of the
paper (Dataset 1 = 20 steps).

`mallows_times.csv`: one row per Mallows fit (200 assessors, 20 items, 50,000
iterations, burn-in 10,000; see "Mallows model").

| Column | Meaning |
|---|---|
| `inconsistency_steps` | dataset (20, 60, 100) |
| `mallows_time_s` | runtime, MCMC fit and pair probabilities (s) |
| `alpha_mean` | posterior mean of the Mallows scale parameter alpha |

`deductions_per_assessor.csv`: one row per dataset, semantic and assessor.

| Column | Meaning |
|---|---|
| `inconsistency_steps` | dataset (20, 60, 100) |
| `semantic` | inclusion-AR, cardinality-AR, inclusion-CAR or cardinality-CAR |
| `assessor` | assessor id |
| `n_deduced` | number of item pairs the semantic deduces for the assessor |

`pair_frequencies.csv`: one row per dataset and item pair (i < j).

| Column | Meaning |
|---|---|
| `inconsistency_steps` | dataset (20, 60, 100) |
| `item_i`, `item_j` | the two items |
| `mallows_probability` | Mallows posterior probability that item_i is ranked above item_j (see "Mallows model") |
| `raw_frequency` | share of the comparisons of i and j, over all assessors, that prefer i |
| `ar_frequency` | the same share among the cardinality-AR deductions |
| `car_frequency` | the same share among the cardinality-CAR deductions |

A pair that nobody compares (or deduces) has frequency 0; in these data
every pair is compared. `run_experiment.py` prints, for each dataset, the
correlation of `raw_frequency`, `ar_frequency` and `car_frequency` with
`mallows_probability`.

`sensitivity.csv`: one row per setting of the sensitivity study. The first
row is the base setting, the paper's values (200 assessors, 20 items, 60
inconsistency steps, 1.5 comparisons per item, 50 heterogeneity steps), with
`varied_factor` = `base`. Every other row varies one factor and keeps the
others at the base values; the base row is a point of every factor's curve
(e.g. 60 inconsistency steps, 50 heterogeneity steps, 20 items), and is
computed once.

| Column | Meaning |
|---|---|
| `varied_factor`, `factor_value` | the factor varied in this setting and its value (`base` and empty for the base row) |
| `n_assessors` | number of assessors |
| `n_items` | number of items |
| `inconsistency_steps` | Leap&Shift steps per comparison (inconsistency of each assessor) |
| `comparisons_per_item` | expected comparisons per item and assessor |
| `heterogeneity_steps` | Leap&Shift steps from the consensus (identity) ranking to each assessor's central ranking |
| `share_cyclic_assessors` | share of assessors whose comparisons contain a cycle |
| `raw_accuracy` | share of the comparisons that agree with the assessor's central ranking (mean over assessors) |
| `car_coverage` | share of all n(n-1)/2 item pairs deduced by cardinality-CAR (mean over assessors) |
| `car_accuracy` | share of the cardinality-CAR deductions that agree with the assessor's central ranking (mean over assessors) |
| `car_time_ms_per_assessor` | cardinality-CAR runtime per assessor (ms) |
| `car_time_s` | cardinality-CAR runtime for all assessors (s) |
| `mallows_time_s` | Mallows runtime, fit and pair probabilities (s); empty above 40 items |
| `raw_mallows_correlation` | correlation of the raw relative frequencies with the Mallows probabilities |
| `car_mallows_correlation` | correlation of the cardinality-CAR relative frequencies with the Mallows probabilities |

The Mallows model is not fitted for 80 items: with an approximate normalising
constant the fit was unreliable (see the supplement).

`generate_data.R` takes options with the same names as these columns
(`n_assessors`, `n_items`, `inconsistency_steps`, `comparisons_per_item`,
`heterogeneity_steps`), plus `seed`, `out` and `latent`; see its header.

## Runtimes

Runtimes depend on the machine. The runtimes reported in the paper, in the
supplement and here were measured on an Apple M3 computer (8 cores, 16 GB of
memory) running macOS 26.6, R 4.4.2 and Python 3.11.11. The CP-SAT solver
(OR-Tools) uses all available cores by default, so the repair runtimes also
depend on the number of cores. The figures use Helvetica or Arial when
installed; on Linux, where these are often missing, matplotlib falls back to
DejaVu Sans, so the preference figures look slightly different.

## License

The code is released under the MIT license; see [LICENSE](LICENSE).
