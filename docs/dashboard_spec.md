# Dashboard specification (Power BI)

Two pages: **1. Executive summary** and **2. Sellers & customers (drill-down)**.
All data comes from the `mart` views in [`sql/02_dashboard_marts.sql`](../sql/02_dashboard_marts.sql), exported as CSV to [`exports/`](../exports/) by `python scripts/export_marts.py`.

## Data model

| File | Role | Relationships |
|---|---|---|
| `orders_fact.csv` | Main fact table (one row per delivered order). Drives KPI cards and every visual that must react to slicers. | `purchase_date` → a Date table (create with `CALENDAR` in Power BI), many-to-one. |
| `state_kpis.csv` | Customer-state dimension and pre-computed state KPIs. | `state_kpis[customer_state]` 1 → * `orders_fact[customer_state]` (optional, for tooltips). |
| `monthly_kpis.csv`, `category_kpis.csv`, `seller_scorecard.csv`, `delay_review.csv`, `cohort_retention.csv`, `rfm_segments.csv`, `payment_mix.csv`, `installment_bands.csv` | Pre-aggregated tables for visuals whose logic is hard to rebuild in DAX (rolling averages, cohorts, RFM, quartile flags). | None. These **do not react to slicers** on purpose; label them "all delivered orders" on the page. |

Set the sort columns in Power BI: `delay_bucket` by `delay_bucket_order`, `segment` by `segment_order`, `installment_band` by `band_order`.

### Core measures (DAX, on `orders_fact`)

```DAX
Orders          = COUNTROWS ( orders_fact )
Revenue         = SUM ( orders_fact[revenue] )
AOV             = DIVIDE ( [Revenue], [Orders] )
Late rate       = DIVIDE ( CALCULATE ( [Orders], orders_fact[is_late] = TRUE () ), [Orders] )
Avg review      = AVERAGE ( orders_fact[review_score] )
% 1-2 star      = DIVIDE ( CALCULATE ( COUNTROWS ( orders_fact ), orders_fact[review_score] <= 2 ),
                           COUNTROWS ( FILTER ( orders_fact, NOT ISBLANK ( orders_fact[review_score] ) ) ) )
Freight % price = DIVIDE ( SUM ( orders_fact[freight] ), [Revenue] )
```

**Reconciliation checks** (values from the SQL analyses, so the dashboard can be verified):
- All delivered orders: 96,470 orders, late rate 6.77% ([q01](../findings/q01_delivery_performance.md)).
- Analysis window 2017-01 to 2018-08 (`in_analysis_window = TRUE`): 96,203 orders, revenue 13,179,778, AOV 137.00 ([q10](../findings/q10_mom_growth.md)).

---

## Page 1: Executive summary

Audience: management. Question answered: *How is the business growing, and is delivery hurting customer satisfaction?*

| # | Visual | Fields | Source |
|---|---|---|---|
| 1 | **KPI cards** (5): Orders, Revenue, AOV, Late rate, Avg review | measures above | `orders_fact` |
| 2 | **Line + column chart**: monthly orders (columns) with 3-month rolling average (line); second chart or toggle for revenue | `purchase_month`, `orders`, `orders_3m_avg`, `revenue`, `revenue_3m_avg` | `monthly_kpis` |
| 3 | **Bar chart**: top 10 categories by revenue, with revenue share in tooltip | `category`, `revenue`, `revenue_share_pct` (Top N filter = 10 by revenue) | `category_kpis` |
| 4 | **Filled map or sorted bar**: late rate by customer state, colour scale from green to red | `customer_state`, [Late rate] | `orders_fact` (reacts to slicers) |
| 5 | **Combo chart**: avg review score (column) and % 1–2 star (line) by delay bucket | `delay_bucket`, `avg_review_score`, `pct_1_2_star` | `delay_review` |

**Slicers (page level, from `orders_fact`):** purchase month range (Date table, default = analysis window), `customer_region`, `customer_state`, `main_category`, `primary_payment_type`.

**Headline text box** (update when data changes): "Orders grew 139.9% Jan–Aug 2018 vs 2017 with flat AOV; orders 8+ days late average 1.70 stars vs 4.29 for early orders."

---

## Page 2: Sellers & customers (drill-down)

Audience: marketplace operations and CRM. Question answered: *Which sellers need attention, and how do customers behave after the first order?*

| # | Visual | Fields | Source |
|---|---|---|---|
| 1 | **Seller scorecard table** with conditional formatting (red when late rate > 10% or avg review < 3.8) | `seller_id`, `seller_state`, `orders`, `revenue`, `late_rate_pct`, `avg_review_score`, `cancel_rate_pct`, `is_flagged` | `seller_scorecard` (filter `is_qualified = TRUE`) |
| 2 | **Scatter plot**: revenue (x) vs avg review score (y), bubble size = orders, colour = `is_flagged` | as named | `seller_scorecard` (qualified only) |
| 3 | **Cohort heatmap** (matrix): rows `cohort_month`, columns `month_number` 1–6, values `retention_pct`, background colour scale | as named | `cohort_retention` (exclude `month_number = 0`) |
| 4 | **Clustered bar**: % of customers vs % of revenue by RFM segment | `segment`, `pct_customers`, `pct_revenue` | `rfm_segments` |
| 5 | **Donut** (payment value share) + **column chart** (orders and avg order value by installment band) | `payment_type`, `pct_of_value`; `installment_band`, `orders`, `avg_order_value` | `payment_mix`, `installment_bands` |
| 6 | **Bar chart**: freight as % of item price by customer state, sorted descending | `customer_state`, `freight_pct_of_price` | `state_kpis` |

**Slicers:** `seller_state`, `is_flagged`, `revenue_quartile` (apply to visuals 1–2 only, using Edit interactions).

**Drill-through:** from Page 1 visual 4 (state) to a filtered view of Page 2 visual 6 and of `orders_fact` details (optional).

---

## Design notes
- Show units in titles (BRL, %, days) and state the population, e.g. "Delivered orders, Jan 2017 – Aug 2018".
- Use one accent colour for "bad" values (late, low score, flagged) consistently on both pages.
- Add a footnote on Page 2: "Repeat purchase and retention rates are below 1% per month; see findings Q05/Q06."
