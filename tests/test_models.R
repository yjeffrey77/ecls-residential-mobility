################################################################################
##
## [ PROJ ] < ECLS-K Residential Mobility >
## [ FILE ] < test_models.R >
## [ AUTH ] < Jeffrey Yo >
## [ INIT ] < 12/30/26 >
##
################################################################################

#Goal: This file checks that fit_replicate_wls() in R/functions.R gives the same
#answer as survey::svyglm(). It uses made-up data, so it needs no ECLS-K file.
#Run from the project folder: testthat::test_dir("tests")

################################################################################

## ---------------------------
## libraries
## ---------------------------

library(testthat)
library(survey)

source(test_path("..", "R", "functions.R"))

test_that("fit_replicate_wls matches svyglm with JK2 replicate weights", {
  set.seed(1)
  n <- 400
  d <- data.frame(score = rnorm(n), group = factor(sample(letters[1:3], n, TRUE)))
  d$y <- 1 + 0.5 * d$score + (d$group == "b") + rnorm(n)
  d$y[1:5] <- NA #rows with a missing value are dropped
  d[[WEIGHT]] <- runif(n, 50, 500)
  #paired jackknife: each replicate zeroes one half of a pair and doubles the other
  pair <- rep(seq_along(REP_WEIGHTS), length.out = n)
  half <- rep(0:1, each = length(REP_WEIGHTS), length.out = n)
  for (r in seq_along(REP_WEIGHTS)) {
    d[[REP_WEIGHTS[r]]] <- d[[WEIGHT]] * ifelse(pair == r, 2 * half, 1)
  }
  ours   <- fit_replicate_wls(y ~ score + group, d)
  theirs <- svyglm(y ~ score + group, design = ecls_design(d))
  expect_equal(coef(ours), coef(theirs))
  expect_equal(as.vector(vcov(ours)), as.vector(vcov(theirs)))
  expect_equal(ours$df.residual, theirs$df.residual)
})

## -----------------------------------------------------------------------------
## END SCRIPT
## -----------------------------------------------------------------------------
