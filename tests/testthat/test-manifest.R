# tests/testthat/test-manifest.R
#
# Tests for the guards on .fetch_or_cache_manifest() and cog_open() that
# protect users from silent failures when USCOGDATA_URL is misconfigured
# or returns non-JSON content.

test_that("cog_open aborts with actionable error when URL contains the sentinel", {
  uscogdata:::cog_close()
  on.exit(uscogdata:::cog_close(), add = TRUE)

  # No longer the package default (that is the public HF corpus). This is a
  # user who copied a config template and did not finish editing it.
  sentinel_url <- "https://cloud.civilytics.org/s/REPLACE_WITH_SHARE_TOKEN/download/"
  withr::with_envvar(c(USCOGDATA_URL = sentinel_url), {
    expect_error(
      uscogdata:::cog_open(),
      class = "uscogdata_url_not_configured"
    )
  })
})

test_that("placeholder guard fires for any URL containing the sentinel token", {
  uscogdata:::cog_close()
  on.exit(uscogdata:::cog_close(), add = TRUE)

  # Sentinel detection should be substring-based — covers any host that still
  # has REPLACE_WITH_SHARE_TOKEN baked in (default or partial user edit).
  withr::with_envvar(c(USCOGDATA_URL = "https://other.example/s/REPLACE_WITH_SHARE_TOKEN/x/"), {
    expect_error(
      uscogdata:::cog_open(),
      class = "uscogdata_url_not_configured"
    )
  })
})

test_that("placeholder guard error names both env var and option as remediation", {
  uscogdata:::cog_close()
  on.exit(uscogdata:::cog_close(), add = TRUE)

  # No longer the package default (that is the public HF corpus). This is a
  # user who copied a config template and did not finish editing it.
  sentinel_url <- "https://cloud.civilytics.org/s/REPLACE_WITH_SHARE_TOKEN/download/"
  withr::with_envvar(c(USCOGDATA_URL = sentinel_url), {
    msg <- tryCatch(uscogdata:::cog_open(), error = conditionMessage)
    expect_match(msg, "USCOGDATA_URL", fixed = TRUE)
    expect_match(msg, "uscogdata.url", fixed = TRUE)
  })
})

test_that("local manifest containing HTML produces uscogdata_invalid_manifest, not raw parse error", {
  uscogdata:::cog_close()
  on.exit(uscogdata:::cog_close(), add = TRUE)

  tmp <- withr::local_tempdir()
  writeLines(
    c("<html>", "  <head><title>Welcome to our server</title></head>", "</html>"),
    file.path(tmp, "manifest.json")
  )

  withr::with_envvar(c(USCOGDATA_URL = paste0(tmp, "/")), {
    err <- expect_error(
      uscogdata:::cog_open(),
      class = "uscogdata_invalid_manifest"
    )
    expect_match(conditionMessage(err), "manifest", ignore.case = TRUE)
  })
})

test_that("remote manifest fetch does not poison cache when response is HTML", {
  uscogdata:::cog_close()
  on.exit(uscogdata:::cog_close(), add = TRUE)

  tmp_cache <- withr::local_tempdir()
  cache_path <- .manifest_cache_path(
    "https://invalid.localhost.uscogdata.test/", tmp_cache)

  # Pretend the cache already exists with stale-but-fresh-by-mtime HTML
  # (simulating a previous poisoned write from the old behavior). When the
  # fetcher sees invalid JSON in the cache, it must refetch rather than
  # silently returning a parse error to the caller.
  writeLines("<html>poisoned</html>", cache_path)
  Sys.setFileTime(cache_path, Sys.time())  # ensure within TTL

  # We don't have a live HTTP fixture here, so the refetch will fail at the
  # network layer — but the failure should NOT be a jsonlite parse error on
  # the cached HTML; it should be a network-level httr2 error. The cache
  # file itself must remain untouched (no atomic-write half-states).
  withr::with_envvar(
    c(
      USCOGDATA_URL = "https://invalid.localhost.uscogdata.test/",
      USCOGDATA_CACHE_DIR = tmp_cache
    ),
    {
      err <- tryCatch(uscogdata:::cog_open(), error = identity)
      expect_s3_class(err, "error")
      # Must not be a JSON lexical error on HTML.
      expect_false(grepl("lexical error", conditionMessage(err), fixed = TRUE))
    }
  )

  # Atomic write contract: no stray tmp files left behind in cache_dir.
  expect_length(
    list.files(tmp_cache, pattern = "\\.tmp"),
    0L
  )
})

test_that("cog_manifest returns the active session's parsed manifest", {
  with_fixture_corpus({
    m <- cog_manifest()
    expect_type(m, "list")
    expect_true(m$schema_version >= 4L)
    yrs <- vapply(m$files$long_partitions, function(p) as.integer(p$year),
                  integer(1))
    expect_setequal(yrs, c(2011L, 2012L, 2019L, 2020L))
  })
})

test_that(".validate_schema accepts schema_version 4 through 8, rejects others", {
  expect_silent(uscogdata:::.validate_schema(list(schema_version = 4L)))
  expect_silent(uscogdata:::.validate_schema(list(schema_version = 5L)))
  # v6 = FIPS geography harmonization (2026-07-22): _code -> _asof rename +
  # cog_legacy_* columns (26 -> 28 cols). This package references none of the
  # renamed columns and its geography comes from the xwalk, so v6 is accepted
  # without behavioural change -- see .validate_schema()'s note.
  expect_silent(uscogdata:::.validate_schema(list(schema_version = 6L)))
  # v7 = `data_year` APPENDED as column 29 (cog_pipeline #80, 2026-08-03), the
  # most recent fiscal year contributing to a collapsed key. Appended, never
  # inserted: canonical_govid stays at position 26, so nothing this package
  # reads shifts. Verified against the real v7 corpus before widening the
  # allow-list -- cog_spending()/cog_balances() return correctly for FY2024 AND
  # for FY2012, so the new column is inert here.
  expect_silent(uscogdata:::.validate_schema(list(schema_version = 7L)))
  # v8 = `gov_imputed` appended as column 30 (#115). The next test reads a
  # corpus that has the column.
  expect_silent(uscogdata:::.validate_schema(list(schema_version = 8L)))
  expect_error(
    uscogdata:::.validate_schema(list(schema_version = 3L)),
    "schema_version"
  )
  # The upper bound still has to be ENFORCED, not just moved. Without this the
  # test would no longer prove that an unknown future schema is refused, and a
  # v9 corpus with a genuinely breaking change would sail through.
  expect_error(
    uscogdata:::.validate_schema(list(schema_version = 9L)),
    "schema_version"
  )
})

test_that("a schema 8 corpus opens and gives the same results as schema 7 (#115)", {
  skip_if_no_corpus()
  ids <- c("121011212191", "130000226087")
  years <- c(2011L, 2012L, 2019L, 2020L)
  results <- function() {
    list(
      spending = cog_spending(ids, years, adjust_to_year = 2020L, per_capita = TRUE),
      raw      = cog_spending(ids, years, basis = "raw"),
      revenue  = cog_revenue(ids, years, complete = TRUE),
      balances = cog_balances(ids, years),
      rollup   = cog_geographic_rollup(list(county = ids[1], state = ids[2]), "Police", years),
      periods  = cog_fiscal_periods(ids, years)
    )
  }
  # Only the manifest's own version may differ between the two corpora.
  drop_version <- function(r) {
    prov <- attr(r, "provenance")
    prov$manifest$schema_version <- NULL
    attr(r, "provenance") <- prov
    r
  }

  before <- with_fixture_corpus(results())
  after <- with_schema_8_corpus({
    con <- cog_open()
    expect_equal(as.integer(cog_manifest()$schema_version), 8L)
    # The column is really there, so the comparison below is not vacuous.
    flags <- DBI::dbGetQuery(con, "SELECT year, count(gov_imputed) AS n,
                                   count(DISTINCT gov_imputed) AS v
                                   FROM long GROUP BY year ORDER BY year")
    expect_equal(flags$n > 0, c(TRUE, FALSE, FALSE, FALSE))
    expect_equal(as.integer(flags$v[1]), 2L)
    results()
  })

  expect_true(all(vapply(before, nrow, integer(1)) > 0L))
  expect_equal(lapply(after, drop_version), lapply(before, drop_version))
})

test_that("cog_open succeeds against a doctored schema_version 4 corpus (dual-accept)", {
  skip_if_no_corpus()
  with_doctored_schema_version(4L, {
    con <- cog_open()
    expect_true(DBI::dbIsValid(con))
    expect_equal(as.integer(cog_manifest()$schema_version), 4L)

    # Core (pre-Phase-R2) views must still register on a v4 corpus.
    views <- DBI::dbGetQuery(con,
      "SELECT table_name FROM information_schema.tables
       WHERE table_schema = 'main' AND table_type = 'VIEW'"
    )$table_name
    expect_true(all(c("spending_annotated", "revenue_annotated") %in% views))

    # Schema-v5-only harmonization views must NOT register on a v4 corpus:
    # their parquet sources don't exist there and DuckDB's read_parquet()
    # errors eagerly at CREATE VIEW time for a missing file/glob, so
    # .register_views() gates these on manifest$schema_version >= 5.
    expect_false(any(c(
      "spending_long_harmonized", "spending_annotated_harmonized",
      "harmonization_recipes", "harmonization_map", "series_breaks_pq"
    ) %in% views))
  })
})

test_that("the recorded manifest hash is the hash of the served body (uscogdata#96)", {
  uscogdata:::cog_close()
  on.exit(uscogdata:::cog_close(), add = TRUE)

  # No trailing newline, as a served file may have none.
  served <- charToRaw('{"schema_version": 7, "built_at": "2026-01-01T00:00:00Z"}')
  local_mocked_bindings(
    req_perform = function(req, ...) httr2::response(status_code = 200L, body = served),
    .package = "httr2"
  )
  cache <- withr::local_tempdir()
  withr::local_envvar(USCOGDATA_MANIFEST_TTL_SECS = "0")

  m <- uscogdata:::.fetch_or_cache_manifest("https://corpus.test/", cache)
  expect_equal(m$schema_version, 7L)
  want <- digest::digest(served, algo = "sha256", serialize = FALSE)
  expect_equal(uscogdata:::.uscogdata_env$manifest_sha256, want)
  # The cache holds the served bytes exactly, so hashing it gives the same hash.
  cached <- .manifest_cache_path("https://corpus.test/", cache)
  expect_identical(readBin(cached, "raw", 1000L), served)
  expect_equal(digest::digest(cached, algo = "sha256", file = TRUE), want)

  # A fresh cache read records the same hash.
  assign("manifest_sha256", NULL, envir = uscogdata:::.uscogdata_env)
  withr::local_envvar(USCOGDATA_MANIFEST_TTL_SECS = "3600")
  uscogdata:::.fetch_or_cache_manifest("https://corpus.test/", cache)
  expect_equal(uscogdata:::.uscogdata_env$manifest_sha256, want)
})

test_that("a local corpus records the hash of its manifest file (uscogdata#96)", {
  skip_if_no_corpus()
  uscogdata:::cog_close()
  on.exit(uscogdata:::cog_close(), add = TRUE)
  path <- fixture_corpus_path()
  uscogdata:::.fetch_or_cache_manifest(path, withr::local_tempdir())
  expect_equal(uscogdata:::.uscogdata_env$manifest_sha256,
               digest::digest(file.path(path, "manifest.json"),
                              algo = "sha256", file = TRUE))
})

test_that("two corpora in one cache directory each get their own manifest", {
  local_mocked_bindings(
    req_perform = function(req, ...) httr2::response(
      status_code = 200L,
      body = charToRaw(sprintf('{"schema_version": 7, "from": "%s"}', req$url))),
    .package = "httr2"
  )
  withr::defer(cog_close())
  cache <- withr::local_tempdir()
  .fetch_or_cache_manifest("https://a.test/", cache)
  # Within the cache's lifetime, so a shared file would answer for both.
  b <- .fetch_or_cache_manifest("https://b.test/", cache)
  expect_equal(b$from, "https://b.test/manifest.json")
})
