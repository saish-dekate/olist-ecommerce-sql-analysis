/* ============================================================================
   q04_seller_quality.sql
   ----------------------------------------------------------------------------
   Business question : Which sellers give the worst customer experience
                       (late deliveries, low review scores, cancellations),
                       and which HIGH-REVENUE sellers have poor experience?
   Tables used       : clean.order_items, clean.orders, clean.order_reviews
   SQL concepts      : CTEs, de-duplication to (seller, order) grain,
                       LEFT JOIN, FILTER aggregates, window functions
                       (RANK, NTILE, PERCENTILE via percentile_cont)
   Grain             : one row per (seller_id, order_id) before aggregating,
                       so multi-item orders are counted once per seller.
   Filters           : all order statuses for cancellation rate; delivered
                       orders for late rate and revenue; reviewed orders
                       for review score.
   Threshold         : sellers with at least 50 orders ("qualified").
   Flag rule         : top revenue quartile AND (bottom review-score
                       quartile OR top late-rate quartile), quartiles taken
                       among qualified sellers.
   ========================================================================== */

-- 1) Seller scorecard summary -------------------------------------------------
WITH seller_orders AS (
    -- one row per seller per order; revenue = that seller's items in the order
    SELECT oi.seller_id,
           oi.order_id,
           sum(oi.price) AS seller_revenue
    FROM clean.order_items AS oi
    GROUP BY oi.seller_id, oi.order_id
),
seller_stats AS (
    -- one row per seller with experience metrics
    SELECT so.seller_id,
           count(*)                                                      AS orders,
           count(*) FILTER (WHERE o.order_status = 'canceled')           AS canceled_orders,
           count(*) FILTER (WHERE o.is_delivered)                        AS delivered_orders,
           count(*) FILTER (WHERE o.is_late)                             AS late_orders,
           avg(r.review_score)                                           AS avg_review_score,
           sum(so.seller_revenue) FILTER (WHERE o.is_delivered)          AS revenue
    FROM seller_orders AS so
    INNER JOIN clean.orders AS o       ON o.order_id = so.order_id
    LEFT JOIN clean.order_reviews AS r ON r.order_id = so.order_id
    GROUP BY so.seller_id
)
SELECT count(*)                                                     AS sellers_with_orders,
       count(*) FILTER (WHERE orders >= 50)                         AS qualified_sellers,
       round(100.0 * sum(revenue) FILTER (WHERE orders >= 50) / sum(revenue), 2) AS qualified_revenue_share_pct,
       round(percentile_cont(0.5) WITHIN GROUP (ORDER BY 100.0 * late_orders / NULLIF(delivered_orders, 0))
             FILTER (WHERE orders >= 50)::numeric, 2)               AS median_late_rate_pct,
       round(percentile_cont(0.5) WITHIN GROUP (ORDER BY avg_review_score)
             FILTER (WHERE orders >= 50)::numeric, 2)               AS median_avg_review,
       round(percentile_cont(0.5) WITHIN GROUP (ORDER BY 100.0 * canceled_orders / orders)
             FILTER (WHERE orders >= 50)::numeric, 2)               AS median_cancel_rate_pct
FROM seller_stats;

-- 2) Qualified sellers ranked on each metric: worst 10 by late rate ----------
WITH seller_orders AS (
    SELECT oi.seller_id, oi.order_id, sum(oi.price) AS seller_revenue
    FROM clean.order_items AS oi
    GROUP BY oi.seller_id, oi.order_id
),
seller_stats AS (
    SELECT so.seller_id,
           count(*)                                              AS orders,
           count(*) FILTER (WHERE o.order_status = 'canceled')   AS canceled_orders,
           count(*) FILTER (WHERE o.is_delivered)                AS delivered_orders,
           count(*) FILTER (WHERE o.is_late)                     AS late_orders,
           avg(r.review_score)                                   AS avg_review_score,
           sum(so.seller_revenue) FILTER (WHERE o.is_delivered)  AS revenue
    FROM seller_orders AS so
    INNER JOIN clean.orders AS o       ON o.order_id = so.order_id
    LEFT JOIN clean.order_reviews AS r ON r.order_id = so.order_id
    GROUP BY so.seller_id
    HAVING count(*) >= 50
),
ranked AS (
    -- rank on each metric (1 = worst)
    SELECT s.seller_id, s.orders, s.delivered_orders, s.avg_review_score, s.revenue,
           100.0 * late_orders / NULLIF(delivered_orders, 0)                  AS late_rate_pct,
           100.0 * canceled_orders / orders                                   AS cancel_rate_pct,
           RANK() OVER (ORDER BY 1.0 * late_orders / NULLIF(delivered_orders, 0) DESC NULLS LAST) AS late_rank,
           RANK() OVER (ORDER BY avg_review_score ASC)                        AS review_rank,
           RANK() OVER (ORDER BY 1.0 * canceled_orders / orders DESC)         AS cancel_rank
    FROM seller_stats AS s
)
SELECT late_rank, seller_id, orders, delivered_orders,
       round(late_rate_pct, 2)    AS late_rate_pct,
       round(avg_review_score, 2) AS avg_review_score,
       round(cancel_rate_pct, 2)  AS cancel_rate_pct,
       round(revenue, 0)          AS revenue
FROM ranked
WHERE late_rank <= 10
ORDER BY late_rank;

-- 3) Worst 10 qualified sellers by average review score ------------------------
WITH seller_orders AS (
    SELECT oi.seller_id, oi.order_id, sum(oi.price) AS seller_revenue
    FROM clean.order_items AS oi
    GROUP BY oi.seller_id, oi.order_id
),
seller_stats AS (
    SELECT so.seller_id,
           count(*)                                              AS orders,
           count(*) FILTER (WHERE o.order_status = 'canceled')   AS canceled_orders,
           count(*) FILTER (WHERE o.is_delivered)                AS delivered_orders,
           count(*) FILTER (WHERE o.is_late)                     AS late_orders,
           count(r.review_score)                                 AS reviewed_orders,
           avg(r.review_score)                                   AS avg_review_score,
           sum(so.seller_revenue) FILTER (WHERE o.is_delivered)  AS revenue
    FROM seller_orders AS so
    INNER JOIN clean.orders AS o       ON o.order_id = so.order_id
    LEFT JOIN clean.order_reviews AS r ON r.order_id = so.order_id
    GROUP BY so.seller_id
    HAVING count(*) >= 50
)
SELECT RANK() OVER (ORDER BY avg_review_score ASC)                    AS review_rank,
       seller_id, orders, reviewed_orders,
       round(avg_review_score, 2)                                     AS avg_review_score,
       round(100.0 * late_orders / NULLIF(delivered_orders, 0), 2)    AS late_rate_pct,
       round(100.0 * canceled_orders / orders, 2)                     AS cancel_rate_pct,
       round(revenue, 0)                                              AS revenue
FROM seller_stats
ORDER BY review_rank
LIMIT 10;

-- 4) Worst 10 qualified sellers by cancellation rate ----------------------------
WITH seller_orders AS (
    SELECT oi.seller_id, oi.order_id
    FROM clean.order_items AS oi
    GROUP BY oi.seller_id, oi.order_id
),
seller_stats AS (
    SELECT so.seller_id,
           count(*)                                             AS orders,
           count(*) FILTER (WHERE o.order_status = 'canceled')  AS canceled_orders
    FROM seller_orders AS so
    INNER JOIN clean.orders AS o ON o.order_id = so.order_id
    GROUP BY so.seller_id
    HAVING count(*) >= 50
)
SELECT RANK() OVER (ORDER BY 1.0 * canceled_orders / orders DESC) AS cancel_rank,
       seller_id, orders, canceled_orders,
       round(100.0 * canceled_orders / orders, 2)                 AS cancel_rate_pct
FROM seller_stats
ORDER BY cancel_rank
LIMIT 10;

-- 5) High-revenue sellers with poor customer experience (flag) ----------------
WITH seller_orders AS (
    SELECT oi.seller_id, oi.order_id, sum(oi.price) AS seller_revenue
    FROM clean.order_items AS oi
    GROUP BY oi.seller_id, oi.order_id
),
seller_stats AS (
    SELECT so.seller_id,
           count(*)                                              AS orders,
           count(*) FILTER (WHERE o.order_status = 'canceled')   AS canceled_orders,
           count(*) FILTER (WHERE o.is_delivered)                AS delivered_orders,
           count(*) FILTER (WHERE o.is_late)                     AS late_orders,
           avg(r.review_score)                                   AS avg_review_score,
           COALESCE(sum(so.seller_revenue) FILTER (WHERE o.is_delivered), 0) AS revenue
    FROM seller_orders AS so
    INNER JOIN clean.orders AS o       ON o.order_id = so.order_id
    LEFT JOIN clean.order_reviews AS r ON r.order_id = so.order_id
    GROUP BY so.seller_id
    HAVING count(*) >= 50
),
quartiles AS (
    -- quartile 1 = highest revenue / lowest score / highest late rate
    SELECT s.seller_id, s.orders, s.canceled_orders, s.revenue, s.avg_review_score,
           1.0 * late_orders / NULLIF(delivered_orders, 0)                       AS late_rate,
           NTILE(4) OVER (ORDER BY revenue DESC, seller_id)                                 AS revenue_quartile,
           NTILE(4) OVER (ORDER BY avg_review_score ASC, seller_id)                         AS low_score_quartile,
           NTILE(4) OVER (ORDER BY 1.0 * late_orders / NULLIF(delivered_orders, 0) DESC NULLS LAST, seller_id) AS high_late_quartile,
           100.0 * revenue / sum(revenue) OVER ()                                AS share_of_qualified_revenue
    FROM seller_stats AS s
),
flagged AS (
    -- top-revenue sellers that sit in the worst quartile on score or lateness
    SELECT q.seller_id, q.orders, q.canceled_orders, q.revenue, q.avg_review_score,
           q.late_rate, q.share_of_qualified_revenue,
           CASE WHEN low_score_quartile = 1 AND high_late_quartile = 1 THEN 'low score + late'
                WHEN low_score_quartile = 1 THEN 'low score'
                ELSE 'late' END AS flag_reason
    FROM quartiles AS q
    WHERE revenue_quartile = 1
      AND (low_score_quartile = 1 OR high_late_quartile = 1)
)
SELECT seller_id,
       orders,
       round(revenue, 0)                           AS revenue,
       round(share_of_qualified_revenue, 2)        AS revenue_share_pct,
       round(avg_review_score, 2)                  AS avg_review_score,
       round(100.0 * late_rate, 2)                 AS late_rate_pct,
       round(100.0 * canceled_orders / orders, 2)  AS cancel_rate_pct,
       flag_reason
FROM flagged
ORDER BY revenue DESC;

-- 6) Flag summary: how much revenue sits with flagged sellers -------------------
WITH seller_orders AS (
    SELECT oi.seller_id, oi.order_id, sum(oi.price) AS seller_revenue
    FROM clean.order_items AS oi
    GROUP BY oi.seller_id, oi.order_id
),
seller_stats AS (
    SELECT so.seller_id,
           count(*)                                              AS orders,
           count(*) FILTER (WHERE o.is_delivered)                AS delivered_orders,
           count(*) FILTER (WHERE o.is_late)                     AS late_orders,
           avg(r.review_score)                                   AS avg_review_score,
           COALESCE(sum(so.seller_revenue) FILTER (WHERE o.is_delivered), 0) AS revenue
    FROM seller_orders AS so
    INNER JOIN clean.orders AS o       ON o.order_id = so.order_id
    LEFT JOIN clean.order_reviews AS r ON r.order_id = so.order_id
    GROUP BY so.seller_id
    HAVING count(*) >= 50
),
quartiles AS (
    SELECT s.seller_id, s.revenue, s.avg_review_score,
           NTILE(4) OVER (ORDER BY revenue DESC, seller_id)                                 AS revenue_quartile,
           NTILE(4) OVER (ORDER BY avg_review_score ASC, seller_id)                         AS low_score_quartile,
           NTILE(4) OVER (ORDER BY 1.0 * late_orders / NULLIF(delivered_orders, 0) DESC NULLS LAST, seller_id) AS high_late_quartile
    FROM seller_stats AS s
)
SELECT count(*)                                                       AS qualified_sellers,
       count(*) FILTER (WHERE revenue_quartile = 1)                   AS top_revenue_quartile_sellers,
       count(*) FILTER (WHERE revenue_quartile = 1
                          AND (low_score_quartile = 1 OR high_late_quartile = 1)) AS flagged_sellers,
       round(sum(revenue) FILTER (WHERE revenue_quartile = 1
                          AND (low_score_quartile = 1 OR high_late_quartile = 1)), 0) AS flagged_revenue,
       round(100.0 * sum(revenue) FILTER (WHERE revenue_quartile = 1
                          AND (low_score_quartile = 1 OR high_late_quartile = 1))
             / sum(revenue), 2)                                       AS flagged_share_of_qualified_revenue_pct,
       round(avg(avg_review_score) FILTER (WHERE revenue_quartile = 1
                          AND (low_score_quartile = 1 OR high_late_quartile = 1)), 2) AS flagged_avg_review,
       round(avg(avg_review_score) FILTER (WHERE revenue_quartile = 1
                          AND NOT (low_score_quartile = 1 OR high_late_quartile = 1)), 2) AS other_top_quartile_avg_review
FROM quartiles;
