################################################################################
##
## [ PROJ ] < ECLS-K Residential Mobility >
## [ FILE ] < test_recodes.R >
## [ AUTH ] < Jeffrey Yo >
## [ INIT ] < 12/23/26 >
##
################################################################################

#Goal: This file tests the recode helpers in R/functions.R. Run from the
#project folder: testthat::test_dir("tests")

################################################################################

## ---------------------------
## libraries
## ---------------------------

library(testthat)

source(test_path("..", "R", "functions.R"))

test_that("as_code keeps the leading code and treats negative codes as missing", {
  expect_equal(as_code(c("1: YES", "2: NO", "-9: NOT ASCERTAINED", "-1: NOT APPLICABLE")),
               c(1, 2, NA, NA))
  expect_equal(as_code(factor(c("3: AT OR ABOVE 200 PERCENT", "-8: DON'T KNOW"))), c(3, NA))
  expect_equal(as_code(c(112.4, -9, 0)), c(112.4, NA, 0))
  expect_equal(as_code(c("10: $45,001 TO $50,000")), 10)
})

test_that("is_code returns 1/0 and keeps missing values missing", {
  expect_equal(is_code(c(1, 2, NA, 3), 1), c(1L, 0L, NA, 0L))
  expect_equal(is_code(c(1, 2, 3, 4), 3:4), c(0L, 0L, 1L, 1L))
})

test_that("low birth weight uses grams, then pounds/ounces, then round 2", {
  #2,400 g; 5 lb 4 oz; 8 lb; only round-2 answer of 4 lb; 5 lb with no ounces
  lbw <- low_birth_weight(lb1 = c(NA, 5, 8, NA, 5), oz1 = c(NA, 4, 0, NA, NA),
                          g1 = c(2400, NA, NA, NA, NA),
                          lb2 = c(NA, NA, NA, 4, NA), oz2 = NA, g2 = NA)
  expect_equal(lbw, c(1L, 1L, 0L, 1L, NA))
})

test_that("parent education collapses to four ordered levels", {
  expect_equal(collapse_ed(c(0, 2, 3, 4, 5, 6, 8)), c(1, 1, 2, 3, 3, 4, 4))
})

test_that("derived mobility and income-history variables are built correctly", {
  d <- tibble(
    moved_w4 = c(0, 1, 1), moved_w6 = c(0, 0, 1), moved_w7 = c(0, 0, 1),
    moved_w8 = c(0, 1, 0), moved_w9 = c(0, 0, 1),
    lowinc_w2 = c(0, 1, 1), lowinc_w4 = c(0, 0, 1), lowinc_w6 = c(0, 0, 1),
    lowinc_w7 = c(0, 0, 1), lowinc_w8 = c(0, 0, 1), lowinc_w9 = c(0, 0, 1),
    schchg_w2 = 0, schchg_w4 = 0, schchg_w6 = 1, schchg_w7 = 0, schchg_w8 = 0, schchg_w9 = 0
  )
  for (w in WAVES) for (v in c("read", "math", "selfctl", "interp")) d[[paste0(v, "_w", w)]] <- 1
  out <- derive_vars(d)
  expect_equal(out$cum_moves, c(0, 2, 4))
  expect_equal(out$moves_3plus, c(0L, 0L, 1L))
  expect_equal(out$moved_k2, c(0L, 1L, 1L))
  expect_equal(out$moved_35, c(0L, 1L, 1L))
  expect_equal(as.character(out$income_group),
               c("Never low-income", "Sometimes low-income", "Always low-income"))
  expect_equal(out$sch_moves, c(1, 1, 1))
})

test_that("clean_raw runs on the synthetic extract and keeps only weighted children", {
  source(test_path("..", "R", "make_synthetic.R"))
  raw <- make_synthetic_ecls(n = 300)
  clean <- clean_raw(raw)
  expect_true(all(clean[[WEIGHT]] > 0))
  expect_true(all(c("math_w9", "moved_w9", "income_group") %in% names(derive_vars(clean))))
  expect_true(all(clean$moved_w6 %in% c(0, 1, NA)))
})

## -----------------------------------------------------------------------------
## END SCRIPT
## -----------------------------------------------------------------------------
