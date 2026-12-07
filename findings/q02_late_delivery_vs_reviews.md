# Q02 · Late delivery vs reviews

**Business question:** How does delivery timing relate to customer review scores, and does the pattern hold inside the largest product categories?

**SQL:** [`sql/analysis/q02_late_delivery_vs_reviews.sql`](../sql/analysis/q02_late_delivery_vs_reviews.sql)

## Approach
- Population: delivered orders that have a review. One review per order: the latest review is kept when an order has several (rule from the clean layer).
- Delay = delivered date minus estimated date, bucketed as early (< 0 days), on time (0), 1–3, 4–7 and 8+ days late.
- For the category check, only orders whose items all belong to **one** category are used, so each review maps to exactly one category. The top 5 categories by reviewed orders are compared.
- Pivot tables built with `FILTER` aggregates; shares with `SUM() OVER ()`.

## Key results

**Review score by delay bucket (all categories)**

| delay_bucket | orders | pct_of_orders | avg_review_score | pct_1_2_star | pct_5_star | pct_of_all_1_2_star |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| early | 88,163 | 92.01 | 4.29 | 9.22 | 62.43 | 66.26 |
| on time | 1,280 | 1.34 | 4.03 | 12.42 | 50.63 | 1.30 |
| 1-3 days late | 1,852 | 1.93 | 3.29 | 32.13 | 33.15 | 4.85 |
| 4-7 days late | 1,748 | 1.82 | 2.10 | 67.62 | 14.13 | 9.63 |
| 8+ days late | 2,781 | 2.90 | 1.70 | 79.29 | 7.01 | 17.97 |

**Top 5 categories: late vs not late**

| category | orders_not_late | orders_late | avg_score_not_late | avg_score_late | score_gap | pct_1_2_star_not_late | pct_1_2_star_late |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| bed_bath_table | 8,313 | 663 | 4.16 | 2.24 | -1.92 | 11.7 | 64.4 |
| health_beauty | 7,898 | 632 | 4.39 | 2.34 | -2.05 | 7.2 | 60.9 |
| sports_leisure | 6,928 | 485 | 4.39 | 2.16 | -2.22 | 7.3 | 65.2 |
| computers_accessories | 6,040 | 407 | 4.21 | 2.27 | -1.94 | 11.2 | 61.7 |
| furniture_decor | 5,621 | 437 | 4.23 | 2.33 | -1.90 | 10.9 | 61.1 |

**Top 5 categories: average score by bucket**

| category | early | on_time | late_1_3 | late_4_7 | late_8_plus | n_late_8_plus |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| bed_bath_table | 4.16 | 4.04 | 3.26 | 2.17 | 1.67 | 303 |
| computers_accessories | 4.21 | 3.91 | 3.49 | 1.95 | 1.60 | 178 |
| furniture_decor | 4.24 | 3.79 | 3.23 | 2.25 | 1.78 | 190 |
| health_beauty | 4.39 | 4.25 | 3.50 | 2.36 | 1.62 | 273 |
| sports_leisure | 4.39 | 4.19 | 3.08 | 2.07 | 1.69 | 232 |

**Orders excluded from the category check (multi-category orders)**

| delivered_reviewed_orders | multi_category_orders_excluded |
| ---: | ---: |
| 95,824 | 774 |

## Insights
1. **Review scores fall steadily as delays grow.** Early orders average 4.29 stars and 9.22% of them get 1–2 stars. Orders 8+ days late average 1.70 stars, and 79.29% of them get 1–2 stars. Even 1–3 days late is associated with a drop to 3.29 stars.
2. **The pattern holds within every top category.** In all five, late orders score between 1.90 and 2.22 stars lower than on-time/early orders, and the share of 1–2 star reviews rises from roughly 7–12% to 61–65%. This makes it unlikely that the overall pattern is just a category mix effect.
3. **"On time" is already slightly worse than "early"** (4.03 vs 4.29 overall). Customers seem to compare against the promised date, and arriving early is associated with the best reviews.

## Recommendations
- **Treat delivery reliability as a review-score lever.** Late orders are only 6.65% of reviewed delivered orders (1.93% + 1.82% + 2.90%), but they receive 32.45% of all 1–2 star reviews (4.85% + 9.63% + 17.97%). Orders 8+ days late alone receive 17.97%, so reducing long delays is likely to matter most.
- **Notify customers proactively when an order is at risk of being late** (e.g. once the carrier handover is late), and test whether this softens the score drop. This could be measured as an A/B test.

## Limitations
- This is a **correlation**. Late orders may also differ in other ways (remote regions, larger items, specific sellers) that independently affect scores. The category check controls for one confounder only.
- 768 orders have no review, and reviewers may not be representative of all customers.
- 774 multi-category orders were excluded from the category comparison.
- The 6.65% and 32.45% figures in the first recommendation are sums of the three "late" rows of the bucket table.
