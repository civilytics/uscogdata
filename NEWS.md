# uscogdata (development version)

## Corpus schema version 8 is accepted

The next corpus adds one column to the long table, `gov_imputed`: Census's flag for a
government whose finance data it imputed, FY2002 to FY2011. Earlier releases, 0.5.0
included, stop on that corpus with a schema version error. No function returns the new
column, and no result changes. A query on the `long` view can read it (#115).

With `complete = TRUE`, `provenance$completion$absence_means` now lists its years in order.
The order could differ from one call to the next.

# uscogdata 0.5.0

## Amounts Census carried forward from an earlier year are marked

Census fills a missing filing with an earlier year's figure. In survey years 2023 and 2024
about a fifth of the corpus's rows are such estimates, and nothing in a result said so.
`cog_spending()` and `cog_revenue()` now say it in `notes` on each affected row, and the
notes reach `cog_geographic_rollup()` and `cog_peer_compare()`. `provenance$carry_forward`
counts the rows, and `cog_explain()` prints the count. With `carry_forward = TRUE`,
`cog_spending()`, `cog_revenue()` and `cog_balances()` add `carried_forward` and
`share_earlier_years` to every row. Both are `NA`, meaning unknown, for every other survey
year and on a corpus published before 2026-12-14. No amount changes (#111).

`cog_fiscal_label()` gains `neighbors_agree`, which says whether a year end borrowed for
survey year 1993 is the same in 1992 and 1994. `year_end_source` is still `"borrowed"` for
those rows, and the period columns still never borrow (#111).

## Unknown ids are reported by every lookup

`cog_fiscal_periods()`, `cog_survey_year()`, `cog_fiscal_label()`,
`cog_survey_years_for_label()` and `cog_suggestions()` now print the message the spending
and revenue verbs print for a `govid` the corpus does not have. Before, a typo returned
`NA`s or an empty list that read as missing data. Results are unchanged. The message no
longer names a corpus version. `cog_explain()` reports fiscal periods when a result has
them, with the number of rows that have none, and `cog_survey_year()` returns an integer
`fiscal_year_end` when every date is `NA` (#84).

## Mirrored files are checked before they are kept

`cog_mirror()` now checks every file it copies or downloads against the manifest's sha256
before moving it into place. Before, only a file already in the mirror was checked, so a
truncated download was reported as `"downloaded"`. A file that does not match stops the
mirror with an error of class `uscogdata_mirror_failed` that names it; running
`cog_mirror()` again skips the files already verified (#83, #91).
A refresh to a newer corpus that stops partway leaves the mirror without a
`manifest.json`, so a mix of two builds cannot be read. A reference doc that cannot be
copied now gives a warning that names it, and never replaces a good copy with part of one.

## Each corpus build has its own cache

The manifest and metadata tables of every remote corpus shared one set of cached files.
Switching `USCOGDATA_URL` within the manifest's cache time could return the other corpus's
manifest, and a second R session on another build could replace the tables a running
session was reading. Each URL now has its own cached manifest and each build its own
tables. A cache path with an apostrophe in it no longer stops the corpus from opening.
Files cached by earlier versions are not reused and can be deleted.

## Text in a message is printed, never evaluated

An unknown `govid` was pasted into a message template that evaluates `{...}`, so R code in
a `govid` string would run. It is now printed as text, as are recipe hints, series-break
advice and item codes from the corpus. A caller that passes ids from an untrusted source
to `cog_spending()`, `cog_revenue()` or `cog_balances()` should upgrade.

## Rollup scope notes describe each row's own government

The `scope_note` column of `cog_geographic_rollup()` now says whose spending the row is and
which governments in the area it leaves out. The old notes called every town a "city
proper" and said a county's total covered areas "outside the listed city", which was wrong
when the caller listed every municipality in the county. Amounts are unchanged (#89).

## The common-functions sum stops on a missing category

`cog_nss_observations()` now stops with `uscogdata_nss_unknown_category` when the corpus
does not define one of the ten categories `exp_common_functions` adds up. Before, only
`cog_nss_measures()` checked, so a direct caller could get a short sum with no error (#102).

## A February 28 year end is the end of February

A `fiscal_year_end` of `228` is now read as the last day of February and reported as
`229`, as a month-only February already was. Before, the fiscal year that followed a
leap-year February started on February 29, so the leap day fell in the wrong fiscal year
and a label could read "February 2016–February 2017". The years themselves never
overlapped. Harris County, Texas, now reads March to February in every year. Results change
only for governments whose year end is `228`; code that filters on `fiscal_year_end ==
228` should filter on `229` (#106).

## Real dollars by fiscal months, faster

Each fiscal period's average CPI is now worked out once per R process and remembered,
instead of again on every call. Results are unchanged. A peer frame of 20 governments
in Civilytics Chat spent 4.5 of its 7.2 seconds recomputing the same few hundred
periods; with the cache the frame takes 1.9 to 2.7 seconds (cog_chat#55).

## Export in the NSS component standard

`cog_nss_observations()` adds `exp_common_functions`, the sum of ten categories most
city governments perform (police, fire, highways, parks and recreation, libraries,
sewerage and solid waste, general government, housing and community, protective
inspection, and judicial and legal), for comparing cities whose totals differ mostly by
which services they run. Of General Government it counts financial administration,
central staff services and general public buildings, and leaves out the residual "Other
and Unallocable". It sums the categories a government reports. The list is this
package's own; `?cog_nss_observations` cites the two published lists it was compared
with and says how it differs (#95).

`cog_nss_observations()` returns each government's primary (own-service) expenditure by
category as NSS 0.1 observations, with `exp_education` and `exp_excl_education` as sums,
and `cog_nss_measures()` returns the matching measure catalog, both as plain tibbles
with the standard's column names and types. `scripts/release-nss.R` checks them against
the standard and writes them as a release. `evidence_class` follows the standard's
crosswalk of `impute_flag`. Only the release script needs the `nss` package; this
package does not depend on it (#93).

The `impute_flag` codes are now documented from the Census Bureau's technical
documentation for the Individual Unit Files, FY2017 to FY2024: `A` Analyst correction,
`I` Imputed, `M` Unknown, `N` Not applicable, `R` Reported and `S` Alternative source.
The earlier text called their meanings unconfirmed. No value or evidence class changes
(#92).

The measures cover primary (own-service) expenditure: operations, capital and
assistance. They leave out interest, insurance benefits and payments to other
governments, so a government that pays for education through another government
has no `exp_education` row. The first release described them as "direct
expenditure", which in this package and in the Census's usage also includes
interest and insurance benefits; the descriptions and `for_models.md` now say
primary (own-service) expenditure (#96).

`scripts/release-nss.R` now adds `.1`, `.2` and so on to the default release ID
when that ID is already in the releases root. It records the SHA-256 of the
`manifest.json` bytes the session was served, not of a second download. The
session also caches the manifest byte for byte, where it used to add a trailing
newline (#96).

`.coverage_table()` skips the `n_units_collected` lookup when every expected ID is
`NA` or empty, as documented, instead of sending DuckDB an empty `IN ()` (#96).

## Faster sessions on the remote corpus

Opening a session against the public corpus took about 5.6 seconds. It now takes
about 1.8 seconds the first time and about 0.4 seconds after that (measured
2026-11-12, one run each). Two changes do it:

- A session keeps the HTTP file details it has already requested instead of asking
  again for every view and query. A repeated query in the same session drops from
  about 0.55 seconds to 0.02.
- The ten metadata tables, about 3 MB, are kept in `USCOGDATA_CACHE_DIR` and used
  only while their SHA-256 matches the manifest. A republished corpus is picked up
  when the manifest is, and if a download fails or does not match, the session reads
  the tables remotely as before.

The yearly data files are still read remotely. For repeat work on them,
`cog_mirror()` remains the fastest option. Results are unchanged.

## Fiscal-year periods for each row

`year` is the Census survey year, and a survey year covers different months for
different governments. Census files a government's fiscal year under survey year Y
when it ended between July 1 of Y-1 and June 30 of Y. For a county, city or township,
"2017" means July 2016 to June 2017 with a June 30 year end, October 2015 to
September 2016 with a September 30 year end, and January to December 2016 with a
December 31 year end.

`cog_spending()`, `cog_revenue()` and `cog_balances()` gain `fiscal_period = FALSE`.
With `fiscal_period = TRUE`, every row gains five columns at the end:
`fiscal_year_end`, an MMDD integer such as `630`; `fiscal_year_end_inferred`, `TRUE`
where the corpus recorded only a month; `period_start` and `period_end`, the first and
last day the row covers; and `calendar_year`, the calendar year `period_end` falls in.
They come from that government-year's own fiscal year end, so a change of fiscal year
is respected, and they are `NA` where the corpus has no value. The provenance gains
`transformations$fiscal_period`. The default returns the same columns and provenance
as before.

```r
cog_spending("121011212191", years = 2020, category = "Police", fiscal_period = TRUE)
```

`cog_fiscal_periods(govid, years)` returns the months each survey year covers for
each government. `cog_survey_year(govid, date)` returns the survey year whose period
contains a date, which places an event against the corpus's `year`.

State governments follow a different rule: survey year Y holds the fiscal year ending
in calendar year Y. It changes the months for three states, Alabama and Michigan
(September 30) and Texas (August 31). Census's 2004 and 2006 technical documentation
lists them as exceptions to the June 30 window, and the published corpus agrees for
survey year 2020. The same documentation lists the District of Columbia, so it gets
the state rule too, although the data has not confirmed it.

Where the corpus has no usable year end, the period is `NA`. Measured on 2026-12-03,
that is 99% of government-years in survey year 1993, 11% in survey year 1987, 6% in
survey year 1978, 5% to 6% in survey years 1988 to 1990, and 3% to 14% in survey years
1967 to 1976; every other survey year is under 3%. In survey years 1973 to 1976 most
governments record only a month (1 to 12). That is read as the month's last day and
flagged in `fiscal_year_end_inferred`. An inferred February is reported as
`fiscal_year_end = 229` whatever the year, and `period_end` carries the actual month
end. `?cog_fiscal_periods` has the details.

## Calendar year and fiscal-year labels

`cog_fiscal_periods()`, `cog_survey_year()` and the verbs called with
`fiscal_period = TRUE` gain `calendar_year`, the calendar year of `period_end`. The
survey year stays the corpus's key, and `year`, the filters and the default columns
are unchanged. `cog_fiscal_label(govid, years)` names each fiscal year by the
calendar year it ends in, with its months: survey year 2021 for a government whose
year ends December 31 is `"FY2020"`, January to December 2020. It reports whether the
year end was `reported`, `inferred` (a month-only code), `borrowed` from the nearest
survey year that has one, or `none`, and marks labels that repeat after a change of
fiscal year end. `cog_survey_years_for_label(govid, fy)` is the reverse lookup. Naming
a fiscal year by the year it ends in is the usual convention, not every government's
own. `?cog_fiscal_periods` has a table and the Denver example. A borrowed year end
appears only in `cog_fiscal_label()`, `cog_survey_years_for_label()` and the
real-dollar index; `period_start` and `period_end` stay `NA` where the year end is not
reported (#77).

## Real dollars use the months each fiscal year covers

`amt_real` now divides by the CPIAUCSL average over the months of the row's own fiscal
year, where it used the annual average of the survey year. The target stays the annual
average of `adjust_to_year`. A year whose year end is not reported uses the months of
the nearest year that reports one. A government with no usable year end in any survey
year falls back to the survey year's annual average. The provenance counts both. A
month that a mid-month year end splits exactly in half, such as February for a
February 14 year end, is counted once, so every fiscal year averages 12 months.
Almost every real figure changes slightly. For Broward County, whose fiscal year ends
September 30, survey year 2020 is FY2019, October 2018 to September 2019, and its real
figures rise by about 1.8% (the CPI ratio, 258.8558 over 254.3583). For Denver,
survey year 2022 holds January to December 2021: the old divisor was the 2022 average
(292.626), the new is the 2021 average (270.973), and its real figures for 2022 rise by
about 8.0% (computed from the FRED series on 2026-12-03). A period that runs past the
last month of the bundled CPI stops with an error naming the first missing month
(#77).

## `cog_suggestions()` builds coverage suggestions without a second verb call

`cog_spending()` and `cog_revenue()` attach harmonization-recipe suggestions as
`attr(x, "provenance")$suggestions` when you name a category. `cog_suggestions()`
returns the same list for a set of governments, years, categories, a flow and a
concept, given the years your rows cover. You can call a verb once with no
`category`, filter its rows yourself, and build the suggestions for one category
only when you need them.

```r
govids <- c("061037123085", "121011212191")
spend <- cog_spending(govids, years = 2011:2012)

corrections <- spend[spend$category == "Corrections", ]
cog_suggestions(
  govids, years = 2011:2012, category = "Corrections",
  flow = "spending", years_present = unique(corrections$year)
)
```

`cog_suggestions()` checks its arguments before it opens a session and raises
`cli` errors for a malformed call. It returns the list without printing the
message the verbs print.

## Suggestions come back in a stable order

`cog_spending()`, `cog_revenue()` and `cog_suggestions()` order suggestions by
`recipe_id`. The query that picks candidate recipes used `SELECT DISTINCT` with no
`ORDER BY`, so DuckDB returned them in whatever order its parallel aggregate
finished, and two identical calls could list the same suggestions in different
orders. The query now sorts them.

# uscogdata 0.4.0

## Cohorts can be named by predicate, not just by id

`cog_spending()`, `cog_revenue()` and `cog_balances()` gain optional `state`
and `type` arguments. Both default to `NULL`, so every existing call behaves
exactly as before.

Passing them expresses the cohort as a subquery against `canonical_fips_xwalk`
inside each statement, instead of round-tripping the ids through R and
rendering them back into a literal `IN` list:

```r
# before: resolve 20,106 ids in R, then embed them in every statement
ids <- cog_gov_search(NULL, state = "CA", type = "city")$canonical_govid
cog_spending(ids, years = 2022)

# now: the cohort never leaves the database
cog_spending(years = 2022, state = "CA", type = "city")
```

Measured against the production corpus, same FY2022 aggregate over the
20,106-government `type = "city"` cohort:

| cohort expressed as | time |
|---|---:|
| `IN (20,106 literals)` | 449 ms |
| join against a temp cohort table | 99 ms |
| predicate on `canonical_fips_xwalk` | **94 ms** |
| no cohort filter at all (the floor) | 88 ms |

**4.8x, within 7% of the floor.** The rendered `IN` list was 301,591
characters and was re-parsed in 5-8 separate statements per call, so the cost
was paid repeatedly; the predicate's size is constant in the cohort.

`state` and `type` use the same vocabulary and the same internal coercion as
`cog_gov_search()` -- `state` is a postal abbreviation (`"WI"`) even though the
crosswalk column holds a FIPS code (`"55"`).

Supplying `govid` **and** `state`/`type` intersects them: the governments in
`govid` that also match the predicate. Naming no cohort at all now aborts with
class `uscogdata_no_cohort` rather than R's "argument is missing" error.

When the cohort is named by predicate there is no id list to report, so
`provenance$scope$govids_found`/`govids_missing` are empty and
`provenance$scope$cohort` carries `state`, `type` and `n_governments` instead.
A `govid`-named cohort's provenance is unchanged.

## `cog_gov_search()` and `cog_balances()` gain `limit`/`offset`

Pagination arrived on `cog_spending()`/`cog_revenue()` in 0.3.0; the other two
verbs were left materializing everything and slicing in R. Both now take
`limit`/`offset` with the same semantics: `NULL` default, the page applied in
SQL behind a deterministic `ORDER BY`, and the unpaginated count returned as a
`total_rows` attribute computed by `COUNT(*) OVER()` in the same scan rather
than a second query.

`cog_gov_search()` had no `LIMIT` at all, which made it the one verb that
returns the entire 40,336-row crosswalk when called with no filter.

Two refusals rather than silent surprises:

* `cog_balances(recipe = , limit = )` aborts with class
  `uscogdata_recipe_pagination_conflict` -- a recipe's result comes from a
  separate query that pagination is not wired into.
* `cog_gov_search()` in basket mode (`length(name) > 1`) aborts with class
  `uscogdata_basket_pagination_conflict`. Basket mode returns one resolved row
  per requested name with a sidecar covering all of them; a page of that is not
  a page of anything the caller asked for.

## DuckDB's resource budget is configurable

`USCOGDATA_DUCKDB_THREADS` and `USCOGDATA_DUCKDB_MEMORY_LIMIT` (with matching
`options(uscogdata.duckdb_threads = )` / `options(uscogdata.duckdb_memory_limit = )`
spellings) cap the DuckDB connection the package opens. Both follow the same
env-var > option > default precedence as `USCOGDATA_URL`.

Unset, **no pragma is issued at all** and DuckDB's own defaults apply exactly as
before -- every visible core. That is right for one interactive session on a
dedicated machine and wrong for a server: where several readers share a host, each
otherwise claims the whole machine and they contend. Capping measured ~5% on a
single-government all-years query (502 ms at 2 threads vs 475 ms uncapped on 16
cores), which is cheap enough that a server should always cap.

This replaces a workaround in which a consumer reached into the package namespace
at boot -- `getFromNamespace(".ensure_session", "uscogdata")()` followed by a manual
`SET threads` -- depending both on a private name and on the session already being
open.

## Documentation: the corpus-access table is re-measured and honest

The README's "two ways to read the corpus" table carried figures taken before
the corpus was re-chunked into row groups (cog_pipeline#93, published
2026-08-09) and reported the mirrored column as "local speed" with no number at
all. Re-measured 2026-08-10 against the published corpus (`pipeline_commit
3d28ddd`), fresh R session per arm:

* **A local mirror is roughly 60-80x faster.** A one-off question costs ~12 s
  end to end remotely against ~0.15 s mirrored. That is the largest single
  difference available to a user and it is now stated outright rather than left
  as "local speed".
* **Opening the session is the largest remote cost** (~7.5 s -- manifest fetch
  plus 23 view registrations over HTTPS), larger than any individual query, and
  it lands on the first query rather than on `library(uscogdata)`. The old table
  did not account for it anywhere.
* **The remote cost is round-trips, not scanning.** A repeat query over
  already-touched partitions is ~1.5 s against ~4 s cold, and a full-history
  query costs ~7 s whether it runs first or last.
* The corpus size is **~201 MB**, not 190.6 MB -- row-group chunking added ~3.4%
  and the old figure was ambiguous between MB and MiB besides.
* Documented that a burst of remote queries can be rate-limited by the host
  (`HTTP 429`), which is another reason to mirror for real work.

## Fixes

* `cog_gov_search()` now orders by `population_acs DESC NULLS LAST,
  canonical_govid`. **`population_acs` alone is not a total order** -- ties, and
  the entire `NULLS LAST` block, came back in whatever order the scan produced.
  That was invisible while every call returned the full result set, but it makes
  a paged sweep unsound: two requests can order tied rows differently, so a row
  is duplicated on one page and missing from the next. Unpaginated results are
  unchanged except for the relative order of rows that were already tied.

* An unknown `state` abbreviation now aborts with "Unknown state abbreviation"
  (class `uscogdata_unknown_state`) instead of base R's "subscript out of
  bounds". `.state_abbrev_to_fips` is a named character vector, so `[[` on an
  absent name threw before the curated message could be reached -- making that
  message unreachable dead code in every verb that takes a `state`.

# uscogdata 0.3.0

First public release.

`uscogdata` provides curated R verbs over the Civilytics US Census of
Governments finance corpus: unit-level financial profiles, geographic rollups
and peer comparisons, with auditable provenance on every result.

## What it covers

Government types 0-3 (state, county, municipality, township), FY1967-FY2024 --
56 fiscal years, 46,148,034 rows, 190.6 MB. There is no source data for FY1968
or FY1969. Special districts (type 4) and school districts (type 5) are out of
scope pending validation.

## The verbs

`cog_spending()`, `cog_revenue()` and `cog_balances()` for flows and holdings;
`cog_gov_search()` to resolve place names (including basket mode for many at
once); `cog_find_peers()` and `cog_peer_compare()` for cohorts;
`cog_geographic_rollup()` for aggregates; `cog_categories()`, `cog_recipes()`,
`cog_manifest()` and `cog_explain()` for metadata and provenance; and
`cog_mirror()` for a local copy of the corpus.

## Reading the corpus now works out of the box

* The package reads the published corpus over HTTPS **with no configuration**.
  Previously the default was a placeholder sentinel and no document in the
  package supplied a working URL, so a new user had no path to a session.
* Remote reads work at all. The partitioned view used a glob, and DuckDB
  cannot expand a glob over generic HTTP -- there is no directory listing to
  expand against. Partition paths are now enumerated from the corpus manifest,
  which is host-agnostic: an HTTPS mirror, a Nextcloud share and a local
  `cog_mirror()` copy all take the same path.
* Nothing is written to disk in remote mode; DuckDB fetches only the row
  groups a query needs.

## Four things to know before your first query

* **Amounts are in full US dollars.** The raw Census files report thousands;
  the verbs multiply by 1000 on the way out. Do not multiply again.
* **Multi-government aggregates disclose their coverage.** The Census is a
  complete enumeration only in years ending in 2 and 7; every other year is a
  sample. Every such result carries `provenance$coverage` with per-year
  `n_units_reporting`.
* **Absence means two different things.** Before FY2012 an absent cell means
  Census published $0; from FY2012 it means not reported. `complete = TRUE`
  labels which.
* **Series breaks reach you unasked.** Catalogued breaks intersecting your
  query appear in provenance and in `cog_explain()`.

## Known limits

* Special districts (type 4) and school districts (type 5) are out of scope.
* Per-capita rollups exclude governments with no F-33 population, which is by
  design but does silently narrow a rollup.
* `n_units_reporting` is category-conditional and is not a response rate.
* Employee-retirement (`X`) codes stop at FY2016, when those systems moved to
  the Annual Survey of Public Pensions.

# uscogdata 0.2.0

## New features

* `cog_spending()` and `cog_revenue()` accept the reserved category
  `"All Categories"`, returning one summed row per
  `(year, canonical_govid, subtype)` across every category inside the
  requested concept's subtype scope. Filtering the result to
  `spend_subtype == "operations"` gives an operating-expenditure total.
  `cog_geographic_rollup()` inherits it,
  which is the efficient way to build a geographic total — previously a
  caller had to issue one rollup per category and sum the results
  (cog-api#37).

  `"All Categories"` is not the same thing as `expenditure_concept = "total"`.
  The concept chooses which subtypes are in scope; `"All Categories"` chooses
  whether the rows inside that scope are broken out or summed.

* `cog_categories()` advertises `"All Categories"` for the expenditure and
  revenue vocabularies, so the reserved value is discoverable.

* Coverage signposting (see "Signposting now catches partially-suppressed
  categories" below) now also works in `category = "All Categories"` mode.
  The recipe-suggestion candidate query used to be scoped by `category`,
  which is never a match for the reserved `"All Categories"` value, so
  `provenance$suggestions` always came back empty there — the one mode whose
  whole point is "you cannot sum the wrong scope" was silently unable to
  signal a wrong scope. The candidate query is now scoped by the concept's
  subtype allowlist instead, symmetric with how `.build_verb_sql()` itself
  scopes the summed total: Los Angeles County FY2011, `category = "All
  Categories"` still excludes $271,589,000 of aggregate-published Public
  Welfare (`E68`), but now names `recipe = "welfare_cash_e68_wide"` to
  recover it instead of reporting zero suggestions.

## Documentation

* `cog_geographic_rollup()` and `cog_peer_compare()` now document that
  `provenance$coverage`'s `n_units_reporting` is **category-conditional** and
  is not a response rate: a government that was surveyed and genuinely spends
  nothing in the requested category is indistinguishable from one never
  surveyed (uscogdata#36).
