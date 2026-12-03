# data-raw/cpi_annual.R
#
# The annual CPI table is now built by data-raw/cpi_monthly.R, from the same
# FRED download as the monthly table. Both live in R/sysdata.rda, which
# usethis::use_data() rewrites whole, so building one table alone would drop
# the other. This file only runs that script.
#   Rscript data-raw/cpi_annual.R

source("data-raw/cpi_monthly.R")
