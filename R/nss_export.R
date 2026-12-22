# Export of government fiscal observations in the NSS component standard
# (version 0.1). See uscogdata#93.
#
# What is exported: each government's primary (own-service) expenditure by
# category (operations, capital and assistance; it leaves out interest,
# insurance benefits and payments to other governments), as
# cog_spending() returns it with `basis = "harmonized"` and
# `expenditure_concept = "primary"`, in nominal U.S. dollars, one value per
# government, fiscal year and category. Three sums sit beside the categories:
# `exp_education` (Education K-12, Higher Education, Other Education),
# `exp_excl_education` (every other category) and `exp_common_functions` (ten
# categories most city governments perform, uscogdata#95).
#
# The functions return plain tibbles with the standard's column names and
# types. Checking them against the standard and writing a release is done by
# scripts/release-nss.R, which loads the `nss` package itself; this package does
# not depend on it.

.nss_education_categories <- c("Education K-12", "Higher Education",
                               "Other Education")

# The categories `exp_common_functions` sums (uscogdata#95): functions most city
# governments perform, so that a city is not ranked high for running a hospital, a
# utility or a school system. The list is this package's own. It was compared with two
# published lists, cited in `cog_nss_observations()`'s documentation.
.nss_common_function_categories <- c(
  "Police", "Fire", "Highways", "Parks & Recreation", "Libraries",
  "Sewerage & Solid Waste", "General Government", "Housing & Community",
  "Protective Inspection", "Judicial & Legal"
)

# Of General Government, `exp_common_functions` counts three Census functions:
# financial administration (23), central staff services (29) and general public
# buildings (31). It leaves out the category's other two: social insurance
# administration (22) and "Other and Unallocable" (89), a residual that was 30% to 88%
# of the category in the 11 cities compared when the measure was defined. The function
# is the two digits after the item code's letter; the names are from the Census
# Bureau's Government Finance and Employment Classification Manual (2006).
.nss_common_general_government <- "General Government"
.nss_common_general_government_functions <- c("23", "29", "31")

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

#' The expenditure categories the corpus defines.
#' @noRd
.nss_expenditure_categories <- function() {
  cats <- cog_categories()
  unique(cats$category[cats$category_type == "expenditure" &
                         cats$category != "All Categories"])
}

#' Stop unless the corpus defines every category `exp_common_functions` sums.
#'
#' A renamed or missing category would otherwise shorten the sum with no error
#' (#102). A government that reports none of a category the corpus does define
#' is a missing row, not an unknown name, and passes.
#' @param defined Expenditure category names the corpus defines.
#' @noRd
.nss_check_common_categories <- function(defined) {
  missing_common <- setdiff(.nss_common_function_categories, defined)
  if (length(missing_common) > 0L) {
    cli::cli_abort(
      "The common-functions list names categor{?y/ies} the corpus does not define: {.val {missing_common}}.",
      class = "uscogdata_nss_unknown_category"
    )
  }
  invisible(defined)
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

#' One category's amount and flags by government and year, in nominal dollars, read
#' item by item from the view `cog_spending()` reads for `expenditure_concept =
#' "primary"`. `functions` keeps the items of those Census functions (the two digits
#' after the item code's letter); `NULL` keeps every item, which gives the category's
#' own amount.
#' @noRd
.nss_function_amounts <- function(type, years, category, functions = NULL) {
  .ensure_session()
  con <- .uscogdata_env$con
  keep <- if (is.null(functions)) "" else sprintf(
    " AND substr(item_code, 2, 2) IN (%s)", .sql_lit_chr(functions))
  sql <- sprintf(
    "SELECT year, canonical_govid, SUM(amt) * 1000 AS value,
            string_agg(DISTINCT COALESCE(NULLIF(TRIM(impute_flag), ''), '<blank>'), ';')
              AS flags
     FROM spending_annotated_harmonized
     WHERE %s AND year IN (%s) AND spend_subtype IN (%s) AND category = %s%s
     GROUP BY year, canonical_govid",
    .cohort_sql(.make_cohort(type = type)),
    paste(as.integer(years), collapse = ","),
    .sql_lit_chr(.spend_subtypes_primary), .sql_lit_chr(category), keep
  )
  tibble::as_tibble(DBI::dbGetQuery(con, sql))
}

#' Category amounts and flag sets for one government type. `common_value` and
#' `common_flags` hold what a row adds to `exp_common_functions`: the whole row for nine
#' of the common-function categories, three functions of General Government, and
#' nothing for any other category.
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
  rows <- dplyr::left_join(by_cat, flags,
                           by = c("year", "canonical_govid", "category"))
  whole <- rows$category %in% setdiff(.nss_common_function_categories,
                                      .nss_common_general_government)
  rows$common_value <- ifelse(whole, rows$value, NA_real_)
  rows$common_flags <- ifelse(whole, rows$status_native, NA_character_)
  core <- .nss_function_amounts(type, years, .nss_common_general_government,
                                .nss_common_general_government_functions)
  at <- match(
    paste(rows$year, rows$canonical_govid),
    paste(core$year, core$canonical_govid)
  )
  general <- rows$category == .nss_common_general_government & !is.na(at)
  rows$common_value[general] <- core$value[at[general]]
  rows$common_flags[general] <- core$flags[at[general]]
  rows
}

#' One summed measure per (year, government, group) of category rows.
#' @noRd
.nss_sum_groups <- function(rows) {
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
  sums
}

#' Add the summed measures to the category rows: the two education sums, which
#' between them hold every category once, and the common-functions sum, which holds
#' ten of the categories again.
#' @noRd
.nss_add_sums <- function(rows) {
  rows$group <- ifelse(rows$category %in% .nss_education_categories,
                       "exp_education", "exp_excl_education")
  by_education <- .nss_sum_groups(rows)
  common <- rows[!is.na(rows$common_value), , drop = FALSE]
  common$group <- rep("exp_common_functions", nrow(common))
  common$value <- common$common_value
  common$status_native <- common$common_flags
  sums <- dplyr::bind_rows(by_education, .nss_sum_groups(common))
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
#' K-12, Higher Education and Other Education), `exp_excl_education` (every
#' other category) and `exp_common_functions`. `exp_excl_education +
#' exp_education` is the total that `cog_spending(category = "All Categories")`
#' returns. Amounts are nominal U.S. dollars. No population is exported.
#'
#' @section Common functions:
#' `exp_common_functions` is the sum of ten categories most city governments
#' perform: Police, Fire, Highways, Parks & Recreation, Libraries, Sewerage &
#' Solid Waste, General Government, Housing & Community, Protective Inspection,
#' and Judicial & Legal. It is for comparing cities, where total spending mostly
#' shows which services a government runs: a city that runs a hospital, a
#' utility, a transit system or its schools spends far more per resident than
#' one whose county or special districts do. The ten categories are already in
#' `exp_excl_education`, so `exp_common_functions` is not added to a total.
#'
#' Nine of the ten are counted whole. Of General Government the measure counts
#' three Census functions: financial administration (23), central staff services
#' (29) and general public buildings (31). It leaves out social insurance
#' administration (22) and "Other and Unallocable" (89), a residual for spending
#' a government does not assign to a function. In FY2022 that residual was 30%
#' to 88% of General Government in 11 large cities examined, and $1.06 billion
#' of Boston's $1.20 billion, so counting it would rank cities partly by how
#' much they file as unallocable. `exp_general_government` still holds the whole
#' category. A few governments report a negative residual (28 in FY2022), and
#' for them the measure is more than the sum of the ten categories. The function names are from the Census Bureau's *Government
#' Finance and Employment Classification Manual* (2006).
#'
#' The sum is over the categories a government reports. A government that does
#' not run one of the ten, such as a city whose county runs the courts, shows
#' less, and the per-category measures show which are present.
#'
#' The list is this package's own. Two published lists were considered:
#'
#' * The Pew Charitable Trusts, *The Cost of Local Government in Philadelphia*
#'   (2019), groups as "Municipal": police, fire, solid waste management,
#'   inspection and regulation, parking, highways, parks and recreation, and
#'   libraries.
#'   <https://www.pew.org/-/media/assets/2019/03/pri_the_cost_of_local_government_in_philadelphia_report.pdf>
#' * Harvey E. Brazer, *City Expenditures in the United States* (National
#'   Bureau of Economic Research, 1959), Appendix A, names as "common"
#'   functions: police and fire protection, streets and highways, sanitation,
#'   health other than hospitals, recreation, general control, and general
#'   public buildings. <https://www.nber.org/system/files/chapters/c9204/c9204.pdf>
#'
#' The list here is used because it names more functions than either, and each
#' of the ten categories is also published as its own measure. Against Pew's it adds
#' sewerage, general government, housing and community, and judicial and
#' legal, and leaves out parking. Sewerage and solid waste are one category in
#' this package, so both are counted; Pew counts solid waste only. The Census
#' Bureau's *City Government Finances* reports for 1964, 1966, 1970, 1974, 1983
#' and 1992 and its 2006 *Government Finance and Employment Classification
#' Manual* were searched on 2026-12-02 for a definition of common functions, and
#' none was found.
#'
#' @section Evidence class:
#' `evidence_class` follows the standard's crosswalk of `impute_flag`: `R` is
#' `administrative_count`, `I` is `official_modeled_estimate`, and `A`, `M` and
#' `S` are `source_adjusted`. A sum takes the weakest class among its items.
#' `status_native` holds the distinct flags of the items, sorted and joined by
#' `;`. A flag outside the crosswalk stops the export with an error naming it.
#' So does a common-functions category the corpus does not define, with an error
#' of class `uscogdata_nss_unknown_category`. A government that does not report
#' one of the ten is not an error.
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
  .nss_check_common_categories(.nss_expenditure_categories())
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
  cats <- .nss_expenditure_categories()
  names(cats) <- .nss_measure_id(cats)
  sums <- c("exp_education", "exp_excl_education", "exp_common_functions")
  .nss_check_common_categories(cats)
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
      exp_common_functions = "Common-functions expenditure",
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
      exp_common_functions = paste0(
        "The sum of ten categories most city governments perform: ",
        paste(.nss_common_function_categories, collapse = ", "),
        ". Of General Government it counts financial administration, central staff ",
        "services and general public buildings (Census functions 23, 29 and 31), and ",
        "leaves out social insurance administration (22) and the residual Other and ",
        "Unallocable (89). ",
        "It is the sum of those a government reports, so a government that does not ",
        "run one of them, such as a city whose county runs the courts, shows less. ",
        "The list is this package's own."
      ),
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
