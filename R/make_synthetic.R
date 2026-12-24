################################################################################
##
## [ PROJ ] < ECLS-K Residential Mobility >
## [ FILE ] < make_synthetic.R >
## [ AUTH ] < Jeffrey Yo >
## [ INIT ] < 12/23/26 >
##
################################################################################

#Goal: This file makes fake data with the same variable names and value-label
#format as the EdSurvey extract, so the whole pipeline can run without the
#real file.

#Note: The numbers are invented. Do not interpret any results from them.

################################################################################

## -----------------------------------------------------------------------------
## Part 1 - Make Synthetic ECLS-K:2011 Extract
## -----------------------------------------------------------------------------

make_synthetic_ecls <- function(n = 4000, seed = 42) {
  set.seed(seed)
  lab <- function(code, labels) {
    out <- paste0(code, ": ", labels[as.character(code)])
    out[is.na(code)] <- "-9: NOT ASCERTAINED"
    out
  }
  add_missing <- function(x, p = 0.06) { x[runif(length(x)) < p] <- NA; x }
  yes_no <- c(`1` = "YES", `2` = "NO")

  ses    <- rnorm(n) #latent family resources
  pov    <- function() add_missing(pmin(3, pmax(1, round(2 + ses + rnorm(n, 0, .8)))))
  moved  <- function() add_missing(rbinom(n, 1, plogis(-1.6 - 0.5 * ses)))
  m4 <- moved(); m6 <- moved(); m7 <- moved(); m8 <- moved(); m9 <- moved()
  cum <- rowSums(cbind(m4, m6, m7, m8, m9), na.rm = TRUE)

  d <- tibble(childid = sprintf("SYN%05d", seq_len(n)))
  d$p1numpla <- add_missing(1 + rpois(n, exp(0.2 - 0.4 * ses)))
  d$p4numpla <- ifelse(is.na(m4), -9, m4 + 1)
  for (w in 6:9) d[[sprintf("p%dmoved", w)]] <- lab(ifelse(get(paste0("m", w)) == 1, 1, 2), yes_no)

  #Scores grow across waves; moves and low SES slow growth slightly.
  base <- 0.8 * ses + rnorm(n)
  grow <- c(`1` = 0, `2` = 1, `4` = 2.2, `6` = 3.2, `7` = 3.8, `8` = 4.3, `9` = 4.8)
  for (w in WAVES) {
    g <- grow[[as.character(w)]]
    d[[sprintf("x%drscalk5", w)]] <- add_missing(55 + 18 * g + 6 * base - 0.8 * cum * g / 4.8 + rnorm(n, 0, 6))
    d[[sprintf("x%dmscalk5", w)]] <- add_missing(35 + 17 * g + 6 * base - 1.0 * cum * g / 4.8 + rnorm(n, 0, 6))
    for (v in c("con", "per")) d[[sprintf("x%dtch%s", w, v)]] <- add_missing(pmin(4, pmax(1, 3 + 0.2 * base - 0.05 * cum + rnorm(n, 0, .5))))
    for (v in c("int", "ext")) d[[sprintf("x%dtch%s", w, v)]] <- add_missing(pmin(4, pmax(1, 1.6 - 0.1 * base + 0.05 * cum + rnorm(n, 0, .5))))
  }
  for (v in c("con", "per", "int", "ext")) d[[paste0("x4ktch", v)]] <- NA_real_

  d$x12chgsch <- lab(ifelse(runif(n) < .05, 2, 1), c(`1` = "CHILD DID NOT CHANGE SCHOOLS", `2` = "CHILD TRANSFERRED FROM PUBLIC TO PUBLIC"))
  for (w in c(4, 6, 7, 8, 9)) d[[sprintf("x%ddest", w)]] <- lab(rbinom(n, 1, .08), c(`0` = "FALSE", `1` = "TRUE"))

  d$x1kage_r <- rnorm(n, 68, 4); d$x2kage_r <- d$x1kage_r + 6
  for (w in c(4, 6, 7, 8, 9)) d[[sprintf("x%dage", w)]] <- d$x1kage_r + c(`4` = 18, `6` = 30, `7` = 42, `8` = 54, `9` = 66)[[as.character(w)]]

  d$x_chsex_r  <- lab(sample(1:2, n, TRUE), c(`1` = "MALE", `2` = "FEMALE"))
  d$x_raceth_r <- lab(sample(1:8, n, TRUE, prob = c(.5, .13, .2, .05, .05, .01, .01, .05)),
                      setNames(c("WHITE, NON-HISPANIC", "BLACK/AFRICAN AMERICAN, NON-HISPANIC",
                                 "HISPANIC, RACE SPECIFIED", "HISPANIC, NO RACE SPECIFIED",
                                 "ASIAN, NON-HISPANIC", "NATIVE HAWAIIAN/PACIFIC ISLANDER, NON-HISPANIC",
                                 "AMERICAN INDIAN/ALASKA NATIVE, NON-HISPANIC",
                                 "TWO OR MORE RACES, NON-HISPANIC"), 1:8))
  d$x1firkdg <- lab(ifelse(runif(n) < .95, 1, 2), yes_no)
  d$x2specs  <- lab(ifelse(runif(n) < .08, 1, 2), c(`1` = "REQUESTED SPECIAL ED QUESTIONNAIRES FROM TEACHER", `2` = "DID NOT REQUEST SPECIAL ED QUESTIONNAIRES FROM TEACHER"))
  d$p1multip <- lab(ifelse(runif(n) < .03, 2, 1), c(`1` = "NO, SINGLE BIRTH (1)", `2` = "YES, MULTIPLE BIRTH (2, 3, 4)"))
  d$p2multip <- "-1: NOT APPLICABLE"
  d$p1weighp <- add_missing(round(rnorm(n, 7.3, 1.2))); d$p1weigho <- sample(0:15, n, TRUE)
  d$p1weighg <- -1; d$p2weighp <- -1; d$p2weigho <- -1; d$p2weighg <- -1

  ed <- function() add_missing(pmin(8, pmax(1, round(4.5 + 1.8 * ses + rnorm(n)))))
  d$x12par1ed_i <- paste0(ed(), ": ED"); d$x12par2ed_i <- paste0(ed(), ": ED")
  d$x1par1emp <- lab(sample(1:4, n, TRUE, c(.6, .2, .05, .15)), setNames(c("35+", "<35", "LOOKING", "NILF"), 1:4))
  d$x1par2emp <- lab(sample(1:4, n, TRUE, c(.6, .2, .05, .15)), setNames(c("35+", "<35", "LOOKING", "NILF"), 1:4))
  d$x12momar  <- lab(ifelse(runif(n) < plogis(0.6 + ses), 1, 2), yes_no)
  for (w in WAVES) d[[sprintf("p%dcurmar", w)]] <- lab(ifelse(runif(n) < plogis(0.5 + ses), 1, 4), c(`1` = "MARRIED (1)", `4` = "NEVER MARRIED (5)"))
  d$x2povty <- paste0(pov(), ": POV")
  for (w in c(4, 6, 7, 8, 9)) d[[sprintf("x%dpovty_i", w)]] <- paste0(pov(), ": POV")
  for (w in c(2, 4, 6, 7, 8, 9)) d[[sprintf("x%dinccat_i", w)]] <- paste0(pmin(18, pmax(1, round(11 + 4 * ses + rnorm(n, 0, 2)))), ": INC")
  for (w in c(1, 2, 4, 6, 8, 9)) d[[sprintf("p%dfstamp", w)]] <- lab(ifelse(runif(n) < plogis(-1.5 - ses), 1, 2), yes_no)
  d$p2parct1 <- lab(sample(1:3, n, TRUE, c(.8, .1, .1)), c(`1` = "USA (1)", `2` = "MEXICO (145)", `3` = "OTHER"))
  d$p2parct2 <- lab(sample(1:3, n, TRUE, c(.8, .1, .1)), c(`1` = "USA (1)", `2` = "MEXICO (145)", `3` = "OTHER"))
  d$x12langst <- lab(sample(1:3, n, TRUE, c(.15, .8, .05)), c(`1` = "NON-ENGLISH LANGUAGE", `2` = "ENGLISH LANGUAGE", `3` = "CAN'T CHOOSE"))
  d$x2pubpri  <- lab(ifelse(runif(n) < .1, 2, 1), c(`1` = "PUBLIC", `2` = "PRIVATE"))
  d$x9pubpri  <- lab(ifelse(runif(n) < .1, 2, 1), c(`1` = "PUBLIC", `2` = "PRIVATE"))
  d$x9frmeal_i <- paste0(sample(1:4, n, TRUE), ": FRL")
  d$x2locale  <- lab(sample(1:4, n, TRUE), c(`1` = "CITY(11, 12, 13)", `2` = "SUBURB (21, 22, 23)", `3` = "TOWN (31, 32, 33)", `4` = "RURAL (41, 42, 43)"))

  #Weights: 80 strata x 2 PSUs, paired-jackknife replicates like ECLS-K:2011.
  w0 <- ifelse(runif(n) < .15, 0, rlnorm(n, 6, .5))
  stratum <- sample(1:80, n, TRUE); psu <- sample(1:2, n, TRUE)
  d[[WEIGHT]] <- w0
  for (r in 1:80) {
    mult <- ifelse(stratum == r, ifelse(psu == 1, 2, 0), 1)
    d[[paste0("w9c19p_9t29b", r)]] <- w0 * mult
  }

  #Missing numeric values look like "-9" in the real extract.
  d %>% mutate(across(where(is.numeric), ~ ifelse(is.na(.x), -9, .x)))
}

## -----------------------------------------------------------------------------
## END SCRIPT
## -----------------------------------------------------------------------------
