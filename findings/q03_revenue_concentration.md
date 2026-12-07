# Q03 · Revenue concentration

**Business question:** Which categories drive revenue, and how concentrated is revenue among sellers? What share comes from the top 20% of sellers?

**SQL:** [`sql/analysis/q03_revenue_concentration.sql`](../sql/analysis/q03_revenue_concentration.sql)

## Approach
- Revenue = item `price` of delivered orders (freight excluded, since it covers shipping rather than seller sales).
- Categories ranked with `RANK()`. The running share uses `SUM() OVER (ORDER BY revenue DESC ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW)`.
- Sellers are ranked with `ROW_NUMBER()`. The top 20% is `ceil(0.20 × seller count)` sellers. Deciles use `NTILE(10)`.

## Key results

**Top 15 categories by revenue (BRL)**

| revenue_rank | category | orders | revenue | revenue_per_order | revenue_share_pct | cumulative_share_pct |
| ---: | --- | ---: | ---: | ---: | ---: | ---: |
| 1 | health_beauty | 8,647 | 1,233,132 | 142.61 | 9.33 | 9.33 |
| 2 | watches_gifts | 5,493 | 1,165,899 | 212.25 | 8.82 | 18.15 |
| 3 | bed_bath_table | 9,272 | 1,023,435 | 110.38 | 7.74 | 25.89 |
| 4 | sports_leisure | 7,529 | 954,674 | 126.80 | 7.22 | 33.11 |
| 5 | computers_accessories | 6,529 | 888,614 | 136.10 | 6.72 | 39.83 |
| 6 | furniture_decor | 6,307 | 711,928 | 112.88 | 5.39 | 45.22 |
| 7 | housewares | 5,743 | 615,629 | 107.20 | 4.66 | 49.87 |
| 8 | cool_stuff | 3,559 | 610,204 | 171.45 | 4.62 | 54.49 |
| 9 | auto | 3,809 | 578,849 | 151.97 | 4.38 | 58.87 |
| 10 | toys | 3,803 | 471,097 | 123.88 | 3.56 | 62.43 |
| 11 | garden_tools | 3,448 | 470,495 | 136.45 | 3.56 | 65.99 |
| 12 | baby | 2,809 | 400,422 | 142.55 | 3.03 | 69.02 |
| 13 | perfumery | 3,086 | 390,145 | 126.42 | 2.95 | 71.97 |
| 14 | telephony | 4,093 | 309,860 | 75.70 | 2.34 | 74.31 |
| 15 | office_furniture | 1,254 | 268,154 | 213.84 | 2.03 | 76.34 |

**Category concentration**

| categories | categories_for_50pct_revenue | categories_for_80pct_revenue |
| ---: | ---: | ---: |
| 74 | 8 | 18 |

**Seller Pareto**

| sellers | top_20pct_sellers | top_1pct_share | top_10pct_share | top_20pct_share | bottom_50pct_share | sellers_for_80pct_revenue | pct_sellers_for_80pct_revenue |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 2,970 | 594 | 25.93 | 67.12 | 82.29 | 3.31 | 533 | 17.95 |

**Revenue by seller decile (decile 1 = top 10% of sellers)**

| revenue_decile | sellers | revenue | revenue_share_pct | cumulative_share_pct | min_seller_revenue | max_seller_revenue |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 297 | 8,872,848 | 67.12 | 67.12 | 9,529 | 226,988 |
| 2 | 297 | 2,006,305 | 15.18 | 82.29 | 4,608 | 9,491 |
| 3 | 297 | 1,026,473 | 7.76 | 90.06 | 2,473 | 4,606 |
| 4 | 297 | 549,450 | 4.16 | 94.21 | 1,385 | 2,471 |
| 5 | 297 | 328,056 | 2.48 | 96.69 | 847 | 1,382 |
| 6 | 297 | 202,659 | 1.53 | 98.23 | 518 | 845 |
| 7 | 297 | 117,832 | 0.89 | 99.12 | 300 | 516 |
| 8 | 297 | 67,009 | 0.51 | 99.62 | 166 | 300 |
| 9 | 297 | 36,229 | 0.27 | 99.90 | 80 | 166 |
| 10 | 297 | 13,387 | 0.10 | 100.00 | 7 | 80 |

## Insights
1. **Seller revenue follows a classic Pareto pattern.** The top 20% of sellers (594 of 2,970) generate 82.29% of revenue, and 533 sellers (17.95%) reach the 80% mark. The top 1% alone hold 25.93%, while the bottom half of sellers produce only 3.31%.
2. **Category revenue is spread more evenly.** No category exceeds 9.33% (health_beauty), and it takes 8 of 74 categories to reach half of revenue and 18 to reach 80%.
3. **Categories earn revenue in different ways.** watches_gifts is #2 by revenue with fewer orders than #3 bed_bath_table (5,493 vs 9,272) because revenue per order is much higher (212.25 vs 110.38). telephony has many orders (4,093) but a low revenue per order (75.70).

## Recommendations
- **Run a key-account programme for the top ~300 sellers (decile 1, 67.12% of revenue).** Their performance has an outsized impact, so give them dedicated support, monitor their service levels and plan to retain them (see Q04 for quality flags among high-revenue sellers).
- **Use separate growth plans for the long tail.** Most sellers have very low revenue (decile 10 sellers earn 7–80 BRL in the whole period). Self-service onboarding and activation campaigns fit them better than account management.

## Limitations
- Revenue is item price only. Seller margins, commissions and returns are not in the data, so "revenue" is not profit.
- Concentration is measured over the full period. Sellers that joined late have had less time to earn revenue.
- Products without a category (610 products) are grouped as `uncategorized`.
