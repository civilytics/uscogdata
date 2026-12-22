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

test_that("cog_explain() prints braces in every list it draws", {
  skip_if_no_corpus()
  withr::local_options(uscogdata.probe = FALSE)
  mark <- function(where) sprintf("%s {options(uscogdata.probe = TRUE)}", where)
  r <- cog_spending("120000226351", 2020L, "Police")
  p <- attr(r, "provenance")
  p$codes_summed$observed <- mark("code")
  p$recipe <- list(recipe_id = "r1", label = "l", components = list(list(
    component_code = mark("component"), gov_type_scope = "all",
    year_min = 2011L, year_max = 2012L, weight = 1)))
  p$suggestions <- list(list(recipe_id = "r1", label = "l",
    available_years = c(2011L, 2012L), hint = mark("hint")))
  # Unknown break ids are printed as they are.
  p$series_break_refs <- mark("break")
  p$corpus_break_refs <- mark("corpus")
  p$balance_caveats <- list(truncated = mark("holding"),
    coverage_window = stats::setNames(list(c(2011L, 2012L)), mark("holding")))
  attr(r, "provenance") <- p
  out <- paste(cli::cli_fmt(cog_explain(r), collapse = TRUE, strip_newline = TRUE),
               collapse = " ")
  for (where in c("code", "component", "hint", "break", "corpus", "holding")) {
    expect_match(out, mark(where), fixed = TRUE)
  }
  expect_match(out, "covered 2011-2012")
  expect_false(getOption("uscogdata.probe"))
})
