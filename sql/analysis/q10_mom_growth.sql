/* ============================================================================
   q10_mom_growth.sql
   ----------------------------------------------------------------------------
   Business question : How did orders, revenue and average order value (AOV)
                       develop month over month, and what is the underlying
                       trend once month-to-month noise is smoothed?
   Tables used       : clean.orders, clean.order_items
   SQL concepts      : CTEs, LAG for month-over-month % change, AVG OVER
                       (ROWS BETWEEN 2 PRECEDING AND CURRENT ROW) for a
                       3-month rolling average, ROW_NUMBER to suppress
                       incomplete rolling windows, FILTER for period totals
   Filters           : delivered orders, purchase months 2017-01 .. 2018-08.
   Definitions       : revenue = item price (excludes freight);
                       AOV = revenue / orders.
   ========================================================================== */

-- 1) Monthly KPIs with MoM change and 3-month rolling averages ----------------
WITH order_revenue AS (
    -- one row per delivered order in the analysis window
    SELECT o.order_id, o.purchase_month, sum(oi.price) AS revenue
    FROM clean.orders AS o
    INNER JOIN clean.order_items AS oi ON oi.order_id = o.order_id
    WHERE o.is_delivered
      AND o.in_analysis_window
    GROUP BY o.order_id, o.purchase_month
),
monthly AS (
    -- one row per month
    SELECT purchase_month,
           count(*)       AS orders,
           sum(revenue)   AS revenue,
           avg(revenue)   AS aov
    FROM order_revenue
    GROUP BY purchase_month
),
with_windows AS (
    -- previous month values and rolling 3-month averages
    SELECT m.purchase_month, m.orders, m.revenue, m.aov,
           LAG(orders)  OVER (ORDER BY purchase_month)  AS prev_orders,
           LAG(revenue) OVER (ORDER BY purchase_month)  AS prev_revenue,
           LAG(aov)     OVER (ORDER BY purchase_month)  AS prev_aov,
           AVG(orders)  OVER (ORDER BY purchase_month ROWS BETWEEN 2 PRECEDING AND CURRENT ROW) AS orders_3m_avg,
           AVG(revenue) OVER (ORDER BY purchase_month ROWS BETWEEN 2 PRECEDING AND CURRENT ROW) AS revenue_3m_avg,
           ROW_NUMBER() OVER (ORDER BY purchase_month) AS month_index
    FROM monthly AS m
)
SELECT to_char(purchase_month, 'YYYY-MM')                              AS month,
       orders,
       round(100.0 * (orders - prev_orders) / prev_orders, 1)          AS orders_mom_pct,
       round(revenue, 0)                                               AS revenue,
       round(100.0 * (revenue - prev_revenue) / prev_revenue, 1)       AS revenue_mom_pct,
       round(aov, 2)                                                   AS aov,
       round(100.0 * (aov - prev_aov) / prev_aov, 1)                   AS aov_mom_pct,
       CASE WHEN month_index >= 3 THEN round(orders_3m_avg, 0) END     AS orders_3m_avg,
       CASE WHEN month_index >= 3 THEN round(revenue_3m_avg, 0) END    AS revenue_3m_avg
FROM with_windows
ORDER BY purchase_month;

-- 2) Period comparison: Jan-Aug 2018 vs Jan-Aug 2017 --------------------------
WITH order_revenue AS (
    SELECT o.order_id, o.purchase_month, sum(oi.price) AS revenue
    FROM clean.orders AS o
    INNER JOIN clean.order_items AS oi ON oi.order_id = o.order_id
    WHERE o.is_delivered
      AND o.in_analysis_window
    GROUP BY o.order_id, o.purchase_month
),
periods AS (
    -- same eight calendar months in both years
    SELECT CASE WHEN purchase_month BETWEEN DATE '2017-01-01' AND DATE '2017-08-01' THEN 'Jan-Aug 2017'
                WHEN purchase_month BETWEEN DATE '2018-01-01' AND DATE '2018-08-01' THEN 'Jan-Aug 2018'
           END AS period,
           order_id, revenue
    FROM order_revenue
),
period_totals AS (
    -- one row per period
    SELECT period, count(*) AS orders, sum(revenue) AS revenue, avg(revenue) AS aov
    FROM periods
    WHERE period IS NOT NULL
    GROUP BY period
)
SELECT period, orders::numeric AS orders, round(revenue, 0) AS revenue, round(aov, 2) AS aov
FROM period_totals
UNION ALL
-- growth row: 2018 vs 2017, in %
SELECT 'YoY growth %',
       round(100.0 * (cur.orders  - prev.orders)  / prev.orders, 1),
       round(100.0 * (cur.revenue - prev.revenue) / prev.revenue, 1),
       round(100.0 * (cur.aov     - prev.aov)     / prev.aov, 1)
FROM period_totals AS cur
CROSS JOIN period_totals AS prev
WHERE cur.period = 'Jan-Aug 2018'
  AND prev.period = 'Jan-Aug 2017'
ORDER BY period;

-- 3) Totals for the whole analysis window -------------------------------------
WITH order_revenue AS (
    SELECT o.order_id, sum(oi.price) AS revenue
    FROM clean.orders AS o
    INNER JOIN clean.order_items AS oi ON oi.order_id = o.order_id
    WHERE o.is_delivered
      AND o.in_analysis_window
    GROUP BY o.order_id
)
SELECT count(*)                AS delivered_orders,
       round(sum(revenue), 0)  AS revenue,
       round(avg(revenue), 2)  AS aov
FROM order_revenue;
