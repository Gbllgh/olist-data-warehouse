-- =====================================================================
-- 05 | MARTS: business-ready views on top of the star schema
-- =====================================================================

-- Monthly sales KPIs ---------------------------------------------------
CREATE OR REPLACE VIEW marts.monthly_sales AS
SELECT
    d.year_month,
    COUNT(*)                                        AS orders,
    COUNT(DISTINCT f.customer_key)                  AS customers,
    SUM(f.items_value)                              AS gmv,
    ROUND(SUM(f.items_value) / COUNT(*), 2)         AS avg_ticket,
    ROUND(100.0 * SUM(f.freight_value) / NULLIF(SUM(f.items_value), 0), 1) AS freight_pct_of_gmv
FROM dw.fact_orders f
JOIN dw.dim_date d ON d.date_key = f.purchase_date_key
WHERE f.order_status NOT IN ('canceled', 'unavailable')
GROUP BY d.year_month
ORDER BY d.year_month;

-- Category performance ---------------------------------------------------
CREATE OR REPLACE VIEW marts.category_performance AS
SELECT
    p.category_en                                   AS category,
    COUNT(DISTINCT i.order_id)                      AS orders,
    SUM(i.price)                                    AS revenue,
    ROUND(AVG(i.price), 2)                          AS avg_price,
    ROUND(100.0 * SUM(i.freight_value) / NULLIF(SUM(i.price), 0), 1) AS freight_pct,
    ROUND(AVG(o.review_score), 2)                   AS avg_review,
    ROUND(100.0 * AVG(o.is_late::int), 1)           AS late_pct
FROM dw.fact_order_items i
JOIN dw.dim_product p  ON p.product_key = i.product_key
JOIN dw.fact_orders o  ON o.order_id = i.order_id
WHERE i.order_status NOT IN ('canceled', 'unavailable')
GROUP BY p.category_en
ORDER BY revenue DESC;

-- Seller scorecard (sellers with at least 10 orders) -----------------------
CREATE OR REPLACE VIEW marts.seller_scorecard AS
SELECT
    s.seller_id,
    s.state,
    COUNT(DISTINCT i.order_id)                      AS orders,
    SUM(i.price)                                    AS revenue,
    ROUND(AVG(o.review_score), 2)                   AS avg_review,
    ROUND(100.0 * AVG(o.is_late::int), 1)           AS late_pct,
    RANK() OVER (ORDER BY SUM(i.price) DESC)        AS revenue_rank
FROM dw.fact_order_items i
JOIN dw.dim_seller s  ON s.seller_key = i.seller_key
JOIN dw.fact_orders o ON o.order_id = i.order_id
WHERE i.order_status = 'delivered'
GROUP BY s.seller_id, s.state
HAVING COUNT(DISTINCT i.order_id) >= 10;

-- Delivery performance by customer state -----------------------------------
CREATE OR REPLACE VIEW marts.delivery_by_state AS
SELECT
    c.state,
    COUNT(*)                                        AS delivered_orders,
    ROUND(AVG(f.delivery_days), 1)                  AS avg_delivery_days,
    ROUND(AVG(f.promised_days), 1)                  AS avg_promised_days,
    ROUND(100.0 * AVG(f.is_late::int), 1)           AS late_pct,
    ROUND(AVG(f.review_score), 2)                   AS avg_review
FROM dw.fact_orders f
JOIN dw.dim_customer c ON c.customer_key = f.customer_key
WHERE f.order_status = 'delivered' AND f.delivery_days IS NOT NULL
GROUP BY c.state
ORDER BY late_pct DESC;

-- Does lateness hurt reviews? ------------------------------------------------
CREATE OR REPLACE VIEW marts.review_vs_delay AS
SELECT
    CASE
        WHEN NOT is_late                                  THEN '0. on time'
        WHEN delivery_days - promised_days <= 3           THEN '1. late 1-3 days'
        WHEN delivery_days - promised_days <= 7           THEN '2. late 4-7 days'
        ELSE                                                   '3. late 8+ days'
    END                                              AS delay_bucket,
    COUNT(*)                                         AS orders,
    ROUND(AVG(review_score), 2)                      AS avg_review,
    ROUND(100.0 * AVG((review_score <= 2)::int), 1)  AS pct_bad_reviews
FROM dw.fact_orders
WHERE order_status = 'delivered' AND is_late IS NOT NULL AND review_score IS NOT NULL
GROUP BY 1
ORDER BY 1;

-- Repeat purchase rate --------------------------------------------------------
CREATE OR REPLACE VIEW marts.repeat_customers AS
WITH per_customer AS (
    SELECT customer_key, COUNT(*) AS orders
    FROM dw.fact_orders
    WHERE order_status NOT IN ('canceled', 'unavailable')
    GROUP BY customer_key
)
SELECT
    COUNT(*)                                          AS customers,
    SUM((orders > 1)::int)                            AS repeat_customers,
    ROUND(100.0 * AVG((orders > 1)::int), 2)          AS repeat_rate_pct
FROM per_customer;
