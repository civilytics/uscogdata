test_that("cpi_annual internal data is available with expected shape", {
  cpi <- uscogdata:::.cpi_table()
  expect_true(is.data.frame(cpi))
  expect_named(cpi, c("year", "cpi"))
  expect_true(nrow(cpi) > 70L)
  expect_true(all(c(2000L, 2010L, 2021L) %in% cpi$year))
})

test_that(".inflate matches a known anchor: 2000 in 2021$ ≈ 1.57x nominal", {
  # FRED CPIAUCSL annual: 2000=172.19, 2021=270.97 → ratio ≈ 1.574
  result <- uscogdata:::.inflate(100, from_year = 2000, to_year = 2021)
  expect_equal(result, 157.4, tolerance = 0.5)
})

test_that(".inflate is vectorized over from_year", {
  result <- uscogdata:::.inflate(
    amt       = c(100, 100, 100),
    from_year = c(2000, 2010, 2021),
    to_year   = 2021
  )
  expect_length(result, 3L)
  expect_equal(result[3], 100, tolerance = 1e-6)  # same year → identity
  expect_gt(result[1], 150)  # 2000 inflated to 2021 ≈ 157
  expect_lt(result[2], 130)  # 2010 inflated to 2021 ≈ 124
  expect_gt(result[2], 115)
})

test_that(".inflate errors on unknown from_year or to_year", {
  expect_error(
    uscogdata:::.inflate(100, from_year = 1900, to_year = 2021),
    "CPI unavailable for from_year"
  )
  expect_error(
    uscogdata:::.inflate(100, from_year = 2000, to_year = 2200),
    "CPI unavailable for to_year"
  )
})

test_that(".inflate preserves NA amounts", {
  result <- uscogdata:::.inflate(c(100, NA, 200), from_year = 2000, to_year = 2021)
  expect_true(is.na(result[2]))
  expect_false(any(is.na(result[c(1, 3)])))
})

test_that("bundled CPI covers the full 1967+ corpus era through this year", {
  cpi <- .cpi_table()
  expect_lte(min(cpi$year), 1967L)
  expect_gte(max(cpi$year), as.integer(format(Sys.Date(), "%Y")))
  expect_false(any(is.na(cpi$cpi)))
})

# --- real dollars from each fiscal year's own months (#77, decision 8) -------
# Expected values were computed by hand from FRED's CPIAUCSL monthly CSV,
# downloaded 2026-12-03, not from the package:
#   Jul 2019-Jun 2020 average = 257.2717; Oct 2018-Sep 2019 average = 254.3583;
#   2024 annual average = 313.6982; 2020 annual average = 258.8558.

broward <- "121011212191"

test_that("cpi_monthly internal data covers the corpus months", {
  m <- uscogdata:::.cpi_monthly_table()
  expect_named(m, c("month", "cpi"))
  expect_s3_class(m$month, "Date")
  needed <- seq(as.Date("1965-08-01"), as.Date("2024-09-01"), by = "month")
  expect_true(all(needed %in% m$month))
})

test_that("a fiscal year's index is the average of its own months", {
  a <- uscogdata:::.cpi_period_average(as.Date(c("2019-07-01", "2018-10-01")),
                                       as.Date(c("2020-06-30", "2019-09-30")))
  expect_equal(a$cpi, c(257.2717, 254.3583), tolerance = 0.01)
})

test_that("a calendar year's period average equals the annual average", {
  a <- uscogdata:::.cpi_period_average(as.Date("2024-01-01"), as.Date("2024-12-31"))
  expect_equal(a$cpi, uscogdata:::.cpi_table()$cpi[uscogdata:::.cpi_table()$year == 2024],
               tolerance = 1e-4)
})

test_that("October 2025 is skipped and named; any other gap stops", {
  a <- uscogdata:::.cpi_period_average(as.Date("2025-01-01"), as.Date("2025-12-31"))
  expect_equal(a$missing_month, "2025-10")
  expect_error(uscogdata:::.cpi_period_average(as.Date("2099-01-01"), as.Date("2099-12-31")),
               "2099-01")
})

test_that("real dollars for a September 30 county use its own months", {
  s <- cog_spending(broward, 2020, category = "Police", adjust_to_year = 2024)
  expect_equal(s$amt_real / s$amt_nominal, rep(313.6982 / 254.3583, nrow(s)), tolerance = 1e-3)
  expect_equal(attr(s, "provenance")$transformations$real_dollars$rows_annual_fallback, 0L)
})

test_that("a row with no year end anywhere falls back to the survey year's annual CPI", {
  out <- uscogdata:::.inflate_period(100, as.Date(NA), as.Date(NA), 2020L, 2024L)
  expect_equal(out, 100 * 313.6982 / 258.8558, tolerance = 1e-3)
})

test_that("real-dollar provenance names the index and counts on a zero-row result", {
  s <- cog_spending(broward, 2020, category = "Police", adjust_to_year = 2024)
  rd <- attr(s, "provenance")$transformations$real_dollars
  expect_equal(rd$index, paste0("CPIAUCSL averaged over each row's fiscal months; ",
                                "survey-year annual average where no year end is known"))
  expect_equal(rd$rows_borrowed_months, 0L)
  expect_identical(rd$missing_months, character(0))
  expect_match(attr(s, "provenance")$transformations$inflation$index,
               "survey-year annual average where no year end is known", fixed = TRUE)

  z <- cog_spending("999999999999", 2020, category = "Police", adjust_to_year = 2024)
  expect_equal(nrow(z), 0L)
  expect_type(z$amt_real, "double")
  zd <- attr(z, "provenance")$transformations$real_dollars
  expect_equal(zd$rows_annual_fallback, 0L)
  expect_equal(zd$rows_borrowed_months, 0L)
})

test_that("a year end other than a month end still averages 12 months", {
  # fiscal_year_end 701: July 2, 2015 to July 1, 2016 covers July 2015 through
  # June 2016 (the one day of July 2016 does not add a month). FRED average of
  # Jul 2015-Jun 2016 = 238.2429.
  a <- uscogdata:::.cpi_period_average(as.Date("2015-07-02"), as.Date("2016-07-01"))
  expect_equal(a$cpi, 238.2429, tolerance = 1e-5)
})

test_that("a mid-month year end that splits a month in half still averages 12 months", {
  # fiscal_year_end 214 in survey year 2019: February 15, 2018 to February 14,
  # 2019. Each February is covered for exactly 14 of its 28 days; the split
  # month goes to the end, so the months are March 2018 through February 2019.
  # FRED average of Mar 2018-Feb 2019 = 251.7238333 (awk over CPIAUCSL.csv).
  a <- uscogdata:::.cpi_period_average(as.Date("2018-02-15"), as.Date("2019-02-14"))
  expect_equal(a$cpi, 251.7238333, tolerance = 1e-9)
  pm <- uscogdata:::.period_months
  expect_equal(format(range(pm(as.Date("2018-02-15"), as.Date("2019-02-14"))), "%Y-%m"),
               c("2018-03", "2019-02"))
  # Leap years break the tie on one side only, and the count stays 12.
  expect_equal(format(range(pm(as.Date("2015-02-15"), as.Date("2016-02-14"))), "%Y-%m"),
               c("2015-02", "2016-01"))
  expect_equal(format(range(pm(as.Date("2016-02-15"), as.Date("2017-02-14"))), "%Y-%m"),
               c("2016-02", "2017-01"))
  # So February 2019 is counted twice: above, and in the year ending in 2020.
  expect_equal(format(range(pm(as.Date("2019-02-15"), as.Date("2020-02-14"))), "%Y-%m"),
               c("2019-02", "2020-01"))
  # And February 2021 is counted in neither of the two years it falls in.
  expect_equal(format(range(pm(as.Date("2020-02-15"), as.Date("2021-02-14"))), "%Y-%m"),
               c("2020-02", "2021-01"))
  expect_equal(format(range(pm(as.Date("2021-02-15"), as.Date("2022-02-14"))), "%Y-%m"),
               c("2021-03", "2022-02"))
  for (end in c("2019-04-15", "2019-06-15", "2019-09-15", "2019-11-15")) {
    e <- as.Date(end)
    s <- seq(e, by = "-1 year", length.out = 2L)[2L] + 1L
    expect_length(pm(s, e), 12L)
  }
})

test_that("a fiscal year spanning October 2025 averages its other 11 months", {
  # FRED average of Jul 2025-Jun 2026 without October 2025 = 327.6449.
  a <- uscogdata:::.cpi_period_average(as.Date("2025-07-01"), as.Date("2026-06-30"))
  expect_equal(a$cpi, 327.6449, tolerance = 1e-5)
  expect_equal(a$missing_month, "2025-10")
})

# A peer frame calls .cpi_period_average() dozens of times over the same few
# hundred fiscal periods; each period's average is worked out once per
# process (cog_chat#55). These pin that it is worked out once, and that a
# remembered answer is the same answer.
test_that("a period's average is worked out once, then remembered", {
  uscogdata:::.cpi_period_cache_reset()
  withr::defer(uscogdata:::.cpi_period_cache_reset())
  n <- 0L
  real <- uscogdata:::.period_months
  local_mocked_bindings(.period_months = function(start, end) {
    n <<- n + 1L
    real(start, end)
  })
  s <- as.Date(c("2019-07-01", "2018-10-01", "2019-07-01"))
  e <- as.Date(c("2020-06-30", "2019-09-30", "2020-06-30"))
  first <- uscogdata:::.cpi_period_average(s, e)
  expect_equal(n, 2L)
  again <- uscogdata:::.cpi_period_average(s, e)
  expect_equal(n, 2L)
  expect_identical(again, first)
})

test_that("a remembered average matches the one worked out fresh", {
  s <- as.Date(c("2019-07-01", "2018-10-01", NA, "2015-07-02", "2018-02-15"))
  e <- as.Date(c("2020-06-30", "2019-09-30", NA, "2016-07-01", "2019-02-14"))
  uscogdata:::.cpi_period_cache_reset()
  fresh <- uscogdata:::.cpi_period_average(s, e)
  remembered <- uscogdata:::.cpi_period_average(rev(s), rev(e))
  expect_identical(remembered$cpi, rev(fresh$cpi))
  expect_identical(remembered$missing_month, fresh$missing_month)
  uscogdata:::.cpi_period_cache_reset()
})

test_that("a remembered period still names the October 2025 gap", {
  uscogdata:::.cpi_period_cache_reset()
  withr::defer(uscogdata:::.cpi_period_cache_reset())
  s <- as.Date("2025-07-01"); e <- as.Date("2026-06-30")
  invisible(uscogdata:::.cpi_period_average(s, e))
  a <- uscogdata:::.cpi_period_average(s, e)
  expect_equal(a$cpi, 327.6449, tolerance = 1e-5)
  expect_equal(a$missing_month, "2025-10")
})

test_that("a period the table cannot cover stops every time, and is not remembered", {
  uscogdata:::.cpi_period_cache_reset()
  withr::defer(uscogdata:::.cpi_period_cache_reset())
  s <- as.Date("2099-01-01"); e <- as.Date("2099-12-31")
  expect_error(uscogdata:::.cpi_period_average(s, e), "Monthly CPI is unavailable")
  expect_error(uscogdata:::.cpi_period_average(s, e), "Monthly CPI is unavailable")
})

test_that("borrowed months and the annual fallback are used and counted", {
  # x: survey year 2011 reports 1231 (January-December 2010); 2012's year end
  # is not reported and borrows 2011's (January-December 2011). y has no year
  # end in any year and falls back to the 2012 annual average.
  # FRED averages: 2010 = 218.0762, 2011 = 224.9230, 2012 = 229.5861.
  local_mocked_bindings(.fiscal_year_lookup = function(con, govids, years) {
    tibble::tibble(canonical_govid = c("x", "x", "y"),
                   year = c(2011L, 2012L, 2012L), gov_type = 2L,
                   fiscal_year_end = c(1231L, NA, NA))
  })
  r <- tibble::tibble(canonical_govid = c("x", "x", "y"),
                      year = c(2011L, 2012L, 2012L),
                      amt_nominal = c(100, 100, 100),
                      amt_per_capita_nominal = c(10, 10, 10))
  out <- uscogdata:::.attach_real_dollars(r, 2024L, per_capita = TRUE, con = NULL)
  expect_equal(out$amt_real,
               100 * 313.6982 / c(218.0762, 224.9230, 229.5861), tolerance = 1e-6)
  expect_equal(out$amt_per_capita_real, out$amt_real / 10, tolerance = 1e-8)
  rd <- attr(out, ".real_dollars")
  expect_equal(rd$rows_borrowed_months, 1L)
  expect_equal(rd$rows_annual_fallback, 1L)
})
