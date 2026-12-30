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
#history. For all children the controls are added in steps (moves only, then
#starting point, then all covariates), and interaction models test whether the
#income groups differ from each other. (B) child fixed-effects models: does a
#child do worse in the year they move than in their own non-move years?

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
library(parallel)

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

#models are split across this many R processes. Each one holds a copy of the
#imputed data (about 0.5 GB), so keep it low on a computer with little memory.
N_CORES <- as.integer(Sys.getenv("N_CORES", "3"))

dat <- readRDS(file.path(data_file_dir, "imputed.rds"))

dir.create(results_dir, recursive = TRUE, showWarnings = FALSE)
dir.create(figures_dir, recursive = TRUE, showWarnings = FALSE)

## -----------------------------------------------------------------------------
## Part 2 - Model Specifications
## -----------------------------------------------------------------------------

OUTCOMES <- c(math = "Math", read = "Reading",
              social = "Social skills", extern = "Externalizing behavior",
              intern = "Internalizing behavior")

COVARIATES <- c("age_w1", "race", "male", "low_birth_wt", "multiple_birth",
                "married_at_birth", "parent_ed", "parent_employed",
                "immigrant_hh", "english_home", "first_time_k", "special_ed",
                "private_k", "private_5", "sch_moves", "frl_50plus", "locale")

MOBILITY <- list(
  cumulative = "cum_moves",
  frequency  = c("moves_1", "moves_2", "moves_3plus"),
  timing     = c("moved_k2", "moved_35"),
  by_grade   = c("moved_w4", "moved_w6", "moved_w7", "moved_w8", "moved_w9")
)

#Controls are added in three steps:
#Moves only = the mobility measure alone
#+ Starting point = plus moves before K and the same outcome in fall K
#+ All covariates = plus child, family, and school characteristics
STEPS <- c("Moves only", "+ Starting point", "+ All covariates")

SAMPLES <- c("All children", levels(dat$observed$income_group))

#One row per model: outcome x mobility measure x sample x step. The first two
#steps are run for all children only.
specs <- expand_grid(outcome = names(OUTCOMES), mobility = names(MOBILITY),
                     sample = SAMPLES, step = STEPS) %>%
  filter(step == "+ All covariates" | sample == "All children") %>%
  mutate(formula = pmap_chr(list(outcome, mobility, sample, step), function(o, m, s, st) {
    rhs <- c(MOBILITY[[m]],
             if (st != "Moves only") c("prek_moves", paste0(o, "_w1")),
             if (st == "+ All covariates") COVARIATES,
             if (st == "+ All covariates" && s == "All children") "income_group")
    paste0(o, "_w9 ~ ", paste(rhs, collapse = " + "))
  }))

#Interaction models: does the link between moves and outcomes differ between
#income groups? (A result that is significant in one group and not in another
#does not show that the groups differ.) Never low-income is the reference group.
int_specs <- expand_grid(outcome = names(OUTCOMES), mobility = c("cumulative", "timing"),
                         sample = "All children", step = "+ All covariates") %>%
  mutate(formula = map2_chr(outcome, mobility, function(o, m) {
    rhs <- c(paste0(MOBILITY[[m]], " * income_group"), "prek_moves",
             paste0(o, "_w1"), COVARIATES)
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
  keep <- rhs[map_lgl(rhs, function(v) all(map_lgl(strsplit(v, ":")[[1]], ~
    n_distinct(datasets[[1]][[.x]], na.rm = TRUE) > 1)))]
  formula <- paste(all.vars(f)[1], "~", paste(keep, collapse = " + "))
  fits <- lapply(datasets, function(d) fit_replicate_wls(as.formula(formula), d))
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
                 sample = spec$sample, step = spec$step, method = method, n = nrow(ds[[1]]),
                 outcome_sd = sd_y,
                 across(c(estimate, std_error, conf_low, conf_high),
                        ~ .x / sd_y, .names = "{.col}_sd"))
}

## -----------------------------------------------------------------------------
## Part 4 - Survey-Weighted Regressions (MI pooled + listwise check)
## -----------------------------------------------------------------------------

#start the worker processes. Each loads the packages, helpers, and data itself.
start_workers <- function() {
  cl <- makeCluster(N_CORES)
  clusterExport(cl, c("data_file_dir", "function_dir", "OUTCOMES", "SAMPLES"))
  clusterEvalQ(cl, {
    library(dplyr); library(tidyr); library(purrr); library(stringr)
    library(survey); library(mitools)
    source(file.path(function_dir, "functions.R"))
    dat <- readRDS(file.path(data_file_dir, "imputed.rds"))
    NULL
  })
  cl
}
cl <- start_workers()
clusterExport(cl, c("specs", "int_specs", "subset_sample", "outcome_sd", "fit_pool",
                    "safely_fit", "run_spec"))

message("Fitting ", nrow(specs) + nrow(int_specs), " models on ", length(dat$imputed),
        " imputed datasets...")
results_mi <- bind_rows(parLapplyLB(cl, seq_len(nrow(specs)), function(i)
  run_spec(dat$imputed, specs[i, ], "Multiple imputation")))
results_lw <- bind_rows(parLapplyLB(cl, seq_len(nrow(specs)), function(i)
  run_spec(list(dat$observed), specs[i, ], "Listwise deletion")))
results <- bind_rows(results_mi, results_lw)
write_csv(results, file.path(results_dir, "regression_results.csv"))

interactions <- bind_rows(parLapplyLB(cl, seq_len(nrow(int_specs)), function(i)
  run_spec(dat$imputed, int_specs[i, ], "Multiple imputation")))
write_csv(interactions, file.path(results_dir, "interaction_results.csv"))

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
    fit_replicate_wls(as.formula(f), long)
  })
  #SD of the outcome across children and rounds, to express estimates in SD units
  sd_y <- mean(map_dbl(datasets, function(d) {
    long <- to_long(subset_sample(d, s), o) %>% filter(wave %in% waves)
    w <- long[[WEIGHT]]
    sqrt(sum(w * (long$y - weighted.mean(long$y, w))^2) / sum(w))
  }))
  tidy_pooled(if (length(fits) > 1) MIcombine(fits) else fits[[1]]) %>%
    mutate(outcome_sd = sd_y,
           across(c(estimate, std_error, conf_low, conf_high),
                  ~ .x / sd_y, .names = "{.col}_sd"))
}

fe_specs <- expand_grid(outcome = names(OUTCOMES), sample = SAMPLES,
                        waves = list(`K-5th (all rounds)` = WAVES,
                                     `1st-5th only` = c(4, 6, 7, 8, 9))) %>%
  mutate(waves_label = names(waves))

message("Fitting ", nrow(fe_specs), " fixed-effects models...")
clusterExport(cl, c("fe_specs", "to_long", "demean", "FE_X", "fit_fe"))
fe_results <- bind_rows(parLapplyLB(cl, seq_len(nrow(fe_specs)), function(i) {
  sp <- fe_specs[i, ]
  safely_fit(fit_fe(dat$imputed, sp$outcome, sp$sample, sp$waves[[1]]),
             paste("FE", sp$outcome, sp$sample)) %>%
    mutate(outcome = sp$outcome, sample = sp$sample, waves = sp$waves_label)
}))
stopCluster(cl)
write_csv(fe_results, file.path(results_dir, "fixed_effects_results.csv"))

## -----------------------------------------------------------------------------
## Part 6 - Weighted Descriptives (pooled across imputations)
## -----------------------------------------------------------------------------

desc_vars <- c("math_w9", "read_w9", "social_w9", "extern_w9", "intern_w9",
               "math_w1", "read_w1", "social_w1", "extern_w1", "intern_w1",
               "cum_moves", "moves_1", "moves_2", "moves_3plus",
               "prek_moves", "moved_k2", "moved_35", "sch_moves", "age_w1", "male",
               "race", "low_birth_wt", "first_time_k", "special_ed",
               "married_at_birth", "parent_ed", "parent_employed", "immigrant_hh",
               "english_home", "private_k", "locale")
descriptives <- map_dfr(SAMPLES, function(s) {
  means <- lapply(dat$imputed, function(d) {
    #keep every factor level, so that all samples have the same rows
    d <- if (s == "All children") d else filter(d, income_group == s)
    svymean(reformulate(desc_vars), ecls_design(d))
  })
  pooled <- MIcombine(means)
  tibble(sample = s, variable = names(coef(pooled)), mean = coef(pooled),
         se = sqrt(diag(vcov(pooled))), n = nrow(subset_sample(dat$imputed[[1]], s)))
})
write_csv(descriptives, file.path(results_dir, "descriptives.csv"))

## -----------------------------------------------------------------------------
## Part 7 - Data for the Python Machine-Learning Comparison
## -----------------------------------------------------------------------------

ml_vars <- c("childid", "math_w9", "read_w9", "cum_moves", "prek_moves",
             paste0("moved_w", c(4, 6, 7, 8, 9)), "math_w1", "read_w1",
             "social_w1", "extern_w1", "intern_w1", "income_group", "n_lowinc",
             setdiff(COVARIATES, c("private_5", "sch_moves", "frl_50plus")), WEIGHT)
write_csv(dat$imputed[[1]] %>% select(all_of(ml_vars)),
          file.path(data_file_dir, "ml_data.csv"))

## -----------------------------------------------------------------------------
## Part 8 - Figures
## -----------------------------------------------------------------------------

#Colors match yjeffrey77.github.io. Titles and notes are written in the report.
theme_set(theme_minimal(base_size = 13) +
            theme(panel.grid.minor = element_blank(), legend.position = "top",
                  strip.text = element_text(face = "bold")))
sample_cols <- c("All children" = "#263445", "Never low-income" = "#8fa3ba",
                 "Sometimes low-income" = "#ff8f5e", "Always low-income" = "#a8452a")
outcome_factor <- function(o) factor(OUTCOMES[o], levels = OUTCOMES,
                                     labels = sub(" behavior", "", OUTCOMES))

#Figure: the link between moves and outcomes as controls are added
p0 <- results %>%
  filter(term == "cum_moves", method == "Multiple imputation", sample == "All children") %>%
  mutate(outcome = outcome_factor(outcome), step = factor(step, levels = STEPS)) %>%
  ggplot(aes(x = estimate_sd, y = step, colour = step)) +
  geom_vline(xintercept = 0, colour = "grey60") +
  geom_pointrange(aes(xmin = conf_low_sd, xmax = conf_high_sd), size = 0.7) +
  facet_wrap(~ outcome, nrow = 1) +
  scale_colour_manual(values = c("#8fa3ba", "#5d7089", "#ff8f5e"), guide = "none") +
  scale_y_discrete(limits = rev) +
  scale_x_continuous(breaks = c(-0.1, 0, 0.1)) +
  labs(x = "Difference in 5th-grade outcome per year with a move (SD, 95% CI)", y = NULL)
ggsave(file.path(figures_dir, "stepwise_moves.png"), p0, width = 9.5, height = 2.6, dpi = 250)

#Figure: cumulative moves by income history
p1 <- results %>%
  filter(term == "cum_moves", step == "+ All covariates") %>%
  mutate(outcome = outcome_factor(outcome), sample = factor(sample, levels = SAMPLES)) %>%
  ggplot(aes(x = estimate_sd, y = sample, colour = sample, shape = method)) +
  geom_vline(xintercept = 0, colour = "grey60") +
  geom_pointrange(aes(xmin = conf_low_sd, xmax = conf_high_sd),
                  position = position_dodge(width = 0.6)) +
  facet_wrap(~ outcome, nrow = 1) +
  scale_colour_manual(values = sample_cols, guide = "none") +
  scale_y_discrete(limits = rev) +
  scale_x_continuous(breaks = c(-0.2, 0, 0.2)) +
  labs(x = "Difference in 5th-grade outcome per year with a move (SD, 95% CI)",
       y = NULL, shape = NULL)
ggsave(file.path(figures_dir, "cumulative_moves.png"), p1, width = 9.5, height = 4.2, dpi = 250)

#Figure: timing of moves, by period
p2 <- results %>%
  filter(mobility == "by_grade", method == "Multiple imputation",
         step == "+ All covariates", str_starts(term, "moved_w")) %>%
  mutate(grade = factor(c(moved_w4 = "K-1st", moved_w6 = "1st-2nd", moved_w7 = "2nd-3rd",
                          moved_w8 = "3rd-4th", moved_w9 = "4th-5th")[term],
                        levels = c("K-1st", "1st-2nd", "2nd-3rd", "3rd-4th", "4th-5th")),
         outcome = outcome_factor(outcome), sample = factor(sample, levels = SAMPLES)) %>%
  ggplot(aes(x = grade, y = estimate_sd, colour = sample, group = sample)) +
  geom_hline(yintercept = 0, colour = "grey60") +
  geom_pointrange(aes(ymin = conf_low_sd, ymax = conf_high_sd),
                  position = position_dodge(width = 0.6)) +
  facet_wrap(~ outcome, nrow = 2) +
  scale_x_discrete(guide = guide_axis(angle = 45)) +
  scale_colour_manual(values = sample_cols) +
  labs(x = "Period of the move", colour = NULL, y = "Difference in 5th-grade outcome (SD)")
ggsave(file.path(figures_dir, "move_timing.png"), p2, width = 9.5, height = 6, dpi = 250)

message("Done. Results in ", results_dir, ", figures in ", figures_dir)

## -----------------------------------------------------------------------------
## END SCRIPT
## -----------------------------------------------------------------------------
