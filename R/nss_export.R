# Export of government fiscal observations in the NSS component standard
# (version 0.1). See uscogdata#93.
#
# What is exported: each government's primary (own-service) expenditure by
# category (operations, capital and assistance; it leaves out interest,
# insurance benefits and payments to other governments), as
# cog_spending() returns it with `basis = "harmonized"` and
# `expenditure_concept = "primary"`, in nominal U.S. dollars, one value per
# government, fiscal year and category. Two sums sit beside the categories:
# `exp_education` (Education K-12, Higher Education, Other Education) and
# `exp_excl_education` (every other category).
#
# The functions return plain tibbles with the standard's column names and
# types. Checking them against the standard and writing a release is done by
# scripts/release-nss.R, which loads the `nss` package itself; this package does
# not depend on it.

.nss_education_categories <- c("Education K-12", "Higher Education",
                               "Other Education")

# impute_flag -> evidence_class, from the frozen 0.1 crosswalk of the standard
# (vocab/crosswalk/uscogdata.csv). The Census Bureau's technical documentation for
# the Individual Unit Files, FY2017 to FY2024, labels the flags: A "Analyst
# correction", I "Imputed", M "Unknown", N "Not applicable", R "Reported" and
# S "Alternative source" (uscogdata#92).
.nss_flag_evidence <- c(
  R = "administrative_count",
  I = "official_modeled_estimate",
  A = "source_adjusted",
  M = "source_adjusted",
  S = "source_adjusted"
)

# Weakest first: a summed measure takes the weakest class among its items.
.nss_evidence_order <- c("official_modeled_estimate", "source_adjusted",
                         "administrative_count")

#' The distinct flags of a measure's items, sorted and joined by `;`.
#' @noRd
.nss_flag_native <- function(flags) {
  paste(sort(unique(flags)), collapse = ";")
}

#' The evidence class of a measure: the weakest among its items' flags.
#'
#' @param flags Character vector of `impute_flag` values, one per item.
#' @noRd
.nss_flag_class <- function(flags) {
  flags <- unique(flags)
  if (length(flags) == 0L) flags <- NA_character_
  unknown <- flags[is.na(flags) | !flags %in% names(.nss_flag_evidence)]
  if (length(unknown) > 0L) {
    shown <- ifelse(is.na(unknown), "NA", sprintf("'%s'", unknown))
    shown <- ifelse(unknown %in% c("<NA>", "<blank>"), unknown, shown)
    cli::cli_abort(c(
      "Unknown {.field impute_flag} value{?s}: {shown}.",
      "i" = "The 0.1 crosswalk maps {names(.nss_flag_evidence)} only; add a row to it before exporting."
    ), class = "uscogdata_nss_unknown_flag")
  }
  classes <- unname(.nss_flag_evidence[flags])
  .nss_evidence_order[min(match(classes, .nss_evidence_order))]
}

#' Measure ID of a spending category: `exp_` and the category's slug.
#' @noRd
.nss_measure_id <- function(category) {
  slug <- tolower(category)
  slug <- gsub("&", " and ", slug, fixed = TRUE)
  slug <- gsub("[^a-z0-9]+", "_", slug)
  paste0("exp_", gsub("^_+|_+$", "", slug))
}

#' The item flags behind each (year, government, category) of a cohort.
#'
#' Reads the same view, subtype scope and cohort that `cog_spending()` reads
#' for `expenditure_concept = "primary"`, so a flag belongs to exactly the
#' items whose dollars are in the amount.
#' @noRd
.nss_item_flags <- function(type, years) {
  .ensure_session()
  con <- .uscogdata_env$con
  sql <- sprintf(
    "SELECT DISTINCT year, canonical_govid, category,
            COALESCE(NULLIF(TRIM(impute_flag), ''), '<blank>') AS flag
     FROM spending_annotated_harmonized
     WHERE %s AND year IN (%s) AND spend_subtype IN (%s)",
    .cohort_sql(.make_cohort(type = type)),
    paste(as.integer(years), collapse = ","),
    .sql_lit_chr(.spend_subtypes_primary)
  )
  tibble::as_tibble(DBI::dbGetQuery(con, sql))
}

#' Category amounts and flag sets for one government type.
#' @noRd
.nss_category_rows <- function(type, years) {
  spend <- cog_spending(type = type, years = years, basis = "harmonized",
                        expenditure_concept = "primary", fiscal_period = TRUE)
  by_cat <- dplyr::summarise(
    dplyr::group_by(spend, .data$year, .data$canonical_govid, .data$category),
    value = sum(.data$amt_nominal),
    period_start = dplyr::first(.data$period_start),
    period_end = dplyr::first(.data$period_end),
    .groups = "drop"
  )
  flags <- dplyr::summarise(
    dplyr::group_by(.nss_item_flags(type, years),
                    .data$year, .data$canonical_govid, .data$category),
    status_native = .nss_flag_native(.data$flag),
    .groups = "drop"
  )
  dplyr::left_join(by_cat, flags,
                   by = c("year", "canonical_govid", "category"))
}

#' Add the two education sums to the category rows.
#' @noRd
.nss_add_sums <- function(rows) {
  rows$group <- ifelse(rows$category %in% .nss_education_categories,
                       "exp_education", "exp_excl_education")
  sums <- dplyr::summarise(
    dplyr::group_by(rows, .data$year, .data$canonical_govid, .data$group),
    value = sum(.data$value),
    period_start = dplyr::first(.data$period_start),
    period_end = dplyr::first(.data$period_end),
    status_native = .nss_flag_native(
      unlist(strsplit(.data$status_native, ";", fixed = TRUE))),
    .groups = "drop"
  )
  names(sums)[names(sums) == "group"] <- "measure"
  rows$measure <- .nss_measure_id(rows$category)
  rows$group <- NULL
  dplyr::bind_rows(rows[names(sums)], sums)
}

#' Government fiscal observations in the NSS standard
#'
#' Each government's primary (own-service) expenditure by category, as
#' [cog_spending()] returns it with `basis = "harmonized"` and `expenditure_concept =
#' "primary"`, as a table with the NSS standard's observation columns. The measures are
#' `exp_<category>` for each spending category, `exp_education` (Education
#' K-12, Higher Education and Other Education) and `exp_excl_education` (every
#' other category). `exp_excl_education + exp_education` is the total that
#' `cog_spending(category = "All Categories")` returns. Amounts are nominal
#' U.S. dollars. No population is exported.
#'
#' `evidence_class` follows the standard's crosswalk of `impute_flag`: `R` is
#' `administrative_count`, `I` is `official_modeled_estimate`, and `A`, `M` and
#' `S` are `source_adjusted`. A sum takes the weakest class among its items.
#' `status_native` holds the distinct flags of the items, sorted and joined by
#' `;`. A flag outside the crosswalk stops the export with an error naming it.
#'
#' The Census Bureau labels the flags in the technical documentation shipped with
#' each year's Individual Unit File, in the table "Imputation Type/Item Data
#' Flags": `A` "Analyst correction", `I` "Imputed", `M` "Unknown", `N` "Not
#' applicable", `R` "Reported" and `S` "Alternative source". The same labels
#' appear in the documentation for FY2017 to FY2024, read on 2026-12-02; `M` and
#' `N` are not listed in every year. The Bureau gives only the labels: it does
#' not say which sources "Alternative source" covers or how an item was imputed.
#' The documentation is the PDF inside
#' `https://www2.census.gov/programs-surveys/gov-finances/tables/<year>/<year>_Individual_Unit_File.zip`.
#'
#' A government-year with no fiscal year end has no period, and the standard
#' requires one, so its rows are left out and counted in the `n_without_period`
#' attribute, with the governments in `n_governments_without_period` (the
#' warning names the count).
#'
#' The table is a plain tibble. `scripts/release-nss.R` in the source
#' repository validates it against the standard and writes a release.
#'
#' @param years Integer vector of survey years.
#' @param types Government types, `0:3` (state, county, municipal, township) by
#'   default.
#' @return A tibble with one row per government, fiscal year and measure.
#' @seealso [cog_nss_measures()]
#' @export
cog_nss_observations <- function(years, types = 0:3) {
  years <- sort(unique(as.integer(years)))
  rows <- dplyr::bind_rows(lapply(types, .nss_category_rows, years = years))
  rows <- .nss_add_sums(rows)

  without_period <- is.na(rows$period_start) | is.na(rows$period_end)
  n_without <- sum(without_period)
  n_govs_without <- length(unique(rows$canonical_govid[without_period]))
  if (n_without > 0L) {
    cli::cli_warn(
      "Left out {n_without} row{?s} of {n_govs_without} government{?s} with no fiscal year end for the year."
    )
    rows <- rows[!without_period, ]
  }

  classes <- vapply(unique(rows$status_native), function(s) {
    .nss_flag_class(strsplit(s, ";", fixed = TRUE)[[1]])
  }, character(1))

  out <- tibble::tibble(
    unit_level = "government",
    unit_id = rows$canonical_govid,
    unit_vintage = NA_integer_,
    period = paste0("FY", rows$year),
    period_start = as.Date(rows$period_start),
    period_end = as.Date(rows$period_end),
    time_basis = "fiscal_year",
    measure = rows$measure,
    value = rows$value,
    status = "published",
    status_native = rows$status_native,
    evidence_class = unname(classes[rows$status_native]),
    moe = NA_real_,
    moe_level = NA_real_,
    source_id = "uscogdata_corpus"
  )
  out <- out[order(out$unit_id, out$measure, out$period_start), ]
  result <- out
  attr(result, "n_without_period") <- n_without
  attr(result, "n_governments_without_period") <- n_govs_without
  result
}

#' Measure catalog for the government fiscal observations
#'
#' One row for each measure in `obs`, with `combine = "sum"` and `describes =
#' "government"`.
#'
#' @param obs The result of [cog_nss_observations()].
#' @return A tibble with one row per measure.
#' @seealso [cog_nss_observations()]
#' @export
cog_nss_measures <- function(obs) {
  ids <- sort(unique(obs$measure))
  cats <- cog_categories()
  cats <- unique(cats$category[cats$category_type == "expenditure" &
                                 cats$category != "All Categories"])
  names(cats) <- .nss_measure_id(cats)
  sums <- c("exp_education", "exp_excl_education")
  unknown <- setdiff(ids, c(names(cats), sums))
  if (length(unknown) > 0L) {
    cli::cli_abort(
      "No catalog category for measure{?s} {.val {unknown}}.",
      class = "uscogdata_nss_unknown_measure"
    )
  }

  label <- function(id) {
    switch(id,
      exp_education = "Education expenditure",
      exp_excl_education = "Expenditure excluding education",
      paste(cats[[id]], "expenditure")
    )
  }
  description <- function(id) {
    base <- paste(
      "Primary (own-service) expenditure of a government for the fiscal year,",
      "in nominal U.S. dollars: operations, capital and assistance, from the",
      "Census of Governments finance corpus on its harmonized basis. It leaves",
      "out interest, insurance benefits and payments to other governments."
    )
    scope <- switch(id,
      exp_education = "The sum of Education K-12, Higher Education and Other Education.",
      exp_excl_education = "The sum of every category except Education K-12, Higher Education and Other Education.",
      paste("The category is", cats[[id]], "as the corpus defines it.")
    )
    paste(base, scope)
  }
  universe <- function(id) {
    "A U.S. state, county, municipal or township government's own spending"
  }

  tibble::tibble(
    measure = ids,
    label = vapply(ids, label, character(1), USE.NAMES = FALSE),
    unit = "USD",
    universe = vapply(ids, universe, character(1), USE.NAMES = FALSE),
    description = vapply(ids, description, character(1), USE.NAMES = FALSE),
    combine = "sum",
    describes = "government",
    weight_bases = list(NULL)
  )
}

#' The release ID for a release of this component
#'
#' An explicit `id` (the script's `NSS_RELEASE_ID`) is used as given. Otherwise
#' the ID is the date as `YYYY.MM.DD`, with `.1`, `.2` and so on appended until
#' no folder `<root>/<component>/<component>-<id>` exists, which is where
#' `nss::nss_write_release()` writes. Probing happens before the export so a
#' second release on the same day does not fail at the end of a full run.
#'
#' @param root The releases root.
#' @param component The component name.
#' @param id An explicit release ID, or `""` for the default.
#' @param today The date the default ID is built from.
#' @return A single string.
#' @noRd
.nss_release_id <- function(root, component = "uscogdata",
                            id = Sys.getenv("NSS_RELEASE_ID", ""),
                            today = Sys.Date()) {
  if (length(id) == 1L && !is.na(id) && nzchar(id)) return(id)
  base <- format(today, "%Y.%m.%d")
  taken <- function(candidate) {
    dir.exists(file.path(root, component, paste0(component, "-", candidate)))
  }
  candidate <- base
  n <- 0L
  while (taken(candidate)) {
    n <- n + 1L
    candidate <- paste0(base, ".", n)
  }
  candidate
}
