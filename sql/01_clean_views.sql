/* ============================================================================
   01_clean_views.sql  -  Clean layer (schema "clean")
   ----------------------------------------------------------------------------
   Purpose      : Fix the known raw-data issues once, so every analysis uses
                  the same rules and grain:
                    - English category names (translation + 2 manual fixes)
                    - corrected column names in products ("lenght" -> "length")
                    - one review per order (latest review wins)
                    - payments aggregated to one row per order
                    - geolocation reduced to one point per zip prefix
                    - delivery metrics on orders (delivery_days,
                      estimated_vs_actual_days, is_late, delay_bucket)
                    - analysis window flag for trend / cohort work
   Tables used  : raw.customers, raw.sellers, raw.geolocation, raw.products,
                  raw.product_category_name_translation, raw.orders,
                  raw.order_items, raw.order_payments, raw.order_reviews
   SQL concepts : views, CREATE TABLE AS, CTEs, VALUES lists, LEFT JOIN,
                  COALESCE, CASE, ROW_NUMBER() / COUNT() window functions,
                  DISTINCT ON alternative via ROW_NUMBER, FILTER aggregates,
                  string_agg, date arithmetic
   Rules        :
     - Analysis window = purchase months 2017-01 to 2018-08. Excluded:
       2016-09 (4 orders), 2016-10 (324), 2016-12 (1), 2018-09 (16),
       2018-10 (4); 2016-11 has no orders, which breaks the 2016 series.
     - Delivered order = order_status 'delivered' AND a customer delivery
       date exists (8 'delivered' orders have no delivery date).
     - Late = delivered calendar date after the estimated delivery date.
     - Revenue in analyses = item price (excludes freight).
   Re-runnable  : drops and rebuilds schema "clean".
   ========================================================================== */

DROP SCHEMA IF EXISTS clean CASCADE;
CREATE SCHEMA clean;

-- ---------------------------------------------------------------------------
-- state_region: Brazilian state -> macro-region (IBGE regions)
-- ---------------------------------------------------------------------------
CREATE VIEW clean.state_region AS
SELECT state, region
FROM (VALUES
    ('AC', 'North'), ('AP', 'North'), ('AM', 'North'), ('PA', 'North'),
    ('RO', 'North'), ('RR', 'North'), ('TO', 'North'),
    ('AL', 'Northeast'), ('BA', 'Northeast'), ('CE', 'Northeast'),
    ('MA', 'Northeast'), ('PB', 'Northeast'), ('PE', 'Northeast'),
    ('PI', 'Northeast'), ('RN', 'Northeast'), ('SE', 'Northeast'),
    ('DF', 'Center-West'), ('GO', 'Center-West'), ('MT', 'Center-West'),
    ('MS', 'Center-West'),
    ('ES', 'Southeast'), ('MG', 'Southeast'), ('RJ', 'Southeast'),
    ('SP', 'Southeast'),
    ('PR', 'South'), ('RS', 'South'), ('SC', 'South')
) AS v (state, region);

-- ---------------------------------------------------------------------------
-- customers: one row per customer_id (= per order). customer_unique_id is
-- the real person and must be used for repeat / retention analysis.
-- ---------------------------------------------------------------------------
CREATE VIEW clean.customers AS
SELECT c.customer_id,
       c.customer_unique_id,
       c.customer_zip_code_prefix AS zip_code_prefix,
       c.customer_city            AS city,
       c.customer_state           AS state,
       sr.region
FROM raw.customers AS c
LEFT JOIN clean.state_region AS sr
       ON sr.state = c.customer_state;

-- ---------------------------------------------------------------------------
-- sellers: one row per seller
-- ---------------------------------------------------------------------------
CREATE VIEW clean.sellers AS
SELECT s.seller_id,
       s.seller_zip_code_prefix AS zip_code_prefix,
       s.seller_city            AS city,
       s.seller_state           AS state,
       sr.region
FROM raw.sellers AS s
LEFT JOIN clean.state_region AS sr
       ON sr.state = s.seller_state;

-- ---------------------------------------------------------------------------
-- geolocation: one row per zip prefix. Raw data has ~53 points per prefix
-- and exact duplicates; points outside Brazil's bounding box are dropped,
-- then lat/lng are averaged. Stored as a table because it scans 1M rows.
-- ---------------------------------------------------------------------------
CREATE TABLE clean.geolocation AS
WITH in_brazil AS (
    -- keep only coordinates inside Brazil's bounding box (drops 42 points)
    SELECT geolocation_zip_code_prefix AS zip_code_prefix,
           geolocation_lat             AS lat,
           geolocation_lng             AS lng,
           geolocation_state           AS state
    FROM raw.geolocation
    WHERE geolocation_lat BETWEEN -33.75 AND 5.27
      AND geolocation_lng BETWEEN -73.99 AND -34.79
)
SELECT zip_code_prefix,
       avg(lat)                    AS lat,
       avg(lng)                    AS lng,
       mode() WITHIN GROUP (ORDER BY state) AS state,
       count(*)                    AS points_averaged
FROM in_brazil
GROUP BY zip_code_prefix;

ALTER TABLE clean.geolocation ADD PRIMARY KEY (zip_code_prefix);

-- ---------------------------------------------------------------------------
-- products: English category names and corrected column names
-- ---------------------------------------------------------------------------
CREATE VIEW clean.products AS
WITH manual_translation (product_category_name, product_category_name_english) AS (
    -- two categories exist in products but not in the translation table
    VALUES ('portateis_cozinha_e_preparadores_de_alimentos', 'portable_kitchen_food_preparers'),
           ('pc_gamer', 'pc_gamer')
),
translation AS (
    -- official translations plus the manual additions
    SELECT product_category_name, product_category_name_english
    FROM raw.product_category_name_translation
    UNION ALL
    SELECT product_category_name, product_category_name_english
    FROM manual_translation
)
SELECT p.product_id,
       p.product_category_name                                   AS category_name_pt,
       COALESCE(t.product_category_name_english, 'uncategorized') AS category,
       p.product_name_lenght        AS product_name_length,
       p.product_description_lenght AS product_description_length,
       p.product_photos_qty         AS photos_qty,
       p.product_weight_g           AS weight_g,
       p.product_length_cm          AS length_cm,
       p.product_height_cm          AS height_cm,
       p.product_width_cm           AS width_cm
FROM raw.products AS p
LEFT JOIN translation AS t
       ON t.product_category_name = p.product_category_name;

-- ---------------------------------------------------------------------------
-- orders: one row per order, with customer attributes and delivery metrics
-- ---------------------------------------------------------------------------
CREATE VIEW clean.orders AS
WITH base AS (
    -- attach the real customer and location; derive delivered flag
    SELECT o.order_id,
           o.customer_id,
           c.customer_unique_id,
           c.city   AS customer_city,
           c.state  AS customer_state,
           c.region AS customer_region,
           o.order_status,
           o.order_purchase_timestamp      AS purchased_at,
           o.order_approved_at             AS approved_at,
           o.order_delivered_carrier_date  AS delivered_carrier_at,
           o.order_delivered_customer_date AS delivered_customer_at,
           o.order_estimated_delivery_date AS estimated_delivery_at,
           (o.order_status = 'delivered'
            AND o.order_delivered_customer_date IS NOT NULL) AS is_delivered
    FROM raw.orders AS o
    INNER JOIN clean.customers AS c
            ON c.customer_id = o.customer_id
),
metrics AS (
    -- day-level delivery metrics, only for delivered orders
    SELECT b.order_id, b.customer_id, b.customer_unique_id, b.customer_city,
           b.customer_state, b.customer_region, b.order_status, b.purchased_at,
           b.approved_at, b.delivered_carrier_at, b.delivered_customer_at,
           b.estimated_delivery_at, b.is_delivered,
           date_trunc('month', b.purchased_at)::date AS purchase_month,
           CASE WHEN b.is_delivered
                THEN b.delivered_customer_at::date - b.purchased_at::date END AS delivery_days,
           CASE WHEN b.is_delivered
                THEN b.delivered_customer_at::date - b.estimated_delivery_at::date END AS estimated_vs_actual_days
    FROM base AS b
)
SELECT m.order_id,
       m.customer_id,
       m.customer_unique_id,
       m.customer_city,
       m.customer_state,
       m.customer_region,
       m.order_status,
       m.purchased_at,
       m.approved_at,
       m.delivered_carrier_at,
       m.delivered_customer_at,
       m.estimated_delivery_at,
       m.purchase_month,
       (m.purchase_month BETWEEN DATE '2017-01-01' AND DATE '2018-08-01') AS in_analysis_window,
       m.is_delivered,
       m.delivery_days,
       m.estimated_vs_actual_days,              -- positive = days late, negative = days early
       (m.estimated_vs_actual_days > 0)          AS is_late,
       CASE WHEN m.estimated_vs_actual_days IS NULL THEN NULL
            WHEN m.estimated_vs_actual_days < 0  THEN 'early'
            WHEN m.estimated_vs_actual_days = 0  THEN 'on time'
            WHEN m.estimated_vs_actual_days <= 3 THEN '1-3 days late'
            WHEN m.estimated_vs_actual_days <= 7 THEN '4-7 days late'
            ELSE '8+ days late' END              AS delay_bucket,
       CASE WHEN m.estimated_vs_actual_days IS NULL THEN NULL
            WHEN m.estimated_vs_actual_days < 0  THEN 1
            WHEN m.estimated_vs_actual_days = 0  THEN 2
            WHEN m.estimated_vs_actual_days <= 3 THEN 3
            WHEN m.estimated_vs_actual_days <= 7 THEN 4
            ELSE 5 END                           AS delay_bucket_order
FROM metrics AS m;

-- ---------------------------------------------------------------------------
-- order_items: one row per item line (grain: order_id + order_item_id)
-- ---------------------------------------------------------------------------
CREATE VIEW clean.order_items AS
SELECT oi.order_id,
       oi.order_item_id,
       oi.product_id,
       oi.seller_id,
       oi.shipping_limit_date AS shipping_limit_at,
       oi.price,
       oi.freight_value
FROM raw.order_items AS oi;

-- ---------------------------------------------------------------------------
-- payment_lines: one row per payment line (order_id + payment_sequential).
-- 2 credit-card lines with 0 installments are treated as 1 installment.
-- ---------------------------------------------------------------------------
CREATE VIEW clean.payment_lines AS
SELECT op.order_id,
       op.payment_sequential,
       op.payment_type,
       GREATEST(op.payment_installments, 1) AS installments,
       op.payment_value
FROM raw.order_payments AS op;

-- ---------------------------------------------------------------------------
-- order_payments: payments aggregated to ONE row per order, so they can be
-- joined to orders without multiplying rows.
-- ---------------------------------------------------------------------------
CREATE VIEW clean.order_payments AS
WITH ranked AS (
    -- rank the payment lines inside each order by value (largest first)
    SELECT pl.order_id, pl.payment_type, pl.installments, pl.payment_value,
           ROW_NUMBER() OVER (PARTITION BY pl.order_id
                              ORDER BY pl.payment_value DESC, pl.payment_sequential) AS value_rank
    FROM clean.payment_lines AS pl
)
SELECT r.order_id,
       count(*)                                              AS payment_lines,
       sum(r.payment_value)                                  AS payment_total,
       max(r.payment_type) FILTER (WHERE r.value_rank = 1)   AS primary_payment_type,
       string_agg(DISTINCT r.payment_type, ', ')             AS payment_types,
       count(DISTINCT r.payment_type)                        AS payment_type_count,
       max(r.installments) FILTER (WHERE r.payment_type = 'credit_card') AS credit_card_installments,
       bool_or(r.payment_type = 'voucher')                   AS uses_voucher
FROM ranked AS r
GROUP BY r.order_id;

-- ---------------------------------------------------------------------------
-- order_reviews: ONE review per order. Rule: keep the latest review by
-- review_creation_date, then review_answer_timestamp, then review_id
-- (547 orders have more than one review).
-- ---------------------------------------------------------------------------
CREATE VIEW clean.order_reviews AS
WITH ranked AS (
    -- number the reviews of each order, latest first
    SELECT r.order_id, r.review_id, r.review_score, r.review_comment_title,
           r.review_comment_message, r.review_creation_date, r.review_answer_timestamp,
           ROW_NUMBER() OVER (PARTITION BY r.order_id
                              ORDER BY r.review_creation_date DESC,
                                       r.review_answer_timestamp DESC,
                                       r.review_id) AS review_rank,
           COUNT(*) OVER (PARTITION BY r.order_id)  AS reviews_on_order
    FROM raw.order_reviews AS r
)
SELECT order_id,
       review_id,
       review_score,
       review_comment_title,
       review_comment_message,
       (review_comment_message IS NOT NULL)  AS has_comment,
       review_creation_date                  AS review_created_at,
       review_answer_timestamp               AS review_answered_at,
       reviews_on_order
FROM ranked
WHERE review_rank = 1;
