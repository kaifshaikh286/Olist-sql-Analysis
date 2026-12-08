-- Olist Brazilian E-Commerce | SQL Project
-- File: schema + data load (MySQL 8.0, Workbench)
-- Run section by section (Ctrl+Enter) and check the row count after each load.

-- 0. DATABASE SETUP
DROP DATABASE IF EXISTS olist_ecommerce_db;
CREATE DATABASE IF NOT EXISTS olist_ecommerce_db;
USE olist_ecommerce_db;

-- Allow LOAD DATA LOCAL INFILE (Workbench connection also needs
-- OPT_LOCAL_INFILE=1 under Edit Connection > Advanced > Others)
SET GLOBAL local_infile = 1;
SHOW VARIABLES LIKE 'local_infile';   -- should show ON


-- ---------------------------------------------------------------------
-- 1. SCHEMA (parent tables first so foreign keys work)
-- ---------------------------------------------------------------------

-- 1.1 customers
CREATE TABLE customers (
    customer_id              VARCHAR(32) PRIMARY KEY,
    customer_unique_id       VARCHAR(32) NOT NULL,
    customer_zip_code_prefix INT,
    customer_city            VARCHAR(100),
    customer_state           CHAR(2)
);

-- 1.2 sellers
CREATE TABLE sellers (
    seller_id              VARCHAR(32) PRIMARY KEY,
    seller_zip_code_prefix INT,
    seller_city            VARCHAR(100),
    seller_state           CHAR(2)
);

-- 1.3 products (column spelling "lenght" matches the CSV header)
CREATE TABLE products (
    product_id                 VARCHAR(32) PRIMARY KEY,
    product_category_name      VARCHAR(100),
    product_name_lenght        INT,
    product_description_lenght INT,
    product_photos_qty         INT,
    product_weight_g           INT,
    product_length_cm          INT,
    product_height_cm          INT,
    product_width_cm           INT
);

-- 1.4 product category translation
CREATE TABLE product_category_name_translation (
    product_category_name         VARCHAR(100) PRIMARY KEY,
    product_category_name_english VARCHAR(100)
);

-- 1.5 orders
CREATE TABLE orders (
    order_id                      VARCHAR(32) PRIMARY KEY,
    customer_id                   VARCHAR(32) NOT NULL,
    order_status                  VARCHAR(20),
    order_purchase_timestamp      DATETIME,
    order_approved_at             DATETIME,
    order_delivered_carrier_date  DATETIME,
    order_delivered_customer_date DATETIME,
    order_estimated_delivery_date DATETIME,
    FOREIGN KEY (customer_id) REFERENCES customers(customer_id)
);

-- 1.6 order_items
CREATE TABLE order_items (
    order_id            VARCHAR(32),
    order_item_id       INT,
    product_id          VARCHAR(32),
    seller_id           VARCHAR(32),
    shipping_limit_date DATETIME,
    price               DECIMAL(10,2),
    freight_value       DECIMAL(10,2),
    PRIMARY KEY (order_id, order_item_id),
    FOREIGN KEY (order_id)   REFERENCES orders(order_id),
    FOREIGN KEY (product_id) REFERENCES products(product_id),
    FOREIGN KEY (seller_id)  REFERENCES sellers(seller_id)
);

-- 1.7 order_payments
CREATE TABLE order_payments (
    order_id             VARCHAR(32),
    payment_sequential   INT,
    payment_type         VARCHAR(20),
    payment_installments INT,
    payment_value        DECIMAL(10,2),
    PRIMARY KEY (order_id, payment_sequential),
    FOREIGN KEY (order_id) REFERENCES orders(order_id)
);

-- 1.8 order_reviews (review_id repeats in the data, so use a surrogate key)
CREATE TABLE order_reviews (
    review_pk               INT AUTO_INCREMENT PRIMARY KEY,
    review_id               VARCHAR(32),
    order_id                VARCHAR(32),
    review_score            TINYINT,
    review_comment_title    VARCHAR(255),
    review_comment_message  TEXT,
    review_creation_date    DATETIME,
    review_answer_timestamp DATETIME,
    FOREIGN KEY (order_id) REFERENCES orders(order_id)
);

-- 1.9 geolocation (no index yet: it is added after the load, which is faster)
CREATE TABLE geolocation (
    geolocation_zip_code_prefix INT,
    geolocation_lat             DECIMAL(18,15),
    geolocation_lng             DECIMAL(18,15),
    geolocation_city            VARCHAR(100),
    geolocation_state           CHAR(2)
);


-- ---------------------------------------------------------------------
-- 2. LOAD DATA
-- Line endings differ between the CSV files. If a load says
-- "0 rows affected", switch '\n' <-> '\r\n' for that file.
-- ---------------------------------------------------------------------

-- 2.1 customers  (line ending '\r\n')  expected 99,441
LOAD DATA LOCAL INFILE 'C:/Users/Administrator/Desktop/BI_PROJECT/olist_customers_dataset.csv'
INTO TABLE customers
CHARACTER SET utf8mb4
FIELDS TERMINATED BY ',' ENCLOSED BY '"'
LINES TERMINATED BY '\r\n'
IGNORE 1 ROWS;

SELECT COUNT(*) FROM customers;

-- 2.2 sellers  (line ending '\n')  expected 3,095
LOAD DATA LOCAL INFILE 'C:/Users/Administrator/Desktop/BI_PROJECT/olist_sellers_dataset.csv'
INTO TABLE sellers
CHARACTER SET utf8mb4
FIELDS TERMINATED BY ',' ENCLOSED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 ROWS;

SELECT COUNT(*) FROM sellers;

-- 2.3 products  (line ending '\n', blank values become NULL)  expected 32,951
LOAD DATA LOCAL INFILE 'C:/Users/Administrator/Desktop/BI_PROJECT/olist_products_dataset.csv'
INTO TABLE products
CHARACTER SET utf8mb4
FIELDS TERMINATED BY ',' ENCLOSED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 ROWS
(product_id, @cat, @nl, @dl, @ph, @w, @l, @h, @wd)
SET product_category_name      = NULLIF(@cat,''),
    product_name_lenght        = NULLIF(@nl,''),
    product_description_lenght = NULLIF(@dl,''),
    product_photos_qty         = NULLIF(@ph,''),
    product_weight_g           = NULLIF(@w,''),
    product_length_cm          = NULLIF(@l,''),
    product_height_cm          = NULLIF(@h,''),
    product_width_cm           = NULLIF(@wd,'');

SELECT COUNT(*) FROM products;

-- 2.4 category translation  expected 71
-- NOTE: the file name has no "_dataset". If the count is 0, try '\n'.
LOAD DATA LOCAL INFILE 'C:/Users/Administrator/Desktop/BI_PROJECT/product_category_name_translation.csv'
INTO TABLE product_category_name_translation
CHARACTER SET utf8mb4
FIELDS TERMINATED BY ',' ENCLOSED BY '"'
LINES TERMINATED BY '\r\n'
IGNORE 1 ROWS;

SELECT COUNT(*) FROM product_category_name_translation;

-- 2.5 orders  (line ending '\n', blank dates become NULL)  expected 99,441
LOAD DATA LOCAL INFILE 'C:/Users/Administrator/Desktop/BI_PROJECT/olist_orders_dataset.csv'
INTO TABLE orders
CHARACTER SET utf8mb4
FIELDS TERMINATED BY ',' ENCLOSED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 ROWS
(order_id, customer_id, order_status, @purchase, @approved,
 @carrier, @delivered, @estimated)
SET order_purchase_timestamp      = NULLIF(@purchase,''),
    order_approved_at             = NULLIF(@approved,''),
    order_delivered_carrier_date  = NULLIF(@carrier,''),
    order_delivered_customer_date = NULLIF(@delivered,''),
    order_estimated_delivery_date = NULLIF(@estimated,'');

SELECT COUNT(*) FROM orders;

-- 2.6 order_items  (line ending '\n')  expected 112,650
-- Foreign key and unique checks are switched off so the load does not
-- time out; orphan rows are checked in section 3 instead.
SET foreign_key_checks = 0;
SET unique_checks = 0;

LOAD DATA LOCAL INFILE 'C:/Users/Administrator/Desktop/BI_PROJECT/olist_order_items_dataset.csv'
INTO TABLE order_items
CHARACTER SET utf8mb4
FIELDS TERMINATED BY ',' ENCLOSED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 ROWS;

SET unique_checks = 1;
SET foreign_key_checks = 1;

SELECT COUNT(*) FROM order_items;

-- 2.7 order_payments  (line ending '\n')  expected 103,886
LOAD DATA LOCAL INFILE 'C:/Users/Administrator/Desktop/BI_PROJECT/olist_order_payments_dataset.csv'
INTO TABLE order_payments
CHARACTER SET utf8mb4
FIELDS TERMINATED BY ',' ENCLOSED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 ROWS;

SELECT COUNT(*) FROM order_payments;

-- 2.8 order_reviews  (line ending '\r\n')  expected about 99,224
LOAD DATA LOCAL INFILE 'C:/Users/Administrator/Desktop/BI_PROJECT/olist_order_reviews_dataset.csv'
INTO TABLE order_reviews
CHARACTER SET utf8mb4
FIELDS TERMINATED BY ',' ENCLOSED BY '"'
LINES TERMINATED BY '\r\n'
IGNORE 1 ROWS
(review_id, order_id, review_score, review_comment_title,
 review_comment_message, review_creation_date, review_answer_timestamp);

SELECT COUNT(*) FROM order_reviews;

-- 2.9 geolocation  (line ending '\n', about 1M rows, takes 1-3 minutes)
SET unique_checks = 0;

LOAD DATA LOCAL INFILE 'C:/Users/Administrator/Desktop/BI_PROJECT/olist_geolocation_dataset.csv'
INTO TABLE geolocation
CHARACTER SET utf8mb4
FIELDS TERMINATED BY ',' ENCLOSED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 ROWS;

SET unique_checks = 1;

ALTER TABLE geolocation ADD INDEX idx_zip (geolocation_zip_code_prefix);

SELECT COUNT(*) FROM geolocation;


-- ---------------------------------------------------------------------
-- 3. VERIFY THE LOAD
-- ---------------------------------------------------------------------

-- 3.1 Row counts (expected values in the comments)
SELECT 'customers'      AS tbl, COUNT(*) AS cnt FROM customers        -- 99,441
UNION ALL SELECT 'orders',         COUNT(*) FROM orders               -- 99,441
UNION ALL SELECT 'order_items',    COUNT(*) FROM order_items          -- 112,650
UNION ALL SELECT 'order_payments', COUNT(*) FROM order_payments       -- 103,886
UNION ALL SELECT 'order_reviews',  COUNT(*) FROM order_reviews        -- about 99,224
UNION ALL SELECT 'products',       COUNT(*) FROM products             -- 32,951
UNION ALL SELECT 'sellers',        COUNT(*) FROM sellers              -- 3,095
UNION ALL SELECT 'translation',    COUNT(*) FROM product_category_name_translation  -- 71
UNION ALL SELECT 'geolocation',    COUNT(*) FROM geolocation;         -- about 1,000,163

-- 3.2 Orphan checks on order_items (all three should return 0)
SELECT COUNT(*) AS orphan_orders FROM order_items oi
LEFT JOIN orders o   ON oi.order_id   = o.order_id   WHERE o.order_id   IS NULL;

SELECT COUNT(*) AS orphan_products FROM order_items oi
LEFT JOIN products p ON oi.product_id = p.product_id WHERE p.product_id IS NULL;

SELECT COUNT(*) AS orphan_sellers FROM order_items oi
LEFT JOIN sellers s  ON oi.seller_id  = s.seller_id  WHERE s.seller_id  IS NULL;

-- 3.3 Review sanity checks
SELECT review_score, COUNT(*) FROM order_reviews GROUP BY review_score ORDER BY review_score;   -- scores 1 to 5 only
SELECT COUNT(*) AS reviews_without_order FROM order_reviews r
LEFT JOIN orders o ON r.order_id = o.order_id WHERE o.order_id IS NULL;   -- should be 0
