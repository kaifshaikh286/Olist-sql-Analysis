-- =====================================================================
-- Olist SQL Project | Analysis 3: Reviews and customer satisfaction
--
-- THE TRAP: some orders have more than one review. If you join reviews
-- straight onto orders, those orders are counted twice and every average
-- is slightly wrong. Every query below first builds a CTE called
-- order_review that keeps ONE review per order: the most recent one.
--
-- How the CTE works:
--   ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY review_creation_date DESC)
--   numbers the reviews of each order, newest first (1, 2, 3 ...).
--   Keeping rn = 1 leaves exactly one review per order.
--
-- Population: delivered orders (same rule as the delivery analysis).
-- Orders with no review at all are left out of these averages.
-- =====================================================================
USE olist_ecommerce_db;


-- ---------------------------------------------------------------------
-- R1. Review score distribution (one review per delivered order)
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
)
SELECT r.review_score,
       COUNT(*)                                         AS orders,
       ROUND(100 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct
FROM orders o
JOIN order_review r ON o.order_id = r.order_id
WHERE o.order_status = 'delivered'
GROUP BY r.review_score
ORDER BY r.review_score;


-- ---------------------------------------------------------------------
-- R2. Average score_on time vs late (the headline question)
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
)
SELECT CASE
         WHEN DATE(o.order_delivered_customer_date) > DATE(o.order_estimated_delivery_date)
              THEN 'Late'
         ELSE 'On time or early'
       END                                          AS delivery_result,
       COUNT(*)                                     AS orders,
       ROUND(AVG(r.review_score), 2)                AS avg_score,
       ROUND(100 * SUM(r.review_score <= 2) / COUNT(*), 1) AS pct_low_scores_1_or_2
FROM orders o
JOIN order_review r ON o.order_id = r.order_id
WHERE o.order_status = 'delivered'
  AND o.order_delivered_customer_date IS NOT NULL
GROUP BY delivery_result;


-- ---------------------------------------------------------------------
-- R3. Average score by how late the order was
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
)
SELECT CASE
         WHEN DATE(o.order_delivered_customer_date) <= DATE(o.order_estimated_delivery_date)
              THEN '1. On time or early'
         WHEN DATEDIFF(o.order_delivered_customer_date, o.order_estimated_delivery_date) <= 3
              THEN '2. Late 1-3 days'
         WHEN DATEDIFF(o.order_delivered_customer_date, o.order_estimated_delivery_date) <= 7
              THEN '3. Late 4-7 days'
         ELSE '4. Late more than 7 days'
       END                                          AS delivery_status,
       COUNT(*)                                     AS orders,
       ROUND(AVG(r.review_score), 2)                AS avg_score,
       ROUND(100 * SUM(r.review_score <= 2) / COUNT(*), 1) AS pct_low_scores_1_or_2
FROM orders o
JOIN order_review r ON o.order_id = r.order_id
WHERE o.order_status = 'delivered'
  AND o.order_delivered_customer_date IS NOT NULL
GROUP BY delivery_status
ORDER BY delivery_status;


-- ---------------------------------------------------------------------
-- R4. Average score by product category (lowest 10, at least 100 orders)
-- Change ASC to DESC to see the best 10.
-- order_category keeps one row per order and category, so an order with
-- two items in the same category is not counted twice.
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
order_category AS (
    SELECT DISTINCT oi.order_id,
           COALESCE(t.product_category_name_english,
                    p.product_category_name,
                    'unknown') AS category
    FROM order_items oi
    JOIN products p ON oi.product_id = p.product_id
    LEFT JOIN product_category_name_translation t
           ON p.product_category_name = t.product_category_name
)
SELECT oc.category,
       COUNT(*)                      AS orders,
       ROUND(AVG(r.review_score), 2) AS avg_score
FROM orders o
JOIN order_review r    ON o.order_id = r.order_id
JOIN order_category oc ON o.order_id = oc.order_id
WHERE o.order_status = 'delivered'
GROUP BY oc.category
HAVING COUNT(*) >= 100
ORDER BY avg_score ASC
LIMIT 10;


-- ---------------------------------------------------------------------
-- R5. Average score by customer state (at least 100 orders)
-- Compare with late_pct from the delivery analysis (D3).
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
)
SELECT c.customer_state,
       COUNT(*)                      AS orders,
       ROUND(AVG(r.review_score), 2) AS avg_score,
       ROUND(100 * SUM(DATE(o.order_delivered_customer_date) >
                       DATE(o.order_estimated_delivery_date)) / COUNT(*), 2) AS late_pct
FROM orders o
JOIN customers c    ON o.customer_id = c.customer_id
JOIN order_review r ON o.order_id    = r.order_id
WHERE o.order_status = 'delivered'
  AND o.order_delivered_customer_date IS NOT NULL
GROUP BY c.customer_state
HAVING COUNT(*) >= 100
ORDER BY avg_score ASC;


-- ---------------------------------------------------------------------
-- R6. Do unhappy customers write comments more often?
-- This one works on individual reviews, so it does not need the CTE.
-- ---------------------------------------------------------------------
SELECT review_score,
       COUNT(*) AS reviews,
       ROUND(100 * SUM(review_comment_message IS NOT NULL
                       AND review_comment_message <> '') / COUNT(*), 1) AS pct_with_comment
FROM order_reviews
GROUP BY review_score
ORDER BY review_score;
