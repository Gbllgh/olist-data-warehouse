-- =====================================================================
-- 03 | STAGING: types, cleaning, deduplication
-- =====================================================================

-- Orders ---------------------------------------------------------------
CREATE TABLE staging.orders AS
SELECT
    order_id,
    customer_id,
    LOWER(TRIM(order_status))                         AS order_status,
    NULLIF(order_purchase_timestamp, '')::timestamp   AS purchased_at,
    NULLIF(order_approved_at, '')::timestamp          AS approved_at,
    NULLIF(order_delivered_carrier_date, '')::timestamp  AS shipped_at,
    NULLIF(order_delivered_customer_date, '')::timestamp AS delivered_at,
    NULLIF(order_estimated_delivery_date, '')::timestamp AS estimated_delivery_at
FROM raw.orders;

-- Order items ------------------------------------------------------------
CREATE TABLE staging.order_items AS
SELECT
    order_id,
    order_item_id::int                  AS order_item_id,
    product_id,
    seller_id,
    shipping_limit_date::timestamp      AS shipping_limit_at,
    price::numeric(12,2)                AS price,
    freight_value::numeric(12,2)        AS freight_value
FROM raw.order_items;

-- Payments ---------------------------------------------------------------
CREATE TABLE staging.order_payments AS
SELECT
    order_id,
    payment_sequential::int         AS payment_sequential,
    LOWER(TRIM(payment_type))       AS payment_type,
    payment_installments::int       AS installments,
    payment_value::numeric(12,2)    AS payment_value
FROM raw.order_payments;

-- Reviews: an order can have more than one review -> keep the latest
CREATE TABLE staging.order_reviews AS
SELECT order_id, review_id, review_score, created_at, answered_at, has_comment
FROM (
    SELECT
        order_id,
        review_id,
        review_score::int                        AS review_score,
        review_creation_date::timestamp          AS created_at,
        review_answer_timestamp::timestamp       AS answered_at,
        (COALESCE(TRIM(review_comment_message), '') <> '') AS has_comment,
        ROW_NUMBER() OVER (PARTITION BY order_id
                           ORDER BY review_answer_timestamp::timestamp DESC, review_id) AS rn
    FROM raw.order_reviews
) r
WHERE rn = 1;

-- Customers --------------------------------------------------------------
CREATE TABLE staging.customers AS
SELECT
    customer_id,
    customer_unique_id,
    LPAD(customer_zip_code_prefix, 5, '0') AS zip_prefix,
    INITCAP(TRIM(customer_city))           AS city,
    UPPER(TRIM(customer_state))            AS state
FROM raw.customers;

-- Sellers ----------------------------------------------------------------
CREATE TABLE staging.sellers AS
SELECT
    seller_id,
    LPAD(seller_zip_code_prefix, 5, '0') AS zip_prefix,
    INITCAP(TRIM(seller_city))           AS city,
    UPPER(TRIM(seller_state))            AS state
FROM raw.sellers;

-- Products (with English category; missing category -> 'unknown') --------
CREATE TABLE staging.products AS
SELECT
    p.product_id,
    COALESCE(NULLIF(p.product_category_name, ''), 'unknown')                     AS category_pt,
    COALESCE(t.product_category_name_english, NULLIF(p.product_category_name, ''), 'unknown') AS category_en,
    NULLIF(p.product_photos_qty, '')::int       AS photos_qty,
    NULLIF(p.product_weight_g, '')::numeric     AS weight_g,
    NULLIF(p.product_length_cm, '')::numeric    AS length_cm,
    NULLIF(p.product_height_cm, '')::numeric    AS height_cm,
    NULLIF(p.product_width_cm, '')::numeric     AS width_cm
FROM raw.products p
LEFT JOIN raw.category_translation t
       ON t.product_category_name = p.product_category_name;

-- Geolocation: many coordinates per zip prefix -> one averaged point ------
CREATE TABLE staging.geolocation AS
SELECT
    LPAD(geolocation_zip_code_prefix, 5, '0') AS zip_prefix,
    AVG(geolocation_lat::numeric)::numeric(9,6) AS lat,
    AVG(geolocation_lng::numeric)::numeric(9,6) AS lng
FROM raw.geolocation
GROUP BY 1;
