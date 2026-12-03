-- =====================================================================
-- 06 | DATA QUALITY TESTS: every row should say PASS
-- =====================================================================

WITH tests AS (
    SELECT 'every raw order is in fact_orders' AS test,
           (SELECT COUNT(*) FROM raw.orders) = (SELECT COUNT(*) FROM dw.fact_orders) AS ok
    UNION ALL
    SELECT 'every raw item is in fact_order_items',
           (SELECT COUNT(*) FROM raw.order_items) = (SELECT COUNT(*) FROM dw.fact_order_items)
    UNION ALL
    SELECT 'no duplicate order ids in fact_orders',
           (SELECT COUNT(*) - COUNT(DISTINCT order_id) FROM dw.fact_orders) = 0
    UNION ALL
    SELECT 'items value reconciles with raw (price)',
           (SELECT SUM(price) FROM dw.fact_order_items) = (SELECT SUM(price::numeric(12,2)) FROM raw.order_items)
    UNION ALL
    SELECT 'payments reconcile with raw',
           (SELECT SUM(payment_value) FROM dw.fact_orders)
           = (SELECT SUM(payment_value::numeric(12,2)) FROM raw.order_payments)
    UNION ALL
    SELECT 'one customer row per customer_unique_id',
           (SELECT COUNT(*) FROM dw.dim_customer)
           = (SELECT COUNT(DISTINCT customer_unique_id) FROM raw.customers)
    UNION ALL
    SELECT 'all purchase dates exist in dim_date',
           NOT EXISTS (SELECT 1 FROM dw.fact_orders f
                       LEFT JOIN dw.dim_date d ON d.date_key = f.purchase_date_key
                       WHERE d.date_key IS NULL)
    UNION ALL
    SELECT 'review scores between 1 and 5',
           NOT EXISTS (SELECT 1 FROM dw.fact_orders WHERE review_score NOT BETWEEN 1 AND 5)
    UNION ALL
    SELECT 'no negative prices or freight',
           NOT EXISTS (SELECT 1 FROM dw.fact_order_items WHERE price < 0 OR freight_value < 0)
    UNION ALL
    SELECT 'delivered orders have a delivery date (allows few exceptions)',
           (SELECT COUNT(*) FROM dw.fact_orders
            WHERE order_status = 'delivered' AND delivery_days IS NULL)
           <= 0.001 * (SELECT COUNT(*) FROM dw.fact_orders)
)
SELECT test, CASE WHEN ok THEN 'PASS' ELSE 'FAIL' END AS result
FROM tests;
