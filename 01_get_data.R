################################################################################
##
## [ PROJ ] < ECLS-K Residential Mobility >
## [ FILE ] < 01_get_data.R >
## [ AUTH ] < Jeffrey Yo >
## [ INIT ] < 12/23/26 >
##
################################################################################

#Goal: This file loads the ECLS-K:2011 public-use file (K-5th grade) and saves
#the ~200 variables this study needs to data/eclsk11_extract.rds.

#Note: The public-use file lives outside the project, in C:/ECLS_K/2011
#(childK5p.dat and ECLSK2011_K5PUF.sps). If that folder is not found, EdSurvey
#downloads the file (several GB) to the same place. Set use_synthetic to TRUE
#to test the pipeline on fake data with the same layout.

################################################################################

## ---------------------------
## libraries
## ---------------------------

library(EdSurvey)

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
## Part 1 - Settings
## -----------------------------------------------------------------------------

#folder with the ECLS-K:2011 public-use file (change if yours is elsewhere)
ecls_dir <- Sys.getenv("ECLS_DIR", "C:/ECLS_K/2011")

#TRUE = fake data for testing; running "Rscript 01_get_data.R --synthetic"
#also turns it on
use_synthetic <- FALSE
use_synthetic <- use_synthetic || "--synthetic" %in% commandArgs(trailingOnly = TRUE)

## -----------------------------------------------------------------------------
## Part 2 - Load the ECLS-K:2011 Public-Use File
## -----------------------------------------------------------------------------

if (use_synthetic) {
  source(file.path(function_dir, "make_synthetic.R"))
  raw <- make_synthetic_ecls(n = 4000)
  message("Made a synthetic extract. Results will not be meaningful.")
} else {
  #download the file only if it is not already on this computer
  if (!file.exists(file.path(ecls_dir, "childK5p.dat"))) {
    downloadECLS_K(root = dirname(dirname(ecls_dir)), years = 2011)
  }
  eclsk11 <- readECLS_K2011(path = ecls_dir,
                            filename = "childK5p.dat",
                            layoutFilename = "ECLSK2011_K5PUF.sps")

  #Keep codes such as "-9: NOT ASCERTAINED", so that 02_clean.R decides what
  #counts as missing, in one place. Requesting the weight also returns its 80
  #replicate weights. The argument that does this is called omittedLevels in
  #older versions of EdSurvey (e.g., 2.7) and dropOmittedLevels in newer ones.
  get_data_args <- list(eclsk11, varnames = RAW_VARS,
                        dropUnusedLevels = FALSE, defaultConditions = FALSE)
  omit_arg <- intersect(c("dropOmittedLevels", "omittedLevels"),
                        names(formals(EdSurvey::getData)))[1]
  get_data_args[[omit_arg]] <- FALSE
  raw <- do.call(EdSurvey::getData, get_data_args) %>%
    as_tibble()
}

#check that the data loaded and every variable came through. (If an earlier step
#failed, `raw` is R's built-in raw() function, not the data.)
stopifnot(is.data.frame(raw), all(RAW_VARS %in% names(raw)))

## -----------------------------------------------------------------------------
## Part 3 - Save Extract
## -----------------------------------------------------------------------------

dir.create(data_file_dir, showWarnings = FALSE)
saveRDS(raw[, RAW_VARS], file.path(data_file_dir, "eclsk11_extract.rds"))

#check extract size
message("Saved ", nrow(raw), " children x ", length(RAW_VARS), " variables")

## -----------------------------------------------------------------------------
## END SCRIPT
## -----------------------------------------------------------------------------
