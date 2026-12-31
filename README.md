# Moving Through Elementary School

**How residential moves from kindergarten to 5th grade relate to children's math, reading, and social-behavioral skills.** Uses nationally representative data from the Early Childhood Longitudinal Study (ECLS-K:2011), public-use file.

📄 **Read the study**

- **Executive summary:** [web page](https://yjeffrey77.github.io/ecls-residential-mobility/summary.html) or [PDF](https://yjeffrey77.github.io/ecls-residential-mobility/moving-through-elementary-school-summary.pdf)
- **Technical report:** [web page](https://yjeffrey77.github.io/ecls-residential-mobility/) or [PDF](https://yjeffrey77.github.io/ecls-residential-mobility/moving-through-elementary-school.pdf)

![Cumulative moves and 5th-grade outcomes](output/figures/cumulative_moves.png)

## Questions

1. **How much?** Is the number of years a child moves, K–5th grade, related to 5th-grade outcomes?
2. **When?** Do early moves (K–2nd) matter more than later ones (3rd–5th)?
3. **For whom?** Do patterns differ for children whose families were never, sometimes, or always low-income?
4. **Within the same child:** does a child score lower in the year they move than in their own non-move years?

## Key findings

Results are for 5,320 children, pooled across 20 imputed datasets (the prediction models use the first one). Differences are in standard deviations (SD) of the 5th-grade outcome, with 95% confidence intervals in brackets.

- **How much?** Overall, moving had little or no relationship with 5th-grade outcomes once kindergarten skills and family background were taken into account. On its own, each year with a move went with a 5th-grade math score 2.35 points lower. That gap fell to 1.23 points after accounting for where children started, and to 0.28 points with all covariates. In SD units, the final estimates are 0.016 lower for math [-0.056, 0.024] and 0.014 lower for reading [-0.063, 0.035]. Neither is statistically significant, and social skills, externalizing (acting-out) behavior, and internalizing behavior (anxiety, sadness) showed no clear difference either.
- **When?** For children overall, neither early (K–2nd) nor later (3rd–5th) moves were significantly related to any of the five outcomes.
- **For whom?** The clearest subgroup patterns were in behavior. Among sometimes-low-income children, each additional year with a move was associated with 0.12 SD more externalizing behavior [0.04, 0.21], but the estimate was smaller and not significant with listwise deletion. Among never-low-income children, an early move was associated with 0.19 SD more [0.03, 0.36], and this held with listwise deletion. In the other direction, always-low-income children who moved early scored 0.18 SD higher in reading [0.04, 0.33], though this was not significant with listwise deletion. None of the 45 subgroup estimates remained significant after adjusting for the number of tests, so these are leads for future research.
- **Within the same child:** For children overall, scores in move years were not significantly different from the same child's other years.
- **Prediction:** Fall kindergarten math was the strongest predictor of both 5th-grade math and reading. Gradient boosting did only slightly better than linear regression (cross-validated R² of 0.55 vs. 0.52 for math and 0.45 vs. 0.42 for reading). Adding a child's moving history did not improve the predictions.

These are associations, not causal effects: families do not move at random.

## Methods at a glance

| | |
|---|---|
| **Data** | ECLS-K:2011 public-use file, 7 rounds (fall K to spring 5th grade), children with a positive K–5 longitudinal weight |
| **Missing data** | Multiple imputation with chained equations (`mice`, 20 datasets), pooled with Rubin's rules; listwise deletion kept as a robustness check |
| **Survey design** | Full-sample weight plus 80 paired-jackknife replicate weights (`survey::svrepdesign`, JK2) |
| **Models** | Survey-weighted regressions for cumulative, frequency, and timing measures of mobility, built up in steps (moves only, starting point, all covariates), run for all children and by family income history, with interaction tests of group differences; two-way (child and wave) fixed-effects models |
| **Machine learning** | Gradient boosting vs. linear regression in Python (`scikit-learn`), 5-fold survey-weighted cross-validation with and without the moving variables, permutation importance |
| **Testing** | `testthat` unit tests for every recode rule and for the regression solver (checked against `survey::svyglm`); a synthetic dataset with the same layout lets the whole pipeline run without the real data |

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
  index.qmd             the technical article (renders to docs/ for GitHub Pages)
  summary.qmd           the executive summary (also renders to docs/)
  styles.scss, fonts/   colors and font, matching yjeffrey77.github.io
tests/
  test_recodes.R        unit tests for the recodes
  test_models.R         unit test for the regression solver
render_report.sh        renders the article and summary as web pages and PDFs
run_all.sh              runs everything in order
```

## Reproduce

Requirements: R ≥ 4.1 with `EdSurvey`, `survey`, `mitools`, `mice`, `dplyr`, `tidyr`, `purrr`, `stringr`, `readr`, `ggplot2`, `testthat`; Python ≥ 3.10 (`pip install -r requirements.txt`); [Quarto](https://quarto.org).

Open `ecls-residential-mobility.Rproj` in RStudio and run the scripts in order, or from a terminal:

```bash
./run_all.sh               # real data
./run_all.sh --synthetic   # quick test on fake data
Rscript -e 'testthat::test_dir("tests")'
```

`01_get_data.R` reads the public-use file from `C:/ECLS_K/2011` (change `ecls_dir` at the top of the script, or set `ECLS_DIR`). If the file isn't there, it downloads it from NCES (several GB). Set `N_IMPUTATIONS=5` for a faster run. `04_models.R` uses three R processes, which you can change with `N_CORES`. See [report/README.md](report/README.md) to render only the article or its summary. No data are stored in this repository.

## Background

This project grew out of a 2021 graduate research paper on residential mobility, presented at AERA 2022. It replicates and extends Coley & Kull (2016) with a newer cohort, uses only the public-use file, and runs end to end from five numbered scripts, so anyone can reproduce it.

Coley, R. L., & Kull, M. (2016). Cumulative, timing-specific, and interactive models of residential mobility and children's cognitive and psychosocial skills. *Child Development, 87*(4), 1204–1220.

---

Jeffrey Yo, Ph.D. · [LinkedIn](https://www.linkedin.com/in/jeffrey-yo77) · [GitHub](https://github.com/yjeffrey77)
