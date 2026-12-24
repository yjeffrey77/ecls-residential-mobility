################################################################################
##
## [ PROJ ] < ECLS-K Residential Mobility >
## [ FILE ] < 04_models.R >
## [ AUTH ] < Jeffrey Yo >
## [ INIT ] < 12/23/26 >
##
################################################################################

#Goal: This file runs every study model:
#(A) survey-weighted regressions of 5th-grade outcomes on residential mobility
#(cumulative, frequency, and timing), for all children and by family income
#history, and (B) child fixed-effects models: does a child do worse in the
#year they move than in their own non-move years?

#Note: Each model is fit in every imputed dataset and pooled with Rubin's
#rules. A listwise-deletion version of (A) is kept as a robustness check.

################################################################################

## ---------------------------
## libraries
## ---------------------------

library(dplyr)
library(tidyr)
library(purrr)
library(stringr)
library(readr)
library(survey)
library(mitools)
library(ggplot2)

## ---------------------------
## directory paths
## ---------------------------

#see current directory (open ecls-residential-mobility.Rproj first, so that
#all paths start from the project folder)
getwd()

#create file directories
data_file_dir <- file.path(".", "data")
results_dir <- file.path(".", "output", "results")
figures_dir <- file.path(".", "output", "figures")
function_dir <- file.path(".", "R")

## ---------------------------
## helper functions
## ---------------------------

source(file.path(function_dir, "functions.R"))

## -----------------------------------------------------------------------------
## Part 1 - Load Imputed Data
## -----------------------------------------------------------------------------

options(survey.lonely.psu = "adjust")

dat <- readRDS(file.path(data_file_dir, "imputed.rds"))

dir.create(results_dir, recursive = TRUE, showWarnings = FALSE)
dir.create(figures_dir, recursive = TRUE, showWarnings = FALSE)

## -----------------------------------------------------------------------------
## Part 2 - Model Specifications
## -----------------------------------------------------------------------------

OUTCOMES <- c(math = "Math", read = "Reading",
              social = "Social skills", extern = "Externalizing behavior")

COVARIATES <- c("race", "male", "low_birth_wt", "multiple_birth",
                "married_at_birth", "parent_ed", "parent_employed",
                "immigrant_hh", "english_home", "first_time_k", "special_ed",
                "private_k", "private_5", "sch_moves", "frl_50plus", "locale")

MOBILITY <- list(
  cumulative = "cum_moves",
  frequency  = c("moves_1", "moves_2", "moves_3plus"),
  timing     = c("moved_k2", "moved_35"),
  by_grade   = c("moved_w4", "moved_w6", "moved_w7", "moved_w8", "moved_w9")
)

SAMPLES <- c("All children", levels(dat$observed$income_group))

#One row per model: outcome x mobility measure x sample
specs <- expand_grid(outcome = names(OUTCOMES), mobility = names(MOBILITY),
                     sample = SAMPLES) %>%
  mutate(formula = pmap_chr(list(outcome, mobility, sample), function(o, m, s) {
    rhs <- c(MOBILITY[[m]], "prek_moves", paste0(o, "_w1"), COVARIATES,
             if (s == "All children") "income_group")
    paste0(o, "_w9 ~ ", paste(rhs, collapse = " + "))
  }))

## -----------------------------------------------------------------------------
## Part 3 - Model Helper Functions
## -----------------------------------------------------------------------------

subset_sample <- function(d, s) {
  d <- if (s == "All children") d else filter(d, income_group == s)
  droplevels(d) #e.g. drop a race category with no children in a subgroup
}

#Weighted SD of the 5th-grade outcome, used to express estimates in SD units.
outcome_sd <- function(d, o) {
  y <- d[[paste0(o, "_w9")]]; w <- d[[WEIGHT]]
  sqrt(sum(w * (y - weighted.mean(y, w, na.rm = TRUE))^2, na.rm = TRUE) / sum(w[!is.na(y)]))
}

#Fit a model in every dataset and pool with Rubin's rules (MIcombine).
#With a single dataset (listwise deletion) the fit is returned as-is.
fit_pool <- function(datasets, formula) {
  #Drop predictors that do not vary in this sample (e.g. no child with 3+
  #moves in a small subgroup), which would otherwise stop the model.
  f <- as.formula(formula)
  rhs <- attr(terms(f), "term.labels")
  keep <- rhs[map_lgl(rhs, ~ n_distinct(datasets[[1]][[.x]], na.rm = TRUE) > 1)]
  formula <- paste(all.vars(f)[1], "~", paste(keep, collapse = " + "))
  fits <- lapply(datasets, function(d) svyglm(as.formula(formula), design = ecls_design(d)))
  tidy_pooled(if (length(fits) > 1) MIcombine(fits) else fits[[1]])
}

#A model that cannot be estimated (for example, a covariate with no variation
#in a small subgroup) is recorded as a note instead of stopping the run.
safely_fit <- function(expr, label) {
  tryCatch(expr, error = function(e) {
    message("  Skipped ", label, ": ", conditionMessage(e))
    tibble(term = NA_character_, estimate = NA_real_, std_error = NA_real_,
           df = NA_real_, p_value = NA_real_, conf_low = NA_real_,
           conf_high = NA_real_, note = conditionMessage(e))
  })
}

run_spec <- function(datasets, spec, method) {
  ds <- lapply(datasets, subset_sample, s = spec$sample)
  if (method == "Listwise deletion") {
    vars <- all.vars(as.formula(spec$formula))
    ds <- list(ds[[1]] %>% drop_na(all_of(vars)))
  }
  res <- safely_fit(fit_pool(ds, spec$formula),
                    paste(spec$outcome, spec$mobility, spec$sample, method))
  sd_y <- mean(map_dbl(ds, outcome_sd, o = spec$outcome))
  res %>% mutate(outcome = spec$outcome, mobility = spec$mobility,
                 sample = spec$sample, method = method, n = nrow(ds[[1]]),
                 outcome_sd = sd_y,
                 across(c(estimate, std_error, conf_low, conf_high),
                        ~ .x / sd_y, .names = "{.col}_sd"))
}

## -----------------------------------------------------------------------------
## Part 4 - Survey-Weighted Regressions (MI pooled + listwise check)
## -----------------------------------------------------------------------------

message("Fitting ", nrow(specs), " models on ", length(dat$imputed), " imputed datasets...")
results_mi <- map_dfr(seq_len(nrow(specs)), ~ run_spec(dat$imputed, specs[.x, ], "Multiple imputation"))
results_lw <- map_dfr(seq_len(nrow(specs)), ~ run_spec(list(dat$observed), specs[.x, ], "Listwise deletion"))
results <- bind_rows(results_mi, results_lw)
write_csv(results, file.path(results_dir, "regression_results.csv"))

## -----------------------------------------------------------------------------
## Part 5 - Child Fixed-Effects Models
## -----------------------------------------------------------------------------

#Long format: one row per child per wave. "moved" = moved since the previous
#round. Rounds without their own measure borrow the nearest round, as in the
#original replication: fall and spring K share the birth-to-K move indicator,
#the spring-K school change, and spring-K income; 3rd grade uses 2nd-grade
#food stamps.
to_long <- function(d, o) {
  d <- d %>% mutate(moved_w2 = moved_w1, schchg_w1 = schchg_w2,
                    lowinc_w1 = lowinc_w2, inc50k_w1 = inc50k_w2,
                    fstamp_w7 = fstamp_w6)
  map_dfr(WAVES, function(w) tibble(
    childid = d$childid, wave = w,
    y       = d[[paste0(o, "_w", w)]],
    moved   = d[[paste0("moved_w", w)]],
    age     = d[[paste0("age_w", w)]],
    inc50k  = d[[paste0("inc50k_w", w)]],
    fstamp  = d[[paste0("fstamp_w", w)]],
    schchg  = d[[paste0("schchg_w", w)]],
    married = d[[paste0("married_w", w)]],
    lowinc  = d[[paste0("lowinc_w", w)]],
    income_group = d$income_group
  ) %>% bind_cols(d[, c(WEIGHT, REP_WEIGHTS)]))
}

#Within-child transformation: subtracting each child's own mean removes
#everything about the child that does not change over time. Weights are
#constant within child, so this matches a weighted model with child dummies.
demean <- function(long, vars) {
  long %>% group_by(childid) %>%
    mutate(across(all_of(vars), ~ .x - mean(.x))) %>% ungroup()
}

#Time-varying controls. Child age is left out because, within a child, it
#moves almost one-for-one with the wave dummies.
FE_X <- c("moved", "inc50k", "fstamp", "schchg", "married", "lowinc")

fit_fe <- function(datasets, o, s, waves) {
  fits <- lapply(datasets, function(d) {
    long <- to_long(subset_sample(d, s), o) %>% filter(wave %in% waves)
    #wave dummies absorb grade-to-grade changes common to all children
    wave_d <- model.matrix(~ factor(wave), long)[, -1, drop = FALSE]
    colnames(wave_d) <- paste0("wave_", sort(unique(long$wave))[-1])
    long <- bind_cols(long, as_tibble(wave_d)) %>%
      demean(c("y", FE_X, colnames(wave_d)))
    #Drop controls with no within-child variation in this subgroup (e.g.
    #low-income status among always-low-income children).
    x <- c(FE_X, colnames(wave_d))
    x <- x[map_lgl(x, ~ var(long[[.x]]) > 1e-10)]
    f <- paste("y ~ 0 +", paste(x, collapse = " + "))
    svyglm(as.formula(f), design = ecls_design(long))
  })
  tidy_pooled(if (length(fits) > 1) MIcombine(fits) else fits[[1]])
}

fe_specs <- expand_grid(outcome = names(OUTCOMES), sample = SAMPLES,
                        waves = list(`K-5th (all rounds)` = WAVES,
                                     `1st-5th only` = c(4, 6, 7, 8, 9))) %>%
  mutate(waves_label = names(waves))

message("Fitting ", nrow(fe_specs), " fixed-effects models...")
fe_results <- map_dfr(seq_len(nrow(fe_specs)), function(i) {
  sp <- fe_specs[i, ]
  safely_fit(fit_fe(dat$imputed, sp$outcome, sp$sample, sp$waves[[1]]),
             paste("FE", sp$outcome, sp$sample)) %>%
    mutate(outcome = sp$outcome, sample = sp$sample, waves = sp$waves_label)
})
write_csv(fe_results, file.path(results_dir, "fixed_effects_results.csv"))

## -----------------------------------------------------------------------------
## Part 6 - Weighted Descriptives (pooled across imputations)
## -----------------------------------------------------------------------------

desc_vars <- c("math_w9", "read_w9", "social_w9", "extern_w9", "cum_moves",
               "prek_moves", "moved_k2", "moved_35", "sch_moves", "male",
               "low_birth_wt", "married_at_birth", "immigrant_hh", "english_home")
descriptives <- map_dfr(SAMPLES, function(s) {
  means <- lapply(dat$imputed, function(d) {
    svymean(reformulate(desc_vars), ecls_design(subset_sample(d, s)))
  })
  pooled <- MIcombine(means)
  tibble(sample = s, variable = desc_vars, mean = coef(pooled),
         se = sqrt(diag(vcov(pooled))), n = nrow(subset_sample(dat$imputed[[1]], s)))
})
write_csv(descriptives, file.path(results_dir, "descriptives.csv"))

## -----------------------------------------------------------------------------
## Part 7 - Data for the Python Machine-Learning Comparison
## -----------------------------------------------------------------------------

ml_vars <- c("childid", "math_w9", "read_w9", "cum_moves", "prek_moves",
             paste0("moved_w", c(4, 6, 7, 8, 9)), "math_w1", "read_w1",
             "social_w1", "extern_w1", "income_group", "n_lowinc",
             setdiff(COVARIATES, c("private_5", "sch_moves", "frl_50plus")), WEIGHT)
write_csv(dat$imputed[[1]] %>% select(all_of(ml_vars)),
          file.path(data_file_dir, "ml_data.csv"))

## -----------------------------------------------------------------------------
## Part 8 - Figures
## -----------------------------------------------------------------------------

theme_set(theme_minimal(base_size = 13) +
            theme(panel.grid.minor = element_blank(), legend.position = "top"))
sample_cols <- c("All children" = "#3b4a6b", "Never low-income" = "#8aa1c1",
                 "Sometimes low-income" = "#d18f4a", "Always low-income" = "#a63d40")

p1 <- results %>%
  filter(term == "cum_moves") %>%
  mutate(outcome = factor(OUTCOMES[outcome], levels = OUTCOMES),
         sample = factor(sample, levels = SAMPLES)) %>%
  ggplot(aes(x = estimate_sd, y = sample, colour = sample, shape = method)) +
  geom_vline(xintercept = 0, colour = "grey60") +
  geom_pointrange(aes(xmin = conf_low_sd, xmax = conf_high_sd),
                  position = position_dodge(width = 0.6)) +
  facet_wrap(~ outcome, nrow = 1) +
  scale_colour_manual(values = sample_cols, guide = "none") +
  scale_y_discrete(limits = rev) +
  labs(x = "Change in 5th-grade outcome per additional year with a move (SD units, 95% CI)",
       y = NULL, shape = NULL,
       title = "Cumulative residential moves and 5th-grade outcomes")
ggsave(file.path(figures_dir, "cumulative_moves.png"), p1, width = 12, height = 4.5, dpi = 150)

p2 <- results %>%
  filter(mobility == "by_grade", method == "Multiple imputation",
         str_starts(term, "moved_w")) %>%
  mutate(grade = factor(c(moved_w4 = "K-1st", moved_w6 = "1st-2nd", moved_w7 = "2nd-3rd",
                          moved_w8 = "3rd-4th", moved_w9 = "4th-5th")[term],
                        levels = c("K-1st", "1st-2nd", "2nd-3rd", "3rd-4th", "4th-5th")),
         outcome = factor(OUTCOMES[outcome], levels = OUTCOMES),
         sample = factor(sample, levels = SAMPLES)) %>%
  ggplot(aes(x = grade, y = estimate_sd, colour = sample, group = sample)) +
  geom_hline(yintercept = 0, colour = "grey60") +
  geom_pointrange(aes(ymin = conf_low_sd, ymax = conf_high_sd),
                  position = position_dodge(width = 0.6)) +
  facet_wrap(~ outcome, nrow = 1) +
  scale_colour_manual(values = sample_cols) +
  labs(x = "Grade span of the move", colour = NULL,
       y = "Difference in 5th-grade outcome (SD units)",
       title = "Does the timing of a move matter?")
ggsave(file.path(figures_dir, "move_timing.png"), p2, width = 12, height = 4.5, dpi = 150)

message("Done. Results in ", results_dir, ", figures in ", figures_dir)

## -----------------------------------------------------------------------------
## END SCRIPT
## -----------------------------------------------------------------------------
