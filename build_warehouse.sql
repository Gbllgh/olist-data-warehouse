-- Builds the whole warehouse in order (local run without Docker).
-- Use the FULL path of this file (02_load.sql changes the working directory):
--   psql -U postgres -d olist -v datadir="C:/path/to/project/data/raw" -f "C:/path/to/project/build_warehouse.sql"
\set ON_ERROR_STOP on
\ir sql/01_raw_tables.sql
\ir sql/02_load.sql
\ir sql/03_staging.sql
\ir sql/04_dw.sql
\ir sql/05_marts.sql
\ir sql/06_tests.sql
