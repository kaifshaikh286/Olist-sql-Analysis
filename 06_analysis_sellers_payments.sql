-- =====================================================================
-- Olist SQL Project | Analysis 4: Sellers and payments
-- Population: delivered orders, same as the earlier files.
--
-- Rules to remember (write them in your README):
--   * Seller revenue = SUM(order_items.price), freight excluded.
--   * Payment totals come from order_payments.payment_value. They include
--     freight and vouchers, so they will NOT equal the revenue figure.
--     That is expected. Never join order_items and order_payments in
--     the same query: both have several rows per order and the join
--     multiplies the amounts.
--   * An order can contain items from more than one seller, so seller
--     queries that need review scores or lateness use one row per
--     order + seller pair.
-- =====================================================================
USE olist_ecommerce_db;


-- =====================================================================
-- PART A: SELLERS
-- =====================================================================

-- ---------------------------------------------------------------------
-- S1. Top 10 sellers by revenue, with their share of total revenue
-- The share is calculated before LIMIT is applied, so it is a share of
-- ALL sellers, not just the top 10.
-- ---------------------------------------------------------------------
SELECT oi.seller_id,
       s.seller_state,
       COUNT(DISTINCT oi.order_id)                           AS orders,
       ROUND(SUM(oi.price), 2)                               AS revenue,
       ROUND(100 * SUM(oi.price) / SUM(SUM(oi.price)) OVER (), 2) AS pct_of_total_revenue
FROM order_items oi
JOIN orders o  ON oi.order_id  = o.order_id
JOIN sellers s ON oi.seller_id = s.seller_id
WHERE o.order_status = 'delivered'
GROUP BY oi.seller_id, s.seller_state
ORDER BY revenue DESC
LIMIT 10;


-- ---------------------------------------------------------------------
-- S2. Seller concentration_how much revenue comes from each 10% of sellers?
-- NTILE(10) splits the sellers into 10 equal groups by revenue
-- (decile 1 = the top 10% of sellers).
-- ---------------------------------------------------------------------
WITH seller_revenue AS (
    SELECT oi.seller_id, SUM(oi.price) AS revenue
    FROM order_items oi
    JOIN orders o ON oi.order_id = o.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY oi.seller_id
),
ranked AS (
    SELECT seller_id,
           revenue,
           NTILE(10) OVER (ORDER BY revenue DESC) AS decile
    FROM seller_revenue
)
SELECT decile,
       COUNT(*)                                             AS sellers,
       ROUND(SUM(revenue), 2)                               AS revenue,
       ROUND(100 * SUM(revenue) / SUM(SUM(revenue)) OVER (), 2) AS pct_of_revenue
FROM ranked
GROUP BY decile
ORDER BY decile;
-- If decile 1 holds most of the revenue, the marketplace depends on a
-- small group of sellers. That is a business risk worth stating.


-- ---------------------------------------------------------------------
-- S3. Lowest-rated sellers (at least 30 orders)
-- Uses the same one-review-per-order CTE as the reviews analysis.
-- ---------------------------------------------------------------------
WITH order_review AS (
    SELECT order_id, review_score
    FROM (
        SELECT order_id,
               review_score,
               ROW_NUMBER() OVER (PARTITION BY order_id
                                  ORDER BY review_creation_date DESC, review_pk DESC) AS rn
        FROM order_reviews
    ) ranked
    WHERE rn = 1
),
seller_orders AS (
    SELECT DISTINCT order_id, seller_id
    FROM order_items
)
SELECT so.seller_id,
       s.seller_state,
       COUNT(*)                      AS orders,
       ROUND(AVG(r.review_score), 2) AS avg_score,
       ROUND(100 * SUM(DATE(o.order_delivered_customer_date) >
                       DATE(o.order_estimated_delivery_date)) / COUNT(*), 2) AS late_pct
FROM seller_orders so
JOIN orders o       ON so.order_id  = o.order_id
JOIN order_review r ON so.order_id  = r.order_id
JOIN sellers s      ON so.seller_id = s.seller_id
WHERE o.order_status = 'delivered'
  AND o.order_delivered_customer_date IS NOT NULL
GROUP BY so.seller_id, s.seller_state
HAVING COUNT(*) >= 30
ORDER BY avg_score ASC
LIMIT 10;
-- Do the worst sellers also have a high late %? That would point to a
-- seller-side delivery problem rather than a product problem.


-- ---------------------------------------------------------------------
-- S4. Sellers and revenue by seller state (top 10)
-- ---------------------------------------------------------------------
SELECT s.seller_state,
       COUNT(DISTINCT oi.seller_id)                         AS active_sellers,
       ROUND(SUM(oi.price), 2)                              AS revenue,
       ROUND(100 * SUM(oi.price) / SUM(SUM(oi.price)) OVER (), 2) AS pct_of_revenue
FROM order_items oi
JOIN orders o  ON oi.order_id  = o.order_id
JOIN sellers s ON oi.seller_id = s.seller_id
WHERE o.order_status = 'delivered'
GROUP BY s.seller_state
ORDER BY revenue DESC
LIMIT 10;


-- =====================================================================
-- PART B: PAYMENTS
-- =====================================================================

-- ---------------------------------------------------------------------
-- P1. Payment type mix
-- orders counts each order once per type; payments counts every payment
-- row (an order can be paid in several parts).
-- ---------------------------------------------------------------------
SELECT p.payment_type,
       COUNT(DISTINCT p.order_id)                           AS orders,
       COUNT(*)                                             AS payments,
       ROUND(SUM(p.payment_value), 2)                       AS total_value,
       ROUND(100 * SUM(p.payment_value) / SUM(SUM(p.payment_value)) OVER (), 2) AS pct_of_value
FROM order_payments p
JOIN orders o ON p.order_id = o.order_id
WHERE o.order_status = 'delivered'
GROUP BY p.payment_type
ORDER BY total_value DESC;


-- ---------------------------------------------------------------------
-- P2. Credit card installments_how many, and how big are the payments?
-- Installments of 0 or 1 are grouped as "no installments".
-- ---------------------------------------------------------------------
SELECT CASE
         WHEN p.payment_installments <= 1  THEN '1. No installments'
         WHEN p.payment_installments <= 3  THEN '2. 2-3 installments'
         WHEN p.payment_installments <= 6  THEN '3. 4-6 installments'
         WHEN p.payment_installments <= 10 THEN '4. 7-10 installments'
         ELSE '5. More than 10 installments'
       END                                                  AS installment_group,
       COUNT(*)                                             AS payments,
       ROUND(100 * COUNT(*) / SUM(COUNT(*)) OVER (), 2)     AS pct_of_payments,
       ROUND(AVG(p.payment_value), 2)                       AS avg_payment_value
FROM order_payments p
JOIN orders o ON p.order_id = o.order_id
WHERE o.order_status = 'delivered'
  AND p.payment_type = 'credit_card'
GROUP BY installment_group
ORDER BY installment_group;
-- Expect the average payment value to rise with the number of
-- installments: customers split larger purchases.


-- ---------------------------------------------------------------------
-- P3. How many payment types does an order use?
-- Orders that combine a credit card with a voucher show up as 2.
-- ---------------------------------------------------------------------
SELECT payment_types_used,
       COUNT(*)                                             AS orders,
       ROUND(100 * COUNT(*) / SUM(COUNT(*)) OVER (), 2)     AS pct
FROM (
    SELECT p.order_id,
           COUNT(DISTINCT p.payment_type) AS payment_types_used
    FROM order_payments p
    JOIN orders o ON p.order_id = o.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY p.order_id
) per_order
GROUP BY payment_types_used
ORDER BY payment_types_used;


-- ---------------------------------------------------------------------
-- P4. Average order payment by payment type
-- Uses one total per order and type, so split payments do not distort
-- the average.
-- ---------------------------------------------------------------------
SELECT payment_type,
       COUNT(*)                          AS orders,
       ROUND(AVG(order_paid), 2)         AS avg_paid_per_order
FROM (
    SELECT p.order_id, p.payment_type, SUM(p.payment_value) AS order_paid
    FROM order_payments p
    JOIN orders o ON p.order_id = o.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY p.order_id, p.payment_type
) per_order_type
GROUP BY payment_type
ORDER BY orders DESC;
