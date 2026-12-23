# Project status

> Between the compass markers is generated. Edit the sources, not this.

<!-- compass:begin -->
<!-- compass:board -->

## Where this stands

Version 0.5.1 is released, on R-universe, and running in the public finance API and the Civilytics Chat beta. The newest corpus, version 8, is published, and the package and the API read it with every existing number unchanged. Results now say when an amount is an earlier year's figure that Census carried forward, which is about a fifth of survey year 2023 and 2024 rows. Civilytics Chat still uses version 7 data; moving it to version 8 is the next step there (Civilytics/cog_chat#299). How to total a territory when a government has no row is still set aside until the evidence is stronger (#85).

## Ready to work on next

- **#2** Extend population data to be households as an alternate spending denominator · `ws/corpus` — nothing is blocking it
- **#86** Serve lineage events, and add reorganized_as for a town that became a city · `ws/corpus` — nothing is blocking it
- **#87** Record which level of government is the main provider of a category, by state and years · `ws/corpus` — nothing is blocking it
- **#52** Release 11/11: design the data-correction intake (deferred; gates the API announcement) · `ws/corpus` — waiting on a person, not on other work

## Later, deliberately

- **#114** cog_mirror() writes a manifest.json that does not match the published file's SHA-256 · `ws/corpus` — set aside on purpose
- **#105** Correct Census fiscal year ends that a government's own reports contradict · `ws/corpus` — set aside on purpose
- **#103** Consider calendar-year totals estimated by splitting fiscal years by month · `ws/api` — set aside on purpose
- **#88** Estimate spending between census years (parked) · `ws/api` — set aside on purpose
- **#85** Decide what a government's missing row contributes to a cohort sum · `ws/api` — set aside on purpose

## Workstreams

| Stream | Commits since | Open | Debt | Owes docs |
|---|---|---|---|---|
| Query verbs and results | 0 | 3 | 0 | no |
| Corpus, mirror, provenance | 0 | 6 | 0 | no |
| Vignettes and guides | 0 | 0 | 0 | no |

## CI

![R-CMD-check](https://gitea.civilytics.org/Civilytics/uscogdata/actions/workflows/ci.yml/badge.svg?branch=main)
![Mirror to GitHub](https://gitea.civilytics.org/Civilytics/uscogdata/actions/workflows/mirror-github.yml/badge.svg?branch=main)

<details>
<summary>Dependency graph and detail</summary>

_Nothing blocks anything else, so there is no graph to draw._

- Marker: `1f31c0d7` (2026-12-23)
- Commits since: 1
- Open issues: 9

</details>

<!-- compass:end -->
