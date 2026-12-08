-- Olist SQL Project | Analysis 1: Sales
-- Revenue definition used throughout: SUM(order_items.price) for
-- DELIVERED orders only. Freight is excluded (it is shipping cost, not
-- product revenue). Write this definition in your README.
-- Join rule: use orders + order_items only. Do NOT join order_payments or
-- order_reviews here, they have several rows per order and would
-- multiply the revenue.
USE olist_ecommerce_db;


-- ---------------------------------------------------------------------
-- Q1. Headline numbers: total revenue, orders, average order value
-- ---------------------------------------------------------------------
SELECT ROUND(SUM(oi.price), 2)                             AS total_revenue,
       COUNT(DISTINCT o.order_id)                          AS delivered_orders,
       ROUND(SUM(oi.price) / COUNT(DISTINCT o.order_id), 2) AS avg_order_value
FROM orders o
JOIN order_items oi ON o.order_id = oi.order_id
WHERE o.order_status = 'delivered';
-- AOV divides by DISTINCT orders. Dividing by COUNT(*) would give the
-- average price per item, not per order.


-- ---------------------------------------------------------------------
-- Q2. Monthly revenue, orders and average order value
-- ---------------------------------------------------------------------
SELECT DATE_FORMAT(o.order_purchase_timestamp, '%Y-%m')    AS order_month,
       COUNT(DISTINCT o.order_id)                          AS orders,
       ROUND(SUM(oi.price), 2)                             AS revenue,
       ROUND(SUM(oi.price) / COUNT(DISTINCT o.order_id), 2) AS avg_order_value
FROM orders o
JOIN order_items oi ON o.order_id = oi.order_id
WHERE o.order_status = 'delivered'
GROUP BY order_month
ORDER BY order_month;
-- Look at the first and last months: they are partial, so do not read
-- them as a real drop or jump.


-- ---------------------------------------------------------------------
-- Q3. Top 10 product categories by revenue (English names)
-- ---------------------------------------------------------------------
SELECT COALESCE(t.product_category_name_english,
                p.product_category_name,
                'unknown')                                AS category,
       COUNT(DISTINCT o.order_id)                         AS orders,
       ROUND(SUM(oi.price), 2)                            AS revenue
FROM orders o
JOIN order_items oi ON o.order_id   = oi.order_id
JOIN products p     ON oi.product_id = p.product_id
LEFT JOIN product_category_name_translation t
       ON p.product_category_name = t.product_category_name
WHERE o.order_status = 'delivered'
GROUP BY category
ORDER BY revenue DESC
LIMIT 10;
-- LEFT JOIN on the translation table keeps products whose category has no
-- English name; INNER JOIN would silently drop them.


-- ---------------------------------------------------------------------
-- Q4. Revenue and orders by customer state (top 10)
-- ---------------------------------------------------------------------
SELECT c.customer_state,
       COUNT(DISTINCT o.order_id)  AS orders,
       ROUND(SUM(oi.price), 2)     AS revenue
FROM orders o
JOIN customers c    ON o.customer_id = c.customer_id
JOIN order_items oi ON o.order_id    = oi.order_id
WHERE o.order_status = 'delivered'
GROUP BY c.customer_state
ORDER BY revenue DESC
LIMIT 10;
