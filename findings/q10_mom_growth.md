# Q10 · Month-over-month growth

**Business question:** How did orders, revenue and average order value (AOV) develop month over month, and what is the underlying trend once month-to-month noise is smoothed?

**SQL:** [`sql/analysis/q10_mom_growth.sql`](../sql/analysis/q10_mom_growth.sql)

## Approach
- Delivered orders, purchase months **2017-01 to 2018-08** (2016 and Sep/Oct 2018 excluded as incomplete).
- Revenue = item price (excludes freight). AOV = revenue / orders.
- `LAG()` gives the previous month for MoM % change. `AVG() OVER (ROWS BETWEEN 2 PRECEDING AND CURRENT ROW)` gives a 3-month rolling average, shown only once 3 months are available.
- Jan–Aug 2018 is compared with the same eight months of 2017.

## Key results

**Monthly KPIs (revenue in BRL)**

| month | orders | orders_mom_pct | revenue | revenue_mom_pct | aov | aov_mom_pct | orders_3m_avg | revenue_3m_avg |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 2017-01 | 750 | n/a | 111,798 | n/a | 149.06 | n/a | n/a | n/a |
| 2017-02 | 1,653 | 120.4 | 234,223 | 109.5 | 141.70 | -4.9 | n/a | n/a |
| 2017-03 | 2,546 | 54.0 | 359,199 | 53.4 | 141.08 | -0.4 | 1,650 | 235,074 |
| 2017-04 | 2,303 | -9.5 | 340,670 | -5.2 | 147.92 | 4.8 | 2,167 | 311,364 |
| 2017-05 | 3,545 | 53.9 | 489,159 | 43.6 | 137.99 | -6.7 | 2,798 | 396,343 |
| 2017-06 | 3,135 | -11.6 | 421,923 | -13.7 | 134.58 | -2.5 | 2,994 | 417,251 |
| 2017-07 | 3,872 | 23.5 | 481,605 | 14.1 | 124.38 | -7.6 | 3,517 | 464,229 |
| 2017-08 | 4,193 | 8.3 | 554,700 | 15.2 | 132.29 | 6.4 | 3,733 | 486,076 |
| 2017-09 | 4,150 | -1.0 | 607,400 | 9.5 | 146.36 | 10.6 | 4,072 | 547,901 |
| 2017-10 | 4,478 | 7.9 | 648,248 | 6.7 | 144.76 | -1.1 | 4,274 | 603,449 |
| 2017-11 | 7,288 | 62.8 | 987,648 | 52.4 | 135.52 | -6.4 | 5,305 | 747,765 |
| 2017-12 | 5,513 | -24.4 | 726,033 | -26.5 | 131.69 | -2.8 | 5,760 | 787,310 |
| 2018-01 | 7,069 | 28.2 | 924,645 | 27.4 | 130.80 | -0.7 | 6,623 | 879,442 |
| 2018-02 | 6,555 | -7.3 | 826,437 | -10.6 | 126.08 | -3.6 | 6,379 | 825,705 |
| 2018-03 | 7,003 | 6.8 | 953,356 | 15.4 | 136.14 | 8.0 | 6,876 | 901,479 |
| 2018-04 | 6,798 | -2.9 | 973,534 | 2.1 | 143.21 | 5.2 | 6,785 | 917,776 |
| 2018-05 | 6,749 | -0.7 | 977,545 | 0.4 | 144.84 | 1.1 | 6,850 | 968,145 |
| 2018-06 | 6,096 | -9.7 | 855,592 | -12.5 | 140.35 | -3.1 | 6,548 | 935,557 |
| 2018-07 | 6,156 | 1.0 | 867,486 | 1.4 | 140.92 | 0.4 | 6,334 | 900,208 |
| 2018-08 | 6,351 | 3.2 | 838,577 | -3.3 | 132.04 | -6.3 | 6,201 | 853,885 |

**Jan–Aug 2018 vs Jan–Aug 2017**

| period | orders | revenue | aov |
| --- | ---: | ---: | ---: |
| Jan-Aug 2017 | 21,997 | 2,993,277 | 136.08 |
| Jan-Aug 2018 | 52,777 | 7,217,172 | 136.75 |
| YoY growth % | 139.9 | 141.1 | 0.5 |

**Analysis window totals**

| delivered_orders | revenue | aov |
| ---: | ---: | ---: |
| 96,203 | 13,179,778 | 137.00 |

## Insights
1. **Growth came from volume, not basket size.** Jan–Aug 2018 had 139.9% more orders and 141.1% more revenue than Jan–Aug 2017, while AOV was essentially flat (+0.5%, 136.08 → 136.75 BRL).
2. **Volume stopped growing in 2018.** After the Nov 2017 Black Friday peak (7,288 orders, +62.8% MoM), the 3-month rolling average of orders peaked at 6,876 in Mar 2018 and eased to 6,201 by Aug 2018. Revenue's rolling average peaked at 968,145 BRL in May 2018 and was 853,885 BRL in Aug 2018.
3. **Single months are noisy.** MoM order changes range from -24.4% (Dec 2017, after Black Friday) to +120.4% (Feb 2017, early ramp-up), and even in 2018 they move between -9.7% and +28.2%. This is why the rolling average is the better indicator for decisions.

## Recommendations
- **Investigate the 2018 plateau before planning further growth.** Check whether acquisition spend, seller supply or delivery problems (Q01 shows late-rate spikes in Feb–Mar 2018) changed around the time the trend flattened. The data shows the timing coincides, but not the cause.
- **Report growth on the 3-month rolling average and year-over-year comparisons** in management dashboards (see `docs/dashboard_spec.md`), with MoM shown as context only.

## Limitations
- Delivered orders only. Orders from the last weeks of Aug 2018 that were still in transit when the data was extracted may be missing, which could slightly understate Aug 2018.
- Revenue excludes freight and is not net of returns, commissions or costs.
- 20 months of data is too short to separate seasonality from trend with confidence.
