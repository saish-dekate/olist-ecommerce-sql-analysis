# Validation report: raw layer

Run at 2026-12-07 20:08 with `python scripts/validate_load.py`. Queries: [sql/validation/raw_checks.sql](../sql/validation/raw_checks.sql).

## Row counts per table vs CSV

CSV physical lines are higher than records when quoted fields contain line breaks (review comments). The load is correct when db_rows = csv_records.

| table_name | csv_file | csv_physical_lines | csv_records | db_rows | status |
| --- | --- | ---: | ---: | ---: | --- |
| customers | olist_customers_dataset.csv | 99,441 | 99,441 | 99,441 | OK |
| geolocation | olist_geolocation_dataset.csv | 1,000,163 | 1,000,163 | 1,000,163 | OK |
| order_items | olist_order_items_dataset.csv | 112,650 | 112,650 | 112,650 | OK |
| order_payments | olist_order_payments_dataset.csv | 103,886 | 103,886 | 103,886 | OK |
| order_reviews | olist_order_reviews_dataset.csv | 104,719 | 99,224 | 99,224 | OK |
| orders | olist_orders_dataset.csv | 99,441 | 99,441 | 99,441 | OK |
| product_category_name_translation | product_category_name_translation.csv | 71 | 71 | 71 | OK |
| products | olist_products_dataset.csv | 32,951 | 32,951 | 32,951 | OK |
| sellers | olist_sellers_dataset.csv | 3,095 | 3,095 | 3,095 | OK |

## Null counts (key columns, plus any other column with nulls)

is_key = primary/foreign key column. Columns not listed have zero nulls.

| table_name | column_name | is_key | null_count | null_pct |
| --- | --- | --- | ---: | ---: |
| customers | customer_id | yes | 0 | 0.00 |
| customers | customer_unique_id | yes | 0 | 0.00 |
| geolocation | geolocation_zip_code_prefix | yes | 0 | 0.00 |
| order_items | order_id | yes | 0 | 0.00 |
| order_items | order_item_id | yes | 0 | 0.00 |
| order_items | product_id | yes | 0 | 0.00 |
| order_items | seller_id | yes | 0 | 0.00 |
| order_payments | order_id | yes | 0 | 0.00 |
| order_payments | payment_sequential | yes | 0 | 0.00 |
| order_reviews | review_id | yes | 0 | 0.00 |
| order_reviews | order_id | yes | 0 | 0.00 |
| order_reviews | review_comment_title | no | 87,656 | 88.34 |
| order_reviews | review_comment_message | no | 58,247 | 58.70 |
| orders | order_id | yes | 0 | 0.00 |
| orders | customer_id | yes | 0 | 0.00 |
| orders | order_approved_at | no | 160 | 0.16 |
| orders | order_delivered_carrier_date | no | 1,783 | 1.79 |
| orders | order_delivered_customer_date | no | 2,965 | 2.98 |
| product_category_name_translation | product_category_name | yes | 0 | 0.00 |
| products | product_id | yes | 0 | 0.00 |
| products | product_category_name | no | 610 | 1.85 |
| products | product_name_lenght | no | 610 | 1.85 |
| products | product_description_lenght | no | 610 | 1.85 |
| products | product_photos_qty | no | 610 | 1.85 |
| products | product_weight_g | no | 2 | 0.01 |
| products | product_length_cm | no | 2 | 0.01 |
| products | product_height_cm | no | 2 | 0.01 |
| products | product_width_cm | no | 2 | 0.01 |
| sellers | seller_id | yes | 0 | 0.00 |

## Duplicate checks on keys

duplicate_rows = total_rows - distinct_keys. Declared primary keys must be 0; the other rows show expected repeats that the clean layer must handle.

| key_checked | total_rows | distinct_keys | duplicate_rows |
| --- | ---: | ---: | ---: |
| customers.customer_id (PK) | 99,441 | 99,441 | 0 |
| customers.customer_unique_id | 99,441 | 96,096 | 3,345 |
| geolocation (all columns: exact duplicate rows) | 1,000,163 | 738,332 | 261,831 |
| geolocation.geolocation_zip_code_prefix | 1,000,163 | 19,015 | 981,148 |
| order_items.order_id | 112,650 | 98,666 | 13,984 |
| order_items (order_id, order_item_id) (PK) | 112,650 | 112,650 | 0 |
| order_payments.order_id | 103,886 | 99,440 | 4,446 |
| order_payments (order_id, payment_sequential) (PK) | 103,886 | 103,886 | 0 |
| order_reviews.order_id | 99,224 | 98,673 | 551 |
| order_reviews.review_id | 99,224 | 98,410 | 814 |
| order_reviews (review_id, order_id) (PK) | 99,224 | 99,224 | 0 |
| orders.customer_id | 99,441 | 99,441 | 0 |
| orders.order_id (PK) | 99,441 | 99,441 | 0 |
| product_category_name_translation.product_category_name (PK) | 71 | 71 | 0 |
| products.product_id (PK) | 32,951 | 32,951 | 0 |
| sellers.seller_id (PK) | 3,095 | 3,095 | 0 |

## Orphan foreign keys

enforced = declared as a FOREIGN KEY in 00_schema.sql (must be 0). Non-enforced relationships are measured here and handled in the clean layer.

| relationship | enforced | orphan_rows | distinct_orphan_values |
| --- | --- | ---: | ---: |
| order_items.order_id -> orders | yes | 0 | 0 |
| order_items.product_id -> products | yes | 0 | 0 |
| order_items.seller_id -> sellers | yes | 0 | 0 |
| order_payments.order_id -> orders | yes | 0 | 0 |
| order_reviews.order_id -> orders | yes | 0 | 0 |
| orders.customer_id -> customers | yes | 0 | 0 |
| customers.customer_zip_code_prefix -> geolocation | no | 278 | 157 |
| products.product_category_name -> translation (non-null only) | no | 13 | 2 |
| sellers.seller_zip_code_prefix -> geolocation | no | 7 | 7 |

## Product categories with no English translation

| product_category_name | products |
| --- | ---: |
| (null) | 610 |
| portateis_cozinha_e_preparadores_de_alimentos | 10 |
| pc_gamer | 3 |

## Records with no matching child rows

Not errors in themselves (e.g. canceled orders may have no items), but they change join results and must be considered per analysis.

| check_name | row_count |
| --- | ---: |
| customers with no orders | 0 |
| orders with no order_items | 775 |
| orders with no order_payments | 1 |
| orders with no order_reviews | 768 |
| products never ordered | 0 |
| sellers with no sales | 0 |

## Zip code prefix format (expected: 5 digits)

| table_name | total_rows | not_5_digits |
| --- | ---: | ---: |
| customers | 99,441 | 0 |
| geolocation | 1,000,163 | 0 |
| sellers | 3,095 | 0 |

## Order status distribution

| order_status | orders | pct_of_orders | no_delivery_date |
| --- | ---: | ---: | ---: |
| delivered | 96,478 | 97.02 | 8 |
| shipped | 1,107 | 1.11 | 1,107 |
| canceled | 625 | 0.63 | 619 |
| unavailable | 609 | 0.61 | 609 |
| invoiced | 314 | 0.32 | 314 |
| processing | 301 | 0.30 | 301 |
| created | 5 | 0.01 | 5 |
| approved | 2 | 0.00 | 2 |

## Orders per purchase month (all statuses)

Used to decide which sparse edge months to exclude from trend and cohort analysis.

| purchase_month | orders | delivered_orders |
| --- | ---: | ---: |
| 2016-09 | 4 | 1 |
| 2016-10 | 324 | 265 |
| 2016-12 | 1 | 1 |
| 2017-01 | 800 | 750 |
| 2017-02 | 1,780 | 1,653 |
| 2017-03 | 2,682 | 2,546 |
| 2017-04 | 2,404 | 2,303 |
| 2017-05 | 3,700 | 3,546 |
| 2017-06 | 3,245 | 3,135 |
| 2017-07 | 4,026 | 3,872 |
| 2017-08 | 4,331 | 4,193 |
| 2017-09 | 4,285 | 4,150 |
| 2017-10 | 4,631 | 4,478 |
| 2017-11 | 7,544 | 7,289 |
| 2017-12 | 5,673 | 5,513 |
| 2018-01 | 7,269 | 7,069 |
| 2018-02 | 6,728 | 6,555 |
| 2018-03 | 7,211 | 7,003 |
| 2018-04 | 6,939 | 6,798 |
| 2018-05 | 6,873 | 6,749 |
| 2018-06 | 6,167 | 6,099 |
| 2018-07 | 6,292 | 6,159 |
| 2018-08 | 6,512 | 6,351 |
| 2018-09 | 16 | 0 |
| 2018-10 | 4 | 0 |
