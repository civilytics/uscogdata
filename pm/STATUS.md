# Project status

> Between the compass markers is generated. Edit the sources, not this.

<!-- compass:begin -->
<!-- compass:board -->

## Where this stands

The two data questions Civilytics Chat turned up are settled. A February 28 year end is now read as the end of February, so Harris County's fiscal years run March to February (#106). The "IG Federal", "IG State", and "IG Local" categories are documented as leaving out the totals Census reports for local governments from survey year 2022, which leaves them empty for every county, city, and township from then on; the help points to the three total recipes that give the full figure (#107). Civilytics Chat still pins the older version, so the live app shows the old February labels until its pin moves (Civilytics/cog_chat#298).

## Ready to work on next

- **#83** cog_mirror() records a file as downloaded without checking its sha256 · `ws/corpus` — nothing is blocking it; something is currently wrong
- **#89** Rollup scope notes misdescribe towns and complete county territories · `ws/api` — nothing is blocking it; something is currently wrong
- **#91** cog_mirror() should hash a file it has just copied or downloaded · `ws/corpus` — nothing is blocking it; something is currently wrong
- **#102** Check the common-function category names where the sum is formed · `ws/api` — nothing is blocking it; something is currently wrong
- **#84** Low findings from the Nov 4 reviews: version-pinned messages, unstated vintages, cog_suggestions() edges · `ws/api` — nothing is blocking it; owed work from an earlier change
- **#2** Extend population data to be households as an alternate spending denominator · `ws/corpus` — nothing is blocking it
- **#77** Expose fiscal-year timing: what months each survey year covers, per government · `ws/api` — nothing is blocking it
- **#86** Serve lineage events, and add reorganized_as for a town that became a city · `ws/corpus` — nothing is blocking it
- …and 8 more with nothing blocking them

## Workstreams

| Stream | Commits since | Open | Debt | Owes docs |
|---|---|---|---|---|
| Query verbs and results | 5 | 7 | 1 | **yes** |
| Corpus, mirror, provenance | 0 | 6 | 0 | no |
| Vignettes and guides | 3 | 1 | 1 | no |

## CI

![R-CMD-check](https://gitea.civilytics.org/Civilytics/uscogdata/actions/workflows/ci.yml/badge.svg?branch=main)
![Mirror to GitHub](https://gitea.civilytics.org/Civilytics/uscogdata/actions/workflows/mirror-github.yml/badge.svg?branch=main)

<details>
<summary>Dependency graph and detail</summary>

_Nothing blocks anything else, so there is no graph to draw._

- Marker: `1873e180` (2026-12-04)
- Commits since: 5
- Open issues: 16

</details>

<!-- compass:end -->
