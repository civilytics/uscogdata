# tests/testthat/helper-fixture.R

# Returns the path to the bundled fixture corpus (trailing slash for DuckDB globs).
fixture_corpus_path <- function() {
  p <- system.file("extdata/fixture_corpus", package = "uscogdata")
  if (nzchar(p)) paste0(p, "/") else ""
}

# Path to a file in the SOURCE tree (README.md, man/*.Rd, vignettes/*.Rmd),
# or "" when it isn't there.
#
# Tests that assert on documentation content have to read the sources, and the
# sources only exist when the suite runs from a checkout. Under R CMD check the
# suite runs from the INSTALLED package, where man/ and vignettes/ are not
# shipped and `../../README.md` does not resolve -- so those tests must skip
# rather than error. CI runs testthat::test_local() from the checkout BEFORE
# rcmdcheck, so the assertions are still enforced on every push; this only
# stops them from failing a context that structurally cannot satisfy them.
source_tree_path <- function(...) {
  p <- testthat::test_path("..", "..", ...)
  if (file.exists(p)) p else ""
}

# Skip unless every named source file is present (see source_tree_path()).
skip_if_no_source_tree <- function(...) {
  paths <- vapply(list(...), function(rel) do.call(source_tree_path, as.list(rel)),
                  character(1))
  missing <- vapply(paths, function(p) !nzchar(p), logical(1))
  testthat::skip_if(
    any(missing),
    "package source tree not available (running against the installed package)"
  )
  invisible(paths)
}

# Skip a test if no corpus is reachable (bundled fixture or explicit remote URL).
skip_if_no_corpus <- function() {
  p <- fixture_corpus_path()
  has_fixture <- nzchar(p) && file.exists(sub("/$", "/manifest.json", p))
  has_remote  <- nzchar(Sys.getenv("USCOGDATA_FIXTURE_URL", ""))
  testthat::skip_if(!has_fixture && !has_remote, "No fixture corpus available")
}

# Run a block against the fixture corpus with a clean session.
# Restores the previous URL and closes the DuckDB connection when done.
with_fixture_corpus <- function(code) {
  old_url <- Sys.getenv("USCOGDATA_URL", unset = NA)
  uscogdata:::cog_close()
  Sys.setenv(USCOGDATA_URL = fixture_corpus_path())
  on.exit({
    uscogdata:::cog_close()
    if (is.na(old_url)) Sys.unsetenv("USCOGDATA_URL") else Sys.setenv(USCOGDATA_URL = old_url)
  }, add = TRUE)
  force(code)
}

# Copy the bundled fixture to a temp dir with manifest.json's schema_version
# patched to `version`, then run `code` against it with a clean session
# (mirrors with_fixture_corpus()). Used to exercise the v4/v5 dual-accept
# path without a second physical fixture tree: a real v4 corpus has no
# harmonization_map/harmonization_recipes/series_breaks parquet files, but
# .register_views() only *reads* those when schema_version >= 5 (see
# R/views.R), so a doctored copy of the (v5) bundled fixture with the
# manifest's schema_version knocked down to 4 is a faithful stand-in.
with_doctored_schema_version <- function(version, code) {
  src <- fixture_corpus_path()
  tmp <- withr::local_tempdir(.local_envir = parent.frame())
  file.copy(list.files(src, full.names = TRUE), tmp, recursive = TRUE)

  manifest_path <- file.path(tmp, "manifest.json")
  m <- jsonlite::fromJSON(manifest_path, simplifyVector = FALSE)
  m$schema_version <- as.integer(version)
  writeLines(
    jsonlite::toJSON(m, auto_unbox = TRUE, pretty = TRUE, null = "null"),
    manifest_path
  )

  old_url <- Sys.getenv("USCOGDATA_URL", unset = NA)
  uscogdata:::cog_close()
  Sys.setenv(USCOGDATA_URL = paste0(tmp, "/"))
  on.exit({
    uscogdata:::cog_close()
    if (is.na(old_url)) Sys.unsetenv("USCOGDATA_URL") else Sys.setenv(USCOGDATA_URL = old_url)
  }, add = TRUE)
  force(code)
}

# Copy the bundled fixture to a temp dir as a schema 8 corpus: `gov_imputed`
# added as the last column of every long partition, then run `code` against it.
# As in the pipeline, the flag is 0 or 1 for FY2002-FY2011 and NULL in every
# other year. Which governments are 1 is made up.
with_schema_8_corpus <- function(code) {
  tmp <- withr::local_tempdir()
  file.copy(list.files(fixture_corpus_path(), full.names = TRUE), tmp, recursive = TRUE)
  lit <- uscogdata:::.sql_lit_chr
  con <- DBI::dbConnect(duckdb::duckdb())
  for (part in list.files(file.path(tmp, "data", "long"), "[.]parquet$",
                          recursive = TRUE, full.names = TRUE)) {
    year <- as.integer(sub(".*year=([0-9]{4}).*", "\\1", part))
    flag <- if (year %in% 2002:2011) "(type = 0)::INTEGER" else "NULL::INTEGER"
    DBI::dbExecute(con, sprintf(
      "COPY (SELECT *, %s AS gov_imputed
             FROM read_parquet(%s, hive_partitioning = false))
       TO %s (FORMAT PARQUET)",
      flag, lit(part), lit(paste0(part, ".new"))))
    file.rename(paste0(part, ".new"), part)
  }
  DBI::dbDisconnect(con, shutdown = TRUE)

  manifest_path <- file.path(tmp, "manifest.json")
  m <- jsonlite::fromJSON(manifest_path, simplifyVector = FALSE)
  m$schema_version <- 8L
  writeLines(jsonlite::toJSON(m, auto_unbox = TRUE, null = "null"), manifest_path)

  withr::local_envvar(USCOGDATA_URL = paste0(tmp, "/"))
  uscogdata:::cog_close()
  on.exit(uscogdata:::cog_close(), add = TRUE)
  force(code)
}

# Copy the bundled fixture to a temp dir with representation.parquet and
# code_set.parquet removed (and dropped from the manifest's metadata list),
# then run `code` against it. Models a corpus published BEFORE sparsification:
# schema_version is left alone deliberately, because it was never bumped for
# that change -- the pre-sparsification fixture this package shipped until
# 2026-07-30 was schema v6 and carried neither table. Presence in the manifest
# is therefore the only honest signal, and this helper is what proves the
# package keys off it rather than off the version number.
with_corpus_missing_representation <- function(code) {
  src <- fixture_corpus_path()
  tmp <- withr::local_tempdir(.local_envir = parent.frame())
  file.copy(list.files(src, full.names = TRUE), tmp, recursive = TRUE)

  dropped <- c("representation.parquet", "code_set.parquet")
  file.remove(file.path(tmp, "data", dropped))

  manifest_path <- file.path(tmp, "manifest.json")
  m <- jsonlite::fromJSON(manifest_path, simplifyVector = FALSE)
  m$files$metadata <- Filter(
    function(f) !basename(f$path) %in% dropped, m$files$metadata
  )
  writeLines(
    jsonlite::toJSON(m, auto_unbox = TRUE, pretty = TRUE, null = "null"),
    manifest_path
  )

  old_url <- Sys.getenv("USCOGDATA_URL", unset = NA)
  uscogdata:::cog_close()
  Sys.setenv(USCOGDATA_URL = paste0(tmp, "/"))
  on.exit({
    uscogdata:::cog_close()
    if (is.na(old_url)) Sys.unsetenv("USCOGDATA_URL") else Sys.setenv(USCOGDATA_URL = old_url)
  }, add = TRUE)
  force(code)
}

# Copy the bundled fixture to a temp dir with summary_categories.parquet
# rewritten to drop every M/L (intergovernmental) row, then run `code`
# against it with a clean session (mirrors with_fixture_corpus()/
# with_doctored_schema_version()). Models a real pre-cog_pipeline-PR#59
# corpus: the 66 M/L category rows shipped with NO schema_version bump (see
# C2 in the expenditure-concept review), so schema_version is left
# untouched here -- only the category data itself is rolled back.
with_corpus_missing_ig_categories <- function(code) {
  src <- fixture_corpus_path()
  tmp <- withr::local_tempdir(.local_envir = parent.frame())
  file.copy(list.files(src, full.names = TRUE), tmp, recursive = TRUE)

  cats_path <- file.path(tmp, "data", "summary_categories.parquet")
  filtered_path <- file.path(tmp, "data", "summary_categories_filtered.parquet")
  write_con <- DBI::dbConnect(duckdb::duckdb())
  on.exit(DBI::dbDisconnect(write_con, shutdown = TRUE), add = TRUE)
  DBI::dbExecute(write_con, sprintf(
    "COPY (SELECT * FROM read_parquet(%s) WHERE LEFT(item_code, 1) NOT IN ('M', 'L'))
     TO %s (FORMAT PARQUET)",
    uscogdata:::.sql_lit_chr(cats_path), uscogdata:::.sql_lit_chr(filtered_path)
  ))
  file.remove(cats_path)
  file.rename(filtered_path, cats_path)

  old_url <- Sys.getenv("USCOGDATA_URL", unset = NA)
  uscogdata:::cog_close()
  Sys.setenv(USCOGDATA_URL = paste0(tmp, "/"))
  on.exit({
    uscogdata:::cog_close()
    if (is.na(old_url)) Sys.unsetenv("USCOGDATA_URL") else Sys.setenv(USCOGDATA_URL = old_url)
  }, add = TRUE)
  force(code)
}

# Copy the bundled fixture to a temp dir with summary_categories.parquet
# rewritten to DROP the balance_subtype column, then run `code` against it.
# Models a corpus published before cog_pipeline #76/#77. schema_version is
# left untouched deliberately: that change shipped without a version bump, so
# column presence is the only honest signal -- this helper is what proves the
# package keys off it. Mirrors with_corpus_missing_ig_categories().
with_corpus_missing_balance_subtype <- function(code) {
  src <- fixture_corpus_path()
  tmp <- withr::local_tempdir(.local_envir = parent.frame())
  file.copy(list.files(src, full.names = TRUE), tmp, recursive = TRUE)

  cats_path <- file.path(tmp, "data", "summary_categories.parquet")
  filtered_path <- file.path(tmp, "data", "summary_categories_filtered.parquet")
  write_con <- DBI::dbConnect(duckdb::duckdb())
  on.exit(DBI::dbDisconnect(write_con, shutdown = TRUE), add = TRUE)
  DBI::dbExecute(write_con, sprintf(
    "COPY (SELECT * EXCLUDE (balance_subtype) FROM read_parquet(%s))
     TO %s (FORMAT PARQUET)",
    uscogdata:::.sql_lit_chr(cats_path), uscogdata:::.sql_lit_chr(filtered_path)
  ))
  file.remove(cats_path)
  file.rename(filtered_path, cats_path)

  old_url <- Sys.getenv("USCOGDATA_URL", unset = NA)
  uscogdata:::cog_close()
  Sys.setenv(USCOGDATA_URL = paste0(tmp, "/"))
  on.exit({
    uscogdata:::cog_close()
    if (is.na(old_url)) Sys.unsetenv("USCOGDATA_URL") else Sys.setenv(USCOGDATA_URL = old_url)
  }, add = TRUE)
  force(code)
}

# Run `code` against a small corpus that has the two opt-in tables published
# from 2026-12-14 (#111). Built from the bundled fixture, which has neither:
#
#   * long: Broward County and the State of Georgia, survey years 2011, 2012,
#     2019 and 2020, plus 2020's rows again as survey year 2023. Survey year
#     2012 has no fiscal_year_end, as most of FY1993 has none.
#   * carry_forward: every 2023 row except code E04. Codes E62, E23 and W61
#     are carried forward whole; a quarter of T01 is from an earlier year; every
#     other row is fresh.
#   * fiscal_year_end_fill: Broward County's 2012 only.
#
# `tables = FALSE` leaves both tables out of the corpus and its manifest, as in
# a mirror made before that date.
with_estimate_tables_corpus <- function(code, tables = TRUE) {
  src <- fixture_corpus_path()
  tmp <- withr::local_tempdir(.local_envir = parent.frame())
  file.copy(list.files(src, full.names = TRUE), tmp, recursive = TRUE)
  lit <- uscogdata:::.sql_lit_chr
  part <- function(root, year) {
    file.path(root, "data", "long", paste0("year=", year), "part-0.parquet")
  }
  con <- DBI::dbConnect(duckdb::duckdb())
  copy <- function(select, to) {
    dir.create(dirname(to), recursive = TRUE, showWarnings = FALSE)
    DBI::dbExecute(con, sprintf("COPY (%s) TO %s (FORMAT PARQUET)", select, lit(to)))
  }
  years <- c(2011, 2012, 2019, 2020, 2023)
  for (y in years) {
    from <- part(src, if (y == 2023) 2020 else y)
    blank <- if (y == 2012) "REPLACE (NULL::INTEGER AS fiscal_year_end)" else ""
    copy(sprintf(
      "SELECT * %s FROM read_parquet(%s, hive_partitioning = false)
       WHERE canonical_govid IN ('121011212191', '130000226087')",
      blank, lit(from)), part(tmp, y))
  }
  added <- character(0)
  if (tables) {
    added <- c("carry_forward.parquet", "fiscal_year_end_fill.parquet")
    copy(sprintf(
      "SELECT canonical_govid, 2023 AS year, item_code,
              CASE WHEN item_code IN ('E62', 'E23', 'W61') THEN 2022 ELSE 2023 END AS latest_data_year,
              CASE WHEN item_code IN ('E62', 'E23', 'W61', 'T01') THEN 2022 ELSE 2023 END AS earliest_data_year,
              item_code IN ('E62', 'E23', 'W61') AS carried_forward,
              CASE WHEN item_code IN ('E62', 'E23', 'W61') THEN amt
                   WHEN item_code = 'T01' THEN amt * 0.25 ELSE 0 END::DOUBLE AS amt_earlier_years
       FROM read_parquet(%s) WHERE item_code <> 'E04'", lit(part(tmp, 2023))),
      file.path(tmp, "data", added[1]))
    copy("SELECT '121011212191' AS canonical_govid, 2012 AS year,
                 930 AS fiscal_year_end, 'adjacent_years_agree' AS fill_rule,
                 2011 AS from_year_before, 2019 AS from_year_after",
         file.path(tmp, "data", added[2]))
  }
  DBI::dbDisconnect(con, shutdown = TRUE)

  manifest_path <- file.path(tmp, "manifest.json")
  m <- jsonlite::fromJSON(manifest_path, simplifyVector = FALSE)
  m$files$long_partitions <- lapply(years, function(y) {
    list(path = sprintf("data/long/year=%d/part-0.parquet", y))
  })
  m$files$metadata <- c(m$files$metadata, lapply(added, function(f) {
    list(path = paste0("data/", f))
  }))
  writeLines(jsonlite::toJSON(m, auto_unbox = TRUE, null = "null"), manifest_path)

  withr::local_envvar(USCOGDATA_URL = paste0(tmp, "/"))
  uscogdata:::cog_close()
  on.exit(uscogdata:::cog_close(), add = TRUE)
  force(code)
}
