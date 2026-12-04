# data-raw/cpi_monthly.R
#
# Refresh the bundled CPIAUCSL tables from FRED: the monthly series and the
# annual averages built from it. Run when the CPI series needs to be extended:
#   Rscript data-raw/cpi_monthly.R
#
# Source: FRED series CPIAUCSL (Consumer Price Index for All Urban Consumers,
# All Items, 1982-84 = 100, seasonally adjusted), monthly. Both tables come
# from one download so they never drift, and both are saved in one
# usethis::use_data() call because each call rewrites R/sysdata.rda whole.
#
# Real dollars divide by the average of the months a row's fiscal year
# covers (decision 8), so every month the corpus can reach must be present:
# 1965-08 (the earliest month a FY1967 fiscal year can start) through 2024-09.
# A gap there stops the build. October 2025 is absent from FRED (the BLS did
# not publish it); it is outside that range and is reported, not fatal.

stopifnot(requireNamespace("utils", quietly = TRUE),
          requireNamespace("tibble", quietly = TRUE),
          requireNamespace("usethis", quietly = TRUE))

fred_url <- "https://fred.stlouisfed.org/graph/fredgraph.csv?id=CPIAUCSL"
required_from <- as.Date("1965-08-01")
required_to   <- as.Date("2024-09-01")

raw <- utils::read.csv(url(fred_url), stringsAsFactors = FALSE)
date_col <- intersect(c("observation_date", "DATE", "date"), names(raw))[1]
stopifnot(length(date_col) == 1L, !is.na(date_col))
raw$month <- as.Date(raw[[date_col]])
raw$CPIAUCSL <- suppressWarnings(as.numeric(raw$CPIAUCSL))
raw <- raw[!is.na(raw$CPIAUCSL) & !is.na(raw$month), ]

cpi_monthly <- tibble::tibble(month = raw$month, cpi = raw$CPIAUCSL)
cpi_monthly <- cpi_monthly[order(cpi_monthly$month), ]

all_months <- seq(min(cpi_monthly$month), max(cpi_monthly$month), by = "month")
absent <- all_months[!all_months %in% cpi_monthly$month]
required <- seq(required_from, required_to, by = "month")
required_absent <- required[!required %in% cpi_monthly$month]
if (length(required_absent) > 0L) {
  stop("CPIAUCSL is missing months the corpus needs: ",
       paste(format(required_absent, "%Y-%m"), collapse = ", "))
}

message(sprintf("Monthly CPI range: %s to %s (%d months)",
                format(min(cpi_monthly$month), "%Y-%m"),
                format(max(cpi_monthly$month), "%Y-%m"),
                nrow(cpi_monthly)))
message("Absent months: ",
        if (length(absent) == 0L) "none" else paste(format(absent), collapse = ", "))

year <- as.integer(format(cpi_monthly$month, "%Y"))
annual <- stats::aggregate(cpi_monthly$cpi, by = list(year = year), FUN = mean)
names(annual)[2] <- "cpi"
cpi_annual <- tibble::as_tibble(annual)
cpi_annual$cpi <- round(cpi_annual$cpi, 4)

message(sprintf("Annual CPI range: %d-%d (%d years)",
                min(cpi_annual$year), max(cpi_annual$year), nrow(cpi_annual)))

usethis::use_data(cpi_annual, cpi_monthly, internal = TRUE, overwrite = TRUE)
