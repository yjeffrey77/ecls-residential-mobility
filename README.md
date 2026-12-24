# Moving Through Elementary School

**How residential moves from kindergarten to 5th grade relate to children's math, reading, and social-behavioral skills.** Uses nationally representative data from the Early Childhood Longitudinal Study (ECLS-K:2011), public-use file.

📄 **[Read the full report](https://yjeffrey77.github.io/ecls-residential-mobility/)**

![Cumulative moves and 5th-grade outcomes](output/figures/cumulative_moves.png)

## Questions

1. **How much?** Is the number of years a child moves, K–5th grade, related to 5th-grade outcomes?
2. **When?** Do early moves (K–2nd) matter more than later ones (3rd–5th)?
3. **For whom?** Do patterns differ for children whose families were never, sometimes, or always low-income?
4. **Within the same child:** does a child score lower in the year they move than in their own non-move years?

## Key findings

<!-- Fill in 2-3 bullets from report/index.html after running on the real data, e.g.
- Each additional year with a move is associated with a __ SD lower 5th-grade math score.
- ...
-->

## Methods at a glance

| | |
|---|---|
| **Data** | ECLS-K:2011 public-use file, 7 rounds (fall K to spring 5th grade), children with a positive K–5 longitudinal weight |
| **Missing data** | Multiple imputation with chained equations (`mice`, 20 datasets), pooled with Rubin's rules; listwise deletion kept as a robustness check |
| **Survey design** | Full-sample weight plus 80 paired-jackknife replicate weights (`survey::svrepdesign`, JK2) |
| **Models** | Survey-weighted regressions for cumulative, frequency, and timing measures of mobility, run for all children and by family income history; two-way (child and wave) fixed-effects models |
| **Machine learning** | Gradient boosting vs. linear regression in Python (`scikit-learn`), 5-fold survey-weighted cross-validation, permutation importance |
| **Testing** | `testthat` unit tests for every recode rule; a synthetic dataset with the same layout lets the whole pipeline run without the real data |

## Project structure

```
01_get_data.R           loads the ECLS-K:2011 public-use file with EdSurvey and extracts ~200 variables
02_clean.R              one clean column per concept per survey round
03_impute.R             multiple imputation, then derived study variables
04_models.R             all regressions, fixed-effects models, descriptives, figures
05_machine_learning.py  gradient boosting vs. linear regression
R/
  functions.R           settings, variable list, recode rules, survey design helpers
  make_synthetic.R      fake data with the real file's layout, for testing
report/
  index.qmd             the write-up (renders to docs/ for GitHub Pages)
tests/
  test_recodes.R        unit tests
run_all.sh              runs everything in order
```

## Reproduce

Requirements: R ≥ 4.2 with `EdSurvey`, `survey`, `mitools`, `mice`, `dplyr`, `tidyr`, `purrr`, `stringr`, `readr`, `ggplot2`, `testthat`; Python ≥ 3.10 (`pip install -r requirements.txt`); [Quarto](https://quarto.org).

Open `ecls-residential-mobility.Rproj` in RStudio and run the scripts in order, or from a terminal:

```bash
./run_all.sh               # real data
./run_all.sh --synthetic   # quick test on fake data
Rscript -e 'testthat::test_dir("tests")'
```

`01_get_data.R` reads the public-use file from `C:/ECLS_K/2011` (change `ecls_dir` at the top of the script, or set `ECLS_DIR`). If the file isn't there, it downloads it from NCES (several GB). Set `N_IMPUTATIONS=5` for a faster run. No data are stored in this repository.

## Background

This repository rebuilds two earlier projects into one reproducible pipeline: a 2021 graduate research paper on residential mobility (presented at AERA 2022) and a 2022–23 master's thesis replicating Coley & Kull (2016), which used restricted-use data. Together they spanned dozens of script versions. This version follows the replication's design, uses only the public-use file, and runs end to end from five numbered scripts, so anyone can reproduce it.

Coley, R. L., & Kull, M. (2016). Cumulative, timing-specific, and interactive models of residential mobility and children's cognitive and psychosocial skills. *Child Development, 87*(4), 1204–1220.

---

Jeffrey Yo, Ph.D. · [LinkedIn](https://www.linkedin.com/in/jeffrey-yo77) · [GitHub](https://github.com/yjeffrey77)
