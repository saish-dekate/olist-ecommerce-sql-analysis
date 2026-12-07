/* ============================================================================
   q08_payments.sql
   ----------------------------------------------------------------------------
   Business question : How do customers pay (method mix), how common are
                       installments, and how does installment use relate to
                       order value?
   Tables used       : clean.payment_lines, clean.order_payments,
                       clean.orders
   SQL concepts      : CTEs, aggregation at two grains (payment line vs
                       order), window SUM OVER () for shares, CASE banding,
                       percentile_cont, corr()
   Filters           : delivered orders only.
   Note              : payment_value includes freight and any installment
                       interest, so it is "amount paid", not item revenue.
   ========================================================================== */

-- 1) Payment method mix: share of orders, payment lines and value -----------
WITH delivered_lines AS (
    -- payment lines of delivered orders
    SELECT pl.order_id, pl.payment_type, pl.payment_value
    FROM clean.payment_lines AS pl
    INNER JOIN clean.orders AS o ON o.order_id = pl.order_id
    WHERE o.is_delivered
),
by_type AS (
    SELECT payment_type,
           count(DISTINCT order_id) AS orders_using_type,
           count(*)                 AS payment_lines,
           sum(payment_value)       AS payment_value
    FROM delivered_lines
    GROUP BY payment_type
)
SELECT payment_type,
       orders_using_type,
       round(100.0 * orders_using_type / (SELECT count(DISTINCT order_id) FROM delivered_lines), 2) AS pct_of_orders_using,
       payment_lines,
       round(100.0 * payment_lines / sum(payment_lines) OVER (), 2)  AS pct_of_lines,
       round(payment_value, 0)                                        AS payment_value,
       round(100.0 * payment_value / sum(payment_value) OVER (), 2)  AS pct_of_value
FROM by_type
ORDER BY payment_value DESC;

-- 2) Order-level payment behaviour ---------------------------------------------
SELECT count(*)                                                        AS delivered_orders_with_payment,
       count(*) FILTER (WHERE op.payment_type_count > 1)               AS orders_mixed_methods,
       round(100.0 * count(*) FILTER (WHERE op.payment_type_count > 1) / count(*), 2) AS pct_mixed_methods,
       count(*) FILTER (WHERE op.uses_voucher)                         AS orders_with_voucher,
       round(100.0 * count(*) FILTER (WHERE op.uses_voucher) / count(*), 2) AS pct_with_voucher,
       count(*) FILTER (WHERE op.credit_card_installments > 1)         AS orders_paid_in_installments,
       round(100.0 * count(*) FILTER (WHERE op.credit_card_installments > 1)
             / count(*) FILTER (WHERE op.credit_card_installments IS NOT NULL), 2) AS pct_of_card_orders_in_installments
FROM clean.order_payments AS op
INNER JOIN clean.orders AS o ON o.order_id = op.order_id
WHERE o.is_delivered;

-- 3) Credit-card installments: distribution and value per installment band -----
WITH card_orders AS (
    -- orders paid only by credit card (so order value = card payment)
    SELECT op.order_id, op.credit_card_installments AS installments, op.payment_total
    FROM clean.order_payments AS op
    INNER JOIN clean.orders AS o ON o.order_id = op.order_id
    WHERE o.is_delivered
      AND op.payment_types = 'credit_card'
)
SELECT CASE WHEN installments = 1 THEN '01: 1 (single payment)'
            WHEN installments <= 3 THEN '02: 2-3'
            WHEN installments <= 6 THEN '03: 4-6'
            WHEN installments <= 9 THEN '04: 7-9'
            ELSE '05: 10+' END                                         AS installment_band,
       count(*)                                                        AS orders,
       round(100.0 * count(*) / sum(count(*)) OVER (), 2)              AS pct_of_card_orders,
       round(avg(payment_total), 2)                                    AS avg_order_value,
       round(percentile_cont(0.5) WITHIN GROUP (ORDER BY payment_total)::numeric, 2) AS median_order_value
FROM card_orders
GROUP BY 1
ORDER BY 1;

-- 4) Installment use by order-value band (credit-card-only orders) ----------
WITH card_orders AS (
    SELECT op.order_id, op.credit_card_installments AS installments, op.payment_total
    FROM clean.order_payments AS op
    INNER JOIN clean.orders AS o ON o.order_id = op.order_id
    WHERE o.is_delivered
      AND op.payment_types = 'credit_card'
)
SELECT CASE WHEN payment_total < 50   THEN '01: under 50'
            WHEN payment_total < 100  THEN '02: 50-99'
            WHEN payment_total < 200  THEN '03: 100-199'
            WHEN payment_total < 500  THEN '04: 200-499'
            WHEN payment_total < 1000 THEN '05: 500-999'
            ELSE '06: 1,000+' END                                       AS order_value_band_brl,
       count(*)                                                         AS orders,
       round(100.0 * count(*) FILTER (WHERE installments > 1) / count(*), 2) AS pct_in_installments,
       round(avg(installments), 2)                                      AS avg_installments
FROM card_orders
GROUP BY 1
ORDER BY 1;

-- 5) Correlation between installments and order value (card-only orders) -----
SELECT count(*)                                                          AS card_only_orders,
       round(corr(op.credit_card_installments, op.payment_total)::numeric, 3)      AS corr_installments_value,
       round(corr(op.credit_card_installments, ln(op.payment_total))::numeric, 3)  AS corr_installments_log_value
FROM clean.order_payments AS op
INNER JOIN clean.orders AS o ON o.order_id = op.order_id
WHERE o.is_delivered
  AND op.payment_types = 'credit_card'
  AND op.payment_total > 0;
