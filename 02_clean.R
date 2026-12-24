################################################################################
##
## [ PROJ ] < ECLS-K Residential Mobility >
## [ FILE ] < 02_clean.R >
## [ AUTH ] < Jeffrey Yo >
## [ INIT ] < 12/23/26 >
##
################################################################################

#Goal: This file recodes the raw extract into one clean column per concept per
#survey round (for example, math_w9) and keeps the analytic sample: children
#with a positive K-5 longitudinal weight. The recode rules are in clean_raw()
#in R/functions.R.

################################################################################

## ---------------------------
## libraries
## ---------------------------

library(dplyr)
library(tidyr)
library(readr)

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
## Part 1 - Load Raw Extract
## -----------------------------------------------------------------------------

raw <- readRDS(file.path(data_file_dir, "eclsk11_extract.rds"))

## -----------------------------------------------------------------------------
## Part 2 - Clean Variables and Create Analytic Sample
## -----------------------------------------------------------------------------

clean <- clean_raw(raw)

#check sample size
message("Analytic sample: ", nrow(clean), " children, ", ncol(clean), " columns")

## -----------------------------------------------------------------------------
## Part 3 - Missing-Data Report
## -----------------------------------------------------------------------------

#share missing for every analysis column (the starting point for imputation)
missing <- clean %>%
  select(-childid, -all_of(c(WEIGHT, REP_WEIGHTS))) %>%
  summarise(across(everything(), ~ mean(is.na(.x)))) %>%
  pivot_longer(everything(), names_to = "variable", values_to = "pct_missing") %>%
  arrange(desc(pct_missing))

dir.create(results_dir, recursive = TRUE, showWarnings = FALSE)
write_csv(missing, file.path(results_dir, "missingness.csv"))

## -----------------------------------------------------------------------------
## Part 4 - Save Analytic File
## -----------------------------------------------------------------------------

saveRDS(clean, file.path(data_file_dir, "analytic_wide.rds"))

## -----------------------------------------------------------------------------
## END SCRIPT
## -----------------------------------------------------------------------------
