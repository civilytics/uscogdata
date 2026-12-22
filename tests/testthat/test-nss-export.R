# NSS component standard export (uscogdata#93).
#
# The functions return plain tibbles and need no `nss` package. Tests that build
# a table skip only without the fixture corpus.

# One observation table for the fixture, built once for the file.
fixture_obs <- local({
  cache <- NULL
  function() {
    if (is.null(cache)) cache <<- suppressWarnings(cog_nss_observations(2020, types = 0:3))
    cache
  }
})

test_that("evidence class follows the frozen 0.1 crosswalk of impute_flag", {
  expect_equal(.nss_flag_class(c("R", "R")), "administrative_count")
  expect_equal(.nss_flag_class("I"), "official_modeled_estimate")
  expect_equal(.nss_flag_class("A"), "source_adjusted")
  expect_equal(.nss_flag_class("M"), "source_adjusted")
  expect_equal(.nss_flag_class("S"), "source_adjusted")
})

test_that("a summed measure takes the weakest class among its items", {
  expect_equal(.nss_flag_class(c("R", "A")), "source_adjusted")
  expect_equal(.nss_flag_class(c("R", "S", "M")), "source_adjusted")
  expect_equal(.nss_flag_class(c("R", "A", "I")), "official_modeled_estimate")
  expect_equal(.nss_flag_class(c("R", "I")), "official_modeled_estimate")
})

test_that("an unknown flag stops with an error naming it", {
  expect_error(.nss_flag_class(c("R", "Z")), "Z")
  expect_error(.nss_flag_class(c("R", NA)), "NA")
  expect_error(.nss_flag_class("<blank>"), "blank")
  expect_error(.nss_flag_class(character(0)), "NA")
})

test_that("status_native holds the distinct flags, sorted and joined by ;", {
  expect_equal(.nss_flag_native(c("R", "A", "R", "I")), "A;I;R")
  expect_equal(.nss_flag_native("R"), "R")
})

test_that("every row is a government with a 12-digit ID and a published amount", {
  skip_if_no_corpus()
  obs <- fixture_obs()
  expect_s3_class(obs, "tbl_df")
  expect_named(obs, c("unit_level", "unit_id", "unit_vintage", "period",
                      "period_start", "period_end", "time_basis", "measure",
                      "value", "status", "status_native", "evidence_class",
                      "moe", "moe_level", "source_id"))
  expect_s3_class(obs$period_start, "Date")
  expect_type(obs$value, "double")
  expect_type(obs$unit_vintage, "integer")
  expect_gt(nrow(obs), 0L)
  expect_true(all(obs$unit_level == "government"))
  expect_true(all(grepl("^[0-9]{12}$", obs$unit_id)))
  expect_true(all(is.na(obs$unit_vintage)))
  expect_true(all(obs$status == "published"))
  expect_false(anyNA(obs$value))
  expect_true(all(obs$time_basis == "fiscal_year"))
  expect_true(all(obs$period == "FY2020"))
  expect_true(all(obs$period_end >= obs$period_start))
  expect_true(all(obs$source_id == "uscogdata_corpus"))
})

test_that("governments with no fiscal year end are left out, with a warning and a count", {
  skip_if_no_corpus()
  expect_warning(obs <- cog_nss_observations(2020, types = 0:3),
                 "no fiscal year end")
  expect_gt(attr(obs, "n_without_period"), 0L)
  expect_false(anyNA(obs$period_start))
  expect_false(anyNA(obs$period_end))
})

test_that("evidence class and status_native on every row agree with the flags", {
  skip_if_no_corpus()
  obs <- fixture_obs()
  expect_true(all(grepl("^[AIMRS](;[AIMRS])*$", obs$status_native)))
  expected <- vapply(strsplit(obs$status_native, ";", fixed = TRUE),
                     .nss_flag_class, character(1))
  expect_equal(obs$evidence_class, unname(expected))
  expect_gt(length(unique(obs$evidence_class)), 1L)
})

test_that("Boston's education and non-education spending sum to cog_spending's total", {
  skip_if_no_corpus()
  obs <- fixture_obs()
  b <- obs[obs$unit_id == "252025128108", ]
  total <- cog_spending(govid = "252025128108", years = 2020,
                        category = "All Categories",
                        expenditure_concept = "primary", basis = "harmonized")
  val <- function(m) b$value[b$measure == m]
  expect_length(val("exp_education"), 1L)
  expect_length(val("exp_excl_education"), 1L)
  expect_equal(val("exp_excl_education") + val("exp_education"),
               sum(total$amt_nominal), tolerance = 1e-9)
})

test_that("exp_education is the sum of its three categories", {
  skip_if_no_corpus()
  obs <- fixture_obs()
  b <- obs[obs$unit_id == "252025128108", ]
  parts <- b$value[b$measure %in% c("exp_education_k_12", "exp_higher_education",
                                    "exp_other_education")]
  expect_equal(sum(parts), b$value[b$measure == "exp_education"])
})

# The common-functions measure (uscogdata#95): the sum of ten categories.
common_ids <- c("exp_police", "exp_fire", "exp_highways", "exp_parks_and_recreation",
                "exp_libraries", "exp_sewerage_and_solid_waste", "exp_general_government",
                "exp_housing_and_community", "exp_protective_inspection",
                "exp_judicial_and_legal")

test_that("the common-functions list is ten categories the corpus defines", {
  skip_if_no_corpus()
  expect_setequal(.nss_measure_id(.nss_common_function_categories), common_ids)
  expect_true(all(.nss_common_function_categories %in% cog_categories()$category))
})

# What each fixture government adds to the measure from General Government: three of
# the category's Census functions, read item by item.
fixture_core <- function() {
  dplyr::bind_rows(lapply(0:3, .nss_function_amounts, years = 2020,
                          category = "General Government",
                          functions = c("23", "29", "31")))
}

test_that("the item-level read of a category agrees with the category's own amount", {
  skip_if_no_corpus()
  obs <- fixture_obs()
  whole <- dplyr::bind_rows(lapply(0:3, .nss_function_amounts, years = 2020,
                                   category = "General Government"))
  gg <- obs[obs$measure == "exp_general_government", ]
  at <- match(gg$unit_id, whole$canonical_govid)
  expect_false(anyNA(at))
  expect_equal(whole$value[at], gg$value, tolerance = 1e-9)
})

test_that("exp_common_functions is nine categories whole and three functions of general government", {
  skip_if_no_corpus()
  obs <- fixture_obs()
  common <- obs[obs$measure == "exp_common_functions", ]
  expect_gt(nrow(common), 0L)
  expect_false(anyDuplicated(common[c("unit_id", "period")]) > 0L)
  nine <- obs[obs$measure %in% setdiff(common_ids, "exp_general_government"), ]
  core <- fixture_core()
  parts <- c(tapply(nine$value, nine$unit_id, sum))
  add <- stats::setNames(core$value, core$canonical_govid)
  # A government with no fiscal year end has no rows in the export at all.
  add <- add[names(add) %in% obs$unit_id]
  ids <- union(names(parts), names(add))
  want <- vapply(ids, function(i) sum(parts[i], add[i], na.rm = TRUE), numeric(1))
  got <- stats::setNames(common$value, common$unit_id)
  expect_setequal(names(got), ids)
  expect_equal(unname(got[ids]), unname(want), tolerance = 1e-9)
})

test_that("exp_common_functions leaves out the unallocable part of general government", {
  skip_if_no_corpus()
  obs <- fixture_obs()
  b <- obs[obs$unit_id == "252025128108", ]
  ten <- sum(b$value[b$measure %in% common_ids])
  common <- b$value[b$measure == "exp_common_functions"]
  core <- fixture_core()
  left_out <- b$value[b$measure == "exp_general_government"] -
    core$value[core$canonical_govid == "252025128108"]
  expect_gt(left_out, 0)
  expect_equal(ten - common, left_out, tolerance = 1e-9)
})

test_that("exp_common_functions takes the weakest class and every flag of the items it counts", {
  skip_if_no_corpus()
  obs <- fixture_obs()
  b <- obs[obs$unit_id == "252025128108", ]
  nine <- b[b$measure %in% setdiff(common_ids, "exp_general_government"), ]
  core <- fixture_core()
  flags <- unlist(strsplit(c(nine$status_native,
                             core$flags[core$canonical_govid == "252025128108"]),
                           ";", fixed = TRUE))
  common <- b[b$measure == "exp_common_functions", ]
  expect_equal(common$status_native, .nss_flag_native(flags))
  expect_equal(common$evidence_class, .nss_flag_class(flags))
})

test_that("the catalog describes exp_common_functions by its ten categories", {
  skip_if_no_corpus()
  m <- cog_nss_measures(fixture_obs())
  row <- m[m$measure == "exp_common_functions", ]
  expect_equal(nrow(row), 1L)
  expect_equal(row$label, "Common-functions expenditure")
  expect_equal(row$combine, "sum")
  for (category in .nss_common_function_categories) {
    expect_match(row$description, category, fixed = TRUE)
  }
  expect_match(row$description, "reports", fixed = TRUE)
  expect_match(row$description, "Other and Unallocable", fixed = TRUE)
})

test_that("exp_excl_education does not count the common-functions sum twice", {
  skip_if_no_corpus()
  obs <- fixture_obs()
  b <- obs[obs$unit_id == "252025128108", ]
  cats <- b[!b$measure %in% c("exp_education", "exp_excl_education",
                              "exp_common_functions"), ]
  expect_equal(sum(cats$value),
               b$value[b$measure == "exp_education"] +
                 b$value[b$measure == "exp_excl_education"], tolerance = 1e-9)
})

test_that("no population is exported", {
  skip_if_no_corpus()
  obs <- fixture_obs()
  expect_false(any(grepl("pop", obs$measure)))
  expect_false(any(grepl("pop", cog_nss_measures(obs)$measure)))
})

test_that("the measure catalog covers the observations and sums over governments", {
  skip_if_no_corpus()
  obs <- fixture_obs()
  m <- cog_nss_measures(obs)
  expect_s3_class(m, "tbl_df")
  expect_named(m, c("measure", "label", "unit", "universe", "description",
                    "combine", "describes", "weight_bases"))
  expect_setequal(m$measure, unique(obs$measure))
  expect_true(all(m$combine == "sum"))
  expect_true(all(m$describes == "government"))
  expect_true(all(m$unit == "USD"))
})

test_that("a measure with no catalog category is named in the error", {
  expect_error(cog_nss_measures(tibble::tibble(measure = "exp_not_a_category")),
               "exp_not_a_category", class = "uscogdata_nss_unknown_measure")
})

test_that("the release ID is the date, with .1, .2 and so on added until the folder is free", {
  root <- withr::local_tempdir()
  day <- as.Date("2026-12-02")
  taken <- function(id) {
    dir.create(file.path(root, "uscogdata", paste0("uscogdata-", id)),
               recursive = TRUE)
  }
  expect_equal(.nss_release_id(root, id = "", today = day), "2026.12.02")
  taken("2026.12.02")
  expect_equal(.nss_release_id(root, id = "", today = day), "2026.12.02.1")
  taken("2026.12.02.1")
  expect_equal(.nss_release_id(root, id = "", today = day), "2026.12.02.2")
  # another day, and another component, are unaffected
  expect_equal(.nss_release_id(root, id = "", today = as.Date("2026-12-03")),
               "2026.12.03")
  expect_equal(.nss_release_id(root, "other", id = "", today = day),
               "2026.12.02")
})

test_that("an explicit release ID is used as given, even when it is taken", {
  root <- withr::local_tempdir()
  dir.create(file.path(root, "uscogdata", "uscogdata-2026.12.02"),
             recursive = TRUE)
  expect_equal(.nss_release_id(root, id = "2026.12.02"), "2026.12.02")
  expect_equal(.nss_release_id(root, id = "2026.12.02.1"), "2026.12.02.1")
})

test_that("the measure descriptions say primary (own-service), never direct", {
  mea <- cog_nss_measures(fixture_obs())
  expect_true(all(grepl("Primary (own-service) expenditure", mea$description,
                        fixed = TRUE)))
  expect_false(any(grepl("direct", mea$description, ignore.case = TRUE)))
  expect_true(all(grepl("payments to other governments", mea$description,
                        fixed = TRUE)))
})

test_that("the export stops when the corpus lacks a common-function category (#102)", {
  skip_if_no_corpus()
  known <- cog_categories()
  local_mocked_bindings(
    cog_categories = function(...) known[!known$category %in% "Libraries", ]
  )
  expect_error(cog_nss_observations(2020, types = 0), "Libraries",
               class = "uscogdata_nss_unknown_category")
})

test_that("a government that reports none of a common function is still exported (#102)", {
  skip_if_no_corpus()
  # Not reporting a category the corpus defines is a missing row, not an unknown name.
  obs <- fixture_obs()
  common <- unique(obs$unit_id[obs$measure == "exp_common_functions"])
  libraries <- unique(obs$unit_id[obs$measure == "exp_libraries"])
  expect_gt(length(setdiff(common, libraries)), 0L)
})
