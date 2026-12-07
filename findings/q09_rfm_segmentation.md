# Q09 · RFM segmentation

**Business question:** Which customer groups matter most, based on how recently they bought (R), how often (F) and how much they spent (M)? How big is each segment and what share of revenue does it hold?

**SQL:** [`sql/analysis/q09_rfm_segmentation.sql`](../sql/analysis/q09_rfm_segmentation.sql)

## Approach
- Customer = `customer_unique_id`. Delivered orders. Revenue = item price. Reference date = the day after the last delivered purchase in the data.
- **R** and **M** are scored 1–5 with `NTILE(5)` (5 = most recent / highest spend).
- **F is not scored with NTILE.** 97% of customers have exactly one order (Q05), so NTILE would assign different scores to identical values. Frequency is used directly as one-time vs repeat (2+ orders).
- Seven segments are defined with a `CASE` on repeat status, R score and M score. The score boundaries produced by NTILE are listed for transparency.

## Key results

**Segments**

| segment | customers | pct_customers | revenue | pct_revenue | avg_revenue_per_customer | avg_orders | avg_recency_days |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 Champions (repeat, recent) | 1,201 | 1.29 | 325,158 | 2.46 | 270.74 | 2.15 | 89 |
| 2 Loyal, lapsing (repeat, not recent) | 1,600 | 1.71 | 403,251 | 3.05 | 252.03 | 2.08 | 320 |
| 3 New high value (one-time, recent, high spend) | 14,480 | 15.51 | 3,868,560 | 29.26 | 267.17 | 1.00 | 92 |
| 4 New low value (one-time, recent) | 21,659 | 23.20 | 1,202,349 | 9.09 | 55.51 | 1.00 | 90 |
| 5 Cooling (one-time, mid recency) | 18,062 | 19.35 | 2,345,641 | 17.74 | 129.87 | 1.00 | 220 |
| 6 At risk high value (one-time, old, high spend) | 13,790 | 14.77 | 3,817,315 | 28.87 | 276.82 | 1.00 | 395 |
| 7 Lost low value (one-time, old, low spend) | 22,558 | 24.16 | 1,257,976 | 9.52 | 55.77 | 1.00 | 396 |

**NTILE score boundaries**

| score | r_min_days | r_max_days | m_min_revenue | m_max_revenue |
| ---: | ---: | ---: | ---: | ---: |
| 1 | 383 | 714 | 0.85 | 39.90 |
| 2 | 269 | 383 | 39.90 | 69.90 |
| 3 | 178 | 269 | 69.90 | 109.90 |
| 4 | 93 | 178 | 109.90 | 179.90 |
| 5 | 1 | 93 | 179.90 | 13,440.00 |

## Insights
1. **Revenue sits with one-time, high-spend customers, not loyal ones.** "New high value" (15.51% of customers) holds 29.26% of revenue and "At risk high value" (14.77%) holds 28.87%. Together these one-time segments outweigh both repeat segments by far: Champions hold 2.46% of revenue and Loyal, lapsing 3.05%.
2. **Repeat customers are worth only modestly more per head.** Champions average 270.74 BRL over 2.15 orders, similar to one-time "New high value" customers (267.17 BRL in a single order). Frequency adds little value in this business because so few customers repeat.
3. **A large share of past high-value customers has gone quiet.** "At risk high value" customers last bought on average 395 days before the reference date. They spent 276.82 BRL on average but have not returned.

## Recommendations
- **Win back "At risk high value" customers** (13,790 people, 28.87% of past revenue) with a targeted reactivation campaign based on their original category, and measure the uplift against a control group.
- **Convert "New high value" customers into a second purchase while they are recent** (average recency 92 days). This is the segment where a second order would add the most revenue, and the timing lines up with the median 29 days to a second order found in Q05.

## Limitations
- NTILE assigns tied values to different scores at the boundaries (e.g. recency 383 days appears in both R1 and R2; monetary 39.90 in M1 and M2). Ties are broken by `customer_unique_id`, so results are reproducible, but which side of a boundary a tied customer lands on is arbitrary. The effect on segment sizes is small but not zero.
- Segment rules are a business choice, not a statistical clustering. Different cut-offs would move customers between segments.
- Recency depends on the dataset end date. Customers may have bought through other channels not covered by the data.
