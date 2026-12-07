/* ============================================================================
   raw_checks.sql  -  Data quality checks on the raw layer
   ----------------------------------------------------------------------------
   Business question : Is the loaded data complete and internally consistent,
                       and which known quality issues must the clean layer fix?
   Tables used       : all raw.* tables
   SQL concepts      : aggregate FILTER, COUNT(DISTINCT row), NOT EXISTS
                       anti-joins, CTEs, VALUES lists, dynamic per-column
                       counting with query_to_xml, date_trunc
   Usage             : run by scripts/validate_load.py, which writes
                       docs/validation_report.md. Each query starts with a
                       "-- name: <id> | <title>" marker; "-- note:" lines are
                       copied into the report. Every query also runs on its
                       own in psql.
   ========================================================================== */

-- name: row_counts | Row counts per table vs CSV
-- note: CSV physical lines are higher than records when quoted fields contain
-- note: line breaks (review comments). The load is correct when db_rows = csv_records.
SELECT 'product_category_name_translation' AS table_name, count(*) AS db_rows FROM raw.product_category_name_translation
UNION ALL SELECT 'customers',      count(*) FROM raw.customers
UNION ALL SELECT 'geolocation',    count(*) FROM raw.geolocation
UNION ALL SELECT 'sellers',        count(*) FROM raw.sellers
UNION ALL SELECT 'products',       count(*) FROM raw.products
UNION ALL SELECT 'orders',         count(*) FROM raw.orders
UNION ALL SELECT 'order_items',    count(*) FROM raw.order_items
UNION ALL SELECT 'order_payments', count(*) FROM raw.order_payments
UNION ALL SELECT 'order_reviews',  count(*) FROM raw.order_reviews
ORDER BY table_name;

-- name: null_counts | Null counts (key columns, plus any other column with nulls)
-- note: is_key = primary/foreign key column. Columns not listed have zero nulls.
WITH key_columns (table_name, column_name) AS (
    -- columns that identify a row or link tables
    VALUES ('customers', 'customer_id'), ('customers', 'customer_unique_id'),
           ('sellers', 'seller_id'), ('products', 'product_id'),
           ('product_category_name_translation', 'product_category_name'),
           ('geolocation', 'geolocation_zip_code_prefix'),
           ('orders', 'order_id'), ('orders', 'customer_id'),
           ('order_items', 'order_id'), ('order_items', 'order_item_id'),
           ('order_items', 'product_id'), ('order_items', 'seller_id'),
           ('order_payments', 'order_id'), ('order_payments', 'payment_sequential'),
           ('order_reviews', 'review_id'), ('order_reviews', 'order_id')
),
column_nulls AS (
    -- count nulls in every raw column by running one small query per column
    SELECT c.table_name::text  AS table_name,
           c.column_name::text AS column_name,
           c.ordinal_position,
           (xpath('/row/n/text()', query_to_xml(
                format('SELECT count(*) AS n FROM raw.%I WHERE %I IS NULL',
                       c.table_name, c.column_name), false, true, '')))[1]::text::bigint AS null_count,
           (xpath('/row/n/text()', query_to_xml(
                format('SELECT count(*) AS n FROM raw.%I', c.table_name),
                false, true, '')))[1]::text::bigint AS row_count
    FROM information_schema.columns AS c
    WHERE c.table_schema = 'raw'
)
SELECT cn.table_name,
       cn.column_name,
       (kc.column_name IS NOT NULL)                       AS is_key,
       cn.null_count,
       round(100.0 * cn.null_count / NULLIF(cn.row_count, 0), 2) AS null_pct
FROM column_nulls AS cn
LEFT JOIN key_columns AS kc
       ON kc.table_name = cn.table_name
      AND kc.column_name = cn.column_name
WHERE kc.column_name IS NOT NULL
   OR cn.null_count > 0
ORDER BY cn.table_name, cn.ordinal_position;

-- name: duplicates | Duplicate checks on keys
-- note: duplicate_rows = total_rows - distinct_keys. Declared primary keys must be 0;
-- note: the other rows show expected repeats that the clean layer must handle.
SELECT 'customers.customer_id (PK)' AS key_checked, count(*) AS total_rows,
       count(DISTINCT customer_id) AS distinct_keys,
       count(*) - count(DISTINCT customer_id) AS duplicate_rows
FROM raw.customers
UNION ALL
SELECT 'customers.customer_unique_id', count(*), count(DISTINCT customer_unique_id),
       count(*) - count(DISTINCT customer_unique_id)
FROM raw.customers
UNION ALL
SELECT 'orders.order_id (PK)', count(*), count(DISTINCT order_id),
       count(*) - count(DISTINCT order_id)
FROM raw.orders
UNION ALL
SELECT 'orders.customer_id', count(*), count(DISTINCT customer_id),
       count(*) - count(DISTINCT customer_id)
FROM raw.orders
UNION ALL
SELECT 'order_items (order_id, order_item_id) (PK)', count(*),
       count(DISTINCT (order_id, order_item_id)),
       count(*) - count(DISTINCT (order_id, order_item_id))
FROM raw.order_items
UNION ALL
SELECT 'order_items.order_id', count(*), count(DISTINCT order_id),
       count(*) - count(DISTINCT order_id)
FROM raw.order_items
UNION ALL
SELECT 'order_payments (order_id, payment_sequential) (PK)', count(*),
       count(DISTINCT (order_id, payment_sequential)),
       count(*) - count(DISTINCT (order_id, payment_sequential))
FROM raw.order_payments
UNION ALL
SELECT 'order_payments.order_id', count(*), count(DISTINCT order_id),
       count(*) - count(DISTINCT order_id)
FROM raw.order_payments
UNION ALL
SELECT 'order_reviews (review_id, order_id) (PK)', count(*),
       count(DISTINCT (review_id, order_id)),
       count(*) - count(DISTINCT (review_id, order_id))
FROM raw.order_reviews
UNION ALL
SELECT 'order_reviews.review_id', count(*), count(DISTINCT review_id),
       count(*) - count(DISTINCT review_id)
FROM raw.order_reviews
UNION ALL
SELECT 'order_reviews.order_id', count(*), count(DISTINCT order_id),
       count(*) - count(DISTINCT order_id)
FROM raw.order_reviews
UNION ALL
SELECT 'products.product_id (PK)', count(*), count(DISTINCT product_id),
       count(*) - count(DISTINCT product_id)
FROM raw.products
UNION ALL
SELECT 'sellers.seller_id (PK)', count(*), count(DISTINCT seller_id),
       count(*) - count(DISTINCT seller_id)
FROM raw.sellers
UNION ALL
SELECT 'product_category_name_translation.product_category_name (PK)', count(*),
       count(DISTINCT product_category_name),
       count(*) - count(DISTINCT product_category_name)
FROM raw.product_category_name_translation
UNION ALL
SELECT 'geolocation.geolocation_zip_code_prefix', count(*),
       count(DISTINCT geolocation_zip_code_prefix),
       count(*) - count(DISTINCT geolocation_zip_code_prefix)
FROM raw.geolocation
UNION ALL
SELECT 'geolocation (all columns: exact duplicate rows)', count(*),
       count(DISTINCT (geolocation_zip_code_prefix, geolocation_lat, geolocation_lng,
                       geolocation_city, geolocation_state)),
       count(*) - count(DISTINCT (geolocation_zip_code_prefix, geolocation_lat,
                                  geolocation_lng, geolocation_city, geolocation_state))
FROM raw.geolocation
ORDER BY key_checked;

-- name: orphans | Orphan foreign keys
-- note: enforced = declared as a FOREIGN KEY in 00_schema.sql (must be 0).
-- note: Non-enforced relationships are measured here and handled in the clean layer.
SELECT 'orders.customer_id -> customers' AS relationship, true AS enforced,
       count(*) AS orphan_rows, count(DISTINCT o.customer_id) AS distinct_orphan_values
FROM raw.orders AS o
WHERE NOT EXISTS (SELECT 1 FROM raw.customers AS c WHERE c.customer_id = o.customer_id)
UNION ALL
SELECT 'order_items.order_id -> orders', true, count(*), count(DISTINCT oi.order_id)
FROM raw.order_items AS oi
WHERE NOT EXISTS (SELECT 1 FROM raw.orders AS o WHERE o.order_id = oi.order_id)
UNION ALL
SELECT 'order_items.product_id -> products', true, count(*), count(DISTINCT oi.product_id)
FROM raw.order_items AS oi
WHERE NOT EXISTS (SELECT 1 FROM raw.products AS p WHERE p.product_id = oi.product_id)
UNION ALL
SELECT 'order_items.seller_id -> sellers', true, count(*), count(DISTINCT oi.seller_id)
FROM raw.order_items AS oi
WHERE NOT EXISTS (SELECT 1 FROM raw.sellers AS s WHERE s.seller_id = oi.seller_id)
UNION ALL
SELECT 'order_payments.order_id -> orders', true, count(*), count(DISTINCT op.order_id)
FROM raw.order_payments AS op
WHERE NOT EXISTS (SELECT 1 FROM raw.orders AS o WHERE o.order_id = op.order_id)
UNION ALL
SELECT 'order_reviews.order_id -> orders', true, count(*), count(DISTINCT r.order_id)
FROM raw.order_reviews AS r
WHERE NOT EXISTS (SELECT 1 FROM raw.orders AS o WHERE o.order_id = r.order_id)
UNION ALL
SELECT 'products.product_category_name -> translation (non-null only)', false,
       count(*), count(DISTINCT p.product_category_name)
FROM raw.products AS p
WHERE p.product_category_name IS NOT NULL
  AND NOT EXISTS (SELECT 1 FROM raw.product_category_name_translation AS t
                  WHERE t.product_category_name = p.product_category_name)
UNION ALL
SELECT 'customers.customer_zip_code_prefix -> geolocation', false,
       count(*), count(DISTINCT c.customer_zip_code_prefix)
FROM raw.customers AS c
WHERE NOT EXISTS (SELECT 1 FROM raw.geolocation AS g
                  WHERE g.geolocation_zip_code_prefix = c.customer_zip_code_prefix)
UNION ALL
SELECT 'sellers.seller_zip_code_prefix -> geolocation', false,
       count(*), count(DISTINCT s.seller_zip_code_prefix)
FROM raw.sellers AS s
WHERE NOT EXISTS (SELECT 1 FROM raw.geolocation AS g
                  WHERE g.geolocation_zip_code_prefix = s.seller_zip_code_prefix)
ORDER BY enforced DESC, relationship;

-- name: untranslated_categories | Product categories with no English translation
SELECT coalesce(p.product_category_name, '(null)') AS product_category_name,
       count(*) AS products
FROM raw.products AS p
LEFT JOIN raw.product_category_name_translation AS t
       ON t.product_category_name = p.product_category_name
WHERE t.product_category_name IS NULL
GROUP BY p.product_category_name
ORDER BY products DESC;

-- name: missing_children | Records with no matching child rows
-- note: Not errors in themselves (e.g. canceled orders may have no items),
-- note: but they change join results and must be considered per analysis.
SELECT 'orders with no order_items' AS check_name, count(*) AS row_count
FROM raw.orders AS o
WHERE NOT EXISTS (SELECT 1 FROM raw.order_items AS oi WHERE oi.order_id = o.order_id)
UNION ALL
SELECT 'orders with no order_payments', count(*)
FROM raw.orders AS o
WHERE NOT EXISTS (SELECT 1 FROM raw.order_payments AS op WHERE op.order_id = o.order_id)
UNION ALL
SELECT 'orders with no order_reviews', count(*)
FROM raw.orders AS o
WHERE NOT EXISTS (SELECT 1 FROM raw.order_reviews AS r WHERE r.order_id = o.order_id)
UNION ALL
SELECT 'customers with no orders', count(*)
FROM raw.customers AS c
WHERE NOT EXISTS (SELECT 1 FROM raw.orders AS o WHERE o.customer_id = c.customer_id)
UNION ALL
SELECT 'products never ordered', count(*)
FROM raw.products AS p
WHERE NOT EXISTS (SELECT 1 FROM raw.order_items AS oi WHERE oi.product_id = p.product_id)
UNION ALL
SELECT 'sellers with no sales', count(*)
FROM raw.sellers AS s
WHERE NOT EXISTS (SELECT 1 FROM raw.order_items AS oi WHERE oi.seller_id = s.seller_id)
ORDER BY check_name;

-- name: zip_format | Zip code prefix format (expected: 5 digits)
SELECT 'customers' AS table_name, count(*) AS total_rows,
       count(*) FILTER (WHERE customer_zip_code_prefix !~ '^[0-9]{5}$') AS not_5_digits
FROM raw.customers
UNION ALL
SELECT 'sellers', count(*),
       count(*) FILTER (WHERE seller_zip_code_prefix !~ '^[0-9]{5}$')
FROM raw.sellers
UNION ALL
SELECT 'geolocation', count(*),
       count(*) FILTER (WHERE geolocation_zip_code_prefix !~ '^[0-9]{5}$')
FROM raw.geolocation
ORDER BY table_name;

-- name: order_status | Order status distribution
SELECT o.order_status,
       count(*) AS orders,
       round(100.0 * count(*) / sum(count(*)) OVER (), 2) AS pct_of_orders,
       count(*) FILTER (WHERE o.order_delivered_customer_date IS NULL) AS no_delivery_date
FROM raw.orders AS o
GROUP BY o.order_status
ORDER BY orders DESC;

-- name: order_months | Orders per purchase month (all statuses)
-- note: Used to decide which sparse edge months to exclude from trend and cohort analysis.
SELECT to_char(date_trunc('month', o.order_purchase_timestamp), 'YYYY-MM') AS purchase_month,
       count(*) AS orders,
       count(*) FILTER (WHERE o.order_status = 'delivered') AS delivered_orders
FROM raw.orders AS o
GROUP BY date_trunc('month', o.order_purchase_timestamp)
ORDER BY date_trunc('month', o.order_purchase_timestamp);
