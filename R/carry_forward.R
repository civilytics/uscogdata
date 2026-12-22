# R/carry_forward.R
#
# Which amounts Census carried forward from an earlier year (uscogdata#111).
#
# Census fills a missing filing with an earlier year's figure. In survey years
# 2023 and 2024 that is about a fifth of the published rows, and nothing in
# `long` marks them. The corpus publishes the marker as carry_forward.parquet,
# with one row for every row those years publish. For any other year, and on a
# corpus published before 2026-12-14, the answer is unknown: NA, never FALSE.

.CARRY_FORWARD_TABLE <- "carry_forward.parquet"

#' How much of each result row Census carried forward from an earlier year.
#'
#' Looked up from the item codes the row sums (`codes_included`), which are the
#' published codes in every marked year. A row with any code the table does not
#' hold is unknown.
#'
#' @param result A verb result with `canonical_govid`, `year`,
#'   `codes_included` and `amt_nominal`.
#' @return List: `available` (does the corpus publish the table), `years`
#'   (survey years it marks), and per row `carried_forward` (`TRUE` where no
#'   code has data from the survey year), `share` (earlier years' share of the
#'   nominal amount, `NA` where the amount is 0) and `any_earlier`.
#' @noRd
.carry_forward_for <- function(result, con) {
  n <- nrow(result)
  out <- list(available = FALSE, years = integer(0),
              carried_forward = rep(NA, n), share = rep(NA_real_, n),
              any_earlier = rep(NA, n))
  if (!.corpus_has_table(.uscogdata_env$manifest, .CARRY_FORWARD_TABLE)) {
    return(out)
  }
  out$available <- TRUE
  out$years <- as.integer(DBI::dbGetQuery(
    con, "SELECT DISTINCT year FROM carry_forward ORDER BY year")$year)
  rows <- which(result$year %in% out$years & !is.na(result$codes_included))
  if (length(rows) == 0L) return(out)

  marks <- DBI::dbGetQuery(con, sprintf(
    "SELECT canonical_govid, year, item_code, carried_forward, amt_earlier_years
     FROM carry_forward
     WHERE canonical_govid IN (%s) AND year IN (%s)",
    .sql_lit_chr(unique(result$canonical_govid[rows])),
    paste(unique(as.integer(result$year[rows])), collapse = ",")
  ))
  codes <- strsplit(result$codes_included[rows], ",", fixed = TRUE)
  row <- rep(rows, lengths(codes))
  m <- match(paste(result$canonical_govid[row], result$year[row], unlist(codes)),
             paste(marks$canonical_govid, marks$year, marks$item_code))
  # One rowsum() over every code: about 200,000 for a national city frame.
  sums <- rowsum(cbind(
    unmatched = is.na(m),
    fresh     = !marks$carried_forward[m],
    earlier   = marks$amt_earlier_years[m],
    n_earlier = marks$amt_earlier_years[m] != 0
  ), row)
  known <- sums[, "unmatched"] == 0
  keep <- as.integer(rownames(sums))[known]
  sums <- sums[known, , drop = FALSE]
  amt <- result$amt_nominal[keep]
  out$carried_forward[keep] <- unname(sums[, "fresh"] == 0)
  out$any_earlier[keep] <- unname(sums[, "n_earlier"] > 0)
  out$share[keep] <- unname(
    ifelse(amt == 0, NA_real_, sums[, "earlier"] * 1000 / amt)
  )
  out
}

#' The `notes` text for each row, `NA` where there is nothing to say.
#' @noRd
.carry_forward_notes <- function(cf) {
  out <- rep(NA_character_, length(cf$carried_forward))
  whole <- cf$carried_forward %in% TRUE
  part <- !whole & cf$any_earlier %in% TRUE
  out[whole] <- "Census estimate carried forward from an earlier year"
  # Negative amounts can put the share outside 0 to 1, where a percentage
  # would mislead. A share of 1 here is earlier-year money beside a code filed
  # fresh as $0.
  pct <- cf$share[part]
  usable <- !is.na(pct) & pct > 0 & pct < 1
  size <- rep("Part", length(pct))
  size[usable] <- ifelse(
    pct[usable] < 0.005, "Less than 1%",
    ifelse(pct[usable] >= 0.995, "More than 99%",
           sprintf("%.0f%%", 100 * pct[usable]))
  )
  size[!is.na(pct) & abs(pct - 1) < 1e-9] <- "All"
  out[part] <- paste(size, "of this amount is carried forward from an earlier year")
  out
}

#' The opt-in columns, appended after every other column.
#' @noRd
.attach_carry_forward <- function(result, cf) {
  result$carried_forward <- cf$carried_forward
  result$share_earlier_years <- cf$share
  result
}

#' The `carry_forward` provenance block, on every money and holdings result.
#' A verb that drops rows from another verb's result rebuilds it, so the counts
#' describe the rows returned.
#' @noRd
.carry_forward_provenance <- function(cf) {
  whole <- cf$carried_forward %in% TRUE
  list(
    available = cf$available,
    years_marked = cf$years,
    rows_carried_forward = sum(whole),
    rows_partly_earlier = sum(!whole & cf$any_earlier %in% TRUE),
    rows_unknown = sum(is.na(cf$carried_forward))
  )
}

#' Validate one of the verbs' `TRUE`/`FALSE` column switches.
#' @noRd
.validate_flag_arg <- function(x, arg) {
  if (!is.logical(x) || length(x) != 1L || is.na(x)) {
    cli::cli_abort("{.arg {arg}} must be {.code TRUE} or {.code FALSE}.")
  }
  invisible(x)
}
