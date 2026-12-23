# Project journal

Append-only, newest first. **Entries are never edited** — the value of this file is
that it records what was believed at the time, including the parts that turned out
wrong. Where things stand *today* is in `STATUS.md`, which is generated.

Four lines per entry. The analysis belongs in the issue or the decision record; this
file carries the reasoning and the pointers.

- **Why** — the driver. The one line git cannot reconstruct later.
- **Obligates** — issues this change created elsewhere. Numbers, not prose.
- **Refs** — commits, issues, decision records.

---

## 2026-12-23 · corpus · corpus version 8 published and read by 0.5.1; GitHub checks no longer run on macOS

**Why:** The last entry was written before version 8 went out; Jared then approved publishing it, and the package and the finance API both read it with version 7's numbers unchanged. GitHub had no macOS machine free for 12 of the last 40 runs and marked each whole run failed, so a red mark said nothing about the code; R-universe still checks each release on macOS.
**Obligates:** Civilytics/cog_chat#299 (the chat app now runs 0.5.1, but its corpus is still version 7)
**Refs:** f13525d, Civilytics/fbi_cde 5976502, corpus build d69bc56, Civilytics/cog_chat PR #310; roborev 13095 closed

## 2026-12-22 · corpus, api · 0.5.0 and 0.5.1 released and live in the finance API; schema version 8 accepted

**Why:** The next corpus adds a column, and every earlier release stops on it with an error, so the reader had to be released and deployed before that corpus could be published. The first real version 8 build (f722d7e) opened in 0.5.1 with every existing number unchanged from version 7.
**Obligates:** Civilytics/cog_chat#299 (the chat app needs 0.5.1 before its corpus moves to version 8)
**Refs:** #115, PR #116 (16bb7b9), v0.5.0 (b1727c9), v0.5.1 (04c49b1), Civilytics/cog-api PRs #83 and #84; roborev 13030, 13032, 7704 closed

## 2026-12-22 · api, corpus · carried-forward amounts marked; nine issues closed; code in a govid no longer runs

**Why:** About a fifth of survey year 2023 and 2024 rows are an earlier year's figure standing in for a missing filing, and no result said so. Review also found that R code in an unknown govid ran when the message printed. A missing row's meaning from 2012 on turned out to be our inference, not Census's, so #85 waits for a fuller analysis.
**Obligates:** Civilytics/cog_chat#298 (move the pin), #85 (missing-row analysis), #114 (a mirror's manifest does not match the published checksum)
**Refs:** #74, #77, #83, #84, #89, #90, #91, #102, #111, PRs #112 (63e0c39) and #113 (7f84bae), fc28e9b

## 2026-12-10 · api · a February 28 year end is the end of February; the aid categories' gap documented

**Why:** A year end of 228 made the fiscal year after a leap-year February start on February 29, so Harris County read "February 2016–February 2017". And "IG Federal", "IG State", and "IG Local" are empty for every county, city, and township from survey year 2022, because Census folds their aid into B89, C89, and D89, which the pipeline rules out of the categories. The help now says so and points to the total recipes.
**Obligates:** Civilytics/cog_chat#298 (move the pin so the live app gets the labels)
**Refs:** #106, #107, d24f18b, f6b4c6b, 43db8fc, df98bb2, PRs #109 and #110; roborev 15843, 15845, 15846, 15895 closed

## 2026-12-04 · api · calendar-time functions in use; two data gaps found from cog_chat

**Why:** PR #104's fiscal labels, calendar_year and fiscal-month real dollars are what cog_chat#264 built on. Using them on Denver and Harris County turned up a leap-day period start and an "IG Federal" category with nothing in it.
**Obligates:** #106 (now also the leap-boundary month comment, roborev 14836), #107
**Refs:** PR #104 (a503f58), Civilytics/cog_chat PR #268

## 2026-12-03 · api · a common-functions spending measure in the NSS export

**Why:** total spending mostly shows which services a city runs, so comparing cities needs a fixed list of functions. General Government is counted without its "Other and Unallocable" residual, which was 30% to 88% of the category in 11 large cities.
**Obligates:** #102 (check the category names where the sum is formed)
**Refs:** #95, #92, #99, #100, #101, a09e497, a71616e, `uscogdata@2026.12.03`

## 2026-12-02 · api · FY2022 government finances exported in the NSS standard

**Why:** the standard needs government observations. The package returns plain tables with no private dependency, so public CI passes; #96 corrected the measures' wording (primary, not direct, expenditure) and the recorded manifest hash.
**Obligates:** #95 (common-functions measure); #92 (the undocumented S flag)
**Refs:** #93, #94 (29470e9), #96, #97 (7036678), uscogdata-2026.12.02.1

## 2026-11-12 · corpus · remote sessions open in 0.4 s; fixture docs tracked; 8 names recovered upstream

**Why:** Every remote session re-requested the same file metadata and re-read the same 3 MB of metadata tables. Caching both, with the tables checked against the manifest's sha256, cut session open from 5.6 s to 0.4 s after the first session. The missing names are Census's own placeholder, so the fix, and the record of the 58 that can't be fixed, live in the pipeline.
**Obligates:** #83, #76 (waits on the next corpus publish)
**Refs:** #73, #64, 1ff6fe8, 455ae2f, 8b92ce3, census_of_governments_finance_pipeline#156 and its decision 0008

## 2026-11-04 · api · fiscal-year periods on the verbs; coverage suggestions exported (recorded 2026-11-12)

**Why:** A survey year runs up to 18 months ahead of the calendar for some governments, so `nss_time` couldn't place events against a series without knowing which months each row covers. FY1993 has no fiscal-year end for 99% of governments, and that gap is already in the Census file.
**Obligates:** #77 (the cog-api half), census_of_governments_finance_pipeline#129
**Refs:** #72, #75, #77, #78, #79, #80, b6b3e46, dc93eec, GitHub PRs 1–6

## 2026-09-30 · repo · moved out of Nextcloud; code syncs only through Gitea

**Why:** Nextcloud was syncing this repo's `.git`, which risks conflict copies inside
it and stalls the client's cold scan across dozens of repos. Nothing untracked is
data, so nothing is linked (`--no-data`); the move changed no test result (1,101
pass, 2 skip before and after).
**Obligates:** #73, #74
**Refs:** 4bedf85 (ci/apt-https pushed to clear the move's preflight), 63b421a

## 2026-09-09 · ci · Linux R-CMD-check legs unblocked (recorded 2026-09-30)

**Why:** GitHub's ubuntu-latest image carries a google-chrome apt source that
intermittently fails its own hash check, and setup-r's `apt-get update` died on it for
every R version; the source is now found by URL and removed, and the step fails
loudly if it survives.
**Obligates:** (none)
**Refs:** d83301b, d1165a5

## 2026-09-09 · model · #36 coverage counter finished, two bugs caught before merge

**Why:** the drafted n_units_collected fix (uncommitted) derived its candidate
cohort from category-filtered results instead of the caller's full expected
cohort, and hardcoded a view name absent below schema_version 5 -- both
silent on the fixture, both would have shipped without an independent review
pass before merge.
**Obligates:** #72
**Refs:** #36, b41d5ee, PR#71

## 2026-09-09 · model · #33/#34 split into independently-tested commits

**Why:** #33's own branch had its tests sitting uncommitted, and quietly bundled
a behavior change (#34) into what its commit message called a pure refactor;
splitting them let each pass CI with its own tests instead of merging on a
false "tests pass" claim.
**Obligates:** (none)
**Refs:** #33, #34, 0c7c7eb, 392643b, d0d724c, 9f5cd98, PR#69, PR#70
