# CLAUDE.md — Agent Instructions for uscogdata

## Project Overview

R package providing a curated reader API for the Civilytics US Census of
Governments finance corpus. Reads Hive-partitioned parquet + `manifest.json`
published by `cog_pipeline` via DuckDB (local path or remote URL). This is a
standalone Gitea repo, sibling to the pipeline repo,
`Civilytics/census_of_governments_finance_pipeline`, cloned beside this one.

**Gitea remote:** `gitea.civilytics.org/Civilytics/uscogdata`  
**Full implementation plan (archived):** `../census_of_governments_finance_pipeline/docs/archive/plan_phase_n_tasks.md` (Tasks 2.1–2.8 + Phase 3)  
**Reader contract spec:** `../census_of_governments_finance_pipeline/docs/reader-specification.md`

## Architecture

### Data flow

```
USCOGDATA_URL (local path or https://) 
  → cog_open() fetches manifest.json, registers DuckDB views from inst/sql/
  → verbs query views via DBI
  → results carry provenance attr
```

### Key files

- `R/config.R` — `.cfg()`, `.resolve_url()`, `.uscogdata_env` (mutable state)
- `R/session.R` — `cog_open()`, `cog_close()`, `.ensure_session()`, `.coerce_govid_input()`
- `R/manifest.R` — `.fetch_or_cache_manifest()`, `.is_local_path()` (local paths bypass HTTP/cache)
- `R/views.R` — `.register_views()` (substitutes `{url}` into SQL files at `inst/sql/`)
- `inst/sql/` — **25** SQL view definitions (measured), numbered by load order
  (`10-` through `46-`): the `*_long` layer (`long`, `spending_long`,
  `revenue_long`, `ig_long`, `balance_long`, plus `_harmonized` variants of
  `spending_long`/`revenue_long`/`ig_long`), the `*_annotated` layer
  (`spending_annotated`, `revenue_annotated`, `ig_annotated`,
  `balance_annotated`, plus `_harmonized` variants of `spending_annotated`/
  `revenue_annotated`/`ig_annotated`), and metadata views
  (`canonical_fips_xwalk`, `summary_categories`, `gov_population_yearly`,
  `harmonization_map`, `harmonization_recipes`, `series_breaks_pq`,
  `representation`, `code_set`, `carry_forward`, `fiscal_year_end_fill`)
- `R/spending.R` / `R/revenue.R` — `cog_spending()` / `cog_revenue()` via shared `.verb_spendrev()`
- `R/balances.R` — `cog_balances()`. A third money-adjacent verb, but returns a
  **stock** (a balance at a point in time) rather than a **flow** (activity
  over a fiscal year), so it does NOT route through `.verb_spendrev()` and has
  no `expenditure_concept`/`revenue_concept`/`complete`/`subtype` arguments.
  `R/balance_caveats.R` attaches `provenance$balance_caveats` (GAAP-vs-gross
  disclosure + measured per-subtype coverage windows).
- `R/carry_forward.R` — marks amounts Census carried forward from an earlier
  year (FY2023 and FY2024 only; every other year is `NA`, unknown). The three
  money and holdings verbs call it on every query.
- `R/fiscal.R` — fiscal-year periods and labels. The period functions never
  borrow a year end; the label functions do, and say so.
- `R/rollup.R` — `cog_geographic_rollup()` (accepts named list of govids by layer)
- `R/peers.R` — `cog_find_peers()` + `cog_peer_compare()`
- `R/search.R` — `cog_gov_search()` (name pattern, state, type filters)
- `R/mirror.R` — `cog_mirror()` (local corpus copy via httr2 WebDAV)
- `R/explain.R` — `cog_explain()` (prints/returns provenance attr)
- `R/categories.R` — `cog_categories()` (queries `summary_categories` view)
- `R/adjust.R` — `.inflate()` helper using bundled CPIAUCSL in `sysdata.rda`
- `R/provenance.R` — `.build_provenance()` attached as attr to all verb results

### Corpus URL resolution

`USCOGDATA_URL` env var → `uscogdata.url` option → default placeholder in `config.R`.
Any value without `://` is treated as a local path by `.is_local_path()` and reads
`manifest.json` directly from disk (no HTTP, no TTL cache).

## Current state

Read `pm/STATUS.md`, which compass generates: where the project stands, what is ready to
work on, and what waits on a person. Versions and changes are in `NEWS.md`, exports in
`NAMESPACE`. Do not restate any of them here; the copy goes stale (#74).

## Testing

```r
devtools::test()          # uses bundled fixture, fully offline
testthat::test_local()    # same, used by CI
```

The fixture is at `inst/extdata/fixture_corpus/`: survey years 2011, 2012, 2019 and 2020,
all 50 states. It has no FY2023 or FY2024 rows; `with_estimate_tables_corpus()` in
`helper-fixture.R` builds a small corpus with FY2023 rows, but none for FY2024.

`tests/testthat/setup.R` sets `USCOGDATA_URL` to the bundled fixture automatically.
`helper-fixture.R` provides `skip_if_no_corpus()`, `fixture_corpus_path()`,
`with_fixture_corpus()`.

To run against the live corpus:
```r
Sys.setenv(USCOGDATA_URL = "<live-url-with-trailing-slash>")
devtools::test()
```

## Coding Conventions

- All verbs call `.ensure_session()` first, then query via `DBI::dbGetQuery()`
- Return value is always a `tbl_df` with a `provenance` attribute
- govid inputs always go through `.coerce_govid_input()` (accepts character or data frame)
- SQL has two layers. **View definitions** live in `inst/sql/` and are
  registered by `.register_views()`, which globs the directory in sorted order
  and substitutes `{url}`. **Query construction** is inline `sprintf()` in R
  (`.build_verb_sql()`, `.run_recipe()`, `.attach_per_capita()`). Add a view as
  a numbered `.sql` file; build a query in R.
- No arrow dependency — DuckDB reads parquet natively
- `withr` is a Suggests-only dep; only used in tests

## Domain context — read this first

**Before doing any work in this repo, read `~/.claude/memory/values/civilytics.md`.**
It carries the purpose, direction, and constraints for this domain. It is not optional
context — read it before planning or writing code, not after. (An `@` import will not
work here; project-level imports don't preload. The read is the mechanism.)

## New Social Science charter

This package is part of New Social Science (NSS). Check a plan against the
[NSS project charter](https://gitea.civilytics.org/Civilytics/agenthome/src/branch/main/wiki/resources/nss-charter.md)
before building; on a machine with the wiki it is at
`../agenthome/wiki/resources/nss-charter.md`. It is proposed and will change, so link it and
cite its sections by title; never copy it here. The
[projects under NSS](https://gitea.civilytics.org/Civilytics/agenthome/src/branch/main/wiki/projects/new-social-science.md)
are listed in the wiki. Three sections bear most on this package:

- **Data infrastructure as a scientific instrument** — the reader is a product other
  people build on, not support for one analysis.
- **Verifiability and traceability** — every result carries `provenance`, so a number can be
  traced to its item codes, corpus build and query.
- **Scientific accountability and uncertainty** — a result says what is reported, what is
  estimated and what is unknown. An unknown amount is `NA`,
  never a zero.
