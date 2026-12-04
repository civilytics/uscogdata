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
# NSS_RELEASE_ID     the release ID. By default today's date (YYYY.MM.DD), with .1,
#                    .2 and so on added until no release of that ID exists in the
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
# here, before anything is read, and the session keeps the SHA-256 of the bytes
# it was served (of the file itself for a local corpus). The recorded hash and
# every figure in the release then come from the same manifest, and the hash
# matches the published file.
Sys.setenv(USCOGDATA_MANIFEST_TTL_SECS = "0")
uscogdata:::cog_close()
uscogdata:::cog_open()
manifest_sha <- uscogdata:::.uscogdata_env$manifest_sha256
if (is.null(manifest_sha)) stop("No manifest.json at ", corpus)
manifest <- uscogdata:::.uscogdata_env$manifest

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
- `exp_common_functions` is the sum of ten categories most city governments
  perform: Police, Fire, Highways, Parks & Recreation, Libraries, Sewerage &
  Solid Waste, General Government, Housing & Community, Protective Inspection,
  and Judicial & Legal. Of General Government it counts financial
  administration, central staff services and general public buildings (Census
  functions 23, 29 and 31) and leaves out social insurance administration (22)
  and the residual Other and Unallocable (89), so it differs from the sum of
  the ten `exp_<category>` measures wherever a government reports either. It is
  usually less. A few governments report a negative residual (28 in FY2022),
  and for them it is more, and can exceed `exp_excl_education`;
  `exp_general_government` holds the whole category. Use it to compare
  cities, where total spending mostly shows which services a government runs
  (a hospital, a utility, a transit system, its schools). It sums the categories a government reports, so a
  government that does not run one of the ten shows less; the per-category
  measures show which are present. Its ten categories are already inside
  `exp_excl_education`, so never add it to a total. The list is this
  package's own. It names more functions than the two published lists it was
  compared with: the Pew Charitable Trusts' \"Municipal\" group (*The Cost of
  Local Government in Philadelphia*, 2019), which has parking and lacks
  sewerage, general government, housing and community, and judicial and legal;
  and Harvey E. Brazer's \"common\" functions (*City Expenditures in the United
  States*, NBER, 1959).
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
- Where the corpus records a fiscal year end as a month only (1 to 12), it is read as
  the last day of that month, so a `period_end` can differ from the true date by up to
  that month's length. The standard has no column that marks a date as inferred. The
  corpus records month-only year ends for 79% to 92% of government-years in survey years
  1973 to 1976 and 10% of 1972 (measured 2026-12-03 with
  `data-raw/measure_fiscal_year_end.R`).
- A category a government did not report has no row. A missing row is not a zero.
- Within this release's scope, an absent `exp_education` means the government
  reported no education spending of its own. Denver reports none of its own: its
  schools are a separate government that the corpus does not hold. Money a
  government pays to other governments for education, such as a transfer to a
  school district, is intergovernmental expenditure and is excluded from every
  measure here, so a government whose education money goes that way also has no
  `exp_education` row.

## How to read the evidence class

`evidence_class` follows the source's imputation flag (`impute_flag`) on the
items behind each amount: `R` is `administrative_count`, `I` is
`official_modeled_estimate`, and `A`, `M` and `S` are `source_adjusted`. A sum,
and a category made of several items, takes the weakest class among its items.
`status_native` lists the distinct flags of those items, sorted and joined by
`;`.

The Census Bureau labels the flags in the technical documentation shipped with
each year's Individual Unit File, in the table Imputation Type/Item Data Flags:
`A` is Analyst correction, `I` Imputed, `M` Unknown, `N` Not applicable, `R`
Reported and `S` Alternative source. The documentation for FY2017 to FY2024
carries the same labels (read 2026-12-02; uscogdata#92). The Bureau gives only
the labels. It does not say which sources Alternative source covers, or how an
item was imputed, so `source_adjusted` on an `S` or `M` item says that the
amount is not as reported and no more.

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
