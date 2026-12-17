# Olist E-Commerce SQL Analysis

An end-to-end SQL project on the Brazilian Olist e-commerce dataset: building the database, checking data quality, and answering business questions about sales, delivery, customer reviews, sellers and payments. All work is in MySQL 8.0.

**Headline findings**

- **Late deliveries cut review scores in half.** Late orders average **2.27 stars vs 4.29** for on-time orders, and the score keeps falling the later the order arrives.
- **Revenue depends on a small group of sellers.** The top 10% of sellers generate **67%** of revenue; the bottom 50% generate about 3%.
- **A 93% on-time rate is partly the result of padded estimates.** Average delivery takes 12.5 days, but customers are quoted 24.4 days.
- **📊 [Executive summary slide](Olist_Executive_Summary.pdf)

---

## Dataset

[Brazilian E-Commerce Public Dataset by Olist](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce) (Kaggle): about 100,000 orders placed between 2016 and 2018 across 9 related tables.

| Table | Rows | Description |
|---|---|---|
| `customers` | 99,441 | Customer location. `customer_id` is new for every order; `customer_unique_id` identifies the real person |
| `orders` | 99,441 | Order status and purchase / delivery timestamps |
| `order_items` | 112,650 | Products, sellers, price and freight for each order |
| `order_payments` | 103,886 | Payment type, installments and value |
| `order_reviews` | 99,223 | Review score and comments |
| `products` | 32,951 | Product category and dimensions |
| `sellers` | 3,095 | Seller location |
| `product_category_name_translation` | 71 | Portuguese to English category names |
| `geolocation` | 1,000,163 | Zip code coordinates (loaded, not used in the analysis) |

## Database schema

`orders` is the central table; the other tables connect to it as follows.

| Child table | Column | Links to |
|---|---|---|
| `orders` | `customer_id` | `customers.customer_id` |
| `order_items` | `order_id` | `orders.order_id` |
| `order_items` | `product_id` | `products.product_id` |
| `order_items` | `seller_id` | `sellers.seller_id` |
| `order_payments` | `order_id` | `orders.order_id` |
| `order_reviews` | `order_id` | `orders.order_id` |
| `products` | `product_category_name` | `product_category_name_translation.product_category_name` (joined in queries, no foreign key) |

Design choices:

- `DECIMAL(10,2)` for money, not `FLOAT`, to avoid rounding errors in revenue totals.
- Composite primary keys on `order_items (order_id, order_item_id)` and `order_payments (order_id, payment_sequential)`, because one order has many items and many payments.
- A surrogate key (`review_pk`) on `order_reviews`, because `review_id` is repeated in the data.
- No foreign key from `products` to the translation table, because a few categories have no English name.

## Project structure

```
olist-sql-analysis/
├── README.md
├── 01_schema_and_load.sql              create tables and load the CSV files
├── 02_data_quality_checks.sql          NULLs, duplicates, orphans, logic checks
├── 03_analysis_sales.sql               revenue, categories, states
├── 04_analysis_delivery.sql            delivery time and late deliveries
├── 05_analysis_reviews.sql             review scores vs delivery, category, state
├── 06_analysis_sellers_payments.sql    seller concentration, payment mix
└── screenshots/                        query results
```

## How to run

1. Download the dataset from Kaggle and put the CSV files in one folder.
2. In MySQL Workbench, enable local file loading (`SET GLOBAL local_infile = 1;` and add `OPT_LOCAL_INFILE=1` under Edit Connection > Advanced > Others).
3. Open `01_schema_and_load.sql`, change the folder path in each `LOAD DATA` statement, and run it section by section. Compare each row count with the expected value in the comments.
4. Run the remaining files in order.

Loading notes: the CSV files do not all use the same line ending. If a load reports "0 rows affected", switch `'\n'` and `'\r\n'` for that file. Blank dates are converted to `NULL` with `NULLIF`.

---

## Definitions used

| Term | Definition |
|---|---|
| Revenue | `SUM(order_items.price)` for **delivered** orders; freight is excluded |
| Average order value | Revenue divided by `COUNT(DISTINCT order_id)` |
| Delivery days | Days from purchase to delivery to the customer |
| Late order | Delivered on a later **date** than the estimated date (dates are compared with `DATE()` because estimates are stored at midnight) |
| Review score per order | The most recent review for that order |
| Analysis population | Delivered orders (96,478). Delivery analysis also requires a delivery date (96,470) |

## Data quality findings

| Check | Finding | Decision |
|---|---|---|
| Order status | 97.0% delivered; the rest are shipped, canceled, unavailable, invoiced, processing, created or approved | Revenue and delivery analysis use delivered orders only |
| Delivered orders without a delivery date | 8 orders | Excluded from delivery calculations |
| Delivered orders with other missing dates | 14 without an approval date, 2 without a carrier date | Immaterial (0.01%), no action |
| Canceled orders with a delivery date | 6 of 625 | Another reason to filter by status |
| Orders with more than one review | Present | One review per order (the latest) via `ROW_NUMBER()` |
| `customer_id` vs `customer_unique_id` | Every order gets a new `customer_id` | Use `customer_unique_id` for any repeat-customer analysis |
| Reviews loaded | 99,223 rows, 1 fewer than the expected total | Noted; no effect on the results |
| Products without a category | About 1,400 delivered orders fall in `unknown` | Kept as `unknown` through `COALESCE` |
| Delivered orders without a payment record | 1 order | Ignored |
| Partial months | 2016 has only 3 months with a handful of orders; the last months are incomplete | 2016 excluded from trend and growth statements |
| Orphan rows in `order_items` | "No orphan rows found" | Foreign key checks were switched off during the load, so this check was run afterwards |
| `geolocation` | About 1M rows with many repeats per zip prefix | Loaded but not joined, because it would multiply rows |

---

## Analysis and insights

All amounts are in Brazilian reais (R$).

### 1. Sales

| Metric | Value |
|---|---|
| Revenue (delivered orders) | **R$13.22M** |
| Delivered orders | 96,478 |
| Average order value | R$137.04 |

![Monthly revenue, orders and average order value, part 1](screenshots/monthly_revenue_part1.png)
![Monthly revenue, orders and average order value, part 2](screenshots/monthly_revenue_part2.png)

- **Strong growth driven by order volume.** Revenue for January to August 2018 was about 2.4 times the same months of 2017 (R$7.22M vs R$2.99M). Orders grew by about the same amount, and the average order value stayed roughly flat (R$125 to R$150).
- **Peak month: November 2017** (R$988K, 7,289 orders), likely Black Friday, although the data cannot confirm the reason. Monthly revenue then levelled off between about R$830K and R$980K through 2018.
- **The top 10 categories make up about 62% of revenue.** `health_beauty` is first by revenue (R$1.23M); `bed_bath_table` is first by order count (9,272). `watches_gifts` ranks second by revenue with far fewer orders, because it sells higher-priced items (about R$212 per order).
- **São Paulo is the largest market** with 38% of revenue; SP, RJ and MG together account for 63%.

### 2. Delivery performance

| Metric | Value |
|---|---|
| Average delivery time | **12.5 days** |
| Average estimated time | **24.4 days** |
| Orders on time or early | 93.2% |
| Late orders | 6.8% (3.0% more than 7 days late) |

![On time vs late deliveries](screenshots/on_time_vs_late.png)

- **Estimates are padded.** Customers are quoted about 12 days longer than the real average, which is a large part of why the on-time rate looks so high.
- **Lateness is concentrated.** Orders more than 7 days late are the biggest late group (2,862 orders), about 44% of all late orders.
- **Remote states wait longest:** Amazonas 26.4 days, Alagoas 24.5 days, Pará 23.7 days. The longest wait is not the same as the highest late rate: Alagoas has the highest late rate (21.4%, then Maranhão 17.4%), while Amazonas meets its longer estimates (2.8% late).
- **Late rates spiked** in November 2017 (12.4%) and February to March 2018 (14.1% and 19.0%), against about 3% to 6% in normal months.
- **Delivery time distribution:** 71% of orders arrive within 14 days; 4.5% take more than 30 days.

### 3. Reviews and customer satisfaction

Average score is about **4.16**; 59% of orders get 5 stars and 12.8% get 1 or 2 stars.

| Delivery result | Orders | Avg score | % low scores (1-2 stars) |
|---|---|---|---|
| On time or early | 89,442 | 4.29 | 9.3% |
| Late 1-3 days | 1,852 | 3.29 | 32.1% |
| Late 4-7 days | 1,748 | 2.10 | 67.6% |
| Late more than 7 days | 2,781 | 1.70 | 79.3% |

![Average review score by how late the order was](screenshots/score_by_lateness.png)

- **Late delivery is the strongest pattern in the data.** Late orders average 2.27 stars against 4.29, and 62% of them get a 1-2 star review against 9% of on-time orders.
- **Orders delivered late (6.7%) account for roughly a third of all 1-2 star reviews.**
- **Lowest-scoring states are among the latest:** Maranhão (3.83 stars, 17% late) and Alagoas (3.85, 21% late). São Paulo scores 4.25 with 4.4% late.
- **Rio de Janeiro** combines high volume (12,211 orders) with a 12% late rate and a 3.97 average, which makes it the largest single improvement opportunity.
- **Lowest-scoring category:** `office_furniture` (3.64). The biggest category, `bed_bath_table`, scores 4.00, below the platform average.
- **Unhappy customers explain themselves:** 76.5% of 1-star reviews include a comment, against 31% to 36% of 4 and 5 star reviews.

This shows a strong association, not proof of cause: a late order may also come with other problems such as damage or poor communication.

### 4. Sellers

| Seller group | Share of revenue |
|---|---|
| Top 10% of sellers (297) | **67.1%** |
| Top 20% | 82.3% |
| Top 30% | 90.0% |
| Bottom 50% | 3.3% |

![Seller concentration: share of revenue by seller decile](screenshots/seller_concentration.png)

- **Revenue is highly concentrated**, yet no single seller dominates: the largest holds 1.7% of revenue and the top 10 together about 13%.
- **Sellers are concentrated in São Paulo:** SP-based sellers generate 64% of seller revenue, while SP customers generate 38% of revenue. A large share of orders must therefore ship across states, which may contribute to the long waits in remote states (a hypothesis, not tested here).
- **Lowest-rated sellers (at least 30 orders)** score between 2.4 and 3.3 stars and all have late rates above 10% (platform average 6.8%). Lateness does not explain everything, though: one seller with 184 orders scores 2.79 with only 10.9% late, which points to product or service problems beyond delivery.

### 5. Payments

| Payment type | Share of payment value |
|---|---|
| Credit card | 78.5% |
| Boleto (bank slip) | 18.0% |
| Voucher | 2.2% |
| Debit card | 1.4% |

- **67% of credit card payments use installments**, and the average payment grows with the number of installments: R$96 (no installments), R$134 (2-3), R$180 (4-6), R$331 (7-10).
- **97.7% of orders use a single payment type**; the 2.3% that use two are mostly card plus voucher.
- **Total payment value (R$15.42M) is higher than revenue (R$13.22M)** because payments include freight and vouchers, while revenue is item price only.

---

## What I would recommend

1. **Make delivery estimates accurate, and fix late deliveries in the problem states first.** Late delivery is the clearest driver of low scores, and the worst late rates are in AL, MA, SE and RJ.
2. **Monitor the top 10% of sellers closely.** They produce two-thirds of revenue, so their performance sets the marketplace's results.
3. **Review the lowest-rated sellers with high volume.** They hurt scores and some have problems that are not about delivery.
4. **Plan capacity for peak months.** Late rates spiked in the November 2017 peak and again in early 2018.

## SQL skills demonstrated

- Database design: data types, primary and foreign keys, composite keys
- Data loading: `LOAD DATA LOCAL INFILE`, `NULLIF` for blank values, handling timeouts and line-ending issues
- Joins (`INNER`, `LEFT`), aggregation, `GROUP BY`, `HAVING`, subqueries
- Conditional logic with `CASE WHEN`; date functions (`DATEDIFF`, `DATE_FORMAT`)
- **CTEs**, including multiple CTEs in one query
- **Window functions:** `ROW_NUMBER()` (latest review per order), `NTILE()` (seller deciles), `SUM() OVER ()` (percent of total)
- Avoiding common pitfalls: row multiplication from joins, comparing timestamps with dates, `customer_id` vs `customer_unique_id`

Example: one review per order, so averages are not inflated by orders with several reviews.

```sql
WITH order_review AS (
    SELECT order_id, review_score
    FROM (
        SELECT order_id, review_score,
               ROW_NUMBER() OVER (PARTITION BY order_id
                                  ORDER BY review_creation_date DESC, review_pk DESC) AS rn
        FROM order_reviews
    ) ranked
    WHERE rn = 1
)
SELECT ROUND(AVG(r.review_score), 2) AS avg_score
FROM orders o
JOIN order_review r ON o.order_id = r.order_id
WHERE o.order_status = 'delivered';
```

## Limitations

- Results show association, not causation.
- There is no cost or margin data, so "revenue" is sales value, not profit.
- 2016 data is sparse, and the first and last months of 2017 to 2018 are incomplete.
- Delivered orders only: canceled and unavailable orders are excluded from revenue.
- The `geolocation` table is loaded but not used.

## Tools

MySQL 8.0, MySQL Workbench

## Author

**Rampur Mohammed Kaif**: BCA graduate, aspiring data analyst, Bangalore
GitHub: [github.com/kaifshaikh286](https://github.com/kaifshaikh286)
