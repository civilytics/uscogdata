-- One row per published row of the survey years Census still marks (2023 and
-- 2024): whether the amount is an earlier year's figure carried forward, and
-- how much of it. Registered only when the manifest lists the file; see
-- .optional_table_view_files in R/views.R. A year with no rows here is
-- unknown, not fresh.
CREATE OR REPLACE VIEW carry_forward AS
SELECT *
FROM read_parquet('{url}data/carry_forward.parquet');
