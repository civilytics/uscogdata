#!/usr/bin/env Rscript
# Build a uscogdata release in the NSS component standard (uscogdata#93).
#
#   Rscript scripts/release-nss.R [year]
#
# year               the fiscal year to export; 2022 by default
# USCOGDATA_URL      the corpus, as for the package: a local folder or an https
#                    URL. The public corpus is the package's default,
#                    https://huggingface.co/datasets/civilytics/us-cog-finance/resolve/main/
#                    and `cog_mirror()` makes a local copy of it. The corpus's
#                    manifest.json is read from there, hashed, and its SHA-256 is
#                    recorded in the release's `sources`, so the release names
#                    the exact corpus it was built from.
# NSS_RELEASES_ROOT  where releases go (see nss::nss_releases_root())
# NSS_CHECK_BIN      the `nss` checker binary
# NSS_RELEASE_ID     the release ID. By default today's date (YYYY.MM.DD), with .2,
#                    .3 and so on added until no release of that ID exists in the
#                    releases root; the probe runs before the export. A value set
#                    here is used as given.
#
# This script is the only code that needs the `nss` package; uscogdata itself
# does not depend on it. Install `nss` from a clone of the NSS standard's
# repository (R CMD INSTALL <clone>/r). The release is written to the releases
# root and is not part of this repository.

suppressMessages({
  if (file.exists("DESCRIPTION")) pkgload::load_all(".", quiet = TRUE)
  else library(uscogdata)
})
if (!requireNamespace("nss", quietly = TRUE)) {
  stop("The nss package is needed to write a release. ",
       "Install it from a clone of the NSS standard's repository: ",
       "R CMD INSTALL <clone>/r", call. = FALSE)
}

args <- commandArgs(trailingOnly = TRUE)
year <- if (length(args) >= 1L) as.integer(args[[1]]) else 2022L

# The corpus resolves the way the package resolves it: USCOGDATA_URL, then the
# uscogdata.url option, then the public default.
corpus <- uscogdata:::.resolve_url()
is_local <- !grepl("^https?://", corpus)

# The release ID is settled first, before the export, so a second release on the
# same day does not fail when nss_write_release() finds the folder taken.
release_id <- uscogdata:::.nss_release_id(nss::nss_releases_root())

# One fetch of manifest.json serves both the figures and the provenance. A
# manifest TTL of 0 makes the session download the manifest when it opens
# instead of reading a cached copy of up to an hour old. The session is opened
# here, before anything is read, and the SHA-256 is taken from the manifest file
# that session read: the corpus's own file for a local corpus, the copy the
# session just wrote to its cache for a remote one. The recorded hash and every
# figure in the release then come from the same manifest.
Sys.setenv(USCOGDATA_MANIFEST_TTL_SECS = "0")
uscogdata:::cog_close()
uscogdata:::cog_open()
manifest_path <- if (is_local) {
  file.path(sub("/$", "", corpus), "manifest.json")
} else {
  file.path(uscogdata:::.uscogdata_env$cache_dir, "manifest.json")
}
if (!file.exists(manifest_path)) stop("No manifest.json at ", corpus)
manifest_sha <- digest::digest(manifest_path, algo = "sha256", file = TRUE)
manifest <- jsonlite::read_json(manifest_path)

# --- the observations and measures -----------------------------------------
obs <- cog_nss_observations(year, types = 0:3)
n_without_period <- attr(obs, "n_without_period")
n_govs_without <- attr(obs, "n_governments_without_period")
mea <- cog_nss_measures(obs)
# Validate both tables against the standard before anything is written.
obs_checked <- nss::nss_observations(obs)
mea_checked <- nss::nss_measures(mea)

# --- the check against cog_spending at corpus level --------------------------
boston <- "252025128108"
b <- obs[obs$unit_id == boston, ]
total <- cog_spending(govid = boston, years = year,
                      category = "All Categories",
                      expenditure_concept = "primary", basis = "harmonized")
export_total <- b$value[b$measure == "exp_excl_education"] +
  b$value[b$measure == "exp_education"]
if (!isTRUE(all.equal(export_total, sum(total$amt_nominal), tolerance = 1e-9))) {
  stop("Boston: exp_excl_education + exp_education = ", export_total,
       ", cog_spending total = ", sum(total$amt_nominal))
}
message("Boston check: ", format(export_total, big.mark = ","), " = ",
        format(sum(total$amt_nominal), big.mark = ","))

# --- the documentation for models --------------------------------------------
fy <- paste0("FY", year)
for_models <- paste0(
"# uscogdata ", release_id, ": what a model should know

Each row is one government's primary (own-service) expenditure in one category for
one fiscal year (", fy, "), from the Civilytics U.S. Census of Governments finance corpus.

## What the measures are

- `exp_<category>` is the amount a government spent on one category, such as
  `exp_police` or `exp_education_k_12`.
- `exp_education` is the sum of `exp_education_k_12`, `exp_higher_education` and
  `exp_other_education`.
- `exp_excl_education` is the sum of every other category.
- `exp_excl_education + exp_education` is a government's total primary
  (own-service) expenditure, the same total `cog_spending()` returns with
  `expenditure_concept = \"primary\"` and `basis = \"harmonized\"`. It covers
  operations, capital and assistance, and leaves out interest, insurance
  benefits and payments to other governments.
- Amounts are nominal U.S. dollars, the unit `cog_spending()` returns. The corpus
  stores thousands of dollars, and the export multiplies by 1,000. Nothing is
  adjusted for inflation.
- Every measure describes a government, and every measure sums across
  governments. No population is exported.

## Which governments are in the release

- The governments are states, counties, municipalities and townships (types 0 to
  3). The corpus holds no special districts and no independent school districts.
- A government whose fiscal year end is missing for ", year, " has no period dates,
  and the standard requires them, so its rows are left out: ",
  n_without_period, " rows from ", n_govs_without, " governments.
- A category a government did not report has no row. A missing row is not a zero.
- Within this release's scope, an absent `exp_education` means the government
  reported no education spending of its own. Money a government pays to other
  governments for education, such as a transfer to a school district, is
  intergovernmental expenditure and is excluded from every measure here, so a
  government whose education money goes that way has no `exp_education` row.
  Denver is one: its schools are a separate government that the corpus does not
  hold.

## How to read the evidence class

`evidence_class` follows the source's imputation flag (`impute_flag`) on the
items behind each amount: `R` is `administrative_count`, `I` is
`official_modeled_estimate`, and `A`, `M` and `S` are `source_adjusted`. A sum,
and a category made of several items, takes the weakest class among its items.
`status_native` lists the distinct flags of those items, sorted and joined by
`;`.

The meanings of the flags for ", fy, " are unconfirmed. The Census documentation
defines them for FY2007 to FY2012 source files only, and it does not define `S`
at all (uscogdata#92). Read the class as the crosswalk's proposal.

## How the file is laid out

Observations are sorted by `unit_id`, then `measure`, because the usual filter is
one government at a time. A query for one `unit_id` reads a small part of the
file.
")

# --- the release ----------------------------------------------------------------
meta <- nss::nss_meta(
  component = "uscogdata",
  release = release_id,
  licenses = list(list(
    name = "CC-BY-4.0", path = "https://creativecommons.org/licenses/by/4.0/"
  )),
  sources = list(c(list(
    id = "uscogdata_corpus",
    title = paste0("Civilytics U.S. Census of Governments finance corpus ",
                   "(manifest.json SHA-256 ", manifest_sha, ")"),
    version = paste0("schema ", manifest$schema_version, ", built ",
                     manifest$built_at, ", manifest.json SHA-256 ", manifest_sha)
  ), if (is_local) NULL else list(path = corpus))),
  contributors = list(list(title = "Civilytics Consulting LLC",
                           roles = list("creator"))),
  geographies = list(list(level = "government")),
  status = "experimental",
  for_models = "for_models.md"
)

path <- nss::nss_write_release(
  meta, observations = obs_checked, measures = mea_checked,
  sort_by = list(observations = c("unit_id", "measure")),
  docs = c(for_models.md = for_models)
)

res <- nss::nss_check(path)
message("Release: ", path)
message("Rows: ", nrow(obs), "; measures: ", nrow(mea),
        "; governments: ", length(unique(obs$unit_id)),
        "; rows left out for no period: ", n_without_period)
print(table(obs$evidence_class))
message("nss_check ok: ", res$ok)
