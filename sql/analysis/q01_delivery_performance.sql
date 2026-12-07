/* ============================================================================
   q01_delivery_performance.sql
   ----------------------------------------------------------------------------
   Business question : How often are orders delivered after the date promised
                       to the customer - overall, by customer state and by
                       month? Which states are worst?
   Tables used       : clean.orders
   SQL concepts      : CTEs, FILTER aggregates, percentile_cont,
                       window functions (RANK, SUM OVER () for the overall
                       benchmark), GROUP BY
   Filters           : delivered orders only (order_status = 'delivered' with
                       a customer delivery date). Monthly trend also limited
                       to the analysis window 2017-01 .. 2018-08.
   Definition        : late = delivered calendar date > estimated date.
   ========================================================================== */

-- 1) Overall delivery performance --------------------------------------------
WITH delivered AS (
    -- one row per delivered order
    SELECT order_id, delivery_days, estimated_vs_actual_days, is_late
    FROM clean.orders
    WHERE is_delivered
)
SELECT count(*)                                              AS delivered_orders,
       count(*) FILTER (WHERE is_late)                       AS late_orders,
       round(100.0 * count(*) FILTER (WHERE is_late) / count(*), 2) AS late_rate_pct,
       round(avg(delivery_days), 1)                          AS avg_delivery_days,
       percentile_cont(0.5) WITHIN GROUP (ORDER BY delivery_days) AS median_delivery_days,
       round(avg(estimated_vs_actual_days) FILTER (WHERE is_late), 1)      AS avg_days_late_if_late,
       round(avg(-estimated_vs_actual_days) FILTER (WHERE NOT is_late), 1) AS avg_days_early_if_not_late
FROM delivered;

-- 2) Late-delivery rate by customer state, ranked worst first ----------------
WITH delivered AS (
    -- one row per delivered order with the customer's state
    SELECT customer_state, customer_region, delivery_days, is_late
    FROM clean.orders
    WHERE is_delivered
),
state_stats AS (
    -- aggregate to one row per state
    SELECT customer_state,
           customer_region,
           count(*)                         AS delivered_orders,
           count(*) FILTER (WHERE is_late)  AS late_orders,
           avg(delivery_days)               AS avg_delivery_days
    FROM delivered
    GROUP BY customer_state, customer_region
)
SELECT RANK() OVER (ORDER BY 1.0 * late_orders / delivered_orders DESC) AS late_rank,
       customer_state,
       customer_region,
       delivered_orders,
       late_orders,
       round(100.0 * late_orders / delivered_orders, 2)     AS late_rate_pct,
       round(100.0 * late_orders / sum(late_orders) OVER (), 2) AS pct_of_all_late_orders,
       -- difference vs the national rate, in percentage points
       round(100.0 * late_orders / delivered_orders
             - 100.0 * sum(late_orders) OVER () / sum(delivered_orders) OVER (), 2) AS pp_vs_national,
       round(avg_delivery_days, 1)                          AS avg_delivery_days
FROM state_stats
ORDER BY late_rank;

-- 3) Late-delivery rate by customer region ------------------------------------
SELECT customer_region,
       count(*)                                                AS delivered_orders,
       round(100.0 * count(*) FILTER (WHERE is_late) / count(*), 2) AS late_rate_pct,
       round(avg(delivery_days), 1)                            AS avg_delivery_days
FROM clean.orders
WHERE is_delivered
GROUP BY customer_region
ORDER BY late_rate_pct DESC;

-- 4) Monthly trend (purchase month, analysis window only) ---------------------
SELECT to_char(purchase_month, 'YYYY-MM')                       AS purchase_month,
       count(*)                                                AS delivered_orders,
       count(*) FILTER (WHERE is_late)                         AS late_orders,
       round(100.0 * count(*) FILTER (WHERE is_late) / count(*), 2) AS late_rate_pct,
       round(avg(delivery_days), 1)                            AS avg_delivery_days
FROM clean.orders
WHERE is_delivered
  AND in_analysis_window
GROUP BY purchase_month
ORDER BY purchase_month;
