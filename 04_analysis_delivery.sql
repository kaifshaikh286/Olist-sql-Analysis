-- =====================================================================
-- Olist SQL Project | Analysis 2: Delivery performance
-- Population: orders with status 'delivered' AND a delivery date
-- (96,470 orders; the 8 delivered orders with no date are excluded).
-- Definitions (write these in your README):
--   delivery_days = days from purchase to delivery to the customer
--   late order    = delivered on a later DATE than the estimated date
-- Only the orders table is needed for most queries, so there is no
-- risk of row multiplication here.
-- =====================================================================
USE olist_ecommerce_db;


-- ---------------------------------------------------------------------
-- D1. Headline delivery numbers
-- ---------------------------------------------------------------------
SELECT COUNT(*)                                                         AS delivered_orders,
       ROUND(AVG(DATEDIFF(order_delivered_customer_date,
                          order_purchase_timestamp)), 1)                AS avg_delivery_days,
       ROUND(AVG(DATEDIFF(order_estimated_delivery_date,
                          order_purchase_timestamp)), 1)                AS avg_estimated_days,
       SUM(DATE(order_delivered_customer_date) > DATE(order_estimated_delivery_date)) AS late_orders,
       ROUND(100 * SUM(DATE(order_delivered_customer_date) >
                       DATE(order_estimated_delivery_date)) / COUNT(*), 2) AS late_pct
FROM orders
WHERE order_status = 'delivered'
  AND order_delivered_customer_date IS NOT NULL;
-- DATE() is used on both sides because the estimated date is stored at
-- midnight. Comparing full timestamps would call an order "late" if it
-- arrived at 10am on the estimated day.


-- ---------------------------------------------------------------------
-- D2. On time vs late, with how late (CASE WHEN)
-- ---------------------------------------------------------------------
SELECT CASE
         WHEN DATE(order_delivered_customer_date) <= DATE(order_estimated_delivery_date)
              THEN '1. On time or early'
         WHEN DATEDIFF(order_delivered_customer_date, order_estimated_delivery_date) <= 3
              THEN '2. Late 1-3 days'
         WHEN DATEDIFF(order_delivered_customer_date, order_estimated_delivery_date) <= 7
              THEN '3. Late 4-7 days'
         ELSE '4. Late more than 7 days'
       END                                              AS delivery_status,
       COUNT(*)                                         AS orders,
       ROUND(100 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct
FROM orders
WHERE order_status = 'delivered'
  AND order_delivered_customer_date IS NOT NULL
GROUP BY delivery_status
ORDER BY delivery_status;


-- ---------------------------------------------------------------------
-- D3. Delivery time and late % by customer state
-- States with fewer than 100 orders are excluded: percentages from a
-- tiny sample are not reliable.
-- ---------------------------------------------------------------------
SELECT c.customer_state,
       COUNT(*)                                                        AS orders,
       ROUND(AVG(DATEDIFF(o.order_delivered_customer_date,
                          o.order_purchase_timestamp)), 1)             AS avg_delivery_days,
       ROUND(100 * SUM(DATE(o.order_delivered_customer_date) >
                       DATE(o.order_estimated_delivery_date)) / COUNT(*), 2) AS late_pct
FROM orders o
JOIN customers c ON o.customer_id = c.customer_id
WHERE o.order_status = 'delivered'
  AND o.order_delivered_customer_date IS NOT NULL
GROUP BY c.customer_state
HAVING COUNT(*) >= 100
ORDER BY avg_delivery_days DESC;


-- ---------------------------------------------------------------------
-- D4. Late % by month (did lateness spike in busy months?)
-- ---------------------------------------------------------------------
SELECT DATE_FORMAT(order_purchase_timestamp, '%Y-%m') AS order_month,
       COUNT(*)                                       AS orders,
       ROUND(AVG(DATEDIFF(order_delivered_customer_date,
                          order_purchase_timestamp)), 1) AS avg_delivery_days,
       ROUND(100 * SUM(DATE(order_delivered_customer_date) >
                       DATE(order_estimated_delivery_date)) / COUNT(*), 2) AS late_pct
FROM orders
WHERE order_status = 'delivered'
  AND order_delivered_customer_date IS NOT NULL
  AND order_purchase_timestamp >= '2017-01-01'
GROUP BY order_month
ORDER BY order_month;
-- 2016 is excluded because it only has a handful of orders.


-- ---------------------------------------------------------------------
-- D5. Fastest and slowest_distribution of delivery days
-- ---------------------------------------------------------------------
SELECT CASE
         WHEN DATEDIFF(order_delivered_customer_date, order_purchase_timestamp) <= 7  THEN '1. Up to 7 days'
         WHEN DATEDIFF(order_delivered_customer_date, order_purchase_timestamp) <= 14 THEN '2. 8-14 days'
         WHEN DATEDIFF(order_delivered_customer_date, order_purchase_timestamp) <= 21 THEN '3. 15-21 days'
         WHEN DATEDIFF(order_delivered_customer_date, order_purchase_timestamp) <= 30 THEN '4. 22-30 days'
         ELSE '5. More than 30 days'
       END                                              AS delivery_time,
       COUNT(*)                                         AS orders,
       ROUND(100 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct
FROM orders
WHERE order_status = 'delivered'
  AND order_delivered_customer_date IS NOT NULL
GROUP BY delivery_time
ORDER BY delivery_time;


-- ---------------------------------------------------------------------
-- D6. Data quality check for this analysis (should return 0 or close)
-- A negative delivery time would mean the dates are wrong.
-- ---------------------------------------------------------------------
SELECT COUNT(*) AS negative_delivery_days
FROM orders
WHERE order_status = 'delivered'
  AND order_delivered_customer_date < order_purchase_timestamp;
