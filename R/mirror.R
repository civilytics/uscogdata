# R/mirror.R

#' Mirror the published corpus to a local directory
#'
#' Downloads (or copies, for local-path fixture URLs) every file listed in
#' the session's `manifest.json` into `dest`, preserving the relative path
#' structure. Files already present with a matching SHA-256 hash are
#' skipped unless `overwrite = TRUE`. Every file listed in the manifest is
#' checked against its SHA-256 before it is moved into place: a truncated or
#' altered file stops the mirror with an error of class
#' `uscogdata_mirror_failed` that names it. The published corpus records a
#' SHA-256 for every data file; a file listed without one is copied unchecked.
#' The reference docs are not in the manifest, so they are not checked, and one
#' that cannot be copied gives a warning that names it. When a refresh to a
#' newer corpus stops partway, the mirror has no `manifest.json` and cannot be
#' opened until `cog_mirror()` finishes. The resulting directory can be
#' pointed at via `options(uscogdata.url = paste0(dest, "/"))` for offline
#' analysis.
#'
#' @param dest Destination directory. Created if missing.
#' @param include Subset of `c("long", "metadata", "docs")` controlling
#'   which manifest sections to mirror.
#' @param overwrite If `TRUE`, re-copy even when the local SHA matches.
#' @param progress If `TRUE`, show a cli progress bar.
#' @return Invisibly, a tibble of `(path, sha256, size_bytes, status)`
#'   rows where `status` is `"downloaded"` or `"cached"`.
#' @export
cog_mirror <- function(dest,
                       include = c("long", "metadata", "docs"),
                       overwrite = FALSE,
                       progress = interactive()) {
  if (!is.character(dest) || length(dest) != 1L) {
    cli::cli_abort("`dest` must be a length-1 character path.")
  }
  include <- match.arg(include, several.ok = TRUE)
  if (!dir.exists(dest)) dir.create(dest, recursive = TRUE)

  .ensure_session()
  url      <- .uscogdata_env$url
  manifest <- .uscogdata_env$manifest
  is_local <- .is_local_path(url)

  manifest_path <- file.path(dest, "manifest.json")
  .drop_other_manifest(manifest, manifest_path)

  entries <- .collect_mirror_entries(manifest, include)
  results <- vector("list", length(entries))
  pb <- if (isTRUE(progress)) {
    cli::cli_progress_bar("Mirroring", total = length(entries))
  } else NULL

  for (i in seq_along(entries)) {
    e <- entries[[i]]
    dest_path <- file.path(dest, e$path)
    .ensure_parent_dir(dest_path)
    status <- .mirror_one_file(
      src_url   = paste0(url, e$path),
      dest_path = dest_path,
      expected_sha = e$sha256,
      is_local  = is_local,
      overwrite = overwrite
    )
    results[[i]] <- tibble::tibble(
      path       = e$path,
      sha256     = e$sha256 %||% NA_character_,
      size_bytes = as.integer(file.info(dest_path)$size),
      status     = status
    )
    if (!is.null(pb)) cli::cli_progress_update()
  }
  .write_manifest_local(manifest, manifest_path)
  if ("docs" %in% include) {
    .mirror_docs(url, dest, is_local)
  }
  if (!is.null(pb)) cli::cli_progress_done()
  invisible(dplyr::bind_rows(results))
}

#' @noRd
.manifest_json <- function(manifest) {
  as.character(jsonlite::toJSON(manifest, auto_unbox = TRUE, pretty = TRUE))
}

#' @noRd
.write_manifest_local <- function(manifest, path) {
  writeLines(.manifest_json(manifest), path)
}

#' Remove a mirror's manifest when it describes another build.
#'
#' Files are replaced one at a time, so a refresh that stops partway leaves two
#' builds side by side. Without a manifest that mix cannot be opened. The
#' manifest of the same build stays: every file it lists is still that build's.
#' @noRd
.drop_other_manifest <- function(manifest, path) {
  if (!file.exists(path)) return(invisible(NULL))
  same <- identical(paste(readLines(path, warn = FALSE), collapse = "\n"),
                    .manifest_json(manifest))
  if (!same) unlink(path)
  invisible(NULL)
}

#' @noRd
.collect_mirror_entries <- function(manifest, include) {
  entries <- list()
  if ("long" %in% include && length(manifest$files$long_partitions) > 0L) {
    entries <- c(entries, manifest$files$long_partitions)
  }
  if ("metadata" %in% include && length(manifest$files$metadata) > 0L) {
    entries <- c(entries, manifest$files$metadata)
  }
  entries
}

#' @noRd
.ensure_parent_dir <- function(path) {
  d <- dirname(path)
  if (!dir.exists(d)) dir.create(d, recursive = TRUE)
}

#' Copy or download one manifest file into the mirror, checked by sha256.
#'
#' Aborts with class `uscogdata_mirror_failed` when the file cannot be fetched
#' or does not match the manifest. A file already at `dest_path` is replaced
#' only by a verified one.
#' @return `"cached"` or `"downloaded"`.
#' @noRd
.mirror_one_file <- function(src_url, dest_path, expected_sha,
                             is_local, overwrite) {
  if (!isTRUE(overwrite) && !is.null(expected_sha) &&
      .matches_sha256(dest_path, expected_sha)) {
    return("cached")
  }
  fetch <- if (isTRUE(is_local)) .copy_to_file else .fetch_to_file
  problem <- .fetch_verified(src_url, dest_path, expected_sha, fetch)
  if (!is.null(problem)) {
    cli::cli_abort(c(
      "Could not mirror {.file {src_url}}.",
      "x" = "{problem}.",
      "i" = "The mirror is incomplete. Run {.fn cog_mirror} again: files already verified are skipped."
    ), class = "uscogdata_mirror_failed")
  }
  "downloaded"
}

#' `.fetch_to_file()` for a corpus on disk.
#' @noRd
.copy_to_file <- function(src, dest) {
  if (!file.exists(src)) stop("source file missing", call. = FALSE)
  if (!isTRUE(file.copy(src, dest, overwrite = TRUE))) {
    stop("file.copy() failed", call. = FALSE)
  }
  invisible(dest)
}

#' @noRd
.mirror_docs <- function(url, dest, is_local) {
  docs <- c("README.md", "data_dictionary.md",
            "series_breaks.md", "reader-specification.md")
  fetch <- if (isTRUE(is_local)) .copy_to_file else .fetch_to_file
  # The manifest records no sha256 for these, so they are moved into place
  # unchecked, but never half-written.
  problems <- unlist(lapply(docs, function(doc) {
    .fetch_verified(paste0(url, "docs/", doc), file.path(dest, "docs", doc),
                    NULL, fetch)
  }))
  if (length(problems) > 0L) {
    cli::cli_warn(c(
      "Some reference docs were not mirrored. The data files are complete.",
      stats::setNames(.cli_literal(problems), rep("x", length(problems)))
    ), class = "uscogdata_mirror_docs_incomplete")
  }
  invisible(NULL)
}
