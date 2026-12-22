# Census fills a missing FY2023 or FY2024 filing with an earlier year's figure.
# The corpus says which amounts in carry_forward.parquet (#111).
# with_estimate_tables_corpus() documents the corpus these tests read.

broward <- "121011212191"

test_that("a carried-forward amount says so in its notes, with no argument", {
  skip_if_no_corpus()
  with_estimate_tables_corpus({
    r <- cog_spending(broward, c(2020L, 2023L), "Police")
    ops <- r[r$spend_subtype == "operations", ]
    expect_match(ops$notes[ops$year == 2023], "carried forward from an earlier year")
    expect_equal(ops$notes[ops$year == 2020], "")
    # Police capital was filed fresh in 2023.
    expect_equal(unique(r$notes[r$year == 2023 & r$spend_subtype == "capital"]), "")
    # The columns are opt-in.
    expect_false(any(c("carried_forward", "share_earlier_years") %in% names(r)))
  })
})

test_that("an amount partly from an earlier year gives the share", {
  skip_if_no_corpus()
  with_estimate_tables_corpus({
    r <- cog_revenue(broward, 2023L, "Property Tax", carry_forward = TRUE)
    expect_equal(r$codes_included, "T01")
    expect_equal(r$share_earlier_years, 0.25)
    expect_false(r$carried_forward)
    expect_match(r$notes, "25% of this amount is carried forward")
  })
})

test_that("a summed amount weighs its codes by dollars", {
  skip_if_no_corpus()
  with_estimate_tables_corpus({
    r <- cog_spending(broward, 2023L, carry_forward = TRUE)
    ops <- r[r$spend_subtype == "operations", ]
    police <- ops[ops$category == "Police", ]
    expect_true(police$carried_forward)
    expect_equal(police$share_earlier_years, 1)
    # Of General Government's codes only E23, $98,467,000, is carried forward.
    general <- ops[ops$category == "General Government", ]
    expect_match(general$codes_included, "E23,")
    expect_false(general$carried_forward)
    expect_equal(general$share_earlier_years, 98467000 / general$amt_nominal)
  })
})

test_that("a year or a code with no marker is unknown, never fresh", {
  skip_if_no_corpus()
  with_estimate_tables_corpus({
    r <- cog_spending(broward, c(2020L, 2023L), c("Police", "Corrections"),
                      carry_forward = TRUE)
    expect_true(all(is.na(r$carried_forward[r$year == 2020])))
    expect_true(all(is.na(r$share_earlier_years[r$year == 2020])))
    e04 <- r[r$year == 2023 & grepl("E04", r$codes_included), ]
    expect_gt(nrow(e04), 0L)
    expect_true(all(is.na(e04$carried_forward)))
  })
})

test_that("provenance counts the carried-forward rows and cog_explain() prints them", {
  skip_if_no_corpus()
  with_estimate_tables_corpus({
    r <- cog_spending(broward, c(2020L, 2023L), "Police")
    cf <- attr(r, "provenance")$carry_forward
    expect_true(cf$available)
    expect_equal(cf$years_marked, 2023L)
    expect_equal(cf$rows_carried_forward, 1L)
    expect_equal(cf$rows_partly_earlier, 0L)
    expect_equal(cf$rows_unknown, sum(r$year == 2020))
    printed <- paste(cli::cli_fmt(cog_explain(r)), collapse = " ")
    expect_match(printed, "Carried-forward estimates")
  })
})

test_that("holdings and recipes carry the marker too", {
  skip_if_no_corpus()
  with_estimate_tables_corpus({
    b <- suppressMessages(cog_balances(broward, 2023L, carry_forward = TRUE))
    # W61, $2,741,484,000, is summed with codes that were filed fresh.
    w61 <- b[grepl("W61", b$codes_included), ]
    expect_equal(w61$share_earlier_years, 2741484000 / w61$amt_nominal)
    expect_equal(attr(b, "provenance")$carry_forward$rows_partly_earlier, 1L)

    rc <- cog_spending(broward, 2023L, recipe = "corrections_combined",
                       carry_forward = TRUE)
    expect_true(all(is.na(rc$carried_forward)))  # its E04 has no marker
  })
})

test_that("the share is of nominal dollars, whatever else is requested", {
  skip_if_no_corpus()
  with_estimate_tables_corpus({
    r <- cog_revenue(broward, 2023L, "Property Tax", per_capita = TRUE,
                     adjust_to_year = 2020L, fiscal_period = TRUE,
                     carry_forward = TRUE)
    expect_equal(r$share_earlier_years, 0.25)
    expect_equal(utils::tail(names(r), 2), c("carried_forward", "share_earlier_years"))
  })
})

test_that("rollups and peer comparisons pass the note on", {
  skip_if_no_corpus()
  with_estimate_tables_corpus({
    roll <- cog_geographic_rollup(list(county = broward), "Police", 2023L)
    expect_true(any(grepl("carried forward", roll$notes)))
    expect_equal(attr(roll, "provenance")$carry_forward$rows_carried_forward, 1L)
  })
})

test_that("a rollup that drops no rows looks the markers up once", {
  skip_if_no_corpus()
  with_estimate_tables_corpus({
    real <- .carry_forward_for
    n <- 0L
    local_mocked_bindings(.carry_forward_for = function(...) {
      n <<- n + 1L
      real(...)
    })
    roll <- cog_geographic_rollup(list(county = broward), "Police", 2023L)
    expect_equal(n, 1L)
    expect_equal(attr(roll, "provenance")$carry_forward$rows_carried_forward, 1L)
  })
})

test_that("rollup and peer counts cover only the rows returned", {
  skip_if_no_corpus()
  # Broward has no 1999 rows, so a balanced panel over 1999 and 2023 is empty.
  with_estimate_tables_corpus({
    total <- function(x) {
      cf <- attr(x, "provenance")$carry_forward
      cf$rows_carried_forward + cf$rows_partly_earlier + cf$rows_unknown
    }
    roll <- cog_geographic_rollup(list(county = broward), "Police",
                                  c(1999L, 2023L), coverage = "consistent")
    expect_equal(nrow(roll), 0L)
    expect_equal(total(roll), 0L)
    # The target is exempt from balancing; the peer, Georgia, is dropped.
    peers <- cog_peer_compare(broward, "130000226087", "Police", c(1999L, 2023L),
                              per_capita = FALSE, coverage = "consistent")
    expect_equal(attr(peers, "provenance")$carry_forward$rows_carried_forward, 1L)
  })
})

test_that("a corpus without the table still answers, and says the marker is missing", {
  skip_if_no_corpus()
  with_estimate_tables_corpus(tables = FALSE, {
    r <- cog_spending(broward, 2023L, "Police", carry_forward = TRUE)
    expect_gt(nrow(r), 0L)
    expect_true(all(is.na(r$carried_forward)))
    expect_equal(unique(r$notes), "")
    expect_false(attr(r, "provenance")$carry_forward$available)
  })
})

test_that("an empty result keeps the opt-in columns' types", {
  skip_if_no_corpus()
  with_estimate_tables_corpus({
    r <- cog_spending(broward, 1999L, "Police", carry_forward = TRUE)
    expect_equal(nrow(r), 0L)
    expect_type(r$carried_forward, "logical")
    expect_type(r$share_earlier_years, "double")
  })
})

test_that("the note gives a percentage only where one is meaningful", {
  notes <- .carry_forward_notes(list(
    carried_forward = c(FALSE, FALSE, FALSE, FALSE, FALSE, NA, FALSE),
    any_earlier     = c(TRUE, TRUE, TRUE, TRUE, FALSE, NA, TRUE),
    # Netting against negative amounts can give a share above 1 or, where the
    # total is 0, none.
    # The last row is all earlier-year money beside a code filed fresh as $0.
    share           = c(0.001, 0.999, 1.4, NA, 0, NA, 1)
  ))
  expect_equal(sub(" of this amount.*", "", notes),
               c("Less than 1%", "More than 99%", "Part", "Part", NA, NA, "All"))
})

test_that("carry_forward must be TRUE or FALSE", {
  expect_error(cog_spending(broward, 2023L, carry_forward = NA), "carry_forward")
  expect_error(cog_balances(broward, 2023L, carry_forward = "yes"), "carry_forward")
})

# --- FY1993-style filled year ends -------------------------------------------

test_that("a borrowed year end says whether the years on both sides agree", {
  skip_if_no_corpus()
  with_estimate_tables_corpus({
    l <- cog_fiscal_label(c(broward, "130000226087"), c(2011L, 2012L))
    b <- l[l$year == 2012, ]
    # Still "borrowed": consumers draw anything else as a reported year end.
    expect_equal(b$year_end_source, c("borrowed", "borrowed"))
    # Georgia's 2012 is in a filled year but not in the table, so its
    # neighbors are missing or disagree.
    expect_equal(b$neighbors_agree, c(TRUE, FALSE))
    expect_true(all(is.na(l$neighbors_agree[l$year == 2011])))
    # The period functions still never borrow.
    expect_true(is.na(cog_fiscal_periods(broward, 2012L)$period_end))
  })
})

test_that("without the table a borrowed year end's neighbors are unknown", {
  skip_if_no_corpus()
  with_estimate_tables_corpus(tables = FALSE, {
    l <- cog_fiscal_label(broward, 2012L)
    expect_equal(l$year_end_source, "borrowed")
    expect_identical(l$neighbors_agree, NA)
  })
})
