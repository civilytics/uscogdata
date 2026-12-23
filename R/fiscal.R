# R/fiscal.R
#
# Fiscal-year timing (uscogdata#77). The corpus's `year` is the Census SURVEY
# year, and one survey year covers different calendar months for different
# governments. Census's rule (Local Government Finance FAQ, Q6): survey year Y
# holds each government's fiscal year that ENDED between July 1 of Y-1 and
# June 30 of Y. `long.fiscal_year_end` (an MMDD integer such as 630 or 1231)
# says which months that is for a given government-year.
#
# Two kinds of government follow a different rule: survey year Y holds the
# fiscal year ending in calendar year Y, even when that is after June 30.
#
#   * State governments (type 0). Census's 2004 and 2006 technical
#     documentation names the Alabama and Michigan (September 30) and Texas
#     (August 31) state governments as exceptions "included as though they
#     were part of the June 30 group". The published corpus agrees in two
#     survey years (measurements in uscogdata#77):
#       - 2020: those three states' federal aid jumps with the CARES Act in
#         2020, as the June-30 states' does, while New York (March 31) and 15
#         large September-30 cities and counties jump in 2021.
#       - 2009: their federal aid jumps with the 2009 stimulus in survey year
#         2009 and slows in 2011, as the June-30 states' does. Under the plain
#         rule their 2009 would end in 2008, before the stimulus, and their
#         2011 would be the full stimulus year. The same 15 local governments
#         jump in 2011, as the plain rule predicts for them.
#     For the other 47 states both rules give the same months.
#   * The District of Columbia (type 2 here), which the same documentation
#     lists with the September-30 exceptions. The 2009 and 2020 data each
#     neither confirm nor rule this out, so it rests on the documentation
#     alone.

# canonical_govids that follow the state-government rule without being type 0.
.SURVEY_YEAR_SAME_YEAR_GOVIDS <- c(
  "112001124214"  # Washington, D.C.
)

#' Days in a month, vectorized over year and month.
#' @noRd
.days_in_month <- function(year, month) {
  dim <- c(31L, 28L, 31L, 30L, 31L, 30L, 31L, 31L, 30L, 31L, 30L, 31L)
  leap <- (year %% 4L == 0L & year %% 100L != 0L) | year %% 400L == 0L
  out <- dim[month]
  out[month == 2L & leap] <- 29L
  out
}

#' Build Dates from year/month/day, clamping the day to the month's length
#' (so a February 29 year end falls on February 28 in a common year).
#' @noRd
.make_date <- function(year, month, day) {
  out <- rep(as.Date(NA), length(year))
  ok <- !is.na(year) & !is.na(month) & !is.na(day)
  if (any(ok)) {
    d <- pmin(day[ok], .days_in_month(year[ok], month[ok]))
    out[ok] <- as.Date(sprintf("%04d-%02d-%02d", year[ok], month[ok], d),
                       format = "%Y-%m-%d")
  }
  out
}

#' TRUE where `fiscal_year_end` is a usable MMDD value.
#' @noRd
.valid_fiscal_year_end <- function(fye) {
  fye <- as.integer(fye)
  m <- fye %/% 100L
  d <- fye %% 100L
  ok <- !is.na(fye) & !is.na(m) & m >= 1L & m <= 12L & d >= 1L
  ok[ok] <- d[ok] <= .days_in_month(2000L, m[ok])  # 2000 is a leap year
  ok
}

# A February 28 year end, and the last day of February as it is carried here.
.FEBRUARY_28 <- 228L
.FEBRUARY_END <- 229L

#' Read a month-only year end (1 to 12) as the last day of that month, and a
#' February 28 year end as the last day of February.
#'
#' The 1967-1976 Census files often record only the month. A value from 1 to 12
#' becomes `month * 100 + days in the month` (February is 29, which
#' `.make_date()` clamps to 28 in a common year) and is flagged inferred.
#'
#' A government closes its books at a month end, so 228 means the end of
#' February: it becomes 229 too, and each fiscal year then runs March 1 to the
#' last day of February, leap year or not (#106). The day was reported, so the
#' value is not flagged inferred. Every other value passes through unflagged.
#' @return List with `fye` (integer MMDD) and `inferred` (logical, `NA` where
#'   `fye` is `NA`).
#' @noRd
.normalize_fiscal_year_end <- function(fye) {
  fye <- as.integer(fye)
  month_only <- !is.na(fye) & fye >= 1L & fye <= 12L
  out <- fye
  out[month_only] <- fye[month_only] * 100L +
    .days_in_month(2000L, fye[month_only])
  out[!is.na(out) & out == .FEBRUARY_28] <- .FEBRUARY_END
  list(fye = out, inferred = ifelse(is.na(fye), NA, month_only))
}

#' The fiscal period a survey year covers for one government-year.
#'
#' Vectorized over its arguments, which must have equal length.
#'
#' @param year Integer survey year (the corpus's `year`).
#' @param fiscal_year_end Integer MMDD from `long.fiscal_year_end`.
#' @param gov_type Integer government type (0 = state).
#' @param canonical_govid Character canonical id.
#' @return List of Date vectors `period_start` and `period_end`; `NA` where
#'   `fiscal_year_end` is missing or not a valid MMDD. A month-only value (1 to
#'   12) is read as the last day of that month.
#' @noRd
.survey_period <- function(year, fiscal_year_end, gov_type, canonical_govid) {
  year <- as.integer(year)
  fye <- .normalize_fiscal_year_end(fiscal_year_end)$fye
  ok <- .valid_fiscal_year_end(fye)
  month <- fye %/% 100L
  day <- fye %% 100L

  same_year <- (!is.na(gov_type) & as.integer(gov_type) == 0L) |
    canonical_govid %in% .SURVEY_YEAR_SAME_YEAR_GOVIDS
  end_year <- ifelse(same_year | month <= 6L, year, year - 1L)

  month[!ok] <- NA_integer_
  # The period starts the day after the same month-day one year earlier,
  # which is when the government's previous fiscal year ended.
  list(
    period_start = .make_date(end_year - 1L, month, day) + 1L,
    period_end   = .make_date(end_year, month, day)
  )
}

#' Look up each government-year's fiscal_year_end and type in `long`.
#'
#' The ids go in as one `IN` list. Measured on the public corpus on 2026-12-22
#' for all 20,106 cities in survey year 2022: 0.38 s, against 0.24 s for a join
#' to a temporary table, so the list stays (#84).
#'
#' A government-year whose rows carry more than one distinct value gets `NA`
#' rather than an arbitrary pick. None does in the fixture's four years.
#'
#' @param years Integer survey years, or `NULL` for every year the corpus
#'   holds for these governments (their full history).
#' @return Tibble with `canonical_govid`, `year` (integer), `gov_type`
#'   (integer) and `fiscal_year_end` (integer), one row per government-year
#'   found in the corpus.
#' @noRd
.fiscal_year_lookup <- function(con, govids, years) {
  govids <- unique(govids[!is.na(govids) & nzchar(govids)])
  all_years <- is.null(years)
  if (!all_years) years <- unique(as.integer(years[!is.na(years)]))
  if (length(govids) == 0L || (!all_years && length(years) == 0L)) {
    return(tibble::tibble(canonical_govid = character(0), year = integer(0),
                          gov_type = integer(0),
                          fiscal_year_end = integer(0)))
  }
  year_clause <- if (all_years) "" else
    sprintf(" AND year IN (%s)", paste(years, collapse = ","))
  out <- tibble::as_tibble(DBI::dbGetQuery(con, sprintf(
    "SELECT canonical_govid, year,
            MIN(type) AS gov_type,
            CASE WHEN COUNT(DISTINCT fiscal_year_end) = 1
                 THEN MAX(fiscal_year_end) END AS fiscal_year_end
     FROM long
     WHERE canonical_govid IN (%s)%s
     GROUP BY canonical_govid, year",
    .sql_lit_chr(govids), year_clause
  )))
  out$year <- as.integer(out$year)
  out$gov_type <- as.integer(out$gov_type)
  out$fiscal_year_end <- as.integer(out$fiscal_year_end)
  out
}

#' Fiscal-year columns for every (canonical_govid, year) pair, in input order.
#' @return Tibble with `fiscal_year_end` (normalized MMDD),
#'   `fiscal_year_end_inferred`, `period_start`, `period_end`, `calendar_year`.
#' @noRd
.fiscal_periods_for <- function(con, govids, years) {
  years <- as.integer(years)
  fy <- .fiscal_year_lookup(con, govids, years)
  idx <- match(paste(govids, years), paste(fy$canonical_govid, fy$year))
  norm <- .normalize_fiscal_year_end(fy$fiscal_year_end[idx])
  fye <- norm$fye
  per <- .survey_period(years, fye, fy$gov_type[idx], govids)
  valid <- .valid_fiscal_year_end(fye)
  tibble::tibble(
    fiscal_year_end = ifelse(valid, fye, NA_integer_),
    fiscal_year_end_inferred = ifelse(valid, norm$inferred, NA),
    period_start = per$period_start,
    period_end   = per$period_end,
    calendar_year = as.integer(format(per$period_end, "%Y"))
  )
}

#' Append the five fiscal-period columns to a verb result.
#'
#' `fiscal_year_end`, `fiscal_year_end_inferred`, `period_start`,
#' `period_end` and `calendar_year`, in that order.
#'
#' Joined by position rather than with `dplyr::left_join()`, so row order and
#' the result's attributes are untouched. Rows with no `canonical_govid`
#' (none today) get `NA`.
#' @noRd
.attach_fiscal_period <- function(result, con) {
  if (nrow(result) == 0L) {
    result$fiscal_year_end <- integer(0)
    result$fiscal_year_end_inferred <- logical(0)
    result$period_start <- as.Date(character(0))
    result$period_end <- as.Date(character(0))
    result$calendar_year <- integer(0)
    return(result)
  }
  fp <- .fiscal_periods_for(con, as.character(result$canonical_govid),
                            result$year)
  result$fiscal_year_end <- fp$fiscal_year_end
  result$fiscal_year_end_inferred <- fp$fiscal_year_end_inferred
  result$period_start <- fp$period_start
  result$period_end <- fp$period_end
  result$calendar_year <- fp$calendar_year
  result
}

#' Provenance block recorded when a verb is called with `fiscal_period = TRUE`.
#' Absent otherwise, so default output keeps its existing shape.
#' @noRd
.fiscal_period_provenance <- function(result) {
  list(
    applied = TRUE,
    source = paste(
      "long.fiscal_year_end (MMDD), per government-year; a month-only value",
      "(1 to 12) is read as the last day of that month, and a February 28",
      "year end as the last day of February"
    ),
    rule = paste(
      "Survey year Y covers the fiscal year that ended between July 1 of Y-1",
      "and June 30 of Y; state governments and the District of Columbia",
      "cover the fiscal year ending in calendar year Y.",
      "calendar_year is the calendar year period_end falls in."
    ),
    rows_without_period = sum(is.na(result$period_end)),
    rows_inferred = sum(result$fiscal_year_end_inferred, na.rm = TRUE)
  )
}

#' Fiscal-year periods behind survey years
#'
#' Returns the calendar months each survey year covers for each government.
#' The corpus's `year` is the Census survey year, and a survey year covers
#' different months for different governments.
#'
#' @section The survey-year rule:
#' Census assigns each government's fiscal year to a survey year by when the
#' fiscal year ended. Survey year Y holds the fiscal year that ended between
#' July 1 of Y-1 and June 30 of Y. The corpus records each government-year's
#' fiscal year end as `fiscal_year_end`, an MMDD integer such as `630` or
#' `1231`.
#'
#' Survey year 2017 therefore covers, for a county, city or township:
#'
#'   * `fiscal_year_end = 630` (June 30): the fiscal year ending June 30,
#'     2017, so July 2016 to June 2017.
#'   * `930` (September 30): the fiscal year ending September 30, 2016, so
#'     October 2015 to September 2016.
#'   * `1231` (December 31): the fiscal year ending December 31, 2016, so
#'     January to December 2016.
#'
#' A city with a December year end and a city with a June year end are both
#' "2017" in the corpus, but their figures are six months apart. A September
#' year end is nine months behind a June one.
#'
#' State governments (type 0) follow a different rule: survey year Y holds the
#' fiscal year ending in calendar year Y. For Alabama and Michigan (September
#' 30) that means October 2016 to September 2017, and for Texas (August 31)
#' September 2016 to August 2017. Census's 2004 and 2006 technical
#' documentation lists these three states as exceptions to the June 30 window,
#' and the corpus agrees in survey years 2009 and 2020, the two years checked:
#' their federal aid moves with the 2009 stimulus and the 2020 CARES Act in
#' the same survey years as the June 30 states' does. The same documentation
#' lists the District of Columbia, so it is treated the same way. Checks
#' against the 2009 and 2020 data were inconclusive for it, so that treatment
#' rests on the documentation alone. For New York (March 31) and the 46 states
#' with a June 30 year end, the two rules give the same months.
#'
#' A government can change its fiscal year end, so the periods are looked up
#' per government-year. Where the corpus has no `fiscal_year_end` for a
#' government-year, or the government has no rows that year, the period is
#' `NA`. In survey years 1973 to 1976 most governments (79% to 92%) record only
#' a month, 1 to 12, which is read as that month's last day and flagged in
#' `fiscal_year_end_inferred`; so are 10% of survey year 1972's. The remaining
#' government-years have no usable year end, because the value is missing, zero
#' or not a date: 99% of survey year 1993, 11% of survey year 1987, 6% of survey
#' year 1978, 5% to 6% of survey years 1988 to 1990, and 3% to 14% of survey
#' years 1967 to 1976. Every other survey year is under 3%. These shares are of
#' state, county, municipal and township governments, measured on the public
#' corpus on 2026-12-03 with `data-raw/measure_fiscal_year_end.R`.
#'
#' An inferred February is reported as `fiscal_year_end = 229` whatever the
#' year; `period_end` carries the actual month end, February 28 in a common
#' year.
#'
#' A year end the corpus records as `228` is read the same way, as the last day
#' of February, because a government closes its books at a month end. It is
#' reported as `229` and is not flagged inferred, and its fiscal year runs
#' March 1 to the end of February in every year. Harris County, Texas, records
#' `228` in every survey year. The corpus keeps the value Census published.
#'
#' @section Survey year, fiscal year and calendar year:
#' Three years name the same figure. The survey year is the corpus's `year`, and
#' it is the key for finances on their own and for grouping governments. A
#' fiscal year is the twelve months a government budgets over. Readers usually
#' name a fiscal year by the calendar year it ends in, and [cog_fiscal_label()]
#' gives that name with the months behind it. A calendar year is January to
#' December, the unit of most economic series. This is the usual naming
#' convention, not every government's own: some write "2019-20" for the year
#' ending June 2020.
#'
#' For survey year 2017 and a county, city or township:
#'
#' | `fiscal_year_end` | Survey year 2017 covers | Labeled |
#' |---|---|---|
#' | 630 | July 2016 to June 2017 | FY2017 |
#' | 228 in the corpus, reported as 229 | March 2016 to February 2017 | FY2017 |
#' | 930 | October 2015 to September 2016 | FY2016 |
#' | 1231 | January to December 2016 | FY2016 |
#'
#' The two names differ for any government whose year ends July to December.
#' Denver's fiscal year is January to December. Its federal aid (category
#' "IG Federal", nominal) is $15.3 million in survey year 2020 and $339.2
#' million in survey year 2021, because the CARES Act money it received in
#' calendar 2020 is filed under survey year 2021 (run 2026-12-03 on the public
#' corpus). Denver calls January to December 2020 its FY2020;
#' `cog_fiscal_label()` gives it that name and the survey year stays 2021.
#' `calendar_year`, on the results of `cog_fiscal_periods()` and
#' [cog_survey_year()] and on verbs called with `fiscal_period = TRUE`, is the
#' calendar year of `period_end`.
#'
#' From FY2023 the source files mark some rows as estimates carried forward
#' from an earlier year. The periods here describe the survey year, not the
#' year a carried-forward row's data pertain to. The `carry_forward` argument
#' of the verbs says which amounts those are.
#'
#' @param govid Character vector of `canonical_govid` values, or a data frame
#'   with a `canonical_govid` column.
#' @param years Integer vector of survey years.
#' @return Tibble with one row per requested government and year, in the
#'   order `govid` x `years`: `canonical_govid`, `year`, `fiscal_year_end`
#'   (integer MMDD), `fiscal_year_end_inferred` (`TRUE` where the corpus
#'   recorded only a month, 1 to 12, read here as that month's last day),
#'   `period_start` and `period_end` (Dates, inclusive), and `calendar_year`
#'   (integer, the calendar year `period_end` falls in). A February year end,
#'   inferred or recorded as `228`, is reported as `229` whatever the year;
#'   `period_end` carries the actual month end. Only the inferred one is
#'   flagged.
#' @seealso [cog_survey_year()] for the reverse mapping; the `fiscal_period`
#'   argument of [cog_spending()], [cog_revenue()] and [cog_balances()] to get
#'   the same columns on every row.
#' @examples
#' \dontrun{
#' # A June 30 state, a September 30 state and a September 30 county
#' cog_fiscal_periods(
#'   c("130000226087", "010000226085", "121011212191"),
#'   years = 2020
#' )
#' }
#' @export
cog_fiscal_periods <- function(govid, years) {
  if (missing(govid)) cli::cli_abort("{.arg govid} is required.")
  if (missing(years)) cli::cli_abort("{.arg years} is required.")
  govid <- .coerce_govid_input(govid, arg = "govid")
  if (length(govid) == 0L || anyNA(govid) || !all(nzchar(govid))) {
    cli::cli_abort("{.arg govid} must name at least one government, with no missing or empty ids.")
  }
  if (!is.numeric(years) || length(years) == 0L || anyNA(years)) {
    cli::cli_abort("{.arg years} must be a non-empty integer vector with no missing values.")
  }
  govid <- unique(govid)
  years <- unique(as.integer(years))

  con <- .ensure_session()
  .check_govids_in_scope(govid)
  grid <- expand.grid(year = years, canonical_govid = govid,
                      stringsAsFactors = FALSE)
  fp <- .fiscal_periods_for(con, grid$canonical_govid, grid$year)
  tibble::tibble(
    canonical_govid = grid$canonical_govid,
    year = as.integer(grid$year),
    fiscal_year_end = fp$fiscal_year_end,
    fiscal_year_end_inferred = fp$fiscal_year_end_inferred,
    period_start = fp$period_start,
    period_end = fp$period_end,
    calendar_year = fp$calendar_year
  )
}

#' Survey year that covers a calendar date for a government
#'
#' Maps a date to the survey year whose fiscal period, for that government,
#' contains it. This is the reverse of [cog_fiscal_periods()]: use it to place
#' an event that happened on a known date against the corpus's `year`.
#'
#' The date can fall in survey year Y, Y+1 or Y+2 of its own calendar year Y,
#' depending on the government's fiscal year end. Each candidate is looked up
#' with the `fiscal_year_end` the corpus records for that government-year, so
#' a change of fiscal year is respected. When the government has no rows, or
#' no `fiscal_year_end`, in the survey year that would cover the date, the
#' result is `NA`; the function does not borrow another year's value. If a
#' change of fiscal year makes two survey years' periods overlap, the earlier
#' survey year is returned.
#'
#' @inheritSection cog_fiscal_periods The survey-year rule
#' @param govid Character vector of `canonical_govid` values, or a data frame
#'   with a `canonical_govid` column.
#' @param date Dates, or character strings in `"YYYY-MM-DD"` form. `govid`
#'   and `date` must have the same length, or one of them must have length 1.
#' @return Tibble with one row per (`govid`, `date`) pair, in input order:
#'   `canonical_govid`, `date`, `year` (the survey year, `NA` when it cannot
#'   be determined), `fiscal_year_end`, `fiscal_year_end_inferred`,
#'   `period_start`, `period_end` and `calendar_year`. A February year end,
#'   inferred or recorded as `228`, is reported as `229` whatever the year;
#'   `period_end` carries the actual month end.
#' @seealso [cog_fiscal_periods()]
#' @examples
#' \dontrun{
#' # April 15, 2020 for a September 30 county and a September 30 state
#' cog_survey_year(c("121011212191", "010000226085"), as.Date("2020-04-15"))
#' }
#' @export
cog_survey_year <- function(govid, date) {
  if (missing(govid)) cli::cli_abort("{.arg govid} is required.")
  if (missing(date)) cli::cli_abort("{.arg date} is required.")
  govid <- .coerce_govid_input(govid, arg = "govid")
  if (length(govid) == 0L || anyNA(govid) || !all(nzchar(govid))) {
    cli::cli_abort("{.arg govid} must name at least one government, with no missing or empty ids.")
  }
  date <- .coerce_date_input(date)
  n <- max(length(govid), length(date))
  if (!length(govid) %in% c(1L, n) || !length(date) %in% c(1L, n)) {
    cli::cli_abort(c(
      "{.arg govid} and {.arg date} must have the same length, or one must have length 1.",
      "x" = "{.arg govid} has length {length(govid)}; {.arg date} has length {length(date)}."
    ))
  }
  govid <- rep_len(govid, n)
  date <- rep_len(date, n)

  con <- .ensure_session()
  .check_govids_in_scope(govid)
  cal_year <- as.integer(format(date, "%Y"))
  cand <- data.frame(
    i = rep(seq_len(n), each = 3L),
    canonical_govid = rep(govid, each = 3L),
    year = rep(cal_year, each = 3L) + rep(0:2, times = n),
    stringsAsFactors = FALSE
  )
  cand <- cand[!is.na(cand$year), , drop = FALSE]
  fp <- .fiscal_periods_for(con, cand$canonical_govid, cand$year)
  cand <- cbind(cand, fp)
  d <- date[cand$i]
  hit <- !is.na(cand$period_start) & d >= cand$period_start &
    d <= cand$period_end
  cand <- cand[hit, , drop = FALSE]
  cand <- cand[order(cand$i, cand$year), , drop = FALSE]
  first <- cand[!duplicated(cand$i), , drop = FALSE]
  idx <- match(seq_len(n), first$i)

  tibble::tibble(
    canonical_govid = govid,
    date = date,
    year = as.integer(first$year[idx]),
    fiscal_year_end = as.integer(first$fiscal_year_end[idx]),
    fiscal_year_end_inferred = first$fiscal_year_end_inferred[idx],
    period_start = first$period_start[idx],
    period_end = first$period_end[idx],
    calendar_year = first$calendar_year[idx]
  )
}

#' Coerce `date` to Date, refusing values that do not parse.
#' @noRd
.coerce_date_input <- function(date) {
  if (length(date) == 0L) cli::cli_abort("{.arg date} must not be empty.")
  if (inherits(date, "POSIXt")) date <- as.Date(date)
  if (!inherits(date, "Date")) {
    if (!is.character(date)) {
      cli::cli_abort("{.arg date} must be a Date or a character vector of dates.")
    }
    parsed <- as.Date(date, format = "%Y-%m-%d")
    bad <- !is.na(date) & is.na(parsed)
    if (any(bad)) {
      cli::cli_abort(c(
        "{.arg date} has values that are not dates.",
        "x" = "Could not parse: {.val {unique(date[bad])}}."
      ))
    }
    date <- parsed
  }
  date
}

# --- Display periods and labels (borrowed year ends) ---------------------------
#
# Everything below may borrow a year end from another survey year. Nothing
# above does: cog_fiscal_periods(), .fiscal_periods_for() and the verbs'
# period columns stay NA where the corpus has no usable year end.

#' Fill each survey year's year end from the nearest year that has one.
#'
#' Within each government (`group`). A value is usable when it is a valid MMDD
#' after `.normalize_fiscal_year_end()`, so a month-only code counts (as
#' `"inferred"`); `NA`, 0 and impossible dates do not. Where a year has no
#' usable value, the nearest year of the same government with one is
#' borrowed, the earlier year on a tie. Vectorized: the nearest donor is the
#' closest usable year before or after, found with running maxima and minima
#' over the rows sorted by government and year.
#'
#' @param years Integer survey years, one per element of `fye`, distinct
#'   within a group.
#' @param fye Integer year ends as `.fiscal_year_lookup()` returns them (`NA`
#'   where the government-year's rows disagree).
#' @param group Government id per element; the default treats all elements as
#'   one government's history.
#' @return Tibble in input order: `year`, `fiscal_year_end` (normalized MMDD,
#'   `NA` where nothing is usable), `year_end_source` (`"reported"`,
#'   `"inferred"`, `"borrowed"` or `"none"`) and `borrowed_from` (the survey
#'   year borrowed from, `NA` otherwise).
#' @noRd
.borrow_year_end <- function(years, fye, group = rep("", length(years))) {
  years <- as.integer(years)
  n <- length(years)
  norm <- .normalize_fiscal_year_end(fye)
  usable <- .valid_fiscal_year_end(norm$fye)
  out_fye <- ifelse(usable, norm$fye, NA_integer_)
  source <- ifelse(usable, ifelse(norm$inferred, "inferred", "reported"),
                   "none")
  from <- rep(NA_integer_, n)

  if (any(usable) && any(!usable)) {
    o <- order(group, years)
    g <- group[o]
    y <- years[o]
    u <- usable[o]
    pos <- seq_len(n)
    prev <- cummax(ifelse(u, pos, 0L))
    nxt <- rev(cummin(rev(ifelse(u, pos, n + 1L))))
    prev_ok <- prev > 0L
    prev_ok[prev_ok] <- g[prev[prev_ok]] == g[prev_ok]
    next_ok <- nxt <= n
    next_ok[next_ok] <- g[nxt[next_ok]] == g[next_ok]
    dist_prev <- rep(Inf, n)
    dist_prev[prev_ok] <- y[prev_ok] - y[prev[prev_ok]]
    dist_next <- rep(Inf, n)
    dist_next[next_ok] <- y[nxt[next_ok]] - y[next_ok]
    pick <- ifelse(dist_prev <= dist_next, prev, nxt)  # the earlier on a tie
    need <- !u & (prev_ok | next_ok)
    target <- o[need]
    donor <- o[pick[need]]
    out_fye[target] <- norm$fye[donor]
    source[target] <- "borrowed"
    from[target] <- years[donor]
  }
  tibble::tibble(year = years, fiscal_year_end = as.integer(out_fye),
                 year_end_source = source, borrowed_from = from)
}

#' Month text for a period, such as "July 2019–June 2020".
#'
#' Collapses to "January–December 2020" when both ends fall in one calendar
#' year. Month names are English whatever the locale. `NA` where either end is
#' `NA`.
#' @noRd
.months_text <- function(period_start, period_end) {
  ok <- !is.na(period_start) & !is.na(period_end)
  out <- rep(NA_character_, length(period_start))
  if (!any(ok)) return(out)
  s <- period_start[ok]
  e <- period_end[ok]
  sy <- format(s, "%Y")
  ey <- format(e, "%Y")
  sm <- month.name[as.integer(format(s, "%m"))]
  em <- month.name[as.integer(format(e, "%m"))]
  out[ok] <- ifelse(sy == ey,
                    paste0(sm, "\u2013", em, " ", ey),
                    paste0(sm, " ", sy, "\u2013", em, " ", ey))
  out
}

#' TRUE where another element carries the same (non-missing) label.
#'
#' Pass one government's full history. A change of fiscal year end can give
#' two survey years the same label, or skip one.
#' @noRd
.label_repeats <- function(label) {
  dup <- duplicated(label) | duplicated(label, fromLast = TRUE)
  dup & !is.na(label)
}

#' Do the survey years on both sides of a blank year end agree?
#'
#' From the corpus's fiscal_year_end_fill.parquet, which lists the blank year
#' ends whose neighbors are both valid and equal (#111).
#' @return Logical per element: `TRUE` where the table lists it, `FALSE` in a
#'   survey year the table covers where it does not, and `NA` (unknown) in any
#'   other year or on a corpus without the table.
#' @noRd
.neighbors_agree <- function(con, govids, years) {
  out <- rep(NA, length(years))
  if (!.corpus_has_table(.uscogdata_env$manifest,
                         "fiscal_year_end_fill.parquet")) return(out)
  fill <- DBI::dbGetQuery(
    con, "SELECT canonical_govid, year FROM fiscal_year_end_fill")
  covered <- years %in% fill$year
  out[covered] <- paste(govids, years)[covered] %in%
    paste(fill$canonical_govid, fill$year)
  out
}

#' Display periods over each government's full history.
#'
#' One query reads every survey year the corpus holds for `govids`; each
#' government's year ends are then filled with `.borrow_year_end()` and
#' applied to each survey year's own rule (government type, D.C.).
#' @return Tibble with `canonical_govid`, `year`, `period_start`,
#'   `period_end`, `year_end_source`, `borrowed_from`, `neighbors_agree` and
#'   `label` (character), one row per government-year in the corpus.
#' @noRd
.display_history <- function(con, govids) {
  fy <- .fiscal_year_lookup(con, govids, years = NULL)
  fy <- fy[order(fy$canonical_govid, fy$year), , drop = FALSE]
  b <- .borrow_year_end(fy$year, fy$fiscal_year_end, fy$canonical_govid)
  per <- .survey_period(fy$year, b$fiscal_year_end, fy$gov_type,
                        fy$canonical_govid)
  agree <- .neighbors_agree(con, fy$canonical_govid, fy$year)
  agree[b$year_end_source != "borrowed"] <- NA
  label <- rep(NA_character_, nrow(fy))
  has_end <- !is.na(per$period_end)
  label[has_end] <- paste0("FY", format(per$period_end[has_end], "%Y"))
  tibble::tibble(
    canonical_govid = fy$canonical_govid,
    year = fy$year,
    period_start = per$period_start,
    period_end = per$period_end,
    year_end_source = b$year_end_source,
    borrowed_from = b$borrowed_from,
    neighbors_agree = agree,
    label = label
  )
}

#' Display periods for (govids[i], years[i]) pairs, borrowing year ends.
#'
#' Paired, not a grid: one row per pair, in input order. A pair the corpus
#' has no rows for gets `NA` periods and `year_end_source = "none"`.
#'
#' A pair with a usable year end of its own gets the same period from
#' `.fiscal_periods_for()` as from the full history, so the history is read
#' only for the governments of pairs that need to borrow. On a cohort of
#' about 19,000 cities that is a few dozen governments, not all of them.
#' @return Tibble with `period_start`, `period_end`, `year_end_source` and
#'   `borrowed_from`.
#' @noRd
.display_periods <- function(con, govids, years) {
  stopifnot(length(govids) == length(years))
  years <- as.integer(years)
  fp <- .fiscal_periods_for(con, govids, years)
  out <- tibble::tibble(
    period_start = fp$period_start,
    period_end = fp$period_end,
    year_end_source = ifelse(fp$fiscal_year_end_inferred %in% TRUE,
                             "inferred", "reported"),
    borrowed_from = rep(NA_integer_, length(years))
  )
  need <- is.na(fp$period_end)
  if (!any(need)) return(out)

  h <- .display_history(con, unique(govids[need]))
  idx <- match(paste(govids[need], years[need]),
               paste(h$canonical_govid, h$year))
  source <- h$year_end_source[idx]
  source[is.na(idx)] <- "none"
  out$period_start[need] <- h$period_start[idx]
  out$period_end[need] <- h$period_end[idx]
  out$year_end_source[need] <- source
  out$borrowed_from[need] <- h$borrowed_from[idx]
  out
}

#' Name survey years by the fiscal year they cover
#'
#' Readers name a fiscal year by the calendar year it ends in. For a
#' government whose fiscal year ends December 31, survey year 2021 covers
#' January to December 2020, so its label is `"FY2020"`. This function gives
#' that label and the months behind it for each survey year, so a caller never
#' computes the year itself.
#'
#' @section Borrowed year ends:
#' Where the corpus has no usable `fiscal_year_end` for a government-year
#' (missing, zero, not a date, or rows that disagree), the label borrows the
#' year end from the nearest survey year of the same government that has one;
#' on a tie, the earlier year. The borrowed year end is applied to the
#' borrowing year's own survey-year rule. `year_end_source` and
#' `borrowed_from` say where each row's year end came from.
#'
#' Most of survey year 1993 has no year end in the Census file. For it, the
#' corpus publishes which governments have the same valid year end in 1992 and
#' 1994, and `neighbors_agree` is `TRUE` for those borrowed rows and `FALSE`
#' for the other borrowed rows of that year. `FALSE` means the corpus does not
#' list the two years as agreeing: they may differ, or one of them may have no
#' valid year end. It is `NA` for other survey years, rows that are not
#' borrowed, and a corpus published before 2026-12-14.
#'
#' `period_start` and `period_end` here are therefore display periods and may
#' rest on a borrowed year end. [cog_fiscal_periods()] and the
#' `fiscal_period` columns of the verbs never borrow: they are `NA` where the
#' year end is not reported.
#'
#' @section Repeated and skipped labels:
#' A government that changes its fiscal year end can have two survey years
#' with the same label, or a label no survey year has. `repeated` is `TRUE`
#' where another survey year of the same government carries the same label.
#' [cog_survey_years_for_label()] returns every survey year behind a label.
#' Borrowing and repeats both read the government's whole history in the
#' corpus, not only the years requested.
#'
#' @section When the Census year end is wrong:
#' `"reported"` means Census reported the year end, not that it is right.
#' Census sometimes records the wrong year end for a run of survey years, and
#' the label, the months and the real dollars then follow that error. In a
#' check of ten large governments that the corpus shows changing their year
#' end (2026-12-03, uscogdata#77), none of the 28 recorded changes fell in the
#' year the government made it. Three were real changes recorded two to 14
#' years late, and the rest were coding errors. Camden County, New Jersey, for
#' example, carries June 30 from survey year 2000 through 2024, though New
#' Jersey counties keep the calendar year. A repeated label next to a
#' recorded change is more likely a coding error than a real change. Where it
#' matters, check the year end against the government's annual financial
#' report.
#'
#' @inheritSection cog_fiscal_periods The survey-year rule
#' @param govid Character vector of `canonical_govid` values, or a data frame
#'   with a `canonical_govid` column.
#' @param years Integer vector of survey years.
#' @return Tibble with one row per requested government and year, in the
#'   order `govid` x `years`: `canonical_govid`, `year`, `label` (such as
#'   `"FY2020"`), `months` (such as `"October 2018–September 2019"`),
#'   `period_start` and `period_end` (Dates, inclusive), `year_end_source`
#'   (`"reported"`, `"inferred"` for a month-only code, `"borrowed"` or
#'   `"none"`), `borrowed_from` (the survey year borrowed from),
#'   `neighbors_agree` (logical, see "Borrowed year ends") and `repeated`
#'   (logical). `label`, `months` and the periods are `NA` where
#'   `year_end_source` is `"none"`: the government has no usable year end in
#'   any survey year, or no rows in the year requested.
#' @seealso [cog_survey_years_for_label()] for the reverse lookup;
#'   [cog_fiscal_periods()] for periods that never borrow.
#' @examples
#' \dontrun{
#' # A June 30 state and a September 30 county in survey year 2020
#' cog_fiscal_label(c("130000226087", "121011212191"), years = 2020)
#' }
#' @export
cog_fiscal_label <- function(govid, years) {
  if (missing(govid)) cli::cli_abort("{.arg govid} is required.")
  if (missing(years)) cli::cli_abort("{.arg years} is required.")
  govid <- .coerce_govid_input(govid, arg = "govid")
  if (length(govid) == 0L || anyNA(govid) || !all(nzchar(govid))) {
    cli::cli_abort("{.arg govid} must name at least one government, with no missing or empty ids.")
  }
  if (!is.numeric(years) || length(years) == 0L || anyNA(years)) {
    cli::cli_abort("{.arg years} must be a non-empty integer vector with no missing values.")
  }
  govid <- unique(govid)
  years <- unique(as.integer(years))

  con <- .ensure_session()
  .check_govids_in_scope(govid)
  h <- .display_history(con, govid)
  h$repeated <- stats::ave(h$label, h$canonical_govid,
                           FUN = function(l) as.character(.label_repeats(l))) ==
    "TRUE"

  grid <- expand.grid(year = years, canonical_govid = govid,
                      stringsAsFactors = FALSE)
  idx <- match(paste(grid$canonical_govid, grid$year),
               paste(h$canonical_govid, h$year))
  source <- h$year_end_source[idx]
  source[is.na(idx)] <- "none"
  repeated <- h$repeated[idx]
  repeated[is.na(idx)] <- FALSE
  tibble::tibble(
    canonical_govid = grid$canonical_govid,
    year = as.integer(grid$year),
    label = h$label[idx],
    months = .months_text(h$period_start[idx], h$period_end[idx]),
    period_start = h$period_start[idx],
    period_end = h$period_end[idx],
    year_end_source = source,
    borrowed_from = h$borrowed_from[idx],
    neighbors_agree = h$neighbors_agree[idx],
    repeated = repeated
  )
}

#' Survey years behind a fiscal-year label
#'
#' The reverse of [cog_fiscal_label()] for one government: the survey years
#' whose label is `paste0("FY", fy)`. A change of fiscal year end can give two
#' survey years the same label, or leave a label with none, so the result has
#' length 0, 1 or 2. Both matches are returned; this function never picks one.
#' Labels may rest on borrowed year ends, as in [cog_fiscal_label()].
#'
#' @param govid One `canonical_govid`, or a one-row data frame with a
#'   `canonical_govid` column.
#' @param fy One fiscal year, the calendar year the fiscal year ends in.
#' @return Integer vector of survey years, ascending; length 0 where no survey
#'   year in the corpus carries the label.
#' @seealso [cog_fiscal_label()]
#' @examples
#' \dontrun{
#' # Broward County's fiscal year ending September 30, 2019
#' cog_survey_years_for_label("121011212191", 2019)
#' }
#' @export
cog_survey_years_for_label <- function(govid, fy) {
  if (missing(govid)) cli::cli_abort("{.arg govid} is required.")
  if (missing(fy)) cli::cli_abort("{.arg fy} is required.")
  govid <- .coerce_govid_input(govid, arg = "govid")
  if (length(govid) != 1L || is.na(govid) || !nzchar(govid)) {
    cli::cli_abort("{.arg govid} must name exactly one government.")
  }
  if (!is.numeric(fy) || length(fy) != 1L || is.na(fy)) {
    cli::cli_abort("{.arg fy} must be a single year.")
  }
  con <- .ensure_session()
  .check_govids_in_scope(govid)
  h <- .display_history(con, govid)
  sort(h$year[!is.na(h$label) & h$label == paste0("FY", as.integer(fy))])
}
