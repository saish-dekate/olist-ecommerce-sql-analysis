# Q04 · Seller quality

**Business question:** Which sellers give the worst customer experience (late deliveries, low review scores, cancellations), and which high-revenue sellers have poor customer experience?

**SQL:** [`sql/analysis/q04_seller_quality.sql`](../sql/analysis/q04_seller_quality.sql)

## Approach
- Items are first collapsed to **one row per (seller, order)**, so a multi-item order counts once per seller.
- Metrics per seller: cancellation rate (all statuses), late rate (delivered orders), average review score (reviewed orders) and revenue (item price, delivered orders).
- Only sellers with **at least 50 orders** are ranked (`RANK()`), to avoid ranking sellers on a handful of orders.
- **Flag rule:** top revenue quartile **and** (bottom review-score quartile **or** top late-rate quartile), with quartiles from `NTILE(4)` among qualified sellers (ties broken by `seller_id`, so the result is reproducible).

## Key results

**Summary**

| sellers_with_orders | qualified_sellers | qualified_revenue_share_pct | median_late_rate_pct | median_avg_review | median_cancel_rate_pct |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 3,095 | 429 | 68.25 | 5.71 | 4.14 | 0.00 |

**Worst 10 by late rate**

| late_rank | seller_id | orders | delivered_orders | late_rate_pct | avg_review_score | cancel_rate_pct | revenue |
| ---: | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 54965bbe3e4f07ae045b90b0b8541f52 | 78 | 73 | 30.14 | 3.00 | 0.00 | 10,352 |
| 2 | 2a1348e9addc1af5aaa619b1a3679d6b | 52 | 48 | 27.08 | 3.12 | 1.92 | 2,697 |
| 3 | beadbee30901a7f61d031b6b686095ad | 64 | 64 | 23.44 | 3.91 | 0.00 | 4,374 |
| 4 | a49928bcdf77c55c6d6e05e09a9b4ca5 | 98 | 96 | 21.88 | 3.01 | 0.00 | 8,647 |
| 5 | 712e6ed8aa4aa1fa65dab41fed5737e4 | 79 | 77 | 20.78 | 3.38 | 0.00 | 39,385 |
| 6 | 06a2c3af7b3aee5d69171b0e14f0ee87 | 392 | 389 | 19.02 | 3.99 | 0.00 | 36,098 |
| 7 | 002100f778ceb8431b7a1020ff7ab48f | 51 | 50 | 18.00 | 3.90 | 0.00 | 1,217 |
| 7 | ea566164622c6b439516ab18062c42cd | 50 | 50 | 18.00 | 3.78 | 0.00 | 10,309 |
| 9 | cac4c8e7b1ca6252d8f20b2fc1a2e4af | 75 | 74 | 17.57 | 3.53 | 0.00 | 4,128 |
| 10 | 6039e27294dc75811c0d8a39069f52c0 | 64 | 63 | 17.46 | 3.69 | 0.00 | 13,501 |

**Worst 10 by average review score**

| review_rank | seller_id | orders | reviewed_orders | avg_review_score | late_rate_pct | cancel_rate_pct | revenue |
| ---: | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 1ca7077d890b907f89be8c954a02686a | 115 | 114 | 2.33 | 16.67 | 0.00 | 12,475 |
| 2 | 2eb70248d66e0e3ef83659f71b244378 | 202 | 198 | 2.70 | 11.23 | 0.00 | 38,991 |
| 3 | 54965bbe3e4f07ae045b90b0b8541f52 | 78 | 74 | 3.00 | 30.14 | 0.00 | 10,352 |
| 4 | a49928bcdf77c55c6d6e05e09a9b4ca5 | 98 | 98 | 3.01 | 21.88 | 0.00 | 8,647 |
| 5 | 972d0f9cf61b499a4812cf0bfa3ad3c4 | 83 | 79 | 3.03 | 11.11 | 0.00 | 7,910 |
| 6 | 2a1348e9addc1af5aaa619b1a3679d6b | 52 | 51 | 3.12 | 27.08 | 1.92 | 2,697 |
| 7 | 602044f2c16190c2c6e45eb35c2e21cb | 50 | 49 | 3.14 | 16.67 | 0.00 | 3,559 |
| 8 | bbad7e518d7af88a0897397ffdca1979 | 69 | 68 | 3.16 | 16.18 | 0.00 | 4,426 |
| 9 | 5058e8c1e82653974541e83690655b4a | 63 | 62 | 3.24 | 11.29 | 0.00 | 9,813 |
| 10 | 8444e55c1f13cd5c179851e5ca5ebd00 | 99 | 99 | 3.26 | 6.52 | 4.04 | 21,481 |

**Worst 10 by cancellation rate**

| cancel_rank | seller_id | orders | canceled_orders | cancel_rate_pct |
| ---: | --- | ---: | ---: | ---: |
| 1 | 23d7c96d4a1160db1c726b248601b25a | 53 | 3 | 5.66 |
| 2 | 8444e55c1f13cd5c179851e5ca5ebd00 | 99 | 4 | 4.04 |
| 3 | 751bdc4d83a466c7206cd42e8f426b03 | 54 | 2 | 3.70 |
| 4 | b17b679f4f5ce2e03ce6968c62648246 | 55 | 2 | 3.64 |
| 5 | 1127b7f2594683f2510f1c2c834a486b | 114 | 4 | 3.51 |
| 6 | 3078096983cf766a32a06257648502d1 | 59 | 2 | 3.39 |
| 6 | 45d33f715e24d15a6ccf5c17b3a23e3c | 59 | 2 | 3.39 |
| 8 | 6973a06f484aacf400ece213dbf3d946 | 95 | 3 | 3.16 |
| 9 | a416b6a846a11724393025641d4edd5e | 162 | 5 | 3.09 |
| 10 | a17f621c590ea0fab3d5d883e1630ec6 | 65 | 2 | 3.08 |

**Flagged: high-revenue sellers with poor experience (10 largest of 41 shown)**

| seller_id | orders | revenue | revenue_share_pct | avg_review_score | late_rate_pct | cancel_rate_pct | flag_reason |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| 4869f7a5dfa277a7dca6462dcf3b52b2 | 1,132 | 226,988 | 2.52 | 4.13 | 10.50 | 0.09 | late |
| 4a3ca9315b744ce9f8e9374361493884 | 1,806 | 196,882 | 2.18 | 3.83 | 9.71 | 0.11 | low score + late |
| fa1c13f2614d7b5c4749cbc52fecda94 | 585 | 190,917 | 2.12 | 4.34 | 9.17 | 0.17 | late |
| 7c67e1448b00f6e969d365cea6b010ab | 982 | 186,570 | 2.07 | 3.49 | 9.15 | 0.00 | low score + late |
| 6560211a19b47992c3666cc44a7e94c0 | 1,854 | 120,703 | 1.34 | 3.93 | 5.28 | 0.38 | low score |
| 7d13fca15225358621be4086e1eb0964 | 565 | 112,436 | 1.25 | 4.02 | 11.47 | 0.00 | late |
| f7ba60f8c3f99e7ee4042fdef03b70c4 | 219 | 68,070 | 0.75 | 4.21 | 13.76 | 0.00 | late |
| fe2032dab1a61af8794248c8196565c9 | 294 | 65,690 | 0.73 | 4.38 | 8.87 | 0.00 | late |
| cca3071e3e9bb7d12640c9fbe2301306 | 712 | 63,035 | 0.70 | 3.85 | 4.86 | 0.14 | low score |
| 04308b1ee57b6625f47df1d56f00eedf | 94 | 58,992 | 0.65 | 3.88 | 7.61 | 0.00 | low score |

**Flag summary**

| qualified_sellers | top_revenue_quartile_sellers | flagged_sellers | flagged_revenue | flagged_share_of_qualified_revenue_pct | flagged_avg_review | other_top_quartile_avg_review |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 429 | 108 | 41 | 2,338,403 | 25.92 | 3.87 | 4.22 |

## Insights
1. **A quarter of qualified-seller revenue sits with sellers who have weak customer experience.** 41 of the 108 top-revenue-quartile sellers are flagged, and together they hold 25.92% of the revenue of qualified sellers. Their average review score is 3.87, against 4.22 for the other top-quartile sellers.
2. **The largest flagged sellers are flagged mainly for lateness, not low scores.** The #1 seller by revenue (226,988 BRL) has a 10.50% late rate, against a 5.71% median, but still a 4.13 average score. Two large sellers (`4a3ca931…`, `7c67e144…`) are flagged on both measures.
3. **Late rate and low scores tend to go together at seller level.** Several of the worst sellers by review score also appear in the worst late-rate list (e.g. `54965bbe…`: 30.14% late, 3.00 stars). Cancellations, by contrast, are rare (median 0.00%, worst 5.66%) and do not separate sellers much.

## Recommendations
- **Start a service-level review with the 41 flagged sellers, starting with the "low score + late" group.** They combine high revenue with poor experience, so improvements here affect many customers. Late-shipping sellers could be checked against the `shipping_limit_date` to see whether the delay happens before or after carrier handover.
- **Add late rate and review score to seller rankings and incentives** (e.g. search placement), using the ≥50-order threshold so new sellers are not penalised for small samples.

## Limitations
- Reviews are per order. For orders with several sellers, every seller in the order receives the same review score.
- Late delivery may be caused by the carrier rather than the seller. The data has no field that separates seller handling time from transport time for a clear attribution.
- Quartile thresholds are relative: "bottom quartile" sellers can still have fairly good absolute scores (e.g. 3.9).
- Canceled orders without items (164 orders) cannot be linked to a seller.
