################################################################################
##
## [ PROJ ] < ECLS-K Residential Mobility >
## [ FILE ] < 03_impute.R >
## [ AUTH ] < Jeffrey Yo >
## [ INIT ] < 12/23/26 >
##
################################################################################

#Goal: This file runs multiple imputation with chained equations (mice), then
#builds the derived study variables in each completed dataset ("impute, then
#transform").

#Note: Coley & Kull (2016) used 20 imputations. Set N_IMPUTATIONS=5 (or change
#N_IMP in R/functions.R) for a quicker run.

################################################################################

## ---------------------------
## libraries
## ---------------------------

library(dplyr)
library(mice)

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
## Part 1 - Load Analytic File
## -----------------------------------------------------------------------------

clean <- readRDS(file.path(data_file_dir, "analytic_wide.rds"))

#replicate weights are carried along but not imputed or used as predictors.
#The full-sample weight stays in as a predictor, the usual advice for
#imputing survey data.
to_impute <- clean %>% select(-childid, -all_of(REP_WEIGHTS))

## -----------------------------------------------------------------------------
## Part 2 - Set Up the Imputation Model
## -----------------------------------------------------------------------------

#binary indicators use predictive mean matching, which keeps values at 0/1 and
#is much faster than logistic models for ~90 variables. Race and locale use
#multinomial logit; parent education uses proportional odds.
meth <- make.method(to_impute, defaultMethod = c("pmm", "logreg", "polyreg", "polr"))
meth[WEIGHT] <- ""
to_impute$parent_ed <- factor(to_impute$parent_ed, ordered = TRUE)

#limit each variable's predictors to the ones that correlate with it, so the
#model stays stable and runs in minutes rather than hours
pred <- quickpred(to_impute, mincor = 0.15, minpuc = 0.25,
                  include = c(WEIGHT, "male", "race"))
pred[, WEIGHT] <- 1
pred[WEIGHT, ] <- 0

## -----------------------------------------------------------------------------
## Part 3 - Run Multiple Imputation
## -----------------------------------------------------------------------------

imp <- mice(to_impute, m = N_IMP, method = meth, predictorMatrix = pred,
            maxit = 10, seed = SEED, printFlag = FALSE)

#check for problems mice logged (for example, variables it dropped)
imp$loggedEvents

## -----------------------------------------------------------------------------
## Part 4 - Derive Study Variables in Each Dataset
## -----------------------------------------------------------------------------

#put IDs and replicate weights back, then derive the study variables
completed <- lapply(seq_len(N_IMP), function(i) {
  complete(imp, i) %>%
    mutate(parent_ed = factor(parent_ed, ordered = FALSE)) %>%
    bind_cols(clean %>% select(childid, all_of(REP_WEIGHTS))) %>%
    relocate(childid) %>%
    derive_vars()
})

## -----------------------------------------------------------------------------
## Part 5 - Save Imputed Data and Convergence Plot
## -----------------------------------------------------------------------------

#the observed (not imputed) data are kept for the listwise-deletion check
saveRDS(list(imputed = completed,
             observed = derive_vars(clean),
             logged_events = imp$loggedEvents),
        file.path(data_file_dir, "imputed.rds"))

#convergence plot for the report appendix
plot_vars <- c("math_w9", "read_w9", "selfctl_w9", "moved_w9")
plot_vars <- plot_vars[plot_vars %in% names(imp$imp)]

dir.create(figures_dir, recursive = TRUE, showWarnings = FALSE)
png(file.path(figures_dir, "imputation_convergence.png"), width = 1000, height = 700)
#one row per variable, all on one page (a png keeps only the last page)
print(plot(imp, plot_vars, layout = c(2, length(plot_vars))))
dev.off()

message("Saved ", N_IMP, " imputed datasets")

## -----------------------------------------------------------------------------
## END SCRIPT
## -----------------------------------------------------------------------------
