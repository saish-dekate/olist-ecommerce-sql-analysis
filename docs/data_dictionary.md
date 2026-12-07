# Data dictionary

The database has three layers:

| Schema | Built by | Purpose |
|---|---|---|
| `raw` | [`sql/00_schema.sql`](../sql/00_schema.sql) + [`scripts/load_data.py`](../scripts/load_data.py) | One table per source CSV, typed, with primary and foreign keys. Column names exactly as in the source. |
| `clean` | [`sql/01_clean_views.sql`](../sql/01_clean_views.sql) | Fixes the known data issues once (grain, translations, de-duplication, delivery metrics). **All analyses read from this layer.** |
| `mart` | [`sql/02_dashboard_marts.sql`](../sql/02_dashboard_marts.sql) | Pre-aggregated views for the Power BI dashboard, exported to `exports/`. See [`dashboard_spec.md`](dashboard_spec.md). |

Raw-layer quality checks (row counts, nulls, duplicates, orphans) are in [`validation_report.md`](validation_report.md). Row counts below come from the loaded database.

## Global rules used in the clean layer

| Rule | Definition |
|---|---|
| Delivered order | `order_status = 'delivered'` **and** a customer delivery date exists (`clean.orders.is_delivered`). 96,470 orders. 8 orders marked delivered have no delivery date and are excluded. |
| Late | Delivered calendar date after the estimated delivery date (`is_late`). |
| Real customer | `customer_unique_id`. `customer_id` is a per-order key and is never used to count customers. |
| Revenue | Sum of item `price` (excludes freight). Payment values include freight and installment interest and are only used in payment analysis. |
| Analysis window | Purchase months 2017-01 to 2018-08 (`in_analysis_window`), used for trend and cohort work. Excluded: 2016-09 (4 orders), 2016-10 (324), 2016-12 (1), 2018-09 (16), 2018-10 (4). 2016-11 has no orders. 99,092 orders fall inside the window, 349 outside. |
| One review per order | Latest review by `review_creation_date`, then `review_answer_timestamp`, then `review_id`. |

---

## `clean.orders`
**Grain:** one row per order (`order_id`). **Rows:** 99,441.

| Column | Type | Description |
|---|---|---|
| order_id | varchar(32) | Order key. |
| customer_id | varchar(32) | Per-order customer key (links to `clean.customers`). |
| customer_unique_id | varchar(32) | Real customer; use for repeat, cohort and RFM analysis. |
| customer_city / customer_state / customer_region | text | Customer location; region = IBGE macro-region. |
| order_status | text | delivered, shipped, canceled, unavailable, invoiced, processing, created, approved. |
| purchased_at | timestamp | Purchase timestamp. |
| approved_at | timestamp | Payment approval (160 nulls). |
| delivered_carrier_at | timestamp | Handover to carrier (1,783 nulls). |
| delivered_customer_at | timestamp | Delivery to customer (2,965 nulls). |
| estimated_delivery_at | timestamp | Delivery date promised to the customer. |
| purchase_month | date | First day of purchase month. |
| in_analysis_window | boolean | Purchase month within 2017-01 to 2018-08. |
| is_delivered | boolean | Delivered order rule above. |
| delivery_days | integer | Delivered date minus purchase date (delivered orders only). |
| estimated_vs_actual_days | integer | Delivered date minus estimated date. **Positive = late**, negative = early. |
| is_late | boolean | `estimated_vs_actual_days > 0`. |
| delay_bucket / delay_bucket_order | text / int | early, on time, 1-3 days late, 4-7 days late, 8+ days late (1–5 for sorting). |

**Caveats:** 166 orders have a carrier handover timestamp before the purchase timestamp (source data error; not used in any metric). Delivery metrics are NULL for undelivered orders.

## `clean.order_items`
**Grain:** one row per item line (`order_id`, `order_item_id`). **Rows:** 112,650.

| Column | Type | Description |
|---|---|---|
| order_id, order_item_id | varchar, smallint | Composite key; `order_item_id` = 1, 2, 3 … within an order. |
| product_id | varchar(32) | Links to `clean.products`. |
| seller_id | varchar(32) | Links to `clean.sellers`. One order can have several sellers. |
| shipping_limit_at | timestamp | Deadline for the seller to hand the item to the carrier. |
| price | numeric(12,2) | Item price (BRL). |
| freight_value | numeric(12,2) | Freight charged for the item (BRL). |

**Caveats:** 98,666 orders have items; 775 orders (mostly `unavailable` / `canceled`) have none. Aggregate to order level before joining to other order-level tables.

## `clean.products`
**Grain:** one row per product. **Rows:** 32,951.

| Column | Type | Description |
|---|---|---|
| product_id | varchar(32) | Product key. |
| category_name_pt | text | Original Portuguese category (NULL for 610 products). |
| category | text | English category. 74 distinct values. |
| product_name_length, product_description_length | integer | Character counts (renamed from the misspelled `…_lenght` source columns). |
| photos_qty | integer | Number of product photos. |
| weight_g, length_cm, height_cm, width_cm | integer | Package dimensions (2 products have NULLs). |

**Caveats:** two Portuguese categories are missing from the translation table and are translated manually: `portateis_cozinha_e_preparadores_de_alimentos` → `portable_kitchen_food_preparers` (10 products) and `pc_gamer` → `pc_gamer` (3 products). Products with no category (610) get `uncategorized`.

## `clean.payment_lines`
**Grain:** one row per payment line (`order_id`, `payment_sequential`). **Rows:** 103,886.

| Column | Type | Description |
|---|---|---|
| order_id, payment_sequential | varchar, smallint | Composite key. |
| payment_type | text | credit_card, boleto, voucher, debit_card, not_defined. |
| installments | smallint | Number of installments. 2 credit-card lines with 0 are set to 1. |
| payment_value | numeric(12,2) | Amount paid on this line (BRL). |

**Caveats:** **do not join this table directly to orders or items for totals**, because it has several rows per order. Use `clean.order_payments` instead. 3 `not_defined` lines have a value of 0.

## `clean.order_payments`
**Grain:** one row per order. **Rows:** 99,440 (1 order has no payment record).

| Column | Type | Description |
|---|---|---|
| order_id | varchar(32) | Order key. |
| payment_lines | bigint | Number of payment lines. |
| payment_total | numeric | Sum of payment values (BRL). |
| primary_payment_type | text | Type of the largest payment line. |
| payment_types | text | Comma-separated distinct types used. |
| payment_type_count | bigint | Distinct payment types (2,246 orders use more than one). |
| credit_card_installments | smallint | Installments on the credit-card line (NULL if no card was used). |
| uses_voucher | boolean | Any voucher line (3,866 orders). |

## `clean.order_reviews`
**Grain:** one row per reviewed order. **Rows:** 98,673.

| Column | Type | Description |
|---|---|---|
| order_id | varchar(32) | Order key (unique in this view). |
| review_id | varchar(32) | Review key. Not unique: in the raw data 789 review ids are attached to more than one order. |
| review_score | smallint | 1–5 stars. |
| review_comment_title / review_comment_message | text | Free text (Portuguese). Contains line breaks and quotes. |
| has_comment | boolean | A comment message exists (40,773 reviews). |
| review_created_at, review_answered_at | timestamp | Survey sent / answered. |
| reviews_on_order | bigint | Reviews the order had before de-duplication (547 orders had more than one). |

**Caveats:** 768 orders have no review. Reviews are per order, so in multi-seller orders every seller shares the same review.

## `clean.customers`
**Grain:** one row per `customer_id` (= per order). **Rows:** 99,441 (96,096 distinct `customer_unique_id`).

| Column | Type | Description |
|---|---|---|
| customer_id | varchar(32) | Per-order key. |
| customer_unique_id | varchar(32) | Real customer. |
| zip_code_prefix | varchar(5) | First 5 digits of the zip code (leading zeros kept). |
| city, state, region | text | Location; region from `clean.state_region`. |

## `clean.sellers`
**Grain:** one row per seller. **Rows:** 3,095.

| Column | Type | Description |
|---|---|---|
| seller_id | varchar(32) | Seller key. |
| zip_code_prefix | varchar(5) | Seller zip prefix. |
| city, state, region | text | Location. |

## `clean.geolocation` (table)
**Grain:** one row per zip code prefix. **Rows:** 19,010.

| Column | Type | Description |
|---|---|---|
| zip_code_prefix | varchar(5) | Primary key. |
| lat, lng | double precision | Average of all points for the prefix. |
| state | char(2) | Most frequent state among the points. |
| points_averaged | bigint | Number of raw points used. |

**Caveats:** the raw table has 1,000,163 rows for 19,015 prefixes (261,831 exact duplicate rows). 42 points outside Brazil's bounding box are dropped before averaging, which removes 5 prefixes entirely. 279 customers and 7 sellers have a zip prefix with no geolocation, so they are excluded from distance analysis.

## `clean.state_region`
**Grain:** one row per Brazilian state (27). Maps state code → macro-region (North, Northeast, Center-West, Southeast, South).

---

## ERD (clean layer)

```mermaid
erDiagram
    CUSTOMERS ||--|| ORDERS : "customer_id (1 per order)"
    ORDERS ||--o{ ORDER_ITEMS : contains
    ORDERS ||--o| ORDER_PAYMENTS : "paid by (aggregated)"
    ORDERS ||--o{ PAYMENT_LINES : "paid by (lines)"
    ORDERS ||--o| ORDER_REVIEWS : "reviewed (latest)"
    PRODUCTS ||--o{ ORDER_ITEMS : "sold as"
    SELLERS ||--o{ ORDER_ITEMS : "sells"
    GEOLOCATION ||--o{ CUSTOMERS : "zip_code_prefix"
    GEOLOCATION ||--o{ SELLERS : "zip_code_prefix"
    STATE_REGION ||--o{ CUSTOMERS : state
    STATE_REGION ||--o{ SELLERS : state
```

## Mart layer (dashboard)

| View | Grain | Rows |
|---|---|---|
| `mart.orders_fact` | one row per delivered order (main slicer table) | 96,470 |
| `mart.monthly_kpis` | one row per month in the analysis window | 20 |
| `mart.state_kpis` | one row per customer state | 27 |
| `mart.category_kpis` | one row per category | 74 |
| `mart.seller_scorecard` | one row per seller | 3,095 |
| `mart.delay_review` | one row per delay bucket | 5 |
| `mart.cohort_retention` | one row per (cohort month, month number 0–6), observable cells only | 119 |
| `mart.rfm_segments` | one row per RFM segment | 7 |
| `mart.payment_mix` | one row per payment type | 4 |
| `mart.installment_bands` | one row per installment band (card-only orders) | 5 |

Column-level use of each mart is described in [`dashboard_spec.md`](dashboard_spec.md).
