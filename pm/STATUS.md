# Project status

> Between the compass markers is generated. Edit the sources, not this.

<!-- compass:begin -->
<!-- compass:board -->

## Where this stands

The NSS export now carries a third summed measure, `exp_common_functions`: the spending of ten functions most city governments perform, for comparing cities that run different sets of services. It counts General Government without the residual "Other and Unallocable". Release `uscogdata@2026.12.03` holds it for fiscal year 2022, with every earlier figure unchanged. The `impute_flag` codes are now defined from the Census documentation. One small follow-up is open on where the category names are checked.

## Ready to work on next

- **#83** cog_mirror() records a file as downloaded without checking its sha256 · `ws/corpus` — nothing is blocking it; something is currently wrong
- **#89** Rollup scope notes misdescribe towns and complete county territories · `ws/api` — nothing is blocking it; something is currently wrong
- **#91** cog_mirror() should hash a file it has just copied or downloaded · `ws/corpus` — nothing is blocking it; something is currently wrong
- **#102** Check the common-function category names where the sum is formed · `ws/api` — nothing is blocking it; something is currently wrong
- **#84** Low findings from the Nov 4 reviews: version-pinned messages, unstated vintages, cog_suggestions() edges · `ws/api` — nothing is blocking it; owed work from an earlier change
- **#2** Extend population data to be households as an alternate spending denominator · `ws/corpus` — nothing is blocking it
- **#77** Expose fiscal-year timing: what months each survey year covers, per government · `ws/api` — nothing is blocking it
- **#86** Serve lineage events, and add reorganized_as for a town that became a city · `ws/corpus` — nothing is blocking it
- …and 6 more with nothing blocking them

## Workstreams

| Stream | Commits since | Open | Debt | Owes docs |
|---|---|---|---|---|
| Query verbs and results | 0 | 6 | 1 | no |
| Corpus, mirror, provenance | 0 | 6 | 0 | no |
| Vignettes and guides | 3 | 1 | 1 | no |

## CI

![R-CMD-check](https://gitea.civilytics.org/Civilytics/uscogdata/actions/workflows/ci.yml/badge.svg?branch=main)
![Mirror to GitHub](https://gitea.civilytics.org/Civilytics/uscogdata/actions/workflows/mirror-github.yml/badge.svg?branch=main)

<details>
<summary>Dependency graph and detail</summary>

_Nothing blocks anything else, so there is no graph to draw._

- Marker: `08e9c3d8` (2026-12-02)
- Commits since: 5
- Open issues: 14

</details>

<!-- compass:end -->
