# Q06 · Monthly cohort retention

**Business question:** Of the customers who first bought in a given month, what share bought again 1 to 6 months later?

**SQL:** [`sql/analysis/q06_cohort_retention.sql`](../sql/analysis/q06_cohort_retention.sql)

## Approach
- Customer = `customer_unique_id`. Cohort = month of the customer's **first delivered order**, computed over all history, so a 2016 customer is never counted as "new" in 2017.
- Cohorts and activity are limited to the analysis window **2017-01 to 2018-08**. Excluded as incomplete: 2016-09, 2016-10, 2016-12 (2016-11 has no orders), 2018-09 and 2018-10.
- Month N retention = share of the cohort with a delivered order exactly N calendar months after the cohort month. The table is pivoted with `COUNT(DISTINCT …) FILTER`.
- Cells that cannot be observed yet (cohort month + N after 2018-08) are shown as **n/a**, not 0. The weighted average uses only observable cohorts.

## Key results

**Cohort retention table (% of cohort active in month N)**

| cohort | cohort_size | m1_pct | m2_pct | m3_pct | m4_pct | m5_pct | m6_pct |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 2017-01 | 717 | 0.28 | 0.28 | 0.14 | 0.42 | 0.14 | 0.42 |
| 2017-02 | 1,628 | 0.18 | 0.31 | 0.12 | 0.43 | 0.12 | 0.25 |
| 2017-03 | 2,503 | 0.44 | 0.36 | 0.40 | 0.36 | 0.16 | 0.16 |
| 2017-04 | 2,256 | 0.62 | 0.22 | 0.18 | 0.27 | 0.27 | 0.35 |
| 2017-05 | 3,450 | 0.46 | 0.46 | 0.29 | 0.29 | 0.32 | 0.41 |
| 2017-06 | 3,037 | 0.49 | 0.40 | 0.43 | 0.30 | 0.40 | 0.36 |
| 2017-07 | 3,752 | 0.53 | 0.35 | 0.24 | 0.29 | 0.21 | 0.32 |
| 2017-08 | 4,057 | 0.69 | 0.35 | 0.27 | 0.35 | 0.52 | 0.30 |
| 2017-09 | 4,004 | 0.70 | 0.55 | 0.27 | 0.45 | 0.22 | 0.22 |
| 2017-10 | 4,328 | 0.72 | 0.25 | 0.09 | 0.23 | 0.21 | 0.21 |
| 2017-11 | 7,059 | 0.57 | 0.37 | 0.17 | 0.17 | 0.18 | 0.11 |
| 2017-12 | 5,338 | 0.21 | 0.28 | 0.34 | 0.26 | 0.21 | 0.17 |
| 2018-01 | 6,842 | 0.34 | 0.37 | 0.29 | 0.29 | 0.16 | 0.18 |
| 2018-02 | 6,288 | 0.35 | 0.40 | 0.30 | 0.25 | 0.22 | 0.21 |
| 2018-03 | 6,774 | 0.40 | 0.30 | 0.30 | 0.12 | 0.12 | n/a |
| 2018-04 | 6,582 | 0.59 | 0.30 | 0.24 | 0.14 | n/a | n/a |
| 2018-05 | 6,506 | 0.52 | 0.26 | 0.18 | n/a | n/a | n/a |
| 2018-06 | 5,875 | 0.43 | 0.27 | n/a | n/a | n/a | n/a |
| 2018-07 | 5,946 | 0.52 | n/a | n/a | n/a | n/a | n/a |
| 2018-08 | 6,144 | n/a | n/a | n/a | n/a | n/a | n/a |

**Weighted average retention across observable cohorts**

| month_number | observable_cohorts | customers_in_observable_cohorts | active_customers | weighted_retention_pct |
| ---: | ---: | ---: | ---: | ---: |
| 1 | 19 | 86,942 | 420 | 0.48 |
| 2 | 18 | 80,996 | 273 | 0.34 |
| 3 | 17 | 75,121 | 192 | 0.26 |
| 4 | 16 | 68,615 | 176 | 0.26 |
| 5 | 15 | 62,033 | 140 | 0.23 |
| 6 | 14 | 55,259 | 128 | 0.23 |

## Insights
1. **Retention is below 1% in every cohort and every month.** The highest cell in the table is 0.72% (2017-10 cohort, month 1). On a weighted basis 0.48% of customers buy again in the month after their first purchase, and 0.23% in month 6.
2. **There is no visible improvement over time.** 2018 cohorts retain no better than 2017 cohorts; for example, month-1 retention is between 0.34% and 0.59% for all 2018 cohorts with data. Growth in this period was driven by new-customer acquisition (see Q10), not by better retention.
3. **The large Black Friday cohort (2017-11, 7,059 customers) fades fastest.** Its month-1 retention is slightly above average (0.57% vs 0.48% weighted), but it falls to 0.11% by month 6, the lowest month-6 value among observable cohorts. This is consistent with promotion-driven customers being less likely to return, though the data cannot confirm why they bought.

## Recommendations
- **Do not plan revenue on returning customers yet.** Forecasts and marketing budgets in this period should assume almost all revenue comes from first purchases.
- **Treat any retention initiative as an experiment** with a control group. From a base of about 0.5% month-1 retention, even a small absolute uplift would be a large relative improvement and easy to measure on cohorts of 5,000–7,000 customers.

## Limitations
- Only delivered orders count as activity. A customer whose second order was canceled is not counted as retained.
- Later cohorts have fewer observable months (2018-08 has none), which shrinks the sample behind the month 4–6 averages.
- Calendar-month retention: a customer who buys on 31 Jan and 1 Feb counts as month 1.
