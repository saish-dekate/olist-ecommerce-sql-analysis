/* ============================================================================
   00_schema.sql  -  Raw layer for the Olist Brazilian E-Commerce dataset
   ----------------------------------------------------------------------------
   Purpose      : Create one table per source CSV in schema "raw", typed
                  correctly, with primary keys and foreign keys where the data
                  supports them. Column names mirror the CSV headers exactly
                  (including the source misspellings in raw.products); fixes
                  happen in the clean layer (01_clean_views.sql).
   Tables       : raw.customers, raw.geolocation, raw.sellers,
                  raw.product_category_name_translation, raw.products,
                  raw.orders, raw.order_items, raw.order_payments,
                  raw.order_reviews
   SQL concepts : DDL, data types, primary keys, composite keys,
                  foreign keys, indexes
   Notes        :
     - Re-runnable: the schema is dropped and rebuilt on every load.
     - Zip code prefixes are stored as text to keep leading zeros.
     - Relationships deliberately NOT enforced (checked in the validation
       report instead):
         * products.product_category_name -> translation table
           (some categories have no English translation)
         * customer / seller zip prefix -> geolocation
           (geolocation has no unique key and does not cover every prefix)
     - raw.geolocation has no primary key: it holds many rows per zip prefix.
     - raw.order_reviews uses (review_id, order_id) as its key because
       review_id alone repeats across orders.
   ========================================================================== */

DROP SCHEMA IF EXISTS raw CASCADE;
CREATE SCHEMA raw;

-- Customer record per ORDER. customer_unique_id identifies the real person.
CREATE TABLE raw.customers (
    customer_id               varchar(32)  PRIMARY KEY,
    customer_unique_id        varchar(32)  NOT NULL,
    customer_zip_code_prefix  varchar(5),
    customer_city             text,
    customer_state            char(2)
);

-- Many rows per zip prefix (different lat/lng points); no natural key.
CREATE TABLE raw.geolocation (
    geolocation_zip_code_prefix  varchar(5),
    geolocation_lat              double precision,
    geolocation_lng              double precision,
    geolocation_city             text,
    geolocation_state            char(2)
);

CREATE TABLE raw.sellers (
    seller_id               varchar(32)  PRIMARY KEY,
    seller_zip_code_prefix  varchar(5),
    seller_city             text,
    seller_state            char(2)
);

CREATE TABLE raw.product_category_name_translation (
    product_category_name          text  PRIMARY KEY,
    product_category_name_english  text
);

-- Column names keep the source spelling ("lenght"); renamed in the clean layer.
CREATE TABLE raw.products (
    product_id                  varchar(32)  PRIMARY KEY,
    product_category_name       text,
    product_name_lenght         integer,
    product_description_lenght  integer,
    product_photos_qty          integer,
    product_weight_g            integer,
    product_length_cm           integer,
    product_height_cm           integer,
    product_width_cm            integer
);

CREATE TABLE raw.orders (
    order_id                       varchar(32)  PRIMARY KEY,
    customer_id                    varchar(32)  NOT NULL
                                   REFERENCES raw.customers (customer_id),
    order_status                   text         NOT NULL,
    order_purchase_timestamp       timestamp    NOT NULL,
    order_approved_at              timestamp,
    order_delivered_carrier_date   timestamp,
    order_delivered_customer_date  timestamp,
    order_estimated_delivery_date  timestamp
);

-- One row per item line in an order (order_item_id = 1, 2, 3 ...).
CREATE TABLE raw.order_items (
    order_id             varchar(32)    NOT NULL REFERENCES raw.orders (order_id),
    order_item_id        smallint       NOT NULL,
    product_id           varchar(32)    NOT NULL REFERENCES raw.products (product_id),
    seller_id            varchar(32)    NOT NULL REFERENCES raw.sellers (seller_id),
    shipping_limit_date  timestamp,
    price                numeric(12,2)  NOT NULL,
    freight_value        numeric(12,2)  NOT NULL,
    PRIMARY KEY (order_id, order_item_id)
);

-- One row per payment line (installment plans / mixed methods / vouchers).
CREATE TABLE raw.order_payments (
    order_id              varchar(32)    NOT NULL REFERENCES raw.orders (order_id),
    payment_sequential    smallint       NOT NULL,
    payment_type          text           NOT NULL,
    payment_installments  smallint       NOT NULL,
    payment_value         numeric(12,2)  NOT NULL,
    PRIMARY KEY (order_id, payment_sequential)
);

-- review_id is not unique on its own, and an order can have several reviews.
CREATE TABLE raw.order_reviews (
    review_id                varchar(32)  NOT NULL,
    order_id                 varchar(32)  NOT NULL REFERENCES raw.orders (order_id),
    review_score             smallint     NOT NULL,
    review_comment_title     text,
    review_comment_message   text,
    review_creation_date     timestamp,
    review_answer_timestamp  timestamp,
    PRIMARY KEY (review_id, order_id)
);

-- Indexes on foreign-key / join columns (PKs are indexed automatically).
CREATE INDEX ix_customers_unique_id   ON raw.customers (customer_unique_id);
CREATE INDEX ix_geolocation_zip       ON raw.geolocation (geolocation_zip_code_prefix);
CREATE INDEX ix_orders_customer_id    ON raw.orders (customer_id);
CREATE INDEX ix_order_items_product   ON raw.order_items (product_id);
CREATE INDEX ix_order_items_seller    ON raw.order_items (seller_id);
CREATE INDEX ix_order_reviews_order   ON raw.order_reviews (order_id);
