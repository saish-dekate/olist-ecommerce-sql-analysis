/* ============================================================================
   q02_late_delivery_vs_reviews.sql
   ----------------------------------------------------------------------------
   Business question : How does delivery timing relate to customer review
                       scores? Does the pattern hold inside the largest
                       product categories?
   Tables used       : clean.orders, clean.order_reviews, clean.order_items,
                       clean.products
   SQL concepts      : CTEs, INNER/LEFT JOINs at order grain, HAVING,
                       FILTER aggregates (pivot), window functions
                       (SUM OVER, ROW_NUMBER for top-N)
   Filters           : delivered orders with a review (one review per order:
                       latest review rule from the clean layer).
   Buckets           : early (<0 days vs estimate), on time (0),
                       1-3 days late, 4-7 days late, 8+ days late.
   ========================================================================== */

-- 1) Review score by delivery-delay bucket ------------------------------------
WITH reviewed AS (
    -- delivered orders joined to their single review (order grain)
    SELECT o.order_id, o.delay_bucket, o.delay_bucket_order, r.review_score
    FROM clean.orders AS o
    INNER JOIN clean.order_reviews AS r
            ON r.order_id = o.order_id
    WHERE o.is_delivered
)
SELECT delay_bucket,
       count(*)                                                     AS orders,
       round(100.0 * count(*) / sum(count(*)) OVER (), 2)           AS pct_of_orders,
       round(avg(review_score), 2)                                  AS avg_review_score,
       round(100.0 * count(*) FILTER (WHERE review_score <= 2) / count(*), 2) AS pct_1_2_star,
       round(100.0 * count(*) FILTER (WHERE review_score = 5) / count(*), 2)  AS pct_5_star,
       -- share of ALL 1-2 star reviews that fall in this bucket
       round(100.0 * count(*) FILTER (WHERE review_score <= 2)
             / sum(count(*) FILTER (WHERE review_score <= 2)) OVER (), 2)     AS pct_of_all_1_2_star
FROM reviewed
GROUP BY delay_bucket, delay_bucket_order
ORDER BY delay_bucket_order;

-- 2) Same comparison inside the top 5 categories (late vs not late) ----------
WITH order_category AS (
    -- keep orders whose items all belong to ONE category, so each order
    -- (and its single review) maps to exactly one category
    SELECT oi.order_id, min(p.category) AS category
    FROM clean.order_items AS oi
    INNER JOIN clean.products AS p
            ON p.product_id = oi.product_id
    GROUP BY oi.order_id
    HAVING count(DISTINCT p.category) = 1
),
reviewed AS (
    -- delivered, reviewed, single-category orders
    SELECT oc.category, o.is_late, o.delay_bucket_order, r.review_score
    FROM clean.orders AS o
    INNER JOIN clean.order_reviews AS r ON r.order_id = o.order_id
    INNER JOIN order_category AS oc     ON oc.order_id = o.order_id
    WHERE o.is_delivered
),
top_categories AS (
    -- the 5 categories with the most reviewed delivered orders
    SELECT category
    FROM reviewed
    GROUP BY category
    ORDER BY count(*) DESC
    LIMIT 5
)
SELECT rv.category,
       count(*) FILTER (WHERE NOT rv.is_late)                         AS orders_not_late,
       count(*) FILTER (WHERE rv.is_late)                             AS orders_late,
       round(avg(rv.review_score) FILTER (WHERE NOT rv.is_late), 2)   AS avg_score_not_late,
       round(avg(rv.review_score) FILTER (WHERE rv.is_late), 2)       AS avg_score_late,
       round(avg(rv.review_score) FILTER (WHERE rv.is_late)
             - avg(rv.review_score) FILTER (WHERE NOT rv.is_late), 2) AS score_gap,
       round(100.0 * count(*) FILTER (WHERE NOT rv.is_late AND rv.review_score <= 2)
             / count(*) FILTER (WHERE NOT rv.is_late), 1)             AS pct_1_2_star_not_late,
       round(100.0 * count(*) FILTER (WHERE rv.is_late AND rv.review_score <= 2)
             / count(*) FILTER (WHERE rv.is_late), 1)                 AS pct_1_2_star_late
FROM reviewed AS rv
INNER JOIN top_categories AS tc
        ON tc.category = rv.category
GROUP BY rv.category
ORDER BY count(*) DESC;

-- 3) Average score by bucket inside the top 5 categories (pivot) -------------
WITH order_category AS (
    -- single-category orders only (see query 2)
    SELECT oi.order_id, min(p.category) AS category
    FROM clean.order_items AS oi
    INNER JOIN clean.products AS p
            ON p.product_id = oi.product_id
    GROUP BY oi.order_id
    HAVING count(DISTINCT p.category) = 1
),
reviewed AS (
    SELECT oc.category, o.delay_bucket_order, r.review_score
    FROM clean.orders AS o
    INNER JOIN clean.order_reviews AS r ON r.order_id = o.order_id
    INNER JOIN order_category AS oc     ON oc.order_id = o.order_id
    WHERE o.is_delivered
),
top_categories AS (
    SELECT category
    FROM reviewed
    GROUP BY category
    ORDER BY count(*) DESC
    LIMIT 5
)
SELECT rv.category,
       round(avg(rv.review_score) FILTER (WHERE rv.delay_bucket_order = 1), 2) AS early,
       round(avg(rv.review_score) FILTER (WHERE rv.delay_bucket_order = 2), 2) AS on_time,
       round(avg(rv.review_score) FILTER (WHERE rv.delay_bucket_order = 3), 2) AS late_1_3,
       round(avg(rv.review_score) FILTER (WHERE rv.delay_bucket_order = 4), 2) AS late_4_7,
       round(avg(rv.review_score) FILTER (WHERE rv.delay_bucket_order = 5), 2) AS late_8_plus,
       count(*) FILTER (WHERE rv.delay_bucket_order = 5)                       AS n_late_8_plus
FROM reviewed AS rv
INNER JOIN top_categories AS tc
        ON tc.category = rv.category
GROUP BY rv.category
ORDER BY rv.category;

-- 4) How many delivered, reviewed orders were excluded as multi-category -----
WITH order_category_count AS (
    SELECT oi.order_id, count(DISTINCT p.category) AS categories
    FROM clean.order_items AS oi
    INNER JOIN clean.products AS p
            ON p.product_id = oi.product_id
    GROUP BY oi.order_id
)
SELECT count(*)                                     AS delivered_reviewed_orders,
       count(*) FILTER (WHERE occ.categories > 1)   AS multi_category_orders_excluded
FROM clean.orders AS o
INNER JOIN clean.order_reviews AS r         ON r.order_id = o.order_id
INNER JOIN order_category_count AS occ      ON occ.order_id = o.order_id
WHERE o.is_delivered;
