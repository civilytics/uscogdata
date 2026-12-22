test_that("cog_mirror copies manifest + metadata files", {
  skip_if_no_corpus()
  tmp <- tempfile("uscogmirror_"); dir.create(tmp)
  on.exit(unlink(tmp, recursive = TRUE))

  r <- cog_mirror(tmp, include = "metadata", progress = FALSE)
  expect_s3_class(r, "tbl_df")
  expect_true(file.exists(file.path(tmp, "manifest.json")))
  expect_true(file.exists(file.path(tmp, "data/canonical_fips_xwalk.parquet")))
  expect_true(file.exists(file.path(tmp, "data/summary_categories.parquet")))
  expect_true(all(r$status == "downloaded"))
  expect_true(all(c("path", "sha256", "size_bytes", "status") %in% names(r)))
})

test_that("cog_mirror is idempotent when SHA matches (status = 'cached')", {
  skip_if_no_corpus()
  tmp <- tempfile("uscogmirror_"); dir.create(tmp)
  on.exit(unlink(tmp, recursive = TRUE))

  cog_mirror(tmp, include = "metadata", progress = FALSE)
  r2 <- cog_mirror(tmp, include = "metadata", progress = FALSE)
  expect_true(all(r2$status == "cached"))
})

test_that("cog_mirror overwrite = TRUE re-copies even when SHA matches", {
  skip_if_no_corpus()
  tmp <- tempfile("uscogmirror_"); dir.create(tmp)
  on.exit(unlink(tmp, recursive = TRUE))

  cog_mirror(tmp, include = "metadata", progress = FALSE)
  r3 <- cog_mirror(tmp, include = "metadata", progress = FALSE, overwrite = TRUE)
  expect_true(all(r3$status == "downloaded"))
})

test_that("cog_mirror verifies sha256 against manifest", {
  skip_if_no_corpus()
  tmp <- tempfile("uscogmirror_"); dir.create(tmp)
  on.exit(unlink(tmp, recursive = TRUE))

  r <- cog_mirror(tmp, include = "metadata", progress = FALSE)
  for (i in seq_len(nrow(r))) {
    got <- digest::digest(file.path(tmp, r$path[i]),
                          algo = "sha256", file = TRUE)
    expect_equal(got, r$sha256[i])
  }
})

test_that("cog_mirror reads back via a fresh session against the mirror", {
  skip_if_no_corpus()
  tmp <- tempfile("uscogmirror_"); dir.create(tmp)
  on.exit(unlink(tmp, recursive = TRUE))

  cog_mirror(tmp, include = c("long", "metadata"), progress = FALSE)

  # Re-open against the local mirror and run a query.
  old_url <- getOption("uscogdata.url")
  on.exit({
    cog_close()
    options(uscogdata.url = old_url)
  }, add = TRUE)
  cog_close()
  options(uscogdata.url = paste0(normalizePath(tmp), "/"))

  r <- cog_spending("121011212191", 2020L, "Corrections")
  expect_gt(nrow(r), 0L)
  expect_equal(unique(r$canonical_govid), "121011212191")
})

test_that("cog_mirror(include = 'docs') copies the fixture's four docs (#73)", {
  skip_if_no_corpus()
  tmp <- tempfile("uscogmirror_"); dir.create(tmp)
  on.exit(unlink(tmp, recursive = TRUE))

  cog_mirror(tmp, include = "docs", progress = FALSE)
  for (doc in c("README.md", "data_dictionary.md",
                "series_breaks.md", "reader-specification.md")) {
    expect_true(file.exists(file.path(tmp, "docs", doc)), info = doc)
  }
})

# Copy the fixture to a temp dir and damage one metadata file after its sha256
# was recorded, as a truncated upload would. Returns the corpus path.
local_damaged_corpus <- function(file, env = parent.frame()) {
  tmp <- withr::local_tempdir(.local_envir = env)
  file.copy(list.files(fixture_corpus_path(), full.names = TRUE), tmp,
            recursive = TRUE)
  path <- file.path(tmp, "data", file)
  writeBin(utils::head(readBin(path, "raw", file.info(path)$size), 100L), path)
  paste0(tmp, "/")
}

test_that("cog_mirror stops, naming the file, when a copy does not match its sha256 (#83, #91)", {
  skip_if_no_corpus()
  # lineage_events backs no view, so the session opens on the damaged corpus.
  corpus <- local_damaged_corpus("lineage_events.parquet")
  dest <- withr::local_tempdir()
  withr::local_envvar(USCOGDATA_URL = corpus)
  uscogdata:::cog_close()
  withr::defer(uscogdata:::cog_close())

  expect_error(cog_mirror(dest, include = "metadata", progress = FALSE),
               "lineage_events.parquet", class = "uscogdata_mirror_failed")
  expect_false(file.exists(file.path(dest, "data", "lineage_events.parquet")))
  expect_length(list.files(dest, pattern = "\\.tmp\\.", recursive = TRUE), 0L)
})

test_that("a failed download leaves the verified copy already in the mirror (#83)", {
  dest <- withr::local_tempfile()
  writeLines("the good copy", dest)
  sha <- digest::digest(dest, algo = "sha256", file = TRUE)
  local_mocked_bindings(.fetch_to_file = function(src, dest) {
    writeLines("<html>proxy error</html>", dest)
  })

  expect_error(
    .mirror_one_file("https://example.org/a.parquet", dest, sha,
                     is_local = FALSE, overwrite = TRUE),
    "sha256", class = "uscogdata_mirror_failed"
  )
  expect_equal(readLines(dest), "the good copy")
})

test_that("a refresh that fails partway leaves no manifest, so the mix of builds cannot be read", {
  skip_if_no_corpus()
  dest <- withr::local_tempdir()
  cog_mirror(dest, include = "metadata", progress = FALSE)
  manifest <- file.path(dest, "manifest.json")

  corpus <- local_damaged_corpus("lineage_events.parquet")
  m <- jsonlite::fromJSON(file.path(corpus, "manifest.json"), simplifyVector = FALSE)
  m$built_at <- "2099-01-01T00:00:00Z"
  writeLines(jsonlite::toJSON(m, auto_unbox = TRUE, null = "null"),
             file.path(corpus, "manifest.json"))
  unlink(file.path(dest, "data", "lineage_events.parquet"))
  withr::local_envvar(USCOGDATA_URL = corpus)
  uscogdata:::cog_close()
  withr::defer(uscogdata:::cog_close())
  expect_error(cog_mirror(dest, include = "metadata", progress = FALSE),
               class = "uscogdata_mirror_failed")
  expect_false(file.exists(manifest))
})

test_that("a failed copy of the same build keeps the mirror readable", {
  skip_if_no_corpus()
  dest <- withr::local_tempdir()
  cog_mirror(dest, include = "metadata", progress = FALSE)
  local_mocked_bindings(.copy_to_file = function(src, dest) stop("disk full"))
  expect_error(
    cog_mirror(dest, include = "metadata", progress = FALSE, overwrite = TRUE),
    "disk full", class = "uscogdata_mirror_failed")
  expect_true(file.exists(file.path(dest, "manifest.json")))
})

test_that("a reference doc that cannot be copied is named, and the old copy is kept", {
  skip_if_no_corpus()
  dest <- withr::local_tempdir()
  cog_mirror(dest, include = "docs", progress = FALSE)
  before <- readLines(file.path(dest, "docs", "README.md"))
  partial_write <- function(src, dest) {
    writeLines("half a file", dest)
    stop("disk full")
  }
  local_mocked_bindings(.copy_to_file = partial_write)
  w <- expect_warning(cog_mirror(dest, include = "docs", progress = FALSE),
                      class = "uscogdata_mirror_docs_incomplete")
  expect_match(conditionMessage(w), "README.md: disk full", fixed = TRUE)
  expect_identical(readLines(file.path(dest, "docs", "README.md")), before)
})
