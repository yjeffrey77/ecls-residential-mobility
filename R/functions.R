################################################################################
##
## [ PROJ ] < ECLS-K Residential Mobility >
## [ FILE ] < functions.R >
## [ AUTH ] < Jeffrey Yo >
## [ INIT ] < 12/23/26 >
##
################################################################################

#Goal: This file holds the settings, variable list, recode rules, and survey
#design helpers shared by every script. Each script loads it with
#source(file.path(function_dir, "functions.R")).

################################################################################

## ---------------------------
## libraries
## ---------------------------

library(dplyr)
library(tidyr)
library(purrr)
library(stringr)
library(tibble)
library(readr)

## -----------------------------------------------------------------------------
## Part 1 - Study Settings
## -----------------------------------------------------------------------------

#Waves used in the analysis. ECLS-K:2011 rounds 3 and 5 (fall of 1st and 2nd
#grade) only cover a subsample, so they are left out, as in the original study.
WAVES  <- c(1, 2, 4, 6, 7, 8, 9)
GRADES <- c(`1` = "Fall K", `2` = "Spring K", `4` = "Spring 1st",
            `6` = "Spring 2nd", `7` = "Spring 3rd", `8` = "Spring 4th",
            `9` = "Spring 5th")

#Child-level longitudinal weight (K through 5th grade) and its 80 replicates.
WEIGHT      <- "w9c19p_9t29b0"
REP_WEIGHTS <- paste0("w9c19p_9t29b", 1:80)

#Number of imputed datasets. Coley & Kull (2016) used 20. Override with the
#N_IMPUTATIONS environment variable for a quicker run.
N_IMP <- as.integer(Sys.getenv("N_IMPUTATIONS", "20"))
SEED  <- 2011

## -----------------------------------------------------------------------------
## Part 2 - Variables Pulled from the Public-Use File
## -----------------------------------------------------------------------------

by_wave <- function(pattern, waves = WAVES) sprintf(pattern, waves)

RAW_VARS <- c(
  "childid",
  #residential moves
  "p1numpla", "p4numpla", "p6moved", "p7moved", "p8moved", "p9moved",
  #outcomes: reading and math IRT scores, teacher-rated social skills
  by_wave("x%drscalk5"), by_wave("x%dmscalk5"),
  by_wave("x%dtchcon"), by_wave("x%dtchper"),
  by_wave("x%dtchint"), by_wave("x%dtchext"),
  "x4ktchcon", "x4ktchper", "x4ktchint", "x4ktchext",
  #school changes
  "x12chgsch", by_wave("x%ddest", c(4, 6, 7, 8, 9)),
  #child characteristics
  "x1kage_r", "x2kage_r", by_wave("x%dage", c(4, 6, 7, 8, 9)),
  "x_chsex_r", "x_raceth_r", "x1firkdg", "x2specs", "p1multip", "p2multip",
  "p1weighp", "p1weigho", "p1weighg", "p2weighp", "p2weigho", "p2weighg",
  #family characteristics
  "x12par1ed_i", "x12par2ed_i", "x1par1emp", "x1par2emp", "x12momar",
  by_wave("p%dcurmar"),
  "x2povty", by_wave("x%dpovty_i", c(4, 6, 7, 8, 9)),
  by_wave("x%dinccat_i", c(2, 4, 6, 7, 8, 9)),
  by_wave("p%dfstamp", c(1, 2, 4, 6, 8, 9)),
  "p2parct1", "p2parct2", "x12langst",
  #school characteristics
  "x2pubpri", "x9pubpri", "x9frmeal_i", "x2locale",
  #weights
  WEIGHT, REP_WEIGHTS
)

#Variables in the original (restricted-use) replication that are suppressed
#in the public-use file and therefore dropped here: census region (x*region),
#child's country of birth (p*bthplc, p4cntryb), biological mother's country of
#birth (p9bmcob), and two birth-weight screener items (p*weigh5, p*weigh3).

## -----------------------------------------------------------------------------
## Part 3 - Recoding Helpers
## -----------------------------------------------------------------------------

#Turn an ECLS-K value into its numeric code.
#
#EdSurvey returns labelled values such as "1: YES" or "-9: NOT ASCERTAINED".
#This keeps the leading number, so recodes can be written as simple numeric
#comparisons. Every negative code (not applicable, refused, don't know, not
#ascertained, suppressed) becomes NA.
as_code <- function(x) {
  if (is.factor(x)) x <- as.character(x)
  if (is.character(x)) {
    x <- suppressWarnings(as.numeric(str_extract(str_trim(x), "^-?[0-9.]+")))
  }
  x <- as.numeric(x)
  x[x < 0] <- NA
  x
}

#1 if x is one of `codes`, 0 if it is another valid code, NA if missing.
is_code <- function(x, codes) as.integer(ifelse(is.na(x), NA, x %in% codes))

#Low birth weight (< 2,500 g, or under 5 lb 9 oz) from pounds/ounces/grams,
#using the round-1 parent interview first and round 2 as a fallback.
low_birth_weight <- function(lb1, oz1, g1, lb2, oz2, g2) {
  one_round <- function(lb, oz, g) {
    grams <- dplyr::coalesce(g, lb * 453.592 + dplyr::coalesce(oz, 0) * 28.3495)
    #5 lb with unknown ounces cannot be classified
    grams[!is.na(lb) & lb == 5 & is.na(oz) & is.na(g)] <- NA
    as.integer(grams < 2500)
  }
  dplyr::coalesce(one_round(lb1, oz1, g1), one_round(lb2, oz2, g2))
}

#Highest education of the two parents, collapsed to 4 levels:
#1 = less than high school, 2 = high school, 3 = some college/vocational,
#4 = bachelor's or higher.
collapse_ed <- function(code) {
  case_when(code <= 2 ~ 1, code == 3 ~ 2, code %in% 4:5 ~ 3, code >= 6 ~ 4)
}

## -----------------------------------------------------------------------------
## Part 4 - Clean Raw Data (before imputation)
## -----------------------------------------------------------------------------

#Build the wide analytic file from the raw extract.
#Output columns follow the pattern <concept>_w<wave>, e.g. math_w9.
clean_raw <- function(raw) {
  d <- raw %>% mutate(across(-childid, as_code)) #weights stay positive

  out <- tibble(childid = as.character(raw$childid))

  #Residential moves. moved_w1 = any move between birth and fall K;
  #moved_w4..w9 = moved since the previous parent interview.
  out <- out %>% mutate(
    prek_moves = pmax(d$p1numpla - 1, 0), #number of moves birth to K
    moved_w1   = as.integer(d$p1numpla > 1),
    moved_w4   = as.integer(d$p4numpla > 1),
    moved_w6   = is_code(d$p6moved, 1),
    moved_w7   = is_code(d$p7moved, 1),
    moved_w8   = is_code(d$p8moved, 1),
    moved_w9   = is_code(d$p9moved, 1)
  )

  #Outcomes for every wave.
  for (w in WAVES) {
    k <- function(v) d[[sprintf(v, w)]]
    #Wave-4 kindergarten repeaters have their teacher ratings in x4k* columns
    tch <- function(v) {
      x <- d[[sprintf("x%dtch%s", w, v)]]
      if (w == 4) x <- coalesce(d[[paste0("x4ktch", v)]], x)
      x
    }
    out[[paste0("read_w", w)]]    <- k("x%drscalk5")
    out[[paste0("math_w", w)]]    <- k("x%dmscalk5")
    out[[paste0("selfctl_w", w)]] <- tch("con")
    out[[paste0("interp_w", w)]]  <- tch("per")
    out[[paste0("intern_w", w)]]  <- tch("int")
    out[[paste0("extern_w", w)]]  <- tch("ext")
  }

  #School changes: between fall and spring K, then "moved to destination
  #school" flags for later rounds.
  out <- out %>% mutate(
    schchg_w2 = as.integer(d$x12chgsch > 1),
    schchg_w4 = d$x4dest, schchg_w6 = d$x6dest, schchg_w7 = d$x7dest,
    schchg_w8 = d$x8dest, schchg_w9 = d$x9dest
  )

  #Time-varying family covariates (used by the fixed-effects models). Each is
  #stored only for the rounds where it was measured; 04_models.R fills the
  #gaps (fall K, 3rd-grade food stamps) from the nearest round.
  pov <- c(`2` = "x2povty", `4` = "x4povty_i", `6` = "x6povty_i",
           `7` = "x7povty_i", `8` = "x8povty_i", `9` = "x9povty_i")
  for (w in c(2, 4, 6, 7, 8, 9)) {
    out[[paste0("lowinc_w", w)]] <- as.integer(d[[pov[[as.character(w)]]]] < 3) #< 200% FPL
    out[[paste0("inc50k_w", w)]] <- as.integer(d[[sprintf("x%dinccat_i", w)]] <= 10) #<= $50,000
  }
  for (w in c(1, 2, 4, 6, 8, 9)) {
    out[[paste0("fstamp_w", w)]] <- is_code(d[[sprintf("p%dfstamp", w)]], 1)
  }
  ages <- c(`1` = "x1kage_r", `2` = "x2kage_r", `4` = "x4age", `6` = "x6age",
            `7` = "x7age", `8` = "x8age", `9` = "x9age")
  for (w in WAVES) {
    out[[paste0("married_w", w)]] <- is_code(d[[sprintf("p%dcurmar", w)]], 1)
    out[[paste0("age_w", w)]]     <- d[[ages[[as.character(w)]]]]
  }

  #Time-invariant child, family, and school covariates.
  pared <- pmax(collapse_ed(d$x12par1ed_i), collapse_ed(d$x12par2ed_i), na.rm = TRUE)
  out <- out %>% mutate(
    male          = is_code(d$x_chsex_r, 1),
    race          = factor(case_when(
                      d$x_raceth_r == 1 ~ "White",
                      d$x_raceth_r == 2 ~ "Black",
                      d$x_raceth_r %in% 3:4 ~ "Hispanic",
                      d$x_raceth_r %in% 5:6 ~ "Asian/Pacific Islander",
                      d$x_raceth_r == 7 ~ "American Indian/Alaska Native",
                      d$x_raceth_r == 8 ~ "Multiracial"),
                      levels = c("White", "Black", "Hispanic",
                                 "Asian/Pacific Islander",
                                 "American Indian/Alaska Native", "Multiracial")),
    first_time_k  = is_code(d$x1firkdg, 1),
    special_ed    = is_code(d$x2specs, 1),
    multiple_birth = is_code(coalesce(d$p1multip, d$p2multip), 2),
    low_birth_wt  = low_birth_weight(d$p1weighp, d$p1weigho, d$p1weighg,
                                     d$p2weighp, d$p2weigho, d$p2weighg),
    parent_ed     = factor(pared, levels = 1:4,
                           labels = c("Less than HS", "High school",
                                      "Some college", "BA or higher")),
    parent_employed = as.integer(pmax(is_code(d$x1par1emp, 1:2),
                                      is_code(d$x1par2emp, 1:2), na.rm = TRUE)),
    married_at_birth = is_code(d$x12momar, 1),
    immigrant_hh  = as.integer(pmax(is_code(d$p2parct1, 2:3),
                                    is_code(d$p2parct2, 2:3), na.rm = TRUE)),
    english_home  = is_code(d$x12langst, 2),
    private_k     = is_code(d$x2pubpri, 2),
    private_5     = is_code(d$x9pubpri, 2),
    frl_50plus    = is_code(d$x9frmeal_i, 3:4),
    locale        = factor(d$x2locale, levels = 1:4,
                           labels = c("City", "Suburb", "Town", "Rural"))
  )

  #Weights, kept as-is.
  out <- bind_cols(out, d[, c(WEIGHT, REP_WEIGHTS)])

  #Analytic sample: children with a positive K-5 longitudinal weight.
  out %>% filter(.data[[WEIGHT]] > 0)
}

## -----------------------------------------------------------------------------
## Part 5 - Derive Study Variables (after imputation)
## -----------------------------------------------------------------------------

derive_vars <- function(d) {
  #Composites, following Coley & Kull (2016): cognitive = mean of reading and
  #math; social skills = mean of self-control and interpersonal skills.
  for (w in WAVES) {
    d[[paste0("cog_w", w)]]    <- (d[[paste0("read_w", w)]] + d[[paste0("math_w", w)]]) / 2
    d[[paste0("social_w", w)]] <- (d[[paste0("selfctl_w", w)]] + d[[paste0("interp_w", w)]]) / 2
  }
  d %>% mutate(
    #Cumulative number of years with a move, K through 5th grade (0-5)
    cum_moves   = moved_w4 + moved_w6 + moved_w7 + moved_w8 + moved_w9,
    moves_1     = as.integer(cum_moves == 1),
    moves_2     = as.integer(cum_moves == 2),
    moves_3plus = as.integer(cum_moves >= 3),
    #Timing: early (K-2nd) vs. later (3rd-5th) elementary school
    moved_k2    = as.integer(moved_w4 == 1 | moved_w6 == 1),
    moved_35    = as.integer(moved_w7 == 1 | moved_w8 == 1 | moved_w9 == 1),
    sch_moves   = schchg_w2 + schchg_w4 + schchg_w6 + schchg_w7 + schchg_w8 + schchg_w9,
    #Family income history: number of rounds below 200% of poverty, K-5th
    n_lowinc    = lowinc_w2 + lowinc_w4 + lowinc_w6 + lowinc_w7 + lowinc_w8 + lowinc_w9,
    income_group = factor(case_when(n_lowinc == 6 ~ "Always low-income",
                                    n_lowinc >= 1 ~ "Sometimes low-income",
                                    n_lowinc == 0 ~ "Never low-income"),
                          levels = c("Never low-income", "Sometimes low-income",
                                     "Always low-income"))
  )
}

## -----------------------------------------------------------------------------
## Part 6 - Survey Design Helpers
## -----------------------------------------------------------------------------

#Replicate-weight design for ECLS-K:2011. NCES uses paired jackknife (JK2)
#replicate weights, so the variance multiplier is 1.
ecls_design <- function(d) {
  withCallingHandlers(
    survey::svrepdesign(
      data = d, weights = ~w9c19p_9t29b0,
      repweights = as.matrix(d[, REP_WEIGHTS]),
      type = "JK2", combined.weights = TRUE, mse = TRUE
    ),
    warning = function(w) if (grepl("not needed", conditionMessage(w))) invokeRestart("muffleWarning")
  )
}

#Weighted least squares with replicate-weight standard errors.
#
#Gives the same coefficients and standard errors as survey::svyglm() with
#ecls_design() (checked in tests/test_models.R), but solves the normal equations
#directly, which is much faster when a model is refit for 80 replicates x 20
#imputed datasets. The variance is the sum of squared deviations of the replicate
#estimates from the full-sample estimate (JK2, multiplier 1).
fit_replicate_wls <- function(formula, d) {
  mf <- model.frame(formula, d, na.action = na.omit)
  X  <- model.matrix(formula, mf)
  y  <- model.response(mf)
  kept <- setdiff(seq_len(nrow(d)), attr(mf, "na.action"))
  W  <- as.matrix(d[kept, c(WEIGHT, REP_WEIGHTS)])
  B  <- vapply(seq_len(ncol(W)), function(r) {
    s <- sqrt(W[, r])
    Xs <- X * s
    drop(solve(crossprod(Xs), crossprod(Xs, y * s)))
  }, numeric(ncol(X)))
  B <- matrix(B, nrow = ncol(X), dimnames = list(colnames(X), NULL))
  structure(list(coefficients = B[, 1],
                 vcov = tcrossprod(B[, -1, drop = FALSE] - B[, 1]),
                 df.residual = qr(W[, -1])$rank - ncol(X)),
            class = "replicate_wls")
}
vcov.replicate_wls <- function(object, ...) object$vcov

#Tidy a pooled (MIcombine) or single model into a coefficient table.
tidy_pooled <- function(fit) {
  est <- coef(fit)
  se  <- sqrt(diag(vcov(fit)))
  df  <- if (inherits(fit, "MIresult")) fit$df else rep(fit$df.residual, length(est))
  tibble(term = names(est), estimate = unname(est), std_error = unname(se),
         df = unname(df),
         p_value = 2 * pt(-abs(estimate / std_error), pmax(df, 1)),
         conf_low = estimate - qt(0.975, pmax(df, 1)) * std_error,
         conf_high = estimate + qt(0.975, pmax(df, 1)) * std_error)
}

## -----------------------------------------------------------------------------
## END SCRIPT
## -----------------------------------------------------------------------------
