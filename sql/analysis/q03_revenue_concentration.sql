/* ============================================================================
   q03_revenue_concentration.sql
   ----------------------------------------------------------------------------
   Business question : Which categories drive revenue, and how concentrated
                       is revenue among sellers (what share comes from the
                       top 20% of sellers)?
   Tables used       : clean.orders, clean.order_items, clean.products
   SQL concepts      : CTEs, window functions (RANK, ROW_NUMBER, NTILE,
                       running SUM OVER ORDER BY, COUNT OVER ()), FILTER
   Filters           : delivered orders only.
   Definition        : revenue = item price (excludes freight).
   ========================================================================== */

-- 1) Revenue by category with share and cumulative share (top 15) ------------
WITH category_revenue AS (
    -- item-level revenue of delivered orders, rolled up to category
    SELECT p.category,
           count(DISTINCT oi.order_id) AS orders,
           sum(oi.price)               AS revenue
    FROM clean.order_items AS oi
    INNER JOIN clean.orders   AS o ON o.order_id = oi.order_id
    INNER JOIN clean.products AS p ON p.product_id = oi.product_id
    WHERE o.is_delivered
    GROUP BY p.category
),
ranked AS (
    -- rank categories and compute running share of total revenue
    SELECT category,
           orders,
           revenue,
           RANK() OVER (ORDER BY revenue DESC)                             AS revenue_rank,
           100.0 * revenue / sum(revenue) OVER ()                          AS revenue_share_pct,
           100.0 * sum(revenue) OVER (ORDER BY revenue DESC, category
                                      ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW)
                 / sum(revenue) OVER ()                                    AS cumulative_share_pct
    FROM category_revenue
)
SELECT revenue_rank,
       category,
       orders,
       round(revenue, 0)                AS revenue,
       round(revenue / orders, 2)       AS revenue_per_order,
       round(revenue_share_pct, 2)      AS revenue_share_pct,
       round(cumulative_share_pct, 2)   AS cumulative_share_pct
FROM ranked
WHERE revenue_rank <= 15
ORDER BY revenue_rank;

-- 2) Category concentration summary --------------------------------------------
WITH category_revenue AS (
    SELECT p.category, sum(oi.price) AS revenue
    FROM clean.order_items AS oi
    INNER JOIN clean.orders   AS o ON o.order_id = oi.order_id
    INNER JOIN clean.products AS p ON p.product_id = oi.product_id
    WHERE o.is_delivered
    GROUP BY p.category
),
cumulative AS (
    -- running share, largest category first
    SELECT category,
           100.0 * sum(revenue) OVER (ORDER BY revenue DESC, category
                                      ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW)
                 / sum(revenue) OVER () AS cumulative_share_pct
    FROM category_revenue
)
SELECT count(*)                                           AS categories,
       count(*) FILTER (WHERE cumulative_share_pct < 50) + 1 AS categories_for_50pct_revenue,
       count(*) FILTER (WHERE cumulative_share_pct < 80) + 1 AS categories_for_80pct_revenue
FROM cumulative;

-- 3) Seller Pareto: share of revenue from the top 20% of sellers ----------------
WITH seller_revenue AS (
    -- one row per seller with delivered revenue
    SELECT oi.seller_id, sum(oi.price) AS revenue
    FROM clean.order_items AS oi
    INNER JOIN clean.orders AS o ON o.order_id = oi.order_id
    WHERE o.is_delivered
    GROUP BY oi.seller_id
),
ranked AS (
    -- position of each seller (1 = highest revenue) and running share
    SELECT seller_id,
           revenue,
           ROW_NUMBER() OVER (ORDER BY revenue DESC, seller_id)  AS seller_rank,
           COUNT(*)     OVER ()                       AS seller_count,
           100.0 * sum(revenue) OVER (ORDER BY revenue DESC, seller_id
                                      ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW)
                 / sum(revenue) OVER ()                AS cumulative_share_pct
    FROM seller_revenue
)
SELECT max(seller_count)                                                     AS sellers,
       count(*) FILTER (WHERE seller_rank <= ceil(0.20 * seller_count))      AS top_20pct_sellers,
       round(100.0 * sum(revenue) FILTER (WHERE seller_rank <= ceil(0.01 * seller_count)) / sum(revenue), 2) AS top_1pct_share,
       round(100.0 * sum(revenue) FILTER (WHERE seller_rank <= ceil(0.10 * seller_count)) / sum(revenue), 2) AS top_10pct_share,
       round(100.0 * sum(revenue) FILTER (WHERE seller_rank <= ceil(0.20 * seller_count)) / sum(revenue), 2) AS top_20pct_share,
       round(100.0 * sum(revenue) FILTER (WHERE seller_rank >  ceil(0.50 * seller_count)) / sum(revenue), 2) AS bottom_50pct_share,
       count(*) FILTER (WHERE cumulative_share_pct < 80) + 1                 AS sellers_for_80pct_revenue,
       round(100.0 * (count(*) FILTER (WHERE cumulative_share_pct < 80) + 1) / max(seller_count), 2) AS pct_sellers_for_80pct_revenue
FROM ranked;

-- 4) Revenue by seller decile (NTILE) ---------------------------------------------
WITH seller_revenue AS (
    SELECT oi.seller_id, sum(oi.price) AS revenue
    FROM clean.order_items AS oi
    INNER JOIN clean.orders AS o ON o.order_id = oi.order_id
    WHERE o.is_delivered
    GROUP BY oi.seller_id
),
deciles AS (
    -- decile 1 = top 10% of sellers by revenue
    SELECT seller_id, revenue, NTILE(10) OVER (ORDER BY revenue DESC, seller_id) AS revenue_decile
    FROM seller_revenue
)
SELECT revenue_decile,
       count(*)                                                    AS sellers,
       round(sum(revenue), 0)                                      AS revenue,
       round(100.0 * sum(revenue) / sum(sum(revenue)) OVER (), 2)  AS revenue_share_pct,
       round(100.0 * sum(sum(revenue)) OVER (ORDER BY revenue_decile)
             / sum(sum(revenue)) OVER (), 2)                       AS cumulative_share_pct,
       round(min(revenue), 0)                                      AS min_seller_revenue,
       round(max(revenue), 0)                                      AS max_seller_revenue
FROM deciles
GROUP BY revenue_decile
ORDER BY revenue_decile;
