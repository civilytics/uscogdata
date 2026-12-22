# cli evaluates `{...}` in a message template. Text from a caller or from the
# corpus must be printed, never evaluated.

test_that("code in a govid is printed, not run", {
  skip_if_no_corpus()
  withr::local_options(uscogdata.probe = FALSE)
  bad <- "{options(uscogdata.probe = TRUE)}"
  expect_message(cog_spending(bad, 2020L, "Police"), bad, fixed = TRUE)
  expect_message(cog_fiscal_periods(bad, 2020L), bad, fixed = TRUE)
  expect_false(getOption("uscogdata.probe"))
})

test_that("braces in corpus text are printed, not run", {
  withr::local_options(uscogdata.probe = FALSE)
  bad <- "{options(uscogdata.probe = TRUE)}"
  s <- list(recipe_id = "r1", label = bad, available_years = c(2011L, 2012L),
            hint = bad, suppressed_amount = 0, ig_recipe_id = NULL)
  expect_message(.inform_suggestions(list(s)), bad, fixed = TRUE)
  expect_equal(cli::format_inline(.cli_literal(bad)), bad)
  expect_false(getOption("uscogdata.probe"))
})
