/* ============================================================================
   q07_freight_economics.sql
   ----------------------------------------------------------------------------
   Business question : How large is shipping cost relative to the product
                       price, and where (customer region, state, category,
                       distance) does freight hurt most?
   Tables used       : clean.order_items, clean.orders, clean.products,
                       clean.sellers, clean.geolocation
   SQL concepts      : CTEs, multi-table INNER/LEFT JOINs at item grain,
                       ratio of sums vs median of ratios (percentile_cont),
                       RANK, CASE banding, haversine distance with
                       trigonometric functions, corr()
   Filters           : items of delivered orders only.
   Metric            : freight_pct = sum(freight_value) / sum(price) * 100
                       (freight as % of item price). The median item-level
                       ratio is shown too, because a few cheap items with
                       high freight can move averages.
   ========================================================================== */

-- 1) Freight as % of price by customer region ---------------------------------
WITH delivered_items AS (
    -- item grain with customer location
    SELECT o.customer_region, oi.price, oi.freight_value
    FROM clean.order_items AS oi
    INNER JOIN clean.orders AS o ON o.order_id = oi.order_id
    WHERE o.is_delivered
)
SELECT customer_region,
       count(*)                                                AS items,
       round(avg(price), 2)                                    AS avg_price,
       round(avg(freight_value), 2)                            AS avg_freight,
       round(100.0 * sum(freight_value) / sum(price), 2)       AS freight_pct_of_price,
       round(percentile_cont(0.5) WITHIN GROUP (ORDER BY freight_value / price)::numeric * 100, 2) AS median_item_freight_pct
FROM delivered_items
GROUP BY customer_region
ORDER BY freight_pct_of_price DESC;

-- 2) Freight as % of price by customer state (ranked) --------------------------
WITH delivered_items AS (
    SELECT o.customer_state, o.customer_region, oi.price, oi.freight_value
    FROM clean.order_items AS oi
    INNER JOIN clean.orders AS o ON o.order_id = oi.order_id
    WHERE o.is_delivered
)
SELECT RANK() OVER (ORDER BY sum(freight_value) / sum(price) DESC) AS freight_rank,
       customer_state,
       customer_region,
       count(*)                                          AS items,
       round(avg(freight_value), 2)                      AS avg_freight,
       round(100.0 * sum(freight_value) / sum(price), 2) AS freight_pct_of_price
FROM delivered_items
GROUP BY customer_state, customer_region
ORDER BY freight_rank;

-- 3) Freight as % of price by category (categories with >= 1,000 items) ------
WITH delivered_items AS (
    SELECT p.category, oi.price, oi.freight_value
    FROM clean.order_items AS oi
    INNER JOIN clean.orders   AS o ON o.order_id = oi.order_id
    INNER JOIN clean.products AS p ON p.product_id = oi.product_id
    WHERE o.is_delivered
),
category_freight AS (
    SELECT category,
           count(*)                                       AS items,
           avg(price)                                     AS avg_price,
           avg(freight_value)                             AS avg_freight,
           100.0 * sum(freight_value) / sum(price)        AS freight_pct_of_price
    FROM delivered_items
    GROUP BY category
    HAVING count(*) >= 1000
)
SELECT RANK() OVER (ORDER BY freight_pct_of_price DESC) AS freight_rank,
       category,
       items,
       round(avg_price, 2)             AS avg_price,
       round(avg_freight, 2)           AS avg_freight,
       round(freight_pct_of_price, 2)  AS freight_pct_of_price
FROM category_freight
ORDER BY freight_rank;

-- 4) Same-state vs interstate shipments ---------------------------------------
SELECT CASE WHEN s.state = o.customer_state THEN 'same state' ELSE 'interstate' END AS route,
       count(*)                                                  AS items,
       round(avg(oi.freight_value), 2)                           AS avg_freight,
       round(100.0 * sum(oi.freight_value) / sum(oi.price), 2)   AS freight_pct_of_price,
       round(avg(o.delivery_days), 1)                            AS avg_delivery_days
FROM clean.order_items AS oi
INNER JOIN clean.orders  AS o ON o.order_id = oi.order_id
INNER JOIN clean.sellers AS s ON s.seller_id = oi.seller_id
WHERE o.is_delivered
GROUP BY CASE WHEN s.state = o.customer_state THEN 'same state' ELSE 'interstate' END
ORDER BY route DESC;

-- 5) Freight by seller-to-customer distance band ------------------------------
WITH item_distance AS (
    -- straight-line (haversine) distance between seller and customer zip centroids
    SELECT oi.price,
           oi.freight_value,
           o.delivery_days,
           2 * 6371 * asin(sqrt(
                 power(sin(radians(gc.lat - gs.lat) / 2), 2)
               + cos(radians(gs.lat)) * cos(radians(gc.lat))
               * power(sin(radians(gc.lng - gs.lng) / 2), 2))) AS distance_km
    FROM clean.order_items AS oi
    INNER JOIN clean.orders      AS o  ON o.order_id = oi.order_id
    INNER JOIN clean.sellers     AS s  ON s.seller_id = oi.seller_id
    INNER JOIN clean.customers   AS c  ON c.customer_id = o.customer_id
    INNER JOIN clean.geolocation AS gs ON gs.zip_code_prefix = s.zip_code_prefix
    INNER JOIN clean.geolocation AS gc ON gc.zip_code_prefix = c.zip_code_prefix
    WHERE o.is_delivered
),
banded AS (
    SELECT d.price, d.freight_value, d.delivery_days, d.distance_km,
           CASE WHEN distance_km < 100  THEN 1
                WHEN distance_km < 500  THEN 2
                WHEN distance_km < 1000 THEN 3
                WHEN distance_km < 2000 THEN 4
                ELSE 5 END AS band_order
    FROM item_distance AS d
)
SELECT band_order,
       CASE band_order WHEN 1 THEN '0-99 km'    WHEN 2 THEN '100-499 km'
                       WHEN 3 THEN '500-999 km' WHEN 4 THEN '1,000-1,999 km'
                       ELSE '2,000+ km' END                     AS distance_band,
       count(*)                                                 AS items,
       round(avg(freight_value), 2)                             AS avg_freight,
       round(100.0 * sum(freight_value) / sum(price), 2)        AS freight_pct_of_price,
       round(avg(delivery_days), 1)                             AS avg_delivery_days
FROM banded
GROUP BY band_order
ORDER BY band_order;

-- 6) Correlation of freight with distance, weight and price (item level) ----
WITH item_features AS (
    SELECT oi.freight_value,
           oi.price,
           p.weight_g,
           2 * 6371 * asin(sqrt(
                 power(sin(radians(gc.lat - gs.lat) / 2), 2)
               + cos(radians(gs.lat)) * cos(radians(gc.lat))
               * power(sin(radians(gc.lng - gs.lng) / 2), 2))) AS distance_km
    FROM clean.order_items AS oi
    INNER JOIN clean.orders      AS o  ON o.order_id = oi.order_id
    INNER JOIN clean.products    AS p  ON p.product_id = oi.product_id
    INNER JOIN clean.sellers     AS s  ON s.seller_id = oi.seller_id
    INNER JOIN clean.customers   AS c  ON c.customer_id = o.customer_id
    INNER JOIN clean.geolocation AS gs ON gs.zip_code_prefix = s.zip_code_prefix
    INNER JOIN clean.geolocation AS gc ON gc.zip_code_prefix = c.zip_code_prefix
    WHERE o.is_delivered
)
SELECT count(*)                                              AS items_with_location,
       round(corr(freight_value, distance_km)::numeric, 3)   AS corr_freight_distance,
       round(corr(freight_value, weight_g)::numeric, 3)      AS corr_freight_weight,
       round(corr(freight_value, price)::numeric, 3)         AS corr_freight_price
FROM item_features;
