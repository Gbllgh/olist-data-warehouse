-- =====================================================================
-- 04 | DATA WAREHOUSE: star schema with surrogate keys
--
--   dim_date, dim_customer, dim_seller, dim_product
--   fact_order_items  (grain: one product line in one order)
--   fact_orders       (grain: one order - payments, delivery, review)
-- =====================================================================

-- dim_date -------------------------------------------------------------
CREATE TABLE dw.dim_date AS
SELECT
    TO_CHAR(d, 'YYYYMMDD')::int          AS date_key,
    d::date                              AS date,
    EXTRACT(YEAR FROM d)::int            AS year,
    EXTRACT(QUARTER FROM d)::int         AS quarter,
    EXTRACT(MONTH FROM d)::int           AS month,
    TO_CHAR(d, 'YYYY-MM')                AS year_month,
    TO_CHAR(d, 'Mon')                    AS month_name,
    EXTRACT(ISODOW FROM d)::int          AS weekday_num,
    TO_CHAR(d, 'Dy')                     AS weekday_name,
    EXTRACT(ISODOW FROM d) IN (6, 7)     AS is_weekend
FROM generate_series(
        (SELECT DATE_TRUNC('year', MIN(purchased_at)) FROM staging.orders),
        (SELECT MAX(GREATEST(purchased_at, estimated_delivery_at, delivered_at)) FROM staging.orders),
        INTERVAL '1 day') AS d;
ALTER TABLE dw.dim_date ADD PRIMARY KEY (date_key);

-- dim_customer: one row per real person (customer_unique_id) -------------
-- In Olist, customer_id changes on every order; customer_unique_id identifies the person.
CREATE TABLE dw.dim_customer AS
SELECT
    ROW_NUMBER() OVER (ORDER BY customer_unique_id)::int AS customer_key,
    customer_unique_id,
    zip_prefix, city, state, lat, lng
FROM (
    SELECT DISTINCT ON (c.customer_unique_id)
           c.customer_unique_id, c.zip_prefix, c.city, c.state, g.lat, g.lng
    FROM staging.customers c
    JOIN staging.orders o ON o.customer_id = c.customer_id
    LEFT JOIN staging.geolocation g ON g.zip_prefix = c.zip_prefix
    ORDER BY c.customer_unique_id, o.purchased_at DESC   -- latest known address
) x;
ALTER TABLE dw.dim_customer ADD PRIMARY KEY (customer_key);

-- dim_seller -------------------------------------------------------------
CREATE TABLE dw.dim_seller AS
SELECT
    ROW_NUMBER() OVER (ORDER BY s.seller_id)::int AS seller_key,
    s.seller_id, s.zip_prefix, s.city, s.state, g.lat, g.lng
FROM staging.sellers s
LEFT JOIN staging.geolocation g ON g.zip_prefix = s.zip_prefix;
ALTER TABLE dw.dim_seller ADD PRIMARY KEY (seller_key);

-- dim_product ------------------------------------------------------------
CREATE TABLE dw.dim_product AS
SELECT
    ROW_NUMBER() OVER (ORDER BY product_id)::int AS product_key,
    product_id, category_pt, category_en, photos_qty, weight_g,
    (length_cm * height_cm * width_cm)            AS volume_cm3,
    CASE
        WHEN weight_g IS NULL    THEN 'unknown'
        WHEN weight_g < 500      THEN 'light (<0.5kg)'
        WHEN weight_g < 5000     THEN 'medium (0.5-5kg)'
        ELSE                          'heavy (5kg+)'
    END AS weight_class
FROM staging.products;
ALTER TABLE dw.dim_product ADD PRIMARY KEY (product_key);

-- helper: order -> customer_key -------------------------------------------
CREATE TEMP TABLE order_customer AS
SELECT o.order_id, dc.customer_key
FROM staging.orders o
JOIN staging.customers c   ON c.customer_id = o.customer_id
JOIN dw.dim_customer dc    ON dc.customer_unique_id = c.customer_unique_id;

-- fact_order_items -------------------------------------------------------
CREATE TABLE dw.fact_order_items AS
SELECT
    i.order_id,                                         -- degenerate dimension
    i.order_item_id,
    TO_CHAR(o.purchased_at, 'YYYYMMDD')::int  AS purchase_date_key,
    oc.customer_key,
    ds.seller_key,
    dp.product_key,
    o.order_status,
    i.price,
    i.freight_value,
    i.price + i.freight_value                 AS total_value
FROM staging.order_items i
JOIN staging.orders o     ON o.order_id = i.order_id
JOIN order_customer oc    ON oc.order_id = i.order_id
JOIN dw.dim_seller ds     ON ds.seller_id = i.seller_id
JOIN dw.dim_product dp    ON dp.product_id = i.product_id;
ALTER TABLE dw.fact_order_items ADD PRIMARY KEY (order_id, order_item_id);

-- fact_orders ------------------------------------------------------------
CREATE TABLE dw.fact_orders AS
WITH items AS (
    SELECT order_id, COUNT(*) AS items_qty, SUM(price) AS items_value, SUM(freight_value) AS freight_value
    FROM staging.order_items GROUP BY order_id
),
pay AS (
    SELECT order_id,
           SUM(payment_value)                                          AS payment_value,
           MAX(installments)                                           AS max_installments,
           (ARRAY_AGG(payment_type ORDER BY payment_value DESC))[1]    AS main_payment_type,
           COUNT(DISTINCT payment_type)                                AS payment_methods_qty
    FROM staging.order_payments GROUP BY order_id
)
SELECT
    o.order_id,
    TO_CHAR(o.purchased_at, 'YYYYMMDD')::int              AS purchase_date_key,
    oc.customer_key,
    o.order_status,
    COALESCE(i.items_qty, 0)                              AS items_qty,
    COALESCE(i.items_value, 0)                            AS items_value,
    COALESCE(i.freight_value, 0)                          AS freight_value,
    p.payment_value,
    p.main_payment_type,
    p.max_installments,
    p.payment_methods_qty,
    -- delivery metrics (only for delivered orders)
    ROUND(EXTRACT(EPOCH FROM (o.delivered_at - o.purchased_at)) / 86400, 1)          AS delivery_days,
    ROUND(EXTRACT(EPOCH FROM (o.estimated_delivery_at - o.purchased_at)) / 86400, 1) AS promised_days,
    CASE WHEN o.delivered_at IS NULL THEN NULL
         ELSE o.delivered_at::date > o.estimated_delivery_at::date END              AS is_late,
    r.review_score,
    r.has_comment
FROM staging.orders o
JOIN order_customer oc            ON oc.order_id = o.order_id
LEFT JOIN items i                 ON i.order_id = o.order_id
LEFT JOIN pay p                   ON p.order_id = o.order_id
LEFT JOIN staging.order_reviews r ON r.order_id = o.order_id;
ALTER TABLE dw.fact_orders ADD PRIMARY KEY (order_id);

-- foreign keys (documentation + integrity) ---------------------------------
ALTER TABLE dw.fact_order_items
    ADD FOREIGN KEY (purchase_date_key) REFERENCES dw.dim_date (date_key),
    ADD FOREIGN KEY (customer_key)      REFERENCES dw.dim_customer (customer_key),
    ADD FOREIGN KEY (seller_key)        REFERENCES dw.dim_seller (seller_key),
    ADD FOREIGN KEY (product_key)       REFERENCES dw.dim_product (product_key),
    ADD FOREIGN KEY (order_id)          REFERENCES dw.fact_orders (order_id);

ALTER TABLE dw.fact_orders
    ADD FOREIGN KEY (purchase_date_key) REFERENCES dw.dim_date (date_key),
    ADD FOREIGN KEY (customer_key)      REFERENCES dw.dim_customer (customer_key);

CREATE INDEX ON dw.fact_order_items (purchase_date_key);
CREATE INDEX ON dw.fact_order_items (product_key);
CREATE INDEX ON dw.fact_order_items (seller_key);
CREATE INDEX ON dw.fact_orders (purchase_date_key);
