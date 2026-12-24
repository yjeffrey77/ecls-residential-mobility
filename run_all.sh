#!/usr/bin/env bash
#Run the full pipeline from the project folder.
#  ./run_all.sh              real ECLS-K:2011 public-use data (C:/ECLS_K/2011)
#  ./run_all.sh --synthetic  fake data with the same layout (quick test)
set -euo pipefail
Rscript 01_get_data.R "$@"
Rscript 02_clean.R
Rscript 03_impute.R
Rscript 04_models.R
python 05_machine_learning.py
quarto render report/index.qmd
