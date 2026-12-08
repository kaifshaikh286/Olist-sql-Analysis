-- Olist SQL Project | Step 2: Data Quality Checks
-- Run each query on its own (Ctrl+Enter) and note the result.

USE olist_ecommerce_db;


-- ---------------------------------------------------------------------
-- 1. ORDER STATUS DISTRIBUTION
-- Which statuses exist, and how many orders are in each?
-- ---------------------------------------------------------------------
SELECT order_status,
       COUNT(*)                                          AS orders,
       ROUND(100 * COUNT(*) / SUM(COUNT(*)) OVER (), 2)  AS pct
FROM orders
GROUP BY order_status
ORDER BY orders DESC;
-- Decision to document: revenue analysis should normally use only
-- 'delivered' orders (or exclude 'canceled' and 'unavailable').


-- ---------------------------------------------------------------------
-- 2. NULL CHECKS
-- ---------------------------------------------------------------------

-- 2.1 NULLs in the orders date columns, by status
SELECT order_status,
       COUNT(*)                                   AS total,
       SUM(order_approved_at IS NULL)             AS null_approved,
       SUM(order_delivered_carrier_date IS NULL)  AS null_carrier_date,
       SUM(order_delivered_customer_date IS NULL) AS null_delivered_date
FROM orders
GROUP BY order_status
ORDER BY total DESC;
-- NULL delivery dates are expected for shipped / canceled / processing orders.
-- A 'delivered' order with a NULL delivery date is a data error.

-- 2.2 Delivered orders that have no delivery date
SELECT COUNT(*) AS delivered_without_date
FROM orders
WHERE order_status = 'delivered'
  AND order_delivered_customer_date IS NULL;

-- 2.3 NULLs in the products table
SELECT COUNT(*)                          AS total_products,
       SUM(product_category_name IS NULL) AS null_category,
       SUM(product_weight_g IS NULL)      AS null_weight,
       SUM(product_photos_qty IS NULL)    AS null_photos
FROM products;

-- 2.4 How many reviews have a comment vs no comment
SELECT SUM(review_comment_message IS NULL OR review_comment_message = '') AS no_comment,
       SUM(review_comment_message IS NOT NULL AND review_comment_message <> '') AS with_comment,
       COUNT(*) AS total_reviews
FROM order_reviews;
-- Blank comments are normal (many customers only give a score).


-- ---------------------------------------------------------------------
-- 3. DUPLICATE CHECKS
-- ---------------------------------------------------------------------

-- 3.1 Customers: customer_id vs the real person (customer_unique_id)
SELECT COUNT(DISTINCT customer_id)        AS customer_ids,
       COUNT(DISTINCT customer_unique_id) AS real_customers
FROM customers;
-- Olist makes a new customer_id for every order. Use customer_unique_id
-- for any repeat-customer analysis.

-- 3.2 Repeated review_id values (why order_reviews has a surrogate key)
SELECT COUNT(*) AS duplicated_review_ids
FROM (SELECT review_id
      FROM order_reviews
      GROUP BY review_id
      HAVING COUNT(*) > 1) d;

-- 3.3 Orders that have more than one review
SELECT COUNT(*) AS orders_with_multiple_reviews
FROM (SELECT order_id
      FROM order_reviews
      GROUP BY order_id
      HAVING COUNT(*) > 1) d;
-- Joining orders to reviews can multiply rows for these orders.
-- Decision to document: take the latest review per order when needed.

-- 3.4 Duplicate rows in geolocation (many rows per zip prefix)
SELECT COUNT(*) AS rows_total,
       COUNT(DISTINCT geolocation_zip_code_prefix) AS distinct_zip_prefixes
FROM geolocation;
-- Do not join geolocation directly: it would multiply row counts.


-- ---------------------------------------------------------------------
-- 4. MISSING RELATIONSHIPS
-- ---------------------------------------------------------------------

-- 4.1 Orders with no items
SELECT COUNT(*) AS orders_without_items
FROM orders o
LEFT JOIN order_items oi ON o.order_id = oi.order_id
WHERE oi.order_id IS NULL;

-- 4.2 Status of those orders (usually canceled / unavailable)
SELECT o.order_status, COUNT(*) AS orders_without_items
FROM orders o
LEFT JOIN order_items oi ON o.order_id = oi.order_id
WHERE oi.order_id IS NULL
GROUP BY o.order_status
ORDER BY orders_without_items DESC;

-- 4.3 Orders with no payment record
SELECT COUNT(*) AS orders_without_payment
FROM orders o
LEFT JOIN order_payments p ON o.order_id = p.order_id
WHERE p.order_id IS NULL;

-- 4.4 Orders with no review
SELECT COUNT(*) AS orders_without_review
FROM orders o
LEFT JOIN order_reviews r ON o.order_id = r.order_id
WHERE r.order_id IS NULL;

-- 4.5 Orphan rows in order_items (all three should be 0)
SELECT COUNT(*) AS orphan_orders FROM order_items oi
LEFT JOIN orders o   ON oi.order_id   = o.order_id   WHERE o.order_id   IS NULL;
SELECT COUNT(*) AS orphan_products FROM order_items oi
LEFT JOIN products p ON oi.product_id = p.product_id WHERE p.product_id IS NULL;
SELECT COUNT(*) AS orphan_sellers FROM order_items oi
LEFT JOIN sellers s  ON oi.seller_id  = s.seller_id  WHERE s.seller_id  IS NULL;

-- 4.6 Product categories with no English translation
SELECT DISTINCT p.product_category_name
FROM products p
LEFT JOIN product_category_name_translation t
       ON p.product_category_name = t.product_category_name
WHERE p.product_category_name IS NOT NULL
  AND t.product_category_name IS NULL;
-- Decision to document: use COALESCE(english_name, original_name, 'unknown').


-- ---------------------------------------------------------------------
-- 5. LOGIC AND VALUE-RANGE CHECKS
-- ---------------------------------------------------------------------

-- 5.1 Dates in the wrong order
SELECT
  SUM(order_approved_at < order_purchase_timestamp)                    AS approved_before_purchase,
  SUM(order_delivered_carrier_date < order_purchase_timestamp)         AS carrier_before_purchase,
  SUM(order_delivered_customer_date < order_delivered_carrier_date)    AS delivered_before_carrier,
  SUM(order_delivered_customer_date < order_purchase_timestamp)        AS delivered_before_purchase
FROM orders;

-- 5.2 Price and freight values that look wrong
SELECT SUM(price <= 0)         AS zero_or_negative_price,
       SUM(freight_value < 0)  AS negative_freight,
       MIN(price)              AS min_price,
       MAX(price)              AS max_price,
       ROUND(AVG(price), 2)    AS avg_price
FROM order_items;

-- 5.3 Review scores should only be 1 to 5
SELECT review_score, COUNT(*) AS reviews
FROM order_reviews
GROUP BY review_score
ORDER BY review_score;

-- 5.4 Payment types and installments
SELECT payment_type, COUNT(*) AS payments, MAX(payment_installments) AS max_installments
FROM order_payments
GROUP BY payment_type
ORDER BY payments DESC;
-- 'not_defined' rows (if present) usually have a payment_value of 0.

-- 5.5 Does the payment total match the item total for each order?
SELECT COUNT(*) AS orders_with_mismatch
FROM (
  SELECT o.order_id,
         SUM(oi.price + oi.freight_value) AS items_total,
         p.paid_total
  FROM orders o
  JOIN order_items oi ON o.order_id = oi.order_id
  JOIN (SELECT order_id, SUM(payment_value) AS paid_total
        FROM order_payments GROUP BY order_id) p
    ON o.order_id = p.order_id
  GROUP BY o.order_id, p.paid_total
  HAVING ABS(SUM(oi.price + oi.freight_value) - p.paid_total) > 1
) m;
-- Small mismatches come from vouchers and rounding.

-- 5.6 Date range of the data
SELECT MIN(order_purchase_timestamp) AS first_order,
       MAX(order_purchase_timestamp) AS last_order
FROM orders;
-- Check which months are incomplete; partial first/last months distort
-- monthly trend charts.
