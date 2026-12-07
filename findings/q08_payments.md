# Q08 · Payments

**Business question:** How do customers pay (method mix), how common are installments, and how does installment use relate to order value?

**SQL:** [`sql/analysis/q08_payments.sql`](../sql/analysis/q08_payments.sql)

## Approach
- Population: delivered orders. The method mix is measured three ways: share of orders using a method, share of payment lines, and share of value. Payment lines are not orders: one order can have several lines.
- Order-level behaviour uses the aggregated `clean.order_payments` (one row per order), so payments are not double counted.
- Installment analysis uses **credit-card-only orders**, so that the order value equals the card payment.
- `corr()` between installments and order value, also on a log scale because order values are very skewed.

## Key results

**Payment method mix**

| payment_type | orders_using_type | pct_of_orders_using | payment_lines | pct_of_lines | payment_value | pct_of_value |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| credit_card | 74,297 | 77.02 | 74,579 | 74.03 | 12,100,070 | 78.46 |
| boleto | 19,191 | 19.89 | 19,191 | 19.05 | 2,769,933 | 17.96 |
| voucher | 3,679 | 3.81 | 5,493 | 5.45 | 343,013 | 2.22 |
| debit_card | 1,484 | 1.54 | 1,485 | 1.47 | 208,067 | 1.35 |

**Order-level payment behaviour**

| delivered_orders_with_payment | orders_mixed_methods | pct_mixed_methods | orders_with_voucher | pct_with_voucher | orders_paid_in_installments | pct_of_card_orders_in_installments |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 96,469 | 2,182 | 2.26 | 3,679 | 3.81 | 49,656 | 66.83 |

**Credit-card installments (card-only orders)**

| installment_band | orders | pct_of_card_orders | avg_order_value | median_order_value |
| --- | ---: | ---: | ---: | ---: |
| 01: 1 (single payment) | 23,161 | 32.12 | 100.40 | 71.26 |
| 02: 2-3 | 21,812 | 30.25 | 134.81 | 111.43 |
| 03: 4-6 | 15,529 | 21.53 | 181.62 | 127.92 |
| 04: 7-9 | 6,243 | 8.66 | 267.88 | 180.60 |
| 05: 10+ | 5,370 | 7.45 | 410.10 | 237.04 |

**Installment use by order value (card-only orders, BRL)**

| order_value_band_brl | orders | pct_in_installments | avg_installments |
| --- | ---: | ---: | ---: |
| 01: under 50 | 11,348 | 39.58 | 1.74 |
| 02: 50-99 | 21,495 | 57.12 | 2.72 |
| 03: 100-199 | 23,724 | 77.89 | 3.81 |
| 04: 200-499 | 12,257 | 87.07 | 5.16 |
| 05: 500-999 | 2,393 | 92.23 | 6.98 |
| 06: 1,000+ | 898 | 92.20 | 7.77 |

**Correlation between installments and order value**

| card_only_orders | corr_installments_value | corr_installments_log_value |
| ---: | ---: | ---: |
| 72,115 | 0.370 | 0.480 |

## Insights
1. **Credit card dominates, and boleto is the clear second.** 77.02% of delivered orders use a credit card (78.46% of value), and 19.89% use boleto (bank slip). Vouchers appear in 3.81% of orders and are often combined with other methods: 5,493 voucher lines across 3,679 orders.
2. **Installments are the norm, not the exception.** 66.83% of card orders are split into more than one installment. 16.11% of card-only orders use 7+ installments (8.66% + 7.45%).
3. **Installments rise with order value.** Average order value climbs from 100.40 BRL for single payments to 410.10 BRL for 10+ installments, and the share paid in installments rises from 39.58% for orders under 50 BRL to 92.20% for orders of 1,000+ BRL. The correlation is moderate (0.370; 0.480 against log order value): customers use installments to spread larger purchases, but plenty of small orders are split too.

## Recommendations
- **Keep installment options prominent for higher-value categories and baskets**, and test showing the per-installment price on product pages for items above ~200 BRL, where most card orders are already paid in installments (87.07%+).
- **Use boleto's 19.89% share as a conversion opportunity.** Boleto requires a separate payment step after checkout. Monitoring boleto orders that never get paid (they are not in this delivered-orders view) would show whether this step costs sales.

## Limitations
- Delivered orders only, so unpaid boleto orders or failed card payments are not visible.
- `payment_value` includes freight and any installment interest, so it is not the same as item revenue in other analyses.
- 2 card payment lines with 0 installments were treated as 1 installment. The 3 `not_defined` payment lines (0 value) do not appear in delivered orders.
- The 7+ installment share in insight 2 is the sum of two bands in the installment table.
