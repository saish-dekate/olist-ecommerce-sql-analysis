# Q01 · Delivery performance

**Business question:** How often are orders delivered after the date promised to the customer (overall, by customer state and by month), and which states are worst?

**SQL:** [`sql/analysis/q01_delivery_performance.sql`](../sql/analysis/q01_delivery_performance.sql)

## Approach
- Population: delivered orders only (`order_status = 'delivered'` with a customer delivery date): 96,470 orders.
- An order is **late** when the delivered calendar date is after the estimated delivery date shown to the customer.
- National late rate is used as a benchmark with `SUM() OVER ()`. States are ranked with `RANK()`.
- The monthly trend uses purchase month and is limited to the analysis window 2017-01 to 2018-08.

## Key results

**Overall**

| delivered_orders | late_orders | late_rate_pct | avg_delivery_days | median_delivery_days | avg_days_late_if_late | avg_days_early_if_not_late |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 96,470 | 6,534 | 6.77 | 12.5 | 10 | 10.6 | 13.5 |

**By customer state (worst 10, plus ranks 21–23: MG, SP and PR)**

| late_rank | customer_state | customer_region | delivered_orders | late_orders | late_rate_pct | pct_of_all_late_orders | pp_vs_national | avg_delivery_days |
| ---: | --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | AL | Northeast | 397 | 85 | 21.41 | 1.30 | 14.64 | 24.5 |
| 2 | MA | Northeast | 717 | 125 | 17.43 | 1.91 | 10.66 | 21.5 |
| 3 | SE | Northeast | 335 | 51 | 15.22 | 0.78 | 8.45 | 21.5 |
| 4 | PI | Northeast | 476 | 66 | 13.87 | 1.01 | 7.09 | 19.4 |
| 5 | CE | Northeast | 1,279 | 176 | 13.76 | 2.69 | 6.99 | 21.2 |
| 6 | RR | North | 41 | 5 | 12.20 | 0.08 | 5.42 | 29.3 |
| 7 | BA | Northeast | 3,256 | 396 | 12.16 | 6.06 | 5.39 | 19.3 |
| 8 | RJ | Southeast | 12,350 | 1,495 | 12.11 | 22.88 | 5.33 | 15.2 |
| 9 | PA | North | 946 | 106 | 11.21 | 1.62 | 4.43 | 23.7 |
| 10 | ES | Southeast | 1,995 | 214 | 10.73 | 3.28 | 3.95 | 15.7 |
| 21 | MG | Southeast | 11,354 | 519 | 4.57 | 7.94 | -2.20 | 11.9 |
| 22 | SP | Southeast | 40,494 | 1,820 | 4.49 | 27.85 | -2.28 | 8.7 |
| 23 | PR | South | 4,923 | 199 | 4.04 | 3.05 | -2.73 | 11.9 |

**By region**

| customer_region | delivered_orders | late_rate_pct | avg_delivery_days |
| --- | ---: | ---: | ---: |
| Northeast | 9,044 | 12.72 | 19.9 |
| North | 1,796 | 8.57 | 22.5 |
| Center-West | 5,624 | 6.53 | 15.0 |
| Southeast | 66,193 | 6.12 | 10.7 |
| South | 13,813 | 5.90 | 14.0 |

**By purchase month (analysis window)**

| purchase_month | delivered_orders | late_orders | late_rate_pct | avg_delivery_days |
| --- | ---: | ---: | ---: | ---: |
| 2017-01 | 750 | 22 | 2.93 | 12.8 |
| 2017-02 | 1,653 | 49 | 2.96 | 13.3 |
| 2017-03 | 2,546 | 116 | 4.56 | 13.0 |
| 2017-04 | 2,303 | 151 | 6.56 | 15.0 |
| 2017-05 | 3,545 | 106 | 2.99 | 11.4 |
| 2017-06 | 3,135 | 95 | 3.03 | 12.0 |
| 2017-07 | 3,872 | 108 | 2.79 | 11.5 |
| 2017-08 | 4,193 | 122 | 2.91 | 11.0 |
| 2017-09 | 4,150 | 182 | 4.39 | 11.7 |
| 2017-10 | 4,478 | 187 | 4.18 | 11.7 |
| 2017-11 | 7,288 | 904 | 12.40 | 15.1 |
| 2017-12 | 5,513 | 411 | 7.46 | 15.3 |
| 2018-01 | 7,069 | 403 | 5.70 | 14.0 |
| 2018-02 | 6,555 | 926 | 14.13 | 16.9 |
| 2018-03 | 7,003 | 1,328 | 18.96 | 16.2 |
| 2018-04 | 6,798 | 306 | 4.50 | 11.4 |
| 2018-05 | 6,749 | 443 | 6.56 | 11.3 |
| 2018-06 | 6,096 | 71 | 1.16 | 9.2 |
| 2018-07 | 6,156 | 208 | 3.38 | 8.9 |
| 2018-08 | 6,351 | 393 | 6.19 | 7.7 |

## Insights
1. **Late delivery is uncommon on average but highly uneven.** 6.77% of delivered orders arrive late nationally. The worst state, Alagoas (AL), has a 21.41% late rate, compared with 4.49% in São Paulo (SP). The Northeast is the worst region at 12.72%, double the Southeast (6.12%).
2. **Rio de Janeiro is the biggest operational problem by volume.** RJ's late rate (12.11%) is close to the Northeast states', but because of its size it accounts for 22.88% of all late orders nationally. That is almost as many as SP (27.85%), which has more than three times as many orders.
3. **Lateness comes in spikes rather than as a steady trend.** The late rate stayed between 2.79% and 6.56% from Jan to Oct 2017, then jumped to 12.40% in Nov 2017 (the Black Friday volume peak), 14.13% in Feb 2018 and 18.96% in Mar 2018, before falling to 1.16% in Jun 2018. Most orders arrive well ahead of the estimate (13.5 days early on average when not late), so the promised dates appear to include a large buffer.

## Recommendations
- **Prioritise RJ and the Northeast** for carrier performance reviews: RJ for the volume of late orders, AL/MA/SE/PI/CE for the rate. A first step would be to compare carriers and routes inside these states.
- **Plan capacity for peaks.** The Nov 2017 and Feb–Mar 2018 spikes coincide with high order volume. Check whether delivery estimates were adjusted for peak periods, and consider widening them or adding carrier capacity ahead of known peaks.

## Limitations
- "Late" is measured against Olist's own estimate. A generous estimate makes the late rate look low, and the estimate itself may differ by region.
- Small states (RR 41 orders, AP 67, AC 80) have unstable rates and should not be ranked on their own.
- The data does not contain carrier, warehouse or weather information, so the causes of the spikes cannot be identified from this dataset.
