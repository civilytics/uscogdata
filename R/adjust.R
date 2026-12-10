# R/adjust.R
# Inflation adjustment helpers using bundled CPIAUCSL. `cpi_annual` (year,
# cpi) and `cpi_monthly` (month, cpi) are internal data in R/sysdata.rda,
# both built by data-raw/cpi_monthly.R from one FRED download. Real dollars
# divide by the average of a row's own fiscal months and multiply by the base
# year's annual average (#77, decision 8).

#' Return the bundled annual CPI table.
#'
#' @return Tibble with columns `year` (integer) and `cpi` (numeric, CPIAUCSL
#'   annual average, 1982-84 = 100).
#' @noRd
.cpi_table <- function() {
  cpi_annual
}

#' Inflate (or deflate) an amount vector between two years.
#'
#' Converts nominal amounts in `from_year` dollars to real amounts in
#' `to_year` dollars using the bundled CPIAUCSL annual average index.
#' Multiplies by `cpi[to_year] / cpi[from_year]`.
#'
#' @param amt Numeric vector of nominal amounts.
#' @param from_year Integer or integer-like vector of source years (one per
#'   element of `amt`, or length 1).
#' @param to_year Integer target year (scalar).
#' @return Numeric vector of real amounts, same length as `amt`.
#' @noRd
.inflate <- function(amt, from_year, to_year) {
  cpi <- .cpi_table()
  from_year <- as.integer(from_year)
  to_year   <- as.integer(to_year)
  if (length(to_year) != 1L) {
    cli::cli_abort("`to_year` must be a scalar.")
  }
  if (!(to_year %in% cpi$year)) {
    cli::cli_abort("CPI unavailable for to_year = {to_year}. Supported: {min(cpi$year)}-{max(cpi$year)}.")
  }
  missing_years <- setdiff(from_year[!is.na(from_year)], cpi$year)
  if (length(missing_years) > 0) {
    cli::cli_abort("CPI unavailable for from_year value(s): {missing_years}.")
  }
  lookup <- stats::setNames(cpi$cpi, as.character(cpi$year))
  cpi_from <- unname(lookup[as.character(from_year)])
  cpi_to   <- unname(lookup[as.character(to_year)])
  amt * cpi_to / cpi_from
}

#' Return the bundled monthly CPI table.
#'
#' @return Tibble with columns `month` (Date, first of the month) and `cpi`
#'   (numeric, CPIAUCSL, 1982-84 = 100). Built by data-raw/cpi_monthly.R.
#' @noRd
.cpi_monthly_table <- function() {
  cpi_monthly
}

# The one month the bundled series may lack: BLS did not publish October 2025.
# A period reaching it averages the months it has and names it.
.cpi_permitted_gap <- "2025-10"

#' The calendar months a period covers.
#'
#' A month counts when the period covers more than half of its days. For a
#' period that runs from the first of a month to the end of a month, that is
#' every month from start to end. For one that ends on a day other than the
#' month end (a `fiscal_year_end` such as 701), it is still 12 months: July
#' 2, 2015 to July 1, 2016 covers July 2015 through June 2016.
#'
#' A month covered for exactly half its days (a year end of 214 in a common
#' year, or 415, 615, 915 or 1115) is a tie. Ties are added, the last month
#' first, only while the period has fewer months than its length in days
#' calls for (365 days is 12 months), so every fiscal year averages 12.
#' February 15, 2018 to February 14, 2019 covers March 2018 through February
#' 2019. Where February changes length between a period's two years, the tie
#' breaks on one side only, so a February can be counted in two neighbouring
#' fiscal years or in neither. With a year end of 214, February 2019 is in the
#' fiscal years ending in 2019 and in 2020, and February 2021 is in neither the
#' one ending in 2021 nor the one ending in 2022. That is deliberate: every
#' period must hold 12 months.
#'
#' @param start,end Scalar Dates, inclusive.
#' @return Date vector of first-of-month dates.
#' @noRd
.period_months <- function(start, end) {
  first <- as.Date(format(start, "%Y-%m-01"))
  last  <- as.Date(format(end, "%Y-%m-01"))
  months <- seq(first, last, by = "month")
  month_end <- c(months[-1L], seq(last, by = "month", length.out = 2L)[2L]) - 1L
  covered <- as.integer(pmin(month_end, end) - pmax(months, start)) + 1L
  in_month <- as.integer(month_end - months) + 1L
  keep <- covered * 2L > in_month
  target <- round(as.numeric(end - start + 1L) / (365.2425 / 12))
  for (i in rev(which(covered * 2L == in_month))) {
    if (sum(keep) >= target) break
    keep[i] <- TRUE
  }
  months[keep]
}

# Each period's average, keyed "start end", worked out once per process. A
# peer frame calls .cpi_period_average() dozens of times over the same few
# hundred fiscal periods, and working each one out again took most of the
# frame's time (cog_chat#55: 4.5 of 7.2 s for one county's peers). The
# bundled CPI table cannot change while the package is loaded, so a
# remembered average is the same average. A period that stops on a missing
# month is not remembered, so it stops every time.
.cpi_period_cache <- new.env(parent = emptyenv())

#' Forget every remembered period average. For tests.
#' @noRd
.cpi_period_cache_reset <- function() {
  rm(list = ls(.cpi_period_cache, all.names = TRUE), envir = .cpi_period_cache)
  invisible(NULL)
}

#' Average CPIAUCSL over the months of each period.
#'
#' Each distinct period is worked out once per process and remembered
#' (`.cpi_period_cache`).
#'
#' @param period_start,period_end Date vectors of equal length (inclusive).
#'   A pair with either end `NA` gets an `NA` average.
#' @return List: `cpi`, numeric, one average per period; `missing_month`,
#'   character, the distinct months skipped as `"YYYY-MM"` (only ever the
#'   permitted gap, October 2025). Aborts naming the first missing month when
#'   a period reaches any other month the bundled table lacks.
#' @noRd
.cpi_period_average <- function(period_start, period_end) {
  period_start <- as.Date(period_start)
  period_end   <- as.Date(period_end)
  if (length(period_start) != length(period_end)) {
    cli::cli_abort("`period_start` and `period_end` must have the same length.")
  }
  key <- paste(period_start, period_end)
  ok <- !is.na(period_start) & !is.na(period_end)
  uniq <- unique(key[ok])
  todo <- uniq[!vapply(uniq, exists, logical(1), envir = .cpi_period_cache,
                       inherits = FALSE)]
  if (length(todo) > 0L) {
    table <- .cpi_monthly_table()
    lookup <- stats::setNames(table$cpi, format(table$month, "%Y-%m"))
    for (k in todo) {
      ix <- match(k, key)
      months <- format(.period_months(period_start[ix], period_end[ix]), "%Y-%m")
      absent <- months[!months %in% names(lookup)]
      fatal <- setdiff(absent, .cpi_permitted_gap)
      if (length(fatal) > 0L) {
        cli::cli_abort(c(
          "Monthly CPI is unavailable for {fatal[1]}.",
          "i" = "The bundled CPIAUCSL runs {names(lookup)[1]} to {names(lookup)[length(lookup)]}; refresh it with data-raw/cpi_monthly.R."
        ))
      }
      assign(k, list(cpi = mean(unname(lookup[setdiff(months, absent)])),
                     skipped = absent),
             envir = .cpi_period_cache)
    }
  }
  found <- mget(uniq, envir = .cpi_period_cache)
  averages <- vapply(found, function(x) x$cpi, numeric(1))
  skipped <- unique(unlist(lapply(found, function(x) x$skipped), use.names = FALSE))
  cpi <- rep(NA_real_, length(key))
  cpi[ok] <- unname(averages[match(key[ok], uniq)])
  list(cpi = cpi, missing_month = sort(as.character(skipped)))
}

#' Inflate amounts by the CPI of each row's own fiscal months.
#'
#' Divides by CPIAUCSL averaged over the months from `period_start` to
#' `period_end` and multiplies by the annual average of `to_year`. A row whose
#' period is `NA` uses the annual average of `fallback_year` instead.
#'
#' @param amt Numeric vector of nominal amounts.
#' @param period_start,period_end Date vectors, one per element of `amt`.
#' @param fallback_year Survey year per element of `amt` (or length 1), used
#'   where the period is `NA`.
#' @param to_year Integer target year (scalar).
#' @return Numeric vector of real amounts, same length as `amt`.
#' @noRd
.inflate_period <- function(amt, period_start, period_end, fallback_year, to_year) {
  n <- length(amt)
  period_start  <- rep_len(as.Date(period_start), n)
  period_end    <- rep_len(as.Date(period_end), n)
  fallback_year <- rep_len(as.integer(fallback_year), n)
  # .inflate() validates to_year and gives the annual fallback in one step;
  # where a period exists its annual ratio is replaced below.
  out <- rep(NA_real_, n)
  no_period <- is.na(period_start) | is.na(period_end)
  if (any(no_period)) {
    out[no_period] <- .inflate(amt[no_period], fallback_year[no_period], to_year)
  }
  if (any(!no_period)) {
    cpi <- .cpi_table()
    if (!(as.integer(to_year) %in% cpi$year)) {
      cli::cli_abort("CPI unavailable for to_year = {to_year}. Supported: {min(cpi$year)}-{max(cpi$year)}.")
    }
    cpi_to <- cpi$cpi[cpi$year == as.integer(to_year)]
    avg <- .cpi_period_average(period_start[!no_period], period_end[!no_period])$cpi
    out[!no_period] <- amt[!no_period] * cpi_to / avg
  }
  out
}
