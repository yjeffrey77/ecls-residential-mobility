# Data

Nothing in this folder is committed. The ECLS-K:2011 public-use file stays where it
already is on your computer (`C:/ECLS_K/2011`, set by `ecls_dir` in `01_get_data.R`).
If it isn't there, `01_get_data.R` downloads it with `EdSurvey::downloadECLS_K()`.
The scripts write:

| File | Made by | Contents |
|---|---|---|
| `eclsk11_extract.rds` | `01_get_data.R` | the ~200 study variables, value labels kept |
| `analytic_wide.rds` | `02_clean.R` | one column per concept per round, analytic sample only |
| `imputed.rds` | `03_impute.R` | the imputed datasets plus the observed data |
| `ml_data.csv` | `04_models.R` | features for `05_machine_learning.py` |

The public-use file can be used without a license. Restricted-use ECLS-K:2011
data (census region, child's country of birth) are not used anywhere here.
