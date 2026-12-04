# tests/testthat/test-fiscal-label.R
#
# uscogdata#77: cog_fiscal_label() names a survey year by the calendar year its
# fiscal year ends in, borrowing the nearest year's year end where one is not
# reported. Fixture years: 2011, 2012, 2019, 2020. Year ends there: Georgia
# state 630, Alabama state 930, D.C. 930, Broward County FL 930.

ga_state <- "130000226087"
al_state <- "010000226085"
dc       <- "112001124214"
broward  <- "121011212191"

# --- pure helpers (no corpus) -------------------------------------------------

test_that(".borrow_year_end takes the nearest year, the earlier on a tie", {
  b <- uscogdata:::.borrow_year_end(
    years = c(1990L, 1991L, 1992L, 1993L, 1994L),
    fye   = c(630L, NA, 1231L, NA, 630L))
  expect_equal(b$fiscal_year_end, c(630L, 630L, 1231L, 1231L, 630L))
  expect_equal(b$year_end_source, c("reported", "borrowed", "reported", "borrowed", "reported"))
  expect_equal(b$borrowed_from, c(NA, 1990L, NA, 1992L, NA))
})

test_that(".borrow_year_end marks month-only codes inferred and empty histories none", {
  expect_equal(uscogdata:::.borrow_year_end(c(1974L, 1977L), c(12L, 1231L))$year_end_source,
               c("inferred", "reported"))
  n <- uscogdata:::.borrow_year_end(c(1993L, 1994L), c(NA_integer_, 0L))
  expect_equal(n$year_end_source, c("none", "none"))
  expect_true(all(is.na(n$fiscal_year_end)))
})

test_that(".borrow_year_end borrows over disagreeing and impossible values", {
  # .fiscal_year_lookup() returns NA for a government-year whose rows
  # disagree; 1399 and 0 are not dates. All three are borrowed like a blank.
  b <- uscogdata:::.borrow_year_end(
    years = c(2001L, 2002L, 2003L, 2004L, 2005L),
    fye   = c(1399L, 930L, NA, 0L, 12L))
  expect_equal(b$year_end_source,
               c("borrowed", "reported", "borrowed", "borrowed", "inferred"))
  expect_equal(b$borrowed_from, c(2002L, NA, 2002L, 2005L, NA))
  expect_equal(b$fiscal_year_end, c(930L, 930L, 930L, 1231L, 1231L))
})

test_that(".borrow_year_end keeps input order when years arrive unsorted", {
  b <- uscogdata:::.borrow_year_end(c(1994L, 1990L, 1992L), c(NA, 630L, 1231L))
  expect_equal(b$year, c(1994L, 1990L, 1992L))
  expect_equal(b$borrowed_from, c(1992L, NA, NA))
})

test_that(".borrow_year_end never borrows across governments", {
  # Rows arrive unsorted. "b" has no usable year end, so it stays "none" even
  # though "a" and "c" sit beside it in sort order; "c" borrows its own 2001.
  b <- uscogdata:::.borrow_year_end(
    years = c(2002L, 2000L, 2001L, 2000L, 2001L, 2003L),
    fye   = c(NA, 630L, NA, NA, 930L, 0L),
    group = c("c", "a", "b", "b", "c", "a"))
  expect_equal(b$year_end_source,
               c("borrowed", "reported", "none", "none", "reported", "borrowed"))
  expect_equal(b$borrowed_from, c(2001L, NA, NA, NA, NA, 2000L))
  expect_equal(b$fiscal_year_end, c(930L, 630L, NA, NA, 930L, 630L))
})

test_that(".months_text gives the months, collapsing one calendar year", {
  expect_equal(
    uscogdata:::.months_text(as.Date(c("2019-07-01", "2020-01-01", NA)),
                             as.Date(c("2020-06-30", "2020-12-31", NA))),
    c("July 2019–June 2020", "January–December 2020", NA))
})

# --- on the fixture -----------------------------------------------------------

test_that("cog_fiscal_label names each survey year by the year it ends in", {
  l <- cog_fiscal_label(c(ga_state, broward, al_state, dc), 2020L)
  expect_equal(l$canonical_govid, c(ga_state, broward, al_state, dc))
  expect_equal(l$label, c("FY2020", "FY2019", "FY2020", "FY2020"))
  expect_equal(l$months[2], "October 2018–September 2019")
  expect_equal(l$year_end_source, rep("reported", 4))
  expect_false(any(l$repeated))
})

test_that("cog_fiscal_label returns govid x years in order", {
  l <- cog_fiscal_label(c(broward, ga_state), c(2011L, 2020L))
  expect_equal(l$canonical_govid, c(broward, broward, ga_state, ga_state))
  expect_equal(l$year, c(2011L, 2020L, 2011L, 2020L))
  expect_equal(l$label, c("FY2010", "FY2019", "FY2011", "FY2020"))
  expect_true(all(is.na(l$borrowed_from)))
})

test_that("a year end change repeats or skips a label, and the reverse lookup never picks", {
  r <- uscogdata:::.label_repeats(label = c("FY2009", "FY2010", "FY2010", "FY2011"))
  expect_equal(r, c(FALSE, TRUE, TRUE, FALSE))
  expect_equal(uscogdata:::.label_repeats(c(NA, NA, "FY2001")), c(FALSE, FALSE, FALSE))
  expect_equal(cog_survey_years_for_label(broward, 2019L), 2020L)
  expect_length(cog_survey_years_for_label(broward, 2015L), 0L)  # not in the fixture
})

test_that(".display_periods returns one row per pair, in input order", {
  con <- uscogdata:::.ensure_session()
  d <- uscogdata:::.display_periods(con, c(broward, ga_state, broward),
                                    c(2020L, 2019L, 2011L))
  expect_equal(nrow(d), 3L)
  expect_equal(d$period_end, as.Date(c("2019-09-30", "2019-06-30", "2010-09-30")))
  expect_equal(d$year_end_source, rep("reported", 3))
})

test_that("cog_fiscal_label gives a character label for a government it does not find", {
  l <- cog_fiscal_label("999999999999", 2020L)
  expect_type(l$label, "character")
  expect_type(l$months, "character")
  expect_equal(l$year_end_source, "none")
})

test_that("cog_fiscal_label and cog_survey_years_for_label validate inputs", {
  expect_error(cog_fiscal_label(character(0), 2020L))
  expect_error(cog_fiscal_label(broward, NA_integer_), "years")
  expect_error(cog_survey_years_for_label(c(broward, ga_state), 2019L), "one government")
  expect_error(cog_survey_years_for_label(broward, c(2019L, 2020L)), "fy")
})

# --- histories the fixture does not hold (lookup mocked) ----------------------

mock_history <- function(govid, years, gov_type, fye) {
  function(con, govids, years_arg) {
    tibble::tibble(canonical_govid = govid, year = as.integer(years),
                   gov_type = as.integer(gov_type),
                   fiscal_year_end = as.integer(fye))
  }
}

test_that("a government with no usable year end in any year gets NA labels", {
  local_mocked_bindings(.fiscal_year_lookup = mock_history(
    "x", c(1993L, 1994L), c(2L, 2L), c(NA, 0L)))
  l <- cog_fiscal_label("x", c(1993L, 1994L))
  expect_equal(l$year_end_source, c("none", "none"))
  expect_true(all(is.na(l$label)))
  expect_true(all(is.na(l$months)))
  expect_false(any(l$repeated))
})

test_that("a disagreeing year borrows, and a year end change repeats a label", {
  # A city moves from June 30 to December 31. Survey year 2010 (FYE 630) ends
  # June 2010; survey year 2011 (FYE 1231) ends December 2010: both FY2010.
  # Survey year 2012's rows disagree (NA from the lookup) and borrow 2011's.
  local_mocked_bindings(.fiscal_year_lookup = mock_history(
    "x", 2009:2012, rep(2L, 4), c(630L, 630L, 1231L, NA)))
  l <- cog_fiscal_label("x", 2009:2012)
  expect_equal(l$label, c("FY2009", "FY2010", "FY2010", "FY2011"))
  expect_equal(l$repeated, c(FALSE, TRUE, TRUE, FALSE))
  expect_equal(l$year_end_source, c("reported", "reported", "reported", "borrowed"))
  expect_equal(l$borrowed_from, c(NA, NA, NA, 2011L))
  expect_equal(l$months[4], "January–December 2011")
  expect_equal(cog_survey_years_for_label("x", 2010L), c(2010L, 2011L))
  expect_length(cog_survey_years_for_label("x", 2012L), 0L)
})

test_that(".display_periods reports a month-only year end as inferred", {
  local_mocked_bindings(.fiscal_year_lookup = mock_history("x", 1975L, 2L, 12L))
  d <- uscogdata:::.display_periods(NULL, "x", 1975L)
  expect_equal(d$year_end_source, "inferred")
  expect_equal(d$period_end, as.Date("1974-12-31"))
})

test_that(".display_periods borrows only for pairs with no usable year end", {
  # 2011 is reported; 2012 disagrees (NA) and borrows 2011's year end.
  local_mocked_bindings(.fiscal_year_lookup = mock_history(
    "x", 2011:2012, c(2L, 2L), c(1231L, NA)))
  d <- uscogdata:::.display_periods(NULL, c("x", "x", "y"), c(2012L, 2011L, 2011L))
  expect_equal(d$year_end_source, c("borrowed", "reported", "none"))
  expect_equal(d$borrowed_from, c(2011L, NA, NA))
  expect_equal(d$period_end, as.Date(c("2011-12-31", "2010-12-31", NA)))
})
