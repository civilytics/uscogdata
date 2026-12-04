# Project status

> Between the compass markers is generated. Edit the sources, not this.

<!-- compass:begin -->
<!-- compass:board -->

## Where this stands

uscogdata's calendar-time functions (fiscal-year labels, calendar_year, and real dollars by each year's own months) are merged and in use by Civilytics Chat. Using them turned up two data questions to settle: a February 28 year end that starts the next period on February 29 (#106), and an "IG Federal" category that is empty for Denver in survey years 2022–2023 because Census codes all of that aid as B89 (#107).

## Ready to work on next

- **#83** cog_mirror() records a file as downloaded without checking its sha256 · `ws/corpus` — nothing is blocking it; something is currently wrong
- **#89** Rollup scope notes misdescribe towns and complete county territories · `ws/api` — nothing is blocking it; something is currently wrong
- **#91** cog_mirror() should hash a file it has just copied or downloaded · `ws/corpus` — nothing is blocking it; something is currently wrong
- **#102** Check the common-function category names where the sum is formed · `ws/api` — nothing is blocking it; something is currently wrong
- **#84** Low findings from the Nov 4 reviews: version-pinned messages, unstated vintages, cog_suggestions() edges · `ws/api` — nothing is blocking it; owed work from an earlier change
- **#2** Extend population data to be households as an alternate spending denominator · `ws/corpus` — nothing is blocking it
- **#77** Expose fiscal-year timing: what months each survey year covers, per government · `ws/api` — nothing is blocking it
- **#86** Serve lineage events, and add reorganized_as for a town that became a city · `ws/corpus` — nothing is blocking it
- …and 10 more with nothing blocking them

## Workstreams

| Stream | Commits since | Open | Debt | Owes docs |
|---|---|---|---|---|
| Query verbs and results | 8 | 7 | 1 | **yes** |
| Corpus, mirror, provenance | 3 | 6 | 0 | no |
| Vignettes and guides | 5 | 1 | 1 | no |

## CI

![R-CMD-check](https://gitea.civilytics.org/Civilytics/uscogdata/actions/workflows/ci.yml/badge.svg?branch=main)
![Mirror to GitHub](https://gitea.civilytics.org/Civilytics/uscogdata/actions/workflows/mirror-github.yml/badge.svg?branch=main)

<details>
<summary>Dependency graph and detail</summary>

_Nothing blocks anything else, so there is no graph to draw._

- Marker: `60fd051d` (2026-12-03)
- Commits since: 17
- Open issues: 18

</details>

<!-- compass:end -->
