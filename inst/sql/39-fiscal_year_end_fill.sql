-- Blank fiscal year ends (all in FY1993) whose neighboring survey years are
-- both valid and agree. Read by .display_history() as evidence for a borrowed
-- year end; it never replaces long.fiscal_year_end. Registered only when the
-- manifest lists the file; see .optional_table_view_files in R/views.R.
CREATE OR REPLACE VIEW fiscal_year_end_fill AS
SELECT *
FROM read_parquet('{url}data/fiscal_year_end_fill.parquet');
