/* ============================================================================
   q09_rfm_segmentation.sql
   ----------------------------------------------------------------------------
   Business question : Which customer groups matter most, based on how
                       recently they bought (R), how often (F) and how much
                       they spent (M)? How big is each segment and what
                       share of revenue does it hold?
   Tables used       : clean.orders, clean.order_items
   SQL concepts      : CTEs, NTILE(5) window scoring, CASE segmentation,
                       scalar subquery for the reference date, shares with
                       SUM OVER ()
   Customer key      : customer_unique_id. Filters: delivered orders.
   Reference date    : day after the last delivered purchase in the data.
   Scoring           :
     - R score = NTILE(5) over recency (5 = most recent).
     - M score = NTILE(5) over revenue (5 = highest spend).
     - F is NOT scored with NTILE: about 97% of customers have exactly one
       order, so NTILE would split identical values arbitrarily. Frequency
       is used directly as "one-time" vs "repeat" (2+ orders).
   Revenue           : item price (excludes freight).
   ========================================================================== */

-- 1) Segment sizes and revenue share -------------------------------------------
WITH order_revenue AS (
    -- revenue per delivered order
    SELECT o.order_id, o.customer_unique_id, o.purchased_at, sum(oi.price) AS revenue
    FROM clean.orders AS o
    INNER JOIN clean.order_items AS oi ON oi.order_id = o.order_id
    WHERE o.is_delivered
    GROUP BY o.order_id, o.customer_unique_id, o.purchased_at
),
customer_rfm AS (
    -- raw R, F, M values per customer
    SELECT customer_unique_id,
           (SELECT max(purchased_at)::date + 1 FROM order_revenue)
             - max(purchased_at)::date          AS recency_days,
           count(*)                             AS frequency,
           sum(revenue)                         AS monetary
    FROM order_revenue
    GROUP BY customer_unique_id
),
scored AS (
    -- quintile scores for recency and monetary value
    SELECT c.customer_unique_id, c.recency_days, c.frequency, c.monetary,
           NTILE(5) OVER (ORDER BY recency_days DESC, customer_unique_id) AS r_score,
           NTILE(5) OVER (ORDER BY monetary ASC, customer_unique_id)      AS m_score
    FROM customer_rfm AS c
),
segmented AS (
    -- business segments from R score, M score and repeat status
    SELECT s.customer_unique_id, s.recency_days, s.frequency, s.monetary, s.r_score, s.m_score,
           CASE WHEN frequency >= 2 AND r_score >= 4 THEN '1 Champions (repeat, recent)'
                WHEN frequency >= 2                  THEN '2 Loyal, lapsing (repeat, not recent)'
                WHEN r_score >= 4 AND m_score >= 4   THEN '3 New high value (one-time, recent, high spend)'
                WHEN r_score >= 4                    THEN '4 New low value (one-time, recent)'
                WHEN r_score = 3                     THEN '5 Cooling (one-time, mid recency)'
                WHEN m_score >= 4                    THEN '6 At risk high value (one-time, old, high spend)'
                ELSE                                      '7 Lost low value (one-time, old, low spend)'
           END AS segment
    FROM scored AS s
)
SELECT segment,
       count(*)                                                AS customers,
       round(100.0 * count(*) / sum(count(*)) OVER (), 2)      AS pct_customers,
       round(sum(monetary), 0)                                 AS revenue,
       round(100.0 * sum(monetary) / sum(sum(monetary)) OVER (), 2) AS pct_revenue,
       round(avg(monetary), 2)                                 AS avg_revenue_per_customer,
       round(avg(frequency), 2)                                AS avg_orders,
       round(avg(recency_days), 0)                             AS avg_recency_days
FROM segmented
GROUP BY segment
ORDER BY segment;

-- 2) Score boundaries produced by NTILE (for transparency) -------------------
WITH order_revenue AS (
    SELECT o.order_id, o.customer_unique_id, o.purchased_at, sum(oi.price) AS revenue
    FROM clean.orders AS o
    INNER JOIN clean.order_items AS oi ON oi.order_id = o.order_id
    WHERE o.is_delivered
    GROUP BY o.order_id, o.customer_unique_id, o.purchased_at
),
customer_rfm AS (
    SELECT customer_unique_id,
           (SELECT max(purchased_at)::date + 1 FROM order_revenue)
             - max(purchased_at)::date AS recency_days,
           sum(revenue)                AS monetary
    FROM order_revenue
    GROUP BY customer_unique_id
),
scored AS (
    SELECT c.customer_unique_id, c.recency_days, c.monetary,
           NTILE(5) OVER (ORDER BY recency_days DESC, customer_unique_id) AS r_score,
           NTILE(5) OVER (ORDER BY monetary ASC, customer_unique_id)      AS m_score
    FROM customer_rfm AS c
),
r_bounds AS (
    SELECT r_score AS score, min(recency_days) AS r_min_days, max(recency_days) AS r_max_days
    FROM scored GROUP BY r_score
),
m_bounds AS (
    SELECT m_score AS score, min(monetary) AS m_min_revenue, max(monetary) AS m_max_revenue
    FROM scored GROUP BY m_score
)
SELECT r.score, r.r_min_days, r.r_max_days,
       round(m.m_min_revenue, 2) AS m_min_revenue,
       round(m.m_max_revenue, 2) AS m_max_revenue
FROM r_bounds AS r
INNER JOIN m_bounds AS m ON m.score = r.score
ORDER BY r.score;
