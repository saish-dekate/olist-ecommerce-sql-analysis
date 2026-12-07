/* ============================================================================
   q05_repeat_customers.sql
   ----------------------------------------------------------------------------
   Business question : How many customers buy more than once - on the
                       platform overall and from the same seller? Which
                       sellers retain customers best and worst?
   Tables used       : clean.orders, clean.order_items
   SQL concepts      : CTEs, COUNT(DISTINCT), CASE bucketing, LEAD window
                       function (time to 2nd order), percentile_cont,
                       RANK, HAVING thresholds
   Customer key      : customer_unique_id (customer_id is unique per order
                       and would show a 0% repeat rate).
   Filters           : delivered orders only.
   ========================================================================== */

-- 1) Platform-level repeat purchase rate --------------------------------------
WITH customer_orders AS (
    -- one row per real customer with order count and distinct purchase days
    SELECT o.customer_unique_id,
           count(DISTINCT o.order_id)                AS orders,
           count(DISTINCT o.purchased_at::date)      AS purchase_days
    FROM clean.orders AS o
    WHERE o.is_delivered
    GROUP BY o.customer_unique_id
)
SELECT count(*)                                                          AS customers,
       count(*) FILTER (WHERE orders >= 2)                               AS repeat_customers,
       round(100.0 * count(*) FILTER (WHERE orders >= 2) / count(*), 2)  AS repeat_rate_pct,
       -- stricter: bought again on a different day (excludes same-day split checkouts)
       count(*) FILTER (WHERE purchase_days >= 2)                        AS repeat_customers_different_day,
       round(100.0 * count(*) FILTER (WHERE purchase_days >= 2) / count(*), 2) AS repeat_rate_different_day_pct,
       round(100.0 * sum(orders) FILTER (WHERE orders >= 2) / sum(orders), 2)  AS pct_orders_from_repeat_customers
FROM customer_orders;

-- 2) Distribution of orders per customer -------------------------------------
WITH customer_orders AS (
    SELECT customer_unique_id, count(DISTINCT order_id) AS orders
    FROM clean.orders
    WHERE is_delivered
    GROUP BY customer_unique_id
)
SELECT CASE WHEN orders >= 4 THEN '4+' ELSE orders::text END   AS orders_per_customer,
       count(*)                                               AS customers,
       round(100.0 * count(*) / sum(count(*)) OVER (), 2)     AS pct_of_customers
FROM customer_orders
GROUP BY CASE WHEN orders >= 4 THEN '4+' ELSE orders::text END
ORDER BY orders_per_customer;

-- 3) Time between first and second order (repeat customers) ------------------
WITH ordered AS (
    -- each customer's orders in time order, with the next order's date
    SELECT customer_unique_id,
           purchased_at,
           ROW_NUMBER() OVER (PARTITION BY customer_unique_id ORDER BY purchased_at, order_id) AS order_number,
           LEAD(purchased_at) OVER (PARTITION BY customer_unique_id ORDER BY purchased_at) AS next_purchased_at
    FROM clean.orders
    WHERE is_delivered
),
first_gap AS (
    -- days from first to second order
    SELECT next_purchased_at::date - purchased_at::date AS days_to_second_order
    FROM ordered
    WHERE order_number = 1
      AND next_purchased_at IS NOT NULL
)
SELECT count(*)                                                              AS repeat_customers,
       count(*) FILTER (WHERE days_to_second_order = 0)                      AS second_order_same_day,
       percentile_cont(0.5) WITHIN GROUP (ORDER BY days_to_second_order)     AS median_days_to_second_order,
       round(avg(days_to_second_order), 1)                                   AS avg_days_to_second_order,
       count(*) FILTER (WHERE days_to_second_order BETWEEN 1 AND 90)         AS second_order_within_1_90_days,
       count(*) FILTER (WHERE days_to_second_order > 90)                     AS second_order_after_90_days
FROM first_gap;

-- 4) Same-seller repeat rate: summary across sellers (>= 100 customers) ------
WITH seller_customer AS (
    -- one row per seller per customer, with the number of distinct orders
    SELECT oi.seller_id,
           o.customer_unique_id,
           count(DISTINCT o.order_id) AS orders
    FROM clean.order_items AS oi
    INNER JOIN clean.orders AS o ON o.order_id = oi.order_id
    WHERE o.is_delivered
    GROUP BY oi.seller_id, o.customer_unique_id
),
seller_retention AS (
    -- share of each seller's customers who came back to the SAME seller
    SELECT seller_id,
           count(*)                                AS customers,
           count(*) FILTER (WHERE orders >= 2)     AS repeat_customers,
           100.0 * count(*) FILTER (WHERE orders >= 2) / count(*) AS repeat_rate_pct
    FROM seller_customer
    GROUP BY seller_id
    HAVING count(*) >= 100
)
SELECT count(*)                                                        AS sellers_with_100plus_customers,
       round(100.0 * sum(repeat_customers) / sum(customers), 2)        AS pooled_same_seller_repeat_pct,
       round(percentile_cont(0.5) WITHIN GROUP (ORDER BY repeat_rate_pct)::numeric, 2) AS median_seller_repeat_pct,
       count(*) FILTER (WHERE repeat_customers = 0)                    AS sellers_with_zero_repeat,
       count(*) FILTER (WHERE repeat_rate_pct >= 5)                    AS sellers_with_5pct_plus_repeat
FROM seller_retention;

-- 5) Best 10 and worst 10 sellers by same-seller repeat rate ----------------
WITH seller_customer AS (
    SELECT oi.seller_id, o.customer_unique_id, count(DISTINCT o.order_id) AS orders
    FROM clean.order_items AS oi
    INNER JOIN clean.orders AS o ON o.order_id = oi.order_id
    WHERE o.is_delivered
    GROUP BY oi.seller_id, o.customer_unique_id
),
seller_category AS (
    -- each seller's main category by items sold
    SELECT oi.seller_id,
           mode() WITHIN GROUP (ORDER BY p.category) AS main_category
    FROM clean.order_items AS oi
    INNER JOIN clean.products AS p ON p.product_id = oi.product_id
    GROUP BY oi.seller_id
),
seller_retention AS (
    SELECT seller_id,
           count(*)                                AS customers,
           count(*) FILTER (WHERE orders >= 2)     AS repeat_customers,
           100.0 * count(*) FILTER (WHERE orders >= 2) / count(*) AS repeat_rate_pct
    FROM seller_customer
    GROUP BY seller_id
    HAVING count(*) >= 100
),
ranked AS (
    -- rank best-first and worst-first (ties on rate broken by size)
    SELECT sr.seller_id, sr.customers, sr.repeat_customers, sr.repeat_rate_pct,
           sc.main_category,
           ROW_NUMBER() OVER (ORDER BY repeat_rate_pct DESC, customers DESC, sr.seller_id) AS best_rank,
           ROW_NUMBER() OVER (ORDER BY repeat_rate_pct ASC,  customers DESC, sr.seller_id) AS worst_rank
    FROM seller_retention AS sr
    INNER JOIN seller_category AS sc ON sc.seller_id = sr.seller_id
)
SELECT CASE WHEN best_rank <= 10 THEN 'best' ELSE 'worst' END AS list,
       CASE WHEN best_rank <= 10 THEN best_rank ELSE worst_rank END AS rank_in_list,
       seller_id, main_category, customers, repeat_customers,
       round(repeat_rate_pct, 2) AS repeat_rate_pct
FROM ranked
WHERE best_rank <= 10 OR worst_rank <= 10
ORDER BY list, rank_in_list;
