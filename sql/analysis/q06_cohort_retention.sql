/* ============================================================================
   q06_cohort_retention.sql
   ----------------------------------------------------------------------------
   Business question : Of the customers who first bought in a given month,
                       what share bought again 1, 2, ... 6 months later?
   Tables used       : clean.orders
   SQL concepts      : CTEs, MIN() for first purchase, date arithmetic
                       (age -> month offsets), COUNT(DISTINCT) with FILTER
                       to pivot a cohort table, CASE to blank out months that
                       cannot be observed yet, weighted averages
   Customer key      : customer_unique_id.
   Filters           : delivered orders. Cohorts and activity limited to the
                       analysis window 2017-01 .. 2018-08 (excludes 2016 and
                       Sep/Oct 2018). First purchase is computed over ALL
                       delivered orders, so a customer who first bought in
                       2016 is not counted as a new 2017 customer.
   Censoring         : a cell is NULL when cohort month + N is after 2018-08
                       (not observable yet), not 0.
   ========================================================================== */

-- 1) Cohort retention table (% of cohort active in month N) -----------------
WITH customer_months AS (
    -- distinct months in which each customer had a delivered order
    SELECT DISTINCT customer_unique_id, purchase_month
    FROM clean.orders
    WHERE is_delivered
),
first_purchase AS (
    -- cohort = month of the customer's first delivered order (all history)
    SELECT customer_unique_id, min(purchase_month) AS cohort_month
    FROM customer_months
    GROUP BY customer_unique_id
),
activity AS (
    -- months since first purchase for every active month in the window
    SELECT fp.customer_unique_id,
           fp.cohort_month,
           (extract(year  FROM age(cm.purchase_month, fp.cohort_month)) * 12
          + extract(month FROM age(cm.purchase_month, fp.cohort_month)))::int AS month_number
    FROM first_purchase AS fp
    INNER JOIN customer_months AS cm
            ON cm.customer_unique_id = fp.customer_unique_id
    WHERE fp.cohort_month BETWEEN DATE '2017-01-01' AND DATE '2018-08-01'
      AND cm.purchase_month <= DATE '2018-08-01'
),
cohort_counts AS (
    -- cohort size and active customers in months 1-6
    SELECT cohort_month,
           count(DISTINCT customer_unique_id) FILTER (WHERE month_number = 0) AS cohort_size,
           count(DISTINCT customer_unique_id) FILTER (WHERE month_number = 1) AS m1,
           count(DISTINCT customer_unique_id) FILTER (WHERE month_number = 2) AS m2,
           count(DISTINCT customer_unique_id) FILTER (WHERE month_number = 3) AS m3,
           count(DISTINCT customer_unique_id) FILTER (WHERE month_number = 4) AS m4,
           count(DISTINCT customer_unique_id) FILTER (WHERE month_number = 5) AS m5,
           count(DISTINCT customer_unique_id) FILTER (WHERE month_number = 6) AS m6
    FROM activity
    GROUP BY cohort_month
)
SELECT to_char(cohort_month, 'YYYY-MM') AS cohort,
       cohort_size,
       CASE WHEN cohort_month + INTERVAL '1 month' <= DATE '2018-08-01' THEN round(100.0 * m1 / cohort_size, 2) END AS m1_pct,
       CASE WHEN cohort_month + INTERVAL '2 month' <= DATE '2018-08-01' THEN round(100.0 * m2 / cohort_size, 2) END AS m2_pct,
       CASE WHEN cohort_month + INTERVAL '3 month' <= DATE '2018-08-01' THEN round(100.0 * m3 / cohort_size, 2) END AS m3_pct,
       CASE WHEN cohort_month + INTERVAL '4 month' <= DATE '2018-08-01' THEN round(100.0 * m4 / cohort_size, 2) END AS m4_pct,
       CASE WHEN cohort_month + INTERVAL '5 month' <= DATE '2018-08-01' THEN round(100.0 * m5 / cohort_size, 2) END AS m5_pct,
       CASE WHEN cohort_month + INTERVAL '6 month' <= DATE '2018-08-01' THEN round(100.0 * m6 / cohort_size, 2) END AS m6_pct
FROM cohort_counts
ORDER BY cohort_month;

-- 2) Weighted average retention by month number (observable cohorts only) --
WITH customer_months AS (
    SELECT DISTINCT customer_unique_id, purchase_month
    FROM clean.orders
    WHERE is_delivered
),
first_purchase AS (
    SELECT customer_unique_id, min(purchase_month) AS cohort_month
    FROM customer_months
    GROUP BY customer_unique_id
),
cohort_size AS (
    SELECT cohort_month, count(*) AS customers
    FROM first_purchase
    WHERE cohort_month BETWEEN DATE '2017-01-01' AND DATE '2018-08-01'
    GROUP BY cohort_month
),
month_numbers AS (
    SELECT generate_series(1, 6) AS month_number
),
retained AS (
    -- customers of each cohort active exactly N months after their first month
    SELECT fp.cohort_month, mn.month_number, count(DISTINCT fp.customer_unique_id) AS active
    FROM first_purchase AS fp
    INNER JOIN customer_months AS cm ON cm.customer_unique_id = fp.customer_unique_id
    INNER JOIN month_numbers AS mn
            ON cm.purchase_month = (fp.cohort_month + make_interval(months => mn.month_number))::date
    GROUP BY fp.cohort_month, mn.month_number
)
SELECT mn.month_number,
       count(*)                                                AS observable_cohorts,
       sum(cs.customers)                                       AS customers_in_observable_cohorts,
       sum(COALESCE(r.active, 0))                              AS active_customers,
       round(100.0 * sum(COALESCE(r.active, 0)) / sum(cs.customers), 2) AS weighted_retention_pct
FROM month_numbers AS mn
CROSS JOIN cohort_size AS cs
LEFT JOIN retained AS r
       ON r.cohort_month = cs.cohort_month
      AND r.month_number = mn.month_number
WHERE (cs.cohort_month + make_interval(months => mn.month_number))::date <= DATE '2018-08-01'
GROUP BY mn.month_number
ORDER BY mn.month_number;
