-- =====================================================================
-- 02 | LOAD the 9 Olist CSVs into the raw layer (psql script)
--
-- Docker: files are mounted at /data (default below).
-- Local:  psql -d olist -v datadir="C:/path/to/data/raw" -f sql/02_load.sql
-- =====================================================================

\if :{?datadir}
\else
    \set datadir /data
\endif
\cd :datadir

\copy raw.customers            FROM 'olist_customers_dataset.csv'          WITH (FORMAT csv, HEADER true)
\copy raw.geolocation          FROM 'olist_geolocation_dataset.csv'        WITH (FORMAT csv, HEADER true)
\copy raw.order_items          FROM 'olist_order_items_dataset.csv'        WITH (FORMAT csv, HEADER true)
\copy raw.order_payments       FROM 'olist_order_payments_dataset.csv'     WITH (FORMAT csv, HEADER true)
\copy raw.order_reviews        FROM 'olist_order_reviews_dataset.csv'      WITH (FORMAT csv, HEADER true)
\copy raw.orders               FROM 'olist_orders_dataset.csv'             WITH (FORMAT csv, HEADER true)
\copy raw.products             FROM 'olist_products_dataset.csv'           WITH (FORMAT csv, HEADER true)
\copy raw.sellers              FROM 'olist_sellers_dataset.csv'            WITH (FORMAT csv, HEADER true)
\copy raw.category_translation FROM 'product_category_name_translation.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8')

-- the translation file starts with a UTF-8 BOM on some downloads
UPDATE raw.category_translation
SET product_category_name = regexp_replace(product_category_name, '^\uFEFF', '');

SELECT 'customers' AS tbl, COUNT(*) FROM raw.customers
UNION ALL SELECT 'geolocation',  COUNT(*) FROM raw.geolocation
UNION ALL SELECT 'order_items',  COUNT(*) FROM raw.order_items
UNION ALL SELECT 'payments',     COUNT(*) FROM raw.order_payments
UNION ALL SELECT 'reviews',      COUNT(*) FROM raw.order_reviews
UNION ALL SELECT 'orders',       COUNT(*) FROM raw.orders
UNION ALL SELECT 'products',     COUNT(*) FROM raw.products
UNION ALL SELECT 'sellers',      COUNT(*) FROM raw.sellers
UNION ALL SELECT 'translation',  COUNT(*) FROM raw.category_translation;
