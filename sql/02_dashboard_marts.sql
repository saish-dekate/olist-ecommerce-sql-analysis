/* ============================================================================
   02_dashboard_marts.sql  -  Dashboard marts (schema "mart")
   ----------------------------------------------------------------------------
   Business question : Which clean, pre-aggregated datasets does the Power BI
                       dashboard need (see docs/dashboard_spec.md)?
   Tables used       : clean.orders, clean.order_items, clean.products,
                       clean.sellers, clean.order_payments,
                       clean.payment_lines, clean.order_reviews
   SQL concepts      : views, CTEs, window functions (ROW_NUMBER, LAG,
                       AVG OVER rolling window, NTILE, RANK, SUM OVER),
                       FILTER aggregates, generate_series, CASE banding
   Rules             : same definitions as the analysis files - delivered
                       orders, revenue = item price, analysis window
                       2017-01 .. 2018-08 for time series, latest review per
                       order, sellers ranked only with >= 50 orders.
   Exported to       : exports/<view_name>.csv by scripts/export_marts.py
   Re-runnable       : drops and rebuilds schema "mart".
   ========================================================================== */

DROP SCHEMA IF EXISTS mart CASCADE;
CREATE SCHEMA mart;

-- ---------------------------------------------------------------------------
-- orders_fact: one row per delivered order - the main table for slicers
-- (month, state, region, category, payment type) and KPI cards.
-- ---------------------------------------------------------------------------
CREATE VIEW mart.orders_fact AS
WITH item_totals AS (
    -- item revenue, freight, item and seller counts per order
    SELECT oi.order_id,
           count(*)                     AS items,
           count(DISTINCT oi.seller_id) AS sellers,
           sum(oi.price)                AS revenue,
           sum(oi.freight_value)        AS freight
    FROM clean.order_items AS oi
    GROUP BY oi.order_id
),
order_main_category AS (
    -- the category with the highest item revenue in each order
    SELECT order_id, category
    FROM (
        SELECT oi.order_id,
               p.category,
               ROW_NUMBER() OVER (PARTITION BY oi.order_id
                                  ORDER BY sum(oi.price) DESC, p.category) AS category_rank
        FROM clean.order_items AS oi
        INNER JOIN clean.products AS p ON p.product_id = oi.product_id
        GROUP BY oi.order_id, p.category
    ) AS ranked
    WHERE category_rank = 1
)
SELECT o.order_id,
       o.purchased_at::date             AS purchase_date,
       o.purchase_month,
       o.in_analysis_window,
       o.customer_unique_id,
       o.customer_state,
       o.customer_region,
       mc.category                      AS main_category,
       it.items,
       it.sellers,
       it.revenue,
       it.freight,
       it.revenue + it.freight          AS order_value,
       op.payment_total,
       op.primary_payment_type,
       op.credit_card_installments,
       o.delivery_days,
       o.estimated_vs_actual_days,
       o.is_late,
       o.delay_bucket,
       o.delay_bucket_order,
       r.review_score
FROM clean.orders AS o
INNER JOIN item_totals AS it          ON it.order_id = o.order_id
INNER JOIN order_main_category AS mc  ON mc.order_id = o.order_id
LEFT JOIN clean.order_payments AS op  ON op.order_id = o.order_id
LEFT JOIN clean.order_reviews AS r    ON r.order_id = o.order_id
WHERE o.is_delivered;

-- ---------------------------------------------------------------------------
-- monthly_kpis: one row per month in the analysis window
-- ---------------------------------------------------------------------------
CREATE VIEW mart.monthly_kpis AS
WITH first_purchase AS (
    -- month of each customer's first delivered order (all history)
    SELECT customer_unique_id, min(purchase_month) AS first_month
    FROM mart.orders_fact
    GROUP BY customer_unique_id
),
monthly AS (
    -- core monthly aggregates
    SELECT f.purchase_month,
           count(*)                                       AS orders,
           sum(f.revenue)                                 AS revenue,
           avg(f.revenue)                                 AS aov,
           100.0 * count(*) FILTER (WHERE f.is_late) / count(*) AS late_rate_pct,
           avg(f.review_score)                            AS avg_review_score,
           count(DISTINCT f.customer_unique_id)           AS active_customers
    FROM mart.orders_fact AS f
    WHERE f.in_analysis_window
    GROUP BY f.purchase_month
),
new_customers AS (
    SELECT first_month AS purchase_month, count(*) AS new_customers
    FROM first_purchase
    GROUP BY first_month
)
SELECT m.purchase_month,
       m.orders,
       round(m.revenue, 2)                                   AS revenue,
       round(m.aov, 2)                                       AS aov,
       round(m.late_rate_pct, 2)                             AS late_rate_pct,
       round(m.avg_review_score, 2)                          AS avg_review_score,
       m.active_customers,
       nc.new_customers,
       round(100.0 * (m.orders - LAG(m.orders) OVER w) / LAG(m.orders) OVER w, 1)     AS orders_mom_pct,
       round(100.0 * (m.revenue - LAG(m.revenue) OVER w) / LAG(m.revenue) OVER w, 1)  AS revenue_mom_pct,
       CASE WHEN ROW_NUMBER() OVER w >= 3
            THEN round(AVG(m.orders) OVER (w ROWS BETWEEN 2 PRECEDING AND CURRENT ROW), 0) END  AS orders_3m_avg,
       CASE WHEN ROW_NUMBER() OVER w >= 3
            THEN round(AVG(m.revenue) OVER (w ROWS BETWEEN 2 PRECEDING AND CURRENT ROW), 0) END AS revenue_3m_avg
FROM monthly AS m
LEFT JOIN new_customers AS nc ON nc.purchase_month = m.purchase_month
WINDOW w AS (ORDER BY m.purchase_month);

-- ---------------------------------------------------------------------------
-- state_kpis: one row per customer state (all delivered orders)
-- ---------------------------------------------------------------------------
CREATE VIEW mart.state_kpis AS
SELECT f.customer_state,
       f.customer_region,
       count(*)                                                    AS orders,
       round(sum(f.revenue), 2)                                    AS revenue,
       round(100.0 * count(*) FILTER (WHERE f.is_late) / count(*), 2) AS late_rate_pct,
       round(avg(f.delivery_days), 1)                              AS avg_delivery_days,
       round(avg(f.review_score), 2)                               AS avg_review_score,
       round(100.0 * sum(f.freight) / sum(f.revenue), 2)           AS freight_pct_of_price
FROM mart.orders_fact AS f
GROUP BY f.customer_state, f.customer_region;

-- ---------------------------------------------------------------------------
-- category_kpis: one row per category. Revenue / items / freight are
-- item-level; orders / late rate / review use each order's main category.
-- ---------------------------------------------------------------------------
CREATE VIEW mart.category_kpis AS
WITH item_level AS (
    SELECT p.category,
           count(*)               AS items,
           sum(oi.price)          AS revenue,
           sum(oi.freight_value)  AS freight
    FROM clean.order_items AS oi
    INNER JOIN clean.orders   AS o ON o.order_id = oi.order_id
    INNER JOIN clean.products AS p ON p.product_id = oi.product_id
    WHERE o.is_delivered
    GROUP BY p.category
),
order_level AS (
    SELECT main_category AS category,
           count(*)                                              AS orders_as_main_category,
           100.0 * count(*) FILTER (WHERE is_late) / count(*)    AS late_rate_pct,
           avg(review_score)                                     AS avg_review_score
    FROM mart.orders_fact
    GROUP BY main_category
)
SELECT il.category,
       RANK() OVER (ORDER BY il.revenue DESC)                     AS revenue_rank,
       il.items,
       ol.orders_as_main_category,
       round(il.revenue, 2)                                       AS revenue,
       round(100.0 * il.revenue / sum(il.revenue) OVER (), 2)     AS revenue_share_pct,
       round(il.revenue / il.items, 2)                            AS avg_item_price,
       round(100.0 * il.freight / il.revenue, 2)                  AS freight_pct_of_price,
       round(ol.late_rate_pct, 2)                                 AS late_rate_pct,
       round(ol.avg_review_score, 2)                              AS avg_review_score
FROM item_level AS il
LEFT JOIN order_level AS ol ON ol.category = il.category;

-- ---------------------------------------------------------------------------
-- seller_scorecard: one row per seller with experience metrics and flags
-- ---------------------------------------------------------------------------
CREATE VIEW mart.seller_scorecard AS
WITH seller_orders AS (
    -- one row per (seller, order)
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
),
qualified_quartiles AS (
    -- quartiles only among sellers with >= 50 orders (1 = best revenue / worst score / worst late rate)
    SELECT seller_id,
           NTILE(4) OVER (ORDER BY revenue DESC, seller_id)                 AS revenue_quartile,
           NTILE(4) OVER (ORDER BY avg_review_score ASC, seller_id)         AS low_score_quartile,
           NTILE(4) OVER (ORDER BY 1.0 * late_orders / NULLIF(delivered_orders, 0) DESC NULLS LAST, seller_id) AS high_late_quartile
    FROM seller_stats
    WHERE orders >= 50
)
SELECT s.seller_id,
       sl.state                                                   AS seller_state,
       sl.region                                                  AS seller_region,
       s.orders,
       s.delivered_orders,
       round(s.revenue, 2)                                        AS revenue,
       RANK() OVER (ORDER BY s.revenue DESC)                      AS revenue_rank,
       round(100.0 * s.late_orders / NULLIF(s.delivered_orders, 0), 2) AS late_rate_pct,
       round(100.0 * s.canceled_orders / s.orders, 2)             AS cancel_rate_pct,
       round(s.avg_review_score, 2)                               AS avg_review_score,
       (s.orders >= 50)                                           AS is_qualified,
       q.revenue_quartile,
       COALESCE(q.revenue_quartile = 1
                AND (q.low_score_quartile = 1 OR q.high_late_quartile = 1), false) AS is_flagged
FROM seller_stats AS s
INNER JOIN clean.sellers AS sl         ON sl.seller_id = s.seller_id
LEFT JOIN qualified_quartiles AS q     ON q.seller_id = s.seller_id;

-- ---------------------------------------------------------------------------
-- delay_review: review outcome by delivery-delay bucket
-- ---------------------------------------------------------------------------
CREATE VIEW mart.delay_review AS
SELECT f.delay_bucket_order,
       f.delay_bucket,
       count(*)                                                          AS orders,
       round(avg(f.review_score), 2)                                     AS avg_review_score,
       round(100.0 * count(*) FILTER (WHERE f.review_score <= 2) / count(*), 2) AS pct_1_2_star
FROM mart.orders_fact AS f
WHERE f.review_score IS NOT NULL
GROUP BY f.delay_bucket_order, f.delay_bucket;

-- ---------------------------------------------------------------------------
-- cohort_retention: long format (cohort x month_number) for a heatmap.
-- Only observable cells (cohort month + N <= 2018-08) are included.
-- ---------------------------------------------------------------------------
CREATE VIEW mart.cohort_retention AS
WITH customer_months AS (
    SELECT DISTINCT customer_unique_id, purchase_month
    FROM mart.orders_fact
),
first_purchase AS (
    SELECT customer_unique_id, min(purchase_month) AS cohort_month
    FROM customer_months
    GROUP BY customer_unique_id
),
cohorts AS (
    SELECT cohort_month, count(*) AS cohort_size
    FROM first_purchase
    WHERE cohort_month BETWEEN DATE '2017-01-01' AND DATE '2018-08-01'
    GROUP BY cohort_month
),
grid AS (
    -- every observable (cohort, month_number) cell, months 0-6
    SELECT c.cohort_month, c.cohort_size, n.month_number
    FROM cohorts AS c
    CROSS JOIN generate_series(0, 6) AS n (month_number)
    WHERE (c.cohort_month + make_interval(months => n.month_number))::date <= DATE '2018-08-01'
),
active AS (
    SELECT fp.cohort_month,
           (extract(year  FROM age(cm.purchase_month, fp.cohort_month)) * 12
          + extract(month FROM age(cm.purchase_month, fp.cohort_month)))::int AS month_number,
           count(DISTINCT fp.customer_unique_id) AS active_customers
    FROM first_purchase AS fp
    INNER JOIN customer_months AS cm ON cm.customer_unique_id = fp.customer_unique_id
    GROUP BY 1, 2
)
SELECT g.cohort_month,
       g.month_number,
       g.cohort_size,
       COALESCE(a.active_customers, 0)                                   AS active_customers,
       round(100.0 * COALESCE(a.active_customers, 0) / g.cohort_size, 2) AS retention_pct
FROM grid AS g
LEFT JOIN active AS a
       ON a.cohort_month = g.cohort_month
      AND a.month_number = g.month_number;

-- ---------------------------------------------------------------------------
-- rfm_segments: segment sizes and revenue share (same rules as q09)
-- ---------------------------------------------------------------------------
CREATE VIEW mart.rfm_segments AS
WITH customer_rfm AS (
    SELECT customer_unique_id,
           (SELECT max(purchase_date) + 1 FROM mart.orders_fact) - max(purchase_date) AS recency_days,
           count(*)      AS frequency,
           sum(revenue)  AS monetary
    FROM mart.orders_fact
    GROUP BY customer_unique_id
),
scored AS (
    SELECT c.customer_unique_id, c.recency_days, c.frequency, c.monetary,
           NTILE(5) OVER (ORDER BY recency_days DESC, customer_unique_id) AS r_score,
           NTILE(5) OVER (ORDER BY monetary ASC, customer_unique_id)      AS m_score
    FROM customer_rfm AS c
),
segmented AS (
    SELECT s.customer_unique_id, s.recency_days, s.frequency, s.monetary,
           CASE WHEN frequency >= 2 AND r_score >= 4 THEN 'Champions'
                WHEN frequency >= 2                  THEN 'Loyal, lapsing'
                WHEN r_score >= 4 AND m_score >= 4   THEN 'New high value'
                WHEN r_score >= 4                    THEN 'New low value'
                WHEN r_score = 3                     THEN 'Cooling'
                WHEN m_score >= 4                    THEN 'At risk high value'
                ELSE                                      'Lost low value' END AS segment,
           CASE WHEN frequency >= 2 AND r_score >= 4 THEN 1
                WHEN frequency >= 2                  THEN 2
                WHEN r_score >= 4 AND m_score >= 4   THEN 3
                WHEN r_score >= 4                    THEN 4
                WHEN r_score = 3                     THEN 5
                WHEN m_score >= 4                    THEN 6
                ELSE                                      7 END AS segment_order
    FROM scored AS s
)
SELECT segment_order,
       segment,
       count(*)                                                     AS customers,
       round(100.0 * count(*) / sum(count(*)) OVER (), 2)           AS pct_customers,
       round(sum(monetary), 2)                                      AS revenue,
       round(100.0 * sum(monetary) / sum(sum(monetary)) OVER (), 2) AS pct_revenue,
       round(avg(monetary), 2)                                      AS avg_revenue_per_customer,
       round(avg(recency_days), 0)                                  AS avg_recency_days
FROM segmented
GROUP BY segment_order, segment;

-- ---------------------------------------------------------------------------
-- payment_mix: payment method shares (delivered orders)
-- ---------------------------------------------------------------------------
CREATE VIEW mart.payment_mix AS
WITH delivered_lines AS (
    SELECT pl.order_id, pl.payment_type, pl.payment_value
    FROM clean.payment_lines AS pl
    INNER JOIN clean.orders AS o ON o.order_id = pl.order_id
    WHERE o.is_delivered
)
SELECT payment_type,
       count(DISTINCT order_id)                                        AS orders_using_type,
       count(*)                                                        AS payment_lines,
       round(sum(payment_value), 2)                                    AS payment_value,
       round(100.0 * sum(payment_value) / sum(sum(payment_value)) OVER (), 2) AS pct_of_value
FROM delivered_lines
GROUP BY payment_type;

-- ---------------------------------------------------------------------------
-- installment_bands: credit-card-only orders by installment band
-- ---------------------------------------------------------------------------
CREATE VIEW mart.installment_bands AS
WITH card_orders AS (
    SELECT op.credit_card_installments AS installments, op.payment_total
    FROM clean.order_payments AS op
    INNER JOIN clean.orders AS o ON o.order_id = op.order_id
    WHERE o.is_delivered
      AND op.payment_types = 'credit_card'
)
SELECT CASE WHEN installments = 1 THEN 1 WHEN installments <= 3 THEN 2
            WHEN installments <= 6 THEN 3 WHEN installments <= 9 THEN 4 ELSE 5 END  AS band_order,
       CASE WHEN installments = 1 THEN '1 (single payment)' WHEN installments <= 3 THEN '2-3'
            WHEN installments <= 6 THEN '4-6' WHEN installments <= 9 THEN '7-9' ELSE '10+' END AS installment_band,
       count(*)                                                 AS orders,
       round(100.0 * count(*) / sum(count(*)) OVER (), 2)       AS pct_of_card_orders,
       round(avg(payment_total), 2)                             AS avg_order_value
FROM card_orders
GROUP BY 1, 2;
